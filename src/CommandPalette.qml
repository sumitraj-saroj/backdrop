import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: cmdPalette
    objectName: "commandPalette"
    anchors.centerIn: Overlay.overlay
    width: Math.min(parent ? parent.width - 28 : 580, 580)
    height: Math.min(parent ? parent.height - 40 : 500, 500)
    modal: true
    focus: true
    padding: 0

    property var backendObj: null
    property var soundItems: [] // flattened snapshot from sound model when opened
    property bool rightToLeft: false
    property color backgroundColor: "#1a1b26"
    property color foregroundColor: "#c0caf5"
    property color accentColor: "#7aa2f7"
    property color accentForegroundColor: "#1a1b26"
    property color textMutedColor: "#8b93b8"
    property color panelBgColor: "#16161e"
    property color panelInsetColor: "#202230"
    property color borderColor: "#2c3147"
    property int cornerRadius: 10

    property string query: ""
    property int selectedIndex: 0
    property var filteredCommands: []

    signal openSleepPopup()
    signal openFocusPopup()
    signal openOneShotsPopup()
    signal openBreathingPopup()
    signal openWindowRulesPopup()
    signal openShortcutsPopup()
    signal openImportDialog()
    signal quitRequested()

    Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.45)
    }

    background: Rectangle {
        color: cmdPalette.backgroundColor
        border.width: 1
        border.color: cmdPalette.borderColor
        radius: cmdPalette.cornerRadius
    }

    onOpened: {
        query = ""
        searchInput.text = ""
        rebuildResults()
        searchInput.forceActiveFocus()
    }

    function fuzzyScore(q, text) {
        if (!q || q.length === 0)
            return 1
        const lq = q.toLowerCase()
        const lt = text.toLowerCase()
        const sub = lt.indexOf(lq)
        if (sub === 0) return 100
        if (sub > 0) return 75 - Math.min(20, sub)
        let qi = 0
        let streak = 0
        let score = 10
        for (let ti = 0; ti < lt.length && qi < lq.length; ++ti) {
            if (lt[ti] === lq[qi]) {
                qi++
                streak++
                score += streak * 4
            } else {
                streak = 0
            }
        }
        return qi === lq.length ? score : -1
    }

    function buildCommandList() {
        const cmds = []
        const b = cmdPalette.backendObj
        if (!b) return cmds

        const trimmed = cmdPalette.query.trim()
        if (trimmed.toLowerCase().startsWith("backdrop://")) {
            cmds.push({
                kind: "action",
                title: qsTr("Import mix: %1").arg(trimmed),
                subtitle: qsTr("Mixes"),
                hint: "Enter",
                run: function() { b.importMixString(trimmed) }
            })
        }

        // Sounds (Add / Remove)
        for (let i = 0; i < cmdPalette.soundItems.length; ++i) {
            const s = cmdPalette.soundItems[i]
            cmds.push({
                kind: "sound",
                title: s.active ? qsTr("Remove %1").arg(s.name) : qsTr("Add %1").arg(s.name),
                subtitle: s.categoryLabel || qsTr("Sounds"),
                hint: s.active ? qsTr("Active") : "+",
                run: function() { b.toggleSound(s.soundId) }
            })
        }

        // Scenes (Presets)
        const presets = b.presets || []
        for (let i = 0; i < presets.length; ++i) {
            const p = presets[i]
            cmds.push({
                kind: "scene",
                title: qsTr("Scene: %1").arg(p.name),
                subtitle: qsTr("%Ln layers", "", p.soundCount),
                hint: i < 9 ? ("Ctrl+" + (i + 1)) : "",
                run: function() { b.applyPreset(p.name) }
            })
        }

        // Core Playback & Mix Actions
        cmds.push({
            kind: "action",
            title: b.playing ? qsTr("Pause") : qsTr("Play"),
            subtitle: qsTr("Playback"),
            hint: "Space",
            run: function() { b.togglePlayback() }
        })
        cmds.push({
            kind: "action",
            title: b.muted ? qsTr("Unmute master") : qsTr("Mute master"),
            subtitle: qsTr("Playback"),
            hint: "M",
            run: function() { b.toggleMute() }
        })
        cmds.push({
            kind: "action",
            title: qsTr("Surprise me"),
            subtitle: qsTr("Mixes"),
            hint: "R",
            run: function() { b.surpriseMe() }
        })
        if (b.activeCount > 0) {
            cmds.push({
                kind: "action",
                title: qsTr("Copy mix to clipboard"),
                subtitle: qsTr("Share mix"),
                hint: "",
                run: function() { b.copyMixToClipboard() }
            })
            cmds.push({
                kind: "action",
                title: qsTr("Stop all sounds"),
                subtitle: qsTr("Playback"),
                hint: "X",
                run: function() { b.stopAll() }
            })
        }
        cmds.push({
            kind: "action",
            title: qsTr("Import mix string…"),
            subtitle: qsTr("Share mix"),
            hint: "",
            run: function() { cmdPalette.openImportDialog() }
        })
        cmds.push({
            kind: "action",
            title: qsTr("Add custom sound"),
            subtitle: qsTr("Library"),
            hint: "A",
            run: function() { b.pickCustomSound() }
        })

        // Timers & Focus
        const timerMins = [15, 25, 30, 45, 60]
        for (let t = 0; t < timerMins.length; ++t) {
            const m = timerMins[t]
            cmds.push({
                kind: "timer",
                title: qsTr("Sleep timer: %Ln min", "", m),
                subtitle: qsTr("Sleep timer"),
                hint: "",
                run: function() { b.startSleepTimer(m) }
            })
        }
        if (b.sleepTimerActive) {
            cmds.push({
                kind: "timer",
                title: qsTr("Cancel timer"),
                subtitle: qsTr("Sleep timer"),
                hint: "",
                run: function() { b.cancelSleepTimer() }
            })
        }
        cmds.push({
            kind: "timer",
            title: qsTr("Sleep timer options…"),
            subtitle: qsTr("Sleep timer"),
            hint: "T",
            run: function() { cmdPalette.openSleepPopup() }
        })
        cmds.push({
            kind: "focus",
            title: b.focusActive ? qsTr("Stop focus session") : qsTr("Start focus session"),
            subtitle: qsTr("Focus"),
            hint: "",
            run: function() { b.focusActive ? b.stopFocusSession() : b.startFocusSession() }
        })
        cmds.push({
            kind: "focus",
            title: qsTr("Focus session settings…"),
            subtitle: qsTr("Focus"),
            hint: "O",
            run: function() { cmdPalette.openFocusPopup() }
        })

        // Modes & Settings
        cmds.push({
            kind: "setting",
            title: b.driftMode ? qsTr("Disable Drift mode") : qsTr("Enable Drift mode"),
            subtitle: qsTr("Settings"),
            hint: "",
            run: function() { b.setDriftMode(!b.driftMode) }
        })
        cmds.push({
            kind: "setting",
            title: b.oneShotsEnabled ? qsTr("Disable Random one-shots") : qsTr("Enable Random one-shots"),
            subtitle: qsTr("Settings"),
            hint: "",
            run: function() { b.setOneShotsEnabled(!b.oneShotsEnabled) }
        })
        cmds.push({
            kind: "setting",
            title: qsTr("Configure Random one-shots…"),
            subtitle: qsTr("Settings"),
            hint: "",
            run: function() { cmdPalette.openOneShotsPopup() }
        })
        cmds.push({
            kind: "setting",
            title: b.reduceMotion ? qsTr("Disable Reduce motion") : qsTr("Enable Reduce motion"),
            subtitle: qsTr("Settings"),
            hint: "",
            run: function() { b.setReduceMotion(!b.reduceMotion) }
        })
        cmds.push({
            kind: "setting",
            title: b.duckingEnabled ? qsTr("Disable Duck when media plays") : qsTr("Enable Duck when media plays"),
            subtitle: qsTr("Settings"),
            hint: "",
            run: function() { b.setDuckingEnabled(!b.duckingEnabled) }
        })
        cmds.push({
            kind: "setting",
            title: b.pauseOnLock ? qsTr("Disable Pause on screen lock") : qsTr("Enable Pause on screen lock"),
            subtitle: qsTr("Settings"),
            hint: "",
            run: function() { b.setPauseOnLock(!b.pauseOnLock) }
        })
        cmds.push({
            kind: "mode",
            title: b.miniMode ? qsTr("Full view") : qsTr("Mini mode"),
            subtitle: qsTr("View"),
            hint: "Shift+M",
            run: function() { b.toggleMiniMode() }
        })
        cmds.push({
            kind: "mode",
            title: qsTr("Sleep mode"),
            subtitle: qsTr("View"),
            hint: "N",
            run: function() { b.setSleepMode(true) }
        })
        cmds.push({
            kind: "mode",
            title: qsTr("Breathing guide"),
            subtitle: qsTr("Wellness"),
            hint: "B",
            run: function() { cmdPalette.openBreathingPopup() }
        })
        cmds.push({
            kind: "setting",
            title: qsTr("Window-aware presets"),
            subtitle: qsTr("Hyprland"),
            hint: "",
            run: function() { cmdPalette.openWindowRulesPopup() }
        })
        cmds.push({
            kind: "help",
            title: qsTr("Keyboard shortcuts"),
            subtitle: qsTr("Help"),
            hint: "?",
            run: function() { cmdPalette.openShortcutsPopup() }
        })
        cmds.push({
            kind: "action",
            title: qsTr("Quit"),
            subtitle: qsTr("Application"),
            hint: "Q",
            run: function() { cmdPalette.quitRequested() }
        })

        return cmds
    }

    function rebuildResults() {
        const all = buildCommandList()
        const q = cmdPalette.query.trim()
        const scored = []
        for (let i = 0; i < all.length; ++i) {
            const c = all[i]
            const sc = fuzzyScore(q, c.title + " " + c.subtitle)
            if (sc >= 0) {
                scored.push({ score: sc, item: c })
            }
        }
        if (q.length > 0) {
            scored.sort(function(a, b) { return b.score - a.score })
        }
        const out = []
        for (let i = 0; i < scored.length; ++i)
            out.push(scored[i].item)
        filteredCommands = out
        selectedIndex = out.length > 0 ? 0 : -1
        resultsList.positionViewAtBeginning()
    }

    function executeSelected() {
        if (selectedIndex < 0 || selectedIndex >= filteredCommands.length)
            return
        const chosen = filteredCommands[selectedIndex]
        cmdPalette.close()
        if (chosen && chosen.run)
            chosen.run()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        LayoutMirroring.enabled: cmdPalette.rightToLeft
        LayoutMirroring.childrenInherit: true

        // Search box row
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 52

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                Label {
                    text: ">"
                    font.pixelSize: 16
                    font.bold: true
                    color: cmdPalette.accentColor
                }

                TextInput {
                    id: searchInput
                    objectName: "commandPaletteInput"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    font.pixelSize: 16
                    color: cmdPalette.foregroundColor
                    selectionColor: cmdPalette.accentColor
                    selectedTextColor: cmdPalette.accentForegroundColor
                    clip: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: qsTr("Command palette")

                    Label {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: qsTr("Type a sound, scene, timer, or command…")
                        font.pixelSize: 15
                        color: cmdPalette.textMutedColor
                        visible: searchInput.text.length === 0
                    }

                    onTextEdited: {
                        cmdPalette.query = text
                        cmdPalette.rebuildResults()
                    }
                    Keys.onPressed: function(event) {
                        if (event.key === Qt.Key_Down) {
                            if (cmdPalette.filteredCommands.length > 0)
                                cmdPalette.selectedIndex = (cmdPalette.selectedIndex + 1) % cmdPalette.filteredCommands.length
                            resultsList.positionViewAtIndex(cmdPalette.selectedIndex, ListView.Contain)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Up) {
                            if (cmdPalette.filteredCommands.length > 0)
                                cmdPalette.selectedIndex = (cmdPalette.selectedIndex - 1 + cmdPalette.filteredCommands.length) % cmdPalette.filteredCommands.length
                            resultsList.positionViewAtIndex(cmdPalette.selectedIndex, ListView.Contain)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            cmdPalette.executeSelected()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Escape) {
                            cmdPalette.close()
                            event.accepted = true
                        }
                    }
                }

                Label {
                    text: "Esc"
                    font.pixelSize: 12
                    color: cmdPalette.textMutedColor
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: cmdPalette.borderColor
            }
        }

        // Results list
        ListView {
            id: resultsList
            objectName: "commandPaletteList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 8
            clip: true
            spacing: 2
            model: cmdPalette.filteredCommands
            currentIndex: cmdPalette.selectedIndex
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: Rectangle {
                required property int index
                required property var modelData
                readonly property bool isCurrent: index === cmdPalette.selectedIndex

                width: resultsList.width
                height: 44
                radius: cmdPalette.cornerRadius > 0 ? Math.min(cmdPalette.cornerRadius, 6) : 0
                color: isCurrent
                    ? Qt.rgba(cmdPalette.accentColor.r, cmdPalette.accentColor.g, cmdPalette.accentColor.b, 0.18)
                    : (rowHover.containsMouse ? cmdPalette.panelInsetColor : "transparent")
                border.width: isCurrent ? 1 : 0
                border.color: Qt.rgba(cmdPalette.accentColor.r, cmdPalette.accentColor.g, cmdPalette.accentColor.b, 0.45)

                MouseArea {
                    id: rowHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: cmdPalette.selectedIndex = index
                    onClicked: {
                        cmdPalette.selectedIndex = index
                        cmdPalette.executeSelected()
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: modelData.title
                        font.pixelSize: 15
                        font.weight: isCurrent ? Font.Medium : Font.Normal
                        color: isCurrent ? cmdPalette.accentColor : cmdPalette.foregroundColor
                    }

                    Label {
                        text: modelData.subtitle
                        font.pixelSize: 13
                        color: cmdPalette.textMutedColor
                    }

                    Label {
                        visible: modelData.hint && modelData.hint.length > 0
                        text: modelData.hint || ""
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        color: isCurrent ? cmdPalette.accentColor : cmdPalette.textMutedColor
                    }
                }
            }

            Label {
                visible: cmdPalette.filteredCommands.length === 0
                anchors.centerIn: parent
                text: qsTr("No matching commands")
                font.pixelSize: 13
                color: cmdPalette.textMutedColor
            }
        }
    }
}
