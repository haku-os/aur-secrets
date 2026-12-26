#!/usr/bin/env bash
# unlock: descifra el bundle age y aprovisiona destinos. Respeta --root.
# SSH y gh van a /etc/skel. No recrea enlaces rclone ni /z*. No escribe Git.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/lib-frase.sh
source "$SCRIPT_DIR/../lib/lib-frase.sh"
# shellcheck source=../lib/paths.sh
source "$SCRIPT_DIR/../lib/paths.sh"
: "${aur_secrets_root:=/}"

EXPORT_STAGING="${AUR_SECRETS_EXPORT_STAGING:-}"
ENCRYPTED_FILE="${AUR_SECRETS_BUNDLE:-}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --export-staging)
      EXPORT_STAGING="${2:-/dev/shm/aur-secrets-staging}"
      shift 2 || shift 1
      ;;
    -h|--help)
      echo "Uso: unlock [--export-staging DIR] [ARCHIVO_AGE]"
      exit 0
      ;;
    *)
      ENCRYPTED_FILE="$1"
      shift
      ;;
  esac
done

if ! command -v age >/dev/null 2>&1; then
  echo "ERROR: 'age' no está instalado." >&2
  exit 1
fi

if [[ -z "$ENCRYPTED_FILE" || ! -f "$ENCRYPTED_FILE" ]]; then
  echo "ERROR: Archivo cifrado no encontrado: ${ENCRYPTED_FILE:-<vacío>}" >&2
  exit 1
fi

echo "=================================================================="
echo "        DESBLOQUEO Y APROVISIONAMIENTO DE SECRETOS (AGE)          "
echo "=================================================================="
echo "Archivo: $ENCRYPTED_FILE"
echo ""

TMP_DIR="$(mktemp -d --tmpdir=/dev/shm secrets-decrypted-XXXXXX)"
chmod 700 "$TMP_DIR"
lf_registrar "$TMP_DIR"

echo "[1/6] Descifrando secretos en memoria segura (/dev/shm)..."
if [[ -n "${AGE_PASSPHRASE:-}" ]]; then
  age_descifrar "$AGE_PASSPHRASE" "$TMP_DIR/bundle.tar.gz" "$ENCRYPTED_FILE" || {
    echo "ERROR: AGE_PASSPHRASE no descifra '$ENCRYPTED_FILE'." >&2
    exit 1
  }
else
  intentos=0
  max_intentos=3
  while true; do
    intentos=$((intentos + 1))
    if age -d -o "$TMP_DIR/bundle.tar.gz" "$ENCRYPTED_FILE"; then
      break
    fi
    rm -f "$TMP_DIR/bundle.tar.gz"
    if [[ ! -t 0 && ! -t 1 ]]; then
      echo "ERROR: No se pudo descifrar '$ENCRYPTED_FILE' (sin TTY para pedir passphrase)." >&2
      exit 1
    fi
    if [[ $intentos -ge $max_intentos ]]; then
      echo "ERROR: No se pudo descifrar '$ENCRYPTED_FILE' tras $max_intentos intentos." >&2
      exit 1
    fi
    echo ""
    echo "[!] Passphrase incorrecta (intento $intentos/$max_intentos). Intenta de nuevo."
  done
fi

tar -xzf "$TMP_DIR/bundle.tar.gz" -C "$TMP_DIR"
rm -f "$TMP_DIR/bundle.tar.gz"

echo "[✓] Descifrado completado en memoria."

if [[ -n "$EXPORT_STAGING" ]]; then
  mkdir -p "$EXPORT_STAGING"
  cp -a "$TMP_DIR"/. "$EXPORT_STAGING"/
  chmod -R 700 "$EXPORT_STAGING"
  echo ""
  echo "=================================================================="
  echo " [✓] Secretos exportados para mantenimiento en:"
  echo "     $EXPORT_STAGING"
  echo "=================================================================="
  exit 0
fi

skel_dir="$(aur_secrets_path etc/skel)"
home_root="$(aur_secrets_path home)"
rclone_dir="$(aur_secrets_path etc/rclone)"
rclone_conf="$rclone_dir/rclone.conf"

echo "[2/6] Configurando credenciales Rclone multi-usuario ($rclone_conf)..."
if [[ -f "$TMP_DIR/rclone/rclone.conf" ]]; then
  if [[ "$aur_secrets_root" != / ]]; then
    mkdir -p "$rclone_dir"
    install -m 0660 "$TMP_DIR/rclone/rclone.conf" "$rclone_conf"
    echo "   [✓] $rclone_conf actualizado (0660)."
  elif [[ -d /etc/rclone ]]; then
    aur_secrets_priv install -m 0660 -o root -g wheel "$TMP_DIR/rclone/rclone.conf" /etc/rclone/rclone.conf
    echo "   [✓] /etc/rclone/rclone.conf actualizado (0660 root:wheel)."
  else
    echo "   [!] Falta /etc/rclone; instalá haku-os/aur-synchub-arch antes de desplegar rclone.conf." >&2
  fi
fi

echo "[3/6] Aprovisionando SSH, GitHub CLI y Honcho a usuarios y /etc/skel..."

SECRETS_HOME_ROOT="${SECRETS_HOME_ROOT:-$home_root}"
SECRETS_SKEL_DIR="${SECRETS_SKEL_DIR:-$skel_dir}"

USERS=()
shopt -s nullglob
for d in "$SECRETS_HOME_ROOT"/*; do
  [[ -d "$d" ]] && USERS+=("$d")
done
shopt -u nullglob
USERS+=("$SECRETS_SKEL_DIR")

priv() { aur_secrets_priv "$@"; }

for target in "${USERS[@]}"; do
  [[ -d "$target" ]] || mkdir -p "$target"
  user_name="$(basename "$target")"

  if [[ -d "$TMP_DIR/.ssh" ]]; then
    priv mkdir -p "$target/.ssh"
    priv cp -a "$TMP_DIR/.ssh/." "$target/.ssh/"
    priv chmod 700 "$target/.ssh"
    [[ -f "$target/.ssh/id_ed25519" ]] && priv chmod 600 "$target/.ssh/id_ed25519"
    [[ -f "$target/.ssh/id_ed25519.pub" ]] && priv chmod 644 "$target/.ssh/id_ed25519.pub"
    [[ -f "$target/.ssh/config" ]] && priv chmod 600 "$target/.ssh/config"
    [[ -f "$target/.ssh/known_hosts" ]] && priv chmod 644 "$target/.ssh/known_hosts"

    if [[ -f "$target/.ssh/id_ed25519.pub" ]]; then
      pub_content="$(cat "$target/.ssh/id_ed25519.pub")"
      priv bash -c "echo '25asab015@ujmd.edu.sv namespaces=\"git\" $pub_content' > '$target/.ssh/allowed_signers'"
      priv chmod 644 "$target/.ssh/allowed_signers"
    fi
  fi

  if [[ -d "$TMP_DIR/gh" ]]; then
    priv mkdir -p "$target/.config/gh"
    priv cp -a "$TMP_DIR/gh/." "$target/.config/gh/"
    priv chmod 700 "$target/.config/gh"
    [[ -f "$target/.config/gh/hosts.yml" ]] && priv chmod 600 "$target/.config/gh/hosts.yml"
    [[ -f "$target/.config/gh/config.yml" ]] && priv chmod 600 "$target/.config/gh/config.yml"
  fi

  if [[ -f "$TMP_DIR/honcho/api-key" && ("$user_name" == "niri" || "$user_name" == "niri-classic") ]]; then
    priv mkdir -p "$target/.config/honcho"
    priv install -m 600 "$TMP_DIR/honcho/api-key" "$target/.config/honcho/api-key"
    priv chmod 700 "$target/.config/honcho"
  fi

  if [[ "$target" != "$SECRETS_SKEL_DIR" && "$aur_secrets_root" == / ]]; then
    priv chown -R "$user_name:$user_name" "$target/.config" "$target/.ssh" 2>/dev/null || true
  fi
  echo "   [✓] Configuración aplicada a: $target"
done

if [[ -d "$TMP_DIR/haku-keys" ]]; then
  for key_file in "$TMP_DIR/haku-keys"/*.json; do
    [[ -f "$key_file" ]] || continue
    usuario="$(basename "$key_file" .json)"
    [[ -z "$usuario" ]] && continue
    if [[ "$aur_secrets_root" != / ]]; then
      user_home="$SECRETS_HOME_ROOT/$usuario"
      if [[ ! -d "$user_home" ]]; then
        echo "   [!] Aviso: usuario '$usuario' no tiene home en el sandbox; se omite haku-keys." >&2
        continue
      fi
      mkdir -p "$user_home/.config/haku-keys"
      chmod 700 "$user_home/.config/haku-keys"
      install -m 600 "$key_file" "$user_home/.config/haku-keys/$usuario.json"
      echo "   [✓] Inventario haku-keys aplicado a: $usuario"
      continue
    fi
    user_home="$(getent passwd "$usuario" 2>/dev/null | cut -d: -f6 || true)"
    user_home="${user_home%/}"
    if [[ -z "$user_home" || ! -d "$user_home" || "$user_home" == "/etc/skel" || "$user_home" == "${SECRETS_SKEL_DIR%/}" ]]; then
      echo "   [!] Aviso: usuario '$usuario' no existe o no tiene home válido; se omite entrega de haku-keys." >&2
      continue
    fi
    user_group="$(id -gn "$usuario" 2>/dev/null || echo "$usuario")"
    if ! sudo test -d "$user_home/.config"; then
      sudo install -d -m 700 -o "$usuario" -g "$user_group" "$user_home/.config"
    fi
    sudo install -d -m 700 -o "$usuario" -g "$user_group" "$user_home/.config/haku-keys"
    sudo chmod 700 "$user_home/.config/haku-keys"
    sudo chown "$usuario:$user_group" "$user_home/.config/haku-keys"
    sudo install -m 600 -o "$usuario" -g "$user_group" "$key_file" "$user_home/.config/haku-keys/$usuario.json"
    echo "   [✓] Inventario haku-keys aplicado a: $usuario"
  done
fi

if [[ "$aur_secrets_root" == / ]]; then
  while IFS=: read -r -u 3 u _ uid _ _ user_home _; do
    [[ "$uid" =~ ^[0-9]+$ ]] || continue
    if ((uid != 0 && (uid < 1000 || uid >= 60000))); then
      continue
    fi
    user_home="${user_home%/}"
    if [[ -z "$u" || -z "$user_home" || ! -d "$user_home" || "$user_home" == "/etc/skel" || "$user_home" == "${SECRETS_SKEL_DIR%/}" ]]; then
      continue
    fi
    installed="$user_home/.config/haku-keys/$u.json"
    if [[ ! -f "$TMP_DIR/haku-keys/$u.json" ]] && sudo test -f "$installed"; then
      sudo rm -f "$installed"
      echo "   [✓] Inventario haku-keys retirado de: $installed"
    fi
  done 3< <(getent passwd)
fi

PRIMARY_ADMIN="${SUDO_USER:-${USER:-rollo}}"
if [[ "$PRIMARY_ADMIN" == "root" ]]; then
  PRIMARY_ADMIN="$(awk -F: '$3 >= 1000 && $3 < 60000 {print $1; exit}' /etc/passwd || echo "rollo")"
fi
if [[ "$aur_secrets_root" != / ]]; then
  ADMIN_HOME="$SECRETS_HOME_ROOT/$PRIMARY_ADMIN"
  if [[ ! -d "$ADMIN_HOME" ]]; then
    ADMIN_HOME="$(find "$SECRETS_HOME_ROOT" -mindepth 1 -maxdepth 1 -type d | head -n1 || true)"
  fi
else
  ADMIN_HOME="$(getent passwd "$PRIMARY_ADMIN" | cut -d: -f6)"
  [[ -z "$ADMIN_HOME" ]] && ADMIN_HOME="/home/$PRIMARY_ADMIN"
fi

echo "[4/6] Restaurando llaves personales avanzadas..."
if [[ -d "$TMP_DIR/.gnupg" && -n "${ADMIN_HOME:-}" && -d "$ADMIN_HOME" ]]; then
  cp -a "$TMP_DIR/.gnupg" "$ADMIN_HOME/"
  if [[ "$aur_secrets_root" == / ]]; then
    chown -R "$PRIMARY_ADMIN:$PRIMARY_ADMIN" "$ADMIN_HOME/.gnupg" 2>/dev/null || true
  fi
  chmod 700 "$ADMIN_HOME/.gnupg"
  find "$ADMIN_HOME/.gnupg" -type f -exec chmod 600 {} + 2>/dev/null || true
  find "$ADMIN_HOME/.gnupg" -type d -exec chmod 700 {} + 2>/dev/null || true
  echo "   [✓] GnuPG restaurado en $ADMIN_HOME/.gnupg."
fi

if [[ -d "$TMP_DIR/keyrings" && -n "${ADMIN_HOME:-}" && -d "$ADMIN_HOME" ]]; then
  mkdir -p "$ADMIN_HOME/.local/share/keyrings"
  cp -a "$TMP_DIR/keyrings/." "$ADMIN_HOME/.local/share/keyrings/"
  if [[ "$aur_secrets_root" == / ]]; then
    chown -R "$PRIMARY_ADMIN:$PRIMARY_ADMIN" "$ADMIN_HOME/.local/share/keyrings" 2>/dev/null || true
  fi
  chmod 700 "$ADMIN_HOME/.local/share/keyrings"
  chmod 600 "$ADMIN_HOME/.local/share/keyrings"/* 2>/dev/null || true
  echo "   [✓] Keyrings restaurados en $ADMIN_HOME/.local/share/keyrings."
fi

echo "[5/6] Ejecutando pruebas de verificación (Smoke Tests)..."
if [[ "$aur_secrets_root" != / ]]; then
  echo "  • sandbox --root: se omiten rclone listremotes y gh auth."
elif [[ "${AUR_SECRETS_SKIP_SMOKE:-0}" == "1" ]]; then
  echo "  • smoke tests omitidos (AUR_SECRETS_SKIP_SMOKE=1)."
else
  echo "  • Rclone listremotes:"
  rclone listremotes || true
  echo "  • GitHub Auth Status:"
  gh auth status 2>&1 | grep -E "(Logged in|Token scopes)" || true
fi

echo "[6/6] Limpiando memoria..."

echo ""
echo "=================================================================="
echo "    [✓] SECRETOS DESBLOQUEADOS Y APLICADOS EXITOSAMENTE           "
echo "=================================================================="
