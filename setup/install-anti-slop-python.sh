#!/usr/bin/env bash
# install-anti-slop-python.sh
# Vendors the neutral anti-slop-python policy + skill into a Python project.
# anti-slop-python is vendored from GitHub release tags, not depended upon.
#
# Run from the root of the project that should receive the policy:
#   install-anti-slop-python.sh [dest-dir] [--tag v0.1.0] [--force] [--local]
#
# dest-dir defaults to tools/anti-slop-python.
#
# Neutral by construction: generic evidence policy only — no product/vendor
# branding. The project's own ruff config always wins over the shipped default.

set -euo pipefail

REPO="kylebrodeur/anti-slop-kit"
DEFAULT_TAG="v0.1.0"
TAG="$DEFAULT_TAG"
DEST="tools/anti-slop-python"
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
    -*) echo "usage: install-anti-slop-python.sh [dest-dir] [--tag vX.Y.Z] [--force] [--local]" >&2; exit 1 ;;
    *) DEST="$1" ;;
  esac
  shift
done

PROJECT_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DEST="$PROJECT_ROOT/.claude/skills/anti-slop-python"

if [[ -e "$DEST" && "$FORCE" -ne 1 ]]; then
  echo "❌  $DEST already exists. Review the diff, then re-run with --force to overwrite." >&2
  exit 1
fi

if [[ "$USE_LOCAL" -eq 1 ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  SOURCE_ROOT="$(dirname "$SCRIPT_DIR")"
  echo "⚠️   Using local uncommitted source from $SOURCE_ROOT (--local override)"
  SOURCE_LABEL="local checkout, uncommitted, not a release (--local)"
else
  WORK="$(mktemp -d)"
  trap 'rm -rf "$WORK"' EXIT
  echo "⬇️   Fetching $REPO at tag $TAG from GitHub..."
  git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$TAG" \
    "https://github.com/$REPO.git" "$WORK/src" \
    || { echo "❌  Could not clone $REPO at tag $TAG" >&2; exit 1; }
  SOURCE_ROOT="$WORK/src"
  SOURCE_LABEL="tag $TAG"
fi

POLICY_SRC="$SOURCE_ROOT/anti-slop-python"
SKILL_SRC="$SOURCE_ROOT/skills/anti-slop-python/SKILL.md"

if [[ ! -d "$POLICY_SRC" ]]; then
  echo "❌  No policy source at $POLICY_SRC: is tag $TAG complete?" >&2
  exit 1
fi

echo "📦  Vendoring anti-slop-python -> $DEST"
mkdir -p "$DEST"
cp -R "$POLICY_SRC/." "$DEST/"

# Write upstream provenance record
cat > "$DEST/UPSTREAM.md" <<EOF
# anti-slop-python, vendored

| What | Where |
|---|---|
| canonical repo | https://github.com/$REPO |
| source | $SOURCE_LABEL |
| vendored date | $(date -u +"%Y-%m-%dT%H:%M:%SZ") |

Vendored via install-anti-slop-python.sh. Update by re-running with a newer --tag.
EOF

echo "🧠  Installing anti-slop-python skill -> $SKILL_DEST/SKILL.md"
mkdir -p "$SKILL_DEST"
cp "$SKILL_SRC" "$SKILL_DEST/SKILL.md"

if [[ -f "ruff.toml" || -f ".ruff.toml" ]] || grep -q "\[tool.ruff" pyproject.toml 2>/dev/null; then
  echo "ℹ️   Existing Ruff config found: NOT overwriting."
  echo "    Merge the [lint] table from $DEST/config/ruff.toml into your Ruff config."
  echo "    (Your config wins; the shipped default only fills gaps.)"
else
  echo "📋  No Ruff config found: copy $DEST/config/ruff.toml to the repo root."
fi

cat <<EOF

✅  Policy vendored from $REPO, source: $SOURCE_LABEL. Remaining manual steps:
    1. dev deps:  uv add --dev ruff ast-grep-cli   # or pin versions in pyproject
    2. pre-commit: merge $DEST/pre-commit-fragment.yaml into .pre-commit-config.yaml
    3. CI: add the two lanes as a step:
         uv run ruff check
         ast-grep scan --config $DEST/ast-grep/sgconfig.yml --json \\
           | python3 $DEST/ast-grep/filter_safety.py
    4. (optional) ty strict config: $DEST/config/ty.toml

    Run it once; findings in owned source are expected on first run.
    Do NOT suppress rules or add casts just to make lint pass.
EOF
