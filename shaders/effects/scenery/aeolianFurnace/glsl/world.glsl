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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float pitch;
uniform float heat;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D solarTex;
uniform sampler2D landTex;
uniform sampler2D thermalTex;
in vec2 v_texCoord;
out vec4 fragColor;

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
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    // The four corners at once. Direct3D copies this into every place that calls it.
    uvec4 h = (uvec4(i.xxxx+ivec4(0,1,0,1))*1597334677u) ^ (uvec4(i.yyyy+ivec4(0,0,1,1))*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    vec4 v = vec4(h ^ (h >> 16u)) * 2.32830643654e-10;
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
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


vec3 camera() {
    float phase = 6.28318530718*fract(time);
    return vec3(2.31*(travel-0.5),1.59+0.49*altitude+0.39*sq(sin(phase)),2.88*(approach-0.5));

}

vec3 lensVector(vec3 lens) {
    vec2 film = lens.xy;
    float phase = 6.28318530718*fract(time);
    film = turn(film,-0.069*cos(phase));
    vec2 yz = turn(vec2(film.y,lens.z),-(0.089+0.021*sin(phase*2.0)));
    vec2 xz = turn(vec2(film.x,yz.y),-(-0.085*cos(phase+0.6)));
    return vec3(xz.x,yz.x,xz.y);
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) {
        vec3 dir = lensVector(vec3(film*rigFov(),0.81));
        return normalize(rigDirection(dir,lensVector(vec3(1.0,0.0,0.0)),lensVector(vec3(0.0,1.0,0.0)),lensVector(vec3(0.0,0.0,1.0))));
    }
    return normalize(lensVector(vec3(film,0.81)));
}


// Signed transverse coordinate along a swept vane, normalized by its chord.
float chord(vec2 p, float phase) {
    float r = length(p);
    vec2 v = p/max(0.0001,r);
    vec2 a = vec2(v.x*v.x-v.y*v.y,2.0*v.x*v.y);
    vec2 lobes = vec2(a.x*a.x-a.y*a.y,2.0*a.x*a.y);
    vec2 curve = turn(lobes,-4.0*(phase+0.52*r-0.12));
    float width = (0.15+0.079*pitch)*(0.19+sin(3.14159*r))*smoothstep(0.0,0.19,1.0-r);
    return (1.0-curve.x)*sq(r)/max(0.000001,sq(width));

}

vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = vec3(1.0)/(ray+vec3(1e-8));
    for (int g = 0; g < 13; g++) {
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
            if (i == int(lo.w)) {
                vec3 z = o/extent.x;
                float bend = 0.08+0.14*pitch;
                float b0 = dot(z,d);
                float disc = sq(b0)-dot(z,z)+0.0058;
                if (disc >= 0.0) {
                    float tHub = (-b0-sqrt(disc))*extent.x;
                    if (tHub<=0.0) { tHub = (-b0+sqrt(disc))*extent.x; }
                    if (tHub > 0.0 && tHub < best.x) { best = vec3(tHub,float(i),2.0); }
                }
                // z = bend * radius^2. Pick the root inside the axial slab.
                if (abs(d.z) < 0.0001) { continue; }
                float axisT = -z.z/d.z;
                vec2 sectionXY = z.xy+axisT*d.xy;
                float slope = 2.0*bend*dot(sectionXY,d.xy)-d.z;
                float c0 = bend*dot(sectionXY,sectionXY);
                float det = sq(slope)-4.0*bend*dot(d.xy,d.xy)*c0;
                if (det > 0.0) {
                    float dist = axisT-2.0*c0/(slope-sign(d.z)*sqrt(det)+1e-8);
                    vec2 xy = z.xy+dist*d.xy;
                    float tVane = dist*extent.x;
                    if (tVane > 0.0 && tVane < best.x && dot(xy,xy) < 1.0) {
                        float local = chord(xy,texelFetch(poseTex,ivec2(0,i),0).w);
                        if (local <= 1.0) { best = vec3(tVane,float(i),local); }
                    }
                }
                // The lattice fits in a much narrower box than the swept disc.
                // Skip testing individual braces for rays outside the mast.
                vec3 hub = texelFetch(poseTex,ivec2(0,i),0).xyz;
                vec3 foot = hub+vec3(0.09,0.0,0.38);
                vec3 pad = vec3(extent.x*0.362+0.13,0.37,extent.x*0.34+0.13);
                vec3 a0 = (vec3(foot.x,-0.64,foot.z)-pad-eye)*inv;
                vec3 b1 = (foot+pad-eye)*inv;
                vec3 beginAt = min(a0,b1);
                vec3 endAt = max(a0,b1);
                float tMin = max(0.0,max(beginAt.x,max(beginAt.y,beginAt.z)));
                if (tMin > min(best.x,min(endAt.x,min(endAt.y,endAt.z)))) { break; }
                continue;
            }
            vec3 invLocal = vec3(1.0)/(d+vec3(1e-8));
            vec3 m = -o*invLocal;
            vec3 r = abs(invLocal)*extent;
            vec3 a = m-r;
            vec3 b = m+r;
            float nearT = max(a.x,max(a.y,a.z));
            float farT = min(b.x,min(b.y,b.z));
            if (nearT<0.0 && farT>0.0 && farT<best.x) {
                best = vec3(farT,float(i),farT-nearT);
            }
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3(nearT,float(i),farT-nearT);
            }
        }
    }
    return best;
}
vec3 sun() { return normalize(vec3(0.56,0.085,1.0)); }

float transmission(vec3 p) {
    vec2 xy = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2(255.5,127.5);
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    ivec2 base = ivec2(floor(xy));
    vec2 f = fract(xy);
    vec4 z = vec4(texelFetch(solarTex,base,0).x,texelFetch(solarTex,base+ivec2(1,0),0).x,
                  texelFetch(solarTex,base+ivec2(0,1),0).x,texelFetch(solarTex,base+ivec2(1,1),0).x);
    vec4 amount = smoothstep(vec4(-0.15),vec4(0.36),vec4(p.z)-z+vec4(0.29));
    float light = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    float border = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}


vec4 landSample(vec2 p) {
    // Invert the ground grid analytically, including the curved far span.
    float z = max(0.0, p.y - 16.0);
    float u = p.x / (1.0 + 0.063 * max(0.0, p.y - 9.0));
    float v = min(16.0, p.y) + 2.0 * z / (1.0 + sqrt(1.0 + 1.28 * z));
    float behind = max(0.0,-p.y-3.0);
    float lateral = max(0.0,abs(u)-13.0);
    if (behind>0.0) { v = -3.0-2.0*behind/(1.0+sqrt(1.0+4.16*behind)); }
    if (lateral>0.0) { u = sign(u)*(13.0+2.0*lateral/(1.0+sqrt(1.0+3.84*lateral))); }
    vec2 pixel = vec2(u, v) / 0.076 + vec2(319.5, 61.5);
    vec2 clamped = clamp(pixel, vec2(0.0,-128.0), vec2(638.999, 510.999));
    ivec2 i = ivec2(floor(clamped))+ivec2(0,128);
    vec2 f = fract(clamped);
    vec4 s00 = texelFetch(landTex, i, 0);
    vec4 s10 = texelFetch(landTex, i + ivec2(1, 0), 0);
    vec4 s01 = texelFetch(landTex, i + ivec2(0, 1), 0);
    vec4 s11 = texelFetch(landTex, i + ivec2(1, 1), 0);
    vec4 texVal = mix(mix(s00, s10, f.x), mix(s01, s11, f.x), f.y);

    return texVal;
}

float floorAt(vec2 p) {
    return landSample(p).r;
}

float terrain(vec3 eye, vec3 ray, float limit) {
    float maxNear = min(124.0, limit);
    float d = 0.30;
    float last = 0.0;
    // Let even the minimum step traverse the full grid along a grazing ray.
    for (int k = 0; k < 100; k++) {
        d = min(d, maxNear);
        vec3 p = eye + ray * d;
        if (ray.y > 0.0 && p.y > 3.1) { break; }
        float h = p.y - floorAt(p.xz);
        if (h < 0.0) {
            for (int i = 0; i < 8; i++) {
                float mid = (last + d) * 0.5;
                vec3 pos = eye + ray * mid;
                if (pos.y > floorAt(pos.xz)) { last = mid; } else { d = mid; }
            }
            return d;
        }
        if (d >= maxNear) { break; }
        last = d;
        d += max(0.045 + d * (0.025 + 0.12 * smoothstep(9.0, 20.0, d)), h * 0.33);
    }
    return 180.0;
}
vec3 ashSky(vec3 eye, vec3 ray, float t, vec2 dir) {


    vec2 wind = vec2(cos(t),sin(t))*0.36;
    // Integrate through sheared ash billows. Sample a second column toward
    // the low sun so the exposed edge of each billow sees the bright sky.
    float glare = length(ray-sun());
    vec3 low = vec3(1.75,0.28,0.091);
    vec3 sky = mix(vec3(0.36,0.027,0.035),low,exp(-6.9*abs(dir.y)));
    sky += vec3(5.3,2.42,0.49)*exp(-6.1*glare-6.4*abs(dir.y));
    vec3 cloud = vec3(0.0);
    float through = 1.0;
    float horizonGap = 0.081*max(0.0,dir.x+0.12);
    vec2 projected = dir*vec2(5.1,9.2)+eye.xy*0.018;
    vec2 coord = projected+wind*0.46;
    float broad = fbm(coord*0.78+vec2(19.7));
    float rimLight = 1.0+2.7*exp(-4.3*glare);
    float cell = fbm(coord*3.4+vec2(broad));
    float turbulence = fbm(projected*9.1+vec2(broad+cell));
    float filament = noise2(projected*26.0+vec2(4.9*turbulence))-0.5;
    for (int layer = resolution.x<0.0 ? 1 : 0; layer < 6; layer++) {
        if (through < 0.009) { break; }
        float f = float(layer)*0.2;
        vec2 uvw = coord*(1.0+0.19*f)+vec2(0.56*f,0.29*f)+wind*f;
        uvw += vec2(0.48*broad,0.41*cell+0.16*turbulence);
        float shape = noise2(uvw)+0.52*noise2(uvw*2.4);
        float edge = abs(noise2(uvw*6.3+wind*1.4)-0.5);
        float body = 0.35*shape+0.44*broad+0.32*cell-0.29*edge+0.31*(turbulence-0.5)+0.084*filament;
        float density = smoothstep(0.4,0.7,body+0.07*dir.y)*smoothstep(horizonGap,horizonGap+0.116,dir.y+0.047*cell);
        float shadow = noise2(uvw+vec2(0.13,-0.16))+0.52*noise2(uvw*2.4+vec2(0.31,-0.38));
        float exposed = sat(0.12+shape-shadow);
        float trans = exp(-1.7*density);
        vec3 scatterLight = vec3(0.055,0.022,0.033)*(0.59+body*0.58);
        scatterLight += vec3(0.67,0.061,0.028)*rimLight*(exposed+0.48*exp(-4.0*density));
        cloud += through*(1.0-trans)*scatterLight;
        through *= trans;
    }
    sky = sky*through+cloud;
    return sky;
}

// The sky over the caldera in the direction dir of a flat chart. deck is the place on
// the ash overhead, cap its share.
vec3 calderaChart(vec3 eye, vec3 ray, float t, vec2 dir, vec2 lateral, vec2 forward, float seam, vec2 deck, float cap, bool overhead) {
    vec3 low = vec3(1.75,0.28,0.091);
    vec3 roof = vec3(0.0);
    vec3 sky = vec3(0.0);
    float shiftX = sign(dir.x)*15.39676;
    // The ash is asked overhead, ahead, and once more across the seam at the back, by
    // one call. Direct3D would write out a loop whose length it knows.
    for (int i = resolution.x<0.0 ? 1 : 0; i<3; i++) {
        vec2 at = dir;
        if (i==0) {
            if (!overhead) { continue; }
            at = deck;
        } else if (i==2) {
            if (seam<=0.0) { break; }
            at = dir-vec2(shiftX,0.0);
        }
        vec3 ash = ashSky(eye,ray,t,at);
        if (i==0) {
            if (cap>=1.0) { return ash; }
            roof = ash;
        } else if (i==1) { sky = ash; }
        else { sky = mix(sky,ash,seam); }
    }
    if (dir.y > 0.09) { return mix(sky,roof,cap); }
    for (int k = resolution.x<0.0 ? 1 : 0; k < 4; k++) {
        float f = float(k);
        float farZ = 141.0-27.0*f;
        vec2 a = (vec2(dot(lateral,eye.xz),eye.y)+dir*(farZ-dot(forward,eye.xz)))/farZ;
        float x = a.x*(4.1-f*0.44)+61.71*f;
        float otherX = x;
        if (seam > 0.0) { otherX -= shiftX*(farZ-dot(forward,eye.xz))/farZ*(4.1-f*0.44); }
        // Match the height field across the rear meridian before testing
        // visibility. Parallax shifts each of the crags independently.
        // Rounds 0 and 1 give the height, 2 and 3 the stone.
        float peak = 0.0;
        float crag = 0.0;
        float below = 0.0;
        for (int i = resolution.x<0.0 ? 1 : 0; i<4; i++) {
            bool other = i==1 || i==3;
            if (other && seam<=0.0) { continue; }
            float at = x;
            if (other) { at = otherX; }
            vec2 place = vec2(at,8.23+f);
            if (i>1) {
                float h = (0.054+0.68*sq(peak))*(1.0-0.205*f)*(0.072);
                below = h-a.y;
                if (below <= 0.0) { break; }
                place = vec2(18.0*at,9.0*below+32.0*peak);
            }
            float value = fbm(place);
            if (i==0) { peak = value; }
            if (i==1) { peak = mix(peak,value,seam); }
            if (i==2) { crag = value; }
            if (i==3) { crag = mix(crag,value,seam); }
        }
        if (below > 0.0) {
            float stone = (0.23+1.01*crag)*exp(-below*4.13);
            sky = mix(vec3(0.11,0.024,0.033)*stone,low,0.014+(3.0-f)*0.061);
        }
    }
    return mix(sky,roof,cap);
}

float rigBlend() {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float shift = 0.2*length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

vec3 horizon(vec3 eye, vec3 ray, float t) {
    vec2 forward = vec2(0.0,1.0);
    vec2 lateral = vec2(1.0,0.0);
    vec2 dir = ray.xy/max(0.12,ray.z);
    vec2 deck = vec2(0.0);
    float seam = 0.0;
    float cap = 0.0;
    bool overhead = false;
    if (rigChanged()) {
        float bearing = atan(ray.x,ray.z+0.000001);
        cap = rigBlend()*smoothstep(0.58,0.79,ray.y);
        // Project onto the underside of the overhead ash deck as the lens
        // tilts up. A cylindrical chart pinches every azimuth at the zenith.
        overhead = ray.y>0.58;
        if (overhead) { deck = vec2(ray.x,-ray.z)*vec2(1.86,1.04)/ray.y+vec2(0.0,2.28); }
        if (abs(bearing)>=0.94 || ray.z<=0.12 || overhead) {
            // Continue the perspective chart with its tangent. The far ridges
            // keep parallax as the view sweeps past either shoulder.
            float horiz = max(0.00001,length(ray.xz));
            float arc = max(0.0,abs(bearing)-0.94);
            float sx = sign(bearing)*(1.36923448+2.87480306*arc);
            float sy = ray.y/max(0.12,horiz*0.589788);
            float w = smoothstep(0.94,1.8,abs(bearing));
            if (abs(bearing)>=0.94) { dir = vec2(sx,sy); }
            float spin = w*bearing;
            forward = vec2(sin(spin),cos(spin));
            lateral = vec2(forward.y,-forward.x);
            seam = 0.5*smoothstep(2.71,3.14159265,abs(bearing));
        }
    }
    return calderaChart(eye,ray,t,dir,lateral,forward,seam,deck,cap,overhead);
}

vec3 magmaColor(float heatLevel) {
    float x = clamp(heatLevel, 0.0, 1.45);
    vec3 c0 = vec3(0.16, 0.008, 0.002);
    vec3 c1 = vec3(1.38, 0.11, 0.008);
    vec3 c2 = vec3(3.15, 0.58, 0.032);
    vec3 c3 = vec3(5.20, 1.95, 0.34);
    vec3 col = mix(c0, c1, smoothstep(0.02, 0.36, x));
    col = mix(col, c2, smoothstep(0.34, 0.80, x));
    col = mix(col, c3, smoothstep(0.78, 1.32, x));
    return col;
}

vec4 thermal(vec2 p) {
    vec2 uv = clamp(p/0.192+vec2(127.5,19.5),vec2(0.0,-48.0),vec2(254.999,222.999));
    ivec2 at = ivec2(floor(uv))+ivec2(0,48);
    vec2 f = fract(uv);
    return mix(mix(texelFetch(thermalTex,at,0),texelFetch(thermalTex,at+ivec2(1,0),0),f.x),
               mix(texelFetch(thermalTex,at+ivec2(0,1),0),texelFetch(thermalTex,at+ivec2(1,1),0),f.x),f.y);
}

vec3 ground(vec3 p, vec3 ray, float t, float sunlit, vec3 eye) {
    vec4 center = landSample(p.xz);
    float dist = length(p - eye);

    // Deterministic pixel footprint for alias-free rock micro-relief and grazing lava braids.
    float baseFoot = dist * 1.24 / max(1.0, min(resolution.y, 1.24 * resolution.x));
    float e = clamp(max(0.088, baseFoot * 1.1), 0.088, 0.65);
    vec2 off = vec2(e, 0.0);
    vec4 sL = landSample(p.xz - off);
    vec4 sR = landSample(p.xz + off);
    vec4 sD = landSample(p.xz - off.yx);
    vec4 sU = landSample(p.xz + off.yx);
    vec3 macroN = normalize(vec3(sL.r - sR.r, 2.0 * e, sD.r - sU.r));

    float grazing = max(0.18, abs(dot(macroN, -ray)));
    float foot = clamp(baseFoot / grazing, 0.005, 1.6);
    float hiFreqFade = 1.0 - smoothstep(0.008,0.024,foot);
    float midFreqFade = 1.0 - smoothstep(0.018,0.061,foot);

    // Fine fractured basalt micro-relief and ropy pahoehoe normal perturbation (distance-filtered).
    float vein = fbm(p.xz * 1.35 + vec2(9.63, -2.41));
    float fineA = noise2(p.xz * 7.8 + vec2(vein * 1.4));
    // Cross the rock bedding with an oblique fracture plane, including steep faces.
    vec2 cleavage = vec2(dot(p,vec3(0.91,-0.83,0.42)),dot(p,vec3(-0.36,0.59,0.93)));
    float fineB = noise2(cleavage*29.5+vec2(fineA*1.8));
    float shard = noise2(vec2(0.76*p.z-0.52*p.x+0.34*p.y,p.y+0.42*p.x)*66.0);
    float scoria = (shard-0.5)*(1.0-smoothstep(0.006,0.022,foot));
    vec2 foldUV = vec2(p.x*3.4-p.z*2.71+p.y, p.z*3.33+p.y*5.8)+vec2(1.61*fineA,2.16*fineB-0.9*vein);
    float ridged = abs(2.0*noise2(foldUV*3.7+vec2(fineA*0.66))-1.0);
    float splits = abs(noise2(foldUV*1.93+vec2(vein*1.24))-0.52);
    float cracks = (1.0-smoothstep(0.01,0.069,splits))*hiFreqFade;
    float microH = (fineA - 0.5) * 0.65 * midFreqFade + (fineB - 0.5) * 0.35 * hiFreqFade;
    float fineAx = noise2((p.xz + vec2(0.055, 0.0)) * 7.8 + vec2(vein * 1.4));
    float fineAz = noise2((p.xz + vec2(0.0, 0.055)) * 7.8 + vec2(vein * 1.4));
    vec3 microTilt = vec3((fineA - fineAx), 0.0, (fineA - fineAz)) * (2.6 * midFreqFade);
    vec3 rockN = normalize(macroN + microTilt * (0.45 + 0.75 * center.b));

    // Local lava-radiosity gradient: rock faces sloping toward molten channels catch directional fire bounce.
    vec4 spill = thermal(p.xz);
    // Blend to the local stencil before leaving the heat atlas, including
    // lateral edges seen by wide lenses. No clamped rows reach the far basin.
    float coverage = (1.0-smoothstep(20.0,24.0,abs(p.x)))*(1.0-smoothstep(32.0,38.0,p.z))*(1.0-smoothstep(8.0,12.0,-p.z));
    vec2 toLava = mix(vec2(sR.g-sL.g,sU.g-sD.g),spill.zw*3.0,coverage);
    float localFlux = (sL.g+sR.g+sD.g+sU.g)*0.25;
    float nearLava = sat(mix(localFlux,spill.g,0.61*coverage)+0.15*center.g);
    float facingLava = sat(0.24 + 1.65 * dot(rockN.xz, toLava) / (length(toLava) + 0.14));

    // Matte charcoal-obsidian volcanic basalt shading with crevice AO and dusty bevel rims.
    float bevel = sat(1.0 - macroN.y) * 0.65 + smoothstep(0.55, 0.92, center.b) * 0.35;
    float creviceAO = mix(0.26, 1.0, smoothstep(0.08, 0.78, center.b));
    vec3 darkBasalt = vec3(0.011, 0.010, 0.014);
    vec3 ashBasalt = vec3(0.056, 0.047, 0.051);
    vec3 basaltAlbedo = mix(darkBasalt, ashBasalt, sat(0.42 * vein + 0.48 * bevel + 0.24 * microH));

    vec3 sunDir = sun();
    float ndl = sat(dot(rockN, sunDir));
    float skyFill = 0.25 + 0.75 * sat(rockN.y * 0.6 + 0.4);
    vec3 halfV = normalize(sunDir - ray);
    float sheen = pow(sat(dot(rockN, halfV)), 14.0) * (0.14 + 0.20 * center.b) * midFreqFade;
    float rim = pow(1.0 - sat(dot(rockN, -ray)), 3.2) * (0.35 + 0.65 * sat(sunDir.z));

    // Basalt radiance: brooding sky ambient, low fiery sun graze, and strong directional lava bounce.
    vec3 rockCol = basaltAlbedo * creviceAO * (
        vec3(0.32, 0.17, 0.16) * skyFill +
        vec3(2.35, 0.68, 0.22) * sunlit * ndl * 0.92
    );
    rockCol += vec3(0.76, 0.39, 0.28) * sunlit * sheen * creviceAO;
    rockCol += vec3(0.26, 0.092, 0.058) * rim * (0.25 + 0.75 * sunlit) * creviceAO * (0.35 + 0.65 * bevel);
    rockCol += vec3(0.63, 0.119, 0.024) * nearLava * facingLava * (0.38 + 0.85 * heat) * (0.42 + 0.58 * bevel);

    float chips = sat(0.82*ridged+0.78*fineB+0.59*scoria-0.23);
    rockCol *= (1.0-0.74*cracks)*(1.0+(1.65*chips-0.76)*hiFreqFade);
    rockCol += vec3(0.21,0.178,0.182)*pow(chips,4.0)*hiFreqFade*skyFill*creviceAO;

    // Loop-exact periodic downhill advection for flowing lava rivers and terrace cascades.
    float cyc0 = fract(time * 2.0);
    float cyc1 = fract(time * 2.0 + 0.5);
    float w0 = 0.5 - 0.5 * cos(6.28318530718 * cyc0);
    float w1 = 1.0 - w0;
    float flowSpeed = 1.35 + 1.45 * center.a;
    vec2 streamUV = vec2(p.x * 1.15 - p.z * 0.24 + 0.42 * vein, p.z * 0.68 + p.x * 0.26);
    float f0 = fbm(streamUV * 2.2 - vec2(0.0, cyc0 * flowSpeed));
    float f1 = fbm(streamUV * 2.2 - vec2(0.0, cyc1 * flowSpeed));
    float advFlow = f0 * w0 + f1 * w1;

    // Stretched incandescent cascade ribbons & dark floating slag plates inside active channels.
    float streak0 = noise2(vec2(streamUV.x * 6.8 + 2.4 * advFlow, streamUV.y * 2.4 - cyc0 * flowSpeed * 1.7));
    float streak1 = noise2(vec2(streamUV.x * 6.8 + 2.4 * advFlow, streamUV.y * 2.4 - cyc1 * flowSpeed * 1.7));
    float streak = streak0 * w0 + streak1 * w1;
    float quenched = advFlow + 0.21 * (fineB - 0.5) * hiFreqFade + 0.21 * (streak - 0.5) * midFreqFade + 0.14 * scoria;
    float slagCrust = smoothstep(0.47,0.61,quenched)*(1.0-0.14*center.a);
    float hotRibbon = sat((0.46 + 0.62 * streak * midFreqFade + 0.34 * center.a) * (1.0 - 0.91 * slagCrust));

    // Distance-filtered lava mask preserves rich distant glow without harsh pixel fireflies.
    float filteredMask = mix(center.g, 0.25 * (sL.g + sR.g + sD.g + sU.g), sat(foot * 0.9));
    float pulse = 0.86 + 0.14 * cos(t * 2.0 - 0.85 * p.z + 3.6 * vein);
    float heatDrive = (0.48 + 0.76 * heat) * pulse;
    float meltLevel = filteredMask * (0.16 + 1.26 * hotRibbon) * heatDrive;
    // Slight intensity softening at grazing distance to keep horizon braids smooth and legible.
    meltLevel *= mix(1.0, 0.78, smoothstep(26.0, 88.0, dist));

    vec3 lavaCol = magmaColor(meltLevel) * smoothstep(0.04, 0.26, filteredMask);
    // Keep thin cooled slag islands dark inside the river, blending seamlessly onto matte basalt banks.
    float moltenCover = smoothstep(0.14, 0.62, filteredMask * (1.0 - 0.52 * slagCrust));
    vec3 color = mix(rockCol, rockCol * 0.25 + lavaCol, moltenCover);
    // Add hot crack glow inside deep rock fissures even where moltenCover is narrow.
    color += magmaColor(filteredMask * 1.05 * heatDrive) * filteredMask * (1.0 - moltenCover) * 0.72;
    float raft = slagCrust*smoothstep(0.27,0.69,filteredMask)*midFreqFade;
    color = mix(color,rockCol*0.43+vec3(0.039,0.008,0.008),raft);
    return color;
}

vec3 objectLight(vec3 p, vec3 ray, vec3 hit, float t, float sunlit) {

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
    vec3 normal = u.xyz*sign(q.x);
    if (edge.y < edge.x) { normal = v.xyz*sign(q.y); }
    if (edge.z < min(edge.x,edge.y)) { normal = w.xyz*sign(q.z); }


    vec3 ember = vec3(2.35,0.39,0.066);
    if (key < 0.0) {
        float scale = noise2(q.xy*31.0);
        float pits = noise2(q.zy*vec2(117.0,32.0));
        float bevel = sat(abs(st.x)*abs(st.z));
        float corner = smoothstep(0.74,0.99,bevel);
        float ring = smoothstep(0.38,0.469,abs(fract(q.y*3.9)-0.5));
        float sunSide = sat(normal.x+0.3*corner);
        float reflected = 0.5*sat(-normal.y)+0.15*exp(-0.41*p.y)+0.35*sunSide;
        float steel = 0.38*corner+reflected*(0.77+0.49*pits+0.26*ring);
        return vec3(0.011,0.009,0.014)+ember*(0.012+steel*(0.27+0.73*heat))*(0.12+sq(scale));

    }
    float r = length(st.xy);
    if (hit.z > 1.5) {
        normal = normalize(rel);
        float flange = smoothstep(0.22,0.24,abs(dot(normal,w.xyz)));
        float pin = smoothstep(0.93,0.95,abs(dot(normal,w.xyz)));
        float collar = abs(r-0.051);
        float glint = pow(sat(dot(reflect(ray,normal),sun())),17.0);
        return vec3(0.048,0.022,0.017)*(0.5+flange)+ember*(0.136*sat(-normal.y)+0.83*glint+0.048*exp(-398.0*collar)+0.04*pin);

    }
    vec2 plate = turn(st.xy,-key);
    float patina = fbm(plate*6.3);
    float hammer = noise2(plate*112.0);
    float lap = smoothstep(0.41,0.49,abs(fract(17.0*r)-0.5));
    float rim = smoothstep(0.67,1.0,hit.z);
    float bend = 0.16+0.28*pitch;
    normal = normalize(-w.xyz+(u.xyz*st.x+v.xyz*st.y)*bend+0.32*hit.z*normalize(rel));
    // A pressed rib turns the sky reflection across the span.
    vec2 across = vec2(-st.y,st.x)/max(0.01,r);
    vec2 basis = vec2(plate.x*plate.x-plate.y*plate.y,2.0*plate.x*plate.y)/max(0.0001,r*r);
    vec2 sweep = turn(vec2(basis.x*basis.x-basis.y*basis.y,2.0*basis.x*basis.y),-4.0*(0.52*r-0.12));
    float twist = 0.25*sweep.y+0.78*(pitch-0.5)+0.48*(r-0.5);
    normal = normalize(normal+(across.x*u.xyz+across.y*v.xyz)*twist);
    vec3 spec = reflect(ray,normal);
    float glaze = pow(sat(dot(spec,normalize(vec3(-0.38,-0.4,-0.93)))),8.0);
    vec3 metal = mix(vec3(0.008,0.006,0.011),vec3(0.39,0.126,0.052),sq(patina));
    float fire = (0.04+4.3*glaze+0.64*sat(-normal.y))*(0.57+0.56*hammer);
    return metal*(0.49+hammer+fire)*(1.0-0.64*lap)+ember*heat*(fire*sq(patina)+0.076*rim);

}

vec3 mist(vec3 eye, vec3 ray, vec3 col, float depth, float t, float offset) {
    vec2 wind = vec2(cos(t),sin(t));
    float light = exp(-3.6*length(ray-sun()));
    vec3 air = vec3(0.28,0.104,0.089)+vec3(1.79,0.52,0.13)*light;
    float distanceFog = 1.0-exp(-min(depth,49.0)*0.009*(0.21+veil));
    vec3 result = mix(col,air,distanceFog*exp(-4.1*max(0.0,ray.y)));
    // Project the steam along the same channel as the ground. Limit to the visible path.
    float span = min(depth,27.0);
    float steam = 0.0;
    for (int k = 0; k < 9; k++) {
        vec3 q = eye+ray*(span*(float(k)+0.46+0.059*offset)/9.0);
        if (q.y > 5.2 && ray.y > 0.0) { break; }
        float gust = noise2(q.xy*0.84+vec2(0.32*q.z)+wind);
        vec2 foot = q.xz+vec2(-0.79,0.19)*q.y+wind*0.49+vec2(1.15*gust);
        vec4 vent = thermal(foot);
        float up = max(0.0,q.y-vent.x);
        float swirl = noise2(q.xy*1.41+vec2(0.42*q.z)+wind+vec2(1.3*gust));
        float billow = noise2(foot*0.53+vec2(0.32*up)+wind*0.44);
        float density = smoothstep(0.39,0.79,0.62*billow+0.38*swirl)*exp(-1.21*up);
        float hot = smoothstep(0.04,0.41,vent.g)*(1.0-smoothstep(20.0,24.0,abs(foot.x)))*(1.0-smoothstep(8.0,12.0,-foot.y));
        steam += density*hot;
    }
    return mix(result,vec3(0.62,0.43,0.48)+air*0.43,1.0-exp(-steam*veil*0.060*span));
}

vec4 draw(vec2 uv) {
    float t = 6.28318530718*fract(time);
    vec3 eye = camera();
    if (rigChanged()) {
        eye = rigOrigin(eye,lensVector(vec3(1.0,0.0,0.0)),lensVector(vec3(0.0,1.0,0.0)),lensVector(vec3(0.0,0.0,1.0)),4.2);
        if (eye.y<floorAt(eye.xz)) { return vec4(0.001,0.0003,0.0001,0.0); }
    }
    vec3 ray = viewRay(uv);
    vec3 hit = trace(eye,ray,180.0);
    float landT = terrain(eye,ray,hit.x);
    float depth = min(hit.x,landT);
    vec3 p = eye+ray*depth;
    vec3 color = vec3(0.0);
    if (landT < hit.x) {
        color = ground(p,ray,t,transmission(p),eye);
    } else if (hit.y >= 0.0) {
        color = objectLight(p,ray,hit,t,transmission(p));
    } else {
        color = horizon(eye,ray,t);
    }
    float dither = fract(52.9829189*fract(dot(floor(uv*resolution),vec2(0.06711056,0.00583715))));
    return vec4(mist(eye,ray,color,depth,t,dither),depth);
}

void main() { fragColor = draw(v_texCoord); }
