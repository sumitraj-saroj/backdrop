import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: lane
    property int layerIndex: 0
    property bool narrowMode: false
    property bool rightToLeft: false
    property bool isSoloed: false
    property bool playing: false
    property bool reduceMotion: false
    property real scenePhase: 0.0

    property color backgroundColor: "#1a1b26"
    property color foregroundColor: "#c0caf5"
    property color accentColor: "#7aa2f7"
    property color accentForegroundColor: "#1a1b26"
    property color mutedColor: "#565f89"
    property color textMutedColor: "#8b93b8"
    property color panelBgColor: "#1a1b26"
    property color panelInsetColor: "#202230"
    property color borderColor: "#2c3147"
    property int cornerRadius: 8

    required property string soundId
    property string soundName: ""
    required property string iconKey
    required property string categoryLabel
    required property real volume
    property bool isMuted: false
    property bool isLoading: false
    property bool isCustom: false
    property string errorText: ""
    required property real pan
    required property real distance

    property bool shapeOpen: false
    property bool hovered: faderArea.containsMouse

    signal volumeAdjusted(real value)
    signal toggleMute()
    signal toggleSolo()
    signal removeLayer()
    signal removeCustom()
    signal panAdjusted(real value)
    signal distanceAdjusted(real value)
    signal resetTone()

    objectName: "layerLane_" + soundId
    height: shapeOpen ? 114 : 64
    radius: cornerRadius
    color: panelBgColor
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus ? accentColor : (isSoloed ? accentColor : borderColor)
    clip: true
    focus: false
    activeFocusOnTab: true

    Accessible.role: Accessible.Slider
    Accessible.name: soundName
    Accessible.description: isMuted
        ? qsTr("Muted")
        : qsTr("%1%").arg(Math.round(volume * 100))

    Behavior on height {
        NumberAnimation { duration: lane.reduceMotion ? 0 : 180; easing.type: Easing.OutCubic }
    }
    Behavior on border.color {
        ColorAnimation { duration: lane.reduceMotion ? 0 : 130 }
    }

    function stepVolume(delta) {
        const next = Math.max(0.0, Math.min(1.0, Math.round((lane.volume + delta) * 100) / 100.0))
        lane.volumeAdjusted(next)
    }

    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Left) {
            stepVolume(lane.rightToLeft ? 0.05 : -0.05)
            event.accepted = true
        } else if (event.key === Qt.Key_Right) {
            stepVolume(lane.rightToLeft ? -0.05 : 0.05)
            event.accepted = true
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_L) {
            stepVolume(0.05)
            event.accepted = true
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_H) {
            stepVolume(-0.05)
            event.accepted = true
        } else if (event.key === Qt.Key_Home) {
            lane.volumeAdjusted(0.0)
            event.accepted = true
        } else if (event.key === Qt.Key_End) {
            lane.volumeAdjusted(1.0)
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            lane.toggleMute()
            event.accepted = true
        } else if (event.key === Qt.Key_S) {
            lane.toggleSolo()
            event.accepted = true
        } else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
            lane.removeLayer()
            event.accepted = true
        }
    }

    // Direct horizontal volume fill (fills from right in RTL).
    Rectangle {
        id: fillTrack
        objectName: "laneFill_" + lane.soundId
        anchors.top: parent.top
        height: 64
        readonly property real clampedVol: Math.max(0.0, Math.min(1.0, lane.volume))
        width: Math.max(0, Math.round(parent.width * clampedVol))
        x: lane.rightToLeft ? (parent.width - width) : 0
        color: Qt.rgba(
            lane.accentColor.r,
            lane.accentColor.g,
            lane.accentColor.b,
            lane.isMuted ? 0.06 : (lane.hovered || faderArea.pressed ? 0.22 : 0.16)
        )

        Behavior on color {
            ColorAnimation { duration: lane.reduceMotion ? 0 : 120 }
        }

        // Crisp 2px vertical level edge marker.
        Rectangle {
            visible: fillTrack.width > 2
            x: lane.rightToLeft ? 0 : (parent.width - width)
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 2
            color: lane.isMuted ? lane.mutedColor : lane.accentColor
            opacity: lane.isMuted ? 0.45 : 0.9
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Primary 64px interactive lane header + volume drag surface.
        Item {
            id: primaryStrip
            Layout.fillWidth: true
            Layout.preferredHeight: 64

            // Full-strip drag & wheel volume interaction (leaves right-side action buttons unobstructed).
            MouseArea {
                id: faderArea
                objectName: "laneFader_" + lane.soundId
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.rightMargin: actionButtons.width + 14
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.SizeHorCursor

                function updateFromX(mx) {
                    const w = Math.max(1, lane.width)
                    const xInLane = faderArea.mapToItem(lane, mx, 0).x
                    const ratio = lane.rightToLeft ? (1.0 - xInLane / w) : (xInLane / w)
                    const snapped = Math.round(Math.max(0.0, Math.min(1.0, ratio)) * 100) / 100.0
                    lane.volumeAdjusted(snapped)
                }

                onPressed: function(mouse) {
                    lane.forceActiveFocus()
                    if (mouse.button === Qt.RightButton) {
                        lane.toggleSolo()
                        return
                    }
                    updateFromX(mouse.x)
                }
                onPositionChanged: function(mouse) {
                    if (pressed && (mouse.buttons & Qt.LeftButton))
                        updateFromX(mouse.x)
                }
            }

            WheelHandler {
                target: primaryStrip
                acceptedDevices: PointerDevice.AllDevices
                onWheel: function(event) {
                    const dy = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y
                    if (dy === 0) {
                        event.accepted = false
                        return
                    }
                    const step = event.pixelDelta.y !== 0
                        ? Math.max(-0.06, Math.min(0.06, event.pixelDelta.y * 0.0015))
                        : ((event.angleDelta.y / 120.0) * 0.04)
                    lane.stepVolume(step)
                    event.accepted = true
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 8

                // Keyboard index hint (1-9)
                Label {
                    visible: lane.layerIndex >= 0 && lane.layerIndex < 9
                    Layout.preferredWidth: 14
                    text: String(lane.layerIndex + 1)
                    font.pixelSize: 12
                    font.features: ({ "tnum": 1 })
                    color: lane.isMuted ? lane.mutedColor : lane.textMutedColor
                }

                DuotoneGlyph {
                    kind: lane.iconKey
                    glyphSize: 22
                    strokeColor: lane.isMuted ? lane.textMutedColor : lane.foregroundColor
                    accentColor: lane.accentColor
                    fillAlpha: lane.isMuted ? 0.12 : 0.30
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Label {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: lane.soundName
                            font.pixelSize: 15
                            font.weight: Font.Medium
                            color: lane.isMuted ? lane.textMutedColor : lane.foregroundColor
                        }

                        BusyIndicator {
                            visible: lane.isLoading
                            running: lane.isLoading
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            padding: 0
                        }
                    }

                    Label {
                        visible: !lane.narrowMode || lane.isMuted || lane.errorText.length > 0
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        color: lane.errorText.length > 0
                            ? "#f7768e"
                            : (lane.isMuted ? lane.accentColor : lane.textMutedColor)
                        text: lane.errorText.length > 0
                            ? lane.errorText
                            : (lane.isMuted ? qsTr("Muted") : lane.categoryLabel)
                    }
                }

                // Tiny live sound motif synced to shared scene phase (GPU transforms only).
                Item {
                    id: miniVis
                    visible: !lane.narrowMode && !lane.isMuted
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 18
                    clip: true

                    readonly property real activeVol: lane.volume
                    readonly property real p: lane.scenePhase
                    readonly property bool animateMark: lane.playing && !lane.reduceMotion && !lane.isMuted

                    // Rain / Thunderstorm streaks
                    Repeater {
                        model: (lane.iconKey === "rain" || lane.iconKey === "rain_window" || lane.iconKey === "thunderstorm") ? 3 : 0
                        delegate: Rectangle {
                            required property int index
                            readonly property real t: miniVis.animateMark ? ((miniVis.p * 0.65 + index * 0.33) % 1.0) : (0.3 + index * 0.22)
                            x: 6 + index * 9 - t * 3
                            y: t * 18 - 3
                            width: 1.4
                            height: 6
                            rotation: 10
                            color: lane.accentColor
                            opacity: 0.45 + 0.45 * miniVis.activeVol
                        }
                    }

                    // Flame / Crickets / Noise / Forest rising dots
                    Repeater {
                        model: (lane.iconKey !== "rain" && lane.iconKey !== "rain_window" && lane.iconKey !== "thunderstorm"
                                && lane.iconKey !== "ocean" && lane.iconKey !== "shore_waves" && lane.iconKey !== "river" && lane.iconKey !== "wind") ? 4 : 0
                        delegate: Rectangle {
                            required property int index
                            readonly property real wave: miniVis.animateMark ? Math.sin(miniVis.p * 1.9 + index * 1.4) : Math.sin(index * 1.4)
                            x: 4 + index * 7
                            y: 7 + wave * (3.5 * (0.4 + 0.6 * miniVis.activeVol))
                            width: 3.5
                            height: 3.5
                            radius: 1.75
                            color: lane.accentColor
                            opacity: 0.45 + 0.45 * miniVis.activeVol
                        }
                    }

                    // Ocean / Shore / River / Wind horizontal bars
                    Repeater {
                        model: (lane.iconKey === "ocean" || lane.iconKey === "shore_waves" || lane.iconKey === "river" || lane.iconKey === "wind") ? 3 : 0
                        delegate: Rectangle {
                            required property int index
                            readonly property real shift: miniVis.animateMark ? Math.sin(miniVis.p * 1.5 + index * 1.1) * 4 : 0
                            x: 5 + shift
                            y: 4 + index * 4.5
                            width: 18 - index * 3
                            height: 1.5
                            radius: 0.75
                            color: lane.accentColor
                            opacity: 0.45 + 0.40 * miniVis.activeVol
                        }
                    }
                }

                // Tabular percentage readout
                Label {
                    objectName: "lanePercent_" + lane.soundId
                    Layout.preferredWidth: 44
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(lane.volume * 100) + "%"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    color: lane.isMuted ? lane.textMutedColor : lane.foregroundColor
                }

                // Lane controls: Mute, Solo, Shape, Remove
                RowLayout {
                    id: actionButtons
                    spacing: 5

                    Rectangle {
                        objectName: "laneMute_" + lane.soundId
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: lane.cornerRadius > 0 ? Math.min(lane.cornerRadius, 5) : 0
                        color: lane.isMuted ? Qt.rgba(lane.accentColor.r, lane.accentColor.g, lane.accentColor.b, 0.22)
                            : (muteMouse.containsMouse ? lane.panelInsetColor : "transparent")
                        border.width: 1
                        border.color: lane.isMuted ? lane.accentColor : lane.borderColor

                        Accessible.role: Accessible.Button
                        Accessible.name: lane.isMuted ? qsTr("Unmute layer") : qsTr("Mute layer")

                        DuotoneGlyph {
                            anchors.centerIn: parent
                            kind: lane.isMuted ? "muted" : "volume"
                            glyphSize: 16
                            strokeColor: lane.isMuted ? lane.accentColor : lane.textMutedColor
                            accentColor: lane.accentColor
                            fillAlpha: lane.isMuted ? 0.35 : 0.14
                        }

                        MouseArea {
                            id: muteMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: lane.toggleMute()
                        }
                    }

                    Rectangle {
                        objectName: "laneSolo_" + lane.soundId
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: lane.cornerRadius > 0 ? Math.min(lane.cornerRadius, 5) : 0
                        color: lane.isSoloed ? lane.accentColor
                            : (soloMouse.containsMouse ? lane.panelInsetColor : "transparent")
                        border.width: 1
                        border.color: lane.isSoloed ? lane.accentColor : lane.borderColor

                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Solo")

                        Label {
                            anchors.centerIn: parent
                            text: "S"
                            font.pixelSize: 12
                            font.bold: true
                            color: lane.isSoloed ? lane.accentForegroundColor : lane.textMutedColor
                        }

                        MouseArea {
                            id: soloMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: lane.toggleSolo()
                        }
                    }

                    Rectangle {
                        id: shapeBtn
                        objectName: "tuneButton_" + lane.soundId
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: lane.cornerRadius > 0 ? Math.min(lane.cornerRadius, 5) : 0
                        readonly property bool shaped: lane.shapeOpen || Math.abs(lane.pan) > 0.05 || lane.distance > 0.05
                        color: lane.shapeOpen ? Qt.rgba(lane.accentColor.r, lane.accentColor.g, lane.accentColor.b, 0.22)
                            : (shapeMouse.containsMouse ? lane.panelInsetColor : "transparent")
                        border.width: 1
                        border.color: shaped ? lane.accentColor : lane.borderColor

                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Shape")

                        Label {
                            anchors.centerIn: parent
                            text: "⋯"
                            font.pixelSize: 14
                            color: shapeBtn.shaped ? lane.accentColor : lane.textMutedColor
                        }

                        MouseArea {
                            id: shapeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: lane.shapeOpen = !lane.shapeOpen
                        }
                    }

                    Rectangle {
                        objectName: "laneRemove_" + lane.soundId
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: lane.cornerRadius > 0 ? Math.min(lane.cornerRadius, 5) : 0
                        color: removeMouse.containsMouse ? lane.panelInsetColor : "transparent"
                        border.width: 1
                        border.color: lane.borderColor

                        Accessible.role: Accessible.Button
                        Accessible.name: lane.isCustom ? qsTr("Remove sound") : qsTr("Remove layer")

                        Label {
                            anchors.centerIn: parent
                            text: "×"
                            font.pixelSize: 16
                            color: removeMouse.containsMouse ? lane.foregroundColor : lane.textMutedColor
                        }

                        MouseArea {
                            id: removeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: lane.removeLayer()
                        }
                    }
                }
            }
        }

        // Hidden-by-default expandable "Shape" shelf (Pan & Distance).
        Rectangle {
            objectName: "toneDrawer_" + lane.soundId
            visible: lane.shapeOpen
            Layout.fillWidth: true
            Layout.preferredHeight: 50
            color: lane.panelInsetColor

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: lane.borderColor
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Label {
                        text: qsTr("Pan")
                        font.pixelSize: 13
                        color: lane.textMutedColor
                    }

                    Slider {
                        id: panSlider
                        objectName: "panSlider_" + lane.soundId
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        from: -1.0
                        to: 1.0
                        stepSize: 0.05
                        value: lane.pan
                        focusPolicy: Qt.NoFocus
                        Accessible.name: qsTr("Pan")
                        onMoved: lane.panAdjusted(value)
                    }

                    Label {
                        Layout.preferredWidth: 38
                        horizontalAlignment: Text.AlignRight
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        color: Math.abs(lane.pan) > 0.05 ? lane.accentColor : lane.textMutedColor
                        text: Math.abs(lane.pan) < 0.05
                            ? qsTr("C")
                            : (lane.pan < 0 ? qsTr("L%1").arg(Math.round(-lane.pan * 100)) : qsTr("R%1").arg(Math.round(lane.pan * 100)))
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Label {
                        text: qsTr("Distance")
                        font.pixelSize: 13
                        color: lane.textMutedColor
                    }

                    Slider {
                        id: distSlider
                        objectName: "distSlider_" + lane.soundId
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        from: 0.0
                        to: 1.0
                        stepSize: 0.05
                        value: lane.distance
                        focusPolicy: Qt.NoFocus
                        Accessible.name: qsTr("Distance")
                        onMoved: lane.distanceAdjusted(value)
                    }

                    Label {
                        Layout.preferredWidth: 36
                        horizontalAlignment: Text.AlignRight
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        color: lane.distance > 0.05 ? lane.accentColor : lane.textMutedColor
                        text: Math.round(lane.distance * 100) + "%"
                    }
                }

                ToolButton {
                    visible: Math.abs(lane.pan) > 0.01 || lane.distance > 0.01
                    padding: 3
                    focusPolicy: Qt.NoFocus
                    text: qsTr("Reset")
                    font.pixelSize: 12
                    onClicked: lane.resetTone()
                }
            }
        }
    }
}
