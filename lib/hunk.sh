#!/bin/sh
set -eu

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

inventory() {
    output=$(hunk extension list) ||
        fail "Could not read Hunk inventory: hunk extension list failed"
    # Hunk 0.25 prints no table header and uses two spaces between columns.
    printf '%s\n' "$output" | awk '
        NR == 1 && $0 == "No managed extension installs." { empty = 1; next }
        empty && NR == 2 && /^Install one with / { next }
        !empty && /^([A-Za-z0-9][A-Za-z0-9_-]*|npm:[^[:space:]]+)  / { print $1; next }
        { invalid = 1 }
        END { if (invalid) exit 1 }
    ' || fail "Unrecognized output from hunk extension list"
}

if [ "$#" -eq 0 ]; then
    inventory
    exit
fi

source=$1
id=$2
# Hunk uses this registry path on Linux and macOS. Lock the whole registry.
config_home=${XDG_CONFIG_HOME:-}
if [ -z "$config_home" ]; then
    home=${HOME:-${USERPROFILE:-}}
    [ -n "$home" ] || fail "Set HOME or XDG_CONFIG_HOME to locate the Hunk install directory"
    config_home=$home/.config
fi
case "$config_home" in
    /*) ;;
    *) config_home=./$config_home ;;
esac
root=$config_home/hunk/extensions/installed
mkdir -p "$root"
lock=$root/.mise-bootstrap.lock
attempts=60
# shortcut: a hard kill can leave this directory behind, until Hunk provides its own lock.
until mkdir "$lock" 2>/dev/null; do
    [ "$attempts" -gt 0 ] || fail "Timed out waiting for Hunk install lock: $lock"
    attempts=$((attempts - 1))
    sleep 1
done
trap 'rmdir "$lock"' EXIT
trap 'exit 1' HUP INT TERM

names=$(inventory) || exit 1
if printf '%s\n' "$names" | grep -Fxq "$id"; then
    exit 0
fi

hunk extension install "$source" --yes || fail "Could not install Hunk extension $id from $source"
