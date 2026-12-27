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

    // In-place logo browsing: click a logo (or its hover name) and the
    // logo comes back with prev/next arrows; arrows swipe through the
    // gathered candidates, clicking the logo again fixes the choice.
    property bool _browsing: false
    property string _browseKey: ""
    property string _browseName: ""
    property int _browseSlot: -1
    property int _browseIdx: -1
    property bool _browseAwaiting: false
    property bool _browseSawLoading: false
    property real _browseX: 0
    property real _browseY: 0
    property real _browseW: 0
    property real _browseH: 0
    property real _swipeProg: 1
    property int _swipeDir: 1

    NumberAnimation {
        id: swipeAnim
        target: grp
        property: "_swipeProg"
        from: 0
        to: 1
        duration: 240
        easing.type: Easing.OutCubic
    }

    function _currentSegmentUrl() {
        if (_isMulti) {
            var e = _visibleLogos[_browseSlot]
            return e ? (e.url || "") : ""
        }
        return (Array.isArray(logos) && logos.length === 1 && logos[0].url) ? logos[0].url : ""
    }

    function _resolveBrowseIdx() {
        if (!_browsing || _browseIdx >= 0 || chooserLoading)
            return
        if (!chooserCandidates || chooserCandidates.length === 0) {
            // Still waiting for the first candidate delivery (gather in
            // flight): stay in browse instead of exiting on the old
            // empty list. A completed empty gather exits below.
            if (_browseAwaiting && !_browseSawLoading)
                return
            _exitBrowse()
            return
        }
        _browseAwaiting = false
        if (chooserChosenIdx >= 0 && chooserCandidates[chooserChosenIdx]) {
            _browseIdx = chooserChosenIdx
            return
        }
        var cur = _currentSegmentUrl()
        for (var i = 0; i < chooserCandidates.length; i++) {
            if (chooserCandidates[i].url === cur) {
                _browseIdx = i
                return
            }
        }
        _browseIdx = 0
    }

    onChooserCandidatesChanged: _resolveBrowseIdx()
    onChooserLoadingChanged: {
        if (_browsing && chooserLoading)
            _browseSawLoading = true
        _resolveBrowseIdx()
    }

    // Fitted image rect (group coords) inside an ArtistLogo, so browse
    // arrows hug the actual logo image — not its full-width slot.
    function _imageRectOf(item) {
        var found = null
        function walk(it, d) {
            if (d > 8 || found)
                return
            for (var i = 0; i < it.children.length; i++) {
                var c = it.children[i]
                if (("" + c).indexOf("QQuickImage") >= 0
                        && c.paintedWidth > 0 && c.paintedHeight > 0
                        && c.source !== undefined && c.source !== "") {
                    var pt = c.mapToItem(grp, 0, 0)
                    found = { x: pt.x, y: pt.y, w: c.paintedWidth, h: c.paintedHeight }
                    return
                }
                walk(c, d + 1)
                if (found)
                    return
            }
        }
        walk(item, 0)
        return found
    }

    property var _browseItem: null

    function _sourceLabel(cand) {
        if (!cand)
            return ""
        var src = cand.source || ""
        var label = src === "apple" ? "Apple Music"
            : src === "fanart.tv" ? "Fanart.tv"
            : src === "theaudiodb" ? "TheAudioDB" : src
        if (src === "fanart.tv" && cand.likes > 0)
            label += " · " + cand.likes
        return label
    }

    // Re-measure once the browsed logo is visible again: at click time
    // the hover-name mode may have hidden/collapsed its row, so an
    // immediate mapToItem lands on the collapsed-row center instead of
    // the fitted image.
    function _captureBrowseRect() {
        var item = _browseItem
        if (!item)
            return
        var r = _imageRectOf(item)
        if (r) {
            _browseX = r.x
            _browseY = r.y
            _browseW = r.w
            _browseH = r.h
        } else {
            var c = item.mapToItem(grp, 0, 0)
            _browseX = c.x
            _browseY = c.y
            _browseW = item.width
            _browseH = item.height
        }
    }

    function _enterBrowse(key, name, slot) {
        _browseKey = key
        _browseName = name
        _browseSlot = slot
        _browseIdx = -1
        _browseAwaiting = true
        _browseSawLoading = chooserLoading
        _swipeProg = 1
        var item = null
        if (_isMulti) {
            var rep = null
            for (var i = 0; i < multiRow.children.length; i++) {
                if (multiRow.children[i].itemAt !== undefined) {
                    rep = multiRow.children[i]
                    break
                }
            }
            item = rep ? rep.itemAt(slot) : null
        }
        if (!item)
            item = singleLogo
        _browseItem = item
        if (item) {
            var c0 = item.mapToItem(grp, 0, 0)
            _browseX = c0.x
            _browseY = c0.y
            _browseW = item.width
            _browseH = item.height
        }
        _browsing = true
        logoClicked(key, name, slot)
        _resolveBrowseIdx()
        Qt.callLater(function() { grp._captureBrowseRect() })
    }

    function _exitBrowse() {
        browseExitTimer.stop()
        _browsing = false
        _browseIdx = -1
        _browseSlot = -1
        _browseAwaiting = false
        _browseSawLoading = false
    }

    function _confirmBrowse() {
        if (_browseIdx >= 0)
            logoChosen(_browseKey, _browseIdx)
        _exitBrowse()
    }

    function _cycleBrowse(step) {
        var n = chooserCandidates ? chooserCandidates.length : 0
        if (n <= 1 || _browseIdx < 0)
            return
        _swipeDir = step
        _browseIdx = (((_browseIdx + step) % n) + n) % n
        _swipeProg = 0
        swipeAnim.restart()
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

    onArtistNameChanged: {
        if (_browsing && artistName !== "" && artistName !== _browseName)
            _exitBrowse()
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

    // Leaving the group discards the browse, but deferred: pressing an
    // arrow grabs the mouse and makes the HoverHandler report "out"
    // transiently around the click.
    Timer {
        id: browseExitTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (grp._browsing && !grpHover.hovered)
                grp._exitBrowse()
        }
    }

    HoverHandler {
        id: grpHover
        onHoveredChanged: {
            if (!hovered && grp._browsing)
                browseExitTimer.restart()
            else if (hovered)
                browseExitTimer.stop()
        }
    }

    readonly property bool _showHoverName: grpHover.hovered && grp.hasAnyLogo
        && grp._hoverArtistText !== "" && !overflowHover.hovered && !_browsing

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
        opacity: ((!grp._hasAnyMultiLogo && !grp._showHoverName) ? 1 : 0)
            * ((grp._browsing && grp._browseSlot === 0 && grp._browseIdx >= 0) ? grp._swipeProg : 1)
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
        logoUrl: (grp._browsing && grp._browseSlot === 0 && grp._browseIdx >= 0
                && grp.chooserCandidates && grp.chooserCandidates[grp._browseIdx])
            ? grp.chooserCandidates[grp._browseIdx].url
            : ((Array.isArray(grp.logos) && grp.logos.length === 1 && grp.logos[0].url) ? grp.logos[0].url : "")
        transform: Translate {
            x: (grp._browsing && grp._browseSlot === 0 && grp._browseIdx >= 0)
                ? (1 - grp._swipeProg) * grp._swipeDir * 26 : 0
        }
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
                    opacity: (grp._browsing && grp._browseSlot === index && grp._browseIdx >= 0) ? grp._swipeProg : 1
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(grp._slotMaxW, Math.max(22, implicitWidth))
                    height: Math.max(16, Math.ceil(grp._slotLogoH))
                    maxWidth: grp._slotMaxW
                    logoHeight: grp._slotLogoH
                    logoEnabled: grp.logoEnabled
                    logoUrl: (grp._browsing && grp._browseSlot === index && grp._browseIdx >= 0
                            && grp.chooserCandidates && grp.chooserCandidates[grp._browseIdx])
                        ? grp.chooserCandidates[grp._browseIdx].url
                        : ((modelData && modelData.url) ? modelData.url : "")
                    transform: Translate {
                        x: (grp._browsing && grp._browseSlot === index && grp._browseIdx >= 0)
                            ? (1 - grp._swipeProg) * grp._swipeDir * 26 : 0
                    }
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
            if (grp._browsing) {
                grp._confirmBrowse()
                return
            }
            var seg = grp._segmentAtX(mouse.x)
            grp._enterBrowse(seg.key, seg.name, seg.slot)
        }
    }

    Text {
        z: 15
        visible: grp._browsing && grp._browseIdx >= 0
        x: grp._browseX + grp._browseW / 2 - width / 2
        y: grp._browseY + grp._browseH + 2
        width: Math.max(grp._browseW, 80)
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        maximumLineCount: 1
        text: grp._sourceLabel(grp.chooserCandidates && grp.chooserCandidates[grp._browseIdx]
            ? grp.chooserCandidates[grp._browseIdx] : null)
        color: grp.textColor
        opacity: 0.7
        font.family: grp.fontFamily
        font.pixelSize: 8
    }

    Item {
        id: browsePrevBtn
        z: 22
        visible: grp._browsing && grp.chooserCandidates && grp.chooserCandidates.length > 1
        x: grp._browseX + 4
        y: grp._browseY + (grp._browseH - height) / 2
        width: 26
        height: 26

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g, grp.foregroundColor.b, 0.18)
            border.width: 1
            border.color: Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g, grp.foregroundColor.b, 0.28)
        }
        Text {
            anchors.centerIn: parent
            text: "‹"
            color: grp.foregroundColor
            font.pixelSize: 16
            font.weight: Font.Bold
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: grp._cycleBrowse(-1)
        }
    }

    Item {
        id: browseNextBtn
        z: 22
        visible: grp._browsing && grp.chooserCandidates && grp.chooserCandidates.length > 1
        x: grp._browseX + grp._browseW - width - 4
        y: grp._browseY + (grp._browseH - height) / 2
        width: 26
        height: 26

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g, grp.foregroundColor.b, 0.18)
            border.width: 1
            border.color: Qt.rgba(grp.foregroundColor.r, grp.foregroundColor.g, grp.foregroundColor.b, 0.28)
        }
        Text {
            anchors.centerIn: parent
            text: "›"
            color: grp.foregroundColor
            font.pixelSize: 16
            font.weight: Font.Bold
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: grp._cycleBrowse(1)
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
