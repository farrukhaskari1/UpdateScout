#!/usr/bin/env bash
# Fails when files intended for Git contain common secrets or personal data.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

common_secret_pattern='BEGIN (RSA|OPENSSH|EC|DSA) PRIVATE KEY|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30,}|xox[baprs]-[0-9A-Za-z-]{10,}|sk-(live-)?[A-Za-z0-9]{20,}|rk_live_[A-Za-z0-9]{20,}|https?://[^/@[:space:]]+:[^/@[:space:]]+@'
personal_data_pattern='/Users/[^/[:space:]]+|[A-Za-z0-9._%+-]+@(gmail|yahoo|hotmail|outlook)\.[A-Za-z]{2,}'

scan() {
  local label="$1"
  local pattern="$2"
  local matches

  matches="$(find . -type f \
    -not -path './.git/*' \
    -not -path './.build/*' \
    -not -path './dist/*' \
    -not -path './Resources/Sparkle-LICENSE.txt' \
    -not -path './scripts/check-public.sh' \
    -print0 | xargs -0 grep -I -l -E "$pattern" 2>/dev/null || true)"

  if [[ -n "$matches" ]]; then
    echo "Public-safety check failed: $label detected in:" >&2
    printf '%s\n' "$matches" >&2
    return 1
  fi
}

scan "a possible credential" "$common_secret_pattern"
# Sparkle's unmodified upstream copyright includes the author's address.
echo "389a4e4e9a32f059775b13a06e25a591445ba229d2838d26dd3e7c0c45127cfe  Resources/Sparkle-LICENSE.txt" | shasum -a 256 -c -
scan "a personal path or email address" "$personal_data_pattern"

risky_files="$(find . -type f \
  -not -path './.git/*' \
  -not -path './.build/*' \
  -not -path './dist/*' \
  -not -name '.env.example' \
  \( -iname '*.pem' -o -iname '*.key' -o -iname '*.p8' -o \
     -iname '*.p12' -o -iname '*.mobileprovision' -o -iname '.env' -o \
     -iname '.env.*' \) -print)"

if [[ -n "$risky_files" ]]; then
  echo "Public-safety check failed: credential-like files detected:" >&2
  printf '%s\n' "$risky_files" >&2
  exit 1
fi

echo "Public-safety check passed."
