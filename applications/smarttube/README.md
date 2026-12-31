# SmartTube (self-built)

Builds [SmartTube](https://github.com/yuliskov/SmartTube), a YouTube client, for
the TV (TCL 55QM7L) from the clone at `/srv/dev/repos/SmartTube`. The app runs
on the TV; the PC only builds and installs it.

| File | Purpose |
| --- | --- |
| `Containerfile` | JDK 17, Gradle 7.5 and Android SDK 34, pinned by checksum |
| `smarttube-build` | Builds in a rootless Podman container, signs, and installs on the TV |

```bash
./smarttube-build image     # once, or after editing Containerfile
./smarttube-build key       # once; creates the signing key
./smarttube-build           # build
./smarttube-build install   # sign and install; set TV_ADDR=ip:5555 if not connected
```

- **Why a container:** the official build machine was infected in late 2025.
  Gradle runs the project's scripts, so they get the source, a Gradle cache
  volume and the internet, and nothing else of dev's. Git metadata is read-only.
- **Use the `armeabi-v7a` APK.** The TV only runs 32-bit apps.
- **Variant `stfdroid`:** the stable and beta variants add Firebase crash reporting.
- **Signing key:** `~dev/.config/smarttube/` (key and password), never in a repo.
  Backup: `my-system/personal/smarttube/` (gitignored; b2-backup's `personal`
  group). Losing it means uninstalling the app, and its settings, to install a new build.
  It is with dev, not ethan, by Ethan's choice: it can only sign this one app.
  Signing runs in a separate offline container, so the build never sees it.
- **Updating:** `git pull`, then `git submodule update --init --recursive`,
  review the changes and rebuild. If the build then fails on a missing SDK or
  Gradle version, update `Containerfile` to match upstream.
- **Removing it:** `podman volume rm smarttube-gradle` and
  `podman image rm localhost/smarttube-build`.
