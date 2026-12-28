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
uniform float sunlight;
uniform float ripples;
uniform float wind;
uniform float motes;
uniform float focus;
uniform sampler2D worldTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
// The view is constant during traversal. Evaluate it once per ray.
bool moved;
float viewShift = 0.0;
vec3 baseEye;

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

vec3 camera() {
    float t = fract(time)*6.28318531;
    return vec3(4.517+0.637*(travel-0.5)+0.081*cos(t*2.0),1.311+0.491*altitude+0.055*cos(t*3.0),3.1+10.3*approach+0.39*sin(t));
}

vec3 viewRay(vec2 uv) {
    float t = fract(time)*6.28318531;
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.33);
    film = turn(film,0.013*sin(t+1.1));
    vec2 yz = turn(vec2(film.y,0.967),-0.071-0.049*(altitude-0.5));
    vec2 xz = turn(vec2(film.x,yz.y),0.232-0.057*(travel-0.5));
    return normalize(vec3(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = baseEye;
    if (moved) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],3.5);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}
// The court is alike on both sides of its middle. A ray that turns back runs
// forward through the mirrored half.
vec3 faced(vec3 v, float back) {
    return vec3(v.xy,v.z*(1.0-2.0*back));
}

// One standing sheet, z along the court.
vec3 sheet(vec2 p, float z, float dist, float depth, float t) {
    float span = 0.56+0.04*z;
    vec2 flow = (p-(vec2(1.36*sin(t+z),0.37*cos(t*2.0+z))))/span+vec2(z*17.0);
    vec2 cell = floor(flow);
    float id = hashCell(ivec2(cell));
    vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
    vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
    delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
    float blur = min(0.018,0.0024*abs(dist-6.0*focus-1.2));
    float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
    float r = dot(delta,delta)/sq(rad);
    float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
    float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
    return vec3(1.73,0.88,0.19)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
}

// World-aligned sheets, each with its own wind phase and focus distance.
vec3 scatter(vec3 origin, vec3 gazeRay, float depth, float t) {
    vec3 eye = origin;
    vec3 ray = gazeRay;
    vec3 light = vec3(0.0);
    float weight = 1.0;
    if (moved) {
        // The sheets stand in both halves of the court.
        float back = 1.0-step(0.0,ray.z);
        eye = faced(eye,back);
        ray = faced(ray,back);
        weight = mix(1.0,smoothstep(0.07,0.27,ray.z),viewShift);
    }
    for (int k = 0; k < 14; k++) {
        if (k>6 && (!moved || eye.z>0.0)) { break; }
        float z = float(k)*2.45+1.5;
        float at = z;
        if (k>6) {
            z = float(k-7)*2.45+1.5;
            at = -z;
        }
        float dist = (at-eye.z)/max(0.05,ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        if (moved && (abs(p.x)>9.7 || p.y>13.0)) { continue; }
        light += sheet(p,z,dist,depth,t)*weight;
    }
    if (weight<1.0) {
        // Straight across the court a second set runs along it.
        for (int k = 0; k < 4; k++) {
            float x = float(k)*2.7-4.05;
            float dist = (x-eye.x)*(2.0*step(0.0,ray.x)-1.0)/max(0.08,abs(ray.x));
            if (dist <= 0.25 || dist >= depth) { continue; }
            vec2 p = eye.zy+ray.zy*dist;
            if (abs(p.x)>17.0 || p.y>13.0) { continue; }
            light += sheet(vec2(abs(p.x),p.y),5.0+x,dist,depth,t)*(1.0-weight);
        }
    }
    return light*motes;
}

vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    baseEye = camera();
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+scatter(station(),gaze(uv),sampleColor.a,6.28318530718*fract(time));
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
