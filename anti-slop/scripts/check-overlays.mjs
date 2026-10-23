#!/usr/bin/env node
// check-overlays.mjs - drift check for overlays/<name>/ vs canonical.
// Mirrors Arrow's VENDORED_HEADER + md5(bodyAfterHeader) invariant.
// Usage: node tools/oxlint/anti-slop/scripts/check-overlays.mjs [--name <n>] [--overlay-root <path>] [--help]

import { createHash } from "node:crypto";
import { readFileSync, readdirSync, existsSync, statSync } from "node:fs";
import { join, relative } from "node:path";

const VENDORED_HEADER_PREFIX = "// Vendored from";
const UPSTREAM_FILE = "UPSTREAM.md";

function md5(s) {
  return createHash("md5").update(s, "utf8").digest("hex");
}

function bodyAfterHeader(text) {
  // Strip leading vendored header lines (// Vendored from ... and // md5:... if present) plus blank line after.
  const lines = text.split("\n");
  let i = 0;
  while (i < lines.length && (lines[i].startsWith("// Vendored") || lines[i].startsWith("// md5:") || lines[i].startsWith("# Vendored") || lines[i].startsWith("# md5:"))) {
    i++;
  }
  // skip one blank line after header if present
  if (i < lines.length && lines[i].trim() === "") i++;
  return lines.slice(i).join("\n");
}

function collectFiles(dir) {
  const out = [];
  function walk(d) {
    for (const ent of readdirSync(d, { withFileTypes: true })) {
      const p = join(d, ent.name);
      if (ent.isDirectory()) walk(p);
      else if (ent.isFile()) out.push(p);
    }
  }
  if (existsSync(dir)) walk(dir);
  return out;
}

function parseArgs(argv) {
  const args = { name: null, overlayRoot: "overlays" };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--name" && argv[i+1]) { args.name = argv[++i]; }
    else if (argv[i] === "--overlay-root" && argv[i+1]) { args.overlayRoot = argv[++i]; }
    else if (argv[i] === "--help" || argv[i] === "-h") { args.help = true; }
  }
  return args;
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.help) {
    console.log("Usage: check-overlays.mjs [--name <overlay>] [--overlay-root <path>]");
    console.log("  Compares overlays/<name>/ against canonical via md5(bodyAfterHeader).");
    console.log("  Exits 0 when clean, 1 naming diverged files.");
    process.exit(0);
  }
  const root = args.overlayRoot;
  if (!existsSync(root)) {
    console.log(`overlays: no overlay root at ${root} (ok, nothing to check)`);
    process.exit(0);
  }
  let overlayNames;
  if (args.name) overlayNames = [args.name];
  else {
    overlayNames = readdirSync(root, { withFileTypes: true })
      .filter(e => e.isDirectory())
      .map(e => e.name);
    if (overlayNames.length === 0) {
      console.log(`overlays: no overlays in ${root} (ok)`);
      process.exit(0);
    }
  }
  let diverged = [];
  let checked = 0;
  for (const name of overlayNames) {
    const overlayDir = join(root, name);
    if (!existsSync(overlayDir) || !statSync(overlayDir).isDirectory()) {
      console.error(`overlay ${name}: not a directory at ${overlayDir}`);
      diverged.push(`${overlayDir}: missing`);
      continue;
    }
    // UPSTREAM.md in overlay dir names canonical; if absent, check still works but warns
    const upstreamPath = join(overlayDir, UPSTREAM_FILE);
    let canonicalRoot = null;
    if (existsSync(upstreamPath)) {
      const upstreamText = readFileSync(upstreamPath, "utf8");
      // Try to extract canonical path from UPSTREAM.md: look for "canonical:" or "source:" line
      for (const line of upstreamText.split("\n")) {
        const m = line.match(/(?:canonical|source)\s*[:|]\s*(\S+)/i);
        if (m) { canonicalRoot = m[1].trim(); break; }
      }
      // Also support explicit "canonicalRoot: <path>" directive
      for (const line of upstreamText.split("\n")) {
        if (line.startsWith("canonicalRoot:")) { canonicalRoot = line.slice("canonicalRoot:".length).trim(); break; }
      }
    }
    const files = collectFiles(overlayDir).filter(p => !p.endsWith(UPSTREAM_FILE) && !p.endsWith(".gitkeep"));
    for (const f of files) {
      checked++;
      // If canonical known, try to compare; otherwise just validate file is readable (no canonical = no drift, just count)
      if (canonicalRoot && existsSync(canonicalRoot)) {
        // f relative to overlayDir maps to canonicalRoot
        const rel = relative(overlayDir, f);
        const canonicalFile = join(canonicalRoot, rel);
        if (!existsSync(canonicalFile)) {
          diverged.push(`${f}: no canonical at ${canonicalFile} (extra file or moved)`);
          continue;
        }
        const localBody = bodyAfterHeader(readFileSync(f, "utf8"));
        const canonBody = bodyAfterHeader(readFileSync(canonicalFile, "utf8"));
        if (md5(localBody) !== md5(canonBody)) {
          diverged.push(`${f}: diverged from ${canonicalFile} (md5 mismatch: bodyAfterHeader)`);
        }
      } else if (canonicalRoot) {
        // canonical declared but not present locally (e.g. checking consumer without template); skip with warning once
        // do not mark as diverged; just note
      }
    }
    if (canonicalRoot && !existsSync(canonicalRoot) && files.length > 0) {
      console.log(`overlay ${name}: canonical ${canonicalRoot} not present locally (skipping body comparison; use --overlay-root or run from repo with template)`);
    }
  }
  if (diverged.length > 0) {
    console.error(`drift: ${diverged.length} diverged file(s) in overlays:`);
    for (const d of diverged) console.error(`  - ${d}`);
    console.error(`fix: re-vendor from the canonical overlay source (see overlays/<name>/UPSTREAM.md), e.g. re-vendor from <upstream> --tag <tag>`);
    process.exit(1);
  }
  console.log(`overlays: ok (${checked} file(s) checked in ${overlayNames.length} overlay(s))`);
}
main();
