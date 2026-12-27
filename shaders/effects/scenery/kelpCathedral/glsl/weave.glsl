#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float surge;
uniform float altitude;
uniform float sunrays;
uniform float kelpGlow;
uniform float clarity;
uniform float school;
uniform float plankton;
uniform sampler2D nodeTex;
uniform sampler2D maskTex;
uniform sampler2D selectTex;
uniform sampler2D waterTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float SURF_Y = 9.4;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(
        mix(hash21(ivec2(i)), hash21(ivec2(i + vec2(1.0, 0.0))), u.x),
        mix(hash21(ivec2(i + vec2(0.0, 1.0))), hash21(ivec2(i + vec2(1.0, 1.0))), u.x),
        u.y
    );
}

// Seamless integer-periodic Y noise
float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(ivec2(vec2(i.x, y0))), hash21(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hash21(ivec2(vec2(i.x, y1))), hash21(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float phase() { return TAU*fract(time); }
float shiftZ() { return PERIOD_Z*fract(travel); }
float reefCenterX(float z) {
    float a = z*0.2617993878;
    return 0.67*sin(a)-0.391*cos(2.0*a+0.5)+0.11*sin(3.0*a);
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

vec3 shotEye() {
    float t = phase();
    float yaw = (surge-0.5)*0.91+0.139*sin(t);
    float lift = 2.769+(altitude-0.5)*1.13+0.17*cos(t);
    return vec3(0.761*reefCenterX(shiftZ())+yaw,lift,0.0);
}
float diveZ(float z) {
    return z/sqrt(1.0+(z/24.0)*(z/24.0));
}

// Follow the winding channel. Keep unit travel near the authored camera
// and approach each bank, the rock floor and the surface continuously.
vec3 camera() {
    vec3 eye = shotEye();
    if (!rigChanged()) { return eye; }
    vec3 offset = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    eye.z = diveZ(offset.z);
    float bend = reefCenterX(shiftZ()+eye.z);
    eye.x += 0.761*(bend-reefCenterX(shiftZ()));
    float width = 1.62-sign(offset.x)*(eye.x-bend);
    float strafe = offset.x/width;
    eye.x += offset.x/sqrt(1.0+strafe*strafe);

    // The envelope bounds the bilinear reef in the channel, including
    // the near ray interval. Rise gently as the shingle banks steepen.
    float bank = abs(eye.x-bend);
    float low = 1.35+1.10*smoothstep(0.20,3.03,bank);
    eye.y += 1.03*smoothstep(0.90,3.13,bank);
    float room = eye.y-low;
    if (offset.y>0.0) { room = 7.67-eye.y; }
    float lift = offset.y/room;
    eye.y += offset.y/sqrt(1.0+lift*lift);
    return eye;
}
vec3 viewRay(vec2 uv) {
    vec3 eye = shotEye();
    float t = phase();
    vec2 q = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.21);
    if (rigChanged()) { q *= rigFov(); }
    float a = 0.041*cos(2.0*t+0.37);
    q = q*cos(a)+vec2(-q.y,q.x)*sin(a);
    vec3 aim = vec3(reefCenterX(shiftZ()+9.71),3.01+0.17*sin(t),11.71);
    vec3 dir = normalize(aim-eye);
    vec3 lateral = normalize(cross(vec3(0.0,1.0,0.0),dir));
    vec3 axis = normalize(dir*0.821+lateral*q.x+cross(dir,lateral)*q.y);
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
int firstBit(uint mask) {
    return int(floatBitsToUint(float(mask&(~mask+1u)))>>23u)-127;
}
ivec2 tileAt(vec3 ray) {
    if (rigChanged()) {
        vec2 slope = ray.xy/(abs(ray.xy)+vec2(max(0.0000001,abs(ray.z))));
        ivec2 tile = clamp(ivec2((slope+vec2(1.0))*vec2(24.0,36.0)),ivec2(0),ivec2(47,71));
        if (ray.z<0.0) { tile.x += 48; }
        return tile;
    }
    vec2 q = ray.xy/(abs(ray.xy)+vec2(max(0.0000001,ray.z)));
    return clamp(ivec2((q+vec2(1.0))*vec2(48.0,36.0)),ivec2(0),ivec2(95,71));
}
// Project along the rolled width axis to obtain a quadratic in ray
// depth. Test both crossings since the first may miss the frayed edge.
vec4 traceBlade(vec3 eye, vec3 ray, vec4 nearest, int id) {
    vec4 a = texelFetch(nodeTex,ivec2(id,0),0);
    vec4 b = texelFetch(nodeTex,ivec2(id,1),0);
    vec4 x = texelFetch(nodeTex,ivec2(id,2),0);
    vec4 y = texelFetch(nodeTex,ivec2(id,3),0);
    if (ray.z<0.0 && b.w-eye.z>3.3 && rigChanged()) {
        a.z -= PERIOD_Z;
        b.z -= PERIOD_Z;
    }
    vec3 p = eye-a.xyz;
    vec3 delta = b.xyz-a.xyz;
    vec3 axis = delta-ray*dot(delta,ray);
    float f = sat(dot(axis,p)/max(0.0000001,dot(axis,axis)));
    vec3 stem = p-f*delta;
    float along = -dot(stem,ray);
    float radius = 0.019*a.w;
    vec4 best = nearest;
    vec3 side = stem+along*ray;
    float offset = sq(radius)-dot(side,side);
    if (offset>0.0) {
        float d = along-sqrt(offset);
        if (d>0.09 && d<best.x) { best = vec4(d,f,2.0,float(id)); }
    }
    // A gas bladder flares from the base of every blade.
    vec3 fac = vec3(1.0,0.641,1.0);
    vec3 bead = (p-a.w*vec3(x.x*0.037,0.031,x.y*0.037))*fac;
    vec3 dir = ray*fac;
    float k = 1.0/dot(dir,dir);
    float dist = -dot(dir,bead)*k;
    vec3 r = bead+dist*dir;
    float discrim = sq(0.041*a.w)-dot(r,r);
    if (discrim>0.0) {
        float d = dist-sqrt(k*discrim);
        if (d>0.09 && d<best.x) { best = vec4(d,0.0,3.0,float(id)); }
    }
    vec2 lateral = vec2(-x.y,x.x);
    float ox = dot(p.xz,x.xy)/x.z;
    float vx = dot(ray.xz,x.xy)/x.z;
    float ow = dot(p.xz,lateral);
    float vw = dot(ray.xz,lateral);
    float c = (p.y-x.w*ow)+(y.y*ox-y.x)*ox;
    float m = ray.y-x.w*vw+(2.0*y.y*ox-y.x)*vx;
    float h = y.y*vx*vx;
    float disc = m*m-4.0*h*c;
    if (disc<=0.0) { return best; }
    float q = -0.5*(m+(2.0*step(0.0,m)-1.0)*sqrt(disc));
    if (abs(q)<0.0000001) { return best; }
    for (int i = 0; i<2; i++) {
        float d = c/q;
        if (i==1) {
            if (h<0.0000000001) { break; }
            d = q/h;
        }
        if (d<0.09 || d>=best.x) { continue; }
        float u = ox+d*vx;
        if (u<0.0 || u>1.0) { continue; }
        float w = (ow+d*vw)*sqrt(1.0+x.w*x.w);
        if (abs(w)>y.z) { continue; }
        float edge = 0.79+0.131*sin(17.0*u+13.1*y.w)+0.079*sin(53.0*u+39.0*y.w);
        float width = y.z*edge*sqrt(max(0.0,4.0*u*(1.0-u)))*(1.0-0.29*u);
        if (abs(w)<width) { best = vec4(d,u,w/max(0.000001,width),float(id)); }
    }
    return best;
}
vec4 thicket(vec3 eye, vec3 ray, float stop) {
    ivec2 tile = tileAt(ray);
    vec4 groups = texelFetch(selectTex,tile,0);
    vec4 best = vec4(stop,0.0,0.0,-1.0);
    for (int k = 0; k<4; k++) {
        uint pages = uint(groups[k]);
        for (int i = 0; i<24; i++) {
            if (pages==0u) { break; }
            int page = firstBit(pages);
            pages = pages&(pages-1u);
            uint word = uint(texelFetch(maskTex,tile+ivec2(96*page,0),0)[k]);
            for (int j = 0; j<24; j++) {
                if (word==0u) { break; }
                int id = page*96+k*24+firstBit(word);
                word = word&(word-1u);
                best = traceBlade(eye,ray,best,id);
            }
        }
    }
    return best;
}
vec4 draw(vec2 uv) {
    ivec2 size = ivec2(textureSize(waterTex,0));
    vec2 r = texelFetch(waterTex,min(ivec2(uv*vec2(size)),size-ivec2(1)),0).xy;
    vec4 blade = thicket(camera(),viewRay(uv),min(17.73,min(r.x,r.y)));
    if (blade.w<0.0) { blade.x = min(r.x,r.y); }
    return blade;
}

void main() { fragColor = draw(v_texCoord); }
