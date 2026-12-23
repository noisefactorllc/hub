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
uniform float gust;
uniform float furl;
uniform sampler2D harvestTex;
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


vec3 filmPoint(vec3 p) {
    if (!moved) { return p; }
    vec3 q = p.x*viewMatrix[0].xyz+p.y*viewMatrix[1].xyz-p.z*viewMatrix[2].xyz;
    return vec3(q.xy/rigFov(),-q.z);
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
// Tile in ray slopes rather than the output aspect ratio. All off-axis
// slopes share the boundary buckets, including the portrait fringes.
float droop(float id, float seed) {
    if (id > 0.942) { return 0.836; }
    return 0.23+0.61*seed;
}

vec2 meadowTile(vec2 p) {
    return clamp(vec2(0.5,0.58)+vec2(0.341,0.702)*p,vec2(0.0),vec2(0.99999));
}
// A rational quadratic projects inside its positive-depth control
// triangle. Include the full seed plume and the antialiasing margin.
vec2 bladeRange(int index, int row, float line, vec3 eye) {
    vec4 base = texelFetch(harvestTex,ivec2(index,3*row),0);
    vec4 tilt = texelFetch(harvestTex,ivec2(index,3*row+1),0);
    vec4 bend = texelFetch(harvestTex,ivec2(index,3*row+2),0);
    vec3 origin = base.xyz-eye;
    vec3 across = vec3(tilt.x,0.0,tilt.y);
    vec3 rise = vec3(-tilt.y*tilt.z,base.w,tilt.x*tilt.z);
    float fall = droop(bend.z,bend.w);
    vec3 along = rise*(1.0+fall)+across*bend.x;
    vec3 arc = across*bend.y-rise*fall;
    float halfWidth = tilt.w+0.008;
    vec3 edge = across*halfWidth;
    if (moved) {
        origin = filmPoint(origin);
        along = filmPoint(along);
        arc = filmPoint(arc);
        edge = filmPoint(edge);
    }
    // Enclose the whole quadratic before projecting the subintervals.
    vec2 mid = origin.yz+0.5*along.yz;
    vec2 tip = origin.yz+along.yz+arc.yz;
    vec2 low = min(origin.yz,min(mid,tip))-abs(edge.yz);
    vec2 high = max(origin.yz,max(mid,tip))+abs(edge.yz);
    if (high.y < -0.001) { return vec2(1.0,0.0); }
    if (low.y > 0.012) {
        float y0 = min(low.x/low.y,low.x/high.y);
        float y1 = max(high.x/low.y,high.x/high.y);
        if ((line<79.0 && 46.4+56.16*y0>line+1.02) ||
            (line>0.0 && 46.4+56.16*y1<line-0.02)) { return vec2(1.0,0.0); }
    }
    float lo = 1.0;
    float hi = 0.0;
    for (int j = 0; j < 6; j++) {
        float t = float(j)/6.0;
        vec3 a = origin+t*(along+t*arc);
        vec3 b = a+(along+2.0*arc*t)/12.0;
        vec3 c = a+(along+arc*(2.0*t+1.0/6.0))/6.0;
        vec3 p = min(a,min(b,c))-abs(edge);
        vec3 q = max(a,max(b,c))+abs(edge);
        if (q.z<=0.0) { continue; }
        if (p.z <= 0.01) { return vec2(0.0,1.0); }
        vec2 minB = meadowTile(min(p.xy/p.z,p.xy/q.z));
        vec2 maxB = meadowTile(max(q.xy/p.z,q.xy/q.z));
        if (minB.y*80.0 > line+1.001 || maxB.y*80.0 < line-0.001) { continue; }
        lo = min(lo,minB.x);
        hi = max(hi,maxB.x);
    }
    return vec2(lo,hi);
}

vec4 draw(vec2 pixel) {
    moved = rigChanged();
    viewShift = leaving();
    if (pixel.x>=48.0 && viewShift<=0.0) { return vec4(0.0); }
    int i = 2*int(pixel.x);
    int row = int(pixel.y)/80;
    float line = float(int(pixel.y)%80);
    vec3 eye = station();
    return vec4(bladeRange(i,row,line,eye),bladeRange(i+1,row,line,eye));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
