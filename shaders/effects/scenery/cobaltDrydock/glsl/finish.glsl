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
uniform float weathering;
uniform float rain;
uniform float focus;
uniform float lamps;
uniform sampler2D worldTex;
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



vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.26*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    vec3 displayColor = sqrt(mix(film,colorGain,0.22-0.17*hot));
    float top = max(max(displayColor.r,displayColor.g),displayColor.b);
    float bright = max(0.0,top-0.761);
    return displayColor*((0.761+bright/(1.0+3.51*bright))/max(0.761,top));
}

float cycle() { return fract(time)*6.28318530718; }
float bell(float x) { return exp(-x*x); }
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

float rigDivide(float d) {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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
    float t = cycle();
    return vec3(0.351+0.537*(travel-0.5),0.871+0.319*(altitude-0.5)+0.027*sin(4.0*t),2.117*(approach-0.5)+0.231*sin(2.0*t));
}
vec3 camera() {
    vec3 origin = authoredEye();
    if (!rigChanged()) { return origin; }
    vec3 pos = rigOrigin(origin,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),12.0);
    // Follow the graving dock when low. The side tracks rise past the
    // hull and the crane rail to carry the camera over the quay.
    float clearance = max(0.0,0.46-pos.y);
    pos.y += clearance*clearance/(clearance+0.23);
    float basin = smoothstep(-18.0,-8.0,pos.z)*(1.0-smoothstep(62.0,83.0,pos.z));
    float port = smoothstep(1.18,5.7,-pos.x);
    float hull = smoothstep(1.03,4.5,pos.x)*(1.0-smoothstep(12.0,21.0,pos.x));
    float quay = smoothstep(10.0,16.5,pos.x);
    float lift = max(11.63*port,max(14.77*hull,9.27*quay));
    lift *= 1.0-smoothstep(28.0,61.0,abs(pos.x));
    float height = basin*lift;
    float climb = max(0.0,height+0.9-pos.y);
    pos.y += smoothstep(0.0,1.21,height)*climb*climb/(0.81+climb);
    // A rising lateral track skims the curved plating before clearing
    // the hatch coamings. Keep the eye outside the metal on the way up.
    float side = 0.657+0.041*(pos.y-7.919)*(pos.y-7.919)+0.00141*(pos.z-22.51)*(pos.z-22.51);
    float approachEdge = smoothstep(-10.7,-4.0,pos.z)*(1.0-smoothstep(61.0,67.0,pos.z));
    float rail = smoothstep(0.03,0.71,hull)*(1.0-smoothstep(12.97,14.53,pos.y));
    float drift = max(0.0,pos.x-side+0.211);
    pos.x -= rail*approachEdge*drift*drift/(0.087+drift);
    return pos;
}
vec3 viewRay(vec2 uv) {
    float t = cycle();
    float portrait = 1.0-smoothstep(0.67,1.511,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.29);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y,0.979-0.213*portrait),-0.173+0.013*cos(t));
    vec2 xz = turn(vec2(film.x,yz.y),0.051+0.027*sin(t+0.13));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,max(0.001,xz.y))); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
// The inboard ends of the shores and the shell use this same quadratic section.
float spacing(float i) { return 7.117+4.611*i; }
vec3 lamp(float i) { return vec3(-3.611,4.731,spacing(i*2.0)+0.411); }
vec3 sodium() { return vec3(1.0,0.363,0.101)*(0.137+1.61*lamps); }

// Wind carries the showers through the whole basin. Weight orthogonal
// curtains by incidence so the streaks keep a finite width on turns.
vec3 shower(vec3 eye, vec3 ray, float depth, float t, vec2 axis) {
    float facing = dot(axis,ray.xz);
    if (abs(facing)<0.17) { return vec3(0.0); }
    float plane = dot(axis,eye.xz);
    float stepT = sign(facing);
    float start = floor(plane*0.67)+0.5;
    vec2 tangent = vec2(axis.y,-axis.x);
    vec3 radiance = vec3(0.0);
    for (int j = 0; j<11; j++) {
        float k = start+stepT*float(j);
        float d = (k/0.67-plane)/facing;
        if (d>min(depth,24.0)) { break; }
        if (d<0.09) { continue; }
        vec3 p = eye+ray*d;
        float slant = dot(tangent,vec2(0.111+0.03*sin(2.0*t+0.171*k),0.067));
        vec2 st = vec2((dot(p.xz,tangent)-slant*p.y)*7.117,p.y*1.713+fract(time)*96.0)+vec2(k*3.711);
        vec2 cell = floor(st);
        float seed = hashCell(ivec2(vec2(cell.x,cell.y-96.0*floor(cell.y/96.0))));
        vec2 q = fract(st)-vec2(0.5);
        q.x -= 0.339*sin(seed*47.113);
        float radius = 0.027+0.013*abs(d-1.71-9.311*focus);
        float a = bell(q.x/radius)*bell(q.y/(0.091+0.111*seed));
        float fade = smoothstep(0.09,0.57,d)*(1.0-smoothstep(10.7,21.0,d));
        float amount = a*smoothstep(0.591,0.961,seed)*fade*smoothstep(0.0,0.31,depth-d);
        float row = clamp(floor((p.z-7.528)/9.222+0.5),0.0,6.0);
        float local = bell(length(p-lamp(row))*0.297)+0.69*bell(length(p-vec3(1.0,5.0,-11.3))*0.24);
        radiance += amount*(vec3(0.071,0.103,0.179)+1.49*local*sodium())*(0.021/radius);
    }
    return radiance*rain*abs(facing)*smoothstep(0.17,0.36,abs(facing));
}

vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 c = vec3(0.0);
    for (int j = 0; j<9; j++) {
        float k = float(j);
        float z = 2.117+0.731*k+0.271*k*k;
        float d = (z-eye.z)/rigDivide(ray.z);
        if (d>depth || d<0.1) { continue; }
        vec3 p = eye+ray*d;
        float slant = 0.111+0.03*sin(t*2.0+k*0.171);
        vec2 st = vec2((p.x-slant*p.y)*7.117,p.y*1.713+fract(time)*96.0)+vec2(3.711*k);
        vec2 coord = floor(st);
        float id = hashCell(ivec2(vec2(coord.x,coord.y-96.0*floor(coord.y/96.0))));
        vec2 q = fract(st)-vec2(0.5);
        q.x -= 0.339*sin(id*47.113);
        float blur = 0.013*abs(d-1.71-9.311*focus);
        float radius = 0.027+blur;
        float a = bell(q.x/radius)*bell(q.y/(0.091+0.111*id));
        float local = bell(length(p-lamp(0.0))*0.297);
        float brightness = a*smoothstep(0.591,0.961,id)*smoothstep(0.0,0.31,depth-d);
        c += brightness*(vec3(0.071,0.103,0.179)+1.49*local*sodium())*(0.021/radius);
    }
    if (rigChanged()) {
        float change = max(length(eye-authoredEye()),length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0)));
        float shift = smoothstep(0.0,1.17,change);
        if (shift>0.0) {
            vec3 rainField = shower(eye,ray,depth,t,vec2(0.0,1.0))+shower(eye,ray,depth,t,vec2(1.0,0.0));
            return mix(c*rain,rainField,shift);
        }
    }
    return c*rain;
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    float grain = (hashCell(ivec2(vec2(pixel)))-0.5)*0.007;
    return vec4(clamp(expose(radiance)+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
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
