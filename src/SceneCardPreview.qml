import QtQuick

// Lightweight static miniature generative preview painted once per preset card.
Canvas {
    id: preview
    property var layers: []
    property color accentColor: "#7aa2f7"
    property color foregroundColor: "#c0caf5"

    onLayersChanged: requestPaint()
    onAccentColorChanged: requestPaint()
    onForegroundColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        const w = width
        const h = height
        ctx.clearRect(0, 0, w, h)
        if (!layers || layers.length === 0 || w <= 0 || h <= 0)
            return

        function acRgba(a) {
            return "rgba(" + Math.round(accentColor.r * 255) + ","
                + Math.round(accentColor.g * 255) + ","
                + Math.round(accentColor.b * 255) + "," + a.toFixed(3) + ")"
        }
        function fgRgba(a) {
            return "rgba(" + Math.round(foregroundColor.r * 255) + ","
                + Math.round(foregroundColor.g * 255) + ","
                + Math.round(foregroundColor.b * 255) + "," + a.toFixed(3) + ")"
        }

        for (let idx = 0; idx < layers.length; ++idx) {
            const L = layers[idx]
            const id = L.id || L.soundId || ""
            const vol = L.volume !== undefined ? L.volume : 0.6

            if (id === "rain" || id === "rain_window" || id === "thunderstorm") {
                if (id === "thunderstorm") {
                    const g = ctx.createRadialGradient(w * 0.78, h * 0.15, 2, w * 0.78, h * 0.15, w * 0.55)
                    g.addColorStop(0, acRgba(0.28 * vol))
                    g.addColorStop(1, acRgba(0.0))
                    ctx.fillStyle = g
                    ctx.fillRect(0, 0, w, h)
                }
                ctx.lineWidth = 1.0
                ctx.lineCap = "round"
                for (let i = 0; i < 10; ++i) {
                    const x0 = 10 + ((i * 23) % Math.max(10, w - 14))
                    const y0 = 6 + ((i * 17) % Math.max(8, h - 18))
                    ctx.strokeStyle = acRgba(0.24 + 0.14 * vol)
                    ctx.beginPath()
                    ctx.moveTo(x0, y0)
                    ctx.lineTo(x0 - 2.2, y0 + 10)
                    ctx.stroke()
                }
            } else if (id === "wind") {
                ctx.lineWidth = 1.2
                for (let i = 0; i < 3; ++i) {
                    const by = h * (0.26 + i * 0.20)
                    ctx.strokeStyle = fgRgba(0.16 * vol)
                    ctx.beginPath()
                    for (let x = 0; x <= w; x += 8) {
                        const y = by + Math.sin(x * 0.05 + i * 1.3) * 3.5
                        if (x === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
                    }
                    ctx.stroke()
                }
            } else if (id === "ocean" || id === "shore_waves" || id === "river") {
                ctx.lineWidth = 1.3
                for (let l = 0; l < 3; ++l) {
                    const by = h * (0.48 + l * 0.18)
                    ctx.strokeStyle = acRgba((0.28 - l * 0.06) * (0.5 + 0.6 * vol))
                    ctx.beginPath()
                    for (let x = 0; x <= w; x += 6) {
                        const y = by + Math.sin(x * 0.055 + l * 1.1) * 4.5
                        if (x === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
                    }
                    ctx.stroke()
                }
            } else if (id === "campfire") {
                const g = ctx.createRadialGradient(w * 0.5, h, 2, w * 0.5, h, w * 0.5)
                g.addColorStop(0, acRgba(0.28 * vol))
                g.addColorStop(1, acRgba(0.0))
                ctx.fillStyle = g
                ctx.fillRect(0, 0, w, h)
                for (let i = 0; i < 7; ++i) {
                    ctx.fillStyle = acRgba(0.45 * vol)
                    ctx.beginPath()
                    ctx.arc(w * (0.25 + i * 0.08), h * (0.35 + (i % 3) * 0.18), 1.5, 0, Math.PI * 2)
                    ctx.fill()
                }
            } else if (id === "crickets") {
                for (let i = 0; i < 6; ++i) {
                    ctx.fillStyle = acRgba(0.38 * vol)
                    ctx.beginPath()
                    ctx.arc(14 + (i * 23) % Math.max(12, w - 20), h * (0.42 + (i % 3) * 0.16), 1.6, 0, Math.PI * 2)
                    ctx.fill()
                }
            } else if (id === "cafe") {
                for (let i = 0; i < 5; ++i) {
                    ctx.fillStyle = acRgba(0.14 * vol)
                    ctx.beginPath()
                    ctx.arc(18 + (i * 27) % Math.max(12, w - 24), 16 + (i * 19) % Math.max(10, h - 20), 6 + (i % 3) * 3, 0, Math.PI * 2)
                    ctx.fill()
                }
            } else if (id === "forest") {
                for (let i = 0; i < 5; ++i) {
                    ctx.fillStyle = acRgba(0.14 * vol)
                    ctx.beginPath()
                    ctx.ellipse(16 + (i * 25) % Math.max(12, w - 24), 16 + (i * 15) % Math.max(10, h - 20), 9, 4.5, 0.4, 0, Math.PI * 2)
                    ctx.fill()
                }
            } else {
                ctx.fillStyle = fgRgba(0.16 * vol)
                for (let i = 0; i < 24; ++i)
                    ctx.fillRect((i * 29 + 7) % Math.max(4, Math.floor(w)), (i * 17 + 5) % Math.max(4, Math.floor(h)), 1.3, 1.3)
            }
        }
    }
}
