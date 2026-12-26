import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import RinUI
import ClassWidgets.Components
import "LiquidGlass"
import Qt.labs.settings as QtSettings


// Liquid Glass · website-style Schedule Editor shell
// @liquidglass-host-patch 0.3.0
FluentWindowBase {
    id: settingsWindow
    readonly property string liquidGlassSpecialMode: liquidGlassUiMode.specialMode
    readonly property bool glassLightMode: !darkMode && liquidGlassSpecialMode === "glass_light"
    readonly property bool glassDarkMode: darkMode && liquidGlassSpecialMode === "glass_dark"
    icon: PathManager.assets("images/icons/cw2_editor.png")
    title: qsTr("Schedule Editor") + " - " + AppCentral.scheduleEditor.filename + (AppCentral.scheduleEditor.dirty ? " *" : "")
    width: Math.max(Screen.width * 0.6, 800)
    height: Math.max(Screen.height * 0.7, 700)
    minimumWidth: 600
    minimumHeight: 640
    titleEnabled: false
    titleBarHeight: Theme.currentTheme.appearance.windowTitleBarHeight
    // visible: true
    // navigationView.navMinimumExpandWidth: Screen.width
    // navigationView.navigationBar.collapsed: true

    // 首次打开时禁用初始高亮动画，避免从 x=0 滑入造成左右晃动
    property bool navReady: false
    property bool notHint: false
    property bool hintVisible: false
    // ---- 官网同款液态玻璃 Pill：按压光晕 + 拖动整体位移/各向异性形变 ----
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


    onClosing: function(event) {
        event.accepted = false
        if (AppCentral.scheduleEditor.dirty) {
            saveTipDialog.open()
        } else {
            WindowManager.closeEditor()
        }
    }

    titleBarArea: RowLayout {
        anchors.fill: parent
        spacing: 24

        Shortcut {
            sequence: "Ctrl+S"
            onActivated: {
                let result = AppCentral.scheduleManager.save()
                if (result) {
                    AppCentral.scheduleEditor.markSaved()
                    floatLayer.createInfoBar({
                        title: qsTr("Saved"),
                        severity: Severity.Success,
                        text: qsTr("Schedule saved successfully")
                    })
                } else {
                    floatLayer.createInfoBar({
                        title: qsTr("Save Failed"),
                        severity: Severity.Error,
                        text: qsTr("Failed to save schedule, see log for details")
                    })
                }
            }
        }

        ToolButton {
            flat: true
            Layout.alignment: Qt.AlignRight
            icon.name: "ic_fluent_save_20_regular"
            size: 18
            enabled: !AppCentral.scheduleManager.isReadonly()

            ToolTip {
                text: qsTr("Save Changes")
                visible: parent.hovered
            }

            onClicked: {
                let result = AppCentral.scheduleManager.save()
                if (result) {
                    AppCentral.scheduleEditor.markSaved()
                    floatLayer.createInfoBar({
                        title: qsTr("Saved"),
                        severity: Severity.Success,
                        text: qsTr("Schedule saved successfully")
                    })
                } else {
                    floatLayer.createInfoBar({
                        title: qsTr("Save Failed"),
                        severity: Severity.Error,
                        text: qsTr("Failed to save schedule, see log for details")
                    })
                }
            }
        }
    }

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
        { key: "home", title: qsTr("Home"), source: PathManager.qml("pages/editor/Home.qml") },
        { key: "timeline", title: qsTr("Timeline"), source: PathManager.qml("pages/editor/Timeline.qml") },
        { key: "schedule", title: qsTr("Schedule"), source: PathManager.qml("pages/editor/Schedule.qml") },
        { key: "subjects", title: qsTr("Subjects"), source: PathManager.qml("pages/editor/Subjects.qml") },
        { key: "settings", title: qsTr("Settings"), source: PathManager.qml("pages/editor/Settings.qml") }
    ]
    property string pageKey: "home"
    property string pageSource: tabs[0].source
    property int activeTabIndex: {
        for (var i = 0; i < tabs.length; i++) {
            if (tabs[i].key === pageKey) return i
        }
        return -1
    }

    function selectTab(i) {
        var t = tabs[i]
        if (!t) return
        rootPageKeyChange(t)
    }
    function rootPageKeyChange(t) {
        settingsWindow.pageKey = t.key
        if (pageLoader.item && settingsWindow.pageSource === t.source) {
            settingsWindow.syncHighlight()
            return
        }
        pageLoader.setSource(t.source, {})
        settingsWindow.pageSource = t.source
        settingsWindow.syncHighlight()
    }
    function syncHighlight() {
        if (settingsWindow.activeTabIndex < 0) {
            navHighlight.visible = false
            return
        }
        var it = tabsRepeater.itemAt(settingsWindow.activeTabIndex)
        if (!it) { Qt.callLater(settingsWindow.syncHighlight); return }
        navHighlight.visible = true
        navHighlight.x = navRow.x + it.x - 9
        navHighlight.width = it.width + 18
        if (!settingsWindow.navReady)
            Qt.callLater(function() { settingsWindow.navReady = true })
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
        settingsWindow.navPressed = true
        settingsWindow.navPillDragging = false
        settingsWindow.navDragMoved = false
        settingsWindow.navLongPressReady = false
        settingsWindow.navDragActive = false
        settingsWindow.navSuppressClick = false
        navLongPressTimer.restart()
        var p = settingsWindow.navPointerScene(mx, my)
        settingsWindow.navPressGlobalX = p.x
        settingsWindow.navPressGlobalY = p.y
        settingsWindow.navTranslateX = 0
        settingsWindow.navTranslateY = 0
        settingsWindow.navScaleX = settingsWindow.navPressScale
        settingsWindow.navScaleY = settingsWindow.navPressScale
        settingsWindow.navPressIndex = settingsWindow.navIndexAt(mx)
        settingsWindow.navHoverIndex = settingsWindow.navPressIndex
    }
    function updateNavPill(mx, my) {
        if (!settingsWindow.navPressed) return
        if (!settingsWindow.navLongPressReady) return
        var p = settingsWindow.navPointerScene(mx, my)
        var dx = p.x - settingsWindow.navPressGlobalX
        var dy = p.y - settingsWindow.navPressGlobalY
        if (dx * dx + dy * dy > 64) {
            if (!settingsWindow.navPillDragging) settingsWindow.navPillDragging = true
            settingsWindow.navDragMoved = true
        }
        if (settingsWindow.navDragMoved) {
            var ax = Math.abs(dx)
            var ay = Math.abs(dy)
            settingsWindow.navTranslateX = Math.sign(dx) * 6 * (1 - 1 / (1 + ax / 80))
            settingsWindow.navTranslateY = Math.sign(dy) * 6 * (1 - 1 / (1 + ay / 80))
            settingsWindow.navScaleX = 1 + settingsWindow.navDragStretch / (1 + ay / 120)
            settingsWindow.navScaleY = 1 + settingsWindow.navDragStretch / (1 + ax / 120)
            // 框选框跟随指针在标签间滑动，松手吸附到最近项
            var first = settingsWindow.navEntryCenterX(0)
            var last = settingsWindow.navEntryCenterX(settingsWindow.tabs.length - 1)
            var clamped = Math.max(first, Math.min(last, mx))
            var idx = settingsWindow.nearestNavEntryX(clamped)
            var it = tabsRepeater.itemAt(idx)
            settingsWindow.navDragActive = true
            settingsWindow.navDragIndex = idx
            settingsWindow.navDragX = clamped
            settingsWindow.navHoverIndex = idx
            navHighlight.visible = true
            navHighlight.width = (it ? it.width : 80) + 18
            navHighlight.height = 56
            navHighlight.x = clamped - navHighlight.width / 2
        }
    }
    function releaseNavPill(mx, my) {
        if (!settingsWindow.navPressed) return
        navLongPressTimer.stop()
        var wasDrag = settingsWindow.navDragMoved
        var idx = settingsWindow.navIndexAt(mx)
        var target = settingsWindow.navDragIndex
        settingsWindow.navPressed = false
        settingsWindow.navPillDragging = false
        settingsWindow.navLongPressReady = false
        settingsWindow.navDragActive = false
        settingsWindow.navTranslateX = 0
        settingsWindow.navTranslateY = 0
        settingsWindow.navScaleX = 1
        settingsWindow.navScaleY = 1
        settingsWindow.navDragMoved = false
        settingsWindow.navHoverIndex = idx
        if (wasDrag) {
            settingsWindow.navSuppressClick = true
            navSuppressTimer.restart()
            if (target >= 0) settingsWindow.selectTab(target, true)
            settingsWindow.syncHighlight()
            return
        }
        var clicked = settingsWindow.navPressIndex >= 0 ? settingsWindow.navPressIndex : idx
        if (clicked >= 0) settingsWindow.selectTab(clicked)
    }
    function cancelNavPill() {
        navLongPressTimer.stop()
        if (!settingsWindow.navPressed) return
        settingsWindow.navPressed = false
        settingsWindow.navPillDragging = false
        settingsWindow.navLongPressReady = false
        settingsWindow.navDragMoved = false
        settingsWindow.navDragActive = false
        settingsWindow.navTranslateX = 0
        settingsWindow.navTranslateY = 0
        settingsWindow.navScaleX = 1
        settingsWindow.navScaleY = 1
        settingsWindow.navSuppressClick = true
        navSuppressTimer.restart()
        settingsWindow.syncHighlight()
    }
    onActiveTabIndexChanged: Qt.callLater(settingsWindow.syncHighlight)
    onWidthChanged: Qt.callLater(settingsWindow.syncHighlight)

    background: Item {
        id: windowBackdrop
        anchors.fill: parent
        Rectangle {
            anchors.fill: parent
            radius: Theme.currentTheme.appearance.windowRadius
            gradient: Gradient {
                GradientStop { position: 0.0; color: settingsWindow.glassDarkMode ? "#0A1A26" : (settingsWindow.glassLightMode ? "#F9FDFF" : (settingsWindow.darkMode ? "#202020" : "#FFFFFF")) }
                GradientStop { position: 0.45; color: settingsWindow.glassDarkMode ? "#0C2433" : (settingsWindow.glassLightMode ? "#E7F6FD" : (settingsWindow.darkMode ? "#202020" : "#FFFFFF")) }
                GradientStop { position: 1.0; color: settingsWindow.glassDarkMode ? "#07141E" : (settingsWindow.glassLightMode ? "#DDF1FB" : (settingsWindow.darkMode ? "#202020" : "#FFFFFF")) }
            }
        }
        Canvas {
            id: editorSky
            anchors.fill: parent
            property bool dark: settingsWindow.darkMode
            property bool glassDark: settingsWindow.glassDarkMode
            property bool glassLight: settingsWindow.glassLightMode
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

    Dialog {
        id: saveTipDialog
        implicitWidth: Math.min(
            Math.max(Utils.dialogMinimumWidth, Math.min(implicitContentWidth + 48, Utils.dialogMaximumWidth)),
            Math.max(0, (Overlay.overlay ? Overlay.overlay.width : settingsWindow.width) - 16)
        )
        implicitHeight: Math.min(
            implicitContentHeight + topPadding + bottomPadding + (footer ? footer.implicitHeight : 0),
            Math.max(0, (Overlay.overlay ? Overlay.overlay.height : settingsWindow.height) - 16)
        )
        title: qsTr("Save changes to the timetable")
        modal: true
        Text {
            Layout.fillWidth: true
            text: qsTr("Do you want to save the changes to \"%1\"?").arg(AppCentral.scheduleEditor.filename)
        }
        standardButtons: Dialog.Save | Dialog.Discard | Dialog.Cancel

        onAccepted: {
            let result = AppCentral.scheduleManager.save()
            if (result) {
                AppCentral.scheduleEditor.markSaved()
                WindowManager.closeEditor()
            } else {
                floatLayer.createInfoBar({
                    title: qsTr("Save Failed"),
                    severity: Severity.Error,
                    text: qsTr("Failed to save schedule, see log for details")
                })
            }
        }
        onDiscarded: {
            AppCentral.scheduleManager.reload()
            WindowManager.closeEditor()
        }
        onRejected: {
            close()
        }
    }



        // resources (InfoBar component / scheduleEditor connections / watermark)
    Component {
        id: saveHint
        InfoBar {
            timeout: -1
            position: Position.BottomRight
            severity: Severity.Warning
            closable: false
            title: qsTr("Unsaved Changes")
            text: qsTr(
                "Don\'t forget to save your changes before closing the editor or switching schedule. " +
                "You can click the save button in the title bar."
            )
            customContent: [
                Button {
                    text: qsTr("OK")
                    onClicked: {
                        notHint = true
                        close()
                    }
                }
            ]
        }
    }

    Connections {
        target: AppCentral.scheduleEditor
        function onUpdated() {
            if (!notHint && !hintVisible && settingsWindow.visible) {
                floatLayer.createCustom(saveHint)
                hintVisible = true
            }
        }
    }

    // 测试水印
    Watermark {
        anchors.centerIn: parent
    }

        NumberAnimation { id: pageFade; target: null; property: "opacity"; from: 0; to: 1; duration: 200; easing.type: Easing.OutCubic }
        Timer { id: navLongPressTimer; interval: 200; repeat: false; onTriggered: settingsWindow.navLongPressReady = true }
        Timer { id: navSuppressTimer; interval: 350; repeat: false; onTriggered: settingsWindow.navSuppressClick = false }

        Item {
            id: topBar
            x: 0
            y: 0
            width: parent.width
            height: 88
            z: 5

            Item {
                id: navShell
                x: (parent.width - width) / 2
                y: (parent.height - height) / 2
                width: navRow.implicitWidth + 20
                height: 60
                transform: [
                    Scale { xScale: settingsWindow.navScaleX; yScale: settingsWindow.navScaleY; origin.x: navShell.width / 2; origin.y: navShell.height / 2 },
                    Translate { x: settingsWindow.navTranslateX; y: settingsWindow.navTranslateY }
                ]

                // 现成的开源液态玻璃材质：shayann07/liquidglass 的 Qt Quick 移植（Apache-2.0）
                // GlassSurface 实时折射其后的窗口背景，不再手绘任何鼠标光晕。
                GlassSurface {
                    id: navGlass
                    anchors.fill: parent
                    backdrop: windowBackdrop
                    radius: height / 2
                    dark: settingsWindow.darkMode
                    tintAmount: settingsWindow.darkMode ? 24 : 52
                    materialize: 1
                    followsMovement: true
                    light: Qt.point(0, -1)

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: "transparent"
                        border.width: 1
                        border.color: settingsWindow.glassBorder
                        z: 3
                    }

                    Rectangle {
                        id: navHighlight
                        y: (navGlass.height - height) / 2
                        height: 56
                        radius: 28
                        visible: false
                        color: settingsWindow.darkMode && !settingsWindow.glassDarkMode ? Qt.rgba(1, 1, 1, 0.135) : settingsWindow.activeFill
                        border.width: 1
                        border.color: settingsWindow.darkMode && !settingsWindow.glassDarkMode ? Qt.rgba(1, 1, 1, 0.22) : settingsWindow.activeBorder
                        opacity: 0.98
                        z: 4
                        Behavior on x { enabled: settingsWindow.navReady && !settingsWindow.navDragActive; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                        Behavior on width { enabled: settingsWindow.navReady && !settingsWindow.navDragActive; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                    }

                    Row {
                        id: navRow
                        anchors.centerIn: parent
                        spacing: 10
                        height: 52
                        z: 5

                        Repeater {
                            id: tabsRepeater
                            model: settingsWindow.tabs
                            delegate: Rectangle {
                                id: tabItem
                        property bool isActive: settingsWindow.pageKey === modelData.key
                        property bool hovered: settingsWindow.navHoverIndex === index
                        width: tabLabel.implicitWidth + 40
                                height: navRow.height
                                color: "transparent"
                        Text {
                            id: tabLabel
                            anchors.centerIn: parent
                            text: modelData.title
                            color: tabItem.isActive ? settingsWindow.accentInk : settingsWindow.ink
                            font.pixelSize: 15
                            font.weight: tabItem.isActive ? Font.DemiBold : Font.Medium
                            renderType: Text.NativeRendering
                            Behavior on color { ColorAnimation { duration: 180 } }
                        }
                                Component.onCompleted: Qt.callLater(settingsWindow.syncHighlight)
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
                        onPressed: (mouse) => settingsWindow.beginNavPill(mouse.x, mouse.y)
                        onPositionChanged: (mouse) => {
                            if (settingsWindow.navPressed) settingsWindow.updateNavPill(mouse.x, mouse.y)
                            else settingsWindow.navHoverIndex = settingsWindow.navIndexAt(mouse.x)
                        }
                        onReleased: (mouse) => settingsWindow.releaseNavPill(mouse.x, mouse.y)
                        onCanceled: settingsWindow.cancelNavPill()
                        onExited: {
                            if (!settingsWindow.navPressed) settingsWindow.navHoverIndex = -1
                        }
                        onClicked: {
                            if (settingsWindow.navSuppressClick) {
                                settingsWindow.navSuppressClick = false
                                return
                            }
                        }
                    }
                }
            }
            // document name (left of pill, subtle)
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 30
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(300, parent.width * 0.25)
                text: AppCentral.scheduleEditor.filename
                color: settingsWindow.inkSoft
                font.pixelSize: 13
                elide: Text.ElideMiddle
                renderType: Text.NativeRendering
            }
        }

        Rectangle {
            id: contentShadow
            anchors.fill: contentCard
            anchors.topMargin: 16
            anchors.bottomMargin: -4
            radius: contentCard.radius
            color: settingsWindow.glassDarkMode ? "#66000000" : (settingsWindow.glassLightMode ? "#33126B92" : (settingsWindow.darkMode ? "#66000000" : "#22000000"))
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
            color: settingsWindow.glassDarkMode ? Qt.rgba(1, 1, 1, 0.052) : (settingsWindow.glassLightMode ? Qt.rgba(1, 1, 1, 0.46) : (settingsWindow.darkMode ? Qt.rgba(1, 1, 1, 0.0512) : Qt.rgba(1, 1, 1, 0.78)))
            border.width: 1
            border.color: settingsWindow.glassDarkMode ? Qt.rgba(1, 1, 1, 0.12) : (settingsWindow.glassLightMode ? Qt.rgba(1, 1, 1, 0.90) : (settingsWindow.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.18, 0.24, 0.28, 0.12)))
            clip: true
            z: 2

            Rectangle {
                visible: !settingsWindow.darkMode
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
                    }
                }
            }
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
            onTriggered: {}
        }
    }

    Component.onCompleted: {
        pageLoader.setSource(settingsWindow.tabs[0].source, {})
        Qt.callLater(settingsWindow.syncHighlight)
    }
}
