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
uniform float breeze;
uniform float opening;
uniform float sunlight;
uniform float hover;
uniform float flutter;
uniform float pollen;
uniform float focus;
uniform sampler2D sceneTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float rnd(float j) {
    return hashCell(ivec2(vec2(j,87.0)));
}

float sat(float a) {
    return clamp(a,0.0,1.0);
}

float sq(float x) {
    return x*x;
}

vec2 unit(float a) {
    return vec2(cos(a),sin(a));
}

vec2 spin(vec2 p, float a) {
    vec2 cs = unit(a);
    return vec2(dot(vec2(cs.x,-cs.y),p),dot(cs.yx,p));
}

float sector(float a, float n) {
    return (fract(a*n*0.159154943+0.5)-0.5)*(6.2831853/n);
}

float oval(vec2 p, vec2 r) {
    return (length(p/r)-1.0)*min(r.x,r.y);
}

float lineDist(vec2 p, vec2 a, vec2 b) {
    vec2 v = b-a;
    return length(p-a-v*sat(dot(p-a,v)/max(1e-9,dot(v,v))));
}

float ink(float d, float aa) {
    return 1.0-smoothstep(-aa,aa,d);
}

float glow(float r, float s) {
    return 1.0/(1.0+sq(r/s));
}

float angleOf(vec2 p) {
    return atan(p.y,p.x+1e-8);
}

float scaleView() {
    return max(1.0/resolution.y,1.12/resolution.x);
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

vec3 rigEye() {
    if (!rigChanged()) { return vec3(0.0); }
    vec3 p = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),0.9);
    // Keep the macro lens clear of the crown and swept wings on a dolly through the bloom.
    float corridor = (1.0-smoothstep(0.445,0.759,abs(p.z-1.037)))*(1.0-smoothstep(0.62,1.26,abs(p.x-0.061)));
    float moss = (1.0-smoothstep(0.36,0.67,abs(p.z-1.0)))*(1.0-smoothstep(0.35,0.71,abs(p.x+0.82)));
    p.y = max(p.y,max(-0.59+0.82*moss,-0.59+1.25*corridor));
    if (p.y > 1.52) { p.y = 1.52+1.65*(1.0-exp(-(p.y-1.52)/1.65)); }
    return p;
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float offset = length(rigEye())/0.72;
    float turn = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))/0.765367;
    return smoothstep(0.0,1.0,max(offset,turn));
}

vec3 rigRay(vec2 screenPos) {
    vec3 right = vec3(1.0,0.0,0.0);
    vec3 up = vec3(0.0,1.0,0.0);
    vec3 forward = vec3(0.0,0.0,1.0);
    vec3 ray = rigDirection(vec3(screenPos*rigFov(),1.0),right,up,forward);
    // When the lens rises to clear the petals, keep its focus at the
    // original orbit distance. Rotate the full frame, including roll.
    vec3 raw = rigOrigin(vec3(0.0),right,up,forward,0.9);
    float lift = max(0.0,rigEye().y-max(raw.y,-0.59));
    if (lift<=0.0) { return ray; }
    vec3 aimed = rigDirection(forward,right,up,forward);
    vec3 axis = cross(up,aimed);
    float span = length(axis);
    if (span<0.00001) { return ray; }
    axis /= span;
    float pitch = lift*span/0.9;
    float cs = inversesqrt(1.0+pitch*pitch);
    return ray*cs+cross(axis,ray)*(pitch*cs)+axis*dot(axis,ray)*(1.0-cs);
}

vec2 rigAtDepth(vec2 screenPos, float distanceZ) {
    if (!rigChanged()) { return screenPos; }
    vec3 eyePos = rigEye();
    vec3 dir = rigRay(screenPos);
    float travelZ = (distanceZ*1.0-eyePos.z)/rigDivide(dir.z);
    if (travelZ<=0.0) { return vec2(8.0); }
    return (eyePos.xy+travelZ*dir.xy)/distanceZ-vec2(0.0,0.0);
}



vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
}

vec3 sampleScene(vec2 pixel) {
    ivec2 size = textureSize(sceneTex,0);
    vec2 q = pixel*vec2(size)/resolution-vec2(0.5);
    vec2 f = fract(q);
    ivec2 i = clamp(ivec2(floor(q)),ivec2(0),size-ivec2(1));
    ivec2 j = clamp(ivec2(floor(q))+ivec2(1),ivec2(0),size-ivec2(1));
    return mix(mix(texelFetch(sceneTex,i,0).rgb,texelFetch(sceneTex,ivec2(j.x,i.y),0).rgb,f.x),
               mix(texelFetch(sceneTex,ivec2(i.x,j.y),0).rgb,texelFetch(sceneTex,j,0).rgb,f.x),f.y);
}

float magnification() {
    float ratio = resolution.x/resolution.y;
    float frame = min(max(1.12,ratio)/1.76,1.0);
    return frame*(0.92+0.17*approach);
}

vec2 flower() {
    return vec2(0.39+0.066*(breeze-0.5),-0.231+0.017*sin(12.566371*fract(time)));
}

vec2 thorax(float t) {
    return flower()+vec2(-0.575-0.119*hover,0.355+0.107*hover+0.019*sin(8.0*t));
}

// Ease the camera into the swept envelope of the wings, independent
// of the current beat, so the framing follows the bee without jitter.
float protect(float x, float limit) {
    return min(x,limit)-0.045*sq(max(0.0,1.0-abs(x-limit)/0.18));
}

vec2 framing() {
    float t = 6.2831853*fract(time);
    float mag = magnification();
    vec2 track = vec2(0.149*(travel-0.5),0.069*(altitude-0.5));
    vec2 anchor = thorax(t);
    float lift = 0.345+0.064*flutter-0.102*hover+0.013*sin(7.0*t);
    track.x = anchor.x+protect(track.x-anchor.x,0.88/mag-0.548);
    track.y = anchor.y-protect(anchor.y-track.y,0.5/mag-lift);
    return track;
}

vec2 meadow(vec2 pix, float distanceZ) {
    return rigAtDepth(view(pix),distanceZ)/magnification()+framing();
}

// Positions are in units of the blossom plane. The opening composition
// follows the same anchor and magnification as the detailed line work.
vec3 studyPoint(vec2 p, float depth) {
    return vec3((p-framing())*depth*magnification(),depth);
}

float depthMotion() {
    return max(smoothstep(0.0001,0.083,length(rigEye())),smoothstep(1.05,1.35,rigFov()));
}

// The original contour study is orthographic within each subject.
// Shear the lens ray around the plane through its centre to let depth
// unfold with parallax, keeping the same silhouettes on the optical axis.
vec3 studyRay(vec3 eye, vec3 ray, float rangeZ) {
    if (ray.z<0.09 || eye.z>0.84*rangeZ) { return ray; }
    float approachView = smoothstep(0.0,0.84,length(eye)/rangeZ);
    float factor = (1.0-approachView)*smoothstep(0.09,0.43,ray.z);
    float baseline = smoothstep(0.04,0.22,length(eye));
    vec2 lateral = ray.xy+baseline*(eye.xy*ray.z-eye.z*ray.xy)/rangeZ;
    return vec3(ray.xy-factor*lateral,ray.z);
}

vec3 dusting(vec3 base, vec2 p, float pitch, float density, float light, float aa) {
    if (density<0.001) { return base; }
    vec2 st = p/pitch;
    vec2 corner = floor(st-vec2(0.5));
    vec3 c = base;
    for (int j = 0; j<4; j++) {
        float row = floor(float(j)*0.5);
        vec2 cell = corner+vec2(float(j)-2.0*row,row);
        float h = hashCell(ivec2(cell));
        float keep = smoothstep(h,h+0.09,density);
        if (keep>0.0) {
            float seed = hashCell(ivec2(cell+vec2(153.0,27.0)));
            float f = fract(seed*121.77);
            vec2 shift = vec2(fract(seed*27.2),fract(seed*47.31));
            vec2 w = st-cell-vec2(0.123)-0.754*shift;
            float size = 0.106+0.122*f;
            float a = min(0.14,0.68*aa/pitch);
            vec2 g = spin(w,6.2831853*seed);
            float d = length(g*vec2(0.89,1.19))-size;
            float shadow = length(w+vec2(0.066,0.097))-size;
            c *= 1.0-0.52*keep*ink(shadow,0.122);
            float sun = sat(0.49+dot(w,vec2(0.46,0.74))/size);
            vec3 shell = mix(vec3(0.33,0.044,0.002),vec3(1.84,0.74,0.018),sun);
            shell += vec3(2.75,2.11,0.59)*glow(length(w-size*vec2(0.29,0.44)),0.44*size);
            shell += vec3(0.57,0.221,0.036)*glow(d,0.026);
            c = mix(c,shell*light*(0.6+0.69*seed),keep*ink(d,a));
        }
    }
    return c;
}

// A bead magnifies the ribs behind it. The dark meniscus and displaced
// caustic sit on opposite sides of the sun's reflection.
vec2 dewPoint(vec2 v, float key, float radius) {
    vec2 center = vec2(0.44+0.36*rnd(key+116.0),0.045*sin(key*17.1));
    return (v-center)/radius;
}
vec3 nectar(vec3 base, vec2 drop, vec2 sun, float a) {
    float r = length(drop);
    if (r>2.46) { return base; }
    vec2 lens = vec2(dot(drop,vec2(sun.y,-sun.x)),dot(drop,sun));
    float shadow = length(lens+vec2(0.0,0.46));
    float fire = length(lens+vec2(0.1,0.76));
    vec3 c = base*(1.0-0.66*ink(shadow-1.12,0.39));
    c += vec3(1.84,0.96,0.24)*glow(fire,0.28)*ink(r-1.0,0.64);
    vec3 refracted = base*(0.57+0.33*sat(0.5-lens.y));
    refracted += vec3(0.097,0.26,0.305)*sq(sat(lens.y+0.33));
    refracted += vec3(1.81,1.08,0.51)*glow(fire,0.34);
    refracted *= 1.0-0.76*glow(r-0.89,0.108);
    refracted += vec3(3.99,3.21,2.66)*glow(length(lens-vec2(0.14,0.51)),0.155);
    refracted += vec3(0.6,0.74,0.85)*glow(r-0.98,0.036);
    return mix(c,refracted,ink(r-1.0,a));
}

// Unfold each petal about its own midrib. Adjacent sectors overlap,
// so evaluate the neighbouring blades at the seams as well.
vec3 corolla(vec3 base, vec2 p, float a, float k) {
    float t = 6.2831853 * fract(time);
    float count = 17.0 - 4.0 * k;
    float offset = 0.026 + 0.246 * k + 0.039 * sin(t * 2.0);
    vec2 q = vec2(p.x, (p.y + (0.126 - 0.065 * k) * p.x * p.x - 0.042 * k) * 2.06);
    q.y -= 0.073*sq(q.x)*ink(q.y+0.041,0.28);
    float radial = length(q);
    if (radial > 1.66 || radial < 0.183) { return base; }
    float sectorPos = (angleOf(q) - offset) * count * 0.15915494;
    float nearPetal = floor(sectorPos + 0.5);
    vec3 c = base;
    for (int j = 0; j < 3; j++) {
        float idx = nearPetal + float(j) - 1.0;
        float key = floor(fract((idx + 0.25) / count) * count) + 87.0 * k;
        float seed = rnd(key + 27.0);
        float sway = sin(3.0 * t + seed * 21.0);
        vec2 axis = unit(6.2831853 * idx / count + offset + 0.047 * (seed - 0.5));
        float reach = 0.974 + 0.261 * seed + 0.184 * opening - 0.229 * k + 0.044 * breeze * sway + 0.09*max(0.0,-axis.x);
        float x = dot(q, axis);
        float u = (x - 0.189) / (reach - 0.189);
        if (u < 0.0 || u > 1.12) { continue; }
        float bend = sq(u) * (0.122 * (seed - 0.5) + 0.023 * sway) + 0.036 * sin(5.0 * u + seed * 12.0);
        float y = dot(q, vec2(-axis.y, axis.x)) - bend;
        float tip = smoothstep(0.61, 1.0, u);
        float width = (0.166 + 0.044 * k + 0.025 * seed) * (0.52 + 0.68 * u);
        float split = 0.055 * glow(y - 0.007, 0.014) + 0.026 * glow(abs(y) - 0.083, 0.011);
        float petalEnd = 1.0 - tip * (split + 0.006 * sin(87.0 * y + key) + 0.002 * cos(159.0 * y));
        float arc = 2.0 * u / petalEnd - 1.0;
        float d = (length(vec2(arc, y / width)) - 1.0) * width * (1.0 + 0.84 * tip);
        if (d > 0.091) { continue; }
        float dropRadius = 0.015 + 0.029 * sq(rnd(key + 314.0));
        vec2 drop = dewPoint(vec2(u, y), key, dropRadius);
        vec2 tiny = (drop - vec2(1.36, 0.67)) * 2.73;
        float condensation = k * step(0.32, rnd(key + 77.0));
        float side = y / width;
        side -= 0.31 * drop.y * sat(1.0 - dot(drop, drop)) * condensation;
        float creases = side + 0.032 * sin(9.0 * u + 9.0 * side + key) + 0.017 * sin(17.0 * u + 17.0 * side);
        float ribs = 16.1 * creases + 0.6 * sin(6.0 * u + key);
        float veil = noise2(vec2(13.1 * creases + seed * 31.0, 7.7 * u));
        float gills = 0.42 * sin(ribs) + 0.27 * sin(2.37 * ribs + seed) + 0.17 * sin(4.73 * ribs + 11.0 * u);
        float fold = cos(4.0 * side) - 0.34 * cos(8.0 * side);
        float tilt = 0.51 * axis.y + 0.36 * axis.x + 0.14 * sway;
        float bounce = 0.38 + 0.25 * tilt + 0.16 * k + 0.07 * seed + 0.18 * tip;
        float scatter = sat(bounce + 0.088 * gills + 0.095 * fold - 0.12 * side * axis.x);
            vec3 ivory = mix(vec3(0.201, 0.148, 0.079), vec3(0.78, 0.676, 0.53), sq(scatter));
        ivory += vec3(0.24, 0.215, 0.175) * scatter + vec3(0.125, 0.092, 0.044) * veil;
        float tipLight = sat(0.48 + 0.66 * tilt + 0.34 * sunlight);
        ivory += vec3(0.36, 0.325, 0.23) * sq(tipLight) * smoothstep(0.24, 1.0, u);
        // Delicate warm honey-amber nectar guides near the golden capitulum throat.
        float guide = abs(creases) - 0.43 * smoothstep(0.05, 0.73, u);
        float branch = abs(fract(guide * 3.18 + 0.5) - 0.5);
        float vein = glow(branch, 0.081) + 0.71 * glow(creases, 0.062);
        float throat = sat(1.0 - 2.05 * u + 0.22 * veil + 0.08 * sin(ribs) + 0.06 * seed);
        vec3 honeyThroat = mix(vec3(0.48, 0.24, 0.032), vec3(0.92, 0.64, 0.18), sat(2.2 * u + 0.20 * gills));
        honeyThroat += vec3(0.42, 0.28, 0.06) * sq(veil) * vein;
        vec3 blade = mix(ivory, honeyThroat, throat * 0.78);
        // Subtle warm translucent vein grooves and silky surface micro-striations.
        float occlusion = smoothstep(0.09,0.75,u+0.16*side);
        blade *= vec3(0.728,0.596,0.428)*(0.398+0.602*occlusion)*(0.68+0.41*sat(0.65+fold-side*axis.x));
        blade *= 1.0 - 0.14 * vein * (0.35 + 0.65 * throat);
        blade += vec3(0.26, 0.19, 0.07) * glow(guide, 0.116) * sq(sat(1.25 - u)) * (0.45 + 0.55 * sunlight);
        blade += vec3(0.32, 0.28, 0.18) * (0.25 + 0.65 * tipLight) * glow(creases, 0.034);
        float filament = 0.5 + 0.5 * cos(81.0 * creases + 0.4 * sin(ribs * 4.0));
        float skin = noise2(vec2(63.0 * creases + 3.0 * sin(14.0 * u), 73.0 * u + key));
        blade *= 0.80 + 0.14 * filament + 0.08 * veil + 0.13 * skin;
        float rim = glow(d, 0.006)+0.44*glow(d+0.023,0.012)*sq(veil);
        blade += vec3(1.62, 1.04, 0.46) * rim * (0.18 + 0.64 * tipLight) * sat(1.74 * u);
        float coc = a + 0.033 * focus * sat(1.61 * q.y) + 0.012 * tip + (1.0 - k) * 0.012;
        blade *= 0.55 + 0.35 * k;
        if (k > 0.5 && d < 0.0) {
            vec2 local = vec2(u * 0.93, y) + vec2(1.79, 3.83) * seed;
            float amount = pollen * sq(sat(1.18 - u)) * (0.28 + 1.08 * veil);
            blade = dusting(blade, local, 0.055, amount, 0.46 + 0.62 * tipLight, a);
        }
        if (condensation > 0.0 && d < 0.0) {
            vec2 sunVec = vec2(0.471 * axis.x + 0.882 * axis.y, 0.882 * axis.x - 0.471 * axis.y);
            blade = nectar(blade, drop, sunVec, a / dropRadius);
            blade = nectar(blade, tiny, sunVec, 2.73 * a / dropRadius);
        }
        float shadow = glow(d, 0.026) * ink(d - 0.038, 0.032) * ink(u - 1.036, 0.079);
        float gate = ink(abs(idx-sectorPos)-1.391,0.107)*smoothstep(0.0,0.039,u)*ink(u-1.09,0.029);
        c *= 1.0 - 0.44 * shadow * gate;
        c = mix(c, blade, ink(d, coc)*gate);
    }
    return c;
}
vec3 filaments(vec3 base, vec2 p, float a, float side) {
    if (abs(p.x)>0.671 || abs(p.y)>0.536) { return base; }
    float t = 6.2831853*fract(time);
    vec3 c = base;
    for (int j = 0; j<23; j++) {
        float id = float(j)+31.0*side;
        float h = rnd(id+117.0);
        vec2 dir = unit(3.14159265*(float(j)+0.12+0.67*h)/23.0);
        dir.y *= side;
        vec2 root = dir*vec2(0.337,0.174)+vec2(0.0,0.053);
        vec2 d = p-root;
        if (abs(d.x)>0.318 || abs(d.y)>0.316) { continue; }
        float pulse = sin(t*3.0+5.0*dir.x-4.0*dir.y+1.69*h);
        vec2 span = vec2(0.136*dir.x+0.031*pulse,0.097+0.086*dir.y);
        span *= (0.31+0.52*h)*(0.78+0.37*opening);
        vec2 bend = vec2(0.042*dir.x+0.013*pulse,-0.069)*(0.6+0.45*h);
        vec2 chord = d-span*sat(dot(d,span)/dot(span,span));
        if (dot(chord,chord)>0.010609) { continue; }
        float arc = 1.0;
        vec2 last = vec2(0.0);
        for (int i = 1; i<=6; i++) {
            float u = float(i)/6.0;
            vec2 knot = u*span+2.0*u*(1.0-u)*bend;
            arc = min(arc,lineDist(d,last,knot));
            last = knot;
        }
        float fade = sat(dot(d,span)/dot(span,span));
        vec3 stalk = mix(vec3(0.193,0.018,0.008),vec3(1.44,0.623,0.051),fade);
        c = mix(c,stalk,ink(arc-0.0038+0.0016*fade,a));
        float width = 0.0057+0.0061*h;
        vec2 cup = spin(d-span,0.61*dir.x);
        float bud = length(cup*vec2(0.87,1.07));
        vec3 pearl = mix(vec3(0.621,0.118,0.003),vec3(0.918,0.331,0.026),smoothstep(0.59,0.94,h));
        pearl *= 0.38+1.4*sat(cup.y/width+0.38);
        pearl += vec3(1.58,0.96,0.14)*glow(length(cup-vec2(0.23,0.46)*width),0.37*width);
        c = mix(c,pearl,ink(bud-width,a));
        c += vec3(0.155,0.083,0.021)*glow(bud,width*1.7)*ink(bud-0.061,0.027)*pollen*(1.0+0.77*pulse);
    }
    return c;
}

vec3 shadeFloretCrown(vec2 head, vec2 xy, float key, float param, float dist, float edge, float width, float aspect, float a) {
    float lift = 0.25 + 0.75 * sat(0.57 + xy.y * 0.45 + 0.27 * xy.x - 0.36 * dot(xy, xy));
    float sunlightGate = (0.38 + 0.51 * sunlight) * (0.58 + 0.78 * key) * lift;
    float lobe = cos(5.0 * angleOf(head) + 21.0 * key);
    float rad = length(head) - 0.108 * lobe;
    float inner = glow(rad - 0.646, 0.185);
    float cap = ink(rad - 0.992, 0.75 * a / (width * aspect));
    float rib = 0.55 + 0.42 * glow(edge - 0.37, 0.23) + 0.23 * sq(cos(8.0 * edge));
    vec3 stemShade = mix(vec3(0.068, 0.008, 0.003), vec3(1.18, 0.32, 0.012), sq(param) * rib);
    stemShade += vec3(1.48, 0.62, 0.08) * glow(dist, 0.004) * param;
    float textureLight = 0.51 + 0.64 * noise2(4.2 * head + vec2(key * 11.0));
    float flare = sat(0.48 + 0.49 * lobe + 0.46 * head.y + 0.29 * head.x);
    vec3 crown = vec3(0.055, 0.006, 0.002) + vec3(1.67, 0.533, 0.012) * inner * (0.42 + 0.80 * flare);
    crown += vec3(1.27, 0.431, 0.075) * glow(rad - 0.89, 0.101) * flare;
    float glint = length(head - vec2(0.181, 0.16));
    crown += vec3(3.15, 2.18, 0.44) * glow(glint, 0.175) * smoothstep(0.24, 0.88, key);
    // Glistening sunlit nectar dew bead perched on selected upper florets.
    float beadOn = step(0.39, key) * smoothstep(-0.69, 0.33, xy.y + 0.25 * xy.x);
    vec2 beadP = (head - vec2(0.06, 0.28)) * 1.12;
    float beadR = length(beadP);
    float beadMask = ink(beadR - 0.56, 0.16) * beadOn;
    vec3 beadCol = vec3(0.95, 0.52, 0.08) * (0.45 + 0.55 * sat(-beadP.y + 0.35));
    beadCol += vec3(4.2, 3.3, 1.8) * glow(length(beadP - vec2(0.16, 0.24)), 0.16);
    crown = mix(crown, beadCol, beadMask * 0.86);
    crown *= 0.68+0.19*sq(lobe)+0.19*glow(rad-0.78,0.09);
    vec3 dew = nectar(crown,head*1.18,vec2(0.293,0.956),a/width);
    crown = mix(crown,dew,0.18+0.71*smoothstep(0.15,0.84,key))*vec3(1.0,0.721,0.237);
    crown *= 0.73+0.73*noise2(13.0*head+vec2(key*148.0));
    stemShade += vec3(0.546,0.198,0.006)*textureLight*param;
    vec3 gold = mix(stemShade, crown, cap) * sunlightGate * textureLight;
    return dusting(gold, head * width + vec2(key), 0.023, pollen * 0.75, 0.36 + 0.82 * lift, a);
}

// The unopened florets form a second, tighter spiral. Squared radius
// gives the index, so only a thin annulus can contribute to this pixel.
vec3 heart(vec3 base, vec2 v, float a) {
    vec2 g = (v-vec2(0.0,0.132))*vec2(1.0,1.662);
    g.y += 0.69*sq(g.x);
    float pitch = 0.0152;
    vec2 st = spin(g/pitch,0.36*length(g)+0.11*opening);
    float r = length(st);
    if (r>16.67) { return base; }
    float start = floor(sq(max(0.0,r-1.35)));
    vec2 ray = unit(start*2.39996323);
    float best = 1.711;
    vec2 hit = vec2(0.0);
    float id = 0.0;
    for (int i = 0; i<91; i++) {
        float m = start+float(i);
        if (m>sq(r+1.35) || m>=237.0) { break; }
        vec2 xy = ray*sqrt(m+0.5);
        ray = vec2(-0.73736888*ray.x-0.67549029*ray.y,0.67549029*ray.x-0.73736888*ray.y);
        vec2 d = st-xy;
        float z = dot(d,d);
        if (z<best) { hit = d; id = m; best = z; }
    }
    float key = rnd(id+91.0);
    float rad = sqrt(best);
    float lobe = cos(angleOf(hit)*5.0+6.16*key);
    float rim = rad-0.756-0.116*lobe;
    float incidence = sat(0.28+dot(hit,vec2(0.77,0.81))+0.49*key);
    float recess = glow(rad,0.472);
    vec3 husk = mix(vec3(0.262,0.066,0.001),vec3(0.891,0.321,0.006),incidence);
    husk *= 1.0-0.72*recess;
    husk += vec3(0.71,0.31,0.016)*glow(rim,0.152)*incidence;
    husk += vec3(1.23,0.64,0.13)*sq(key)*glow(length(hit-vec2(0.23,0.41)),0.17);
    husk *= (0.407+0.557*sunlight+0.092*sin(r*0.866))*(0.55+0.66*key)*(0.56+0.72*noise2(st*3.3));
    vec3 c = mix(base,husk,ink(rim-0.23,a*1.09/pitch));
    return dusting(c,st*pitch,0.023,pollen*0.54*ink(r-15.21,1.32),0.628,a);
}

vec3 capitulum(vec3 base, vec2 p, float a) {
    vec2 v = p-vec2(0.0,0.024);
    // Let the soft shadow extend past the bounds of the florets.
    float dome = oval(v,vec2(0.339,0.197));
    float occlusion = glow(dome+0.01,0.057)*ink(dome-0.161,0.086);
    vec3 c = base*(1.0-0.76*occlusion);
    if (abs(v.x)>0.493 || abs(v.y)>0.421) { return c; }
    float t = 6.2831853*fract(time);
    c = mix(c,vec3(0.065,0.008,0.002),ink(dome,0.022));
    vec2 summit = vec2(v.x,v.y-0.132+0.69*sq(v.x));
    float capR = length(summit*vec2(1.0,1.662));
    if (capR<0.265) { c = heart(c,v,a); }
    vec2 ray = vec2(1.0,0.0);
    float best = -1.0;
    float dist = 1.0;
    float param = 0.0;
    vec2 head = vec2(0.0);
    vec2 xy = vec2(0.0);
    float key = 0.0;
    float width = 0.0;
    float edge = 0.0;
    float aspect = 1.0;
    for (int m = 0; m<111; m++) {
        float seed = float(m);
        float r2 = 0.218+0.782*(seed+0.5)/111.0;
        vec2 uv = ray*sqrt(r2);
        ray = vec2(-0.73736888*ray.x-0.67549029*ray.y,0.67549029*ray.x-0.73736888*ray.y);
        vec2 root = vec2(0.302*uv.x,0.162*uv.y+0.041*(1.0-r2));
        vec2 d = v-root;
        if (abs(d.x)>0.173 || abs(d.y)>0.213) { continue; }
        if (d.y< -0.071 || abs(d.x)>0.067+0.105*abs(uv.x)) { continue; }
        float h = rnd(seed+359.0);
        vec2 axis = vec2(0.072*uv.x,0.064+0.052*uv.y-0.022*r2);
        float open = 0.845+0.34*opening+0.26*h;
        vec2 stem = axis*open;
        stem.x += 0.007*sin(3.0*t+12.0*h+uv.x*4.0);
        float s = sat(dot(d,stem)/dot(stem,stem));
        float size = 0.013+0.0085*h+0.012*r2;
        vec2 cup = (d-stem)/size;
        float rim = 0.833-0.202*uv.y-0.103*r2;
        cup.y /= rim;
        float outside = length(d-stem*s)-size*(0.51+0.39*s);
        float top = length(cup);
        float border = (top-1.0)*size*rim;
        if (min(outside,border)>a+0.003) { continue; }
        float scallop = cos(5.0*angleOf(cup)+21.0*h);
        float silhouette = min(outside,border-0.003*scallop);
        float z = 0.48-0.26*uv.y-0.194*r2+0.081*s+0.034*h-0.36*smoothstep(-a,a,silhouette);
        float above = smoothstep(0.159,0.226,capR);
        z -= 0.49*(1.0-above)*smoothstep(-0.521,-0.119,uv.y);
        if (z>best) {
            best = z;
            dist = silhouette;
            param = s;
            edge = dot(d-stem*s,vec2(stem.y,-stem.x))/(size*length(stem));
            head = cup;
            xy = uv;
            key = h;
            width = size;
            aspect = rim;
        }
    }
    if (best<0.0) { return c; }
    vec3 gold = shadeFloretCrown(head,xy,key,param,dist,edge,width,aspect,a);
    float cover = ink(dist,a)*smoothstep(0.0,0.124,best+0.024);
    float emergence = smoothstep(0.139,0.239,capR+0.012*key);
    cover *= mix(1.0,emergence,smoothstep(-0.67,-0.21,xy.y));
    gold += vec3(0.82,0.352,0.035)*glow(dist,0.0021)*sq(param)*sat(0.44+xy.y);
    return mix(c,gold,cover);
}

vec3 daisy(vec3 under, vec2 p, float a) {
    vec3 c = under;
    float stem = abs(p.x-0.17*p.y-0.08*sin(2.0*p.y))-0.046;
    vec3 green = mix(vec3(0.008,0.026,0.012),vec3(0.118,0.15,0.029),smoothstep(-0.031,0.055,stem));
    c = mix(c,green,ink(max(p.y,stem),a+0.042*abs(p.y)));
    if (abs(p.x)>1.68 || abs(p.y)>1.19) { return c; }
    c = corolla(c,p,a,0.0);
    c = corolla(c,p,a,1.0);
    vec2 disc = p*vec2(0.823,0.972);
    c = filaments(c,disc,0.87*a,1.0);
    c = capitulum(c,disc,0.87*a);
    return filaments(c,disc,0.87*a,-1.0);
}

// Moss grows on a set of rounded stones. Sample the same weathered
// surface for the silhouette, the local gradient and the damp hollows.
vec3 hummock(vec3 base, vec2 coord, float t) {
    if (coord.x>0.083 || coord.y>0.163) { return base; }
    vec2 p = coord+vec2(0.82,-0.07)+vec2(0.085*(travel-0.5),0.047*(altitude-0.5));
    vec3 c = base;
    for (int j = 0; j<7; j++) {
        float k = float(j);
        float rand = hashCell(ivec2(vec2(k,27.1)));
        float h = 0.143+0.214*rand;
        float lean = -0.08*rand+0.02*breeze+0.009*sin(3.0*t+7.0*rand);
        vec2 b = vec2(0.026*k-0.057,-0.423);
        vec2 v = p-b;
        float u = clamp(v.y/h,0.0,1.0);
        float shift = lean*u*u+0.063*u*(1.0-u);
        float width = (0.0051-0.0021*u)*(1.0+0.37*rand);
        float s = v.x-shift;
        float stem = length(vec2(s,v.y-u*h))-width;
        if (stem>0.057) { continue; }
        float blur = 0.0019+0.0041*rand;
        vec3 stemColor = vec3(0.043,0.019,0.004)+vec3(1.29,0.582,0.113)*glow(s-width,0.0011+blur*0.29);
        c = mix(c,stemColor,ink(stem,blur));
        vec2 bud = (v-vec2(lean,h))/(0.015+0.013*rand);
        bud.y += 0.26*bud.x;
        float g = noise2(bud*6.0);
        float d = length(bud*vec2(1.0,1.5))-0.77-0.41*g;
        vec3 cup = vec3(0.191,0.051,0.003)*(0.19+g)+vec3(1.06,0.58,0.19)*glow(d,0.16)*sat(bud.y+0.51+0.52*bud.x);
        cup += vec3(1.57,1.28,0.716)*sq(sq(g))*smoothstep(-0.52,0.48,bud.y);
        c = mix(c,cup,ink(d,blur*61.0));
    }
    if (p.x>0.516 && p.y> -0.481) { return c; }
    float coarse = 0.53*noise2(p*18.0)+0.31*noise2(p*46.0)+0.16*noise2(p*90.0);
    float medium = noise2(p*106.0);
    float grain = 0.36*medium+0.64*noise2(p*281.0);
    float cover = 0.065*(coarse-0.5)+0.016*medium+0.008*grain;
    // Extend the bank into damp leaf litter on tall frames.
    if (p.y< -0.46) {
        float rise = max(-p.y-0.49,0.0);
        float root = 0.16+0.236*smoothstep(0.0,0.44,rise)+0.083*sin(8.1*rise);
        float grade = p.x-root+0.32*(coarse-0.5)-0.042*(medium-0.5);
        float mask = ink(max(grade,p.y+0.545),0.021);
        float strata = noise2(vec2((p.x+0.08*coarse)*35.0,13.0*p.y));
        float damp = smoothstep(0.28,0.85,coarse+0.44*medium-0.29*grain);
        vec3 bed = mix(vec3(0.073,0.031,0.013),vec3(0.102,0.136,0.012),damp);
        bed *= (0.28+grain)*sq(0.19+strata)*(0.22+0.75*glow(grade,0.127));
        bed += vec3(0.78,0.417,0.084)*sq(medium)*sq(grain)*glow(grade+0.009,0.023);
        c = mix(c,bed,mask);
    }
    for (int j = 0; j<4; j++) {
        float k = float(j);
        vec2 b = vec2(0.072*k-0.064,-0.556-0.049*k+0.137*sin(1.1*k+0.39));
        vec2 radii = vec2(0.224-0.004*k,0.146+0.025*cos(k*3.1));
        vec2 q = (p-b)/radii;
        float rd = length(q);
        float d = (rd-1.0)*radii.y-cover;
        if (d>0.023) { continue; }
        vec3 normal = normalize(vec3(q,0.09+sqrt(sat(1.0-dot(q,q))))+vec3(0.57*(grain-0.45),0.69*(medium-0.58),0.14*coarse));
        float crest = sat(dot(normal,vec3(0.624,0.775,-0.076)));
        float leaf = smoothstep(0.35,0.77,coarse+0.43*q.y-0.22*medium);
        vec3 rock = mix(vec3(0.008,0.004,0.002),vec3(0.195,0.099,0.046),coarse*grain);
        rock += vec3(0.46,0.349,0.26)*glow(normal.x-0.61,0.094)*sq(crest)*sq(grain);
        vec3 moss = vec3(0.112,0.142,0.009)*sq(medium)+vec3(0.241,0.136,0.011)*grain;
        vec3 pebble = mix(rock,moss,leaf)*(0.14+1.35*sq(crest))*(0.5+grain);
        pebble += vec3(2.37,1.17,0.365)*sq(sq(grain))*crest*glow(d+0.014,0.031);
        float rim = glow(d,0.003)*crest;
        pebble += vec3(0.85,0.375,0.022)*rim;
        c *= 1.0-0.56*glow(d,0.012)*ink(d-0.018,0.005);
        c = mix(c,pebble,ink(d,0.0024+0.0014*k));
        float phi = angleOf(q)+0.007*sin(46.0*q.x);
        float station = phi*109.0+4.9*grain+1.7*medium;
        float id = floor(station);
        float seed = hashCell(ivec2(vec2(id,k)));
        float hair = abs(fract(station)-0.5)-0.169;
        float tips = ink(hair,0.31)*ink(d-0.019*seed,0.004)*smoothstep(-0.005,0.001,d);
        c = mix(c,vec3(1.41,0.714,0.133)*sq(crest)*seed,tips*leaf);
    }
    return c;
}

vec4 illustration(vec2 pixel) {
    vec2 p = meadow(pixel,1.0);
    float t = 6.2831853*fract(time);
    vec3 c = sampleScene(pixel);
    for (int j = 0; j<5; j++) {
        if (rigChanged()) { p = meadow(pixel,1.83-0.17*float(j)); }
        if (j>=3 && p.y> -0.47) { break; }
        float l = float(j);
        float freq = 4.4-0.85*min(2.71,l)+0.157*sin(l*8.1);
        vec2 q = p*vec2(freq,1.0)+vec2(0.71*l-0.32*travel,0.08*l);
        float id = floor(q.x);
        float h = hashCell(ivec2(vec2(id*3.0+19.0,l+28.0)));
        float scatter = hashCell(ivec2(vec2(id+214.0,l+75.0)));
        float s = 0.058+0.03*h+0.028*l;
        vec2 v = vec2((fract(q.x)-0.5)/freq,q.y+0.088+0.21*l-0.31*h+0.17*step(2.5,l)+0.256*(scatter-0.5));
        v.x += 0.018*sin(2.0*t+15.0*h+v.y*3.0)+0.012*breeze;
        float haze = (0.19+0.093*l)*ink(p.y+0.66*step(2.5,l)-0.49*(1.0-step(2.5,l)),0.138);
        vec2 head = spin(v/(s*(0.72+0.39*scatter)),0.648-h*1.237);
        float rim = oval(head,vec2(0.723,0.364));
        float soft = 0.29+0.54*focus;
        vec3 bud = mix(c,vec3(0.026,0.066,0.018),ink(max(head.y,abs(head.x)-0.052),0.32));
        float lobe = sin(9.0*angleOf(head)+h*43.0);
        bud = mix(bud,vec3(0.287,0.227,0.104)*(0.49+0.86*scatter),ink(rim-0.066*lobe,soft));
        bud = mix(bud,vec3(0.29,0.109,0.014),ink(length(head)-0.31,soft));
        c = mix(c,bud,haze*(1.0-smoothstep(0.39,0.5,abs(fract(q.x)-0.5))));
    }
    p = meadow(pixel,1.0);
    c = hummock(c,p,t);
    vec2 v = spin(p-flower(),-0.43+0.135*breeze);
    c = daisy(c,v/0.674,0.83*rigFov()*scaleView()/(magnification()*0.674)+0.0011*focus);
    vec2 shade = (p-thorax(t)+vec2(0.101,0.35))*vec2(3.47,6.2);
    c *= 1.0-0.53*exp(-dot(shade,shade))*(1.0-hover);
    p = meadow(pixel,0.77);
    if (p.y< -0.572) {
        float fall = smoothstep(0.598,1.34,-p.y);
        vec3 shadeLeaf = vec3(0.005,0.014,0.001);
        for (int i = 0; i<8; i++) {
            float k = float(i);
            float h = rnd(17.0+k);
            vec2 start = vec2(0.83-0.17*k,-1.27+0.19*h);
            vec2 axis = unit(0.61+1.74*h+0.047*sin(2.0*t+k));
            vec2 delta = p-start;
            float w = dot(delta,axis);
            float s = dot(delta,vec2(-axis.y,axis.x))-0.124*sin(w*4.0+12.0*h);
            float edge = oval(vec2(w,s),vec2(0.723,0.041+0.063*h));
            vec3 blade = shadeLeaf+vec3(0.129,0.157,0.016)*glow(s-0.024,0.034)*(0.51+0.42*cos(s*63.0));
            blade += vec3(0.254,0.175,0.035)*glow(edge,0.013)*sat(0.43+8.0*s);
            c = mix(c,blade,ink(edge,0.026+0.032*h)*fall);
        }
        c *= 1.0-0.42*fall;
    }
    return vec4(c,1.0);
}

// Long folds of turf carry the grass roots and the broken islands of moss.
vec3 turfPhase(vec2 p) {
    return vec3(dot(p,vec2(1.24,0.816)),dot(p,vec2(-2.61,2.294)),dot(p,vec2(5.29,3.713)));
}

float turfLevel(vec2 xz) {
    return -1.04+dot(vec3(0.063,0.036,0.018),sin(turfPhase(xz-vec2(0.39,1.0))));
}

float turfLight(vec2 p, float t) {
    vec2 wind = vec2(0.058*breeze*sin(2.0*t),0.041*breeze*cos(t));
    float shade = noise2(1.73*p+wind)+0.36*noise2(5.91*p+wind*2.11);
    float shaft = smoothstep(0.42,0.982,shade);
    // The broad head and the hummock cast soft pools of shade into the grass.
    float shadow = glow(length((p-vec2(0.047,0.568))*vec2(0.91,1.23)),0.365);
    shadow += 0.84*glow(length(p-vec2(-0.97,0.82)),0.33);
    return (0.18+sunlight*0.17+(0.24+1.09*sunlight)*shaft)*(1.0-0.61*sat(shadow));
}

// Sample a volume through the grass and pebbles. A rotated lattice keeps
// the fine fibres continuous around the shoulders of the stones.
vec3 turfFrame(vec3 p) {
    return vec3(dot(p,vec3(0.36,0.48,-0.8)),dot(p,vec3(-0.8,0.6,0.0)),dot(p,vec3(0.48,0.64,0.6)));
}

float turfGrain(vec3 p, float span) {
    if (span >= 0.79) { return 0.5; }
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f*f*(vec3(3.0)-2.0*f);
    vec2 cellStep = vec2(97.0,151.0);
    vec2 cell = i.xz+cellStep*i.y;
    vec2 ex = vec2(1.0,0.0);
    vec2 ez = vec2(0.0,1.0);
    float low = mix(mix(hashCell(ivec2(cell)),hashCell(ivec2(cell+ex)),f.x),
                    mix(hashCell(ivec2(cell+ez)),hashCell(ivec2(cell+ex+ez)),f.x),f.z);
    cell += cellStep;
    float high = mix(mix(hashCell(ivec2(cell)),hashCell(ivec2(cell+ex)),f.x),
                     mix(hashCell(ivec2(cell+ez)),hashCell(ivec2(cell+ex+ez)),f.x),f.z);
    float detail = 1.14*(1.0-smoothstep(0.143,0.79,span));
    return sat(0.5+detail*(mix(low,high,f.y)-0.5));
}

vec3 turfMoss(vec3 p, vec3 n, vec3 d, float t, float width, float stone) {
    vec3 q = turfFrame(p);
    vec3 r = turfFrame(q.zxy);
    float footprint = width/max(0.236,abs(dot(n,d)));
    float light = turfLight(p.xz,t);
    float coarse = turfGrain(6.11*q,6.11*footprint)+0.52*turfGrain(15.34*r+vec3(0.32),15.34*footprint);
    float medium = turfGrain(39.91*q+vec3(coarse),39.91*footprint);
    float fuzz = turfGrain(83.71*r+vec3(0.48*medium),83.71*footprint);
    float grit = turfGrain(165.83*q,165.83*footprint);
    float damp = smoothstep(0.41,1.16,coarse+0.51*medium-0.24*fuzz);
    vec3 nn = normalize(n+vec3(0.67*(fuzz-0.5),0.19*(grit-0.5),0.69*(medium-0.5)));
    float crest = sat(dot(nn,vec3(0.547,0.719,0.427)));
    float rim = sq(1.0-sat(dot(nn,-d)));
    vec3 earth = mix(vec3(0.021,0.009,0.003),vec3(0.085,0.051,0.018),medium);
    vec3 lichen = mix(vec3(0.019,0.033,0.004),vec3(0.169,0.147,0.011),sq(fuzz));
    float moss = sat(damp+stone*(0.42*n.y-0.251));
    vec3 bed = mix(earth,lichen,moss)*(0.46+0.77*medium+0.57*grit);
    float fibre = turfGrain(r*vec3(21.41,63.7,16.27)+vec3(coarse),63.7*footprint);
    bed *= 0.54+0.73*fibre+0.82*sq(fuzz);
    bed *= (0.29+1.06*sq(crest))*(0.62+0.55*stone);
    float dew = smoothstep(0.685,0.956,0.61*fuzz+0.39*grit);
    bed += vec3(1.41,0.643,0.119)*sq(dew)*sq(crest)*(0.33+0.82*rim);
    bed += vec3(0.63,0.289,0.021)*stone*rim*crest*(0.26+sq(grit));
    return bed*light;
}

// Petals share a slightly tilted disc with a shallow, raised honey centre.
// The ray is measured in the disc's flattened metric, including at its edge.
vec4 turfBud(vec2 q, float h, float aa, float light) {
    float r = length(q);
    float petal = 6.0+floor(6.0*h);
    float angle = angleOf(q)+h*13.0;
    float lobe = cos(petal*angle);
    float vein = sq(sat(0.5+0.5*lobe));
    float cut = r-0.851-0.183*lobe-0.032*sin(3.0*angle);
    float cover = ink(cut,aa+0.026);
    float throat = ink(r-0.346-0.024*lobe,aa+0.023);
    float tilt = sat(0.55+0.35*q.x+0.43*q.y);
    vec3 pearl = mix(vec3(0.969,0.782,0.497),vec3(1.027,0.383,0.014),smoothstep(0.51,0.64,h));
    pearl *= (0.48+0.37*vein+0.38*tilt)*(0.39+0.77*sat(r));
    pearl += vec3(1.29,0.815,0.294)*glow(cut,0.059+0.44*aa)*tilt;
    float pin = noise2(q*12.6+vec2(38.2*h));
    vec3 honey = mix(vec3(0.214,0.051,0.002),vec3(1.131,0.526,0.011),pin);
    honey += vec3(2.09,1.267,0.238)*glow(length(q-vec2(0.087,0.127)),0.102)*pollen;
    return vec4(mix(pearl,honey,throat)*light,cover);
}

vec4 turfView(vec3 under, vec3 o, vec3 d, float t, float a) {
    float down = -d.y;
    float lift = max(0.0,o.y);
    float farT = 10.8+lift;
    if (down*farT <= o.y+0.638) { return vec4(under,1000.0); }
    float reach = min(farT,(o.y+1.16)/down);
    float depth = 1000.0;
    vec3 color = under;
    float ground = (o.y+0.922)/down;
    vec3 amplitudes = vec3(0.063,0.036,0.018);
    vec3 freq = turfPhase(d.xz);
    float bend = dot(amplitudes,freq*freq);
    float gap = 1.0;
    // Bound the curvature along this ray. A quadratic step approaches
    // the first contact even when looking along a fold in the meadow.
    for (int i = 0; i < 14; i++) {
        if (ground >= reach) { break; }
        vec3 p = o+d*ground;
        vec3 phase = turfPhase(p.xz-vec2(0.39,1.0));
        gap = p.y+1.04-dot(amplitudes,sin(phase));
        if (gap < 0.00031) { break; }
        float closing = down+dot(amplitudes*freq,cos(phase));
        ground += 1.996*gap/max(0.0001,closing+sqrt(closing*closing+2.0*bend*gap));
    }
    if (ground < reach && gap < 0.021) {
        vec3 p = o+d*ground;
        vec2 e = vec2(0.013,0.0);
        vec3 n = normalize(vec3(turfLevel(p.xz-e)-turfLevel(p.xz+e),0.026,turfLevel(p.xz-e.yx)-turfLevel(p.xz+e.yx)));
        float fade = (1.0-smoothstep(3.61+lift,farT,ground))*(1.0-smoothstep(0.0,0.021,gap));
        vec3 bed = turfMoss(p,n,d,t,a*ground,0.0);
        color = mix(color,bed,fade);
        if (fade>0.02) { depth = ground; }
    }

    // Rounded pebbles skirt the base of the tall moss mound.
    vec3 mound = vec3(-0.82,-0.967,1.0)-o;
    vec3 chord = mound-d*clamp(dot(mound,d),0.0,min(depth,reach));
    if (dot(chord,chord) < 1.12) {
        for (int i = 0; i < 6; i++) {
            vec3 c = vec3(-1.481,-0.954,1.048);
            vec3 r = vec3(0.206,0.203,0.244);
            if (i == 1) { c = vec3(-1.572,-0.994,0.823); r = vec3(0.141,0.12,0.125); }
            if (i == 2) { c = vec3(-1.374,-1.02,1.256); r = vec3(0.116,0.151,0.146); }
            if (i == 3) { c = vec3(-0.924,-1.019,1.634); r = vec3(0.251,0.197,0.182); }
            if (i == 4) { c = vec3(-0.649,-1.015,1.561); r = vec3(0.117,0.127,0.108); }
            if (i == 5) { c = vec3(-0.692,-1.026,0.414); r = vec3(0.24,0.135,0.142); }
            vec3 v = d/r;
            vec3 b = (o-c)/r;
            float k = -dot(v,b)/dot(v,v);
            vec3 off = b+v*k;
            float disc = 1.0-dot(off,off);
            if (disc < -0.41 || k <= 0.0) { continue; }
            float aa = min(0.019,0.00037+0.92*a*k);
            float border = disc/max(1.0,2.0*length(off/r));
            if (border < -aa-0.003) { continue; }
            float nearT = k-sqrt(max(0.0,disc)/dot(v,v));
            if (nearT <= 0.0 || nearT >= depth) { continue; }
            vec3 p = o+nearT*d;
            vec3 n = normalize((p-c)/(r*r));
            float fuzz = turfGrain(turfFrame(p)*92.8,92.8*a*nearT);
            float edge = smoothstep(-aa,aa,border+0.0051*(fuzz-0.5));
            vec3 pebble = turfMoss(p,n,d,t,a*nearT,1.0);
            color = mix(color,pebble,edge);
            if (edge > 0.31) { depth = nearT; }
        }
    }

    // Sweep the ray's footprint across the grass roots. The interval expands
    // by the reach of a bent blade so tufts overlap across cell boundaries.
    float front = (o.y+0.638)/down;
    float endT = min(min(reach,depth),6.61+lift);
    if (front >= endT) { return vec4(color,depth); }
    vec2 start = o.xz+d.xz*front;
    vec2 finish = o.xz+d.xz*endT;
    bool swapAxes = abs(d.z)>abs(d.x);
    if (swapAxes) { start = start.yx; finish = finish.yx; }
    float slope = 0.0;
    if (abs(finish.x-start.x)>0.000001) { slope = (finish.y-start.y)/(finish.x-start.x); }
    float lo = min(start.x,finish.x);
    float hi = max(start.x,finish.x);
    float pitch = 0.171;
    float pad = 0.151;
    float row = floor((lo-pad)/pitch);
    vec4 nearer = vec4(0.0);
    vec4 behind = vec4(0.0);
    float nearS = 1000.0;
    float backS = 1000.0;
    float flatInv = 1.0/max(1e-8,dot(d.xz,d.xz));
    for (int ix = 0; ix < 39; ix++) {
        float x = row+float(ix);
        if (x*pitch > hi+pad) { break; }
        float y0 = start.y+(max(lo,x*pitch-pad)-start.x)*slope;
        float y1 = start.y+(min(hi,x*pitch+pitch+pad)-start.x)*slope;
        float col = floor((min(y0,y1)-pad)/pitch);
        for (int iy = 0; iy < 7; iy++) {
            float y = col+float(iy);
            if (y*pitch > max(y0,y1)+pad) { break; }
            vec2 cell = vec2(x,y);
            if (swapAxes) { cell = cell.yx; }
            float h = hashCell(ivec2(cell));
            float seed = hashCell(ivec2(cell+vec2(131.0,77.0)));
            vec2 xz = (cell+vec2(0.026)+0.948*vec2(h,seed))*pitch;
            vec2 delta = xz-o.xz;
            vec2 ahead = delta-d.xz*clamp(dot(delta,d.xz)*flatInv,front,endT);
            if (dot(ahead,ahead) > sq(pad)) { continue; }
            vec3 root = vec3(xz.x,turfLevel(xz)-0.008,xz.y)-o;
            vec3 mid = root+vec3(0.0,0.111,0.0);
            float at = dot(mid,d);
            vec3 rel = mid-d*at;
            if (dot(rel,rel)>0.0289 || at>backS+0.166) { continue; }
            float tuft = hashCell(ivec2(cell+vec2(59.0,103.0)));
            float patchLight = turfLight(xz,t);
            float cluster = noise2(xz*1.57+vec2(8.1,0.14));
            float gust = sin(2.0*t+dot(xz,vec2(2.8,-2.19))+0.83*seed);
            vec2 wind = vec2(0.018*gust+0.011,0.008*cos(3.0*t-2.7*xz.x))*breeze;
            float reachY = 0.12+0.085*seed+0.018*h;
            vec2 lean = wind+0.037*(vec2(seed,tuft)-vec2(0.5));
            vec3 stem = vec3(lean.x,reachY,lean.y);
            bool bud = tuft < 0.051+0.488*smoothstep(0.29,0.86,cluster);
            float tall = 0.54+0.53*tuft+0.19*cluster;
            vec2 axis = unit(6.2831853*h);
            vec3 rootQ = root-d*dot(d,root);
            for (int j = 0; j < 7; j++) {
                if (j>=5 && !bud) { break; }
                float id = float(j);
                float key = fract(7.89*tuft+id*(0.694+0.171*seed));
                vec3 paint = vec3(0.0);
                float alpha = 0.0;
                float s = 0.0;
                if (j == 6) {
                    vec3 crown = root+stem;
                    vec3 up = normalize(vec3(0.82*(h-0.39),1.0,0.91*(seed-0.42)));
                    vec3 tangent = normalize(vec3(up.y,-up.x,0.0));
                    float dn = dot(up,d);
                    s = (dot(crown,d)+28.0*dot(crown,up)*dn)/(1.0+28.0*dn*dn);
                    vec3 q = d*s-crown;
                    float radius = (0.027+0.033*key)*(0.68+0.43*opening);
                    float aa = min(0.89,(0.76*a*s+0.0037*focus*abs(s-1.0))/radius);
                    vec2 budQ = vec2(dot(q,tangent),dot(q,cross(tangent,up)))/radius;
                    float thick = 5.29*dot(q,up)/radius;
                    float rr = sqrt(dot(budQ,budQ)+sq(thick));
                    if (rr > 1.12+aa) { continue; }
                    vec4 flowerHead = turfBud(budQ,h,aa,patchLight*(0.71+0.4*seed));
                    alpha = flowerHead.a*ink(rr-1.02,0.19+aa);
                    paint = flowerHead.rgb;
                } else {
                    float lengthY = (0.049+0.089*key)*tall;
                    vec2 spill = axis*(0.024+0.071*(1.0-key))+wind;
                    axis = vec2(-0.73736888*axis.x-0.67549029*axis.y,0.67549029*axis.x-0.73736888*axis.y);
                    vec3 tip = vec3(spill.x,lengthY,spill.y);
                    if (j == 5) { tip = stem; }
                    vec3 knee = tip*vec3(0.263,0.691,0.263);
                    vec3 ab = knee-d*dot(knee,d);
                    vec3 bc = tip-d*dot(tip,d)-ab;
                    float u0 = sat(-dot(rootQ,ab)/max(1e-9,dot(ab,ab)));
                    float u1 = sat(-dot(rootQ+ab,bc)/max(1e-9,dot(bc,bc)));
                    vec3 q0 = rootQ+ab*u0;
                    vec3 q1 = rootQ+ab+bc*u1;
                    float u = 0.5*u0;
                    vec3 arc = knee*u0;
                    vec3 offset = q0;
                    if (dot(q1,q1)<dot(q0,q0)) { u = 0.5+0.5*u1; arc = mix(knee,tip,u1); offset = q1; }
                    s = dot(root+arc,d);
                    float width = (0.0061+0.0096*key)*(0.55+2.25*u)*(1.0-0.989*u);
                    if (j == 5) { width = 0.0032; }
                    float aa = 0.00054+0.71*a*s+0.0047*focus*abs(s-1.0);
                    float dist = length(offset);
                    if (dist >= width+aa) { continue; }
                    alpha = ink(dist-width,aa)*min(1.0,1.61*width/aa);
                    float rib = glow(dist,0.218*width+0.23*aa);
                    float silver = glow(dist-width,0.153*width+0.21*aa);
                    float warm = sat(0.48*cluster+0.59*key+0.33*tuft-0.31);
                    paint = mix(vec3(0.009,0.035,0.003),vec3(0.132,0.151,0.009),warm);
                    paint = mix(paint,vec3(0.317,0.137,0.012),smoothstep(0.73,0.97,warm));
                    paint *= (0.18+1.57*u)*(0.69+0.76*rib+0.35*silver);
                    paint += vec3(0.339,0.234,0.028)*silver*sq(u)*(0.26+0.74*seed);
                    paint += vec3(1.49,0.986,0.351)*glow(u-0.927,0.037)*sq(sq(tuft))*rib;
                    paint *= patchLight;
                }
                if (s<front || s>=endT || s>=backS) { continue; }
                alpha *= 1.0-smoothstep(2.67+lift,6.61+lift,s);
                if (alpha < 0.015) { continue; }
                if (s<nearS) {
                    backS = nearS;
                    behind = nearer;
                    nearS = s;
                    nearer = vec4(paint,alpha);
                } else {
                    backS = s;
                    behind = vec4(paint,alpha);
                }
            }
        }
    }
    color = mix(color,behind.rgb,behind.a);
    color = mix(color,nearer.rgb,nearer.a);
    if (behind.a>0.31) { depth = backS; }
    if (nearer.a>0.31) { depth = nearS; }
    return vec4(color,depth);
}

// Cushion moss hugs the pebbles. Trace its slender sporophytes along
// their actual stalks so they open up when viewed from behind.
vec4 stoneMoss(vec4 bg, vec3 o, vec3 d, float t, float px) {
    float m = magnification();
    vec3 centre = studyPoint(vec2(-0.82,0.07)-vec2(0.085*(travel-0.5),0.047*(altitude-0.5)),1.0);
    vec3 ro = (o-centre)/m;
    vec3 mid = ro+vec3(-0.07,0.55,0.0);
    float closest = max(0.0,-dot(mid,d));
    if (length(mid+d*closest)>1.28) { return bg; }
    vec3 c = bg.rgb;
    float depth = bg.a/m;
    vec3 light = normalize(vec3(0.59,0.78,-0.29));
    for (int j = 0; j<9; j++) {
        float k = float(j);
        vec3 root = vec3(0.072*k-0.064,-0.556-0.049*k+0.137*sin(1.1*k+0.39),0.086*sin(k*3.79));
        vec3 radius = vec3(0.224-0.004*k,0.146+0.025*cos(k*3.1),0.207+0.047*cos(k*5.1));
        if (j>=4) {
            root = vec3(0.13*cos(k*3.1),-1.39,0.13*sin(k*2.4));
            radius = vec3(0.235,0.745,0.241);
        }
        vec3 origin = (ro-root)/radius;
        vec3 dir = d/radius;
        float b = dot(origin,dir);
        float det = b*b-dot(dir,dir)*(dot(origin,origin)-1.0);
        if (det<=0.0) { continue; }
        float h = (-b-sqrt(det))/dot(dir,dir);
        if (h<0.0 || h>=depth) { continue; }
        vec3 p = ro+h*d;
        vec3 n = normalize((p-root)/(radius*radius));
        vec3 u = turfFrame(p);
        // Filter the fine filaments independently of the broad turf. Their
        // highest tips stay visible even along the grazing silhouette.
        float footprint = 0.18*h*px/max(0.48,abs(dot(n,d)));
        float tufts = 0.53*turfGrain(u*18.0,18.0*footprint)+0.31*turfGrain(u*46.0,46.0*footprint)+0.16*turfGrain(u*90.0,90.0*footprint);
        float grain = 0.37*turfGrain(u*81.0,81.0*footprint)+0.63*turfGrain(u*191.0,191.0*footprint);
        float hairs = turfGrain(u*237.0,237.0*footprint);
        grain = sat(0.5+1.36*(grain-0.5)+0.79*(hairs-0.5));
        float tips = sq(grain)*smoothstep(-0.16,0.41,n.y);
        vec3 normal = normalize(n+vec3(0.61*(grain-0.46),0.5*(tufts-0.45),0.11));
        float crest = sat(dot(normal,light));
        vec3 moss = vec3(0.128,0.172,0.017)*sq(tufts)+vec3(0.216,0.165,0.009)*grain;
        vec3 rock = mix(vec3(0.009,0.005,0.003),vec3(0.184,0.091,0.041),tufts*grain);
        float cover = smoothstep(0.19,0.77,tufts+0.41*n.y-0.22*grain);
        vec3 pebble = mix(rock,moss,cover)*(0.12+1.72*sq(crest))*(0.41+grain);
        pebble += vec3(1.91,0.93,0.27)*sq(tips)*crest*sq(1.0-sat(-dot(n,d)));
        pebble += vec3(0.94,0.63,0.092)*cover*sq(crest)*smoothstep(0.65,0.97,hairs);
        c = pebble;
        depth = h;
    }
    for (int j = 0; j<7; j++) {
        float k = float(j);
        float mossSeed = hashCell(ivec2(vec2(k,27.1)));
        float height = 0.143+0.214*mossSeed;
        float lean = -0.08*mossSeed+0.02*breeze+0.009*sin(3.0*t+7.0*mossSeed);
        vec3 base = vec3(0.026*k-0.057,-0.444,0.047*sin(11.74*k));
        vec3 axis = vec3(lean,height+0.021,0.027*cos(12.37*k));
        vec3 v = ro-base;
        float w = dot(axis,d);
        float u = sat((dot(v,axis)-dot(v,d)*w)/max(0.000001,dot(axis,axis)-w*w));
        float h = dot(axis*u-v,d);
        if (h>0.0 && h<depth) {
            float width = (0.0051-0.0021*u)*(1.0+0.37*mossSeed);
            float r = length(v+d*h-axis*u)-width;
            float a = 0.002+0.006*mossSeed+h*px;
            c = mix(c,vec3(0.057,0.026,0.002)+vec3(0.71,0.341,0.081)*glow(r,0.52*a),ink(r,a));
            if (r<0.0) { depth = h; }
        }
        float head = -dot(v-axis,d);
        if (head>0.0 && head<depth+0.017) {
            vec3 q = (v+d*head-axis)/(0.015+0.013*mossSeed);
            float g = noise2(q.xy*6.0+vec2(k));
            float r = length(q*vec3(1.0,1.48,1.0))-0.77-0.41*g;
            vec3 cup = vec3(0.191,0.051,0.003)*(0.19+g)+vec3(1.06,0.58,0.19)*glow(r,0.16)*sat(q.y+0.51+0.52*q.x);
            cup += vec3(1.57,1.28,0.716)*sq(sq(g))*smoothstep(-0.52,0.48,q.y);
            c = mix(c,cup,ink(r,0.16+29.0*head*px));
            if (r<0.0) { depth = min(depth,head); }
        }
    }
    return vec4(c,depth*m);
}

struct BloomLayers {
    vec4 solid;
    vec4 nearEdge;
    vec4 midEdge;
    vec4 farEdge;
    vec3 order;
};

// Keep partial coverage separate from opaque depth. An antialiased edge
// can transmit another petal, bract or stamen behind it at the same pixel.
BloomLayers bloomCover(BloomLayers stack, vec3 color, float depth, float alpha) {
    BloomLayers s = stack;
    if (depth>=s.solid.w || alpha<=0.0001) { return s; }
    if (alpha>=0.9999) {
        s.solid = vec4(color,depth);
        return s;
    }
    vec4 layer = vec4(color,alpha);
    if (depth<s.order.x) {
        s.farEdge = s.midEdge;
        s.midEdge = s.nearEdge;
        s.nearEdge = layer;
        s.order = vec3(depth,s.order.xy);
    } else if (depth<s.order.y) {
        s.farEdge = s.midEdge;
        s.midEdge = layer;
        s.order = vec3(s.order.x,depth,s.order.y);
    } else if (depth<s.order.z) {
        s.farEdge = layer;
        s.order = vec3(s.order.xy,depth);
    }
    return s;
}

vec4 bloomComposite(BloomLayers s) {
    vec4 result = s.solid;
    for (int i = 2; i>=0; i--) {
        float dist = s.order[i];
        if (dist>=s.solid.w) { continue; }
        vec4 layer = s.nearEdge;
        if (i==1) { layer = s.midEdge; }
        if (i==2) { layer = s.farEdge; }
        float depth = result.w;
        if (depth>=1000.0 || layer.w>=0.5) { depth = dist; }
        result = vec4(mix(result.rgb,layer.rgb,layer.w),depth);
    }
    return result;
}

// The lifted face points upward and toward the original eye. Work in
// radial coordinates on that face, leaving the ray parameter unchanged.
vec3 bloomSpace(vec3 p) {
    float det = 0.52+0.68/2.06;
    return vec3(p.x,(p.z+0.68*p.y)/det,(0.52*p.y-p.z/2.06)/det);
}
vec3 bloomPoint(vec3 p) {
    return vec3(p.x,p.y/2.06+p.z,0.52*p.y-0.68*p.z);
}
vec3 bloomNormal(vec3 v) {
    float det = 0.52+0.68/2.06;
    return normalize(vec3(v.x,(0.68*v.y+0.52*v.z)/det,(v.y-v.z/2.06)/det));
}

// The second component is signed distance to the silhouette.
vec2 bloomSphere(vec3 p, vec3 d, float r) {
    float inv = 1.0/max(1e-9,dot(d,d));
    float mid = -dot(p,d)*inv;
    float gap = length(p+d*mid);
    float h = sqrt(max(0.0,(r-gap)*(r+gap))*inv);
    float t = mid-h;
    if (t<=0.0001) { t = mid+h; }
    if (t<=0.0001) { return vec2(1000.0); }
    return vec2(t,gap-r);
}

vec3 bloomTube(vec3 p, vec3 d, vec3 span, float r) {
    float inv = 1.0/max(1e-9,dot(span,span));
    float along = dot(p,span)*inv;
    float speed = dot(d,span)*inv;
    vec3 v = d-span*speed;
    vec2 hit = bloomSphere(p-span*along,v,r);
    float u = along+hit.x*speed;
    if (dot(v,v)<1e-8 || u<0.0 || u>1.0) {
        vec2 lo = bloomSphere(p,d,r);
        vec2 hi = bloomSphere(p-span,d,r);
        if ((lo.y<=0.0 && hi.y<=0.0 && lo.x<hi.x) || (max(lo.y,hi.y)>0.0 && lo.y<hi.y)) {
            return vec3(lo,0.0);
        }
        return vec3(hi,1.0);
    }
    return vec3(hit,u);
}

// A continuous curved stem enters the green receptacle behind the disc.
BloomLayers bloomStem(BloomLayers bg, vec3 o, vec3 d, float a) {
    BloomLayers best = bg;
    vec3 p = vec3(0.0,0.0,0.015);
    for (int i = 1; i<=13; i++) {
        float y = -2.22*float(i)/13.0;
        vec3 endP = vec3(0.17*y+0.08*sin(2.0*y),y,0.015-0.066*sin(2.2*y));
        float radius = 0.046-0.005*y;
        vec3 hit = bloomTube(o-p,d,endP-p,radius);
        float blur = min(0.047,a*hit.x+0.014*abs(y)*focus);
        if (hit.x<best.solid.w && hit.y<blur) {
            vec3 point = o+hit.x*d;
            vec3 n = normalize(point-mix(p,endP,hit.z));
            float angle = angleOf(n.xz);
            float veins = 0.5+0.5*cos(19.0*angle+0.77*sin(2.1*point.y+angle));
            float seed = noise2(vec2(14.0*angle,6.8*point.y));
            float sun = sat(0.43+0.57*dot(n,vec3(0.62,0.49,0.61)));
            vec3 green = mix(vec3(0.008,0.026,0.012),vec3(0.118,0.15,0.029),sun);
            green *= (0.68+0.35*seed+0.17*veins)*(0.57+0.43*smoothstep(0.0,0.55,-point.y));
            green += vec3(0.22,0.14,0.028)*glow(hit.y,0.007)*sun*(0.31+sunlight);
            best = bloomCover(best,green,hit.x,ink(hit.y,blur));
        }
        p = endP;
    }
    return best;
}

// Separate overlapping bracts run from the stem into the bases of the rays.
BloomLayers bloomCalyx(BloomLayers bg, vec3 o, vec3 d, float a) {
    BloomLayers best = bg;
    vec3 radii = vec3(0.337,0.336,0.123);
    vec3 core = vec3(0.0,0.0,-0.052);
    vec2 contact = bloomSphere((o-core)/radii,d/radii,1.0);
    if (contact.x<best.solid.w && contact.y<0.0) {
        vec3 p = o+d*contact.x-core;
        vec3 n = bloomNormal(p/(radii*radii));
        float seed = noise2(p.xy*84.0);
        float sun = sat(0.38+0.62*dot(n,vec3(0.47,0.78,0.41)));
        vec3 green = mix(vec3(0.013,0.027,0.004),vec3(0.212,0.192,0.039),sun);
        best = bloomCover(best,green*(0.65+0.56*seed),contact.x,1.0);
    }
    for (int i = 0; i<17; i++) {
        float j = float(i);
        float key = rnd(j+179.0);
        vec2 axis = unit(6.2831853*j/17.0+0.029*key);
        vec3 lengthwise = vec3(axis*0.917,0.399);
        vec3 crosswise = vec3(-axis.y,axis.x,0.0);
        vec3 up = vec3(axis*(-0.399),0.917);
        vec3 rel = o-vec3(0.218*axis,-0.116+0.009*key);
        vec3 size = vec3(0.178+0.081*key,0.069+0.011*key,0.024);
        vec3 r = vec3(dot(rel,lengthwise),dot(rel,crosswise),dot(rel,up))/size;
        vec3 v = vec3(dot(d,lengthwise),dot(d,crosswise),dot(d,up))/size;
        vec2 hit = bloomSphere(r,v,1.0);
        float blur = min(0.39,a*hit.x/0.047);
        if (hit.x>=best.solid.w || hit.y>blur) { continue; }
        vec3 p = r+v*hit.x;
        vec3 g = p/size;
        vec3 n = bloomNormal(lengthwise*g.x+crosswise*g.y+up*g.z);
        float sun = sat(0.47+0.51*dot(n,vec3(0.41,0.73,0.55)));
        float rib = glow(p.y-0.12*sin(3.1*p.x),0.061);
        float vein = 0.5+0.5*cos(37.0*p.y+2.1*p.x);
        float seed = noise2(vec2(8.71*p.x,18.91*p.y)+vec2(j));
        vec3 color = mix(vec3(0.021,0.041,0.007),vec3(0.29,0.27,0.047),sun);
        color *= (0.51+0.23*vein+0.41*seed)*(0.65+0.28*p.x);
        color += vec3(0.37,0.237,0.044)*(0.27+0.73*sun)*(0.56*rib+glow(hit.y,0.093));
        best = bloomCover(best,color,hit.x,ink(hit.y,blur));
    }
    return best;
}

// Evaluate the same midrib, veins, pollen and nectar as the authored face
// at the actual intersection, with transmitted light on the reverse.
vec3 bloomSilk(vec2 axis, float key, float seed, float sway, float k, float u, float y, float width, float tip, float d, float a, float top, vec3 n) {
    float dropRadius = 0.015 + 0.029 * sq(rnd(key + 314.0));
    vec2 drop = dewPoint(vec2(u, y), key, dropRadius);
    vec2 tiny = (drop - vec2(1.36, 0.67)) * 2.73;
    float condensation = top * k * step(0.32, rnd(key + 77.0));
    float side = y / width;
    side -= 0.31 * drop.y * sat(1.0 - dot(drop, drop)) * condensation;
    float creases = side + 0.032 * sin(9.0 * u + 9.0 * side + key) + 0.017 * sin(17.0 * u + 17.0 * side);
    float ribs = 16.1 * creases + 0.6 * sin(6.0 * u + key);
    float veil = noise2(vec2(13.1 * creases + seed * 31.0, 7.7 * u));
    float gills = 0.42 * sin(ribs) + 0.27 * sin(2.37 * ribs + seed) + 0.17 * sin(4.73 * ribs + 11.0 * u);
    float fold = cos(4.0 * side) - 0.34 * cos(8.0 * side);
    float tilt = 0.51 * axis.y + 0.36 * axis.x + 0.14 * sway;
    float bounce = 0.38 + 0.25 * tilt + 0.16 * k + 0.07 * seed + 0.18 * tip;
    float scatter = sat(bounce + 0.088 * gills + 0.095 * fold - 0.12 * side * axis.x);
    vec3 ivory = mix(vec3(0.201, 0.148, 0.079), vec3(0.78, 0.676, 0.53), sq(scatter));
    ivory += vec3(0.24, 0.215, 0.175) * scatter + vec3(0.125, 0.092, 0.044) * veil;
    float tipLight = sat(0.48 + 0.66 * tilt + 0.34 * sunlight);
    ivory += vec3(0.36, 0.325, 0.23) * sq(tipLight) * smoothstep(0.24, 1.0, u);
    // Delicate warm honey-amber nectar guides near the golden capitulum throat.
    float guide = abs(creases) - 0.43 * smoothstep(0.05, 0.73, u);
    float branch = abs(fract(guide * 3.18 + 0.5) - 0.5);
    float vein = glow(branch, 0.081) + 0.71 * glow(creases, 0.062);
    float throat = sat(1.0 - 2.05 * u + 0.22 * veil + 0.08 * sin(ribs) + 0.06 * seed);
    vec3 honeyThroat = mix(vec3(0.48, 0.24, 0.032), vec3(0.92, 0.64, 0.18), sat(2.2 * u + 0.20 * gills));
    honeyThroat += vec3(0.42, 0.28, 0.06) * sq(veil) * vein;
    vec3 blade = mix(ivory, honeyThroat, throat * 0.78);
    // Subtle warm translucent vein grooves and silky surface micro-striations.
    float occlusion = smoothstep(0.09,0.75,u+0.16*side);
    blade *= vec3(0.728,0.596,0.428)*(0.398+0.602*occlusion)*(0.68+0.41*sat(0.65+fold-side*axis.x));
    blade *= 1.0 - 0.14 * vein * (0.35 + 0.65 * throat);
    blade += vec3(0.26, 0.19, 0.07) * glow(guide, 0.116) * sq(sat(1.25 - u)) * (0.45 + 0.55 * sunlight);
    blade += vec3(0.32, 0.28, 0.18) * (0.25 + 0.65 * tipLight) * glow(creases, 0.034);
    float filament = 0.5 + 0.5 * cos(81.0 * creases + 0.4 * sin(ribs * 4.0));
    float skin = noise2(vec2(63.0 * creases + 3.0 * sin(14.0 * u), 73.0 * u + key));
    blade *= 0.80 + 0.14 * filament + 0.08 * veil + 0.13 * skin;
    float rim = glow(d, 0.006)+0.44*glow(d+0.023,0.012)*sq(veil);
    blade += vec3(1.62, 1.04, 0.46) * rim * (0.18 + 0.64 * tipLight) * sat(1.74 * u);
    blade *= 0.55 + 0.35 * k;
    if (top > 0.5 && k > 0.5 && d < 0.0) {
        vec2 local = vec2(u * 0.93, y) + vec2(1.79, 3.83) * seed;
        float amount = pollen * sq(sat(1.18 - u)) * (0.28 + 1.08 * veil);
        blade = dusting(blade, local, 0.055, amount, 0.46 + 0.62 * tipLight, a);
    }
    if (condensation > 0.0 && d < 0.0) {
        vec2 sunVec = vec2(0.471 * axis.x + 0.882 * axis.y, 0.882 * axis.x - 0.471 * axis.y);
        blade = nectar(blade, drop, sunVec, a / dropRadius);
        blade = nectar(blade, tiny, sunVec, 2.73 * a / dropRadius);
    }
    float sun = sat(0.47+0.53*dot(n,vec3(0.49,0.82,0.28)));
    vec3 back = blade*vec3(0.76,0.69,0.61)*(0.72+0.36*sun);
    back += vec3(0.23,0.16,0.054)*(0.13+0.29*vein+0.55*glow(creases,0.098))*sat(1.39-u);
    return mix(back,blade*(0.84+0.27*sun),top);
}

vec2 bloomRoots(float qa, float qb, float qc) {
    if (abs(qa)<1e-7) {
        if (abs(qb)<1e-7) { return vec2(10000.0); }
        return vec2(-qc/qb,10000.0);
    }
    float disc = qb*qb-4.0*qa*qc;
    if (disc<0.0) { return vec2(10000.0); }
    float r = sqrt(disc);
    if (qb<0.0) { r = -r; }
    float q = -0.5*(qb+r);
    if (abs(q)<1e-8) { return vec2(-0.5*qb/qa,10000.0); }
    return vec2(q/qa,qc/q);
}

// Intersect a curled, cupped quadratic patch for each blade. Both
// crossings matter when a petal folds back in front of its own tip.
BloomLayers bloomRays(BloomLayers bg, vec3 o, vec3 d, float mid, float a, float t) {
    BloomLayers best = bg;
    vec3 start = o+mid*d;
    for (int j = 0; j<30; j++) {
        float k = step(16.5,float(j));
        float count = 17.0-4.0*k;
        float offset = 0.026+0.246*k+0.039*sin(t*2.0);
        float idx = float(j)-17.0*k;
        float key = idx+87.0*k;
        float seed = rnd(key+27.0);
        float sway = sin(3.0*t+seed*21.0);
        vec2 axis = unit(6.2831853*idx/count+offset+0.047*(seed-0.5));
        vec2 tangent = vec2(-axis.y,axis.x);
        float reach = 0.974+0.261*seed+0.184*opening-0.229*k+0.044*breeze*sway+0.09*max(0.0,-axis.x);
        float inv = 1.0/(reach-0.189);
        float u0 = (dot(start.xy,axis)-0.189)*inv;
        float du = dot(d.xy,axis)*inv;
        float lean = 0.122*(seed-0.5)+0.023*sway;
        float v0 = dot(start.xy,tangent)-lean*u0;
        float dv = dot(d.xy,tangent)-lean*du;
        float lift = -0.024+0.062*k+0.012*(seed-0.5);
        float rise = 0.089+0.071*(seed-0.5)+0.037*sway;
        float curl = -0.127+0.094*(seed-0.5)+0.053*k+0.021*breeze*sway;
        float sag = 0.126-0.065*k-0.0354*ink(axis.y+0.041,0.28);
        float cup = 0.68+0.73*seed;
        float qa = sag*sq(d.x)-curl*sq(du)-cup*sq(dv);
        float qb = d.z+2.0*sag*start.x*d.x-(rise+2.0*curl*u0)*du-2.0*cup*v0*dv;
        float qc = start.z-lift+sag*sq(start.x)-u0*(rise+curl*u0)-cup*sq(v0);
        vec2 roots = bloomRoots(qa,qb,qc);
        for (int face = 0; face<2; face++) {
            float stepT = roots[face];
            float dist = mid+stepT;
            if (dist<=0.0001 || dist>=best.solid.w) { continue; }
            float u = u0+du*stepT;
            if (u<0.0 || u>1.06) { continue; }
            vec3 q = start+stepT*d;
            float bend = sq(u)*lean+0.036*sin(5.0*u+seed*12.0);
            float y = dot(q.xy,tangent)-bend;
            float tip = smoothstep(0.61,1.0,u);
            float width = (0.166+0.044*k+0.025*seed)*(0.52+0.68*u);
            if (abs(y)>width+0.063) { continue; }
            float split = 0.055*glow(y-0.007,0.014)+0.026*glow(abs(y)-0.083,0.011);
            float endU = 1.0-tip*(split+0.006*sin(87.0*y+key)+0.002*cos(159.0*y));
            float arc = 2.0*u/endU-1.0;
            float edge = (length(vec2(arc,y/width))-1.0)*width*(1.0+0.84*tip);
            float aa = min(0.037,a*dist);
            float blur = aa+0.033*focus*sat(1.61*q.y)+0.012*tip+(1.0-k)*0.012;
            if (edge>=blur) { continue; }
            float lateral = 2.0*cup*(v0+dv*stepT);
            vec2 grad = vec2(2.0*sag*q.x,0.0)-axis*inv*(rise+2.0*curl*u-lean*lateral)-tangent*lateral;
            vec3 normal = vec3(grad,1.0);
            float top = 1.0-step(0.0,dot(normal,d));
            vec3 n = bloomNormal(normal);
            vec3 silk = bloomSilk(axis,key,seed,sway,k,u,y,width,tip,edge,aa,top,n);
            silk *= 1.0-0.39*glow(length(q.xy)-0.331,0.12);
            float opacity = ink(edge,blur);
            best = bloomCover(best,silk,dist,opacity);
        }
    }
    return best;
}

// The unopened spiral wraps the convex centre, with the receptacle and
// overlapping bracts visible below instead of a second yellow face.
BloomLayers bloomHeart(BloomLayers bg, vec3 o, vec3 d, float a) {
    vec3 radii = vec3(0.396,0.379,0.112);
    vec3 center = vec3(0.0,0.0,0.048);
    vec2 hit = bloomSphere((o-center)/radii,d/radii,1.0);
    if (hit.x>=bg.solid.w || hit.y>0.0) { return bg; }
    vec3 p = o+d*hit.x-center;
    vec3 n = bloomNormal(p/(radii*radii));
    float sun = sat(0.47+0.64*dot(n,vec3(0.49,0.82,0.28)));
    float grain = noise2(p.xy*117.0);
    vec3 color = vec3(0.086,0.018,0.003)*(0.43+0.78*grain+0.64*sun);
    if (p.z>0.0) {
        vec2 g = 0.823*p.xy;
        vec2 v = vec2(g.x,0.132+(g.y-0.69*sq(g.x))/1.662);
        color = heart(color,v,0.87*a*hit.x)*(0.71+0.49*sun);
    } else {
        color = mix(vec3(0.018,0.036,0.004),vec3(0.221,0.171,0.021),sun)*(0.49+0.47*grain);
    }
    return bloomCover(bg,color,hit.x,1.0);
}

// Each open cup belongs to its own stalk on the golden-angle spiral.
// Store the nearest intersection before evaluating the crown material.
BloomLayers bloomFlorets(BloomLayers bg, vec3 o, vec3 d, float a, float t) {
    float nearest = bg.solid.w;
    vec2 head = vec2(0.0);
    vec2 xy = vec2(0.0);
    float key = 0.0;
    float param = 0.0;
    float width = 0.0;
    float edge = 0.0;
    float aspect = 1.0;
    float border = 1.0;
    float sun = 0.0;
    vec2 spiral = vec2(1.0,0.0);
    for (int i = 0; i<111; i++) {
        float seed = float(i);
        float r2 = 0.218+0.782*(seed+0.5)/111.0;
        vec2 uv = spiral*sqrt(r2);
        spiral = vec2(-0.73736888*spiral.x-0.67549029*spiral.y,0.67549029*spiral.x-0.73736888*spiral.y);
        vec3 root = bloomPoint(vec3(0.302*uv.x/0.823,0.162*uv.y*2.06/0.972,(0.024+0.041*(1.0-r2))/0.972));
        vec3 p = o-root;
        vec3 off = p-d*dot(p,d);
        if (dot(off,off)>0.068) { continue; }
        float h = rnd(seed+359.0);
        float unfold = 0.845+0.34*opening+0.26*h;
        float sway = 0.007*sin(3.0*t+12.0*h+uv.x*4.0);
        vec3 stem = bloomPoint(vec3((0.072*uv.x*unfold+sway)/0.823,0.052*uv.y*2.06*unfold/0.972,(0.064-0.022*r2)*unfold/0.972+0.012*h));
        float size = 0.013+0.0085*h+0.012*r2;
        float rim = 0.833-0.202*uv.y-0.103*r2;
        vec3 axis = normalize(bloomNormal(vec3(1.12*uv,1.0)));
        vec3 across = normalize(cross(axis,vec3(0.0,1.0,0.51)));
        vec3 up = cross(across,axis);
        vec3 center = p-stem;
        vec3 q = vec3(dot(center,across),dot(center,up),1.36*dot(center,axis));
        vec3 v = vec3(dot(d,across),dot(d,up),1.36*dot(d,axis));
        vec2 cup = bloomSphere(q,v,size);
        vec3 stalk = bloomTube(p,d,stem,0.62*size);
        float aa = min(0.013,0.87*a*max(0.0,-dot(center,d)));
        float dist = cup.x;
        float silhouette = cup.y;
        vec3 loc = (q+v*dist)/size;
        vec2 pattern = loc.xy;
        float scallop = cos(5.0*angleOf(pattern)+21.0*h);
        silhouette -= 0.0023*scallop;
        float along = 1.0;
        float lateral = pattern.x;
        vec3 n = normalize(across*loc.x+up*loc.y+axis*(1.36*loc.z)+vec3(1e-7));
        if (loc.z<0.0) { pattern = vec2(1.25+0.24*abs(loc.z),loc.y); }
        if (stalk.y<aa && (stalk.x<dist || silhouette>=aa)) {
            dist = stalk.x;
            silhouette = stalk.y;
            along = stalk.z;
            n = normalize(p+d*dist-stem*along+vec3(1e-7));
            lateral = dot(n,across);
            pattern = vec2(1.23+lateral*0.12,along-1.0);
        }
        if (dist>=nearest || silhouette>=aa) { continue; }
        nearest = dist;
        head = pattern;
        xy = uv;
        key = h;
        param = along;
        width = size;
        aspect = rim;
        edge = lateral;
        border = silhouette;
        sun = sat(0.45+0.57*dot(n,vec3(0.48,0.79,0.35)));
    }
    if (nearest>=bg.solid.w) { return bg; }
    float aa = min(0.013,0.87*a*nearest);
    vec3 gold = shadeFloretCrown(head,xy,key,param,border,edge,width,aspect,aa);
    gold *= 0.72+0.46*sun;
    gold += vec3(0.82,0.352,0.035)*glow(border,0.0021)*sq(param)*sat(0.44+xy.y);
    return bloomCover(bg,gold,nearest,ink(border,aa));
}

BloomLayers bloomStamens(BloomLayers bg, vec3 o, vec3 d, float a, float t) {
    BloomLayers best = bg;
    for (int j = 0; j<46; j++) {
        float side = 1.0;
        float index = float(j);
        if (j>=23) { side = -1.0; index -= 23.0; }
        float h = rnd(index+31.0*side+117.0);
        vec2 dir = unit(3.14159265*(index+0.12+0.67*h)/23.0)*vec2(1.0,side);
        vec3 anchor = vec3(0.337*dir.x/0.823,0.174*dir.y*2.06/0.972,0.053/0.972);
        vec3 root = bloomPoint(anchor*vec3(0.916,0.916,1.0));
        vec3 p = o-root;
        vec3 off = p-d*dot(p,d);
        if (dot(off,off)>0.083) { continue; }
        float pulse = sin(t*3.0+5.0*dir.x-4.0*dir.y+1.69*h);
        float extend = (0.31+0.52*h)*(0.78+0.37*opening);
        vec3 span = bloomPoint(vec3((0.136*dir.x+0.031*pulse)/0.823,0.086*dir.y*2.06/0.972,0.097/0.972))*extend+bloomPoint(anchor)-root;
        vec3 bend = vec3((0.042*dir.x+0.013*pulse)/0.823,-0.069/0.972,0.035)*(0.6+0.45*h);
        vec3 last = vec3(0.0);
        for (int i = 1; i<=4; i++) {
            float u = float(i)/4.0;
            vec3 knot = span*u+2.0*u*(1.0-u)*bend;
            vec3 hit = bloomTube(p-last,d,knot-last,0.0041-0.0016*u);
            float aa = min(0.011,0.77*a*hit.x);
            if (hit.x<best.solid.w && hit.y<aa) {
                float f = u-0.25+0.25*hit.z;
                vec3 gold = mix(vec3(0.193,0.018,0.008),vec3(1.44,0.623,0.051),f);
                float cover = ink(hit.y,aa)*sat(0.0073/aa);
                best = bloomCover(best,gold,hit.x,cover);
            }
            last = knot;
        }
        float size = 0.0057+0.0061*h;
        vec2 bud = bloomSphere(p-span,d,size);
        float aa = min(0.012,0.86*a*bud.x);
        if (bud.x<best.solid.w && bud.y<aa) {
            vec3 n = normalize(p-span+d*bud.x+vec3(1e-7));
            vec3 pearl = mix(vec3(0.621,0.118,0.003),vec3(0.918,0.331,0.026),smoothstep(0.59,0.94,h));
            vec3 sun = normalize(vec3(0.47,0.88,0.41));
            pearl *= 0.38+1.4*sat(dot(n,sun)+0.38);
            pearl += vec3(1.58,0.96,0.14)*glow(length(n-normalize(sun-d*0.87)),0.37);
            pearl += vec3(0.155,0.083,0.021)*pollen*(1.0+0.77*pulse);
            best = bloomCover(best,pearl,bud.x,ink(bud.y,aa));
        }
    }
    return best;
}

vec4 bloomView(vec3 under, vec3 o, vec3 d, float a) {
    float aa = max(0.00001,a*0.674*magnification());
    BloomLayers best = BloomLayers(vec4(under,1000.0),vec4(0.0),vec4(0.0),vec4(0.0),vec3(1000.0));
    float mid = -dot(o,d);
    vec3 nearP = o+d*max(0.0,mid);
    float radial = dot(nearP,nearP);
    if (radial>5.29) { return bloomComposite(best); }
    best = bloomStem(best,o,d,aa);
    if (radial>2.89) { return bloomComposite(best); }
    vec3 origin = bloomSpace(o);
    vec3 ray = bloomSpace(d);
    float t = 6.2831853*fract(time);
    if (radial<0.275) {
        best = bloomCalyx(best,origin,ray,aa);
        best = bloomHeart(best,origin,ray,aa);
    }
    best = bloomRays(best,origin,ray,mid,aa,t);
    if (radial<0.529) {
        best = bloomFlorets(best,o,d,aa,t);
        best = bloomStamens(best,o,d,aa,t);
    }
    return bloomComposite(best);
}

// The leaf blades curl away from alternating nodes of the same bent stem.
// The quadratic in the stalk frame yields both crossings of a curled tip.
vec4 leafSpray(vec4 bg, vec3 eye, vec3 dir, float t, float a) {
    vec3 c = bg.rgb;
    float nearest = bg.a;
    for (int i = 0; i<8; i++) {
        float k = float(i);
        float seed = hashCell(ivec2(vec2(17.0+k,22.0)));
        float y = -0.67-0.159*k;
        vec3 root = vec3(0.17*y+0.08*sin(2.0*y),y,0.015-0.066*sin(2.2*y));
        float yaw = 2.39996*k+1.42+0.14*breeze+0.064*sin(2.0*t+k);
        vec2 basis = unit(yaw);
        vec3 midrib = normalize(vec3(basis.x,0.45+0.52*seed,basis.y));
        vec3 side = vec3(-basis.y,0.0,basis.x);
        vec3 up = cross(side,midrib);
        vec3 rel = eye-root;
        float reach = 0.74+0.49*seed;
        float arch = 0.54+0.21*seed;
        float u = dot(rel,midrib)/reach;
        float v = dot(dir,midrib)/reach;
        float qa = arch*v*v;
        float qb = dot(dir,up)-arch*v*(1.0-2.0*u);
        float qc = dot(rel,up)-arch*u*(1.0-u);
        float disc = qb*qb-4.0*qa*qc;
        if (disc<=0.0) { continue; }
        float q = -0.5*(qb+(2.0*step(0.0,qb)-1.0)*sqrt(disc));
        if (abs(q)<0.0000001) { continue; }
        for (int j = 0; j<2; j++) {
            float h = qc/q;
            if (j==1) { h = q/max(0.0000001,qa); }
            float f = u+v*h;
            if (h<=0.0 || h>=nearest || f<0.0 || f>1.0) { continue; }
            float sway = sin(3.14159265*f);
            float w = dot(rel+dir*h,side)-0.031*sin(5.0*f+seed)*sway;
            float width = 0.013*(1.0-f)+(0.07+0.071*seed)*sway*(1.0+0.14*sin(37.0*f));
            float edge = abs(w)-width;
            float aa = max(0.002,0.49*a*h+0.011*abs(focus-h*0.39));
            if (edge>aa) { continue; }
            vec3 normal = normalize(up-midrib*(arch/reach)*(1.0-2.0*f)+0.35*sign(w)*side);
            float light = abs(dot(normal,normalize(vec3(0.44,0.81,0.37))));
            float vein = 0.5+0.5*sin(66.0*f-52.0*abs(w)+0.21*sin(83.0*f));
            vec3 leaf = mix(vec3(0.008,0.019,0.002),vec3(0.127,0.183,0.018),light*(0.22+0.78*seed));
            leaf *= 0.67+0.37*vein+0.38*glow(w,0.011);
            leaf += vec3(0.36,0.201,0.028)*light*glow(edge,0.004+aa)*sunlight;
            c = mix(c,leaf,ink(edge,aa));
            if (edge<0.0) { nearest = h; }
        }
    }
    return vec4(c,nearest);
}

// Carry the nearest opaque surface in the intermediate target so legs
// disappear behind petals and grass when the lens crosses the flower.
vec4 wildflowers(vec2 pixel) {
    float t = 6.2831853*fract(time);
    vec3 o = rigEye();
    vec3 d = normalize(rigRay(view(pixel)));
    float px = rigFov()*scaleView();
    vec4 floorHit = turfView(sampleScene(pixel),o,d,t,px);
    vec4 hit = stoneMoss(floorHit,o,d,t,px);
    float size = 0.674*magnification();
    vec3 relative = (o-studyPoint(flower(),1.0))/size;
    vec3 adjusted = studyRay(o,d,1.0);
    if (d.z>0.09) { relative = vec3(relative.xy+(adjusted.xy-d.xy)*(relative.z/d.z),relative.z); }
    float unitLength = length(adjusted);
    vec3 beam = adjusted/unitLength;
    float tilt = -0.43+0.135*breeze;
    vec3 eye = vec3(spin(relative.xy,tilt),relative.z);
    vec3 dir = vec3(spin(beam.xy,tilt),beam.z);
    vec4 leaf = leafSpray(vec4(hit.rgb,hit.a*unitLength/size),eye,dir,t,px);
    hit = vec4(leaf.rgb,leaf.a*size/unitLength);
    vec4 bloom = bloomView(hit.rgb,eye,dir,px/(size*unitLength));
    if (bloom.a*size/unitLength<hit.a) {
        vec3 p = o+d*bloom.a*size/unitLength;
        vec3 body = studyPoint(thorax(t),0.94);
        vec3 toBee = body-p;
        vec3 lamp = normalize(vec3(0.289,0.589,1.0));
        float height = max(dot(toBee,lamp),0.0);
        float shade = glow(length(toBee-lamp*height),0.11+height*0.14);
        vec3 lit = bloom.rgb*(1.0-0.47*shade*(1.0-hover)*smoothstep(0.0,0.12,height));
        hit = vec4(lit,bloom.a*size/unitLength);
    }
    return hit;
}

vec4 draw(vec2 pixel) {
    if (!rigChanged()) { return illustration(pixel); }
    float depth = depthMotion();
    vec4 garden = wildflowers(pixel);
    if (depth>=1.0) { return garden; }
    vec3 art = illustration(pixel).rgb;
    float layer = max(depth,vistaMotion()*(1.0-smoothstep(0.23,0.74,normalize(rigRay(view(pixel))).z)));
    return vec4(mix(art,garden.rgb,layer),garden.a);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
