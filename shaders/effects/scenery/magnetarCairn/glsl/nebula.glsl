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
uniform float umbra;
uniform float storm;
uniform float corona;
uniform float current;
uniform float flux;
uniform float lift;
uniform float mercury;
uniform float roughness;
uniform float dustfall;
uniform float focus;
uniform sampler2D mistTex;
uniform sampler2D vaporTex;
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
    for (int i = 0; i < 4; i++) {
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

float bell(float x) { return exp(-x*x); }
float clockPhase() { return 6.28318530718*fract(time); }
vec3 camera() {
    float t = clockPhase();
    float x = 2.18*(travel-0.5)+0.366*sin(2.0*t);
    float y = 1.614+0.761*(altitude-0.5)+0.053*sin(t*3.0);
    float z = 2.99*(approach-0.5);
    return vec3(x,y,z);
}

vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float up = 1.0-smoothstep(0.62,1.55,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.188);
    p = turn(p,0.032*sin(2.0*t+0.451));
    vec2 yz = turn(vec2(p.y,0.967-0.437*up-0.061*(approach-0.5)),-0.003+0.064*(altitude-0.5)+0.024*cos(t+0.17));
    vec2 xz = turn(vec2(p.x,yz.y),0.127*(travel-0.5)+0.079*up+0.056*sin(t));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
float ridge(float d, float w) { return exp(-sq(d/w)); }

vec3 eclipseAxis(float t) {
    return normalize(vec3(0.342+0.026*cos(t),0.332+0.019*sin(t),1.0));
}

vec4 clouds(vec2 p) {
    vec2 uv = fract(p)*512.0-vec2(0.5);
    ivec2 a = (ivec2(floor(uv))+ivec2(512))%ivec2(512);
    ivec2 b = (a+ivec2(1))%ivec2(512);
    vec4 x = texelFetch(mistTex,a,0);
    vec4 y = texelFetch(mistTex,ivec2(b.x,a.y),0);
    vec4 z = texelFetch(mistTex,ivec2(a.x,b.y),0);
    vec4 w = texelFetch(mistTex,b,0);
    vec2 f = fract(uv);
    return mix(mix(x,y,f.x),mix(z,w,f.x),f.y);
}

vec2 volumeAt(vec3 p) {
    vec3 q = min(fract(p)*64.0,vec3(63.99991));
    float z = floor(q.z);
    vec2 tile = vec2(z-8.0*floor(z/8.0),floor(z/8.0));
    vec2 coord = q.xy+tile*65.0;
    ivec2 i = ivec2(coord);
    vec2 u = fract(coord);
    vec4 a = mix(texelFetch(vaporTex,i,0),texelFetch(vaporTex,i+ivec2(1,0),0),u.x);
    vec4 b = mix(texelFetch(vaporTex,i+ivec2(0,1),0),texelFetch(vaporTex,i+ivec2(1,1),0),u.x);
    vec4 f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// A directional sky shared by the direct view, liquid metal and droplets.
// Follow a curved density field through the storm with a short front-to-back
// integral. Transmitted plasma flares through thin spots in the cloud wall.
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
float magView() {
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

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

float atlasAngle() {
    // Once a ray can cross a pole, sample the entire circumference.
    return mix(2.431,6.28318530718,magView());
}

vec4 nebulaAuthored(vec2 pixel) {
    float t = clockPhase();
    vec2 dir = vec2((pixel.x/1024.0-0.5)*atlasAngle(),pixel.y/384.0);
    // Give the horizon the most samples and extend the tail up to the zenith.
    if (dir.y>0.5) { dir.y = 0.5-0.5*log(max(0.00001,2.0*(1.0-dir.y))); }
    vec3 axis = eclipseAxis(t);
    vec2 pole = vec2(atan(axis.x,axis.z),axis.y/length(axis.xz));
    vec2 q = dir-pole;
    float r = length(q);
    vec2 swell = vec2(cos(t),sin(t));
    vec2 v = turn(q,-1.211*exp(-2.71*r)+0.061*sin(t));
    vec2 u = v*vec2(0.471,1.031)+0.067*swell;
    vec4 a = clouds(u);
    vec2 knot = 0.139*turn(a.xy-vec2(0.5),a.z*3.71+0.391);
    vec4 b = clouds(u+knot+vec2(0.31,0.041));
    vec2 vortex = u+0.071*(b.xz-vec2(0.5))+0.021*(a.wz-vec2(0.5))+0.511*knot;
    vec4 flame = clouds(vortex*2.33);
    float stripe = abs(0.461*b.z+0.41*a.x+0.139*flame.w-0.537);
    float hole = 0.071*bell(r*5.31)+0.13*bell(dir.y*6.1);
    float charge = 0.337*storm-0.159+0.411*(a.y-0.5)+0.271*(b.z-0.5);
    float energy = 0.691+0.417*storm;
    float low = exp(-4.31*dir.y);
    vec3 light = vec3(0.0);
    float tr = 1.0;
    for (int j = 0; j<8; j++) {
        float z = float(j)/7.0;
        vec3 p = vec3(vortex+0.171*z*q,0.377*z+0.053*swell.x);
        vec2 n = volumeAt(p);
        vec2 fine = volumeAt(p*5.217+vec3(0.121*b.w,0.113*n.x,0.071*swell.y));
        float d = n.x+0.471*(fine.x-0.5)+0.261*(flame.z-0.5)+charge-hole;
        float tau = smoothstep(0.416,0.751,d)*0.773;
        float direct = sat(0.153-0.331*n.y-0.151*fine.y-3.107*(d-0.57));
        vec3 shadow = vec3(0.011,0.0023,0.0067)*(0.463+1.39*fine.x);
        vec3 scatter = vec3(0.531,0.019,0.027)*(sq(direct)+0.093*sq(flame.w));
        light += tr*tau*(shadow+scatter+vec3(0.151,0.037,0.039)*low);
        tr *= 1.0-tau;
        if (tr<0.017) { break; }
    }
    float fork = bell(stripe*113.0)*pow(sat(flame.x+0.387*flame.z),3.0);
    vec3 plasma = vec3(1.623,0.011,0.017)*(0.147+0.911*sq(b.y)+1.093*sq(flame.z));
    plasma += vec3(3.911,0.087,0.031)*(0.173+0.827*storm)*fork;
    vec4 cirrus = clouds(vortex*4.33+0.057*flame.xw);
    float jets = sq(sat(1.0-abs(0.451*flame.x+0.371*cirrus.w+0.211*b.y-0.541)*27.0));
    plasma += vec3(1.771,0.139,0.073)*jets*sq(cirrus.w);
    light += tr*plasma+vec3(1.173,0.035,0.016)*tr*sq(1.0-tr)*sq(flame.w);
    light += vec3(0.717,0.217,0.167)*sq(low);
    light += vec3(2.431,0.073,0.017)*sq(1.0-tr)*fork*sq(cirrus.z);
    return vec4(light*energy,tr);
}

vec4 nebulaDome(vec2 pixel) {
    float t = clockPhase();
    float theta = (pixel.x / 1024.0 - 0.5) * atlasAngle();
    float h = pixel.y / 384.0;
    if (h > 0.5) { h = 0.5 - 0.5 * log(max(0.00001, 2.0 * (1.0 - h))); }
    float cEl = inversesqrt(1.0 + h * h);
    vec3 rd = vec3(sin(theta) * cEl, h * cEl, cos(theta) * cEl);
    vec3 axis = eclipseAxis(t);
    float r3 = length(rd - axis);
    float el = max(0.04, rd.y);
    float tCloud = sqrt(196.0 * el * el + 29.0) - 14.0 * el;
    float elA = max(0.04, axis.y);
    float tAxis = sqrt(196.0 * elA * elA + 29.0) - 14.0 * elA;
    vec2 swell = vec2(cos(t), sin(t));
    vec2 eUV = axis.xz * (tAxis * 0.25);
    vec2 baseUV = rd.xz * (tCloud * 0.25);
    vec2 v = eUV + turn(baseUV - eUV, -1.05 * exp(-2.2 * r3) + 0.061 * sin(t));
    vec2 u = v + 0.067 * swell;
    vec4 a = clouds(u);
    vec2 knot = 0.139 * turn(a.xy - vec2(0.5), a.z * 3.71 + 0.391);
    vec4 b = clouds(u + knot + vec2(0.31, 0.041));
    vec2 vortex = u + 0.071 * (b.xz - vec2(0.5)) + 0.021 * (a.wz - vec2(0.5)) + 0.511 * knot;
    vec4 flame = clouds(vortex * 2.33);
    float stripe = abs(0.461 * b.z + 0.41 * a.x + 0.139 * flame.w - 0.537);
    float hole = 0.071 * bell(r3 * 5.31) + 0.13 * bell(h * 6.1);
    float charge = 0.337 * storm - 0.159 + 0.411 * (a.y - 0.5) + 0.271 * (b.z - 0.5);
    float energy = 0.691 + 0.417 * storm;
    float low = exp(-4.31 * h);
    vec3 light = vec3(0.0);
    float tr = 1.0;
    for (int j = 0; j < 8; j++) {
        float z = float(j) / 7.0;
        vec3 p = vec3(vortex + rd.xz * (0.045 * z * tCloud), 0.377 * z + 0.053 * swell.x);
        vec2 n = volumeAt(p);
        vec2 fine = volumeAt(p * 5.217 + vec3(0.121 * b.w, 0.113 * n.x, 0.071 * swell.y));
        float d = n.x + 0.471 * (fine.x - 0.5) + 0.261 * (flame.z - 0.5) + charge - hole;
        float tau = smoothstep(0.416, 0.751, d) * 0.773;
        float direct = sat(0.153 - 0.331 * n.y - 0.151 * fine.y - 3.107 * (d - 0.57));
        vec3 shadow = vec3(0.011, 0.0023, 0.0067) * (0.463 + 1.39 * fine.x);
        vec3 scatter = vec3(0.531, 0.019, 0.027) * (sq(direct) + 0.093 * sq(flame.w));
        light += tr * tau * (shadow + scatter + vec3(0.151, 0.037, 0.039) * low);
        tr *= 1.0 - tau;
        if (tr < 0.017) { break; }
    }
    float fBase = sat(flame.x + 0.387 * flame.z);
    float fork = bell(stripe * 113.0) * fBase * sq(fBase);
    vec3 plasma = vec3(1.623, 0.011, 0.017) * (0.147 + 0.911 * sq(b.y) + 1.093 * sq(flame.z));
    plasma += vec3(3.911, 0.087, 0.031) * (0.173 + 0.827 * storm) * fork;
    vec4 cirrus = clouds(vortex * 4.33 + 0.057 * flame.xw);
    float jets = sq(sat(1.0 - abs(0.451 * flame.x + 0.371 * cirrus.w + 0.211 * b.y - 0.541) * 27.0));
    plasma += vec3(1.771, 0.139, 0.073) * jets * sq(cirrus.w);
    light += tr * plasma + vec3(1.173, 0.035, 0.016) * tr * sq(1.0 - tr) * sq(flame.w);
    light += vec3(0.717, 0.217, 0.167) * sq(low);
    light += vec3(2.431, 0.073, 0.017) * sq(1.0 - tr) * fork * sq(cirrus.z);
    return vec4(light * energy, tr);
}

vec4 draw(vec2 pixel) {
    if (!rigChanged()) {
        return nebulaAuthored(pixel);
    }
    float spread = smoothstep(0.0, 0.55, length(viewMatrix[2].xyz - vec3(0.0, 0.0, 1.0)) + max(0.0, rigFov() - 1.0));
    float theta = (pixel.x / 1024.0 - 0.5) * atlasAngle();
    float h = pixel.y / 384.0;
    if (h > 0.5) { h = 0.5 - 0.5 * log(max(0.00001, 2.0 * (1.0 - h))); }
    float rdY = h * inversesqrt(1.0 + h * h);
    float coneW = (1.0 - smoothstep(0.82, 1.18, abs(theta))) * (1.0 - smoothstep(0.55, 0.82, rdY));
    float w = mix(1.0, coneW, spread);
    if (w >= 0.9999) {
        return nebulaAuthored(pixel);
    }
    if (w <= 0.0001) {
        return nebulaDome(pixel);
    }
    return mix(nebulaDome(pixel), nebulaAuthored(pixel), w);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
