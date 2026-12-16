#!/usr/bin/env bash
# Keep exactly one open `incident` issue (decision: market_engine incident).
#   scripts/incident.sh false "<what failed>"  -> open the issue, or comment on it
#   scripts/incident.sh true  "<what is ok>"   -> close the open issue(s)
# Needs GH_TOKEN, GH_REPO and RUN_URL in the environment.
set -euo pipefail

healthy="$1"
what="$2"
open_file="$(mktemp)"
decision_file="$(mktemp)"
trap 'rm -f "$open_file" "$decision_file"' EXIT

gh issue list --label incident --state open --json number --limit 100 > "$open_file"
python -m market_engine incident --healthy "$healthy" --open-issues "$open_file" > "$decision_file"
decision="$(cat "$decision_file")"
read -r action targets <<< "$decision"

case "$action" in
  open)
    if ! gh label list --limit 1000 --json name --jq '.[].name' | grep -qx incident; then
      gh label create incident --color B60205 \
        --description "Publish pipeline or published data is broken"
    fi
    gh issue create --label incident \
      --title "Incident: publish pipeline or published data is broken" \
      --body "$(printf '%s\n\nRun: %s\n\nThis issue is closed automatically once the health check sees fresh, correctly signed data.' "$what" "$RUN_URL")"
    ;;
  comment)
    gh issue comment "$targets" --body "$(printf 'Still failing: %s\n\nRun: %s' "$what" "$RUN_URL")"
    ;;
  close)
    for number in $targets; do
      gh issue close "$number" --comment "$(printf 'Recovered: %s\n\nRun: %s' "$what" "$RUN_URL")"
    done
    ;;
  none)
    echo "Healthy and no open incident; nothing to do."
    ;;
  *)
    echo "::error::unexpected incident decision: $decision"
    exit 1
    ;;
esac
