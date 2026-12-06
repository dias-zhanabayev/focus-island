#!/bin/zsh

set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "Focus Island packaging runs only on macOS." >&2
    exit 1
fi

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
app_name="${OPEN_ISLAND_APP_NAME:-Focus Island}"
bundle_identifier="${OPEN_ISLAND_BUNDLE_ID:-dev.zhanabayev.focusisland}"
version="${OPEN_ISLAND_VERSION:-0.1.0}"
build_number="${OPEN_ISLAND_BUILD_NUMBER:-$(git -C "$repo_root" rev-list --count HEAD 2>/dev/null || echo 1)}"
package_root="${OPEN_ISLAND_PACKAGE_ROOT:-$repo_root/output/package}"
bundle_dir="${OPEN_ISLAND_BUNDLE_DIR:-$package_root/$app_name.app}"
zip_path="${OPEN_ISLAND_ZIP_PATH:-$package_root/$app_name.zip}"
dmg_path="${OPEN_ISLAND_DMG_PATH:-$package_root/$app_name.dmg}"
signing_identity="${OPEN_ISLAND_SIGN_IDENTITY:-}"
notary_profile="${OPEN_ISLAND_NOTARY_PROFILE:-}"
feed_url="${OPEN_ISLAND_FEED_URL:-https://github.com/dias-zhanabayev/focus-island/releases/latest/download/appcast.xml}"
sparkle_public_key="6BMuMLqtovxSwKMW11OOpoGlZcK/lETdELWLjVauXi0="

brand_script="$repo_root/scripts/generate_brand_icons.py"
dmg_bg_script="$repo_root/scripts/generate_dmg_background.py"
entitlements_path="$repo_root/config/packaging/OpenIslandApp.entitlements"

cd "$repo_root"

products=(OpenIslandApp OpenIslandHooks OpenIslandSetup)
for product in "${products[@]}"; do
    swift build -c release --product "$product"
done
build_bin_dir="$(swift build -c release --show-bin-path)"
app_binary="$build_bin_dir/OpenIslandApp"
hooks_binary="$build_bin_dir/OpenIslandHooks"
setup_binary="$build_bin_dir/OpenIslandSetup"

if [[ "${OPEN_ISLAND_UNIVERSAL:-false}" == "true" ]]; then
    other_triple="x86_64-apple-macosx14.0"
    [[ "$(uname -m)" == "x86_64" ]] && other_triple="arm64-apple-macosx14.0"
    for product in "${products[@]}"; do
        swift build -c release --triple "$other_triple" --product "$product"
    done
    other_bin_dir="$(swift build -c release --triple "$other_triple" --show-bin-path)"
    universal_dir="$package_root/universal"
    rm -rf "$universal_dir"
    mkdir -p "$universal_dir"
    for product in "${products[@]}"; do
        lipo -create "$build_bin_dir/$product" "$other_bin_dir/$product" -output "$universal_dir/$product"
    done
    app_binary="$universal_dir/OpenIslandApp"
    hooks_binary="$universal_dir/OpenIslandHooks"
    setup_binary="$universal_dir/OpenIslandSetup"
    lipo -info "$app_binary"
fi
brand_icon="$repo_root/Assets/Brand/OpenIsland.icns"

# Package the committed brand assets instead of re-rendering them: the icon
# generator rewrites tracked PNGs whenever the local Pillow encodes them
# differently, and the DMG background depends on whichever fonts the machine
# has (see scripts/launch-dev-app.sh). Opt in when the brand source changed.
dmg_background="$repo_root/Assets/Brand/dmg-background.png"
if [[ "${OPEN_ISLAND_REGENERATE_BRAND_ASSETS:-false}" == "true" ]]; then
    python3 "$brand_script"
    python3 "$dmg_bg_script"
else
    for asset in "$brand_icon" "$dmg_background"; do
        if [[ ! -f "$asset" ]]; then
            echo "Missing $asset — run scripts/generate_brand_icons.py and scripts/generate_dmg_background.py, or set OPEN_ISLAND_REGENERATE_BRAND_ASSETS=true" >&2
            exit 1
        fi
    done
fi

rm -rf "$bundle_dir" "$zip_path" "$dmg_path"
mkdir -p "$bundle_dir/Contents/MacOS" "$bundle_dir/Contents/Helpers" "$bundle_dir/Contents/Resources"

cp "$app_binary" "$bundle_dir/Contents/MacOS/OpenIslandApp"
cp "$hooks_binary" "$bundle_dir/Contents/Helpers/OpenIslandHooks"
cp "$setup_binary" "$bundle_dir/Contents/Helpers/OpenIslandSetup"
cp "$brand_icon" "$bundle_dir/Contents/Resources/OpenIsland.icns"
mkdir -p "$bundle_dir/Contents/Frameworks"
ditto "$build_bin_dir/Sparkle.framework" "$bundle_dir/Contents/Frameworks/Sparkle.framework"

# Copy SPM resource bundle into Contents/Resources/ so the .app root stays
# clean for code signing (no unsealed contents). Our custom
# resource_bundle_accessor.swift searches Bundle.main.resourceURL first.
spm_resource_bundle="$build_bin_dir/OpenIsland_OpenIslandApp.bundle"
if [[ -d "$spm_resource_bundle" ]]; then
    cp -R "$spm_resource_bundle" "$bundle_dir/Contents/Resources/"
else
    echo "WARNING: SPM resource bundle not found at $spm_resource_bundle — app may crash on launch." >&2
fi

chmod +x \
    "$bundle_dir/Contents/MacOS/OpenIslandApp" \
    "$bundle_dir/Contents/Helpers/OpenIslandHooks" \
    "$bundle_dir/Contents/Helpers/OpenIslandSetup"

cat > "$bundle_dir/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>$app_name</string>
    <key>CFBundleExecutable</key>
    <string>OpenIslandApp</string>
    <key>CFBundleIconFile</key>
    <string>OpenIsland</string>
    <key>CFBundleIdentifier</key>
    <string>$bundle_identifier</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$app_name</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$version</string>
    <key>CFBundleVersion</key>
    <string>$build_number</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Focus Island читает адрес активной вкладки браузера, чтобы замечать отвлечения, и открывает терминал для возврата в сессию.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>ru</string>
        <string>en</string>
    </array>
    <key>SUFeedURL</key>
    <string>$feed_url</string>
    <key>SUPublicEDKey</key>
    <string>$sparkle_public_key</string>
    <key>SUEnableAutomaticChecks</key>
    <true/>
    <key>SUScheduledCheckInterval</key>
    <integer>86400</integer>
</dict>
</plist>
EOF

plutil -lint "$bundle_dir/Contents/Info.plist" >/dev/null

# --- Verify bundle structure matches what the app expects at runtime ---
verify_errors=0
for required in \
    "Contents/MacOS/OpenIslandApp" \
    "Contents/Helpers/OpenIslandHooks" \
    "Contents/Helpers/OpenIslandSetup" \
    "Contents/Resources/OpenIsland.icns" \
    "Contents/Resources/OpenIsland_OpenIslandApp.bundle" \
    "Contents/Frameworks/Sparkle.framework/Versions/B/Sparkle" \
; do
    if [[ ! -e "$bundle_dir/$required" ]]; then
        echo "ERROR: missing required file: $required" >&2
        verify_errors=$((verify_errors + 1))
    fi
done

if [[ $verify_errors -gt 0 ]]; then
    echo "Bundle verification failed with $verify_errors error(s)." >&2
    exit 1
fi
echo "Bundle structure verified."

# --- Smoke-test the app outside the repo to catch Bundle.module fallback hacks ---
# SPM's generated resource accessor has a hardcoded fallback to the local .build/
# directory. Running from /tmp ensures the app works without that crutch.
smoke_dir="$(mktemp -d)/smoke-test"
mkdir -p "$smoke_dir"
cp -R "$bundle_dir" "$smoke_dir/"
smoke_app="$smoke_dir/$(basename "$bundle_dir")"
smoke_binary="$smoke_app/Contents/MacOS/OpenIslandApp"
if [[ -x "$smoke_binary" ]]; then
    # Launch and give it a few seconds — if it crashes, the pid disappears.
    OPEN_ISLAND_HARNESS_START_BRIDGE=false "$smoke_binary" &
    smoke_pid=$!
    sleep 3
    smoke_state="$(ps -o stat= -p "$smoke_pid" 2>/dev/null || true)"
    if [[ -n "$smoke_state" && "$smoke_state" != Z* ]]; then
        kill "$smoke_pid" 2>/dev/null || true
        wait "$smoke_pid" 2>/dev/null || true
        echo "Smoke test passed — app launched successfully outside repo."
    else
        wait "$smoke_pid" 2>/dev/null || true
        echo "ERROR: app crashed when launched outside the repo directory." >&2
        echo "       This likely means Bundle.module cannot find its resource bundle." >&2
        rm -rf "$(dirname "$smoke_dir")"
        exit 1
    fi
    rm -rf "$(dirname "$smoke_dir")"
else
    echo "WARNING: smoke test skipped — binary not found at $smoke_binary" >&2
fi

if [[ -n "$signing_identity" ]]; then
    # Sign nested code objects inside-out: Sparkle → helpers → app.
    sparkle_dir="$bundle_dir/Contents/Frameworks/Sparkle.framework/Versions/B"
    codesign --force --options runtime --timestamp --sign "$signing_identity" \
        "$sparkle_dir/XPCServices/Installer.xpc"
    codesign --force --options runtime --timestamp --sign "$signing_identity" --preserve-metadata=entitlements \
        "$sparkle_dir/XPCServices/Downloader.xpc"
    codesign --force --options runtime --timestamp --sign "$signing_identity" \
        "$sparkle_dir/Autoupdate"
    codesign --force --options runtime --timestamp --sign "$signing_identity" \
        "$sparkle_dir/Updater.app"
    codesign --force --options runtime --timestamp --sign "$signing_identity" \
        "$bundle_dir/Contents/Frameworks/Sparkle.framework"

    codesign --force --options runtime --timestamp --sign "$signing_identity" \
        "$bundle_dir/Contents/Helpers/OpenIslandHooks"
    codesign --force --options runtime --timestamp --sign "$signing_identity" \
        "$bundle_dir/Contents/Helpers/OpenIslandSetup"

    codesign \
        --force \
        --options runtime \
        --timestamp \
        --entitlements "$entitlements_path" \
        --sign "$signing_identity" \
        "$bundle_dir"

    codesign --verify --deep --strict --verbose=2 "$bundle_dir"
else
    codesign --force --deep --sign - "$bundle_dir/Contents/Frameworks/Sparkle.framework" 2>/dev/null || true
    codesign --force --sign - "$bundle_dir/Contents/Helpers/OpenIslandHooks" 2>/dev/null || true
    codesign --force --sign - "$bundle_dir/Contents/Helpers/OpenIslandSetup" 2>/dev/null || true
    codesign --force --sign - "$bundle_dir" 2>/dev/null || true
fi

ditto -c -k --keepParent "$bundle_dir" "$zip_path"

# --- Notarize app bundle (before DMG so the stapled bundle goes into the DMG) ---
if [[ -n "$signing_identity" && -n "$notary_profile" ]]; then
    xcrun notarytool submit "$zip_path" --keychain-profile "$notary_profile" --wait
    xcrun stapler staple -v "$bundle_dir"
    rm -f "$zip_path"
    ditto -c -k --keepParent "$bundle_dir" "$zip_path"
fi

# --- Styled DMG creation ---
dmg_bg="$repo_root/Assets/Brand/dmg-background@2x.png"

if command -v create-dmg >/dev/null 2>&1; then
    create-dmg \
        --volname "$app_name" \
        --background "$dmg_bg" \
        --window-pos 200 120 \
        --window-size 660 400 \
        --icon-size 96 \
        --text-size 13 \
        --icon "$app_name.app" 180 210 \
        --hide-extension "$app_name.app" \
        --app-drop-link 480 210 \
        --no-internet-enable \
        "$dmg_path" \
        "$bundle_dir"
else
    dmg_stage="$(mktemp -d)/dmg"
    mkdir -p "$dmg_stage"
    cp -R "$bundle_dir" "$dmg_stage/"
    ln -s /Applications "$dmg_stage/Applications"
    hdiutil create -volname "$app_name" -srcfolder "$dmg_stage" -fs HFS+ -format UDZO -ov "$dmg_path" >/dev/null
    rm -rf "$(dirname "$dmg_stage")"
fi

# Sign the DMG itself (required before notarization)
if [[ -n "$signing_identity" ]]; then
    codesign \
        --force \
        --sign "$signing_identity" \
        --timestamp \
        "$dmg_path"
fi

# Notarize and staple the DMG
if [[ -n "$signing_identity" && -n "$notary_profile" ]]; then
    xcrun notarytool submit "$dmg_path" --keychain-profile "$notary_profile" --wait
    xcrun stapler staple -v "$dmg_path"
fi

echo "Bundle: $bundle_dir"
echo "Archive: $zip_path"
echo "DMG: $dmg_path"
if [[ -n "$signing_identity" ]]; then
    echo "Signed with identity: $signing_identity"
else
    echo "No signing identity configured; produced an unsigned local bundle."
fi

if [[ -n "$notary_profile" ]]; then
    echo "Notary profile: $notary_profile"
fi
