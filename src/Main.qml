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

    Shortcut { sequence: "?"; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "Space"; onActivated: backend.togglePlayback() }
    Shortcut { sequence: "X"; onActivated: backend.stopAll() }
    Shortcut { sequence: "T"; onActivated: sleepPopup.opened ? sleepPopup.close() : sleepPopup.open() }
    Shortcut { sequence: "Right"; onActivated: win.moveSelection(win.rightToLeft ? -1 : 1) }
    Shortcut { sequence: "Left"; onActivated: win.moveSelection(win.rightToLeft ? 1 : -1) }
    Shortcut { sequence: "Down"; onActivated: win.moveSelection(soundGrid.columns) }
    Shortcut { sequence: "Up"; onActivated: win.moveSelection(-soundGrid.columns) }
    Shortcut { sequence: "J"; onActivated: win.moveSelection(1) }
    Shortcut { sequence: "K"; onActivated: win.moveSelection(-1) }
    Shortcut { sequence: "H"; onActivated: win.adjustSelectedVolume(-0.05) }
    Shortcut { sequence: "L"; onActivated: win.adjustSelectedVolume(0.05) }
    Shortcut {
        sequences: ["Return", "Enter"]
        onActivated: {
            const id = win.selectedSoundId()
            if (id.length > 0)
                backend.toggleSound(id)
        }
    }
    Shortcut { sequences: ["+", "="]; onActivated: backend.setMasterVolume(backend.masterVolume + 0.05) }
    Shortcut { sequence: "-"; onActivated: backend.setMasterVolume(backend.masterVolume - 0.05) }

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

            // Minimal top header: centered title + right menu button.
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 48

                Label {
                    anchors.centerIn: parent
                    text: "Backdrop"
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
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

                readonly property int columns: Math.max(2, Math.floor(width / 210))
                cellWidth: Math.floor(width / columns)
                cellHeight: 182

                delegate: Item {
                    id: soundTile
                    required property int index
                    required property string soundId
                    required property string name
                    required property bool active
                    required property real volume
                    required property string error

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

                        // Clickable upper area (icon + label) toggles the sound.
                        MouseArea {
                            id: tileMouse
                            objectName: "soundToggle_" + soundTile.soundId
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: tileSlider.top
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: soundTile.name
                            Accessible.checked: soundTile.active
                            onClicked: {
                                soundGrid.currentIndex = soundTile.index
                                backend.toggleSound(soundTile.soundId)
                            }
                        }

                        // Circular active halo + centered monochrome line icon.
                        Rectangle {
                            id: iconHalo
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            anchors.topMargin: 16
                            width: 76
                            height: 76
                            radius: 38
                            color: soundTile.active ? win.activeHalo : "transparent"

                            Behavior on color { ColorAnimation { duration: 180 } }

                            TintedIcon {
                                anchors.centerIn: parent
                                source: "qrc:/icons/" + soundTile.soundId + ".svg"
                                iconSize: 42
                                color: soundTile.active ? theme.accent : theme.foreground
                                opacity: soundTile.active ? 1.0 : 0.85
                            }
                        }

                        // Sound name.
                        Label {
                            id: tileLabel
                            anchors.top: iconHalo.bottom
                            anchors.topMargin: 12
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: soundTile.name
                            font.pixelSize: 15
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
                            anchors.bottomMargin: 14
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(parent.width - 32, 168)
                            height: 24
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
                                implicitWidth: 148
                                implicitHeight: 5
                                width: tileSlider.availableWidth
                                height: implicitHeight
                                radius: 2.5
                                color: win.inactiveTrack

                                Rectangle {
                                    width: tileSlider.visualPosition * parent.width
                                    height: parent.height
                                    radius: 2.5
                                    color: soundTile.active ? theme.accent : win.inactiveFill
                                }
                            }

                            handle: Rectangle {
                                x: tileSlider.leftPadding + tileSlider.visualPosition * (tileSlider.availableWidth - width)
                                y: tileSlider.topPadding + tileSlider.availableHeight / 2 - height / 2
                                implicitWidth: tileSlider.pressed || soundTile.hovered ? 14 : 10
                                implicitHeight: tileSlider.pressed || soundTile.hovered ? 14 : 10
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

    // Top-right menu popover (Autoplay, Clear all, Sleep timer, Shortcuts).
    Popup {
        id: menuPopup
        objectName: "menuPopup"
        x: win.rightToLeft ? 16 : win.width - width - 16
        y: 48
        width: 240
        modal: false
        focus: true
        padding: 12
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection
            border.width: 1
            radius: theme.radius > 0 ? theme.radius : 10
        }

        ColumnLayout {
            width: parent.width
            spacing: 6
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Switch {
                id: autoplaySwitch
                objectName: "autoplaySwitch"
                Layout.fillWidth: true
                text: qsTr("Autoplay on launch")
                checked: backend.autoplay
                focusPolicy: Qt.NoFocus
                font.pixelSize: 13
                onToggled: backend.setAutoplay(checked)
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: win.hairline
            }

            Button {
                Layout.fillWidth: true
                flat: true
                Material.roundedScale: theme.radius
                focusPolicy: Qt.NoFocus
                text: qsTr("Sleep timer")
                onClicked: {
                    menuPopup.close()
                    sleepPopup.open()
                }
            }

            Button {
                objectName: "stopAllButton"
                Layout.fillWidth: true
                flat: true
                enabled: backend.activeCount > 0 || backend.playing
                Material.roundedScale: theme.radius
                focusPolicy: Qt.NoFocus
                text: qsTr("Stop all sounds")
                onClicked: {
                    backend.stopAll()
                    menuPopup.close()
                }
            }

            Button {
                Layout.fillWidth: true
                flat: true
                Material.roundedScale: theme.radius
                focusPolicy: Qt.NoFocus
                text: qsTr("Keyboard shortcuts")
                onClicked: {
                    menuPopup.close()
                    help.open()
                }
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
                columns: 2
                columnSpacing: 8
                rowSpacing: 8

                Repeater {
                    model: [15, 30, 45, 60]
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
                    { keys: "Arrows", action: qsTr("Select a sound") },
                    { keys: "Enter", action: qsTr("Toggle selected sound") },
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
