import QtQuick
import QtQuick.Effects
import QtQuick.Window
import "../components"

Item {
    id: lv

    clip: true
    required property QtObject colors
    property var syncedLyrics: []
    property string plainLyrics: ""
    property int lyricsState: 0
    property real currentPositionMs: 0
    property string fontFamily: ""
    property real baseFontSize: 20
    property bool blurEnabled: true
    // Occlusion gate from the host (a window covers the widget):
    // pauses the karaoke frame clock only. Resync on uncover needs no
    // logic here — onCurrentPositionMsChanged re-anchors with a
    // max(0,…) elapsed guard, so the clock resumes at the true spot.
    property bool covered: false
    // Blur past lines too (above the active one); off = pasts never blur.
    property bool blurPastEnabled: false
    // Scroll duration between lines in ms (user-editable, default 260).
    property int scrollDurationMs: 260
    // Blur intensity multiplier (0..1.5, host passes config % / 100).
    property real blurStrength: 1.0
    property bool karaokeEnabled: true
    property bool playing: false
    property bool softEdge: true
    property int interludeSecs: 7
    property int lineAdvanceMs: 200
    // 0..50: % of the view height where the active line rests. 0 = legacy
    // behaviour (active line pinned at the top).
    property int alignPct: 0
    property bool lyricsShown: true
    property real progress01: 0
    property real songDurationMs: 0
    property real activeOpacity: 1.0
    property real inactiveOpacity: 0.40
    // Song metadata for the end card + source credit (defaults empty so
    // BarLayout and other hosts keep working unchanged).
    property var metaWriters: []
    property string metaSource: ""
    property string metaTrack: ""
    property string metaArtist: ""
    property string metaAlbum: ""
    property int metaYear: 0
    property var metaFeatured: []
    property string metaReleased: ""
    property var metaExplicit: null
    property var metaGenres: []
    property string metaColor: ""
    // Config gates (Grupo 2, defaults = previous always-on behavior).
    property bool interludeDotsEnabled: true
    property bool endCardEnabled: true
    property bool scrubEnabled: true
    property bool showProgressBar: true
    property bool sectionTicksEnabled: true
    property bool wordEmphasisEnabled: true
    property bool dynamicVoiceAccentEnabled: true
    property bool sectionCueEnabled: true
    property bool voiceBarsEnabled: true
    property bool voiceBarsSolo: false
    // false = left bar always draws top-down, right bar grows center-out;
    // true = both bars draw top-down (the "alternative animation").
    property bool voiceDrawOn: false
    // Short same-voice breath bridge in ms (see _voiceBridgeSide).
    property int voiceBridgeMs: 1200
    // Last-verse bridge in ms: how long the bar stays up on the final
    // line after it ends (there is no next line to bridge toward).
    property int voiceBridgeLastMs: 1300
    // Voice bar thickness in px (host passes config /10; 3.0 = legacy).
    property real voiceBarWidth: 3.0
    // Cover ring (sampled-accent pale tint + sheen) on the scrub bubble
    // and the follow button; the host passes the lyricsButtonRing toggle.
    property bool ringEnabled: true
    // Dark-clamped sampled accent (same source as the lyrics button's
    // active fill) + validity flag, for the follow button's active look.
    property color ringAccentColor: Qt.rgba(0, 0, 0, 0)
    property bool hasSampledAccent: false
    // Voice-bar motion harmony with the line scroll (scrollDurationMs):
    // open = scrollMs+280, close = scrollMs+180, far-reanchor out =
    // scrollMs, far-reanchor in = scrollMs+220.
    readonly property int _voiceOpenDur: scrollDurationMs + 280 // = scrollMs+280; 540 ms con el scroll de 260
    readonly property int _voiceCloseDur: scrollDurationMs + 180 // = scrollMs+180; 440 ms con el scroll de 260
    readonly property int _voiceReanchorOutDur: scrollDurationMs // = scrollMs; 260 ms con el scroll de 260
    readonly property int _voiceReanchorInDur: scrollDurationMs + 220 // = scrollMs+220; 480 ms con el scroll de 260
    property bool endCardAlways: false
    property int endCardDetails: 1
    // Hairline accent chain head: layout.accentColor — the SAME
    // bright sampled accent that feeds the MusicSlider fill (not the
    // pill's dark-clamped tint, which read near-black here);
    // transparent = not provided by the host.
    property color accentColor: Qt.rgba(0, 0, 0, 0)
    // Time formatter for the scrub bubble (host's formatTime, µs→m:ss).
    property var formatTime: function(us) { return "" }

    signal seekTo(real positionUs)
    // Lyric-timeline seeks (word/line/dot clicks): the host compensates
    // +effectiveOffsetMs before seeking (see root.seekLyric).
    signal seekLyricTo(real positionUs)
    signal retryLyrics()

    // AMLL-style hover: while the pointer is over the view, the delegate
    // blur is cancelled so upcoming lines stay readable. Idle when not
    // hovered (no cost beyond this handler).
    HoverHandler {
        id: _viewHover
    }

    readonly property bool _hovered: _viewHover.hovered

    // ── Continuous playback clock (AMLL CalcMaskAnimator style) ───────────
    // Everything karaoke (word sweep, interlude dots) is a pure
    // function of _wordPosMs: no NumberAnimation is launched on word onsets.
    // FrameAnimation interpolates between the caller's coarse position ticks:
    // each tick re-anchors (_anchorMs/_anchorElapsed/_displayMs) and between
    // ticks onTriggered advances _displayMs from anchor + elapsed delta.
    // When FrameAnimation is not running (paused or occluded) the
    // clock does not advance on its own and _wordPosMs falls back to
    // currentPositionMs.
    readonly property bool _anyWordSync: {
        for (var i = 0; i < syncedLyrics.length; i++) {
            if (syncedLyrics[i].words && syncedLyrics[i].words.length > 1)
                return true
        }
        return false
    }

    property real _displayMs: 0
    property real _anchorMs: 0
    property real _anchorElapsed: 0
    property real _lastTickPosMs: -1
    property real _seekHoldUntilMs: 0
    property real _lastSeekWallMs: 0

    FrameAnimation {
        id: frameAnim
        running: lv.playing && lv.karaokeEnabled && !lv.covered
            && lv._anyWordSync && lv.lyricsState === 2 && lv.visible && lv.lyricsShown
        // NOTE: FrameAnimation.elapsedTime is a double in SECONDS; scale ×1000
        // to ms. max(0, …) guards pause/resume restarts where elapsedTime
        // resets toward 0 before the next anchor. Strictly monotonic during
        // continuous playback so words/scroll/voice bar NEVER step backwards.
        onRunningChanged: {
            if (running) {
                lv._anchorMs = lv.currentPositionMs
                lv._anchorElapsed = elapsedTime
                lv._displayMs = lv.currentPositionMs
                lv._lastTickPosMs = lv.currentPositionMs
            }
        }
        onTriggered: {
            var rawMs = lv._anchorMs
                + Math.max(0, frameAnim.elapsedTime - lv._anchorElapsed) * 1000
            if (rawMs > lv._displayMs || (Date.now() - lv._lastSeekWallMs) < 120)
                lv._displayMs = rawMs
        }
    }

    onPlayingChanged: {
        _anchorMs = currentPositionMs
        _anchorElapsed = frameAnim.elapsedTime
        _displayMs = currentPositionMs
        _lastTickPosMs = currentPositionMs
    }

    onCurrentPositionMsChanged: {
        var hadTick = _lastTickPosMs >= 0
        var isBackwardSeek = hadTick && currentPositionMs < _lastTickPosMs - 500
        var isForwardSeek = hadTick && (currentPositionMs - _lastTickPosMs) > 1500
        var isRealSeek = isBackwardSeek || isForwardSeek
        _lastTickPosMs = currentPositionMs

        if (isRealSeek) {
            _seekHoldUntilMs = currentPositionMs + 350
            _lastSeekWallMs = Date.now()
        }

        if (!hadTick || !playing || !frameAnim.running || isRealSeek) {
            _anchorMs = currentPositionMs
            _anchorElapsed = frameAnim.elapsedTime
            _displayMs = currentPositionMs
            return
        }

        var diff = currentPositionMs - _displayMs
        if (diff > -500 && diff < 1500) {
            // Slew the anchor toward the reported position (35% per tick)
            // in BOTH directions; never jump _displayMs on a tick. The
            // monotonic guard in onTriggered freezes briefly instead of
            // stepping when the anchor sits behind _displayMs. A forward
            // snap here translated directly into a visible sweep jerk.
            _anchorMs = _displayMs + diff * 0.35
            _anchorElapsed = frameAnim.elapsedTime
        } else {
            _anchorMs = currentPositionMs
            _anchorElapsed = frameAnim.elapsedTime
            _displayMs = currentPositionMs
        }
    }

    // Unified single playback clock (no anticipatory offset for words).
    // Only uses _displayMs while FrameAnimation is actively interpolating.
    readonly property real _wordPosMs: (lyricsShown && playing && karaokeEnabled
            && _anyWordSync && lyricsState === 2 && visible && !covered)
        ? _displayMs : currentPositionMs

    readonly property bool _seekHoldActive: _wordPosMs < _seekHoldUntilMs

    // Anti-seek guard for category transitions (P8/B5): set on the
    // tick where _wordPosMs jumped >2000 ms (a seek, not playback);
    // cleared by a one-shot 60 ms Timer (real clock, so it also
    // clears while paused, where no position ticks arrive) or by the
    // next non-jumping tick. Delegate opacity/scale Behaviors
    // disable while it is set, so a seek snaps categories.
    property bool _seekSnap: false
    property real _lastWordPosForSnap: -1
    Timer {
        id: _seekSnapTimer
        interval: 60
        repeat: false
        onTriggered: lv._seekSnap = false
    }
    on_WordPosMsChanged: {
        var jumped = _lastWordPosForSnap >= 0
            && Math.abs(_wordPosMs - _lastWordPosForSnap) > 2000
        if (_seekSnap !== jumped)
            _seekSnap = jumped
        if (jumped)
            _seekSnapTimer.restart()
        _lastWordPosForSnap = _wordPosMs
    }

    // Position used for line lookup/scroll: unified monotonic clock plus
    // the lineAdvanceMs lookahead so line changes, scroll, voice bar and
    // word sweeps can NEVER drift out of sync or bounce backward.
    readonly property real _adjPositionMs: _wordPosMs + lineAdvanceMs

    readonly property int _currentIndex: {
        var lo = 0
        var hi = syncedLyrics.length - 1
        var idx = -1
        while (lo <= hi) {
            var mid = Math.floor((lo + hi) / 2)
            if (syncedLyrics[mid].timestamp <= _adjPositionMs) {
                idx = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return idx
    }

    // First non-empty solo agent in the model (the duet's primary voice).
    // Prefers non-chorus agents (v1, v2, ...) so a track that opens with a
    // joint chorus (v1000/v2000) still assigns the lead vocalist correctly.
    readonly property string _primaryAgent: {
        var i, ag, fallback = ""
        for (i = 0; i < syncedLyrics.length; i++) {
            ag = syncedLyrics[i].agent ? syncedLyrics[i].agent : ""
            if (ag === "") continue
            if (ag !== "v1000" && ag !== "v2000") return ag
            if (fallback === "") fallback = ag
        }
        return fallback
    }

    // End of the last sung moment: maximum explicit line end in the model,
    // falling back to the song duration when no line carries one.
    readonly property real _songEndMs: {
        var m = 0, i, e
        for (i = 0; i < syncedLyrics.length; i++) {
            e = syncedLyrics[i].endTimestamp || 0
            if (e > m) m = e
        }
        return m > 0 ? m : songDurationMs
    }

    // Anticipated credits (W2): 0 before the penultimate line, grows
    // with easeOutCubic over the penultimate line's own progress, and
    // full through the last line and the outro. Pure function of the
    // word clock + line indexes/times, so seeking is exact: behind
    // the penultimate = 0, in the last line = 1. N==1 uses the second
    // half of the only line; N==0 never shows.
    readonly property real _creditsProgress: {
        var n = syncedLyrics.length
        if (n === 0) return 0
        var raw = 0
        if (n === 1) {
            var only = syncedLyrics[0]
            var oStart = only.timestamp || 0
            var oEnd = only.endTimestamp > oStart ? only.endTimestamp
                : (songDurationMs > oStart ? songDurationMs : oStart)
            if (oEnd <= oStart)
                return _wordPosMs >= oStart ? 1 : 0
            var half = oStart + (oEnd - oStart) / 2
            raw = (_wordPosMs - half) / Math.max(1, (oEnd - oStart) / 2)
        } else {
            // Before the penultimate line the progress is necessarily 0:
            // return without reading the word clock (index is a step
            // function, so this binding stays inert per frame).
            if (lv._currentIndex < n - 2)
                return 0
            var pen = syncedLyrics[n - 2]
            var last = syncedLyrics[n - 1]
            var pStart = pen.timestamp || 0
            var pEnd = pen.endTimestamp > pStart ? pen.endTimestamp : last.timestamp
            if (pEnd > last.timestamp) pEnd = last.timestamp
            if (pEnd <= pStart)
                return _wordPosMs >= pStart ? 1 : 0
            raw = (_wordPosMs - pStart) / (pEnd - pStart)
        }
        var p = Math.max(0, Math.min(1, (raw - 0.12) / 0.88))
        return p * p * (3 - 2 * p)
    }

    // With >=2 lines the anticipated progress governs alone (no
    // _songEndMs requirement); a single line keeps the song-end gate.
    // endCardAlways pins the credits visible for the whole lyrics view.
    readonly property bool _showEndCard: lyricsState === 2 && (endCardAlways
        ? (syncedLyrics.length > 0 || plainLyrics !== "")
        : (syncedLyrics.length > 0
            && (_songEndMs > 0 || syncedLyrics.length >= 2) && _creditsProgress > 0))

    // Featured names not already present (case-insensitive substring)
    // in the artist string: MPRIS artists often carry "feat. …"
    // themselves, and the card must not say it twice.
    readonly property var _endCardFeaturedNames: {
        var out = []
        var artistLower = metaArtist ? metaArtist.toLowerCase() : ""
        if (metaFeatured) {
            for (var i = 0; i < metaFeatured.length; i++) {
                var nm = metaFeatured[i] ? ("" + metaFeatured[i]).trim() : ""
                if (nm !== "" && artistLower.indexOf(nm.toLowerCase()) < 0)
                    out.push(nm)
            }
        }
        return out
    }

    readonly property string _endCardTitleText: {
        var t = metaTrack ? metaTrack.trim() : ""
        var a = metaArtist ? metaArtist.trim() : ""
        var base = (t !== "" && a !== "") ? t + " — " + a : (t !== "" ? t : a)
        if (base !== "" && _endCardFeaturedNames.length > 0)
            return base + " " + i18n("feat. %1", _endCardFeaturedNames.join(", "))
        return base
    }

    // Album line with the release date appended ("The Blueprint 3 ·
    // 8 Sep 2009"); the full ISO date is formatted locale-aware when
    // valid (built from components so no UTC day-shift), falling back
    // to the plain year. With no album, date/year gets its own line.
    readonly property string _endCardAlbumText: {
        var alb = metaAlbum ? metaAlbum.trim() : ""
        var when = ""
        if (metaReleased && /^\d{4}-\d{2}-\d{2}/.test(metaReleased)) {
            var parts = metaReleased.substring(0, 10).split("-")
            var d = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1,
                parseInt(parts[2], 10))
            if (!isNaN(d.getTime()))
                when = Qt.formatDate(d, "d MMM yyyy")
        }
        if (when === "" && metaYear > 0) when = "" + metaYear
        if (alb !== "" && when !== "")
            return i18n("%1 · %2", alb, when)
        if (alb !== "") return alb
        return when
    }

    readonly property string _endCardWritersText:
        (metaWriters && metaWriters.length > 0)
        ? i18n("Written by: %1", metaWriters.join(", ")) : ""

    // ── Interlude gaps (pure function of time, no animations) ─────────────
    // Precomputed from syncedLyrics: every gap of at least interludeSecs
    // between the running maximum line end and the next line start. The
    // intro gap starts at 0 with anchor -1; later gaps anchor on the line
    // index after which they open. _activeInterlude is whichever gap
    // currently contains _wordPosMs.
    readonly property var _gaps: {
        var result = []
        if (syncedLyrics.length === 0) return result
        var threshold = interludeSecs * 1000
        var firstStart = syncedLyrics[0].timestamp ? syncedLyrics[0].timestamp : 0
        if (firstStart >= threshold)
            result.push({ start: 0, end: firstStart, anchor: -1 })
        var maxEnd = 0
        for (var i = 0; i < syncedLyrics.length; i++) {
            var line = syncedLyrics[i]
            var effEnd = line.endTimestamp
            if (!effEnd || effEnd <= line.timestamp)
                effEnd = i + 1 < syncedLyrics.length ? syncedLyrics[i + 1].timestamp : line.timestamp
            if (effEnd > maxEnd) maxEnd = effEnd
            if (i + 1 < syncedLyrics.length) {
                var nextStart = syncedLyrics[i + 1].timestamp
                if (nextStart - maxEnd >= threshold)
                    result.push({ start: maxEnd, end: nextStart, anchor: i })
            }
        }
        return result
    }

    readonly property var _activeInterlude: {
        for (var i = 0; i < _gaps.length; i++) {
            var g = _gaps[i]
            if (_wordPosMs >= g.start && _wordPosMs < g.end) return g
        }
        return null
    }

    readonly property bool _inInterlude: _activeInterlude !== null

    // ── Interlude dots: shared pure helpers (overlay + empty delegate) ───
    // Single settled diameter for every dot (replaces the two duplicated
    // max(5, base*0.32) computations). Centre-to-centre pitch is 2× the
    // unsettled diameter (measured on the reference examples: pitch 35px
    // for 17–18px dots); the Row spacing derives from it directly.
    readonly property real _dotDiam: Math.max(13, Math.min(22, Math.round(baseFontSize * 0.9)))
    readonly property real _dotSpacing: Math.round(_dotDiam * 2.0)
    // Per-dot glow halo: each dot carries its own halo Item behind
    // the sharp core (same layer/MultiEffect pattern as the word
    // glow, blurMax 48). The blur value goes through MultiEffect's
    // lod curve, lod = 1.2*sqrt(blur*blurMax/64) - 0.2, so
    // blur 0.065 -> lod = 1.2*sqrt(0.065*48/64) - 0.2 ~= 0.07, an
    // effective halo radius of ~3 px (reference: sung core 23-24 px,
    // with-glow bbox 29-31 px, i.e. ~3 px per side; at our ~20 px
    // dots that is the ~2-3 px halo). Never feed a linear blur here:
    // 0.14 on this curve would be a huge halo. (A single blurred
    // layer over the whole Row made the dots themselves foggy — the
    // core must stay unlayered and sharp, hence per-dot halos.)
    readonly property real _dotGlowBlur: 0.065

    // Measured key tables (constants: shared, never reallocated per call).
    readonly property var _dotBumpXs: [0, 0.10, 0.20, 0.35, 0.45, 0.55, 0.65, 0.78, 0.90, 1]
    // Bump keys in diameters (see _dotBumpY): rescaled so the peak is
    // -0.78×diameter = -0.39×pitch at the measured 2.0× pitch (the
    // reference climbs 13–15px on a 35px pitch). Shape unchanged.
    readonly property var _dotBumpYs: [0, -0.23, -0.41, -0.64, -0.74, -0.78, -0.74, -0.56, -0.26, 0.05]
    readonly property var _dotScaleXs: [0, 0.15, 0.26, 0.38, 0.50, 0.55, 0.68, 0.85, 1]
    readonly property var _dotScaleYs: [0.70, 0.80, 0.87, 0.95, 1.00, 1.03, 1.06, 1.01, 1.00]
    readonly property var _dotAlphaXs: [0, 0.15, 0.26, 0.38, 0.50, 0.55, 1]
    readonly property var _dotAlphaYs: [0.33, 0.57, 0.74, 0.89, 0.97, 1.00, 1.00]
    readonly property var _dotSquashXs: [0, 0.10, 0.35, 0.55, 0.93, 1]
    readonly property var _dotSquashXVals: [1.07, 1.07, 0.94, 1.00, 1.04, 1.00]
    readonly property var _dotSquashYVals: [0.93, 0.93, 1.06, 1.00, 0.96, 1.00]

    // Cosine interpolation between measured keys: each segment eases
    // with (1−cos(π·t))/2, so joins at the keys are smooth (zero slope)
    // instead of the previous linear kinks.
    function _dotCosK(s, xs, ys) {
        let x = Math.max(0, Math.min(1, s))
        if (x <= xs[0]) return ys[0]
        for (let i = 1; i < xs.length; i++) {
            if (x <= xs[i]) {
                let t = (x - xs[i - 1]) / (xs[i] - xs[i - 1])
                let e = (1 - Math.cos(Math.PI * t)) / 2
                return ys[i - 1] + (ys[i] - ys[i - 1]) * e
            }
        }
        return ys[ys.length - 1]
    }
    // Per-dot bump in px (negative = up), cosine through the measured
    // keys (Δy / settled diameter), scaled by the caller's peak factor
    // (gap/interval duration, clamped 0.75–1.25 — see _gapPeakFactor).
    function _dotBumpY(s, peak) {
        let pf = (peak === undefined || peak === null) ? 1 : peak
        return _dotCosK(s, _dotBumpXs, _dotBumpYs) * _dotDiam * pf
    }
    // Uniform per-dot scale (settled diameter = 1), cosine through keys.
    function _dotScaleK(s) {
        return _dotCosK(s, _dotScaleXs, _dotScaleYs)
    }
    // Per-dot opacity, cosine through keys, flat at 1 from s=0.55.
    function _dotAlphaK(s) {
        return _dotCosK(s, _dotAlphaXs, _dotAlphaYs)
    }
    // Squash & stretch by s, composed multiplicatively with _dotScaleK:
    // gathered wide/flat while s<0.10, stretched tall rising to s≈0.35,
    // round at the peak, squashed again as it settles (s≈0.93), back to
    // 1.0 at s=1. Width/height factors below (volume-ish compensation).
    function _dotSquashX(s) {
        return _dotCosK(s, _dotSquashXs, _dotSquashXVals)
    }
    function _dotSquashY(s) {
        return _dotCosK(s, _dotSquashXs, _dotSquashYVals)
    }
    // Exit group scale (gScale) as a pure function of exit progress:
    // prog < 0.45 expands 1 -> 1.15 with easeOutCubic; prog >= 0.45
    // implodes quadratically 1.15 -> 0.05 toward the centre.
    function _dotExitScale(prog) {
        let p = Math.max(0, Math.min(1, prog))
        if (p <= 0) return 1.0
        if (p < 0.45) {
            let inv = 1 - p / 0.45
            return 1 + 0.15 * (1 - inv * inv * inv)
        }
        let impl = (p - 0.45) / 0.55
        return 1.15 + (0.05 - 1.15) * impl * impl
    }
    // Implosion sub-progress: 0 during expansion, 0 -> 1 while imploding.
    function _dotImplodeProg(prog) {
        let p = Math.max(0, Math.min(1, prog))
        return p < 0.45 ? 0 : (p - 0.45) / 0.55
    }
    // Exit group opacity: 1 until prog 0.65, then linear to 0 at 0.98.
    function _dotGroupAlpha(prog) {
        let p = Math.max(0, Math.min(1, prog))
        return p <= 0.65 ? 1.0 : Math.max(0, 1 - (p - 0.65) / 0.33)
    }

    // Effective dot end: the next line ACTIVATES lineAdvanceMs before
    // its timestamp (the _adjPositionMs lookahead drives index/scroll
    // early), so the dots must finish closing by then — not at the
    // real gap end, or the incoming verse arrives over still-closing
    // dots. With anticipation 0 this is the identity (dotsEnd == end).
    // _gaps precomputation/gating still uses the real timestamps.
    readonly property real _gapDotsEnd: _activeInterlude ? _activeInterlude.end - lv.lineAdvanceMs : 0
    readonly property real _gapDotsDur: _activeInterlude ? Math.max(0, _gapDotsEnd - _activeInterlude.start) : 0
    // ── Proportional dot timing (overlay path, on _gapDotsDur) ───────
    // Every window scales with the EFFECTIVE gap duration, so short
    // gaps keep a usable timeline and long ones settle gently:
    //   hold  = clamp(10% · dotsDur, 0, 500)   (0 for intro anchor -1)
    //   exit  = clamp(15% · dotsDur, 120, 500)
    //   act   = dotsDur − hold − exit − 80     (80 ms sung rest after the
    //                                      3rd segment, before closing)
    //   seg   = act / 3
    //   matDur= clamp(0.35 · seg, 80, 400)
    // The closing ramp (_gapExitProg) reaches 1 exactly at the
    // effective end (next line's activation), and the final 100 ms
    // fade (_dotsFinalFade) extinguishes the overlay smoothly
    // instead of a pop from the imploded state. Based on _gapDotsDur
    // only — no dependency on _gapActMs, no cycle.
    readonly property real _gapHold: (_activeInterlude && _activeInterlude.anchor !== -1)
        ? Math.max(0, Math.min(500, _gapDotsDur * 0.10)) : 0
    readonly property real _gapExitWindow: Math.max(120, Math.min(500, _gapDotsDur * 0.15))
    readonly property real _gapActMs: _gapDotsDur - _gapHold - _gapExitWindow - 80
    readonly property real _gapElapsed: _activeInterlude
        ? _wordPosMs - (_activeInterlude.start + _gapHold) : 0
    readonly property real _gapSeg: _gapActMs / 3
    readonly property real _gapExitProg: {
        if (!_activeInterlude) return 0
        var remain = _gapDotsEnd - _wordPosMs
        if (remain >= _gapExitWindow) return 0
        if (remain <= 0) return 1
        return (_gapExitWindow - remain) / _gapExitWindow
    }
    // Group exit state (gScale applied per dot to diameter and spacing,
    // never as a container transform): expansion, implosion and fade.
    readonly property real _gapExitScale: _dotExitScale(_gapExitProg)
    readonly property real _gapImplodeProg: _dotImplodeProg(_gapExitProg)
    readonly property real _gapGroupAlpha: _dotGroupAlpha(_gapExitProg)
    // Final fade: the overlay's dots multiply by this in their last
    // 100 ms, reaching 0 exactly at the effective end (next line's
    // activation; on top of the implosion above, not instead of it)
    // — no pop when the overlay unmounts.
    readonly property real _dotsFinalFade: {
        if (!_activeInterlude) return 1
        return Math.max(0, Math.min(1, (_gapDotsEnd - _wordPosMs) / 100))
    }
    // ── Dot materialization (double clock, V1) ──────────────────────────
    // Natural clock: dots materialize over Dmat = clamp(0.35·seg) ms of
    // the gap's own elapsed time (easeOutCubic). Appearance clock:
    // _appearProg, a single-shot NumberAnimation restarted only when
    // the lyrics view is shown or the lyrics model changes (never on
    // seek/line change) — its duration IS _gapMatDur of the active
    // gap (400 ms default, forced 300 ms in Light), so neither clock
    // bottlenecks the short-gap opening.
    // Effective
    // materialization is the min of both: a mid-gap seek keeps the
    // natural clock's value when the appearance already played.
    property real _appearProg: 1
    NumberAnimation {
        id: _appearAnim
        target: lv
        property: "_appearProg"
        from: 0
        to: 1
        easing.type: Easing.OutCubic
    }
    function _restartAppear() {
        _appearAnim.stop()
        _appearProg = 0
        _appearAnim.duration = _activeInterlude ? _gapMatDur : 400
        _appearAnim.start()
    }
    onLyricsShownChanged: {
        if (lyricsShown)
            _restartAppear()
    }
    Component.onCompleted: {
        if (lyricsShown)
            _restartAppear()
        _updateDotsCenterY()
    }
    onWidthChanged: _updateDotsCenterY()
    onHeightChanged: _updateDotsCenterY()
    onBaseFontSizeChanged: _updateDotsCenterY()
    // Bump peak grows mildly with gap length (longer gaps jump higher).
    readonly property real _gapPeakFactor: Math.max(0.75, Math.min(1.25, _gapDotsDur / 9000))
    readonly property real _gapMatDur: Math.max(80, Math.min(400, 0.35 * _gapSeg))
    readonly property real _gapMatNat: {
        var inv = 1 - Math.max(0, Math.min(1, _gapElapsed / Math.max(1, _gapMatDur)))
        return 1 - inv * inv * inv
    }
    readonly property real _gapMatEff: Math.min(_gapMatNat, _appearProg)
    readonly property real _gapScaleMat: 0.70 + 0.30 * _gapMatEff
    // Keep the interlude dots minimalist and centered in the visible lyrics
    // area at all times while active — including during manual scrolling
    // in either direction (no floating island, no top docking).
    property real _dotsCenterY: height / 2
    function _updateDotsCenterY() {
        var ny = height / 2
        if (Math.abs(ny - _dotsCenterY) > 0.5)
            _dotsCenterY = ny
    }
    // Always keep the active interlude visible while active — regardless of
    // manual scroll direction or which verse is currently on screen.
    readonly property bool _dotsOverlayActive: interludeDotsEnabled && _inInterlude && _gapActMs >= 700
        && lyricsState === 2 && syncedLyrics.length > 0
    readonly property bool _dotsInViewport: _dotsOverlayActive
    readonly property real _dotsEdgeFade: 1.0

    // Section C: adaptive interlude halo color (mixes up to 26% _hairAccent
    // during the second half of the interlude), long-interlude breathing wave
    // (> 12 s), and remaining seconds for the hover countdown pill.
    readonly property real _gapHeat: {
        if (!_activeInterlude || _gapActMs <= 0) return 0
        var prog = Math.max(0, Math.min(1, _gapElapsed / Math.max(1, _gapActMs)))
        return Math.max(0, Math.min(1, (prog - 0.42) / 0.58))
    }
    readonly property color _dotHaloColor: {
        var fg = colors.lyricsInk
        var ac = _hairAccent
        var k = 0.26 * _gapHeat
        return Qt.rgba(fg.r + (ac.r - fg.r) * k,
                       fg.g + (ac.g - fg.g) * k,
                       fg.b + (ac.b - fg.b) * k,
                       1.0)
    }
    readonly property int _gapRemainSec: _activeInterlude
        ? Math.max(0, Math.ceil((_gapDotsEnd - _wordPosMs) / 1000)) : 0
    readonly property bool _gapIsLong: _gapDotsDur > 12000

    // Detects whether the current song has 2+ distinct vocal markers across
    // ALL providers: 2+ distinct agent/vocalist values (including v1000/v2000
    // joint chorus when paired with a soloist), OR whole-line sample/ad-lib
    // lines alongside main lead lines.
    readonly property bool _hasMultiVoice: {
        var agents = {}
        var agentCount = 0
        var hasSample = false
        var hasNonSample = false
        for (var i = 0; i < syncedLyrics.length; i++) {
            var ln = syncedLyrics[i]
            if (!ln) continue
            var ag = ln.agent ? ln.agent : ""
            if (ag !== "" && !agents[ag]) {
                agents[ag] = true
                agentCount++
                if (agentCount >= 2) return true
            }
            if (ln.sample === true) hasSample = true
            else if ((ln.text || "") !== "") hasNonSample = true
            if (hasSample && hasNonSample) return true
        }
        return false
    }

    // Smooth 0 -> 1 -> 0 envelope synchronized with interlude dot entry
    // (_gapMatEff) and exit implosion (_gapExitProg). Drives full-view
    // blur and gentle dimming so all visible lyrics recede while the
    // interlude dots remain the sharp focal point.
    readonly property real _overlayInterludeEnv: {
        if (!_dotsOverlayActive)
            return 0
        // Linear exit (not cubed): the blur must cover the lyrics for
        // as long as the dots themselves are on screen, not die out
        // while the dots are still imploding.
        var invE = 1 - _gapExitProg
        return Math.max(0, Math.min(1, _gapMatEff * invE))
    }
    readonly property real _emptyInterludeEnv: {
        if (!interludeDotsEnabled
                || lyricsState !== 2 || _currentIndex < 0 || _currentIndex >= syncedLyrics.length)
            return 0
        var cur = syncedLyrics[_currentIndex]
        if (!cur || (cur.text || "") !== "")
            return 0
        var startMs = cur.timestamp || 0
        var endMs = (cur.endTimestamp && cur.endTimestamp > startMs)
            ? cur.endTimestamp
            : (_currentIndex + 1 < syncedLyrics.length ? syncedLyrics[_currentIndex + 1].timestamp : startMs)
        var dotsEnd = endMs - lineAdvanceMs
        var dur = dotsEnd - startMs
        if (dur < 900) return 0
        var exitWin = Math.max(120, Math.min(500, dur * 0.15))
        var seg = Math.max(1, (dur - exitWin - 40) / 3)
        var matDur = Math.max(80, Math.min(400, 0.35 * seg))
        var invM = 1 - Math.max(0, Math.min(1, (_wordPosMs - startMs) / Math.max(1, matDur)))
        var matNat = 1 - invM * invM * invM
        var matEff = Math.min(matNat, _appearProg)
        var remain = dotsEnd - _wordPosMs
        var exitProg = remain >= exitWin ? 0 : (remain <= 0 ? 1 : (exitWin - remain) / exitWin)
        var invE = 1 - exitProg
        return Math.max(0, Math.min(1, matEff * invE * invE * invE))
    }
    readonly property real _interludeBlurEnv: Math.max(_overlayInterludeEnv, _emptyInterludeEnv)

    // Hairline accent chain: slider accent → meta color
    // (#rrggbb[aa] from lrc.red) → lyrics foreground. Rail below uses
    // the MusicSlider rail pair (foreground @ trackOpacity 0.20).
    readonly property color _hairAccent: {
        if (accentColor && accentColor.a > 0) return accentColor
        var m = /^#([0-9a-f]{6})([0-9a-f]{2})?$/i.exec(metaColor || "")
        if (m) {
            var v = parseInt(m[1], 16)
            return Qt.rgba(((v >> 16) & 255) / 255, ((v >> 8) & 255) / 255,
                (v & 255) / 255, m[2] ? parseInt(m[2], 16) / 255 : 1)
        }
        return colors.lyricsForeground
    }

    // True when _hairAccent comes from a real sampled/meta color (not the
    // lyricsForeground fallback): only then may the cover ring tint show.
    readonly property bool _ringAccentReady: (accentColor && accentColor.a > 0)
        || /^#([0-9a-f]{6})([0-9a-f]{2})?$/i.test(metaColor || "")

    // Harmonic companion ink accent for the secondary vocal agent (#5):
    // shifts the primary accent hue ~+40 deg with readable saturation and
    // lifted lightness so duets read distinctly on Liquid Glass without
    // losing visual cohesion. Falls back to lyricsForeground when uncolored.
    readonly property color _voiceRightAccent: {
        if (!lv.dynamicVoiceAccentEnabled)
            return colors.lyricsForeground
        var hasCustom = (accentColor && accentColor.a > 0) || /^#([0-9a-f]{6})([0-9a-f]{2})?$/i.test(metaColor || "")
        if (!hasCustom)
            return colors.lyricsForeground
        var base = _hairAccent
        var r = base.r, g = base.g, b = base.b
        var mx = Math.max(r, g, b), mn = Math.min(r, g, b)
        var d = mx - mn
        var h = 0, s = 0, l = (mx + mn) * 0.5
        if (d > 0.001) {
            s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
            if (mx === r) h = ((g - b) / d + (g < b ? 6 : 0)) / 6
            else if (mx === g) h = ((b - r) / d + 2) / 6
            else h = ((r - g) / d + 4) / 6
        }
        var h2 = (h + 0.115) % 1.0
        var s2 = Math.max(0.38, Math.min(0.76, s > 0.05 ? s * 0.92 : 0.45))
        var l2 = Math.max(0.72, Math.min(0.88, l < 0.65 ? 0.78 : l))
        return Qt.hsla(h2, s2, l2, 1.0)
    }

    // Section-change timestamps for the hairline ticks (W5): where a
    // line's section differs from the previous line's and is non-empty.
    readonly property var _sectionTicks: {
        var out = []
        if (songDurationMs <= 0) return out
        var prevSec = ""
        for (var i = 0; i < syncedLyrics.length; i++) {
            var sec = syncedLyrics[i].section ? syncedLyrics[i].section : ""
            if (sec !== "" && sec !== prevSec)
                out.push(syncedLyrics[i].timestamp)
            prevSec = sec
        }
        return out
    }

    property int _previousIndex: -2
    property bool _hasInitialScrolled: false
    property bool _isUserScrolling: false

    // ── Auto-follow suspension (AMLL-style gated re-engagement) ─────────
    // _followSuspended: the user scrolled away; auto-follow is paused and
    // the resume chip is shown. _manualHold: still inside the 500 ms grace
    // period after the gesture ended. _resumeEligible: grace elapsed, so
    // the NEXT _currentIndex change re-engages (no snap on timer expiry).
    // _pendingIndexChange remembers that a line changed while suspended.
    property bool _followSuspended: false
    // Host-facing: manual scroll in progress or follow suspended
    // (header attenuation in layouts; state-only, no per-frame cost).
    readonly property bool userScrollingView: _followSuspended || _isUserScrolling
    property bool _manualHold: false
    property bool _resumeEligible: false
    property bool _pendingIndexChange: false

    function _suspendFollow() {
        _scrollAnim.stop()
        _updateArrowUp()
        _autoResumeTimer.restart()
        _followSuspended = true
        _manualHold = true
        _resumeEligible = false
        _pendingIndexChange = false
        _resumeEligibilityTimer.restart()
    }

    // ── Own scroll driver ───────────────────────────────────────────────
    // The built-in highlight follow is disabled (NoHighlightRange +
    // highlightFollowsCurrentItem: false on the ListView): its
    // synchronous contentY fixups inside the currentIndex assignment
    // produced the abrupt snaps. This driver animates contentY
    // itself: scrollDurationMs (user-editable, default 260 ms) for
    // one-line steps, a distance-scaled travel (600 ms + 70 ms per
    // extra line, capped at 2400 ms, InOutCubic) for multi-line jumps;
    // snap (0 ms) only on the initial scroll.
    property int _nextScrollDuration: 260
    property bool _travelCorrection: false
    property int _travelTargetIndex: -1
    NumberAnimation { id: _scrollAnim; target: lyricsList; property: "contentY"
                      duration: lv._nextScrollDuration; easing.type: Easing.OutCubic
                      onStopped: {
                          lv._scheduleVoiceSync()
                          if (!lv._travelCorrection) return
                          lv._travelCorrection = false
                          if (lv._currentIndex !== lv._travelTargetIndex) return
                          if (lv._followSuspended || lv._isUserScrolling
                                  || lyricsList.moving || lyricsList.flicking) return
                          lv._driveScroll(false)
                      } }

    // Resting contentY for the active line at the effective alignment
    // %, clamped to the scrollable range [lo, hi]. Without the clamp
    // the base Flickable fixup would return the negative target of
    // the first lines in one jump; accepted consequence: lines 0-2
    // rest at the top edge instead of at the alignment % with a
    // negative contentY.
    function _targetContentY(item) {
        var align = lyricsList.height * _effAlignPct / 100
        var lo = lyricsList.originY - lyricsList.topMargin
        var hi = lyricsList.originY + lyricsList.contentHeight
                 - lyricsList.height + lyricsList.bottomMargin
        // Integer-pixel resting target: at DPR 1 a fractional
        // contentY AA-blurs every glyph at rest.
        return Math.round(Math.max(lo, Math.min(hi, item.y - align)))
    }

    function _driveScroll(step) {
        _scrollAnim.stop()
        lyricsList.forceLayout()
        var item = lyricsList.itemAtIndex(_currentIndex)
        if (!item && !_hasInitialScrolled) {
            lyricsList.positionViewAtIndex(_currentIndex, ListView.Beginning)
            lyricsList.forceLayout(); item = lyricsList.itemAtIndex(_currentIndex)
        }
        if (!item && _hasInitialScrolled) {
            // Far jump: the destination delegate is outside the
            // cacheBuffer, so positionViewAtIndex would teleport
            // contentY and leave the animation nothing to travel.
            // Estimate the resting target from the nearest created
            // delegate (the cache edge closest to the destination)
            // plus the mean line pitch, then animate contentY there:
            // the ListView creates the intermediate delegates along
            // the way and onStopped runs one precise correction pass.
            var total = syncedLyrics.length
            var anchorItem = null
            var anchorIdx = -1
            for (var d = 0; d < total && anchorIdx < 0; d++) {
                var below = _currentIndex - d
                if (below >= 0) {
                    var belowItem = lyricsList.itemAtIndex(below)
                    if (belowItem) { anchorItem = belowItem; anchorIdx = below }
                }
                if (anchorIdx < 0) {
                    var above = _currentIndex + d
                    if (above < total) {
                        var aboveItem = lyricsList.itemAtIndex(above)
                        if (aboveItem) { anchorItem = aboveItem; anchorIdx = above }
                    }
                }
            }
            var avgH = total > 0
                ? (lyricsList.contentHeight - lyricsList.topMargin
                   - lyricsList.bottomMargin) / total : 0
            if (!anchorItem || avgH <= 0) {
                lyricsList.positionViewAtIndex(_currentIndex, ListView.Beginning)
                lyricsList.forceLayout()
                item = lyricsList.itemAtIndex(_currentIndex)
                if (!item) return
            } else {
                var align = lyricsList.height * _effAlignPct / 100
                var lo = lyricsList.originY - lyricsList.topMargin
                var hi = lyricsList.originY + lyricsList.contentHeight
                         - lyricsList.height + lyricsList.bottomMargin
                var estTarget = Math.round(Math.max(lo, Math.min(hi,
                    anchorItem.y + (_currentIndex - anchorIdx) * avgH - align)))
                _travelTargetIndex = _currentIndex
                _travelCorrection = true
                var estLines = Math.abs(_currentIndex - anchorIdx)
                _nextScrollDuration = Math.max(600, Math.min(2400, 600 + (estLines - 1) * 70))
                _scrollAnim.easing.type = Easing.InOutCubic
                _scrollAnim.from = lyricsList.contentY; _scrollAnim.to = estTarget; _scrollAnim.start()
                return
            }
        }
        if (!item) return
        _travelCorrection = false
        var target = _targetContentY(item)
        var snap = !_hasInitialScrolled
        _hasInitialScrolled = true
        if (snap || Math.abs(target - lyricsList.contentY) < 1) { lyricsList.contentY = target; return }
        var distPx = Math.abs(target - lyricsList.contentY)
        if (distPx > lv.baseFontSize * 2.5 * 1.5) {
            var itemLines = distPx / (lv.baseFontSize * 2.5)
            _nextScrollDuration = Math.max(600, Math.min(2400, 600 + (itemLines - 1) * 70))
            _scrollAnim.easing.type = Easing.InOutCubic
        } else {
            _nextScrollDuration = lv.scrollDurationMs
            _scrollAnim.easing.type = Easing.OutCubic
        }
        _scrollAnim.from = lyricsList.contentY; _scrollAnim.to = target; _scrollAnim.start()
    }

    function _resumeFollowNow() {
        _followSuspended = false
        _manualHold = false
        _resumeEligible = false
        _pendingIndexChange = false
        _isUserScrolling = false
        _resumeEligibilityTimer.stop()
        _autoResumeTimer.stop()
        if (_currentIndex >= 0)
            _driveScroll(false)
    }

    // Real, unquantized: the floor made _inRange/blur denominators
    // pop by a whole line while resizing. Every use (range check,
    // blur normalization) admits a real value.
    readonly property real _visibleCount: Math.max(4, height / (baseFontSize * 2.5))

    // Follow-arrow direction state (hysteresis): true when the centre
    // of the current line sits clearly above the centre of the visible
    // viewport (resume goes ↑), false when clearly below (↓). Inside a
    // dead zone around the centre the previous direction is kept, so
    // small scrolls near the middle don't flip the button back and
    // forth mid-gesture. When the current delegate isn't created
    // (outside the cache), fall back to comparing _currentIndex with
    // the first/last visible indexes at the viewport edges — never a
    // blind ↓ just because the centre point hits no delegate.
    property bool _arrowUp: false
    function _updateArrowUp() {
        if (_currentIndex < 0 || lyricsList.height <= 0) return
        var centreY = lyricsList.contentY + lyricsList.height / 2
        var item = lyricsList.itemAtIndex(_currentIndex)
        if (item) {
            var lc = item.y + item.height / 2
            var margin = lyricsList.height * 0.12
            if (lc < centreY - margin)
                _arrowUp = true
            else if (lc > centreY + margin)
                _arrowUp = false
            return
        }
        var firstIdx = lyricsList.indexAt(lyricsList.width / 2,
                                          lyricsList.contentY + 1)
        var lastIdx = lyricsList.indexAt(lyricsList.width / 2,
                                         lyricsList.contentY + lyricsList.height - 1)
        if (firstIdx >= 0 && _currentIndex < firstIdx)
            _arrowUp = true
        else if (lastIdx >= 0 && _currentIndex > lastIdx)
            _arrowUp = false
    }
    Connections {
        target: lyricsList
        function onContentYChanged() {
            lv._updateArrowUp()
            if (lv._followSuspended)
                _autoResumeTimer.restart()
        }
        function onHeightChanged() { lv._updateArrowUp() }
    }

    on_CurrentIndexChanged: {
        _updateArrowUp()
        _updateDotsCenterY()
        if (_currentIndex === _previousIndex) return
        var step = (_previousIndex >= 0 && Math.abs(_currentIndex - _previousIndex) === 1)
        _previousIndex = _currentIndex

        if (_currentIndex < 0) return

        // While the user is reading elsewhere we do not steal the scroll.
        // Re-engagement is gated: only once the 500 ms grace after the
        // gesture has elapsed (_resumeEligible), the user is no longer
        // actively scrolling, and a line change arrives (this handler) --
        // AMLL snaps on the next line change, never on the timer itself.
        if (_followSuspended) {
            if (!_resumeEligible || _isUserScrolling) {
                _pendingIndexChange = true
                _onVoiceLineChanged()
                return
            }
            _followSuspended = false
            _manualHold = false
            _resumeEligible = false
            _pendingIndexChange = false
            _isUserScrolling = false
        } else if (_isUserScrolling) {
            _onVoiceLineChanged()
            return
        }

        _driveScroll(step)
        _onVoiceLineChanged()
    }

    on_ActiveInterludeChanged: _updateDotsCenterY()
    onSyncedLyricsChanged: {
        _restartAppear()
        _seekSnap = true
        _seekSnapTimer.restart()
        _previousIndex = -2
        _scrollAnim.stop()
        voiceBarLeft.reset()
        voiceBarRight.reset()
        _hasInitialScrolled = false
        _isUserScrolling = false
        _followSuspended = false
        _manualHold = false
        _resumeEligible = false
        _pendingIndexChange = false
        _resumeEligibilityTimer.stop()
        _lastTickPosMs = currentPositionMs
        _lastWordPosForSnap = -1
        _seekHoldUntilMs = 0
        _anchorMs = currentPositionMs
        _anchorElapsed = frameAnim.elapsedTime
        _displayMs = currentPositionMs
        _updateDotsCenterY()
    }

    Timer {
        id: _resumeEligibilityTimer
        // Grace period after a manual scroll ends: once it elapses the
        // view becomes eligible to re-engage on the next line change.
        // Deliberately no snap here (see on_CurrentIndexChanged).
        interval: 500
        onTriggered: {
            lv._manualHold = false
            lv._resumeEligible = true
            // _isUserScrolling is owned by movement handlers, not here.
        }
    }

    // Auto-resume: 3.5 s without any scroll movement while follow is
    // suspended re-engages following on its own (restarted on every
    // contentY change while suspended). Gated on playback actually
    // advancing: while paused, the user may be reading calmly and the
    // view must stay put.
    Timer {
        id: _autoResumeTimer
        interval: 3500
        repeat: false
        onTriggered: {
            if (lv._followSuspended && !lv._isUserScrolling && lv.playing)
                lv._resumeFollowNow()
        }
    }

    // ── Space advance probe (defensive spacing) ───────────────────────────
    // Some parsers strip the trailing space of every word, so adjacent
    // word Items in the karaoke Flow would touch. When a line needs it
    // (see _needsSpaceAdvance in the delegate), each word gets this
    // advance added to its width. Measured with two real Text probes
    // ("Wen " vs "Wen", Bold, at baseFontSize): TextMetrics/FontMetrics
    // measure the trailing space differently from Text, so they are not
    // used here.
    readonly property real _spaceAdvance: Math.max(0,
        _spaceProbeWith.implicitWidth - _spaceProbeWithout.implicitWidth)

    Text {
        id: _spaceProbeWith
        visible: false
        text: "Wen "
        font.pixelSize: lv.baseFontSize
        font.weight: Font.Bold
        font.family: lv.fontFamily
    }

    Text {
        id: _spaceProbeWithout
        visible: false
        text: "Wen"
        font.pixelSize: lv.baseFontSize
        font.weight: Font.Bold
        font.family: lv.fontFamily
    }

    // One-line height at the lyric font metrics, so an instrumental
    // (empty-text) delegate keeps exactly one line of height while showing
    // dots instead of a text glyph.
    FontMetrics {
        id: _lineFontMetrics
        font.pixelSize: lv.baseFontSize
        font.weight: Font.Bold
        font.family: lv.fontFamily
    }

    readonly property real _lineHeight: _lineFontMetrics.height

    // Backing-subline metrics (0.62x), for the Dif.9 row wrap below.
    FontMetrics {
        id: _bgFontMetrics
        font.pixelSize: Math.round(lv.baseFontSize * 0.62)
        font.weight: Font.Bold
        font.family: lv.fontFamily
    }

    // Real root properties for delegate access: element ids are NOT
    // properties of the root object, so reading them via lv was
    // undefined at runtime (TypeError on .font/.advanceWidth).
    property alias lineFontMetrics: _lineFontMetrics
    property alias bgFontMetrics: _bgFontMetrics

    // ── Mandatory previous line (~4 visible lines) ────────────────────────
    // One-line pitch of a delegate: font metrics + 2*_vPad (delegate
    // padding, round(base*0.45)) + ListView spacing (round(base*0.15)).
    // needed raises the anchor just enough that the previous line fits
    // fully above the active one; the user's alignPct can raise it
    // further, capped at 45. The ListView height equals lv.height here
    // (anchors.fill), so max(1, height) is the view height.
    readonly property real _oneLineEst: _lineHeight
        + 2 * Math.round(baseFontSize * 0.45) + Math.round(baseFontSize * 0.15)
    // Basis: the real previous delegate's pitch (its height + list
    // spacing) when it exists, else the one-line estimate. Same
    // 25..38 clamp for needed; _effAlignPct caps at 45 as before —
    // except when the previous delegate is tall (> 1.6 one-line
    // pitches): a tall previous (wrapped/duet line) was clipped by
    // the ListView's clip:true under the 38/45 caps, so both clamps
    // rise to 58 in that case only. Normal lines are unchanged.
    // Real, unquantized (the round popped the align by a whole point
    // while resizing). `width` is referenced explicitly so the
    // binding re-evaluates on width changes too — the previous
    // delegate's pitch basis depends on the wrap at the new width.
    readonly property bool _prevIsTall: {
        var _w = width
        if (_currentIndex <= 0) return false
        var prevItem = lyricsList.itemAtIndex(_currentIndex - 1)
        if (!prevItem) return false
        return prevItem.height + Math.round(baseFontSize * 0.15)
            > 1.6 * _oneLineEst
    }
    readonly property real _neededAlignPct: {
        var _w = width
        var basis = _oneLineEst
        if (_currentIndex > 0) {
            var prevItem = lyricsList.itemAtIndex(_currentIndex - 1)
            if (prevItem)
                basis = prevItem.height + Math.round(baseFontSize * 0.15)
        }
        return Math.max(25, Math.min(_prevIsTall ? 58 : 38,
            100 * basis / Math.max(1, height)))
    }
    readonly property real _effAlignPct: Math.min(_prevIsTall ? 58 : 45, Math.max(alignPct, _neededAlignPct))

    // ── Synced lyrics ─────────────────────────────────────────────────────
    ListView {
        id: lyricsList
        anchors.fill: parent
        visible: lv.lyricsState === 2 && lv.syncedLyrics.length > 0
        clip: true
        spacing: Math.round(lv.baseFontSize * 0.15)
        topMargin: Math.round(lv.baseFontSize * 0.3)
        bottomMargin: Math.round(height * (lv._effAlignPct > 0 ? 0.85 : 0.7))
        model: lv.syncedLyrics.length
        // reuseItems pools delegates instead of create/destroy, which
        // removes the synchronous layout batch at t≈0 of the highlight
        // animation (the abrupt-scroll cause) altogether. The wide
        // cacheBuffer (1.5× the view height, floor 360) additionally
        // keeps every due delegate pooled/alive during playback —
        // ≥2× the maximum pitch stopped being enough at distance +6.
        reuseItems: true
        cacheBuffer: Math.max(360, Math.round(height * 1.5))
        boundsBehavior: Flickable.StopAtBounds
        // Built-in highlight follow OFF (see _driveScroll): the range
        // fixups moved contentY synchronously inside the currentIndex
        // assignment. preferredHighlightBegin/End below are inert
        // with the range off; kept for the legacy form.
        highlightRangeMode: ListView.NoHighlightRange
        highlightFollowsCurrentItem: false
        // End mirrors Begin so the range is a single line at the effective
        // alignment %: with End stuck at 0 the range would drag the active
        // item to the bottom instead. _effAlignPct is never 0 in practice
        // (needed is clamped to >= 25), the ternary keeps the legacy form.
        // (Inert while the highlight range is off, as above.)
        preferredHighlightBegin: lv._effAlignPct > 0 ? height * lv._effAlignPct / 100 : 0
        preferredHighlightEnd: lv._effAlignPct > 0 ? height * lv._effAlignPct / 100 : 0
        highlight: Item {}

        onContentYChanged: {
            lv._updateDotsCenterY()
        }

        onContentHeightChanged: lv._updateDotsCenterY()

        onMovementStarted: {
            _scrollAnim.stop()
            _resumeEligibilityTimer.stop()
            if (!lv._isUserScrolling) {
                lv._isUserScrolling = true
            }
        }
        onMovementEnded: {
            // The movement handlers own _isUserScrolling: clear it when
            // the gesture ends (it previously stayed true forever after
            // the first manual scroll, silently disabling the line-change
            // re-engagement, distance blur and any resume logic).
            if (lv._isUserScrolling) {
                lv._isUserScrolling = false
                lv._suspendFollow()
            }
        }
        onFlickStarted: {
            _scrollAnim.stop()
            if (!lv._isUserScrolling)
                lv._isUserScrolling = true
        }
        onFlickEnded: {
            if (lv._isUserScrolling) {
                lv._isUserScrolling = false
                lv._suspendFollow()
            }
        }

        delegate: Item {
            id: del
            width: lyricsList.width
            height: bg.height
            Component.onCompleted: lv._lyricsItemsEpoch++
            Component.onDestruction: lv._lyricsItemsEpoch++

            readonly property int _lineIndex: index
            readonly property bool _isActive: index === lv._currentIndex
            readonly property bool _isInstrumental:
                (lv.syncedLyrics[index] ? lv.syncedLyrics[index].text : "") === ""
            // Empty-line dot timeline: same mathematics as the overlay,
            // over this line's own [start, end) interval (endTimestamp,
            // falling back to the next line's start), split in thirds and
            // exiting over its last proportional window (12%).
            readonly property real _lineStartMs: lv.syncedLyrics[_lineIndex]
                ? lv.syncedLyrics[_lineIndex].timestamp : 0
            readonly property real _lineEndMs: {
                var line = lv.syncedLyrics[_lineIndex]
                if (!line) return del._lineStartMs
                var e = line.endTimestamp || 0
                if (e > del._lineStartMs) return e
                var nxt = lv.syncedLyrics[_lineIndex + 1]
                return nxt ? nxt.timestamp : del._lineStartMs
            }
            readonly property real _emptyDurMs: Math.max(0, del._lineEndMs - del._lineStartMs)
            // Vertical sweep reveal for plain (non-word-timed) branches:
            // pure function of the word clock, same ease-out exponent
            // as the per-word sweep — but the clip moves top→bottom
            // over the whole line instead of left→right per word (on
            // two-row lines the bright copy fills row one, then row
            // two). _lineEndMs falls back to the next line's start; on
            // the last line it may equal start (duration 0), where the
            // max(1,…) guard makes raw jump 0→1 at start: accepted.
            // Karaoke-disabled and instrumental lines: always 1 (no
            // effect, as before).
            readonly property real _lineReveal: {
                if (_plateau && !del._isSounding) return 1
                // Clock read only where the sweep can actually be seen:
                // plain branch showing, karaoke on, the line sounding.
                // Everywhere else the clip is invisible or the base is
                // not dimmed, so reveal 1 is pixel-identical.
                if (!(!del._karaokeVisibleEfectivo && lv.karaokeEnabled
                        && (del._isActive || del._isSounding) && !del._isInstrumental))
                    return 1
                var raw = Math.max(0, Math.min(1,
                    (lv._wordPosMs - del._lineStartMs) / Math.max(1, del._lineEndMs - del._lineStartMs)))
                return 1 - Math.pow(1 - raw, 1.5)
            }
            // Effective dot end (mirror of lv._gapDotsEnd): the next
            // line activates lineAdvanceMs before this line's end
            // timestamp, so the dots finish closing by then. With
            // anticipation 0 this is the identity (dotsEnd == end).
            readonly property real _emptyDotsEnd: del._lineEndMs - lv.lineAdvanceMs
            readonly property real _emptyDotsDur: Math.max(0, del._emptyDotsEnd - del._lineStartMs)
            // Mirror of the overlay's proportional timing on the
            // EFFECTIVE interval: exit = clamp(15% · dotsDur, 120, 500),
            // segments end after a 40 ms sung rest and BEFORE the
            // closing starts (previously the third segment overlapped
            // the exit ramp), matDur = clamp(0.35 · seg, 80, 400).
            readonly property real _emptyExitWindow: Math.max(120, Math.min(500, del._emptyDotsDur * 0.15))
            readonly property real _emptySegMs: Math.max(1, (del._emptyDotsDur - del._emptyExitWindow - 40) / 3)
            readonly property real _emptyPeakFactor: Math.max(0.75, Math.min(1.25, del._emptyDotsDur / 9000))
            // Empty-line materialization clock (same double-clock as
            // the overlay, over this line's interval).
            readonly property real _emptyMatDur: Math.max(80, Math.min(400, 0.35 * del._emptySegMs))
            readonly property real _emptyMatNat: {
                if (!del._isInstrumental) return 1.0
                if (del._dist <= -2) return 1.0
                if (del._dist >= 2) return 0
                var invM = 1 - Math.max(0, Math.min(1,
                    (lv._wordPosMs - del._lineStartMs) / Math.max(1, del._emptyMatDur)))
                return 1 - invM * invM * invM
            }
            readonly property real _emptyMatEff: Math.min(del._emptyMatNat, lv._appearProg)
            readonly property real _emptyScaleMat: 0.70 + 0.30 * del._emptyMatEff
            readonly property real _emptyExitProg: {
                // Perf gate: non-instrumental delegates never read
                // _wordPosMs (no per-frame re-evaluation for them).
                if (!del._isInstrumental) return 0
                if (del._emptyDurMs <= 0) return 0
                if (del._dist <= -2) return 1
                if (del._dist >= 2) return 0
                var remain = del._emptyDotsEnd - lv._wordPosMs
                if (remain >= del._emptyExitWindow) return 0
                if (remain <= 0) return 1
                return (del._emptyExitWindow - remain) / del._emptyExitWindow
            }
            readonly property real _emptyExitScale: lv._dotExitScale(del._emptyExitProg)
            readonly property real _emptyImplodeProg: lv._dotImplodeProg(del._emptyExitProg)
            readonly property real _emptyGroupAlpha: lv._dotGroupAlpha(del._emptyExitProg)
            // Final fade (mirror of lv._dotsFinalFade): 1 until the
            // last 100 ms before the effective end, then linearly to
            // 0 at the next line's activation — the delegate scrolls
            // away already extinguished.
            readonly property real _emptyFinalFade: {
                if (!del._isInstrumental) return 1
                if (del._dist <= -2) return 0
                if (del._dist >= 2) return 1
                return Math.max(0, Math.min(1, (del._emptyDotsEnd - lv._wordPosMs) / 100))
            }
            readonly property bool _karaokeActive: lv.karaokeEnabled && _isActive
                && lv.syncedLyrics[index] && lv.syncedLyrics[index].words
                && lv.syncedLyrics[index].words.length > 1
            // Still sounding: the word clock is inside this line's own
            // [timestamp, endTimestamp) even though it is not the
            // scroll-anchored current line (overlapping TTML duet voices).
            // Inert for LRCLIB, where endTimestamp is the next line's start.
            readonly property bool _isSounding: {
                // Future lines always start after the lookahead window: return
                // before reading the clock so their bindings stay inert per frame.
                if (_lineIndex > lv._currentIndex) return false
                var line = lv.syncedLyrics[_lineIndex]
                if (!line || !line.words || line.words.length === 0) return false
                var lend = line.endTimestamp || 0
                // Plateau shortcut (no clock read): in a plateau past
                // whose end already lies at/before the current line's
                // activation instant (its timestamp − anticipation),
                // the word clock is necessarily past lend — not
                // sounding. Long overlapping duet notes ending after
                // that instant skip the shortcut and read the clock.
                // No valid current index → no shortcut.
                if (_plateau && lv._currentIndex >= 0) {
                    var curLine = lv.syncedLyrics[lv._currentIndex]
                    if (curLine && (lend === 0 || lend <= curLine.timestamp - lv.lineAdvanceMs))
                        return false
                }
                return lend > 0 && lv._wordPosMs >= line.timestamp && lv._wordPosMs < lend
            }
            // Past lines keep the karaoke branch (user decision): a
            // sung verse stays at its plateau scale instead of
            // shrinking back when the line deactivates — every past
            // delegate still alive in cache paints karaoke (full clip,
            // plateau scale), futures stay plain at normal size. The
            // clause is gated on karaokeEnabled like the others; the
            // former 500 ms retention/_wentInactiveAtMs stamp is gone
            // (subsumed by _dist < 0, and its only other reader was
            // the release factor, also removed). Past lines without
            // words still fall back to plain via
            // _karaokeVisibleEfectivo's content check.
            readonly property bool _showKaraokeFlow: _karaokeActive
                || (lv.karaokeEnabled && _isSounding)
                || (lv.karaokeEnabled && _dist < 0)

            // Lead/backing split. TTML words carry an explicit isBg flag;
            // LRCLIB words (isBg undefined) use the paren-depth heuristic.
            // Backing words leave the main Flow and render as a subline
            // under it (see bgFlow).
            readonly property var _leadWords: {
                var src = (lv.syncedLyrics[_lineIndex] && lv.syncedLyrics[_lineIndex].words) || []
                var out = [], depth = 0, bg = false, i, t
                for (i = 0; i < src.length; i++) {
                    t = src[i].text ? src[i].text : ""
                    bg = src[i].isBg !== undefined ? src[i].isBg === true
                        : (depth > 0 || t.indexOf("(") >= 0)
                    depth += (t.split("(").length - 1) - (t.split(")").length - 1)
                    if (depth < 0) depth = 0
                    if (!bg) out.push(src[i])
                }
                return out
            }
            readonly property var _bgWords: {
                var src = (lv.syncedLyrics[_lineIndex] && lv.syncedLyrics[_lineIndex].words) || []
                var out = [], depth = 0, bg = false, i, t
                for (i = 0; i < src.length; i++) {
                    t = src[i].text ? src[i].text : ""
                    bg = src[i].isBg !== undefined ? src[i].isBg === true
                        : (depth > 0 || t.indexOf("(") >= 0)
                    depth += (t.split("(").length - 1) - (t.split(")").length - 1)
                    if (depth < 0) depth = 0
                    if (bg) out.push(src[i])
                }
                return out
            }
            readonly property bool _hasBg: _bgWords.length > 0
            // Real timestamps for both lead and secondary/ad-lib fragments.
            readonly property real _leadStartMs: _leadWords.length > 0 ? (_leadWords[0].start || 0) : _lineStartMs
            readonly property real _bgStartMs: _hasBg ? (_bgWords[0].start || 0) : 0
            readonly property real _bgEndMs: {
                if (!_hasBg) return 0
                var last = _bgWords[_bgWords.length - 1]
                if (last && last.end !== undefined && last.end !== null && last.end > _bgStartMs)
                    return last.end
                var lend = (lv.syncedLyrics[_lineIndex] || {}).endTimestamp || 0
                return lend > _bgStartMs ? lend : _bgStartMs + 600
            }
            // True when the secondary fragment starts BEFORE (or simultaneously
            // with) the main lead — e.g. "(Oh, when it all...) Yeah, this the real one".
            readonly property bool _bgStartsFirst: _hasBg && _leadWords.length > 0
                && (_bgStartMs <= _leadStartMs + 60)
            readonly property bool _leadContinuesAfterBg: {
                if (!_hasBg || _leadWords.length === 0) return false
                for (var li = _leadWords.length - 1; li >= 0; li--) {
                    var ls = _leadWords[li].start || 0
                    if (ls >= _bgEndMs - 50) return true
                }
                return false
            }
            // Section B2: phrase density (words/sec) computed once per line.
            readonly property real _lineDensity: {
                var durS = Math.max(0.4, (_lineEndMs - _lineStartMs) / 1000.0)
                var wc = _hasWords ? _leadWords.length : (_rawLineText ? _rawLineText.split(/\s+/).length : 0)
                return wc / durS
            }
            readonly property real _densityFloatK: _lineDensity > 3.6 ? 0.68 : (_lineDensity < 1.8 ? 1.18 : 1.0)

            // Secondary reveal inspired by Glassy Music + secondary-first support:
            //  - Queued (_dist > 0): hidden (no premature spoiler)
            //  - Past (_plateau && !sounding): stays visible normally (0.80)
            //  - Active secondary-first: visible immediately at _bgStartMs, settles softly (0.72) when lead enters
            //  - Active main-first: fades in at _bgStartMs over 180 ms, stays cleanly afterward
            readonly property real _bgRevealFrac: {
                if (!_hasBg) return 0
                if (_dist > 0) return 0
                if (del._plateau && !del._isSounding)
                    return 0.80
                var t = lv._wordPosMs
                if (t < _bgStartMs) return 0
                var enterP = Math.max(0, Math.min(1, (t - _bgStartMs) / 180))
                var enterE = 1 - Math.pow(1 - enterP, 3)
                if (_bgStartsFirst && t >= _leadStartMs) {
                    var settleP = Math.max(0, Math.min(1, (t - _leadStartMs) / 220))
                    return enterE * (1.0 - 0.28 * settleP)
                }
                if (_leadContinuesAfterBg && t >= _bgEndMs) {
                    var exitP = Math.max(0, Math.min(1, (t - _bgEndMs) / 220))
                    return enterE * (1.0 - 0.35 * exitP)
                }
                return enterE
            }
            readonly property bool _leadStillSoundingAtBg: {
                if (!_hasBg || _leadWords.length === 0) return false
                var lastLead = _leadWords[_leadWords.length - 1]
                var lastEnd = (lastLead && lastLead.end > lastLead.start) ? lastLead.end : (lastLead ? lastLead.start + 350 : 0)
                return lastEnd > _bgStartMs + 120
            }
            // Lead opacity modulation:
            //  - Secondary-first: lead starts softly dimmed (0.42) until _leadStartMs, then rises to 1.0
            //  - Main-first: quick dim when secondary takes focus, returning to 1.0 afterward
            //  - Past/queued: full 1.0
            readonly property real _leadBgFade: {
                if (!_hasBg || _dist > 0 || (del._plateau && !del._isSounding))
                    return 1.0
                var t = lv._wordPosMs
                if (_bgStartsFirst) {
                    if (t < _leadStartMs) return 0.42
                    var riseP = Math.max(0, Math.min(1, (t - _leadStartMs) / 200))
                    return 0.42 + 0.58 * (1 - Math.pow(1 - riseP, 3))
                }
                var target = _leadStillSoundingAtBg ? 0.56 : 0.30
                var dim = 1.0 - (1.0 - target) * del._bgRevealFrac
                if (_leadContinuesAfterBg && t >= _bgEndMs) {
                    var backP = Math.max(0, Math.min(1, (t - _bgEndMs) / 200))
                    return dim + (1.0 - dim) * backP
                }
                return dim
            }
            readonly property bool _hasWords: !!(lv.syncedLyrics[_lineIndex]
                && lv.syncedLyrics[_lineIndex].words
                && lv.syncedLyrics[_lineIndex].words.length > 0)

            // Static (non-karaoke) rendering of the split for word-synced
            // lines: lead words as the main text, backing words (parens
            // stripped) as a small subline — same split as the karaoke
            // Flows, just without per-word fill. Lines without words[]
            // keep the plain/styled branches exactly as before.
            readonly property string _leadText: {
                var out = "", i, t, raw, glue = false
                for (i = 0; i < _leadWords.length; i++) {
                    raw = _leadWords[i].text ? _leadWords[i].text : ""
                    t = raw.trim()
                    if (t !== "") {
                        // Syllable-glued words (joinedNext / trailing "-") take no separator.
                        out += (out === "" || glue ? "" : " ") + t
                        glue = _leadWords[i].joinedNext === true || /-\s*$/.test(raw)
                    }
                }
                return out
            }
            readonly property string _bgStaticText: {
                var out = "", i, t, raw, glue = false
                for (i = 0; i < _bgWords.length; i++) {
                    raw = _bgWords[i].text ? _bgWords[i].text : ""
                    t = raw.trim().replace(/^[(\[]+/, "").replace(/[)\]]+[,.;:]?$/, "").trim()
                    if (t !== "") {
                        // Syllable-glued words (joinedNext / trailing "-") take no separator.
                        out += (out === "" || glue ? "" : " ") + t
                        glue = _bgWords[i].joinedNext === true || /-\s*$/.test(raw)
                    }
                }
                return out
            }
            readonly property bool _showStaticBg: _hasWords && _hasBg
                && !_karaokeVisibleEfectivo && !_isInstrumental && _bgStaticText !== ""
                && _dist <= 0

            // Voice classification supporting >2 vocal agents and joint choruses:
            //  - "center" : joint chorus (v1000 / v2000)
            //  - "right"  : secondary / alternating agents (v2, v3, ... or sample)
            //  - "left"   : primary vocalist (v1 or untagged)
            readonly property string _voiceAgent: {
                var line = lv.syncedLyrics[_lineIndex]
                return (line && line.agent) ? line.agent : ""
            }
            readonly property bool _isCenterChorus: _voiceAgent === "v1000" || _voiceAgent === "v2000"
            readonly property bool _isSecondary: {
                var line = lv.syncedLyrics[_lineIndex]
                if (!line) return false
                if (line.sample === true) return true
                return !!(_voiceAgent && _voiceAgent !== lv._primaryAgent && !_isCenterChorus)
            }
            readonly property int _textAlign: _isCenterChorus ? Text.AlignHCenter
                : (_isSecondary ? Text.AlignRight : Text.AlignLeft)

            // Single geometry sources for every lead branch (flat,
            // styled, karaoke Flow, calculated rows): horizontal
            // padding, available width and the effective lead font
            // size. _hPad was previously also read as 0.45·base (the
            // _vPad value) in the chunk/shrink math while the painted
            // _hPad is 0.6·base — one definition now (0.6·base).
            readonly property real _hPad: Math.round(lv.baseFontSize * 0.6)
            readonly property real _availW: del.width - 2 * del._hPad
            readonly property int _fontSizeEff: Math.max(1, Math.round(lv.baseFontSize * del._leadShrink))
            // Synthetic space advance scaled to the size actually
            // painted: lv._spaceAdvance is measured at baseFontSize,
            // but lead words render at _fontSizeEff (shrink down to
            // 0.86 on long lines) and bg words at 0.62x base. Adding
            // the unscaled advance would wrap the karaoke branches
            // earlier than the plain branch on shrunk lines.
            readonly property real _spaceAdvanceEff: lv._spaceAdvance
                * del._fontSizeEff / Math.max(1, lv.baseFontSize)
            readonly property real _bgSpaceAdvanceEff: lv._spaceAdvance
                * Math.round(lv.baseFontSize * 0.62) / Math.max(1, lv.baseFontSize)

            // ── Unified atomic word-cluster row layout (ALL voices) ──────
            // Groups syllable-glued tokens (joinedNext or trailing "-") into
            // atomic word clusters so hyphenated/multi-syllable words like
            // "dirt-colored" or "forever?" NEVER break mid-word or disagree
            // between queued Text and active karaoke rows.
            function _chunkRows(words, avail, bgMode) {
                var fm = bgMode ? lv.bgFontMetrics : lv.lineFontMetrics
                if (!fm || avail <= 0 || !words || words.length === 0) return []
                var scale = bgMode ? 1.0 : (del._fontSizeEff / Math.max(1, lv.baseFontSize))
                // Step 1: build atomic word clusters.
                var clusters = []
                var curCluster = []
                var curClusterW = 0
                for (var gi = 0; gi < words.length; gi++) {
                    var w = words[gi]
                    var raw = w && w.text ? w.text : ""
                    var txt = bgMode
                        ? raw.trim().replace(/^[(\[]+/, "").replace(/[)\]]+[,.;:]?$/, "").trim()
                        : raw
                    if (txt === "") continue
                    var gw = Math.ceil(fm.advanceWidth(txt) * scale) + 0.35
                    var glued = (gi + 1 < words.length)
                        && ((w && w.joinedNext === true) || /-\s*$/.test(raw))
                    var adv = 0
                    if (gi + 1 < words.length && !glued) {
                        if (bgMode) {
                            // bg txt is trimmed/cleaned above, so the raw
                            // trailing space (Lastwave) is NOT painted:
                            // always add the advance or words glue together.
                            adv = del._bgSpaceAdvanceEff
                        } else if (del._needsSpaceAdvance) {
                            adv = del._spaceAdvanceEff
                        }
                    }
                    curCluster.push({ word: w, gi: gi, txt: txt, gw: gw, adv: adv, rowLast: false })
                    curClusterW += gw + adv
                    if (!glued) {
                        clusters.push({ items: curCluster, width: curClusterW, lastAdv: adv })
                        curCluster = []
                        curClusterW = 0
                    }
                }
                if (curCluster.length > 0) {
                    var lastItem = curCluster[curCluster.length - 1]
                    clusters.push({ items: curCluster, width: curClusterW, lastAdv: lastItem.adv })
                }
                // Step 2: greedily wrap whole clusters into rows.
                var rows = []
                var cur = []
                var curW = 0
                var curLastAdv = 0
                function pushRow() {
                    if (cur.length === 0) return
                    cur[cur.length - 1].rowLast = true
                    var rowText = ""
                    for (var ri = 0; ri < cur.length; ri++) {
                        var it = cur[ri]
                        var piece = it.txt
                        if (ri > 0 && cur[ri - 1].adv > 0 && !/\s$/.test(cur[ri - 1].txt))
                            piece = " " + piece
                        rowText += piece
                    }
                    rows.push({ items: cur, width: curW - curLastAdv, text: rowText })
                    cur = []
                    curW = 0
                    curLastAdv = 0
                }
                for (var ci = 0; ci < clusters.length; ci++) {
                    var cl = clusters[ci]
                    // Wrap whole cluster together; only split a cluster if alone it exceeds avail.
                    if (cur.length > 0 && curW + cl.width - cl.lastAdv > avail)
                        pushRow()
                    for (var ki = 0; ki < cl.items.length; ki++) {
                        var tok = cl.items[ki]
                        if (cur.length > 0 && curW + tok.gw > avail && cl.width - cl.lastAdv > avail)
                            pushRow()
                        cur.push(tok)
                        curW += tok.gw + tok.adv
                        curLastAdv = tok.adv
                    }
                }
                pushRow()
                return rows
            }

            // Computed unconditionally for ALL word-synced lines so queued Text
            // and active karaoke rows share the exact same precomputed breaks.
            readonly property var _leadRows: {
                var availW = del._availW
                var fmFont = lv.lineFontMetrics ? lv.lineFontMetrics.font : null
                if (!del._hasWords || !fmFont) return []
                return del._chunkRows(del._leadWords, availW, false)
            }
            readonly property string _wrappedLeadText: {
                if (_leadRows.length === 0) return del._hasWords ? del._leadText : del._rawLineText
                var parts = []
                for (var i = 0; i < _leadRows.length; i++)
                    parts.push(_leadRows[i].text)
                return parts.join("\n")
            }
            readonly property var _bgRows: {
                var availW2 = del._availW
                var fmFont2 = lv.bgFontMetrics ? lv.bgFontMetrics.font : null
                if (!del._hasBg || !fmFont2) return []
                return del._chunkRows(del._bgWords, availW2, true)
            }
            readonly property int _leadModelRows: del._leadRows.length
            // Liquid Typography section-entry cue (#1, no pill): true on the
            // opening line of a new TTML section (Verse, Chorus, Bridge...).
            readonly property bool _isSectionStart: {
                var ln = lv.syncedLyrics[_lineIndex]
                var sec = (ln && ln.section) ? ln.section : ""
                if (sec === "") return false
                if (_lineIndex <= 0) return true
                var prev = lv.syncedLyrics[_lineIndex - 1]
                var pSec = (prev && prev.section) ? prev.section : ""
                return sec !== pSec
            }
            readonly property real _sectionCueProg: {
                if (!lv.sectionCueEnabled || !_isSectionStart || !_isActive || lv._seekSnap) return 1.0
                var elapsed = lv._wordPosMs - (del._lineStartMs - lv.lineAdvanceMs)
                if (elapsed < 0 || elapsed >= 1150) return 1.0
                var p = Math.max(0, Math.min(1, elapsed / 1150))
                return 1 - Math.pow(1 - p, 3)
            }

            readonly property real _leadRowH: Math.ceil(lv._lineHeight * del._fontSizeEff / Math.max(1, lv.baseFontSize))
            readonly property bool _karaokeVisibleEfectivo: del._showKaraokeFlow && del._leadRows.length > 0

            readonly property string _rawLineText:
                lv.syncedLyrics[index] && lv.syncedLyrics[index].text
                ? lv.syncedLyrics[index].text : ""
            readonly property bool _hasParen: _rawLineText.indexOf("(") >= 0

            // Styled variant of the line for the non-karaoke branch when
            // the text contains parentheses: segments inside paren depth
            // > 0 (the parentheses themselves included, same semantics as
            // _isBgWord: "(" opens the segment) are italicised and shrunk
            // via <font size="-1">. Built once per line: it depends only
            // on the line text, never on the playback position. & < > are
            // escaped per character first so lyric text can never break
            // the markup.
            readonly property string _styledLineText: {
                if (!_hasParen) return ""
                var result = ""
                var run = ""
                var runBg = false
                var haveRun = false
                var depth = 0
                for (var i = 0; i < _rawLineText.length; i++) {
                    var ch = _rawLineText.charAt(i)
                    var esc = ch === "&" ? "&amp;" : ch === "<" ? "&lt;" : ch === ">" ? "&gt;" : ch
                    var isBg = depth > 0 || ch === "("
                    if (ch === "(")
                        depth++
                    else if (ch === ")" && depth > 0)
                        depth--
                    if (!haveRun) {
                        runBg = isBg
                        run = esc
                        haveRun = true
                    } else if (isBg === runBg) {
                        run += esc
                    } else {
                        result += runBg ? "<i><font size=\"-1\">" + run + "</font></i>" : run
                        runBg = isBg
                        run = esc
                    }
                }
                if (haveRun)
                    result += runBg ? "<i><font size=\"-1\">" + run + "</font></i>" : run
                return result
            }

            // Defensive spacing: some parsers strip the trailing space of
            // every word, leaving adjacent karaoke words touching in the
            // Flow. Only when NO word carries a trailing space and the
            // line is not CJK (CJK text needs no spaces) does each word
            // get the scaled _spaceAdvanceEff added to its width (see
            // wordItem.width; the last word gets none, and per-word
            // glued words — Dif.6 _joinedNext — are exempted there).
            readonly property bool _needsSpaceAdvance: {
                var line = lv.syncedLyrics[_lineIndex]
                if (!line || _leadWords.length === 0) return false
                var cjkRe = /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/
                if (cjkRe.test(line.text ? line.text : "")) return false
                for (var i = 0; i < _leadWords.length; i++) {
                    var wt = _leadWords[i].text ? _leadWords[i].text : ""
                    if (/\s$/.test(wt)) return false
                    if (cjkRe.test(wt)) return false
                }
                return true
            }

            readonly property string _leadOnlyPlainText: {
                if (!_hasParen) return _rawLineText
                var out = "", depth = 0
                for (var i = 0; i < _rawLineText.length; i++) {
                    var ch = _rawLineText.charAt(i)
                    if (ch === "(") { depth++; continue }
                    if (ch === ")" && depth > 0) { depth--; continue }
                    if (depth === 0) out += ch
                }
                return out.replace(/\s{2,}/g, " ").replace(/\s+([,.;:!?])/g, "$1").trim()
            }
            // Long lead line, one-row shrink (W7): measure BOTH the whole-line
            // Text width AND the karaoke Flow sum (per-word widths + synthetic
            // space advances + slight rounding slack), so queued Text lines and
            // active karaoke Flow lines agree on wrapping (no 1→2 line reflow!).
            readonly property real _leadShrink: {
                var availW3 = del._availW
                if (availW3 <= 0) return 1.0
                if (!lv.lineFontMetrics) return 1.0
                var leadTxt = del._hasWords ? del._leadText : del._rawLineText
                var textW = lv.lineFontMetrics.advanceWidth(leadTxt)
                var flowW = textW
                if (del._hasWords && del._leadWords.length > 0) {
                    var sum = 0
                    var ws = del._leadWords
                    for (var wi = 0; wi < ws.length; wi++) {
                        var w = ws[wi]
                        var raw = w && w.text ? w.text : ""
                        // Match Qt Text.implicitWidth per-word integer rounding
                        // so active karaokeFlow NEVER wraps onto more lines than queued lineText.
                        sum += Math.ceil(lv.lineFontMetrics.advanceWidth(raw)) + 0.5
                        if (wi + 1 < ws.length && del._needsSpaceAdvance) {
                            var glued = (w && w.joinedNext === true) || /-\s*$/.test(raw)
                            if (!glued) sum += lv._spaceAdvance
                        }
                    }
                    flowW = sum + Math.max(2, ws.length * 0.6)
                }
                var needW = Math.max(textW, flowW)
                if (needW <= availW3) return 1.0
                return Math.max(0.78, Math.min(1, availW3 / needW))
            }

            readonly property int _dist: index - lv._currentIndex
            readonly property bool _inRange: Math.abs(_dist) <= lv._visibleCount + 3
            // Plateau past (>= 2 lines behind): every word value is a
            // constant (full sweep, plateau scale, gated glow), so the
            // per-word bindings early-return BEFORE reading
            // lv._wordPosMs and stop re-evaluating per frame (the
            // _emptyExitProg pattern). Seeking back changes _dist,
            // which re-evaluates them and re-subscribes the clock.
            readonly property bool _plateau: _dist <= -2

            readonly property real _scrollDimOpacity: lv.inactiveOpacity * 0.75

            readonly property real _opacityFloor: Math.min(0.20, lv.inactiveOpacity)

            readonly property real _targetOpacity: {
                let r = 0
                var minus1 = Math.min(0.55, 0.90 * lv.activeOpacity)
                if (lv._isUserScrolling)
                    r = _isActive ? lv.activeOpacity : _scrollDimOpacity
                else if (!_inRange)
                    // Beyond visibleCount+3: offscreen by construction,
                    // so the floor step cannot show inside the viewport.
                    r = _opacityFloor
                else if (_isActive)
                    r = lv._inInterlude ? lv.inactiveOpacity * 0.7 : lv.activeOpacity
                // A still-sounding (overlapping) line keeps active-level
                // opacity even though the scroll anchor sits elsewhere.
                else if (_isSounding)
                    r = lv.activeOpacity
                else if (_dist < 0) {
                    // A previous line whose end is still ahead of the word
                    // clock is still sounding (overlapping TTML voices):
                    // keep it lit instead of dimming it like a past line.
                    var lineEnd = lv.syncedLyrics[_lineIndex]
                        ? lv.syncedLyrics[_lineIndex].endTimestamp : 0
                    // Plateau shortcut (same safe condition as
                    // _isSounding): the end is necessarily at/before
                    // the word clock, so no clock read — the flat past
                    // value below is the identical result.
                    var pastStillSounding = false
                    if (lineEnd) {
                        var curLine2 = (_plateau && lv._currentIndex >= 0)
                            ? lv.syncedLyrics[lv._currentIndex] : null
                        if (curLine2 && lineEnd <= curLine2.timestamp - lv.lineAdvanceMs)
                            pastStillSounding = false
                        else
                            pastStillSounding = lineEnd > lv._wordPosMs
                    }
                    if (pastStillSounding) {
                        r = lv.activeOpacity * 0.85
                    } else if (_dist === -1) {
                        r = Math.max(lv.inactiveOpacity * 0.25, _opacityFloor)
                    } else {
                        // Past (d<=−2): FLAT value (no distance decay),
                        // capped below minus1 so −1 stays the brightest
                        // of the past lines.
                        var pFlat = Math.max(0.18, Math.min(
                            Math.min(0.52, 0.85 * lv.activeOpacity),
                            0.42 * lv.inactiveOpacity / 0.40))
                        r = Math.min(pFlat, Math.max(0, minus1 - 0.01))
                    }
                } else {
                    // Future (d>=1): single value, capped below minus1.
                    var fVal = Math.max(0.20, Math.min(
                        Math.min(0.52, 0.85 * lv.activeOpacity),
                        0.42 * lv.inactiveOpacity / 0.40))
                    r = Math.max(0, Math.min(fVal, minus1 - 0.01))
                }
                // Mandatory previous line at minus1 (floor after the
                // computation above; sounding-overlap values above it
                // are kept, per the intact sounding branches).
                if (_dist === -1 && r < minus1)
                    r = minus1
                return r
            }

            readonly property real _viewY: del.y - lyricsList.contentY
            // Any part visible in the viewport (the blur gate below):
            // a past line sliding out through the top keeps its blur
            // while 90% of it is still shown — it only stops mattering
            // once nothing of the line is visible at all.
            readonly property bool _anyVisible: _viewY + del.height > 0 && _viewY < lyricsList.height

            // Slot attenuation during an interlude: the dots overlay
            // sits exactly in this delegate's slot, so the delegate
            // whose centre (viewport coords) falls within half a line
            // of the dots centre dims to 0.15× while the overlay is
            // active — materialization ramps it in (_gapMatEff), the
            // exit implosion (_gapExitProg) brings it back to 1 for the line
            // about to activate. Pure function of _wordPosMs-derived
            // gap state (no timers); applied to bg.opacity so the
            // root opacity Behavior (for _targetOpacity) is untouched.
            // The empty-line delegate is exempt: there the dots ARE
            // the line.
            readonly property real _slotAttenFactor: {
                if (!lv._dotsOverlayActive || del._isInstrumental) return 1.0
                var centreY = del._viewY + del.height / 2
                if (Math.abs(centreY - lv._dotsCenterY) > lv._oneLineEst / 2)
                    return 1.0
                var f = 1 - 0.85 * lv._gapMatEff
                var invE = 1 - lv._gapExitProg
                return f + (1 - f) * (1 - invE * invE * invE)
            }
            readonly property real _interludeDimFactor: {
                if (lv._interludeBlurEnv <= 0.001 || (del._isInstrumental && del._isActive) || del._isSounding)
                    return 1.0
                return 1 - 0.35 * lv._interludeBlurEnv
            }
            // Distance blur both ways (target structure, user
            // decision): past lines blur upward, the active line and
            // the next one (+1) stay sharp, +2 onward blur
            // progressively down — and symmetrically the previous
            // line (-1) already gets a slight blur, growing with
            // distance (NOT symmetric to futures on purpose: -1 lands
            // about where +2 does). The very first line of the song
            // (index 0) is exempt from resting distance blur, though
            // during an active interlude every visible non-dot line
            // smoothly blurs to keep the interlude dots in focus.
            // Safety gates kept (blurEnabled, _anyVisible —
            // partially visible lines keep their blur,
            // !userScrolling, !hovered).
            readonly property real _blurFrac: {
                if (!_anyVisible)
                    return 0
                // Distance blur obeys the global blur toggle; the
                // interlude blur below deliberately does NOT — the dots
                // are the focal point during gaps regardless of the
                // resting-blur preference (it still scales with
                // blurStrength).
                var frac = 0
                if (lv.blurEnabled && !lv._isUserScrolling && !lv._hovered && index !== 0) {
                    if (_dist >= 2)
                        frac = Math.min(1, (_dist - 1) / (lv._visibleCount + 2))
                    else if (_dist <= -1 && lv.blurPastEnabled && !del._isSounding)
                        // Past blur only with the user's blurPastEnabled
                        // toggle on; off, pasts never blur. A past line
                        // still sounding (overlapping voice) stays sharp.
                        frac = Math.min(1, (-_dist) / (lv._visibleCount + 2))
                }
                // Interlude blur covers EVERY visible lyric line (the
                // dots are the only sharp element) — including a line
                // still marked sounding by an overlap window.
                if (lv._interludeBlurEnv > 0.001
                        && !(del._isInstrumental && del._isActive)
                        && !hoverArea.containsMouse) {
                    var interludeFrac = 0.52 * lv._interludeBlurEnv
                    if (interludeFrac > frac)
                        frac = interludeFrac
                }
                // User-editable intensity, applied once to the result.
                return frac * Math.max(0, Math.min(1.5, lv.blurStrength))
            }
            readonly property bool _needsBlur: _blurFrac > 0.01

            // Unified heights (geometry addendum): the delegate box
            // must cover what ANY painted branch draws, so _mainHeight
            // is the MAXIMUM over the lead measurer and both karaoke
            // branches, with modeled row-count bounds for the hidden
            // states: the branch containers' implicitHeight collapses
            // to 0 while invisible (their Repeaters are visibility-
            // gated), so the max also takes _leadModelRows × _leadRowH
            // (and the secondary _leadRows) as a branch-independent
            // lower bound. The karaoke Flow can wrap to more rows than
            // leadMeasure (synthetic space advance) — without the max
            // the bg subline painted after _mainHeight overlapped the
            // Flow's second row. Because the maximum does not depend
            // on which branch is visible, the box height does not
            // change when branches alternate (no layout jumps). The
            // plain bg subline keeps its own y under leadMeasure; each
            // karaoke subline sits under ITS painted lead (see bgFlow/
            // bgRows) — inside the max-sized box there is no overlap.
            // An instrumental line measures exactly one lyric line.
            // Birth fallback: while leadMeasure's implicitHeight is
            // still 0 (the delegate is born before layout), the
            // max starts from one line at the font-metrics height so
            // the first layout pass already has a sane height instead
            // of the bare padding-only box; the measurers stay the
            // source once measured, so the unified design is unchanged.
            // Exact painted lead height (never reads unsplit _rawLineText
            // containing hidden bg vocals — fixes the 3x-tall hover box!).
            readonly property real _mainHeight: {
                if (del._isInstrumental) return lv._lineHeight
                if (del._hasWords && del._leadRows.length > 0)
                    return Math.max(1, del._leadRows.length) * del._leadRowH
                return leadMeasure.implicitHeight > 0 ? leadMeasure.implicitHeight : lv._lineHeight
            }
            // Exact painted secondary/bg height synchronized with _bgRevealFrac:
            // 0 while queued or before _bgStartMs; smoothly expands as the
            // secondary line enters so the hover box & voice bar hug tightly.
            readonly property real _bgSubHeight: {
                if (!del._hasBg || del._bgRows.length === 0 || del._bgRevealFrac <= 0.005)
                    return 0
                var fullH = del._bgRows.length * lv.bgFontMetrics.height + 3
                return fullH * Math.min(1, del._bgRevealFrac)
            }

            Rectangle {
                id: bg
                width: parent.width
                height: del._mainHeight + del._bgSubHeight + _vPad * 2
                radius: Math.round(height * 0.22)
                opacity: Math.min(del._slotAttenFactor, del._interludeDimFactor)
                color: hoverArea.pressed ? Qt.rgba(1, 1, 1, 0.16)
                    : (hoverArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                Behavior on color { ColorAnimation { duration: 150 } }

                // Subtle optical entrance on new TTML section lines (zero pill, zero reflow).
                scale: 1.0 + (1.0 - del._sectionCueProg) * 0.032
                transform: Translate {
                    y: (1.0 - del._sectionCueProg) * lv.baseFontSize * 0.08
                }
                transformOrigin: del._isCenterChorus ? Item.Center
                    : (del._isSecondary ? Item.Right : Item.Left)

                // Exact original macOS Music line blur (2x supersampled layer
                // clamped safely to 2048 px so blur stays buttery smooth).
                layer.enabled: del._needsBlur
                layer.smooth: true
                layer.textureSize: Qt.size(
                    Math.max(128, Math.min(2048, Math.ceil(width * 2 / 128) * 128)),
                    Math.max(128, Math.min(2048, Math.ceil(height * 2 / 128) * 128)))
                layer.effect: MultiEffect {
                    blurEnabled: del._needsBlur
                    blurMax: 48
                    blur: del._blurFrac * 0.7
                }

                readonly property real _vPad: Math.round(lv.baseFontSize * 0.45)
                readonly property real _leadTopY: (del._bgStartsFirst && del._bgStaticText !== "")
                    ? (_vPad + del._bgSubHeight) : _vPad

                // Content spans the full width between the horizontal
                // padding (no scale ever applied to the delegate).

                // Non-karaoke plain branch: rendered exactly as-is, never
                // as rich text. When the static bg subline is shown, this
                // branch carries only the lead words (bg moves below).
                Text {
                    id: lineText
                    x: del._hPad
                    y: bg._leadTopY
                    width: del._availW
                    visible: !del._karaokeVisibleEfectivo && !del._isInstrumental
                        && (!del._hasParen || del._showStaticBg || (del._dist > 0 && !del._hasWords))
                    text: (del._hasWords && del._leadRows.length > 0) ? del._wrappedLeadText
                        : (del._showStaticBg ? del._leadText
                        : ((del._hasParen && del._dist > 0) ? del._leadOnlyPlainText : del._rawLineText))
                    textFormat: Text.PlainText
                    // Dimmed base only under the bright copy below and
                    // only on the sounding line; futures/pasts keep
                    // full lyricsForeground (delegate opacity rules).
                    color: Qt.rgba(lv.colors.lyricsInk.r, lv.colors.lyricsInk.g,
                                   lv.colors.lyricsInk.b,
                                   (del._isActive || del._isSounding) && lv.karaokeEnabled ? 0.45 : 1.0)
                    font.pixelSize: del._fontSizeEff
                    font.weight: Font.Bold
                    font.family: lv.fontFamily
                    horizontalAlignment: del._textAlign
                    wrapMode: (del._hasWords && del._leadRows.length > 0) ? Text.NoWrap : Text.WordWrap
                }

                // Bright copy of lineText, clipped smoothly by progress.
                Item {
                    id: lineTextBrightClip
                    x: del._hPad
                    y: bg._leadTopY
                    width: del._availW
                    height: del._lineReveal * lineText.implicitHeight
                    clip: true
                    visible: !del._karaokeVisibleEfectivo && !del._isInstrumental
                        && (!del._hasParen || del._showStaticBg)
                        && lv.karaokeEnabled && (del._isActive || del._isSounding)

                    Text {
                        id: lineTextBright
                        x: 0
                        y: 0
                        width: del._availW
                        text: (del._hasWords && del._leadRows.length > 0) ? del._wrappedLeadText
                            : (del._showStaticBg ? del._leadText : del._rawLineText)
                        textFormat: Text.PlainText
                        color: lv.colors.lyricsInk
                        font.pixelSize: del._fontSizeEff
                        font.weight: Font.Bold
                        font.family: lv.fontFamily
                        horizontalAlignment: del._textAlign
                        wrapMode: (del._hasWords && del._leadRows.length > 0) ? Text.NoWrap : Text.WordWrap
                    }
                }

                // Non-karaoke line, paren branch: same metrics, but
                // StyledText with the parenthesised segments shrunk and
                // italicised (see _styledLineText).
                Text {
                    id: lineTextStyled
                    x: del._hPad
                    y: bg._leadTopY
                    width: del._availW
                    visible: !del._karaokeVisibleEfectivo && del._hasParen && !del._showStaticBg
                        && (del._dist <= 0 || del._hasWords)
                    text: (del._hasWords && del._leadRows.length > 0) ? del._wrappedLeadText
                        : (del._hasWords ? del._leadText : del._styledLineText)
                    textFormat: del._hasWords ? Text.PlainText : Text.StyledText
                    opacity: del._hasWords ? del._leadBgFade : 1.0
                    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    color: Qt.rgba(lv.colors.lyricsInk.r, lv.colors.lyricsInk.g,
                                   lv.colors.lyricsInk.b,
                                   (del._isActive || del._isSounding) && lv.karaokeEnabled ? 0.45 : 1.0)
                    font.pixelSize: del._fontSizeEff
                    font.weight: Font.Bold
                    font.family: lv.fontFamily
                    horizontalAlignment: del._textAlign
                    wrapMode: (del._hasWords && del._leadRows.length > 0) ? Text.NoWrap : Text.WordWrap
                }

                // Bright copy of lineTextStyled, clipped smoothly by progress.
                Item {
                    id: lineTextStyledBrightClip
                    x: del._hPad
                    y: bg._leadTopY
                    width: del._availW
                    height: del._lineReveal * lineTextStyled.implicitHeight
                    clip: true
                    visible: !del._karaokeVisibleEfectivo && del._hasParen && !del._showStaticBg
                        && (del._dist <= 0 || del._hasWords)
                        && lv.karaokeEnabled && (del._isActive || del._isSounding)

                    Text {
                        id: lineTextStyledBright
                        x: 0
                        y: 0
                        width: del._availW
                        text: (del._hasWords && del._leadRows.length > 0) ? del._wrappedLeadText
                            : (del._hasWords ? del._leadText : del._styledLineText)
                        textFormat: del._hasWords ? Text.PlainText : Text.StyledText
                        color: lv.colors.lyricsInk
                        font.pixelSize: del._fontSizeEff
                        font.weight: Font.Bold
                        font.family: lv.fontFamily
                        horizontalAlignment: del._textAlign
                        wrapMode: Text.WordWrap
                    }
                }

                // Unified lead-height measurer (hidden): same text the
                // karaoke branches render (lead words when they
                // exist, else the raw line), same effective size and
                // inner width as every lead branch. Its implicitHeight
                // is one term of _mainHeight (the plain-branch height;
                // the box takes the cross-branch maximum).
                Text {
                    id: leadMeasure
                    visible: false
                    x: del._hPad
                    y: bg._vPad
                    width: del._availW
                    text: del._hasWords ? del._leadText : del._rawLineText
                    textFormat: Text.PlainText
                    font.pixelSize: del._fontSizeEff
                    font.weight: Font.Bold
                    font.family: lv.fontFamily
                    wrapMode: Text.WordWrap
                }

                // Static backing subline for word-synced lines outside the
                // karaoke branch: unfilled, paren-stripped, inheriting the
                // delegate's distance/state attenuation (opacity 0.85x on
                // top, matching bgFlow). Sits under the lead text shown by
                // lineText (see del._showStaticBg / del._leadText).
                Text {
                    id: bgStaticText
                    x: del._hPad
                    y: (del._bgStartsFirst ? bg._vPad : (bg._vPad + leadMeasure.implicitHeight + 3))
                        + Math.round((1 - del._bgRevealFrac) * 6)
                    width: del._availW
                    visible: del._showStaticBg && del._bgRevealFrac > 0.01
                    text: del._bgStaticText
                    textFormat: Text.PlainText
                    color: lv.colors.lyricsInk
                    opacity: 0.85 * del._bgRevealFrac
                    font.pixelSize: Math.round(lv.baseFontSize * 0.62)
                    font.weight: Font.Bold
                    font.family: lv.fontFamily
                    font.italic: false
                    horizontalAlignment: del._textAlign
                    wrapMode: Text.WordWrap
                }

                // Instrumental (empty-text) line: three dots centred on
                // the line, same height as one lyric line (see
                // lv._lineHeight / del._mainHeight). Same mathematics as
                // the overlay: s over this line's [start, end) thirds
                // (ending before its own proportional exit window),
                // shared lv helpers.
                // Row spacing keeps the centres _dotSpacing*gScale apart
                // (slot width is the fixed _dotDiam): expansion then
                // implosion toward the centre on exit.
                Row {
                    id: emptyDots
                    // Very short empty lines stay blank: below 900 ms
                    // the dots could not finish opening/closing.
                    visible: del._isInstrumental && !del._karaokeVisibleEfectivo
                        && lv.interludeDotsEnabled && del._emptyDotsDur >= 900
                    x: del._hPad + Math.max(0, (del._availW - implicitWidth) / 2)
                    y: bg._vPad + Math.max(0, (del._mainHeight - height) / 2)
                    spacing: lv._dotSpacing * del._emptyExitScale - lv._dotDiam

                    Repeater {
                        model: (del._isInstrumental && lv.interludeDotsEnabled && del._emptyDotsDur >= 900) ? 3 : 0
                        Item {
                            id: emptyDotSlot
                            readonly property real _dotLocal: Math.max(0, Math.min(1,
                                ((lv._wordPosMs - del._lineStartMs) - index * del._emptySegMs)
                                / Math.max(1, del._emptySegMs)))
                            // Core geometry/alpha, shared by the sharp
                            // core Rectangle and its halo behind it.
                            readonly property real _coreW: lv._dotDiam * lv._dotScaleK(_dotLocal)
                                * lv._dotSquashX(_dotLocal) * del._emptyExitScale
                                * del._emptyScaleMat
                            readonly property real _coreH: lv._dotDiam * lv._dotScaleK(_dotLocal)
                                * lv._dotSquashY(_dotLocal) * del._emptyExitScale
                                * del._emptyScaleMat
                            readonly property real _coreX: (width - _coreW) / 2
                            readonly property real _coreY: (height - _coreH) / 2
                                + lv._dotBumpY(_dotLocal, del._emptyPeakFactor)
                                + 0.40 * lv._dotDiam * (1 - del._emptyMatEff)
                                - 0.15 * lv._dotDiam * del._emptyImplodeProg
                            readonly property real _coreOpacity: lv._dotAlphaK(_dotLocal)
                                * del._emptyGroupAlpha * del._emptyMatEff * del._emptyFinalFade
                            width: lv._dotDiam
                            height: lv._dotDiam

                            // Per-dot halo behind the core: FIXED size
                            // 1.5 x _dotDiam (the core's maximum), centred
                            // on the core centre — the size never follows
                            // the animated core scale frame to frame, so
                            // the layer texture is not resized per frame.
                            // Inside, a blurred copy of the core disc at
                            // half the dot's own alpha (final fade
                            // included via _coreOpacity). The core below
                            // stays unlayered and sharp. No halo in Light.
                            Item {
                                id: emptyDotHalo
                                visible: del._isInstrumental && !del._karaokeVisibleEfectivo
                                    && lv.interludeDotsEnabled
                                width: lv._dotDiam * 1.5
                                height: lv._dotDiam * 1.5
                                x: emptyDotSlot._coreX + emptyDotSlot._coreW / 2 - width / 2
                                y: emptyDotSlot._coreY + emptyDotSlot._coreH / 2 - height / 2
                                // Off-screen delegates release their halo
                                // FBO (see the word glow halo).
                                layer.enabled: visible && del._anyVisible
                                layer.smooth: true
                                layer.textureSize: Qt.size(
                                    Math.ceil(width * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)),
                                    Math.ceil(height * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)))
                                layer.effect: MultiEffect {
                                    blurEnabled: true
                                    blurMax: 48
                                    blur: lv._dotGlowBlur
                                }

                                Rectangle {
                                    width: emptyDotSlot._coreW
                                    height: emptyDotSlot._coreH
                                    radius: Math.min(width, height) / 2
                                    x: (parent.width - width) / 2
                                    y: (parent.height - height) / 2
                                    color: lv.colors.lyricsInk
                                    opacity: emptyDotSlot._coreOpacity * 0.5
                                }
                            }

                            Rectangle {
                                width: emptyDotSlot._coreW
                                height: emptyDotSlot._coreH
                                radius: Math.min(width, height) / 2
                                x: emptyDotSlot._coreX
                                y: emptyDotSlot._coreY
                                color: lv.colors.lyricsInk
                                opacity: emptyDotSlot._coreOpacity
                            }
                        }
                    }
                }


                // Secondary karaoke rows (Dif.9): for _isSecondary lines
                // the Flow above falls back to the left once it wraps,
                // while the plain branch right-aligns every row - the
                // line would jump sides on activation. These calculated
                // rows (del._leadRows) right-anchor every row instead.
                // Each row lives in a plain Item box (the Column only
                // stacks boxes; a Row directly under a Column would
                // lose its manual x to the positioner). Primary lines
                // keep the Flow untouched.
                Column {
                    id: karaokeRows
                    x: del._hPad
                    y: bg._leadTopY
                    width: del._availW
                    spacing: 0
                    opacity: del._leadBgFade
                    visible: del._karaokeVisibleEfectivo

                    Repeater {
                        model: karaokeRows.visible ? del._leadRows : []

                        delegate: Item {
                            width: karaokeRows.width
                            height: secLeadRow.implicitHeight

                            Row {
                                id: secLeadRow
                                // Unified alignment: primary left, secondary right, joint chorus center.
                                x: del._isCenterChorus
                                    ? Math.max(0, (karaokeRows.width - secLeadRow.implicitWidth) / 2)
                                    : (del._isSecondary
                                        ? Math.max(0, karaokeRows.width - secLeadRow.implicitWidth)
                                        : 0)
                                spacing: 0

                                Repeater {
                                    model: modelData.items

                                    delegate: Item {
                                        id: wordItem2

                                        readonly property var _word: modelData.word
                                        readonly property int _gi: modelData.gi
                                        readonly property real _wStart: _word ? _word.start : 0
                                        // Explicit word.end when present and sane; otherwise
                                        // fall back to next word start / line end / +400 ms.
                                        readonly property real _wEnd: {
                                            if (_word && _word.end !== undefined && _word.end !== null
                                                    && _word.end > _wStart)
                                                return _word.end
                                            var ws = del._leadWords
                                            if (_gi + 1 < ws.length) return ws[_gi + 1].start
                                            var lend = (lv.syncedLyrics[del._lineIndex] || {}).endTimestamp
                                            return lend > _wStart ? lend : _wStart + 400
                                        }
                                        readonly property real _dur: Math.max(0, _wEnd - _wStart)
                                        // 80 ms floor on the denominator smooths very
                                        // short words so the clip sweep does not jump.
                                        readonly property real _fracRaw: {
                                            // Plateau pasts: constant 1
                                            // without the word clock (see
                                            // the primary copy).
                                            if (del._plateau && !del._isSounding) return 1
                                            return _dur <= 0
                                                ? (lv._wordPosMs >= _wStart ? 1 : 0)
                                                : Math.max(0, Math.min(1, (lv._wordPosMs - _wStart) / _dur))
                                        }
                                        readonly property real _frac: 1 - Math.pow(1 - _fracRaw, 1.5)
                                        // Hyphen ownership (see the primary
                                        // copy): trailing "-" paints with
                                        // the next syllable, not this clip.
                                        readonly property bool _endsHyphen: /-\s*$/.test(_word && _word.text ? _word.text : "")
                                        readonly property var _nextLeadWord: _gi + 1 < del._leadWords.length ? del._leadWords[_gi + 1] : null
                                        readonly property bool _hyphenSplit: _endsHyphen && _nextLeadWord !== null
                                        readonly property real _hyphenW: _hyphenSplit
                                            ? lv.lineFontMetrics.advanceWidth("-") * _wordFontSize / Math.max(1, lv.baseFontSize) : 0
                                        readonly property real _nextFrac: {
                                            if (!_hyphenSplit) return 0
                                            if (del._plateau && !del._isSounding) return 1
                                            var nw = _nextLeadWord
                                            var ns = nw.start || 0
                                            var ne = 0
                                            if (nw.end !== undefined && nw.end !== null && nw.end > ns) {
                                                ne = nw.end
                                            } else {
                                                var afterWord = del._leadWords[_gi + 2]
                                                if (afterWord) {
                                                    ne = afterWord.start
                                                } else {
                                                    var lendN = (lv.syncedLyrics[del._lineIndex] || {}).endTimestamp
                                                    ne = lendN > ns ? lendN : ns + 400
                                                }
                                            }
                                            var nd = ne - ns
                                            var rNext = nd <= 0
                                                ? (lv._wordPosMs >= ns ? 1 : 0)
                                                : Math.max(0, Math.min(1, (lv._wordPosMs - ns) / nd))
                                            return 1 - Math.pow(1 - rNext, 1.5)
                                        }
                                        readonly property bool _isLastWord: {
                                            var ws2 = del._leadWords
                                            return _gi + 1 >= ws2.length
                                        }
                                        readonly property bool _softEdgeEffective: lv.softEdge

                                        // Backing words were extracted from this Flow
                                        // into the bgFlow subline (del._leadWords /
                                        // del._bgWords), so lead words here are never
                                        // bg; the flag stays for the shared styling
                                        // bindings below.
                                        readonly property bool _isBgWord: _word ? _word.isBg === true : false
                                        // Dif.6 glued word: the parser marked a span
                                        // boundary with no text between spans
                                        // (joinedNext), or this text itself ends in
                                        // "-" (word continues in the next token).
                                        // Either way no space advance follows it.
                                        readonly property bool _joinedNext: {
                                            if (!_word) return false
                                            if (_word.joinedNext === true) return true
                                            var wt2 = _word.text ? _word.text : ""
                                            return /-\s*$/.test(wt2)
                                        }

                                        // Syllable group: TTML splits long
                                        // words into syllable tokens glued
                                        // by joinedNext / a trailing "-".
                                        // The scale is computed
                                        // per GROUP (below), so every
                                        // syllable of a word shares one
                                        // scale at every instant instead
                                        // of pulsing per syllable. Two
                                        // neighbouring tokens are glued
                                        // when the earlier one carries
                                        // joinedNext or its raw text ends
                                        // in "-" (the _joinedNext rule).
                                        readonly property int _grpFirst: {
                                            var ws = del._leadWords
                                            var f = _gi
                                            var pv, pt
                                            while (f > 0) {
                                                pv = ws[f - 1]
                                                pt = pv && pv.text ? pv.text : ""
                                                if (!(pv && (pv.joinedNext === true || /-\s*$/.test(pt))))
                                                    break
                                                f--
                                            }
                                            return f
                                        }
                                        readonly property int _grpLast: {
                                            var ws = del._leadWords
                                            var l = _gi
                                            var cur, ct
                                            while (l + 1 < ws.length) {
                                                cur = ws[l]
                                                ct = cur && cur.text ? cur.text : ""
                                                if (!(cur && (cur.joinedNext === true || /-\s*$/.test(ct))))
                                                    break
                                                l++
                                            }
                                            return l
                                        }
                                        readonly property real _grpStart: {
                                            var gw = del._leadWords[_grpFirst]
                                            return gw ? gw.start : _wStart
                                        }
                                        // Group end: _wEnd's fallback
                                        // chain applied to the group's
                                        // last token.
                                        readonly property real _grpEnd: {
                                            var ws = del._leadWords
                                            var last = ws[_grpLast]
                                            if (!last) return _grpStart
                                            var ls = last.start || 0
                                            if (last.end !== undefined && last.end !== null
                                                    && last.end > ls)
                                                return last.end
                                            if (_grpLast + 1 < ws.length) return ws[_grpLast + 1].start
                                            var lend = (lv.syncedLyrics[del._lineIndex] || {}).endTimestamp
                                            return lend > ls ? lend : ls + 400
                                        }
                                        readonly property real _grpDur: Math.max(0, _grpEnd - _grpStart)
                                        readonly property int _wordFontSize: _isBgWord
                                            ? Math.round(lv.baseFontSize * 0.82)
                                            : del._fontSizeEff

                                        // Smooth independent rise-and-fall wave per word:
                                        // runs its full arc up to 4 lines back so even
                                        // fast-paced songs never snap a landing word down.
                                        readonly property real _floatEase: {
                                            if (!lv.wordEmphasisEnabled || del._dist <= -5) return 0
                                            // Saturated shortcut without reading the clock:
                                            // a plateau-past word whose whole fall window
                                            // ends before the current line's activation.
                                            if (del._dist <= -2) {
                                                var curTsF = (lv._currentIndex >= 0
                                                    && lv.syncedLyrics[lv._currentIndex])
                                                    ? lv.syncedLyrics[lv._currentIndex].timestamp : 0
                                                if (_wEnd + 950 <= curTsF - lv.lineAdvanceMs) return 0
                                            }
                                            var t = lv._wordPosMs
                                            var fallMs = 950
                                            if (t < _wStart || t >= _wEnd + fallMs) return 0
                                            var riseDenom = Math.max(_dur, 620)
                                            if (t < _wEnd) {
                                                var fx = Math.max(0, Math.min(1, (t - _wStart) / riseDenom))
                                                var s = fx * fx * (3 - 2 * fx)
                                                return 0.5 * (1 - Math.cos(Math.PI * s))
                                            }
                                            var fxEnd = Math.max(0, Math.min(1, _dur / riseDenom))
                                            var sEnd = fxEnd * fxEnd * (3 - 2 * fxEnd)
                                            var peak = 0.5 * (1 - Math.cos(Math.PI * sEnd))
                                            var d = Math.max(0, Math.min(1, (t - _wEnd) / fallMs))
                                            var ds = d * d * (3 - 2 * d)
                                            var cosTail = 0.5 * (1 + Math.cos(Math.PI * ds))
                                            return peak * (cosTail * 0.65 + (1 - d) * (1 - d) * (1 - d) * 0.35)
                                        }
                                        readonly property real _floatY: -0.115 * lv.baseFontSize * _floatEase
                                            * del._densityFloatK * (_isBgWord ? 1.45 : 1.0)
                                            * (_dur > 750 ? 1.16 : 1.0)

                                        // Scale (persistent plateau + smooth sustained optical
                                        // swell without blur halo FBOs — crisp typography at
                                        // every size and angle).
                                        readonly property real _scaleBaseExp: 1 - Math.exp(-Math.max(_grpDur, 1) / 900)
                                        readonly property real _scaleWord: {
                                            if (del._plateau && !del._isSounding)
                                                return 1 + 0.042 * _scaleBaseExp
                                            var t = lv._wordPosMs
                                            if (t < _grpStart) return 1.0
                                            var du = Math.max(_grpDur, 1)
                                            var local = Math.min(1, (t - _grpStart) / du)
                                            var inv = 1 - local
                                            var shape = 1 - inv * inv
                                            return 1 + 0.042 * _scaleBaseExp * shape
                                        }

                                        // Defensive trailing-space advance (see
                                        // _needsSpaceAdvance on del): only between
                                        // words, never after the last one, and never
                                        // after a glued word (Dif.6, _joinedNext).
                                        width: baseWordText2.implicitWidth
                                            + ((_isLastWord || modelData.rowLast || !del._needsSpaceAdvance || _joinedNext) ? 0 : del._spaceAdvanceEff)
                                        height: baseWordText2.implicitHeight

                                        // Float/scale live on wordInner, never on wordItem:
                                        // the Flow owns wordItem's x/y, so emitting the
                                        // transform from there would fight the layout.
                                        // No Behavior on wordInner.scale: _scaleWord is a
                                        // continuous binding on _wordPosMs (updated every
                                        // frame), and a 150 ms Behavior would lag it and
                                        // double-smooth the swell shape. The line bg keeps
                                        // its own scale Behavior.
                                        Item {
                                            id: wordInner2
                                            x: 0
                                            // Optical swell on sustained words (> 850 ms),
                                            // crisp SDF vector transform — zero blur FBO, zero reflow.
                                            readonly property real _sustainedSwell: {
                                                if (!lv.wordEmphasisEnabled || _dur <= 850 || del._dist <= -5)
                                                    return 0
                                                if (del._dist <= -2) {
                                                    var curTsS = (lv._currentIndex >= 0
                                                        && lv.syncedLyrics[lv._currentIndex])
                                                        ? lv.syncedLyrics[lv._currentIndex].timestamp : 0
                                                    if (_wEnd + 480 <= curTsS - lv.lineAdvanceMs) return 0
                                                }
                                                var t = lv._wordPosMs
                                                var tail = 480
                                                if (t < _wStart || t >= _wEnd + tail) return 0
                                                var amp = _dur > 1600 ? 0.056 : 0.036
                                                if (t < _wEnd) {
                                                    var p = Math.max(0, Math.min(1, (t - _wStart) / Math.max(1, _dur)))
                                                    var ps = p * p * (3 - 2 * p)
                                                    return Math.min(amp, Math.sin(ps * Math.PI * 0.5) * amp)
                                                }
                                                var r = Math.max(0, Math.min(1, (t - _wEnd) / tail))
                                                var rs = r * r * (3 - 2 * r)
                                                return Math.max(0, amp * (1 - rs))
                                            }
                                            y: wordItem2._floatY + (wordItem2._isBgWord ? 0.08 * lv.baseFontSize : 0)
                                            width: wordItem2.width
                                            height: wordItem2.height
                                            scale: wordItem2._scaleWord + _sustainedSwell
                                            transformOrigin: Item.Center

                                            // Dim base layer: explicit QtRendering (SDF) + PreferNoHinting
                                            // eliminates stepped vertical glide and glyph distortion
                                            // during sustained-word scaling over long plasmashell sessions.
                                            Text {
                                                id: baseWordText2
                                                x: 0
                                                y: 0
                                                width: wordItem2.width
                                                text: wordItem2._word ? wordItem2._word.text : ""
                                                color: Qt.rgba(lv.colors.lyricsInk.r, lv.colors.lyricsInk.g,
                                                               lv.colors.lyricsInk.b,
                                                               lv.inactiveOpacity)
                                                renderType: Text.QtRendering
                                                font.hintingPreference: Font.PreferNoHinting
                                                font.pixelSize: wordItem2._wordFontSize
                                                font.weight: Font.Bold
                                                font.family: lv.fontFamily
                                                font.italic: wordItem2._isBgWord
                                                wrapMode: Text.NoWrap
                                            }

                                            // Soft-edge fringe: same glyphs at 0.50 alpha
                                            // (0.30 for bg words), clipped ahead of the
                                            // continuous sweep edge so the fill melts in.
                                            Item {
                                                id: softClip2
                                                visible: wordItem2._softEdgeEffective
                                                    && wordItem2._frac > 0 && wordItem2._frac < 1 && wordItem2._dur >= 250
                                                x: 0
                                                y: 0
                                                width: Math.min(wordItem2.width,
                                                    wordItem2._frac * wordItem2.width + Math.min(0.30 * wordItem2.height, 0.15 * wordItem2.width))
                                                height: wordItem2.height
                                                clip: true

                                                Text {
                                                    x: 0
                                                    y: 0
                                                    width: wordItem2.width
                                                    text: wordItem2._word ? wordItem2._word.text : ""
                                                    color: Qt.rgba(lv.colors.lyricsInk.r, lv.colors.lyricsInk.g,
                                                                   lv.colors.lyricsInk.b,
                                                                   wordItem2._isBgWord ? 0.30 : Math.max(0.42, lv.inactiveOpacity + 0.10))
                                                    renderType: Text.QtRendering
                                                    font.hintingPreference: Font.PreferNoHinting
                                                    font.pixelSize: wordItem2._wordFontSize
                                                    font.weight: Font.Bold
                                                    font.family: lv.fontFamily
                                                    font.italic: wordItem2._isBgWord
                                                    wrapMode: Text.NoWrap
                                                }
                                            }

                                            // Bright layer, smoothly clipped to the sung
                                            // fraction. The inner Text keeps the full word
                                            // width so glyphs stay put while the clip sweeps.
                                            Item {
                                                id: brightClip2
                                                x: 0
                                                y: 0
                                                width: wordItem2._hyphenSplit
                                                    ? wordItem2._frac * Math.max(0, baseWordText2.implicitWidth - wordItem2._hyphenW)
                                                    : wordItem2.width * wordItem2._frac
                                                height: wordItem2.height
                                                clip: true

                                                Text {
                                                    id: brightWordText2
                                                    x: 0
                                                    y: 0
                                                    width: wordItem2.width
                                                    text: wordItem2._word ? wordItem2._word.text : ""
                                                    color: wordItem2._isBgWord
                                                        ? Qt.rgba(lv.colors.lyricsInk.r, lv.colors.lyricsInk.g,
                                                                  lv.colors.lyricsInk.b, 0.55)
                                                        : lv.colors.lyricsInk
                                                    renderType: Text.QtRendering
                                                    font.hintingPreference: Font.PreferNoHinting
                                                    font.pixelSize: wordItem2._wordFontSize
                                                    font.weight: Font.Bold
                                                    font.family: lv.fontFamily
                                                    font.italic: wordItem2._isBgWord
                                                    wrapMode: Text.NoWrap
                                                }
                                            }

                                            // The hyphen itself (see the
                                            // primary copy): lights up with
                                            // the next syllable's fraction.
                                            Text {
                                                visible: wordItem2._hyphenSplit
                                                x: baseWordText2.implicitWidth - wordItem2._hyphenW
                                                y: 0
                                                width: wordItem2._hyphenW
                                                text: "-"
                                                opacity: wordItem2._nextFrac
                                                color: wordItem2._isBgWord
                                                    ? Qt.rgba(lv.colors.lyricsInk.r, lv.colors.lyricsInk.g,
                                                              lv.colors.lyricsInk.b, 0.55)
                                                    : lv.colors.lyricsInk
                                                renderType: Text.QtRendering
                                                font.hintingPreference: Font.PreferNoHinting
                                                font.pixelSize: wordItem2._wordFontSize
                                                font.weight: Font.Bold
                                                font.family: lv.fontFamily
                                                font.italic: wordItem2._isBgWord
                                                wrapMode: Text.NoWrap
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: { lv._resumeFollowNow(); lv.seekLyricTo(wordItem2._wStart * 1000) }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Secondary bg rows (Dif.9): same calculated-row rule
                // as karaokeRows, for the backing subline.
                Column {
                    id: bgRows
                    x: del._hPad
                    // Same per-branch anchor as bgFlow: after this
                    // branch's painted lead rows.
                    y: (del._bgStartsFirst ? bg._vPad : (bg._vPad + karaokeRows.implicitHeight + 3))
                        + Math.round((1 - del._bgRevealFrac) * 6)
                    width: del._availW
                    spacing: 0
                    opacity: 0.92 * del._bgRevealFrac
                    visible: del._karaokeVisibleEfectivo && del._hasBg
                        && del._bgRows.length > 0 && del._bgRevealFrac > 0.01

                    Repeater {
                        model: bgRows.visible ? del._bgRows : []

                        delegate: Item {
                            width: bgRows.width
                            height: secBgRow.implicitHeight

                            Row {
                                id: secBgRow
                                x: del._isCenterChorus
                                    ? Math.max(0, (bgRows.width - secBgRow.implicitWidth) / 2)
                                    : (del._isSecondary
                                        ? Math.max(0, bgRows.width - secBgRow.implicitWidth)
                                        : 0)
                                spacing: 0

                                Repeater {
                                    model: modelData.items

                                    delegate: Item {
                                        id: bgWordItem2

                                        readonly property var _word: modelData.word
                                        readonly property int _gi: modelData.gi
                                        readonly property string _cleanText: {
                                            var t = _word && _word.text ? _word.text : ""
                                            return t.trim().replace(/^[(\[]+/, "").replace(/[)\]]+[,.;:]?$/, "").trim()
                                        }
                                        readonly property real _wStart: _word ? _word.start : 0
                                        readonly property real _wEnd: {
                                            if (_word && _word.end !== undefined && _word.end !== null
                                                    && _word.end > _wStart)
                                                return _word.end
                                            var bws = del._bgWords
                                            if (_gi + 1 < bws.length) return bws[_gi + 1].start
                                            var lend2 = (lv.syncedLyrics[del._lineIndex] || {}).endTimestamp
                                            return lend2 > _wStart ? lend2 : _wStart + 400
                                        }
                                        readonly property real _fracRaw: {
                                            if (del._plateau && !del._isSounding) return 1
                                            return (_wEnd - _wStart) <= 0
                                                ? (lv._wordPosMs >= _wStart ? 1 : 0)
                                                : Math.max(0, Math.min(1, (lv._wordPosMs - _wStart) / (_wEnd - _wStart)))
                                        }
                                        readonly property real _frac: 1 - Math.pow(1 - _fracRaw, 1.5)
                                        readonly property bool _isLastBg: _gi + 1 >= del._bgWords.length
                                        // Dif.6, same rule as the lead flow: no
                                        // advance after a glued bg word (span
                                        // adjacency or text ending in "-").
                                        readonly property bool _joinedNext: {
                                            if (!_word) return false
                                            if (_word.joinedNext === true) return true
                                            var bt2 = _word.text ? _word.text : ""
                                            return /-\s*$/.test(bt2)
                                        }

                                        width: baseBgText2.implicitWidth
                                            + ((_isLastBg || modelData.rowLast || _joinedNext) ? 0 : del._bgSpaceAdvanceEff)
                                        height: baseBgText2.implicitHeight

                                        Text {
                                            id: baseBgText2
                                            x: 0
                                            y: 0
                                            width: bgWordItem2.width
                                            text: bgWordItem2._cleanText
                                            color: Qt.rgba(lv.colors.lyricsInk.r, lv.colors.lyricsInk.g,
                                                           lv.colors.lyricsInk.b, lv.inactiveOpacity)
                                            font.pixelSize: Math.round(lv.baseFontSize * 0.62)
                                            font.weight: Font.Bold
                                            font.family: lv.fontFamily
                                            font.italic: false
                                            renderType: Text.QtRendering
                                            font.hintingPreference: Font.PreferNoHinting
                                            wrapMode: Text.NoWrap
                                        }

                                        Item {
                                            x: 0
                                            y: 0
                                            width: bgWordItem2.width * bgWordItem2._frac
                                            height: bgWordItem2.height
                                            clip: true

                                            Text {
                                                x: 0
                                                y: 0
                                                width: bgWordItem2.width
                                                text: bgWordItem2._cleanText
                                                color: lv.colors.lyricsInk
                                                font.pixelSize: Math.round(lv.baseFontSize * 0.62)
                                                font.weight: Font.Bold
                                                font.family: lv.fontFamily
                                                font.italic: false
                                                wrapMode: Text.NoWrap
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: { lv._resumeFollowNow(); lv.seekLyricTo(bgWordItem2._wStart * 1000) }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

            }

            opacity: _targetOpacity
            Behavior on opacity { enabled: !lv._seekSnap; NumberAnimation { duration: lv._seekHoldActive ? 0 : 150; easing.type: Easing.OutCubic } }

            MouseArea {
                id: hoverArea
                anchors.fill: parent
                // Behind the line background so per-word click targets in the
                // karaoke flow receive their clicks first.
                z: -1
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    var ts = lv.syncedLyrics[index] ? lv.syncedLyrics[index].timestamp : 0
                    lv._resumeFollowNow()
                    lv.seekLyricTo(ts * 1000)
                }
            }
        }
    }

    // ── Progress hairline ───────────────────────────────────────────────
    // Bottom strip (rail + accent fill + section ticks) over the
    // ListView; only its bottom grip band (≥16 px) is interactive.
    // Scrubbing is preview-only while pressed (fill + time bubble
    // follow _scrubFrac); the seek fires exactly once on release,
    // never during the drag (I1). Shown only in synced state.
    Item {
        id: progressStrip
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.max(16, _hairH)
        visible: lv.lyricsState === 2 && lv.showProgressBar
        z: 6

        readonly property real _hairH: Math.round(Math.max(2, Math.min(4, lv.baseFontSize * 0.12)))
        property var _scrubFrac: null
        readonly property real _shownFrac: _scrubFrac !== null ? _scrubFrac
            : Math.max(0, Math.min(1, lv.progress01))
        readonly property bool _hovered: scrubMouse.containsMouse

        Item {
            id: hairVisual
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: progressStrip._hairH
            transform: Scale {
                yScale: progressStrip._hovered
                    ? 5 / progressStrip._hairH : 1
                origin.x: 0
                origin.y: progressStrip._hairH
                Behavior on yScale {
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                // Same rail pair as the MusicSlider (trackColor ×
                // trackOpacity): hosts pass colors.foreground at 0.20.
                color: Qt.rgba(lv.colors.foreground.r, lv.colors.foreground.g,
                               lv.colors.foreground.b, 0.20)
            }

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, progressStrip._shownFrac))
                height: parent.height
                radius: height / 2
                color: lv._hairAccent
            }
        }

        Repeater {
            model: lv.sectionTicksEnabled ? lv._sectionTicks : []

            Rectangle {
                x: Math.max(0, Math.min(progressStrip.width - 3,
                    progressStrip.width * (modelData / Math.max(1, lv.songDurationMs))))
                anchors.bottom: parent.bottom
                width: 3
                height: Math.round(progressStrip._hairH * 1.8)
                radius: height / 2
                color: Qt.rgba(lv._hairAccent.r, lv._hairAccent.g, lv._hairAccent.b, 0.5)
            }
        }

        Rectangle {
            id: scrubBubble
            visible: progressStrip._scrubFrac !== null
            // Clamped into range even when the bubble is wider than
            // the strip (upper bound goes negative → x rests at 0).
            x: Math.max(0, Math.min(
                progressStrip.width * (progressStrip._scrubFrac !== null ? progressStrip._scrubFrac : 0)
                - width / 2, progressStrip.width - width))
            anchors.bottom: parent.bottom
            anchors.bottomMargin: progressStrip._hairH + 6
            width: scrubBubbleLabel.implicitWidth + Math.round(lv.baseFontSize * 0.9)
            height: Math.round(Math.max(9, Math.round(lv.baseFontSize * 0.55)) * 1.6)
            radius: height / 2
            // Lyrics-mode active look: sampled-accent fill + pure-color
            // ring + onSampledAccent text (same family as the lyrics
            // button while active). Without a sample: translucent card
            // fill + pale meta-accent ring as before.
            readonly property bool _sampled: lv.hasSampledAccent && lv.ringAccentColor.a > 0
            // Translucent accent tint while sampled (never solid).
            color: _sampled
                ? Qt.rgba(lv.ringAccentColor.r, lv.ringAccentColor.g,
                          lv.ringAccentColor.b, 0.38)
                : Qt.rgba(lv.colors.cardBackground.r, lv.colors.cardBackground.g,
                          lv.colors.cardBackground.b, lv.colors.cardBackgroundOpacity)
            border.width: lv.ringEnabled && (_sampled || lv._ringAccentReady)
                ? Math.max(1.5, Math.min(2.5, Math.round(height * 0.075))) : 0
            border.color: _sampled
                ? Qt.rgba(lv.ringAccentColor.r, lv.ringAccentColor.g,
                          lv.ringAccentColor.b, 0.95)
                : Qt.rgba(
                lv._hairAccent.r + (1 - lv._hairAccent.r) * 0.65,
                lv._hairAccent.g + (1 - lv._hairAccent.g) * 0.65,
                lv._hairAccent.b + (1 - lv._hairAccent.b) * 0.65, 0.95)

            Rectangle {
                anchors.fill: parent
                anchors.margins: parent.border.width
                radius: height / 2
                visible: parent.border.width > 0
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.35) }
                    GradientStop { position: 0.22; color: Qt.rgba(1, 1, 1, 0.10) }
                    GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0) }
                }
            }

            Text {
                id: scrubBubbleLabel
                anchors.centerIn: parent
                text: lv.formatTime((progressStrip._scrubFrac !== null ? progressStrip._scrubFrac : 0)
                    * lv.songDurationMs * 1000)
                color: scrubBubble._sampled ? lv.colors.onSampledAccent
                       : lv.colors.lyricsForeground
                font.pixelSize: Math.max(9, Math.round(lv.baseFontSize * 0.55))
                font.family: lv.fontFamily
                font.features: ({ "tnum": true })
            }
        }

        MouseArea {
            id: scrubMouse
            anchors.fill: parent
            enabled: lv.scrubEnabled && lv.songDurationMs > 0
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onPressed: function(mouse) {
                progressStrip._scrubFrac = Math.max(0, Math.min(1, mouse.x / width))
            }
            onPositionChanged: function(mouse) {
                if (pressed)
                    progressStrip._scrubFrac = Math.max(0, Math.min(1, mouse.x / width))
            }
            onReleased: {
                if (progressStrip._scrubFrac !== null && lv.songDurationMs > 0) {
                    lv._resumeFollowNow()
                    lv.seekTo(progressStrip._scrubFrac * lv.songDurationMs * 1000)
                }
                progressStrip._scrubFrac = null
            }
            onCanceled: {
                progressStrip._scrubFrac = null
            }
        }
    }

    // ── Resume-following button ─────────────────────────────────────────
    // Shown only while auto-follow is suspended after a manual scroll.
    // A small circle in the right-hand column under the host's lyrics
    // button, ALWAYS dressed like the lyrics button in NORMAL mode
    // (translucent card fill, pale near-white ring + sheen, white
    // glyph — never the accent-tinted active look), carrying just a
    // minimalist arrow (↑ when the active line sits above the viewport
    // centre, ↓ otherwise — the existing _arrowUp logic; y animates
    // 180 ms when it flips). Hover expands it leftward into a pill
    // labelled "Resume following". Clicking anywhere resumes following.
    Item {
        id: followBtn
        clip: true
        readonly property bool _shown: lv.lyricsState === 2
            && lv.syncedLyrics.length > 0 && lv._followSuspended
        readonly property bool _expanded: _shown && followMouse.containsMouse
        readonly property real _d: Math.max(26, Math.round(lv.baseFontSize * 1.55))
        readonly property real _padX: Math.round(lv.baseFontSize * 0.55)
        readonly property real _gap: Math.round(lv.baseFontSize * 0.35)
        readonly property int _txtPx: Math.max(10, Math.round(lv.baseFontSize * 0.8))
        // Normal-mode look, always: translucent card fill, neutral
        // pale near-white ring (foreground tint, never the cover
        // color) and a white glyph — the lyrics button's resting
        // identity, regardless of playback state.
        readonly property color _followInk: lv.colors.onSampledAccent
        readonly property real _labelW: followLabelMetrics.advanceWidth
        readonly property real _expandedW: Math.min(
            _padX + _labelW + _gap + _d, Math.max(_d, lv.width * 0.8))

        x: lv.width - width - Math.round(lv.baseFontSize * 0.45)
        y: lv._arrowUp ? Math.round(lv.baseFontSize * 0.6)
            : lv.height - height - Math.round(lv.baseFontSize * 0.6)
              - progressStrip.height - 6
        Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        width: _expanded ? _expandedW : _d
        height: _d
        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        z: 10
        visible: _shown || opacity > 0.02
        opacity: _shown ? 1 : 0
        scale: _shown ? 1.0 : 0.85
        transformOrigin: Item.Center
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        TextMetrics {
            id: followLabelMetrics
            font.family: lv.fontFamily
            font.pixelSize: followBtn._txtPx
            font.weight: Font.DemiBold
            text: i18n("Resume following")
        }

        Rectangle {
            id: followBg
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(lv.colors.cardBackground.r, lv.colors.cardBackground.g,
                           lv.colors.cardBackground.b,
                           followMouse.pressed ? 0.5
                           : followMouse.containsMouse ? 0.42 : 0.30)
            border.width: lv.ringEnabled
                ? Math.max(1.5, Math.min(2.5, Math.round(height * 0.075))) : 0
            border.color: Qt.rgba(lv.colors.foreground.r + (1 - lv.colors.foreground.r) * 0.65,
                                  lv.colors.foreground.g + (1 - lv.colors.foreground.g) * 0.65,
                                  lv.colors.foreground.b + (1 - lv.colors.foreground.b) * 0.65, 0.45)
            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                anchors.margins: parent.border.width
                radius: height / 2
                visible: parent.border.width > 0
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.35) }
                    GradientStop { position: 0.22; color: Qt.rgba(1, 1, 1, 0.10) }
                    GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0) }
                }
            }

            // Bottom inner shade (slab depth, opposite the top sheen).
            Rectangle {
                anchors.fill: parent
                anchors.margins: parent.border.width
                radius: height / 2
                visible: parent.border.width > 0
                gradient: Gradient {
                    GradientStop { position: 0.62; color: Qt.rgba(0, 0, 0, 0) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.14) }
                }
            }
        }

        // Expanded label (fades in on hover; clipped by the root while
        // the pill grows leftward).
        Text {
            anchors.right: followArrow.left
            anchors.rightMargin: followBtn._gap
            anchors.verticalCenter: parent.verticalCenter
            text: i18n("Resume following")
            textFormat: Text.PlainText
            maximumLineCount: 1
            color: followBtn._followInk
            font.pixelSize: followBtn._txtPx
            font.weight: Font.DemiBold
            font.family: lv.fontFamily
            opacity: followBtn._expanded ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }

        Text {
            id: followArrow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: followBtn._d
            horizontalAlignment: Text.AlignHCenter
            text: "↓"
            rotation: lv._arrowUp ? 180 : 0
            transformOrigin: Item.Center
            Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            color: followBtn._followInk
            font.pixelSize: Math.max(10, Math.round(followBtn._d * 0.52))
            font.weight: Font.DemiBold
            font.family: lv.fontFamily
        }

        MouseArea {
            id: followMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: lv._resumeFollowNow()
        }
    }

    // ── Per-side active vocal tracking (simultaneous agents + short breath bridge) ───
    // Computes active sounding lines independently for left and right sides
    // so overlapping duet lines (e.g. v1 still singing when v2 enters) keep
    // BOTH side bars alive simultaneously instead of cutting off agent 1.
    function _lineVoiceKind(line) {
        if (!line) return "none"
        var ag = line.agent ? line.agent : ""
        if (ag === "v1000" || ag === "v2000") return "both"
        if (line.sample === true) return "right"
        if (ag !== "" && ag !== lv._primaryAgent) return "right"
        return "left"
    }

    // Independent side voice rails: left primary vocal, right secondary/
    // sample vocal, each a persistent capsule attached to its own line.
    // Joint choruses (v1000/v2000) light BOTH side rails, matching the
    // classic duet look. Short breaths keep each rail alive (no close/open
    // blink) and both rails simply scroll with their lines; no cross-lane
    // morph travel.
    readonly property bool _voiceBarsActive: lv.voiceBarsEnabled !== false
        && (lv._hasMultiVoice || lv.voiceBarsSolo === true)

    // Short same-voice breath bridge: when a lane has no sounding line but
    // the previous line of that same voice ended recently and the next one
    // starts soon, keep the bar alive on the previous line so it scrolls with
    // the lyrics instead of closing/reopening (blinking).
    function _voiceSideMatches(kind, side) {
        return kind === "both" || kind === side
    }

    function _voiceBridgeSide(res, side, t, curIdx) {
        var have = (side === "left") ? res.leftIdx : res.rightIdx
        if (have >= 0) return
        var lo = Math.max(0, curIdx - 12)
        var hi = Math.min(syncedLyrics.length - 1, curIdx + 12)
        var prevIdx = -1, prevEnd = -1
        var nextIdx = -1, nextStart = 0
        for (var bi = lo; bi <= hi; bi++) {
            var bl = syncedLyrics[bi]
            if (!bl || !bl.text) continue
            var bkind = lv._lineVoiceKind(bl)
            if (!lv._voiceSideMatches(bkind, side)) continue
            var bs = bl.timestamp || 0
            var be = bl.endTimestamp || 0
            if (be > bs && be <= t && (prevIdx < 0 || be > prevEnd)) {
                prevIdx = bi
                prevEnd = be
            }
            if (bs > t && (nextIdx < 0 || bs < nextStart)) {
                nextIdx = bi
                nextStart = bs
            }
        }
        if (prevIdx >= 0 && nextIdx >= 0
                && (t - prevEnd) <= lv.voiceBridgeMs
                && (nextStart - t) <= lv.voiceBridgeMs) {
            if (side === "left")
                res.leftIdx = prevIdx
            else
                res.rightIdx = prevIdx
        } else if (prevIdx >= 0 && prevIdx === syncedLyrics.length - 1
                && (t - prevEnd) <= lv.voiceBridgeLastMs) {
            // Last verse: no next line exists, so the normal bridge can
            // never engage. Keep the bar on the final line for the
            // dedicated last-verse bridge window after it ends.
            if (side === "left")
                res.leftIdx = prevIdx
            else
                res.rightIdx = prevIdx
        }
    }

    readonly property var _voiceActiveState: {
        var res = { leftIdx: -1, rightIdx: -1,
                    leftSounding: false, rightSounding: false }
        if (!lv._voiceBarsActive || lyricsState !== 2 || syncedLyrics.length === 0)
            return res
        var t = lv._wordPosMs
        var curIdx = lv._currentIndex
        // Scan a bounded window around _currentIndex for any overlapping lines
        // still sounding at instant t (covers TTML/Lastwave duets & ad-libs).
        var scanLo = Math.max(0, curIdx >= 0 ? curIdx - 10 : 0)
        var scanHi = Math.min(syncedLyrics.length - 1, curIdx >= 0 ? curIdx + 6 : 6)
        for (var i = scanLo; i <= scanHi; i++) {
            var ln = syncedLyrics[i]
            if (!ln || !ln.text) continue
            var ls = ln.timestamp || 0
            var le = ln.endTimestamp || 0
            if (le <= ls) continue
            // Match current lookahead window for the active line so the bar
            // opens in lockstep with the lyric scroll advance.
            var startGate = (i === curIdx) ? (ls - lv.lineAdvanceMs) : ls
            if (t >= startGate && t < le) {
                var kind = lv._lineVoiceKind(ln)
                if (kind === "both") {
                    res.leftIdx = i
                    res.rightIdx = i
                    res.leftSounding = true
                    res.rightSounding = true
                } else if (kind === "right") {
                    res.rightIdx = i
                    res.rightSounding = true
                } else {
                    res.leftIdx = i
                    res.leftSounding = true
                }
            }
        }
        // Fallback between lines when no explicit overlap is sounding:
        // follow _currentIndex smoothly so the bar persists cleanly during
        // brief breaths between consecutive lines of the same vocalist.
        if (!res.leftSounding && !res.rightSounding && curIdx >= 0 && curIdx < syncedLyrics.length) {
            var curLn = syncedLyrics[curIdx]
            if (curLn && curLn.text) {
                // Never hold the bar through the outro/end card once the
                // last line has finished plus its last-verse bridge
                // window (voiceBridgeLastMs) has elapsed.
                if (curIdx === syncedLyrics.length - 1) {
                    var endMs = curLn.endTimestamp || 0
                    if (endMs <= 0 && curLn.words && curLn.words.length > 0) {
                        for (var we = 0; we < curLn.words.length; we++) {
                            if (curLn.words[we].end > endMs)
                                endMs = curLn.words[we].end
                        }
                    }
                    if (endMs <= 0 && lv.songDurationMs > 0)
                        endMs = lv.songDurationMs
                    if (endMs > 0 && t >= endMs + Math.max(0, lv.voiceBridgeLastMs))
                        return res
                }
                var ck = lv._lineVoiceKind(curLn)
                if (ck === "both") {
                    res.leftIdx = curIdx
                    res.rightIdx = curIdx
                } else if (ck === "right") {
                    res.rightIdx = curIdx
                } else {
                    res.leftIdx = curIdx
                }
            }
        }
        // Per-side short-gap bridge (see voiceBridgeMs). Keeps the previous
        // line's bar anchored while an interjected other-voice line scrolls,
        // instead of closing the lane for a brief breath.
        if ((lv.voiceBridgeMs > 0 || lv.voiceBridgeLastMs > 0) && curIdx >= 0) {
            lv._voiceBridgeSide(res, "left", t, curIdx)
            lv._voiceBridgeSide(res, "right", t, curIdx)
        }
        return res
    }

    readonly property int _voiceLeftIdx: _voiceActiveState.leftIdx
    readonly property int _voiceRightIdx: _voiceActiveState.rightIdx
    // itemAtIndex() is not reactive: delegates are created asynchronously
    // and recycled by the ListView. Each delegate bumps _lyricsItemsEpoch on
    // creation/destruction so these lookups re-run when items appear or go.
    property int _lyricsItemsEpoch: 0
    readonly property var _voiceLeftItem: {
        lv._lyricsItemsEpoch
        return (_voiceLeftIdx >= 0 && lyricsState === 2)
            ? lyricsList.itemAtIndex(_voiceLeftIdx) : null
    }
    readonly property var _voiceRightItem: {
        lv._lyricsItemsEpoch
        return (_voiceRightIdx >= 0 && lyricsState === 2)
            ? lyricsList.itemAtIndex(_voiceRightIdx) : null
    }
    readonly property real _voicePadV: Math.round(lv.baseFontSize * 0.45)
    readonly property real _voicePadH: Math.round(lv.baseFontSize * 0.6)
    readonly property real _voiceLeftX: Math.round(lv._voicePadH * 0.25)
    readonly property real _voiceRightX: lv.width - Math.round(lv._voicePadH * 0.45) - lv.voiceBarWidth
    readonly property real _voiceLeftContentY: _voiceLeftItem ? (_voiceLeftItem.y + _voicePadV) : 0
    readonly property real _voiceLeftLiveY: _voiceLeftItem
        ? (_voiceLeftItem.y - lyricsList.contentY + lyricsList.y + _voicePadV) : 0
    readonly property real _voiceLeftH: _voiceLeftItem
        ? Math.max(12, _voiceLeftItem.height - _voicePadV * 2) : 0
    readonly property real _voiceRightContentY: _voiceRightItem ? (_voiceRightItem.y + _voicePadV) : 0
    readonly property real _voiceRightLiveY: _voiceRightItem
        ? (_voiceRightItem.y - lyricsList.contentY + lyricsList.y + _voicePadV) : 0
    readonly property real _voiceRightH: _voiceRightItem
        ? Math.max(12, _voiceRightItem.height - _voicePadV * 2) : 0
    readonly property bool _voiceLeftInView: !!_voiceLeftItem
        && (!lv._isUserScrolling || ((_voiceLeftLiveY + _voiceLeftH > 0) && (_voiceLeftLiveY < lv.height)))
    readonly property bool _voiceRightInView: !!_voiceRightItem
        && (!lv._isUserScrolling || ((_voiceRightLiveY + _voiceRightH > 0) && (_voiceRightLiveY < lv.height)))
    readonly property bool _voiceInterludeOff: lv._dotsOverlayActive || lv._emptyInterludeEnv > 0.05 || lv._inInterlude
    readonly property bool _voiceLeftWanted: _voiceBarsActive && _voiceLeftInView
        && !_voiceInterludeOff && _voiceLeftIdx >= 0
    readonly property bool _voiceRightWanted: _voiceBarsActive && _voiceRightInView
        && !_voiceInterludeOff && _voiceRightIdx >= 0

    function _syncVoiceIndicators() {
        voiceBarLeft.sync()
        voiceBarRight.sync()
    }

    // Independent persistent side bars operating directly in lyricsList
    // CONTENT coordinates. `_contentY` is intentionally NOT Behavior-smoothed:
    // it must stay attached to the delegate while the ListView scrolls, so
    // same-voice line changes just scroll with the lyrics (no drag across
    // the viewport). Only the height stretches smoothly with wrap/bg rows.
    component VoiceAgentBar: Rectangle {
        id: bar
        property bool wanted: false
        property real liveContentY: 0
        property real liveH: 20

        property bool _canScroll: false
        property bool _isOpen: false
        property real _contentY: 0
        property real _contentH: 20
        property real _openProg: 0
        // Bars disappear entirely while the user browses manually
        // (scrolling / follow suspended): they are playback indicators,
        // and leaving them parked on their line mid-browse reads as a
        // bug ("the bar appeared where I scrolled to"). The bar state
        // (_openProg) is untouched and simply fades back on resume.
        property real _browseFade: (lv._followSuspended || lv._isUserScrolling) ? 0 : 1
        Behavior on _browseFade { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        // Continuity hand-off: when the lane's anchor line changes during a
        // scroll step, glide the visible bar from its old screen Y to the
        // new line's resting slot with the exact scroll duration/easing.
        // Same-slot adjacent lines therefore keep the rail steady while the
        // text scrolls underneath; a bridged gap moves smoothly instead of
        // teleporting down to the incoming line.
        property bool _yHandoff: false
        property real _handoffY: 0
        // Far reanchor (lane's next line is several pitches away, e.g. the
        // other voice sang in between): shrink out on the old line and grow
        // back attached to the new line instead of teleporting across the
        // viewport or sweeping across the other lane's lines.
        property bool _reanchoring: false
        property real _pendingY: 0
        property real _pendingH: 20

        // Per-bar draw direction: the left bar always draws top-down;
        // the right bar only in alternative mode (voiceDrawOn).
        property bool isLeftBar: false
        readonly property bool _drawsFromTop: isLeftBar || lv.voiceDrawOn
        // Top-anchored bars also CLOSE top-to-bottom: while a close or a
        // far-reanchor shrink runs, the anchor is the bottom edge, so
        // the top edge descends until the bar disappears. At
        // _openProg == 1 both anchors coincide (full height), so the
        // switch has no jump. Center-mode bars keep the center anchor.
        readonly property bool _closingBottomAnchored: _drawsFromTop
            && (closeAnim.running || reanchorOutAnim.running)
        readonly property real _viewTopY: _contentY - lyricsList.contentY + lyricsList.y

        width: lv.voiceBarWidth
        radius: width / 2
        readonly property real _rawViewY: _closingBottomAnchored
            ? _viewTopY + (_contentH - height)
            : _viewTopY + (_drawsFromTop ? 0 : (_contentH - height) / 2)
        opacity: 0.86 * Math.min(1, _openProg * 1.15) * _browseFade
        visible: _openProg > 0.005
        height: width + Math.max(0, _contentH - width) * _openProg
        y: _yHandoff
            ? _handoffY
            : ((!_isOpen && closeAnim.running && !lv._isUserScrolling)
                ? Math.max(lv._voicePadV, Math.min(Math.max(lv._voicePadV, lv.height - height - lv._voicePadV), _rawViewY))
                : _rawViewY)

        NumberAnimation {
            id: openAnim
            target: bar
            property: "_openProg"
            to: 1
            duration: lv._voiceOpenDur
            easing.type: Easing.OutBack
            easing.overshoot: 1.1
        }
        NumberAnimation {
            id: closeAnim
            target: bar
            property: "_openProg"
            to: 0
            duration: lv._voiceCloseDur
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            id: reanchorOutAnim
            target: bar
            property: "_openProg"
            to: 0
            duration: lv._voiceReanchorOutDur
            easing.type: Easing.InOutCubic
            onFinished: {
                if (!bar._reanchoring) return
                bar._canScroll = false
                bar._contentY = bar._pendingY
                bar._contentH = bar._pendingH
                bar._canScroll = true
                bar._isOpen = true
                reanchorInAnim.from = bar._openProg
                reanchorInAnim.to = 1
                reanchorInAnim.start()
            }
        }
        NumberAnimation {
            id: reanchorInAnim
            target: bar
            property: "_openProg"
            to: 1
            duration: lv._voiceReanchorInDur
            easing.type: Easing.OutCubic
            onFinished: {
                if (!bar._reanchoring) return
                bar._reanchoring = false
                lv._scheduleVoiceSync()
            }
        }
        NumberAnimation {
            id: handoffAnim
            target: bar
            property: "_handoffY"
            duration: Math.max(80, lv._nextScrollDuration)
            easing.type: Easing.OutCubic
            onFinished: {
                if (!bar._yHandoff) return
                bar._yHandoff = false
            }
        }
        Behavior on _contentH {
            enabled: bar._canScroll && !lv._isUserScrolling && !lv._seekSnap
            NumberAnimation { duration: Math.max(120, lv._nextScrollDuration); easing.type: Easing.OutCubic }
        }

        Timer {
            id: closeGraceTimer
            interval: 300
            repeat: false
            onTriggered: {
                if (!bar.wanted && bar._isOpen) {
                    openAnim.stop()
                    closeAnim.stop()
                    handoffAnim.stop()
                    bar._yHandoff = false
                    bar._canScroll = false
                    bar._isOpen = false
                    closeAnim.from = bar._openProg
                    closeAnim.to = 0
                    closeAnim.start()
                }
            }
        }

        function _cancelHandoff() {
            handoffAnim.stop()
            _yHandoff = false
        }

        function _cancelReanchor() {
            reanchorOutAnim.stop()
            reanchorInAnim.stop()
            _reanchoring = false
        }

        function reset() {
            closeGraceTimer.stop()
            openAnim.stop()
            closeAnim.stop()
            _cancelReanchor()
            _cancelHandoff()
            _canScroll = false
            _isOpen = false
            _openProg = 0
            _contentY = 0
            _contentH = 20
        }

        function silentOff() {
            closeGraceTimer.stop()
            openAnim.stop()
            closeAnim.stop()
            _cancelReanchor()
            _cancelHandoff()
            _canScroll = false
            _isOpen = false
            _openProg = 0
        }

        function _applyWantedTarget(targetY, targetH) {
            if (_reanchoring) {
                _pendingY = targetY
                _pendingH = targetH
                return
            }
            if (Math.abs(targetY - _contentY) > 0.6) {
                var oldViewY = _yHandoff ? _handoffY : _rawViewY
                // Partially visible = any part of the painted bar on screen
                // (its top may be above the edge while most of it shows).
                var oldVisible = _openProg > 0.05
                    && oldViewY > -height && oldViewY < lv.height
                // Anchor changes animate whenever playback is running
                // normally — even when the content itself does not scroll
                // (first lines clamped at the top: _driveScroll snaps, so
                // gating on _scrollAnim.running made the bar teleport
                // while a seek/sync race sometimes let it glide).
                var animateOk = !lv._isUserScrolling && !lv._seekSnap
                var destContentY = _scrollAnim.running ? _scrollAnim.to : lyricsList.contentY
                if (animateOk && oldVisible
                        && Math.abs(targetY - _contentY) > lv.baseFontSize * 3.2) {
                    // Far reanchor: the lane's next line is several pitches
                    // away (the other voice sang in between). Gliding would
                    // sweep across those lines; teleporting blinks. Shrink
                    // out on the old line, then grow back attached to the
                    // new line as it scrolls in.
                    _cancelHandoff()
                    openAnim.stop()
                    closeAnim.stop()
                    closeGraceTimer.stop()
                    reanchorInAnim.stop()
                    _pendingY = targetY
                    _pendingH = targetH
                    _reanchoring = true
                    _canScroll = false
                    reanchorOutAnim.from = _openProg
                    reanchorOutAnim.to = 0
                    reanchorOutAnim.start()
                } else if (animateOk && oldVisible) {
                    var finalY = targetY - destContentY + lyricsList.y
                    handoffAnim.stop()
                    _contentY = targetY
                    _contentH = targetH
                    _handoffY = oldViewY
                    handoffAnim.from = oldViewY
                    handoffAnim.to = finalY
                    handoffAnim.duration = Math.max(80, _scrollAnim.running
                        ? lv._nextScrollDuration : lv.scrollDurationMs)
                    handoffAnim.easing.type = _scrollAnim.running
                        ? _scrollAnim.easing.type : Easing.OutCubic
                    _yHandoff = true
                    handoffAnim.start()
                } else {
                    _cancelHandoff()
                    _contentY = targetY
                    _contentH = targetH
                }
            } else {
                if (!_yHandoff)
                    _contentY = targetY
                _contentH = targetH
            }
        }

        function sync() {
            // Manual browsing (scrolling or follow suspended): never
            // (re)open or retarget the bar mid-scroll — an open bar
            // stays attached to its own line and simply scrolls with
            // the content (_rawViewY derives from list contentY), so
            // browsing past lines can never make it pop onto them.
            if (lv._followSuspended || lv._isUserScrolling) {
                closeGraceTimer.stop()
                return
            }
            if (_reanchoring && (lv._seekSnap || lv._isUserScrolling))
                _cancelReanchor()
            if (_yHandoff && !_scrollAnim.running && !handoffAnim.running)
                _yHandoff = false
            else if (_yHandoff && (lv._seekSnap || lv._isUserScrolling))
                _cancelHandoff()
            if (wanted) {
                closeAnim.stop()
                closeGraceTimer.stop()
                var targetY = liveContentY
                var targetH = Math.max(12, liveH)
                if (!_isOpen) {
                    closeAnim.stop()
                    openAnim.stop()
                    _cancelHandoff()
                    _canScroll = false
                    _contentY = targetY
                    _contentH = targetH
                    _canScroll = true
                    _isOpen = true
                    openAnim.from = _openProg
                    openAnim.to = 1
                    openAnim.start()
                } else if (_reanchoring) {
                    _pendingY = targetY
                    _pendingH = targetH
                } else {
                    _applyWantedTarget(targetY, targetH)
                }
            } else if (_isOpen) {
                _cancelReanchor()
                if (lv._voiceInterludeOff || lv._seekSnap) {
                    closeGraceTimer.stop()
                    openAnim.stop()
                    closeAnim.stop()
                    _cancelHandoff()
                    _canScroll = false
                    _isOpen = false
                    closeAnim.from = _openProg
                    closeAnim.to = 0
                    closeAnim.start()
                } else if (!closeGraceTimer.running) {
                    closeGraceTimer.interval = Math.max(220, Math.min(460, lv._nextScrollDuration + 60))
                    closeGraceTimer.start()
                }
            }
        }

        onLiveContentYChanged: {
            // Defer to the coalesced sync pass: the line-index change also
            // starts the ListView scroll animation, and the handoff needs
            // that scroll running so it can match its duration/easing.
            if (wanted && _isOpen && _canScroll)
                lv._scheduleVoiceSync()
        }
        onLiveHChanged: {
            if (wanted && _isOpen && _canScroll)
                _contentH = liveH
        }
    }

    property bool _voiceSyncQueued: false
    function _scheduleVoiceSync() {
        if (_voiceSyncQueued) return
        _voiceSyncQueued = true
        Qt.callLater(function() {
            lv._voiceSyncQueued = false
            lv._syncVoiceIndicators()
        })
    }

    on_VoiceLeftWantedChanged: _scheduleVoiceSync()
    on_VoiceRightWantedChanged: _scheduleVoiceSync()

    function _onVoiceLineChanged() {
        _scheduleVoiceSync()
    }
    on_IsUserScrollingChanged: {
        if (!lv._isUserScrolling)
            _scheduleVoiceSync()
    }

    VoiceAgentBar {
        id: voiceBarLeft
        isLeftBar: true
        x: lv._voiceLeftX
        color: lv._hairAccent
        wanted: lv._voiceLeftWanted
        liveContentY: lv._voiceLeftContentY
        liveH: lv._voiceLeftH
    }

    VoiceAgentBar {
        id: voiceBarRight
        x: lv._voiceRightX
        color: lv._voiceRightAccent
        wanted: lv._voiceRightWanted
        liveContentY: lv._voiceRightContentY
        liveH: lv._voiceRightH
    }

    // ── Instrumental interlude indicator ──────────────────────────────────
    // Shown while _wordPosMs is inside a precomputed gap whose active
    // timeline (_gapActMs: gap - enter hold - proportional exit tail) reaches
    // 700 ms, so all three dots get their sequential third before the
    // exit. Everything here is a pure binding on _wordPosMs via the
    // shared lv._dot* helpers — no animations, no timers: gScale
    // (_gapExitScale) multiplies each dot's diameter and the
    // centre-to-centre spacing directly (expansion, then implosion
    // toward the centre). Materialization (double
    // clock, see _gapMatEff) additionally scales the whole group
    // 0.70→1 about its centre, fades it in, and starts it
    // 0.40·_dotDiam low settling into the slot. Clicking the dots
    // skips to the next line:
    // the MouseArea only seeks on clicked (release), never on press.
    Item {
        id: interludeIndicator
        // Horizontally centred exactly (symmetric fixed slots in a Row
        // centred in this Item). Vertically centred in the active line's
        // slot (_dotsCenterY); this Item's height is the slot height
        // (_dotDiam), hence the -height/2 into y, plus the entry settle.
        readonly property real _hoverAlphaK: dotsMouse.containsMouse ? 1.1 : 1.0
        readonly property real _hoverScaleK: dotsMouse.pressed ? 0.97 : (dotsMouse.containsMouse ? 1.03 : 1.0)
        anchors.horizontalCenter: parent.horizontalCenter
        y: lv._dotsCenterY - height / 2
            + 0.40 * lv._dotDiam * (1 - lv._gapMatEff)
            + 0.35 * lv._dotDiam * lv._gapImplodeProg
        width: dotsRow.implicitWidth
        height: lv._dotDiam
        scale: lv._gapScaleMat * _hoverScaleK
        transformOrigin: Item.Center
        visible: lv._dotsOverlayActive

        Row {
            id: dotsRow
            anchors.centerIn: parent
            spacing: lv._dotSpacing * lv._gapExitScale - lv._dotDiam

            Repeater {
                model: 3
                Item {
                    id: overlayDotSlot
                    // Sequential thirds, no overlap: s_i over [_gapSeg]
                    // starting after the entry hold.
                    readonly property real _dotLocal: Math.max(0, Math.min(1,
                        (lv._gapElapsed - index * lv._gapSeg) / Math.max(1, lv._gapSeg)))
                    // Section C4: subtle staggered breathing wave on long interludes (> 12 s)
                    // once filled — pure function of _wordPosMs (stops instantly on pause).
                    readonly property real _longWave: (lv._gapIsLong && _dotLocal >= 1.0)
                        ? 0.5 + 0.5 * Math.sin(lv._wordPosMs * 0.0038 - index * 1.15) : 0
                    readonly property real _breathScale: (lv._gapIsLong && _dotLocal >= 1.0)
                        ? (1.0 + 0.075 * _longWave) : 1.0
                    readonly property real _breathAlpha: (lv._gapIsLong && _dotLocal >= 1.0)
                        ? (0.82 + 0.18 * _longWave) : 1.0
                    // Core geometry/alpha, shared by the sharp core
                    // Rectangle and its halo behind it.
                    readonly property real _coreW: lv._dotDiam * lv._dotScaleK(_dotLocal)
                        * lv._dotSquashX(_dotLocal) * lv._gapExitScale * _breathScale
                    readonly property real _coreH: lv._dotDiam * lv._dotScaleK(_dotLocal)
                        * lv._dotSquashY(_dotLocal) * lv._gapExitScale * _breathScale
                    readonly property real _coreX: (width - _coreW) / 2
                    readonly property real _coreY: (height - _coreH) / 2
                        + lv._dotBumpY(_dotLocal, lv._gapPeakFactor)
                        - 0.15 * lv._dotDiam * lv._gapImplodeProg
                    readonly property real _coreOpacity: Math.min(1, lv._dotAlphaK(_dotLocal)
                        * lv._gapGroupAlpha * lv._gapMatEff
                        * interludeIndicator._hoverAlphaK * _breathAlpha)
                        * lv._dotsFinalFade * lv._dotsEdgeFade
                    width: lv._dotDiam
                    height: lv._dotDiam

                    // Per-dot halo behind the core (see emptyDotHalo):
                    // fixed 1.5 x _dotDiam, centred on the core centre,
                    // blurred core disc at half the dot's alpha. The
                    // core below stays unlayered and sharp. No halo
                    // layer in Light.
                    Item {
                        id: overlayDotHalo
                        visible: lv._dotsOverlayActive && lv._dotsInViewport
                        width: lv._dotDiam * 1.5
                        height: lv._dotDiam * 1.5
                        x: overlayDotSlot._coreX + overlayDotSlot._coreW / 2 - width / 2
                        y: overlayDotSlot._coreY + overlayDotSlot._coreH / 2 - height / 2
                        layer.enabled: visible
                        layer.smooth: true
                        layer.textureSize: Qt.size(
                            Math.ceil(width * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)),
                            Math.ceil(height * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)))
                        layer.effect: MultiEffect {
                            blurEnabled: true
                            blurMax: 48
                            blur: lv._dotGlowBlur
                        }

                        Rectangle {
                            width: overlayDotSlot._coreW
                            height: overlayDotSlot._coreH
                            radius: Math.min(width, height) / 2
                            x: (parent.width - width) / 2
                            y: (parent.height - height) / 2
                            color: lv._dotHaloColor
                            opacity: overlayDotSlot._coreOpacity * 0.58
                        }
                    }

                    Rectangle {
                        width: overlayDotSlot._coreW
                        height: overlayDotSlot._coreH
                        radius: Math.min(width, height) / 2
                        x: overlayDotSlot._coreX
                        y: overlayDotSlot._coreY
                        color: lv.colors.lyricsInk
                        opacity: overlayDotSlot._coreOpacity
                    }
                }
            }
        }

        // Section C3: subtle hover countdown pill ("-12 s") making skip discoverable.
        Rectangle {
            id: interludeCountdownPill
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.bottom
            anchors.topMargin: Math.round(lv._dotDiam * 0.45)
            width: interludeCountdownLabel.implicitWidth + 14
            height: Math.max(18, Math.round(lv.baseFontSize * 0.85))
            radius: height / 2
            // Same neutral white look as the follow button: translucent
            // card fill, pale foreground-tint ring, top sheen + bottom
            // shade, white text. Never tinted by the cover.
            color: Qt.rgba(lv.colors.cardBackground.r, lv.colors.cardBackground.g,
                           lv.colors.cardBackground.b, 0.42)
            border.width: lv.ringEnabled
                ? Math.max(1.5, Math.min(2.5, Math.round(height * 0.075))) : 0
            border.color: Qt.rgba(lv.colors.foreground.r + (1 - lv.colors.foreground.r) * 0.65,
                                  lv.colors.foreground.g + (1 - lv.colors.foreground.g) * 0.65,
                                  lv.colors.foreground.b + (1 - lv.colors.foreground.b) * 0.65, 0.45)
            opacity: (dotsMouse.containsMouse && lv._gapRemainSec > 0) ? lv._dotsEdgeFade : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                anchors.margins: parent.border.width
                radius: height / 2
                visible: parent.border.width > 0
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.35) }
                    GradientStop { position: 0.22; color: Qt.rgba(1, 1, 1, 0.10) }
                    GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0) }
                }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: parent.border.width
                radius: height / 2
                visible: parent.border.width > 0
                gradient: Gradient {
                    GradientStop { position: 0.62; color: Qt.rgba(0, 0, 0, 0) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.14) }
                }
            }

            Text {
                id: interludeCountdownLabel
                anchors.centerIn: parent
                text: i18nc("seconds remaining in interlude", "-%1 s", lv._gapRemainSec)
                color: lv.colors.onSampledAccent
                font.family: lv.fontFamily
                font.pixelSize: Math.max(9, Math.round(lv.baseFontSize * 0.52))
                font.weight: Font.Medium
                font.features: ({ "tnum": true })
            }
        }

        // Skip-to-next-line area over the dots band only (≥44 px tall,
        // group width plus padding). Seek fires on clicked — i.e. on
        // release — never on press (I1). In Light it stays clickable
        // but has no hover/press feedback (factors above are 1).
        MouseArea {
            id: dotsMouse
            anchors.centerIn: parent
            width: parent.width + Math.round(lv._dotDiam * 2)
            height: Math.max(44, parent.height + Math.round(lv._dotDiam * 2))
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (lv._activeInterlude) {
                    lv._resumeFollowNow()
                    lv.seekLyricTo(lv._activeInterlude.end * 1000)
                }
            }
        }
    }

    // ── End-of-song credit card ───────────────────────────────────────────
    // Fades in from the penultimate line (W2 _creditsProgress, pure
    // function of _wordPosMs). Bottom-left, at most 75% of the view
    // width, small scaled text.
    Item {
        id: endCard
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: Math.round(lv.baseFontSize * 0.6)
        anchors.bottomMargin: Math.round(lv.baseFontSize * 0.6) + 4
        width: Math.min(lv.width * 0.75,
            Math.max(endCardTitleRow.implicitWidth, endCardAlbum.implicitWidth,
                     endCardWriters.implicitWidth,
                     endCardSourceGenres.implicitWidth) + 8)
        height: Math.min(endCardColumn.implicitHeight, lv.height * 0.46)
        // Clip the capped height: the Column must not paint outside
        // its box over the progress hairline/controls below.
        clip: true
        visible: lv.endCardEnabled && lv._showEndCard
        opacity: lv.endCardAlways ? 1.0 : lv._creditsProgress
        z: 7

        Column {
            id: endCardColumn
            anchors.fill: parent
            spacing: Math.round(lv.baseFontSize * 0.12)

            Row {
                id: endCardTitleRow
                width: parent.width
                spacing: Math.round(lv.baseFontSize * 0.3)
                visible: lv._endCardTitleText !== ""

                Text {
                    id: endCardTitle
                    width: parent.width - (explicitBadge.visible
                        ? explicitBadge.width + parent.spacing : 0)
                    text: lv._endCardTitleText
                    color: lv.colors.lyricsInk
                    opacity: 0.95
                    font.pixelSize: Math.max(10, Math.round(lv.baseFontSize * 0.62))
                    font.weight: Font.DemiBold
                    font.family: lv.fontFamily
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Rectangle {
                    id: explicitBadge
                    anchors.verticalCenter: parent.verticalCenter
                    visible: lv.metaExplicit === true
                    width: Math.round(lv.baseFontSize * 0.52)
                    height: width
                    radius: 2
                    color: Qt.rgba(0, 0, 0, 0)
                    border.width: 1
                    border.color: Qt.rgba(lv.colors.lyricsForeground.r,
                        lv.colors.lyricsForeground.g, lv.colors.lyricsForeground.b, 0.6)

                    Text {
                        anchors.centerIn: parent
                        text: "E"
                        color: lv.colors.lyricsInk
                        opacity: 0.75
                        font.pixelSize: Math.max(7, Math.round(lv.baseFontSize * 0.45))
                        font.weight: Font.DemiBold
                        font.family: lv.fontFamily
                    }
                }
            }

            Text {
                id: endCardAlbum
                width: parent.width
                text: lv._endCardAlbumText
                visible: lv._endCardAlbumText !== ""
                color: lv.colors.lyricsInk
                opacity: 0.78
                font.pixelSize: Math.max(9, Math.round(lv.baseFontSize * 0.5))
                font.weight: Font.Medium
                font.family: lv.fontFamily
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            // Wrapped up to 3 lines then elided (B10): the card is
            // anchored to the bottom edge with its height capped at
            // 38% of the view, so an unbounded writer list cannot
            // swallow the lyrics area.
            Text {
                id: endCardWriters
                width: parent.width
                text: lv._endCardWritersText
                visible: lv.endCardDetails !== 0 && lv.metaWriters && lv.metaWriters.length > 0
                color: lv.colors.lyricsInk
                opacity: 0.78
                font.pixelSize: Math.max(9, Math.round(lv.baseFontSize * 0.48))
                font.weight: Font.Medium
                font.family: lv.fontFamily
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }

            // Source + genres share ONE line: separate lines pushed
            // the card over its height cap and the genres got
            // clipped at the bottom edge.
            Text {
                id: endCardSourceGenres
                width: parent.width
                text: {
                    var g = (lv.metaGenres && lv.metaGenres.length > 0)
                        ? lv.metaGenres.join(" · ") : ""
                    if (lv.metaSource === "Lastwave")
                        return g !== ""
                            ? i18n("Lyrics from <a href=\"%1\">Lastwave</a> · %2", "https://clashgram.org", g)
                            : i18n("Lyrics from <a href=\"%1\">Lastwave</a>", "https://clashgram.org")
                    if (lv.metaSource !== "")
                        return g !== ""
                            ? i18n("Lyrics from %1 · %2", lv.metaSource, g)
                            : i18n("Lyrics from %1", lv.metaSource)
                    return g
                }
                textFormat: lv.metaSource === "Lastwave" ? Text.RichText : Text.PlainText
                onLinkActivated: (link) => Qt.openUrlExternally(link)
                visible: lv.endCardDetails !== 0 && (lv.metaSource !== ""
                    || (lv.metaGenres && lv.metaGenres.length > 0))
                color: lv.colors.lyricsInk
                opacity: 0.75
                font.pixelSize: Math.max(9, Math.round(lv.baseFontSize * 0.48))
                font.weight: Font.Medium
                font.family: lv.fontFamily
                elide: Text.ElideRight
                maximumLineCount: 1
            }

        }
    }

    // ── Plain lyrics fallback ─────────────────────────────────────────────
    Flickable {
        anchors.fill: parent
        visible: lv.lyricsState === 2 && lv.syncedLyrics.length === 0 && lv.plainLyrics !== ""
        clip: true
        contentHeight: plainText.implicitHeight + 32
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds

        Text {
            id: plainText
            x: 16; y: 16
            width: parent.width - 32
            text: lv.plainLyrics
            color: lv.colors.lyricsInk
            opacity: 0.88
            font.pixelSize: Math.round(lv.baseFontSize * 0.75)
            font.family: lv.fontFamily
            wrapMode: Text.WordWrap
            lineHeight: 1.6
        }
    }

    // ── Loading ───────────────────────────────────────────────────────────
    // MacSpinner wheel while lyrics load (as in the original); its
    // Timer only runs while running && visible.
    MacSpinner {
        anchors.centerIn: parent
        width: Math.round(Math.min(lv.width, lv.height) * 0.12)
        height: width
        running: lv.lyricsState === 1
        visible: lv.lyricsState === 1
        color: lv.colors.lyricsForeground
    }

    // ── Not found ─────────────────────────────────────────────────────────
    Text {
        anchors.centerIn: parent
        visible: lv.lyricsState === 4 || (lv.lyricsState === 2 && lv.syncedLyrics.length === 0 && lv.plainLyrics === "")
        text: i18n("No lyrics available")
        color: lv.colors.lyricsInk
        opacity: 0.65
        font.pixelSize: Math.max(12, Math.round(lv.baseFontSize * 0.8))
        font.weight: Font.Medium
        font.family: lv.fontFamily
    }

    // ── Error (tap to retry) ──────────────────────────────────────────────
    Text {
        id: errorLabel
        anchors.centerIn: parent
        visible: lv.lyricsState === 3
        text: i18n("Couldn't load lyrics\nTap to retry")
        color: lv.colors.lyricsInk
        opacity: 0.70
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: Math.max(12, Math.round(lv.baseFontSize * 0.8))
        font.weight: Font.Medium
        font.family: lv.fontFamily
    }

    MouseArea {
        anchors.fill: parent
        enabled: lv.lyricsState === 3
        onClicked: lv.retryLyrics()
        z: 5
    }
}
