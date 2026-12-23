#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float swell;
uniform float squall;
uniform float horizonBreak;
uniform float spray;
uniform float basalt;
uniform float drift;
uniform float exposure;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 36.0;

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

float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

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

float fbm3Z(vec2 p, float repY) {
    float v = 0.0;
    float a = 0.52;
    vec2 q = p;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

float bell(float x) { return exp(-x*x); }
float centerX(float z) {
    float a = z*(TAU/36.0);
    return 0.57*sin(a)-0.23*cos(2.0*a+0.5);
}

// Top, spring of the opening, face scale and a stable fracture key.
vec4 draw(vec2 pixel) {
    vec2 cell = floor(pixel);
    float key = hash21(ivec2(cell));
    float x = (cell.x-36.0+fract(cell.y*0.5))*0.433012702;
    float z = cell.y*0.375;
    float dx = x-centerX(z);
    float side = 2.0*step(0.0,dx)-1.0;
    float u = abs(dx);
    float a = z*TAU/36.0;
    float slope = sin(a+side*1.27);
    float crushed = fbm3Z(vec2(x*0.591,z*(20.0/36.0)),20.0);
    float massif = 10.1+1.13*slope+4.31*bell((z-22.0)*0.213)+0.73*cos(a*2.0-0.71*side);
    float fjord = massif+3.537*(crushed-0.5);
    float rise = smoothstep(-0.83,0.71,u-fjord);
    float crown = 8.39+2.41*cos(2.0*a+side*1.47)+0.97*sin(a+0.81*x);
    float top = mix(-2.31,crown,rise);
    float terrace = (u-fjord+2.37)*0.56+1.91*(crushed-0.37);
    top = max(top,terrace);
    top = max(top,2.11-1.61*length(vec2(u-7.11,(z-6.91-side)*0.79)));
    float cutZ = 13.11+side*1.37;
    float offset = z-cutZ;
    float opening = 7.21+side*0.57;
    float joint = u-opening;
    float foot = opening-2.11;
    float arch = -3.0;
    if (abs(offset)<0.81+0.87*crushed && u>foot-0.71 && u<massif+1.73) {
        float toe = u-foot;
        float spine = 0.973*bell(1.731*toe)+0.91*bell(2.11*(toe-0.33));
        float height = 4.19+spine-0.731*abs(offset)-1.89*max(0.0,-toe)+0.37*side;
        height += 0.69*max(0.0,joint);
        float mouth = 1.0-sq((joint-0.563*offset)/1.33);
        if (mouth>0.0) { arch = 0.41+1.97*sqrt(mouth)+0.51*(key-0.53); }
        top = max(top,height);
    }
    float back = length(vec2(u-6.19-0.47*side,(z-19.11-2.19*side)*0.63));
    top = max(top,4.911+0.231*side-2.19*back);
    top += (0.59+1.11*basalt)*(1.87*(crushed-0.49)+0.79*(key-0.5))*smoothstep(-1.71,3.91,top);
    float retreat = smoothstep(11.91,14.11,abs(x));
    top = mix(top,-3.0,retreat);
    if (rigChanged()) {
        // A low reef along the outer shore, hidden from the original shot.
        float line = 13.3+1.7*(noise2Z(vec2(x*0.13+5.0*side,z*(9.0/36.0)),9.0)-0.5);
        float reef = 2.61*noise2Z(vec2(x*0.83,z*(31.0/36.0)),31.0)-0.93+0.71*(key-0.5)-1.13*abs(abs(x)-line);
        if (abs(x)>11.9) { top = mix(top,max(top,reef),leaving()); }
    }
    if (u<2.73) { top = -2.9; }
    return vec4(top,arch,0.159+0.043*key,key);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
