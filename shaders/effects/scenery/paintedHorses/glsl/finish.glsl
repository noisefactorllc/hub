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
uniform float ochre;
uniform float torch;
uniform float karst;
uniform float skylight;
uniform float embers;
uniform float pools;
uniform sampler2D worldTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float cycle() { return 6.28318530718*fract(time); }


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

float horseView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

// Keep the free camera within the limestone passage. Ease toward the
// sides, ceiling and uneven bank while leaving longitudinal travel free.
float clearance(float value, float anchor, float lo, float hi) {
    float rise = hi-anchor;
    float fall = anchor-lo;
    if (value>anchor) { return anchor+rise*(value-anchor)/(rise+value-anchor); }
    return anchor-fall*(anchor-value)/(fall+anchor-value);
}

vec3 shotEye() {
    float t = cycle();
    return vec3(-0.323+0.619*(approach-0.5)+0.181*sin(t*2.0),0.989+0.431*altitude+0.031*cos(t*5.0),12.0*fract(travel));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 place = rigOrigin(shotEye(),vec3(cos(0.637),0.0,-sin(0.637)),vec3(0.0,1.0,0.0),vec3(sin(0.637),0.0,cos(0.637)),2.0);
    place.z = 12.0*fract(place.z/12.0);
    vec3 home = shotEye();
    place.x = clearance(place.x,home.x,-0.84,1.019);
    place.y = clearance(place.y,home.y,0.932,2.078);
    return place;
}
vec3 viewRay(vec2 uv) {
    float portrait = 1.0-smoothstep(0.63,1.317,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.23);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.019*cos(cycle()));
    vec2 yz = turn(vec2(p.y,0.953-0.31*portrait),-0.089-0.037*sin(cycle()*2.0));
    vec2 xz = turn(vec2(p.x,yz.y),-0.637-0.031*cos(cycle())-0.157*portrait);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(cos(0.637),0.0,-sin(0.637)),vec3(0.0,1.0,0.0),vec3(sin(0.637),0.0,cos(0.637)));
}

vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.26*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}

// Track sparks in the same periodic corridor as the mural.
vec3 shotCinders(vec3 ray, float zMax) {
    if (ray.z<0.071) { return vec3(0.0); }
    vec3 eye = camera();
    vec3 total = vec3(0.0);
    float t = cycle();
    for (int j = 0; j < 8; j++) {
        float z = 1.5*float(j)+0.73;
        float d = (12.0*fract((z-eye.z)/12.0))/ray.z;
        if (d<0.19 || d>min(zMax,9.731)) { continue; }
        vec2 p = eye.xy+ray.xy*d;
        if (p.x<0.217) { continue; }
        float band = float(j);
        vec2 m = (p-vec2(0.23*sin(3.0*t+band),0.19*cos(t+band)))/0.391;
        vec2 i = floor(m)+vec2(0.0,band*37.0);
        float seed = hashCell(ivec2(i));
        vec2 q = fract(m)-vec2(0.5)-0.617*(vec2(seed,hashCell(ivec2(i+vec2(1.0,37.0))))-vec2(0.5));
        q += 0.079*vec2(sin(2.0*t+seed*137.0),cos(3.0*t+seed*23.0));
        float radius = (0.0013+0.0041*seed+0.00071*d+0.0021*abs(d-3.7))/0.391;
        float r = dot(q,q)/sq(radius);
        float light = sq(sq(sat(0.47+0.53*sin(seed*87.0+t*4.0))));
        float fade = smoothstep(0.19,1.17,d)*(1.0-smoothstep(5.37,9.61,d))*smoothstep(0.0,0.17,zMax-d);
        vec3 c = mix(vec3(1.37,0.471,0.091),vec3(0.839,0.361,0.131),smoothstep(2.3,5.37,d));
        total += c*fade*smoothstep(0.217,1.237,p.x)*light*(exp(-r)+0.035*exp(-0.137*r));
    }
    return total*embers;
}

// Trace the occupied cells along the sightline. Each ember and its halo
// stay inside one cell, including at the wrap between corridor sections.
vec3 cinders(vec3 ray, float zMax) {
    float motion = horseView();
    if (motion<=0.0) { return shotCinders(ray,zMax); }
    float stopAt = min(zMax,9.61);
    if (stopAt<0.19 || embers<=0.0) { return vec3(0.0); }
    vec3 eye = camera();
    float t = cycle();
    vec3 total = vec3(0.0);
    vec3 cell = floor((eye+ray*0.19)/0.6);
    vec3 side = step(vec3(0.0),ray);
    vec3 stride = side*2.0-vec3(1.0);
    vec3 inv = vec3(1.0)/max(abs(ray),vec3(0.0000001));
    vec3 next = ((cell+side)*0.6-eye)*stride*inv;
    for (int j = 0; j<32; j++) {
        vec2 key = vec2(cell.x+37.0*cell.y,cell.z-20.0*floor(cell.z/20.0));
        float seed = hashCell(ivec2(key));
        float west = hashCell(ivec2(key+vec2(13.0,41.0)));
        float north = hashCell(ivec2(key+vec2(71.0,53.0)));
        vec3 offset = vec3(seed,west,north)-vec3(0.5);
        vec3 drift = vec3(sin(3.0*t+west*89.1),cos(2.0*t+seed*53.3),sin(t+north*39.1));
        vec3 center = (cell+vec3(0.5))*0.6+offset*0.311+drift*vec3(0.057,0.079,0.043);
        vec3 gap = center-eye;
        float d = dot(gap,ray);
        if (d>0.19 && d<stopAt && center.y>0.163) {
            vec3 offsetRay = gap-ray*d;
            float radius = 0.0013+0.0041*seed+0.00071*d+0.0021*abs(d-3.7);
            float r = dot(offsetRay,offsetRay)/sq(radius);
            if (r<31.0) {
                float heat = sq(sq(sat(0.47+0.53*sin(seed*87.0+t*4.0))));
                float fade = smoothstep(0.19,1.17,d)*(1.0-smoothstep(5.37,9.61,d))*smoothstep(0.0,0.17,zMax-d);
                float firelight = 0.17+0.83*smoothstep(-0.63,1.237,center.x);
                vec3 glow = mix(vec3(1.37,0.471,0.091),vec3(0.839,0.361,0.131),smoothstep(2.3,5.37,d));
                float halo = (exp(-r)+0.035*exp(-0.137*r))*(1.0-smoothstep(0.049,0.064,length(offsetRay)));
                total += glow*fade*firelight*heat*halo;
            }
        }
        float leave = min(next.x,min(next.y,next.z));
        if (leave>=stopAt) { break; }
        vec3 crossed = step(next,vec3(leave));
        cell += stride*crossed;
        next += inv*0.6*crossed;
    }
    total *= embers;
    if (motion<1.0) { total = mix(shotCinders(ray,zMax),total,motion); }
    return total;
}

vec4 draw(vec2 uv) {
    ivec2 pos = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 scene = texelFetch(worldTex,pos,0);
    float grit = hashCell(ivec2(floor(uv*resolution)))-0.5;
    return vec4(clamp(expose(scene.rgb+cinders(viewRay(uv),abs(scene.a)))+vec3(0.013*grit),vec3(0.0),vec3(1.0)),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(v_texCoord)); }
