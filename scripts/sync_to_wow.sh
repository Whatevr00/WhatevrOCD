#!/usr/bin/env bash
set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ADDON_NAME="$(basename "${SRC_DIR}")"

if [[ -n "${WOW_ADDON_DEST:-}" ]]; then
  DEST_DIR="${WOW_ADDON_DEST}"
elif [[ "$(uname -s)" == MINGW* || "$(uname -s)" == MSYS* || "$(uname -s)" == CYGWIN* ]]; then
  DEST_DIR="/c/Program Files (x86)/World of Warcraft/_retail_/Interface/AddOns/${ADDON_NAME}"
else
  DEST_DIR="/Applications/World of Warcraft/_retail_/Interface/AddOns/${ADDON_NAME}"
fi

mkdir -p "${DEST_DIR}"

if command -v rsync >/dev/null 2>&1; then
  rsync -a --delete \
    --exclude='.git/' \
    --exclude='.gitignore' \
    --exclude='.github/' \
    --exclude='.agents/' \
    --exclude='.codex/' \
    --exclude='.DS_Store' \
    --exclude='AGENTS.md' \
    --exclude='Sample/' \
    --exclude='scripts/' \
    --exclude='tests/' \
    --exclude='update_all_addons_toc_commit_tag_prompt.md' \
    --exclude='*.swp' \
    "${SRC_DIR}/" "${DEST_DIR}/"
else
  case "${DEST_DIR//\\//}" in
    */"${ADDON_NAME}") ;;
    *)
      echo "Refusing to delete destination contents outside ${ADDON_NAME}: ${DEST_DIR}" >&2
      exit 1
      ;;
  esac

  find "${DEST_DIR}" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
  tar \
    --exclude='./.git' \
    --exclude='./.gitignore' \
    --exclude='./.github' \
    --exclude='./.agents' \
    --exclude='./.codex' \
    --exclude='./.DS_Store' \
    --exclude='./AGENTS.md' \
    --exclude='./Sample' \
    --exclude='./scripts' \
    --exclude='./tests' \
    --exclude='./update_all_addons_toc_commit_tag_prompt.md' \
    --exclude='*.swp' \
    -cf - -C "${SRC_DIR}" . | tar -xf - -C "${DEST_DIR}"
fi

echo "[${ADDON_NAME}] Synced to ${DEST_DIR}"
