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
uniform float filaments;
uniform float fluting;
uniform float spread;
uniform float undulation;
uniform float transmission;
uniform float dew;
uniform float veil;
uniform float focus;
uniform float aperture;
uniform float drift;
uniform sampler2D tissueTex;
uniform sampler2D bedTex;
uniform sampler2D barkTex;
uniform sampler2D frameTex;
uniform sampler2D reliefTex;
uniform sampler2D linksTex;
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

float phase() { return 6.28318530718*fract(time); }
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

float sporeView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = phase();
    float z = (approach-0.5)*1.131;
    return vec3(-0.133+0.761*(travel-0.5)+0.117*sin(2.0*t),0.611+0.381*altitude-0.091*cos(t),z);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    eye = clamp(eye,vec3(-4.0,0.3,-9.0),vec3(4.0,9.0,9.0));
    // Follow the stream banks and the moss cushion around the main stalk.
    float z = eye.z;
    float channel = -0.67+0.331*sin(z*1.471-2.311)+0.159*cos(z*3.319+0.197)+0.151*sin(z*0.473);
    float bank = abs(eye.x-channel)-0.093-0.077*sin(3.137*z)-0.091*cos(1.731*z);
    vec2 mound = (eye.xz-vec2(1.61,4.43))*vec2(1.091,1.37);
    float floorY = 0.66+0.481*smoothstep(-0.26,1.211,bank)
        +0.147*sin(1.317*z)*smoothstep(-0.131,1.711,bank)
        +0.19*exp(-dot(mound,mound))
        -0.471*(1.0-smoothstep(0.93,2.47,z)-smoothstep(1.071,2.84,-z));
    eye.y = mix(eye.y,max(eye.y,floorY),sporeView());
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = phase();
    float tall = 1.0-smoothstep(0.67,1.439,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.271*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.033*sin(t+0.171)+0.013*cos(2.0*t));
    vec2 yz = turn(vec2(p.y,0.891-0.151*tall),-0.177+0.077*(altitude-0.5)-0.041*cos(t));
    vec2 xz = turn(vec2(p.x,yz.y),-0.043-0.171*tall-0.091*(0.5-travel));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float azimuth(vec2 v) { return atan(v.y,v.x+0.0000001); }
float rise(float r, float radius, float wave) {
    float s = sat((r-0.43)/(radius-0.43));
    return s*(0.19+0.81*s)*wave+0.091*bell((s-0.889)*11.1)-0.139*bell((s-1.017)*15.11);
}
vec4 folds(float angle, float h) {
    vec2 q = vec2(fract(angle*0.15915494309)*1536.0-0.5,clamp(h*256.0-0.5,0.0,254.9));
    vec2 f = fract(q);
    ivec2 i = ivec2(floor(q));
    int k = (i.x+1536)%1536;
    int j = (k+1)%1536;
    vec4 a = mix(texelFetch(tissueTex,ivec2(k,i.y),0),texelFetch(tissueTex,ivec2(j,i.y),0),f.x);
    vec4 b = mix(texelFetch(tissueTex,ivec2(k,i.y+1),0),texelFetch(tissueTex,ivec2(j,i.y+1),0),f.x);
    return mix(a,b,f.y);
}
vec3 relief(float angle, float h) {
    vec2 q = vec2(fract(angle*0.15915494309)*1536.0+0.5,clamp(h*256.0-0.5,0.0,254.9));
    vec2 f = fract(q);
    ivec2 i = ivec2(q);
    vec4 a = mix(texelFetch(reliefTex,i,0),texelFetch(reliefTex,i+ivec2(1,0),0),f.x);
    return vec3(mix(a.x,a.y,f.y),a.z,a.w);
}
vec4 cluster(int i) {
    if (i == 0) { return vec4(1.591,0.0,4.371,1.0); }
    if (i == 1) { return vec4(-4.871,0.417,8.511,0.751); }
    if (i == 2) { return vec4(-2.771,0.131,9.971,0.651); }
    if (i == 3) { return vec4(-1.61,0.0,13.761,0.391); }
    if (i == 4) { return vec4(1.91,0.0,16.671,0.681); }
    if (i == 5) { return vec4(5.131,0.0,11.11,0.561); }
    if (i == 6) { return vec4(-2.217,0.19,-5.301,1.119); }
    if (i == 7) { return vec4(-6.29,0.359,-3.611,0.579); }
    if (i == 8) { return vec4(4.891,0.381,-3.731,0.781); }
    if (i == 9) { return vec4(-5.11,0.317,-10.27,0.731); }
    if (i == 10) { return vec4(1.713,0.233,-9.571,0.89); }
    if (i == 11) { return vec4(6.431,0.311,-8.917,0.571); }
    if (i == 12) { return vec4(-2.631,0.297,-13.319,0.617); }
    return vec4(3.811,0.383,-15.171,0.681);
}
vec3 curved(vec3 p, float id, float t) {
    float u = smoothstep(0.0,2.53,p.y);
    float s = 1.0-2.0*step(0.5,id);
    float lean = u*(0.039*s+0.107*sin(t+id)+0.173*sin(2.117*p.y+id));
    lean += step(0.5,id)*0.417*sin(1.831*id)*u;
    return vec3(p.x+lean,p.y,p.z-0.111*u*sin(t+id));
}
// A rounded flare meets a depressed centre and rolls into a thin lip.
// The rib relief follows the underside only.
vec4 cap(vec3 local, float id, float t) {
    vec3 p = curved(local,id,t);
    float r = length(p.xz);
    float angle = azimuth(p.xz)+id*2.13;
    float a = sat(0.227*(p.y-0.191)+0.213*(r-0.301));
    vec3 leaf = relief(angle,a);
    float radius = leaf.z*(0.851+0.257*spread);
    float wave = leaf.y*(0.47+0.81*undulation)+0.151*cos(angle+1.13);
    float y = p.y-rise(r,radius,wave);
    float width = 0.441+0.217*sq(sat(1.19-y))+0.017*sin(6.0*angle+2.0*y);
    float span = radius-width;
    float h = 1.451;
    vec2 radial = vec2(max(0.0,radius-r)/span,max(y-0.991,0.0)/h);
    float gills = min(span,h)*(1.0-length(radial))-leaf.x;
    float thin = 0.099+0.179*sq(sat((radius-r)/span));
    float skin = y-2.442-thin+0.681*bell(r*1.37);
    float brim = r-radius;
    float edge = max(skin,gills);
    float roundLip = length(max(vec2(edge,brim)+vec2(0.031),vec2(0.0)))-0.031;
    float d = max(edge,brim);
    if (d > -0.031) { d = max(d,roundLip); }
    return vec4(d,a,angle,brim);
}
vec3 traceCap(vec3 eye, vec3 ray, float limit, float t) {
    vec3 hit = vec3(limit,-1.0,0.0);
    float motion = sporeView();
    for (int i = 0; i < 14; i++) {
        if (i==6 && motion<=0.0) { break; }
        vec4 seed = cluster(i);
        vec3 origin = (eye-seed.xyz)/seed.w;
        float high = min(hit.x/seed.w,22.0/seed.w);
        float low = 0.071;
        if (motion>0.0) {
            low = mix(low,0.0011,motion);
            high = min(hit.x/seed.w,(22.0+8.0*motion)/seed.w);
        }
        if (abs(ray.y)>0.00001) {
            float top = (3.971-origin.y)/ray.y;
            float foot = (-0.671-origin.y)/ray.y;
            low = max(low,min(top,foot));
            high = min(high,max(top,foot));
        }
        if (motion>0.0 && (high<low || (abs(ray.y)<=0.00001 && (origin.y< -0.672 || origin.y>3.972)))) { continue; }
        float b = dot(origin.xz,ray.xz);
        float a = max(0.000001,dot(ray.xz,ray.xz));
        if (motion>0.0 && a<=0.000001) { a = max(0.0000000001,dot(ray.xz,ray.xz)); }
        float c = dot(origin.xz,origin.xz)-sq(0.347+2.837*(0.851+0.257*spread)+0.417*step(0.5,float(i)));
        float disc = b*b-a*c;
        if (disc < 0.0) { continue; }
        float d = max(low,(-b-sqrt(disc))/a);
        high = min(high,(-b+sqrt(disc))/a);
        float pre = d;
        float side = 1.0;
        for (int j = 0; j < 96; j++) {
            if (d > high) { break; }
            vec3 p = origin+d*ray;
            float h = cap(p,float(i),t).x;
            // The eye can cross both the stem and the rolled brim. Look
            // for the outgoing surface when the near point lies inside.
            if (motion>0.0 && j==0 && h<0.0 && d==low) { side = -1.0; }
            h *= side;
            if (h < 0.0011+0.00033*d) {
                for (int k = 0; k < 5; k++) {
                    float mid = 0.5*(d+pre);
                    if (cap(origin+mid*ray,float(i),t).x*side < 0.0011+0.00033*mid) { d = mid; } else { pre = mid; }
                }
                hit = vec3(d*seed.w,float(i),h);
                break;
            }
            pre = d;
            float advance = mix(0.281,0.561,smoothstep(0.047,0.191,h));
            if (motion>0.0 && p.y>1.31) { advance *= 1.0-0.31*motion; }
            d += max(h*advance,0.0021+0.00051*d);
        }
        // Grazing the rolled brim can exhaust the march while the ray
        // still lies inside. Bracket its exit against the outer bound.
        if (side<0.0 && hit.y!=float(i) && high>pre && cap(origin+high*ray,float(i),t).x>=0.0) {
            float endT = high;
            for (int j = 0; j < 13; j++) {
                float mid = 0.5*(endT+pre);
                if (cap(origin+mid*ray,float(i),t).x<0.0) { pre = mid; } else { endT = mid; }
            }
            hit = vec3(pre*seed.w,float(i),0.0);
        }
    }
    return hit;
}
vec3 mainSun() { return normalize(vec3(-0.617,0.641,0.997)); }
vec3 flesh(vec3 p, vec3 ray, float id, float t) {
    vec3 local = curved(p,id,t);
    float e = 0.0117+0.00171*min(id,5.0);
    vec3 dx = vec3(e,0.0,0.0);
    vec4 h = cap(p,id,t);
    vec3 n = vec3(cap(p+dx,id,t).x,cap(p+dx.yxy,id,t).x,cap(p+dx.yyx,id,t).x)-vec3(h.x);
    vec3 opposite = vec3(cap(p-dx,id,t).x,cap(p-dx.yxy,id,t).x,cap(p-dx.yyx,id,t).x);
    n = normalize(n+vec3(h.x)-opposite+vec3(0.000001));
    if (sporeView()>0.0 && dot(n,ray)>0.0 && h.x<0.0) { n = -n; }
    float rad = length(local.xz);
    float angle = h.z;
    float along = local.y*0.41+rad;
    vec2 veinUV = vec2(local.x+0.417*local.z,local.z-0.197*local.x);
    float pigment = fbm(veinUV*2.51+vec2(0.17*local.y));
    float paper = noise2(veinUV*31.71+vec2(local.y*7.11));
    float micro = noise2(veinUV*113.0+vec2(local.y*61.1));
    float pore = smoothstep(0.917,0.999,micro+0.171*(paper-0.5));
    float lit = sat(dot(n,mainSun()));
    float grazing = pow(1.0-sat(abs(dot(n,ray))),3.0);
    vec2 radial = local.xz/max(rad,0.00001);
    float source = sat(dot(radial,normalize(mainSun().xz)));
    float fleck = noise2(37.11*radial+vec2(2.17*along));
    float strand = sq(sq(sat(0.5+0.5*sin(113.0*angle+1.11*along+4.11*fleck))));
    float gill = sat(folds(angle,h.y).y+0.17*(paper-0.5));
    float reach = smoothstep(0.371,0.937,h.y);
    float thin = smoothstep(0.41,1.31,rad);
    float rim = bell(h.w*8.17);
    float depth = 0.073+0.211*sq(sat(-h.w/max(rad-h.w-0.441,0.1)));
    depth += 0.319*gill+0.017*(paper-0.5)+0.031*(pigment-0.5);
    float path = depth/max(0.35,0.81-0.31*abs(dot(n,mainSun())));
    float veilLight = exp(-3.117*path);
    float sunlight = 0.171+0.67*source+0.291*sq(fleck)+0.213*lit;
    float parallel = sq(dot(normalize(ray.xz+vec2(0.0001)),radial));
    float breast = bell((rad-1.091)*2.89);
    float rib = (1.0-0.539*gill)*(1.0-0.081*strand);
    sunlight += (0.511*breast+0.791*rim)*(0.317+0.81*parallel);
    sunlight *= 1.217-0.711*grazing;
    float wing = smoothstep(1.191,2.19,rad);
    float aurora = wing*(0.61+0.691*source);
    sunlight += 0.731*aurora;
    float transmitted = transmission*(0.173+0.891*reach)*sunlight*veilLight*max(0.0,rib);
    vec3 honey = mix(vec3(3.711,0.317,0.029),vec3(4.971,1.113,0.119),sat(pigment+0.431*rim));
    honey *= vec3(1.0,0.731+0.19*wing,0.731);
    vec3 scatter = honey*transmitted*(1.373+0.411*rim);
    scatter += vec3(1.71,1.731,0.417)*sq(transmitted)*0.711;
    vec3 material = mix(vec3(0.291,0.093,0.039),vec3(1.071,0.491,0.211),pigment);
    float root = smoothstep(0.431,1.031,local.y+0.241*(paper-0.5));
    vec3 bounce = mix(vec3(0.311,0.391,0.241),vec3(0.311,0.337,0.771),sat(0.731+n.y));
    vec3 vellum = mix(vec3(0.917,0.317,0.073),vec3(1.417,0.617,0.211),pigment);
    vec3 stalk = 1.37*vellum*(0.231+0.271*root+0.417*lit+0.513*source);
    vec3 c = mix(stalk,material*(bounce+vec3(0.371,0.177,0.071)*lit)*(0.49+0.37*grazing),smoothstep(0.271,0.6,h.y));
    c *= (1.0-0.131*strand)*(0.917+0.131*fleck);
    c += scatter*(0.411+0.67*thin);
    c += vec3(1.091,0.331,0.037)*(0.33+0.671*root)*sq(source)*(0.211+grazing)*transmission;
    c += vec3(1.411,0.441,0.073)*rim*sat(0.91-0.711*lit)*(0.191+source);
    c += vec3(0.917,0.271,0.011)*aurora*(0.617+0.291*pigment)*transmission;
    float fineVein = bell((fract(along*13.7+0.491*fleck+0.117*strand)-0.5)*8.711);
    c = mix(c,vec3(1.411,0.431,0.071)*(0.7+0.417*pigment),0.247*wing*source);
    c *= 1.0-0.139*wing*fineVein;
    float edge = exp(-sq((gill-0.371)*5.11));
    c *= 1.0-0.317*edge*reach;
    c += vec3(0.917,0.271,0.017)*reach*sq(gill)*(0.731+0.61*lit)*(1.0-0.311*wing);
    float seed = noise2(veinUV*59.11+vec2(local.y*31.17));
    float soil = smoothstep(0.841,0.949,seed+0.131*(paper-0.5));
    c *= (0.911+0.171*micro)*(1.0-0.191*pore)*(1.0-(0.931-0.867*root)*soil);
    float farEdge = smoothstep(-0.13,0.231,dot(radial,ray.xz));
    c *= 1.0-reach*(0.377*(1.0-wing)+0.531*wing*farEdge);
    float roll = smoothstep(-0.163,-0.021,h.w+0.061*(paper-0.5))*smoothstep(-0.071,0.337,dot(n.xz,radial)+n.y);
    vec3 wax = vec3(1.517,0.613,0.271)*(0.217+0.67*paper+0.291*micro+0.431*lit);
    wax += vec3(1.417,1.31,1.147)*grazing*(0.57+micro);
    wax += vec3(4.91,3.91,2.79)*smoothstep(0.716,0.853,micro)*sq(seed)*dew;
    c = mix(c,wax,roll);
    vec3 reflected = reflect(ray,n);
    c += vec3(0.211,0.131,0.111)*pow(sat(dot(reflected,mainSun())),33.71)*(0.471+seed)*dew;
    return c;
}

vec4 bedPile(vec2 pixel) {
    ivec2 i = ivec2(floor(pixel))+ivec2(128,768);
    vec2 w = fract(pixel);
    vec4 a = mix(texelFetch(bedTex,i,0),texelFetch(bedTex,i+ivec2(1,0),0),w.x);
    vec4 b = mix(texelFetch(bedTex,i+ivec2(0,1),0),texelFetch(bedTex,i+ivec2(1,1),0),w.x);
    return mix(a,b,w.y);
}
vec4 humus(vec2 p) {
    vec2 q = vec2(p.x/0.0167+447.5,(p.y+1.07)/0.0247-0.5);
    vec2 old = clamp(q,vec2(0.0),vec2(894.99,718.99));
    float live = sporeView();
    if (live<=0.0 || (q.x==old.x && q.y==old.y)) { return bedPile(old); }
    float side = max(0.0,abs(q.x-447.5)-447.5);
    float front = max(0.0,q.y-719.0);
    float rear = max(0.0,-512.0-q.y);
    float sx = 2.0*side/(1.0+sqrt(1.0+0.548*side));
    float sz = 2.0*front/(1.0+sqrt(1.0+2.308*front))-2.0*rear/(1.0+sqrt(1.0+0.076*rear));
    vec2 pixel = clamp(q,vec2(0.0,-512.0),vec2(895.0,719.0))+vec2(sign(q.x-447.5)*sx,sz);
    vec4 bank = bedPile(clamp(pixel,vec2(-128.0,-768.0),vec2(1022.99,766.99)));
    if (live>=1.0) { return bank; }
    return mix(bedPile(old),bank,live);
}
float waterDepth(vec3 eye, vec3 ray, float level) {
    float water = (eye.y-level)/max(0.00001,-ray.y);
    if (eye.z+water*ray.z>=mix(16.47,51.0,sporeView())) { return 53.0; }
    return water;
}
float traceBed(vec3 eye, vec3 ray) {
    float live = sporeView();
    float top = mix(1.471,1.71,live);
    if (ray.y>mix(0.491,1.01,live) || (ray.y>=0.0 && eye.y>top)) { return 47.0; }
    float d = mix(0.17,0.009,live);
    if (eye.y>top) { d = max(d,(eye.y-top)/max(0.00001,-ray.y)); }
    float pre = d;
    int count = 83+int(101.0*live);
    for (int i = 0; i < 184; i++) {
        if (i>=count || d>=40.0) { break; }
        vec3 p = eye+d*ray;
        if (p.z > mix(16.47,51.0,live) || p.y > top+0.00001*live) { break; }
        float h = p.y-humus(p.xz).x;
        if (h < 0.0) {
            for (int j = 0; j < 5; j++) {
                float mid = 0.5*(pre+d);
                vec3 v = eye+ray*mid;
                if (v.y > humus(v.xz).x) { pre = mid; } else { d = mid; }
            }
            return d;
        }
        pre = d;
        float pace = mix(0.016+0.0091*d,0.0087+0.0039*d+0.00121*d*d,live);
        d += clamp(mix(0.37,0.233,live)*h,min(0.671,pace),0.671);
    }
    return 47.0;
}

// A folded beech leaf is a section of a parabolic cylinder. Intersect
// both sides of its curl before cutting the serrations and side veins.
vec4 litter(vec3 eye, vec3 ray, vec4 src) {
    float live = sporeView();
    if (ray.y>mix(0.117,1.01,live) || src.a<mix(0.711,0.009,live)) { return src; }
    vec4 nearLeaf = src;
    for (int j = 0; j < 20; j++) {
        if (j==5 && (live<=0.0 || (eye.z>=-1.13 && ray.z>=0.0))) { break; }
        vec3 root = vec3(-1.297,0.541,2.117);
        float angle = -0.49;
        float reach = 0.691;
        float rise = -0.397;
        if (j==1) {
            root=vec3(-0.827,0.191,2.319);
            angle=0.37;
            reach=0.489;
            rise=0.011;
        }
        if (j==2) {
            root=vec3(-0.971,0.331,2.957);
            angle=-0.517;
            reach=0.497;
            rise=-0.251;
        }
        if (j==3) {
            root=vec3(0.331,0.381,2.691);
            angle=-2.419;
            reach=0.433;
            rise=-0.277;
        }
        if (j==4) {
            root=vec3(0.531,0.671,3.311);
            angle=2.79;
            reach=0.373;
            rise=-0.173;
        }
        if (j>=5) {
            float k = float(j-5);
            float z = -1.73-0.917*k;
            float signX = 1.0-2.0*float((j-5)%2);
            float x = -0.67+0.331*sin(z*1.471-2.311)+0.159*cos(z*3.319+0.197)+0.151*sin(z*0.473);
            x += signX*(0.53+0.177*sin(3.157*k));
            angle = 0.49+0.83*sin(3.91*k)+1.5707963*(1.0+signX);
            reach = 0.39+0.241*abs(cos(2.17*k));
            if (j>=16) {
                x = signX*(2.11+0.781*sin(k*2.91));
                z = -1.87-(k-11.0)*1.71;
                angle += 1.37;
            }
            vec2 tip = reach*vec2(cos(angle),sin(angle));
            vec2 delta = vec2(x,z)+0.5*tip-eye.xz;
            float lineT = clamp(dot(delta,ray.xz)/max(0.000001,dot(ray.xz,ray.xz)),0.0,nearLeaf.a);
            vec2 errorXZ = delta-lineT*ray.xz;
            if (dot(errorXZ,errorXZ)>0.31*reach*reach) { continue; }
            float water = 0.111+0.007*sin(2.0*phase());
            float stem = max(water,humus(vec2(x,z)).x)-0.007;
            root = vec3(x,stem,z);
            rise = max(water,humus(vec2(x,z)+tip).x)-stem-0.003;
        }
        vec2 axis = vec2(cos(angle),sin(angle));
        vec2 side = vec2(-axis.y,axis.x);
        vec3 origin = eye-root;
        float u = dot(axis,origin.xz)/reach;
        float v = dot(axis,ray.xz)/reach;
        float slope = 0.471*sin(float(j)*3.71+1.971);
        float arch = 0.311*reach;
        float a = arch*v*v;
        float b = ray.y-slope*dot(side,ray.xz)+(2.0*arch*u-rise-arch)*v;
        float c = origin.y-slope*dot(side,origin.xz)+u*(arch*u-rise-arch);
        float disc = b*b-4.0*a*c;
        if (disc<0.0) { continue; }
        float stable = -0.5*(b+(2.0*step(0.0,b)-1.0)*sqrt(disc));
        for (int k = 0; k < 2; k++) {
            float d = stable/max(0.0000001,a);
            if (k==0 && a<0.0000001 && live>0.0) { continue; }
            if (k==1) {
                if (abs(stable)<0.000001) { continue; }
                d=c/stable;
            }
            if (d<mix(0.111,0.009,live) || d>nearLeaf.a) { continue; }
            float x = u+v*d;
            if (x<0.0 || x>1.0) { continue; }
            float y = dot(side,origin.xz+d*ray.xz)/reach;
            float ribs = 13.0*x-17.11*abs(y)+0.071*sin(y*23.0);
            float tooth = abs(fract(ribs)-0.5);
            float w = (0.531+0.157*sin(11.71*x))*x*(1.0-x)+0.031*tooth;
            if (abs(y)>w) { continue; }
            float vein = bell((y-0.011*sin(5.0*x))*131.0);
            float cord = sq(1.0-smoothstep(0.031,0.171,tooth));
            float edge = bell((abs(y)-w)*187.0);
            float fleck = noise2(vec2(x,y)*89.13);
            float fold = (rise+arch-2.0*arch*x)/reach;
            vec2 pitch = fold*axis+(slope+0.231*sin(ribs*6.2831)+0.271*y)*side;
            vec3 n = normalize(vec3(-pitch.x,1.0,-pitch.y));
            float light = sat(dot(n,mainSun()));
            float spec = pow(sat(dot(reflect(ray,n),mainSun())),43.0);
            vec3 color = mix(vec3(0.039,0.009,0.003),vec3(0.913,0.317,0.091),fleck);
            color *= (0.617+light)*(1.0-0.311*cord);
            color += vec3(1.491,0.611,0.113)*(0.511*vein+1.191*edge)*(0.411+light);
            color += vec3(1.73,1.117,0.711)*spec*dew;
            nearLeaf=vec4(color,d);
        }
    }
    return nearLeaf;
}
float streamWave(vec2 p, float t) {
    vec2 flow = turn(vec2(0.139,0.037),t);
    float bend = noise2(11.13*p+flow);
    vec2 q = p*vec2(23.11,27.11)+vec2(2.71*bend+sin(t+p.x*17.0),2.17*cos(t)+1.79*bend);
    return 0.51*bend+0.279*noise2(q)+0.147*noise2(1.37*q+flow)+0.064*sin(47.11*p.y+3.0*t+4.17*bend);
}
vec3 trickle(vec3 p, vec3 ray, float t) {
    vec2 q = p.xz;
    vec2 x = vec2(0.007,0.0);
    float h = streamWave(q,t);
    vec3 n = normalize(vec3(h-streamWave(q+x,t),0.711,h-streamWave(q+x.yx,t)));
    vec3 r = reflect(ray,n);
    float live = sporeView();
    if (live>0.0) {
        vec3 upRay = normalize(vec3(r.x,max(0.007,r.y),r.z));
        r = mix(r,upRay,live);
    }
    float sky = smoothstep(0.0,0.371,r.y);
    vec3 c = mix(vec3(0.007,0.003,0.011),vec3(0.041,0.019,0.079),sky);
    float sparkle = noise2(q*vec2(15.7,69.1)+vec2(h*0.71));
    vec2 imagePos = p.xz+r.xz*(2.331/max(0.031,r.y));
    float radial = length(imagePos-vec2(1.591,4.371));
    float lantern = bell((radial-2.237)*2.171);
    float windowLight = bell((r.x+0.19)*7.311)*bell((r.y-0.63)*7.17);
    c += vec3(1.391,0.331,0.019)*lantern*sat(0.317+0.91*h);
    c += vec3(2.191,2.117,3.917)*windowLight;
    float clearing = bell((r.x+0.031)*11.091)*bell((r.y-0.471)*5.7);
    c += vec3(0.591,0.511,1.071)*clearing*sat(0.37+0.831*sparkle);
    float light = pow(sat(dot(r,mainSun())),24.0);
    float bank = 1.0-smoothstep(0.051,0.219,humus(q+0.31*r.xz).x);
    c += vec3(7.17,4.33,1.711)*light*(0.211+sq(sparkle));
    // A clear ripple carries the reflected gills across the whole channel.
    if (live>0.0 && r.y>0.13 && bank>0.017) {
        vec3 bounce = normalize(r);
        vec3 echoHit = traceCap(p,bounce,6.71,t);
        if (echoHit.y>=0.0) {
            vec4 seed = cluster(int(echoHit.y));
            vec3 local = (p+bounce*echoHit.x-seed.xyz)/seed.w;
            vec3 capLight = flesh(local,bounce,echoHit.y,t);
            float weight = live*smoothstep(0.13,0.31,r.y)*(1.0-smoothstep(4.19,6.71,echoHit.x));
            c = mix(c,capLight*(0.73+0.39*h),weight*0.871);
        }
    }
    float froth = smoothstep(0.831,0.961,sparkle+0.319*(h-0.47));
    c += vec3(1.47,1.231,0.811)*froth*sq(sat(r.y+0.311));
    float sink = sat((p.y-humus(q).x)*6.7);
    vec2 bed = q+refract(ray,n,0.749).xz*0.111*sink;
    float grit = noise2(bed*91.71);
    float chip = noise2(bed*25.17);
    vec3 stones = vec3(0.057,0.019,0.009)*chip*(0.311+grit);
    float fresnel = 0.19+0.731*pow(1.0-sat(dot(-ray,n)),3.0);
    return mix(stones,c*(0.291+0.711*bank),fresnel);
}
vec3 moss(vec3 p, vec3 ray, float t) {
    vec2 s = p.xz;
    vec4 f = humus(s);
    float a = humus(s+vec2(0.021,0.0)).x;
    float b = humus(s+vec2(0.0,0.021)).x;
    float fuzz = fbm(s*59.13);
    vec3 n = normalize(vec3(f.x-a,0.021,f.x-b));
    float light = sat(dot(n,mainSun()));
    float grit = noise2(s*191.0);
    float glint = pow(sat(dot(reflect(ray,n),mainSun())),37.0);
    float rim = pow(1.0-sat(dot(n,-ray)),2.1);
    float fringe = smoothstep(0.23,0.631,f.z+0.21*f.y+0.217*(fuzz-0.491));
    vec3 green = mix(vec3(0.069,0.091,0.013),vec3(0.391,0.519,0.037),sat(f.y*0.53+fringe*0.291+fuzz-0.47));
    float soil = smoothstep(0.151,0.811,f.w+0.391*(fuzz-0.5));
    vec3 humic = mix(vec3(0.071,0.019,0.009),vec3(0.517,0.139,0.033),sq(grit));
    green = mix(humic,green,soil);
    float shade = smoothstep(0.391,0.831,length(s-vec2(1.591,4.371)));
    float live = sporeView();
    if (live>0.0 && s.y< -1.0) {
        for (int i = 6; i<14; i++) {
            vec4 seed = cluster(i);
            vec2 delta = s-seed.xz;
            float cover = smoothstep(0.12,0.87,dot(delta,delta)/sq(seed.w));
            shade *= mix(1.0,cover,live);
        }
    }
    float dapple = smoothstep(0.31,0.631,fbm(s*1.91+vec2(0.111*sin(t))));
    float pool = bell(1.731*(s.x-0.71-0.191*s.y+0.59));
    float shadow = 0.211+0.79*smoothstep(0.11,0.613,fringe+0.317*(fuzz-0.51));
    float sun = shadow*(0.011+0.247*pool+0.371*dapple)*shade;
    vec3 sky = vec3(0.131,0.127,0.217)*(0.611+fringe);
    vec3 lit = sky+vec3(2.491,1.531,0.511)*sun*(0.091+light);
    vec3 c = green*lit*(0.311+0.879*grit)*(0.49+fuzz);
    float velvet = (0.111+0.891*fringe)*rim*sq(fuzz)*sat(0.317+0.891*light);
    c += vec3(2.771,1.311,0.071)*sun*velvet;
    float sparks = glint*sq(grit)+rim*smoothstep(0.811,0.939,grit+0.191*(fuzz-0.5));
    c += vec3(11.11,7.13,2.471)*sparks*dew*sun;
    float front = 1.0-smoothstep(1.97,3.17,s.y);
    front *= 1.0-0.711*live*smoothstep(0.71,3.17,-s.y);
    float left = 1.0-smoothstep(-1.371,-0.37,s.x);
    vec3 glintColor = mix(vec3(0.731,0.531,0.131),vec3(1.071,0.431,0.137),left);
    c += glintColor*front*(0.041*fringe+0.371*velvet+2.17*sparks*dew);
    return c*(1.0-front*(0.431-0.791*left));
}

vec4 stand(vec2 p) {
    vec2 q = clamp(p*24.0+vec2(479.5,210.5),vec2(0.0),vec2(958.999,638.999));
    vec2 f = fract(q);
    ivec2 i = ivec2(q);
    vec4 a = mix(texelFetch(barkTex,i,0),texelFetch(barkTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(barkTex,i+ivec2(0,1),0),texelFetch(barkTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
float sporeHash3(ivec3 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u) ^ (uint(p.z) * 2798796415u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sporeNoise3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (vec3(3.0) - 2.0 * f);
    float n00 = mix(sporeHash3(ivec3(i)), sporeHash3(ivec3(i + vec3(1.0, 0.0, 0.0))), f.x);
    float n10 = mix(sporeHash3(ivec3(i + vec3(0.0, 1.0, 0.0))), sporeHash3(ivec3(i + vec3(1.0, 1.0, 0.0))), f.x);
    float n01 = mix(sporeHash3(ivec3(i + vec3(0.0, 0.0, 1.0))), sporeHash3(ivec3(i + vec3(1.0, 0.0, 1.0))), f.x);
    float n11 = mix(sporeHash3(ivec3(i + vec3(0.0, 1.0, 1.0))), sporeHash3(ivec3(i + vec3(1.0, 1.0, 1.0))), f.x);
    return mix(mix(n00, n10, f.y), mix(n01, n11, f.y), f.z);
}

float sporeFbm3(vec3 q) {
    vec3 p = q;
    float a = 0.52;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * sporeNoise3(p);
        p = vec3(
            1.62 * p.x - 1.18 * p.z,
            1.94 * p.y + 0.36 * p.x + 0.34 * p.z,
            1.18 * p.x + 1.62 * p.z
        ) + vec3(5.31, 3.17, 7.13);
        a *= 0.5;
    }
    return v;
}

float sporeCylDist(vec2 oc, vec2 dirXZ, float rad) {
    float lenOc = length(oc);
    vec2 safeOc = lenOc > rad * 0.88 ? oc * (rad * 0.88 / max(lenOc, 0.0001)) : oc;
    float b = dot(safeOc, dirXZ);
    float c2 = dot(safeOc, safeOc) - rad * rad;
    return max(0.5, -b + sqrt(max(0.0, b * b - c2)));
}

vec4 sporeNearStand(vec3 eye, vec3 ray, float t, vec3 sunDir) {
    float rh = length(ray.xz);
    float elevFade = 1.0 - smoothstep(0.46, 0.78, ray.y);
    float lowFade = smoothstep(-0.42, -0.06, ray.y);
    if (elevFade <= 0.001 || lowFade <= 0.001 || rh < 0.05) { return vec4(0.0); }
    vec2 center = vec2(0.0, 1.2);
    float rad = 17.8;
    vec2 dirXZ = ray.xz / rh;
    float distXZ = sporeCylDist(eye.xz - center, dirXZ, rad);
    vec2 hitXZ = (eye.xz - center) + dirXZ * distXZ;
    float py = eye.y + distXZ * (ray.y / rh);
    float ang = atan(hitXZ.x, hitXZ.y);
    float count = 14.0;
    float arcW = 7.98862;
    float leanFrac = (-0.131 * py - 0.133 * sin(py * 0.67)) / (count * arcW);
    float uSlot = fract(ang * 0.15915494309 + leanFrac + 0.037) * count;
    float k = floor(uSlot);
    float seed = hashCell(ivec2(vec2(k, 31.0)));
    float localU = (uSlot - k - 0.5) * arcW;
    float cellEnv = 1.0 - smoothstep(0.34 * arcW, 0.47 * arcW, abs(localU));
    if (cellEnv <= 0.001) { return vec4(0.0); }
    float x = localU - (seed - 0.5) * 1.15;
    vec2 barkP = vec2(x + k * 7.91, py);
    float grain = noise2(barkP * vec2(6.31, 0.91));
    float bark = fbm(barkP * vec2(14.17, 1.97) + vec2(1.431 * grain, 0.0));
    float width = 0.56 + 0.48 * seed + 0.68 * bell(py * 0.37) - 0.015 * max(0.0, py);
    float trunk = abs(x) - width + 0.179 * (bark - 0.5);
    float side = 2.0 * step(0.0, x) - 1.0;
    float span = abs(x) - width + 0.27;
    float branchY = py - 3.73 * seed - 1.37 * side - 0.531 * span;
    float level = floor(branchY / 3.731);
    float brRand = hashCell(ivec2(vec2(k + 0.3 * side, level)));
    float along = fract(branchY / 3.731) * 3.731 - 1.831 + 0.371 * sin(x * 2.1 + 31.1 * brRand) + 0.13 * grain;
    float reach = span / (1.37 + 1.65 * brRand);
    float wood = abs(along) - 0.159 * sat(1.0 - reach);
    float cover = smoothstep(1.1, 5.1, py);
    float leaf = sporeFbm3(vec3(hitXZ * 0.19, py * 0.24) + vec3(0.08 * sin(t + py * 0.3), 0.06 * cos(2.0 * t), 0.0));
    float tip = smoothstep(0.091, 0.911, reach);
    float needles = abs(along) + 0.531 * grain + 1.32 * leaf - 0.78 - tip * 0.84;
    float spray = (1.0 - smoothstep(0.74, 1.32, reach)) * cellEnv;
    float hard = (1.0 - smoothstep(-0.041, 0.041, trunk)) * cellEnv;
    float arm = (1.0 - smoothstep(-0.03, 0.03, wood)) * spray;
    float pad = (1.0 - smoothstep(-0.17, 0.19, needles)) * spray;
    float twigs = (1.0 - smoothstep(0.031, 0.113, abs(along))) * spray;
    pad = min(pad, max(twigs, 1.0 - smoothstep(0.13, 0.531, abs(along))));
    float floorFade = smoothstep(-2.4, -0.35, py);
    float coverage = max(hard, max(max(arm, twigs), pad) * cover) * elevFade * lowFade * floorFade;
    vec2 tang = normalize(vec2(hitXZ.y, -hitXZ.x));
    vec2 sunXZ = normalize(sunDir.xz);
    float rimSide = clamp(dot(tang, sunXZ) * 1.45, -1.0, 1.0);
    float frontSun = sat(dot(-normalize(hitXZ), sunXZ) * 0.5 + 0.5);
    float rimLit = sat((rimSide * x) / max(0.17, width) + 1.17 * grain - 0.713);
    vec3 pigment = mix(vec3(0.037, 0.027, 0.041), vec3(0.147, 0.097, 0.127), bark);
    pigment += vec3(0.491, 0.411, 0.131) * rimLit * sq(bark) * (0.65 + 0.55 * (1.0 - frontSun));
    pigment += vec3(0.21, 0.155, 0.068) * frontSun * bark * (0.45 + 0.55 * grain);
    vec3 foliage = vec3(0.039, 0.071, 0.009) * (0.471 + grain) + vec3(0.048, 0.062, 0.012) * frontSun * grain;
    pigment = mix(pigment, foliage, pad * (1.0 - hard));
    return vec4(pigment * coverage, coverage);
}

vec4 sporeCanopyDome(vec3 eye, vec3 ray, float t, vec3 sunDir) {
    float upFade = smoothstep(0.14, 0.42, ray.y);
    if (upFade <= 0.001) { return vec4(0.0); }
    vec3 domeCol = vec3(0.0);
    float domeAlpha = 0.0;
    vec3 center = vec3(0.0, 0.5, 2.0);
    float sunBack = pow(sat(dot(ray, sunDir) * 0.5 + 0.5), 2.5);
    float clearBias = 0.16 * smoothstep(0.45, 0.85, ray.z) * (1.0 - smoothstep(0.32, 0.68, ray.y));
    for (int i = 0; i < 2; i++) {
        float lid = float(i);
        float rHoriz = mix(46.0, 34.0, lid);
        float rVert = mix(20.5, 13.8, lid);
        vec3 invR = vec3(1.0 / rHoriz, 1.0 / rVert, 1.0 / rHoriz);
        vec3 o = (eye - center) * invR;
        float lenO = length(o);
        if (lenO > 0.85) { o *= 0.85 / lenO; }
        vec3 dRay = ray * invR;
        float a = dot(dRay, dRay);
        float b = dot(o, dRay);
        float c2 = dot(o, o) - 1.0;
        float dHit = (-b + sqrt(max(0.0, b * b - a * c2))) / max(a, 0.00001);
        vec3 hitP = eye + dHit * ray;
        vec2 sway = vec2(0.14 * sin(t + 0.17 * hitP.z + lid), 0.12 * cos(t + 0.19 * hitP.x - lid));
        vec2 q = hitP.xz + sway;
        float macroN = fbm(q * 0.085 + vec2(3.1 * lid, 7.3 * lid));
        float boughWave = fbm(q * 0.16 + vec2(11.3, 4.7) * lid);
        float limbRib = 1.0 - smoothstep(0.025, 0.095, abs(boughWave - 0.51));
        float twigWave = fbm(q * 0.42 + vec2(2.7 * boughWave, -1.9 * boughWave));
        float twigMask = (1.0 - smoothstep(0.015, 0.055, abs(twigWave - 0.49))) * smoothstep(0.36, 0.64, macroN);
        float leafCluster = fbm(q * 0.34 + vec2(0.85 * boughWave, -0.65 * boughWave));
        float fineLeaf = noise2(q * 1.85 + vec2(1.4 * leafCluster, 0.25 * sin(t)));
        float foliageDens = macroN * 0.62 + leafCluster * 0.48 + (fineLeaf - 0.5) * 0.24 - clearBias;
        float leafAlpha = smoothstep(0.49, 0.72, foliageDens);
        float layerUp = smoothstep(0.14 + 0.08 * lid, 0.44 + 0.1 * lid, ray.y);
        float cov = max(leafAlpha, max(limbRib * 0.82, twigMask * 0.62)) * upFade * layerUp;
        vec3 shadeLeaf = mix(vec3(0.036, 0.052, 0.028), vec3(0.088, 0.128, 0.042), fineLeaf);
        float thinEdge = smoothstep(0.45, 0.56, foliageDens) * (1.0 - smoothstep(0.58, 0.74, foliageDens));
        vec3 backlit = vec3(0.48, 0.42, 0.11) * thinEdge * (0.28 + 1.15 * sunBack);
        vec3 boughCol = mix(vec3(0.034, 0.026, 0.044), vec3(0.078, 0.062, 0.084), fineLeaf);
        vec3 layerCol = mix(shadeLeaf + backlit, boughCol, sat(limbRib * 0.9));
        float layerFog = mix(0.42, 0.18, lid);
        layerCol = mix(layerCol, vec3(0.24, 0.175, 0.34), layerFog);
        float w = cov * (1.0 - domeAlpha);
        domeCol = domeCol * (1.0 - cov) + layerCol * cov;
        domeAlpha = domeAlpha + w;
    }
    return vec4(domeCol, sat(domeAlpha));
}

vec3 canopyRest(vec3 eye, vec3 ray, float t) {
    vec2 q = ray.xy/max(0.09,ray.z);
    float fog = fbm(q*4.17+vec2(0.117*sin(t)));
    float crown = smoothstep(0.17,0.591,q.y);
    float leaf = fbm(q*31.1+vec2(0.073*cos(t),0.071*sin(t)));
    vec3 air = mix(vec3(0.21,0.147,0.311),vec3(0.511,0.391,0.717),fog);
    vec3 c = air+vec3(0.517,0.437,0.771)*crown*smoothstep(0.311,0.617,leaf);
    for (int i = 0; i < 4; i++) {
        float id = float(i);
        float z = 47.31-7.311*id;
        vec2 p = eye.xy+(z-eye.z)*q;
        float u = p.x+(0.123*sin(id*11.37)-0.019)*p.y+7.131*id;
        float k = floor(u/5.071);
        float shift = hashCell(ivec2(vec2(k,id)));
        float x = u-(k+0.331+0.29*shift)*5.071;
        x += 0.19*sin(0.471*p.y+id);
        float size = 0.311+0.611*shift+0.29*bell(p.y*0.391);
        float bark = noise2(vec2(x*6.171,p.y*0.717));
        float mask = 1.0-smoothstep(size-0.11,size+0.111,abs(x)+0.271*(bark-0.49));
        float limb = 1.0-smoothstep(0.021,0.097,abs(fract(0.319*p.y-0.171*abs(x)+shift+0.071*bark)-0.5));
        float branch = smoothstep(1.17,11.13,p.y)*limb*sat(1.31-0.491*abs(x));
        vec3 trunk = mix(vec3(0.051,0.037,0.081),vec3(0.091,0.073,0.111),bark);
        c = mix(c,trunk,max(branch,mask)*(0.241+0.151*id));
    }
    vec4 wood = stand(eye.xy+(17.91-eye.z)*q);
    c = c*(1.0-wood.w)+wood.xyz+vec3(0.041,0.023,0.069)*wood.w;
    float sun = length(ray-mainSun());
    c += vec3(27.717,13.91,3.71)*bell(91.11*sun)*(1.0-0.671*wood.w);
    c += vec3(2.031,0.831,0.291)*bell(sun*13.71);
    return c;
}

vec3 canopyWorld(vec3 eye, vec3 ray, float t) {
    vec3 sunDir = mainSun();
    float sunDot = dot(ray, sunDir);
    float fog = sporeFbm3(ray * 3.7 + vec3(0.117 * sin(t), 0.0, 0.091 * cos(t)));
    float crown = smoothstep(0.14, 0.64, ray.y);
    float leaf = sporeFbm3(ray * 15.5 + vec3(0.073 * cos(t), 0.071 * sin(t), 0.053 * sin(t)));
    vec3 air = mix(vec3(0.21, 0.147, 0.311), vec3(0.511, 0.391, 0.717), fog);
    float antiDark = smoothstep(0.15, 0.95, -sunDot);
    air = mix(air, air * vec3(0.76, 0.72, 0.86), 0.38 * antiDark);
    air += vec3(0.21, 0.115, 0.065) * pow(sat(sunDot * 0.5 + 0.5), 4.0);
    vec3 c = air + vec3(0.517, 0.437, 0.771) * crown * smoothstep(0.311, 0.617, leaf);
    float rh = length(ray.xz);
    vec2 dirXZ = rh > 0.0001 ? ray.xz / rh : vec2(0.0, 1.0);
    vec2 center = vec2(0.0, 2.0);
    vec2 sunXZ = normalize(sunDir.xz);
    float ringElev = 1.0 - smoothstep(0.52, 0.86, ray.y);
    float ringLow = smoothstep(-0.36, -0.02, ray.y);
    if (ringElev > 0.001 && ringLow > 0.001 && rh > 0.05) {
        for (int i = 0; i < 4; i++) {
            float id = float(i);
            float rDist = 46.5 - 7.25 * id;
            float rCount = 56.0 - 8.0 * id;
            float rArc = 6.28318530718 * rDist / rCount;
            float distXZ = sporeCylDist(eye.xz - center, dirXZ, rDist);
            vec2 hitXZ = (eye.xz - center) + dirXZ * distXZ;
            float py = eye.y + distXZ * (ray.y / rh);
            float ang = atan(hitXZ.x, hitXZ.y);
            float rLean = ((0.123 * sin(id * 11.37) - 0.019) * py + 7.131 * id) / (rCount * rArc);
            float rSlot = fract(ang * 0.15915494309 + rLean) * rCount;
            float rk = floor(rSlot);
            float rShift = hashCell(ivec2(vec2(rk, id)));
            float rLocal = (rSlot - rk - 0.5) * rArc;
            float rEnv = 1.0 - smoothstep(0.35 * rArc, 0.48 * rArc, abs(rLocal));
            float rx = rLocal - (rShift - 0.5) * 1.45 + 0.19 * sin(0.471 * py + id);
            float rSize = (0.311 + 0.58 * rShift + 0.29 * bell(py * 0.391)) * (1.0 - 0.18 * smoothstep(2.0, 18.0, py));
            float rBark = noise2(vec2(rx * 6.171 + rk * 5.37, py * 0.717));
            float rMask = (1.0 - smoothstep(rSize - 0.11, rSize + 0.111, abs(rx) + 0.271 * (rBark - 0.49))) * rEnv;
            float rLimb = 1.0 - smoothstep(0.021, 0.097, abs(fract(0.319 * py - 0.171 * abs(rx) + rShift + 0.071 * rBark) - 0.5));
            float rBranch = smoothstep(1.17, 11.13, py) * rLimb * sat(1.31 - 0.491 * abs(rx)) * rEnv;
            float rRim = sat(dot(-normalize(hitXZ), sunXZ) * 0.5 + 0.5);
            vec3 rTrunk = mix(vec3(0.051, 0.037, 0.081), vec3(0.091, 0.073, 0.111), rBark);
            rTrunk += vec3(0.048, 0.032, 0.018) * rRim * rBark;
            float rFade = smoothstep(-2.4, 0.6, py) * ringElev * ringLow;
            c = mix(c, rTrunk, max(rBranch, rMask) * (0.241 + 0.151 * id) * rFade);
        }
    }
    float dStand = (17.91 - eye.z) / max(0.08, ray.z);
    vec2 pStand = eye.xy + dStand * ray.xy;
    float zFade = smoothstep(0.18, 0.45, ray.z) * (1.0 - smoothstep(13.5, 16.8, eye.z));
    float xFade = 1.0 - smoothstep(15.5, 19.6, abs(pStand.x));
    float yFade = smoothstep(-8.2, -5.5, pStand.y) * (1.0 - smoothstep(13.8, 17.4, pStand.y));
    float standWin = zFade * xFade * yFade;
    vec4 nearWood = vec4(0.0);
    if (standWin > 0.001) { nearWood = stand(pStand); }
    vec4 nearRing = vec4(0.0);
    if (standWin < 0.999) { nearRing = sporeNearStand(eye, ray, t, sunDir); }
    vec4 wood = mix(nearRing, nearWood, standWin);
    c = c * (1.0 - wood.w) + wood.xyz + vec3(0.041, 0.023, 0.069) * wood.w;
    vec4 roof = sporeCanopyDome(eye, ray, t, sunDir);
    c = c * (1.0 - roof.w) + roof.xyz * roof.w;
    float horizonMist = bell(ray.y * 6.8) * 0.42;
    c = mix(c, vec3(0.317, 0.211, 0.391), horizonMist);
    float belowMist = smoothstep(0.02, 0.32, -ray.y);
    c = mix(c, vec3(0.132, 0.114, 0.168), belowMist * 0.82);
    float occlude = sat(max(wood.w, roof.w));
    float sunDist = length(ray - sunDir);
    c += vec3(27.717, 13.91, 3.71) * bell(91.11 * sunDist) * (1.0 - 0.671 * occlude);
    c += vec3(2.031, 0.831, 0.291) * bell(sunDist * 13.71) * (1.0 - 0.32 * roof.w);
    return c;
}

vec3 canopy(vec3 eye, vec3 ray, float t) {
    float view = sporeView();
    if (view <= 0.0) { return canopyRest(eye, ray, t); }
    if (view >= 1.0) { return canopyWorld(eye, ray, t); }
    return mix(canopyRest(eye, ray, t), canopyWorld(eye, ray, t), view);
}

float shafts(vec2 uv, float depth) {
    vec2 p = clamp(uv*vec2(448.0,288.0)-vec2(0.5),vec2(0.0),vec2(446.999,286.999));
    ivec2 i = ivec2(p);
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(frameTex,i,0),texelFetch(frameTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(frameTex,i+ivec2(0,1),0),texelFetch(frameTex,i+ivec2(1,1),0),f.x);
    vec4 w = mix(a,b,f.y);
    vec4 v = clamp(vec4(depth/5.355)-vec4(0.0,1.0,2.0,3.0),vec4(0.0),vec4(1.0));
    return dot(v,w-vec4(0.0,w.x,w.y,w.z));
}
// Minimize the distance to a bowed thread in the plane normal to the
// sight line. Each segment seeds the continuous quadratic, even edge-on.
float silk(vec3 q, vec3 axis, float sag, vec3 ray, float limit, float id, float t) {
    vec3 curve = vec3(0.0,4.0*sag,0.0);
    vec3 tangent = axis-curve;
    vec3 a = q-ray*dot(q,ray);
    vec3 b = tangent-ray*dot(tangent,ray);
    vec3 c = curve-ray*dot(curve,ray);
    float best = 1000.0;
    float u = 0.0;
    vec3 start = a;
    for (int k = 1; k<=4; k++) {
        float f = float(k)*0.25;
        vec3 stop = a+f*(b+f*c);
        vec3 dir = stop-start;
        float j = sat(-dot(start,dir)/max(dot(dir,dir),0.00000001));
        vec3 delta = start+j*dir;
        float r = dot(delta,delta);
        if (r<best) { best = r; u = f+0.25*(j-1.0); }
        start = stop;
    }
    float aa = 0.491/max(resolution.y,171.0);
    if (best>sq(0.041+4.0*aa*(length(q)+3.0))) { return 0.0; }
    for (int k = 0; k<3; k++) {
        vec3 dir = b+2.0*u*c;
        vec3 delta = a+u*(b+u*c);
        u = sat(u-dot(delta,dir)/max(dot(dir,dir),0.0000001));
    }
    float d = dot(q+u*(tangent+u*curve),ray);
    if (d<=0.003 || d>limit) { return 0.0; }
    float wd = 0.00031+aa*d;
    float line = length(a+u*(b+u*c))/wd;
    if (line>3.71) { return 0.0; }
    float glitter = 0.491+2.79*pow(sat(0.5+0.5*sin(u*71.71+id+2.0*t)),11.0);
    return bell(line)*glitter*smoothstep(0.003,0.047,d);
}
vec4 webbing(vec3 eye, vec3 ray, vec4 src, float t) {
    float motion = sporeView();
    bool hidden = ray.x < -0.389 || ray.x > 0.78 || ray.y > 0.479 || ray.y < -0.551 || src.a < 1.411;
    if (hidden && motion<=0.0) { return src; }
    vec3 sum = vec3(0.0);
    vec3 moved = vec3(0.0);
    for (int bed = 0; bed<3; bed++) {
        if (bed>0 && motion<=0.0) { break; }
        int capId = 0;
        if (bed==1) { capId = 6; }
        if (bed==2) { capId = 8; }
        vec3 center = cluster(capId).xyz+vec3(0.0,1.171,0.0)-eye;
        vec3 separation = center-ray*clamp(dot(center,ray),0.0,src.a);
        if (dot(separation,separation)>12.25) { continue; }
        for (int nThread = 0; nThread<23; nThread++) {
            int i = bed*23+nThread;
            if (i>=64) { break; }
            float id = float(i);
            vec4 foot = texelFetch(linksTex,ivec2(i,0),0);
            vec4 endPoint = texelFetch(linksTex,ivec2(i,1),0);
            float seed = foot.w;
            vec3 stalk = foot.xyz;
            vec3 axis = endPoint.xyz;
            if (motion>0.0) {
                vec3 mid = stalk-eye+axis*0.5;
                vec3 delta = mid-ray*clamp(dot(mid,ray),0.0,src.a);
                if (dot(delta,delta)<sq(0.5*length(axis)+endPoint.w+0.37)) {
                    float glint = silk(stalk-eye,axis,endPoint.w,ray,src.a,id,t);
                    moved += vec3(1.531,0.957,0.417)*(1.0+0.719*step(0.671,seed))*glint*(0.217+0.911*seed);
                }
                if (bed>0 || hidden || motion>=1.0) { continue; }
            }
            vec2 n = vec2(axis.z,-axis.x);
            float side = dot(ray.xz,n);
            if (abs(side) < 0.01) { continue; }
            float lengthZ = dot(stalk.xz-eye.xz,n)/side;
            if (lengthZ > src.a || lengthZ < 0.31) { continue; }
            vec3 pos = eye+ray*lengthZ-stalk;
            float s = dot(axis.xz,pos.xz)/max(0.001,dot(axis.xz,axis.xz));
            if (s < 0.0 || s > 1.0) { continue; }
            float droop = 4.0*s*(1.0-s)*endPoint.w;
            float line = abs(pos.y-s*axis.y+droop);
            float wd = 0.00031+0.491*lengthZ/max(resolution.y,171.0);
            if (line>wd*3.71) { continue; }
            float glitter = 0.491+2.79*pow(sat(0.5+0.5*sin(s*71.71+id+2.0*t)),11.0);
            sum += vec3(1.531,0.957,0.417)*(1.0+1.171*step(0.671,seed)*s)*bell(line/wd)*glitter*(0.217+0.911*seed);
        }
    }
    if (motion>0.0) { sum = mix(sum,moved,motion); }
    return vec4(src.rgb+sum*filaments,src.a);
}
// Bent blades and smaller paired shoots share one root. Measure the
// width at the local tilt and keep the tip narrower than its wet rim.
vec4 grass(vec3 eye, vec3 ray, vec4 src, float t) {
    float motion = sporeView();
    if (ray.y>0.611 && motion<=0.0) { return src; }
    vec4 lightSum = vec4(0.0);
    vec2 through = vec2(1.0);
    // Visit both sets of rooted blades in increasing order of ray depth.
    int row = 0;
    int column = 0;
    int nextRow = 1;
    int nextColumn = 1;
    float zRay = max(0.011,ray.z);
    float xRay = 1.0;
    if (motion>0.0) {
        row = int(floor((eye.z-1.531)/0.291));
        column = int(floor(eye.x/0.641+10.5));
        if (ray.z<0.0) { nextRow = -1; row = min(row,24); } else { row = max(-49,row+1); }
        if (ray.x<0.0) { nextColumn = -1; } else { column++; }
        zRay = float(nextRow)*max(0.000001,abs(ray.z));
        xRay = float(nextColumn)*max(0.000001,abs(ray.x));
    }
    for (int i = 0; i<96; i++) {
        if (motion<=0.0 && i>=15) { break; }
        if (motion<=0.0) { row = i; }
        float id = float(row);
        float z = 1.531+id*0.291;
        float d = (z-eye.z)/zRay;
        int index = row;
        float facing = abs(ray.z);
        vec2 p = eye.xy+ray.xy*d;
        bool crossing = false;
        if (motion>0.0) {
            if (row< -49 || row>24 || abs(ray.z)<0.000001) { d = 1000.0; }
            if (column>=0 && column<22 && abs(ray.x)>=0.000001) {
                float x = (float(column)-10.5)*0.641;
                float sideD = (x-eye.x)/xRay;
                if (sideD<d) {
                    crossing = true;
                    d = sideD;
                    p = eye.zy+ray.zy*d;
                    z = x;
                    index = 74+column;
                    id = float(index);
                    facing = abs(ray.x);
                    column += nextColumn;
                }
            }
            if (!crossing) {
                if (row<0) { index += 74; }
                row += nextRow;
            }
            if (d<=0.003) { continue; }
            if (p.y>2.121 && ray.y>=0.0) { break; }
        }
        if (d>=src.a) { break; }
        if (motion>0.0 && (p.y>2.121 || p.y<0.0)) { continue; }
        float fade = 1.0;
        if (motion>0.0) {
            fade = smoothstep(0.003,0.051,d)*smoothstep(0.011,0.13,facing)*(1.0-smoothstep(8.73,13.1,d));
            if (index>=15 || ray.y>0.611) { fade *= motion; }
            else { fade = mix(1.0,fade,motion); }
            if (fade<=0.0) { continue; }
        }
        float spacing = 0.361+0.037*sin(id*13.0);
        int cell = int(floor(p.x/spacing))+32;
        if (cell<0 || cell>=64) { continue; }
        vec4 root = texelFetch(linksTex,ivec2(cell,2+index),0);
        float b = root.w;
        float v = (p.y-root.y)/max(root.z,0.00001);
        if (v<=0.0 || v>=1.0 || root.z<0.05) { continue; }
        float sway = 0.031*sin(2.0*t+1.371*root.x+z);
        float lean = 0.137*sin(float(cell)*23.71+id);
        float u = p.x-root.x-sway*v;
        float offset = u-v*(0.311+0.617*v)*lean;
        float width = (0.0037+0.007*b)*(1.0-v*v);
        float blade = abs(offset)-width;
        float partner = u+v*(lean+0.033);
        float tip = sat(1.571*v);
        float lateral = abs(partner)-0.019*(0.713+0.417*b)*sqrt(tip*(1.0-tip));
        if (tip<1.0 && lateral<blade) {
            blade=lateral;
            offset=partner;
        }
        float aa = 0.00041+0.00083*d;
        float bead = length(vec2(offset,(v-0.919)*root.z));
        float drop = 1.0-smoothstep(0.0047*b,0.003+0.011*b+aa,bead);
        float mask = max(drop,1.0-smoothstep(-aa,aa,blade));
        mask *= fade;
        if (mask<0.001) { continue; }
        float spine = bell(offset*491.0);
        float edge = bell((blade+0.0017)*317.0);
        float curl = sq(sat(0.53-offset*37.0));
        float soft = smoothstep(0.131,0.73,v);
        vec3 green = mix(vec3(0.011,0.019,0.003),vec3(0.171,0.211,0.017),soft*b);
        vec3 lit = green*(0.411+1.17*curl+0.371*spine)+vec3(1.391,0.811,0.137)*edge*v*sq(b);
        float shine = bell((v-0.831+0.141*b)*83.1)*sq(b);
        lit += vec3(1.37,1.071,0.611)*dew*drop*(0.219+0.911*b);
        lit += vec3(6.17,4.71,2.11)*shine*dew;
        vec2 alpha = vec2(mask,smoothstep(0.0,0.74,mask));
        vec2 weight = through*alpha;
        lightSum += vec4(weight.x*lit,weight.y*d);
        through *= vec2(1.0)-alpha;
        if (through.x<=0.0) { break; }
    }
    return lightSum+vec4(src.rgb*through.x,src.a*through.y);
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float t = phase();
    float ground = traceBed(eye,ray);
    float level = 0.111+0.007*sin(2.0*t);
    float water = waterDepth(eye,ray,level);
    if (water>=40.0 && sporeView()>=1.0) { water=53.0; }

    ground = min(ground,water);
    vec3 hit = traceCap(eye,ray,ground,t);
    vec3 p = eye+ray*hit.x;
    vec3 c = vec3(0.0);
    if (hit.y >= 0.0) {
        vec4 seed = cluster(int(hit.y));
        c = flesh((p-seed.xyz)/seed.w,ray,hit.y,t);
    } else if (ground==water) { c=trickle(p,ray,t); }
    else if (ground < 40.0) { c = moss(p,ray,t); }
    else { c = canopy(eye,ray,t); }
    float fog = 1.0-exp(-0.0127*sq(max(0.0,hit.x-4.17))*veil);
    if (hit.x < 40.0) { c = mix(c,vec3(0.317,0.211,0.391),fog); }
    if (hit.x>27.0 && hit.x<40.0 && sporeView()>0.0) {
        c = mix(c,canopy(eye,ray,t),smoothstep(27.0,39.0,hit.x)*sporeView());
    }
    float r = length(ray-mainSun());
    vec2 diff = (ray-mainSun()).xy;
    float a = atan(diff.y,diff.x+0.000001);
    float flare = pow(max(0.0,cos(11.0*a+0.73)),17.0)*bell(8.31*r);
    float scatter = shafts(uv,hit.x)*veil;
    float beam = bell((diff.x+diff.y)*3.371);
    float pencil = bell((0.731*diff.x+diff.y)*9.17);
    // The backlit haze stays diffuse on the side away from the sun.
    float forwardLight = mix(1.0,smoothstep(-0.23,0.53,dot(ray,mainSun())),sporeView());
    beam *= forwardLight;
    pencil *= forwardLight;
    flare *= mix(1.0,smoothstep(0.13,2.1,hit.x),sporeView());
    c += vec3(1.17,0.597,0.211)*flare;
    c += vec3(1.411,0.611,0.317)*scatter*(0.047+0.59*beam+0.417*pencil+2.117*bell(6.711*r));
    return webbing(eye,ray,grass(eye,ray,litter(eye,ray,vec4(c,hit.x)),t),t);
}

void main() { fragColor = draw(v_texCoord); }
