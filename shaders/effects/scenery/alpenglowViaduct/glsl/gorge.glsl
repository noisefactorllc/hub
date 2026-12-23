#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float alpenglow;
uniform float lamps;
uniform float mist;
uniform float pines;
uniform float dusk;
out vec4 fragColor;

float hash21(ivec2 p) {
    vec2 uv = vec2((((p+ivec2(1000000000))%ivec2(1000000))*1031)%ivec2(1000000))*0.000001;
    vec3 p3 = uv.xyx;
    // Bound each stage before reducing. A contracted dot product can
    // otherwise move a stone or a tree across the cell boundary.
    vec3 term = min(p3*(p3.yzx+vec3(33.33)),vec3(35.0));
    float pair = min(term.x+term.y,70.0);
    p3 += vec3(min(pair+term.z,105.0));
    return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(mix(hash21(ivec2(roundEven((i)*100.0))), hash21(ivec2(roundEven((i + vec2(1.0, 0.0))*100.0))), u.x),
               mix(hash21(ivec2(roundEven((i + vec2(0.0, 1.0))*100.0))), hash21(ivec2(roundEven((i + vec2(1.0, 1.0))*100.0))), u.x), u.y);
}

float fbm4(vec2 coord) {
    vec2 q = coord;
    float s = 0.0;
    float a = 0.53;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80*q.x+0.60*q.y,0.80*q.y-0.60*q.x)*2.03+vec2(13.7,9.3);
        a *= 0.48;
    }
    return s;
}

float viaductX(float z) {
    return 1.7 + 0.012 * z * z;
}

float ridgeFbm4(vec2 q) {
    vec2 p = q;
    float s = 0.0;
    float a = 0.52;
    float w = 1.0;
    for (int i = 0; i < 4; i++) {
        float n = 1.0 - abs(2.0 * noise2(p) - 1.0);
        n = n * n * w;
        w = clamp(n * 1.75, 0.20, 1.0);
        s += a * n;
        p = vec2(1.66 * p.x - 1.22 * p.y, 1.22 * p.x + 1.66 * p.y) + vec2(11.3, -7.7);
        a *= 0.48;
    }
    return s;
}

// Distant 3D Dolomite mountain range elevation in canyon-aligned coordinates (u = right, v = forward depth).
// Prebaked into gorgeTex.w over u in [-160, 160], v in [92, 284].
float dolomiteHeight(vec2 uv) {
    float u = uv.x;
    float v = uv.y;

    // Left-center monumental serrated Dolomite massif (broad ridge descending smoothly down-right into the V-valley).
    vec2 dMain = vec2((u + 38.0) / 34.0, (v - 168.0) / 28.0);
    float mMain = 39.5 * exp(-pow(dot(dMain, dMain) + 0.001, 0.74));

    vec2 dLeft = vec2((u + 74.0) / 30.0, (v - 178.0) / 30.0);
    float mLeft = 36.5 * exp(-pow(dot(dLeft, dLeft) + 0.001, 0.74));

    vec2 dMidRidge = vec2((u + 14.0) / 26.0, (v - 162.0) / 22.0);
    float mMidRidge = 25.0 * exp(-pow(dot(dMidRidge, dMidRidge) + 0.001, 0.78));

    // Further center-right iconic sunlit Dolomite cathedral spire framed cleanly inside the valley notch.
    vec2 dSpire = vec2((u - 21.0) / 21.0, (v - 224.0) / 24.0);
    float mSpire = 45.5 * exp(-pow(dot(dSpire, dSpire) + 0.001, 0.70));

    vec2 dSpireL = vec2((u - 1.0) / 17.0, (v - 232.0) / 22.0);
    float mSpireL = 34.5 * exp(-pow(dot(dSpireL, dSpireL) + 0.001, 0.74));

    // Far-right alpine peak shoulder peeking gently behind the forested right cliff crest.
    vec2 dFarR = vec2((u - 92.0) / 34.0, (v - 196.0) / 30.0);
    float mFarR = 39.0 * exp(-pow(dot(dFarR, dFarR) + 0.001, 0.76));

    float basePeak = max(max(mMain, max(mLeft, mMidRidge)), max(max(mSpire, mSpireL), mFarR));
    if (basePeak < 1.5) { return 3.0; }

    // Sharp jagged limestone arêtes, oblique strata crags, and deeply carved vertical couloir chutes.
    vec2 cragUV = vec2(u * 0.046 + v * 0.015, v * 0.040 - u * 0.018);
    float ridgeA = ridgeFbm4(cragUV + vec2(2.4, -1.7));
    float ridgeB = ridgeFbm4(cragUV * 2.55 + vec2(ridgeA * 0.92, -ridgeA * 0.72));
    float ridgeC = 1.0 - abs(2.0 * noise2(cragUV * 6.2 + vec2(ridgeB * 1.1)) - 1.0);

    // Narrow jagged scree gullies and steep snow couloirs slicing down the rock flanks.
    float chuteA = abs(noise2(vec2(u * 0.17 + ridgeA * 2.4, v * 0.055)) - 0.5);
    float chuteB = abs(noise2(vec2(u * 0.34 - ridgeB * 1.9, v * 0.11 + 4.2)) - 0.5);
    float gullyCarve = (1.0 - smoothstep(0.015, 0.13, chuteA)) * 5.8
                     + (1.0 - smoothstep(0.012, 0.09, chuteB)) * 2.6;
    gullyCarve *= smoothstep(10.0, 32.0, basePeak);

    float cragLift = (ridgeA * 0.52 + ridgeB * 0.33 + ridgeC * ridgeC * 0.15 - 0.34) * 20.5 * smoothstep(5.0, 28.0, basePeak);
    return 3.0 + basePeak + cragLift - gullyCarve;
}

// The deck crosses a hanging valley. Store the floor and crest in plan view,
// the fractured escarpment in elevation, so the stone can overhang the track.
vec4 draw(vec2 samplePoint) {
    vec2 pixel = (samplePoint-vec2(0.0,96.0))*vec2(1.25,1.33333333);
    vec2 xz = pixel * vec2(0.16,0.16) - vec2(66.0,40.0);
    float x = xz.x;
    float z = xz.y;
    float valley = abs(z - 3.0*sin(0.14*x+0.8));
    float slope = fbm4(xz*0.105);
    float folds = abs(2.0*fbm4(xz*vec2(0.24,0.13)+vec2(0.0,slope))-1.0);
    float lip = smoothstep(11.0,24.0,-z + (slope-0.48)*4.3 + 1.3*cos(x*0.56));
    lip *= 1.0-0.67*smoothstep(8.0,24.0,x);
    float moraine = smoothstep(5.0,24.0,valley + 3.2*folds) * smoothstep(1.5,24.0,-x);
    float h = -4.5+min(4.0,valley*0.26)+1.7*(slope-0.5)+1.1*folds+0.81*max(0.0,fbm4(xz*2.2)-0.4)*smoothstep(0.08,1.6,valley);
    h += (13.5+6.0*(slope-0.4)+1.2*folds)*lip + moraine*(12.8+3.5*slope)*(1.0-0.96*lip);
    // A hanging spur behind the arches. The stream narrows and turns
    // behind its toe, leaving a second treeline visible through the pass.
    float spine = 6.5+sin(x*0.18+0.76)*3.5+3.0*(slope-0.42);
    float spur = smoothstep(9.0,27.0,-x)*smoothstep(-5.0,13.0,spine-z);
    float terrace = 4.5+10.3*smoothstep(0.0,18.0,spine-z)+5.0*(slope-0.43)+folds*2.5;
    h = mix(h,max(h,terrace),spur);
    float approach = (1.0-smoothstep(1.1,3.1,abs(x-viaductX(z))))*smoothstep(12.0,19.0,-z);
    h = mix(h,min(h,9.38),approach);
    h -= 6.0*smoothstep(32.0,41.0,abs(z));
    // The wooded bank rises behind the original camera. Build it in
    // the same relief map so the trees root on the very same surface.
    float eastBank = smoothstep(33.5,58.0,x+2.0*folds);
    float saddle = 0.37+0.63*smoothstep(1.8,23.0,valley);
    float backHill = 1.8+saddle*(10.9+11.0*(slope-0.37)+2.8*folds+2.2*cos(0.21*z+0.15*x));
    h = mix(h,backHill,eastBank);
    float cap = 18.5 + 4.9*slope + 1.25*folds + 1.0*sin(x*0.31+1.24) - 7.0*smoothstep(11.0,32.0,-x);
    vec2 xy = pixel*vec2(0.10,0.0625)-vec2(29.0,6.0);
    float shear = fbm4(xy*vec2(0.16,0.085));
    vec2 q = vec2(xy.x+0.18*xy.y+shear*1.9,xy.y-xy.x*0.13);
    float j = abs(fbm4(q*vec2(0.55,0.16))*2.0-1.0);
    float beds = fbm4(q*vec2(0.27,1.15)+vec2(0.7*j,0.0));
    float wall = 19.7+1.55*sin(0.46*xy.x)+4.8*(shear-0.5)+2.2*j+0.69*(beds-0.55);
    wall -= 3.5*smoothstep(8.0,15.0,xy.x);
    wall += 8.0*smoothstep(2.0,19.0,-xy.x);
    wall -= 2.7*(1.0-smoothstep(-2.0,8.0,xy.y));
    float portal = 1.0-smoothstep(1.4,3.2,length(vec2(xy.x-5.59,xy.y-10.0)));
    wall = mix(wall,18.16,portal);
    return vec4(h,cap,wall,dolomiteHeight(pixel*vec2(0.5,0.375)-vec2(160.0,-92.0)));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
