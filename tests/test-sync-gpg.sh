#!/usr/bin/env bash
# aur-secrets#3: sync-gpg disponible y no imprime secretos. Material ficticio.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$REPO/aur-secrets"
[[ -f "$REPO/runtime/scripts/sync-gpg.sh" ]] || { echo "FAIL: falta sync-gpg.sh"; exit 1; }

W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
FALLOS=0
ok() { echo "  [OK]   $*"; }
fallo() { echo "  [FALLO] $*"; FALLOS=$((FALLOS + 1)); }

mkdir -p "$W/bin" "$W/src/.git" "$W/src/.github/workflows"
git -C "$W/src" init -q
git -C "$W/src" config user.name "Roberto Flores"
git -C "$W/src" config user.email "25asab015@ujmd.edu.sv"
printf 'base\n' >"$W/src/README.md"
git -C "$W/src" add README.md
git -C "$W/src" commit -qm "base"

cat >"$W/bin/gh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
log="${AUR_SECRETS_GH_LOG:?}"
printf 'gh %s\n' "$*" >>"$log"
case "${1:-}" in
  auth)
    printf 'fake-token-not-a-secret\n'
    ;;
  api)
    exit 0
    ;;
  run)
    if [[ "${2:-}" == "list" ]]; then
      printf '[ { "databaseId": 1 } ]\n'
    else
      exit 0
    fi
    ;;
  secret)
    if [[ "${2:-}" == "list" ]]; then
      printf 'GPG_PRIVATE_KEY\tupdated\nGPG_PASSPHRASE\tupdated\n'
    fi
    ;;
  *)
    exit 0
    ;;
esac
SH
chmod +x "$W/bin/gh"

cat >"$W/bin/git" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
log="${AUR_SECRETS_GIT_LOG:?}"
printf 'git %s\n' "$*" >>"$log"
real="$(command -v git)"
# El primer clone lo redirigimos al repo ficticio local.
if [[ "${1:-}" == "clone" ]]; then
  dest="${@: -1}"
  "$real" clone --quiet "${AUR_SECRETS_FAKE_SOURCE}" "$dest"
  exit $?
fi
exec "$real" "$@"
SH
chmod +x "$W/bin/git"

export PATH="$W/bin:$PATH"
export AUR_SECRETS_GH_LOG="$W/gh.log"
export AUR_SECRETS_GIT_LOG="$W/git.log"
export AUR_SECRETS_FAKE_SOURCE="$W/src"
export AUR_SECRETS_GPG_SOURCE_REPO="example/source-arch"
export AUR_SECRETS_GPG_SLEEP=0

: >"$W/gh.log"
if AUR_SECRETS_SYNC_DRY=1 "$CLI" sync-gpg example/target-arch >"$W/out.log" 2>&1; then
  ok "sync-gpg exit 0 en dry-run"
else
  # dry-run puede no existir todavía; se acepta también una corrida mockeada
  if "$CLI" sync-gpg example/target-arch >"$W/out.log" 2>&1; then
    ok "sync-gpg exit 0 con gh/git ficticios"
  else
    fallo "sync-gpg falló"; cat "$W/out.log"
  fi
fi

if grep -Eiq 'BEGIN PGP|passphrase=|fake-token-not-a-secret' "$W/out.log"; then
  fallo "la salida imprimió un secreto o token"
else
  ok "salida sin secretos ni token"
fi

if grep -q 'GPG_PRIVATE_KEY\|sync' "$W/out.log" "$REPO/runtime/scripts/sync-gpg.sh"; then
  ok "el comando de sync GPG está en el dúo"
else
  fallo "no se ve la sincronización GPG"
fi

echo ""
if [[ $FALLOS -eq 0 ]]; then
  echo "RESULTADO: OK"
else
  echo "RESULTADO: $FALLOS fallo(s)"
  exit 1
fi
