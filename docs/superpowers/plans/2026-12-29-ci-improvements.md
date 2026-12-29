# CI Improvements Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let dependency updates settle before they merge, cut tooling update noise, and publish an amd64 image that CI has started and probed.

**Architecture:** Two pull requests. The first changes how updates arrive and removes duplicated CI work (Tasks 1-3). The second drops arm64, simplifies the Dockerfile to a native build and adds a smoke test (Tasks 4-5), so the risky change can be reverted by itself.

**Tech Stack:** GitHub Actions, Renovate, mise, Docker Buildx, Bash.

**Spec:** The decisions below, and `docs/superpowers/specs/2026-11-20-unleashed-voucher-manager-design.md`, which Task 5 updates.

## Global Constraints

- Release age: `3 days` for every update. Security fixes and lock file maintenance are exempt.
- `jdx/mise`, `jdx/mise-action` and the mise tools update weekly, `before 6am on monday`.
- Published platform: `linux/amd64` only. The Dockerfile must still build natively on an arm64 host, but nothing here tests that.
- Actions are pinned by commit SHA with the version in a comment.
- `Build Success` stays the only check of the CI workflow that the ruleset requires. No workflow-level path filter in `ci.yaml`.
- Tool versions come only from `.mise/config.toml`.
- Nothing is published before the tests and the smoke test pass. Image tags stay exactly `X.Y.Z` and `latest`.
- `AGENTS.md` governs commits, identity, pushes and merges.

## Review Focus

- **The backend dies at startup.** `run_wrapper.sh` keeps the container running on the frontend alone, so a probe of `/` would pass. The smoke test must check the backend process too (Task 4).
- **An update has no release timestamp.** Renovate holds it indefinitely by default. The dashboard must show no update stuck this way (Task 1, Step 4).
- **A pull request changes no dependency file.** The dependency review job is skipped and `Build Success` still passes (Task 2).
- **`package-lock.json` changes after an install.** `frontend-install` must run again, not report "up-to-date" (Task 3).
- **An arm64 user pulls the next release.** The release notes must say that arm64 images stopped (Task 5).

---

## Pull request 1: dependency updates and duplicated work

Title: `ci: let dependency updates settle and review them`

### Task 1: Renovate waits and groups

**Files:**

- Modify: `.renovaterc.json5`, `AGENTS.md`

- [ ] **Step 1: Set the release age**

Replace the `lockFileMaintenance` line with:

```json5
lockFileMaintenance: { enabled: true, minimumReleaseAge: null },
minimumReleaseAge: "3 days",
```

Say in a comment that lock file maintenance has no release timestamp, so a release age would hold it forever, and that its transitive updates therefore arrive without the wait.

- [ ] **Step 2: Group the tooling**

Append a rule to `packageRules`, and add the same `schedule` to the existing `mise tools` rule:

```json5
{
  description: "mise releases almost daily and never ships in the image, so its updates arrive together once a week",
  matchPackageNames: ["jdx/mise", "jdx/mise-action"],
  groupName: "mise",
  schedule: ["before 6am on monday"],
},
```

- [ ] **Step 3: Validate**

Run: `npx --yes --package renovate@latest -- renovate-config-validator --strict .renovaterc.json5`
Expected: `Config validated successfully`

- [ ] **Step 4: Document and commit**

Add the release age, its two exemptions and the weekly group to the Renovate paragraphs in `AGENTS.md`. Commit as `chore(renovate): wait three days and group the tooling updates`.

After the merge and the next Renovate run, read the Renovate Dashboard issue. Expected: held updates are listed as pending and each is younger than 3 days. If one is held for a missing timestamp, set `minimumReleaseAgeBehaviour: "timestamp-optional"` for that package only.

### Task 2: Review new dependencies

**Files:**

- Modify: `.github/workflows/ci.yaml`, `AGENTS.md`

**Interfaces:**

- Produces: output `deps` of the `changes` job; job `dependency-review`.

**Owner step, before the pull request opens:** in the repository's security settings, confirm that the dependency graph and Dependabot alerts are on. The review needs the first. Renovate's security exemption needs the second, and its App needs read access to Dependabot alerts.

- [ ] **Step 1: Add the `deps` output**

Set `deps=false` for events other than `pull_request`, because the action compares a pull request's base and head. Otherwise:

```bash
affects deps '(^|/)(Cargo\.(toml|lock)|package(-lock)?\.json)$'
```

- [ ] **Step 2: Add the job**

`dependency-review` needs `changes`, runs when `deps` is `'true'`, checks out like the other jobs, and uses:

```yaml
uses: actions/dependency-review-action@bbc44d14a204704ccc493733616cd1e93a0321ec # v5.0.1
with:
  fail-on-severity: moderate
  license-check: false
```

Add it to the `needs` list of `build-success`.

- [ ] **Step 3: Verify**

Run: `mise run actionlint`
Expected: no findings.

On the pull request, which changes workflows, `dependency-review` runs and passes. On a later docs-only pull request it is skipped and `Build Success` passes.

- [ ] **Step 4: Document and commit**

Describe the job in the `Build Success` paragraph of `AGENTS.md`. Commit as `ci: block pull requests that add vulnerable dependencies`.

### Task 3: Remove duplicated work

**Files:**

- Create: `.github/workflows/test.yaml`
- Modify: `.github/workflows/ci.yaml`, `.github/workflows/release.yaml`, `.mise/config.toml`, `AGENTS.md`, `docs/ci-performance.md`

**Interfaces:**

- Produces: reusable workflow `./.github/workflows/test.yaml` with the boolean input `save-rust-cache` (default `false`).

- [ ] **Step 1: See the double install**

Run: `mise run frontend-install && mise run frontend-build`
Expected: `npm ci` runs twice.

- [ ] **Step 2: Let mise skip it**

Add to `tasks.frontend-install`:

```toml
sources = ["package.json", "package-lock.json"]
outputs = ["node_modules/.package-lock.json"]
```

- [ ] **Step 3: Verify both directions**

Run Step 1 again. Expected: the second install prints `sources up-to-date, skipping`.
Run: `touch frontend/package-lock.json && mise run frontend-build`. Expected: `npm ci` runs.

- [ ] **Step 4: Move the test job into `test.yaml`**

The trigger is `workflow_call`. Move the steps of the `test` job in `ci.yaml` over unchanged, with two differences: `save-if` reads `inputs.save-rust-cache`, and the two `MISE_*` variables are declared in the new file, because a caller's `env` does not reach a reusable workflow.

- [ ] **Step 5: Call it twice**

In `ci.yaml`, `test` keeps its `needs` and `if` and passes `save-rust-cache: ${{ github.ref == 'refs/heads/main' }}`. In `release.yaml`, `test` keeps its `needs` and `if` and passes nothing. Add `test\.yaml` beside `ci\.yaml` in the `test` pattern of the `changes` job.

- [ ] **Step 6: Save tool caches only on main**

Add `cache_save: ${{ github.ref == 'refs/heads/main' }}` to every `mise-action` step that installs tools in `ci.yaml` and `test.yaml`.

- [ ] **Step 7: Verify, document and commit**

Run: `mise run actionlint && mise run oxfmt-check && mise run release-scripts-test`
Expected: all pass. On the pull request, the `test` job's log shows one `npm ci`.

Update the `changes` paths in `AGENTS.md` and the cache table in `docs/ci-performance.md`. Commit as `ci: share the test job and install the frontend once`.

---

## Pull request 2: an amd64 image that has been started

Title: `feat!: publish images for linux/amd64 only`

This releases a major version, because arm64 users lose their image. Merging it starts the release flow, so ask the owner before merging.

### Task 4: Native build and smoke test

**Files:**

- Create: `.github/scripts/smoke-test-image.sh`
- Modify: `Dockerfile`, `.renovaterc.json5`, `.github/workflows/ci.yaml`

**Interfaces:**

- Produces: `smoke-test-image.sh <image>`, which exits 0 when the image works, and otherwise prints the container's log and exits 1.

- [ ] **Step 1: Write the smoke test**

The script starts the image detached on a random loopback port with `UNLEASHED_URL=http://127.0.0.1:9`, which refuses at once, and the dummy value `test` for `UNLEASHED_USERNAME`, `UNLEASHED_PASSWORD` and `UNLEASHED_SSID`. It stops the container on exit. It passes when all of these hold within 30 seconds:

1. `GET /` answers 200.
2. `GET /welcome` answers 200.
3. The log says `Retrying the connection` twice, and `docker top` still lists `./backend`.
4. In `/app/frontend`, `node -e 'require("sharp")'` exits 0.

It does not use the health check: the backend listens only once it reaches a controller.

- [ ] **Step 2: Prove that it can fail**

Build an image from the current one whose `/app/backend` is a script that runs `exit 1`, and run the smoke test on it.
Expected: exit 1, naming the backend.

- [ ] **Step 3: Simplify the Dockerfile**

- Remove both `--platform=$BUILDPLATFORM`, both `ARG TARGETARCH`, the zig, `cargo-zigbuild` and `rustup target` installs, the `/target` file, and the whole sharp replacement step.
- Keep `apk add --no-cache musl-dev`, the dependency layer and its lint exception.
- Build with `cargo build --locked --release` and copy `target/release/backend` to `/backend`.
- Rewrite the header comments: every stage builds for the platform of the host.

Remove the `cargo-zigbuild` manager from `.renovaterc.json5`.

- [ ] **Step 4: Build and test locally**

Run: `mise run docker-build && .github/scripts/smoke-test-image.sh unleashed-voucher-manager`
Expected: exit 0.

- [ ] **Step 5: Run it in CI**

In the `image` job of `ci.yaml`, add `load: true` and `tags: smoke-test` to the build, then a step that runs the script on `smoke-test`. Add `\.github/scripts/smoke-test-image\.sh$` to the `image` pattern of the `changes` job.

- [ ] **Step 6: Commit**

Commit as `build: build the image natively and start it in CI`.

### Task 5: Release amd64 only

**Files:**

- Modify: `.github/workflows/release.yaml`, `README.md`, `AGENTS.md`, `docs/ci-performance.md`, `docs/superpowers/specs/2026-11-20-unleashed-voucher-manager-design.md`

**Interfaces:**

- Consumes: `smoke-test-image.sh <image>` from Task 4.

- [ ] **Step 1: Test before publishing**

Order the `image` job of `release.yaml` like this:

1. Build with `load: true`, `tags: smoke-test`, `provenance: false`, the same build arguments, and `cache-from: type=gha,scope=image-amd64`.
2. Run the smoke test on `smoke-test`.
3. Log in to GHCR.
4. Run the existing "Build and push" with `platforms: linux/amd64`. Its layers come from the first build.
5. Sign.

Remove the `image-release` scope and `cache-to`: pushes to `main` already cache the same layers.

- [ ] **Step 2: Update the documentation**

- `README.md`: images are published for `linux/amd64`. On other platforms, build from source with `mise run docker-build`.
- `AGENTS.md`: the image line, the Dockerfile line in the layout, the release process and the cache paragraph.
- Design spec: the success line, the release workflow, "One source of versions", "Multi-arch without emulation" (replace with the native build), the live check and the last section.
- `docs/ci-performance.md`: the image build, release and cache tables, the release checks and the arm64 idea.

Run: `git grep -niE 'arm64|aarch64|zigbuild|image-release' -- . ':!CHANGELOG.md' ':!docs/superpowers/plans' ':!*lock*'`
Expected: no matches.

- [ ] **Step 3: Measure on the branch**

Push the branch and run "Publish release" on it by hand with `dry_run`.
Expected: the smoke test passes and nothing is published. Record the uncached time beside the 9m47s of the two-platform build in `docs/ci-performance.md`.

- [ ] **Step 4: Commit and open the pull request**

Commit as `feat!: publish images for linux/amd64 only`, with this footer, and use the same text in the pull request description:

```text
BREAKING CHANGE: images are no longer published for linux/arm64. Build from source on an arm64 host instead.
```

`cliff.toml` prints the footer in the release notes, because the title alone does not mention arm64.

- [ ] **Step 5: Check the release**

After the owner releases it, run: `docker buildx imagetools inspect ghcr.io/greyrock-labs/unleashed-voucher-manager:latest`
Expected: `linux/amd64` and its attestation, and no `linux/arm64`. Verify the signature as `README.md` describes.
