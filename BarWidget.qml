import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "eudunitrwe.omarchy-eudunitrwe-stats"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // Percentages, 0-100.
  property real cpu: 0
  property real mem: 0
  property real swap: 0
  // Sizes in KiB, as /proc/meminfo reports them.
  property real memTotal: 0
  property real memUsed: 0
  property real swapTotal: 0
  property real swapUsed: 0
  property string loadAvg: ""
  property real uptimeSeconds: 0

  // GPU, from a long-running nvidia-smi that prints one line per sample.
  property bool gpuAvailable: false
  property real gpu: 0
  property real gpuTemp: 0
  property real gpuMemUsed: 0   // MiB
  property real gpuMemTotal: 0  // MiB
  property string gpuName: ""

  // CPU package temperature, from the first k10temp/coretemp/zenpower sensor.
  property string cpuTempPath: ""
  property real cpuTemp: -1

  // Network throughput in bytes per second, summed over physical interfaces
  // (wired, Wi-Fi, mobile) so VPN and container traffic isn't counted twice.
  property real netDown: -1
  property real netUp: -1
  property real _prevRx: -1
  property real _prevTx: -1
  property real _prevNetTime: 0

  // Root filesystem, in bytes; read only while the card is open.
  property real diskUsed: 0
  property real diskTotal: 0

  property bool popupOpen: false
  property bool settingsOpen: false
  function close() { popupOpen = false; settingsOpen = false }

  // What the bar shows. Each is a per-widget option in shell.json, set from
  // the right-click card or with `omarchy bar set eudunitrwe.omarchy-eudunitrwe-stats <key> false --json`.
  readonly property var barOptions: [
    { key: "showCpu", label: "optCpu" },
    { key: "showCpuTemp", label: "optCpuTemp" },
    { key: "showMemory", label: "optMemory" },
    { key: "showGpu", label: "optGpu" },
    { key: "showGpuTemp", label: "optGpuTemp" },
    { key: "showNetwork", label: "optNetwork" }
  ]
  // Choices made in the card show at once, before shell.json comes back.
  property var _pending: ({})
  function _clearPending() { _pending = ({}) }
  onSettingsChanged: Qt.callLater(_clearPending)

  function shows(key) {
    if (_pending[key] !== undefined) return _pending[key]
    return setting(key, true) !== false
  }

  function setShown(key, value) {
    var known = false
    for (var i = 0; i < barOptions.length; i++) if (barOptions[i].key === key) known = true
    if (!known) return
    var next = ({})
    for (var k in _pending) next[k] = _pending[k]
    next[key] = value === true
    _pending = next
    root.bar.run("omarchy bar set eudunitrwe.omarchy-eudunitrwe-stats " + key + " " + (value === true ? "true" : "false") + " --json")
  }

  readonly property bool showCpu: shows("showCpu")
  readonly property bool showCpuTemp: shows("showCpuTemp")
  readonly property bool showMemory: shows("showMemory")
  readonly property bool showGpu: shows("showGpu")
  readonly property bool showGpuTemp: shows("showGpuTemp")
  readonly property bool showNetwork: shows("showNetwork")

  // Updates: this folder is a git checkout of the GitHub repository.
  // "Check" fetches and counts the new commits; "Update now" runs
  // `omarchy plugin update`, which fast-forwards, validates and reloads.
  readonly property string pluginId: "eudunitrwe.omarchy-eudunitrwe-stats"
  readonly property string pluginDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")).replace(/\/$/, "")
  property string version: ""
  property string latestVersion: ""
  property string updateState: ""   // "", checking, available, current, installing, done, failed
  property string updateMessage: ""
  property real lastUpdateCheck: 0

  FileView {
    id: manifestFile
    path: root.pluginDir + "/manifest.json"
    printErrors: false
    onLoaded: {
      try { root.version = String(JSON.parse(manifestFile.text()).version || "") } catch (e) { root.version = "" }
    }
  }

  function checkUpdates() {
    if (updateCheckProc.running || updateInstallProc.running) return
    updateState = "checking"
    updateMessage = ""
    latestVersion = ""
    lastUpdateCheck = Date.now()
    updateCheckProc.running = true
  }

  function installUpdate() {
    if (updateInstallProc.running || updateState !== "available") return
    updateState = "installing"
    updateInstallProc.running = true
  }

  Process {
    id: updateCheckProc
    environment: ({ "GIT_TERMINAL_PROMPT": "0" })
    command: ["sh", "-c",
      "git -C \"$1\" fetch --quiet origin HEAD || exit 1; " +
      "echo \"count $(git -C \"$1\" rev-list --count HEAD..FETCH_HEAD)\"; " +
      "git -C \"$1\" show FETCH_HEAD:manifest.json | sed -n 's/.*\"version\": *\"\\([^\"]*\\)\".*/version \\1/p'",
      "sh", root.pluginDir]
    stdout: StdioCollector { id: checkOut; waitForEnd: true }
    stderr: StdioCollector { id: checkErr; waitForEnd: true }
    onExited: function(code) {
      var out = String(checkOut.text || "")
      var count = out.match(/^count (\d+)$/m)
      var ver = out.match(/^version ([0-9A-Za-z._-]{1,32})$/m)
      if (code !== 0 || !count) {
        root.updateState = "failed"
        root.updateMessage = String(checkErr.text || "").trim().split("\n").pop().slice(0, 200)
        return
      }
      root.latestVersion = ver ? ver[1] : ""
      root.updateState = Number(count[1]) > 0 ? "available" : "current"
    }
  }

  Process {
    id: updateInstallProc
    command: ["omarchy", "plugin", "update", root.pluginId, "--yes"]
    stderr: StdioCollector { id: installErr; waitForEnd: true }
    onExited: function(code) {
      if (code === 0) {
        root.updateState = "done"
        manifestFile.reload()
      } else {
        root.updateState = "failed"
        root.updateMessage = String(installErr.text || "").replace(/^omarchy-plugin-update: /, "").trim().slice(0, 200)
      }
    }
  }

  // Check by itself when the right-click card opens, at most once an hour.
  onSettingsOpenChanged: if (settingsOpen && updateState !== "available" && Date.now() - lastUpdateCheck > 3600000) checkUpdates()

  function updateText() {
    switch (updateState) {
    case "checking": return strings.t("updateChecking")
    case "available": return latestVersion !== "" ? strings.t("updateAvailableVersion").arg(latestVersion) : strings.t("updateAvailable")
    case "current": return strings.t("updateCurrent")
    case "installing": return strings.t("updateInstalling")
    case "done": return strings.t("updateDone")
    case "failed": return updateMessage !== "" ? updateMessage : strings.t("updateError")
    }
    return strings.t("updateSource")
  }

  // CPU usage is the change in busy time between two samples.
  property real _prevIdle: -1
  property real _prevTotal: -1

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  FileView { id: statFile; path: "/proc/stat"; blockLoading: true; printErrors: false }
  FileView { id: memFile; path: "/proc/meminfo"; blockLoading: true; printErrors: false }
  FileView { id: loadFile; path: "/proc/loadavg"; blockLoading: true; printErrors: false }
  FileView { id: uptimeFile; path: "/proc/uptime"; blockLoading: true; printErrors: false }
  FileView { id: netFile; path: "/proc/net/dev"; blockLoading: true; printErrors: false }
  FileView { id: cpuTempFile; path: root.cpuTempPath; blockLoading: true; printErrors: false }

  Process {
    id: gpuProc
    running: true
    command: ["nvidia-smi", "--query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,name",
              "--format=csv,noheader,nounits", "-lms", "3000"]
    stdout: SplitParser { onRead: function(line) { root.parseGpu(line) } }
    onExited: function(code) { console.warn("omarchy-eudunitrwe-stats: nvidia-smi exited with code", code); root.gpuAvailable = false }
  }

  Process {
    id: cpuTempFinder
    running: true
    command: ["sh", "-c", "for h in /sys/class/hwmon/hwmon*; do case \"$(cat $h/name)\" in k10temp|coretemp|zenpower) echo $h/temp1_input; exit;; esac; done"]
    stdout: SplitParser { onRead: function(line) { if (/^\/sys\/class\/hwmon\/hwmon\d+\/temp1_input$/.test(line)) root.cpuTempPath = line } }
  }

  Process {
    id: diskProc
    command: ["df", "-B1", "--output=used,size", "/"]
    stdout: SplitParser {
      onRead: function(line) {
        var f = String(line).trim().split(/\s+/)
        if (f.length !== 2 || !/^\d+$/.test(f[0]) || !/^\d+$/.test(f[1])) return
        root.diskUsed = Number(f[0])
        root.diskTotal = Number(f[1])
      }
    }
  }

  function parseGpu(line) {
    // Only the first GPU's line is used; each sample prints one line per GPU.
    var f = String(line).split(",").map(function(x) { return x.trim() })
    if (f.length < 5) return
    var util = Number(f[0]), temp = Number(f[1]), used = Number(f[2]), total = Number(f[3])
    if (isNaN(util) || isNaN(temp)) return
    gpu = Math.max(0, Math.min(100, util))
    gpuTemp = Math.max(0, Math.min(150, temp))
    gpuMemUsed = isNaN(used) ? 0 : used
    gpuMemTotal = isNaN(total) ? 0 : total
    gpuName = f.slice(4).join(",").substring(0, 64)
    gpuAvailable = true
  }

  function degrees(c) { return strings.t("degrees").arg(Commons.I18n.formatNumber(Math.round(c))) }

  function gib(kib) { return Commons.I18n.formatNumber(kib / 1048576, 1) }

  function formatUptime(s) {
    var days = Math.floor(s / 86400)
    var hours = Math.floor((s % 86400) / 3600)
    var minutes = Math.floor((s % 3600) / 60)
    var hm = strings.t("hoursMinutes").arg(Commons.I18n.formatNumber(hours)).arg(Commons.I18n.formatNumber(minutes))
    return days > 0 ? strings.tn("days", days).arg(Commons.I18n.formatNumber(days)) + ", " + hm : hm
  }

  function sampleCpu() {
    statFile.reload()
    var line = String(statFile.text()).split("\n")[0]
    var f = line.trim().split(/\s+/)
    if (f[0] !== "cpu" || f.length < 5) return
    var total = 0
    for (var i = 1; i < f.length && i <= 8; i++) total += Number(f[i]) || 0
    var idle = (Number(f[4]) || 0) + (Number(f[5]) || 0)
    if (_prevTotal >= 0 && total > _prevTotal)
      cpu = Math.max(0, Math.min(100, 100 * (1 - (idle - _prevIdle) / (total - _prevTotal))))
    _prevIdle = idle
    _prevTotal = total
  }

  function sampleMem() {
    memFile.reload()
    var v = {}
    var lines = String(memFile.text()).split("\n")
    for (var i = 0; i < lines.length; i++) {
      var m = lines[i].match(/^(\w+):\s+(\d+)/)
      if (m) v[m[1]] = Number(m[2])
    }
    if (!v.MemTotal) return
    memTotal = v.MemTotal
    memUsed = v.MemTotal - (v.MemAvailable !== undefined ? v.MemAvailable : (v.MemFree || 0))
    mem = 100 * memUsed / memTotal
    swapTotal = v.SwapTotal || 0
    swapUsed = swapTotal - (v.SwapFree || 0)
    swap = swapTotal > 0 ? 100 * swapUsed / swapTotal : 0
  }

  function sampleDetails() {
    if (!diskProc.running) diskProc.running = true
    loadFile.reload()
    var l = String(loadFile.text()).trim().split(/\s+/)
    loadAvg = l.length >= 3
      ? [l[0], l[1], l[2]].map(function(x) { return Commons.I18n.formatNumber(Number(x) || 0, 2) }).join("  ")
      : ""
    uptimeFile.reload()
    uptimeSeconds = Number(String(uptimeFile.text()).split(" ")[0]) || 0
  }

  function sampleCpuTemp() {
    if (cpuTempPath === "") return
    cpuTempFile.reload()
    var milli = Number(String(cpuTempFile.text()).trim())
    cpuTemp = isNaN(milli) || milli <= 0 ? -1 : Math.min(150, milli / 1000)
  }

  onCpuTempPathChanged: sampleCpuTemp()

  function sampleNet() {
    netFile.reload()
    var lines = String(netFile.text()).split("\n")
    var rx = 0, tx = 0
    for (var i = 2; i < lines.length; i++) {
      var m = lines[i].match(/^\s*([^:\s]+):\s*(.*)$/)
      if (!m || !/^(en|eth|wl|ww)/.test(m[1])) continue
      var f = m[2].trim().split(/\s+/)
      if (f.length < 9) continue
      rx += Number(f[0]) || 0
      tx += Number(f[8]) || 0
    }
    var now = Date.now()
    var dt = (now - _prevNetTime) / 1000
    if (_prevRx >= 0 && dt > 0 && rx >= _prevRx && tx >= _prevTx) {
      netDown = (rx - _prevRx) / dt
      netUp = (tx - _prevTx) / dt
    }
    _prevRx = rx
    _prevTx = tx
    _prevNetTime = now
  }

  function rate(bytesPerSecond) {
    var units = ["B/s", "kB/s", "MB/s", "GB/s"]
    var v = Math.max(0, bytesPerSecond), u = 0
    while (v >= 1000 && u < units.length - 1) { v /= 1000; u++ }
    return Commons.I18n.formatNumber(v, u === 0 || v >= 100 ? 0 : 1) + " " + units[u]
  }

  // The bar font is monospaced: padding to the longest rate ("99.9 MB/s")
  // keeps the widget's width steady as speeds change.
  function barRate(bytesPerSecond) {
    var t = rate(bytesPerSecond)
    while (t.length < 9) t = " " + t
    return t
  }

  function sample() {
    sampleCpu()
    sampleNet()
    sampleCpuTemp()
    sampleMem()
    if (popupOpen) sampleDetails()
  }

  onPopupOpenChanged: if (popupOpen) sampleDetails()

  Timer {
    interval: 3000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.sample()
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: {
      var pct = function(v) { return Commons.I18n.formatNumber(Math.round(v)) + "%" }
      var parts = []
      var seg
      if (root.showCpu || (root.showCpuTemp && root.cpuTemp >= 0)) {
        seg = []
        if (root.showCpu) seg.push(pct(root.cpu))
        if (root.showCpuTemp && root.cpuTemp >= 0) seg.push(root.degrees(root.cpuTemp))
        parts.push("\u{F061A} " + seg.join(" "))
      }
      if (root.showMemory) parts.push("\u{F035B} " + pct(root.mem))
      if (root.gpuAvailable && (root.showGpu || root.showGpuTemp)) {
        seg = []
        if (root.showGpu) seg.push(pct(root.gpu))
        if (root.showGpuTemp) seg.push(root.degrees(root.gpuTemp))
        parts.push("\u{F08AE} " + seg.join(" "))
      }
      if (root.showNetwork && root.netDown >= 0)
        parts.push("\u{F01DA}" + root.barRate(root.netDown) + " \u{F0552}" + root.barRate(root.netUp))
      // With everything hidden, keep an icon so the cards stay reachable.
      return parts.length > 0 ? parts.join("  ") : "\u{F061A}"
    }
    active: root.cpu >= 90 || root.mem >= 90 || root.cpuTemp >= 90
      || (root.gpuAvailable && (root.gpu >= 95 || root.gpuTemp >= 85))
    tooltipText: {
      var pct = function(v) { return Commons.I18n.formatNumber(Math.round(v)) }
      var parts = [root.cpuTemp >= 0
        ? strings.t("tooltipCpuTemp").arg(pct(root.cpu)).arg(root.degrees(root.cpuTemp))
        : strings.t("tooltipCpu").arg(pct(root.cpu))]
      parts.push(strings.t("tooltipMem").arg(pct(root.mem)))
      if (root.gpuAvailable) parts.push(strings.t("tooltipGpu").arg(pct(root.gpu)).arg(root.degrees(root.gpuTemp)))
      if (root.netDown >= 0) parts.push(strings.t("tooltipNet").arg(root.rate(root.netDown)).arg(root.rate(root.netUp)))
      return parts.join(" · ")
    }
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) {
        root.settingsOpen = false
        root.popupOpen = !root.popupOpen
      } else if (mouseButton === Qt.RightButton) {
        root.popupOpen = false
        root.settingsOpen = !root.settingsOpen
      }
      else if (mouseButton === Qt.MiddleButton) root.bar.run("omarchy-launch-or-focus-tui btop")
    }
  }

  component StatRow: Column {
    id: row
    property string label
    property string value
    property real percent: -1
    width: parent.width
    spacing: Style.space(4)

    Item {
      width: parent.width
      height: labelText.implicitHeight
      Text {
        id: labelText
        textFormat: Text.PlainText
        anchors.left: parent.left
        text: row.label
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }
      Text {
        textFormat: Text.PlainText
        anchors.right: parent.right
        text: row.value
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.bold: true
      }
    }

    Rectangle {
      visible: row.percent >= 0
      width: parent.width
      height: Style.space(4)
      radius: height / 2
      color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.15)
      Rectangle {
        anchors.left: parent.left
        width: parent.width * Math.max(0, Math.min(1, row.percent / 100))
        height: parent.height
        radius: parent.radius
        color: Commons.Color.accent
        Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(280))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(10)

      Text {
        textFormat: Text.PlainText
        text: strings.t("title")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }

      StatRow {
        label: strings.t("cpu")
        value: strings.t("percent").arg(Commons.I18n.formatNumber(root.cpu, 1))
        percent: root.cpu
      }
      StatRow {
        visible: root.cpuTemp >= 0
        label: strings.t("cpuTemp")
        value: root.degrees(root.cpuTemp)
      }
      StatRow {
        label: strings.t("memory")
        value: strings.t("usedOfTotal").arg(root.gib(root.memUsed)).arg(root.gib(root.memTotal))
        percent: root.mem
      }
      StatRow {
        label: strings.t("swap")
        value: root.swapTotal > 0 ? strings.t("usedOfTotal").arg(root.gib(root.swapUsed)).arg(root.gib(root.swapTotal)) : strings.t("noSwap")
        percent: root.swapTotal > 0 ? root.swap : -1
      }
      StatRow {
        visible: root.gpuAvailable
        label: strings.t("gpu")
        value: strings.t("percent").arg(Commons.I18n.formatNumber(root.gpu))
        percent: root.gpu
      }
      StatRow {
        visible: root.gpuAvailable
        label: strings.t("gpuMemory")
        value: strings.t("usedOfTotal").arg(Commons.I18n.formatNumber(root.gpuMemUsed / 1024, 1)).arg(Commons.I18n.formatNumber(root.gpuMemTotal / 1024, 1))
        percent: root.gpuMemTotal > 0 ? 100 * root.gpuMemUsed / root.gpuMemTotal : -1
      }
      StatRow {
        visible: root.gpuAvailable
        label: strings.t("gpuTemp")
        value: root.degrees(root.gpuTemp)
      }
      StatRow {
        label: strings.t("download")
        value: root.netDown >= 0 ? root.rate(root.netDown) : "…"
      }
      StatRow {
        label: strings.t("upload")
        value: root.netUp >= 0 ? root.rate(root.netUp) : "…"
      }
      StatRow {
        visible: root.diskTotal > 0
        label: strings.t("disk")
        value: strings.t("usedOfTotal").arg(root.gib(root.diskUsed / 1024)).arg(root.gib(root.diskTotal / 1024))
        percent: root.diskTotal > 0 ? 100 * root.diskUsed / root.diskTotal : -1
      }
      StatRow {
        label: strings.t("load")
        value: root.loadAvg
      }
      StatRow {
        label: strings.t("uptime")
        value: root.formatUptime(root.uptimeSeconds)
      }
    }
  }

  PopupCard {
    id: settingsPopup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.settingsOpen
    contentWidth: settingsPopup.fittedContentWidth(Style.space(300))
    contentHeight: settingsPopup.fittedContentHeight(settingsColumn.implicitHeight)

    Column {
      id: settingsColumn
      width: parent.width
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: strings.t("settingsTitle")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }

      Repeater {
        model: root.barOptions
        delegate: Toggle {
          required property var modelData
          width: settingsColumn.width
          label: strings.t(modelData.label)
          checked: root.shows(modelData.key)
          foreground: Commons.Color.popups.text
          onClicked: root.setShown(modelData.key, !checked)
        }
      }

      PanelSeparator { width: settingsColumn.width; foreground: Commons.Color.popups.text }

      Item {
        width: settingsColumn.width
        implicitHeight: updatesTitle.implicitHeight

        Text {
          id: updatesTitle
          anchors.left: parent.left
          textFormat: Text.PlainText
          text: strings.t("updatesTitle")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        Text {
          anchors.right: parent.right
          anchors.verticalCenter: updatesTitle.verticalCenter
          textFormat: Text.PlainText
          text: root.version !== "" ? "v" + root.version : ""
          color: Commons.Color.popups.text
          opacity: 0.6
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
      }

      Text {
        width: settingsColumn.width
        textFormat: Text.PlainText
        text: root.updateText()
        wrapMode: Text.Wrap
        color: root.updateState === "failed" ? Commons.Color.urgent : Commons.Color.popups.text
        opacity: root.updateState === "failed" ? 1 : 0.7
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Row {
        width: settingsColumn.width
        spacing: Style.space(6)
        readonly property real cellWidth: (width - spacing) / 2

        Button {
          width: parent.cellWidth
          iconText: "\u{F0450}"
          text: strings.t("updateCheck")
          fontSize: Style.font.bodySmall
          foreground: Commons.Color.popups.text
          bordered: true
          enabled: root.updateState !== "checking" && root.updateState !== "installing"
          onClicked: root.checkUpdates()
        }

        Button {
          width: parent.cellWidth
          iconText: "\u{F06B0}"
          text: strings.t("updateInstall")
          fontSize: Style.font.bodySmall
          foreground: Commons.Color.popups.text
          bordered: true
          active: root.updateState === "available"
          enabled: root.updateState === "available"
          onClicked: root.installUpdate()
        }
      }
    }
  }
}
