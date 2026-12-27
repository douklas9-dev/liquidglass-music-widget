import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Window

Item {
    id: layout

    required property QtObject colors
    property real cornerRadius: 24
    property real roundness: 7.5
    property string fontFamily: ""
    property string track: ""
    property string artist: ""
    property bool artistLogoEnabled: true
    property var artistLogos: []
    property string artistThumbUrl: ""
    property var logoChooserCandidates: []
    property int logoChooserChosenIdx: -1
    property bool logoChooserLoading: false
    property int extraArtistCount: 0
    property string extraArtistNames: ""
    property string album: ""
    property string albumArt: ""
    property int flipDirection: 1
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
    property bool artworkMetaPeek: true
    property bool voiceBarsEnabled: true
    property bool voiceBarsSolo: false
    property bool voiceDrawOn: false
    property bool lyricsWordEmphasis: true
    property bool lyricsDynamicVoiceAccent: true
    property bool lyricsSectionCue: true
    property real position: 0
    property real length: 0
    property color accentColor: "#ffffff"
    property var formatTime: function(us) { return "" }
    property color lyricsAccentColor: Qt.rgba(1, 1, 1, 0.35)
    property bool lyricsActive: false
    property var syncedLyrics: []
    property string plainLyrics: ""
    property int lyricsState: 0
    property real lyricsPositionMs: 0
    property bool lyricsBlur: true
    property bool covered: false
    property bool lyricsBlurPast: false
    property int lyricsScrollMs: 260
    property real lyricsBlurStrength: 1.0
    property bool lyricsKaraoke: true
    property real lyricsActiveOpacity: 1.0
    property real lyricsInactiveOpacity: 0.40
    property bool showTrackTitleInLyrics: true
    property bool lyricsButtonShowLabel: true
    property bool lyricsSoftEdge: true
    property int lyricsInterludeSecs: 7
    property int lyricsLineAdvanceMs: 200
    property int lyricsAlignPct: 0
    property real lyricsFontSizeFactor: 0.055
    property var writers: []
    property string lyricsSource: ""
    property int lyricsYear: 0
    property var lyricsFeatured: []
    property string lyricsReleased: ""
    property var lyricsExplicit: null
    property var lyricsGenres: []
    property string lyricsColor: ""
    property bool lyricsInterludeDots: true
    property bool lyricsEndCard: true
    property bool lyricsEndCardAlways: false
    property int lyricsEndCardDetails: 1
    property bool lyricsScrub: true
    property bool lyricsSectionTicks: true
    property bool lyricsTrackFade: true

    signal togglePlaying()
    signal nextTrack()
    signal previousTrack()
    signal seek(real positionUs)
    signal seekLyric(real positionUs)
    signal toggleLyrics()
    signal retryLyrics()
    signal artistLogoBboxComputed(string artistKey, string url, var bbox)
    signal logoChoiceRequested(string artistKey, string artistName, int slotIdx)
    signal logoChoiceSelected(string artistKey, int choiceIdx)

    readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    readonly property real _m: Math.round(Math.min(width, height) * 0.08)
    readonly property real _s: Math.min(width, height)
    readonly property real _bgArtRadius: Math.min(layout.cornerRadius, Math.min(width, height) * 0.22)
    // Natural cover aspect ratio (updated once per URL) to adapt layout for
    // non-square media (YouTube 16:9, TikTok/Shorts 9:16) without heavy cropping.
    property real _natAR: 1.0
    property string _natARUrl: ""
    readonly property bool _isNonSquareMedia: layout.adaptiveMediaArt && layout.albumArt !== ""
        && (_natAR >= 1.25 || _natAR <= 0.80)
    onAlbumArtChanged: {
        if (albumArt === "" || albumArt.indexOf("no_album.png") >= 0) {
            _natAR = 1.0
            _natARUrl = ""
        }
    }

    // Track-change fade (W7): art and lyrics title dip to 0.35 for a
    // single 180 ms shot, then back to 1 (no repeated timers). First
    // assignment (startup) does not fade.
    property bool _artFadeDim: false
    property string _prevTrackForFade: ""
    onTrackChanged: {
        if (_prevTrackForFade !== "" && track !== "") {
            _artFadeDim = true
            _trackFadeTimer.restart()
            _titleDipAnim.restart()
        }
        _prevTrackForFade = track
    }
    Timer {
        id: _trackFadeTimer
        interval: 180
        onTriggered: layout._artFadeDim = false
    }
    // Title dip (micro-interaction): on track change the title row
    // dips to 0.4 (50 ms) and recovers to 1 (130 ms), multiplied into
    // the title containers' opacity (the art keeps the _fadeOpacity
    // shot above).
    property real _titleDip: 1
    SequentialAnimation {
        id: _titleDipAnim
        NumberAnimation { target: layout; property: "_titleDip"; to: 0.4; duration: 50; easing.type: Easing.OutCubic }
        NumberAnimation { target: layout; property: "_titleDip"; to: 1.0; duration: 130; easing.type: Easing.OutCubic }
    }
    readonly property real _fadeOpacity: (_artFadeDim && lyricsTrackFade) ? 0.35 : 1.0
    readonly property int _headerFontPx: Math.max(10, Math.round(_s * lyricsFontSizeFactor))

    clip: true

    onCornerRadiusChanged: squircleMask.requestPaint()
    onRoundnessChanged: squircleMask.requestPaint()
    onWidthChanged: squircleMask.requestPaint()
    onHeightChanged: squircleMask.requestPaint()

    // ── Normal content (fades out in lyrics mode) ───────────────────────────────
    Item {
        id: normalContent
        anchors.fill: parent

        opacity: layout.lyricsActive ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutQuart } }

        // Album art as full background with gradient fade-out toward bottom
        Item {
            id: bgArtContainer
            anchors.fill: parent
            visible: layout.albumArt !== ""
            opacity: layout._fadeOpacity
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            Item {
                id: bgArtSource
                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.smooth: true
                layer.mipmap: true
                layer.textureSize: Qt.size(Math.min(1024, Math.max(2, Math.ceil(width * layout._dpr * 2))),
                                           Math.min(1024, Math.max(2, Math.ceil(height * layout._dpr * 2))))

                Image {
                    id: bgRawImage
                    anchors.fill: parent
                    source: layout.albumArt
                    sourceSize.width: Math.max(512, Math.min(1024, Math.ceil((bgArtSource.width * layout._dpr * 2) / 128) * 128))
                    sourceSize.height: Math.max(512, Math.min(1024, Math.ceil((bgArtSource.height * layout._dpr * 2) / 128) * 128))
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    mipmap: true
                    antialiasing: true
                    visible: opacity > 0.005
                    opacity: layout._isNonSquareMedia ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutQuart } }
                    onStatusChanged: {
                        if (status === Image.Ready && implicitWidth > 0 && implicitHeight > 0
                                && layout._natARUrl !== layout.albumArt) {
                            layout._natARUrl = layout.albumArt
                            layout._natAR = implicitWidth / implicitHeight
                        }
                    }
                }

                // Soft ambient backdrop shown when playing 16:9 / 9:16 media so
                // the uncropped floating thumbnail below sits naturally in glass.
                Image {
                    id: bgAmbientSrc
                    anchors.fill: parent
                    source: layout._isNonSquareMedia ? layout.albumArt : ""
                    sourceSize.width: Math.max(128, Math.ceil(bgArtSource.width * 0.35 / 128) * 128)
                    sourceSize.height: Math.max(128, Math.ceil(bgArtSource.height * 0.35 / 128) * 128)
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    visible: false
                }

                MultiEffect {
                    anchors.fill: parent
                    source: bgAmbientSrc
                    opacity: layout._isNonSquareMedia ? 1 : 0
                    visible: opacity > 0.005
                    Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutQuart } }
                    blurEnabled: visible
                    blurMax: 48
                    blur: 0.78
                    saturation: 0.22
                    brightness: -0.22
                }

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0;  color: Qt.rgba(0, 0, 0, layout._isNonSquareMedia ? 0.30 : 0.25) }
                        GradientStop { position: 0.38; color: Qt.rgba(0, 0, 0, layout._isNonSquareMedia ? 0.42 : 0.45) }
                        GradientStop { position: 0.78; color: Qt.rgba(0, 0, 0, 0.86) }
                        GradientStop { position: 1.0;  color: Qt.rgba(0, 0, 0, 0.96) }
                    }
                }
            }

            Item {
                id: bgArtMask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.smooth: true
                layer.mipmap: true
                layer.textureSize: Qt.size(Math.min(2048, Math.max(2, Math.ceil(width * layout._dpr * 2))),
                                           Math.min(2048, Math.max(2, Math.ceil(height * layout._dpr * 2))))

                Canvas {
                    id: squircleMask
                    anchors.fill: parent

                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.reset()

                        var w = width, h = height
                        var r = Math.min(layout.cornerRadius, w / 2, h / 2)
                        var n = Math.max(layout.roundness, 2.0)
                        var steps = 48

                        // Trace the superellipse corner arc matching the shader's SDF:
                        //   q = abs(p) - b + r; corner boundary: (qx^n + qy^n)^(1/n) = r
                        // Parametrically: qx = r*cos(t)^(2/n), qy = r*sin(t)^(2/n)
                        function cornerX(t) { return r * Math.pow(Math.abs(Math.cos(t)), 2.0 / n) }
                        function cornerY(t) { return r * Math.pow(Math.abs(Math.sin(t)), 2.0 / n) }

                        ctx.beginPath()

                        // Start at top-left corner, top tangent point
                        ctx.moveTo(r, 0)

                        // Top edge
                        ctx.lineTo(w - r, 0)

                        // Top-right corner: from (w-r, 0) to (w, r)
                        for (var i = 1; i <= steps; i++) {
                            var t = (1 - i / steps) * Math.PI / 2
                            ctx.lineTo(w - r + cornerX(t), r - cornerY(t))
                        }

                        // Right edge
                        ctx.lineTo(w, h - r)

                        // Bottom-right corner: from (w, h-r) to (w-r, h)
                        for (var i = 1; i <= steps; i++) {
                            var t = (1 - i / steps) * Math.PI / 2
                            ctx.lineTo(w - r + cornerY(t), h - r + cornerX(t))
                        }

                        // Bottom edge
                        ctx.lineTo(r, h)

                        // Bottom-left corner: from (r, h) to (0, h-r)
                        for (var i = 1; i <= steps; i++) {
                            var t = (1 - i / steps) * Math.PI / 2
                            ctx.lineTo(r - cornerX(t), h - r + cornerY(t))
                        }

                        // Left edge
                        ctx.lineTo(0, r)

                        // Top-left corner: from (0, r) to (r, 0)
                        for (var i = 1; i <= steps; i++) {
                            var t = (1 - i / steps) * Math.PI / 2
                            ctx.lineTo(r - cornerY(t), r - cornerX(t))
                        }

                        ctx.closePath()
                        ctx.fillStyle = "white"
                        ctx.fill()
                    }
                }
            }

            MultiEffect {
                anchors.fill: parent
                source: bgArtSource
                smooth: true
                maskEnabled: true
                maskSource: bgArtMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
                visible: layout.albumArt !== ""
            }

        }

        // Fallback icon when no album art
        Item {
            anchors.fill: parent
            visible: layout.albumArt === ""

            Rectangle {
                anchors.centerIn: parent
                width: layout._s * 0.3
                height: width
                radius: width * 0.15
                color: layout.colors.foreground
                opacity: 0.08
            }
        }

        // Content overlay
        Item {
            id: content
            anchors.fill: parent
            anchors.margins: layout._m

            // Floating uncropped rounded thumbnail for horizontal/vertical media.
            Item {
                id: floatingMediaSlot
                anchors.top: parent.top
                anchors.topMargin: Math.round(layout._s * 0.085)
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: infoCol.top
                anchors.bottomMargin: Math.round(layout._s * 0.04)
                opacity: layout._isNonSquareMedia ? layout._fadeOpacity : 0
                scale: layout._isNonSquareMedia ? 1.0 : 0.94
                transformOrigin: Item.Center
                visible: opacity > 0.005
                Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutQuart } }
                Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutQuart } }

                readonly property real _clampedAR: Math.max(0.52, Math.min(1.85, layout._natAR))
                readonly property real _availH: Math.max(24, height - Math.round(layout._s * 0.04))
                readonly property real _availW: Math.max(24, width)
                readonly property real _fitH: Math.min(_availH, _availW / _clampedAR)
                readonly property real _fitW: _fitH * _clampedAR

                FlipAlbumArt {
                                        placeholderImmediate: layout.track === ""
anchors.centerIn: parent
                    width: floatingMediaSlot._fitW
                    height: floatingMediaSlot._fitH
                    Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutQuart } }
                    Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.OutQuart } }
                    artUrl: layout._isNonSquareMedia ? layout.albumArt : ""
                    playing: layout.isPlaying
                    radius: Math.max(8, Math.round(Math.min(width, height) * 0.10))
                    Behavior on radius { NumberAnimation { duration: 300; easing.type: Easing.OutQuart } }
                    fallbackIconColor: layout.colors.foreground
                    direction: layout.flipDirection
                    metaAlbum: layout.album
                    metaTrack: layout.track
                    metaArtist: layout.artist
                    metaReleased: layout.lyricsReleased
                    metaGenres: layout.lyricsGenres
                    peekEnabled: layout.artworkMetaPeek
                    metaYear: layout.lyricsYear
                    metaExplicit: layout.lyricsExplicit === true
                    metaGenre: (layout.lyricsGenres && layout.lyricsGenres.length > 0) ? layout.lyricsGenres[0] : ""
                    fontFamily: layout.fontFamily
                    foregroundColor: layout.colors.lyricsForeground
                    cardBackgroundColor: layout.colors.cardBackground
                    cardBackgroundAlpha: layout.colors.cardBackgroundOpacity
                }
            }

            Item {
                id: infoCol
                readonly property bool _logoActive: artistIdentity.hasAnyLogo
                readonly property real _gap: _logoActive ? Math.round(layout._s * 0.020) : 2
                readonly property real _trackH: Math.round(layout._s * 0.0735) + 4
                readonly property real _artistLogoMaxH: Math.max(22, Math.round(layout._s * 0.12))
                readonly property real _logoSlotH: artistIdentity.displayHeight

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: controls.top
                anchors.bottomMargin: Math.round(layout._s * 0.042)
                height: _trackH + _gap + _logoSlotH
                opacity: layout._titleDip

                Behavior on height {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                // Consistent hierarchy: song title first, artist logo(s) or text below.
                MarqueeText {
                    id: trackMarquee
                    frozen: !layout.isPlaying
                    width: parent.width
                    height: infoCol._trackH
                    y: 0
                    text: layout.track || i18n("Not Playing")
                    fontSize: Math.max(13, Math.round(layout._s * 0.068))
                    fontWeight: Font.DemiBold
                    fontFamily: layout.fontFamily
                    textColor: layout.accentColor
                    autoShrink: layout.titleAutoShrink
                    scrollSpeed: layout.titleScrollSpeed
                    horizontalAlignment: Text.AlignHCenter
                }

                ArtistLogoGroup {
                    id: artistIdentity
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.round(parent.width * 0.90)
                    maxWidth: width
                    logoHeight: infoCol._artistLogoMaxH
                    y: infoCol._trackH + infoCol._gap
                    logoEnabled: layout.artistLogoEnabled
                    logos: layout.artistLogos
                    artistThumbUrl: layout.artistThumbUrl
                    viewportHeight: layout.height
                    chooserCandidates: layout.logoChooserCandidates
                    chooserChosenIdx: layout.logoChooserChosenIdx
                    chooserLoading: layout.logoChooserLoading
                    accentColor: layout.accentColor
                    onLogoClicked: function(k, n, s) { layout.logoChoiceRequested(k, n, s) }
                    onLogoChosen: function(k, i) { layout.logoChoiceSelected(k, i) }
                    extraArtistCount: layout.extraArtistCount
                    extraArtistNames: layout.extraArtistNames
                    artistName: layout.artist
                    fontSize: Math.max(9, Math.round(layout._s * 0.0494))
                    fontWeight: Font.Medium
                    fontFamily: layout.fontFamily
                    textColor: layout.colors.musicSecondary
                    foregroundColor: layout.colors.lyricsForeground
                    horizontalAlignment: Text.AlignHCenter
                    frozen: !layout.isPlaying
                    onBboxComputed: function(artistKey, url, bbox) { layout.artistLogoBboxComputed(artistKey, url, bbox) }
                }
            }

            Row {
                id: controls
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Math.round(layout._s * 0.025)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Math.round(layout._s * 0.05)

                // Play keeps strong visual weight; prev/next scale harmonically.
                readonly property real _iconSize: Math.max(20, Math.round(layout._s * 0.11))
                readonly property real _skipIconSize: Math.round(_iconSize / 1.45)
                readonly property real _rowH: _iconSize * 1.55


                ControlButton {
                    pressShift: -1
                    iconSource: Qt.resolvedUrl("../icons/previous.svg")
                    iconColor: layout.colors.foreground
                    iconSize: controls._skipIconSize
                    height: controls._rowH
                    enabled: layout.canGoPrevious
                    opacity: layout.canGoPrevious ? 0.75 : 0.3
                    onClicked: layout.previousTrack()
                }

                Item {
                    id: playMorph
                    readonly property real _iconSize: controls._iconSize
                    implicitWidth: _iconSize * 1.6
                    implicitHeight: controls._rowH
                    width: implicitWidth
                    height: controls._rowH
                    enabled: (layout.canPlay || layout.canPause)
                    opacity: (layout.canPlay || layout.canPause) ? 1.0 : 0.3

                    Item {
                        anchors.centerIn: parent
                        width: playMorph._iconSize
                        height: playMorph._iconSize
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: layout.colors.foreground
                        }

                        Image {
                            anchors.fill: parent
                            source: Qt.resolvedUrl("../icons/pause.svg")
                            sourceSize: Qt.size(Math.ceil(playMorph._iconSize * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)),
                                                Math.ceil(playMorph._iconSize * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)))
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            opacity: layout.isPlaying ? 1 : 0
                            scale: layout.isPlaying ? 1 : 0.85
                            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }

                        Image {
                            anchors.fill: parent
                            source: Qt.resolvedUrl("../icons/play.svg")
                            sourceSize: Qt.size(Math.ceil(playMorph._iconSize * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)),
                                                Math.ceil(playMorph._iconSize * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)))
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            opacity: layout.isPlaying ? 0 : 1
                            scale: layout.isPlaying ? 0.85 : 1
                            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: playMorph.enabled
                        cursorShape: Qt.PointingHandCursor
                        onClicked: layout.togglePlaying()
                    }
                }

                ControlButton {
                    pressShift: 1
                    iconSource: Qt.resolvedUrl("../icons/next.svg")
                    iconColor: layout.colors.foreground
                    iconSize: controls._skipIconSize
                    height: controls._rowH
                    enabled: layout.canGoNext
                    opacity: layout.canGoNext ? 0.75 : 0.3
                    onClicked: layout.nextTrack()
                }

            }
        }

        // Bottom progress hairline (normal view only; the lyrics view
        // already carries its own progress strip). Inset by the art radius
        // so it ends where the bottom edge straightens out.
        Item {
            id: squareProgress
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: layout._bgArtRadius
            anchors.rightMargin: layout._bgArtRadius
            height: Math.max(2, Math.round(layout._s * 0.01))
            visible: !layout.lyricsActive

            // I1: drags only preview (_scrubRatio); the seek fires
            // exactly once on release, never during the drag.
            property var _scrubRatio: null
            readonly property real _ratio: _scrubRatio !== null ? _scrubRatio
                : (layout.length > 0
                    ? Math.max(0, Math.min(1, layout.position / layout.length)) : 0)

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: layout.colors.foreground
                opacity: layout.isLive ? 0 : 0.15
                Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * squareProgress._ratio
                radius: height / 2
                color: layout.accentColor
                opacity: layout.isLive ? 0 : 0.55
                Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                Behavior on width {
                    enabled: !squareProgressMouse.pressed
                    NumberAnimation { duration: 200 }
                }
            }

            Rectangle {
                id: squareLivePill
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 2
                height: Math.max(15, Math.round(layout._s * 0.068))
                width: squareLiveRow.implicitWidth + 12
                radius: height / 2
                readonly property real _lp: Math.max(0, Math.min(1, (1.0 - layout._titleDip) / 0.6))
                color: Qt.rgba(layout.colors.cardBackground.r, layout.colors.cardBackground.g,
                               layout.colors.cardBackground.b, layout.colors.cardBackgroundOpacity)
                border.width: _lp > 0.02 ? 1 : 0
                border.color: Qt.rgba(layout.colors.accentRed.r, layout.colors.accentRed.g,
                                      layout.colors.accentRed.b, _lp * 0.85)
                scale: 1.0 + 0.05 * _lp
                opacity: layout.isLive ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                Row {
                    id: squareLiveRow
                    anchors.centerIn: parent
                    spacing: 4

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 5
                        height: 5
                        radius: 2.5
                        id: squareLiveDot
                        color: layout.colors.accentRed
                        SequentialAnimation {
                            running: layout.isLive && layout.isPlaying && squareLivePill.visible
                                && !layout.covered && !layout.lyricsActive
                            loops: Animation.Infinite
                            NumberAnimation { target: squareLiveDot; property: "opacity"
                                from: 1.0; to: 0.42; duration: 950; easing.type: Easing.InOutSine }
                            NumberAnimation { target: squareLiveDot; property: "opacity"
                                from: 0.42; to: 1.0; duration: 950; easing.type: Easing.InOutSine }
                            onRunningChanged: if (!running) squareLiveDot.opacity = 1.0
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: i18n("Live")
                        color: layout.colors.foreground
                        font.family: layout.fontFamily
                        font.pixelSize: Math.max(8, Math.round(layout._s * 0.036))
                        font.weight: Font.DemiBold
                    }
                }
            }

            MouseArea {
                id: squareProgressMouse
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Math.round(layout._s * 0.06)
                enabled: !layout.isLive && layout.canSeek && layout.length > 0
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                onPressed: function(mouse) { _previewTo(mouse.x) }
                onPositionChanged: function(mouse) {
                    if (pressed) _previewTo(mouse.x)
                }
                onReleased: {
                    if (squareProgress._scrubRatio !== null)
                        layout.seek(squareProgress._scrubRatio * layout.length)
                    squareProgress._scrubRatio = null
                }
                onCanceled: {
                    squareProgress._scrubRatio = null
                }

                function _previewTo(mx) {
                    squareProgress._scrubRatio = Math.max(0, Math.min(1, mx / width))
                }
            }
        }
    }

    // ── Lyrics view (fades in, covers full widget) ─────────────────────────────
    Item {
        id: lyricsView
        anchors.fill: parent

        opacity: layout.lyricsActive ? 1 : 0
        scale: layout.lyricsActive ? 1 : 0.96
        visible: opacity > 0
        transformOrigin: Item.Center
        Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutQuart } }
        Behavior on scale   { NumberAnimation { duration: 280; easing.type: Easing.OutQuart } }


        Row {
            id: lyricsHeaderRow
            x: layout._m + Math.round(layout._headerFontPx * 0.6)
            y: layout._m + (lyricsBtn.height - lyricsTitle.height) / 2
            width: layout.width - layout._m - lyricsBtn.width
                - Math.round(layout._headerFontPx * 0.65) - x
            spacing: Math.round(layout._headerFontPx * 0.35)
            visible: layout.lyricsActive && layout.showTrackTitleInLyrics && layout.track !== ""
            opacity: (lyricsSlv.userScrollingView ? 0.38 : 1) * layout._titleDip
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            MarqueeText {
                frozen: !layout.isPlaying || lyricsSlv.userScrollingView
                id: lyricsTitle
                width: parent.width - (lyricsArtist.visible
                    ? lyricsArtist.width + parent.spacing : 0)
                height: Math.max(18, Math.round(layout._s * 0.07))
                text: layout.track
                fontSize: Math.max(12, Math.round(layout._s * 0.055))
                fontWeight: Font.DemiBold
                fontFamily: layout.fontFamily
                textColor: layout.accentColor
                horizontalAlignment: Text.AlignLeft
            }

            Text {
                id: lyricsArtist
                visible: text !== ""
                text: {
                    var a = layout.artist ? layout.artist.trim() : ""
                    var tt = layout.track ? layout.track : ""
                    return (a !== "" && tt.toLowerCase().indexOf(a.toLowerCase()) < 0)
                        ? "— " + a : ""
                }
                width: Math.min(implicitWidth, parent.width * 0.42)
                color: layout.colors.musicSecondary
                font.pixelSize: Math.round(layout._headerFontPx * 0.62)
                font.weight: Font.Medium
                font.family: layout.fontFamily
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        SyncedLyricsView {
            id: lyricsSlv
            anchors.fill: parent
            anchors.topMargin: lyricsBtn.height + layout._m
                + (lyricsHeaderRow.visible ? Math.round(layout._s * 0.02) : 0)
            anchors.leftMargin: layout._m
            anchors.rightMargin: layout._m
            anchors.bottomMargin: layout._m
            colors: layout.colors
            syncedLyrics: layout.syncedLyrics
            plainLyrics: layout.plainLyrics
            lyricsState: layout.lyricsState
            metaWriters: layout.writers
            metaSource: layout.lyricsSource
            metaYear: layout.lyricsYear
            metaFeatured: layout.lyricsFeatured
            metaReleased: layout.lyricsReleased
            metaExplicit: layout.lyricsExplicit
            metaGenres: layout.lyricsGenres
            metaColor: layout.lyricsColor
            interludeDotsEnabled: layout.lyricsInterludeDots
            endCardEnabled: layout.lyricsEndCard
            endCardAlways: layout.lyricsEndCardAlways
            endCardDetails: layout.lyricsEndCardDetails
            voiceBarsEnabled: layout.voiceBarsEnabled
            voiceBarsSolo: layout.voiceBarsSolo
            voiceDrawOn: layout.voiceDrawOn
            scrubEnabled: layout.lyricsScrub
            sectionTicksEnabled: layout.lyricsSectionTicks
            wordEmphasisEnabled: layout.lyricsWordEmphasis
            dynamicVoiceAccentEnabled: layout.lyricsDynamicVoiceAccent
            sectionCueEnabled: layout.lyricsSectionCue
            accentColor: layout.accentColor
            formatTime: layout.formatTime
            metaTrack: layout.track
            metaArtist: layout.artist
            metaAlbum: layout.album
            currentPositionMs: layout.lyricsPositionMs
            lyricsShown: layout.lyricsActive
            progress01: layout.length > 0 ? layout.position / layout.length : 0
            songDurationMs: layout.length / 1000
            fontFamily: layout.fontFamily
            baseFontSize: Math.max(10, Math.round(layout._s * layout.lyricsFontSizeFactor))
            blurEnabled: layout.lyricsBlur
            covered: layout.covered
            blurPastEnabled: layout.lyricsBlurPast
            scrollDurationMs: layout.lyricsScrollMs
            blurStrength: layout.lyricsBlurStrength
            karaokeEnabled: layout.lyricsKaraoke
            playing: layout.isPlaying
            softEdge: layout.lyricsSoftEdge
            interludeSecs: layout.lyricsInterludeSecs
            lineAdvanceMs: layout.lyricsLineAdvanceMs
            alignPct: layout.lyricsAlignPct
            activeOpacity: layout.lyricsActiveOpacity
            inactiveOpacity: layout.lyricsInactiveOpacity
            onSeekTo: function(posUs) { layout.seek(posUs) }
            onSeekLyricTo: function(posUs) { layout.seekLyric(posUs) }
            onRetryLyrics: layout.retryLyrics()
        }
    }

    // ── Single persistent lyrics button (always on top, fixed position) ────
    LyricsButton {
        id: lyricsBtn
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: layout._m
        anchors.rightMargin: layout._m
        buttonSize: Math.max(24, Math.round(layout._s * 0.095))
        colors: layout.colors
        accentColor: layout.lyricsAccentColor
        fontFamily: layout.fontFamily
        lyricsActive: layout.lyricsActive
        showLabel: layout.lyricsButtonShowLabel
        onClicked: layout.toggleLyrics()
    }
}
