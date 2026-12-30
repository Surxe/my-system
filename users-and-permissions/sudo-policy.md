# Sudo policy

The `dev` account is for automation, not interactive use ([users.md](users.md)).
Two narrow, deliberate bridges cross the dev/ethan boundary; both are NOPASSWD and
both are meant to be captured here and deployed by
[`users/install.sh`](../users/install.sh). A third, separate NOPASSWD grant lets
`ethan` toggle the on-demand Docker daemon (see
[ethan -> root](#ethan---root-the-docker-daemon-bridge) below).

## dev -> ethan (account actions only)

One fixed, arg-validated program:

```
dev ALL=(ethan) NOPASSWD: /usr/local/sbin/devscaffold
```

Drop-in: [`system/etc-sudoers.d/devscaffold`](../system/etc-sudoers.d/devscaffold).
`sudo`'s `env_reset` strips dev-supplied env; the wrapper re-asserts `HOME`/`PATH`.
Design and rationale: [development/git-workflow.md](../development/git-workflow.md#authentication).

## ethan -> dev (the devsh bridge)

Ethan may run commands as `dev` without a password. This is what `devsh`
([`users/ethan/.bashrc.d/10-devsh.sh`](../users/ethan/.bashrc.d/10-devsh.sh)) and
every ethan-owned launcher in `~/.local/bin` (e.g. `clip-post`, `wrf-orchestrator`,
`clip-db-pipeline`, `merge-clip-audio`, `spotifixed-sync`) rely on to hop work to `dev`.

The grant is `bash` as `dev`, which is what makes it a full shell bridge:

```
ethan ALL=(dev) NOPASSWD: /bin/bash
```

Drop-in: [`system/etc-sudoers.d/devsh`](../system/etc-sudoers.d/devsh) (it also
carries the [devperms](#ethan---root-devperms) grant). Because every hop is `bash`,
launchers must invoke `sudo -u dev bash ...`; a bare `sudo -u dev <cmd>` is not
covered by this rule.

### env whitelist for the bridge

`env_reset` strips the caller's environment across the hop, so a launcher that must
carry a secret into the dev run needs that variable explicitly whitelisted;
otherwise `sudo` rejects it ("you are not allowed to set the following environment
variables"). The whitelist is additive and lives in
[`system/etc-sudoers.d/devbridge-env`](../system/etc-sudoers.d/devbridge-env):

| Variable | Carried for | Secret source |
|----------|-------------|---------------|
| `STEAM_USERNAME`, `STEAM_PASSWORD` | `wrf-orchestrator` (Exporter Steam login) | `~ethan/.config/wrf-orchestrator/secrets.env` |
| `GH_DATA_REPO_PAT` | `wrf-orchestrator` (Parser data-repo push) | `~ethan/.config/wrf-orchestrator/secrets.env` |
| `CLIP_DISCORD_WEBHOOK` | `clip-post` (Discord webhook upload) | `~ethan/.config/clip-db/secrets.env` |
| `APIFY_TOKEN` | `spotifixed-sync` (Apify tracklist fetch) | `~ethan/.config/spotifixed/secrets.env` |

To let a new dev-run tool carry a secret: add the variable here, redeploy with
`install.sh`, and follow the secret model in
[`users/dev/memory/srv-dev/secrets-for-dev-run-tools.md`](../users/dev/memory/srv-dev/secrets-for-dev-run-tools.md).
If a live drop-in still lists any of these inline, fold it into `devbridge-env` so
the whitelist has a single source.

## ethan -> root (the docker-daemon bridge)

The Docker daemon is disabled at boot and runs only while Jellyfin is up (see
[services/docker.md](../services/docker.md)). Two paired desktop launchers drive that
lifecycle and both need root: the "Jellyfin Server" launcher must *start* the daemon,
and the "Stop Jellyfin" launcher must *stop* the daemon, socket, and containerd. So
`ethan` gets NOPASSWD on exactly those two fixed invocations, nothing else:

```
ethan ALL=(root) NOPASSWD: /usr/bin/systemctl start docker.service
ethan ALL=(root) NOPASSWD: /usr/bin/systemctl stop docker.service docker.socket containerd.service
```

Drop-in: [`system/etc-sudoers.d/docker-daemon`](../system/etc-sudoers.d/docker-daemon).
The full argument vector is matched (`stop docker.service docker.socket
containerd.service`), so this grant cannot start/stop/restart any other unit. Unlike
the two dev/ethan bridges above, this one does not cross the automation boundary — it
is `ethan` acting on the host, kept here so every NOPASSWD grant on the box has one
home.

## ethan -> root (devperms)

`devperms` ([`users/ethan/.bashrc.d/20-devperms.sh`](../users/ethan/.bashrc.d/20-devperms.sh))
re-applies the shared `ethan:developers` + setgid permissions to a repo or project. The root-side
program refuses any path outside `/srv/dev/repos` and `/srv/dev/projects`:

```
ethan ALL=(root) NOPASSWD: /usr/local/sbin/devperms
```

Source: [`system/usr-local-sbin/devperms`](../system/usr-local-sbin/devperms); grant in
the [`devsh`](../system/etc-sudoers.d/devsh) drop-in alongside the dev bridge.
