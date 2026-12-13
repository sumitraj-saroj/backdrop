import QtQuick

// Compact geometric duotone glyph (24px design grid, 1.6px stroke + soft accent fill).
// Shown only at small sizes (16-20px) inside Library rows and Layer lanes.
Canvas {
    id: glyph
    property string kind: "rain"
    property color strokeColor: "#c0caf5"
    property color accentColor: "#7aa2f7"
    property real fillAlpha: 0.28
    property int glyphSize: 20

    implicitWidth: glyphSize
    implicitHeight: glyphSize
    width: glyphSize
    height: glyphSize

    onKindChanged: requestPaint()
    onStrokeColorChanged: requestPaint()
    onAccentColorChanged: requestPaint()
    onFillAlphaChanged: requestPaint()
    onWidthChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        if (width <= 0 || height <= 0)
            return

        const s = Math.min(width, height) / 24.0
        ctx.save()
        ctx.scale(s, s)

        ctx.strokeStyle = glyph.strokeColor
        ctx.fillStyle = Qt.rgba(glyph.accentColor.r, glyph.accentColor.g, glyph.accentColor.b, glyph.fillAlpha)
        ctx.lineWidth = 1.6
        ctx.lineCap = "round"
        ctx.lineJoin = "round"

        const k = glyph.kind
        if (k === "rain") {
            ctx.beginPath()
            ctx.arc(12, 9, 5.5, Math.PI, 0)
            ctx.closePath()
            ctx.fill()
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(8, 14); ctx.lineTo(6.5, 19.5)
            ctx.moveTo(12, 14); ctx.lineTo(10.5, 20)
            ctx.moveTo(16, 14); ctx.lineTo(14.5, 19.5)
            ctx.stroke()
        } else if (k === "rain_window") {
            ctx.beginPath()
            ctx.roundedRect(5, 4, 14, 16, 2, 2)
            ctx.fill()
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(12, 4); ctx.lineTo(12, 20)
            ctx.moveTo(5, 12); ctx.lineTo(19, 12)
            ctx.moveTo(9, 7.5); ctx.lineTo(8, 9.5)
            ctx.moveTo(15.5, 14.5); ctx.lineTo(14.5, 16.5)
            ctx.stroke()
        } else if (k === "thunderstorm") {
            ctx.beginPath()
            ctx.moveTo(13.5, 3); ctx.lineTo(7, 13); ctx.lineTo(12, 13)
            ctx.lineTo(10, 21); ctx.lineTo(17, 11); ctx.lineTo(12, 11)
            ctx.closePath()
            ctx.fill()
            ctx.stroke()
        } else if (k === "wind") {
            ctx.beginPath()
            ctx.roundedRect(4, 7, 14, 10, 5, 5)
            ctx.fill()
            ctx.beginPath()
            ctx.moveTo(4, 9); ctx.lineTo(15.5, 9); ctx.arc(15.5, 7.2, 1.8, Math.PI / 2, -Math.PI / 2, true)
            ctx.moveTo(4, 13); ctx.lineTo(18.5, 13); ctx.arc(18.5, 15, 2, -Math.PI / 2, Math.PI / 2, false)
            ctx.moveTo(6, 17); ctx.lineTo(13, 17)
            ctx.stroke()
        } else if (k === "ocean" || k === "shore_waves") {
            ctx.beginPath()
            ctx.moveTo(3, 12); ctx.quadraticCurveTo(7.5, 8, 12, 12); ctx.quadraticCurveTo(16.5, 16, 21, 12)
            ctx.lineTo(21, 19); ctx.lineTo(3, 19); ctx.closePath()
            ctx.fill()
            ctx.beginPath()
            ctx.moveTo(3, 10.5); ctx.quadraticCurveTo(7.5, 6.5, 12, 10.5); ctx.quadraticCurveTo(16.5, 14.5, 21, 10.5)
            ctx.moveTo(3, 16.5); ctx.quadraticCurveTo(7.5, 12.5, 12, 16.5); ctx.quadraticCurveTo(16.5, 20.5, 21, 16.5)
            ctx.stroke()
        } else if (k === "river") {
            ctx.beginPath()
            ctx.moveTo(7, 4); ctx.quadraticCurveTo(14, 9, 9, 13); ctx.quadraticCurveTo(5, 16.5, 10, 20)
            ctx.lineTo(17, 20); ctx.quadraticCurveTo(12, 16.5, 16, 13); ctx.quadraticCurveTo(21, 9, 14, 4)
            ctx.closePath()
            ctx.fill()
            ctx.beginPath()
            ctx.moveTo(7.5, 4); ctx.quadraticCurveTo(14, 9, 9, 13); ctx.quadraticCurveTo(5, 16.5, 10, 20)
            ctx.moveTo(14, 4); ctx.quadraticCurveTo(20.5, 9, 15.5, 13); ctx.quadraticCurveTo(11.5, 16.5, 16.5, 20)
            ctx.stroke()
        } else if (k === "campfire") {
            ctx.beginPath()
            ctx.moveTo(12, 3)
            ctx.quadraticCurveTo(18, 9, 17, 15)
            ctx.quadraticCurveTo(16, 20, 12, 20)
            ctx.quadraticCurveTo(8, 20, 7, 15)
            ctx.quadraticCurveTo(6, 10, 12, 3)
            ctx.closePath()
            ctx.fill()
            ctx.stroke()
        } else if (k === "forest") {
            ctx.beginPath()
            ctx.moveTo(12, 3.5); ctx.lineTo(18, 15); ctx.lineTo(6, 15); ctx.closePath()
            ctx.fill()
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(12, 15); ctx.lineTo(12, 20.5)
            ctx.stroke()
        } else if (k === "crickets") {
            ctx.beginPath()
            ctx.arc(12, 13, 5, 0, Math.PI * 2); ctx.fill()
            ctx.beginPath()
            ctx.arc(12, 13, 2.2, 0, Math.PI * 2); ctx.stroke()
            ctx.beginPath()
            ctx.arc(12, 13, 6.5, -2.5, -0.6); ctx.stroke()
            ctx.beginPath()
            ctx.arc(12, 13, 9.5, -2.5, -0.6); ctx.stroke()
        } else if (k === "cafe") {
            ctx.beginPath()
            ctx.roundedRect(5, 9.5, 11, 9, 3, 3)
            ctx.fill()
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(16, 13.5, 2.5, -Math.PI / 2, Math.PI / 2)
            ctx.moveTo(8, 4.5); ctx.lineTo(8, 6.5)
            ctx.moveTo(12.5, 4.5); ctx.lineTo(12.5, 6.5)
            ctx.stroke()
        } else if (k === "train") {
            ctx.beginPath()
            ctx.roundedRect(6, 4.5, 12, 12, 3, 3)
            ctx.fill()
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(6, 11); ctx.lineTo(18, 11)
            ctx.moveTo(9, 16.5); ctx.lineTo(7, 20)
            ctx.moveTo(15, 16.5); ctx.lineTo(17, 20)
            ctx.stroke()
        } else if (k === "keyboard") {
            ctx.beginPath()
            ctx.roundedRect(3.5, 7, 17, 10, 2.5, 2.5)
            ctx.fill()
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(7, 10.5); ctx.lineTo(8, 10.5)
            ctx.moveTo(11.5, 10.5); ctx.lineTo(12.5, 10.5)
            ctx.moveTo(16, 10.5); ctx.lineTo(17, 10.5)
            ctx.moveTo(8, 14); ctx.lineTo(16, 14)
            ctx.stroke()
        } else if (k === "white_noise" || k === "pink_noise" || k === "brown_noise") {
            ctx.beginPath()
            ctx.roundedRect(4, 5, 16, 14, 3, 3)
            ctx.fill()
            ctx.beginPath()
            ctx.moveTo(6.5, 16.5); ctx.lineTo(6.5, 10)
            ctx.moveTo(10.2, 16.5); ctx.lineTo(10.2, 6.5)
            ctx.moveTo(13.8, 16.5); ctx.lineTo(13.8, 8.5)
            ctx.moveTo(17.5, 16.5); ctx.lineTo(17.5, 11.5)
            ctx.stroke()
        } else if (k === "play") {
            ctx.beginPath()
            ctx.moveTo(8, 5.5); ctx.lineTo(18.5, 12); ctx.lineTo(8, 18.5); ctx.closePath()
            ctx.fill()
            ctx.stroke()
        } else if (k === "pause") {
            ctx.beginPath()
            ctx.roundedRect(6.5, 5.5, 4, 13, 1.2, 1.2)
            ctx.roundedRect(13.5, 5.5, 4, 13, 1.2, 1.2)
            ctx.fill()
            ctx.stroke()
        } else if (k === "volume" || k === "muted") {
            ctx.beginPath()
            ctx.moveTo(4.5, 9.5); ctx.lineTo(8.5, 9.5); ctx.lineTo(13.5, 5.5); ctx.lineTo(13.5, 18.5); ctx.lineTo(8.5, 14.5); ctx.lineTo(4.5, 14.5); ctx.closePath()
            ctx.fill()
            ctx.stroke()
            ctx.beginPath()
            if (k === "muted") {
                ctx.moveTo(16.5, 9.5); ctx.lineTo(20.5, 14.5)
                ctx.moveTo(20.5, 9.5); ctx.lineTo(16.5, 14.5)
            } else {
                ctx.arc(13.5, 12, 3.8, -0.75, 0.75)
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(13.5, 12, 6.5, -0.75, 0.75)
            }
            ctx.stroke()
        } else if (k === "clock") {
            ctx.beginPath()
            ctx.arc(12, 12, 8.5, 0, Math.PI * 2)
            ctx.fill()
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(12, 7.5); ctx.lineTo(12, 12); ctx.lineTo(15.5, 14)
            ctx.stroke()
        } else {
            // custom sound / acoustic diamond
            ctx.beginPath()
            ctx.moveTo(12, 3.5); ctx.lineTo(20, 12); ctx.lineTo(12, 20.5); ctx.lineTo(4, 12); ctx.closePath()
            ctx.fill()
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(12, 12, 2.2, 0, Math.PI * 2)
            ctx.stroke()
        }

        ctx.restore()
    }
}
