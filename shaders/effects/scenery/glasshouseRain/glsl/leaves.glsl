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
uniform sampler2D gardenTex;
uniform sampler2D coverageTex;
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

// Project the side of the aisle onto the camera and mirrored camera.
// Ratio space stays continuous at the front of the bed.
vec3 projectGarden(vec3 p, vec3 eye) {
    float x = max(0.001,abs(p.x-eye.x));
    float z = abs(p.z-eye.z);
    vec2 y = vec2(p.y-eye.y,p.y+eye.y);
    return vec3(z/(4.0*x+z),vec2(0.5)+0.5*y/(vec2(2.0*x)+abs(y)));
}
vec2 projectRay(vec3 ray) {
    float x = max(0.000001,abs(ray.x));
    return vec2(abs(ray.z)/(4.0*x+abs(ray.z)),0.5+0.5*ray.y/(2.0*x+abs(ray.y)));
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
// The midrib arches along u and the edges curl across v. Solve both
// intersections so a hole in the near lobe can reveal the far one.
vec4 leafHit(vec3 eye, vec3 ray, int ix, int row, float limit) {
    vec4 root = texelFetch(gardenTex,ivec2(ix,row),0);
    vec4 axis = texelFetch(gardenTex,ivec2(ix,row+1),0);
    vec4 span = texelFetch(gardenTex,ivec2(ix,row+2),0);
    vec4 normal = texelFetch(gardenTex,ivec2(ix,row+3),0);
    float mid = dot(root.xyz-eye+0.5*axis.xyz*root.w,ray);
    vec3 offset = (eye-root.xyz)+mid*ray;
    vec2 uv = vec2(dot(offset,axis.xyz)/root.w,dot(offset,span.xyz)/span.w);
    vec2 dv = vec2(dot(ray,axis.xyz)/root.w,dot(ray,span.xyz)/span.w);
    float sag = axis.w*4.0;
    float curl = span.w*0.147;
    float a = sag*sq(dv.x)+curl*sq(dv.y);
    float b = dot(ray,normal.xyz)+sag*(2.0*uv.x-1.0)*dv.x+2.0*curl*uv.y*dv.y;
    float c = dot(offset,normal.xyz)+sag*uv.x*(uv.x-1.0)+curl*sq(uv.y);
    float det = b*b-4.0*a*c;
    vec4 best = vec4(limit,-1.0,0.0,0.0);
    if (det <= 0.0) { return best; }
    float q = -0.5*(b+(2.0*step(0.0,b)-1.0)*sqrt(det));
    float r0 = c/q;
    float r1 = q/max(0.000000001,a);
    for (int j = 0; j < 2; j++) {
        float rootT = min(r0,r1);
        if (j > 0) { rootT = max(r0,r1); }
        float t = mid+rootT;
        if (t <= 0.001 || t >= limit) { continue; }
        if (eye.y < 0.0 && rigChanged() && eye.y+t*ray.y <= 0.0) { continue; }
        vec2 st = uv+rootT*dv;
        if (botanical(normal.w,st.x,st.y).x < 0.5) { continue; }
        return vec4(t,float(row*96+ix),st);
    }
    return best;
}

vec4 closestLeaf(vec3 eye, vec3 ray, int groupId, vec4 wide, vec4 high, vec4 prior) {
    vec4 best = prior;
    for (int i = 0; i < 4; i++) {
        uint bits = uint(wide[i]) & uint(high[i]);
        for (int k = 0; k < 24; k++) {
            if (bits == 0u) { break; }
            uint next = bits & (bits-1u);
            uint bit = bits ^ next;
            int index = int(floatBitsToUint(float(bit)) >> 23u)-127;
            bits = next;
            vec4 hit = leafHit(eye,ray,24*i+index,groupId*4,best.x);
            if (hit.x < best.x) { best = hit; }
        }
    }
    return best;
}

vec4 leafGroup(vec3 eye, vec3 ray, ivec2 bin, int heightRow, int groupId, vec4 prior) {
    vec4 wide = texelFetch(coverageTex,ivec2(bin.x,5*groupId),0);
    vec4 high = texelFetch(coverageTex,ivec2(bin.y,5*groupId+heightRow),0);
    return closestLeaf(eye,ray,groupId,wide,high,prior);
}

vec4 foliage(vec3 eye, vec3 ray, float limit) {
    vec4 best = vec4(limit,-1.0,0.0,0.0);
    bool moved = rigChanged();
    if (!moved && abs(eye.x+ray.x*limit) < 0.43 && abs(eye.x)<0.43) { return best; }
    int side = int(step(0.0,ray.x));
    int heightRow = 1+int(step(eye.y,0.0));
    ivec2 bin = clamp(ivec2(projectRay(ray)*384.0),ivec2(0),ivec2(383));
    float here = floor(eye.z/BAY_Z);
    float anchor = floor(authoredEye(TAU*fract(time)).z/BAY_Z);
    int center = 11+int(here-anchor);
    float baseZ = (here-1.0)*BAY_Z-eye.z;
    int strideZ = 1;
    if (ray.z < 0.0) { strideZ = -1; }
    // A translated eye may look through its own bed before crossing the aisle.
    for (int passId = 0; passId < 2; passId++) {
        if (passId > 0) {
            if (!moved || (2.0*float(side)-1.0)*eye.x >= 0.0) { break; }
            side = 1-side;
        }
        float signX = 2.0*float(side)-1.0;
        if (moved && max(signX*eye.x,signX*(eye.x+ray.x*best.x)) <= 0.0) { continue; }
        for (int k = 0; k < 23; k++) {
            int offsetZ = (k-1)*strideZ;
            int j = center+offsetZ;
            if (j < 0 || j >= 23 || (!moved && k >= 12)) { break; }
            float z = baseZ+float(offsetZ+1)*BAY_Z;
            if (z-2.6 > best.x*max(ray.z,0.0) || z+BAY_Z+2.6 < best.x*min(ray.z,0.0)) { continue; }
            if (!moved && ray.z>0.0 && abs(eye.x*ray.z+ray.x*(z+BAY_Z+2.6)) < 0.43*ray.z) { continue; }
            best = leafGroup(eye,ray,bin,heightRow,j*2+side,best);
        }
        if (best.x*ray.z > END_Z+PERIOD_Z*fract(time)-eye.z-4.11) {
            best = leafGroup(eye,ray,bin,heightRow,46+side,best);
        }
    }
    return best;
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

vec4 chooseLeaf(vec3 eye, vec3 ray, float distanceToWall, float t) {
    if (distanceToWall > 0.0) { return foliage(eye,ray,distanceToWall); }
    float floorT = eye.y/(-ray.y);
    vec3 p = eye+floorT*ray;
    vec4 nearLeaf = foliage(eye,ray,floorT);
    if (nearLeaf.y >= 0.0) { return nearLeaf; }
    vec3 bounce = floorBounce(p,ray,t);
    vec3 mirrorEye = mirrorStart(eye,ray,p,bounce,floorT);
    vec4 leaf = foliage(mirrorEye,bounce,-distanceToWall);
    return vec4(-leaf.x,leaf.yzw);
}
vec4 draw(vec2 uv) {
    float t = TAU*fract(time);
    vec3 eye = camera(t);
    vec3 ray = viewRay(uv,t);
    ivec2 dims = ivec2(textureSize(houseTex,0));
    ivec2 i = clamp(ivec2(uv*vec2(dims)),ivec2(0),dims-ivec2(1));
    vec4 scene = texelFetch(houseTex,i,0);
    return chooseLeaf(eye,ray,scene.w,t);
}

void main() { fragColor = draw(v_texCoord); }
