# SmartTube (self-built)

Builds [SmartTube](https://github.com/yuliskov/SmartTube), a YouTube client, for
the TV (TCL 55QM7L) from the clone at `/srv/dev/repos/SmartTube`. The app runs
on the TV; the PC only builds and installs it.

| File | Purpose |
| --- | --- |
| `Containerfile` | JDK 17, Gradle 7.5 and Android SDK 34, pinned by checksum |
| `smarttube-build` | Builds in a rootless Podman container, signs, and installs on the TV |
| `smarttube-sync` | Merges new upstream commits into the fork on a branch |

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
- **Updating:** see below. If the build then fails on a missing SDK or Gradle
  version, update `Containerfile` to match upstream.
- **Removing it:** `podman volume rm smarttube-gradle` and
  `podman image rm localhost/smarttube-build`.

## The fork

The clone is Ethan's fork: `origin` is `Surxe/SmartTube`, `upstream` is
`yuliskov/SmartTube`. `git pull` only gets our own changes. To get new releases:

```bash
./smarttube-sync        # prepares a branch with the new upstream commits
```

Review, build, try it on the TV, then open a PR and squash it like any other.

- **Always sync with the script.** A squash drops the link to upstream, so the
  script remembers the last synced commit in the tag `upstream-synced`. The next
  run moves the tag once the PR is merged. Keep the branch name it chooses.
- **Don't use GitHub's "Sync fork" button,** and ignore "commits behind": it does
  not see squashed syncs.
- **PRs go to the fork.** `gh repo set-default --view` must say `Surxe/SmartTube`,
  otherwise `gh pr create` can target the original public project.
- **Submodules are not forked.** They still point at yuliskov's repos, so a change
  inside `MediaServiceCore` or `SharedModules` needs a fork of that repo too. Our
  code stays in the main repo for that reason.
- **The fork is public.** Never commit the signing key or the TV's address.
