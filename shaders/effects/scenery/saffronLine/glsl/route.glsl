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
uniform float curve;
uniform float snowline;
uniform float sunburst;
uniform float gold;
uniform float windage;
uniform float needles;
uniform float focus;
uniform sampler2D cutTex;
uniform sampler2D peakTex;
uniform sampler2D ledgeTex;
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


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
float saffronView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

float lineZ() {
    if (!rigChanged()) { return 48.0*fract(travel); }
    float advance = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0).z;
    return 48.0*fract(travel+advance/48.0);
}
float curveX(float z) {
    return 0.0043*z*z*(0.58+0.89*curve);
}
vec3 shotOrigin() {
    float t = clockPhase();
    float sway = sin(6.0*t+0.61)*0.025+sin(t*4.0)*0.037;
    return vec3(-0.218+0.38*(approach-0.5)+sway,1.34+0.51*(altitude-0.5)+0.013*sin(t*8.0),0.0);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0);
    // Leave space for the catenary on the lake side. On the uphill
    // side climb over the cut before the camera reaches the larches.
    float dx = max(0.0,abs(eye.x)-0.79);
    float shoulder = mix(0.65,1.44,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.79)+dx/(1.0+dx/shoulder));
    float uphill = smoothstep(0.97,1.95,eye.x);
    eye.y = max(0.41,eye.y)+uphill*(1.62+1.09*max(0.0,eye.x-1.32));
    eye.z = 0.0;
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float up = 1.0-smoothstep(0.56,1.53,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.26);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.011*sin(4.0*t)+0.004*cos(6.0*t));
    vec2 yz = turn(vec2(p.y,1.04-0.172*up),0.066+0.023*sin(2.0*t+0.36));
    vec2 xz = turn(vec2(p.x,yz.y),0.15-0.116*up+0.048*sin(t)-0.06*(approach-0.5));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float saw(float p, float size) { return p-floor(p/size)*size; }
float ridge(float p, float width) { return exp(-sq(p/width)); }

float periodic(vec2 p, float cells) {
    vec2 q = vec2(p.x,p.y*cells/48.0);
    vec2 f = fract(q);
    f = f*f*(vec2(3.0)-2.0*f);
    vec2 a = floor(q);
    float y = saw(a.y,cells);
    float z = saw(a.y+1.0,cells);
    return mix(mix(hashCell(ivec2(vec2(a.x,y))),hashCell(ivec2(vec2(a.x+1.0,y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,z))),hashCell(ivec2(vec2(a.x+1.0,z))),f.x),f.y);
}

vec3 sunward() { return normalize(vec3(-0.957,0.379,0.901)); }

// Ridged limestone spines and bowls with a high snow line. Displace
// the snow boundary down the shadowed gullies and expose bare crests.
float alpineAzimuth(vec2 xz) {
    if (abs(xz.x)<0.0000001) { return 1.570796327*(step(0.0,xz.y)-step(xz.y,0.0)); }
    return atan(xz.y,xz.x);
}

float ringNoise1(float u, float cells, float row) {
    float x = u*cells;
    float i = floor(x);
    float f = fract(x);
    f = f*f*(3.0-2.0*f);
    float a = saw(i,cells);
    float b = saw(i+1.0,cells);
    return mix(hashCell(ivec2(vec2(a,row))),hashCell(ivec2(vec2(b,row))),f);
}

// Seam-free periodic 2D value noise wrapped around exact integer cellsX over 2*PI.
float ringNoise2(float u, float y, float cellsX, float seed) {
    float x = u*cellsX;
    float ix = floor(x);
    float fx = fract(x);
    fx = fx*fx*(3.0-2.0*fx);
    float iy = floor(y);
    float fy = fract(y);
    fy = fy*fy*(3.0-2.0*fy);
    float ax = saw(ix,cellsX);
    float bx = saw(ix+1.0,cellsX);
    float n00 = hashCell(ivec2(vec2(ax,iy+seed)));
    float n10 = hashCell(ivec2(vec2(bx,iy+seed)));
    float n01 = hashCell(ivec2(vec2(ax,iy+1.0+seed)));
    float n11 = hashCell(ivec2(vec2(bx,iy+1.0+seed)));
    return mix(mix(n00,n10,fx),mix(n01,n11,fx),fy);
}

float ringFbm4(float u, float y, float cellsX, float seed) {
    float v = 0.0;
    float a = 0.52;
    float cx = cellsX;
    float py = y;
    for (int i = 0; i < 4; i++) {
        float shear = float(i%2 == 0 ? 1 : -1)*0.11*py/max(1.0,cx);
        v += a*ringNoise2(fract(u+shear),py,cx,seed+float(i)*37.0);
        cx *= 2.0;
        py = py*2.03+7.13;
        a *= 0.5;
    }
    return v;
}

float alpineFbm4(vec2 q) {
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

float tarnShoreElev(float uRing, float az) {
    float coves = 0.024*sin(2.0*az+0.85)+0.018*sin(3.0*az-0.42)+0.011*cos(5.0*az+1.31);
    float detail = 0.016*(ringNoise1(uRing,32.0,19.0)-0.5)+0.008*(ringNoise1(uRing,64.0,47.0)-0.5);
    return -0.132+coves+detail;
}

float peakProfile(float uRing, float az, float layerF) {
    // Broad glacial massifs around 360 degrees with deep passes and soaring horns.
    float ph = layerF*1.37;
    float mountainMass = 0.044*sin(2.0*az+0.72+ph)+0.036*sin(3.0*az-0.91+0.8*ph)
        +0.028*cos(5.0*az+1.64-0.6*ph)+0.019*sin(7.0*az-2.13+1.1*ph);
    float mass = 0.136-0.056*layerF+mountainMass;
    float jag1 = abs(ringFbm4(uRing,layerF*3.7+1.2,32.0,11.0+layerF*53.0)-0.49);
    float jag2 = abs(ringNoise1(uRing,64.0,71.0+layerF*29.0)-0.54);
    float crag = ringNoise1(uRing,128.0,113.0+layerF*19.0)-0.5;
    return mass+0.235*jag1-0.052+0.074*jag2+0.024*crag;
}

// Seam-free 360-degree Cartesian dome alpine sky and sunlit cumulus/cirrus deck.
vec3 alpineSkyDome(vec3 ray, float t) {
    vec3 sun = sunward();
    float lobe = sat(dot(ray,sun));
    float elev = atan(ray.y,max(0.0001,length(ray.xz)));
    vec2 dome = ray.xz/(0.26+max(0.0,ray.y));
    vec2 wind = 0.15*vec2(sin(t),cos(t));
    vec2 wind2 = 0.06*vec2(cos(2.0*t),-sin(2.0*t));
    // High alpine cirrus wisps and sunlit mid-altitude cumulus banners on the 2D dome.
    vec2 cirrusUV = turn(dome,0.44)*vec2(0.88,2.45)+wind*0.7;
    float cirrusWarp = alpineFbm4(cirrusUV*1.15-wind2);
    float cirrus = alpineFbm4(cirrusUV*2.35+vec2(cirrusWarp*1.25,-cirrusWarp*0.7)+wind);
    float cumWarp = alpineFbm4(dome*0.92+wind*0.85);
    vec2 cumUV = dome*1.58+vec2(cumWarp*0.95,-cumWarp*0.78)-wind*0.55;
    float cumDensity = alpineFbm4(cumUV);
    vec2 sunXZ = normalize(sun.xz);
    float cumSun = alpineFbm4(cumUV+sunXZ*0.20);
    float cloudLit = sat(0.52+2.35*(cumDensity-cumSun));
    float horizonFade = smoothstep(0.025,0.24,ray.y);
    vec3 zenithBlue = vec3(0.017,0.178,0.725);
    vec3 midBlue = vec3(0.148,0.475,1.22);
    vec3 horizHaze = vec3(0.39,0.77,1.42);
    vec3 sky = mix(horizHaze,midBlue,smoothstep(0.01,0.24,elev));
    sky = mix(sky,zenithBlue,smoothstep(0.20,0.82,elev));
    // Warm golden solar sky scattering around sunward().
    sky += vec3(0.24,0.19,0.12)*pow(lobe,5.0)*(0.55+0.45*sunburst);
    float cumMask = smoothstep(0.47,0.80,0.58*cumDensity+0.42*cumWarp)*horizonFade;
    float cirrusMask = smoothstep(0.50,0.82,0.52*cirrus+0.48*cirrusWarp)*smoothstep(0.06,0.34,ray.y)*0.68;
    vec3 cloudShade = mix(vec3(0.54,0.68,0.90),vec3(1.16,1.15,1.12),cloudLit);
    cloudShade += vec3(0.28,0.21,0.12)*pow(lobe,6.0)*cloudLit;
    sky = mix(sky,vec3(0.98,1.04,1.14),cirrusMask*0.58);
    sky = mix(sky,cloudShade,cumMask*0.82);
    sky += vec3(0.94,0.67,0.40)*pow(lobe,52.0);
    return sky;
}

// Fast reflected alpine horizon (sky + snowpeak silhouette reflection) for the glacial tarn.
vec3 tarnReflection(vec3 refl, float t) {
    vec3 col = alpineSkyDome(refl,t);
    float rAz = alpineAzimuth(refl.xz);
    float rU = fract(rAz*0.15915494309+0.5);
    float rElev = atan(refl.y,max(0.0001,length(refl.xz)));
    if (rElev < 0.36) {
        float hFar = peakProfile(rU,rAz,0.0);
        float hMid = peakProfile(rU,rAz,2.0);
        float hPeak = max(hFar,hMid);
        float mMask = 1.0-smoothstep(hPeak-0.015,hPeak+0.015,rElev);
        if (mMask > 0.001) {
            float snowBand = smoothstep(0.11+0.05*snowline,0.20+0.05*snowline,rElev);
            float forestBand = 1.0-smoothstep(0.01,0.09,rElev);
            vec3 rockRefl = mix(vec3(0.11,0.23,0.34),vec3(0.82,0.88,0.96),snowBand*0.82);
            rockRefl = mix(rockRefl,mix(vec3(0.06,0.14,0.12),vec3(0.38,0.28,0.09),gold*0.55),forestBand*0.72);
            col = mix(col,rockRefl,mMask*0.88);
        }
    }
    return col;
}

// Full 360-degree high-alpine snowfields, glacial tarn with glints/shore, and dome sky.
vec3 alpine360(vec3 ray, float t) {
    vec3 sun = sunward();
    float az = alpineAzimuth(ray.xz);
    float uRing = fract(az*0.15915494309+0.5);
    float elev = atan(ray.y,max(0.0001,length(ray.xz)));
    float coast = tarnShoreElev(uRing,az);
    vec3 result = vec3(0.0);
    float transmission = 1.0;

    // 1. Dimensional 3D glacial tarn below the far shoreline.
    if (elev < coast+0.004) {
        vec3 eye = camera();
        float dropY = max(6.0,eye.y+42.0);
        float tLake = dropY/max(0.025,-ray.y);
        vec2 lakePos = eye.xz+ray.xz*tLake;
        vec2 wDir = vec2(sin(t),cos(t));
        vec2 wDir2 = vec2(cos(2.0*t),-sin(2.0*t));
        float distFade = 1.0/(1.0+0.0018*tLake);
        // Multi-scale wind-driven alpine lake swells and capillary ripples on the 3D water plane.
        vec2 swellUV = lakePos*0.075+0.26*wDir;
        vec2 capUV = lakePos*0.34-0.38*wDir+0.19*wDir2;
        float w0 = alpineFbm4(swellUV)+0.46*alpineFbm4(capUV);
        float wx = alpineFbm4(swellUV+vec2(0.08,0.0))+0.46*alpineFbm4(capUV+vec2(0.14,0.0));
        float wz = alpineFbm4(swellUV+vec2(0.0,0.08))+0.46*alpineFbm4(capUV+vec2(0.0,0.14));
        float amp = (0.15+0.14*windage)*(0.35+0.65*distFade);
        vec3 wn = normalize(vec3((w0-wx)*amp*4.8,1.0,(w0-wz)*amp*4.8));
        vec3 refl = reflect(ray,wn);
        refl.y = max(0.012,refl.y);
        vec3 envCol = tarnReflection(refl,t);
        float ndv = sat(dot(-ray,wn));
        float fresnel = 0.055+0.84*pow(1.0-ndv,3.8);
        // Glacial flour turquoise basin depth, mineral shallows, shore foam, and reflected bank shadow.
        float shoreGap = max(0.0,coast-elev);
        float bankShadow = exp(-shoreGap*9.5);
        float shallowBand = exp(-shoreGap*34.0);
        float shoreFoam = exp(-sq(shoreGap/0.0038))*(0.45+0.55*ringNoise1(uRing,96.0,61.0));
        float basinVar = alpineFbm4(lakePos*0.016+vec2(3.1,7.4));
        vec3 deepJade = vec3(0.022,0.345,0.485);
        vec3 brightJade = vec3(0.044,0.615,0.745);
        vec3 shallowTurq = vec3(0.145,0.675,0.685);
        vec3 waterBody = mix(deepJade,brightJade,0.45+0.45*basinVar);
        waterBody = mix(waterBody,shallowTurq,shallowBand*0.62);
        waterBody *= 1.0-0.52*bankShadow*(1.0-shallowBand*0.55);
        vec3 lakeCol = mix(waterBody,envCol,fresnel*0.72);
        // Rocky littoral shoreline rim and subtle lapping froth.
        lakeCol = mix(lakeCol,vec3(0.64,0.74,0.76),shoreFoam*0.42);
        // True 3D solar glitter path across wind-rippled water (zero planar clamp seam).
        vec3 hSun = normalize(sun-ray);
        float specDot = sat(dot(wn,hSun));
        float sunTrail = pow(specDot,44.0)*0.48+pow(specDot,240.0)*(1.35+0.95*distFade);
        float sparkle = pow(sat(0.52+0.48*sin(lakePos.x*2.7+lakePos.y*2.3+t)),6.0);
        lakeCol += vec3(1.42,1.22,0.90)*(sunTrail*(0.65+0.35*sparkle))*(0.55+0.70*sunburst)*(1.0-0.65*bankShadow);
        // Soft atmospheric alpine distance veil near the far shore.
        lakeCol = mix(lakeCol,vec3(0.22,0.50,0.74),0.20*bankShadow);
        float cover = smoothstep(0.0,0.0035,coast-elev);
        result += cover*lakeCol;
        transmission = 1.0-cover;
        if (transmission <= 0.001) { return result; }
    }

    // 2. Four 360-degree high-alpine limestone & snowfield ranges (nearest f=3 to highest f=0).
    for (int i = 0; i < 4; i++) {
        if (elev > 0.44) { break; }
        float f = float(3-i);
        float h = peakProfile(uRing,az,f);
        float d = h-elev;
        if (d < -0.0025) { continue; }
        // Ridge tangent slope along azimuth for 3D directional alpine sun lighting.
        // Trace descending spurs and couloirs away from the crest.
        float skirt = smoothstep(0.0,0.16,d);
        float seam = ringFbm4(fract(uRing+elev*0.039),elev*8.91,93.0,303.0+f*27.0);
        float bendFace = min(d,0.22)*(0.053*sin(11.0*az+1.7*f)+0.092*(seam-0.5));
        float du = 0.0011+0.0013*skirt;
        float hR = peakProfile(fract(uRing+bendFace+du),az+(bendFace+du)*6.2831853,f);
        float hL = peakProfile(fract(uRing+bendFace-du),az+(bendFace-du)*6.2831853,f);
        float slopeAz = (hR-hL)/(2.0*du*6.2831853);
        vec3 tanAz = normalize(vec3(-ray.z,0.0,ray.x)+vec3(0.00001,0.0,0.0));
        vec3 radIn = normalize(vec3(-ray.x,0.0,-ray.z)+vec3(0.00001,0.0,0.0));
        float cliffY = elev*7.5+f*2.1;
        float bed = ringFbm4(uRing,cliffY*3.2,48.0,23.0+f*41.0);
        float ice = ringFbm4(fract(uRing+0.008*d),elev*16.0+bed*1.35,64.0,59.0+f*31.0);
        float cut = ringFbm4(fract(uRing-0.006*d),elev*22.0+ice*0.75,96.0,97.0+f*17.0);
        float fissure = ringNoise2(uRing,elev*88.0+bed*2.4,192.0,131.0+f*13.0);
        vec3 mNorm = normalize(radIn*0.62+vec3(0.0,0.58,0.0)-tanAz*(slopeAz*mix(1.13,0.43,skirt)+(cut-0.5)*2.11+(fissure-0.5)*0.97+(ice-0.49)*1.38));
        float sunFace = sat(dot(mNorm,sun)*1.25+0.12*(ice-0.5));
        float glint = sat((sunFace*0.82+ice*0.42+cut*0.36-0.62)*3.1);
        float forest = ringFbm4(uRing,elev*38.0,128.0,167.0+f*23.0);
        // Snowfields fill shadowed couloirs and cling to upper peaks above snowline.
        float snowBias = elev+0.155*(ice-0.49)+0.115*(cut-0.5)+0.075*sat(2.4*d)-0.082*f+snowline*0.078;
        float glacier = smoothstep(0.125,0.162,snowBias);
        vec3 shade = mix(vec3(0.056,0.124,0.222),vec3(0.135,0.238,0.285),f*0.26);
        vec3 sunlit = vec3(0.86,0.66,0.44)*(0.28+cut*1.12);
        vec3 granite = mix(shade,sunlit,glint)*(0.68+0.56*fissure);
        vec3 snow = mix(vec3(0.21,0.36,0.64),vec3(1.76,1.68,1.50),smoothstep(0.36,0.62,sunFace*0.61+cut*0.47+0.3*(fissure-0.5)));
        float spall = ringFbm4(fract(uRing+0.015*elev),elev*56.0-d*75.0+ice*4.2,160.0,211.0+f*11.0);
        float veil = smoothstep(0.10,0.23,elev);
        vec3 rock = mix(granite,snow,glacier*smoothstep(0.18,0.54,spall+0.16*veil));
        rock *= 0.66+0.68*spall;
        // Steep limestone bedding strata and shadowed gullies.
        float strata = ringFbm4(fract(uRing-0.012*elev),elev*118.0-d*95.0+ice*2.8,144.0,251.0+f*7.0);
        float chasm = smoothstep(0.0,0.13,abs(strata+0.16*cut-0.57));
        rock *= (0.88+0.26*strata)*(1.0-0.46*(1.0-chasm)*smoothstep(0.02,0.11,d));
        // Subalpine dark spruce and golden autumn larch belt descending to the tarn shore.
        float woods = sat((0.068-elev)*12.5+(forest-0.58)*2.35);
        vec3 spruce = vec3(0.030,0.094,0.082);
        vec3 larch = mix(vec3(0.27,0.24,0.09),vec3(0.56,0.34,0.06),gold*0.75);
        rock = mix(rock,mix(spruce,larch,glint*forest),woods);
        rock += vec3(0.46,0.27,0.055)*sq(glint)*smoothstep(0.46,0.82,forest)*woods*(0.65+0.55*gold);
        // Sunlit alpine meadow terraces and glacial meltwater threads above the shore.
        float terrace = smoothstep(0.52,0.72,forest+0.29*cut-0.11)*ridge(elev-coast-0.068,0.048);
        float river = abs(elev-coast-0.058-0.026*sin(9.0*az)-0.024*forest);
        float farms = ringNoise2(uRing,elev*320.0+bed*2.4,256.0,293.0+f*5.0);
        rock = mix(rock,vec3(0.41,0.46,0.17)*(0.32+farms),terrace*woods*0.74);
        rock += vec3(0.58,0.56,0.34)*ridge(river,0.0020)*woods*forest;
        rock += vec3(0.76,0.60,0.45)*smoothstep(0.76,0.96,farms)*terrace;
        // Crisp valley aerial perspective haze.
        float haze = (0.255-0.038*f)+0.135*exp(-sq((elev+0.055)*5.4));
        rock = mix(rock,vec3(0.165,0.405,0.695),haze);
        float cover = smoothstep(-0.0018,0.0018,d);
        result += transmission*cover*rock;
        transmission *= 1.0-cover;
        if (transmission <= 0.001) { return result; }
    }

    // 3. Seamless 360-degree dome sky above the peaks.
    return result+transmission*alpineSkyDome(ray,t);
}

// Ridged limestone spines and bowls with a high snow line. Displace
// the snow boundary down the shadowed gullies and expose bare crests.
vec3 alpineAuthored(vec3 ray, float t) {
    float scaleZ = max(0.36,abs(ray.z));
    if (!rigChanged()) { scaleZ = ray.z; }
    float x = ray.x/scaleZ-0.083*cos(t)+0.013*sin(t*2.0);
    float y = ray.y/scaleZ;
    vec3 sun = sunward();
    float lobe = sat(dot(ray,sun));
    vec2 p = vec2(x,y);
    vec2 wind = 0.18*vec2(sin(t),cos(t));
    // Accumulate only the visible strata, from the lake toward the sky.
    vec3 result = vec3(0.0);
    float transmission = 1.0;
    float coast = -0.133-0.084*ridge(x+0.531,0.233)+0.019*(fbm(vec2(x*36.0,4.3))-0.46);
    if (y < coast) {
        vec2 water = ray.xz/max(0.06,-ray.y);
        float glimmer = fbm(water*vec2(15.23,48.13)+wind);
        float stripe = fbm(vec2(24.91*x,1.3+4.211*y)+wind*0.3);
        float bank = exp((y-coast)*9.3);
        vec3 jade = mix(vec3(0.035,0.559,0.713),vec3(0.026,0.167,0.182),bank);
        jade += vec3(0.18,0.424,0.577)*stripe*stripe*bank;
        jade *= 0.73+0.456*glimmer;
        jade += vec3(1.346,1.165,0.876)*sq(glimmer)*ridge(x+0.979,0.146);
        float cover = smoothstep(0.0,0.003,coast-y);
        result += cover*jade;
        transmission = 1.0-cover;
        if (transmission == 0.0) { return result; }
    }
    for (int i = 0; i < 4; i++) {
        if (y > 0.451) { break; }
        float f = float(3-i);
        float u = x-0.014*f*cos(t);
        float pos = u*5.44+f*16.38;
        float mass = 0.14-0.057*f+0.079*ridge((u+0.3-0.082*f),0.169);
        mass += 0.059*ridge(u-0.169,0.093)-0.099*ridge(u+0.563,0.211)*smoothstep(1.0,3.0,f);
        if (y > mass+0.219) { continue; }
        float jag = abs(fbm(vec2(pos,f))-0.493);
        float h = mass+0.221*jag-0.061+0.079*abs(noise2(vec2(pos*1.793,f+0.032))-0.57);
        h += 0.037*(fbm(vec2(pos*7.41,3.51))-0.5);
        h += 0.029*ridge(u+0.254,0.029);
        float d = h-y;
        if (d < -0.002) { continue; }
        vec2 cliff = vec2(pos,y*6.77);
        float bed = fbm(cliff*4.41);
        float ice = fbm(vec2(4.3*pos+27.41*d,y*15.81)+vec2(bed*1.46));
        float cut = fbm(vec2(pos-d*4.17,2.65*y)*8.12+vec2(ice*0.63));
        float fissure = noise2(vec2(pos-d*7.8,y*4.629)*21.62);
        float glint = sat((ice*0.991+cut*0.76-0.81)*3.81);
        float forest = fbm(vec2(61.31*u,42.73*y));
        float glacier = smoothstep(0.131,0.163,y+0.167*(ice-0.497)+0.13*(cut-0.5)+0.086*sat(2.518*d)-0.089*f+snowline*0.071);
        vec3 shade = mix(vec3(0.059,0.121,0.208),vec3(0.131,0.231,0.271),f*0.27);
        vec3 sunlit = vec3(0.847,0.651,0.434)*(0.27+cut*1.18);
        vec3 granite = mix(shade,sunlit,glint)*(0.69+0.574*fissure);
        vec3 snow = mix(vec3(0.217,0.357,0.627),vec3(1.78,1.68,1.49),smoothstep(0.449,0.581,cut+0.071*glint+0.191*(fissure-0.5)));
        float spall = fbm(vec2(213.0*u+124.0*y,61.0*y-91.0*d)+vec2(ice*7.3));
        float veil = smoothstep(0.11,0.23,y);
        vec3 rock = mix(granite,snow,glacier*smoothstep(0.19,0.56,spall+0.14*veil));
        rock *= 0.641+0.73*spall;
        float strata = fbm(vec2(101.7*u-49.8*y,287.9*y-122.3*d)+vec2(ice*3.21));
        float chasm = smoothstep(0.0,0.13,abs(strata+0.17*cut-0.583));
        rock *= (0.89+0.284*strata)*(1.0-0.51*(1.0-chasm)*smoothstep(0.021,0.117,d));
        float woods = sat((0.074-y)*12.0+(forest-0.6)*2.44);
        rock = mix(rock,mix(vec3(0.032,0.093,0.084),vec3(0.272,0.243,0.094),glint*forest),woods);
        rock += vec3(0.446,0.265,0.057)*sq(glint)*smoothstep(0.48,0.83,forest)*woods;
        float terrace = smoothstep(0.52,0.71,forest+0.31*cut-0.116)*ridge(y-coast-0.071,0.048);
        float river = abs(y-coast-0.062-0.031*sin(14.1*u)-0.029*forest);
        float farms = noise2(vec2(u*253.0,y*571.0)+vec2(3.17*bed));
        rock = mix(rock,vec3(0.413,0.47,0.17)*(0.29+farms),terrace*woods*0.79);
        rock += vec3(0.591,0.561,0.321)*ridge(river,0.0019)*woods*forest;
        rock += vec3(0.79,0.611,0.47)*smoothstep(0.761,0.961,farms)*terrace;
        float haze = (0.259-0.037*f)+0.144*exp(-sq((y+0.06)*5.3));
        rock = mix(rock,vec3(0.155,0.388,0.675),haze);
        float cover = smoothstep(-0.0015,0.0015,d);
        result += transmission*cover*rock;
        transmission *= 1.0-cover;
        if (transmission == 0.0) { return result; }
    }
    float vapor = fbm(p*vec2(2.53,12.5)+wind);
    float streak = fbm(p*vec2(6.8,34.1)+vec2(vapor*1.97)+wind);
    vec3 sky = mix(vec3(0.271,0.711,1.53),vec3(0.019,0.199,0.731),smoothstep(0.061,0.451,y));
    float cloud = smoothstep(0.46,0.841,0.57*vapor+0.49*streak);
    sky = mix(sky,vec3(1.03,1.08,1.15),0.79*cloud);
    sky += vec3(0.92,0.65,0.391)*pow(lobe,57.0);
    return result+transmission*sky;
}

vec3 alpine(vec3 ray, float t) {
    float motion = saffronView();
    vec3 authored = vec3(0.0);
    if (motion < 1.0) { authored = alpineAuthored(ray,t); }
    if (motion <= 0.0) { return authored; }
    vec3 full = alpine360(ray,t);
    if (motion >= 1.0) { return full; }
    return mix(authored,full,motion);
}

vec4 slopeData(float x, float z) {
    vec2 g = vec2(clamp(x/0.047+271.5,0.0,638.99),16.0*(z+lineZ())-0.5);
    vec2 f = fract(g);
    int y = int(saw(floor(g.y),768.0));
    ivec2 a = ivec2(int(g.x),y);
    ivec2 b = ivec2(int(g.x),(y+1)%768);
    vec4 c = mix(texelFetch(cutTex,a,0),texelFetch(cutTex,a+ivec2(1,0),0),f.x);
    vec4 d = mix(texelFetch(cutTex,b,0),texelFetch(cutTex,b+ivec2(1,0),0),f.x);
    return mix(c,d,f.y);
}
// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
float cutPatch(vec4 h, vec2 uv, vec2 vel, float height, float dy, float span) {
    if (height+min(dy,0.0)*span>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
    vec2 sl = h.yz-vec2(h.x);
    float twist = h.x-h.y-h.z+h.w;
    float c = height-h.x-dot(uv,sl)-twist*uv.x*uv.y;
    if (c<=0.0) { return 0.0; }
    float m = dy-dot(vel,sl)-twist*dot(uv,vel.yx);
    float q = -twist*vel.x*vel.y;
    float disc = m*m-4.0*q*c;
    if (disc>=0.0) {
        float denom = sqrt(disc)-m;
        if (denom>0.0000001) {
            float root = 2.0*c/denom;
            if (root<=span) { return root; }
        }
    }
    return 100.0;
}

vec4 corners(ivec2 cell, int index) {
    int j = (cell.y%768+768)%768;
    int k = (j+1)%768;
    int i = cell.x;
    return vec4(texelFetch(cutTex,ivec2(i,j),0)[index],texelFetch(cutTex,ivec2(i+1,j),0)[index],
                texelFetch(cutTex,ivec2(i,k),0)[index],texelFetch(cutTex,ivec2(i+1,k),0)[index]);
}

// Grid X follows the parabolic rail cut. Solve the exit on either
// side of its apex, then intersect a short chord in the finest cell.
float exitSpan(vec2 g, vec2 speed, float bend, float size) {
    vec2 block = floor(g/size);
    float z = 1000.0;
    if (abs(speed.y)>0.000001) { z = (size*(block.y+step(0.0,speed.y))-g.y)/speed.y; }
    float dx = g.x-block.x*size;
    float disc = speed.x*speed.x-4.0*bend*(size-dx);
    float span = 0.0;
    if (bend<0.00000001) {
        if (abs(speed.x)<0.000001) { return z; }
        return min(z,(step(0.0,speed.x)*size-dx)/speed.x);
    }
    if (speed.x > 0.0 && disc > 0.0) {
        span = 2.0*(size-dx)/(speed.x+sqrt(disc));
    } else {
        float v = sqrt(speed.x*speed.x+4.0*bend*dx);
        if (speed.x > 0.0) { span = 0.5*(speed.x+v)/bend; }
        else { span = 2.0*dx/max(0.000001,v-speed.x); }
    }
    return min(z,span);
}

float hillside(vec3 eye, vec3 ray) {
    if (ray.y>=1.17*max(0.0,ray.x)) { return 134.0; }
    float bend = curveX(ray.z)/0.047;
    vec2 speed = vec2(ray.x/0.047,16.0*ray.z);
    vec2 origin = vec2(eye.x/0.047+271.5,16.0*lineZ()-0.5);
    float a = 0.0;
    float coarse = 0.0;
    float fine = 0.0;
    for (int i = 0; i < 520; i++) {
        if (a > 74.0) { break; }
        float t = a+0.000021;
        vec2 g = origin+t*vec2(speed.x-bend*t,speed.y);
        vec2 v = vec2(speed.x-2.0*bend*t,speed.y);
        if (g.x < 1.0 || g.x >= 639.0) { break; }
        float y = eye.y+a*ray.y;
        if (g.x<292.0 && y>0.48 && ray.y>=0.0 && v.x<=0.0) { break; }
        if (t >= coarse) {
            coarse = t+exitSpan(g,v,bend,16.0);
            ivec2 tile = ivec2(int(g.x)/16,((int(floor(g.y))+1536)%768)/16);
            float top = texelFetch(peakTex,tile,0).x;
            if (min(y,eye.y+ray.y*coarse)>top+0.0001) {
                a = coarse;
                continue;
            }
        }
        if (t >= fine) {
            fine = t+exitSpan(g,v,bend,4.0);
            ivec2 tile = ivec2(int(g.x)/4,((int(floor(g.y))+1536)%768)/4);
            float top = texelFetch(ledgeTex,tile,0).x;
            if (min(y,eye.y+ray.y*fine)>top+0.0001) {
                a = fine;
                continue;
            }
        }
        vec2 cell = floor(g);
        float b = t+exitSpan(g,v,bend,1.0);
        vec4 h = corners(ivec2(cell),0);
        vec2 uv = origin+a*vec2(speed.x-bend*a,speed.y)-cell;
        vec2 chord = vec2(speed.x-bend*(a+b),speed.y);
        float root = cutPatch(h,uv,chord,y,ray.y,b-a);
        if (root < 99.0) { return a+root; }
        a = b;
    }
    return 134.0;
}
float sunlight(vec3 p) {
    float x = p.x-curveX(p.z);
    float z = p.z+lineZ()+0.547*x+0.166*p.y;
    float sun = periodic(vec2(0.51*x,z),13.0);
    float leaf = periodic(vec2(2.17*x,z),136.0);
    float bole = ridge(saw(z-0.43,8.0)-4.0,0.17);
    float mast = ridge(saw(p.z+lineZ()+0.732*(x+1.654)-4.1,12.0)-6.0,0.116);
    return 1.0-0.87*sat(smoothstep(0.591,0.841,sun+leaf*0.273)+bole+mast);
}

// The fallen needles lie at different angles on the ballast and sleepers.
vec3 litter(vec3 base, float x, float z, float d) {
    if (d>15.0 || abs(x)>1.81) { return base; }
    float cover = periodic(vec2(1.83*x,z),41.0);
    if (cover < 0.32) { return base; }
    vec2 grid = vec2(17.0*x,16.0*z);
    vec2 cell = vec2(floor(grid.x),saw(floor(grid.y),768.0));
    vec2 p = fract(grid)-vec2(0.5);
    float id = hashCell(ivec2(cell));
    vec2 a = turn(p,16.41*id);
    vec2 b = turn(p+vec2(0.091,-0.042),29.1*id);
    float gap = min(max(abs(a.x)-0.023,abs(a.y)-0.31),max(abs(b.x)-0.033,abs(b.y)-0.36));
    float aa = clamp(9.1*d/min(resolution.y,1.26*resolution.x),0.018,0.331);
    float coverTip = 1.0-smoothstep(-aa,aa,gap);
    float seeds = smoothstep(0.39,0.78,cover+0.24*id);
    return mix(base,vec3(1.19,0.51,0.027)*(0.39+0.71*id),gold*seeds*coverTip*(1.0-smoothstep(5.0,15.0,d)));
}

vec3 gravel(vec3 p, vec3 rd, float dist) {
    float x = p.x-curveX(p.z);
    float z = p.z+lineZ();
    vec4 cell = slopeData(x,p.z);
    float h = 0.033+0.0013*dist;
    float dx = slopeData(x+h,p.z).x-slopeData(x-h,p.z).x;
    float dz = slopeData(x,p.z+h).x-slopeData(x,p.z-h).x;
    vec3 n = normalize(vec3(-dx,h*2.0,-dz));
    float grit = periodic(vec2(x*25.13+2.9*p.y,z),1311.0);
    float shard = periodic(vec2(x*63.3-23.79*p.y,z),2719.0);
    float line = periodic(vec2(12.1*x-32.0*p.y,z),531.0);
    float silt = 0.38*cell.y+0.58*cell.w+0.63*grit;
    float sun = sunlight(p);
    float key = sat(dot(n,sunward())+0.33*shard);
    float gloss = pow(sat(dot(reflect(rd,n),sunward())),9.0);
    vec3 mineral = mix(vec3(0.059,0.036,0.029),vec3(0.649,0.545,0.498),sat(silt-0.192));
    float dry = smoothstep(0.49,0.717,cell.z+grit*0.211);
    float edge = smoothstep(1.07,2.61,abs(x));
    mineral = mix(mineral,vec3(0.654,0.314,0.042)*(0.3+line),dry*edge*0.43);
    mineral *= 0.338+0.64*line+0.68*shard;
    float fall = smoothstep(0.721,0.919,grit+shard*0.2);
    mineral = mix(mineral,vec3(1.163,0.474,0.038),fall*gold*0.79);
    float steel = abs(abs(x-0.129)-0.738);
    float timber = abs(saw(z+0.32,0.60)-0.3);
    sun *= 1.0-0.86*max(ridge(steel,0.157),ridge(x-0.09,0.108));
    mineral *= 1.0-0.793*(1.0-smoothstep(0.087,0.209,timber))*(1.0-smoothstep(1.017,1.16,abs(x)));
    if (x > 1.12) {
        // Oblique bedding planes intersect the cut. Shadow the undercut
        // and break the upper faces with a fine silvery mica grain.
        // Blocks split along the rake and across a second joint set.
        // Project the smaller seams across the escarpment and its ledges.
        float rake = x*0.98+z*0.25+0.34*cell.y+0.096*cell.z;
        float rift = -x*0.41+z*0.625+0.31*cell.y+0.041*cell.w;
        float tilt = 1.71*p.y-0.93*x+0.375*z+0.23*cell.y+0.037*grit;
        float fissure = abs(fract(tilt+0.083*cell.w)-0.5);
        float crack = min(abs(fract(rake+0.024*grit+0.41)-0.5),abs(fract(rift+0.034*line)-0.5));
        float joint = smoothstep(0.004,0.062,crack)*smoothstep(0.0,0.069,fissure);
        float layer = periodic(vec2(9.3*p.y-4.21*x,z+0.11*p.y),297.0);
        float speck = periodic(vec2(67.37*p.y-30.71*x,z+0.17*p.y),2513.0);
        float grain = periodic(vec2(117.39*x+81.3*p.y,z+0.37*x),5324.0);
        float jointLight = ridge(crack-0.067,0.013)*(0.19+layer);
        float face = sat(0.17+0.61*cell.y+0.47*layer-0.21*cell.w);
        float shardLight = smoothstep(0.31,0.73,0.61*cell.z+0.48*fract(tilt));
        float mica = pow(sat(0.67*grain+0.55*line),12.0);
        vec3 rock = mix(vec3(0.091,0.099,0.117),vec3(0.73,0.68,0.61),sq(face));
        rock *= (0.251+0.47*speck+0.69*grain)*(0.16+0.94*joint)*(0.48+0.84*shardLight);
        rock += vec3(0.21,0.19,0.159)*jointLight+vec3(0.31,0.27,0.21)*mica*grit;
        float mat = smoothstep(0.49,0.91,cell.z+0.14*grit)*smoothstep(0.04,0.81,n.y);
        rock = mix(rock,vec3(0.61,0.264,0.039)*sq(layer+0.31*line),mat);
        mineral = mix(mineral,rock,smoothstep(1.17,1.99,x));
        float ledge = slopeData(x-0.271,p.z+0.249).x;
        float bank = slopeData(x-0.72,p.z+0.67).x;
        sun *= mix(1.0,0.13+0.87*smoothstep(-0.071,0.067,min(p.y+0.097-ledge,p.y+0.263-bank)),smoothstep(1.41,2.41,x));
    }
    if (abs(x) < 1.99 && dist < 16.1) {
        // Nearest two centres give a broken stone face with a recessed
        // joint. Wrap the lattice at the same spacing as the ballast.
        vec2 pts = vec2(x*22.93,z*23.0);
        vec2 anchor = floor(pts);
        vec2 rel = fract(pts);
        float a = 4.0;
        float b = 4.0;
        vec2 axis = vec2(0.0);
        float graniteMix = 0.0;
        for (int j = 0; j < 9; j++) {
            vec2 cellId = vec2(float(j%3),float(j/3))-vec2(1.0);
            vec2 tile = anchor+cellId;
            tile = vec2(tile.x,saw(tile.y,1104.0));
            float m = hashCell(ivec2(tile));
            vec2 grain = vec2(m,hashCell(ivec2(tile+vec2(2437.0,17.0))));
            vec2 dr = rel-cellId-vec2(0.166)-grain*0.668;
            float r2 = dot(dr,dr);
            if (r2 < a) {
                b = a;
                a = r2;
                axis = dr;
                graniteMix = m;
            } else {
                b = min(b,r2);
            }
        }
        float face = sat(0.51+0.384*shard+dot(axis,vec2(-0.97,0.59)));
        float gap = smoothstep(0.0,0.225,b-a);
        vec3 pebble = mix(vec3(0.081,0.076,0.061),vec3(0.629,0.543,0.491),sq(graniteMix));
        pebble *= (0.16+0.93*gap)*(0.173+1.12*face);
        pebble += vec3(1.29,0.583,0.061)*sq(face)*smoothstep(0.678,0.928,shard+0.24*graniteMix)*gold;
        mineral = mix(mineral,pebble,0.698*(1.0-smoothstep(4.71,16.1,dist))*(1.0-smoothstep(1.23,1.99,abs(x))));
    }
    mineral = litter(mineral,x,z,dist);
    vec3 diffuse = vec3(0.163,0.198,0.261)+vec3(2.31,1.743,1.294)*sun*key;
    vec3 color = mineral*diffuse+vec3(0.46,0.301,0.21)*gloss*grit*sun;
    return mix(color,vec3(0.29,0.42,0.587),smoothstep(8.0,78.0,dist)*0.72);
}

// Rail, rail head, rack, fastenings and ties each have their own depth.
// Fade tooth and sleeper contrast before the gaps go subpixel.
vec4 trackSurface(vec3 eye, vec3 ray, vec4 below) {
    if (ray.y >= -0.012) { return below; }
    vec4 hit = below;
    for (int k = 0; k < 5; k++) {
        float h = 0.197;
        if (k == 1) { h = 0.151; }
        if (k == 2) { h = 0.107; }
        if (k == 3) { h = 0.081; }
        if (k == 4) { h = 0.057; }
        float d = (h-eye.y)/ray.y;
        if (d >= hit.a || d > 72.0) { break; }
        vec3 p = eye+d*ray;
        float x = p.x-curveX(p.z);
        if (abs(x) > 1.16) { continue; }
        float z = p.z+lineZ();
        float side = abs(x)-0.738;
        float gauge = abs(side);
        float u = abs(saw(z+0.3,0.60)-0.3);
        float teeth = saw(z,0.125);
        vec3 albedo = vec3(0.0);
        float spec = 0.0;
        if (k == 0 && gauge < 0.041) {
            float bevel = 1.0-smoothstep(0.029,0.041,gauge);
            albedo = mix(vec3(0.103,0.048,0.024),vec3(0.201,0.193,0.171),bevel);
            spec = 0.041+0.61*ridge(side-0.029,0.004)+0.29*ridge(side+0.023,0.009);
        } else if (k == 1 && abs(x) < 0.054) {
            // Intersect the near vertical face of the next tooth when the
            // ray passes through a gap. Distance to that face is in rail space.
            float recess = smoothstep(0.042,0.057,teeth);
            float advance = recess*(0.125-teeth)/max(0.00001,abs(ray.z));
            float travelD = min(advance,-0.035/ray.y);
            d += travelD;
            p = eye+d*ray;
            float wearMask = 1.0-smoothstep(5.0,18.0,d);
            float lip = ridge(teeth-0.007,0.005);
            float front = 1.0-smoothstep(0.0,0.021,-ray.y*travelD);
            float top = mix(0.48,1.0-recess,wearMask);
            albedo = vec3(0.024,0.016,0.013)+vec3(0.211,0.153,0.115)*top;
            albedo *= 0.59+0.41*front;
            spec = (0.084*top+0.238*lip*wearMask+0.091*ridge(abs(x)-0.049,0.004))*front;
        } else if (k == 2 && gauge < 0.152 && u < 0.072) {
            float r = length(vec2(gauge-0.104,u));
            float nut = 1.0-smoothstep(0.019,0.024,r);
            albedo = vec3(0.042,0.025,0.014)*(0.81+nut+0.39*ridge(r-0.037,0.004));
            spec = 0.237*ridge(r-0.021,0.003)+0.172*nut+0.059*ridge(u-0.066,0.004);
        } else if (k == 3 && (gauge < 0.068 || abs(x) < 0.068)) {
            albedo = vec3(0.032,0.017,0.011);
            spec = 0.039*ridge(gauge-0.061,0.005);
        } else if (k == 4 && u < 0.108 && abs(x) < 1.084) {
            float fiber = periodic(vec2(x*5.2,z),2381.0);
            float split = periodic(vec2(x*1.9,z),5143.0);
            albedo = mix(vec3(0.106,0.051,0.029),vec3(0.443,0.328,0.251),fiber*split);
            albedo *= (0.231+0.77*smoothstep(0.0,0.031,0.109-u))*(0.218+smoothstep(0.031,0.145,gauge));
            albedo = litter(albedo,x,z,d);
            albedo = mix(albedo,below.rgb,0.72*smoothstep(13.0,45.0,d));
        } else { continue; }
        float sun = sunlight(p);
        float wear = periodic(vec2(x*39.0,z),79.0);
        float speck = periodic(vec2(59.12*x,z),2124.0);
        albedo *= 0.39+0.537*wear+0.586*speck;
        spec *= 0.637+0.56*speck;
        if (k == 0) {
            float grazing = ridge(d-6.33-1.87*sin(2.0*clockPhase()+(2.0*step(0.0,x)-1.0)),0.684);
            spec += grazing*(0.274+0.457*speck);
        }
        vec3 lit = albedo*(vec3(0.214,0.26,0.343)+vec3(1.881,1.32,0.688)*sun);
        lit += spec*vec3(1.047,0.985,0.929)*(0.43+sun)*(0.676+wear);
        hit = vec4(mix(lit,vec3(0.27,0.389,0.57),smoothstep(14.0,69.0,d)*0.86),d);
        break;
    }
    return hit;
}

// Clip a straight ray against a curved strip in rail coordinates.
// Between the two sides of its apex x(t) is monotone. Once it has
// entered a strip, the next signed periodic face is the only candidate
// needed on that interval, even for a ray parallel to a sleeper.
vec4 railStrip(vec4 best, vec3 eye, vec3 ray, vec3 parabola, vec4 section, vec3 repeatZ, float key) {
    float first = (section.w-eye.y)/ray.y;
    float last = min((section.z-eye.y)/ray.y,best.x);
    if (first>=last) { return best; }
    float bend = parabola.z;
    float apex = clamp(0.5*parabola.y/max(0.00000001,bend),first,last);
    float offset = parabola.x-section.x;
    for (int branch = 0; branch<2; branch++) {
        float a = first;
        float b = apex;
        if (branch==1) { a = apex; b = last; }
        if (b<=a) { continue; }
        float x0 = offset+a*(parabola.y-bend*a);
        float x1 = offset+b*(parabola.y-bend*b);
        if (min(x0,x1)>section.y || max(x0,x1)< -section.y) { continue; }
        float d = a;
        float face = 0.0;
        if (abs(x0)>section.y) {
            float delta = clamp(x0,-section.y,section.y)-x0;
            float speed = parabola.y-2.0*bend*a;
            float disc = max(0.0,speed*speed-4.0*bend*delta);
            float divisor = speed+sign(delta)*sqrt(disc);
            if (abs(divisor)<0.00000001) { continue; }
            d += 2.0*delta/divisor;
            face = sign(x0);
        }
        if (repeatZ.x>0.0) {
            float z = eye.z+ray.z*d+lineZ();
            float u = saw(z-repeatZ.y+0.5*repeatZ.x,repeatZ.x)-0.5*repeatZ.x;
            if (abs(u)>repeatZ.z) {
                if (abs(ray.z)<0.00000001) { continue; }
                float gap = saw(-sign(ray.z)*u-repeatZ.z,repeatZ.x);
                d += gap/abs(ray.z);
                face = -2.0*sign(ray.z);
            }
        }
        if (d>b || d>=best.x || d<first) { continue; }
        if (abs(offset+d*(parabola.y-bend*d))>section.y+0.000007) { continue; }
        return vec4(d,key,face,section.w);
    }
    return best;
}

vec4 solidTrack(vec3 eye,vec3 ray,vec4 below) {
    if (ray.y>=-0.000001) { return below; }
    float endD = min(72.0,below.a);
    if ((0.197-eye.y)/ray.y>=endD) { return below; }
    vec3 parabola = vec3(eye.x-curveX(eye.z),ray.x-2.0*curveX(1.0)*eye.z*ray.z,curveX(ray.z));
    vec4 best = vec4(endD,-1.0,0.0,0.0);
    vec3 continuous = vec3(0.0);
    for (int i = 0; i<2; i++) {
        float baseX = (2.0*float(i)-1.0)*0.738;
        best = railStrip(best,eye,ray,parabola,vec4(baseX,0.041,0.148,0.197),continuous,0.0);
        best = railStrip(best,eye,ray,parabola,vec4(baseX,0.015,0.081,0.148),continuous,5.0);
        best = railStrip(best,eye,ray,parabola,vec4(baseX,0.068,0.057,0.081),continuous,3.0);
        best = railStrip(best,eye,ray,parabola,vec4(baseX,0.152,0.057,0.107),vec3(0.6,0.0,0.072),2.0);
    }
    best = railStrip(best,eye,ray,parabola,vec4(0.0,0.054,0.116,0.151),vec3(0.125,0.02475,0.02475),1.0);
    best = railStrip(best,eye,ray,parabola,vec4(0.0,0.054,0.081,0.116),continuous,6.0);
    best = railStrip(best,eye,ray,parabola,vec4(0.0,0.068,0.057,0.081),continuous,3.0);
    best = railStrip(best,eye,ray,parabola,vec4(0.0,1.084,-0.061,0.057),vec3(0.60,0.0,0.108),4.0);
    if (best.y<0.0) { return below; }
    float d = best.x;
    int k = int(best.y);
    vec3 p = eye+ray*d;
    float x = p.x-curveX(p.z);
    float z = p.z+lineZ();
    float side = abs(x)-0.738;
    float gauge = abs(side);
    float u = abs(saw(z+0.3,0.60)-0.3);
    float drop = max(0.0,best.w-p.y);
    float edge = 1.0-smoothstep(0.0,0.009,drop);
    vec3 n = vec3(0.0,1.0,0.0);
    if (abs(best.z)==1.0) { n = normalize(vec3(1.0,0.0,-2.0*curveX(1.0)*p.z))*best.z; }
    if (abs(best.z)==2.0) { n = vec3(0.0,0.0,0.5*best.z); }
    vec3 albedo = vec3(0.032,0.017,0.011);
    float spec = 0.0;
    if (k==0) {
        float bevel = 1.0-smoothstep(0.029,0.041,gauge);
        albedo = mix(vec3(0.103,0.048,0.024),vec3(0.201,0.193,0.171),bevel);
        spec = 0.041+0.61*ridge(side-0.029,0.004)+0.29*ridge(side+0.023,0.009);
        float grazing = ridge(d-6.33-1.87*sin(2.0*clockPhase()+(2.0*step(0.0,x)-1.0)),0.684);
        spec += grazing*(0.274+0.457*periodic(vec2(59.12*x,z),2124.0));
    } else if (k==1 || k==6) {
        float wearMask = 1.0-smoothstep(5.0,18.0,d);
        float tooth = abs(saw(z+0.03775,0.125)-0.0625);
        float lip = ridge(tooth-0.01775,0.005);
        float top = mix(0.48,edge*step(float(k),1.0),wearMask);
        albedo = vec3(0.024,0.016,0.013)+vec3(0.211,0.153,0.115)*top;
        spec = 0.084*top+0.238*lip*wearMask+0.091*ridge(abs(x)-0.049,0.004);
    } else if (k==2) {
        float r = length(vec2(gauge-0.104,u));
        float nut = 1.0-smoothstep(0.019,0.024,r);
        albedo = vec3(0.042,0.025,0.014)*(0.81+nut+0.39*ridge(r-0.037,0.004));
        spec = 0.237*ridge(r-0.021,0.003)+0.172*nut+0.059*ridge(u-0.066,0.004);
    } else if (k==4) {
        float fiber = periodic(vec2(x*5.2,z+0.51*drop),2381.0);
        float split = periodic(vec2(x*1.9,z+0.29*drop),5143.0);
        albedo = mix(vec3(0.106,0.051,0.029),vec3(0.443,0.328,0.251),fiber*split);
        albedo *= (0.231+0.77*smoothstep(0.0,0.031,0.109-u))*(0.218+smoothstep(0.031,0.145,gauge));
        if (best.z==0.0) { albedo = litter(albedo,x,z,d); }
        albedo = mix(albedo,below.rgb,0.72*smoothstep(13.0,45.0,d));
    } else {
        spec = 0.039*ridge(gauge-0.061,0.005);
        if (k==5) {
            albedo += vec3(0.041,0.018,0.009)*(0.33+0.67*ridge(p.y-0.113,0.026));
            spec += 0.028*ridge(p.y-0.087,0.007);
        }
    }
    float sun = sunlight(p);
    float wear = periodic(vec2(x*39.0+drop*9.0,z),79.0);
    float speck = periodic(vec2(59.12*x+drop*39.0,z),2124.0);
    if (best.z!=0.0) {
        float gap = p.y-slopeData(x,p.z).x;
        albedo *= (0.52+0.48*smoothstep(0.0,0.053,gap))*(0.72+0.28*edge);
        sun *= 0.29+0.71*sat(dot(n,sunward())+0.13);
        spec *= 0.12+0.88*edge;
    }
    albedo *= 0.39+0.537*wear+0.586*speck;
    spec *= 0.637+0.56*speck;
    vec3 lit = albedo*(vec3(0.214,0.26,0.343)+vec3(1.881,1.32,0.688)*sun);
    lit += spec*vec3(1.047,0.985,0.929)*(0.43+sun)*(0.676+wear);
    vec3 color = mix(lit,vec3(0.27,0.389,0.57),smoothstep(14.0,69.0,d)*0.86);
    return vec4(mix(color,below.rgb,smoothstep(46.0,69.0,d)),d);
}

vec4 track(vec3 eye, vec3 ray, vec4 below) {
    float motion = saffronView();
    vec4 surface = vec4(0.0);
    if (motion<1.0) { surface = trackSurface(eye,ray,below); }
    if (motion<=0.0) { return surface; }
    vec4 spatial = solidTrack(eye,ray,below);
    if (motion>=1.0) { return spatial; }
    return mix(surface,spatial,motion);
}

float outline(vec2 q, vec2 b) {
    vec2 s = abs(q)-b;
    return length(max(s,vec2(0.0)))+min(0.0,max(s.x,s.y));
}

// The stem, insulators and cast trim turn around the vertical axis.
// The openwork support is framed on the tangent plane of the mast.
float mastDistance(vec3 p, float breadth) {
    vec2 q = p.xy;
    float deep = abs(p.z);
    float radial = length(p.xz);
    float width = 0.053+0.041*sat(1.0-p.y/4.91);
    float stem = max(radial-width,abs(p.y-2.557)-2.25);
    float ring = min(abs(p.y-4.547),min(abs(p.y-0.641),abs(p.y-3.584)));
    float collar = max(radial-width-0.044,ring-0.043);
    float dome = length(vec2(radial,p.y-4.825))-0.082;
    float e = max(min(stem,min(dome,collar)),deep-0.14*breadth);
    float plinth = max(max(abs(q.x)-0.226,deep-0.226*breadth),abs(q.y+0.145)-0.527);
    e = min(e,plinth);
    if (q.y<3.3) { return min(e,3.5-q.y); }
    float horiz = max(outline(q-vec2(0.814,4.38),vec2(0.941,0.033)),deep-0.037*breadth);
    e = min(e,horiz);
    float hoop = abs(length(q-vec2(0.88,3.5))-0.837)-0.019;
    hoop = min(hoop,abs(length(q-vec2(0.216,4.148))-0.133)-0.012);
    hoop = min(hoop,abs(length(q-vec2(0.121,3.898))-0.058)-0.008);
    hoop = max(hoop,max(max(-q.x,q.x-0.883),max(3.50-q.y,q.y-4.38)));
    e = min(e,max(hoop,deep-0.019*breadth));
    float c = min(abs(q.x-0.216),abs(q.x-0.907));
    float glass = max(length(vec2(c,p.z))-0.038-0.016*cos(74.0*q.y),abs(q.y-4.393)-0.114);
    e = min(e,max(glass*0.636,deep-0.055*breadth));
    float endRod = outline(q-vec2(1.712,4.247),vec2(0.022,0.151));
    float tie = max(abs(q.y-4.291+0.115*q.x)-0.012,max(0.204-q.x,q.x-1.712));
    e = min(e,max(min(endRod,tie*0.99),deep-0.022*breadth));
    return e;
}

float mastHit(vec3 eye, vec3 ray, vec3 invRay, float limit, float breadth) {
    vec3 mid = (vec3(0.76,2.12,0.0)-eye)*invRay;
    vec3 halfRun = abs(invRay)*vec3(0.99,2.8,0.228*breadth);
    vec3 lo = mid-halfRun;
    vec3 hi = mid+halfRun;
    float d = max(0.002,max(lo.x,max(lo.y,lo.z)));
    float stop = min(limit,min(hi.x,min(hi.y,hi.z)));
    if (d>=stop) { return 1000.0; }
    for (int j = 0; j<52; j++) {
        vec3 p = eye+ray*d;
        float gap = mastDistance(p,breadth);
        if (gap<0.00029+0.000019*d) { return d; }
        d += gap*0.976;
        if (d>=stop) { break; }
    }
    return 1000.0;
}

vec4 linePass(vec3 eye, vec3 ray, vec4 bg, float motion) {
    vec4 hit = bg;
    float oz = lineZ()-10.1;
    float stepZ = 12.0;
    float z0 = -saw(oz,stepZ);
    vec3 invRay = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    if (abs(ray.z)<0.00001 && motion<=0.0) { return hit; }
    if (ray.z<0.0) { stepZ = -stepZ; z0 += 12.0; }
    for (int k = 0; k < 8; k++) {
        if (k==0 && motion<=0.0) { continue; }
        float z = z0+float(k)*stepZ;
        float x0 = curveX(z)-1.712;
        float d = 0.0;
        if (motion>0.0) {
            float axial = z*(2.0*step(0.0,ray.z)-1.0);
            if (axial-0.23>abs(ray.z)*min(hit.a,74.0)) { break; }
            if (axial< -0.23) { continue; }
            vec3 origin = eye-vec3(x0,0.0,z);
            d = mastHit(origin,ray,invRay,min(hit.a,74.0),motion);
            if (d>=min(hit.a,74.0)) { continue; }
        } else {
            d = z/ray.z;
            if (d > hit.a+0.49 || d > 74.0) { break; }
        }
        vec2 q = eye.xy+ray.xy*d-vec2(x0,0.0);
        float width = 0.053+0.041*sat(1.0-q.y/4.91);
        if (q.x < -0.381 || q.x > 1.961 || q.y < -0.78 || q.y > 5.01) { continue; }
        bool brass = false;
        bool lens = false;
        bool rock = false;
        float e = max(abs(q.x)-width,abs(q.y-2.557)-2.25);
        float horiz = outline(q-vec2(0.814,4.38),vec2(0.941,0.033));
        e = min(e,horiz);
        float dome = length(q-vec2(0.0,4.825))-0.082;
        e = min(e,dome);
        if (dome < 0.0) { brass = true; }
        float ring = min(abs(q.y-4.547),min(abs(q.y-0.641),abs(q.y-3.584)));
        float collar = max(abs(q.x)-width-0.044,ring-0.043);
        e = min(e,collar);
        if (collar < 0.0) { brass = true; }
        float plinth = outline(q-vec2(0.0,-0.145),vec2(0.226,0.527));
        e = min(e,plinth);
        if (plinth <= 0.0) { rock = true; }
        if (q.y > 3.50) {
            if (q.x > 0.0 && q.x < 0.883 && q.y < 4.38) {
                float hoop = abs(length(q-vec2(0.88,3.5))-0.837)-0.019;
                e = min(e,hoop);
                e = min(e,abs(length(q-vec2(0.216,4.148))-0.133)-0.012);
                e = min(e,abs(length(q-vec2(0.121,3.898))-0.058)-0.008);
            }
            float c = min(abs(q.x-0.216),abs(q.x-0.907));
            float glass = max(c-0.038-0.016*cos(74.0*q.y),abs(q.y-4.393)-0.114);
            if (glass < 0.0) { lens = true; }
            e = min(e,glass);
            e = min(e,outline(q-vec2(1.712,4.247),vec2(0.022,0.151)));
            if (q.x > 0.204 && q.x < 1.712) {
                e = min(e,abs(q.y-4.291+0.115*q.x)-0.012);
            }
        }
        if ((e < 0.0 || motion>0.0) && d < hit.a) {
            float glint = ridge(q.x+0.031,0.017);
            float sheen = 0.014+0.049*ridge(q.y-4.407,0.01)+0.57*glint+0.063*ridge(q.x-0.045,0.021);
            vec3 iron = vec3(0.034,0.024,0.027)+vec3(0.671,0.482,0.367)*max(0.0,sheen);
            iron += vec3(0.247,0.214,0.183)*ridge(e,0.007);
            if (brass) { iron = iron*2.68+vec3(0.163,0.073,0.01); }
            if (rock) {
                float granite = fbm(q*14.11)+0.34*noise2(q*131.47);
                iron = vec3(0.318,0.263,0.218)*sq(granite)*(0.531+1.84*ridge(q.x+0.166,0.036));
                iron += vec3(0.698,0.428,0.171)*ridge(q.y-0.369,0.01);
            }
            if (lens) { iron = vec3(0.16,0.837,0.626)*(0.696+0.64*sin(q.y*87.0)); }
            if (motion>0.0) {
                float offset = eye.z+ray.z*d-z;
                float around = length(vec2(q.x,offset));
                float sideLight = sat((-q.x-0.19*offset)/max(0.001,around));
                if (rock || q.y<0.383) {
                    vec2 grainPoint = vec2(q.x+offset*0.63,q.y+0.21*offset);
                    float fleck = fbm(grainPoint*14.11)+0.34*noise2(grainPoint*131.47);
                    vec3 stone = vec3(0.318,0.263,0.218)*sq(fleck)*(0.531+0.54*sideLight);
                    stone += vec3(0.698,0.428,0.171)*ridge(q.y-0.369,0.01);
                    iron = mix(iron,stone,motion*smoothstep(0.09,0.225,abs(offset)));
                } else if (!lens) {
                    iron *= 1.0+motion*(0.52*sideLight-0.16)*smoothstep(0.007,0.044,abs(offset));
                }
            }
            float fog = smoothstep(6.0,86.0,d);
            hit = vec4(mix(iron,vec3(0.308,0.402,0.566),fog),d);
        }
    }
    if (motion>0.0) {
        if (max(eye.y,eye.y+ray.y*min(hit.a,69.0))<3.6 || min(eye.y,eye.y+ray.y*min(hit.a,69.0))>4.9) { return hit; }
        float footprint = rigFov()/max(100.0,min(resolution.y,resolution.x*1.26));
        // Orthogonal projection keeps the catenary finite even straight
        // across the line. Split at the turn of a nearly end-on span.
        for (int k = -1; k<7; k++) {
            float a = z0+float(k)*stepZ;
            if (k<0 && abs(a+stepZ)>0.51) { continue; }
            if (abs(a)>69.0 || a*sign(stepZ)>hit.a*abs(ray.z)+0.51) { break; }
            vec3 startPoint = vec3(curveX(a),4.09,a)-eye;
            vec3 chord = vec3(curveX(a+stepZ)-curveX(a),0.0,stepZ);
            vec3 line = chord-ray*dot(chord,ray);
            vec3 origin = startPoint-ray*dot(startPoint,ray);
            float u0 = sat(-dot(origin,line)/max(0.000001,dot(line,line)));
            if (length(origin+u0*line)>0.86) { continue; }
            vec3 lift = vec3(0.0,1.0,0.0)-ray*ray.y;
            for (int i = 0; i<2; i++) {
                float level = 0.29*float(i);
                float sag = 0.06+0.56*float(i);
                vec3 start = origin+level*lift;
                float best = 10.0;
                float dist = 0.0;
                for (int m = 0; m<3; m++) {
                    float u = sat(-dot(start,line)/max(0.000001,dot(line,line)));
                    if (m>0) {
                        if (dot(line,line)>4.0*sag*sag) { break; }
                        u = float(m-1);
                    }
                    for (int j = 0; j<5; j++) {
                        vec3 tangent = line+sag*(2.0*u-1.0)*lift;
                        vec3 offset = start+u*line-(sag*u*(1.0-u))*lift;
                        u = sat(u-dot(tangent,offset)/max(0.0000001,dot(tangent,tangent)));
                    }
                    float rise = level-sag*u*(1.0-u);
                    float d = dot(startPoint+u*chord,ray)+rise*ray.y;
                    float gap = length(origin+u*line+rise*lift);
                    if (d>0.015 && d<min(hit.a,68.0) && gap<best) {
                        best = gap;
                        dist = d;
                    }
                }
                if (dist<=0.0) { continue; }
                float px = max(0.0001,0.67*footprint*dist);
                float mask = (1.0-smoothstep(0.011-px,0.011+px,best))*min(1.0,0.023/px);
                if (mask>0.0) {
                    vec3 tint = mix(vec3(0.035,0.025,0.017),vec3(0.42,0.54,0.761),smoothstep(12.0,67.0,dist));
                    hit = vec4(mix(hit.rgb,tint,mask),dist);
                }
            }
        }
    }
    if (motion>=1.0 || abs(ray.z)<0.00001) { return hit; }
    if (ray.y > 0.028 || (rigChanged() && eye.y>3.7)) {
        // Find the nearest point on each sagging wire in the plane
        // transverse to the view. A height solve alone misses nearly
        // tangent rays when the far wire crosses the horizon.
        vec2 slope = ray.xy/ray.z;
        float footprint = 1.0/max(100.0,min(resolution.y,resolution.x*1.26));
        for (int k = 0; k < 7; k++) {
            float a = z0+float(k)*stepZ;
            if (abs(a) > 68.0 || a*(2.0*step(0.0,ray.z)-1.0) > hit.a*abs(ray.z)) { break; }
            vec2 origin = vec2(curveX(a),4.09)-eye.xy-slope*a;
            vec2 delta = vec2(curveX(a+stepZ)-curveX(a),0.0)-slope*stepZ;
            if (max(origin.y,origin.y+delta.y)< -0.42 || min(origin.y,origin.y+delta.y)>0.35) { continue; }
            if (abs(origin.x) > abs(delta.x)+0.38) { continue; }
            for (int i = 0; i < 2; i++) {
                vec2 start = origin+vec2(0.0,0.29*float(i));
                float sag = 0.06+0.56*float(i);
                float u = sat(-dot(start,delta)/max(0.0001,dot(delta,delta)));
                for (int j = 0; j < 3; j++) {
                    vec2 tangent = delta+vec2(0.0,sag*(2.0*u-1.0));
                    vec2 offset = start+u*delta-vec2(0.0,sag*u*(1.0-u));
                    u = sat(u-dot(tangent,offset)/max(0.0001,dot(tangent,tangent)));
                }
                float d = (a+u*stepZ)/ray.z;
                if (d <= 0.1 || d > 68.0 || d > hit.a) { continue; }
                float gap = length(start+u*delta-vec2(0.0,sag*u*(1.0-u)));
                float px = 0.67*footprint*d;
                float mask = 1.0-smoothstep(0.011-px,0.011+px,gap);
                if (mask > 0.0) {
                    vec3 tint = mix(vec3(0.035,0.025,0.017),vec3(0.42,0.54,0.761),smoothstep(12.0,67.0,d));
                    hit = vec4(mix(hit.rgb,tint,mask),d);
                }
            }
        }
    }
    return hit;
}

// The ironwork has a finite cross-section even at small view angles.
// Preserve the authored thin lines as the camera approaches its home.
vec4 powerline(vec3 eye, vec3 ray, vec4 bg) {
    float amount = saffronView();
    vec4 line = bg;
    for (int lp = 0; lp < 2; lp++) {
        bool run = (lp == 0) ? (amount < 1.0) : (amount > 0.0);
        if (run) {
            vec4 passCol = linePass(eye,ray,bg,float(lp));
            line = (lp == 0) ? passCol : mix(line,passCol,amount);
        }
    }
    return line;
}

vec4 verge(vec3 eye, vec3 ray, vec4 bg, float t) {
    float motion = saffronView();
    bool clipped = ray.y>0.21 || (ray.x<0.0 && ray.y>0.0);
    if (clipped && motion<=0.0) { return bg; }
    float side = 2.0*step(0.0,ray.x)-1.0;
    float bend = curveX(ray.z);
    float dist = bg.a;
    vec3 color = bg.rgb;
    // On a bend the ray can enter the same bank again. Composite the
    // descending and ascending portions of the parabola back to front.
    for (int k = 0; k<36; k++) {
        float f = float(8-k);
        bool farRoot = k<18;
        if (motion>0.0) {
            int slot = k%18;
            if (!farRoot) { slot = 17-slot; }
            f = abs(float(slot)-8.5)-0.5;
            side = 2.0*step(9.0,float(slot))-1.0;
        } else if (k>=9) { break; }
        float x = side*(1.191+0.079*f+0.017*f*f);
        float dx = x-eye.x;
        float disc = ray.x*ray.x-4.0*bend*dx;
        if (disc < 0.0) { continue; }
        float d = 2.0*abs(dx)/max(0.0001,abs(ray.x)+sqrt(disc));
        if (motion>0.0) {
            float r = sqrt(disc);
            if (farRoot) {
                if (ray.x<0.0) { d = 2.0*dx/(ray.x-r); }
                else if (bend>1e-10) { d = (ray.x+r)/(2.0*bend); }
                else { continue; }
            } else {
                if (ray.x>0.0) { d = 2.0*dx/(ray.x+r); }
                else { continue; }
            }
            if (d<=0.001 || d>16.0) { continue; }
        }
        if (d > bg.a || d>16.0) { continue; }
        vec3 p = eye+d*ray;
        float z = p.z+lineZ();
        float grid = z*6.0+2.43*f;
        float rootZ = p.z+(0.5-fract(grid))/6.0;
        vec4 bank = slopeData(x,rootZ);
        float y = p.y-bank.x;
        if (y<0.0 || y>0.49) { continue; }
        float seed = periodic(vec2(x*3.77,rootZ+lineZ()),47.0);
        float mass = smoothstep(0.31,0.68,0.81*seed+0.36*bank.z);
        float reach = mass*(0.139+0.023*f)*smoothstep(0.11,0.41,bank.z);
        if (y>reach || reach<0.013) { continue; }
        float v = y/reach;
        float sway = windage*sin(3.0*t+0.91629786*z+0.53*f);
        float row = grid;
        float tuft = hashCell(ivec2(vec2(saw(floor(row),288.0),f)));
        float lateral = fract(row)-0.5;
        float phase = lateral*(19.0-12.11*v)+tuft*7.35+(2.9*sway+2.1*seed-1.0)*v*v;
        float h = 0.61+0.39*cos(floor(phase)*4.37+tuft*6.1);
        float lengthMask = 1.0-smoothstep(0.69,1.02,v*(1.0+0.51*abs(lateral))/max(0.19,h));
        float width = 0.34*(1.0-v*0.83);
        float aa = clamp(41.0*d/min(resolution.y,resolution.x*1.26),0.08,0.47);
        float tip = 1.0-smoothstep(width-aa,width+aa,abs(fract(phase)-0.5));
        float stem = mix(tip,width*2.0,smoothstep(0.26,0.47,aa));
        float opacity = stem*lengthMask*(1.0-smoothstep(0.31,0.5,abs(lateral)))*(1.0-smoothstep(9.0,16.0,d));
        opacity *= smoothstep(0.013,0.061,reach);
        if (motion>0.0) {
            if (clipped || side*ray.x<0.0 || (farRoot && ray.x>0.0)) { opacity *= motion; }
            float transverse = abs(ray.x-2.0*bend*d);
            opacity *= mix(1.0,smoothstep(0.0,0.015,transverse),motion);
        }
        if (opacity<0.019) { continue; }
        vec3 foliage = mix(vec3(0.123,0.139,0.041),vec3(1.39,0.593,0.049),sat(gold*tuft+0.71*v));
        foliage *= (0.23+1.18*v)*(0.31+0.81*sunlight(p))*(0.41+0.91*h);
        color = mix(color,foliage,opacity);
        if (opacity>0.41) { dist = d; }
    }
    return vec4(color,dist);
}

vec4 draw(vec2 uv) {
    float t = clockPhase();
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float d = hillside(eye,ray);
    vec4 hit = vec4(0.0);
    float motion = saffronView();
    vec3 p = vec3(0.0);
    vec3 base = vec3(0.0);
    float x = 0.0;
    float shoulder = 0.0;
    bool needAlpine = (d >= 120.0);
    if (d < 120.0) {
        p = eye+ray*d;
        base = gravel(p,ray,d);
        if (d > 46.0) { needAlpine = true; }
        if (motion>0.0) {
            x = p.x-curveX(p.z);
            float laurel = 1.0-smoothstep(-12.58,-7.81,x);
            float crest = smoothstep(10.01,17.16,x);
            shoulder = motion*max(laurel,crest);
            if (shoulder>0.0) { needAlpine = true; }
        }
    }
    vec3 skyCol = vec3(0.0);
    if (needAlpine) { skyCol = alpine(ray,t); }
    if (d < 120.0) {
        if (d > 46.0) { base = mix(base,skyCol,smoothstep(46.0,69.0,d)); }
        if (shoulder>0.0) {
            float fractured = periodic(vec2(0.73*p.y,p.z+lineZ()),39.0);
            float glint = ridge(x+10.91+fractured,0.91);
            base = mix(base,skyCol,smoothstep(0.0,1.0,shoulder));
            base += vec3(0.101,0.193,0.181)*glint*motion;
        }
        hit = vec4(base,d);
    } else {
        hit = vec4(skyCol,d);
    }
    hit = track(eye,ray,hit);
    hit = verge(eye,ray,hit,t);
    hit = powerline(eye,ray,hit);
    float lobe = pow(sat(dot(ray,sunward())),59.0);
    if (lobe<0.00001) { return hit; }
    vec2 q = ray.xy/ray.z-sunward().xy/sunward().z;
    float gleam = 0.0;
    for (int i = 0; i < 6; i++) {
        vec2 v = turn(q,0.523598776*float(i)+0.07);
        gleam += ridge(v.x,0.003+0.031*abs(v.y))*ridge(v.y,0.123);
    }
    float core = ridge(length(q),0.023)+0.17*ridge(length(q),0.093);
    hit = vec4(hit.rgb+vec3(8.11,5.31,2.27)*sunburst*(core+0.14*gleam)*smoothstep(3.0,13.0,hit.a),hit.a);
    hit = vec4(hit.rgb+vec3(0.21,0.13,0.056)*lobe*sunburst,hit.a);
    return hit;
}

void main() { fragColor = draw(v_texCoord); }
