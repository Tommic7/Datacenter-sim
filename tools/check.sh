#!/bin/sh
# Lists script errors file by file:  tools/check.sh [files]
cd "$(dirname "$0")/.." || exit 1
tools/godot.sh --headless --import 2>&1 | grep -A1 'SCRIPT ERROR' | grep -v '^--'
exit 0
