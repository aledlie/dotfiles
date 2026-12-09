# zsh-only Doppler helpers. Sourced by shell/doppler-secrets.sh in zsh.
# Uses zsh-specific parameter expansions (${(@k)...}, ${(@kv)...}) and
# associative arrays (typeset -gA) that bash cannot parse.

# Rebuild the _DOPPLER_ALL_SECRETS list from current DOPPLER_CACHE keys.
# Filters out Doppler metadata keys (DOPPLER_PROJECT, DOPPLER_CONFIG, DOPPLER_ENVIRONMENT).
_rebuild_doppler_all_secrets() {
  typeset -ga _DOPPLER_ALL_SECRETS
  _DOPPLER_ALL_SECRETS=()
  local _k
  for _k in "${(@k)DOPPLER_CACHE}"; do
    [[ "$_k" == DOPPLER_* ]] && continue
    _DOPPLER_ALL_SECRETS+=("$_k")
  done
}

# Startup secret fetch lives in shell/doppler-secrets.sh (shared with bash);
# it runs after this file is sourced, so the real _rebuild_doppler_all_secrets
# above is in place before the cache is populated.

# Env var alias -> doppler key name, and the reverse. Both are derived from
# _DOPPLER_SECRET_ALIASES in shell/doppler-secrets.sh so bash's doppler_get and
# the zsh helpers below can never disagree about a name.
# Note: per-key assignment avoids a zsh -n parse warning with compound [KEY]=VALUE literals.
typeset -gA _DOPPLER_SECRET_NAMES _DOPPLER_REVERSE_NAMES
_DOPPLER_SECRET_NAMES=()
_DOPPLER_REVERSE_NAMES=()
typeset _pair
while IFS= read -r _pair; do
  [[ -n "$_pair" ]] || continue
  _DOPPLER_SECRET_NAMES[${_pair%%=*}]="${_pair#*=}"
  _DOPPLER_REVERSE_NAMES[${_pair#*=}]="${_pair%%=*}"
done <<< "$_DOPPLER_SECRET_ALIASES"
unset _pair

_rebuild_doppler_all_secrets

# Standard configs for multi-config operations
typeset -ga _DOPPLER_CONFIGS
_DOPPLER_CONFIGS=("$CONFIG_DEV" "$CONFIG_STAGING" "$CONFIG_PRODUCTION")

# Get a secret value without exporting (reads from cache)
# Returns exit code 1 only if the key is absent from the cache; a key that is
# present with an empty value prints nothing and returns 0. (doppler_export, by
# contrast, treats an empty value as not-found.)
secret() {
  _doppler_ensure_cache
  if ! _is_valid_identifier "$1"; then
    printf 'secret: invalid identifier: %s\n' "$1" >&2
    return 1
  fi
  local key="${_DOPPLER_SECRET_NAMES[$1]:-$1}"
  if [[ -n "${DOPPLER_CACHE[$key]+set}" ]]; then
    printf '%s' "${DOPPLER_CACHE[$key]}"
    return 0
  fi
  printf 'secret: %s not found\n' "$1" >&2
  return 1
}

# Export specific secrets into the environment
doppler_export() {
  _doppler_ensure_cache
  local var key val failed=0
  for var in "$@"; do
    if ! _is_valid_identifier "$var"; then
      printf 'doppler_export: invalid identifier: %s\n' "$var" >&2
      return 1
    fi
    key="${_DOPPLER_SECRET_NAMES[$var]:-$var}"
    val="${DOPPLER_CACHE[$key]}"
    if [[ -z "$val" ]]; then
      printf 'doppler_export: %s not found in cache\n' "$var" >&2
      (( failed++ ))
      continue
    fi
    export "$var"="$val"
  done
  if (( failed > 0 )); then
    printf 'doppler_export: %d secrets not found\n' "$failed" >&2
    return 1
  fi
}

# Run ONE command with the named secrets in its environment, and nowhere else.
# Usage: with_secrets VAR[=DOPPLER_KEY] [...] -- command [args...]
#   with_secrets HF_TOKEN -- python train.py
#   with_secrets GITHUB_PERSONAL_ACCESS_TOKEN=GITHUB_TOKEN -- some-mcp-server
# VAR without =KEY resolves through the alias table, like `secret`. The command
# runs in a subshell, so the exports die with it; functions and aliases-as-
# functions work, unlike `env`. A secret that is missing or empty is left unset
# (with a warning) rather than exported as "": tools treat the two differently.
# A VAR already set in this shell is passed through as is.
with_secrets() {
  local -a specs
  while (( $# )) && [[ "$1" != -- ]]; do specs+=("$1"); shift; done
  if [[ "$1" != -- ]] || (( $# < 2 )); then
    printf 'usage: with_secrets VAR[=DOPPLER_KEY] [...] -- command [args...]\n' >&2
    return 2
  fi
  shift
  local spec var key
  for spec in "${specs[@]}"; do
    var="${spec%%=*}"
    key="${spec#*=}"
    if ! _is_valid_identifier "$var" || ! _is_valid_identifier "$key"; then
      printf 'with_secrets: invalid identifier: %s\n' "$spec" >&2
      return 2
    fi
  done
  _doppler_ensure_cache
  (
    for spec in "${specs[@]}"; do
      var="${spec%%=*}"
      [[ -n "${(P)var}" ]] && { export "$var"; continue; }
      if [[ "$spec" == *=* ]]; then key="${spec#*=}"; else key="${_DOPPLER_SECRET_NAMES[$var]:-$var}"; fi
      if [[ -n "${DOPPLER_CACHE[$key]}" ]]; then
        export "$var"="${DOPPLER_CACHE[$key]}"
      else
        printf 'with_secrets: %s not found; leaving %s unset\n' "$key" "$var" >&2
      fi
    done
    "$@"
  )
}

# Export all cached secrets (backward-compat escape hatch)
# Exports each Doppler key under its env alias if one exists, otherwise under its
# own name, via doppler_export (which maps the alias back to the key). Missing or
# empty values are reported and skipped; always returns 0.
doppler_export_all() {
  _doppler_ensure_cache
  local doppler_key env_name
  local -a names=()
  for doppler_key in "${_DOPPLER_ALL_SECRETS[@]}"; do
    env_name="${_DOPPLER_REVERSE_NAMES[$doppler_key]:-$doppler_key}"
    if _is_valid_identifier "$env_name"; then
      names+=("$env_name")
    else
      printf 'doppler_export_all: %s is not a valid variable name (skipped)\n' "$env_name" >&2
    fi
  done
  (( ${#names} )) || return 0
  doppler_export "${names[@]}" || true
}

# Copy a secret key-value pair from one project to another across all three configs
# Usage: doppler_copy_secret <key> <source-project> <target-project>
doppler_copy_secret() {
  local key="$1" source_project="$2" target_project="$3"
  local config value failed=0

  if ! _is_valid_identifier "$key" || [[ -z "$source_project" || -z "$target_project" ]]; then
    printf 'doppler_copy_secret: invalid key, source-project, or target-project\n' >&2
    return 1
  fi

  local -a pids=()
  local pid
  for config in "${_DOPPLER_CONFIGS[@]}"; do
    if value=$(doppler secrets get "$key" --project "$source_project" --config "$config" --plain 2>/dev/null); then
      doppler secrets set "$key" "$value" --project "$target_project" --config "$config" &
      pids+=($!)
    else
      printf 'doppler_copy_secret: %s not found in %s/%s\n' "$key" "$source_project" "$config" >&2
      (( failed++ ))
    fi
  done

  for pid in "${pids[@]}"; do wait "$pid" || (( failed++ )); done

  if (( failed > 0 )); then
    printf 'doppler_copy_secret: %d operation(s) failed\n' "$failed" >&2
    return 1
  fi
}
