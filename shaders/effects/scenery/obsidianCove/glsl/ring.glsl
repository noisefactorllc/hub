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
uniform float surf;
uniform float foam;
uniform float basalt;
uniform float horizonGlow;
uniform float mist;
uniform float exposure;
uniform sampler2D fieldTex;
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

// Continue the inland columns past the edge of the authored plateau.
float fieldColumn(float x) {
    if (x<0.0 && rigChanged()) {
        float m = -x-1.0;
        m -= 16.0*floor(m/16.0);
        return min(m,15.0-m);
    }
    return clamp(x,0.0,47.0);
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

float sq(float a) { return a*a; }

float wrapMod(float x, float m) { return x-m*floor(x/m); }

float course() {
    return 48.0*fract(travel)-3.2*sin(6.28318530718*fract(travel));
}
float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

// Sweeping black-sand beach centerline curving gently along the sea-cave arcade
float coveCenterX(float pzLin) {
    float a = pzLin * (6.28318530718 / 24.0);
    return 0.72 * sin(a) - 0.24 * cos(2.0 * a + 0.4);
}

vec3 positionAt(float scroll, float t) {
    float dx = coveCenterX(scroll)+1.37*(drift-0.5)-0.33;
    return vec3(dx,1.29+0.044*cos(2.0*t),0.0);
}
// Project the sheared lattice into annular sectors around the eye.
// A sector fits in a disc of radius sqrt(.5^2 + (r*pi/256)^2).
// Include the columns' circumradius and maximum oblique cap rise.
vec4 draw(vec2 pixel) {
    float scroll = course();
    vec3 eye = positionAt(scroll,6.28318530718*fract(time));
    if (rigChanged()) {
        float turnA = 6.28318530718*fract(travel);
        float yaw = 0.307-0.061*cos(turnA)+0.241*sin(turnA);
        vec3 right = normalize(vec3(1.0,0.0,-yaw));
        vec3 up = vec3(0.0,1.0,0.0);
        eye = rigOrigin(eye,right,up,cross(right,up),1.2);
    }
    vec2 e = eye.xz+vec2(0.0,scroll)+vec2(0.091,-0.057)*eye.y;
    float theta = (pixel.x/256.0-0.5)*6.28318530718;
    vec2 mid = e+pixel.y*vec2(sin(theta),cos(theta));
    float reach = 0.339+sqrt(0.251+sq(0.01228*(pixel.y+0.5)));
    float floorH = -100.0;
    float under = 100.0;
    float over = -100.0;
    for (int j = -2; j<=2; j++) {
        float row = floor(2.0*mid.y+0.5)+float(j);
        float phase = fract(0.5*row);
        for (int i = -2; i<=2; i++) {
            float col = floor(mid.x*1.732050808-phase+0.5)+float(i);
            vec2 offset = vec2((col+phase)*0.577350269,row*0.5)-mid;
            if (dot(offset,offset)>sq(reach)) { continue; }
            ivec2 id = ivec2(int(fieldColumn(col+24.0)),int(wrapMod(row,96.0)));
            vec4 k = texelFetch(fieldTex,id,0);
            if (k.y<=-1.0 && k.z<=-0.67) { continue; }
            if (k.z> -0.67) { floorH = max(floorH,k.z); }
            if (k.y> -1.0) {
                if (k.x<=-0.7) { floorH = max(floorH,k.y); }
                else { under = min(under,k.x); over = max(over,k.y); }
            }
        }
    }
    return vec4(floorH+0.224-eye.y,under-0.224-eye.y,over+0.224-eye.y,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
