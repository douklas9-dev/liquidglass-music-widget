import QtQuick
import QtQuick.Window

// Adaptive album art transition host with unique choreographed transitions
// for every source -> target media orientation pair:
//   square    -> square    : classic 3D Y-axis card flip
//   landscape -> landscape : horizontal cinema slide + gentle scale
//   portrait  -> portrait  : vertical reel slide-up + gentle scale
//   square    -> landscape : horizontal expand cross-morph
//   landscape -> square    : horizontal contract cross-morph
//   square    -> portrait  : vertical elongate cross-morph
//   portrait  -> square    : vertical tuck cross-morph
//   landscape -> portrait  : subtle pivot-morph (+6 deg -> 0)
//   portrait  -> landscape : counter-pivot morph (-6 deg -> 0)
Item {
    id: flip

    property string artUrl: ""
    property bool playing: false
    property real radius: 12
    property color fallbackIconColor: "#ffffff"
    property int direction: 1
    // Optional metadata for the brief hover-hold peek pill (zero API calls).
    property bool peekEnabled: true
    property string metaTrack: ""
    property string metaArtist: ""
    property string metaAlbum: ""
    property int metaYear: 0
    property bool metaExplicit: false
    property string metaReleased: ""
    property string metaGenre: ""
    property var metaGenres: []
    property string fontFamily: ""
    property color foregroundColor: "#ffffff"
    property color cardBackgroundColor: "#1c1c1e"
    property real cardBackgroundAlpha: 0.55

    readonly property string _peekTitle: {
        var alb = (metaAlbum || "").trim()
        if (alb !== "") return alb
        return (metaTrack || "").trim()
    }
    readonly property string _peekYear: {
        if (metaYear > 0) return "" + metaYear
        var m = /^(\d{4})/.exec((metaReleased || "").trim())
        return m ? m[1] : ""
    }
    readonly property string _peekGenres: {
        var out = []
        if (metaGenres && metaGenres.length !== undefined) {
            for (var i = 0; i < metaGenres.length && out.length < 2; i++) {
                var g = ("" + metaGenres[i]).trim()
                if (g !== "" && out.indexOf(g) < 0) out.push(g)
            }
        }
        if (out.length === 0 && (metaGenre || "").trim() !== "")
            out.push(metaGenre.trim())
        return out.join(" · ")
    }
    readonly property string _peekDetail: {
        var parts = []
        var a = (metaArtist || "").trim()
        if (a !== "") parts.push(a)
        if (_peekYear !== "") parts.push(_peekYear)
        if (_peekGenres !== "") parts.push(_peekGenres)
        return parts.join(" · ")
    }
    readonly property bool _peekHasContent: _peekTitle !== "" || _peekDetail !== ""
    property bool _peekShown: false
    Timer {
        id: _peekTimer
        interval: 420
        repeat: false
        onTriggered: {
            if (flipHover.hovered && flip.peekEnabled && flip._peekHasContent && flip.artUrl !== "")
                flip._peekShown = true
        }
    }
    HoverHandler {
        id: flipHover
        onHoveredChanged: {
            if (hovered && flip.peekEnabled && flip._peekHasContent && flip.artUrl !== "") {
                _peekTimer.restart()
            } else {
                _peekTimer.stop()
                flip._peekShown = false
            }
        }
    }
    onPeekEnabledChanged: {
        if (!peekEnabled) {
            _peekTimer.stop()
            _peekShown = false
        }
    }
    on_PeekHasContentChanged: {
        if (!_peekHasContent) {
            _peekTimer.stop()
            _peekShown = false
        }
    }

    // Ratio reported to layouts for frame sizing. The instant a
    // transition starts _showingA already points at the incoming face,
    // whose own measurement may not have landed yet (default 1.0, or a
    // transient invalid value during its load cycle): reporting it
    // verbatim collapses the frame to square mid-transition. Prefer the
    // preloader's measured incoming ratio while transitioning, then the
    // front face once measured, then the outgoing face as a holdover.
    property real _incomingAR: 0
    readonly property real naturalAspectRatio: {
        var front = _showingA ? faceA : faceB
        var back = _showingA ? faceB : faceA
        if (_state === 2 && _incomingAR > 0)
            return _incomingAR
        if (front.artUrl !== "" && front._natMeasuredUrl === front.artUrl
                && front.naturalAspectRatio > 0)
            return front.naturalAspectRatio
        if (back.artUrl !== "" && back._natMeasuredUrl === back.artUrl
                && back.naturalAspectRatio > 0)
            return back.naturalAspectRatio
        return front.naturalAspectRatio > 0 ? front.naturalAspectRatio : 1.0
    }
    readonly property string mediaKind: _kindOf(naturalAspectRatio)

    function _kindOf(ar) {
        if (ar >= 1.25) return "landscape"
        if (ar <= 0.80) return "portrait"
        return "square"
    }

    property bool _showingA: true
    property int _state: 0 // 0=idle, 1=loading, 2=transitioning
    property string _pending: ""
    property int _pendingDir: 1
    property int _stampCounter: 0
    property string _faceACanonical: ""
    property string _faceBCanonical: ""
    property string _fromKind: "square"
    property string _toKind: "square"
    property real _prog: 1.0 // 0 = old face, 1 = new face
    property string _loadingStamped: ""
    // One-shot state changes must not restart transAnim from inside its own
    // completion callback: Qt ignores start() there and leaves state=2/prog=0
    // forever, freezing the old face on screen. Defer through a 0 ms Timer.
    property bool _ready: false
    property string _deferredUrl: ""
    property int _deferredDir: 1
    // True when nothing is playing (no track): placeholder arrivals then
    // apply immediately instead of waiting out the debounce below.
    property bool placeholderImmediate: false

    onPlaceholderImmediateChanged: {
        if (placeholderImmediate && _placeholderPending) {
            placeholderTimer.stop()
            var u = _pendingPlaceholderUrl
            var d = _pendingPlaceholderDir
            _placeholderPending = false
            _pendingPlaceholderUrl = ""
            _pendingPlaceholderDir = 1
            _processChange(u, d, true)
        }
    }

    // Placeholder arrivals (empty / no_album) are debounced: players often
    // publish the new track before its art URL, and main.qml drops to the
    // placeholder in between. Flipping to it would insert a third element
    // (album1 -> placeholder -> album2). Hold the current cover instead;
    // a real URL inside the window flips directly album1 -> album2, and
    // only a genuine stop/no-art settles onto the placeholder.
    property string _pendingPlaceholderUrl: ""
    property int _pendingPlaceholderDir: 1
    property bool _placeholderPending: false
    Timer {
        id: placeholderTimer
        interval: 900
        repeat: false
        onTriggered: {
            if (!flip._placeholderPending) return
            // A load/transition is in flight: it is the newer intent and
            // must finish first. Re-check shortly instead of forcing the
            // placeholder in as a third element mid-flip.
            if (flip._state !== 0) {
                placeholderTimer.interval = 250
                placeholderTimer.restart()
                return
            }
            placeholderTimer.interval = 900
            var u = flip._pendingPlaceholderUrl
            var d = flip._pendingPlaceholderDir
            flip._placeholderPending = false
            flip._pendingPlaceholderUrl = ""
            flip._pendingPlaceholderDir = 1
            flip._processChange(u, d, true)
        }
    }

    Timer {
        id: nextTransitionTimer
        interval: 0
        repeat: false
        onTriggered: {
            var u = flip._deferredUrl
            var d = flip._deferredDir
            flip._deferredUrl = ""
            flip._deferredDir = 1
            if (u !== "" && flip._state === 0 && flip.artUrl === u)
                flip._processChange(u, d)
        }
    }

    readonly property string _transKey: _fromKind + "->" + _toKind

    function _stamp(url) {
        // Only cache-bust local file:// covers (players overwrite the same path).
        // Never mutate http(s):// URLs — query params break signed CDNs and Qt's cache!
        if (!url || url.indexOf("file://") !== 0)
            return url
        _stampCounter++
        if (url.indexOf("?") >= 0)
            return url + "&_t=" + _stampCounter
        return url + "?_t=" + _stampCounter
    }

    function _faceOpacity(isA) {
        var isNew = (isA === _showingA)
        if (_state !== 2) return isNew ? 1.0 : 0.0
        if (_transKey === "square->square") {
            // Hard midpoint swap inside 3D flip.
            return isNew ? (_prog >= 0.5 ? 1.0 : 0.0) : (_prog < 0.5 ? 1.0 : 0.0)
        }
        return isNew ? _prog : (1.0 - _prog)
    }

    function _faceScaleX(isA) {
        var isNew = (isA === _showingA)
        if (_state !== 2) return 1.0
        var p = _prog
        switch (_transKey) {
            case "square->square":
                return Math.max(0.02, Math.abs(Math.cos(p * Math.PI)))
            case "square->landscape":
                return isNew ? (0.72 + 0.28 * p) : (1.0 + 0.14 * p)
            case "landscape->square":
                return isNew ? (1.16 - 0.16 * p) : (1.0 - 0.18 * p)
            case "landscape->landscape":
                return isNew ? (0.96 + 0.04 * p) : (1.0 - 0.04 * p)
            case "portrait->portrait":
                return isNew ? (0.96 + 0.04 * p) : (1.0 - 0.04 * p)
            case "square->portrait":
                return isNew ? (1.10 - 0.10 * p) : (1.0 - 0.14 * p)
            case "portrait->square":
                return isNew ? (0.86 + 0.14 * p) : (1.0 + 0.10 * p)
            case "landscape->portrait":
            case "portrait->landscape":
                return isNew ? (0.92 + 0.08 * p) : (1.0 - 0.08 * p)
            default:
                return 1.0
        }
    }

    function _faceScaleY(isA) {
        var isNew = (isA === _showingA)
        if (_state !== 2) return 1.0
        var p = _prog
        switch (_transKey) {
            case "square->portrait":
                return isNew ? (0.76 + 0.24 * p) : (1.0 + 0.12 * p)
            case "portrait->square":
                return isNew ? (1.14 - 0.14 * p) : (1.0 - 0.16 * p)
            case "square->landscape":
                return isNew ? (1.06 - 0.06 * p) : (1.0 - 0.06 * p)
            case "landscape->square":
                return isNew ? (0.92 + 0.08 * p) : (1.0 + 0.06 * p)
            case "landscape->landscape":
            case "portrait->portrait":
                return isNew ? (0.96 + 0.04 * p) : (1.0 - 0.04 * p)
            case "landscape->portrait":
            case "portrait->landscape":
                return isNew ? (0.92 + 0.08 * p) : (1.0 - 0.08 * p)
            default:
                return 1.0
        }
    }

    function _faceTx(isA) {
        var isNew = (isA === _showingA)
        if (_state !== 2) return 0
        var p = _prog
        var dir = _pendingDir >= 0 ? 1 : -1
        if (_transKey === "landscape->landscape")
            return isNew ? (1 - p) * width * 0.18 * -dir : p * width * 0.18 * dir
        return 0
    }

    function _faceTy(isA) {
        var isNew = (isA === _showingA)
        if (_state !== 2) return 0
        var p = _prog
        var dir = _pendingDir >= 0 ? 1 : -1
        if (_transKey === "portrait->portrait")
            return isNew ? (1 - p) * height * 0.16 * -dir : p * height * 0.16 * dir
        if (_transKey === "square->portrait")
            return isNew ? (1 - p) * height * 0.06 : 0
        return 0
    }

    function _faceRot(isA) {
        var isNew = (isA === _showingA)
        if (_state !== 2) return 0
        var p = _prog
        if (_transKey === "landscape->portrait")
            return isNew ? (1 - p) * 6 : -p * 6
        if (_transKey === "portrait->landscape")
            return isNew ? (1 - p) * -6 : p * 6
        return 0
    }

    Component.onCompleted: {
        if (artUrl !== "") {
            _faceACanonical = artUrl
            faceA.artUrl = _stamp(artUrl)
        }
        _ready = true
    }

    AlbumArt {
        id: faceA
        width: parent.width
        height: parent.height
        radius: flip.radius
        fallbackColor: flip.cardBackgroundColor
        placeholderSuppressed: flip._state !== 0
        playing: flip.playing
        fallbackIconColor: flip.fallbackIconColor
        opacity: flip._faceOpacity(true)
        visible: opacity > 0.005
        rotation: flip._faceRot(true)
        x: flip._faceTx(true)
        y: flip._faceTy(true)
        transform: Scale {
            origin.x: faceA.width / 2
            origin.y: faceA.height / 2
            xScale: flip._faceScaleX(true)
            yScale: flip._faceScaleY(true)
        }
    }

    AlbumArt {
        id: faceB
        width: parent.width
        height: parent.height
        radius: flip.radius
        fallbackColor: flip.cardBackgroundColor
        placeholderSuppressed: flip._state !== 0
        playing: flip.playing
        fallbackIconColor: flip.fallbackIconColor
        opacity: flip._faceOpacity(false)
        visible: opacity > 0.005
        rotation: flip._faceRot(false)
        x: flip._faceTx(false)
        y: flip._faceTy(false)
        transform: Scale {
            origin.x: faceB.width / 2
            origin.y: faceB.height / 2
            xScale: flip._faceScaleX(false)
            yScale: flip._faceScaleY(false)
        }
    }

    onArtUrlChanged: if (_ready) _processChange(artUrl, direction)

    function _processChange(url, dir, force) {
        var frontCanon = _showingA ? _faceACanonical : _faceBCanonical
        var backCanon  = _showingA ? _faceBCanonical : _faceACanonical

        var isPlaceholderUrl = (url === "" || url.indexOf("no_album.png") >= 0)
        if (!force && isPlaceholderUrl && !placeholderImmediate) {
            var frontIsReal = frontCanon !== "" && frontCanon.indexOf("no_album.png") < 0
            if (frontIsReal || _state === 2) {
                _pendingPlaceholderUrl = url
                _pendingPlaceholderDir = dir
                _placeholderPending = true
                placeholderTimer.interval = 900
                placeholderTimer.restart()
                return
            }
        }
        if (!isPlaceholderUrl) {
            placeholderTimer.stop()
            _placeholderPending = false
            _pendingPlaceholderUrl = ""
            _pendingPlaceholderDir = 1
        }

        if (url === "") {
            transAnim.stop()
            preloader.source = ""
            _loadingStamped = ""
            _state = 0
            _pending = ""
            _faceACanonical = ""
            _faceBCanonical = ""
            faceA.artUrl = ""
            faceB.artUrl = ""
            _fromKind = "square"
            _toKind = "square"
            _incomingAR = 0
            _prog = 1.0
            return
        }

        if (url === frontCanon && _state === 0)
            return

        // Reverting to the front cover while the back cover is still loading:
        // cancel the obsolete load instead of flipping onto a duplicate face.
        if (url === frontCanon && _state === 1) {
            preloader.source = ""
            _loadingStamped = ""
            _state = 0
            _pending = ""
            if (_showingA) { _faceBCanonical = ""; faceB.artUrl = "" }
            else { _faceACanonical = ""; faceA.artUrl = "" }
            return
        }

        // If a newer URL arrives while we are still LOADING the previous one,
        // immediately supersede the obsolete load so it can never flash or
        // overwrite the current track's cover.
        if (_state === 2) {
            _pending = url
            _pendingDir = dir
            return
        }

        _fromKind = flip.mediaKind
        _pendingDir = dir
        _pending = ""

        if (url === backCanon && backCanon !== "") {
            preloader.source = ""
            _loadingStamped = ""
            var cachedAR = _showingA ? faceB.naturalAspectRatio : faceA.naturalAspectRatio
            _incomingAR = cachedAR > 0 ? cachedAR : 0
            _toKind = _kindOf(cachedAR)
            _startTransition()
            return
        }

        var stamped = _stamp(url)
        if (_showingA) {
            _faceBCanonical = url
            faceB.artUrl = stamped
        } else {
            _faceACanonical = url
            faceA.artUrl = stamped
        }

        _state = 1
        _loadingStamped = stamped
        preloader.source = stamped
        // Source can resolve synchronously (cached/data URLs); guard on
        // _state===1 so onStatusChanged and this path never start twice.
        if (preloader.status === Image.Ready)
            _preloaderReady()
    }

    function _preloaderReady() {
        if (_state !== 1) return
        if (_pending !== "") {
            _state = 0
            var url = _pending
            var dir = _pendingDir
            _pending = ""
            _pendingDir = 1
            _processChange(url, dir)
            return
        }
        var ar = (preloader.implicitWidth > 0 && preloader.implicitHeight > 0)
            ? preloader.implicitWidth / preloader.implicitHeight : 1.0
        _incomingAR = ar > 0 ? ar : 0
        _toKind = _kindOf(ar)
        _startTransition()
    }

    function _startTransition() {
        _showingA = !_showingA
        _state = 2
        _prog = 0.0
        transAnim.duration = (_transKey === "square->square") ? 400
            : (_transKey === "landscape->portrait" || _transKey === "portrait->landscape") ? 380
            : 320
        transAnim.easing.type = (_transKey === "square->square") ? Easing.InOutQuad : Easing.OutQuart
        transAnim.start()
    }

    function _onTransitionComplete() {
        _state = 0
        _prog = 1.0
        preloader.source = ""
        if (_pending !== "") {
            _deferredUrl = _pending
            _deferredDir = _pendingDir
            _pending = ""
            _pendingDir = 1
            nextTransitionTimer.restart()
        }
    }

    Image {
        id: preloader
        visible: false
        source: ""
        asynchronous: true
        cache: source.toString().indexOf("file://") !== 0
        // Share the exact quantized 2x decode bucket with AlbumArt so Qt reuses
        // one cached pixmap with zero double decoding.
        sourceSize.width: Math.max(512, Math.min(1024, Math.ceil(((flip.width > 0 ? flip.width : 200) * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1) * 2) / 128) * 128))
        sourceSize.height: Math.max(512, Math.min(1024, Math.ceil(((flip.height > 0 ? flip.height : 200) * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1) * 2) / 128) * 128))
        smooth: true
        onStatusChanged: {
            if (flip._state !== 1) return
            // Guard against stale async callbacks from a superseded preload.
            if (flip._loadingStamped !== "" && source.toString() !== flip._loadingStamped)
                return
            if (status === Image.Ready) {
                flip._preloaderReady()
            } else if (status === Image.Error) {
                // Still complete the transition so the fallback icon shows instead
                // of freezing on the previous song's cover art!
                if (flip._pending !== "") {
                    flip._state = 0
                    var url2 = flip._pending
                    var dir2 = flip._pendingDir
                    flip._pending = ""
                    flip._pendingDir = 1
                    flip._processChange(url2, dir2)
                } else {
                    flip._toKind = "square"
                    flip._incomingAR = 1.0
                    flip._startTransition()
                }
            }
        }
    }

    // Contextual metadata peek pill: centered over the artwork, styled to
    // match interludeCountdownPill / scrubBubble. Shows album/track title
    // plus artist, year and genres when available (not just the album name).
    Rectangle {
        id: metaPeekPill
        z: 5
        readonly property real _pad: Math.max(8, Math.round(flip.width * 0.06))
        readonly property real _maxW: Math.max(44, flip.width - _pad * 2)
        readonly property int _titlePx: Math.max(11, Math.min(16, Math.round(Math.min(flip.width, flip.height) * 0.078)))
        readonly property int _detailPx: Math.max(9, Math.min(13, Math.round(Math.min(flip.width, flip.height) * 0.060)))
        readonly property real _innerW: width - 18
        anchors.centerIn: parent
        width: Math.min(_maxW, Math.max(44,
            Math.max(metaPeekTitleMetrics.advanceWidth + (flip.metaExplicit ? 22 : 0),
                     metaPeekDetailMetrics.advanceWidth) + 18))
        height: metaPeekColumn.implicitHeight + 13
        radius: height / 2
        color: Qt.rgba(flip.cardBackgroundColor.r, flip.cardBackgroundColor.g,
                       flip.cardBackgroundColor.b, flip.cardBackgroundAlpha)
        opacity: (flip._peekShown && flip.peekEnabled && flip._peekHasContent) ? 1 : 0
        scale: (flip._peekShown && flip.peekEnabled) ? 1.0 : 0.94
        transformOrigin: Item.Center
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

        TextMetrics {
            id: metaPeekTitleMetrics
            font.family: flip.fontFamily
            font.pixelSize: metaPeekPill._titlePx
            font.weight: Font.DemiBold
            text: flip._peekTitle
        }
        TextMetrics {
            id: metaPeekDetailMetrics
            font.family: flip.fontFamily
            font.pixelSize: metaPeekPill._detailPx
            font.weight: Font.Medium
            text: flip._peekDetail
        }

        Column {
            id: metaPeekColumn
            anchors.centerIn: parent
            width: metaPeekPill._innerW
            spacing: 2

            Row {
                width: parent.width
                spacing: 5
                visible: flip._peekTitle !== ""

                Text {
                    width: parent.width - (flip.metaExplicit ? 19 : 0)
                    text: flip._peekTitle
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: flip.foregroundColor
                    font.family: flip.fontFamily
                    font.pixelSize: metaPeekPill._titlePx
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    visible: flip.metaExplicit
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14
                    height: 14
                    radius: 2
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(flip.foregroundColor.r, flip.foregroundColor.g,
                                          flip.foregroundColor.b, 0.65)
                    Text {
                        anchors.centerIn: parent
                        text: "E"
                        color: flip.foregroundColor
                        font.family: flip.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Bold
                    }
                }
            }

            Text {
                width: parent.width
                visible: flip._peekDetail !== ""
                text: flip._peekDetail
                textFormat: Text.PlainText
                elide: Text.ElideRight
                maximumLineCount: 1
                color: flip.foregroundColor
                opacity: 0.82
                font.family: flip.fontFamily
                font.pixelSize: metaPeekPill._detailPx
                font.weight: Font.Medium
            }
        }
    }

    SequentialAnimation {
        id: transAnim
        property int duration: 360
        property alias easing: progAnim.easing

        NumberAnimation {
            id: progAnim
            target: flip
            property: "_prog"
            from: 0.0
            to: 1.0
            duration: transAnim.duration
            easing.type: Easing.OutQuart
        }
        ScriptAction {
            script: flip._onTransitionComplete()
        }
    }
}
