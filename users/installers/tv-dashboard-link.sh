#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "$(readlink -f "$0")")" && pwd)/common.sh"

# --- ethan-tier: enable the PC side of the TV dashboard's "PC mode" button ---
# ethan-bin and ethan-config already deployed the script and its two user units; this
# enables them in ethan's user systemd. Restarting the service picks up a new version;
# outside the dashboard windows, or in TV mode, it refuses to start and stays off.
deploy_tv_dashboard_link() {
    local run=( systemctl --user )
    if [ "$ME" != ethan ]; then
        run=( sudo -u ethan "XDG_RUNTIME_DIR=/run/user/$(id -u ethan)" systemctl --user )
    fi
    if [ ! -f "$ETHAN_HOME/.config/systemd/user/tv-dashboard-link.service" ] \
        || [ ! -x "$ETHAN_HOME/.local/bin/tv-dashboard-link" ]; then
        say "tv-dashboard-link: not deployed (skipped at the review gate?) -- not enabling"
        return
    fi
    "${run[@]}" daemon-reload || true
    if "${run[@]}" enable tv-dashboard-link.service \
        && "${run[@]}" enable --now tv-dashboard-link.timer \
        && "${run[@]}" restart tv-dashboard-link.service; then
        say "ethan-tier: tv-dashboard-link enabled"
    else
        warn "could not enable tv-dashboard-link (needs an active ethan session)"
    fi
}
deploy_tv_dashboard_link
