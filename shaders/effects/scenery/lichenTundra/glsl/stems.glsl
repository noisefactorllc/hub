#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float aurora;
uniform float lichen;
uniform float foliage;
uniform float ripples;
uniform float stars;
uniform sampler2D landTex;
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

// 0 in the original shot, 1 after the first degrees of a turn.
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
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

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor((l+vec2(0.5))/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor((b+vec2(0.5))/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float braid(float z) {
    float a = cp(z);
    return 0.497*sin(a*2.0-0.97)+0.307*cos(a*3.0+0.913)-0.533*sin(a-0.56);
}

vec3 camera() {
    float t = wave();
    float z = fract(travel)*24.0;
    float x = 0.617*braid(z+1.33)+2.511*(drift-0.5)+0.147*sin(t);
    float h = 1.313+0.719*(altitude-0.5)+0.079*cos(cp(z)*2.0-1.681);
    return vec3(x,h,z);
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    float tall = 1.0-smoothstep(0.67,1.537,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.211*resolution.x);
    p = turn(p,0.0091*sin(t*2.0+0.37));
    vec2 yz = turn(vec2(p.y,1.031-0.193*tall),0.073+0.097*(altitude-0.51)+0.014*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.026+0.057*tall-0.039*sin(t+0.71)+0.101*(drift-0.5));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
float anchor() { return floor(camera().z*32.0); }
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = camera();
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],5.0);
    }
    return eye;
}
// The ground repeats every 24 m along the stream. Beyond the map the dry
// tundra at its sides goes on, mirrored, without a second stream. The shot
// itself only draws out the edge of the map.
int fold(int i) {
    if (i<0) {
        int m = (-1-i)%576;
        return int(floor(float(min(m,575-m))*leaving()+0.5));
    }
    if (i>1151) {
        int m = (i-1152)%576;
        return 1151-int(floor(float(min(m,575-m))*leaving()+0.5));
    }
    return i;
}
int around(int i) {
    int offset = i-768*(i/768);
    if (offset<0) { return offset+768; }
    return offset;
}
// The corner of the plot of plants around the eye, in whole cells.
ivec2 plot() { return ivec2(floor(station().xz*32.0))-ivec2(256); }
// Attach each little stand to the ground. The waterline hosts
// a taller sedge, with a lean that follows the breeze.
vec4 draw(vec2 pixel) {
    ivec2 index = ivec2(pixel)+ivec2(320,0);
    vec2 id = floor(vec2(pixel.x,fract((pixel.y+anchor())/768.0)*768.0));
    if (rigChanged()) {
        // The plot lies around the eye. Every stand keeps its place.
        ivec2 cell = ivec2(pixel)+plot();
        index = ivec2(fold(cell.x+576),around(cell.y-int(anchor())));
        id = vec2(float(cell.x+256),float(around(cell.y)));
    } else if (pixel.y>288.0) { return vec4(-4.0); }
    vec4 f = texelFetch(landTex,index,0);
    if (f.x<0.031 || f.w>0.571) { return vec4(-4.0); }
    float seed = hashCell(ivec2(id));
    float v = hashCell(ivec2(id+vec2(19.0,71.0)));
    float phase = wave()+cp((id.y+0.5)/32.0)*3.0+id.x*0.081;
    float species = 0.0;
    if (v<f.y*lichen*1.031) {
        species = 1.0;
    } else if (v<1.061*f.z*foliage) {
        species = 2.0;
    } else if (v<0.21+0.39*foliage) {
        species = 3.0;
    }
    if (f.x<0.133 && seed<0.739) { species = 3.0; }
    float lean = 0.159*sin(phase)+0.073*cos(phase*3.0)+0.831*(v-0.5);
    return vec4(f.x,lean,seed,species);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
