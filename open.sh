#!/usr/bin/env bash
set -euo pipefail

herdr_bin="${HERDR_BIN_PATH:-herdr}"
current_tab="${HERDR_TAB_ID:-}"
if command -v jq >/dev/null 2>&1 && [ -n "${HERDR_PLUGIN_CONTEXT_JSON:-}" ]; then
  current_tab="$(jq -r '.tab_id // empty' <<<"$HERDR_PLUGIN_CONTEXT_JSON")"
fi

args=(
  plugin pane open
  --plugin "${HERDR_PLUGIN_ID:-switcharoo}"
  --entrypoint picker
  --placement overlay
  --focus
)
[ -z "$current_tab" ] || args+=(--env "GOTO_CURRENT_TAB_ID=$current_tab")
exec "$herdr_bin" "${args[@]}"
