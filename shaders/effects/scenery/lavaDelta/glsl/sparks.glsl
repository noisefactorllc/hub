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
uniform float surf;
uniform float sheen;
uniform float twilight;
uniform float incandescence;
uniform float steam;
uniform float ejecta;
uniform sampler2D seaTex;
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

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cycle(float s) { return 24.0*fract(s/24.0+0.5)-12.0; }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
vec3 camera() {
    float t = wave();
    float coast = fract(travel);
    return vec3(3.173+2.471*(approach-0.5)+0.237*cos(2.0*t),3.321+1.421*altitude,24.0*fract(coast+0.6041666667));
}
vec3 station() {
    if (!moved) { return camera(); }
    vec3 place = rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),8.0);
    place.z = 24.0*fract(place.z/24.0);
    return place;
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    float tall = 1.0-smoothstep(0.61,1.51,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.217*resolution.x);
    if (moved) { p *= rigFov(); }
    p = turn(p,0.0071*sin(t*2.0+1.61));
    vec2 yz = turn(vec2(p.y,1.031-0.207*tall),0.217+0.071*tall+0.073*(altitude-0.5)+0.019*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.137+0.071*tall+0.271*(approach-0.5)+0.071*sin(2.0*t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!moved) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec2 impact(float id) {
    if (id < 0.5) { return vec2(0.77,3.19); }
    if (id < 1.5) { return vec2(3.671,5.89); }
    if (id < 2.5) { return vec2(0.411,15.51); }
    return vec2(3.511,18.11);
}
float coastline(float z) {
    float a = cp(z);
    return 2.237+2.291*cos(2.0*a-4.189)+0.319*sin(7.0*a+1.73)+0.139*cos(a*19.0+0.71);
}

// The spatter launches from the same mouths as the steam.
float waveLevel(vec2 point) {
    vec2 q = fract(point/24.0)*640.0-vec2(0.5);
    ivec2 a = (ivec2(floor(q))+ivec2(640))%ivec2(640);
    ivec2 b = (a+ivec2(1))%ivec2(640);
    vec2 uv = fract(q);
    float x = mix(texelFetch(seaTex,a,0).x,texelFetch(seaTex,ivec2(b.x,a.y),0).x,uv.x);
    float y = mix(texelFetch(seaTex,ivec2(a.x,b.y),0).x,texelFetch(seaTex,b,0).x,uv.x);
    return mix(x,y,uv.y);
}
// The bins and lookup share the rotating program frame.
vec3 binFrame(vec3 p) {
    if (!moved) { return p; }
    vec3 aligned = (viewMatrix*vec4(p.x,p.y,-p.z,0.0)).xyz;
    return vec3(aligned.x,aligned.y,-aligned.z);
}
float edgeFade(float z, float heading, bool spray) {
    float tail = z-9.0*heading+12.0;
    if (heading<0.0) { tail = 24.0-tail; }
    float head = 24.0-tail;
    float k = abs(heading);
    float nearFade = smoothstep(3.0,4.17,tail);
    float farFade = smoothstep(1.0,8.0,head);
    if (spray) {
        nearFade = smoothstep(3.23,4.617,tail);
        farFade = smoothstep(3.0,10.0,head);
    }
    return mix(smoothstep(0.0,3.0,tail),nearFade,k)*mix(smoothstep(0.0,3.0,head),farFade,k);
}
vec4 draw(vec2 pixel) {
    moved = rigChanged();
    viewShift = leaving();
    float id = floor(pixel.x);
    float k = floor(id/160.0);
    vec2 mouth = impact(k);
    vec3 eye = station();
    if (eye.y<0.8 && eye.y<waveLevel(eye.xz)) { return vec4(0.0); }
    float heading = clamp(viewMatrix[2].z,-1.0,1.0);
    float margin = 12.0-9.0*heading;
    float z = 24.0*fract((mouth.y-eye.z+margin)/24.0)-margin;
    float a = hashCell(ivec2(vec2(id,17.0)));
    float b = hashCell(ivec2(vec2(id,23.0)));
    float c = hashCell(ivec2(vec2(id,61.0)));
    float angle = 6.2831853*c;
    float life = fract(a+(5.0+floor(5.0*b))*fract(time));
    // The wind strips the crests. Each droplet follows its own arc
    // above a fixed patch of the breaking wave.
    if (id>=640.0) {
        float key = floor((id-640.0)/32.0);
        float az = 24.0*hashCell(ivec2(vec2(key,7.0)));
        float ax = coastline(az)+0.521+3.773*sq(hashCell(ivec2(vec2(key,213.0))));
        vec2 samplePos = vec2(ax,az)+vec2(0.491*(c-0.5),0.613*(b-0.5));
        vec4 sea = texelFetch(seaTex,ivec2(floor(fract(samplePos/24.0)*640.0)),0);
        float lift = (0.461+2.711*a*a)*(0.331+0.897*surf);
        float rz = 24.0*fract((samplePos.y-eye.z+margin)/24.0)-margin;
        float breeze = 0.639-1.33*b;
        float drift = (0.211+0.63*surf)*life;
        vec3 seed = vec3(samplePos.x-eye.x,sea.x-eye.y,rz);
        vec3 pos = seed+vec3(-drift,life*(1.0-life)*lift,drift*breeze);
        float cover = smoothstep(0.0,0.13,life)*(1.0-smoothstep(0.51,1.0,life));
        cover *= edgeFade(rz,heading,true);
        float crest = smoothstep(0.043,0.341,sea.r+0.193*sea.w);
        return vec4(binFrame(pos),cover*crest);
    }
    float push = 0.61+0.317*cos(wave()*5.0+1.91*k);
    float reach = 0.411+1.311*b;
    float up = 2.11+6.317*sq(hashCell(ivec2(vec2(id,71.0))))*push;
    vec3 v = vec3(0.611+cos(angle)*reach,up,sin(angle)*reach-0.391);
    vec3 p = vec3(mouth.x-eye.x+0.171+0.241*(a-0.5),0.11-eye.y,z-0.171);
    p += v*life-vec3(0.0,(up+0.11)*life*life,0.0);
    float bright = smoothstep(0.0,0.071,life)*(1.0-smoothstep(0.53,1.0,life))*edgeFade(z,heading,false);
    return vec4(binFrame(p),bright);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
