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
uniform float traffic;
uniform float wave;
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
    float t = 6.28318530718*fract(time);
    return vec3(0.79*(travel-0.5),1.32+0.32*altitude+0.071*wave*sin(5.0*t),0.71*(approach-0.5));
}
// Harbour sheds below the old masonry warehouses. Heights are relative to the paving.
vec4 wharfHouse(float k) {
    if (k < 6.0) {
        return vec4(-8.0-0.47*sin(2.1*k),-6.95-6.43*k,2.66,3.31+0.36*cos(k*2.49));
    }
    float z = 1.8-8.7*(k-6.0);
    if (k > 10.5) { z = 24.9+8.7*(k-11.0); }
    return vec4(-18.21-0.91*sin(k*3.6),z,3.66,6.7+2.51*cos(1.86*k));
}

float quayFloor(vec2 xz) {
    vec2 offset = xz-vec2(-2.11,3.42);
    vec2 q = vec2(dot(offset,vec2(0.773643,0.633622)),dot(offset,vec2(-0.633622,0.773643)));
    float level = 0.0;
    if (q.x < -0.7 && q.x > -27.0) {
        for (int j = 0; j < 13; j++) {
            vec4 shed = wharfHouse(float(j));
            float halfZ = 4.1;
            if (j < 6) { halfZ = 3.08; }
            vec2 gap = max(vec2(0.0),abs(q-shed.xy)-vec2(shed.z,halfZ));
            level = max(level,(1.1+shed.w)*(1.0-smoothstep(0.0,3.9,length(gap))));
        }
        float toe = min(length(xz-vec2(-10.775,6.742)),length(xz-vec2(-13.054,10.435)));
        level = max(level,3.95*(1.0-smoothstep(0.95,2.07,toe)));
    }
    if (abs(q.x) < 1.55) {
        float j = clamp(round((-q.y-6.58)/5.23),0.0,5.0);
        float s = clamp(round((q.y-9.12)/5.23),0.0,2.0);
        float lamp = min(abs(q.y+6.58+5.23*j),abs(q.y-9.12-5.23*s));
        level = max(level,3.52*(1.0-smoothstep(0.18,1.55,length(vec2(q.x,lamp)))));
    }
    return level;
}

// The camera floats above the quay. Out in the crossing, leave room
// for the masts to travel under the lens throughout their route.
vec3 camera() {
    vec3 anchor = authoredEye();
    if (!rigChanged()) { return anchor; }
    vec3 p = rigOrigin(anchor,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),11.0);
    vec2 crawl = p.xz-anchor.xz;
    float run = length(crawl);
    float reach = max(0.0,run-22.0);
    vec2 offset = crawl*((run-reach+reach/(1.0+reach*0.048))/max(0.000001,run));
    vec2 berthPos = anchor.xz+offset;
    // Ease around the near end of the truss and the first plane tree.
    berthPos.x += 2.58*(1.0-smoothstep(0.91,4.65,length(berthPos-vec2(-10.54,12.49))));
    float above = max(p.y-anchor.y,0.0);
    float below = min(p.y-anchor.y,0.0);
    float pad = smoothstep(-0.15,0.56,dot(berthPos,vec2(0.773643,0.633622))-0.967);
    float drop = max(0.058,anchor.y-mix(1.205,0.57,pad));
    float clearance = 2.61*smoothstep(6.0,13.0,berthPos.y)*(1.0-smoothstep(11.0,16.0,abs(berthPos.x)));
    float y = anchor.y+below/(1.0-below/drop)+above/sqrt(1.0+above*above/544.0);
    float ground = quayFloor(berthPos);
    float altitudeY = y+clearance*(1.0-smoothstep(0.0,4.1,above));
    return vec3(berthPos.x,max(ground,altitudeY),berthPos.y);
}

float portMotion() {
    if (!rigChanged()) { return 0.0; }
    vec3 moveBy = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),11.0);
    float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float bank = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,length(moveBy)/1.7+max(tilt,bank)*1.82+abs(rigFov()-1.0));
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    float t = 6.28318530718*fract(time);
    film = turn(film,wave*(0.014*sin(3.0*t)+0.007*cos(7.0*t)));
    vec2 yz = turn(vec2(film.y,0.879),-(0.109+0.012*wave*cos(5.0*t)));
    vec2 xz = turn(vec2(film.x,yz.y),0.113*(travel-0.5)-0.031);
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Follow individual droplets through the sun shafts. Moving the lattice
// with the gust keeps the same droplet in view through the whole loop.
vec3 spindrift(vec3 eye, vec3 ray, float depth, float t) {
    vec3 flow = vec3(1.3*sin(t),0.56*cos(t*2.0),0.47*sin(t+0.19));
    vec3 pos = (eye-flow)/0.97;
    vec3 cell = floor(pos);
    vec3 axis = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    vec3 stride = vec3(0.97)/max(abs(ray),vec3(0.000001));
    vec3 nextT = (vec3(0.5)+axis*(vec3(0.5)-fract(pos)))*stride;
    float energy = 0.0;
    float span = min(16.0,depth);
    for (int j = 0; j<32; j++) {
        vec2 key = cell.xy+cell.z*vec2(113.0,223.0);
        float id = hashCell(ivec2(key));
        vec3 seed = vec3(id,hashCell(ivec2(key+vec2(3.0,27.0))),hashCell(ivec2(key+vec2(47.0,52.0))));
        vec3 center = cell+vec3(0.5)+0.53*(seed-vec3(0.5));
        center -= vec3(sin(t*2.0+id*42.0),cos(t+id*75.0),sin(t+id*31.0))*0.078;
        vec3 delta = center-pos;
        float along = dot(delta,ray);
        float dist = along*0.97;
        if (dist>0.25 && dist<span) {
            float r = length(delta-along*ray);
            if (r<0.148) {
                float blur = 0.0024*abs(dist-6.0*focus-1.2);
                float rad = (0.0019+0.0031*id+0.44*blur+dist*0.00074)/0.97;
                float a = sq(r/rad);
                float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,span-dist);
                energy += (exp(-a)+0.058*exp(-0.14*a))*(1.0-smoothstep(0.092,0.148,r))*fade*shine/(1.0+blur*82.0);
            }
        }
        float hop = min(nextT.x,min(nextT.y,nextT.z));
        if (hop>=span) { break; }
        vec3 advance = step(nextT,vec3(hop));
        cell += advance*axis;
        nextT += advance*stride;
    }
    return vec3(2.63,1.89773,0.5982)*energy*0.47;
}

vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.56+0.04*z;
        vec2 flow = (p-(vec2(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.53;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.0024*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(2.63,1.89773,0.5982)*(exp(-r)+0.058*exp(-0.14*r))*(1.0-smoothstep(0.092,0.148,length(delta)))*fade*shine/(1.0+blur*82.0);
    }
    float moved = portMotion();
    if (moved>0.0) { light = mix(light,spindrift(eye,ray,depth,t),moved); }
    return light*motes*0.064;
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
    radiance += halo*0.05;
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
