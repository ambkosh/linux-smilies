# Linux Smilies (`linuxSmilies`)

Native **Dux Modular Shell (DMS / Quickshell)** smiley & emoji picker popup for Hyprland/Wayland, inspired by `Win + .` with a native keyboard-first Linux workflow.

## Features

- **0ms Native DMS Modal**: Runs inside DMS (`DModal` + `Theme`), inheriting your live Material You / Matugen wallpaper theme, blur, animations, and rounded cards.
- **1,914 Unicode CLDR Emojis**: Generated offline from local GTK4 CLDR resources with **English + German** names/keywords and Slack/GitHub shortcode aliases (`+1`, `tada`, `sob`, `rofl`, `fire`, `rocket`, etc.).
- **Recently Used Strip**: Persisted automatically in DMS plugin state (`~/.local/state/dms/`), navigable seamlessly with arrow keys or `Alt + 1..9`.
- **Insert Everywhere on Wayland**: Uses `wl-copy --sensitive` + `wtype` with automatic Hyprland terminal detection (`Ctrl+Shift+V` in `kitty` / modern terminals, `Ctrl+V` in GUI apps), **restores your previous clipboard** (and avoids clobbering Bitwarden secrets), and keeps DMS's `Super + V` clipboard history clean.

## Controls

| Input | Action |
| --- | --- |
| `Super + .` | Toggle smiley picker (`dms ipc call smilies toggle`) |
| Type anything | Instant bilingual search across all 1,914 smilies |
| `↑` `↓` `←` `→` | 2D grid navigation across Recently Used & main grid |
| `Enter` / `Left Click` | Insert into focused window and close |
| `Shift + Enter` / `Shift + Click` / `Middle Click` | Insert multiple smilies **without closing** |
| `Right Click` / `Ctrl + C` (empty query) | Copy smiley to clipboard & close |
| `Tab` / `Shift + Tab` | Cycle emoji categories |
| `Alt + 1..9` | Quick-insert from Recently Used `#1..#9` |
| `Esc` / Click outside | Close picker |

## Installation & Hyprland Keybind

Symlink into DMS plugins and enable:

```bash
./scripts/install.sh
dms restart
dms ipc call plugins enable linuxSmilies
```

Hyprlua binding (in `~/.local/share/chezmoi/dot_config/hypr/binds.lua.tmpl`):

```lua
hl.bind(mainMod .. " + period", hl.dsp.exec_cmd("dms ipc call smilies toggle"),
    { description = "Linux Smilies: Toggle emoji picker" })
```

Regenerate emoji catalog anytime from local GTK4 CLDR resources:

```bash
./scripts/generate_emojis.py
```
