import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Window

Item {
    id: layout

    required property QtObject colors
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
    property real cornerRadius: 24
    property color lyricsAccentColor: Qt.rgba(1, 1, 1, 0.35)
    property bool lyricsActive: false
    property int flipDirection: 1
    property var formatTime: function(us) { return "" }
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
    property bool lyricsSoftEdge: true
    property int lyricsInterludeSecs: 7
    property int lyricsLineAdvanceMs: 200
    property int lyricsAlignPct: 0
    property real lyricsActiveOpacity: 1.0
    property real lyricsInactiveOpacity: 0.40
    property real lyricsFontSizeFactor: 0.055
    property bool showTrackTitleInLyrics: true
    property bool lyricsButtonShowLabel: true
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

    readonly property real _m: Math.round(width * 0.08)
    readonly property real _s: width
    readonly property real _btnH: Math.round(_s * 0.075)

    // Track-change fade (W7): art dips to 0.35 for a single 180 ms
    // shot, then back to 1 (no repeated timers). First assignment
    // (startup) does not fade.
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

    property bool _lyricsAnimating: false
    onLyricsActiveChanged: {
        _lyricsAnimating = true
        _lyricsAnimResetTimer.restart()
    }
    Timer {
        id: _lyricsAnimResetTimer
        interval: 250
        onTriggered: layout._lyricsAnimating = false
    }

    // ── Main content area with margins ─────────────────────────────────────
    Item {
        id: rootContent
        anchors.fill: parent
        anchors.margins: layout._m

        // ── Normal content: album art + info text ─────────────────────────
        Item {
            id: normalContent
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            opacity: layout.lyricsActive ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: layout.lyricsActive ? 250 : 450; easing.type: Easing.OutQuart } }

            FlipAlbumArt {
                                placeholderImmediate: layout.track === ""
id: albumArtItem
                readonly property real _natAR: naturalAspectRatio > 0 ? naturalAspectRatio : 1.0
                readonly property real _clampedAR: layout.adaptiveMediaArt ? Math.max(0.56, Math.min(1.85, _natAR)) : 1.0
                readonly property real _maxArtH: Math.max(parent.width * 0.65, parent.height * 0.54)
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, _maxArtH * _clampedAR)
                height: Math.min(_maxArtH, parent.width / _clampedAR)
                opacity: layout._fadeOpacity
                Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutQuart } }
                Behavior on height { NumberAnimation { duration: 320; easing.type: Easing.OutQuart } }
                Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                artUrl: layout.albumArt
                playing: layout.isPlaying
                radius: Math.round(Math.min(width, height) * 0.085)
                Behavior on radius { NumberAnimation { duration: 320; easing.type: Easing.OutQuart } }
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

            Item {
                id: infoCol
                readonly property bool _logoActive: artistIdentity.hasAnyLogo
                readonly property real _gap: _logoActive ? Math.round(layout._s * 0.020) : 2
                readonly property real _trackH: Math.round(layout._s * 0.08) + 4
                readonly property real _artistLogoMaxH: Math.max(20, Math.round(layout._s * 0.11))
                readonly property real _logoSlotH: artistIdentity.displayHeight

                anchors.top: albumArtItem.bottom
                anchors.topMargin: Math.round(layout._s * 0.035)
                anchors.left: parent.left
                anchors.right: parent.right
                height: _trackH + _gap + _logoSlotH
                opacity: layout._titleDip

                Behavior on height {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                // Consistent hierarchy: song title first, artist logo(s) or text below.
                MarqueeText {
                    frozen: !layout.isPlaying
                    width: parent.width
                    height: infoCol._trackH
                    y: 0
                    text: layout.track || i18n("Not Playing")
                    fontSize: Math.max(11, Math.round(layout._s * 0.065))
                    fontWeight: Font.DemiBold
                    fontFamily: layout.fontFamily
                    textColor: layout.accentColor
                    autoShrink: layout.titleAutoShrink
                    scrollSpeed: layout.titleScrollSpeed
                }

                ArtistLogoGroup {
                    id: artistIdentity
                    anchors.left: parent.left
                    width: parent.width
                    maxWidth: parent.width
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
                    fontSize: Math.max(9, Math.round(layout._s * 0.05))
                    fontWeight: Font.Medium
                    fontFamily: layout.fontFamily
                    textColor: layout.colors.musicSecondary
                    foregroundColor: layout.colors.lyricsForeground
                    horizontalAlignment: Text.AlignLeft
                    frozen: !layout.isPlaying
                    onBboxComputed: function(artistKey, url, bbox) { layout.artistLogoBboxComputed(artistKey, url, bbox) }
                }
            }

            // ── Slider ────────────────────────────────────────────────────
            MusicSlider {
                id: slider
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                position: layout.position
                length: layout.length
                isLive: layout.isLive
                canSeek: layout.canSeek
                playing: layout.isPlaying
                covered: layout.covered
                viewActive: !layout.lyricsActive
                liveAccentColor: layout.colors.accentRed
                livePulse: Math.max(0, Math.min(1, (1.0 - layout._titleDip) / 0.6))
                smoothEnabled: !layout.lyricsActive
                fillColor: layout.accentColor
                trackColor: layout.colors.foreground
                timeLabelColor: layout.colors.musicSecondary
                timeLabelOpacity: 1.0
                bubbleBackgroundColor: Qt.rgba(layout.colors.cardBackground.r, layout.colors.cardBackground.g, layout.colors.cardBackground.b, layout.colors.cardBackgroundOpacity)
                bubbleTextColorOnDark: layout.colors.lyricsForeground
                bubbleTextColorOnLight: layout.colors.lyricsForeground
                fontFamily: layout.fontFamily
                fontSize: Math.max(8, Math.round(layout._s * 0.038))
                formatTime: layout.formatTime
                onSeek: function(pos) { layout.seek(pos) }
            }

}

        // ── Lyrics placeholder (fades in) ─────────────────────────────────
        Item {
            id: lyricsContent
            anchors.top: parent.top
            anchors.topMargin: layout._m
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: lyricsBtn.top
            anchors.bottomMargin: Math.round(layout._s * 0.04)

            opacity: layout.lyricsActive ? 1 : 0
            scale: layout.lyricsActive ? 1 : 0.96
            visible: opacity > 0
            transformOrigin: Item.Center
            Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutQuart } }
            Behavior on scale   { NumberAnimation { duration: 280; easing.type: Easing.OutQuart } }


            Row {
                id: lyricsHeaderRow
                x: Math.round(layout._headerFontPx * 0.6)
                y: 0
                width: parent.width - x - Math.round(layout._headerFontPx * 0.6)
                spacing: Math.round(layout._headerFontPx * 0.35)
                visible: layout.lyricsActive && layout.showTrackTitleInLyrics && layout.track !== ""
                opacity: (lyricsSlv.userScrollingView ? 0.38 : 1) * layout._titleDip
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                MarqueeText {
                    frozen: !layout.isPlaying || lyricsSlv.userScrollingView
                    id: lyricsTitle
                    width: parent.width - (lyricsArtist.visible
                        ? lyricsArtist.width + parent.spacing : 0)
                    height: Math.max(16, Math.round(layout._s * 0.07))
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
                anchors.topMargin: lyricsHeaderRow.visible ? lyricsTitle.height + Math.round(layout._s * 0.02) : 0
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

        // ── Lyrics button (floating, slides between below-artist and top) ─
        LyricsButton {
            id: lyricsBtn
            anchors.right: parent.right
            y: layout.lyricsActive
                ? (layout.height - layout._m - lyricsControls.height - Math.round(layout._s * 0.04) - layout._btnH - layout._m)
                : _btnNormalY
            Behavior on y { enabled: layout._lyricsAnimating; NumberAnimation { duration: 180; easing.type: Easing.InOutQuart } }

            readonly property real _btnNormalY: Math.min(
                lyricsControls._normalY - layout._m - layout._btnH - Math.round(layout._s * 0.025),
                infoCol.y + infoCol.height + Math.round(layout._s * 0.035)
            )

            buttonSize: Math.max(24, layout._btnH)
            colors: layout.colors
            accentColor: layout.lyricsAccentColor
            fontFamily: layout.fontFamily
            lyricsActive: layout.lyricsActive
            showLabel: layout.lyricsButtonShowLabel
            onClicked: layout.toggleLyrics()
        }
    }

    Row {
        id: lyricsControls
        anchors.horizontalCenter: parent.horizontalCenter

        readonly property real _normalY: layout.height - layout._m
            - slider.implicitHeight - Math.round(layout._s * 0.03)
            - lyricsControls.height
        y: layout.lyricsActive
            ? (layout.height - layout._m - lyricsControls.height)
            : _normalY
        Behavior on y { enabled: layout._lyricsAnimating; NumberAnimation { duration: 180; easing.type: Easing.InOutQuart } }


        spacing: Math.round(layout._s * 0.04)

        // Play keeps today's size; prev/next are play/1.4.
        readonly property real _iconSize: Math.max(15, Math.round(layout._s * 0.102))
        readonly property real _skipIconSize: Math.round(_iconSize / 1.4)
        readonly property real _rowH: _iconSize * 1.6


        ControlButton {
            pressShift: -1
            iconSource: Qt.resolvedUrl("../icons/previous.svg")
            iconColor: layout.colors.foreground
            iconSize: lyricsControls._skipIconSize
            height: lyricsControls._rowH
            enabled: layout.canGoPrevious
            opacity: layout.canGoPrevious ? 0.75 : 0.3
            onClicked: layout.previousTrack()
        }

        Item {
            id: playMorph
            readonly property real _iconSize: lyricsControls._iconSize
            implicitWidth: _iconSize * 1.6
            implicitHeight: lyricsControls._rowH
            width: implicitWidth
            height: lyricsControls._rowH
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
            iconSize: lyricsControls._skipIconSize
            height: lyricsControls._rowH
            enabled: layout.canGoNext
            opacity: layout.canGoNext ? 0.75 : 0.3
            onClicked: layout.nextTrack()
        }

    }
}
