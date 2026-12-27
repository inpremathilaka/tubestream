#!/bin/bash
set -euo pipefail

APP_NAME="TubeStream"
APP_DIR="${APP_NAME}.app"
PKG_NAME="${APP_NAME}-Installer.pkg"
CONTENTS="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS}/MacOS"
RES_DIR="${CONTENTS}/Resources"

APP_VERSION="${APP_VERSION:-3.3.0}"
if [[ ! "${APP_VERSION}" =~ ^[0-9]+(\.[0-9]+)*(-[A-Za-z0-9.]+)?$ ]]; then
    echo "Error: Invalid APP_VERSION '${APP_VERSION}'" >&2
    exit 1
fi

GITHUB_REPO="${GITHUB_REPO:-}"
if [ -z "${GITHUB_REPO}" ] && [ -f ".github_repo" ]; then
    GITHUB_REPO="$(tr -d '[:space:]' < .github_repo)"
fi

UPDATE_FEED_URL=""
if [ -n "${GITHUB_REPO}" ]; then
    if [[ ! "${GITHUB_REPO}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
        echo "Error: Invalid GITHUB_REPO '${GITHUB_REPO}'" >&2
        exit 1
    fi
    UPDATE_FEED_URL="https://api.github.com/repos/${GITHUB_REPO}/releases/latest"
fi

PKG_ROOT="$(mktemp -d)"
trap 'rm -rf "${PKG_ROOT:-}"' EXIT

echo "==> Creating app bundle structure (v${APP_VERSION})..."
rm -rf "${APP_DIR}" "${PKG_NAME}" "${PKG_NAME}.sha256"
mkdir -p "${MACOS_DIR}" "${RES_DIR}"

echo "==> Generating AppIcon.icns..."
swift scripts/make_icon.swift "${RES_DIR}/AppIcon.icns"

echo "==> Writing Info.plist..."
cat > "${CONTENTS}/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>TubeStream</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.nisha.tubestream</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>TubeStream</string>
    <key>CFBundleDisplayName</key>
    <string>TubeStream</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${APP_VERSION}</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>TubeStreamUpdateFeedURL</key>
    <string>${UPDATE_FEED_URL}</string>
</dict>
</plist>
EOF

echo "==> Building native ARM64 Swift binary via SwiftPM (v${APP_VERSION})..."
swift build -c release
cp ".build/release/${APP_NAME}" "${MACOS_DIR}/${APP_NAME}"
cp "shared/web-inject.js" "${RES_DIR}/web-inject.js"
if [ -d ".build/release/TubeStream_TubeStreamWebScript.bundle" ]; then
    cp -R ".build/release/TubeStream_TubeStreamWebScript.bundle" "${RES_DIR}/"
fi

echo "==> Ad-hoc code signing ${APP_DIR}..."
codesign --force --deep --sign - "${APP_DIR}"

echo "==> Packaging macOS Installer (${PKG_NAME})..."
cp -R "${APP_DIR}" "${PKG_ROOT}/"
pkgbuild \
    --root "${PKG_ROOT}" \
    --install-location "/Applications" \
    --identifier "com.nisha.tubestream.pkg" \
    --version "${APP_VERSION}" \
    "${PKG_NAME}"

echo "==> Writing SHA-256 checksum (${PKG_NAME}.sha256)..."
shasum -a 256 "${PKG_NAME}" > "${PKG_NAME}.sha256"

echo "==> Done! Built ${PWD}/${APP_DIR}, ${PWD}/${PKG_NAME}, and ${PWD}/${PKG_NAME}.sha256 (v${APP_VERSION})"
