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
uniform float suspension;
uniform float striation;
uniform sampler2D worldTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool moved;
float viewShift = 0.0;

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

// 0 in the original shot, 1 after the first degrees of a turn.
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

float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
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

float passage(float z) {
    float a = 0.25*z+6.28318530718*fract(time);
    return 0.611*sin(2.0*a)+0.321*sin(3.0*a+0.713)+0.157*sin(5.0*a-0.617);
}

vec3 camera() {
    float phase = 6.28318530718*fract(time);
    float z = 0.571+0.397*(approach-0.5);
    float x = mix(passage(z),passage(5.37),0.433)+0.25*(travel-0.5)+0.109*sin(3.0*phase);
    return vec3(x,1.041+0.56*altitude+0.079*cos(3.0*phase),z);
}

vec3 viewRay(vec2 uv) {
    vec3 eye = camera();
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.31);
    float phase = 6.28318530718*fract(time);
    film = turn(film,-0.029*sin(2.0*phase+0.58));
    vec2 yz = turn(vec2(film.y,0.937),-0.013-0.041*sin(3.0*phase));
    float turnAngle = 0.201*(passage(5.37)-eye.x)-0.047+0.019*sin(phase);
    vec2 xz = turn(vec2(film.x,yz.y),turnAngle);
    return normalize(vec3(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = camera();
    if (moved) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],4.4);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}
// One sheet with its own wind phase and focus distance.
vec3 sheet(vec2 p, float k, float z, float dist, float depth, float t) {
    float span = 0.71+0.036*k;
    vec2 flow = (p-(vec2(0.63*sin(t+k),0.31*cos(t*2.0+k))))/span+vec2(k*17.0);
    vec2 cell = floor(flow);
    float id = hashCell(ivec2(cell));
    vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
    vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
    delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
    float blur = 0.0024*abs(dist-6.0*focus-1.2);
    float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
    float r = dot(delta,delta)/sq(rad);
    float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
    float fade = (1.0-smoothstep(16.0,24.0,z))*smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
    return vec3(2.0,1.24706,0.41569)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
}
// Dust only floats between the walls.
float between(vec3 p) {
    return (1.0-smoothstep(1.3,1.9,abs(p.x-passage(abs(p.z)))))*smoothstep(0.05,0.2,p.y)*(1.0-smoothstep(4.1,5.3,p.y));
}
// World-aligned sheets in both halves of the canyon.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    float turned = 0.0;
    float weight = 1.0;
    if (moved) {
        if (depth <= 0.0) { return light; }
        turned = viewShift;
        weight = mix(1.0,smoothstep(0.17,0.43,abs(ray.z)),turned);
    }
    for (int i = 0; i < 14; i++) {
        if (i > 6 && !moved) { break; }
        float k = float(i%7);
        float z = 25.13274123*fract(k/7.0-fract(time));
        float at = z;
        if (i > 6) { at = -z; }
        float dist = (at-eye.z)/max(0.05,ray.z);
        if (moved) { dist = (at-eye.z)*(2.0*step(0.0,ray.z)-1.0)/max(0.05,abs(ray.z)); }
        if (dist <= 0.25 || dist >= depth || weight <= 0.0) { continue; }
        vec3 add = sheet(eye.xy+ray.xy*dist,k,z,dist,depth,t);
        if (turned > 0.0) { add *= weight*mix(1.0,between(eye+ray*dist)*smoothstep(0.0,1.5,z),turned); }
        light += add;
    }
    if (weight < 1.0) {
        // Straight at the walls a second set runs along the canyon.
        for (int i = 0; i < 4; i++) {
            float k = float(i);
            float dist = (0.8*k-1.2+passage(eye.z)-eye.x)*(2.0*step(0.0,ray.x)-1.0)/max(0.1,abs(ray.x));
            if (dist <= 0.25 || dist >= depth) { continue; }
            light += sheet(eye.zy+ray.zy*dist,k,4.0,dist,depth,t)*(1.0-weight)*between(eye+ray*dist)*smoothstep(0.1,0.4,abs(ray.x));
        }
    }
    return light*motes;
}

float intensity(vec3 c) { return dot(c,vec3(0.299,0.587,0.114)); }

vec3 resolve(ivec2 p) {
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    vec4 c = texelFetch(worldTex,p,0);
    vec4 l = texelFetch(worldTex,max(p-ivec2(1,0),ivec2(0)),0);
    vec4 r = texelFetch(worldTex,min(p+ivec2(1,0),hi),0);
    vec4 b = texelFetch(worldTex,max(p-ivec2(0,1),ivec2(0)),0);
    vec4 t = texelFetch(worldTex,min(p+ivec2(0,1),hi),0);
    vec2 jump = abs(vec2(r.a-l.a,t.a-b.a))/max(0.1,c.a);
    vec2 silhouette = smoothstep(vec2(0.04),vec2(0.32),jump);
    float gx = abs(intensity(r.rgb-l.rgb))+0.34*silhouette.x;
    float gy = abs(intensity(t.rgb-b.rgb))+0.34*silhouette.y;
    float contrast = abs(intensity(4.0*c.rgb-l.rgb-r.rgb-b.rgb-t.rgb));
    float detail = contrast/(0.10+contrast+gx+gy);
    float edge = max(silhouette.x,silhouette.y);
    float direction = (gx+0.023)/(gx+gy+0.046);
    vec3 along = mix(l.rgb+r.rgb,t.rgb+b.rgb,mix(direction,0.5,edge*0.28));
    float blend = mix(0.041+0.079*detail,0.51,edge);
    return mix(c.rgb,0.5*along,blend);
}

vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = resolve(pixel)+scatter(station(),gaze(uv),sampleColor.a,6.28318530718*fract(time));
    float grain = (hashCell(ivec2(vec2(pixel)))-0.5)*0.007;
    return vec4(clamp(expose(radiance)+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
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
