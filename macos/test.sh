#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
export MACOSX_DEPLOYMENT_TARGET=13.0
swiftc Sources/{Library,Playback,HTTP,Mark,SettingsView,App}.swift Tests/Probe.swift -o build/probe
python3 -u Tests/test.py "$@"
