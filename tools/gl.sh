#!/bin/sh
# Prints a folder with links to this computer's own graphics driver (Mesa), for a Godot from the Nix store,
# which does not look for one outside the store. Only needed in a container.
S=/usr/lib/x86_64-linux-gnu; D=/tmp/godot-gl
if [ ! -e "$D/done" ]; then
	mkdir -p "$D"
	for l in "$S/libGLX_mesa.so.0" "$S/libEGL_mesa.so.0"; do
		[ -e "$l" ] || continue
		ln -sf "$(readlink -f "$l")" "$D/$(basename "$l")"
		ldd "$l" | awk '/=> \//{print $1,$3}' | grep -v '^libc\.\|^libm\.\|^libpthread\|^libdl\|^librt\|^ld-' | while read -r n p; do ln -sf "$p" "$D/$n"; done
	done
	touch "$D/done"
fi
echo "$D"
