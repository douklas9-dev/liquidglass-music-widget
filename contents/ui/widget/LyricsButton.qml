import QtQuick
import QtQuick.Effects
import QtQuick.Window

// Pill toggle for the lyrics view: lyrics icon + "Lyrics" label.
// Inactive: cardBackground hue at a raised alpha (the classic translucent
// pill look) with onCardBackground ink; active: the sampled accent color
// with onSampledAccent ink (sampled accent is clamped dark in main.qml).
Item {
    id: btn

    required property QtObject colors
    property real buttonSize: 24
    property bool showLabel: true
    property bool lyricsActive: false
    property color accentColor: colors ? colors.foreground : "transparent"
    property string fontFamily: ""

    signal clicked()

    implicitWidth: showLabel ? pillRow.implicitWidth + Math.round(buttonSize * 0.9) : buttonSize
    implicitHeight: buttonSize
    width: implicitWidth
    height: buttonSize
    scale: mouseArea.pressed ? 0.97 : 1.0
    transformOrigin: Item.Center
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

    readonly property real _iconSize: Math.round(buttonSize * 0.58)
    // Icon and label are always white (the original pill look); only the
    // background changes: sampled accent when active, translucent
    // cardBackground hue otherwise (white-ish in dark modes).
    readonly property color _inkColor: colors.onSampledAccent
    readonly property color _bgColor: lyricsActive
        ? accentColor
        : Qt.rgba(colors.cardBackground.r, colors.cardBackground.g, colors.cardBackground.b,
                  mouseArea.pressed ? 0.5
                  : mouseArea.containsMouse ? 0.42
                  : 0.30)

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: btn._bgColor

        Behavior on color {
            ColorAnimation { duration: 150; easing.type: Easing.OutCubic }
        }
    }

    Row {
        id: pillRow
        anchors.centerIn: parent
        spacing: Math.round(btn.buttonSize * 0.22)

        Item {
            width: btn._iconSize
            height: btn._iconSize
            anchors.verticalCenter: parent.verticalCenter

            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: btn._inkColor
            }

            Image {
                anchors.fill: parent
                source: Qt.resolvedUrl("../icons/lyrics.svg")
                sourceSize: Qt.size(Math.ceil(btn._iconSize * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)),
                                    Math.ceil(btn._iconSize * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)))
                fillMode: Image.PreserveAspectFit
                smooth: true
            }
        }

        Text {
            visible: btn.showLabel
            anchors.verticalCenter: parent.verticalCenter
            text: i18n("Lyrics")
            color: btn._inkColor
            font.pixelSize: Math.round(btn.buttonSize * 0.5)
            font.weight: Font.Medium
            font.family: btn.fontFamily
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
