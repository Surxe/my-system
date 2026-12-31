---
name: smarttube-tv-app
description: SmartTube on the TV is Ethan's own signed build -- how to change, rebuild, install and update it, and where the signing key and its backup live
metadata:
  type: reference
---

SmartTube on the TV (TCL 55QM7L) is self-built from `/srv/dev/repos/SmartTube`
(fork: `origin` = `Surxe/SmartTube`, `upstream` = `yuliskov/SmartTube`) with `my-system/applications/smarttube/smarttube-build`; its
README has the details. App id `app.smarttube.fdroid`.

**To change it:** edit the clone, then from `my-system/applications/smarttube`, as dev:

    ./smarttube-build && TV_ADDR=<ip>:5555 ./smarttube-build install

Settings on the TV are kept. The build is containerized: never run `./gradlew`
on the host. `git pull` does not bring new releases: merge `upstream/master` on a
branch, and merge that PR with a merge commit, never a squash (steps in the README,
"The fork"). Don't edit the submodules: they are not forked.

**Signing key:** `~dev/.config/smarttube/` (`release.jks` + `password`). Backup copy:
`my-system/personal/smarttube/` (gitignored, on the other physical drive; uploaded
by b2-backup's `personal` group when Ethan runs a backup). Never put either in
the SmartTube clone: the build container can read that folder. Losing the key means
uninstalling the app and losing its settings.

The key being with dev is Ethan's exception to [[secrets-for-dev-run-tools]].
TV checks and the ad patch are the `tv-patch` skill.
