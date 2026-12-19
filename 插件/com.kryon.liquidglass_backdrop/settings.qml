import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import RinUI
import ClassWidgets.Plugins

// 液态玻璃主题设置页。
// 设置由插件后端持久化（data/configs/plugins/com.kryon.liquidglass_backdrop/settings.json），
// 主题 QML 通过 LiquidGlassSettings 上下文属性实时读取，改完立即生效，无需重启。
PluginPage {
    id: page
    pluginId: "com.kryon.liquidglass_backdrop"
    title: "液态玻璃主题设置"
    header: Item {
        height: page.title !== "" ? 36 + 44 : 0
        RowLayout {
            width: Math.min(page.width - page.horizontalPadding * 2, page.wrapperWidth)
            anchors.horizontalCenter: parent.horizontalCenter
            height: parent.height
            spacing: 8
            Text {
                text: "液态玻璃主题设置"
                typography: Typography.Title
                Layout.alignment: Qt.AlignLeft | Qt.AlignBottom
            }
            InfoBadge {
                Layout.alignment: Qt.AlignLeft | Qt.AlignBottom
                Layout.bottomMargin: 8
                text: "Beta"
                solid: false
                severity: Severity.Warning
            }
            Item { Layout.fillWidth: true }
        }
    }

    property bool syncing: false
    property bool ready: false

    property string qualityValue: "auto"
    property real depthValue: 0.5
    property real frostValue: 0.3
    property real whitenValue: -1.0
    property bool whitenAuto: true
    property bool liveValue: true
    property int liveFpsValue: 30
    property string aaValue: "standard"
    property bool shadowValue: false

    // 官网风设置页补丁 / 主题文件 集成状态
    property string patchLabel: "检测中…"
    property string patchDetail: ""
    property bool patchCanApply: false
    property bool patchCanRestore: false
    property bool patchAppliedThisSession: false
    property string themeLabel: "检测中…"
    property string themeDetail: ""
    property bool themeInstalled: false
    property bool themeActive: false
    property string integrationMessage: ""

    Component.onCompleted: { reload(); reloadIntegration() }
    onBackendChanged: { if (backend) { reload(); reloadIntegration() } }

    function reloadIntegration() {
        if (!backend)
            return
        try {
            var info = JSON.parse(backend.integrationJson())
            var p = info.patch || ({})
            var th = info.theme || ({})
            patchLabel = p.label || "未知状态"
            patchDetail = p.detail || ""
            patchCanApply = p.can_apply === true
            patchCanRestore = p.can_restore === true
            patchAppliedThisSession = p.applied_this_session === true
            themeLabel = th.label || "未知状态"
            themeDetail = th.detail || ""
            themeInstalled = th.status === "installed"
            themeActive = th.active === true
            integrationMessage = info.message || ""
        } catch (e) {
            integrationMessage = "检测状态失败：" + e
        }
    }

    function doApplyPatch() {
        if (!backend)
            return
        backend.applyHostPatch()
        reloadIntegration()
    }

    function doRestorePatch() {
        if (!backend)
            return
        backend.restoreHostPatch()
        reloadIntegration()
    }

    function doInstallTheme() {
        if (!backend)
            return
        backend.installThemeFiles()
        reloadIntegration()
    }

    function doActivateTheme() {
        if (!backend)
            return
        backend.activateLiquidGlass()
        reloadIntegration()
    }

    function doRestart() {
        if (!backend)
            return
        backend.restartHost()
    }

    function reload() {
        if (!backend)
            return
        syncing = true
        var cfg = {}
        try {
            cfg = JSON.parse(backend.getJson())
        } catch (e) {
        }
        qualityValue = cfg.quality || "auto"
        depthValue = cfg.depth !== undefined ? cfg.depth : 0.5
        frostValue = cfg.frost !== undefined ? cfg.frost : 0.3
        whitenValue = cfg.whiten !== undefined ? cfg.whiten : -1.0
        whitenAuto = whitenValue < 0
        liveValue = cfg.live !== false
        liveFpsValue = cfg.liveFps !== undefined ? cfg.liveFps : 30
        aaValue = cfg.aa || "standard"
        shadowValue = cfg.shadow === true
        syncing = false
        ready = true
    }

    function push() {
        if (syncing || !backend)
            return
        backend.applyJson(JSON.stringify({
            "quality": qualityValue,
            "depth": depthValue,
            "frost": frostValue,
            "whiten": whitenAuto ? -1 : whitenValue,
            "live": liveValue,
            "liveFps": liveFpsValue,
            "aa": aaValue,
            "shadow": shadowValue
        }))
    }

    function resetAll() {
        if (!backend)
            return
        backend.resetDefaults()
        reload()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 24
        spacing: 16

        // ================= 官网风设置窗口（宿主补丁）状态 =================
        SettingCard {
            Layout.fillWidth: true
            title: "官网风设置窗口补丁  ·  " + page.patchLabel
            description: page.patchDetail
            icon.name: "ic_fluent_window_dev_tools_20_regular"

            RowLayout {
                spacing: 8

                Button {
                    visible: page.patchAppliedThisSession
                    text: "立即重启 CW2"
                    highlighted: true
                    icon.name: "ic_fluent_arrow_counterclockwise_20_regular"
                    onClicked: page.doRestart()
                }
                Button {
                    visible: !page.patchAppliedThisSession && page.patchCanApply
                    text: "应用 / 更新补丁"
                    highlighted: true
                    icon.name: "ic_fluent_checkmark_circle_20_regular"
                    onClicked: page.doApplyPatch()
                }
                Button {
                    visible: page.patchCanRestore
                    text: "恢复官方设置页"
                    icon.name: "ic_fluent_arrow_undo_20_regular"
                    onClicked: page.doRestorePatch()
                }
                ToolButton {
                    icon.name: "ic_fluent_arrow_sync_20_regular"
                    onClicked: page.reloadIntegration()
                    ToolTip {
                        text: "重新检测补丁状态"
                        visible: parent.hovered
                    }
                }
            }
        }

        // ================= 内置液态玻璃主题文件状态 =================
        SettingCard {
            Layout.fillWidth: true
            title: "液态玻璃主题文件  ·  " + page.themeLabel
            description: page.themeDetail
            icon.name: "ic_fluent_color_20_regular"

            RowLayout {
                spacing: 8
                Button {
                    text: page.themeInstalled ? "修复 / 重装主题文件" : "安装主题文件"
                    icon.name: "ic_fluent_arrow_download_20_regular"
                    onClicked: page.doInstallTheme()
                }
                Button {
                    visible: !page.themeActive
                    text: "启用液态玻璃主题"
                    highlighted: true
                    icon.name: "ic_fluent_paint_brush_20_regular"
                    onClicked: page.doActivateTheme()
                }
                Text {
                    visible: page.themeActive
                    text: "当前主题：Liquid Glass 液态玻璃"
                    color: Colors.proxy.textSecondaryColor
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: page.integrationMessage.length > 0
            text: page.integrationMessage
            color: Colors.proxy.textSecondaryColor
            wrapMode: Text.Wrap
            font.pixelSize: 13
            Layout.leftMargin: 6
            Layout.topMargin: 2
            Layout.bottomMargin: 2
        }

        SettingCard {
            Layout.fillWidth: true
            title: "画质档位"
            description: "自动 = 启动时采样帧耗时自动选档（软件渲染直接最低档）；也可以手动锁定档位。"
            icon.name: "ic_fluent_gauge_20_regular"

            ComboBox {
                Layout.preferredWidth: 200
                textRole: "text"
                valueRole: "value"
                model: [
                    { text: "自动", value: "auto" },
                    { text: "低（无着色器）", value: "low" },
                    { text: "中（折射 + 高光）", value: "medium" },
                    { text: "高（折射 + 色散 + 磨砂）", value: "high" }
                ]
                Component.onCompleted: currentIndex = Math.max(0, indexOfValue(page.qualityValue))
                onActivated: {
                    page.qualityValue = currentValue
                    page.push()
                }
            }
        }

        SettingCard {
            Layout.fillWidth: true
            title: "折射强度"
            description: "越大边缘弯折越明显；觉得背景看不清就调小。"
            icon.name: "ic_fluent_zoom_in_20_regular"

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Slider {
                    Layout.fillWidth: true
                    from: 0.0
                    to: 2.0
                    stepSize: 0.05
                    value: page.depthValue
                    onMoved: {
                        page.depthValue = value
                        page.push()
                    }
                }
                Text {
                    Layout.preferredWidth: 52
                    text: page.depthValue.toFixed(2)
                }
            }
        }

        SettingCard {
            Layout.fillWidth: true
            title: "磨砂强度"
            description: "0 = 完全通透（背景最清晰），越大越雾。"
            icon.name: "ic_fluent_blur_20_regular"

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Slider {
                    Layout.fillWidth: true
                    from: 0.0
                    to: 2.0
                    stepSize: 0.05
                    value: page.frostValue
                    onMoved: {
                        page.frostValue = value
                        page.push()
                    }
                }
                Text {
                    Layout.preferredWidth: 52
                    text: page.frostValue.toFixed(2)
                }
            }
        }

        SettingCard {
            Layout.fillWidth: true
            title: "玻璃白度"
            description: "往白色玻璃方向染色的程度；自动时亮色主题偏白、暗色主题偏中性灰。"
            icon.name: "ic_fluent_color_fill_20_regular"

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Switch {
                    text: "自动（跟随亮/暗主题）"
                    checked: page.whitenAuto
                    onCheckedChanged: {
                        if (page.syncing)
                            return
                        page.whitenAuto = checked
                        if (!checked && page.whitenValue < 0)
                            page.whitenValue = 0.2
                        page.push()
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    enabled: !page.whitenAuto
                    Slider {
                        Layout.fillWidth: true
                        from: 0.0
                        to: 0.6
                        stepSize: 0.02
                        value: page.whitenValue < 0 ? 0.2 : page.whitenValue
                        onMoved: {
                            page.whitenValue = value
                            page.whitenAuto = false
                            page.push()
                        }
                    }
                    Text {
                        Layout.preferredWidth: 52
                        text: page.whitenAuto ? "自动" : page.whitenValue.toFixed(2)
                    }
                }
            }
        }

        SettingCard {
            Layout.fillWidth: true
            title: "实时折射背景（截图可见）"
            description: "开启后卡片实时抓取并折射桌面内容（浏览器/PPT/视频）；每次抓屏仅短暂排除自身约几毫秒，并会在识别到截图热键/截图工具时暂停抓屏、改用不透明壁纸折射，保证截图能拍完整小组件。关闭后始终使用壁纸折射玻璃。"
            icon.name: "ic_fluent_window_20_regular"

            Text {
                Layout.fillWidth: true
                text: "✓ 实时折射 · 截图工具可捕获完整小组件"
                wrapMode: Text.Wrap
                visible: page.liveValue
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Switch {
                    text: "启用实时折射背景"
                    checked: page.liveValue
                    onCheckedChanged: {
                        if (page.syncing)
                            return
                        page.liveValue = checked
                        page.push()
                    }
                }
                RowLayout {
                    visible: false
                    spacing: 12
                    enabled: page.liveValue
                    Text { text: "抓取帧率" }
                    ComboBox {
                        Layout.preferredWidth: 150
                        textRole: "text"
                        valueRole: "value"
                        model: [
                            { text: "2 帧/秒（最省）", value: 2 },
                            { text: "5 帧/秒", value: 5 },
                            { text: "10 帧/秒", value: 10 },
                            { text: "15 帧/秒", value: 15 },
                            { text: "30 帧/秒", value: 30 },
                            { text: "60 帧/秒", value: 60 },
                            { text: "120 帧/秒", value: 120 },
                            { text: "无限制（能跑多快跑多快）", value: 0 }
                        ]
                        Component.onCompleted: currentIndex = Math.max(0, indexOfValue(page.liveFpsValue))
                        onActivated: {
                            page.liveFpsValue = currentValue
                            page.push()
                        }
                    }
                }
            }
        }

        SettingCard {
            Layout.fillWidth: true
            title: "抗锯齿"
            description: "卡片边缘以及倒角的平滑程度；低端机选“关闭”更省。"
            icon.name: "ic_fluent_shapes_20_regular"

            ComboBox {
                Layout.preferredWidth: 200
                textRole: "text"
                valueRole: "value"
                model: [
                    { text: "关闭", value: "off" },
                    { text: "标准", value: "standard" },
                    { text: "高", value: "high" }
                ]
                Component.onCompleted: currentIndex = Math.max(0, indexOfValue(page.aaValue))
                onActivated: {
                    page.aaValue = currentValue
                    page.push()
                }
            }
        }

        SettingCard {
            Layout.fillWidth: true
            title: "卡片投影"
            description: "默认关闭以保持背景干净；需要卡片更有悬浮感时打开。"
            icon.name: "ic_fluent_shadow_20_regular"

            Switch {
                text: "显示投影"
                checked: page.shadowValue
                onCheckedChanged: {
                    if (page.syncing)
                        return
                    page.shadowValue = checked
                    page.push()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Item { Layout.fillWidth: true }
            Button {
                text: "恢复默认"
                icon.name: "ic_fluent_arrow_counterclockwise_20_regular"
                onClicked: page.resetAll()
            }
        }

        Item { Layout.fillHeight: true }
    }
}
