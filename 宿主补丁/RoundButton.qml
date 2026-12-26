import QtQuick 2.15
import QtQuick.Controls.Basic 2.15
import QtQuick.Layouts 2.15
import Qt5Compat.GraphicalEffects
import "../../themes"
import "../../components"

Button {
    id: root
    // @liquidglass-host-patch 0.3.0
    // 官网同款 Pill 拖拽物理：按住任意按钮拖动时整体位移、各向异性形变（文字/图标随之），松手弹性回弹
    property bool lgPillActive: false
    property real lgTx: 0
    property real lgTy: 0
    property real lgSx: 1
    property real lgSy: 1
    transform: [
        Scale { xScale: root.lgSx; yScale: root.lgSy; origin.x: root.width / 2; origin.y: root.height / 2 },
        Translate { x: root.lgTx; y: root.lgTy }
    ]
    Behavior on lgTx { enabled: !root.lgPillActive; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
    Behavior on lgTy { enabled: !root.lgPillActive; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
    Behavior on lgSx { enabled: !root.lgPillActive; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
    Behavior on lgSy { enabled: !root.lgPillActive; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
    DragHandler {
        id: lgPillDrag
        target: null
        onActiveChanged: {
            root.lgPillActive = active
            if (!active) {
                root.lgTx = 0
                root.lgTy = 0
                root.lgSx = 1
                root.lgSy = 1
            }
        }
        onTranslationChanged: {
            if (!active) return
            var dx = translation.x
            var dy = translation.y
            var ax = Math.abs(dx)
            var ay = Math.abs(dy)
            root.lgTx = Math.sign(dx) * 6 * (1 - 1 / (1 + ax / 80))
            root.lgTy = Math.sign(dy) * 6 * (1 - 1 / (1 + ay / 80))
            root.lgSx = 1 + 0.035 / (1 + ay / 120)
            root.lgSy = 1 + 0.035 / (1 + ax / 120)
        }
        onCanceled: {
            root.lgTx = 0
            root.lgTy = 0
            root.lgSx = 1
            root.lgSy = 1
        }
    }
    property alias radius: background.radius
    backgroundColor: highlighted ? primaryColor : Theme.currentTheme.colors.controlQuaternaryColor

    background: Rectangle {
        id: background
        anchors.fill: parent
        color: hovered ? hoverColor : backgroundColor
        radius: height / 2

        border.width: Theme.currentTheme.appearance.borderWidth  // 边框宽度 / Border Width
        border.color: flat ? "transparent" :
            enabled ? highlighted ? primaryColor : Theme.currentTheme.colors.controlBorderColor :
            highlighted ? Theme.currentTheme.colors.disabledColor : Theme.currentTheme.colors.controlBorderColor

        Behavior on color { ColorAnimation { duration: Utils.appearanceSpeed; easing.type: Easing.OutQuart } }
        opacity: flat && !hovered || !hoverable ? 0 : 1
    }
}
