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
out vec4 fragColor;

float wrapMod(float x, float m) { return x - m * floor(x / m); }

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
// Select shadow casters for each column of the sunlight atlas.
// Project the complete tapered shaft, including its lean in light space.
vec4 draw(vec2 pixel) {
    float z = pixel.x/22.0;
    vec4 mask = vec4(0.0);
    for (int i = 0; i<4; i++) {
        int col = int(pixel.y)*4+i;
        if (col>9) { break; }
        float bits = 0.0;
        for (int row = 15; row>=0; row--) {
            vec4 tree = texelFetch(rootTex,ivec2(col,row),0);
            vec3 lean = axis(tree);
            float dz = wrapMod(z+tree.x*0.79-tree.z+16.0,32.0)-16.0;
            float offset = 10.3*(lean.z-0.79*lean.x)/(1.0-0.48*lean.x);
            float clearance = min(dz,offset-dz);
            if (offset<0.0) { clearance = min(-dz,dz-offset); }
            bits = bits*2.0+step(-1.35*tree.w-0.0004,clearance);
        }
        mask[i] = bits;
    }
    return mask;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
