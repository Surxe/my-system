#!/bin/bash
# Apply the two shared rulesets to existing repos, so Surxe-dev cannot merge without
# Surxe while Surxe merges (or enables auto-merge) with no review and no bypass:
#
#   require-review   1 approval; the Repository admin role (Surxe) is EXEMPT
#   protect-core     PR required, no deletion / force-push; nobody bypasses it
#
# They are separate because an exemption covers a whole ruleset: Surxe skips the
# review but not CI. "exempt" is not "always": auto-merge honours only "exempt".
#
# The definitions are the SINGLE source of truth shared with devscaffold:
# /usr/local/share/devscaffold/{require-review,protect-core}.json, deployed there by
# install.sh. This script computes the target refs -- ~DEFAULT_BRANCH, plus whichever
# of main / master / dev exist on the repo -- and keeps any rule the repo's own
# protect-core has beyond the shared ones (e.g. its required status checks).
# Idempotent: rulesets are updated in place by name. The previous version of each one
# is saved under ~/.local/state/protect-repo/ first.
#
# Must be run by ETHAN, with `gh` authenticated as `Surxe` (repo admin) -- the
# dev identity (Surxe-dev, Write collaborator) cannot change rulesets.
#
# Usage: protect-repo.sh [--dry-run] <repo>...     # <repo> or Surxe/<repo>
set -euo pipefail

SHARE="${DEVSCAFFOLD_SHARE:-/usr/local/share/devscaffold}"

# Their pipelines push to the default branch as Surxe. Nobody bypasses protect-core,
# so applying it would break them.
DIRECT_PUSH=(WRFrontiersDB-Data WRFrontiers-Discount-Visualizer)

usage() { echo "usage: protect-repo.sh [--dry-run] <repo>..." >&2; exit 1; }
die() { echo "error: $*" >&2; exit 1; }

dry=""
[ "${1:-}" = --dry-run ] && { dry=--dry-run; shift; }
[ $# -gt 0 ] || usage
case "$1" in -*) usage ;; esac

# --- several repos: one run each, so a failure does not stop the rest.
if [ $# -gt 1 ]; then
    failed=()
    for r in "$@"; do "$BASH" "$0" ${dry:+"$dry"} "$r" || failed+=("$r"); echo; done
    [ ${#failed[@]} -eq 0 ] || die "failed: ${failed[*]}"
    exit 0
fi

for f in require-review protect-core; do
    [ -r "$SHARE/$f.json" ] || die "cannot read $SHARE/$f.json -- run install.sh to" \
        "deploy it, or set DEVSCAFFOLD_SHARE to its directory."
done

repo="$1"
[[ "$repo" == */* ]] || repo="Surxe/$repo"
echo "== $repo"
for r in "${DIRECT_PUSH[@]}"; do
    [ "${repo#*/}" != "$r" ] || { echo "SKIPPED: its pipeline pushes to the default branch"; exit 0; }
done

# --- auth: prefer gh's own auth; else GH_TOKEN; else lift the PAT from
#     ~/.git-credentials (this script is meant to be run BY ethan, as himself,
#     whose stored credential is the Surxe admin PAT).
if ! gh auth status >/dev/null 2>&1 && [ -z "${GH_TOKEN:-}" ]; then
    if [ -r "$HOME/.git-credentials" ]; then
        tok=$(grep -m1 '@github\.com' "$HOME/.git-credentials" \
              | sed -E 's#https://[^:]*:([^@]+)@.*#\1#') || true
        [ -n "${tok:-}" ] && export GH_TOKEN="$tok"
    fi
fi
gh api user -q .login >/dev/null 2>&1 \
    || die "gh is not authenticated. Run 'gh auth login' or export GH_TOKEN."
[ -n "$dry" ] || [ "$(gh api "repos/$repo" -q .permissions.admin)" = true ] \
    || die "gh's account is not an admin of $repo"

# --- which refs to protect: always ~DEFAULT_BRANCH, plus main/master/dev when
#     that branch actually exists on the repo (by name, regardless of default).
include='["~DEFAULT_BRANCH"]'
for b in main master dev; do
    # Exact-match on the returned name: GitHub keeps branch-rename redirects
    # (e.g. a request for 'master' can 302 to 'main' and return name "main"),
    # so a bare success would wrongly report a renamed-away branch as present.
    if [ "$(gh api "repos/$repo/branches/$b" -q .name 2>/dev/null)" = "$b" ]; then
        include=$(jq -c --arg r "refs/heads/$b" '. + [$r]' <<<"$include")
    fi
done
echo "refs: $include"

rulesets=$(gh api "repos/$repo/rulesets?includes_parents=false")

# Create or update one ruleset by name, then check that GitHub stored the review
# count and bypass list we sent.
apply() {
    local name="$1" id old='{"rules":[]}' payload live want
    id=$(jq -r --arg n "$name" '[.[] | select(.name == $n) | .id][0] // empty' <<<"$rulesets")
    [ -z "$id" ] || old=$(gh api "repos/$repo/rulesets/$id")
    payload=$(jq --argjson include "$include" --argjson old "$old" '
        .conditions.ref_name.include = $include
        | [.rules[].type] as $shared
        | .rules += [$old.rules[] | select(.type as $t | $shared | index($t) | not)]
        ' "$SHARE/$name.json")
    echo "$name: $([ -n "$id" ] && echo "update #$id" || echo create): rules $(jq -c '[.rules[].type]' <<<"$payload")"
    if [ -n "$dry" ]; then jq -c . <<<"$payload"; return; fi

    if [ -n "$id" ]; then
        local dir="$HOME/.local/state/protect-repo"
        mkdir -p "$dir"
        printf '%s\n' "$old" > "$dir/${repo#*/}.$name.$(date +%Y%m%dT%H%M%S).json"
        gh api -X PUT "repos/$repo/rulesets/$id" --input - <<<"$payload" >/dev/null
    else
        id=$(gh api -X POST "repos/$repo/rulesets" --input - -q .id <<<"$payload")
    fi
    live=$(gh api "repos/$repo/rulesets/$id")
    want='[.enforcement, [.bypass_actors[] | {actor_id, actor_type, bypass_mode}],
           ([.rules[].type] | sort),
           [.rules[] | select(.type == "pull_request")
            | .parameters | .required_approving_review_count, .require_last_push_approval]]'
    [ "$(jq -cS "$want" <<<"$live")" = "$(jq -cS "$want" <<<"$payload")" ] \
        || die "$name (#$id) was not stored as sent"
}

# The review gate first (and checked): protect-core no longer has one, so dev must
# never see the new protect-core without it.
apply require-review
apply protect-core

# --- another ruleset that wants approvals would still block Surxe's merges.
jq -r '.[] | select(.target == "branch" and .name != "require-review" and .name != "protect-core")
       | "\(.id) \(.name)"' <<<"$rulesets" \
| while read -r id name; do
    n=$(gh api "repos/$repo/rulesets/$id" \
        -q '[.rules[] | select(.type == "pull_request") | .parameters.required_approving_review_count] | add // 0')
    [ "$n" = 0 ] || echo "NOTE: '$name' also requires a review. If it is superseded:" \
                         "gh api -X DELETE repos/$repo/rulesets/$id"
done
[ -n "$dry" ] && echo "dry run: nothing changed" || echo "done"
