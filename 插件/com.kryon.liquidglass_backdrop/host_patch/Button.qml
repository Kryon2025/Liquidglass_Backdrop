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
    property color primaryColor: Theme.currentTheme.colors.primaryColor
    property color textColor: Theme.currentTheme.colors.textColor
    property alias color: root.backgroundColor
    property color backgroundColor: flat ? Theme.currentTheme.colors.subtleSecondaryColor :
        highlighted ? primaryColor : Theme.currentTheme.colors.controlColor
    // default property alias icon.source: icon.source
    // property alias size: text.font.pixelSize
    property alias radius: background.radius

    property bool hoverable: true  // 是否可悬停
    property bool accessibliityIndicator: true  // 是否显示辅助提示
    property string suffixIconName: ""  // 后缀图标

    readonly property color hoverColor: !highlighted && !flat
        ? Theme.currentTheme.colors.controlSecondaryColor : backgroundColor
    icon.width: font.pixelSize * 1.3
    icon.height: font.pixelSize * 1.3

    font: text.font

    // accessibility
    FocusIndicator {
        control: parent
    }

    padding: 6
    topPadding: 5
    bottomPadding: 7

    background: Rectangle {
        id: background
        anchors.fill: parent
        color: hovered ? hoverColor : backgroundColor
        radius: Theme.currentTheme.appearance.buttonRadius

        border.width: Theme.currentTheme.appearance.borderWidth  // 边框宽度 / Border Width
        border.color: flat ? "transparent" :
            enabled ? highlighted ? primaryColor : Theme.currentTheme.colors.controlBorderColor :
            highlighted ? Theme.currentTheme.colors.disabledColor : Theme.currentTheme.colors.controlBorderColor

        // 仅裁切底部指示条；smooth:false 避免 HiDPI 下边缘发糊
        // 文字在 contentItem 中直接绘制，不受此 layer 影响
        layer.enabled: true
        layer.smooth: false
        layer.mipmap: false
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: background.width
                height: background.height
                radius: background.radius
            }
        }

        // 底部border
        Rectangle {
            id: indicator
            width: parent.width
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            height: Theme.currentTheme.appearance.borderWidth

            color: flat ? "transparent" :
                enabled ? highlighted ? Theme.currentTheme.colors.controlAccentBottomBorderColor
                        : Theme.currentTheme.colors.controlBottomBorderColor
                    : "transparent"
        }

        Behavior on color { ColorAnimation { duration: Utils.appearanceSpeed; easing.type: Easing.OutQuart } }
        opacity: flat && !hovered || !hoverable ? 0 : 1
    }

    implicitWidth: Math.max(row.implicitWidth + 26, 40)
    implicitHeight: Math.max(text.height + 12, 32)

    contentItem: Item {
        clip: true
        anchors.fill: parent

        Row {
            id: row
            spacing: 8
            anchors.centerIn: parent
            IconWidget {
                id: iconWidget
                property bool isSetedIcon: icon || source.toString()
                // size: icon || source > 0 ? text.font.pixelSize * 1.3 : 0  // 图标大小 / Icon Size
                width: isSetedIcon ? root.icon.width : 0  // 图标大小 / Icon Size
                height: isSetedIcon ? root.icon.height : 0  // 图标大小 / Icon Size
                icon: root.icon.name
                source: root.icon.source
                y: 0.25
                color: {
                    if (icon.color) return icon.color
                    if (!enabled) {
                        return flat 
                            ? Theme.currentTheme.colors.disabledColor 
                            : (highlighted 
                                ? Theme.currentTheme.colors.textOnAccentColor 
                                : Theme.currentTheme.colors.textColor)
                    }
                    if (highlighted) {
                        return flat 
                            ? Theme.currentTheme.colors.textAccentColor 
                            : Theme.currentTheme.colors.textOnAccentColor
                    }
                    return Theme.currentTheme.colors.textColor
                }
            }
            Text {
                id: text
                typography: Typography.Body
                text: root.text
                color: highlighted ? flat ? Theme.currentTheme.colors.textAccentColor :
                    Theme.currentTheme.colors.textOnAccentColor : Theme.currentTheme.colors.textColor
            }
            // 后缀图标
            IconWidget {
                id: suffixIcon
                size: 12
                height: parent.height
                icon: root.suffixIconName
                color: Theme.currentTheme.colors.textSecondaryColor
                visible: root.suffixIconName !== ""
            }
        }
    }

    Behavior on opacity { NumberAnimation { duration: Utils.appearanceSpeed; easing.type: Easing.OutQuart } }

    // 状态变化
    states: [
        State {
        name: "disabled"
            when: !enabled
            PropertyChanges {
                target: root
                opacity: 0.65
                backgroundColor: highlighted 
                    ? Theme.currentTheme.colors.disabledColor 
                    : Theme.currentTheme.colors.controlColor
            }
            PropertyChanges {
                target: text
                color: flat 
                    ? Theme.currentTheme.colors.disabledColor 
                    : (highlighted 
                        ? Theme.currentTheme.colors.textOnAccentColor
                        : Theme.currentTheme.colors.textColor)
            }
        },
        State {
            name: "pressed"
            when: pressed
            PropertyChanges {
                target: root;
                opacity: !highlighted && !flat ? 0.7 : 0.65
                backgroundColor:  !highlighted && !flat ? Theme.currentTheme.colors.controlTertiaryColor : backgroundColor
            }
        },
        State {
            name: "hovered"
            when: hovered && hoverable
            PropertyChanges {
                target: root;
                opacity: !highlighted && !flat ? 1 : 0.875
            }
        }
    ]
}
