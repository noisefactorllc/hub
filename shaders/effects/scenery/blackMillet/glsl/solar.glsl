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
uniform float wind;
uniform float ember;
uniform highp sampler2D scatterTex;
in vec2 v_texCoord;
out vec4 fragColor;

float hashCell(ivec2 p, int layer) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u) ^ (uint(layer)*2654435761u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p, int layer) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i),layer),hashCell(ivec2(i+vec2(1.0,0.0)),layer),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0)),layer),hashCell(ivec2(i+vec2(1.0)),layer),f.x),f.y);
}

// Extend the authored noise plane into the sky sphere. Its zero layer
// keeps the original cell hashes. Neighbouring layers resolve rays whose
// horizontal or vertical variation falls along the depth axis.
float fbm(vec2 q, float depth) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    float z = depth;
    for (int i = 0; i < 6; i++) {
        int layer = int(floor(z));
        float n = noise2(p,layer);
        if (depth>0.0) {
            n = mix(n,noise2(p,layer+1),smoothstep(0.0,1.0,fract(z)));
        }
        v += a*n;
        z *= 2.054;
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
    if (!rigChanged()) { return 1.0; }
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

vec3 authoredEye() {
    float phase = 6.28318530718*fract(time);
    return vec3(0.823*(travel-0.5)+0.127*sin(phase),0.933+0.274*altitude+0.21*sq(approach),1.071*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.5);
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    // Keep the film coordinates unchanged at the edges of the fine bristles.
    float focal = 0.946;
    if (rigChanged()) { focal /= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.029*wind*sin(2.0*phase+0.64));
    vec2 yz = turn(vec2(film.y,focal),0.046+0.061*approach);
    vec2 xz = turn(vec2(film.x,yz.y),0.087*sin(phase+0.48));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float bell(float x) { return exp(-x*x); }
float tau() { return 6.28318530718*fract(time); }

vec3 sundir() { return normalize(vec3(-0.078,0.324,1.0)); }


vec4 smokeSlice(vec2 q, int j) {
    vec2 index = q*128.0-vec2(0.5);
    ivec2 i = ivec2(j%8,j/8)*128+ivec2(index);
    vec2 f = fract(index);
    vec4 lo = mix(texelFetch(scatterTex,i,0),texelFetch(scatterTex,i+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(scatterTex,i+ivec2(0,1),0),texelFetch(scatterTex,i+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

// Clip oblique, interior and reverse views in the sheared atlas frame.
// Integrate in order from the eye, interpolating between depth slices.
vec4 crossSmoke(vec3 eye, vec3 ray) {
    vec3 origin = vec3(eye.x-0.094-0.54*(eye.y-0.068),eye.y-0.068,eye.z-0.616);
    vec3 dir = vec3(ray.x-0.54*ray.y,ray.y,ray.z);
    vec3 inv = mix(vec3(-1.0),vec3(1.0),step(vec3(0.0),dir))/max(abs(dir),vec3(0.000001));
    vec3 a = (vec3(-0.425,0.0,0.0)-origin)*inv;
    vec3 b = (vec3(0.425,0.75,0.768)-origin)*inv;
    vec3 lo = min(a,b);
    vec3 hi = max(a,b);
    float nearT = max(0.0,max(lo.x,max(lo.y,lo.z)));
    float farT = min(hi.x,min(hi.y,hi.z));
    vec3 smoke = vec3(0.0);
    float through = 1.0;
    if (farT>nearT) {
        float spacing = 0.012/max(0.5,abs(ray.z));
        for (int j = 0; j<80; j++) {
            float startT = nearT+float(j)*spacing;
            if (startT>=farT) { break; }
            float width = min(spacing,farT-startT);
            vec3 p = origin+dir*(startT+0.5*width);
            vec2 q = vec2(p.x/0.85+0.5,p.y/0.75);
            if (q.x<=0.004 || q.y<=0.004 || q.x>=0.996 || q.y>=0.996) { continue; }
            float z = clamp(p.z/0.012-0.5,0.0,63.0);
            int k = int(z);
            vec4 cloud = mix(smokeSlice(q,k),smokeSlice(q,min(k+1,63)),fract(z));
            float weight = through*(width/spacing);
            smoke += weight*cloud.rgb;
            through -= weight*cloud.a;
            if (through<0.006) { break; }
        }
    }
    return vec4(smoke,through);
}

vec2 cloudField(vec3 ray, float t, float depth) {
    float wisp = fbm(ray.xy*5.17+vec2(cos(t)*0.126,sin(t)*0.219),5.17*depth);
    float haze = fbm(ray.xy*14.1+vec2(wisp)+vec2(cos(t),sin(t))*0.443,14.1*depth);
    return vec2(wisp,haze);
}

// Sample both fields in fixed world directions. Blend their values near
// the authored shot so turning or opening the lens never drags the noise.
vec2 skyClouds(vec3 ray, float t) {
    if (!rigChanged() || ray.z>=0.78) { return cloudField(ray,t,0.0); }
    float turnDistance = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float amount = smoothstep(0.0,0.32,max(turnDistance,rigFov()-1.0));
    if (amount<=0.0) { return cloudField(ray,t,0.0); }
    // Sample depth at the same scale as the other axes of the dome.
    float depth = 0.78-ray.z;
    vec2 dome = cloudField(ray,t,depth);
    if (amount>=1.0) { return dome; }
    return mix(cloudField(ray,t,0.0),dome,amount);
}

// Composite the illuminated slices front to back. The integration step
// follows the wind shear, keeping the column continuous under the dolly.
vec4 draw(vec2 uv) {
    vec3 ray = viewRay(uv);
    vec3 eye = camera()/49.0;
    vec3 sun = sundir();
    float t = tau();
    float disk = length(ray-sun);
    float through = 1.0;
    vec3 smoke = vec3(0.0);
    if (!rigChanged() || (ray.z>=0.5 && eye.z<=0.616)) {
        vec3 slope = ray/max(ray.z,0.001);
        float dy = eye.y-slope.y*eye.z-0.068;
        float dx = eye.x-0.094-slope.x*eye.z-0.54*dy;
        float stepX = slope.x-0.54*slope.y;
        float left = dx+0.622*stepX;
        float right = dx+1.378*stepX;
        if (ray.z>0.0 && dy+max(0.622*slope.y,1.378*slope.y)>0.0 && min(left,right)<0.425 && max(left,right)>-0.425) {
            for (int j = 0; j<64; j++) {
                float z = 0.616+(float(j)+0.5)*0.012;
                vec3 p = eye+slope*(z-eye.z);
                float height = p.y-0.068;
                vec2 q = vec2((p.x-0.094-0.54*height)/0.85+0.5,height/0.75);
                if (q.x<=0.004 || q.y<=0.004 || q.x>=0.996 || q.y>=0.996) { continue; }
                vec4 cloud = smokeSlice(q,j);
                smoke += through*cloud.rgb;
                through *= 1.0-cloud.a;
                if (through<0.006) { break; }
            }
        }
    } else {
        vec4 column = crossSmoke(eye,ray);
        smoke = column.rgb;
        through = column.a;
    }
    vec2 clouds = skyClouds(ray,t);
    float wisp = clouds.x;
    float haze = clouds.y;
    float storm = smoothstep(0.23,0.94,0.749*wisp+0.46*haze);
    vec3 sky = mix(vec3(0.148,0.154,0.169),vec3(0.413,0.415,0.424),storm);
    // Keep the angular solar disk tied to the field light. Widen only
    // the filter at its edge when a pixel covers more of the sky.
    float edge = 0.0;
    if (rigChanged()) {
        edge = min(0.026,0.65*max(rigFov()-1.0,0.0)/min(resolution.y,resolution.x*1.24));
    }
    sky += vec3(1.0,0.876,0.749)*(0.197*exp(-5.91*disk)+0.211*exp(-24.0*disk)+4.64*(1.0-smoothstep(0.026-edge,0.030+edge,disk)));
    sky *= 0.736+0.513*haze;
    return vec4(smoke+sky*through,through);
}

void main() { fragColor = draw(v_texCoord); }
