# mise-hunk-extensions

A [mise package manager plugin](https://mise.jdx.dev/bootstrap/packages/plugins.html) for Hunk extensions on Linux and macOS.
It installs missing extensions from GitHub. Existing versions and Hunk's disabled settings stay in place.

## Bootstrap

Install Hunk 0.25 or later and Git.
If you manage Hunk with mise, use a backend-qualified key in your global `[tools]`, such as `"aqua:modem-dev/hunk" = "latest"`.
The package manager takes the short name `hunk`.
The integration tests use mise 2026.11.14 and Hunk 0.25.0.

Add these entries to a trusted `mise.toml`:

```toml
[bootstrap.plugins]
hunk = "https://github.com/prepin/mise-hunk-extensions"

[bootstrap.packages]
"hunk:prepin/hunk-go-review-filter" = "latest"
"hunk:prepin/hunk-sort-by-path" = "latest"
```

Run these commands as the Hunk user:

```sh
mise bootstrap plugins apply
mise bootstrap packages status
mise bootstrap packages apply --manager hunk --dry-run
mise bootstrap packages apply --manager hunk --yes
```

## Install behavior

Use `"hunk:<owner>/<repo>" = "latest"`. The repository name must start with a letter or digit and contain only letters, digits, hyphens, or underscores.
Hunk records the exact repository name, including its letter case. Declare only one source per repository name.

`"latest"` installs the upstream default branch on the first install. It accepts any existing record for that name, even if the install files are missing.
Status and dry runs read `hunk extension list`. They do not install extensions or start the Hunk UI.
Hunk 0.25 can report a damaged registry as empty. The CLI does not report that read error.
The plugin does not pin, upgrade, or remove extensions. Use `hunk extension` directly for those operations.

Bootstrap runs that share a Hunk registry use the same install lock. Direct Hunk commands do not use this lock.
If a bootstrap process stops abruptly and leaves the lock behind, make sure that no install is running before you remove it.
The lock directory is `.mise-bootstrap.lock` inside Hunk's `extensions/installed` directory.

## Tests

Run `bash tests/integration.sh` with mise, Hunk, and Git on `PATH`.
The tests use temporary mise and Hunk settings and local Git repositories.
