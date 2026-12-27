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
uniform float heat;
uniform float glaze;
uniform float focus;
uniform float motes;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D clayTex;
uniform sampler2D hillsTex;
uniform sampler2D bedTex;
uniform sampler2D blockTex;
uniform sampler2D ceilingTex;
uniform sampler2D flameTex;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float turnTime() { return fract(time)*6.28318530718; }
float bell(float x) { return exp(-x*x); }
float gradeY(float z) { return 0.117*z; }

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

vec3 shotEye() {
    float t = turnTime();
    float z = -0.041+0.79*(approach-0.5)+0.071*sin(2.0*t);
    return vec3(0.503+0.399*(travel-0.5),1.213+0.371*(altitude-0.5)+gradeY(z),z);
}
vec3 camera() {
    vec3 origin = shotEye();
    if (!rigChanged()) { return origin; }
    // Follow the grade between the firing chambers and the shelves.
    vec3 slide = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),3.5);
    float reach = 11.75;
    if (slide.z<0.0) { reach = 15.21; }
    float dz = slide.z/sqrt(1.0+(slide.z/reach)*(slide.z/reach));
    float z = origin.z+dz;
    float under = smoothstep(0.4,2.7,-z);
    float recentre = smoothstep(0.0,2.4,abs(dz));
    float mid = mix(origin.x,-0.095+under*0.153,recentre);
    float width = 0.758+under*0.213-mid;
    if (slide.x<0.0) { width = 1.033+mid; }
    float x = mid+slide.x/sqrt(1.0+(slide.x/width)*(slide.x/width));
    float ground = gradeY(z)+0.121*(min(0.0,z)-min(0.0,origin.z))+0.113*max(0.0,z-7.5);
    float bank = smoothstep(1.3,4.7,z);
    float head = origin.y-gradeY(origin.z)+0.229*bank;
    float clearance = head-0.673-0.245*bank;
    if (slide.y>0.0) {
        float gate = min(abs(z+6.8),abs(z+16.8));
        clearance = mix(2.01,3.79,smoothstep(0.73,3.1,gate))-head;
    }
    float climb = slide.y/clearance;
    return vec3(x,ground+head+slide.y/sqrt(1.0+climb*climb),z);
}

vec3 shotRay(vec2 uv) {
    float t = turnTime();
    float narrow = 1.0-smoothstep(0.69,1.41,resolution.x/resolution.y);
    vec2 lens = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.397);
    vec2 yz = turn(vec2(lens.y,1.076-0.427*narrow),-0.087+0.013*cos(2.0*t));
    vec2 xz = turn(vec2(lens.x,yz.y),0.163+0.031*sin(t)+0.022*narrow);
    return normalize(vec3(xz.x,yz.x,max(0.003,xz.y)));
}

vec3 viewRay(vec2 uv) {
    if (!rigChanged()) { return shotRay(uv); }
    vec2 film = vec2(0.5)+(uv-vec2(0.5))*rigFov();
    return rigDirection(shotRay(film),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float kilnID(float z) { return clamp(floor((z-3.481)/3.371+0.5),0.0,4.0); }
vec3 mouth(float k) {
    float z = 3.481+3.371*k;
    return vec3(-1.761,gradeY(z)+1.113,z);
}
vec3 flameTint() { return vec3(1.0,0.211,0.017); }
float glow(float k) {
    float t = turnTime();
    float f = 0.131*sin(t*8.0+k*2.71)+0.071*cos(t*13.0-k*1.71)+0.037*sin(t*19.0+k*9.17);
    return (0.51+1.19*heat+f)*(0.701+0.19*cos(3.511*k)+0.121*bell(k*9.1));
}

vec4 clayAt(vec2 p) {
    vec2 q = abs(fract(p/9.0)*2.0-vec2(1.0))*958.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(clayTex,i,0),texelFetch(clayTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(clayTex,i+ivec2(0,1),0),texelFetch(clayTex,i+ivec2(1,1),0),f.x),f.y);
}
vec4 flameAt(vec2 p) {
    vec2 q = clamp(p*252.0+vec2(255.5,0.5),vec2(0.0),vec2(510.999,494.999));
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(flameTex,i,0),texelFetch(flameTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(flameTex,i+ivec2(0,1),0),texelFetch(flameTex,i+ivec2(1,1),0),f.x),f.y);
}
float sideOf(float x) { return 2.0*step(0.0,x)-1.0; }
float reciprocal(float x) { return sideOf(x)/max(0.00000001,abs(x)); }
vec3 inverseRay(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.00000001));
}
float fireSpread(float z, float k) {
    float offset = z-mouth(k).z;
    if (k==0.0 && offset<0.0) { return 1.0; }
    if (k==4.0 && offset>0.0) { return 1.0; }
    return 1.0-smoothstep(1.171,1.6855,abs(offset));
}
vec3 flameLight(vec3 p, vec3 n, vec3 ray, vec3 albedo, float wet) {
    float k = kilnID(p.z);
    vec3 source = mouth(k);
    vec3 delta = source-p;
    float dist = dot(delta,delta);
    vec3 lightDir = delta*inversesqrt(max(dist,0.00001));
    vec3 r = reflect(ray,n);
    float align = sat(dot(lightDir,r));
    float spread = fireSpread(p.z,k);
    float power = glow(k)*0.917*spread/(0.79+dist);
    vec3 sky = vec3(0.481,0.521,0.617)*(0.31+0.61*sat(0.47+0.53*n.y));
    float ambient = 0.871+0.219*smoothstep(0.13,1.71,1.591-p.x);
    vec3 c = albedo*sky*ambient;
    c += flameTint()*power*(albedo*(0.431+1.31*sat(dot(n,lightDir)))+vec3(wet*pow(align,17.0)*1.71));
    c += vec3(0.211,0.237,0.279)*ambient*wet*pow(sat(dot(r,normalize(vec3(0.041,0.491,1.0)))),11.71);
    return c;
}

vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = inverseRay(ray);
    for (int g = 0; g < 20; g++) {
        vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
        vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
        vec3 t0g = (lo.xyz-eye)*inv;
        vec3 t1g = (hi.xyz-eye)*inv;
        vec3 entry = min(t0g,t1g);
        vec3 exitT = max(t0g,t1g);
        float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (int i = int(lo.w); i < int(hi.w); i++) {
            vec3 rel = eye-texelFetch(poseTex,ivec2(0,i),0).xyz;
            vec4 u = texelFetch(poseTex,ivec2(1,i),0);
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            vec3 extent = vec3(u.w,v.w,w.w);
            vec3 invLocal = inverseRay(d);
            vec3 c0 = (-extent-o)*invLocal;
            vec3 c1 = (extent-o)*invLocal;
            vec3 a = min(c0,c1);
            vec3 b = max(c0,c1);
            float nearT = max(a.x,max(a.y,a.z));
            float farT = min(b.x,min(b.y,b.z));
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3(nearT,float(i),farT-nearT);
            }
        }
    }
    return best;
}

vec4 hearth(vec3 eye, vec3 ray, float start, float stopT, vec3 back, float id) {
    float depth = stopT;
    vec3 c = back;
    float t = turnTime();
    for (int j = 0; j < 8; j++) {
        float k = float(j);
        float u = float(j % 3) - 1.0;
        float row = floor(k / 3.0);
        vec3 base = vec3(-0.831 + 0.201 * u, -0.811 + 0.207 * row, 0.071 * sin(3.71 * k));
        vec3 dir = normalize(vec3(0.181 * cos(k * 9.11), 0.167 * sin(k * 4.931) - 0.311, 1.0));
        if (row == 1.0) {
            base = vec3(-0.817, -0.609 + 0.057 * u, 0.237 * u);
            dir = normalize(vec3(1.0, -0.119 + 0.211 * cos(4.71 * k), 0.171 * u));
        }
        vec3 o = eye - base;
        float rad = 0.101 + 0.017 * sin(1.731 * k);
        float len = 0.367 + 0.071 * cos(11.71 * k);
        if (row==1.0) { len = 0.289+0.041*u; }
        float side = dot(o, dir);
        float slope = dot(ray, dir);
        vec3 v = ray - dir * slope;
        vec3 a = o - dir * side;
        float A = max(dot(v, v), 0.000001);
        float B = dot(v, a);
        float h = B * B - A * (dot(a, a) - rad * rad);
        if (h < 0.0) { continue; }
        float root = sqrt(h);
        float inv = mix(-1.0, 1.0, step(0.0, slope)) / max(abs(slope), 0.000001);
        float cap = -side * inv - abs(inv) * len;
        float s = max(cap, (-B - root) / A);
        if (s >= depth || s < start || s > min((-B + root) / A, -side * inv + abs(inv) * len)) { continue; }
        depth = s;
        vec3 n = normalize(a + v * s + vec3(0.000001));
        if (cap >= s) { n = -mix(-1.0, 1.0, step(0.0, slope)) * dir; }
        vec3 p = eye + ray * s;
        // Alligator-charred deep black bark cracked by glowing incandescent ember grids.
        float along = dot(p-base,dir);
        vec3 lateral = normalize(cross(dir,vec3(0.0,1.0,0.0)));
        vec3 up = cross(lateral,dir);
        float nx = dot(lateral,n);
        float ny = dot(up,n);
        float around = atan(ny,sideOf(nx)*max(abs(nx),0.000001));
        vec2 bark = vec2(along*17.71+0.117*sin(around*3.0+4.11*along),around*1.90985932);
        vec4 coal = clayAt(vec2(along * 1.45, p.y * 1.8 + 0.65 * p.z));
        vec4 crackTex = clayAt(vec2(along * 5.2, p.y * 6.4 + p.z * 3.1));
        float gridCrack = smoothstep(0.62, 0.86, coal.w) * (0.45 + 0.55 * smoothstep(0.35, 0.78, crackTex.y));
        vec2 seam = abs(fract(bark+vec2(0.917*coal.y+0.311*crackTex.w+0.49*crackTex.y,0.671*crackTex.x+0.69*coal.x))-vec2(0.5));
        float fault = smoothstep(0.347,0.491,max(seam.x,seam.y)+0.217*(coal.y-0.51)+0.149*crackTex.w);
        float charcoal = 0.033+0.961*pow(sat(1.0-1.571*max(seam.x,seam.y)),0.47);
        float end = sat(abs(dot(dir,n)));
        float radial = length(a+v*s)/rad;
        float rings = sin(radial*39.71+coal.x*11.19+crackTex.z*4.71);
        float tips = smoothstep(0.71,0.98,rings)*0.11+0.371*gridCrack+0.371*crackTex.w*coal.z+0.131*radial*radial*crackTex.z;
        gridCrack = mix((1.0-0.971*fault)*(0.11*gridCrack+charcoal),tips,end);
        float heatZone = smoothstep(0.17,0.83,0.71*coal.y+0.19*coal.x+0.29*crackTex.y);
        gridCrack *= (0.079+0.921*heatZone)*(0.177+0.719*crackTex.z+0.29*coal.x);
        float underGlow = (1.0 - smoothstep(-0.55, 0.18, n.y)) * 0.65;
        float emberPulse = 0.71 + 0.18 * sin(t * 6.0 + k * 2.3 + along * 8.0);
        float rim = pow(sat(1.0 + dot(ray, n)), 3.2);
        vec3 charredWood = vec3(0.011,0.008,0.006)*(0.4+0.8*coal.z);
        float ashCover = smoothstep(0.371,0.711,coal.x+0.111*crackTex.z-0.071*coal.z);
        charredWood += vec3(0.391,0.219,0.153)*ashCover*sat(n.y+0.291)*(1.0-fault)*crackTex.z;
        vec3 emberRed = vec3(2.45, 0.24, 0.012);
        vec3 emberGold = vec3(4.31, 1.013, 0.079);
        vec3 emberCol = mix(emberRed, emberGold, smoothstep(0.55, 0.94, gridCrack + underGlow * 0.45));
        c = charredWood + emberCol * (gridCrack * 1.311 + underGlow * 0.091 + rim * 0.119) * emberPulse * glow(id);
    }
    float stepT = min(2.81,max(0.0,depth-start))/23.0;
    vec3 sum = vec3(0.0);
    float tau = 1.0;
    for (int j = 0; j<23; j++) {
        vec3 q = eye+ray*(start+(float(j)+0.5)*stepT);
        float y = q.y+0.917;
        float a = q.x+0.751;
        float shear = 0.051*sin(3.0*t+id+3.31*y);
        float u = 0.61*q.z+0.871*a+shear;
        vec4 fire = flameAt(vec2(u,y));
        float side = clayAt(vec2(1.37*q.x+0.47*q.z+id,0.91*y-9.0*fract(time))).y;
        float plume = fire.x-5.71*sq(a+0.097)+0.41*(side-0.491);
        float shell = bell((plume-0.079)*27.71)+fire.z*bell(4.1*a);
        float core = smoothstep(0.07,0.81,plume);
        float density = smoothstep(0.0,0.33,y-0.211)+0.217;
        if (depth<stopT) { density *= 0.033; }
        density *= fire.w*(smoothstep(-0.077,0.31,plume)*0.73+0.71*shell);
        vec3 hue = mix(vec3(2.517,0.191,0.003),vec3(7.731,2.41,0.031),core);
        hue += vec3(7.711,2.711,0.079)*shell+vec3(3.791,3.11,0.561)*sq(core);
        float opacity = 1.0-exp(-stepT*(5.71+6.71*heat)*density);
        sum += hue*opacity*tau;
        tau *= 1.0-opacity;
    }
    return vec4(c*tau+sum*glow(id)*0.87,depth);
}
vec3 brick(vec3 p, vec3 n, vec3 ray, vec2 uv, vec2 pattern, float age) {
    vec4 m = clayAt(uv * 0.771);
    vec4 s = clayAt(uv * 3.11);
    vec2 t = pattern;
    t.x += 0.491 * floor(t.y);
    vec2 cellId = floor(t);
    vec2 edge = abs(fract(t) - vec2(0.5));
    float joint = 0.5 - max(edge.x, edge.y);
    float seed = hashCell(ivec2(cellId));
    // Softer natural hand-laid mortar crevices.
    float erosion = smoothstep(0.008, 0.068, joint + 0.16 * (s.y - 0.51) + 0.045 * (m.z - 0.5));
    float cool = sat(m.x * 1.55 - 0.36 + 0.12 * seed);
    vec3 kilnBrick = mix(vec3(0.24, 0.072, 0.028), vec3(0.38, 0.21, 0.125), seed);
    kilnBrick = mix(kilnBrick, vec3(0.048, 0.038, 0.034), sat(0.72 * cool + age));
    kilnBrick *= (0.58 + 0.68 * s.z) * (0.48 + 0.78 * s.y);
    // Subtle dark-green damp kiln moss tucked along cool mortar seams.
    vec3 mortarMoss = mix(vec3(0.065, 0.055, 0.044), vec3(0.036, 0.072, 0.018), smoothstep(0.45, 0.80, m.x));
    vec3 base = mix(mortarMoss, kilnBrick, 0.32 + 0.68 * erosion);
    base += vec3(0.26, 0.25, 0.20) * smoothstep(0.72, 0.85, m.y + 0.12 * s.z);
    vec3 tRef = vec3(0.0, 1.0, 0.0);
    if (abs(n.y) > 0.8) { tRef = vec3(1.0, 0.0, 0.0); }
    vec3 tangent = normalize(cross(n, tRef));
    vec3 b = cross(n, tangent);
    vec3 g = normalize(n + (s.y - 0.5) * tangent * 0.68 + (s.x - 0.5) * b * 0.74 + (0.90 - erosion) * tangent * 0.36);
    float wet = sat(m.x + 0.34 * s.y - 0.36);
    return flameLight(p, g, ray, base, wet) * (0.46 + 0.54 * erosion);
}

float bend(float z) {
    float front = -0.331+0.317*sin(0.67*z+0.71)+0.191*sin(z*1.031);
    float farLane = -0.219+0.791*sin(z*0.671)+0.39*cos(z*0.39-1.0);
    return mix(front,farLane,smoothstep(5.0,11.0,z));
}
vec3 pavingFinish(vec3 p, vec3 n, vec3 ray, vec4 bed) {
    vec4 s = clayAt(p.xz*1.71);
    vec4 m = clayAt(p.xz*0.591);
    vec4 wear = clayAt(vec2(4.71*p.x,3.171*p.z));
    float h = bed.x;
    float seed = bed.y;
    float margin = bed.z;
    float shMask = smoothstep(0.191,0.671,bed.w);
    float age = smoothstep(0.451,1.047,abs(p.x-bend(p.z))+0.31*(m.x-0.57));
    vec3 clay = mix(vec3(0.139,0.041,0.019),vec3(0.397,0.201,0.103),seed);
    clay = mix(clay,vec3(0.077,0.073,0.069),smoothstep(0.61,0.83,s.x+0.51*(m.y-0.39)));
    vec3 stone = mix(vec3(0.061,0.041,0.029),vec3(0.191,0.219,0.021),smoothstep(0.441,0.67,m.x));
    age = max(age,smoothstep(0.381,0.891,p.x+0.281*(m.y-0.5))*(1.0-smoothstep(7.1,16.9,p.z)));
    clay = mix(clay,stone,0.91*age);
    clay *= 0.63+0.93*wear.y;
    clay += vec3(0.31,0.31,0.231)*smoothstep(0.69,0.877,0.619*wear.y+0.39*s.z);
    clay *= (0.317+0.91*s.x+0.391*wear.z)*(0.47+0.53*margin);
    vec3 shCol = mix(vec3(0.061,0.131,0.121),vec3(0.261,0.179,0.093),fract(seed*7.13));
    vec3 g = normalize(n+0.231*(wear.xyz-vec3(0.5)));
    vec3 c = flameLight(p,g,ray,mix(clay,shCol,shMask),0.07);
    float puddle = smoothstep(0.31,0.671,m.y+0.13*s.y-0.171*age-0.137*wear.w);
    vec3 smoothN = normalize(vec3(0.113*(s.y-0.5),1.0,0.071*(s.x-0.5)-0.117));
    vec3 r = reflect(ray,normalize(mix(g,smoothN,puddle*0.93)));
    vec3 wet = vec3(0.193,0.227,0.271)*smoothstep(0.11,0.41,r.y);
    wet *= (0.39+0.71*m.x)*smoothstep(-0.11,0.41,r.z);
    float k = kilnID(p.z);
    vec3 lamp = mouth(k)-p;
    float reflected = sat(dot(normalize(lamp),r));
    float attenuation = fireSpread(p.z,k);
    vec3 lobes = vec3(1.19,0.271,0.011)*glow(k)*attenuation;
    wet += lobes*(0.73*pow(reflected,47.0)+4.31*pow(reflected,173.0));
    if (r.x< -0.11) {
        float flight = (-2.51-p.x)/r.x;
        vec3 landing = p+flight*r;
        float id = kilnID(landing.z);
        vec3 u = landing-mouth(id);
        vec4 fire = flameAt(vec2(u.z,u.y+0.917));
        float slit = smoothstep(-0.913,-0.719,u.y);
        wet += vec3(9.171,2.831,0.31)*glow(id)*fire.y*slit;
    }
    float sheet = smoothstep(0.019,0.037,h+0.007*(wear.y-0.511));
    float pool = (1.0-sheet)*smoothstep(0.117,0.571,n.y)*smoothstep(0.19,0.57,m.x);
    float reflection = pow(sat(1.0+dot(ray,smoothN)),2.0);
    float glimmer = smoothstep(0.43,0.731,0.571*s.y+0.71*wear.z-0.39*wear.w);
    float skyGate = smoothstep(0.21,0.71,r.y+0.271*r.z)*(1.0-smoothstep(0.279,0.513,abs(r.x+0.11)));
    float water = pool*0.73+glimmer*puddle*skyGate;
    wet += vec3(0.231,0.251,0.271)*sq(water)*sq(glimmer)*(0.23+0.81*reflection);
    float shine = sat(puddle+shMask+0.31*s.w);
    c += wet*(1.07*shine+0.31*pool)*(0.07+0.93*margin)*(0.37+0.63*sq(sat(1.0+dot(ray,g))));
    float glint = sq(sat(n.y))*smoothstep(0.55,0.79,0.69*s.y+0.37*wear.z);
    c += vec3(0.117,0.137,0.157)*(0.31+0.91*puddle+0.93*shMask)*glint;
    c += vec3(0.19,0.161,0.137)*wear.w*wear.z*sat(n.y)*shMask;
    float valley = smoothstep(4.1,14.7,p.z);
    float sun = smoothstep(0.17,0.69,0.51*m.x+0.41*s.x+0.29*m.y);
    c += vec3(0.311,0.249,0.167)*valley*sun*sq(sat(n.y));
    c *= 0.591+0.671*sq(m.x)+0.29*wear.y;
    c += vec3(0.137,0.131,0.121)*wear.w*wear.z*sat(n.y)*age;
    c *= 0.211+0.789*margin;
    c *= 0.49+0.51*sat(0.21+0.79*n.y);
    c *= 0.73 + 0.27 * smoothstep(0.017, 0.43, 1.139 - p.x);
    float stack = abs(fract((p.z - 5.147) / 3.371 + 0.5) - 0.5);
    c *= 1.0 - 0.72 * smoothstep(4.61, 5.2, p.z) * (1.0 - smoothstep(0.06, 0.19, stack)) * (1.0 - smoothstep(-1.41, -0.71, p.x));
    c *= 1.0 - 0.74 * bell(length(p.xz - vec2(-1.191, 6.317)) * 3.717);
    c += vec3(0.079,0.091,0.111)*sq(wear.y)*glimmer*sq(sat(n.y));
    float moss = smoothstep(0.41,0.711,0.51*m.x+0.71*s.y+0.13*wear.w-0.231*wear.z);
    c += age*vec3(0.291,0.301,0.031)*moss*sq(wear.y)*sat(n.y+0.19);
    c += vec3(1.03,0.301,0.011)*glow(k)*attenuation*sq(sat(r.y))*bell(2.71*(p.x+1.41))*sat(n.y)*glimmer;
    return c;
}

// A ray crosses a bilinear patch as a quadratic. Keep the entering
// root even when a ray starts in the opposite half of a saddle.
float entering(float a, float b, float c) {
    float det = b*b-4.0*a*c;
    if (det<0.0) { return 131.0; }
    float s = sqrt(det);
    if (b<0.0) { return 2.0*c/max(0.000000001,s-b); }
    if (a< -0.000000001) { return (-b-s)/(2.0*a); }
    return 131.0;
}
float road(vec3 eye, vec3 ray, float limit) {
    vec2 freq = vec2(80.0,48.0);
    vec2 vel = ray.xz*freq;
    vec2 advance = step(vec2(0.0),vel);
    vec2 inv = vec2(1.0)/max(vec2(0.0000001),abs(vel));
    float start = eye.y-gradeY(eye.z);
    float rise = ray.y-0.117*ray.z;
    float desc = 0.121*ray.z-rise;
    float d = 0.0;
    if (desc>0.0) {
        d = max(0.0,(start-0.433-0.121*eye.z)/desc);
    } else if (!rigChanged() || start>0.433+0.121*eye.z) {
        return limit;
    }
    // In a side or downhill view a ray can enter from any boundary.
    if (eye.x< -2.4) {
        if (ray.x<=0.0) { return limit; }
        d = max(d,(-2.4-eye.x)/ray.x+0.00001);
    } else if (eye.x>2.3875) {
        if (ray.x>=0.0) { return limit; }
        d = max(d,(2.3875-eye.x)/ray.x+0.00001);
    }
    if (eye.z>31.97916667) {
        if (ray.z>=0.0) { return limit; }
        d = max(d,(31.97916667-eye.z)/ray.z+0.00001);
    }
    if (eye.z<0.0 && rigChanged()) {
        if (ray.z<=0.0) { return limit; }
        d = max(d,-eye.z/ray.z+0.00001);
    }
    for (int j = 0; j<1984; j++) {
        if (d>=limit) { break; }
        vec2 q = (eye.xz+d*ray.xz)*freq+vec2(192.0,0.0);
        vec2 lo = mix(ceil(q)-vec2(1.0),floor(q),advance);
        if (lo.x<0.0 || lo.x>382.0 || lo.y>=1535.0) { break; }
        if (lo.y<0.0) {
            if (ray.z<=0.000001) { break; }
            d = -eye.z/ray.z+0.00001;
            continue;
        }
        ivec2 cell = ivec2(lo);
        vec2 edge = abs((floor(lo/8.0)+advance)*8.0-q)*inv;
        float stepT = min(edge.x,edge.y);
        float y = start+d*rise;
        if (y+min(0.0,rise)*stepT>texelFetch(ceilingTex,cell/8,0).x) {
            d += stepT+0.0000071;
            continue;
        }
        vec4 h = texelFetch(blockTex,cell,0);
        vec2 f = q-lo;
        edge = abs(advance-f)*inv;
        stepT = min(edge.x,edge.y);
        vec2 slope = h.yz-vec2(h.x);
        float twist = h.w-h.z-slope.x;
        float c = y-h.x-dot(slope,f)-twist*f.x*f.y;
        if (c<=0.0) { return d; }
        float b = rise-dot(slope,vel)-twist*dot(f.yx,vel);
        float hit = entering(-twist*vel.x*vel.y,b,c);
        if (hit>=0.0 && hit<=stepT) { return min(limit,d+hit); }
        d += stepT+0.0000071;
    }
    return limit;
}
vec4 originalBed(vec3 p, vec3 ray, float d) {
    vec2 q = clamp(p.xz*vec2(80.0,48.0)+vec2(192.0,0.0),vec2(0.0),vec2(382.999,1534.999));
    ivec2 ij = ivec2(q);
    vec2 f = fract(q);
    vec4 h = texelFetch(blockTex,ij,0);
    float x = mix(h.x-h.y,h.z-h.w,f.y);
    float z = mix(h.x-h.z,h.y-h.w,f.x);
    vec3 normal = normalize(vec3(80.0*x,1.0,48.0*z-0.117));
    vec4 bed = mix(mix(texelFetch(bedTex,ij,0),texelFetch(bedTex,ij+ivec2(1,0),0),f.x),
                   mix(texelFetch(bedTex,ij+ivec2(0,1),0),texelFetch(bedTex,ij+ivec2(1),0),f.x),f.y);
    return vec4(pavingFinish(p,normal,ray,bed),d);
}

// Two unequal bevels turn the wet tread down into the exposed riser.
// The tread has a slight fall for drainage. A full pitch drops 0.1428.
vec2 stairJoint(float row) {
    float lip = 0.284+0.101*(hashCell(ivec2(vec2(row,71.0)))-0.5);
    return vec2(lip,0.035-0.1428*row);
}
float stairTop(float z) {
    float row = floor(-z/0.6);
    float q = -z-0.6*row;
    vec2 joint = stairJoint(row);
    float v = q-joint.x;
    float drop = 0.012*sat((v+0.018)/0.018)+0.106*sat(v/0.013)+0.0116*sat((v-0.013)/0.018);
    return joint.y-0.022*q-drop;
}

// Restrict the walk to the section of ray crossing the stair envelope.
// Solve each successive face directly, even for a perfectly level view.
vec2 lowerAlley(vec3 eye, vec3 ray, float limit) {
    vec2 best = vec2(limit,0.0);
    float nearD = 0.0;
    float farD = limit;
    float h = eye.y-0.238*eye.z;
    float v = ray.y-0.238*ray.z;
    if (abs(v)>0.0000001) {
        vec2 times = (vec2(-0.08,0.15)-vec2(h))/v;
        nearD = max(nearD,min(times.x,times.y));
        farD = min(farD,max(times.x,times.y));
    } else if (h< -0.08 || h>0.15) { return best; }
    if (abs(ray.z)>0.0000001) {
        float gate = (-0.6-eye.z)/ray.z;
        if (ray.z<0.0) { nearD = max(nearD,gate); }
        else { farD = min(farD,gate); }
    } else if (eye.z> -0.6) { return best; }
    if (nearD>farD) { return best; }
    float a = -(eye.z+nearD*ray.z)/0.6;
    float b = -(eye.z+farD*ray.z)/0.6;
    float row = max(1.0,floor(a));
    float stride = -sideOf(ray.z);
    float endRow = max(1.0,floor(b));
    for (int i = 0; i<96; i++) {
        vec2 joint = stairJoint(row);
        vec2 prev = vec2(0.0);
        for (int j = 0; j<5; j++) {
            vec2 corner = vec2(joint.x-0.018,0.0);
            if (j==1) { corner = vec2(joint.x,0.012); }
            if (j==2) { corner = vec2(joint.x+0.013,0.118); }
            if (j==3) { corner = vec2(joint.x+0.031,0.1296); }
            if (j==4) { corner = vec2(0.6,0.1296); }
            float slope = 0.022+(corner.y-prev.y)/(corner.x-prev.x);
            float rate = ray.y-slope*ray.z;
            if (rate< -0.0000001) {
                float q = -eye.z-0.6*row;
                float height = joint.y-0.022*prev.x-prev.y-slope*(q-prev.x);
                float t = (height-eye.y)/rate;
                float u = q-t*ray.z;
                float x = eye.x+t*ray.x;
                if (t>0.0 && t<best.x && u>=prev.x-0.000006 && u<=corner.x+0.000006 && x>= -2.4 && x<=2.3875) {
                    best = vec2(t,slope);
                }
            }
            prev = corner;
        }
        if (best.x<limit || row==endRow) { break; }
        row += stride;
    }
    return best;
}

// Stitch the first landing to each actual edge sample of the fired bed.
// X runs along the rim. Along Z each strip slopes to the first tread.
vec3 alleyLanding(vec3 eye, vec3 ray, float limit) {
    vec3 miss = vec3(limit,0.0,0.0);
    vec2 bound = vec2(0.0,limit);
    for (int k = 0; k<3; k++) {
        vec3 lo = vec3(-2.4,-0.108,-0.6);
        vec3 hi = vec3(2.3875,0.6,0.0);
        if (abs(ray[k])<0.0000001) {
            if (eye[k]<lo[k] || eye[k]>hi[k]) { return miss; }
        } else {
            vec2 times = (vec2(lo[k],hi[k])-vec2(eye[k]))/ray[k];
            bound.x = max(bound.x,min(times.x,times.y));
            bound.y = min(bound.y,max(times.x,times.y));
        }
    }
    if (bound.x>bound.y) { return miss; }
    float t = bound.x;
    float vx = ray.x*80.0;
    float vz = ray.z/0.6;
    float edge = step(0.0,vx);
    float base = -0.1078;
    for (int i = 0; i<384; i++) {
        if (t>bound.y) { break; }
        float q = 192.0+(eye.x+t*ray.x)*80.0;
        float index = clamp(mix(ceil(q)-1.0,floor(q),edge),0.0,382.0);
        vec2 rim = texelFetch(blockTex,ivec2(int(index),0),0).xy;
        float f = q-index;
        float g = 1.0+(eye.z+t*ray.z)/0.6;
        float span = bound.y-t;
        if (abs(vx)>0.0000001) { span = min(span,abs(edge-f)/abs(vx)); }
        float dx = rim.y-rim.x;
        float rise = rim.x-base+dx*f;
        float c = eye.y+t*ray.y-base-rise*g;
        float b = ray.y-rise*vz-dx*vx*g;
        float u = entering(-dx*vx*vz,b,c);
        if (u>= -0.000004 && u<=span+0.000004 && t+u>0.0 && t+u<limit) {
            return vec3(t+u,80.0*dx*(g+u*vz),(rise+u*dx*vx)/0.6);
        }
        t += span+0.000003;
    }
    return miss;
}


// The lanterns are world-space sources. Broken ripples broaden their
// reflections while the fired edges stay matte above the water film.
float pavingLight(vec3 delta, vec3 n, vec3 r, float wet) {
    float radius = dot(delta,delta);
    vec3 axis = delta*inversesqrt(max(radius,0.00001));
    float glint = sat(dot(axis,r));
    float lobe = 0.57*pow(glint,31.0)+1.71*pow(glint,121.0);
    return (0.151*sat(dot(axis,n))+wet*lobe)/(1.11+0.53*radius);
}
vec3 lowerStone(vec3 p, vec3 n, vec3 ray, float distanceToEye) {
    vec4 grit = clayAt(p.xz*1.71);
    vec4 moss = clayAt(vec2(p.x+0.31*p.z,p.z)*0.591);
    vec4 wear = clayAt(vec2(4.71*p.x,3.171*p.z+0.89*p.y));
    float gritY = grit.y-0.5;
    float path = abs(p.x-0.071-0.19*sin(0.83*p.z));
    float verge = smoothstep(1.01,1.83,path+0.27*gritY);
    float row = floor(-p.z/0.6);
    float course = 2.0*row+step(stairJoint(row).x,-p.z-0.6*row);
    float bond = 0.51*course+0.11*hashCell(ivec2(vec2(42.0,course)));
    float tile = p.x*2.73+bond+0.031*gritY;
    float seed = hashCell(ivec2(vec2(floor(tile),course)));
    float xEdge = 0.5-abs(fract(tile)-0.5);
    float zEdge = 0.5-abs(fract(-p.z/0.6+0.013*gritY)-0.5);
    float gap = min(xEdge,1.63*zEdge+0.12*(1.0-n.y));
    float footprint = min(0.11,1.91*distanceToEye*viewTanHalfFov/resolution.y);
    float bevel = smoothstep(-0.011-footprint,0.069+footprint,gap+0.049*(wear.z-0.5));
    float chip = smoothstep(0.69,0.81,0.61*grit.z+0.53*wear.y);
    float ash = smoothstep(0.39,0.771,grit.x+0.57*gritY);
    vec3 clay = mix(vec3(0.119,0.041,0.023),vec3(0.391,0.231,0.133),seed);
    clay = mix(clay,vec3(0.091,0.083,0.079),ash);
    vec3 patina = mix(vec3(0.061,0.041,0.029),vec3(0.171,0.197,0.027),smoothstep(0.419,0.73,moss.x));
    clay = mix(clay,patina,0.91*verge);
    clay *= (0.53+0.91*wear.y)*(0.41+0.89*grit.x+0.39*wear.z)*(0.29+0.71*bevel);
    clay += vec3(0.31,0.31,0.231)*chip*sq(wear.x);
    vec3 g = normalize(n+0.271*(wear.xyz-vec3(0.5)));
    float pool = smoothstep(0.31,0.73,moss.y+0.19*gritY-0.13*wear.w)*(1.0-0.73*verge)*sat(n.y);
    vec3 calm = normalize(vec3(0.117*gritY,1.0,0.079*(grit.x-0.5)-0.022));
    vec3 r = reflect(ray,normalize(mix(g,calm,pool*0.93)));
    float wet = (0.17+0.71*pool+0.37*wear.w)*(0.13+0.87*bevel)*sat(0.191+0.81*n.y);
    float fresnel = sq(sat(1.0+dot(ray,g)));
    float glimmer = smoothstep(0.49,0.77,0.59*grit.y+0.71*wear.z-0.41*wear.w);
    vec3 c = clay*vec3(0.419,0.461,0.537)*(0.27+0.73*sat(g.y));
    c += vec3(0.149,0.181,0.217)*wet*(0.231+0.769*fresnel)*smoothstep(-0.21,0.77,r.y+0.17*glimmer);
    c += vec3(0.157,0.171,0.181)*sq(wear.y)*glimmer*sat(n.y);
    float glowSum = 0.0;
    for (int i = 0; i<9; i++) {
        float depth = 4.8*float(i);
        if (abs(p.z+depth+2.49)>11.9) { continue; }
        float h = 1.94-0.238*(depth+2.49);
        float reach = 1.0-smoothstep(7.0,11.9,abs(p.z+depth+2.49));
        float left = pavingLight(vec3(-1.54,h,-1.13-depth)-p,g,r,wet);
        float right = pavingLight(vec3(1.74,h,-3.44-depth)-p,g,r,wet);
        glowSum += reach*(left+right);
    }
    for (int i = 0; i<2; i++) {
        float z = -6.48-10.0*float(i);
        float h = 2.08+0.238*z;
        float left = pavingLight(vec3(-1.22,h,z)-p,g,r,wet);
        float right = pavingLight(vec3(1.22,h,z)-p,g,r,wet);
        glowSum += 1.43*(left+right);
    }
    c += vec3(2.71,0.531,0.091)*(0.45+0.71*heat)*glowSum*(0.31+0.43*grit.y);
    c *= 0.61+0.61*sq(moss.x)+0.37*wear.y;
    c *= 0.51+0.49*sat(0.27+0.73*n.y);
    c += verge*vec3(0.171,0.197,0.041)*glimmer*sq(wear.y)*sat(n.y+0.19);
    return c;
}


// The retaining edges continue beneath the workshops. The outer ground
// follows the lower street and the shallower grade below the first kiln.
float yardHeight(float z) {
    return 0.117*z+0.121*min(z,0.0)+0.105*max(z-10.0,0.0)-0.31;
}
float alleyWallHeight(vec2 xz) {
    vec2 q = clamp(xz*vec2(80.0,48.0)+vec2(192.0,0.0),vec2(0.0),vec2(382.99997,1534.9999));
    if (xz.y<= -0.6) { return stairTop(xz.y); }
    vec4 h = texelFetch(blockTex,ivec2(q),0);
    vec2 f = fract(q);
    float rim = mix(h.x,h.y,f.x);
    if (xz.y<0.0) { return mix(-0.1078,rim,1.0+xz.y/0.6); }
    return 0.117*xz.y+mix(rim,mix(h.z,h.w,f.x),f.y);
}
vec4 alleyYard(vec3 eye, vec3 ray, vec4 hit) {
    float nearD = hit.w;
    vec3 n = vec3(0.0,1.0,0.0);
    for (int i = 0; i<3; i++) {
        float slope = 0.117;
        float base = -0.31;
        if (i==0) { slope = 0.238; }
        if (i==2) { slope = 0.222; base -= 1.05; }
        float rate = ray.y-slope*ray.z;
        if (rate>= -0.0000001) { continue; }
        float t = (base+slope*eye.z-eye.y)/rate;
        if (t<=0.0 || t>=nearD) { continue; }
        vec3 p = eye+t*ray;
        if (i==0 && p.z>0.00001) { continue; }
        if (i==1 && (p.z< -0.00001 || p.z>10.00001)) { continue; }
        if (i==2 && p.z<9.99999) { continue; }
        if (p.z<=31.97916667 && p.x>= -2.4 && p.x<=2.3875) { continue; }
        nearD = t;
        n = normalize(vec3(0.0,1.0,-slope));
    }
    for (int i = 0; i<3; i++) {
        vec3 face = vec3(-1.0,0.0,0.0);
        float edge = 2.4;
        if (i==1) { face = vec3(1.0,0.0,0.0); edge = 2.3875; }
        if (i==2) { face = vec3(0.0,0.0,1.0); edge = 31.97916667; }
        float rate = dot(face,ray);
        if (rate>= -0.0000001) { continue; }
        float t = (edge-dot(face,eye))/rate;
        if (t<=0.0 || t>=nearD) { continue; }
        vec3 p = eye+ray*t;
        if (i<2 && p.z>31.97916667) { continue; }
        if (i==2 && (p.x< -2.4 || p.x>2.3875)) { continue; }
        if (p.y<yardHeight(p.z) || p.y>alleyWallHeight(p.xz)) { continue; }
        nearD = t;
        n = face;
    }
    if (nearD>=hit.w) { return hit; }
    vec3 p = eye+ray*nearD;
    vec2 st = p.xz;
    if (abs(n.x)>0.5) { st = p.zy; }
    if (n.z>0.5) { st = p.xy; }
    vec4 soil = clayAt(st*0.41);
    vec4 dust = clayAt(st*3.31);
    vec2 stoneCell = st*vec2(1.73,3.91)+0.031*dust.xy;
    stoneCell.x += 0.47*floor(stoneCell.y);
    vec2 gap = abs(fract(stoneCell)-vec2(0.5));
    float bond = 1.0-smoothstep(0.413,0.497,max(gap.x,gap.y));
    vec3 stone = mix(vec3(0.047,0.037,0.031),vec3(0.21,0.14,0.081),hashCell(ivec2(floor(stoneCell))));
    float moss = smoothstep(0.39,0.77,soil.x+0.27*dust.y);
    vec3 c = mix(stone,vec3(0.103,0.123,0.041),moss)*(0.41+0.59*bond);
    c *= (0.21+0.71*dust.y+0.57*soil.z)*(0.51+0.49*sat(n.y));
    c += vec3(0.079,0.093,0.121)*dust.w*sq(soil.y);
    return vec4(c,nearD);
}
vec4 paving(vec3 eye, vec3 ray, vec4 hit) {
    vec4 result = hit;
    float d = road(eye,ray,result.w);
    if (d<result.w) { result = originalBed(eye+ray*d,ray,d); }
    if (!rigChanged()) { return result; }
    vec3 landing = alleyLanding(eye,ray,result.w);
    vec2 tread = lowerAlley(eye,ray,min(result.w,landing.x));
    if (tread.x<min(result.w,landing.x)) {
        vec3 p = eye+tread.x*ray;
        vec3 n = normalize(vec3(0.0,1.0,-tread.y));
        result = vec4(lowerStone(p,n,ray,tread.x),tread.x);
    } else if (landing.x<result.w) {
        vec3 p = eye+landing.x*ray;
        vec3 n = normalize(vec3(-landing.y,1.0,-landing.z));
        vec3 old = originalBed(vec3(p.x,p.y,-p.z),ray,landing.x).rgb;
        vec3 stone = lowerStone(p,n,ray,landing.x);
        result = vec4(mix(old,stone,smoothstep(0.0,0.37,-p.z)),landing.x);
    }
    return alleyYard(eye,ray,result);
}

vec4 firebox(vec3 eye, vec3 ray, vec4 hit) {
    if (ray.x> -0.001) { return hit; }
    float depth = (-1.761-eye.x)/ray.x;
    if (depth>hit.w) { return hit; }
    vec3 p = eye+depth*ray;
    if (p.z>18.1 || p.z< -0.09) { return hit; }
    float rise = p.y-gradeY(p.z);
    if (rise>2.639) {
        vec2 o = vec2(eye.x+2.794,eye.y-gradeY(eye.z)-2.639);
        vec2 v = vec2(ray.x,ray.y-0.117*ray.z);
        float a = dot(v,v);
        float b = dot(o,v);
        float h = b*b-a*(dot(o,o)-1.033*1.033);
        if (h<0.0 || a<0.000001) { return hit; }
        depth = (-b-sqrt(h))/a;
        p = eye+depth*ray;
        if (p.z>18.1 || p.z< -0.09 || depth<=0.0 || depth>=hit.w) { return hit; }
    }
    float k = kilnID(p.z);
    vec3 q = p-mouth(k);
    vec2 radial = vec2(q.z,max(0.0,q.y));
    float r = length(radial);
    if (r>1.493 || q.y< -0.917) {
        float u = max(p.y-gradeY(p.z)-2.639,0.0);
        vec3 n = normalize(vec3(p.x+2.794,u,-0.117*u));
        vec2 uv = vec2(p.z,p.y-gradeY(p.z)-q.x);
        vec3 c = brick(p,n,ray,uv,uv*vec2(2.75,5.71),0.111);
        vec4 stone = clayAt(uv*1.91);
        vec4 fines = clayAt(uv*5.71);
        float weather = smoothstep(0.461,0.671,0.61*stone.x+0.39*fines.y);
        float dapple = smoothstep(0.417,0.793,stone.y+0.317*(fines.z-0.51));
        c *= 0.341+0.731*stone.z+0.411*weather;
        c += vec3(0.317,0.289,0.231)*weather*dapple*sq(fines.z);
        c += vec3(0.167,0.171,0.031)*smoothstep(0.541,0.781,0.71*clayAt(uv*0.61).x+0.27*stone.y)*dapple;
        c += vec3(0.491,0.397,0.321)*stone.w*sq(fines.y);
        c *= 0.71+0.63*dapple;
        return vec4(c,depth);
    }
    vec3 start = mouth(k);
    vec3 ro = eye-start;
    vec3 n = vec3(1.0,0.0,0.0);
    float reach = depth;
    float band = -1.0;
    float enter = depth;
    for (int j = 0; j<5; j++) {
        float layer = float(j);
        float rad = 1.317-0.161*min(layer,3.0);
        float t = (-0.097*layer-ro.x)/ray.x;
        vec3 here = ro+ray*t;
        if (length(vec2(max(here.y,0.0),here.z))>=rad) {
            reach = t;
            n = vec3(1.0,0.0,0.0);
            break;
        }
        float endX = 0.097*(layer+1.0);
        if (j==4) { endX = 1.913; enter = t; }
        reach = (-endX-ro.x)/ray.x;
        vec3 farP = ro+ray*reach;
        if (farP.y< -0.917 || length(vec2(max(farP.y,0.0),farP.z))>rad) {
            float a = dot(ray.yz,ray.yz);
            float b = dot(ro.yz,ray.yz);
            float disc = b*b-a*(dot(ro.yz,ro.yz)-rad*rad);
            float top = (-b+sqrt(max(0.0,disc)))/max(a,0.0000001);
            float side = (sideOf(ray.z)*rad-ro.z)*reciprocal(ray.z);
            float floorT = (-0.917-ro.y)*reciprocal(ray.y);
            if (ray.y<0.0 && floorT>t && floorT<reach) { reach = floorT; n = vec3(0.0,1.0,0.0); }
            if (ro.y+side*ray.y<=0.0 && side>t && side<reach) { reach=side; band = 3.0-min(layer,3.0); n=vec3(0.0,0.0,-1.0); }
            if (ro.y+top*ray.y>0.0 && top>t && top<reach) { reach=top; band = 3.0-min(layer,3.0); n=normalize(vec3(0.0,-ro.yz-top*ray.yz)); }
            break;
        }
    }
    if (reach>hit.w) { return hit; }
    vec3 wall = ro+reach*ray;
    vec3 wp = eye+ray*reach;
    vec2 axis = vec2(wall.z,max(0.0,wall.y));
    float angle = atan(axis.y,sideOf(axis.x)*max(abs(axis.x),0.000001));
    float radius = length(axis);
    vec2 pattern = vec2(angle*6.37,(radius-0.834)*6.21);
    if (wall.y<0.0) { pattern.x = wall.y*6.311; }
    vec2 patina = vec2(wall.z,wall.y);
    if (n.x<0.71) {
        float arc = angle*0.811;
        if (wall.y<0.0) { arc = wall.y; }
        patina = vec2(wall.x,arc);
        if (n.y>0.97 && wall.y<0.0) { patina.y = wall.z; }
        pattern = patina*vec2(3.911,6.371);
    }
    vec3 c = brick(wp,n,ray,patina,pattern,0.09);
    vec2 grid = pattern+vec2(0.491*floor(pattern.y),0.0);
    vec2 joint = abs(fract(grid)-vec2(0.5));
    vec4 wear = clayAt(1.61*patina);
    float recess = smoothstep(0.373,0.467,max(joint.x,joint.y)+0.51*(wear.x-0.47));
    float ash = smoothstep(0.47,0.81,0.511*wear.y+0.271*wear.x+0.221*wear.z);
    float nearFire = smoothstep(0.271,0.691,-wall.x);
    float face = sat(0.49-0.43*n.z+0.37*n.y);
    float breakage = sat(1.0-0.81*recess+0.14*wear.w);
    float brickLight = hashCell(ivec2(floor(grid)));
    float score = bell(31.71*(joint.y-0.461))*wear.w;
    float state = 0.431+0.411*brickLight+0.319*wear.x;
    float spore = smoothstep(0.711,0.831,0.37*wear.z+0.47*wear.y+0.19*wear.w);
    float rim = smoothstep(0.66,1.0,breakage)*bell(23.71*(radius-1.311));
    c *= (0.29+0.29*nearFire)*(0.31+0.91*wear.z)*breakage;
    c += vec3(0.157,0.129,0.091)*ash*breakage;
    float light = glow(k)*nearFire*face*(0.31+0.691*breakage)*(0.039+0.91*wear.y)*(0.39+0.91*wear.z);
    float spall = smoothstep(0.19,0.83,wear.x+0.47*(wear.y-0.5)+0.27*(wear.z-0.5));
    light *= 0.11+1.531*spall;
    c += vec3(1.357,0.211,0.021)*light*(0.19+0.89*wear.z)*sat(0.67-0.75*wall.y);
    c += vec3(0.21,0.091,0.021)*glow(k)*sq(sat(1.23-radius))*breakage;
    c += flameTint()*(0.017+0.097*sat(-wall.x))*glow(k)*sat(1.19-0.71*radius);
    c *= 0.63+0.71*wear.z;
    c += vec3(0.091,0.073,0.051)*smoothstep(0.391,0.83,ash+0.19*wear.z)*spall;
    c *= state*(0.419+0.891*sq(sat(wear.x+0.113)));
    c += vec3(0.371,0.29,0.231)*spore;
    c += vec3(0.21,0.083,0.037)*(rim+0.417*score)*brickLight;
    c += vec3(0.179,0.041,0.007)*sat(1.0+wall.x)*glow(k)*nearFire;
    float front = sat(1.0+wall.x*2.37);
    vec4 salt = clayAt((patina+0.437*patina.yx)*2.071);
    float crust = smoothstep(0.37,0.831,0.67*salt.y+0.39*wear.y);
    float broken = sat(0.11+0.37*breakage+0.73*crust);
    c += vec3(0.119,0.097,0.083)*sq(salt.z)*broken*front;
    c += vec3(0.151,0.087,0.041)*glow(k)*crust*sat(1.93-radius)*face;
    c += vec3(0.51,0.41,0.31)*wear.w*sq(salt.y)*front;
    c += vec3(0.319,0.061,0.003)*glow(k)*broken*sat(wear.z+0.43*salt.y)*sat(-1.93*wall.x)*sat(1.537-radius);
    c *= 0.777+0.633*crust;
    float edge = clamp((radius-0.834)/0.161,0.0,3.999);
    // A reveal lies on an integral brick course. Reconstructing the
    // radius after an oblique hit can round to either adjacent course.
    // Preserve the original wide shot. The portrait lens and the free
    // camera bring the reveals close enough to see this instability.
    if (band>=0.0 && (rigChanged() || resolution.x<1.41*resolution.y)) { edge = band; }
    float proud = smoothstep(0.17,0.491,fract(edge)+0.091*(wear.x-0.5));
    float cavity = 1.0-smoothstep(0.017,0.171,fract(edge)+0.131*(wear.y-0.511));
    float soot = smoothstep(0.371,0.891,wear.x+0.311*(salt.z-0.411));
    float tip = bell(9.71*(fract(edge)-0.871+0.31*(salt.y-0.47)));
    float inset = sat(1.0+2.21*wall.x)*sat(n.x);
    float occ = mix(0.77,0.397+0.47*proud+0.11*soot,inset);
    float fine = smoothstep(0.273,0.819,0.37*wear.x+0.41*salt.y+0.31*wear.z);
    float lost = smoothstep(0.079,0.193,abs(fract(pattern.x+0.051*salt.y)-0.5));
    c *= mix(1.11,0.731+0.39*fine,lost);
    c += vec3(0.261,0.119,0.039)*sat(0.53-0.51*n.y)*spall*sq(1.0-recess)*glow(k);
    c *= occ*(0.41+0.59*breakage)*(1.0-0.53*cavity*front);
    c += vec3(0.207,0.119,0.071)*tip*inset*broken;
    c += vec3(0.371,0.067,0.007)*glow(k)*nearFire*(0.27+0.83*wear.z)*sat(1.27-radius);
    if (wall.x< -0.381) {
        return hearth(ro,ray,max(enter,depth-0.31/ray.x),reach,c,k);
    }
    return vec4(c,reach);
}

vec3 chimney(float id) {
    float z = 12.291+5.17*id;
    return vec3(-2.379+0.191*id,5.631+0.117*z-0.217*id,z);
}
// Integrate the smoke in world space, front to back within each
// column. Each chimney or vent is clipped by the nearest solid.
vec3 ash(vec3 eye, vec3 ray, vec3 bg, float stopT) {
    if (abs(ray.z)<0.000001 || ray.y<0.043 || ray.x>0.41) { return bg; }
    vec3 color = bg;
    float t = turnTime();
    for (int i = 0; i<5; i++) {
        float k = float(i);
        vec3 origin = chimney(1.0-k);
        float width = 0.29;
        if (i>=2) {
            float z = 11.741-3.371*(k-2.0);
            origin = vec3(-1.781,gradeY(z)+2.577,z);
            width = 0.117;
        }
        float middle = (origin.z-eye.z)/ray.z;
        float rise = eye.y+ray.y*middle-origin.y;
        if (middle< -2.61 || rise< -1.37 || middle>stopT+2.61) { continue; }
        float spread = width+max(0.0,rise)*0.431;
        float off = eye.x+ray.x*middle-origin.x-0.637*rise;
        if (abs(off)>4.91*spread+1.31) { continue; }
        vec3 sum = vec3(0.0);
        float tr = 1.0;
        float path = min(2.61,2.73*spread+0.47);
        float stride = path*0.125;
        for (int j = 0; j<16; j++) {
            float d = middle-path+stride*(float(j)+0.5);
            if (d>stopT+stride) { break; }
            vec3 p = eye+ray*d-origin;
            float h = max(0.0,p.y);
            float f = 0.31*sin(2.0*t-1.311*h+k)+0.231*cos(3.0*t+3.31*h+k);
            vec2 crosswind = p.xz-vec2(0.41+f,0.217)*h;
            float r = width+0.377*h;
            float radial = length(crosswind)/r;
            if (radial>2.47) { continue; }
            vec2 st = vec2(crosswind.x+0.397*p.z+k*1.071,0.517*h+0.291*crosswind.y-9.0*fract(time));
            vec4 curls = clayAt(0.67*crosswind+vec2(0.49*h,0.437*h-9.0*fract(time)));
            st += 0.61*(curls.xy-vec2(0.5));
            vec4 wind = clayAt(st);
            vec4 eddy = clayAt(vec2(crosswind.y,0.0)+2.0*st+0.43*(wind.yx-vec2(0.5)));
            float mist = smoothstep(0.51,0.761,0.57*wind.x+0.37*eddy.x+0.137*eddy.y+0.37*curls.x-0.19*radial);
            float envelope = (1.0-smoothstep(0.0,2.391,radial))*smoothstep(-0.07,0.117,p.y);
            float plume = mist*envelope*(1.0-smoothstep(0.37,3.61,h));
            float a = 1.0-exp(-2.371*stride*plume*smoothstep(-stride,0.0,stopT-d));
            vec3 light = mix(vec3(0.119,0.091,0.093),vec3(1.731,1.531,1.391),sat(1.171*eddy.x+0.19*h-0.21*wind.x));
            if (i>=2) { a *= 0.397*heat; light *= vec3(1.0,0.941,0.891); }
            sum += tr*a*light;
            tr *= 1.0-a;
        }
        color = tr*color+sum;
    }
    return color;
}
vec3 workshopWall(vec3 q, vec3 st, vec4 m) {
    vec2 local = vec2(q.x + q.z, q.y);
    float planks = 0.65 + 0.35 * sin(local.y * 28.0 + 1.4 * m.x);
    vec2 cell = fract(local * vec2(0.54, 0.72) + vec2(0.5));
    vec2 panel = abs(cell - vec2(0.5));
    float beam = smoothstep(0.42, 0.475, max(panel.x, panel.y));
    float shojiBox = 1.0 - smoothstep(0.26, 0.30, max(panel.x, panel.y));
    vec2 lattice = abs(fract(local * vec2(7.5, 5.2)) - vec2(0.5));
    float paper = shojiBox * (1.0 - smoothstep(0.32, 0.42, max(lattice.x, lattice.y)));
    // Charred dark-cedar siding & warm cream plaster gable panels with lantern-lit shoji panes.
    vec3 timber = vec3(0.075, 0.052, 0.038) * planks * (0.65 + 0.65 * m.x);
    vec3 plaster = vec3(0.54, 0.47, 0.38) * (0.62 + 0.45 * m.y);
    vec3 wall = mix(timber, plaster, smoothstep(-0.12, 0.36, st.y) * 0.78);
    wall = mix(wall, vec3(0.042, 0.028, 0.022), max(beam, shojiBox));
    wall += vec3(0.92, 0.56, 0.22) * paper * (0.45 + 0.55 * heat);
    return wall;
}

vec3 horizon(vec2 p) {
    vec2 q = clamp(p*vec2(1280.0,384.0)-vec2(0.5),vec2(0.0),vec2(1278.999,382.999));
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(hillsTex,i,0),texelFetch(hillsTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(hillsTex,i+ivec2(0,1),0),texelFetch(hillsTex,i+ivec2(1,1),0),f.x),f.y).rgb;
}

float panorama(vec3 eye) {
    float shift = 0.17*length(eye-shotEye());
    float angle = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.027,0.55,angle+shift+0.37*roll+0.49*abs(rigFov()-1.0));
}

vec3 skyline(vec3 eye, vec3 ray) {
    vec2 film = (ray.xy/max(0.001,ray.z)+vec2(1.313,0.0))/vec2(2.19,0.911);
    float blend = panorama(eye);
    if (blend<=0.0) { return horizon(film); }

    float t = turnTime();
    float elev = ray.y;
    vec3 sunDir = normalize(vec3(0.32, 0.56, 0.76));
    float sunAlign = sat(dot(ray, sunDir));

    // Full-dome autumn overcast sky tuned for expose() contrast (isotropic zenith, zero pole pinch).
    vec2 dome = ray.xz / (max(elev, 0.0) + 0.38);
    vec2 domeRot = vec2(0.8 * dome.x - 0.6 * dome.y, 0.6 * dome.x + 0.8 * dome.y);
    float c1 = noise2(dome * 1.15 + vec2(0.11 * sin(t), 0.08 * cos(t)));
    float c2 = noise2(domeRot * 2.55 + vec2(-0.07 * cos(t), 0.09 * sin(t)));
    float c3 = clayAt(domeRot * 0.82 + vec2(0.05 * sin(t), -0.04 * cos(t))).x;
    float c4 = noise2(dome * 4.8 - vec2(0.06 * cos(t), 0.05 * sin(t)));
    float cloudField = sat(0.44 * c1 + 0.28 * c2 + 0.16 * c3 + 0.12 * c4);
    float cloudCover = smoothstep(0.28, 0.74, cloudField);
    float cloudRim = smoothstep(0.50, 0.84, cloudField);
    float domeFade = smoothstep(0.04, 0.34, elev);

    vec3 skyLow = vec3(0.98, 1.16, 1.36);
    vec3 skyZen = vec3(0.16, 0.28, 0.50);
    vec3 col = mix(skyLow, skyZen, smoothstep(0.05, 0.78, elev));
    vec3 cloudShade = vec3(0.28, 0.35, 0.47);
    vec3 cloudMid = vec3(0.76, 0.84, 0.96);
    vec3 cloudLit = vec3(1.22, 1.28, 1.36);
    vec3 cloudCol = mix(cloudShade, cloudMid, cloudCover);
    cloudCol = mix(cloudCol, cloudLit, cloudRim * (0.55 + 0.45 * sunAlign));
    col = mix(col, cloudCol, (0.28 + 0.62 * smoothstep(0.24, 0.78, cloudField)) * domeFade);
    col += vec3(0.38, 0.34, 0.26) * sq(sunAlign) * smoothstep(-0.04, 0.46, elev) * (0.42 + 0.58 * cloudRim);

    // 360-degree layered misty Japanese cedar/pine mountain ridges (seam-free S^1 dirXZ).
    float horizLen = sqrt(max(0.0001, dot(ray.xz, ray.xz)));
    vec2 dirXZ = ray.xz / horizLen;
    float ridgeMask = smoothstep(-0.24, -0.04, elev) * (1.0 - smoothstep(0.44, 0.68, elev));
    float slopeBias = 0.068 * dirXZ.y;

    if (ridgeMask > 0.001) {
        for (int i = 0; i < 5; i++) {
            float k = float(i);
            vec2 par = eye.xz * (0.0035 * (k + 1.0));
            float broad = noise2(dirXZ * (2.4 + 0.82 * k) + vec2(k * 7.3, -k * 5.1) + par);
            float crag = noise2(dirXZ * (6.8 + 1.55 * k) + vec2(-k * 11.2, k * 6.7) + par * 1.4);
            float pineA = noise2(dirXZ * (32.0 + 10.0 * k) + vec2(19.3 * k, -13.7 * k));
            float pineB = noise2(dirXZ * (72.0 + 18.0 * k) + vec2(-23.1 * k, 31.4 * k));
            float canopy = (0.013 + 0.0045 * k) * smoothstep(0.26, 0.84, 0.58 * pineA + 0.42 * pineB);

            float baseH = 0.255 - 0.044 * k + slopeBias * (1.0 - 0.10 * k);
            float ridgeH = baseH + (0.115 - 0.011 * k) * (broad - 0.44) + 0.032 * (crag - 0.5) + canopy;
            float below = 1.0 - smoothstep(-0.004, 0.004, elev - ridgeH);

            vec4 foli = clayAt(dirXZ * (2.8 + 1.4 * k) + vec2(elev * 6.5 + 0.09 * sin(t), k * 2.41 + 0.07 * cos(t)));
            float depthFrac = k * 0.25;
            vec3 farMistCol = vec3(0.68, 0.75, 0.85);
            vec3 pineCol = vec3(0.092, 0.168, 0.132) * (0.68 + 0.62 * foli.y);
            float autumnPatch = smoothstep(0.62, 0.86, foli.x * 0.55 + pineA * 0.45) * smoothstep(1.2, 3.8, k);
            pineCol = mix(pineCol, vec3(0.30, 0.105, 0.042), autumnPatch * 0.48);
            vec3 ridgeCol = mix(farMistCol, pineCol, 0.24 + 0.66 * depthFrac);
            ridgeCol += vec3(0.11, 0.14, 0.18) * smoothstep(0.0, 0.16, ridgeH - elev) * (1.0 - 0.55 * depthFrac);

            col = mix(col, ridgeCol, below * ridgeMask);

            // Drifting valley mist nestled along the base of each ridge.
            float hAbove = elev - ridgeH;
            float mistRibbon = smoothstep(0.36, 0.78, foli.x - hAbove * 3.4 - 0.12) * smoothstep(-0.16, 0.04, hAbove);
            mistRibbon *= (1.0 - smoothstep(0.02, 0.18, hAbove));
            col += vec3(0.135, 0.165, 0.215) * mistRibbon * (0.55 + 0.45 * (1.0 - depthFrac)) * ridgeMask;
        }
    }

    // Grounded misty cedar-and-maple valley hillside below the horizon (nadir-safe).
    float groundMask = 1.0 - smoothstep(-0.14, 0.03, elev);
    if (groundMask > 0.001) {
        float hillDrop = max(eye.y - gradeY(eye.z) + 3.2, 2.4);
        float groundDist = clamp(hillDrop / max(0.055, -elev + 0.035), 4.0, 92.0);
        vec2 gPos = eye.xz + ray.xz * groundDist;
        vec4 gBroad = clayAt(gPos * 0.14 + vec2(1.7, -2.3));
        vec4 gFine = clayAt(gPos * 0.44 + vec2(-3.1, 4.2));
        float gCanopy = noise2(gPos * 1.15);
        float gCrowns = noise2(gPos * 2.6 + vec2(4.3, -1.7));
        float terrace = smoothstep(0.34, 0.74, noise2(gPos * vec2(0.19, 0.31)));

        vec3 cedarDark = vec3(0.042, 0.082, 0.062);
        vec3 cedarMoss = vec3(0.118, 0.172, 0.096);
        vec3 slopeCol = mix(cedarDark, cedarMoss, sat(0.36 * gBroad.y + 0.34 * gFine.z + 0.18 * gCanopy + 0.12 * gCrowns));
        slopeCol *= 0.76 + 0.46 * smoothstep(0.22, 0.80, gCrowns);
        slopeCol = mix(slopeCol, vec3(0.085, 0.082, 0.074), terrace * 0.28);

        float maple = smoothstep(0.64, 0.86, gBroad.x) * smoothstep(0.40, 0.78, gCanopy);
        slopeCol = mix(slopeCol, vec3(0.30, 0.082, 0.028), maple * 0.76);

        float villageGlow = exp(-sq(gPos.x * 0.13) - sq((gPos.y - 6.0) * 0.065));
        slopeCol += vec3(0.19, 0.072, 0.020) * (0.42 + 0.58 * heat) * villageGlow;

        float distMist = 1.0 - exp(-max(0.0, groundDist - 7.0) * 0.024);
        float valleyFog = sat(distMist * (0.64 + 0.36 * gBroad.w));
        vec3 groundFinal = mix(slopeCol, vec3(0.46, 0.54, 0.64), valleyFog * 0.82);
        col = mix(col, groundFinal, groundMask);
    }

    if (blend>=1.0) { return col; }
    return mix(horizon(film),col,blend);
}

vec4 buildings(vec3 eye, vec3 ray) {
    vec3 hit = trace(eye,ray,47.0);
    if (hit.y<0.0) {
        return vec4(skyline(eye,ray),hit.x);
    }
    vec3 p = eye+hit.x*ray;

    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex,ivec2(0,i),0);
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    vec3 rel = p-origin.xyz;
    vec3 q = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    vec3 size = vec3(u.w,v.w,w.w);
    vec3 st = q/size;
    float key = origin.w;

    vec3 edge = size-abs(q);
    vec3 normal = u.xyz*sideOf(q.x);
    if (edge.y < edge.x) { normal = v.xyz*sideOf(q.y); }
    if (edge.z < min(edge.x,edge.y)) { normal = w.xyz*sideOf(q.z); }

    vec2 tex = q.xy;
    if (edge.x<min(edge.y,edge.z)) { tex = q.zy; }
    if (edge.y<min(edge.z,edge.x)) { tex = q.xz; }
    if (key==5.0) {
        vec4 stain = clayAt(tex*1.73);
        vec4 moss = clayAt(tex.yx*4.71);
        vec3 mortar = brick(p,normal,ray,tex,tex*vec2(3.27,6.71),0.11);
        vec3 green = vec3(0.191,0.207,0.039)*sq(stain.x)*(0.31+0.91*moss.z);
        float chips = smoothstep(0.471,0.791,0.611*moss.x+0.471*stain.z);
        float top = sat(normal.y+0.471*chips+0.29*moss.w);
        float corner = min(max(edge.x,edge.y),min(max(edge.y,edge.z),max(edge.z,edge.x)));
        mortar *= 0.371+0.831*stain.z;
        mortar += green*chips+vec3(0.51,0.29,0.111)*chips*top*stain.w;
        mortar += vec3(0.271,0.193,0.137)*(1.0-smoothstep(0.0,0.017,corner))*sq(stain.y);
        float z = mouth(kilnID(p.z)).z;
        float facing = sat(normal.y+0.33*normal.x);
        float depth = abs(p.y-gradeY(z)-0.19);
        float edgeT = smoothstep(0.51,0.91,stain.y+0.21*moss.w);
        mortar += vec3(0.23,0.197,0.171)*edgeT*sq(moss.z);
        float direct = glow(kilnID(p.z))*exp(-abs(p.z-z)*1.31-3.71*depth);
        mortar += vec3(1.617,0.437,0.091)*direct*(0.061+0.931*facing)*stain.z;
        mortar *= 0.491+0.71*stain.y;
        vec4 fleck = clayAt(vec2(p.z+p.x,p.y-p.z*0.19)*4.71);
        float raised = smoothstep(0.37,0.691,stain.x+0.29*(fleck.z-0.47));
        mortar += vec3(0.341,0.261,0.137)*sq(moss.y)*raised*(0.31+0.57*facing);
        mortar += vec3(1.711,0.47,0.079)*direct*(0.31+0.93*top)*sq(fleck.z);
        mortar += vec3(0.31,0.279,0.227)*fleck.w*moss.y;
        float joint = abs(fract(p.z*3.271-0.47+0.171*moss.x)-0.5);
        float cavity = smoothstep(0.427,0.501,joint+0.097*(stain.y-0.23))*sat(normal.x+normal.y);
        mortar *= (1.0-0.811*cavity)*(0.49+0.81*fleck.z+0.571*stain.x);
        mortar += vec3(0.931,0.391,0.137)*sq(raised)*direct*pow(sat(0.119+normal.y),3.0);
        return vec4(mortar,hit.x);
    }
    if (key==3.0) {
        vec3 stone = brick(p,normal,ray,tex,tex*vec2(3.911,7.91),0.0);
        if (i==7) {
            vec4 glazeDust = clayAt(tex*1.319);
            stone *= 0.61+0.97*glazeDust.x;
            stone += vec3(0.271,0.191,0.119)*sq(glazeDust.y)*sat(normal.y+0.231);
            float foot = min(length(p.xz-vec2(1.469,1.511))-0.237,length(p.xz-vec2(1.373,2.261))-0.237);
            foot = min(foot,min(length(p.xz-vec2(1.433,3.047))-0.29,length(p.xz-vec2(0.996,2.661))-0.069));
            stone *= 0.37+0.63*smoothstep(0.0,0.153,foot);
        }
        if (i>=48 && i<56) {
            vec2 unit = vec2(tex.x*4.0,tex.y*11.11);
            unit.x += 0.5*floor(unit.y);
            vec2 groove = abs(fract(unit)-vec2(0.5));
            float edgeLight = smoothstep(0.391,0.493,groove.y);
            vec4 speck = clayAt(tex*1.117);
            stone *= 0.191+1.131*speck.z;
            stone += vec3(0.241,0.171,0.117)*(edgeLight+speck.w)*sat(0.31+normal.x);
            stone *= 0.63+1.57*sat(normal.x);
        }
        return vec4(stone,hit.x);
    }
    vec4 m = clayAt(tex*vec2(1.631,0.31));
    vec3 c = vec3(0.091,0.037,0.017)*(0.31+1.91*m.x)*(0.41+0.71*m.y);
    if (key==4.0) { c = workshopWall(q,st,m); }
    if (key==2.0) {
        float ridge = sin(51.117*tex.x);
        c = vec3(0.091,0.081,0.071)*(0.51+0.41*ridge);
        normal = normalize(normal+u.xyz*ridge*0.619);
    }
    vec4 knots = clayAt(tex*vec2(6.71,1.37));
    if (key==1.0) {
        float grain = 0.43+0.59*cos(tex.x*111.71+11.11*m.x+3.33*knots.x);
        c *= 0.81+0.47*grain+0.71*knots.y;
        c += vec3(0.231,0.179,0.11)*smoothstep(0.49,0.79,0.39*m.y+0.47*knots.y+0.21*knots.w);
        float trim = smoothstep(0.93,0.997,max(max(abs(st.y*st.z),abs(st.x*st.z)),abs(st.x*st.y)));
        c += vec3(0.173,0.097,0.041)*trim;
    }
    c = flameLight(p,normal,ray,c,0.13)*(1.211+0.41*knots.z);
    if (key==2.0) {
        float crisp = bell((fract(3.17*tex.y)-0.091)*11.31);
        c += vec3(0.491,0.53,0.63)*sat(0.17+normal.y)*(crisp+sq(knots.y))*knots.x;
        c += vec3(0.211,0.191,0.163)*knots.y*smoothstep(0.951,0.999,abs(st.z));
    }
    if (key==4.0) { c += vec3(0.61,0.471,0.313)*sq(sat(st.y))*m.x; }
    if (key==1.0) { c += vec3(0.37,0.23,0.119)*sq(knots.z)*knots.y*sat(0.411+0.511*normal.y-0.31*normal.x); }
    return vec4(c,hit.x);
}

// Timber workshops step down the bluff. Each uses a local frame with +x
// pointing into the building and +z uphill. Hits store distance, surface and axis.
vec3 wareBox(vec3 best, vec3 o, vec3 inv, vec3 radius, float kind) {
    vec3 mid = -o*inv;
    vec3 span = radius*abs(inv);
    vec3 lo = mid-span;
    vec3 hi = mid+span;
    float enter = max(lo.x,max(lo.y,lo.z));
    if (enter<=0.0001 || enter>=min(best.x,min(hi.x,min(hi.y,hi.z)))) { return best; }
    float axis = -sideOf(inv.x);
    if (lo.y>lo.x) { axis = -2.0*sideOf(inv.y); }
    if (lo.z>max(lo.x,lo.y)) { axis = -3.0*sideOf(inv.z); }
    return vec3(enter,kind,axis);
}

vec3 wareLamp(vec3 best, vec3 o, vec3 d) {
    vec3 scale = vec3(6.1,3.41,6.1);
    vec3 q = o*scale;
    vec3 v = d*scale;
    float inv = 1.0/dot(v,v);
    float center = -dot(q,v)*inv;
    vec3 nearest = q+center*v;
    float h = 1.0-dot(nearest,nearest);
    if (h<=0.0) { return best; }
    float t = center-sqrt(h*inv);
    if (t>0.0001 && t<best.x) { return vec3(t,7.0,0.0); }
    return best;
}

// Cut a barrel-vaulted fire chamber back into the brickwork. The visible
// returns of the arch obscure the coals when viewed at a grazing angle.
vec3 wareKiln(vec3 best, vec3 o, vec3 d, vec3 inv) {
    vec3 outer = wareBox(best,o+vec3(0.15,0.0,0.0),inv,vec3(0.165,0.826,0.774),8.0);
    if (outer.x>=best.x || outer.z != -1.0) { return outer; }
    vec3 q = o+outer.x*d;
    if (q.y < -0.49 || sq(q.z)+sq(max(q.y,0.0))>=sq(0.517)) { return outer; }
    float back = -0.014*inv.x-o.x*inv.x;
    float jamb = (0.517*sideOf(d.z)-o.z)*inv.z;
    if (d.y<0.0) { jamb = min(jamb,(-0.49-o.y)*inv.y); }
    float a = dot(d.yz,d.yz);
    float b = dot(q.yz,d.yz);
    float discr = b*b-a*(dot(q.yz,q.yz)-sq(0.517));
    if (discr>0.0 && a>0.0000001) {
        float ceilingT = outer.x+(-b+sqrt(discr))/a;
        if (o.y+ceilingT*d.y>0.0) { jamb = min(jamb,ceilingT); }
    }
    if (jamb<min(best.x,back)) { return vec3(jamb,10.0,0.0); }
    if (back<best.x) { return vec3(back,9.0,-1.0); }
    return best;
}

vec3 wareHouse(vec3 o, vec3 d, vec3 inv, float limit, float side, float ridge, float pitch, float lip, float seed) {
    vec3 best = vec3(limit,0.0,0.0);
    vec3 shell = wareBox(best,o-vec3(2.171,0.5*ridge,0.0),inv,vec3(2.171,0.5*ridge,2.211),1.0);
    vec3 point = o+shell.x*d;
    if (point.y<=ridge-pitch*abs(point.z)) { best = shell; }
    best = wareBox(best,o-vec3(2.141,-0.43,0.0),inv,vec3(2.227,1.01,2.253),2.0);

    // Shear the ray instead of sampling the sloping tiles.
    for (int i = 0; i<2; i++) {
        float wing = 2.0*float(i)-1.0;
        float slope = wing*pitch;
        vec3 q = vec3(o.x-2.21+0.5*lip,o.y+slope*o.z-ridge,o.z-wing*1.188);
        vec3 v = vec3(inv.x,reciprocal(d.y+slope*d.z),inv.z);
        best = wareBox(best,q,v,vec3(2.21+0.5*lip,0.091,1.189),3.0);
    }
    best = wareBox(best,o-vec3(2.21-0.5*lip,ridge+0.103,0.0),inv,vec3(2.26+0.5*lip,0.111,0.128),4.0);

    float oven = 1.191*side;
    bool fired = seed<0.43;
    if (fired) {
        float crown = ridge+0.911+1.07*seed;
        vec3 flue = o-vec3(1.143,crown,oven);
        best = wareBox(best,flue+vec3(0.0,1.139,0.0),inv,vec3(0.276,1.139,0.276),2.0);
        best = wareBox(best,flue,inv,vec3(0.347,0.103,0.347),12.0);
    }

    float front = (-0.711-o.x)*inv.x;
    float rear = (0.147-o.x)*inv.x;
    if (min(front,rear)>best.x || max(front,rear)<=0.0) { return best; }
    float eave = ridge-2.211*pitch;
    float reach = lip+0.044;
    vec3 soffit = vec3(o.x+0.5*reach,o.y-0.29*o.x-2.621,o.z);
    vec3 below = vec3(inv.x,reciprocal(d.y-0.29*d.x),inv.z);
    best = wareBox(best,soffit,below,vec3(0.5*reach+0.017,0.072,2.187),6.0);
    best = wareBox(best,o-vec3(-0.054,eave-0.08,0.0),inv,vec3(0.08,0.107,2.227),5.0);
    best = wareBox(best,o-vec3(-0.051,2.451,0.0),inv,vec3(0.076,0.106,2.218),5.0);
    best = wareBox(best,o-vec3(-0.072,0.61,0.0),inv,vec3(0.092,0.085,2.217),5.0);
    for (int i = 0; i<4; i++) {
        float post = 1.417*(float(i)-1.5);
        float cap = 0.5*(ridge-abs(post)*pitch);
        best = wareBox(best,o-vec3(-0.029,cap,post),inv,vec3(0.079,cap,0.075),5.0);
    }

    float lampZ = 1.36;
    if (side>0.0) { lampZ = -0.95; }
    vec3 lamp = o-vec3(-0.46,1.94,lampZ);
    best = wareBox(best,lamp-vec3(0.203,0.446,0.0),inv,vec3(0.289,0.039,0.041),5.0);
    best = wareBox(best,lamp-vec3(0.0,0.339,0.0),inv,vec3(0.014,0.131,0.014),5.0);
    best = wareLamp(best,lamp,d);
    if (fired) {
        vec3 portal = o-vec3(0.0,1.193,oven);
        best = wareKiln(best,portal,d,inv);
        best = wareBox(best,portal-vec3(-0.219,-0.583,0.0),inv,vec3(0.234,0.068,0.817),2.0);
    } else {
        // The indigo split curtain hangs in front of the paper doors.
        for (int i = 0; i<3; i++) {
            float fold = float(i)-1.0;
            vec3 drop = vec3(-0.143-0.016*fold,1.943,0.427*fold);
            best = wareBox(best,o-drop,inv,vec3(0.015,0.439+0.017*fold,0.206),11.0);
        }
    }
    return best;
}

// A paper screen sits behind the posts. Blur its fine lattice as the
// projected period falls below the pixel footprint.
vec3 wareScreen(vec2 uv, vec3 wall, vec4 stain, float seed, float width) {
    float pane = floor(uv.x+0.5);
    vec2 a = vec2(fract(uv.x+0.5)-0.5,uv.y);
    float distanceToFrame = max(abs(a.x)-0.396,abs(a.y)-0.436);
    float opening = 1.0-smoothstep(-0.009-width,0.009+width,distanceToFrame);
    vec2 thin = abs(fract(a*vec2(10.0,6.0)+vec2(0.5))-vec2(0.5));
    float lattice = smoothstep(0.041,0.131,min(thin.x,thin.y));
    lattice = mix(lattice,0.68,smoothstep(0.014,0.061,width));
    float lamp = hashCell(ivec2(vec2(pane+8.0,17.0+floor(seed*251.0))));
    float paper = (0.47+0.71*lamp)*(0.37+0.67*heat)*(0.67+0.43*stain.x);
    paper *= 1.0-0.73*smoothstep(0.29,0.78,abs(a.x-0.14)+abs(a.y+0.19));
    float rim = 1.0-smoothstep(0.013,0.073+width,abs(distanceToFrame));
    vec3 frameWood = mix(wall,vec3(0.021,0.013,0.009),rim);
    vec3 lit = vec3(0.029,0.016,0.009)+vec3(0.749,0.359,0.111)*lattice*paper;
    return mix(frameWood,lit,opening);
}

vec3 wareShade(vec3 p, vec3 ray, vec3 q, vec3 found, float side, float ridge, float pitch, float seed) {
    float kind = found.y;
    float axis = found.z;
    vec3 n = vec3(side*sideOf(axis),0.0,0.0);
    if (abs(axis)==2.0) { n = vec3(0.0,sideOf(axis),0.0); }
    if (abs(axis)==3.0) { n = vec3(0.0,0.0,sideOf(axis)); }
    vec2 uv = q.zy;
    if (abs(axis)==3.0) { uv = q.xy; }
    if (abs(axis)==2.0) { uv = q.zx; }
    float lampZ = 1.36;
    if (side>0.0) { lampZ = -0.95; }
    vec3 lamp = vec3(-0.46,1.94,lampZ)-q;
    vec3 furnace = vec3(-0.341,1.193,1.191*side)-q;
    float flare = 0.45+0.71*heat;
    flare *= 1.0+0.057*sin(4.0*turnTime()+17.0*seed);
    float width = found.x*rigFov()/max(1.0,min(resolution.y,resolution.x*1.397));
    float footprint = min(0.311,width/max(0.117,abs(dot(ray,n))));
    vec4 stain = clayAt(uv+vec2(3.7*seed,1.43));
    vec4 pores = clayAt(uv*vec2(4.91,2.33));
    if (kind==7.0) {
        vec3 rel = -lamp*vec3(6.1,3.41,6.1);
        float ribs = 0.5+0.5*cos(59.0*rel.y);
        float paperLight = (0.51+0.49*sat(1.0-rel.y*rel.y))*(0.71+0.41*pores.y);
        paperLight *= 1.0-0.43*ribs*(1.0-smoothstep(0.009,0.041,width));
        float collar = smoothstep(0.817,0.85,abs(rel.y));
        vec3 glowPaper = mix(vec3(2.71,0.531,0.091),vec3(2.87,1.23,0.317),step(0.69,seed));
        return mix(glowPaper*paperLight*flare,vec3(0.067,0.041,0.024),collar);
    }
    if (kind==9.0 || kind==10.0) {
        vec2 coals = vec2(-furnace.z,0.49-furnace.y);
        vec4 fire = flameAt(vec2(1.49,1.81)*coals);
        float intensity = (0.57+heat)*(0.73+0.29*stain.x);
        if (kind==10.0) {
            float joint = smoothstep(0.37,0.49,abs(fract(q.x*11.0)-0.5));
            return vec3(0.881,0.131,0.017)*intensity*(0.37+1.1*pores.y)*(0.21+0.69*sat(1.0+3.0*q.x))*(1.0-0.69*joint);
        }
        vec3 clinker = vec3(1.391,0.191,0.013)*(0.17+1.3*pores.w+0.57*pores.y);
        return intensity*(clinker+vec3(3.13,1.491,0.191)*(fire.y+0.43*fire.z));
    }

    vec3 c = vec3(0.0);
    if (kind==2.0 || kind==8.0 || kind==12.0) {
        vec2 block = uv*vec2(2.83,5.91);
        if (kind==8.0 && axis == -1.0) {
            float angle = atan(furnace.z,max(0.0001,-furnace.y));
            float r = length(vec2(furnace.z,min(furnace.y,0.0)));
            if (r<0.719 && furnace.y<0.0) { block = vec2(0.5+4.14*angle,5.0*(r-0.517)); }
        }
        c = brick(p,n,ray,uv,block,0.041);
        c += vec3(0.089,0.103,0.029)*sq(pores.x)*smoothstep(0.51,0.93,stain.x);
        if (kind==12.0 && axis==2.0) {
            vec2 gap = abs(q.xz-vec2(1.143,1.191*side));
            c *= 0.04+0.96*smoothstep(0.177,0.203,max(gap.x,gap.y));
        }
    } else if (kind==3.0 || kind==4.0 || kind==6.0) {
        if (kind==3.0 && abs(axis)==2.0) { n = normalize(vec3(0.0,1.0,pitch*sideOf(q.z)))*sideOf(axis); }
        if (kind==6.0 && abs(axis)==2.0) { n = normalize(vec3(-0.29*side,1.0,0.0))*sideOf(axis); }
        vec2 tile = vec2(q.x,abs(q.z));
        vec3 tangent = vec3(side,0.0,0.0);
        if (kind==6.0) { tile = vec2(q.z,q.x); tangent = vec3(0.0,0.0,1.0); }
        float arc = sin(43.11*tile.x);
        float roll = 1.0-smoothstep(0.029,0.147,footprint);
        vec3 cap = normalize(n+tangent*(0.47*arc*roll));
        vec3 base = vec3(0.109,0.111,0.129)*(0.79+0.24*arc*roll+0.21*stain.y);
        c = flameLight(p,cap,ray,base,0.239);
        float joint = bell(13.0*(fract(3.53*tile.y)-0.113));
        float shine = (0.077+0.23*joint+0.13*sq(pores.y))*stain.x;
        c += vec3(0.67,0.751,0.943)*shine*sat(cap.y+0.119)*(0.41+0.71*glaze);
        if (kind==4.0) { c *= 0.391+0.779*smoothstep(0.03,0.189,fract(q.x*2.81)); }
    } else if (kind==11.0) {
        // A bowl motif on the indigo curtain.
        vec2 mark = (q.zy-vec2(0.0,1.911))*vec2(2.081,3.39);
        float bowl = length(mark+vec2(0.0,0.157));
        float motif = (1.0-smoothstep(0.67,0.711,bowl))*step(mark.y,-0.023);
        motif += bell(21.0*(mark.y-0.113))*step(abs(mark.x),0.743);
        motif += bell(13.0*(mark.y+0.891))*step(abs(mark.x),0.39);
        vec3 indigo = mix(vec3(0.013,0.043,0.061),vec3(0.131,0.039,0.017),step(0.779,seed));
        c = mix(indigo,vec3(0.611,0.537,0.39),sat(motif))*(0.77+0.21*cos(34.1*q.z)+0.241*pores.x);
    } else {
        vec2 timber = uv;
        if (kind==5.0 && (abs(q.y-2.451)<0.109 || abs(q.y-0.61)<0.1)) { timber = uv.yx; }
        vec4 knot = clayAt(timber*vec2(5.13,0.447));
        float grain = 0.49+0.51*cos(timber.x*113.7+6.7*stain.x+5.17*knot.x);
        vec3 plank = vec3(0.119,0.049,0.023)*(0.53+0.51*grain+0.79*knot.y)*(0.29+1.1*stain.x);
        plank += vec3(0.279,0.189,0.111)*smoothstep(0.51,0.91,knot.y+0.111*knot.w);
        c = flameLight(p,n,ray,plank,0.131);
        if (kind==1.0) {
            float eave = ridge-2.211*pitch;
            vec3 plaster = vec3(0.311,0.261,0.191)*(0.71+0.49*stain.x+0.17*pores.z);
            float reveal = smoothstep(0.031,0.241,abs(q.z)) * smoothstep(0.09,0.31,ridge-q.y-pitch*abs(q.z));
            if (q.y>eave) { c = mix(c,plaster,reveal); }
            else {
                float row = 1.487;
                if (q.y>2.61) { row = 3.367; }
                vec2 st = vec2(uv.x*0.706,(q.y-row)*0.661);
                if (abs(axis)==3.0) { st.x -= 0.51; }
                if (row<2.0 || eave>4.01) { c = wareScreen(st,c,stain,seed,footprint); }
                else { c = mix(c,plaster,0.73); }
            }
        }
    }
    // Bounce warm light onto nearby cedar and masonry.
    vec3 localN = vec3(n.x*side,n.yz);
    float light = sat(dot(localN,lamp)*inversesqrt(0.001+dot(lamp,lamp)));
    float warmth = flare*(0.141+0.86*light)/(0.141+dot(lamp,lamp));
    if (seed<0.43) { warmth += (0.31+heat)*0.71/(0.29+dot(furnace,furnace)); }
    c += vec3(1.0,0.349,0.077)*warmth*(vec3(0.029)+0.217*c)*(0.49+0.71*pores.y);
    return c;
}

vec4 pottersRow(vec3 eye, vec3 ray, vec4 hit) {
    if (!rigChanged() || (eye.z>=-0.1 && ray.z>=0.0)) { return hit; }
    vec3 best = vec3(hit.w,0.0,0.0);
    vec3 localHit = vec3(0.0);
    vec4 style = vec4(0.0);
    for (int bank = 0; bank<2; bank++) {
        float side = 2.0*float(bank)-1.0;
        vec3 d = vec3(side*ray.x,ray.yz);
        float across = side*eye.x-2.0-0.2*float(bank);
        if (across < -0.711 && across+d.x*best.x < -0.711) { continue; }
        vec3 inv = inverseRay(d);
        float first = (-0.711-across)*inv.x;
        float last = (4.481-across)*inv.x;
        for (int i = 0; i<9; i++) {
            float id = float(i);
            float z = -2.49-4.8*id;
            vec3 o = vec3(across,eye.y-0.238*z,eye.z-z);
            vec2 lower = (vec2(-1.47,-2.38)-o.yz)*inv.yz;
            vec2 upper = (vec2(7.23,2.38)-o.yz)*inv.yz;
            vec2 lo = min(lower,upper);
            vec2 hi = max(lower,upper);
            float start = max(0.0,max(min(first,last),max(lo.x,lo.y)));
            float endT = min(best.x,min(max(first,last),min(hi.x,hi.y)));
            if (start>=endT) { continue; }
            float seed = hashCell(ivec2(vec2(id,28.0+side)));
            float tall = hashCell(ivec2(vec2(id,81.0+side)));
            float ridge = 4.109+0.631*seed+1.019*step(0.471,tall);
            float pitch = 0.409+0.127*tall;
            float lip = 0.511+0.103*tall;
            if (i==1 || i==3) { lip = 0.279; }
            vec3 found = wareHouse(o,d,inv,best.x,side,ridge,pitch,lip,seed);
            if (found.x<best.x) {
                best = found;
                style = vec4(side,ridge,pitch,seed);
                localHit = o+found.x*d;
            }
        }
    }
    if (best.x>=hit.w) { return hit; }
    vec3 col = wareShade(eye+best.x*ray,ray,localHit,best,style.x,style.y,style.z,style.w);
    return vec4(col,best.x);
}

// The transverse roofs over the downhill passage turn up at the gable ends.
// Trace the roof panels in sheared coordinates, then shade in timber space.
vec4 gateSlab(vec3 o, vec3 inv, vec3 span, vec4 prior) {
    vec3 a = -o*inv-abs(inv)*span;
    vec3 b = -o*inv+abs(inv)*span;
    float d = max(max(a.x,a.y),a.z);
    if (d<0.0 || d>min(min(b.x,b.y),b.z) || d>=prior.w) { return prior; }
    vec3 n = vec3(0.0,0.0,-sign(inv.z));
    if (a.x==d) { n = vec3(-sign(inv.x),0.0,0.0); }
    if (a.y==d) { n = vec3(0.0,-sign(inv.y),0.0); }
    return vec4(n,d);
}

vec4 kilnGate(vec3 eye, vec3 ray, float z, vec4 ahead) {
    vec3 o = eye-vec3(0.0,0.238*z,z);
    if ((abs(o.z)>0.78 && o.z*ray.z>=0.0) || abs(o.z)>0.78+ahead.w*abs(ray.z)) { return ahead; }
    vec3 inv = inverseRay(ray);
    vec4 crossbar = gateSlab(o-vec3(0.0,2.633,0.0),inv,vec3(1.91,0.14,0.124),vec4(0.0,0.0,0.0,ahead.w));
    crossbar = gateSlab(o-vec3(0.0,2.943,0.0),inv,vec3(1.96,0.081,0.243),crossbar);
    vec4 roof = gateSlab(o-vec3(0.0,3.315,0.0),inv,vec3(2.063,0.078,0.083),crossbar);
    vec4 timber = roof;
    vec4 stone = roof;
    vec4 lamp = roof;
    float t = turnTime();
    for (int i = 0; i<2; i++) {
        float side = float(i)*2.0-1.0;
        float slope = side*0.432;
        vec3 dv = vec3(ray.x,ray.y+ray.z*slope,ray.z);
        vec3 bias = vec3(o.x,o.y-3.246+o.z*slope,o.z-side*0.349);
        vec4 pane = gateSlab(bias,inverseRay(dv),vec3(2.069,0.05,0.349),roof);
        if (pane.w<roof.w) { roof = vec4(normalize(pane.xyz+vec3(0.0,0.0,slope*pane.y)),pane.w); }
        vec3 post = o-vec3(side*1.42,0.0,0.0);
        timber = gateSlab(post-vec3(0.0,1.617,0.0),inv,vec3(0.121,1.384,0.141),timber);
        timber = gateSlab(post-vec3(0.0,2.856,0.0),inv,vec3(0.207,0.079,0.538),timber);
        stone = gateSlab(post-vec3(0.0,0.083,0.0),inv,vec3(0.174,0.262,0.179),stone);
        stone = gateSlab(post-vec3(0.0,0.37,0.0),inv,vec3(0.204,0.039,0.203),stone);
        vec3 grip = o-vec3(side*1.22,2.08,0.32);
        timber = gateSlab(grip-vec3(0.0,0.395,0.0),inv,vec3(0.013,0.345,0.013),timber);
        vec3 scale = vec3(6.35,4.047,6.35);
        vec3 u = grip*scale;
        vec3 v = ray*scale;
        float a = dot(v,v);
        float b = dot(v,u);
        float h = b*b-a*(dot(u,u)-1.0);
        if (h>0.0) {
            float d = (-b-sqrt(h))/a;
            if (d>0.0 && d<lamp.w) { lamp = vec4(normalize((u+v*d)*scale),d); }
        }
    }
    vec4 hit = crossbar;
    if (roof.w<hit.w) { hit = roof; }
    if (timber.w<hit.w) { hit = timber; }
    if (stone.w<hit.w) { hit = stone; }
    if (lamp.w<hit.w) { hit = lamp; }
    if (hit.w>=ahead.w) { return ahead; }
    vec3 p = o+ray*hit.w;
    vec3 n = hit.xyz;
    vec3 toLamp = vec3(sideOf(p.x)*1.22,2.08,0.32)-p;
    float lampPower = (0.52+1.09*heat)*(1.0+0.052*sin(3.0*t+z+p.x)+0.041*cos(5.0*t-z));
    float rim = 1.0-sat(-dot(ray,n));
    vec2 plank = vec2(p.x+p.z*0.51,p.y+z);
    if (hit.w==timber.w) { plank = plank.yx; }
    vec4 grit = clayAt(plank*vec2(2.64,19.7));
    if (hit.w==lamp.w) {
        float v = p.y-2.08;
        float hoops = smoothstep(0.79,0.971,cos(v*213.0));
        vec3 paper = mix(vec3(1.0,0.185,0.024),vec3(1.38,0.659,0.175),bell(v*7.3)*(1.0-rim));
        paper *= lampPower*(1.43+0.261*grit.y-0.431*hoops);
        return vec4(mix(paper,vec3(0.092,0.047,0.024),smoothstep(0.199,0.216,abs(v))),hit.w);
    }
    vec3 c = vec3(0.323,0.139,0.062)*(0.32+grit.z+0.31*grit.x);
    if (hit.w==stone.w) { c = vec3(0.254,0.257,0.279)*(0.47+clayAt(p.xy*6.3+p.z).x); }
    if (hit.w==roof.w) {
        float rib = cos(37.5*p.x);
        float row = smoothstep(0.661,0.934,cos(31.7*p.z));
        c = vec3(0.127,0.174,0.23)*(0.86+0.239*rib-0.29*row+0.48*grit.y);
        c += vec3(0.27,0.32,0.41)*smoothstep(0.8,1.0,rib)*(0.37+0.59*rim);
    }
    float light = 0.59+0.36*n.y+0.16*n.z;
    vec3 fire = flameTint()*lampPower*(0.061+0.39*sat(dot(n,normalize(toLamp))))/(0.072+dot(toLamp,toLamp));
    vec3 col = c*(vec3(light)+fire)+vec3(0.071,0.089,0.13)*rim*rim;
    return vec4(col,hit.w);
}

// A capped retaining curb turns back to the shelf at the outer end of
// the side lane. The nearest stone or maple spray hides the lower yard.
vec4 terraceCurb(vec3 eye, vec3 ray, vec4 hit) {
    if (!rigChanged() || ray.x<=0.0 || eye.x+ray.x*hit.w<2.47) { return hit; }
    vec3 inv = inverseRay(ray);
    vec4 none = vec4(0.0,0.0,0.0,hit.w);
    vec4 bounds = gateSlab(eye-vec3(4.84,0.57,1.03),inv,vec3(2.39,1.29,2.41),none);
    if (bounds.w>=hit.w) { return hit; }

    vec3 o = eye-vec3(5.67,0.0,1.11);
    vec4 base = gateSlab(o-vec3(0.0,-0.141,0.0),inv,vec3(0.163,0.421,1.49),none);
    base = gateSlab(o-vec3(-1.509,-0.141,1.349),inv,vec3(1.531,0.421,0.141),base);
    vec4 cap = gateSlab(o-vec3(0.0,0.333,0.0),inv,vec3(0.203,0.061,1.521),none);
    cap = gateSlab(o-vec3(-1.509,0.333,1.349),inv,vec3(1.581,0.061,0.175),cap);
    for (int i = 0; i<2; i++) {
        vec3 post = o-vec3(0.0,0.0,1.339*float(i)-1.031*float(1-i));
        base = gateSlab(post-vec3(0.0,-0.013,0.0),inv,vec3(0.211,0.527,0.201),base);
        cap = gateSlab(post-vec3(0.0,0.549,0.0),inv,vec3(0.233,0.057,0.233),cap);
    }
    vec4 face = base;
    if (cap.w<base.w) { face = cap; }
    vec4 result = hit;
    if (face.w<hit.w) {
        vec3 p = eye+face.w*ray;
        vec2 st = p.zy;
        if (abs(face.z)>0.5) { st = p.xy; }
        if (face.y>0.5) { st = p.zx; }
        vec4 fleck = clayAt(st*4.17);
        vec4 stain = clayAt(st*1.33+vec2(0.37));
        vec2 masonry = st*vec2(2.09,5.13)+vec2(0.13,0.49);
        masonry.x += 0.49*floor(masonry.y);
        if (cap.w<base.w) { masonry = vec2(1.71*st.x,0.5); }
        vec2 joint = abs(fract(masonry)-vec2(0.5));
        float seam = max(joint.x,joint.y)+0.051*(fleck.x-0.51);
        float rock = hashCell(ivec2(floor(masonry)));
        float edge = 1.0-smoothstep(0.43,0.518,seam);
        float light = 0.51+0.53*face.y+0.23*face.z;
        vec3 c = mix(vec3(0.077,0.061,0.057),vec3(0.279,0.222,0.179),rock);
        c *= light*(0.37+0.93*fleck.z+0.39*stain.y)*(0.19+0.81*edge);
        float moss = smoothstep(0.49,0.81,stain.x+0.27*(fleck.y-0.41)+0.17*face.y);
        c += vec3(0.131,0.149,0.031)*moss*sq(fleck.y);
        c += vec3(0.39,0.411,0.46)*sq(fleck.w)*sat(face.y+0.23*edge);
        result = vec4(c,face.w);
    }

    // Low shrubs root just beyond the coping. Sample the leaves on each
    // rounded crown so the red sprays separate when viewed from above.
    for (int i = 0; i<8; i++) {
        float f = float(i);
        float seed = hashCell(ivec2(vec2(float(i),113.0)));
        float z = -0.27+0.417*f;
        float tall = 0.53+0.213*seed+0.091*cos(2.31*f);
        vec3 center = vec3(6.27+0.123*sin(1.71*f),yardHeight(z)+tall*0.89,z);
        vec3 scale = vec3(0.51, tall,0.39+0.11*seed);
        vec3 rel = (eye-center)/scale;
        vec3 v = ray/scale;
        float invSq = 1.0/dot(v,v);
        float mid = -dot(rel,v)*invSq;
        if (mid<=0.0 || mid>result.w+0.91) { continue; }
        vec3 closest = rel+v*mid;
        float r2 = dot(closest,closest);
        if (r2>=1.0) { continue; }
        float t = mid-sqrt((1.0-r2)*invSq);
        if (t<=0.0 || t>=result.w) { continue; }
        vec3 q = rel+v*t;
        vec2 st = q.zy+q.x*vec2(0.37,0.71)+vec2(2.37*f,0.53*f);
        float tuft = noise2(st*4.17);
        vec4 leaves = clayAt(st*0.37);
        float cover = 0.19+0.57*tuft+0.37*leaves.y+0.11*leaves.w;
        if (r2>cover) { continue; }
        float sheen = sat(0.23+0.57*q.y+0.39*leaves.y+0.17*q.z);
        float red = smoothstep(0.37,0.71,leaves.x+0.39*tuft);
        vec3 c = mix(vec3(0.079,0.039,0.013),vec3(0.673,0.061,0.009),red);
        c += vec3(0.631,0.311,0.039)*sq(leaves.w)*smoothstep(0.43,0.79,tuft);
        result = vec4(c*(0.13+0.97*sq(sheen))*(0.37+0.97*leaves.z),t);
    }
    return result;
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec4 scene = buildings(eye,ray);
    scene = pottersRow(eye,ray,scene);
    scene = kilnGate(eye,ray,-6.8,scene);
    scene = kilnGate(eye,ray,-16.8,scene);
    scene = paving(eye,ray,scene);
    scene = terraceCurb(eye,ray,scene);
    scene = firebox(eye,ray,scene);
    float blend = panorama(eye);
    vec3 original = scene.rgb;
    if (blend<1.0) {
        float haze = 0.0171*(0.87+0.611*clayAt((ray.xy+vec2(0.071*sin(turnTime()),0.081*cos(turnTime())))*vec2(2.171,5.171)).y);
        float mist = 1.0-exp(-haze*max(scene.w-6.311,0.0));
        vec3 veil = mix(scene.rgb,vec3(0.691,0.743,0.839),mist);
        original = veil;
    }
    float t = turnTime();
    vec2 mistCoord = ray.xz*2.15+vec2(ray.y*3.4+0.071*sin(t),-ray.y*2.1+0.081*cos(t));
    float haze = 0.0145*(0.85+0.55*clayAt(mistCoord).y);
    float isSky = smoothstep(46.2,46.95,scene.w);
    float geomDist = min(max(scene.w-6.311,0.0),26.0);
    float mistGeom = (1.0-exp(-haze*geomDist))*(0.64+0.24*(1.0-smoothstep(-0.08,0.38,ray.y)));
    float mistSky = 0.22*(1.0-smoothstep(0.02,0.36,ray.y))*smoothstep(-0.28,-0.02,ray.y);
    float mist = mix(mistGeom,mistSky,isSky);
    vec3 veilCol = mix(vec3(0.60,0.67,0.77),vec3(0.74,0.79,0.88),smoothstep(-0.12,0.34,ray.y));
    vec3 veil = mix(scene.rgb,veilCol,mist);
    return vec4(ash(eye,ray,mix(original,veil,blend),scene.w),scene.w);
}

void main() { fragColor = draw(v_texCoord); }
