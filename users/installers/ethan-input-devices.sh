#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "$(readlink -f "$0")")" && pwd)/common.sh"

# --- ethan-tier: assert declared per-device input settings into kcminputrc (privileged) ---
# Reads users/ethan/kde-input-devices.conf and writes each setting to
# ~ethan/.config/kcminputrc under [Libinput][<vendor dec>][<product dec>][<name>]
# -- the group KWin applies when that device connects. Merge-safe (only the
# declared keys) and idempotent. Boolean settings are also applied live to a
# connected device over KWin's InputDevice D-Bus API (property = key with a
# lowercase first letter, e.g. NaturalScroll -> naturalScroll); anything else
# takes effect on the device's next reconnect.
deploy_ethan_input_devices() {
    local conf="$REPO_ROOT/users/ethan/kde-input-devices.conf"
    [ -f "$conf" ] || return
    review_gate "users/ethan/kde-input-devices.conf" || { say "   skipped kde-input-devices"; return; }

    local uid; uid="$(id -u ethan)"
    local run=( )
    if [ "$ME" != ethan ]; then
        run=( sudo -u ethan XDG_RUNTIME_DIR="/run/user/$uid" \
              DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" )
    fi

    local ids key value name vendor product sys dev prop
    while read -r ids key value name; do
        [ -n "$ids" ] || continue
        case "$ids" in \#*) continue ;; esac
        [ -n "$key" ] && [ -n "$value" ] && [ -n "$name" ] && [[ "$ids" == *:* ]] \
            || { warn "ethan-tier: kde-input-devices: bad line '$ids $key $value $name'"; continue; }
        vendor=$((16#${ids%%:*})); product=$((16#${ids##*:}))

        "${run[@]}" kwriteconfig6 --file kcminputrc --group Libinput --group "$vendor" \
            --group "$product" --group "$name" --key "$key" "$value"
        say "ethan-tier: kcminputrc [$name] $key=$value"

        case "$value" in true|false) ;; *) continue ;; esac
        prop="${key,}"
        for sys in $("${run[@]}" busctl --user --json=short get-property org.kde.KWin \
                       /org/kde/KWin/InputDevice org.kde.KWin.InputDeviceManager \
                       devicesSysNames 2>/dev/null | jq -r '.data[]' 2>/dev/null); do
            dev="$("${run[@]}" busctl --user --json=short get-property org.kde.KWin \
                     "/org/kde/KWin/InputDevice/$sys" org.kde.KWin.InputDevice name \
                     2>/dev/null | jq -r .data 2>/dev/null)" || continue
            [ "$dev" = "$name" ] || continue
            if "${run[@]}" busctl --user set-property org.kde.KWin \
                 "/org/kde/KWin/InputDevice/$sys" org.kde.KWin.InputDevice "$prop" b "$value"; then
                say "   applied live to $sys"
            else
                warn "ethan-tier: kde-input-devices: live $prop on $sys failed (applies on reconnect)"
            fi
        done
    done < "$conf"
}
deploy_ethan_input_devices
