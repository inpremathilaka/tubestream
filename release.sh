#!/bin/bash
set -euo pipefail

if [ $# -lt 1 ]; then
    echo "Usage: ./release.sh <version> [commit-message]"
    echo "Example: ./release.sh 3.0.1 \"Fix focus mode\""
    exit 1
fi

VERSION="${1#v}"
MSG="${2:-Release v${VERSION}}"

# Sync version into Electron package.json
python3 - << EOF
import json
p = "desktop-win-linux/package.json"
with open(p, "r") as f:
    data = json.load(f)
data["version"] = "${VERSION}"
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
