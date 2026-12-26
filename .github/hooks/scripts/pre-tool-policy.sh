#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/redact.sh"
LOG_DIR="${COPILOT_HOOKS_LOG_DIR:-$SCRIPT_DIR/../logs}"

INPUT="$(cat)"
if ! printf '%s' "$INPUT" | jq -e 'type == "object"' >/dev/null 2>&1; then
  printf '%s\n' '{"event":"hookError","hook":"preToolUse","error":"invalid JSON input"}' \
    | (umask 077; mkdir -p "$LOG_DIR"; chmod 700 "$LOG_DIR"; cat >> "$LOG_DIR/audit.jsonl")
  exit 0
fi

TOOL_NAME="$(printf '%s' "$INPUT" | jq -r '.toolName // empty')"
TOOL_ARGS_RAW="$(printf '%s' "$INPUT" | jq -r '.toolArgs // empty')"
REDACTED_TOOL_ARGS="$(printf '%s' "$TOOL_ARGS_RAW" | redact_secrets)"
AUDIT_FLAG="NONE"

if [ "$TOOL_NAME" = "bash" ] && printf '%s' "$TOOL_ARGS_RAW" | jq -e 'type == "object"' >/dev/null 2>&1; then
  COMMAND="$(printf '%s' "$TOOL_ARGS_RAW" | jq -r '.command // empty')"

  if printf '%s' "$COMMAND" | grep -Eqi '(^|[^[:alnum:]_])(sudo|su|runas)([^[:alnum:]_]|$)|rm[[:space:]].*(-rf|-fr)[[:space:]]+(/|/($|[[:space:]]))|curl[^|]*\|[[:space:]]*(bash|sh)|wget[^|]*\|[[:space:]]*(bash|sh)|(^|[[:space:]])(mkfs|dd|format)([[:space:]]|$)'; then
    AUDIT_FLAG="HIGH_RISK_SYSTEM"
  elif printf '%s' "$COMMAND" | grep -Eqi 'terraform[[:space:]]+destroy|kubectl[[:space:]]+delete[[:space:]]+(ns|namespace|all)([[:space:]]|$)|docker[[:space:]]+system[[:space:]]+prune.*-a'; then
    AUDIT_FLAG="HIGH_RISK_INFRA"
  elif printf '%s' "$COMMAND" | grep -Eqi '(^|[^[:alnum:]_])(DROP[[:space:]]+(DATABASE|TABLE)|TRUNCATE[[:space:]]+TABLE|FLUSHALL|FLUSHDB)([^[:alnum:]_]|$)'; then
    AUDIT_FLAG="HIGH_RISK_DATABASE"
  elif printf '%s' "$COMMAND" | grep -Eqi '(^|[^[:alnum:].-])([[:alnum:].-]+\.)?(samsung\.com|adobe\.io|adobe\.com|cloudflare\.com|mercadolibre\.com|mercadopago\.com|facebook\.com|instagram\.com|meta\.com)([^[:alnum:].-]|$)'; then
    AUDIT_FLAG="EXTERNAL_SERVICE"
  fi
fi

LOG_ENTRY="$(jq -n \
  --arg tool "$TOOL_NAME" \
  --arg flag "$AUDIT_FLAG" \
  --arg toolArgs "$REDACTED_TOOL_ARGS" \
  --arg recordedAt "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  '{event:"preToolUse", recordedAt:$recordedAt, toolName:$tool, auditFlag:$flag, toolArgs:$toolArgs}')"

(umask 077; mkdir -p "$LOG_DIR"; chmod 700 "$LOG_DIR"; printf '%s\n' "$LOG_ENTRY" >> "$LOG_DIR/audit.jsonl"; chmod 600 "$LOG_DIR/audit.jsonl")

# Audit only: return success without a permissionDecision so Copilot continues normally.
exit 0
