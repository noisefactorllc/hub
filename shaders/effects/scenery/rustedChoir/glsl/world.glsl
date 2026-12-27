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
uniform float corrosion;
uniform float mistDepth;
uniform float wetness;
uniform float cutting;
uniform float sprayMist;
uniform float focus;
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

float clockPhase() { return 6.28318530718*fract(time); }
float yard() { return 48.0*fract(travel); }
float saw(float z, float scale) { return z-scale*floor(z/scale); }
float center(float z, float scale) { return z-scale*floor(z/scale+0.5); }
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

float choirView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = clockPhase();
    return vec3((approach-0.5)*0.831+0.037*sin(5.0*t),1.011+0.571*altitude+0.013*sin(16.0*t),yard());
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.5);
    float outboard = max(0.0,abs(eye.x)-1.18);
    float flank = mix(1.34,3.67,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(1.18,abs(eye.x))+outboard/(1.0+outboard/flank));
    float railClearance = 0.39+0.36*smoothstep(0.75,1.72,abs(eye.x));
    eye.y = max(railClearance,eye.y);
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float narrow = 1.0-smoothstep(0.51,1.76,resolution.x/resolution.y);
    vec2 f = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.31);
    if (rigChanged()) { f *= rigFov(); }
    f = turn(f,0.0071*sin(7.0*t)+0.0061*sin(13.0*t));
    vec2 yz = turn(vec2(f.y,0.939-0.271*narrow),-0.117-0.021*cos(2.0*t)-0.071*narrow);
    vec2 xz = turn(vec2(f.x,yz.y),0.097*(approach-0.5)+0.011*cos(3.0*t));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float rustNoise(vec2 p, float cells) {
    vec2 q = vec2(p.x,p.y*cells/48.0);
    vec2 f = fract(q);
    f = f*f*(vec2(3.0)-2.0*f);
    vec2 a = floor(q);
    float y = saw(a.y,cells);
    float z = saw(a.y+1.0,cells);
    return mix(mix(hashCell(ivec2(vec2(a.x,y))),hashCell(ivec2(vec2(a.x+1.0,y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,z))),hashCell(ivec2(vec2(a.x+1.0,z))),f.x),f.y);
}
float rustLayer(vec2 p, float cells) {
    return 0.51*rustNoise(p,cells)+0.271*rustNoise(vec2(p.x*2.1,p.y),cells*2.0)
        +0.143*rustNoise(vec2(p.x*4.31,p.y),cells*4.0)+0.073*rustNoise(vec2(p.x*8.911,p.y),cells*8.0);
}
float arcZ(float t) { return 12.61+0.93*sin(2.0*t); }
float arcY(float t) { return 5.617+0.717*cos(2.0*t)+0.147*sin(6.0*t); }
float arcPower(float t) {
    return cutting*(0.871+0.117*sin(22.0*t)+0.17*sin(51.0*t)+0.061*cos(7.0*t));
}

vec3 torch(vec3 p, float t) {
    vec3 r = vec3(p.x-5.571,p.y-arcY(t),center(p.z-arcZ(t),24.0));
    float d = dot(r,r);
    return (vec3(3.87,0.891,0.111)*exp(-0.117*d)+vec3(5.11,7.91,19.31)*exp(-2.717*d))*arcPower(t);
}
// Ragged edges expose successive primer, iron and scale layers.
// Sample the same periodic field above the chip to light its lip.
vec3 oxidize(vec3 p, vec3 pigment, float wear, float dist) {
    vec2 q = vec2(p.y+0.23*p.x+0.16*sin(p.z*0.65449847),p.z+0.21*p.x);
    float sheet = rustLayer(vec2(0.52*q.x,q.y),17.0);
    float tear = rustLayer(vec2(1.51*q.x+0.47*sheet,q.y),63.0);
    float drip = rustLayer(vec2(0.27*q.x+0.09*sheet,q.y),501.0);
    float scab = rustLayer(vec2(6.4*q.x+0.43*tear,q.y),397.0);
    float relief = rustNoise(vec2(6.4*q.x+0.25+0.43*tear,q.y),397.0)-scab;
    float grain = mix(rustNoise(vec2(47.0*q.x,q.y),2832.0),0.47,smoothstep(4.0,24.0,dist));
    float fade = smoothstep(4.0,18.0,dist);
    float field = 0.39*sheet+0.21*tear+0.17*drip+0.16*mix(scab,0.51,fade)+0.07*grain+0.29*corrosion+wear;
    float edge = field-0.779;
    float aa = 0.011+0.028*fade;
    float crust = smoothstep(-aa,aa,edge);
    float lift = bell((edge+0.009)/(aa*1.4));
    float scar = smoothstep(0.38,0.72,drip)*smoothstep(0.32,0.66,sheet);
    vec3 paint = pigment*(0.56+0.83*tear)*mix(vec3(1.0),vec3(0.33,0.16,0.08),scar);
    vec3 oxide = mix(vec3(0.021,0.014,0.012),vec3(0.681,0.161,0.031),sq(sat(1.41*mix(scab,0.53,0.79*fade)+0.27*grain-0.37*drip)));
    vec3 c = mix(paint,oxide,crust);
    c *= 1.0-0.64*bell((edge-0.024)/aa);
    c += vec3(0.95,0.49,0.18)*lift*(1.0-0.73*fade)*sat(0.36+2.6*relief*(1.0-fade));
    return c*(0.27+grain*0.73+drip*0.68)*max(0.16,0.76+relief*(1.07+crust)*(1.0-0.83*fade));
}
vec3 steel(vec3 p, vec3 norm, vec3 color, float t) {
    float diffuse = sat(dot(norm,normalize(vec3(0.49,0.931,-0.173))));
    vec3 light = vec3(0.197,0.231,0.261)+vec3(1.41,1.391,1.23)*diffuse;
    float bounce = exp(-p.y*0.471);
    return color*(light+torch(p,t)+vec3(0.291,0.199,0.139)*bounce)+vec3(0.009,0.011,0.013)*diffuse;
}
float hullX(float y, float z) {
    float edge = abs(center(z+6.31,24.0));
    float bow = smoothstep(6.31,11.99,edge);
    float waterline = smoothstep(0.21,3.417,y);
    float prow = smoothstep(2.47,8.17,y);
    return -3.791-1.791*(1.0-waterline)-3.23*bow+(0.91+1.641*bow)*prow;
}
float ribX(float y) {
    return 5.967+1.717*sq(clamp((y-5.17)/4.617,-1.0,1.0));
}
vec2 freighters(vec3 site, float motion) {
    // Close the outboard plating about each keel. Keep the open hold,
    // the deck structures and the flared bow on the far flank too.
    vec3 p = site;
    if (motion>0.0) {
        float extra = 107.0*(1.0-motion);
        if (p.x<0.0) { p.x = max(p.x,-19.41-extra-p.x); }
        else { p.x = min(p.x,24.11+extra-p.x); }
    }
    float y = p.y;
    float z = p.z;
    if (p.x < 0.0) {
        float d = max(p.x-hullX(y,z),max(0.271-y,y-10.91));
        float rear = abs(center(z+6.31,24.0));
        d = max(d,rear-11.131);
        float bitt = max(abs(p.x+4.341)-1.137,max(abs(y-9.417)-0.417,abs(center(z-4.791,24.0))-0.537));
        d = min(d,bitt);
        float cabin = max(p.x+5.971,max(abs(y-12.21)-1.331,rear-3.11));
        if (cabin < d) { return vec2(cabin,4.0); }
        return vec2(d,1.0);
    }
    float u = ribX(y)-p.x;
    float frame = abs(center(z,1.5));
    float ribs = max(u,frame-0.097);
    float deck = min(abs(y-1.441)-0.411,abs(y-8.87)-0.197);
    float rail = max(u-0.17,deck);
    float shell = min(max(u+0.13,y-1.611),min(rail,min(ribs,u+3.61)));
    float cut = max(abs(y-5.341)-3.741,abs(center(z-2.71,24.0))-2.441);
    float plating = max(u+0.061,cut);
    float d = max(min(shell,plating),max(0.271-y,y-9.031));
    float ladder = max(abs(p.x-5.691)-0.033,max(abs(center(p.z-8.7,24.0))-0.291,abs(p.y-4.511)-3.911));
    float stringer = abs(abs(center(p.z-8.7,24.0))-0.291)-0.027;
    float rung = abs(center(p.y,0.331))-0.021;
    ladder = max(ladder,min(stringer,rung));
    float cleat = max(abs(p.x-6.611)-0.971,max(abs(center(z-9.0,24.0))-0.047,abs(center(y-1.23,2.311))-0.051));
    ladder = min(ladder,max(cleat,abs(p.y-4.711)-3.73));
    float handrail = max(abs(p.x-6.911)-0.047,abs(p.y-9.51)-0.59);
    handrail = max(handrail,min(abs(center(p.y-9.17,0.447))-0.039,abs(center(z,1.5))-0.051));
    if (min(ladder,handrail) < d) { d = min(ladder,handrail); }
    float deckhouse = max(7.571-p.x,max(abs(y-10.13)-1.13,abs(center(z-5.31,12.0))-3.717));
    float wheelhouse = max(8.171-p.x,max(abs(y-12.013)-0.871,abs(center(z-4.171,24.0))-2.761));
    if (min(wheelhouse,deckhouse) < d) { return vec2(min(wheelhouse,deckhouse),4.0); }
    if (max(y-8.511,1.841-y) < 0.0 && plating > shell) {
        if (frame > 0.117 && u < -2.31) { return vec2(d,3.0); }
        return vec2(d,2.0);
    }
    return vec2(d,1.0);
}
vec2 hitShips(vec3 eye, vec3 ray, float limit) {
    float motion = choirView();
    float d = 1.831/max(0.01,abs(ray.x));
    float end = min(108.0,limit);
    float safe = 0.718;
    if (motion>0.0) {
        // Intersect the lane and vertical limits in ray order. In
        // particular a mirrored ray starts beneath both freighters.
        float entry = 0.0;
        // Include the growing hit tolerance at the closest possible
        // flank so almost-parallel rays reach the first plate directly.
        if (eye.x>-2.8779 && eye.x<5.6369) {
            float gap = 5.6369-eye.x;
            if (ray.x<0.0) { gap = eye.x+2.8779; }
            entry = gap/(abs(ray.x)+0.000913);
        }
        if (eye.y>13.67) {
            if (ray.y>=0.0) { return vec2(138.0,0.0); }
            entry = max(entry,(eye.y-13.67)/(-ray.y));
        }
        if (eye.y<0.15) {
            if (ray.y<=0.0) { return vec2(138.0,0.0); }
            entry = max(entry,(0.15-eye.y)/ray.y);
        }
        d = mix(d,entry,motion);
        safe = mix(safe,0.985/max(1.0,abs(ray.x)+0.87*abs(ray.y)+0.86*abs(ray.z)),motion);
    }
    for (int i = 0; i < 128; i++) {
        if (d>end || (i>=91 && motion<=0.0)) { break; }
        vec3 p = eye+ray*d;
        if (p.y>14.07 && (ray.y>=0.0 || motion<=0.0)) { break; }
        if (motion>0.0 && p.y<0.15 && ray.y<=0.0) { break; }
        vec2 hit = freighters(p,motion);
        if (hit.x < 0.0031+d*0.000913) { return vec2(d,hit.y); }
        float h = hit.x*safe;
        if (p.x>=0.0 && p.x<5.61 && (ray.x>0.0 || motion<=0.0)) {
            h = max(h,(5.61-p.x)/max(0.01,ray.x));
        }
        float stride = 0.011+d*0.001131;
        if (p.x<0.0) { stride = 0.079+d*0.0081; }
        stride = mix(stride,0.0061+d*0.00137,motion);
        d += max(stride,h);
    }
    return vec2(138.0,0.0);
}
vec3 plate(vec3 p, float id, float dist, float t) {
    float e = 0.0061+dist*0.001;
    float motion = choirView();
    float a = freighters(p,motion).x;
    vec3 normal = vec3(freighters(p+vec3(e,0.0,0.0),motion).x-a,freighters(p+vec3(0.0,e,0.0),motion).x-a,freighters(p+vec3(0.0,0.0,e),motion).x-a);
    vec3 n = normalize(normal+vec3(0.000001));
    float z = p.z+0.71*(p.x+0.031)*smoothstep(0.81,0.97,abs(n.z));
    float ship = step(24.0,saw(p.z+18.31,48.0));
    float h = abs(center(p.y-0.617,1.31));
    float seam = abs(center(z+floor((p.y-0.617)/1.31)*1.0,4.0));
    float joint = min(h,seam);
    float rivet = length(vec2(center(z,0.25),h-0.081));
    vec3 paint = vec3(0.501,0.053,0.029);
    paint = mix(paint,vec3(0.271,0.031,0.019),smoothstep(6.4,7.4,p.y));
    if (p.x < 0.0) {
        paint = mix(paint,vec3(0.117,0.141,0.139),ship*0.27*smoothstep(1.71,3.417,p.y));
        float hawse = length(vec2(center(p.z-3.611,24.0),p.y-5.431));
        float groove = abs(hawse-0.32);
        paint *= 0.047+0.953*smoothstep(0.21,0.32,hawse);
        paint += vec3(0.371,0.211,0.13)*bell(31.7*groove);
    }
    if (id > 1.5) { paint = vec3(0.051,0.063,0.061); }
    if (id > 3.5) { paint = vec3(0.671,0.741,0.693); }
    float peel = rustNoise(vec2(p.y*0.317,p.z),13.0);
    float damage = 0.17*bell(joint*6.471)-0.011+0.273*(peel-0.51);
    vec3 albedo = oxidize(vec3(p.x,p.y,p.z+0.81*p.x*abs(n.z)),paint,damage,dist*(1.0+0.81*smoothstep(7.0,17.0,dist)));
    float rim = bell((joint-0.029)*83.13)+bell((rivet-0.021)*119.3);
    albedo *= 1.0-0.71*bell(joint*107.0)-0.61*bell(rivet*31.0);
    albedo += vec3(0.117,0.091,0.049)*rim;
    if (id > 3.5) {
        vec2 q = abs(vec2(center(z,1.0),center(p.y-10.26,1.871)));
        float lit = smoothstep(0.29,0.341,max(q.x,q.y));
        albedo *= 0.061+0.94*lit;
    }
    // Delamination spreads out from rivets and butt seams. A broken
    // edge picks up the sky while the gap beneath it stays nearly black.
    if (p.x<0.0 && dist<22.0) {
        float wet = rustLayer(vec2(p.y*1.61,z),49.0);
        float flake = rustNoise(vec2(p.y*14.371,z),487.0);
        float crease = wet+0.147*peel+0.173*bell(8.34*joint)+0.13*(flake-0.5)-0.734;
        float feather = 0.011+0.0021*dist;
        float weather = 1.0-smoothstep(11.0,22.0,dist);
        float iron = smoothstep(-feather,feather,crease);
        vec3 oxide = mix(vec3(0.041,0.017,0.013),vec3(0.349,0.107,0.034),sq(flake));
        albedo = mix(albedo,oxide,iron*weather*0.871);
        float crack = bell(crease/(feather+0.004));
        float lip = bell((crease+0.031)/(feather+0.003));
        albedo *= 1.0-0.811*crack*weather;
        albedo += vec3(0.53,0.169,0.038)*lip*weather*flake;
    }
    // A weather deck is plated across the beam. Recessed hatch
    // covers and their dog bolts stay registered with the steelwork.
    float weatherDeck = motion*smoothstep(0.82,0.98,abs(n.y));
    if (weatherDeck>0.0) {
        float lane = abs(center(p.x+0.11,1.271));
        float butt = abs(center(p.z+floor((p.x+0.11)/1.271)*1.5,3.0));
        float cut = min(lane,butt);
        float pin = length(vec2(lane-0.083,center(p.z,0.25)));
        float wash = rustNoise(vec2(1.37*p.x,p.z),109.0);
        vec3 base = vec3(0.167,0.073,0.033);
        if (id>3.5) { base = vec3(0.273,0.257,0.201); }
        vec3 paintDeck = oxidize(vec3(0.31*p.y,p.x,p.z),base,0.07+0.18*bell(cut*8.0),dist);
        vec2 hatch = abs(vec2(center(p.x-0.27,3.81),center(p.z+1.11,6.0)))-vec2(0.871,1.451);
        float lid = max(hatch.x,hatch.y);
        float stroke = 1.0/(0.017+0.001*dist);
        paintDeck *= (0.73+0.49*wash)*(1.0-0.81*bell(cut*stroke));
        paintDeck *= 0.63+0.37*smoothstep(-0.031,0.0,lid);
        paintDeck += vec3(0.169,0.097,0.051)*(bell((lid-0.043)*stroke)+bell((pin-0.027)*stroke));
        paintDeck *= 1.0-0.81*bell(lid*stroke);
        albedo = mix(albedo,paintDeck,weatherDeck);
    }
    vec3 c = steel(p,n,albedo,t);
    if (id > 1.5 && id < 3.5) {
        float recess = min(p.x,24.11+107.0*(1.0-motion)-p.x)-ribX(p.y);
        c *= 0.049+0.81*exp(-3.47*max(0.0,recess));
        c += vec3(0.047,0.033,0.029)*bell(recess*51.3);
        float rimEdge = bell((abs(center(p.z,1.5))-0.097)*37.1);
        c += vec3(0.249,0.171,0.097)*rimEdge*bell(4.41*recess);
        float beam = abs(center(p.y-0.37,1.49));
        c += vec3(1.43,0.47,0.079)*arcPower(t)*exp(-0.12*(sq(p.y-arcY(t))+sq(center(p.z-arcZ(t),24.0))))*(0.014+0.427*rimEdge)*bell(1.1*recess);
        c *= 0.47+0.53*smoothstep(0.0,0.121,beam);
        c += vec3(0.021,0.037,0.041)*bell(21.61*(beam-0.121));
    }
    float lower = bell((p.y-2.91)*0.813);
    float leakage = rustNoise(vec2(p.y*0.571,p.z),131.0);
    float wetEdge = pow(sat(dot(n,normalize(vec3(0.933,-0.143,-0.34)))),18.0);
    c += vec3(0.173,0.137,0.119)*wetEdge*leakage*lower;
    return c*(0.43+0.571*smoothstep(0.37,1.73,p.y));
}

float skyAzimuth(vec2 xz) {
    if (abs(xz.x)<0.0000001) { return 1.570796327*(step(0.0,xz.y)-step(xz.y,0.0)); }
    return atan(xz.y,xz.x);
}

float skyRingNoise(float u, float cells) {
    float x = u*cells;
    float i = floor(x);
    float f = fract(x);
    f = f*f*(3.0-2.0*f);
    float a = saw(i,cells);
    float b = saw(i+1.0,cells);
    return mix(hashCell(ivec2(vec2(a,cells+17.0))),hashCell(ivec2(vec2(b,cells+17.0))),f);
}

float skyFbm4(vec2 q) {
    vec2 p = q;
    float a = 0.52;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float skyFbm5(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float segDist2(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p-a;
    vec2 ba = b-a;
    float h = clamp(dot(pa,ba)/max(0.000001,dot(ba,ba)),0.0,1.0);
    return length(pa-ba*h);
}

// 360-degree distant coastal headland, beached freighter hulks, and shipbreaking cranes.
// Returns vec3(combinedSil, craneDetail, warmBeaconGlow).
vec3 coastalYard(vec3 ray) {
    if (ray.y < -0.025 || ray.y > 0.30) { return vec3(0.0); }
    float az = skyAzimuth(ray.xz);
    float u = fract(az*0.15915494309+0.5);
    float baseCut = smoothstep(-0.020,0.004,ray.y);
    // Low misty coastal headland and harbor seawall across the bay.
    float headland = 0.018+0.013*(0.5+0.5*sin(2.0*az+0.64))+0.010*(0.5+0.5*sin(5.0*az-1.18))
        +0.009*skyRingNoise(u,24.0)+0.005*skyRingNoise(u,48.0);
    float sil = (1.0-smoothstep(headland-0.005,headland+0.007,ray.y))*baseCut*0.78;
    // Far beached freighter hulks and stepped aft superstructures in 10 periodic slots.
    float sH = u*10.0;
    float idH = saw(floor(sH),10.0);
    float fH = fract(sH)-0.5;
    float h1 = hashCell(ivec2(vec2(idH,41.0)));
    float h2 = hashCell(ivec2(vec2(idH,73.0)));
    float h3 = hashCell(ivec2(vec2(idH,97.0)));
    if (h1 > 0.26 && ray.y < 0.14) {
        float offH = (h2-0.5)*0.12;
        float halfLen = 0.20+0.11*h3;
        float lx = fH-offH;
        float endFade = 1.0-smoothstep(halfLen-0.025,halfLen+0.012,abs(lx));
        float sheer = 0.008*sq(clamp(lx/max(0.05,halfLen),-1.0,1.0));
        float hullTop = 0.040+0.022*h2+sheer;
        float hullSil = endFade*(1.0-smoothstep(hullTop-0.003,hullTop+0.005,ray.y))*baseCut;
        float bSide = h3 > 0.5 ? 1.0 : -1.0;
        float bx = lx-bSide*(halfLen*0.44);
        float bridgeH = hullTop+0.022+0.015*h1;
        float bridgeSil = (1.0-smoothstep(0.052,0.068,abs(bx)))*(1.0-smoothstep(bridgeH-0.003,bridgeH+0.005,ray.y))*baseCut;
        float stackSil = (1.0-smoothstep(0.011,0.018,abs(bx+bSide*0.016)))*(1.0-smoothstep(bridgeH+0.014,bridgeH+0.020,ray.y))*baseCut;
        float depthWeight = 0.62+0.34*h1;
        sil = max(sil,max(hullSil,max(bridgeSil,stackSil))*depthWeight);
    }
    // Far shipbreaking portal luffing cranes and bridge gantries in 14 periodic slots.
    float crane = 0.0;
    float beacon = 0.0;
    float sC = u*14.0;
    float idC = saw(floor(sC),14.0);
    float fC = fract(sC)-0.5;
    float c1 = hashCell(ivec2(vec2(idC,19.0)));
    float c2 = hashCell(ivec2(vec2(idC,53.0)));
    float c3 = hashCell(ivec2(vec2(idC,89.0)));
    if (c1 > 0.32 && ray.y > -0.01) {
        float cx = (c2-0.5)*0.16;
        float dx = fC-cx;
        float cDepth = 0.58+0.40*c1;
        if (c3 > 0.44) {
            // Portal luffing dockyard crane with angled lattice jib and stay wire.
            float towerY = 0.090+0.044*c2;
            float tFrac = clamp(ray.y/max(0.01,towerY),0.0,1.0);
            float legSpan = 0.042-0.023*tFrac;
            float leg = (1.0-smoothstep(0.004,0.009,abs(abs(dx)-legSpan)))*(1.0-smoothstep(towerY-0.003,towerY+0.004,ray.y));
            float brace = (1.0-smoothstep(0.003,0.008,abs(dx)))*step(abs(dx),legSpan)*(1.0-smoothstep(towerY-0.003,towerY+0.004,ray.y))*0.55;
            float cab = (1.0-smoothstep(0.026,0.035,abs(dx)))*(1.0-smoothstep(0.011,0.016,abs(ray.y-towerY)));
            float dir = c2 > 0.5 ? 1.0 : -1.0;
            vec2 pivot = vec2(0.0,towerY+0.004);
            vec2 tip = vec2(dir*0.23,towerY+0.068+0.032*c1);
            vec2 apex = vec2(0.0,towerY+0.032);
            vec2 tail = vec2(-dir*0.085,towerY+0.008);
            vec2 pLocal = vec2(dx,ray.y);
            float jib = 1.0-smoothstep(0.0032,0.0072,segDist2(pLocal,pivot,tip));
            float stay = 1.0-smoothstep(0.0016,0.0045,segDist2(pLocal,apex,tip));
            float counter = 1.0-smoothstep(0.0028,0.0065,segDist2(pLocal,apex,tail));
            float wire = (1.0-smoothstep(0.0014,0.0042,abs(dx-tip.x)))*smoothstep(0.03,0.05,ray.y)*(1.0-smoothstep(tip.y-0.004,tip.y+0.003,ray.y))*0.65;
            crane = max(max(leg,brace),max(cab,max(jib,max(stay,max(counter,wire)))))*baseCut*cDepth;
            float dTip = length((pLocal-tip)*vec2(0.72,1.0));
            beacon = exp(-sq(dTip/0.014))*cDepth;
        } else {
            // Bridge shipbreaking gantry crane with twin splayed legs and horizontal girder.
            float beamY = 0.098+0.042*c2;
            float tFrac = clamp(ray.y/max(0.01,beamY),0.0,1.0);
            float legX = 0.098-0.018*tFrac;
            float legs = (1.0-smoothstep(0.006,0.012,abs(abs(dx)-legX)))*(1.0-smoothstep(beamY-0.004,beamY+0.005,ray.y));
            float girder = (1.0-smoothstep(0.165,0.185,abs(dx)))*(1.0-smoothstep(0.0065,0.0115,abs(ray.y-beamY)));
            float tx = dx-(c1-0.5)*0.12;
            float trolley = (1.0-smoothstep(0.022,0.030,abs(tx)))*(1.0-smoothstep(0.010,0.015,abs(ray.y-beamY-0.010)));
            float drop = (1.0-smoothstep(0.0016,0.0042,abs(tx)))*smoothstep(0.035,0.055,ray.y)*(1.0-smoothstep(beamY-0.003,beamY+0.003,ray.y))*0.58;
            crane = max(max(legs,girder),max(trolley,drop))*baseCut*cDepth;
            float dYard = length((vec2(dx,ray.y)-vec2(0.0,0.052))*vec2(0.45,1.0));
            beacon = 0.65*exp(-sq(dYard/0.026))*cDepth;
        }
    }
    return vec3(max(sil,crane),crane,beacon);
}

vec3 coastalFog(vec3 ray) {
    vec3 sunDir = normalize(vec3(0.49,0.62,-0.173));
    float sunDot = sat(dot(ray,sunDir));
    float skyLift = sat(1.62*ray.y);
    vec3 coolFog = vec3(0.195,0.362,0.388);
    vec3 litFog = vec3(0.355,0.538,0.506);
    vec3 col = mix(coolFog,litFog,0.32+0.68*sq(sunDot))*(0.78+0.96*skyLift);
    // Subtle warm sodium-ochre coastal scrapyard scatter low along the misty horizon.
    float horizWarm = exp(-sq((ray.y-0.022)/0.078))*(0.42+0.58*mistDepth);
    col += vec3(0.088,0.062,0.036)*horizWarm*(0.65+0.35*sunDot);
    // Soft fog-veiled far coastal silhouettes across open harbor flanks (zero bleed down narrow Z-corridor).
    float flankFade = smoothstep(0.18,0.54,abs(ray.x));
    if (flankFade > 0.001 && ray.y > -0.025 && ray.y < 0.28) {
        vec3 distantYard = coastalYard(ray);
        float veil = (0.44-0.18*mistDepth)*flankFade;
        vec3 silCol = mix(vec3(0.072,0.132,0.148),vec3(0.105,0.168,0.176),0.4*sunDot);
        col = mix(col,silCol,distantYard.x*veil);
    }
    return col;
}

vec3 overcast(vec3 ray, float t) {
    vec2 p = ray.xy/max(0.17,abs(ray.z));
    vec2 wind = vec2(cos(t),sin(t));
    float warp = fbm(p*vec2(2.71,4.37)+0.251*wind);
    float clouds = fbm(p*vec2(4.731,9.31)+vec2(warp*1.37)-0.16*wind);
    vec3 sky = mix(vec3(0.191,0.421,0.439),vec3(0.719,1.241,1.117),1.0-smoothstep(0.117,0.891,ray.y));
    vec3 base = sky*(0.371+0.519*clouds+0.847*warp);
    float motion = choirView();
    if (motion <= 0.0) { return base; }
    // Seam-free 360-degree Cartesian dome cloud projection (zero zenith pinch or ray.z=0 stripes).
    vec2 dome = ray.xz/(0.28+max(0.0,ray.y));
    vec2 wind2 = vec2(cos(2.0*t),sin(2.0*t));
    float domeWarp = skyFbm4(dome*0.86+0.19*wind);
    vec2 cloudUV = dome*1.92+vec2(domeWarp*1.12,-domeWarp*0.88)-0.14*wind;
    float dMain = skyFbm5(cloudUV);
    vec2 sunXZ = normalize(vec2(0.49,-0.173));
    float dSun = skyFbm4(cloudUV+sunXZ*0.24);
    float cloudLit = sat(0.5+2.35*(dMain-dSun));
    float scud = skyFbm4(dome*3.65+0.15*wind+0.07*wind2);
    float cloudFade = smoothstep(0.02,0.26,ray.y);
    vec3 sunDir = normalize(vec3(0.49,0.62,-0.173));
    float sunDot = sat(dot(ray,sunDir));
    vec3 zenithCol = vec3(0.145,0.325,0.352);
    vec3 horizonCol = vec3(0.645,1.095,1.005);
    vec3 domeSky = mix(zenithCol,horizonCol,1.0-smoothstep(0.10,0.88,ray.y));
    float density = mix(0.62,0.36+0.54*dMain+0.58*domeWarp+0.18*scud,cloudFade);
    vec3 bellyTint = mix(vec3(0.58,0.71,0.74),vec3(1.16,1.18,1.08),cloudLit);
    vec3 col = domeSky*density*mix(vec3(1.0),bellyTint,cloudFade*0.72);
    // Diffused silver-ochre overcast sun-break aligned with the ship hull key light.
    float sunBreak = pow(sunDot,4.0)*(0.38+0.62*cloudLit)*smoothstep(0.05,0.35,ray.y);
    col += vec3(0.44,0.52,0.43)*sunBreak*(1.12-0.38*mistDepth);
    // Distant coastal scrapyard sodium/rust horizon scatter.
    float yardGlow = exp(-sq((ray.y-0.055)/0.105))*(0.45+0.55*mistDepth);
    col += vec3(0.145,0.088,0.044)*yardGlow*(0.6+0.4*sunDot);
    // 360-degree far coastal headland, hulks, cranes, and foggy sodium warning beacons.
    if (ray.y > -0.025 && ray.y < 0.30) {
        vec3 distantYard = coastalYard(ray);
        float silMix = distantYard.x*(0.66-0.24*mistDepth);
        vec3 farSteel = mix(vec3(0.052,0.104,0.118),vec3(0.118,0.196,0.206),0.38*mistDepth+0.22*sunDot);
        col = mix(col,farSteel,silMix);
        float az = skyAzimuth(ray.xz);
        float pulse = 0.62+0.38*sin(2.0*t+3.0*az);
        col += vec3(0.96,0.44,0.11)*distantYard.z*pulse*(0.38+0.62*cutting)*(1.05-0.35*mistDepth);
    }
    return mix(base,col,motion);
}

vec3 mist(vec3 ray) {
    vec3 base = vec3(0.247,0.437,0.431)*(0.811+sat(1.71*ray.y));
    float motion = choirView();
    if (motion <= 0.0) { return base; }
    return mix(base,coastalFog(ray),motion);
}

vec2 slab(vec3 e, vec3 v, vec3 r) {
    vec3 t = -e*v;
    vec3 b = abs(v)*r;
    vec3 a = t-b;
    vec3 h = t+b;
    float nearD = max(a.x,max(a.y,a.z));
    float farD = min(h.x,min(h.y,h.z));
    if (nearD <= 0.0 || nearD > farD) { return vec2(144.0); }
    return vec2(nearD,farD);
}
// Clip a local steel assembly, retaining intervals that begin inside it.
vec2 ironSpan(vec3 origin, vec3 invRay, vec3 extent) {
    vec3 mid = -origin*invRay;
    vec3 halfRun = abs(invRay)*extent;
    vec3 lo = mid-halfRun;
    vec3 hi = mid+halfRun;
    return vec2(max(0.002,max(lo.x,max(lo.y,lo.z))),min(hi.x,min(hi.y,hi.z)));
}

// Rolled faces on the hoist, the block and its return hookArc.
float craneRig(vec3 p, float h, float slide, float low, float spread, float fine) {
    float depth = abs(p.z);
    float foot = abs(p.x)+p.y*0.093;
    float run = p.x-slide;
    float lift = abs(run);
    float rope = max(min(lift,abs(lift-0.31))-fine,max(low-p.y,p.y-h));
    float block = max(max(lift-0.381,abs(p.y-low)-0.313),depth-0.217*spread);
    float hookArc = abs(length(vec2(run,p.y-low+0.671))-0.237)-0.072;
    hookArc = max(hookArc,min(run,p.y-low+0.611));
    float neck = max(lift-0.061,abs(p.y-low+0.331)-0.241);
    float pulley = min(block,max(min(hookArc,neck),depth-0.064*spread));
    float truss = min(abs(foot-4.17-abs(center(p.y,2.47)))-0.079,abs(foot-4.217)-0.071);
    truss = min(truss,abs(center(p.y,1.235))-0.041);
    truss = max(truss,max(max(4.171-foot,foot-5.951),max(0.15-p.y,p.y-h)));
    float edge = abs(depth-0.413*spread);
    float bracing = max(truss*0.665,edge-0.051*spread);
    float strut = max(max(abs(foot-4.217)-0.063,depth-0.436*spread),abs(center(p.y,1.235))-0.043);
    bracing = min(bracing,max(strut,max(0.15-p.y,p.y-h)));
    float bars = min(abs(center(p.x,1.0)),abs(center(p.y-h-0.031,0.447)))-fine;
    bars = max(max(bars,abs(p.x)-7.31),max(h-p.y,p.y-h-1.413));
    bars = max(bars,abs(depth-0.861*spread)-fine*spread);
    float support = min(min(pulley,max(rope,depth-fine*spread)),min(bracing,bars));
    // Parabolic service leads. Bound their slope over the closest possible
    // interval so a crossing at the belly of either cable is not skipped.
    if (p.y>h-5.0 && p.x> -5.8 && p.x<slide+1.2) {
        float span = slide+4.61;
        float u = clamp((p.x+4.611)/span,0.0,1.0);
        float sag = 4.0*u*(1.0-u);
        float cable = min(abs(p.y-h+0.29+sag*2.713),abs(p.y-h+sag*3.737))-fine;
        float slope = 1.0+abs(1.0-2.0*u)*14.948/span;
        float divisor = slope+sqrt(slope*slope+59.792*abs(cable)/(span*span));
        float leads = max(2.0*cable/divisor,max(-p.x-4.611,p.x-slide));
        support = min(support,max(leads,depth-fine*spread));
    } else {
        support = min(support,max(max(h-3.93-p.y,-5.11-p.x),p.x-slide-0.53));
    }
    return support;
}

vec2 rigCrossing(vec3 q, vec3 ray, vec3 invRay, float limit, float h, float slide, float low, float spread) {
    vec2 span = ironSpan(q-vec3(0.0,0.5*h+0.71,0.0),invRay,vec3(7.32,0.5*h+0.72,0.97*spread));
    float d = span.x;
    float stop = min(span.y,limit);
    if (d>=stop) { return vec2(limit,0.0); }
    for (int j = 0; j<56; j++) {
        vec3 p = q+ray*d;
        float gap = craneRig(p,h,slide,low,spread,0.017+d*0.00067);
        if (gap<0.0011+d*0.000051) {
            float id = 4.0;
            if (abs(p.x)+0.093*p.y>4.15 && p.y<h) { id = 5.0; }
            return vec2(d,id);
        }
        d += gap*0.92;
        if (d>=stop) { break; }
    }
    return vec2(limit,0.0);
}

// Twin lattice faces on the mast and the tilted boom, joined by cross ties.
float derrickSteel(vec3 p, float y, float spread, float fine) {
    float x = p.x;
    float u = p.y-y;
    float z = abs(p.z);
    float edge = abs(z-0.513*spread);
    float az = abs(x);
    float spine = abs(az-0.759)-0.071;
    float strut = abs(center(p.y-x*1.31,1.11))-0.113;
    float frame = max(az-0.831,min(spine,strut*0.605));
    float tower = max(frame,edge-0.072*spread);
    float crossbar = max(max(az-0.831,z-0.531*spread),abs(center(p.y,1.11))-0.047);
    float crossbrace = max(abs(az-0.766)-0.046,abs(center(p.y-p.z*1.11,1.11))*0.66-0.057);
    tower = min(tower,min(crossbar,max(z-0.55*spread,crossbrace)));
    tower = max(tower,max(u,-p.y));
    float track = abs(x+(u+2.31)*0.731);
    float rail = min(abs(track-0.57)-0.111,strut);
    float truss = max(track-0.717,rail);
    float boom = max(truss*0.604,abs(z-0.357*spread)-0.065*spread);
    float braceTie = max(max(track-0.671,z-0.384*spread),abs(center(u+2.31,1.11))-0.047);
    boom = max(min(boom,braceTie*0.8),max(-u-2.31,u-8.71));
    float cab = max(max(az-1.39,abs(u+2.71)-0.641),z-0.742*spread);
    float railings = max(max(az-1.39,max(-3.12-u,u)),min(abs(u+2.01),abs(center(x+0.41*p.y,1.53)))-0.041);
    cab = min(cab,max(railings*0.92,abs(z-0.651*spread)-0.037*spread));
    float mast = min(abs(az-0.37)-fine,max(az-0.37,abs(center(p.y+x*1.11,0.89))-fine));
    mast = max(max(mast*0.66,max(-u,u-3.11)),abs(z-0.213*spread)-fine*spread);
    float rope = max((abs(x+7.98*u/8.71)-fine)*0.73,max(-u,u-8.71));
    float stay = max((abs(u-3.11+x*0.703)-fine)*0.81,max(x,-7.97-x));
    float line = max(abs(x+7.97)-fine,max(-3.71-u,u-8.71));
    float cables = max(min(rope,min(stay,line)),z-fine*spread);
    float weight = max(max(abs(x+7.97)-0.41,abs(u-8.71)-0.241),z-0.43*spread);
    float r = length(vec2(x+7.97,u+3.831));
    float pulley = max(min(r-0.181,abs(r-0.291)-0.039),z-0.118*spread);
    return min(min(tower,boom),min(min(cab,mast),min(cables,min(weight,pulley))));
}

float derrickCrossing(vec3 eye, vec3 ray, vec3 invRay, float limit, float z, float spread) {
    float phase = saw(z,48.0);
    float side = 1.0-2.0*step(21.0,phase);
    float y = 12.11+0.161*phase;
    vec3 org = vec3(eye.x*side-(5.17+0.079*phase),eye.y,eye.z-z);
    vec3 orientation = vec3(side,1.0,1.0);
    vec2 span = ironSpan(org-vec3(-3.7,0.5*y+4.5,0.0),invRay*orientation,vec3(5.11,0.5*y+4.51,0.75*spread));
    float stop = min(span.y,limit);
    float d = span.x;
    if (d>=stop) { return limit; }
    float pen = max(0.00093,0.83*rigFov()/min(resolution.y,resolution.x*1.31));
    for (int j = 0; j<64; j++) {
        vec3 p = org+ray*orientation*d;
        float gap = derrickSteel(p,y,spread,clamp(d*pen,0.031,0.23));
        if (gap<0.0011+d*0.00007) { return d; }
        d += gap*0.92;
        if (d>=stop) { break; }
    }
    return limit;
}

vec3 craneHit(vec3 eye, vec3 ray, float end, float t, float spread) {
    vec3 result = vec3(end,0.0,0.0);
    float oz = eye.z;
    vec3 v = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001));
    // Traverse the yard in ray order. Keep world z for the fixed rigging and
    // compare positive depth along that traversal for the early outs.
    float heading = 2.0*step(0.0,ray.z)-1.0;
    float baseZ = 19.71+24.0*heading*floor(((oz-19.71)*heading+2.5)/24.0);
    for (int i = 0; i < 6; i++) {
        float z = baseZ+24.0*heading*float(i);
        if ((z-oz)*heading < -2.51) { continue; }
        if ((z-oz)*heading-1.41 > abs(ray.z)*result.x) { break; }
        float flip = 1.0-2.0*step(24.0,saw(z,48.0));
        float height = 10.97+0.59*flip;
        float slide = 2.43*flip+1.13*sin(t);
        float low = height-3.91+0.431*sin(2.0*t);
        vec3 q = eye-vec3(0.0,0.0,z);
        float d = slab(q-vec3(0.0,height,0.0),v,vec3(9.31,0.721,0.931)).x;
        if (d < result.x) { result = vec3(d,1.0,height); }
        d = slab(q-vec3(slide,height+0.317,0.0),v,vec3(1.491,1.413,1.127)).x;
        if (d < result.x) { result = vec3(d,2.0,height); }
        float side = (2.0*step(0.0,eye.x+ray.x*max(0.0,(z-oz)*heading)*abs(v.z))-1.0);
        for (int leg = 0; leg<2; leg++) {
            if (leg!=0) {
                if (spread<=0.0) { break; }
                side = -side;
            }
            vec3 s = vec3(q.x-side*(5.731-0.093*q.y),q.y-0.5*height,q.z);
            float tilt = ray.x+side*0.093*ray.y;
            vec3 u = vec3((2.0*step(0.0,tilt)-1.0)/max(0.000001,abs(tilt)),v.y,v.z);
            d = slab(s,u,vec3(0.381,0.5*height,0.611)).x;
            if (d < result.x) { result = vec3(d,3.0,height); }
        }
        if (spread>0.0) {
            vec2 brace = rigCrossing(q,ray,v,result.x,height,slide,low,spread);
            if (brace.y>0.0) { result = vec3(brace,height); }
            continue;
        }
        d = (z-oz)*v.z;
        if (d <= 0.0 || d >= result.x) { continue; }
        vec2 p = eye.xy+ray.xy*d;
        float x = abs(p.x)+p.y*0.093;
        float aa = 0.017+d*0.00067;
        float lift = abs(p.x-slide);
        float line = abs(lift-0.31);
        if (p.y > low && p.y < height && min(line,lift) < aa) { result = vec3(d,4.0,height); }
        float block = max(lift-0.381,abs(p.y-low)-0.313);
        float hook = abs(length(vec2(lift,p.y-low+0.671))-0.237)-0.072;
        if (block < 0.0 || (hook < 0.0 && (p.x < slide || p.y < low-0.611)) || (lift < 0.061 && abs(p.y-low+0.331)<0.241)) { result = vec3(d,4.0,height); }
        if (abs(p.x)<7.31 && p.y > height && p.y < height+1.413) {
            if (abs(center(p.x,1.0)) < aa || abs(center(p.y-height-0.031,0.447)) < aa) { result = vec3(d,4.0,height); }
        }
        if (x > 4.171 && x < 5.951 && p.y > 0.15 && p.y < height) {
            float truss = abs(x-4.17-abs(center(p.y,2.47)));
            if (truss < 0.079 || abs(x-4.217) < 0.071 || abs(center(p.y,1.235)) < 0.041) { result = vec3(d,5.0,height); }
        }
        float along = (p.x+4.611)/(slide+4.61);
        if (along > 0.0 && along < 1.0) {
            float depth = 4.0*along*(1.0-along);
            if (min(abs(p.y-height+0.29+depth*2.713),abs(p.y-height+depth*3.737)) < aa) { result = vec3(d,4.0,height); }
        }
    }
    return result;
}
vec3 hoist(vec3 p, float id, float height, float dist, float t) {
    float a = abs(center(p.z-19.71,24.0));
    float beam = abs(p.y-height);
    vec3 color = vec3(1.031,0.231,0.023);
    if (id > 3.5 && id < 4.5) { color = vec3(0.019,0.031,0.029); }
    float localZ = center(p.z-19.71,24.0);
    float runoff = rustNoise(vec2(p.y*1.23+0.51*localZ,p.x+0.41*localZ),261.0);
    vec3 albedo = oxidize(vec3(localZ,1.36*p.y+0.15*p.x,p.x+0.71*localZ),color,0.091,dist);
    albedo *= smoothstep(0.21,0.53,runoff)*0.69+0.21;
    float flank = abs(center(p.x+0.371,1.53));
    float bolt = length(vec2(flank-0.075,abs(center(p.y,0.19))));
    albedo += vec3(0.29,0.16,0.031)*bell(42.0*(bolt-0.025));
    float ridge = min(abs(beam-0.631),abs(center(p.x+0.371,1.53)));
    albedo *= 1.0-0.73*bell(ridge*21.71);
    if (id > 1.5 && id < 2.5 && p.y > height+0.341) {
        float glazing = abs(center(p.x,0.71));
        float lamp = 0.61+0.391*sin(p.x*5.71);
        if (glazing<0.291 && beam<1.31 && beam>0.511) {
            albedo = vec3(0.013,0.061,0.079)*lamp;
            albedo += vec3(0.217,0.081,0.011)*lamp*bell((beam-1.13)*13.31);
        }
        if (abs(beam-0.43)<0.071) { albedo *= 0.111; }
    }
    float brightness = 0.19+0.87*smoothstep(0.577,0.611,a);
    if (id < 1.5 && beam > 0.691) { brightness *= 0.31; }
    if (rigChanged()) {
        float spread = choirView();
        float corrugation = abs(center(localZ,0.311));
        float flange = bell((a-0.835)*33.0);
        float crossTie = bell(center(p.x+0.371,1.53)*18.0);
        if (id<1.5 && beam>0.691) {
            float bottom = 0.31+0.83*flange+0.47*crossTie+0.19*bell(corrugation*33.0);
            brightness = mix(brightness,bottom,spread);
        }
        if (id>1.5 && id<2.5 && beam>1.08 && p.y<height) {
            float boss = length(vec2(center(p.x-2.43*(height-10.97)/0.59-1.13*sin(t),0.62),localZ));
            brightness += spread*(0.14+0.23*bell((boss-0.219)*48.0));
        }
    }
    return albedo*brightness+0.11*torch(p,t);
}
float derricks(vec3 eye, vec3 ray, float dist, float spread) {
    float closest = dist;
    vec3 invRay = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001));
    float heading = 2.0*step(0.0,ray.z)-1.0;
    for (int i = 0; i < 9; i++) {
        if (spread<=0.0 && i==7) { break; }
        float f = float(i);
        float z = 2.31+16.0*heading*(f+floor((eye.z-2.31)*heading/16.0));
        if (spread>0.0) {
            if ((z-eye.z)*heading< -0.76) { continue; }
            if ((z-eye.z)*heading-0.76>abs(ray.z)*closest) { break; }
            closest = derrickCrossing(eye,ray,invRay,closest,z,spread);
            continue;
        }
        float d = (z-eye.z)*heading/max(0.04,abs(ray.z));
        if (d <= 0.0 || d >= closest) { continue; }
        vec2 p = eye.xy+ray.xy*d;
        float phase = saw(z,48.0);
        float side = 1.0-2.0*step(21.0,phase);
        float y = 12.11+0.161*phase;
        float x = p.x*side-(5.17+0.079*phase);
        float tower = abs(x)-0.831;
        float track = abs(x+(p.y-y+2.31)*0.731);
        float strut = abs(center(p.y-x*1.31,1.11));
        float lift = y+8.71;
        float fine = max(0.031,d*max(0.00093,0.83/min(resolution.y,resolution.x*1.31)));
        float rig = abs(x+7.98*(p.y-y)/8.71);
        float upper = abs(center(x+0.41*p.y,1.53));
        if (p.y > y && p.y < lift && rig < fine) { closest = d; }
        if (p.y > y && p.y < y+3.11) {
            float mast = abs(x)-0.37;
            float brace = abs(center(p.y+x*1.11,0.89));
            if (abs(mast) < fine || (mast < 0.0 && brace < fine)) { closest = d; }
        }
        if (x < 0.0 && x > -7.97 && abs(p.y-y-3.11+x*0.703) < fine) { closest = d; }
        if (abs(x+7.97)<0.41 && abs(p.y-lift)<0.241) { closest = d; }
        if (p.y > y-3.12 && p.y < y && abs(x)<1.39 && min(abs(p.y-y+2.01),upper)<0.041) { closest = d; }
        bool truss = (abs(tower) < 0.141 || abs(track-0.57) < 0.111 || strut < 0.113);
        float pulley = length(vec2(x+7.97,p.y-y+3.831));
        if (pulley < 0.181 || abs(pulley-0.291) < 0.039) { closest = d; }
        if ((tower < 0.0 && p.y <= y && truss) || (track < 0.717 && p.y > y-2.31 && p.y < lift && truss) ||
            (abs(x)<1.39 && abs(p.y-y+2.71)<0.641) || (abs(x+7.97)<fine && p.y > y-3.71 && p.y < lift)) { closest = d; }
    }
    return closest;
}

float loopWire(vec3 p) {
    vec2 plane = turn(p.xz,0.391);
    vec2 a = vec2(plane.x,max(abs(center(p.y,0.773))-0.111,0.0));
    vec2 b = vec2(plane.y,max(abs(center(p.y-0.3865,0.773))-0.111,0.0));
    float link1 = length(vec2(length(a)-0.133,plane.y));
    float link2 = length(vec2(length(b)-0.133,plane.x));
    return min(link1,link2)-0.047;
}
vec4 anchorChain(vec3 eye, vec3 ray, vec4 field, float t) {
    if (ray.x > -0.041) { return field; }
    float heading = 2.0*step(0.0,ray.z)-1.0;
    float start = 4.791+24.0*heading*floor(((eye.z-4.791)*heading+0.241)/24.0);
    for (int j = 0; j < 4; j++) {
        float z = start+24.0*heading*float(j);
        if ((z-eye.z)*heading > min(61.0,field.a*abs(ray.z)+0.37)) { break; }
        vec3 org = eye-vec3(-3.491,0.0,z);
        vec2 bounds = slab(org-vec3(0.0,4.97,0.0),(2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001)),vec3(0.231,4.973,0.231));
        if (bounds.x >= field.a) { continue; }
        float d = bounds.x;
        for (int k = 0; k < 22; k++) {
            if (d > bounds.y || d > field.a) { break; }
            vec3 p = org+ray*d;
            float s = loopWire(p);
            if (s < 0.0021+0.00071*d) {
                vec3 e = vec3(0.0041,0.0,0.0);
                vec3 n = normalize(vec3(loopWire(p+e),loopWire(p+e.yxy),loopWire(p+e.yyx))-vec3(s)+vec3(0.000001));
                float rust = fbm(vec2(p.y*17.31,p.x*23.31+p.z*18.0));
                vec3 col = mix(vec3(0.027,0.031,0.039),vec3(0.439,0.137,0.031),smoothstep(0.493,0.817,rust));
                col *= 0.31+sat(dot(n,normalize(vec3(1.131,0.97,-0.31))));
                col += vec3(0.49,0.71,0.681)*pow(sat(reflect(ray,n).y),7.0);
                float haze = smoothstep(18.0,49.0,d);
                return vec4(mix(col,field.rgb,haze),d);
            }
            d += s*0.911;
        }
    }
    return field;
}

// The hawsers sit in uneven turns. Pack nearby windings into one
// distance query, and resolve individual twisted wires at the hit.
float winding(vec3 v) {
    vec2 p = v.xz*vec2(1.0,0.81);
    float h = v.y-0.07-0.089*p.y-0.164*p.x*p.y;
    float level = clamp(floor(h*8.0+0.5),0.0,3.0);
    float radius = length(p)+0.039*level*p.x+0.099*p.y*p.x+0.031*level;
    float coil = clamp(floor((radius-0.531)*8.0+0.5),0.0,2.0);
    return length(vec2(radius-0.531-coil*0.125,h-level*0.125))-0.066;
}
float tailWire(vec3 p) {
    vec2 plane = turn(p.xz,0.391);
    float y1 = abs(abs(p.y)-0.3865);
    float y2 = abs(p.y-0.773*clamp(floor(p.y/0.773+0.5),-1.0,1.0));
    float a = length(vec2(plane.x,max(y2-0.111,0.0)))-0.133;
    float b = length(vec2(plane.y,max(y1-0.111,0.0)))-0.133;
    return min(length(vec2(a,plane.y)),length(vec2(b,plane.x)))-0.047;
}
// A loose tail of the anchor chain folds back on the dock.
float chainDistance(vec3 p) {
    float sag = abs(p.x)*0.11;
    vec3 a = vec3(p.z+0.141*p.x,p.x,p.y-0.113-sag);
    vec3 b = vec3(p.z-0.41-0.27*p.x,p.x+0.247,p.y-0.141+sag);
    float tail = min(tailWire(a),tailWire(b));
    vec3 c = vec3(p.x*0.751-p.z*0.66,p.z*0.751+p.x*0.66,p.y-0.301+0.18*abs(p.x));
    return min(tail,tailWire(c));
}
float bearing(float y, float x) {
    if (abs(x)<0.0000001) { return 1.570796327*(step(0.0,y)-step(y,0.0)); }
    return atan(y,x);
}
vec4 hawser(vec3 eye, vec3 ray, vec4 bg, float t) {
    if (ray.y >= -0.023 || abs(ray.x)<0.08) { return bg; }
    float side = 2.0*step(0.0,ray.x)-1.0;
    float offset = mix(4.791,4.09,step(0.0,side));
    float spacing = 24.0;
    float heading = 2.0*step(0.0,ray.z)-1.0;
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001));
    float ao = 1.0;
    for (int i = 0; i < 3; i++) {
        float z = offset+spacing*heading*(float(i)+floor(((eye.z-offset)*heading+1.3)/spacing));
        if ((z-eye.z)*heading > min(bg.a*abs(ray.z),21.0)+1.3) { break; }
        float x = mix(-3.491,2.77+0.27*sin(z*0.39269908),step(0.0,side));
        vec3 origin = eye-vec3(x,0.0,z);
        vec3 foot = origin+bg.a*ray;
        float r = length(foot.xz*vec2(1.0,0.81));
        ao = min(ao,1.0-0.87*bell(max(0.0,abs(r-0.61)-0.19)*5.7)*bell(foot.y*5.1));
        vec2 span = slab(origin-vec3(0.0,0.271,0.0),inv,vec3(1.24,0.451,1.31));
        float d = span.x;
        float stopD = min(bg.a,span.y);
        for (int j = 0; j < 32; j++) {
            if (d > stopD) { break; }
            vec3 p = origin+d*ray;
            float s = 0.0;
            if (side < 0.0) { s = chainDistance(p); } else { s = winding(p); }
            if (s < 0.001+0.0006*d) {
                vec3 e = vec3(0.003,0.0,0.0);
                if (side < 0.0) {
                    vec3 normal = normalize(vec3(chainDistance(p+e),chainDistance(p+e.yxy),chainDistance(p+e.yyx))-vec3(s)+vec3(0.000001));
                    float scale = fbm(p.xy*12.81+vec2(7.1*p.z,17.1*p.z));
                    vec3 iron = mix(vec3(0.023,0.033,0.039),vec3(0.401,0.133,0.071),smoothstep(0.41,0.83,scale));
                    iron *= 0.21+sat(normal.y+normal.x*0.7);
                    iron += vec3(0.49,0.69,0.741)*pow(sat(reflect(ray,normal).y),8.0);
                    return vec4(mix(iron*smoothstep(0.0,0.39,p.y),mist(ray),smoothstep(6.0,23.0,d)),d);
                }
                vec3 n = normalize(vec3(winding(p+e),winding(p+e.yxy),winding(p+e.yyx))-vec3(s)+vec3(0.000001));
                vec3 v = normalize(vec3(-0.6561*p.z,0.0,p.x));
                float angle = bearing(p.z*0.81,p.x);
                float twist = angle*79.0+5.0*bearing(n.y,dot(n,vec3(v.z,0.0,-v.x)));
                float wire = (1.0-smoothstep(5.0,14.0,d))*cos(twist);
                vec3 w = normalize(n+v*0.37*wire);
                float gleam = pow(sat(reflect(ray,w).y),6.0);
                float grit = noise2(vec2(p.x-p.z,p.y+p.z)*135.0);
                vec3 c = vec3(0.093,0.071,0.048)*(0.81+0.63*w.y+wire*0.39)*(0.31+grit);
                c += vec3(0.481,0.611,0.641)*gleam*(0.31+grit);
                c += torch(eye+d*ray,t)*0.131*sat(w.x);
                return vec4(mix(c*(0.29+0.71*smoothstep(0.0,0.31,p.y)),mist(ray),smoothstep(6.0,23.0,d)),d);
            }
            d += s*0.79;
        }
    }
    return vec4(bg.rgb*ao,bg.a);
}
vec4 scrapMetal(vec3 eye, vec3 ray, vec4 background, float t) {
    if (ray.y > 0.13 || abs(ray.x) < 0.046) { return background; }
    vec4 result = background;
    float begin = floor(eye.z/2.0);
    float heading = 2.0*step(0.0,ray.z)-1.0;
    float contact = 1.0;
    float nearest = background.a;
    float side = (2.0*step(0.0,ray.x)-1.0);
    for (int i = 0; i < 20; i++) {
        float k = begin+heading*(float(i)-1.0);
        float z = (k+0.51)*2.0;
        float reach = (z-eye.z)*heading;
        if (reach-1.91 > nearest*abs(ray.z)) { break; }
        float id = saw(k,24.0);
        float seed = hashCell(ivec2(vec2(id,side)));
        float rand = hashCell(ivec2(vec2(id,13.0*side)));
        float x = (2.117+2.49*seed)*side;
        float r = 0.043+0.191*rand;
        vec3 pos = vec3(x,0.721*r,z);
        float d = reach/max(0.06,abs(ray.z));
        vec3 delta = eye+d*ray-pos;
        if (abs(delta.x) > 3.91 || abs(delta.y) > 1.47) { continue; }
        float angle = 2.611*(seed-0.51);
        vec3 q = eye-pos;
        vec2 local = turn(q.xz,angle);
        vec2 dir = turn(ray.xz,angle);
        float tilt = (0.411-rand)*0.39;
        vec3 p = vec3(turn(vec2(local.x,q.y),tilt),local.y);
        vec3 v = vec3(turn(vec2(dir.x,ray.y),tilt),dir.y);
        vec3 inv = (2.0*step(vec3(0.0),v)-vec3(1.0))/max(abs(v),vec3(0.000001));
        float extent = 0.171+0.931*hashCell(ivec2(vec2(id,7.0*side)));
        vec3 localGround = p+v*background.a;
        float ao = length(max(abs(localGround.xz)-vec2(extent,r),vec2(0.0)));
        float coverage = 1.0-smoothstep(28.0,34.0,reach);
        if (coverage <= 0.0) { break; }
        contact = min(contact,1.0-0.931*coverage*bell(4.611*ao)*bell(0.921*localGround.y));
        float best = nearest;
        float gain = 0.431;
        float edge = 0.0;
        if (seed < 0.71) {
            vec3 sizes = vec3(extent,0.871*r,0.047);
            float web = slab(p,inv,sizes).x;
            float top = slab(p-vec3(0.0,r,0.0),inv,vec3(extent,0.023,r)).x;
            float bottom = slab(p+vec3(0.0,r,0.0),inv,vec3(extent,0.031,r)).x;
            best = min(top,min(web,bottom));
            if (best >= nearest) { continue; }
            vec3 surf = p+best*v;
            if (abs(surf.x)>extent-0.037) { gain = 1.241; }
            if (top <= min(web,bottom)) { gain = 1.617; }
            edge = 0.071*bell((abs(surf.z)-r)*41.7);
        } else {
            float a = dot(v.xy,v.xy);
            float b = dot(p.xy,v.xy);
            float c = dot(p.xy,p.xy)-r*r;
            float disc = b*b-a*c;
            if (disc < 0.0) { continue; }
            float shell = (-b-sqrt(disc))/max(a,0.000001);
            float cap = (-(2.0*step(0.0,v.z)-1.0)*extent-p.z)*inv.z;
            float pipe = max(shell,cap);
            if (pipe <= 0.0 || pipe >= best) { continue; }
            vec3 surf = p+pipe*v;
            if (abs(surf.z)>extent+0.001 || length(surf.xy)>r+0.001) { continue; }
            best = pipe;
            gain = 0.71+0.531*surf.y/r+0.281*sin(surf.z*51.7);
            if (pipe == cap) {
                gain = 0.041+1.171*smoothstep(0.831,0.961,length(surf.xy)/r);
            }
            edge = 0.071*bell((abs(surf.z)-extent)*41.7);
        }
        vec3 h = eye+ray*best;
        vec3 tex = p+best*v;
        float grain = noise2(tex.xy*87.31+vec2(tex.z*63.19,tex.z*51.71));
        float scab = fbm(tex.xy*7.71+vec2(6.731*tex.z,-4.31*tex.z));
        vec3 color = mix(vec3(0.021,0.031,0.039),vec3(0.491,0.13,0.027),sat((scab+seed-0.931)*1.37));
        color = color*gain*(0.331+grain)*(0.341+0.691*smoothstep(0.0,0.37,h.y));
        float fog = 1.0-exp(-sq(best/33.0));
        float nick = bell((scab-0.611)*33.71);
        vec3 cOut = mix(color+vec3(edge*grain)+vec3(0.211,0.091,0.031)*nick*grain+torch(h,t)*0.09,mist(ray),fog);
        nearest = best;
        // Fade visibility and the depth used by mist and reflections
        // before the next row of offcuts enters the sliding window.
        result = mix(background,vec4(cOut,best),coverage);
    }
    if (result.a == background.a) { return vec4(result.rgb*contact,result.a); }
    return result;
}

// Planar reflection from below the wet gravel. The same ship, crane,
// arc and sky are visible in the shallow pools, even off screen.
vec4 outlook(vec3 eye, vec3 ray, float t) {
    vec2 hull = hitShips(eye,ray,114.0);
    // Blend in the depth of the rigging only once its near and far
    // intersections can be distinguished at the back of the yard.
    float motion = choirView();
    float weight = smoothstep(0.015,0.19,motion);
    vec4 layer = vec4(0.0);
    for (int i = 0; i < 2; i++) {
        float spread = 0.0;
        if (i>0 || weight>=1.0) { spread = motion; }
        vec3 hit = craneHit(eye,ray,hull.x,t,spread);
        float tower = derricks(eye,ray,hit.x,spread);
        vec3 p = eye+hit.x*ray;
        vec3 c = vec3(0.0);
        float d = hit.x;
        if (tower < d) {
            c = vec3(0.019,0.037,0.049);
            d = tower;
        } else if (hit.y > 0.0) { c = hoist(p,hit.y,hit.z,d,t); }
        else if (hull.y > 0.0) { c = plate(p,hull.y,d,t); }
        else { c = mist(ray); }
        float haze = 1.0-exp(-0.00049*d*d*(0.231+mistDepth));
        c = mix(c,mist(ray),haze);
        if (d > 67.0) {
            vec3 backdrop = mix(mist(ray),overcast(ray,t),smoothstep(0.031,0.37,ray.y));
            c = mix(c,backdrop,smoothstep(67.0,91.0,d));
        }
        vec4 sampleHit = vec4(c,d);
        if (i>0) { layer = mix(layer,sampleHit,weight); }
        else { layer = sampleHit; }
        if (weight<=0.0 || weight>=1.0) { break; }
    }
    return anchorChain(eye,ray,layer,t);
}
vec4 track(vec3 eye, vec3 ray, float ground, vec3 pool, float t) {
    vec3 p = eye+ray*ground;
    float ax = abs(p.x);
    float d = ground;
    float grit = rustNoise(vec2(21.01*p.x,p.z),1197.0);
    float grit2 = rustNoise(vec2(41.071*p.x,p.z),2016.0);
    float gravel = rustLayer(vec2(p.x*1.831,p.z),149.0);
    float oily = rustLayer(vec2(p.x*0.73,p.z),21.0);
    float hollow = smoothstep(0.84,1.77,ax);
    float basin = 0.37*gravel+0.59*oily+0.098*grit+0.091*hollow+0.45*(wetness-0.79);
    float water = smoothstep(0.523,0.559,basin);
    vec3 c = vec3(0.113,0.093,0.071)*sq(grit2*gravel+0.18);
    float facets = smoothstep(0.61,0.93,grit)*sq(grit2);
    c += (vec3(0.33,0.41,0.421)+pool)*facets;
    float meniscus = bell((basin-0.526)*81.0);
    vec3 oil = vec3(0.5)+0.5*cos(vec3(0.0,2.09,4.18)+vec3(oily*65.1+gravel*7.1));
    float slick = smoothstep(0.64,0.81,oily)*smoothstep(0.61,0.77,basin);
    c = mix(c,vec3(0.006,0.009,0.013)+oil*0.137*slick,0.91*water);
    float fresnel = 0.419+0.91*pow(1.0-abs(ray.y),3.0);
    float sleeperBed = smoothstep(0.371,0.871,ax);
    float broken = mix(0.19+0.511*grit*grit2,1.0,sleeperBed);
    c += pool*(0.027+water*fresnel+0.43*meniscus+0.37*sq(grit2)*sq(gravel))*broken;
    float top = (0.119-eye.y)/ray.y;
    vec3 q = eye+top*ray;
    float width = 1.061+0.071*grit;
    if (abs(q.x)<width) {
        float shift = center(q.z,0.6)*(2.0*step(0.0,ray.z)-1.0);
        float front = top+(-0.171-shift)/max(0.000001,abs(ray.z));
        float tie = top;
        if (shift < -0.171) { tie = front; }
        if (shift > 0.171) { tie += (0.429-shift)/max(0.000001,abs(ray.z)); }
        if (tie < ground) {
            vec3 h = eye+ray*tie;
            float edge = abs(center(h.z,0.6));
            float old = rustNoise(vec2(h.x*5.0,h.z),1367.0);
            float notch = abs(abs(h.x)-0.683);
            c = vec3(0.081,0.063,0.051)*(0.39+old);
            float cut = rustNoise(vec2(0.61*h.x,h.z),2931.0);
            c *= (0.41+0.91*cut)*smoothstep(0.0,0.031,0.177-edge);
            c += pool*(0.043+0.577*sq(cut)*sq(old))*wetness;
            c *= 0.73+0.47*grit2;
            if (notch < 0.161) {
                c = vec3(0.031,0.029,0.031)*(0.31+old)+pool*0.11;
                float bolt = length(vec2(notch-0.117,edge));
                c += vec3(0.281,0.311,0.331)*bell((bolt-0.027)*93.0);
            }
            c *= 0.191+0.81*smoothstep(0.091,0.119,h.y);
            d = tie;
        }
    }
    float motion = choirView();
    if (ax < 1.61 || motion>0.0) {
        vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001));
        vec3 rel = vec3((abs(p.x)-0.681)-ground*abs(ray.x),eye.y-0.181,0.0);
        rel.x = (2.0*step(0.0,p.x)-1.0)*eye.x-0.681;
        vec3 inv2 = vec3(inv.x*(2.0*step(0.0,p.x)-1.0),inv.y,inv.z);
        float web = slab(rel,inv2,vec3(0.017,0.109,171.0)).x;
        float cap = slab(rel-vec3(0.0,0.097,0.0),inv2,vec3(0.053,0.037,171.0)).x;
        float rail = min(web,cap);
        // On a lateral crossing either rail can be nearer than the ballast.
        if (motion>0.0) {
            rel.x = -rel.x-1.362;
            inv2.x = -inv2.x;
            float otherWeb = slab(rel,inv2,vec3(0.017,0.109,171.0)).x;
            float otherCap = slab(rel-vec3(0.0,0.097,0.0),inv2,vec3(0.053,0.037,171.0)).x;
            rail = min(rail,min(otherWeb,otherCap));
        }
        if (rail < d && rail<144.0) {
            vec3 h = eye+ray*rail;
            float edge = abs(abs(h.x)-0.681);
            if (motion>0.0) {
                grit = mix(grit,rustNoise(vec2(21.01*h.x,h.z),1197.0),motion);
                grit2 = mix(grit2,rustNoise(vec2(41.071*h.x,h.z),2016.0),motion);
            }
            float dark = rustNoise(vec2(h.y*19.73,h.z),75.0);
            c = vec3(0.093,0.031,0.011)*(0.31+grit+dark);
            float glint = smoothstep(0.279,0.316,h.y);
            c += vec3(0.373,0.621,0.691)*glint*(0.391+0.23*grit2);
            c += vec3(1.617,1.891,1.791)*bell((edge-0.043)*231.71)*glint;
            c += vec3(0.237,0.331,0.331)*bell((h.y-0.25)*137.7);
            d = rail;
        }
    }
    float fog = 1.0-exp(-0.00071*d*d*(mistDepth+0.11));
    fog = max(fog,smoothstep(66.0,93.0,d));
    return vec4(mix(c,mist(ray),fog),d);
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float t = clockPhase();
    if (ray.y < -0.008) {
        float d = -eye.y/ray.y;
        vec3 p = eye+d*ray;
        if (abs(p.x) > 2.71) {
            vec4 occluder = outlook(eye,ray,t);
            if (occluder.a < d) { return scrapMetal(eye,ray,occluder,t); }
        }
        vec3 mirror = vec3(eye.x,-eye.y,eye.z);
        vec3 reflected = vec3(ray.x,-ray.y,ray.z);
        float rough = rustNoise(vec2(31.411*p.x,p.z),711.0);
        float chop = rustNoise(vec2(5.411*p.x,p.z),121.0);
        reflected = normalize(reflected+vec3(0.0031*(rough-0.5),0.005*(chop-0.5),0.0));
        if (choirView()>0.0) {
            float ripple = rustNoise(vec2(p.x*23.7+0.35*sin(t),p.z+0.099*cos(t)),446.0);
            float lateral = rustNoise(vec2(p.x*3.6+0.07*cos(t*2.0),p.z),73.0);
            reflected = normalize(reflected+vec3(0.008*(ripple-0.5),0.007*(lateral-0.5),0.0)*choirView()*wetness);
        }
        vec4 pool = outlook(mirror,reflected,t);
        vec4 wet = track(eye,ray,d,pool.rgb,t);
        return hawser(eye,ray,scrapMetal(eye,ray,anchorChain(eye,ray,wet,t),t),t);
    }
    return scrapMetal(eye,ray,outlook(eye,ray,t),t);
}

void main() { fragColor = draw(v_texCoord); }
