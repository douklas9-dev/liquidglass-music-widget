import QtQuick
import QtQuick.Layouts

Item {
    id: layout

    required property QtObject colors
    property string fontFamily: ""
    property string track: ""
    property string artist: ""
    property string albumArt: ""
    property bool isPlaying: false
    property bool canGoPrevious: false
    property bool canGoNext: false
    property bool canPlay: false
    property bool canPause: false
    property bool canSeek: false
    property bool isLive: false
    property bool adaptiveMediaArt: true
    property bool titleAutoShrink: false
    property int titleScrollSpeed: 22
    property real position: 0
    property real length: 0
    property color accentColor: "#ffffff"
    property real cornerRadius: 24
    property int flipDirection: 1
    property var formatTime: function(us) { return "" }

    signal togglePlaying()
    signal nextTrack()
    signal previousTrack()
    signal seek(real positionUs)

    readonly property real _h: height
    readonly property real _pad: Math.round(_h * 0.12)

    // Title dip (micro-interaction): on track change the title row
    // dips to 0.4 (50 ms) and recovers (130 ms). This layout has no
    // Single-shot track-change title dip; the first assignment
    // (startup) does not dip.
    property real _titleDip: 1
    property string _prevTrackForDip: ""
    onTrackChanged: {
        if (_prevTrackForDip !== "" && track !== "")
            _titleDipAnim.restart()
        _prevTrackForDip = track
    }
    SequentialAnimation {
        id: _titleDipAnim
        NumberAnimation { target: layout; property: "_titleDip"; to: 0.4; duration: 50; easing.type: Easing.OutCubic }
        NumberAnimation { target: layout; property: "_titleDip"; to: 1.0; duration: 130; easing.type: Easing.OutCubic }
    }

    FlipAlbumArt {
                placeholderImmediate: layout.track === ""
id: artItem
        readonly property real _natAR: naturalAspectRatio > 0 ? naturalAspectRatio : 1.0
        readonly property real _clampedAR: layout.adaptiveMediaArt ? Math.max(0.56, Math.min(1.78, _natAR)) : 1.0
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: layout._pad
        width: height * _clampedAR
        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutQuart } }
        artUrl: layout.albumArt
        playing: layout.isPlaying
        radius: Math.round(Math.min(width, height) * 0.12)
        fallbackIconColor: layout.colors.foreground
        direction: layout.flipDirection
    }

    // Info section: text + slider
    Item {
        id: infoSection
        anchors.left: artItem.right
        anchors.leftMargin: layout._pad
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: controls.left
        anchors.rightMargin: Math.round(layout._pad * 0.5)
        anchors.topMargin: layout._pad
        anchors.bottomMargin: layout._pad

        Column {
            id: textCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 1
            opacity: layout._titleDip

            MarqueeText {
                width: parent.width
                height: Math.round(layout._h * 0.26) + 2
                text: layout.track || i18n("Not Playing")
                fontSize: Math.max(8, Math.round(layout._h * 0.19))
                fontWeight: Font.DemiBold
                fontFamily: layout.fontFamily
                textColor: layout.accentColor
                // Honour the configured long-title mode here too: autoShrink
                // disables scrolling on its own; otherwise marquee while playing.
                frozen: !layout.isPlaying
                autoShrink: layout.titleAutoShrink
                scrollSpeed: layout.titleScrollSpeed
            }

            MarqueeText {
                width: parent.width
                height: Math.max(8, Math.round(layout._h * 0.15)) + 2
                text: layout.artist || "—"
                fontSize: Math.max(6, Math.round(layout._h * 0.14))
                fontWeight: Font.Medium
                fontFamily: layout.fontFamily
                textColor: layout.colors.musicSecondary
                scrollEnabled: false
            }
        }

        // Progress bar at bottom of info section (switches cleanly to Live pill)
        Item {
            id: progressLine
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: layout.isLive
                ? Math.max(12, Math.round(layout._h * 0.24))
                : ((progressMouse.containsMouse || progressMouse.pressed)
                    ? Math.max(3, Math.round(layout._h * 0.14))
                    : Math.max(2, Math.round(layout._h * 0.07)))

            Behavior on height {
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }

            readonly property bool _seekAllowed: !layout.isLive && layout.canSeek && layout.length > 0
            property var _scrubRatio: null
            readonly property real _shownRatio: _scrubRatio !== null
                ? Math.max(0, Math.min(1, _scrubRatio))
                : (layout.length > 0
                    ? Math.max(0, Math.min(1, layout.position / layout.length)) : 0)

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * progressLine._shownRatio
                radius: height / 2
                color: layout.accentColor
                opacity: layout.isLive ? 0 : 0.8
                Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                Behavior on width {
                    enabled: !progressMouse.pressed
                    NumberAnimation { duration: 200 }
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: layout.colors.foreground
                opacity: layout.isLive ? 0 : 0.15
                Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            }

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                opacity: layout.isLive ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 5
                    height: 5
                    radius: 2.5
                    color: layout.colors.accentRed
                    scale: 1.0 + 0.35 * Math.max(0, Math.min(1, (1.0 - layout._titleDip) / 0.6))
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: i18n("Live")
                    color: layout.colors.foreground
                    font.family: layout.fontFamily
                    font.pixelSize: Math.max(7, Math.round(layout._h * 0.14))
                    font.weight: Font.DemiBold
                }
            }

            MouseArea {
                id: progressMouse
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Math.max(24, Math.round(layout._h * 0.3))
                enabled: progressLine._seekAllowed
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                function _previewTo(mx) {
                    progressLine._scrubRatio = Math.max(0, Math.min(1, mx / width))
                }
                // I1: preview while dragging, seek exactly once on release.
                onPressed: function(mouse) { _previewTo(mouse.x) }
                onPositionChanged: function(mouse) {
                    if (pressed) _previewTo(mouse.x)
                }
                onReleased: {
                    if (progressLine._scrubRatio !== null && progressLine._seekAllowed)
                        layout.seek(progressLine._scrubRatio * layout.length)
                    progressLine._scrubRatio = null
                }
                onCanceled: progressLine._scrubRatio = null
            }
        }
    }

    // Controls pushed to the right
    Row {
        id: controls
        anchors.right: parent.right
        anchors.rightMargin: layout._pad
        anchors.verticalCenter: parent.verticalCenter
        spacing: Math.round(layout._h * 0.08)

        readonly property real _iconSize: Math.max(14, Math.round(layout._h * 0.28))
        readonly property real _rowH: _iconSize * 1.6

        ControlButton {
            pressShift: -1
            iconSource: Qt.resolvedUrl("../icons/previous.svg")
            iconColor: layout.colors.foreground
            iconSize: controls._iconSize
            height: controls._rowH
            enabled: layout.canGoPrevious
            opacity: layout.canGoPrevious ? 1.0 : 0.3
            onClicked: layout.previousTrack()
        }

        ControlButton {
            iconSource: Qt.resolvedUrl("../icons/play.svg")
            iconAlt: Qt.resolvedUrl("../icons/pause.svg")
            altActive: layout.isPlaying
            iconColor: layout.colors.foreground
            iconSize: controls._iconSize
            height: controls._rowH
            enabled: (layout.canPlay || layout.canPause)
            opacity: (layout.canPlay || layout.canPause) ? 1.0 : 0.3
            onClicked: layout.togglePlaying()
        }

        ControlButton {
            pressShift: 1
            iconSource: Qt.resolvedUrl("../icons/next.svg")
            iconColor: layout.colors.foreground
            iconSize: controls._iconSize
            height: controls._rowH
            enabled: layout.canGoNext
            opacity: layout.canGoNext ? 1.0 : 0.3
            onClicked: layout.nextTrack()
        }
    }
}
