#!/bin/bash
set -euo pipefail

if [ $# -lt 2 ]; then
    echo "Usage: ./set_github_repo.sh <github-username> <repo-name>"
    echo "Example: ./set_github_repo.sh nishantha tubestream"
    exit 1
fi

OWNER="$1"
REPO="$2"

if [[ ! "${OWNER}" =~ ^[A-Za-z0-9_.-]+$ ]] || [[ ! "${REPO}" =~ ^[A-Za-z0-9_.-]+$ ]]; then
    echo "Error: Invalid GitHub owner/repo name." >&2
    exit 1
fi

echo "${OWNER}/${REPO}" > .github_repo

# Update Electron desktop-win-linux/package.json publish owner & repo
python3 - "${OWNER}" "${REPO}" << 'EOF'
import json, sys
owner, repo = sys.argv[1], sys.argv[2]
p = "desktop-win-linux/package.json"
with open(p, "r") as f:
    data = json.load(f)
data["build"]["publish"][0]["owner"] = owner
data["build"]["publish"][0]["repo"] = repo
with open(p, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
EOF

echo "==> Configured GitHub auto-updater for ${OWNER}/${REPO}!"
echo "==> Now run ./build.sh to rebuild macOS TubeStream.app & Installer with your repo."
