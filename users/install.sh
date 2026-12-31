#!/usr/bin/env bash
#
# install.sh — deploy this repo's per-user + host config to their live locations.
#
# This is a thin ORCHESTRATOR: the shared deploy environment + helpers live in
# installers/common.sh, and each deploy step is its own standalone, individually
# runnable script under installers/. install.sh sources common.sh, guards the
# operator, and runs the installers below in order. First step (run-builders)
# regenerates all per-user artifacts (dev's CLAUDE.md, etc.) so a deploy always
# ships freshly-built files. Each installer names its tier in its output.
#
# Tiers, by trust level:
#   dev-tier    users/dev/CLAUDE.md      -> ~dev/.agents/AGENTS.md     (copy; symlinked to ~dev/.claude/CLAUDE.md + ~dev/.dsh/AGENTS.md)
#               users/dev/skills/*       -> ~dev/.agents/skills/*      (copy; symlinked to ~dev/.claude/skills; dsh reads ~/.agents/skills)
#               users/dev/memory/<proj>/* -> ~dev/.agents/memory/* + ~dev/.dsh/memory/* (copy; Claude via symlink, dsh via memory-standard)
#               users/dev/mcp/*.json     -> dev's Claude MCP servers    (claude mcp reconcile; dev's own config)
#               users/dev/localbin/*     -> ~dev/.local/bin/*          (copy, 0755; on PATH)
#               users/dev/.config/**     -> ~dev/.config/**            (copy 0644; e.g. agent-office)
#               users/dev/.bashrc.d/*    -> ~dev/.bashrc.d/*           (copy; box-specific, additive alongside dev-env's)
#               (git identity)           -> ~dev/.gitconfig user.*     (git config --global; commits credit Surxe)
#               (cross-repo) todo/bin/todo -> ~dev/.local/bin/todo     (copy; dev's own home)
#   ethan-tier  users/ethan/.bashrc.d/*  -> ~ethan/.bashrc.d/*         (copy; runs AS ethan)
#               users/ethan/localbin/*   -> ~ethan/.local/bin/*        (copy, 0755; on PATH)
#               (cross-repo) todo/bin/todo -> ~ethan/.local/bin/todo   (copy, 0755; gated vs todo's origin/master)
#               users/ethan/desktop-entries/*.desktop
#                                        -> ~ethan/.local/share/applications/*  (menu, 0644)
#                                        +  ~ethan/Desktop/*                     (icon, 0755)
#               users/ethan/.config/**   -> ~ethan/.config/**          (copy 0644; e.g. fastfetch)
#               users/ethan/kde-global-shortcuts.conf
#                                        -> ~ethan/.config/kglobalshortcutsrc   (per-key merge)
#               users/ethan/kde-xkb-options.conf
#                                        -> ~ethan/.config/kxkbrc [Layout] Options (list merge)
#               users/ethan/kde-input-devices.conf
#                                        -> ~ethan/.config/kcminputrc [Libinput] per device (per-key; live via KWin D-Bus)
#               (cross-repo) spotifixed/spotifixed/
#                                        -> ~ethan/.local/share/spotifixed/spotifixed/
#                                                                      (extracted from the checked-out commit; gated vs its origin/main)
#   root-tier   system/usr-local-sbin/*  -> /usr/local/sbin/*          (sudo install, 0755)
#               system/etc-sudoers.d/*   -> /etc/sudoers.d/*           (sudo install, 0440 + visudo -c)
#               system/etc-udev-rules.d/* -> /etc/udev/rules.d/*       (sudo install, 0644; reload+trigger on change)
#               system/etc-sddm.conf.d/* -> /etc/sddm.conf.d/*         (sudo install, 0644; only when changed; no sddm restart)
#
# Debug/timing: pass --debug (or set MYSYS_DEBUG=1) to time each deploy step and
# print a "slowest first" summary at the end. Timing is measured at THIS orchestrator
# level (wall-clock around each installers/*.sh), so it covers every step uniformly
# without touching the individual, standalone-runnable installers. Use it to spot
# which steps dominate a deploy before optimizing them.
#
# Operator: must be run as ethan (or root). It deploys all three tiers, including
# dev's CLAUDE.md (written via sudo -u dev). Refuses for any other user. (This
# guard, plus sudo + ethan's private home, is the real boundary — file-exec perms
# in this dev-writable repo are not, since dev could `bash install.sh` regardless.)
#
# SECURITY NOTE (deliberate trade-off): privileged files are deployed by COPY from
# the local WORKING TREE, which is dev-writable. A local edit to an ethan/root file
# therefore reaches ethan/root on the next deploy — the GitHub merge gate does NOT
# cover local tampering. Mitigation: every privileged file is diffed against the
# ethan-approved `origin/master` and requires explicit confirmation before install
# (the "review gate" in common.sh). This narrows, but does not close, that window.
# Note the review gate covers each DEPLOYED file; it does not cover install.sh nor
# these installers/*.sh themselves (unchanged from when this was one monolith). See
# development/git-workflow.md.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"   # .../users
source "$SCRIPT_DIR/installers/common.sh"

# --- args: --debug (or MYSYS_DEBUG=1) enables per-step timing. ---
DEBUG="${MYSYS_DEBUG:-0}"
for arg in "$@"; do
    case "$arg" in
        --debug|-d) DEBUG=1 ;;
        *) say "install.sh: unknown argument '$arg' (supported: --debug)" >&2; exit 2 ;;
    esac
done

# Ordered deploy steps (basenames under installers/). This array IS the canonical
# run order; dependencies are filesystem-based, so order matters:
#   - run-builders first, so freshly-built artifacts ship;
#   - todo-ethan before ethan-bin (todo-capture delegates to the deployed todo);
#   - desktop-entries before ethan-shortcuts (hotkeys bind to deployed .desktops).
INSTALLERS=(
  run-builders             # regenerate artifacts before shipping them
  root-tier                # host scripts, sudoers/udev/sddm drop-ins (sudo)
  ethan-bashrc             # ethan's .bashrc.d modules
  ethan-ssh                # ethan's SSH config + keys for todo-hub (before todo-ethan/sync)
  todo-ethan               # reviewed todo bin -> ethan's ~/.local/bin (before todo-capture)
  ethan-bin                # PATH executables (todo-capture) -> ethan's ~/.local/bin
  ethan-config             # ~/.config trees (fastfetch, systemd units, ...) -> ethan's ~/.config
  clip-discord             # clip-db: create Discord post spool + enable queue watcher
  tv-dashboard-link        # TV dashboard: enable the PC side of its "PC mode" button
  claude-tts               # spoken Claude output: dev tts CLI + piper, ethan player + spool + watchers
  spotifixed               # spotifixed: reviewed package copy -> ethan's ~/.local/share; shared cache/state dirs
  desktop-entries          # .desktop launchers -> ethan's menu + desktop
  ethan-shortcuts          # global hotkeys -> ~ethan/.config/kglobalshortcutsrc
  ethan-xkb-options        # xkb options (caps:menu) merged into ~ethan/.config/kxkbrc
  ethan-input-devices      # per-device input settings (TV keyboard scroll) -> ~ethan/.config/kcminputrc
  ethan-plasmarc           # plasmarc tweaks (tooltip delay) -> ~ethan/.config/plasmarc
  ethan-plasmoids          # local Plasma widgets (launcher-group) -> ethan's ~/.local/share
  ethan-taskbar-groups     # assert launcher-group + minimized-TM config from conf
  dev-claude-md            # dev's global instructions -> ~dev/.agents/AGENTS.md (+ ~/.claude/CLAUDE.md, ~/.dsh/AGENTS.md symlinks)
  dev-skills               # dev's box-local skills -> ~dev/.agents/skills (symlinked into ~/.claude/skills; dsh reads natively)
  dev-memory               # dev's box-local memory -> ~dev/.agents/memory + ~dev/.dsh/memory (Claude + DeepSeek Harness)
  dev-env-layer            # shared dev config layer (skills, cc/ds, statusline, memories, dsh plugin) from ../dev-env
  dev-bashrc               # dev's box-specific .bashrc.d modules (todo sync, hs) -> ~dev/.bashrc.d
  dev-mcp                  # dev's Claude MCP servers (reconcile from users/dev/mcp/*.json)
  dev-ssh                  # copy ethan's todo/home-server SSH config + key into dev's ~/.ssh
  dev-config               # ~/.config trees (agent-office) -> dev's ~/.config
  dev-bin                  # dev's PATH executables (new) -> ~dev/.local/bin via sudo -u dev
  todo-dev                 # copies todo/bin/todo -> dev's ~/.local/bin via sudo -u dev
  dev-todo-sync            # dev's todo hub sync: user path/service + 'hub' remote + linger
)

# --- source-repo freshness: before deploying, check each source repo against its
#     default branch (its upstream, e.g. origin/master or origin/main). Only a repo
#     checked out ON its default branch is checked: any other checkout (a feature
#     branch under test, a detached HEAD) is deployed exactly as it stands, since
#     install.sh is how a change is tested before it merges. On the default branch,
#     matching how a workstation deploy should treat drift:
#       * up to date            -> nothing;
#       * purely behind + CLEAN  -> fast-forward it, so the deploy ships the latest
#                                   committed config;
#       * behind + LOCAL CHANGES -> don't touch the tree; report how many commits
#                                   behind it is and remind to pull (diverged / non-ff
#                                   history is reported the same way).
#     "Local changes" = uncommitted tracked edits, or local commits ahead of upstream.
#     Git runs as dev because both repos are dev-owned (a fetch/pull as ethan or root
#     would leave root-owned objects and trip git's dubious-ownership guard). The SELF
#     repo (this one) is flagged via SELF_UPDATED when it fast-forwards, so the caller
#     can re-exec install.sh on the refreshed tree. Warnings surface inline and, once
#     logging is up, in the end-of-run summary.
SELF_UPDATED=0
sync_source_repo() {   # $1 = repo root, $2 = label, $3 = "self" | "other"
    local root="$1" label="$2" kind="$3"
    # -e, not -d: in a `git worktree` checkout .git is a file.
    [ -e "$root/.git" ] || { warn "$label: not a git repo at $root — skipping freshness check"; return 0; }
    if ! on_default_branch "$root"; then
        say ">> $label: on '$(checkout_label "$root")', not the default branch — deploying the active checkout as-is"
        return 0
    fi
    as_dev git -C "$root" fetch -q origin 2>/dev/null || true
    local base
    base="$(as_dev git -C "$root" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)"
    [ -n "$base" ] || base="$(as_dev git -C "$root" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)"
    if [ -z "$base" ] || ! as_dev git -C "$root" rev-parse --verify -q "$base" >/dev/null 2>&1; then
        warn "$label: no upstream/default branch to compare against — skipping freshness check"
        return 0
    fi
    local behind ahead
    behind="$(as_dev git -C "$root" rev-list --count "HEAD..$base" 2>/dev/null || echo 0)"
    ahead="$(as_dev git -C "$root" rev-list --count "$base..HEAD" 2>/dev/null || echo 0)"
    [ "${behind:-0}" -gt 0 ] || { say ">> $label: up to date with $base"; return 0; }

    local dirty=0
    as_dev git -C "$root" diff --quiet --ignore-submodules HEAD 2>/dev/null || dirty=1

    if [ "$dirty" -eq 0 ] && [ "${ahead:-0}" -eq 0 ]; then
        if as_dev git -C "$root" merge --ff-only -q "$base" 2>/dev/null; then
            say ">> $label: fast-forwarded $behind commit(s) to $base"
            [ "$kind" = self ] && SELF_UPDATED=1
        else
            warn "$label: $behind commit(s) behind $base but fast-forward failed — run: git -C $root pull"
        fi
    else
        local why="local uncommitted changes"
        [ "${ahead:-0}" -gt 0 ] && why="$ahead local commit(s) ahead of $base"
        warn "$label: $behind commit(s) behind $base ($why) — remember to: git -C $root pull"
    fi
}

case "$ME" in
    ethan|root)
        # Sync the two source repos (this repo + the shared dev-env layer) before
        # deploying, unless a prior fast-forward already re-exec'd us (guard). Done
        # before logging so a self fast-forward's re-exec leaves no stray half-log.
        if [ -z "${MYSYS_SELF_SYNCED:-}" ]; then
            sync_source_repo "$REPO_ROOT"    "my-system" self
            sync_source_repo "$DEV_ENV_REPO" "dev-env"   other
            if [ "$SELF_UPDATED" = 1 ]; then
                say ">> my-system fast-forwarded — re-running install.sh on the updated tree"
                exec env MYSYS_SELF_SYNCED=1 bash "$0" "$@"
            fi
        fi

        # --- Run logging (pruneable): tee all output to a timestamped log and keep
        #     the newest KEEP_LOGS. The very first line printed is the log path, so
        #     it's obvious where to look afterwards. Logs live in the sanctioned
        #     scratch area (writable by both ethan and root; not a /var/log system
        #     change), and any developers-group member can prune it. tee runs async
        #     via process substitution, so its PID is waited on in the EXIT trap
        #     below — otherwise output (even this first line) can race and vanish. ---
        LOG_DIR="/srv/dev/scratch/my-system-install-logs"
        KEEP_LOGS=10
        mkdir -p "$LOG_DIR"
        LOG_FILE="$LOG_DIR/install-$(date +%Y%m%d-%H%M%S)-$ME.log"
        ls -1t "$LOG_DIR"/install-*.log 2>/dev/null | tail -n +$((KEEP_LOGS + 1)) | xargs -r rm -f || true
        exec > >(tee -a "$LOG_FILE") 2>&1
        TEE_PID=$!
        say "logging to $LOG_FILE"

        [ "$DEBUG" = 1 ] && _dbg=" [debug: step timing on]" || _dbg=""
        say "== deploy (operator: $ME)$_dbg =="

        # Run-log: a shared file each step's warn() appends "<step>\t<message>"
        # records to, so a non-fatal warning emitted deep in a child installer (its
        # own subprocess — an in-memory list can't reach us) can be replayed in the
        # end-of-run summary instead of scrolling away. Exported so every
        # installers/*.sh inherits it; removed on exit.
        MYSYS_RUN_LOG="$(mktemp "${TMPDIR:-/tmp}/mysys-install.XXXXXX")"
        export MYSYS_RUN_LOG
        trap 'rm -f "$MYSYS_RUN_LOG"; exec >&- 2>&-; wait "$TEE_PID" 2>/dev/null' EXIT

        # Pre-fetch each review-gated repo's origin ONCE for the whole run, then tell
        # children to skip their own fetch (MYSYS_NO_FETCH). Previously every per-file
        # review gate fetched, so N gated files cost N network round trips per step.
        git -C "$REPO_ROOT" fetch -q origin 2>/dev/null || true
        git -C "$TODO_REPO" fetch -q origin 2>/dev/null || true
        git -C "$CLAUDE_TTS_REPO" fetch -q origin 2>/dev/null || true
        git -C "$SPOTIFIXED_REPO" fetch -q origin 2>/dev/null || true
        export MYSYS_NO_FETCH=1

        STEP_NAMES=(); STEP_MS=(); FAILED=()
        for name in "${INSTALLERS[@]}"; do
            export STEP_NAME="$name"        # warn() tags its records with this
            _t0="$(now_ms)"
            # Per-installer failure isolation: a non-zero exit is RECORDED and the
            # deploy CONTINUES. The guarantee is per-installer, not per-command —
            # each installer's own `set -e` still stops it at its first hard error.
            # An `if` condition is set -e's standard exemption, so a failing step
            # never trips THIS orchestrator's set -e.
            if bash "$SCRIPT_DIR/installers/$name.sh"; then :; else
                rc=$?
                FAILED+=("$name (exit $rc)")
                say "!! step '$name' FAILED (exit $rc) — continuing"
            fi
            _dt="$(( $(now_ms) - _t0 ))"
            STEP_NAMES+=("$name"); STEP_MS+=("$_dt")
            [ "$DEBUG" = 1 ] && say "   [debug] $name: $(fmt_dur "$_dt")"
        done
        unset STEP_NAME

        if [ "$DEBUG" = 1 ]; then
            say ""
            say "== debug: step timings (slowest first) =="
            total_ms=0
            for i in "${!STEP_NAMES[@]}"; do
                total_ms="$(( total_ms + STEP_MS[i] ))"
            done
            for i in "${!STEP_NAMES[@]}"; do
                printf '%s\t%s\n' "${STEP_MS[i]}" "${STEP_NAMES[i]}"
            done | sort -rn | while IFS=$'\t' read -r ms nm; do
                printf '   %9s  %s\n' "$(fmt_dur "$ms")" "$nm"
            done
            printf '   %9s  %s\n' "$(fmt_dur "$total_ms")" "TOTAL"
        fi

        # --- end-of-run summary: replay every warning, then every failed step, so
        #     neither gets lost in a long deploy's scrollback. Exit non-zero if any
        #     step failed, so callers/automation can detect a partial deploy. ---
        if [ -s "$MYSYS_RUN_LOG" ]; then
            say ""
            say "== warnings ($(wc -l <"$MYSYS_RUN_LOG" | tr -d ' ')) =="
            while IFS=$'\t' read -r _step _msg; do
                printf '   [%s] %s\n' "$_step" "$_msg"
            done <"$MYSYS_RUN_LOG"
        fi
        if [ "${#FAILED[@]}" -gt 0 ]; then
            say ""
            say "== FAILED steps (${#FAILED[@]}) =="
            for f in "${FAILED[@]}"; do say "   $f"; done
            say "== done (with ${#FAILED[@]} failed step(s)) =="
            exit 1
        fi
        ;;
    *)
        say "install.sh must be run as ethan (it deploys privileged files)." >&2
        say "current user: '$ME' — refusing." >&2
        exit 1 ;;
esac
say "== done =="
