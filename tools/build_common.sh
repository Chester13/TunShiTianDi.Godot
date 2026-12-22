# Shared by build_android.sh and build_desktop.sh, which source it.
#
#   GODOT  Godot 4.8 editor (default: godot on PATH, then ~/.local/share/godot/editor)
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

fail() {
    echo "error: $*" >&2
    exit 1
}

# Sets godot, godot_version and godot_release (for example 4.8.stable).
find_godot() {
    godot=${GODOT:-$(command -v godot || true)}
    if [[ -z $godot ]]; then
        godot=$(find "$HOME/.local/share/godot/editor" -maxdepth 1 -name 'Godot_v4.8*-stable_linux.*' 2>/dev/null |
            sort -V | tail -n 1)
    fi
    [[ -n $godot ]] || fail "Godot 4.8 not found, set GODOT"
    godot_version=$("$godot" --version) || fail "cannot run $godot"
    [[ $godot_version =~ ^(4\.8(\.[0-9]+)?\.stable)\. ]] ||
        fail "expected Godot 4.8 stable, found $godot_version at $godot"
    godot_release=${BASH_REMATCH[1]}
}

# Sets out. Godot would otherwise import the pictures of earlier builds as game resources.
open_output() {
    out=$root/build/$1
    mkdir -p "$out"
    touch "$out/.gdignore"
    # Godot copies ANDROID_HOME and JAVA_HOME into its editor settings once and ignores later changes.
    # Private settings keep the build independent of them. Export templates stay in the data directory.
    rm -rf "$out/config"
}

# Usage: godot_step <log name> <arguments>. Godot can report a script error and still exit with 0.
godot_step() {
    local log=$out/$1.log
    shift
    if ! XDG_CONFIG_HOME=$out/config "$godot" --headless --path "$root" "$@" >"$log" 2>&1 ||
        grep -q 'SCRIPT ERROR' "$log"; then
        tail -n 40 "$log" >&2
        fail "Godot failed, see $log"
    fi
}
