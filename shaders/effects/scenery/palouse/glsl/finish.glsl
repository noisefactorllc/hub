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
uniform float twist;
uniform float lightning;
uniform float sunbreak;
uniform float wind;
uniform float focus;
uniform float motes;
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
float openArc() {
    if (!rigChanged()) { return 0.0; }
    float moveBy = length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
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

vec3 camera() {
    float t = 6.28318531*fract(time);
    return vec3(0.41*(travel-0.5)+0.073*sin(2.0*t),1.61+0.4*(altitude-0.5)+0.04*sin(3.0*t),0.86*(approach-0.5));
}
vec3 station() {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
}

vec3 viewRay(vec2 uv) {
    float t = 6.28318531*fract(time);
    vec2 plane = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.42);
    if (moved) { plane *= rigFov(); }
    plane = turn(plane,0.019*sin(t)+0.007*cos(3.0*t));
    vec2 yz = turn(vec2(plane.y,0.986),-0.084+0.039*(altitude-0.5)+0.014*sin(2.0*t));
    vec2 xz = turn(vec2(plane.x,yz.y),0.081*(travel-0.5)-0.028*cos(t)+0.254*(1.0-smoothstep(0.637,1.32,resolution.x/resolution.y)));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));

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
// Airborne husks follow periodic arcs, silhouetted against the bright dry slot.
vec3 husks(vec3 eye, vec3 ray, float depth, float t, bool freeView) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 9; k++) {
        float z = 1.71+0.87*float(k);
        float dist = (z-eye.z)/max(0.12,ray.z);
        float layer = z;
        if (freeView) {
            float way = 2.0*step(0.0,ray.z)-1.0;
            float first = floor((eye.z-1.71)/0.87)+step(0.0,way);
            z = 1.71+0.87*(first+way*float(k));
            dist = (z-eye.z)/ray.z;
            layer = abs(z);
            if (dist<0.018 || dist>11.0) { continue; }
        }
        if (dist > depth) { continue; }
        vec2 p = eye.xy+dist*ray.xy;
        float h = t+z*1.61;
        vec2 q = p+vec2(1.91*sin(h)+0.36*cos(3.0*t-z),0.42*sin(3.0*t+z));
        float span = 0.41+0.12*layer;
        q = q/span;
        vec2 tile = floor(q);
        float id = hashCell(ivec2(tile+vec2(z*11.0)));
        float b = hashCell(ivec2(tile+vec2(z*63.0)));
        vec2 uv = fract(q)-vec2(0.17)-0.66*vec2(id,b);
        uv += 0.081*vec2(cos(t*2.0+41.0*id),sin(t+31.0*b));
        vec2 local = turn(uv*span,h*2.0+b*13.71);
        float blur = 0.0042*abs(dist-7.0*focus);
        float r = length(local/vec2(0.013+blur+0.017*b,0.005+blur));
        float cover = 1.0-smoothstep(0.26,1.19,r);
        float arc = exp(-0.61*sq(p.x+0.69*z)-1.01*sq(p.y-1.61));
        float sun = 0.27+0.71*sq(sin(2.0*h+id*11.7));
        if (freeView) {
            float gust = 0.11+0.07*sin(2.7*z+t);
            arc = max(arc,gust*exp(-sq(p.y-1.6)))*smoothstep(0.018,0.52,dist)*(1.0-smoothstep(7.1,11.0,dist));
        }
        light += vec3(0.67,0.51,0.143)*cover*arc*sun*smoothstep(0.0,0.24,depth-dist);
    }
    return light*motes;
}

vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    if (viewShift==0.0) { return husks(eye,ray,depth,t,false); }
    vec3 axis = abs(ray);
    vec3 weights = max(vec3(0.0),axis/max(max(axis.x,axis.y),axis.z)-vec3(0.8));
    weights /= weights.x+weights.y+weights.z;
    vec3 sum = vec3(0.0);
    if (weights.z>0.0) { sum += weights.z*husks(eye,ray,depth,t,true); }
    if (weights.x>0.0) { sum += weights.x*husks(eye.zyx,ray.zyx,depth,t,true); }
    if (weights.y>0.0) { sum += weights.y*husks(eye.xzy,ray.xzy,depth,t,true); }
    if (viewShift<1.0) { sum = mix(husks(eye,ray,depth,t,false),sum,viewShift); }
    return sum;
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = openArc();
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    if (sampleColor.a==0.0) { return vec4(sampleColor.rgb,1.0); }
    vec3 radiance = sampleColor.rgb+scatter(station(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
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
