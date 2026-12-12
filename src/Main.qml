import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: backend.windowWidth
    height: backend.windowHeight
    minimumWidth: 360
    minimumHeight: 460
    visible: true
    title: "Backdrop"
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color surfaceColor: theme.light
        ? Qt.rgba(0, 0, 0, 0.045)
        : Qt.rgba(1, 1, 1, 0.055)
    readonly property color activeSurfaceColor: theme.light
        ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.14)
        : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
    readonly property color subtleBorder: theme.light
        ? Qt.rgba(0, 0, 0, 0.10)
        : Qt.rgba(1, 1, 1, 0.10)
    readonly property color mutedText: theme.light
        ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.62)
        : Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.65)

    onWidthChanged: backend.setWindowSize(width, height)
    onHeightChanged: backend.setWindowSize(width, height)

    function formatCountdown(totalSeconds) {
        // Touch translator.language so digits reformat on live language switch.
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
        const idx = soundList.currentIndex
        if (idx < 0 || idx >= soundList.count)
            return ""
        return backend.sounds.data(backend.sounds.index(idx, 0), Qt.UserRole + 1)
    }

    function adjustSelectedVolume(delta) {
        const idx = soundList.currentIndex
        if (idx < 0 || idx >= soundList.count)
            return
        const id = backend.sounds.data(backend.sounds.index(idx, 0), Qt.UserRole + 1)
        const vol = backend.sounds.data(backend.sounds.index(idx, 0), Qt.UserRole + 6)
        backend.setSoundVolume(id, vol + delta)
    }

    Shortcut { sequence: "?"; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "Space"; onActivated: backend.togglePlayback() }
    Shortcut { sequence: "X"; onActivated: backend.stopAll() }
    Shortcut { sequence: "T"; onActivated: sleepPopup.opened ? sleepPopup.close() : sleepPopup.open() }
    Shortcut { sequence: "Down"; onActivated: soundList.incrementCurrentIndex() }
    Shortcut { sequence: "J"; onActivated: soundList.incrementCurrentIndex() }
    Shortcut { sequence: "Up"; onActivated: soundList.decrementCurrentIndex() }
    Shortcut { sequence: "K"; onActivated: soundList.decrementCurrentIndex() }
    Shortcut {
        sequences: ["Return", "Enter"]
        onActivated: {
            const id = win.selectedSoundId()
            if (id.length > 0)
                backend.toggleSound(id)
        }
    }
    Shortcut { sequence: "Left"; onActivated: win.adjustSelectedVolume(win.rightToLeft ? 0.05 : -0.05) }
    Shortcut { sequence: "H"; onActivated: win.adjustSelectedVolume(-0.05) }
    Shortcut { sequence: "Right"; onActivated: win.adjustSelectedVolume(win.rightToLeft ? -0.05 : 0.05) }
    Shortcut { sequence: "L"; onActivated: win.adjustSelectedVolume(0.05) }
    Shortcut { sequences: ["+", "="]; onActivated: backend.setMasterVolume(backend.masterVolume + 0.05) }
    Shortcut { sequence: "-"; onActivated: backend.setMasterVolume(backend.masterVolume - 0.05) }

    // Right-to-left languages mirror the window; the Translator sets the
    // application's layout direction.
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // Top bar: primary play/pause + mix summary + timer & stop-all controls.
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Button {
                    id: playButton
                    objectName: "playButton"
                    text: backend.playing ? qsTr("Pause") : qsTr("Play")
                    highlighted: true
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    Accessible.name: text
                    onClicked: backend.togglePlayback()
                    contentItem: Label {
                        text: playButton.text
                        font: playButton.font
                        color: theme.accentForeground
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Label {
                        objectName: "statusLabel"
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        text: backend.activeCount > 0
                            ? qsTr("%Ln sounds active", "", backend.activeCount)
                            : qsTr("No sounds active")
                    }

                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        color: win.mutedText
                        text: backend.playing ? qsTr("Playing") : qsTr("Paused")
                    }
                }

                Button {
                    id: timerButton
                    objectName: "timerButton"
                    flat: !backend.sleepTimerActive
                    highlighted: backend.sleepTimerActive
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    text: backend.sleepTimerActive
                        ? win.formatCountdown(backend.sleepRemainingSeconds)
                        : qsTr("Timer")
                    Accessible.name: qsTr("Sleep timer")
                    onClicked: sleepPopup.opened ? sleepPopup.close() : sleepPopup.open()
                    contentItem: Label {
                        text: timerButton.text
                        font: timerButton.font
                        color: backend.sleepTimerActive ? theme.accentForeground : theme.foreground
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                Button {
                    id: stopAllButton
                    objectName: "stopAllButton"
                    flat: true
                    enabled: backend.activeCount > 0 || backend.playing
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    text: qsTr("Clear")
                    Accessible.name: qsTr("Stop all sounds")
                    onClicked: backend.stopAll()
                }
            }

            // Master volume bar.
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: masterRow.implicitHeight + 16
                radius: theme.radius
                color: win.surfaceColor
                border.color: win.subtleBorder
                border.width: 1

                RowLayout {
                    id: masterRow
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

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
                        objectName: "masterPercent"
                        Layout.preferredWidth: 42
                        horizontalAlignment: Text.AlignRight
                        font.pixelSize: 12
                        color: win.mutedText
                        text: win.formatPercent(backend.masterVolume)
                    }
                }
            }

            // Inline audio error banner, shown only when an error occurs.
            Rectangle {
                visible: backend.statusError.length > 0
                Layout.fillWidth: true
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

            // Sound mixer list grouped into Nature and Noise.
            ListView {
                id: soundList
                objectName: "soundList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                model: backend.sounds
                currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                section.property: "groupLabel"
                section.criteria: ViewSection.FullString
                section.delegate: Item {
                    required property string section
                    width: ListView.view.width
                    height: 28

                    Label {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        text: section
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.8
                        color: win.mutedText
                    }
                }

                delegate: Item {
                    id: soundRow
                    required property int index
                    required property string soundId
                    required property string name
                    required property bool active
                    required property real volume
                    required property string error

                    readonly property bool selected: soundList.currentIndex === index

                    width: ListView.view.width
                    height: error.length > 0 ? 68 : 52

                    Rectangle {
                        anchors.fill: parent
                        radius: theme.radius
                        color: soundRow.active ? win.activeSurfaceColor : win.surfaceColor
                        border.width: soundRow.selected ? 1.5 : 1
                        border.color: soundRow.selected
                            ? theme.accent
                            : (soundRow.active ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.45) : win.subtleBorder)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            // Clickable toggle area: indicator + label.
                            Item {
                                objectName: "soundToggle_" + soundRow.soundId
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Accessible.role: Accessible.CheckBox
                                Accessible.name: soundRow.name
                                Accessible.checked: soundRow.active

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        soundList.currentIndex = soundRow.index
                                        backend.toggleSound(soundRow.soundId)
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 14
                                        Layout.preferredHeight: 14
                                        radius: 7
                                        color: soundRow.active ? theme.accent : "transparent"
                                        border.width: 2
                                        border.color: soundRow.active ? theme.accent : win.mutedText
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: soundRow.name
                                            font.pixelSize: 14
                                            font.weight: soundRow.active ? Font.Medium : Font.Normal
                                        }

                                        Label {
                                            visible: soundRow.error.length > 0
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: soundRow.error
                                            font.pixelSize: 11
                                            color: theme.colors.red
                                        }
                                    }
                                }
                            }

                            Slider {
                                objectName: "soundSlider_" + soundRow.soundId
                                Layout.preferredWidth: 132
                                from: 0.0
                                to: 1.0
                                stepSize: 0.01
                                value: soundRow.volume
                                opacity: soundRow.active ? 1.0 : 0.45
                                focusPolicy: Qt.NoFocus
                                Accessible.name: soundRow.name
                                onMoved: {
                                    soundList.currentIndex = soundRow.index
                                    backend.setSoundVolume(soundRow.soundId, value)
                                }
                            }
                        }
                    }
                }
            }

            // Quiet footer: autoplay toggle and keyboard shortcuts button.
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Switch {
                    id: autoplaySwitch
                    objectName: "autoplaySwitch"
                    text: qsTr("Autoplay on launch")
                    checked: backend.autoplay
                    focusPolicy: Qt.NoFocus
                    font.pixelSize: 12
                    onToggled: backend.setAutoplay(checked)
                }

                Item { Layout.fillWidth: true }

                Button {
                    objectName: "shortcutsButton"
                    flat: true
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    text: qsTr("Shortcuts (?)")
                    onClicked: help.opened ? help.close() : help.open()
                }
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
            radius: theme.radius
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
            radius: theme.radius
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
                    { keys: "Up / Down", action: qsTr("Select a sound") },
                    { keys: "Enter", action: qsTr("Toggle selected sound") },
                    { keys: "Left / Right", action: qsTr("Adjust selected volume") },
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
                        Layout.preferredWidth: 88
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
