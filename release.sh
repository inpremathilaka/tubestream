#!/bin/bash
set -euo pipefail

if [ $# -lt 1 ]; then
    echo "Usage: ./release.sh <version> [commit-message]"
    echo "Example: ./release.sh 3.0.1 \"Fix focus mode\""
    exit 1
fi

VERSION="${1#v}"
if [[ ! "${VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.]+)?$ ]]; then
    echo "Error: Invalid version '${VERSION}'. Expected format like 3.1.0" >&2
    exit 1
fi
MSG="${2:-Release v${VERSION}}"

# Sync version into Electron package.json
python3 - "${VERSION}" << 'EOF'
import json, sys
version = sys.argv[1]
p = "desktop-win-linux/package.json"
with open(p, "r") as f:
    data = json.load(f)
data["version"] = version
with open(p, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
EOF

git add -A
git commit -m "${MSG}" || true
git tag -a "v${VERSION}" -m "${MSG}"
git push origin HEAD
git push origin "v${VERSION}"

echo "==> Pushed tag v${VERSION}!"
echo "==> GitHub Actions will now auto-build macOS (Swift), Windows (.exe), and Linux (.AppImage/.deb) and push auto-updates!"
