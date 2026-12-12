import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "sumit.backdrop"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool isRunning: false
  property bool isPlaying: false
  property int masterPercent: 80
  property int sleepSeconds: 0
  property string mixSummary: ""
  property string timerLabel: ""

  Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function plainText(s) {
    return String(s || "").replace(/[<>]/g, "")
  }

  function formatTimer(secs) {
    if (secs <= 0)
      return ""
    const m = Math.floor(secs / 60)
    const s = secs % 60
    return m + ":" + (s < 10 ? "0" + s : "" + s)
  }

  function applyStatusJson(raw) {
    const trimmed = String(raw || "").trim()
    if (!trimmed.startsWith("{")) {
      isRunning = false
      isPlaying = false
      sleepSeconds = 0
      timerLabel = ""
      mixSummary = ""
      return
    }
    try {
      const obj = JSON.parse(trimmed)
      isRunning = true
      isPlaying = !!obj.playing
      masterPercent = Math.round((Number(obj.masterVolume) || 0) * 100)
      sleepSeconds = Math.max(0, Number(obj.sleepRemainingSeconds) || 0)
      timerLabel = formatTimer(sleepSeconds)
      const names = []
      if (Array.isArray(obj.activeSounds)) {
        const limit = Math.min(obj.activeSounds.length, 16)
        for (let i = 0; i < limit; ++i) {
          const n = plainText(obj.activeSounds[i].name).slice(0, 48)
          if (n.length > 0)
            names.push(n)
        }
      }
      mixSummary = names.join(", ")
    } catch (e) {
      isRunning = false
      isPlaying = false
    }
  }

  function refreshStatus() {
    if (!statusProc.running)
      statusProc.running = true
  }

  function runAction(args) {
    if (actionProc.running)
      return
    actionProc.command = args
    actionProc.running = true
  }

  Process {
    id: statusProc
    command: ["backdrop", "--status", "--json"]
    stdout: StdioCollector {
      onStreamFinished: root.applyStatusJson(this.text)
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.isRunning = false
        root.isPlaying = false
        root.sleepSeconds = 0
        root.timerLabel = ""
        root.mixSummary = ""
      }
    }
  }

  Process {
    id: actionProc
    stdout: StdioCollector {
      onStreamFinished: {
        if (this.text.trim().startsWith("{"))
          root.applyStatusJson(this.text)
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0 && root.bar)
        root.bar.run("backdrop")
    }
  }

  // Only polls while Backdrop is actively playing or counting down a sleep timer.
  Timer {
    interval: root.sleepSeconds > 0 ? 1000 : 5000
    repeat: true
    running: root.isPlaying || root.sleepSeconds > 0
    onTriggered: root.refreshStatus()
  }

  Component.onCompleted: refreshStatus()

  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: function(event) {
      if (!root.isRunning)
        return
      if (event.angleDelta.y > 0)
        root.runAction(["backdrop", "--volume", "+5", "--json"])
      else if (event.angleDelta.y < 0)
        root.runAction(["backdrop", "--volume", "-5", "--json"])
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    active: root.isPlaying
    text: root.timerLabel.length > 0 ? ("\u{F147D} " + root.timerLabel) : "\u{F147D}"
    tooltipText: {
      if (!root.isRunning)
        return strings.t("tooltip_stopped")
      const stateText = root.isPlaying ? strings.t("playing") : strings.t("paused")
      const mix = root.mixSummary.length > 0 ? (" — " + root.mixSummary) : ""
      return "Backdrop (" + stateText + ", " + root.masterPercent + "%)" + mix + "\n" + strings.t("tooltip_hint")
    }
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.runAction(["backdrop", "--raise", "--json"])
      } else {
        root.runAction(["backdrop", "--toggle", "--json"])
      }
    }
  }
}
