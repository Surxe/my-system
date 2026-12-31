#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "$(readlink -f "$0")")" && pwd)/common.sh"

# --- dev-tier: mirror declared ~/.config trees into dev's home (dev's files) ---
# The dev counterpart of ethan-config. Same trust model as dev-bin: dev already controls
# its home, so there is NO review gate. Additive: never prunes files dev has but the
# repo doesn't.
deploy_dev_config() {
    local root="$REPO_ROOT/users/dev/.config" f dest
    [ -d "$root" ] || { say "dev-config: no $root — skipping"; return; }
    while IFS= read -r -d '' f; do
        dest="$DEV_HOME/.config/${f#"$root"/}"
        as_dev install -D -m 0644 "$f" "$dest"
        say "dev-tier: installed $dest"
    done < <(find "$root" -type f -print0)
}
deploy_dev_config
