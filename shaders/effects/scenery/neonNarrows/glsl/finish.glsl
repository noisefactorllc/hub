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
uniform float neon;
uniform float windows;
uniform float vapor;
uniform float traffic;
uniform float rain;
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
float camPhase = 0.0;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}
float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
vec3 camera() {
    float t = camPhase;
    return vec3(1.397*(travel-0.5)+0.143*sin(2.0*t),1.921+1.064*altitude+0.079*sin(t),1.217*(approach-0.5));
}
vec3 viewRay(vec2 uv) {
    float t = camPhase;
    float tall = 1.0-smoothstep(0.63,1.57,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.271);
    p = turn(p,0.069+0.021*sin(t)+0.011*sin(3.0*t));
    vec2 yz = turn(vec2(p.y,1.018-0.249*tall),0.121+0.118*altitude+0.013*sin(2.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),-0.063*(travel-0.5)+0.039*sin(t)+0.113*tall);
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
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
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

// One curtain of rain, k counts them from the eye.
vec3 curtainOf(vec2 p, float k, float dist, float depth, float side, float t) {
    float x = p.x-0.167*p.y;
    vec2 q = vec2(x*13.16,p.y*1.713)+vec2(43.01*k,fract(time)*31.0);
    vec2 cell = floor(q);
    cell.y = floor(31.0*fract(cell.y/31.0)+0.01);
    float id = hashCell(ivec2(cell));
    float dx = fract(q.x)-0.157-0.685*id;
    float len = fract(q.y)-0.491;
    float width = 0.007+0.0033*dist+focus*0.023;
    float streak = bell(dx/width)*bell(len*6.817)*sq(id)*smoothstep(0.0,0.078,min(fract(q.y),1.0-fract(q.y)));
    float fade = smoothstep(0.0,0.271,depth-dist);
    vec3 tint = mix(vec3(0.271,0.617,0.871),vec3(1.371,0.083,0.419),smoothstep(0.231,0.73,-side));
    return tint*streak*fade*(0.307+0.083*cos(4.0*t+k));
}
vec3 scatter(vec3 eye, vec3 d, float depth, float t) {
    vec3 rainColor = vec3(0.0);
    float weight = 1.0;
    float ahead = d.z;
    float start = 0.0;
    float thin = 1.0;
    if (moved) {
        // The rain falls around the eye, wherever it goes.
        ahead = max(0.00001,abs(d.z));
        weight = mix(1.0,smoothstep(0.31,0.61,ahead),viewShift);
        start = eye.z-baseEye.z;
        thin = mix(1.0,smoothstep(0.13,0.47,length(d.xz)),viewShift);
    }
    for (int i = 0; i < 6; i++) {
        float k = float(i);
        float z = 1.411+k*(0.949+0.23*k);
        float dist = (z-(eye.z-start))/ahead;
        if (dist >= depth || (moved && (dist < 0.0 || weight <= 0.0))) { continue; }
        rainColor += curtainOf(eye.xy+d.xy*dist,k,dist,depth,d.x,t)*weight;
    }
    if (weight < 1.0) {
        for (int i = 0; i < 6; i++) {
            float k = float(i);
            float dist = (1.411+k*(0.949+0.23*k))/max(0.05,abs(d.x));
            if (dist >= depth) { continue; }
            rainColor += curtainOf(eye.zy+d.zy*dist,k,dist,depth,d.x,t)*(1.0-weight)*smoothstep(0.31,0.61,abs(d.x));
        }
    }
    return rainColor*rain*thin;
}

vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    camPhase = tau();
    baseEye = camera();
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+scatter(station(),gaze(uv),sampleColor.a,6.28318530718*fract(time));
    ivec2 extent = ivec2(textureSize(worldTex,0))-ivec2(1);
    vec2 centered = uv-vec2(0.5);
    float dispersion = 1.846*dot(centered,centered)*resolution.y/720.0;
    ivec2 delta = ivec2(floor(3.0*dispersion*centered+0.5));
    vec3 a = texelFetch(worldTex,clamp(pixel+delta,ivec2(0),extent),0).rgb;
    vec3 b = texelFetch(worldTex,clamp(pixel-delta,ivec2(0),extent),0).rgb;
    radiance += vec3(a.r-sampleColor.r,0.0,b.b-sampleColor.b)*0.121;
    vec3 flare = vec3(0.0);
    vec3 streak = vec3(0.0);
    for (int i = 0; i < 12; i++) {
        float j = float(i);
        float angle = j*2.39996;
        float size = (1.0+0.55*j)*resolution.y/720.0;
        vec2 offset = vec2(cos(angle),sin(angle));
        ivec2 tap = pixel+ivec2(floor(offset*size+0.5));
        vec3 light = texelFetch(worldTex,clamp(tap,ivec2(0),extent),0).rgb;
        float lum = max(light.r,max(light.g,light.b));
        flare += light*smoothstep(0.71,1.79,lum)/(1.0+0.37*j);
        ivec2 axis = pixel+ivec2(int((j-5.5)*4.01),0);
        vec3 spark = texelFetch(worldTex,clamp(axis,ivec2(0),extent),0).rgb;
        streak += spark*smoothstep(2.0,6.0,max(spark.r,spark.b))/(1.0+abs(j-5.5));
    }
    radiance += flare*0.042+streak*vec3(0.026,0.042,0.071);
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
