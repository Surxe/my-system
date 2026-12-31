# dev/skills — Claude Code skills for the `dev` user

Version-controlled agent skills (the same `SKILL.md` format Claude Code and the
DeepSeek Harness both read). `users/install.sh` deploys this directory to
`~dev/.agents/skills/` (dev-tier: copied, no review gate — these are dev's own
files), then symlinks `~dev/.claude/skills` to it; the DeepSeek Harness reads
`~dev/.agents/skills` natively. Each skill becomes available in every `dev`
session as `/<skill-name>`.

```
skills/
  <skill-name>/
    SKILL.md        # frontmatter (name, description) + instructions
    *.sh            # optional helper scripts the skill calls
```

## Skills

- **add-shortcut** — create a KDE desktop/menu shortcut (`.desktop` launcher) for
  a given command. Generates the launcher into
  [`../../ethan/desktop-entries/`](../../ethan/desktop-entries/) via
  `add-shortcut/make-shortcut.sh`; `install.sh` deploys it to ethan's menu +
  desktop.
- **add-to-taskbar** — add an app to one of Ethan's custom "Launcher Group"
  taskbars (`hdmi1`/`hdmi2` on the left monitor, `dp2` on the right; `dp1` is the
  stock default and unmanaged). Resolves the app to a launcher URL and inserts it
  into [`../../ethan/kde-taskbar-groups.conf`](../../ethan/kde-taskbar-groups.conf)
  via `add-to-taskbar/add-to-taskbar.sh`; `install.sh` asserts it onto the live
  widgets. See `operating-system/taskbar-shortcut-groups.md`.
- **add-playlist** — add a Spotify playlist to spotifixed. Checks the cache
  as dev, hands Ethan the one `spotifixed-sync <url>` command (the Apify
  token is his), then reports status and offers `align`. Instructions-only. See
  [`../../../applications/spotifixed.md`](../../../applications/spotifixed.md).
- **brainstorm** — divergent precursor to `/plan`. Given a feature idea, surfaces
  adjacent ideas, pros/cons, and open questions in one sharp pass, ending with a
  nudge to go deeper. Instructions-only (no helper script).
- **tv-patch** — keep the TV's ad-removal patch in place over ADB. Compares the
  TV with the declared `tv-patch/tv-patch.conf`, re-applies anything that was
  re-enabled and flags new packages, via `tv-patch/tv-patch`. Run about monthly.
- **valheim-mod** — add, update, or remove a BepInEx mod for Valheim. Shares the
  game/BepInEx paths and the dev->ethan boundary (stage in
  `/srv/dev/scratch/valheim-mods/`, hand ethan a `!bash` command), plus the
  Thunderstore resolve/download/verify flow. Instructions-only.
- **reverse-engineer-anything** — REA's own agent skill (static/runtime reverse
  engineering via Ghidra etc.), **vendored verbatim** from
  [morluto/rea](https://github.com/morluto/rea) at `rea-agents-6.9.0` (MIT,
  `LICENSE` alongside). Do not edit in place: refresh with
  [`../../../scripts/sync-rea-skill.sh`](../../../scripts/sync-rea-skill.sh)
  `<tag>` from the built clone at `/srv/dev/repos/rea`. Vendored rather than
  installed by `rea setup --skill`, which would write into the live
  `~/.claude/skills`. The skill leans on REA's MCP server; we use the `rea` CLI
  instead (see its `references/connection-and-recovery.md`, "Continue through
  an installed CLI").

## Adding a skill

1. Create `skills/<name>/SKILL.md` (with `name:` / `description:` frontmatter).
2. Add any helper scripts alongside it; keep them `chmod +x`.
3. Run `users/install.sh` (as ethan) to deploy, or copy `skills/<name>/` into
   `~dev/.agents/skills/` for a quick local test.

Deploy is **additive** — removing a skill here does not delete it from
`~dev/.agents/skills/`; remove it there by hand if needed.
