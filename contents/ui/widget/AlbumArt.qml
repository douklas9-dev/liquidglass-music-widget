import QtQuick
import QtQuick.Effects
import QtQuick.Window
import org.kde.kirigami as Kirigami

Item {
    id: art

    property string artUrl: ""
    property bool playing: false
    property real radius: 12
    property color fallbackColor: "#2c2c2e"
    property color fallbackIconColor: "#ffffff"
    // Set by FlipAlbumArt while a face transition is running: the
    // placeholder must not flash mid-flip (it returns the instant the
    // transition settles).
    property bool placeholderSuppressed: false
    // Natural image aspect ratio (width / height), updated when loaded.
    property real naturalAspectRatio: 1.0
    property string _natMeasuredUrl: ""
    readonly property bool _isLocalFile: art.artUrl.indexOf("file://") === 0
    // Placeholder shipped by main.qml when nothing is playing / no art:
    // render a plain translucent gray square instead of the opaque
    // music-note image.
    readonly property bool _isNoAlbumArt: art.artUrl.indexOf("no_album.png") >= 0
    readonly property bool _showGrayPlaceholder: _isNoAlbumArt || art.artUrl === ""
    // Adaptive high-sharpness decode: decode at 2x physical pixels (512..1024 px,
    // quantized to 128 px buckets) so mipmapped downsampling matches native crispness
    // without re-decoding on every layout-morph frame or bloating RAM on 4K covers.
    readonly property int _decodeW: Math.max(512, Math.min(1024, Math.ceil((art.width * art._dpr * 2) / 128) * 128))
    readonly property int _decodeH: Math.max(512, Math.min(1024, Math.ceil((art.height * art._dpr * 2) / 128) * 128))
    readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    // When rendered inside a frame whose aspect differs noticeably from the
    // image's natural ratio (> ~28%), switch to a blurred ambient backdrop +
    // PreserveAspectFit foreground so neither faces nor text get cropped.
    readonly property real _frameAR: width > 0 && height > 0 ? (width / height) : 1.0
    // Gate on the URL whose natural AR was measured (not on Image.status:
    // flipping fillMode on status feedback re-entered the binding and reset
    // the image status in a loop).
    readonly property bool _useAmbientFit: art.artUrl !== "" && art._natMeasuredUrl === art.artUrl
        && Math.max(_frameAR / Math.max(0.1, naturalAspectRatio),
                    naturalAspectRatio / Math.max(0.1, _frameAR)) > 1.28

    onArtUrlChanged: {
        if (artUrl === "") {
            naturalAspectRatio = 1.0
            _natMeasuredUrl = ""
        }
    }

    Item {
        id: coverComposite
        anchors.fill: parent
        visible: false
        layer.enabled: true
        layer.smooth: true
        layer.mipmap: true
        layer.textureSize: Qt.size(art._decodeW, art._decodeH)

        // Blurred ambient fill shown only for extreme aspect-ratio mismatches.
        Image {
            id: ambientImage
            anchors.fill: parent
            source: art._useAmbientFit ? art.artUrl : ""
            sourceSize.width: Math.max(128, Math.ceil(art.width * 0.35 / 128) * 128)
            sourceSize.height: Math.max(128, Math.ceil(art.height * 0.35 / 128) * 128)
            fillMode: Image.PreserveAspectCrop
            smooth: true
            visible: false
        }

        MultiEffect {
            anchors.fill: parent
            source: ambientImage
            visible: art._useAmbientFit
            blurEnabled: art._useAmbientFit
            blurMax: 32
            blur: 0.72
            saturation: 0.20
            brightness: -0.22
        }

        Image {
            id: coverImage
            anchors.fill: parent
            source: art.artUrl
            sourceSize.width: art._decodeW
            sourceSize.height: art._decodeH
            fillMode: art._useAmbientFit ? Image.PreserveAspectFit : Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            mipmap: true
            antialiasing: true
            // Keep remote HTTPS images cached; only bypass cache for overwritten file:// covers.
            cache: !art._isLocalFile
            onStatusChanged: {
                if (status === Image.Ready && implicitWidth > 0 && implicitHeight > 0
                        && (art._natMeasuredUrl !== art.artUrl
                            || !(art.naturalAspectRatio > 0))) {
                    // The fillMode flip below (ambient <-> crop via
                    // _useAmbientFit) can cycle this image through
                    // Loading, and a transient implicit size during that
                    // cycle can produce a NaN quotient. Never latch an
                    // invalid ratio: NaN makes every layout fall back to
                    // a square frame, and the measured-url guard would
                    // then block the correction forever.
                    var r = implicitWidth / implicitHeight
                    if (!(r > 0) || r === Infinity) {
                        r = paintedWidth / paintedHeight
                    }
                    if (r > 0 && r !== Infinity) {
                        art._natMeasuredUrl = art.artUrl
                        art.naturalAspectRatio = r
                    }
                }
            }
        }
    }

    Item {
        id: roundMask
        anchors.fill: parent
        layer.enabled: true
        // Physical-pixel 2x supersampling WITH layer.smooth + mipmap
        // so downsampling produces crisp, antialiased rounded corners.
        layer.smooth: true
        layer.mipmap: true
        layer.textureSize: Qt.size(Math.min(2048, Math.max(128, Math.ceil(width * art._dpr * 2 / 128) * 128)),
                                   Math.min(2048, Math.max(128, Math.ceil(height * art._dpr * 2 / 128) * 128)))
        visible: false

        Rectangle {
            anchors.fill: parent
            radius: Math.min(art.radius, width / 2, height / 2)
            color: "white"
            smooth: true
            antialiasing: true
        }
    }

    Rectangle {
        anchors.fill: parent
        color: art.fallbackColor
        radius: Math.min(art.radius, width / 2, height / 2)
        // Loading backdrop (and the truly-empty face): translucent
        // card-color square. The no-album placeholder image itself is
        // shown solid through the cover effect above it, as before.
        // Suppressed while FlipAlbumArt is loading/transitioning so it
        // never flashes as a third element between two covers.
        opacity: 0.3
        visible: !art.placeholderSuppressed && !art._isNoAlbumArt
            && (art._showGrayPlaceholder || coverImage.status !== Image.Ready)
    }

    // Hairline edge for the empty card, so its silhouette reads as a
    // glass tile even with a fully transparent fill.
    Rectangle {
        anchors.fill: parent
        radius: Math.min(art.radius, width / 2, height / 2)
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(art.fallbackColor.r, art.fallbackColor.g,
                              art.fallbackColor.b, 0.18)
        visible: art.artUrl === "" && !art.placeholderSuppressed
    }

    // Play/pause physical breathing: subtle shrink + soft desaturation &
    // delicate frosted inner rim while paused; gentle OutBack spring on play.
    scale: (art.artUrl !== "" && !art.playing) ? 0.97 : 1.0
    transformOrigin: Item.Center
    Behavior on scale {
        NumberAnimation {
            duration: art.playing ? 360 : 300
            easing.type: art.playing ? Easing.OutBack : Easing.OutCubic
            easing.overshoot: 0.9
        }
    }

    MultiEffect {
        anchors.fill: parent
        source: coverComposite
        smooth: true
        maskEnabled: true
        maskSource: roundMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
        visible: art.artUrl !== ""
    }

    // Watermark: the music note extracted from the original
    // no_album.png placeholder (theme icon names are unreliable here —
    // a missing name renders as a broken-image glyph).
    Image {
        anchors.centerIn: parent
        width: parent.width * 0.55
        height: parent.height * 0.55
        source: Qt.resolvedUrl("../icons/no_album_note.png")
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: 0.20
        visible: art.artUrl === "" && !art.placeholderSuppressed
    }

    Kirigami.Icon {
        anchors.centerIn: parent
        width: parent.width * 0.35
        height: parent.height * 0.35
        source: "media-optical-audio"
        color: art.fallbackIconColor
        opacity: 0.4
        visible: !art.placeholderSuppressed && !art._showGrayPlaceholder
            && coverImage.status === Image.Error
    }
}
