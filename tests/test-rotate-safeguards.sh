#!/usr/bin/env bash
# aur-secrets#3: rotate, frase vacía/incorrecta y pérdida de entradas.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$REPO/aur-secrets"
export AGE_PASSPHRASE="frase-de-prueba-no-real"
export LF_SIN_BATCHPASS=1
export XDG_CACHE_HOME

[[ -x "$CLI" ]] || { echo "FAIL: falta CLI"; exit 1; }
[[ -f "$REPO/runtime/scripts/rotate.sh" ]] || { echo "FAIL: falta rotate.sh"; exit 1; }

W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
XDG_CACHE_HOME="$W/cache"
ROOT="$W/root"
STG="$W/staging"
BUNDLE="$W/secrets.tar.gz.age"
FALLOS=0
ok() { echo "  [OK]   $*"; }
fallo() { echo "  [FALLO] $*"; FALLOS=$((FALLOS + 1)); }

mkdir -p "$STG"/{.gnupg,.ssh,rclone,gh,honcho} "$ROOT"
printf 'k\n' >"$STG/.gnupg/a.key"
printf 'id\n' >"$STG/.ssh/id_ed25519"
printf 'r\n' >"$STG/rclone/rclone.conf"
printf 'h\n' >"$STG/gh/hosts.yml"
printf 'hk\n' >"$STG/honcho/api-key"

"$CLI" --root "$ROOT" --bundle "$BUNDLE" --staging "$STG" lock </dev/null >/dev/null

echo "[1] frase vacía no reemplaza el bundle"
SUM="$(sha256sum "$BUNDLE")"
set +e
AGE_PASSPHRASE="" "$CLI" --root "$ROOT" --bundle "$BUNDLE" --staging "$STG" lock </dev/null >"$W/empty.log" 2>&1
RC=$?
set -e
[[ $RC -eq 3 ]] && ok "vacía exit 3" || { fallo "vacía exit $RC"; cat "$W/empty.log"; }
[[ "$(sha256sum "$BUNDLE")" == "$SUM" ]] && ok "bundle intacto con frase vacía" || fallo "el bundle cambió con frase vacía"

echo "[2] frase incorrecta no reemplaza el bundle"
set +e
AGE_PASSPHRASE="otra-frase" "$CLI" --root "$ROOT" --bundle "$BUNDLE" --staging "$STG" lock </dev/null >"$W/wrong.log" 2>&1
RC=$?
set -e
[[ $RC -eq 3 ]] && ok "incorrecta exit 3" || { fallo "incorrecta exit $RC"; cat "$W/wrong.log"; }
[[ "$(sha256sum "$BUNDLE")" == "$SUM" ]] && ok "bundle intacto con frase incorrecta" || fallo "el bundle cambió con frase incorrecta"

echo "[3] pérdida de entradas aborta"
STG2="$W/staging2"
AGE_PASSPHRASE="frase-de-prueba-no-real" "$CLI" --root "$ROOT" --bundle "$BUNDLE" unlock --export-staging "$STG2" </dev/null >/dev/null
rm -rf "$STG2/.ssh"
SUM="$(sha256sum "$BUNDLE")"
set +e
AGE_PASSPHRASE="frase-de-prueba-no-real" "$CLI" --root "$ROOT" --bundle "$BUNDLE" --staging "$STG2" lock </dev/null >"$W/loss.log" 2>&1
RC=$?
set -e
[[ $RC -eq 2 ]] && ok "pérdida exit 2" || { fallo "pérdida exit $RC"; cat "$W/loss.log"; }
[[ "$(sha256sum "$BUNDLE")" == "$SUM" ]] && ok "bundle intacto tras pérdida" || fallo "el bundle cambió tras pérdida"

echo "[4] rotate cambia la frase"
if AGE_PASSPHRASE_ACTUAL="frase-de-prueba-no-real" AGE_PASSPHRASE="frase-nueva" \
  "$CLI" --root "$ROOT" --bundle "$BUNDLE" --staging "$STG" rotate </dev/null >"$W/rot.log" 2>&1; then
  ok "rotate exit 0"
else
  fallo "rotate falló"; cat "$W/rot.log"
fi
set +e
AGE_PASSPHRASE="frase-nueva" "$CLI" --root "$ROOT" --bundle "$BUNDLE" test </dev/null >"$W/new.log" 2>&1
RC=$?
set -e
[[ $RC -eq 0 ]] && ok "la frase nueva abre el bundle" || { fallo "la frase nueva no abre"; cat "$W/new.log"; }
set +e
AGE_PASSPHRASE="frase-de-prueba-no-real" "$CLI" --root "$ROOT" --bundle "$BUNDLE" test </dev/null >"$W/old.log" 2>&1
RC=$?
set -e
[[ $RC -ne 0 ]] && ok "la frase vieja ya no abre" || fallo "la frase vieja todavía abre"

echo ""
if [[ $FALLOS -eq 0 ]]; then
  echo "RESULTADO: OK"
else
  echo "RESULTADO: $FALLOS fallo(s)"
  exit 1
fi
