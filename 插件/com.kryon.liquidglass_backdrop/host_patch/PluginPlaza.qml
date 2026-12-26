import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import RinUI
import Qt5Compat.GraphicalEffects
import ClassWidgets.Components
import "LiquidGlass"
import Qt.labs.settings as QtSettings


// Liquid Glass · website-style Plugin Plaza window.
// @liquidglass-host-patch 0.3.0
FluentWindowBase {
    id: root
    readonly property string liquidGlassSpecialMode: liquidGlassUiMode.specialMode
    readonly property bool glassLightMode: !darkMode && liquidGlassSpecialMode === "glass_light"
    readonly property bool glassDarkMode: darkMode && liquidGlassSpecialMode === "glass_dark"
    icon: PathManager.assets("images/icons/cw2_plugin.png")
    title: qsTr("Plugin Plaza")
    width: Screen.width * 0.67
    height: Screen.height * 0.69
    minimumWidth: 980
    titleEnabled: false
    // FluentWindow 原来是 windowTitleBarHeight(48)；直接改用 Base 后默认 32 会把搜索框裁掉上半部分
    titleBarHeight: Theme.currentTheme.appearance.windowTitleBarHeight

    function formatBytes(bytes) {
        var value = Number(bytes) || 0
        if (value < 1024)
            return qsTr("%1 B").arg(value)
        if (value < 1024 * 1024)
            return qsTr("%1 KB").arg((value / 1024).toFixed(1))
        return qsTr("%1 MB").arg((value / 1024 / 1024).toFixed(1))
    }

    onClosing: function(event) {
        event.accepted = false
        WindowManager.closePlaza()
    }

    titleBarArea: RowLayout {
        anchors.fill: parent
        // spacing: 24


        ProgressRing {
            Layout.alignment: Qt.AlignRight
            visible: PluginManager.plazaInstallActive
            strokeWidth: 3
            size: 20
            value: PluginManager.installProgress / 100
            backgroundColor: indeterminate ? "transparent" : Colors.proxy.controlAltTertiaryColor
            indeterminate: PluginManager.installStatus === "Installing"

            ToolTip {
                visible: parent.hovered
                text: PluginManager.installTotalBytes > 0
                        ? qsTr("Downloaded: %1 / %2")
                          .arg(root.formatBytes(PluginManager.installDownloadedBytes))
                          .arg(root.formatBytes(PluginManager.installTotalBytes))
                        : qsTr("Downloading")
            }
        }

        RestartButton {
            Layout.alignment: Qt.AlignRight
        }
    }

    Component.onCompleted: {
        PlazaBridge.refreshAll()
        pageLoader.setSource(root.tabs[0].source, {})
        Qt.callLater(root.syncHighlight)
    }

    // ================= Liquid Glass shell =================
    readonly property bool darkMode: Theme.currentTheme ? Theme.currentTheme.isDark : false
    readonly property color accentInk: darkMode ? "#8AD8FF" : "#0B87B3"
    readonly property color ink: darkMode ? (glassDarkMode ? "#F1F8FC" : "#FFFFFF") : "#133246"
    readonly property color inkSoft: darkMode ? (glassDarkMode ? Qt.rgba(0.82, 0.90, 0.96, 0.72) : Qt.rgba(1, 1, 1, 0.6047)) : Qt.rgba(0.12, 0.28, 0.38, 0.62)
    readonly property color glassFill: darkMode ? (glassDarkMode ? Qt.rgba(1, 1, 1, 0.085) : Qt.rgba(1, 1, 1, 0.0605)) : (glassLightMode ? Qt.rgba(1, 1, 1, 0.60) : Qt.rgba(1, 1, 1, 0.86))
    readonly property color glassBorder: darkMode ? (glassDarkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10)) : (glassLightMode ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(0.18, 0.24, 0.28, 0.14))
    readonly property color hoverFill: darkMode ? (glassDarkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.0837)) : (glassLightMode ? Qt.rgba(1, 1, 1, 0.60) : Qt.rgba(0.96, 0.97, 0.98, 0.96))
    readonly property color activeFill: darkMode ? (glassDarkMode ? Qt.rgba(0.42, 0.78, 0.98, 0.24) : Qt.rgba(1, 1, 1, 0.09)) : (glassLightMode ? Qt.rgba(1, 1, 1, 0.96) : Qt.rgba(1, 1, 1, 0.98))
    readonly property color activeBorder: darkMode ? (glassDarkMode ? Qt.rgba(0.55, 0.85, 1.0, 0.42) : Qt.rgba(1, 1, 1, 0.14)) : (glassLightMode ? Qt.rgba(0.66, 0.86, 0.95, 0.85) : Qt.rgba(0.25, 0.66, 0.80, 0.42))

    property var tabs: [
        { key: "home", title: qsTr("Home"), source: PathManager.qml("pages/plaza/Home.qml") },
        { key: "plugins", title: qsTr("Plugins"), source: PathManager.qml("pages/plaza/Plugins.qml") },
        { key: "search", title: qsTr("Search"), source: PathManager.qml("pages/plaza/Search.qml") },
        { key: "downloads", title: qsTr("Downloads"), source: PathManager.qml("pages/plaza/Downloads.qml") }
    ]
    property string pageKey: "home"
    property string pageSource: tabs[0].source
    property var currentPageItem: null
    property var history: []
    // ---- 官网同款液态玻璃 Pill：按压光晕 + 拖动整体位移/各向异性形变 ----
    // 首次打开时不要从 x=0 滑到当前项，禁用初始高亮动画，避免开窗左右晃动
    property bool navReady: false
    property bool navPressed: false
    property bool navPillDragging: false
    property bool navDragMoved: false
    property real navPressGlobalX: 0
    property real navPressGlobalY: 0
    property real navTranslateX: 0
    property real navTranslateY: 0
    property real navScaleX: 1
    property real navScaleY: 1
    property int navHoverIndex: -1
    property bool navSuppressClick: false
    // 按住拖动「框选框」沿标签滑动，松手选中该项
    property bool navLongPressReady: false
    property int navPressIndex: -1
    property bool navDragActive: false
    property real navDragX: 0
    property int navDragIndex: 0
    readonly property real navDragStretch: 0.035
    readonly property real navPressScale: 1.02
    Behavior on navTranslateX { enabled: !navPillDragging; NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
    Behavior on navTranslateY { enabled: !navPillDragging; NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
    Behavior on navScaleX { enabled: !navPillDragging; NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
    Behavior on navScaleY { enabled: !navPillDragging; NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }

    property int activeTabIndex: {
        for (var i = 0; i < tabs.length; i++) {
            if (tabs[i].key === pageKey) return i
        }
        return -1
    }

    property QtObject navigationView: QtObject {
        property string currentPage: root.pageSource
        property QtObject navigationBar: QtObject {
            property QtObject stackView: QtObject {
                property var currentItem: root.currentPageItem
            }
        }
        function push(page, properties) { root.pushPage(page, properties || {}) }
        function safePush(page, reload, fromNavigation, properties) { root.pushPage(page, properties || {}) }
        function pop() { root.goBack() }
    }

    function tabIndexFor(s) {
        for (var i = 0; i < tabs.length; i++) {
            if (String(tabs[i].source) === s) return i
        }
        return -1
    }

    function pushPage(page, properties) {
        var s = String(page)
        var idx = tabIndexFor(s)
        var h = history.slice()
        if (idx >= 0) {
            if (s !== root.pageSource && root.pageSource)
                h.push(root.pageSource)
            root.pageKey = tabs[idx].key
        } else if (root.pageSource && root.pageSource !== s) {
            h.push(root.pageSource)
        }
        if (h.length > 20) h = h.slice(h.length - 20)
        root.history = h
        pageLoader.setSource(s, properties || {})
        root.pageSource = s
        root.syncHighlight()
    }

    function selectTab(i, fromDrag) {
        var t = tabs[i]
        if (!t) return
        root.pageKey = t.key
        root.history = []
        if (!(root.pageSource === t.source && pageLoader.item))
            pageLoader.setSource(t.source, {})
        root.pageSource = t.source
        root.syncHighlight()
    }

    function goBack() {
        if (history.length === 0) return
        var h = history.slice()
        var prev = h.pop()
        root.history = h
        pageLoader.setSource(prev, {})
        root.pageSource = prev
        var idx = tabIndexFor(prev)
        if (idx >= 0) root.pageKey = tabs[idx].key
        root.syncHighlight()
    }

    function syncHighlight() {
        if (root.activeTabIndex < 0) {
            navHighlight.visible = false
            return
        }
        var it = tabsRepeater.itemAt(root.activeTabIndex)
        if (!it) { Qt.callLater(root.syncHighlight); return }
        navHighlight.visible = true
        // 高亮块比菜单项大一圈（宽 +10 / 高 +6）
        navHighlight.x = navRow.x + it.x - 9
        navHighlight.width = it.width + 18
        if (!root.navReady)
            Qt.callLater(function() { root.navReady = true })
    }

    // ---- 官网同款 Pill 拖拽：位移最多 6px，沿拖动方向产生各向异性形变，松手弹性回弹 ----
    function navIndexAt(px) {
        var x = px - navRow.x
        for (var i = 0; i < tabsRepeater.count; i++) {
            var it = tabsRepeater.itemAt(i)
            if (it && x >= it.x && x <= it.x + it.width) return i
        }
        return -1
    }
    function navEntryCenterX(entryIndex) {
        var it = tabsRepeater.itemAt(entryIndex)
        if (it) return it.mapToItem(navGlass, it.width / 2, it.height / 2).x
        return 0
    }
    function nearestNavEntryX(pointerX) {
        var best = 0
        var bestDistance = 1e9
        for (var i = 0; i < tabsRepeater.count; i++) {
            var distance = Math.abs(navEntryCenterX(i) - pointerX)
            if (distance < bestDistance) { bestDistance = distance; best = i }
        }
        return best
    }
    function navPointerScene(mx, my) {
        return navPillMouse.mapToItem(topBar, mx, my)
    }
    function beginNavPill(mx, my) {
        root.navPressed = true
        root.navPillDragging = false
        root.navDragMoved = false
        root.navLongPressReady = false
        root.navDragActive = false
        root.navSuppressClick = false
        navLongPressTimer.restart()
        var p = root.navPointerScene(mx, my)
        root.navPressGlobalX = p.x
        root.navPressGlobalY = p.y
        root.navTranslateX = 0
        root.navTranslateY = 0
        root.navScaleX = root.navPressScale
        root.navScaleY = root.navPressScale
        root.navPressIndex = root.navIndexAt(mx)
        root.navHoverIndex = root.navPressIndex
    }
    function updateNavPill(mx, my) {
        if (!root.navPressed) return
        if (!root.navLongPressReady) return
        var p = root.navPointerScene(mx, my)
        var dx = p.x - root.navPressGlobalX
        var dy = p.y - root.navPressGlobalY
        if (dx * dx + dy * dy > 64) {
            if (!root.navPillDragging) root.navPillDragging = true
            root.navDragMoved = true
        }
        if (root.navDragMoved) {
            var ax = Math.abs(dx)
            var ay = Math.abs(dy)
            root.navTranslateX = Math.sign(dx) * 6 * (1 - 1 / (1 + ax / 80))
            root.navTranslateY = Math.sign(dy) * 6 * (1 - 1 / (1 + ay / 80))
            root.navScaleX = 1 + root.navDragStretch / (1 + ay / 120)
            root.navScaleY = 1 + root.navDragStretch / (1 + ax / 120)
            // 框选框跟随指针在标签间滑动，松手吸附到最近项
            var first = root.navEntryCenterX(0)
            var last = root.navEntryCenterX(root.tabs.length - 1)
            var clamped = Math.max(first, Math.min(last, mx))
            var idx = root.nearestNavEntryX(clamped)
            var it = tabsRepeater.itemAt(idx)
            root.navDragActive = true
            root.navDragIndex = idx
            root.navDragX = clamped
            root.navHoverIndex = idx
            navHighlight.visible = true
            navHighlight.width = (it ? it.width : 80) + 18
            navHighlight.height = 56
            navHighlight.x = clamped - navHighlight.width / 2
        }
    }
    function releaseNavPill(mx, my) {
        if (!root.navPressed) return
        navLongPressTimer.stop()
        var wasDrag = root.navDragMoved
        var idx = root.navIndexAt(mx)
        var target = root.navDragIndex
        root.navPressed = false
        root.navPillDragging = false
        root.navLongPressReady = false
        root.navDragActive = false
        root.navTranslateX = 0
        root.navTranslateY = 0
        root.navScaleX = 1
        root.navScaleY = 1
        root.navDragMoved = false
        root.navHoverIndex = idx
        if (wasDrag) {
            root.navSuppressClick = true
            navSuppressTimer.restart()
            if (target >= 0) root.selectTab(target, true)
            root.syncHighlight()
            return
        }
        var clicked = root.navPressIndex >= 0 ? root.navPressIndex : idx
        if (clicked >= 0) root.selectTab(clicked)
    }
    function cancelNavPill() {
        navLongPressTimer.stop()
        if (!root.navPressed) return
        root.navPressed = false
        root.navPillDragging = false
        root.navLongPressReady = false
        root.navDragMoved = false
        root.navDragActive = false
        root.navTranslateX = 0
        root.navTranslateY = 0
        root.navScaleX = 1
        root.navScaleY = 1
        root.navSuppressClick = true
        navSuppressTimer.restart()
        root.syncHighlight()
    }
    onActiveTabIndexChanged: Qt.callLater(root.syncHighlight)
    onWidthChanged: Qt.callLater(root.syncHighlight)

    background: Item {
        id: windowBackdrop
        anchors.fill: parent
        Rectangle {
            anchors.fill: parent
            radius: Theme.currentTheme.appearance.windowRadius
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.glassDarkMode ? "#0A1A26" : (root.glassLightMode ? "#F9FDFF" : (root.darkMode ? "#202020" : "#FFFFFF")) }
                GradientStop { position: 0.45; color: root.glassDarkMode ? "#0C2433" : (root.glassLightMode ? "#E7F6FD" : (root.darkMode ? "#202020" : "#FFFFFF")) }
                GradientStop { position: 1.0; color: root.glassDarkMode ? "#07141E" : (root.glassLightMode ? "#DDF1FB" : (root.darkMode ? "#202020" : "#FFFFFF")) }
            }
        }
        Canvas {
            id: skyCanvas
            anchors.fill: parent
            property bool dark: root.darkMode
            property bool glassDark: root.glassDarkMode
            property bool glassLight: root.glassLightMode
            onGlassDarkChanged: requestPaint()
            onGlassLightChanged: requestPaint()
            onDarkChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            renderTarget: Canvas.Image
            renderStrategy: Canvas.Cooperative
            onPaint: {
                var ctx = getContext("2d")
                var w = width, h = height
                ctx.clearRect(0, 0, w, h)
                function glow(x, y, r, rgb, a) {
                    var g = ctx.createRadialGradient(x, y, 0, x, y, r)
                    g.addColorStop(0, "rgba(" + rgb + "," + a + ")")
                    g.addColorStop(0.55, "rgba(" + rgb + "," + (a * 0.45) + ")")
                    g.addColorStop(1, "rgba(" + rgb + ",0)")
                    ctx.fillStyle = g
                    ctx.fillRect(x - r, y - r, r * 2, r * 2)
                }
                if (glassDark) {
                    glow(w * 0.16, h * 0.10, w * 0.52, "46,166,214", 0.42)
                    glow(w * 0.86, h * 0.04, w * 0.42, "40,116,190", 0.38)
                    glow(w * 0.60, h * 0.80, w * 0.55, "18,104,138", 0.34)
                    glow(w * 0.04, h * 0.90, w * 0.40, "12,70,110", 0.50)
                    glow(w * 0.52, h * 0.30, w * 0.28, "140,220,250", 0.10)
                } else if (glassLight) {
                    glow(w * 0.17, h * 0.12, w * 0.55, "138,222,248", 0.80)
                    glow(w * 0.88, h * 0.02, w * 0.42, "122,208,242", 0.70)
                    glow(w * 0.66, h * 0.84, w * 0.50, "176,220,250", 0.55)
                    glow(w * 0.05, h * 0.86, w * 0.38, "255,255,255", 0.95)
                    glow(w * 0.52, h * 0.26, w * 0.30, "255,255,255", 0.55)
                }
            }
            Component.onCompleted: requestPaint()
        }
    }

    Item {
        id: stage
        anchors.fill: parent
        // Liquid Glass 特别颜色模式（流光浅色 / 深海暗色）；持久设置在非视觉对象中
        QtSettings.Settings {
            id: liquidGlassUiMode
            category: "LiquidGlassUi"
            property string specialMode: "default"
        }

    Connections {
        target: PlazaBridge
        function onErrorOccurred(msg) {
            floatLayer.createInfoBar({
                title: qsTr("Error"),
                text: msg,
                severity: Severity.Error,
                timeout: 5000
            })
        }
    }

    Connections {
        target: PluginManager

        function pluginName(pluginId) {
            var plugins = PluginManager.plugins || []
            for (var index = 0; index < plugins.length; ++index) {
                if (plugins[index].id === pluginId)
                    return plugins[index].name || pluginId
            }
            return pluginId
        }

        function onPlazaTransferSucceeded(pluginId, version, kind) {
            var action = kind === "update" ? qsTr("Plugin updated") : qsTr("Plugin installed")
            floatLayer.createInfoBar({
                title: action,
                text: qsTr("%1 v%2 is ready to use.").arg(pluginName(pluginId)).arg(version),
                severity: Severity.Success,
                timeout: 5000
            })
        }

        function onPlazaTransferFailed(pluginId, message, kind) {
            var title = kind === "update" ? qsTr("Plugin update failed") : qsTr("Plugin installation failed")
            floatLayer.createInfoBar({
                title: title,
                text: message,
                severity: Severity.Error,
                timeout: -1
            })
        }

        function onPlazaTransferCancelled(pluginId) {
            floatLayer.createInfoBar({
                title: qsTr("Download cancelled"),
                text: qsTr("The download for %1 was cancelled.").arg(pluginName(pluginId)),
                severity: Severity.Info,
                timeout: 4000
            })
        }

        function onShowPlazaDownloadsRequested() {
            navigationView.push(PathManager.qml("pages/plaza/Downloads.qml"))
        }
    }



        NumberAnimation { id: pageFade; target: null; property: "opacity"; from: 0; to: 1; duration: 200; easing.type: Easing.OutCubic }

        Item {
            id: topBar
            x: 0
            y: 0
            width: parent.width
            height: 88
            z: 5

            Item {
                id: navShell
                anchors.centerIn: parent
                width: navRow.implicitWidth + 20
                height: 60
                transform: [
                    Scale { xScale: root.navScaleX; yScale: root.navScaleY; origin.x: navShell.width / 2; origin.y: navShell.height / 2 },
                    Translate { x: root.navTranslateX; y: root.navTranslateY }
                ]

                // 现成的开源液态玻璃材质：shayann07/liquidglass 的 Qt Quick 移植（Apache-2.0）
                // GlassSurface 实时折射其后的窗口背景，不再手绘任何鼠标光晕。
                GlassSurface {
                    id: navGlass
                    anchors.fill: parent
                    backdrop: windowBackdrop
                    radius: height / 2
                    dark: root.darkMode
                    tintAmount: root.darkMode ? 24 : 52
                    materialize: 1
                    followsMovement: true
                    light: Qt.point(0, -1)

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: "transparent"
                        border.width: 1
                        border.color: root.glassBorder
                        z: 3
                    }

                    Rectangle {
                        id: navHighlight
                        y: (navGlass.height - height) / 2
                        height: 56
                        radius: 28
                        visible: false
                        color: root.darkMode && !root.glassDarkMode ? Qt.rgba(1, 1, 1, 0.135) : root.activeFill
                        border.width: 1
                        border.color: root.darkMode && !root.glassDarkMode ? Qt.rgba(1, 1, 1, 0.22) : root.activeBorder
                        opacity: 0.98
                        z: 4
                        Behavior on x { enabled: root.navReady && !root.navDragActive; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                        Behavior on width { enabled: root.navReady && !root.navDragActive; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                    }

                    Row {
                        id: navRow
                        anchors.centerIn: parent
                        spacing: 10
                        height: 52
                        z: 5

                        Repeater {
                            id: tabsRepeater
                            model: root.tabs
                            delegate: Rectangle {
                                id: tabItem
                        property bool isActive: root.pageKey === modelData.key
                        property bool hovered: root.navHoverIndex === index
                        width: tabLabel.implicitWidth + 44
                                height: navRow.height
                                color: "transparent"
                        Text {
                            id: tabLabel
                            anchors.centerIn: parent
                            text: modelData.title
                            color: tabItem.isActive ? root.accentInk : root.ink
                            font.pixelSize: 15
                            font.weight: tabItem.isActive ? Font.DemiBold : Font.Medium
                            renderType: Text.NativeRendering
                            Behavior on color { ColorAnimation { duration: 180 } }
                        }
                                Component.onCompleted: Qt.callLater(root.syncHighlight)
                            }
                        }
                    }

                    MouseArea {
                        id: navPillMouse
                        anchors.fill: parent
                        z: 20
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        preventStealing: true
                        onPressed: (mouse) => root.beginNavPill(mouse.x, mouse.y)
                        onPositionChanged: (mouse) => {
                            if (root.navPressed) root.updateNavPill(mouse.x, mouse.y)
                            else root.navHoverIndex = root.navIndexAt(mouse.x)
                        }
                        onReleased: (mouse) => root.releaseNavPill(mouse.x, mouse.y)
                        onCanceled: root.cancelNavPill()
                        onExited: {
                            if (!root.navPressed) root.navHoverIndex = -1
                        }
                        onClicked: {
                            if (root.navSuppressClick) {
                                root.navSuppressClick = false
                                return
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            id: contentShadow
            anchors.fill: contentCard
            anchors.topMargin: 16
            anchors.bottomMargin: -4
            radius: contentCard.radius
            color: root.glassDarkMode ? "#66000000" : (root.glassLightMode ? "#33126B92" : (root.darkMode ? "#66000000" : "#22000000"))
            opacity: 0.55
            layer.enabled: true
            layer.effect: FastBlur { radius: 26; transparentBorder: true }
            z: 1
        }

        Rectangle {
            id: contentCard
            x: 28
            y: topBar.height + 2
            width: stage.width - 56
            height: stage.height - y - 24
            radius: 28
            color: root.glassDarkMode ? Qt.rgba(1, 1, 1, 0.052) : (root.glassLightMode ? Qt.rgba(1, 1, 1, 0.46) : (root.darkMode ? Qt.rgba(1, 1, 1, 0.0512) : Qt.rgba(1, 1, 1, 0.78)))
            border.width: 1
            border.color: root.glassDarkMode ? Qt.rgba(1, 1, 1, 0.12) : (root.glassLightMode ? Qt.rgba(1, 1, 1, 0.90) : (root.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.18, 0.24, 0.28, 0.12)))
            clip: true
            z: 2

            Rectangle {
                visible: !root.darkMode
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 120
                radius: parent.radius
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1,1,1,0.60) }
                    GradientStop { position: 1.0; color: Qt.rgba(1,1,1,0.0) }
                }
            }

            Loader {
                id: pageLoader
                anchors.fill: parent
                asynchronous: false
                onLoaded: {
                    if (item) {
                        item.width = Qt.binding(function() { return pageLoader.width })
                        item.height = Qt.binding(function() { return pageLoader.height })
                        item.opacity = 0
                        item.scale = 1.0
                        pageFade.target = item
                        pageFade.restart()
                        fadeGuard.restart()
                        closeGuard.restart()
                        root.currentPageItem = item
                    }
                }
                onItemChanged: root.currentPageItem = item
            }
        }

        Timer {
            id: navLongPressTimer
            interval: 200
            repeat: false
            onTriggered: root.navLongPressReady = true
        }
        Timer {
            id: navSuppressTimer
            interval: 400
            repeat: false
            onTriggered: root.navSuppressClick = false
        }
        Timer {
            id: fadeGuard
            interval: 650
            repeat: false
            onTriggered: {
                if (pageLoader.item) {
                    pageLoader.item.opacity = 1
                    pageLoader.item.scale = 1.0
                }
            }
        }
        Timer {
            id: closeGuard
            interval: 1400
            repeat: false
            onTriggered: {
                if (pageLoader.item && root.currentPageItem !== pageLoader.item)
                    root.currentPageItem = pageLoader.item
            }
        }
        Shortcut { sequence: "Escape"; onActivated: root.goBack() }
    }

}
