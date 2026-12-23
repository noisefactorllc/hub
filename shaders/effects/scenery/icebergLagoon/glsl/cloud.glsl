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
uniform float icebergs;
uniform float glacierBlue;
uniform float ripples;
uniform float twilight;
uniform float warmth;
uniform sampler2D grainTex;
out vec4 fragColor;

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


float swing() {
    if (!rigChanged()) { return 0.0; }
    // Resolve the quarter-turn through the dominant component. The
    // matrix can carry a signed zero exactly on the transverse axis.
    float x = -viewMatrix[0].z;
    float z = viewMatrix[2].z;
    if (abs(x)>abs(z)) { return sign(x)*(1.57079632679-atan(z/abs(x))); }
    if (abs(z)<0.000001) { return 0.0; }
    return atan(x,z);
}

float survey() {
    float pitch = abs(viewMatrix[1].z);
    // A frustum containing the pole needs all longitudes. Overscan
    // the wrap by a texel on either side for the filtered lookups.
    float lens = max(0.0,rigFov()-1.0);
    float pole = pitch+0.235*lens;
    return min(6.31,2.24+1.19*lens+4.07*smoothstep(0.31,0.84,pole));
}

float principal(float a) {
    return a-6.28318530718*floor(a/6.28318530718+0.5);
}


float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }

float bell(float x) { return exp(-x*x); }
float phase() { return 6.28318530718*fract(time); }

vec4 mineral(vec2 p) {
    vec2 q = abs(fract(p*0.5)*2.0-vec2(1.0))*574.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(grainTex,i,0),texelFetch(grainTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(grainTex,i+ivec2(0,1),0),texelFetch(grainTex,i+ivec2(1,1),0),f.x),f.y);
}

// A high layer of wind-streaked cirrus. Integrate optical thickness
// and sample the same layer toward the low sun for shadowing.
float vapour(vec3 p) {
    vec2 q = vec2(0.59,0.27)+p.xz*vec2(0.036,0.053)+vec2(0.03,0.17)*p.y;
    float broad = mineral(q).x;
    float striae = mineral(q*3.111+vec2(0.19*broad)).x;
    return sat(3.12*(0.57*broad+0.43*striae-0.391)-1.11*sq(p.y-1.17));
}

vec4 filaments(float az, float y, float t, float slit, float strength, vec3 inputColor) {
    vec3 column = inputColor;
    // Thin, stretched filaments above a narrow opening at sundown.
    vec2 uv = vec2(az*0.139-0.02*sin(t),y*2.19+0.159*az+0.007*cos(t));
    float veil = mineral(uv).x;
    float curl = mineral(uv*vec2(2.78,4.39)+vec2(0.16,0.067*veil)).x;
    float fibre = mineral(uv*vec2(6.13,9.17)+vec2(0.047*curl,0.23*veil)).x;
    float bank = sat(0.49+0.82*(veil-0.5)+0.47*(curl-0.5)+0.31*(fibre-0.5));
    float gate = bell((y+0.053*az-0.061+0.006*curl)*27.0);
    float twilightBand = bell((y+0.031*az-0.109+0.011*veil)*8.9);
    vec3 ember = vec3(1.0,0.431,0.159)*slit;
    // The longitude-dependent veil thins before the pole. The
    // underlying cirrus volume remains continuous in world space.
    bank = mix(bank,0.5,smoothstep(0.76,0.946,y));
    column *= 0.761+0.441*bank;
    column += ember*(gate*0.235+twilightBand*(0.166+0.37*bank))*strength;
    column += vec3(0.328,0.163,0.082)*bank*slit*gate*twilight;
    return vec4(column,1.0);
}

vec4 draw(vec2 pixel) {
    float az = (pixel.x/704.0-0.5)*survey()-0.479+swing();
    float y = sq(pixel.y/176.0);
    vec3 rd = vec3(sin(az)*sqrt(1.0-y*y),y,cos(az)*sqrt(1.0-y*y));
    vec3 sun = normalize(vec3(-0.883,0.039,0.469));
    float mu = sat(dot(rd,sun));
    float slit = bell(principal(az+1.111)*1.479)*(1.0-smoothstep(0.76,0.946,y));
    float strength = (0.149+1.31*twilight);
    vec3 gold = vec3(1.0,0.521,0.231)*strength;
    vec3 sky = mix(vec3(0.029,0.079,0.168),vec3(0.156,0.213,0.323),exp(-5.71*y));
    sky += gold*slit*(0.039+0.897*exp(-5.93*y))*bell(4.53*(y-0.113));
    float trans = 1.0;
    vec3 scatter = vec3(0.0);
    float t = phase();
    float stepSize = 0.142/(0.042+y);
    float forward = 0.087/pow(1.49-1.4*mu,1.5);
    for (int k = 0; k<9; k++) {
        float h = 0.541+0.142*float(k);
        vec3 p = vec3(rd.x*h/(y+0.042)+1.071*cos(t),h,rd.z*h/(y+0.042)+0.47*sin(t));
        float d = vapour(p);
        if (d<=0.0) { continue; }
        float vis = exp(-2.31*vapour(p+sun*1.61)-0.87*d);
        float opacity = 1.0-exp(-d*stepSize*0.479);
        vec3 fill = vec3(0.053,0.087,0.143)*(0.71+vis);
        vec3 warm = gold*(0.161*slit+forward*(0.131+0.681*vis));
        scatter += (fill+warm)*trans*opacity;
        trans *= 1.0-opacity;
    }
    vec3 column = scatter+sky*trans;
    // Only the nonperiodic cirrus coordinates need overlapping charts.
    float x = principal(az);
    vec4 color = filaments(x,y,t,slit,strength,column);
    if (abs(x)>2.65) {
        float opposite = x-6.28318530718*sign(x);
        return mix(color,filaments(opposite,y,t,slit,strength,column),smoothstep(2.65,3.63318530718,abs(x)));
    }
    return color;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
