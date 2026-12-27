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
uniform float pulse;
uniform float tide;
uniform float radiance;
uniform float sunlight;
uniform float coral;
uniform float particles;
uniform float focus;
uniform highp sampler2D beamTex;
uniform highp sampler2D pencilTex;
out vec4 fragColor;

// The near and deep receiver planes use the same refracted conics.
// Only expand pencils that can illuminate this tile.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(1.0))/5.0;
    ivec2 origin = ivec2(floor(p))+ivec2(48,72);
    ivec2 tile = ivec2(origin.x%48,origin.y%72);
    vec2 point = fract(p)-vec2(0.5);
    vec2 sum = vec2(0.0);
    for (int g = 0; g<4; g++) {
        vec4 field = texelFetch(pencilTex,tile+ivec2(0,72*g),0);
        int layer = min(1,g);
        int start = max(0,g-1)*84;
        int width = 9+6*layer;
        float border = float(width)*0.5;
        for (int k = 0; k<4; k++) {
            uint bits = uint(field[k]);
            for (int j = 0; j<21; j++) {
                if (bits==0u) { break; }
                uint low = bits&(0u-bits);
                int index = start+21*k+int(floatBitsToUint(float(low))>>23u)-127;
                bits = bits&(bits-1u);
                ivec2 shift = ivec2(index%width,index/width)-ivec2(width/2);
                ivec2 at = origin+shift;
                ivec2 ij = ivec2(at.x%48,at.y%72+72*layer);
                vec4 focal = texelFetch(beamTex,ij,0);
                vec2 q = point-vec2(shift);
                vec2 v = q-focal.xy;
                float r2 = dot(v,v);
                if (r2>14.44) { continue; }
                vec3 form = texelFetch(beamTex,ij+ivec2(48,0),0).xyz;
                float w = dot(form,vec3(v.x*v.x,v.x*v.y,v.y*v.y));
                float edge = 1.0-smoothstep(border-1.0,border,max(abs(q.x),abs(q.y)));
                sum[layer] += focal.z*exp(w)*edge*(1.0-smoothstep(8.41,14.44,r2));
            }
        }
    }
    return vec4(sum,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
