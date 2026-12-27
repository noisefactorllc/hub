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
uniform float foliage;
uniform float daylight;
uniform float steam;
uniform float ripple;
uniform float focus;
uniform float motes;
uniform sampler2D frondsTex;
out vec4 fragColor;

float season() { return 6.28318530718*fract(time); }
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

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

float palmView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float w = season();
    return vec3(-1.417+0.846*(travel-0.5)+0.137*sin(w*2.0),0.119+altitude*0.199,-0.411+1.071*(approach-0.5));
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),0.38);
    // Keep the drifting lens between the stone rails and below the vault.
    float run = max(0.0,abs(eye.z)-1.26);
    float travelLimit = mix(7.46,14.06,step(0.0,eye.z));
    eye.z = sign(eye.z)*(min(abs(eye.z),1.26)+run/(1.0+run/travelLimit));
    float reach = max(0.0,abs(eye.x)-2.0);
    eye.x = sign(eye.x)*(min(abs(eye.x),2.0)+reach/(1.0+reach/0.58));
    float headroom = 3.551+sqrt(3.07*3.07-eye.x*eye.x)-1.12;
    float rise = max(0.0,eye.y-1.12);
    eye.y = max(0.077,min(1.12,eye.y)+rise/(1.0+rise/headroom));
    return eye;
}
vec4 draw(vec2 pixel) {
    int groupId = int(pixel.x)/48;
    if (groupId>=16 && palmView()<=0.0) { return vec4(0.0); }
    int mirror = int(pixel.y)/36;
    vec3 eye = camera();
    if (mirror>0) { eye.y = -eye.y; }
    vec2 tile = floor(pixel)-vec2(float(groupId)*48.0,float(mirror)*36.0);
    vec2 lo = tile/vec2(24.0,18.0)-vec2(1.0);
    vec2 hi = lo+vec2(1.0/24.0,1.0/18.0);
    vec2 low = vec2(1.0)-abs(lo);
    vec2 high = vec2(1.0)-abs(hi);
    vec2 h = sqrt(high*high+hi*hi);
    vec2 l = sqrt(low*low+lo*lo);
    float margin = 0.051*float(mirror);
    vec4 words = vec4(0.0);
    for (int lane = 0; lane < 4; lane++) {
        uint mask = 0u;
        for (int j = 0; j < 20; j++) {
            int k = 20*lane+j;
            vec4 a = texelFetch(frondsTex,ivec2(k,2*groupId),0);
            vec4 b = texelFetch(frondsTex,ivec2(k,2*groupId+1),0);
            if ((groupId>=12 && groupId<16) || groupId>=22) {
                a.w += margin;
                b.w += margin;
                vec3 u = a.xyz-eye;
                vec3 v = b.xyz-eye;
                if (u.z<0.0 && v.z<0.0) {
                    u.z = -u.z;
                    v.z = -v.z;
                } else if (u.z*v.z<=0.0) {
                    mask = mask | (1u<<uint(j));
                    continue;
                }
                vec2 r0 = max(u.xy*low-u.z*lo+l*a.w,v.xy*low-v.z*lo+l*b.w);
                vec2 r1 = max(u.z*hi-u.xy*high+h*a.w,v.z*hi-v.xy*high+h*b.w);
                if (min(min(r0.x,r0.y),min(r1.x,r1.y))> -0.007) { mask = mask | (1u<<uint(j)); }
                continue;
            }
            vec3 start = a.xyz-eye;
            vec3 tip = start+a.w*vec3(b.x,b.z-b.w,b.y);
            vec3 control = start+0.5*a.w*vec3(b.x,b.z,b.y);
            if (start.z<0.0 && tip.z<0.0) {
                start.z = -start.z;
                tip.z = -tip.z;
                control.z = -control.z;
            } else if (start.z*tip.z<=0.0) {
                mask = mask | (1u<<uint(j));
                continue;
            }
            vec2 r = max(start.xy*low-start.z*lo,tip.xy*low-tip.z*lo);
            vec2 s = max(start.z*hi-start.xy*high,tip.z*hi-tip.xy*high);
            r = max(r,control.xy*low-control.z*lo)+l*(a.w*0.17+margin+0.001);
            s = max(s,control.z*hi-control.xy*high)+h*(a.w*0.17+margin+0.001);
            if (min(min(r.x,r.y),min(s.x,s.y))>0.0) { mask = mask | (1u<<uint(j)); }
        }
        words[lane] = float(mask);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
