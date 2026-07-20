#!/usr/bin/env bash
# Install OpenWindowManager as a per-user Launch Agent (no GUI, starts at login).
set -euo pipefail

LABEL="com.openwindowmanager"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
INSTALL_DIR="${HOME}/.local/bin"
BIN_PATH="${INSTALL_DIR}/OpenWindowManager"
PLIST_DIR="${HOME}/Library/LaunchAgents"
PLIST_PATH="${PLIST_DIR}/${LABEL}.plist"
LOG_DIR="${HOME}/Library/Logs/OpenWindowManager"
UID_NUM="$(id -u)"
DOMAIN="gui/${UID_NUM}"

echo "==> Building release binary…"
swift build -c release --package-path "${REPO_ROOT}"

BUILT="${REPO_ROOT}/.build/release/OpenWindowManager"
if [[ ! -x "${BUILT}" ]]; then
  echo "error: expected executable at ${BUILT}" >&2
  exit 1
fi

echo "==> Installing binary to ${BIN_PATH}"
mkdir -p "${INSTALL_DIR}" "${LOG_DIR}" "${PLIST_DIR}"
# Stop any existing agent so we can replace the binary safely.
if launchctl print "${DOMAIN}/${LABEL}" &>/dev/null; then
  echo "==> Unloading existing Launch Agent…"
  launchctl bootout "${DOMAIN}/${LABEL}" 2>/dev/null || true
fi
# Also stop a stray foreground copy if present.
if pgrep -x OpenWindowManager >/dev/null 2>&1; then
  echo "==> Stopping running OpenWindowManager process…"
  pkill -x OpenWindowManager 2>/dev/null || true
  sleep 0.3
fi

cp -f "${BUILT}" "${BIN_PATH}"
chmod 755 "${BIN_PATH}"
xattr -d com.apple.quarantine "${BIN_PATH}" 2>/dev/null || true

echo "==> Writing ${PLIST_PATH}"
cat > "${PLIST_PATH}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>${LABEL}</string>
	<key>ProgramArguments</key>
	<array>
		<string>${BIN_PATH}</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>ProcessType</key>
	<string>Interactive</string>
	<key>StandardOutPath</key>
	<string>${LOG_DIR}/openwindowmanager.out.log</string>
	<key>StandardErrorPath</key>
	<string>${LOG_DIR}/openwindowmanager.err.log</string>
</dict>
</plist>
EOF

echo "==> Loading Launch Agent (${DOMAIN}/${LABEL})…"
launchctl bootstrap "${DOMAIN}" "${PLIST_PATH}"
# Ensure it is enabled for future logins.
launchctl enable "${DOMAIN}/${LABEL}" 2>/dev/null || true

sleep 0.5
if launchctl print "${DOMAIN}/${LABEL}" &>/dev/null; then
  echo "==> Launch Agent is loaded."
else
  echo "warning: agent may not have loaded; check: launchctl print ${DOMAIN}/${LABEL}" >&2
fi

if pgrep -x OpenWindowManager >/dev/null 2>&1; then
  echo "==> OpenWindowManager is running (pid $(pgrep -x OpenWindowManager | tr '\n' ' '))."
else
  echo "warning: process not detected yet; see ${LOG_DIR}/openwindowmanager.err.log" >&2
fi

cat <<EOF

Installed.
  Binary:  ${BIN_PATH}
  Plist:   ${PLIST_PATH}
  Logs:    ${LOG_DIR}/

Accessibility:
  System Settings → Privacy & Security → Accessibility
  Enable "${BIN_PATH}" (or "OpenWindowManager").
  If hotkeys do nothing, remove any old Terminal/swift entry and re-add this binary.

Useful commands:
  launchctl print ${DOMAIN}/${LABEL}
  tail -f ${LOG_DIR}/openwindowmanager.err.log
  ${REPO_ROOT}/scripts/uninstall-launch-agent.sh
EOF
