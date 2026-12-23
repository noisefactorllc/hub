#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float gust;
uniform float furl;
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

bool moved;
float viewShift;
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

const float TAU = 6.28318530718;
float bell(float x) { return exp(-x*x); }
vec3 sun() { return normalize(vec3(0.136,0.135,1.0)); }

vec2 quadrant(vec2 p, float sector) {
    if (sector==1.0) { return vec2(p.y,-p.x); }
    if (sector==2.0) { return -p; }
    if (sector==3.0) { return vec2(-p.y,p.x); }
    return p;
}
float heightAt(vec2 p) {
    float h = noise2(0.419*p)*0.14+0.04*noise2(p*2.1);
    float range = smoothstep(3.0,14.0,p.y);
    float rolling = 0.45*sin(p.x*0.33+p.y*0.43)+0.21*sin(p.x*0.738-p.y*0.17);
    return h+0.024*p.x-0.043*p.y+range*rolling;
}
// Each plant owns a quadratic raceme, curved translucent wings and a
// knotted seed head. Both the low sun and camera use this same pose.
vec4 draw(vec2 pixel) {
    moved = rigChanged();
    viewShift = leaving();
    float t = TAU*fract(time);
    float g = floor(pixel.y/9.0);
    float j = floor(pixel.y)-g*9.0;
    float sector = floor(g/28.0);
    g -= sector*28.0;
    if (sector>0.0 && (viewShift<=0.0 || g<0.5)) { return vec4(0.0); }
    float seed = hashCell(ivec2(vec2(g,17.0)));
    float a = hashCell(ivec2(vec2(g,j)));
    float b = hashCell(ivec2(vec2(g,j+23.0)));
    float c = hashCell(ivec2(vec2(g,j+45.0)));
    float z = 3.61+(g-3.0)*0.558;
    float x = (seed-0.5)*z*1.83;
    float h = 1.06+0.886*hashCell(ivec2(vec2(g,31.0)));
    float size = 0.281+0.197*hashCell(ivec2(vec2(g,13.0)));
    float lean = -0.21+0.41*hashCell(ivec2(vec2(g,91.0)));
    float tilt = (seed-0.47)*1.93;
    if (g == 0.0) {
        x = 0.739;
        z = 1.63;
        h = 1.318;
        size = 0.866;
        lean = -0.267;
        tilt = -0.399;
    }
    if (g == 1.0) {
        x = -0.617;
        z = 1.45;
        h = 0.955;
        size = 0.442;
        lean = 0.142;
        tilt = 0.556;
    }
    if (g == 2.0) {
        x = -1.731;
        z = 2.79;
        h = 1.402;
        size = 0.398;
        lean = -0.183;
    }
    if (g == 3.0) {
        x = -1.81;
        z = 4.52;
        h = 1.537;
        tilt = -0.31;
    }
    if (g == 4.0) { x = 0.063; z = 3.01; h = 1.102; size = 0.292; tilt = -0.65; }
    if (g == 5.0) { x = -3.91; z = 5.09; h = 2.873; size = 0.472; tilt = 0.126; lean = 0.214; }
    if (g == 6.0) { x = 2.474; z = 4.36; h = 2.762; size = 0.448; tilt = 1.033; }
    if (g == 7.0) { x = -1.339; z = 2.54; h = 1.78; size = 0.282; tilt = -0.017; lean = 0.248; }
    if (g == 8.0) { x = -1.463; z = 1.61; h = 0.926; size = 0.461; tilt = 0.336; }
    if (g == 9.0) { x = 0.93; z = 2.97; h = 1.31; size = 0.344; tilt = 1.02; }
    if (g == 10.0) { x = 0.917; z = 2.0; h = 0.904; size = 0.268; tilt = -0.92; }
    if (g >= 11.0 && g < 23.0) {
        z = 2.83+5.12*sq(hashCell(ivec2(vec2(g,912.0))));
        x = (0.366*(floor((g-11.0)/3.0)-1.5)+0.388*(seed-0.5))*z;
        h = 0.89+0.792*hashCell(ivec2(vec2(g,37.0)));
        size = 0.221+0.167*seed;
        tilt = -1.79+3.04*hashCell(ivec2(vec2(g,94.0)));
    }
    if (g >= 23.0) {
        z = 3.35+(g-23.0)*0.78;
        x = (0.263*(g-25.0)+0.44*(seed-0.5))*z;
        h = 1.103+0.326*hashCell(ivec2(vec2(g,721.0)));
        size = 0.28+0.19*seed;
        tilt = 1.42*seed-0.97;
    }
    if (g == 21.0) { x = -0.162; z = 2.27; h = 1.245; size = 0.214; tilt = 1.24; }
    if (g == 22.0) { x = 0.333; z = 2.92; h = 1.36; size = 0.282; tilt = 0.514; }
    if (g == 13.0) { h *= 0.74; }
    if (sector>0.0) {
        vec2 place = quadrant(vec2(x,z),sector);
        x = place.x;
        z = place.y;
        h *= (0.84+0.19*seed)*max(0.0001,viewShift);
        size *= (0.76+0.29*b)*max(0.0001,viewShift);
        tilt += 0.31*sin(g*3.7+sector);
    }
    float sweep = 0.086+0.179*gust*sin(t*2.0+0.478*z+1.32*x)+0.053*cos(t+z);
    float fall = lean+sweep;
    vec3 root = vec3(x,heightAt(vec2(x,z))-0.021,z);
    vec3 bend = root+vec3(-0.52*lean+0.39*sweep,0.582,0.039)*h;
    vec3 head = root+vec3(fall,1.0-0.33*sq(fall),0.084*sin(6.0*seed+t))*h;
    float radius = 0.0051+size*0.018;
    if (j < 0.5) {
        if (pixel.x < 1.0) { return vec4(root,2.0); }
        if (pixel.x < 2.0) { return vec4(bend,radius); }
        if (pixel.x < 3.0) { return vec4(head,radius*0.68); }
        return vec4(0.0);
    }
    vec3 stem = normalize(head-bend);
    vec3 origin = head;
    vec3 axis = stem;
    float yaw = seed-0.41;
    float key = a;
    float scale = 0.057*size;
    vec3 extent = vec3(0.574,0.862,0.704)*scale;
    if (j < 4.5) {
        float hand = 4.0*fract(j*0.5)-1.0;
        float rear = step(2.5,j);
        float angle = 0.439+0.608*furl+0.145*a+0.087*sin(t*3.0+g+j);
        angle += rear*0.277;
        float fan = hand*angle+tilt+0.397*fall;
        axis = normalize(vec3(sin(fan),cos(fan),-0.081+0.482*rear+0.238*(c-0.5)));
        yaw = -0.453*hand+(seed-0.43)*1.42-0.19*sin(t+g)+0.348*rear;
        if (g == 5.0 || g == 6.0) { yaw *= 0.213; }
        if (g >= 11.0) { yaw += 1.19*(hashCell(ivec2(vec2(g,57.0)))-0.5); }
        if (g == 5.0 || g == 7.0) { yaw += 0.57-0.579*hand; }
        if (g == 1.0) { yaw *= -0.399; }
        float span = size*(0.926+0.208*a)*(1.0-0.262*rear);
        if (g < 0.5 && hand < 0.0) { span *= 0.856; }
        extent = vec3(span*(0.292+0.094*b),span*0.5,span*(0.058+0.047*c));
        origin = head+axis*extent.y;
    } else {
        key = 1.5;
        float phi = j*2.399963+seed;
        vec3 lateral = vec3(cos(phi),0.0,sin(phi));
        axis = normalize(stem+0.84*lateral);
        origin = head+scale*(0.392*lateral+(j-6.86)*0.415*stem);
        extent *= 0.59+0.37*a;
    }
    vec3 right = normalize(cross(axis,vec3(sin(yaw),0.0,cos(yaw))));
    vec3 front = cross(right,axis);
    if (pixel.x < 1.0) { return vec4(origin,key); }
    if (pixel.x < 2.0) { return vec4(right,extent.x); }
    if (pixel.x < 3.0) { return vec4(axis,extent.y); }
    return vec4(front,extent.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
