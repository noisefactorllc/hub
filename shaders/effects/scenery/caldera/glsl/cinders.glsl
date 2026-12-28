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
uniform float eruption;
uniform float wind;
uniform float charge;
uniform float river;
uniform float shimmer;
uniform float embers;
uniform sampler2D sceneTex;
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
float lensRatio;
vec3 rimOrigin;
float sweep;
vec3 observer;

float openArc() {
    if (!moved) { return 0.0; }
    float moveBy = length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(lensRatio-1.0));
}
vec3 rimEye() {
    float phase = 6.28318530718*fract(time);
    return vec3(0.178*(travel-0.5)+0.026*sin(phase),0.244+0.057*(altitude-0.5),0.147*(approach-0.5));
}
vec3 station() {
    if (!moved) { return rimOrigin; }
    return rigOrigin(rimOrigin,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.0);
}
vec3 ventRay(vec2 film) {
    vec3 local = normalize(vec3(film,1.0)-rimOrigin);
    if (!moved) { return local; }
    return rigDirection(local,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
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

float fbm(vec2 p) {
    vec2 q = p;
    float a = 0.52;
    float h = 0.0;
    for (int i = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2(3.75);
        a *= 0.5;
    }
    return h;
}

float sat(float a) {
    return clamp(a,0.0,1.0);
}

float sq(float x) {
    return x*x;
}

vec2 unit(float a) {
    return vec2(cos(a),sin(a));
}

vec2 spin(vec2 p, float a) {
    vec2 cs = unit(a);
    return vec2(dot(vec2(cs.x,-cs.y),p),dot(cs.yx,p));
}

float ink(float d, float aa) {
    return 1.0-smoothstep(-aa,aa,d);
}

float glow(float r, float s) {
    return 1.0/(1.0+sq(r/s));
}

float scaleView() {
    return max(1.0/resolution.y,1.12/resolution.x);
}

vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
}

vec3 film(vec3 c) {
    vec3 x = max(c,vec3(0.0));
    vec3 mapped = x*(x*2.51+vec3(0.03))/(x*(2.43*x+vec3(0.59))+vec3(0.14));
    return sqrt(clamp(mapped,vec3(0.0),vec3(1.0)));
}

vec2 summit(vec2 pixel) {
    float lens = 1.0;
    if (moved) { lens = lensRatio; }
    return view(pixel)*lens/(0.85+0.34*approach)+vec2(0.279*(travel-0.5),0.091*(altitude-0.5)+0.076);
}
float blast(float t) {
    return 0.31+0.39*eruption+0.45*sq(sq(0.5+0.5*cos(3.0*t-0.24)));
}


vec3 emberField(vec3 base,vec2 p,float t) {
    vec3 c = base;
    for (int j = 0; j<8; j++) {
        float k = float(j);
        float s = 3.1+1.87*k;
        vec2 q = spin(p,-0.45+wind)*s+vec2(0.34*k*travel,-fract(time)*(3.0+floor(k/4.0)*3.0))+0.43*unit(t*2.0+k);
        vec2 id = floor(q);
        float r = hashCell(ivec2(vec2(id.x+31.0*k,3.0*fract(id.y/3.0)+0.15)));
        vec2 d = fract(q)-vec2(0.5+0.21*sin(83.0*r),0.43+0.24*cos(55.0*r));
        float a = 0.003+0.016*sq(1.0-k/8.0);
        float wobble = 0.033*sin(t*(3.0+k)+r*64.0);
        d.x += wobble;
        float spinRate = 4.0+floor(r*8.0);
        vec2 fleck = spin(d,t*spinRate+71.0*r);
        float core = length(fleck*vec2(1.49,0.69));
        float bright = (0.72*glow(core,a*0.7)+0.39*glow(length(d),1.77*a))*ink(length(d)-0.17,0.051);
        if (k<2.0) {
            float chip = ink(core-a*(0.51+0.14*sin(8.0*t+r)),0.64*a);
            c *= 1.0-chip*(0.35+0.48*r);
            bright += 0.48*glow(core-a,0.29*a);
        }
        c += vec3(1.27,0.149,0.008)*embers*sq(sq(r))*bright*(0.51+0.48*sin(4.0*t+51.0*r));
    }
    return c;
}
vec4 draw(vec2 pixel) {
    moved = rigChanged();
    lensRatio = rigFov();
    rimOrigin = rimEye();
    sweep = openArc();
    observer = station();
    vec2 p = summit(pixel);
    float t = 6.2831853*fract(time);
    vec4 scene = texelFetch(sceneTex,ivec2(pixel),0);
    if (scene.a<0.0) { return vec4(0.002,0.001,0.004,1.0); }
    vec3 c = scene.rgb;

    float turn = sweep;
    if (turn==0.0) { c = emberField(c,p,t); }
    else {
        vec3 ray = ventRay(p);
        vec3 eye = observer;
        vec3 axis = abs(ray);
        vec3 weights = max(vec3(0.0),axis/max(max(axis.x,axis.y),axis.z)-vec3(0.88));
        weights /= weights.x+weights.y+weights.z;
        vec3 sparks = vec3(0.0);
        if (weights.z>0.0001) {
            vec2 q = ray.xy/max(0.0001,abs(ray.z));
            sparks += weights.z*emberField(c,eye.xy+(1.0-rimOrigin.z)*q,t);
        }
        if (weights.x>0.0001) {
            vec2 q = ray.zy/max(0.0001,abs(ray.x));
            sparks += weights.x*emberField(c,eye.zy+q,t);
        }
        if (weights.y>0.0001) {
            vec2 q = ray.xz/max(0.0001,abs(ray.y));
            sparks += weights.y*emberField(c,eye.xz+q,t);
        }
        if (turn<1.0) { sparks = mix(emberField(c,p,t),sparks,turn); }
        c = sparks;
    }
    return vec4(film(c*1.21),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(gl_FragCoord.xy)); }
