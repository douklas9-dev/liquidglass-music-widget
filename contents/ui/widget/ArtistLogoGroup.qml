// SPDX-License-Identifier: GPL-3.0-only

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects

// Renders either a single official artist logo (with MarqueeText fallback) or a
// balanced horizontal row of up to 2 collaborating artists separated by "×",
// plus a clean "+N" overflow badge for larger collaborations. An optional
// circular artist photo (Last.fm) may sit next to the logo(s).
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
    property color accentColor: foregroundColor
    // Full widget height (from layouts): lets the chooser pick a
    // placement that actually fits on screen (above / below / centered).
    property real viewportHeight: 0
    // Logo chooser state (driven by main.qml candidate gathering).
    property var chooserCandidates: []
    property int chooserChosenIdx: -1
    property bool chooserLoading: false

    signal bboxComputed(string artistKey, string url, var bbox)
    signal logoClicked(string artistKey, string artistName, int slotIdx)
    signal logoChosen(string artistKey, int choiceIdx)

    property bool _chooserOpen: false
    property bool _chooserAbove: true
    property bool _chooserCentered: false
    property string _chooserKey: ""
    property string _chooserName: ""
    property real _chooserAnchorX: 0

    function _openChooserFor(key, name, slot, anchorX) {
        _chooserKey = key
        _chooserName = name
        _chooserSlot = slot
        _chooserAnchorX = anchorX
        var sceneY = grp.mapToItem(null, 0, 0).y
        var estH = 196
        var aboveSpace = sceneY
        var belowSpace = viewportHeight > 0 ? (viewportHeight - sceneY - grp.height) : 9999
        _chooserAbove = aboveSpace >= estH
        _chooserCentered = !_chooserAbove && belowSpace < estH
        _chooserOpen = true
        logoClicked(key, name, slot)
    }
    function _closeChooser() {
        _chooserOpen = false
    }
    // Which logo segment sits under click x (group coords)? Works even
    // while the hover name overlay has hidden the logos themselves.
    function _segmentAtX(mx) {
        if (_isMulti && _visibleLogos.length > 0) {
            var rep = null
            for (var i = 0; i < multiRow.children.length; i++) {
                if (multiRow.children[i].itemAt !== undefined) {
                    rep = multiRow.children[i]
                    break
                }
            }
            var best = -1, bestDist = 1e9, bestC = mx
            for (var j = 0; j < _visibleLogos.length; j++) {
                var d = rep ? rep.itemAt(j) : null
                if (!d)
                    continue
                var c = d.mapToItem(grp, d.width / 2, d.height / 2)
                var dist = Math.abs(c.x - mx)
                if (dist < bestDist) {
                    bestDist = dist
                    best = j
                    bestC = c.x
                }
            }
            if (best >= 0) {
                var e = _visibleLogos[best]
                return { key: e.key || "", name: e.name || artistName,
                         slot: best, anchorX: bestC }
            }
        }
        var sk = (Array.isArray(logos) && logos.length === 1 && logos[0].key)
            ? logos[0].key : ""
        var sn = (Array.isArray(logos) && logos.length === 1 && logos[0].name)
            ? logos[0].name : artistName
        var sc = singleLogo.mapToItem(grp, singleLogo.width / 2, singleLogo.height / 2)
        return { key: sk, name: sn, slot: 0, anchorX: sc.x }
    }
    property int _chooserSlot: -1

    onArtistNameChanged: {
        if (_chooserOpen && artistName !== "" && artistName !== _chooserName)
            _closeChooser()
    }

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

        ArtistAvatar {
            visible: grp.artistThumbUrl !== "" && !grp._showHoverName
            sourceUrl: grp.artistThumbUrl
            width: grp._avatarD
            height: grp._avatarD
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
        width: grp.maxWidth - (grp.artistThumbUrl !== "" ? grp._avatarD + grp._rowSpacing : 0)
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

    // Collaborating artists row (2 items, balanced width & optical height + "+N").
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

        ArtistAvatar {
            visible: grp.artistThumbUrl !== "" && grp._hasAnyMultiLogo && !grp._showHoverName
            sourceUrl: grp.artistThumbUrl
            width: Math.max(16, Math.ceil(grp._slotLogoH))
            height: Math.max(16, Math.ceil(grp._slotLogoH))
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

    // One click layer over the whole logo area (below the popover and
    // its outside-catcher): opens the chooser for whichever segment is
    // under the cursor — including while the hover name overlay has
    // replaced the logos, where per-logo areas would be hidden/inert.
    MouseArea {
        anchors.fill: parent
        visible: grp.logoEnabled && grp.artistName !== ""
        z: 20
        cursorShape: Qt.PointingHandCursor
        onClicked: function(mouse) {
            var seg = grp._segmentAtX(mouse.x)
            grp._openChooserFor(seg.key, seg.name, seg.slot, seg.anchorX)
        }
    }

    // Outside-click catcher while the chooser is open.
    MouseArea {
        anchors.fill: parent
        visible: grp._chooserOpen
        z: 25
        onClicked: grp._closeChooser()
    }

    // Logo chooser popover: anchored above the clicked logo, macOS-style
    // material (flat card color + hairline), no heavy shadow.
    Item {
        id: logoChooser
        property bool _isLogoChooser: true
        z: 30
        visible: grp._chooserOpen
        opacity: visible ? 1 : 0
        scale: visible ? 1.0 : 0.96
        transformOrigin: grp._chooserAbove ? Item.Bottom
            : (grp._chooserCentered ? Item.Center : Item.Top)
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        width: Math.min(300, grp.width)
        height: (grp.chooserLoading || !grp.chooserCandidates || grp.chooserCandidates.length === 0) ? 92 : 176
        x: Math.max(4, Math.min(grp.width - width - 4, grp._chooserAnchorX - width / 2))
        y: grp._chooserCentered ? (grp.height - height) / 2
            : (grp._chooserAbove ? -height - 10 : grp.height + 10)

        Rectangle {
            anchors.fill: parent
            radius: 12
            color: Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g, grp.foregroundColor.b, 0.10)
            border.width: 1
            border.color: Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g, grp.foregroundColor.b, 0.16)
        }

        Column {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            Row {
                width: parent.width
                height: 24
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - autoChip.width - parent.spacing
                    text: i18n("Logo for %1", grp._chooserName !== "" ? grp._chooserName : grp.artistName)
                    color: grp.foregroundColor
                    font.family: grp.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Rectangle {
                    id: autoChip
                    anchors.verticalCenter: parent.verticalCenter
                    width: autoLabel.implicitWidth + 18
                    height: 22
                    radius: height / 2
                    color: grp.chooserChosenIdx < 0
                        ? Qt.rgba(grp.accentColor.r, grp.accentColor.g, grp.accentColor.b, 0.22)
                        : Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g, grp.foregroundColor.b, 0.08)
                    border.width: 1
                    border.color: grp.chooserChosenIdx < 0
                        ? Qt.rgba(grp.accentColor.r, grp.accentColor.g, grp.accentColor.b, 0.55)
                        : Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g, grp.foregroundColor.b, 0.16)

                    Text {
                        id: autoLabel
                        anchors.centerIn: parent
                        text: i18n("Automatic")
                        color: grp.foregroundColor
                        font.family: grp.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            grp.logoChosen(grp._chooserKey, -1)
                            grp._closeChooser()
                        }
                    }
                }
            }

            Flickable {
                width: parent.width
                height: parent.height - 32
                contentHeight: tileFlow.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Flow {
                    id: tileFlow
                    width: parent.width
                    spacing: 8
                    visible: !grp.chooserLoading && grp.chooserCandidates && grp.chooserCandidates.length > 0

                    Repeater {
                        id: candRepeater
                        model: grp.chooserCandidates || []

                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: 84
                            height: 56

                            Rectangle {
                                anchors.fill: parent
                                radius: 10
                                color: Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g,
                                               grp.foregroundColor.b, 0.06)
                                border.width: (grp.chooserChosenIdx === index) ? 2 : 1
                                border.color: (grp.chooserChosenIdx === index)
                                    ? grp.accentColor
                                    : Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g,
                                              grp.foregroundColor.b, 0.14)
                            }

                            Image {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 6
                                height: parent.height - 24
                                source: (modelData && modelData.url) ? modelData.url : ""
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                smooth: true
                                cache: true
                            }

                            Text {
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 4
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width - 8
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                text: {
                                    var src = (modelData && modelData.source) ? ("" + modelData.source) : ""
                                    var label = src === "apple" ? "Apple Music"
                                        : src === "fanart.tv" ? "Fanart.tv"
                                        : src === "theaudiodb" ? "TheAudioDB" : src
                                    if (src === "fanart.tv" && modelData && modelData.likes > 0)
                                        label += " · " + modelData.likes
                                    return label
                                }
                                color: grp.textColor
                                opacity: 0.75
                                font.family: grp.fontFamily
                                font.pixelSize: 8
                            }

                            Rectangle {
                                visible: grp.chooserChosenIdx === index
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 4
                                width: 16
                                height: 16
                                radius: height / 2
                                color: grp.accentColor

                                Text {
                                    anchors.centerIn: parent
                                    text: "✓"
                                    color: "white"
                                    font.pixelSize: 9
                                    font.weight: Font.Bold
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    grp.logoChosen(grp._chooserKey, index)
                                    grp._closeChooser()
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: grp.chooserLoading
                anchors.horizontalCenter: parent.horizontalCenter
                y: 44
                text: i18n("Searching logos…")
                color: grp.textColor
                opacity: 0.8
                font.family: grp.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
            }

            Text {
                visible: !grp.chooserLoading
                    && (!grp.chooserCandidates || grp.chooserCandidates.length === 0)
                anchors.horizontalCenter: parent.horizontalCenter
                y: 40
                width: parent.width - 16
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: i18n("No logos available — the artist name is shown instead")
                color: grp.textColor
                opacity: 0.8
                font.family: grp.fontFamily
                font.pixelSize: 11
            }
        }
    }

    component ArtistAvatar: Item {
        property string sourceUrl: ""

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
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            cache: true
        }
    }
}
