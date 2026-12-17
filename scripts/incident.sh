#!/usr/bin/env bash
# Keep exactly one open `incident` issue (decision: market_engine incident).
#   scripts/incident.sh false "<what failed>"  -> open the issue, or comment on it
#   scripts/incident.sh true  "<what is ok>"   -> close the open issue(s), but only if
#                                                 GENERATED_AT_MS is after their last failure
# Needs GH_TOKEN, GH_REPO and RUN_URL in the environment; GENERATED_AT_MS (from
# `market_engine check --github-output`) is optional and only used to close.
set -euo pipefail

healthy="$1"
what="$2"
open_file="$(mktemp)"
decision_file="$(mktemp)"
trap 'rm -f "$open_file" "$decision_file"' EXIT

has_incident_label() {
  local labels
  labels="$(gh label list --limit 1000 --json name --jq '.[].name')"
  [[ $'\n'"$labels"$'\n' == *$'\n'incident$'\n'* ]]
}

extra=()
if [ -n "${GENERATED_AT_MS:-}" ]; then extra+=(--generated-at-ms "$GENERATED_AT_MS"); fi

gh issue list --label incident --state open --json number,createdAt,updatedAt --limit 100 > "$open_file"
python -m market_engine incident --healthy "$healthy" --open-issues "$open_file" "${extra[@]}" > "$decision_file"
decision="$(cat "$decision_file")"
read -r action targets <<< "$decision"

case "$action" in
  open)
    if ! has_incident_label; then
      # Another run may create it at the same moment: accept that, fail otherwise.
      if ! gh label create incident --color B60205 \
          --description "Publish pipeline or published data is broken"; then
        if ! has_incident_label; then
          echo "::error::cannot create the incident label"
          exit 1
        fi
      fi
    fi
    gh issue create --label incident \
      --title "Incident: publish pipeline or published data is broken" \
      --body "$(printf '%s\n\nRun: %s\n\nThis issue is closed automatically once the health check sees fresh, correctly signed data generated after the last failure.' "$what" "$RUN_URL")"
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
    echo "Nothing to do (no open incident, or no data newer than its last failure yet)."
    ;;
  *)
    echo "::error::unexpected incident decision: $decision"
    exit 1
    ;;
esac
