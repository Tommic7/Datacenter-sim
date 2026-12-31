#!/bin/sh
# Makes the program:  tools/build.sh [Windows|Linux]   It lands in build/.
# The export templates of Godot 4.8 must be installed. In a container without them this fetches the official ones.
cd "$(dirname "$0")/.." || exit 1
T="$HOME/.local/share/godot/export_templates/4.8.stable"
N=/nix/store/0sv8p3ydark2l11sxz8vqzmmfwd1iv5s-godot-export-templates-bin-4.8-stable
if [ ! -e "$T" ]; then
	[ -e "$N" ] || PATH=$PATH:/nix/var/nix/profiles/default/bin nix-store --realise $N >&2 || exit 1
	mkdir -p "$(dirname "$T")" && ln -s "$N/share/godot/export_templates/4.8.stable" "$T"
fi
mkdir -p build && touch build/.gdignore
tools/godot.sh --headless --import >/dev/null 2>&1
tools/godot.sh --headless --export-release "${1:-Windows}" 2>&1 | grep -i 'error\|warn'
ls -l build
