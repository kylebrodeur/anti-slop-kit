#!/usr/bin/env bash
# install-anti-slop.sh
# Vendors the neutral anti-slop Oxlint plugin + guidance skill into a project.
# anti-slop is vendored from GitHub release tags, not an npm dependency.
#
# Run from the root of the project that should receive the plugin:
#   install-anti-slop.sh [dest-dir] [--tag v0.2.0] [--force] [--local]
#
# dest-dir defaults to tools/oxlint/anti-slop (pass another relative path when
# the repo has an established tooling layout).
#
# Neutral by construction: only the generic anti-slop/* rules are copied — no
# product groups or branding. Consumers add their own owned group separately.

set -euo pipefail

# Oxlint baseline — keep both packages in lockstep. Bump here when the plugin
# source is refreshed from upstream (see anti-slop/README.md).
OXLINT_VERSION="1.85.0"
PLUGINS_VERSION="1.80.0"

REPO="kylebrodeur/anti-slop-kit"
DEFAULT_TAG="v0.3.0"
TAG="$DEFAULT_TAG"
DEST="tools/oxlint/anti-slop"
FORCE=0
USE_LOCAL=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --force) FORCE=1 ;;
    --local) USE_LOCAL=1 ;;
    --tag)
      [ "$#" -ge 2 ] || { echo "❌  --tag needs a value, for example --tag v0.1.0" >&2; exit 1; }
      TAG="$2"; shift ;;
    --tag=*) TAG="${1#--tag=}" ;;
    -*) echo "usage: install-anti-slop.sh [dest-dir] [--tag vX.Y.Z] [--force] [--local]" >&2; exit 1 ;;
    *) DEST="$1" ;;
  esac
  shift
done

PROJECT_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DEST="$PROJECT_ROOT/.claude/skills/anti-slop"

if [[ -e "$DEST" && "$FORCE" -ne 1 ]]; then
  echo "❌  $DEST already exists. Review the diff, then re-run with --force to overwrite." >&2
  echo "    (Compare against the source before clobbering a locally-adapted copy.)" >&2
  exit 1
fi

if [[ "$USE_LOCAL" -eq 1 ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  SOURCE_ROOT="$(dirname "$SCRIPT_DIR")"
  echo "⚠️   Using local uncommitted source from $SOURCE_ROOT (--local override)"
  SOURCE_LABEL="local checkout, uncommitted, not a release (--local)"
  DOCS_URL="$SOURCE_ROOT/anti-slop/README.md"
else
  WORK="$(mktemp -d)"
  trap 'rm -rf "$WORK"' EXIT
  echo "⬇️   Fetching $REPO at tag $TAG from GitHub..."
  git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$TAG" \
    "https://github.com/$REPO.git" "$WORK/src" \
    || { echo "❌  Could not clone $REPO at tag $TAG" >&2; exit 1; }
  SOURCE_ROOT="$WORK/src"
  SOURCE_LABEL="tag $TAG"
  DOCS_URL="https://github.com/$REPO/blob/$TAG/anti-slop/README.md"
fi

PLUGIN_SRC="$SOURCE_ROOT/anti-slop"
SKILL_SRC="$SOURCE_ROOT/skills/anti-slop/SKILL.md"

if [[ ! -f "$PLUGIN_SRC/index.ts" ]]; then
  echo "❌  No plugin source at $PLUGIN_SRC: is tag $TAG complete?" >&2
  exit 1
fi

echo "📦  Vendoring anti-slop plugin -> $DEST"
mkdir -p "$DEST"
cp -R "$PLUGIN_SRC/." "$DEST/"
# The README documents provenance for the copied tree; keep it with the copy.
rm -f "$DEST/README.md" 2>/dev/null || true

# Write upstream provenance record
cat > "$DEST/UPSTREAM.md" <<EOF
# anti-slop Oxlint plugin, vendored

| What | Where |
|---|---|
| canonical repo | https://github.com/$REPO |
| source | $SOURCE_LABEL |
| vendored date | $(date -u +"%Y-%m-%dT%H:%M:%SZ") |

Vendored via install-anti-slop.sh. Update by re-running with a newer --tag.
EOF

# Scaffold overlays/ (consumer-owned, never overwritten on re-vendor)
if [[ ! -d "overlays" ]]; then
  mkdir -p overlays
  : > overlays/.gitkeep
  echo "📁  Scaffolded overlays/ (consumer-owned overlay root; add overlays/<name>/ for owned groups)"
else
  echo "ℹ️   overlays/ already exists: not touching consumer overlays."
fi

if [[ -f "oxlint.config.ts" || -f ".oxlintrc.json" || -f "oxlint.config.js" ]]; then
  echo "ℹ️   Existing Oxlint config found: NOT overwriting."
  echo "    Merge these into it (keep your existing entries):"
  echo "      - jsPlugins: { name: \"anti-slop\", specifier: \"./$DEST/index.ts\" }"
  echo "      - all 15 anti-slop/* rules at \"error\" (see $DOCS_URL)"
  echo "      - ignorePatterns: \"$DEST/**\" plus this repo's agent-tooling dirs"
else
  echo "📋  No Oxlint config found: write one wiring $DEST (see $DOCS_URL)."
fi

echo "🧠  Installing anti-slop guidance skill -> $SKILL_DEST/SKILL.md"
mkdir -p "$SKILL_DEST"
cp "$SKILL_SRC" "$SKILL_DEST/SKILL.md"

echo
echo "✅  Plugin vendored from $REPO, source: $SOURCE_LABEL. Remaining manual steps:"
echo "    1. Install dev deps (keep versions in lockstep):"
echo "         npm add -D oxlint@$OXLINT_VERSION @oxlint/plugins@$PLUGINS_VERSION"
echo "    2. Add a script:  \"lint:anti-slop\": \"oxlint -c oxlint.config.ts src\""
echo "    3. Add this repo's own rule group separately if it has local policy."
echo "    4. Run it. Findings in owned source are expected on first run."
echo
echo "    Do NOT suppress rules or add casts just to make lint pass."
