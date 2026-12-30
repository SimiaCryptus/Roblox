#!/usr/bin/env bash
set -euo pipefail

export AWS_PAGER=""
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

BUCKET="${S3_BUCKET:-roblox.cognotik.com}"
CF_DIST_ID="${CLOUDFRONT_DISTRIBUTION_ID_ROBLOX:-${CLOUDFRONT_DISTRIBUTION_ID:-}}"
DRY_RUN=0
RECURSE=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-recurse) RECURSE=0; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help)
      echo "Usage: ./deploy.sh [--no-recurse] [--dry-run]"
      exit 0
      ;;
    *) shift ;;
  esac
done

if [[ "$RECURSE" -eq 1 && -f ".gitmodules" ]]; then
  while IFS= read -r child; do
    [[ -n "$child" && -d "$child" ]] || continue
    if [[ -x "$child/deploy.sh" ]]; then
      echo "==> [$child] ./deploy.sh"
      (cd "$ROOT_DIR/$child" && ./deploy.sh $([[ "$DRY_RUN" -eq 1 ]] && echo "--dry-run" || true))
    fi
  done < <(git config --file .gitmodules --get-regexp '^submodule\..*\.path$' | awk '{print $2}')
fi

./fixup.sh --no-recurse

if [[ -z "$CF_DIST_ID" && -d "$ROOT_DIR/terraform" ]] && command -v terraform >/dev/null 2>&1; then
  CF_DIST_ID="$(terraform -chdir="$ROOT_DIR/terraform" output -raw cloudfront_distribution_id 2>/dev/null || true)"
fi

# Sync only public catalog assets (never private Luau source code from game submodules)
SYNC_ARGS=(
  s3 sync "$ROOT_DIR" "s3://${BUCKET}"
  --delete
  --exclude "*"
  --include "index.html"
  --include "manifest.json"
  --include "llms.txt"
  --include "css/*"
  --include "js/*"
  --include "docs/*"
  --include "*/entry.json"
  --include "*/COGNOTIK.md"
  --include "*/screenshot.png"
  --include "*/logo.svg"
)

if [[ "$DRY_RUN" -eq 1 ]]; then
  SYNC_ARGS+=(--dryrun)
  echo "[dry-run] Target bucket: s3://${BUCKET}"
  echo "[dry-run] CloudFront distribution: ${CF_DIST_ID:-<unresolved; apply terraform/ first>}"
  if command -v aws >/dev/null 2>&1; then
    aws "${SYNC_ARGS[@]}" || echo "[dry-run] aws s3 sync preview skipped (no credentials or bucket not yet created)."
  fi
  exit 0
fi

aws "${SYNC_ARGS[@]}"

if [[ -n "$CF_DIST_ID" ]]; then
  echo "Invalidating CloudFront distribution ${CF_DIST_ID}..."
  aws cloudfront create-invalidation --distribution-id "$CF_DIST_ID" --paths "/*" --no-cli-pager
else
  echo "Note: CLOUDFRONT_DISTRIBUTION_ID_ROBLOX not set and terraform output unavailable; skipping CloudFront invalidation."
fi
