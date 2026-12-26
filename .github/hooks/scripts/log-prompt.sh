#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/redact.sh"
LOG_DIR="${COPILOT_HOOKS_LOG_DIR:-$SCRIPT_DIR/../logs}"

INPUT="$(cat)"
if ! printf '%s' "$INPUT" | jq -e 'type == "object"' >/dev/null 2>&1; then
  printf '%s\n' '{"event":"hookError","hook":"userPromptSubmitted","error":"invalid JSON input"}' \
    | (umask 077; mkdir -p "$LOG_DIR"; chmod 700 "$LOG_DIR"; cat >> "$LOG_DIR/audit.jsonl")
  exit 0
fi

TIMESTAMP_MS="$(printf '%s' "$INPUT" | jq -r '.timestamp // empty')"
CWD="$(printf '%s' "$INPUT" | jq -r '.cwd // empty')"
PROMPT_RAW="$(printf '%s' "$INPUT" | jq -r '.prompt // empty')"
REDACTED_PROMPT="$(printf '%s' "$PROMPT_RAW" | redact_secrets)"
LOG_ENTRY="$(jq -n \
  --arg timestamp "$TIMESTAMP_MS" \
  --arg cwd "$CWD" \
  --arg prompt "$REDACTED_PROMPT" \
  --arg recordedAt "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  '{event:"userPromptSubmitted", recordedAt:$recordedAt, timestampMs:$timestamp, cwd:$cwd, prompt:$prompt}')"

(umask 077; mkdir -p "$LOG_DIR"; chmod 700 "$LOG_DIR"; printf '%s\n' "$LOG_ENTRY" >> "$LOG_DIR/audit.jsonl"; chmod 600 "$LOG_DIR/audit.jsonl")
exit 0
