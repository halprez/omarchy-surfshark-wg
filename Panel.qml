import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "halprez.surfshark-wg"
  ipcTarget: "halprez.surfshark-wg"
  manageIpc: false

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // The helper ships inside the plugin folder.
  readonly property string script: decodeURIComponent(String(Qt.resolvedUrl("bin/surfshark-wg")).replace(/^file:\/\//, ""))

  // ── State reported by `surfshark-wg status` ──────────────────────────────
  property bool loaded: false
  property bool connected: false
  property string current: ""
  property string lastUsed: ""
  property var servers: []
  property string tunnelIp: ""
  property string endpoint: ""
  property double since: 0
  property double nowSec: Date.now() / 1000

  // Public IP, refreshed when the panel opens or the server changes.
  property string publicIp: ""
  property string publicPlace: ""
  property bool publicLoading: false
  property int latencyMs: -2   // -2 unknown, -1 no reply

  // Pending action, so the UI reacts the instant you click.
  property string pending: ""          // "" | "up" | "down"
  property string pendingTarget: ""
  property string errorText: ""

  // Kill switch: "on" | "off" | "missing" (not installed) | "outdated"
  property string killswitch: "missing"
  readonly property bool ksOn: killswitch === "on"
  readonly property bool ksReady: killswitch === "on" || killswitch === "off"
  readonly property bool blocked: ksOn && !connected

  // ── Traffic monitor ──────────────────────────────────────────────────────
  readonly property int historyLength: 60
  property var rxHistory: []
  property var txHistory: []
  property double rxRate: 0
  property double txRate: 0
  property double rxTotal: 0
  property double txTotal: 0
  property double _lastRx: -1
  property double _lastTx: -1
  property double _lastSampleMs: 0

  // ── Keyboard cursor ──────────────────────────────────────────────────────
  property bool cursorActive: false
  property string focusSection: "header"
  property int serverIndex: 0

  readonly property bool busy: pending !== "" || actionProc.running
  readonly property bool shownConnected: pending === "up" ? true : (pending === "down" ? false : connected)
  readonly property string language: Commons.I18n.language
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color accent: Commons.Color.accent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property string shieldOn: String.fromCodePoint(0xF099D)
  readonly property string shieldOff: String.fromCodePoint(0xF099E)
  readonly property string vpnGlyph: connected ? String.fromCodePoint(0xF099D) : shieldOff

  function fmt(v, d) { return Commons.I18n.formatNumber(v, d) }
  function placeText(label) {
    var city = Model.cityCode(label)
    return Model.countryName(label, language) + (city !== "" ? " · " + city : "")
  }

  function statusLine() {
    if (pending === "up") return strings.t("connecting")
    if (pending === "down") return strings.t("disconnecting")
    if (connected) return Model.flag(current) + "  " + placeText(current)
    return servers.length === 0 ? strings.t("noServers") : strings.t("notProtected")
  }

  // ── Actions ──────────────────────────────────────────────────────────────
  function refresh() { if (!statusProc.running) statusProc.running = true }

  function refreshPublic() {
    if (publicProc.running) return
    publicLoading = true
    publicProc.running = true
  }

  function refreshLatency() { if (!latencyProc.running) latencyProc.running = true }

  function runAction(args, kind, target) {
    if (actionProc.running) return
    errorText = ""
    pending = kind
    pendingTarget = target || ""
    actionProc.command = [script].concat(args)
    actionProc.running = true
  }

  function connectTo(label) {
    if (busy || label === "") return
    if (connected && label === current) return
    runAction(["up", label], "up", label)
  }

  function toggleKillswitch() {
    if (actionProc.running) return
    if (!ksReady) {
      // One-time setup needs sudo: run it in a terminal the user can type into.
      Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", script, "killswitch", "install"])
      return
    }
    var target = ksOn ? "off" : "on"
    errorText = ""
    pending = "ks"
    killswitch = target   // optimistic; the next status poll confirms it
    actionProc.command = [script, "killswitch", target]
    actionProc.running = true
  }

  function disconnect() { if (!busy) runAction(["down"], "down", "") }

  function togglePower() {
    if (busy) return
    if (connected) disconnect()
    else runAction(["toggle"], "up", lastUsed !== "" ? lastUsed : (servers.length > 0 ? servers[0] : ""))
  }

  function resetTraffic() {
    rxHistory = []; txHistory = []
    rxRate = 0; txRate = 0
    _lastRx = -1; _lastTx = -1
  }

  function pushSample(rx, tx) {
    var nowMs = Date.now()
    if (_lastRx >= 0 && rx >= _lastRx && tx >= _lastTx && _lastSampleMs > 0) {
      var dt = Math.max(0.5, (nowMs - _lastSampleMs) / 1000)
      rxRate = (rx - _lastRx) / dt
      txRate = (tx - _lastTx) / dt
      var r = rxHistory.slice(), t = txHistory.slice()
      r.push(rxRate); t.push(txRate)
      while (r.length > historyLength) r.shift()
      while (t.length > historyLength) t.shift()
      rxHistory = r; txHistory = t
    }
    _lastRx = rx; _lastTx = tx; _lastSampleMs = nowMs
    rxTotal = rx; txTotal = tx
  }

  function applyStatus(raw) {
    var s
    try { s = JSON.parse(String(raw).trim()) } catch (e) { return }
    var wasCurrent = current
    connected = s.connected === true
    current = String(s.label || "").slice(0, 32)
    lastUsed = String(s.last || "").slice(0, 32)
    var list = []
    if (s.servers instanceof Array)
      for (var i = 0; i < s.servers.length && i < 200; i++) list.push(String(s.servers[i]).slice(0, 32))
    if (JSON.stringify(list) !== JSON.stringify(servers)) servers = list
    tunnelIp = String(s.address || "").slice(0, 64)
    endpoint = String(s.endpoint || "").slice(0, 128)
    since = Number(s.since) || 0
    killswitch = ["on", "off", "missing", "outdated"].indexOf(String(s.killswitch)) >= 0 ? String(s.killswitch) : "missing"
    loaded = true

    if (current !== wasCurrent) {
      resetTraffic()
      publicIp = ""; publicPlace = ""; latencyMs = -2
      if (opened) { refreshPublic(); refreshLatency() }
    }
    if (connected) pushSample(Number(s.rx) || 0, Number(s.tx) || 0)
    else resetTraffic()
    if (serverIndex >= servers.length) serverIndex = Math.max(0, servers.length - 1)
  }

  // ── Cursor handling ──────────────────────────────────────────────────────
  function moveCursor(dy) {
    cursorActive = true
    if (dy === 0) return
    if (focusSection === "header") {
      if (dy > 0) focusSection = "killswitch"
      return
    }
    if (focusSection === "killswitch") {
      if (dy < 0) { focusSection = "header"; if (panelFlick) panelFlick.contentY = 0 }
      else if (servers.length > 0) { focusSection = "servers"; serverIndex = 0; scrollCursorIntoView() }
      return
    }
    if (dy < 0 && serverIndex === 0) { focusSection = "killswitch"; return }
    serverIndex = Math.max(0, Math.min(servers.length - 1, serverIndex + dy))
    scrollCursorIntoView()
  }

  function activateCursor() {
    if (focusSection === "header") togglePower()
    else if (focusSection === "killswitch") toggleKillswitch()
    else if (servers.length > 0) connectTo(servers[serverIndex])
  }

  readonly property Item panelFlick: panel.loadedContent ? panel.loadedContent.panelFlick : null
  readonly property Item serverColumn: panel.loadedContent ? panel.loadedContent.serverColumn : null

  function scrollCursorIntoView() {
    if (!panelFlick || !serverColumn || focusSection !== "servers") return
    var item = serverColumn.children[serverIndex]
    if (!item) return
    Qt.callLater(function() {
      var margin = Style.space(6)
      var top = item.mapToItem(panelFlick.contentItem, 0, 0).y
      var bottom = top + item.height
      var maxY = Math.max(0, panelFlick.contentHeight - panelFlick.height)
      if (top < panelFlick.contentY + margin) panelFlick.contentY = Math.max(0, top - margin)
      else if (bottom > panelFlick.contentY + panelFlick.height - margin)
        panelFlick.contentY = Math.min(maxY, bottom + margin - panelFlick.height)
    })
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: if (opened) {
    cursorActive = false
    focusSection = "header"
    if (panelFlick) panelFlick.contentY = 0
    refresh()
    if (connected) { refreshPublic(); refreshLatency() }
    Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() })
  }

  // ── Processes and timers ─────────────────────────────────────────────────
  Process {
    id: statusProc
    running: false
    command: ["bash", root.script, "status"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.applyStatus(text) }
  }

  Process {
    id: publicProc
    running: false
    command: ["bash", root.script, "publicip"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.publicLoading = false
        try {
          var d = JSON.parse(String(text).trim())
          root.publicIp = String(d.ip || "").slice(0, 64)
          var place = [String(d.city || ""), String(d.country || "")].filter(function(x) { return x !== "" }).join(", ")
          root.publicPlace = place.slice(0, 64)
        } catch (e) { root.publicIp = "" }
      }
    }
  }

  Process {
    id: latencyProc
    running: false
    command: ["bash", root.script, "latency"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var v = parseFloat(String(text).trim())
        root.latencyMs = isFinite(v) ? Math.round(v) : -1
      }
    }
  }

  Process {
    id: actionProc
    running: false
    command: []
    onExited: function(exitCode) {
      if (exitCode !== 0 && root.pending === "up")
        root.errorText = strings.t("failed").arg(root.placeText(root.pendingTarget))
      else if (exitCode !== 0 && root.pending === "ks")
        root.errorText = strings.t("ksFailed")
      root.pending = ""
      root.pendingTarget = ""
      root.refresh()
    }
  }

  Timer {
    // Fast sampling while the panel is open feeds the traffic graph.
    interval: root.opened ? 2000 : 5000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: { root.refresh(); root.nowSec = Date.now() / 1000 }
  }

  Timer {
    interval: 10000
    running: root.opened && root.connected
    repeat: true
    onTriggered: root.refreshLatency()
  }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function connect(server: string): string { root.connectTo(server); return "ok" }
    function disconnect(): string { root.disconnect(); return "ok" }
    function togglePower(): string { root.togglePower(); return "ok" }
    function status(): string { return root.connected ? "connected " + root.current : "disconnected" }
  }

  // ── Bar button ───────────────────────────────────────────────────────────
  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // One VPN glyph: bar color when the tunnel is up, alert color when it is
    // down, so an unprotected connection stands out at a glance.
    text: root.vpnGlyph
    foreground: root.barForeground
    active: root.loaded && !root.connected && root.servers.length > 0
    useActiveColor: true
    dimmed: root.busy
    slotSize: Style.bar.statusSlot
    tooltipText: root.servers.length === 0 && root.loaded
      ? strings.t("tooltipEmpty")
      : (root.connected ? strings.t("tooltipOn").arg(root.placeText(root.current))
                        : (root.blocked ? strings.t("tooltipBlocked") : strings.t("tooltipOff")))
        + (root.ksOn ? "\n" + strings.t("ksTooltip") : "")
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.togglePower()
      else if (buttonCode === Qt.MiddleButton) root.refresh()
      else root.toggle()
    }
  }

  // ── Panel ────────────────────────────────────────────────────────────────
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(600))

    content: PanelKeyCatcher {
      id: keyCatcher
      property alias panelFlick: panelFlick
      property alias serverColumn: serverColumn
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        root.moveCursor(dy)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (t === "t" || t === "T") root.togglePower()
        else if (t === "k" || t === "K") root.toggleKillswitch()
        else if (t === "r" || t === "R") { root.refresh(); root.refreshPublic(); root.refreshLatency() }
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(12)

          // Hero: current VPN and power switch.
          Item {
            id: header
            width: parent.width
            implicitHeight: hero.implicitHeight
            readonly property bool ringVisible: root.cursorActive && root.focusSection === "header"

            PanelHero {
              id: hero
              width: parent.width
              title: strings.t("title")
              meta: root.statusLine()
              foreground: root.foreground
              fontFamily: root.fontFamily
              iconOpacity: root.shownConnected ? 1.0 : 0.5
              iconComponent: Component {
                Text {
                  textFormat: Text.PlainText
                  text: root.shownConnected ? root.shieldOn : root.shieldOff
                  color: root.shownConnected ? root.accent : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                }
              }
              trailingControl: Component {
                ToggleSwitch {
                  id: powerSwitch
                  visible: root.servers.length > 0
                  checked: root.shownConnected
                  busy: root.busy
                  hasCursor: header.ringVisible
                  foreground: hero.foreground
                  onHovered: function(on) { if (on) { root.cursorActive = true; root.focusSection = "header" } }
                  onToggled: root.togglePower()
                  PanelToolTip {
                    visible: powerSwitch.containsMouse
                    text: root.connected ? strings.t("turnOff") : strings.t("turnOn")
                    fontFamily: hero.fontFamily
                  }
                }
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            visible: root.errorText !== "" || (root.loaded && root.servers.length === 0)
            width: parent.width
            text: root.errorText !== "" ? root.errorText : strings.t("importHelp")
            color: root.errorText !== "" ? root.urgent : root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          // Kill switch.
          KillSwitchRow { width: parent.width; visible: root.servers.length > 0 }

          // Connection status.
          Column {
            visible: root.connected
            width: parent.width
            spacing: Style.spacing.labelGap

            PanelSectionHeader { text: strings.t("status"); foreground: root.foreground; fontFamily: root.fontFamily }

            InfoPair {
              label: strings.t("publicIp")
              value: root.publicIp !== "" ? root.publicIp + (root.publicPlace !== "" ? "  (" + root.publicPlace + ")" : "")
                                          : (root.publicLoading ? strings.t("checking") : "—")
            }
            InfoPair { label: strings.t("tunnelIp"); value: root.tunnelIp !== "" ? root.tunnelIp : "—" }
            InfoPair { label: strings.t("server"); value: root.endpoint !== "" ? root.endpoint : "—" }
            InfoPair {
              label: strings.t("uptime")
              value: root.since > 0 ? Model.duration(root.nowSec - root.since) : "—"
            }
            InfoPair {
              label: strings.t("latency")
              value: root.latencyMs === -2 ? strings.t("checking")
                   : (root.latencyMs < 0 ? strings.t("latencyNone") : root.fmt(root.latencyMs, 0) + " ms")
              valueColor: root.latencyMs === -1 ? root.urgent
                        : (root.latencyMs > 250 ? root.urgent : root.foreground)
            }
          }

          PanelSeparator { visible: root.connected; foreground: root.foreground }

          // Traffic monitor.
          Column {
            visible: root.connected
            width: parent.width
            spacing: Style.space(8)

            PanelSectionHeader { text: strings.t("traffic"); foreground: root.foreground; fontFamily: root.fontFamily }

            Row {
              width: parent.width
              spacing: Style.space(16)
              RateLabel { glyph: "↓"; label: strings.t("download"); value: Model.rate(root.rxRate, root.fmt); tint: root.accent }
              RateLabel { glyph: "↑"; label: strings.t("upload"); value: Model.rate(root.txRate, root.fmt); tint: root.foreground }
            }

            Canvas {
              id: graph
              width: parent.width
              height: Style.space(64)
              property var rx: root.rxHistory
              property var tx: root.txHistory
              onRxChanged: requestPaint()
              onTxChanged: requestPaint()
              onWidthChanged: requestPaint()

              onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                var w = width, h = height, n = root.historyLength
                var max = 1024
                for (var i = 0; i < rx.length; i++) max = Math.max(max, rx[i])
                for (var j = 0; j < tx.length; j++) max = Math.max(max, tx[j])
                max *= 1.15

                // Baseline grid.
                ctx.strokeStyle = Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.12)
                ctx.lineWidth = 1
                for (var g = 1; g <= 3; g++) {
                  var gy = Math.round(h * g / 4) + 0.5
                  ctx.beginPath(); ctx.moveTo(0, gy); ctx.lineTo(w, gy); ctx.stroke()
                }

                function series(data, color, fillAlpha) {
                  if (data.length < 2) return
                  var step = w / (n - 1)
                  var x0 = w - (data.length - 1) * step
                  ctx.beginPath()
                  ctx.moveTo(x0, h)
                  for (var k = 0; k < data.length; k++) ctx.lineTo(x0 + k * step, h - (data[k] / max) * h)
                  ctx.lineTo(w, h)
                  ctx.closePath()
                  ctx.fillStyle = Qt.rgba(color.r, color.g, color.b, fillAlpha)
                  ctx.fill()
                  ctx.beginPath()
                  for (var m = 0; m < data.length; m++) {
                    var px = x0 + m * step, py = h - (data[m] / max) * h
                    if (m === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py)
                  }
                  ctx.strokeStyle = color
                  ctx.lineWidth = 1.5
                  ctx.stroke()
                }
                series(tx, root.foreground, 0.10)
                series(rx, root.accent, 0.22)
              }
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              text: strings.t("session").arg(Model.bytes(root.rxTotal, root.fmt)).arg(Model.bytes(root.txTotal, root.fmt))
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }
          }

          PanelSeparator { visible: root.servers.length > 0; foreground: root.foreground }

          // Server list.
          Column {
            visible: root.servers.length > 0
            width: parent.width
            spacing: Style.space(8)

            PanelSectionHeader { text: strings.t("servers"); foreground: root.foreground; fontFamily: root.fontFamily }

            Column {
              id: serverColumn
              width: parent.width
              spacing: Style.space(4)

              Repeater {
                model: root.servers
                ServerRow {
                  required property var modelData
                  required property int index
                  width: serverColumn.width
                  server: String(modelData)
                  rowIndex: index
                }
              }
            }
          }
        }
      }
    }
  }

  // ── Components ───────────────────────────────────────────────────────────
  component ServerRow: CursorSurface {
    id: row
    property string server: ""
    property int rowIndex: 0
    readonly property bool isCurrent: root.connected && root.current === server
    readonly property bool isPending: root.pending === "up" && root.pendingTarget === server

    hasCursor: root.cursorActive && root.focusSection === "servers" && root.serverIndex === rowIndex
    foreground: root.foreground
    implicitHeight: rowLayout.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: row.isCurrent ? Qt.ArrowCursor : Qt.PointingHandCursor
      onEntered: { root.cursorActive = true; root.focusSection = "servers"; root.serverIndex = row.rowIndex }
      onClicked: root.connectTo(row.server)
    }

    RowLayout {
      id: rowLayout
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(10)

      Text {
        textFormat: Text.PlainText
        text: Model.flag(row.server)
        font.pixelSize: Style.font.heading
        Layout.alignment: Qt.AlignVCenter
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(1)

        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          text: Model.countryName(row.server, root.language)
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: row.isCurrent
          elide: Text.ElideRight
        }
        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          text: Model.cityCode(row.server)
                + (row.isCurrent ? " · " + strings.t("current")
                   : (!root.connected && root.lastUsed === row.server ? " · " + strings.t("last") : ""))
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }

      Text {
        textFormat: Text.PlainText
        visible: row.isCurrent || row.isPending
        text: row.isPending ? "…" : String.fromCodePoint(0xF012C)
        color: root.accent
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        Layout.alignment: Qt.AlignVCenter
      }
    }
  }

  component KillSwitchRow: CursorSurface {
    id: ksRow
    hasCursor: root.cursorActive && root.focusSection === "killswitch"
    foreground: root.foreground
    implicitHeight: ksLayout.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: { root.cursorActive = true; root.focusSection = "killswitch" }
      onClicked: root.toggleKillswitch()
    }

    RowLayout {
      id: ksLayout
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(10)

      Text {
        textFormat: Text.PlainText
        text: String.fromCodePoint(root.ksOn ? 0xF033E : 0xF0FC6)
        color: root.blocked ? root.urgent : (root.ksOn ? root.accent : root.dim)
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        Layout.alignment: Qt.AlignVCenter
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(1)

        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          text: strings.t("killswitch")
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }
        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          text: root.killswitch === "missing" ? strings.t("ksMissing")
              : root.killswitch === "outdated" ? strings.t("ksOutdated")
              : root.blocked ? strings.t("ksBlocked")
              : root.ksOn ? strings.t("ksOn") : strings.t("ksOff")
          color: root.blocked || root.killswitch === "outdated" ? root.urgent : root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }
      }

      ToggleSwitch {
        visible: root.ksReady
        checked: root.ksOn
        busy: root.pending === "ks"
        foreground: root.foreground
        cursorRing: false
        Layout.alignment: Qt.AlignVCenter
        onToggled: root.toggleKillswitch()
      }

      PanelActionButton {
        visible: !root.ksReady
        iconText: String.fromCodePoint(0xF0493)
        tooltipText: strings.t("ksInstall")
        foreground: root.foreground
        fontFamily: root.fontFamily
        Layout.alignment: Qt.AlignVCenter
        onClicked: root.toggleKillswitch()
      }
    }
  }

  component RateLabel: Row {
    property string glyph: ""
    property string label: ""
    property string value: ""
    property color tint: root.foreground
    spacing: Style.space(6)

    Text {
      textFormat: Text.PlainText
      text: parent.glyph
      color: parent.tint
      font.family: root.fontFamily
      font.pixelSize: Style.font.heading
      font.bold: true
    }
    Column {
      Text {
        textFormat: Text.PlainText
        text: parent.parent.value
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
      }
      Text {
        textFormat: Text.PlainText
        text: parent.parent.label
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }

  component InfoPair: Item {
    property string label: ""
    property string value: ""
    property color valueColor: root.foreground
    width: parent.width
    implicitHeight: Math.max(labelText.implicitHeight, valueText.implicitHeight)

    Text {
      id: labelText
      textFormat: Text.PlainText
      anchors.left: parent.left
      text: parent.label
      color: root.foreground
      opacity: 0.6
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
    Text {
      id: valueText
      textFormat: Text.PlainText
      anchors.right: parent.right
      width: Math.min(implicitWidth, parent.width - labelText.implicitWidth - Style.space(12))
      horizontalAlignment: Text.AlignRight
      text: parent.value
      color: parent.valueColor
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideMiddle
    }
  }
}
