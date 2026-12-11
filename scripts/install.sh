#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/dms/plugins/linuxSmilies"

# DMS's FolderListModel checks that each top-level plugin folder's canonical path
# starts with ~/.config/dms/plugins, so we create a real folder and symlink its contents.
if [ -L "$PLUGIN_DIR" ]; then
    rm "$PLUGIN_DIR"
fi
mkdir -p "$PLUGIN_DIR"

for item in plugin.json SmiliesDaemon.qml SmiliesContent.qml SmiliesSettings.qml data services README.md; do
    ln -sfn "$PROJECT_DIR/$item" "$PLUGIN_DIR/$item"
done

if command -v dms >/dev/null 2>&1; then
    dms ipc call plugin-scan scan >/dev/null 2>&1 || true
    sleep 0.4
    dms ipc call plugins enable linuxSmilies >/dev/null 2>&1 || true
    dms ipc call plugins reload linuxSmilies >/dev/null 2>&1 || true
fi

echo "Installed linuxSmilies into $PLUGIN_DIR (linked to $PROJECT_DIR)"
