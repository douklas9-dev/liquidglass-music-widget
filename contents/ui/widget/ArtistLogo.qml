// SPDX-License-Identifier: GPL-3.0-only

import QtQuick
import QtQuick.Effects
import QtQuick.Window

// Displays an official transparent artist logo preserving its natural aspect
// ratio, with a smooth fallback to MarqueeText when unavailable or loading.
// Preserves brand colors with a 3-tier contrast check:
//   1. Good contrast or dual-tone/outlined -> untouched
//   2. Low-contrast monochrome            -> colorized to foregroundColor
//   3. Low-contrast colored               -> soft optical backing halo
Item {
    id: root

    property string logoUrl: ""
    property string artistName: ""
    property var cachedBbox: null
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
    property bool compact: false

    signal bboxComputed(string url, var bbox)

    property bool _bboxWaitExpired: false
    property bool _arrivedFromCache: false
    Timer {
        id: _bboxWaitTimer
        interval: 320
        repeat: false
        onTriggered: root._bboxWaitExpired = true
    }

    readonly property bool _imageReady: logoEnabled && logoUrl !== "" && logoImage.status === Image.Ready
    // Show the logo once its ink bbox is trimmed (prevents uncropped-to-cropped
    // pop), OR immediately after cachedBbox is already known, OR after 320 ms
    // safety fallback if trimCanvas fails to paint.
    readonly property bool hasLogo: _imageReady && (_clipReady || _bboxWaitExpired)
    readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1

    property var _localBbox: null
    property string _localBboxUrl: ""
    // Captured once while sourceClipRect is empty (prevents binding loop
    // because Image.implicitWidth changes to sourceClipRect.width once clipped).
    property real _rawW: 800
    property real _rawH: 310
    property string _rawMeasuredUrl: ""

    readonly property var _effBbox: {
        // Prefer a bbox carrying luminance: rows persisted by older code
        // may lack lum/sat/darkFrac, which would silently disable the
        // contrast tiers below (raw dark logo on dark glass). A locally
        // re-measured bbox (same URL) outranks such a stale cache row.
        if (cachedBbox && cachedBbox.w > 0 && cachedBbox.h > 0
                && cachedBbox.lum !== undefined)
            return cachedBbox
        if (_localBboxUrl === logoUrl && _localBbox && _localBbox.w > 0 && _localBbox.h > 0)
            return _localBbox
        if (cachedBbox && cachedBbox.w > 0 && cachedBbox.h > 0)
            return cachedBbox
        return null
    }

    readonly property bool _clipReady: _effBbox !== null && _rawMeasuredUrl === logoUrl && _rawW > 0 && _rawH > 0

    readonly property rect _clipRect: {
        if (!_clipReady) return Qt.rect(0, 0, 0, 0)
        var x = Math.max(0, Math.floor(_effBbox.x * _rawW))
        var y = Math.max(0, Math.floor(_effBbox.y * _rawH))
        var w = Math.max(1, Math.min(_rawW - x, Math.ceil(_effBbox.w * _rawW)))
        var h = Math.max(1, Math.min(_rawH - y, Math.ceil(_effBbox.h * _rawH)))
        return Qt.rect(x, y, w, h)
    }

    readonly property real _inkAR: {
        if (_clipReady && _clipRect.width > 0 && _clipRect.height > 0)
            return _clipRect.width / _clipRect.height
        return _rawW / Math.max(1, _rawH)
    }

    readonly property real _fitW: {
        var mw = Math.max(1, maxWidth)
        var mh = Math.max(1, logoHeight)
        return Math.min(mw, mh * Math.max(0.25, _inkAR))
    }
    readonly property real _fitH: _fitW / Math.max(0.25, _inkAR)

    readonly property real _surfaceLum: 0.299 * foregroundColor.r
        + 0.587 * foregroundColor.g + 0.114 * foregroundColor.b
    readonly property bool _surfaceIsDark: _surfaceLum > 0.5

    // Approximate relative luminance of ink vs backing surface (WCAG-style).
    readonly property real _contrastRatio: {
        if (!_effBbox || _effBbox.lum === undefined) return 9.0
        var lInk = Math.max(0, Math.min(1, _effBbox.lum / 255.0))
        // Dark surface (glass dark / solid dark / cover scrim) vs light surface.
        var lSurf = _surfaceIsDark ? 0.06 : 0.86
        var hi = Math.max(lInk, lSurf)
        var lo = Math.min(lInk, lSurf)
        return (hi + 0.05) / (lo + 0.05)
    }
    readonly property bool _isDualTone: !!(_effBbox
        && _effBbox.darkFrac !== undefined && _effBbox.lightFrac !== undefined
        && _effBbox.darkFrac > 0.18 && _effBbox.lightFrac > 0.18)
    readonly property bool _isLowContrast: !!(_effBbox && !_isDualTone && _contrastRatio < 2.45)
    readonly property bool _isMonoLowContrast: _isLowContrast && (_effBbox.sat !== undefined && _effBbox.sat < 0.16)
    readonly property bool _isColoredLowContrast: _isLowContrast && !_isMonoLowContrast

    implicitWidth: hasLogo ? Math.ceil(_fitW) : (compact ? fallbackLabel.implicitWidth : fallbackText.implicitWidth)
    implicitHeight: hasLogo ? Math.ceil(_fitH) : (compact ? fallbackLabel.implicitHeight : fallbackText.height)

    onLogoUrlChanged: {
        _bboxWaitTimer.stop()
        _bboxWaitExpired = false
        _arrivedFromCache = (cachedBbox !== null && cachedBbox !== undefined && cachedBbox.w > 0)
        if (logoUrl !== _localBboxUrl) {
            _localBbox = null
            _localBboxUrl = ""
        }
        if (logoUrl !== _rawMeasuredUrl) {
            _rawMeasuredUrl = ""
            _rawW = 800
            _rawH = 310
        }
        _maybeMeasure()
    }
    onCachedBboxChanged: {
        if (cachedBbox && cachedBbox.w > 0)
            _arrivedFromCache = true
        _maybeMeasure()
    }

    function _maybeMeasure() {
        if (!logoEnabled || logoUrl === "")
            return
        if (cachedBbox && cachedBbox.w > 0 && cachedBbox.h > 0
                && cachedBbox.darkFrac !== undefined
                && cachedBbox.lum !== undefined)
            return
        if (_localBboxUrl === logoUrl && _localBbox !== null)
            return
        if (logoImage.status === Image.Ready) {
            _bboxWaitTimer.restart()
            trimCanvas.loadImage(logoUrl)
        }
    }

    // Standard full-width fallback text (single-artist mode).
    MarqueeText {
        id: fallbackText
        anchors.left: root.horizontalAlignment === Text.AlignLeft ? parent.left : undefined
        anchors.horizontalCenter: root.horizontalAlignment === Text.AlignHCenter ? parent.horizontalCenter : undefined
        anchors.verticalCenter: parent.verticalCenter
        width: root.maxWidth
        height: Math.max(11, Math.round(root.fontSize * 1.15)) + 4
        text: root.artistName || "—"
        fontSize: root.fontSize
        fontWeight: root.fontWeight
        fontFamily: root.fontFamily
        textColor: root.textColor
        horizontalAlignment: root.horizontalAlignment
        frozen: root.frozen
        scrollEnabled: true
        opacity: (!root.compact && !root.hasLogo) ? 1 : 0
        scale: (!root.compact && !root.hasLogo) ? 1.0 : 0.96
        transformOrigin: Item.Center
        visible: !root.compact && opacity > 0.005
        Behavior on opacity { NumberAnimation { duration: root._arrivedFromCache ? 110 : 200; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: root._arrivedFromCache ? 110 : 220; easing.type: Easing.OutCubic } }
    }

    // Compact elided fallback label (used inside multi-artist rows).
    Text {
        id: fallbackLabel
        anchors.verticalCenter: parent.verticalCenter
        anchors.horizontalCenter: root.horizontalAlignment === Text.AlignHCenter ? parent.horizontalCenter : undefined
        anchors.left: root.horizontalAlignment === Text.AlignLeft ? parent.left : undefined
        width: Math.min(implicitWidth, root.maxWidth)
        text: root.artistName || ""
        textFormat: Text.PlainText
        color: root.textColor
        font.pixelSize: root.fontSize
        font.weight: root.fontWeight
        font.family: root.fontFamily
        elide: Text.ElideRight
        maximumLineCount: 1
        opacity: (root.compact && !root.hasLogo) ? 1 : 0
        scale: (root.compact && !root.hasLogo) ? 1.0 : 0.96
        transformOrigin: Item.Center
        visible: root.compact && opacity > 0.005
        Behavior on opacity { NumberAnimation { duration: root._arrivedFromCache ? 110 : 200; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: root._arrivedFromCache ? 110 : 220; easing.type: Easing.OutCubic } }
    }

    Item {
        id: logoBox
        anchors.left: root.horizontalAlignment === Text.AlignLeft ? parent.left : undefined
        anchors.horizontalCenter: root.horizontalAlignment === Text.AlignHCenter ? parent.horizontalCenter : undefined
        anchors.verticalCenter: parent.verticalCenter
        width: root._fitW
        height: root._fitH
        opacity: root.hasLogo ? 1 : 0
        scale: root.hasLogo ? 1.0 : (root._arrivedFromCache ? 0.98 : 0.92)
        transformOrigin: Item.Center
        visible: root.logoEnabled && root.logoUrl !== "" && opacity > 0.005
        Behavior on opacity { NumberAnimation { duration: root._arrivedFromCache ? 120 : 280; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: root._arrivedFromCache ? 140 : 320; easing.type: Easing.OutQuart } }

        Image {
            id: logoImage
            anchors.fill: parent
            source: root.logoEnabled ? root.logoUrl : ""
            // Preserve natural aspect ratio (do not cap height to 310 for tall logos).
            // Decode size MUST stay constant per URL: sourceClipRect is
            // expressed in decoded-pixmap pixels, and _rawW/_rawH are
            // captured once from implicitWidth/Height. A fit-dependent
            // sourceSize re-decodes at a new size after the clip rect was
            // computed from the old one, cropping the logo to a wrong
            // band (huge middle slice of the letters). 1200 covers 2x
            // supersampling for any realistic logo slot (fanart logos
            // are 800px native; Apple editorial templates cap at 1000).
            sourceSize.width: 1200
            fillMode: Image.PreserveAspectFit
            sourceClipRect: root._clipReady ? root._clipRect : Qt.rect(0, 0, 0, 0)
            asynchronous: true
            smooth: true
            mipmap: true
            cache: true
            visible: !root._isLowContrast
            onStatusChanged: {
                if (status === Image.Ready) {
                    if (root._rawMeasuredUrl !== root.logoUrl && implicitWidth > 0 && implicitHeight > 0) {
                        root._rawW = implicitWidth
                        root._rawH = implicitHeight
                        root._rawMeasuredUrl = root.logoUrl
                    }
                    root._maybeMeasure()
                }
            }
        }

        // Tier 2: monochrome low-contrast logos -> clean foreground colorization.
        MultiEffect {
            anchors.fill: parent
            source: logoImage
            smooth: true
            colorization: 1.0
            colorizationColor: root.foregroundColor
            visible: root._isMonoLowContrast && logoImage.status === Image.Ready
        }

        // Tier 3: colored low-contrast logos -> preserve official colors, add
        // a subtle optical halo so dark navy / deep red / pastel wordmarks lift
        // cleanly off the glass or solid backdrop.
        MultiEffect {
            anchors.fill: parent
            source: logoImage
            smooth: true
            autoPaddingEnabled: true
            shadowEnabled: true
            shadowColor: root._surfaceIsDark ? Qt.rgba(1, 1, 1, 0.72) : Qt.rgba(0, 0, 0, 0.58)
            shadowBlur: 0.36
            shadowOpacity: 0.85
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
            visible: root._isColoredLowContrast && logoImage.status === Image.Ready
        }
    }

    // One-shot offscreen ink bounding box + contrast scanner.
    Canvas {
        id: trimCanvas
        width: 160
        height: Math.max(32, Math.min(160, Math.round(160 * root._rawH / Math.max(1, root._rawW))))
        visible: true
        opacity: 0

        // Qt 6's Canvas imageLoaded signal delivers no usable url argument
        // (verified: undefined); validate the current logoUrl instead.
        onImageLoaded: {
            if (root.logoUrl === "" || !isImageLoaded(root.logoUrl))
                return
            requestPaint()
        }

        onPaint: {
            var url = root.logoUrl
            if (!url || !isImageLoaded(url))
                return
            try {
                var cw = width
                var ch = height
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, cw, ch)
                ctx.drawImage(url, 0, 0, cw, ch)
                var data = ctx.getImageData(0, 0, cw, ch).data

                var minX = cw, minY = ch, maxX = -1, maxY = -1
                var lumSum = 0, satSum = 0, darkCount = 0, lightCount = 0, count = 0
                for (var y = 0; y < ch; y++) {
                    var row = y * cw * 4
                    for (var x = 0; x < cw; x++) {
                        var i = row + x * 4
                        var a = data[i + 3]
                        if (a > 24) {
                            if (x < minX) minX = x
                            if (x > maxX) maxX = x
                            if (y < minY) minY = y
                            if (y > maxY) maxY = y
                            var r = data[i] / 255
                            var g = data[i + 1] / 255
                            var b = data[i + 2] / 255
                            var mx = Math.max(r, g, b)
                            var mn = Math.min(r, g, b)
                            var l = (mx + mn) / 2
                            var s = mx === mn ? 0 : (l > 0.5 ? (mx - mn) / (2 - mx - mn) : (mx - mn) / (mx + mn))
                            var lum = 0.299 * data[i] + 0.587 * data[i + 1] + 0.114 * data[i + 2]
                            lumSum += lum
                            satSum += s
                            if (lum < 75) darkCount++
                            else if (lum > 180) lightCount++
                            count++
                        }
                    }
                }
                if (count === 0 || maxX <= minX || maxY <= minY)
                    return

                var padX = cw * 0.02
                var padY = ch * 0.02
                var nx0 = Math.max(0, (minX - padX) / cw)
                var ny0 = Math.max(0, (minY - padY) / ch)
                var nx1 = Math.min(1, (maxX + 1 + padX) / cw)
                var ny1 = Math.min(1, (maxY + 1 + padY) / ch)

                var bbox = {
                    x: nx0,
                    y: ny0,
                    w: Math.max(0.05, nx1 - nx0),
                    h: Math.max(0.05, ny1 - ny0),
                    lum: lumSum / count,
                    sat: satSum / count,
                    darkFrac: darkCount / count,
                    lightFrac: lightCount / count
                }
                root._localBboxUrl = url
                root._localBbox = bbox
                root.bboxComputed(url, bbox)
            } catch (e) {
                // Keep uncropped full image on any canvas read failure.
            }
        }
    }
}
