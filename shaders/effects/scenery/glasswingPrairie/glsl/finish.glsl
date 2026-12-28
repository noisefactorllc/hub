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
uniform sampler2D worldTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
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
// World-aligned sheets, each with its own wind phase and focus distance.
vec3 drift(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    if (abs(ray.z)<0.00001) { return light; }
    float sense = step(0.0,ray.z)*2.0-1.0;
    float first = floor((eye.z-1.5)/2.45)+step(0.0,ray.z);
    for (int k = 0; k < 8; k++) {
        if (!moved && k==7) { break; }
        float sheet = first+float(k)*sense;
        float z = sheet*2.45+1.5;
        float dist = (z-eye.z)/ray.z;
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.243+0.037*z;
        vec2 flow = (p-(vec2(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float nearBed = (1.0-smoothstep(1.02,1.73,p.y))*(1.0-smoothstep(1.5,3.91,dist));
        float blur = 0.00082*abs(dist-4.0*focus-0.85)+0.0037*nearBed;
        float rad = (0.00127+0.00268*id+blur+dist*0.00047)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        fade *= 1.0-smoothstep(0.053,0.094,length(delta));
        if (moved) {
            float keep = step(-0.5,sheet)*step(sheet,6.5);
            fade *= mix(keep,1.0-smoothstep(14.0,17.11,dist),viewShift);
        }
        fade *= (1.0-smoothstep(1.41,3.1,p.y))*(0.18+0.82*smoothstep(0.21,0.71,id));
        light += vec3(4.1,1.9,0.57)*(1.11+1.52*nearBed)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes;
}
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    float side = viewShift*smoothstep(-0.14,0.14,abs(ray.x)-abs(ray.z));
    vec3 light = vec3(0.0);
    if (side<1.0) { light = drift(eye,ray,depth,t); }
    if (side>0.0) { light = mix(light,drift(eye.zyx,ray.zyx,depth,t),side); }
    return light;
}


vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = leaving();
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+scatter(station(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    float soft = 1.0-smoothstep(0.691+0.61*focus,1.144+0.71*focus,sampleColor.a);
    vec3 lens = sampleColor.rgb;
    float mass = 1.0;
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*resolution.y/720.0;
        vec4 q = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0);
        float w = (1.0-smoothstep(0.137,0.821,q.a-sampleColor.a))*bell(float(i)*0.191);
        lens += q.rgb*w;
        mass += w;
        vec3 spill = q.rgb;
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance += (lens/mass-sampleColor.rgb)*soft+halo*0.016;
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
