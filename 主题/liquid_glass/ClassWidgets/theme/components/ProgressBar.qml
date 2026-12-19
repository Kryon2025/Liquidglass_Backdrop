import QtQuick 2.15
import QtQuick.Controls.Basic 2.15
import RinUI


// 液态玻璃主题的进度条。
//
// 视觉：胶囊形半透明玻璃凹槽 + 带顶部高光的渐变进度条。
// 结构、动效与非确定态逻辑沿用 RinUI 的 ProgressBar，只覆盖绘制部分；
// 所有颜色都来自 Theme.currentTheme.colors.*，不写死色值。
ProgressBar {
    id: root

    property color backgroundColor: Theme.currentTheme.colors.controlAltQuaternaryColor
    property color primaryColor: Theme.currentTheme.colors.primaryColor
    property int radius: 99
    property int state: ProgressBar.Running

    // 与 ProgressRing 的属性名对齐：> 0 时用它作为条高，0 表示使用默认高度。
    property int strokeWidth: 0

    enum State {
        Running,
        Paused,
        Error
    }

    implicitHeight: strokeWidth > 0 ? strokeWidth : 4

    // 状态色：沿用 RinUI 的语义（Paused -> 警告色，Error -> 错误色）。
    property color _indicatorColor: state === 1
        ? Theme.currentTheme.colors.systemCautionColor
        : state === 2
        ? Theme.currentTheme.colors.systemCriticalColor
        : primaryColor

    Behavior on _indicatorColor {
        ColorAnimation {
            duration: Utils.animationSpeed
            easing.type: Easing.OutCubic
        }
    }

    // 背景轨道：一层很薄的玻璃凹槽。
    background: Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: parent.height
        radius: root.radius
        color: root.backgroundColor
        border.width: 1
        border.color: Theme.currentTheme.colors.controlBorderColor
    }

    // 进度内容（与 RinUI 一致：不支持 indeterminate 时用 visualPosition 驱动宽度）。
    contentItem: Item {
        id: content
        implicitWidth: 200
        implicitHeight: 4
        clip: true

        Rectangle {
            id: indicator
            height: parent.height
            radius: root.radius

            // 竖直渐变模拟玻璃棒的高光与暗边，颜色全部由 _indicatorColor 派生。
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.00; color: Qt.lighter(root._indicatorColor, 1.22) }
                GradientStop { position: 0.55; color: root._indicatorColor }
                GradientStop { position: 1.00; color: Qt.darker(root._indicatorColor, 1.08) }
            }

            // 顶部镜面高光（用主题的控件表面色，跟随明暗主题）。
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 1
                height: Math.max(1, parent.height / 2 - 1)
                radius: root.radius
                color: Theme.currentTheme.colors.controlColor
                opacity: 0.35
            }

            width: root.indeterminate
                ? root.state === 0 ? root.width / 3 : parent.width
                : root.visualPosition * parent.width

            x: root.indeterminate
                ? (root.state === 0 ? -indicator.width : 0)
                : 0

            Behavior on width {
                enabled: !root.indeterminate
                NumberAnimation {
                    duration: Utils.animationSpeed
                    easing.type: Easing.OutCubic
                }
            }

            // 非确定态动画（Running）
            NumberAnimation on x {
                from: -indicator.width
                to: root.width
                duration: Utils.progressBarAnimationSpeed
                loops: Animation.Infinite
                easing.type: Easing.InOutQuart
                running: root.indeterminate && root.state === 0
            }
        }

        // 非确定态动画（Paused / Error）→ 归位动画
        SequentialAnimation {
            id: returnAnimation
            running: root.indeterminate && root.state !== 0
            NumberAnimation {
                target: indicator
                property: "width"
                from: indicator.width
                to: root.width / 10
                duration: Utils.animationSpeedFaster
                easing.type: Easing.InQuart
            }
            NumberAnimation {
                target: indicator
                property: "width"
                from: 0
                to: root.width
                duration: Utils.animationSpeedMiddle
                easing.type: Easing.OutQuint
            }
        }
    }

    // 状态切换立即更新 indicator 状态
    onStateChanged: {
        if (indeterminate) {
            if (state !== 0) {
                indicator.x = 0
            } else {
                indicator.width = root.width / 3
            }
        }
    }

    Component.onCompleted: {
        if (!indeterminate) {
            indicator.width = root.visualPosition * root.width
        } else {
            indicator.width = state === 0 ? root.width / 3 : root.width
        }
    }
}
