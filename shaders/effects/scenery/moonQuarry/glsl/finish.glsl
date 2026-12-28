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
uniform float orbHeight;
uniform float orbit;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tau() { return fract(time)*6.28318530718; }
float bell(float x) { return exp(-x*x); }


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

float quarryView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.27,max(0.19*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float a = tau();
    return vec3(2.631*(travel-0.5)+0.451*sin(2.0*a),1.071+1.141*altitude,3.271*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),7.0);
    vec3 rawEye = eye;
    vec2 delta = eye.xz-vec2(0.0,5.73);
    float reach = length(delta);
    float limit = 7.79+1.23*smoothstep(11.0,17.0,eye.y);
    float downrange = smoothstep(0.59,0.98,delta.y/max(0.001,reach));
    limit += 6.17*downrange;
    if (reach>limit-2.37) {
        float beyond = reach-limit+2.37;
        float scale = (limit-2.37+2.37*beyond/(2.37+beyond))/reach;
        eye = vec3(delta.x*scale,eye.y,5.73+delta.y*scale);
    }
    float lobe = smoothstep(0.29,5.113,abs(eye.x-0.717));
    float chips = smoothstep(0.87,2.71,eye.z)*(0.84+0.97*lobe);
    float fan = smoothstep(0.831,2.99,-eye.x)*(1.0-smoothstep(1.21,3.07,abs(eye.z-4.731)));
    float bed = 0.247+2.37*lobe*lobe+chips+0.741*fan;
    float radial = length(eye.xz-vec2(0.513,13.1));
    float belt = 1.0-smoothstep(6.71,8.97,radial);
    float halo = 1.0-smoothstep(1.331,5.55,radial);
    float lift = (4.41+1.971*orbHeight)*belt+3.431*halo;
    float rim = max(0.0,length(eye.xz-vec2(0.0,6.137))-7.43);
    float terrace = (1.73-0.29*downrange)*rim+0.43+0.93*smoothstep(0.0,3.0,rim);
    float low = max(terrace,max(bed,lift));
    if (eye.y<low+0.21) { eye.y = low+0.0441/(low+0.42-eye.y); }
    if (eye.y>17.0) { eye.y = 17.0+7.0*(eye.y-17.0)/(eye.y-10.0); }
    return mix(rawEye,eye,quarryView());
}
vec3 source() {
    return vec3(0.513,4.141+1.971*orbHeight,13.1);
}
vec3 viewRay(vec2 uv) {
    float phase = tau();
    float tall = 1.0-smoothstep(0.61,1.37,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.201);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.017*sin(phase)+0.017*sin(3.0*phase));
    vec3 offset = source()-shotEye();
    float yaw = atan(offset.x,offset.z)-0.193+0.211*tall+0.045*sin(phase)+0.057*sin(2.0*phase);
    float pitch = atan(offset.y,length(offset.xz))-0.117-0.051*tall;
    vec2 yz = turn(vec2(film.y,0.989-0.369*tall),-pitch);
    vec2 xz = turn(vec2(film.x,yz.y),-yaw);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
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
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    float change = quarryView();
    for (int k = 0; k < 21; k++) {
        if (k>=7 && change<=0.0) { break; }
        float z = float(k)*2.45+1.5;
        float incidence = 1.0;
        float dz = z-eye.z;
        float facing = mix(max(0.05,ray.z),ray.z,change);
        vec2 at = eye.xy;
        vec2 slope = ray.xy;
        if (k>=7) {
            if (k<12) {
                z = 1.5-float(k-6)*2.45;
                dz = z-eye.z;
            } else {
                z = float(k-16)*2.45;
                dz = z-eye.x;
                facing = ray.x;
                at = eye.zy;
                slope = ray.zy;
            }
            incidence = change;
        }
        incidence *= mix(1.0,smoothstep(0.07,0.53,abs(facing)),change);
        if (abs(facing)<0.001) { continue; }
        float dist = dz/facing;
        if (dist<=0.25 || dist>=depth) { continue; }
        vec2 p = at+slope*dist;
        float span = 0.56+0.04*abs(z);

        vec2 flow = (p-(vec2(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.57;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.00151*abs(dist-6.0*focus-1.2);
        float rad = (0.0017+0.0031*id+blur+dist*0.00053)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.75,5.31,dist)*smoothstep(0.0,0.44,depth-dist);
        vec2 edge = abs(fract(flow)-vec2(0.5));
        fade *= 1.0-smoothstep(0.41,0.499,max(edge.x,edge.y));
        fade *= incidence;
        light += vec3(1.36576,1.29388,1.41)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes*0.617;
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*resolution.y/720.0;
        vec3 spill = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0).rgb;
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance += halo*0.032;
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
