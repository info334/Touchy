#!/usr/bin/env bash
# scripts/package.sh — Empaquetado local de Touchy via swift build
#
# ADVERTENCIA: Este script usa `swift build -c release`, que genera solo el
# ejecutable CLI (no el .app bundle con GUI, icono, Info.plist ni recursos).
# El build canónico para distribución es Xcode (TouchClaude.xcodeproj).
# Usa este script únicamente para verificar que el código compila en release
# o para pruebas de CI que no requieran el bundle completo.
#
# Para el build de distribución real, sigue docs/RELEASE-BUILD.md.
#
# Uso:
#   ./scripts/package.sh              # build + dist/
#   ./scripts/package.sh --clean      # limpia .build/ antes de compilar
#   ./scripts/package.sh --zip        # genera zip del bundle .app si existe

set -euo pipefail

# ---------------------------------------------------------------------------
# Configuración
# ---------------------------------------------------------------------------
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION_FILE="${REPO_ROOT}/VERSION"
DIST_DIR="${REPO_ROOT}/dist"
BUILD_DIR="${REPO_ROOT}/.build/release"
APP_BUNDLE="${REPO_ROOT}/Touchy.app"  # bundle pre-existente (build de Xcode)
BINARY_NAME="Touchy"

# Leer versión desde VERSION o Info.plist
if [[ -f "${VERSION_FILE}" ]]; then
    VERSION="$(cat "${VERSION_FILE}" | tr -d '[:space:]')"
else
    VERSION="unknown"
fi

# ---------------------------------------------------------------------------
# Colores para output
# ---------------------------------------------------------------------------
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

log()  { echo -e "${BLUE}[package.sh]${NC} $*"; }
ok()   { echo -e "${GREEN}[OK]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
err()  { echo -e "${RED}[ERROR]${NC} $*" >&2; }

# ---------------------------------------------------------------------------
# Advertencia inicial sobre limitaciones del build CLI
# ---------------------------------------------------------------------------
warn "============================================================"
warn "  BUILD CLI — NO es el build de distribucion"
warn "  swift build genera solo el ejecutable, no el .app bundle."
warn "  Para distribucion real, usa Xcode: docs/RELEASE-BUILD.md"
warn "============================================================"
echo

# ---------------------------------------------------------------------------
# Parsear argumentos
# ---------------------------------------------------------------------------
DO_CLEAN=false
DO_ZIP=false

for arg in "$@"; do
    case "${arg}" in
        --clean) DO_CLEAN=true ;;
        --zip)   DO_ZIP=true ;;
        --help)
            echo "Uso: $0 [--clean] [--zip]"
            echo "  --clean  Limpia .build/ antes de compilar"
            echo "  --zip    Genera zip del .app bundle si existe en la raiz"
            exit 0
            ;;
        *)
            err "Argumento desconocido: ${arg}"
            exit 1
            ;;
    esac
done

# ---------------------------------------------------------------------------
# 1. Limpieza opcional
# ---------------------------------------------------------------------------
if [[ "${DO_CLEAN}" == true ]]; then
    log "Limpiando .build/ ..."
    swift package clean
    ok "Limpieza completada."
fi

# ---------------------------------------------------------------------------
# 2. Verificaciones previas al build
# ---------------------------------------------------------------------------
log "Verificando entorno..."

if ! command -v swift &>/dev/null; then
    err "swift no encontrado en PATH. Instala Xcode Command Line Tools:"
    err "  xcode-select --install"
    exit 1
fi

SWIFT_VERSION="$(swift --version 2>&1 | head -1)"
log "  ${SWIFT_VERSION}"

# Confirmar que estamos en la raiz del repo
if [[ ! -f "${REPO_ROOT}/Package.swift" ]]; then
    err "No se encontro Package.swift en ${REPO_ROOT}"
    err "Ejecuta el script desde la raiz del repositorio o desde scripts/"
    exit 1
fi

ok "Entorno verificado."

# ---------------------------------------------------------------------------
# 3. Build de release
# ---------------------------------------------------------------------------
log "Ejecutando: swift build -c release ..."
cd "${REPO_ROOT}"

if swift build -c release 2>&1; then
    ok "Build completado: ${BUILD_DIR}/${BINARY_NAME}"
else
    err "Build fallido. Revisa los errores arriba."
    exit 1
fi

# ---------------------------------------------------------------------------
# 4. Copiar binario a dist/
# ---------------------------------------------------------------------------
log "Preparando directorio dist/ ..."
rm -rf "${DIST_DIR}"
mkdir -p "${DIST_DIR}"

BINARY_PATH="${BUILD_DIR}/${BINARY_NAME}"

if [[ -f "${BINARY_PATH}" ]]; then
    cp "${BINARY_PATH}" "${DIST_DIR}/${BINARY_NAME}"
    ok "Binario copiado: dist/${BINARY_NAME}"
    log "  Arquitectura: $(file "${DIST_DIR}/${BINARY_NAME}" | cut -d: -f2 | xargs)"
    log "  Tamaño:       $(du -sh "${DIST_DIR}/${BINARY_NAME}" | cut -f1)"
else
    err "No se encontro el binario en ${BINARY_PATH}"
    exit 1
fi

# ---------------------------------------------------------------------------
# 5. Copiar .app bundle si existe (generado por Xcode previamente)
# ---------------------------------------------------------------------------
if [[ -d "${APP_BUNDLE}" ]]; then
    log "Encontrado .app bundle (build de Xcode): copiando a dist/ ..."
    cp -R "${APP_BUNDLE}" "${DIST_DIR}/Touchy.app"
    ok "Bundle copiado: dist/Touchy.app"

    # Zip del bundle si se solicita
    if [[ "${DO_ZIP}" == true ]]; then
        ZIP_NAME="Touchy-${VERSION}.zip"
        log "Generando zip: dist/${ZIP_NAME} ..."
        cd "${DIST_DIR}"
        ditto -c -k --sequesterRsrc --keepParent "Touchy.app" "${ZIP_NAME}"
        ok "Zip generado: dist/${ZIP_NAME}"
        log "  SHA-256: $(shasum -a 256 "${ZIP_NAME}" | awk '{print $1}')"
        cd "${REPO_ROOT}"
    fi
else
    warn "No se encontro Touchy.app en la raiz del repo."
    warn "El .app bundle solo se genera con Xcode (Product → Archive)."
    warn "Para distribucion, sigue docs/RELEASE-BUILD.md"
    if [[ "${DO_ZIP}" == true ]]; then
        warn "--zip ignorado: no hay bundle .app que empaquetar."
    fi
fi

# ---------------------------------------------------------------------------
# 6. Resumen final
# ---------------------------------------------------------------------------
echo
log "============================================================"
ok "Empaquetado completado — Touchy v${VERSION}"
log "  Binario CLI:  dist/${BINARY_NAME}"
[[ -d "${DIST_DIR}/Touchy.app" ]] && log "  Bundle .app:  dist/Touchy.app"
[[ "${DO_ZIP}" == true && -f "${DIST_DIR}/Touchy-${VERSION}.zip" ]] && \
    log "  Zip:          dist/Touchy-${VERSION}.zip"
log "============================================================"
warn "Recuerda: este binario NO esta firmado ni notarizado."
warn "Para distribucion publica usa Xcode: docs/RELEASE-BUILD.md"
