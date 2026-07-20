# Switcharoo

An fzf-based Herdr navigator that stops at tab level and also discovers Git worktrees.

Rows include:

- every live workspace
- every live tab, grouped visually under its workspace
- unopened Git worktrees belonging to repositories represented by live workspaces

Selecting a workspace focuses its active tab; selecting a tab focuses that tab; selecting an unopened worktree opens it as a Herdr workspace.

## Requirements

- Herdr >= 0.7.0
- `fzf`
- `jq`
- `git`

## Install locally

```sh
herdr plugin link ~/.config/herdr/plugins-local/switcharoo
```

Example keybinding:

```toml
[[keys.command]]
key = "prefix+w"
type = "plugin_action"
command = "switcharoo.open"
description = "goto workspace, tab, or worktree"
```

Disable the built-in binding when reusing its key:

```toml
[keys]
goto = ""
```
