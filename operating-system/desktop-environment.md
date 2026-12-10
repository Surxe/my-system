# Desktop environment

**KDE Plasma**

Runs on Wayland ([wayland.md](wayland.md)) on NVIDIA hardware
([../hardware/gpu.md](../hardware/gpu.md)).

Prefer solutions compatible with the **KDE Plasma + Wayland + NVIDIA** stack.

## Panel / taskbar

- [Taskbar shortcut groups](taskbar-shortcut-groups.md) — per-monitor "Launcher
  Group" widgets (a custom local plasmoid) whose shortcuts hide while their app
  has a visible window; declared in `users/ethan/kde-taskbar-groups.conf`.

## Per-device input settings

Settings for one input device (not every mouse or touchpad) are declared in
`users/ethan/kde-input-devices.conf`. The `ethan-input-devices` installer writes
them to `~/.config/kcminputrc` under `[Libinput][<vendor>][<product>][<name>]`.
KWin applies that group whenever the device connects, so a Bluetooth sleep/wake
keeps it. Boolean settings are also applied live if the device is connected
during the deploy.

- **TV keyboard** (`Bluetooth 5.1 Keyboard Mouse`, 045e:005f, the keyboard's
  built-in touchpad): `NaturalScroll true`. Its scroll direction was inverted.
