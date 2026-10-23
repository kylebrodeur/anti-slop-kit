# Overlays: where consumer-owned anti-slop groups live

```
tools/oxlint/anti-slop/     vendored, read-only (generic anti-slop/* rules)
overlays/<name>/            consumer-owned, additive (e.g. overlays/acme/)
```

**Generic rules stay in `tools/oxlint/anti-slop/` (vendored, never edited). Consumer-owned groups live in `overlays/<name>/`, one directory per overlay name.** Re-vendoring never overwrites `overlays/`; a vendored copy with local edits is drift.

## Layout

| Path | What it is |
|---|---|
| `overlays/<name>/index.ts` | The overlay's Oxlint plugin (exports one `eslintCompatPlugin` or `definePlugin` entry) |
| `overlays/<name>/rules/*.ts` | The overlay's rules (`acme/no-large-component`, etc.) |
| `overlays/<name>/UPSTREAM.md` | Provenance: canonical source and tag the overlay was vendored from |
| `overlays/.gitkeep` | Keeps the directory tracked when no overlay exists yet |

Overlay root defaults to `overlays/` at repo root. Override via `overlaysDir` in the consumer's Oxlint-adjacent config when the name collides.

## Provenance

- Generic vendor: `tools/oxlint/anti-slop/UPSTREAM.md` (written by `install-anti-slop.sh`).
- Each overlay: `overlays/<name>/UPSTREAM.md` records its own canonical source and tag; a header comment on vendored overlay files plus md5 body invariant lets `check-overlays.mjs` verify drift.

## The hook seam

When the overlay uses hooks, the seam is `tools/oxlint/anti-slop/lib/hooks.ts` (TypeScript port of `libs/hooks.py`; closed tag set, multiple handlers per tag, contained errors). One tag today:

- `lint.overlay.register` - overlay `index.ts` registers its plugin via `hooks.register("lint.overlay.register", plugin)`.

The discovery path v1 remains explicit `jsPlugins` entries in `oxlint.config.ts` (`anti-slop` plus `anti-slop-acme`, etc.) so existing configs do not change. The hook form is additive for future `hooks.py`-style composition.

## The table

| Consumer wants to... | What happens | Where the change goes | Family repo changes? |
|---|---|---|---|
| Add its own rule | Write it in `overlays/<name>/` | Consumer | No |
| Fix a generic rule for everyone | Report it; maintainer fixes family and releases | Family | Yes, maintainer's release |
| Customise generic behaviour per-repo | Enable family rule with own options in `oxlint.config.ts` | Consumer config | No |

A rule that is wrong for one consumer only lives in that consumer's overlay.

## Keeping an overlay honest

`node tools/oxlint/anti-slop/scripts/check-overlays.mjs [--name <overlay>] [--overlay-root <path>]` compares each overlay file against its canonical source by md5 of body after header. Exit 0 when clean, 1 naming diverged files with fix hint `re-vendor from <upstream> --tag <tag>`. Wire as `npm run drift:anti-slop` or an Oxlint-adjacent CI gate.

## Worked example

Consumer `acme` adds a rule `no-large-component` that only acme needs:

1. Canonical lives at a shared template path (for example `templates/oxlint/anti-slop/acme/` owned by the organisation).
2. Consumer's `overlays/acme/` is copied from that canonical.
3. `oxlint.config.ts` lists both plugins: `anti-slop` and `anti-slop-acme`.
4. `check-overlays.mjs` fails when the consumer's copy drifts; fix by re-vendoring from the canonical.
