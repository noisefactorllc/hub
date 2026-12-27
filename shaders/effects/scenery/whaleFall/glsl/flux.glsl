#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float erosion;
uniform float vents;
uniform float current;
uniform float plumes;
uniform float sunlight;
uniform float focus;
uniform float snow;
uniform sampler2D beamTex;
out vec4 fragColor;

// Sum overlapping refracted bundles at two depths. A finite solar disk
// and the receiver footprint keep the focal ridges from diverging.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(1.0))/5.0;
    // A deeper receiver sees a wider footprint. Fade both integration
    // boundaries before a pencil can leave the gather on a cell crossing.
    ivec2 startCell = ivec2(floor(p))+ivec2(48,72);
    vec2 point = fract(p)-vec2(0.5);
    float level0 = 0.0;
    for (int j = 0; j<49; j++) {
        ivec2 shift = ivec2(j%7,j/7)-ivec2(3);
        ivec2 at = startCell+shift;
        ivec2 ij = ivec2(at.x%48,at.y%72+0);
        vec4 focal = texelFetch(beamTex,ij,0);
        vec2 q = point-vec2(shift);
        vec2 d = q-focal.xy;
        float r2 = dot(d,d);
        if (r2>14.44) { continue; }
        vec3 form = texelFetch(beamTex,ij+ivec2(48,0),0).xyz;
        float w = dot(form,vec3(d.x*d.x,d.x*d.y,d.y*d.y));
        float edge = 1.0-smoothstep(2.5,3.5,max(abs(q.x),abs(q.y)));
        level0 += focal.z*exp(w)*edge*(1.0-smoothstep(8.41,14.44,r2));
    }
    float level1 = 0.0;
    for (int j = 0; j<169; j++) {
        ivec2 shift = ivec2(j%13,j/13)-ivec2(6);
        ivec2 at = startCell+shift;
        ivec2 ij = ivec2(at.x%48,at.y%72+72);
        vec4 focal = texelFetch(beamTex,ij,0);
        vec2 q = point-vec2(shift);
        vec2 d = q-focal.xy;
        float r2 = dot(d,d);
        if (r2>14.44) { continue; }
        vec3 form = texelFetch(beamTex,ij+ivec2(48,0),0).xyz;
        float w = dot(form,vec3(d.x*d.x,d.x*d.y,d.y*d.y));
        float edge = 1.0-smoothstep(5.5,6.5,max(abs(q.x),abs(q.y)));
        level1 += focal.z*exp(w)*edge*(1.0-smoothstep(8.41,14.44,r2));
    }
    return vec4(level0,level1,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
