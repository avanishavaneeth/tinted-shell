#version 440
// Glass: refraction, dispersion, frost and rim light for any surface shape.
// The shape comes from the alpha of the surface itself, so S-curves and G2 corners work.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float fillAlpha;
    float bevel;      // width of the curved edge, px
    float bend;       // strongest refraction, px
    float frost;      // blur radius, px
    float dispersion; // colour fringe
    vec2 surfSize;    // surface size, px
    vec2 screenSize;
    vec2 wallSize;
    vec4 area;        // surface on screen: x, y, w, h
    vec4 flushEdge;   // left, top, right, bottom: 1 = joined to the screen edge
    vec4 rimColor;
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D wall;

float cover(vec2 uv, float soft) {
    if ((uv.x < 0.0 && flushEdge.x < 0.5) || (uv.y < 0.0 && flushEdge.y < 0.5) ||
        (uv.x > 1.0 && flushEdge.z < 0.5) || (uv.y > 1.0 && flushEdge.w < 0.5))
        return 0.0;
    return clamp(texture(source, clamp(uv, 0.0, 1.0), soft).a / fillAlpha, 0.0, 1.0);
}

// screen position -> wallpaper texture, cropped to fill like the wallpaper daemon
vec2 wallUv(vec2 p) {
    float s = max(screenSize.x / wallSize.x, screenSize.y / wallSize.y);
    vec2 shown = wallSize * s;
    return clamp((p + (shown - screenSize) * 0.5) / shown, 0.0, 1.0);
}

void main() {
    vec4 base = texture(source, qt_TexCoord0);
    float shape = clamp(base.a / fillAlpha, 0.0, 1.0);
    if (shape < 0.002) { fragColor = vec4(0.0); return; }

    float soft = clamp(log2(bevel / 5.0), 0.5, 2.5);
    vec2 grad = vec2(0.0);
    float miss = 0.0;
    for (int ring = 1; ring <= 3; ring++) {
        float r = bevel * float(ring) / 3.0;
        for (int i = 0; i < 16; i++) {
            float a = 0.392699 * float(i) + 0.130900 * float(ring);
            vec2 d = vec2(cos(a), sin(a));
            float m = 1.0 - cover(qt_TexCoord0 + d * r / surfSize, soft);
            grad += d * m;
            miss += m;
        }
    }
    float edge = clamp(miss / 48.0 * 2.3, 0.0, 1.0);
    vec2 n = length(grad) > 0.001 ? normalize(grad) : vec2(0.0);

    vec2 p = area.xy + qt_TexCoord0 * area.zw;
    vec2 off = -n * bend * edge * edge;       // a convex rim pulls in what lies further inside
    float blur = frost * (1.0 - 0.75 * edge); // the rim stays clear so the bend is visible

    vec3 col = vec3(0.0);
    for (int i = 0; i < 24; i++) {
        float a = 2.39996 * float(i);
        vec2 q = p + vec2(cos(a), sin(a)) * blur * sqrt((float(i) + 0.5) / 24.0);
        col.r += texture(wall, wallUv(q + off * (1.0 + dispersion)), 1.1).r;
        col.g += texture(wall, wallUv(q + off), 1.1).g;
        col.b += texture(wall, wallUv(q + off * (1.0 - dispersion)), 1.1).b;
    }
    col /= 24.0;
    col = mix(vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), col, 1.25);

    // Matugen tint: the colour the surface already had. The opacity slider sets how much.
    vec3 tint = base.rgb / max(base.a, 0.001);
    col = mix(col, tint, fillAlpha * 0.62);

    float rim = smoothstep(0.55, 1.0, edge);
    col = mix(col, rimColor.rgb, rim * 0.12);             // even rim, no direction
    vec2 c = (qt_TexCoord0 - 0.5) * 2.0;
    col += 0.01 * max(0.0, 1.0 - dot(c, c));              // 1% glow from the centre

    // break up colour banding in soft gradients
    col += (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0;

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0) * shape * qt_Opacity;
}
