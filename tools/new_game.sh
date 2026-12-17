#!/bin/sh
# Makes a new game project with the engine in it:  tools/new_game.sh ../my-game
set -e
if [ -z "$1" ]; then
	echo "usage: $0 <new folder>" >&2
	exit 2
fi
if [ -e "$1" ]; then
	echo "$1 already exists" >&2
	exit 1
fi
here=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$1/addons"
cp -R "$here/starter/project.godot" "$here/starter/export_presets.cfg" "$here/starter/icon.svg" "$here/starter/game" "$here/starter/.taplo.toml" "$1/"
cp "$here/starter/gitignore" "$1/.gitignore"
cp -R "$here/addons/trial_engine" "$1/addons/"
# Godot needs the export folder to exist, and must not import what is in it.
mkdir -p "$1/build/web"
touch "$1/build/.gdignore"
echo "Made $1. Open its project.godot in Godot and press F5."
