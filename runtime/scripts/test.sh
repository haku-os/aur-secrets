#!/usr/bin/env bash
# test: verifica que la frase descifra el bundle sin modificar el sistema.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/lib-frase.sh
source "$SCRIPT_DIR/../lib/lib-frase.sh"

ENCRYPTED_FILE="${AUR_SECRETS_BUNDLE:-}"
if [[ $# -ge 1 && -n "${1:-}" ]]; then
  ENCRYPTED_FILE="$1"
fi

if ! command -v age >/dev/null 2>&1; then
  echo "ERROR: 'age' no está instalado en el sistema." >&2
  exit 1
fi

if [[ -z "$ENCRYPTED_FILE" || ! -f "$ENCRYPTED_FILE" ]]; then
  echo "ERROR: Archivo cifrado no encontrado: ${ENCRYPTED_FILE:-<vacío>}" >&2
  exit 1
fi

echo "=================================================================="
echo "      PRUEBA DE DESCIFRADO Y VALIDACIÓN DE CONTRASEÑA             "
echo "=================================================================="
echo "• Archivo objetivo: $ENCRYPTED_FILE"
echo "• Tamaño cifrado:   $(du -sh "$ENCRYPTED_FILE" | cut -f1)"
echo ""
echo "Esta prueba se realiza 100% en memoria volátil (/dev/shm)."
echo "NO modifica ni altera ningún archivo del sistema ni de tus usuarios."
echo "------------------------------------------------------------------"

TMP_DIR="$(mktemp -d --tmpdir=/dev/shm test-age-XXXXXX)"
chmod 700 "$TMP_DIR"
lf_registrar "$TMP_DIR"

descifro=1
if [[ -n "${AGE_PASSPHRASE:-}" ]]; then
  if age_descifrar "$AGE_PASSPHRASE" "$TMP_DIR/bundle.tar.gz" "$ENCRYPTED_FILE"; then
    descifro=0
  fi
else
  if age -d -o "$TMP_DIR/bundle.tar.gz" "$ENCRYPTED_FILE"; then
    descifro=0
  fi
fi

if [[ $descifro -ne 0 ]]; then
  echo ""
  echo "=================================================================="
  echo "  Contraseña incorrecta o fallo en el descifrado con age.         "
  echo "=================================================================="
  exit 1
fi

echo ""
echo "=================================================================="
echo "  ÉXITO: CONTRASEÑA CORRECTA Y RECONOCIDA POR AGE                 "
echo "=================================================================="
echo ""
echo "[1/2] Verificando integridad del paquete tar.gz..."

if tar -tzf "$TMP_DIR/bundle.tar.gz" >"$TMP_DIR/lista_archivos.txt"; then
  TOTAL_FILES=$(wc -l <"$TMP_DIR/lista_archivos.txt" | tr -d ' ')
  echo "      [✓] Integridad de compresión: OK"
  echo "      [✓] Archivos y elementos contenidos: $TOTAL_FILES"
  echo ""
  echo "[2/2] Verificando presencia de componentes clave:"
  for pattern in "rclone/rclone.conf" ".ssh/id_ed25519" "gh/hosts.yml" "honcho/api-key" ".gnupg" "keyrings"; do
    if grep -q "$pattern" "$TMP_DIR/lista_archivos.txt"; then
      echo "      [✓] $pattern"
    else
      echo "      [ ] $pattern"
    fi
  done
  echo ""
  echo "=================================================================="
  echo " El paquete está íntegro, descifrable y listo para su uso.        "
  echo " (La memoria RAM temporal se libera al salir).                    "
  echo "=================================================================="
  exit 0
fi

echo "ERROR: El archivo tar.gz presenta inconsistencias." >&2
exit 1
