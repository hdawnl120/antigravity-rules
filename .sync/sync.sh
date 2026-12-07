#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
LOG_FILE="$SCRIPT_DIR/sync.log"
LOCK_FILE="$SCRIPT_DIR/sync.lock"

log() {
  local ts
  ts="$(date '+%Y-%m-%d %H:%M:%S')"
  printf '[%s] %s\n' "$ts" "$1" >> "$LOG_FILE"
  # Keep log file bounded (~200 KB)
  if [ -f "$LOG_FILE" ] && [ "$(wc -c < "$LOG_FILE")" -gt 204800 ]; then
    tail -n 300 "$LOG_FILE" > "${LOG_FILE}.tmp" && mv "${LOG_FILE}.tmp" "$LOG_FILE"
  fi
}

# Acquire exclusive lock (avoid concurrent git runs)
if command -v flock >/dev/null 2>&1; then
  exec 9>"$LOCK_FILE"
  if ! flock -n 9; then
    exit 0
  fi
fi

cd "$REPO_DIR"

if [ ! -d "$REPO_DIR/.git" ]; then
  log "ERROR: $REPO_DIR is not a git repository."
  exit 1
fi

if ! git remote get-url origin >/dev/null 2>&1; then
  log "SKIP: remote 'origin' is not configured yet."
  exit 0
fi

BRANCH="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo main)"
if [ -z "$BRANCH" ] || [ "$BRANCH" = "HEAD" ]; then
  BRANCH="main"
fi

# 1. Commit any local changes first
if [ -n "$(git status --porcelain)" ]; then
  git add -A
  if ! git diff --cached --quiet; then
    HOST_NAME="$(hostname -s 2>/dev/null || hostname || echo linux)"
    TS="$(date '+%Y-%m-%d %H:%M:%S')"
    COMMIT_MSG="sync(${HOST_NAME}): auto-sync rules at ${TS}"
    if git commit -m "$COMMIT_MSG" >/dev/null 2>&1; then
      log "COMMIT: $COMMIT_MSG"
    else
      log "WARN: git commit failed."
    fi
  fi
fi

# 2. Pull remote updates with rebase
if ! PULL_OUT="$(git pull --rebase --autostash origin "$BRANCH" 2>&1)"; then
  log "ERROR: git pull --rebase failed: $PULL_OUT"
  if [ -d "$REPO_DIR/.git/rebase-merge" ] || [ -d "$REPO_DIR/.git/rebase-apply" ]; then
    git rebase --abort >/dev/null 2>&1 || true
    log "WARN: rebase aborted to keep repo clean; manual merge needed."
  fi
  exit 1
fi

# 3. Push local commits if ahead
if AHEAD="$(git rev-list --count "origin/${BRANCH}..HEAD" 2>/dev/null)"; then
  if [ "$AHEAD" -gt 0 ]; then
    if PUSH_OUT="$(git push origin "$BRANCH" 2>&1)"; then
      log "PUSH: pushed ${AHEAD} commit(s) to origin/${BRANCH}"
    else
      log "ERROR: git push failed: $PUSH_OUT"
      exit 1
    fi
  fi
else
  if PUSH_OUT="$(git push -u origin "$BRANCH" 2>&1)"; then
    log "PUSH: initialized origin/${BRANCH}"
  else
    log "ERROR: git push -u failed: $PUSH_OUT"
    exit 1
  fi
fi
