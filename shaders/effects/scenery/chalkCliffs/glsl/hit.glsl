#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float surf;
uniform float sunlight;
uniform float chalk;
uniform float turf;
uniform float warmth;
uniform sampler2D wallTex;
uniform sampler2D archTex;
uniform sampler2D shingleTex;
uniform sampler2D waveTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 48.0;
float wrapMod(float x, float m) { return x-m*floor(x/m); }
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

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hash21(ivec2(i)),hash21(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hash21(ivec2(i+vec2(0.0,1.0))),hash21(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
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

float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }

float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(ivec2(vec2(i.x,y0))),hash21(ivec2(vec2(i.x+1.0,y0))),u.x),
               mix(hash21(ivec2(vec2(i.x,y1))),hash21(ivec2(vec2(i.x+1.0,y1))),u.x),u.y);
}


float alongNoise(vec2 p, float cycles) {
    return mappedNoise(p*(cycles/PERIOD_Z),cycles);
}
float cove(float z) { return wrapMod(z+9.0,PERIOD_Z)-24.0; }
float strata(vec3 p) {
    float z = TAU*(p.z/PERIOD_Z);
    return p.y+0.187*sin(z*2.0+0.241*p.x)+0.016*p.x+0.056*sin(0.91*p.x+3.0*z);
}
float inshore(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 0.17+0.89*sin(3.0*a-1.1)+1.11*sin(2.0*a+0.13)-1.171*bell(0.61*(cove(z)-13.0))-3.971*bell(0.41*(cove(z)+10.5));
}
vec4 wallAt(vec2 uv) {
    vec2 size = vec2(textureSize(wallTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(wallTex,i,0),texelFetch(wallTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(wallTex,i+ivec2(0,1),0),texelFetch(wallTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 archAt(vec2 uv) {
    vec2 size = vec2(textureSize(archTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(archTex,i,0),texelFetch(archTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(archTex,i+ivec2(0,1),0),texelFetch(archTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 shingleAt(vec2 uv) {
    vec2 size = vec2(textureSize(shingleTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(shingleTex,i,0),texelFetch(shingleTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(shingleTex,i+ivec2(0,1),0),texelFetch(shingleTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 waveAt(vec2 uv) {
    vec2 size = vec2(textureSize(waveTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(waveTex,i,0),texelFetch(waveTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(waveTex,i+ivec2(0,1),0),texelFetch(waveTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec3 skyKey() { return normalize(vec3(-0.831,0.401,-0.37)); }
vec3 camera() {
    float a = tau();
    return vec3(-12.51-0.91*sin(a-0.591)+1.641*(drift-0.5),4.23+0.293*sin(2.0*a)+2.13*(altitude-0.5),PERIOD_Z*fract(travel));
}
vec3 sight(vec2 uv) {
    vec3 eye = camera();
    float t = tau();
    vec3 axis = normalize(vec3(0.419+0.083*sin(t-0.641)-0.099*(drift-0.5),-0.044-0.029*sin(t)-0.121*(altitude-0.5),1.0));
    vec3 right = normalize(vec3(axis.z,0.0,-axis.x));
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.x*1.24,resolution.y);
    return normalize(axis*0.973+p.x*right+p.y*cross(axis,right));
}
// The axes of the original shot, and the program view set upon them.
mat3 shot() {
    float t = tau();
    vec3 axis = normalize(vec3(0.419+0.083*sin(t-0.641)-0.099*(drift-0.5),-0.044-0.029*sin(t)-0.121*(altitude-0.5),1.0));
    vec3 right = normalize(vec3(axis.z,0.0,-axis.x));
    return mat3(right,cross(axis,right),axis);
}
vec3 station() {
    vec3 eye = camera();
    if (rigChanged()) {
        mat3 axes = shot();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.0);
        eye.z = wrapMod(eye.z,PERIOD_Z);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!rigChanged()) { return sight(uv); }
    mat3 axes = shot();
    vec2 p = rigFov()*(uv-vec2(0.5))*resolution/min(resolution.x*1.24,resolution.y);
    return rigDirection(normalize(axes[2]*0.973+p.x*axes[0]+p.y*axes[1]),axes[0],axes[1],axes[2]);
}
// The haze counts distance at the height of the original shot. The air
// thins out from there up to a higher eye.
float reachOf(vec3 eye, vec3 ray, float d) {
    if (!rigChanged()) { return d; }
    float lift = max(0.0,eye.y-camera().y);
    float thin = exp(-lift/6.0);
    if (-ray.y*d<0.001) { return d*thin; }
    return 6.0*(exp(-max(0.0,lift+ray.y*d)/6.0)-thin)/(-ray.y)+max(0.0,d+lift/ray.y);
}
// Elevation and plan are sampled independently, so the front can
// project beyond a hollow foot. Half a turn puts the seam offshore.
vec4 fault(vec3 p) {
    return wallAt(vec2((p.y+1.0)/10.0,(fract(p.z/PERIOD_Z)*1536.0+1.0)/1538.0));
}
vec4 portal(vec3 p) {
    return archAt((p.xy+vec2(13.5,1.0))/vec2(18.0,10.0));
}
vec4 coveFloor(vec2 p) {
    return shingleAt(vec2((p.x*24.0+272.0)/384.0,(fract(p.y/PERIOD_Z)*1152.0+1.0)/1154.0));
}
// A detached blade of chalk, battered flat on its exposed flank.
float stack(vec3 p) {
    float y = clamp(p.y,0.0,5.871);
    vec2 q = vec2(p.x+3.211-0.033*y,cove(p.z-7.811)+0.19*y);
    float d = length(q);
    if (d>2.71) { return d-2.17; }
    vec2 v = turn(q,0.691);
    float rib = max(abs(v.x+0.053*sin(3.11*y)),max(0.83*abs(v.y),dot(abs(v),vec2(0.57,0.731))));
    float width = 0.717-0.091*y+0.113*sin(1.41*y)+0.119*noise2(2.71*p.xy);
    return max(rib-width,p.y-5.211-0.271*v.y+0.083*v.x);
}
float roundMax(float a, float b, float radius) {
    float u = max(radius-abs(a-b),0.0);
    return max(a,b)+u*u*(0.25/radius);
}
// Far behind the edge, where the original shot never looks, the dry
// valleys run out into rolling downs.
float downs(vec3 p) {
    float a = p.z*(TAU/PERIOD_Z);
    return 8.87+0.79*sin(a+0.117*p.x)+0.61*sin(2.0*a-0.171*p.x+1.31)+0.33*sin(0.31*p.x-a);
}
vec3 land(vec3 p) {
    vec4 tile = fault(p);
    float foot = p.x-tile.x;
    float scalp = tile.y+1.571*(1.0-exp(-0.481*max(0.0,foot)));
    if (foot>24.0 && rigChanged()) { scalp = mix(scalp,downs(p),smoothstep(24.0,43.0,foot)); }
    float face = roundMax(-foot,p.y-scalp,0.571);
    float tunnel = cove(p.z);
    float arch = abs(tunnel)-5.39;
    if (arch<1.0) {
        vec4 f = portal(p);
        float edge = f.x+0.073*sin(tunnel*2.11+1.17*p.y)+0.052*sin(tunnel*5.17+p.x);
        float cut = max(f.y-tunnel,tunnel-f.z);
        arch = roundMax(edge,cut,0.471);
    }
    if (foot>24.0 && rigChanged()) { arch += 0.4*(foot-24.0); }
    float rock = min(min(face,arch),stack(p));
    float apron = max(p.y-2.171,-p.x-7.97);
    if (apron<0.571) { apron = max(p.y-coveFloor(p.xz).x,-p.x-7.971); }
    return vec3(rock,apron,arch);
}
float depthAt(vec3 p) {
    vec3 v = land(p);
    return min(v.x,v.y);
}
vec4 wave(vec2 v) {
    vec2 uv = (fract(v/vec2(12.0,48.0))*vec2(384.0,1536.0)+vec2(1.0))/vec2(386.0,1538.0);
    return waveAt(uv);
}
float shoreRay(vec3 eye, vec3 ray, float limit) {
    if (eye.x< -11.11 && ray.x<=0.0) { return limit; }
    float start = 0.011;
    if (eye.x< -11.11) { start = max(start,(-11.11-eye.x)/ray.x); }
    if (eye.y>11.13 && ray.y<0.0) { start = max(start,(11.12-eye.y)/ray.y); }
    float d = start;
    float last = d;
    float over = 9.0;
    int rounds = 142;
    if (rigChanged()) { rounds = 270; }
    for (int j = 0; j<270; j++) {
        if (j>=rounds) { break; }
        vec3 p = eye+d*ray;
        if (d>=limit || p.y>11.13 || p.y< -0.311) { return limit; }
        float gap = depthAt(p);
        over = gap;
        if (gap<0.0037+d*0.00021) {
            for (int i = 0; i<5; i++) {
                float middle = 0.5*(last+d);
                if (depthAt(eye+ray*middle)<0.0) { d = middle; } else { last = middle; }
            }
            return d;
        }
        last = d;
        d += max(0.029+0.0021*d,max(0.341*gap,-11.11-p.x));
    }
    // A long ray that still skims the downs has reached them.
    if (rigChanged() && over<0.31) { return d; }
    return limit;
}
float shadeRay(vec3 p, vec3 sun) {
    if (p.x< -10.93) { return 1.0; }
    float d = 0.091;
    float shade = 1.0;
    for (int j = 0; j<28; j++) {
        vec3 q = p+d*sun;
        if (q.x< -10.93 || q.y>11.13) { break; }
        float gap = depthAt(q);
        shade = min(shade,(gap+0.011)*14.1/d);
        if (shade<=0.001) { break; }
        d += max(0.081+0.071*d,0.57*gap);
    }
    return sat(shade);
}
vec3 rockNormal(vec3 p, float e) {
    vec3 dx = vec3(e,-e,-e);
    vec3 dy = dx.yxy;
    vec3 dz = dx.yyx;
    vec3 dw = dx.xxx;
    return normalize(dx*depthAt(p+dx)+dy*depthAt(p+dy)+dz*depthAt(p+dz)+dw*depthAt(p+dw)+vec3(0.000001));
}
float crossing(vec3 eye, vec3 ray) {
    if (ray.y>=-0.003) { return 650.0; }
    float plane = eye.y/(-ray.y);
    if (plane>68.0) { return min(plane,650.0); }
    float halfSpan = 0.264/(-ray.y);
    float d = plane-halfSpan;
    float b = d;
    float stride = halfSpan/11.0;
    for (int i = 0; i<22; i++) {
        b += stride;
        vec3 q = eye+ray*b;
        if (wave(q.xz).x>q.y) { break; }
        d = b;
    }
    for (int k = 0; k<5; k++) {
        float a = 0.5*(b+d);
        vec3 q = eye+ray*a;
        if (wave(q.xz).x>q.y) { b = a; } else { d = a; }
    }
    return mix(0.5*(b+d),plane,smoothstep(36.0,68.0,plane));
}
vec4 draw(vec2 uv) {
    vec3 eye = station();
    vec3 ray = gaze(uv);
    float span = 53.131;
    if (rigChanged()) {
        // An eye in the rock or under the sea sees one dark tone.
        if (eye.y<0.03 || depthAt(eye)<0.0) { return vec4(0.0,0.0,0.0,-1.0); }
        float lift = max(0.0,eye.y-camera().y);
        span *= exp(min(lift,7.0)/6.0);
        if (ray.y<0.0) { span = min(span,53.131+lift/(-ray.y)); }
    }
    float ocean = crossing(eye,ray);
    float limit = min(span,ocean);
    float d = shoreRay(eye,ray,limit);
    vec3 p = eye+d*ray;
    vec3 sun = skyKey();
    if (d<limit) {
        vec3 n = rockNormal(p,0.019+0.0017*d);
        vec3 f = land(p);
        float occlusion = 0.0;
        for (int k = 0; k<3; k++) {
            float h = 0.081+0.147*float(k*k);
            occlusion += sat(depthAt(p+h*n)/h);
        }
        float ao = 0.17+0.83*sat(0.363*occlusion);
        float direct = shadeRay(p+0.033*n,sun)*sat(dot(n,sun));
        float tag = 1.0;
        if (f.y<f.x) { tag = 2.0; }
        if (tag<1.5 && abs(f.z-f.x)<0.0003) { tag = 3.0; }
        return vec4(d,ao,direct,tag);
    }
    if (ocean>=649.0) { return vec4(650.0,0.0,1.0,0.0); }
    p = eye+ocean*ray;
    if (reachOf(eye,ray,ocean)>54.0 || p.x< -14.371 || p.x>7.3) { return vec4(ocean,4.0,1.0,0.0); }
    float shadow = shadeRay(p,sun);
    float shore = depthAt(vec3(p.x,0.0,p.z));
    return vec4(ocean,clamp(shore,0.0,4.0),shadow,0.0);
}

void main() { fragColor = draw(v_texCoord); }
