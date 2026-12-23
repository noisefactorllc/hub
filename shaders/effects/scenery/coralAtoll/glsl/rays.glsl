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
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
uniform sampler2D fluxTex;
in vec2 v_texCoord;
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

vec4 fluxLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(fluxTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(fluxTex,a,0),texelFetch(fluxTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(fluxTex,a+ivec2(0,1),0),texelFetch(fluxTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}


vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float bell(float x) { return exp(-x*x); }
float phase() { return 6.28318530718*fract(time); }
float bend(float z) {
    float p = z*0.3490658504;
    return 0.303*sin(p)+0.188*cos(2.0*p+1.34)+0.043*sin(5.0*p);
}
vec3 rail() {
    float z = 18.0*fract(travel);
    return vec3(bend(z)+(drift-0.5)*0.93,1.837+1.13*(altitude-0.5),z);
}
vec3 camera() {
    if (!rigChanged()) { return rail(); }
    return rigOrigin(rail(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.32);
}
vec3 sight(vec2 uv) {
    float aspect = resolution.x/resolution.y;
    vec2 slope = (uv-vec2(0.5))*vec2(aspect,1.0)*1.029*max(1.0,min(1.71,1.22/aspect));
    if (rigChanged()) { slope *= rigFov(); }
    vec3 eye = rail();
    return normalize(vec3(turn(slope,0.019*sin(phase()+0.84))+vec2((bend(eye.z+5.8)-eye.x)*0.147,-0.086+0.187*(1.84-eye.y)),1.0));
}

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
vec3 airSun() { return normalize(vec3(0.527,0.807,1.0)); }
vec3 sunlight() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75); }
vec2 slopeSun() { return sunlight().xz/sunlight().y; }

float causticAt(vec2 p, float depth) {
    vec2 uv = (fract(p/vec2(6.0,9.0))*vec2(192.0,288.0)+vec2(1.0))/vec2(194.0,290.0);
    vec2 flux = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.38,3.20,depth));
}

// Integrate the backlit water column in intervals. The receiver selects
// only the intervals between itself and the eye, including partial ones.
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = sight(uv);
    if (rigChanged()) { ray = rigDirection(ray,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0)); }
    vec2 origin = eye.xz + (3.456 - eye.y) * slopeSun();
    vec2 slope = ray.xz - ray.y * slopeSun();
    vec4 result = vec4(0.0);
    float startD = 0.0;
    float shift = 0.5 + 0.392 * (fract(52.982 * fract(dot(floor(uv * resolution), vec2(0.06711, 0.00583)))) - 0.5);
    for (int i = 0; i < 4; i++) {
        float stepD = 0.15625 + 0.046875 * float(i);
        for (int j = 0; j < 12; j++) {
            float d = startD + stepD * (float(j) + shift);
            float h = 3.456 - eye.y - ray.y * d;
            if (h < -0.29) { break; }
            vec2 q = origin + d * slope;
            float light = causticAt(q, h);
            float power = min(0.301 * light * light, 4.7);
            float aperture = bell(0.62 * (q.x - 0.58));
            result[i] += (0.075 + aperture) * power * smoothstep(0.52, 1.38, d) * exp(-0.19 * d - 0.56 * abs(h)) * smoothstep(-0.29, 0.0, h) * stepD;
        }
        startD += 12.0 * stepD;
    }
    // Station spacing divides the swim loop, and both projected
    // frequencies cross an integer number of wave periods.
    float z = floor(origin.y / 0.9);
    float travelSign = sign(slope.y);
    if (travelSign<0.0) { z += 1.0; }
    for (int j = 1; j <= 11; j++) {
        float layer = (z + travelSign*float(j)) * 0.9;
        float d = abs(layer - origin.y) / max(0.001, abs(slope.y));
        if (d > 11.4) { break; }
        float h = 3.456 - eye.y - ray.y * d;
        vec2 q = origin + d * slope;
        float power = causticAt(q, 2.15);
        float shaft = smoothstep(0.58, 3.15, power);
        float sunLineA = causticAt(vec2(q.x * 2.1, layer), 2.75);
        float sunLineB = causticAt(vec2(q.x * 3.8 + 0.45, layer * 1.5), 1.95);
        shaft *= 0.12 + 1.28 * smoothstep(0.38, 2.65, sunLineA * 0.65 + sunLineB * 0.35);
        float aperture = bell((q.x - 0.62) * 0.68);
        float glint = shaft * aperture * exp(-0.195 * d - 0.72 * abs(h)) * smoothstep(0.24, 1.48, d) * smoothstep(-0.36, 0.52, h);
        vec3 weights = smoothstep(vec3(1.25, 3.4, 6.2), vec3(2.5, 5.225, 8.425), vec3(d));
        float fade = (1.0 - smoothstep(7.2, 11.2, d)) * (1.0 - smoothstep(6.6, 8.2, abs(layer - origin.y)));
        result += vec4(1.0 - weights.x, weights.x - weights.y, weights.y - weights.z, weights.z) * 4.63 * glint * fade;
    }
    return result;
}

void main() { fragColor = draw(v_texCoord); }
