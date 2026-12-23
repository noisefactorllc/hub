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
uniform float cascades;
uniform float emerald;
uniform float sunbeams;
uniform float moss;
uniform float mist;
uniform float warmth;
uniform sampler2D quadTex;
uniform sampler2D peakTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float BAY_Z = 6.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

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
float openArc() {
    if (!rigChanged()) { return 0.0; }
    float moveBy = length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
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
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(
        mix(hashCell(ivec2(i)), hashCell(ivec2(i + vec2(1.0, 0.0))), u.x),
        mix(hashCell(ivec2(i + vec2(0.0, 1.0))), hashCell(ivec2(i + vec2(1.0, 1.0))), u.x),
        u.y
    );
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float fbm3Z(vec2 p, float repY) {
    float v = 0.0;
    float a = 0.52;
    vec2 q = p;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

float fbm4Clean(vec2 st) {
    vec2 p = st;
    float s = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(p);
        p = vec2(0.80 * p.x - 0.60 * p.y, 0.60 * p.x + 0.80 * p.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

float gorgeCenterX(float pzLin) {
    float a = pzLin * (TAU / PERIOD_Z);
    return 0.381 * sin(a) - 0.147 * cos(2.0 * a + 0.5);
}

float bell(float x) { return exp(-x*x); }
float springZ(float id) { return 5.971+12.0*id; }
float springY(float id) { return 3.13+0.31*id; }
float springX(float id) { return -2.817+gorgeCenterX(springZ(id)); }
vec3 halfLight(vec3 delta) { return delta*inversesqrt(max(dot(delta,delta),0.00000001)); }
float season() { return fract(time)*TAU; }
float scroll() { return fract(travel)*PERIOD_Z; }
float period(float s) { return (fract(s/24.0+0.5)-0.5)*24.0; }

vec3 sun() { return normalize(vec3(-0.191,0.489,1.0)); }
vec3 camera() {
    float t = season();
    float swayX = (sat(drift)-0.5)*1.371+0.117*sin(t);
    return vec3(gorgeCenterX(scroll())+swayX,1.201+0.061*cos(2.0*t),0.0);
}
vec3 station() {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
}
vec3 gorgeAxis(vec3 v) {
    if (!moved) { return v; }
    return rigDirection(v,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 inFilm(vec3 v) {
    if (!moved) { return v; }
    vec3 q = viewMatrix[0].xyz*v.x+viewMatrix[1].xyz*v.y-viewMatrix[2].xyz*v.z;
    return vec3(q.xy,-q.z);
}

vec3 viewRay(vec2 coord) {
    vec3 eye = camera();
    vec2 uv = (coord-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.25);
    vec3 look = vec3(gorgeCenterX(scroll()+12.0)*0.73,2.31,12.0);
    vec3 forward = normalize(look-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),forward));
    vec3 up = cross(forward,right);
    if (moved) { uv *= rigFov(); }
    return gorgeAxis(normalize(forward*0.971+right*uv.x+up*uv.y));
}
// Parametrize each chart as (u, v, elevation). Stride whole empty tiles,
// then solve the quadratic against the bilinear patch over each crossed cell.
vec4 intersectChart(vec3 o, vec3 dir, vec2 start, vec2 range, float gate, float cap) {
    float d = max(gate,0.017);
    vec2 inv = vec2(1.0)/max(abs(dir.xy),vec2(0.000001));
    vec2 edges = step(vec2(0.0),dir.xy);
    vec2 v = dir.xy*24.0;
    for (int k = 0; k<1024; k++) {
        if (d>=cap) { break; }
        vec3 pos = o+d*dir;
        vec2 uv = pos.xy*24.0+start;
        // Negative rays own the cell just below an exact lattice boundary.
        vec2 lower = mix(ceil(uv)-vec2(1.0),floor(uv),edges);
        if (lower.x<range.x || lower.x>=range.y) { break; }
        ivec2 cell = ivec2(lower);
        cell.y -= 576*int(floor((lower.y+0.5)/576.0));
        float high = texelFetch(peakTex,cell/8,0).x;
        vec2 tileSpan = abs(floor(lower*0.125)+edges-uv*0.125)*inv;
        float skip = min(tileSpan.x,tileSpan.y)/3.0;
        if (min(pos.z,pos.z+skip*dir.z)>high) {
            d += skip+0.000004;
            continue;
        }
        vec2 a = uv-lower;
        vec2 nextCell = abs(edges-a)*inv;
        float span = min(nextCell.x,nextCell.y)/24.0;
        vec4 h = texelFetch(quadTex,cell,0);
        float bend = h.w-h.z-h.y+h.x;
        vec2 grad = vec2(h.y-h.x,h.z-h.x);
        float c = pos.z-h.x-dot(a,grad)-bend*a.x*a.y;
        float b = dir.z-dot(v,grad)-bend*(v.x*a.y+v.y*a.x);
        float disc = b*b+4.0*bend*v.x*v.y*c;
        float denom = sqrt(max(disc,0.0))-b;
        if (c<=0.0 || (disc>=0.0 && denom*span>=2.0*c)) {
            float dt = max(0.0,2.0*c)/max(0.0000001,denom);
            float x = start.x+24.0*(o.x+dir.x*(d+dt));
            if (x<range.x || x>=range.y) { break; }
            vec2 slope = grad+bend*(a+v*dt).yx;
            return vec4(normalize(vec3(-24.0*slope,1.0)),d+dt);
        }
        d += span+0.000004;
    }
    return vec4(0.0,0.0,1.0,51.0);
}
vec4 abutmentHit(vec3 eye, vec3 ray, float limit) {
    float side = 2.0*step(0.0,ray.x)-1.0;
    float gate = max(0.0,(1.651-eye.x*side)/max(0.00001,abs(ray.x)));
    // The virtual eye can begin below the side chart.
    if (eye.y< -0.6666) {
        if (ray.y<=0.0) { return vec4(0.0,0.0,1.0,51.0); }
        gate = max(gate,(-0.6666-eye.y)/ray.y);
    }
    if (gate>=limit) { return vec4(0.0,0.0,1.0,51.0); }
    float first = 296.0+248.0*step(0.0,ray.x);
    vec3 origin = vec3(eye.y,eye.z+scroll(),-side*eye.x);
    vec4 a = intersectChart(origin,vec3(ray.y,ray.z,-abs(ray.x)),vec2(first+16.0,0.0),vec2(first,first+240.0),gate,limit);
    return vec4(-side*a.z,a.x,a.y,a.w);
}
vec4 fallHit(vec3 eye, vec3 ray, float limit) {
    if (ray.z<=0.0) { return vec4(0.0,0.0,1.0,51.0); }
    float start = max(0.0,(9.917-eye.z)/max(ray.z,0.00001));
    if (start>=limit || abs(eye.x+ray.x*start)>=7.987) { return vec4(0.0,0.0,1.0,51.0); }
    vec4 a = intersectChart(vec3(eye.xy,-eye.z),vec3(ray.xy,-ray.z),vec2(984.0,16.0),vec2(792.0,1176.0),start,limit);
    return vec4(a.xy,-a.z,a.w);
}
vec4 channelHit(vec3 eye, vec3 ray, float limit) {
    if (ray.y>=0.0) { return vec4(0.0,1.0,0.0,51.0); }
    vec3 origin = vec3(eye.x,eye.z+scroll(),eye.y);
    // Include the highest exposed block and the lowest wave trough.
    float first = max(0.017,(eye.y-0.821)/(-ray.y));
    float last = min(limit,(eye.y+0.061)/(-ray.y));
    vec4 a = intersectChart(origin,ray.xzy,vec2(144.0,0.0),vec2(0.0,288.0),first,last);
    return a.xzyw;
}
// Signed distances distinguish the two walls and the far staircase
// from the riverbed. All rays reuse the same normal and visibility.
vec4 firstBank(vec3 eye, vec3 ray, vec4 bed) {
    vec4 wall = abutmentHit(eye,ray,min(27.0,bed.w));
    vec4 ledge = fallHit(eye,ray,min(25.0,min(wall.w,bed.w)));
    if (wall.w<min(27.0,bed.w) && wall.w<ledge.w) { return vec4(wall.xyz,-wall.w); }
    if (ledge.w<min(25.0,bed.w)) { return vec4(ledge.xyz,-32.0-ledge.w); }
    return bed;
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = openArc();
    vec3 eye = station();
    vec3 ray = viewRay(uv);
    vec4 ground = channelHit(eye,ray,23.71);
    if (ground.w>=23.71) { ground.w = 31.0; }
    return firstBank(eye,ray,ground);
}

void main() { fragColor = draw(v_texCoord); }
