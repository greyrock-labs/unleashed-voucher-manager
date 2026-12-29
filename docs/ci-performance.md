# CI performance notes

Measured timings, how to measure them again, and what to check after the next
release. Numbers come from run pages and run logs of GitHub's hosted runners;
update this file when a change moves them.

## Where the time goes

### Pull requests (CI workflow, warm caches)

| Job          | Time      | Notes                                               |
| ------------ | --------- | --------------------------------------------------- |
| `test`       | 51s       | Install tools is the largest step (13s), see below  |
| `image`      | 22s       | Layers come from the cache                          |
| `actionlint` | 11s - 14s |                                                     |
| `oxfmt`      | 8s - 16s  |                                                     |
| `changes`    | 5s        | Runs before `test`, `image` and `dependency-review` |

`test` steps over a second, with the Rust build cache restored:

| Step                          | Time | Without the Rust build cache |
| ----------------------------- | ---- | ---------------------------- |
| Install tools                 | 13s  |                              |
| Build frontend                | 10s  |                              |
| Test                          | 9s   | 44s                          |
| Install frontend dependencies | 7s   |                              |
| Cache the Rust build          | 3s   |                              |
| Lint                          | 3s   | 33s                          |

A pull request that changes none of the files a job reads skips that job (see
AGENTS.md), so its checks take seconds.

### Image build

| Case                                         | `Build image` step |
| -------------------------------------------- | ------------------ |
| Every layer cached                           | 3s                 |
| Nothing cached, on `main`, writing the cache | 8m01s              |

Most of the uncached build is compiling cargo-zigbuild, the dependencies and the
app. The release profile (`lto = "fat"`, `codegen-units = 1`, `opt-level = "z"`)
makes compiling the app slow whenever the backend source changes.

### Publish release

| Run                                                    | Total  | `test` | `image` |
| ------------------------------------------------------ | ------ | ------ | ------- |
| Dry run, no image layer cached (writes both platforms) | 10m57s | 46s    | 9m47s   |

The next run reads those layers, so its image build should be much faster. A real
release adds publishing, signing and the release notes to a dry run. The CI
workflow builds the same image for the release commit in parallel; that costs
runner time but not release time.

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

| Cache                                           | Written by                     | Read by                             |
| ----------------------------------------------- | ------------------------------ | ----------------------------------- |
| mise tools (`mise-action`)                      | jobs on `main`                 | every job that installs tools       |
| Rust build (`rust-cache`, key `backend-checks`) | pushes to `main` (CI workflow) | pull requests, the release test job |
| Actions cache, scope `image-amd64`              | pushes to `main` (CI workflow) | pull requests, the release build    |
| Actions cache, scope `image-release`            | release builds, both platforms | the next release build              |

They share the 10 GB GitHub gives a repository, which drops the ones used least
recently. A failed cache lookup or upload never fails a build; it only makes it
slower.

## How to measure

- The Actions run page lists every step with its duration, and each job's log
  has a timestamp on every line.
- Job duration from a log: the difference between its first and last timestamp.
- `Publish release` can be run by hand with `dry_run` (on any branch). It runs the
  tests and the multi-arch build for the top version of `CHANGELOG.md`, even if
  it is already released, and publishes, signs and tags nothing. Run it twice to
  see the cache: the first run writes `image-release`, the second should show the
  arm64 stages as `CACHED`.

## Check after the next release

1. Total time of the `Publish release` run, against the table above.
2. In its `test` job, `Cache the Rust build` should restore a cache (not "No
   cache found"), and `Lint` and `Test` should take about 3s and 9s.
3. In its `image` job, count the `CACHED` layers and look at any step over 10s.
   The arm64 Rust stages should be cached unless `Cargo.lock` changed.
4. The publishing steps are the only part a dry run does not exercise: check the
   tags (`X.Y.Z` and `latest` only), the cosign signature, the `vX.Y.Z` tag and
   the release notes.
5. If a dependency update went in, expect the dependency layers to rebuild once
   per platform and the next release to be fast again.

## Ideas measured and not done

- **Cache `~/.rustup`** or install the `minimal` profile. The default profile
  installs in 16s (1.5 GB) and `minimal` in 14s (624 MB), so restoring a cache
  costs about what downloading does. Install tools is mostly the mise
  cache restore (about 126 MB), starting mise, and the Rust install.
- **Dockerfile test stages instead of mise in CI.** The Rust suite takes about
  40s cold and the frontend about 11s, so moving them would save little.
- **Split `test` into parallel jobs.** Saves about 25s, and changes what
  the `test` job covers.
- **A faster release profile for pull request builds.** Would cut the 35s - 60s
  app compile on backend changes; it also means the tested binary differs from the
  shipped one.
- **Build arm64 on every push to `main`** so the cache holds it. Adds
  about 2 minutes to each push and is not needed now that releases keep their own
  cache.
- **Share or replace the release scripts**, which are also copied into a sibling repository.
  Not a speed issue; it is duplicated maintenance.
