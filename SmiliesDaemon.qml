import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Modals.Common
import qs.Modules.Plugins
import qs.Services

PluginComponent {
    id: root

    layerNamespacePlugin: "linux-smilies"

    // ── Settings ───────────────────────────────────────────────────────────────
    readonly property int gridColumns: Math.max(7, Math.min(12, parseInt(pluginData.columns) || 9))
    readonly property int maxRecentCount: Math.max(7, Math.min(36, parseInt(pluginData.maxRecent) || 18))
    readonly property bool restoreClipboard: pluginData.restoreClipboard !== undefined ? !!pluginData.restoreClipboard : true
    readonly property int clearNonce: parseInt(pluginData.clearHistoryNonce) || 0

    // ── Catalog & History State ────────────────────────────────────────────────
    property var categories: []
    property var allEmojis: []
    property var emojiByChar: ({})
    property var recentChars: []
    property var sessionRecentItems: []
    property bool catalogLoaded: false
    property string statusFlash: ""

    readonly property string insertScriptPath: {
        if (pluginService && pluginId) {
            const dir = pluginService.getPluginPath(pluginId);
            if (dir)
                return dir + "/services/insert-emoji.py";
        }
        return Qt.resolvedUrl("./services/insert-emoji.py").toString().replace(/^file:\/\//, "");
    }

    onClearNonceChanged: {
        if (clearNonce > 0)
            clearRecentHistory(false);
    }

    Component.onCompleted: {
        loadRecentFromState();
    }

    onPluginServiceChanged: loadRecentFromState()
    onPluginIdChanged: loadRecentFromState()
    onMaxRecentCountChanged: refreshSessionRecent()

    FileView {
        id: catalogFile
        path: Qt.resolvedUrl("./data/emojis.json")
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                root.categories = parsed.categories || [];
                const list = parsed.emojis || [];
                const map = {};
                for (let i = 0; i < list.length; i++) {
                    map[list[i].e] = list[i];
                }
                root.emojiByChar = map;
                root.allEmojis = list;
                root.catalogLoaded = true;
                root.refreshSessionRecent();
            } catch (err) {
                console.error("linuxSmilies: Failed to parse emojis.json:", err);
            }
        }
    }

    function loadRecentFromState() {
        if (!pluginService || !pluginId)
            return;
        const saved = pluginService.loadPluginState(pluginId, "recent", []);
        if (Array.isArray(saved)) {
            recentChars = saved;
            refreshSessionRecent();
        }
    }

    function refreshSessionRecent() {
        const items = [];
        const map = emojiByChar || {};
        const limit = maxRecentCount;
        for (let i = 0; i < recentChars.length && items.length < limit; i++) {
            const ch = recentChars[i];
            if (map[ch]) {
                items.push(map[ch]);
            } else if (ch) {
                items.push({ e: ch, n: ch, c: 0, s: ch });
            }
        }
        sessionRecentItems = items;
    }

    function recordRecent(emojiChar, updateVisualListNow) {
        if (!emojiChar)
            return;
        const filtered = recentChars.filter(ch => ch !== emojiChar);
        filtered.unshift(emojiChar);
        if (filtered.length > 60)
            filtered.length = 60;
        recentChars = filtered;
        if (pluginService && pluginId)
            pluginService.savePluginState(pluginId, "recent", filtered);
        if (updateVisualListNow)
            refreshSessionRecent();
    }

    function clearRecentHistory(showNotification) {
        recentChars = [];
        sessionRecentItems = [];
        if (pluginService && pluginId)
            pluginService.savePluginState(pluginId, "recent", []);
        if (showNotification && typeof ToastService !== "undefined")
            ToastService.showInfo("Cleared smiley history");
    }

    function searchEmojis(query, categoryId) {
        const list = allEmojis || [];
        const trimmed = (query || "").trim().toLowerCase();
        if (trimmed.length === 0) {
            if (categoryId < 0)
                return list;
            return list.filter(item => item.c === categoryId);
        }

        const terms = trimmed.split(/\s+/).filter(Boolean);
        if (terms.length === 0)
            return list;

        const firstTerm = terms[0];
        const recentIndexMap = {};
        for (let r = 0; r < recentChars.length; r++) {
            recentIndexMap[recentChars[r]] = r;
        }

        const scored = [];
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            const hay = item.s;
            let allMatch = true;
            for (let t = 0; t < terms.length; t++) {
                if (hay.indexOf(terms[t]) === -1) {
                    allMatch = false;
                    break;
                }
            }
            if (!allMatch)
                continue;

            const enLower = (item.n || "").toLowerCase();
            const deLower = (item.d || "").toLowerCase();
            let tier = 4;
            if (enLower === trimmed || deLower === trimmed || item.e === trimmed) {
                tier = 0;
            } else if (enLower.indexOf(trimmed) === 0 || (deLower && deLower.indexOf(trimmed) === 0)) {
                tier = 1;
            } else if (hay.indexOf(" " + firstTerm) !== -1 || hay.indexOf(firstTerm) === 0) {
                tier = 2;
            }

            const recIdx = recentIndexMap[item.e];
            const recentBonus = recIdx !== undefined ? Math.max(1, 100 - recIdx) : 0;
            scored.push({
                item: item,
                score: tier * 1000 - recentBonus * 8 + Math.min(enLower.length, 60),
                idx: i
            });
        }

        scored.sort((a, b) => (a.score !== b.score) ? (a.score - b.score) : (a.idx - b.idx));
        const results = new Array(scored.length);
        for (let s = 0; s < scored.length; s++)
            results[s] = scored[s].item;
        return results;
    }

    // ── Insertion & Clipboard Actions ──────────────────────────────────────────
    Timer {
        id: flashResetTimer
        interval: 1600
        repeat: false
        onTriggered: root.statusFlash = ""
    }

    Component {
        id: insertProcessComponent

        Process {
            id: proc
            property string emojiChar: ""
            property bool keepModalOpen: false
            property bool copyOnly: false
            property string outputText: ""

            stdout: StdioCollector {
                onStreamFinished: proc.outputText = text.trim()
            }

            onExited: exitCode => {
                if (proc.keepModalOpen && smiliesModal.shouldBeVisible) {
                    smiliesModal.shouldHaveFocus = Qt.binding(() => smiliesModal.shouldBeVisible);
                    Qt.callLater(() => {
                        smiliesModal.modalFocusScope.forceActiveFocus();
                        smiliesModal.contentLoader?.item?.focusSearch();
                    });
                }

                if (proc.copyOnly || proc.outputText === "copied") {
                    if (typeof ToastService !== "undefined")
                        ToastService.showInfo("Copied " + proc.emojiChar + " to clipboard");
                }
                proc.destroy();
            }
        }
    }

    function triggerEmoji(emojiChar, keepOpen, copyOnly) {
        if (!emojiChar)
            return;

        // Avoid shifting tiles under the cursor while Shift-clicking multiple smilies
        recordRecent(emojiChar, !keepOpen);

        const cmd = ["python3", root.insertScriptPath];
        if (copyOnly) {
            cmd.push("--copy-only");
        } else {
            if (!root.restoreClipboard)
                cmd.push("--no-restore");
            cmd.push("--delay-ms", keepOpen ? "55" : "65");
        }
        cmd.push(emojiChar);

        if (keepOpen && !copyOnly) {
            root.statusFlash = "Inserted " + emojiChar;
            flashResetTimer.restart();
            // Release keyboard grab briefly so Wayland delivers selection paste to target app
            smiliesModal.shouldHaveFocus = false;
        } else {
            root.statusFlash = "";
            smiliesModal.instantHide();
        }

        const runner = insertProcessComponent.createObject(root, {
            command: cmd,
            emojiChar: emojiChar,
            keepModalOpen: keepOpen && !copyOnly,
            copyOnly: copyOnly
        });
        runner.running = true;
    }

    // ── Modal Surface ──────────────────────────────────────────────────────────
    DModal {
        id: smiliesModal

        layerNamespace: "dms:smilies"
        visible: false
        keepContentLoaded: true
        modalWidth: Math.min(root.gridColumns * 46 + Theme.spacingL * 2 + 6, screenWidth - Theme.spacingXL * 2)
        modalHeight: Math.min(540, screenHeight - Theme.spacingXL * 2)
        backgroundColor: Theme.floatingWindowSurface
        enableShadow: true
        closeOnEscapeKey: true
        closeOnBackgroundClick: true

        function show() {
            root.statusFlash = "";
            root.refreshSessionRecent();
            shouldHaveFocus = Qt.binding(() => smiliesModal.shouldBeVisible);
            open();
            Qt.callLater(() => {
                if (contentLoader.item) {
                    contentLoader.item.resetForOpen();
                }
            });
        }

        function hide() {
            contentLoader.item?.releaseFocus();
            Qt.callLater(() => smiliesModal.close());
        }

        function instantHide() {
            contentLoader.item?.releaseFocus();
            smiliesModal.instantClose();
        }

        function toggleModal() {
            if (shouldBeVisible)
                hide();
            else
                show();
        }

        onBackgroundClicked: hide()
        onDialogClosed: {
            root.statusFlash = "";
            root.refreshSessionRecent();
        }

        content: Component {
            SmiliesContent {
                anchors.fill: parent
                daemon: root
                onCloseRequested: smiliesModal.hide()
                onPickRequested: (emojiChar, keepOpen, copyOnly) => root.triggerEmoji(emojiChar, keepOpen, copyOnly)
            }
        }
    }

    // ── IPC Handler (`dms ipc call smilies toggle`) ────────────────────────────
    IpcHandler {
        target: "smilies"

        function toggle(): string {
            smiliesModal.toggleModal();
            return smiliesModal.shouldBeVisible ? "SMILIES_OPENED" : "SMILIES_CLOSED";
        }

        function open(): string {
            smiliesModal.show();
            return "SMILIES_OPENED";
        }

        function close(): string {
            smiliesModal.hide();
            return "SMILIES_CLOSED";
        }

        function clearHistory(): string {
            root.clearRecentHistory(true);
            return "SMILIES_HISTORY_CLEARED";
        }
    }
}
