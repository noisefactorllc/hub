#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunbeams;
uniform float mist;
uniform float foliage;
uniform float water;
uniform float warmth;
uniform sampler2D groveTex;
uniform sampler2D frondsTex;
uniform sampler2D bowerTex;
uniform sampler2D visibilityTex;
uniform sampler2D airTex;
uniform sampler2D bounceTex;
uniform sampler2D landTex;
uniform sampler2D peakTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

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

float timberView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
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

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(
        mix(hash21(ivec2(i)), hash21(ivec2(i + vec2(1.0, 0.0))), u.x),
        mix(hash21(ivec2(i + vec2(0.0, 1.0))), hash21(ivec2(i + vec2(1.0, 1.0))), u.x),
        u.y
    );
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(ivec2(vec2(i.x, y0))), hash21(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hash21(ivec2(vec2(i.x, y1))), hash21(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float fbm3Z(vec2 p, float repY) {
    float v = 0.0;
    float a = 0.52;
    vec2 q = p;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

// Gently meandering coastal redwood ravine creek centerline.
float creekCenterX(float pzLin) {
    float a = pzLin * (TAU / PERIOD_Z);
    return 0.72 * sin(a) - 0.28 * cos(2.0 * a + 0.6);
}

// Extend the channel's rocky upper slopes with staggered strips
// outside the existing banks. The longitudinal wrap stays unchanged.
vec4 ravineVertex(ivec2 cell) {
    int y = (cell.y%768+768)%768;
    if (cell.x>=0 && cell.x<512) { return texelFetch(landTex,ivec2(cell.x,y),0); }
    int strip = int(floor(float(cell.x-64)/448.0));
    int x = cell.x-strip*448;
    int z = ((y+strip*288)%768+768)%768;
    vec4 h = texelFetch(landTex,ivec2(x,z),0);
    if (x>448) {
        vec4 nextBank = texelFetch(landTex,ivec2(x-448,(z+288)%768),0);
        h = mix(h,nextBank,smoothstep(448.0,511.0,float(x)));
    }
    h.x = 3.29+0.53*h.x;
    int edge = clamp(cell.x,0,511);
    float reach = smoothstep(0.0,32.0,float(abs(edge-cell.x)));
    return mix(texelFetch(landTex,ivec2(edge,y),0),h,reach);
}

vec4 channelAt(vec2 p) {
    if (abs(p.x)>7.9843 && timberView()>0.0) {
        vec2 raw = p*32.0+vec2(255.5,-0.5);
        ivec2 cell = ivec2(floor(raw));
        vec2 uv = fract(raw);
        vec4 lo = mix(ravineVertex(cell),ravineVertex(cell+ivec2(1,0)),uv.x);
        vec4 hi = mix(ravineVertex(cell+ivec2(0,1)),ravineVertex(cell+ivec2(1)),uv.x);
        return mix(lo,hi,uv.y);
    }
    vec2 grid = vec2(clamp(p.x*32.0+255.5,0.001,510.999),clamp(wrapMod(p.y*32.0-0.5,768.0),0.0,767.99994));
    ivec2 i = ivec2(grid);
    ivec2 j = ivec2(i.x,(i.y+1)%768);
    vec2 f = fract(grid);
    vec4 a = mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(landTex,j,0),texelFetch(landTex,j+ivec2(1,0),0),f.x);
    return mix(a,b,f.y);
}

float ravinePeak(ivec2 cell, int unit, int band) {
    int period = 768/unit;
    int y = (cell.y%period+period)%period;
    int scale = unit/8;
    int edge = clamp(cell.x,0,512/unit-1);
    float bank = texelFetch(peakTex,ivec2(edge,y)*scale,0)[band];
    if (cell.x>=0 && cell.x<512/unit-1) { return bank; }
    if (band==1 || band==3) { return 0.014; }
    int strip = int(floor(float(cell.x*unit-64)/448.0));
    int x = cell.x-strip*(448/unit);
    int z = ((y+strip*(288/unit))%period+period)%period;
    float h = texelFetch(peakTex,ivec2(x,z)*scale,0)[band];
    if (x>=448/unit) {
        h = max(h,texelFetch(peakTex,ivec2(x-448/unit,(z+288/unit)%period)*scale,0)[band]);
    }
    h = 3.29+0.53*h;
    if (cell.x*unit>= -32 && cell.x*unit<544) { h = max(h,bank); }
    return h;
}

float terrain(vec3 eye, vec3 ray, float limit, int layer) {
    vec2 gridOrigin = eye.xz*32.0+vec2(255.5,-0.5);
    vec2 velocity = ray.xz*32.0;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    float motion = timberView();
    bool outside = gridOrigin.x<0.001 || gridOrigin.x>510.999;
    if (outside && motion<=0.0) { return 180.0; }
    float span = min(limit,(mix(0.001,510.999,dir.x)-gridOrigin.x)*inv.x);
    if (motion>0.0) {
        if (outside) { span = 0.0; }
        span = mix(span,limit,motion);
    }
    float a = 0.0;
    if (layer==1 && eye.y>0.014) {
        if (ray.y>=0.0) { return 180.0; }
        a = (0.014-eye.y)/ray.y;
    }
    if (motion>0.0 && layer==0 && eye.y>7.71) {
        if (ray.y>=0.0) { return 180.0; }
        a = max(a,(7.71-eye.y)/ray.y);
    }
    float coarseTo = 0.0;
    float checkTo = 0.0;
    for (int k = 0; k<1650; k++) {
        if (a>=span) { break; }
        float h = eye.y+ray.y*a;
        if (ray.y>0.0 && h>7.71) { break; }
        vec2 g = gridOrigin+velocity*(a+0.000026);
        if (motion>0.0) { g += sign(velocity)*(0.00011*motion); }
        if (a>=checkTo-0.000001) {
            if (a>=coarseTo-0.000001) {
                vec2 block = floor(g*0.03125);
                vec2 edge = ((block+dir)*32.0-gridOrigin)*inv;
                if (velocity.x==0.0) { edge.x = span; }
                if (velocity.y==0.0) { edge.y = span; }
                coarseTo = min(span,min(edge.x,edge.y));
                float upper = ravinePeak(ivec2(block),32,layer+2);
                if (min(h,eye.y+ray.y*coarseTo)>upper) {
                    a = max(a+0.00001,coarseTo);
                    continue;
                }
            }
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-gridOrigin)*inv;
            if (velocity.x==0.0) { boundary.x = span; }
            if (velocity.y==0.0) { boundary.y = span; }
            checkTo = min(span,min(boundary.x,boundary.y));
            float ceiling = ravinePeak(ivec2(tile),8,layer);
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-gridOrigin)*inv;
        if (velocity.x==0.0) { next.x = span; }
        if (velocity.y==0.0) { next.y = span; }
        float b = min(span,min(next.x,next.y));
        ivec2 i = ivec2(cell);
        ivec2 j = i+ivec2(1);
        float h00 = ravineVertex(i)[layer];
        float h10 = ravineVertex(ivec2(j.x,i.y))[layer];
        float h01 = ravineVertex(ivec2(i.x,j.y))[layer];
        float h11 = ravineVertex(j)[layer];
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            vec2 uv = gridOrigin+velocity*a-cell;
            vec2 sl = vec2(h10-h00,h01-h00);
            float twist = h00-h10-h01+h11;
            float c = h-h00-dot(uv,sl)-twist*uv.x*uv.y;
            if (c<=0.0) { return a; }
            float m = ray.y-dot(velocity,sl)-twist*dot(uv,velocity.yx);
            float q = -twist*velocity.x*velocity.y;
            float disc = m*m-4.0*q*c;
            if (disc>=0.0) {
                float denom = sqrt(disc)-m;
                if (denom>0.0000001) {
                    float root = a+2.0*c/denom;
                    if (root<=b) { return root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    return 180.0;
}

float dapple(vec3 p, vec3 sunDir) {
    vec2 a = p.xz-sunDir.xz*(p.y/sunDir.y);
    float clear = noise2Z(a*0.625,15.0);
    float gaps = noise2Z(a*2.0,48.0);
    float leaf = noise2Z(a*8.75,210.0);
    return smoothstep(0.48,0.78,clear*0.58+0.25*gaps+0.17*leaf);
}

// Fixed tree lines beyond the ravine. Reproject the same canopy from
// the water hit so its reflected crowns track the moving viewpoint.

vec3 origApplyForestAtmosphere(vec2 uv, vec3 eye, vec3 ray, vec3 col, float depth, float t, vec3 sunDir) {
    float dist = min(depth,34.0);
    float fog = 1.0-exp(-dist*(0.003+0.008*sat(mist)));
    vec3 fogColor = mix(vec3(0.067,0.084,0.093),vec3(0.248,0.214,0.181),pow(sat(dot(ray,sunDir)),6.0));
    vec3 color = mix(col,fogColor,fog);
    ivec2 sz = ivec2(textureSize(airTex,0));
    vec2 adr = uv*vec2(sz)-vec2(0.5);
    ivec2 px = ivec2(floor(adr));
    ivec2 top = sz-ivec2(1);
    vec2 f = fract(adr);
    vec4 a = texelFetch(airTex,clamp(px,ivec2(0),top),0);
    vec4 b = texelFetch(airTex,clamp(px+ivec2(1,0),ivec2(0),top),0);
    vec4 c = texelFetch(airTex,clamp(px+ivec2(0,1),ivec2(0),top),0);
    vec4 d = texelFetch(airTex,clamp(px+ivec2(1),ivec2(0),top),0);
    vec4 prefix = mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
    vec4 ramp = clamp(vec4(dist/5.73)-vec4(0.0,1.0,2.0,3.0),vec4(0.0),vec4(1.0));
    float scatter = dot(prefix-vec4(0.0,prefix.xyz),ramp);
    return color+vec3(1.0,0.794,0.52)*scatter*sunbeams*(0.039+0.049*mist)*(0.55+0.65*warmth);
}

vec3 applyForestAtmosphere360(vec2 uv, vec3 eye, vec3 ray, vec3 col, float depth, float t, vec3 sunDir) {
    vec3 dir = normalize(ray);
    float dist = min(depth, 34.0);
    float sunDot = sat(dot(dir, sunDir));
    float sunGlow = pow(sunDot, 6.0);
    float upLift = smoothstep(0.10, 0.68, dir.y);

    // Height-aware aerial perspective so upper canopy crowns blend cleanly into skylight.
    float fogRate = (0.003 + 0.008 * sat(mist)) * (1.0 - 0.42 * upLift);
    float fog = 1.0 - exp(-dist * fogRate);
    vec3 lowFog = mix(vec3(0.067, 0.084, 0.093), vec3(0.248, 0.214, 0.181), sunGlow);
    vec3 highFog = mix(vec3(0.16, 0.23, 0.28), vec3(0.42, 0.37, 0.28), sunGlow);
    vec3 fogColor = mix(lowFog, highFog, upLift);
    vec3 color = mix(col, fogColor, fog);

    ivec2 sz = ivec2(textureSize(airTex, 0));
    vec2 adr = uv * vec2(sz) - vec2(0.5);
    ivec2 px = ivec2(floor(adr));
    ivec2 top = sz - ivec2(1);
    vec2 f = fract(adr);
    vec4 a = texelFetch(airTex, clamp(px, ivec2(0), top), 0);
    vec4 b = texelFetch(airTex, clamp(px + ivec2(1, 0), ivec2(0), top), 0);
    vec4 c = texelFetch(airTex, clamp(px + ivec2(0, 1), ivec2(0), top), 0);
    vec4 d = texelFetch(airTex, clamp(px + ivec2(1), ivec2(0), top), 0);
    vec4 prefix = mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
    vec4 ramp = clamp(vec4(dist / 5.73) - vec4(0.0, 1.0, 2.0, 3.0), vec4(0.0), vec4(1.0));
    float scatter = dot(prefix - vec4(0.0, prefix.xyz), ramp);

    // Forward-weighted Tyndall sunbeam phase + subtle sunlit canyon veil facing the sun.
    float phase = 0.56 + 0.56 * sq(sunDot);
    vec3 beam = vec3(1.0, 0.794, 0.52) * scatter * phase * sunbeams * (0.039 + 0.049 * mist) * (0.55 + 0.65 * warmth);
    float veilDist = smoothstep(8.0, 30.0, dist) * (1.0 - smoothstep(0.55, 0.90, dir.y));
    vec3 sunVeil = vec3(0.28, 0.22, 0.12) * pow(sunDot, 8.0) * veilDist * sunbeams * (0.25 + 0.55 * sat(mist)) * (0.55 + 0.65 * warmth);
    return color + beam + sunVeil;
}

vec3 applyForestAtmosphere(vec2 uv, vec3 eye, vec3 ray, vec3 col, float depth, float t, vec3 sunDir) {
    float viewW = sat(timberView());
    if (viewW <= 0.0) { return origApplyForestAtmosphere(uv, eye, ray, col, depth, t, sunDir); }
    if (viewW >= 1.0) { return applyForestAtmosphere360(uv, eye, ray, col, depth, t, sunDir); }
    return mix(origApplyForestAtmosphere(uv, eye, ray, col, depth, t, sunDir), applyForestAtmosphere360(uv, eye, ray, col, depth, t, sunDir), viewW);
}

// Square timbers, through-bolted sway braces and low stone footings.

// A single stem position for bark and crown, including the deck clearing.

// Trace towering furrowed coastal redwood trunks flanking the ravine.

// Sample both layers on the same footprint for the wet contact line.

vec3 shotOrigin() {
    float t = TAU*fract(time);
    float zScroll = fract(travel)*PERIOD_Z;
    float swayX = (sat(drift)-0.5)*1.45+0.14*sin(t);
    float altY = 1.27+(sat(altitude)-0.5)*0.75+0.04*cos(2.0*t);
    return vec3(creekCenterX(zScroll)+swayX,altY,zScroll);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0);
    float center = creekCenterX(eye.z);
    float lateral = eye.x-center;
    float beyond = max(0.0,abs(lateral)-1.85);
    float crossBank = min(1.85,abs(lateral))+beyond/(1.0+0.23*beyond);
    eye.x = center+sign(lateral)*crossBank;
    float floorY = 0.43+0.47*smoothstep(0.69,2.0,crossBank)+1.9*smoothstep(1.8,4.97,crossBank)+3.5*smoothstep(4.5,7.13,crossBank);
    eye.y = max(eye.y,mix(0.39,floorY,timberView()));
    return eye;
}

vec3 slopeAt(vec2 p, int layer) {
    vec2 e = vec2(0.017,0.0);
    float x = channelAt(p-e.xy)[layer]-channelAt(p+e.xy)[layer];
    float z = channelAt(p-e.yx)[layer]-channelAt(p+e.yx)[layer];
    return normalize(vec3(x,2.0*e.x,z));
}

vec3 shadeRavine(vec3 p, vec3 ray, vec3 sunDir) {
    vec4 bed = channelAt(p.xz);
    vec3 n = slopeAt(p.xz,0);
    float side = abs(p.x-creekCenterX(p.z));
    vec2 q = p.xz+vec2(0.36,0.82)*p.y;
    float patches = fbm3Z(q*2.0,48.0);
    float ridges = noise2Z(q*17.0,408.0);
    float flecks = noise2Z(q*95.0,2280.0);
    float motion = timberView();
    if (motion>0.0) {
        float footprint = rigFov()*length(p-camera())/(min(resolution.x,resolution.y)*max(0.21,abs(dot(n,ray))));
        flecks = mix(flecks,0.5,0.87*motion*smoothstep(0.003,0.017,footprint));
        ridges = mix(ridges,0.5,0.51*motion*smoothstep(0.021,0.071,footprint));
    }
    float wet = 1.0-smoothstep(0.0,0.11,p.y-bed.y);
    float rock = smoothstep(0.016,0.067,bed.w);
    float moss = smoothstep(0.38,0.73,patches*0.65+0.19*ridges+0.19*flecks);
    moss *= smoothstep(0.12,0.83,n.y)*(1.0-wet)*smoothstep(1.4,2.33,side);
    float duff = (1.0-rock)*smoothstep(1.64,2.7,side);
    vec3 stone = mix(vec3(0.044,0.053,0.063),vec3(0.247,0.213,0.17),sq(bed.z));
    stone *= (0.53+0.72*patches+0.47*flecks);
    vec3 base = mix(stone,vec3(0.106,0.065,0.032)*(0.28+1.32*flecks),duff);
    base = mix(base,vec3(0.112,0.149,0.047)*(0.56+0.76*foliage)*(0.28+1.18*flecks),moss);
    vec3 gn = normalize(n+0.37*vec3(ridges-0.5,0.0,flecks-0.5));
    float lit = dapple(p,sunDir);
    float ao = (0.37+0.63*sat(n.y))*(0.56+0.44*smoothstep(0.0,0.081,bed.w));
    vec3 diffuse = vec3(0.52,0.56,0.55)*ao+vec3(2.52,1.91,1.05)*sat(dot(gn,sunDir))*(0.075+lit)*(0.46+warmth);
    vec3 refl = reflect(ray,gn);
    float spec = pow(sat(dot(refl,sunDir)),27.0);
    float sky = sq(1.0-sat(dot(gn,-ray)))*sat(refl.y);
    return base*diffuse*(1.0-0.45*wet)+vec3(0.49,0.62,0.81)*sky*wet+vec3(0.98,0.77,0.51)*spec*(0.066+lit)*(wet+0.11);
}

vec3 shadeCreekWater(vec3 p, vec3 ray, vec3 reflected, vec3 sunDir) {
    vec3 wn = slopeAt(p.xz,1);
    vec3 bent = refract(ray,wn,0.751);
    float deep = terrain(p,bent,1.35,0);
    vec3 bed = p+bent*min(1.35,deep);
    vec3 floorColor = shadeRavine(bed,bent,sunDir);
    float caustic = abs(noise2Z(bed.xz*6.0+wn.xz*3.81,144.0)-0.48);
    floorColor *= vec3(0.92,0.776,0.51)*(1.0+0.85*exp(-caustic*22.0));
    floorColor = mix(vec3(0.022,0.032,0.019),floorColor,exp(-min(deep,1.35)*(4.75-3.33*sat(water))));
    vec3 bounce = reflect(ray,wn);
    bounce.y = max(0.02,bounce.y);
    bounce = normalize(bounce);
    float glint = pow(sat(dot(bounce,sunDir)),161.0)*(0.22+0.78*dapple(p,sunDir));
    float fres = 0.069+0.826*pow(1.0-sat(dot(wn,-ray)),4.28);
    return mix(floorColor,reflected,fres)+vec3(2.5,2.1,1.56)*glint;
}

// Solve the rib curvature in the local frond frame. Invert the oblique
// leaflet pitch so the mask and venation track the very same pinna.
vec4 pinnae(vec2 pos, float kind, float width) {
    float s = pos.x;
    float id = fract(kind);
    float y = pos.y;
    float side = 2.0*step(0.0,y)-1.0;
    float across = abs(y);
    float aa = clamp(width,0.00035,0.009);
    float midrib = 1.0-smoothstep(0.0011,0.0026+aa,across*(0.56+0.81*s));
    float count = 17.0+floor(id*11.0);
    float span = 0.113*pow(max(0.001,sin(3.14159*s)),0.57)*(1.09-0.56*s);
    float k = 0.48;
    if (kind > 1.0) { count = 13.0+floor(id*8.0); span *= 0.73; k = 0.71; }
    if (kind>2.0) {
        count = 44.0;
        span = (0.094+0.027*sin(25.0*s+id*11.0))*(1.0-s*s);
        k = 0.84;
    }
    if (across > span*1.25+aa && midrib <= 0.0) { return vec4(0.0); }
    float u = (s-k*across-0.93*sq(across))*count+0.21*side+0.053*sin(s*94.0+id*47.0);
    float seed = hash21(ivec2(vec2(floor(u),floor(kind*317.0)+side)));
    float reach = across/max(0.001,span*(0.68+0.41*seed));
    float rib = fract(u)-0.5;
    float halfWidth = (0.202+0.086*seed)*sqrt(sat(4.0*reach*(1.0-reach)));
    if (kind > 1.0 && kind < 2.0) { halfWidth *= 1.01; }
    float fall = 1.0-smoothstep(0.71,1.02,reach);
    float cut = max((abs(rib)-halfWidth)/count,(reach-1.0)*span);
    float blade = (1.0-smoothstep(-aa,aa,cut))*step(0.046,s)*fall;
    float vein = exp(-32.0*abs(rib))+0.44*sq(sin(46.0*reach+8.1*abs(rib)));
    if (kind>2.0) {
        float projected = smoothstep(0.137,0.691,width*count);
        blade = mix(blade,1.81*halfWidth*fall*smoothstep(0.0,0.051,s),projected);
        vein = mix(vein,0.317,projected);
        midrib = max(midrib,1.0-smoothstep(0.003,0.0043+aa,across*(0.55+0.73*s)));
    }
    float coverage = max(midrib,blade)*smoothstep(0.0,0.066,1.0-s);
    return vec4(coverage,rib*side,seed,vein+midrib);
}


// Use the first repeat that can reach the ray. The edge of a frond
// may cross the eye plane while the rosette is still behind it.
float frondShift(float lo, float hi, float heading) {
    float farZ = max(lo*heading,hi*heading);
    return -heading*PERIOD_Z*floor(farZ/PERIOD_Z);
}

vec4 overlayBankFerns(vec3 eye, vec3 ray, vec4 scene, float t, vec3 sunDir) {
    vec4 hit = scene;
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    vec2 coord = ray.xy/max(abs(ray.z),0.001)/vec2(0.04,0.05)+vec2(64.0,32.0);
    float motion = timberView();
    float heading = 2.0*step(0.0,ray.z)-1.0;
    float nearClip = 0.16;
    float footprint = 0.64;
    bool inAtlas = coord.x>=0.0 && coord.x<128.0 && coord.y>=0.0 && coord.y<64.0 && abs(ray.z)>0.001;
    if (motion>0.0) {
        vec2 slope = ray.xy/max(vec2(0.0000001),abs(ray.xy)+vec2(abs(ray.z)));
        coord = clamp(vec2(32.0)+32.0*slope,vec2(0.0),vec2(63.999));
        if (heading<0.0) { coord.x += 64.0; }
        inAtlas = true;
        nearClip = mix(0.16,0.005,motion);
        footprint *= rigFov();
    }
    vec4 mask = vec4(4194303.0);
    if (inAtlas) { mask = texelFetch(visibilityTex,ivec2(coord),0); }
    for (int blockId = 0; blockId < 4; blockId++) {
        uint bits = uint(mask[blockId]);
        for (int member = 0; member < 22; member++) {
            if (bits==0u) { break; }
            int g = blockId*22+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
            bits = bits & (bits-1u);
            uint leaves = 32767u;
            if (inAtlas) {
                leaves = uint(texelFetch(visibilityTex,ivec2(coord)+ivec2(0,64*(1+g/4)),0)[g%4]);
            }
            if (leaves==0u) { continue; }
            vec4 lo = texelFetch(bowerTex,ivec2(0,g),0);
            vec4 hi = texelFetch(bowerTex,ivec2(1,g),0);
            float shiftZ = 0.0;
            if (motion>0.0) { shiftZ = frondShift(lo.z-eye.z,hi.z-eye.z,heading); }
            lo.z += shiftZ;
            hi.z += shiftZ;
            uint originalBits = leaves;
            for (int copyId = 0; copyId<2; copyId++) {
                if (copyId>0) {
                    float nearZ = min((lo.z-eye.z)*heading,(hi.z-eye.z)*heading);
                    if (motion<=0.0 || nearZ+PERIOD_Z>=18.5) { break; }
                    shiftZ += heading*PERIOD_Z;
                    lo.z += heading*PERIOD_Z;
                    hi.z += heading*PERIOD_Z;
                    leaves = originalBits;
                }
                vec3 a = (lo.xyz-eye)*inv;
                vec3 b = (hi.xyz-eye)*inv;
                vec3 nearD = min(a,b);
                vec3 farD = max(a,b);
                float start = max(0.0,max(nearD.x,max(nearD.y,nearD.z)));
                if (start >= hit.a || start > min(farD.x,min(farD.y,farD.z))) { continue; }
                for (int j = 0; j<15; j++) {
                    if (leaves==0u) { break; }
                    int i = int(lo.w)+int(floatBitsToUint(float(leaves & (~leaves+1u)))>>23u)-127;
                    leaves = leaves & (leaves-1u);
                    vec4 root = texelFetch(frondsTex,ivec2(0,i),0);
                    vec4 bend = texelFetch(frondsTex,ivec2(3,i),0);
                    root.z += shiftZ;
                    vec3 normal = bend.xyz;
                    vec4 spine = texelFetch(frondsTex,ivec2(1,i),0);
                    vec4 across = texelFetch(frondsTex,ivec2(2,i),0);
                    float scale = 2.0*spine.w;
                    vec3 along = spine.xyz;
                    // Exact intersection with a drooping parabolic ribbon.
                    // Anchor both ends and tilt the normal with its tangent.
                    vec3 offset = (eye-root.xyz)/scale;
                    float arch = bend.w;
                    // A ray outside the projected width and bend cannot hit
                    // either root of the arch.
                    vec3 lateral = cross(ray,along);
                    float sideSpan = 0.14*abs(dot(lateral,across.xyz));
                    float extent = arch*dot(lateral,normal);
                    if (abs(dot(lateral,offset)-0.5*extent)>sideSpan+0.5*abs(extent)+0.0001) { continue; }
                    float z = dot(ray,normal);
                    float b0 = dot(ray,along);
                    float x0 = dot(offset,along);
                    float qa = 4.0*arch*b0*b0;
                    float qb = z+8.0*arch*x0*b0;
                    float qc = dot(offset,normal)-arch*(1.0-4.0*x0*x0);
                    float disc = qb*qb-4.0*qa*qc;
                    if (disc<0.0) { continue; }
                    float rootQ = -0.5*(qb+(2.0*step(0.0,qb)-1.0)*sqrt(disc));
                    for (int side = 0; side<2; side++) {
                        float depth = 0.0;
                        if (side==0) {
                            if (abs(rootQ)<0.0000001) { continue; }
                            depth = scale*qc/rootQ;
                        } else {
                            if (abs(qa)<0.0000001) { continue; }
                            depth = scale*rootQ/qa;
                        }
                        if (depth<=nearClip || depth>=hit.a) { continue; }
                        vec3 point = eye+ray*depth;
                        vec3 rel = point-root.xyz;
                        vec2 pos = vec2(dot(rel,spine.xyz),dot(rel,across.xyz))/scale+vec2(0.5,0.0);
                        if (pos.x < 0.0 || pos.x > 1.0 || abs(pos.y) > 0.14) { continue; }
                        vec4 leaf = pinnae(pos,root.w,footprint*depth/(min(resolution.y,resolution.x*1.24)*scale*max(0.37,abs(dot(normal,ray)))));
                        if (shiftZ!=0.0) { leaf.x *= motion; }
                        if (leaf.x < 0.028) { continue; }
                        vec3 n = normalize(normal+across.xyz*leaf.y*1.17+spine.xyz*(pos.x-0.5)*(8.0*arch));
                        float lit = dapple(point,sunDir);
                        float glint = abs(dot(n,sunDir));
                        float spec = pow(max(0.0,dot(reflect(ray,n),sunDir)),28.0);
                        float base = 0.15+0.61*leaf.z+0.18*leaf.w;
                        vec3 blade = mix(vec3(0.014,0.042,0.006),vec3(0.121,0.314,0.036),sq(base));
                        float opening = smoothstep(0.0,0.72,pos.x);
                        float mottling = noise2(pos*vec2(187.0,91.0)+vec2(root.w*31.0));
                        vec3 green = blade*(0.32+0.58*glint)*(0.43+0.57*opening);
                        green += vec3(0.542,0.435,0.088)*lit*glint*base*opening;
                        green += vec3(0.14,0.17,0.22)*spec*(0.36+1.12*lit);
                        green *= 0.54+0.64*mottling+0.23*leaf.w;
                        green *= vec3(0.85,0.731,0.86)*(0.52+0.74*sat(foliage));
                        if (root.w>2.0) {
                            green *= vec3(0.59,0.52,0.61);
                            green += vec3(0.042,0.073,0.007)*lit*glint;
                        }
                        leaf.x *= 1.0-smoothstep(12.5,18.5,depth);
                        hit = vec4(mix(hit.rgb,green,leaf.x),mix(hit.a,depth,smoothstep(0.0,0.77,leaf.x)));
                    }
                }
            }
        }
    }
    return hit;
}

// Follow the bark atlas's wrapped root, deck clearing and high stem lean.
vec3 upperBoughs(vec3 eye, vec3 ray, vec3 col, float depth, float t) {
    float view = timberView()*smoothstep(0.12,0.37,ray.y);
    if (view<=0.0 || eye.y+ray.y*depth<11.9 || eye.y>30.1) { return col; }
    float cover = 0.0;
    vec3 canopy = vec3(0.0);
    float leafColor = 0.55+0.85*sat(foliage);
    float pixel = rigFov()/max(1.0,min(resolution.y,resolution.x*1.24));
    for (int tier = 0; tier<9; tier++) {
        float k = float(tier);
        float y = 12.0+2.1*k+0.43*sin(k*2.37);
        float dist = (y-eye.y)/ray.y;
        if (dist>=depth || cover>0.994) { break; }
        if (dist<=0.025) { continue; }
        vec2 p = eye.xz+dist*ray.xz;
        float aa = clamp(pixel*dist*0.64,0.012,0.18);
        float taper = 1.0-0.71*smoothstep(3.8,8.5,k);
        float py = min(y,28.0)-0.15;
        float baseRow = floor(p.y*0.25);
        for (int j = 0; j<4; j++) {
            float side = 2.0*step(2.0,float(j))-1.0;
            float fc = float(j%2);
            if (abs(p.x*side-4.71-fc*2.23)>2.31+4.1*taper) { continue; }
            for (int i = -1; i<=1; i++) {
                float row = baseRow+float(i);
                float rowZ = (row+0.5)*4.0;
                if (abs(p.y-rowZ)>1.4+4.1*taper) { continue; }
                float r = wrapMod(row,6.0);
                float seed = hash21(ivec2(vec2(r*73.0+fc*31.0,side*190.0+50.0)));
                float b = hash21(ivec2(vec2(r*117.0+fc*59.0,side*290.0+130.0)));
                float z = (r+0.5)*4.0;
                float x = creekCenterX(z)+side*(4.71+fc*2.23+1.15*(seed-0.5));
                z += (b-0.5)*2.1;
                if (abs(wrapMod(z-0.45*x-1.5,PERIOD_Z)-12.0)*0.9119215<1.94) { continue; }
                vec2 center = vec2(x+(b-0.5)*0.042*py+0.06*sin(py*0.65+seed*8.0),
                    z+(row-r)*4.0+(seed-0.5)*0.024*py);
                vec2 delta = p-center;
                float rho = length(delta);
                float reach = (2.91+1.19*b)*taper;
                if (rho>reach) { continue; }
                float phase = seed*TAU+2.4*k+0.32*sin(k*3.7+13.0*b);
                float whorl = 5.0+floor(3.0*fract(seed*8.5+0.367*k));
                float turn = (atan(delta.y,delta.x+1e-7)+phase)*whorl/TAU;
                float twig = floor(turn+0.5);
                float bud = hash21(ivec2(vec2(wrapMod(twig,whorl)+k*13.0,r*4.0+float(j))));
                float a = (turn-twig)*TAU/whorl;
                float u = rho*cos(a);
                float d = rho*sin(a)+u*(0.15*(bud-0.5)+0.025*sin(t+phase+bud*11.0+u));
                float len = reach*(0.67+0.33*bud);
                float s = sat(u/len);
                float branch = (1.0-smoothstep(0.045*(1.0-s),0.045*(1.0-s)+aa,abs(d)))*(1.0-smoothstep(0.85,1.0,s));
                float width = taper*(0.12+0.51*sqrt(max(0.0,s*(1.0-s)*4.0)));
                if (abs(d)>width+aa && rho>0.61) { continue; }
                vec2 spray = vec2(u-0.65*abs(d),d)+vec2(12.0*bud,9.0*seed+k);
                float gaps = noise2(spray*vec2(4.7,2.1));
                float fleck = noise2(spray*vec2(18.0,8.2));
                float edge = width*(0.21+0.51*gaps+0.28*fleck);
                float leaves = (1.0-smoothstep(edge-aa,edge+aa,abs(d)))*(1.0-smoothstep(0.69,1.0,s));
                leaves *= smoothstep(0.2,0.46,0.67*gaps+0.33*fleck);
                float heart = 1.0-smoothstep(0.34,0.57+0.13*gaps,rho);
                float alpha = max(heart,max(branch,leaves));
                alpha *= smoothstep(0.03,0.54,dist)*(1.0-smoothstep(31.5,34.0,dist));
                float shine = smoothstep(0.45,0.92,0.51*fleck+0.32*gaps+0.17*bud);
                vec3 tint = mix(vec3(0.014,0.031,0.013),vec3(0.153,0.22,0.045),shine)*leafColor;
                tint += vec3(0.35,0.26,0.08)*sq(shine)*(0.45+sat(warmth));
                tint = mix(tint,vec3(0.035,0.021,0.012),0.87*branch);
                canopy += (1.0-cover)*alpha*tint;
                cover += (1.0-cover)*alpha;
            }
        }
    }
    return mix(col,canopy+(1.0-cover)*col,view);
}

// Carry narrow sprays and bark past the coarse reflection buffer at long focal lengths.
vec3 forestEdge(vec3 eye, vec3 ray, vec3 light, float t) {
    float zoom = 1.0-smoothstep(0.18,0.86,rigFov());
    float weight = zoom*timberView()*(1.0-smoothstep(0.23,0.45,abs(ray.y)));
    if (weight<=0.0) { return light; }
    vec3 col = light;
    float sunlit = sat(dot(ray,normalize(vec3(-0.34,0.558,0.79))));
    float width = 45.0*rigFov()/min(resolution.y,resolution.x*1.24);
    for (int j = 0; j<3; j++) {
        float tier = float(j);
        vec3 p = eye+(39.0-tier*3.0)*ray;
        vec2 uv = vec2(p.x+0.032*sin(0.9*p.y+tier),p.z);
        vec2 seed = floor(uv*0.5)+vec2(tier*9.0,0.0);
        float id = hash21(ivec2(vec2(seed.x,wrapMod(seed.y,12.0))));
        vec2 delta = 2.0*fract(uv*0.5)-vec2(0.68+0.64*id,1.03+0.24*sin(19.0*id));
        float x = dot(delta,normalize(vec2(ray.z,-ray.x)));
        float reach = length(delta);
        float radial = abs(x);
        float span = 1.0-smoothstep(0.50,0.84,reach);
        float bark = noise2(vec2(62.0*x,p.y*2.3+47.0*id));
        float bole = 1.0-smoothstep(0.0,0.001+2.0*width,radial-0.108-0.082*id+width+0.025*bark);
        float sway = 0.021*sin(2.0*t+37.0*id+4.7*p.y);
        float y = p.y+(0.3+0.2*id)*radial+sway+7.9*id;
        float base = noise2(vec2(x*3.8,y*6.2));
        float needles = noise2(vec2(39.0*x,y*57.0+7.0*base));
        float rib = abs(fract(1.73*y+0.04*base)-0.5);
        float sprays = smoothstep(0.4,0.74,0.57*base+0.49*needles+0.28-0.71*rib-0.2*radial);
        float leaf = sprays*smoothstep(0.61,1.74,p.y);
        vec3 stem = vec3(0.036,0.028,0.019)*(0.6+0.94*bark);
        vec3 tips = vec3(0.063,0.091,0.032)*(0.43+needles)*(0.6+0.65*foliage);
        tips += vec3(0.28,0.237,0.096)*sunlit*sq(needles)*smoothstep(0.45,0.9,base);
        vec3 matter = mix(tips,stem,bole);
        col = mix(col,0.75*matter+0.25*light,span*max(bole,leaf)*0.86);
    }
    return mix(light,col,weight);
}

vec4 draw(vec2 uv) {
    vec2 res = max(resolution, vec2(1.0));
    vec2 film = (uv - vec2(0.5)) * res / min(res.y, res.x * 1.24);
    float t = fract(time) * TAU;
    float zScroll = fract(travel) * PERIOD_Z;

    float swayX = (sat(drift) - 0.5) * 1.45 + 0.14 * sin(t);
    vec3 eye = camera();
    vec3 lookAt = vec3(creekCenterX(zScroll + 14.0) + swayX * 0.25, 2.77 + (sat(altitude) - 0.5) * 0.35, 16.0+zScroll);
    vec3 fwd = normalize(lookAt - shotOrigin());
    vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
    vec3 up = cross(fwd, right);
    vec3 ray = normalize(fwd * 1.084 + right * film.x + up * film.y);
    if (rigChanged()) {
        ray = rigDirection(normalize(fwd * 1.084 + rigFov() * (right * film.x + up * film.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    }

    vec3 sunDir = normalize(vec3(-0.34, 0.558, 0.79));

    ivec2 px = ivec2(uv*vec2(textureSize(groveTex,0)));
    vec4 hit = texelFetch(groveTex,px,0);
    if (hit.w<0.0 || hit.w>23.0) {
        ivec2 size = ivec2(textureSize(bounceTex,0));
        vec2 pos = uv*vec2(size)-vec2(0.5);
        vec2 f = fract(pos);
        ivec2 ij = ivec2(floor(pos));
        vec3 acc = vec3(0.0);
        float total = 0.0;
        for (int i = 0; i<4; i++) {
            ivec2 cell = ivec2(i%2,i/2);
            vec4 sampleRay = texelFetch(bounceTex,clamp(ij+cell,ivec2(0),size-ivec2(1)),0);
            if (sampleRay.w<0.0 || (sampleRay.w>0.0)!=(hit.w<0.0)) { continue; }
            vec2 d = abs(f-vec2(cell));
            float slope = (sampleRay.w+min(hit.w,0.0))/(0.035+0.016*abs(hit.w));
            float weight = (1.0-d.x)*(1.0-d.y)/(1.0+slope*slope);
            acc += sampleRay.rgb*weight;
            total += weight;
        }
        vec3 radiance = (acc+0.0001*vec3(0.062,0.081,0.071))/(total+0.0001);
        if (hit.w<0.0) {
            hit = vec4(shadeCreekWater(eye-ray*hit.w,ray,radiance,sunDir),-hit.w);
        } else {
            radiance = forestEdge(eye,ray,radiance,t);
            hit = vec4(mix(hit.rgb,radiance,smoothstep(23.0,33.4,hit.w)),min(hit.w,34.0));
        }
    }
    if (ray.y>0.0 && timberView()>0.0) {
        hit = vec4(upperBoughs(eye,ray,hit.rgb,hit.a,t),hit.a);
    }
    hit = overlayBankFerns(eye,ray,hit,t,sunDir);
    vec3 col = applyForestAtmosphere(uv,eye,ray,hit.rgb,hit.a,t,sunDir);
    return vec4(max(col,vec3(0.0)),1.0);
}

void main() { fragColor = draw(v_texCoord); }
