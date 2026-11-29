#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
mise_bin=$(command -v mise)
hunk_bin=$(command -v hunk)
git_bin=$(command -v git)
test_path="$(dirname -- "$git_bin"):/usr/bin:/bin"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/mise-hunk-extensions.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT

home="$tmp/home with space"
config="$tmp/hunk config"
installed="$config/hunk/extensions/installed"
mkdir -p "$home" "$tmp/tool/bin" "$tmp/project" "$tmp/upstream" "$tmp/runtime"
install -m 755 "$root/tests/fixtures/hunk" "$tmp/tool/bin/hunk"
ln -s bin/hunk "$tmp/tool/hunk"

run_git() {
    env -i HOME="$home" PATH="$test_path" GIT_CONFIG_NOSYSTEM=1 \
        "$git_bin" -c user.name=Test -c user.email=test@example.org "$@"
}

commit_fixture() {
    run_git -C "$1" add .
    run_git -C "$1" commit -qm 'Fixture revision'
}

cp -r "$root"/{metadata.lua,mise.plugin.toml,hooks,lib} "$tmp/upstream"
run_git -C "$tmp/upstream" init -q
commit_fixture "$tmp/upstream"

go=prepin/hunk-go-review-filter
sort=prepin/hunk-sort-by-path
for source in "$go" "$sort" example/race example/broken; do
    repo="$tmp/extensions/$source"
    mkdir -p "$repo"
    run_git -C "$repo" -c init.defaultBranch=fixture-default init -q
    printf '{"name":"%s","version":"1.0.0"}\n' "${source##*/}" > "$repo/package.json"
    if [[ $source != example/broken ]]; then
        printf 'export default function () {}\n' > "$repo/index.ts"
    fi
    commit_fixture "$repo"
done
run_git config --global "url.file://$tmp/extensions/.insteadOf" https://github.com/

cd "$tmp/project"
run_mise() {
    env -i HOME="$home" PATH="$test_path" XDG_RUNTIME_DIR="$tmp/runtime" \
        XDG_CONFIG_HOME="$config" XDG_STATE_HOME="$tmp/xdg-state" \
        GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file \
        MISE_CONFIG_DIR="$tmp/config" MISE_SYSTEM_CONFIG_DIR="$tmp/system" \
        MISE_GLOBAL_CONFIG_FILE="$tmp/global.toml" MISE_DATA_DIR="$tmp/data" \
        MISE_CACHE_DIR="$tmp/cache" MISE_STATE_DIR="${test_state:-$tmp/state}" MISE_ENV_CACHE=0 \
        MISE_TRUSTED_CONFIG_PATHS="$tmp" REAL_HUNK="$hunk_bin" TEST_ROOT="$tmp" \
        "$mise_bin" "$@"
}

contains() {
    if ! grep -Fq -- "$2" <<<"$1"; then
        printf 'Expected output to contain %s:\n%s\n' "$2" "$1" >&2
        exit 1
    fi
}

fails_with() {
    local expected=$1 output
    shift
    if output=$(run_mise "$@" 2>&1); then
        printf 'Expected mise %s to fail:\n%s\n' "$*" "$output" >&2
        exit 1
    fi
    contains "$output" "$expected"
}

printf '[bootstrap.plugins]\nhunk = "file://%s"\n' "$tmp/upstream" > mise.toml
run_mise bootstrap plugins apply --yes
printf '[tools]\n"aqua:modem-dev/hunk" = "0.25.0"\n' > "$tmp/global.toml"
run_mise link 'aqua:modem-dev/hunk@0.25.0' "$tmp/tool"
run_mise bootstrap packages status
cat >> mise.toml <<'TOML'

[bootstrap.packages]
"hunk:prepin/hunk-go-review-filter" = "latest"
"hunk:prepin/hunk-sort-by-path" = "latest"
TOML

status=$(run_mise bootstrap packages status)
contains "$status" missing
preview=$(run_mise bootstrap packages apply --manager hunk --dry-run 2>&1)
contains "$preview" "would install Hunk extension from $go"
contains "$preview" "would install Hunk extension from $sort"
[[ ! -e "$installed" && ! -e "$tmp/installs" ]]

touch "$tmp/list-error"
fails_with "fixture could not read inventory" bootstrap packages status
fails_with "Could not read Hunk inventory" bootstrap packages apply --yes --manager hunk
rm -- "$tmp/list-error"
touch "$tmp/recheck-error"
fails_with "Could not read Hunk inventory" bootstrap packages apply --yes "hunk:$go"
rm -- "$tmp/recheck-error"
touch "$tmp/bad-output"
fails_with "Unrecognized output from hunk extension list" bootstrap packages status
rm -- "$tmp/bad-output"
fails_with "Invalid Hunk package" bootstrap packages apply --yes "hunk:$go" 'hunk:--owner/repo'
fails_with "Invalid Hunk package" bootstrap packages apply --yes "hunk:$go@fixture-default"
fails_with "More than one source declared" bootstrap packages apply --yes "hunk:$go" 'hunk:other/hunk-go-review-filter'
cp mise.toml "$tmp/unpinned.toml"
printf '[bootstrap.packages]\n"hunk:%s" = "1.0.0"\n' "$go" > mise.toml
contains "$(run_mise bootstrap packages apply --yes --manager hunk 2>&1)" "cannot install pinned version"
cp "$tmp/unpinned.toml" mise.toml
[[ ! -e "$tmp/installs" && ! -e "$installed/.mise-bootstrap.lock" ]]

run_mise bootstrap packages apply --yes "hunk:$go"
printf '[extensions]\ndisabled = ["hunk-go-review-filter", "hunk-sort-by-path"]\n' > "$config/hunk/config.toml"
cp "$config/hunk/config.toml" "$tmp/config-before"
go_repo="$tmp/extensions/$go"
printf '{"name":"hunk-go-review-filter","version":"2.0.0"}\n' > "$go_repo/package.json"
commit_fixture "$go_repo"
run_mise bootstrap packages apply --yes --manager hunk
contains "$(cat "$installed/hunk-go-review-filter/package.json")" '"version":"1.0.0"'
cmp "$config/hunk/config.toml" "$tmp/config-before"
printf '%s\n' "$go" "$sort" > "$tmp/expected-installs"
cmp "$tmp/installs" "$tmp/expected-installs"
cp "$installed/records.json" "$tmp/records-before"

run_mise bootstrap packages apply --yes --manager hunk
status=$(run_mise bootstrap packages status)
contains "$status" installed
[[ $status != *missing* ]]
fails_with "Hunk package upgrades are unsupported" bootstrap packages upgrade --yes --manager hunk
cmp "$installed/records.json" "$tmp/records-before"
cmp "$config/hunk/config.toml" "$tmp/config-before"
cmp "$tmp/installs" "$tmp/expected-installs"

# Hunk still refuses a recorded name when the install directory is missing.
mv "$installed/hunk-sort-by-path" "$tmp/saved-sort"
run_mise bootstrap packages apply --yes "hunk:$sort"
[[ ! -e "$installed/hunk-sort-by-path" ]]
cmp "$tmp/installs" "$tmp/expected-installs"
mv "$tmp/saved-sort" "$installed/hunk-sort-by-path"

fails_with "Could not install Hunk extension broken" bootstrap packages apply --yes 'hunk:example/broken'
[[ ! -e "$installed/broken" && ! -e "$installed/.mise-bootstrap.lock" ]]

# Separate mise state directories share one Hunk profile. Both runs see race missing.
run_mise bootstrap packages apply --yes 'hunk:example/race' > "$tmp/first.log" 2>&1 &
first=$!
for ((attempt = 0; attempt < 100; attempt++)); do
    [[ ! -f "$tmp/install-waiting" ]] || break
    sleep 0.05
done
test_state="$tmp/other-state" run_mise bootstrap packages apply --yes 'hunk:example/race' > "$tmp/second.log" 2>&1 &
second=$!
for ((attempt = 0; attempt < 100; attempt++)); do
    [[ ! -f "$tmp/second-listed" ]] || break
    sleep 0.05
done
touch "$tmp/release-install"
failed=0
wait "$first" || failed=1
wait "$second" || failed=1
if ((failed)) || [[ ! -f "$tmp/install-waiting" || ! -f "$tmp/second-listed" ]]; then
    cat "$tmp/first.log" "$tmp/second.log" >&2
    exit 1
fi
[[ $(grep -Fxc 'example/race' "$tmp/installs") == 1 ]]
[[ ! -e "$installed/.mise-bootstrap.lock" ]]
printf 'Hunk package plugin integration tests passed.\n'
