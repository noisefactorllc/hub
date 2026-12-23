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
uniform float eruption;
uniform float wind;
uniform float charge;
uniform float river;
uniform float shimmer;
uniform float embers;
uniform sampler2D fieldTex;
uniform sampler2D cellsTex;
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

float openArc() {
    if (!rigChanged()) { return 0.0; }
    float moveBy = length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
}
float sat(float a) {
    return clamp(a,0.0,1.0);
}

float sq(float x) {
    return x*x;
}

float cloudNoise(vec3 p) {
    vec3 f = fract(p);
    f = f*f*(vec3(3.0)-2.0*f);
    vec2 cell = floor(p.xy)+floor(p.z)*vec2(17.0,7.0);
    cell -= vec2(128.0,16.0)*floor(cell/vec2(128.0,16.0));
    ivec2 i = ivec2(cell);
    vec2 a = mix(texelFetch(fieldTex,i,0).xy,texelFetch(fieldTex,i+ivec2(1,0),0).xy,f.x);
    vec2 b = mix(texelFetch(fieldTex,i+ivec2(0,1),0).xy,texelFetch(fieldTex,i+ivec2(1),0).xy,f.x);
    vec2 pair = mix(a,b,f.y);
    return mix(pair.x,pair.y,f.z);
}
vec4 draw(vec2 pixel) {
    ivec2 tile = ivec2(pixel)/128;
    float z = (float(tile.x+8*tile.y)-23.5)*0.01333;
    vec2 xy = pixel/128.0-vec2(tile);
    float x = (xy.x-0.5)*1.024;
    float h = xy.y*1.012-0.071;
    float t = 6.28318530718*fract(time);
    float age = fract(time);
    float radius = 0.078+0.217*smoothstep(0.039,0.212,h)+0.257*max(h-0.14,0.0);
    vec2 shaft = vec2(x+0.037*sin(9.0*h-t),z);
    float radial = length(shaft*vec2(0.88,1.27));
    if (h< -0.057 || radial>max(0.222,radius*1.36)) { return vec4(0.0); }
    float cycle = 5.63*log((h+0.159)/0.159)-3.0*age;
    int row = int(floor(cycle))+8;
    float mass = -2.0;
    float hot = 0.0;
    float turn = 0.0;
    for (int j = -1; j<=2; j++) {
        vec4 core = texelFetch(cellsTex,ivec2(row+j,0),0);
        vec4 orbit = texelFetch(cellsTex,ivec2(row+j,1),0);
        vec3 q = (vec3(shaft.x,h,shaft.y)-core.xyz)*core.w;
        float radiusQ = length(q.xz*vec2(0.881,1.14));
        float roll = 0.326-length(vec2(radiusQ-0.571,2.119*q.y));
        float cap = 0.573-length(q*vec3(0.843,2.26,1.071));
        vec3 lobe = vec3(0.79*orbit.x,0.072,0.586*orbit.y);
        vec3 flank = vec3(0.469*orbit.z,-0.061,-0.68);
        float shell = 0.314-length((q-lobe)*vec3(0.91,1.72,1.31));
        shell = max(shell,0.293-length((q+vec3(lobe.x,0.078,lobe.z))*vec3(0.847,1.61,1.29)));
        shell = max(shell,0.313-length((q-flank)*vec3(0.93,1.63,1.41)));
        float fold = max(max(roll,cap),shell);
        float weight = 1.0-smoothstep(1.26,1.961,abs(float(j)-fract(cycle)));
        mass = max(mass,fold-1.31*(1.0-weight));
        hot += weight*exp(-5.1*abs(q.y+0.139))*sq(sat(1.0-radiusQ*0.5));
        turn += weight*q.y*exp(-1.81*radiusQ);
    }
    vec3 p = vec3(12.13*x,16.0*h-16.0*age,13.0*z);
    float ridge = cloudNoise(p+vec3(0.216*sin(6.0*h+2.0*t),1.67*turn,0.076));
    vec3 uv = p+vec3(1.41*ridge,0.313+0.941*turn,0.813*ridge);
    float a = cloudNoise(uv);
    float b = cloudNoise(2.0*uv+vec3(a*1.81));
    float c = cloudNoise(4.0*uv+vec3(b*1.289));
    float wrinkle = 0.169*(a-0.51)+0.119*(b-0.46)+0.061*(c-0.48)+0.129*(ridge-0.5);
    // Stacked cellular lobes carve scallops from the turbulent envelope.
    vec3 sub = vec3(x*17.113,18.94*h-8.0*age,15.71*z)+vec3(0.717*a,0.31*b+0.42*turn,0.419*c);
    vec3 d1 = fract(sub)-vec3(0.5);
    vec3 d2 = fract(sub+vec3(0.57,0.491,0.49))-vec3(0.5);
    float bubble = min(dot(d1,d1),dot(d2,d2));
    float clump = mass+wrinkle-0.392*bubble+0.023;
    float outer = 1.0-smoothstep(1.071,1.351,radial/radius);
    float envelope = outer;
    outer *= 1.0-smoothstep(0.251,0.308,abs(z));
    outer *= 1.0-smoothstep(0.427,0.501,abs(x));
    if (rigChanged()) {
        float crossSection = length(vec2(x/0.501,z/0.308));
        outer = mix(outer,envelope*(1.0-smoothstep(0.79,1.0,crossSection)),openArc());
    }
    outer *= 1.0-smoothstep(0.841,0.932,h);
    float base = smoothstep(-0.044,0.084,h);
    // Low toroidal eddies spread away from the vent below the rising core.
    // Their density uses the same world-space shadow and terrain tests.
    float apron = 0.0;
    if (h<0.153) {
        float distanceOut = length(vec2(shaft.x,1.51*z));
        float train = distanceOut*13.3-2.0*age+0.49*ridge;
        float curl = cos(6.28318530718*train);
        float sill = 0.054+0.016*curl-0.19*distanceOut+0.039*(a-0.5);
        float seam = (h-sill)*17.1;
        float exposed = 1.0-smoothstep(0.092,0.212,distanceOut);
        apron = (0.71+0.24*curl)*exposed*smoothstep(-0.049,0.052,h);
        apron *= 1.0-smoothstep(0.019,0.96,seam*seam+2.67*bubble-1.73*wrinkle);
    }
    float body = outer*base*smoothstep(-0.018,0.044,clump);
    float d = max(body,apron);
    float flame = (0.097+1.271*hot)*exp(-3.21*radial-2.61*h);
    float opening = sat((0.163-clump)*6.09);
    return vec4(d,flame*(1.0-0.81*apron),opening,0.56*a+0.25*c+0.19*ridge);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
