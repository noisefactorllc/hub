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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float wind;
uniform float runnel;
uniform sampler2D fernTex;
uniform sampler2D solarTex;
in vec2 v_texCoord;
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

float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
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

float rainView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    return vec3(0.791*(travel-0.5),0.839+0.37*(altitude-0.5),1.37*(approach-0.5));
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    // Follow the valley bend as the dolly passes the lower buttresses.
    float bend = smoothstep(2.08,4.79,-eye.z)*(1.0-smoothstep(7.43,11.12,-eye.z));
    eye.x -= 1.67*bend;
    float z = clamp(eye.z,-2.1,11.6);
    float center = 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
    float rise = smoothstep(0.38,2.18,abs(eye.x-center));
    float outer = max(1.0-smoothstep(-1.04,-0.66,eye.z),smoothstep(10.3,11.6,eye.z));
    float floorY = 0.44+0.90*max(outer,rise);
    eye.y = max(eye.y,mix(min(floorY,shotOrigin().y),floorY,rainView()));
    return eye;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y,0.89),-(0.099+0.033*(altitude-0.5)));
    vec2 xz = turn(vec2(film.x,yz.y),0.12*(travel-0.5)-0.036);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 sun() { return normalize(vec3(0.613,0.554,1.0)); }

float canopySample(vec3 p, bool expanded) {
    vec2 at = (p.xy-p.z*sun().xy/sun().z)/0.045333333+vec2(287.5,220.0);
    if (expanded) { at = (p.xy-p.z*sun().xy/sun().z)/0.094+vec2(191.5,115.5); }
    vec2 pos = clamp(at,vec2(0.0),vec2(382.999,286.999));
    ivec2 i = ivec2(floor(pos));
    vec2 f = fract(pos);
    vec4 cella = texelFetch(solarTex,i,0);
    vec2 a = cella.xy;
    if (expanded) { a = cella.zw; }
    vec4 cellb = texelFetch(solarTex,i+ivec2(1,0),0);
    vec2 b = cellb.xy;
    if (expanded) { b = cellb.zw; }
    vec4 cellc = texelFetch(solarTex,i+ivec2(0,1),0);
    vec2 c = cellc.xy;
    if (expanded) { c = cellc.zw; }
    vec4 celld = texelFetch(solarTex,i+ivec2(1,1),0);
    vec2 d = celld.xy;
    if (expanded) { d = celld.zw; }
    vec4 lit = vec4(a.y,b.y,c.y,d.y)*smoothstep(vec4(-0.04),vec4(0.11),vec4(p.z+0.083)-vec4(a.x,b.x,c.x,d.x));
    float sunlit = mix(mix(lit.x,lit.y,f.x),mix(lit.z,lit.w,f.x),f.y);
    return mix(sunlit,0.22,smoothstep(0.0,16.0,length(pos-at)));
}

float shaft(vec3 p) {
    float motion = rainView();
    if (motion<=0.0) { return canopySample(p,false); }
    if (motion>=1.0) { return canopySample(p,true); }
    return mix(canopySample(p,false),canopySample(p,true),motion);
}

// Integrate direct light separately. Upsampling rejects beams behind
// near leaves and tree roots using the opaque distance of each ray.
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec2 size = vec2(textureSize(fernTex,0));
    // Resolve half-texel depth ties toward the higher address.
    ivec2 raster = max((ivec2(size)*ivec2(41))/ivec2(100),ivec2(1));
    ivec2 sampleCell = ivec2(uv*vec2(raster));
    ivec2 parentCell = ((sampleCell*ivec2(2)+ivec2(1))*ivec2(size))/(raster*ivec2(2));
    float depth = texelFetch(fernTex,parentCell,0).a;
    float path = min(depth,20.0);
    float t = 6.28318530718*fract(time);
    float seed = hashCell(ivec2(vec2(parentCell)));
    float haze = 0.0;
    float sunlit = 0.0;
    for (int j = 0; j < 19; j++) {
        float d = (float(j)+seed)*path/19.0;
        vec3 p = eye+ray*d;
        float bank = (0.36+0.57*exp(-abs(1.07-p.y)*1.07))*smoothstep(1.41,5.71,d);
        float transmission = shaft(p);
        // Louvered gaps in the high crown cast ribbons along the solar axis.
        vec2 aperture = p.xy-p.z*sun().xy/sun().z;
        float lateral = aperture.y-0.793*aperture.x;
        float sway = wind*0.052*sin(t*2.0+aperture.x*0.71);
        float windowLight = 1.31*exp(-sq((lateral-0.73+sway)*5.2));
        windowLight += 0.96*exp(-sq((lateral-1.16+sway)*5.7));
        windowLight += 0.84*exp(-sq((lateral-1.96-sway)*6.1));
        windowLight += 0.39*exp(-sq((lateral-2.35+sway)*11.4));
        float wisps = noise2(vec2(0.51*p.z+0.32*sin(t),0.68*p.y+0.33*cos(t)));
        haze += bank;
        sunlit += bank*transmission*(wisps+0.39)*(0.089+1.47*windowLight);
    }
    float strength = (0.25+veil)*path/19.0;
    float air = 1.0-exp(-0.093*haze*strength);
    float halo = exp(-4.13*length(ray-sun()));
    float scatter = sunlit*strength*(0.039+0.379*halo);
    return vec4(air,scatter,halo,path);
}

void main() { fragColor = draw(v_texCoord); }
