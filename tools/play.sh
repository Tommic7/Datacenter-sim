#!/bin/sh
# Plays the real game with a script and saves pictures in shots/:  tools/play.sh first_rack [phone|sideways]
cd "$(dirname "$0")/.." || exit 1
tools/godot.sh --headless --import >/dev/null 2>&1
# a play that listens needs the real clock: it says so in a line "# real time"
if grep -q "^# real time" "plays/$1.gd"; then fast=; else fast="--fixed-fps 60"; fi
if [ -z "$DISPLAY" ]; then
	D=$(tools/gl.sh)
	export GALLIUM_OVERRIDE_CPU_CAPS=avx # else drawing without a graphics card uses half-float instructions that some cloud machines lack, and dies
	out=$(LIBGL_DRIVERS_PATH=/usr/lib/x86_64-linux-gnu/dri __EGL_VENDOR_LIBRARY_DIRS=/usr/share/glvnd/egl_vendor.d GODOT_GL="$D" \
		timeout ${PLAY_SECONDS:-120} xvfb-run -a -s '-screen 0 1600x1200x24' tools/godot.sh --audio-driver Dummy $fast -s plays/run.gd -- "$@" 2>&1); code=$?
else
	out=$(tools/godot.sh $fast -s plays/run.gd -- "$@" 2>&1); code=$?
fi
echo "$out" | grep -v '^Godot Engine\|^OpenGL\|^$\|godot-cpu-note\|V-Sync\|set_use_vsync'
echo "$out" | grep -q 'SCRIPT ERROR' && exit 1
exit $code
