# Plan: project website at covane.edudar.dev

Status: done (2026-12-16). The decisions are in D12 of [DESIGN.md](../DESIGN.md).

## Context

The project needed one page to describe Covane and its install commands, and short URLs
for the installers that each release carries (D11).

## What was built

- `site/worker.js`: one Cloudflare Worker (`covane-site`) holding the page and serving the
  installers. It was first deployed through the Cloudflare API and added to the
  repository afterwards ([#70](https://github.com/edudar-dev/covane/issues/70)).
- Installers come from GitHub's latest-release download links
  ([#72](https://github.com/edudar-dev/covane/issues/72)).
- `site/worker.test.mjs`: tests for the installer endpoints.

## Where it differs from the proposal

The proposal was a static `site/index.html` served as Workers static assets, configured by
`site/wrangler.jsonc`, deployed with `wrangler deploy` and built by
`scripts/build-site.sh`. None of those files exist. The installer endpoints need code, so
the page lives in the Worker. The proposed light theme and screenshots were not built; the
page's look is tracked in [#66](https://github.com/edudar-dev/covane/issues/66).
