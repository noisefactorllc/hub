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
uniform float aperture;
uniform float sway;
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

float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}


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

float orchidView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float t = 6.28318530718*fract(time);
    return vec3(0.481*(travel-0.5)-0.067,0.496+0.311*(altitude-0.5)+0.041*cos(t),0.691*(approach-0.5)-0.231);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    if (eye.y<0.271) { eye.y = 0.18+0.008281/(0.362-eye.y); }
    return eye;
}
vec3 viewRay(vec2 uv) {
    float portrait = 1.0-smoothstep(0.67,1.471,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.53);
    if (rigChanged()) { film *= rigFov(); }
    float t = 6.28318530718*fract(time);
    film = turn(film,0.014*sway*sin(t));
    vec2 yz = turn(vec2(film.y,0.941-0.251*portrait),-0.093-0.031*cos(t*2.0)-0.131*portrait);
    vec2 xz = turn(vec2(film.x,yz.y),-0.051+0.047*(travel-0.5)-0.061*portrait);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
// Wind carries the grains between the trumpet flowers. Sample crossed layers
// with a projected-area weight, including rays looking back along the shore.
vec3 seedLayer(vec3 eye, vec3 ray, vec3 axis, vec3 side, vec3 rise, float salt, float depth, float t) {
    float speed = dot(axis,ray);
    if (abs(speed)<0.025) { return vec3(0.0); }
    float base = dot(axis,eye);
    float start = floor(base*0.713-salt+0.5);
    float direction = 2.0*step(0.0,speed)-1.0;
    vec3 light = vec3(0.0);
    for (int i = 0; i<10; i++) {
        float plane = start+direction*float(i);
        float idZ = plane+salt;
        float dist = (idZ/0.713-base)/speed;
        if (dist<0.051) { continue; }
        if (dist>=depth || dist>11.0) { break; }
        vec3 p = eye+ray*dist;
        float altitudeMask = smoothstep(0.037,0.59,p.y)*(1.0-smoothstep(1.61,3.71,p.y));
        if (altitudeMask<=0.0) { continue; }
        vec2 flow = vec2(dot(side,p),dot(rise,p))+vec2(0.67*sin(t+idZ),0.43*cos(2.0*t-idZ));
        vec2 index = floor(flow)+vec2(47.0*plane,123.0*salt);
        float id = hashCell(ivec2(floor(index)));
        vec2 offset = vec2(id,hashCell(ivec2(floor(index)+vec2(11.0,3.0))))-vec2(0.5);
        vec2 delta = fract(flow)-vec2(0.5)-0.61*offset;
        delta += 0.087*vec2(cos(2.0*t+73.0*id),sin(t+41.0*id));
        float blur = abs(dist-6.0*focus-1.2);
        float radius = 0.0039+0.0031*id+0.0017*blur+0.0011*dist;
        float r2 = dot(delta,delta)/sq(radius);
        float gate = smoothstep(0.031,0.61,dist)*(1.0-smoothstep(7.51,10.81,dist))*smoothstep(0.0,0.37,depth-dist);
        float flash = sq(0.5+0.5*sin(3.0*t+79.0*id));
        light += vec3(1.79,1.41,0.691)*(exp(-r2)+0.073*exp(-0.13*r2))*gate*altitudeMask*flash;
    }
    return light*sq(speed)*smoothstep(0.025,0.11,abs(speed));
}

vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/max(0.05,ray.z);
        if (dist>=depth) { break; }
        vec2 p = eye.xy+ray.xy*dist;
        if (p.y>3.411 || p.x>0.861 || p.y< -0.641) { break; }
        float span = 0.56+0.04*z;
        vec2 flow = (p-(vec2(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.0011*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += (1.0-smoothstep(1.431,3.41,p.y))*(1.0-smoothstep(-0.761,0.861,p.x))*vec3(2.0,1.55294,0.70588)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    if (!rigChanged()) { return light*motes*0.371; }
    vec3 x = vec3(1.0,0.0,0.0);
    vec3 y = vec3(0.0,1.0,0.0);
    vec3 zAxis = vec3(0.0,0.0,1.0);
    vec3 grains = seedLayer(eye,ray,zAxis,x,y,0.319,depth,t);
    grains += seedLayer(eye,ray,x,zAxis,y,0.821,depth,t);
    grains += seedLayer(eye,ray,y,x,zAxis,0.533,depth,t);
    return mix(light,grains,orchidView())*motes*0.371;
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

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    float contact = 0.0;
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*resolution.y/720.0;
        vec4 tap = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0);
        vec3 spill = tap.rgb;
        float depth = (sampleColor.w-tap.w)/max(0.31,sampleColor.w);
        contact += smoothstep(0.009,0.047,depth)*(1.0-smoothstep(0.107,0.449,depth));
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance *= exp(-0.071*contact);
    radiance += halo*0.043;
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
