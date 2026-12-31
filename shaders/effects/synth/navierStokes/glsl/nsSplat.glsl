#version 300 es

/*
 * Navier-Stokes external-force / source pass.
 * On first frame or reset, initialize velocity and dye from the layout or image. With an input texture, the luminance gradient drives a
 * continuous force and brightness contributes dye. State is stored in rgba16f, so velocity in
 * R,G is float — no encoding roundtrip — which avoids the precision-loss noise that bites at 8-bit.
 */

precision highp float;
precision highp int;

#include "shared/hash.glsl"
#include "shared/spawn.glsl"

uniform vec2 resolution;
uniform int seed;
uniform int layoutMode;
uniform float layoutScale;
uniform float layoutSpread;
uniform int layoutCount;
uniform float layoutRotation;
uniform float layoutOffsetX;
uniform float layoutOffsetY;
uniform float layoutJitter;
uniform float seedActive;
uniform float speed;
uniform float inputForce;
uniform float inputDye;
uniform bool resetState;

uniform sampler2D bufTex;
uniform sampler2D inputTex;

out vec4 fragColor;

float lum(vec3 c) {
    return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
}

void main() {
    ivec2 texSize = textureSize(bufTex, 0);
    vec2 fragCoord = gl_FragCoord.xy;
    vec2 uv = fragCoord / vec2(texSize);

    vec4 prev = texture(bufTex, uv);

    // First-frame buffer is all zeros (including A, which is initialized to 0 by the runtime).
    // We detect this and seed initial conditions on the first frame OR when the user hits reset.
    bool bufferEmpty = (prev.a == 0.0);
    if (resetState || bufferEmpty) {
        int mode = layoutMode == 13 && seedActive < 0.5 ? 0 : layoutMode;
        NmSpawn spawn = NmSpawn(mode, layoutScale, layoutSpread, layoutCount,
            layoutRotation, vec3(layoutOffsetX, layoutOffsetY, 0.0), layoutJitter, nm_seed_u32(seed));
        vec2 cellSize = 1.0 / vec2(texSize);
        if (mode == 13) {
            float dye = clamp(lum(textureLod(inputTex, uv, 0.0).rgb), 0.0, 1.0);
            float right = clamp(lum(textureLod(inputTex, uv + vec2(cellSize.x, 0.0), 0.0).rgb), 0.0, 1.0);
            float up = clamp(lum(textureLod(inputTex, uv + vec2(0.0, cellSize.y), 0.0).rgb), 0.0, 1.0);
            fragColor = vec4(right - dye, up - dye, dye, 1.0);
        } else {
            fragColor = vec4(nm_spawn_fluid_2d(uv, cellSize, spawn), 1.0);
        }
        return;
    }

    vec2 vel = prev.rg;
    float dye = prev.b;

    float dt = clamp(speed, 0.0, 200.0) * 0.0001;

    // Input-texture-driven additions.
    float iForce = clamp(inputForce, 0.0, 100.0) * 0.01;
    float iDye = clamp(inputDye, 0.0, 100.0) * 0.01;
    if (iForce > 0.0 || iDye > 0.0) {
        vec2 texel = 1.0 / vec2(texSize);
        float lc = lum(texture(inputTex, uv).rgb);
        float lr = lum(texture(inputTex, uv + vec2(texel.x, 0.0)).rgb);
        float lu = lum(texture(inputTex, uv + vec2(0.0, texel.y)).rgb);
        vec2 grad = vec2(lr - lc, lu - lc);
        vel += grad * iForce * 50.0;
        dye += lc * iDye * dt * 60.0;
    }

    dye = clamp(dye, 0.0, 2.0);

    fragColor = vec4(vel, dye, 1.0);
}
