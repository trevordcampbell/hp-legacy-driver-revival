#!/bin/bash
# hp-legacy-driver-patcher.sh
# Generic local patcher for legacy HP macOS printer-driver packages.
#
# What it does:
#   - Downloads Apple's HP 5.1.1 printer-driver DMG by default, or accepts a
#     local HP/Apple .pkg or .dmg.
#   - Expands the installer package.
#   - Patches installer metadata so modern macOS / Apple Silicon can run it.
#   - Rebuilds a local patched .pkg.
#   - Optionally installs it.
#
# What it does NOT do:
#   - It does not contain or redistribute Apple/HP driver binaries.
#   - It does not modify printer driver payload binaries.
#   - It cannot make drivers work if their binaries are technically incompatible
#     with your Mac/printer connection method.

set -euo pipefail

DEFAULT_HP_DMG_URL="https://updates.cdn-apple.com/2021/macos/071-46903-20211101-0BD2764A-901C-41BA-9573-C17B8FDC4D90/HewlettPackardPrinterDrivers.dmg"
DEFAULT_NAME="HP-Legacy-Printer-Drivers-macOS-Patched"
DEFAULT_MAX_MACOS="99.0"

INPUT=""
URL="${DEFAULT_HP_DMG_URL}"
OUT_DIR="${HOME}/Downloads/hp-legacy-driver-revival"
NAME="${DEFAULT_NAME}"
MAX_MACOS="${DEFAULT_MAX_MACOS}"
INSTALL_AFTER="0"
NO_ROSETTA="0"
AGGRESSIVE="0"
LIST_INSTALLED_MODELS="0"
KEEP_WORK="0"

log() { printf '%s\n' "$*"; }
err() { printf 'ERROR: %s\n' "$*" >&2; }

usage() {
  cat <<USAGE
HP Legacy Driver Revival — generic HP macOS driver package patcher

Usage:
  ./hp-legacy-driver-patcher.sh [options]

Default behavior:
  Downloads Apple's official HP 5.1.1 driver DMG, patches the installer package,
  and writes a patched .pkg to ~/Downloads/hp-legacy-driver-revival.

Options:
  --input PATH              Local .pkg or .dmg to patch instead of downloading.
  --url URL                 Driver DMG/pkg URL to download. Defaults to Apple's HP 5.1.1 DMG.
  --output-dir DIR          Output/work directory. Default: ~/Downloads/hp-legacy-driver-revival.
  --name NAME               Base name for patched package.
  --max-macos VERSION       Replacement upper macOS cap. Default: 99.0.
  --install                 Install the patched package after building it.
  --aggressive              Also neutralize common installation-check failure strings.
                            Use if a package still says it cannot install.
  --no-rosetta              Do not attempt Rosetta 2 installation/check on Apple Silicon.
  --keep-work               Keep expanded package work directory for debugging.
  --list-installed-models   List HP printer drivers already visible to CUPS, then exit.
  -h, --help                Show this help.

Examples:
  # Broad/default path for old HP printers covered by Apple's HP 5.1.1 package:
  ./hp-legacy-driver-patcher.sh --install

  # Patch a local legacy HP package:
  ./hp-legacy-driver-patcher.sh --input ~/Downloads/SomeOldHPDriver.pkg --install

  # Patch a local legacy HP DMG:
  ./hp-legacy-driver-patcher.sh --input ~/Downloads/SomeOldHPDriver.dmg

  # If the installer still refuses on a future macOS:
  ./hp-legacy-driver-patcher.sh --aggressive --install
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --input)
      INPUT="${2:-}"; shift 2 ;;
    --url)
      URL="${2:-}"; shift 2 ;;
    --output-dir)
      OUT_DIR="${2:-}"; shift 2 ;;
    --name)
      NAME="${2:-}"; shift 2 ;;
    --max-macos)
      MAX_MACOS="${2:-}"; shift 2 ;;
    --install)
      INSTALL_AFTER="1"; shift ;;
    --aggressive)
      AGGRESSIVE="1"; shift ;;
    --no-rosetta)
      NO_ROSETTA="1"; shift ;;
    --keep-work)
      KEEP_WORK="1"; shift ;;
    --list-installed-models)
      LIST_INSTALLED_MODELS="1"; shift ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      err "Unknown option: $1"; usage; exit 2 ;;
  esac
done

if [[ "${LIST_INSTALLED_MODELS}" == "1" ]]; then
  log "HP printer drivers currently visible to CUPS:"
  if command -v lpinfo >/dev/null 2>&1; then
    lpinfo -m 2>/dev/null | grep -Ei '(^|/)hp|hewlett|laserjet|officejet|photosmart|deskjet|pagewide' || true
  else
    err "lpinfo not found. Run this on macOS with CUPS installed."
    exit 1
  fi
  exit 0
fi

if [[ "$(uname -s)" != "Darwin" ]]; then
  err "This patcher must be run on macOS because it uses hdiutil and pkgutil."
  exit 1
fi

mkdir -p "${OUT_DIR}"
WORK_DIR="${OUT_DIR}/expanded-pkg"
DOWNLOAD_PATH="${OUT_DIR}/downloaded-driver"
PATCHED_PKG="${OUT_DIR}/${NAME}.pkg"
MOUNT_DIR=""

cleanup() {
  if [[ -n "${MOUNT_DIR}" && -d "${MOUNT_DIR}" ]]; then
    hdiutil detach "${MOUNT_DIR}" -quiet >/dev/null 2>&1 || true
    rmdir "${MOUNT_DIR}" >/dev/null 2>&1 || true
  fi
  if [[ "${KEEP_WORK}" != "1" ]]; then
    rm -rf "${WORK_DIR}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

if [[ "$(uname -m)" == "arm64" && "${NO_ROSETTA}" != "1" ]]; then
  log "Checking Rosetta 2 for Intel-era HP driver components..."
  if ! /usr/bin/pgrep oahd >/dev/null 2>&1; then
    log "Installing Rosetta 2 if needed. You may be prompted by macOS..."
    /usr/sbin/softwareupdate --install-rosetta --agree-to-license || true
  fi
fi

resolve_input() {
  local src="${INPUT}"
  if [[ -z "${src}" ]]; then
    local ext="dmg"
    case "${URL}" in
      *.pkg|*.pkg\?*) ext="pkg" ;;
      *.dmg|*.dmg\?*) ext="dmg" ;;
    esac
    DOWNLOAD_PATH="${OUT_DIR}/driver-download.${ext}"
    if [[ ! -f "${DOWNLOAD_PATH}" ]]; then
      log "Downloading driver package from: ${URL}"
      /usr/bin/curl -L --fail --progress-bar -o "${DOWNLOAD_PATH}" "${URL}"
    else
      log "Using existing download: ${DOWNLOAD_PATH}"
    fi
    src="${DOWNLOAD_PATH}"
  fi

  if [[ ! -e "${src}" ]]; then
    err "Input not found: ${src}"
    exit 1
  fi

  case "${src}" in
    *.pkg)
      printf '%s\n' "${src}"
      ;;
    *.dmg)
      MOUNT_DIR="$(mktemp -d /tmp/hp-legacy-driver-revival.XXXXXX)"
      log "Mounting DMG: ${src}"
      hdiutil attach "${src}" -nobrowse -readonly -mountpoint "${MOUNT_DIR}" -quiet
      local hp_pkg=""
      hp_pkg="$(find "${MOUNT_DIR}" -maxdepth 3 -name 'HewlettPackardPrinterDrivers.pkg' -type d -o -name 'HewlettPackardPrinterDrivers.pkg' -type f 2>/dev/null | head -n 1 || true)"
      if [[ -z "${hp_pkg}" ]]; then
        hp_pkg="$(find "${MOUNT_DIR}" -maxdepth 3 -name '*.pkg' 2>/dev/null | head -n 1 || true)"
      fi
      if [[ -z "${hp_pkg}" ]]; then
        err "No .pkg found inside DMG. This may be a firmware updater, not a driver installer."
        exit 1
      fi
      log "Found package inside DMG: ${hp_pkg}"
      local copied="${OUT_DIR}/original-$(basename "${hp_pkg}")"
      rm -rf "${copied}"
      cp -R "${hp_pkg}" "${copied}"
      printf '%s\n' "${copied}"
      ;;
    *)
      err "Input must be a .pkg or .dmg: ${src}"
      exit 1
      ;;
  esac
}

ORIG_PKG="$(resolve_input | tail -n 1)"

rm -rf "${WORK_DIR}" "${PATCHED_PKG}"

log "Expanding package: ${ORIG_PKG}"
pkgutil --expand "${ORIG_PKG}" "${WORK_DIR}"

DIST="${WORK_DIR}/Distribution"
if [[ ! -f "${DIST}" ]]; then
  err "No Distribution file found. This does not look like a flat macOS installer package that pkgutil can patch."
  exit 1
fi

cp "${DIST}" "${DIST}.original"

log "Patching Distribution metadata..."

# 1) Apple Silicon host architecture gate.
if grep -q 'hostArchitectures=' "${DIST}"; then
  /usr/bin/perl -0pi -e 's/hostArchitectures="([^"]*)"/my $a=$1; $a =~ m{(^|,)arm64(,|$)} ? qq(hostArchitectures="$a") : qq(hostArchitectures="$a,arm64")/ge' "${DIST}"
  log "  - Ensured hostArchitectures includes arm64"
else
  log "  - No hostArchitectures attribute found; leaving architecture gates alone"
fi

# 2) Raise common upper macOS version caps. This is intentionally broad.
# It targets the strings commonly used as maximum-version sentinels in old Apple/HP Distribution files.
# It avoids replacing 10.0/10.5/10.6-style minimum version checks.
for cap in 10.14 10.15 11.0 12.0 13.0 14.0 15.0 16.0 26.0 27.0; do
  if grep -q "${cap}" "${DIST}"; then
    /usr/bin/perl -0pi -e "s/(?<![0-9.])${cap//./\\.}(?![0-9.])/${MAX_MACOS}/g" "${DIST}"
    log "  - Raised version sentinel ${cap} -> ${MAX_MACOS}"
  fi
done

# 3) Some Distribution files contain explicit failure messages/check functions.
# The aggressive pass is opt-in because it is intentionally more forceful.
if [[ "${AGGRESSIVE}" == "1" ]]; then
  log "  - Applying aggressive installer-check bypasses"
  /usr/bin/perl -0pi -e 's/return\s+false\s*;/return true;/g' "${DIST}"
  /usr/bin/perl -0pi -e 's/my\.result\.type\s*=\s*\x27Fatal\x27/my.result.type = \x27Warning\x27/g' "${DIST}"
  /usr/bin/perl -0pi -e 's/my\.result\.type\s*=\s*"Fatal"/my.result.type = "Warning"/g' "${DIST}"
fi

if cmp -s "${DIST}" "${DIST}.original"; then
  log "WARNING: Distribution file was unchanged. The package may already be patched or may use different checks."
else
  log "Patch diff summary:"
  diff -u "${DIST}.original" "${DIST}" | sed -n '1,140p' || true
fi

log "Rebuilding patched package: ${PATCHED_PKG}"
pkgutil --flatten "${WORK_DIR}" "${PATCHED_PKG}"

log ""
log "Done. Patched package created:"
log "  ${PATCHED_PKG}"

if [[ "${INSTALL_AFTER}" == "1" ]]; then
  log "Installing patched package..."
  sudo installer -pkg "${PATCHED_PKG}" -target /
  log "Install complete."
fi

log ""
log "Next steps:"
log "  1. Open System Settings > Printers & Scanners."
log "  2. Add your printer."
log "  3. In 'Use' / 'Select Software', pick the closest HP driver by model family."
log "  4. To list installed HP drivers later, run:"
log "     ./hp-legacy-driver-patcher.sh --list-installed-models"
