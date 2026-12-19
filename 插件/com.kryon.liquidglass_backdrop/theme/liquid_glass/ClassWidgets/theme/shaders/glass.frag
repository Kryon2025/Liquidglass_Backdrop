#version 440
// Liquid Glass — Class Widgets 2 theme shader.
//
// Samples the desktop backdrop behind the card (a crop of the wallpaper, or a
// live desktop capture supplied by the backdrop bridge) and bends it like a
// thick lens: edge displacement, chromatic fringing, frost, specular rim,
// adaptive white tint and a soft drop shadow.
//
// The texture is addressed in SCREEN coordinates (itemOrigin / cropOrigin /
// cropSize), so the crop is allowed to be clamped at the screen edge without
// dark fringes and without losing pixel alignment with the real backdrop.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec2  size;          // card size, logical px (pad excluded)
    float pad;           // transparent margin around the card, logical px
    float dpr;           // device pixel ratio
    float radius;        // corner radius, logical px
    float depth;         // refraction multiplier (0..3)
    float highlight;     // specular / rim intensity (0..2)
    float frost;         // blur amount multiplier (0..2)
    float aberration;    // chromatic fringing multiplier (0..2)
    vec4  tintColor;     // glass tint
    float tintAlpha;     // tint strength (0..1)
    float quality;       // 0 low, 1 medium, 2 high
    float shadowAlpha;   // drop shadow strength (0..1)
    float darkMode;      // 1.0 = dark theme, 0.0 = light theme
    vec2  itemOrigin;    // screen coords of the shader item's top-left
    vec2  cropOrigin;    // screen coords of the texture crop's top-left
    vec2  cropSize;      // size of the texture crop in logical px
    float whiten;        // extra white veil for a cleaner glass look (0..1)
    float liveAlpha;     // 0 = wallpaper still, 1 = live desktop capture
    float aaStrength;    // edge antialiasing scale (0.4 off .. 2 high)
};
layout(binding = 1) uniform sampler2D source;

float roundedBoxSdf(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - (halfSize - vec2(r));
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 res = (size + vec2(2.0 * pad)) * dpr;
    vec2 uv = clamp(qt_TexCoord0, vec2(0.0), vec2(1.0));
    vec2 p = uv * res;
    vec2 halfSize = max(size * dpr * 0.5, vec2(1.0));
    vec2 center = res * 0.5;
    float rad = min(radius * dpr, min(halfSize.x, halfSize.y));
    float sdf = roundedBoxSdf(p - center, halfSize, rad);

    float aa = max(0.25, aaStrength) / max(1.0, dpr);
    float inside = smoothstep(aa, -aa, sdf);

    // ---- outside: soft drop shadow --------------------------------------
    if (inside <= 0.0005) {
        float outD = max(sdf, 0.0);
        float shadowR = max(4.0, pad * dpr * 0.55);
        float yy = (p.y - center.y) / max(1.0, halfSize.y * dpr);
        float bias = 1.0 + 0.35 * clamp(yy, -1.0, 1.0);
        float wide = 1.0 - smoothstep(0.0, shadowR * 2.4, outD);
        float near = 1.0 - smoothstep(0.0, shadowR * 1.05, outD);
        float sh = (wide * 0.45 + near * 0.80) * bias;
        sh = pow(clamp(sh, 0.0, 1.0), 1.25);
        fragColor = vec4(0.0, 0.0, 0.0, sh * shadowAlpha * 0.30) * qt_Opacity;
        return;
    }

    // ---- lens normal & edge band ----------------------------------------
    float edgeD = max(-sdf, 0.0);
    float band = max(10.0, (14.0 + 14.0 * depth) * dpr);
    float smallSide = min(halfSize.x, halfSize.y);
    band = min(band, max(8.0 * dpr, smallSide * 0.28));
    float t = clamp(edgeD / band, 0.0, 1.0);
    float lens = pow(1.0 - t, 2.1);

    vec2 dir = (p - center) / max(halfSize, vec2(1.0));
    vec2 n = dir / max(length(dir), 1e-4);

    // ---- backdrop sampling (screen-space mapped) -------------------------
    vec2 cropSizePx = max(cropSize * dpr, vec2(1.0));
    vec2 texel = 1.0 / cropSizePx;
    vec2 screenPos = itemOrigin + p / dpr;

    float shiftPx = min(lens * (7.0 + 12.0 * depth) * dpr, smallSide * 0.14);
    vec2 sampleUv = (screenPos - n * (shiftPx / dpr) - cropOrigin) / cropSize;
    sampleUv = clamp(sampleUv, texel, vec2(1.0) - texel);

    float caPx = aberration * (0.5 + 1.6 * lens) * dpr;
    vec2 caUv = n * (caPx / dpr) / cropSize;

    vec3 col;
    if (quality > 1.5) {
        col.r = texture(source, clamp(sampleUv + caUv, texel, vec2(1.0) - texel)).r;
        col.g = texture(source, sampleUv).g;
        col.b = texture(source, clamp(sampleUv - caUv, texel, vec2(1.0) - texel)).b;
    } else {
        col = texture(source, sampleUv).rgb;
    }

    // ---- optional frost (only on the high tier) --------------------------
    if (quality > 1.5 && frost > 0.001) {
        float rPx = frost * (1.0 + 1.6 * lens) * 1.2 * dpr;
        vec2 o = (rPx / dpr) / cropSize;
        vec3 acc = col;
        acc += texture(source, clamp(sampleUv + vec2( o.x, 0.0), texel, vec2(1.0) - texel)).rgb;
        acc += texture(source, clamp(sampleUv + vec2(-o.x, 0.0), texel, vec2(1.0) - texel)).rgb;
        acc += texture(source, clamp(sampleUv + vec2(0.0,  o.y * 0.6), texel, vec2(1.0) - texel)).rgb;
        acc += texture(source, clamp(sampleUv + vec2(0.0, -o.y * 0.6), texel, vec2(1.0) - texel)).rgb;
        acc += texture(source, clamp(sampleUv + vec2( o.x,  o.y * 0.6) * 0.55, texel, vec2(1.0) - texel)).rgb;
        acc += texture(source, clamp(sampleUv + vec2(-o.x, -o.y * 0.6) * 0.55, texel, vec2(1.0) - texel)).rgb;
        col = acc / 7.0;
    }

    // ---- colour treatment: desaturate a little, lean white --------------
    float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
    // Keep a hint of the backdrop colour, but not the heavy blue wash.
    col = mix(vec3(lum), col, 0.74 - 0.30 * liveAlpha);
    col = clamp((col - 0.5) * 1.02 + 0.5, 0.0, 1.0);

    // Extra white veil: gives the milky "white glass" feel and improves text
    // contrast without making the card opaque.
    col = mix(col, vec3(1.0), clamp(whiten, 0.0, 0.6));
    col += vec3(0.010);

    // Adaptive tint: only lean harder on the tint where the backdrop would
    // otherwise fight the theme (bright backdrop in dark mode / dark backdrop
    // in light mode).
    float adapt = darkMode > 0.5
        ? smoothstep(0.32, 0.95, lum)
        : smoothstep(0.55, 0.08, lum);
    float a = clamp(tintAlpha + adapt * 0.16, 0.0, 0.85);
    a *= 1.0 - 0.05 * uv.y;
    col = mix(col, tintColor.rgb, a);

    float sheen = smoothstep(1.0, 0.0, uv.y) * 0.05
                + smoothstep(0.0, 0.35, uv.y) * 0.015;
    col += vec3(sheen);

    // ---- specular rim ---------------------------------------------------
    vec2 lightDir = normalize(vec2(-0.55, -0.95));
    float ndl = clamp(dot(n, lightDir), 0.0, 1.0);
    float rim = pow(1.0 - t, 4.0);
    float spec = rim * (0.35 + 0.65 * ndl) * highlight;
    col += vec3(spec) * 0.9;

    float line = smoothstep(1.6 * dpr * max(0.6, aaStrength), 0.0, edgeD);
    col = mix(col, vec3(1.0), line * (0.28 + 0.34 * ndl));

    fragColor = vec4(col, 1.0) * inside * qt_Opacity;
}