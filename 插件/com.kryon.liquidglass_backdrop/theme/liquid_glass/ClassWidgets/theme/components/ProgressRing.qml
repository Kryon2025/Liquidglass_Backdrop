import QtQuick 2.15
import QtQuick.Controls.Basic 2.15 as QQC
import RinUI


// 液态玻璃主题的进度环。
//
// 视觉：半透明玻璃底环 + 同色柔光 + 圆头进度弧。
// 结构与动效沿用 RinUI 的 ProgressRing，只重写 Canvas 绘制；
// 颜色全部来自 Theme.currentTheme.colors.*，不写死色值。
QQC.ProgressBar {
    id: root

    property int state: ProgressRing.Running
    enum State {
        Running,
        Paused,
        Error
    }

    implicitWidth: size
    implicitHeight: size

    property int strokeWidth: 6  // 圆环宽度
    property int size: 56  // 默认尺寸（widgets 可用 Layout 覆盖）
    property real radius: (Math.min(width, height) - strokeWidth) / 2

    property color backgroundColor: Theme.currentTheme.colors.controlAltQuaternaryColor
    property color primaryColor: Theme.currentTheme.colors.primaryColor

    // 状态色：沿用 RinUI 的语义（Paused -> 警告色，Error -> 错误色）。
    property color _ringColor: state === ProgressRing.Paused
        ? Theme.currentTheme.colors.systemCautionColor
        : state === ProgressRing.Error
        ? Theme.currentTheme.colors.systemCriticalColor
        : primaryColor

    property real _progress: (to - from) === 0
        ? 0
        : Math.max(0, Math.min(1, (value - from) / (to - from)))

    Behavior on _progress {
        NumberAnimation {
            duration: Utils.animationSpeed
            easing.type: Easing.InOutQuad
        }
    }

    Behavior on _ringColor {
        ColorAnimation {
            duration: Utils.animationSpeed
            easing.type: Easing.OutCubic
        }
    }

    background: Item {}

    contentItem: Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        renderTarget: Canvas.Image

        property real startAngle: 0
        property real sweepAngle: 270

        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.lineCap = "round"

            var centerX = width / 2
            var centerY = height / 2
            var beginRad = 0
            var endRad = 0

            if (root.indeterminate) {
                beginRad = Math.PI * (startAngle - 90) / 180
                endRad = Math.PI * (startAngle - 90 + sweepAngle) / 180
            } else {
                beginRad = -Math.PI / 2
                endRad = -Math.PI / 2 + root._progress * 2 * Math.PI
            }

            // 玻璃底环
            ctx.lineWidth = root.strokeWidth
            ctx.strokeStyle = root.backgroundColor
            ctx.beginPath()
            ctx.arc(centerX, centerY, root.radius, 0, 2 * Math.PI)
            ctx.stroke()

            // 进度弧（非确定态始终绘制；确定态为 0 时不画出圆头小点）
            if (root.indeterminate || root._progress > 0.0001) {
                // 同色柔光：更宽、更透明的一圈
                if (root.strokeWidth > 2) {
                    ctx.globalAlpha = 0.22
                    ctx.lineWidth = root.strokeWidth * 1.9
                    ctx.strokeStyle = root._ringColor
                    ctx.beginPath()
                    ctx.arc(centerX, centerY, root.radius, beginRad, endRad)
                    ctx.stroke()
                    ctx.globalAlpha = 1.0
                }

                // 进度弧本体
                ctx.lineWidth = root.strokeWidth
                ctx.strokeStyle = root._ringColor
                ctx.beginPath()
                ctx.arc(centerX, centerY, root.radius, beginRad, endRad)
                ctx.stroke()
            }
        }

        onStartAngleChanged: requestPaint()
        onSweepAngleChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        Component.onCompleted: requestPaint()

        // 旋转动画
        SequentialAnimation on startAngle {
            running: root.indeterminate && root.state === ProgressRing.Running
            loops: Animation.Infinite
            PropertyAnimation { from: 0; to: 450; duration: Utils.progressBarAnimationSpeed / 1.5 }
            PropertyAnimation { from: 450; to: 1080; duration: Utils.progressBarAnimationSpeed / 1.5 }
        }
        SequentialAnimation on sweepAngle {
            running: root.indeterminate && root.state === ProgressRing.Running
            loops: Animation.Infinite
            PropertyAnimation { from: 0; to: 180; duration: Utils.progressBarAnimationSpeed / 1.5 }
            PropertyAnimation { from: 180; to: 0; duration: Utils.progressBarAnimationSpeed / 1.5 }
        }

        // 非运行态：收拢成一个完整圆环
        SequentialAnimation on startAngle {
            running: root.indeterminate && root.state !== ProgressRing.Running
            PropertyAnimation {
                from: 0; to: 0; duration: Utils.animationSpeedMiddle; easing.type: Easing.InOutCubic
            }
        }
        SequentialAnimation on sweepAngle {
            running: root.indeterminate && root.state !== ProgressRing.Running
            PropertyAnimation {
                from: 0; to: 360; duration: Utils.animationSpeedMiddle; easing.type: Easing.InOutCubic
            }
        }
    }

    onStateChanged: {
        if (!indeterminate)
            canvas.requestPaint()
    }
    on_ProgressChanged: {
        if (!indeterminate)
            canvas.requestPaint()
    }
    on_RingColorChanged: {
        canvas.requestPaint()
    }
    onBackgroundColorChanged: {
        canvas.requestPaint()
    }
}
