#!/usr/bin/env bash
set -uo pipefail

herdr_bin="${HERDR_BIN_PATH:-herdr}"

fail() {
  printf 'switcharoo: %s\n' "$*" >&2
  printf 'Press any key to close…' >&2
  read -r -n1 _ 2>/dev/null || sleep 2
  exit 1
}

for dependency in fzf jq git; do
  command -v "$dependency" >/dev/null 2>&1 || fail "$dependency is not installed or not on PATH"
done

workspaces_json="$($herdr_bin workspace list 2>/dev/null)" || fail "could not list workspaces"
tabs_json="$($herdr_bin tab list 2>/dev/null)" || fail "could not list tabs"

# Collect each represented repository's worktrees once.
worktrees_json="$({
  jq -r '.result.workspaces[] | select(.worktree != null) | [.workspace_id, .worktree.repo_key] | @tsv' <<<"$workspaces_json" \
    | awk -F '\t' '!seen[$2]++' \
    | while IFS=$'\t' read -r source_workspace _repo_key; do
        "$herdr_bin" worktree list --workspace "$source_workspace" --json 2>/dev/null \
          | jq -c '.result.source.repo_key as $repo_key | .result.worktrees[]? | . + {repo_key: $repo_key}' || true
      done
} | jq -s '.')"

# kind, target, source workspace, rendered tree row, hidden search text.
# A repository's regular workspace is the root; linked/unopened checkouts are
# nested beneath it, and tabs are nested beneath their checkout.
rows="$(jq -rn \
  --argjson ws "$(jq '.result.workspaces' <<<"$workspaces_json")" \
  --argjson tabs "$(jq '.result.tabs' <<<"$tabs_json")" \
  --argjson trees "$worktrees_json" '
  def row($kind; $target; $source; $display; $search):
    [$kind, $target, $source, $display, $search] | @tsv;
  def tabrows($workspace_id; $workspace_label; $worktree_label; $prefix; $has_following):
    [$tabs[] | select(.workspace_id == $workspace_id)] as $matches
    | $matches | to_entries[]
    | .value as $tab
    | (if .key == ($matches | length) - 1 and ($has_following | not) then "└─ " else "├─ " end) as $edge
    | (if $worktree_label == "" then $workspace_label else ($workspace_label + " / " + $worktree_label) end) as $parent
    | row("tab"; $tab.tab_id; $workspace_id;
        ($prefix + $edge + $tab.label + "  [tab]  ‹ " + $parent);
        ($workspace_label + " " + $worktree_label + " " + $tab.label + " tab"));

  $ws[]
  | select((.worktree == null) or (.worktree.is_linked_worktree == false))
  | . as $root
  | row("workspace"; $root.workspace_id; $root.workspace_id;
      ("▾ " + $root.label);
      ($root.label + " workspace")),
    (if $root.worktree == null then
       tabrows($root.workspace_id; $root.label; ""; "  "; false)
     else
       # The main checkout is the workspace itself. Only additional checkouts
       # are represented as worktree children.
       [$trees[] | select(.repo_key == $root.worktree.repo_key and .path != $root.worktree.checkout_path)] as $repo_trees
       | tabrows($root.workspace_id; $root.label; ""; "  "; ($repo_trees | length) > 0),
         ($repo_trees | to_entries[]
          | .value as $tree
          | ($tree.open_workspace_id // "") as $open_id
          | (if .key == ($repo_trees | length) - 1 then "└─ " else "├─ " end) as $edge
          | (if $open_id != "" then "worktree-open" else "worktree" end) as $kind
          | (if $open_id != "" then $open_id else $tree.path end) as $target
          | ($tree.branch // $tree.label) as $tree_label
          | row($kind; $target; $root.workspace_id;
              ("  " + $edge + $tree_label + "  [worktree]  ‹ " + $root.label);
              ($root.label + " " + $tree_label + " " + $tree.path + " worktree")),
            (if $open_id != "" then
               tabrows($open_id; $root.label; $tree_label; "  " + (if .key == ($repo_trees | length) - 1 then "   " else "│  " end) + "  "; false)
             else empty end))
     end)
')"

[ -n "$rows" ] || fail "no navigation targets found"

# fzf's cursor position is one-based. Start on the tab from which the picker
# was opened; normal character input still immediately becomes a fuzzy query.
current_line="$(awk -F '\t' -v tab="${GOTO_CURRENT_TAB_ID:-}" '$1 == "tab" && $2 == tab { print NR; exit }' <<<"$rows")"
start_binding=""
[ -z "$current_line" ] || start_binding="load:pos(${current_line})+offset-middle"

# Ignore the user's global fzf layout/preview options: this picker owns its UI.
choice="$(
  printf '%s\n' "$rows" | FZF_DEFAULT_OPTS= fzf \
    --delimiter=$'\t' \
    --with-nth=4 \
    --prompt='/ search  ' \
    --header='workspaces → worktrees → tabs · ↑↓ navigate · enter switch/open · esc close' \
    --reverse \
    --sync \
    --cycle \
    --no-multi \
    --no-sort \
    --no-preview \
    --bind 'change:first' \
    ${start_binding:+--bind "$start_binding"}
)" || true

[ -n "$choice" ] || exit 0
IFS=$'\t' read -r kind target source_workspace _display _search <<<"$choice"

case "$kind" in
  workspace)     exec "$herdr_bin" workspace focus "$target" ;;
  tab)           exec "$herdr_bin" tab focus "$target" ;;
  worktree-open) exec "$herdr_bin" workspace focus "$target" ;;
  worktree)      exec "$herdr_bin" worktree open --workspace "$source_workspace" --path "$target" --focus --json ;;
  *)             fail "unknown selection type: $kind" ;;
esac
