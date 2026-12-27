import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import RinUI
import ClassWidgets.Components
import "LiquidGlass"
import Qt.labs.settings as QtSettings

// Liquid Glass · website-style Settings window.
// @liquidglass-host-patch 0.4.0
// Top pill navigation, About/Update on the right, expandable sub-menus for
// Notification & Time and for plugin settings pages, springy rebound effects.
FluentWindowBase {
    id: root
    readonly property string liquidGlassSpecialMode: liquidGlassUiMode.specialMode
    readonly property bool glassLightMode: !darkMode && liquidGlassSpecialMode === "glass_light"
    readonly property bool glassDarkMode: darkMode && liquidGlassSpecialMode === "glass_dark"
    icon: PathManager.assets("images/icons/cw2_settings.png")
    title: qsTr("Settings")
    width: Math.max(Screen.width * 0.62, 1000)
    height: Math.max(Screen.height * 0.74, 680)
    minimumWidth: 1180
    minimumHeight: 640
    titleEnabled: false
    // Home.qml / About.qml resolve these names from the page creation context.
    property var window: root
    property QtObject navigationView: QtObject {
        function push(page) { root.navigateUrl(page, {}, "") }
        function safePush(page) { root.navigateUrl(page, {}, "") }
        function pop() {}
    }

    onClosing: function(event) {
        event.accepted = false
        WindowManager.closeSettings()
    }

    readonly property bool darkMode: Theme.currentTheme ? Theme.currentTheme.isDark : false
    readonly property color accent: Utils.primaryColor
    readonly property color accentInk: darkMode ? "#8AD8FF" : "#0B87B3"
    // 深色直接使用 RinUI 原版 Dark 的黑色体系（#202020 背景、白色文字、中性灰玻璃）
    readonly property color ink: darkMode ? (glassDarkMode ? "#F1F8FC" : "#FFFFFF") : "#133246"
    readonly property color inkSoft: darkMode ? (glassDarkMode ? Qt.rgba(0.82, 0.90, 0.96, 0.72) : Qt.rgba(1, 1, 1, 0.6047)) : Qt.rgba(0.12, 0.28, 0.38, 0.62)
    readonly property color glassFill: darkMode ? (glassDarkMode ? Qt.rgba(1, 1, 1, 0.085) : Qt.rgba(1, 1, 1, 0.0605)) : (glassLightMode ? Qt.rgba(1, 1, 1, 0.60) : Qt.rgba(1, 1, 1, 0.86))
    readonly property color glassBorder: darkMode ? (glassDarkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10)) : (glassLightMode ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(0.18, 0.24, 0.28, 0.14))
    readonly property color hoverFill: darkMode ? (glassDarkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.0837)) : (glassLightMode ? Qt.rgba(1, 1, 1, 0.60) : Qt.rgba(0.96, 0.97, 0.98, 0.96))
    readonly property color activeFill: darkMode ? (glassDarkMode ? Qt.rgba(0.42, 0.78, 0.98, 0.24) : Qt.rgba(1, 1, 1, 0.09)) : (glassLightMode ? Qt.rgba(1, 1, 1, 0.96) : Qt.rgba(1, 1, 1, 0.98))
    readonly property color activeBorder: darkMode ? (glassDarkMode ? Qt.rgba(0.55, 0.85, 1.0, 0.42) : Qt.rgba(1, 1, 1, 0.14)) : (glassLightMode ? Qt.rgba(0.66, 0.86, 0.95, 0.85) : Qt.rgba(0.25, 0.66, 0.80, 0.42))
    readonly property color menuBg: darkMode ? (glassDarkMode ? "#F2142835" : "#FF2C2C2C") : "#FAFFFFFF"

    // ---- 颜色模式下拉：Light / Dark / Auto + 两个液态玻璃特别模式 ----
    readonly property var liquidGlassColorModeKeys: [Theme.mode.Light, Theme.mode.Dark, Theme.mode.Auto, "glass_light", "glass_dark"]
    readonly property int liquidGlassColorModeIndex: {
        var sm = liquidGlassSpecialMode
        if (sm === "glass_light" && !darkMode) return 3
        if (sm === "glass_dark" && darkMode) return 4
        var m = Theme.getTheme()
        if (m === Theme.mode.Light) return 0
        if (m === Theme.mode.Dark) return 1
        return 2
    }
    function applyLiquidGlassColorMode(key) {
        if (key === "glass_light") {
            liquidGlassUiMode.specialMode = "glass_light"
            Theme.setTheme(Theme.mode.Light)
            return
        }
        if (key === "glass_dark") {
            liquidGlassUiMode.specialMode = "glass_dark"
            Theme.setTheme(Theme.mode.Dark)
            return
        }
        liquidGlassUiMode.specialMode = "default"
        if (Theme.getTheme() !== key) Theme.setTheme(key)
    }

    // ---- 全局搜索（左上角图标，点击展开） ----
    property bool searchExpanded: false
    property string searchQuery: ""
    property var searchResults: []
    property string searchNoMatchText: qsTr("没有找到匹配的设置项")

    property var tabs: [
        { key: "home", title: qsTr("Home"), source: PathManager.qml("pages/settings/Home.qml") },
        { key: "general", title: qsTr("General"), source: PathManager.qml("pages/settings/General/Index.qml") },
        { key: "widgets", title: qsTr("Widgets"), source: PathManager.qml("pages/settings/General/Widgets.qml") },
        { key: "interactions", title: qsTr("Interactions"), source: PathManager.qml("pages/settings/General/Interactions.qml") },
        { key: "palette", title: qsTr("Personalization"), source: PathManager.qml("pages/settings/Personalization.qml") },
        { key: "notice", title: qsTr("Notification & Time"), source: PathManager.qml("pages/settings/notificationAndTime/Notification.qml"), hasMenu: true },
        { key: "plugins", title: qsTr("Plugins"), source: PathManager.qml("pages/settings/Plugins.qml"), hasMenu: true }
    ]
    property var rightPages: [
        { key: "about", title: qsTr("About"), icon: "ic_fluent_info_20_regular", source: PathManager.qml("pages/settings/About.qml") },
        { key: "update", title: qsTr("Update"), icon: "ic_fluent_arrow_sync_20_regular", source: PathManager.qml("pages/settings/Update.qml") }
    ]
    property string pageKey: "home"
    property string pageSource: tabs[0].source
    property string openMenu: ""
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

    // ---------- sub menus ------------------------------------------------
    function menuModel(key) {
        if (key === "notice") {
            return [
                { title: qsTr("Notification"), source: PathManager.qml("pages/settings/notificationAndTime/Notification.qml"), properties: {} },
                { title: qsTr("Time"), source: PathManager.qml("pages/settings/notificationAndTime/Time.qml"), properties: {} }
            ]
        }
        if (key === "plugins") {
            var list = (typeof UtilsBackend !== "undefined" && UtilsBackend && UtilsBackend.extraSettings) ? UtilsBackend.extraSettings : []
            var out = [
                { title: qsTr("设置页"), source: PathManager.qml("pages/settings/Plugins.qml"), properties: {}, action: "pluginsPage" },
                { title: qsTr("插件广场"), source: "", properties: {}, action: "openPlaza" }
            ]
            var pluginEntries = []
            for (var i = 0; i < list.length; i++) {
                pluginEntries.push({
                    title: list[i].title || list[i].id || "Plugin",
                    source: String(list[i].page || ""),
                    properties: list[i].properties || {},
                    kind: "pluginPage"
                })
            }
            if (pluginEntries.length > 0) {
                // 只有下面确实有插件设置页时才插入分隔符，且只插入这一个
                out.push({ separator: true })
                for (var j = 0; j < pluginEntries.length; j++) out.push(pluginEntries[j])
            }
            return out
        }
        return []
    }

    function keyForSource(src) {
        var s = String(src)
        for (var i = 0; i < tabs.length; i++) {
            if (String(tabs[i].source) === s) return tabs[i].key
        }
        for (var j = 0; j < rightPages.length; j++) {
            if (String(rightPages[j].source) === s) return rightPages[j].key
        }
        if (s.indexOf("notificationAndTime/") >= 0) return "notice"
        if (s.indexOf("General/Widgets.qml") >= 0) return "widgets"
        if (s.indexOf("General/Index.qml") >= 0) return "general"
        if (s.indexOf("General/Interactions.qml") >= 0) return "interactions"
        if (s.indexOf("pages/settings/Personalization.qml") >= 0) return "palette"
        if (s.indexOf("pages/settings/Plugins.qml") >= 0) return "plugins"
        if (s.indexOf("pages/settings/About.qml") >= 0) return "about"
        if (s.indexOf("pages/settings/Update.qml") >= 0) return "update"
        var pl = menuModel("plugins")
        for (var k = 0; k < pl.length; k++) {
            if (pl[k].separator === true) continue
            if (pl[k].kind === "pluginPage" && String(pl[k].source) === s) return "plugins"
        }
        return ""
    }

    function loadPage(source, properties) {
        var s = String(source)
        if (!s) return
        if (s === root.pageSource && pageLoader.item && pageLoader.item !== undefined) {
            return
        }
        root.pageSource = s
        pageLoader.setSource(s, properties || {})
    }

    function navigateUrl(src, properties, groupKey) {
        var s = String(src)
        var key = groupKey !== "" && groupKey !== undefined ? groupKey : keyForSource(s)
        root.openMenu = ""
        if (key !== "") root.pageKey = key
        root.loadPage(s, properties || {})
        root.syncHighlight()
    }

    function collapseSearch() {
        root.searchExpanded = false
        root.searchQuery = ""
        root.searchResults = []
    }
    function expandSearch() {
        root.openMenu = ""
        root.searchExpanded = true
        root.searchQuery = ""
        root.searchResults = []
        Qt.callLater(function() { searchInput.forceActiveFocus() })
    }
    function searchSourceFor(key, which) {
        for (var i = 0; i < root.tabs.length; i++)
            if (root.tabs[i].key === key) return root.tabs[i].source
        for (var j = 0; j < root.rightPages.length; j++)
            if (root.rightPages[j].key === key) return root.rightPages[j].source
        if (key === "notice") {
            return which === "time"
                ? PathManager.qml("pages/settings/notificationAndTime/Time.qml")
                : PathManager.qml("pages/settings/notificationAndTime/Notification.qml")
        }
        return ""
    }
    function searchKeywordEntries() {
        return [
            { title: qsTr("透明度 / 不透明度"), sub: qsTr("设置 → 小组件"), key: "widgets", words: "透明 不透明 透明度 opacity 玻璃" },
            { title: qsTr("小组件缩放 / 圆角 / 字体"), sub: qsTr("设置 → 小组件"), key: "widgets", words: "缩放 圆角 半径 字体 大小 位置 显示 置顶 置底 迷你模式" },
            { title: qsTr("主题 / 个性化 / 主题色"), sub: qsTr("设置 → 个性化"), key: "palette", words: "主题 个性化 主题色 颜色模式 浅色 深色 自动 Liquid Glass 液态玻璃" },
            { title: qsTr("语言 / 开机自启动 / 调试模式"), sub: qsTr("设置 → 通用"), key: "general", words: "语言 language 启动 自启 开机 调试 debug 外观" },
            { title: qsTr("互动 / 点击隐藏 / 悬停"), sub: qsTr("设置 → 互动"), key: "interactions", words: "互动 交互 点击 隐藏 悬停 鼠标 动效" },
            { title: qsTr("通知开关 / 声音 / 持续时间"), sub: qsTr("设置 → 通知"), key: "notice", words: "通知 声音 提醒 时长 持续时间 推送 提供者 免打扰" },
            { title: qsTr("时间校准 / 时差"), sub: qsTr("设置 → 通知与时间 → 时间"), key: "notice", which: "time", words: "时间 校准 时差 时钟 倒计时" },
            { title: qsTr("插件管理 / 导入插件"), sub: qsTr("设置 → 插件"), key: "plugins", words: "插件 管理 导入 安装 启用 禁用 卸载 删除 更新" },
            { title: qsTr("关于 / 版本 / 许可证"), sub: qsTr("设置"), key: "about", words: "关于 版本 许可 仓库 致谢 安全模式 初次引导" },
            { title: qsTr("检查更新 / 更新通道 / 镜像源"), sub: qsTr("设置 → 更新"), key: "update", words: "更新 检查 通道 镜像 自动更新 下载" },
            { title: qsTr("Liquid Glass 主题设置"), sub: qsTr("设置 → 插件 → Liquid Glass Theme"), key: "plugins", words: "液态玻璃 主题设置 画质 折射 磨砂 白度 抗锯齿 帧率 投影" }
        ]
    }
    function updateSearchResults() {
        var query = root.searchQuery.trim().toLowerCase()
        if (query.length === 0) { root.searchResults = []; return }
        var parts = query.split(/s+/)
        var index = []
        for (var i = 0; i < root.tabs.length; i++) {
            var tb = root.tabs[i]
            index.push({ title: tb.title, sub: qsTr("设置页面"), source: String(tb.source), key: tb.key, properties: {}, words: tb.key })
        }
        for (var j = 0; j < root.rightPages.length; j++) {
            var rp = root.rightPages[j]
            index.push({ title: rp.title, sub: qsTr("设置页面"), source: String(rp.source), key: rp.key, properties: {}, words: rp.key })
        }
        var noticeList = root.menuModel("notice")
        for (var n = 0; n < noticeList.length; n++)
            index.push({ title: noticeList[n].title, sub: qsTr("通知与时间"), source: String(noticeList[n].source), key: "notice", properties: {}, words: "notice time" })
        var pluginList = root.menuModel("plugins")
        for (var k = 0; k < pluginList.length; k++) {
            if (pluginList[k].separator === true || pluginList[k].kind !== "pluginPage") continue
            index.push({ title: pluginList[k].title, sub: qsTr("插件设置页"), source: String(pluginList[k].source), key: "plugins", properties: pluginList[k].properties || {}, words: "plugin 插件 设置" })
        }
        var kw = root.searchKeywordEntries()
        for (var m = 0; m < kw.length; m++) {
            var e = kw[m]
            index.push({ title: e.title, sub: e.sub, source: String(root.searchSourceFor(e.key, e.which || "")), key: e.key, properties: {}, words: e.words || "" })
        }
        var out = []
        for (var x = 0; x < index.length; x++) {
            var item = index[x]
            if (!item.source) continue
            var hay = (item.title + " " + item.sub + " " + item.words).toLowerCase()
            var ok = true
            for (var p = 0; p < parts.length; p++) { if (hay.indexOf(parts[p]) < 0) { ok = false; break } }
            if (ok) out.push(item)
            if (out.length >= 8) break
        }
        root.searchResults = out
    }
    function openSearchResult(item) {
        if (!item) return
        root.collapseSearch()
        root.navigateUrl(item.source, item.properties || {}, item.key || "")
    }
    function activateFirstSearchResult() {
        if (root.searchResults.length > 0) root.openSearchResult(root.searchResults[0])
    }

    function selectTab(i, fromDrag) {
        var t = root.tabs[i]
        if (!t) return
        root.collapseSearch()
        var hasSub = t.key === "notice" || t.key === "plugins"
        if (hasSub && root.pageKey === t.key && fromDrag !== true) {
            root.openMenu = root.openMenu === t.key ? "" : t.key
            root.syncHighlight()
            return
        }
        root.openMenu = ""
        root.pageKey = t.key
        root.loadPage(t.source, {})
        root.syncHighlight()
    }

    function openPluginsSettingsPage() {
        root.openMenu = ""
        root.collapseSearch()
        for (var i = 0; i < root.tabs.length; i++) {
            if (root.tabs[i].key === "plugins") { root.selectTab(i, true); return }
        }
    }

    function selectSub(item, groupKey) {
        root.openMenu = ""
        root.collapseSearch()
        root.pageKey = groupKey
        root.loadPage(item.source, item.properties || {})
        root.syncHighlight()
    }

    function selectRight(i) {
        var p = root.rightPages[i]
        if (!p) return
        root.openMenu = ""
        root.collapseSearch()
        root.pageKey = p.key
        root.loadPage(p.source, {})
        root.syncHighlight()
    }

    // ---------- sliding highlight (rebound like 深清's navHighlight) -------
    function syncHighlight() {
        if (root.activeTabIndex < 0) {
            navHighlight.visible = false
            return
        }
        var it = tabsRepeater.itemAt(root.activeTabIndex)
        if (!it) { Qt.callLater(root.syncHighlight); return }
        navHighlight.visible = true
        // 高亮块比菜单项大一圈（宽 +10 / 高 +6），和深清电脑端的 NavHighlight 一致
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
    onWidthChanged: { Qt.callLater(root.syncHighlight); if (root.openMenu !== "") Qt.callLater(updateMenuAnchor) }
    onDarkModeChanged: Qt.callLater(root.syncHighlight)

    // ---------- window backdrop (official website's airy aqua light) ------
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

    // ---------- shell -----------------------------------------------------
    Item {
        id: stage
        anchors.fill: parent
        // Liquid Glass 特别颜色模式（流光浅色 / 深海暗色）；持久设置在非视觉对象中
        QtSettings.Settings {
            id: liquidGlassUiMode
            category: "LiquidGlassUi"
            property string specialMode: "default"
        }

        NumberAnimation {
            id: pageFade
            target: null
            property: "opacity"
            from: 0
            to: 1
            duration: 200
            easing.type: Easing.OutCubic
        }



    // ---- safe mode notice (kept from the original settings window) ----
    Component {
        id: safeModeNoticeComponent
        SafeModeNotice {
            closable: true
            position: Position.Top
            text: qsTr(
                "Safe mode skips third-party plugins and themes, and disables Plugin Plaza. " +
                "Your settings and schedule are used as usual. " +
                "Restart normally to leave safe mode."
            )
        }
    }


        // click on empty background closes the dropdown
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onPressed: {
                root.openMenu = ""
                if (root.searchExpanded) root.collapseSearch()
            }
            z: 0
        }
        // 点击菜单/搜索之外的内容区域（被内容卡片覆盖的部分）也关闭浮层
        MouseArea {
            id: dismissLayer
            anchors.fill: parent
            visible: root.openMenu !== "" || root.searchExpanded
            enabled: visible
            acceptedButtons: Qt.LeftButton
            z: 4
            onPressed: {
                root.openMenu = ""
                if (root.searchExpanded) root.collapseSearch()
            }
        }
        Shortcut {
            sequence: "Escape"
            onActivated: {
                if (root.searchExpanded) root.collapseSearch()
                else if (root.openMenu !== "") root.openMenu = ""
                else if (searchInput.text.length > 0) { searchInput.text = ""; root.searchQuery = ""; root.updateSearchResults() }
            }
        }

        Item {
            id: topBar
            x: 0
            y: 0
            width: parent.width
            height: 88
            z: 5

            // ---- centered glass pill navigation ----
            Item {
                id: navShell
                x: (parent.width - width) / 2 + (root.searchExpanded ? 95 : 0)
                y: (parent.height - height) / 2
                width: navRow.implicitWidth + 20
                height: 60
                transform: [
                    Scale { xScale: root.navScaleX; yScale: root.navScaleY; origin.x: navShell.width / 2; origin.y: navShell.height / 2 },
                    Translate { x: root.navTranslateX; y: root.navTranslateY }
                ]
                Behavior on x { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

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
                        property bool menuOpen: root.openMenu === modelData.key
                        property bool hovered: root.navHoverIndex === index
                        width: tabContent.implicitWidth + 34
                                height: navRow.height
                                color: "transparent"
                        Row {
                            id: tabContent
                            anchors.centerIn: parent
                            spacing: 3

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.title
                                color: tabItem.isActive ? root.accentInk : root.ink
                                font.pixelSize: 15
                                font.weight: tabItem.isActive ? Font.DemiBold : Font.Medium
                                renderType: Text.NativeRendering
                                Behavior on color { ColorAnimation { duration: 180 } }
                            }
                            Icon {
                                visible: modelData.hasMenu === true
                                anchors.verticalCenter: parent.verticalCenter
                                name: "ic_fluent_chevron_down_20_regular"
                                size: 13
                                color: tabItem.isActive ? root.accentInk : root.inkSoft
                                rotation: tabItem.menuOpen ? 180 : 0
                                Behavior on rotation { NumberAnimation { duration: 280; easing.type: Easing.OutBack } }
                            }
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
            // ---- right side: About / Update (moved from the old sidebar) ----
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 26
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                RestartButton { anchors.verticalCenter: parent.verticalCenter }

                Repeater {
                    model: root.rightPages
                    delegate: Item {
                        id: rightBtn
                        width: 44
                        height: 44
                        property bool active: root.pageKey === modelData.key
                        // 官网 Pill 拖拽物理：按住微放大，拖动时位移 + 各向异性形变，松手弹性回弹
                        property bool dPressed: false
                        property bool dMoved: false
                        property bool dSuppress: false
                        property real dPressX: 0
                        property real dPressY: 0
                        property real dTx: 0
                        property real dTy: 0
                        property real dSx: 1
                        property real dSy: 1
                        transform: [
                            Scale { xScale: rightBtn.dSx; yScale: rightBtn.dSy; origin.x: rightBtn.width / 2; origin.y: rightBtn.height / 2 },
                            Translate { x: rightBtn.dTx; y: rightBtn.dTy }
                        ]
                        Behavior on dTx { enabled: !rightBtn.dPressed; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
                        Behavior on dTy { enabled: !rightBtn.dPressed; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
                        Behavior on dSx { enabled: !rightBtn.dPressed; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
                        Behavior on dSy { enabled: !rightBtn.dPressed; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }

                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            color: rightBtn.active ? root.activeFill : (rightHover.hovered ? root.hoverFill : root.glassFill)
                            border.width: 1
                            border.color: rightBtn.active ? root.activeBorder : root.glassBorder
                            Behavior on color { ColorAnimation { duration: 150 } }
                            layer.enabled: true
                            layer.effect: DropShadow {
                                transparentBorder: true
                                horizontalOffset: 0
                                verticalOffset: 4
                                radius: 14
                                samples: 17
                                color: root.glassDarkMode ? "#44000000" : (root.glassLightMode ? "#222A86A8" : (root.darkMode ? "#44000000" : "#22000000"))
                            }
                        }
                        Icon {
                            anchors.centerIn: parent
                            name: modelData.icon
                            size: 19
                            color: rightBtn.active ? root.accentInk : root.ink
                        }
                        MouseArea {
                            id: rightMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: (mouse) => {
                                rightBtn.dPressed = true
                                rightBtn.dMoved = false
                                rightBtn.dSuppress = false
                                rightBtn.dPressX = mouse.x
                                rightBtn.dPressY = mouse.y
                                rightBtn.dTx = 0; rightBtn.dTy = 0
                                rightBtn.dSx = 1.06; rightBtn.dSy = 1.06
                            }
                            onPositionChanged: (mouse) => {
                                if (!rightBtn.dPressed) return
                                var dx = mouse.x - rightBtn.dPressX
                                var dy = mouse.y - rightBtn.dPressY
                                if (dx * dx + dy * dy > 64) rightBtn.dMoved = true
                                if (rightBtn.dMoved) {
                                    var ax = Math.abs(dx); var ay = Math.abs(dy)
                                    rightBtn.dTx = Math.sign(dx) * 6 * (1 - 1 / (1 + ax / 80))
                                    rightBtn.dTy = Math.sign(dy) * 6 * (1 - 1 / (1 + ay / 80))
                                    rightBtn.dSx = 1 + 0.08 / (1 + ay / 120)
                                    rightBtn.dSy = 1 + 0.08 / (1 + ax / 120)
                                }
                            }
                            onReleased: (mouse) => {
                                var wasDrag = rightBtn.dMoved
                                rightBtn.dPressed = false
                                rightBtn.dTx = 0; rightBtn.dTy = 0; rightBtn.dSx = 1; rightBtn.dSy = 1
                                rightBtn.dSuppress = wasDrag
                            }
                            onCanceled: {
                                rightBtn.dPressed = false
                                rightBtn.dTx = 0; rightBtn.dTy = 0; rightBtn.dSx = 1; rightBtn.dSy = 1
                                rightBtn.dSuppress = false
                            }
                            onClicked: {
                                if (rightBtn.dSuppress) { rightBtn.dSuppress = false; return }
                                root.selectRight(index)
                            }
                        }
                        HoverHandler { id: rightHover }
                        ToolTip {
                            visible: rightHover.hovered
                            delay: 450
                            text: modelData.title
                        }
                    }
                }
            }

            // ---- 全局搜索：左上角圆形图标，点击弹性展开为搜索框 ----
            Item {
                id: searchArea
                x: 26
                anchors.verticalCenter: parent.verticalCenter
                width: root.searchExpanded ? 290 : 44
                height: 44
                z: 8
                // 折叠的搜索按钮同样支持随鼠标拖动形变（展开成输入框后不再形变）
                property bool dPressed: false
                property bool dMoved: false
                property bool dSuppress: false
                property real dPressX: 0
                property real dPressY: 0
                property real dTx: 0
                property real dTy: 0
                property real dSx: 1
                property real dSy: 1
                transform: [
                    Scale { xScale: searchArea.dSx; yScale: searchArea.dSy; origin.x: searchArea.width / 2; origin.y: searchArea.height / 2 },
                    Translate { x: searchArea.dTx; y: searchArea.dTy }
                ]
                Behavior on dTx { enabled: !searchArea.dPressed; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
                Behavior on dTy { enabled: !searchArea.dPressed; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
                Behavior on dSx { enabled: !searchArea.dPressed; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
                Behavior on dSy { enabled: !searchArea.dPressed; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
                Behavior on width {
                    NumberAnimation {
                        duration: root.searchExpanded ? 440 : 220
                        easing.type: root.searchExpanded ? Easing.OutBack : Easing.OutCubic
                        easing.overshoot: 1.3
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: root.searchExpanded ? (root.glassDarkMode ? "#F2142835" : (root.darkMode ? "#FF2C2C2C" : "#F7FFFFFF")) : (searchOpenMouse.containsMouse ? root.hoverFill : root.glassFill)
                    border.width: 1
                    border.color: root.searchExpanded ? root.activeBorder : root.glassBorder
                    clip: true
                    Behavior on color { ColorAnimation { duration: 150 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 13
                        anchors.rightMargin: 10
                        spacing: 6

                        Icon {
                            name: "ic_fluent_search_20_regular"
                            size: 18
                            color: root.searchExpanded ? root.accentInk : root.ink
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: root.searchExpanded
                            TextInput {
                                id: searchInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                color: root.ink
                                selectionColor: root.accent
                                selectedTextColor: "#ffffff"
                                font.pixelSize: 14
                                clip: true
                                selectByMouse: true
                                onTextChanged: {
                                    root.searchQuery = text
                                    root.updateSearchResults()
                                }
                                onAccepted: root.activateFirstSearchResult()
                                Keys.onEscapePressed: root.collapseSearch()
                            }
                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                // 中文输入法拼写(preedit)期间要隐藏占位文字，否则会和候选文字叠在一起
                                visible: searchInput.text.length === 0 && searchInput.preeditText.length === 0
                                text: qsTr("搜索设置项…")
                                color: root.inkSoft
                                font.pixelSize: 14
                                renderType: Text.NativeRendering
                            }
                        }
                        Text {
                            visible: root.searchExpanded && root.searchQuery.length > 0
                            Layout.preferredWidth: 20
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: "×"
                            color: root.inkSoft
                            font.pixelSize: 18
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    searchInput.text = ""
                                    root.searchQuery = ""
                                    root.searchResults = []
                                    searchInput.forceActiveFocus()
                                }
                            }
                        }
                    }
                }

                MouseArea {
                    id: searchOpenMouse
                    anchors.fill: parent
                    enabled: !root.searchExpanded
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: (mouse) => {
                        searchArea.dPressed = true
                        searchArea.dMoved = false
                        searchArea.dSuppress = false
                        searchArea.dPressX = mouse.x
                        searchArea.dPressY = mouse.y
                        searchArea.dTx = 0; searchArea.dTy = 0
                        searchArea.dSx = 1.06; searchArea.dSy = 1.06
                    }
                    onPositionChanged: (mouse) => {
                        if (!searchArea.dPressed) return
                        var dx = mouse.x - searchArea.dPressX
                        var dy = mouse.y - searchArea.dPressY
                        if (dx * dx + dy * dy > 64) searchArea.dMoved = true
                        if (searchArea.dMoved) {
                            var ax = Math.abs(dx); var ay = Math.abs(dy)
                            searchArea.dTx = Math.sign(dx) * 6 * (1 - 1 / (1 + ax / 80))
                            searchArea.dTy = Math.sign(dy) * 6 * (1 - 1 / (1 + ay / 80))
                            searchArea.dSx = 1 + 0.08 / (1 + ay / 120)
                            searchArea.dSy = 1 + 0.08 / (1 + ax / 120)
                        }
                    }
                    onReleased: (mouse) => {
                        var wasDrag = searchArea.dMoved
                        searchArea.dPressed = false
                        searchArea.dTx = 0; searchArea.dTy = 0; searchArea.dSx = 1; searchArea.dSy = 1
                        searchArea.dSuppress = wasDrag
                    }
                    onCanceled: {
                        searchArea.dPressed = false
                        searchArea.dTx = 0; searchArea.dTy = 0; searchArea.dSx = 1; searchArea.dSy = 1
                        searchArea.dSuppress = false
                    }
                    onClicked: {
                        if (searchArea.dSuppress) { searchArea.dSuppress = false; return }
                        root.expandSearch()
                    }
                }

                // 展开成搜索框后：拖左侧搜索图标也能让整个搜索框位移 + 形变（不抢输入框的文字选择）
                MouseArea {
                    id: searchExpandedDrag
                    x: 0
                    y: 0
                    width: 44
                    height: parent.height
                    z: 10
                    visible: root.searchExpanded
                    enabled: root.searchExpanded
                    preventStealing: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.SizeAllCursor
                    onPressed: (mouse) => {
                        searchArea.dPressed = true
                        searchArea.dMoved = false
                        searchArea.dSuppress = false
                        searchArea.dPressX = mouse.x
                        searchArea.dPressY = mouse.y
                        searchArea.dTx = 0; searchArea.dTy = 0
                        searchArea.dSx = 1.06; searchArea.dSy = 1.06
                    }
                    onPositionChanged: (mouse) => {
                        if (!searchArea.dPressed) return
                        var dx = mouse.x - searchArea.dPressX
                        var dy = mouse.y - searchArea.dPressY
                        if (dx * dx + dy * dy > 64) searchArea.dMoved = true
                        if (searchArea.dMoved) {
                            var ax = Math.abs(dx); var ay = Math.abs(dy)
                            searchArea.dTx = Math.sign(dx) * 6 * (1 - 1 / (1 + ax / 80))
                            searchArea.dTy = Math.sign(dy) * 6 * (1 - 1 / (1 + ay / 80))
                            searchArea.dSx = 1 + 0.08 / (1 + ay / 120)
                            searchArea.dSy = 1 + 0.08 / (1 + ax / 120)
                        }
                    }
                    onReleased: (mouse) => {
                        var wasDrag = searchArea.dMoved
                        searchArea.dPressed = false
                        searchArea.dTx = 0; searchArea.dTy = 0; searchArea.dSx = 1; searchArea.dSy = 1
                        searchArea.dSuppress = wasDrag
                        if (!wasDrag) searchInput.forceActiveFocus()
                    }
                    onCanceled: {
                        searchArea.dPressed = false
                        searchArea.dTx = 0; searchArea.dTy = 0; searchArea.dSx = 1; searchArea.dSy = 1
                        searchArea.dSuppress = false
                    }
                }
            }

            // 搜索结果面板（与下拉菜单同样的玻璃样式）
            Item {
                id: searchPanel
                property bool shown: root.searchExpanded && root.searchQuery.trim().length > 0
                x: searchArea.x
                y: searchArea.y + searchArea.height + 10
                width: 430
                height: root.searchResults.length === 0 ? 54 : Math.min(8 * 48 + 7 * 2 + 16, root.searchResults.length * 48 + Math.max(0, root.searchResults.length - 1) * 2 + 16)
                visible: opacity > 0.01
                opacity: shown ? 1 : 0
                scale: shown ? 1.0 : 0.88
                z: 60
                Behavior on opacity { NumberAnimation { duration: shown ? 130 : 150 } }
                Behavior on scale {
                    NumberAnimation {
                        duration: searchPanel.shown ? 420 : 140
                        easing.type: searchPanel.shown ? Easing.OutBack : Easing.OutCubic
                        easing.overshoot: 1.4
                    }
                }
                Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                // 柔和的环境阴影（放在玻璃后面）
                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 10
                    anchors.leftMargin: 3
                    anchors.rightMargin: 3
                    anchors.bottomMargin: -6
                    radius: 22
                    color: root.darkMode ? "#55000000" : "#33143B52"
                    layer.enabled: true
                    layer.effect: FastBlur { radius: 26; transparentBorder: true }
                }

                // 现成开源液态玻璃材质（shayann07/liquidglass · Apache-2.0）
                // 折射面板背后真正的主内容页（contentCard），不再用手绘假高光
                GlassSurface {
                    id: searchGlass
                    anchors.fill: parent
                    backdrop: contentCard
                    backdropColor: root.darkMode ? "#202020" : "#FFFFFF"
                    radius: 22
                    dark: root.darkMode
                    tintAmount: root.darkMode ? 26 : 48
                    materialize: 1
                    followsMovement: true
                    light: Qt.point(0, -1)
                    Rectangle {
                        anchors.fill: parent
                        radius: 22
                        color: "transparent"
                        border.width: 1
                        border.color: root.darkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0.18, 0.24, 0.28, 0.16)
                    }
                }

                ListView {
                    id: searchResultsList
                    x: 8
                    y: 8
                    width: parent.width - 16
                    height: parent.height - 16
                    clip: true
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height
                    model: root.searchResults
                    ScrollBar.vertical: ScrollBar {
                        id: searchResultsScrollBar
                        policy: ScrollBar.AsNeeded
                    }
                    onCountChanged: positionViewAtBeginning()

                    delegate: Item {
                        id: searchRow
                        width: searchResultsList.width
                        height: 48
                        scale: rowClick.pressed ? 0.97 : 1.0
                        Behavior on scale {
                            NumberAnimation {
                                duration: rowClick.pressed ? 90 : 420
                                easing.type: rowClick.pressed ? Easing.OutCubic : Easing.OutElastic
                                easing.amplitude: 0.9
                                easing.period: 0.5
                            }
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: rowHover.hovered ? (root.darkMode ? Qt.rgba(1, 1, 1, 0.0837) : "#EAF7FD") : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }
                        Column {
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text {
                                width: parent.width
                                text: modelData.title
                                color: root.ink
                                font.pixelSize: 14
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                renderType: Text.NativeRendering
                            }
                            Text {
                                width: parent.width
                                text: modelData.sub
                                color: root.inkSoft
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                renderType: Text.NativeRendering
                            }
                        }
                        HoverHandler { id: rowHover }
                        MouseArea {
                            id: rowClick
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openSearchResult(modelData)
                        }
                    }
                }

                Text {
                    visible: root.searchResults.length === 0
                    x: 8
                    y: 8
                    width: parent.width - 16
                    height: 38
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: root.searchNoMatchText
                    color: root.inkSoft
                    font.pixelSize: 13
                    renderType: Text.NativeRendering
                }
            }
        }

        // ---- main glass content panel ----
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

            // 折射源底：给内容卡片铺一层与窗口背景相同的不透明渐变。
            // GlassSurface 的 ShaderEffectSource 只会截取 contentCard 自己；
            // 如果卡片本身是半透明色，截出来的画面 alpha 很低，shader 会把它当白色 → 看起来像一块死白，不是折射。
            Rectangle {
                anchors.fill: parent
                z: -1
                radius: parent.radius
                gradient: Gradient {
                    GradientStop { position: 0.0; color: root.glassDarkMode ? "#0A1A26" : (root.glassLightMode ? "#F9FDFF" : (root.darkMode ? "#202020" : "#FFFFFF")) }
                    GradientStop { position: 0.45; color: root.glassDarkMode ? "#0C2433" : (root.glassLightMode ? "#E7F6FD" : (root.darkMode ? "#202020" : "#FFFFFF")) }
                    GradientStop { position: 1.0; color: root.glassDarkMode ? "#07141E" : (root.glassLightMode ? "#DDF1FB" : (root.darkMode ? "#202020" : "#FFFFFF")) }
                }
            }

            Rectangle {
                // soft sheen at the top of the glass sheet（仅浅色官网风；深色保持原版黑色卡片）
                visible: !root.darkMode
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 120
                radius: parent.radius
                gradient: Gradient {
                    GradientStop { position: 0.0; color: root.darkMode ? Qt.rgba(1,1,1,0.075) : Qt.rgba(1,1,1,0.60) }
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
                    }
                }
            }
        }

        // ---- dropdown menu (like the website's language menu) ----
        Item {
            id: dropdown
            property bool shown: root.openMenu !== ""
            property string lastKey: ""
            property string modelKey: root.openMenu !== "" ? root.openMenu : lastKey
            width: 280
            height: menuColumn.height + 16
            visible: shown || opacity > 0.01
            opacity: shown ? 1 : 0
            x: 0
            y: navShellMapping.y + 10 + (shown ? 0 : -8)
            z: 50
            scale: shown ? 1.0 : 0.84
            transformOrigin: Item.Top
            Behavior on opacity { NumberAnimation { duration: dropdown.shown ? 130 : 170 } }
            Behavior on scale {
                NumberAnimation {
                    duration: dropdown.shown ? 480 : 150
                    easing.type: dropdown.shown ? Easing.OutElastic : Easing.OutCubic
                    easing.amplitude: 0.9
                    easing.period: 0.5
                }
            }
            Behavior on y { NumberAnimation { duration: dropdown.shown ? 420 : 150; easing.type: dropdown.shown ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 1.5 } }

            onShownChanged: {
                if (shown) { lastKey = root.openMenu; Qt.callLater(root.updateMenuAnchor) }
            }

            // 柔和的环境阴影（放在玻璃后面）
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 10
                anchors.leftMargin: 3
                anchors.rightMargin: 3
                anchors.bottomMargin: -6
                radius: 22
                color: root.darkMode ? "#55000000" : "#33143B52"
                layer.enabled: true
                layer.effect: FastBlur { radius: 26; transparentBorder: true }
            }

            // 现成开源液态玻璃材质（shayann07/liquidglass · Apache-2.0）
            // 折射面板背后真正的主内容页（contentCard），不再用手绘假高光
            GlassSurface {
                id: dropdownGlass
                anchors.fill: parent
                backdrop: contentCard
                backdropColor: root.darkMode ? "#202020" : "#FFFFFF"
                radius: 22
                dark: root.darkMode
                tintAmount: root.darkMode ? 26 : 48
                materialize: 1
                followsMovement: true
                light: Qt.point(0, -1)
                Rectangle {
                    anchors.fill: parent
                    radius: 22
                    color: "transparent"
                    border.width: 1
                    border.color: root.darkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0.18, 0.24, 0.28, 0.16)
                }
            }

            Column {
                id: menuColumn
                x: 8
                y: 8
                width: parent.width - 16
                spacing: 2
                property var rows: root.menuModel(dropdown.modelKey)
                height: menuHeight
                property real menuHeight: {
                    var n = rows.length
                    var total = 0
                    for (var i = 0; i < n; i++) total += rows[i].separator === true ? 13 : 46
                    return total + Math.max(0, n - 1) * 2
                }

                Repeater {
                    id: menuRepeater
                    model: menuColumn.rows
                    delegate: Item {
                        id: menuRow
                        readonly property bool isSeparator: modelData.separator === true
                        width: menuColumn.width
                        height: isSeparator ? 13 : 46
                        property bool active: !isSeparator && String(modelData.source) === root.pageSource
                        scale: (rowMouse.pressed && !isSeparator) ? 0.95 : 1.0
                        Behavior on scale {
                            NumberAnimation {
                                duration: rowMouse.pressed ? 90 : 420
                                easing.type: rowMouse.pressed ? Easing.OutCubic : Easing.OutElastic
                                easing.amplitude: 0.9
                                easing.period: 0.5
                            }
                        }

                        Rectangle {
                            visible: !menuRow.isSeparator
                            anchors.fill: parent
                            radius: 15
                            color: menuRow.active
                                ? (root.darkMode ? Qt.rgba(1, 1, 1, 0.0837) : "#EAF7FD")
                                : (rowHover.hovered ? (root.darkMode ? Qt.rgba(1, 1, 1, 0.09) : "#F1F9FD") : "transparent")
                            Behavior on color { ColorAnimation { duration: 130 } }
                        }
                        Text {
                            visible: !menuRow.isSeparator
                            anchors.left: parent.left
                            anchors.leftMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.title
                            color: menuRow.active ? root.accentInk : root.ink
                            font.pixelSize: 15
                            font.weight: menuRow.active ? Font.DemiBold : Font.Medium
                            elide: Text.ElideRight
                            width: parent.width - 62
                            renderType: Text.NativeRendering
                        }
                        Text {
                            visible: menuRow.active
                            anchors.right: parent.right
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            text: "✓"
                            color: root.accentInk
                            font.pixelSize: 15
                            font.bold: true
                            renderType: Text.NativeRendering
                        }
                        Rectangle {
                            visible: menuRow.isSeparator
                            anchors.centerIn: parent
                            width: parent.width - 16
                            height: 1
                            color: root.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.18, 0.24, 0.28, 0.16)
                        }
                        HoverHandler { id: rowHover; enabled: !menuRow.isSeparator }
                        MouseArea {
                            id: rowMouse
                            visible: !menuRow.isSeparator
                            enabled: !menuRow.isSeparator
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.action === "openPlaza") {
                                    root.openMenu = ""
                                    WindowManager.openPlaza()
                                    return
                                }
                                if (modelData.action === "pluginsPage") {
                                    root.openPluginsSettingsPage()
                                    return
                                }
                                root.selectSub(modelData, root.openMenu)
                            }
                        }
                    }
                }

                Text {
                    visible: menuRepeater.count === 0
                    width: parent.width
                    height: 40
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("No settings pages yet")
                    color: root.inkSoft
                    font.pixelSize: 13
                }
            }
        }

        // keeps the dropdown anchored below its tab
        Item {
            id: navShellMapping
            visible: false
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
    }

    function updateMenuAnchor() {
        var key = root.openMenu !== "" ? root.openMenu : dropdown.lastKey
        for (var i = 0; i < root.tabs.length; i++) {
            if (root.tabs[i].key === key) {
                var it = tabsRepeater.itemAt(i)
                if (!it) { Qt.callLater(root.updateMenuAnchor); return }
                var p = it.mapToItem(stage, 0, 0)
                var wx = p.x + it.width / 2 - dropdown.width / 2
                wx = Math.max(16, Math.min(root.width - dropdown.width - 16, wx))
                dropdown.x = wx
                navShellMapping.y = navShell.mapToItem(stage, 0, navShell.height).y + 8
                return
            }
        }
    }

    Component.onCompleted: {
        if (AppCentral.safeMode) floatLayer.createCustom(safeModeNoticeComponent)
        pageLoader.setSource(root.tabs[0].source, {})
        Qt.callLater(root.syncHighlight)
    }
}
