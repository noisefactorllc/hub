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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float gust;
uniform float furl;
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

bool moved;
float viewShift;
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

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

const float TAU = 6.28318530718;
float bell(float x) { return exp(-x*x); }
vec3 sun() { return normalize(vec3(0.136,0.135,1.0)); }

// Rise from behind the nearest inflorescence into the passing gust.
vec3 camera() {
    float t = TAU*fract(time);
    float lean = 0.42*(travel-0.5);
    return vec3(lean,1.69+0.48*(altitude-0.5)+0.156*sin(t),0.49*(approach-0.5));
}
vec3 station() {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.5);
}


vec3 viewRay(vec2 uv) {
    float phase = TAU*fract(time);
    float portrait = 1.0-smoothstep(0.65,1.4,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (moved) { film *= rigFov(); }
    film = turn(film,0.018*gust*cos(phase));
    float pitch = 0.142+0.047*sin(phase)+0.128*(altitude-0.5);
    vec2 yz = turn(vec2(film.y,0.983),pitch);
    vec2 xz = turn(vec2(film.x,yz.y),-0.086*(0.5-travel)-0.245*portrait);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
// Logarithmic radial slices allocate comparable projected resolution
// to the close pasture and to the glaciated peaks behind it.
vec2 soilPoint(vec2 p) {
    vec2 halfSize = vec2(26.0,20.5);
    vec2 home = vec2(0.0,14.5);
    vec2 u = (p-home)/halfSize;
    return home+halfSize*(1.0-4.0*abs(fract((u+1.0)*0.25)-0.5));
}
float ridgeDistance(float row) { return 13.0*exp2(row/47.0); }
vec2 compass(float col) {
    float a = (col-895.5)*(3.144/1792.0);
    if (col>1790.0) { a = 894.5*(3.144/1792.0)+(col-1790.0)*((6.28318530718-1789.0*(3.144/1792.0))/1793.0); }
    return vec2(sin(a),cos(a));
}
float heightAt(vec2 p) {
    float h = noise2(0.419*p)*0.14+0.04*noise2(p*2.1);
    float range = smoothstep(3.0,14.0,p.y);
    float rolling = 0.45*sin(p.x*0.33+p.y*0.43)+0.21*sin(p.x*0.738-p.y*0.17);
    return h+0.024*p.x-0.043*p.y+range*rolling;
}
vec4 draw(vec2 pixel) {
    moved = rigChanged();
    viewShift = leaving();
    vec3 eye = station();
    if (pixel.x>=1792.0 && !moved) { return vec4(0.0); }
    float radius = ridgeDistance(floor(pixel.y));
    vec2 p = eye.xz+radius*compass(floor(pixel.x));
    float h = 0.0;
    float stone = smoothstep(69.0,109.0,length(p));
    float cut = 0.0;
    if (stone < 1.0) {
        float hummocks = fbm(0.046*p+vec2(71.3,32.6));
        float rolling = 0.037*sin(0.106*p.x+0.236*p.y)+0.024*cos(0.18*p.x-0.158*p.y);
        h = length(p)*(rolling+0.11*hummocks-0.031)-1.49;
        h -= 2.83*bell((p.x-0.167*p.y-6.0*sin(p.y*0.082))*0.067);
        cut = hummocks;
        if (viewShift>0.0 && length(p)<31.0) {
            float joinWeight = viewShift*(1.0-smoothstep(13.0,30.0,length(p)));
            h = mix(h,heightAt(soilPoint(p)),joinWeight);
        }
    }
    if (stone > 0.0) {
        float granite = 0.0;
        float amp = 1.0;
        float strength = 0.53;
        vec2 q = p*vec2(0.038,0.028)+vec2(8.17,13.5);
        for (int j = 0; j < 6; j++) {
            float crest = 1.0-abs(2.0*noise2(q)-1.0);
            granite += strength*amp*crest*crest;
            amp = sat(1.56*crest);
            strength *= 0.471;
            q = vec2(1.81*q.x-1.04*q.y,1.04*q.x+1.81*q.y)+vec2(17.27,9.67);
        }
        float mountain = 0.066+0.077*granite;
        float shoulder = max(0.0,0.094-0.0034*abs(p.x+49.0)-0.0039*abs(p.y-125.0));
        mountain += shoulder+0.021*bell((p.x-68.0)*0.053)*bell((p.y-122.0)*0.039);
        if (p.y>=0.0 || !moved) { mountain *= 1.0-0.221*bell(4.78*(p.x/length(p)-0.136)); }
        mountain *= 1.0-0.251*smoothstep(0.15,0.454,p.x/length(p));
        mountain *= 0.84+0.185*cos(0.079*p.y+0.034*p.x);
        h = mix(h,length(p)*mountain,stone);
        cut = mix(cut,granite,stone);
    }
    return vec4((h-eye.y)/radius,h,stone,cut);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
