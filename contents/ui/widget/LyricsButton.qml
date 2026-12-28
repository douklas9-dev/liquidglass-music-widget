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
    // Cover-color ring around the pill/circle (off or no sampled accent
    // = transparent border, today's look).
    property bool ringEnabled: true
    property bool hasSampledAccent: false
    property string fontFamily: ""

    signal clicked()

    implicitWidth: showLabel ? _rowW + Math.round(buttonSize * 0.9) : buttonSize
    implicitHeight: buttonSize
    width: implicitWidth
    height: buttonSize
    scale: mouseArea.pressed ? 0.97 : 1.0
    transformOrigin: Item.Center
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

    // Circle mode (no label) gets a slightly larger glyph, matching the
    // bolder presence of the reference info button.
    readonly property real _iconSize: Math.round(buttonSize * (showLabel ? 0.58 : 0.64))
    readonly property real _pillSpacing: Math.round(buttonSize * 0.22)
    // Total width of the centered icon(+label) group. Explicit x
    // positioning (no Row/positioner): a hidden label must take zero
    // space, otherwise the bare icon sits off-center in circle mode.
    readonly property real _rowW: _iconSize
        + (showLabel ? _pillSpacing + pillLabel.implicitWidth : 0)
    readonly property color _inkColor: colors.onSampledAccent
    // Liquid Glass fill: never a solid color. Active = accent as a
    // translucent TINT (~55%, deepening on hover/press) — the sampled
    // cover color, or the host's blue accent fallback when nothing is
    // sampled (opening lyrics with nothing playing reads as a blue
    // cover). Resting state is ALWAYS the neutral white look (like
    // when nothing is playing): plain translucent card, no cover tint.
    readonly property color _bgColor: {
        var card = colors.cardBackground
        if (lyricsActive)
            return Qt.rgba(accentColor.r, accentColor.g, accentColor.b,
                           mouseArea.pressed ? 0.72
                           : mouseArea.containsMouse ? 0.64 : 0.55)
        return Qt.rgba(card.r, card.g, card.b,
                       mouseArea.pressed ? 0.5
                       : mouseArea.containsMouse ? 0.42 : 0.30)
    }
    // Ring at rest: a pale tint of the sampled accent, mixed toward
    // white — the way the reference info button's outline reads as a
    // light halo of the moment's background color. On click (lyrics
    // active) the mix animates to 0: the ring becomes the sampled
    // accent color itself, at the SAME alpha (0.95) as at rest, so the
    // state change reads as color, not as a transparency jump.
    // Ring identity survives having no sample (nothing playing / cover
    // not sampled yet): fall back to a pale foreground tint at lower
    // alpha instead of dropping the ring entirely.
    readonly property bool _ringVisible: ringEnabled
    property real _ringMix: lyricsActive ? 0.0 : 0.65
    Behavior on _ringMix { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    readonly property color _ringColor: {
        if (!ringEnabled) return Qt.rgba(0, 0, 0, 0)
        if (lyricsActive)
            return Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.95)
        // Rest: neutral foreground tint (white-leaning), never the
        // cover color — the same look as with nothing playing.
        var f = colors.foreground
        var mix = _ringMix
        return Qt.rgba(f.r + (1 - f.r) * mix,
                       f.g + (1 - f.g) * mix,
                       f.b + (1 - f.b) * mix,
                       0.45)
    }

    Rectangle {
        id: pillBg
        anchors.fill: parent
        radius: height / 2
        color: btn._bgColor
        // Minimum 2px: at ~24-34px button sizes a purely proportional
        // width rounds to 1px and vanishes (the reference ring is
        // clearly visible at this size).
        border.width: btn._ringVisible ? Math.max(1.5, Math.min(2.5, Math.round(height * 0.075))) : 0
        border.color: btn._ringColor

        Behavior on color {
            ColorAnimation { duration: 150; easing.type: Easing.OutCubic }
        }
    }

    // Soft top sheen inside the ring (the reference info button's glass
    // highlight): a white gradient fading out by mid-height, inset by
    // the border so it never crosses the ring. Only with a visible ring.
    Rectangle {
        anchors.fill: parent
        anchors.margins: btn._ringVisible ? pillBg.border.width : 0
        radius: height / 2
        visible: btn._ringVisible
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.35) }
            GradientStop { position: 0.22; color: Qt.rgba(1, 1, 1, 0.10) }
            GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0) }
        }
    }

    // Bottom inner shade: the darker band opposite the top highlight
    // that makes the disc read as a thick glass slab (Apple's depth cue).
    Rectangle {
        anchors.fill: parent
        anchors.margins: btn._ringVisible ? pillBg.border.width : 0
        radius: height / 2
        visible: btn._ringVisible
        gradient: Gradient {
            GradientStop { position: 0.62; color: Qt.rgba(0, 0, 0, 0) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.14) }
        }
    }

    Item {
        id: pillRow
        anchors.fill: parent

        Item {
            id: pillIcon
            width: btn._iconSize
            height: btn._iconSize
            anchors.verticalCenter: parent.verticalCenter
            x: Math.round((parent.width - btn._rowW) / 2)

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
            id: pillLabel
            visible: btn.showLabel
            x: pillIcon.x + pillIcon.width + btn._pillSpacing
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
