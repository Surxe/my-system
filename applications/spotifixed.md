# spotifixed

Plays a cached Spotify playlist through mpv, with the current lyric line in an overlay
above fullscreen windows. The tool lives in its own repo
(`/srv/dev/repos/spotifixed`), which knows nothing about this machine's accounts;
everything about who runs what is here.

## The split

| Part | Runs as | From | Why |
|------|---------|------|-----|
| `sync`, `status`, `pin`, `align` | dev | the repo and its `.venv` | Network, yt-dlp and a dev-writable tree: the usual hop. The cache it fills is dev's. `align` also uses the GPU. |
| `serve` (the daemon, owns mpv) | ethan | a reviewed copy in `~/.local/share/spotifixed` | mpv needs Ethan's audio server, which dev cannot reach. |
| `overlay` | ethan | the same copy | It needs Ethan's Wayland display, which dev cannot reach. |
| `ctl` | ethan | the same copy | Same code as the daemon; a loopback HTTP call. |
| `start` | ethan | the same copy | The daemon with the overlay as its child, plus the page in the browser; `--tray` adds the tray icon and logs to a file. |
| `tray` | ethan | the same copy | It needs Ethan's session bus, which dev cannot reach. |

The daemon cannot be hopped to dev and merely "play through" Ethan's audio: mpv's
control socket can run programs, so mpv and whatever controls it must be one user.
Opening Ethan's audio or display socket to dev was rejected; it would hand dev the
microphone, the clipboard and the ability to draw over the session.

The ethan side has no virtualenv and nothing pip-installed. Those commands use only the
Python standard library (plus the system GTK bindings for the overlay) and are run by
`/usr/bin/python3 -s`.

## Commands

```bash
spotifixed-sync <playlist-url>     # fetch into the cache (as dev); resumable
spotifixed-sync status [playlist]  # what is cached
spotifixed-sync pin <track> <url>  # choose a track's audio by hand
spotifixed-sync align [playlist]   # time each word against the audio (as dev, on the GPU); resumable
spotifixed start --tray            # everything, in the background with a tray icon (the launcher)
spotifixed start                   # the same in the foreground, for debugging
spotifixed serve                   # the daemon alone; then open http://127.0.0.1:8765/
spotifixed overlay [--demo]        # the lyric line; --demo for positioning
spotifixed ctl toggle              # play, pause, next, prev, stop, seek, volume
```

## Starting and stopping it

The **Spotifixed** launcher (menu and desktop) runs `spotifixed start --tray`, with no
terminal. It starts the daemon, the overlay and the shortcuts, opens the page, and puts
spotifixed's icon in the system tray. Left click opens the page, middle click plays or
pauses, and scrolling over it changes spotifixed's volume. Its menu has Open player,
Play/Pause, Next song, Volume up/down, the overlay switch, Open log folder and **Quit
Spotifixed**, which stops the daemon, mpv and the overlay together after the daemon has
saved its place. Clicking the launcher while it is already running only opens the page.

Each run's output goes to its own file in `~ethan/.local/state/spotifixed/logs/` (the
newest ten are kept); Open log folder opens it. If it cannot start, or the tray icon
stops by itself (which stops spotifixed too, since nothing would be left to quit it
with), a desktop notification says so and points at that folder.

The launcher's icon is the package's own `server/static/icon.svg`, read from the
deployed copy; the page and the tray icon use the same file. The tray icon is a
StatusNotifierItem over D-Bus using only the system GObject bindings, so the
no-virtualenv rule on the ethan side holds. Started from the launcher, the process runs
in a systemd scope named for `spotifixed.desktop`, which is what the global shortcuts
portal files its keys under. `spotifixed start` without `--tray` still runs in the
foreground in a terminal, for debugging.

## Where the pieces are

| Piece | Source | Deployed to | By |
|-------|--------|-------------|----|
| Launchers | `users/ethan/localbin/spotifixed{,-sync}` | `~ethan/.local/bin/` | `ethan-bin` |
| Menu and desktop entry | `users/ethan/desktop-entries/spotifixed.desktop` | `~ethan/.local/share/applications/`, `~ethan/Desktop/` | `desktop-entries` |
| Settings | `users/ethan/.config/spotifixed/settings.conf` | `~ethan/.config/spotifixed/` | `ethan-config` |
| The package | `spotifixed` repo, `spotifixed/` as of its checked-out commit | `~ethan/.local/share/spotifixed/spotifixed/` | `installers/spotifixed.sh` |
| Token whitelist | `system/etc-sudoers.d/devbridge-env` (`APIFY_TOKEN`) | `/etc/sudoers.d/` | `root-tier` |
| Shared data | `spotifixed` repo, `cache/` and `state/` | in place (group `developers`, setgid, group-writable) | `installers/spotifixed.sh` |

The package copy is deployed from one commit, never the working tree
(`review_gate_commit_in` and `deploy_tree_from_commit` in `installers/common.sh`). The
checked-out commit is pinned first; if its `spotifixed/` differs from the repo's approved
default branch, the deploy shows the `--stat` and asks once, then extracts exactly that
commit. Uncommitted changes under `spotifixed/`, edited or new, are reported and not
deployed: a working-tree copy once shipped edited files without the new modules they
imported. Until a branch is merged to the default branch, every deploy of it will ask.

Settings are repo-authoritative: edit `settings.conf` here and redeploy. To try a value
first, pass it as a flag (`spotifixed overlay --overlay-margin-y 200 --demo`).

## The secret

Only fetching a playlist that is not cached yet needs one: an Apify API token, in
`~ethan/.config/spotifixed/secrets.env` (mode 600, hand-maintained, one line:
`APIFY_TOKEN=...`). `spotifixed-sync` loads it for `sync` alone and carries it
across the hop with `--preserve-env`, as `clip-post` does with its webhook. See
[sudo-policy.md](../users-and-permissions/sudo-policy.md#env-whitelist-for-the-bridge).

## Sharing the cache between the two accounts

The tool forces no file permissions. dev fills `cache/`; the daemon reads it and writes
only per-track lyric offsets into `state/`. Both directories are group `developers`,
setgid and group-writable (asserted on every deploy), and both launchers run with
`umask 002`, so either account can replace the other's files.
