# Plan: project website at covane.edudar.dev

Status: proposed, awaiting review. Nothing is built, created or deployed yet.

## Context

The site should resemble agburn's (https://agburn.edudar.dev): one static page served by
Cloudflare. As seen from outside, that page has a badge, name and one-line description,
a row of buttons (repository, releases, installers), an "Install" card with one command
per method, a short list card, and a license footer, in a single 780 px column with
inline CSS. It also serves `/install.sh` and `/install.ps1` from the latest GitHub
release, and answers unknown paths with a plain 404, which points to a Worker. Its
source and deployment settings are not in the agburn repository, so they can't be copied
and are rebuilt here.

## Decisions (proposed)

- **Source in this repository**, under `site/`: `index.html` with inline CSS, no
  framework, no build dependencies, no third-party requests or analytics.
- **Cloudflare Workers with static assets**, configured by `site/wrangler.jsonc`, with
  `covane.edudar.dev` as the Worker's custom domain (the `edudar.dev` zone is already on
  Cloudflare). No Worker code while the site is only files.
- **Deploy by hand** with `wrangler deploy`, run after the maintainer's OK. Rejected for
  now: deploying from CI, which needs a Cloudflare API token stored in GitHub.
- **Look:** agburn's layout and components, with Covane's report colours, following
  `prefers-color-scheme` (agburn is dark only), and an accent taken from the report.
- **Screenshots** come from `docs/images`. `scripts/build-site.sh` copies the page and
  those images into `build/web`, so each image is committed once.

## The page

1. Badge "CLI tool", "Covane", and the line: static HTML coverage reports from
   `llvm-cov` exports.
2. Buttons: GitHub repository, Releases, Live report (Covane's own, on GitHub Pages).
3. A coverage page screenshot, light or dark to match the visitor.
4. "Install": the release download, checksum and unzip commands; the GitHub Actions
   `setup` step; building from source.
5. "What you get": coverage page, source pages, tests, history, CI publishing.
6. Source page and history screenshots.
7. Footer: Apache 2.0 and the repository link.

No branch or condition screenshots: Covane's own data has none.

## Commits

1. README and screenshots (`docs/images`).
2. This plan.
3. `site/index.html` and `scripts/build-site.sh`; checked on a local server in both
   themes and at phone width.
4. `site/wrangler.jsonc`, a README link, and the decision in DESIGN.md (D11).
5. After the deploy: status line here, and anything the live check turns up.

## Cloudflare steps, each only after the maintainer's OK

1. Get wrangler (`bunx wrangler`, a download from npm).
2. The maintainer signs in (`wrangler login`) and enters credentials.
3. `wrangler deploy` creates the `covane` Worker.
4. Attach the custom domain, which creates the DNS record and certificate.
5. Check the live page, headers and 404.
6. Optionally set the GitHub repository's homepage to the site.

## Verification

Build `build/web`, serve it with `python3 -m http.server`, and look at it in both themes
and at phone width. Check that every link resolves and no local path or private detail
is in the output. `wrangler deploy --dry-run` before the real deploy. No Swift code
changes, so no Swift checks.

## Open questions

- **agburn's setup:** is its Worker's source somewhere, or was it made in the Cloudflare
  dashboard? If there is a source, this plan should follow it instead.
- **Installer:** the site serves `/install.sh` from the latest release's assets, where
  cli-pack puts it (D11 in [DESIGN.md](../DESIGN.md)), through a small Worker or a
  redirect. No release has the asset yet, so the site goes live after the 0.4.0 tag.
  This replaces "No Worker code" under Decisions. The site's DESIGN.md decision is D12,
  not D11.
- **Release:** `main` has `covane publish`, `--pages-branch` and the `setup` Action;
  the latest release, 0.3.0, does not. Recommended: tag 0.4.0 before the site goes
  live, so its commands work as written.
