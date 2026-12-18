# AGENTS.md

## Purpose

`unleashed-voucher-manager` is a web app for Ruckus Unleashed guest passes:
create, browse, print and delete them, and hand out single-device rolling
vouchers on a kiosk page. It is a port of
[unifi-voucher-manager](https://github.com/etiennecollin/unifi-voucher-manager)
(UVM), maintained on its own. The design and the verified controller
behaviour are in `docs/superpowers/specs/2026-11-20-unleashed-voucher-manager-design.md`;
read it before changing how the app talks to the controller.

Image: `ghcr.io/greyrock-labs/unleashed-voucher-manager` (`linux/amd64`,
`linux/arm64`). GitHub mirror: `greyrock-labs/unleashed-voucher-manager`.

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
Dockerfile                   amd64 and arm64 without emulation (cargo-zigbuild, sharp swap)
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

- All changes reach `main` through a pull request, as focused, signed,
  Conventional Commits. `main` is protected: never push to it, whatever the
  size of the change.
- Do what was asked and stop. A question gets an answer, not the action.
- Ask only what blocks the very next step. Decide anything else yourself, from
  this file, the repository or a measurement, and say what you chose.
- When the owner approved the change, merge its pull request once CI passes and
  report the merge; do not ask again. Ask before merging only when the PR goes
  beyond what was approved, CI or review flags a problem, the change could
  publish an image or break a deployment, or the PR is a release or a Renovate
  update the owner did not request. Never merge past a failing or pending
  check, and never use a force or admin merge.
- Keep separate substantive changes in separate pull requests. Amend and
  force-push your own unmerged branch rather than adding fixup commits.
- Before pushing, `git status` must be clean: local checks read the working
  tree and pass even when a new file was never committed.
- Renovate automerges its own pull requests once the checks pass, so agents do
  not merge, relabel or push to them. Asking Renovate to rebase one (its
  checkbox) is allowed without asking: do it when a merged change should reach
  the PR. A Renovate PR that stays open has a failing check; fix its cause.
- Releases go through a release pull request, never through hand-made tags.
  Never create, push or move a `v*` tag by hand.

### Release process

- `.forgejo/workflows/release-pr.yaml` ("Prepare release") runs on every push
  to `main`. If releasable commits have landed since the last `v*` tag, the
  `keymaker` bot force-pushes `release/next` with an updated `CHANGELOG.md` and
  keeps one PR open, titled `chore(release): vX.Y.Z`, with the release notes as
  its body. An open release PR stays open and is refreshed on every push; only
  a person closes it. Running the workflow by hand (`workflow_dispatch`) opens
  one for at least a patch even when nothing releasable is pending.
- Merging that PR is the decision to release. The maintainer can merge it at
  any time; agents do not merge a release PR unless explicitly told to. Left
  alone, `.forgejo/workflows/auto-release.yaml` ("Auto release") merges it
  once it has been open 24 hours with green checks, so updates
  such as a Node security release reach an image without waiting for a person.
  Label the PR `hold` or close it to stop that. To release sooner, run the
  workflow by hand with `min_age_hours` set to 0 (it still needs green checks).
  `release-ready.sh` makes the decision and has tests.
  `.forgejo/workflows/release.yaml` ("Publish release") runs only when
  `CHANGELOG.md` changes on `main`, or by hand to retry a failed release (with
  `dry_run` it tests and builds the top version, even one already released,
  and publishes, signs and tags nothing). It
  sees an untagged version at the top of `CHANGELOG.md`, runs the tests, builds
  `linux/amd64,linux/arm64`, pushes exactly `X.Y.Z` and `latest` to
  `ghcr.io/greyrock-labs/unleashed-voucher-manager`, signs the digest with
  cosign, tags the commit `vX.Y.Z` through the Forgejo API, and publishes the
  notes as a Forgejo release and a GitHub release on the mirror. Every step can
  be re-run safely.
- Pushes to `main` publish no images. There are no `:main`, `:sha-*` or `X.Y`
  tags; ask before adding any tag that moves.
- The Test workflow's image build keeps a BuildKit cache in the release bot's
  container registry on Forgejo, as `unleashed-voucher-manager-cache:amd64`.
  It is a cache, not an image: never pull or deploy it. Only pushes to `main`
  write it; pull requests only read it, so one that changes a lockfile cannot
  evict `main`'s layers. The release build reads it and keeps its own
  `unleashed-voucher-manager-cache:release` (both platforms, so the arm64
  stages are built once, not on every release). Runs without the secret build
  without a cache, and a failed cache upload never fails the build.
- `docs/ci-performance.md` holds the measured CI timings, how to measure them
  and what to check after a release. Update it when a change moves them.
- The test and image jobs always run, because `Test / test` and `Test / image`
  are required checks, but pull requests that change none of the files a job
  reads skip its steps and still report success (documentation-only changes
  skip both). The test job reads `backend/`, `frontend/`, `scripts/`, `.mise/`,
  `.forgejo/scripts/`, `cliff.toml` and `test.yaml`; the image job reads
  `backend/`, `frontend/`, `scripts/`, `.mise/`, the Dockerfile, `.dockerignore`
  and `test.yaml`. Pushes to `main` always run both. A workflow-level path
  filter would leave a required check pending, so do not use one.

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
lock" workflow (`.forgejo/workflows/renovate-lock.yaml`) runs `mise lock` on
pull requests from `renovate-*` branches (a push trigger never fired for them)
and commits `.mise/mise.lock` as the release bot, whose
email is in `gitIgnoredAuthors` so Renovate keeps updating the branch. The
Renovate runner needs no extra commands or tools.

Renovate extends the shared preset but overrides its commit types in
`.renovaterc.json5`. Frontend runtime dependencies, backend crates and the
Rust and Node toolchains are `fix(deps)`, which releases a patch. Everything
else is `chore` and never carries `!`.

The scripts behind this live in `.forgejo/scripts/`, and
`mise run release-scripts-test` tests them. Repository secrets:
`RELEASE_BOT_TOKEN` (the `keymaker` Forgejo token, with repository and issue
write, `read:user` for its own name and email, and package write for the build
cache), `GHCR_TOKEN` (a GitHub
classic PAT with `write:packages` and `public_repo`, used for image pushes and
GitHub releases), and `COSIGN_PRIVATE_KEY` plus `COSIGN_PASSWORD` (the signing
key; the public half is `cosign.pub`). Images carry an SBOM but no provenance
attestation.

- Renovate updates dependencies; an npm update must change
  `package-lock.json` in the same commit, or `npm ci` fails in CI.

## Documentation rules

- Each change updates the README, the spec or this file where it affects
  them, ideally in the same commit.
- Describe this repository only: no internal hostnames, addresses, SSIDs,
  usernames or credential store names, and no history of earlier attempts.
  Use `example.com` and `192.0.2.x` in examples.
- Grep every diff and commit message for internal details before pushing;
  amending afterwards does not remove a pushed commit from the remotes.
