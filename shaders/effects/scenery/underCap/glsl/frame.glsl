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
uniform float filaments;
uniform float fluting;
uniform float spread;
uniform float undulation;
uniform float transmission;
uniform float dew;
uniform float veil;
uniform float focus;
uniform float aperture;
uniform float drift;
uniform sampler2D barkTex;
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

vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float phase() { return 6.28318530718*fract(time); }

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

float sporeView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = phase();
    float z = (approach-0.5)*1.131;
    return vec3(-0.133+0.761*(travel-0.5)+0.117*sin(2.0*t),0.611+0.381*altitude-0.091*cos(t),z);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    eye = clamp(eye,vec3(-4.0,0.3,-9.0),vec3(4.0,9.0,9.0));
    // Follow the stream banks and the moss cushion around the main stalk.
    float z = eye.z;
    float channel = -0.67+0.331*sin(z*1.471-2.311)+0.159*cos(z*3.319+0.197)+0.151*sin(z*0.473);
    float bank = abs(eye.x-channel)-0.093-0.077*sin(3.137*z)-0.091*cos(1.731*z);
    vec2 mound = (eye.xz-vec2(1.61,4.43))*vec2(1.091,1.37);
    float floorY = 0.66+0.481*smoothstep(-0.26,1.211,bank)
        +0.147*sin(1.317*z)*smoothstep(-0.131,1.711,bank)
        +0.19*exp(-dot(mound,mound))
        -0.471*(1.0-smoothstep(0.93,2.47,z)-smoothstep(1.071,2.84,-z));
    eye.y = mix(eye.y,max(eye.y,floorY),sporeView());
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = phase();
    float tall = 1.0-smoothstep(0.67,1.439,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.271*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.033*sin(t+0.171)+0.013*cos(2.0*t));
    vec2 yz = turn(vec2(p.y,0.891-0.151*tall),-0.177+0.077*(altitude-0.5)-0.041*cos(t));
    vec2 xz = turn(vec2(p.x,yz.y),-0.043-0.171*tall-0.091*(0.5-travel));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 mainSun() { return normalize(vec3(-0.617,0.641,0.997)); }
vec4 stand(vec2 p) {
    vec2 q = clamp(p*24.0+vec2(479.5,210.5),vec2(0.0),vec2(958.999,638.999));
    vec2 f = fract(q);
    ivec2 i = ivec2(q);
    vec4 a = mix(texelFetch(barkTex,i,0),texelFetch(barkTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(barkTex,i+ivec2(0,1),0),texelFetch(barkTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 sporeFrameRest(vec3 eye, vec3 ray) {
    vec3 sun = mainSun();
    vec2 slope = sun.xy/sun.z;
    vec2 start = eye.xy+(17.91-eye.z)*slope;
    vec2 delta = ray.xy-ray.z*slope;
    float density = 0.0;
    vec4 weights = vec4(0.0);
    for (int j = 0; j<4; j++) {
        for (int i = 0; i<5; i++) {
            float d = (float(5*j+i)+0.5)*1.071;
            vec2 p = start+d*delta;
            vec4 branch = stand(p);
            float mist = noise2(0.517*p+vec2(0.271*sin(phase()),d*0.171));
            float openAir = 1.0-branch.w;
            density += openAir*(0.013+0.067*mist)*exp(-0.037*d);
        }
        weights[j] = density;
    }
    return weights;
}
vec4 sporeFrameWorld(vec3 eye, vec3 ray) {
    vec3 sun = mainSun();
    float t = phase();
    vec2 slope = sun.xy/sun.z;
    vec2 start = eye.xy+(17.91-eye.z)*slope;
    vec2 delta = ray.xy-ray.z*slope;
    vec3 sunRight = normalize(vec3(sun.z,0.0,-sun.x));
    vec3 sunUp = cross(sun,sunRight);
    float mu = dot(ray,sun);
    float dirLit = mix(0.24,1.0,smoothstep(-0.55,0.18,mu));
    float density = 0.0;
    vec4 weights = vec4(0.0);
    for (int j = 0; j<4; j++) {
        for (int i = 0; i<5; i++) {
            float d = (float(5*j+i)+0.5)*1.071;
            vec3 pos = eye+d*ray;
            float sPlane = (17.91-pos.z)/sun.z;
            vec2 p = start+d*delta;
            float win = smoothstep(0.0,2.6,sPlane)*(1.0-smoothstep(14.5,19.2,abs(p.x)))*smoothstep(-7.5,-4.5,p.y)*(1.0-smoothstep(13.0,17.2,p.y));
            float openPlane = 1.0;
            float mistPlane = 0.5;
            if (win > 0.001) {
                vec4 branch = stand(p);
                openPlane = 1.0-branch.w;
                mistPlane = noise2(0.517*p+vec2(0.271*sin(t),d*0.171));
            }
            float open3D = 1.0;
            float mist3D = 0.5;
            if (win < 0.999) {
                vec2 sp = vec2(dot(pos,sunRight),dot(pos,sunUp));
                float colSlot = sp.x*0.21+0.04*sp.y;
                float colCell = floor(colSlot);
                float colShift = hashCell(ivec2(vec2(colCell,19.0)));
                float colX = fract(colSlot)-(0.31+0.38*colShift);
                float trunkBlock = 1.0-smoothstep(0.08+0.07*colShift,0.16+0.09*colShift,abs(colX));
                float dapple = noise2(sp*0.37+vec2(0.11*sin(t),0.07*cos(t)));
                float leafBlock = smoothstep(0.46,0.78,dapple)*smoothstep(1.2,6.5,sp.y+4.0);
                open3D = (1.0-0.82*trunkBlock)*(1.0-0.62*leafBlock);
                mist3D = noise2(0.43*sp+vec2(0.271*sin(t),0.15*dot(pos,sun)));
            }
            float openAir = mix(open3D,openPlane,win);
            float mist = mix(mist3D,mistPlane,win);
            density += openAir*(0.013+0.067*mist)*exp(-0.037*d)*dirLit;
        }
        weights[j] = density;
    }
    return weights;
}
// Prefix integrals at increasing depths. For each sample project toward
// the sun through the same stand used by the camera.
vec4 draw(vec2 pixel) {
    vec3 eye = camera();
    vec3 ray = viewRay(pixel/vec2(448.0,288.0));
    float view = sporeView();
    if (view <= 0.0) { return sporeFrameRest(eye,ray); }
    if (view >= 1.0) { return sporeFrameWorld(eye,ray); }
    return mix(sporeFrameRest(eye,ray),sporeFrameWorld(eye,ray),view);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
