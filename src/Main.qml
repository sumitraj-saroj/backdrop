import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: backend.miniMode ? 540 : backend.windowWidth
    height: backend.miniMode ? 72 : backend.windowHeight
    minimumWidth: backend.miniMode ? 360 : 380
    minimumHeight: backend.miniMode ? 60 : 380
    visible: true
    title: "Backdrop"
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property bool reduceMotion: backend.effectiveReduceMotion
    readonly property bool narrowMode: width < 760
    readonly property bool shortMode: height < 540
    property bool narrowShowLibrary: false
    property string librarySearch: ""
    property var collapsedCategories: ({})

    readonly property bool textInputFocused: librarySearchField.activeFocus
        || mixRenameField.activeFocus
        || customMinutesInput.activeFocus
        || importMixField.activeFocus
        || windowClassField.activeFocus
    readonly property bool modalOpen: commandPalette.opened || sleepPopup.opened || oneShotsPopup.opened
        || focusPopup.opened || breathingPopup.opened || windowRulesPopup.opened
        || renamePopup.opened || sharePopup.opened || help.opened || backend.sleepMode
    readonly property bool shortcutsEnabled: !textInputFocused && !modalOpen && !menuPopup.opened
    readonly property bool fullShortcutsEnabled: shortcutsEnabled && !backend.miniMode

    // Theme-derived architectural surface & border tokens (zero hardcoded palette colors).
    readonly property color panelBg: Qt.rgba(theme.background.r, theme.background.g, theme.background.b, theme.light ? 0.90 : 0.88)
    readonly property color panelStrongBg: Qt.rgba(theme.background.r, theme.background.g, theme.background.b, 0.99)
    readonly property color panelInset: theme.light ? Qt.rgba(0, 0, 0, 0.04) : Qt.rgba(1, 1, 1, 0.04)
    readonly property color panelHover: theme.light ? Qt.rgba(0, 0, 0, 0.07) : Qt.rgba(1, 1, 1, 0.075)
    readonly property color borderHairline: Qt.rgba(theme.colors.muted.r, theme.colors.muted.g, theme.colors.muted.b, theme.light ? 0.30 : 0.34)
    readonly property color borderActive: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.55)
    readonly property color mutedText: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.72 : 0.68)
    readonly property color subtleText: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.56 : 0.52)
    readonly property color accentTint: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, theme.light ? 0.14 : 0.18)
    readonly property color trackBg: Qt.rgba(theme.colors.muted.r, theme.colors.muted.g, theme.colors.muted.b, 0.25)
    readonly property int r: theme.radius

    function corner(cap) {
        return theme.radius > 0 ? Math.min(theme.radius, cap) : 0
    }

    function syncWindowMode() {
        if (backend.miniMode) {
            win.minimumWidth = 360
            win.minimumHeight = 64
            win.width = Math.max(480, Math.min(win.width, 640))
            win.height = 72
        } else {
            win.minimumWidth = 380
            win.minimumHeight = 380
            win.width = backend.windowWidth
            win.height = backend.windowHeight
        }
    }

    function formatCountdown(seconds) {
        const s = Math.max(0, Math.floor(seconds))
        const h = Math.floor(s / 3600)
        const m = Math.floor((s % 3600) / 60)
        const rSec = s % 60
        const mm = m < 10 ? "0" + m : String(m)
        const ss = rSec < 10 ? "0" + rSec : String(rSec)
        return h > 0 ? (h + ":" + mm + ":" + ss) : (mm + ":" + ss)
    }

    function formatClock(hour, minute) {
        const hh = hour < 10 ? "0" + hour : String(hour)
        const mm = minute < 10 ? "0" + minute : String(minute)
        return hh + ":" + mm
    }

    function focusStageLabel(stage) {
        if (stage === "work") return qsTr("Focus")
        if (stage === "long_break") return qsTr("Long break")
        if (stage === "break") return qsTr("Break")
        return qsTr("Focus")
    }

    function presetNames() {
        const list = []
        const src = backend.presets || []
        for (let i = 0; i < src.length; ++i)
            list.push(src[i].name)
        return list
    }

    function categoryOrder() {
        return ["weather", "water", "fire", "nature", "places", "machines", "noise", "yours"]
    }

    function buildLibrarySections() {
        const catalog = backend.soundCatalog || []
        const q = win.librarySearch.trim().toLowerCase()
        const order = categoryOrder()
        const grouped = {}
        const labels = {}
        for (let i = 0; i < catalog.length; ++i) {
            const s = catalog[i]
            const cat = s.category || "yours"
            if (q.length > 0 && s.name.toLowerCase().indexOf(q) < 0 && (s.categoryLabel || "").toLowerCase().indexOf(q) < 0)
                continue
            if (!grouped[cat]) {
                grouped[cat] = []
                labels[cat] = s.categoryLabel || cat
            }
            grouped[cat].push(s)
        }
        const sections = []
        for (let c = 0; c < order.length; ++c) {
            const key = order[c]
            const items = grouped[key] || []
            if (items.length > 0 || (key === "yours" && q.length === 0)) {
                sections.push({
                    key: key,
                    title: labels[key] || (key === "yours" ? qsTr("Yours") : key),
                    items: items,
                    open: q.length > 0 ? true : !win.collapsedCategories[key]
                })
            }
        }
        return sections
    }

    function toggleCategory(key) {
        const next = Object.assign({}, win.collapsedCategories)
        next[key] = !next[key]
        win.collapsedCategories = next
    }

    Component.onCompleted: syncWindowMode()

    Connections {
        target: backend
        function onMiniModeChanged() {
            win.syncWindowMode()
        }
    }

    // Track user window size for full view persistence without breaking 380px narrow layout.
    Timer {
        id: sizeSaveTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (!backend.miniMode)
                backend.setWindowSize(win.width, win.height)
        }
    }
    onWidthChanged: if (!backend.miniMode && visible) sizeSaveTimer.restart()
    onHeightChanged: if (!backend.miniMode && visible) sizeSaveTimer.restart()

    onClosing: function(close) {
        if (backend.keepPlayingOnClose && backend.playing) {
            close.accepted = false
            win.hide()
        }
    }

    // Global & View Shortcuts
    Shortcut { sequence: "Space"; enabled: win.shortcutsEnabled; onActivated: backend.togglePlayback() }
    Shortcut { sequence: "Ctrl+K"; enabled: !win.modalOpen && !backend.miniMode; onActivated: commandPalette.open() }
    Shortcut { sequence: "/"; enabled: win.fullShortcutsEnabled; onActivated: commandPalette.open() }
    Shortcut { sequence: "M"; enabled: win.shortcutsEnabled; onActivated: backend.toggleMute() }
    Shortcut { sequence: "Shift+M"; enabled: !win.textInputFocused && !win.modalOpen; onActivated: backend.toggleMiniMode() }
    Shortcut { sequence: "P"; enabled: win.fullShortcutsEnabled; onActivated: backend.applyNextPreset() }
    Shortcut { sequence: "R"; enabled: win.fullShortcutsEnabled; onActivated: backend.surpriseMe() }
    Shortcut { sequence: "A"; enabled: win.fullShortcutsEnabled; onActivated: backend.pickCustomSound() }
    Shortcut { sequence: "X"; enabled: win.fullShortcutsEnabled; onActivated: backend.stopAll() }
    Shortcut { sequence: "T"; enabled: win.fullShortcutsEnabled; onActivated: sleepPopup.opened ? sleepPopup.close() : sleepPopup.open() }
    Shortcut { sequence: "O"; enabled: win.fullShortcutsEnabled; onActivated: focusPopup.opened ? focusPopup.close() : focusPopup.open() }
    Shortcut { sequence: "N"; enabled: win.fullShortcutsEnabled; onActivated: backend.setSleepMode(true) }
    Shortcut { sequence: "B"; enabled: win.fullShortcutsEnabled; onActivated: breathingPopup.opened ? breathingPopup.close() : breathingPopup.open() }
    Shortcut { sequence: "?"; enabled: !win.textInputFocused && !backend.sleepMode; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Q"; enabled: win.shortcutsEnabled; onActivated: Qt.quit() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "+"; enabled: win.shortcutsEnabled; onActivated: backend.setMasterVolume(backend.masterVolume + 0.05) }
    Shortcut { sequence: "="; enabled: win.shortcutsEnabled; onActivated: backend.setMasterVolume(backend.masterVolume + 0.05) }
    Shortcut { sequence: "-"; enabled: win.shortcutsEnabled; onActivated: backend.setMasterVolume(backend.masterVolume - 0.05) }
    Shortcut { sequence: "_"; enabled: win.shortcutsEnabled; onActivated: backend.setMasterVolume(backend.masterVolume - 0.05) }

    // 1-9 toggle active layer N; Ctrl+1-9 switch scene N.
    Shortcut { sequence: "1"; enabled: win.fullShortcutsEnabled; onActivated: backend.toggleActiveLayer(1) }
    Shortcut { sequence: "2"; enabled: win.fullShortcutsEnabled; onActivated: backend.toggleActiveLayer(2) }
    Shortcut { sequence: "3"; enabled: win.fullShortcutsEnabled; onActivated: backend.toggleActiveLayer(3) }
    Shortcut { sequence: "4"; enabled: win.fullShortcutsEnabled; onActivated: backend.toggleActiveLayer(4) }
    Shortcut { sequence: "5"; enabled: win.fullShortcutsEnabled; onActivated: backend.toggleActiveLayer(5) }
    Shortcut { sequence: "6"; enabled: win.fullShortcutsEnabled; onActivated: backend.toggleActiveLayer(6) }
    Shortcut { sequence: "7"; enabled: win.fullShortcutsEnabled; onActivated: backend.toggleActiveLayer(7) }
    Shortcut { sequence: "8"; enabled: win.fullShortcutsEnabled; onActivated: backend.toggleActiveLayer(8) }
    Shortcut { sequence: "9"; enabled: win.fullShortcutsEnabled; onActivated: backend.toggleActiveLayer(9) }

    Shortcut { sequence: "Ctrl+1"; enabled: win.fullShortcutsEnabled; onActivated: backend.applyPresetByIndex(0) }
    Shortcut { sequence: "Ctrl+2"; enabled: win.fullShortcutsEnabled; onActivated: backend.applyPresetByIndex(1) }
    Shortcut { sequence: "Ctrl+3"; enabled: win.fullShortcutsEnabled; onActivated: backend.applyPresetByIndex(2) }
    Shortcut { sequence: "Ctrl+4"; enabled: win.fullShortcutsEnabled; onActivated: backend.applyPresetByIndex(3) }
    Shortcut { sequence: "Ctrl+5"; enabled: win.fullShortcutsEnabled; onActivated: backend.applyPresetByIndex(4) }
    Shortcut { sequence: "Ctrl+6"; enabled: win.fullShortcutsEnabled; onActivated: backend.applyPresetByIndex(5) }
    Shortcut { sequence: "Ctrl+7"; enabled: win.fullShortcutsEnabled; onActivated: backend.applyPresetByIndex(6) }
    Shortcut { sequence: "Ctrl+8"; enabled: win.fullShortcutsEnabled; onActivated: backend.applyPresetByIndex(7) }
    Shortcut { sequence: "Ctrl+9"; enabled: win.fullShortcutsEnabled; onActivated: backend.applyPresetByIndex(8) }

    Shortcut {
        sequence: "Escape"
        enabled: backend.sleepMode || commandPalette.opened || menuPopup.opened || sleepPopup.opened
            || oneShotsPopup.opened || focusPopup.opened || breathingPopup.opened
            || windowRulesPopup.opened || renamePopup.opened || sharePopup.opened || help.opened
        onActivated: {
            if (commandPalette.opened) commandPalette.close()
            else if (menuPopup.opened) menuPopup.close()
            else if (sleepPopup.opened) sleepPopup.close()
            else if (oneShotsPopup.opened) oneShotsPopup.close()
            else if (focusPopup.opened) focusPopup.close()
            else if (breathingPopup.opened) breathingPopup.close()
            else if (windowRulesPopup.opened) windowRulesPopup.close()
            else if (renamePopup.opened) renamePopup.close()
            else if (sharePopup.opened) sharePopup.close()
            else if (help.opened) help.close()
            else if (backend.sleepMode) backend.setSleepMode(false)
        }
    }

    // Shared custom switch & pill controls for settings popups.
    component BackdropSwitch: Item {
        id: swRoot
        property bool checked: false
        signal toggled(bool value)

        implicitWidth: 36
        implicitHeight: 20
        opacity: enabled ? 1.0 : 0.45
        Accessible.role: Accessible.CheckBox
        Accessible.checked: checked

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: swRoot.checked ? theme.accent : win.trackBg
            Behavior on color { ColorAnimation { duration: win.reduceMotion ? 0 : 140 } }

            Rectangle {
                width: 14
                height: 14
                radius: 7
                anchors.verticalCenter: parent.verticalCenter
                x: win.rightToLeft
                    ? (swRoot.checked ? 3 : parent.width - width - 3)
                    : (swRoot.checked ? parent.width - width - 3 : 3)
                color: swRoot.checked ? theme.accentForeground : theme.foreground
                opacity: swRoot.checked ? 1.0 : 0.8
                Behavior on x { NumberAnimation { duration: win.reduceMotion ? 0 : 140; easing.type: Easing.OutCubic } }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: swRoot.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: swRoot.toggled(!swRoot.checked)
        }
    }

    component BackdropPillButton: Rectangle {
        id: pillBtn
        property string text: ""
        property bool primary: false
        property bool danger: false
        property bool btnEnabled: true
        signal clicked()

        implicitWidth: Math.max(72, pillLbl.implicitWidth + 28)
        implicitHeight: 36
        radius: win.corner(8)
        opacity: btnEnabled ? (pillBtnMouse.pressed ? 0.82 : 1.0) : 0.42
        color: primary ? theme.accent
            : (danger ? Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, pillBtnMouse.containsMouse ? 0.22 : 0.12)
                      : (pillBtnMouse.containsMouse ? win.panelHover : win.panelInset))
        border.width: primary ? 0 : 1
        border.color: danger ? Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.35) : win.borderHairline

        Label {
            id: pillLbl
            anchors.centerIn: parent
            text: pillBtn.text
            font.pixelSize: 14
            font.weight: Font.Medium
            color: pillBtn.primary ? theme.accentForeground
                : (pillBtn.danger ? theme.colors.red : theme.foreground)
        }

        MouseArea {
            id: pillBtnMouse
            anchors.fill: parent
            enabled: pillBtn.btnEnabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pillBtn.clicked()
        }
    }

    component BackdropStepper: Rectangle {
        id: stepper
        property string valueText: ""
        property bool stepperEnabled: true
        property bool accentValue: false
        signal decrement()
        signal increment()

        implicitWidth: 118
        implicitHeight: 34
        radius: win.corner(8)
        color: win.panelInset
        border.width: 1
        border.color: win.borderHairline
        opacity: stepperEnabled ? 1.0 : 0.45

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 3
            anchors.rightMargin: 3
            spacing: 2

            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: win.corner(5)
                color: stepper.stepperEnabled && decMouse.containsMouse ? win.panelHover : "transparent"
                Label { anchors.centerIn: parent; text: "−"; font.pixelSize: 15; color: theme.foreground }
                MouseArea {
                    id: decMouse
                    anchors.fill: parent
                    enabled: stepper.stepperEnabled
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: stepper.decrement()
                }
            }

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: stepper.valueText
                font.pixelSize: 14
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                color: stepper.accentValue ? theme.accent : theme.foreground
            }

            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: win.corner(5)
                color: stepper.stepperEnabled && incMouse.containsMouse ? win.panelHover : "transparent"
                Label { anchors.centerIn: parent; text: "+"; font.pixelSize: 15; color: theme.foreground }
                MouseArea {
                    id: incMouse
                    anchors.fill: parent
                    enabled: stepper.stepperEnabled
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: stepper.increment()
                }
            }
        }
    }

    component BackdropComboBox: ComboBox {
        id: combo
        implicitHeight: 36
        font.pixelSize: 13
        focusPolicy: Qt.NoFocus

        background: Rectangle {
            radius: win.corner(7)
            color: combo.hovered || combo.popup.visible ? win.panelHover : win.panelInset
            border.width: 1
            border.color: combo.popup.visible ? theme.accent : win.borderHairline
        }

        contentItem: Label {
            leftPadding: 10
            rightPadding: 24
            text: combo.displayText
            font.pixelSize: 13
            color: theme.foreground
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        indicator: Label {
            x: win.rightToLeft ? 10 : combo.width - width - 10
            y: (combo.height - height) / 2
            text: "▾"
            font.pixelSize: 12
            color: win.mutedText
        }

        delegate: ItemDelegate {
            id: comboDelegate
            required property var modelData
            required property int index
            width: ListView.view ? ListView.view.width : combo.width
            height: 34
            highlighted: combo.highlightedIndex === index

            background: Rectangle {
                radius: win.corner(5)
                color: comboDelegate.highlighted ? win.accentTint
                    : (comboDelegate.hovered ? win.panelHover : "transparent")
            }

            contentItem: Label {
                text: comboDelegate.modelData
                font.pixelSize: 13
                font.weight: combo.currentIndex === comboDelegate.index ? Font.Medium : Font.Normal
                color: combo.currentIndex === comboDelegate.index ? theme.accent : theme.foreground
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
        }

        popup: Popup {
            y: combo.height + 4
            width: combo.width
            implicitHeight: Math.min(contentItem.implicitHeight + 12, 220)
            padding: 6

            background: Rectangle {
                radius: win.corner(8)
                color: win.panelStrongBg
                border.width: 1
                border.color: win.borderHairline
            }

            contentItem: ListView {
                clip: true
                implicitHeight: contentHeight
                model: combo.popup.visible ? combo.delegateModel : null
                currentIndex: combo.highlightedIndex
                spacing: 2
            }
        }
    }

    // 1. Living Scene Background (full-window; paused & released when hidden/paused/Reduce motion).
    LivingScene {
        id: livingScene
        anchors.fill: parent
        layers: backend.activeLayers
        backgroundColor: backend.sleepMode ? "#060609" : theme.background
        foregroundColor: backend.sleepMode ? "#e6e6e9" : theme.foreground
        accentColor: theme.accent
        mutedColor: theme.colors.muted
        playing: backend.playing
        windowVisible: win.visible && win.visibility !== Window.Minimized
        reduceMotion: win.reduceMotion
        strength: backend.sleepMode ? 0.24 : (backend.miniMode ? 0.55 : 0.90)
    }

    // Main RTL-mirrorable root shell.
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        // =========================================================================
        // FULL / NARROW WORKSPACE VIEW
        // =========================================================================
        ColumnLayout {
            anchors.fill: parent
            spacing: 0
            visible: !backend.miniMode && !backend.sleepMode

            // 2. Quiet Header (app name, clickable mix name, command palette hint, overflow menu).
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 52

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    RowLayout {
                        spacing: 8

                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            color: backend.playing && backend.activeCount > 0 ? theme.accent : win.subtleText
                        }

                        Label {
                            text: "Backdrop"
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                            color: theme.foreground
                        }
                    }

                    Label {
                        text: "/"
                        font.pixelSize: 15
                        color: win.subtleText
                    }

                    // Clickable mix name (click to save/rename mix).
                    Rectangle {
                        objectName: "mixNameButton"
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: Math.min(win.narrowMode ? 160 : 240, mixHdrLbl.implicitWidth + 24)
                        radius: win.corner(6)
                        color: mixHdrHover.containsMouse ? win.panelHover : win.panelInset
                        border.width: 1
                        border.color: win.borderHairline

                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Rename or save mix")

                        Label {
                            id: mixHdrLbl
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            text: backend.currentPreset.length > 0 ? backend.currentPreset : qsTr("Custom mix")
                            font.pixelSize: 14
                            font.weight: Font.Medium
                            color: theme.foreground
                        }

                        MouseArea {
                            id: mixHdrHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: renamePopup.open()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Subtle Command Palette button (opens fuzzy search for everything).
                    Rectangle {
                        objectName: "commandButton"
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: cmdBtnRow.implicitWidth + 16
                        radius: win.corner(6)
                        color: cmdHover.containsMouse ? win.panelHover : win.panelInset
                        border.width: 1
                        border.color: win.borderHairline

                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Command palette")

                        RowLayout {
                            id: cmdBtnRow
                            anchors.centerIn: parent
                            spacing: 8

                            Label {
                                visible: !win.narrowMode
                                text: qsTr("Command")
                                font.pixelSize: 13
                                color: win.mutedText
                            }

                            Label {
                                text: win.narrowMode ? "/" : "Ctrl+K"
                                font.pixelSize: 12
                                font.features: ({ "tnum": 1 })
                                color: win.subtleText
                            }
                        }

                        MouseArea {
                            id: cmdHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: commandPalette.open()
                        }
                    }

                    // Single Overflow Menu trigger.
                    Rectangle {
                        id: menuButton
                        objectName: "menuButton"
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 30
                        radius: win.corner(6)
                        color: menuHover.containsMouse || menuPopup.opened ? win.panelHover : win.panelInset
                        border.width: 1
                        border.color: menuPopup.opened ? win.borderActive : win.borderHairline

                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Menu")

                        Label {
                            anchors.centerIn: parent
                            text: "···"
                            font.pixelSize: 16
                            color: theme.foreground
                        }

                        MouseArea {
                            id: menuHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: menuPopup.opened ? menuPopup.close() : menuPopup.open()
                        }
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: win.borderHairline
                }
            }

            // Inline audio error banner if decoding/output fails.
            Rectangle {
                visible: backend.statusError.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.topMargin: 8
                implicitHeight: errorBannerText.implicitHeight + 12
                radius: win.corner(8)
                color: Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.16)
                border.width: 1
                border.color: theme.colors.red

                Label {
                    id: errorBannerText
                    anchors.fill: parent
                    anchors.margins: 6
                    text: backend.statusError
                    wrapMode: Text.WordWrap
                    font.pixelSize: 12
                    color: theme.foreground
                }
            }

            // Narrow mode view switcher (Mix vs Library).
            Rectangle {
                visible: win.narrowMode
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.topMargin: 10
                radius: win.corner(8)
                color: win.panelBg
                border.width: 1
                border.color: win.borderHairline

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 4

                    Rectangle {
                        objectName: "narrowMixTab"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: win.corner(6)
                        color: !win.narrowShowLibrary ? win.accentTint : "transparent"

                        Label {
                            anchors.centerIn: parent
                            text: qsTr("Mix (%1)").arg(backend.activeCount)
                            font.pixelSize: 14
                            font.weight: !win.narrowShowLibrary ? Font.Medium : Font.Normal
                            color: !win.narrowShowLibrary ? theme.accent : win.mutedText
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.narrowShowLibrary = false
                        }
                    }

                    Rectangle {
                        objectName: "narrowLibraryTab"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: win.corner(6)
                        color: win.narrowShowLibrary ? win.accentTint : "transparent"

                        Label {
                            anchors.centerIn: parent
                            text: qsTr("Library (%1)").arg(backend.soundCatalog.length)
                            font.pixelSize: 14
                            font.weight: win.narrowShowLibrary ? Font.Medium : Font.Normal
                            color: win.narrowShowLibrary ? theme.accent : win.mutedText
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.narrowShowLibrary = true
                        }
                    }
                }
            }

            // Main Split Workspace: Left Library Pane + Right Mix Stage.
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: win.narrowMode ? 12 : 16
                spacing: 14

                // -----------------------------------------------------------------
                // LEFT PANE: LIBRARY (Collapsible categorized sound browser)
                // -----------------------------------------------------------------
                Rectangle {
                    id: libraryPane
                    visible: !win.narrowMode || win.narrowShowLibrary
                    Layout.preferredWidth: win.narrowMode ? -1 : 304
                    Layout.fillWidth: win.narrowMode
                    Layout.fillHeight: true
                    radius: win.r
                    color: win.panelBg
                    border.width: 1
                    border.color: win.borderHairline
                    clip: true

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true

                            Label {
                                text: qsTr("LIBRARY")
                                font.pixelSize: 12
                                font.letterSpacing: 1.0
                                font.weight: Font.DemiBold
                                color: win.mutedText
                            }

                            Item { Layout.fillWidth: true }

                            Label {
                                text: qsTr("%Ln sounds", "", backend.soundCatalog.length)
                                font.pixelSize: 12
                                font.features: ({ "tnum": 1 })
                                color: win.subtleText
                            }
                        }

                        // Filter input
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            radius: win.corner(7)
                            color: win.panelInset
                            border.width: 1
                            border.color: librarySearchField.activeFocus ? theme.accent : win.borderHairline

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 6

                                TextInput {
                                    id: librarySearchField
                                    objectName: "librarySearchField"
                                    Layout.fillWidth: true
                                    color: theme.foreground
                                    selectionColor: theme.accent
                                    selectedTextColor: theme.accentForeground
                                    font.pixelSize: 14
                                    verticalAlignment: TextInput.AlignVCenter
                                    Accessible.name: qsTr("Filter sounds")
                                    onTextChanged: win.librarySearch = text

                                    Label {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        text: qsTr("Filter sounds…")
                                        font.pixelSize: 14
                                        color: win.subtleText
                                        visible: librarySearchField.text.length === 0
                                    }
                                }

                                ToolButton {
                                    visible: librarySearchField.text.length > 0
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    padding: 0
                                    focusPolicy: Qt.NoFocus
                                    text: "×"
                                    font.pixelSize: 15
                                    onClicked: {
                                        librarySearchField.text = ""
                                        win.librarySearch = ""
                                    }
                                }

                                Rectangle {
                                    visible: librarySearchField.text.length === 0
                                    width: 20
                                    height: 20
                                    radius: win.corner(4)
                                    color: "transparent"
                                    border.width: 1
                                    border.color: win.borderHairline
                                    Label { anchors.centerIn: parent; text: "/"; font.pixelSize: 12; color: win.subtleText }
                                }
                            }
                        }

                        // Categorized scrollable library list
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Flickable {
                                id: libraryFlick
                                objectName: "soundList"
                                anchors.fill: parent
                                clip: true
                                contentWidth: width
                                contentHeight: libraryColumn.implicitHeight + 14
                                boundsBehavior: Flickable.StopAtBounds
                                ScrollBar.vertical: ScrollBar {
                                    id: libraryScrollBar
                                    policy: ScrollBar.AsNeeded
                                    onPressedChanged: if (pressed) libraryScrollAnim.stop()
                                }
                                onDraggingChanged: if (dragging) libraryScrollAnim.stop()

                                property real wheelTargetY: 0
                                NumberAnimation {
                                    id: libraryScrollAnim
                                    target: libraryFlick
                                    property: "contentY"
                                    duration: win.reduceMotion ? 0 : 140
                                    easing.type: Easing.OutCubic
                                }

                                WheelHandler {
                                    acceptedDevices: PointerDevice.AllDevices
                                    enabled: libraryFlick.contentHeight > libraryFlick.height
                                    onWheel: function(event) {
                                        const minY = libraryFlick.originY
                                        const maxY = minY + Math.max(0, libraryFlick.contentHeight - libraryFlick.height)
                                        if (maxY <= minY) {
                                            event.accepted = false
                                            return
                                        }
                                        if (event.pixelDelta.y !== 0) {
                                            libraryScrollAnim.stop()
                                            libraryFlick.contentY = Math.max(minY, Math.min(maxY, libraryFlick.contentY - event.pixelDelta.y))
                                            libraryFlick.wheelTargetY = libraryFlick.contentY
                                            event.accepted = true
                                            return
                                        }
                                        if (event.angleDelta.y !== 0) {
                                            const base = libraryScrollAnim.running ? libraryFlick.wheelTargetY : libraryFlick.contentY
                                            const step = (event.angleDelta.y / 120.0) * 115
                                            libraryFlick.wheelTargetY = Math.max(minY, Math.min(maxY, base - step))
                                            if (win.reduceMotion) {
                                                libraryScrollAnim.stop()
                                                libraryFlick.contentY = libraryFlick.wheelTargetY
                                            } else {
                                                libraryScrollAnim.to = libraryFlick.wheelTargetY
                                                libraryScrollAnim.restart()
                                            }
                                            event.accepted = true
                                            return
                                        }
                                        event.accepted = false
                                    }
                                }

                                ColumnLayout {
                                    id: libraryColumn
                                    width: libraryFlick.width - (libraryScrollBar.visible ? 10 : 0)
                                    spacing: 8

                                    Repeater {
                                        model: win.buildLibrarySections()
                                        delegate: ColumnLayout {
                                            id: secDelegate
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 2

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 28
                                                radius: win.corner(4)
                                                color: secHover.containsMouse ? win.panelInset : "transparent"

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 4
                                                    anchors.rightMargin: 4
                                                    spacing: 6

                                                    Label {
                                                        text: (secDelegate.modelData.open ? "▾" : "▸")
                                                        font.pixelSize: 12
                                                        color: win.subtleText
                                                    }

                                                    Label {
                                                        Layout.fillWidth: true
                                                        text: secDelegate.modelData.title.toUpperCase()
                                                        font.pixelSize: 12
                                                        font.letterSpacing: 0.9
                                                        font.weight: Font.DemiBold
                                                        color: win.mutedText
                                                        elide: Text.ElideRight
                                                    }

                                                    Label {
                                                        text: String(secDelegate.modelData.items.length)
                                                        font.pixelSize: 12
                                                        font.features: ({ "tnum": 1 })
                                                        color: win.subtleText
                                                    }
                                                }

                                                MouseArea {
                                                    id: secHover
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: win.toggleCategory(secDelegate.modelData.key)
                                                }
                                            }

                                            Repeater {
                                                model: secDelegate.modelData.open ? secDelegate.modelData.items : []
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    readonly property bool inMix: !!modelData.active
                                                    objectName: "libraryItem_" + modelData.soundId
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 38
                                                    radius: win.corner(6)
                                                    color: inMix ? win.accentTint
                                                        : (libItemHover.containsMouse ? win.panelInset : "transparent")

                                                    Accessible.role: Accessible.CheckBox
                                                    Accessible.name: modelData.name
                                                    Accessible.checked: inMix

                                                    MouseArea {
                                                        id: libItemHover
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            backend.toggleSound(modelData.soundId)
                                                            if (win.narrowMode && !inMix)
                                                                win.narrowShowLibrary = false
                                                        }
                                                    }

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 8
                                                        anchors.rightMargin: 8
                                                        spacing: 8

                                                        DuotoneGlyph {
                                                            kind: modelData.iconKey
                                                            glyphSize: 20
                                                            strokeColor: inMix ? theme.foreground : win.mutedText
                                                            accentColor: theme.accent
                                                            fillAlpha: inMix ? 0.30 : 0.14
                                                        }

                                                        Label {
                                                            Layout.fillWidth: true
                                                            elide: Text.ElideRight
                                                            text: modelData.name
                                                            font.pixelSize: 14
                                                            font.weight: inMix ? Font.Medium : Font.Normal
                                                            color: inMix ? theme.foreground : win.mutedText
                                                        }

                                                        ToolButton {
                                                            visible: !!modelData.custom && libItemHover.containsMouse
                                                            Layout.preferredWidth: 20
                                                            Layout.preferredHeight: 20
                                                            padding: 0
                                                            focusPolicy: Qt.NoFocus
                                                            text: "×"
                                                            font.pixelSize: 13
                                                            Accessible.name: qsTr("Remove custom sound")
                                                            onClicked: backend.removeCustomSound(modelData.soundId)
                                                        }

                                                        Label {
                                                            text: inMix ? "✓" : "+"
                                                            font.pixelSize: 15
                                                            font.weight: Font.Medium
                                                            color: inMix ? theme.accent : win.subtleText
                                                        }
                                                    }
                                                }
                                            }

                                            // Quick action inside "Yours" category
                                            Rectangle {
                                                visible: secDelegate.modelData.key === "yours" && secDelegate.modelData.open
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 38
                                                radius: win.corner(6)
                                                color: addCustomRowHover.containsMouse ? win.panelInset : "transparent"
                                                border.width: 1
                                                border.color: win.borderHairline

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 10
                                                    anchors.rightMargin: 10
                                                    spacing: 8

                                                    Label { text: "+"; font.pixelSize: 15; color: theme.accent }
                                                    Label {
                                                        Layout.fillWidth: true
                                                        text: qsTr("Add custom sound")
                                                        font.pixelSize: 14
                                                        color: win.mutedText
                                                    }
                                                }

                                                MouseArea {
                                                    id: addCustomRowHover
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: backend.pickCustomSound()
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Subtle bottom edge fade hint when library overflows.
                            Rectangle {
                                visible: libraryFlick.contentHeight > libraryFlick.height
                                    && (libraryFlick.contentY + libraryFlick.height) < (libraryFlick.contentHeight - 8)
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 22
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 1.0; color: win.panelBg }
                                }
                            }
                        }
                    }
                }

                // -----------------------------------------------------------------
                // RIGHT PANE: NOW HERO + SCENES STRIP + ACTIVE LAYERS STACK
                // -----------------------------------------------------------------
                ColumnLayout {
                    visible: !win.narrowMode || !win.narrowShowLibrary
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

                    // 3. Now / Mix Hero Block (centered transport, mix name, focus/sleep timer, master bar).
                    Rectangle {
                        id: nowHero
                        objectName: "nowHero"
                        Layout.fillWidth: true
                        Layout.preferredHeight: heroContent.implicitHeight + 28
                        radius: win.r
                        color: win.panelBg
                        border.width: 1
                        border.color: backend.focusActive ? win.borderActive : win.borderHairline

                        ColumnLayout {
                            id: heroContent
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 14

                                // Primary Play/Pause control
                                AbstractButton {
                                    id: playButton
                                    objectName: "playButton"
                                    implicitWidth: 52
                                    implicitHeight: 52
                                    Layout.preferredWidth: 52
                                    Layout.preferredHeight: 52
                                    padding: 0
                                    focusPolicy: Qt.NoFocus
                                    Accessible.name: backend.playing ? qsTr("Pause") : qsTr("Play")
                                    onClicked: backend.togglePlayback()

                                    background: Rectangle {
                                        radius: win.r > 0 ? Math.min(win.r, 26) : 0
                                        color: theme.accent
                                        opacity: playButton.down ? 0.84 : 1.0
                                    }

                                    contentItem: Item {
                                        DuotoneGlyph {
                                            objectName: "playIcon"
                                            anchors.centerIn: parent
                                            anchors.horizontalCenterOffset: backend.playing ? 0 : 1
                                            kind: backend.playing ? "pause" : "play"
                                            glyphSize: 22
                                            property color color: theme.accentForeground
                                            strokeColor: color
                                            accentColor: theme.accentForeground
                                            fillAlpha: 0.35
                                        }
                                    }
                                }

                                // Mix Title / Focus Hero + layer summary
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Label {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: backend.focusActive
                                            ? (win.focusStageLabel(backend.focusStage) + " · " + win.formatCountdown(backend.focusRemainingSeconds))
                                            : (backend.currentPreset.length > 0
                                                ? backend.currentPreset
                                                : (backend.activeCount > 0 ? qsTr("Custom mix") : qsTr("Backdrop")))
                                        font.pixelSize: win.narrowMode ? 20 : 24
                                        font.weight: Font.DemiBold
                                        font.features: backend.focusActive ? ({ "tnum": 1 }) : ({})
                                        color: backend.focusActive ? theme.accent : theme.foreground
                                    }

                                    RowLayout {
                                        spacing: 6

                                        Label {
                                            objectName: "statusLabel"
                                            text: backend.activeCount > 0
                                                ? qsTr("%Ln sounds active", "", backend.activeCount)
                                                : qsTr("No sounds active")
                                            font.pixelSize: 14
                                            font.features: ({ "tnum": 1 })
                                            color: win.mutedText
                                        }

                                        Label {
                                            visible: backend.focusActive
                                            text: "· " + qsTr("Cycle %1 of %2").arg(backend.focusCycle).arg(backend.focusLongBreakInterval)
                                            font.pixelSize: 13
                                            color: win.subtleText
                                        }

                                        Label {
                                            visible: !backend.focusActive && !win.narrowMode
                                            text: "· Space"
                                            font.pixelSize: 13
                                            color: win.subtleText
                                        }
                                    }
                                }

                                // Compact Timer / Focus chip (visible at ALL widths including 380px).
                                Rectangle {
                                    id: timerButton
                                    objectName: "timerButton"
                                    Layout.preferredHeight: 34
                                    Layout.preferredWidth: timerChipRow.implicitWidth + 18
                                    radius: win.corner(7)
                                    color: (backend.sleepTimerActive || backend.focusActive) ? win.accentTint
                                        : (timerMouse.containsMouse ? win.panelHover : win.panelInset)
                                    border.width: 1
                                    border.color: (backend.sleepTimerActive || backend.focusActive) ? win.borderActive : win.borderHairline

                                    Accessible.role: Accessible.Button
                                    Accessible.name: qsTr("Sleep timer")

                                    RowLayout {
                                        id: timerChipRow
                                        anchors.centerIn: parent
                                        spacing: 5

                                        DuotoneGlyph {
                                            kind: "clock"
                                            glyphSize: 16
                                            strokeColor: (backend.sleepTimerActive || backend.focusActive) ? theme.accent : win.mutedText
                                            accentColor: theme.accent
                                            fillAlpha: (backend.sleepTimerActive || backend.focusActive) ? 0.30 : 0.14
                                        }

                                        Label {
                                            text: backend.sleepTimerActive
                                                ? win.formatCountdown(backend.sleepRemainingSeconds)
                                                : (backend.focusActive ? qsTr("Focus") : (win.narrowMode ? qsTr("Timer") : qsTr("Timer  T")))
                                            font.pixelSize: 13
                                            font.weight: (backend.sleepTimerActive || backend.focusActive) ? Font.Medium : Font.Normal
                                            font.features: ({ "tnum": 1 })
                                            color: (backend.sleepTimerActive || backend.focusActive) ? theme.accent : win.mutedText
                                        }
                                    }

                                    MouseArea {
                                        id: timerMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: backend.focusActive
                                            ? (focusPopup.opened ? focusPopup.close() : focusPopup.open())
                                            : (sleepPopup.opened ? sleepPopup.close() : sleepPopup.open())
                                    }
                                }
                            }

                            // Horizontal Master Volume bar + Mute toggle.
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    objectName: "masterMuteButton"
                                    Layout.preferredWidth: 30
                                    Layout.preferredHeight: 28
                                    radius: win.corner(5)
                                    color: backend.muted ? win.accentTint : (masterMuteHover.containsMouse ? win.panelHover : "transparent")
                                    border.width: 1
                                    border.color: backend.muted ? win.borderActive : win.borderHairline

                                    Accessible.role: Accessible.Button
                                    Accessible.name: backend.muted ? qsTr("Unmute master") : qsTr("Mute master")

                                    DuotoneGlyph {
                                        anchors.centerIn: parent
                                        kind: backend.muted ? "muted" : "volume"
                                        glyphSize: 16
                                        strokeColor: backend.muted ? theme.accent : win.mutedText
                                        accentColor: theme.accent
                                        fillAlpha: backend.muted ? 0.30 : 0.14
                                    }

                                    MouseArea {
                                        id: masterMuteHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: backend.toggleMute()
                                    }
                                }

                                Label {
                                    text: qsTr("MASTER")
                                    font.pixelSize: 12
                                    font.letterSpacing: 0.9
                                    font.weight: Font.DemiBold
                                    color: win.mutedText
                                }

                                Slider {
                                    id: inlineMasterSlider
                                    objectName: "masterSlider"
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 22
                                    from: 0.0
                                    to: 1.0
                                    stepSize: 0.01
                                    value: backend.masterVolume
                                    focusPolicy: Qt.NoFocus
                                    Accessible.name: qsTr("Master volume")
                                    onMoved: backend.setMasterVolume(value)

                                    background: Rectangle {
                                        x: inlineMasterSlider.leftPadding
                                        y: inlineMasterSlider.topPadding + inlineMasterSlider.availableHeight / 2 - height / 2
                                        implicitWidth: 160
                                        implicitHeight: 8
                                        width: inlineMasterSlider.availableWidth
                                        height: implicitHeight
                                        radius: win.corner(4)
                                        color: win.panelInset
                                        border.width: 1
                                        border.color: win.borderHairline

                                        Rectangle {
                                            x: win.rightToLeft ? inlineMasterSlider.visualPosition * parent.width : 0
                                            width: win.rightToLeft
                                                ? (1.0 - inlineMasterSlider.visualPosition) * parent.width
                                                : inlineMasterSlider.visualPosition * parent.width
                                            height: parent.height
                                            radius: parent.radius
                                            color: backend.muted ? win.mutedText : theme.accent
                                            opacity: backend.muted ? 0.45 : 1.0
                                        }
                                    }

                                    handle: Rectangle {
                                        x: inlineMasterSlider.leftPadding + inlineMasterSlider.visualPosition * (inlineMasterSlider.availableWidth - width)
                                        y: inlineMasterSlider.topPadding + inlineMasterSlider.availableHeight / 2 - height / 2
                                        implicitWidth: 12
                                        implicitHeight: 14
                                        radius: win.corner(4)
                                        color: backend.muted ? win.mutedText : theme.accent
                                    }
                                }

                                Label {
                                    Layout.preferredWidth: 42
                                    horizontalAlignment: Text.AlignRight
                                    text: backend.muted ? qsTr("Mute") : (Math.round(backend.masterVolume * 100) + "%")
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    font.features: ({ "tnum": 1 })
                                    color: backend.muted ? theme.accent : theme.foreground
                                }
                            }
                        }
                    }

                    // 4. Scenes Strip (Preset cards with live miniature generative previews).
                    ColumnLayout {
                        visible: !win.shortMode || backend.activeLayers.length === 0
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            Label {
                                text: qsTr("SCENES")
                                font.pixelSize: 12
                                font.letterSpacing: 1.1
                                font.weight: Font.DemiBold
                                color: win.mutedText
                            }
                            Item { Layout.fillWidth: true }
                            ToolButton {
                                visible: backend.activeCount > 0 && backend.currentPreset.length === 0
                                padding: 2
                                focusPolicy: Qt.NoFocus
                                text: qsTr("+ Save mix")
                                font.pixelSize: 12
                                onClicked: renamePopup.open()
                            }
                            Label {
                                text: qsTr("Pinned first")
                                font.pixelSize: 12
                                color: win.subtleText
                            }
                        }

                        Flickable {
                            id: scenesFlick
                            Layout.fillWidth: true
                            Layout.preferredHeight: 78
                            clip: true
                            contentWidth: scenesRow.implicitWidth
                            contentHeight: height
                            boundsBehavior: Flickable.StopAtBounds

                            RowLayout {
                                id: scenesRow
                                spacing: 8

                                Repeater {
                                    model: backend.presets
                                    delegate: Rectangle {
                                        id: sceneCard
                                        required property int index
                                        required property var modelData
                                        readonly property bool isCurrent: backend.currentPreset === modelData.name

                                        objectName: "sceneCard_" + index
                                        Layout.preferredWidth: win.narrowMode ? 148 : 168
                                        Layout.preferredHeight: 76
                                        radius: win.r
                                        color: win.panelBg
                                        border.width: isCurrent ? 1.5 : 1
                                        border.color: isCurrent ? theme.accent : (sceneCardMouse.containsMouse ? win.borderActive : win.borderHairline)
                                        clip: true

                                        SceneCardPreview {
                                            anchors.fill: parent
                                            layers: modelData.layers || []
                                            accentColor: theme.accent
                                            foregroundColor: theme.foreground
                                        }

                                        Rectangle {
                                            anchors.fill: parent
                                            gradient: Gradient {
                                                GradientStop { position: 0.0; color: Qt.rgba(theme.background.r, theme.background.g, theme.background.b, 0.34) }
                                                GradientStop { position: 1.0; color: Qt.rgba(theme.background.r, theme.background.g, theme.background.b, 0.86) }
                                            }
                                        }

                                        MouseArea {
                                            id: sceneCardMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: backend.applyPreset(modelData.name)
                                        }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            spacing: 2

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 4

                                                // Star pin toggle
                                                Label {
                                                    objectName: "favoritePreset_" + index
                                                    text: modelData.favorite ? "★" : (sceneCardMouse.containsMouse ? "☆" : "")
                                                    font.pixelSize: 13
                                                    color: modelData.favorite ? theme.accent : win.mutedText
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        anchors.margins: -4
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: function(m) {
                                                            m.accepted = true
                                                            backend.togglePresetFavorite(modelData.name)
                                                        }
                                                    }
                                                }

                                                Item { Layout.fillWidth: true }

                                                Label {
                                                    text: qsTr("%Ln layers", "", modelData.soundCount)
                                                    font.pixelSize: 12
                                                    font.features: ({ "tnum": 1 })
                                                    color: win.mutedText
                                                }

                                                Label {
                                                    visible: sceneCardMouse.containsMouse && index >= 4
                                                    text: "×"
                                                    font.pixelSize: 14
                                                    color: win.mutedText
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        anchors.margins: -3
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: function(m) {
                                                            m.accepted = true
                                                            backend.deletePreset(modelData.name)
                                                        }
                                                    }
                                                }
                                            }

                                            Item { Layout.fillHeight: true }

                                            Label {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: modelData.name
                                                font.pixelSize: 14
                                                font.weight: Font.DemiBold
                                                color: isCurrent ? theme.accent : theme.foreground
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 5. Active Layers Stack (64px lanes or friendly Empty State).
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true

                            Label {
                                text: qsTr("LAYERS")
                                font.pixelSize: 12
                                font.letterSpacing: 1.1
                                font.weight: Font.DemiBold
                                color: win.mutedText
                            }

                            Item { Layout.fillWidth: true }

                            Label {
                                visible: backend.activeLayers.length > 0 && !win.narrowMode
                                text: qsTr("Drag lane · Scroll · 1–9")
                                font.pixelSize: 12
                                color: win.subtleText
                            }
                        }

                        // Friendly Empty State
                        Rectangle {
                            objectName: "emptyStateCard"
                            visible: backend.activeLayers.length === 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: win.r
                            color: win.panelBg
                            border.width: 1
                            border.color: win.borderHairline

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 14
                                width: Math.min(parent.width - 36, 400)

                                Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    text: qsTr("Nothing playing. Press / to add a sound, or pick a scene.")
                                    font.pixelSize: 15
                                    color: theme.foreground
                                }

                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 8

                                    BackdropPillButton {
                                        objectName: "surpriseButton"
                                        text: qsTr("Surprise me")
                                        primary: true
                                        onClicked: backend.surpriseMe()
                                    }

                                    BackdropPillButton {
                                        text: win.narrowMode ? qsTr("Browse library") : qsTr("Command (/)")
                                        onClicked: {
                                            if (win.narrowMode)
                                                win.narrowShowLibrary = true
                                            else
                                                commandPalette.open()
                                        }
                                    }
                                }
                            }
                        }

                        // Active Layer Lanes Scrollable Stack
                        Item {
                            visible: backend.activeLayers.length > 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            ListView {
                                id: layersList
                                objectName: "layersList"
                                anchors.fill: parent
                                clip: true
                                spacing: 8
                                boundsBehavior: Flickable.StopAtBounds
                                model: backend.activeLayerModel
                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                                add: Transition {
                                    enabled: !win.reduceMotion
                                    NumberAnimation { properties: "opacity"; from: 0.0; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
                                }
                                remove: Transition {
                                    enabled: !win.reduceMotion
                                    NumberAnimation { properties: "opacity"; to: 0.0; duration: 160; easing.type: Easing.OutCubic }
                                }
                                displaced: Transition {
                                    enabled: !win.reduceMotion
                                    NumberAnimation { properties: "y"; duration: 180; easing.type: Easing.OutCubic }
                                }

                                delegate: LayerLane {
                                    id: delegateLane
                                    required property int index
                                    required property string name
                                    required property bool muted
                                    required property bool loading
                                    required property bool custom
                                    required property string error

                                    width: layersList.width
                                    layerIndex: delegateLane.index
                                    soundName: delegateLane.name
                                    isMuted: delegateLane.muted
                                    isLoading: delegateLane.loading
                                    isCustom: delegateLane.custom
                                    errorText: delegateLane.error
                                    narrowMode: win.narrowMode
                                    rightToLeft: win.rightToLeft
                                    isSoloed: backend.soloedSoundId === delegateLane.soundId
                                    playing: backend.playing
                                    reduceMotion: win.reduceMotion
                                    scenePhase: livingScene.phase

                                    backgroundColor: theme.background
                                    foregroundColor: theme.foreground
                                    accentColor: theme.accent
                                    accentForegroundColor: theme.accentForeground
                                    mutedColor: theme.colors.muted
                                    textMutedColor: win.mutedText
                                    panelBgColor: win.panelBg
                                    panelInsetColor: win.panelInset
                                    borderColor: win.borderHairline
                                    cornerRadius: win.r

                                    onVolumeAdjusted: function(v) { backend.setSoundVolume(delegateLane.soundId, v) }
                                    onToggleMute: backend.toggleSoundMute(delegateLane.soundId)
                                    onToggleSolo: backend.soloSound(delegateLane.soundId)
                                    onRemoveLayer: backend.toggleSound(delegateLane.soundId)
                                    onRemoveCustom: backend.removeCustomSound(delegateLane.soundId)
                                    onPanAdjusted: function(v) { backend.setSoundPan(delegateLane.soundId, v) }
                                    onDistanceAdjusted: function(v) { backend.setSoundDistance(delegateLane.soundId, v) }
                                    onResetTone: {
                                        backend.setSoundPan(delegateLane.soundId, 0.0)
                                        backend.setSoundDistance(delegateLane.soundId, 0.0)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // =========================================================================
        // MINI MODE (Slim floating bar with mini scene background strip)
        // =========================================================================
        Rectangle {
            id: miniBar
            objectName: "miniBar"
            visible: backend.miniMode
            anchors.fill: parent
            anchors.margins: 4
            radius: win.r
            color: Qt.rgba(theme.background.r, theme.background.g, theme.background.b, 0.72)
            border.width: 1
            border.color: win.borderHairline

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10

                AbstractButton {
                    id: miniPlayButton
                    objectName: "miniPlayButton"
                    implicitWidth: 40
                    implicitHeight: 40
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    padding: 0
                    focusPolicy: Qt.NoFocus
                    Accessible.name: backend.playing ? qsTr("Pause") : qsTr("Play")
                    onClicked: backend.togglePlayback()

                    background: Rectangle {
                        radius: win.r > 0 ? Math.min(win.r, 20) : 0
                        color: theme.accent
                        opacity: miniPlayButton.down ? 0.84 : 1.0
                    }

                    contentItem: Item {
                        DuotoneGlyph {
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: backend.playing ? 0 : 1
                            kind: backend.playing ? "pause" : "play"
                            glyphSize: 18
                            strokeColor: theme.accentForeground
                            accentColor: theme.accentForeground
                            fillAlpha: 0.35
                        }
                    }
                }

                ColumnLayout {
                    spacing: 2
                    Layout.preferredWidth: 108
                    Layout.maximumWidth: 108

                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            text: qsTr("MASTER")
                            font.pixelSize: 11
                            font.letterSpacing: 0.7
                            color: win.mutedText
                        }
                        Item { Layout.fillWidth: true }
                        Label {
                            text: backend.muted ? qsTr("Mute") : (Math.round(backend.masterVolume * 100) + "%")
                            font.pixelSize: 12
                            font.features: ({ "tnum": 1 })
                            color: backend.muted ? theme.accent : theme.foreground
                        }
                    }

                    Slider {
                        id: miniMasterSlider
                        objectName: "miniMasterSlider"
                        Layout.fillWidth: true
                        Layout.preferredWidth: 96
                        Layout.preferredHeight: 16
                        implicitWidth: 96
                        from: 0.0
                        to: 1.0
                        stepSize: 0.01
                        value: backend.masterVolume
                        focusPolicy: Qt.NoFocus
                        Accessible.name: qsTr("Master volume")
                        onMoved: backend.setMasterVolume(value)

                        background: Rectangle {
                            x: miniMasterSlider.leftPadding
                            y: miniMasterSlider.topPadding + miniMasterSlider.availableHeight / 2 - height / 2
                            implicitWidth: 88
                            implicitHeight: 5
                            width: miniMasterSlider.availableWidth
                            height: implicitHeight
                            radius: 2.5
                            color: win.trackBg

                            Rectangle {
                                x: win.rightToLeft ? miniMasterSlider.visualPosition * parent.width : 0
                                width: win.rightToLeft
                                    ? (1.0 - miniMasterSlider.visualPosition) * parent.width
                                    : miniMasterSlider.visualPosition * parent.width
                                height: parent.height
                                radius: 2.5
                                color: backend.muted ? win.mutedText : theme.accent
                            }
                        }

                        handle: Rectangle {
                            x: miniMasterSlider.leftPadding + miniMasterSlider.visualPosition * (miniMasterSlider.availableWidth - width)
                            y: miniMasterSlider.topPadding + miniMasterSlider.availableHeight / 2 - height / 2
                            implicitWidth: 10
                            implicitHeight: 10
                            radius: 5
                            color: theme.accent
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 24
                    color: win.borderHairline
                }

                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: miniChipsRow.implicitWidth
                    contentHeight: height
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: miniChipsRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Label {
                            visible: backend.activeLayers.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("No sounds active")
                            font.pixelSize: 13
                            color: win.mutedText
                        }

                        Repeater {
                            model: backend.activeLayers
                            delegate: Rectangle {
                                required property var modelData
                                width: chipRow.implicitWidth + 18
                                height: 32
                                radius: win.corner(7)
                                color: chipHover.containsMouse ? win.panelHover : win.accentTint
                                border.width: 1
                                border.color: win.borderActive

                                Row {
                                    id: chipRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Label {
                                        text: modelData.name
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        color: theme.foreground
                                    }
                                    Label {
                                        text: Math.round(modelData.volume * 100) + "%"
                                        font.pixelSize: 12
                                        font.features: ({ "tnum": 1 })
                                        color: theme.accent
                                    }
                                }

                                MouseArea {
                                    id: chipHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.toggleSound(modelData.soundId)
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    objectName: "miniExpandButton"
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: win.corner(6)
                    color: expandHover.containsMouse ? win.panelHover : win.panelInset
                    border.width: 1
                    border.color: win.borderHairline

                    Accessible.role: Accessible.Button
                    Accessible.name: qsTr("Full view")

                    Label { anchors.centerIn: parent; text: "↗"; font.pixelSize: 15; color: theme.foreground }

                    MouseArea {
                        id: expandHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.setMiniMode(false)
                    }
                }
            }
        }

        // =========================================================================
        // SLEEP MODE OVERLAY (Dark minimal view with dimmed scene & large timer)
        // =========================================================================
        Rectangle {
            id: sleepOverlay
            objectName: "sleepOverlay"
            visible: backend.sleepMode && !backend.miniMode
            anchors.fill: parent
            color: Qt.rgba(0.02, 0.02, 0.03, 0.78)

            property string clockText: Qt.formatTime(new Date(), "HH:mm")

            Timer {
                interval: 15000
                repeat: true
                running: sleepOverlay.visible && !backend.sleepTimerActive && win.visible
                triggeredOnStart: true
                onTriggered: sleepOverlay.clockText = Qt.formatTime(new Date(), "HH:mm")
            }

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 16
                width: Math.min(parent.width - 44, 440)

                Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: backend.sleepTimerActive
                        ? win.formatCountdown(backend.sleepRemainingSeconds)
                        : sleepOverlay.clockText
                    font.pixelSize: 64
                    font.weight: Font.Light
                    font.features: ({ "tnum": 1 })
                    color: "#e6e6e9"
                }

                Label {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: backend.activeSummary.length > 0 ? backend.activeSummary : qsTr("No sounds active")
                    font.pixelSize: 14
                    color: Qt.rgba(0.9, 0.9, 0.92, 0.65)
                }

                Label {
                    visible: backend.wakeEnabled
                    Layout.alignment: Qt.AlignHCenter
                    text: qsTr("Wake at %1").arg(win.formatClock(backend.wakeHour, backend.wakeMinute))
                    font.pixelSize: 13
                    color: theme.accent
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 8
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 108
                        Layout.preferredHeight: 38
                        radius: win.corner(8)
                        color: sleepPlayMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.14)
                        Label {
                            anchors.centerIn: parent
                            text: backend.playing ? qsTr("Pause") : qsTr("Play")
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: "#e6e6e9"
                        }
                        MouseArea {
                            id: sleepPlayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.togglePlayback()
                        }
                    }

                    Rectangle {
                        objectName: "exitSleepModeButton"
                        Layout.preferredWidth: exitSleepLbl.implicitWidth + 28
                        Layout.preferredHeight: 38
                        radius: win.corner(8)
                        color: exitSleepMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.14)
                        Label {
                            id: exitSleepLbl
                            anchors.centerIn: parent
                            text: qsTr("Exit Sleep mode")
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: "#e6e6e9"
                        }
                        MouseArea {
                            id: exitSleepMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.setSleepMode(false)
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // COMMAND PALETTE (Ctrl+K / /)
    // =========================================================================
    CommandPalette {
        id: commandPalette
        backendObj: backend
        soundItems: backend.soundCatalog
        rightToLeft: win.rightToLeft
        backgroundColor: win.panelStrongBg
        foregroundColor: theme.foreground
        accentColor: theme.accent
        accentForegroundColor: theme.accentForeground
        textMutedColor: win.mutedText
        panelBgColor: win.panelBg
        panelInsetColor: win.panelInset
        borderColor: win.borderHairline
        cornerRadius: win.r

        onOpenSleepPopup: sleepPopup.open()
        onOpenFocusPopup: focusPopup.open()
        onOpenOneShotsPopup: oneShotsPopup.open()
        onOpenBreathingPopup: breathingPopup.open()
        onOpenWindowRulesPopup: windowRulesPopup.open()
        onOpenShortcutsPopup: help.open()
        onOpenImportDialog: sharePopup.open()
        onQuitRequested: Qt.quit()
    }

    // =========================================================================
    // OVERFLOW MENU (Settings, Warmth, Mixes, Modes, Shortcuts, Quit)
    // =========================================================================
    Popup {
        id: menuPopup
        objectName: "menuPopup"
        x: win.rightToLeft ? 16 : win.width - width - 16
        y: 54
        width: 308
        height: Math.min(contentCol.implicitHeight + 16, win.height - 64)
        modal: false
        focus: true
        padding: 8

        background: Rectangle {
            color: win.panelStrongBg
            border.color: win.borderHairline
            border.width: 1
            radius: win.r
        }

        component MenuToggleRow: Rectangle {
            id: toggleRow
            property string labelText: ""
            property bool checked: false
            signal toggled(bool value)

            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: win.corner(6)
            color: toggleMouse.containsMouse ? win.panelHover : "transparent"

            MouseArea {
                id: toggleMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: toggleRow.toggled(!toggleRow.checked)
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10

                Label {
                    Layout.fillWidth: true
                    text: toggleRow.labelText
                    font.pixelSize: 14
                    color: theme.foreground
                }

                BackdropSwitch {
                    checked: toggleRow.checked
                    onToggled: function(val) { toggleRow.toggled(val) }
                }
            }
        }

        component MenuActionRow: Rectangle {
            id: actionRow
            property string labelText: ""
            property string shortcutHint: ""
            property bool rowEnabled: true
            signal triggered()

            Layout.fillWidth: true
            Layout.preferredHeight: 36
            radius: win.corner(6)
            color: rowEnabled && actionMouse.containsMouse ? win.panelHover : "transparent"
            opacity: rowEnabled ? 1.0 : 0.42

            MouseArea {
                id: actionMouse
                anchors.fill: parent
                enabled: actionRow.rowEnabled
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: actionRow.triggered()
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10

                Label {
                    Layout.fillWidth: true
                    text: actionRow.labelText
                    font.pixelSize: 14
                    color: theme.foreground
                }

                Label {
                    visible: actionRow.shortcutHint.length > 0
                    text: actionRow.shortcutHint
                    font.pixelSize: 12
                    color: win.mutedText
                }
            }
        }

        Flickable {
            anchors.fill: parent
            clip: true
            contentHeight: contentCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: contentCol
                width: parent.width
                spacing: 2
                LayoutMirroring.enabled: win.rightToLeft
                LayoutMirroring.childrenInherit: true

                // Inline Global Warmth control
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 10
                    Layout.rightMargin: 10
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    spacing: 8

                    Label { text: qsTr("Warmth"); font.pixelSize: 14; color: theme.foreground }
                    Slider {
                        id: warmthSlider
                        objectName: "warmthSlider"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        from: 0.0
                        to: 1.0
                        stepSize: 0.05
                        value: backend.warmth
                        focusPolicy: Qt.NoFocus
                        Accessible.name: qsTr("Warmth")
                        onMoved: backend.setWarmth(value)
                    }
                    Label {
                        Layout.preferredWidth: 36
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(backend.warmth * 100) + "%"
                        font.pixelSize: 13
                        font.features: ({ "tnum": 1 })
                        color: win.mutedText
                    }
                }

                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: win.borderHairline }

                MenuToggleRow {
                    objectName: "autoplaySwitch"
                    labelText: qsTr("Autoplay on launch")
                    checked: backend.autoplay
                    onToggled: function(val) { backend.setAutoplay(val) }
                }
                MenuToggleRow {
                    objectName: "backgroundSwitch"
                    labelText: qsTr("Keep playing when closed")
                    checked: backend.keepPlayingOnClose
                    onToggled: function(val) { backend.setKeepPlayingOnClose(val) }
                }
                MenuToggleRow {
                    objectName: "reduceMotionSwitch"
                    labelText: qsTr("Reduce motion")
                    checked: backend.reduceMotion
                    onToggled: function(val) { backend.setReduceMotion(val) }
                }
                MenuToggleRow {
                    objectName: "driftSwitch"
                    labelText: qsTr("Drift mode")
                    checked: backend.driftMode
                    onToggled: function(val) { backend.setDriftMode(val) }
                }
                MenuToggleRow {
                    objectName: "duckingSwitch"
                    labelText: qsTr("Duck when media plays")
                    checked: backend.duckingEnabled
                    onToggled: function(val) { backend.setDuckingEnabled(val) }
                }
                MenuToggleRow {
                    objectName: "pauseOnLockSwitch"
                    labelText: qsTr("Pause on screen lock")
                    checked: backend.pauseOnLock
                    onToggled: function(val) { backend.setPauseOnLock(val) }
                }

                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; Layout.topMargin: 3; Layout.bottomMargin: 3; color: win.borderHairline }

                MenuActionRow {
                    objectName: "oneShotsMenuRow"
                    labelText: qsTr("Random one-shots")
                    shortcutHint: backend.oneShotsEnabled ? "●" : ""
                    onTriggered: { menuPopup.close(); oneShotsPopup.open() }
                }
                MenuActionRow {
                    objectName: "windowRulesMenuRow"
                    labelText: qsTr("Window-aware presets")
                    shortcutHint: backend.windowRulesEnabled ? "●" : ""
                    onTriggered: { menuPopup.close(); windowRulesPopup.open() }
                }
                MenuActionRow {
                    labelText: qsTr("Share or import mix…")
                    onTriggered: { menuPopup.close(); sharePopup.open() }
                }
                MenuActionRow {
                    labelText: qsTr("Save or rename mix…")
                    rowEnabled: backend.activeCount > 0
                    onTriggered: { menuPopup.close(); renamePopup.open() }
                }
                MenuActionRow {
                    labelText: qsTr("Surprise me")
                    shortcutHint: "R"
                    onTriggered: { menuPopup.close(); backend.surpriseMe() }
                }
                MenuActionRow {
                    labelText: qsTr("Focus session")
                    shortcutHint: "O"
                    onTriggered: { menuPopup.close(); focusPopup.open() }
                }
                MenuActionRow {
                    labelText: qsTr("Sleep timer")
                    shortcutHint: "T"
                    onTriggered: { menuPopup.close(); sleepPopup.open() }
                }
                MenuActionRow {
                    labelText: qsTr("Sleep mode")
                    shortcutHint: "N"
                    onTriggered: { menuPopup.close(); backend.setSleepMode(true) }
                }
                MenuActionRow {
                    labelText: qsTr("Breathing guide")
                    shortcutHint: "B"
                    onTriggered: { menuPopup.close(); breathingPopup.open() }
                }
                MenuActionRow {
                    labelText: qsTr("Mini mode")
                    shortcutHint: "Shift+M"
                    onTriggered: { menuPopup.close(); backend.toggleMiniMode() }
                }
                MenuActionRow {
                    labelText: qsTr("Add custom sound")
                    shortcutHint: "A"
                    onTriggered: { menuPopup.close(); backend.pickCustomSound() }
                }
                MenuActionRow {
                    objectName: "stopAllButton"
                    labelText: qsTr("Stop all sounds")
                    shortcutHint: "X"
                    rowEnabled: backend.activeCount > 0 || backend.playing
                    onTriggered: { backend.stopAll(); menuPopup.close() }
                }
                MenuActionRow {
                    labelText: qsTr("Keyboard shortcuts")
                    shortcutHint: "?"
                    onTriggered: { menuPopup.close(); help.open() }
                }

                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; Layout.topMargin: 3; Layout.bottomMargin: 3; color: win.borderHairline }

                MenuActionRow {
                    labelText: qsTr("Quit")
                    shortcutHint: "Q"
                    onTriggered: Qt.quit()
                }
            }
        }
    }

    // =========================================================================
    // SECONDARY POPUPS (Save/Rename, Share/Import + Recents, Sleep, Focus, One-Shots, Breathing, Window Rules, Help)
    // =========================================================================
    Popup {
        id: renamePopup
        objectName: "renamePopup"
        anchors.centerIn: Overlay.overlay
        width: Math.min(win.width - 28, 368)
        modal: true
        focus: true
        padding: 18

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
        background: Rectangle { color: win.panelStrongBg; border.color: win.borderHairline; border.width: 1; radius: win.r }
        onOpened: {
            mixRenameField.text = backend.currentPreset
            mixRenameField.forceActiveFocus()
            mixRenameField.selectAll()
        }

        ColumnLayout {
            width: parent.width
            spacing: 12
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label { text: qsTr("Save current mix…"); font.pixelSize: 17; font.weight: Font.DemiBold; color: theme.foreground }

            TextField {
                id: mixRenameField
                objectName: "presetNameField"
                Layout.fillWidth: true
                placeholderText: qsTr("Scene name")
                font.pixelSize: 14
                onAccepted: {
                    if (backend.savePreset(text)) {
                        text = ""
                        renamePopup.close()
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }
                BackdropPillButton { text: qsTr("Cancel"); onClicked: renamePopup.close() }
                BackdropPillButton {
                    objectName: "savePresetButton"
                    text: qsTr("Save")
                    primary: true
                    btnEnabled: mixRenameField.text.trim().length > 0 && backend.activeCount > 0
                    onClicked: {
                        if (backend.savePreset(mixRenameField.text)) {
                            mixRenameField.text = ""
                            renamePopup.close()
                        }
                    }
                }
            }
        }
    }

    Popup {
        id: sharePopup
        objectName: "sharePopup"
        anchors.centerIn: Overlay.overlay
        width: Math.min(win.width - 28, 388)
        modal: true
        focus: true
        padding: 18

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
        background: Rectangle { color: win.panelStrongBg; border.color: win.borderHairline; border.width: 1; radius: win.r }

        ColumnLayout {
            width: parent.width
            spacing: 10
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                Label { Layout.fillWidth: true; text: qsTr("Share mix"); font.pixelSize: 17; font.weight: Font.DemiBold; color: theme.foreground }
                Label {
                    id: shareStatusLabel
                    objectName: "shareStatusLabel"
                    visible: text.length > 0
                    font.pixelSize: 13
                    color: isError ? theme.colors.red : theme.accent
                    property bool isError: false
                }
                BackdropPillButton {
                    objectName: "copyMixButton"
                    text: qsTr("Copy mix")
                    btnEnabled: backend.activeCount > 0
                    onClicked: {
                        backend.copyMixToClipboard()
                        shareStatusLabel.isError = false
                        shareStatusLabel.text = qsTr("Copied")
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                TextField {
                    id: importMixField
                    objectName: "importMixField"
                    Layout.fillWidth: true
                    placeholderText: qsTr("Paste backdrop://…")
                    font.pixelSize: 14
                    onAccepted: {
                        if (backend.importMixString(text)) {
                            text = ""
                            shareStatusLabel.isError = false
                            shareStatusLabel.text = ""
                            sharePopup.close()
                        } else {
                            shareStatusLabel.isError = true
                            shareStatusLabel.text = qsTr("Invalid mix string")
                        }
                    }
                }

                BackdropPillButton {
                    objectName: "importMixButton"
                    text: qsTr("Import")
                    primary: true
                    btnEnabled: importMixField.text.trim().length > 0
                    onClicked: {
                        if (backend.importMixString(importMixField.text)) {
                            importMixField.text = ""
                            shareStatusLabel.isError = false
                            shareStatusLabel.text = ""
                            sharePopup.close()
                        } else {
                            shareStatusLabel.isError = true
                            shareStatusLabel.text = qsTr("Invalid mix string")
                        }
                    }
                }
            }

            Rectangle { visible: backend.recentMixes.length > 0; Layout.fillWidth: true; Layout.preferredHeight: 1; color: win.borderHairline }

            RowLayout {
                visible: backend.recentMixes.length > 0
                Layout.fillWidth: true
                Label { Layout.fillWidth: true; text: qsTr("Recent mixes"); font.pixelSize: 13; font.weight: Font.DemiBold; color: win.mutedText }
                ToolButton { padding: 3; focusPolicy: Qt.NoFocus; text: qsTr("Clear"); font.pixelSize: 12; onClicked: backend.clearRecentMixes() }
            }

            Repeater {
                model: backend.recentMixes
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: win.corner(5)
                    color: recHover.containsMouse ? win.panelHover : "transparent"

                    MouseArea {
                        id: recHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { backend.applyRecentMix(modelData.index); sharePopup.close() }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        Label { Layout.fillWidth: true; elide: Text.ElideRight; text: modelData.label; font.pixelSize: 14; color: theme.foreground }
                        Label { text: String(modelData.soundCount); font.pixelSize: 13; font.features: ({ "tnum": 1 }); color: win.mutedText }
                    }
                }
            }
        }
    }

    Popup {
        id: sleepPopup
        objectName: "sleepPopup"
        anchors.centerIn: Overlay.overlay
        width: Math.min(win.width - 28, 344)
        modal: true
        focus: true
        padding: 20
        property int customMinutes: 20

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
        background: Rectangle { color: win.panelStrongBg; border.color: win.borderHairline; border.width: 1; radius: win.r }

        ColumnLayout {
            width: parent.width
            spacing: 14
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Label { text: qsTr("Sleep timer"); font.pixelSize: 18; font.weight: Font.DemiBold; color: theme.foreground }
                Label {
                    color: backend.sleepTimerActive ? theme.accent : win.mutedText
                    font.pixelSize: 14
                    font.features: ({ "tnum": 1 })
                    text: backend.sleepTimerActive
                        ? qsTr("Fading out in %1").arg(win.formatCountdown(backend.sleepRemainingSeconds))
                        : qsTr("Fade out and pause automatically")
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: 8
                rowSpacing: 8

                Repeater {
                    model: [15, 25, 30, 45, 50, 60]
                    delegate: Rectangle {
                        id: presetPad
                        required property int modelData
                        objectName: "timerPreset_" + modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        radius: win.corner(7)
                        color: padMouse.containsMouse ? win.accentTint : win.panelInset
                        border.width: 1
                        border.color: padMouse.containsMouse ? theme.accent : win.borderHairline

                        Label {
                            anchors.centerIn: parent
                            text: qsTr("%Ln min", "", presetPad.modelData)
                            font.pixelSize: 14
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            color: padMouse.containsMouse ? theme.accent : theme.foreground
                        }

                        MouseArea {
                            id: padMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { backend.startSleepTimer(presetPad.modelData); sleepPopup.close() }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: win.corner(7)
                    color: win.panelInset
                    border.width: 1
                    border.color: customMinutesInput.activeFocus ? theme.accent : win.borderHairline

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4

                        ToolButton {
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28; padding: 0; focusPolicy: Qt.NoFocus; text: "−"
                            onClicked: {
                                sleepPopup.customMinutes = Math.max(1, sleepPopup.customMinutes - 5)
                                customMinutesInput.text = String(sleepPopup.customMinutes)
                            }
                        }

                        TextInput {
                            id: customMinutesInput
                            objectName: "customMinutesSpin"
                            Layout.fillWidth: true
                            horizontalAlignment: TextInput.AlignHCenter
                            verticalAlignment: TextInput.AlignVCenter
                            color: theme.foreground
                            font.pixelSize: 15
                            font.weight: Font.Medium
                            validator: IntValidator { bottom: 1; top: 480 }
                            text: String(sleepPopup.customMinutes)
                            Accessible.name: qsTr("Custom minutes")
                            onTextEdited: {
                                const parsed = parseInt(text, 10)
                                if (!isNaN(parsed) && parsed >= 1 && parsed <= 480)
                                    sleepPopup.customMinutes = parsed
                            }
                            onAccepted: { backend.startSleepTimer(sleepPopup.customMinutes); sleepPopup.close() }
                        }

                        ToolButton {
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28; padding: 0; focusPolicy: Qt.NoFocus; text: "+"
                            onClicked: {
                                sleepPopup.customMinutes = Math.min(480, sleepPopup.customMinutes + 5)
                                customMinutesInput.text = String(sleepPopup.customMinutes)
                            }
                        }
                    }
                }

                BackdropPillButton {
                    objectName: "startCustomTimerButton"
                    text: qsTr("Start")
                    primary: true
                    onClicked: { backend.startSleepTimer(sleepPopup.customMinutes); sleepPopup.close() }
                }
            }

            BackdropPillButton {
                objectName: "cancelTimerButton"
                visible: backend.sleepTimerActive
                Layout.fillWidth: true
                text: qsTr("Cancel timer")
                danger: true
                onClicked: { backend.cancelSleepTimer(); sleepPopup.close() }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: win.borderHairline }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Label { text: qsTr("Gentle fade"); font.pixelSize: 13; font.weight: Font.Medium; color: win.mutedText }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: [0, 30, 45, 60]
                        delegate: Rectangle {
                            required property int modelData
                            readonly property bool chosen: backend.sleepGentleFadeMinutes === modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: win.corner(6)
                            color: chosen ? win.accentTint : win.panelInset
                            border.width: 1
                            border.color: chosen ? theme.accent : win.borderHairline
                            Label {
                                anchors.centerIn: parent
                                text: modelData === 0 ? qsTr("Off") : qsTr("%Ln min", "", modelData)
                                font.pixelSize: 13
                                color: chosen ? theme.accent : theme.foreground
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.setSleepGentleFadeMinutes(modelData) }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label { Layout.fillWidth: true; text: qsTr("Wake me"); font.pixelSize: 14; color: theme.foreground }
                BackdropStepper {
                    Layout.preferredWidth: 108
                    stepperEnabled: backend.wakeEnabled
                    accentValue: backend.wakeEnabled
                    valueText: win.formatClock(backend.wakeHour, backend.wakeMinute)
                    onDecrement: {
                        let mins = backend.wakeHour * 60 + backend.wakeMinute - 15
                        if (mins < 0) mins += 1440
                        backend.setWakeTime(Math.floor(mins / 60), mins % 60)
                    }
                    onIncrement: {
                        const mins = (backend.wakeHour * 60 + backend.wakeMinute + 15) % 1440
                        backend.setWakeTime(Math.floor(mins / 60), mins % 60)
                    }
                }
                BackdropSwitch {
                    objectName: "wakeSwitch"
                    checked: backend.wakeEnabled
                    onToggled: function(val) { backend.setWakeEnabled(val) }
                }
            }

            BackdropPillButton {
                objectName: "enterSleepModeButton"
                Layout.fillWidth: true
                text: qsTr("Sleep mode")
                onClicked: { sleepPopup.close(); backend.setSleepMode(true) }
            }
        }
    }

    Popup {
        id: focusPopup
        objectName: "focusPopup"
        anchors.centerIn: Overlay.overlay
        width: Math.min(win.width - 28, 400)
        modal: true
        focus: true
        padding: 20

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
        background: Rectangle { color: win.panelStrongBg; border.color: win.borderHairline; border.width: 1; radius: win.r }

        ColumnLayout {
            width: parent.width
            spacing: 12
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Label {
                        Layout.fillWidth: true
                        text: backend.focusActive
                            ? win.focusStageLabel(backend.focusStage) + " · " + win.formatCountdown(backend.focusRemainingSeconds)
                            : qsTr("Focus session")
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                        color: backend.focusActive ? theme.accent : theme.foreground
                    }
                    Label {
                        Layout.fillWidth: true
                        text: backend.focusActive
                            ? qsTr("Cycle %1 of %2").arg(backend.focusCycle).arg(backend.focusLongBreakInterval)
                            : qsTr("Timed focus and break intervals")
                        font.pixelSize: 14
                        color: win.mutedText
                    }
                }

                BackdropPillButton { visible: backend.focusActive; text: qsTr("Skip"); onClicked: backend.skipFocusStage() }
                BackdropPillButton {
                    objectName: "focusStartStopButton"
                    text: backend.focusActive ? qsTr("Stop") : qsTr("Start")
                    primary: !backend.focusActive
                    danger: backend.focusActive
                    onClicked: backend.focusActive ? backend.stopFocusSession() : backend.startFocusSession()
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: win.borderHairline }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 12
                rowSpacing: 8

                Label { text: qsTr("Work (min)"); font.pixelSize: 14; color: win.mutedText }
                BackdropStepper { Layout.alignment: Qt.AlignRight; valueText: String(backend.focusWorkMinutes); onDecrement: backend.setFocusWorkMinutes(backend.focusWorkMinutes - 5); onIncrement: backend.setFocusWorkMinutes(backend.focusWorkMinutes + 5) }

                Label { text: qsTr("Break (min)"); font.pixelSize: 14; color: win.mutedText }
                BackdropStepper { Layout.alignment: Qt.AlignRight; valueText: String(backend.focusBreakMinutes); onDecrement: backend.setFocusBreakMinutes(backend.focusBreakMinutes - 1); onIncrement: backend.setFocusBreakMinutes(backend.focusBreakMinutes + 1) }

                Label { text: qsTr("Long break (min)"); font.pixelSize: 14; color: win.mutedText }
                BackdropStepper { Layout.alignment: Qt.AlignRight; valueText: String(backend.focusLongBreakMinutes); onDecrement: backend.setFocusLongBreakMinutes(backend.focusLongBreakMinutes - 5); onIncrement: backend.setFocusLongBreakMinutes(backend.focusLongBreakMinutes + 5) }

                Label { text: qsTr("Work preset"); font.pixelSize: 14; color: win.mutedText }
                BackdropComboBox { Layout.fillWidth: true; model: win.presetNames(); currentIndex: Math.max(0, model.indexOf(backend.focusWorkPreset)); onActivated: backend.setFocusWorkPreset(currentText) }

                Label { text: qsTr("Break preset"); font.pixelSize: 14; color: win.mutedText }
                BackdropComboBox { Layout.fillWidth: true; model: win.presetNames(); currentIndex: Math.max(0, model.indexOf(backend.focusBreakPreset)); onActivated: backend.setFocusBreakPreset(currentText) }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: win.borderHairline }

            RowLayout {
                Layout.fillWidth: true
                Label { Layout.fillWidth: true; text: qsTr("Transition chime"); font.pixelSize: 14; color: theme.foreground }
                BackdropSwitch { checked: backend.focusChimeEnabled; onToggled: function(v) { backend.setFocusChimeEnabled(v) } }
            }
            RowLayout {
                Layout.fillWidth: true
                Label { Layout.fillWidth: true; text: qsTr("Desktop notification"); font.pixelSize: 14; color: theme.foreground }
                BackdropSwitch { checked: backend.focusNotifyEnabled; onToggled: function(v) { backend.setFocusNotifyEnabled(v) } }
            }
        }
    }

    Popup {
        id: oneShotsPopup
        objectName: "oneShotsPopup"
        anchors.centerIn: Overlay.overlay
        width: Math.min(win.width - 28, 360)
        modal: true
        focus: true
        padding: 18

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
        background: Rectangle { color: win.panelStrongBg; border.color: win.borderHairline; border.width: 1; radius: win.r }

        ColumnLayout {
            width: parent.width
            spacing: 12
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Label { text: qsTr("Random one-shots"); font.pixelSize: 17; font.weight: Font.DemiBold; color: theme.foreground }
                    Label { text: qsTr("Layer occasional nature events"); font.pixelSize: 14; color: win.mutedText }
                }
                BackdropSwitch { objectName: "oneShotsSwitch"; checked: backend.oneShotsEnabled; onToggled: function(v) { backend.setOneShotsEnabled(v) } }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: win.borderHairline }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label { text: qsTr("Intensity"); font.pixelSize: 14; color: theme.foreground }
                Slider {
                    objectName: "oneShotsIntensitySlider"
                    Layout.fillWidth: true
                    enabled: backend.oneShotsEnabled
                    from: 0.0; to: 1.0; stepSize: 0.05
                    value: backend.oneShotsIntensity
                    focusPolicy: Qt.NoFocus
                    onMoved: backend.setOneShotsIntensity(value)
                }
                Label { text: Math.round(backend.oneShotsIntensity * 100) + "%"; font.pixelSize: 13; font.features: ({ "tnum": 1 }); color: win.mutedText }
            }

            Repeater {
                model: [
                    { id: "distant_thunder", label: qsTr("Distant Thunder") },
                    { id: "bird_call", label: qsTr("Bird Call") },
                    { id: "cricket_burst", label: qsTr("Cricket Burst") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Label { Layout.fillWidth: true; text: modelData.label; font.pixelSize: 14; color: backend.oneShotsEnabled ? theme.foreground : win.mutedText }
                    BackdropSwitch {
                        enabled: backend.oneShotsEnabled
                        checked: !!backend.oneShotEvents[modelData.id]
                        onToggled: function(v) { backend.setOneShotEventEnabled(modelData.id, v) }
                    }
                }
            }
        }
    }

    Popup {
        id: breathingPopup
        objectName: "breathingPopup"
        anchors.centerIn: Overlay.overlay
        width: Math.min(win.width - 28, 320)
        modal: true
        focus: true
        padding: 20

        property string pattern: "478"
        property real phaseElapsed: 0.0
        property int stageIndex: 0
        property real circleScale: 0.55

        readonly property var stages: pattern === "478"
            ? [
                { label: qsTr("Inhale"), secs: 4, from: 0.50, to: 1.0 },
                { label: qsTr("Hold"), secs: 7, from: 1.0, to: 1.0 },
                { label: qsTr("Exhale"), secs: 8, from: 1.0, to: 0.50 }
            ]
            : [
                { label: qsTr("Inhale"), secs: 4, from: 0.50, to: 1.0 },
                { label: qsTr("Hold"), secs: 4, from: 1.0, to: 1.0 },
                { label: qsTr("Exhale"), secs: 4, from: 1.0, to: 0.50 },
                { label: qsTr("Hold"), secs: 4, from: 0.50, to: 0.50 }
            ]

        onOpened: { phaseElapsed = 0.0; stageIndex = 0; circleScale = 0.50 }

        Timer {
            interval: 50
            repeat: true
            running: breathingPopup.opened && win.visible
            onTriggered: {
                const list = breathingPopup.stages
                if (breathingPopup.stageIndex >= list.length)
                    breathingPopup.stageIndex = 0
                const st = list[breathingPopup.stageIndex]
                breathingPopup.phaseElapsed += 0.05
                if (breathingPopup.phaseElapsed >= st.secs) {
                    breathingPopup.phaseElapsed = 0.0
                    breathingPopup.stageIndex = (breathingPopup.stageIndex + 1) % list.length
                }
                const cur = list[breathingPopup.stageIndex]
                const t = Math.min(1.0, breathingPopup.phaseElapsed / cur.secs)
                const smooth = 0.5 - 0.5 * Math.cos(t * Math.PI)
                breathingPopup.circleScale = cur.from + (cur.to - cur.from) * smooth
            }
        }

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
        background: Rectangle { color: win.panelStrongBg; border.color: win.borderHairline; border.width: 1; radius: win.r }

        ColumnLayout {
            width: parent.width
            spacing: 14
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                Label { Layout.fillWidth: true; text: qsTr("Breathing guide"); font.pixelSize: 17; font.weight: Font.DemiBold; color: theme.foreground }
                RowLayout {
                    spacing: 6
                    Repeater {
                        model: [{ id: "478", label: "4-7-8" }, { id: "box", label: qsTr("Box") }]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool chosen: breathingPopup.pattern === modelData.id
                            Layout.preferredWidth: patLbl.implicitWidth + 16
                            Layout.preferredHeight: 30
                            radius: win.corner(6)
                            color: chosen ? win.accentTint : win.panelInset
                            border.width: 1
                            border.color: chosen ? theme.accent : win.borderHairline
                            Label { id: patLbl; anchors.centerIn: parent; text: modelData.label; font.pixelSize: 13; color: chosen ? theme.accent : theme.foreground }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { breathingPopup.pattern = modelData.id; breathingPopup.stageIndex = 0; breathingPopup.phaseElapsed = 0.0 }
                            }
                        }
                    }
                }
            }

            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 164
                Layout.preferredHeight: 164

                Rectangle {
                    anchors.centerIn: parent
                    width: 152; height: 152; radius: 76
                    color: win.accentTint
                    border.width: 2
                    border.color: theme.accent
                    scale: win.reduceMotion ? 0.85 : breathingPopup.circleScale
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 2
                    Label { Layout.alignment: Qt.AlignHCenter; text: breathingPopup.stages[breathingPopup.stageIndex].label; font.pixelSize: 16; font.weight: Font.DemiBold; color: theme.foreground }
                    Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: String(Math.max(1, Math.ceil(breathingPopup.stages[breathingPopup.stageIndex].secs - breathingPopup.phaseElapsed)))
                        font.pixelSize: 24
                        font.weight: Font.Light
                        font.features: ({ "tnum": 1 })
                        color: theme.accent
                    }
                }
            }
        }
    }

    Popup {
        id: windowRulesPopup
        objectName: "windowRulesPopup"
        anchors.centerIn: Overlay.overlay
        width: Math.min(win.width - 28, 420)
        modal: true
        focus: true
        padding: 18

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
        background: Rectangle { color: win.panelStrongBg; border.color: win.borderHairline; border.width: 1; radius: win.r }

        ColumnLayout {
            width: parent.width
            spacing: 12
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Label { text: qsTr("Window-aware presets"); font.pixelSize: 17; font.weight: Font.DemiBold; color: theme.foreground }
                    Label { text: qsTr("Switch presets when a window is focused"); font.pixelSize: 13; color: win.mutedText }
                }
                BackdropSwitch { objectName: "windowRulesSwitch"; checked: backend.windowRulesEnabled; onToggled: function(v) { backend.setWindowRulesEnabled(v) } }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: win.borderHairline }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                TextField {
                    id: windowClassField
                    objectName: "windowClassField"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    placeholderText: qsTr("Window class (e.g. code)")
                    font.pixelSize: 13
                    onAccepted: {
                        if (backend.addWindowRule(text, windowRulePresetCombo.currentText))
                            text = ""
                    }
                }
                BackdropComboBox {
                    id: windowRulePresetCombo
                    objectName: "windowRulePresetCombo"
                    Layout.preferredWidth: 132
                    model: win.presetNames()
                }
                BackdropPillButton {
                    objectName: "addWindowRuleButton"
                    text: qsTr("Add")
                    primary: true
                    btnEnabled: windowClassField.text.trim().length > 0 && windowRulePresetCombo.currentText.length > 0
                    onClicked: {
                        if (backend.addWindowRule(windowClassField.text, windowRulePresetCombo.currentText))
                            windowClassField.text = ""
                    }
                }
            }

            Label {
                visible: backend.windowRules.length === 0
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("No window rules yet")
                font.pixelSize: 14
                color: win.mutedText
            }

            Repeater {
                model: backend.windowRules
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: win.corner(6)
                    color: win.panelInset
                    border.width: 1
                    border.color: win.borderHairline

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 6
                        spacing: 8
                        Label { Layout.fillWidth: true; elide: Text.ElideRight; text: modelData.windowClass; font.pixelSize: 14; font.weight: Font.Medium; color: theme.foreground }
                        Label { text: "→"; font.pixelSize: 13; color: win.mutedText }
                        Label { Layout.maximumWidth: 132; elide: Text.ElideRight; text: modelData.presetName; font.pixelSize: 14; color: theme.accent }
                        ToolButton { Layout.preferredWidth: 26; Layout.preferredHeight: 26; padding: 0; focusPolicy: Qt.NoFocus; text: "×"; onClicked: backend.removeWindowRule(modelData.windowClass) }
                    }
                }
            }
        }
    }

    Popup {
        id: help
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        width: Math.min(win.width - 28, 420)
        modal: true
        focus: true
        padding: 20

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
        background: Rectangle { color: win.panelStrongBg; border.color: win.borderHairline; border.width: 1; radius: win.r }

        ColumnLayout {
            width: parent.width
            spacing: 8
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label { text: qsTr("Keyboard shortcuts"); font.pixelSize: 17; font.weight: Font.DemiBold; Layout.bottomMargin: 4; color: theme.foreground }

            Repeater {
                model: [
                    { keys: "Space", action: qsTr("Play or pause") },
                    { keys: "Ctrl+K / /", action: qsTr("Command palette / add sound") },
                    { keys: "1–9", action: qsTr("Toggle active layer") },
                    { keys: "Ctrl+1–9 / P", action: qsTr("Switch scene presets") },
                    { keys: "M", action: qsTr("Mute or unmute master") },
                    { keys: "Shift+M", action: qsTr("Mini mode") },
                    { keys: "Arrows / H, L", action: qsTr("Adjust focused layer volume") },
                    { keys: "Home / End", action: qsTr("Set layer volume 0% / 100%") },
                    { keys: "+ / -", action: qsTr("Adjust master volume") },
                    { keys: "R", action: qsTr("Surprise me") },
                    { keys: "A", action: qsTr("Add custom sound") },
                    { keys: "X", action: qsTr("Stop all sounds") },
                    { keys: "T", action: qsTr("Sleep timer") },
                    { keys: "O", action: qsTr("Focus session") },
                    { keys: "N", action: qsTr("Sleep mode") },
                    { keys: "B", action: qsTr("Breathing guide") },
                    { keys: "?", action: qsTr("Show or hide the shortcuts") },
                    { keys: "Q", action: qsTr("Quit") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 14
                    Label { Layout.preferredWidth: 122; text: modelData.keys; font.pixelSize: 13; font.bold: true; color: theme.accent }
                    Label { Layout.fillWidth: true; text: modelData.action; font.pixelSize: 13; color: theme.foreground }
                }
            }
        }
    }
}
