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
uniform float azure;
uniform float dunes;
uniform float breach;
uniform float lift;
uniform float gilt;
uniform float sunburst;
uniform float spindrift;
uniform float focus;
uniform sampler2D saltTex;
uniform sampler2D poseTex;
uniform sampler2D peakTex;
uniform sampler2D sieveTex;
in vec2 v_texCoord;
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

float lap() { return 6.28318530718*fract(time); }
float wrap(float z) { return z-64.0*floor(z/64.0); }
float runZ() { return 64.0*fract(travel); }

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

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

float chinaView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = lap();
    float sway = 0.67*sin(2.0*t)+0.12*sin(5.0*t);
    return vec3(sway+1.358*(approach-0.5),1.306+1.06*(altitude-0.5)+0.085*sin(3.0*t),0.0);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0);
    // Clear the salt envelope along the track and over the high lateral banks.
    float route = 0.09817477*(eye.z+64.0*fract(travel));
    float trail = 2.83*sin(3.0*route+0.51)+0.811*cos(5.0*route+0.31);
    float bound = 0.71+(0.37+0.73*dunes)*0.558*smoothstep(0.39,4.73,abs(eye.x-trail)+0.17);
    bound += (0.36+1.23*dunes)*1.784*smoothstep(2.21,10.91,abs(eye.x)+2.0);
    eye.y = max(eye.y,mix(min(bound,shotOrigin().y),bound,chinaView()));
    return eye;
}

vec3 viewRay(vec2 uv) {
    float t = lap();
    float up = 1.0-smoothstep(0.56,1.61,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.041*sin(2.0*t)+0.019*sin(5.0*t));
    vec2 yz = turn(vec2(p.y,0.94-0.321*up+0.033*cos(t)),-0.097-0.046*sin(2.0*t+0.3));
    vec2 xz = turn(vec2(p.x,yz.y),0.079*sin(2.0*t)+0.061*(approach-0.5));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 daylight() {
    return normalize(vec3(0.817+0.134*sin(lap()),0.553+0.023*cos(lap()),1.0));
}
float gauss(float d) { return exp(-d*d); }

// Position the five wheel-thrown rims along a closed route. A moving
// coordinate frame keeps the same vessel visible until it passes behind.
vec4 kettle(float i) {
    float t = lap();
    float x = 1.11*sin(i*4.51)+0.47*cos(i*6.78);
    float y = -0.191-0.41*lift*(0.5-0.5*sin(t+i));
    float z = 6.43+12.8*i+1.456*sin(4.01*i);
    float r = 4.97+0.724*cos(4.53*i)+0.24*sin(t+i);
    if (i == 0.0) { x = -0.262; r = 5.69; y = 0.081; z = 5.46; }
    if (i == 1.0) { z = 15.18; r = 5.871; x = -0.873; y -= 0.371; }
    if (i == 2.0) { z = 29.73; y -= 0.56; x = 0.631; r += 0.461; }
    if (i == 3.0) { r += 0.527; y -= 0.93; x = -1.371; }
    return vec4(x,y,z,r);
}
vec4 band(float i) {
    float t = lap();
    float w = 1.412+0.358*cos(8.5*i);
    float halfZ = 0.453+0.121*sin(9.27*i);
    float yaw = 0.308*cos(3.07*i+0.35)+0.076*sin(t+2.91*i);
    float lean = 0.154*cos(4.41*i)+0.085*lift*sin(2.0*t+3.33*i);
    if (i == 1.0) { yaw = 0.591; lean = -0.318; w = 1.761; }
    if (i == 2.0) { yaw = -0.31; lean = 0.213; w *= 0.71; }
    if (i == 3.0) { yaw = -0.328; lean = 0.32; }
    return vec4(w,halfZ,yaw,lean);
}
float rupture(float i) {
    if (i == 1.0) { return 0.339+0.184*sin(lap()+0.2); }
    if (i == 2.0) { return -1.21+0.081*cos(lap()*2.0); }
    return 0.671*cos(3.89*i)-0.182*sin(7.2*i)+0.172*sin(lap()*2.0+2.55*i);
}
float aperture(float i) {
    if (i == 1.0) { return 0.251+0.211*breach; }
    if (i == 3.0) { return 0.431+0.204*breach; }
    if (i == 4.0) { return 0.24+0.26*breach; }
    return 0.097+0.246*breach+0.063*sin(3.0*lap()+1.123*i);
}
vec3 toArc(vec3 p, vec4 frame) {
    vec2 a = turn(p.xz,frame.z);
    return vec3(a.x,turn(vec2(p.y,a.y),frame.w));
}
vec3 fromArc(vec3 p, vec4 frame) {
    vec2 a = turn(p.yz,-frame.w);
    return vec3(turn(vec2(p.x,a.y),-frame.z),a.x).xzy;
}

float tileNoise(vec2 p, float count) {
    vec2 q = vec2(p.x,p.y*count/64.0);
    vec2 i = floor(q);
    vec2 u = fract(q);
    u = u*u*(vec2(3.0)-2.0*u);
    float j = i.y-count*floor(i.y/count);
    float k = j+1.0-count*floor((j+1.0)/count);
    return mix(mix(hashCell(ivec2(vec2(i.x,j))),hashCell(ivec2(vec2(i.x+1.0,j))),u.x),
               mix(hashCell(ivec2(vec2(i.x,k))),hashCell(ivec2(vec2(i.x+1.0,k))),u.x),u.y);
}

vec3 airlight(vec3 col, float z) {
    float mist = 1.0-exp(-0.000239*max(z-5.0,0.0)*max(z-5.0,0.0));
    mist *= 0.843;
    return mix(col,vec3(0.673,0.822,1.18),mist);
}
// Layer distant snow shelves behind the salt. The finer wind wisps
// run along the high cloud filaments and across the clearcoat.
vec3 origFirmament(vec3 ray) {
    vec2 v = ray.xz;
    vec2 q = v / max(0.0001, length(v));
    float h = ray.y;
    float t = lap();
    vec2 uv = v / (0.211 + max(h, 0.0));
    vec2 wind = vec2(0.231 * sin(t), 0.17 * cos(t));
    vec2 cloud = turn(uv, 0.49) * vec2(2.731, 6.191) + wind;
    cloud.y += 0.491 * sin(1.41 * cloud.x + 0.31 * sin(t)) + 0.21 * sin(2.17 * cloud.x + 1.13 * uv.y) + 1.117 * (fbm(uv * 3.79 + wind) - 0.5);
    float wisps = fbm(cloud);
    float sweep = fbm(vec2(0.89 * cloud.x + 1.4 * wisps, cloud.y + 4.71 * wisps));
    float grain = noise2(cloud * vec2(4.17, 9.73) + vec2(3.1 * sweep));
    float vapor = smoothstep(0.471, 0.891, 0.47 * wisps + 0.47 * sweep + 0.123 * grain);
    vec3 top = mix(vec3(0.057, 0.167, 0.611), vec3(0.003, 0.037, 0.287), azure);
    vec3 color = mix(vec3(0.397, 0.761, 1.531), top, 1.0 - exp(-4.91 * max(0.0, h)));
    color += vec3(0.771, 0.83, 0.911) * vapor * (0.61 + 0.31 * grain) * smoothstep(0.051, 0.19, h);
    if (h < 0.171) {
        for (int i = 0; i < 3; i++) {
            float k = float(i);
            vec2 a = q * (3.71 + k) + vec2(0.137 * cos(t + k), 11.71 * k);
            float rise = fbm(a);
            float spire = 0.057 * exp(-23.71 * abs(q.x - 0.501 + 0.17 * k));
            spire += 0.041 * exp(-19.11 * abs(q.x + 0.373 + 0.139 * k));
            float peak = 0.019 + 0.061 * rise + spire - 0.021 * k - 0.043 * gauss((q.x - 0.061) * 5.17);
            peak += 0.033 * (fbm(a * 7.1) - 0.49) + 0.013 * (noise2(a * 51.71) - 0.5);
            float gap = peak - h;
            if (gap <= 0.0) { continue; }
            float lean = 2.0 * smoothstep(0.347, 0.617, rise + 0.173 * sin(37.0 * q.x + k)) - 1.0;
            vec2 folded = vec2(q.x * 159.31 + 147.73 * h * lean + q.y * 77.0, 47.31 * h + 37.0 * k);
            float slope = fbm(folded * 0.237);
            float spur = fbm(folded + vec2(3.31 * slope, h));
            float sunward = smoothstep(0.341, 0.683, 0.674 * slope + 0.637 * spur - 0.139);
            float depth = smoothstep(0.01, 0.087, gap);
            vec3 snow = mix(vec3(0.181, 0.31, 0.61), vec3(1.89, 1.79, 1.91), sunward);
            snow *= 0.81 + 0.37 * spur;
            snow = mix(snow, vec3(0.84, 1.031, 1.43), 0.187 + 0.637 * depth - 0.11 * k);
            color = mix(color, snow, smoothstep(0.0, 0.0021, gap));
        }
    }
    float s = smoothstep(-0.21, 0.011, h);
    vec3 bed = mix(vec3(0.33, 0.49, 0.85), vec3(1.11, 1.19, 1.37), s);
    return mix(bed, color, smoothstep(-0.019, 0.014, h));
}

// Periodic 360-degree octave noise with alternating diagonal shear keeps
// alpine rock and snow facets uniform around every compass bearing.
float ringFbm(vec2 p, float count) {
    float y = p.x;
    float u = p.y;
    float invC = 64.0 / count;
    float a = 0.51;
    float v = 0.0;
    v += a * tileNoise(vec2(y, u), count); a *= 0.5;
    v += a * tileNoise(vec2(2.0 * y + 8.31, u + 0.62 * invC * y + 11.73), count * 2.0); a *= 0.5;
    v += a * tileNoise(vec2(4.0 * y + 19.17, u - 0.78 * invC * y + 23.41), count * 4.0); a *= 0.5;
    v += a * tileNoise(vec2(8.0 * y + 31.43, u + 0.54 * invC * y + 37.19), count * 8.0); a *= 0.5;
    v += a * tileNoise(vec2(16.0 * y + 47.09, u - 0.68 * invC * y + 49.83), count * 16.0); a *= 0.5;
    v += a * tileNoise(vec2(32.0 * y + 63.21, u + 0.49 * invC * y + 57.11), count * 32.0);
    return v;
}

vec3 firmament360(vec3 ray) {
    vec3 dir = normalize(ray);
    vec2 v = dir.xz;
    vec2 q = v / max(0.0001, length(v));
    float h = dir.y;
    float t = lap();
    vec3 sun = daylight();
    float sunDot = dot(dir, sun);
    float sunAng = acos(clamp(sunDot, -1.0, 1.0));

    // Cartesian cirrus keeps the wind continuous across the zenith.
    vec2 uv = v / (0.211 + max(h, 0.0));
    vec2 wind = vec2(0.231 * sin(t), 0.17 * cos(t));
    vec2 cloud = turn(uv, 0.49) * vec2(2.731, 6.191) + wind;
    cloud.y += 0.491 * sin(1.41 * cloud.x + 0.31 * sin(t)) + 0.21 * sin(2.17 * cloud.x + 1.13 * uv.y) + 1.117 * (fbm(uv * 3.79 + wind) - 0.5);
    float wisps = fbm(cloud);
    float sweep = fbm(vec2(0.89 * cloud.x + 1.4 * wisps, cloud.y + 4.71 * wisps));
    float grain = noise2(cloud * vec2(4.17, 9.73) + vec2(3.1 * sweep));
    float vapor = smoothstep(0.471, 0.891, 0.47 * wisps + 0.47 * sweep + 0.123 * grain);

    vec3 top = mix(vec3(0.057, 0.167, 0.611), vec3(0.003, 0.037, 0.287), azure);
    vec3 horizonTint = mix(vec3(0.397, 0.761, 1.531), vec3(0.56, 0.86, 1.56), smoothstep(0.1, 0.9, sunDot));
    vec3 color = mix(horizonTint, top, 1.0 - exp(-4.91 * max(0.0, h)));
    color += vec3(0.22, 0.20, 0.15) * sunburst * exp(-3.6 * sunAng) * smoothstep(-0.1, 0.35, sunDot);
    vec3 cirrusTint = mix(vec3(0.771, 0.83, 0.911), vec3(1.02, 0.96, 0.90), 0.45 * exp(-2.4 * sunAng));
    color += cirrusTint * vapor * (0.61 + 0.31 * grain) * smoothstep(0.051, 0.19, h);

    // Sample the shelves on a periodic 360-degree ring with constant angular scale.
    if (h < 0.185 && h > -0.04) {
        float az = atan(q.y, q.x);
        float uRing = (az / 6.28318530718 + 0.5) * 64.0;
        vec2 sunXZ = normalize(sun.xz);
        float sunFace = 0.95 + 0.08 * dot(q, sunXZ);
        for (int i = 0; i < 3; i++) {
            float k = float(i);
            vec2 a = q * (3.71 + k) + vec2(0.137 * cos(t + k), 11.71 * k);
            float rise = fbm(a);
            float spireN = 0.057 * exp(-16.5 * sq(length(q - normalize(vec2(0.501 - 0.17 * k, 0.865)))))
                         + 0.041 * exp(-14.2 * sq(length(q - normalize(vec2(-0.373 - 0.139 * k, 0.928)))));
            float spireS = 0.054 * exp(-14.0 * sq(length(q - normalize(vec2(-0.44 + 0.18 * k, -0.898)))))
                         + 0.046 * exp(-13.5 * sq(length(q - normalize(vec2(0.58 - 0.14 * k, -0.815)))));
            float spireEW = 0.049 * exp(-15.0 * sq(length(q - normalize(vec2(0.96, 0.28 - 0.22 * k)))))
                          + 0.043 * exp(-15.0 * sq(length(q - normalize(vec2(-0.95, -0.31 + 0.24 * k)))));
            float passN = 0.043 * gauss(length(q - normalize(vec2(0.061, 0.998))) * 5.17);
            float passS = 0.031 * gauss(length(q - normalize(vec2(-0.11, -0.994))) * 4.4);
            float peak = 0.019 + 0.061 * rise + spireN + spireS + spireEW - 0.021 * k - passN - passS;
            peak += 0.033 * (fbm(a * 7.1) - 0.49) + 0.013 * (noise2(a * 51.71) - 0.5);
            float gap = peak - h;
            if (gap <= 0.0) { continue; }
            float lean = 2.0 * smoothstep(0.347, 0.617, rise + 0.173 * sin(36.0 * az + k)) - 1.0;
            float uFold = uRing + 9.4455 * h * lean + 17.3 * k;
            float slope = ringFbm(vec2(11.212 * h + 8.769 * k, uFold), 238.0);
            float spur = ringFbm(vec2(48.31 * h + 37.0 * k, uFold + 0.2116 * slope), 1000.0);
            float sunward = smoothstep(0.341, 0.683, (0.674 * slope + 0.637 * spur - 0.139) * sunFace);
            float depth = smoothstep(0.01, 0.087, gap);
            vec3 snow = mix(vec3(0.181, 0.31, 0.61), vec3(1.89, 1.79, 1.91), sunward);
            snow *= 0.81 + 0.37 * spur;
            snow = mix(snow, vec3(0.84, 1.031, 1.43), sat(0.187 + 0.637 * depth - 0.11 * k));
            color = mix(color, snow, smoothstep(0.0, 0.0021, gap));
        }
    }

    // Blend into the distant salt beyond the relief map.
    if (h < 0.02) {
        float down = max(0.0, -h);
        vec2 saltUV = v / (0.14 + down);
        float swell = fbm(saltUV * 0.62 + vec2(1.7, -2.3));
        float ripple = noise2(turn(saltUV, 0.28) * vec2(1.4, 7.8) + vec2(0.12 * sin(t), swell * 1.4));
        float sunGlint = pow(max(0.0001, dot(q, normalize(sun.xz))), 10.0) * (0.45 + 0.55 * ripple);
        vec3 plain = mix(vec3(0.56, 0.69, 0.96), vec3(1.16, 1.22, 1.38), sat(0.38 + 0.44 * swell + 0.24 * ripple));
        plain += vec3(0.38, 0.35, 0.29) * sunburst * sunGlint * exp(-9.0 * down);
        float farMist = exp(-14.0 * down);
        vec3 bed = mix(plain, vec3(0.72, 0.86, 1.22), 0.35 + 0.55 * farMist);
        color = mix(bed, color, smoothstep(-0.019, 0.014, h));
    }
    return color;
}

// Layer distant snow shelves behind the salt. The finer wind wisps
// run along the high cloud filaments and across the clearcoat.
vec3 firmament(vec3 ray) {
    float viewW = sat(chinaView());
    vec3 orig = vec3(0.0);
    if (viewW < 1.0) { orig = origFirmament(ray); }
    if (viewW <= 0.0) { return orig; }
    vec3 full = firmament360(ray);
    if (viewW >= 1.0) { return full; }
    return mix(orig, full, viewW);
}

vec3 origStar(vec3 ray) {
    vec3 sun = daylight();
    float d = length(ray - sun);
    vec2 q = ray.xy / max(0.00001, abs(ray.z)) - sun.xy / sun.z;
    float a = atan(q.y, q.x + 0.000001);
    float streak = pow(sq(cos(7.0 * a + 0.41)), 6.0);
    float flare = 0.036 / (0.042 + 5.19 * d * d) + 8.34 * gauss(d / 0.022);
    flare += 1.33 * streak * exp(-d * 19.8) + 0.36 * gauss(d * 6.45);
    return vec3(1.0, 0.861, 0.684) * flare * sunburst;
}

vec3 star360(vec3 ray) {
    vec3 dir = normalize(ray);
    vec3 sun = daylight();
    float sunDot = dot(dir, sun);
    float fwd = smoothstep(-0.20, 0.35, sunDot);
    if (fwd <= 0.0) { return vec3(0.0); }
    float d = length(dir - sun);
    vec3 sRight = normalize(cross(vec3(0.0, 1.0, 0.0), sun));
    vec3 sUp = cross(sun, sRight);
    float a = atan(dot(dir, sUp), dot(dir, sRight) + 0.000001);
    float streak = pow(max(0.0001, sq(cos(7.0 * a + 0.41))), 6.0);
    float flare = 0.036 / (0.042 + 5.19 * d * d) + 8.34 * gauss(d / 0.022);
    flare += 1.33 * streak * exp(-d * 19.8) + 0.36 * gauss(d * 6.45);
    return vec3(1.0, 0.861, 0.684) * flare * sunburst * fwd;
}

vec3 star(vec3 ray) {
    float viewW = sat(chinaView());
    if (viewW <= 0.0) { return origStar(ray); }
    if (viewW >= 1.0) { return star360(ray); }
    return mix(origStar(ray), star360(ray), viewW);
}

// Adjacent dune fields overlap on their outer flanks. Stagger the next
// field along the wind, retaining the original salt around the vessels.
// Blend at vertices so both ray intersection and shading use exactly
// the same bilinear patches. The peak walk bounds both source fields.
vec4 saltVertex(ivec2 cell) {
    if (chinaView()<=0.0) {
        return texelFetch(saltTex,(cell+ivec2(768,896))%ivec2(768,896),0);
    }
    int blockId = int(floor(float(cell.x-96)/672.0));
    int x = cell.x-blockId*672;
    int z = ((cell.y+blockId*216)%896+896)%896;
    vec4 h = texelFetch(saltTex,ivec2(x,z),0);
    if (x>672) {
        vec4 windward = texelFetch(saltTex,ivec2(x-672,(z+216)%896),0);
        h = mix(h,windward,smoothstep(672.0,767.0,float(x)));
    }
    return h;
}

float saltPeak(ivec2 cell) {
    if (chinaView()<=0.0) {
        return texelFetch(peakTex,ivec2(cell.x,(cell.y+112)%112),0).x;
    }
    int blockId = int(floor(float(cell.x-12)/84.0));
    int x = cell.x-blockId*84;
    int z = ((cell.y+blockId*27)%112+112)%112;
    float h = texelFetch(peakTex,ivec2(x,z),0).x;
    if (x>=84) {
        h = max(h,texelFetch(peakTex,ivec2(x-84,(z+27)%112),0).x);
    }
    return h;
}

vec4 flatland(vec2 p) {
    if (chinaView()>0.0) {
        vec2 grid = vec2(383.5+p.x*17.0,(p.y+runZ())*14.0-0.5);
        ivec2 cell = ivec2(floor(grid));
        vec2 uv = fract(grid);
        vec4 lo = mix(saltVertex(cell),saltVertex(cell+ivec2(1,0)),uv.x);
        vec4 hi = mix(saltVertex(cell+ivec2(0,1)),saltVertex(cell+ivec2(1)),uv.x);
        vec4 field = mix(lo,hi,uv.y);
        // The porcelain casts shadows only in the original valley.
        field.y *= 1.0-smoothstep(16.93,22.47,abs(p.x));
        return field;
    }
    vec2 u = vec2(clamp(383.5+p.x*17.0,0.0,766.99),(p.y+runZ())*14.0-0.5);
    vec2 f = fract(u);
    int j = int(floor(u.y));
    j = (j+896)%896;
    ivec2 a = ivec2(int(u.x),j);
    ivec2 b = ivec2(a.x,(j+1)%896);
    vec4 h = mix(texelFetch(saltTex,a,0),texelFetch(saltTex,a+ivec2(1,0),0),f.x);
    vec4 k = mix(texelFetch(saltTex,b,0),texelFetch(saltTex,b+ivec2(1,0),0),f.x);
    return mix(h,k,f.y);
}

// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
float floorHit(vec3 eye,vec3 ray) {
    vec2 gridOrigin = vec2(eye.x,eye.z+runZ())*vec2(17.0,14.0)+vec2(383.5,-0.5);
    vec2 velocity = ray.xz*vec2(17.0,14.0);
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    float span = min(57.7/max(abs(ray.z),0.00001),(22.33-abs(eye.x))/max(0.00001,abs(ray.x)));
    if (ray.x*eye.x<0.0) { span = min(57.7/max(abs(ray.z),0.00001),(22.33+abs(eye.x))/max(0.00001,abs(ray.x))); }
    float a = 0.0;
    float motion = chinaView();
    if (motion>0.0) {
        span = 126.0;
        if (eye.y>4.55) {
            if (ray.y>=0.0) { return 132.0; }
            a = (4.55-eye.y)/ray.y;
        }
    }
    float checkTo = 0.0;
    for (int k = 0; k<2792; k++) {
        if (a>=span || (motion<=0.0 && k>=1361)) { break; }
        float h = eye.y+ray.y*a;
        if (ray.y>0.0 && h>4.55) { break; }
        vec2 g = gridOrigin+velocity*(a+0.000026);
        if (motion>0.0) { g += sign(velocity)*0.00017; }
        if (a>=checkTo-0.000001) {
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-gridOrigin)*inv;
            if (velocity.x==0.0) { boundary.x = span; }
            if (velocity.y==0.0) { boundary.y = span; }
            checkTo = min(span,min(boundary.x,boundary.y));
            float ceiling = saltPeak(ivec2(tile));
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-gridOrigin)*inv;
        if (velocity.x==0.0) { next.x = span; }
        if (velocity.y==0.0) { next.y = span; }
        float b = min(span,min(next.x,next.y));
        ivec2 i = ivec2(cell);
        float h00 = saltVertex(i).x;
        float h10 = saltVertex(i+ivec2(1,0)).x;
        float h01 = saltVertex(i+ivec2(0,1)).x;
        float h11 = saltVertex(i+ivec2(1)).x;
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            vec2 uv = gridOrigin+velocity*a-cell;
            vec2 sl = vec2(h10-h00,h01-h00);
            float twist = h00-h10-h01+h11;
            float c = h-h00-dot(uv,sl)-twist*uv.x*uv.y;
            if (c<=0.0) { return a; }
            float m = ray.y-dot(velocity,sl)-twist*dot(uv,velocity.yx);
            float q = -twist*velocity.x*velocity.y;
            float disc = m*m-4.0*q*c;
            if (disc>=0.0) {
                float denom = sqrt(disc)-m;
                if (denom>0.0000001) {
                    float root = a+2.0*c/denom;
                    if (root<=b) { return root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    return 132.0;
}
vec3 crystal(vec3 p, vec3 ray, float d) {
    float e = 0.024 + d * 0.0020;
    vec2 a = vec2(e, 0.0);
    vec4 g = vec4(0.0);
    float dx = 0.0;
    float dz = 0.0;
    for (int fi = 0; fi < 5; fi++) {
        vec2 off = (fi == 0) ? vec2(0.0) : ((fi == 1) ? a : ((fi == 2) ? -a : ((fi == 3) ? a.yx : -a.yx)));
        vec4 fv = flatland(p.xz + off);
        if (fi == 0) { g = fv; }
        else if (fi == 1) { dx += fv.x; }
        else if (fi == 2) { dx -= fv.x; }
        else if (fi == 3) { dz += fv.x; }
        else { dz -= fv.x; }
    }
    float z = p.z + runZ();
    float motion = chinaView();
    if (motion>0.0) { z = wrap(z); }
    float s = 0.09817477 * z;
    float grain = tileNoise(vec2(98.0 * p.x, z), 6876.0);
    float dust = tileNoise(vec2(268.0 * p.x, z), 16931.0);
    float footprint = d/(min(resolution.x,resolution.y)*max(0.17,-ray.y));
    footprint *= mix(1.0,rigFov(),motion);
    float filtered = smoothstep(0.0091,0.057,footprint);
    float angular = tileNoise(vec2(51.0*p.x,z),2861.0);
    float facets = tileNoise(vec2(23.1*p.x,z),1387.0);
    float nugget = mix(angular,facets,smoothstep(0.005,0.024,footprint));
    float grainLight = pow(sat(nugget*0.67+facets*0.463),11.0);
    float resolve = 1.0-smoothstep(0.021,0.077,footprint);
    grain = mix(grain,0.51,filtered*0.87);
    dust = mix(dust,0.49,filtered);
    float wave = 21.13 * p.x + 273.0 * s + 12.3 * g.z + 1.92 * g.w + 66.2 * sin(0.187 * p.x + 2.0 * s + 0.083 * g.z);
    float small = cos(2.0 * wave + 0.061 * sin(74.0 * s) + 0.6);
    float ripples = (sin(wave) + 0.26 * small) * (1.0 - smoothstep(2.2, 9.2, d));

    vec3 normal = normalize(vec3(-dx, 2.0 * e, -dz) + e * vec3(0.167, 0.0, 0.31) * ripples);
    float key = sat(0.96 * dot(normal, daylight()) + 0.22);
    float bed = 0.54 + 0.28 * grain + 0.26 * dust + 0.12 * g.w + 0.093 * ripples + resolve*0.41*(nugget-0.49);

    float sparkle = pow(sat(0.56 * grain + 0.64 * dust), 13.0);
    float flashes = sq(0.50 + 0.50 * sin(2.0 * lap() + grain * 15.0 + p.x * 13.0 + s * 317.0));
    vec3 shadowBlue = vec3(0.139, 0.201, 0.411);
    vec3 sunlitSalt = vec3(1.97, 1.83, 1.81) * key * (1.0 - 0.97 * g.y);
    vec3 pearl = (shadowBlue + sunlitSalt) * bed;
    pearl += vec3(3.8, 3.4, 3.1) * sparkle * flashes * (1.0 - 0.72 * g.y);

    pearl += vec3(2.9,2.73,2.59)*grainLight*resolve*(0.39+0.71*flashes)*(1.0-0.63*g.y);
    float bank = smoothstep(15.1, 22.31, abs(p.x))*(1.0-motion);
    float closeGrain = 1.0-smoothstep(2.31,7.13,d);
    float sharp = tileNoise(vec2(112.7*p.x,z),7331.0);
    pearl *= 1.0+closeGrain*0.337*(sharp-0.5);
    pearl += vec3(5.73,5.57,4.73)*pow(sat(sharp*0.811+angular*0.41),18.0)*flashes*closeGrain*(1.0-g.y);
    return airlight(mix(pearl, vec3(0.70, 0.84, 1.18), bank), mix(p.z,d,motion));
}

// Petals are nested rosettes. Ink pools in the hollows and wicks into
// the edge of the porcelain. Stamen filaments meet a gilded seed head.

vec3 peony(vec3 base, vec2 p, float seed) {
    float r = length(p);
    if (r > 1.049) { return base; }
    float a = atan(p.y,p.x+0.00001);
    vec3 result = base;
    for (int j = 0; j < 5; j++) {
        float i = float(j);
        float n = 9.0-i;
        float b = a*n+41.18*seed+2.781*i+1.31*r+0.31*sin(3.0*a+seed);
        float lip = sqrt(max(0.0,0.5+0.5*cos(b)));
        float petal = 0.733+0.257*lip+0.017*sin(3.0*b+seed)+0.029*sin(7.0*a+3.21*i);
        float scale = 1.0-i*0.179;
        float q = r/scale;
        float margin = petal-q;
        float line = gauss((margin-0.016)/0.037);
        float pool = 0.5+0.5*cos(37.0*b/n+4.61*petal+6.31*r);
        float veins = 0.5+0.5*sin(116.0*a+10.3*r+4.14*pool);
        float white = smoothstep(0.281,0.996,q+0.115*pool)*sat(0.736+0.386*sin(3.0*b/n+seed*74.62)+0.177*veins);
        vec3 hue = mix(vec3(0.003,0.013,0.134),vec3(0.588,0.672,1.065),sq(white));
        hue += vec3(0.044,0.077,0.202)*veins*pool;
        hue *= 1.0-0.79*line;
        result = mix(result,hue,smoothstep(-0.008,0.025,margin));
    }
    float center = 0.124+0.043*cos(14.0*a);
    result = mix(result,vec3(0.011,0.003,0.024),1.0-smoothstep(0.086,0.156,r));
    result += vec3(2.697,1.282,0.19)*gauss((r-center)/0.023)*pow(sq(cos(7.0*a)),5.0);
    return result;
}

// Comb the wash into a breaking wave around an off-centre eye.
// The outline, foam and hairlines share the same curved field.
vec3 scrollwork(vec3 base, vec2 p, float id) {
    vec2 q = p-vec2(0.084+0.132*id,-0.318);
    float r = length(q);
    if (r > 0.81) { return base; }
    vec2 w = turn(q,-5.91*exp(-r*3.04));
    float line = w.y+0.028*sin(11.41*w.x+id)+0.102*sin(3.49*w.x);
    float inside = 1.0-smoothstep(-0.02,0.004,line);
    float edge = gauss(line/0.009);
    float tail = 1.0-smoothstep(0.31,0.793,r);
    float stripe = sin(89.91*line+14.21*w.x+sin(83.1*line+6.931*w.x));
    float thin = sin(141.61*line+18.49*w.x);
    vec3 cobalt = vec3(0.005,0.023,0.166);
    vec3 foam = vec3(0.891,0.917,0.976);
    vec3 wash = mix(cobalt,foam,smoothstep(0.157,1.56,stripe+0.284*thin+0.212));
    vec3 ink = mix(base,wash,inside*tail);
    ink = mix(ink,cobalt,edge*tail);
    float dotline = fract(22.9*w.x)-0.5;
    float bead = length(vec2(dotline*0.042,line-0.021-0.007*cos(59.8*w.x)));
    float border = 1.0-smoothstep(0.009,0.016,bead);
    ink = mix(ink,mix(foam,cobalt,smoothstep(0.006,0.011,bead)),border*tail);
    return ink;
}

vec3 painted(vec2 uv, float seed) {
    float seep = noise2(uv*71.82);
    vec2 p = uv+vec2(0.009*seep)+vec2(seed*6.47,0.0);
    float k = floor(p.x/2.78);
    p = vec2(p.x-k*2.78-1.39,p.y);
    float id = hashCell(ivec2(vec2(k,floor(seed*72.0))));
    float side = 1.0;
    if (id > 0.54) { side = -1.0; }
    p = vec2(p.x,side*p.y);
    vec3 blue = vec3(0.004,0.016,0.136);
    vec3 milk = vec3(1.108,1.006,0.937)*(0.893+0.17*seep);
    float vine = p.y-0.26*sin(3.11*p.x)-0.039*sin(11.86*p.x);
    float curveA = abs(vine);
    float twig = abs(vine-0.138*sin(7.46*p.x+0.459));
    float ink = 1.0-smoothstep(0.012,0.021,min(curveA,1.96*twig));
    vec3 base = mix(milk,blue,ink);
    // Leaves on alternating sides of the stem with a comb of lateral veins.
    for (int j = 0; j < 2; j++) {
        float s = 2.0*float(j)-1.0;
        float rank = floor(p.x*4.13+0.61*s);
        float x = (rank+0.5-0.61*s)/4.13;
        float wide = hashCell(ivec2(vec2(rank,s)));
        vec2 anchor = vec2(x,0.26*sin(3.11*x));
        vec2 q = turn(p-anchor,-s*(0.501+0.74*wide));
        float t = q.x/(0.149+0.119*wide);
        float keel = q.y+0.202*q.x*sin(t*3.14);
        float w = 0.053*sin(3.14*sat(t))*(0.571+wide);
        float vein = pow(sq(cos(107.0*q.x-87.21*abs(keel))),3.0);
        vec3 leaf = blue+vec3(0.19,0.211,0.281)*(0.24+0.55*vein+0.843*gauss(keel/0.006));
        base = mix(base,leaf,smoothstep(0.0,0.011,w-abs(keel)));
    }
    base = scrollwork(base,p,id);
    if (p.y > 0.174) { base = scrollwork(base,vec2(0.546-p.x,-p.y-0.087),1.0-id); }
    base = peony(base,(p-vec2(-0.471,-0.142))/(0.421+0.259*id),id);
    base = peony(base,(p-vec2(0.713,0.244))/0.227,id+0.17);
    base = peony(base,(p-vec2(0.987,-0.079))/0.133,id+0.31);
    return base;
}

vec2 craquelure(vec2 uv) {
    vec2 p = uv+vec2(0.141*noise2(uv*3.7),0.171*noise2(uv*2.51))+vec2(0.017*noise2(uv*19.9));
    vec2 a = floor(p);
    vec2 f = fract(p);
    float first = 5.0;
    float nextD = 5.0;
    float third = 5.0;
    for (int j = 0; j < 9; j++) {
        vec2 offset = vec2(float(j%3),float(j/3))-vec2(1.0);
        vec2 id = a+offset;
        vec2 delta = offset+vec2(0.168)+0.673*vec2(hashCell(ivec2(id)),hashCell(ivec2(id+vec2(8.0,14.0))))-f;
        float d = dot(delta,delta);
        third = min(third,max(nextD,d));
        nextD = min(nextD,max(first,d));
        first = min(first,d);
    }
    return vec2(sqrt(nextD),sqrt(third))-vec2(sqrt(first));
}
vec3 ceramic(vec2 uv, vec3 n, vec3 rd, float seed, float lip, float depth, bool rim, bool broken) {
    float glaze = fbm(uv * 11.5);
    float grain = noise2(uv * 145.0);
    float age = 0.0;
    // A third neighbouring cell indicates a branching crack where
    // lacquer pools into a wider bead. Keep the outer lip in the glaze.
    vec2 joint = vec2(0.0);
    for (int ci = 0; ci < 2; ci++) {
        vec2 cv = craquelure((ci == 0) ? (uv * 4.27 + vec2(seed)) : (uv * 0.942));
        if (ci == 0) { age = cv.x; } else { joint = cv; }
    }
    float seam = joint.x;
    float pool = 1.0-smoothstep(0.033,0.157,joint.y);
    float spread = smoothstep(0.19,0.83,glaze+0.18*(grain-0.5));
    float w = (0.0089+0.021*gilt)*(0.71+1.71*pool+0.717*spread);
    float metal = 1.0 - smoothstep(w * 0.48, w + 0.0028, min(seam, lip * 1.17));
    float crack = (1.0 - smoothstep(0.001, 0.021, age))*(1.0-smoothstep(5.1,18.0,depth));

    vec3 col = vec3(0.003, 0.013, 0.119) * (0.68 + 0.95 * glaze);
    if (!rim) {
        vec3 basePaint = painted(uv, seed);
        float lum = dot(basePaint, vec3(0.28, 0.58, 0.14));
        vec3 pureChina = vec3(1.361, 1.323, 1.277);
        vec3 royalCobalt = vec3(0.006, 0.021, 0.206);
        col = mix(royalCobalt, pureChina, smoothstep(0.08, 0.92, lum));
        col = mix(col, basePaint * 1.14, 0.48);
    } else {
        col += vec3(0.008, 0.029, 0.21) * glaze * (0.45 + 0.55 * grain);
    }

    float skin = 0.015;
    if (broken) {
        skin = 0.307;
        float pore = noise2(uv*361.0+vec2(11.0*glaze));
        float chips = smoothstep(0.31,0.741,0.59*grain+0.41*pore);
        col = vec3(1.39,1.311,1.186)*(0.771+0.213*chips+0.119*glaze);
        col *= 1.0-0.273*smoothstep(0.711,0.947,pore);
        metal *= 0.18;
    }

    vec3 sun = daylight();
    vec3 normal = normalize(n + skin * vec3(glaze - 0.5, grain - 0.5, age - 0.24));
    float light = sat(dot(normal, sun));
    vec3 ray = reflect(rd, normal);
    float fresnel = 0.04 + 0.96 * pow(1.0 - sat(-dot(normal, rd)), 4.0);
    float glint = pow(sat(dot(ray, sun)), 145.0);

    vec3 diffuseLit = vec3(1.13, 1.116, 1.109) * 0.898 + vec3(1.62, 1.48, 1.32) * light;
    diffuseLit += vec3(0.317,0.30,0.27)*(0.31+0.69*sat(-normal.y*0.5+0.5));
    if (broken) { diffuseLit = mix(diffuseLit,vec3(0.94,0.919,0.897),0.53); }
    vec3 shade = col * diffuseLit * (0.79 + 0.31 * glaze - 0.21 * crack);
    if (broken) { shade += vec3(0.43,0.41,0.371)*(glint+0.51*fresnel); }
    if (!broken) {
        vec3 environment = firmament(ray);
        shade = mix(shade,environment,0.81*fresnel);
        float polish = gauss((ray.y-0.087+0.023*glaze+0.061*ray.x)/0.019);
        shade += vec3(0.89,0.97,1.23)*polish*(0.067+0.831*fresnel);
        shade += vec3(2.85, 2.65, 2.35) * glint * 2.4;
        float streak = gauss((ray.y + 0.26 * ray.x + 0.16) / 0.045);
        shade += vec3(0.24, 0.44, 0.88) * streak * (0.24 + 0.48 * glaze) * (0.35 + 0.65 * fresnel);
    }

    if (metal<=0.0) { return shade; }
    // The raised bead of gold rolls away from the middle of the joint.
    vec2 shift = vec2(0.0047,0.0);
    vec2 rise = vec2(0.0);
    for (int ri = 0; ri < 2; ri++) {
        float rv = craquelure((uv + ((ri == 0) ? shift : shift.yx)) * 0.942).x - seam;
        if (ri == 0) { rise.x = rv; } else { rise.y = rv; }
    }
    vec3 referenceAxis = vec3(0.0,1.0,0.0);
    if (abs(n.y)>0.71) { referenceAxis = vec3(1.0,0.0,0.0); }
    vec3 tangent = normalize(cross(n,referenceAxis));
    vec3 bevel = normalize(normal+141.0*(rise.x*tangent+rise.y*cross(n,tangent)));
    vec3 spec = reflect(rd,bevel);
    float sunGlint = pow(sat(dot(spec,sun)),49.0);
    float silver = smoothstep(-0.119,0.09,-spec.y);
    float edges = sat(min(seam,lip*1.17)/w);
    float grainLight = smoothstep(0.23,0.77,0.71*glaze+0.39*grain);
    vec3 gold = vec3(1.681,0.711,0.037)*(0.079+0.31*grainLight+0.493*silver+light);
    gold += vec3(4.19,2.63,0.91)*gauss((edges-0.31+0.13*grain)/0.21)*(0.151+0.71*grainLight);
    gold += vec3(9.17,6.73,3.33)*(sunGlint+pow(grain,13.0));
    gold *= (0.27+1.19*gilt)*(1.0-0.57*edges);
    return mix(shade,gold,metal);
}
vec3 safeAxis(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.0000001));
}
float facing(float d) { return 2.0*step(0.0,d)-1.0; }
// A thrown face swells between its two cobalt lips.
float bevelDepth(float r,vec4 frame) {
    float c = 2.0*r/frame.x-1.0;
    return frame.y*(1.0-0.293*sq(c)-0.127*sq(sq(c)));
}
float fractureEdge(vec3 q, float seed) {
    vec2 p = vec2(length(q.xy),q.z);
    return 0.191*(noise2(p*2.921+vec2(seed))-0.5)+0.031*(noise2(p*7.291)-0.5)+0.009*(noise2(p*17.17)-0.5);
}

// Intersect the slab and outer cylinder, cut away the inner cylinder,
// then test each broken end. This works on the underside, even at grazing
// angles, and keeps the blue glaze in perspective at close range.
vec3 archHit(vec3 eye, vec3 rd, float limit) {
    vec3 hit = vec3(limit,-1.0,0.0);
    bool roaming = chinaView() > 0.0;
    float travelSign = facing(rd.z);
    for (int j = 0; j < 5; j++) {
        float i = float(j);
        vec4 vessel = kettle(i);
        float z = wrap(vessel.z-runZ()+4.0)-4.0;
        vec4 frame = band(i);
        float axialZ = cos(frame.z)*cos(frame.w);
        float extentZ = vessel.w*sqrt(max(0.0,1.0-axialZ*axialZ))+frame.y*abs(axialZ)+0.0001;
        // Start at the first periodic slab that reaches the ray. A
        // second center can contribute near the far edge of the haze.
        if (roaming) {
            z -= 64.0*travelSign*floor((travelSign*(z-eye.z)+extentZ)/64.0);
        }
        for (int cell = 0; cell < 2; cell++) {
            if (cell > 0) {
                if (!roaming) { break; }
                z += 64.0*travelSign;
            }
            if (roaming && abs(z-eye.z) > 53.0+extentZ) { break; }
            if (z-eye.z < min(0.0,hit.x*rd.z)-extentZ || z-eye.z-extentZ > max(0.0,hit.x*rd.z)) { break; }
            vec3 o = toArc(eye-vec3(vessel.xy,z),frame);
            vec3 d = toArc(rd,frame);
            float axial = facing(d.z)/max(0.0000001,abs(d.z));
            float t0 = -o.z*axial-frame.y*abs(axial);
            float t1 = -o.z*axial+frame.y*abs(axial);
            if (t0 > hit.x || t1 < 0.0) { continue; }
            float inv = 1.0/max(0.0000001,dot(d.xy,d.xy));
            if (roaming) { inv = 1.0/max(0.0000000000000001,dot(d.xy,d.xy)); }
            float mid = -dot(o.xy,d.xy)*inv;
            vec2 delta = o.xy+d.xy*mid;
            float rr = dot(delta,delta);
            float out2 = sq(vessel.w)-rr;
            if (out2 < 0.0) { continue; }
            float inner = vessel.w-frame.x;
            float dx = sqrt(out2*inv);
            float lo = max(t0,mid-dx);
            float hi = min(t1,mid+dx);
            if (lo > hi || hi <= 0.0 || lo >= hit.x) { continue; }
            float hole = sqrt(max(sq(inner)-rr,0.0)*inv);
            for (int k = 0; k < 2; k++) {
                float s = float(k)*2.0-1.0;
                float angle = rupture(i)+s*aperture(i);
                vec3 endFace = vec3(s*cos(angle),-s*sin(angle),0.24*s);
                float bias = 0.153*sin(i*4.39+s*2.573);
                float rate = dot(endFace,d);
                float cut = (bias-0.173-dot(endFace,o))*facing(rate)/max(abs(rate),0.0000001);
                float entry = lo;
                float last = hi;
                if (rate > 0.0) { entry = max(entry,cut); }
                else { last = min(last,cut); }
                // A ray can start inside the axial slab, either in the open
                // bore or just outside the curved face of the glaze.
                float farWall = hi;
                if (roaming) {
                    entry = max(entry,0.006);
                    if (hole > 0.0 && entry < mid-hole) { farWall = min(farWall,mid-hole); }
                }
                if (entry > mid-hole && entry < mid+hole) { entry = mid+hole; }
                if (entry >= last || (!roaming && entry <= 0.01) || entry >= hit.x) { continue; }
                // Approach the curved glaze from the conservative slab.
                // The radial derivative bounds the axial displacement.
                float slopeBound = abs(d.z)+2.21*frame.y/frame.x*length(d.xy);
                // A chipped face can expose a second interval across the bore.
                // Resolve both inequalities at each step along the same ray.
                bool insideShell = false;
                for (int m = 0; m<272; m++) {
                    vec3 q = o+d*entry;
                    float gap = abs(q.z)-bevelDepth(length(q.xy)-inner,frame);
                    float stepSize = gap/max(slopeBound,0.000001);
                    float plane = bias-dot(endFace,q);
                    if (plane> -0.173) {
                        float fracture = plane+fractureEdge(q,i);
                        stepSize = max(stepSize,0.319*(fracture-0.00053));
                    }
                    // At close range the eye can cross a rim. Travel outward
                    // to the first exit, bounded by both cylindrical walls.
                    if (roaming && m == 0 && entry <= 0.006 && stepSize < 0.0) { insideShell = true; }
                    if (insideShell) {
                        stepSize = min(-stepSize,farWall-entry);
                        if (plane <= -0.173) { stepSize = min(stepSize,0.319*(-plane-0.12)); }
                    }
                    if (stepSize<=0.00021) {
                        if (q.y>= -1.3) { hit = vec3(entry,i,s); }
                        break;
                    }
                    entry += stepSize;
                    if (insideShell && entry >= farWall-0.00001) {
                        if (farWall < hit.x && o.y+d.y*farWall >= -1.3) { hit = vec3(farWall,i,s); }
                        break;
                    }
                    if (entry > mid-hole && entry < mid+hole) { entry = mid+hole; }
                    if (entry>=last || entry>=hit.x) { break; }
                }
            }
        }
    }
    return hit;
}

vec3 archColor(vec3 p, vec3 ray, vec3 hit) {
    float i = hit.y;
    vec4 vessel = kettle(i);
    float z = wrap(vessel.z-runZ()+4.0)-4.0;
    vec4 frame = band(i);
    float motion = chinaView();
    if (motion > 0.0) { z += 64.0*floor((p.z-z)/64.0+0.5); }
    vec3 q = toArc(p-vec3(vessel.xy,z),frame);
    float r = length(q.xy);
    float a = atan(q.x,q.y);
    float s = hit.z;
    float angle = rupture(i)+s*aperture(i);
    vec3 endFace = vec3(s*cos(angle),-s*sin(angle),0.24*s);
    float cut = dot(q,endFace)-0.153*sin(i*4.39+s*2.573);
    float wall = min(vessel.w-r,r-vessel.w+frame.x);
    float u = r-vessel.w+frame.x;
    float zEnd = bevelDepth(u,frame)-abs(q.z);
    float edge = min(wall,zEnd);
    bool side = wall < zEnd;
    bool torn = edge > 0.00063 && cut < 0.121;
    vec3 face = vec3(0.0,0.0,facing(q.z));
    vec3 radial = vec3(q.xy/r,0.0)*facing(r-vessel.w+0.5*frame.x);
    float roll = u*2.0/frame.x-1.0;
    float slope = (1.172*roll+1.016*roll*roll*roll)*frame.y/frame.x;
    face = normalize(face+slope*vec3(q.xy/r,0.0));
    float blend = smoothstep(-0.033,0.033,zEnd-wall);
    vec3 n = normalize(mix(face,radial,blend));
    float lip = wall;
    vec2 uv = vec2(a*(vessel.w-frame.x*0.5),r-vessel.w+0.5*frame.x);
    if (side) {
        lip = zEnd;
        uv = vec2(uv.x,q.z);
    }
    float unit = 0.006;
    vec3 e = vec3(unit,0.0,0.0);
    bool needBevel = (motion > 0.0 && !torn && cut < 0.29);
    float f0 = 0.0;
    vec3 grad = vec3(0.0);
    vec3 opposite = vec3(0.0);
    if (torn || needBevel) {
        int taps = torn ? ((motion > 0.0) ? 7 : 4) : 1;
        for (int ti = 0; ti < 7; ti++) {
            if (ti >= taps) { break; }
            vec3 off = vec3(0.0);
            if (ti == 1) { off = e; }
            else if (ti == 2) { off = e.yxz; }
            else if (ti == 3) { off = e.yzx; }
            else if (ti == 4) { off = -e; }
            else if (ti == 5) { off = -e.yxz; }
            else if (ti == 6) { off = -e.yzx; }
            float fv = fractureEdge(q+off,i);
            if (ti == 0) { f0 = fv; }
            else if (ti == 1) { grad.x = fv; }
            else if (ti == 2) { grad.y = fv; }
            else if (ti == 3) { grad.z = fv; }
            else if (ti == 4) { opposite.x = fv; }
            else if (ti == 5) { opposite.y = fv; }
            else { opposite.z = fv; }
        }
    }
    if (torn) {
        grad -= vec3(f0);
        if (motion > 0.0) {
            opposite -= vec3(f0);
            grad = mix(grad,0.5*(grad-opposite),motion);
        }
        n = normalize(grad-unit*endFace);
        uv = vec2(r,q.z);
        lip = 0.12;
    }
    vec3 normal = fromArc(n,frame);
    if (motion > 0.0) {
        // Continue the gold fillet along the actual chipped boundary
        // on both glazed faces, leaving the rough fracture exposed.
        if (needBevel) {
            float bevelLip = max(cut-f0,0.0);
            lip = mix(lip,min(lip,bevelLip),motion);
        }
        if (dot(normal,ray) > 0.0) { normal = -normal; }
    }
    vec3 col = ceramic(uv,normal,ray,i*0.231+0.174,lip,hit.x,side,torn);
    float foot = smoothstep(0.0,0.588,p.y-flatland(p.xz).x);
    col *= 0.59+0.41*foot;
    if (motion > 0.0) { return airlight(col,mix(p.z,hit.x,motion)); }
    return airlight(col,p.z);
}

vec3 trace(vec3 eye, vec3 ray, float limit, bool light) {
    vec3 best = vec3(limit,-1.0,0.0);
    bool periodic = chinaView()>0.0;
    float cameraZ = eye.z;
    if (light && periodic) { cameraZ = camera().z; }
    vec2 coord = (ray.xy/(abs(ray.xy)+vec2(max(0.000001,abs(ray.z))))+vec2(1.0))*vec2(40.0,32.0);
    if (light) { coord = eye.xz-eye.y*(ray.xz/ray.y)+vec2(40.0,13.0); }
    if (light && periodic) { coord.y += 19.0-cameraZ; }
    ivec2 tile = clamp(ivec2(floor(coord)),ivec2(0),ivec2(79,63));
    if (light) { tile.y += 64; }
    for (int page = 0; page<8; page++) {
        float copyZ = 0.0;
        if (page>=4) {
            if (!periodic || (ray.z>=0.0 && eye.z>=cameraZ)) { break; }
            copyZ = 64.0;
        }
        vec4 words = texelFetch(sieveTex,tile+ivec2(80*page,0),0);
        for (int lane = 0; lane<4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j<24; j++) {
                if (bits==0u) { break; }
                int i = 96*(page%4)+24*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec3 center = texelFetch(poseTex,ivec2(0,i),0).xyz;
                if (periodic) { center.z -= 64.0*floor((center.z-cameraZ+4.0)/64.0)+copyZ; }
                vec3 rel = eye-center;
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                vec3 extent = vec3(u.w,v.w,w.w);
                vec3 invLocal = safeAxis(d);
                vec3 m = -o*invLocal;
                vec3 r = abs(invLocal)*extent;
                vec3 a = m-r;
                vec3 b = m+r;
                if (periodic) {
                    a = (-extent-o)*invLocal;
                    b = (extent-o)*invLocal;
                    vec3 first = min(a,b);
                    b = max(a,b);
                    a = first;
                }
                float nearT = max(a.x,max(a.y,a.z));
                float farT = min(b.x,min(b.y,b.z));
                // Clip the two bevel families and the sloping termination.
                vec3 face = vec3(0.74*o.x+o.z,0.74*o.x-o.z,o.y+o.x*0.64+o.z*0.46);
                vec3 rate = vec3(0.74*d.x+d.z,0.74*d.x-d.z,d.y+d.x*0.64+d.z*0.46);
                vec3 halfSize = vec3(vec2(0.55*extent.x+0.74*extent.z),extent.y-0.31*extent.x);
                vec3 t0 = (-halfSize-face)*safeAxis(rate);
                vec3 t1 = (halfSize-face)*safeAxis(rate);
                vec3 ins = min(t0,t1);
                vec3 outs = max(t0,t1);
                nearT = max(nearT,max(ins.x,max(ins.y,ins.z)));
                farT = min(farT,min(outs.x,min(outs.y,outs.z)));
                if (nearT > 0.0 && nearT < min(farT,best.x)) {
                    best = vec3(nearT,float(i),farT-nearT);
                } else if (periodic && nearT<=0.0 && farT>0.0 && farT<best.x) {
                    best = vec3(farT,float(i),farT-nearT);
                }
            }
        }
    }
    return best;
}

vec3 chipColor(vec3 p, vec3 ray, vec3 hit) {

    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex,ivec2(0,i),0);
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    vec3 rel = p-origin.xyz;
    if (chinaView()>0.0) { rel.z -= 64.0*floor((rel.z+32.0)/64.0); }
    vec3 q = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    vec3 size = vec3(u.w,v.w,w.w);
    vec3 st = q/size;
    float key = origin.w;

    vec3 edge = size-abs(q);
    vec3 normal = u.xyz*facing(q.x);
    if (edge.y < edge.x) { normal = v.xyz*facing(q.y); }
    if (edge.z < min(edge.x,edge.y)) { normal = w.xyz*facing(q.z); }

    float cut = 0.55*size.x+0.74*size.z-abs(q.x)*0.74-abs(q.z);
    if (cut < min(edge.x,min(edge.y,edge.z))) {
        normal = normalize(0.74*facing(q.x)*u.xyz+facing(q.z)*w.xyz);
    }
    float tip = q.y+q.x*0.64+q.z*0.46;
    if (size.y-0.31*size.x-abs(tip) < min(cut,min(edge.x,min(edge.y,edge.z)))) {
        normal = facing(tip)*normalize(v.xyz+0.64*u.xyz+0.46*w.xyz);
    }

    bool rim = abs(dot(normal,w.xyz)) < 0.817;
    float lip = min(edge.x,edge.y);
    if (rim) { lip = edge.z; }
    vec2 paintedUV = q.xy+vec2(key*11.37,0.0);
    if (i == 192) { paintedUV = q.xy*0.696+vec2(-0.53,-0.323); }
    if (rim) { paintedUV = vec2(q.x+q.y,q.z); }
    vec3 c = ceramic(paintedUV,normal,ray,key,lip,hit.x,rim,false);
    if (i >= 180) {
        float gap = p.y-flatland(p.xz).x;
        c *= 0.387+0.613*smoothstep(0.0,0.278,gap);
    }
    return airlight(c,mix(p.z,hit.x,chinaView()));
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float ground = floorHit(eye,ray);
    vec3 arch = archHit(eye,ray,ground);
    vec3 shard = trace(eye,ray,arch.x,false);
    vec3 p = eye+ray*shard.x;
    vec3 col = vec3(0.0);
    bool hitSurface = (shard.y >= 0.0 || arch.y >= 0.0 || ground < 130.0);
    if (shard.y >= 0.0) {
        col = chipColor(p,ray,shard);
    } else if (arch.y >= 0.0) {
        col = archColor(p,ray,arch);
    } else if (ground < 130.0) {
        col = crystal(p,ray,ground);
        if (ground < 37.0) {
            // Trace dry ceramic shards from the salt toward the sun.
            vec3 towardSun = trace(p,daylight(),7.8,true);
            if (towardSun.y >= 0.0) {
                float mask = (1.0-smoothstep(6.1,7.8,towardSun.x))*(1.0-smoothstep(18.0,37.0,ground));
                mask *= smoothstep(0.0,0.141,towardSun.z);
                col *= mix(vec3(1.0),vec3(0.203,0.265,0.517),mask);
            }
        }
    }
    // A distant vessel dissolves into the same piece of sky as the
    // salt below it. The whole body vanishes before the pose wraps.
    float haze = 0.0;
    if (shard.x < 131.0) {
        haze = max(smoothstep(37.0,53.0,p.z),smoothstep(16.42,22.26,abs(p.x)));
        float limitMist = smoothstep(64.0,124.0,shard.x);
        if (arch.y>=0.0 || shard.y>=0.0) {
            limitMist = max(limitMist,smoothstep(37.0,53.0,abs(p.z-eye.z)));
        }
        haze = mix(haze,limitMist,chinaView());
    }
    if (!hitSurface || haze > 0.0) {
        vec3 skyCol = firmament(ray)+star(ray);
        if (!hitSurface) { col = skyCol; }
        if (haze > 0.0) { col = mix(col,skyCol,haze); }
    }
    return vec4(col,shard.x);
}

void main() { fragColor = draw(v_texCoord); }
