import QtQuick
import Qt.labs.platform as LP
import RinUI
import ClassWidgets.Theme 1.0 as BaseTheme
import "../js/GlassConfig.js" as Glass

// Liquid Glass widget card.
//
// The card is painted by an inline GlassSurface component: a ShaderEffect that
// samples a pixel-exact crop of the desktop wallpaper behind it, bends it along
// the rounded edges like a thick lens (with chromatic fringing and a specular
// rim), then adds an adaptive tint so text stays readable on any wallpaper.
// Tier 0 (software rendering / very slow GPUs) never creates the shader.
BaseTheme.BaseWidget {
    id: root

    cornerRadius: Configs.data.preferences.widget_corner_radius
    backgroundColor: "transparent"
    borderColor: "transparent"
    borderWidth: 0

    backgroundArea: Item {
        anchors.fill: parent

        GlassSurface {
            anchors.fill: parent
            radius: root.cornerRadius
            dark: Theme.isDark()
            opacityFactor: Configs.data.preferences.opacity
            depth: Glass.depth
        }

    }

    component GlassSurface: Item {
        id: surface
    
        property real radius: 24
        property bool dark: false
        property real opacityFactor: (typeof Configs !== "undefined" && Configs && Configs.data)
            ? Configs.data.preferences.opacity : 0.8
        // Debug/testing hook: >= 0 overrides the computed tint alpha.
        property real tintOverride: -1
        property string wallpaperOverride: ""
    
        // Effective quality tier. Kept as a normal property (polled from the shared
        // JS config) because JS library variables do not emit change notifications.
        property int quality: Glass.tier
        property real depth: Glass.depth
        property real frost: Glass.frost
        property bool showShadow: false
        // Theme settings supplied by the companion plugin's settings page
        // (context property "LiquidGlassSettings"). Sentinel values mean
        // "no override, use GlassConfig.js defaults".
        property int qualitySetting: -1     // -1 auto, 0/1/2 forced
        property real depthSetting: -1
        property real frostSetting: -1
        property real whitenSetting: -2
        property real aaStrength: 1.0
        property bool settingsReady: false
    
        readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1.0
        readonly property real pad: Math.round(14 + 6 * Math.min(2.0, depth))
        readonly property bool shaderEnabled: quality > 0 && wpSource.length > 0

        // ---- optional live desktop backdrop (companion plugin) -----------
        // When the "Liquid Glass 实时背景桥" plugin is installed it exposes a
        // DesktopBackdrop context property and serves image://liquidglass.
        // Cards then sample the REAL desktop content behind them instead of
        // the wallpaper. The plugin only captures the union of the reported
        // card rectangles, so the cost stays low.
        property bool liveReady: false
        property bool liveAllowed: Glass.liveEnabled
        readonly property bool liveActive: liveReady && liveAllowed && quality > 0
        readonly property string liveId: "lg_" + Math.floor(Math.random() * 1000000000)
    
        // Screen-space position of the card's top-left corner.
        property real screenX: 0
        property real screenY: 0

        // The backdrop crop is clamped to the screen so cards touching the
        // screen edge never sample transparent pixels (that caused the dark
        // fringe along the top edge).
        readonly property real screenLeft: Screen.virtualX
        readonly property real screenTop: Screen.virtualY
        readonly property real itemX: screenX - pad
        readonly property real itemY: screenY - pad
        // Region of the backdrop texture in screen coordinates (whole screen
        // for the wallpaper, the captured union rect for live mode).
        readonly property real sourceLeft: liveActive ? DesktopBackdrop.regionX : screenLeft
        readonly property real sourceTop: liveActive ? DesktopBackdrop.regionY : screenTop
        readonly property real sourceW: liveActive ? Math.max(2, DesktopBackdrop.regionW) : Screen.width
        readonly property real sourceH: liveActive ? Math.max(2, DesktopBackdrop.regionH) : Screen.height
        readonly property real cropX: Math.max(sourceLeft, itemX)
        readonly property real cropY: Math.max(sourceTop, itemY)
        readonly property real cropW: Math.max(1, Math.min(sourceLeft + sourceW, itemX + width + 2 * pad) - cropX)
        readonly property real cropH: Math.max(1, Math.min(sourceTop + sourceH, itemY + height + 2 * pad) - cropY)
    
        property var wpCandidates: []
        property int wpIndex: 0
        property string wpSource: ""
    
        // 更清透的玻璃：深色用中性暗色 tint，浅色也只保留极轻的白色
        readonly property color tintColor: dark
            ? Qt.rgba(0.075, 0.085, 0.095, 1.0)
            : Qt.rgba(1.0, 1.0, 1.0, 1.0)
    
        // Extra white veil: keep it tiny by default so the backdrop stays
        // clearly visible (real transparent glass instead of milky white).
        property real whiten: whitenSetting >= 0
            ? whitenSetting
            : (dark ? 0.012 : 0.025)

        // Clearer glass: far less milky tint; sampled backdrop dominates.
        readonly property real baseTintAlpha: dark ? 0.07 : 0.055
        readonly property real tintAlpha: {
            if (tintOverride >= 0)
                return Math.min(1.0, tintOverride)
            var o = Math.max(0.0, Math.min(1.0, opacityFactor))
            return Math.min(0.72, baseTintAlpha * (0.45 + 0.55 * o))
        }
    
        // 着色器使用实体折射画面（实时抓屏或壁纸回退）；截图暂停抓屏时也保持不透明折射玻璃。
        readonly property real liveGlassOpacity: 1.0

        // ---- tier / config polling ------------------------------------------
        Timer {
            interval: 250
            repeat: true
            running: true
            onTriggered: {
                if (surface.quality !== Glass.tier)
                    surface.quality = Glass.tier
                if (Math.abs(surface.depth - Glass.depth) > 0.001)
                    surface.depth = Glass.depth
                if (Math.abs(surface.frost - Glass.frost) > 0.001)
                    surface.frost = Glass.frost
                if (!Glass.configLoaded)
                    surface.loadGlassConfig()
                var liveNow = (typeof DesktopBackdrop !== "undefined" && DesktopBackdrop
                               && DesktopBackdrop.ready) ? true : false
                if (surface.liveReady !== liveNow)
                    surface.liveReady = liveNow
                if (surface.liveAllowed !== Glass.liveEnabled)
                    surface.liveAllowed = Glass.liveEnabled

                // Companion-plugin settings override the JS defaults.
                var s = (typeof LiquidGlassSettings !== "undefined" && LiquidGlassSettings)
                    ? LiquidGlassSettings : null
                var sReady = s !== null && s.ready === true
                if (surface.settingsReady !== sReady)
                    surface.settingsReady = sReady
                if (sReady) {
                    var q = s.quality
                    var qs = (q === "low") ? 0 : (q === "medium") ? 1 : (q === "high") ? 2 : -1
                    if (surface.qualitySetting !== qs)
                        surface.qualitySetting = qs
                    var effQuality = qs >= 0 ? qs : Glass.tier
                    if (surface.quality !== effQuality)
                        surface.quality = effQuality
                    if (Math.abs(surface.depthSetting - s.depth) > 0.001)
                        surface.depthSetting = s.depth
                    if (Math.abs(surface.frostSetting - s.frost) > 0.001)
                        surface.frostSetting = s.frost
                    surface.depth = surface.depthSetting >= 0 ? surface.depthSetting : Glass.depth
                    surface.frost = surface.frostSetting >= 0 ? surface.frostSetting : Glass.frost
                    if (Math.abs(surface.whitenSetting - s.whiten) > 0.001)
                        surface.whitenSetting = s.whiten
                    var aa = s.aa === "off" ? 0.4 : (s.aa === "high" ? 2.0 : 1.0)
                    if (Math.abs(surface.aaStrength - aa) > 0.001)
                        surface.aaStrength = aa
                    if (surface.showShadow !== s.shadow)
                        surface.showShadow = s.shadow
                    var liveAllowed = Glass.liveEnabled && s.live
                    if (surface.liveAllowed !== liveAllowed)
                        surface.liveAllowed = liveAllowed
                } else {
                    var autoQuality = surface.qualitySetting >= 0 ? surface.qualitySetting : Glass.tier
                    if (surface.qualitySetting < 0 && surface.quality !== Glass.tier)
                        surface.quality = Glass.tier
                    if (surface.depthSetting < 0 && Math.abs(surface.depth - Glass.depth) > 0.001)
                        surface.depth = Glass.depth
                    if (surface.frostSetting < 0 && Math.abs(surface.frost - Glass.frost) > 0.001)
                        surface.frost = Glass.frost
                }
            }
        }
    
        FrameAnimation {
            // Measures real frame pacing on start-up; GlassConfig picks a tier
            // (downgrade when slow, upgrade when the machine comfortably keeps up).
            running: surface.visible && !Glass.decided && Glass.manualTier < 0
            onTriggered: Glass.reportFrame(frameTime * 1000.0)
        }
    
        // ---- fallback visuals (always present, sits under the shader) -------
        Rectangle {
            id: fallback
            anchors.fill: parent
            radius: surface.radius
            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: surface.dark
                        ? Qt.rgba(0.09, 0.095, 0.105, 0.82)
                        : Qt.rgba(1.0, 1.0, 1.0, 0.58)
                }
                GradientStop {
                    position: 1.0
                    color: surface.dark
                        ? Qt.rgba(0.05, 0.055, 0.065, 0.80)
                        : Qt.rgba(0.91, 0.93, 0.97, 0.42)
                }
            }
            border.width: 1
            border.color: surface.dark
                ? Qt.rgba(1.0, 1.0, 1.0, 0.22)
                : Qt.rgba(1.0, 1.0, 1.0, 0.95)
            opacity: 0.22 + 0.46 * Math.max(0.0, Math.min(1.0, surface.opacityFactor))
            // 着色器工作时完全交给着色器；实时透明模式下卡片需要真正的 alpha 透出桌面
            visible: !surface.shaderEnabled
        }
    
        Rectangle {
            anchors.fill: parent
            anchors.bottomMargin: parent.height * 0.55
            radius: surface.radius
            opacity: 0.30 * Math.max(0.0, Math.min(1.0, surface.opacityFactor))
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, surface.dark ? 0.10 : 0.55) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.0) }
            }
            visible: surface.quality === 0
        }
    
        // ---- wallpaper source -------------------------------------------------
        Image {
            id: wallpaper
            // Rendered only into the ShaderEffectSource FBO; never drawn on screen.
            visible: true
            asynchronous: !surface.liveActive
            smooth: true
            source: surface.liveActive
                ? "image://liquidglass/backdrop?f=" + DesktopBackdrop.revision
                : surface.wpSource
            cache: !surface.liveActive
            fillMode: surface.liveActive ? Image.Stretch : Image.PreserveAspectCrop
            width: Math.max(1, Math.round(surface.sourceW))
            height: Math.max(1, Math.round(surface.sourceH))
            // 1:1 logical mapping: image pixel 0 == source region origin.
            x: surface.sourceLeft - surface.screenX
            y: surface.sourceTop - surface.screenY
            onStatusChanged: {
                if (surface.liveActive)
                    return
                if (status === Image.Error) {
                    surface.wpIndex += 1
                    if (surface.wpIndex < surface.wpCandidates.length)
                        surface.wpSource = surface.wpCandidates[surface.wpIndex]
                    else
                        surface.wpSource = ""
                } else if (status === Image.Ready) {
                    surface.refreshGeometry(true)
                }
            }
        }
    
        ShaderEffectSource {
            id: backdrop
            sourceItem: wallpaper
            live: false
            hideSource: true
            recursive: false
            smooth: true
            visible: false
            sourceRect: Qt.rect(surface.cropX - surface.sourceLeft,
                                surface.cropY - surface.sourceTop,
                                surface.cropW,
                                surface.cropH)
            textureSize: Qt.size(Math.max(1, Math.round(surface.cropW * surface.dpr)),
                                 Math.max(1, Math.round(surface.cropH * surface.dpr)))
            onSourceRectChanged: scheduleUpdate()
            onTextureSizeChanged: scheduleUpdate()
        }
    
        // ---- the glass shader -------------------------------------------------
        ShaderEffect {
            id: glassShader
            anchors.fill: parent
            anchors.margins: -surface.pad
            visible: surface.shaderEnabled
            opacity: surface.liveGlassOpacity
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            property variant source: backdrop
            property vector2d size: Qt.vector2d(surface.width, surface.height)
            property real pad: surface.pad
            property real dpr: surface.dpr
            property real radius: surface.radius
            property real depth: surface.depth
            property real frost: surface.frost
            property real aberration: surface.quality > 1 ? 1.0 : 0.0
            property real highlight: 1.0
            property color tintColor: surface.tintColor
            property real tintAlpha: surface.tintAlpha
            property real quality: surface.quality
            property real shadowAlpha: surface.showShadow ? 1.0 : 0.0
            property real darkMode: surface.dark ? 1.0 : 0.0
            property vector2d itemOrigin: Qt.vector2d(surface.itemX, surface.itemY)
            property vector2d cropOrigin: Qt.vector2d(surface.cropX, surface.cropY)
            property vector2d cropSize: Qt.vector2d(surface.cropW, surface.cropH)
            property real whiten: surface.whiten
            property real aaStrength: surface.aaStrength
            property real liveAlpha: surface.liveActive ? 1.0 : 0.0
            vertexShader: Qt.resolvedUrl("../shaders/glass.vert.qsb")
            fragmentShader: Qt.resolvedUrl("../shaders/glass.frag.qsb")
        }
    
        // ---- configuration ---------------------------------------------------
        // cwtheme.json's "glass" block is read through the host's theme manager.
        // This is retried for a while because CWThemeManager.currentTheme can
        // still be empty when the first card is constructed.
        function loadGlassConfig() {
            try {
                if (typeof CWThemeManager === "undefined" || !CWThemeManager)
                    return
                var id = CWThemeManager.currentTheme
                if (!id)
                    return
                var meta = CWThemeManager.getThemeById(id)
                if (meta && meta.glass)
                    Glass.applyConfig(meta.glass)
            } catch (e) {
            }
        }

        // ---- geometry / position tracking ------------------------------------
        function refreshGeometry(force) {
            if (!surface.visible || surface.width <= 0 || surface.height <= 0)
                return
            var p = surface.mapToGlobal(0, 0)
            var moved = force === true
                || Math.abs(p.x - surface.screenX) > 0.4
                || Math.abs(p.y - surface.screenY) > 0.4
            if (moved) {
                surface.screenX = p.x
                surface.screenY = p.y
            }
            // The wallpaper is a static texture: refresh it explicitly whenever the
            // crop, the size, or the source image changes (live: false = cheap).
            // Report the card rect whenever the bridge plugin exists, even
            // before it is "ready": the first report is what makes it ready
            // (the plugin enables the capture-exclusion flag on demand).
            if (typeof DesktopBackdrop !== "undefined" && DesktopBackdrop
                    && surface.liveAllowed && surface.quality > 0) {
                if (surface.cropW >= 2 && surface.cropH >= 2)
                    DesktopBackdrop.reportRect(surface.liveId, surface.cropX, surface.cropY,
                                               surface.cropW, surface.cropH)
                else
                    DesktopBackdrop.dropRect(surface.liveId)
            }
            if (surface.shaderEnabled)
                backdrop.scheduleUpdate()
        }

        Connections {
            target: (typeof DesktopBackdrop !== "undefined" && DesktopBackdrop) ? DesktopBackdrop : null
            function onRevisionChanged() {
                if (surface.liveActive && surface.shaderEnabled)
                    backdrop.scheduleUpdate()
            }
        }

        Component.onDestruction: {
            if (typeof DesktopBackdrop !== "undefined" && DesktopBackdrop)
                DesktopBackdrop.dropRect(surface.liveId)
        }
    
        onShaderEnabledChanged: if (shaderEnabled) backdrop.scheduleUpdate()
        onVisibleChanged: if (visible && shaderEnabled) backdrop.scheduleUpdate()
        onWpSourceChanged: if (shaderEnabled) backdrop.scheduleUpdate()
    
        Timer {
            interval: 64
            repeat: true
            running: surface.visible && surface.shaderEnabled
            onTriggered: surface.refreshGeometry(false)
        }
    
        Component.onCompleted: {
            // Build wallpaper candidate list on the QML side (StandardPaths is
            // only reachable from QML, never from a .pragma library file).
            var home = ""
            try {
                home = LP.StandardPaths.writableLocation(LP.StandardPaths.HomeLocation)
            } catch (e) {
                home = ""
            }
            var list = []
            if (surface.wallpaperOverride && surface.wallpaperOverride.length > 0)
                list.push(surface.wallpaperOverride)
            if (home && home.length > 0)
                list.push(home + "/AppData/Roaming/Microsoft/Windows/Themes/TranscodedWallpaper")
            list.push("file:///C:/Windows/Web/Wallpaper/Windows/img19.jpg")
            list.push("file:///C:/Windows/Web/Wallpaper/Windows/img20.jpg")
            list.push("file:///C:/Windows/Web/Wallpaper/Windows/img18.jpg")
            surface.wpCandidates = list
            surface.wpSource = list.length > 0 ? list[0] : ""
    
            // Software rasterisers cannot run ShaderEffect at a usable speed.
            if (GraphicsInfo.api === GraphicsInfo.Software)
                Glass.forceTier(0)
    
    
            refreshGeometry(true)
        }
    }
}