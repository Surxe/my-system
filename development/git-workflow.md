# Git workflow

- Repositories live under `/srv/dev/repos`.
- Use branches; use pull requests where appropriate.
- The default branch for repos is `main`.
- Claude may help create code and commits, but **avoid automatic destructive
  actions**. Commit / push only when asked.

## Two git identities, one purpose split

Both identities push to the **same GitHub-owned repos** (`Surxe`), but with
different GitHub *accounts* and *tokens* so their capabilities differ. Capability
differences are enforced by GitHub (account + branch rulesets), **not** by token
scopes — a classic PAT's scopes cannot express "no force-push" or "no merge".

| Identity | GitHub account | Token | Can | Cannot |
| --- | --- | --- | --- | --- |
| `ethan` (primary) | `Surxe` | classic PAT, wide scopes; stored in ethan's own home | everything, incl. approve + merge PRs, direct pushes | — |
| `dev` (automation) | `Surxe-dev` (separate account, `Write` collaborator) | classic PAT, `repo` scope only; `~/.git-credentials` (chmod 600) | create branches, push feature branches, open/edit PRs | force-push `main`, delete `main`, **approve or merge PRs** |

- **Why a second account, not just a second token:** GitHub evaluates branch
  protection against the *account (actor)*, not the token. Two tokens of the same
  account are indistinguishable, so "dev can't merge but ethan can" is only
  possible with a distinct account.

### Commit attribution vs. push actor (dev authors as `Surxe`)

GitHub credits a **commit** to an account by its **author email**, which is
independent of the account whose PAT pushed it. So dev's git author identity is set
to **Surxe's GitHub noreply** (`user.name = Surxe-dev`,
`user.email = 119145352+Surxe@users.noreply.github.com`) while the **push** still
uses the Surxe-dev PAT. The display name stays `Surxe-dev`, so the log remains
honest that automation authored the commit. How the credit actually lands depends
on how the commit reaches the default branch:

- **Direct pushes** (no PR): the local author email is preserved, so the commit
  credits Ethan's `Surxe` account as the **primary author**.
- **Squash-merged PRs** (the shared merge policy is squash-only): GitHub does **not**
  keep the local author email — it forces the squash commit's author to the
  **PR-submitter account** (`Surxe-dev`, using its primary email). But GitHub's
  [squash co-author attribution](https://github.blog/changelog/2019-12-19-improved-attribution-when-squashing-commits/)
  preserves the head commit's author as a `Co-authored-by:` trailer, which carries
  Surxe's noreply — and GitHub counts co-authored commits toward **both** accounts'
  contribution graphs. So on a squash-merged PR, `Surxe` gets **co-author** credit
  (not primary; the "authored by" line stays `Surxe-dev`). Getting *primary* credit
  on PRs would require switching the merge policy to "create a merge commit" (whose
  author is whoever clicks merge), a separate tradeoff not taken here.

Attribution and the actor-based merge gate are **independent**: changing the author
email does not grant dev any of `Surxe`'s access and does not weaken the gate — dev
still pushes as the Write-only `Surxe-dev` collaborator. The identity's source of
truth is [`users/installers/dev-gitconfig.sh`](../users/installers/dev-gitconfig.sh),
deployed by `install.sh`. (Committing the noreply value is allowed because `+noreply`
addresses are public-by-design; real addresses stay out of the tree.)
- **Merge gate:** two rulesets on the protected branch.
  - `require-review` requires 1 approval. The **Repository admin role is exempt**, so
    `Surxe` (the owner) merges, or enables auto-merge, with no review. `Surxe-dev` is
    only a **Write** collaborator and cannot approve its own PRs, so it cannot merge
    them.
  - `protect-core` requires a PR and any status checks the repo has. **Nobody
    bypasses it**, so `Surxe` cannot skip CI or push directly either.
  - Enabling auto-merge accepts whatever is on the PR when it merges, including
    commits `Surxe-dev` pushes afterwards. Enable it when dev has finished pushing.

### Merge gate on a free plan (current reality)

This account is on the **free** plan, where **rulesets / branch protection only
apply to public repos** — private repos return HTTP 403 ("Upgrade to GitHub Pro or
make this repository public"). Consequences:

- **Public repos:** the ruleset applies, the merge gate above holds in full.
- **Private repos:** **no server-side gate exists.** `Surxe-dev`'s `Write`
  collaborator access is unconstrained — it can push directly to `main`, merge
  its own PRs, force-push, and delete branches. The two-identity split degrades to
  *convention* here, not enforcement.

Chosen posture (2026-08-08): **best-effort ruleset, default public.** `devrepo new`
(and `devscaffold`) create **public** repos by default, so the merge gate applies;
pass `--private` to opt into a private repo, which on the free plan has no enforced
gate. On 403 `devscaffold` warns and continues so the repo + collaborator still get
created (no orphan repos). Revisit via GitHub Pro or the fork model if enforced
gating on private repos becomes necessary.

## Rulesets (per repo)

Settings → Rules → Rulesets, on the default branch. `devscaffold` (below) applies
both via `gh api` on a **best-effort** basis — see "Merge gate on a free plan" above
for why they no-op on private repos. Definitions:
[`system/usr-local-share/devscaffold/`](../system/usr-local-share/devscaffold/).

| Ruleset | Rules | Bypass list |
| --- | --- | --- |
| `require-review` | 1 approval | Repository admin role (`actor_id 5`), `exempt` |
| `protect-core` | PR required (0 approvals), no force-push, no deletion, plus the repo's own status checks | empty |

- **Two rulesets** because an exemption covers a whole ruleset: in one, `Surxe` would
  skip CI along with the review.
- **`exempt`, not `always`:** GitHub does not evaluate an exempt actor against the
  ruleset, so auto-merge works. Auto-merge never uses an `always` bypass.

Apply them to existing repos with
[`scripts/protect-repo.sh <repo>...`](../scripts/protect-repo.sh) as ethan
(`--dry-run` shows the payloads). It keeps a repo's extra `protect-core` rules, such as
required status checks. It skips the repos whose pipelines push to the default branch as
`Surxe` (`DIRECT_PUSH` in the script): `WRFrontiersDB-Data` and
`WRFrontiers-Discount-Visualizer` keep the single older ruleset with the admin bypass.

## Authentication

- HTTPS + classic PAT via `credential.helper store` (`~/.git-credentials`,
  `chmod 600`). One classic PAT per identity authenticates that identity to every
  repo it collaborates on. This supersedes the earlier "SSH preferred" note.
- **Never** embed a PAT in a remote URL — remotes are plain
  `https://github.com/Surxe/<repo>.git`. Secrets policy in
  [../private/secrets-policy.md](../private/secrets-policy.md).

## Programmatic repo scaffolding (`devscaffold`)

> **Canonical source is in this repo:** the wrapper is
> [`system/usr-local-sbin/devscaffold`](../system/usr-local-sbin/devscaffold) and
> the sudoers rule is
> [`system/etc-sudoers.d/devscaffold`](../system/etc-sudoers.d/devscaffold).
> Deploy both with [`users/install.sh`](../users/install.sh) (run as ethan). This
> section explains the design; edit the files, not this prose.


`devrepo new`/`devrepo clone` ([shell-helpers.md](shell-helpers.md)) can be driven from
`dev`-context automation (scripts, Claude). The catch: creating a repo under
`Surxe`, adding `Surxe-dev` as a collaborator, and applying the ruleset all
require **ethan's** PAT — but `Surxe-dev`'s constrained token deliberately can't
do them. We must let a `dev`-context caller trigger *only* those account-side
actions with ethan's creds, **without** making ethan's PAT ambiently available to
everything running as `dev`.

**Anti-pattern (rejected):** giving `dev` a `credential.helper` (or env-gated
helper, or a copy of the token in a dev-readable file) that can emit ethan's PAT.
Any such path means *every* `dev` process effectively **is** ethan, collapsing the
two-identity split above.

**Design:** a single root-owned wrapper, invokable by `dev` as `ethan` through one
narrow `sudo` rule. It performs only GitHub-*account* actions and writes **nothing**
under `/srv/dev`; once the remote exists and `Surxe-dev` is a collaborator,
all local git (clone/init/commit/push) runs as the ordinary `dev` identity with the
dev PAT. Ethan's PAT therefore never touches the filesystem tree and there is no
ambient auth to leak.

Adding `Surxe-dev` as a collaborator on a personal repo creates a **pending
invitation** it must accept before its PAT can push. That acceptance can only be
performed by the invitee, so it happens on the dev side via `devrepo accept`
([shell-helpers.md](shell-helpers.md)) — not in `devscaffold`.

| Property | How it's met |
| --- | --- |
| ethan's creds usable programmatically | `sudo -u ethan devscaffold`, callable from dev-context |
| **not** ambient across `/srv/dev` | ethan-context process writes nothing under the tree |
| minimal privilege | one fixed program, strict arg validation, account-side actions only |
| auditable | every use is a sudo log line |

### The wrapper — [`system/usr-local-sbin/devscaffold`](../system/usr-local-sbin/devscaffold)

Deployed to `/usr/local/sbin/devscaffold` (`root:root 0755`) by `install.sh`. As
ethan it, in order: (1) creates the remote, with GitHub's initial README commit, via REST `POST /user/repos`
(**not** `gh repo create`, whose GraphQL `createRepository` needs full `repo` even
for public repos), seeding it with the shared merge policy (squash-only +
auto-delete merged branches) from
[`system/usr-local-share/devscaffold/merge-policy.json`](../system/usr-local-share/devscaffold/merge-policy.json);
(2) grants `Surxe-dev` push access; (3) **best-effort** applies the two rulesets —
on a free plan this 403s for private repos, so it warns and continues rather than
abort (no orphan repos; see "Merge gate on a free plan"). It prints only the plain
remote URL. Read the file for the exact code.

`devscaffold --fork <owner>/<repo> [<name>]` (behind `devrepo fork`) swaps step (1)
for `POST /repos/<owner>/<repo>/forks` into `Surxe`, polls until the async fork has
branches, then `PATCH`es the same merge-policy JSON onto it; steps (2) and (3) are
shared, with the rulesets targeting `~DEFAULT_BRANCH`.
Both modes validate names/slugs against a fixed character set before anything
reaches `gh api`. Forking needs ethan's token to *see* the source (a private
upstream must be shared with `Surxe`); a fine-grained PAT scoped to `Surxe` only may
not be able to read another owner's private repo, in which case use a classic PAT.

That merge policy is a single shared definition: for a repo created some other way
(e.g. the GitHub UI), re-apply the same fields with
[`scripts/set-merge-policy.sh <repo>`](../scripts/set-merge-policy.sh) (run as
ethan), the merge-policy counterpart to `protect-repo.sh` for the ruleset. Both
read the one JSON, so there is no second copy to drift.

### The sudo bridge — [`system/etc-sudoers.d/devscaffold`](../system/etc-sudoers.d/devscaffold)

Deployed to `/etc/sudoers.d/devscaffold` (`0440`); `install.sh` validates with
`visudo -cf` before installing. The entire dev→ethan bridge is one rule —
`dev ALL=(ethan) NOPASSWD: /usr/local/sbin/devscaffold`. `sudo`'s `env_reset`
strips dev-supplied `GIT_CONFIG`/`HOME`/`LD_PRELOAD`/`PATH`; the script re-asserts
`HOME`/`PATH` regardless. Argument freedom is bounded by the script being fixed,
arg-validated code that only creates (or forks into) Surxe repos — the same trust model as `devperms`
trusting its path check.

### Token scopes for `devscaffold`

The token `devscaffold` authenticates with (keyring, or the `GH_TOKEN` file below)
needs, at minimum:

- **Public default path:** classic **`public_repo`** — covers REST repo create +
  collaborator add + ruleset on public repos.
- **`--private` path:** classic **`repo`** (no finer classic scope grants
  private-repo admin).
- Do **not** grant `repo:invite` here — accepting invites is the dev side
  (`devrepo accept`); this token only *creates* the invite.

Gotcha: `gh repo create` uses the GraphQL `createRepository` mutation, which
requires full `repo` even for public repos — that's why step 1 uses the REST
`POST /user/repos` endpoint instead, which respects `public_repo`.

### Hardening: dedicated fine-grained PAT (recommended follow-up)

The baseline uses ethan's wide classic PAT. To shrink blast radius, mint a
**fine-grained PAT** scoped to only `Administration: read/write` +
collaborator/members management on the `Surxe` account, store it in a root-owned
file, and have `devscaffold` load it (e.g. `export GH_TOKEN=$(cat /root/…)`)
instead of ethan's store. A breach of the wrapper then leaks a token that can
*only* create repos and add the known collaborator — never read code, merge, or
delete. Secrets policy: [../private/secrets-policy.md](../private/secrets-policy.md).
