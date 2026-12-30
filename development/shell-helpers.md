# Shell helpers (ethan's bash functions)

ethan's `~/.bashrc` defines a set of dev-helper **functions** (not plain aliases)
for the shared `ethan` ↔ `dev` repo workflow. They automate the recurring chore
of: create/clone a repo, apply the shared-file permission model, mark it
git-`safe.directory` for **both** identities, then drop into a `dev` shell.

**Canonical source in this repo:** ethan's modules live under
[`users/ethan/.bashrc.d/`](../users/ethan/.bashrc.d/) and the host scripts under
[`system/usr-local-sbin/`](../system/usr-local-sbin/); deploy with
[`users/install.sh`](../users/install.sh). `devrepo` itself is a **bin**, not a
function: [`users/ethan/localbin/devrepo`](../users/ethan/localbin/devrepo), deployed
to `~ethan/.local/bin`. It sources the deployed `10/20/30-*.sh` modules for
`devsh` / `devperms` / `devsafe_*`. Run `devrepo --help` for usage.

See the permission model in
[../users-and-permissions/filesystem-permissions.md](../users-and-permissions/filesystem-permissions.md)
and the two-identity git split in [git-workflow.md](git-workflow.md).

## The functions (and the `devrepo` bin)

| Command | Purpose |
| --- | --- |
| `devsh` | Open a shell as the `dev` user, cd'd to `$PWD` (fallback `/srv/dev`). |
| `devperms [dir]` | Fix shared perms on a repo or a `/srv/dev/projects` project via `sudo /usr/local/sbin/devperms` (defaults to `$PWD`). |
| `devsafe_ethan [dir]` | Idempotently add `dir` to git `safe.directory` for **ethan** (`~/.gitconfig`). |
| `devsafe_dev [dir]` | Same, but for **dev** — runs git as `sudo -u dev -H` so it writes `/home/dev/.gitconfig`. |
| `devrepo new <repo> [--private\|--public]` | Create the GitHub remote via `devscaffold` (as ethan, **default public**), then local `git init -b main` + `remote add origin` + empty initial commit + `push -u origin main` (seeds & connects `main` on both sides), perms + both safe-dirs + `devrepo accept` + `devsh`. |
| `devrepo clone <profile>/<repo>` | `git clone https://github.com/<profile>/<repo>.git` (HTTPS) into `/srv/dev/repos/<repo>`, then perms + both safe-dirs + `devsh` (plus `devrepo accept` only when `<profile>` is `Surxe`). Repo must already exist on GitHub. |
| `devrepo fork <profile>/<repo> [<newname>]` | Like `new`, but seeded from an existing repo: `devscaffold --fork` (as ethan) forks it into `Surxe` (all branches), applies the shared merge policy, adds `Surxe-dev`, and applies the ruleset to the default branch. Then `git clone` the `Surxe` fork into `/srv/dev/repos/<newname or repo>`, add `upstream` -> the source repo, and run the same tail as `new` (perms + both safe-dirs + `devrepo accept` + `devsh`). |
| `devrepo accept [<repo>]` | As **dev**: accept any pending `Surxe-dev` repository-collaborator invitations, using the dev PAT from dev's credential store. With `<repo>`, waits up to 20s for that invite. Idempotent. Formerly the `devaccept` function. |
| `devrepo -h` / `--help` | Print usage (also `devrepo help`, `devrepo <mode> --help`). |

`devrepo` (all modes) refuses to clobber an existing destination and validates its
argument shape (`clone` needs a `profile/repo` slug; `new` rejects a slug with `/`; `fork` needs a slug and rejects a `<newname>` with `/`).
The modes share one tail: perms + both safe-dirs + `devrepo accept` + `cd` + `devsh`.
The accept step runs only when the repo is owned by `Surxe` (the account whose repos
invite `Surxe-dev`) — `new` always is, and `clone` gates on the `<profile>` slug —
so cloning a third-party repo skips the invite poll entirely.

### Auto-accepting the `Surxe-dev` invitation (`devrepo accept`)

`devscaffold` adds `Surxe-dev` as a collaborator, which on personal repos creates a
**pending invitation** the invited account must accept before its PAT can push.
Acceptance can only be done *by the invitee*, so it can't live in `devscaffold`
(which runs as ethan) — it runs as **dev**. `devrepo accept` reads the dev PAT from dev's
`credential.helper store`, lists `GET /user/repository_invitations`, and `PATCH`es
each to accept. It's idempotent (no invites → no-op) and runs in the shared tail so
both `new` and `clone` leave the dev identity immediately able to push.

`devrepo clone` uses **HTTPS**, matching the classic-PAT `credential.helper store`
auth policy in [git-workflow.md](git-workflow.md) (superseding the earlier
`git@github.com` SSH URL). The clone runs as `dev` with the dev PAT — no ethan
creds involved.

### `devrepo new` → `devscaffold` (creating the GitHub remote)

`devrepo new` doesn't just `git init` a bare local repo — it creates the matching
remote under `Surxe`, grants `Surxe-dev` push access, and applies the `main`
ruleset. Those account-side actions need **ethan's** PAT, so it calls the
root-owned wrapper `/usr/local/sbin/devscaffold` via a narrow `sudo -u ethan` rule:

```bash
url="$(sudo -u ethan -H /usr/local/sbin/devscaffold "$reponame" "${2:-}")" || exit 1
git init -b main "$dest"
git -C "$dest" remote add origin "$url"
git -C "$dest" commit --allow-empty -m "Initial commit"
GIT_TERMINAL_PROMPT=0 git -C "$dest" push -u origin main
```

The empty initial commit gives the freshly-created (branchless) remote a `main`
to receive; `push -u` makes local `main` track `origin/main`, and — since the
push is the repo's first — sets `main` as GitHub's default branch. ethan owns the
repo, so the admin bypass on the `main` ruleset lets this first direct push land.

The wrapper touches nothing under `/srv/dev`; everything local stays on the dev
identity. Full script, sudoers rule, and rationale (including why an ambient
`dev`-readable credential helper is the wrong model) live in
[git-workflow.md → Programmatic repo scaffolding](git-workflow.md#programmatic-repo-scaffolding-devscaffold).

## Layout: `~/.bashrc.d/`

The functions are factored out of `.bashrc` into topical files sourced by a small
loader. This keeps `.bashrc` to shell boilerplate and makes each helper easy to
find and edit.

Loader in `~/.bashrc`:

```bash
# --- source modular shell config ---
if [ -d ~/.bashrc.d ]; then
    for f in ~/.bashrc.d/*.sh; do
        [ -r "$f" ] && . "$f"
    done
    unset f
fi
```

Files in `~/.bashrc.d/`:

| File | Contains |
| --- | --- |
| `10-devsh.sh` | `devsh` |
| `20-devperms.sh` | `devperms` |
| `30-devsafe.sh` | `devsafe_ethan`, `devsafe_dev` |

**Numeric prefixes are cosmetic.** Sourcing only *defines* functions; bash
resolves the names a function calls (e.g. `devsafe_dev` → `devsafe_paths`) at **call**
time, by which point every file has been sourced. Order would only matter if a
file *executed* code at source time that depended on another file — none of these
do. Prefixes are kept purely as human-facing ordering and as cheap insurance if
such a file is ever added.

## Notes

- These live in `.bashrc.d/` rather than `~/.bash_aliases` because they are
  functions; `~/.bash_aliases` is still fine for plain `alias x=…` lines.
- Applied by ethan directly — the `dev` user cannot write ethan's home.

### Retired: `40-devrepo.sh`

`devrepo` and `devaccept` used to be functions in `~/.bashrc.d/40-devrepo.sh`.
`install.sh` copies but never deletes, and a shell function shadows a same-named
command on `PATH`, so a stale deployed copy hides the bin. Remove it once, as ethan:

```bash
rm ~/.bashrc.d/40-devrepo.sh && unset -f devrepo devaccept
```

[`scripts/find-orphaned-deploys.sh`](../scripts/find-orphaned-deploys.sh) lists
deployed files like this whose repo source is gone.
