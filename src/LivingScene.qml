import QtQuick

// Generative living soundscape rendered behind Backdrop panels using pure GPU-batched
// transforms and static periodic strips (zero per-frame Canvas repaints).
// Pauses cleanly at 0% CPU whenever paused, hidden, minimized, or Reduce motion is enabled.
Item {
    id: root
    property var layers: [] // [{ soundId (or id), volume (or vol), muted }]
    property color backgroundColor: "#1a1b26"
    property color foregroundColor: "#c0caf5"
    property color accentColor: "#7aa2f7"
    property color mutedColor: "#565f89"
    property bool playing: false
    property bool windowVisible: true
    property bool reduceMotion: false
    property real strength: 1.0
    property real phase: 0.0

    readonly property bool hasActiveLayers: activeSoundVolume("__any__") > 0.0
    readonly property bool shouldAnimate: playing && windowVisible && !reduceMotion && hasActiveLayers

    clip: true

    function activeSoundVolume(targetId) {
        if (!layers || layers.length === 0)
            return 0.0
        let total = 0.0
        for (let i = 0; i < layers.length; ++i) {
            const item = layers[i]
            if (!item || item.muted)
                continue
            const sid = item.soundId !== undefined ? item.soundId : item.id
            const vol = Math.max(0.0, Math.min(1.0, item.volume !== undefined ? item.volume : (item.vol !== undefined ? item.vol : 0.6)))
            if (targetId === "__any__") {
                total = Math.max(total, vol)
            } else if (sid === targetId) {
                total = Math.max(total, vol)
            }
        }
        return total
    }

    function maxVolOf(ids) {
        let best = 0.0
        for (let i = 0; i < ids.length; ++i)
            best = Math.max(best, activeSoundVolume(ids[i]))
        return best
    }

    readonly property real vRain: maxVolOf(["rain", "rain_window"])
    readonly property real vThunder: activeSoundVolume("thunderstorm")
    readonly property real vWind: activeSoundVolume("wind")
    readonly property real vOcean: maxVolOf(["ocean", "shore_waves"])
    readonly property real vRiver: activeSoundVolume("river")
    readonly property real vCampfire: activeSoundVolume("campfire")
    readonly property real vForest: activeSoundVolume("forest")
    readonly property real vCrickets: activeSoundVolume("crickets")
    readonly property real vCafe: activeSoundVolume("cafe")
    readonly property real vTrain: activeSoundVolume("train")
    readonly property real vKeyboard: activeSoundVolume("keyboard")
    readonly property real vNoise: maxVolOf(["white_noise", "pink_noise", "brown_noise", "custom"])

    Timer {
        id: frameTimer
        interval: 38 // ~26 fps (<= 30 fps)
        repeat: true
        running: root.shouldAnimate
        onTriggered: root.phase = (root.phase + 0.035) % 10000
    }

    // Base theme gradient + calm Reduce Motion static tint
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.backgroundColor }
            GradientStop {
                position: 1.0
                color: root.hasActiveLayers
                    ? Qt.tint(root.backgroundColor, Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.06 * root.strength))
                    : root.backgroundColor
            }
        }
    }

    // Active scene layers: torn down completely when paused, minimized, hidden, or Reduce motion is active.
    Item {
        id: liveStage
        anchors.fill: parent
        visible: root.shouldAnimate

        // 1. Thunderstorm occasional soft ambient corner flash
        Rectangle {
            anchors.fill: parent
            visible: root.shouldAnimate && root.vThunder > 0.01
            color: root.accentColor
            opacity: 0.11 * root.vThunder * root.strength * Math.pow(Math.max(0.0, Math.sin(root.phase * 0.42)), 18)
        }

        // 2. Rain / Thunderstorm / Rain on Window falling streaks
        Repeater {
            model: (root.shouldAnimate && (root.vRain > 0.01 || root.vThunder > 0.01)) ? 18 : 0
            delegate: Rectangle {
                required property int index
                readonly property real vol: Math.max(root.vRain, root.vThunder)
                readonly property real t: (root.phase * (0.45 + 0.25 * vol) + index * 0.137) % 1.0
                x: ((index * 89 + 29) % Math.max(1, root.width)) - t * 22
                y: t * (root.height + 44) - 22
                width: 1.5
                height: 18 + (index % 3) * 7
                radius: 0.75
                rotation: 8
                color: root.accentColor
                opacity: (0.14 + 0.16 * vol) * root.strength * Math.sin(t * Math.PI)
            }
        }

        // 3. Wind horizontal drifting haze ribbons
        Repeater {
            model: (root.shouldAnimate && root.vWind > 0.01) ? 4 : 0
            delegate: Rectangle {
                required property int index
                readonly property real t: (root.phase * (0.12 + 0.06 * index) + index * 0.27) % 1.0
                x: -width + t * (root.width + width * 1.4)
                y: root.height * (0.18 + index * 0.17) + Math.sin(root.phase * 0.7 + index * 1.4) * 14
                width: Math.max(140, root.width * 0.34)
                height: 2.5
                radius: 1.25
                color: root.foregroundColor
                opacity: (0.06 + 0.09 * root.vWind) * root.strength * Math.sin(t * Math.PI)
            }
        }

        // 4. Ocean / Shore Waves: static periodic wave strip painted ONCE, translated on GPU
        Item {
            visible: root.shouldAnimate && root.vOcean > 0.01
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Math.min(260, root.height * 0.45)
            clip: true

            Canvas {
                id: oceanStrip
                readonly property int period: 260
                width: Math.ceil(Math.max(1, root.width) / period + 2) * period
                height: parent.height
                x: -((root.phase * 28) % period)
                y: Math.sin(root.phase * 0.7) * 5

                onWidthChanged: if (visible) requestPaint()
                onHeightChanged: if (visible) requestPaint()
                onVisibleChanged: if (visible) requestPaint()
                Connections {
                    target: root
                    function onAccentColorChanged() { if (oceanStrip.visible) oceanStrip.requestPaint() }
                }

                opacity: (0.45 + 0.55 * root.vOcean) * root.strength
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.lineWidth = 1.8
                    for (let l = 0; l < 3; ++l) {
                        ctx.strokeStyle = Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22 - l * 0.04)
                        ctx.beginPath()
                        const by = height * (0.36 + l * 0.21)
                        for (let px = 0; px <= width; px += 12) {
                            const py = by + Math.sin((px / period) * Math.PI * 2 + l * 1.3) * (10 - l * 2)
                            if (px === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py)
                        }
                        ctx.stroke()
                    }
                }
            }
        }

        // 5. Flowing River: static diagonal ribbon strip translated smoothly on GPU
        Item {
            visible: root.shouldAnimate && root.vRiver > 0.01
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: Math.min(200, root.height * 0.36)
            clip: true

            Canvas {
                id: riverStrip
                readonly property int period: 240
                width: Math.ceil(Math.max(1, root.width) / period + 2) * period
                height: parent.height
                x: -((root.phase * 36) % period)
                opacity: (0.45 + 0.55 * root.vRiver) * root.strength

                onWidthChanged: if (visible) requestPaint()
                onHeightChanged: if (visible) requestPaint()
                onVisibleChanged: if (visible) requestPaint()
                Connections {
                    target: root
                    function onAccentColorChanged() { if (riverStrip.visible) riverStrip.requestPaint() }
                }

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.lineWidth = 1.6
                    for (let l = 0; l < 2; ++l) {
                        ctx.strokeStyle = Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.20 - l * 0.05)
                        ctx.beginPath()
                        const by = height * (0.38 + l * 0.24)
                        for (let px = 0; px <= width; px += 12) {
                            const py = by + Math.cos((px / period) * Math.PI * 2 + l) * 8
                            if (px === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py)
                        }
                        ctx.stroke()
                    }
                }
            }
        }

        // 6. Forest: slow dappled light ellipses
        Repeater {
            model: (root.shouldAnimate && root.vForest > 0.01) ? 8 : 0
            delegate: Rectangle {
                required property int index
                x: ((index * 137 + 30) % Math.max(1, root.width)) + Math.sin(root.phase * 0.35 + index) * 18
                y: ((index * 83 + 24) % Math.max(1, root.height)) + Math.cos(root.phase * 0.25 + index) * 10
                width: 48 + (index % 3) * 18
                height: width * 0.62
                radius: height * 0.5
                rotation: 18
                color: root.accentColor
                opacity: (0.04 + 0.06 * root.vForest) * root.strength * (0.65 + 0.35 * Math.sin(root.phase * 0.6 + index * 1.3))
            }
        }

        // 7. Campfire: bottom edge warm glow + rising flicker embers
        Rectangle {
            visible: root.shouldAnimate && root.vCampfire > 0.01
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Math.min(220, root.height * 0.38)
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop {
                    position: 1.0
                    color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b,
                                   (0.11 + 0.08 * root.vCampfire + 0.03 * Math.sin(root.phase * 2.4)) * root.strength)
                }
            }
        }
        Repeater {
            model: (root.shouldAnimate && root.vCampfire > 0.01) ? 12 : 0
            delegate: Rectangle {
                required property int index
                readonly property real t: (root.phase * (0.28 + 0.14 * root.vCampfire) + index * 0.17) % 1.0
                x: root.width * (0.18 + ((index * 43) % 64) / 100.0) + Math.sin(root.phase * 1.8 + index) * 14
                y: root.height - t * root.height * 0.55
                width: 4
                height: 4
                radius: 2
                color: root.accentColor
                opacity: (0.16 + 0.22 * root.vCampfire) * root.strength * (1.0 - t)
            }
        }

        // 8. Crickets: tiny pulsing fireflies
        Repeater {
            model: (root.shouldAnimate && root.vCrickets > 0.01) ? 10 : 0
            delegate: Rectangle {
                required property int index
                x: (index * 113 + 41) % Math.max(1, root.width)
                y: root.height * (0.48 + (index % 5) * 0.09)
                width: 4.5
                height: 4.5
                radius: 2.25
                color: root.accentColor
                opacity: (0.12 + 0.22 * root.vCrickets) * root.strength * Math.pow(0.5 + 0.5 * Math.sin(root.phase * 0.9 + index * 1.9), 2)
            }
        }

        // 9. Cafe: soft warm unfocused bokeh
        Repeater {
            model: (root.shouldAnimate && root.vCafe > 0.01) ? 9 : 0
            delegate: Rectangle {
                required property int index
                x: ((index * 149 + 34) % Math.max(1, root.width)) + Math.sin(root.phase * 0.2 + index) * 10
                y: ((index * 97 + 28) % Math.max(1, root.height))
                width: 34 + (index % 4) * 20
                height: width
                radius: width * 0.5
                color: root.accentColor
                opacity: (0.04 + 0.06 * root.vCafe) * root.strength
            }
        }

        // 10. Train: slow horizontal parallax track/window streaks
        Repeater {
            model: (root.shouldAnimate && root.vTrain > 0.01) ? 6 : 0
            delegate: Rectangle {
                required property int index
                readonly property real t: (root.phase * (0.28 + 0.10 * (index % 3)) + index * 0.21) % 1.0
                x: root.width - t * (root.width + width)
                y: root.height * (0.24 + index * 0.12)
                width: 56 + (index % 3) * 32
                height: 1.5
                color: root.foregroundColor
                opacity: (0.06 + 0.09 * root.vTrain) * root.strength * Math.sin(t * Math.PI)
            }
        }

        // 11. Keyboard: faint tiny periodic blinking micro-dots
        Repeater {
            model: (root.shouldAnimate && root.vKeyboard > 0.01) ? 10 : 0
            delegate: Rectangle {
                required property int index
                x: root.width * (0.14 + (index % 5) * 0.18)
                y: root.height * (0.30 + Math.floor(index / 5) * 0.35)
                width: 3
                height: 3
                radius: 1.5
                color: root.accentColor
                opacity: (0.10 + 0.18 * root.vKeyboard) * root.strength * (Math.sin(root.phase * 3.0 + index * 2.1) > 0.75 ? 1.0 : 0.0)
            }
        }

        // 12. Noise (White / Pink / Brown / Custom): subtle static grain strip painted once
        Canvas {
            id: noiseGrain
            visible: root.shouldAnimate && root.vNoise > 0.01
            anchors.fill: parent
            opacity: (0.35 + 0.45 * root.vNoise) * root.strength

            onWidthChanged: if (visible) requestPaint()
            onHeightChanged: if (visible) requestPaint()
            onVisibleChanged: if (visible) requestPaint()
            Connections {
                target: root
                function onForegroundColorChanged() { if (noiseGrain.visible) noiseGrain.requestPaint() }
            }

            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.fillStyle = Qt.rgba(root.foregroundColor.r, root.foregroundColor.g, root.foregroundColor.b, 0.09)
                for (let i = 0; i < 110; ++i) {
                    const gx = (i * 193 + 23) % Math.max(1, Math.floor(width))
                    const gy = (i * 137 + 17) % Math.max(1, Math.floor(height))
                    ctx.fillRect(gx, gy, 1.5, 1.5)
                }
            }
        }
    }
}
