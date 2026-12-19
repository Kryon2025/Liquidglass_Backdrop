// GlassConfig.js — Liquid Glass theme shared runtime configuration.
// Loaded by GlassSurface.qml as a JS library (.pragma library) so every card
// shares one quality tier / wallpaper choice.
.pragma library

var initialized = false
var wallpaperPath = ""
var wallpaperCandidates = []
var candidateIndex = 0

var manualTier = -1        // -1 = auto, 0/1/2 = forced
var tier = 1               // start safe, the frame probe upgrades/downgrades
var decided = false

var depth = 0.5
var frost = 0.3
// Live desktop backdrop: requires the companion plugin. "auto"/true on by
// default when the plugin is present; set glass.live=false to force the
// wallpaper fallback.
var liveEnabled = true
var configLoaded = false

var _frames = []
var _targetFrames = 90

function bootstrap(homeUrl) {
    if (initialized)
        return
    initialized = true
    wallpaperCandidates = [
        homeUrl + "/AppData/Roaming/Microsoft/Windows/Themes/TranscodedWallpaper",
        "file:///C:/Windows/Web/Wallpaper/Windows/img19.jpg",
        "file:///C:/Windows/Web/Wallpaper/Windows/img20.jpg",
        "file:///C:/Windows/Web/Wallpaper/Windows/img18.jpg",
        ""
    ]
    candidateIndex = 0
    wallpaperPath = wallpaperCandidates[0]
}

function nextWallpaper() {
    candidateIndex += 1
    wallpaperPath = candidateIndex < wallpaperCandidates.length
        ? wallpaperCandidates[candidateIndex] : ""
    return wallpaperPath
}

function applyConfig(obj) {
    if (!obj || typeof obj !== "object")
        return
    configLoaded = true
    if (typeof obj.wallpaper === "string" && obj.wallpaper.length > 0) {
        wallpaperCandidates.unshift(obj.wallpaper)
        candidateIndex = 0
        wallpaperPath = wallpaperCandidates[0]
    }
    if (typeof obj.quality === "string") {
        var q = obj.quality.toLowerCase()
        if (q === "high") forceTier(2)
        else if (q === "medium") forceTier(1)
        else if (q === "low") forceTier(0)
    } else if (typeof obj.quality === "number") {
        forceTier(Math.max(0, Math.min(2, Math.round(obj.quality))))
    }
    if (typeof obj.depth === "number")
        depth = Math.max(0.0, Math.min(3.0, obj.depth))
    if (typeof obj.frost === "number")
        frost = Math.max(0.0, Math.min(2.0, obj.frost))
    if (typeof obj.live === "string") {
        var lv = obj.live.toLowerCase()
        liveEnabled = (lv === "on" || lv === "auto" || lv === "true")
    } else if (typeof obj.live === "boolean") {
        liveEnabled = obj.live
    }
}

function forceTier(value) {
    manualTier = Math.max(0, Math.min(2, Math.round(value)))
    tier = manualTier
    decided = true
}

// Called by each visible card with its measured frame time in milliseconds.
function reportFrame(ms) {
    if (decided || manualTier >= 0)
        return
    if (!(ms > 0) || ms > 120)   // ignore stalls (window hidden, first frame)
        return
    _frames.push(ms)
    if (_frames.length < _targetFrames)
        return
    _frames.sort(function(a, b) { return a - b })
    var median = _frames[Math.floor(_frames.length * 0.5)]
    var p90 = _frames[Math.floor(_frames.length * 0.9)]
    decided = true
    if (median < 18.0 && p90 < 32.0)
        tier = 2
    else if (median < 30.0 && p90 < 55.0)
        tier = 1
    else
        tier = 0
}

function resetProbe() {
    if (manualTier >= 0)
        return
    decided = false
    _frames = []
    tier = 1
}