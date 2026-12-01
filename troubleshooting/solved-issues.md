# Solved issues

## NVIDIA / Vulkan detection

**Symptom:** Vulkan detection appeared inconsistent.
**Current state:** NVIDIA Vulkan support **works**; RTX 5070 detected correctly.
➡ Avoid re-troubleshooting Vulkan detection unless a concrete problem resurfaces.

## Chromium Wayland / Vulkan conflicts

**Symptom:** Chromium-based browsers had Wayland/Vulkan conflicts.
**Current state:** resolved.
➡ Avoid browser-specific Vulkan troubleshooting unless it recurs
([../applications/browsers.md](../applications/browsers.md)).

## Boot stuck on console after connecting a 4K TV (SDDM / Xorg greeter)

**Date:** 2026-12-01
**Symptom:** after a Windows update reboot, Debian stopped at the console
(last line `[ OK ] Started ssh.service`); no login screen. Repeated on every
boot. The desktop was reachable only via Ctrl+Alt+F2.
**Red herrings ruled out:** the Windows update (it installed only audio /
SteelSeries drivers, no GPU driver or firmware), Debian packages (none changed
since 2026-11-20), and a driver-load race (fails identically every boot).
**Cause:** a new 55" 4K TV on HDMI-2 (`Beyond TV`, 3840x2160) next to the two
1080p monitors. SDDM's greeter starts Xorg, which under the `nomodeset` kernel
flag falls back to the generic `modesetting` driver; building the 3-display
spanning desktop failed:

```
(II) modeset(0): Using spanning desktop for initial modes
(EE) modeset(0): Failed to create pixmap
(EE) failed to create screen resources
```

SDDM gave up after two attempts. The Plasma session itself is Wayland, which is
why hot-plugging the TV into a running session worked.
**Fix:** run the greeter on Wayland too:
[`system/etc-sddm.conf.d/10-wayland.conf`](../system/etc-sddm.conf.d/10-wayland.conf)
(`DisplayServer=wayland`, `kwin_wayland` compositor), deployed by the root-tier
installer. Roll back: remove `/etc/sddm.conf.d/10-wayland.conf` and
`systemctl restart sddm`.
**Diagnosing next time:** `systemctl status display-manager` (sddm running with
no X/greeter child = greeter failed), then `grep '(EE)' /var/log/Xorg.0.log`.
**Open follow-up:** `nomodeset` in `/etc/default/grub` (`GRUB_CMDLINE_LINUX`)
is likely a leftover from the initial install and is why Xorg ran on the
generic driver; removing it needs its own test reboot.
