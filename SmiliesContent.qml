pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Widgets

Item {
    id: contentRoot

    required property var daemon

    signal closeRequested
    signal pickRequested(string emojiChar, bool keepOpen, bool copyOnly)

    property string searchQuery: ""
    property int selectedCategory: -1
    property string activeSection: "main" // "recent" | "main"
    property int selectedIndex: 0
    property var hoveredItem: null
    property bool navigatingGrid: false

    readonly property int cols: daemon ? daemon.gridColumns : 9
    readonly property real cellSize: Math.max(36, Math.floor((width - Theme.spacingL * 2) / cols))
    readonly property var recentItems: (daemon && searchQuery.trim().length === 0 && selectedCategory === -1) ? (daemon.sessionRecentItems || []) : []
    readonly property bool showRecent: recentItems.length > 0
    readonly property var filteredEmojis: daemon ? daemon.searchEmojis(searchQuery, selectedCategory) : []

    readonly property var activeItem: {
        if (hoveredItem)
            return hoveredItem;
        if (activeSection === "recent" && showRecent) {
            if (selectedIndex >= 0 && selectedIndex < recentItems.length)
                return recentItems[selectedIndex];
        }
        if (filteredEmojis.length > 0) {
            const idx = Math.max(0, Math.min(selectedIndex, filteredEmojis.length - 1));
            return filteredEmojis[idx];
        }
        return null;
    }

    function resetForOpen() {
        searchField.text = "";
        searchQuery = "";
        selectedCategory = -1;
        hoveredItem = null;
        navigatingGrid = false;
        if (recentItems.length > 0) {
            activeSection = "recent";
            selectedIndex = 0;
        } else {
            activeSection = "main";
            selectedIndex = 0;
        }
        mainGrid.positionViewAtBeginning();
        focusSearch();
    }

    function focusSearch() {
        searchField.forceActiveFocus();
    }

    function releaseFocus() {
        searchField.setFocus(false);
    }

    function resetSelectionAfterFilter() {
        hoveredItem = null;
        if (showRecent) {
            activeSection = "recent";
            selectedIndex = 0;
        } else {
            activeSection = "main";
            selectedIndex = 0;
        }
        mainGrid.positionViewAtBeginning();
    }

    function cycleCategory(delta) {
        const cats = daemon ? (daemon.categories || []) : [];
        const ids = [-1];
        for (let i = 0; i < cats.length; i++)
            ids.push(cats[i].id);
        let pos = ids.indexOf(selectedCategory);
        if (pos < 0)
            pos = 0;
        pos = (pos + delta + ids.length) % ids.length;
        if (searchField.text.length > 0)
            searchField.text = "";
        selectedCategory = ids[pos];
        navigatingGrid = false;
        resetSelectionAfterFilter();
    }

    function moveSelectionHorizontal(delta) {
        hoveredItem = null;
        if (activeSection === "recent" && showRecent) {
            const next = selectedIndex + delta;
            if (next >= 0 && next < recentItems.length) {
                selectedIndex = next;
            } else if (next >= recentItems.length && filteredEmojis.length > 0) {
                activeSection = "main";
                selectedIndex = 0;
                mainGrid.revealIndex(0);
            }
            return;
        }

        if (filteredEmojis.length === 0)
            return;
        const nextIdx = selectedIndex + delta;
        if (nextIdx < 0 && showRecent) {
            activeSection = "recent";
            selectedIndex = recentItems.length - 1;
            return;
        }
        selectedIndex = Math.max(0, Math.min(filteredEmojis.length - 1, nextIdx));
        mainGrid.revealIndex(selectedIndex);
    }

    function moveSelectionVertical(rowDelta) {
        hoveredItem = null;
        navigatingGrid = true;

        if (activeSection === "recent" && showRecent) {
            const next = selectedIndex + rowDelta * cols;
            if (rowDelta > 0) {
                if (next < recentItems.length) {
                    selectedIndex = next;
                } else if (filteredEmojis.length > 0) {
                    const col = selectedIndex % cols;
                    activeSection = "main";
                    selectedIndex = Math.min(col, filteredEmojis.length - 1);
                    mainGrid.revealIndex(selectedIndex);
                }
            } else if (next >= 0) {
                selectedIndex = next;
            }
            return;
        }

        if (filteredEmojis.length === 0)
            return;

        const nextMain = selectedIndex + rowDelta * cols;
        if (rowDelta < 0 && nextMain < 0) {
            if (showRecent) {
                const col = selectedIndex % cols;
                const lastRowStart = Math.floor((recentItems.length - 1) / cols) * cols;
                activeSection = "recent";
                selectedIndex = Math.min(lastRowStart + col, recentItems.length - 1);
            }
            return;
        }

        if (rowDelta > 0 && nextMain >= filteredEmojis.length) {
            const currentRow = Math.floor(selectedIndex / cols);
            const lastRow = Math.floor((filteredEmojis.length - 1) / cols);
            if (currentRow < lastRow) {
                selectedIndex = filteredEmojis.length - 1;
                mainGrid.revealIndex(selectedIndex);
            }
            return;
        }

        selectedIndex = Math.max(0, Math.min(filteredEmojis.length - 1, nextMain));
        mainGrid.revealIndex(selectedIndex);
    }

    function activateCurrent(keepOpen, copyOnly) {
        let target = null;
        if (activeSection === "recent" && showRecent && selectedIndex >= 0 && selectedIndex < recentItems.length) {
            target = recentItems[selectedIndex];
        } else if (filteredEmojis.length > 0) {
            const idx = Math.max(0, Math.min(selectedIndex, filteredEmojis.length - 1));
            target = filteredEmojis[idx];
        }
        if (target && target.e)
            contentRoot.pickRequested(target.e, keepOpen, copyOnly);
    }

    Item {
        id: keyController

        Keys.onPressed: event => {
            const mods = event.modifiers;
            const shifted = (mods & Qt.ShiftModifier) !== 0;
            const ctrl = (mods & Qt.ControlModifier) !== 0;
            const alt = (mods & Qt.AltModifier) !== 0;

            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                contentRoot.activateCurrent(shifted, false);
                event.accepted = true;
                return;
            }

            if (ctrl && event.key === Qt.Key_C && searchField.text.length === 0) {
                contentRoot.activateCurrent(false, true);
                event.accepted = true;
                return;
            }

            if (ctrl && shifted && event.key === Qt.Key_C) {
                contentRoot.activateCurrent(false, true);
                event.accepted = true;
                return;
            }

            if (alt && event.key >= Qt.Key_1 && event.key <= Qt.Key_9 && contentRoot.showRecent) {
                const rIdx = event.key - Qt.Key_1;
                if (rIdx < contentRoot.recentItems.length) {
                    contentRoot.pickRequested(contentRoot.recentItems[rIdx].e, shifted, false);
                    event.accepted = true;
                    return;
                }
            }

            if (event.key === Qt.Key_Tab) {
                contentRoot.cycleCategory(shifted ? -1 : 1);
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Backtab) {
                contentRoot.cycleCategory(-1);
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Down) {
                contentRoot.moveSelectionVertical(1);
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Up) {
                contentRoot.moveSelectionVertical(-1);
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_PageDown) {
                contentRoot.moveSelectionVertical(5);
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_PageUp) {
                contentRoot.moveSelectionVertical(-5);
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Left && !ctrl && !alt && !shifted) {
                if (searchField.text.length === 0 || contentRoot.navigatingGrid) {
                    contentRoot.moveSelectionHorizontal(-1);
                    event.accepted = true;
                    return;
                }
            }

            if (event.key === Qt.Key_Right && !ctrl && !alt && !shifted) {
                if (searchField.text.length === 0 || contentRoot.navigatingGrid) {
                    contentRoot.moveSelectionHorizontal(1);
                    event.accepted = true;
                    return;
                }
            }
        }
    }

    Column {
        id: mainLayout
        anchors.fill: parent
        anchors.margins: Theme.spacingL
        spacing: Theme.spacingS

        // ── Search Row ─────────────────────────────────────────────────────────
        Item {
            id: searchBarRow
            width: parent.width
            height: searchField.height

            DSearchField {
                id: searchField
                anchors.left: parent.left
                anchors.right: closeBtn.left
                anchors.rightMargin: Theme.spacingS
                placeholderText: "Search smilies… (English / Deutsch)"
                leftIconName: "mood"
                ignoreUpDownKeys: true
                ignoreTabKeys: true
                ignoreLeftRightKeys: text.length === 0 || contentRoot.navigatingGrid
                keyForwardTargets: [keyController]

                onTextChanged: {
                    contentRoot.searchQuery = text;
                    contentRoot.navigatingGrid = false;
                    contentRoot.resetSelectionAfterFilter();
                }
            }

            DActionButton {
                id: closeBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                iconName: "close"
                tooltipText: "Close (Esc)"
                onClicked: contentRoot.closeRequested()
            }
        }

        // ── Category Strip (hidden during active text search) ──────────────────
        Row {
            id: categoryRow
            width: parent.width
            visible: contentRoot.searchQuery.trim().length === 0
            spacing: Math.max(2, Math.floor((width - 10 * 34) / 9))

            Repeater {
                model: {
                    const cats = contentRoot.daemon ? (contentRoot.daemon.categories || []) : [];
                    return [{ id: -1, name: "All", icon: "apps" }].concat(cats);
                }

                delegate: StyledRect {
                    id: catPill
                    required property var modelData

                    readonly property bool isCurrent: contentRoot.selectedCategory === modelData.id

                    width: 34
                    height: 30
                    radius: Theme.cornerRadius
                    color: isCurrent ? Theme.selectedContainer : (catMouse.containsMouse ? Theme.chipSurface : "transparent")
                    border.width: 0

                    DIcon {
                        anchors.centerIn: parent
                        name: catPill.modelData.icon
                        size: Theme.iconSize - 2
                        filled: catPill.isCurrent
                        color: catPill.isCurrent ? Theme.onSelectedContainer : Theme.onSurfaceVariant
                    }

                    MouseArea {
                        id: catMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            contentRoot.selectedCategory = catPill.modelData.id;
                            contentRoot.navigatingGrid = false;
                            contentRoot.resetSelectionAfterFilter();
                            contentRoot.focusSearch();
                        }
                    }
                }
            }
        }

        // ── Recently Used Strip ────────────────────────────────────────────────
        Column {
            id: recentSection
            width: parent.width
            visible: contentRoot.showRecent
            spacing: Theme.spacingXS

            Row {
                width: parent.width
                spacing: Theme.spacingXS

                DIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "history"
                    size: 14
                    color: Theme.surfaceVariantText
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Recently Used"
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Theme.fontWeightMedium
                    color: Theme.surfaceVariantText
                }
            }

            Grid {
                id: recentGrid
                width: parent.width
                columns: contentRoot.cols
                spacing: 0

                Repeater {
                    model: contentRoot.recentItems

                    delegate: Item {
                        id: recentCell
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: contentRoot.activeSection === "recent" && contentRoot.selectedIndex === index

                        width: contentRoot.cellSize
                        height: contentRoot.cellSize

                        StyledRect {
                            anchors.fill: parent
                            anchors.margins: 2
                            radius: Theme.cornerRadius
                            color: recentCell.isSelected ? Theme.selectedContainer : (recentMouse.containsMouse ? Theme.chipSurface : "transparent")
                            border.width: recentCell.isSelected ? 1.5 : 0
                            border.color: recentCell.isSelected ? Theme.primary : "transparent"

                            DRipple {
                                id: recentRipple
                                rippleColor: Theme.onSurface
                                cornerRadius: Theme.cornerRadius
                            }

                            StyledText {
                                anchors.centerIn: parent
                                text: recentCell.modelData.e
                                font.family: "Noto Color Emoji"
                                font.pixelSize: Math.round(contentRoot.cellSize * 0.56)
                            }
                        }

                        MouseArea {
                            id: recentMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor

                            onEntered: contentRoot.hoveredItem = recentCell.modelData
                            onExited: {
                                if (contentRoot.hoveredItem === recentCell.modelData)
                                    contentRoot.hoveredItem = null;
                            }
                            onPressed: mouse => recentRipple.trigger(mouse.x, mouse.y)
                            onClicked: mouse => {
                                contentRoot.activeSection = "recent";
                                contentRoot.selectedIndex = recentCell.index;
                                const copyOnly = mouse.button === Qt.RightButton;
                                const keepOpen = (mouse.modifiers & Qt.ShiftModifier) !== 0 || mouse.button === Qt.MiddleButton;
                                contentRoot.pickRequested(recentCell.modelData.e, keepOpen, copyOnly);
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.outlineVariant
                opacity: 0.5
            }
        }

        // ── Main Emoji Grid ────────────────────────────────────────────────────
        Item {
            id: gridContainer
            width: parent.width
            height: Math.max(120, mainLayout.height
                - searchBarRow.height
                - (categoryRow.visible ? categoryRow.height + mainLayout.spacing : 0)
                - (recentSection.visible ? recentSection.height + mainLayout.spacing : 0)
                - footerBar.height
                - mainLayout.spacing * 2)

            DGridView {
                id: mainGrid
                anchors.fill: parent
                clip: true
                cellWidth: contentRoot.cellSize
                cellHeight: contentRoot.cellSize
                cacheBuffer: contentRoot.cellSize * 6
                model: contentRoot.filteredEmojis

                delegate: Item {
                    id: emojiCell
                    required property var modelData
                    required property int index

                    readonly property bool isSelected: contentRoot.activeSection === "main" && contentRoot.selectedIndex === index

                    width: contentRoot.cellSize
                    height: contentRoot.cellSize

                    StyledRect {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: Theme.cornerRadius
                        color: emojiCell.isSelected ? Theme.selectedContainer : (cellMouse.containsMouse ? Theme.chipSurface : "transparent")
                        border.width: emojiCell.isSelected ? 1.5 : 0
                        border.color: emojiCell.isSelected ? Theme.primary : "transparent"

                        DRipple {
                            id: cellRipple
                            rippleColor: Theme.onSurface
                            cornerRadius: Theme.cornerRadius
                        }

                        StyledText {
                            anchors.centerIn: parent
                            text: emojiCell.modelData.e
                            font.family: "Noto Color Emoji"
                            font.pixelSize: Math.round(contentRoot.cellSize * 0.56)
                        }
                    }

                    MouseArea {
                        id: cellMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor

                        onEntered: contentRoot.hoveredItem = emojiCell.modelData
                        onExited: {
                            if (contentRoot.hoveredItem === emojiCell.modelData)
                                contentRoot.hoveredItem = null;
                        }
                        onPressed: mouse => cellRipple.trigger(mouse.x, mouse.y)
                        onClicked: mouse => {
                            contentRoot.activeSection = "main";
                            contentRoot.selectedIndex = emojiCell.index;
                            const copyOnly = mouse.button === Qt.RightButton;
                            const keepOpen = (mouse.modifiers & Qt.ShiftModifier) !== 0 || mouse.button === Qt.MiddleButton;
                            contentRoot.pickRequested(emojiCell.modelData.e, keepOpen, copyOnly);
                        }
                    }
                }
            }

            // Empty search state
            Column {
                anchors.centerIn: parent
                visible: contentRoot.filteredEmojis.length === 0
                spacing: Theme.spacingXS

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "🫠"
                    font.family: "Noto Color Emoji"
                    font.pixelSize: 32
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No matching smilies"
                    font.pixelSize: Theme.fontSizeMedium
                    color: Theme.surfaceVariantText
                }
            }
        }

        // ── Minimalist Footer (Selected Emoji Name + Shortcut Hints) ───────────
        StyledRect {
            id: footerBar
            width: parent.width
            height: 34
            radius: Theme.cornerRadius
            color: Theme.cardSurface
            border.width: 0

            Row {
                id: previewRow
                anchors.left: parent.left
                anchors.leftMargin: Theme.spacingM
                anchors.right: hintText.left
                anchors.rightMargin: Theme.spacingS
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingS
                clip: true

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: contentRoot.activeItem ? contentRoot.activeItem.e : "🙂"
                    font.family: "Noto Color Emoji"
                    font.pixelSize: 18
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(40, previewRow.width - 30)
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSizeSmall
                    color: (contentRoot.daemon && contentRoot.daemon.statusFlash !== "") ? Theme.primary : Theme.surfaceText
                    text: {
                        if (contentRoot.daemon && contentRoot.daemon.statusFlash !== "")
                            return contentRoot.daemon.statusFlash;
                        const it = contentRoot.activeItem;
                        if (!it)
                            return "";
                        if (it.d && it.d !== it.n)
                            return it.n + " · " + it.d;
                        return it.n || "";
                    }
                }
            }

            StyledText {
                id: hintText
                anchors.right: parent.right
                anchors.rightMargin: Theme.spacingM
                anchors.verticalCenter: parent.verticalCenter
                text: "↵ Insert  ⇧↵ Multi  RMB Copy"
                font.pixelSize: Theme.fontSizeSmall - 1
                color: Theme.surfaceVariantText
            }
        }
    }
}
