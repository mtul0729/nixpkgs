# Upstream: PRs, comments and issues

Scope: how this fork sends things to NixOS/nixpkgs — pull requests, comments and reviews on
other people's PRs, and issues.

What nixpkgs requires of a package, a commit or a branch is not here; it is summarised in
[`nixpkgs-conventions.md`](./nixpkgs-conventions.md), with pointers to the upstream files that
are authoritative. Which package goes through it and how a change is split are
inputs the human provides; what is decided here is the procedure.

## Ground rules

- **Disclosure covers every kind of contribution.** Upstream's *Automation/AI policy*
  (`CONTRIBUTING.md`) applies to commits, PR summaries, comments, reviews and issues alike. A
  commit carries an `Assisted-by:` trailer; everything else — PR body, comment, review, issue —
  carries a sentence naming the tool and the primary model, name and version. `Co-authored-by:`
  does not satisfy it.
- **A responsible person reviews before anything is sent.** Nothing goes out — not a draft PR,
  not a comment — before the human has read it.
- **Check the conventions and the corpus before proposing.** A package that does something no
  other package does gets asked about it in review, and the odd part is usually a
  misdiagnosis. Read `doc/hooks/` and `doc/languages-frameworks/`, and grep `pkgs/by-name`
  for packages of the same kind. Doing it before opening the PR costs less than doing it after
  a reviewer asks — and it is the same check that should have happened when the package was
  written.
- **Verify before asserting.** Facts about upstream (tags, versions, who opened a PR, whether a
  file exists) come from `gh`, not from memory. Build URLs from a sha or ref that was checked,
  never by assembling one by hand — a guessed sha 404s.
- **Edit a PR body or a comment from the live copy, never from a draft or from memory.**
  Fetch it first, edit the file, send it back:

  ```bash
  gh pr view <n> --repo NixOS/nixpkgs --json body --jq .body > /tmp/body.md
  $EDITOR /tmp/body.md
  gh pr edit <n> --repo NixOS/nixpkgs --body-file /tmp/body.md
  ```

  A local draft diverges the moment either side changes, and a body rewritten from memory drifts
  in ways nobody can see in the diff — sections disappear, wording changes meaning, checkboxes
  get reset. The GitHub copy is the only source of truth; a comment is the same, fetched with
  `gh api repos/NixOS/nixpkgs/issues/comments/<id> --jq .body`.
- **State what was actually observed** — version, platform, session. Saying where and on what
  version something was seen tells the reader both why it matters and when it may no longer
  apply. Check the number right before sending: the update bot moves branches, so a version
  quoted from an hour ago can already be stale.
- **Exempt:** `nix-update`, r-ryantm, the CI bots and other maintainer-approved bots. AI used
  only for research, testing or debugging is out of scope as long as none of its output lands in
  the contribution.

## 1. Search first

Whatever the form — PR, comment or issue — look for existing work before adding to it. A
duplicate costs reviewer time for nothing:

```bash
gh search prs    --repo NixOS/nixpkgs <name> --state open
gh search prs    --repo NixOS/nixpkgs <name> --state closed --limit 15
gh search issues --repo NixOS/nixpkgs <name> --limit 15
gh pr view <n> --repo NixOS/nixpkgs        # files, review state, when it last moved
```

- An **open** PR for the same package: do not open a competing one. Go to §2 instead.
- A **closed or rejected** one is worth reading: it usually says why, and the new contribution
  has to answer that.
- Search for the **removal** too. A package upstream removed leaves a `throw` alias in
  `pkgs/top-level/aliases.nix`, and the PR that removed it usually holds the discussion.

## 2. Commenting on someone else's PR

Coordinating is the normal outcome of a search, not a consolation prize. What to bring:

- What the fork measured that they could not have: a failure on a platform they do not test, a
  first-run side effect, a fetcher or update-script trap. One item per paragraph, each with what
  it was observed on.
- Read their diff before claiming a gap. If they already do the thing, say so — "worth keeping,
  and here is why" — and raise only the delta actually found. A requirement written as though it
  were missing reads as noise to the author who has it.
- Frame it as an observation plus an offer to test — unless the reasoning is settled, in which
  case say so plainly. Do not hedge a recommendation with a justification that does not apply in
  nixpkgs: dependencies are never the constraint there, so "older distributions" is not a reason
  to choose an older toolkit or an older API.
- Link the fork's work as a **compare view** (`<base>...<head>`, both shas) rather than a blob:
  it shows the whole change, and pinning it to a sha keeps it still after the update bot moves
  the branch.
- End with the disclosure sentence.

## 3. Issues

- Search before opening one (§1). An issue is the right form when there is nothing to propose
  yet but something to establish — whether upstream wants a thing at all.
- **Close an issue we opened when we decide not to pursue it**, and leave what was learned in
  the closing comment. Something we do not intend to drive should not sit in upstream's list;
  the record still has value to whoever picks it up later. This is the default, not a special
  case.

## 4. Opening a PR

`pkg/*` branches carry packages. They feed CI and sysadmin; they are not PR vehicles. The two
purposes want different bases — CI needs `nixos-unstable`, a PR needs `upstream/master` — so one
branch cannot serve both. **Never push `pkg/*` itself as the PR branch, and never rebase it onto
`upstream/master`.** Build a copy, push the copy.

### Decide what one PR contains

- One logical unit per PR, one commit per logical unit.
- Splitting rule of thumb: changes that are *required to make a new version build or run* belong
  with the version bump; changes that stand on their own — offline assets, vendored data, closure
  shrinking, a rework of how the package is assembled — are separate PRs.
- Whether to split is a human decision. Whoever prepares the change lays out the units, the
  human chooses.
- A branch that carries several units still goes out as one PR when the human says so; the commit
  body then has to account for each one.

### Pick the base branch

- Follow the decision tree in [`nixpkgs-conventions.md`](./nixpkgs-conventions.md) — `master`,
  unless the rebuild count pushes it to `staging`.
- Never target `staging-next`.
- `nixos-unstable` and `master` are not rivals here: `upstream/nixos-unstable` is an ancestor of
  `upstream/master` (`git merge-base --is-ancestor` proves it), so re-basing a fork change onto
  master is a re-base, not a rewrite.

### Build the copy

```bash
git fetch upstream '+refs/heads/master:refs/remotes/upstream/master'
git show upstream/master:pkgs/by-name/<sh>/<pkg>/package.nix   # has upstream already got it?
```

```bash
branch=origin/pkg/<name>   # use the local pkg/<name> instead if it is ahead
base=$(git merge-base upstream/nixos-unstable "$branch")
git switch -c pr/<pkg>-<ver> upstream/master
git cherry-pick "$base".."$branch"
```

Cherry-pick the **range**, not the tip: cherry-picking only `pkg/<name>` drops earlier commits.
The commits land on `upstream/master` in their original order, so history survives intact.
Name the branch directly rather than relying on a pattern.

The author has to be the person who will stand behind the PR. Cherry-pick preserves the
original author, so adjust the copies when a bot or someone else wrote them:

- `git commit --amend --no-edit --author='Name <email>'` changes the tip without touching
  content or message.
- For several commits, run
  `git rebase upstream/master --exec 'git commit --amend --no-edit --author="Name <email>"'`.
  Keep the original timestamps unless there is a reason to move them.
- Skip the author change when the fork commit is already authored by the person submitting.

The copy is decoupled from the original: later bot pushes to `pkg/*` do not move the PR, and work
on the PR does not disturb what CI consumes. Confirm it afterwards:

```bash
git diff --stat upstream/master...HEAD    # complete change
git log --format='%h %an <%ae>' upstream/master..HEAD
                                          # complete history, and a human author
```

### Verify before pushing

- Formatting: `nix fmt` — CI enforces nixfmt.
- Evaluate without IFD: `nix-instantiate --eval --strict --option allow-import-from-derivation
  false -A <attr>.drvPath`. A package that needs IFD is silently dropped by `nixpkgs-review` and
  never reaches the cache.
- Build it, and run the binaries from `./result/bin`, with sandboxing enabled.
- Dependent packages and the other platforms are covered after the PR exists — see
  [*Review it with nixpkgs-review-gha*](#review-it-with-nixpkgs-review-gha). Local work stops at
  the package itself.
- If something does not build, leave the branch alone and report it. Never disable a check to
  make CI green.

### The commit message

- Subject form, the no-trailing-period rule and the why in the body are nixpkgs rules — see
  [`nixpkgs-conventions.md`](./nixpkgs-conventions.md).
- Major or breaking package changes get an entry in `doc/release-notes`.
- Then the part specific to this fork: unless the change came from an exempt bot, the commit has
  to carry a trailer naming the tool and the primary model, name and version:

```
Assisted-by: <tool> <version> (model <name>)
```

Fill it in for whatever produced the change — the policy asks for the primary model name and
version, not a generic label, so it has to match the run that actually did the work.

### Submit

```bash
git push origin HEAD:refs/heads/pr/<pkg>-<ver>
gh pr create --repo NixOS/nixpkgs --base <master|staging> --head mtul0729:pr/<pkg>-<ver> --draft
```

The PR summary discloses the automation separately — the commit trailer does not cover it. One
sentence is enough:

```
Prepared with <tool> <version> (model <name>); reviewed before submission.
```

Write the body **from upstream's PR template**, not in a format of our own:

```bash
gh api repos/NixOS/nixpkgs/contents/.github/PULL_REQUEST_TEMPLATE.md --jq .content | base64 -d
```

Keep its structure and its link definitions, put the summary where the comment asks for it, and
tick only what actually happened — the template asks not to be removed even when nothing is
checked, and an unticked box is information for the reviewer, not a failure. It carries a
*Follows the automation/AI policy* checkbox of its own: ticking it is a claim, so the disclosure
sentence belongs in the body for that tick to be true.

Link related issues, and leave it draft until the human has reviewed it.

### Review it with nixpkgs-review-gha

Every PR is reviewed by the fork's runner before it is marked ready, and reviewed again after
each push. OfBorg builds the same change too, but its queue is not ours to schedule and its report
is written for reviewers; this is the run we can start ourselves and read before asking anyone to
look. The runner is the fork of
[`Defelo/nixpkgs-review-gha`](https://github.com/Defelo/nixpkgs-review-gha) at
`mtul0729/nixpkgs-review-gha`; its `review` workflow is the entry point.

```bash
gh workflow run review.yml -R mtul0729/nixpkgs-review-gha -f pr=<n>
```

- It takes the PR number, so it runs after `gh pr create`, not before the push. Re-running it on
  the same PR reviews the current head.
- The defaults are what a package PR usually wants: `x86_64-linux` and `aarch64-linux`,
  `allow-unfree`, result posted back by `@nixpkgs-review-gha`. Turn off the systems
  `meta.platforms` does not claim (`-f x86_64-darwin=no -f aarch64-darwin=no`) rather than argue
  about a failure there.
- **Read the comment it posts, not the run's status.** The workflow goes green even when a package
  fails to build: the result lives in the `nixpkgs-review` comment on the PR, and a green check
  only means the workflow finished. A dependency can also be the thing that fails — check which
  derivation the error names before blaming the package.
- A failure is handled like a local one: fix it, re-run, never disable a check to get green. A PR
  whose comment has not reported the package built is not ready, whatever the other checks say.

### While it waits

A PR sitting with no reviewer is the normal state, not a failure. `9.needs: reviewer` together
with `7.no default reviewers` only means nobody was assigned automatically.

CONTRIBUTING.md (*I opened a PR, how do I get it merged?*) maps the channels upstream offers for
promoting a PR. This fork does not use them: weeks and months are normal, and review chasing costs
more community goodwill than the PR is worth. Do not bump the PR, post in the "PRs ready for
review" thread, ask in the review-requests Matrix room, @-mention a maintainer or use the "PRs in
distress" thread.

Instead, keep the PR cheap to merge and let it sit:

- Rebase only when GitHub reports a conflict, not to move it up the queue.
- Keep the body and the verification section current, so a reviewer who arrives later can act
  without asking questions first.
- A PR that stalls changes nothing for the fork. The `pkg/*` branch is the product; the PR is an
  optional exit that saves fork maintenance once it merges. Nothing downstream waits on it.

When a review does arrive, judge the request by what it changes: if it changes behaviour, make the
change and answer the questions; if it is small and cosmetic (a name, a style upstream prefers),
just do it; if it turns into a design argument, state the position once and either accept the
reviewer's shape or close the PR.

### After the merge

- `git branch -D pr/<pkg>-<ver>` and delete the remote branch if GitHub left it behind.
- Backport only if the human wants the change in a release.
- `branches.toml`: leave it alone. Dropping the `[[branch]]` table afterwards is a human
  decision.
- A green run does not prove substitutability — compare the store path's `.narinfo` on
  `mtul.cachix.org`.

## 5. Evaluating someone else's PR

When the question is whether to adopt a change someone else proposed, not whether to send one:

- **Build the PR, not the release.** The head usually sits on the upstream branch well past the last
  tag, so its diff may not apply to the version we package. Either take the patch with `fetchpatch2`
  pinned to a commit — a PR-level `.diff` URL changes whenever the author force-pushes — or point
  `src` at the head commit and give the package a `<version>-unstable-<date>` version. Do it on a
  throwaway `test/<pkg>-<pr>` branch; the package branch stays clean, and nothing from the
  evaluation reaches `pkg/*`.
- **CI is the only builder.** Build it with `build-branch.yml`, which takes the branch as an
  argument:

  ```bash
  gh workflow run build-branch.yml -R mtul0729/nixpkgs -f branch=test/<pkg>-<pr>
  ```

  It builds the by-name packages the branch changes relative to its merge base, or whatever
  `-f attrs=...` names, and pushes the result to `mtul.cachix.org`. `branches.toml` is for
  branches CI maintains; an evaluation branch does not belong there, not even for an hour.
  Locally, substitute what CI built (`--max-jobs 0`); AGENTS.md, *Local environment*.
- **Measure the effect the PR claims.** If it says two bars become one, the evidence is a screenshot
  with one bar. Reading the diff tells you what the code intends, not what the window looks like —
  and the gap between those two is the whole point of evaluating it.
- **Check what the client has to request.** A compositor grants a decoration mode; a frameless
  window, a custom title bar and drag/resize handling are requests the app has to make and then
  implement. If the app never asks, no setting on the compositor side makes the change appear —
  that is the difference between "the PR does not work here" and "the PR was never given the
  chance here". Name which one it is before writing to the author.
- **A screenshot shows appearance; interaction needs a click that lands.** Pointer injection works,
  but the coordinates have to name the output the window is on: a click tool that defaults to one
  output will report success while every click goes to another monitor, and a silent miss looks
  exactly like a dead input path. Resolve the window's output, and convert from the window
  screenshot's own scale rather than the output's, before concluding that input does not work. If
  interaction was not exercised, say so.
- **Clean up when the decision is made.** Branch, `branches.toml` table, worktree, build output.
  Keep `notes/<pkg>-<pr>.md` only when a future reader would otherwise have to repeat the
  evaluation.

## 6. Keeping `pkg/` in step with its PR

A package that is both shipped from the fork and proposed upstream has one source of truth per
audience. Keep them related by history rather than by hand:

- **upstream-bound commits** — the content the PR carries, as the first commits on the branch;
- **fork-only commits** — what nixpkgs will not take, on top of them.

`pr/<pkg>-<ver>` is a copy of the first group (see [*Build the copy*](#build-the-copy)); the
second group is why the two branches differ at all. Apply the shape when the branch has to keep
following an open PR — not for a one-off extraction, where a single commit is simpler, and not
when the fork and the PR are the same content, where it collapses to that one commit.

It pays on every review fix and version bump. Sync is a rebase of the fork-only commits, so the
upstream-bound content is never re-derived by hand and never edited twice:

```bash
git fetch upstream
git switch -c tmp/<pkg>-pr upstream/nixos-unstable
git cherry-pick <the PR's commits>                      # PR content against CI's base
git rebase --onto tmp/<pkg>-pr <old upstream-bound tip> pkg/<pkg>
```

Cherry-pick the range, not the PR tip, for the reason in [*Build the copy*](#build-the-copy). The
step exists because `pr/*` is cut from `upstream/master`, whose tip is not an ancestor of
`nixos-unstable`: using it as the base drags everything master is ahead by into the branch diff —
1382 `package.nix` files when this was written — and CI then believes the branch owns them. The
upstream-bound commit is therefore *the PR's diff on the current `nixos-unstable`*, not the PR
commit object.

The release notes are the usual conflict on that step: the PR adds its line to the cycle file as
that file stands on `upstream/master`, and on `nixos-unstable` the same file is often still the
skeleton the PR was written against. Keep the branch's version of the file and put the line back
under the heading it belongs to; nothing else in the PR should need hand work.

A conflict in the rebase means upstream changed a line this directory also changes; resolve it in
the fork-only commit. Do not re-derive the fork's content by hand, and do not edit the PR copy to
match: what should go upstream moves there as its own PR, and is a human decision.

When the PR merges, the upstream-bound commits drop out on their own — `git rebase` skips a commit
whose patch is already upstream:

```bash
git fetch upstream
git switch pkg/<pkg>
git rebase upstream/nixos-unstable
git log --oneline upstream/nixos-unstable..pkg/<pkg>    # only the fork-only commits
```

If the merged version differs from what was carried, the commit will not drop out: take upstream's
version and delete ours rather than resolving in its favour line by line.

Check before pushing:

```bash
git log --oneline upstream/nixos-unstable..pkg/<pkg>    # the expected commits, nothing else
git diff <pr tip>...pkg/<pkg>                           # exactly the fork-only delta
base=$(git merge-base upstream/nixos-unstable pkg/<pkg>)
git diff --name-only --diff-filter=AM "$base" pkg/<pkg> -- 'pkgs/by-name/*/*/package.nix'
```

The package's `README.md` records the split in prose — what is upstream-bound, what stays, and that
it is deleted once the branch is only the delta; `pkgs/by-name/si/siyuan/README.md` and
`pkgs/by-name/ma/magpie/README.md` are the two examples. Reshaping an existing branch needs no
`ci-failed` cleanup: `integrate` squashes the branch, and the tag's content hash covers the
package's effective diff, not the commit layout.
