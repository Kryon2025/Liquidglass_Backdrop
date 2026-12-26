import QtQuick 2.15
import QtQuick.Controls 2.15
import "../../components"

Button {
    id: toolBtn
    // @liquidglass-host-patch 0.3.0
    // 官网同款 Pill 拖拽物理：按住任意按钮拖动时整体位移、各向异性形变（文字/图标随之），松手弹性回弹
    property bool lgPillActive: false
    property real lgTx: 0
    property real lgTy: 0
    property real lgSx: 1
    property real lgSy: 1
    transform: [
        Scale { xScale: toolBtn.lgSx; yScale: toolBtn.lgSy; origin.x: toolBtn.width / 2; origin.y: toolBtn.height / 2 },
        Translate { x: toolBtn.lgTx; y: toolBtn.lgTy }
    ]
    Behavior on lgTx { enabled: !toolBtn.lgPillActive; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
    Behavior on lgTy { enabled: !toolBtn.lgPillActive; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
    Behavior on lgSx { enabled: !toolBtn.lgPillActive; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
    Behavior on lgSy { enabled: !toolBtn.lgPillActive; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
    DragHandler {
        id: lgPillDrag
        target: null
        onActiveChanged: {
            toolBtn.lgPillActive = active
            if (!active) {
                toolBtn.lgTx = 0
                toolBtn.lgTy = 0
                toolBtn.lgSx = 1
                toolBtn.lgSy = 1
            }
        }
        onTranslationChanged: {
            if (!active) return
            var dx = translation.x
            var dy = translation.y
            var ax = Math.abs(dx)
            var ay = Math.abs(dy)
            toolBtn.lgTx = Math.sign(dx) * 6 * (1 - 1 / (1 + ax / 80))
            toolBtn.lgTy = Math.sign(dy) * 6 * (1 - 1 / (1 + ay / 80))
            toolBtn.lgSx = 1 + 0.035 / (1 + ay / 120)
            toolBtn.lgSy = 1 + 0.035 / (1 + ax / 120)
        }
        onCanceled: {
            toolBtn.lgTx = 0
            toolBtn.lgTy = 0
            toolBtn.lgSx = 1
            toolBtn.lgSy = 1
        }
    }
    // flat: true
    property alias size: iconWidget.size
    property alias color: iconWidget.color
    // width: height * 1

    contentItem: Item {
        width: parent.width
        height: parent.height
        Text {
            anchors.centerIn: parent
            id: btnText
            text: toolBtn.text
        }
        IconWidget {
            id: iconWidget
            width: parent.width
            height: parent.height
            size: 20
            icon: toolBtn.icon.name ? toolBtn.icon.name : toolBtn.text
            color: icon.color ? icon.color : highlighted ? flat ?
                enabled ? Theme.currentTheme.colors.textAccentColor : Theme.currentTheme.colors.textColor :
                Theme.currentTheme.colors.textOnAccentColor : Theme.currentTheme.colors.textColor
        }
    }
}
