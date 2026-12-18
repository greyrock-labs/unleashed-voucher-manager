# CI performance notes

Measured timings, how to measure them again, and what to check after the next
release. Numbers come from Forgejo run pages and run logs on 2026-12-18; update
this file when a change moves them.

## Where the time goes

### Pull requests (Test and Lint workflows, warm caches)

| Job                 | Time          | Notes                                              |
| ------------------- | ------------- | -------------------------------------------------- |
| `Test / test`       | 1m25s - 1m40s | Install tools is the largest step (36s), see below |
| `Test / image`      | about 30s     | Layers come from the registry cache                |
| `Lint / actionlint` | 10s - 30s     | Varies run to run                                  |
| `Lint / oxfmt`      | 10s - 30s     | Varies run to run                                  |

`Test / test` steps over a second, with the Rust build cache restored:

| Step                          | Time | Without the Rust build cache |
| ----------------------------- | ---- | ---------------------------- |
| Install tools                 | 36s  |                              |
| Test                          | 13s  | 26s                          |
| Build frontend                | 8s   |                              |
| Cache the Rust build          | 5s   |                              |
| Install frontend dependencies | 5s   |                              |
| Lint                          | 3s   | 20s                          |
| Test release scripts          | 2s   |                              |

A pull request that changes none of the files a job reads skips that job's
steps (see AGENTS.md), so its checks take seconds.

### Image build

| Case                            | `Build image` step |
| ------------------------------- | ------------------ |
| Every layer cached              | about 5s           |
| Rust layers missed (cold cache) | 4m43s              |

The cold case, step by step: `apk add zig` and compiling cargo-zigbuild 87s,
building the dependencies 116s, compiling the app 62s. The release profile
(`lto = "fat"`, `codegen-units = 1`, `opt-level = "z"`) is why the app alone takes
35s - 60s per platform whenever the backend source changes.

### Publish release

| Run                                                              | Total | `test` | `image` |
| ---------------------------------------------------------------- | ----- | ------ | ------- |
| Dry run, both caches warm                                        | 2m31s | 1m32s  | 45s     |
| Dry run, first run after the release cache was added (writes it) | 5m39s |        | 3m55s   |
| Reference: release without a build cache                         | 9m47s | 2m52s  | 6m26s   |

The dry run skips the publishing steps; a real release adds about 25s for
publishing, tagging and release notes, so a warm release should take about 3
minutes. The reference run also had a separate 1m07s job that only read the
Rust and Node versions; that job no longer exists.

In the warm dry run 35 image layers were `CACHED` and no build step took more
than 6s. When the `Test` workflow runs for the release commit it builds the same
image again in parallel; that costs runner time but not release time.

### Locally, on a fast machine

| Command                                              | Cold | Warm |
| ---------------------------------------------------- | ---- | ---- |
| `cargo clippy --locked --all-targets -- -D warnings` | 16s  | 1s   |
| `cargo test --locked`                                | 24s  | 3s   |
| `npm ci` + `tsc` + `npm test` + `npm run build`      | 11s  |      |
| `cargo install cargo-zigbuild`                       | 17s  |      |

The tests themselves are small. Most of a CI job is installing tools and
restoring caches.

## Caches

| Cache                                           | Written by                       | Read by                             |
| ----------------------------------------------- | -------------------------------- | ----------------------------------- |
| mise tools (`mise-action`)                      | each job's post step             | every job that installs tools       |
| Rust build (`rust-cache`, key `backend-checks`) | pushes to `main` (Test workflow) | pull requests, the release test job |
| Registry `...-cache:amd64`                      | pushes to `main` (Test workflow) | pull requests, the release build    |
| Registry `...-cache:release`                    | release builds, both platforms   | the next release build              |

The registry refs are caches, not images: never pull or deploy them. A failed
cache lookup, login or upload never fails a build; it only makes it slower.

## How to measure

- The Actions run page lists every step with its duration, and each job's log
  has a timestamp on every line.
- Job duration from a log: the difference between its first and last timestamp.
- `Publish release` can be run by hand with `dry_run` (on any branch). It runs the
  tests and the multi-arch build for the top version of `CHANGELOG.md`, even if
  it is already released, and publishes, signs and tags nothing. Run it twice to
  see the cache: the first run writes `:release`, the second should show the
  arm64 stages as `CACHED`.

## Check after the next release

1. Total time of the `Publish release` run: expect about 3 minutes.
2. In its `test` job, `Cache the Rust build` should restore a cache (not "No
   cache found"), and `Lint` and `Test` should take about 3s and 13s.
3. In its `image` job, count the `CACHED` layers and look at any step over 10s.
   The arm64 Rust stages should be cached unless `Cargo.lock` changed.
4. The publishing steps are the only part a dry run does not exercise: check the
   tags (`X.Y.Z` and `latest` only), the cosign signature, the `vX.Y.Z` tag and
   both release notes.
5. If a dependency update went in, expect the dependency layers to rebuild once
   per platform (about 2 minutes each) and the next release to be fast again.

## Ideas measured and not done

- **Cache `~/.rustup`** or install the `minimal` profile. The default profile
  installs in 16s (1.5 GB) and `minimal` in 14s (624 MB), so restoring a cache
  costs about what downloading does. The 36s in Install tools is mostly the mise
  cache restore (about 126 MB), starting mise, and the Rust install.
- **Dockerfile test stages instead of mise in CI.** The Rust suite takes about
  40s cold and the frontend about 11s, so moving them would save little.
- **Split `Test / test` into parallel jobs.** Saves about 25s, and changes what
  the required `Test / test` check covers.
- **A faster release profile for pull request builds.** Would cut the 35s - 60s
  app compile on backend changes; it also means the tested binary differs from the
  shipped one.
- **Build arm64 on every push to `main`** so the registry cache holds it. Adds
  about 2 minutes to each push and is not needed now that releases keep their own
  cache.
- **Share or replace the release scripts**, which are also copied into a sibling repository.
  Not a speed issue; it is duplicated maintenance.
