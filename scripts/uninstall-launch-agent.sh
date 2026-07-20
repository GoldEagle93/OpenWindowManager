#!/usr/bin/env bash
# Stop and remove the OpenWindowManager Launch Agent.
set -euo pipefail

LABEL="com.openwindowmanager"
BIN_PATH="${HOME}/.local/bin/OpenWindowManager"
PLIST_PATH="${HOME}/Library/LaunchAgents/${LABEL}.plist"
LOG_DIR="${HOME}/Library/Logs/OpenWindowManager"
UID_NUM="$(id -u)"
DOMAIN="gui/${UID_NUM}"

echo "==> Unloading Launch Agent (if loaded)…"
if launchctl print "${DOMAIN}/${LABEL}" &>/dev/null; then
  launchctl bootout "${DOMAIN}/${LABEL}" 2>/dev/null || true
fi
launchctl disable "${DOMAIN}/${LABEL}" 2>/dev/null || true

if pgrep -x OpenWindowManager >/dev/null 2>&1; then
  echo "==> Stopping OpenWindowManager…"
  pkill -x OpenWindowManager 2>/dev/null || true
fi

if [[ -f "${PLIST_PATH}" ]]; then
  echo "==> Removing ${PLIST_PATH}"
  rm -f "${PLIST_PATH}"
fi

REMOVE_BIN=0
if [[ "${1:-}" == "--remove-binary" ]]; then
  REMOVE_BIN=1
fi

if [[ "${REMOVE_BIN}" -eq 1 && -f "${BIN_PATH}" ]]; then
  echo "==> Removing ${BIN_PATH}"
  rm -f "${BIN_PATH}"
else
  echo "==> Leaving binary in place: ${BIN_PATH}"
  echo "    (pass --remove-binary to delete it)"
fi

echo "==> Done."
echo "    Logs (if any): ${LOG_DIR}"
echo "    You can remove Accessibility entry for OpenWindowManager in System Settings if desired."
