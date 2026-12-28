import QtQuick

Item {
    id: slider

    property real position: 0
    property real length: 0
    property bool isLive: false
    property bool canSeek: true
    property bool playing: false
    property bool covered: false
    // False while the host is showing another layer (e.g. lyrics): stops the
    // live-dot pulse so no hidden animation keeps ticking.
    property bool viewActive: true
    property real livePulse: 0
    property string liveLabel: i18n("Live")
    property color liveAccentColor: "#ff453a"
    property color fillColor: "#ffffff"
    property color trackColor: "#ffffff"
    property real trackOpacity: 0.20
    property color timeLabelColor: "#ffffff"
    property real timeLabelOpacity: 0.50
    property color bubbleBackgroundColor: fillColor
    // Cover-ring around the time bubble (same recipe as the lyrics
    // button at rest: sampled accent mixed 65% toward white, alpha
    // 0.95, plus an inner top sheen). Host gates it on ringEnabled &&
    // a real sampled accent; transparent accent = no ring.
    property color ringAccentColor: Qt.rgba(0, 0, 0, 0)
    property bool ringEnabled: false
    // Text color on the sampled-accent bubble fill (host passes
    // colors.onSampledAccent).
    property color bubbleAccentTextColor: "#ffffff"
    // Bubble text picks between these by the bubble background luminance:
    // layouts pass a white-on-dark token and a dark-on-light token, so the
    // pairing works in every Glass/Solid x Dark/Light combination.
    property color bubbleTextColorOnDark: trackColor
    property color bubbleTextColorOnLight: fillColor
    property string fontFamily: ""
    property real fontSize: 10
    property bool showTimeLabels: true
    property bool smoothEnabled: true
    property var formatTime: function(us) { return "" }

    signal seek(real positionUs)

    implicitHeight: showTimeLabels ? (barArea.height + timeRow.height + 2) : barArea.height

    readonly property bool _seekAllowed: !isLive && canSeek && length > 0
    property bool _active: _seekAllowed && (barMouse.containsMouse || barMouse.pressed)
    property bool _previewActive: false
    property real _previewPosUs: 0

    readonly property real _displayPos: _previewActive ? _previewPosUs : position
    readonly property real _displayRatio: length > 0
        ? Math.max(0, Math.min(1, _displayPos / length)) : 0
    readonly property real _knobSize: Math.max(10, fontSize * 0.9)
    readonly property real _knobX: Math.max(0,
        Math.min(track.width - _knobSize, track.width * _displayRatio - _knobSize / 2))
    readonly property real _bubblePadX: Math.round(fontSize * 0.7)
    // Sampled-accent bubble (lyrics-mode active family): accent fill +
    // pure-color ring + on-accent text. _ringVisible doubles as the
    // sampled gate (hosts pass ringEnabled only with a real sample).
    readonly property bool _ringVisible: ringEnabled && ringAccentColor.a > 0
    readonly property color _bubbleText: _ringVisible ? bubbleAccentTextColor
        : ((0.299 * bubbleBackgroundColor.r
        + 0.587 * bubbleBackgroundColor.g + 0.114 * bubbleBackgroundColor.b) > 0.5
        ? bubbleTextColorOnLight : bubbleTextColorOnDark)
    readonly property color _ringColor: _ringVisible
        ? Qt.rgba(ringAccentColor.r, ringAccentColor.g, ringAccentColor.b, 0.95)
        : Qt.rgba(0, 0, 0, 0)

    Item {
        id: normalModeWrap
        anchors.fill: parent
        opacity: slider.isLive ? 0 : 1
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

    Item {
        id: barArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 14

        Rectangle {
            id: track
            anchors.centerIn: parent
            width: parent.width
            height: slider._active ? 8 : 3
            radius: height / 2
            color: slider.trackColor
            opacity: slider.trackOpacity

            Behavior on height {
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }
        }

        Rectangle {
            id: fill
            anchors.verticalCenter: track.verticalCenter
            anchors.left: track.left
            width: track.width * slider._displayRatio
            height: track.height
            radius: height / 2
            color: slider.fillColor

            Behavior on width {
                enabled: smoothEnabled && !barMouse.pressed
                NumberAnimation { duration: 200 }
            }
        }

        MouseArea {
            id: barMouse
            anchors.fill: parent
            enabled: slider._seekAllowed
            hoverEnabled: true
            cursorShape: slider._seekAllowed ? Qt.PointingHandCursor : Qt.ArrowCursor

            onPressed: function(mouse) { _previewTo(mouse.x) }
            onPositionChanged: function(mouse) {
                if (pressed) _previewTo(mouse.x)
            }
            onReleased: {
                if (slider._seekAllowed)
                    slider.seek(slider._previewPosUs)
                slider._previewActive = false
            }
            onCanceled: slider._previewActive = false

            function _previewTo(mx) {
                var ratio = Math.max(0, Math.min(1, mx / width))
                slider._previewPosUs = ratio * slider.length
                slider._previewActive = true
            }
        }

        Rectangle {
            id: knob
            x: slider._knobX
            anchors.verticalCenter: track.verticalCenter
            width: slider._knobSize
            height: slider._knobSize
            radius: height / 2
            color: slider.fillColor
            opacity: slider._active ? 1 : 0
            visible: opacity > 0
        }

        Rectangle {
            id: bubble
            x: Math.max(0, Math.min(barArea.width - width,
                slider._knobX + slider._knobSize / 2 - width / 2))
            y: barArea.height / 2 - slider._knobSize / 2 - height
                - Math.round(slider.fontSize * 0.35)
            width: bubbleLabel.implicitWidth + slider._bubblePadX * 2
            height: Math.round(slider.fontSize * 1.6)
            radius: height / 2
            // Translucent accent tint (never solid) while sampled.
            color: slider._ringVisible
                ? Qt.rgba(slider.ringAccentColor.r, slider.ringAccentColor.g,
                          slider.ringAccentColor.b, 0.38)
                : slider.bubbleBackgroundColor
            border.width: slider._ringVisible ? Math.max(1.5, Math.min(2.5, Math.round(height * 0.075))) : 0
            border.color: slider._ringColor
            // Time bubble only while dragging/previewing (like the
            // lyrics scrub bubble), never on hover alone — the knob
            // above still follows _active/hover.
            opacity: (barMouse.pressed || slider._previewActive) ? 1 : 0
            visible: opacity > 0

            // Inner top sheen (same glass highlight as the lyrics
            // button ring), inset by the border so it stays inside it.
            Rectangle {
                anchors.fill: parent
                anchors.margins: slider._ringVisible ? parent.border.width : 0
                radius: height / 2
                visible: slider._ringVisible
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.35) }
                    GradientStop { position: 0.22; color: Qt.rgba(1, 1, 1, 0.10) }
                    GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0) }
                }
            }

            Text {
                id: bubbleLabel
                anchors.centerIn: parent
                text: slider.formatTime(slider._displayPos)
                color: slider._bubbleText
                font.family: slider.fontFamily
                font.pixelSize: slider.fontSize
                font.features: ({ "tnum": true })
            }
        }
    }

    Item {
        id: timeRow
        visible: slider.showTimeLabels
        anchors.top: barArea.bottom
        anchors.topMargin: 2
        anchors.left: parent.left
        anchors.right: parent.right
        height: currentLabel.height

        Text {
            id: currentLabel
            anchors.left: parent.left
            text: slider.formatTime(slider._displayPos)
            color: slider.timeLabelColor
            opacity: slider.timeLabelOpacity
            font.family: slider.fontFamily
            font.pixelSize: slider.fontSize
            font.features: ({ "tnum": true })
        }

        Text {
            id: totalLabel
            anchors.right: parent.right
            text: slider.formatTime(slider.length)
            color: slider.timeLabelColor
            opacity: slider.timeLabelOpacity
            font.family: slider.fontFamily
            font.pixelSize: slider.fontSize
            font.features: ({ "tnum": true })
        }
    }
    }

    // ── Live Broadcast Variant (replaces duration/seek bar cleanly) ───────
    Item {
        id: liveModeWrap
        anchors.fill: parent
        opacity: slider.isLive ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        Rectangle {
            id: liveLeftRail
            anchors.left: parent.left
            anchors.right: livePill.left
            anchors.rightMargin: Math.max(6, Math.round(slider.fontSize * 0.6))
            anchors.verticalCenter: livePill.verticalCenter
            height: 2
            radius: 1
            color: slider.trackColor
            opacity: Math.max(0.18, slider.trackOpacity)
        }

        Rectangle {
            id: livePill
            anchors.centerIn: parent
            height: Math.max(16, Math.round(slider.fontSize * 1.65))
            width: livePillRow.implicitWidth + Math.round(slider.fontSize * 1.2)
            radius: height / 2
            color: Qt.rgba(slider.liveAccentColor.r, slider.liveAccentColor.g, slider.liveAccentColor.b, 0.22 + 0.28 * slider.livePulse)
            border.width: 1
            border.color: Qt.rgba(slider.liveAccentColor.r, slider.liveAccentColor.g, slider.liveAccentColor.b, 0.45 + 0.50 * slider.livePulse)
            scale: 1.0 + 0.05 * slider.livePulse

            Row {
                id: livePillRow
                anchors.centerIn: parent
                spacing: Math.max(4, Math.round(slider.fontSize * 0.42))

                Rectangle {
                    id: liveDot
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(5, Math.round(slider.fontSize * 0.52))
                    height: width
                    radius: width / 2
                    color: slider.liveAccentColor

                    SequentialAnimation {
                        id: liveDotPulse
                        running: slider.isLive && slider.playing && slider.viewActive
                            && slider.visible && !slider.covered
                        loops: Animation.Infinite
                        NumberAnimation { target: liveDot; property: "opacity"
                            from: 1.0; to: 0.42; duration: 950; easing.type: Easing.InOutSine }
                        NumberAnimation { target: liveDot; property: "opacity"
                            from: 0.42; to: 1.0; duration: 950; easing.type: Easing.InOutSine }
                        onRunningChanged: if (!running) liveDot.opacity = 1.0
                    }
                    onVisibleChanged: if (!visible) opacity = 1.0
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: slider.liveLabel
                    color: slider.fillColor
                    font.family: slider.fontFamily
                    font.pixelSize: Math.max(8, Math.round(slider.fontSize * 0.92))
                    font.weight: Font.DemiBold
                }
            }
        }

        Rectangle {
            id: liveRightRail
            anchors.left: livePill.right
            anchors.leftMargin: Math.max(6, Math.round(slider.fontSize * 0.6))
            anchors.right: parent.right
            anchors.verticalCenter: livePill.verticalCenter
            height: 2
            radius: 1
            color: slider.trackColor
            opacity: Math.max(0.18, slider.trackOpacity)
        }
    }
}
