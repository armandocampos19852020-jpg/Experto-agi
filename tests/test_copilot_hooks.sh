#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_LOG_DIR="$(mktemp -d)"
trap 'rm -rf "$TEST_LOG_DIR"' EXIT
export COPILOT_HOOKS_LOG_DIR="$TEST_LOG_DIR"

printf '%s\n' '{"timestamp":1704614500000,"cwd":"/repo","prompt":"Use postgres://admin:SuperSecret123@db:5432/app and token=abc123"}' \
  | "$ROOT_DIR/.github/hooks/scripts/log-prompt.sh"

printf '%s\n' '{"toolName":"bash","toolArgs":"{\"command\":\"terraform destroy -var db_url=postgres://admin:SuperSecret123@prod-db:5432/app\"}"}' \
  | "$ROOT_DIR/.github/hooks/scripts/pre-tool-policy.sh"

printf '%s\n' '{"toolName":"bash","toolArgs":"{\"command\":\"git status\"}"}' \
  | "$ROOT_DIR/.github/hooks/scripts/pre-tool-policy.sh"
printf '%s\n' '{"toolName":"bash","toolArgs":"{\"command\":\"sudo rm -rf /\"}"}' \
  | "$ROOT_DIR/.github/hooks/scripts/pre-tool-policy.sh"
printf '%s\n' '{"toolName":"bash","toolArgs":"{\"command\":\"DROP DATABASE app\"}"}' \
  | "$ROOT_DIR/.github/hooks/scripts/pre-tool-policy.sh"

LOG_FILE="$TEST_LOG_DIR/audit.jsonl"
jq -e 'select(.event == "userPromptSubmitted" and (.prompt | contains("[REDACTED]")) and (.prompt | contains("SuperSecret123") | not) and (.prompt | contains("abc123") | not))' "$LOG_FILE" >/dev/null
jq -e 'select(.event == "preToolUse" and .auditFlag == "HIGH_RISK_INFRA" and (.toolArgs | contains("SuperSecret123") | not))' "$LOG_FILE" >/dev/null
jq -e 'select(.event == "preToolUse" and .auditFlag == "NONE")' "$LOG_FILE" >/dev/null
jq -e 'select(.event == "preToolUse" and .auditFlag == "HIGH_RISK_SYSTEM")' "$LOG_FILE" >/dev/null
jq -e 'select(.event == "preToolUse" and .auditFlag == "HIGH_RISK_DATABASE")' "$LOG_FILE" >/dev/null
if jq -e 'has("permissionDecision")' "$LOG_FILE" >/dev/null 2>&1; then
  echo "Audit-only hook unexpectedly emitted a permission decision" >&2
  exit 1
fi

test "$(stat -c '%a' "$TEST_LOG_DIR")" = "700"
test "$(stat -c '%a' "$LOG_FILE")" = "600"
echo "Copilot hook tests passed."
