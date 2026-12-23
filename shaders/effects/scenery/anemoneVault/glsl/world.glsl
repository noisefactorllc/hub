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
uniform float curl;
uniform float pulse;
uniform sampler2D landTex;
uniform sampler2D waveTex;
uniform sampler2D fluxTex;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D tilesTex;
uniform sampler2D solarTex;
uniform sampler2D cavityTex;
uniform sampler2D crestTex;
in vec2 v_texCoord;
out vec4 fragColor;

vec4 solarLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(solarTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(solarTex,a,0),texelFetch(solarTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(solarTex,a+ivec2(0,1),0),texelFetch(solarTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

vec4 landLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(landTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(landTex,a,0),texelFetch(landTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(landTex,a+ivec2(0,1),0),texelFetch(landTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

vec4 fluxLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(fluxTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(fluxTex,a,0),texelFetch(fluxTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(fluxTex,a+ivec2(0,1),0),texelFetch(fluxTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

vec4 waveLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(waveTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(waveTex,a,0),texelFetch(waveTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(waveTex,a+ivec2(0,1),0),texelFetch(waveTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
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

mat3 vaultAxes() {
    float t = 6.28318530718*fract(time);
    float pitch = -0.117+0.037*(approach-0.5);
    float yaw = 0.121+0.081*sin(t+0.352);
    float roll = 0.021*cos(2.0*t+0.21);
    vec3 forward = vec3(-sin(yaw)*cos(pitch),-sin(pitch),cos(yaw)*cos(pitch));
    vec3 right = vec3(cos(yaw),0.0,sin(yaw));
    vec3 up = cross(forward,right);
    return mat3(cos(roll)*right+sin(roll)*up,cos(roll)*up-sin(roll)*right,forward);
}

float rigBlend() {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float shift = 0.2*length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}
mat3 poolFrame() {
    // The reflection lookup and its inverse share this full rolled frame.
    mat3 a = vaultAxes();
    vec3 flip = vec3(1.0,-1.0,1.0);
    float w = rigBlend();
    vec3 front = normalize(mix(vec3(0.0,0.0,1.0),flip*rigDirection(a[2],a[0],a[1],a[2]),w));
    vec3 pole = mix(vec3(0.0,1.0,0.0),-flip*rigDirection(a[1],a[0],a[1],a[2]),w);
    vec3 right = normalize(cross(pole,front));
    return mat3(right,cross(front,right),front);
}
vec2 poolFilm() {
    vec2 size = resolution;
    vec2 halfSize = size/max(0.643*size.y,min(size.y,size.x*1.24));
    return mix(vec2(1.3,0.6935),halfSize*(0.5*rigFov()/0.939)+vec2(0.127),rigBlend());
}

vec3 camera() {
    float t = 6.28318530718*fract(time);
    vec3 eye = vec3(0.721*(travel-0.5)+0.13*cos(t),0.626+0.610*altitude+0.097*sin(2.0*t),1.71*(approach-0.5));
    if (rigChanged()) {
        mat3 axes = vaultAxes();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],1.85);
    }
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = 6.28318530718*fract(time);
    vec2 film = (uv-vec2(0.5))*resolution/max(0.643*resolution.y,min(resolution.y,resolution.x*1.24));
    if (rigChanged()) {
        mat3 axes = vaultAxes();
        vec3 rawRay = axes*vec3(film*rigFov(),0.939);
        return normalize(rigDirection(rawRay,axes[0],axes[1],axes[2]));
    }
    film = turn(film,0.021*cos(2.0*t+0.21));
    vec2 yz = turn(vec2(film.y,0.939),-0.117+0.037*(approach-0.5));
    vec2 xz = turn(vec2(film.x,yz.y),0.121+0.081*sin(t+0.352));
    return normalize(vec3(xz.x,yz.x,xz.y));
}

float bell(float x) { return exp(-x*x); }
float tau() { return 6.28318530718*fract(time); }
float driftX(float z) {
    return 0.269*z-0.86*sin(0.386*z)-0.387*cos(0.877*z-0.47)-0.162;
}
vec2 tunnel(vec3 p) { return vec2(p.x-driftX(p.z),1.367*(p.y-1.39)); }

// Pack the corner samples of every cell to interpolate with one lookup.
float cavityHeight(vec2 uv) {
    vec2 extent = vec2(textureSize(cavityTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    vec2 f = fract(p);
    vec4 c = texelFetch(cavityTex,ivec2(p),0);
    return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}

// Polar angle without a transcendental per march step. Place the
// angular cut under the buried floor so carved pockets stay continuous.
float bearing(vec2 p) {
    vec2 a = abs(p);
    float u = min(a.x,a.y)/max(0.0001,max(a.x,a.y));
    float w = u*u;
    float phi = u*(0.999866+w*(-0.330299+w*(0.180141+w*(-0.085133+w*0.020835))));
    if (a.y>a.x) { phi = 1.57079633-phi; }
    if (p.x<0.0) { phi = 3.14159265-phi; }
    return sign(p.y)*phi;
}
vec2 fieldUV(vec3 p) {
    vec2 m = tunnel(p);
    float phi = 1.57079633+bearing(vec2(m.y,-m.x));
    float reach = max(0.0,-p.z-1.16);
    float survey = p.z+reach*reach/(reach+0.38);
    survey += 0.71*reach*reach/(reach+0.94);
    return (vec2((phi+1.57079633)*81.48733086,166.0*sqrt(max(0.0,survey+1.63)))+vec2(1.0))/vec2(514.0,1154.0);
}
// The cylindrical atlas contracts to a point on the vault axis.
// Project the end wall face-on, blending heights before intersection.
vec2 vaultWallUV(vec3 p) {
    return vec2(0.567,0.474)+p.xy*vec2(0.041,0.032)+p.z*vec2(0.009,-0.008);
}

float vaultHeight(vec3 p) {
    if (p.z>=-4.13) { return cavityHeight(fieldUV(p)); }
    float h = cavityHeight(vaultWallUV(p));
    if (p.z<=-6.02) { return h; }
    return mix(h,cavityHeight(fieldUV(p)),smoothstep(-6.02,-4.13,p.z));
}

vec4 stone(vec3 p) {
    if (p.z>=-4.13) { return landLinear(fieldUV(p)); }
    vec4 rock = landLinear(vaultWallUV(p));
    if (p.z<=-6.02) { return rock; }
    return mix(rock,landLinear(fieldUV(p)),smoothstep(-6.02,-4.13,p.z));
}
float vaultRadius(vec2 v, float z) {
    if (z>=-4.1) { return length(v); }
    return length(vec3(v,(z+4.1)*0.74));
}
float hollow(vec3 p) {
    return vaultHeight(p)-vaultRadius(tunnel(p),p.z);
}
// The distance at which a ray enters the cave: over the pool, inside the rock
// face and before the far mouth. 0 for an eye in the cave, -1 for a miss.
float vaultEntry(vec3 eye, vec3 ray) {
    float d = 0.0;
    if (eye.y<0.0) {
        if (ray.y<0.0001) { return -1.0; }
        d = -eye.y/ray.y;
    }
    if (eye.z>32.3) {
        if (ray.z>-0.0001) { return -1.0; }
        d = max(d,(32.3-eye.z)/ray.z);
    }
    float a = d;
    for (int j = 0; j<48; j++) {
        vec3 p = eye+ray*d;
        if (p.y< -0.001 || p.z>32.301 || d>90.0) { return -1.0; }
        float h = 7.9-vaultRadius(tunnel(p),p.z);
        if (h>0.0) { h = hollow(p); }
        if (h>0.0) {
            for (int k = 0; k<4 && j>0; k++) {
                float mid = 0.5*(a+d);
                if (hollow(eye+ray*mid)>0.0) { d = mid; } else { a = mid; }
            }
            return d;
        }
        a = d;
        d += max(0.036+0.012*d,-h*0.512);
    }
    return -1.0;
}

float rockHit(vec3 eye, vec3 ray, float endDist) {
    float a = 0.18;
    if (eye.y<0.0) { a = max(a,-eye.y/max(ray.y,0.01)); }
    float d = a;
    for (int j = 0; j<71; j++) {
        if (j>=46 && eye.y<0.0) { break; }
        vec3 p = eye+ray*d;
        if (d>endDist || p.z>32.3) { break; }
        vec2 v = tunnel(p);
        float r = vaultRadius(v,p.z);
        float h = 3.506-r;
        if (r>1.731) { h = vaultHeight(p)-r; }
        if (h<0.0) {
            for (int k = 0; k<4; k++) {
                float mid = 0.5*(a+d);
                if (hollow(eye+ray*mid)>0.0) { a = mid; } else { d = mid; }
            }
            return d;
        }
        if (d>=endDist) { break; }
        a = d;
        d = min(endDist,d+min(1.91,max(0.036+0.012*d,h*0.512)));
    }
    return min(d,endDist);
}

// Compress grazing angles into the same rows used by the moving lamp grid.
float slopeOf(float row) {
    if (!rigChanged()) { return row/128.0-0.5; }
    float s = row/128.0-1.0;
    return s/(1.0-abs(s));
}
float rowOf(float slope) {
    if (!rigChanged()) { return (slope+0.5)*128.0; }
    return (slope/(1.0+abs(slope))+1.0)*128.0;
}
vec2 lampAxis(vec3 eye) {
    if (!rigChanged() || eye.z<4.5) { return vec2(0.0,1.0); }
    mat3 a = vaultAxes();
    return normalize(rigDirection(a[2],a[0],a[1],a[2]).xz+vec2(0.0,0.00001));
}
vec3 lampFrame(vec3 p, vec2 axis) {
    return vec3(p.x*axis.y-p.z*axis.x,p.y,p.x*axis.x+p.z*axis.y);
}

vec4 lights(vec3 eye, vec3 ray, float start, float depth, int side) {
    // Every pendant lies beyond the near end of the pool. The tile
    // grid is in world slopes from the moving eye, independent of roll.
    vec2 axis = lampAxis(eye);
    vec3 lane = lampFrame(ray,axis);
    if (lane.z<=0.00001) { return vec4(0.0,0.0,0.0,depth); }
    vec2 q = lane.xy/lane.z;
    int row = int(floor(rowOf(q.y)));
    int tile = int(clamp(floor(q.x*14.0+20.0),0.0,39.0));
    if (row<0 || row>=256) { return vec4(0.0,0.0,0.0,depth); }
    float offset = q.y-slopeOf(float(row)+0.5);
    row += side*256;
    float footprint = 1.528/min(resolution.y,1.24*resolution.x);
    if (side==1) { footprint = 0.00487; }
    float wide = 1.0;
    if (rigChanged()) { wide = mix(1.0,sqrt(1.0+q.x*q.x),rigBlend()); }
    footprint *= wide;
    vec3 lit = vec3(0.0);
    float t = tau();
    float closest = depth;
    for (int g = 0; g<5; g++) {
        if (g>=2 && axis.y==1.0 && 5.312+(float(g)*2.0-2.0)*3.42>eye.z+depth*ray.z+1.01) { break; }
        vec4 mask = texelFetch(tilesTex,ivec2(tile+40*g,row),0);
        if (dot(mask,vec4(1.0))<0.5) { continue; }
        for (int k = 0; k<4; k++) {
            uint bits = uint(mask[k]);
            for (int j = 0; j<24; j++) {
                if (bits==0u) { break; }
                uint first = bits & (~bits+1u);
                int id = g*96+k*24+int(floatBitsToUint(float(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                vec4 p = texelFetch(boundsTex,ivec2(id,row),0);
                float d = p.z/lane.z;
                if (d>depth+0.045 || d<start) { continue; }
                float dy = p.w+offset;
                float dx = (q.x-p.x-offset*p.y)/wide;
                float seed = hashCell(ivec2(vec2(float(id),31.0)));
                float height = dy*p.z;
                float thick = (0.0042+0.0054*seed)*(0.74+0.42*smoothstep(0.05,0.41,height))/p.z;
                float pitch = max(thick,footprint*0.584);
                float across = abs(dx)*inversesqrt(1.0+sq(p.y/wide));
                float fiber = across/pitch;
                float line = (bell(fiber)+0.126*bell(0.36*fiber))*sat(thick/pitch);
                float gate = smoothstep(-pitch,pitch,dy);
                vec4 bulb = texelFetch(poseTex,ivec2(64,id),0);
                vec3 relLamp = lampFrame(bulb.xyz-eye,axis);
                vec2 gap = q-relLamp.xy/relLamp.z;
                float size = (0.018+0.028*sq(bulb.w))/relLamp.z;
                float aa = max(footprint*0.72,size);
                gap.x *= (1.0+0.52*smoothstep(0.0,1.0,gap.y/aa))/wide;
                gap.y *= 0.834;
                float r2 = dot(gap,gap)/sq(aa);
                float flash = 0.432+1.012*pulse+0.31*cos(2.0*t+17.01*seed);
                float flame = (0.65+0.62*seed)*flash;
                float shine = (1.0-smoothstep(0.24,1.05,r2))*sat(size/aa);
                float glint = exp(-7.2*dot(gap/aa-vec2(-0.23,0.21),gap/aa-vec2(-0.23,0.21)));
                float ring = exp(-sq((r2-0.66)*4.9));
                float halo = exp(-0.191*r2)+0.155*exp(-0.047*r2);
                float along = 0.453+0.472*sq(sin(2.0*t-1.763*height+3.8*seed));
                vec3 tipLight = vec3(4.67,2.39,0.083)*shine+vec3(0.25,0.125,0.004)*halo*sat(size/aa);
                tipLight += (vec3(4.11,3.64,1.91)*glint+vec3(1.16,0.97,0.113)*ring)*sat(size/aa);
                vec3 sap = mix(vec3(0.99,0.539,0.003),vec3(0.746,0.857,0.003),smoothstep(0.0,1.021,height));
                float fade = exp(-0.049*(d-start))*(1.0-0.846*smoothstep(10.0,26.2,d-start))*smoothstep(-0.021,0.12,depth-d);
                lit += fade*flame*(tipLight+sap*line*gate*along);
                if (shine+line*gate>0.65) { closest = min(d,closest); }
            }
        }
    }
    return vec4(lit,closest);
}

vec3 stoneLight(vec3 p, vec3 ray, float d) {
    vec4 s = stone(p);
    float eps = 0.021+0.0038*d;
    vec3 e = vec3(eps,0.0,0.0);
    float h = hollow(p);
    vec3 n = normalize(vec3(hollow(p+e),hollow(p+e.yxy),hollow(p+e.yyx))-vec3(h)+vec3(0.00001));
    vec2 coord = fieldUV(p);
    if (p.z< -4.13) { coord = mix(vaultWallUV(p),coord,smoothstep(-6.02,-4.13,p.z)); }
    vec2 uv = vec2(22.91*coord.x+0.41*p.y,p.z+0.36*p.x-0.21*p.y);
    float pit = noise2(uv*16.31+vec2(4.31*s.y));
    float grains = fbm(uv*23.31+vec2(1.73*pit,2.12*s.y));
    float ore = smoothstep(0.33,0.639,s.y+0.31*(grains-0.41));
    float gap = smoothstep(0.49,0.792,0.537*pit+0.41*grains);
    vec3 clay = mix(vec3(0.167,0.122,0.082),vec3(0.295,0.329,0.287),ore);
    clay = mix(clay,vec3(0.042,0.11,0.089),0.82*s.w);
    clay *= 0.453+0.77*grains+0.416*s.z;
    float occ = 0.28+0.72*sat(hollow(p+n*0.287)*3.11);
    occ *= 1.0-0.571*gap;
    n = normalize(n+vec3(0.129*(grains-0.49),0.082*(gap-0.3),0.086*(pit-0.51)));
    vec3 wet = reflect(ray,n);
    float fres = 0.118+0.603*pow(1.0-sat(dot(n,-ray)),3.0);
    vec3 blue = normalize(vec3(0.41,0.46,1.0));
    float shine = pow(sat(dot(wet,blue)),17.0);
    vec3 col = vec3(0.059,0.096,0.093)*clay+vec3(0.218,0.418,0.445)*(clay*sat(dot(n,blue))+vec3(fres*shine));
    float zone = max(0.0,(p.z-5.312)/3.42);
    float lampZ = 5.312+3.42*(floor(zone)+smoothstep(0.33,0.67,fract(zone)));
    vec3 bulb = vec3(driftX(lampZ),2.63,lampZ);
    bulb.x = mix(-2.617,bulb.x,smoothstep(5.312,8.732,lampZ));
    vec3 sun = normalize(bulb-p+vec3(0.00001));
    float warm = sat(dot(sun,n));
    float hot = pow(sat(dot(wet,sun)),9.0+19.0*grains);
    float damp = 0.41+0.83*(1.0-smoothstep(0.15,0.86,p.y));
    float flux = (0.64+0.64*pulse)*3.74/(1.0+dot(bulb-p,bulb-p));
    col += vec3(0.861,0.727,0.273)*(clay*(0.07+0.70*warm)+vec3(0.89*hot*damp*fres))*flux;
    col += vec3(0.372,0.316,0.160)*sq(grains)*damp*(0.113+0.53*fres)*warm;
    float sidelight = bell((p.z-4.31)*0.471)*bell((p.x+3.21)*0.612);
    float luster = 0.11+1.47*sat(dot(n,normalize(vec3(0.827,0.631,0.391))));
    col += vec3(1.049,0.811,0.487)*sidelight*clay*luster*(0.47+1.11*fres);
    vec3 seep = vec3(0.105,0.396,0.448)*smoothstep(6.1,19.33,p.z);
    col += seep*(0.041+0.611*grains)*sat(dot(n,blue)+0.27)*damp;
    col *= 1.0-0.213*smoothstep(0.72,0.873,pit);
    float arch = 0.5+0.5*cos(1.85*p.z+1.3*p.y+3.2*s.z);
    float wash = bell((p.y-0.46)*1.94)*sat(0.37-dot(n,vec3(0.0,-0.66,0.34)));
    float edgeLight = sat(0.71*n.z+0.62*n.y)*arch;
    vec3 lime = vec3(0.52,0.543,0.329)*(0.57+0.47*grains);
    vec3 diffuse = lime*(0.035+0.51*edgeLight)*smoothstep(0.3,0.68,ore)*(0.2+0.8*arch);
    vec3 waterGlow = vec3(0.062,0.262,0.215)*wash*(0.18+0.43*arch);
    float truss = 0.36+0.64*bell(0.71*(p.z-5.01));
    float outcrop = sat(0.62+0.56*n.x)*bell((p.y-0.41)*2.76)*bell((p.z-4.73)*1.27);
    vec3 rimRock = vec3(0.536,0.333,0.105)*outcrop*(0.15+0.62*grains)*sat(fres+warm);
    col += (diffuse+waterGlow)*truss+rimRock;
    float wetLine = bell((p.y-0.04)*9.2);
    float shelf = bell((p.y-0.30)*4.10)*bell((p.z-5.08)*0.79);
    float vein = noise2(vec2(p.y*33.7+p.x*17.635,p.z*19.37+1.267*grains));
    float depthTone = smoothstep(6.12,14.7,p.z);
    float glaze = pow(sat(dot(wet,normalize(vec3(-0.18,0.33,0.96)))),7.42);
    float sideKey = sat(-n.x+0.38*n.y)*smoothstep(0.38,0.86,ore+0.17*pit);
    vec3 cool = vec3(0.191,0.248,0.224)*sideKey*(0.29+0.65*vein);
    vec3 waterLight = vec3(0.047,0.107,0.124)*(0.73*glaze+0.15*wetLine);
    vec3 trim = vec3(1.162,0.78,0.212)*shelf*(0.163+0.74*warm)*(0.25+0.94*vein);
    float warmFall = 1.0-0.71*bell((p.x+1.68)*0.71)*bell((p.z-5.14)*0.457)*smoothstep(0.52,1.21,p.y);
    col = (col*(0.48+0.78*vein)*warmFall+cool)*occ;
    col += (waterLight+trim)*occ;
    col = mix(col,col*vec3(0.68,0.818,0.912)+vec3(0.005,0.021,0.022),depthTone);
    float lipTint = sat(-n.z+0.09)*bell((p.y-1.3)*0.463);
    float edging = pow(sat(dot(n,normalize(vec3(-0.81,0.42,-0.34)))),2.8);
    vec3 silver = vec3(0.165,0.157,0.118)*edging*occ*(0.32+1.29*pit);
    col += 1.18*silver+vec3(0.009,0.022,0.025)*lipTint;
    float glowRing = 0.5+0.5*cos(p.z*1.64-1.275);
    float cornice = smoothstep(0.0,0.83,n.z+0.33*abs(n.x))*glowRing;
    vec3 hazeLift = vec3(0.081,0.232,0.223)*cornice*(0.41+0.67*grains)*smoothstep(6.01,15.23,p.z);
    float breakLight = 0.5+0.5*cos(0.86*p.z+3.80*s.z-0.41*p.x);
    float splash = bell((p.y-0.654)*1.69)*sat(n.y+0.51);
    float limeEdge = smoothstep(0.123,0.546,ore+0.29*grains)*smoothstep(0.211,0.392,s.y);
    vec3 fill = vec3(0.173,0.134,0.071)*splash*breakLight*(0.26+0.93*vein);
    vec3 trimLight = vec3(0.125,0.121,0.082)*limeEdge*sq(breakLight)*pow(sat(0.16-dot(n,ray)),2.0);
    col += hazeLift+occ*(fill+trimLight);
    return col*(0.31+0.87*smoothstep(-0.03,0.16,p.y));
}
// Offset the arches in depth so the lower shelves cross both the real
// and reflected sightlines. A cut in the last sill leads out to daylight.
vec3 outlet(vec3 eye, vec3 ray, vec3 water) {
    vec2 portal = (eye.xy+ray.xy*(42.0-eye.z)/max(0.10,ray.z))-vec2(11.07,1.08);
    float cloud = noise2(portal*2.1)+0.39*noise2(portal*8.43);
    float head = 0.18+0.066*abs(portal.x)+0.59*cloud+0.31*cos(1.49*portal.x);
    float ridge = smoothstep(head-0.028,head+0.05,portal.y);
    vec3 horizon = vec3(0.021,0.177,0.172)*(0.41+0.83*cloud);
    vec3 daylight = vec3(0.179,0.578,0.701)+vec3(0.152,0.68,0.63)*cloud;
    vec3 sky = mix(horizon,daylight,ridge)+water*0.29;
    for (int i = 0; i<5; i++) {
        float j = float(i);
        float z = 46.2-5.4*j;
        vec2 v = eye.xy+ray.xy*((z-eye.z)/max(ray.z,0.10));
        vec2 local = v-vec2(0.286*z+1.10*sin(2.65*j),1.77+0.08*j);
        local.y *= 1.32;
        float r = length(local);
        vec2 tangent = local/max(0.001,r);
        float a = noise2(7.18*tangent+vec2(j*31.75));
        float b = noise2(33.415*tangent+vec2(53.47*j));
        float flake = noise2(12.81*local+vec2(0.46*b));
        float gap = r-(2.35+0.49*j+0.812*a+0.26*b);
        float rim = bell(4.51*(gap-0.12))*(0.27+0.54*flake+0.29*b);
        float rimL = sat(0.44-0.57*tangent.x+0.16*tangent.y);
        vec3 rock = mix(vec3(0.061,0.391,0.441),vec3(0.008,0.073,0.093),0.241*j);
        rock *= (0.28+1.24*a)*(0.52+0.81*flake);
        rock += vec3(0.17,0.586,0.466)*rim*rimL;
        sky = mix(sky,rock,smoothstep(-0.064,0.061,gap));
    }
    return sky;
}
vec3 chamber(vec3 eye, vec3 ray, float depth) {
    vec3 p = eye+depth*ray;
    vec3 glow = normalize(vec3(0.316,0.015,1.0));
    float dist = length(ray-glow);
    vec3 skyColor = vec3(0.017,0.158,0.196)+vec3(0.201,0.522,0.592)*bell(9.31*dist);
    vec3 color = skyColor;
    if (p.z>19.1) { color = outlet(eye,ray,skyColor); }
    if (p.z<32.3) { color = mix(stoneLight(p,ray,depth),color,smoothstep(19.1,32.3,p.z)); }
    float haze = (0.004+0.011*veil)*min(20.0,max(depth-3.1,0.0));
    vec3 fog = vec3(0.014,0.101,0.117)*(0.19+0.37*bell(2.1*dist))+skyColor*0.114*bell(11.1*dist);
    color = mix(color,fog,1.0-exp(-haze));
    color += 0.133*skyColor*smoothstep(18.0,31.0,p.z);
    return color;
}

// Direction from the pool toward the glowing skylight.
vec3 airSun() { return normalize(vec3(0.241,0.693,1.0)); }
vec3 sunlight() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75); }
vec2 slopeSun() { return sunlight().xz/sunlight().y; }
vec2 seaUV(vec2 p) {
    return (fract(p/vec2(6.0,9.0))*vec2(384.0,576.0)+vec2(1.0))/vec2(386.0,578.0);
}

vec4 waveAt(vec2 p) { return waveLinear(seaUV(p)); }

float causticAt(vec2 p, float depth) {
    vec2 uv = (fract(p/vec2(6.0,9.0))*vec2(144.0,216.0)+vec2(1.0))/vec2(146.0,218.0);
    vec2 flux = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(3.14,7.31,depth));
}

// Pack the corner samples of every cell to interpolate with one lookup.
float crestHeight(vec2 uv) {
    vec2 extent = vec2(textureSize(crestTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    vec2 f = fract(p);
    vec4 c = texelFetch(crestTex,ivec2(p),0);
    return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}

float waterDist(vec3 eye, vec3 ray) {
    if (ray.y>=-0.011) { return 53.0; }
    float a = (eye.y-0.014)/(-ray.y);
    float b = (eye.y+0.014)/(-ray.y);
    if (a>47.0) { return 53.0; }
    for (int i = 0; i<7; i++) {
        float mid = 0.5*(a+b);
        vec3 p = eye+mid*ray;
        if (p.y>crestHeight(seaUV(2.8*p.xz))/2.8) { a = mid; } else { b = mid; }
    }
    return 0.5*(a+b);
}
float bedHeight(vec2 q) {
    float h = noise2(q*3.51);
    float w = noise2(q*8.37+vec2(h*0.931));
    return -1.03+0.44*h+0.19*w+0.191*noise2(q*1.9);
}
vec3 shallows(vec3 p, vec3 ray, vec3 n) {
    vec3 bent = refract(ray,n,0.75);
    float a = 0.0;
    float b = 1.83;
    for (int i = 0; i<8; i++) {
        float u = (a+b)*0.5;
        vec3 at = p+u*bent;
        if (at.y>bedHeight(at.xz)) { a = u; } else { b = u; }
    }
    vec3 stoneP = p+b*bent;
    vec2 q = stoneP.xz;
    vec2 e = vec2(0.0091,0.0);
    vec3 normal = normalize(vec3(bedHeight(q-e)-bedHeight(q+e),0.0182,bedHeight(q-e.yx)-bedHeight(q+e.yx)));
    float light = causticAt(2.8*(q-stoneP.y*slopeSun()),-2.8*stoneP.y);
    float m = noise2(q*33.7);
    float lum = (0.36+1.41*sat(dot(normal,sunlight())))*sq(light)*(0.61+m*0.51)*exp(-0.912*b);
    return vec3(0.022,0.453,0.414)*lum;
}
vec3 surfaceColor(vec3 eye, vec3 ray, float d) {
    vec3 p = eye+d*ray;
    vec3 w = waveAt(2.8*p.xz).xyz;
    vec3 fine = waveAt(17.0*p.xz).xyz;
    vec2 slope = w.yz+0.134*fine.yz;
    vec3 n = normalize(vec3(-slope.x,1.0,-slope.y));
    vec3 back = reflect(ray,n);
    vec2 coord = vec2(0.0);
    if (rigChanged()) {
        mat3 inverseView = transpose(poolFrame());
        vec3 planar = inverseView*vec3(ray.x,-ray.y,ray.z);
        vec3 curved = inverseView*back;
        vec2 slopeUV = mix(planar.xy/max(0.001,planar.z),curved.xy/max(0.151,curved.z),0.182);
        vec2 bias = vec2(0.0,0.6935*(1.0-rigBlend()));
        coord = 0.5*((slopeUV-bias)/poolFilm()+vec2(1.0));
    } else {
        vec2 q = back.xy/max(0.151,back.z);
        q = mix(vec2(ray.x,-ray.y)/ray.z,q,0.182);
        coord = vec2(0.5+q.x/2.6,max(0.0,q.y)/1.387);
    }
    vec3 glint = solarLinear(coord).rgb;
    float fresnel = 0.026+0.952*pow(1.0-sat(dot(-ray,n)),4.11);
    vec3 bed = vec3(0.002,0.021,0.014);
    float rangeD = d/max(1.0,eye.y/1.342);
    if (rangeD<7.40) { bed += shallows(p,ray,n)*(1.0-smoothstep(2.42,7.40,rangeD))*(0.11+1.21*smoothstep(-0.42,1.15,p.x)); }
    float gold = smoothstep(0.053,0.389,glint.r-glint.b);
    float skirt = smoothstep(-0.061,0.027,n.z);
    vec3 col = mix(bed,glint*(0.73+2.39*gold*skirt),0.346+0.654*fresnel);
    col += vec3(0.014,0.016,0.017)*smoothstep(8.0,36.0,d);
    vec3 gate = vec3(0.033,0.252,0.291);
    col = mix(col,gate,smoothstep(17.31,45.41,d)*0.78);
    return col;
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float start = 0.0;
    vec3 origin = eye;
    if (rigChanged()) {
        start = vaultEntry(eye,ray);
        if (start<0.0) { return vec4(0.002,0.008,0.008,-1.0); }
        origin = eye+start*ray;
    }
    float water = waterDist(origin,ray);
    float depth = rockHit(origin,ray,water);
    vec3 color = vec3(0.0);
    if (water<52.0 && depth>=water) { color = surfaceColor(origin,ray,water); }
    else { color = chamber(origin,ray,depth); }
    vec4 sparks = lights(eye,ray,start,start+depth,0);
    return vec4(color+sparks.rgb,sparks.w);
}

void main() { fragColor = draw(v_texCoord); }
