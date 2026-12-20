#!/bin/bash
set -euo pipefail

APP_NAME="TubeStream"
APP_DIR="${APP_NAME}.app"
PKG_NAME="${APP_NAME}-Installer.pkg"
CONTENTS="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS}/MacOS"
RES_DIR="${CONTENTS}/Resources"

APP_VERSION="${APP_VERSION:-3.0.0}"
GITHUB_REPO="${GITHUB_REPO:-}"
if [ -z "${GITHUB_REPO}" ] && [ -f ".github_repo" ]; then
    GITHUB_REPO="$(cat .github_repo | tr -d '[:space:]')"
fi

UPDATE_FEED_URL=""
if [ -n "${GITHUB_REPO}" ]; then
    UPDATE_FEED_URL="https://api.github.com/repos/${GITHUB_REPO}/releases/latest"
fi

echo "==> Creating app bundle structure (v${APP_VERSION})..."
rm -rf "${APP_DIR}" "${PKG_NAME}" /tmp/TubeStreamPkgRoot
mkdir -p "${MACOS_DIR}" "${RES_DIR}"

echo "==> Generating AppIcon.icns..."
swift src/make_icon.swift "${RES_DIR}/AppIcon.icns"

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
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key>
        <true/>
    </dict>
</dict>
</plist>
EOF

echo "==> Compiling native ARM64 Swift binary (v${APP_VERSION})..."
swiftc -O \
    -target arm64-apple-macos13.0 \
    -framework Cocoa \
    -framework WebKit \
    -framework MediaPlayer \
    -framework Carbon \
    src/Settings.swift \
    src/Scripts.swift \
    src/MediaBridge.swift \
    src/GlobalHotKeys.swift \
    src/Downloader.swift \
    src/Updater.swift \
    src/main.swift \
    -o "${MACOS_DIR}/${APP_NAME}"

echo "==> Ad-hoc code signing ${APP_DIR}..."
codesign --force --deep --sign - "${APP_DIR}"

echo "==> Packaging macOS Installer (${PKG_NAME})..."
mkdir -p /tmp/TubeStreamPkgRoot
cp -R "${APP_DIR}" /tmp/TubeStreamPkgRoot/
pkgbuild \
    --root /tmp/TubeStreamPkgRoot \
    --install-location "/Applications" \
    --identifier "com.nisha.tubestream.pkg" \
    --version "${APP_VERSION}" \
    "${PKG_NAME}"
rm -rf /tmp/TubeStreamPkgRoot

echo "==> Done! Built ${PWD}/${APP_DIR} and ${PWD}/${PKG_NAME} (v${APP_VERSION})"
