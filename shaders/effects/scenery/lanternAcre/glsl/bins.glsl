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
uniform float draft;
uniform float flame;
uniform sampler2D riceTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

float clockPhase() { return 6.28318530718*fract(time); }

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 shotEye() {
    float t = clockPhase();
    return vec3(0.774*(travel-0.5),1.282+0.321*(altitude-0.5)+0.066*sin(t),0.882*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0);
    if (eye.y<0.99) { eye.y = 0.55+0.1936/(1.43-eye.y); }
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float portrait = 1.0-smoothstep(0.631,1.466,resolution.x/resolution.y);
    vec2 p = turn((uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.131),0.013*sin(t*2.0));
    vec2 yz = turn(vec2(p.y,0.961+0.04*portrait),-0.009+0.018*cos(t+0.1)+0.051*portrait);
    vec2 xz = turn(vec2(p.x,yz.y),0.082*(travel-0.5)+0.119*portrait);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// Project a tight span of each parabolic leaf into a slope tile.
// The eye and its mirror each get exact 20-bit words per tile.
vec4 draw(vec2 pixel) {
    int panel = int(pixel.y)/96;
    int layer = panel%2;
    vec3 eye = camera();
    if (panel>=2) { eye.y = -eye.y; }
    vec2 lo = (floor(pixel)-vec2(64.0,48.0+96.0*float(panel)))/vec2(32.0,48.0);
    vec2 hi = lo+vec2(0.03125,0.020833334);
    int face = 0;
    if (rigChanged()) {
        vec2 size = vec2(32.0,48.0);
        vec2 tile = floor(pixel-vec2(0.0,96.0*float(panel)));
        vec2 block = floor(tile/size);
        face = int(block.x)+4*int(block.y);
        if (face>=6) { return vec4(0.0); }
        lo = 2.0*(tile-block*size)/size-vec2(1.0);
        hi = lo+vec2(2.0)/size;
    }
    vec4 words = vec4(0.0);
    for (int lane = 0; lane < 4; lane++) {
        uint bits = 0u;
        for (int j = 0; j < 20; j++) {
            int i = layer*80+lane*20+j;
            vec4 a = texelFetch(riceTex,ivec2(0,i),0);
            vec4 b = texelFetch(riceTex,ivec2(1,i),0);
            vec3 p = a.xyz-eye;
            if (rigChanged()) {
                // Include both ends and the apex of the world-space arc.
                vec3 tip = p+b.xyz-vec3(0.0,b.w,0.0);
                vec3 lowP = min(p,tip);
                vec3 highP = max(p,tip);
                float apex = sat(0.5*b.y/b.w);
                highP.y = p.y+apex*(b.y-apex*b.w);
                vec3 center = 0.5*(lowP+highP);
                vec3 halfSize = 0.5*(highP-lowP);
                float guard = 1.39*(a.w+0.0039)+0.0001;
                // Reflected rays bend at the water. Bound that angular
                // spread relative to the virtual eye used for binning.
                if (panel>=2) { guard += 0.012*(length(abs(center)+halfSize)+guard); }
                halfSize += vec3(guard);
                if (face>=4) { center = center.xzy; halfSize = halfSize.xzy; }
                else if (face>=2) { center = center.zyx; halfSize = halfSize.zyx; }
                if (face%2==1) { center.z = -center.z; }
                if (center.z< -halfSize.z) { continue; }
                vec2 gap = max(lo*center.z-center.xy,center.xy-hi*center.z);
                vec2 pad = halfSize.xy+max(abs(lo),abs(hi))*halfSize.z;
                if (gap.x<=pad.x && gap.y<=pad.y) { bits = bits | (1u<<uint(j)); }
                continue;
            }
            float r = a.w*1.29+0.004;
            float low = min(p.x-lo.x*p.z,p.x+b.x-lo.x*(p.z+b.z));
            float high = max(p.x-hi.x*p.z,p.x+b.x-hi.x*(p.z+b.z));
            if (low>r+0.03125*max(p.z,p.z+b.z) || high< -r-0.03125*max(p.z,p.z+b.z)) { continue; }
            float v = b.y-lo.y*b.z;
            float u = sat(0.5*v/b.w);
            float peak = p.y-lo.y*p.z+u*(v-u*b.w);
            float foot = p.y-hi.y*p.z+min(0.0,b.y-b.w-hi.y*b.z);
            if (peak>=-r && foot<=r) { bits = bits | (1u<<uint(j)); }
        }
        words[lane] = float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
