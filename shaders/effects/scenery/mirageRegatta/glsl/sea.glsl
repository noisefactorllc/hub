#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float wind;
uniform float spray;
uniform float daylight;
uniform float caustics;
uniform float breakers;
uniform float cloudsHigh;
uniform float focus;
out vec4 fragColor;

float sq(float x) { return x*x; }
float bell(float x) { return exp(-x*x); }
float tau() { return fract(time)*6.28318530718; }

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


vec4 cayShape(int i) {
    if (i==0) { return vec4(-25.0,39.0,9.0,30.0); }
    if (i==1) { return vec4(-36.0,-8.0,6.7,15.9); }
    if (i==2) { return vec4(-12.0,-41.0,6.8,23.1); }
    if (i==3) { return vec4(25.0,-34.0,5.4,12.3); }
    return vec4(44.0,4.0,7.7,20.3);
}

float cayAngle(int i) {
    if (i==0) { return 0.20; }
    if (i==1) { return -0.38; }
    if (i==2) { return 1.39; }
    if (i==3) { return -0.72; }
    return 0.27;
}

vec3 sailClear(vec3 eye) {
    float floorY = eye.y;
    for (int i = 0; i<5; i++) {
        vec4 cay = cayShape(i);
        vec2 rel = eye.xz-cay.xy;
        float a = cayAngle(i);
        vec2 local = rel*cos(a)+vec2(rel.y,-rel.x)*sin(a);
        vec2 pad = max(abs(local)-vec2(5.17),vec2(0.0));
        float r = length(pad/cay.zw);
        float crown = 1.0-smoothstep(0.97,1.69,r);
        floorY = max(floorY,10.53*crown);
    }
    float reach = length(eye.xz-vec2(-9.40,15.71));
    float overhang = 1.0-smoothstep(4.41,9.37,reach);
    floorY = max(floorY,11.21*overhang);
    return vec3(eye.x,floorY,eye.z);
}

vec3 shotEye() {
    float t = tau();
    return vec3(1.917*(travel-0.5),0.711+0.517*altitude+0.117*sin(4.0*t),1.717*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    float radius = length(eye.xz);
    if (radius>36.0) {
        float factor = (36.0+18.0*(radius-36.0)/(radius-18.0))/radius;
        eye = vec3(eye.x*factor,eye.y,eye.z*factor);
    }
    float crossing = (1.0-smoothstep(3.91,5.63,abs(eye.z-7.73)))*(1.0-smoothstep(4.37,6.91,abs(eye.x-1.69)));
    float freeboard = 0.511+0.56*crossing;
    if (eye.y<freeboard+0.08) { eye.y = freeboard+0.0064/(freeboard+0.16-eye.y); }
    if (eye.y>18.0) { eye.y = 18.0+8.0*(eye.y-18.0)/(eye.y-10.0); }
    return sailClear(eye);
}

float comb(vec2 local, float t) {
    float s = local.x+1.113+0.31*sin(2.0*t);
    float z = local.y-1.719+0.591*s+0.037*sq(s)-0.137*cos(t);
    z -= 0.071*sin(6.93*s+3.0*t)+0.031*sin(11.73*s-5.0*t);
    if (abs(z)>1.37 || abs(s)>5.71) { return 0.0; }
    float width = 4.31+2.31*smoothstep(-0.071,0.191,z);
    float lip = bell(z*width)+0.311*bell((z-0.231)*7.73);
    return lip*bell((s-0.311)*0.689)*breakers;
}

// Integer spatial frequencies and whole turns of time let the lagoon
// slide continuously under the boats while its swells move independently.
vec4 draw(vec2 pixel) {
    vec2 q = pixel*vec2(6.28318530718/768.0,6.28318530718/512.0);
    float t = fract(time)*6.28318530718;
    float f = 1.77*sin(dot(q,vec2(1.0,1.0))+t);
    vec3 h = vec3(0.0);
    float w0 = dot(q,vec2(2.0,3.0))+0.000+f*0.2740-t*1.0;
    h += 0.048*vec3(sin(w0),vec2(1.04720,2.35619)*cos(w0));
    float w1 = dot(q,vec2(4.0,-1.0))+1.917+f*0.4110-t*2.0;
    h += 0.031*vec3(sin(w1),vec2(2.09440,-0.78540)*cos(w1));
    float w2 = dot(q,vec2(1.0,-7.0))+3.834+f*0.5480-t*-2.0;
    h += 0.021*vec3(sin(w2),vec2(0.52360,-5.49779)*cos(w2));
    float w3 = dot(q,vec2(8.0,4.0))+5.751+f*0.6850-t*2.0;
    h += 0.012*vec3(sin(w3),vec2(4.18879,3.14159)*cos(w3));
    float w4 = dot(q,vec2(9.0,-7.0))+7.668+f*0.8220-t*2.0;
    h += 0.009*vec3(sin(w4),vec2(4.71239,-5.49779)*cos(w4));
    float w5 = dot(q,vec2(13.0,11.0))+9.585+f*0.9590-t*3.0;
    h += 0.007*vec3(sin(w5),vec2(6.80678,8.63938)*cos(w5));
    float w6 = dot(q,vec2(23.0,-4.0))+11.502+f*1.0960-t*3.0;
    h += 0.0048*vec3(sin(w6),vec2(12.04277,-3.14159)*cos(w6));
    float w7 = dot(q,vec2(14.0,21.0))+13.419+f*1.2330-t*4.0;
    h += 0.0043*vec3(sin(w7),vec2(7.33038,16.49336)*cos(w7));
    float w8 = dot(q,vec2(34.0,-19.0))+15.336+f*1.3700-t*4.0;
    h += 0.0031*vec3(sin(w8),vec2(17.80236,-14.92257)*cos(w8));
    float w9 = dot(q,vec2(3.0,31.0))+17.253+f*1.5070-t*5.0;
    h += 0.0022*vec3(sin(w9),vec2(1.57080,24.34734)*cos(w9));
    float w10 = dot(q,vec2(51.0,18.0))+19.170+f*1.6440-t*4.0;
    h += 0.0019*vec3(sin(w10),vec2(26.70354,14.13717)*cos(w10));
    float w11 = dot(q,vec2(-47.0,34.0))+21.087+f*1.7810-t*5.0;
    h += 0.0015*vec3(sin(w11),vec2(-24.60914,26.70354)*cos(w11));
    float w12 = dot(q,vec2(-19.0,61.0))+23.004+f*1.9180-t*5.0;
    h += 0.0011*vec3(sin(w12),vec2(-9.94838,47.90929)*cos(w12));
    float w13 = dot(q,vec2(82.0,49.0))+24.921+f*2.0550-t*6.0;
    h += 0.00096*vec3(sin(w13),vec2(42.93510,38.48451)*cos(w13));
    float w14 = dot(q,vec2(93.0,-35.0))+26.838+f*2.1920-t*5.0;
    h += 0.0009*vec3(sin(w14),vec2(48.69469,-27.48894)*cos(w14));
    float w15 = dot(q,vec2(107.0,65.0))+28.755+f*2.3290-t*7.0;
    h += 0.00073*vec3(sin(w15),vec2(56.02507,51.05088)*cos(w15));

    vec2 p = (pixel-vec2(0.5))/64.0-shotEye().xz-vec2(t*1.909859317,0.0);
    vec2 origin = vec2(6.0,1.0);
    vec2 period = vec2(12.0,8.0);
    vec2 local = fract((p+origin)/period)*period-origin;
    // The breaking crest belongs to the boats' patch of water.
    // Outside its useful sightline the atlas needs only the open swells.
    float crest = 0.0;
    vec2 delta = camera().xz-shotEye().xz;
    if (dot(delta,delta)<9216.0) { crest = comb(local,t); }
    return vec4(h*(0.56+0.607*wind),crest);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
