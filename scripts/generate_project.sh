#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
python3 scripts/generate_icon.py
if command -v xcodegen >/dev/null 2>&1; then
  xcodegen generate
else
  python3 scripts/generate_xcodeproj.py
fi
echo "Open QuickWalkieTalkie.xcodeproj in Xcode."
