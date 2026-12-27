import QtQuick
import QtQuick.Effects
import QtQuick.Window

Item {
    id: btn

    property string iconSource: ""
    // Optional alternate icon cross-faded over the main one (e.g.
    // play/pause morph): empty = single icon, unchanged behavior.
    property string iconAlt: ""
    property bool altActive: false
    // Directional press nudge in px-sign units (+1 next, -1 prev):
    // the icon shifts pressShift*3 px while pressed (visual only).
    property real pressShift: 0
    property color iconColor: "#ffffff"
    property real iconSize: 24

    signal clicked()

    implicitWidth: iconSize * 1.6
    implicitHeight: iconSize * 1.6

    Item {
        id: iconItem
        anchors.centerIn: parent
        // Directional nudge while pressed (visual transform only —
        // the layout box does not move; integer pixels).
        anchors.horizontalCenterOffset: mouseArea.pressed ? Math.round(btn.pressShift * 3) : 0
        width: btn.iconSize
        height: btn.iconSize
        scale: mouseArea.pressed ? 0.96 : 1.0
        transformOrigin: Item.Center

        Behavior on scale {
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }
        Behavior on anchors.horizontalCenterOffset {
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }

        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: btn.iconColor
        }

        Image {
            anchors.fill: parent
            source: btn.iconSource
            sourceSize: Qt.size(Math.ceil(btn.iconSize * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)),
                                Math.ceil(btn.iconSize * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)))
            fillMode: Image.PreserveAspectFit
            smooth: true
            opacity: btn.iconAlt !== "" && btn.altActive ? 0 : 1
            Behavior on opacity {
                enabled: btn.iconAlt !== ""
                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
            }
        }

        Image {
            anchors.fill: parent
            visible: btn.iconAlt !== ""
            source: btn.iconAlt
            sourceSize: Qt.size(Math.ceil(btn.iconSize * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)),
                                Math.ceil(btn.iconSize * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)))
            fillMode: Image.PreserveAspectFit
            smooth: true
            opacity: btn.iconAlt !== "" && btn.altActive ? 1 : 0
            Behavior on opacity {
                enabled: btn.iconAlt !== ""
                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        enabled: btn.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
