#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SERVICE_NAME="antigravity-rules-sync.service"
SERVICE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
SERVICE_FILE="$SERVICE_DIR/$SERVICE_NAME"

chmod +x "$SCRIPT_DIR/sync.sh" "$SCRIPT_DIR/watch-linux.sh" "$SCRIPT_DIR/setup-linux.sh"

echo "==> Antigravity rules directory: $REPO_DIR"

# Run one sync test first to verify Git credentials work
echo "==> Running initial sync..."
"$SCRIPT_DIR/sync.sh"

if command -v systemctl >/dev/null 2>&1 && systemctl --user status >/dev/null 2>&1; then
  mkdir -p "$SERVICE_DIR"
  cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=Antigravity Global Rules Real-Time Git Sync
After=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/env bash "$SCRIPT_DIR/watch-linux.sh"
Restart=always
RestartSec=5
Environment=PULL_INTERVAL=60
Environment=DEBOUNCE_SECONDS=3

[Install]
WantedBy=default.target
EOF

  systemctl --user daemon-reload
  systemctl --user enable --now "$SERVICE_NAME"
  echo "==> systemd user service '$SERVICE_NAME' enabled and started!"
  echo "    Check status: systemctl --user status $SERVICE_NAME"
else
  echo "==> systemd --user is unavailable; installing a 1-minute crontab sync job instead..."
  CRON_LINE="* * * * * /usr/bin/env bash \"$SCRIPT_DIR/sync.sh\" >/dev/null 2>&1"
  (crontab -l 2>/dev/null | grep -vF "$SCRIPT_DIR/sync.sh" || true; echo "$CRON_LINE") | crontab -
  echo "==> Crontab entry installed (syncs every minute)."
fi

if ! command -v inotifywait >/dev/null 2>&1; then
  echo ""
  echo "TIP: For instant (<3s) local push on file save, optionally install inotify-tools:"
  echo "     Ubuntu/Debian: sudo apt install -y inotify-tools"
  echo "     Fedora/RHEL:   sudo dnf install -y inotify-tools"
  echo "     Arch Linux:    sudo pacman -S inotify-tools"
fi

echo ""
echo "Log file: $SCRIPT_DIR/sync.log"
