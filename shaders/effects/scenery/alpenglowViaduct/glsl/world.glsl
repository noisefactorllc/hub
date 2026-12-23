#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float alpenglow;
uniform float lamps;
uniform float mist;
uniform float pines;
uniform float dusk;
uniform sampler2D gorgeTex;
uniform sampler2D standTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float BAY_Z = 6.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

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

float hash21(ivec2 p) {
    vec2 uv = vec2((((p+ivec2(1000000000))%ivec2(1000000))*1031)%ivec2(1000000))*0.000001;
    vec3 p3 = uv.xyx;
    // Bound each stage before reducing. A contracted dot product can
    // otherwise move a stone or a tree across the cell boundary.
    vec3 term = min(p3*(p3.yzx+vec3(33.33)),vec3(35.0));
    float pair = min(term.x+term.y,70.0);
    p3 += vec3(min(pair+term.z,105.0));
    return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(mix(hash21(ivec2(roundEven((i)*100.0))), hash21(ivec2(roundEven((i + vec2(1.0, 0.0))*100.0))), u.x),
               mix(hash21(ivec2(roundEven((i + vec2(0.0, 1.0))*100.0))), hash21(ivec2(roundEven((i + vec2(1.0, 1.0))*100.0))), u.x), u.y);
}

float fbm4(vec2 coord) {
    vec2 q = coord;
    float s = 0.0;
    float a = 0.53;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80*q.x+0.60*q.y,0.80*q.y-0.60*q.x)*2.03+vec2(13.7,9.3);
        a *= 0.48;
    }
    return s;
}

float viaductX(float z) {
    return 1.7 + 0.012 * z * z;
}

// Continuous filtering in world space keeps the same ledges under the firs
// and along the skyline at every camera elevation.
vec4 strata(vec2 tc) {
    vec2 pos = clamp(tc*vec2(0.80,0.75)-vec2(0.5),vec2(0.0,-96.0),vec2(702.999,382.999));
    ivec2 ip = ivec2(floor(pos))+ivec2(0,96);
    vec2 f = fract(pos);
    return mix(mix(texelFetch(gorgeTex,ip,0),texelFetch(gorgeTex,ip+ivec2(1,0),0),f.x),
               mix(texelFetch(gorgeTex,ip+ivec2(0,1),0),texelFetch(gorgeTex,ip+ivec2(1,1),0),f.x),f.y);
}

vec2 groundProfile(vec2 xz) {
    return strata((xz+vec2(66.0,40.0))*6.25).xy;
}

float faceProfile(vec2 xy) {
    return strata((xy+vec2(29.0,6.0))*vec2(10.0,16.0)).z;
}

float bore(vec3 p) {
    return max(length(vec2(p.x-viaductX(p.z),max(0.0,p.y-10.56)))-1.18,9.43-p.y);
}

float valleyField(vec3 p) {
    vec2 shape = groundProfile(p.xz);
    float floorD = p.y-shape.x;
    if (p.z < 10.0) { return min(floorD,max(14.0-p.z,p.y-26.0)); }
    float wall = max(faceProfile(p.xy)-p.z,p.y-shape.y);
    return min(floorD,max(wall,-bore(p)));
}

// A single height fetch guides long steps. Resolve close crossings and
// normals on the continuous surface, so no voxel faces reach the image.
float terrainStep(vec3 p) {
    vec2 tc = (p.xz+vec2(66.0,40.0))*vec2(5.0,4.6875);
    vec2 s = texelFetch(gorgeTex,ivec2(clamp(tc,vec2(0.0,-96.0),vec2(703.0,383.0)))+ivec2(0,96),0).xy;
    float gap = p.y-s.x;
    if (p.z>10.0) {
        vec2 uv = (p.xy+vec2(29.0,6.0))*vec2(8.0,12.0);
        float z = texelFetch(gorgeTex,ivec2(clamp(uv,vec2(0.0,-96.0),vec2(703.0,383.0)))+ivec2(0,96),0).z;
        gap = min(gap,max(z-p.z,p.y-s.y));
    } else { gap = min(gap,max(14.0-p.z,p.y-26.0)); }
    if (gap<1.55) { return valleyField(p); }
    return gap-0.34;
}

float traceGorge(vec3 eye, vec3 ray, float limit) {
    float d = 0.8;
    if (rigChanged()) { d = 0.035; }
    float prev = d;
    for (int i = 0; i < 112; i++) {
        vec3 p = eye + ray*d;
        if (d >= limit || (p.y>26.0 && ray.y>0.0)) { break; }
        float df = terrainStep(p);
        if (df < 0.0) {
            float a = prev;
            float b = d;
            for (int j = 0; j < 6; j++) {
                float m = (a+b)*0.5;
                if (valleyField(eye+ray*m) > 0.0) { a = m; } else { b = m; }
            }
            return b;
        }
        prev = d;
        d += max(0.12+d*0.0038, min(6.8,df*0.44));
    }
    return limit;
}

vec3 shadeGorge(vec3 p, vec3 ray, vec3 sunDir) {
    float e = 0.063;
    vec3 a = vec3(e,0.0,0.0);
    vec3 grad = vec3(valleyField(p+a)-valleyField(p-a),valleyField(p+a.yxz)-valleyField(p-a.yxz),valleyField(p+a.yzx)-valleyField(p-a.yzx));
    vec3 baseN = normalize(grad+vec3(1e-6));
    if (p.z>17.8 && bore(p)<0.12) { return vec3(0.013,0.016,0.020)*exp(-max(0.0,p.z-18.0)); }
    vec2 uv = vec2(p.x + p.y*0.22 + 0.41*p.z, p.y-0.14*p.x+0.43*p.z);
    if (p.x>36.0) {
        // Turn the strata onto the forest floor beyond the east bank.
        float w = smoothstep(36.0,46.0,p.x);
        uv += w*vec2(0.17*p.z-0.15*p.y,0.67*p.z-0.87*p.y);
    }
    float fold = fbm4(uv*vec2(0.75,0.24));
    vec2 broken = uv+vec2(fold*0.43,0.32*fold+0.12*floor(uv.x*1.3+fold));
    float fissure = abs(2.0*fbm4(broken*vec2(2.2,0.57))-1.0);
    float flake = fbm4(broken*vec2(3.2,5.7));
    float tooth = noise2(broken*12.0);
    float ledge = abs(2.0*fract(0.82*broken.y+2.18*fold+flake*0.64)-1.0);
    float crack = smoothstep(0.018,0.17,fissure+0.11*flake)*smoothstep(0.02,0.10,ledge+0.04*tooth);
    vec3 n = normalize(baseN+vec3(fissure-0.36,flake-0.48,tooth-0.5)*0.84);
    float sun = sat(dot(n,sunDir));
    vec3 stone = mix(vec3(0.058,0.062,0.077),vec3(0.43,0.391,0.351),sat(fold*1.8+flake*0.75-0.80));
    float tuft = smoothstep(0.43,0.84,baseN.y+0.83*(flake-0.40)+0.29*(fold-0.58));
    vec3 humus = mix(vec3(0.012,0.023,0.016),vec3(0.080,0.109,0.039),sat(0.45*tooth+0.48*fold));
    vec3 rock = mix(stone,humus,tuft*0.92);
    float cavity = 0.48+0.52*sat(0.52*valleyField(p+baseN*0.75)+0.20*valleyField(p+vec3(0.0,1.95,-0.54)));
    vec3 irradiance = vec3(0.28,0.33,0.42)*(0.76+0.32*n.y)+vec3(0.66,0.42,0.24)*sun*sun*(0.4+0.6*alpenglow);
    float penumbra = min(valleyField(p+sunDir*0.74)*2.25,valleyField(p+sunDir*1.94)*0.95);
    float seam = 1.0-smoothstep(0.07,0.35,abs(fold-0.48)+0.11*fissure);
    float seamOcclusion = seam*(1.0-smoothstep(0.04,0.18,ledge))*0.42;
    float greenery = smoothstep(0.54,0.82,fold+0.24*flake+0.12*n.y-0.22*ledge);
    rock = mix(rock,humus*0.74,greenery);
    float mouth = length(vec2(p.x-5.59,p.y-10.0));
    float bounce = 0.54+0.46*smoothstep(1.0,3.3,mouth+0.38*abs(18.0-p.z));
    return rock*irradiance*cavity*bounce*(1.0-seamOcclusion)*(0.54+0.46*smoothstep(-0.24,0.54,penumbra))*(0.28+0.72*crack)*(0.36+0.74*flake+tooth*0.56+0.38*fissure)*mix(0.41,1.18,smoothstep(-2.0,13.0,p.y));
}

// A voussoir ring, impost course and battered pier share the vault cut.
// The portal is a continuation of the same track cut into the east wall.
vec2 bridge(vec3 p) {
    float lx = p.x-viaductX(p.z);
    float x = abs(lx);
    float s = p.y-9.45;
    float bound = max(x-1.73,max(s-2.96,abs(p.z+1.0)-23.0));
    if (bound>0.4) { return vec2(bound,1.0); }
    float bz = wrapMod(p.z,BAY_Z)-3.0;
    float y = p.y-6.75;
    float opening = length(vec2(bz,max(y,0.0))) - 2.28 - 0.022*min(y,0.0);
    float halfWidth = 0.88+0.040*clamp(-s,0.0,19.0);
    float pier = max(x-halfWidth,s);
    float ring = max(max(x-halfWidth-0.064,opening-0.34),-y);
    float plinth = max(x-halfWidth-0.10,max(abs(y+0.13)-0.11,opening-0.43));
    float body = max(min(min(pier,ring),plinth),-opening);
    float stone = min(body,max(x-1.085,abs(s+0.02)-0.104));
    stone = min(stone,max(abs(x-1.0)-0.067,abs(s-0.158)-0.091));
    float portal = max(abs(p.z-18.13)-0.36,abs(bore(p)-0.17)-0.17);
    stone = min(stone,portal);
    float steel = max(abs(x-0.41)-0.033,abs(s-0.125)-0.062);
    steel = min(steel,max(abs(x-1.0)-0.022,abs(s-0.478)-0.024));
    float bal = abs(wrapMod(p.z,0.60)-0.30);
    steel = min(steel,max(max(abs(x-1.0)-0.022,abs(s-0.358)-0.14),bal-0.024));
    float dz = 3.0-abs(bz);
    float mast = max(abs(lx-0.98)-0.033,abs(s-1.31)-1.24);
    float arm = max(abs(lx-0.44)-0.67,abs(s-2.23+0.07*lx)-0.028);
    float brace = max(abs(lx-0.73)-0.27,abs(s+0.93*lx-2.64)-0.028);
    steel = min(steel,max(dz-0.031,min(min(arm,brace),mast)));
    float wire = max(abs(lx)-0.019,abs(s-2.14-0.013*bz*bz)-0.017);
    steel = min(steel,wire);
    if (steel < stone) { return vec2(max(bound,steel),2.0); }
    return vec2(max(bound,stone),1.0);
}

vec3 shadeViaduct(vec3 p, vec3 nIn, float matId, vec3 ray, vec3 sunDir,float distanceToEye) {
    float ag = 0.45 + 0.85*sat(alpenglow);
    if (matId > 1.5) {
        float shine = pow(sat(dot(reflect(ray,nIn),sunDir)),16.0);
        float nearView = 1.0-smoothstep(8.0,14.0,distanceToEye);
        vec3 iron = vec3(0.013,0.017,0.021)+vec3(0.14,0.103,0.084)*shine;
        if (nearView>0.0) {
            float sky = smoothstep(-0.24,0.68,reflect(ray,nIn).y);
            float rim = sq(1.0-sat(-dot(nIn,ray)));
            float lampDistance2 = sq(p.x-viaductX(p.z)-0.98)+sq(p.y-10.45)+sq(wrapMod(p.z+3.0,BAY_Z)-3.0);
            vec3 cold = vec3(0.046,0.067,0.11)*sky*(0.26+0.74*rim);
            vec3 warm = vec3(0.33,0.11,0.032)*lamps/(0.42+lampDistance2*5.7);
            iron += nearView*(cold+warm)*(0.26+0.74*sat(nIn.y+0.5));
        }
        return iron;
    }
    float lx = p.x-viaductX(p.z);
    float bz = wrapMod(p.z,BAY_Z)-3.0;
    float y = p.y-6.75;
    float rad = length(vec2(bz,y));
    float ring = step(-0.02,y)*step(2.21,rad)*step(rad,2.638)*step(0.48,abs(nIn.x));
    float course = p.y*6.5;
    float row = floor(course);
    float face = smoothstep(0.38,0.84,abs(nIn.x));
    float len = mix(lx,p.z,face)*3.5+0.5*wrapMod(row,2.0);
    float ang = atan(max(y,0.0001),bz);
    vec2 ashlar = mix(vec2(len,course),vec2(ang*(25.0/PI),(rad-2.28)/0.34),ring);
    // Fade in track-aligned joints near the eye. Both patterns stay in
    // world space, so moving the camera cannot slide a course of stone.
    float track = 0.0;
    vec2 slab = ashlar;
    if (distanceToEye<14.0 && abs(nIn.y)>0.92 && abs(p.y-9.45)<0.30) {
        track = 1.0-smoothstep(9.0,14.0,distanceToEye);
        slab = vec2(2.44*p.z+0.5*wrapMod(floor(5.4*lx),2.0),5.4*lx);
    }
    float seed = hash21(ivec2(roundEven((floor(ashlar))*100.0)));
    vec2 b = fract(ashlar);
    float mortar = smoothstep(0.015,0.15,min(1.5*min(b.x,1.0-b.x),min(b.y,1.0-b.y)));
    if (track>0.0) {
        vec2 tile = vec2(0.5)-abs(fract(slab)-vec2(0.5));
        mortar = mix(mortar,smoothstep(0.016,0.094,min(1.5*tile.x,tile.y)),track);
        seed = mix(seed,hash21(ivec2(roundEven((floor(slab))*100.0))),track);
    }
    float rain = fbm4(vec2(p.z*5.5+lx*1.4,p.y*0.84));
    float grain = noise2(vec2(p.z*16.0+lx*10.0,p.y*15.0+rain));
    float lichen = fbm4(vec2(p.z*1.6+lx*2.8,p.y*2.6));
    vec3 rock = mix(vec3(0.061,0.065,0.070),vec3(0.273,0.256,0.236),sat(seed*0.55+grain*0.45+ring*0.20));
    rock *= (0.52+0.53*mortar)*(0.46+grain*0.54+lichen*0.72);
    float seep = smoothstep(0.40,0.75,rain-0.045*max(0.0,p.y-7.0));
    rock = mix(rock,vec3(0.021,0.033,0.019),seep*(1.0-smoothstep(2.0,10.0,p.y))*0.64);
    vec3 n = normalize(nIn+vec3(lichen-0.4,grain-0.5,(seed-0.5)*0.48)*0.44);
    float shelter = sat(0.21+0.79*face+0.30*n.y);
    float sun = sat(dot(n,sunDir));
    vec3 lit = vec3(0.22,0.25,0.30)+vec3(0.41,0.24,0.13)*sun*ag;
    float range2 = sq(lx-0.98)+sq(10.45-p.y)+sq(3.0-abs(bz));
    vec3 light = vec3(0.64,0.24,0.042)*lamps/(0.15+range2*3.9);
    float crust = 1.0-smoothstep(0.0,0.23,abs(rad-2.6));
    float under = max(0.0,-n.y);
    float recess = 1.0-0.35*crust*step(0.0,y)-0.24*under;
    float reveal = 1.0-0.40*exp(-sq((p.y-9.25)*6.0));
    return rock*recess*reveal*(lit*shelter*(0.52+0.48*smoothstep(0.0,8.0,p.y))+light);
}

vec3 applyAlpineFog(vec3 col, float depth, vec3 ray, float mAmt, float ag) {
    float optical = max(depth-14.0,0.0)*(0.0012+0.0018*mAmt);
    optical += mAmt*0.88*smoothstep(38.0,88.0,depth);
    optical += mAmt*0.34*smoothstep(20.0,58.0,depth)*(1.0-smoothstep(-0.4,-0.12,ray.y));
    vec3 haze = mix(vec3(0.074,0.092,0.139),vec3(0.31,0.23,0.25)*(0.72+0.33*ag),smoothstep(-0.18,0.30,ray.y));
    return mix(haze,col,exp(-optical));
}

// Sharp ridged multifractal noise for faceted alpine Dolomite limestone spires and knife-edge arêtes.
float ridgeFbm4(vec2 q) {
    vec2 p = q;
    float s = 0.0;
    float a = 0.52;
    float w = 1.0;
    for (int i = 0; i < 4; i++) {
        float n = 1.0 - abs(2.0 * noise2(p) - 1.0);
        n = n * n * w;
        w = clamp(n * 1.75, 0.20, 1.0);
        s += a * n;
        p = vec2(1.66 * p.x - 1.22 * p.y, 1.22 * p.x + 1.66 * p.y) + vec2(11.3, -7.7);
        a *= 0.48;
    }
    return s;
}

// Distant 3D Dolomite mountain range elevation in canyon-aligned coordinates (u = right, v = forward depth).
// Prebaked into gorgeTex.w over u in [-160, 160], v in [92, 284].
float dolomiteHeight(vec2 uv) {
    return strata((uv+vec2(160.0,-92.0))*vec2(2.0,2.66666667)).w;
}

// Multi-scale irregular pointed conifer skyline profile for forested alpine mountain flanks.
float spruceRidgeProfile(float az, float freq, float seed) {
    float x = az * freq + seed * 17.3;
    float i0 = floor(x);
    float f0 = fract(x) - 0.5;
    float h0 = hash21(ivec2(roundEven((vec2(i0, seed))*100.0)));
    float w0 = 0.22 + 0.22 * hash21(ivec2(roundEven((vec2(i0 + 31.0, seed + 5.0))*100.0)));
    float tip0 = max(0.0, 1.0 - abs(f0) / w0) * (0.38 + 0.62 * h0);

    float x1 = az * freq * 1.71 + seed * 31.7 + 0.37;
    float i1 = floor(x1);
    float f1 = fract(x1) - 0.5;
    float h1 = hash21(ivec2(roundEven((vec2(i1 + 73.0, seed + 11.0))*100.0)));
    float tip1 = max(0.0, 1.0 - abs(f1) / 0.30) * (0.30 + 0.70 * h1);

    float cluster = 0.55 + 0.45 * noise2(vec2(az * freq * 0.18 + seed * 4.1, seed * 2.3));
    return max(tip0, tip1 * 0.85) * cluster;
}

// Textured dark alpine conifer forest shading with organic hill folds and soft hollow mist (no flat cutoffs).
vec3 shadeForestedSpur(float az, float rdy, float ridgeTop, float distFactor, vec2 texScale, float seed, float pAmt, float ag, float mAmt, float t) {
    float below = max(0.0, ridgeTop - rdy);
    // Undulating slope-fold lighting gives forested mountain shoulders real 3D topographic relief.
    float hillWarp = fbm4(vec2(az * 7.5 + seed * 3.1, rdy * 9.5));
    float foldL = fbm4(vec2((az - 0.022) * 10.5 + hillWarp * 0.7, rdy * 12.0 + seed));
    float foldR = fbm4(vec2((az + 0.022) * 10.5 + hillWarp * 0.7, rdy * 12.0 + seed));
    float hillSun = smoothstep(-0.14, 0.16, (foldL - foldR) + (hillWarp - 0.48) * 0.18);

    // Individual vertical conifer texture rows breaking up the forested slope into lush trees.
    float canopyBroad = fbm4(vec2(az * texScale.x + seed * 5.2, rdy * texScale.y));
    float treeStipple = noise2(vec2(az * texScale.x * 2.8 + canopyBroad * 1.6, rdy * texScale.y * 1.9));
    float boughDark = smoothstep(0.18, 0.82, canopyBroad * 0.55 + treeStipple * 0.45);

    // Deep moody dark emerald-black alpine Norway spruce colors harmonizing with foreground 3D spruces.
    vec3 pineShadow = mix(vec3(0.008, 0.018, 0.019), vec3(0.018, 0.032, 0.042), distFactor);
    vec3 pineMid = mix(vec3(0.024, 0.048, 0.030), vec3(0.046, 0.068, 0.064), distFactor);
    vec3 pineLit = mix(vec3(0.044, 0.072, 0.038), vec3(0.072, 0.088, 0.082), distFactor);
    vec3 col = mix(pineShadow, pineMid, boughDark) * (0.72 + 0.42 * pAmt);
    col = mix(col, pineLit * (0.75 + 0.35 * pAmt), hillSun * 0.55);

    // Subtle warm dusk rim along the uppermost spruce tips catching twilight sky.
    float crestBand = (1.0 - smoothstep(0.004, 0.032, below)) * (0.45 + 0.55 * hillSun);
    col += vec3(0.12, 0.065, 0.048) * crestBand * ag * (1.0 - 0.55 * distFactor);

    // Soft organic aerial haze by spur depth plus localized drifting hollow mist (never a flat horizontal curtain).
    vec3 airTint = mix(vec3(0.11, 0.145, 0.225), vec3(0.24, 0.275, 0.385), distFactor);
    float baseHaze = distFactor * (0.34 + 0.20 * mAmt);
    float hollowWisp = fbm4(vec2(az * 8.5 + 0.18 * sin(t) + seed * 2.7, rdy * 22.0 - 0.10 * cos(t)));
    float hollowMist = smoothstep(0.42, 0.82, hollowWisp) * exp(-sq((rdy + 0.035) / (0.068 + 0.030 * mAmt))) * (0.20 + 0.34 * mAmt);
    col = mix(col, airTint, sat(baseHaze + hollowMist));
    return col;
}

// Serene indigo-lavender twilight sky, sculpted coral-peach backlit clouds, 3D alpenglow Dolomite massifs,
// and 4 interlocking rolling forested alpine V-valley spurs descending cleanly down to rd.y = -0.28.
vec3 duskCloud(vec3 rd, float t, float az, float dsk, float ag, vec3 sky) {
    vec2 cuv = vec2(az * 4.4, 4.0 / (rd.y + 0.18)+0.38*az);
    vec2 driftC = vec2(0.14 * sin(t), 0.08 * cos(t));
    float broad = fbm4(cuv * vec2(0.58, 0.42) + driftC + vec2(1.4, 2.7));
    float wisp = fbm4(cuv * vec2(1.45, 0.98) - driftC * 0.55 + vec2(broad * 1.4, -broad * 0.85));
    float edge = fbm4(cuv * vec2(2.8, 2.0) + vec2(wisp * 0.95, driftC.x));
    // Concentrate graceful cloud plumes near center-top and right-of-center above the Dolomite spires.
    float plumeBias = 0.65 + 0.45 * exp(-sq((az - 0.10) * 2.2)) + 0.30 * exp(-sq((az + 0.18) * 2.8));
    float cloudDens = smoothstep(0.51, 0.85, (broad * 0.52 + wisp * 0.34 + edge * 0.14) * plumeBias);
    cloudDens *= smoothstep(0.05, 0.14, rd.y) * (1.0 - smoothstep(0.46, 0.78, rd.y));

    // Sun-offset sample produces warm luminous peach-coral undersides against cool lilac cloud shadows.
    float litSample = fbm4((cuv + vec2(-0.16, 0.11)) * vec2(1.45, 0.98) - driftC * 0.55 + vec2(broad * 1.4, -broad * 0.85));
    float sunlitEdge = sat(0.28 + 1.65 * (wisp - litSample) + 0.30 * (1.0 - broad));
    vec3 cloudShade = mix(vec3(0.18, 0.175, 0.30), vec3(0.28, 0.21, 0.33), 1.0 - dsk * 0.45);
    vec3 cloudCoral = vec3(1.08, 0.48, 0.32) * (0.72 + 0.42 * ag);
    vec3 cloudGold = vec3(1.24, 0.66, 0.42) * (0.68 + 0.42 * ag);
    vec3 litTint = mix(cloudCoral, cloudGold, smoothstep(0.52, 0.92, sunlitEdge));
    vec3 cloudCol = mix(cloudShade, litTint, smoothstep(0.27, 0.85, sunlitEdge));
    return mix(sky, cloudCol, cloudDens * 0.82);
}

vec3 alpineChart(vec3 rd, float t, vec3 eye, float az) {
    // Join the ridge profiles before the horizon test so the rear view
    // has one treeline even when the slopes on either side disagree.
    float otherAz = az - sign(az)*TAU;
    float seam = 0.5*smoothstep(2.52,3.14159265,abs(az));
    float ag = 0.45 + 0.85 * sat(alpenglow);
    float dsk = sat(dusk);
    float mAmt = sat(mist);
    float pAmt = 0.55 + 0.85 * sat(pines);

    // World-locked canyon horizontal basis matching camera look (-0.86, -0.10, 0.50).
    vec2 vFwd = normalize(vec2(-0.86, 0.50));
    vec2 vRight = vec2(vFwd.y, -vFwd.x);
    float fwdComp = dot(rd.xz, vFwd);
    float rightComp = dot(rd.xz, vRight);

    float up = sat(rd.y);

    // Cool serene twilight periwinkle-indigo zenith warming through dusty violet into soft apricot-rose horizon.
    vec3 zenCol = mix(vec3(0.095, 0.135, 0.265), vec3(0.048, 0.070, 0.175), dsk);
    vec3 midCol = mix(vec3(0.32, 0.275, 0.425), vec3(0.21, 0.175, 0.335), dsk);
    vec3 horCol = mix(vec3(0.72, 0.45, 0.38), vec3(0.58, 0.33, 0.32), dsk) * (0.74 + 0.32 * ag);
    vec3 sky = mix(horCol, midCol, smoothstep(0.01, 0.19, up));
    sky = mix(sky, zenCol, smoothstep(0.16, 0.54, up));

    // Soft rose-peach horizon afterglow centered behind the V-valley notch.
    float sunGlow = exp(-sq((az - 0.02) * 2.2) - sq(max(0.0, rd.y - 0.04) * 5.2));
    sky += vec3(0.31, 0.19, 0.12) * sunGlow * (0.42 + 0.58 * ag);

    // Distinct sculpted coral-rose alpine dusk clouds floating against the cool twilight lavender-blue sky.
    if (rd.y > 0.04) {
        vec3 plume = duskCloud(rd,t,az,dsk,ag,sky);
        if (seam > 0.0) { plume = mix(plume,duskCloud(rd,t,otherAz,dsk,ag,sky),seam); }
        sky = plume;
    }

    // 3D raymarched distant Dolomite limestone peaks (reads prebaked gorgeTex.w via dolomiteHeight).
    if (fwdComp > 0.25 && rd.y > -0.04 && rd.y < 0.30) {
        // Samples on the same bearing follow a common horizontal line,
        // independent of elevation. Only the first crossing needs refinement.
        vec2 rayUV = normalize(vec2(rightComp,fwdComp));
        float slope = rd.y/max(length(rd.xz),0.001);
        float hitD = -1.0;
        float eyeY = eye.y;
        vec2 localOrigin = eye.xz-vec2(30.0,-14.0);
        vec2 origin = vec2(dot(localOrigin,vRight),dot(localOrigin,vFwd));
        for (int k = 0; k < 80; k++) {
            float d = 114.0+float(k)*2.0;
            if (eyeY+slope*d < dolomiteHeight(origin+rayUV*d)) {
                float lo = d-2.0;
                float hi = d;
                for (int b = 0; b < 5; b++) {
                    float mid = 0.5*(lo+hi);
                    if (eyeY+slope*mid < dolomiteHeight(origin+rayUV*mid)) { hi = mid; } else { lo = mid; }
                }
                hitD = hi;
                break;
            }
        }
        if (hitD > 0.0) {
            vec2 hp = origin+rayUV*hitD;
            float hy = eyeY + slope * hitD;
            float ep = 0.63;
            float hL = dolomiteHeight(hp - vec2(ep, 0.0));
            float hR = dolomiteHeight(hp + vec2(ep, 0.0));
            float hD = dolomiteHeight(hp - vec2(0.0, ep));
            float hU = dolomiteHeight(hp + vec2(0.0, ep));
            vec3 n = normalize(vec3(hL - hR, 2.0 * ep, hD - hU));

            // Sharp fractured limestone strata, vertical rock cleavage, and diagonal scree chutes.
            float strata = noise2(vec2(hp.x * 0.28 + hp.y * 0.10, hy * 0.55));
            float fineCrag = ridgeFbm4(vec2(hp.x * 0.16 + hp.y * 0.04, hy * 0.22));
            float fissure = 1.0 - smoothstep(0.02, 0.14, abs(noise2(vec2(hp.x * 0.42 + fineCrag * 1.4, hy * 0.18)) - 0.5));
            n = normalize(n + vec3((strata - 0.5) * 0.34, (fineCrag - 0.5) * 0.18, (strata - 0.5) * 0.26));

            // Low sunset light from left-back rakes warm coral-orange alpenglow across jagged upper limestone crests.
            vec3 sunAlpine = normalize(vec3(-0.74, 0.22, -0.63));
            float ndl = sat(dot(n, sunAlpine));
            float sunFacet = smoothstep(0.22, 0.80, ndl);
            float summitBand = smoothstep(22.0, 42.0, hy);

            // Ragged narrow snow couloirs & high saddle drifts ONLY (no uniform snow on sunlit rock).
            float concavity = sat((0.25 * (hL + hR + hD + hU) - hy) * 0.42);
            float couloirNoise = ridgeFbm4(vec2(hp.x * 0.24 + 3.1, hp.y * 0.12 - hy * 0.08));
            float snowDrift = smoothstep(0.23, 0.58, n.y + 0.54 * concavity + 0.22 * (couloirNoise - 0.45));
            float steepCutoff = smoothstep(0.08, 0.32, n.y);
            float snowMask = sat(snowDrift * steepCutoff * smoothstep(20.0, 36.0, hy) * (1.0 - 0.65 * fissure));
            float screeStreak = smoothstep(0.58, 0.88, strata) * (1.0 - smoothstep(18.0, 32.0, hy)) * smoothstep(0.34, 0.68, n.y);

            // Rich dark-slate fractured limestone base with saturated warm peach-coral alpenglow (never blown white).
            vec3 limestoneShade = vec3(0.058, 0.074, 0.132);
            vec3 limestoneMid = vec3(0.195, 0.180, 0.200);
            vec3 rockAlb = mix(limestoneShade, limestoneMid, 0.28 + 0.72 * sunFacet);
            rockAlb *= (0.72 + 0.38 * fineCrag) * (1.0 - 0.38 * fissure);
            rockAlb = mix(rockAlb, vec3(0.28, 0.27, 0.29), screeStreak * 0.42);

            vec3 snowShade = vec3(0.42, 0.48, 0.62);
            vec3 snowWarm = vec3(0.76, 0.56, 0.50);
            vec3 snowCol = mix(snowShade, snowWarm, sunFacet * (0.45 + 0.55 * summitBand));

            vec3 ambPeak = mix(vec3(0.22, 0.26, 0.42), vec3(0.36, 0.33, 0.46), sat(n.y * 0.5 + 0.5));
            // Saturated coral-peach-amber alpenglow strictly on sun-facing upper facets.
            vec3 alpenLight = vec3(1.58, 0.46, 0.19) * ag * sunFacet * (0.22 + 0.96 * summitBand);
            vec3 rockShaded = rockAlb * (ambPeak + alpenLight) + vec3(0.32, 0.095, 0.042) * sunFacet * summitBand * ag * 0.55;
            vec3 peakCol = mix(rockShaded, snowCol, snowMask * 0.82);

            // Real depth aerial perspective separating closer left massif from further sunlit right spire.
            float farHaze = sat((hitD - 114.0) / 168.0);
            vec3 hazeTint = mix(vec3(0.20, 0.24, 0.37), vec3(0.40, 0.32, 0.42), 0.35 + 0.45 * smoothstep(0.02, 0.20, rd.y));
            float lowMist = (1.0 - smoothstep(9.0, 25.0, hy)) * (0.42 + 0.34 * mAmt);
            peakCol = mix(peakCol, hazeTint, sat(farHaze * 0.44 + lowMist * 0.62));
            sky = peakCol;
        }
    }

    // 4 interlocking hilly dark-forested alpine V-valley ridges descending all the way down to rd.y = -0.28
    // so lush wooded canyon slopes completely replace any flat void behind the viaduct arches.

    // Hillside (farthest distant right-and-center forested valley wall tucked below the Dolomite spires).
    float hill1 = 0.018 * sin(az * 5.2 + 0.9) + 0.014 * (fbm4(vec2(az * 3.8 + 1.4, 2.1)) - 0.5);
    float sp1 = spruceRidgeProfile(az, 86.0, 3.1);
    float ridge1 = 0.022 + hill1 + 0.135 * smoothstep(-0.04, 0.56, az) + 0.095 * (1.0 - smoothstep(-0.62, -0.06, az));
    ridge1 += (0.008 + 0.012 * sp1) * (0.65 + 0.35 * sat(pines));
    if (seam > 0.0) {
        float altHill = 0.018 * sin(otherAz * 5.2 + 0.9) + 0.014 * (fbm4(vec2(otherAz * 3.8 + 1.4, 2.1)) - 0.5);
        float altTips = spruceRidgeProfile(otherAz, 86.0, 3.1);
        float altRidge = 0.022 + altHill + 0.135 * smoothstep(-0.04, 0.56, otherAz) + 0.095 * (1.0 - smoothstep(-0.62, -0.06, otherAz));
        altRidge += (0.008 + 0.012 * altTips) * (0.65 + 0.35 * sat(pines));
        ridge1 = mix(ridge1,altRidge,seam);
    }
    if (rd.y < ridge1) {
        vec3 col1 = shadeForestedSpur(az, rd.y, ridge1, 0.88, vec2(84.0, 105.0), 3.1, pAmt, ag, mAmt, t);
        if (seam > 0.0) { col1 = mix(col1,shadeForestedSpur(otherAz, rd.y, ridge1, 0.88, vec2(84.0, 105.0), 3.1, pAmt, ag, mAmt, t),seam); }
        sky = mix(sky, col1, 1.0 - smoothstep(ridge1 - 0.0022, ridge1, rd.y));
    }

    // Delicate silver-blue valley mist ribbon curving inside the distant alpine V-valley fold.
    float mistY1 = 0.002 + 0.012 * sin(az * 6.0 - 0.4);
    if (seam > 0.0) { mistY1 = mix(mistY1,0.002 + 0.012 * sin(otherAz * 6.0 - 0.4),seam); }
    float vMist1 = exp(-sq((az - 0.02) * 3.8)) * exp(-sq((rd.y - mistY1) / (0.022 + 0.016 * mAmt)));
    float wisp1 = fbm4(vec2(az * 13.0 + 0.20 * sin(t), rd.y * 36.0 - 0.12 * cos(t)));
    if (seam > 0.0) { wisp1 = mix(wisp1,fbm4(vec2(otherAz * 13.0 + 0.20 * sin(t), rd.y * 36.0 - 0.12 * cos(t))),seam); }
    sky = mix(sky, vec3(0.34, 0.40, 0.52), sat(vMist1 * smoothstep(0.28, 0.76, wisp1) * (0.40 + 0.45 * mAmt)));

    // Hillside (mid-left rolling forested mountain ridge sloping organically down-right behind the left arches,
    // kept low enough that the grand left Dolomite massif rises boldly above the treeline!).
    float hill2 = 0.022 * sin(az * 4.4 - 0.7) + 0.018 * (fbm4(vec2(az * 4.2 + 6.3, 4.7)) - 0.5);
    float sp2 = spruceRidgeProfile(az, 68.0, 7.7);
    float ridge2 = -0.018 + hill2 + 0.165 * (1.0 - smoothstep(-0.68, 0.08, az));
    ridge2 += (0.010 + 0.015 * sp2) * (0.65 + 0.35 * sat(pines));
    if (seam > 0.0) {
        float altHill = 0.022 * sin(otherAz * 4.4 - 0.7) + 0.018 * (fbm4(vec2(otherAz * 4.2 + 6.3, 4.7)) - 0.5);
        float altTips = spruceRidgeProfile(otherAz, 68.0, 7.7);
        float altRidge = -0.018 + altHill + 0.165 * (1.0 - smoothstep(-0.68, 0.08, otherAz));
        altRidge += (0.010 + 0.015 * altTips) * (0.65 + 0.35 * sat(pines));
        ridge2 = mix(ridge2,altRidge,seam);
    }
    if (rd.y < ridge2) {
        vec3 col2 = shadeForestedSpur(az, rd.y, ridge2, 0.56, vec2(66.0, 88.0), 7.7, pAmt, ag, mAmt, t);
        if (seam > 0.0) { col2 = mix(col2,shadeForestedSpur(otherAz, rd.y, ridge2, 0.56, vec2(66.0, 88.0), 7.7, pAmt, ag, mAmt, t),seam); }
        sky = mix(sky, col2*0.78, 1.0 - smoothstep(ridge2 - 0.0020, ridge2, rd.y));
    }

    // Hillside (interlocking mid-right forested mountain flank descending down-left into the valley crease).
    float hill3 = 0.019 * sin(az * 5.0 + 1.8) + 0.015 * (fbm4(vec2(az * 4.8 + 11.2, 8.3)) - 0.5);
    float sp3 = spruceRidgeProfile(az, 62.0, 12.4);
    float ridge3 = -0.048 + hill3 + 0.205 * smoothstep(-0.08, 0.58, az);
    ridge3 += (0.011 + 0.016 * sp3) * (0.65 + 0.35 * sat(pines));
    if (seam > 0.0) {
        float altHill = 0.019 * sin(otherAz * 5.0 + 1.8) + 0.015 * (fbm4(vec2(otherAz * 4.8 + 11.2, 8.3)) - 0.5);
        float altTips = spruceRidgeProfile(otherAz, 62.0, 12.4);
        float altRidge = -0.048 + altHill + 0.205 * smoothstep(-0.08, 0.58, otherAz);
        altRidge += (0.011 + 0.016 * altTips) * (0.65 + 0.35 * sat(pines));
        ridge3 = mix(ridge3,altRidge,seam);
    }
    if (rd.y < ridge3) {
        vec3 col3 = shadeForestedSpur(az, rd.y, ridge3, 0.38, vec2(58.0, 78.0), 12.4, pAmt, ag, mAmt, t);
        if (seam > 0.0) { col3 = mix(col3,shadeForestedSpur(otherAz, rd.y, ridge3, 0.38, vec2(58.0, 78.0), 12.4, pAmt, ag, mAmt, t),seam); }
        sky = mix(sky, col3, 1.0 - smoothstep(ridge3 - 0.0020, ridge3, rd.y));
    }

    // Second drifting valley mist streamer tucked lower between Spur 2 and Spur 3 right above the gorge river.
    float mistY2 = -0.048 + 0.014 * sin(az * 5.2 + 0.8);
    if (seam > 0.0) { mistY2 = mix(mistY2,-0.048 + 0.014 * sin(otherAz * 5.2 + 0.8),seam); }
    float vMist2 = exp(-sq((az + 0.03) * 3.1)) * exp(-sq((rd.y - mistY2) / (0.026 + 0.018 * mAmt)));
    float wisp2 = fbm4(vec2(az * 11.0 - 0.16 * sin(t), rd.y * 30.0 + 0.10 * cos(t) + 3.4));
    if (seam > 0.0) { wisp2 = mix(wisp2,fbm4(vec2(otherAz * 11.0 - 0.16 * sin(t), rd.y * 30.0 + 0.10 * cos(t) + 3.4)),seam); }
    sky = mix(sky, vec3(0.28, 0.34, 0.45), sat(vMist2 * smoothstep(0.30, 0.78, wisp2) * (0.35 + 0.44 * mAmt)));

    // Lower forested spur seen through the arches.
    float hill4 = 0.016 * sin(az * 6.4 - 1.2) + 0.014 * (fbm4(vec2(az * 5.6 + 19.5, 13.1)) - 0.5);
    float sp4 = spruceRidgeProfile(az, 54.0, 19.3);
    float ridge4 = -0.082 + hill4 + 0.095 * (1.0 - smoothstep(-0.65, -0.05, az)) + 0.075 * smoothstep(0.05, 0.52, az);
    ridge4 += (0.011 + 0.016 * sp4) * (0.65 + 0.35 * sat(pines));
    if (seam > 0.0) {
        float altHill = 0.016 * sin(otherAz * 6.4 - 1.2) + 0.014 * (fbm4(vec2(otherAz * 5.6 + 19.5, 13.1)) - 0.5);
        float altTips = spruceRidgeProfile(otherAz, 54.0, 19.3);
        float altRidge = -0.082 + altHill + 0.095 * (1.0 - smoothstep(-0.65, -0.05, otherAz)) + 0.075 * smoothstep(0.05, 0.52, otherAz);
        altRidge += (0.011 + 0.016 * altTips) * (0.65 + 0.35 * sat(pines));
        ridge4 = mix(ridge4,altRidge,seam);
    }
    if (rd.y < ridge4) {
        vec3 col4 = shadeForestedSpur(az, rd.y, ridge4, 0.18, vec2(48.0, 68.0), 19.3, pAmt, ag, mAmt, t);
        if (seam > 0.0) { col4 = mix(col4,shadeForestedSpur(otherAz, rd.y, ridge4, 0.18, vec2(48.0, 68.0), 19.3, pAmt, ag, mAmt, t),seam); }
        // Darken deep valley bottom organically toward the misty river canyon floor without washing into flat grey.
        float deepShade = mix(0.68, 1.0, smoothstep(-0.26, -0.06, rd.y));
        sky = mix(sky, col4 * deepShade, 1.0 - smoothstep(ridge4 - 0.0020, ridge4, rd.y));
    }

    return sky*vec3(0.62,0.71,0.78);
}

vec3 evalAlpenglowSky(vec3 rd, float t, vec3 eye) {
    vec2 axis = normalize(vec2(-0.86,0.50));
    float side = dot(rd.xz,vec2(axis.y,-axis.x));
    float ahead = dot(rd.xz,axis);
    if (abs(side)+abs(ahead)<0.000001) { ahead = 0.000001; }
    float angle = atan(side,ahead);
    return alpineChart(rd,t,eye,angle);
}

// Evaluate one 3D drooping-whorl alpine spruce along chord [t0, t1] inside its bounding cylinder.
// Returns vec4(premultipliedColor.rgb, opacity).
vec4 evalSingleSpruce(vec3 eye, vec3 ray, float t0, float t1, vec3 basePos, float treeH, float treeR, float h1, float h2, float h3, vec3 sunDir, float pAmt, float ag, float mAmt) {
    vec3 acc = vec3(0.0);
    float trans = 1.0;
    float span = t1 - t0;
    float dt = span * 0.25;
    for (int s = 0; s < 4; s++) {
        if (trans < 0.04) { break; }
        float ts = t0 + (float(s) + 0.5) * dt;
        vec3 sp = eye + ray * ts;
        float ly = sp.y - basePos.y;
        if (ly < -0.2 || ly > treeH) { continue; }
        float u = sat(ly / treeH);
        vec2 relXZ = sp.xz - basePos.xz;
        float r = length(relXZ);

        // Tapered dark trunk core subtly visible near the lower skirt and through outer bough gaps.
        float trunkR = 0.095 * (1.0 - 0.72 * u) * (0.75 + 0.35 * h3);
        float trunkHit = (1.0 - smoothstep(trunkR * 0.7, trunkR * 1.25, r)) * (1.0 - smoothstep(0.32, 0.75, u));

        // Multi-tiered drooping spruce bough whorls with star-shaped azimuthal branch lobes.
        float envR = treeR * pow(max(0.0, 1.0 - u), 0.74) * (0.48 + 0.52 * smoothstep(0.0, 0.13, u));
        float wFreq = 2.25 + 1.05 * h2;
        float wp = (ly + 0.42 * r) * wFreq + h1 * 6.0;
        float wFrac = fract(wp);
        float wTierId = floor(wp);
        float tierSkirt = 0.75 + 0.35 * pow(max(0.0, 1.0 - wFrac), 0.72);

        float ang = atan(relXZ.y, relXZ.x + 1e-6);
        float lobes = 5.0 + floor(h3 * 2.99);
        float branchLobe = 0.81 + 0.22 * cos(ang * lobes + wTierId * 2.399 + h1 * 6.283);

        // Organic 3D needle-cluster breakup carving jagged branch tips and tiny sky gaps.
        float needle = noise2(vec2(ang * 3.6 + ly * 2.4 + h2 * 13.7, r * 4.8 + ly * 2.9 + h1 * 9.1));
        float fineN = noise2(vec2(sp.x * 5.2 + sp.z * 3.7, sp.y * 6.1 + h3 * 7.0));
        float boughR = envR * tierSkirt * branchLobe + (needle - 0.46) * 0.28 * treeR * (1.0 - 0.55 * u);
        float radialFrac = r / max(0.08, boughR);
        float crownMask = (1.0 - smoothstep(boughR - 0.22, boughR + 0.08, r)) * smoothstep(0.02, 0.10, u);
        float gapMask = smoothstep(0.20, 0.64, needle * 0.62 + fineN * 0.38 + 0.46 * (1.0 - sat(radialFrac)));
        float foliage = crownMask * gapMask;

        float stepAlpha = sat(max(foliage * 0.86, trunkHit * 0.94));
        if (stepAlpha < 0.02) { continue; }

        // Volumetric 3D bough shading: deep dark interior AO, alpine spruce/larch species tint, dusk + alpenglow rim.
        vec2 dirXZ = relXZ / max(0.05, r);
        vec3 bn = normalize(vec3(dirXZ.x * 0.78, 0.48 + 0.40 * (1.0 - wFrac), dirXZ.y * 0.78));
        float outer = sat(radialFrac * 0.85 + u * 0.32);
        float coreAO = mix(0.22, 1.0, smoothstep(0.15, 0.92, outer));
        float ndl = sat(dot(bn, sunDir));
        float skyFill = 0.30 + 0.70 * sat(bn.y * 0.55 + 0.45);

        // Varied conifer palette: deep blue-black Norway spruce, rich emerald pine, subtle olive-larch highlights.
        vec3 deepSpruce = mix(vec3(0.008, 0.022, 0.016), vec3(0.012, 0.028, 0.014), h3) * pAmt;
        vec3 tipSpruce = mix(vec3(0.036, 0.074, 0.036), vec3(0.068, 0.102, 0.042), h2) * pAmt;
        vec3 leafAlb = mix(deepSpruce, tipSpruce, sat(0.45 * outer + 0.35 * fineN + 0.20 * u));

        vec3 sCol = leafAlb * coreAO * (
            vec3(0.32, 0.42, 0.56) * skyFill +
            vec3(1.15, 0.62, 0.44) * ndl * (0.45 + 0.55 * ag) * smoothstep(-1.0, 14.0, sp.y)
        );
        // Subtle rosy coral alpenglow grazing high cliff-top and ridge-crest spruce boughs.
        float highCrown = smoothstep(10.0, 23.0, sp.y) * smoothstep(0.38, 0.96, u);
        sCol += vec3(0.078, 0.040, 0.024) * ag * highCrown * (0.35 + 0.65 * ndl) * coreAO;

        if (trunkHit > foliage) {
            sCol = vec3(0.034, 0.026, 0.020) * (0.35 + 0.65 * skyFill);
        }
        sCol = applyAlpineFog(sCol, ts, ray, mAmt, ag);
        acc += sCol * stepAlpha * trans;
        trans *= (1.0 - stepAlpha);
    }
    return vec4(acc, 1.0 - trans);
}

// Traverse the support cells front to back. Sample branch structure only
// along the portion of the ray inside the tapered crown.
vec4 compositeConifers(vec3 eye, vec3 ray, vec3 bgCol, float depth, vec3 sunDir) {
    float pAmt = 0.55+0.85*sat(pines);
    float ag = 0.45+0.85*sat(alpenglow);
    float cellSize = 1.86;
    float farT = min(64.0,depth);
    float tCur = max(1.0,min((eye.x-18.2)/max(-ray.x,0.01),(eye.y-10.5)/max(-ray.y,0.01)));
    tCur = min(tCur,(eye.z+24.0)/max(-ray.z,0.01));
    tCur = min(tCur,(-6.0-eye.z)/max(ray.z,0.01));
    if (rigChanged()) {
        vec3 invTree = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001));
        vec3 standA = (vec3(-66.959,-5.099,-59.519)-eye)*invTree;
        vec3 standB = (vec3(74.399,32.999,44.639)-eye)*invTree;
        vec3 startOn = min(standA,standB);
        vec3 endOn = max(standA,standB);
        tCur = max(0.01,max(startOn.x,max(startOn.y,startOn.z)));
        farT = min(farT,min(endOn.x,min(endOn.y,endOn.z)));
    }
    float invA = 1.0/max(0.00001,dot(ray.xz,ray.xz));
    vec2 cell = floor((eye.xz+ray.xz*tCur)/cellSize);
    vec2 stepDir = 2.0*step(vec2(0.0),ray.xz)-vec2(1.0);
    vec2 absDir = max(abs(ray.xz),vec2(1e-5));
    vec2 tDelta = vec2(cellSize)/absDir;
    vec2 nextBound = (cell+max(stepDir,vec2(0.0)))*cellSize;
    vec2 tMax = (nextBound-eye.xz)/(absDir*stepDir);
    float trans = 1.0;
    float opticalDepth = 0.0;
    vec3 col = vec3(0.0);
    for (int i = 0; i < 51; i++) {
        if (trans < 0.035 || tCur >= farT) { break; }
        float y = eye.y+ray.y*tCur;
        if (y > 33.0 || y < -5.1) { break; }
        ivec2 id = ivec2(cell)+ivec2(36,32);
        if (!rigChanged() && (id.x >= 56 || id.y < 8)) { break; }
        if (id.x < 0 || id.x >= 76 || id.y < 0 || id.y >= 56) { break; }
        vec4 root = texelFetch(standTex,id,0);
        if (root.w>0.0 && y < root.z+root.w+2.7*abs(ray.y) && y>root.z-0.31-2.7*abs(ray.y)) {
            vec2 axis = root.xy-eye.xz;
            float mid = dot(axis,ray.xz)*invA;
            vec2 perp = axis-mid*ray.xz;
            float hitY = eye.y+ray.y*mid-root.z;
            vec2 margin = abs(root.xy-(cell+vec2(0.5))*cellSize);
            float radius = min(0.92-max(margin.x,margin.y),0.226*root.w);
            float disc = sq(radius)-dot(perp,perp);
            if (disc>0.0 && hitY<root.w+radius*sqrt(invA)*abs(ray.y) && hitY> -radius*sqrt(invA)*abs(ray.y)) {
                float halfChord = sqrt(disc*invA);
                float lo = max(0.01,mid-halfChord);
                float hi = min(farT,mid+halfChord);
                if (lo<hi) {
                    float a = hash21(ivec2(roundEven((cell+vec2(4.21,1.67))*100.0)));
                    float b = hash21(ivec2(roundEven((cell.yx+vec2(1.92,13.0))*100.0)));
                    float c = fract(9.14*a+3.2*b);
                    vec4 tree = evalSingleSpruce(eye,ray,lo,hi,vec3(root.x,root.z,root.y),root.w,radius,a,b,c,sunDir,pAmt,ag,mist);
                    col += tree.rgb*trans;
                    opticalDepth += mid*tree.a*trans;
                    trans *= 1.0-tree.a;
                }
            }
        }
        if (tMax.x < tMax.y) {
            tCur = tMax.x;
            tMax.x += tDelta.x;
            cell.x += stepDir.x;
        } else {
            tCur = tMax.y;
            tMax.y += tDelta.y;
            cell.y += stepDir.y;
        }
    }
    return vec4(col+trans*bgCol,opticalDepth+trans*depth);
}
vec3 renderPass(vec2 uv) {
    vec2 res = max(resolution,vec2(1.0));
    vec2 film = (uv-vec2(0.5))*res/min(res.y,res.x*1.24);
    float t = fract(time)*TAU;
    float phase = fract(travel)*TAU-2.19911486;
    float swing = sin(phase);
    float boom = cos(phase);
    vec3 eye = vec3(28.8+3.6*boom+(drift-0.5)*4.0,14.2+1.45*sin(phase+0.45)+(altitude-0.5)*4.6,-14.0+5.2*swing);
    vec3 targetPoint = vec3(2.5,11.55+0.88*swing,0.88+1.35*swing);
    vec3 fwd = normalize(targetPoint-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    vec3 ray = normalize(fwd*1.14+right*film.x+up*film.y);
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,12.0);
        ray = normalize(rigDirection(fwd*1.14+rigFov()*(right*film.x+up*film.y),right,up,fwd));
        if (eye.y<groundProfile(eye.xz).x ||
            (eye.z>10.0 && eye.z>faceProfile(eye.xy) && eye.y<groundProfile(eye.xz).y && bore(eye)>0.0)) {
            return vec3(0.007,0.006,0.009);
        }
    }
    vec3 sunDir = normalize(vec3(0.29,0.29,-0.92));
    float bestT = 84.0;
    float material = 0.0;
    float entry = max(0.2,(eye.x-9.75)/max(0.01,-ray.x));
    float exitT = (eye.x+0.12)/max(0.01,-ray.x);
    // Clip from either bank, along the tracks and from inside a bay.
    // Include the curve of the outer pier near the south end.
    if (rigChanged()) {
        vec3 invRay = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001));
        vec3 aabbA = (vec3(-0.12,-7.0,-24.05)-eye)*invRay;
        vec3 aabbB = (vec3(10.41,12.51,22.05)-eye)*invRay;
        vec3 first = min(aabbA,aabbB);
        vec3 last = max(aabbA,aabbB);
        entry = max(0.018,max(first.x,max(first.y,first.z)));
        exitT = min(last.x,min(last.y,last.z));
    }
    float d = entry;
    if (entry<=exitT && (rigChanged() || (ray.x < -0.10 && (ray.y < 0.0 || eye.y+ray.y*entry<12.6)))) {
        for (int i = 0; i < 112; i++) {
            if (d > min(65.0,exitT)) { break; }
            if (i>=62 && !rigChanged()) { break; }
            vec3 p = eye+ray*d;
            vec2 hit = bridge(p);
            if (hit.x < 0.00047*d) {
                bestT = d;
                material = hit.y;
                break;
            }
            d += max(0.014,hit.x*0.77);
        }
    }
    float gT = traceGorge(eye,ray,bestT);
    vec3 col = vec3(0.0);
    if (gT < bestT) {
        bestT = gT;
        col = shadeGorge(eye+ray*gT,ray,sunDir);
    } else if (material > 0.0) {
        vec3 p = eye+ray*bestT;
        vec3 v = vec3(0.017,0.0,0.0);
        vec3 n = normalize(vec3(bridge(p+v).x-bridge(p-v).x,
                                bridge(p+v.yxz).x-bridge(p-v.yxz).x,
                                bridge(p+v.yzx).x-bridge(p-v.yzx).x)+vec3(1e-6));
        col = shadeViaduct(p,n,material,ray,sunDir,bestT);
    } else {
        col = evalAlpenglowSky(ray,t,eye);
    }
    if (ray.y < -0.10 || (rigChanged() && ray.y < -0.0001)) {
        float waterT = (-3.58-eye.y)/ray.y;
        vec3 wp = eye+ray*waterT;
        float bank = abs(wp.z-3.0*sin(0.14*wp.x+0.8));
        if (waterT<bestT && bank<3.8) {
            float curl = noise2(vec2(wp.x*3.8+0.15*sin(t),wp.z*11.0+0.19*cos(t)));
            float foam = smoothstep(0.52,0.91,curl)*smoothstep(0.5,1.82,bank);
            float shade = smoothstep(1.1,4.2,abs(wp.x-viaductX(wp.z)));
            col = (0.41+0.59*shade)*mix(vec3(0.008,0.026,0.035),vec3(0.068,0.12,0.16),0.34*curl+0.47*foam);
            bestT = waterT;
        }
    }
    if (bestT < 84.0) { col = applyAlpineFog(col,bestT,ray,mist,0.45+0.85*alpenglow); }
    for (int i = 0; i < 6; i++) {
        float z = float(i)*6.0-12.0;
        vec3 offset = vec3(viaductX(z)+1.015,10.45,z)-eye;
        float l = dot(offset,ray);
        if (l<=0.0 || l>bestT+0.20) { continue; }
        vec3 delta = offset-l*ray;
        float r2 = dot(delta,delta);
        vec3 lampColor = mix(vec3(2.6,1.05,0.21),vec3(2.8,0.11,0.02),step(4.5,float(i)));
        col += lamps*lampColor*(exp(-r2*170.0)*1.85+exp(-r2*9.0)*0.062);
    }
    vec4 covered = compositeConifers(eye,ray,col,bestT,sunDir);
    col = covered.rgb;
    // Integrate valley mist along the visible ray, held low in the river
    // trough. Use the canopy opacity to weight the path length.
    if (mist>0.01 && ray.y < -0.035) {
        float start = max(0.0,(eye.y-9.0)/(-ray.y));
        float endT = min(covered.w,(eye.y+2.0)/(-ray.y));
        float dw = max(0.0,endT-start)/8.0;
        float tau = 0.0;
        for (int k = 0; k < 8; k++) {
            if (dw < 0.001) { break; }
            vec3 p = eye+ray*(start+(float(k)+0.5)*dw);
            vec2 field = vec2(0.142*p.x+0.085*p.z,0.45*p.y-0.035*p.z);
            float air = noise2(field+vec2(sin(t),0.43*cos(t)));
            float eddy = noise2(field*2.64+vec2(air+0.8*cos(t),air+0.30*sin(t)));
            float fall = exp(-sq((p.y-2.5-2.0*air)*0.54)-sq((p.z-1.5)*0.12));
            tau += fall*smoothstep(0.31,0.75,air*0.55+0.45*eddy)*(1.0-smoothstep(9.0,24.0,p.x));
        }
        col = mix(col,vec3(0.105,0.136,0.187),1.0-exp(-tau*dw*mist*0.054));
    }
    return max(col,vec3(0.0));
}
vec4 draw(vec2 uv) { return vec4(renderPass(uv),1.0); }

void main() { fragColor = draw(v_texCoord); }
