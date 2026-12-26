#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_LOG_DIR="$(mktemp -d)"
trap 'rm -rf "$TEST_LOG_DIR"' EXIT
export COPILOT_HOOKS_LOG_DIR="$TEST_LOG_DIR"

printf '%s\n' '{"timestamp":1704614500000,"cwd":"/repo","prompt":"Use postgres://admin:SuperSecret123@db:5432/app token=abc123 SAMSUNG_API_TOKEN=samsung-secret ADOBE_CLIENT_SECRET=adobe-secret CLOUDFLARE_API_TOKEN=cloudflare-secret MERCADOLIBRE_ACCESS_TOKEN=mercadolibre-secret FACEBOOK_ACCESS_TOKEN=facebook-secret"}' \
  | "$ROOT_DIR/.github/hooks/scripts/log-prompt.sh"

printf '%s\n' '{"toolName":"bash","toolArgs":"{\"command\":\"terraform destroy -var db_url=postgres://admin:SuperSecret123@prod-db:5432/app\"}"}' \
  | "$ROOT_DIR/.github/hooks/scripts/pre-tool-policy.sh"

printf '%s\n' '{"toolName":"bash","toolArgs":"{\"command\":\"git status\"}"}' \
  | "$ROOT_DIR/.github/hooks/scripts/pre-tool-policy.sh"
printf '%s\n' '{"toolName":"bash","toolArgs":"{\"command\":\"sudo rm -rf /\"}"}' \
  | "$ROOT_DIR/.github/hooks/scripts/pre-tool-policy.sh"
printf '%s\n' '{"toolName":"bash","toolArgs":"{\"command\":\"DROP DATABASE app\"}"}' \
  | "$ROOT_DIR/.github/hooks/scripts/pre-tool-policy.sh"

for url in \
  "https://api.samsung.com/status" \
  "https://api.adobe.io/status" \
  "https://api.cloudflare.com/client/v4/user/tokens" \
  "https://api.mercadolibre.com/users/me" \
  "https://api.mercadopago.com/v1/payments" \
  "https://graph.facebook.com/me" \
  "https://graph.instagram.com/me"; do
  TOOL_ARGS="$(jq -cn --arg command "curl -sS $url" '{command:$command}')"
  jq -cn --arg toolArgs "$TOOL_ARGS" '{toolName:"bash",toolArgs:$toolArgs}' \
    | "$ROOT_DIR/.github/hooks/scripts/pre-tool-policy.sh"
done

LOG_FILE="$TEST_LOG_DIR/audit.jsonl"
jq -e 'select(.event == "userPromptSubmitted" and (.prompt | contains("[REDACTED]")) and (.prompt | contains("SuperSecret123") | not) and (.prompt | contains("abc123") | not) and (.prompt | contains("samsung-secret") | not) and (.prompt | contains("adobe-secret") | not) and (.prompt | contains("cloudflare-secret") | not) and (.prompt | contains("mercadolibre-secret") | not) and (.prompt | contains("facebook-secret") | not))' "$LOG_FILE" >/dev/null
jq -e 'select(.event == "preToolUse" and .auditFlag == "HIGH_RISK_INFRA" and (.toolArgs | contains("SuperSecret123") | not))' "$LOG_FILE" >/dev/null
jq -e 'select(.event == "preToolUse" and .auditFlag == "NONE")' "$LOG_FILE" >/dev/null
jq -e 'select(.event == "preToolUse" and .auditFlag == "HIGH_RISK_SYSTEM")' "$LOG_FILE" >/dev/null
jq -e 'select(.event == "preToolUse" and .auditFlag == "HIGH_RISK_DATABASE")' "$LOG_FILE" >/dev/null
jq -s -e '[.[] | select(.event == "preToolUse" and .auditFlag == "EXTERNAL_SERVICE")] | length == 7' "$LOG_FILE" >/dev/null
if jq -e 'has("permissionDecision")' "$LOG_FILE" >/dev/null 2>&1; then
  echo "Audit-only hook unexpectedly emitted a permission decision" >&2
  exit 1
fi

test "$(stat -c '%a' "$TEST_LOG_DIR")" = "700"
test "$(stat -c '%a' "$LOG_FILE")" = "600"
echo "Copilot hook tests passed."
