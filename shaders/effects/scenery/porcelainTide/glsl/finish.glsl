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
uniform float azure;
uniform float dunes;
uniform float breach;
uniform float lift;
uniform float gilt;
uniform float sunburst;
uniform float spindrift;
uniform float focus;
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

float sq(float a) { return a*a; }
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
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}

float lap() { return 6.28318530718*fract(time); }

float runZ() { return 64.0*fract(travel); }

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

float chinaView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = lap();
    float sway = 0.67*sin(2.0*t)+0.12*sin(5.0*t);
    return vec3(sway+1.358*(approach-0.5),1.306+1.06*(altitude-0.5)+0.085*sin(3.0*t),0.0);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0);
    // Clear the salt envelope along the track and over the high lateral banks.
    float route = 0.09817477*(eye.z+64.0*fract(travel));
    float trail = 2.83*sin(3.0*route+0.51)+0.811*cos(5.0*route+0.31);
    float bound = 0.71+(0.37+0.73*dunes)*0.558*smoothstep(0.39,4.73,abs(eye.x-trail)+0.17);
    bound += (0.36+1.23*dunes)*1.784*smoothstep(2.21,10.91,abs(eye.x)+2.0);
    eye.y = max(eye.y,mix(min(bound,shotOrigin().y),bound,chinaView()));
    return eye;
}

vec3 viewRay(vec2 uv) {
    float t = lap();
    float up = 1.0-smoothstep(0.56,1.61,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.041*sin(2.0*t)+0.019*sin(5.0*t));
    vec2 yz = turn(vec2(p.y,0.94-0.321*up+0.033*cos(t)),-0.097-0.046*sin(2.0*t+0.3));
    vec2 xz = turn(vec2(p.x,yz.y),0.079*sin(2.0*t)+0.061*(approach-0.5));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// World-aligned sheets, each with its own wind phase and focus distance.
vec3 driftPlane(vec3 eye, vec3 ray, float depth, float t, float startZ, int plane) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float anchor = floor(runZ()*0.375)+float(k)+1.0;
        float row = anchor-24.0*floor(anchor/24.0);
        float z = anchor*2.66666667-runZ();
        float dist = (z-eye.z)/max(0.05,ray.z);
        if (plane>0) {
            float stepZ = sign(ray.z);
            anchor = floor((eye.z+startZ)*0.375)+0.5+stepZ*(float(k)+0.5);
            row = anchor-24.0*floor(anchor/24.0);
            z = anchor*2.66666667-startZ;
            dist = (z-eye.z)/ray.z;
            z = abs(z-eye.z);
        }
        if (dist <= 0.25 || dist >= depth || z >= 16.0) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.61+0.103*sin(row);
        vec2 flow = (p-(vec2(sin(2.0*t+row),0.34*cos(t+2.03*row))))/span+vec2(row*17.0);
        // Repeat the cells along the path, including the transverse sheets.
        float period = floor(64.0/span+0.5);
        if (plane==2) { flow.x += p.x*(period/64.0-1.0/span); }
        if (plane==3) { flow.y += p.y*(period/64.0-1.0/span); }
        vec2 cell = floor(flow);
        if (plane==2) { cell.x -= period*floor(cell.x/period); }
        if (plane==3) { cell.y -= period*floor(cell.y/period); }
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.0024*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(0.513,0.437,0.298)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine*(1.0-smoothstep(13.0,16.0,z))/(1.0+blur*82.0);
    }
    return light*spindrift;
}

vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    if (!rigChanged()) { return driftPlane(eye,ray,depth,t,runZ(),0); }
    float amount = chinaView();
    vec3 glow = vec3(0.0);
    if (amount<1.0) { glow = driftPlane(eye,ray,depth,t,runZ(),0); }
    vec3 moving = vec3(0.0);
    if (abs(ray.z)>0.07) {
        moving += driftPlane(eye,ray,depth,t,runZ(),1)*smoothstep(0.07,0.41,abs(ray.z));
    }
    vec3 path = eye;
    path.z += runZ();
    if (abs(ray.x)>0.07) {
        moving += driftPlane(path.zyx,ray.zyx,depth,t,0.0,2)*smoothstep(0.07,0.41,abs(ray.x));
    }
    if (abs(ray.y)>0.07) {
        moving += driftPlane(path.xzy,ray.xzy,depth,t,0.0,3)*smoothstep(0.07,0.41,abs(ray.y));
    }
    return mix(glow,moving,amount);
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
