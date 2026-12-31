#!/bin/sh
# Finds Godot 4.8: $GODOT, then `godot` on the path, then the copy from the Nix store.
# In a cloud container without Godot, this fetches it (signed, about 150 MB):
#   nix-store --realise /nix/store/xhibhygx4d956x18gkdqx5aap0np3pdk-godot-4.8-stable
N=/nix/store/xhibhygx4d956x18gkdqx5aap0np3pdk-godot-4.8-stable
G=${GODOT:-$(command -v godot || echo $N/bin/godot)}
if [ ! -x "$G" ]; then PATH=$PATH:/nix/var/nix/profiles/default/bin nix-store --realise $N >&2 || exit 1; fi
[ -n "$GODOT_GL" ] && export LD_LIBRARY_PATH="$GODOT_GL"
exec "$G" "$@"
