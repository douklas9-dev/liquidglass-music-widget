// Music settings: one sidebar entry with Players / Lyrics / APIs /
// Animation & interface tabs.
// All tabs stay instantiated (only `visible` toggles), so a single Apply
// saves every cfg_* value. SliderField.qml is symlinked from 1-common/config.

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.LocalStorage
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCMUtils
import org.kde.plasma.private.mpris as Mpris

KCMUtils.SimpleKCM {
    id: root

    // ── Players ───────────────────────────────────────────────────────────
    // Comma-separated MPRIS player identities.
    property string cfg_playerFilter: ""
    // true = hide the checked players; false = show only the checked ones.
    property alias cfg_filterMode: hideCheckedRadio.checked
    property alias cfg_autoHideEnabled: autoHideCheck.checked
    property alias cfg_autoHideTimeout: autoHideField.value
    property alias cfg_artRefreshEnabled: artRefreshCheck.checked
    property alias cfg_artistLogoEnabled: artistLogoCheck.checked
    property alias cfg_artistLogoFanartKey: artistLogoFanartKeyField.text
    property alias cfg_artistLogoPriority: artistLogoPriorityCombo.currentIndex
    property alias cfg_titleOverflowMode: titleOverflowCombo.currentIndex
    property alias cfg_titleScrollSpeed: titleScrollSpeedField.value
    property alias cfg_liveStreamBadge: liveStreamBadgeCheck.checked
    property alias cfg_adaptiveMediaArt: adaptiveMediaArtCheck.checked
    property alias cfg_lyricsDynamicVoiceAccent: dynamicVoiceAccentCheck.checked
    property alias cfg_lyricsVoiceBars: voiceBarsCheck.checked
    property alias cfg_lyricsVoiceBarsSolo: voiceBarsSoloCheck.checked
    property alias cfg_lyricsVoiceDrawOn: voiceDrawOnCheck.checked
    property alias cfg_lyricsVoiceBridgeMs: voiceBridgeField.value
    property alias cfg_lyricsVoiceBridgeLastMs: voiceBridgeLastField.value
    property alias cfg_lyricsVoiceBarWidth10: voiceBarWidthField.value
    property alias cfg_lyricsButtonRing: lyricsButtonRingCheck.checked
    property alias cfg_lyricsSectionCue: sectionCueCheck.checked
    property alias cfg_lyricsWordEmphasis: wordEmphasisCheck.checked

    // ── Lyrics ────────────────────────────────────────────────────────────
    property alias cfg_lyricsActiveOpacity: activeOpacityField.value
    property alias cfg_lyricsInactiveOpacity: inactiveOpacityField.value
    property alias cfg_lyricsFontSizeWide: wideFontField.value
    property alias cfg_lyricsFontSizeTall: tallFontField.value
    property alias cfg_lyricsBlur: lyricsBlurCheck.checked
    property alias cfg_lyricsBlurPast: lyricsBlurPastCheck.checked
    property alias cfg_lyricsBlurStrength: lyricsBlurStrengthField.value
    property alias cfg_showTrackTitleInLyrics: showTrackTitleCheck.checked
    property alias cfg_lyricsButtonShowLabel: lyricsButtonShowLabelCheck.checked
    property alias cfg_lyricsKaraoke: lyricsKaraokeCheck.checked
    property alias cfg_lyricsEstimateKaraoke: lyricsEstimateKaraokeCheck.checked
    property alias cfg_lyricsOffsetMs: lyricsOffsetField.value
    property alias cfg_lyricsSoftEdge: lyricsSoftEdgeCheck.checked
    property alias cfg_lyricsInterludeSecs: lyricsInterludeField.value
    property alias cfg_lyricsLineAdvanceMs: lyricsLineAdvanceField.value
    property alias cfg_lyricsAlignPct: lyricsAlignField.value
    property alias cfg_lyricsScrollMs: lyricsScrollField.value
    property alias cfg_lyricsPerSongOffset: lyricsPerSongOffsetCheck.checked
    property alias cfg_lyricsInterludeDots: interludeDotsCheck.checked
    property alias cfg_lyricsEndCard: endCardCheck.checked
    property alias cfg_lyricsEndCardDetails: endCardDetailsCombo.currentIndex
    property alias cfg_lyricsEndCardAlways: endCardAlwaysCheck.checked
    property alias cfg_lyricsScrub: scrubCheck.checked
    property alias cfg_lyricsProgressBar: lyricsProgressBarCheck.checked
    property alias cfg_lyricsSectionTicks: sectionTicksCheck.checked
    property alias cfg_lyricsTrackFade: trackFadeCheck.checked
    property alias cfg_lyricsApiPreferred: lyricsApiPreferredCombo.currentIndex
    property alias cfg_lyricsApiLrcRedEnabled: lyricsApiLrcRedCheck.checked
    property alias cfg_lyricsApiBetterEnabled: lyricsApiBetterCheck.checked
    property alias cfg_lyricsApiLastwaveEnabled: lyricsApiLastwaveCheck.checked
    property alias cfg_lyricsApiLrclibEnabled: lyricsApiLrclibCheck.checked

    readonly property var _checkedPlayers: {
        const raw = cfg_playerFilter || ""
        return raw.split(",").map(s => s.trim()).filter(s => s !== "")
    }

    function _togglePlayer(identity) {
        const list = _checkedPlayers.slice()
        const idx = list.indexOf(identity)
        if (idx >= 0) list.splice(idx, 1)
        else list.push(identity)
        cfg_playerFilter = list.join(",")
    }

    function _resetPerSongOffsets() {
        try {
            const db = LocalStorage.openDatabaseSync("music-lyric-offsets", "1.0", "Per-song lyric sync offsets", 100000)
            db.transaction(function(tx) {
                // Create first so resetting works before the widget has
                // ever saved an offset (no database/table yet).
                tx.executeSql("CREATE TABLE IF NOT EXISTS offsets(trackKey TEXT PRIMARY KEY, offsetMs INTEGER)")
                tx.executeSql("DELETE FROM offsets")
            })
        } catch (e) {
            // Nothing saved yet (or storage unavailable): nothing to clear.
        }
        _reloadCacheDiagnostics()
    }

    Mpris.Mpris2Model { id: mprisModel }

    // Usage monitor rows for the APIs tab (see _reloadApiStats()).
    ListModel {
        id: apiStatsModel
    }
    property string cacheLyricsSummary: ""
    property string cacheLogosSummary: ""
    property string cacheOffsetsSummary: ""

    function _formatBytes(n) {
        var v = Math.max(0, Number(n) || 0)
        if (v < 1024) return i18n("%1 B", v)
        if (v < 1024 * 1024) return i18nc("kilobytes", "%1 KB", (v / 1024).toFixed(1))
        return i18nc("megabytes", "%1 MB", (v / (1024 * 1024)).toFixed(2))
    }

    function _reloadCacheDiagnostics() {
        var lyricsCount = 0, lyricsBytes = 0, logoCount = 0, offsetCount = 0
        try {
            const db = LocalStorage.openDatabaseSync("music-lyric-offsets", "1.0", "Per-song lyric sync offsets", 100000)
            db.transaction(function(tx) {
                var rs = null
                try {
                    rs = tx.executeSql("SELECT COUNT(*) AS n, COALESCE(SUM(LENGTH(COALESCE(synced,''))+LENGTH(COALESCE(plain,''))+LENGTH(COALESCE(lyricsfile,''))+LENGTH(COALESCE(meta,''))),0) AS bytes FROM lyricsCache")
                    if (rs && rs.rows.length > 0) {
                        lyricsCount = rs.rows.item(0).n || 0
                        lyricsBytes = rs.rows.item(0).bytes || 0
                    }
                } catch (le) {}
                try {
                    rs = tx.executeSql("SELECT COUNT(*) AS n FROM artistLogos")
                    if (rs && rs.rows.length > 0) logoCount = rs.rows.item(0).n || 0
                } catch (ge) {}
                try {
                    rs = tx.executeSql("SELECT COUNT(*) AS n FROM offsets")
                    if (rs && rs.rows.length > 0) offsetCount = rs.rows.item(0).n || 0
                } catch (oe) {}
            })
        } catch (e) {}
        root.cacheLyricsSummary = i18n("%1 entries · %2", lyricsCount, root._formatBytes(lyricsBytes))
        root.cacheLogosSummary = i18n("%1 entries", logoCount)
        root.cacheOffsetsSummary = i18n("%1 entries", offsetCount)
    }

    function _reloadPlayers() {
        const ids = []
        const CONTAINER_ROLE = Qt.UserRole + 1
        // Row 0 is the "multiplexer" entry, not a real player.
        for (let i = 1; i < mprisModel.rowCount(); i++) {
            const player = mprisModel.data(mprisModel.index(i, 0), CONTAINER_ROLE)
            if (player && player.identity && ids.indexOf(player.identity) < 0)
                ids.push(player.identity)
        }
        // Keep players that are checked but not running, so they can be unchecked.
        for (const id of _checkedPlayers)
            if (ids.indexOf(id) < 0) ids.push(id)
        playerRepeater.model = ids
    }

    function _reloadApiStats() {
        const ids = ["lrcRed", "better", "lastwave", "lrclib"]
        const names = { lrcRed: "lrc.red", better: "Better Lyrics",
                        lastwave: "Lastwave", lrclib: "LRCLIB" }
        const rows = {}
        try {
            const db = LocalStorage.openDatabaseSync("music-lyric-offsets", "1.0", "Per-song lyric sync offsets", 100000)
            db.transaction(function(tx) {
                tx.executeSql("CREATE TABLE IF NOT EXISTS providerStats(provider TEXT PRIMARY KEY, attempts INTEGER NOT NULL DEFAULT 0, hits INTEGER NOT NULL DEFAULT 0, lastOkMs INTEGER NOT NULL DEFAULT 0, lastTryMs INTEGER NOT NULL DEFAULT 0)")
                const rs = tx.executeSql("SELECT provider, attempts, hits, lastOkMs FROM providerStats")
                for (let i = 0; i < rs.rows.length; i++) {
                    const r = rs.rows.item(i)
                    rows[r.provider] = r
                }
            })
        } catch (e) {
            // Nothing recorded yet (or storage unavailable): show zeros.
        }
        apiStatsModel.clear()
        for (const id of ids) {
            const r = rows[id]
            apiStatsModel.append({
                provider: names[id],
                attempts: r ? (r.attempts || 0) : 0,
                hits: r ? (r.hits || 0) : 0,
                lastOkMs: r ? (r.lastOkMs || 0) : 0
            })
        }
    }

    // Deletes downloaded lyrics (not offsets or usage stats) so the
    // provider chain runs cold again on the next track — for testing
    // each provider from scratch. The currently loaded song keeps its
    // in-memory lyrics until the track changes.
    function _clearLyricsCache() {
        try {
            const db = LocalStorage.openDatabaseSync("music-lyric-offsets", "1.0", "Per-song lyric sync offsets", 100000)
            db.transaction(function(tx) {
                tx.executeSql("CREATE TABLE IF NOT EXISTS lyricsCache(trackKey TEXT PRIMARY KEY, synced TEXT, plain TEXT, lyricsfile TEXT, offsetMs INTEGER, ttmlTried INTEGER DEFAULT 0, meta TEXT DEFAULT '', lastUsedMs INTEGER DEFAULT 0)")
                tx.executeSql("DELETE FROM lyricsCache")
            })
        } catch (e) {
            // Nothing cached yet (or storage unavailable): nothing to clear.
        }
        _reloadCacheDiagnostics()
    }

    function _clearArtistLogoCache() {
        try {
            const db = LocalStorage.openDatabaseSync("music-lyric-offsets", "1.0", "Per-song lyric sync offsets", 100000)
            db.transaction(function(tx) {
                tx.executeSql("CREATE TABLE IF NOT EXISTS artistLogos(artistKey TEXT PRIMARY KEY, logoUrl TEXT NOT NULL DEFAULT '', source TEXT NOT NULL DEFAULT '', mbid TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT '', fetchedMs INTEGER NOT NULL DEFAULT 0, bboxJson TEXT NOT NULL DEFAULT '')")
                tx.executeSql("DELETE FROM artistLogos")
            })
        } catch (e) {
            // Nothing cached yet (or storage unavailable): nothing to clear.
        }
        _reloadCacheDiagnostics()
    }

    Component.onCompleted: { _reloadPlayers(); _reloadApiStats(); _reloadCacheDiagnostics() }

    // Tabs run edge to edge, like other KDE tabbed settings pages.
    // Through a Binding: Frameworks 6.0 doesn't have the property, and only warns.
    Binding { target: root; property: "headerPaddingEnabled"; value: false }
    header: QQC2.TabBar {
        id: tabBar
        objectName: "configTabBar"
        QQC2.TabButton { text: i18n("Players") }
        QQC2.TabButton { text: i18n("Lyrics") }
        QQC2.TabButton { text: i18n("APIs") }
        QQC2.TabButton { text: i18n("Animation & interface") }
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        // ── Players ───────────────────────────────────────────────────────
        Kirigami.FormLayout {
            id: playersForm
            Layout.fillWidth: true
            visible: tabBar.currentIndex === 0
            twinFormLayouts: [lyricsForm, apisForm, animForm]

            QQC2.RadioButton {
                id: showCheckedRadio
                Kirigami.FormData.label: i18n("Players:")
                text: i18n("Only show the checked players")
                checked: !hideCheckedRadio.checked
                onToggled: hideCheckedRadio.checked = !checked
            }

            QQC2.RadioButton {
                id: hideCheckedRadio
                text: i18n("Hide the checked players")
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: hideCheckedRadio.checked
                    ? i18n("Checked players are ignored by the widget.")
                    : i18n("When nothing is checked, every player is shown.")
            }

            QQC2.Button {
                Kirigami.FormData.label: i18n("Detected players:")
                icon.name: "view-refresh"
                text: i18n("Refresh")
                onClicked: root._reloadPlayers()
            }

            ColumnLayout {
                spacing: 0

                Repeater {
                    id: playerRepeater
                    delegate: QQC2.CheckBox {
                        required property string modelData
                        text: modelData
                        checked: root._checkedPlayers.indexOf(modelData) >= 0
                        onToggled: root._togglePlayer(modelData)
                    }
                }

                QQC2.Label {
                    visible: playerRepeater.count === 0
                    opacity: 0.75
                    text: i18n("No media players are running. Start one, then press Refresh.")
                }
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("When idle")
            }

            QQC2.CheckBox {
                id: autoHideCheck
                Kirigami.FormData.label: i18n("Auto-hide:")
                text: i18n("Hide the widget when nothing is playing")
            }

            SliderField {
                id: autoHideField
                Kirigami.FormData.label: i18n("Hide after:")
                enabled: autoHideCheck.checked
                // Up to 10 minutes; longer values set by the old spin box are
                // kept as-is unless the slider is moved.
                from: 5; to: 600; stepSize: 5
                format: (v) => v < 60 ? i18nc("seconds", "%1 s", v)
                             : v % 60 === 0 ? i18nc("minutes", "%1 min", v / 60)
                             : i18nc("minutes and seconds", "%1 min %2 s", Math.floor(v / 60), v % 60)
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Album art")
            }

            QQC2.CheckBox {
                id: artRefreshCheck
                Kirigami.FormData.label: i18n("Cover refresh:")
                text: i18n("Refresh the cover shortly after a track change")
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Waits briefly after the track changes, then re-reads the cover. Playback is never paused or resumed.")
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Display & media")
            }

            QQC2.CheckBox {
                id: adaptiveMediaArtCheck
                Kirigami.FormData.label: i18n("Adaptive covers:")
                text: i18n("Adapt cover frame to landscape (16:9) and vertical (9:16) media")
            }

            QQC2.CheckBox {
                id: liveStreamBadgeCheck
                Kirigami.FormData.label: i18n("Live streams:")
                text: i18n("Show a \"Live\" pill instead of progress bar on live broadcasts")
            }

            QQC2.ComboBox {
                id: titleOverflowCombo
                Kirigami.FormData.label: i18n("Long titles:")
                model: [i18n("Scroll smoothly (marquee)"), i18n("Shrink text to fit (lower CPU/GPU)")]
            }

            SliderField {
                id: titleScrollSpeedField
                Kirigami.FormData.label: i18n("Title scroll speed:")
                enabled: titleOverflowCombo.currentIndex === 0
                from: 10; to: 50; stepSize: 2
                format: (v) => i18nc("milliseconds per pixel", "%1 ms/px", v)
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Lower values scroll faster. Choosing \"Shrink text to fit\" disables scrolling animations and saves resources on modest hardware.")
            }
        }

        // ── Lyrics ────────────────────────────────────────────────────────
        Kirigami.FormLayout {
            id: lyricsForm
            Layout.fillWidth: true
            visible: tabBar.currentIndex === 1
            twinFormLayouts: [playersForm, apisForm, animForm]

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Display")
            }

            QQC2.CheckBox {
                id: showTrackTitleCheck
                Kirigami.FormData.label: i18n("Track title:")
                text: i18n("Show the track title above the lyrics")
            }

            QQC2.CheckBox {
                id: sectionTicksCheck
                text: i18n("Section ticks")
            }

            QQC2.CheckBox {
                id: trackFadeCheck
                text: i18n("Fade art on track change")
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("End-of-song credits")
            }

            QQC2.CheckBox {
                id: endCardCheck
                text: i18n("End-of-song credits")
            }

            QQC2.CheckBox {
                id: endCardAlwaysCheck
                text: i18n("Keep credits visible throughout the lyrics")
            }

            QQC2.ComboBox {
                id: endCardDetailsCombo
                Kirigami.FormData.label: i18n("Credits detail:")
                model: [i18n("Compact"), i18n("Full")]
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Karaoke")
            }

            QQC2.CheckBox {
                id: lyricsKaraokeCheck
                text: i18n("Word-by-word karaoke")
            }

            QQC2.CheckBox {
                id: lyricsEstimateKaraokeCheck
                text: i18n("Estimate karaoke when word timing is missing")
            }

            QQC2.CheckBox {
                id: lyricsSoftEdgeCheck
                text: i18n("Soft karaoke edge")
            }

            QQC2.CheckBox {
                id: wordEmphasisCheck
                text: i18n("Word lift & sustained-word emphasis")
            }

            SliderField {
                id: lyricsOffsetField
                Kirigami.FormData.label: i18n("Lyrics sync offset:")
                from: -2000; to: 2000; stepSize: 100
                format: (v) => i18nc("milliseconds", "%1 ms", v)
            }

            QQC2.CheckBox {
                id: lyricsPerSongOffsetCheck
                text: i18n("Remember sync offset per song")
            }

            QQC2.Button {
                text: i18n("Reset saved per-song offsets")
                onClicked: root._resetPerSongOffsets()
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Line blur")
            }

            QQC2.CheckBox {
                id: lyricsBlurCheck
                text: i18n("Blur upcoming lines")
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Turn off on slower hardware.")
            }

            QQC2.CheckBox {
                id: lyricsBlurPastCheck
                text: i18n("Blur lines that already played")
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Rows above the current line get the same blur as the ones below. The first line of the song is never blurred.")
            }

            SliderField {
                id: lyricsBlurStrengthField
                Kirigami.FormData.label: i18n("Blur strength:")
                from: 0; to: 150; stepSize: 5
                format: (v) => i18nc("percentage", "%1%", v)
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("0% = no blur even when enabled above.")
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Interludes")
            }

            QQC2.CheckBox {
                id: interludeDotsCheck
                text: i18n("Interlude dots")
            }

            SliderField {
                id: lyricsInterludeField
                Kirigami.FormData.label: i18n("Interlude dots from gaps of:")
                from: 3; to: 15; stepSize: 1
                format: (v) => i18nc("seconds", "%1 s", v)
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Dots appear when the music pauses at least this long (intro counts too).")
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Position and scrolling")
            }

            SliderField {
                id: lyricsLineAdvanceField
                Kirigami.FormData.label: i18n("Line anticipation:")
                from: 0; to: 600; stepSize: 50
                format: (v) => i18nc("milliseconds", "%1 ms", v)
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("How early the next line becomes active. 0 ms = right when it starts singing.")
            }

            SliderField {
                id: lyricsAlignField
                Kirigami.FormData.label: i18n("Active line position:")
                // Matches SyncedLyricsView._effAlignPct cap (45%; tall previous
                // lines may still auto-expand up to 58%).
                from: 0; to: 45; stepSize: 5
                format: (v) => i18nc("percentage", "%1%", v)
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Where the singing line rests. Low values = automatic (leaves room for the line above).")
            }

            SliderField {
                id: lyricsScrollField
                Kirigami.FormData.label: i18n("Scroll speed:")
                from: 100; to: 400; stepSize: 20
                format: (v) => i18nc("milliseconds", "%1 ms", v)
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("How long the slide between lines takes. Lower = snappier, higher = smoother.")
            }

            QQC2.CheckBox {
                id: scrubCheck
                text: i18n("Scrub on progress line")
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Drag the progress bar to seek, with a time bubble.")
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Opacity")
            }

            SliderField {
                id: activeOpacityField
                Kirigami.FormData.label: i18n("Current line:")
                from: 50; to: 100; stepSize: 5
                format: (v) => i18nc("percentage", "%1%", v)
            }

            SliderField {
                id: inactiveOpacityField
                Kirigami.FormData.label: i18n("Other lines:")
                from: 5; to: 80; stepSize: 5
                format: (v) => i18nc("percentage", "%1%", v)
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Other lines includes the blurred upcoming/past rows.")
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Text size")
            }

            // Stored in per-mille of the widget size; shown as a percentage.
            SliderField {
                id: wideFontField
                Kirigami.FormData.label: i18n("Wide layout:")
                from: 40; to: 150; stepSize: 5
                format: (v) => i18nc("percentage", "%1%", (v / 10).toFixed(1))
            }

            SliderField {
                id: tallFontField
                Kirigami.FormData.label: i18n("Square & tall layout:")
                from: 30; to: 120; stepSize: 5
                format: (v) => i18nc("percentage", "%1%", (v / 10).toFixed(1))
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Source")
            }

        }

        // ── APIs ──────────────────────────────────────────────────────────
        Kirigami.FormLayout {
            id: apisForm
            Layout.fillWidth: true
            visible: tabBar.currentIndex === 2
            twinFormLayouts: [playersForm, lyricsForm, animForm]

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Lyrics providers")
            }

            QQC2.ComboBox {
                id: lyricsApiPreferredCombo
                Kirigami.FormData.label: i18n("Preferred provider:")
                model: [i18n("Automatic"), "lrc.red", "Better Lyrics", "Lastwave", "LRCLIB"]
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Your preferred provider is tried first; the others follow in the automatic order. If you turn every provider off, all are used.")
            }

            QQC2.CheckBox {
                id: lyricsApiLrcRedCheck
                Kirigami.FormData.label: i18n("Providers:")
                text: "lrc.red"
            }

            QQC2.CheckBox {
                id: lyricsApiBetterCheck
                text: "Better Lyrics"
            }

            QQC2.CheckBox {
                id: lyricsApiLastwaveCheck
                text: "Lastwave"
            }

            QQC2.CheckBox {
                id: lyricsApiLrclibCheck
                text: "LRCLIB"
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Cache & diagnostics")
            }

            QQC2.Label {
                Kirigami.FormData.label: i18n("Lyrics cache:")
                opacity: 0.75
                text: root.cacheLyricsSummary
            }

            QQC2.Label {
                Kirigami.FormData.label: i18n("Artist logo cache:")
                opacity: 0.75
                text: root.cacheLogosSummary
            }

            QQC2.Label {
                Kirigami.FormData.label: i18n("Per-song offsets:")
                opacity: 0.75
                text: root.cacheOffsetsSummary
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Limits: 150 lyrics entries / 6 MB and 400 artist logos. Entries are pruned least-recently-used first.")
            }

            QQC2.Button {
                icon.name: "view-refresh"
                text: i18n("Refresh")
                onClicked: { root._reloadApiStats(); root._reloadCacheDiagnostics() }
            }

            QQC2.Button {
                icon.name: "edit-delete"
                text: i18n("Clear lyrics cache")
                onClicked: root._clearLyricsCache()
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Deletes downloaded lyrics so every provider is tested again from scratch. Your sync offsets are kept. Applies from the next track.")
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Artist logos")
            }

            QQC2.CheckBox {
                id: artistLogoCheck
                Kirigami.FormData.label: i18n("Logo:")
                text: i18n("Replace artist name with official logo when available")
            }

            QQC2.ComboBox {
                id: artistLogoPriorityCombo
                Kirigami.FormData.label: i18n("Artist logo source:")
                model: [i18n("Fanart.tv first"), i18n("Apple Music first")]
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Tries the selected source first — Fanart.tv HD ClearLogos (when an API key is configured) or Apple Music artwork — with TheAudioDB as the last fallback (no key needed). Supports multiple collaborating artists and caches locally.")
            }

            QQC2.TextField {
                id: artistLogoFanartKeyField
                Kirigami.FormData.label: i18n("Fanart.tv API key:")
                placeholderText: i18n("Optional (uses Apple Music / TheAudioDB without a key)")
                echoMode: TextInput.Password
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("When provided, Fanart.tv HD ClearLogos are queried (via MusicBrainz ID) in the priority order selected above, with TheAudioDB as fallback.")
            }

            QQC2.Button {
                icon.name: "edit-delete"
                text: i18n("Clear artist logo cache")
                onClicked: root._clearArtistLogoCache()
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Provider activity")
            }

            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing

                Repeater {
                    model: apiStatsModel
                    delegate: ColumnLayout {
                        required property string provider
                        required property int attempts
                        required property int hits
                        required property var lastOkMs
                        spacing: 0

                        QQC2.Label {
                            text: provider
                            font.weight: Font.DemiBold
                        }

                        QQC2.Label {
                            opacity: 0.75
                            text: i18n("Hits: %1 · Attempts: %2", hits, attempts)
                        }

                        QQC2.Label {
                            opacity: 0.75
                            text: lastOkMs > 0
                                ? i18n("Last success: %1", Qt.formatDateTime(new Date(lastOkMs), "yyyy-MM-dd HH:mm"))
                                : i18n("Never")
                        }
                    }
                }
            }
        }

        // ── Animation & interface ─────────────────────────────────────────
        Kirigami.FormLayout {
            id: animForm
            Layout.fillWidth: true
            visible: tabBar.currentIndex === 3
            twinFormLayouts: [playersForm, lyricsForm, apisForm]

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Voice bars")
            }

            QQC2.CheckBox {
                id: voiceBarsCheck
                text: i18n("Show voice agent bars beside the lyrics")
            }

            QQC2.CheckBox {
                id: voiceBarsSoloCheck
                text: i18n("Also show a voice bar for a single vocalist")
                enabled: voiceBarsCheck.checked
            }

            QQC2.CheckBox {
                id: voiceDrawOnCheck
                text: i18n("Alternative animation: draw both voice bars from the top down")
                enabled: voiceBarsCheck.checked
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("When off, the main bar draws from the top down and the secondary bar grows from the center.")
            }

            QQC2.CheckBox {
                id: dynamicVoiceAccentCheck
                text: i18n("Dynamic dual-voice accent color")
            }

            QQC2.CheckBox {
                id: sectionCueCheck
                text: i18n("Subtle entrance animation on new sections")
            }

            SliderField {
                id: voiceBridgeField
                Kirigami.FormData.label: i18n("Bridge between bars:")
                enabled: voiceBarsCheck.checked
                from: 200; to: 3000; stepSize: 100
                format: (v) => i18nc("milliseconds", "%1 ms", v)
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("Keeps a bar up across a short pause between lines of the same voice.")
            }

            SliderField {
                id: voiceBridgeLastField
                Kirigami.FormData.label: i18n("Bridge on the last verse:")
                enabled: voiceBarsCheck.checked
                from: 0; to: 3000; stepSize: 100
                format: (v) => i18nc("milliseconds", "%1 ms", v)
            }

            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                opacity: 0.75
                text: i18n("How long the voice bar stays up after the final line ends.")
            }

            SliderField {
                id: voiceBarWidthField
                Kirigami.FormData.label: i18n("Bar thickness:")
                enabled: voiceBarsCheck.checked
                from: 15; to: 60; stepSize: 1
                format: (v) => i18nc("pixels", "%1 px", (v / 10).toFixed(1))
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Lyrics button")
            }

            QQC2.CheckBox {
                id: lyricsButtonShowLabelCheck
                text: i18n("Show the text label on the lyrics button")
            }

            QQC2.CheckBox {
                id: lyricsButtonRingCheck
                Kirigami.FormData.label: i18n("Cover-color ring:")
                text: i18n("Ring around the lyrics button in the sampled cover color")
            }

            QQC2.CheckBox {
                id: lyricsProgressBarCheck
                text: i18n("Show progress bar in lyrics mode")
            }
        }

        // Data-use note (keep in sync with _fetchLyrics()/order/logo lookups
        // in main.qml): lyrics are fetched on track change only after the
        // lyrics view has been opened once (_lyricsWanted) — even if it is
        // closed again. Artist logos also query MusicBrainz, fanart.tv,
        // Apple Music (iTunes) and TheAudioDB when enabled, and the artist
        // photo is looked up on Deezer. Last.fm is no longer used.
        QQC2.Label {
            visible: tabBar.currentIndex === 1
            // Full form width, starting at the "Source" divider's left edge,
            // rather than squeezed into the form's field column.
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: lyricsForm.implicitWidth
            wrapMode: Text.WordWrap
            opacity: 0.7
            textFormat: Text.StyledText
            linkColor: Kirigami.Theme.linkColor
            text: i18n("Lyrics are fetched from the providers enabled in the APIs tab (lrc.red, Better Lyrics, Lastwave and LRCLIB by default). The first time you open the lyrics view, and then on every track change — even if the lyrics view is closed again — the track title, artist, album and length are sent to those services. As with any web request, they also see your IP address.<br><br>When artist logos are enabled, the artist name is sent to MusicBrainz, fanart.tv, Apple Music (iTunes) and TheAudioDB to find the official logo, and to Deezer to find the artist photo. Last.fm is no longer used.<br><br>LRCLIB is a free, nonprofit database of user-contributed lyrics; its <a href=\"%1\">API Terms of Use</a> apply. Lyrics may be protected by copyright and are shown for personal use only.",
                       "https://lrclib.net/developers/terms")
            onLinkActivated: (link) => Qt.openUrlExternally(link)

            HoverHandler {
                cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor
            }
        }
    }
}
