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
uniform sampler2D sightTex;
uniform sampler2D canopyTex;
uniform sampler2D riceTex;
in vec2 v_texCoord;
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

float sat(float a) { return clamp(a,0.0,1.0); }

vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float season() { return 6.28318530718*fract(time); }
float bell(float a) { return exp(-a*a); }
float hills(vec2 q) {
    float a = noise2(q);
    vec2 v = vec2(q.x*1.623+q.y*1.217,q.x*1.217-q.y*1.623);
    float b = noise2(v+vec2(7.1,11.9));
    float c = noise2(q*4.139+vec2(3.81,2.93));
    float d = noise2(v*4.133+vec2(17.73,3.71));
    return 0.521*a+0.271*b+0.139*c+0.069*d;
}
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

vec3 sunriseDir() {
    return normalize(vec3(-0.226+0.017*cos(season()),0.031+0.057*sunrise,1.0));
}

// The original tangent grid opens into a ring. Its inverse uses
// the same angular scale, including during the first camera motion.
vec2 chart(float blend) {
    float k = mix(639.0*(1.497/638.0),0.001,blend);
    float span = mix(0.9825925533,3.141592654,blend);
    return vec2(k,span/atan(k,1.0));
}
float terrace() { return 0.147; }
float fold(float z) {
    if (z>=2.4) { return z; }
    float back = abs(z);
    if (back<2.4) { back = 1.2+back*back/4.8; }
    return mix(z,back,aperture);
}
float orchard(vec2 p) {
    vec2 bank = vec2(p.x,fold(p.y));
    float shoulder = length((bank-vec2(-8.189,9.359))*vec2(0.269,0.371));
    float divide = length((bank-vec2(-4.511,15.931))*vec2(0.531,0.401));
    float ridge = length((bank-vec2(10.119,14.171))*vec2(0.351,0.459));
    float c = min(shoulder,min(divide,ridge));
    float forest = abs(bank.y-53.27-3.37*sin(0.371*p.x))*0.379;
    forest = min(forest,abs(bank.y-34.11-0.17*p.x)*0.419);
    float v = noise2(p*1.81)-0.5;
    return 1.0-smoothstep(0.911,1.037,min(c,forest)+0.219*v);
}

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

float reflectedGrade(vec3 p,vec2 bearing) {
    vec2 wind = vec2(cos(season()),sin(season()));
    float grad = noise2(p.xz*vec2(11.71,39.331)-wind*0.271)-0.5;
    float rip = (0.013+0.023*ripples)/(1.0+mix(p.z,length(p.xz-station().xz),aperture)*0.081);
    return max(0.0001,-bearing.y+rip*grad);
}
vec3 morning(vec3 ray) {
    vec3 sun = sunriseDir();
    float t = season();
    float y = max(0.0,ray.y);
    float v = sat(dot(ray,sun));
    float heat = 0.47+0.71*sunrise;
    vec3 rose = mix(vec3(0.319,0.311,0.313),vec3(0.939,0.371,0.139)*heat,pow(v,13.0));
    vec3 sky = mix(rose,vec3(0.139,0.137,0.251),smoothstep(0.053,0.489,y));
    vec2 p = ray.xz/(0.117+y);
    p += vec2(0.113*sin(t),0.189*cos(t));
    float a = hills(p*vec2(0.913,1.791));
    float b = hills(p*vec2(3.37,5.631)+0.537*vec2(a));
    float cover = smoothstep(0.497,0.623,a*0.693+b*0.307+0.091*(clouds-0.6))*smoothstep(0.033,0.213,y);
    vec3 vapor = mix(vec3(0.061,0.041,0.071),vec3(0.493,0.211,0.139),pow(v,11.0));
    sky = mix(sky,vapor*(1.53-b),cover*0.811);
    sky += vec3(0.583,0.341,0.169)*pow(v,97.0)*(1.0-cover*0.81);
    sky += vec3(9.71,4.31,1.31)*exp(-max(0.0,1.0-v)*37391.0);
    return sky;
}
vec3 tint(vec3 c,vec3 ray,float z) {
    float v = sat(dot(ray,sunriseDir()));
    float veil = 1.0-exp(-z*(0.00317+0.00467*mist));
    vec3 haze = mix(vec3(0.117,0.157,0.241),vec3(0.273,0.173,0.171),pow(v,13.0));
    return mix(c,haze,veil)+vec3(0.23,0.071,0.021)*pow(v,427.0)*veil;
}
// The humidity field moves in world space. Integrate up to the nearest
// solid, weighting the last slice by the length actually in view.
vec3 valley(vec3 color,vec3 eye,vec3 ray,float depth) {
    if (depth<20.1 || ray.y>0.073 || ray.y< -0.391) { return color; }
    vec2 bearing = section(ray).xy;
    float column = columnOf(section(ray));
    int ix = int(column);
    float path = 0.0;
    float light = 0.0;
    float t = season();
    float trans = 1.0;
    for (int j = 0; j<12; j++) {
        int row = 470+17*j;
        vec4 a = texelFetch(landTex,ivec2(ix,row),0);
        vec4 b = texelFetch(landTex,ivec2(ix+1,row),0);
        vec4 h = mix(a,b,fract(column));
        float z = h.y;
        float part = sat(0.5+(depth-z)/(0.123*z));
        if (part<=0.0) { break; }
        vec2 p = eye.xy+bearing*z;
        float g = p.x-0.117*z;
        float height = 3.613-0.067*z+0.049*abs(g)+0.431*sin(0.211*g-0.171*z);
        height += 1.713*(h.w-0.5);
        float thin = mix(0.141,0.939,h.w);
        vec2 curl = vec2(p.x*0.917+0.571*sin(t),p.y*2.911+0.119*z+cos(t));
        if (abs(p.y-height)>thin*2.71+0.211) { continue; }
        float tuft = noise2(curl+vec2(h.w*2.31));
        float dy = (p.y-height+0.411*(tuft-0.5))/thin;
        float amount = bell(dy)*part*smoothstep(0.417,0.741,h.w+0.31*(tuft-0.5));
        float ground = smoothstep(-0.139,1.19,p.y-h.x*terrace());
        float ribbon = bell((p.x+8.31+0.107*z)/7.17)+0.81*bell((p.x-0.431*z)/7.31);
        amount *= (0.037+1.11*ribbon)*(0.771+0.21*sin(0.311*z+0.571*g));
        float absorb = amount*(0.063+0.511*mist)*ground;
        path += trans*absorb;
        light += trans*absorb*sat(0.571+0.271*dy+0.511*(tuft-0.5));
        trans *= 1.0-absorb;
    }
    float forward = pow(sat(dot(ray,sunriseDir())),19.0);
    vec3 scatter = mix(vec3(0.17,0.167,0.207),vec3(0.581,0.331,0.209),forward);
    return color*trans+scatter*(0.63*path+light);
}
// Follow the dominant axis of the furrows. Each seed stays in
// the same world cell when the square of near plants moves.
vec3 bladeRow(vec3 col,vec3 eye,vec3 dir,vec4 hit,bool alongX) {
    float axis = dir.z;
    float stepSize = 0.063;
    float origin = 3.81;
    float offset = eye.z;
    if (alongX) { axis = dir.x; stepSize = 0.061; origin = 0.0305; offset = eye.x; }
    if (abs(axis)<0.00001 || hit.x>=14.97 || dir.y> -0.117) { return col; }
    float first = (offset+axis*hit.x-origin)/stepSize;
    int way = 1;
    if (axis<0.0) { way = -1; }
    int endRow = int(floor(first*float(way)))*way;
    float lod = 1.0-smoothstep(8.31,14.97,hit.x);
    vec2 shift = floor((eye.xz-vec2(0.0,3.81))/vec2(0.061,0.063))-vec2(0.0,256.0);
    vec3 outColor = col;
    for (int j = -2; j<6; j++) {
        if (j<0 && hit.y>0.5) { continue; }
        float row = float(endRow-j*way);
        float d = (origin+stepSize*row-offset)/axis;
        if (d<=0.0001) { continue; }
        vec3 p = eye+dir*d;
        float slot = (p.x-0.013*sin(row*31.713))/0.061+256.0;
        vec2 key = vec2(floor(slot),row);
        if (alongX) {
            slot = (p.z-3.81)/0.063+0.5;
            key = vec2(row+256.0,floor(slot));
        }
        vec2 cell = key-shift;
        if (min(cell.x,cell.y)<0.0 || max(cell.x,cell.y)>=512.0) { continue; }
        vec4 stalk = texelFetch(riceTex,ivec2(cell),0);
        if (stalk.y<0.001) { continue; }
        float y = p.y-stalk.x;
        float opacity = 1.0;
        if (j<0) { y = 2.0*hit.w*terrace()-p.y-stalk.x; opacity = 0.287; }
        float u = y/stalk.y;
        if (u<0.0 || u>=1.0) { continue; }
        float side = min(0.019,stalk.y*0.411)*u*(1.59-0.59*u);
        float bend = (fract(slot)-0.5)*0.061-stalk.z*u*u;
        float gap = min(abs(bend),abs(abs(bend)-side));
        float foot = max(0.001,mix(d,length(p-eye),aperture)*rigFov()/resolution.y);
        float radius = (0.0051+0.0041*stalk.w)*(1.0-u);
        float alpha = sat((radius-gap)/foot+0.5)*sat(2.0*radius/foot);
        alpha *= smoothstep(0.0,0.931,stalk.y/foot)*lod*opacity;
        if (key.y<0.0) { alpha *= aperture; }
        alpha *= 1.0-smoothstep(4.51,5.99,(first-row)*float(way));
        vec3 leaf = mix(vec3(0.009,0.013,0.003),vec3(0.279,0.233,0.071),u*stalk.w);
        outColor = mix(outColor,leaf,alpha);
    }
    return outColor;
}
vec3 sedges(vec3 col,vec3 eye,vec2 dir,vec4 hit) {
    vec3 outColor = col;
    if (hit.x>=14.97 || dir.y> -0.117) { return col; }
    float first = (hit.x-3.81)/0.063;
    int endRow = int(floor(first));
    float lod = 1.0-smoothstep(8.31,14.97,hit.x);
    for (int j = -2; j<6; j++) {
        int row = endRow-j;
        if (row<0 || row>=192 || (j<0 && hit.y>0.5)) { continue; }
        float z = 3.81+0.063*float(row);
        vec2 p = eye.xy+z*dir;
        float slot = (p.x-0.013*sin(float(row)*31.713))/0.061+256.0;
        int ix = int(floor(slot));
        if (ix<0 || ix>=512) { continue; }
        vec4 stalk = texelFetch(riceTex,ivec2(ix,row),0);
        if (stalk.y<0.001) { continue; }
        float y = p.y-stalk.x;
        float opacity = 1.0;
        if (j<0) {
            y = 2.0*hit.w*terrace()-p.y-stalk.x;
            opacity = 0.287;
        }
        float u = y/stalk.y;
        if (u<0.0 || u>=1.0) { continue; }
        float s = (fract(slot)-0.5)*0.061-stalk.z*u*u;
        float side = min(0.019,stalk.y*0.411)*u*(1.59-0.59*u);
        float d = min(abs(s),abs(abs(s)-side));
        float foot = max(0.001,z/resolution.y);
        float r = (0.0051+0.0041*stalk.w)*(1.0-u);
        float alpha = sat((r-d)/foot+0.5)*sat(2.0*r/foot);
        alpha *= smoothstep(0.0,0.931,stalk.y/foot)*lod*opacity;
        alpha *= 1.0-smoothstep(4.51,5.99,first-float(row));
        vec3 leaf = mix(vec3(0.009,0.013,0.003),vec3(0.279,0.233,0.071),u*stalk.w);
        outColor = mix(outColor,leaf,alpha);
    }
    return outColor;
}
vec3 paddies(vec3 eye,vec3 ray,vec2 bearing,vec4 hit,float across,vec4 tree) {
    vec3 dir = section(ray);
    vec3 p = eye+dir*hit.x;
    vec3 sun = sunriseDir();
    float z = hit.x;
    float rough = hills(p.xz*vec2(6.731,5.17));
    float foot = z/max(1.0,-ray.y*resolution.y);
    float blade = mix(noise2(p.xz*61.97+p.y*vec2(33.21,77.1)),0.5,smoothstep(0.011,0.071,foot));
    rough = mix(rough,0.5,smoothstep(0.07,0.41,foot));
    float green = sat(0.19+0.93*rough+0.731*(blade-0.5));
    vec3 moss = mix(vec3(0.007,0.006,0.003),vec3(0.089,0.081,0.031),green)*(0.551+0.801*foliage);
    if (hit.y>1.5) { moss *= vec3(0.611,0.431,0.461); }
    moss *= 0.469+0.831*blade;
    moss += vec3(0.009,0.006,0.006);
    float land = smoothstep(0.21,0.671,orchard(p.xz)+0.53*(blade-0.5));
    float knoll = length((p.xz-vec2(3.97,14.3))*vec2(0.87,1.19));
    float damp = noise2(p.xz*vec2(3.31,4.17)+vec2(p.y*19.0));
    if (hit.y>1.5) {
        float rim = smoothstep(0.81,1.19,p.y/terrace()-hit.w+0.437*damp);
        moss *= (0.63+0.791*damp);
        moss += vec3(0.037,0.051,0.011)*rim;
    }
    vec3 color = moss;
    if (hit.y<0.5 && z<31.0*horizonScale(eye.y) && land<0.997) {
        float t = season();
        vec2 wind = vec2(cos(t),sin(t));
        float wave = noise2(p.xz*7.713+wind*0.49)-0.5;
        float up = reflectedGrade(p,bearing);
        float rip = (0.013+0.023*ripples)/(1.0+z*0.081);
        vec3 refl = normalize(vec3(dir.x+rip*wave,up,dir.z));
        vec3 env = vec3(0.0);
        if (across<387.0) {
            float range = across-z;
            env = mix(vec3(0.041,0.031,0.023),tint(vec3(0.021,0.017,0.019),refl,range),smoothstep(0.0,3.1,range));
        }
        if (tree.w<0.0) {
            env = tint(tree.rgb,refl,max(0.0,-tree.w-z));
        } else if (across>=387.0) {
            env = morning(refl);
        }
        float f = 0.447+0.517*pow(sat(1.0+ray.y),3.17);
        float rim = 0.761+0.239*smoothstep(0.0,0.071,hit.z);
        vec3 silt = vec3(0.041,0.021,0.019)*(0.49+rough);
        vec3 water = mix(silt,env,f)*(0.753+0.33*shimmer);
        water = mix(water,vec3(0.051,0.057,0.061),0.033);
        water += vec3(0.007,0.006,0.004)*(0.73+0.5*rough);
        water *= mix(vec3(1.051,1.0,0.971),vec3(1.079,1.0,0.881),sat(-ray.y));
        float forward = pow(sat(dot(refl,sun)),13.0);
        float sunpath = bell((bearing.x+0.23)*3.71)*smoothstep(0.0,0.4,dir.z);
        water += vec3(0.497,0.289,0.109)*forward+vec3(0.239,0.127,0.067)*sunpath*smoothstep(6.9,14.3,z);
        float d = hit.w;
        float line = p.x+0.631*p.z+0.211*sin(1.317*p.z)+hashCell(ivec2(vec2(d,71.1)))*3.81;
        float div = abs(fract(line*0.219)-0.5)*4.566;
        float split = (1.0-smoothstep(0.039,0.039+0.91*foot,div))*step(0.17,hashCell(ivec2(vec2(d,47.1))))*(1.0-smoothstep(16.7,23.0,z));
        color = mix(moss*0.59,water,rim*(1.0-split));
    }
    if (z>17.0) {
        float v = hills(p.xz*vec2(0.307,0.291));
        float c = hills(p.xz*0.091);
        vec3 plants = mix(vec3(0.007,0.013,0.009),vec3(0.061,0.039,0.023),v);
        float column = min(1278.99,columnOf(dir));
        int i = int(column);
        float row = log2(z/2.93)*96.0;
        int j = min(int(row),767)+192;
        vec4 a = profile(i,fract(column),j,spacing(column));
        vec4 b = profile(i,fract(column),j+1,spacing(column));
        float slope = terrace()*(b.x-a.x)/(b.y-a.y);
        float descent = max(0.001,-bearing.y);
        float share = descent/(descent+max(0.0,slope));
        float track = pow(sat(dot(vec3(ray.x,-ray.y,ray.z),sun)),27.0);
        // The local slope projects each level onto a fraction of a
        // pixel in the distance. Average over its projected width.
        float slopeX = mix(a.z,b.z,fract(row))*terrace();
        float divisor = max(0.041,descent+slope);
        float projected = z/(resolution.y*terrace())*length(vec2(slopeX*descent,slope))/divisor;
        float value = mix(a.x,b.x,fract(row));
        float phase = value+(p.y/terrace()-value)*slope/divisor;
        float ratio = 0.51*share;
        float thin = max(0.09,projected*0.67);
        float wavelet = abs(fract(phase-0.259)-0.5);
        float strip = 1.0-smoothstep(0.5*ratio-thin,0.5*ratio+thin,wavelet);
        strip = mix(strip,ratio,smoothstep(0.123,0.511,projected));
        float gleam = 0.011+(0.091+0.067*v+0.157*track)*strip;
        vec3 avg = plants+vec3(1.0,0.641,0.41)*gleam;
        float rangeDepth = z/horizonScale(eye.y);
        float distant = max(smoothstep(0.13,0.46,projected),smoothstep(19.0,31.0,rangeDepth));
        color = mix(color,avg,distant);
        color = mix(color,plants,smoothstep(19.0,37.0,rangeDepth)*smoothstep(0.539,0.697,c));
        color = mix(color,plants,smoothstep(55.0,109.0,rangeDepth));
    }
    vec3 scrub = mix(vec3(0.004,0.009,0.003),vec3(0.061,0.057,0.013),rough*blade*2.0);
    if (hit.y>1.5) {
        float soil = noise2(vec2(p.x*21.71+p.z*31.71,p.y*63.1));
        scrub = mix(scrub,vec3(0.069,0.049,0.023)*(0.231+0.721*soil),0.79);
    }
    float lineZ = fold(p.z);
    float track = p.x+7.49-0.53*(lineZ-9.1)+0.351*sin(lineZ*1.97);
    float path = (1.0-smoothstep(0.097,0.179,abs(track)+0.047*blade))*(1.0-smoothstep(11.37,12.3,z));
    scrub = mix(scrub,vec3(0.099,0.063,0.031)*(0.571+0.819*rough),path);
    color = mix(color,scrub,land*(0.911+0.089*rough)*(1.0-0.63*smoothstep(24.1,39.7,z)));
    color *= 0.491+0.509*smoothstep(0.31,0.79,knoll);
    if (rigChanged()) {
        float steep = abs(dir.x)/max(0.0001,length(dir.xz));
        float acrossRows = smoothstep(0.64,0.79,steep)*aperture;
        vec3 cover = color;
        if (acrossRows<1.0) { cover = bladeRow(color,eye,dir,hit,false); }
        if (acrossRows>0.0) { cover = mix(cover,bladeRow(color,eye,dir,hit,true),acrossRows); }
        return tint(cover,ray,z);
    }
    return tint(sedges(color,eye,bearing,hit),ray,z);
}

vec4 draw(vec2 uv) {
    aperture = leaving();
    vec3 eye = station();
    vec3 ray = gaze(uv);
    vec2 bearing = section(ray).xy;
    vec4 data = texelFetch(sightTex,ivec2(uv*vec2(textureSize(sightTex,0))),0);
    vec4 hit = vec4(data.xyz,data.z);
    if (data.y==0.0) { hit.w = floor((eye.y+bearing.y*hit.x)/terrace()+0.5); }
    vec4 trees = texelFetch(canopyTex,ivec2(uv*vec2(textureSize(canopyTex,0))),0);
    if (trees.w>0.0) { return vec4(valley(tint(trees.rgb,ray,trees.w),eye,ray,trees.w),1.0); }
    if (hit.y<0.0) { return vec4(morning(ray),1.0); }
    return vec4(valley(paddies(eye,ray,bearing,hit,data.w,trees),eye,ray,hit.x),1.0);
}

void main() { fragColor = draw(v_texCoord); }
