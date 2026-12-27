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
uniform float spread;
uniform float twist;
uniform highp sampler2D boundsTex;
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

vec3 authoredEye() {
    float phase = 6.28318530718*fract(time);
    return vec3(0.28*sin(phase)+0.69*(travel-0.5),1.07+0.53*altitude,1.11*(approach-0.5));
}
vec3 camera() {
    vec3 origin = authoredEye();
    if (!rigChanged()) { return origin; }
    vec3 pos = rigOrigin(origin,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.2);
    vec3 delta = pos-origin;
    // Pass outside the flared trunk on a left orbit. Forward tracks
    // thread the opening between its long root and the low bough.
    float west = smoothstep(-0.63,0.63,-delta.x-0.53*delta.z+1.24*smoothstep(2.05,3.74,-delta.x));
    float lane = 1.0-smoothstep(0.45,2.35,abs(delta.x));
    float turnIn = smoothstep(0.4,1.5,length(delta.xz));
    float bend = smoothstep(0.25,2.94,pos.z)*(1.0-smoothstep(4.78+1.28*lane,7.45+1.24*lane,pos.z));
    bend *= turnIn*(1.0-smoothstep(4.0,10.0,pos.y));
    pos.x += bend*mix(max(0.0,1.16-0.78*origin.x-0.88*delta.x),-2.71,west);
    pos.z -= 0.84*bend*west;
    float bough = (1.0-smoothstep(0.72,3.74,abs(pos.z-4.1)))*(1.0-smoothstep(0.91,3.01,abs(pos.x-0.74)));
    pos.y -= 0.66*max(0.0,delta.y)*bough*turnIn*(1.0-smoothstep(4.52,7.18,pos.y));

    // Ease up from the moss to the higher banks and exposed roots.
    float bank = 0.61+1.27*smoothstep(0.5,3.1,length(pos.xz));
    float root = 0.47*(1.0-smoothstep(0.8,2.87,length(pos.xz-vec2(-2.77,2.7))));
    float lift = max(0.0,bank+root-pos.y);
    pos.y += lift*lift/(0.16+lift);
    return pos;
}

// Conservative azimuth and elevation intervals in x/(abs(x)+z), y/(abs(y)+z).
vec4 draw(vec2 pixel) {
    vec2 size = vec2(48.0,36.0);
    // Each bank occupies a row of tiles, with a column for each hemisphere.
    int bank = int(pixel.y)/72;
    bool rear = pixel.x>=96.0;
    vec2 cell = pixel-floor(pixel/vec2(96.0,72.0))*vec2(96.0,72.0);
    vec2 l = floor(cell)/size-vec2(1.0);
    vec2 h = l+vec2(1.0)/size;
    vec3 eye = camera();
    vec4 words = vec4(0.0);
    for (int lane = 0; lane < 4; lane++) {
        uint mask = 0u;
        for (int j = 0; j < 17; j++) {
            int g = bank*68+lane*17+j;
            vec3 lo = texelFetch(boundsTex,ivec2(0,g),0).xyz-eye;
            vec3 hi = texelFetch(boundsTex,ivec2(1,g),0).xyz-eye;
            if (rear) {
                float oldZ = lo.z;
                lo.z = -hi.z;
                hi.z = -oldZ;
            }
            vec2 nearL = hi.xy*(vec2(1.0)-abs(l))-min(l*lo.z,l*hi.z);
            vec2 nearR = max(h*lo.z,h*hi.z)-lo.xy*(vec2(1.0)-abs(h));
            if (hi.z>0.0 && min(min(nearL.x,nearL.y),min(nearR.x,nearR.y)) > -0.009) {
                mask = mask | (1u<<uint(j));
            }
        }
        words[lane] = float(mask);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
