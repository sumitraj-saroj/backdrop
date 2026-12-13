import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Effects
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: backend.miniMode ? 480 : backend.windowWidth
    height: backend.miniMode ? 68 : backend.windowHeight
    minimumWidth: backend.miniMode ? 360 : 460
    minimumHeight: backend.miniMode ? 64 : 460
    visible: true
    title: "Backdrop"
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property bool textInputFocused: presetNameField.activeFocus || customMinutesInput.activeFocus || importMixField.activeFocus || windowClassField.activeFocus
    readonly property bool shortcutsEnabled: !textInputFocused && !sleepPopup.opened && !oneShotsPopup.opened && !focusPopup.opened && !breathingPopup.opened && !windowRulesPopup.opened && !help.opened && !backend.sleepMode
    readonly property bool gridShortcutsEnabled: shortcutsEnabled && !backend.miniMode
    property real ambientPhase: 0.0

    function syncWindowMode() {
        if (backend.miniMode) {
            win.minimumWidth = 360
            win.minimumHeight = 64
            win.width = Math.max(460, win.width)
            win.height = 68
        } else {
            win.minimumWidth = 460
            win.minimumHeight = 460
            win.width = backend.windowWidth
            win.height = backend.windowHeight
        }
    }

    Component.onCompleted: syncWindowMode()

    Connections {
        target: backend
        function onMiniModeChanged() {
            win.syncWindowMode()
        }
    }

    Timer {
        id: wheelScrollPauseTimer
        interval: 140
        repeat: false
    }

    // Single shared animation timer; runs only while actively playing, visible, and not scrolling.
    Timer {
        id: ambientTimer
        interval: 33
        repeat: true
        running: !backend.miniMode && !backend.sleepMode && backend.playing && win.visible
            && !backend.reduceMotion && backend.activeCount > 0
            && !soundGrid.moving && !wheelScrollAnim.running && !wheelScrollPauseTimer.running
        onTriggered: win.ambientPhase = (win.ambientPhase + 0.04) % 10000
    }

    // Omarchy-native tonal hierarchy derived live from colors.toml.
    readonly property color tileRestSurface: theme.light
        ? Qt.rgba(0, 0, 0, 0.025)
        : Qt.rgba(1, 1, 1, 0.026)
    readonly property color tileHoverSurface: theme.light
        ? Qt.rgba(0, 0, 0, 0.055)
        : Qt.rgba(1, 1, 1, 0.062)
    readonly property color tileActiveSurface: theme.light
        ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.095)
        : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.115)
    readonly property color tileBorderRest: theme.light
        ? Qt.rgba(0, 0, 0, 0.06)
        : Qt.rgba(1, 1, 1, 0.055)
    readonly property color tileBorderActive: theme.light
        ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.34)
        : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.38)
    readonly property color activeHaloInner: theme.light
        ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
        : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.22)
    readonly property color activeHaloOuter: theme.light
        ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.07)
        : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.09)
    readonly property color dockSurface: theme.light
        ? Qt.rgba(1, 1, 1, 0.86)
        : (theme.colors.dark_background ? theme.colors.dark_background : Qt.darker(theme.background, 1.25))
    readonly property color dockBorder: theme.light
        ? Qt.rgba(0, 0, 0, 0.10)
        : Qt.rgba(1, 1, 1, 0.09)
    readonly property color hairline: theme.light
        ? Qt.rgba(0, 0, 0, 0.08)
        : Qt.rgba(1, 1, 1, 0.07)
    readonly property color mutedText: theme.light
        ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.60)
        : Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.62)
    readonly property color subtleText: theme.light
        ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.42)
        : Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.44)
    readonly property color inactiveTrack: theme.light
        ? Qt.rgba(0, 0, 0, 0.11)
        : Qt.rgba(1, 1, 1, 0.11)
    readonly property color inactiveFill: theme.light
        ? Qt.rgba(0, 0, 0, 0.24)
        : Qt.rgba(1, 1, 1, 0.26)
    readonly property int cardRadius: theme.radius > 0 ? Math.max(theme.radius, 12) : 14

    onWidthChanged: backend.setWindowSize(width, height)
    onHeightChanged: backend.setWindowSize(width, height)
    onClosing: function(close) {
        if (backend.keepPlayingOnClose && backend.playing) {
            close.accepted = false
            win.hide()
        } else {
            Qt.quit()
        }
    }

    function formatCountdown(totalSeconds) {
        const _lang = translator.language
        const mins = Math.floor(totalSeconds / 60)
        const secs = totalSeconds % 60
        const pad = secs < 10 ? "0" + secs : "" + secs
        return mins + ":" + pad
    }

    function formatPercent(value) {
        const _lang = translator.language
        return Math.round(value * 100).toLocaleString(Qt.locale(), 'f', 0) + "%"
    }

    function formatClock(hour, minute) {
        const h = hour < 10 ? "0" + hour : "" + hour
        const m = minute < 10 ? "0" + minute : "" + minute
        return h + ":" + m
    }

    function focusStageLabel(stage) {
        if (stage === "work") return qsTr("Focus")
        if (stage === "break") return qsTr("Break")
        if (stage === "long_break") return qsTr("Long break")
        return qsTr("Focus")
    }

    function presetNames() {
        const list = []
        for (let i = 0; i < backend.presets.length; ++i)
            list.push(backend.presets[i].name)
        return list
    }

    function selectedSoundId() {
        const idx = soundGrid.currentIndex
        if (idx < 0 || idx >= soundGrid.count)
            return ""
        return backend.sounds.data(backend.sounds.index(idx, 0), Qt.UserRole + 1)
    }

    function adjustSelectedVolume(delta) {
        const idx = soundGrid.currentIndex
        if (idx < 0 || idx >= soundGrid.count)
            return
        const id = backend.sounds.data(backend.sounds.index(idx, 0), Qt.UserRole + 1)
        const vol = backend.sounds.data(backend.sounds.index(idx, 0), Qt.UserRole + 6)
        backend.setSoundVolume(id, vol + delta)
    }

    function moveSelection(delta) {
        const next = Math.max(0, Math.min(soundGrid.count - 1, soundGrid.currentIndex + delta))
        soundGrid.currentIndex = next
    }

    Shortcut { sequence: "?"; enabled: !win.textInputFocused && !sleepPopup.opened; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Q"; enabled: win.shortcutsEnabled; onActivated: Qt.quit() }
    Shortcut { sequence: "Space"; enabled: win.shortcutsEnabled; onActivated: backend.togglePlayback() }
    Shortcut { sequence: "X"; enabled: win.shortcutsEnabled; onActivated: backend.stopAll() }
    Shortcut { sequence: "Escape"; enabled: backend.sleepMode; onActivated: backend.setSleepMode(false) }
    Shortcut { sequence: "T"; enabled: !win.textInputFocused && !help.opened && !backend.miniMode && !backend.sleepMode; onActivated: sleepPopup.opened ? sleepPopup.close() : sleepPopup.open() }
    Shortcut { sequence: "O"; enabled: !win.textInputFocused && !help.opened && !backend.miniMode && !backend.sleepMode; onActivated: focusPopup.opened ? focusPopup.close() : focusPopup.open() }
    Shortcut { sequence: "B"; enabled: !win.textInputFocused && !help.opened && !backend.miniMode && !backend.sleepMode; onActivated: breathingPopup.opened ? breathingPopup.close() : breathingPopup.open() }
    Shortcut { sequence: "N"; enabled: !win.textInputFocused && !help.opened && !backend.miniMode && !sleepPopup.opened && !focusPopup.opened && !breathingPopup.opened; onActivated: backend.setSleepMode(!backend.sleepMode) }
    Shortcut { sequence: "P"; enabled: win.gridShortcutsEnabled; onActivated: presetsPopup.opened ? presetsPopup.close() : presetsPopup.open() }
    Shortcut { sequence: "F"; enabled: win.gridShortcutsEnabled; onActivated: backend.setActiveOnly(!backend.activeOnly) }
    Shortcut { sequence: "R"; enabled: win.shortcutsEnabled; onActivated: backend.surpriseMe() }
    Shortcut { sequence: "M"; enabled: win.shortcutsEnabled; onActivated: backend.toggleMiniMode() }
    Shortcut { sequence: "A"; enabled: win.gridShortcutsEnabled; onActivated: backend.pickCustomSound() }
    Shortcut {
        sequence: "S"
        enabled: win.gridShortcutsEnabled
        onActivated: {
            const id = win.selectedSoundId()
            if (id.length > 0)
                backend.soloSound(id)
        }
    }
    Shortcut { sequence: "Right"; enabled: win.gridShortcutsEnabled; onActivated: win.moveSelection(win.rightToLeft ? -1 : 1) }
    Shortcut { sequence: "Left"; enabled: win.gridShortcutsEnabled; onActivated: win.moveSelection(win.rightToLeft ? 1 : -1) }
    Shortcut { sequence: "Down"; enabled: win.gridShortcutsEnabled; onActivated: win.moveSelection(soundGrid.columns) }
    Shortcut { sequence: "Up"; enabled: win.gridShortcutsEnabled; onActivated: win.moveSelection(-soundGrid.columns) }
    Shortcut { sequence: "J"; enabled: win.gridShortcutsEnabled; onActivated: win.moveSelection(1) }
    Shortcut { sequence: "K"; enabled: win.gridShortcutsEnabled; onActivated: win.moveSelection(-1) }
    Shortcut { sequence: "H"; enabled: win.gridShortcutsEnabled; onActivated: win.adjustSelectedVolume(-0.05) }
    Shortcut { sequence: "L"; enabled: win.gridShortcutsEnabled; onActivated: win.adjustSelectedVolume(0.05) }
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: win.gridShortcutsEnabled
        onActivated: {
            const id = win.selectedSoundId()
            if (id.length > 0)
                backend.toggleSound(id)
        }
    }
    Shortcut { sequences: ["+", "="]; enabled: win.shortcutsEnabled; onActivated: backend.setMasterVolume(backend.masterVolume + 0.05) }
    Shortcut { sequence: "-"; enabled: win.shortcutsEnabled; onActivated: backend.setMasterVolume(backend.masterVolume - 0.05) }
    Shortcut { sequence: "1"; enabled: win.shortcutsEnabled; onActivated: backend.applyPresetByIndex(0) }
    Shortcut { sequence: "2"; enabled: win.shortcutsEnabled; onActivated: backend.applyPresetByIndex(1) }
    Shortcut { sequence: "3"; enabled: win.shortcutsEnabled; onActivated: backend.applyPresetByIndex(2) }
    Shortcut { sequence: "4"; enabled: win.shortcutsEnabled; onActivated: backend.applyPresetByIndex(3) }
    Shortcut { sequence: "5"; enabled: win.shortcutsEnabled; onActivated: backend.applyPresetByIndex(4) }
    Shortcut { sequence: "6"; enabled: win.shortcutsEnabled; onActivated: backend.applyPresetByIndex(5) }
    Shortcut { sequence: "7"; enabled: win.shortcutsEnabled; onActivated: backend.applyPresetByIndex(6) }
    Shortcut { sequence: "8"; enabled: win.shortcutsEnabled; onActivated: backend.applyPresetByIndex(7) }
    Shortcut { sequence: "9"; enabled: win.shortcutsEnabled; onActivated: backend.applyPresetByIndex(8) }

    component TintedIcon: Item {
        id: iconRoot
        property url source
        property color color: theme.foreground
        property int iconSize: 28

        implicitWidth: iconSize
        implicitHeight: iconSize

        Image {
            id: img
            anchors.fill: parent
            source: iconRoot.source
            sourceSize.width: iconRoot.iconSize * 2
            sourceSize.height: iconRoot.iconSize * 2
            smooth: true
            visible: false
        }

        MultiEffect {
            anchors.fill: img
            source: img
            colorization: 1.0
            colorizationColor: iconRoot.color
        }
    }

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
            color: swRoot.checked ? theme.accent : win.inactiveTrack

            Behavior on color { ColorAnimation { duration: backend.reduceMotion ? 0 : 140 } }

            Rectangle {
                width: 14
                height: 14
                radius: 7
                anchors.verticalCenter: parent.verticalCenter
                x: win.rightToLeft
                    ? (swRoot.checked ? 3 : parent.width - width - 3)
                    : (swRoot.checked ? parent.width - width - 3 : 3)
                color: swRoot.checked ? theme.accentForeground : theme.foreground
                opacity: swRoot.checked ? 1.0 : 0.78

                Behavior on x { NumberAnimation { duration: backend.reduceMotion ? 0 : 140; easing.type: Easing.OutCubic } }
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

        implicitWidth: Math.max(68, pillBtnLabel.implicitWidth + 28)
        implicitHeight: 34
        radius: 17
        opacity: btnEnabled ? (pillBtnMouse.pressed ? 0.84 : 1.0) : 0.42
        color: primary
            ? theme.accent
            : (danger
                ? (pillBtnMouse.containsMouse
                    ? Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.22)
                    : Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.13))
                : (pillBtnMouse.containsMouse ? win.tileHoverSurface : win.tileRestSurface))
        border.width: primary ? 0 : 1
        border.color: danger
            ? Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.35)
            : win.tileBorderRest

        Behavior on color { ColorAnimation { duration: backend.reduceMotion ? 0 : 130 } }

        Label {
            id: pillBtnLabel
            anchors.centerIn: parent
            text: pillBtn.text
            font.pixelSize: 13
            font.weight: Font.Medium
            color: pillBtn.primary
                ? theme.accentForeground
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

        implicitWidth: 112
        implicitHeight: 32
        radius: 16
        color: win.tileRestSurface
        border.width: 1
        border.color: win.tileBorderRest
        opacity: stepperEnabled ? 1.0 : 0.45

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 3
            anchors.rightMargin: 3
            spacing: 2

            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                color: stepper.stepperEnabled && decMouse.containsMouse ? win.tileHoverSurface : "transparent"

                Label {
                    anchors.centerIn: parent
                    text: "−"
                    font.pixelSize: 14
                    color: theme.foreground
                }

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
                font.pixelSize: 13
                font.weight: Font.Medium
                color: stepper.accentValue ? theme.accent : theme.foreground
            }

            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                color: stepper.stepperEnabled && incMouse.containsMouse ? win.tileHoverSurface : "transparent"

                Label {
                    anchors.centerIn: parent
                    text: "+"
                    font.pixelSize: 14
                    color: theme.foreground
                }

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
        implicitHeight: 34
        font.pixelSize: 13
        focusPolicy: Qt.NoFocus

        background: Rectangle {
            radius: 9
            color: combo.hovered || combo.popup.visible ? win.tileHoverSurface : win.tileRestSurface
            border.width: 1
            border.color: combo.popup.visible ? theme.accent : win.tileBorderRest
        }

        contentItem: Label {
            leftPadding: 11
            rightPadding: 26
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
            height: 32
            highlighted: combo.highlightedIndex === index

            background: Rectangle {
                radius: 6
                color: comboDelegate.highlighted ? win.activeHaloInner
                    : (comboDelegate.hovered ? win.tileHoverSurface : "transparent")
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
                radius: 10
                color: win.dockSurface
                border.width: 1
                border.color: win.dockBorder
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

    // Subtle atmospheric canvas depth derived strictly from the active Omarchy theme.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: theme.background }
            GradientStop {
                position: 1.0
                color: theme.light
                    ? Qt.darker(theme.background, 1.03)
                    : (theme.colors.dark_background ? Qt.tint(theme.background, Qt.rgba(theme.colors.dark_background.r, theme.colors.dark_background.g, theme.colors.dark_background.b, 0.35)) : Qt.darker(theme.background, 1.12))
            }
        }
    }

    // Right-to-left languages mirror the window; the Translator sets the
    // application's layout direction.
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0
            visible: !backend.miniMode && !backend.sleepMode

            // Architectural top bar: left wordmark + preset/filter pills, right add + menu.
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 58

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 26
                    anchors.rightMargin: 20
                    spacing: 10

                    Label {
                        text: "Backdrop"
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                        font.letterSpacing: -0.2
                        color: theme.foreground
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 16
                        Layout.leftMargin: 4
                        Layout.rightMargin: 2
                        color: win.hairline
                    }

                    Item {
                        id: presetsButton
                        objectName: "presetsButton"
                        Layout.preferredWidth: presetPillRow.implicitWidth + 22
                        Layout.preferredHeight: 30
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Presets")

                        Rectangle {
                            anchors.fill: parent
                            radius: 15
                            color: backend.currentPreset.length > 0
                                ? win.activeHaloInner
                                : (presetsHover.containsMouse || presetsPopup.opened ? win.tileHoverSurface : win.tileRestSurface)
                            border.width: 1
                            border.color: backend.currentPreset.length > 0 ? win.tileBorderActive : win.tileBorderRest

                            Behavior on color { ColorAnimation { duration: backend.reduceMotion ? 0 : 140 } }
                        }

                        RowLayout {
                            id: presetPillRow
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                visible: backend.currentPreset.length > 0
                                Layout.preferredWidth: 6
                                Layout.preferredHeight: 6
                                radius: 3
                                color: theme.accent
                            }

                            Label {
                                text: backend.currentPreset.length > 0 ? backend.currentPreset : qsTr("Presets")
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: backend.currentPreset.length > 0 ? theme.accent : win.mutedText
                            }
                        }

                        MouseArea {
                            id: presetsHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: presetsPopup.opened ? presetsPopup.close() : presetsPopup.open()
                        }
                    }

                    Item {
                        id: activeOnlyButton
                        objectName: "activeOnlyButton"
                        visible: backend.activeCount > 0
                        Layout.preferredWidth: activeOnlyLabel.implicitWidth + 22
                        Layout.preferredHeight: 30
                        Accessible.role: Accessible.CheckBox
                        Accessible.name: qsTr("Active only")
                        Accessible.checked: backend.activeOnly

                        Rectangle {
                            anchors.fill: parent
                            radius: 15
                            color: backend.activeOnly
                                ? win.activeHaloInner
                                : (activeOnlyHover.containsMouse ? win.tileHoverSurface : win.tileRestSurface)
                            border.width: 1
                            border.color: backend.activeOnly ? win.tileBorderActive : win.tileBorderRest

                            Behavior on color { ColorAnimation { duration: backend.reduceMotion ? 0 : 140 } }
                        }

                        Label {
                            id: activeOnlyLabel
                            anchors.centerIn: parent
                            text: qsTr("Active only")
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: backend.activeOnly ? theme.accent : win.mutedText
                        }

                        MouseArea {
                            id: activeOnlyHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.setActiveOnly(!backend.activeOnly)
                        }
                    }

                    Item {
                        id: surpriseButton
                        objectName: "surpriseButton"
                        Layout.preferredWidth: surpriseLabel.implicitWidth + 22
                        Layout.preferredHeight: 30
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Surprise me")

                        Rectangle {
                            anchors.fill: parent
                            radius: 15
                            color: surpriseHover.containsMouse ? win.tileHoverSurface : win.tileRestSurface
                            border.width: 1
                            border.color: win.tileBorderRest

                            Behavior on color { ColorAnimation { duration: backend.reduceMotion ? 0 : 140 } }
                        }

                        Label {
                            id: surpriseLabel
                            anchors.centerIn: parent
                            text: qsTr("Surprise me")
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: surpriseHover.containsMouse ? theme.accent : win.mutedText
                        }

                        MouseArea {
                            id: surpriseHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.surpriseMe()
                        }
                    }

                    Item {
                        id: focusButton
                        objectName: "focusButton"
                        Layout.preferredWidth: focusPillRow.implicitWidth + 22
                        Layout.preferredHeight: 30
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Focus session")

                        Rectangle {
                            anchors.fill: parent
                            radius: 15
                            color: backend.focusActive
                                ? win.activeHaloInner
                                : (focusHover.containsMouse || focusPopup.opened ? win.tileHoverSurface : win.tileRestSurface)
                            border.width: 1
                            border.color: backend.focusActive ? win.tileBorderActive : win.tileBorderRest

                            Behavior on color { ColorAnimation { duration: backend.reduceMotion ? 0 : 140 } }
                        }

                        RowLayout {
                            id: focusPillRow
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                visible: backend.focusActive
                                Layout.preferredWidth: 6
                                Layout.preferredHeight: 6
                                radius: 3
                                color: theme.accent
                            }

                            Label {
                                text: backend.focusActive
                                    ? (win.focusStageLabel(backend.focusStage) + " " + win.formatCountdown(backend.focusRemainingSeconds))
                                    : qsTr("Focus")
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: backend.focusActive ? theme.accent : (focusHover.containsMouse ? theme.accent : win.mutedText)
                            }
                        }

                        MouseArea {
                            id: focusHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: focusPopup.opened ? focusPopup.close() : focusPopup.open()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Item {
                        id: miniModeButton
                        objectName: "miniModeButton"
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Mini mode")

                        Rectangle {
                            anchors.fill: parent
                            radius: 17
                            color: miniModeHover.containsMouse ? win.tileHoverSurface : "transparent"
                        }

                        TintedIcon {
                            anchors.centerIn: parent
                            source: "qrc:/icons/minimize.svg"
                            iconSize: 18
                            color: win.mutedText
                        }

                        MouseArea {
                            id: miniModeHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.setMiniMode(true)
                        }
                    }

                    Item {
                        id: addSoundButton
                        objectName: "addSoundButton"
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Add custom sound")

                        Rectangle {
                            anchors.fill: parent
                            radius: 17
                            color: addSoundHover.containsMouse ? win.tileHoverSurface : "transparent"
                        }

                        TintedIcon {
                            anchors.centerIn: parent
                            source: "qrc:/icons/plus.svg"
                            iconSize: 19
                            color: win.mutedText
                        }

                        MouseArea {
                            id: addSoundHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.pickCustomSound()
                        }
                    }

                    Item {
                        id: menuButton
                        objectName: "menuButton"
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Shortcuts (?)")

                        Rectangle {
                            anchors.fill: parent
                            radius: 17
                            color: menuHover.containsMouse || menuPopup.opened ? win.tileHoverSurface : "transparent"
                        }

                        TintedIcon {
                            anchors.centerIn: parent
                            source: "qrc:/icons/menu.svg"
                            iconSize: 19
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
            }

            // Inline audio error banner, shown only when an error occurs.
            Rectangle {
                visible: backend.statusError.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: 26
                Layout.rightMargin: 26
                Layout.bottomMargin: 8
                implicitHeight: errorText.implicitHeight + 14
                radius: Math.min(10, win.cardRadius)
                color: Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.16)
                border.color: theme.colors.red
                border.width: 1

                Label {
                    id: errorText
                    anchors.fill: parent
                    anchors.margins: 7
                    text: backend.statusError
                    wrapMode: Text.WordWrap
                    font.pixelSize: 12
                }
            }

            // Tactile Acoustic Pad Grid.
            GridView {
                id: soundGrid
                objectName: "soundList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.topMargin: 2
                clip: true
                cacheBuffer: 2400
                flickDeceleration: 2200
                maximumFlickVelocity: 3500
                model: backend.sounds
                currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {
                    id: gridScrollBar
                    policy: ScrollBar.AsNeeded
                    onPressedChanged: if (pressed) wheelScrollAnim.stop()
                }
                onDraggingChanged: if (dragging) wheelScrollAnim.stop()

                readonly property int columns: Math.max(2, Math.floor(width / 250))
                cellWidth: Math.floor(width / columns)
                cellHeight: 220
                property real wheelTargetY: 0

                NumberAnimation {
                    id: wheelScrollAnim
                    target: soundGrid
                    property: "contentY"
                    duration: backend.reduceMotion ? 0 : 150
                    easing.type: Easing.OutCubic
                }

                WheelHandler {
                    acceptedDevices: PointerDevice.AllDevices
                    enabled: soundGrid.contentHeight > soundGrid.height
                    onWheel: function(event) {
                        const minY = soundGrid.originY
                        const maxY = minY + Math.max(0, soundGrid.contentHeight - soundGrid.height)
                        if (maxY <= minY) {
                            event.accepted = false
                            return
                        }
                        if (event.pixelDelta.y !== 0) {
                            wheelScrollAnim.stop()
                            wheelScrollPauseTimer.restart()
                            soundGrid.contentY = Math.max(minY, Math.min(maxY, soundGrid.contentY - event.pixelDelta.y))
                            soundGrid.wheelTargetY = soundGrid.contentY
                            event.accepted = true
                            return
                        }
                        if (event.angleDelta.y !== 0) {
                            wheelScrollPauseTimer.restart()
                            const base = wheelScrollAnim.running ? soundGrid.wheelTargetY : soundGrid.contentY
                            const step = (event.angleDelta.y / 120.0) * 110
                            soundGrid.wheelTargetY = Math.max(minY, Math.min(maxY, base - step))
                            if (backend.reduceMotion) {
                                wheelScrollAnim.stop()
                                soundGrid.contentY = soundGrid.wheelTargetY
                            } else {
                                wheelScrollAnim.to = soundGrid.wheelTargetY
                                wheelScrollAnim.restart()
                            }
                            event.accepted = true
                            return
                        }
                        event.accepted = false
                    }
                }

                delegate: Item {
                    id: soundTile
                    required property int index
                    required property string soundId
                    required property string name
                    required property bool active
                    required property real volume
                    required property string error
                    required property bool custom
                    required property string iconKey
                    required property bool loading
                    required property real pan
                    required property real distance

                    property bool detailsOpen: false
                    readonly property bool selected: soundGrid.currentIndex === index
                    readonly property bool hovered: !soundGrid.moving && !wheelScrollAnim.running && !wheelScrollPauseTimer.running
                        && (tileMouse.containsMouse || tileSlider.hovered || tileSlider.pressed || tuneMouse.containsMouse || panSlider.hovered || panSlider.pressed || distSlider.hovered || distSlider.pressed)

                    width: soundGrid.cellWidth
                    height: soundGrid.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 8
                        radius: win.cardRadius
                        color: soundTile.active
                            ? win.tileActiveSurface
                            : (soundTile.hovered ? win.tileHoverSurface : win.tileRestSurface)
                        border.width: soundTile.selected ? 1.5 : 1
                        border.color: soundTile.selected
                            ? theme.accent
                            : (soundTile.active ? win.tileBorderActive : win.tileBorderRest)

                        Behavior on color { ColorAnimation { duration: backend.reduceMotion ? 0 : 160 } }
                        Behavior on border.color { ColorAnimation { duration: backend.reduceMotion ? 0 : 160 } }

                        // Left-click toggles, right-click solos.
                        MouseArea {
                            id: tileMouse
                            objectName: "soundToggle_" + soundTile.soundId
                            enabled: !soundTile.detailsOpen
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: sliderArea.top
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: soundTile.name
                            Accessible.checked: soundTile.active
                            onClicked: function(mouse) {
                                soundGrid.currentIndex = soundTile.index
                                if (mouse.button === Qt.RightButton)
                                    backend.soloSound(soundTile.soundId)
                                else
                                    backend.toggleSound(soundTile.soundId)
                            }
                        }

                        // Hover remove button for user-added custom sounds.
                        ToolButton {
                            visible: soundTile.custom && (soundTile.hovered || soundTile.selected)
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.topMargin: 6
                            anchors.leftMargin: 6
                            width: 26
                            height: 26
                            padding: 0
                            focusPolicy: Qt.NoFocus
                            text: "×"
                            font.pixelSize: 14
                            Accessible.name: qsTr("Remove custom sound")
                            onClicked: backend.removeCustomSound(soundTile.soundId)
                        }

                        // Expandable per-sound Pan & Distance drawer toggle.
                        Item {
                            id: tuneButton
                            objectName: "tuneButton_" + soundTile.soundId
                            visible: soundTile.hovered || soundTile.selected || soundTile.detailsOpen || Math.abs(soundTile.pan) > 0.05 || soundTile.distance > 0.05
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.topMargin: 7
                            anchors.leftMargin: soundTile.custom ? 34 : 7
                            width: 24
                            height: 24
                            Accessible.role: Accessible.Button
                            Accessible.name: qsTr("Sound spatial controls")

                            Rectangle {
                                anchors.fill: parent
                                radius: 12
                                color: soundTile.detailsOpen
                                    ? win.activeHaloInner
                                    : (tuneMouse.containsMouse ? win.tileHoverSurface : "transparent")
                            }

                            TintedIcon {
                                anchors.centerIn: parent
                                source: "qrc:/icons/dots.svg"
                                iconSize: 14
                                color: (soundTile.detailsOpen || Math.abs(soundTile.pan) > 0.05 || soundTile.distance > 0.05)
                                    ? theme.accent
                                    : win.mutedText
                            }

                            MouseArea {
                                id: tuneMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: soundTile.detailsOpen = !soundTile.detailsOpen
                            }
                        }

                        // Subtle loading indicator while decoding an audio file off-thread.
                        BusyIndicator {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.topMargin: 8
                            anchors.rightMargin: 8
                            width: 18
                            height: 18
                            padding: 0
                            visible: soundTile.loading && backend.soloedSoundId !== soundTile.soundId
                            running: soundTile.loading && win.visible
                        }

                        // Solo badge.
                        Rectangle {
                            visible: backend.soloedSoundId === soundTile.soundId
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.topMargin: 10
                            anchors.rightMargin: 10
                            width: soloBadgeLabel.implicitWidth + 14
                            height: 20
                            radius: 10
                            color: theme.accent

                            Label {
                                id: soloBadgeLabel
                                anchors.centerIn: parent
                                text: qsTr("Solo")
                                font.pixelSize: 10
                                font.bold: true
                                color: theme.accentForeground
                            }
                        }

                        // Acoustic dual-ring halo scaled subtly by the channel's live volume.
                        Item {
                            id: iconStage
                            visible: !soundTile.detailsOpen
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            anchors.topMargin: 18
                            width: 98
                            height: 98

                            Rectangle {
                                anchors.centerIn: parent
                                width: 98
                                height: 98
                                radius: 49
                                color: win.activeHaloOuter
                                opacity: soundTile.active ? (0.45 + 0.55 * soundTile.volume) : 0.0
                                scale: soundTile.active ? (0.90 + 0.12 * soundTile.volume) : 0.82

                                Behavior on opacity { NumberAnimation { duration: backend.reduceMotion ? 0 : 180 } }
                                Behavior on scale { NumberAnimation { duration: backend.reduceMotion ? 0 : 180; easing.type: Easing.OutCubic } }
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 78
                                height: 78
                                radius: 39
                                color: soundTile.active ? win.activeHaloInner : "transparent"

                                Behavior on color { ColorAnimation { duration: backend.reduceMotion ? 0 : 160 } }

                                Loader {
                                    anchors.fill: parent
                                    active: soundTile.active && backend.playing && win.visible && !backend.reduceMotion && !backend.miniMode && !backend.sleepMode
                                    sourceComponent: SoundTileAnimation {
                                        soundKey: soundTile.iconKey
                                        volume: soundTile.volume
                                        accentColor: theme.accent
                                        phase: win.ambientPhase
                                        active: true
                                    }
                                }

                                TintedIcon {
                                    anchors.centerIn: parent
                                    source: "qrc:/icons/" + soundTile.iconKey + ".svg"
                                    iconSize: 48
                                    color: soundTile.active ? theme.accent : theme.foreground
                                    opacity: soundTile.active ? 1.0 : 0.78
                                }
                            }
                        }

                        // Sound label.
                        Label {
                            id: tileLabel
                            visible: !soundTile.detailsOpen
                            anchors.top: iconStage.bottom
                            anchors.topMargin: 8
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: soundTile.name
                            font.pixelSize: 16
                            font.weight: soundTile.active ? Font.Medium : Font.Normal
                            color: soundTile.active ? theme.foreground : win.mutedText
                        }

                        // Expandable per-sound Pan and Distance controls (hidden by default).
                        ColumnLayout {
                            id: toneDrawer
                            objectName: "toneDrawer_" + soundTile.soundId
                            visible: soundTile.detailsOpen
                            anchors.top: parent.top
                            anchors.topMargin: 36
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: sliderArea.top
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18
                            anchors.bottomMargin: 4
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Label {
                                    Layout.preferredWidth: 52
                                    text: qsTr("Pan")
                                    font.pixelSize: 11
                                    color: win.mutedText
                                }

                                Slider {
                                    id: panSlider
                                    objectName: "panSlider_" + soundTile.soundId
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 22
                                    from: -1.0
                                    to: 1.0
                                    stepSize: 0.05
                                    value: soundTile.pan
                                    focusPolicy: Qt.NoFocus
                                    onMoved: backend.setSoundPan(soundTile.soundId, value)
                                }

                                Label {
                                    Layout.preferredWidth: 38
                                    horizontalAlignment: Text.AlignRight
                                    font.pixelSize: 10
                                    color: Math.abs(soundTile.pan) > 0.05 ? theme.accent : win.mutedText
                                    text: Math.abs(soundTile.pan) < 0.05
                                        ? qsTr("C")
                                        : (soundTile.pan < 0 ? qsTr("L%1").arg(Math.round(-soundTile.pan * 100)) : qsTr("R%1").arg(Math.round(soundTile.pan * 100)))
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Label {
                                    Layout.preferredWidth: 52
                                    text: qsTr("Distance")
                                    font.pixelSize: 11
                                    color: win.mutedText
                                }

                                Slider {
                                    id: distSlider
                                    objectName: "distSlider_" + soundTile.soundId
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 22
                                    from: 0.0
                                    to: 1.0
                                    stepSize: 0.05
                                    value: soundTile.distance
                                    focusPolicy: Qt.NoFocus
                                    onMoved: backend.setSoundDistance(soundTile.soundId, value)
                                }

                                Label {
                                    Layout.preferredWidth: 38
                                    horizontalAlignment: Text.AlignRight
                                    font.pixelSize: 10
                                    color: soundTile.distance > 0.05 ? theme.accent : win.mutedText
                                    text: win.formatPercent(soundTile.distance)
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true

                                Label {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: soundTile.name
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    color: win.mutedText
                                }

                                ToolButton {
                                    visible: Math.abs(soundTile.pan) > 0.01 || soundTile.distance > 0.01
                                    padding: 2
                                    focusPolicy: Qt.NoFocus
                                    text: qsTr("Reset")
                                    font.pixelSize: 10
                                    onClicked: {
                                        backend.setSoundPan(soundTile.soundId, 0.0)
                                        backend.setSoundDistance(soundTile.soundId, 0.0)
                                    }
                                }
                            }
                        }

                        // Inline error indicator if a sound file failed to load.
                        Label {
                            visible: soundTile.error.length > 0
                            anchors.top: tileLabel.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: soundTile.error
                            font.pixelSize: 10
                            color: theme.colors.red
                        }

                        // Tactile fader bar + quiet live percentage readout.
                        RowLayout {
                            id: sliderArea
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 14
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 20
                            anchors.rightMargin: 20
                            spacing: 8

                            Slider {
                                id: tileSlider
                                objectName: "soundSlider_" + soundTile.soundId
                                Layout.fillWidth: true
                                Layout.preferredHeight: 24
                                from: 0.0
                                to: 1.0
                                stepSize: 0.01
                                value: soundTile.volume
                                focusPolicy: Qt.NoFocus
                                Accessible.name: soundTile.name
                                onMoved: {
                                    soundGrid.currentIndex = soundTile.index
                                    backend.setSoundVolume(soundTile.soundId, value)
                                    if (!soundTile.active && value > 0.01)
                                        backend.toggleSound(soundTile.soundId)
                                }

                                background: Rectangle {
                                    x: tileSlider.leftPadding
                                    y: tileSlider.topPadding + tileSlider.availableHeight / 2 - height / 2
                                    implicitWidth: 140
                                    implicitHeight: 5
                                    width: tileSlider.availableWidth
                                    height: implicitHeight
                                    radius: 2.5
                                    color: win.inactiveTrack

                                    Rectangle {
                                        x: win.rightToLeft ? tileSlider.visualPosition * parent.width : 0
                                        width: win.rightToLeft
                                            ? (1.0 - tileSlider.visualPosition) * parent.width
                                            : tileSlider.visualPosition * parent.width
                                        height: parent.height
                                        radius: 2.5
                                        color: soundTile.active ? theme.accent : win.inactiveFill
                                    }
                                }

                                handle: Rectangle {
                                    x: tileSlider.leftPadding + tileSlider.visualPosition * (tileSlider.availableWidth - width)
                                    y: tileSlider.topPadding + tileSlider.availableHeight / 2 - height / 2
                                    implicitWidth: tileSlider.pressed || soundTile.hovered ? 15 : 11
                                    implicitHeight: tileSlider.pressed || soundTile.hovered ? 15 : 11
                                    radius: width / 2
                                    color: soundTile.active ? theme.accent : win.inactiveFill
                                    opacity: soundTile.active || soundTile.hovered || tileSlider.pressed ? 1.0 : 0.65
                                }
                            }

                            Label {
                                Layout.preferredWidth: 34
                                horizontalAlignment: Text.AlignRight
                                font.pixelSize: 11
                                font.weight: soundTile.active ? Font.Medium : Font.Normal
                                color: soundTile.active ? theme.accent : win.subtleText
                                opacity: soundTile.active || soundTile.hovered ? 1.0 : 0.0
                                text: win.formatPercent(soundTile.volume)

                                Behavior on opacity { NumberAnimation { duration: backend.reduceMotion ? 0 : 140 } }
                            }
                        }
                    }
                }
            }

            // Floating Transport Dock.
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 82

                Rectangle {
                    id: transportDock
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 40, dockRow.implicitWidth + 36)
                    height: 58
                    radius: 29
                    color: win.dockSurface
                    border.width: 1
                    border.color: win.dockBorder

                    RowLayout {
                        id: dockRow
                        anchors.centerIn: parent
                        spacing: 16

                        // Quiet mix status readout.
                        Label {
                            objectName: "statusLabel"
                            Layout.minimumWidth: 112
                            font.pixelSize: 12
                            color: win.mutedText
                            text: backend.activeCount > 0
                                ? qsTr("%Ln sounds active", "", backend.activeCount)
                                : qsTr("No sounds active")
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 22
                            color: win.hairline
                        }

                        // Inline master volume control (collapses to popover on narrow windows).
                        RowLayout {
                            spacing: 8

                            Item {
                                id: volumeButton
                                objectName: "volumeButton"
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                Accessible.role: Accessible.Button
                                Accessible.name: qsTr("Master volume")

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 16
                                    color: volMouse.containsMouse || volumePopup.opened ? win.tileHoverSurface : "transparent"
                                }

                                TintedIcon {
                                    anchors.centerIn: parent
                                    source: "qrc:/icons/volume.svg"
                                    iconSize: 18
                                    color: theme.foreground
                                }

                                MouseArea {
                                    id: volMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: volumePopup.opened ? volumePopup.close() : volumePopup.open()
                                }
                            }

                            Slider {
                                id: inlineMasterSlider
                                visible: win.width >= 640
                                Layout.preferredWidth: 100
                                Layout.preferredHeight: 24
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
                                    implicitWidth: 100
                                    implicitHeight: 4
                                    width: inlineMasterSlider.availableWidth
                                    height: implicitHeight
                                    radius: 2
                                    color: win.inactiveTrack

                                    Rectangle {
                                        x: win.rightToLeft ? inlineMasterSlider.visualPosition * parent.width : 0
                                        width: win.rightToLeft
                                            ? (1.0 - inlineMasterSlider.visualPosition) * parent.width
                                            : inlineMasterSlider.visualPosition * parent.width
                                        height: parent.height
                                        radius: 2
                                        color: theme.accent
                                    }
                                }

                                handle: Rectangle {
                                    x: inlineMasterSlider.leftPadding + inlineMasterSlider.visualPosition * (inlineMasterSlider.availableWidth - width)
                                    y: inlineMasterSlider.topPadding + inlineMasterSlider.availableHeight / 2 - height / 2
                                    implicitWidth: 12
                                    implicitHeight: 12
                                    radius: 6
                                    color: theme.accent
                                }
                            }

                            Label {
                                visible: win.width >= 640
                                Layout.preferredWidth: 34
                                font.pixelSize: 11
                                color: win.mutedText
                                text: win.formatPercent(backend.masterVolume)
                            }
                        }

                        // Primary circular Play / Pause anchor.
                        AbstractButton {
                            id: playButton
                            objectName: "playButton"
                            implicitWidth: 44
                            implicitHeight: 44
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            padding: 0
                            focusPolicy: Qt.NoFocus
                            Accessible.name: backend.playing ? qsTr("Pause") : qsTr("Play")
                            onClicked: backend.togglePlayback()

                            background: Rectangle {
                                radius: 22
                                color: theme.accent
                                opacity: playButton.down ? 0.84 : 1.0
                            }

                            contentItem: Item {
                                TintedIcon {
                                    objectName: "playIcon"
                                    anchors.centerIn: parent
                                    anchors.horizontalCenterOffset: backend.playing ? 0 : 1
                                    source: backend.playing ? "qrc:/icons/pause.svg" : "qrc:/icons/play.svg"
                                    iconSize: 20
                                    color: theme.accentForeground
                                }
                            }
                        }

                        // Sleep timer button + live countdown readout.
                        Item {
                            id: timerButton
                            objectName: "timerButton"
                            Layout.preferredWidth: backend.sleepTimerActive ? (timerRow.implicitWidth + 18) : 34
                            Layout.preferredHeight: 34
                            Accessible.role: Accessible.Button
                            Accessible.name: qsTr("Sleep timer")

                            Rectangle {
                                anchors.fill: parent
                                radius: 17
                                color: backend.sleepTimerActive
                                    ? win.activeHaloInner
                                    : (timerMouse.containsMouse || sleepPopup.opened ? win.tileHoverSurface : "transparent")
                            }

                            RowLayout {
                                id: timerRow
                                anchors.centerIn: parent
                                spacing: 6

                                TintedIcon {
                                    source: "qrc:/icons/clock.svg"
                                    iconSize: 18
                                    color: backend.sleepTimerActive ? theme.accent : theme.foreground
                                }

                                Label {
                                    visible: backend.sleepTimerActive
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: theme.accent
                                    text: win.formatCountdown(backend.sleepRemainingSeconds)
                                }
                            }

                            MouseArea {
                                id: timerMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: sleepPopup.opened ? sleepPopup.close() : sleepPopup.open()
                            }
                        }
                    }
                }
            }
        }
        // Compact floating bar shown in Mini mode.
        Rectangle {
            id: miniBar
            objectName: "miniBar"
            visible: backend.miniMode
            anchors.fill: parent
            anchors.margins: 6
            radius: theme.radius > 0 ? Math.min(theme.radius, 24) : 14
            color: win.dockSurface
            border.width: 1
            border.color: win.dockBorder

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10

                AbstractButton {
                    id: miniPlayButton
                    objectName: "miniPlayButton"
                    implicitWidth: 36
                    implicitHeight: 36
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    padding: 0
                    focusPolicy: Qt.NoFocus
                    Accessible.name: backend.playing ? qsTr("Pause") : qsTr("Play")
                    onClicked: backend.togglePlayback()

                    background: Rectangle {
                        radius: 18
                        color: theme.accent
                        opacity: miniPlayButton.down ? 0.84 : 1.0
                    }

                    contentItem: Item {
                        TintedIcon {
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: backend.playing ? 0 : 1
                            source: backend.playing ? "qrc:/icons/pause.svg" : "qrc:/icons/play.svg"
                            iconSize: 16
                            color: theme.accentForeground
                        }
                    }
                }

                RowLayout {
                    spacing: 6

                    TintedIcon {
                        source: "qrc:/icons/volume.svg"
                        iconSize: 16
                        color: win.mutedText
                    }

                    Slider {
                        id: miniMasterSlider
                        objectName: "miniMasterSlider"
                        Layout.preferredWidth: 78
                        Layout.preferredHeight: 22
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
                            implicitWidth: 78
                            implicitHeight: 4
                            width: miniMasterSlider.availableWidth
                            height: implicitHeight
                            radius: 2
                            color: win.inactiveTrack

                            Rectangle {
                                x: win.rightToLeft ? miniMasterSlider.visualPosition * parent.width : 0
                                width: win.rightToLeft
                                    ? (1.0 - miniMasterSlider.visualPosition) * parent.width
                                    : miniMasterSlider.visualPosition * parent.width
                                height: parent.height
                                radius: 2
                                color: theme.accent
                            }
                        }

                        handle: Rectangle {
                            x: miniMasterSlider.leftPadding + miniMasterSlider.visualPosition * (miniMasterSlider.availableWidth - width)
                            y: miniMasterSlider.topPadding + miniMasterSlider.availableHeight / 2 - height / 2
                            implicitWidth: 11
                            implicitHeight: 11
                            radius: 5.5
                            color: theme.accent
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 22
                    color: win.hairline
                }

                Flickable {
                    id: miniChipsFlick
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
                            visible: backend.activeCount === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("No sounds active")
                            font.pixelSize: 12
                            color: win.mutedText
                        }

                        Repeater {
                            model: backend.sounds
                            delegate: Rectangle {
                                required property string soundId
                                required property string name
                                required property bool active
                                required property real volume

                                visible: active
                                width: visible ? chipRow.implicitWidth + 16 : 0
                                height: visible ? 28 : 0
                                radius: 14
                                color: chipHover.containsMouse ? win.activeHaloInner : win.tileActiveSurface
                                border.width: 1
                                border.color: win.tileBorderActive

                                Row {
                                    id: chipRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Label {
                                        text: name
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: theme.accent
                                    }

                                    Label {
                                        text: win.formatPercent(volume)
                                        font.pixelSize: 10
                                        color: win.mutedText
                                    }
                                }

                                MouseArea {
                                    id: chipHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.toggleSound(soundId)
                                }
                            }
                        }
                    }
                }

                Item {
                    id: miniExpandButton
                    objectName: "miniExpandButton"
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    Accessible.role: Accessible.Button
                    Accessible.name: qsTr("Full view")

                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        color: miniExpandHover.containsMouse ? win.tileHoverSurface : "transparent"
                    }

                    TintedIcon {
                        anchors.centerIn: parent
                        source: "qrc:/icons/maximize.svg"
                        iconSize: 16
                        color: theme.foreground
                    }

                    MouseArea {
                        id: miniExpandHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.setMiniMode(false)
                    }
                }
            }
        }

        // Dark, minimal Sleep mode view.
        Rectangle {
            id: sleepOverlay
            objectName: "sleepOverlay"
            visible: backend.sleepMode && !backend.miniMode
            anchors.fill: parent
            color: "#050507"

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
                spacing: 18
                width: Math.min(parent.width - 48, 460)

                Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: backend.sleepTimerActive
                        ? win.formatCountdown(backend.sleepRemainingSeconds)
                        : sleepOverlay.clockText
                    font.pixelSize: 64
                    font.weight: Font.Light
                    color: "#e6e6e9"
                }

                Label {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: backend.activeSummary.length > 0 ? backend.activeSummary : qsTr("No sounds active")
                    font.pixelSize: 14
                    color: Qt.rgba(0.9, 0.9, 0.92, 0.6)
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
                    Layout.topMargin: 10
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 110
                        Layout.preferredHeight: 40
                        radius: 20
                        color: sleepPlayMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)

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
                        Layout.preferredWidth: exitSleepLabel.implicitWidth + 32
                        Layout.preferredHeight: 40
                        radius: 20
                        color: exitSleepMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)

                        Label {
                            id: exitSleepLabel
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

    // Presets popover anchored under the top-left Presets pill.
    Popup {
        id: presetsPopup
        objectName: "presetsPopup"
        x: win.rightToLeft ? win.width - width - 24 : 24
        y: 56
        width: 284
        modal: false
        focus: true
        padding: 14
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection
            border.width: 1
            radius: Math.min(12, win.cardRadius)
        }

        ColumnLayout {
            width: parent.width
            spacing: 8
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
                text: qsTr("Mix presets")
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            Repeater {
                model: backend.presets
                delegate: Rectangle {
                    required property int index
                    required property var modelData
                    readonly property bool isCurrent: backend.currentPreset === modelData.name

                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 8
                    color: isCurrent ? win.activeHaloInner : (presetRowHover.containsMouse ? win.tileHoverSurface : "transparent")

                    MouseArea {
                        id: presetRowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.applyPreset(modelData.name)
                            presetsPopup.close()
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 6

                        ToolButton {
                            objectName: "favoritePreset_" + index
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            padding: 0
                            focusPolicy: Qt.NoFocus
                            text: modelData.favorite ? "★" : "☆"
                            font.pixelSize: 13
                            palette.buttonText: modelData.favorite ? theme.accent : win.mutedText
                            Accessible.name: qsTr("Toggle favorite")
                            onClicked: backend.togglePresetFavorite(modelData.name)
                        }

                        Label {
                            visible: index < 9
                            text: String(index + 1)
                            font.pixelSize: 11
                            font.bold: true
                            color: isCurrent ? theme.accent : win.mutedText
                            Layout.preferredWidth: 14
                        }

                        Label {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: modelData.name
                            font.pixelSize: 13
                            font.weight: isCurrent ? Font.Medium : Font.Normal
                            color: isCurrent ? theme.accent : theme.foreground
                        }

                        ToolButton {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            padding: 0
                            focusPolicy: Qt.NoFocus
                            text: "×"
                            font.pixelSize: 14
                            Accessible.name: qsTr("Delete preset")
                            onClicked: backend.deletePreset(modelData.name)
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: win.hairline
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                TextField {
                    id: presetNameField
                    objectName: "presetNameField"
                    Layout.fillWidth: true
                    placeholderText: qsTr("Save current mix…")
                    font.pixelSize: 12
                    onAccepted: {
                        if (backend.savePreset(text)) {
                            text = ""
                            presetsPopup.close()
                        }
                    }
                }

                Button {
                    objectName: "savePresetButton"
                    text: qsTr("Save")
                    enabled: presetNameField.text.trim().length > 0 && backend.activeCount > 0
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    onClicked: {
                        if (backend.savePreset(presetNameField.text)) {
                            presetNameField.text = ""
                            presetsPopup.close()
                        }
                    }
                }
            }

            Rectangle {
                visible: backend.recentMixes.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: win.hairline
            }

            RowLayout {
                visible: backend.recentMixes.length > 0
                Layout.fillWidth: true

                Label {
                    Layout.fillWidth: true
                    text: qsTr("Recent mixes")
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: win.mutedText
                }

                ToolButton {
                    padding: 4
                    focusPolicy: Qt.NoFocus
                    text: qsTr("Clear")
                    font.pixelSize: 11
                    onClicked: backend.clearRecentMixes()
                }
            }

            Repeater {
                model: backend.recentMixes
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: 6
                    color: recentHover.containsMouse ? win.tileHoverSurface : "transparent"

                    MouseArea {
                        id: recentHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.applyRecentMix(modelData.index)
                            presetsPopup.close()
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        Label {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: modelData.label
                            font.pixelSize: 12
                            color: theme.foreground
                        }

                        Label {
                            text: String(modelData.soundCount)
                            font.pixelSize: 11
                            color: win.mutedText
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: win.hairline
            }

            RowLayout {
                Layout.fillWidth: true

                Label {
                    Layout.fillWidth: true
                    text: qsTr("Share mix")
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: win.mutedText
                }

                Label {
                    id: shareStatusLabel
                    objectName: "shareStatusLabel"
                    visible: text.length > 0
                    font.pixelSize: 11
                    color: isError ? theme.colors.red : theme.accent
                    property bool isError: false
                }

                Button {
                    objectName: "copyMixButton"
                    text: qsTr("Copy mix")
                    enabled: backend.activeCount > 0
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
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
                    font.pixelSize: 12
                    onAccepted: {
                        if (backend.importMixString(text)) {
                            text = ""
                            shareStatusLabel.isError = false
                            shareStatusLabel.text = ""
                            presetsPopup.close()
                        } else {
                            shareStatusLabel.isError = true
                            shareStatusLabel.text = qsTr("Invalid mix string")
                        }
                    }
                }

                Button {
                    objectName: "importMixButton"
                    text: qsTr("Import")
                    enabled: importMixField.text.trim().length > 0
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    onClicked: {
                        if (backend.importMixString(importMixField.text)) {
                            importMixField.text = ""
                            shareStatusLabel.isError = false
                            shareStatusLabel.text = ""
                            presetsPopup.close()
                        } else {
                            shareStatusLabel.isError = true
                            shareStatusLabel.text = qsTr("Invalid mix string")
                        }
                    }
                }
            }
        }
    }

    // Top-right menu popover (Autoplay, Background playback, Actions).
    Popup {
        id: menuPopup
        objectName: "menuPopup"
        x: win.rightToLeft ? 18 : win.width - width - 18
        y: 56
        width: 280
        modal: false
        focus: true
        padding: 8
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection
            border.width: 1
            radius: Math.min(12, win.cardRadius)
        }

        component MenuToggleRow: Rectangle {
            id: toggleRow
            property string labelText: ""
            property bool checked: false
            signal toggled(bool value)

            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: 7
            color: toggleMouse.containsMouse ? win.tileHoverSurface : "transparent"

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
                spacing: 12

                Label {
                    Layout.fillWidth: true
                    text: toggleRow.labelText
                    font.pixelSize: 13
                    color: theme.foreground
                }

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 18
                    radius: 9
                    color: toggleRow.checked ? theme.accent : win.inactiveTrack

                    Behavior on color { ColorAnimation { duration: backend.reduceMotion ? 0 : 140 } }

                    Rectangle {
                        width: 14
                        height: 14
                        radius: 7
                        anchors.verticalCenter: parent.verticalCenter
                        x: win.rightToLeft
                            ? (toggleRow.checked ? 2 : parent.width - width - 2)
                            : (toggleRow.checked ? parent.width - width - 2 : 2)
                        color: toggleRow.checked ? theme.accentForeground : theme.foreground
                        opacity: toggleRow.checked ? 1.0 : 0.75

                        Behavior on x { NumberAnimation { duration: backend.reduceMotion ? 0 : 140; easing.type: Easing.OutCubic } }
                    }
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
            radius: 7
            color: rowEnabled && actionMouse.containsMouse ? win.tileHoverSurface : "transparent"
            opacity: rowEnabled ? 1.0 : 0.4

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
                spacing: 12

                Label {
                    Layout.fillWidth: true
                    text: actionRow.labelText
                    font.pixelSize: 13
                    color: theme.foreground
                }

                Label {
                    visible: actionRow.shortcutHint.length > 0
                    text: actionRow.shortcutHint
                    font.pixelSize: 11
                    color: win.mutedText
                }
            }
        }

        ColumnLayout {
            width: parent.width
            spacing: 2
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            MenuToggleRow {
                objectName: "autoplaySwitch"
                labelText: qsTr("Autoplay on launch")
                checked: backend.autoplay
                onToggled: function(value) { backend.setAutoplay(value) }
            }

            MenuToggleRow {
                objectName: "backgroundSwitch"
                labelText: qsTr("Keep playing when closed")
                checked: backend.keepPlayingOnClose
                onToggled: function(value) { backend.setKeepPlayingOnClose(value) }
            }

            MenuToggleRow {
                objectName: "reduceMotionSwitch"
                labelText: qsTr("Reduce motion")
                checked: backend.reduceMotion
                onToggled: function(value) { backend.setReduceMotion(value) }
            }

            MenuToggleRow {
                objectName: "driftSwitch"
                labelText: qsTr("Drift mode")
                checked: backend.driftMode
                onToggled: function(value) { backend.setDriftMode(value) }
            }

            MenuToggleRow {
                objectName: "duckingSwitch"
                labelText: qsTr("Duck when media plays")
                checked: backend.duckingEnabled
                onToggled: function(value) { backend.setDuckingEnabled(value) }
            }

            MenuToggleRow {
                objectName: "pauseOnLockSwitch"
                labelText: qsTr("Pause on screen lock")
                checked: backend.pauseOnLock
                onToggled: function(value) { backend.setPauseOnLock(value) }
            }

            MenuActionRow {
                objectName: "oneShotsMenuRow"
                labelText: qsTr("Random one-shots")
                shortcutHint: backend.oneShotsEnabled ? "●" : ""
                onTriggered: {
                    menuPopup.close()
                    oneShotsPopup.open()
                }
            }

            MenuActionRow {
                objectName: "windowRulesMenuRow"
                labelText: qsTr("Window-aware presets")
                shortcutHint: backend.windowRulesEnabled ? "●" : ""
                onTriggered: {
                    menuPopup.close()
                    windowRulesPopup.open()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                color: win.hairline
            }

            MenuActionRow {
                labelText: qsTr("Surprise me")
                shortcutHint: "R"
                onTriggered: {
                    menuPopup.close()
                    backend.surpriseMe()
                }
            }

            MenuActionRow {
                labelText: qsTr("Mini mode")
                shortcutHint: "M"
                onTriggered: {
                    menuPopup.close()
                    backend.toggleMiniMode()
                }
            }

            MenuActionRow {
                labelText: qsTr("Add custom sound")
                shortcutHint: "A"
                onTriggered: {
                    menuPopup.close()
                    backend.pickCustomSound()
                }
            }

            MenuActionRow {
                labelText: qsTr("Focus session")
                shortcutHint: "O"
                onTriggered: {
                    menuPopup.close()
                    focusPopup.open()
                }
            }

            MenuActionRow {
                labelText: qsTr("Sleep timer")
                shortcutHint: "T"
                onTriggered: {
                    menuPopup.close()
                    sleepPopup.open()
                }
            }

            MenuActionRow {
                labelText: qsTr("Sleep mode")
                shortcutHint: "N"
                onTriggered: {
                    menuPopup.close()
                    backend.setSleepMode(true)
                }
            }

            MenuActionRow {
                labelText: qsTr("Breathing guide")
                shortcutHint: "B"
                onTriggered: {
                    menuPopup.close()
                    breathingPopup.open()
                }
            }

            MenuActionRow {
                objectName: "stopAllButton"
                labelText: qsTr("Stop all sounds")
                shortcutHint: "X"
                rowEnabled: backend.activeCount > 0 || backend.playing
                onTriggered: {
                    backend.stopAll()
                    menuPopup.close()
                }
            }

            MenuActionRow {
                labelText: qsTr("Keyboard shortcuts")
                shortcutHint: "?"
                onTriggered: {
                    menuPopup.close()
                    help.open()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                color: win.hairline
            }

            MenuActionRow {
                labelText: qsTr("Quit")
                shortcutHint: "Q"
                onTriggered: Qt.quit()
            }
        }
    }

    // Master volume and global Warmth popover (also accessible on narrow windows).
    Popup {
        id: volumePopup
        objectName: "volumePopup"
        x: Math.round((win.width - width) / 2)
        y: win.height - height - 82
        width: 284
        modal: false
        focus: true
        padding: 14
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection
            border.width: 1
            radius: Math.min(12, win.cardRadius)
        }

        ColumnLayout {
            width: parent.width
            spacing: 10
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Label {
                    Layout.preferredWidth: 54
                    text: qsTr("Master")
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }

                Slider {
                    id: masterSlider
                    objectName: "masterSlider"
                    Layout.fillWidth: true
                    from: 0.0
                    to: 1.0
                    stepSize: 0.01
                    value: backend.masterVolume
                    focusPolicy: Qt.NoFocus
                    Accessible.name: qsTr("Master volume")
                    onMoved: backend.setMasterVolume(value)
                }

                Label {
                    Layout.preferredWidth: 38
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: 12
                    color: win.mutedText
                    text: win.formatPercent(backend.masterVolume)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Label {
                    Layout.preferredWidth: 54
                    text: qsTr("Warmth")
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }

                Slider {
                    id: warmthSlider
                    objectName: "warmthSlider"
                    Layout.fillWidth: true
                    from: 0.0
                    to: 1.0
                    stepSize: 0.05
                    value: backend.warmth
                    focusPolicy: Qt.NoFocus
                    Accessible.name: qsTr("Warmth")
                    onMoved: backend.setWarmth(value)
                }

                Label {
                    Layout.preferredWidth: 38
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: 12
                    color: win.mutedText
                    text: win.formatPercent(backend.warmth)
                }
            }
        }
    }

    // Sleep timer popover — matching the tactile acoustic-console aesthetic.
    Popup {
        id: sleepPopup
        objectName: "sleepPopup"
        anchors.centerIn: Overlay.overlay
        width: 344
        modal: true
        focus: true
        padding: 22
        property int customMinutes: 20

        Overlay.modal: Rectangle {
            color: theme.light ? Qt.rgba(0, 0, 0, 0.25) : Qt.rgba(0, 0, 0, 0.55)
        }
        background: Rectangle {
            color: win.dockSurface
            border.color: win.dockBorder
            border.width: 1
            radius: Math.max(16, win.cardRadius)
        }

        ColumnLayout {
            width: parent.width
            spacing: 16
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            // Header with circular icon badge + title/status.
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    radius: 20
                    color: win.activeHaloInner

                    TintedIcon {
                        anchors.centerIn: parent
                        source: "qrc:/icons/clock.svg"
                        iconSize: 20
                        color: theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Label {
                        text: qsTr("Sleep timer")
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }

                    Label {
                        color: backend.sleepTimerActive ? theme.accent : win.mutedText
                        font.pixelSize: 12
                        font.weight: backend.sleepTimerActive ? Font.Medium : Font.Normal
                        text: backend.sleepTimerActive
                            ? qsTr("Fading out in %1").arg(win.formatCountdown(backend.sleepRemainingSeconds))
                            : qsTr("Fade out and pause automatically")
                    }
                }
            }

            // 3x2 tactile preset pads.
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: 10
                rowSpacing: 10

                Repeater {
                    model: [15, 25, 30, 45, 50, 60]
                    delegate: Rectangle {
                        id: presetPad
                        required property int modelData
                        objectName: "timerPreset_" + modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 44
                        radius: 10
                        color: padMouse.containsMouse ? win.tileActiveSurface : win.tileRestSurface
                        border.width: 1
                        border.color: padMouse.containsMouse ? win.tileBorderActive : win.tileBorderRest

                        Behavior on color { ColorAnimation { duration: backend.reduceMotion ? 0 : 140 } }
                        Behavior on border.color { ColorAnimation { duration: backend.reduceMotion ? 0 : 140 } }

                        Label {
                            anchors.centerIn: parent
                            text: qsTr("%Ln min", "", presetPad.modelData)
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: padMouse.containsMouse ? theme.accent : theme.foreground
                        }

                        MouseArea {
                            id: padMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                backend.startSleepTimer(presetPad.modelData)
                                sleepPopup.close()
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: win.hairline
            }

            // Sleek custom duration pill stepper + Start pill CTA.
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42
                    radius: 21
                    color: win.tileRestSurface
                    border.width: 1
                    border.color: customMinutesInput.activeFocus ? theme.accent : win.tileBorderRest

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 4

                        // Minus button.
                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 15
                            color: minusMouse.containsMouse ? win.tileHoverSurface : "transparent"

                            Label {
                                anchors.centerIn: parent
                                text: "−"
                                font.pixelSize: 16
                                color: theme.foreground
                            }

                            MouseArea {
                                id: minusMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    sleepPopup.customMinutes = Math.max(1, sleepPopup.customMinutes - 5)
                                    customMinutesInput.text = String(sleepPopup.customMinutes)
                                }
                            }
                        }

                        TextInput {
                            id: customMinutesInput
                            objectName: "customMinutesSpin"
                            Layout.fillWidth: true
                            horizontalAlignment: TextInput.AlignHCenter
                            verticalAlignment: TextInput.AlignVCenter
                            color: theme.foreground
                            selectionColor: theme.accent
                            selectedTextColor: theme.accentForeground
                            font.pixelSize: 14
                            font.weight: Font.Medium
                            validator: IntValidator { bottom: 1; top: 480 }
                            text: String(sleepPopup.customMinutes)
                            Accessible.name: qsTr("Custom minutes")
                            onTextEdited: {
                                const parsed = parseInt(text, 10)
                                if (!isNaN(parsed) && parsed >= 1 && parsed <= 480)
                                    sleepPopup.customMinutes = parsed
                            }
                            onAccepted: {
                                backend.startSleepTimer(sleepPopup.customMinutes)
                                sleepPopup.close()
                            }
                        }

                        // Plus button.
                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 15
                            color: plusMouse.containsMouse ? win.tileHoverSurface : "transparent"

                            Label {
                                anchors.centerIn: parent
                                text: "+"
                                font.pixelSize: 16
                                color: theme.foreground
                            }

                            MouseArea {
                                id: plusMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    sleepPopup.customMinutes = Math.min(480, sleepPopup.customMinutes + 5)
                                    customMinutesInput.text = String(sleepPopup.customMinutes)
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    id: startCustomTimerButton
                    objectName: "startCustomTimerButton"
                    Layout.preferredWidth: 96
                    Layout.preferredHeight: 42
                    radius: 21
                    color: theme.accent
                    opacity: startBtnMouse.pressed ? 0.84 : 1.0

                    Label {
                        anchors.centerIn: parent
                        text: qsTr("Start")
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: theme.accentForeground
                    }

                    MouseArea {
                        id: startBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.startSleepTimer(sleepPopup.customMinutes)
                            sleepPopup.close()
                        }
                    }
                }
            }

            Rectangle {
                objectName: "cancelTimerButton"
                visible: backend.sleepTimerActive
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: 19
                color: cancelMouse.containsMouse
                    ? Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.22)
                    : Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.12)
                border.width: 1
                border.color: Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.35)

                Label {
                    anchors.centerIn: parent
                    text: qsTr("Cancel timer")
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: theme.colors.red
                }

                MouseArea {
                    id: cancelMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        backend.cancelSleepTimer()
                        sleepPopup.close()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: win.hairline
            }

            // Gentle sleep fade duration selector.
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Label {
                    text: qsTr("Gentle fade")
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: win.mutedText
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: [0, 30, 45, 60]
                        delegate: Rectangle {
                            required property int modelData
                            readonly property bool chosen: backend.sleepGentleFadeMinutes === modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            radius: 8
                            color: chosen ? win.activeHaloInner : (fadeOptHover.containsMouse ? win.tileHoverSurface : win.tileRestSurface)
                            border.width: 1
                            border.color: chosen ? win.tileBorderActive : win.tileBorderRest

                            Label {
                                anchors.centerIn: parent
                                text: modelData === 0 ? qsTr("Off") : qsTr("%Ln min", "", modelData)
                                font.pixelSize: 11
                                font.weight: chosen ? Font.Medium : Font.Normal
                                color: chosen ? theme.accent : theme.foreground
                            }

                            MouseArea {
                                id: fadeOptHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.setSleepGentleFadeMinutes(modelData)
                            }
                        }
                    }
                }
            }

            // Optional Wake-me fade-in alarm + Sleep mode button.
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Label {
                    Layout.fillWidth: true
                    text: qsTr("Wake me")
                    font.pixelSize: 13
                    color: theme.foreground
                }

                BackdropStepper {
                    Layout.preferredWidth: 112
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
                    onToggled: function(value) { backend.setWakeEnabled(value) }
                }
            }

            Rectangle {
                objectName: "enterSleepModeButton"
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: 18
                color: enterSleepHover.containsMouse ? win.tileHoverSurface : win.tileRestSurface
                border.width: 1
                border.color: win.tileBorderRest

                Label {
                    anchors.centerIn: parent
                    text: qsTr("Sleep mode")
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: theme.foreground
                }

                MouseArea {
                    id: enterSleepHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        sleepPopup.close()
                        backend.setSleepMode(true)
                    }
                }
            }
        }
    }

    // Keyboard shortcuts overlay.
    Popup {
        id: help
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 24
        Overlay.modal: Rectangle {
            color: theme.light ? Qt.rgba(0, 0, 0, 0.25) : Qt.rgba(0, 0, 0, 0.55)
        }
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection
            border.width: 1
            radius: Math.min(12, win.cardRadius)
        }

        ColumnLayout {
            spacing: 8
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
                text: qsTr("Keyboard shortcuts")
                font.pixelSize: 16
                font.weight: Font.DemiBold
                Layout.bottomMargin: 4
            }

            Repeater {
                model: [
                    { keys: "Space", action: qsTr("Play or pause") },
                    { keys: "1–9 / P", action: qsTr("Switch mix presets") },
                    { keys: "Arrows", action: qsTr("Select a sound") },
                    { keys: "Enter", action: qsTr("Toggle selected sound") },
                    { keys: "S", action: qsTr("Solo selected sound") },
                    { keys: "F", action: qsTr("Filter active sounds") },
                    { keys: "R", action: qsTr("Surprise me") },
                    { keys: "M", action: qsTr("Mini mode") },
                    { keys: "A", action: qsTr("Add custom sound") },
                    { keys: "H / L", action: qsTr("Adjust selected volume") },
                    { keys: "+ / -", action: qsTr("Adjust master volume") },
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
                    spacing: 20

                    Label {
                        Layout.preferredWidth: 76
                        text: modelData.keys
                        color: theme.accent
                        font.bold: true
                    }
                    Label { text: modelData.action }
                }
            }
        }
    }

    // Random one-shots configuration popup.
    Popup {
        id: oneShotsPopup
        objectName: "oneShotsPopup"
        anchors.centerIn: Overlay.overlay
        width: 330
        modal: true
        focus: true
        padding: 20

        Overlay.modal: Rectangle {
            color: theme.light ? Qt.rgba(0, 0, 0, 0.25) : Qt.rgba(0, 0, 0, 0.55)
        }
        background: Rectangle {
            color: win.dockSurface
            border.color: win.dockBorder
            border.width: 1
            radius: Math.max(16, win.cardRadius)
        }

        ColumnLayout {
            width: parent.width
            spacing: 12
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Random one-shots")
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }

                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Layer occasional nature events")
                        font.pixelSize: 12
                        color: win.mutedText
                    }
                }

                BackdropSwitch {
                    objectName: "oneShotsSwitch"
                    checked: backend.oneShotsEnabled
                    onToggled: function(value) { backend.setOneShotsEnabled(value) }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: win.hairline
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Label {
                    text: qsTr("Intensity")
                    font.pixelSize: 13
                    color: theme.foreground
                }

                Slider {
                    id: oneShotsIntensitySlider
                    objectName: "oneShotsIntensitySlider"
                    Layout.fillWidth: true
                    enabled: backend.oneShotsEnabled
                    from: 0.0
                    to: 1.0
                    stepSize: 0.05
                    value: backend.oneShotsIntensity
                    focusPolicy: Qt.NoFocus
                    onMoved: backend.setOneShotsIntensity(value)
                }

                Label {
                    Layout.preferredWidth: 36
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: 12
                    color: win.mutedText
                    text: win.formatPercent(backend.oneShotsIntensity)
                }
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
                    Layout.preferredHeight: 28
                    spacing: 8

                    Label {
                        Layout.fillWidth: true
                        text: modelData.label
                        font.pixelSize: 13
                        color: backend.oneShotsEnabled ? theme.foreground : win.mutedText
                    }

                    BackdropSwitch {
                        enabled: backend.oneShotsEnabled
                        checked: !!backend.oneShotEvents[modelData.id]
                        onToggled: function(value) { backend.setOneShotEventEnabled(modelData.id, value) }
                    }
                }
            }
        }
    }

    // Focus session (Pomodoro) configuration and status popup.
    Popup {
        id: focusPopup
        objectName: "focusPopup"
        anchors.centerIn: Overlay.overlay
        width: 368
        modal: true
        focus: true
        padding: 22

        Overlay.modal: Rectangle {
            color: theme.light ? Qt.rgba(0, 0, 0, 0.25) : Qt.rgba(0, 0, 0, 0.55)
        }
        background: Rectangle {
            color: win.dockSurface
            border.color: win.dockBorder
            border.width: 1
            radius: Math.max(16, win.cardRadius)
        }

        ColumnLayout {
            width: parent.width
            spacing: 14
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Label {
                        Layout.fillWidth: true
                        text: backend.focusActive
                            ? win.focusStageLabel(backend.focusStage) + " · " + win.formatCountdown(backend.focusRemainingSeconds)
                            : qsTr("Focus session")
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        color: backend.focusActive ? theme.accent : theme.foreground
                    }

                    Label {
                        Layout.fillWidth: true
                        text: backend.focusActive
                            ? qsTr("Cycle %1 of %2").arg(backend.focusCycle).arg(backend.focusLongBreakInterval)
                            : qsTr("Timed focus and break intervals")
                        font.pixelSize: 12
                        color: win.mutedText
                    }
                }

                BackdropPillButton {
                    visible: backend.focusActive
                    text: qsTr("Skip")
                    onClicked: backend.skipFocusStage()
                }

                BackdropPillButton {
                    objectName: "focusStartStopButton"
                    text: backend.focusActive ? qsTr("Stop") : qsTr("Start")
                    primary: !backend.focusActive
                    danger: backend.focusActive
                    onClicked: {
                        if (backend.focusActive)
                            backend.stopFocusSession()
                        else
                            backend.startFocusSession()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: win.hairline
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 14
                rowSpacing: 10

                Label { text: qsTr("Work (min)"); font.pixelSize: 13; color: win.mutedText }
                BackdropStepper {
                    Layout.alignment: Qt.AlignRight
                    valueText: String(backend.focusWorkMinutes)
                    onDecrement: backend.setFocusWorkMinutes(backend.focusWorkMinutes - 5)
                    onIncrement: backend.setFocusWorkMinutes(backend.focusWorkMinutes + 5)
                }

                Label { text: qsTr("Break (min)"); font.pixelSize: 13; color: win.mutedText }
                BackdropStepper {
                    Layout.alignment: Qt.AlignRight
                    valueText: String(backend.focusBreakMinutes)
                    onDecrement: backend.setFocusBreakMinutes(backend.focusBreakMinutes - 1)
                    onIncrement: backend.setFocusBreakMinutes(backend.focusBreakMinutes + 1)
                }

                Label { text: qsTr("Long break (min)"); font.pixelSize: 13; color: win.mutedText }
                BackdropStepper {
                    Layout.alignment: Qt.AlignRight
                    valueText: String(backend.focusLongBreakMinutes)
                    onDecrement: backend.setFocusLongBreakMinutes(backend.focusLongBreakMinutes - 5)
                    onIncrement: backend.setFocusLongBreakMinutes(backend.focusLongBreakMinutes + 5)
                }

                Label { text: qsTr("Work preset"); font.pixelSize: 13; color: win.mutedText }
                BackdropComboBox {
                    Layout.fillWidth: true
                    model: win.presetNames()
                    currentIndex: Math.max(0, model.indexOf(backend.focusWorkPreset))
                    onActivated: backend.setFocusWorkPreset(currentText)
                }

                Label { text: qsTr("Break preset"); font.pixelSize: 13; color: win.mutedText }
                BackdropComboBox {
                    Layout.fillWidth: true
                    model: win.presetNames()
                    currentIndex: Math.max(0, model.indexOf(backend.focusBreakPreset))
                    onActivated: backend.setFocusBreakPreset(currentText)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: win.hairline
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Label { Layout.fillWidth: true; text: qsTr("Transition chime"); font.pixelSize: 13; color: theme.foreground }
                    BackdropSwitch {
                        checked: backend.focusChimeEnabled
                        onToggled: function(value) { backend.setFocusChimeEnabled(value) }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Label { Layout.fillWidth: true; text: qsTr("Desktop notification"); font.pixelSize: 13; color: theme.foreground }
                    BackdropSwitch {
                        checked: backend.focusNotifyEnabled
                        onToggled: function(value) { backend.setFocusNotifyEnabled(value) }
                    }
                }
            }
        }
    }

    // Breathing guide popup (4-7-8 and Box breathing, respecting Reduce motion).
    Popup {
        id: breathingPopup
        objectName: "breathingPopup"
        anchors.centerIn: Overlay.overlay
        width: 320
        modal: true
        focus: true
        padding: 22

        property string pattern: "478" // "478" or "box"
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

        onOpened: {
            phaseElapsed = 0.0
            stageIndex = 0
            circleScale = 0.50
        }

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

        Overlay.modal: Rectangle {
            color: theme.light ? Qt.rgba(0, 0, 0, 0.25) : Qt.rgba(0, 0, 0, 0.55)
        }
        background: Rectangle {
            color: win.dockSurface
            border.color: win.dockBorder
            border.width: 1
            radius: Math.max(16, win.cardRadius)
        }

        ColumnLayout {
            width: parent.width
            spacing: 16
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true

                Label {
                    Layout.fillWidth: true
                    text: qsTr("Breathing guide")
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                }

                RowLayout {
                    spacing: 6

                    Repeater {
                        model: [
                            { id: "478", label: "4-7-8" },
                            { id: "box", label: qsTr("Box") }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool chosen: breathingPopup.pattern === modelData.id
                            Layout.preferredWidth: patLabel.implicitWidth + 16
                            Layout.preferredHeight: 26
                            radius: 13
                            color: chosen ? win.activeHaloInner : win.tileRestSurface
                            border.width: 1
                            border.color: chosen ? win.tileBorderActive : win.tileBorderRest

                            Label {
                                id: patLabel
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: 11
                                font.weight: chosen ? Font.Medium : Font.Normal
                                color: chosen ? theme.accent : theme.foreground
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    breathingPopup.pattern = modelData.id
                                    breathingPopup.stageIndex = 0
                                    breathingPopup.phaseElapsed = 0.0
                                }
                            }
                        }
                    }
                }
            }

            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 160
                Layout.preferredHeight: 160

                Rectangle {
                    anchors.centerIn: parent
                    width: 150
                    height: 150
                    radius: 75
                    color: win.activeHaloInner
                    border.width: 2
                    border.color: theme.accent
                    scale: backend.reduceMotion ? 0.85 : breathingPopup.circleScale
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 2

                    Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: breathingPopup.stages[breathingPopup.stageIndex].label
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }

                    Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: String(Math.max(1, Math.ceil(breathingPopup.stages[breathingPopup.stageIndex].secs - breathingPopup.phaseElapsed)))
                        font.pixelSize: 22
                        font.weight: Font.Light
                        color: theme.accent
                    }
                }
            }
        }
    }

    // Window-aware presets popup (Hyprland active window class -> preset rules).
    Popup {
        id: windowRulesPopup
        objectName: "windowRulesPopup"
        anchors.centerIn: Overlay.overlay
        width: 380
        modal: true
        focus: true
        padding: 20

        Overlay.modal: Rectangle {
            color: theme.light ? Qt.rgba(0, 0, 0, 0.25) : Qt.rgba(0, 0, 0, 0.55)
        }
        background: Rectangle {
            color: win.dockSurface
            border.color: win.dockBorder
            border.width: 1
            radius: Math.max(16, win.cardRadius)
        }

        ColumnLayout {
            width: parent.width
            spacing: 12
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Window-aware presets")
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }

                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Switch presets when a window is focused")
                        font.pixelSize: 12
                        color: win.mutedText
                    }
                }

                BackdropSwitch {
                    objectName: "windowRulesSwitch"
                    checked: backend.windowRulesEnabled
                    onToggled: function(value) { backend.setWindowRulesEnabled(value) }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: win.hairline
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                TextField {
                    id: windowClassField
                    objectName: "windowClassField"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    placeholderText: qsTr("Window class (e.g. code)")
                    font.pixelSize: 12
                    leftPadding: 10
                    rightPadding: 10
                    verticalAlignment: TextInput.AlignVCenter
                    background: Rectangle {
                        radius: 9
                        color: win.tileRestSurface
                        border.width: 1
                        border.color: windowClassField.activeFocus ? theme.accent : win.tileBorderRest
                    }
                    onAccepted: {
                        if (backend.addWindowRule(text, windowRulePresetCombo.currentText))
                            text = ""
                    }
                }

                BackdropComboBox {
                    id: windowRulePresetCombo
                    objectName: "windowRulePresetCombo"
                    Layout.preferredWidth: 128
                    model: win.presetNames()
                }

                BackdropPillButton {
                    objectName: "addWindowRuleButton"
                    text: qsTr("Add")
                    primary: true
                    implicitWidth: 62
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
                text: qsTr("No window rules yet")
                font.pixelSize: 12
                color: win.mutedText
                horizontalAlignment: Text.AlignHCenter
                topPadding: 6
                bottomPadding: 6
            }

            Repeater {
                model: backend.windowRules
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 8
                    color: win.tileRestSurface
                    border.width: 1
                    border.color: win.tileBorderRest

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 6
                        spacing: 8

                        Label {
                            text: modelData.windowClass
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: theme.foreground
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Label {
                            text: "→"
                            font.pixelSize: 12
                            color: win.mutedText
                        }

                        Label {
                            text: modelData.presetName
                            font.pixelSize: 12
                            color: theme.accent
                            elide: Text.ElideRight
                            Layout.maximumWidth: 120
                        }

                        ToolButton {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            padding: 0
                            focusPolicy: Qt.NoFocus
                            text: "×"
                            font.pixelSize: 14
                            Accessible.name: qsTr("Remove window rule")
                            onClicked: backend.removeWindowRule(modelData.windowClass)
                        }
                    }
                }
            }
        }
    }
}
