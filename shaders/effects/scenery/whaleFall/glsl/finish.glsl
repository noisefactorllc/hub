#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float erosion;
uniform float vents;
uniform float current;
uniform float plumes;
uniform float sunlight;
uniform float focus;
uniform float snow;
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

float whaleView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = tau();
    float z = 3.091*approach-0.49;
    float x = 0.964*(travel-0.29)+0.137*sin(2.0*t)-0.101*z;
    return vec3(x,0.931+0.672*altitude+0.057*sin(3.0*t),z);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.8);
    eye = clamp(eye,vec3(-6.0,0.7,-10.0),vec3(6.0,8.0,22.0));
    // Keep a low lens outside the port-side chimney.
    float abeam = (1.0-smoothstep(1.61,3.17,abs(eye.z-10.05)))*(1.0-smoothstep(5.57,6.77,eye.y));
    eye.x = max(eye.x,-6.0+1.04*abeam);
    float axis = 3.931*cos(0.143*eye.z+0.271)-2.031;
    float slope = -0.024*eye.z+0.127*sin(1.237*eye.z);
    float bank = smoothstep(1.59,4.31,abs(eye.x-axis+0.111*eye.z));
    eye.y = mix(eye.y,max(eye.y,slope+0.541+0.741*bank),whaleView());
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.57,1.45,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.19);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.049*sin(t)-0.021*cos(2.0*t));
    vec2 yz = turn(vec2(p.y,0.938-0.194*tall),0.118+0.058*altitude-0.051*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.011+0.103*approach-0.069*sin(t));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// World-aligned sheets, each with its own wind phase and focus distance.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/max(0.05,ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.454+0.019*z;
        vec2 flow = (p-(vec2(0.461*sin(t+z),0.233*cos(t*2.0+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.937;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.00061*abs(dist-6.0*focus-1.2);
        float rad = (0.00161+0.0027*id+blur+dist*0.000463)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(0.217,0.541,1.071)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*snow;
}

// Follow the ray through a drifting volume. Each flake stays far enough
// from its cell faces to contain the full circle of confusion.
vec3 suspended(vec3 eye, vec3 ray, float depth, float t) {
    float movement = whaleView();
    if (movement<=0.0) { return scatter(eye,ray,depth,t); }
    vec3 light = vec3(0.0);
    vec3 drift = vec3(0.213*sin(t),0.131*cos(2.0*t),0.173*sin(t+0.37));
    vec3 start = (eye-drift)/0.791;
    vec3 cell = floor(start);
    vec3 positive = step(vec3(0.0),ray);
    vec3 direction = 2.0*positive-vec3(1.0);
    vec3 period = vec3(0.791)/max(abs(ray),vec3(0.000001));
    vec3 edge = (cell+positive-start)*direction*period;
    float bound = min(16.0,depth);
    for (int k = 0; k < 40; k++) {
        vec2 key = cell.xy+cell.z*vec2(103.0,73.0);
        float id = hashCell(ivec2(key));
        vec3 seed = vec3(id,hashCell(ivec2(key+vec2(13.0,41.0))),hashCell(ivec2(key+vec2(71.0,19.0))));
        vec3 bob = vec3(sin(t*2.0+id*42.0),cos(t+id*75.0),sin(t+seed.z*19.0));
        vec3 rel = (cell+vec3(0.201)+0.598*seed+0.061*bob-start)*0.791;
        float d = dot(rel,ray);
        if (d>0.25 && d<bound) {
            float blur = 0.00061*abs(d-6.0*focus-1.2);
            float radius = 0.00161+0.0027*id+blur+d*0.000463;
            vec3 delta = rel-ray*d;
            float r = dot(delta,delta)/sq(radius);
            if (r<21.0) {
                float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                float fade = smoothstep(0.25,1.35,d)*smoothstep(0.0,0.44,depth-d);
                fade *= (1.0-smoothstep(12.7,16.0,d))*(1.0-smoothstep(15.0,21.0,r));
                light += vec3(0.217,0.541,1.071)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
            }
        }
        if (min(edge.x,min(edge.y,edge.z))>=bound) { break; }
        if (edge.x<=min(edge.y,edge.z)) {
            cell.x += direction.x;
            edge.x += period.x;
        } else if (edge.y<=edge.z) {
            cell.y += direction.y;
            edge.y += period.y;
        } else {
            cell.z += direction.z;
            edge.z += period.z;
        }
    }
    light *= snow;
    if (movement>=1.0) { return light; }
    return mix(scatter(eye,ray,depth,t),light,movement);
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+suspended(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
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
