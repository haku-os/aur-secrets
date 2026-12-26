#!/usr/bin/env bash
# Costura de aur-secrets#2: sandbox --root, bundle ficticio, sin TTY.
# Ciclo lock → test → unlock. Observa destinos, permisos, códigos de salida
# y ausencia de restos descifrados. No lee el bundle real.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$REPO/aur-secrets"
export AGE_PASSPHRASE="frase-de-prueba-no-real"
export XDG_CACHE_HOME
export LF_SIN_BATCHPASS="${LF_SIN_BATCHPASS:-1}"

command -v age >/dev/null || { echo "FAIL: falta age"; exit 1; }
command -v python3 >/dev/null || { echo "FAIL: falta python3"; exit 1; }
[[ -x "$CLI" ]] || { echo "FAIL: no existe CLI ejecutable $CLI"; exit 1; }

W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
XDG_CACHE_HOME="$W/cache"
ROOT="$W/root"
STG="$W/staging"
BUNDLE="$W/secrets.tar.gz.age"
FALLOS=0
ok() { echo "  [OK]   $*"; }
fallo() { echo "  [FALLO] $*"; FALLOS=$((FALLOS + 1)); }

mkdir -p "$STG"/{.gnupg/private-keys-v1.d,.ssh,.config/gh,rclone,gh,honcho,keyrings,haku-keys}
printf 'k\n' >"$STG/.gnupg/private-keys-v1.d/a.key"
printf 'id\n' >"$STG/.ssh/id_ed25519"
printf 'pub\n' >"$STG/.ssh/id_ed25519.pub"
printf 'Host github.com\n' >"$STG/.ssh/config"
printf 'hosts\n' >"$STG/gh/hosts.yml"
printf 'cfg\n' >"$STG/gh/config.yml"
printf 'rconf\n' >"$STG/rclone/rclone.conf"
printf 'honcho\n' >"$STG/honcho/api-key"
printf 'ring\n' >"$STG/keyrings/login.keyring"
printf '[core]\n\trepositoryformatversion = 0\n' >"$STG/gitconfig"
mkdir -p "$ROOT/home/niri" "$ROOT/etc/skel" "$ROOT/etc/rclone"

SHM_ANTES="$(find /dev/shm -maxdepth 1 -name 'secrets-*' -o -name 'test-age-*' -o -name 'aur-secrets-*' 2>/dev/null | wc -l | tr -d ' ')"
TMP_ANTES="$(find /tmp -maxdepth 1 \( -name 'secrets-*' -o -name 'test-age-*' -o -name 'staging-secrets*' \) 2>/dev/null | wc -l | tr -d ' ')"

echo "[1] lock"
if "$CLI" --root "$ROOT" --bundle "$BUNDLE" --staging "$STG" lock </dev/null >"$W/lock.log" 2>&1; then
  ok "lock exit 0"
else
  fallo "lock falló"; cat "$W/lock.log"
fi
[[ -f "$BUNDLE" ]] && ok "bundle ficticio creado" || fallo "no se creó el bundle"
[[ -s "$BUNDLE" ]] && ok "bundle no vacío" || fallo "bundle vacío"

echo "[2] test"
if "$CLI" --root "$ROOT" --bundle "$BUNDLE" test </dev/null >"$W/test.log" 2>&1; then
  ok "test exit 0"
else
  fallo "test falló"; cat "$W/test.log"
fi

echo "[3] unlock"
if "$CLI" --root "$ROOT" --bundle "$BUNDLE" unlock </dev/null >"$W/unlock.log" 2>&1; then
  ok "unlock exit 0"
else
  fallo "unlock falló"; cat "$W/unlock.log"
fi

[[ -f "$ROOT/etc/skel/.ssh/id_ed25519" ]] && ok "SSH en /etc/skel del sandbox" || fallo "falta SSH en skel"
[[ -f "$ROOT/etc/skel/.config/gh/hosts.yml" || -f "$ROOT/etc/skel/.config/gh/config.yml" || -d "$ROOT/etc/skel/.config/gh" ]] \
  && ok "gh en /etc/skel del sandbox" || fallo "falta gh en skel"
[[ -f "$ROOT/home/niri/.ssh/id_ed25519" ]] && ok "SSH en home sandbox" || fallo "falta SSH en home"
[[ -f "$ROOT/etc/rclone/rclone.conf" ]] && ok "rclone.conf en etc del sandbox" || fallo "falta rclone.conf"

if [[ -L "$ROOT/etc/skel/.config/rclone/rclone.conf" || -L "$ROOT/home/niri/.config/rclone/rclone.conf" ]]; then
  fallo "apareció enlace de rclone en skel o home"
else
  ok "sin enlaces de rclone en skel/home"
fi

z_hits="$(find "$ROOT" -maxdepth 2 -name 'z*' 2>/dev/null | wc -l | tr -d ' ')"
[[ "$z_hits" -eq 0 ]] && ok "sin carpetas /z* en el sandbox" || fallo "aparecieron rutas z*"

if [[ -f "$ROOT/etc/skel/.gitconfig" || -f "$ROOT/home/niri/.gitconfig" || -f "$ROOT/etc/gitconfig" ]]; then
  fallo "se escribió configuración de Git desde el bundle"
else
  ok "no se escribió Git desde el bundle"
fi
grep -qi gitconfig "$W/unlock.log" && fallo "unlock mencionó gitconfig de aprovisionamiento" || true

SHM_DESPUES="$(find /dev/shm -maxdepth 1 \( -name 'secrets-*' -o -name 'test-age-*' -o -name 'aur-secrets-*' \) 2>/dev/null | wc -l | tr -d ' ')"
TMP_DESPUES="$(find /tmp -maxdepth 1 \( -name 'secrets-*' -o -name 'test-age-*' -o -name 'staging-secrets*' \) 2>/dev/null | wc -l | tr -d ' ')"
[[ "$SHM_DESPUES" -le "$SHM_ANTES" ]] && ok "sin restos descifrados en /dev/shm" || fallo "quedaron temporales en /dev/shm"
[[ "$TMP_DESPUES" -le "$TMP_ANTES" ]] && ok "sin restos descifrados en /tmp" || fallo "quedaron restos en /tmp"

if find "$W" -type f ! -path "$BUNDLE" -name '*.tar.gz' | grep -q .; then
  fallo "quedó un tar descifrado fuera del bundle"
else
  ok "sin tars descifrados sueltos en el sandbox de prueba"
fi

echo ""
if [[ $FALLOS -eq 0 ]]; then
  echo "RESULTADO: OK"
else
  echo "RESULTADO: $FALLOS fallo(s)"
  exit 1
fi
