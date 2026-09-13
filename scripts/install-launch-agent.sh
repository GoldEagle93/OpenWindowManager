#!/usr/bin/env bash
# Install OpenWindowManager as a per-user Launch Agent (no GUI, starts at login).
set -euo pipefail

LABEL="com.openwindowmanager"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="${HOME}/Applications/OpenWindowManager.app"
APP_BIN="${APP_DIR}/Contents/MacOS/OpenWindowManager"
LINK_DIR="${HOME}/.local/bin"
LINK_PATH="${LINK_DIR}/OpenWindowManager"
PLIST_DIR="${HOME}/Library/LaunchAgents"
PLIST_PATH="${PLIST_DIR}/${LABEL}.plist"
LOG_DIR="${HOME}/Library/Logs/OpenWindowManager"
UID_NUM="$(id -u)"
DOMAIN="gui/${UID_NUM}"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

echo "==> Building release binary…"
swift build -c release --package-path "${REPO_ROOT}"

BUILT="${REPO_ROOT}/.build/release/OpenWindowManager"
if [[ ! -x "${BUILT}" ]]; then
  echo "error: expected executable at ${BUILT}" >&2
  exit 1
fi

echo "==> Stopping existing Launch Agent (if any)…"
if launchctl print "${DOMAIN}/${LABEL}" &>/dev/null; then
  launchctl bootout "${DOMAIN}/${LABEL}" 2>/dev/null || true
fi
if pgrep -x OpenWindowManager >/dev/null 2>&1; then
  pkill -x OpenWindowManager 2>/dev/null || true
  sleep 0.3
fi

# Drop the old bare-binary install so Accessibility is not confused by two copies.
OLD_BIN="${HOME}/.local/bin/OpenWindowManager"
if [[ -f "${OLD_BIN}" && ! -L "${OLD_BIN}" ]]; then
  echo "==> Removing old binary at ${OLD_BIN}"
  rm -f "${OLD_BIN}"
fi

echo "==> Installing ${APP_DIR}"
rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS" "${LOG_DIR}" "${PLIST_DIR}" "${LINK_DIR}" "${HOME}/Applications"
cp "${REPO_ROOT}/scripts/Info.plist" "${APP_DIR}/Contents/Info.plist"
cp "${BUILT}" "${APP_BIN}"
chmod 755 "${APP_BIN}"
printf 'APPL????' > "${APP_DIR}/Contents/PkgInfo"
xattr -cr "${APP_DIR}" 2>/dev/null || true

# Ad-hoc sign with a stable bundle identifier so System Settings can target the app.
# Each rebuild still needs Accessibility re-approved (cdhash changes); the installer
# walks through that below.
codesign --force --sign - --identifier "${LABEL}" --timestamp=none "${APP_BIN}"
codesign --force --sign - --identifier "${LABEL}" --timestamp=none "${APP_DIR}"

ln -sfn "${APP_BIN}" "${LINK_PATH}"

if [[ -x "${LSREGISTER}" ]]; then
  "${LSREGISTER}" -f "${APP_DIR}" >/dev/null 2>&1 || true
fi

# Drop a stale Settings toggle for this bundle (same name, old signature).
# Checking AX from Terminal is misleading — Terminal may already be trusted.
tccutil reset Accessibility "${LABEL}" >/dev/null 2>&1 || true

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
		<string>${APP_BIN}</string>
	</array>
	<key>AssociatedBundleIdentifiers</key>
	<array>
		<string>${LABEL}</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>LimitLoadToSessionType</key>
	<string>Aqua</string>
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
launchctl enable "${DOMAIN}/${LABEL}" 2>/dev/null || true

sleep 0.5
if launchctl print "${DOMAIN}/${LABEL}" &>/dev/null; then
  echo "==> Launch Agent is loaded."
else
  echo "warning: agent may not have loaded; check: launchctl print ${DOMAIN}/${LABEL}" >&2
fi

SETTINGS_URL="x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
open "${SETTINGS_URL}" 2>/dev/null \
  || open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility" 2>/dev/null \
  || true

cat <<EOF

Installed.
  App:     ${APP_DIR}
  CLI:     ${LINK_PATH}
  Plist:   ${PLIST_PATH}
  Logs:    ${LOG_DIR}/

Accessibility (required after every reinstall):
  System Settings → Privacy & Security → Accessibility just opened.

  1. Turn OFF and remove every OpenWindowManager entry
     (including ~/.local/bin/OpenWindowManager and Terminal, if listed).
  2. Click + and add:
       ${APP_DIR}
  3. Turn it ON.

macOS keys this permission to the binary's signature. Replacing the app
makes an old "on" toggle look granted when it is not — that is why hotkeys
kept asking.

EOF

if [[ -t 0 ]]; then
  echo "After the toggle is ON, press Enter to restart OpenWindowManager."
  read -r _
  echo "==> Restarting Launch Agent…"
  launchctl kickstart -k "${DOMAIN}/${LABEL}" 2>/dev/null \
    || (launchctl bootout "${DOMAIN}/${LABEL}" 2>/dev/null || true; launchctl bootstrap "${DOMAIN}" "${PLIST_PATH}")
  sleep 0.8
  if "${APP_BIN}" --check-accessibility; then
    echo "==> Accessibility is granted. Hotkeys should work."
  else
    echo "warning: Accessibility still reports untrusted." >&2
    echo "  Confirm ${APP_DIR} is listed AND enabled, then:" >&2
    echo "  launchctl kickstart -k ${DOMAIN}/${LABEL}" >&2
  fi
else
  echo "Restart after enabling Accessibility:"
  echo "  launchctl kickstart -k ${DOMAIN}/${LABEL}"
fi

echo
echo "Useful commands:"
echo "  launchctl print ${DOMAIN}/${LABEL}"
echo "  tail -f ${LOG_DIR}/openwindowmanager.err.log"
echo "  ${REPO_ROOT}/scripts/uninstall-launch-agent.sh"
