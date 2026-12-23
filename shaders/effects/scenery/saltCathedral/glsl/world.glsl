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
uniform float uplight;
uniform float brine;
uniform float mist;
uniform float motes;
uniform float focus;
in vec2 v_texCoord;
out vec4 fragColor;

const float BAY_Z = 5.0;
const float PERIOD_Z = 15.0;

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

float hashCell(ivec2 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    return mix(mix(hashCell(ivec2(i)), hashCell(ivec2(i + vec2(1.0, 0.0))), f.x),
               mix(hashCell(ivec2(i + vec2(0.0, 1.0))), hashCell(ivec2(i + vec2(1.0))), f.x), f.y);
}

float fbm4(vec2 q) {
    vec2 p = q;
    float a = 0.5;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2(1.63 * p.x - 1.25 * p.y, 1.25 * p.x + 1.63 * p.y) + vec2(8.31, 3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

vec3 camera(float t) {
    float bob = 0.025 * sin(2.0 * t);
    return vec3(0.55 * (travel - 0.5), 1.62 + 0.48 * (altitude - 0.5) + bob, 1.8 * (approach - 0.5));
}

vec3 viewRay(vec2 uv, float t) {
    vec2 film = (uv - vec2(0.5)) * resolution / min(resolution.y, resolution.x * 1.24);
    vec2 yz = turn(vec2(film.y, 0.741), -(0.061 - 0.03 * (altitude - 0.5)));
    vec2 xz = turn(vec2(film.x, yz.y), -0.06 * (travel - 0.5));
    return normalize(vec3(xz.x, yz.x, xz.y));
}

// The axes of the original shot. The program view turns about a level
// frame at its heading, the tilt stays in the film.
mat3 shot() {
    float a = -(0.061 - 0.03 * (altitude - 0.5));
    float b = -0.06 * (travel - 0.5);
    return mat3(vec3(cos(b),0.0,sin(b)),vec3(-sin(a)*sin(b),cos(a),sin(a)*cos(b)),vec3(-cos(a)*sin(b),-sin(a),cos(a)*cos(b)));
}
vec3 station(float t) {
    vec3 eye = camera(t);
    if (rigChanged()) {
        mat3 axes = shot();
        eye = rigOrigin(eye,axes[0],vec3(0.0,1.0,0.0),cross(axes[0],vec3(0.0,1.0,0.0)),2.5);
    }
    return eye;
}
vec3 gaze(vec2 uv, float t) {
    if (!rigChanged()) { return viewRay(uv,t); }
    vec2 film = rigFov() * (uv - vec2(0.5)) * resolution / min(resolution.y, resolution.x * 1.24);
    mat3 axes = shot();
    return rigDirection(normalize(axes[0]*film.x+axes[1]*film.y+axes[2]*0.741),axes[0],vec3(0.0,1.0,0.0),cross(axes[0],vec3(0.0,1.0,0.0)));
}

// Entry, material and local surface normal are computed on the same
// solids for both primary rays and brine reflections.
float centered(float x, float size) {
    return x-size*floor(x/size+0.5);
}
float bell(float x) { return exp(-x*x); }
float inverseSlope(float x) {
    return (2.0*step(0.0,x)-1.0)/max(0.000001,abs(x));
}
vec2 slab(float x, float v, float halfSize) {
    float inv = inverseSlope(v);
    return vec2(-x*inv)+vec2(-1.0,1.0)*(abs(inv)*halfSize);
}
vec2 overlap(vec2 a, vec2 b) {
    return vec2(max(a.x,b.x),min(a.y,b.y));
}
float arch(vec2 q, float rise, float width) {
    vec2 v = vec2((abs(q.x)+0.13*width)/(1.13*width),max(0.0,q.y)/rise);
    return (1.0-length(v))*min(rise,width);
}

// Traverse only the lateral slab occupied by an arcade. Small nested
// archivolts, fillets and recessed panels share the arch opening.
float arcade(vec3 p, float scroll) {
    float x = abs(abs(p.x)-3.61);
    float z = abs(centered(p.z+scroll,BAY_Z));
    float y = p.y;
    float edge = max(x,z);
    float bevel = max(edge,(x+z)*0.7071-0.177);
    float shaft = max(bevel-0.493,y-3.54);
    float col = max(length(vec2(x,z)-vec2(0.451))-0.095,y-3.54);
    float inset = 0.043*(1.0-smoothstep(0.271,0.32,min(x,z)))*smoothstep(1.13,1.21,y)*(1.0-smoothstep(3.071,3.19,y));
    float pier = min(shaft+inset,col);
    float foot = min(max(edge-0.703,y-0.567),max(edge-0.581,y-0.937));
    foot = min(foot,max(edge-0.659,abs(y-0.914)-0.063));
    foot = min(foot,max(edge-0.573,abs(y-1.043)-0.023));
    float head = max(edge-0.63,abs(y-3.56)-0.103);
    head = min(head,max(edge-0.691,abs(y-3.665)-0.051));
    head = min(head,max(edge-0.557,abs(y-3.351)-0.041));
    float opening = arch(vec2(2.5-z,y-3.57),2.11,2.019);
    float wall = max(x-0.451,max(3.555-y,opening));
    float ring = max(x-0.573,max(3.62-y,abs(opening+0.133)-0.087));
    ring = min(ring,max(x-0.531,max(3.63-y,abs(opening+0.299)-0.031)));
    return min(min(foot,head),min(pier,min(wall,ring)));
}
float pierRow(vec3 eye, vec3 ray, float limit, float scroll, float side) {
    vec2 cut = slab(eye.x-3.61*side,ray.x,0.72);
    float end = min(limit,cut.y);
    float d = max(0.001,cut.x);
    for (int j = 0; j < 163; j++) {
        if (d>=end) { break; }
        float dist = arcade(eye+ray*d,scroll);
        if (dist<0.0015+0.00013*d) { return d; }
        d += max(0.001,dist*0.89);
    }
    return limit;
}

float pierTrace(vec3 eye, vec3 ray, float limit, float scroll) {
    float side = 2.0*step(0.0,ray.x)-1.0;
    if (rigChanged()) {
        // From an aisle the near row stands before the far one.
        float near = pierRow(eye,ray,limit,scroll,-side);
        if (near<limit) { return near; }
    }
    return pierRow(eye,ray,limit,scroll,side);
}

// Groin vaults meet the side arcades at the same spring line.
float ceiling(vec3 p, float scroll) {
    float x = abs(p.x);
    float z = abs(centered(p.z+scroll,BAY_Z));
    float nave = arch(vec2(x,p.y-3.71),3.761,3.891);
    float aisle = arch(vec2(x-5.13,p.y-3.53),2.59,2.11);
    float crossCut = min(arch(vec2(2.5-z,p.y-3.57),2.45,2.097),x-1.34);
    float vault = max(nave,max(aisle,crossCut));
    float cut = max(z-0.194,vault-0.229);
    cut = min(cut,max(z-0.311,vault-0.093));
    float diag = abs(0.69*x+z-2.5)*0.81;
    cut = min(cut,max(max(diag-0.087,x-3.21),vault-0.137));
    return min(vault,cut);
}
float roofTrace(vec3 eye, vec3 ray, float limit, float scroll) {
    float stop = limit;
    if (ray.y<0.013) {
        // A level or falling ray meets the vaults only from among them.
        if (!rigChanged() || eye.y<=3.98) { return limit; }
        if (ray.y<0.0) { stop = min(limit,(3.98-eye.y)/ray.y); }
    }
    float d = 0.0;
    if (ray.y>=0.013) { d = max(0.0,(3.35-eye.y)/ray.y); }
    for (int i = 0; i<130; i++) {
        if (d>=stop || (i>=72 && !rigChanged())) { break; }
        vec3 p = eye+ray*d;
        float h = ceiling(p,scroll);
        if (h<0.002+0.00011*d) { return d; }
        float rise = 0.0;
        if (ray.y>=0.013) { rise = (3.98-p.y)/ray.y; }
        d += max(h*0.97,rise);
    }
    return limit;
}

// Stagger the growing salt curtains on separate seams. Each taper has
// a rounded mineral collar, a faceted shaft and a narrow point.
float frost(vec3 p, float scroll) {
    vec2 q = p.xz+vec2(0.0,scroll);
    vec2 id = floor(q*4.0);
    float seed = hashCell(ivec2(vec2(id.x,wrapMod(id.y,60.0))));
    vec2 local = fract(q*4.0)-vec2(0.5);
    float z = abs(centered((id.y+0.5)*0.25-2.5,BAY_Z));
    float x = abs((id.x+0.5)*0.25);
    float patchiness = 0.49+0.53*cos(4.1*x+1.6*z)+0.31*sin(9.1*x-5.7*z);
    float bunch = sat(patchiness-0.45*z-0.071*x);
    if (seed<0.63 || bunch<0.087) { return 10.0; }
    float drop = 0.279+(0.211+1.41*bunch)*sq(seed);
    float tip = 7.47-0.29*x-0.081*x*x-drop;
    float h = sat((p.y-tip)/drop);
    float r = 0.004+(0.016+0.041*seed)*sq(h);
    vec2 u = abs(local*0.25+vec2(0.037*seed-0.019,0.041*seed-0.021)*h);
    float rad = max(max(u.x,u.y),0.7071*(u.x+u.y));
    return max(tip-p.y,rad-r);
}
float frostTrace(vec3 eye, vec3 ray, float limit, float scroll) {
    if (ray.y<=0.03 && !rigChanged()) { return limit; }
    vec2 col = slab(eye.x,ray.x,2.0);
    if (rigChanged()) { col = overlap(col,slab(eye.y-6.2305,ray.y,1.2695)); }
    float d = max(max(0.0,col.x),(4.961-eye.y)/max(0.03,ray.y));
    if (ray.y<=0.03) { d = max(0.0,col.x); }
    float end = min(limit,col.y);
    for (int i = 0; i<167; i++) {
        if (d>=end) { break; }
        vec3 p = eye+d*ray;
        float h = frost(p,scroll);
        if (h < 0.00091) { return d; }
        vec2 cell = p.xz+vec2(0.0,scroll);
        vec2 dir = step(vec2(0.0),ray.xz);
        vec2 dist = abs(dir-fract(4.0*cell))*0.25/max(abs(ray.xz),vec2(0.000001));
        d += max(0.002,min(min(dist.x,dist.y)+0.0005,0.77*h));
    }
    return limit;
}
float sanctuary(vec3 p) {
    float archD = arch(vec2(p.x,p.y-2.7),3.32,2.68);
    float doorway = arch(vec2(p.x,p.y-2.35),2.57,1.53);
    float altar = max(abs(p.z-37.43)-0.47,max(abs(p.x)-0.87,p.y-1.19));
    float table = max(abs(p.z-37.43)-0.61,max(abs(p.x)-0.97,abs(p.y-1.21)-0.097));
    float niche = max(36.2-p.z,archD);
    niche = min(niche,max(38.19-p.z,doorway));
    return min(min(niche,39.64-p.z),min(altar,table));
}
float terrace(vec3 p, float scroll) {
    float x = abs(p.x);
    float shelf = max(2.071-x,p.y-0.23);
    shelf = min(shelf,max(2.379-x,p.y-0.373));
    shelf = min(shelf,max(2.67-x,p.y-0.531));
    float z = p.z+scroll;
    float lip = abs(centered(z-2.5+0.241*cos(1.411*p.x)+0.049*sin(7.3*p.x),5.0));
    float face = 0.239+0.009*sin(7.7*p.x+1.25663706*z)+0.011*cos(31.0*p.x);
    float weir = max(max(p.y-face,(lip-0.091-0.21*(face-p.y))*0.81),x-2.121);
    return min(shelf,weir);
}
float floorTrace(vec3 eye, vec3 ray, float limit, float scroll) {
    if (ray.y>=-0.001 && eye.y>0.54) { return limit; }
    float d = 0.001;
    if (eye.y>0.54) { d = (eye.y-0.54)/(-ray.y); }
    for (int k = 0; k < 187; k++) {
        if (d>=limit) { break; }
        vec3 p = eye+ray*d;
        float h = terrace(p,scroll);
        if (h<0.0011) { return d; }
        if (ray.y>0.0 && p.y>0.54) { break; }
        float drop = max(0.0,(p.y-0.301)/max(0.001,-ray.y));
        float stepX = max(0.0,(2.071-abs(p.x))/max(abs(ray.x),0.001));
        d += max(h*0.74,min(drop,stepX));
    }
    return limit;
}
// Leave an apse toward the nave, from the doorway niche or the chancel.
float apseLeave(vec3 eye, vec3 ray, float limit) {
    float end = limit;
    float a = 0.0;
    for (int k=0; k<2; k++) {
        float base = 2.35;
        float width = 1.53;
        float rise = 2.57;
        float wall = 38.19;
        if (k==1) { base = 2.7; width = 2.68; rise = 3.32; wall = 36.2; }
        if (eye.z<=wall) { continue; }
        float b = (wall-eye.z)/ray.z;
        vec2 start = eye.xy-vec2(0.0,base);
        if (arch(start+ray.xy*b,rise,width)>0.0) { a = b; continue; }
        for (int j=0; j<13; j++) {
            float m = 0.5*(a+b);
            if (arch(start+ray.xy*m,rise,width)>0.0) { a = m; } else { b = m; }
        }
        return min(end,b);
    }
    return end;
}
float sanctuaryHit(vec3 eyeIn, vec3 rayIn, float limitIn) {
    vec3 eye = eyeIn;
    vec3 ray = rayIn;
    float limit = limitIn;
    if (rigChanged()) {
        // A second apse closes the nave behind the original shot.
        if (ray.z<0.0) { eye.z = -eye.z; ray.z = -ray.z; }
        ray.z = max(0.000001,ray.z);
        if (eye.z< -36.2) { limit = apseLeave(vec3(eye.xy,-eye.z),vec3(ray.xy,-ray.z),limit); }
    }
    float nearD = (36.2-eye.z)/ray.z;
    if (nearD>=limit && !rigChanged()) { return limit; }
    float midD = (38.19-eye.z)/ray.z;
    float farD = (39.64-eye.z)/ray.z;
    float end = min(limit,farD);
    for (int k=0; k<2; k++) {
        float a = nearD;
        float b = min(midD,end);
        float base = 2.7;
        float width = 2.68;
        float rise = 3.32;
        if (k==1) { a = midD; b = end; base = 2.35; width = 1.53; rise = 2.57; }
        a = max(0.0,a);
        if (a>=end) { break; }
        if (b<=0.0) { continue; }
        vec2 start = eye.xy-vec2(0.0,base);
        if (arch(start+ray.xy*b,rise,width)>0.0) { continue; }
        if (arch(start+ray.xy*a,rise,width)<=0.0) { end = a; break; }
        for (int j=0; j<13; j++) {
            float m = 0.5*(a+b);
            if (arch(start+ray.xy*m,rise,width)>0.0) { a = m; } else { b = m; }
        }
        end = b;
    }
    vec2 low = overlap(slab(eye.x,ray.x,0.87),slab(eye.z-37.43,ray.z,0.47));
    low = overlap(low,slab(eye.y-0.49,ray.y,0.70));
    vec2 top = overlap(slab(eye.x,ray.x,0.97),slab(eye.z-37.43,ray.z,0.61));
    top = overlap(top,slab(eye.y-1.21,ray.y,0.097));
    if (low.y>=low.x && low.x>0.0) { end = min(end,low.x); }
    if (top.y>=top.x && top.x>0.0) { end = min(end,top.x); }
    if (rigChanged()) {
        // The altar of the apse at the back of the eye.
        low = overlap(slab(eye.x,ray.x,0.87),slab(eye.z+37.43,ray.z,0.47));
        low = overlap(low,slab(eye.y-0.49,ray.y,0.70));
        top = overlap(slab(eye.x,ray.x,0.97),slab(eye.z+37.43,ray.z,0.61));
        top = overlap(top,slab(eye.y-1.21,ray.y,0.097));
        if (low.y>=low.x && low.x>0.0) { end = min(end,low.x); }
        if (top.y>=top.x && top.x>0.0) { end = min(end,top.x); }
    }
    return end;
}
vec2 traceSalt(vec3 eye, vec3 ray, float limit, float scroll) {
    float d = min(limit,(6.94-(2.0*step(0.0,ray.x)-1.0)*eye.x)/max(0.00001,abs(ray.x)));
    float mat = 1.0;
    float altar = sanctuaryHit(eye,ray,d);
    if (altar<d) { d = altar; mat = 6.0; }
    float pier = pierTrace(eye,ray,d,scroll);
    if (pier<d) { d = pier; mat = 4.0; }
    float vault = roofTrace(eye,ray,d,scroll);
    if (vault<d) { d = vault; mat = 5.0; }
    float stal = frostTrace(eye,ray,d,scroll);
    if (stal<d) { d = stal; mat = 3.0; }
    float stepD = floorTrace(eye,ray,d,scroll);
    if (stepD<d) { d = stepD; mat = 2.0; }
    return vec2(d,mat);
}
// Open air in the hall: under the vaults, over brine and terraces, between
// walls, piers and altars. Negative inside the salt.
float openAir(vec3 p, float scroll) {
    float air = min(6.94-abs(p.x),p.y-0.135);
    air = min(air,sanctuary(vec3(p.xy,abs(p.z))));
    air = min(air,terrace(p,scroll));
    if (p.y>3.3) { air = min(air,ceiling(p,scroll)); }
    if (p.y>4.9) { air = min(air,frost(p,scroll)); }
    return min(air,arcade(p,scroll));
}
// Where a ray first stands in the open hall. A wall, a vault or the floor
// seen from behind is not drawn. -1 is never.
float hallEntry(vec3 eye, vec3 ray, float scroll) {
    vec3 inv = vec3(inverseSlope(ray.x),inverseSlope(ray.y),inverseSlope(ray.z));
    vec3 a = (vec3(-6.94,0.14,-39.64)-eye)*inv;
    vec3 b = (vec3(6.94,7.5,39.64)-eye)*inv;
    vec3 lo = min(a,b);
    vec3 hi = max(a,b);
    float d = max(0.0,max(lo.x,max(lo.y,lo.z)));
    float end = min(hi.x,min(hi.y,hi.z));
    for (int i = 0; i<400; i++) {
        if (d>=end) { return -1.0; }
        float air = openAir(eye+ray*d,scroll);
        if (air>0.0041) { return d; }
        d += max(0.007,0.9*abs(air));
    }
    return -1.0;
}
float relief(vec3 p, float scroll, int part) {
    if (part==2) { return terrace(p,scroll); }
    if (part==3) { return frost(p,scroll); }
    if (part==4) { return arcade(p,scroll); }
    if (part==5) { return ceiling(p,scroll); }
    if (part==6) { return sanctuary(vec3(p.xy,abs(p.z))); }
    return 6.94-abs(p.x);
}
vec3 calcSaltNormal(vec3 p, float scroll, int part) {
    vec3 e = vec3(0.0021,0.0,0.0);
    float m = relief(p,scroll,part);
    vec3 n = vec3(relief(p+e,scroll,part),relief(p+e.yxy,scroll,part),relief(p+e.yyx,scroll,part));
    return normalize(n-vec3(m)+vec3(0.000001));
}

vec3 fixture(float bay) {
    if (wrapMod(bay,3.0)==1.0) { return vec3(0.42,0.871,1.28); }
    return vec3(2.91,1.46,0.51);
}
vec3 evalCathedralLights(vec3 p, vec3 n, float scroll, float t) {
    float b0 = floor((p.z+scroll)/BAY_Z+0.5);
    vec3 sum = vec3(0.0);
    for (int j = -1; j<=1; j++) {
        float bay = b0+float(j);
        float z = bay*BAY_Z-scroll;
        vec3 light = fixture(bay);
        float pulse = 0.97+0.03*sin(2.0*t+wrapMod(bay,3.0)*2.09);
        for (int i=0; i<2; i++) {
            float x = (2.0*float(i)-1.0)*2.72;
            vec3 delta = vec3(x,0.65,z-0.78)-p;
            float d2 = dot(delta,delta);
            vec3 dir = delta/max(0.01,sqrt(d2));
            float cone = 0.173+0.88*smoothstep(-0.13,0.841,-dir.y);
            float facing = 0.176+0.83*sat(dot(dir,n));
            sum += light*(cone*facing*pulse/(0.157+0.81*d2));
        }
    }
    float apse = 36.97;
    if (rigChanged() && p.z<0.0) { apse = -apse; }
    vec3 altar = vec3(0.0,2.34,apse)-p;
    float warm = sat(dot(n,normalize(altar+vec3(0.00001))));
    sum += vec3(2.71,1.57,0.731)*(0.13+0.87*warm)/(1.0+0.091*dot(altar,altar));
    float y = 5.43-p.y;
    float z = centered(p.z+scroll-2.5,BAY_Z);
    float x = p.x+3.18;
    float slit = sq(x)+sq(z)+sq(y);
    vec3 window = normalize(vec3(-x,y,-z)+vec3(0.00001));
    float beam = 0.14+0.86*sat(dot(n,window));
    sum += vec3(1.29,2.07,3.11)*beam/(0.19+0.77*slit);
    sum += vec3(0.571,0.531,0.47)*bell(z*0.41)*smoothstep(3.61,6.83,p.y)*(0.13+sat(-n.y));
    sum += vec3(0.103,0.14,0.193)*smoothstep(4.13,6.79,abs(p.x));
    return sum*(0.378+1.12*uplight);
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), f.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), f.x),
        f.y
    );
}

float fbm3Z(vec2 pIn, float repY) {
    vec2 p = pIn;
    float v = 0.0;
    float a = 0.5;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(p, r);
        p = vec2(p.x * 2.03 + 7.13, p.y * 2.0 + 0.37 * r);
        r *= 2.0;
        a *= 0.5;
    }
    return v / 0.875;
}

vec3 shadeHalite(vec3 p, vec3 ray, float reach, int matId, float zScroll, float t, bool isRefl) {
    vec3 n = calcSaltNormal(p,zScroll,matId);
    bool isApse = (p.z > 36.15);
    if (rigChanged()) { isApse = abs(p.z)>36.15; }
    float pzLin = p.z+zScroll;
    if (isApse) { pzLin = abs(p.z); }
    float az = pzLin * (6.28318530718 / PERIOD_Z);

    vec3 tw = abs(n);
    tw = tw * tw;
    tw /= max(0.0001, tw.x + tw.y + tw.z);

    float chiseled = 0.0;
    float chipF = 0.0;
    float crystalFace = 0.0;
    float crystalGlint = 0.0;
    if (isRefl) {
        if (tw.x > 0.01) { chiseled += noise2Z(vec2(p.y * 2.2, pzLin * 2.0), 30.0) * tw.x; }
        if (tw.y > 0.01) { chiseled += noise2Z(vec2(p.x * 2.2, pzLin * 2.0), 30.0) * tw.y; }
        if (tw.z > 0.01) { chiseled += noise2Z(vec2(p.x * 2.2, p.y * 2.2), 1024.0) * tw.z; }
        chipF = chiseled;
        crystalFace = chiseled;
        crystalGlint = chiseled;
    } else {
        if (tw.x > 0.01) {
            float chX = fbm3Z(vec2(p.y * 2.2, pzLin * 2.0), 30.0);
            float cpX = fbm3Z(vec2(p.y * 5.2 + chX * 0.9, pzLin * 5.0), 75.0);
            chiseled += chX * tw.x;
            chipF += cpX * tw.x;
            crystalFace += noise2Z(vec2(p.y * 16.0 + cpX * 1.4, pzLin * 16.0), 240.0) * tw.x;
            crystalGlint += noise2Z(vec2(p.y * 32.0, pzLin * 32.0), 480.0) * tw.x;
        }
        if (tw.y > 0.01) {
            float chY = fbm3Z(vec2(p.x * 2.2, pzLin * 2.0), 30.0);
            float cpY = fbm3Z(vec2(p.x * 5.2 + chY * 0.9, pzLin * 5.0), 75.0);
            chiseled += chY * tw.y;
            chipF += cpY * tw.y;
            crystalFace += noise2Z(vec2(p.x * 16.0 + cpY * 1.4, pzLin * 16.0), 240.0) * tw.y;
            crystalGlint += noise2Z(vec2(p.x * 32.0, pzLin * 32.0), 480.0) * tw.y;
        }
        if (tw.z > 0.01) {
            float chZ = fbm3Z(vec2(p.x * 2.2, p.y * 2.2), 1024.0);
            float cpZ = fbm3Z(vec2(p.x * 5.2 + chZ * 0.9, p.y * 5.2), 1024.0);
            chiseled += chZ * tw.z;
            chipF += cpZ * tw.z;
            crystalFace += noise2Z(vec2(p.x * 16.0 + cpZ * 1.4, p.y * 16.0), 1024.0) * tw.z;
            crystalGlint += noise2Z(vec2(p.x * 32.0, p.y * 32.0), 1024.0) * tw.z;
        }
    }

    float blur = smoothstep(2.3,14.51,reach*720.0/max(1.0,min(resolution.y,1.24*resolution.x)));
    crystalGlint = mix(crystalGlint,0.49,blur*0.91);
    crystalFace = mix(crystalFace,0.51,blur*0.69);
    float fold = p.y+0.139*sin(3.0*az+1.61*p.x)+0.217*sin(p.y*1.29+az+1.21*chiseled)+0.209*(chipF-0.51);
    float layer = 0.5+0.5*cos(fold*11.71+1.51*sin(fold*3.79));
    float band = 0.5+0.5*sin(fold*21.7+1.11*chiseled);
    float rose = smoothstep(0.43,0.81,layer*0.52+band*0.341+chipF*0.24);
    float thread = abs(sin(fold*19.7+1.61*chipF+0.36*crystalFace));
    float vein = 1.0-smoothstep(0.01,0.21,thread);
    float slate = smoothstep(0.17,0.79,chiseled+0.16*band-0.13*crystalFace);
    vec3 base = mix(vec3(0.077,0.08,0.093),vec3(0.473,0.469,0.433),slate);
    base = mix(base,vec3(0.61,0.293,0.227)*(0.38+chipF),0.34*rose);
    base = mix(base,vec3(0.941,0.911,0.871),vein*0.33);
    float seam = abs(sin(0.47*p.x+az*2.0+fold*3.17+chiseled*2.89));
    float hairline = bell((seam-0.117)*27.0)*(1.0-0.71*blur);
    float mica = noise2Z(vec2(136.0*p.x+51.0*p.y,pzLin*121.0+89.0*p.y),1815.0);
    base *= (0.21+0.53*crystalFace+0.53*crystalGlint+0.21*chipF)*(0.48+0.81*chiseled);
    base *= (0.731+0.539*mix(mica,0.52,blur))*(1.0-0.63*hairline);
    base += vec3(0.231,0.221,0.193)*bell((seam-0.181)*24.0)*chipF;
    vec3 bump = vec3(chipF-0.5,crystalFace-0.5,crystalGlint-0.5);
    n = normalize(n+bump*(0.29+0.39*vein));
    if (isApse) {
        float archDist = abs(length(vec2(p.x * 1.15, max(0.0, p.y - 2.25) * 0.85)) - 1.55);
        float archTrim = 1.0 - smoothstep(0.05, 0.24, archDist);
        float ribs = 1.0 - smoothstep(0.04, 0.14, abs(fract(p.x * 1.25 + 0.5) - 0.5));
        base = mix(base, vec3(0.62, 0.52, 0.36), archTrim * 0.68);
        base *= (0.82 + 0.26 * ribs);
    }

    if ((matId == 2 && abs(p.x)<2.09) || matId == 3) {
        base = mix(vec3(0.139,0.107,0.086),vec3(0.914,0.871,0.759),sq(0.16+chipF));
    }

    float saltCrust = (1.0 - smoothstep(0.10, 0.46, p.y)) * smoothstep(0.30, 0.74, chipF);
    base = mix(base,vec3(0.82,0.81,0.743),saltCrust*0.21);
    if (matId==2 || matId==3) {
        float mineral = noise2(vec2(p.x*57.0+11.0*p.y,p.y*91.0+5.1*p.x));
        float drip = noise2(vec2(p.x*79.0,p.y*6.01+sin(az)));
        float lip = smoothstep(0.181,0.231,p.y);
        base *= 0.06+0.73*drip+0.61*mineral+0.15*lip;
        if (matId==3) { base += vec3(0.24,0.23,0.19)*sq(mineral); }
    }

    float z = centered(p.z+zScroll,BAY_Z);
    float shelfShade = 1.0;
    if (matId==4) {
        float x = abs(abs(p.x)-3.61);
        float channel = min(abs(z),x);
        float lip = min(abs(p.y-3.41),abs(p.y-0.831));
        float axis = min(abs(channel-0.32),abs(channel-0.409));
        shelfShade *= 1.0-0.513*bell(lip*14.1);
        shelfShade *= 1.0-0.39*bell((axis-0.009)*81.0)*smoothstep(1.11,1.26,p.y);
        float gilt = bell((p.y-3.663)*51.3)+bell((p.y-0.951)*71.1);
        base += vec3(0.371,0.251,0.139)*gilt;
    }
    if (matId==2) {
        float x = abs(p.x);
        float seamD = min(abs(x-2.379),abs(x-2.67));
        shelfShade *= 1.0-0.61*bell(seamD*19.0)*sat(n.y);
        float edge = min(abs(p.y-0.231),abs(p.y-0.371));
        base += vec3(0.17,0.161,0.13)*bell(97.0*edge)*(1.0-sat(n.y));
        float chisels = noise2Z(vec2(29.0*p.x+13.0*p.y,pzLin*61.0+3.11*p.y),915.0);
        base *= mix(0.29+1.39*chisels,0.93,blur);
    }
    vec3 lights = evalCathedralLights(p, n, zScroll, t);
    float graze = pow(1.0 - sat(dot(n, -ray)), 2.6);
    float lowZone = 1.0 - smoothstep(0.15, 2.35, p.y);
    float rimCatch = (0.35 + 0.65 * smoothstep(0.48, 0.86, chipF)) * (0.35 + 0.65 * graze);
    vec3 hotWash = lights * (0.32 * graze + 0.58 * lowZone * rimCatch);

    float facetSpec = pow(sat(crystalFace), 9.0) * (0.28 + 0.72 * graze) * 0.42;
    float glintSpec = pow(sat(crystalGlint), 14.0) * smoothstep(0.50, 0.86, chipF) * 1.15;

    float brineProx = exp(-0.24 * max(0.0, p.y)) * (1.0 - smoothstep(1.8, 5.2, abs(p.x)));
    vec3 brineBounce = vec3(0.07, 0.29, 0.27) * (0.45 + 0.65 * brine) * brineProx * (0.45 + 0.55 * sat(-n.y));
    vec3 amb = vec3(0.303, 0.331, 0.391) * (0.5 + 0.5 * sat(n.y * 0.5 + 0.5));

    float aisleAO = 0.51 + 0.49 * smoothstep(0.0, 2.8, 6.4 - abs(p.x));
    vec3 lit = base*(amb+brineBounce+lights)+hotWash+lights*(facetSpec+glintSpec);
    return lit*aisleAO*shelfShade;
}

// Analytic heights and slopes drive the surface, refracted floor,
// reflected arches and the focusing of light on the basin bed.
vec3 wave(vec2 p, float t) {
    vec2 a = vec2(3.27,2.93215314);
    vec2 b = vec2(-2.19,6.70206433);
    vec2 c = vec2(6.21,11.72861257);
    float u = dot(a,p)+2.0*t;
    float v = dot(b,p)-3.0*t;
    float w = dot(c,p)+4.0*t;
    float y = 0.0041*sin(u)+0.0021*sin(v)+0.00073*sin(w);
    vec2 slope = a*(0.0041*cos(u))+b*(0.0021*cos(v))+c*(0.00073*cos(w));
    return vec3(y,slope)*(0.40+0.53*brine);
}
float waterTrace(vec3 eye, vec3 ray, float t, float scroll) {
    if (ray.y>=-0.027) { return 120.0; }
    float d = (eye.y-0.14)/(-ray.y);
    float far = 79.0;
    if (d>far || abs(eye.x+ray.x*d)>2.21) { return 120.0; }
    for (int k=0; k<4; k++) {
        vec3 p = eye+ray*d;
        vec3 h = wave(p.xz+vec2(0.0,scroll),t);
        float den = max(0.021,dot(h.yz,ray.xz)-ray.y);
        d += (p.y-0.14-h.x)/den;
    }
    return d;
}
float caustic(vec2 p, float t) {
    vec2 k = vec2(8.19,5.02654825);
    vec2 l = vec2(-4.37,11.72861257);
    vec2 m = vec2(7.89,14.66076572);
    float a = 0.0063*sin(dot(k,p)+2.0*t);
    float b = 0.0037*sin(dot(l,p)-3.0*t);
    float c = 0.0018*sin(dot(m,p)+4.0*t);
    vec2 bend = a*k*k+b*l*l+c*m*m;
    float shear = a*k.x*k.y+b*l.x*l.y+c*m.x*m.y;
    float jacobian = (1.0-bend.x)*(1.0-bend.y)-shear*shear;
    return 0.117/sqrt(sq(jacobian)+0.009);
}
// 0 in the original shot, 1 after the first degrees of a turn.
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
// The original shot measures detail by the distance ahead. A turned view
// takes the distance from its own eye.
float reachOf(vec3 eye, vec3 p) {
    if (!rigChanged()) { return p.z; }
    return mix(p.z,max(abs(p.z-eye.z),0.7*length(p.xz-eye.xz))*rigFov(),leaving());
}
vec3 shadeBrine(vec3 eye, vec3 p, vec3 ray, float t, float scroll) {
    vec2 q = p.xz+vec2(0.0,scroll);
    vec3 h = wave(q,t);
    float grit = noise2Z(vec2(q.x*14.0,q.y*21.0)+vec2(0.36*cos(t),0.31*sin(t)),315.0);
    float fine = noise2Z(vec2(q.x*29.0,q.y*39.0)+vec2(0.27*sin(t),0.39*cos(t)),585.0);
    vec3 n = normalize(vec3(-h.y+0.009*(grit-0.5),1.0,-h.z+0.014*(fine-0.5)));
    vec3 refr = refract(ray,n,0.751);
    float height = 0.171+0.49*(1.0-smoothstep(0.13,2.19,abs(p.x)));
    vec2 bed = q+refr.xz*(height/max(0.23,-refr.y));
    float salt = fbm3Z(bed*4.0,60.0);
    float shale = fbm3Z(bed*9.0+vec2(0.83*salt),135.0);
    float lens = caustic(bed+vec2(0.037*shale),t);
    float lamp = bell((abs(bed.x)-1.57)*2.69)*bell(centered(bed.y-0.53,5.0)*1.61);
    float fissure = smoothstep(0.0,0.091,abs(salt+0.27*shale-0.611));
    vec3 sand = mix(vec3(0.011,0.087,0.091),vec3(0.19,0.391,0.241),salt);
    sand *= (0.11+1.39*shale)*(0.23+0.73*fissure)*(0.27+1.19*lens);
    vec3 bottom = sand+vec3(0.007,0.073,0.057)*height;
    bottom += vec3(1.491,1.047,0.384)*lamp*(0.19+2.43*sq(shale)+1.19*lens);
    bottom *= 0.49+0.83*brine;
    vec3 bounce = normalize(reflect(ray,n));
    vec3 origin = p+vec3(0.0,0.0041,0.0);
    vec2 hit = traceSalt(origin,bounce,51.0,scroll);
    vec3 mirrored = origin+bounce*hit.x;
    vec3 reflected = shadeHalite(mirrored,bounce,reachOf(eye,mirrored),int(hit.y),scroll,t,true);
    float haze = 1.0-exp(-max(0.0,hit.x-4.0)*(0.007+0.016*mist));
    reflected = mix(reflected,vec3(0.11,0.143,0.163),haze);
    float fresnel = 0.107+0.71*pow(1.0-sat(dot(n,-ray)),3.61);
    return mix(bottom,reflected,fresnel);
}

// Integrate a finite shaft through each clerestory. Intersect the
// light with the visible interval, including the nearest arcade.
vec3 dustLight(vec3 eye, vec3 ray, float depth, float scroll, float t) {
    if (mist<0.001) { return vec3(0.0); }
    vec3 light = vec3(0.0);
    vec3 slope = vec3(ray.x+0.761*ray.y,0.151*ray.y,ray.z+0.29*ray.y);
    float inv = 1.0/max(0.001,dot(slope,slope));
    float z0 = floor((eye.z+scroll)/5.0)*5.0+2.5-scroll;
    float lean = 1.4;
    float sense = 1.0;
    int first = 0;
    if (rigChanged()) {
        // The shafts lean, so a ray across the nave meets those beside it.
        lean = mix(1.4,3.0,leaving());
        first = -1;
        if (ray.z<0.0) { sense = -1.0; }
    }
    for (int j=first; j<6; j++) {
        float z = z0+sense*float(j)*5.0;
        if (sense*(z-eye.z)>depth*abs(ray.z)+lean) { break; }
        vec3 start = vec3(eye.x+0.761*eye.y-1.214,0.151*(eye.y-4.37),eye.z-z+0.29*(eye.y-5.51));
        float mid = -dot(slope,start)*inv;
        vec3 q = start+mid*slope;
        float l2 = dot(q,q);
        if (l2>=1.69) { continue; }
        float halfSpan = sqrt((1.69-l2)*inv);
        float a = max(0.0,mid-halfSpan);
        float b = min(depth,mid+halfSpan);
        if (a>=b) { continue; }
        float mass = 0.0;
        for (int k=0; k<4; k++) {
            float d = mix(a,b,(float(k)+0.5)*0.25);
            vec3 local = start+d*slope;
            float stripe = noise2(vec2(11.3*local.x,4.1*local.z));
            float peak = exp(-1.7*dot(local,local)-1.91*sq(local.x));
            float grain = noise2(vec2(local.x+0.191*sin(t),local.y*3.0+0.14*cos(t)+local.z));
            mass += peak*(0.23+1.19*stripe)*(0.371+grain);
        }
        if (j<0) { mass *= leaving(); }
        light += vec3(0.311,0.451,0.61)*mass*(b-a)*mist*0.21;
    }
    return light;
}
vec3 applyAtmosphere(vec3 eye, vec3 ray, vec3 col, float depth, float t, float zScroll) {
    float d = max(0.0, min(depth, 40.0) - 4.0);
    float tau = d * (0.006 + 0.011 * mist);
    vec3 fogCol = mix(vec3(0.075, 0.10, 0.12), vec3(0.32, 0.22, 0.12) * (0.45 + 0.55 * uplight), 0.46);
    vec3 outCol = mix(col, fogCol, 1.0 - exp(-tau));

    if (ray.z > 0.15 || rigChanged()) {
        float uBoost = 0.33 + 0.79 * uplight;
        float startBay = floor((eye.z + zScroll) / BAY_Z);
        float sense = 1.0;
        int first = 0;
        if (rigChanged()) {
            // Sconces and mist stand on both sides of a turned view.
            first = -1;
            if (ray.z<0.0) { sense = -1.0; startBay += 1.0; }
        }
        for (int k = first; k < 5; k++) {
            float b = startBay + sense * float(k);
            float lz = (b - 0.156) * BAY_Z - zScroll;
            float fresh = 1.0;
            if (rigChanged()) {
                if (abs(lz) > 35.5) { continue; }
                // The shot leaves out the sconce beside its eye.
                if (sense * (lz - eye.z) <= 0.5) { fresh = leaving(); }
            } else if (lz <= eye.z + 0.5 || lz > 35.5) { continue; }
            float bMod = wrapMod(b, 3.0);
            vec3 lCol = fixture(b);
            float pulse = 0.95 + 0.05 * sin(2.0 * t + bMod * 2.1);
            for (int s = 0; s < 2; s++) {
                float sx = (2.0*float(s)-1.0)*2.72;
                vec3 lPos = vec3(sx, 0.693, lz);
                vec3 toL = lPos - eye;
                float lDist = length(toL);
                if (lDist > depth + 0.35) { continue; }
                vec3 lDir = toL / max(0.01, lDist);
                float angDist = length(ray - lDir) * lDist;
                float vis = smoothstep(lDist - 0.5, lDist + 0.05, depth);
                float halo = exp(-angDist * 7.5) * 0.65 + exp(-angDist * 2.0) * 0.12;
                outCol += lCol * uBoost * pulse * halo * fresh * vis / (1.0 + 0.016 * lDist * lDist) * (0.45 + 0.65 * mist);
            }
            float mt = sense * (lz + 2.5 - eye.z) / max(0.15, abs(ray.z));
            bool sheet = sense * (lz + 2.5 - eye.z) > 3.0;
            if (sheet && mt > 3.5 && mt < depth && abs(lz + 2.5) < 35.5) {
                vec2 mp = eye.xy + ray.xy * mt;
                float band = exp(-sq((mp.y - 2.05) * 1.4)) * (1.0 - smoothstep(2.6, 5.2, abs(mp.x)));
                float mTex = fbm4(vec2(mp.x * 0.72 + 0.24 * cos(t), bMod * 3.1 + 0.24 * sin(t)));
                outCol += vec3(0.46, 0.48, 0.50) * band * mTex * mist * 0.13 * exp(-0.04 * mt) * smoothstep(0.15, 0.4, abs(ray.z));
            }
        }
    }
    return outCol+dustLight(eye,ray,depth,zScroll,t);
}

vec4 draw(vec2 uv) {
    float t = 6.28318530718 * fract(time);
    float zScroll = fract(time) * PERIOD_Z;
    vec3 eye = station(t);
    vec3 ray = gaze(uv, t);
    float entry = 0.0;
    float far = 52.0;
    if (rigChanged()) {
        entry = hallEntry(eye,ray,zScroll);
        if (entry<0.0) { return vec4(0.010,0.009,0.009,0.0); }
        eye += ray*entry;
        far = 81.0;
    }

    float brineT = waterTrace(eye,ray,t,zScroll);
    vec2 hit = traceSalt(eye,ray,min(brineT+0.05,far),zScroll);
    float caveT = hit.x;
    int matId = int(hit.y);
    float depth = caveT;
    vec3 col = vec3(0.0);
    bool wet = brineT < caveT;
    if (wet) {
        depth = brineT;
        col = shadeBrine(eye, eye + ray * brineT, ray, t, zScroll);
    } else {
        vec3 p = eye + ray * caveT;
        col = shadeHalite(p, ray, reachOf(eye, p), matId, zScroll, t, false);
    }

    col = applyAtmosphere(eye, ray, col, depth, t, zScroll);
    return vec4(max(col, vec3(0.0)), depth + entry);
}

void main() { fragColor = draw(v_texCoord); }
