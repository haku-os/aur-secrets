#!/usr/bin/env bash
# Prefijo --root y helpers de privilegio para el CLI aur-secrets.

aur_secrets_root="${AUR_SECRETS_ROOT:-/}"
if [[ "$aur_secrets_root" != / ]]; then
  aur_secrets_root="${aur_secrets_root%/}"
fi

aur_secrets_prefix() {
  if [[ "$aur_secrets_root" == / ]]; then
    printf ''
  else
    printf '%s' "$aur_secrets_root"
  fi
}

aur_secrets_path() {
  local rel="${1#/}"
  local prefix
  prefix="$(aur_secrets_prefix)"
  if [[ -z "$prefix" ]]; then
    printf '/%s\n' "$rel"
  else
    printf '%s/%s\n' "$prefix" "$rel"
  fi
}

aur_secrets_priv() {
  if [[ "$aur_secrets_root" != / ]]; then
    "$@"
    return
  fi
  if [[ "$(id -u)" -eq 0 ]]; then
    "$@"
    return
  fi
  sudo "$@"
}
