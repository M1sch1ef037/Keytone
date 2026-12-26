#!/bin/bash
set -eu
cd "$(dirname "$0")"
dest="${1:-$PWD/Keytone.app}/Contents"
mkdir -p "$dest/MacOS" "$dest/Resources/Sounds"
tmp="$(mktemp -d)"
trap 'rm -f "$tmp/Mixer.o"; rmdir "$tmp"' EXIT
clang -target arm64-apple-macos14.2 -O3 -c Mixer.c -o "$tmp/Mixer.o"
swiftc -target arm64-apple-macos14.2 -O -whole-module-optimization -import-objc-header Mixer.h Audio.swift Input.swift Panel.swift main.swift "$tmp/Mixer.o" -o "$dest/MacOS/Keytone"
cp Info.plist "$dest/"
cp Keytone.icns Credits.txt "$dest/Resources/"
cp Sounds/* "$dest/Resources/Sounds/"
codesign --force --sign - --identifier local.keytone.macos "$dest/.."
codesign --verify --strict "$dest/.."
