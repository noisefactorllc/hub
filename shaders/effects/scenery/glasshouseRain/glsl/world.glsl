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
uniform float rain;
uniform float lanterns;
uniform float humidity;
uniform float motes;
uniform float focus;
uniform sampler2D houseTex;
uniform sampler2D leavesTex;
uniform sampler2D gardenTex;
uniform sampler2D canopyTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float BAY_Z = 3.2;
const float PERIOD_Z = 9.6;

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

float fbm4Z(vec2 q, float repY) {
    float v = 0.0;
    v += 0.500 * noise2Z(q, repY);
    v += 0.250 * noise2Z(q * 2.0 + vec2(7.13, 3.0), repY * 2.0);
    v += 0.125 * noise2Z(q * 4.0 + vec2(15.41, 7.0), repY * 4.0);
    v += 0.0625 * noise2Z(q * 8.0 + vec2(29.83, 13.0), repY * 8.0);
    return v * 1.0666667;
}

const float TAU = 6.28318530718;
const float END_Z = 28.73;
const float END_BACK = -30.0;
float bell(float x) { return exp(-x*x); }

vec3 apseCrown(float side) {
    return vec3(2.311*side,2.89-0.31*side,END_Z+PERIOD_Z*fract(time)-1.61+0.28*side);
}

vec3 palmCrown(float side, float b) {
    float grove = hashCell(ivec2(vec2(311.0,b+19.0*side)));
    float high = sin(2.094395*b+1.32*side);
    return vec3(2.86+0.26*high,1.43-0.61*high,2.21+0.78*cos(2.094395*b+2.78*grove+side*1.76));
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

vec3 authoredEye(float t) {
    float stepBob = 0.028 * sin(4.0 * t);
    return vec3(0.48 * (travel - 0.5), 1.56 + 0.38 * (altitude - 0.5) + stepBob, 1.6 * (approach - 0.5) - 0.231 + 9.6 * fract(time));
}
vec3 aisleOffset() {
    return rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.8);
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float pan = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.89*length(aisleOffset())+2.1*max(pan,roll)+abs(rigFov()-1.0));
}

// The walk follows the paved aisle between the planter walls. Ease
// into the gallery overhead and keep the eye inside the glass vault.
vec3 camera(float t) {
    vec3 eye = authoredEye(t);
    if (!rigChanged()) { return eye; }
    vec3 drift = aisleOffset();
    float x = drift.x/sqrt(1.0+drift.x*drift.x/0.9025);
    float down = min(0.0,drift.y);
    float up = max(0.0,drift.y);
    float span = max(0.0,abs(drift.z)-9.6);
    float z = sign(drift.z)*(min(abs(drift.z),9.6)+span/(1.0+span/4.4));
    float lift = up/sqrt(1.0+up*up/33.64)+down/(1.0-down/(eye.y-0.32));
    return eye+vec3(x,lift,z);
}

vec3 viewRay(vec2 uv, float t) {
    vec2 film = (uv - vec2(0.5)) * resolution / min(resolution.y, resolution.x * 1.24);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y, 0.914), -(0.109 - 0.03 * (altitude - 0.5)));
    vec2 xz = turn(vec2(film.x, yz.y), -0.06 * (travel - 0.5));
    if (!rigChanged()) { return normalize(vec3(xz.x, yz.x, xz.y)); }
    return rigDirection(normalize(vec3(xz.x, yz.x, xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 evalMonsteraDeliciosa(vec2 uv, float rad, float seed) {
    vec2 p = uv / max(0.05, rad);
    if (abs(p.x) > 1.15 || p.y < -0.95 || p.y > 1.28) { return vec3(0.0); }
    float sideS = mix(-1.0, 1.0, step(0.0, p.x));
    float asym = 1.0 + 0.08 * sideS * sin(seed * 19.0 + p.y * 2.1);
    float tipTaper = 1.0 - 0.50 * sq(sat((p.y - 0.16) / 1.08));
    float baseNotch = 0.25 * exp(-sq(p.x * 4.4)) * (1.0 - smoothstep(-0.76, -0.14, p.y));
    float rEll = length(vec2(p.x / (0.76 * asym * max(0.28, tipTaper)), (p.y - 0.14) / 1.04));
    float wobble = 0.042 * sin(p.y * 7.5 + seed * 13.0) + 0.028 * cos(p.x * 9.0 - seed * 7.0);
    float edgeDist = (1.0 - baseNotch + wobble) - rEll;
    if (edgeDist < 0.0) { return vec3(0.0); }

    float ax = abs(p.x);
    float sOff = mix(0.0, 0.12 + 0.09 * fract(seed * 5.3), step(0.0, sideS));

    for (int si = 0; si < 4; si++) {
        float fs = float(si);
        float ySplit = -0.44 + 0.31 * fs + sOff + 0.06 * sin(seed * 23.0 + fs * 4.1 + sideS * 2.7);
        float curveY = ySplit + 0.30 * sq(ax) + 0.17 * ax;
        float splitStart = 0.203 + 0.095 * fract(seed * 7.1 + fs * 0.41 + sideS * 0.29);
        float splitW = (0.048 + 0.021 * fract(seed * 11.3 + fs * 0.63)) * smoothstep(splitStart, splitStart + 0.22, ax);
        if (ax > splitStart && abs(p.y - curveY) < splitW) {
            return vec3(0.0);
        }
    }

    for (int hi = 0; hi < 2; hi++) {
        float fh = float(hi);
        float hx = 0.171 + 0.082 * fract(seed * 9.7 + fh * 0.53 + sideS * 0.31);
        float hy = -0.16 + 0.38 * fh + 0.5 * sOff + 0.06 * cos(seed * 17.0 + fh * 3.7);
        vec2 hd = vec2(ax - hx, p.y - (hy + 0.24 * ax)) * vec2(1.0, 1.85);
        if (length(hd) < 0.073) {
            return vec3(0.0);
        }
    }

    float midrib = exp(-sq(ax * 30.0)) * (1.0 - smoothstep(-0.55, 1.12, p.y));
    float latPhase = (p.y - 0.30 * sq(ax) - 0.17 * ax) * (12.0 + 2.8 * fract(seed * 4.7));
    float latVein = pow(0.5 + 0.5 * cos(latPhase + 0.35 * sin(ax * 6.0 + seed * 9.0)), 4.0)
        * smoothstep(0.06, 0.28, ax) * (1.0 - smoothstep(0.25, 0.98, rEll));
    float relief = 0.24 + 0.26 * (1.0 - rEll) + 0.42 * midrib + 0.36 * latVein;
    float edgeWet = 1.0 - smoothstep(0.0, 0.16, edgeDist);
    return vec3(1.0, sat(relief), edgeWet);
}

vec2 evalFanPalmBlade(vec2 uv, float rad, float seed) {
    vec2 p = uv / max(0.08, rad);
    float r = length(p);
    if (r > 1.08 || p.y < -0.42) { return vec2(0.0); }
    float ang = atan(p.x, p.y+0.00001); // 0 straight out, +-2.2 rad fan spread
    if (abs(ang) > 2.15) { return vec2(0.0); }

    float nSeg = 22.0 + 4.0 * floor(fract(seed * 7.3) * 2.0);
    float segPhase = ang * (nSeg / 4.3) + 0.15 * sin(seed * 11.0);
    float segLocal = abs(fract(segPhase) - 0.5) * 2.0; // 0 at rib crest, 1 at cleft between spikes
    float tipLen = (0.78 + 0.22 * cos(ang * 0.72)) * (0.90 + 0.10 * sin(floor(segPhase) * 3.7 + seed * 17.0));
    float cleftCut = smoothstep(0.38, 0.96, r / max(0.1, tipLen));
    float spikeWidth = mix(1.05, 0.08, cleftCut);
    if (r > tipLen || segLocal > spikeWidth) { return vec2(0.0); }

    float pleat = 0.5 + 0.5 * cos(segPhase * 6.2831853);
    float hubGlow = exp(-r * 3.6) * 0.32;
    float shade = sat(0.24 + 0.46 * pleat + 0.22 * (1.0 - cleftCut) + hubGlow);
    return vec2(1.0, shade);
}

vec3 botanical(float species, float u, float v) {
    float seed = fract(species);
    float w = abs(v);
    if (u < 0.0 || u > 1.0 || w > 1.0) { return vec3(0.0); }
    if (species >= 6.0) { return vec3(step(w,1.0-0.59*u),1.0-w,0.0); }
    float rib = bell(18.0*v);
    float stemEnd = 0.934;
    float stemWidth = 0.009+0.036*sq(1.0-u);
    if (species < 1.0) { stemEnd = 0.604; stemWidth = 0.032-0.032*u; }
    else if (species < 2.0) { stemEnd = 0.307; stemWidth = 0.024-0.042*u; }
    if (u < stemEnd && w < stemWidth) { return vec3(1.0,0.26+0.52*rib,0.24*rib); }
    if (species < 1.0) {
        vec2 web = evalFanPalmBlade(vec2(v,2.48*(u-0.60)),1.0,seed);
        return vec3(web,0.18*web.y);
    }
    if (species < 2.0) {
        return evalMonsteraDeliciosa(vec2(v,2.38*(u-0.476)),1.0,seed);
    }
    if (species < 4.0) {
        // Pinholes separate the pairs of leaflets on a curving rachis.
        float strip = 16.0+floor(9.0*seed);
        float along = (u-0.086*w-0.033*v*v)*strip+0.41*step(0.0,v);
        float id = floor(along);
        float s = id/strip;
        if (s < 0.087 || s >= 0.98) { return vec3(0.0); }
        float lobe = sqrt(sat(4.0*s*(1.0-s)))*(1.05-0.41*s)*(0.88+0.121*sin(id*31.87+seed*9.1));
        float x = w/max(0.001,lobe);
        float lean = abs(fract(along)-0.5);
        float taper = 0.504*sqrt(max(0.0,1.0-sq(x)))*(0.91+0.16*sin(4.31*x));
        if (x >= 1.0 || lean >= taper) { return vec3(0.0); }
        return vec3(1.0,0.23+0.47*bell(lean*4.1)+0.17*sin(id*6.1),smoothstep(0.72,1.0,x));
    }
    float lamina = sat((u-0.147)*1.1723);
    float envelope = pow(sat(4.0*lamina*(1.0-lamina)),0.72)*(0.71+0.29*lamina);
    float fold = 21.0*u-1.75*w-0.16*sq(w);
    float split = 0.0;
    if (species < 5.0) {
        float rip = hashCell(ivec2(vec2(floor(fold),floor(seed*47.0))));
        split = smoothstep(0.77,0.98,rip)*smoothstep(0.425,0.49,fract(fold))*(1.0-smoothstep(0.51,0.61,fract(fold)));
    }
    float margin = envelope*(1.0-0.82*split)-w+0.021*sin(75.0*u+8.0*seed);
    if (margin <= 0.0) { return vec3(0.0); }
    float vein = bell(7.2*(fract(fold)-0.5));
    return vec3(1.0,0.26+0.24*vein+0.47*rib,1.0-smoothstep(0.0,0.09,margin));
}
// A broad skylight softens contact as the receiver drops below a frond.
float coverAt(ivec2 cell, float side, float height) {
    ivec2 i = ivec2(clamp(cell.x,0,127)+128*int(side),(cell.y+324)%324);
    float top = texelFetch(canopyTex,i,0).x;
    return smoothstep(0.035,0.27,top-height)*(1.0-0.55*smoothstep(0.68,2.91,top-height));
}
float skyCover(vec3 p, float t) {
    float side = step(0.0,p.x);
    float x = (abs(p.x)-0.24*p.y+0.6)*(128.0/6.0);
    float z = wrapMod(p.z+0.13*p.y-floor(camera(t).z/BAY_Z)*BAY_Z,PERIOD_Z)*(324.0/PERIOD_Z);
    vec2 at = vec2(x,z)-vec2(0.5);
    vec2 f = fract(at);
    ivec2 i = ivec2(floor(at));
    float a = mix(coverAt(i,side,p.y),coverAt(i+ivec2(1,0),side,p.y),f.x);
    float b = mix(coverAt(i+ivec2(0,1),side,p.y),coverAt(i+ivec2(1,1),side,p.y),f.x);
    float soft = coverAt(i+ivec2(-1,0),side,p.y)+coverAt(i+ivec2(2,1),side,p.y);
    soft += coverAt(i+ivec2(0,2),side,p.y)+coverAt(i+ivec2(1,-1),side,p.y);
    return (0.61*mix(a,b,f.y)+0.0975*soft)*smoothstep(0.12,0.61,abs(p.x));
}

vec3 lanternCenter(float side, float bay) {
    return vec3(side*2.68,3.16,(bay+0.5)*BAY_Z);
}
float wick(float bay, float t) {
    float phase = wrapMod(bay,3.0)*2.0943951;
    return (0.27+1.03*lanterns)*(0.93+0.05*sin(3.0*t+phase)+0.021*sin(11.0*t-phase));
}
vec3 lampLight(vec3 p, vec3 n, float t) {
    vec3 acc = vec3(0.0);
    float side = 2.0*step(0.0,p.x)-1.0;
    for (int j = -1; j <= 1; j++) {
        float bay = floor(p.z/BAY_Z)+float(j);
        vec3 l = lanternCenter(side,bay)-p;
        float d2 = dot(l,l);
        float facing = sat(dot(n,l)*inversesqrt(max(d2,0.00001)));
        acc += vec3(2.43,1.28,0.491)*(0.139+0.861*facing)*wick(bay,t)*(1.0-smoothstep(3.26,4.79,abs(l.z)))/(0.35+d2);
    }
    return acc;
}
vec3 shadeLeaf(vec3 eye, vec3 ray, vec4 hit, float t) {
    int row = int(hit.y)/96;
    int ix = int(hit.y)%96;
    vec4 root = texelFetch(gardenTex,ivec2(ix,row),0);
    vec4 axis = texelFetch(gardenTex,ivec2(ix,row+1),0);
    vec4 span = texelFetch(gardenTex,ivec2(ix,row+2),0);
    vec4 normal = texelFetch(gardenTex,ivec2(ix,row+3),0);
    vec3 p = eye+ray*hit.x;
    float u = hit.z;
    float v = hit.w;
    float seed = fract(normal.w);
    float w = abs(v);
    vec3 blade = botanical(normal.w,u,v);
    float vein = blade.y;
    float rim = blade.z;
    vec2 q = vec2(u,v);
    float streak = noise2(vec2(34.0*u-1.62*w,9.1*v+seed*17.0));
    float cell = noise2(q*vec2(77.0,38.0)+vec2(21.0*seed));
    float drop = smoothstep(0.818,0.959,noise2(q*vec2(138.0,82.0)+vec2(0.0,0.13*sin(t))));
    vec3 n = normal.xyz-(4.0*axis.w/root.w)*(1.0-2.0*u)*axis.xyz+0.294*v*span.xyz;
    n = normalize(n+(0.034*(cell-0.5)+0.071*(streak-0.5)+0.246*(vein-0.47))*axis.xyz
                   +span.xyz*(0.092*(cell-0.53)+0.097*drop+0.217*sign(v)*bell(8.0*v)));
    if (normal.w >= 1.0 && normal.w < 2.0) {
        float fold = (2.38*(u-0.476)-0.30*v*v-0.17*w)*20.26;
        float groove = bell(5.1*sin(0.5*fold))*smoothstep(0.011,0.23,w);
        float ripple = sin(fold)*0.151+0.069*groove;
        n = normalize(n+axis.xyz*ripple-span.xyz*(0.38*v*ripple+0.071*sin(87.0*v)));
        vein += groove*0.132;
    }
    if (dot(n,ray) > 0.0) { n = -n; }
    vec3 refl = reflect(ray,n);
    vec3 skyDir = normalize(vec3(-0.52*sign(p.x),0.82,0.34));
    float incidence = sat(dot(n,skyDir));
    float trans = sat(-dot(n,skyDir));
    float light = sat(0.41+0.81*incidence+0.23*trans);
    float canopy = 0.51+0.49*smoothstep(0.53,2.26,p.y+0.27*u-0.129*(abs(p.x)-2.0));
    float shade = 0.57+0.43*smoothstep(0.0,0.81,u);
    vec3 color = mix(vec3(0.005,0.073,0.031),vec3(0.065,0.174,0.027),seed);
    if (normal.w < 1.0) { color = vec3(0.013,0.094,0.024)*(0.72+0.51*seed); }
    if (normal.w >= 1.0 && normal.w < 2.0) { color = mix(vec3(0.007,0.094,0.039),vec3(0.038,0.157,0.052),seed); }
    if (normal.w >= 2.0 && normal.w < 3.0) { color = vec3(0.039,0.171,0.017)*(0.74+0.44*seed); }
    if (normal.w >= 4.0 && normal.w < 5.0) { color = vec3(0.030,0.149,0.066)*(0.57+0.76*seed); }
    if (normal.w >= 6.0) { color = vec3(0.029,0.074,0.013); }
    color *= (0.317+0.83*vein+0.29*rim+0.29*streak+0.22*cell);
    color += vec3(0.037,0.073,0.013)*bell(53.0*v);
    vec3 lamp = lampLight(p,n,t);
    vec3 sky = vec3(0.34,0.63,0.87)*(0.22+0.83*light)+vec3(0.57,0.39,0.036)*trans;
    float occlusion = skyCover(p,t);
    vec3 lit = color*shade*(sky*canopy*(1.0-0.779*occlusion)+lamp*(0.25+0.61*canopy)*(1.0-0.46*occlusion));
    vec3 source = lanternCenter(sign(p.x),floor(p.z/BAY_Z))-p;
    vec3 toLamp = source*inversesqrt(max(0.00001,dot(source,source)));
    float lampSpec = pow(sat(dot(toLamp,refl)),69.0)*(1.0-smoothstep(1.24,1.596,abs(source.z)));
    float skySpec = pow(sat(dot(skyDir,refl)),24.0);
    float fres = pow(1.0-sat(dot(-ray,n)),4.0);
    float gloss = (0.51+0.74*rain+0.465*drop)*(0.36+0.79*streak+0.52*rim);
    lit += canopy*(1.0-0.68*occlusion)*gloss*(vec3(0.174,0.237,0.303)*(skySpec+0.287*fres)
           +vec3(0.71,0.43,0.173)*(lampSpec+0.19*fres+0.17*rim)*lamp);
    if (normal.w >= 1.0 && normal.w < 2.0) {
        float cold = sq(sat(dot(n,normalize(vec3(-sign(p.x),0.48,-1.0)))));
        lit += cold*(1.0-0.68*occlusion)*vec3(0.008,0.038,0.049)*(0.051+vein+0.27*streak);
    }
    return lit;
}
vec4 tiles(vec2 xzWorld) {
    vec3 albedo = vec3(0.0);
    float tileRough = 0.0;
    float joint = 0.0;
    float pzW = wrapMod(xzWorld.y, PERIOD_Z);
    float ax = abs(xzWorld.x);
    if (ax < 0.86) {
        vec2 sUV = vec2(xzWorld.x * 1.45, pzW * (11.0 / PERIOD_Z));
        float row = floor(sUV.y);
        sUV.x += 0.35 * wrapMod(row, 11.0);
        vec2 sf = abs(fract(sUV) - vec2(0.5));
        joint = smoothstep(0.455, 0.495, max(sf.x, sf.y));
        float sId = hashCell(ivec2(vec2(floor(sUV.x), wrapMod(row, 11.0))));
        float micro = fbm4Z(vec2(xzWorld.x * 9.0, pzW * (88.0 / PERIOD_Z)), 88.0);
        albedo = mix(vec3(0.023, 0.031, 0.043), vec3(0.062, 0.084, 0.098), sId * 0.65 + micro * 0.35);
        albedo *= (1.0 - 0.64 * joint);
        tileRough = 0.20 + 0.50 * micro;
    } else {
        float hScale = 24.0 / PERIOD_Z;
        vec2 rUV = vec2(xzWorld.x + pzW, xzWorld.x - pzW) * hScale;
        vec2 idx = floor(rUV);
        vec2 f = fract(rUV);
        float parity = wrapMod(idx.x + idx.y, 2.0);
        float diag = step(parity, 0.5);
        vec2 bLoc = mix(vec2(fract(f.x * 2.0), f.y), vec2(f.x, fract(f.y * 2.0)), diag);
        vec2 bf = abs(bLoc - vec2(0.5));
        joint = smoothstep(0.42, 0.478, max(bf.x, bf.y));

        float idSum = idx.x + idx.y;
        float idDiff = wrapMod(idx.x - idx.y, 48.0);
        float subIdx = floor(mix(f.x, f.y, diag) * 2.0);
        float bId = hashCell(ivec2(vec2(idSum + mix(17.0, 0.0, diag), idDiff * 2.0 + subIdx)));
        float micro = noise2Z(vec2(xzWorld.x * 18.0, pzW * (176.0 / PERIOD_Z)), 176.0);
        albedo = mix(vec3(0.139, 0.052, 0.028), vec3(0.327, 0.141, 0.071), bId) * (0.85 + 0.276 * micro);
        albedo = mix(albedo, vec3(0.030, 0.026, 0.024), joint * 0.85);
        tileRough = 0.28 + 0.46 * micro;
    }
    return vec4(albedo,tileRough+0.24*joint);
}

// A ripple changes direction at the wet slab. The negative-depth ray
// starts below the floor, reaching that same point after the direct leg.
vec3 mirrorStart(vec3 eye, vec3 ray, vec3 p, vec3 bounce, float floorT) {
    vec3 original = vec3(eye.x,-eye.y,eye.z);
    if (!rigChanged()) { return original; }
    vec3 projected = p-bounce*floorT;
    float span = length(projected-original);
    float amount = vistaMotion()*min(1.0,0.119/max(0.000001,span));
    return mix(original,projected,amount);
}

vec3 floorBounce(vec3 p, vec3 ray, float t) {
    vec2 wobble = vec2(0.11*cos(t),0.19*sin(t));
    float basin = fbm4Z(vec2(2.41*p.x,p.z*(24.0/PERIOD_Z)),24.0);
    float grain = noise2Z(vec2(11.0*p.x,p.z*(105.0/PERIOD_Z))+wobble,105.0);
    float strike = noise2Z(vec2(28.0*p.x,p.z*(251.0/PERIOD_Z))-wobble,251.0);
    float ripple = 0.0039+(0.041+0.009*rain)*smoothstep(0.39,0.72,basin);
    ripple *= 1.0-smoothstep(1.39,1.62,abs(p.x));
    vec2 slope = vec2(grain+0.41*strike-0.705,strike+0.44*grain-0.72)*ripple;
    // Irregular slab fall and bevels interrupt the reflection in the
    // joints. A standing film masks the tilt of the stone beneath.
    if (abs(p.x) < 0.86) {
        float rowZ = wrapMod(p.z,PERIOD_Z)*(11.0/PERIOD_Z);
        vec2 slab = vec2(1.45*p.x+0.35*floor(rowZ),rowZ);
        vec2 f = fract(slab)-vec2(0.5);
        vec2 edge = vec2(bell(52.0*(abs(f.x)-0.453)),bell(52.0*(abs(f.y)-0.453)));
        vec2 tilt = vec2(hashCell(ivec2(floor(slab))),hashCell(ivec2(floor(slab)+vec2(17.0,93.0))))-vec2(0.5);
        slope += (0.042*tilt+0.137*f*edge)*smoothstep(0.29,0.615,basin);
    }
    vec3 bounce = normalize(vec3(ray.x+slope.x,max(-0.58*ray.y,-ray.y+slope.y),ray.z));
    if (!rigChanged()) { return bounce; }
    vec3 flatRay = vec3(ray.x,-ray.y,ray.z);
    float floorT = camera(t).y/max(0.000001,-ray.y);
    float shift = length(bounce-flatRay)*floorT;
    float limit = min(1.0,0.118/max(0.000001,shift));
    return normalize(mix(bounce,flatRay,vistaMotion()*(1.0-limit)));
}

vec3 paving(vec3 p, vec3 reflected, vec3 bounce, vec3 ray, float t) {
    vec4 tile = tiles(p.xz);
    float basin = fbm4Z(vec2(2.41*p.x,p.z*(24.0/PERIOD_Z)),24.0);
    float puddle = smoothstep(0.33,0.638,0.827-0.73*basin+0.31*rain-0.42*tile.w);
    float grain = noise2Z(vec2(22.0*p.x,p.z*(228.0/PERIOD_Z)),228.0);
    vec3 n = vec3(0.0,1.0,0.0);
    vec3 color = tile.rgb*(vec3(0.35,0.46,0.56)+1.04*lampLight(p,n,t))*(0.87+0.25*grain);
    float fresnel = pow(1.0-sat(-ray.y),3.9);
    float film = (0.046+0.55*fresnel+0.327*puddle)*(0.91+0.16*grain);
    color *= 1.0-0.49*skyCover(p,t);
    color += reflected*film;
    float moved = vistaMotion();
    if (moved<1.0) {
        float side = 2.0*step(0.0,p.x)-1.0;
        float bay = floor(p.z/BAY_Z);
        for (int j = 0; j <= 6; j++) {
            float idx = bay+float(j);
            vec3 l = lanternCenter(side,idx)-p;
            float d2 = dot(l,l);
            vec3 delta = bounce-normalize(l);
            float streak = bell(7.83*delta.y)*bell((33.0+51.0*puddle)*delta.x);
            float pool = bell(14.0*delta.y)*bell(12.0*delta.x);
            float fade = (1.0-smoothstep(14.0,19.0,l.z))*smoothstep(-1.55,0.0,l.z);
            float fringe = bell(21.0*delta.x)*bell(7.0*delta.y)*smoothstep(0.46,0.82,abs(p.x));
            float sparkle = 0.29*fringe*puddle+streak*(0.12+1.75*puddle)*(0.27+1.31*grain)+0.084*pool;
            color += vec3(1.54,0.817,0.28)*sparkle*fade*(1.0-moved)*wick(idx,t)/(1.0+0.033*d2);
        }
    }
    if (moved>0.0) {
        // Resolve each lamp against the reflected azimuth. A lamp
        // behind the bounce cannot leave a second streak in the aisle.
        float first = floor(p.z/BAY_Z)-6.0;
        float phase = PERIOD_Z*fract(time);
        for (int j = 0; j < 13; j++) {
            float idx = first+float(j);
            float z = (idx+0.5)*BAY_Z;
            float edge = min(END_Z+phase-z,z-END_BACK-phase);
            float fade = smoothstep(0.15,2.16,edge)*(1.0-smoothstep(14.0,19.0,abs(z-p.z)));
            if (fade<=0.0) { continue; }
            for (int i = 0; i < 2; i++) {
                vec3 l = lanternCenter(2.0*float(i)-1.0,idx)-p;
                float d2 = dot(l,l);
                vec3 aim = l*inversesqrt(d2);
                vec3 delta = bounce-aim;
                float radial = dot(delta.xz,delta.xz);
                if (radial>=0.24) { continue; }
                float across = dot(delta.xz,normalize(vec2(l.z,-l.x)));
                float streak = bell(7.83*delta.y)*bell((33.0+51.0*puddle)*across);
                float pool = bell(14.0*delta.y)*bell(12.0*across);
                float fringe = bell(21.0*across)*bell(7.0*delta.y)*smoothstep(0.46,0.82,abs(p.x));
                float sparkle = 0.29*fringe*puddle+streak*(0.12+1.75*puddle)*(0.27+1.31*grain)+0.084*pool;
                float visibility = 1.0-smoothstep(0.035,0.24,radial);
                color += vec3(1.54,0.817,0.28)*sparkle*visibility*fade*moved*wick(idx,t)/(1.0+0.033*d2);
            }
        }
    }
    return color*(1.0-0.59*smoothstep(1.38,1.62,abs(p.x)));
}
vec3 authoredAtmosphere(vec3 eye, vec3 ray, vec3 col, float depth, float t) {
    float d = max(0.0,depth-3.1);
    float tau = d*(0.0041+0.0163*humidity);
    vec3 mist = vec3(0.109,0.208,0.305);
    float horizon = bell(5.68*(ray.y-0.061));
    mist = mix(mist,vec3(0.239,0.176,0.095)*lanterns,horizon*0.61);
    vec3 c = mix(col,mist,1.0-exp(-tau));
    float side = 2.0*step(0.0,ray.x)-1.0;
    float first = floor(eye.z/BAY_Z);
    for (int j = 0; j < 10; j++) {
        float b = first+float(j)*sign(ray.z);
        vec3 l = lanternCenter(side,b)-eye;
        if (l.z*sign(ray.z) < 0.01) { continue; }
        if (abs(l.z) > depth+0.45) { break; }
        float dist = length(l);
        float r = length(l-ray*dist);
        float glow = 0.53*exp(-5.61*r)+0.119*exp(-1.62*r);
        float remaining = END_Z+PERIOD_Z*fract(time)-eye.z-l.z;
        float reveal = smoothstep(dist-0.53,dist-0.05,depth)*smoothstep(0.01,1.13,abs(l.z));
        reveal *= smoothstep(0.15,2.16,remaining);
        c += vec3(1.91,0.88,0.316)*wick(b,t)*glow*reveal*(0.24+0.59*humidity+0.83*smoothstep(6.0,14.0,dist))/(1.0+0.0034*dist*dist);
    }
    return c;
}

// Reflections begin at the paving. The virtual eye below it is not in the air.
vec3 aisleAtmosphere(vec3 eye, vec3 ray, vec3 col, float depth, float t) {
    float entry = 0.0;
    if (eye.y < 0.0) {
        if (ray.y <= 0.0) { return col; }
        entry = -eye.y / ray.y;
    }
    float span = depth - entry;
    if (span <= 0.0) { return col; }
    vec3 start = eye + entry * ray;
    float tau = max(0.0,span-3.1)*(0.0041+0.0163*humidity);
    float horizon = bell(5.68*(ray.y-0.061));
    vec3 mist = mix(vec3(0.109,0.208,0.305),vec3(0.239,0.176,0.095)*lanterns,horizon*0.61);
    vec3 c = mix(col,mist,1.0-exp(-tau));

    // Include both rows of lamps that can illuminate this ray segment.
    float back = END_BACK + PERIOD_Z * fract(time);
    float front = END_Z + PERIOD_Z * fract(time);
    float endZ = start.z + span * ray.z;
    float first = floor(max(back,min(start.z,endZ)-3.65)/BAY_Z);
    float lastZ = min(front,max(start.z,endZ)+3.65);
    for (int j = 0; j < 20; j++) {
        float b = first + float(j);
        float z = (b+0.5)*BAY_Z;
        if (z > lastZ) { break; }
        float edge = smoothstep(0.15,2.16,min(front-z,z-back));
        if (edge <= 0.0) { continue; }
        for (int i = 0; i < 2; i++) {
            vec3 l = lanternCenter(2.0*float(i)-1.0,b)-start;
            float along = dot(l,ray);
            if (along <= 0.0 || along >= span+0.53) { continue; }
            float r = length(l-ray*along);
            if (r >= 3.6) { continue; }
            float dist = length(l);
            float glow = 0.53*exp(-5.61*r)+0.119*exp(-1.62*r);
            float reveal = smoothstep(0.0,0.53,along)*smoothstep(along-0.53,along-0.05,span);
            reveal *= edge*(1.0-smoothstep(2.9,3.6,r));
            c += vec3(1.91,0.88,0.316)*wick(b,t)*glow*reveal*(0.24+0.59*humidity+0.83*smoothstep(6.0,14.0,dist))/(1.0+0.0034*dist*dist);
        }
    }
    return c;
}

vec3 atmosphere(vec3 eye, vec3 ray, vec3 col, float depth, float t) {
    float amount = vistaMotion();
    if (amount <= 0.0) { return authoredAtmosphere(eye,ray,col,depth,t); }
    vec3 c = aisleAtmosphere(eye,ray,col,depth,t);
    if (amount >= 1.0) { return c; }
    return mix(authoredAtmosphere(eye,ray,col,depth,t),c,amount);
}

vec4 resolveGarden(vec3 eye, vec3 ray, vec4 scene, vec4 leaf, float t) {
    vec3 col = scene.rgb;
    float d = leaf.x;
    vec3 start = eye;
    vec3 dir = ray;
    float floorT = eye.y/max(0.000001,-ray.y);
    if (d < 0.0) {
        dir = floorBounce(eye+floorT*ray,ray,t);
        start = mirrorStart(eye,ray,eye+floorT*ray,dir,floorT);
    }
    if (leaf.y >= 0.0) { col = shadeLeaf(start,dir,vec4(abs(d),leaf.yzw),t); }
    if (d < 0.0) {
        col = atmosphere(start,dir,col,-d,t);
        col = paving(eye+floorT*ray,col,dir,ray,t);
        d = floorT;
    }
    col = atmosphere(eye,ray,col,d,t);
    return vec4(max(col,vec3(0.0)),d);
}

vec4 draw(vec2 uv) {
    float t = TAU*fract(time);
    vec3 eye = camera(t);
    vec3 ray = viewRay(uv,t);
    ivec2 dims = ivec2(textureSize(houseTex,0));
    ivec2 i = clamp(ivec2(uv*vec2(dims)),ivec2(0),dims-ivec2(1));
    vec4 scene = texelFetch(houseTex,i,0);
    vec4 leaf = texelFetch(leavesTex,i,0);
    return resolveGarden(eye,ray,scene,leaf,t);
}

void main() { fragColor = draw(v_texCoord); }
