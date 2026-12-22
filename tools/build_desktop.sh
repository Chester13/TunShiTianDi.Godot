#!/usr/bin/env bash
# Exports, tests and packs a desktop version. Run it through `make linux` or `make windows`.
# On Windows use tools/export_hd2d.ps1. See build_common.sh for the GODOT variable.
source "$(dirname "${BASH_SOURCE[0]}")/build_common.sh"

platform=${1:-}
case $platform in
    linux) preset='Linux x86_64' template=linux_release.x86_64 program=TunShiTianDi.x86_64 ;;
    windows) preset='Windows x86_64' template=windows_release_x86_64.exe program=TunShiTianDi.exe ;;
    *) fail "usage: build_desktop.sh linux|windows" ;;
esac
command -v python3 >/dev/null || fail "python3 not found"
find_godot
templates=${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$godot_release
[[ -f $templates/$template ]] ||
    fail "missing $templates/$template, install the $godot_release export templates in the Godot editor"
name=$(sed -n 's/^config\/version="\([0-9.]*\)"$/\1/p' project.godot)
[[ -n $name ]] || fail "no version in project.godot"

open_output "$platform"
game=$out/game
archive=TunShiTianDi-HD2D-v$name-${platform^}-x64.zip
rm -rf "$game"
mkdir "$game"
trap 'rm -rf "$out/profile" "$out/$archive.tmp"' EXIT

echo "Importing resources with Godot $godot_version"
godot_step import --import
echo "Exporting v$name for $preset"
godot_step export --export-release "$preset" "$game/$program"
[[ -s $game/$program && -s $game/TunShiTianDi.pck ]] || fail "nothing was exported, see $out/export.log"

# Start the exported game with an empty profile, away from the player's saves.
# The Windows program cannot run here, so the editor loads its resource pack instead.
cd "$game"
if [[ $platform == linux ]]; then
    run=("./$program")
else
    run=("$godot" --main-pack TunShiTianDi.pck)
fi
rm -rf "$out/profile"
XDG_DATA_HOME=$out/profile XDG_CONFIG_HOME=$out/profile XDG_CACHE_HOME=$out/profile \
    timeout 60 "${run[@]}" --headless --quit-after 60 >"$out/run.log" 2>&1 ||
    fail "the exported game does not start, see $out/run.log"
grep -q 'Godot loaded ROM data' "$out/run.log" && ! grep -q 'SCRIPT ERROR' "$out/run.log" ||
    fail "the exported game does not load, see $out/run.log"

if [[ $platform == linux ]]; then
    printf '%s\n' '#!/bin/sh' "cd \"\$(dirname \"\$0\")\" && exec ./$program -- --hd2d-tour" >play-village.sh
    chmod +x "$program" play-village.sh
else
    printf '%s\r\n' '@echo off' "start \"\" \"%~dp0$program\" -- --hd2d-tour" >play-village.cmd
fi
# The same documents as in tools/export_hd2d.ps1.
(cd "$root" && cp --parents -t "$game" README.md CHANGELOG.md LICENSE THIRD_PARTY.md \
    licenses/Godot-LICENSE.txt licenses/Godot-COPYRIGHT.txt licenses/SourceHanSerif-OFL.txt \
    docs/screens/village.png docs/screens/world.png docs/screens/battle.png \
    docs/战利品掉率.md tools/BUILD_ANDROID.md)

# zipfile keeps the executable bit and marks the Chinese file name as UTF-8 in every locale.
python3 -I -m zipfile -c "$out/$archive.tmp" ./*
cd "$out"
mv "$archive.tmp" "$archive"
sha256sum "$archive" >"$archive.sha256"
echo "Verified $out/$archive"
cat "$archive.sha256"
