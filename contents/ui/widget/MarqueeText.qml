import QtQuick
import QtQuick.Effects

Item {
    id: marquee

    property string text: ""
    property real fontSize: 14
    property bool bold: false
    property int fontWeight: bold ? Font.DemiBold : Font.Normal
    property color textColor: "#ffffff"
    property string fontFamily: ""
    property real textOpacity: 1.0
    property int scrollSpeed: 22
    property int initialPause: 1800
    property int endPause: 1500
    property int maxLoops: 3
    property bool scrollEnabled: true
    property bool autoShrink: false
    property bool frozen: false
    property int horizontalAlignment: Text.AlignLeft

    clip: true

    TextMetrics {
        id: shrinkMetrics
        font.family: marquee.fontFamily
        font.pixelSize: marquee.fontSize
        font.weight: marquee.fontWeight
        text: marquee.text
    }

    readonly property real _effFontSize: {
        if (!marquee.autoShrink || marquee.width <= 0 || shrinkMetrics.advanceWidth <= marquee.width)
            return marquee.fontSize
        var ratio = marquee.width / Math.max(1, shrinkMetrics.advanceWidth)
        return Math.max(Math.round(marquee.fontSize * 0.60), Math.floor(marquee.fontSize * ratio * 0.98))
    }

    readonly property bool effectivelyVisible: {
        var item = marquee
        while (item) {
            if (!item.visible || item.opacity <= 0) return false
            item = item.parent
        }
        return true
    }

    // Fade edges only while the text actually scrolls (AlbumArt/roundMask
    // pattern above): the mask is one full-width gradient rectangle because
    // MultiEffect reads the mask alpha, so the fade zones (height * 0.4 at
    // each edge) go from opaque black to transparent at the very edge.
    readonly property bool _fadeActive: marquee.effectivelyVisible && label.needsScrolling && !frozen && !autoShrink
    readonly property bool _centered: horizontalAlignment === Text.AlignHCenter
    readonly property real _fadeRatio: width > 0
        ? Math.min(0.5, (height * 0.4) / width) : 0

    Item {
        id: textSource
        anchors.fill: parent
        visible: !marquee._fadeActive
        layer.enabled: marquee._fadeActive

        Text {
            id: label
            text: marquee.text
            textFormat: Text.PlainText
            font.pixelSize: marquee._effFontSize
            font.weight: marquee.fontWeight
            font.family: marquee.fontFamily
            color: marquee.textColor
            opacity: marquee.textOpacity
            elide: (needsScrolling || marquee.autoShrink) ? (marquee.autoShrink ? Text.ElideRight : Text.ElideNone) : Text.ElideRight
            width: needsScrolling ? implicitWidth : parent.width
            // Alignment only applies when the text fits; while scrolling, x is animated.
            horizontalAlignment: needsScrolling ? Text.AlignLeft : marquee.horizontalAlignment

            property bool needsScrolling: !marquee.autoShrink && marquee.scrollEnabled && implicitWidth > marquee.width

            x: 0

            SequentialAnimation on x {
                id: scrollAnim
                running: marquee.effectivelyVisible && label.needsScrolling && !marquee.frozen && !marquee.autoShrink
                loops: marquee.maxLoops

                PauseAnimation { duration: marquee.initialPause }

                NumberAnimation {
                    from: 0
                    to: -(label.implicitWidth - marquee.width)
                    // Guarded: with a collapsed/stopped widget the raw
                    // distance goes negative and Qt spams "duration < 0"
                    // even though the animation never runs. Min 300 ms.
                    duration: (label.needsScrolling && marquee.width > 0
                            && label.implicitWidth > marquee.width)
                        ? Math.max(300, (label.implicitWidth - marquee.width) * marquee.scrollSpeed)
                        : 0
                    easing.type: Easing.Linear
                }

                PauseAnimation { duration: marquee.endPause }

                NumberAnimation {
                    from: -(label.implicitWidth - marquee.width)
                    to: 0
                    duration: (label.needsScrolling && marquee.width > 0
                            && label.implicitWidth > marquee.width)
                        ? Math.max(300, (label.implicitWidth - marquee.width) * marquee.scrollSpeed)
                        : 0
                    easing.type: Easing.Linear
                }

                PauseAnimation { duration: marquee.endPause }
            }

            Connections {
                target: marquee
                function onTextChanged() {
                    scrollAnim.stop()
                    label.x = 0
                    if (!marquee.frozen && label.needsScrolling) scrollAnim.restart()
                }
                function onVisibleChanged() {
                    scrollAnim.stop()
                    label.x = 0
                    if (marquee.effectivelyVisible && label.needsScrolling && !marquee.frozen) scrollAnim.restart()
                }
                function onEffectivelyVisibleChanged() {
                    scrollAnim.stop()
                    label.x = 0
                    if (marquee.effectivelyVisible && label.needsScrolling && !marquee.frozen) scrollAnim.restart()
                }
                function onWidthChanged() {
                    scrollAnim.stop()
                    label.x = 0
                    if (!marquee.frozen && label.needsScrolling) scrollAnim.restart()
                }
            }
        }
    }

    Item {
        id: fadeMask
        anchors.fill: parent
        visible: false
        // The mask is only sampled while _fadeActive (maskEnabled
        // gates it in the MultiEffect), so only then does its texture
        // need to exist — in Bar/paused it stays freed.
        layer.enabled: marquee._fadeActive

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {
                    position: 0.0
                    color: marquee._centered ? Qt.rgba(0, 0, 0, 0) : "#000000"
                }
                GradientStop {
                    position: marquee._fadeRatio
                    color: "#000000"
                }
                GradientStop {
                    position: 1.0 - marquee._fadeRatio
                    color: "#000000"
                }
                GradientStop {
                    position: 1.0
                    color: Qt.rgba(0, 0, 0, 0)
                }
            }
        }
    }

    MultiEffect {
        anchors.fill: parent
        visible: marquee._fadeActive
        source: textSource
        maskEnabled: marquee._fadeActive
        maskSource: fadeMask
    }
}
