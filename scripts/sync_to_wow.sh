#!/usr/bin/env bash
set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST_DIR="${WOW_ADDON_DEST:-/Applications/World of Warcraft/_retail_/Interface/AddOns/WhatevrOCD}"

mkdir -p "${DEST_DIR}"

rsync -a --delete \
  --exclude='.git/' \
  --exclude='.github/' \
  --exclude='.DS_Store' \
  --exclude='Sample/' \
  --exclude='scripts/' \
  --exclude='*.swp' \
  "${SRC_DIR}/" "${DEST_DIR}/"

echo "[WhatevrOCD] Synced to ${DEST_DIR}"
