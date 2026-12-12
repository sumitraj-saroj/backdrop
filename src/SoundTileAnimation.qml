import QtQuick

Item {
    id: root
    property string soundKey: ""
    property real volume: 0.5
    property color accentColor: "#FFD60A"
    property real phase: 0.0
    property bool active: false

    visible: active

    onPhaseChanged: {
        if (visible)
            canvas.requestPaint()
    }
    onAccentColorChanged: {
        if (visible)
            canvas.requestPaint()
    }
    onVolumeChanged: {
        if (visible)
            canvas.requestPaint()
    }
    onVisibleChanged: {
        if (visible)
            canvas.requestPaint()
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        renderTarget: Canvas.FramebufferObject

        onPaint: {
            const ctx = getContext("2d")
            const w = width
            const h = height
            ctx.clearRect(0, 0, w, h)
            if (!root.visible || w <= 0 || h <= 0)
                return

            const cx = w * 0.5
            const cy = h * 0.5
            const r = Math.min(w, h) * 0.5 - 2
            const vol = Math.max(0.0, Math.min(1.0, root.volume))
            const intensity = 0.35 + 0.65 * vol
            const p = root.phase

            function rgba(alpha) {
                const a = Math.max(0.0, Math.min(1.0, alpha * intensity))
                return "rgba(" + Math.round(root.accentColor.r * 255) + ","
                    + Math.round(root.accentColor.g * 255) + ","
                    + Math.round(root.accentColor.b * 255) + "," + a.toFixed(3) + ")"
            }

            ctx.save()
            ctx.beginPath()
            ctx.arc(cx, cy, r, 0, Math.PI * 2)
            ctx.clip()

            const key = root.soundKey
            if (key === "rain" || key === "thunderstorm" || key === "rain_window") {
                if (key === "thunderstorm") {
                    const flash = Math.pow(Math.max(0, Math.sin(p * 1.15)), 16)
                    if (flash > 0.02) {
                        ctx.fillStyle = rgba(0.28 * flash)
                        ctx.fillRect(0, 0, w, h)
                    }
                }
                ctx.lineWidth = 1.6
                ctx.lineCap = "round"
                const count = 8
                for (let i = 0; i < count; ++i) {
                    const t = (p * (0.75 + 0.45 * vol) + i * 0.37) % 1.0
                    const x0 = 14 + ((i * 19) % (w - 24)) - t * 6
                    const y0 = -10 + t * (h + 20)
                    ctx.strokeStyle = rgba(0.42 * Math.sin(t * Math.PI))
                    ctx.beginPath()
                    ctx.moveTo(x0, y0)
                    ctx.lineTo(x0 - 2.5, y0 + 9)
                    ctx.stroke()
                }
            } else if (key === "campfire") {
                for (let i = 0; i < 6; ++i) {
                    const t = (p * (0.45 + 0.35 * vol) + i * 0.19) % 1.0
                    const sway = Math.sin(p * 2.2 + i * 1.7) * 6 * (1.0 - t * 0.4)
                    const x = cx + (i - 2.5) * 7 + sway
                    const y = h - 14 - t * (h - 24)
                    const rad = 1.6 + (1.0 - t) * 1.8
                    ctx.fillStyle = rgba(0.55 * (1.0 - t))
                    ctx.beginPath()
                    ctx.arc(x, y, rad, 0, Math.PI * 2)
                    ctx.fill()
                }
            } else if (key === "ocean" || key === "river" || key === "shore_waves") {
                ctx.lineWidth = 1.8
                ctx.lineCap = "round"
                for (let layer = 0; layer < 3; ++layer) {
                    const baseY = cy + 12 + layer * 9
                    const amp = (2.5 + 3.0 * vol) * (1.0 - layer * 0.2)
                    const speed = p * (1.8 + layer * 0.5)
                    ctx.strokeStyle = rgba(0.36 - layer * 0.08)
                    ctx.beginPath()
                    for (let x = 6; x <= w - 6; x += 4) {
                        const y = baseY + Math.sin(x * 0.09 + speed + layer) * amp
                        if (x === 6)
                            ctx.moveTo(x, y)
                        else
                            ctx.lineTo(x, y)
                    }
                    ctx.stroke()
                }
            } else if (key === "crickets") {
                ctx.lineWidth = 1.5
                for (let i = 0; i < 2; ++i) {
                    const t = (p * 0.42 + i * 0.5) % 1.0
                    const ringR = 14 + t * (r - 14)
                    ctx.strokeStyle = rgba(0.48 * (1.0 - t))
                    ctx.beginPath()
                    ctx.arc(cx, cy, ringR, 0, Math.PI * 2)
                    ctx.stroke()
                }
            } else if (key === "wind") {
                ctx.lineWidth = 1.6
                ctx.lineCap = "round"
                for (let i = 0; i < 3; ++i) {
                    const t = (p * (0.45 + 0.35 * vol) + i * 0.33) % 1.0
                    const baseY = 26 + i * 20
                    const xStart = -24 + t * (w + 30)
                    ctx.strokeStyle = rgba(0.42 * Math.sin(t * Math.PI))
                    ctx.beginPath()
                    for (let dx = 0; dx <= 28; dx += 4) {
                        const y = baseY + Math.sin((xStart + dx) * 0.12 + p) * 3.5
                        if (dx === 0)
                            ctx.moveTo(xStart + dx, y)
                        else
                            ctx.lineTo(xStart + dx, y)
                    }
                    ctx.stroke()
                }
            } else if (key === "forest") {
                for (let i = 0; i < 5; ++i) {
                    const t = (p * 0.25 + i * 0.21) % 1.0
                    const x = 14 + ((i * 23 + Math.sin(p * 1.4 + i) * 14 + w) % (w - 28))
                    const y = 12 + t * (h - 24)
                    ctx.fillStyle = rgba(0.45 * Math.sin(t * Math.PI))
                    ctx.beginPath()
                    ctx.ellipse(x, y, 2.6, 1.5, p + i, 0, Math.PI * 2)
                    ctx.fill()
                }
            } else if (key === "cafe") {
                ctx.lineWidth = 1.5
                ctx.lineCap = "round"
                for (let i = 0; i < 3; ++i) {
                    const t = (p * 0.32 + i * 0.33) % 1.0
                    const xBase = cx - 12 + i * 12
                    const yStart = cy + 20 - t * 34
                    ctx.strokeStyle = rgba(0.40 * Math.sin(t * Math.PI))
                    ctx.beginPath()
                    for (let dy = 0; dy <= 16; dy += 4) {
                        const x = xBase + Math.sin(p * 2.0 + dy * 0.25 + i) * 3.5
                        if (dy === 0)
                            ctx.moveTo(x, yStart - dy)
                        else
                            ctx.lineTo(x, yStart - dy)
                    }
                    ctx.stroke()
                }
            } else if (key === "train") {
                ctx.lineWidth = 1.6
                ctx.lineCap = "round"
                for (let i = 0; i < 4; ++i) {
                    const t = (p * (0.9 + 0.4 * vol) + i * 0.25) % 1.0
                    const x0 = w - t * (w + 24)
                    const y0 = 26 + (i % 2) * 38
                    ctx.strokeStyle = rgba(0.38 * Math.sin(t * Math.PI))
                    ctx.beginPath()
                    ctx.moveTo(x0, y0)
                    ctx.lineTo(x0 + 18, y0)
                    ctx.stroke()
                }
            } else if (key === "keyboard") {
                for (let i = 0; i < 4; ++i) {
                    const t = (p * (0.8 + 0.4 * vol) + i * 0.29) % 1.0
                    const kx = 22 + ((i * 19) % (w - 44))
                    const ky = 28 + ((i * 17) % (h - 56))
                    ctx.strokeStyle = rgba(0.42 * (1.0 - t))
                    ctx.lineWidth = 1.4
                    ctx.beginPath()
                    ctx.arc(kx, ky, 4 + t * 10, 0, Math.PI * 2)
                    ctx.stroke()
                }
            } else {
                // Calm breathing wave ring for white/pink/brown noise & custom sounds.
                const pulse = 0.5 + 0.5 * Math.sin(p * 1.8)
                ctx.strokeStyle = rgba(0.28 + 0.20 * pulse)
                ctx.lineWidth = 1.6
                ctx.beginPath()
                ctx.arc(cx, cy, r - 6 - pulse * (4.0 * vol), 0, Math.PI * 2)
                ctx.stroke()
            }

            ctx.restore()
        }
    }
}
