# AGENTS.md

## Purpose

`unleashed-voucher-manager` is a web app for Ruckus Unleashed guest passes:
create, browse, print and delete them, and hand out single-device rolling
vouchers on a kiosk page. It is a port of
[unifi-voucher-manager](https://github.com/etiennecollin/unifi-voucher-manager)
(UVM), maintained on its own. The design and the verified controller
behaviour are in `docs/superpowers/specs/2026-11-20-unleashed-voucher-manager-design.md`;
read it before changing how the app talks to the controller.

Image: `ghcr.io/greyrock-labs/unleashed-voucher-manager` (`linux/amd64` only).

## Layout

```text
backend/                     Axum (Rust); the only part that talks to the controller
  src/unleashed/guest.rs     parse the guest list
  src/unleashed/create.rs    build create requests; name, key and remarks rules; read responses
  src/unleashed/session.rs   login, dashboard step, CSRF token, one shared re-login on 302
  src/unleashed/mapping.rs   guest pass -> Voucher JSON; rolling voucher rules
  src/unleashed_api.rs       operations the handlers call; the create lock
  src/startup.rs             connection backoff and messages
  src/tasks.rs               midnight purge
  tests/                     one file per module; support/mod.rs is the mock controller
  tests/fixtures/            real controller responses, sanitised
frontend/                    Next.js; src/proxy.ts forwards /rust-api/* and applies GUEST_SUBNETWORK
scripts/                     entrypoint, process wrapper and healthcheck for the container
Dockerfile                   builds for the host's platform; releases publish linux/amd64
```

## Tooling

mise pins Rust, Node, lefthook and oxfmt and holds the tasks (`mise tasks`):
`mise run test`, `lint`, `fmt-check`, `oxfmt-check`, `frontend-build`,
`docker-build`. lefthook runs the format checks before commits and the tests
before pushes. Build the image with `mise run docker-build`: the Dockerfile has no
version defaults, so the Rust and Node versions always come from mise. oxfmt formats YAML, JSON and Markdown only; `backend/` and
`frontend/src/` keep UVM's formatting so later UVM changes port cleanly.

## Testing

- Write the failing test first and watch it fail.
- The mock controller reproduces observed behaviour: the dashboard step,
  CSRF checks, session expiry, names with whitespace that create nothing,
  `KEY_DUPLICATED`, invalid characters, `Guest-N` batch names. Extend it when
  the real controller turns out to behave differently.
- Keep fixtures sanitised: no real keys, MACs, WLAN names or pass names.
- Frontend tests are `src/**/*.test.ts`, run by `node --test`; keep the
  quoted glob in `npm test`.
- CI never talks to a controller.

The frontend runs without a controller, which is enough to check the UI:
start the image with dummy `UNLEASHED_*` values. The backend only listens
once it reaches a controller, so the container is not healthy then.

## Live testing against a controller

The controller serves real guests, so:

- **Never send wrong credentials.** A few failed logins make the controller
  refuse logins from that address for a while, even with the right password,
  with no event or alarm. Unit tests cover that path.
- Ask before writing. Keep any copy of the credentials outside the
  repository with owner-only permissions and delete it afterwards.
- Record the existing passes first, create only passes with test-like names
  (`probe-<time>`), delete only the ids you created, and confirm the list
  matches afterwards. Check names via `full-name`: some firmware lists no
  `name` attribute.
- A rolling voucher waiting on a kiosk belongs to the deployment: do not use
  it up or delete it. With one waiting, a rolling request returns it without
  creating anything, a safe check of the rolling path.
- Raw probing: `GET /admin/login.jsp?username=...&password=...&ok=Log In`,
  take the `HTTP_X_CSRF_TOKEN` header, load `dashboard.jsp`, then post to
  `/admin/_conf.jsp` (`text/xml`) or `/admin/mon_createguest.jsp` (form) with
  `X-CSRF-Token`.

## Workflow and releases

- All changes reach `main` through a pull request, as focused Conventional
  Commits, merged by squash. `main` is protected: never push to it, whatever the
  size of the change.
- Do what was asked and stop. A question gets an answer, not the action.
- Ask only what blocks the very next step. Decide anything else yourself, from
  this file, the repository or a measurement, and say what you chose.
- When the owner approved the change, merge its pull request once CI passes and
  report the merge; do not ask again. Ask before merging only when the PR goes
  beyond what was approved, CI or review flags a problem, small improvements
  from the review are still open (below), the change could publish an image or
  break a deployment, or the PR is a release or a Renovate update the owner did
  not request. Never merge past a failing or pending check, and never use a
  force or admin merge.
- Kritika reviews every pull request except releases and those that change only
  `docs/`. Answer all findings in one ordinary comment that does not mention the
  bot, because every reply in a thread starts another model run. Then resolve
  only the threads that are fixed or do not apply: resolving one dismisses its
  finding. Ask for a new review with the comment `@greyrock-kritika review` only
  on a Renovate pull request that the check blocks; on others it passes anyway.
- `gh pr` doesn't work in cloud sessions. Use the API there:
  - open: `gh api repos/greyrock-labs/unleashed-voucher-manager/pulls -f title=... -f head=<branch> -f base=main -F body=@<file>`
  - merge: `gh api -X PUT repos/greyrock-labs/unleashed-voucher-manager/pulls/<n>/merge -f merge_method=squash`
- One pull request per goal, not per step: every pull request and every push
  that Kritika reviews uses up a limited plan. Follow-ups the owner asks for go
  into the same one while it is open. Unrelated goals get their own. Split one
  goal only when a part has to be live before the next, or when a risky change
  should be easy to undo by itself. The `docs/` split below is the exception to
  all of this.
- Finish the change before the first push, docs included, and test it before
  opening the pull request. Amend and force-push your own unmerged branch rather
  than adding fixup commits.
- Kritika reviews agents' code because it is a different model, so a real
  finding gets fixed and reviewed again before the merge. A finding is real if
  leaving it would make something wrong: behavior, security, or a doc that is no
  longer true. A fix only in `docs/` follows the `docs/` rule below. Anything
  else is minor, such as a small improvement, and never justifies another run by
  itself. If a push is happening anyway, include it. If not, ask the owner
  before merging, with all the small improvements in one question: make them
  now, in one push, or decline them in the comment with the reason. Nothing is
  left for a later PR. A finding that is wrong or does not apply is neither real
  nor minor: decline it in the comment with the reason, without asking.
- Before pushing a fix, check the whole diff for the same kind of problem, and
  put all fixes in one push. If the next review finds the same problem again, or
  a new one caused by the fix, stop pushing and work out why. If the cause is
  not clear, or the fix means changing the approach, bring it to the owner with
  the PR left open. If the next review also or only finds a new, real problem
  unrelated to the fix, check with the owner before pushing again.
- While something is still being worked out, keep it on a branch: no pull
  request yet, and no merging small pieces along the way.
- Small `docs/` edits that a change makes necessary stay in its pull request.
  Larger `docs/` work (new pages, rewrites, plans) and `docs/` fixes found after
  the pull request is open get their own one that changes only `docs/`, which
  Kritika skips. If the open one needs another push anyway, late `docs/` fixes go
  into that push.
- Before pushing, `git status` must be clean: local checks read the working
  tree and pass even when a new file was never committed.
- Renovate automerges its own pull requests once the checks pass, so agents do
  not merge, relabel or push to them. Asking Renovate to rebase one (its
  checkbox) is allowed without asking: do it when a merged change should reach
  the PR. A Renovate PR that stays open has a failing check; fix its cause.
- Releases go through a release pull request, never through hand-made tags.
  Never create, push or move a `v*` tag by hand.

### Release process

- `.github/workflows/release-pr.yaml` ("Prepare release") runs on every push
  to `main`. If releasable commits have landed since the last `v*` tag, the
  release App `greyrock-release` force-pushes `release/next` with an updated
  `CHANGELOG.md` and keeps one PR open, titled `chore(release): vX.Y.Z`, with the
  release notes as its body. An open release PR stays open and is refreshed on
  every push; only a person closes it. Running the workflow by hand
  (`workflow_dispatch`) opens one for at least a patch even when nothing
  releasable is pending.
- Merging that PR is the decision to release. The maintainer can merge it at
  any time; agents do not merge a release PR unless explicitly told to. Left
  alone, `.github/workflows/auto-release.yaml` ("Auto release") merges it
  once it has been open 24 hours with green checks, so updates
  such as a Node security release reach an image without waiting for a person.
  Label the PR `hold` or close it to stop that. To release sooner, run the
  workflow by hand with `min_age_hours` set to 0 (it still needs green checks).
  `release-ready.sh` makes the decision and has tests.
- `.github/workflows/release.yaml` ("Publish release") runs only when
  `CHANGELOG.md` changes on `main`, or by hand to retry a failed release (with
  `dry_run` it tests and builds the top version, even one already released, and
  publishes, signs and tags nothing). It sees an untagged version at the top of
  `CHANGELOG.md`, runs the tests, builds `linux/amd64`, starts that image and
  checks it, pushes exactly `X.Y.Z` and `latest` to
  `ghcr.io/greyrock-labs/unleashed-voucher-manager`, signs the digest with
  cosign, and publishes the notes as a GitHub release, which tags the commit
  `vX.Y.Z`. Every step can be re-run safely.
- Pushes to `main` publish no images. There are no `:main`, `:sha-*` or `X.Y`
  tags; ask before adding any tag that moves.
- Image builds keep their layers in GitHub's Actions cache. Only pushes to `main`
  write the scope `image-amd64`; pull requests and the release build only read
  it. A failed cache upload never fails the build.
- `.github/scripts/smoke-test-image.sh <image>` starts an image and checks both
  pages, the backend process and sharp. CI runs it on every image it builds, and
  Publish release before it pushes. It cannot use the health check, which needs a
  controller.
- `docs/ci-performance.md` holds the measured CI timings, how to measure them
  and what to check after a release. Update it when a change moves them.
- `Build Success`, the last job of `.github/workflows/ci.yaml`, is the check the
  ruleset on `main` requires, beside `Kritika / Review`. It fails when a job
  before it failed or was cancelled, and counts a skipped one as passed. The
  `changes` job decides what a pull request needs: `test` runs for `backend/`,
  `frontend/`, `scripts/`, `.mise/`, `.github/scripts/`, `cliff.toml`,
  `ci.yaml` and `test.yaml`; `image` for `backend/`, `frontend/`, `scripts/`, `.mise/`, the
  Dockerfile, `.dockerignore`, the smoke test and `ci.yaml`. Pushes to `main` always run both.
  `dependency-review` runs on pull requests that change a Cargo or npm manifest or
  lock file, and fails on a new package with a known vulnerability of moderate
  severity or higher. It doesn't cover actions: GitHub's comparison can miss new
  ones, and Dependabot raises no alerts for actions pinned by commit. A
  workflow-level path filter would leave the required check pending, so do not
  use one.
- The `test` job's steps live in `.github/workflows/test.yaml`, which the CI and
  Publish release workflows both call. Pull requests restore the tool and Rust
  caches but never save them.

Versions come from conventional commits (git-cliff, `cliff.toml`; before the
first tag, the first release is its `initial_tag`, `v1.0.0`):

| Commit                                                             | Release |
| ------------------------------------------------------------------ | ------- |
| breaking change (`feat!:` or `BREAKING CHANGE:`)                   | major   |
| `feat:`                                                            | minor   |
| `fix:`, `perf:`, `fix(deps):`                                      | patch   |
| `chore:`, `ci:`, `docs:`, `test:`, `build:`, `refactor:`, `style:` | none    |

Node and Rust updates come from a regex manager that only rewrites version
strings, so the lock file would keep the old checksums and URLs. The "Renovate
lock" workflow (`.github/workflows/renovate-lock.yaml`) runs `mise lock` on
pull requests from `renovate-*` branches and commits `.mise/mise.lock` as the
release App, so CI runs on that commit. The App's email is in
`gitIgnoredAuthors`, so Renovate keeps updating the branch.

Renovate extends the shared preset but overrides its commit types in
`.renovaterc.json5`. Frontend runtime dependencies, backend crates and the
Rust and Node toolchains are `fix(deps)`, which releases a patch. Everything
else is `chore` and never carries `!`.

A release waits three days before Renovate opens its pull request. Two kinds of
update don't wait: fixes for Dependabot alerts, which must be on, and the weekly
lock file refresh, whose releases Renovate cannot date. Dependabot doesn't cover
the Node and Rust toolchains or pinned actions, so their security releases wait too; tick the box
on the Renovate Dashboard to get one sooner. mise, its action and the mise tools
other than Rust and Node update once a week, on Monday.

An update that stays pending on the Renovate Dashboard may be waiting for its
Monday, or its Docker tag was pushed again, which restarts the three days. If
neither is true, it has no release timestamp: set
`minimumReleaseAgeBehaviour: "timestamp-optional"` for that package only.

The scripts behind this live in `.github/scripts/`, and
`mise run release-scripts-test` tests them. Images are pushed with the workflow's
automatic token. They carry an SBOM but no provenance attestation.

### Credentials in use

| Name                                                               | Issuer                                                                                   | Used by                                                       |
| ------------------------------------------------------------------ | ---------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| Variable `RELEASE_APP_CLIENT_ID`, secret `RELEASE_APP_PRIVATE_KEY` | GitHub App `greyrock-release` (organization settings), installed on this repository only | Prepare release, Auto release, Publish release, Renovate lock |
| Secrets `COSIGN_PRIVATE_KEY` and `COSIGN_PASSWORD`                 | A cosign key pair; the public half is `cosign.pub`                                       | Publish release                                               |

The App has write access to contents and pull requests. What it pushes, opens and
merges starts workflows, which the automatic token's work does not.

- Renovate updates dependencies; an npm update must change
  `package-lock.json` in the same commit, or `npm ci` fails in CI.

## Documentation rules

- Each change updates the README, the spec or this file where it affects
  them, ideally in the same commit. Larger `docs/` work is split off as
  "Workflow and releases" says.
- Describe this repository only: no internal hostnames, addresses, SSIDs,
  usernames or credential store names, and no history of earlier attempts.
  Use `example.com` and `192.0.2.x` in examples.
- Grep every diff and commit message for internal details before pushing;
  amending afterwards does not remove a pushed commit from the remotes.

## Credentials

These are the owner's hard rules, in every repository. This one is public.

- Never commit a credential, or print one in a log, comment or pull request.
- **Never reused.** A token, API key or other credential has exactly one app, host or purpose. A new
  consumer gets its own, unless the owner says otherwise for that case.
- **Always recorded.** The pull request that starts using a credential records its name at the
  issuer, the issuer, where it is stored and what uses it. Never the value, a hash or a prefix.
- **Never stale.** A change that leaves a credential unused also gets it revoked and removed.

## Identity

- Agents act on GitHub only as `greyrock-agent-smith`: every commit, push, pull request, comment,
  merge and read. Never as the owner, and never with the owner's `gh` login, git identity or keys.
- Commits have no `Co-Authored-By: Claude` line. GitHub would show the agent as two authors.
- Local Claude Code sessions use the wrappers in `$XDG_RUNTIME_DIR/bao-claude-code/`: `tgit` for git
  and `tgh` for `gh`. Never change the repository's or the global git config.
- Cloud sessions have no wrappers. Before the first write there, `gh api user --jq .login` must answer
  `greyrock-agent-smith`; if it answers anything else, stop.
- If that account fails, fix it or tell the owner; never fall back to the owner's.
