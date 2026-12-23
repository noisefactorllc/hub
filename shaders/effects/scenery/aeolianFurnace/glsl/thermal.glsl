#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float pitch;
uniform float heat;
uniform sampler2D landTex;
out vec4 fragColor;

// Filter vent temperature and mean elevation over a neighbourhood of the
// shared terrain. Preserve a lateral flux gradient for reflected firelight.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(128.0,68.0))*0.192;
    float tailZ = max(0.0,p.y-16.0);
    float v = min(16.0,p.y)+2.0*tailZ/(1.0+sqrt(1.0+1.28*tailZ));
    float spread = 1.0+0.063*max(0.0,p.y-9.0);
    float u = p.x/spread;
    float behind = max(0.0,-p.y-3.0);
    float lateral = max(0.0,abs(u)-13.0);
    if (behind>0.0) { v = -3.0-2.0*behind/(1.0+sqrt(1.0+4.16*behind)); }
    if (lateral>0.0) { u = sign(u)*(13.0+2.0*lateral/(1.0+sqrt(1.0+3.84*lateral))); }
    vec2 uv = vec2(u,v)/0.076+vec2(319.5,61.5);
    vec2 shape = vec2(1.0/spread,inversesqrt(1.0+1.28*tailZ));
    shape /= sqrt(vec2(1.0+3.84*lateral,1.0+4.16*behind));
    vec4 sum = vec4(0.0);
    for (int j = 0; j < 18; j++) {
        float a = float(j)*2.399963;
        vec2 delta = vec2(cos(a),sin(a));
        float radius = 1.1+float(j)*0.72;
        ivec2 at = ivec2(clamp(uv+delta*radius*shape+vec2(0.5),vec2(0.0,-128.0),vec2(639.0,511.0)))+ivec2(0,128);
        vec2 land = texelFetch(landTex,at,0).rg;
        sum += vec4(land,land.y*delta);
    }
    return sum/18.0;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
