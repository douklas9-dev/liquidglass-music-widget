// SPDX-License-Identifier: GPL-3.0-only

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Window

// Renders either a single official artist logo (with MarqueeText fallback) or a
// balanced horizontal row of up to 2 collaborating artists separated by "×",
// plus a clean "+N" overflow badge for larger collaborations. An optional
// circular artist photo (Deezer) may sit next to the logo(s).
Item {
    id: grp

    // Array of { key, name, url, bbox } entries resolved by main.qml.
    property var logos: []
    property string artistThumbUrl: ""
    property int extraArtistCount: 0
    property string extraArtistNames: ""
    property string artistName: ""
    property real maxWidth: width
    property real logoHeight: height
    property real fontSize: 12
    property int fontWeight: Font.Medium
    property string fontFamily: ""
    property color textColor: "#ffffff"
    property color foregroundColor: "#ffffff"
    property int horizontalAlignment: Text.AlignHCenter
    property bool frozen: false
    property bool logoEnabled: true

    signal bboxComputed(string artistKey, string url, var bbox)

    readonly property int _maxShown: 2
    readonly property bool _isMulti: logoEnabled && Array.isArray(logos) && logos.length >= 2
    readonly property int _overflowCount: {
        if (!_isMulti) return 0
        var hiddenFromSlice = Math.max(0, logos.length - _maxShown)
        return hiddenFromSlice + Math.max(0, extraArtistCount)
    }
    readonly property var _visibleLogos: _isMulti ? logos.slice(0, _maxShown) : []
    readonly property bool _hasAnyMultiLogo: {
        if (!_isMulti) return false
        for (var i = 0; i < _visibleLogos.length; i++) {
            if (_visibleLogos[i] && _visibleLogos[i].url && _visibleLogos[i].url !== "")
                return true
        }
        return false
    }
    readonly property bool hasAnyLogo: _isMulti ? _hasAnyMultiLogo : singleLogo.hasLogo

    readonly property real _sepW: Math.max(9, Math.round(logoHeight * 0.38))
    readonly property real _rowSpacing: Math.max(3, Math.round(logoHeight * 0.14))
    readonly property real _badgeW: _overflowCount > 0 ? Math.max(20, Math.round(logoHeight * 0.85)) : 0
    readonly property int _multiCount: _isMulti ? Math.max(1, _visibleLogos.length) : 1
    readonly property real _avatarD: artistThumbUrl !== ""
        ? Math.max(14, Math.min(Math.round(logoHeight * 0.85), Math.round(fontSize * 1.5)))
        : 0
    readonly property real _slotMaxW: {
        if (!_isMulti) return Math.max(1, maxWidth)
        var totalSep = (_multiCount - 1) * (_sepW + _rowSpacing * 2)
        var badgeReserve = _overflowCount > 0 ? (_badgeW + _rowSpacing) : 0
        var thumbReserve = artistThumbUrl !== "" ? (_avatarD + _rowSpacing) : 0
        return Math.max(22, (maxWidth - totalSep - badgeReserve - thumbReserve) / _multiCount)
    }
    readonly property real _slotLogoH: _multiCount >= 3 ? logoHeight * 0.78 : logoHeight * 0.88

    readonly property real displayHeight: {
        if (_hasAnyMultiLogo) return Math.max(16, Math.ceil(_slotLogoH))
        if (singleLogo.hasLogo) return Math.max(16, Math.ceil(singleLogo._fitH))
        return Math.max(11, Math.round(fontSize * 1.15)) + 4
    }

    // Full readable artist label for the hover pill (preserves "feat." /
    // commas when already present, otherwise appends extra names cleanly).
    readonly property string _hoverArtistText: {
        var base = (artistName || "").trim()
        var names = []
        if (Array.isArray(logos)) {
            for (var i = 0; i < logos.length; i++) {
                var nm = (logos[i] && logos[i].name) ? ("" + logos[i].name).trim() : ""
                if (nm !== "" && names.indexOf(nm) < 0) names.push(nm)
            }
        }
        if (base === "" && names.length > 0) {
            if (names.length === 1) base = names[0]
            else if (names.length === 2) base = i18n("%1 feat. %2", names[0], names[1])
            else base = i18n("%1 feat. %2", names[0], names.slice(1).join(", "))
        }
        var extra = (extraArtistNames || "").trim()
        if (extra !== "") {
            var baseLow = base.toLowerCase()
            var parts = extra.split(",")
            var missing = []
            for (var j = 0; j < parts.length; j++) {
                var p = parts[j].trim()
                if (p !== "" && baseLow.indexOf(p.toLowerCase()) < 0)
                    missing.push(p)
            }
            if (missing.length > 0) {
                var hasFeat = /\b(feat\.?|ft\.?|con|with)\b/i.test(base)
                base = hasFeat ? (base + ", " + missing.join(", "))
                    : i18n("%1 feat. %2", base, missing.join(", "))
            }
        }
        return base
    }

    implicitHeight: displayHeight
    height: displayHeight

    HoverHandler {
        id: grpHover
    }

    readonly property bool _showHoverName: grpHover.hovered && grp.hasAnyLogo
        && grp._hoverArtistText !== "" && !overflowHover.hovered

    // Single artist (or multi-artist where zero logos exist yet), with an
    // optional artist photo avatar leading the logo/name.
    Row {
        id: singleRow
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: grp.horizontalAlignment === Text.AlignLeft ? parent.left : undefined
        anchors.horizontalCenter: grp.horizontalAlignment === Text.AlignHCenter ? parent.horizontalCenter : undefined
        spacing: grp._rowSpacing

        // Left-aligned only: the avatar sits in the flow. On hover it
        // fades via opacity (never `visible`), so the Row never loses
        // its slot and nothing jumps sideways.
        ArtistAvatar {
            visible: grp.horizontalAlignment === Text.AlignLeft
                && grp.artistThumbUrl !== "" && grp._avatarD > 0
            opacity: (!grp._hasAnyMultiLogo && !grp._showHoverName) ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
            sourceUrl: grp.artistThumbUrl
            width: grp._avatarD
            height: grp._avatarD
            anchors.verticalCenter: parent.verticalCenter
        }

    ArtistLogo {
        id: singleLogo
        opacity: (!grp._hasAnyMultiLogo && !grp._showHoverName) ? 1 : 0
        scale: grp._showHoverName ? 0.96 : 1.0
        transformOrigin: Item.Center
        visible: opacity > 0.005
        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        anchors.verticalCenter: parent.verticalCenter
        // Center-aligned: the logo box spans the full group width so
        // the ink is ALWAYS centered (the avatar overlays beside it,
        // below). Left-aligned: reserve the in-flow avatar's slot.
        width: grp.maxWidth - (grp.horizontalAlignment === Text.AlignLeft
            && grp.artistThumbUrl !== "" ? grp._avatarD + grp._rowSpacing : 0)
        maxWidth: grp.maxWidth
        height: grp.logoHeight
        logoHeight: grp.logoHeight
        logoEnabled: grp.logoEnabled
        logoUrl: (Array.isArray(grp.logos) && grp.logos.length === 1 && grp.logos[0].url) ? grp.logos[0].url : ""
        cachedBbox: (Array.isArray(grp.logos) && grp.logos.length === 1) ? (grp.logos[0].bbox || null) : null
        artistName: grp.artistName
        fontSize: grp.fontSize
        fontWeight: grp.fontWeight
        fontFamily: grp.fontFamily
        textColor: grp.textColor
        foregroundColor: grp.foregroundColor
        horizontalAlignment: grp.horizontalAlignment
        frozen: grp.frozen
        onBboxComputed: function(url, bbox) {
            var k = (Array.isArray(grp.logos) && grp.logos.length === 1 && grp.logos[0].key) ? grp.logos[0].key : ""
            grp.bboxComputed(k, url, bbox)
        }
    }
    }

    // Center-aligned only: avatar OVERLAY left of the centered logo ink.
    // It never enters the Row flow, so the logo stays centered with or
    // without it, and hover (fade to the name) moves nothing.
    ArtistAvatar {
        visible: grp.horizontalAlignment === Text.AlignHCenter
            && grp.artistThumbUrl !== "" && grp._avatarD > 0
        opacity: (!grp._hasAnyMultiLogo && !grp._showHoverName) ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        sourceUrl: grp.artistThumbUrl
        width: grp._avatarD
        height: grp._avatarD
        anchors.verticalCenter: parent.verticalCenter
        x: Math.round((grp.width - singleLogo.implicitWidth) / 2
            - grp._rowSpacing - width)
    }

    // Collaborating artists row (2–3 items, balanced width & optical height + "+N").
    Row {
        id: multiRow
        opacity: (grp._hasAnyMultiLogo && !grp._showHoverName) ? 1 : 0
        scale: grp._showHoverName ? 0.96 : 1.0
        transformOrigin: Item.Center
        visible: opacity > 0.005
        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: grp.horizontalAlignment === Text.AlignLeft ? parent.left : undefined
        anchors.horizontalCenter: grp.horizontalAlignment === Text.AlignHCenter ? parent.horizontalCenter : undefined
        spacing: grp._rowSpacing

        // Left-aligned only, in flow; fades via opacity on hover so the
        // row never re-centers (center-aligned uses the overlay below).
        ArtistAvatar {
            visible: grp.horizontalAlignment === Text.AlignLeft
                && grp.artistThumbUrl !== "" && grp._hasAnyMultiLogo
            opacity: grp._showHoverName ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
            sourceUrl: grp.artistThumbUrl
            width: Math.max(16, Math.ceil(grp._slotLogoH))
            height: Math.max(16, Math.ceil(grp._slotLogoH))
            anchors.verticalCenter: parent.verticalCenter
        }

        Repeater {
            model: grp._hasAnyMultiLogo ? grp._visibleLogos : []

            delegate: Row {
                required property var modelData
                required property int index
                spacing: grp._rowSpacing
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    visible: index > 0
                    width: grp._sepW
                    anchors.verticalCenter: parent.verticalCenter
                    text: "×"
                    color: grp.textColor
                    opacity: 0.65
                    font.pixelSize: Math.max(9, Math.round(grp.logoHeight * 0.34))
                    font.weight: Font.Medium
                    font.family: grp.fontFamily
                    horizontalAlignment: Text.AlignHCenter
                }

                ArtistLogo {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(grp._slotMaxW, Math.max(22, implicitWidth))
                    height: Math.max(16, Math.ceil(grp._slotLogoH))
                    maxWidth: grp._slotMaxW
                    logoHeight: grp._slotLogoH
                    logoEnabled: grp.logoEnabled
                    logoUrl: (modelData && modelData.url) ? modelData.url : ""
                    cachedBbox: (modelData && modelData.bbox) ? modelData.bbox : null
                    artistName: (modelData && modelData.name) ? modelData.name : ""
                    fontSize: Math.max(8, Math.round(grp.fontSize * 0.86))
                    fontWeight: grp.fontWeight
                    fontFamily: grp.fontFamily
                    textColor: grp.textColor
                    foregroundColor: grp.foregroundColor
                    horizontalAlignment: Text.AlignHCenter
                    compact: true
                    onBboxComputed: function(url, bbox) {
                        grp.bboxComputed((modelData && modelData.key) ? modelData.key : "", url, bbox)
                    }
                }
            }
        }

        // Clean "+N" overflow pill for 4+ collaborating artists.
        Rectangle {
            id: overflowBadge
            visible: grp._overflowCount > 0
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(20, overflowLabel.implicitWidth + 10)
            height: Math.max(15, Math.round(grp._slotLogoH * 0.58))
            radius: height / 2
            color: Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g, grp.foregroundColor.b, 0.14)
            border.width: 1
            border.color: Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g, grp.foregroundColor.b, 0.20)

            Text {
                id: overflowLabel
                anchors.centerIn: parent
                text: i18nc("extra collaborating artists count", "+%1", grp._overflowCount)
                color: grp.textColor
                font.family: grp.fontFamily
                font.pixelSize: Math.max(8, Math.round(grp.fontSize * 0.78))
                font.weight: Font.DemiBold
            }

            HoverHandler { id: overflowHover }

            QQC2.ToolTip {
                visible: overflowHover.hovered && grp.extraArtistNames !== ""
                text: grp.extraArtistNames
                delay: 250
            }
        }
    }

    // Center-aligned only: avatar OVERLAY left of the centered multi-logo
    // row (whose slot calculation already reserves this space). Purely
    // positional — hover fades it in place, the row never moves.
    ArtistAvatar {
        visible: grp.horizontalAlignment === Text.AlignHCenter
            && grp.artistThumbUrl !== "" && grp._hasAnyMultiLogo
        opacity: grp._showHoverName ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        sourceUrl: grp.artistThumbUrl
        width: Math.max(16, Math.ceil(grp._slotLogoH))
        height: Math.max(16, Math.ceil(grp._slotLogoH))
        anchors.verticalCenter: parent.verticalCenter
        x: Math.round(multiRow.x - grp._rowSpacing - width)
    }

    // Direct in-place artist name overlay on hover: centered horizontally
    // and vertically over the exact same area occupied by the Artist Logo(s),
    // with zero pill/box and zero layout shift.
    Text {
        id: artistOverlayLabel
        z: 10
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: grp.horizontalAlignment === Text.AlignLeft ? parent.left : undefined
        anchors.horizontalCenter: grp.horizontalAlignment === Text.AlignHCenter ? parent.horizontalCenter : undefined
        width: grp.maxWidth
        text: grp._hoverArtistText
        textFormat: Text.PlainText
        horizontalAlignment: grp.horizontalAlignment
        elide: Text.ElideRight
        maximumLineCount: 1
        color: grp.textColor
        font.family: grp.fontFamily
        font.pixelSize: Math.max(10, Math.round(grp.fontSize))
        font.weight: grp.fontWeight
        opacity: grp._showHoverName ? 1 : 0
        scale: grp._showHoverName ? 1.0 : 0.96
        transformOrigin: Item.Center
        visible: opacity > 0.005
        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }

        component ArtistAvatar: Item {
        property string sourceUrl: ""
        readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1

        layer.enabled: sourceUrl !== ""
        layer.smooth: true
        layer.mipmap: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: avatarShape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        Rectangle {
            id: avatarShape
            anchors.fill: parent
            radius: height / 2
            color: "white"
            visible: false
        }

        Image {
            anchors.fill: parent
            source: parent.sourceUrl
            sourceSize.width: Math.min(Math.max(32, Math.ceil(parent.width * parent._dpr * 2)), 1600)
            sourceSize.height: Math.min(Math.max(32, Math.ceil(parent.height * parent._dpr * 2)), 1600)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            cache: true
        }
    }
}
