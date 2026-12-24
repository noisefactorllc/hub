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
uniform float steam;
uniform float minerals;
uniform float turquoise;
uniform float sunlight;
uniform float warmth;
uniform sampler2D basinTex;
uniform sampler2D peaksTex;
uniform sampler2D cornersTex;
uniform sampler2D blockTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float TIER_SCALE = 3.08;
float wrapMod(float x, float m) { return x-m*floor(x/m); }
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
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// The four corners of a cell at once. Direct3D copies this into every
// place that calls it.
vec4 hashCorners(ivec2 x, ivec2 y) {
    uvec4 h = (uvec4(x.xyxy)*1597334677u) ^ (uvec4(y.xxyy)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return vec4(h ^ (h >> 16u)) * 2.32830643654e-10;
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    vec4 v = hashCorners(ivec2(vec2(i.x,i.x+1.0)),ivec2(vec2(i.y,i.y+1.0)));
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
}

float sat(float x) { return clamp(x,0.0,1.0); }
float sq(float x) { return x*x; }
float bell(float x) { return exp(-x*x); }
float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    vec4 v = hashCorners(ivec2(vec2(i.x,i.x+1.0)),ivec2(vec2(y0,y1)));
    return mix(mix(v.x,v.y,u.x),mix(v.z,v.w,u.x),u.y);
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
    float a = 0.5;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}



vec3 camera() {
    float t = TAU*fract(time);
    float x = 0.62+(drift-0.5)*2.37+0.163*sin(t*2.0);
    float y = 2.164+1.31*altitude+0.171*cos(3.0*t);
    return vec3(x,y,fract(travel)*PERIOD_Z);
}
vec3 viewRay(vec2 uv) {
    float t = TAU*fract(time);
    vec2 f = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.34);
    float pan = (drift-0.5)*0.26-0.021+0.019*sin(2.0*t);
    float lift = -0.205+0.071*(altitude-0.5)+0.011*cos(t);
    vec3 aim = normalize(vec3(pan,lift,1.0));
    vec3 u = normalize(cross(vec3(0.0,1.0,0.0),aim));
    return normalize(0.923*aim+u*f.x+cross(aim,u)*f.y);
}

// The program view turns about a level frame at the heading of the shot.
// The tilt of the shot belongs to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = camera();
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!rigChanged()) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}

ivec2 vertex(ivec2 q) { return ivec2(clamp(q.x,0,959),q.y%1024); }
vec2 terrainUV(vec2 p) {
    float x = p.x-0.5*(min(p.x+5.625,0.0)+max(p.x-5.625,0.0));
    x -= (0.5-1.0/11.0)*(min(p.x+9.0,0.0)+max(p.x-9.0,0.0));
    return vec2(clamp(x*(1024.0/24.0)+480.0,0.0,958.998),min(wrapMod(p.y*(1024.0/24.0),1024.0),1023.9999));
}
vec4 field(vec2 p) {
    vec2 q = terrainUV(p);
    ivec2 b = ivec2(floor(q));
    vec2 f = fract(q);
    vec4 lo = mix(texelFetch(basinTex,b,0),texelFetch(basinTex,vertex(b+ivec2(1,0)),0),f.x);
    vec4 hi = mix(texelFetch(basinTex,vertex(b+ivec2(0,1)),0),texelFetch(basinTex,vertex(b+ivec2(1)),0),f.x);
    return mix(lo,hi,f.y);
}

float surfaceHeight(vec2 p) {
    vec2 t = terrainUV(p);
    vec4 h = texelFetch(cornersTex,ivec2(t),0);
    vec2 f = fract(t);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

// Use the upper envelope for air and the bare mineral floor for refracted rays.
float trace(vec3 eye, vec3 rd, float start, float maxD, bool liquid) {
    float d = start;
    float dx = 1.0/max(abs(rd.x),0.000001);
    float along = rd.z;
    float farEdge = 1.0;
    float miss = 160.0;
    if (rigChanged()) {
        // Walk the cells in either direction.
        along = abs(rd.z);
        farEdge = step(0.0,rd.z);
        miss = 10000.0;
    }
    float dz = 1.0/max(along,0.000001);
    float nearEdge = step(0.0,rd.x);
    float invXZ = 1.0/max(0.1,max(abs(rd.x),along));
    float slope = min(0.0,rd.y)*invXZ;
    for (int i = 0; i < 640; i++) {
        vec3 p = eye+rd*d;
        if (d > maxD || (rd.y >= 0.0 && p.y > 3.25) || abs(p.x) > 50.6) { break; }
        vec2 texel = terrainUV(p.xz);
        ivec2 cell = ivec2(texel*0.125);
        float high = 0.0;
        if (liquid) {
            vec4 cap = texelFetch(peaksTex,cell,0);
            float advance = 0.0;
            if (p.y+1.125*slope > cap.w) { advance = 1.125; }
            else if (p.y+0.375*slope > cap.z) { advance = 0.375; }
            else if (p.y+0.1875*slope > cap.y) { advance = 0.1875; }
            if (advance > 0.0) {
                d += advance*invXZ;
                continue;
            }
            high = cap.x;
        } else { high = texelFetch(blockTex,cell,0).y; }
        float ring = abs(float(cell.x)-59.5);
        float mulX = 1.0+step(30.0,ring)+9.0*step(39.0,ring);
        float mulZ = 1.0;
        vec2 edgeF = fract(texel*0.125);
        float skip = 0.1875*min(abs(nearEdge-edgeF.x)*dx*mulX,abs(farEdge-edgeF.y)*dz*mulZ);
        if (p.y+skip*min(0.0,rd.y) > high) {
            d += skip+0.000013;
            continue;
        }
        vec2 a = fract(texel);
        float span = 0.0234375*min(abs(nearEdge-a.x)*dx*mulX,abs(farEdge-a.y)*dz*mulZ);
        vec2 v = vec2(rd.x/mulX,rd.z/mulZ)/0.0234375;
        vec4 h = texelFetch(cornersTex,ivec2(texel),0);
        if (!liquid) {
            ivec2 vtx = ivec2(texel);
            h = vec4(texelFetch(basinTex,vtx,0).x,texelFetch(basinTex,vertex(vtx+ivec2(1,0)),0).x,
                     texelFetch(basinTex,vertex(vtx+ivec2(0,1)),0).x,texelFetch(basinTex,vertex(vtx+ivec2(1)),0).x);
        }
        float twist = h.w-h.z-h.y+h.x;
        vec2 delta = vec2(h.y-h.x,h.z-h.x);
        float c = p.y-h.x-dot(a,delta)-twist*a.x*a.y;
        if (c <= 0.0) { return d; }
        float b = rd.y-dot(v,delta)-twist*(v.x*a.y+v.y*a.x);
        float discr = b*b+4.0*twist*v.x*v.y*c;
        if (discr >= 0.0) {
            float denom = sqrt(discr)-b;
            if (denom*span >= 2.0*c) { return d+2.0*c/max(0.0000001,denom); }
        }
        d += span+0.000008;
    }
    return miss;
}



vec3 dawn() { return normalize(vec3(-0.418,0.354,1.0)); }
vec3 overcast(vec3 ray, float t) {
    float glow = exp(-3.1*length(ray-dawn()));
    float edge = exp(-6.71*abs(ray.y));
    vec3 color = mix(vec3(0.097,0.169,0.326),vec3(0.57,0.407,0.279),edge);
    color += vec3(1.86,0.937,0.387)*glow;
    return color*(0.47+0.66*sunlight);
}
// 0 in the original shot, 1 after the first degrees of a turn. Very wide
// and very tall pictures reach past the edges of the screen at rest.
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
// The ridges stand on a flat screen ahead. Past its edges they run back
// and forth around the horizon and close astern. The third value keeps the
// true bearing for the sun.
vec3 bearing(vec3 ray) {
    if (!rigChanged()) {
        vec2 q = ray.xy/max(0.15,ray.z);
        return vec3(q,q.x);
    }
    float a = atan(ray.x,ray.z+0.000001*step(abs(ray.z),0.0000005));
    float side = 2.0*step(0.0,a)-1.0;
    float past = abs(a)-0.8203;
    vec2 q = ray.xy/max(0.15,ray.z);
    if (past<=0.0) { return vec3(q,q.x); }
    float turn = past*1.386;
    float x = 1.0724-turn;
    if (turn>2.1448) { x = turn-3.2172; }
    return mix(vec3(q,q.x),vec3(side*x,1.4663*ray.y/max(0.0001,length(ray.xz)),side*(1.0724+2.15*past)),leaving());
}
// Beyond the springs the forest closes in, seen from above.
vec3 woods(vec3 p, float dist) {
    float crown = noise2Z(p.xz*vec2(0.93,1.0),24.0);
    float tip = noise2Z(p.xz*vec2(3.7,3.5),84.0);
    float stand = noise2Z(p.xz*vec2(0.11,0.125),3.0);
    float detail = mix(crown*0.55+tip*0.45,0.5,smoothstep(40.0,190.0,dist));
    vec3 ground = mix(vec3(0.011,0.018,0.015),vec3(0.071,0.079,0.037),sq(detail)*(0.5+0.9*stand));
    return ground*(0.6+0.9*sunlight);
}
vec3 divide(vec3 ray, vec3 eye, float t) {
    vec3 place = bearing(ray);
    vec2 uv = place.xy;
    float sunspot = bell(2.87*(place.z+0.56));
    vec3 sky = overcast(ray,t);
    vec2 driftUV = vec2(0.16*sin(t),0.084*cos(t));
    vec2 stratus = uv*vec2(4.51,19.3)+driftUV;
    float cloud = 0.0;
    // Direct3D would write out a loop whose length it knows.
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        vec2 at = stratus;
        if (i==1) {
            if (!rigChanged() || uv.y<=0.5) { break; }
            // Overhead the bank of cloud lies flat above the valley.
            at = ray.xz/max(0.05,ray.y)*vec2(4.1,6.7)+driftUV;
        }
        float bank = fbm4(at+vec2(0.16*fbm4(at*2.4)));
        if (i==0) { cloud = bank; } else { cloud = mix(cloud,bank,leaving()*smoothstep(0.5,1.1,uv.y)); }
    }
    sky *= 0.736+0.247*smoothstep(0.17,0.73,cloud);
    if (uv.y > 0.46) { return sky; }
    vec3 color = sky;
    for (int i = resolution.x<0.0 ? 1 : 0; i < 6; i++) {
        float k = float(i);
        float x = uv.x+0.00074*eye.x*sq(k)+0.0014*k*sin(t);
        float h = uv.y;
        float valley = abs(x-0.117*sin(k*4.92));
        float side = smoothstep(0.01,0.76,valley);
        float shoulder = mix(0.134-0.036*k,0.153-0.021*k,side);
        shoulder += (0.038+0.039*cos(1.1+k*3.31))*side;
        float s = fbm4(vec2(3.71*x,7.1*k));
        float edge = shoulder+0.187*(s-0.54)+0.024*cos(11.3*x+3.07*k);
        if (h > edge+0.171) { continue; }
        float haze = 0.003+0.612*exp(-0.87*k);
        float rise = 1.0-smoothstep(-0.01,0.16,h-edge+0.131);
        vec3 air = mix(vec3(0.31,0.279,0.253),vec3(0.639,0.398,0.226),sunspot);
        float wood = fbm4(vec2(34.0*x+17.71*k,h*23.41));
        float ravine = fbm4(vec2(x*12.11+0.93*k,11.21*h+1.8*s));
        vec3 ground = mix(vec3(0.011,0.018,0.015),vec3(0.044,0.051,0.028),sq(sat(wood+0.52*ravine-0.17)));
        ground *= (0.21+1.74*sq(sat(1.21*ravine)))*(0.71+0.69*noise2(vec2(731.9*x,224.0*h)));
        vec3 mist = air*(haze+0.112*rise*(1.0-0.187*k));
        if (h < edge) { color = ground+mist; }
        if (k < 1.0 || h < edge-0.29) { continue; }
        // Each row has an independent pitch and canopy. Branch tiers
        // broaden downward, with irregular drooping edges in backlight.
        for (int j = 0; j < 5; j++) {
            float lane = float(j);
            float tall = (0.0051+0.0031*sq(k))*(0.57+0.106*lane);
            float pitch = tall*(0.239+0.018*lane);
            float xx = x/pitch+34.7*k+3.21*lane+0.093*s+0.041*sin(119.1*x);
            float id = floor(xx);
            float seed = hash21(ivec2(vec2(id,k*13.0+lane)));
            float grove = noise2(vec2(0.187*id+71.47*k,42.69*lane));
            if (seed < 0.005+0.36*sq(1.0-grove)) { continue; }
            float angle = hash21(ivec2(vec2(id+18.0,k*31.0+lane)));
            float base = edge+(seed-0.51)*tall*0.52-lane*0.049-0.037*lane*hash21(ivec2(vec2(floor(id/4.0),k+31.0)));
            float height = tall*(0.27+0.773*angle+0.52*grove);
            float y = (h-base)/height;
            if (y < 0.0 || y > 1.0) { continue; }
            float r = (fract(xx)-0.5+(angle-0.5)*0.23+0.071*y*(0.5-seed))*pitch/height;
            float level = y*(7.1+4.1*angle)+seed+abs(r)*3.74;
            float bristle = noise2(vec2(93.1*r+37.1*id,46.1*y+seed));
            float fringe = 0.29*(1.0-y)*(0.69+0.42*fract(level)+0.54*(bristle-0.29));
            float width = max(0.007*sqrt(1.0-y),fringe*smoothstep(0.02,0.117,y));
            if (abs(r) >= width) { continue; }
            float limb = sat(0.46-3.51*r+0.26*y);
            float needles = (0.18+0.74*bristle)*sq(limb)*(0.41+0.89*fract(level));
            vec3 spruce = vec3(0.005,0.008,0.009)+vec3(0.086,0.073,0.021)*needles*(0.39+seed);
            color = mix(color,spruce+mist*(1.0-0.069*lane),smoothstep(0.0,0.29,y));
        }
    }
    float valleyFog = bell(7.4*(uv.y+0.041))*bell(1.73*uv.x);
    float low = bell(16.4*(uv.y+0.072));
    vec3 air = mix(vec3(0.237,0.227,0.224),vec3(0.611,0.423,0.28),sunspot);
    return mix(color,air,(0.321*valleyFog+0.139*low)*(0.63+0.69*cloud));
}

// What lies behind the terraces: the ridges, and for a high eye the woods
// between them and the springs.
vec3 beyond(vec3 eye, vec3 ray, float t) {
    float above = 0.0;
    if (rigChanged()) { above = smoothstep(3.6,9.0,eye.y)*smoothstep(0.0,0.07,-ray.y); }
    vec3 color = vec3(0.0);
    if (above<1.0) { color = divide(ray,eye,t); }
    if (above>0.0) {
        float dist = (eye.y-1.0)/max(0.004,-ray.y);
        float low = 1.0-smoothstep(0.03,0.36,-ray.y);
        vec3 air = mix(vec3(0.237,0.227,0.224),vec3(0.611,0.423,0.28),low*bell(2.87*(bearing(ray).z+0.56)));
        air = mix(vec3(0.119,0.138,0.139),air,low);
        color = mix(color,mix(woods(eye+ray*dist,dist),air,1.0-exp(-0.0057*dist)),above);
    }
    return color;
}
vec3 shadeTerrace(vec3 p, vec3 eye, vec3 ray, float zScroll, float t, vec3 sunDir) {
    float pzLin = p.z + zScroll;
    float minAmt = sat(minerals);
    float turqAmt = sat(turquoise);
    float sunAmt = 0.58 + 0.64 * sat(sunlight);
    float dist = length(p - eye);
    float distAtten = exp(-dist * 0.040);

    vec4 tf = field(p.xz);
    float rockH = tf.x;
    float waterH = tf.y;
    float rimMask = tf.z;
    bool isWater = waterH > rockH + 0.004;

    float e = 0.027;
    float rL = surfaceHeight(p.xz - vec2(e, 0.0));
    float rR = surfaceHeight(p.xz + vec2(e, 0.0));
    float rD = surfaceHeight(p.xz - vec2(0.0, e));
    float rU = surfaceHeight(p.xz + vec2(0.0, e));
    vec3 nRock = normalize(vec3(rL - rR, 2.0 * e, rD - rU));

    float mTex = fbm3Z(vec2(p.x * 1.4, pzLin * 1.25), 30.0);
    float fine = noise2Z(vec2(p.x * 7.5, pzLin * 7.0), 168.0);
    float micro = noise2Z(vec2(p.x * 24.0 + mTex * 2.0, pzLin * 20.0), 480.0);
    float streak = noise2Z(vec2(p.x * 18.0 + mTex * 2.6, pzLin * 6.0), 144.0);
    float ribs = noise2Z(p.xz*14.0+vec2(mTex+0.25*fine-0.34*p.y),336.0);
    float dripFlute = 0.54*ribs+0.33*fine+0.23*micro;

    // Calcified chalky ivory travertine lips vs deep sienna/rust/ochre thermophile bacterial basins
    vec3 ivoryDry = vec3(0.84, 0.80, 0.74);
    vec3 creamWet = vec3(0.50, 0.43, 0.34);
    vec3 ochreGold = vec3(0.68, 0.36, 0.085);
    vec3 rustSienna = vec3(0.52, 0.145, 0.022);
    vec3 darkSinter = vec3(0.16, 0.14, 0.12);

    float steepWall = 1.0 - smoothstep(0.42, 0.88, nRock.y);
    float mineralBand = smoothstep(0.26, 0.68, mTex * 0.55 + streak * 0.45) * minAmt;
    float rustPocket = smoothstep(0.40, 0.78, (1.0 - mTex) * 0.52 + fine * 0.48) * minAmt;
    float wetDryBand = 0.5 + 0.5 * sin(p.y * 41.0 + mTex * 4.5+1.16*micro);
    float crustLip = sat(rimMask * (0.76 + 0.24 * micro) + smoothstep(0.58, 0.90, fine * 0.50 + micro * 0.50) * 0.40);

    vec3 rockAlb = mix(creamWet, ivoryDry, sat(crustLip + (1.0 - steepWall) * wetDryBand * 0.30));
    rockAlb = mix(rockAlb, ochreGold, sat((steepWall * 0.64 + mineralBand * 0.62) * minAmt * (1.0 - rimMask * 0.45)));
    rockAlb = mix(rockAlb, rustSienna, sat(rustPocket * (1.0 - rimMask * 0.72) * (0.62 + 0.38 * wetDryBand) * 0.95));
    rockAlb *= (0.76 + 0.32 * mix(micro, dripFlute * 0.55 + wetDryBand * 0.45, steepWall));
    rockAlb = mix(rockAlb, darkSinter, smoothstep(0.66, 0.94, 1.0 - fine * 0.5 - micro * 0.5) * 0.32);

    float scale = noise2Z(vec2((p.x+p.y)*123.41,pzLin*143.0)+vec2(ribs+1.43*wetDryBand),3432.0);
    float gravel = (scale-0.5)*(1.0-smoothstep(3.51,8.16,dist));
    vec3 margin = vec3(0.117,0.079,0.048)*(0.42+0.98*micro+0.57*gravel);
    if (!isWater) {
        float sinter = noise2Z(vec2(p.x*35.6+0.48*p.y,pzLin*32.0-0.53*p.y)+vec2(ribs+0.17*wetDryBand),768.0);
        float fluting = mix(dripFlute,streak,0.29)+0.21*(sinter-0.43);
        float calcium = smoothstep(0.04,0.66,fluting+0.29*(mTex-0.44));
        float siderite = smoothstep(0.24,0.67,mTex)*smoothstep(0.23,0.51,wetDryBand);
        vec3 curtain = mix(vec3(0.441,0.176,0.041),vec3(0.968,0.896,0.791),calcium);
        curtain *= (0.39+0.67*fluting+0.22*siderite);
        rockAlb = mix(rockAlb,curtain,steepWall*(1.0-smoothstep(-3.7,0.12,p.x)));
        float veins = noise2Z(vec2(p.x*53.7+0.83*p.y,pzLin*(1498.0/PERIOD_Z)+1.23*p.y),1498.0);
        float moss = sat(tf.w+0.14*smoothstep(-1.64,0.21,p.x));
        rockAlb = mix(rockAlb, mix(vec3(0.117,0.047,0.021),vec3(0.439,0.163,0.027),mTex), sat((1.09-0.91*crustLip)*moss*minerals*1.24));
        float sparkle = gravel;
        float trough = (rL+rR+rU+rD-4.0*p.y)/e;
        float ao = 1.0-0.43*smoothstep(0.018,0.96,trough);
        rockAlb *= (0.37+0.72*veins+0.32*micro+0.69*sparkle+0.15*steepWall*sinter)*ao;
        vec3 n = normalize(nRock + vec3(
            (streak - 0.5) * 0.28+0.31*sparkle + (ribs+0.49*sinter-0.74) * 1.11 * steepWall,
            (micro - 0.5) * 0.24 + (wetDryBand - 0.5) * 0.16,
            (fine - 0.5) * 0.22 + (micro - 0.5) * 0.24+0.21*(veins-0.5)
        ) * distAtten);
        float sunVis = 1.0;
        float stepLen = 0.036;
        for (int i = 0; i < 7; i++) {
            vec3 s = p+stepLen*sunDir;
            sunVis = min(sunVis,smoothstep(-0.046,0.22,(s.y+0.021-surfaceHeight(s.xz))/stepLen));
            stepLen *= 2.26;
        }
        float ndl = sat(dot(n, sunDir))*sunVis;
        float rimGlow = pow(1.0 - sat(dot(n, -ray)), 2.6) * rimMask * sunAmt;
        vec3 hVec = normalize(sunDir - ray);
        float wetPatch = smoothstep(0.30, 0.70, wetDryBand * 0.6 + mTex * 0.4);
        float wetSheen = sunVis*pow(max(1e-4, sat(dot(n, hVec))), 48.0) * (0.09 + 0.39 * wetPatch) * sunAmt;
        vec3 skyAmb = mix(vec3(0.16, 0.19, 0.26), vec3(0.156,0.161,0.19), sat(n.y * 0.5 + 0.5));
        skyAmb += vec3(0.032,0.027,0.016)*steepWall;
        vec3 sunLit = vec3(1.06,0.687,0.314) * ndl * sunAmt;
        float flow = noise2Z(vec2(p.x*2.34,pzLin*(89.0/PERIOD_Z)),89.0);
        vec3 wetSky = vec3(0.087,0.119,0.172)*sq(sat(n.y))*(0.31+0.64*flow);
        wetSky += vec3(1.05,0.41,0.123)*0.53*pow(sat(dot(reflect(ray,n),sunDir)),21.0);
        wetSky *= smoothstep(0.39,0.74,flow)*(1.0-steepWall)*sat(0.74+0.41*micro);
        vec3 mineral = wetSky+rockAlb*(skyAmb+sunLit)+vec3(1.25,0.94,0.58)*(0.49*wetSheen+rimGlow*0.032);
        float meniscus = smoothstep(-0.006,0.004,waterH-rockH);
        return mix(mineral,margin,meniscus);
    }



    // Translucent wind-rippled turquoise-jade geothermal pools over visible calcified ochre ledges
    float windWave = sin(p.x * 9.5 + pzLin * (8.0 * TAU / PERIOD_Z) - t * 2.0 + mTex * 2.4) * 0.42;
    float ripB = noise2Z(vec2(p.x * 7.5 + 0.28 * sin(t), pzLin * 7.0), 168.0) - 0.5;
    float ripC = noise2Z(vec2(p.x * 20.0 - 0.22 * cos(t), pzLin * 18.0), 432.0) - 0.5;
    float ripFoot = exp(-dist * 0.095);
    float ripScale = 0.014 + 0.097 * ripFoot;
    vec3 wn = normalize(vec3((windWave * 0.32 + ripB * 0.62 + ripC * 0.44 * ripFoot) * ripScale, 1.0, (windWave * 0.34 - ripB * 0.58 + ripC * 0.46 * ripFoot) * ripScale));


    vec3 bent = refract(ray,wn,0.75);
    float lengthWet = min(trace(p,bent,0.002,2.87,false),2.87);
    vec3 floorP = p+bent*lengthWet;
    float folds = fbm3Z(vec2(floorP.x*4.31,floorP.z*4.25),102.0);
    float grit = noise2Z(floorP.xz*41.0,984.0);
    float web = bell(22.3*(folds+0.41*ripB-0.49));
    vec3 rust = mix(vec3(0.071,0.026,0.008),vec3(0.37,0.094,0.023),folds*minAmt);
    vec3 ochre = mix(vec3(0.22,0.066,0.014),vec3(0.622,0.217,0.039),sq(folds));
    vec3 silt = mix(mix(rust,rockAlb,0.21),ochre,0.49*tf.w);
    vec3 floorLit = silt*(0.27+0.78*grit+0.33*web);
    vec3 body = mix(vec3(0.006,0.061,0.079),vec3(0.021,0.238,0.291),turqAmt);
    vec3 attenuation = exp(-lengthWet*vec3(3.71,1.52,1.34));
    vec3 water = mix(body,floorLit,attenuation);
    water *= (0.49+0.39*sunAmt+0.24*folds)*(1.0+0.39*gravel*tf.w);
    vec3 reflectDir = reflect(ray,wn);
    float fresnel = 0.027+0.87*pow(1.0-sat(dot(-ray,wn)),4.31);
    vec3 reflected = overcast(reflectDir,t);
    float slopeSky = reflectDir.x/max(0.24,reflectDir.z);
    if (rigChanged()) { slopeSky = bearing(reflectDir).x; }
    float valley = smoothstep(0.018,0.75,abs(slopeSky));
    float divideY = 0.069+0.121*valley+0.073*(noise2(vec2(8.13*slopeSky,4.9))-0.53);
    float forest = 1.0-smoothstep(divideY-0.057,divideY+0.031,reflectDir.y);
    reflected *= mix(0.19,0.72,smoothstep(0.062,0.41,reflectDir.y));
    reflected = mix(reflected,vec3(0.027,0.029,0.043)*(0.74+0.83*folds),0.82*forest);
    float sparkle = pow(sat(dot(reflectDir,sunDir)),157.0);
    vec3 pool = mix(water,reflected,fresnel)+vec3(0.77,0.521,0.273)*sparkle*sunAmt;
    float meniscus = smoothstep(0.004,0.018,waterH-rockH);
    pool += vec3(0.156,0.092,0.051)*tf.w*pow(sat(dot(reflectDir,sunDir)),32.0);
    return mix(margin,pool,meniscus);
}

vec4 draw(vec2 uv) {
    vec3 eye = station();
    vec3 ray = gaze(uv);
    float t = TAU*fract(time);
    float start = 0.23;
    float reach = 1.0;
    if (rigChanged()) {
        // One dark tone in the sinter and under the water.
        if (abs(eye.x)<50.6 && eye.y<surfaceHeight(eye.xz)) { return vec4(0.013,0.011,0.009,0.0); }
        // A high eye sees farther, and enters the terraces at their top.
        reach += 0.07*max(0.0,eye.y-4.0);
        if (eye.y>2.1 && ray.y<0.0) { start = max(start,(eye.y-2.1)/(-ray.y)); }
        if (abs(eye.x)>50.5) { start = max(start,(abs(eye.x)-50.5)/max(0.00001,-ray.x*sign(eye.x))); }
    }
    float d = trace(eye,ray,start,48.0*reach,true);
    vec3 col = vec3(0.0);
    // What lies behind stands alone past the terraces. It fades in over their far
    // end, and over the sides beyond the springs.
    float open = 1.0;
    float side = 0.0;
    if (d < 48.0*reach) {
        vec3 p = eye+ray*d;
        col = shadeTerrace(p,eye,ray,0.0,t,dawn());
        col = mix(col,vec3(0.47,0.32,0.21),0.34*smoothstep(7.0,41.0,d));
        open = smoothstep(29.0*reach,47.51*reach,d);
        if (rigChanged() && abs(p.x)>26.0) {
            float edge = abs(p.x)+7.0*noise2Z(p.xz*vec2(0.21,0.25),6.0);
            side = leaving()*smoothstep(33.0,46.0,edge);
        }
        if (open<=0.0 && side<=0.0) { return vec4(max(vec3(0.0),col),d); }
    }
    vec3 behind = beyond(eye,ray,t);
    col = mix(mix(col,behind,open),behind,side);
    return vec4(max(vec3(0.0),col),d);
}

void main() { fragColor = draw(v_texCoord); }
