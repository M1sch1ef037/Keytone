#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p Keytone.iconset docs
swift tools/icon.swift
iconutil -c icns Keytone.iconset -o Keytone.icns
cp Keytone.iconset/icon_128x128@2x.png docs/icon.png
