#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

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

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[dry-run] Roblox catalog built (manifest.json, llms.txt). No public S3/CloudFront deployment target configured yet."
  exit 0
fi

echo "No public site deployment target configured for SimiaCryptus/Roblox yet; catalog build completed cleanly."
exit 0
