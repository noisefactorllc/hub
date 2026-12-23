#version 300 es
precision highp float;
precision highp sampler2D;

uniform sampler2D worldTex;
uniform vec2 resolution;
uniform float dialGlow;
uniform float sunbeams;

out vec4 fragColor;

vec3 softThresh(vec3 c, float th) {
    float l = max(c.r, max(c.g, c.b));
    return max(c - vec3(th * 0.70), vec3(0.0)) * smoothstep(th, th + 0.55, l);
}

void main() {
    vec2 uv = gl_FragCoord.xy / max(resolution * 0.5, vec2(1.0));
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    float th = mix(0.86, 0.70, clamp(dialGlow, 0.0, 1.0));
    vec3 acc = vec3(0.0);
    float wSum = 0.0;
    for (int j = -2; j <= 2; j++) {
        for (int i = -2; i <= 2; i++) {
            vec2 off = vec2(float(i), float(j)) * px * 3.4;
            float w = exp(-0.22 * float(i * i + j * j));
            vec3 s = texture(worldTex, clamp(uv + off, vec2(0.001), vec2(0.999))).rgb;
            acc += softThresh(s, th) * w;
            wSum += w;
        }
    }
    vec3 glow = acc / max(wSum, 0.0001);
    fragColor = vec4(glow * mix(vec3(1.06, 0.94, 0.76), vec3(1.14, 0.96, 0.72), clamp(sunbeams, 0.0, 1.0)), 1.0);
}
