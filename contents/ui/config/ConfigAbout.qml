// SPDX-License-Identifier: GPL-3.0-only
//
// Music-specific "More & Support" page (this package carries its own
// copy instead of the shared 1-common one: author credits for this
// improved fork plus a one-click button applying the author's tuned
// configuration — the same values now shipped as main.xml defaults).

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    padding: Kirigami.Units.gridUnit
    leftPadding: Kirigami.Units.gridUnit * 2
    rightPadding: Kirigami.Units.gridUnit * 2

    // The author's tuned settings for this widget (mirrors the shipped
    // main.xml defaults). API keys are deliberately NOT included.
    readonly property var authorPreset: ({
        tintAlphaPct: 60,
        blurRadiusPx: 7,
        artistLogoPriority: 1,
        liveStreamBadge: false,
        lyricsAlignPct: 20,
        lyricsBlur: true,
        lyricsBlurStrength: 150,
        lyricsButtonRing: true,
        lyricsButtonShowLabel: false,
        lyricsFontSizeTall: 50,
        lyricsFontSizeWide: 80,
        lyricsInterludeSecs: 3,
        lyricsLineAdvanceMs: 100,
        lyricsScrollMs: 400,
        lyricsProgressBar: true,
        lyricsSectionTicks: false,
        lyricsSoftEdge: false,
        lyricsVoiceBarsSolo: true,
        lyricsVoiceBridgeMs: 200,
        lyricsVoiceBridgeLastMs: 1300,
        lyricsVoiceBarWidth10: 30,
        lyricsVoiceDrawOn: true,
        titleOverflowMode: 1,
        titleScrollSpeed: 10
    })
    property bool applied: false

    function applyAuthorPreset() {
        for (var k in authorPreset)
            plasmoid.configuration[k] = authorPreset[k]
        try {
            if (plasmoid.configuration.writeConfig)
                plasmoid.configuration.writeConfig()
        } catch (e) { }
        applied = true
    }

    ColumnLayout {
        spacing: Kirigami.Units.gridUnit

        Kirigami.Heading {
            Layout.fillWidth: true
            level: 1
            text: i18n("macOS Music")
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            text: i18n("This is an improved fork of the Liquid Glass KDE widgets. It adds karaoke lyrics with voice indicators, artist logos and photos, refined glass surfaces and performance improvements.")
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            text: i18n("Original widgets by Jack Faith (jaxparrow07). Thank you for the foundation this fork builds on.")
        }

        Kirigami.Separator {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.largeSpacing
        }

        Kirigami.Heading {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            level: 3
            text: i18n("Author's config")
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            text: i18n("Applies the author's tuned settings for this widget: glass tint and blur, lyrics motion, voice bars and titles. Your API keys are not touched.")
        }

        QQC2.Button {
            text: i18n("Use author's config")
            icon.name: "document-properties"
            onClicked: page.applyAuthorPreset()
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            visible: page.applied
            text: i18n("Applied. Close this dialog with Cancel to keep it — pressing Apply would restore the values from before.")
        }
    }
}
