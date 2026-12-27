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
uniform sampler2D vaporTex;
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

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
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

vec2 volumeAt(vec3 p) {
    vec3 q = min(fract(p)*64.0,vec3(63.99991));
    float z = floor(q.z);
    vec2 tile = vec2(z-8.0*floor(z/8.0),floor(z/8.0));
    vec2 coord = q.xy+tile*65.0;
    ivec2 i = ivec2(coord);
    vec2 u = fract(coord);
    vec4 a = mix(texelFetch(vaporTex,i,0),texelFetch(vaporTex,i+ivec2(1,0),0),u.x);
    vec4 b = mix(texelFetch(vaporTex,i+ivec2(0,1),0),texelFetch(vaporTex,i+ivec2(1,1),0),u.x);
    vec4 f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// Integrate extinction along camera rays. Each channel accumulates
// one distance interval, independent of foreground occlusion.
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float t = tau();
    vec3 wind = vec3(0.231*cos(t),0.037*sin(2.0*t),0.199*sin(t));
    vec4 layers = vec4(0.0);
    for (int i = 0; i<20; i++) {
        float a = (float(i)+0.5)+3.0;
        vec3 p = eye+a*ray;
        float y = p.y-0.163*abs(p.x)-0.259*max(0.0,p.z-11.0);
        if (y>5.0) { continue; }
        vec3 u = p*vec3(0.078,0.149,0.096);
        vec2 field = volumeAt(u+wind);
        float eddy = volumeAt(u*2.93-0.731*wind+vec3(0.073*field.x+0.013*field.y)).x;
        float vapor = 0.637*field.x+0.363*eddy+0.0171*field.y;
        float band = bell((y-0.741-2.89*(vapor-0.5))*0.931);
        float ground = bell((y-0.19)*1.519)*(0.319+0.81*eddy);
        float rho = (band*smoothstep(0.423,0.631,vapor)+0.53*ground)*smoothstep(2.93,14.7,a);
        layers[i/5] += rho*(0.871+0.271*sat(0.5+0.157*field.y));
    }
    return layers;
}

void main() { fragColor = draw(v_texCoord); }
