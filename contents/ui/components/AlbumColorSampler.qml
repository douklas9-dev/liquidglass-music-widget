// SPDX-License-Identifier: GPL-3.0-only

import QtQuick

// Samples an album-art image into a tint / gradient / primary palette.
// Set artUrl, then call scheduleSample() to (re)sample after a delay;
// outputs update once the image has loaded and been painted. The
// generated gradient is deliberately dark, so isDark stays true.
Item {
    id: sampler

    property string artUrl: ""

    property color primaryColor: "#ffffff"
    property color tintColor: "#000000"
    property color gradientTopColor: "#1A1B1E"
    property color gradientBottomColor: "#0E0F11"
    property bool isDark: true
    property bool hasSampledColor: false

    property string _lastSampledUrl: ""

    // Forces a resample even when artUrl is unchanged (equivalent to music's reset+restart pair).
    function scheduleSample() {
        _lastSampledUrl = ""
        _resampleTimer.restart()
    }

    Timer {
        id: _resampleTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (sampler.artUrl !== "" && sampler.artUrl !== sampler._lastSampledUrl)
                sampleCanvas.requestPaint()
        }
    }

    function _hslToRgb(h, s, l) {
        var c = (1 - Math.abs(2 * l - 1)) * s
        var x = c * (1 - Math.abs((h * 6) % 2 - 1))
        var m = l - c / 2
        var r, g, b
        switch (Math.floor(h * 6) % 6) {
            case 0: r = c; g = x; b = 0; break
            case 1: r = x; g = c; b = 0; break
            case 2: r = 0; g = c; b = x; break
            case 3: r = 0; g = x; b = c; break
            case 4: r = x; g = 0; b = c; break
            case 5: r = c; g = 0; b = x; break
        }
        return Qt.rgba(r + m, g + m, b + m, 1.0)
    }

    function _rgbToHsl(r, g, b) {
        var mx = Math.max(r, g, b), mn = Math.min(r, g, b)
        var l = (mx + mn) / 2, s = 0, h = 0
        if (mx !== mn) {
            var dd = mx - mn
            s = l > 0.5 ? dd / (2 - mx - mn) : dd / (mx + mn)
            if (mx === r)      h = ((g - b) / dd + (g < b ? 6 : 0)) / 6
            else if (mx === g) h = ((b - r) / dd + 2) / 6
            else               h = ((r - g) / dd + 4) / 6
        }
        return { h: h, s: s, l: l }
    }

    onArtUrlChanged: {
        if (artUrl !== "") {
            sampleCanvas.loadImage(artUrl)
        } else {
            hasSampledColor = false
            tintColor = "#000000"
            gradientTopColor = "#1A1B1E"
            gradientBottomColor = "#0E0F11"
            primaryColor = "#ffffff"
            isDark = true
            _lastSampledUrl = ""
        }
    }

    Canvas {
        id: sampleCanvas
        width: 64
        height: 64
        visible: true
        opacity: 0

        Component.onCompleted: {
            if (sampler.artUrl !== "") loadImage(sampler.artUrl)
        }

        // Qt 6 delivers undefined as the imageLoaded url argument, so read
        // the pending artUrl and verify the image actually loaded.
        onImageLoaded: {
            var url = sampler.artUrl
            if (url === "" || url === sampler._lastSampledUrl || !isImageLoaded(url))
                return
            sampler._lastSampledUrl = url
            _resampleTimer.stop()
            requestPaint()
        }

        onPaint: {
            var url = sampler.artUrl
            if (!url || !isImageLoaded(url)) return

            var ctx = getContext("2d")
            ctx.reset()
            ctx.drawImage(url, 0, 0, 64, 64)

            var imgData = ctx.getImageData(0, 0, 64, 64)
            var d = imgData.data
            var pixels = []
            for (var i = 0; i < d.length; i += 4) {
                if (d[i+3] < 128) continue
                pixels.push([d[i], d[i+1], d[i+2]])
            }
            if (pixels.length === 0) return

            function medianCut(px, depth) {
                if (depth === 0 || px.length === 0) {
                    var rS = 0, gS = 0, bS = 0
                    for (var j = 0; j < px.length; j++) {
                        rS += px[j][0]; gS += px[j][1]; bS += px[j][2]
                    }
                    var n = px.length || 1
                    return [{ r: rS/n/255, g: gS/n/255, b: bS/n/255, count: px.length }]
                }

                var rMin = 255, rMax = 0, gMin = 255, gMax = 0, bMin = 255, bMax = 0
                for (var j = 0; j < px.length; j++) {
                    var p = px[j]
                    if (p[0] < rMin) rMin = p[0]; if (p[0] > rMax) rMax = p[0]
                    if (p[1] < gMin) gMin = p[1]; if (p[1] > gMax) gMax = p[1]
                    if (p[2] < bMin) bMin = p[2]; if (p[2] > bMax) bMax = p[2]
                }
                var rR = rMax - rMin, gR = gMax - gMin, bR = bMax - bMin
                var ch = rR >= gR && rR >= bR ? 0 : (gR >= bR ? 1 : 2)

                px.sort(function(a, b) { return a[ch] - b[ch] })
                var mid = Math.floor(px.length / 2)

                return medianCut(px.slice(0, mid), depth - 1)
                       .concat(medianCut(px.slice(mid), depth - 1))
            }

            var buckets = medianCut(pixels, 3)

            var accentIdx = 0, maxSat = -1
            for (var i = 0; i < buckets.length; i++) {
                var hsl = sampler._rgbToHsl(buckets[i].r, buckets[i].g, buckets[i].b)
                buckets[i].h = hsl.h; buckets[i].s = hsl.s; buckets[i].l = hsl.l
                buckets[i].lum = 0.299 * buckets[i].r + 0.587 * buckets[i].g + 0.114 * buckets[i].b
                var score = hsl.s * (0.3 + 0.7 * (1 - Math.abs(2 * hsl.l - 1)))
                if (score > maxSat) { maxSat = score; accentIdx = i }
            }

            var sorted = buckets.slice().sort(function(a, b) { return b.count - a.count })
            var dominant = sorted[0]
            var secondary = sorted.length > 1 ? sorted[1] : sorted[0]
            var accent = buckets[accentIdx]

            var avgSat = 0
            for (var j = 0; j < buckets.length; j++)
                avgSat += buckets[j].s
            avgSat /= buckets.length
            var isMono = avgSat < 0.12

            if (isMono) {
                sampler.tintColor = sampler._hslToRgb(0, 0, Math.min(dominant.l, 0.30))
                sampler.gradientTopColor = sampler._hslToRgb(0, 0, 0.15 + dominant.l * 0.35)
                sampler.gradientBottomColor = sampler._hslToRgb(0, 0, 0.06 + dominant.l * 0.20)
                sampler.primaryColor = Qt.rgba(1, 1, 1, 1)
            } else {
                sampler.tintColor = sampler._hslToRgb(accent.h,
                    Math.min(accent.s, 0.5),
                    Math.min(accent.l, 0.30))
                sampler.gradientTopColor = sampler._hslToRgb(dominant.h,
                    Math.max(dominant.s, 0.30),
                    0.15 + dominant.l * 0.35)
                sampler.gradientBottomColor = sampler._hslToRgb(
                    secondary.h !== dominant.h ? secondary.h : dominant.h,
                    Math.max(secondary.s, 0.25),
                    0.06 + secondary.l * 0.20)
                sampler.primaryColor = sampler._hslToRgb(accent.h,
                    Math.max(accent.s, 0.55),
                    Math.max(accent.l, 0.75))
            }

            // The generated solid gradient is deliberately dark even when
            // the source cover is bright, so its content must stay light.
            sampler.isDark = true
            sampler.hasSampledColor = true
        }
    }
}
