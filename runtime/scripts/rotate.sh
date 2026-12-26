#!/usr/bin/env bash
# rotate: cambia la frase a propósito (RECIFRAR_NUEVA_CLAVE=1).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export RECIFRAR_NUEVA_CLAVE=1
exec bash "$SCRIPT_DIR/lock.sh" "$@"
