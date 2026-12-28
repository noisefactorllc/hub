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
uniform sampler2D lightTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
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

vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.26*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}

// World-aligned sheets, each with its own wind phase and focus distance.
vec3 moteLayer(vec3 eye, vec3 ray, float depth, float t, bool moved) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/max(0.05,ray.z);
        if (moved) {
            float side = sign(ray.z);
            float sheet = floor((eye.z-1.5)/2.45)+0.5+side*(float(k)+0.5);
            z = 2.45*sheet+1.5;
            dist = (z-eye.z)/ray.z;
            z = 1.5+2.45*(sheet-7.0*floor(sheet/7.0));
        }
        if (dist <= 0.25 || dist >= depth || (moved && dist>=16.0)) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.56+0.04*z;
        vec2 flow = (p-(vec2(0.43*sin(t+z)+0.057*sin(t*3.0+z),0.17*cos(t*2.0+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.0024*abs(dist-6.0*focus-1.2);
        float rad = (0.0017+0.0023*id+0.38*blur+dist*0.00061)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        if (moved) { fade *= 1.0-smoothstep(11.0,16.0,dist); }
        light += vec3(2.71,1.84,0.59)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes;
}

vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    float amt = rainView();
    if (amt<=0.0) { return moteLayer(eye,ray,depth,t,false); }
    // Sunlit motes follow the camera lift. Keep the
    // lattice fixed along the channel so lateral movement retains parallax.
    vec3 sprayEye = vec3(eye.x,eye.y-shotOrigin().y,eye.z);
    vec3 mist = vec3(0.0);
    if (abs(ray.z)>0.06) {
        mist += moteLayer(sprayEye,ray,depth,t,true)*smoothstep(0.06,0.59,abs(ray.z));
    }
    if (abs(ray.x)>0.06) {
        mist += moteLayer(sprayEye.zyx,ray.zyx,depth,t,true)*smoothstep(0.06,0.59,abs(ray.x));
    }
    if (abs(ray.y)>0.06) {
        mist += moteLayer(sprayEye.xzy,ray.xzy,depth,t,true)*smoothstep(0.06,0.59,abs(ray.y));
    }
    if (amt>=1.0) { return mist; }
    return mix(moteLayer(eye,ray,depth,t,false),mist,amt);
}

vec4 tap(ivec2 pixel, float d) {
    vec4 fog = texelFetch(lightTex,pixel,0);
    float w = 1.0/(1.0+sq((fog.a-d)*2.1));
    return vec4(w*fog.rgb,w);
}

vec3 radianceAt(vec2 uv, float depth) {
    vec2 size = vec2(textureSize(lightTex,0));
    vec2 xy = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(xy));
    vec2 f = fract(xy);
    float d = min(20.0,depth);
    vec4 sum = mix(mix(tap(i,d),tap(i+ivec2(1,0),d),f.x),
                   mix(tap(i+ivec2(0,1),d),tap(i+ivec2(1,1),d),f.x),f.y);
    vec3 air = sum.rgb/max(0.002,sum.w);
    float ambient = mix(1.0-exp(-0.055*d*veil),air.r,smoothstep(0.04,0.72,sum.a));
    float scatter = air.g*smoothstep(0.02,0.62,sum.a);
    return vec3(0.117,0.281,0.391)*ambient*smoothstep(2.37,12.1,d)+vec3(1.0,0.81,0.49)*scatter;
}

vec4 draw(vec2 uv) {
    ivec2 i = ivec2(uv*vec2(textureSize(fernTex,0)));
    vec4 s = texelFetch(fernTex,i,0);
    vec3 ray = viewRay(uv);
    vec3 eye = camera();
    float t = 6.28318530718*fract(time);
    float jitter = hashCell(ivec2(vec2(i)));
    vec3 light = s.rgb*exp(-0.047*min(s.a,23.0)*veil);
    light += radianceAt(uv,s.a)+scatter(eye,ray,s.a,t);
    light *= 0.91;
    return vec4(clamp(expose(light)+vec3((jitter-0.5)*0.006),vec3(0.0),vec3(1.0)),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(v_texCoord)); }
