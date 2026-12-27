#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float pulse;
uniform float tide;
uniform float radiance;
uniform float sunlight;
uniform float coral;
uniform float particles;
uniform float focus;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

vec2 spin(vec2 p, float a) {
    return vec2(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}


float square(float a) {
    return a*a;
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

vec3 rigEye() {
    return rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.8);
}

vec2 eyeShift() {
    return vec2(1.65*(travel-0.5),0.58*(altitude-0.5));
}

// Each colony grows by paired forks. Keep perspective depth and radius
// with each projected endpoint for tapered intersections and occlusion.
vec4 draw(vec2 pixel) {
    int node = int(pixel.x);
    int row = int(pixel.y);
    float id = float(row);
    float plane = float(row/20);
    float cell = float(row%20)-9.5;
    float seed = hashCell(ivec2(vec2(id,29.0)));
    float z = 3.417-1.211*plane;
    float x = cell*0.231+0.069*(seed-0.5);
    float skirt = smoothstep(0.197,0.937,abs(x));
    float y = -0.557+0.091*skirt-0.071*plane+0.07*noise2(vec2(x*4.11,11.71*plane));
    float t = 6.28318530718*fract(time);
    vec3 p = vec3(x*z,y*z,z);
    float r = 0.0171+0.019*seed;
    if (node>0) {
        float twist = 0.213*(seed-0.5)+0.213*sin(2.0*t+1.791*id)+0.417*(tide-0.5);
        float taper = 0.513+0.377*hashCell(ivec2(vec2(id,17.1)))+0.417*skirt;
        float span = 0.0647*z*taper;
        float angle = 6.28318531*hashCell(ivec2(vec2(id,1.791)));
        int level = int(floatBitsToUint(float(node))>>23u)-127;
        for (int j = 0; j<6; j++) {
            if (j>level) { break; }
            int branch = node>>uint(level-j);
            float side = 2.0*float(branch%2)-1.0;
            float seedB = hashCell(ivec2(vec2(id,float(branch))));
            if (j>0) {
                twist = 0.731*twist+side*(0.191+0.741*seedB);
                angle += 0.311*side+0.613*(seedB-0.5);
                r *= 0.747;
            }
            float flow = twist+0.14*sin(t*3.0+float(j)*0.49+id);
            vec3 axis = vec3(sin(flow),cos(flow),0.59*sin(angle)*sin(flow)+0.131*cos(angle));
            p += span*(0.711+0.531*seedB)*axis;
            span *= 0.873;
        }
    }
    vec2 view = (p.xy-eyeShift()*vec2(1.0,0.41))/p.z;
    if (rigChanged()) {
        vec3 rel = vec3((view+vec2(0.0,0.081))*p.z,p.z*0.519)-rigEye();
        vec3 localPoint = (viewMatrix[0].xyz*rel.x+viewMatrix[1].xyz*rel.y-viewMatrix[2].xyz*rel.z)*vec3(1.0,1.0,-1.0);
        // Keep both ends in homogeneous form, even if the fork crosses
        // the eye plane. A negative radius marks a live camera endpoint.
        float d = localPoint.z/0.519;
        vec2 clip = (localPoint.xy-vec2(0.0,0.081*d))/rigFov();
        return vec4(clip,d,-r/min(1.0,rigFov()));
    }
    return vec4(view,p.z,r/p.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
