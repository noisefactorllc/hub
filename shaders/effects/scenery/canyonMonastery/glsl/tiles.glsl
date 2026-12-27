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
uniform float erosion;
uniform float lamps;
uniform float sunlight;
uniform float haze;
uniform float motes;
uniform float focus;
uniform highp sampler2D ledgeTex;
uniform highp sampler2D sizeTex;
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

float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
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

vec3 authoredEye() {
    float t = tau();
    float z = 3.931*approach-2.661;
    return vec3(-1.691+0.601*(travel-0.5)-0.307*z+0.131*sin(2.0*t),1.871+0.741*altitude+0.056*sin(8.0*t),z);
}
float faceX(float z) { return 3.917-0.307*z; }
float lip(float z) {
    return -4.421+0.594*sin(0.841*z+0.33)+0.151*sin(1.78*z)+0.49*smoothstep(5.7,8.7,z);
}
float bench(float z) {
    return -3.01*smoothstep(14.71,18.41,z)-4.33*smoothstep(17.13,34.71,z)-3.69*smoothstep(34.71,41.19,z)-3.14*smoothstep(41.19,60.0,z);
}

// Travel down the canyon along the line cut by the galleries. The
// cross-canyon rail bends up the east wall as it approaches the stone.
vec3 camera() {
    vec3 eye = authoredEye();
    if (!rigChanged()) { return eye; }
    vec3 place = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),7.5);
    float dz = place.z-eye.z;
    float bend = bench(place.z);
    float side = max(0.0,place.x-eye.x-2.11);
    float lift = side*side/(side+6.41);
    place.x += bend-0.307*dz-side+1.76*side/(1.76+side);
    // Follow the west rim past the outer pillar of the return gallery.
    place.x -= 1.27*smoothstep(10.5,14.0,-place.z);
    place.y += 0.631*lift;
    float floorY = -0.89+2.31*smoothstep(-4.69,-3.87,place.x-faceX(place.z)-bend);
    float gap = max(0.0,floorY+0.571-place.y);
    place.y += gap*gap/(gap+0.521);
    return place;
}
vec3 tileRay(vec2 uv, vec2 viewport) {
    float t = tau();
    float tall = 1.0-smoothstep(0.67,1.49,viewport.x/viewport.y);
    vec2 p = (uv-vec2(0.5))*viewport/min(viewport.y,viewport.x*1.241);
    float focal = 1.029-0.347*tall;
    if (rigChanged()) { focal /= rigFov(); }
    p = turn(p,0.019*sin(2.0*t)-0.016*cos(t));
    vec2 yz = turn(vec2(p.y,focal),0.011+0.061*(0.5-altitude)+0.026*cos(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.202-0.098*(travel-0.5)-0.154*tall);
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}


vec3 keyLight() { return normalize(vec3(-1.131,0.417,1.0)); }
// Bound the screen-space footprints of the stones, tufts, and the
// projected contact shadows. Store one bit per clast in each ray tile.
vec4 swift(float k, float t) {
    float id = hashCell(ivec2(vec2(k,34.0)));
    float phase = t+1.93*id+0.097*k;
    float z = 26.13+6.11*sin(phase)+9.031*id;
    vec3 pos = vec3(-13.17+4.73*cos(phase)+2.631*cos(3.61*k),9.51+2.31*sin(2.0*phase+1.21*k)+1.71*cos(0.71*k),z);
    return vec4(pos,id);
}
vec4 draw(vec2 pixel) {
    vec2 viewport = vec2(textureSize(sizeTex,0));
    vec3 eye = camera();
    // Camera basis and rays use the output aspect, including portrait.
    vec2 uv = pixel/vec2(128.0,72.0);
    vec3 ray = tileRay(uv,viewport);
    float slope = length(vec2(viewport.x/128.0,viewport.y/72.0))/min(viewport.y,viewport.x*1.241);
    float cone = 0.741*slope/(1.029-0.347*(1.0-smoothstep(0.67,1.49,viewport.x/viewport.y)));
    if (rigChanged()) { cone *= rigFov(); }
    // Allow for rounding of the reduced world texture relative to the output.
    cone += 1.5*max(1.0,rigFov())/min(viewport.x,viewport.y);
    uint birds = 0u;
    uint rock = 0u;
    uint grass = 0u;
    uint shadow = 0u;
    for (int i = 0; i<23; i++) {
        vec4 site = texelFetch(ledgeTex,ivec2(i,0),0);
        vec3 delta = site.xyz-eye;
        float r = site.w;
        float pad = length(delta)*cone;
        float d = dot(delta,ray);
        float miss = length(delta-d*ray);
        uint bit = 1u << uint(i);
        vec3 bird = swift(float(i),tau()).xyz-eye;
        float extent = 0.873+length(bird)*cone;
        // Reject only footprints entirely behind the eye, including the
        // angular allowance at the edge of the tile.
        float birdDepth = dot(bird,ray);
        if (birdDepth > -extent && length(bird-birdDepth*ray)<extent) { birds = birds | bit; }
        float rockExtent = 2.13*r+pad;
        float grassExtent = 1.73*r+1.241+pad;
        if (d > -rockExtent && miss < rockExtent) { rock = rock | bit; }
        if (i<15 && d > -grassExtent && miss < grassExtent) { grass = grass | bit; }
        vec3 perp = cross(ray,keyLight());
        if (d > -(3.8*r+pad) && abs(dot(delta,perp))<1.211*r*length(perp)+pad+4.61*r*cone+0.061) { shadow = shadow | bit; }
    }
    return vec4(float(rock|shadow),float(grass),float(rock),float(birds));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
