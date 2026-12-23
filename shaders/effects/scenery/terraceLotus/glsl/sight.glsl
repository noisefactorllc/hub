#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float glide;
uniform float altitude;
uniform float sunrise;
uniform float mist;
uniform float ripples;
uniform float foliage;
uniform float clouds;
uniform float shimmer;
uniform sampler2D landTex;
uniform sampler2D ridgeTex;
uniform sampler2D rangeTex;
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

float aperture;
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

vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float season() { return 6.28318530718*fract(time); }

vec3 camera() {
    float t = season();
    return vec3(3.71*(glide-0.5)+0.27*sin(t),7.231+1.97*(altitude-0.5)+0.107*cos(t),0.0);
}
vec3 station() {
    if (!rigChanged()) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),10.0);
}

vec3 viewRay(vec2 uv) {
    float mobile = 1.0-smoothstep(0.571,1.57,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/max(min(resolution.y,resolution.x*1.21),resolution.x*0.513);
    vec2 yz = turn(vec2(film.y,0.981-0.119*mobile),0.221+0.173*(altitude-0.5)+0.061*mobile);
    vec2 xz = turn(vec2(film.x,yz.y),0.174*(glide-0.5)-0.037*mobile);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
vec3 gaze(vec2 uv) {
    if (!rigChanged()) { return viewRay(uv); }
    vec3 local = viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5));
    return rigDirection(local,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
// The length unit of a section is forward depth in the shot and
// horizontal distance as the view opens to a full circle.
vec3 section(vec3 ray) {
    if (!rigChanged()) { return vec3(ray.xy/ray.z,1.0); }
    float lengthXZ = max(0.00001,length(ray.xz));
    return ray/mix(max(ray.z,0.001),lengthXZ,aperture);
}
// Keep the terraces resolved over a larger area as the eye climbs.
float horizonScale(float height) {
    return mix(1.0,max(1.0,(height-4.33)*0.25),aperture);
}
float azimuth(vec2 u) {
    if (dot(u,u)<0.00000001) { return 0.0; }
    return atan(u.x,u.y);
}


// The original tangent grid opens into a ring. Its inverse uses
// the same angular scale, including during the first camera motion.
vec2 chart(float blend) {
    float k = mix(639.0*(1.497/638.0),0.001,blend);
    float span = mix(0.9825925533,3.141592654,blend);
    return vec2(k,span/atan(k,1.0));
}
float terrace() { return 0.147; }

float columnOf(vec3 d) {
    float f = aperture;
    if (f==0.0) { return clamp(639.5+d.x*(638.0/1.497),0.0,1278.999); }
    vec2 c = chart(f);
    float phi = clamp(azimuth(d.xz)/c.y,-1.49,1.49);
    return clamp(639.5+tan(phi)*(639.0/c.x),0.0,1278.999);
}
float spacing(float column) {
    float f = aperture;
    if (f==0.0) { return 638.0/1.497; }
    vec2 c = chart(f);
    float w = (column-639.5)*(c.x/639.0);
    float inv = (1.0+w*w)*(639.0/c.x)/c.y;
    return mix(638.0/1.497,inv,f);
}
vec4 profile(int i,float f,int row,float density) {
    vec3 a = texelFetch(landTex,ivec2(i,row),0).xyz;
    vec3 b = texelFetch(landTex,ivec2(i+1,row),0).xyz;
    return vec4(mix(a.xy,b.xy,f),(b.x-a.x)*density/max(a.y,0.09),mix(a.z,b.z,f));
}
// In each interval g is affine in z. Clip against the water level and
// the raised outer edge separately. Crossing a boundary under the cap
// gives the vertical face, even if it is thinner than a texel.
vec4 cutStep(vec4 a,vec4 b,float angle,float h,float slope,float lower,float finish) {
    float y = h+slope*a.y;
    float dy = slope*(b.y-a.y);
    float reach = (lower-a.y)/(b.y-a.y);
    float lo = max(0.0,reach);
    float best = min(1.0,(finish-a.y)/(b.y-a.y));
    float dg = b.x-a.x;
    float gx = (a.z+b.z)*0.5;
    float gz = dg/(b.y-a.y)-gx*angle;
    float tufts = a.w+b.w;
    float width = clamp((0.027+0.034*tufts)*length(vec2(gx,gz)),0.0121,0.287);
    float rim = 0.081+0.047*tufts;
    float init = floor(a.x+dg*lo);
    float last = floor(b.x);
    float side = 2.0*step(0.0,dg)-1.0;
    float inv = side/max(abs(dg),0.000001);
    vec4 hit = vec4(finish,0.0,0.0,0.0);
    int count = int(abs(last-init))+1;
    for (int j = 0; j<count; j++) {
        float lev = init+side*float(j);
        float wall = (lev-a.x)*inv;
        float nextWall = wall+inv;
        float crest = wall+width*inv;
        float start = max(lo,min(wall,nextWall));
        float stop = min(best,max(wall,nextWall));
        if (start>=best) { break; }
        if (stop<start) { continue; }
        float drop = max(0.0000001,-dy);
        float crossAt = max(start,(y-lev)/drop);
        if (crossAt<=stop && y+dy*crossAt<=lev+0.00003) {
            float kind = 0.0;
            if (y+dy*crossAt<lev-0.0001) { kind = 2.0; }
            hit = vec4(mix(a.y,b.y,crossAt),kind,a.x+crossAt*dg-lev-width,lev);
            best = crossAt;
        }
        float r = max(max(lo,min(wall,crest)),(y-lev-rim)/drop);
        if (r<=min(best,max(wall,crest)) && y+dy*r<=lev+rim+0.00003) {
            float kind = 1.0;
            if (y+dy*r<lev+rim-0.0001) { kind = 2.0; }
            hit = vec4(mix(a.y,b.y,r),kind,a.x+r*dg-lev,lev);
            best = r;
        }
    }
    return hit;
}

vec4 traceSection(vec3 path,float height,float slope,float lower,float finish) {
    float column = columnOf(path);
    float density = spacing(column);
    float angle = path.x*(1.0-aperture);
    int i = int(column);
    float f = fract(column);
    float h = height/terrace();
    float v = slope/terrace();
    int begin = 3+max(0,int(log2(lower/2.93)*1.5-0.0001));
    if (lower<2.93) { begin = 0; }
    for (int group = begin; group<15; group++) {
        vec4 big = texelFetch(rangeTex,ivec2(i,group),0);
        float endZ = big.z*1.58741;
        if (group<3) { endZ = big.z*2.5199; }
        if (group==0) { endZ = 0.462; }
        if (endZ<lower) { continue; }
        if (v+min(0.0,h/max(big.z,lower))>big.w) { break; }
        if (big.z>finish) { break; }
        float top = mix(big.x,big.y,f);
        if (top+0.251<h+min(v*max(lower,big.z),v*endZ)) { continue; }
        for (int j = 0; j<8; j++) {
            int row = group*8+j;
            vec4 box = texelFetch(ridgeTex,ivec2(i,row),0);
            if (box.w<lower || box.z>finish) { continue; }
            float high = mix(box.x,box.y,f);
            if (high+0.251<h+min(v*max(lower,box.z),v*box.w)) { continue; }
            vec4 a = profile(i,f,row*8,density);
            for (int k = 1; k<=8; k++) {
                vec4 b = profile(i,f,row*8+k,density);
                if (b.y>=lower && a.y<finish && floor(max(a.x,b.x))+0.176>=h+min(v*a.y,v*b.y)) {
                    vec4 hit = cutStep(a,b,angle,h,v,lower,finish);
                    if (hit.x<finish) { return hit; }
                }
                a = b;
            }
        }
    }
    return vec4(finish,-1.0,0.0,0.0);
}
float reflectedGrade(vec3 p,vec2 bearing) {
    vec2 wind = vec2(cos(season()),sin(season()));
    float grad = noise2(p.xz*vec2(11.71,39.331)-wind*0.271)-0.5;
    float rip = (0.013+0.023*ripples)/(1.0+mix(p.z,length(p.xz-station().xz),aperture)*0.081);
    return max(0.0001,-bearing.y+rip*grad);
}
// Store the two geometric depths at output resolution. A water hit
// encodes shore distance in z. On the bank z is the level index.
vec4 draw(vec2 pixel) {
    aperture = leaving();
    vec3 eye = station();
    vec3 ray = gaze(pixel/resolution);
    vec3 dir = section(ray);
    vec2 b = dir.xy;
    float lower = mix(2.93,0.00001,aperture);
    vec4 hit = traceSection(dir,eye.y,b.y,lower,729.0);
    float across = 387.0;
    float aux = hit.w;
    if (hit.y==0.0) {
        aux = hit.z;
        if (hit.x<31.0*horizonScale(eye.y)) {
            vec3 p = eye+dir*hit.x;
            float up = reflectedGrade(p,b);
            float origin = terrace()*hit.w-hit.x*up;
            across = traceSection(dir,origin,up,hit.x+max(0.0017,hit.x*0.00007),387.0).x;
        }
    }
    return vec4(hit.x,hit.y,aux,across);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
