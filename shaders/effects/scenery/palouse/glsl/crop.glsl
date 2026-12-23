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
uniform sampler2D hillsTex;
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
vec3 camera() {
    float t = 6.28318531*fract(time);
    return vec3(0.41*(travel-0.5)+0.073*sin(2.0*t),1.61+0.4*(altitude-0.5)+0.04*sin(3.0*t),0.86*(approach-0.5));
}
vec3 station() {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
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

// Reflect the tile grid, including its shared vertices. The cell walk and
// the pressure of the wheel tracks use the same coordinates as the normals.
vec2 mirrorCell(vec2 grid) {
    vec2 lo = vec2(48.0,8.0);
    vec2 span = vec2(416.0,272.0);
    vec2 u = grid-lo;
    u -= floor(u/(2.0*span))*(2.0*span);
    return lo+span-abs(u-span);
}
vec2 survey(vec2 p) {
    vec2 cell = p/vec2(0.25,0.19)+vec2(255.5,10.5);
    if (cell.x>=48.0 && cell.y>=8.0 && cell.x<464.0 && cell.y<280.0) { return p; }
    return (mirrorCell(cell)-vec2(255.5,10.5))*vec2(0.25,0.19);
}
vec3 fieldData(vec2 p) {
    vec2 coord = p/vec2(0.25,0.19)+vec2(255.5,10.5);
    vec2 slopeSign = vec2(1.0);
    if (viewShift>0.0 && (coord.x<48.0 || coord.y<8.0 || coord.x>=464.0 || coord.y>=280.0)) {
        vec2 period = floor((coord-vec2(48.0,8.0))/vec2(416.0,272.0));
        slopeSign -= 4.0*fract(period*0.5);
        coord = mirrorCell(coord);
    }
    ivec2 k = clamp(ivec2(floor(coord)),ivec2(0),ivec2(510,382));
    vec2 w = fract(coord);
    vec3 a = texelFetch(hillsTex,k,0).xyz;
    vec3 b = texelFetch(hillsTex,k+ivec2(1,0),0).xyz;
    vec3 c = texelFetch(hillsTex,k+ivec2(0,1),0).xyz;
    vec3 d = texelFetch(hillsTex,k+ivec2(1),0).xyz;
    return mix(mix(a,b,w.x),mix(c,d,w.x),w.y)*vec3(1.0,slopeSign);
}

// The wheel pair, crop buffers and the eroded clay all follow this meander.
float lane(vec2 point) {
    vec2 p = point;
    if (viewShift>0.0) { p = survey(point); }
    float z = p.y;
    return p.x+0.397*z+0.011+0.187*z*smoothstep(3.91,9.37,z)-0.21*z*smoothstep(9.1,14.57,z)+0.057*sin(z*1.357);
}
float rut(vec2 p) {
    return abs(abs(lane(p))-0.441);
}

float keyLight(vec2 p, float t) {
    float ray = 0.33*p.x-0.78*p.y+0.88*sin(0.531*p.y+0.227*p.x)+0.51*sin(t*2.0);
    float v = 0.39+0.29*sin(ray+t)+0.41*noise2(p*0.33+vec2(sin(t),cos(t)));
    float level = smoothstep(0.49,0.87,v);
    float ridge = exp(-sq(0.091*(p.x-13.1))-sq(0.37*(p.y-19.2)));
    return (0.331+0.731*max(level,ridge))*(0.273+0.974*sunbreak);
}
float depthRow(float row) {
    return 1.06+row*0.144+0.083*hashCell(ivec2(vec2(row,19.0)))+0.00083*row*row;
}
float originX(vec2 id) {
    return (id.x-63.5+0.79*(hashCell(ivec2(id))-0.5))*0.3125;
}
// Invert the quadratic row pitch to locate a small patch of standing wheat.
// Tuft IDs stay in the field as the texture window follows the camera.
float rowOf(float z) {
    float strip = floor((z-1.06)/11.88);
    float dz = max(0.0,z-1.06-strip*11.88);
    return strip*61.0+2.0*dz/(0.144+sqrt(0.020736+0.00332*dz));
}
float rowZ(float row) {
    float strip = floor(row/61.0);
    return strip*11.88+depthRow(row-strip*61.0);
}

// Pin each tuft to the relief once. The wind front reaches its ears later than its roots.
vec4 draw(vec2 pixel) {
    moved = rigChanged();
    viewShift = openArc();
    vec2 id = floor(pixel);
    float z = 0.0;
    if (viewShift>0.0) {
        vec3 eye = station();
        id += vec2(floor(eye.x*3.2),floor(rowOf(eye.z))-96.0);
        z = rowZ(id.y);
    } else {
        if (id.y>=61.0) { return vec4(0.0); }
        z = depthRow(id.y);
    }
    float x = originX(id);
    vec2 p = vec2(x,z);
    float d = rut(p);
    float rank = smoothstep(0.182,0.422,d+0.031*hashCell(ivec2(id+vec2(0.0,173.0))));
    float t = fract(time)*6.28318531;
    float sun = keyLight(p,t);
    float wave = 0.531*sin(2.0*t-2.37*z+0.81*x)+0.319*sin(3.0*t+2.13*x-1.81*z);
    float seed = hashCell(ivec2(id+vec2(7.0,0.0)));
    float bend = (0.209+wind*(0.59+0.56*wave)+0.361*(seed-0.5))*(0.52+0.48*smoothstep(0.23,0.761,d));
    float height = (0.409+0.316*seed)*(0.79+0.21*rank-0.086*wave)*rank;
    float shoulder = smoothstep(0.61,1.73,abs(lane(p)));
    height *= 1.0-0.621*smoothstep(2.0,7.3,z)*(1.0-shoulder);
    float distant = smoothstep(4.7,12.0,z);
    if (viewShift>0.0) { distant *= 1.0-smoothstep(12.0,18.0,z); }
    height *= 1.0-0.646*distant;
    return vec4(fieldData(p).x-0.035,height,bend,sun);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
