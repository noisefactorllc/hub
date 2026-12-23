#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float canopy;
uniform float sunbeams;
uniform float leaves;
uniform float mist;
uniform float warmth;
uniform sampler2D rootTex;
uniform sampler2D casterTex;
out vec4 fragColor;

const float TAU = 6.28318530718;

float wrapMod(float x, float m) { return x - m * floor(x / m); }
// The same for whole numbers, safe where a device rounds the division.
float wrapCell(float x, float m) { return x - m * floor((x + 0.5) / m); }

// The whole cell a value belongs to.
ivec2 cellOf(vec2 p) { return ivec2(floor(p*vec2(71.0,83.0)+vec2(4.0,3.0))); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

// The same lean defines the visible silver stem and its light-space projection.
vec3 axis(vec4 plant) {
    vec2 k = plant.xz*vec2(1.0,0.0)+vec2(0.0,plant.w*53.0);
    return vec3(0.147*(hash21(cellOf(k))-0.5),1.0,0.123*(hash21(cellOf(k+vec2(7.3)))-0.5));
}
float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapCell(i.y,period);
    float y1 = wrapCell(i.y+1.0,period);
    return mix(mix(hash21(cellOf(vec2(i.x,y0))),hash21(cellOf(vec2(i.x+1.0,y0))),u.x),
               mix(hash21(cellOf(vec2(i.x,y1))),hash21(cellOf(vec2(i.x+1.0,y1))),u.x),u.y);
}

// Orthographic atlas perpendicular to the rising sun. Store the nearest
// occluder in light space separately from diffuse crown transmission.
vec4 draw(vec2 pixel) {
    vec2 q = vec2(pixel.y/16.0-7.0,pixel.x/22.0);
    float cover = -18.0;
    for (int block = 0; block<3; block++) {
        vec4 mask = texelFetch(casterTex,ivec2(int(pixel.x),block),0);
        for (int i = 0; i<4; i++) {
            int col = 4*block+i;
            uint bits = uint(mask[i]);
            for (int j = 0; j<16; j++) {
                if (bits==0u) { break; }
                uint keep = bits & (~bits+1u);
                int row = int(floatBitsToUint(float(keep))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 tree = texelFetch(rootTex,ivec2(col,row),0);
                float h = q.x+tree.x*0.48-tree.y;
                if (h<0.0 || h>10.3) { continue; }
                float dz = wrapMod(q.y+tree.x*0.79-tree.z+16.0,32.0)-16.0;
                vec3 lean = axis(tree);
                h /= (1.0-lean.x*0.48);
                float offset = dz-h*(lean.z-0.79*lean.x);
                float r = tree.w*(1.35-0.099*h);
                if (abs(offset)<r) { cover = max(cover,tree.x+lean.x*h); }
            }
        }
    }
    float t = TAU*fract(time);
    float bank = mappedNoise(q*vec2(0.369,0.28125),9.0);
    float tuft = mappedNoise(q*vec2(1.49,1.25)+vec2(0.08*sin(t)),40.0);
    float veil = mappedNoise(q*vec2(4.67,4.5)+vec2(0.16*cos(t)),144.0);
    float gaps = 0.41*bank+0.33*tuft+0.17*veil+0.09*hash21(cellOf(pixel));
    float light = smoothstep(0.304,0.507,gaps-0.164*canopy);
    return vec4(cover,light,bank,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
