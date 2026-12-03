# Plan: publish Covane through more channels

Status: superseded 2026-12-02. All eight commits landed, then `0829a6b` replaced
`packaging/` with `edudar/cli-pack@v1`. Frozen; the current design is D11 in
[DESIGN.md](../DESIGN.md).

## Context

A `vX.Y.Z` tag already publishes a GitHub release with
`covane-X.Y.Z.artifactbundle.zip` and its `.sha256`; `setup/install.sh` installs it
inside GitHub Actions. There is no installer for a user's machine, no Homebrew formula
and no npm or PyPI package. The goal is the pipeline agburn has: the GitHub release is
the only source, and every other channel is built from its verified assets.

Covane differs from that template in one way that shapes the plan: it runs on macOS
only, as one universal binary (Linux builds are in the DESIGN.md backlog).

## Decisions

1. **Channels and names:** Homebrew tap `edudar/homebrew-covane`, npm
   `@edudar.dev/covane`, PyPI `covane`, and `install.sh`. Whether the names are free
   has not been checked.
2. **macOS only.** No `install.ps1`, no Linux or Windows packages. One npm package
   with `"os": ["darwin"]` holding the universal binary, in place of the template's
   wrapper and five platform packages. One wheel tagged `macosx_15_0_universal2`.
3. **Release assets stay as they are.** Publishers download the artifact bundle and
   check its `.sha256`; no second archive and no `SHA256SUMS.txt`. The setup Action and
   the README's commands keep working.
4. **Tools:** publishers in Python (standard library) and the npm launcher and
   publisher in Node, under `packaging/`. `twine` and `npm` are needed only to publish.
   The Swift package gains no dependency.
5. **No `covane --version` yet.** Smoke tests run `covane` with no arguments and expect
   the usage text and exit status 64, as the release workflow does. A `--version`
   option would change the command line and needs its own decision.

## Behaviour

- `packaging/publish.py --from-release <tag>` runs npm, PyPI and Homebrew in that
  order, with `--only`, `--skip-npm`, `--skip-pypi`, `--skip-homebrew` and `--dry-run`.
  A failed channel stops the run with a nonzero exit.
- `packaging/install/install.sh` installs the latest release, or the one named by
  `--version` or `COVANE_VERSION`, into `--dir` (default `~/.local/bin`). It refuses
  other systems than macOS and installs nothing if the checksum does not match.
- CI publishing jobs run after the release, each only when its repository variable
  (`PUBLISH_NPM`, `PUBLISH_PYPI`, `PUBLISH_HOMEBREW`) is `true`. npm and PyPI use
  OIDC trusted publishing; the tap push uses the `HOMEBREW_TAP_TOKEN` secret.

## Commits

Each adds its own tests and, from the second on, one working channel.

1. Shared release download and checksum check (`packaging/release_assets.py`), with
   tests against a local folder.
2. `packaging/install/install.sh` and its smoke test; README.
3. Homebrew formula template and publisher, with tests; README (publishing only; the
   `brew install` line follows the first publish, when the tap exists).
4. npm package, staging, publisher and smoke test; README.
5. Wheel builder, publisher and smoke test; README.
6. `packaging/publish.py` and its tests.
7. A packaging job in `ci.yml`; the same checks before publishing in `release.yml`,
   both through `scripts/test-packaging.sh`.
8. The gated publish jobs in `release.yml`; a new DESIGN.md decision (D11).

A commit that would pass 350 changed lines is split.

## Website

[website.md](website.md) recommended no installer in its first version. With commit 2
the site can serve `/install.sh` through a small Worker that fetches
`packaging/install/install.sh` at the latest release's tag. That works only for a tag
that contains the script, so the order is: commits 1–7, tag 0.4.0, then the site.
website.md says the same. Its D11 becomes D12.

## Steps outside the repository, each only after the maintainer's OK

1. Create the public repository `edudar/homebrew-covane`.
2. Tag `v0.4.0`.
3. First publish to each channel from the maintainer's machine; the maintainer signs
   in to npm and sets up the PyPI credentials.
4. Configure trusted publishing on npmjs.com and pypi.org, add the tap token secret and
   set the three repository variables (all by the maintainer).
5. Deploy the website and attach `covane.edudar.dev`.

## Verification

The repository's Swift checks, plus each packaging test. Each channel is also run on a
real release asset: `--dry-run` first, and after the first publish an install from the
channel followed by a report built on this package's own coverage.
