#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SYNC_SCRIPT="$SCRIPT_DIR/sync.sh"
LOG_FILE="$SCRIPT_DIR/sync.log"
PULL_INTERVAL="${PULL_INTERVAL:-60}"
DEBOUNCE_SECONDS="${DEBOUNCE_SECONDS:-3}"

log() {
  local ts
  ts="$(date '+%Y-%m-%d %H:%M:%S')"
  printf '[%s] [WATCH] %s\n' "$ts" "$1" >> "$LOG_FILE"
}

log "Linux watcher started (PID=$$, PullInterval=${PULL_INTERVAL}s, Debounce=${DEBOUNCE_SECONDS}s)"

# Initial sync on startup
"$SYNC_SCRIPT" || true

if command -v inotifywait >/dev/null 2>&1; then
  log "Using inotifywait for instant local change detection."
  while true; do
    # Wait up to PULL_INTERVAL seconds for any file change outside .git and runtime logs/locks
    if inotifywait -q -r -t "$PULL_INTERVAL" \
      --exclude '(/\.git(/|$)|/\.sync/.*\.(log|lock|pid)$)' \
      -e modify,create,delete,move "$REPO_DIR" >/dev/null 2>&1; then
      # Debounce rapid editor writes
      sleep "$DEBOUNCE_SECONDS"
    fi
    "$SYNC_SCRIPT" || true
  done
else
  log "inotifywait not found; using lightweight polling fallback (5s local check, ${PULL_INTERVAL}s remote pull)."
  LAST_PULL=0
  LAST_SIG=""
  while true; do
    NOW="$(date +%s)"
    CUR_SIG="$(git -C "$REPO_DIR" status --porcelain 2>/dev/null | sha256sum | awk '{print $1}')"
    if [ -n "$CUR_SIG" ] && [ "$CUR_SIG" != "$LAST_SIG" ]; then
      sleep "$DEBOUNCE_SECONDS"
      "$SYNC_SCRIPT" || true
      LAST_SIG="$(git -C "$REPO_DIR" status --porcelain 2>/dev/null | sha256sum | awk '{print $1}')"
      LAST_PULL="$(date +%s)"
    elif [ $((NOW - LAST_PULL)) -ge "$PULL_INTERVAL" ]; then
      "$SYNC_SCRIPT" || true
      LAST_SIG="$(git -C "$REPO_DIR" status --porcelain 2>/dev/null | sha256sum | awk '{print $1}')"
      LAST_PULL="$(date +%s)"
    fi
    sleep 5
  done
fi
