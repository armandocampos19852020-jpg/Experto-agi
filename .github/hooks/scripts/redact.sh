#!/usr/bin/env bash

redact_secrets() {
  sed -E \
    -e 's#((postgres|postgresql|mysql|mongodb(\+srv)?):\/\/)[^:/@]+:[^@/]+@#\1[REDACTED]:[REDACTED]@#gI' \
    -e 's/(gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk_(live|test)_[A-Za-z0-9]{10,}|AKIA[0-9A-Z]{16})/[REDACTED_TOKEN]/g' \
    -e 's/(Bearer[[:space:]]+)[A-Za-z0-9._~+\/=-]+/\1[REDACTED]/gI' \
    -e 's/(([^[:space:]"'\'']*(password|passwd|pwd|token|api[_-]?key|secret|client[_-]?secret|access[_-]?token|refresh[_-]?token|authorization)[^[:space:]"'\'']*["'\'']?[[:space:]]*[:=][[:space:]]*["'\'']?))[^"'\'',[:space:]&;]+/\1[REDACTED]/gI'
}
