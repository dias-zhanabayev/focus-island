#!/bin/zsh

set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
version="$(python3 -c 'import json,sys; pins=json.load(open(sys.argv[1]))["pins"]; print(next(p["state"]["version"] for p in pins if p["identity"]=="sparkle"))' "$repo_root/Package.resolved")"
tools_dir="$repo_root/.build/sparkle-tools/$version"

if [[ ! -x "$tools_dir/bin/generate_appcast" ]]; then
    rm -rf "$tools_dir"
    mkdir -p "$tools_dir"
    curl -fsSL -o "$tools_dir/sparkle.tar.xz" "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz"
    tar -xf "$tools_dir/sparkle.tar.xz" -C "$tools_dir"
    rm -f "$tools_dir/sparkle.tar.xz"
fi

echo "$tools_dir/bin"
