#!/usr/bin/env bash
# lock: empaqueta y cifra el staging en el bundle age.
# Staging de mantenimiento: /dev/shm por defecto.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/lib-frase.sh
source "$SCRIPT_DIR/../lib/lib-frase.sh"

SECRETS_SRC="${AUR_SECRETS_STAGING:-/dev/shm/aur-secrets-staging}"
OUTPUT_FILE="${AUR_SECRETS_BUNDLE:-}"

if [[ $# -ge 1 && -n "${1:-}" ]]; then
  SECRETS_SRC="$1"
fi
if [[ $# -ge 2 && -n "${2:-}" ]]; then
  OUTPUT_FILE="$2"
fi

if ! command -v age >/dev/null 2>&1; then
  echo "ERROR: 'age' no está instalado." >&2
  exit 1
fi

if [[ -z "$OUTPUT_FILE" ]]; then
  echo "ERROR: falta el bundle de salida (--bundle o AUR_SECRETS_BUNDLE)." >&2
  exit 1
fi

if [[ ! -d "$SECRETS_SRC" ]]; then
  echo "ERROR: Directorio de secretos no encontrado: $SECRETS_SRC" >&2
  exit 1
fi

echo "=================================================================="
echo "          CIFRADO DE SECRETOS DEL SISTEMA CON AGE                 "
echo "=================================================================="
echo "Origen: $SECRETS_SRC"
echo "Destino: $OUTPUT_FILE"
echo ""

echo "[1/3] Empaquetando, verificando contraseña y cifrando..."
mkdir -p "$(dirname "$OUTPUT_FILE")"
set +e
cifrar_paquete_seguro "$SECRETS_SRC" "$OUTPUT_FILE"
RC=$?
set -e
[[ $RC -eq 0 ]] || exit "$RC"
echo "[2/3] Paquete verificado y reemplazado."

echo "[3/3] Protegiendo permisos de salida..."
chmod 600 "$OUTPUT_FILE"

echo ""
echo "[✓] Secretos cifrados exitosamente en: $OUTPUT_FILE"
echo "    Tamaño: $(du -sh "$OUTPUT_FILE" | cut -f1)"
