import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Effects
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: backend.windowWidth
    height: backend.windowHeight
    minimumWidth: 420
    minimumHeight: 420
    visible: true
    title: "Backdrop"
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property bool textInputFocused: presetNameField.activeFocus || customMinutesSpin.activeFocus
    readonly property color hoverSurface: theme.light
        ? Qt.rgba(0, 0, 0, 0.055)
        : Qt.rgba(1, 1, 1, 0.065)
    readonly property color activeHalo: theme.light
        ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
        : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.22)
    readonly property color barSurface: theme.light
        ? Qt.rgba(0, 0, 0, 0.03)
        : Qt.rgba(0, 0, 0, 0.18)
    readonly property color hairline: theme.light
        ? Qt.rgba(0, 0, 0, 0.08)
        : Qt.rgba(1, 1, 1, 0.07)
    readonly property color mutedText: theme.light
        ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.62)
        : Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.65)
    readonly property color inactiveTrack: theme.light
        ? Qt.rgba(0, 0, 0, 0.14)
        : Qt.rgba(1, 1, 1, 0.14)
    readonly property color inactiveFill: theme.light
        ? Qt.rgba(0, 0, 0, 0.28)
        : Qt.rgba(1, 1, 1, 0.30)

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

    Shortcut { sequence: "?"; enabled: !win.textInputFocused; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Q"; enabled: !win.textInputFocused; onActivated: Qt.quit() }
    Shortcut { sequence: "Space"; enabled: !win.textInputFocused; onActivated: backend.togglePlayback() }
    Shortcut { sequence: "X"; enabled: !win.textInputFocused; onActivated: backend.stopAll() }
    Shortcut { sequence: "T"; enabled: !win.textInputFocused; onActivated: sleepPopup.opened ? sleepPopup.close() : sleepPopup.open() }
    Shortcut { sequence: "P"; enabled: !win.textInputFocused; onActivated: presetsPopup.opened ? presetsPopup.close() : presetsPopup.open() }
    Shortcut { sequence: "F"; enabled: !win.textInputFocused; onActivated: backend.setActiveOnly(!backend.activeOnly) }
    Shortcut { sequence: "A"; enabled: !win.textInputFocused; onActivated: backend.pickCustomSound() }
    Shortcut {
        sequence: "S"
        enabled: !win.textInputFocused
        onActivated: {
            const id = win.selectedSoundId()
            if (id.length > 0)
                backend.soloSound(id)
        }
    }
    Shortcut { sequence: "Right"; enabled: !win.textInputFocused; onActivated: win.moveSelection(win.rightToLeft ? -1 : 1) }
    Shortcut { sequence: "Left"; enabled: !win.textInputFocused; onActivated: win.moveSelection(win.rightToLeft ? 1 : -1) }
    Shortcut { sequence: "Down"; enabled: !win.textInputFocused; onActivated: win.moveSelection(soundGrid.columns) }
    Shortcut { sequence: "Up"; enabled: !win.textInputFocused; onActivated: win.moveSelection(-soundGrid.columns) }
    Shortcut { sequence: "J"; enabled: !win.textInputFocused; onActivated: win.moveSelection(1) }
    Shortcut { sequence: "K"; enabled: !win.textInputFocused; onActivated: win.moveSelection(-1) }
    Shortcut { sequence: "H"; enabled: !win.textInputFocused; onActivated: win.adjustSelectedVolume(-0.05) }
    Shortcut { sequence: "L"; enabled: !win.textInputFocused; onActivated: win.adjustSelectedVolume(0.05) }
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: !win.textInputFocused
        onActivated: {
            const id = win.selectedSoundId()
            if (id.length > 0)
                backend.toggleSound(id)
        }
    }
    Shortcut { sequences: ["+", "="]; enabled: !win.textInputFocused; onActivated: backend.setMasterVolume(backend.masterVolume + 0.05) }
    Shortcut { sequence: "-"; enabled: !win.textInputFocused; onActivated: backend.setMasterVolume(backend.masterVolume - 0.05) }
    Shortcut { sequence: "1"; enabled: !win.textInputFocused; onActivated: backend.applyPresetByIndex(0) }
    Shortcut { sequence: "2"; enabled: !win.textInputFocused; onActivated: backend.applyPresetByIndex(1) }
    Shortcut { sequence: "3"; enabled: !win.textInputFocused; onActivated: backend.applyPresetByIndex(2) }
    Shortcut { sequence: "4"; enabled: !win.textInputFocused; onActivated: backend.applyPresetByIndex(3) }
    Shortcut { sequence: "5"; enabled: !win.textInputFocused; onActivated: backend.applyPresetByIndex(4) }
    Shortcut { sequence: "6"; enabled: !win.textInputFocused; onActivated: backend.applyPresetByIndex(5) }
    Shortcut { sequence: "7"; enabled: !win.textInputFocused; onActivated: backend.applyPresetByIndex(6) }
    Shortcut { sequence: "8"; enabled: !win.textInputFocused; onActivated: backend.applyPresetByIndex(7) }
    Shortcut { sequence: "9"; enabled: !win.textInputFocused; onActivated: backend.applyPresetByIndex(8) }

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

    // Right-to-left languages mirror the window; the Translator sets the
    // application's layout direction.
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Minimal top header: left presets pill + centered title + right menu button.
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 48

                Item {
                    id: presetsButton
                    objectName: "presetsButton"
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: presetPillLabel.implicitWidth + 24
                    height: 30
                    Accessible.role: Accessible.Button
                    Accessible.name: qsTr("Presets")

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.min(8, theme.radius > 0 ? theme.radius : 8)
                        color: backend.currentPreset.length > 0
                            ? win.activeHalo
                            : (presetsHover.containsMouse || presetsPopup.opened ? win.hoverSurface : "transparent")
                        border.width: 1
                        border.color: backend.currentPreset.length > 0 ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.45) : win.hairline
                    }

                    Label {
                        id: presetPillLabel
                        anchors.centerIn: parent
                        text: backend.currentPreset.length > 0 ? backend.currentPreset : qsTr("Presets")
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: backend.currentPreset.length > 0 ? theme.accent : win.mutedText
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
                    anchors.left: presetsButton.right
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: activeOnlyLabel.implicitWidth + 20
                    height: 30
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: qsTr("Active only")
                    Accessible.checked: backend.activeOnly

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.min(8, theme.radius > 0 ? theme.radius : 8)
                        color: backend.activeOnly
                            ? win.activeHalo
                            : (activeOnlyHover.containsMouse ? win.hoverSurface : "transparent")
                        border.width: 1
                        border.color: backend.activeOnly ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.45) : win.hairline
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

                Label {
                    anchors.centerIn: parent
                    text: "Backdrop"
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }

                Item {
                    id: addSoundButton
                    objectName: "addSoundButton"
                    anchors.right: menuButton.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 34
                    Accessible.role: Accessible.Button
                    Accessible.name: qsTr("Add custom sound")

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.min(8, theme.radius > 0 ? theme.radius : 8)
                        color: addSoundHover.containsMouse ? win.hoverSurface : "transparent"
                    }

                    TintedIcon {
                        anchors.centerIn: parent
                        source: "qrc:/icons/plus.svg"
                        iconSize: 20
                        color: theme.foreground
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
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 34
                    Accessible.role: Accessible.Button
                    Accessible.name: qsTr("Shortcuts (?)")

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.min(8, theme.radius > 0 ? theme.radius : 8)
                        color: menuHover.containsMouse ? win.hoverSurface : "transparent"
                    }

                    TintedIcon {
                        anchors.centerIn: parent
                        source: "qrc:/icons/menu.svg"
                        iconSize: 20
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

            // Inline audio error banner, shown only when an error occurs.
            Rectangle {
                visible: backend.statusError.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: 24
                Layout.rightMargin: 24
                Layout.bottomMargin: 8
                implicitHeight: errorText.implicitHeight + 14
                radius: theme.radius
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

            // Responsive Blanket-style icon tile grid.
            GridView {
                id: soundGrid
                objectName: "soundList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 20
                Layout.rightMargin: 20
                Layout.topMargin: 4
                Layout.bottomMargin: 8
                clip: true
                model: backend.sounds
                currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                readonly property int columns: Math.max(2, Math.floor(width / 250))
                cellWidth: Math.floor(width / columns)
                cellHeight: 228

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

                    readonly property bool selected: soundGrid.currentIndex === index
                    readonly property bool hovered: tileMouse.containsMouse

                    width: soundGrid.cellWidth
                    height: soundGrid.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 6
                        radius: theme.radius > 0 ? theme.radius : 12
                        color: (soundTile.hovered || soundTile.selected) ? win.hoverSurface : "transparent"

                        Behavior on color { ColorAnimation { duration: 140 } }

                        // Clickable upper area (icon + label) toggles on left-click, solos on right-click.
                        MouseArea {
                            id: tileMouse
                            objectName: "soundToggle_" + soundTile.soundId
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: tileSlider.top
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

                        // Subtle Solo pill when this tile is soloed.
                        Rectangle {
                            visible: backend.soloedSoundId === soundTile.soundId
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.topMargin: 8
                            anchors.rightMargin: 8
                            width: soloBadgeLabel.implicitWidth + 12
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

                        // Subtle hover remove button for user-added custom sounds.
                        ToolButton {
                            visible: soundTile.custom && (soundTile.hovered || soundTile.selected)
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.topMargin: 4
                            anchors.leftMargin: 4
                            width: 26
                            height: 26
                            padding: 0
                            focusPolicy: Qt.NoFocus
                            text: "×"
                            font.pixelSize: 14
                            Accessible.name: qsTr("Remove custom sound")
                            onClicked: backend.removeCustomSound(soundTile.soundId)
                        }

                        // Circular active halo + centered monochrome line icon.
                        Rectangle {
                            id: iconHalo
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            anchors.topMargin: 22
                            width: 96
                            height: 96
                            radius: 48
                            color: soundTile.active ? win.activeHalo : "transparent"

                            Behavior on color { ColorAnimation { duration: 180 } }

                            TintedIcon {
                                anchors.centerIn: parent
                                source: "qrc:/icons/" + soundTile.iconKey + ".svg"
                                iconSize: 54
                                color: soundTile.active ? theme.accent : theme.foreground
                                opacity: soundTile.active ? 1.0 : 0.85
                            }
                        }

                        // Sound name.
                        Label {
                            id: tileLabel
                            anchors.top: iconHalo.bottom
                            anchors.topMargin: 16
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: soundTile.name
                            font.pixelSize: 17
                            font.weight: soundTile.active ? Font.Medium : Font.Normal
                            color: soundTile.active ? theme.foreground : win.mutedText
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

                        // Slim, quiet per-sound volume slider at the bottom of the tile.
                        Slider {
                            id: tileSlider
                            objectName: "soundSlider_" + soundTile.soundId
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 18
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(parent.width - 36, 204)
                            height: 26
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
                                implicitWidth: 180
                                implicitHeight: 6
                                width: tileSlider.availableWidth
                                height: implicitHeight
                                radius: 3
                                color: win.inactiveTrack

                                Rectangle {
                                    width: tileSlider.visualPosition * parent.width
                                    height: parent.height
                                    radius: 3
                                    color: soundTile.active ? theme.accent : win.inactiveFill
                                }
                            }

                            handle: Rectangle {
                                x: tileSlider.leftPadding + tileSlider.visualPosition * (tileSlider.availableWidth - width)
                                y: tileSlider.topPadding + tileSlider.availableHeight / 2 - height / 2
                                implicitWidth: tileSlider.pressed || soundTile.hovered ? 16 : 12
                                implicitHeight: tileSlider.pressed || soundTile.hovered ? 16 : 12
                                radius: width / 2
                                color: soundTile.active ? theme.accent : win.inactiveFill
                                opacity: soundTile.active || soundTile.hovered || tileSlider.pressed ? 1.0 : 0.6
                            }
                        }
                    }
                }
            }

            // Calm bottom transport bar matching the reference layout.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 62
                color: win.barSurface

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: win.hairline
                }

                // Quiet left status readout.
                Label {
                    objectName: "statusLabel"
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: 12
                    color: win.mutedText
                    text: backend.activeCount > 0
                        ? qsTr("%Ln sounds active", "", backend.activeCount)
                        : qsTr("No sounds active")
                }

                // Centered transport cluster: Master Volume | Circular Play/Pause | Sleep Timer.
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 20

                    // Master volume popover trigger.
                    Item {
                        id: volumeButton
                        objectName: "volumeButton"
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Master volume")

                        Rectangle {
                            anchors.fill: parent
                            radius: 18
                            color: volMouse.containsMouse || volumePopup.opened ? win.hoverSurface : "transparent"
                        }

                        TintedIcon {
                            anchors.centerIn: parent
                            source: "qrc:/icons/volume.svg"
                            iconSize: 20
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

                    // Prominent circular Play / Pause button.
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
                            opacity: playButton.down ? 0.85 : 1.0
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

                    // Sleep timer / more options button.
                    Item {
                        id: timerButton
                        objectName: "timerButton"
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Sleep timer")

                        Rectangle {
                            anchors.fill: parent
                            radius: 18
                            color: timerMouse.containsMouse || sleepPopup.opened ? win.hoverSurface : "transparent"
                        }

                        TintedIcon {
                            anchors.centerIn: parent
                            source: backend.sleepTimerActive ? "qrc:/icons/clock.svg" : "qrc:/icons/dots.svg"
                            iconSize: 20
                            color: backend.sleepTimerActive ? theme.accent : theme.foreground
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

                // Quiet right countdown readout when sleep timer is active.
                Label {
                    visible: backend.sleepTimerActive
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: theme.accent
                    text: win.formatCountdown(backend.sleepRemainingSeconds)
                }
            }
        }
    }

    // Presets popover anchored under the top-left Presets pill.
    Popup {
        id: presetsPopup
        objectName: "presetsPopup"
        x: win.rightToLeft ? win.width - width - 16 : 16
        y: 48
        width: 276
        modal: false
        focus: true
        padding: 14
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection
            border.width: 1
            radius: theme.radius > 0 ? theme.radius : 10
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
                    radius: Math.min(8, theme.radius > 0 ? theme.radius : 8)
                    color: isCurrent ? win.activeHalo : (presetRowHover.containsMouse ? win.hoverSurface : "transparent")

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
                        anchors.leftMargin: 10
                        anchors.rightMargin: 6
                        spacing: 8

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
        }
    }

    // Top-right menu popover (Autoplay, Background playback, Actions).
    Popup {
        id: menuPopup
        objectName: "menuPopup"
        x: win.rightToLeft ? 16 : win.width - width - 16
        y: 48
        width: 280
        modal: false
        focus: true
        padding: 8
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection
            border.width: 1
            radius: theme.radius > 0 ? theme.radius : 10
        }

        component MenuToggleRow: Rectangle {
            id: toggleRow
            property string labelText: ""
            property bool checked: false
            signal toggled(bool value)

            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: Math.min(6, theme.radius > 0 ? theme.radius : 6)
            color: toggleMouse.containsMouse ? win.hoverSurface : "transparent"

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

                    Behavior on color { ColorAnimation { duration: 140 } }

                    Rectangle {
                        width: 14
                        height: 14
                        radius: 7
                        anchors.verticalCenter: parent.verticalCenter
                        x: toggleRow.checked ? parent.width - width - 2 : 2
                        color: toggleRow.checked ? theme.accentForeground : theme.foreground
                        opacity: toggleRow.checked ? 1.0 : 0.75

                        Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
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
            radius: Math.min(6, theme.radius > 0 ? theme.radius : 6)
            color: rowEnabled && actionMouse.containsMouse ? win.hoverSurface : "transparent"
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

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                color: win.hairline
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
                labelText: qsTr("Sleep timer")
                shortcutHint: "T"
                onTriggered: {
                    menuPopup.close()
                    sleepPopup.open()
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

    // Master volume popover anchored above the bottom bar.
    Popup {
        id: volumePopup
        objectName: "volumePopup"
        x: Math.round((win.width - width) / 2)
        y: win.height - height - 70
        width: 260
        modal: false
        focus: true
        padding: 14
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection
            border.width: 1
            radius: theme.radius > 0 ? theme.radius : 10
        }

        RowLayout {
            width: parent.width
            spacing: 10
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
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
    }

    // Sleep timer popover.
    Popup {
        id: sleepPopup
        objectName: "sleepPopup"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 20
        Overlay.modal: Rectangle {
            color: theme.light ? Qt.rgba(0, 0, 0, 0.25) : Qt.rgba(0, 0, 0, 0.55)
        }
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection
            border.width: 1
            radius: theme.radius > 0 ? theme.radius : 10
        }

        ColumnLayout {
            spacing: 12
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
                text: qsTr("Sleep timer")
                font.pixelSize: 16
                font.weight: Font.DemiBold
            }

            Label {
                color: win.mutedText
                font.pixelSize: 12
                text: backend.sleepTimerActive
                    ? qsTr("Fading out in %1").arg(win.formatCountdown(backend.sleepRemainingSeconds))
                    : qsTr("Fade out and pause automatically")
            }

            GridLayout {
                columns: 3
                columnSpacing: 8
                rowSpacing: 8

                Repeater {
                    model: [15, 25, 30, 45, 50, 60]
                    delegate: Button {
                        required property int modelData
                        objectName: "timerPreset_" + modelData
                        Layout.fillWidth: true
                        Material.roundedScale: theme.radius
                        focusPolicy: Qt.NoFocus
                        text: qsTr("%Ln min", "", modelData)
                        onClicked: {
                            backend.startSleepTimer(modelData)
                            sleepPopup.close()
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
                spacing: 8

                SpinBox {
                    id: customMinutesSpin
                    objectName: "customMinutesSpin"
                    from: 1
                    to: 480
                    value: 20
                    editable: true
                    Layout.fillWidth: true
                    Accessible.name: qsTr("Custom minutes")
                }

                Button {
                    id: startCustomTimerButton
                    objectName: "startCustomTimerButton"
                    text: qsTr("Start")
                    highlighted: true
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    onClicked: {
                        backend.startSleepTimer(customMinutesSpin.value)
                        sleepPopup.close()
                    }
                    contentItem: Label {
                        text: startCustomTimerButton.text
                        font: startCustomTimerButton.font
                        color: theme.accentForeground
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Button {
                objectName: "cancelTimerButton"
                visible: backend.sleepTimerActive
                Layout.fillWidth: true
                flat: true
                Material.roundedScale: theme.radius
                focusPolicy: Qt.NoFocus
                text: qsTr("Cancel timer")
                onClicked: {
                    backend.cancelSleepTimer()
                    sleepPopup.close()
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
            radius: theme.radius > 0 ? theme.radius : 10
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
                    { keys: "A", action: qsTr("Add custom sound") },
                    { keys: "H / L", action: qsTr("Adjust selected volume") },
                    { keys: "+ / -", action: qsTr("Adjust master volume") },
                    { keys: "X", action: qsTr("Stop all sounds") },
                    { keys: "T", action: qsTr("Sleep timer") },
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
}
