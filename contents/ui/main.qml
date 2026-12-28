pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.LocalStorage
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.private.mpris as Mpris
import org.kde.taskmanager as TaskManager
import "components"
import "widget"

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    WidgetActions { id: commonActions }

    PlasmaCore.Action {
        id: playPauseAction
        text: root.isPlaying ? i18n("Pause") : i18n("Play")
        icon.name: root.isPlaying ? "media-playback-pause" : "media-playback-start"
        enabled: root._activePlayer !== null && root._activePlayer !== undefined
        onTriggered: root.togglePlaying()
    }
    PlasmaCore.Action {
        id: nextAction
        text: i18n("Next Track")
        icon.name: "media-skip-forward"
        enabled: root.canGoNext
        onTriggered: root.next()
    }
    PlasmaCore.Action {
        id: previousAction
        text: i18n("Previous Track")
        icon.name: "media-skip-backward"
        enabled: root.canGoPrevious
        onTriggered: root.previous()
    }

    // Persist config writes from the contextual actions below (first
    // writeConfig use in the repo; guarded in case a build lacks it).
    function _writeCfg() {
        try {
            if (plasmoid.configuration.writeConfig)
                plasmoid.configuration.writeConfig()
        } catch (e) { }
    }

    // ── Lyrics toggles (menu + config dialog share the same kcfg keys) ──
    PlasmaCore.Action {
        id: karaokeAction
        text: i18n("Word-by-word karaoke")
        checkable: true
        checked: plasmoid.configuration.lyricsKaraoke
        visible: root._layoutKind !== "bar"
        onTriggered: checked => { plasmoid.configuration.lyricsKaraoke = checked; root._writeCfg() }
    }
    PlasmaCore.Action {
        id: estimateKaraokeAction
        text: i18n("Estimate karaoke when word timings missing")
        checkable: true
        checked: plasmoid.configuration.lyricsEstimateKaraoke
        visible: root._layoutKind !== "bar"
        onTriggered: checked => {
            plasmoid.configuration.lyricsEstimateKaraoke = checked
            root._writeCfg()
            // Re-parse from cache so the toggle applies hot (the
            // state-2 shortcut in _fetchLyrics would otherwise skip it).
            root._lyricsState = 0
            root._fetchLyrics()
        }
    }
    PlasmaCore.Action {
        id: lyricsBlurAction
        text: i18n("Blur upcoming lines")
        checkable: true
        checked: plasmoid.configuration.lyricsBlur
        visible: root._layoutKind !== "bar"
        onTriggered: checked => { plasmoid.configuration.lyricsBlur = checked; root._writeCfg() }
    }
    PlasmaCore.Action {
        id: softEdgeAction
        text: i18n("Soft karaoke edge")
        checkable: true
        checked: plasmoid.configuration.lyricsSoftEdge
        visible: root._layoutKind !== "bar"
        onTriggered: checked => { plasmoid.configuration.lyricsSoftEdge = checked; root._writeCfg() }
    }
    PlasmaCore.Action {
        id: showTitleAction
        text: i18n("Show title in lyrics")
        checkable: true
        checked: plasmoid.configuration.showTrackTitleInLyrics
        visible: root._layoutKind !== "bar"
        onTriggered: checked => { plasmoid.configuration.showTrackTitleInLyrics = checked; root._writeCfg() }
    }
    PlasmaCore.Action {
        id: perSongOffsetAction
        text: i18n("Remember sync offset per song")
        checkable: true
        checked: plasmoid.configuration.lyricsPerSongOffset
        visible: root._layoutKind !== "bar"
        onTriggered: checked => { plasmoid.configuration.lyricsPerSongOffset = checked; root._writeCfg() }
    }
    PlasmaCore.Action {
        id: interludeDotsAction
        text: i18n("Interlude dots")
        checkable: true
        checked: plasmoid.configuration.lyricsInterludeDots
        visible: root._layoutKind !== "bar"
        onTriggered: checked => { plasmoid.configuration.lyricsInterludeDots = checked; root._writeCfg() }
    }
    PlasmaCore.Action {
        id: endCardAction
        text: i18n("End-of-song credits")
        checkable: true
        checked: plasmoid.configuration.lyricsEndCard
        visible: root._layoutKind !== "bar"
        onTriggered: checked => { plasmoid.configuration.lyricsEndCard = checked; root._writeCfg() }
    }
    PlasmaCore.Action {
        id: scrubAction
        text: i18n("Scrub on progress line")
        checkable: true
        checked: plasmoid.configuration.lyricsScrub
        visible: root._layoutKind !== "bar"
        onTriggered: checked => { plasmoid.configuration.lyricsScrub = checked; root._writeCfg() }
    }
    PlasmaCore.Action {
        id: sectionTicksAction
        text: i18n("Section ticks")
        checkable: true
        checked: plasmoid.configuration.lyricsSectionTicks
        visible: root._layoutKind !== "bar"
        onTriggered: checked => { plasmoid.configuration.lyricsSectionTicks = checked; root._writeCfg() }
    }
    PlasmaCore.Action {
        id: trackFadeAction
        text: i18n("Fade art on track change")
        checkable: true
        checked: plasmoid.configuration.lyricsTrackFade
        visible: root._layoutKind !== "bar"
        onTriggered: checked => { plasmoid.configuration.lyricsTrackFade = checked; root._writeCfg() }
    }
    PlasmaCore.Action {
        id: shuffleAction
        text: i18n("Shuffle")
        icon.name: "media-playlist-shuffle"
        checkable: true
        checked: root.shuffleOn
        enabled: root.canShuffle
        onTriggered: root.toggleShuffle()
    }
    PlasmaCore.Action {
        id: cycleLoopAction
        text: i18n("Cycle Loop")
        icon.name: "media-playlist-repeat"
        checkable: true
        checked: root.loopStatusInt !== 0
        enabled: root.canLoop
        onTriggered: root.cycleLoop()
    }

    Plasmoid.contextualActions: [playPauseAction, nextAction, previousAction,
        karaokeAction, estimateKaraokeAction, lyricsBlurAction,
        softEdgeAction, showTitleAction, perSongOffsetAction,
        interludeDotsAction, endCardAction, scrubAction, sectionTicksAction,
        trackFadeAction, shuffleAction, cycleLoopAction].concat(commonActions.list)
    preferredRepresentation: fullRepresentation

    readonly property bool _shouldShow: {
        if (!plasmoid.configuration.autoHideEnabled) return true
        return root.isPlaying
    }

    function _updateVisibility() {
        if (_shouldShow) {
            root.visible = true
            _autoHideTimer.stop()
        } else if (plasmoid.configuration.autoHideEnabled) {
            _autoHideTimer.restart()
        }
    }

    on_ShouldShowChanged: _updateVisibility()

    // Initialise the auto-hide timer when the widget starts with no media playing.
    Component.onCompleted: {
        _syncMprisWatchers()
        _updateVisibility()
        // _songKey may already hold its initial value at startup without
        // emitting a change signal; load the stored offset explicitly.
        _loadSongOffset()
        _scheduleArtistLogoLookup()
    }

    Timer {
        id: _autoHideTimer
        interval: plasmoid.configuration.autoHideTimeout * 1000
        repeat: false
        onTriggered: root.visible = false
    }

    MacOSColors {
        id: colors
        styleMode: plasmoid.configuration.styleMode
        autoStyle: plasmoid.configuration.autoStyle
        appearance: plasmoid.configuration.appearance
        foregroundDarkOverride: isSolid && root._hasSampledColor ? root._sampledIsDark : null
    }
    readonly property var colorTokens: colors

    // The glass tint only applies while there is media context (a loaded
    // album/track or active playback). With nothing playing the widget looks
    // as if the Appearance tint were 0%.
    // Stale artist/album metadata from a stopped player must NOT keep
    // the tint alive: with nothing loaded the widget rests at tint 0%.
    readonly property bool _glassTintActive: root.isPlaying
        || (root.track !== "" && root.track !== "Not Playing")
    readonly property real _glassTintAlphaActive: colors.isGlass
        ? (root._hasSampledColor
            ? Math.max(plasmoid.configuration.tintAlphaPct / 100, 0.15)
            : 0)
        : plasmoid.configuration.tintAlphaPct / 100
    readonly property real _glassTintAlphaTarget: !root._glassTintActive ? 0
        : _glassTintAlphaActive
    property real _glassTintAlpha: _glassTintAlphaTarget
    Behavior on _glassTintAlpha {
        NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
    }
    // 1 while tinted, 0 once the tint has fully faded out (or in): drives
    // the fallback opacity so stop/start crossfades instead of cutting.
    readonly property real _glassTintFadeK: _glassTintAlphaActive > 0
        ? Math.max(0, Math.min(1, root._glassTintAlpha / _glassTintAlphaActive))
        : (root._glassTintActive ? 1 : 0)

    FontLoader { id: sfRegular; source: Qt.resolvedUrl("../fonts/sf_pro_display_regular.otf") }
    // ── MPRIS ─────────────────────────────────────────────────────────────

    Mpris.Mpris2Model {
        id: mpris2Model
        onRowsInserted: root._syncMprisWatchers()
        onRowsRemoved: root._syncMprisWatchers()
        onModelReset: root._syncMprisWatchers()
        onCurrentPlayerChanged: root._reevaluateActivePlayer()
    }

    property var _mprisWatchers: []
    property var _activePlayer: null

    function _clearMprisWatchers() {
        for (var i = 0; i < _mprisWatchers.length; i++) {
            var w = _mprisWatchers[i]
            try {
                if (w.player && w.handler) {
                    w.player.playbackStatusChanged.disconnect(w.handler)
                    w.player.trackChanged.disconnect(w.handler)
                    w.player.artistChanged.disconnect(w.handler)
                }
            } catch (e) { }
        }
        _mprisWatchers = []
    }

    function _syncMprisWatchers() {
        _clearMprisWatchers()
        const CONTAINER_ROLE = Qt.UserRole + 1
        var list = []
        for (var i = 1; i < mpris2Model.rowCount(); i++) {
            var p = mpris2Model.data(mpris2Model.index(i, 0), CONTAINER_ROLE)
            if (!p) continue
            var handler = function() { root._reevaluateActivePlayer() }
            try {
                p.playbackStatusChanged.connect(handler)
                p.trackChanged.connect(handler)
                p.artistChanged.connect(handler)
                list.push({ player: p, handler: handler })
            } catch (e) { }
        }
        _mprisWatchers = list
        _reevaluateActivePlayer()
    }

    function _playerUsable(p) {
        return !!(p && _isPlayerAllowed(p.identity) && (p.track || p.artist))
    }

    function _playerPlaying(p) {
        return _playerUsable(p) && p.playbackStatus === Mpris.PlaybackStatus.Playing
    }

    // Prioritise actively playing sessions over paused ones (e.g. Brave/YouTube
    // playing while Spotify sits paused), while staying sticky on the current
    // playing session to avoid erratic ping-pong when two play simultaneously.
    function _reevaluateActivePlayer() {
        const CONTAINER_ROLE = Qt.UserRole + 1
        var alive = []
        for (var i = 1; i < mpris2Model.rowCount(); i++) {
            var p = mpris2Model.data(mpris2Model.index(i, 0), CONTAINER_ROLE)
            if (p) alive.push(p)
        }
        var cur = root._activePlayer
        var curAlive = cur && alive.indexOf(cur) >= 0

        // 1. Keep current player if still alive, allowed, and actively playing.
        if (curAlive && _playerPlaying(cur))
            return

        // 2. Otherwise pick the first allowed player actively playing.
        for (var j = 0; j < alive.length; j++) {
            if (_playerPlaying(alive[j])) {
                root._activePlayer = alive[j]
                return
            }
        }

        // 3. No player is playing: keep current paused player if still valid.
        if (curAlive && _playerUsable(cur))
            return

        // 4. Fall back to model's currentPlayer if valid.
        var cp = mpris2Model.currentPlayer
        if (_playerUsable(cp)) {
            root._activePlayer = cp
            return
        }

        // 5. Fall back to any allowed player with metadata, else null.
        for (var k = 0; k < alive.length; k++) {
            if (_playerUsable(alive[k])) {
                root._activePlayer = alive[k]
                return
            }
        }
        root._activePlayer = null
    }

    Component.onDestruction: _clearMprisWatchers()

    function _isPlayerAllowed(identity) {
        var f = (plasmoid.configuration.playerFilter || "").toLowerCase()
        if (f === "") return true
        var list = f.split(",")
        var id = (identity || "").toLowerCase()
        var inList = false
        for (var i = 0; i < list.length; i++) {
            if (list[i].trim() === id) { inList = true; break }
        }
        return plasmoid.configuration.filterMode === 1 ? !inList : inList
    }
    readonly property string track:   _activePlayer?.track ?? ""
    readonly property string artist:  _activePlayer?.artist ?? ""
    readonly property string album:   _activePlayer?.album ?? ""
    readonly property string _rawAlbumArt: _activePlayer?.artUrl ?? ""
    readonly property string _activePlayerId: _activePlayer?.identity ?? ""
    readonly property string _noAlbumUrl: Qt.resolvedUrl("icons/no_album.png")
    property string albumArt: _noAlbumUrl
    property string _artOwnerPlayerId: ""
    property string _artOwnerUrl: ""
    property string _artOwnerAlbum: ""
    property string _artOwnerTrack: ""

    // Reject browser/platform favicons and app icons falsely published as
    // mpris:artUrl (e.g. TikTok logo / site favicon surviving a session switch).
    function _isValidArtUrl(url) {
        if (!url || typeof url !== "string") return false
        var u = url.trim()
        if (u === "") return false
        var lower = u.toLowerCase()
        if (lower.indexOf("image/x-icon") >= 0 || lower.indexOf("image/vnd.microsoft.icon") >= 0)
            return false
        if (/\/(favicon|apple-touch-icon|safari-pinned-tab|site-icon|app-icon|tiktok[-_]?logo)/.test(lower))
            return false
        if (/^https?:\/\/[^\/]*tiktok[^\/]*\/(favicon|logo|icon|img\/favicon)/i.test(lower))
            return false
        if (/^https?:\/\/abs\.twimg\.com\/favicons\//i.test(lower))
            return false
        return true
    }

    function _applyArt(url) {
        if (root.track === "" || root.track === "Not Playing" || !_isValidArtUrl(url)) {
            root.albumArt = root._noAlbumUrl
            root._artOwnerPlayerId = ""
            root._artOwnerUrl = ""
            root._artOwnerAlbum = ""
            root._artOwnerTrack = ""
            return
        }
        root.albumArt = url
        root._artOwnerPlayerId = root._activePlayerId
        root._artOwnerUrl = url
        root._artOwnerAlbum = root.album
        root._artOwnerTrack = root.track
    }

    on_ActivePlayerChanged: {
        _artDebounceTimer.stop()
        artRefreshTimer.stop()
        if (!_activePlayer) {
            root._applyArt("")
            return
        }
        // Immediately drop any artwork belonging to the PREVIOUS player so
        // e.g. a TikTok cover from Brave never bleeds onto Spotify's track.
        var nextUrl = root._rawAlbumArt
        if (root._isValidArtUrl(nextUrl) && nextUrl !== root._artOwnerUrl) {
            root._applyArt(nextUrl)
        } else if (root._artOwnerPlayerId !== root._activePlayerId) {
            root._applyArt("")
            if (root._isValidArtUrl(nextUrl))
                _artDebounceTimer.restart()
        }
    }

    on_RawAlbumArtChanged: {
        if (_rawAlbumArt === "" || root.track === "" || !_isValidArtUrl(_rawAlbumArt)) {
            _artDebounceTimer.stop()
            root._applyArt("")
            return
        }
        // Immediate swap on player switch; brief debounce within the same player
        // to let rapid metadata updates settle without flashing intermediate art.
        if (root._artOwnerPlayerId !== root._activePlayerId) {
            _artDebounceTimer.stop()
            root._applyArt(_rawAlbumArt)
            return
        }
        _artDebounceTimer.restart()
    }

    // Some players emit trackChanged before the album property updates. If
    // the new track turns out to be from a different album while the player
    // still carries the previous art URL, drop the old cover instead of
    // leaving the previous album stamped on the new song.
    onAlbumChanged: {
        if (root.track === "" || root.track === "Not Playing") return
        if (root.track !== root._artOwnerTrack
                && root._rawAlbumArt === root._artOwnerUrl
                && root.album !== root._artOwnerAlbum) {
            root._applyArt("")
        }
    }

    Timer {
        id: _artDebounceTimer
        interval: 120
        onTriggered: root._applyArt(root._rawAlbumArt)
    }
    readonly property int playbackStatus: _activePlayer?.playbackStatus ?? 0
    readonly property bool isPlaying: playbackStatus === Mpris.PlaybackStatus.Playing
    readonly property bool canGoPrevious: _activePlayer?.canGoPrevious ?? false
    readonly property bool canGoNext:     _activePlayer?.canGoNext ?? false
    readonly property bool canPlay:  _activePlayer?.canPlay ?? false
    readonly property bool canPause: _activePlayer?.canPause ?? false
    readonly property bool canSeek:  _activePlayer?.canSeek ?? false
    readonly property real length: _activePlayer?.length ?? 0
    readonly property string _activeMediaUrl: (_activePlayer && _activePlayer.url) ? ("" + _activePlayer.url) : ""
    readonly property string _liveIdentityKey: root._activePlayerId + "|" + root.track + "|" + root._activeMediaUrl
    // True live-stream detection supporting:
    //  1. Pure live streams (radio / HLS): length <= 0 or non-finite (1.2s debounce).
    //  2. Known live-stream URL paths (youtube.com/live/, twitch.tv/).
    //  3. Growing-DVR live streams (YouTube Live like Telediario 4:32:04 / 5:32:03):
    //     mpris:length steadily grows on the exact same media key while playing.
    //  Live concert recordings (static length > 0) keep the normal progress bar.
    property bool _liveCandidateStable: false
    property string _liveDvrKey: ""
    property real _liveLastLenUs: 0
    property int _liveLenGrowHits: 0
    property bool _liveDvrConfirmed: false
    readonly property bool _isLiveUrlHint: {
        var u = root._activeMediaUrl.toLowerCase()
        if (!u) return false
        return u.indexOf("youtube.com/live/") >= 0
            || u.indexOf("twitch.tv/") >= 0
    }
    readonly property bool _isLiveCandidate: !!(root._activePlayer
        && (root.track !== "" || root.isPlaying)
        && (!(root.length > 0) || !isFinite(root.length)))
    on_LiveIdentityKeyChanged: {
        _liveDvrKey = _liveIdentityKey
        _liveLastLenUs = root.length > 0 ? root.length : 0
        _liveLenGrowHits = 0
        _liveDvrConfirmed = false
    }
    on_IsLiveCandidateChanged: {
        if (_isLiveCandidate) {
            _liveDebounceTimer.restart()
        } else {
            _liveDebounceTimer.stop()
            _liveCandidateStable = false
        }
    }
    Timer {
        id: _liveDebounceTimer
        interval: 1200
        repeat: false
        onTriggered: root._liveCandidateStable = root._isLiveCandidate
    }
    readonly property bool isLiveStream: (plasmoid.configuration.liveStreamBadge !== false)
        && (root._isLiveUrlHint
            || (root._liveDvrConfirmed && root._liveDvrKey === root._liveIdentityKey)
            || (root._liveCandidateStable && root._isLiveCandidate))
    readonly property bool shuffleOn: _activePlayer
        ? (_activePlayer.shuffle === Mpris.ShuffleStatus.On) : false
    readonly property bool canShuffle: _activePlayer
        ? (_activePlayer.shuffle !== Mpris.ShuffleStatus.Unknown) : false
    // Layout contract: 0=None, 1=Playlist, 2=Track (kmpris adds Unknown=0).
    readonly property int loopStatusInt: !_activePlayer ? 0
        : _activePlayer.loopStatus === Mpris.LoopStatus.Track ? 2
        : _activePlayer.loopStatus === Mpris.LoopStatus.Playlist ? 1 : 0
    readonly property bool canLoop: _activePlayer
        ? (_activePlayer.loopStatus !== Mpris.LoopStatus.Unknown) : false

    function toggleShuffle() {
        if (!_activePlayer) return
        _activePlayer.shuffle = _activePlayer.shuffle === Mpris.ShuffleStatus.On
            ? Mpris.ShuffleStatus.Off : Mpris.ShuffleStatus.On
    }

    function cycleLoop() {
        if (!_activePlayer) return
        var cur = _activePlayer.loopStatus
        _activePlayer.loopStatus = cur === Mpris.LoopStatus.None ? Mpris.LoopStatus.Playlist
            : cur === Mpris.LoopStatus.Playlist ? Mpris.LoopStatus.Track
            : Mpris.LoopStatus.None
    }

    property real position: 0
    property bool lyricsActive: false
    property int _flipDirection: -1

    // ── Lyrics data ──────────────────────────────────────────────────────
    property var _syncedLyrics: []
    property string _plainLyrics: ""
    property int _lyricsState: 0   // 0=idle 1=loading 2=loaded 3=error 4=not-found
    property string _lyricsTrackKey: ""
    property string _fetchInFlightKey: ""
    // In-flight lyrics XHR (latest cascade step); aborted when a new
    // track/fetch supersedes it — stale-key guards remain as backstop.
    // _lyricsXhrs keeps every still-running request (a nested meta call
    // overwriting the single slot must not orphan the previous XHR).
    property var _lyricsXhr: null
    property var _lyricsXhrs: []
    property int _lyricsFailCount: 0
    property int _ttmlTryCount: 0
    property int _fetchDeadlineMs: 0   // 0 = no deadline
    property int _fetchHardDeadlineMs: 0   // 0 = no deadline
    readonly property var _lyricsBackoff: [5000, 10000, 20000, 40000, 80000, 160000, 300000]
    // Set the first time the user opens the lyrics view; from then on lyrics
    // are fetched automatically on track change (TV/karaoke use). While it is
    // false we never contact LRCLIB at all.
    property bool _lyricsWanted: false
    property bool _lyricsWordSync: false
    // TTML (lrc.red) metadata: "Written by" names from the TTML header and
    // the provider the currently applied lyrics came from ("lrc.red" or
    // "LRCLIB"; "" while nothing is loaded). Both reset on track change.
    property var _lyricsWriters: []
    property string _lyricsSource: ""
    // Cheap lrc.red meta for the end card: release year (from
    // /s/<ISRC>.json "released", else match.json "year") and featured
    // artist names. Persisted as compact JSON in the lyricsCache meta
    // column (TTML rows only); 0 / [] on the LRCLIB route. Reset on
    // track change.
    property int _lyricsYear: 0
    property var _lyricsFeatured: []
    // Extended cheap meta (same meta column, no new migration): full
    // ISO release date, explicit flag (true/false/null), genre names,
    // accent color and cover URL — .json first, match.json per-field
    // fallback. Defaults on the LRCLIB route / old rows.
    property string _lyricsReleased: ""
    property var _lyricsExplicit: null
    property var _lyricsGenres: []
    property string _lyricsColor: ""
    property string _lyricsCover: ""

    // ── Per-song sync offset (persisted in LocalStorage) ─────────────────
    // Effective offset = stored offset for this song when per-song mode is
    // on and a value exists, otherwise the global config offset. Moving the
    // global slider while a song plays saves that value for the song.
    readonly property string _songKey: (artist !== "" && track !== "")
        ? artist + "|" + track + "|" + album : ""
    property var _offsetDb: null
    property bool _hasSongOffset: false
    property int _storedSongOffsetMs: 0
    readonly property int _effectiveOffsetMs:
        (plasmoid.configuration.lyricsPerSongOffset !== false && _hasSongOffset)
        ? _storedSongOffsetMs : (plasmoid.configuration.lyricsOffsetMs || 0)

    // Tables are created once, here at connection time — not on every
    // transaction (sync LocalStorage runs on the UI thread; the offset
    // slider alone would fire dozens of transactions per drag otherwise).
    function _offsetDbConn() {
        if (_offsetDb) return _offsetDb
        try {
            _offsetDb = LocalStorage.openDatabaseSync(
                "music-lyric-offsets", "1.0", "Per-song lyric sync offsets", 100000)
            _offsetDb.transaction(function(tx) {
                tx.executeSql("CREATE TABLE IF NOT EXISTS offsets(trackKey TEXT PRIMARY KEY, offsetMs INTEGER)")
                tx.executeSql("CREATE TABLE IF NOT EXISTS lyricsCache(trackKey TEXT PRIMARY KEY, synced TEXT, plain TEXT, lyricsfile TEXT, offsetMs INTEGER, ttmlTried INTEGER DEFAULT 0, meta TEXT DEFAULT '', lastUsedMs INTEGER DEFAULT 0)")
                tx.executeSql("CREATE TABLE IF NOT EXISTS providerStats(provider TEXT PRIMARY KEY, attempts INTEGER NOT NULL DEFAULT 0, hits INTEGER NOT NULL DEFAULT 0, lastOkMs INTEGER NOT NULL DEFAULT 0, lastTryMs INTEGER NOT NULL DEFAULT 0)")
                tx.executeSql("CREATE TABLE IF NOT EXISTS artistLogos(artistKey TEXT PRIMARY KEY, logoUrl TEXT NOT NULL DEFAULT '', source TEXT NOT NULL DEFAULT '', mbid TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT '', fetchedMs INTEGER NOT NULL DEFAULT 0, bboxJson TEXT NOT NULL DEFAULT '')")
                tx.executeSql("CREATE TABLE IF NOT EXISTS metaCache(key TEXT PRIMARY KEY, value TEXT, fetchedMs INTEGER)")
                var infoRs = tx.executeSql("PRAGMA table_info(lyricsCache)")
                var hasTtmlTried = false
                var hasMeta = false
                var hasLastUsed = false
                for (var pi = 0; pi < infoRs.rows.length; pi++) {
                    var cname = infoRs.rows.item(pi).name
                    if (cname === "ttmlTried")
                        hasTtmlTried = true
                    if (cname === "meta")
                        hasMeta = true
                    if (cname === "lastUsedMs")
                        hasLastUsed = true
                }
                if (!hasTtmlTried) {
                    try {
                        tx.executeSql("ALTER TABLE lyricsCache ADD COLUMN ttmlTried INTEGER DEFAULT 0")
                    } catch (ae) {
                        // Already migrated by a racing connection; harmless.
                    }
                }
                if (!hasMeta) {
                    try {
                        tx.executeSql("ALTER TABLE lyricsCache ADD COLUMN meta TEXT DEFAULT ''")
                    } catch (me) {
                        // Already migrated by a racing connection; harmless.
                    }
                }
                if (!hasLastUsed) {
                    try {
                        tx.executeSql("ALTER TABLE lyricsCache ADD COLUMN lastUsedMs INTEGER DEFAULT 0")
                    } catch (le) {
                        // Already migrated by a racing connection; harmless.
                    }
                }
            })
            Qt.callLater(root._maintainCaches)
        } catch (e) {
            _offsetDb = null
        }
        return _offsetDb
    }

    property string _loadedSongKey: ""
    property int _songOffsetRetryCount: 0
    property bool _offsetDbUnavailable: false

    Timer {
        id: _songOffsetRetryTimer
        interval: 1000
        repeat: false
        onTriggered: root._loadSongOffset()
    }

    function _loadSongOffset() {
        if (plasmoid.configuration.lyricsPerSongOffset === false || _songKey === "")
            return
        if (_loadedSongKey === _songKey)
            return
        // Bounded retry: after 5 failed opens the offset subsystem is
        // marked unavailable and stops waking up (idle stays flat). Other
        // callers may still open the DB later; _offsetDbConn() success
        // clears the flag on the next _loadSongOffset() pass.
        if (root._offsetDbUnavailable && !_offsetDb)
            return
        var keyAtLoad = _songKey
        _hasSongOffset = false
        _storedSongOffsetMs = 0
        var db = _offsetDbConn()
        if (!db) {
            root._songOffsetRetryCount++
            if (root._songOffsetRetryCount >= 5) {
                root._offsetDbUnavailable = true
                _songOffsetRetryTimer.stop()
            } else {
                _songOffsetRetryTimer.restart()
            }
            return
        }
        root._songOffsetRetryCount = 0
        root._offsetDbUnavailable = false
        // Synchronous read via return value (no result callback): callback-
        // style executeSql silently never fired on this Qt build (verified
        // live: rowsFound stayed -1), while INSERTs worked all along.
        var rs = null
        db.transaction(function(tx) {
            rs = tx.executeSql("SELECT offsetMs FROM offsets WHERE trackKey = ?", [keyAtLoad])
        })
        if (_songKey !== keyAtLoad) return
        _loadedSongKey = keyAtLoad
        if (rs && rs.rows.length > 0) {
            _storedSongOffsetMs = rs.rows.item(0).offsetMs
            _hasSongOffset = true
        } else {
            // First sight of this song: persist the current global offset
            // as its baseline (also covers config applied at startup).
            root._saveSongOffset(plasmoid.configuration.lyricsOffsetMs || 0)
        }
    }

    // Coalesced save: the config slider fires config changes per drag step;
    // debounce the actual DB write (the effective value updates instantly).
    // The key is captured at schedule time: the write lands on the song
    // it was entered for even if the track changed during the debounce.
    property int _pendingOffsetMs: 0
    property string _pendingOffsetKey: ""

    Timer {
        id: _saveOffsetTimer
        interval: 400
        repeat: false
        onTriggered: root._saveSongOffsetNow(root._pendingOffsetMs)
    }

    function _saveSongOffset(v) {
        if (_songKey === "") return
        _storedSongOffsetMs = v
        _hasSongOffset = true
        _pendingOffsetMs = v
        _pendingOffsetKey = _songKey
        _saveOffsetTimer.restart()
    }

    function _saveSongOffsetNow(v) {
        var k = _pendingOffsetKey !== "" ? _pendingOffsetKey : _songKey
        if (k === "") return
        var db = _offsetDbConn()
        if (!db) return
        db.transaction(function(tx) {
            tx.executeSql("INSERT OR REPLACE INTO offsets(trackKey, offsetMs) VALUES (?, ?)",
                [k, v])
        })
    }

    on_SongKeyChanged: {
        if (plasmoid.configuration.lyricsPerSongOffset === false) {
            _hasSongOffset = false
            _storedSongOffsetMs = 0
            _loadedSongKey = ""
        } else {
            _loadSongOffset()
        }
    }

    Connections {
        target: plasmoid.configuration
        function onLyricsOffsetMsChanged() {
            if (plasmoid.configuration.lyricsPerSongOffset !== false)
                root._saveSongOffset(plasmoid.configuration.lyricsOffsetMs || 0)
        }
        function onLyricsPerSongOffsetChanged() {
            if (plasmoid.configuration.lyricsPerSongOffset === false) {
                root._hasSongOffset = false
                root._storedSongOffsetMs = 0
                root._loadedSongKey = ""
            } else {
                root._loadedSongKey = ""
                root._loadSongOffset()
            }
        }
    }

    onLyricsActiveChanged: {
        if (lyricsActive) {
            _lyricsWanted = true
            if (_lyricsState === 0 && track !== "")
                _lyricsFetchTimer.restart()
        }
    }

    Timer {
        id: _lyricsFetchTimer
        interval: 400
        onTriggered: root._fetchLyrics()
    }

    Timer {
        id: _lyricsRetryTimer
        repeat: false
        onTriggered: root._fetchLyrics()
    }

    // Anchor + prediction clock: root.position is extrapolated absolutely
    // from the last anchor (position + wall-clock delta), so timer jitter
    // cannot accumulate drift the way += over elapsed deltas did. Anchors are
    // reset on every MPRIS position report, track change, play/pause and seek.
    property real _anchorUs: 0
    property real _anchorWallMs: 0

    function _anchorNow() {
        _anchorUs = root.position
        _anchorWallMs = Date.now()
    }

    function _extrapolatePosition() {
        if (_anchorWallMs > 0)
            root.position = _anchorUs + (Date.now() - _anchorWallMs) * 1000
    }

    // Layout kind at root scope (same thresholds as full._layout below).
    // The position timers reference this instead of the later `full` id,
    // whose forward reference threw ReferenceErrors during early binding.
    readonly property string _layoutKind: {
        // In a panel there is no compactRepresentation and the wide
        // layouts would overflow it: always the bar strip there.
        if (Plasmoid.formFactor === PlasmaCore.Types.Horizontal
                || Plasmoid.formFactor === PlasmaCore.Types.Vertical)
            return "bar"
        var ar = width / Math.max(1, height)
        return ar >= 3.0 ? "bar" : ar >= 1.6 ? "wide"
            : (ar <= 0.85 && height >= width * 1.55) ? "tallwide" : "square"
    }

    // ── Occlusion gate ──────────────────────────────────────────────────
    // While a maximized (or any single) window covers >= 98% of this
    // widget, the continuous position timers and the karaoke frame
    // clock pause: nobody can see the updates anyway. On Wayland the
    // only source of window geometries is plasmashell's private
    // TaskManager protocol. The model is lazy (Loader): only paid for
    // while playing with lyrics on the desktop — never in a panel,
    // and fail-open (false) whenever the loader/model is unavailable
    // (e.g. plasmoidviewer). Covered ⇔ ONE mapped task on the
    // widget-center's screen whose Geometry covers >= 98% of the
    // widget rect (v1: no union of several windows). Resync needs no
    // new logic: _anchorNow/_extrapolatePosition extrapolate from
    // anchor + wall-clock delta, so the first tick after uncovered
    // lands on the exact position.
    property bool _covered: _occlusionLoader.item ? _occlusionLoader.item.covered : false
    Loader {
        id: _occlusionLoader
        active: root.isPlaying && root.lyricsActive
            && Plasmoid.formFactor !== PlasmaCore.Types.Horizontal
            && Plasmoid.formFactor !== PlasmaCore.Types.Vertical
        sourceComponent: Item {
            id: occRoot
            property bool covered: {
                var list = _occInst.objectList
                return list ? list.some(function(o) { return o._covers }) : false
            }
            TaskManager.TasksModel {
                id: occTasks
                readonly property TaskManager.VirtualDesktopInfo _desktops: TaskManager.VirtualDesktopInfo {}
                // Same guarded pattern as MacOSColors (the flag is new
                // in Plasma 6.7; never set it declaratively).
                Component.onCompleted: {
                    if ("filterByCurrentVirtualDesktop" in occTasks) {
                        occTasks["filterByCurrentVirtualDesktop"] = true
                    } else {
                        occTasks.virtualDesktop = Qt.binding(function() { return occTasks._desktops.currentDesktop })
                        occTasks.filterByVirtualDesktop = true
                    }
                }
                filterByActivity: true
                filterHidden: true
                filterMinimized: true
                activity: _occActivity.currentActivity
                sortMode: TaskManager.TasksModel.SortDisabled
                groupMode: TaskManager.TasksModel.GroupDisabled
            }
            TaskManager.ActivityInfo { id: _occActivity }
            Instantiator {
                id: _occInst
                model: occTasks
                delegate: QtObject {
                    // Uppercase model roles cannot be declared as
                    // properties (QML forbids uppercase-start names)
                    // and are NOT injected as bare context identifiers
                    // for Instantiator delegates on this Qt (reading
                    // `Geometry` throws ReferenceError). Read them
                    // through the delegate's `model` object instead,
                    // with the bare identifier as fallback; any
                    // failure degrades to null (fail-open: not covered).
                    function _geomRole() {
                        try {
                            if (typeof model !== "undefined" && model
                                    && model.Geometry !== undefined)
                                return model.Geometry
                        } catch (e) {}
                        try { return Geometry } catch (e) { return null }
                    }
                    function _screenGeomRole() {
                        try {
                            if (typeof model !== "undefined" && model
                                    && model.ScreenGeometry !== undefined)
                                return model.ScreenGeometry
                        } catch (e) {}
                        try { return ScreenGeometry } catch (e) { return null }
                    }
                    readonly property var _geom: _geomRole()
                    readonly property var _screenGeom: _screenGeomRole()
                    // Re-evaluated by the model (dataChanged on window
                    // moves, objectList on add/remove) and by own-rect
                    // changes (root.x/y/width/height reads below;
                    // mapToGlobal itself is not reactive).
                    readonly property bool _covers: {
                        var g = _geom
                        var sg = _screenGeom
                        var tl = root.mapToGlobal(0, 0)
                        var w = root.width
                        var h = root.height
                        var ownX = root.x
                        var ownY = root.y
                        if (!g || !sg || w <= 0 || h <= 0) return false
                        var cx = tl.x + w / 2
                        var cy = tl.y + h / 2
                        if (cx < sg.x || cx >= sg.x + sg.width
                                || cy < sg.y || cy >= sg.y + sg.height)
                            return false
                        var ix = Math.max(tl.x, g.x)
                        var iy = Math.max(tl.y, g.y)
                        var ix2 = Math.min(tl.x + w, g.x + g.width)
                        var iy2 = Math.min(tl.y + h, g.y + g.height)
                        if (ix2 <= ix || iy2 <= iy) return false
                        return (ix2 - ix) * (iy2 - iy) >= 0.98 * w * h
                    }
                }
            }
        }
    }

    Timer {
        id: lyricsPositionTimer
        // Single coarse 80 ms reference tick across ALL lyrics-capable
        // layouts (wide, tallwide, square). Where FrameAnimation runs it
        // only re-anchors the interpolation (exact per-frame between
        // ticks); idle cost stays at zero when paused/hidden/covered.
        interval: 80
        running: root.isPlaying && root.lyricsActive && root.length > 0 && !root._covered
            && (_layoutKind === "wide" || _layoutKind === "tallwide" || _layoutKind === "square")
        repeat: true
        onTriggered: root._extrapolatePosition()
    }

    function _pastDeadline() {
        return root._fetchDeadlineMs > 0 && Date.now() > root._fetchDeadlineMs
    }

    // Hard deadline (35 s): gates only the optional LRCLIB search+getid
    // tail. The soft deadline above only trims OPTIONAL lrc.red attempts
    // (extra match/TTML tries); the fallback chain (Better Lyrics,
    // Lastwave, direct LRCLIB) always runs — it is what rescues the
    // long-tail miss, so it must never be skipped by a soft checkpoint.
    function _pastHardDeadline() {
        return root._fetchHardDeadlineMs > 0 && Date.now() > root._fetchHardDeadlineMs
    }

    // Terminal no-lyrics state (state 4): shown once, never retried.
    function _finishNoLyrics() {
        root._fetchInFlightKey = ""
        root._lyricsState = 4
        root._lyricsFailCount = 0
        _lyricsRetryTimer.stop()
    }

    function _scheduleLyricsRetry() {
        root._fetchInFlightKey = ""
        root._lyricsState = 3
        // Interval from the count BEFORE incrementing: first retry 5 s.
        _lyricsRetryTimer.interval = root._lyricsBackoff[
            Math.min(root._lyricsFailCount, root._lyricsBackoff.length - 1)]
        root._lyricsFailCount = Math.min(root._lyricsFailCount + 1, root._lyricsBackoff.length - 1)
        _lyricsRetryTimer.restart()
    }

    // Compact lrc.red meta persisted in the cache meta column:
    // {"year":2009,"featured":["Alicia Keys"],"released":"2009-09-08",
    //  "explicit":true,"genres":["Hip Hop/Rap"],"color":"#93282c",
    //  "cover":"https://…/x.webp"}. Anything unparseable or absent
    // (LRCLIB route, old rows written before a field existed) yields
    // that field's default. Types are sanitized field by field.
    function _parseLyricsMeta(metaStr) {
        var out = { year: 0, featured: [], released: "", explicit: null,
                    genres: [], color: "", cover: "", src: "" }
        if (!metaStr) return out
        try {
            var mo = JSON.parse(metaStr)
            if (!mo) return out
            var y = parseInt(mo.year, 10)
            if (!isNaN(y) && y > 0) out.year = y
            if (mo.featured && mo.featured.length !== undefined) {
                for (var i = 0; i < mo.featured.length; i++) {
                    var nm = mo.featured[i]
                    if (typeof nm === "string" && nm.trim() !== "")
                        out.featured.push(nm.trim())
                }
            }
            if (typeof mo.released === "string"
                    && /^\d{4}-\d{2}-\d{2}/.test(mo.released.trim()))
                out.released = mo.released.trim()
            if (mo.explicit === true || mo.explicit === false)
                out.explicit = mo.explicit === true
            if (mo.genres && mo.genres.length !== undefined) {
                for (var gi = 0; gi < mo.genres.length; gi++) {
                    var gn = mo.genres[gi]
                    if (typeof gn === "string" && gn.trim() !== "")
                        out.genres.push(gn.trim())
                }
            }
            if (typeof mo.color === "string"
                    && /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(mo.color.trim()))
                out.color = mo.color.trim()
            if (typeof mo.cover === "string" && mo.cover.trim() !== "")
                out.cover = mo.cover.trim()
            if (typeof mo.src === "string" && mo.src.trim() !== "")
                out.src = mo.src.trim().substring(0, 40)
        } catch (e) {
            return { year: 0, featured: [], released: "", explicit: null,
                     genres: [], color: "", cover: "", src: "" }
        }
        return out
    }

    // Push a parsed meta object onto the root props (+ cover fallback).
    // Shared by _applyLyricsData and the async meta enrichment (A5),
    // which updates meta in place without re-applying the lyrics.
    function _setLyricsMeta(appliedMeta) {
        root._lyricsYear = appliedMeta.year
        root._lyricsFeatured = appliedMeta.featured
        root._lyricsReleased = appliedMeta.released
        root._lyricsExplicit = appliedMeta.explicit
        root._lyricsGenres = appliedMeta.genres
        root._lyricsColor = appliedMeta.color
        root._lyricsCover = appliedMeta.cover
        // Cover fallback: with no valid MPRIS art of its own, use the lrc.red
        // cover (.webp → .jpg). Never resurrect a cover once playback cleared.
        if (root.track !== "" && appliedMeta.cover !== ""
                && !root._isValidArtUrl(root._rawAlbumArt)) {
            var metaCover = appliedMeta.cover.replace(/\.webp$/, ".jpg")
            if (root._isValidArtUrl(metaCover) && root.albumArt !== metaCover)
                root._applyArt(metaCover)
        }
    }

    function _applyLyricsData(resp) {
        var synced = resp.syncedLyrics || ""
        var apiOffsetMs = (resp.offset || 0) * 1000
        var appliedMeta = root._parseLyricsMeta(resp.meta || "")
        root._plainLyrics = resp.plainLyrics || ""
        // TTML from lrc.red arrives either as resp.ttml (fresh download) or
        // in the lyricsfile cache column (trimmed content starting with
        // "<"); both parse through _parseTtml and count as lrc.red source.
        // Otherwise preferred: the LRCLIB lyricsfile (line timings plus
        // word timings when hasWordSync), falling back to the enhanced LRC
        // in syncedLyrics, which may carry <mm:ss.xx> tags.
        // Lastwave arrives as resp.lastwaveJson (fresh download) or in the
        // lyricsfile cache column (trimmed content starting with "{").
        var lf = resp.lyricsfile || ""
        var isTtml = !!resp.ttml || lf.trim().charAt(0) === "<"
        var isLastwave = !!resp.lastwaveJson || lf.trim().charAt(0) === "{"
        var parsed = []
        if (resp.ttml) {
            parsed = root._parseTtml(resp.ttml, apiOffsetMs)
        } else if (isTtml) {
            parsed = root._parseTtml(lf, apiOffsetMs)
        } else if (resp.lastwaveJson) {
            parsed = root._parseLastwave(JSON.parse(resp.lastwaveJson))
        } else if (lf.trim().charAt(0) === "{") {
            try {
                parsed = root._parseLastwave(JSON.parse(lf))
            } catch (e) {
                parsed = []
            }
        } else if (lf) {
            parsed = root._parseLyricsfile(lf, apiOffsetMs)
        }
        if (parsed.length === 0 && synced !== "" && !isTtml)
            parsed = root._parseLrc(synced, apiOffsetMs)
        if (resp.sourceLabel) {
            root._lyricsSource = resp.sourceLabel
        } else if (appliedMeta.src !== "") {
            root._lyricsSource = appliedMeta.src
        } else if (isLastwave) {
            root._lyricsSource = "Lastwave"
        } else if (isTtml) {
            root._lyricsSource = "lrc.red"
        } else {
            root._lyricsSource = "LRCLIB"
            root._lyricsWriters = []
        }
        // End-card meta travels in resp.meta (cache column on TTML rows,
        // built fresh on the lrc.red route further below); the LRCLIB
        // route carries none, so this resets to year 0 / [] there.
        root._setLyricsMeta(appliedMeta)
        root._syncedLyrics = parsed
        root._fetchInFlightKey = ""
        root._lyricsWordSync = false
        for (var i = 0; i < parsed.length; i++) {
            if (parsed[i].words && parsed[i].words.length > 1) {
                root._lyricsWordSync = true
                break
            }
        }
        return parsed.length
    }

    // Effective cache storage limits (prevents unbounded growth):
    //   lyricsCache : max 6 MB total payload AND max 150 entries (LRU)
    //   artistLogos : max 400 entries (expired misses evicted first)
    //   offsets     : keep ALL custom non-zero offsets; cap baseline 0s to 400
    //   debugLog    : legacy orphaned table dropped if present
    // Note: QtQuick.LocalStorage wraps all callbacks in transactions, so
    // SQLite cannot run VACUUM from QML; freed pages stay on the freelist
    // and are automatically reused by subsequent writes without growing the file.
    readonly property int _lyricsCacheMaxBytes: 6 * 1024 * 1024
    readonly property int _lyricsCacheMaxRows: 150
    readonly property int _artistLogoCacheMaxRows: 400
    readonly property int _offsetsZeroCapRows: 400
    property bool _cacheMaintenanceDone: false

    function _pruneLyricsCacheTx(tx) {
        var maxRows = Math.max(50, Number(root._lyricsCacheMaxRows) || 150)
        var maxBytes = Math.max(1024 * 1024, Number(root._lyricsCacheMaxBytes) || (6 * 1024 * 1024))
        var rs = tx.executeSql(
            "SELECT rowid, (LENGTH(COALESCE(synced,''))+LENGTH(COALESCE(plain,''))+LENGTH(COALESCE(lyricsfile,''))+LENGTH(COALESCE(meta,''))) AS sz FROM lyricsCache ORDER BY COALESCE(lastUsedMs, 0) DESC, rowid DESC")
        if (!rs || rs.rows.length === 0) return
        var keepBytes = 0
        for (var i = 0; i < rs.rows.length; i++) {
            var it = rs.rows.item(i)
            var sz = Math.max(0, Number(it.sz) || 0)
            if (i < maxRows && keepBytes + sz <= maxBytes) {
                keepBytes += sz
            } else {
                tx.executeSql("DELETE FROM lyricsCache WHERE rowid = ?", [it.rowid])
            }
        }
    }

    function _pruneArtistLogosTx(tx) {
        var nowMs = Date.now()
        var missCutoff = nowMs - 7 * 24 * 60 * 60 * 1000
        tx.executeSql("DELETE FROM artistLogos WHERE status != 'ok' AND fetchedMs > 0 AND fetchedMs < ?", [missCutoff])
        var maxRows = Math.max(50, Number(root._artistLogoCacheMaxRows) || 400)
        var rs = tx.executeSql(
            "SELECT rowid FROM artistLogos ORDER BY (CASE WHEN status = 'ok' THEN 1 ELSE 0 END) DESC, fetchedMs DESC, rowid DESC")
        if (!rs) return
        for (var i = maxRows; i < rs.rows.length; i++) {
            tx.executeSql("DELETE FROM artistLogos WHERE rowid = ?", [rs.rows.item(i).rowid])
        }
    }

    function _maintainCaches() {
        if (_cacheMaintenanceDone) return
        _cacheMaintenanceDone = true
        var db = _offsetDbConn()
        if (!db) return
        try {
            db.transaction(function(tx) {
                try { tx.executeSql("DROP TABLE IF EXISTS debugLog") } catch (de) { }
                tx.executeSql("DELETE FROM lyricsCache WHERE COALESCE(synced,'') = '' AND COALESCE(plain,'') = '' AND COALESCE(lyricsfile,'') = ''")
                var zeroCap = Math.max(50, Number(root._offsetsZeroCapRows) || 400)
                var offRs = tx.executeSql("SELECT rowid FROM offsets WHERE offsetMs = 0 ORDER BY rowid DESC")
                if (offRs) {
                    for (var i = zeroCap; i < offRs.rows.length; i++) {
                        tx.executeSql("DELETE FROM offsets WHERE rowid = ?", [offRs.rows.item(i).rowid])
                    }
                }
                root._pruneLyricsCacheTx(tx)
                root._pruneArtistLogosTx(tx)
            })
        } catch (e) { }
    }

    function _readLyricsCache(key) {
        var db = _offsetDbConn()
        if (!db) return null
        var rs = null
        var nowMs = Date.now()
        db.transaction(function(tx) {
            rs = tx.executeSql("SELECT synced, plain, lyricsfile, offsetMs, ttmlTried, meta, lastUsedMs FROM lyricsCache WHERE trackKey = ?", [key])
            if (rs && rs.rows.length > 0) {
                var prevUsed = Number(rs.rows.item(0).lastUsedMs) || 0
                if (nowMs - prevUsed > 3600000)
                    tx.executeSql("UPDATE lyricsCache SET lastUsedMs = ? WHERE trackKey = ?", [nowMs, key])
            }
        })
        if (!rs || rs.rows.length === 0) return null
        var r = rs.rows.item(0)
        return {
            syncedLyrics: r.synced || "",
            plainLyrics: r.plain || "",
            lyricsfile: r.lyricsfile || "",
            offset: (r.offsetMs || 0) / 1000,
            ttmlTried: r.ttmlTried ? 1 : 0,
            meta: r.meta || ""
        }
    }

    // Store every payload column that exists (the parser's preference
    // order on read is unchanged) and prune by both MB budget (6 MB) and
    // row count (150) using LRU lastUsedMs. Instrumental or entirely
    // empty responses never write a row (they must not poison the
    // cache with a ttmlTried=1 tombstone).
    function _writeLyricsCache(key, resp) {
        if (resp.instrumental === true) return
        var lf0 = resp.lyricsfile || resp.ttml || ""
        if (lf0 === "" && !(resp.syncedLyrics || "") && !(resp.plainLyrics || ""))
            return
        var db = _offsetDbConn()
        if (!db) return
        var lf = lf0
        var sy = resp.syncedLyrics || ""
        var pl = resp.plainLyrics || ""
        var metaStr = (typeof resp.meta === "string") ? resp.meta : ""
        var nowMs = Date.now()
        db.transaction(function(tx) {
            tx.executeSql("INSERT OR REPLACE INTO lyricsCache(trackKey, synced, plain, lyricsfile, offsetMs, ttmlTried, meta, lastUsedMs) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                [key, sy, pl, lf, Math.round((resp.offset || 0) * 1000), 1, metaStr, nowMs])
            root._pruneLyricsCacheTx(tx)
        })
    }

    // Persist that this cached row has had its one lrc.red retry (used when
    // the retry failed and the cached LRCLIB payload is applied as-is).
    // UPDATE only — the rest of the row is left untouched.
    function _markTtmlTried(key) {
        var db = _offsetDbConn()
        if (!db) return
        db.transaction(function(tx) {
            tx.executeSql("UPDATE lyricsCache SET ttmlTried = 1 WHERE trackKey = ?", [key])
        })
    }

    function _lyricsXhrForget(xhr) {
        var arr = root._lyricsXhrs
        for (var i = 0; i < arr.length; i++) {
            if (arr[i] === xhr) {
                arr.splice(i, 1)
                break
            }
        }
        if (root._lyricsXhr === xhr)
            root._lyricsXhr = null
    }

    function _abortLyricsXhr() {
        // The in-flight guard must not survive an abort (A→B→A
        // deadlock: a stale _fetchInFlightKey blocks the re-fetch).
        _fetchInFlightKey = ""
        // Snapshot the still-in-flight requests (the single slot plus
        // any nested call it overwrote) and abort only those that are
        // still vigente at abort time; settled XHRs already left the
        // registry via _lyricsXhrForget().
        var pending = root._lyricsXhrs.slice()
        root._lyricsXhrs = []
        var current = root._lyricsXhr
        root._lyricsXhr = null
        if (current && pending.indexOf(current) < 0)
            pending.push(current)
        for (var i = 0; i < pending.length; i++) {
            var xhr = pending[i]
            xhr.onreadystatechange = null
            xhr.onerror = null
            xhr.ontimeout = null
            try { xhr.abort() } catch (e) { }
        }
    }

    // timeoutMs: optional per-call timeout (0/omitted = 10000 ms default).
    function _lrclibGet(url, onDone, timeoutMs) {
        var xhr = new XMLHttpRequest()
        var settled = false
        root._lyricsXhrs.push(xhr)
        root._lyricsXhr = xhr
        xhr.timeout = (timeoutMs && timeoutMs > 0) ? timeoutMs : 10000
        function settle() {
            if (settled) return
            settled = true
            root._lyricsXhrForget(xhr)
            onDone(xhr)
        }
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            settle()
        }
        xhr.onerror = settle
        xhr.ontimeout = settle
        try {
            xhr.open("GET", url)
            // LRCLIB asks clients to identify themselves; an identified client
            // also gets a higher rate limit than a generic one.
            xhr.setRequestHeader("User-Agent", "LiquidGlassWidgets (KDE Plasma; jaxparrow07/liquidglass-kde-widgets)")
            xhr.send()
        } catch (e) {
            settle()
        }
    }

    // 404 on the direct lookup: search LRCLIB and take the best
    // identity-valid match (identity score, then duration difference),
    // fetching its full record by id when the search result carries
    // no lyrics text of its own.
    function _searchLyricsFallback(key, onDone) {
        if (root._pastHardDeadline()) { onDone(false, false); return }
        var surl = "https://lrclib.net/api/search"
            + "?track_name=" + encodeURIComponent(track)
            + "&artist_name=" + encodeURIComponent(artist)
        if (album !== "")
            surl += "&album_name=" + encodeURIComponent(album)
        _lrclibGet(surl, function(xhr) {
            if (root._lyricsTrackKey !== key) return  // stale
            if (xhr.status !== 200) {
                if (xhr.status === 404)
                    onDone(false, false)
                else
                    onDone(false, true)
                return
            }
            var best = null
            var bestDiff = -1
            var bestIdScore = -1
            var bestAlbumExact = false
            var bestWordSync = false
            var durS = length > 0 ? Math.round(length / 1000000) : 0
            try {
                var arr = JSON.parse(xhr.responseText)
                for (var i = 0; i < arr.length; i++) {
                    var cand = arr[i]
                    if (!cand) continue
                    var diff = 0
                    if (durS > 0) {
                        // With a known player duration, only candidates
                        // within 3 s qualify; a candidate without its
                        // own duration never wins (no 9999 fallback).
                        if (!cand.duration) continue
                        diff = Math.abs(cand.duration - durS)
                        if (diff > 3) continue
                    }
                    // Identity gate (LRCLIB names the fields
                    // trackName/artistName; accept title/artist too).
                    var candTitle = cand.trackName || cand.title || ""
                    var candArtist = cand.artistName || cand.artist || ""
                    if (!root._lyricIdentityOk(candTitle, candArtist))
                        continue
                    var idScore = root._lyricIdentityScore(candTitle, candArtist).score
                    // Tie-breaks after identity: exact album (same
                    // master/edition timings), then a word-synced
                    // record (hasWordSync) over a line-only one, then
                    // closest duration. Both exist to avoid the
                    // slow drift of a wrong-edition or loose record.
                    var albumExact = album !== "" && !!cand.albumName
                        && root._foldLyric(cand.albumName) === root._foldLyric(album)
                    var wordSync = cand.hasWordSync === true
                    var better = false
                    if (best === null || idScore !== bestIdScore)
                        better = best === null || idScore > bestIdScore
                    else if (albumExact !== bestAlbumExact)
                        better = albumExact
                    else if (wordSync !== bestWordSync)
                        better = wordSync
                    else
                        better = diff < bestDiff
                    if (better) {
                        best = cand
                        bestDiff = diff
                        bestIdScore = idScore
                        bestAlbumExact = albumExact
                        bestWordSync = wordSync
                    }
                }
            } catch (e) {
                best = null
            }
            if (!best) {
                onDone(false, false)
                return
            }
            if (best.syncedLyrics || best.lyricsfile || best.plainLyrics) {
                var nBest = root._applyLyricsData(best)
                if (best.instrumental === true
                        || (nBest === 0 && !(best.plainLyrics || "").trim())) {
                    onDone(false, false)
                    return
                }
                root._writeLyricsCache(key, best)
                root._lyricsState = 2
                root._lyricsFailCount = 0
                _lyricsRetryTimer.stop()
                root._recordApiHit("lrclib")
                onDone(true, false)
                return
            }
            _lrclibGet("https://lrclib.net/api/get/" + best.id, function(x2) {
                if (root._lyricsTrackKey !== key) return  // stale
                if (x2.status === 200) {
                    try {
                        var resp2 = JSON.parse(x2.responseText)
                        // Same identity guard as the direct get: a record
                        // naming another recording is never applied or
                        // cached, and there is no retry loop from here.
                        if ((resp2.trackName || resp2.artistName)
                                && !root._lyricIdentityOk(resp2.trackName || "", resp2.artistName || "")) {
                            onDone(false, false)
                            return
                        }
                        var nResp2 = root._applyLyricsData(resp2)
                        if (resp2.instrumental === true
                                || (nResp2 === 0 && !(resp2.plainLyrics || "").trim())) {
                            onDone(false, false)
                            return
                        }
                        root._writeLyricsCache(key, resp2)
                        root._lyricsState = 2
                        root._lyricsFailCount = 0
                        _lyricsRetryTimer.stop()
                        root._recordApiHit("lrclib")
                        onDone(true, false)
                    } catch (e2) {
                        onDone(false, true)
                    }
                } else if (x2.status === 404) {
                    onDone(false, false)
                } else {
                    onDone(false, true)
                }
            })
        }, 5000)
    }

    // ── Lyric identity (which recording is this, really?) ───────────────
    // Providers return near-tied hits for the wrong recording (lrc.red
    // without an artist returns TobyMac's "Me Without You…" for Eminem's
    // "Without Me" at the same duration). Duration alone never proved
    // identity, so every candidate is scored against the playing
    // track/artist before its lyrics are applied or cached.
    function _foldLyric(s) {
        var t = (s === null || s === undefined) ? "" : ("" + s).toLowerCase()
        // Letters NFD does not decompose (æ ø ß …) fold through the map
        // either way; the full accent map is the fallback when
        // String.prototype.normalize is unavailable.
        var special = { "æ": "ae", "œ": "oe", "ø": "o", "ß": "ss",
                        "ð": "d", "þ": "th", "ł": "l", "đ": "d", "ħ": "h" }
        t = t.replace(/[æœøßðþłđħ]/g, function(ch) { return special[ch] || ch })
        if (typeof t.normalize === "function") {
            try { t = t.normalize("NFD") } catch (e) { }
            t = t.replace(/[\u0300-\u036f]/g, "")
        } else {
            var accents = { "à": "a", "á": "a", "â": "a", "ã": "a", "ä": "a", "å": "a",
                            "è": "e", "é": "e", "ê": "e", "ë": "e",
                            "ì": "i", "í": "i", "î": "i", "ï": "i",
                            "ò": "o", "ó": "o", "ô": "o", "õ": "o", "ö": "o",
                            "ù": "u", "ú": "u", "û": "u", "ü": "u",
                            "ý": "y", "ÿ": "y", "ñ": "n", "ç": "c" }
            t = t.replace(/[àáâãäåèéêëìíîïòóôõöùúûüýÿñç]/g,
                function(ch) { return accents[ch] || ch })
        }
        t = t.split("&").join(" and ")
        t = t.replace(/\s+/g, " ")
        t = t.replace(/[^a-z0-9 ]/g, "")
        return t.replace(/ +/g, " ").replace(/^ +| +$/g, "")
    }

    function _lyricCore(s) {
        var t = (s === null || s === undefined) ? "" : ("" + s)
        t = t.replace(/\([^)]*\)/g, " ").replace(/\[[^\]]*\]/g, " ")
        var feat = /\b(?:feat\.?|ft\.?|featuring)\b/i.exec(t)
        if (feat)
            t = t.substring(0, feat.index)
        t = t.replace(/\s+-\s+(?:\d{4}\s+)?(?:remaster(?:ed)?|live|mixed|edit|version|radio|single)\b.*$/i, "")
        return _foldLyric(t)
    }

    function _lyricTokens(s) {
        var folded = _foldLyric(s)
        if (folded === "")
            return []
        var parts = folded.split(" ")
        var out = []
        for (var i = 0; i < parts.length; i++) {
            if (parts[i] !== "")
                out.push(parts[i])
        }
        return out
    }

    // Requested-artist segments: root.artist split like the lrc.red
    // attempt chain, plus the full artist string as a segment itself.
    function _lyricArtistSegments() {
        var segs = ("" + (artist || "")).split(/\s*(?:,|&|\bfeat\.?\b|\bft\.?\b)\s*/i)
        var out = []
        for (var i = 0; i < segs.length; i++) {
            var seg = segs[i].trim()
            if (seg !== "")
                out.push(seg)
        }
        var full = ("" + (artist || "")).trim()
        if (full !== "")
            out.push(full)
        return out
    }

    function _lyricIdentityScore(candTitle, candArtist) {
        function containsAll(needle, haystack) {
            if (needle.length === 0)
                return false
            for (var ni = 0; ni < needle.length; ni++) {
                if (haystack.indexOf(needle[ni]) < 0)
                    return false
            }
            return true
        }

        var titleScore = 0
        var candFold = _foldLyric(candTitle || "")
        var trackFold = _foldLyric(track || "")
        if (candFold !== "" && candFold === trackFold) {
            titleScore = 3
        } else {
            var candCore = _lyricCore(candTitle || "")
            var trackCore = _lyricCore(track || "")
            if (candCore !== "" && candCore === trackCore) {
                titleScore = 2
            } else if (containsAll(_lyricTokens(candTitle || ""), _lyricTokens(track || ""))
                    || containsAll(_lyricTokens(track || ""), _lyricTokens(candTitle || ""))) {
                titleScore = 1
            }
        }

        var artistScore = 0
        if (("" + (candArtist || "")).trim() !== "") {
            var candArtistFold = _foldLyric(candArtist)
            var candArtistTokens = _lyricTokens(candArtist)
            var segs = _lyricArtistSegments()
            for (var si = 0; si < segs.length && artistScore < 3; si++) {
                if (candArtistFold !== "" && _foldLyric(segs[si]) === candArtistFold)
                    artistScore = 3
            }
            if (artistScore < 3) {
                for (var sj = 0; sj < segs.length; sj++) {
                    if (containsAll(_lyricTokens(segs[sj]), candArtistTokens)) {
                        artistScore = 2
                        break
                    }
                }
            }
            if (artistScore === 0) {
                var shortestTokens = null
                for (var sk = 0; sk < segs.length; sk++) {
                    var segTokens = _lyricTokens(segs[sk])
                    if (segTokens.length > 0
                            && (shortestTokens === null || segTokens.length < shortestTokens.length))
                        shortestTokens = segTokens
                }
                if (shortestTokens !== null) {
                    var overlap = 0
                    for (var so = 0; so < shortestTokens.length; so++) {
                        if (candArtistTokens.indexOf(shortestTokens[so]) >= 0)
                            overlap++
                    }
                    if (overlap >= Math.ceil(shortestTokens.length / 2))
                        artistScore = 1
                }
            }
        }
        return { title: titleScore, artist: artistScore, score: titleScore + artistScore }
    }

    function _lyricIdentityOk(candTitle, candArtist) {
        var id = _lyricIdentityScore(candTitle, candArtist)
        return id.title > 0 && id.artist > 0 && id.score >= 4
    }

    function _fetchLyrics() {
        if (track === "" || artist === "") return
        // "|" inside components is escaped so fields cannot collide
        // across boundaries (old rows are orphaned and re-downloaded —
        // harmless). The "|v2" suffix purges pre-v2 rows on purpose:
        // they were trusted with zero network and may hold another
        // recording's lyrics (identity was never checked then), so
        // they stay orphaned forever. The OFFSET key (_songKey)
        // deliberately keeps the raw join — per-song offsets survive.
        var esc = function(v) { return ("" + v).split("|").join("%7C") }
        var key = esc(artist) + "|" + esc(track) + "|" + esc(album) + "|" + Math.round(length / 1000000) + "|v2"
        if (key === _lyricsTrackKey && _lyricsState === 2) return
        _lyricsTrackKey = key

        var cached = _readLyricsCache(key)
        // Only TTML ("<") and Lastwave ("{") cache rows are trusted with
        // zero network. LRCLIB rows (even with ttmlTried=1) fall through
        // to the provider chain: the improved match chain can find TTML
        // (with agents) that earlier attempts missed. Worst case cost:
        // the match requests retry on every track change for songs with
        // no TTML anywhere (the cached row rides along as fallback and
        // is only applied from _apiChainExhausted). ttmlTried marking
        // is unchanged; it simply no longer grants trust.
        // Lastwave trust depends on quality (peek below): a solo act
        // with no vocalist but word sync is trusted as-is, while a
        // duet (feat./ft./multiple artists) with no voices is not
        // trusted — its row is degraded to a fallback (like LRCLIB
        // rows) so the chain retries TTML with agents instead of
        // pinning that loss forever with zero network; the cached row
        // is then only applied from _apiChainExhausted if nobody finds
        // something better.
        var cachedTrusted = !!cached
            && ((cached.lyricsfile || "").trim().charAt(0) === "<"
                || (cached.lyricsfile || "").trim().charAt(0) === "{")
        if (cachedTrusted && (cached.lyricsfile || "").trim().charAt(0) === "{") {
            try {
                var lwObj = JSON.parse(cached.lyricsfile)
                var lwLines = (lwObj && lwObj.lines) ? lwObj.lines : []
                var esWord = !!(lwObj && lwObj.syncType === "word")
                var hayVoces = false
                for (var vi = 0; vi < lwLines.length; vi++) {
                    if (!lwLines[vi]) continue
                    if (lwLines[vi].vocalist) hayVoces = true
                    if (lwLines[vi].words && lwLines[vi].words.length > 0) esWord = true
                }
                var artistSegs = artist.split(/\s*(?:,|&|\bfeat\.?\b|\bft\.?\b)\s*/i)
                    .filter(function(s) { return s.trim() !== "" })
                var senalDueto = /feat\.|ft\.|featuring/i.test(track)
                    || /feat\.|ft\.|featuring/i.test(artist)
                    || artistSegs.length > 1
                cachedTrusted = esWord && (hayVoces || !senalDueto)
            } catch (e) {
                cachedTrusted = false
            }
        }
        if (cached && cachedTrusted) {
            _applyLyricsData(cached)
            _lyricsState = 2
            _lyricsFailCount = 0
            _lyricsRetryTimer.stop()
            return
        }
        if (_fetchInFlightKey === key) return
        // Abort first (it clears _fetchInFlightKey), then claim the key.
        _abortLyricsXhr()
        _fetchInFlightKey = key
        _lyricsState = 1
        _fetchDeadlineMs = Date.now() + 20000
        _fetchHardDeadlineMs = Date.now() + 35000

        // Providers run in the configured order (_runApiChain); any
        // failure there continues with the next provider. Only runs on
        // track change / first load — never polled. A not-yet-retried
        // LRCLIB cache row rides along as fallback: if every provider
        // misses, it is applied from memory at chain exhaustion and
        // marked ttmlTried=1.
        _runApiChain(key, cached)
    }

    // Per-provider usage stats (APIs tab in the config): one row per
    // provider id, updated with a SELECT-in-transaction + INSERT OR
    // REPLACE of the computed row (same pattern as the offsets table),
    // so recording an attempt never disturbs hits/lastOkMs and vice
    // versa. Stats are best-effort: a storage failure must never break
    // the lyrics chain.
    function _recordApiAttempt(id) {
        var db = _offsetDbConn()
        if (!db) return
        var now = Date.now()
        try {
            db.transaction(function(tx) {
                var rs = tx.executeSql("SELECT attempts, hits, lastOkMs, lastTryMs FROM providerStats WHERE provider = ?", [id])
                var attempts = 0
                var hits = 0
                var lastOkMs = 0
                if (rs && rs.rows.length > 0) {
                    var r = rs.rows.item(0)
                    attempts = r.attempts || 0
                    hits = r.hits || 0
                    lastOkMs = r.lastOkMs || 0
                }
                tx.executeSql("INSERT OR REPLACE INTO providerStats(provider, attempts, hits, lastOkMs, lastTryMs) VALUES (?, ?, ?, ?, ?)",
                    [id, attempts + 1, hits, lastOkMs, now])
            })
        } catch (e) {
        }
    }

    function _recordApiHit(id) {
        var db = _offsetDbConn()
        if (!db) return
        var now = Date.now()
        try {
            db.transaction(function(tx) {
                var rs = tx.executeSql("SELECT attempts, hits, lastOkMs, lastTryMs FROM providerStats WHERE provider = ?", [id])
                var attempts = 0
                var hits = 0
                var lastTryMs = 0
                if (rs && rs.rows.length > 0) {
                    var r = rs.rows.item(0)
                    attempts = r.attempts || 0
                    hits = r.hits || 0
                    lastTryMs = r.lastTryMs || 0
                }
                tx.executeSql("INSERT OR REPLACE INTO providerStats(provider, attempts, hits, lastOkMs, lastTryMs) VALUES (?, ?, ?, ?, ?)",
                    [id, attempts, hits + 1, now, lastTryMs])
            })
        } catch (e) {
        }
    }

    // Fetch order for the provider chain: the configured preferred
    // provider first (1..4; 0 = automatic), then the rest in the
    // default order. A provider counts as enabled unless its config
    // is explicitly false (undefined-safe for pre-existing setups);
    // when every provider is off, all of them run in default order.
    function _apiOrder() {
        var ids = ["lrcRed", "better", "lastwave", "lrclib"]
        var enabled = {
            lrcRed: plasmoid.configuration.lyricsApiLrcRedEnabled !== false,
            better: plasmoid.configuration.lyricsApiBetterEnabled !== false,
            lastwave: plasmoid.configuration.lyricsApiLastwaveEnabled !== false,
            lrclib: plasmoid.configuration.lyricsApiLrclibEnabled !== false
        }
        var anyEnabled = enabled.lrcRed || enabled.better
            || enabled.lastwave || enabled.lrclib
        var allowed = function(id) { return enabled[id] || !anyEnabled }
        var order = []
        var preferredIdx = parseInt(plasmoid.configuration.lyricsApiPreferred, 10) || 0
        if (preferredIdx >= 1 && preferredIdx <= 4) {
            var prefId = ids[preferredIdx - 1]
            if (allowed(prefId))
                order.push(prefId)
        }
        for (var i = 0; i < ids.length; i++) {
            if (allowed(ids[i]) && order.indexOf(ids[i]) < 0)
                order.push(ids[i])
        }
        return order
    }

    // Ordered provider chain: dispatch each provider in _apiOrder()
    // until one applies lyrics (it then never calls back) or the chain
    // is exhausted. lrc.red, Better Lyrics and Lastwave report failure
    // by calling their callback with no arguments; LRCLIB reports
    // (ok, netErr) through onDone. Every dispatch records an attempt.
    function _runApiChain(key, cachedFallback) {
        var order = root._apiOrder()
        var idx = 0
        var hadNetworkError = false
        function stepDone(ok, netErr) {
            if (ok) return
            if (netErr) hadNetworkError = true
            nextStep()
        }
        function nextStep() {
            if (root._lyricsTrackKey !== key) return  // stale
            if (idx >= order.length) {
                root._apiChainExhausted(key, cachedFallback, hadNetworkError)
                return
            }
            var id = order[idx++]
            root._recordApiAttempt(id)
            if (id === "lrcRed")
                root._fetchLrcRed(key, stepDone)
            else if (id === "better")
                root._fetchBetterLyrics(key, stepDone)
            else if (id === "lastwave")
                root._fetchLastwave(key, stepDone)
            else
                root._fetchLyricsLrclib(key, stepDone)
        }
        nextStep()
    }

    // Every provider produced nothing usable for this load: apply the
    // cached fallback if there is one (and persist its one retry),
    // else retry later when a provider failed on the network, or
    // finish as no-lyrics when every answer was a plain miss.
    function _apiChainExhausted(key, cachedFallback, hadNetworkError) {
        if (root._lyricsTrackKey !== key) return  // stale
        if (cachedFallback) {
            var nFb = root._applyLyricsData(cachedFallback)
            if (nFb > 0 || (cachedFallback.plainLyrics || "").trim()) {
                root._markTtmlTried(key)
                root._lyricsState = 2
                root._lyricsFailCount = 0
                _lyricsRetryTimer.stop()
                return
            }
        }
        if (hadNetworkError)
            root._scheduleLyricsRetry()
        else
            root._finishNoLyrics()
    }

    // Better Lyrics (api.betterlyrics.org, documented): syllable-timed
    // TTML (Apple itunes:timing). No key needed for cached responses;
    // 401/404 on a miss simply continue the chain. Duration goes as a
    // parameter (its cache indexes by album+duration); the TTML carries
    // no reliable title, so there is no identity gate here — only a
    // parse peek before applying.
    function _fetchBetterLyrics(key, next) {
        var url = "https://api.betterlyrics.org/getLyrics?s=" + encodeURIComponent(track)
            + "&a=" + encodeURIComponent(artist)
            + "&al=" + encodeURIComponent(album)
        if (length > 0)
            url += "&d=" + Math.round(length / 1000000)
        _lrclibGet(url, function(xhr) {
            if (root._lyricsTrackKey !== key) return  // stale
            if (xhr.status !== 200) {
                next()
                return
            }
            var ttml = ""
            var blScore = null
            try {
                var blObj = JSON.parse(xhr.responseText)
                if (blObj && blObj.ttml)
                    ttml = "" + blObj.ttml
                if (blObj && typeof blObj.score === "number")
                    blScore = blObj.score
            } catch (e) {
                next()
                return
            }
            // Low-confidence fresh match gate (avoid wrong recordings).
            if (blScore !== null && blScore > 0 && blScore < 0.65) {
                next()
                return
            }
            if (ttml.trim().charAt(0) !== "<") {
                next()
                return
            }
            var blProvider = ""
            var blCache = ""
            try {
                blProvider = (xhr.getResponseHeader("X-Provider") || "").trim()
                blCache = (xhr.getResponseHeader("X-Cache-Status") || "").trim()
            } catch (he) { }
            var blSourceLabel = "Better Lyrics"
            if (blProvider !== "" && blProvider.toLowerCase() !== "betterlyrics")
                blSourceLabel += " · " + blProvider
            if (blCache.toUpperCase() === "HIT")
                blSourceLabel += " · " + i18n("Cache")
            // Peek + apply/cache under one guard: a parser exception
            // must fall through to next() exactly once instead of
            // leaving _lyricsState stuck at loading. Once applied, a
            // later exception (e.g. the cache write) must not fire
            // next() over the success — finish as loaded instead.
            var applied = false
            var proceeded = false
            try {
                var peeked = root._parseTtml(ttml, 0)
                if (peeked.length === 0) {
                    proceeded = true
                    next()
                    return
                }
                // Duration sanity: a TTML whose last line ends well
                // past the playing track is a longer version than the
                // one sounding — never apply or cache it.
                if (length > 0) {
                    var durS = Math.round(length / 1000000)
                    var maxEnd = 0
                    for (var ei = 0; ei < peeked.length; ei++) {
                        var lineEnd = peeked[ei].endTimestamp > peeked[ei].timestamp
                            ? peeked[ei].endTimestamp : peeked[ei].timestamp
                        if (lineEnd > maxEnd)
                            maxEnd = lineEnd
                    }
                    if (maxEnd > (durS + 3) * 1000) {
                        proceeded = true
                        next()
                        return
                    }
                }
                root._applyLyricsData({ ttml: ttml, sourceLabel: blSourceLabel })
                root._recordApiHit("better")
                applied = true
                root._writeLyricsCache(key, { ttml: ttml, meta: JSON.stringify({ src: blSourceLabel }) })
                root._lyricsState = 2
                root._lyricsFailCount = 0
                _lyricsRetryTimer.stop()
            } catch (e) {
                if (applied) {
                    root._lyricsState = 2
                    root._lyricsFailCount = 0
                    _lyricsRetryTimer.stop()
                } else if (!proceeded) {
                    proceeded = true
                    next()
                }
            }
        })
    }

    // Lastwave (clashgram.org, documented): word-synced JSON with
    // millisecond timings. Duration is sent whenever it is known —
    // without it the closest match can be a different edition (e.g. a
    // radio edit) — and the reply must pass the same identity and
    // ±3 s duration gates as every other candidate before it is
    // applied or cached.
    function _fetchLastwave(key, next) {
        var durS = length > 0 ? Math.round(length / 1000000) : 0
        var url = "https://clashgram.org/v1/lyrics?title=" + encodeURIComponent(track)
            + "&artist=" + encodeURIComponent(artist)
        if (album !== "")
            url += "&album=" + encodeURIComponent(album)
        if (durS > 0)
            url += "&duration=" + durS
        _lrclibGet(url, function(xhr) {
            if (root._lyricsTrackKey !== key) return  // stale
            if (xhr.status !== 200) {
                next()
                return
            }
            var obj = null
            try {
                obj = JSON.parse(xhr.responseText)
            } catch (e) {
                next()
                return
            }
            if (!obj || !root._lyricIdentityOk(obj.title || "", obj.artist || "")) {
                next()
                return
            }
            if (obj.durationMs && durS > 0
                    && Math.abs(obj.durationMs / 1000 - durS) > 3) {
                next()
                return
            }
            // Parse + apply/cache under one guard (same contract as
            // _fetchBetterLyrics): a parser exception falls through
            // to next() exactly once; after a successful apply a
            // later exception finishes as loaded instead of firing
            // next() over the success.
            var applied = false
            var proceeded = false
            try {
                var parsed = root._parseLastwave(obj)
                if (parsed.length === 0) {
                    proceeded = true
                    next()
                    return
                }
                var lwJson = JSON.stringify(obj)
                root._applyLyricsData({ lastwaveJson: lwJson, sourceLabel: "Lastwave" })
                root._recordApiHit("lastwave")
                applied = true
                var plainTexts = []
                for (var pi = 0; pi < parsed.length; pi++)
                    plainTexts.push(parsed[pi].text || "")
                root._writeLyricsCache(key, { lyricsfile: lwJson,
                    plainLyrics: plainTexts.join("\n"),
                    meta: JSON.stringify({ src: "Lastwave" }) })
                root._lyricsState = 2
                root._lyricsFailCount = 0
                _lyricsRetryTimer.stop()
            } catch (e) {
                if (applied) {
                    root._lyricsState = 2
                    root._lyricsFailCount = 0
                    _lyricsRetryTimer.stop()
                } else if (!proceeded) {
                    proceeded = true
                    next()
                }
            }
        })
    }

    // lrc.red flow (verified live against the public API):
    //   GET /match.json?track=<title>&artist=<artist>[&album=<album>]
    //       [&duration=<seconds>]  ->  { hits: [{isrc, title, artist,
    //       album, duration (s), score, ...}] } ranked best-first.
    //   GET /s/<ISRC>.ttml         ->  TTML document.
    //   GET /s/<ISRC>.json         ->  cheap meta (released year, featured),
    //                                 one best-effort try after the TTML.
    // The identified User-Agent header is shared with LRCLIB (the same
    // _lrclibGet helper sends it; lrc.red accepts it in place of an
    // X-Client-ID, which only browser clients need). ALL hits of an
    // attempt are scanned (no first-hit break): a hit must pass the
    // ±3 s duration gate (when both lengths are known) AND the lyric
    // identity gate against the playing track/artist. Gate-passing
    // hits are ranked by identity score, then duration difference,
    // then the provider score, and up to the first 3 ranked
    // candidates have their TTML tried in order — a single dead TTML
    // must not abandon the spare candidates. Duration alone is not
    // identity — match.json can return another recording at the same
    // length (and did: TobyMac's "Me Without You (Capital Kings
    // Remix)" for Eminem's "Without Me"). Only exhausting the match
    // attempts AND the ranked TTML candidates falls through to
    // LRCLIB exactly as before.
    function _fetchLrcRed(key, nextStep) {
        root._ttmlTryCount = 0
        var durS = length > 0 ? length / 1000000 : 0
        // Sequential attempt chain (same candidate validation and
        // anti-stale guards on every attempt; ranked identity-valid
        // hits are tried per attempt, HTTP/parse failures fall
        // through to the next candidate, then the next attempt):
        //   1. track + artist + album (if any) + duration (if known)
        //   2. track + artist + duration (only when 1 carried album)
        //   3. track + duration only (track alone when no duration)
        //   4. track + each individual artist segment + duration
        // Queries with the full artist string sometimes return only
        // comment hits (rejected by the ±3 s filter) where a simpler
        // query returns the real match first.
        var urls = []
        function matchUrl(art, withAlbum) {
            var u = "https://lrc.red/match.json?track=" + encodeURIComponent(track)
            if (art !== "")
                u += "&artist=" + encodeURIComponent(art)
            if (withAlbum && album !== "")
                u += "&album=" + encodeURIComponent(album)
            if (durS > 0)
                u += "&duration=" + Math.round(durS)
            return u
        }
        urls.push(matchUrl(artist, true))
        if (album !== "")
            urls.push(matchUrl(artist, false))
        urls.push(matchUrl("", false))
        var artistSegs = artist.split(/\s*(?:,|&|\bfeat\.?\b|\bft\.?\b)\s*/i)
        for (var si = 0; si < artistSegs.length; si++) {
            var seg = artistSegs[si].trim()
            if (seg !== "" && seg !== artist.trim())
                urls.push(matchUrl(seg, false))
        }
        urls = urls.slice(0, 3)   // per-load budget: at most 3 match attempts (order preserved)
        var attempt = 0
        function nextAttempt() {
            if (root._pastDeadline()) { nextStep(); return }
            if (attempt >= urls.length) {
                nextStep()
                return
            }
            var murl = urls[attempt++]
        _lrclibGet(murl, function(xhr) {
            if (root._lyricsTrackKey !== key) return  // stale
            var cands = []
            if (xhr.status === 200) {
                try {
                    var hits = JSON.parse(xhr.responseText).hits || []
                    // Units: cand.duration is SECONDS (float, e.g. 276.92)
                    // while the MPRIS length (durS above) is seconds too —
                    // length is µs, so durS = µs / 1e6. Compare in seconds.
                    // Scan ALL hits: collect every gate-passing
                    // candidate, then rank by identity score (desc),
                    // duration difference (asc), provider score (desc).
                    // Up to the first 3 ranked candidates are tried
                    // for TTML in order (see tryTtCand below).
                    for (var i = 0; i < hits.length; i++) {
                        var cand = hits[i]
                        if (!cand || !cand.isrc) continue
                        var code = ("" + cand.isrc).trim().toUpperCase()
                        if (!/^[A-Z0-9]{12}$/.test(code)) continue
                        // ±3 s against the MPRIS length when both are known;
                        // a hit without a duration cannot be validated then.
                        var durDiff = 0
                        if (durS > 0) {
                            if (!cand.duration) continue
                            durDiff = Math.abs(cand.duration - durS)
                            if (durDiff > 3)
                                continue
                        }
                        // Identity gate: the hit must be the playing
                        // recording (title + artist), not just a
                        // same-length namesake.
                        if (!root._lyricIdentityOk(cand.title, cand.artist))
                            continue
                        var idScore = root._lyricIdentityScore(cand.title, cand.artist).score
                        var candScore = (typeof cand.score === "number" && isFinite(cand.score))
                            ? cand.score : null
                        var my = parseInt(cand.year, 10)
                        var candYear = (!isNaN(my) && my > 0) ? my : 0
                        var candColor = ""
                        var candCover = ""
                        var candExplicit = null
                        if (typeof cand.color === "string")
                            candColor = cand.color.trim()
                        if (typeof cand.cover === "string")
                            candCover = cand.cover.trim()
                        if (cand.explicit === true || cand.explicit === false)
                            candExplicit = cand.explicit === true
                        cands.push({ code: code, idScore: idScore,
                            durDiff: durDiff, candScore: candScore,
                            year: candYear, color: candColor,
                            cover: candCover, explicit: candExplicit })
                    }
                } catch (e) {
                    cands = []
                }
            }
            if (cands.length === 0) {
                nextAttempt()
                return
            }
            // SAME ranking tuple as the single-winner scan before:
            // identity score (desc), duration difference (asc),
            // provider score (desc, null counts as -Infinity).
            cands.sort(function(a, b) {
                if (a.idScore !== b.idScore)
                    return b.idScore - a.idScore
                if (a.durDiff !== b.durDiff)
                    return a.durDiff - b.durDiff
                var acs = a.candScore !== null ? a.candScore : -Infinity
                var bcs = b.candScore !== null ? b.candScore : -Infinity
                if (acs !== bcs)
                    return bcs - acs
                return 0
            })
            // Try the TTML of the ranked candidates in order (max 3):
            // a candidate whose TTML fails (non-200, empty, bad prefix
            // or unparseable) falls through to the next candidate —
            // NEVER straight to nextStep. Only exhausting the
            // candidates reaches nextAttempt() (and, once the match
            // attempts are exhausted, nextStep there).
            function tryTtCand(idx) {
                // Soft deadline only trims optional retries: the first
                // TTML candidate is always tried.
                if (idx > 0 && root._pastDeadline()) { nextStep(); return }
                if (root._ttmlTryCount >= 3) { nextStep(); return }
                if (idx >= Math.min(3, cands.length)) {
                    nextAttempt()
                    return
                }
                var tCand = cands[idx]
                var isrc = tCand.code
                var matchYear = tCand.year
                var matchColor = tCand.color
                var matchCover = tCand.cover
                var matchExplicit = tCand.explicit
            root._ttmlTryCount++
            _lrclibGet("https://lrc.red/s/" + isrc + ".ttml", function(x2) {
                if (root._lyricsTrackKey !== key) return  // stale
                var ttml = (x2.status === 200 && x2.responseText) ? x2.responseText : ""
                if (ttml.trim().charAt(0) !== "<") {
                    tryTtCand(idx + 1)
                    return
                }
                // Validate the parse BEFORE any side effect (cover
                // fallback / apply): an unparseable TTML moves on to
                // the next ranked candidate untouched.
                var peeked = root._parseTtml(ttml, 0)
                if (peeked.length === 0) {
                    tryTtCand(idx + 1)
                    return
                }
                // Apply + cache INSTANTLY with match-only meta (year /
                // color / cover / explicit already known from the hit).
                var matchMetaStr = JSON.stringify({ year: matchYear, featured: [],
                    released: "", explicit: matchExplicit,
                    genres: [], color: matchColor, cover: matchCover })
                root._applyLyricsData({ ttml: ttml, meta: matchMetaStr })
                root._recordApiHit("lrcRed")
                root._writeLyricsCache(key, { ttml: ttml, meta: matchMetaStr })
                root._lyricsState = 2
                root._lyricsFailCount = 0
                _lyricsRetryTimer.stop()
                // Async enrichment (best-effort): /s/<ISRC>.json refines
                // meta in memory + the cached row's meta column only;
                // the lyrics are NOT re-applied. Any failure keeps the
                // match meta already in place.
                _lrclibGet("https://lrc.red/s/" + isrc + ".json", function(x3) {
                    if (root._lyricsTrackKey !== key) return  // stale
                    if (!(x3 && x3.status === 200 && x3.responseText)) return
                    var metaYear = matchYear
                    var metaFeatured = []
                    var metaReleased = ""
                    var metaExplicit = matchExplicit
                    var metaGenres = []
                    var metaColor = matchColor
                    var metaCover = matchCover
                    try {
                        var sm = JSON.parse(x3.responseText)
                        if (!sm) return
                        var rel = ("" + (sm.released || "")).trim()
                        var ym = /^\d{4}/.exec(rel)
                        if (ym) metaYear = parseInt(ym[0], 10)
                        if (/^\d{4}-\d{2}-\d{2}/.test(rel))
                            metaReleased = rel
                        if (sm.featured && sm.featured.length !== undefined) {
                            for (var fi = 0; fi < sm.featured.length; fi++) {
                                var fn = sm.featured[fi]
                                if (typeof fn === "string" && fn.trim() !== "")
                                    metaFeatured.push(fn.trim())
                            }
                        }
                        if (sm.explicit === true || sm.explicit === false)
                            metaExplicit = sm.explicit === true
                        if (sm.genres && sm.genres.length !== undefined) {
                            for (var gi2 = 0; gi2 < sm.genres.length; gi2++) {
                                var gn2 = sm.genres[gi2]
                                if (typeof gn2 === "string" && gn2.trim() !== "")
                                    metaGenres.push(gn2.trim())
                            }
                        }
                        if (typeof sm.color === "string" && sm.color.trim() !== "")
                            metaColor = sm.color.trim()
                        if (typeof sm.cover === "string" && sm.cover.trim() !== "")
                            metaCover = sm.cover.trim()
                    } catch (me) {
                        return
                    }
                    var metaStr = JSON.stringify({ year: metaYear, featured: metaFeatured,
                        released: metaReleased, explicit: metaExplicit,
                        genres: metaGenres, color: metaColor, cover: metaCover })
                    root._setLyricsMeta(root._parseLyricsMeta(metaStr))
                    var db = root._offsetDbConn()
                    if (db) {
                        db.transaction(function(tx) {
                            tx.executeSql("UPDATE lyricsCache SET meta = ? WHERE trackKey = ?",
                                [metaStr, key])
                        })
                    }
                }, 5000)
            })
            }
            tryTtCand(0)
        }, 5000)
        }
        nextAttempt()
    }

    function _fetchLyricsLrclib(key, onDone) {
        root._fetchInFlightKey = key
        var url = "https://lrclib.net/api/get"
            + "?artist_name=" + encodeURIComponent(artist)
            + "&track_name=" + encodeURIComponent(track)
        if (album !== "")
            url += "&album_name=" + encodeURIComponent(album)
        if (length > 0)
            url += "&duration=" + Math.round(length / 1000000)

        _lrclibGet(url, function(xhr) {
            if (root._lyricsTrackKey !== key) return  // stale
            if (xhr.status === 200) {
                try {
                    var resp = JSON.parse(xhr.responseText)
                    // Identity guard: a direct-get record naming another
                    // recording is neither applied nor cached — fall
                    // through to the search instead. No identity fields
                    // on the response keeps the previous behaviour.
                    if ((resp.trackName || resp.artistName)
                            && !root._lyricIdentityOk(resp.trackName || "", resp.artistName || "")) {
                        root._searchLyricsFallback(key, onDone)
                        return
                    }
                    var nResp = root._applyLyricsData(resp)
                    if (resp.instrumental === true
                            || (nResp === 0 && !(resp.plainLyrics || "").trim())) {
                        onDone(false, false)
                        return
                    }
                    root._writeLyricsCache(key, resp)
                    root._lyricsState = 2
                    root._lyricsFailCount = 0
                    _lyricsRetryTimer.stop()
                    root._recordApiHit("lrclib")
                    onDone(true, false)
                } catch(e) {
                    onDone(false, true)
                }
            } else if (xhr.status === 404) {
                root._searchLyricsFallback(key, onDone)
            } else {
                onDone(false, true)
            }
        })
    }

    function _tsMs(min, sec, frac) {
        // frac is 1-3 digits of a second: pad right to milliseconds.
        var f = (frac + "000").substring(0, 3)
        return parseInt(min) * 60000 + parseInt(sec) * 1000 + parseInt(f)
    }

    // Materialize an explicit end time for every word. Sources that carry
    // word ends (lyricsfile end_ms, TTML-style data) keep them; start-only
    // sources (LRCLIB lyricsfile, enhanced LRC) get the industry-standard
    // estimate: end = next word start, last word = line end. The last word
    // is additionally capped so it cannot "sing" across a long gap: at most
    // 5 s, and ending 140 ms before the next line when that still leaves a
    // 120 ms fill (Lyrimuse-style tail clamp).
    //
    // Overlap extension for parenthesised echoes ("Bound (bound) to fall…"):
    // the echo sounds OVER the sustained lead word, but start-only data is
    // sequential, so the lead word would be marked complete exactly when
    // the echo starts. When a parenthesised group follows a lead word whose
    // end was estimated (never when explicit), extend the lead end to the
    // echo group's end so both fill simultaneously — guarded to 7 s so a
    // distant next word cannot stretch the lead across an interlude gap.
    function _materializeWordEnds(lines) {
        for (var li = 0; li < lines.length; li++) {
            var line = lines[li]
            var ws = line.words || []
            // Estimate word timings for line-synced-only songs (no word tags
            // in the source): split the line text and distribute its time
            // span proportionally to word lengths. Even-paced lines track
            // the singing well; heavily paused lines drift — hence the
            // config toggle to disable it. Ends are filled below as usual.
            if (plasmoid.configuration.lyricsEstimateKaraoke !== false
                    && ws.length === 0 && line.text && line.text.trim() !== "") {
                var parts = line.text.match(/\S+\s*/g) || []
                if (parts.length >= 2) {
                    var totalChars = 0
                    for (var pi = 0; pi < parts.length; pi++)
                        totalChars += parts[pi].length
                    var spanEnd = line.endTimestamp > line.timestamp
                        ? line.endTimestamp : line.timestamp + 1000
                    var cumChars = 0
                    for (var pj = 0; pj < parts.length; pj++) {
                        ws.push({
                            text: parts[pj],
                            start: Math.round(line.timestamp
                                + cumChars / totalChars * (spanEnd - line.timestamp)),
                            end: 0
                        })
                        cumChars += parts[pj].length
                    }
                    line.words = ws
                }
            }
            var explicit = []
            for (var ei = 0; ei < ws.length; ei++)
                explicit.push(!!(ws[ei].end && ws[ei].end > ws[ei].start))
            for (var wi = 0; wi < ws.length; wi++) {
                var w = ws[wi]
                if (!w.end || w.end <= w.start) {
                    // Next word start after this one (TTML backing words can
                    // start before the lead word they follow in document
                    // order, so an immediate neighbour may be unusable).
                    w.end = 0
                    for (var ni = wi + 1; ni < ws.length; ni++) {
                        if (ws[ni].start > w.start) { w.end = ws[ni].start; break }
                    }
                    if (w.end === 0) {
                        if (line.endTimestamp > w.start)
                            w.end = line.endTimestamp
                        else
                            w.end = w.start + 1000
                    }
                }
                // The tail cap below only estimates; an explicit end (xe)
                // from the source is never overwritten.
                if (wi === ws.length - 1 && !w.xe) {
                    var cap = w.start + 5000
                    if (w.end > cap) w.end = cap
                    if (li + 1 < lines.length) {
                        var tail = lines[li + 1].timestamp - 140
                        if (tail - w.start >= 120 && w.end > tail) w.end = tail
                    }
                }
                if (w.end < w.start) w.end = w.start
            }
            // Parenthesised echo groups extend the previous lead word.
            var isBg = []
            var depth = 0
            for (var bi = 0; bi < ws.length; bi++) {
                var bt = ws[bi].text ? ws[bi].text : ""
                isBg.push(depth > 0 || bt.indexOf("(") >= 0)
                depth += (bt.split("(").length - 1) - (bt.split(")").length - 1)
                if (depth < 0) depth = 0
            }
            for (var gi = 1; gi < ws.length; gi++) {
                // TTML words carry an explicit isBg flag: the paren
                // heuristic (and its lead-word extension) only applies to
                // words without one (LRCLIB route).
                if (!isBg[gi] || isBg[gi - 1] || explicit[gi - 1]
                        || ws[gi].isBg !== undefined || ws[gi - 1].isBg !== undefined) continue
                var gj = gi
                while (gj + 1 < ws.length && isBg[gj + 1]) gj++
                // Guard measures the extension itself (group end minus
                // the lead's original end), so a group closing the line
                // works even with no next line / endTimestamp 0.
                var groupEnd = ws[gj].end
                var leadEndOrig = ws[gi - 1].end
                if (groupEnd > leadEndOrig && groupEnd - leadEndOrig <= 7000)
                    ws[gi - 1].end = groupEnd
            }
        }
        return lines
    }

    // ── TTML (lrc.red) ───────────────────────────────────────────────────
    // Times arrive as "33.642" (seconds), "0:33.642" or "1:05.453"; return
    // integer ms, or -1 for anything else. An "h:mm:ss.mmm" clock is also
    // accepted for completeness.
    function _ttmlTimeMs(s) {
        var head, frac, fracMs, parts, total, i, v
        if (s === null || s === undefined) return -1
        s = ("" + s).trim()
        if (s === "") return -1
        var dot = s.indexOf(".")
        head = dot >= 0 ? s.substring(0, dot) : s
        frac = dot >= 0 ? s.substring(dot + 1).replace(/\D.*$/, "") : ""
        fracMs = frac === "" ? 0 : parseInt((frac + "000").substring(0, 3), 10)
        if (isNaN(fracMs)) return -1
        parts = head.split(":")
        if (parts.length < 1 || parts.length > 3) return -1
        total = 0
        for (i = 0; i < parts.length; i++) {
            if (!/^\d+$/.test(parts[i])) return -1
            v = parseInt(parts[i], 10)
            total = total * 60 + v
        }
        return total * 1000 + fracMs
    }

    // Attribute-name → RegExp cache (built once per distinct name;
    // the regexes carry no /g flag, so exec state never leaks).
    property var _ttmlAttrRes: ({})
    function _ttmlAttr(tag, name) {
        var re = _ttmlAttrRes[name]
        if (!re) {
            re = new RegExp("(?:^|\\s)" + name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
                + "\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')")
            _ttmlAttrRes[name] = re
        }
        var m = re.exec(tag)
        if (!m) return ""
        return m[1] !== undefined ? m[1] : (m[2] !== undefined ? m[2] : "")
    }

    function _ttmlDecode(s) {
        if (s.indexOf("&") < 0) return s
        var out
        out = s.replace(/&#x([0-9a-fA-F]+);/g, function(full, h) {
                try { return String.fromCodePoint(parseInt(h, 16)) }
                catch (e) { return full }
            })
            .replace(/&#(\d+);/g, function(full, d) {
                try { return String.fromCodePoint(parseInt(d, 10)) }
                catch (e) { return full }
            })
        out = out.replace(/&quot;/g, '"').replace(/&apos;/g, "'")
            .replace(/&lt;/g, "<").replace(/&gt;/g, ">")
            .replace(/&nbsp;/g, " ")
        out = out.replace(/&amp;/g, "&")
        return out
    }

    // Songwriters from the TTML header: <songwriter> first, then <composer>
    // elements, then any element carrying name="composer". De-duplicated,
    // order preserved.
    function _ttmlWriters(text) {
        var names, seen, m, name, r
        var reList = [/<songwriter[^>]*>([^<]*)<\/songwriter>/g,
                      /<composer[^>]*>([^<]*)<\/composer>/g,
                      /<[^>]*\bname\s*=\s*"composer"[^>]*>([^<]*)<\/[^>]+>/g]
        names = []
        seen = {}
        for (r = 0; r < reList.length && names.length === 0; r++) {
            reList[r].lastIndex = 0
            while ((m = reList[r].exec(text)) !== null) {
                name = _ttmlDecode(m[1]).replace(/\s+/g, " ").trim()
                if (name !== "" && !seen[name]) {
                    seen[name] = true
                    names.push(name)
                }
            }
        }
        return names
    }

    // TTML parser (string/regex, no XmlListModel): one line per
    // <p begin end ttm:agent>, words from nested <span begin end> with a
    // span stack. Spans whose ttm:role contains "x-bg" mark backing words
    // (isBg:true); "x-translation"/"x-roman" subtrees are dropped. Direct
    // text without a word span is split into words distributed
    // proportionally over its interval (span, then line). Line text joins
    // ALL words (bg included) for the plain fallback; the view splits bg
    // words into a subline. Output lines:
    // {timestamp, endTimestamp (explicit <p> end, 0 if absent), text,
    //  agent ("" if none), sample (whole-line paren group, see below),
    //  words: [{text, start, end, xe, isBg, joinedNext}]}
    // where xe marks an explicit word end that materialization must keep,
    // and joinedNext marks a word whose span closed immediately before
    // the next span opened with no text or whitespace between (glued
    // tokens stay separate words; the view suppresses the space advance).
    function _parseTtml(content, apiOffsetMs) {
        var off = apiOffsetMs || 0
        var result = []
        var tokens = []
        var pos = 0
        _lyricsWriters = _ttmlWriters(content)

        function flushWords(words, buf, bMs, eMs, bg, xe) {
            var toks, total, cum, i, tok, wStart, wEnd, span
            toks = buf.match(/\S+/g) || []
            if (toks.length === 0) return
            total = 0
            for (i = 0; i < toks.length; i++) total += toks[i].length
            span = Math.max(0, eMs - bMs)
            cum = 0
            for (i = 0; i < toks.length; i++) {
                tok = toks[i]
                wStart = Math.round(bMs + cum / total * span)
                cum += tok.length
                wEnd = Math.round(bMs + cum / total * span)
                words.push({ text: tok, start: Math.max(0, wStart),
                             end: Math.max(0, wEnd), joinedNext: false,
                             // xe protects the flush's last word: its end
                             // comes from this span's (or the <p>'s)
                             // explicit end, whatever the token count.
                             xe: !!(xe && i === toks.length - 1), isBg: bg })
            }
        }

        function parseLevel(ctxB, ctxE, ctxBg, ctxIgnore, ctxXe, isNested) {
            var words = [], buf = "", tok, role, bAttr, eAttr, cB, cE, cBg, cIg, child
            // Dif.6 adjacency: true right after a child span has closed at
            // this level. If the very next token is another span opening
            // (no text token — not even whitespace — in between), the
            // last word accumulated so far is glued to what follows.
            var pendingJoin = false
            // Close tags still owed by omitted (invalid-time) spans at
            // this level: their text flows as direct text, so their
            // </span> must not close this level early.
            var strayCloses = 0
            while (pos < tokens.length) {
                tok = tokens[pos++]
                if (tok.charAt(0) === "<") {
                    if (/^<\/span[\s>]/i.test(tok)) {
                        if (strayCloses > 0) { strayCloses--; continue }
                        if (!isNested) continue  // stray close: never truncate the line
                        if (!ctxIgnore) flushWords(words, buf, ctxB, ctxE, ctxBg, ctxXe)
                        return words
                    }
                    if (/^<span[\s>]/i.test(tok)) {
                        role = _ttmlAttr(tok, "ttm:role")
                        bAttr = _ttmlAttr(tok, "begin")
                        eAttr = _ttmlAttr(tok, "end")
                        var bOk = bAttr === "" || _ttmlTimeMs(bAttr) >= 0
                        var eOk = eAttr === "" || _ttmlTimeMs(eAttr) >= 0
                        if (!bOk || !eOk) {
                            // Invalid timing: omit the span — its text
                            // flows as direct text at this level.
                            if (pendingJoin && !ctxIgnore && words.length > 0)
                                words[words.length - 1].joinedNext = true
                            pendingJoin = false
                            if (!ctxIgnore) buf += " "
                            if (!/\/>\s*$/.test(tok)) strayCloses++
                            continue
                        }
                        if (!ctxIgnore) flushWords(words, buf, ctxB, ctxE, ctxBg, ctxXe)
                        buf = ""
                        if (pendingJoin && !ctxIgnore && words.length > 0)
                            words[words.length - 1].joinedNext = true
                        pendingJoin = false
                        cB = bAttr !== "" ? _ttmlTimeMs(bAttr) + off : ctxB
                        cE = eAttr !== "" ? _ttmlTimeMs(eAttr) + off : ctxE
                        cBg = ctxBg || role.indexOf("x-bg") >= 0
                        cIg = ctxIgnore || role.indexOf("x-translation") >= 0
                            || role.indexOf("x-roman") >= 0
                        if (!/\/>\s*$/.test(tok)) {
                            child = parseLevel(cB, cE, cBg, cIg, eAttr !== "" || ctxXe, true)
                            if (!cIg) words = words.concat(child)
                        }
                        // A span just closed here (or self-closed): glue
                        // only counts across non-ignored spans.
                        pendingJoin = !cIg
                        continue
                    }
                    pendingJoin = false
                    if (!ctxIgnore) buf += " "
                    continue
                }
                pendingJoin = false
                if (!ctxIgnore) buf += _ttmlDecode(tok)
            }
            if (!ctxIgnore) flushWords(words, buf, ctxB, ctxE, ctxBg, ctxXe)
            return words
        }

        // Agent definitions (<ttm:agent> in the head): ids declared
        // type="group" are joint-chorus voices (everyone singing).
        // Providers disagree on the id (lrc.red v1000, Apple/Better
        // Lyrics v3, ...), so group agents normalize to "v1000" below;
        // a "person" agent keeps its id even when it happens to be v3.
        var groupAgents = {}
        var headEnd = content.indexOf("<body")
        var headPart = headEnd >= 0 ? content.substring(0, headEnd) : content
        var agRe = /<ttm:agent\b([^>]*)>/g
        var agm
        while ((agm = agRe.exec(headPart)) !== null) {
            var agType = _ttmlAttr(agm[1], "type")
            var agId = _ttmlAttr(agm[1], "xml:id")
            if (agId !== "" && agType === "group")
                groupAgents[agId] = true
        }

        // Sections with a stack: <div> pushes its songPart ("" when it
        // carries none — that never replaces the current section),
        // </div> pops to the previous one. A <p> inherits begin/end
        // from its container divs when it carries none of its own.
        var pRe = /<div\b[^>]*>|<\/div\s*>|<p\b([^>]*)>([\s\S]*?)<\/p>/g
        var pm, pBegin, pEnd, lineB, lineE, lineWords, allText, i2, lineGlue, wordText
        var divStack = []
        function stackSection() {
            for (var si = divStack.length - 1; si >= 0; si--) {
                if (divStack[si].sp !== "") return divStack[si].sp
            }
            return ""
        }
        function stackAttr(name) {
            for (var si = divStack.length - 1; si >= 0; si--) {
                if (divStack[si][name] !== "") return divStack[si][name]
            }
            return ""
        }
        while ((pm = pRe.exec(content)) !== null) {
            if (pm[0].charAt(1) === "/") {
                if (divStack.length > 0) divStack.pop()
                continue
            }
            if (pm[1] === undefined) {
                if (/\/>\s*$/.test(pm[0])) continue  // self-closed div: no push
                var sp = _ttmlAttr(pm[0], "lrc:songPart")
                if (sp === "") sp = _ttmlAttr(pm[0], "itunes:songPart")
                divStack.push({ sp: _ttmlDecode(sp).trim(),
                                b: _ttmlAttr(pm[0], "begin"),
                                e: _ttmlAttr(pm[0], "end") })
                continue
            }
            pBegin = _ttmlAttr(pm[1], "begin")
            if (pBegin === "") pBegin = stackAttr("b")
            var pBeginMs = _ttmlTimeMs(pBegin)
            if (pBeginMs < 0) continue  // no valid begin even inherited: skip line
            pEnd = _ttmlAttr(pm[1], "end")
            if (pEnd === "") pEnd = stackAttr("e")
            var pEndMs = _ttmlTimeMs(pEnd)
            lineB = Math.max(0, pBeginMs + off)
            lineE = (pEnd !== "" && pEndMs >= 0) ? Math.max(0, pEndMs + off) : 0
            tokens = pm[2].match(/<[^>]+>|[^<]+/g) || []
            pos = 0
            lineWords = parseLevel(lineB, lineE > lineB ? lineE : lineB, false, false, lineE > lineB, false)
            // Paren inference, only when no span carried x-bg (explicit
            // roles win, as before). Depth is tracked per word exactly
            // like the view's heuristic: a word is inside when depth > 0
            // on entry or it contains "(" itself.
            //  a) The whole line is one closed paren group (depth > 0 for
            //     every word, exactly one group, back to 0 at the end):
            //     a sample/adlib line — strip the edge parens, isBg=false
            //     everywhere, sample=true (the view mirror-aligns it).
            //  b) A paren segment inside a lead line: mark its words
            //     isBg=true (rest explicit false); text stays untouched
            //     here, the view strips edge parens in the subline.
            var lineSample = false
            var hasXbg = false
            for (i2 = 0; i2 < lineWords.length; i2++) {
                if (lineWords[i2].isBg) hasXbg = true
            }
            if (!hasXbg && lineWords.length > 0) {
                var pDepth = 0
                var pGroups = 0
                var pAllIn = true
                var pAnyIn = false
                var pInFlags = []
                for (i2 = 0; i2 < lineWords.length; i2++) {
                    var pwt = lineWords[i2].text ? lineWords[i2].text : ""
                    if (pwt.trim() === "") {
                        pInFlags.push(false)
                        continue
                    }
                    var pIn = pDepth > 0 || pwt.indexOf("(") >= 0
                    pInFlags.push(pIn)
                    if (pIn) pAnyIn = true
                    else pAllIn = false
                    if (pDepth === 0 && pwt.indexOf("(") >= 0) pGroups++
                    pDepth += (pwt.split("(").length - 1) - (pwt.split(")").length - 1)
                    if (pDepth < 0) pDepth = 0
                }
                if (pAllIn && pGroups === 1 && pDepth === 0) {
                    lineSample = true
                    // Strip the first "(" and last ")" by their real
                    // position in the line (the group need not start
                    // at the first token's edge).
                    for (i2 = 0; i2 < lineWords.length; i2++) {
                        var openAt = lineWords[i2].text.indexOf("(")
                        if (openAt >= 0) {
                            lineWords[i2].text = lineWords[i2].text.substring(0, openAt)
                                + lineWords[i2].text.substring(openAt + 1)
                            break
                        }
                    }
                    for (i2 = lineWords.length - 1; i2 >= 0; i2--) {
                        var closeAt = lineWords[i2].text.lastIndexOf(")")
                        if (closeAt >= 0) {
                            lineWords[i2].text = lineWords[i2].text.substring(0, closeAt)
                                + lineWords[i2].text.substring(closeAt + 1)
                            break
                        }
                    }
                    var cleanedWords = []
                    for (i2 = 0; i2 < lineWords.length; i2++) {
                        lineWords[i2].isBg = false
                        if (lineWords[i2].text !== "")
                            cleanedWords.push(lineWords[i2])
                    }
                    lineWords = cleanedWords
                } else if (pAnyIn && pDepth === 0) {
                    // Only infer a segment when its group closes within
                    // the line; an unclosed group stays plain lead.
                    for (i2 = 0; i2 < lineWords.length; i2++)
                        lineWords[i2].isBg = pInFlags[i2] ? true : false
                }
            }
            allText = ""
            lineGlue = false
            for (i2 = 0; i2 < lineWords.length; i2++) {
                wordText = lineWords[i2].text || ""
                if (wordText !== "") {
                    // Syllable-glued words (joinedNext / trailing "-")
                    // take no separator, same rule as the view's
                    // _leadText — otherwise syllables of one word
                    // render with a spurious space in the flat text.
                    if (allText !== "" && !lineGlue) allText += " "
                    allText += wordText
                    lineGlue = lineWords[i2].joinedNext === true
                        || /-\s*$/.test(wordText)
                }
            }
            var lineAgent = _ttmlAttr(pm[1], "ttm:agent")
            if (lineAgent !== "" && groupAgents[lineAgent])
                lineAgent = "v1000"
            result.push({ timestamp: lineB, endTimestamp: lineE, text: allText,
                          agent: lineAgent, sample: lineSample,
                          section: stackSection(), words: lineWords })
        }
        result.sort(function(a, b) { return a.timestamp - b.timestamp })
        _materializeWordEnds(result)
        // Fill a missing/non-positive line end (no explicit <p> end) so
        // overlapping TTML voices can be recognised as still sounding:
        // the line's latest word end when it extends past its start,
        // else the next line's start (or start + 4000 ms on the last).
        for (var eli = 0; eli < result.length; eli++) {
            var eline = result[eli]
            if (eline.endTimestamp > eline.timestamp) continue
            var emaxEnd = 0
            var ews = eline.words || []
            for (var ewi = 0; ewi < ews.length; ewi++) {
                if (ews[ewi].end > emaxEnd) emaxEnd = ews[ewi].end
            }
            if (emaxEnd > eline.timestamp)
                eline.endTimestamp = emaxEnd
            else if (eli + 1 < result.length)
                eline.endTimestamp = result[eli + 1].timestamp
            else
                eline.endTimestamp = eline.timestamp + 4000
        }
        return result
    }

    // Detect whole-line balanced parenthesised ad-lib/sample lines consistently
    // across non-TTML providers (Lastwave, LRCLIB lyricsfile, Enhanced LRC).
    function _applyWholeLineSample(line) {
        if (!line || !line.text || line.sample === true) return line
        var ws = line.words || []
        for (var k = 0; k < ws.length; k++) {
            if (ws[k] && ws[k].isBg === true) return line
        }
        var trimmed = ("" + line.text).trim()
        if (trimmed.length < 3 || trimmed.charAt(0) !== "(" || trimmed.charAt(trimmed.length - 1) !== ")")
            return line
        var depth = 0
        for (var ci = 0; ci < trimmed.length; ci++) {
            var ch = trimmed.charAt(ci)
            if (ch === "(") depth++
            else if (ch === ")") depth--
            if (depth === 0 && ci < trimmed.length - 1)
                return line
            if (depth < 0)
                return line
        }
        if (depth !== 0) return line
        line.sample = true
        line.text = trimmed.substring(1, trimmed.length - 1).trim()
        if (ws.length > 0) {
            for (var i2 = 0; i2 < ws.length; i2++) {
                var openAt = ws[i2].text ? ws[i2].text.indexOf("(") : -1
                if (openAt >= 0) {
                    ws[i2].text = ws[i2].text.substring(0, openAt) + ws[i2].text.substring(openAt + 1)
                    break
                }
            }
            for (var j2 = ws.length - 1; j2 >= 0; j2--) {
                var closeAt = ws[j2].text ? ws[j2].text.lastIndexOf(")") : -1
                if (closeAt >= 0) {
                    ws[j2].text = ws[j2].text.substring(0, closeAt) + ws[j2].text.substring(closeAt + 1)
                    break
                }
            }
            var cleaned = []
            for (var c2 = 0; c2 < ws.length; c2++) {
                ws[c2].isBg = false
                if (ws[c2].text !== "") cleaned.push(ws[c2])
            }
            line.words = cleaned
        }
        return line
    }

    // Parse an LRCLIB lyricsfile (structured YAML) without a YAML library:
    // LRCLIB emits one regular shape, so a targeted line parser is enough.
    // Output lines: {timestamp, endTimestamp, text, words: [{text, start, end}]}
    // Word entries usually carry only a start time (end_ms is optional in
    // the format and LRCLIB does not emit it); ends are materialized above.
    function _parseLyricsfile(content, apiOffsetMs) {
        var off = apiOffsetMs || 0
        var result = []
        // Two passes per item: fields (text/start_ms/end_ms) accumulate
        // in pending objects in ANY order and the item is only created
        // when it closes, so a start_ms before text never loses the
        // line/word. An item that never gets text is discarded whole
        // (without touching the previous item).
        var pendLine = null
        var pendWord = null
        var inLines = false
        var inWords = false

        function scalar(raw) {
            var v = raw.trim()
            if (v.charAt(0) === "'")
                return v.replace(/^'/, "").replace(/'$/, "").replace(/''/g, "'")
            if (v.charAt(0) === '"') {
                try { return JSON.parse(v) } catch (e) { return v.replace(/^"/, "").replace(/"$/, "") }
            }
            return v
        }
        function flushWord() {
            if (pendWord === null) return
            if (pendLine !== null && pendWord.text !== null && pendWord.text !== "") {
                var w = { text: pendWord.text, start: pendWord.start || 0, end: pendWord.end || 0 }
                if (pendWord.xe) w.xe = true
                pendLine.words.push(w)
            }
            pendWord = null
        }
        function flushLine() {
            flushWord()
            if (pendLine !== null && pendLine.text !== null && pendLine.text !== "") {
                pendLine.agent = ""
                pendLine.sample = false
                pendLine.section = ""
                result.push(pendLine)
            }
            pendLine = null
            inWords = false
        }
        function ensureLine() {
            if (pendLine === null)
                pendLine = { text: null, timestamp: 0, endTimestamp: 0, words: [] }
        }
        function startWord(init) {
            ensureLine()
            flushWord()
            pendWord = init
            inWords = true
        }

        var lines = content.split("\n")
        for (var i = 0; i < lines.length; i++) {
            var ln = lines[i]
            if (/^lines:\s*$/.test(ln)) { inLines = true; continue }
            if (!inLines) continue

            var m
            if ((m = /^- text:\s*(.*)$/.exec(ln))) {
                flushLine()
                pendLine = { text: scalar(m[1]), timestamp: 0, endTimestamp: 0, words: [] }
            } else if ((m = /^- start_ms:\s*(\d+)\s*$/.exec(ln))) {
                flushLine()
                pendLine = { text: null, timestamp: Math.max(0, parseInt(m[1]) + off), endTimestamp: 0, words: [] }
            } else if ((m = /^- end_ms:\s*(\d+)\s*$/.exec(ln))) {
                flushLine()
                pendLine = { text: null, timestamp: 0, endTimestamp: Math.max(0, parseInt(m[1]) + off), words: [] }
            } else if ((m = /^  - text:\s*(.*)$/.exec(ln))) {
                startWord({ text: scalar(m[1]), start: 0, end: 0, xe: false })
            } else if ((m = /^  - start_ms:\s*(\d+)\s*$/.exec(ln))) {
                startWord({ text: null, start: Math.max(0, parseInt(m[1]) + off), end: 0, xe: false })
            } else if ((m = /^  - end_ms:\s*(\d+)\s*$/.exec(ln))) {
                startWord({ text: null, start: 0, end: Math.max(0, parseInt(m[1]) + off), xe: true })
            } else if (pendWord !== null && (m = /^    text:\s*(.*)$/.exec(ln))) {
                pendWord.text = scalar(m[1])
            } else if (pendLine !== null && !inWords && (m = /^  text:\s*(.*)$/.exec(ln))) {
                pendLine.text = scalar(m[1])
            } else if (pendWord !== null && (m = /^    start_ms:\s*(\d+)\s*$/.exec(ln))) {
                pendWord.start = Math.max(0, parseInt(m[1]) + off)
            } else if (pendWord !== null && (m = /^    end_ms:\s*(\d+)\s*$/.exec(ln))) {
                pendWord.end = Math.max(0, parseInt(m[1]) + off)
                pendWord.xe = true
            } else if (pendLine !== null && !inWords && (m = /^  start_ms:\s*(\d+)\s*$/.exec(ln))) {
                pendLine.timestamp = Math.max(0, parseInt(m[1]) + off)
            } else if (pendLine !== null && !inWords && (m = /^  end_ms:\s*(\d+)\s*$/.exec(ln))) {
                pendLine.endTimestamp = Math.max(0, parseInt(m[1]) + off)
            }
        }
        flushLine()

        result.sort(function(a, b) { return a.timestamp - b.timestamp })
        for (var j = 0; j < result.length; j++) {
            if (result[j].endTimestamp <= result[j].timestamp && j + 1 < result.length)
                result[j].endTimestamp = result[j + 1].timestamp
            result[j].words = result[j].words.filter(function(w) { return w.text !== "" })
            _applyWholeLineSample(result[j])
        }
        return _materializeWordEnds(result)
    }

    // Enhanced LRC parser: leading [mm:ss.xx] stamps (one or more per line)
    // plus optional <mm:ss.xx> word tags inside the line text. A global
    // [offset:] tag (wherever it appears) shifts every timestamp.
    function _parseLrc(lrcContent, apiOffsetMs) {
        var apiOff = apiOffsetMs || 0
        var om = /\[offset:([+-]?\d+)\]/i.exec(lrcContent)
        var lrcOff = om ? parseInt(om[1]) : 0
        var off = apiOff + lrcOff
        var result = []
        var lines = lrcContent.split("\n")
        var stampRe = /^\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]/
        var wordTagRe = /<(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?>/g

        for (var i = 0; i < lines.length; i++) {
            var rest = lines[i]
            var stamps = []
            var sm
            while ((sm = stampRe.exec(rest)) !== null) {
                stamps.push(_tsMs(sm[1], sm[2], sm[3] || ""))
                rest = rest.substring(sm[0].length)
            }
            if (stamps.length === 0) continue

            var words = []
            var plain = ""
            var tags = []
            var wm
            wordTagRe.lastIndex = 0
            while ((wm = wordTagRe.exec(rest)) !== null)
                tags.push({ start: _tsMs(wm[1], wm[2], wm[3] || "") + off, index: wm.index, len: wm[0].length })
            var prefixIdx = -1
            if (tags.length > 0) {
                var prefix = rest.substring(0, tags[0].index)
                plain = prefix
                if (prefix.trim() !== "") {
                    prefixIdx = words.length
                    words.push({ text: prefix, start: Math.max(0, stamps[0] + off) })
                }
                for (var t = 0; t < tags.length; t++) {
                    var segEnd = (t + 1 < tags.length) ? tags[t + 1].index : rest.length
                    var segText = rest.substring(tags[t].index + tags[t].len, segEnd)
                    plain += segText
                    if (segText !== "")
                        words.push({ text: segText, start: Math.max(0, tags[t].start) })
                }
            } else {
                plain = rest
            }

            for (var s = 0; s < stamps.length; s++) {
                result.push({
                    timestamp: Math.max(0, stamps[s] + off),
                    endTimestamp: 0,
                    agent: "",
                    sample: false,
                    section: "",
                    text: plain.trim(),
                    // Clone so per-line end materialization cannot leak
                    // between entries sharing the same repeated stamps.
                    // The prefix word (before the first tag) rides its
                    // own stamp: shifted by the delta to this stamp.
                    words: words.map(function(w, wi) {
                        var st = w.start
                        if (wi === prefixIdx)
                            st = Math.max(0, stamps[s] + off)
                        return { text: w.text, start: st, end: 0 }
                    })
                })
            }
        }
        result.sort(function(a, b) { return a.timestamp - b.timestamp })
        for (var j = 0; j < result.length; j++) {
            if (j + 1 < result.length)
                result[j].endTimestamp = result[j + 1].timestamp
            _applyWholeLineSample(result[j])
        }
        return _materializeWordEnds(result)
    }

    // ── Lastwave (clashgram.org) ─────────────────────────────────────────
    // Word-synced JSON in milliseconds: lines carry {start, end, text,
    // isBg, vocalist, words: [{text, start, end}]}. Output lines mirror
    // the TTML parser's shape: {timestamp, endTimestamp, text, agent,
    // sample, section, words: [{text, start, end, xe, isBg, joinedNext}]}.
    // Echo lines (isBg) merge into the previous line as bg words —
    // the TTML x-bg shape — so the view sweeps them as the subline
    // under the lead instead of a standalone static line.
    // A line's text is its own when present, otherwise its words joined
    // with no space after a joinedNext (hyphen-final) word — the same
    // rule _parseTtml uses. A line with text but no words gets tokens
    // distributed proportionally by character length over its span
    // (xe only on the last token).
    function _parseLastwave(obj) {
        var result = []
        if (!obj || !obj.lines || obj.lines.length === undefined)
            return root._materializeWordEnds(result)
        for (var li = 0; li < obj.lines.length; li++) {
            var ln = obj.lines[li] || {}
            var lStart = Math.max(0, ln.start || 0)
            var lEnd = Math.max(0, ln.end || 0)
            var words = []
            var srcWords = (ln.words && ln.words.length !== undefined) ? ln.words : []
            for (var wi = 0; wi < srcWords.length; wi++) {
                var sw = srcWords[wi] || {}
                var wText = sw.text ? ("" + sw.text) : ""
                words.push({ text: wText,
                             start: Math.max(0, sw.start || 0),
                             end: Math.max(0, sw.end || 0),
                             xe: true,
                             // Leave isBg undefined on non-bg lines so paren-depth
                             // splitting & simultaneous lead extension run properly.
                             isBg: ln.isBg ? true : undefined,
                             joinedNext: /-\s*$/.test(wText) })
            }
            // Derive joinedNext from the authoritative line text when
            // present: Lastwave splits words/punctuation into chunks
            // ("out" + "side", "side" + ",") with no join signal, so
            // chunks adjacent in ln.text glue together. The hyphen
            // joins above stay as fallback: this only ever adds one.
            if (typeof ln.text === "string" && ln.text !== "") {
                var alignCursor = 0
                var alignPrevEnd = -1
                for (var ai = 0; ai < words.length; ai++) {
                    var aTxt = words[ai].text || ""
                    if (aTxt === "")
                        continue
                    var aIdx = ln.text.indexOf(aTxt, alignCursor)
                    if (aIdx < 0)
                        continue
                    if (ai > 0 && alignPrevEnd >= 0 && aIdx === alignPrevEnd
                            && !/^[(\[\{"]/.test(aTxt)
                            && !/^\s/.test(aTxt)
                            && !/\s$/.test(words[ai - 1].text || ""))
                        words[ai - 1].joinedNext = true
                    alignCursor = aIdx + aTxt.length
                    alignPrevEnd = alignCursor
                }
            }
            var text = ""
            if (typeof ln.text === "string" && ln.text !== "") {
                text = ln.text
            } else {
                var glue = false
                for (var ti = 0; ti < words.length; ti++) {
                    var wt = words[ti].text || ""
                    if (wt !== "") {
                        if (text !== "" && !glue)
                            text += " "
                        text += wt
                        glue = words[ti].joinedNext === true || /-\s*$/.test(wt)
                    }
                }
            }
            if (words.length === 0 && text !== "") {
                var toks = text.match(/\S+/g) || []
                var total = 0
                for (var ki = 0; ki < toks.length; ki++)
                    total += toks[ki].length
                var span = Math.max(0, lEnd - lStart)
                var cum = 0
                for (var kj = 0; kj < toks.length; kj++) {
                    var tokText = toks[kj]
                    var wStart = Math.round(lStart + (total > 0 ? cum / total * span : 0))
                    cum += tokText.length
                    var wEnd = Math.round(lStart + (total > 0 ? cum / total * span : 0))
                    words.push({ text: tokText,
                                 start: Math.max(0, wStart),
                                 end: Math.max(0, wEnd),
                                 xe: kj === toks.length - 1,
                                 isBg: ln.isBg ? true : undefined,
                                 joinedNext: /-\s*$/.test(tokText) })
                }
            }
            if (ln.isBg && result.length > 0
                    && result[result.length - 1].words
                    && result[result.length - 1].words.length > 0) {
                var prevLine = result[result.length - 1]
                for (var mi = 0; mi < words.length; mi++)
                    prevLine.words.push(words[mi])
                if (lEnd > prevLine.endTimestamp)
                    prevLine.endTimestamp = lEnd
                if (text !== "")
                    prevLine.text = prevLine.text ? prevLine.text + " " + text : text
            } else {
                var lwLine = { timestamp: lStart, endTimestamp: lEnd, text: text,
                               agent: ln.vocalist ? ("" + ln.vocalist).trim() : "",
                               sample: ln.isBg === true, section: "",
                               words: words }
                if (!ln.isBg)
                    _applyWholeLineSample(lwLine)
                result.push(lwLine)
            }
        }
        result.sort(function(a, b) { return a.timestamp - b.timestamp })
        return root._materializeWordEnds(result)
    }

    property real _allowBackwardUntilMs: 0
    Connections {
        target: root._activePlayer
        function onPositionChanged() {
            if (!root._activePlayer) return
            var repUs = root._activePlayer.position
            var now = Date.now()
            // Ignore tiny backward MPRIS jitter during continuous playback
            // so extrapolated position never snaps backward on a stale tick.
            if (root.isPlaying && now > root._allowBackwardUntilMs
                    && repUs < root.position && (root.position - repUs) < 600000) {
                return
            }
            root.position = repUs
            root._anchorNow()
        }
    }

    Timer {
        id: positionTimer
        interval: 250
        // !root._covered is essential here: without it, occluding
        // lyricsPositionTimer (above) would START this 250 ms fallback
        // (its condition inverts lyricsPositionTimer.running).
        running: root.isPlaying && root.length > 0 && !root._covered && !lyricsPositionTimer.running
        repeat: true
        onTriggered: root._extrapolatePosition()
    }

    onTrackChanged: {
        _artDebounceTimer.stop()
        artRefreshTimer.stop()
        if (track === "" || track === "Not Playing") {
            root._applyArt("")
        } else if (!root._isValidArtUrl(root._rawAlbumArt)) {
            root._applyArt("")
        } else if (root._artOwnerPlayerId !== root._activePlayerId) {
            // Different player but already publishing valid art.
            root._applyArt(root._rawAlbumArt)
        } else if (root._rawAlbumArt !== root._artOwnerUrl) {
            // Art URL already updated for the new track.
            root._applyArt(root._rawAlbumArt)
        } else if (root.album === "" || root.album !== root._artOwnerAlbum) {
            // Same URL carried over from the previous track: drop it until
            // the player publishes the new cover instead of showing the old
            // album over the new song.
            root._applyArt("")
        }
        root._allowBackwardUntilMs = Date.now() + 900
        root.position = root._activePlayer?.position ?? 0
        root._anchorNow()
        _scheduleArtRefresh()
        root._flushColorSampler()
        root._syncedLyrics = []
        root._plainLyrics = ""
        root._lyricsState = 0
        root._fetchInFlightKey = ""
        root._lyricsTrackKey = ""
        root._lyricsFailCount = 0
        root._lyricsWordSync = false
        root._lyricsWriters = []
        root._lyricsSource = ""
        root._lyricsYear = 0
        root._lyricsFeatured = []
        root._lyricsReleased = ""
        root._lyricsExplicit = null
        root._lyricsGenres = []
        root._lyricsColor = ""
        root._lyricsCover = ""
        _lyricsRetryTimer.stop()
        _abortLyricsXhr()
        if (_lyricsWanted)
            _lyricsFetchTimer.restart()
    }
    onIsPlayingChanged: {
        root._allowBackwardUntilMs = Date.now() + 900
        root.position = root._activePlayer?.position ?? 0
        root._anchorNow()
    }
    onLengthChanged: {
        var curLen = root.length
        if (root._liveDvrKey !== root._liveIdentityKey) {
            root._liveDvrKey = root._liveIdentityKey
            root._liveLastLenUs = curLen > 0 ? curLen : 0
            root._liveLenGrowHits = 0
            root._liveDvrConfirmed = false
        } else {
            if (curLen > 0 && root._liveLastLenUs > 0
                    && (curLen - root._liveLastLenUs) >= 400000
                    && (curLen - root._liveLastLenUs) < 30000000) {
                root._liveLenGrowHits++
                if (root._liveLenGrowHits >= 2)
                    root._liveDvrConfirmed = true
            }
            if (curLen > 0)
                root._liveLastLenUs = curLen
        }
        if (length > 0 && _lyricsState === 0 && track !== "" && _lyricsWanted)
            _lyricsFetchTimer.restart()
    }

    Timer {
        id: artRefreshTimer
        interval: 300
        repeat: false
        onTriggered: {
            // Refresh the artwork without touching playback. Pausing and then
            // calling Play() a few ms later used to force players to re-publish
            // their artUrl, but some clients (Spotify, for one) ignore a Play()
            // that arrives right after a Pause() and stay paused, so playback
            // stopped on every track change.
            _artDebounceTimer.restart()
            root._flushColorSampler()
        }
    }

    function _scheduleArtRefresh() {
        if (!plasmoid.configuration.artRefreshEnabled) return
        artRefreshTimer.stop()
        if (root.isPlaying) artRefreshTimer.start()
    }

    function togglePlaying() {
        if (!root._activePlayer) return
        root._activePlayer.PlayPause()
    }
    function next() {
        if (!root._activePlayer) return
        root._flipDirection = -1
        root._activePlayer.Next()
    }
    function previous() {
        if (!root._activePlayer) return
        root._flipDirection = 1
        root._activePlayer.Previous()
    }
    function seek(positionUs) {
        if (!root._activePlayer) return
        var clampedUs = positionUs
        if (length > 0)
            clampedUs = Math.max(0, Math.min(length, clampedUs))
        // Compute the relative offset from our own extrapolated position
        // (the one the lyrics/slider paint), NOT _activePlayer.position:
        // the player only reports its position on pause/seek events, so it
        // can be seconds stale and the jump would land in the wrong place
        // while the UI (optimistically set below) shows the target.
        var offset = Math.round(clampedUs - root.position)
        root._allowBackwardUntilMs = Date.now() + 900
        root._activePlayer.Seek(offset)
        root.position = clampedUs
        root._anchorNow()
        // The player's Seeked emission resyncs root.position via
        // onPositionChanged; until then the extrapolation above holds.
    }

    // Seek from the LYRIC timeline (word/line/dot clicks): the view
    // works in displayed position (real − effective offset), so a
    // lyric-timeline target T must land the player at T + offset for
    // the clicked word/line to light up immediately. Real-timeline
    // seeks (sliders, hairline scrub) use seek() directly.
    function seekLyric(positionUs) {
        seek(positionUs + root._effectiveOffsetMs * 1000)
    }

    function formatTime(us) {
        var totalSec = Math.floor(us / 1000000)
        var h = Math.floor(totalSec / 3600)
        var m = Math.floor((totalSec % 3600) / 60)
        var s = totalSec % 60
        var ss = s < 10 ? "0" + s : "" + s
        if (h > 0) return h + ":" + (m < 10 ? "0" + m : m) + ":" + ss
        return m + ":" + ss
    }

    // ── Album art color sampling (smooth crossfade, zero black flash) ─────
    // Hold the previous track's colors while the new cover loads and samples;
    // only reset to neutral when playback truly stops.
    property color _sampledTint: colors.glassTint
    property color _sampledGradientTop: "#1A1B1E"
    property color _sampledGradientBottom: "#0E0F11"
    property color _sampledPrimaryColor: "#ffffff"
    property bool _hasSampledColor: false
    readonly property bool _sampledIsDark: true
    property bool _releasingSampled: false

    // Stop transition: keep the sampled color while the tint alpha fades
    // out (flipping to colors.glassTint = pure black in dark glass is the
    // stop blink), crossfade the solid gradients to the neutral solid
    // background, and only then drop _hasSampledColor (invisible by then).
    function _releaseSampledColors() {
        if (!root._hasSampledColor || root._releasingSampled) return
        root._releasingSampled = true
        root._sampledGradientTop = colors.solidBackground
        root._sampledGradientBottom = colors.solidBackground
        root._sampledPrimaryColor = colors.foreground
        _sampledReleaseTimer.restart()
    }
    Timer {
        id: _sampledReleaseTimer
        interval: 560
        repeat: false
        onTriggered: {
            root._releasingSampled = false
            if (root.track === "")
                root._hasSampledColor = false
        }
    }
    Behavior on _sampledTint { enabled: root._hasSampledColor; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }
    Behavior on _sampledGradientTop { enabled: root._hasSampledColor; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }
    Behavior on _sampledGradientBottom { enabled: root._hasSampledColor; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }
    Behavior on _sampledPrimaryColor { enabled: root._hasSampledColor; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }

    function _latchSampledColors() {
        if (!albumColorSampler.hasSampledColor) return
        if (root.track === "" || root.albumArt === root._noAlbumUrl) return
        if (albumColorSampler.artUrl !== root.albumArt) return
        root._sampledTint = albumColorSampler.tintColor
        root._sampledGradientTop = albumColorSampler.gradientTopColor
        root._sampledGradientBottom = albumColorSampler.gradientBottomColor
        root._sampledPrimaryColor = albumColorSampler.primaryColor
        root._hasSampledColor = true
        root._releasingSampled = false
    }

    Connections {
        target: albumColorSampler
        // Latch on every output: the sampler assigns tint, gradientTop,
        // gradientBottom and primaryColor in order, so the last one that
        // actually changes must re-read the full set (mono covers keep the
        // same white primary while their gradients still change).
        function onTintColorChanged() { root._latchSampledColors() }
        function onGradientTopColorChanged() { root._latchSampledColors() }
        function onGradientBottomColorChanged() { root._latchSampledColors() }
        function onPrimaryColorChanged() { root._latchSampledColors() }
        function onHasSampledColorChanged() {
            if (albumColorSampler.hasSampledColor) {
                root._latchSampledColors()
            } else if (root.track === "") {
                // Only a truly stopped player releases the held tint, and
                // only via the smooth release (never an instant flip to
                // the pure-black glassTint while the alpha still fades).
                root._releaseSampledColors()
            }
        }
    }

    // ── Artist logo resolution (source priority configurable:
    // 0 = Fanart.tv first, 1 = Apple first; TheAudioDB always last) ──
    readonly property bool _artistLogoEnabled: plasmoid.configuration.artistLogoEnabled !== false
    // Default (incl. instances where the key was never saved) is Apple
    // first; only an explicit stored 0 selects Fanart.tv first.
    readonly property int _artistLogoPriority: plasmoid.configuration.artistLogoPriority === 0 ? 0 : 1
    readonly property string _artistLogoFanartKey: (plasmoid.configuration.artistLogoFanartKey || "").trim()
    property string _artistLogoUrl: ""
    property var _artistLogoBbox: null
    property string _artistLogoSource: ""
    // Multi-artist resolved entries: [{ key, name, url, bbox, source }]
    property var _artistLogos: []
    property int _extraArtistCount: 0
    property string _extraArtistNames: ""
    property string _lastLogoKey: ""
    property string _artistThumbUrl: ""
    property string _thumbPrimaryNorm: ""
    property int _thumbReqId: 0
    property var _thumbXhr: null
    property int _logoReqId: 0
    property real _logoRateLimitUntilMs: 0
    property var _logoXhr: null
    // In-flight logo XHRs keyed by reqId ({} -> [xhr, ...]): every lane
    // (Fanart/MusicBrainz/Apple/AudioDB) registers here so a track change
    // or the Apple deadline can abort ALL of them, not just the slot.
    property var _logoXhrs: ({})
    property var _logoPendingQueue: []
    readonly property real _logoHitTtlMs: 30 * 24 * 3600 * 1000   // 30 days
    readonly property real _logoMissTtlMs: 7 * 24 * 3600 * 1000   // 7 days

    function _logoNormalizeKey(name) {
        return _foldLyric((name || "").trim())
    }

    function _logoStripLeadingThe(folded) {
        return folded.replace(/^the\s+/, "")
    }

    function _artistLogoIdentityOk(requested, candName, candAlt) {
        var reqFold = _foldLyric(requested)
        if (reqFold === "") return false
        var cands = [candName || ""]
        if (candAlt) {
            var altParts = ("" + candAlt).split(/[,\/;]/)
            for (var ai = 0; ai < altParts.length; ai++)
                cands.push(altParts[ai])
        }
        var reqNoThe = _logoStripLeadingThe(reqFold)
        for (var i = 0; i < cands.length; i++) {
            var cf = _foldLyric(cands[i])
            if (cf === "") continue
            if (cf === reqFold) return true
            if (reqNoThe !== "" && _logoStripLeadingThe(cf) === reqNoThe) return true
        }
        return false
    }

    function _validLogoUrl(u) {
        var s = ("" + (u || "")).trim()
        if (s.indexOf("https://") !== 0) return false
        return /\.(?:png|webp|svg|jpe?g)(?:[?#].*)?$/i.test(s)
    }

    function _readArtistLogoCache(key) {
        if (!key) return null
        var db = _offsetDbConn()
        if (!db) return null
        var row = null
        try {
            db.readTransaction(function(tx) {
                var rs = tx.executeSql(
                    "SELECT logoUrl, source, mbid, status, fetchedMs, bboxJson FROM artistLogos WHERE artistKey = ?",
                    [key])
                if (rs.rows.length > 0) {
                    var r = rs.rows.item(0)
                    var bbox = null
                    if (r.bboxJson) {
                        try { bbox = JSON.parse(r.bboxJson) } catch (be) { bbox = null }
                    }
                    row = {
                        logoUrl: r.logoUrl || "",
                        source: r.source || "",
                        mbid: r.mbid || "",
                        status: r.status || "",
                        fetchedMs: Number(r.fetchedMs) || 0,
                        bbox: bbox
                    }
                }
            })
        } catch (e) {
            return null
        }
        return row
    }

    function _writeArtistLogoCache(key, logoUrl, source, mbid, status, bbox) {
        if (!key) return
        var db = _offsetDbConn()
        if (!db) return
        try {
            var bboxStr = bbox ? JSON.stringify(bbox) : ""
            db.transaction(function(tx) {
                tx.executeSql(
                    "INSERT OR REPLACE INTO artistLogos(artistKey, logoUrl, source, mbid, status, fetchedMs, bboxJson) VALUES (?, ?, ?, ?, ?, ?, ?)",
                    [key, logoUrl || "", source || "", mbid || "", status || "", Date.now(), bboxStr])
                root._pruneArtistLogosTx(tx)
            })
        } catch (e) { }
    }

    function _persistArtistLogoBbox(artistKey, url, bbox) {
        if (!url || !bbox) return
        var targetKey = artistKey || root._lastLogoKey
        if (url === root._artistLogoUrl)
            root._artistLogoBbox = bbox
        var updated = false
        var list = Array.isArray(root._artistLogos) ? root._artistLogos.slice() : []
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].url === url && (!artistKey || list[i].key === artistKey)) {
                list[i] = {
                    key: list[i].key,
                    name: list[i].name,
                    url: list[i].url,
                    bbox: bbox,
                    source: list[i].source
                }
                if (!targetKey) targetKey = list[i].key
                updated = true
            }
        }
        if (updated) root._artistLogos = list
        if (!targetKey) return
        var db = _offsetDbConn()
        if (!db) return
        try {
            db.transaction(function(tx) {
                tx.executeSql(
                    "UPDATE artistLogos SET bboxJson = ? WHERE artistKey = ? AND logoUrl = ?",
                    [JSON.stringify(bbox), targetKey, url])
            })
        } catch (e) { }
    }

    function _logoXhrRegister(reqId, xhr) {
        var id = "" + (reqId || root._logoReqId)
        if (!root._logoXhrs[id])
            root._logoXhrs[id] = []
        if (root._logoXhrs[id].indexOf(xhr) < 0)
            root._logoXhrs[id].push(xhr)
    }

    function _logoXhrForget(reqId, xhr) {
        var id = "" + (reqId || root._logoReqId)
        var arr = root._logoXhrs[id]
        if (arr) {
            for (var i = 0; i < arr.length; i++) {
                if (arr[i] === xhr) {
                    arr.splice(i, 1)
                    break
                }
            }
            if (arr.length === 0)
                delete root._logoXhrs[id]
        }
        if (root._logoXhr === xhr)
            root._logoXhr = null
    }

    // Abort every registered XHR for reqId (0 = all reqIds). The Apple
    // token fetch is settled through its single settle function so
    // _appleTokenFetching can never stay stuck; its waiters then run
    // their stale/inconclusive paths exactly once.
    function _abortLogoXhrsForReq(reqId) {
        var targets = []
        var keys = Object.keys(root._logoXhrs)
        for (var ki = 0; ki < keys.length; ki++) {
            if (reqId !== 0 && keys[ki] !== ("" + reqId))
                continue
            var arr = root._logoXhrs[keys[ki]]
            delete root._logoXhrs[keys[ki]]
            for (var ai = 0; ai < arr.length; ai++)
                targets.push({ reqId: Number(keys[ki]) || 0, xhr: arr[ai] })
        }
        for (var ti = 0; ti < targets.length; ti++) {
            var tx = targets[ti].xhr
            if (root._logoXhr === tx)
                root._logoXhr = null
            if (tx === root._appleTokenXhr && root._appleTokenSettle) {
                root._appleTokenSettle("", "inconclusive")
                continue
            }
            tx.onreadystatechange = null
            tx.onerror = null
            tx.ontimeout = null
            try { tx.abort() } catch (e) { }
        }
    }

    function _abortLogoXhr() {
        _abortLogoXhrsForReq(0)
        if (_logoXhr) {
            try { _logoXhr.abort() } catch (e) { }
            _logoXhr = null
        }
        _appleLogoDeadlineTimer.stop()
        root._appleLaneAbort = null
    }

    function _logoHttpGetJson(url, reqId, onDone, userAgent, timeoutMs) {
        _abortLogoXhrsForReq(reqId)
        var xhr = new XMLHttpRequest()
        var finished = false
        function complete(data, status) {
            if (finished) return
            finished = true
            root._logoXhrForget(reqId, xhr)
            if (reqId !== root._logoReqId) return
            if (status === 429)
                root._logoRateLimitUntilMs = Date.now() + 60000
            onDone(data, status)
        }
        xhr.timeout = (timeoutMs && timeoutMs > 0) ? timeoutMs : 8000
        _logoXhr = xhr
        root._logoXhrRegister(reqId, xhr)
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            if (xhr.status === 429) {
                complete(null, 429)
                return
            }
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    complete(JSON.parse(xhr.responseText), xhr.status)
                } catch (e) {
                    complete(null, xhr.status)
                }
            } else {
                complete(null, xhr.status)
            }
        }
        xhr.ontimeout = function() { complete(null, 0) }
        xhr.onerror = function() { complete(null, 0) }
        try {
            xhr.open("GET", url)
            if (userAgent)
                xhr.setRequestHeader("User-Agent", userAgent)
            xhr.send()
        } catch (e) {
            complete(null, 0)
        }
    }

    function _splitCollabArtists(rawName) {
        var full = ("" + (rawName || "")).trim()
        if (full === "") return []
        var parts = full.split(/\s*(?:;|\s+(?:feat\.?|ft\.?|featuring)\s+|\s+[×x]\s+|,\s+|\s+&\s+)\s*/i)
        var out = []
        var seen = {}
        for (var i = 0; i < parts.length; i++) {
            var p = (parts[i] || "").trim()
            if (p === "") continue
            var k = _logoNormalizeKey(p)
            if (k === "" || seen[k]) continue
            seen[k] = true
            out.push({ key: k, name: p })
        }
        return out
    }

    function _hasExplicitCollab(rawName) {
        return /(?:;|\s+(?:feat\.?|ft\.?|featuring)\s+|\s+×\s+)/i.test("" + (rawName || ""))
    }

    function _updateLogoEntry(slotIdx, key, name, logoUrl, bbox, source) {
        var arr = Array.isArray(root._artistLogos) ? root._artistLogos.slice() : []
        if (slotIdx < 0 || slotIdx >= arr.length) return
        arr[slotIdx] = { key: key, name: name, url: logoUrl || "", bbox: bbox || null, source: source || "" }
        root._artistLogos = arr
        if (slotIdx === 0) {
            root._artistLogoUrl = logoUrl || ""
            root._artistLogoBbox = bbox || null
            root._artistLogoSource = source || ""
        }
    }

    function _pickFanartLogo(data) {
        if (!data) return ""
        var lists = [data.hdmusiclogo, data.musiclogo]
        for (var li = 0; li < lists.length; li++) {
            var arr = lists[li]
            if (!Array.isArray(arr) || arr.length === 0) continue
            var best = null
            var bestScore = -1
            for (var i = 0; i < arr.length; i++) {
                var item = arr[i]
                if (!item || !_validLogoUrl(item.url)) continue
                var lang = ("" + (item.lang || "")).toLowerCase()
                var langBonus = (lang === "en" || lang === "") ? 10000 : 0
                var likes = parseInt(item.likes, 10)
                if (isNaN(likes)) likes = 0
                var score = langBonus + likes
                if (score > bestScore) {
                    bestScore = score
                    best = item.url
                }
            }
            if (best) return best
        }
        return ""
    }

    // ── Apple Music editorial artwork (logo) ─────────────────────────
    // Unofficial route used by other clients (Metrolist/SimpMusic):
    // anonymous web-player JWT -> iTunes Search for the Apple artist id ->
    // amp-api artist detail with extend=editorialArtwork. The logo lives
    // at attributes.editorialArtwork.musicContentColorLogoTrimmed (a
    // {w}x{h} URL template). Default lane order is Apple -> Fanart.tv ->
    // TheAudioDB (artistLogoPriority=1); the token scrape runs at most
    // once per JWT lifetime hereafter (cached in metaCache). The whole
    // lane is bounded by a 7000 ms single-shot deadline; only a
    // definitive empty answer earns the appleMiss negative cache,
    // timeouts/errors never do.
    property string _appleToken: ""
    property real _appleTokenExpMs: 0
    property bool _appleTokenFailed: false
    property bool _appleTokenFetching: false
    property bool _appleTokenLoaded: false
    property var _appleTokenWaiters: []
    property var _appleTokenXhr: null
    property var _appleTokenSettle: null
    property var _appleLaneAbort: null

    Timer {
        id: _appleLogoDeadlineTimer
        interval: 7000
        repeat: false
        onTriggered: {
            var f = root._appleLaneAbort
            if (f) f()
        }
    }

    function _b64DecodeAscii(str) {
        var abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        var clean = ("" + str).replace(/-/g, "+").replace(/_/g, "/")
        while (clean.length % 4)
            clean += "="
        var out = ""
        var acc = 0, nbits = 0
        for (var i = 0; i < clean.length; i++) {
            var ch = clean.charAt(i)
            if (ch === "=")
                break
            var v = abc.indexOf(ch)
            if (v < 0)
                continue
            acc = (acc << 6) | v
            nbits += 6
            if (nbits >= 8) {
                nbits -= 8
                out += String.fromCharCode((acc >> nbits) & 0xff)
            }
        }
        return out
    }

    function _jwtPartJson(part) {
        try {
            return JSON.parse(root._b64DecodeAscii(part))
        } catch (e) {
            return null
        }
    }

    function _metaCacheGet(key) {
        var db = _offsetDbConn()
        if (!db)
            return null
        var row = null
        try {
            db.readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT value, fetchedMs FROM metaCache WHERE key = ?", [key])
                if (rs.rows.length > 0) {
                    var r = rs.rows.item(0)
                    row = { value: r.value || "", fetchedMs: Number(r.fetchedMs) || 0 }
                }
            })
        } catch (e) {
            return null
        }
        return row
    }

    function _metaCacheSet(key, value) {
        var db = _offsetDbConn()
        if (!db)
            return
        try {
            db.transaction(function(tx) {
                tx.executeSql("INSERT OR REPLACE INTO metaCache(key, value, fetchedMs) VALUES (?, ?, ?)",
                              [key, value || "", Date.now()])
            })
        } catch (e) { }
    }

    // Single settle point for a token fetch: always releases
    // _appleTokenFetching (success, error, timeout and abort alike).
    // outcome: "ok" | "definitive" (scrape answered empty) |
    // "inconclusive" (timeout/error/abort — never negatively cached).
    function _appleTokenFlush(tok, outcome, markFailed) {
        root._appleTokenFetching = false
        root._appleTokenXhr = null
        if (tok)
            root._appleTokenFailed = false
        else if (markFailed)
            root._appleTokenFailed = true
        var waiters = root._appleTokenWaiters
        root._appleTokenWaiters = []
        for (var i = 0; i < waiters.length; i++)
            waiters[i](tok, outcome)
    }

    function _appleTokenAccept(tok) {
        var parts = ("" + tok).split(".")
        if (parts.length !== 3)
            return false
        var head = root._jwtPartJson(parts[0])
        var body = root._jwtPartJson(parts[1])
        if (!head || !body || head.kid !== "WebPlayKid" || !body.exp)
            return false
        root._appleToken = tok
        root._appleTokenExpMs = Number(body.exp) * 1000
        root._metaCacheSet("appleJwt", tok)
        return root._appleTokenExpMs > Date.now() + 60000
    }

    function _appleGetToken(cb, force, reqId) {
        var now = Date.now()
        if (!force && root._appleToken !== "" && root._appleTokenExpMs > now + 60000) {
            cb(root._appleToken, "ok")
            return
        }
        if (!force && !root._appleTokenLoaded) {
            root._appleTokenLoaded = true
            var stored = root._metaCacheGet("appleJwt")
            if (stored && stored.value && root._appleTokenAccept(stored.value)) {
                cb(root._appleToken, "ok")
                return
            }
        }
        if (root._appleTokenFailed && !force) {
            cb("", "definitive")
            return
        }
        if (force) {
            root._appleToken = ""
            root._appleTokenExpMs = 0
            root._appleTokenFailed = false
        }
        root._appleTokenWaiters.push(cb)
        if (root._appleTokenFetching)
            return
        root._appleTokenFetching = true
        var settled = false
        var tracked = []
        var sawError = false
        function settle(tok, outcome, markFailed) {
            if (settled) return
            settled = true
            if (root._appleTokenSettle === settle)
                root._appleTokenSettle = null
            for (var ti = 0; ti < tracked.length; ti++) {
                var tx = tracked[ti]
                root._logoXhrForget(reqId, tx)
                tx.onreadystatechange = null
                tx.onerror = null
                tx.ontimeout = null
                try { tx.abort() } catch (e) { }
            }
            root._appleTokenFlush(tok, outcome, markFailed)
        }
        root._appleTokenSettle = settle
        var pageXhr = new XMLHttpRequest()
        tracked.push(pageXhr)
        root._appleTokenXhr = pageXhr
        root._logoXhrRegister(reqId, pageXhr)
        pageXhr.timeout = 2500
        pageXhr.onreadystatechange = function() {
            if (pageXhr.readyState !== 4 || settled)
                return
            root._logoXhrForget(reqId, pageXhr)
            var srcs = []
            if (pageXhr.status === 200) {
                var re = /src="((?:https?:\/\/[^"]*\/assets\/|\/assets\/)index[^"]*\.js)"/g
                var m
                var html = pageXhr.responseText || ""
                while ((m = re.exec(html)) !== null && srcs.length < 3)
                    srcs.push(m[1])
            }
            if (pageXhr.status !== 200) {
                settle("", "inconclusive", false)
                return
            }
            if (srcs.length === 0) {
                settle("", "definitive", true)
                return
            }
            var tryBundle = function(idx) {
                if (settled)
                    return
                if (idx >= srcs.length) {
                    settle("", sawError ? "inconclusive" : "definitive", !sawError)
                    return
                }
                var src = srcs[idx]
                var url = src.indexOf("http") === 0 ? src : "https://music.apple.com" + src
                var bx = new XMLHttpRequest()
                tracked.push(bx)
                root._appleTokenXhr = bx
                root._logoXhrRegister(reqId, bx)
                bx.timeout = 2500
                var bundleDone = false
                function bundleNext() {
                    if (bundleDone) return
                    bundleDone = true
                    root._logoXhrForget(reqId, bx)
                    if (root._appleTokenXhr === bx)
                        root._appleTokenXhr = null
                    tryBundle(idx + 1)
                }
                bx.onreadystatechange = function() {
                    if (bx.readyState !== 4 || bundleDone || settled)
                        return
                    var found = ""
                    if (bx.status === 200) {
                        var jre = /eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g
                        var jm
                        var js = bx.responseText || ""
                        while ((jm = jre.exec(js)) !== null) {
                            if (root._appleTokenAccept(jm[0])) {
                                found = jm[0]
                                break
                            }
                        }
                    } else if (bx.status !== 404) {
                        sawError = true
                    }
                    if (found) {
                        bundleDone = true
                        root._logoXhrForget(reqId, bx)
                        settle(found, "ok", false)
                    } else {
                        bundleNext()
                    }
                }
                bx.onerror = function() { sawError = true; bundleNext() }
                bx.ontimeout = function() { sawError = true; bundleNext() }
                try {
                    bx.open("GET", url)
                    bx.send()
                } catch (e) {
                    sawError = true
                    bundleNext()
                }
            }
            tryBundle(0)
        }
        pageXhr.onerror = function() { settle("", "inconclusive", false) }
        pageXhr.ontimeout = function() { settle("", "inconclusive", false) }
        try {
            pageXhr.open("GET", "https://music.apple.com/us/browse")
            pageXhr.send()
        } catch (e) {
            settle("", "inconclusive", false)
        }
    }

    function _appleSearchArtistId(name, cb, reqId) {
        var xhr = new XMLHttpRequest()
        var settled = false
        function settle(id, outcome) {
            if (settled) return
            settled = true
            root._logoXhrForget(reqId, xhr)
            cb(id, outcome)
        }
        xhr.timeout = 2500
        root._logoXhrRegister(reqId, xhr)
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== 4)
                return
            if (xhr.status === 200) {
                var id = ""
                var parseOk = true
                try {
                    var data = JSON.parse(xhr.responseText)
                    var res = (data && Array.isArray(data.results)) ? data.results : []
                    for (var ri = 0; ri < res.length && id === ""; ri++) {
                        if (res[ri] && res[ri].artistId
                                && root._artistLogoIdentityOk(name, res[ri].artistName || "", ""))
                            id = "" + res[ri].artistId
                    }
                } catch (e) { parseOk = false }
                if (id !== "")
                    settle(id, "ok")
                else
                    settle("", parseOk ? "definitive" : "inconclusive")
            } else if (xhr.status === 404) {
                settle("", "definitive")
            } else {
                settle("", "inconclusive")
            }
        }
        xhr.onerror = function() { settle("", "inconclusive") }
        xhr.ontimeout = function() { settle("", "inconclusive") }
        try {
            xhr.open("GET", "https://itunes.apple.com/search?term="
                + encodeURIComponent(name) + "&entity=musicArtist&limit=5&lang=en_us")
            xhr.send()
        } catch (e) {
            settle("", "inconclusive")
        }
    }

    function _appleEditorialLogoUrl(appleId, name, cb, retried, reqId) {
        root._appleGetToken(function(tok, tokOutcome) {
            if (reqId && reqId !== root._logoReqId) return
            if (!tok) {
                cb("", tokOutcome === "definitive" ? "definitive" : "inconclusive")
                return
            }
            var xhr = new XMLHttpRequest()
            var settled = false
            function settle(url, outcome) {
                if (settled) return
                settled = true
                root._logoXhrForget(reqId, xhr)
                cb(url, outcome)
            }
            xhr.timeout = 3000
            root._logoXhrRegister(reqId, xhr)
            xhr.onreadystatechange = function() {
                if (xhr.readyState !== 4)
                    return
                if ((xhr.status === 401 || xhr.status === 403) && !retried) {
                    settled = true
                    root._logoXhrForget(reqId, xhr)
                    root._appleGetToken(function(tok2, tokOutcome2) {
                        if (reqId && reqId !== root._logoReqId) return
                        if (!tok2) {
                            cb("", tokOutcome2 === "definitive" ? "definitive" : "inconclusive")
                            return
                        }
                        root._appleEditorialLogoUrl(appleId, name, cb, true, reqId)
                    }, true, reqId)
                    return
                }
                if (xhr.status === 200) {
                    var url = ""
                    var parseOk = true
                    try {
                        var data = JSON.parse(xhr.responseText)
                        var arr = (data && Array.isArray(data.data)) ? data.data : []
                        var attrs = (arr.length > 0 && arr[0].attributes) ? arr[0].attributes : null
                        if (attrs && root._artistLogoIdentityOk(name, attrs.name || "", "")) {
                            var ed = attrs.editorialArtwork || {}
                            var cands = [ed.musicContentColorLogoTrimmed, ed.musicContentColorLogo,
                                         ed.artistLogo, attrs.artistLogo]
                            for (var ci = 0; ci < cands.length && url === ""; ci++) {
                                var c = cands[ci]
                                if (!c || !c.url)
                                    continue
                                var sw = parseInt(c.width, 10) || 0
                                var sh = parseInt(c.height, 10) || 0
                                var tw = sw > 0 ? Math.min(1000, sw) : 1000
                                var th = (sw > 0 && sh > 0) ? Math.max(1, Math.round(sh * tw / sw)) : tw
                                var u = ("" + c.url).replace("{w}", tw).replace("{h}", th)
                                    .replace("{c}", "bb").replace("{f}", "png")
                                if (u.indexOf("mzstatic.com") >= 0 && root._validLogoUrl(u))
                                    url = u
                            }
                        }
                    } catch (e) { parseOk = false }
                    if (url !== "")
                        settle(url, "ok")
                    else
                        settle("", parseOk ? "definitive" : "inconclusive")
                } else if (xhr.status === 404) {
                    settle("", "definitive")
                } else {
                    settle("", "inconclusive")
                }
            }
            xhr.onerror = function() { settle("", "inconclusive") }
            xhr.ontimeout = function() { settle("", "inconclusive") }
            try {
                xhr.open("GET", "https://amp-api.music.apple.com/v1/catalog/us/artists/"
                    + encodeURIComponent(appleId)
                    + "?extend=editorialArtwork,hero,keyColor&art[url]=c,f&l=en-US&platform=web")
                xhr.setRequestHeader("Authorization", "Bearer " + tok)
                xhr.setRequestHeader("Origin", "https://music.apple.com")
                xhr.send()
            } catch (e) {
                settle("", "inconclusive")
            }
        }, retried === true, reqId)
    }

    function _resolveArtistWithFallback(slotIdx, item, reqId, onDone) {
        var key = item.key
        var name = item.name
        var cached = _readArtistLogoCache(key)
        var cachedUrl = (cached && cached.status === "ok" && cached.logoUrl) ? cached.logoUrl : ""
        var cachedSrc = (cached && cached.source) ? cached.source : ""
        var cachedMbid = (cached && cached.mbid) ? cached.mbid : ""
        var chainInconclusive = false
        var fanartTriedMbid = ""
        var appleFirst = root._artistLogoPriority === 1

        function finish(url, src, mbid, status, bbox) {
            if (reqId !== root._logoReqId) return
            // Negative-cache policy: a "miss" row (7 d) is written ONLY
            // when the complete chain finished with definitive empty
            // answers (404 / empty API results). Any timeout, network
            // error, abort or exceeded deadline along the way makes the
            // outcome transient instead — never poison the cache.
            if (status === "miss" && chainInconclusive)
                status = "transient"
            if (status !== "transient")
                root._writeArtistLogoCache(key, url, src, mbid, status, bbox || null)
            if (slotIdx >= 0)
                root._updateLogoEntry(slotIdx, key, name, url, bbox || null, src)
            onDone(status === "ok")
        }

        function isDefinitiveStatus(status) {
            return status === 404 || (status >= 200 && status < 300)
        }

        function queryTheAudioDb(allowFanartFollowup) {
            var tUrl = "https://www.theaudiodb.com/api/v1/json/123/search.php?s=" + encodeURIComponent(name)
            root._logoHttpGetJson(tUrl, reqId, function(data, status) {
                if (reqId !== root._logoReqId) return
                if (!data && status !== 200) {
                    if (status === 404 && !cachedUrl) {
                        finish("", "", cachedMbid, "miss", null)
                    } else if (cachedUrl) {
                        finish(cachedUrl, cachedSrc, cachedMbid, "ok", cached ? cached.bbox : null)
                    } else {
                        chainInconclusive = true
                        finish("", "", cachedMbid, "transient", null)
                    }
                    return
                }
                var list = (data && Array.isArray(data.artists)) ? data.artists : []
                var matched = null
                for (var i = 0; i < list.length; i++) {
                    var a = list[i]
                    if (a && root._artistLogoIdentityOk(name, a.strArtist, a.strArtistAlternate)) {
                        matched = a
                        break
                    }
                }
                if (!matched) {
                    finish("", "", cachedMbid, "miss", null)
                    return
                }
                var tadbLogo = root._validLogoUrl(matched.strArtistLogo) ? ("" + matched.strArtistLogo).trim() : ""
                var mbid = ("" + (matched.strMusicBrainzID || "")).trim() || cachedMbid
                if (allowFanartFollowup && root._artistLogoFanartKey && mbid && mbid !== fanartTriedMbid) {
                    queryFanart(mbid, tadbLogo, "theaudiodb", "finish")
                } else if (tadbLogo) {
                    finish(tadbLogo, "theaudiodb", mbid, "ok", null)
                } else {
                    finish("", "", mbid, "miss", null)
                }
            }, "", 3500)
        }

        function queryFanart(mbid, fallbackUrl, fallbackSrc, afterMiss) {
            fanartTriedMbid = mbid
            var fUrl = "https://webservice.fanart.tv/v3/music/"
                + encodeURIComponent(mbid)
                + "?api_key=" + encodeURIComponent(root._artistLogoFanartKey)
            root._logoHttpGetJson(fUrl, reqId, function(data, status) {
                if (reqId !== root._logoReqId) return
                var fanartUrl = root._pickFanartLogo(data)
                if (fanartUrl) {
                    finish(fanartUrl, "fanart.tv", mbid, "ok", null)
                } else if (fallbackUrl) {
                    finish(fallbackUrl, fallbackSrc, mbid, "ok", null)
                } else if (afterMiss === "apple") {
                    if (!isDefinitiveStatus(status))
                        chainInconclusive = true
                    queryAppleThenAudioDb()
                } else if (afterMiss === "audiodb") {
                    // Apple-first order: Fanart already had its chance,
                    // so a miss falls through to TheAudioDB last.
                    if (!isDefinitiveStatus(status))
                        chainInconclusive = true
                    queryTheAudioDb(true)
                } else if (isDefinitiveStatus(status)) {
                    finish("", "", mbid, "miss", null)
                } else {
                    chainInconclusive = true
                    finish("", "", mbid, "transient", null)
                }
            }, "", 4000)
        }

        function queryMusicBrainzThenFanart(fanartAfterMiss, noMbidNext) {
            var mbUrl = "https://musicbrainz.org/ws/2/artist/?query="
                + encodeURIComponent("artist:\"" + name + "\"")
                + "&fmt=json&limit=5"
            root._logoHttpGetJson(mbUrl, reqId, function(data, status) {
                if (reqId !== root._logoReqId) return
                var artists = (data && Array.isArray(data.artists)) ? data.artists : []
                var bestMbid = ""
                for (var i = 0; i < artists.length; i++) {
                    var a = artists[i]
                    var score = parseInt(a.score, 10)
                    if (a && a.id && (isNaN(score) || score >= 88)
                            && root._artistLogoIdentityOk(name, a.name, "")) {
                        bestMbid = a.id
                        break
                    }
                }
                if (bestMbid) {
                    queryFanart(bestMbid, cachedUrl, cachedSrc,
                        fanartAfterMiss === undefined ? "apple" : fanartAfterMiss)
                } else {
                    if (!isDefinitiveStatus(status))
                        chainInconclusive = true
                    if (noMbidNext === "audiodb")
                        queryTheAudioDb(true)
                    else
                        queryAppleThenAudioDb()
                }
            }, "LiquidGlassMusicWidget/1.0 (https://github.com/jaxparrow07/macos-widgets)", 3500)
        }

        function queryAppleThenAudioDb() {
            var appleMissKey = "appleMiss:" + key
            var appleMissRow = root._metaCacheGet(appleMissKey)
            var appleMissAt = appleMissRow ? (Number(appleMissRow.fetchedMs) || 0) : 0
            var appleFreshMiss = appleMissAt > 0
                && (Date.now() - appleMissAt) < root._logoMissTtlMs
            // After an Apple miss: Fanart-first keeps the existing
            // route (TheAudioDB with Fanart follow-up); Apple-first
            // tries Fanart next and TheAudioDB stays the last fallback.
            function afterAppleMiss() {
                if (appleFirst && root._artistLogoFanartKey !== "") {
                    if (cachedMbid !== "" && cachedMbid !== fanartTriedMbid)
                        queryFanart(cachedMbid, "", "", "audiodb")
                    else
                        queryMusicBrainzThenFanart("audiodb", "audiodb")
                } else {
                    queryTheAudioDb(true)
                }
            }
            if (cachedSrc === "apple" && cachedUrl) {
                finish(cachedUrl, "apple", cachedMbid, "ok", cached ? cached.bbox : null)
                return
            }
            if (appleFreshMiss) {
                afterAppleMiss()
                return
            }
            var appleSettled = false
            function settleApple(url, outcome) {
                if (appleSettled) return
                appleSettled = true
                _appleLogoDeadlineTimer.stop()
                if (root._appleLaneAbort === abortAppleLane)
                    root._appleLaneAbort = null
                if (reqId !== root._logoReqId) return
                if (url) {
                    finish(url, "apple", cachedMbid, "ok", null)
                    return
                }
                if (outcome === "definitive") {
                    // Only a definitive empty Apple answer is remembered
                    // as a miss; timeouts/errors/deadline stay transient.
                    root._metaCacheSet(appleMissKey, "1")
                } else {
                    chainInconclusive = true
                }
                afterAppleMiss()
            }
            function abortAppleLane() {
                if (appleSettled) return
                root._abortLogoXhrsForReq(reqId)
                settleApple("", "inconclusive")
            }
            root._appleLaneAbort = abortAppleLane
            _appleLogoDeadlineTimer.restart()
            root._appleSearchArtistId(name, function(appleId, outcome) {
                if (reqId !== root._logoReqId || appleSettled) return
                if (!appleId) {
                    settleApple("", outcome)
                    return
                }
                root._appleEditorialLogoUrl(appleId, name, function(url, outcome2) {
                    if (reqId !== root._logoReqId || appleSettled) return
                    settleApple(url, outcome2)
                }, false, reqId)
            }, reqId)
        }

        function startFanartLane() {
            // Fanart.tv whenever user supplied an API key.
            if (root._artistLogoFanartKey !== "") {
                if (cachedMbid !== "")
                    queryFanart(cachedMbid, cachedUrl, cachedSrc, "apple")
                else
                    queryMusicBrainzThenFanart()
            } else {
                // No Fanart.tv key -> Apple lane, then TheAudioDB fallback.
                queryAppleThenAudioDb()
            }
        }

        if (appleFirst) {
            // Apple first: a cached Apple logo still wins outright;
            // otherwise the Apple lane runs first and its miss routes
            // to Fanart, with TheAudioDB last (afterAppleMiss).
            if (cachedSrc === "apple" && cachedUrl) {
                finish(cachedUrl, "apple", cachedMbid, "ok", cached ? cached.bbox : null)
            } else {
                queryAppleThenAudioDb()
            }
        } else if (cachedSrc === "apple" && cachedUrl && root._artistLogoFanartKey === "") {
            finish(cachedUrl, "apple", cachedMbid, "ok", cached ? cached.bbox : null)
        } else {
            startFanartLane()
        }
    }

    function _scheduleArtistLogoLookup() {
        var raw = (root.artist || "").trim()
        if (!root._artistLogoEnabled || raw === "") {
            _logoFetchTimer.stop()
            root._logoReqId++
            _abortLogoXhr()
            root._lastLogoKey = ""
            root._artistLogoUrl = ""
            root._artistLogoBbox = null
            root._artistLogoSource = ""
            root._artistLogos = []
            root._extraArtistCount = 0
            root._extraArtistNames = ""
            root._logoPendingQueue = []
            return
        }
        var fullKey = _logoNormalizeKey(raw)
        if (fullKey === "") {
            root._lastLogoKey = ""
            root._artistLogoUrl = ""
            root._artistLogoBbox = null
            root._artistLogoSource = ""
            root._artistLogos = []
            root._extraArtistCount = 0
            root._extraArtistNames = ""
            root._logoPendingQueue = []
            return
        }
        // Same artist string (e.g. next track in same album): zero network!
        if (fullKey === root._lastLogoKey)
            return

        root._lastLogoKey = fullKey
        root._logoReqId++
        _abortLogoXhr()
        root._logoPendingQueue = []

        var now = Date.now()
        var parts = _splitCollabArtists(raw)
        var visibleParts = parts.slice(0, 2)
        var extraParts = parts.slice(2)
        var explicitCollab = _hasExplicitCollab(raw) && parts.length >= 2

        // Helper: check cache for a single artist key.
        function cacheState(k) {
            var c = _readArtistLogoCache(k)
            if (!c) return { cached: null, freshOk: false, freshMiss: false, wantsFanart: false }
            var age = now - c.fetchedMs
            var wantsFanart = root._artistLogoFanartKey !== "" && c.source !== "fanart.tv"
            var freshOk = c.status === "ok" && !!c.logoUrl && age < root._logoHitTtlMs
            var freshMiss = c.status === "miss" && age < root._logoMissTtlMs
            return { cached: c, freshOk: freshOk, freshMiss: freshMiss, wantsFanart: wantsFanart }
        }

        // First try full artist string as a single band/entity unless explicit feat./;/× collab.
        var useList = [{ key: fullKey, name: raw }]
        if (explicitCollab) {
            useList = visibleParts
            root._extraArtistCount = extraParts.length
            root._extraArtistNames = extraParts.map(function(x) { return x.name }).join(", ")
        } else if (parts.length >= 2) {
            var fc = cacheState(fullKey)
            if (!fc.freshOk && fc.freshMiss) {
                // Full string already confirmed NOT a single band -> use collaborators!
                useList = visibleParts
                root._extraArtistCount = extraParts.length
                root._extraArtistNames = extraParts.map(function(x) { return x.name }).join(", ")
            } else {
                root._extraArtistCount = 0
                root._extraArtistNames = ""
            }
        } else {
            root._extraArtistCount = 0
            root._extraArtistNames = ""
        }

        var entries = []
        var queue = []
        for (var i = 0; i < useList.length; i++) {
            var it = useList[i]
            var st = cacheState(it.key)
            if (st.freshOk) {
                entries.push({ key: it.key, name: it.name, url: st.cached.logoUrl, bbox: st.cached.bbox, source: st.cached.source })
                if (st.wantsFanart)
                    queue.push({ slotIdx: i, key: it.key, name: it.name, isFullCheck: false })
            } else {
                entries.push({ key: it.key, name: it.name, url: "", bbox: null, source: "" })
                if (!st.freshMiss || st.wantsFanart)
                    queue.push({ slotIdx: i, key: it.key, name: it.name, isFullCheck: (useList.length === 1 && parts.length >= 2) })
            }
        }

        root._artistLogos = entries
        root._artistLogoUrl = entries.length > 0 ? entries[0].url : ""
        root._artistLogoBbox = entries.length > 0 ? entries[0].bbox : null
        root._artistLogoSource = entries.length > 0 ? entries[0].source : ""
        root._logoPendingQueue = queue
        if (queue.length > 0) {
            _logoFetchTimer.interval = 220
            _logoFetchTimer.restart()
        } else {
            _logoFetchTimer.stop()
        }
    }

    // Artist photo (Deezer): cached in the artistLogos table under a
    // "|thumb" key suffix. No API key needed (public search endpoint).
    // MPRIS artists often arrive as "Name feat. Other": the feat. suffix
    // (and everything after it) is stripped before the query AND before
    // the exact normalized match, so a featured artist never becomes
    // the query. No exact match -> no new thumb (never guess another
    // artist's picture).

    function _stripFeatSuffix(s) {
        var t = (s === null || s === undefined) ? "" : ("" + s)
        var m = /\b(?:feat\.?|ft\.?|featuring)\b/i.exec(t)
        if (m)
            t = t.substring(0, m.index)
        return t.replace(/[\s\-\(\[]+$/, "").trim()
    }

    function _normalizeDeezerName(s) {
        var t = root._stripFeatSuffix(s).toLowerCase()
        if (typeof t.normalize === "function") {
            try { t = t.normalize("NFD") } catch (e) { }
            t = t.replace(/[\u0300-\u036f]/g, "")
        }
        return t.replace(/\s+/g, " ").replace(/^ +| +$/g, "")
    }

    function _scheduleArtistThumbLookup() {
        var raw = (root.artist || "").trim()
        root._thumbReqId++
        var reqId = root._thumbReqId
        if (root._thumbXhr) {
            var prevXhr = root._thumbXhr
            root._thumbXhr = null
            prevXhr.onreadystatechange = null
            prevXhr.onerror = null
            prevXhr.ontimeout = null
            try { prevXhr.abort() } catch (e) { }
        }
        if (!root._artistLogoEnabled || raw === "") {
            root._artistThumbUrl = ""
            root._thumbPrimaryNorm = ""
            return
        }
        var parts = root._splitCollabArtists(raw)
        var primaryName = root._stripFeatSuffix(parts.length > 0 ? parts[0].name : raw)
        var primaryNorm = root._normalizeDeezerName(primaryName)
        if (primaryNorm === "") {
            root._artistThumbUrl = ""
            root._thumbPrimaryNorm = ""
            return
        }
        var cacheChanged = primaryNorm !== root._thumbPrimaryNorm
        root._thumbPrimaryNorm = primaryNorm
        var cacheKey = root._logoNormalizeKey(primaryName) + "|thumb"
        var cached = root._readArtistLogoCache(cacheKey)
        if (cached) {
            var age = Date.now() - cached.fetchedMs
            if (cached.status === "ok" && cached.logoUrl !== "" && age < root._logoHitTtlMs) {
                root._artistThumbUrl = cached.logoUrl
                return
            }
            if (cached.status === "miss" && age < root._logoMissTtlMs) {
                if (cacheChanged)
                    root._artistThumbUrl = ""
                return
            }
        }
        // Same normalized artist: keep the current thumb while Deezer
        // answers (no flicker). Changed artist: clear now — showing the
        // previous artist's photo would be wrong.
        if (cacheChanged)
            root._artistThumbUrl = ""
        var xhr = new XMLHttpRequest()
        root._thumbXhr = xhr
        xhr.timeout = 3500
        var settled = false
        function doneThumb(imgUrl, definitive) {
            if (settled) return
            settled = true
            if (root._thumbXhr === xhr)
                root._thumbXhr = null
            if (reqId !== root._thumbReqId) return
            if (imgUrl !== "") {
                root._writeArtistLogoCache(cacheKey, imgUrl, "deezer", "", "ok", null)
                root._artistThumbUrl = imgUrl
            } else if (definitive) {
                // Definitive empty (404 / 200 without an exact match):
                // negative-cache 7 d, same as logos. _artistThumbUrl is
                // left as-is (kept for same artist, already cleared for
                // a changed one) — never substitute another artist.
                root._writeArtistLogoCache(cacheKey, "", "deezer", "", "miss", null)
            }
            // Inconclusive (timeout/error/non-200/parse failure): no
            // cache write, no thumb change; retried next artist change.
        }
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== 4) return
            if (xhr.status === 200) {
                var imgUrl = ""
                var parseOk = true
                try {
                    var data = JSON.parse(xhr.responseText)
                    var results = (data && Array.isArray(data.data)) ? data.data : []
                    for (var i = 0; i < results.length; i++) {
                        var cand = results[i]
                        if (cand && root._normalizeDeezerName(cand.name || "") === primaryNorm) {
                            var pic = ("" + (cand.picture_big || "")).trim()
                            if (root._validLogoUrl(pic))
                                imgUrl = pic
                            break
                        }
                    }
                } catch (e) { parseOk = false }
                if (imgUrl !== "")
                    doneThumb(imgUrl, true)
                else
                    doneThumb("", parseOk)
            } else if (xhr.status === 404) {
                doneThumb("", true)
            } else {
                doneThumb("", false)
            }
        }
        xhr.onerror = function() { doneThumb("", false) }
        xhr.ontimeout = function() { doneThumb("", false) }
        try {
            xhr.open("GET", "https://api.deezer.com/search/artist?q="
                + encodeURIComponent(primaryName)
                + "&limit=5&strict=on")
            xhr.send()
        } catch (e) {
            doneThumb("", false)
        }
    }

    function _doFetchArtistLogo() {
        if (!root._artistLogoEnabled) return
        if (!Array.isArray(root._logoPendingQueue) || root._logoPendingQueue.length === 0) return

        var now = Date.now()
        if (now < root._logoRateLimitUntilMs) {
            // Keep the queue alive: resume shortly after the 60 s backoff
            // instead of dropping it until the next artist change.
            _logoFetchTimer.interval = Math.max(100, Math.min(60000,
                Math.ceil(root._logoRateLimitUntilMs - now)))
            _logoFetchTimer.restart()
            return
        }
        var reqId = root._logoReqId
        var q = root._logoPendingQueue.slice()
        var nextItem = q.shift()
        root._logoPendingQueue = q

        root._resolveArtistWithFallback(nextItem.slotIdx, nextItem, reqId, function(found) {
            if (reqId !== root._logoReqId) return
            // If full ambiguous string ("Artist A & Artist B") wasn't a single band,
            // fall back cleanly to resolving each collaborator individually!
            if (!found && nextItem.isFullCheck) {
                var parts = root._splitCollabArtists(root.artist)
                if (parts.length >= 2) {
                    var visParts = parts.slice(0, 2)
                    var extParts = parts.slice(2)
                    root._extraArtistCount = extParts.length
                    root._extraArtistNames = extParts.map(function(x) { return x.name }).join(", ")
                    var entries = []
                    var newQueue = []
                    var tNow = Date.now()
                    for (var i = 0; i < visParts.length; i++) {
                        var c = root._readArtistLogoCache(visParts[i].key)
                        var age = c ? (tNow - c.fetchedMs) : 0
                        var ok = c && c.status === "ok" && !!c.logoUrl && age < root._logoHitTtlMs
                        var miss = c && c.status === "miss" && age < root._logoMissTtlMs
                        var wantsFanart = c && root._artistLogoFanartKey !== "" && c.source !== "fanart.tv"
                        entries.push({
                            key: visParts[i].key,
                            name: visParts[i].name,
                            url: ok ? c.logoUrl : "",
                            bbox: ok ? c.bbox : null,
                            source: ok ? c.source : ""
                        })
                        if (!ok && (!miss || wantsFanart))
                            newQueue.push({ slotIdx: i, key: visParts[i].key, name: visParts[i].name, isFullCheck: false })
                        else if (ok && wantsFanart)
                            newQueue.push({ slotIdx: i, key: visParts[i].key, name: visParts[i].name, isFullCheck: false })
                    }
                    root._artistLogos = entries
                    root._artistLogoUrl = entries[0].url
                    root._artistLogoBbox = entries[0].bbox
                    root._artistLogoSource = entries[0].source
                    root._logoPendingQueue = newQueue
                }
            }
            if (Array.isArray(root._logoPendingQueue) && root._logoPendingQueue.length > 0) {
                _logoFetchTimer.interval = 0
                _logoFetchTimer.restart()
            }
        })
    }

    Timer {
        id: _logoFetchTimer
        interval: 220
        repeat: false
        onTriggered: root._doFetchArtistLogo()
    }

    onArtistChanged: {
        _scheduleArtistLogoLookup()
        _scheduleArtistThumbLookup()
        // Some players publish track and artist in separate metadata updates;
        // an early fetch returned on the empty artist and left state 0.
        if (_lyricsWanted && track !== "" && artist !== "" && _lyricsState === 0)
            _lyricsFetchTimer.restart()
    }
    on_ArtistLogoEnabledChanged: {
        _scheduleArtistLogoLookup()
        _scheduleArtistThumbLookup()
    }
    on_ArtistLogoFanartKeyChanged: {
        // Re-evaluate so newly added key can upgrade cached TheAudioDB logos.
        root._lastLogoKey = ""
        _scheduleArtistLogoLookup()
    }
    on_ArtistLogoPriorityChanged: {
        // Re-evaluate the lane entry order for the current artist.
        root._lastLogoKey = ""
        _scheduleArtistLogoLookup()
    }

    // Keep the previous tint visible while the new cover loads/samples;
    // never flash through black or white on track switches.
    function _flushColorSampler() {
        if (root.track === "") {
            albumColorSampler.artUrl = ""
            root._releaseSampledColors()
            return
        }
        if (root.albumArt === root._noAlbumUrl) {
            // Placeholder intermediate: hold the previous tint (no flash).
            albumColorSampler.artUrl = ""
            return
        }
        albumColorSampler.scheduleSample()
    }
    onAlbumArtChanged: {
        if (root.track === "") {
            albumColorSampler.artUrl = ""
            root._releaseSampledColors()
        } else if (root.albumArt === root._noAlbumUrl) {
            // Track switch in flight: keep the held tint until the new
            // cover has sampled (its Behavior then crossfades directly).
            albumColorSampler.artUrl = ""
        } else {
            albumColorSampler.artUrl = root.albumArt
            albumColorSampler.scheduleSample()
        }
    }

    AlbumColorSampler {
        id: albumColorSampler
        artUrl: ""
    }


    // ── UI ─────────────────────────────────────────────────────────────────

    fullRepresentation: Item {
        id: full
        Layout.preferredWidth:  full.width  > 0 ? full.width  : 440
        Layout.preferredHeight: full.height > 0 ? full.height : 220
        Layout.minimumWidth: 80
        Layout.minimumHeight: 60

        readonly property real _ar: full.width / Math.max(1, full.height)
        // Panel → bar (see root._layoutKind): no compact representation
        // here, and wide would overflow the panel.
        readonly property string _layout:
            (Plasmoid.formFactor === PlasmaCore.Types.Horizontal
             || Plasmoid.formFactor === PlasmaCore.Types.Vertical) ? "bar"
          : _ar >= 3.0  ? "bar"
          : _ar >= 1.6  ? "wide"
          : _ar <= 0.85 && full.height >= full.width * 1.55 ? "tallwide"
          :               "square"

        StyleFade { styleColors: colors; duration: plasmoid.configuration.styleFadeMs }

        LiquidGlass {
            id: glass
            visibilitySource: root
            anchors.fill: parent
            radius: plasmoid.configuration.cornerRadius
            roundness: plasmoid.configuration.roundnessX10 / 10
            refractThickness: plasmoid.configuration.refractThickness
            refractIOR: plasmoid.configuration.refractIORx100 / 100
            refractScale: plasmoid.configuration.refractScale
            tint: colors.isGlass && root._hasSampledColor ? root._sampledTint : colors.glassTint
            tintAlpha: root._glassTintAlpha
            chromaStrength: plasmoid.configuration.chromaStrengthPct / 100
            specStrength: plasmoid.configuration.specStrengthPct / 100
            blurRadius: plasmoid.configuration.blurRadiusPx
            blurAlgorithm: plasmoid.configuration.blurAlgorithm
            realtimeRefraction: plasmoid.configuration.realtimeRefraction
            fallbackOpacity: colors.glassFallbackOpacity * root._glassTintFadeK
            solidMode: colors.isSolid
            solidColor: colors.isSolid && root._hasSampledColor ? root._sampledGradientTop : colors.solidBackground
            solidColorBottom: colors.isSolid && root._hasSampledColor ? root._sampledGradientBottom : "transparent"
            overlayDarken: root.lyricsActive && full._layout === "tallwide"
                ? Qt.vector4d(root._sampledGradientBottom.r, root._sampledGradientBottom.g, root._sampledGradientBottom.b, 0.55)
                : Qt.vector4d(0, 0, 0, 0)
        }

        Loader {
            id: activeLayout
            anchors.fill: parent
            sourceComponent: full._layout === "square" ? squareLayoutComponent
                           : full._layout === "tallwide" ? tallWideLayoutComponent
                           : full._layout === "wide" ? wideLayoutComponent
                           : barLayoutComponent
        }

        Component {
            id: squareLayoutComponent
            SquareLayout {
                anchors.fill: parent
                colors: root.colorTokens
                accentColor: root._hasSampledColor ? root._sampledPrimaryColor : root.colorTokens.foreground
                cornerRadius: plasmoid.configuration.cornerRadius
                roundness: plasmoid.configuration.roundnessX10 / 10
                fontFamily: sfRegular.name
                track: root.track
                artist: root.artist
                artistLogoEnabled: root._artistLogoEnabled
                artistLogos: root._artistLogos
                extraArtistCount: root._extraArtistCount
                extraArtistNames: root._extraArtistNames
                onArtistLogoBboxComputed: function(artistKey, url, bbox) { root._persistArtistLogoBbox(artistKey, url, bbox) }
                albumArt: root.albumArt
                flipDirection: root._flipDirection
                isPlaying: root.isPlaying
                canGoPrevious: root.canGoPrevious
                canGoNext: root.canGoNext
                canPlay: root.canPlay
                canPause: root.canPause
                canSeek: root.canSeek
                isLive: root.isLiveStream
                adaptiveMediaArt: plasmoid.configuration.adaptiveMediaArt !== false
                titleAutoShrink: plasmoid.configuration.titleOverflowMode === 1
                titleScrollSpeed: plasmoid.configuration.titleScrollSpeed || 22
                lyricsWordEmphasis: plasmoid.configuration.lyricsWordEmphasis !== false
                lyricsDynamicVoiceAccent: plasmoid.configuration.lyricsDynamicVoiceAccent !== false
                lyricsSectionCue: plasmoid.configuration.lyricsSectionCue !== false
                voiceBarsEnabled: plasmoid.configuration.lyricsVoiceBars !== false
                voiceBarsSolo: plasmoid.configuration.lyricsVoiceBarsSolo === true
                voiceDrawOn: plasmoid.configuration.lyricsVoiceDrawOn === true
                voiceBridgeMs: plasmoid.configuration.lyricsVoiceBridgeMs !== undefined ? plasmoid.configuration.lyricsVoiceBridgeMs : 1200
                voiceBridgeLastMs: plasmoid.configuration.lyricsVoiceBridgeLastMs !== undefined ? plasmoid.configuration.lyricsVoiceBridgeLastMs : 1300
                voiceBarWidth: plasmoid.configuration.lyricsVoiceBarWidth10 !== undefined ? plasmoid.configuration.lyricsVoiceBarWidth10 / 10 : 3.0
                artistThumbUrl: root._artistThumbUrl
                position: root.position
                length: root.length
                lyricsAccentColor: root._hasSampledColor ? root._sampledTint : root.colorTokens.accent
                lyricsActive: root.lyricsActive
                onToggleLyrics: root.lyricsActive = !root.lyricsActive
                syncedLyrics: root._syncedLyrics
                plainLyrics: root._plainLyrics
                lyricsState: root._lyricsState
                writers: root._lyricsWriters
                lyricsSource: root._lyricsSource
                lyricsYear: root._lyricsYear
                lyricsFeatured: root._lyricsFeatured
                lyricsReleased: root._lyricsReleased
                lyricsExplicit: root._lyricsExplicit
                lyricsGenres: root._lyricsGenres
                lyricsColor: root._lyricsColor
                lyricsInterludeDots: plasmoid.configuration.lyricsInterludeDots
                lyricsEndCard: plasmoid.configuration.lyricsEndCard
                lyricsEndCardAlways: plasmoid.configuration.lyricsEndCardAlways === true
                lyricsEndCardDetails: plasmoid.configuration.lyricsEndCardDetails !== undefined
                    ? plasmoid.configuration.lyricsEndCardDetails : 1
                lyricsScrub: plasmoid.configuration.lyricsScrub
                lyricsProgressBar: plasmoid.configuration.lyricsProgressBar !== false
                lyricsSectionTicks: plasmoid.configuration.lyricsSectionTicks
                lyricsTrackFade: plasmoid.configuration.lyricsTrackFade
                album: root.album
                lyricsPositionMs: root.position / 1000 - root._effectiveOffsetMs
                lyricsBlur: plasmoid.configuration.lyricsBlur
                covered: root._covered
                lyricsBlurPast: plasmoid.configuration.lyricsBlurPast
                lyricsScrollMs: plasmoid.configuration.lyricsScrollMs
                lyricsBlurStrength: plasmoid.configuration.lyricsBlurStrength / 100
                lyricsKaraoke: plasmoid.configuration.lyricsKaraoke
                lyricsSoftEdge: plasmoid.configuration.lyricsSoftEdge !== false
                lyricsInterludeSecs: plasmoid.configuration.lyricsInterludeSecs || 7
                lyricsLineAdvanceMs: plasmoid.configuration.lyricsLineAdvanceMs !== undefined ? plasmoid.configuration.lyricsLineAdvanceMs : 200
                lyricsAlignPct: plasmoid.configuration.lyricsAlignPct || 0
                showTrackTitleInLyrics: plasmoid.configuration.showTrackTitleInLyrics
                lyricsButtonShowLabel: plasmoid.configuration.lyricsButtonShowLabel !== false
                lyricsButtonRing: plasmoid.configuration.lyricsButtonRing !== false
                lyricsHasSampledColor: root._hasSampledColor
                lyricsActiveOpacity: plasmoid.configuration.lyricsActiveOpacity / 100
                lyricsInactiveOpacity: plasmoid.configuration.lyricsInactiveOpacity / 100
                lyricsFontSizeFactor: plasmoid.configuration.lyricsFontSizeTall / 1000
                onTogglePlaying: root.togglePlaying()
                onNextTrack: root.next()
                onPreviousTrack: root.previous()
                onSeek: function(pos) { root.seek(pos) }
                onSeekLyric: function(pos) { root.seekLyric(pos) }
                onRetryLyrics: root._fetchLyrics()
                formatTime: root.formatTime
            }
        }

        Component {
            id: tallWideLayoutComponent
            TallWideLayout {
                anchors.fill: parent
                colors: root.colorTokens
                accentColor: root._hasSampledColor ? root._sampledPrimaryColor : root.colorTokens.foreground
                cornerRadius: plasmoid.configuration.cornerRadius
                lyricsAccentColor: root._hasSampledColor ? root._sampledTint : root.colorTokens.accent
                flipDirection: root._flipDirection
                lyricsActive: root.lyricsActive
                onToggleLyrics: root.lyricsActive = !root.lyricsActive
                syncedLyrics: root._syncedLyrics
                plainLyrics: root._plainLyrics
                lyricsState: root._lyricsState
                writers: root._lyricsWriters
                lyricsSource: root._lyricsSource
                lyricsYear: root._lyricsYear
                lyricsFeatured: root._lyricsFeatured
                lyricsReleased: root._lyricsReleased
                lyricsExplicit: root._lyricsExplicit
                lyricsGenres: root._lyricsGenres
                lyricsColor: root._lyricsColor
                lyricsInterludeDots: plasmoid.configuration.lyricsInterludeDots
                lyricsEndCard: plasmoid.configuration.lyricsEndCard
                lyricsEndCardAlways: plasmoid.configuration.lyricsEndCardAlways === true
                lyricsEndCardDetails: plasmoid.configuration.lyricsEndCardDetails !== undefined
                    ? plasmoid.configuration.lyricsEndCardDetails : 1
                lyricsScrub: plasmoid.configuration.lyricsScrub
                lyricsProgressBar: plasmoid.configuration.lyricsProgressBar !== false
                lyricsSectionTicks: plasmoid.configuration.lyricsSectionTicks
                lyricsTrackFade: plasmoid.configuration.lyricsTrackFade
                album: root.album
                lyricsPositionMs: root.position / 1000 - root._effectiveOffsetMs
                lyricsBlur: plasmoid.configuration.lyricsBlur
                covered: root._covered
                lyricsBlurPast: plasmoid.configuration.lyricsBlurPast
                lyricsScrollMs: plasmoid.configuration.lyricsScrollMs
                lyricsBlurStrength: plasmoid.configuration.lyricsBlurStrength / 100
                lyricsKaraoke: plasmoid.configuration.lyricsKaraoke
                lyricsSoftEdge: plasmoid.configuration.lyricsSoftEdge !== false
                lyricsInterludeSecs: plasmoid.configuration.lyricsInterludeSecs || 7
                lyricsLineAdvanceMs: plasmoid.configuration.lyricsLineAdvanceMs !== undefined ? plasmoid.configuration.lyricsLineAdvanceMs : 200
                lyricsAlignPct: plasmoid.configuration.lyricsAlignPct || 0
                showTrackTitleInLyrics: plasmoid.configuration.showTrackTitleInLyrics
                lyricsButtonShowLabel: plasmoid.configuration.lyricsButtonShowLabel !== false
                lyricsButtonRing: plasmoid.configuration.lyricsButtonRing !== false
                lyricsHasSampledColor: root._hasSampledColor
                lyricsActiveOpacity: plasmoid.configuration.lyricsActiveOpacity / 100
                lyricsInactiveOpacity: plasmoid.configuration.lyricsInactiveOpacity / 100
                lyricsFontSizeFactor: plasmoid.configuration.lyricsFontSizeTall / 1000
                fontFamily: sfRegular.name
                track: root.track
                artist: root.artist
                artistLogoEnabled: root._artistLogoEnabled
                artistLogos: root._artistLogos
                extraArtistCount: root._extraArtistCount
                extraArtistNames: root._extraArtistNames
                onArtistLogoBboxComputed: function(artistKey, url, bbox) { root._persistArtistLogoBbox(artistKey, url, bbox) }
                albumArt: root.albumArt
                isPlaying: root.isPlaying
                canGoPrevious: root.canGoPrevious
                canGoNext: root.canGoNext
                canPlay: root.canPlay
                canPause: root.canPause
                canSeek: root.canSeek
                isLive: root.isLiveStream
                adaptiveMediaArt: plasmoid.configuration.adaptiveMediaArt !== false
                titleAutoShrink: plasmoid.configuration.titleOverflowMode === 1
                titleScrollSpeed: plasmoid.configuration.titleScrollSpeed || 22
                lyricsWordEmphasis: plasmoid.configuration.lyricsWordEmphasis !== false
                lyricsDynamicVoiceAccent: plasmoid.configuration.lyricsDynamicVoiceAccent !== false
                lyricsSectionCue: plasmoid.configuration.lyricsSectionCue !== false
                voiceBarsEnabled: plasmoid.configuration.lyricsVoiceBars !== false
                voiceBarsSolo: plasmoid.configuration.lyricsVoiceBarsSolo === true
                voiceDrawOn: plasmoid.configuration.lyricsVoiceDrawOn === true
                voiceBridgeMs: plasmoid.configuration.lyricsVoiceBridgeMs !== undefined ? plasmoid.configuration.lyricsVoiceBridgeMs : 1200
                voiceBridgeLastMs: plasmoid.configuration.lyricsVoiceBridgeLastMs !== undefined ? plasmoid.configuration.lyricsVoiceBridgeLastMs : 1300
                voiceBarWidth: plasmoid.configuration.lyricsVoiceBarWidth10 !== undefined ? plasmoid.configuration.lyricsVoiceBarWidth10 / 10 : 3.0
                artistThumbUrl: root._artistThumbUrl
                position: root.position
                length: root.length
                onTogglePlaying: root.togglePlaying()
                onNextTrack: root.next()
                onPreviousTrack: root.previous()
                onSeek: function(pos) { root.seek(pos) }
                onSeekLyric: function(pos) { root.seekLyric(pos) }
                onRetryLyrics: root._fetchLyrics()
                formatTime: root.formatTime
            }
        }

        Component {
            id: wideLayoutComponent
            WideLayout {
                anchors.fill: parent
                colors: root.colorTokens
                accentColor: root._hasSampledColor ? root._sampledPrimaryColor : root.colorTokens.foreground
                cornerRadius: plasmoid.configuration.cornerRadius
                lyricsAccentColor: root._hasSampledColor ? root._sampledTint : root.colorTokens.accent
                flipDirection: root._flipDirection
                lyricsActive: root.lyricsActive
                onToggleLyrics: root.lyricsActive = !root.lyricsActive
                syncedLyrics: root._syncedLyrics
                plainLyrics: root._plainLyrics
                lyricsState: root._lyricsState
                writers: root._lyricsWriters
                lyricsSource: root._lyricsSource
                lyricsYear: root._lyricsYear
                lyricsFeatured: root._lyricsFeatured
                lyricsReleased: root._lyricsReleased
                lyricsExplicit: root._lyricsExplicit
                lyricsGenres: root._lyricsGenres
                lyricsColor: root._lyricsColor
                lyricsInterludeDots: plasmoid.configuration.lyricsInterludeDots
                lyricsEndCard: plasmoid.configuration.lyricsEndCard
                lyricsEndCardAlways: plasmoid.configuration.lyricsEndCardAlways === true
                lyricsEndCardDetails: plasmoid.configuration.lyricsEndCardDetails !== undefined
                    ? plasmoid.configuration.lyricsEndCardDetails : 1
                lyricsScrub: plasmoid.configuration.lyricsScrub
                lyricsProgressBar: plasmoid.configuration.lyricsProgressBar !== false
                lyricsSectionTicks: plasmoid.configuration.lyricsSectionTicks
                lyricsTrackFade: plasmoid.configuration.lyricsTrackFade
                album: root.album
                lyricsPositionMs: root.position / 1000 - root._effectiveOffsetMs
                lyricsBlur: plasmoid.configuration.lyricsBlur
                covered: root._covered
                lyricsBlurPast: plasmoid.configuration.lyricsBlurPast
                lyricsScrollMs: plasmoid.configuration.lyricsScrollMs
                lyricsBlurStrength: plasmoid.configuration.lyricsBlurStrength / 100
                lyricsKaraoke: plasmoid.configuration.lyricsKaraoke
                lyricsSoftEdge: plasmoid.configuration.lyricsSoftEdge !== false
                lyricsInterludeSecs: plasmoid.configuration.lyricsInterludeSecs || 7
                lyricsLineAdvanceMs: plasmoid.configuration.lyricsLineAdvanceMs !== undefined ? plasmoid.configuration.lyricsLineAdvanceMs : 200
                lyricsAlignPct: plasmoid.configuration.lyricsAlignPct || 0
                showTrackTitleInLyrics: plasmoid.configuration.showTrackTitleInLyrics
                lyricsButtonShowLabel: plasmoid.configuration.lyricsButtonShowLabel !== false
                lyricsButtonRing: plasmoid.configuration.lyricsButtonRing !== false
                lyricsHasSampledColor: root._hasSampledColor
                lyricsActiveOpacity: plasmoid.configuration.lyricsActiveOpacity / 100
                lyricsInactiveOpacity: plasmoid.configuration.lyricsInactiveOpacity / 100
                lyricsFontSizeFactor: plasmoid.configuration.lyricsFontSizeWide / 1000
                fontFamily: sfRegular.name
                track: root.track
                artist: root.artist
                artistLogoEnabled: root._artistLogoEnabled
                artistLogos: root._artistLogos
                extraArtistCount: root._extraArtistCount
                extraArtistNames: root._extraArtistNames
                onArtistLogoBboxComputed: function(artistKey, url, bbox) { root._persistArtistLogoBbox(artistKey, url, bbox) }
                albumArt: root.albumArt
                isPlaying: root.isPlaying
                canGoPrevious: root.canGoPrevious
                canGoNext: root.canGoNext
                canPlay: root.canPlay
                canPause: root.canPause
                canSeek: root.canSeek
                isLive: root.isLiveStream
                adaptiveMediaArt: plasmoid.configuration.adaptiveMediaArt !== false
                titleAutoShrink: plasmoid.configuration.titleOverflowMode === 1
                titleScrollSpeed: plasmoid.configuration.titleScrollSpeed || 22
                lyricsWordEmphasis: plasmoid.configuration.lyricsWordEmphasis !== false
                lyricsDynamicVoiceAccent: plasmoid.configuration.lyricsDynamicVoiceAccent !== false
                lyricsSectionCue: plasmoid.configuration.lyricsSectionCue !== false
                voiceBarsEnabled: plasmoid.configuration.lyricsVoiceBars !== false
                voiceBarsSolo: plasmoid.configuration.lyricsVoiceBarsSolo === true
                voiceDrawOn: plasmoid.configuration.lyricsVoiceDrawOn === true
                voiceBridgeMs: plasmoid.configuration.lyricsVoiceBridgeMs !== undefined ? plasmoid.configuration.lyricsVoiceBridgeMs : 1200
                voiceBridgeLastMs: plasmoid.configuration.lyricsVoiceBridgeLastMs !== undefined ? plasmoid.configuration.lyricsVoiceBridgeLastMs : 1300
                voiceBarWidth: plasmoid.configuration.lyricsVoiceBarWidth10 !== undefined ? plasmoid.configuration.lyricsVoiceBarWidth10 / 10 : 3.0
                artistThumbUrl: root._artistThumbUrl
                position: root.position
                length: root.length
                onTogglePlaying: root.togglePlaying()
                onNextTrack: root.next()
                onPreviousTrack: root.previous()
                onSeek: function(pos) { root.seek(pos) }
                onSeekLyric: function(pos) { root.seekLyric(pos) }
                onRetryLyrics: root._fetchLyrics()
                formatTime: root.formatTime
            }
        }

        Component {
            id: barLayoutComponent
            BarLayout {
                anchors.fill: parent
                colors: root.colorTokens
                accentColor: root._hasSampledColor ? root._sampledPrimaryColor : root.colorTokens.foreground
                cornerRadius: plasmoid.configuration.cornerRadius
                flipDirection: root._flipDirection
                fontFamily: sfRegular.name
                track: root.track
                artist: root.artist
                albumArt: root.albumArt
                isPlaying: root.isPlaying
                canGoPrevious: root.canGoPrevious
                canGoNext: root.canGoNext
                canPlay: root.canPlay
                canPause: root.canPause
                canSeek: root.canSeek
                isLive: root.isLiveStream
                adaptiveMediaArt: plasmoid.configuration.adaptiveMediaArt !== false
                titleAutoShrink: plasmoid.configuration.titleOverflowMode === 1
                titleScrollSpeed: plasmoid.configuration.titleScrollSpeed || 22
                position: root.position
                length: root.length
                onTogglePlaying: root.togglePlaying()
                onNextTrack: root.next()
                onPreviousTrack: root.previous()
                onSeek: function(pos) { root.seek(pos) }
                formatTime: root.formatTime
            }
        }
    }
}
