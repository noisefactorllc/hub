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
uniform float canopy;
uniform float sunbeams;
uniform float leaves;
uniform float mist;
uniform float warmth;
uniform sampler2D rootTex;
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

const float TAU = 6.28318530718;
const float PERIOD_Z = 32.0;

// The whole cell a value belongs to.
ivec2 cellOf(vec2 p) { return ivec2(floor(p*vec2(71.0,83.0)+vec2(4.0,3.0))); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

float trail(float z) {
    float a = z*TAU/PERIOD_Z;
    return 1.66*sin(a-0.16)-0.691*cos(2.0*a+0.62)+0.236*cos(3.0*a+0.74);
}
vec3 walker() {
    float z = PERIOD_Z*fract(travel);
    float t = TAU*fract(time);
    float x = trail(z)+1.18*(drift-0.5)+0.045*sin(2.0*t);
    return vec3(x,1.371+0.051*cos(3.0*t)+0.67*(altitude-0.5),z);
}

vec3 viewRay(vec2 uv) {
    vec3 eye = walker();
    vec2 film = (uv-vec2(0.5))*resolution/max(1.0,min(resolution.y,1.24*resolution.x));
    vec3 f = normalize(vec3(trail(eye.z+7.7)-eye.x,0.044+0.17*(altitude-0.5),8.94));
    vec3 r = normalize(cross(vec3(0.0,1.0,0.0),f));
    return normalize(f*0.935+r*film.x+cross(f,r)*film.y);
}
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = walker();
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],5.0);
    }
    return eye;
}
// The axes of the image tiles. The shot counts them along the trail, a free
// view along its own film.
mat3 lens() {
    if (!rigChanged()) { return mat3(1.0,0.0,0.0,0.0,1.0,0.0,0.0,0.0,1.0); }
    vec3 eye = walker();
    vec3 f = normalize(vec3(trail(eye.z+7.7)-eye.x,0.044+0.17*(altitude-0.5),8.94));
    vec3 r = normalize(cross(vec3(0.0,1.0,0.0),f));
    mat3 axes = level(viewRay(vec2(0.5)));
    return mat3(rigDirection(r,axes[0],axes[1],axes[2]),rigDirection(cross(f,r),axes[0],axes[1],axes[2]),
        rigDirection(f,axes[0],axes[1],axes[2]));
}
vec3 inLens(vec3 v) {
    mat3 axes = lens();
    return vec3(dot(v,axes[0]),dot(v,axes[1]),dot(v,axes[2]));
}
// Share of the tiles per unit of slope, so they just cover the film.
vec2 spread() {
    if (!rigChanged()) { return vec2(0.3125,0.45); }
    return vec2(0.915)*max(1.0,min(resolution.y,1.24*resolution.x))/(resolution*rigFov());
}
// For a free eye the grove goes on to both sides, in half strips of 17.59 m.
// Four of them stand around the eye. Even ones lie to the right of a trail.
float stripOf(int groupId) { return floor(station().x/17.59-0.5)-1.0+float(groupId%4); }
float shiftOf(int groupId) {
    if (!rigChanged()) { return 0.0; }
    return 35.18*floor((stripOf(groupId)+1.0)*0.5);
}
// The first of the 24 ranks. They reach where the view looks.
int rankOf(int order) {
    vec3 aim = lens()[2];
    float ahead = aim.z/max(0.3,length(aim.xz));
    int first = int(floor(station().z*0.5))+int(floor(9.0*ahead-11.5));
    if (ahead < 0.0) { return first+23-order; }
    return first+order;
}
// The same lean defines the visible silver stem and its light-space projection.
vec3 axis(vec4 plant) {
    vec2 k = plant.xz*vec2(1.0,0.0)+vec2(0.0,plant.w*53.0);
    return vec3(0.147*(hash21(cellOf(k))-0.5),1.0,0.123*(hash21(cellOf(k+vec2(7.3)))-0.5));
}

// Tapered pieces describe each path-side birch. Outlying
// trees keep the same stem and subdivide less in the distant crowns.
vec4 draw(vec2 pixel) {
    int id = int(pixel.x)+1536*(int(pixel.y)/2);
    int s = id%64;
    int station = id/128-3;
    int row = int(floor(walker().z*0.5))+station;
    int rank = 0;
    if (s>=32) { rank = 1+(s-32)/8; s = s%8; }
    int side = (id/64)%2;
    if (rigChanged()) {
        int groupId = id/64;
        row = rankOf(groupId/4);
        float strip = stripOf(groupId);
        side = 1-int(strip-2.0*floor(strip*0.5));
    }
    int slot = 2*rank+side;
    int ring = row-16*int(floor(float(row)/16.0));
    vec4 plant = texelFetch(rootTex,ivec2(slot,ring),0);
    vec3 root = plant.xyz+vec3(0.0,0.0,2.0*float(row-ring));
    vec2 seed = vec2(float(slot),float(ring));
    float a = hash21(cellOf(seed+vec2(9.53)));
    float b = hash21(cellOf(seed+vec2(11.29)));
    float c = hash21(cellOf(seed+vec2(16.97)));
    vec3 lean = axis(plant);
    float h = 3.17+2.34*b;
    vec3 base = root+0.94*lean;
    vec3 elbow = root+h*lean;
    vec3 fork = elbow+lean*(1.39+1.56*a)+vec3(0.53*(b-0.5),0.0,0.38*(a-0.5));
    vec3 head = fork+lean*(2.19+1.93*c)+vec3(0.86*(c-0.5),0.0,0.72*(b-0.5));
    vec3 start = root;
    vec3 end = base;
    float r = plant.w;
    float r0 = r*1.76;
    float r1 = r;
    if (s==1) {
        start = base;
        end = elbow;
        r0 = r;
        r1 = r*0.813;
    } else if (s==2) {
        start = elbow;
        end = fork;
        r0 = r*0.82;
        r1 = r*0.54;
    } else if (s==3) {
        start = fork;
        end = head;
        r0 = r*0.55;
        r1 = r*0.16;
    } else if (s>=4 && s<8 && rank==0) {
        float rot = 1.571*float(s)+6.28*c;
        start = mix(root,base,0.553+0.093*cos(rot));
        end = root+vec3(0.492*cos(rot),0.13+0.083*sin(rot),0.463*sin(rot));
        r0 = r*0.44;
        r1 = r*0.161;
    } else if (s>=4) {
        int branch = (s-8)/3;
        int depth = s%3;
        if (rank==0) { depth = (s-8)%3; }
        else { branch = s-4; depth = 0; }
        float f = float(branch);
        seed += vec2(7.37*f,5.73*f);
        float j = hash21(cellOf(seed+vec2(1.36)));
        float k = hash21(cellOf(seed+vec2(7.38)));
        float angle = 2.39996*f+5.67*a;
        vec3 v = vec3(cos(angle),0.558+0.598*j,sin(angle));
        start = mix(elbow,fork,(f+k)*0.15);
        if (rank==0 && branch>=6) { start = mix(fork,head,0.28+0.52*k); }
        vec3 knee = start+v*(0.73+0.83*k);
        if (rank!=0) { knee += vec3(0.0,0.16,0.0); }
        end = knee;
        r0 = r*(0.198+0.174*j);
        r1 = r0*0.49;
        if (depth>0) {
            float yaw = angle+(float(depth)-1.52)*(0.37+1.17*j);
            start = knee;
            float slope = v.y*0.61+0.47*(k-0.52)-0.46*float(depth-1);
            end = start+vec3(cos(yaw),slope,sin(yaw))*(0.69+0.33*j);
            r0 = r1;
            r1 = r0*0.21;
        }
    }
    if (int(pixel.y)%2==0) { return vec4(start,r0); }
    return vec4(end,r1);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
