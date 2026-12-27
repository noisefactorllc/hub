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
uniform sampler2D landTex;
uniform sampler2D peakTex;
uniform sampler2D trunksTex;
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

float fbm4(vec2 p) {
    float s = 0.0;
    float a = 0.50;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x + 0.60 * q.y, -0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.50;
    }
    return s;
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
vec3 origEvalCanopySky(vec3 eye, vec3 rd, vec3 sunDir, float t) {
    float sun = sat(dot(rd,sunDir));
    float glow = pow(sun,6.0);
    vec3 clear = mix(vec3(0.339,0.503,0.717),vec3(1.54,1.36,1.09),glow);
    clear += vec3(2.2,1.95,1.39)*pow(sun,118.0);
    float heading = 1.0;
    if (rigChanged() && rd.z<0.0) { heading = -1.0; }
    vec2 slope = rd.xy/max(0.23,rd.z*heading);
    vec3 col = mix(vec3(0.079,0.109,0.089),clear,smoothstep(0.019,0.361,slope.y));
    float base = floor(eye.z*heading/4.0)+7.0;
    float footprint = 0.93/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { footprint *= rigFov(); }
    float sunGap = smoothstep(0.89,0.999,sun);
    vec3 scattered = vec3(0.0);
    float trans = 1.0;
    for (int j = 0; j<10; j++) {
        float row = (base+float(j))*heading;
        float z = (4.0*row-eye.z)*heading;
        float k = wrapMod(row,6.0);
        vec2 p = eye.xy+slope*z;
        float w = footprint*z*sqrt(1.0+dot(slope,slope));
        float haze = smoothstep(29.0,79.0,z);
        float opacity = smoothstep(28.0,37.0,z)*(1.0-haze);
        if (opacity<=0.0) { continue; }
        float spacing = 4.173+1.617*hash21(ivec2(vec2(k,29.0)));
        float topLean = 0.057*sin(4.31*k+0.31)+0.0057*sin(t+3.07*k);
        float axis = (p.x+topLean*p.y)/spacing+3.73*k;
        float id = floor(axis);
        float seed = hash21(ivec2(vec2(id,k)));
        float tall = hash21(ivec2(vec2(id,71.0+k)));
        float height = 13.31+18.711*tall+0.29*abs(p.x);
        float wave = sin(t+3.19*seed+0.251*p.y);
        float x = (fract(axis)-0.433-0.134*seed)*spacing+0.031*wave;
        float y = height-p.y;
        if (y< -0.37) { continue; }
        float needles = 1.0-smoothstep(0.027,0.113,w);
        float twig = noise2(vec2(2.91*x,3.07*y)+vec2(id,k));
        float fine = noise2(vec2(9.93*x,13.17*y+0.011*wave));
        float strand = mix(0.5,fine,needles);
        float wind = sin(3.11*seed+t+0.37*y);
        float bough = noise2(vec2(x*1.19+id*3.21,y*0.713+4.31*k));
        float dx = abs(x+0.039*(bough-0.5)+0.017*wind);
        float bole = 0.041+sat(y/height)*(0.173+0.137*seed);
        float trunk = (1.0-smoothstep(bole-w,bole+w,dx))*smoothstep(-w,w,y);
        // Bend boughs down under their weight and let sprays rise again
        // at the tips. Alternate the whorls on either side of the bole.
        float tier = (y-dx*(0.461+0.37*seed)+0.137*sin(3.17*dx+7.19*seed)+0.47*twig+0.21*strand+0.917*bough)*(1.311+0.637*seed);
        tier += 0.371*step(0.0,x)+7.19*seed;
        float branch = noise2(vec2(tier-0.5,k+id*17.0+63.0*smoothstep(-0.091,0.091,x)));
        float spread = spacing*(0.093+0.179*branch+0.18*bough+0.037*seed);
        spread *= 0.057+0.943*smoothstep(-0.3,5.97+6.11*seed,y);
        float radial = dx/max(0.053,spread);
        float droop = abs(fract(tier)-0.5);
        float thickness = 0.379-0.231*radial+0.573*(twig-0.39)+0.533*(strand-0.49)+0.359*(bough-0.509);
        float reach = max(dx-spread,dx-0.387*spacing);
        float dist = max(reach,max(droop-thickness,-y));
        float softness = 0.033+1.69*w;
        float crown = 1.0-smoothstep(-softness,softness,dist);
        crown *= 1.0-smoothstep(0.33,0.401,dx/spacing);
        float under = 1.0-smoothstep(0.43,2.61,p.y-0.251*abs(p.x)-1.17*noise2(p*2.71));
        // Broken saplings and sunlit scrub beneath the lower canopy.
        float stem = 1.0-smoothstep(0.053,0.149+0.51*w,abs(fract(axis*2.0+0.37*seed)-0.5)*spacing);
        float clearing = p.y-0.16*abs(p.x);
        float scrub = smoothstep(0.3,0.81,0.61*strand+0.59*twig)*(1.0-smoothstep(1.1,3.7,clearing));
        stem *= 1.0-smoothstep(2.3,6.1,clearing-2.91*seed);
        float shade = max(max(under,max(trunk,crown)),max(stem,scrub));
        float rim = smoothstep(0.46,1.053,radial)*crown;
        vec3 green = mix(vec3(0.009,0.013,0.007),vec3(0.171,0.203,0.059),twig*twig);
        green *= (0.57+0.93*foliage)*(0.58+0.81*strand)*(1.0-0.713*trunk);
        green += vec3(0.71,0.61,0.153)*rim*sq(strand)*glow*(0.57+twig);
        vec3 air = mix(vec3(0.113,0.171,0.199),vec3(0.419,0.367,0.271),glow);
        green = mix(green,air,(0.031+0.74*haze)*(0.613+0.61*mist));
        green *= 1.0-0.68*max(stem,trunk);
        green += vec3(0.16,0.21,0.042)*scrub*(0.31+0.78*strand)*(1.0-stem);
        float alpha = shade*opacity*(1.0-sunGap*0.67);
        scattered += trans*alpha*green;
        trans *= 1.0-alpha;
        if (trans<0.001) { break; }
    }
    return scattered+trans*col;
}

vec3 evalCanopySky360(vec3 eye, vec3 rd, vec3 sunDir, float t) {
    vec3 dir = normalize(rd);
    float horiz = length(dir.xz);
    vec2 hz = dir.xz / max(0.0001, horiz);
    float az = atan(hz.y, hz.x);
    float uNorm = az / 6.28318530718 + 0.5;
    float sun = sat(dot(dir, sunDir));
    float glow = pow(sun, 6.0);
    float sunGap = smoothstep(0.89, 0.999, sun);

    vec3 clear = mix(vec3(0.339, 0.503, 0.717), vec3(1.54, 1.36, 1.09), glow);
    clear += vec3(2.2, 1.95, 1.39) * pow(sun, 118.0);
    vec3 zenithSky = mix(vec3(0.24, 0.43, 0.69), clear, 0.45 + 0.55 * glow);
    vec3 skyVault = mix(clear, zenithSky, smoothstep(0.35, 0.92, max(0.0, dir.y)));
    vec3 col = mix(vec3(0.079, 0.109, 0.089), skyVault, smoothstep(0.019, 0.361, dir.y));

    // Pinch-free Cartesian overhead coastal redwood crown canopy for zenith & high views.
    float crownW = smoothstep(0.24, 0.62, dir.y);
    if (crownW > 0.0) {
        vec2 topUV = dir.xz / (0.18 + max(0.0, dir.y));
        vec2 topSway = vec2(sin(t), cos(t)) * 0.055;
        vec2 rotUV = vec2(0.76 * topUV.x - 0.65 * topUV.y, 0.65 * topUV.x + 0.76 * topUV.y);
        float boughA = fbm4(topUV * 3.8 + topSway + vec2(1.7, -2.3));
        float boughB = fbm4(rotUV * 8.6 - topSway * 1.4 + vec2(-3.1, 2.9));
        float spray = noise2(topUV * 22.0 + topSway * 1.8);
        float needle = noise2(rotUV * 46.0 - topSway * 2.1);
        float densA = smoothstep(0.36, 0.64, 0.62 * boughA + 0.24 * spray + 0.14 * needle);
        float densB = smoothstep(0.38, 0.68, 0.52 * boughB + 0.28 * spray + 0.20 * needle);
        float skyHole = 1.0 - smoothstep(0.45, 0.75, 0.58 * boughA + 0.42 * boughB);
        float rimLit = smoothstep(0.32, 0.72, densB) * (1.0 - smoothstep(0.62, 0.92, densA));
        vec3 conifer = mix(vec3(0.009, 0.018, 0.009), vec3(0.165, 0.215, 0.058), sq(spray));
        conifer *= (0.57 + 0.93 * foliage) * (0.58 + 0.81 * needle);
        conifer += vec3(0.71, 0.61, 0.153) * rimLit * sq(needle) * (0.28 + 0.95 * glow) * (0.57 + spray);
        vec3 crownMist = mix(vec3(0.113, 0.171, 0.199), vec3(0.419, 0.367, 0.271), glow);
        conifer = mix(conifer, crownMist, (0.14 + 0.26 * sat(mist)) * (1.0 - 0.35 * densA));
        float cover = sat(max(densA * 0.90, densB * 0.78) * (1.0 - 0.64 * skyHole)) * (1.0 - sunGap * 0.62);
        col = mix(col, conifer, cover * crownW);
    }

    // Eight seam-free 360-degree cylindrical redwood forest rings around the ravine.
    float ringVis = (1.0 - smoothstep(0.58, 0.86, dir.y)) * smoothstep(-0.38, -0.04, dir.y);
    vec3 scattered = vec3(0.0);
    float trans = 1.0;
    if (ringVis > 0.0) {
        float safeHoriz = max(0.26, horiz);
        float footprint = 0.93 / min(resolution.y, resolution.x * 1.24);
        if (rigChanged()) { footprint *= rigFov(); }
        float flank = sq(hz.x);
        float zPhase = sin(eye.z * 0.2617993878) * 0.08;
        for (int j = 0; j < 8; j++) {
            float f = float(j);
            float rad = 31.0 + 4.8 * f;
            float slots = 54.0 + 8.0 * f;
            float spacing = 6.28318530718 * rad / slots;
            float py = eye.y + dir.y * (rad / safeHoriz);
            float w = footprint * rad / safeHoriz;
            float haze = smoothstep(29.0, 74.0, rad);
            float opacity = smoothstep(26.0, 35.0, rad) * (1.0 - haze) * ringVis;
            if (opacity <= 0.0) { continue; }

            float topLean = 0.018 * sin(4.31 * f + 0.31) + 0.0022 * sin(t + 3.07 * f);
            float axis = uNorm * slots + topLean * py + 0.31 * f + zPhase;
            float idRaw = floor(axis);
            float id = idRaw - slots * floor(idRaw / slots);
            float seed = hash21(ivec2(vec2(id, f)));
            float tall = hash21(ivec2(vec2(id, 71.0 + f)));
            float ridgeN = fbm4(hz * (2.2 + 0.4 * f) + vec2(3.1 * f, -2.3 * f));
            float hillBoost = (2.8 + 4.2 * flank) * (0.65 + 0.70 * ridgeN);
            float bankRise = 5.2 * flank * (0.55 + 0.70 * ridgeN);
            float height = 13.5 + 17.5 * tall + hillBoost;
            float wave = sin(t + 3.19 * seed + 0.251 * py);
            float x = (fract(axis) - 0.42 - 0.16 * seed) * spacing + 0.031 * wave;
            float y = height - py;
            if (y < -0.37) { continue; }

            vec2 ringC = hz * (7.5 + 1.4 * f) + vec2(3.7 * f, -2.9 * f);
            float needles = 1.0 - smoothstep(0.027, 0.113, w);
            float twig = noise2(ringC * 2.8 + vec2(0.0, 2.85 * y) + vec2(f));
            float fine = noise2(ringC * 9.2 + vec2(0.0, 11.4 * y + 0.011 * wave));
            float strand = mix(0.5, fine, needles);
            float wind = sin(3.11 * seed + t + 0.37 * y);
            float bough = noise2(ringC * 1.3 + vec2(0.0, y * 0.713 + 4.31 * f));
            float dx = abs(x + 0.039 * (bough - 0.5) + 0.017 * wind);
            float bole = 0.045 + sat(y / height) * (0.175 + 0.135 * seed);
            float trunk = (1.0 - smoothstep(0.0, 0.001 + 2.0 * w, dx - bole + w)) * smoothstep(0.0, 0.001 + 2.0 * w, y + w);

            float tier = (y - dx * (0.461 + 0.37 * seed) + 0.137 * sin(3.17 * dx + 7.19 * seed) + 0.47 * twig + 0.21 * strand + 0.917 * bough) * (1.311 + 0.637 * seed);
            tier += 0.371 * step(0.0, x) + 7.19 * seed;
            float branch = noise2(vec2(tier - 0.5, f + id * 17.0 + 63.0 * smoothstep(-0.091, 0.091, x)));
            float spread = spacing * (0.095 + 0.165 * branch + 0.15 * bough + 0.035 * seed);
            spread *= 0.057 + 0.943 * smoothstep(0.0, 6.27 + 6.11 * seed, y + 0.3);
            float radial = dx / max(0.053, spread);
            float droop = abs(fract(tier) - 0.5);
            float thickness = 0.379 - 0.231 * radial + 0.573 * (twig - 0.39) + 0.533 * (strand - 0.49) + 0.359 * (bough - 0.509);
            float reach = max(dx - spread, dx - 0.36 * spacing);
            float dist = max(reach, max(droop - thickness, -y));
            float softness = 0.033 + 1.69 * w;
            float crown = 1.0 - smoothstep(0.0, 2.0 * softness, dist + softness);
            crown *= 1.0 - smoothstep(0.31, 0.39, dx / spacing);

            float bedLine = 0.25 + bankRise + 0.85 * noise2(ringC * 1.9 + vec2(0.0, py * 0.45));
            float under = 1.0 - smoothstep(0.0, 1.85, py - bedLine);
            float scrub = smoothstep(0.34, 0.84, 0.61 * strand + 0.59 * twig) * (1.0 - smoothstep(0.0, 1.80, py - bedLine - 0.35));
            float shade = max(max(under, max(trunk, crown)), scrub);
            float rim = smoothstep(0.46, 1.053, radial) * crown;

            vec3 green = mix(vec3(0.009, 0.013, 0.007), vec3(0.171, 0.203, 0.059), twig * twig);
            green *= (0.57 + 0.93 * foliage) * (0.58 + 0.81 * strand) * (1.0 - 0.713 * trunk);
            green += vec3(0.71, 0.61, 0.153) * rim * sq(strand) * glow * (0.57 + twig);
            green += vec3(0.10, 0.14, 0.036) * scrub * (0.31 + 0.78 * strand) * (1.0 - trunk);
            vec3 air = mix(vec3(0.113, 0.171, 0.199), vec3(0.419, 0.367, 0.271), glow);
            green = mix(green, air, (0.031 + 0.74 * haze) * (0.613 + 0.61 * mist));
            green *= 1.0 - 0.52 * trunk;
            float alpha = shade * opacity * (1.0 - sunGap * 0.67);
            scattered += trans * alpha * green;
            trans *= 1.0 - alpha;
            if (trans < 0.001) { break; }
        }
    }
    vec3 res = scattered + trans * col;

    // Shadowed mossy ravine floor and distant river mist below the horizon.
    if (dir.y < 0.02) {
        float down = max(0.0, -dir.y);
        vec2 floorUV = dir.xz / (0.18 + down);
        float mossN = fbm4(floorUV * 0.85 + vec2(2.1, -1.9));
        float fernN = noise2(floorUV * 4.5 + vec2(-1.4, 3.2));
        float creekBand = exp(-48.0 * sq(hz.x)) * (0.50 + 0.50 * noise2(floorUV * vec2(6.0, 2.2) + vec2(0.0, sin(t) * 0.2)));
        vec3 floorCol = mix(vec3(0.024, 0.038, 0.032), vec3(0.068, 0.095, 0.056), sat(0.30 + 0.52 * mossN + 0.22 * fernN));
        floorCol = mix(floorCol, vec3(0.085, 0.115, 0.118) + vec3(0.12, 0.11, 0.08) * glow, creekBand * 0.55);
        vec3 mistCol = mix(vec3(0.068, 0.092, 0.095), vec3(0.19, 0.18, 0.15), glow);
        vec3 bed = mix(floorCol, mistCol, 0.34 + 0.50 * exp(-9.0 * down));
        res = mix(bed, res, smoothstep(-0.045, 0.018, dir.y));
    }
    return res;
}

vec3 evalCanopySky(vec3 eye, vec3 rd, vec3 sunDir, float t) {
    float viewW = sat(timberView());
    if (viewW <= 0.0) { return origEvalCanopySky(eye, rd, sunDir, t); }
    if (viewW >= 1.0) { return evalCanopySky360(eye, rd, sunDir, t); }
    return mix(origEvalCanopySky(eye, rd, sunDir, t), evalCanopySky360(eye, rd, sunDir, t), viewW);
}

float sdBox(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, vec3(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

vec3 trestleFrame(vec3 p) {
    float z = (wrapMod(p.z-0.45*p.x-1.5,PERIOD_Z)-12.0)*0.9119215;
    return vec3(p.x*1.0965856+0.45*z,p.y,z);
}

// Square timbers, through-bolted sway braces and low stone footings.
vec2 timberField(vec3 q) {
    float slab = max(abs(q.z)-1.48,max(-0.34-q.y,q.y-6.78));
    if (slab>0.35) { return vec2(slab,1.0); }
    float x = abs(q.x);
    float z = abs(q.z);
    float y = q.y;
    // Nothing occupies the nave below the low chord. Its nearest
    // possible contacts are the footings and the overhead bearer.
    float clearSpan = min(2.38-x,4.24-y);
    if (clearSpan>0.18) { return vec2(clearSpan,1.0); }
    float post = min(abs(x-3.35),abs(x-7.88));
    float local = abs(post-0.74);
    float deck = max(abs(y-6.14)-0.176,abs(z-0.64)-0.15);
    float ties = sdBox(vec3(wrapMod(q.x,0.36)-0.18,y-6.40,z),vec3(0.107,0.083,1.065));
    float rails = max(abs(y-6.554)-0.077,abs(z-0.55)-0.045);
    float cap = sdBox(vec3(local,y-5.86,z),vec3(0.163,0.133,1.18));
    float bearer = max(abs(y-4.35)-0.095,abs(z-0.89)-0.093);
    float low = max(2.48-x,max(abs(y-2.35)-0.097,abs(z-1.04)-0.095));
    float beam = min(min(deck,ties),min(cap,min(low,bearer)));
    float offset = 1.245-y*0.086;
    float uprights = min(abs(z-0.32),abs(z-offset));
    float pier = sdBox(vec3(post,y-0.085,z),vec3(0.897,0.372,1.307))-0.024;
    float sill = sdBox(vec3(post,y-0.505,z),vec3(0.937,0.051,1.377))-0.021;
    pier = min(pier,sill);
    float braceDistance = 45.0;
    float cull = max(post-0.96,max(-y,y-6.13));
    if (cull<0.25) {
        float leg = sdBox(vec3(local,y-3.05,uprights),vec3(0.111,3.05,0.108));
        float yBrace = wrapMod(y-0.35,2.0)-1.0;
        float diagonal = abs(abs(yBrace)*0.74-post)*0.802;
        float brace = max(diagonal-0.067,abs(z-offset-0.132)-0.050);
        braceDistance = max(brace,max(max(0.38-y,y-5.97),post-0.82));
        beam = min(beam,leg);
        float crossCap = sdBox(vec3(local,yBrace,z),vec3(0.084,0.080,offset));
        beam = min(beam,max(crossCap,max(0.64-y,y-5.51)));
    } else {
        beam = min(beam,cull);
    }
    float panel = wrapMod(x+0.655,1.31)-0.655;
    float diagonal = abs(abs(y-5.21)*0.795-abs(panel))*0.782;
    float king = min(abs(x-1.31),abs(x-2.62));
    float truss = max(max(4.34-y,y-6.04),max(x-2.68,abs(z-0.804)-0.082));
    beam = min(beam,max(truss,king-0.076));
    float trussWood = max(truss,diagonal-0.066);
    float sideX = abs(x-5.61);
    float sideDiag = abs(sideX-abs(wrapMod(y-0.35,2.0)-1.0)*1.49)*0.555;
    float sideBrace = max(abs(z-offset)-0.081,max(sideDiag-0.063,sideX-1.54));
    float sideWood = max(sideBrace,max(0.43-y,y-5.82));
    vec2 best = vec2(beam,1.0);
    if (braceDistance<best.x) { best = vec2(braceDistance,1.1); }
    if (trussWood<best.x) { best = vec2(trussWood,1.2); }
    if (sideWood<best.x) { best = vec2(sideWood,1.3); }
    if (pier<best.x) { best = vec2(pier,2.0); }
    if (rails<best.x) { best = vec2(rails,3.0); }
    return best;
}

vec2 mapTrestle(vec3 p) {
    return timberField(trestleFrame(p));
}

vec3 shadeTrestleTimber(vec3 p, vec3 n, vec3 ray, float matId, vec3 sunDir) {
    float wAmt = 0.58 + 0.68 * sat(warmth);
    float fBoost = 0.58 + 0.85 * sat(foliage);
    float pzLin = p.z;
    vec3 q = trestleFrame(p);
    float joint = min(min(abs(p.y-2.35),abs(p.y-4.35)),abs(p.y-6.05));
    float post = min(abs(abs(q.x)-3.35),abs(abs(q.x)-7.88));
    float panel = abs(post-0.74);
    vec2 wood = vec2(q.x+p.y,12.0*q.z+p.y*17.0);
    if (panel<0.136 && joint>0.11 && p.y<5.84) { wood = vec2(p.y,17.0*q.x+15.0*q.z); }
    // Follow the long fibers of each diagonal, including the slant of the bent.
    float deckZ = abs(q.z)-1.245+p.y*0.086;
    float braceY = abs(wrapMod(p.y-0.35,2.0)-1.0);
    if (matId>1.05 && matId<1.15) { wood = vec2(p.y,(post-0.74*braceY)*25.0+deckZ*14.0); }
    if (matId>1.15 && matId<1.25) {
        float u = abs(wrapMod(abs(q.x)+0.655,1.31)-0.655);
        wood = vec2(q.x,(u-0.795*abs(p.y-5.21))*20.0+abs(q.z)*18.0);
    }
    if (matId>1.25 && matId<1.35) { wood = vec2(q.x,(abs(abs(q.x)-5.61)-braceY*1.49)*14.0+deckZ*16.0); }
    float plankGrain = fbm4(wood+vec2(0.0,0.8*noise2(q.xy)));
    float pulp = noise2((q.xy+q.zy)*63.0);
    float fineFiber = noise2(wood*vec2(2.6,4.1))*0.63+pulp*0.37;
    float mossPatch = smoothstep(0.28, 0.76, n.y) * smoothstep(0.34, 0.74, noise2Z(vec2(p.x * 4.2, pzLin * 4.0), 96.0));

    // Iron gusset plate bolt heads spaced rhythmically near timber joints (y ~ 2.35, 4.35, 6.05)
    float heel = min(panel,abs(abs(q.x)-1.31));
    float boltCell = length(vec2(heel,joint));
    float boltHead = 1.0-smoothstep(0.022,0.037,boltCell);
    float plate = 1.0-smoothstep(0.083,0.098,max(heel,joint));
    vec3 albedo = vec3(0.14);
    if (matId < 1.5) {
        // Silvery weathered creosote-aged coastal redwood bridge timbers with deep bark-brown fissures
        vec3 agedShadow = vec3(0.018, 0.015, 0.012);
        vec3 silverTimber = vec3(0.185, 0.161, 0.135);
        albedo = mix(agedShadow, silverTimber, smoothstep(0.19,0.89,plankGrain * 0.65 + fineFiber * 0.35));
        albedo = mix(albedo, vec3(0.055, 0.135, 0.026) * fBoost, mossPatch * 0.62);
        // Rusted dark iron tie-bolts at truss intersections
        albedo = mix(albedo, vec3(0.027,0.025,0.022)+vec3(0.22,0.165,0.11)*boltHead,plate);
    } else if (matId < 2.5) {
        // Damp mossy poured-concrete creek pier footing darkened near waterline
        float damp = 1.0 - smoothstep(0.0, 0.65, p.y);
        vec2 field = (q.xy+q.zy+vec2(0.0,0.71*q.z))*6.5;
        float gravel = fbm4(field);
        albedo = mix(vec3(0.059,0.064,0.063),vec3(0.266,0.257,0.226),gravel);
        albedo *= 0.42+0.77*pulp+0.34*noise2(field*6.7);
        albedo = mix(albedo, vec3(0.059,0.087,0.027)*(0.47+0.99*pulp) * fBoost, smoothstep(0.38,0.67,gravel+0.18*damp-0.092*pulp)*(0.75+0.23*mossPatch));
        albedo *= mix(1.0, 0.58, damp);
    } else {
        // Weathered rusted-flank steel railroad track with silver polished crown
        float crown = smoothstep(0.65, 0.95, n.y);
        albedo = mix(vec3(0.11, 0.062, 0.034), vec3(0.32, 0.34, 0.36), crown);
    }

    float ndl = sat(dot(n, sunDir));
    float rim = pow(1.0 - sat(dot(n, -ray)), 2.8) * smoothstep(-0.05, 0.88, dot(ray, sunDir) + 0.32);
    vec3 amb = mix(vec3(0.078,0.091,0.108),vec3(0.48,0.51,0.54), sat(n.y * 0.5 + 0.5));
    float occlusion = sat(mapTrestle(p+n*0.18).x*6.2);
    float sunPath = sat(mapTrestle(p+sunDir*0.28).x*6.4);
    if (rigChanged() && ndl>0.0 && sunPath>0.0) {
        // Track the light through the lattice to the sunward edge of the deck.
        float visibility = 1.0;
        float dist = 0.046;
        for (int k = 0; k<14; k++) {
            if (q.z+0.82*dist>1.43 || p.y+dist*sunDir.y>6.65) { break; }
            float gap = mapTrestle(p+n*0.012+sunDir*dist).x;
            visibility = min(visibility,sat(13.0*gap/dist));
            if (visibility<0.001) { break; }
            dist += max(0.012,0.91*gap);
        }
        sunPath *= mix(1.0,visibility,timberView());
    }
    amb *= 0.47+0.53*occlusion;
    vec3 sunLit = vec3(1.85,1.38,0.74)*ndl*wAmt*sunPath*(0.22+1.27*dapple(p,sunDir));
    return albedo * (amb + sunLit) + vec3(0.95, 0.72, 0.36) * rim * wAmt * 0.035;
}

vec4 traceTrestle(vec3 eye, vec3 ray, float tMax, vec3 sunDir) {
    float tm = 0.025;
    // Clip against the repeating bridge in its skewed local frame.
    float vz = (ray.z-0.45*ray.x)*0.9119215;
    float period = PERIOD_Z*0.9119215;
    float vzSign = 2.0*step(0.0,vz)-1.0;
    float forward = abs(vz);
    float toBand = 0.0;
    float endBand = 0.0;
    float originZ = trestleFrame(eye).z*vzSign;
    float midZ = 0.0;
    if (forward<0.00001 && abs(originZ)>1.52) { return vec4(0.0,0.0,0.0,180.0); }
    for (int i = 0; i < 180; i++) {
        if (i>=96+int(84.0*timberView())) { break; }
        if (tm>=endBand) {
            float phaseZ = originZ+tm*forward;
            float center = period*floor((phaseZ+period-1.52)/period);
            if (phaseZ>=center+1.52) { center += period; }
            midZ = (originZ-center)*vzSign;
            toBand = (center-1.52-originZ)/max(forward,0.00001);
            endBand = (center+1.52-originZ)/max(forward,0.00001);
            tm = max(tm,toBand);
        }
        if (tm >= tMax) { break; }
        vec3 p = eye + ray * tm;
        if (p.y > 6.76 && ray.y > 0.0) { break; }
        float localZ = midZ+tm*vz;
        vec3 coord = vec3(p.x*1.0965856+0.45*localZ,p.y,localZ);
        vec2 res = timberField(coord);
        float hitEps = 0.0018 + 0.00022 * tm;
        if (res.x < hitEps) {
            float e = 0.005;
            float d0 = res.x;
            vec3 n = normalize(vec3(
                mapTrestle(p + vec3(e, 0.0, 0.0)).x - d0,
                mapTrestle(p + vec3(0.0, e, 0.0)).x - d0,
                mapTrestle(p + vec3(0.0, 0.0, e)).x - d0
           ) + vec3(1e-6));
            return vec4(shadeTrestleTimber(p,n,ray,res.y,sunDir),tm);
        }
        tm += max(0.002, res.x * 0.93);
    }
    return vec4(0.0,0.0,0.0,180.0);
}

// A single stem position for bark and crown, including the deck clearing.

// Trace towering furrowed coastal redwood trunks flanking the ravine.
vec4 traceRedwoods(vec3 eye, vec3 ray, float tMax, vec3 sunDir, bool isRefl) {
    float outT = tMax;
    vec3 outCol = vec3(0.0);
    vec4 winner = vec4(0.0);
    vec2 shape = vec2(0.0);
    if (ray.z<0.04 && !rigChanged()) { return vec4(0.0,0.0,0.0,180.0); }
    float heading = 2.0*step(0.0,ray.z)-1.0;
    float depthRate = max(0.00001,abs(ray.z));

    float wAmt = 0.55 + 0.70 * sat(warmth);
    float fBoost = 0.55 + 0.85 * sat(foliage);
    bool moved = rigChanged();
    float movement = timberView();
    float rowStep = 4.0;
    float pzStart = eye.z;
    float r0 = floor(pzStart / rowStep);
    int maxRows = 10;
    if (isRefl) { maxRows = 8; }
    if (moved) { maxRows = 11; }

    for (int rk = 0; rk < 11; rk++) {
        if (rk >= maxRows) { break; }
        float rIdx = r0+heading*float(rk);
        if (moved) { rIdx -= heading; }
        float rowZ = (rIdx + 0.5) * rowStep;
        float rowDepth = (rowZ-eye.z)*heading;
        if (moved) {
            if (rowDepth< -2.95) { continue; }
        } else if (rowDepth< -1.2 || rowDepth>34.0) { continue; }
        if (rowDepth-2.95 > depthRate*outT) { break; }
        float approxT = rowDepth/depthRate;
        if (depthRate<0.04) { approxT = max(2.0,approxT); }

        float rMod = wrapMod(rIdx, 6.0);
        float rpz = rowZ;
        float cx = creekCenterX(rpz);
        vec3 approxP = eye + ray * approxT;
        float side = 2.0*step(cx,approxP.x)-1.0;

        for (int ci = 0; ci < 4; ci++) {
            if (!moved && (ci>=2 || (isRefl && ci>0))) { break; }
            if (ci==2) { side = -side; }
            vec4 tree = texelFetch(trunksTex,ivec2((ci%2)+int(side+1.0),int(rMod)),0);
            if (tree.w<=0.0) { continue; }
            float tx = tree.x;
            float tz = tree.z+(rIdx-rMod)*4.0;
            float h1 = tree.y;
            float h2 = (tz-rowZ)/2.1+0.5;
            float h3 = (tree.w-0.44)/0.34;
            float rad = tree.w;
            if (isRefl && (ci%2)==1) {
                rad *= movement;
                if (rad<0.003) { continue; }
            }
            float radBound = rad * 1.69;
            if (isRefl) { radBound = rad; }
            if (moved) { radBound = mix(radBound,max(radBound,max(1.605*rad+0.07,0.865*rad+0.75)),movement); }
            vec2 oc = eye.xz - vec2(tx, tz);
            float qa = dot(ray.xz, ray.xz);
            if (qa < 1e-5 && !moved) { continue; }
            float qb = dot(oc, ray.xz);
            float qc = dot(oc, oc) - radBound * radBound;
            float disc = qb * qb - qa * qc;
            float tNear = 0.025;
            float tFar = outT;
            if (qa>1e-10) {
                if (disc < 0.0) { continue; }
                float sDisc = sqrt(disc);
                tNear = max(0.25, (-qb - sDisc) / qa);
                if (moved) { tNear = max(mix(0.25,0.025,movement),(-qb-sDisc)/qa); }
                tFar = min(outT, (-qb + sDisc) / qa);
            } else if (qc>0.002) { continue; }
            if (tNear >= tFar) { continue; }

            float ht = -1.0;
            float leanSlope = (h2 - 0.5) * 0.042;
            float leanZ = (h1 - 0.5) * 0.024;
            if (isRefl && movement<0.00001) {
                ht = tNear;
            } else {
                // Refine intersection against organically leaning, buttress-flared coastal redwood trunk.
                float stepT = tNear;
                for (int k = 0; k < 42; k++) {
                    if (k>=13+int(29.0*movement)) { break; }
                    if (stepT > tFar) { break; }
                    vec3 sp = eye + ray * stepT;
                    float py = max(0.0, sp.y - 0.15);
                    vec2 center = vec2(tx + leanSlope * py + 0.06 * sin(py * 0.65 + h1 * 8.0), tz + leanZ * py);
                    if (isRefl) { center = mix(vec2(tx,tz),center,movement); }
                    vec2 rel = sp.xz - center;
                    float angS = atan(rel.y, rel.x);
                    float flare = 0.56 * exp(-py * 0.85) * (0.64 + 0.36 * cos(angS * 5.0 + h1 * 14.0));
                    float flute = 0.045 * sin(angS * 9.0 + py * 0.5 + h3 * 10.0);
                    float rEff = rad * (1.0 + flare + flute - 0.018 * min(py, 10.0));
                    if (isRefl) { rEff = mix(rad,rEff,movement); }
                    float dCyl = length(rel) - rEff;
                    if (moved) { dCyl = max(dCyl,max(-0.5-sp.y,sp.y-28.0)); }
                    if (dCyl <= 0.006) {
                        ht = stepT;
                        break;
                    }
                    if (moved) {
                        float speed = sqrt(qa) + abs(ray.y)*(0.11+0.4*exp(-0.85*py));
                        if (sp.y>28.0 || sp.y< -0.5) { speed = max(speed,abs(ray.y)); }
                        stepT += mix(max(0.012,dCyl*0.84),max(0.006,dCyl*0.78/speed),movement);
                    } else { stepT += max(0.012, dCyl * 0.84); }
                }
            }
            if (ht<0.0 || (!moved && ht <= 0.25) || ht >= outT) { continue; }

            vec3 hp = eye + ray * ht;
            if (!moved && (hp.y < -0.5 || hp.y > 28.0)) { continue; }

            winner = vec4(tx,tz,leanSlope,leanZ);
            shape = vec2(h1,rad);
            outT = ht;
        }
    }
    if (outT<tMax) {
        vec3 hp = eye + ray*outT;
        float tx = winner.x;
        float tz = winner.y;
        float leanSlope = winner.z;
        float leanZ = winner.w;
        float h1 = shape.x;
        float rad = shape.y;
        float hpy = max(0.0,hp.y-0.15);
        vec2 hCenter = vec2(tx + leanSlope * hpy + 0.06 * sin(hpy * 0.65 + h1 * 8.0), tz + leanZ * hpy);
        float buttressSlope = 0.48 * rad * exp(-hpy * 0.85);
        vec3 n = normalize(vec3(hp.x - hCenter.x, buttressSlope, hp.z - hCenter.y));
        float ang = atan(n.z, n.x);
        if (moved && hp.y>=27.994) { n = vec3(0.0,1.0,0.0); }
        // Deep vertical fibrous redwood bark ridges and warm cinnamon furrows.
        float u = ang/TAU+0.5;
        float run = u+0.011*(noise2Z(vec2(hp.y*0.67,u*26.0),26.0)-0.5);
        float furrow = fbm3Z(vec2(hp.y*0.85+h1*123.0,run*51.0),51.0);
        float fineBark = noise2Z(vec2(hp.y*7.8,run*258.0),258.0);
        float ridge = smoothstep(0.24,0.67,0.78*furrow+fineBark*0.22);
        float slope = noise2Z(vec2(hp.y*0.85+h1*123.0,run*51.0+0.16),51.0);
        slope -= noise2Z(vec2(hp.y*0.85+h1*123.0,run*51.0-0.16),51.0);
        vec3 nBump = normalize(n+vec3(-n.z,0.0,n.x)*(slope*4.3+0.47*(fineBark-0.5)));
        vec3 barkDark = vec3(0.023,0.014,0.011);
        vec3 barkCinn = vec3(0.214,0.126,0.078);
        vec3 barkCol = mix(barkDark, barkCinn, ridge);
        float baseMoss = (1.0 - smoothstep(0.4, 2.8, hp.y)) * smoothstep(0.38, 0.76, fineBark);
        barkCol = mix(barkCol, vec3(0.036, 0.095, 0.022) * fBoost, baseMoss * 0.72);

        float ndl = sat(dot(nBump,sunDir))*(0.12+1.36*dapple(hp,sunDir))*smoothstep(-0.46,0.28,dot(n,sunDir));
        float rim = pow(1.0 - sat(dot(nBump, -ray)), 2.5) * smoothstep(-0.1, 0.9, dot(ray, sunDir) + 0.3);
        vec3 amb = vec3(0.23,0.24,0.23) * (0.45 + 0.55 * smoothstep(0.0, 5.0, hp.y));
        vec3 sunLit = vec3(1.85, 1.24, 0.62) * ndl * wAmt * (0.45 + 0.55 * smoothstep(1.0, 6.0, hp.y));
        vec3 col = barkCol * (amb + sunLit) + vec3(0.85, 0.54, 0.24) * rim * wAmt * 0.032;

        outCol = col;
    }
    return vec4(outCol,outT);
}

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

vec4 structures(vec3 eye, vec3 ray, float limit, vec3 sunDir, bool bounce) {
    vec4 trunks = traceRedwoods(eye,ray,limit,sunDir,bounce);
    vec4 bridge = traceTrestle(eye,ray,trunks.a,sunDir);
    if (bridge.a<trunks.a) { return bridge; }
    return trunks;
}

vec3 shadeCreekWater(vec3 p, vec3 ray, float t, vec3 sunDir) {
    vec3 wn = slopeAt(p.xz,1);
    vec3 bounce = reflect(ray,wn);
    bounce.y = max(0.02,bounce.y);
    bounce = normalize(bounce);
    vec3 origin = p+vec3(0.0,0.023,0.0);
    float b = terrain(origin,bounce,24.0,0);
    vec4 hit = structures(origin,bounce,min(24.0,b),sunDir,true);
    vec3 reflected = hit.rgb;
    if (hit.a>=24.0) { reflected = evalCanopySky(origin,bounce,sunDir,t); }
    else {
        if (hit.a==b) { reflected = shadeRavine(origin+b*bounce,bounce,sunDir); }
    }
    float ripple = smoothstep(0.015,0.143,length(wn.xz));
    vec3 decayed = reflected/(vec3(1.0)+0.59*reflected);
    reflected = mix(reflected,decayed,0.21+0.54*ripple);
    return reflected;
}

// Solve the rib curvature in the local frond frame. Invert the oblique
// leaflet pitch so the mask and venation track the very same pinna.

vec4 draw(vec2 uv) {
    ivec2 size = ivec2(textureSize(groveTex,0));
    // Map the reduced ray to the center of one full-resolution sample.
    ivec2 raster = max((size*ivec2(345))/ivec2(1000),ivec2(1));
    ivec2 sampleCell = ivec2(uv*vec2(raster));
    ivec2 px = ((sampleCell*ivec2(2)+ivec2(1))*size)/(raster*ivec2(2));
    float depth = texelFetch(groveTex,px,0).w;
    vec2 pixelUv = (vec2(px)+vec2(0.5))/vec2(size);
    vec2 res = vec2(textureSize(groveTex,0));
    vec2 film = (pixelUv - vec2(0.5)) * res / min(res.y, res.x * 1.24);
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

    if (depth<0.0) {
        return vec4(shadeCreekWater(eye-ray*depth,ray,t,sunDir),-depth);
    }
    if (depth<=23.0) {
        float farD = 0.0;
        for (int i = 0; i<25; i++) {
            ivec2 tap = px+ivec2(i%5-2,i/5-2);
            farD = max(farD,texelFetch(groveTex,clamp(tap,ivec2(0),size-ivec2(1)),0).w);
        }
        if (farD<=23.0) { return vec4(0.0,0.0,0.0,-1.0); }
    }
    return vec4(evalCanopySky(eye,ray,sunDir,t),0.0);
}

void main() { fragColor = draw(v_texCoord); }
