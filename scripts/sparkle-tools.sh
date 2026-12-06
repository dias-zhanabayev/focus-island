#!/bin/zsh

set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
version="$(sed -n 's|.*sparkle-project/Sparkle", exact: "\([0-9.]*\)".*|\1|p' "$repo_root/Package.swift")"
[[ -n "$version" ]] || { echo "Sparkle must be pinned with exact: in Package.swift" >&2; exit 1; }
tools_dir="$repo_root/.build/sparkle-tools/$version"

if [[ ! -x "$tools_dir/bin/generate_appcast" ]]; then
    rm -rf "$tools_dir"
    mkdir -p "$tools_dir"
    curl -fsSL -o "$tools_dir/sparkle.tar.xz" "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz"
    tar -xf "$tools_dir/sparkle.tar.xz" -C "$tools_dir"
    rm -f "$tools_dir/sparkle.tar.xz"
fi

echo "$tools_dir/bin"
