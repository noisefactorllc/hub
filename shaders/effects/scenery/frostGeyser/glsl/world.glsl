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
uniform float sunrise;
uniform float eruption;
uniform float wind;
uniform float steam;
uniform float frost;
uniform float clarity;
uniform float ripples;
uniform float flurries;
uniform float focus;
uniform sampler2D basinTex;
uniform sampler2D peaksTex;
uniform sampler2D cornersTex;
uniform sampler2D blockTex;
uniform sampler2D mistTex;
in vec2 v_texCoord;
out vec4 fragColor;

ivec2 cellIndex(vec2 p) {
    return ivec2(int(p.x),int(p.y));
}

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
    return mix(mix(hashCell(cellIndex(i)),hashCell(cellIndex(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(cellIndex(i+vec2(0.0,1.0))),hashCell(cellIndex(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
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

float tau() { return 6.28318530718*fract(time); }
float bell(float a) { return exp(-a*a); }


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

vec3 authoredEye() {
    float t = tau();
    return vec3(3.16*(travel-0.5)+0.34*sin(2.0*t),1.285+0.721*altitude,1.49*(approach-0.5)+0.066);
}
vec3 vistaShift() {
    return rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),9.0);
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float yaw = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.5*length(vistaShift())+1.93*max(yaw,roll)+abs(rigFov()-1.0));
}

// Keep the central orbit at the authored focal distance, then ease
// the flight into the far terraces before reaching the edge of the map.
vec3 flight() {
    vec3 anchor = authoredEye();
    vec3 drift = vistaShift();
    float span = length(drift.xz);
    float tail = max(0.0,span-18.0);
    float rangeEnd = 23.0+12.0*smoothstep(0.71,0.986,drift.z/max(0.001,span));
    float reach = span-tail+tail/(1.0+tail/(rangeEnd-18.0));
    vec2 shift = drift.xz*(reach/max(0.000001,span));
    float up = max(0.0,drift.y);
    float down = min(0.0,drift.y);
    float y = anchor.y+up/sqrt(1.0+up*up/585.0)+down/(1.0-down/(anchor.y-0.62));
    return vec3(anchor.x+shift.x,y,anchor.z+shift.y);
}

vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.67,1.56,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.36);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.023*sin(t)-0.008*sin(t*3.0));
    vec2 yz = turn(vec2(p.y,0.974-0.19*tall),0.097+0.113*altitude+0.021*cos(2.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),0.193*(travel-0.5)+0.044*sin(t)-0.261*tall);
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}



// Keep the original fractional coordinates for interpolation. Offset the row
// only in integer texture space so the new ground cannot round the old grid.
vec2 terrainUV(vec2 p) {
    float x = p.x-(5.0/6.0)*(min(p.x+9.152,0.0)+max(p.x-10.816,0.0));
    float z = p.y-(4.6/5.6)*max(p.y-13.312,0.0);
    if (p.y < -4.992) { z = -4.992+(p.y+4.992)/7.2; }
    return clamp(vec2(x,z)/0.026+vec2(608.0,64.0),vec2(0.0,-512.0),vec2(1278.999,1022.999));
}

float terrainMargin(vec2 p) {
    return min(min(p.x+48.8,50.45-p.x),min(p.y+76.65,78.0-p.y));
}

vec4 field(vec2 p) {
    vec2 q = terrainUV(p);
    ivec2 b = ivec2(floor(q))+ivec2(0,512);
    vec2 f = fract(q);
    vec4 lo = mix(texelFetch(basinTex,b,0),texelFetch(basinTex,b+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(basinTex,b+ivec2(0,1),0),texelFetch(basinTex,b+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

float surfaceHeight(vec2 p) {
    vec2 t = terrainUV(p);
    vec4 h = texelFetch(cornersTex,ivec2(floor(t))+ivec2(0,512),0);
    vec2 f = fract(t);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

// Use the upper envelope for air and the bare mineral floor for refracted rays.
float trace(vec3 eye, vec3 rd, float start, float maxD, bool liquid) {
    float d = start;
    if (eye.y > 11.0) {
        if (rd.y >= 0.0 || eye.y+rd.y*maxD > 11.0) { return 160.0; }
        d = max(d,(eye.y-11.0)/(-rd.y));
    }
    float dx = 1.0/max(abs(rd.x),0.000001);
    float dz = 1.0/max(abs(rd.z),0.000001);
    vec2 nearEdge = step(vec2(0.0),rd.xz);
    float invXZ = 1.0/max(0.1,max(abs(rd.x),abs(rd.z)));
    float slope = min(0.0,rd.y)*invXZ;
    bool moved = rigChanged();
    int budget = 384;
    if (moved) { budget = 3072; }
    for (int i = 0; i < budget; i++) {
        vec3 p = eye+rd*d;
        if (d > maxD || (p.y > 11.0 && rd.y >= 0.0) || terrainMargin(p.xz) < 0.0) { break; }
        vec2 texel = terrainUV(p.xz);
        // At an exact boundary, a reversed ray travels into the preceding
        // cell. Use its spacing and peak envelope, including at grid seams.
        vec2 back = vec2(0.0);
        if (moved) { back = (vec2(1.0)-nearEdge)*step(fract(texel),vec2(0.0))*step(vec2(1.0,-511.0),floor(texel)); }
        ivec2 vtx = ivec2(floor(texel)-back)+ivec2(0,512);
        ivec2 cell = vtx/ivec2(8);
        float high = 0.0;
        if (liquid) {
            vec4 cap = texelFetch(peaksTex,cell,0);
            float advance = 0.0;
            if (p.y+0.832*slope > cap.w) { advance = 0.832; }
            else if (p.y+0.416*slope > cap.z) { advance = 0.416; }
            else if (p.y+0.208*slope > cap.y) { advance = 0.208; }
            if (advance > 0.0) {
                d += advance*invXZ;
                continue;
            }
            high = cap.x;
        } else { high = texelFetch(blockTex,cell,0).y; }
        float mulX = 1.0;
        float mulZ = 1.0;
        if (vtx.x < 256 || vtx.x >= 1024) { mulX = 6.0; }
        if (vtx.y < 384) { mulZ = 7.2; }
        if (vtx.y >= 1088) { mulZ = 5.6; }
        vec2 edgeF = fract((texel-back)*0.125)+back*0.125;
        float skip = 0.208*min(abs(nearEdge.x-edgeF.x)*dx*mulX,abs(nearEdge.y-edgeF.y)*dz*mulZ);
        if (p.y+skip*min(0.0,rd.y) > high) {
            d += skip+0.000008;
            continue;
        }
        vec2 a = fract(texel)+back;
        float span = 0.026*min(abs(nearEdge.x-a.x)*dx*mulX,abs(nearEdge.y-a.y)*dz*mulZ);
        vec2 v = vec2(rd.x/mulX,rd.z/mulZ)/0.026;
        vec4 h = texelFetch(cornersTex,vtx,0);
        if (!liquid) {
            h = vec4(texelFetch(basinTex,vtx,0).x,texelFetch(basinTex,vtx+ivec2(1,0),0).x,
                     texelFetch(basinTex,vtx+ivec2(0,1),0).x,texelFetch(basinTex,vtx+ivec2(1),0).x);
        }
        float twist = h.w-h.z-h.y+h.x;
        vec2 delta = vec2(h.y-h.x,h.z-h.x);
        float c = p.y-h.x-dot(a,delta)-twist*a.x*a.y;
        if (c <= 0.0) { return d; }
        float b = rd.y-dot(v,delta)-twist*(v.x*a.y+v.y*a.x);
        float discr = b*b+4.0*twist*v.x*v.y*c;
        if (discr >= 0.0) {
            float denom = sqrt(discr)-b;
            if (denom*span >= 2.0*c) {
                float hitD = d+2.0*c/max(0.0000001,denom);
                if (moved && (hitD>maxD || terrainMargin(eye.xz+rd.xz*hitD)<0.0)) { break; }
                return hitD;
            }
        }
        d += span+0.000008;
    }
    return 160.0;
}

vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 eye = flight();
    vec2 ledge = vec2(0.32,0.0);
    float height = surfaceHeight(eye.xz);
    float north = surfaceHeight(eye.xz+ledge.yx);
    float south = surfaceHeight(eye.xz-ledge.yx);
    float east = surfaceHeight(eye.xz+ledge);
    float west = surfaceHeight(eye.xz-ledge);
    float foot = max(height,max(max(north,south),max(east,west))-0.21);
    float clearance = max(0.0,foot+0.65-eye.y);
    return vec3(eye.x,eye.y+clearance*vistaMotion(),eye.z);
}

vec3 sunDir() { return normalize(vec3(-0.566,0.019+0.071*sunrise,1.0)); }

vec3 sky(vec3 d, float t) {
    vec3 sun = sunDir();
    vec2 p = d.xy/max(0.15,d.z);
    vec2 q = p-sun.xy/sun.z;
    float h = max(0.0,d.y);
    vec2 flow = vec2(cos(t),sin(t));
    float domeBlend = 0.0;
    if (rigChanged()) {
        float front = smoothstep(0.54,0.82,d.z)*(1.0-smoothstep(0.42,0.70,d.y));
        domeBlend = (1.0-front)*vistaMotion();
    }
    if (domeBlend <= 0.0) {
        float radius = length(q);
        vec3 skyHigh = vec3(0.029,0.043,0.113);
        vec3 skyLow = vec3(0.99,0.247,0.349)+vec3(1.44,0.34,0.063)*bell(2.21*q.x);
        vec3 col = mix(skyHigh,skyLow,exp(-12.4*h));
        float scatter = exp(-4.1*radius);
        float night = sat(0.67*smoothstep(-0.62,0.1,p.x)+0.84*smoothstep(0.133,0.29,h));
        for (int i = 0; i < 3; i++) {
            float k = float(i);
            float stretch = 3.9-0.79*k;
            vec2 s = vec2(p.x*stretch,0.89/(h+0.091)+0.26*sq(p.x+0.17));
            s += vec2(13.7*k,8.6*k)+flow*(0.21+0.06*k);
            float curl = noise2(s*vec2(0.93,0.71)+0.19*flow);
            s.y += 0.69*curl;
            float ash = fbm(s*vec2(2.53,4.17)+vec2(0.69*curl));
            float shape = 0.31*curl+0.77*ash+0.12*noise2(s*vec2(3.4,17.71));
            float cover = smoothstep(0.473+0.031*k,0.661,shape);
            float limb = (1.0-smoothstep(0.51,0.79,shape))*smoothstep(0.29,0.44,shape);
            float light = (0.033+0.91*scatter)*(1.06-0.61*night);
            vec3 shade = mix(vec3(0.129,0.063,0.117),vec3(0.044,0.071,0.154),night);
            shade += vec3(1.91,0.243,0.132)*light*(0.71+0.55*ash);
            shade += vec3(5.31,0.94,0.14)*light*limb*exp(-6.19*abs(h-0.083));
            col = mix(col,shade,cover*0.77);
        }
        col += vec3(1.16,0.265,0.114)*exp(-17.9*radius);
        col += vec3(1.98,0.914,0.293)*bell(45.0*radius);
        col += vec3(91.0,74.0,31.0)*(1.0-smoothstep(0.0081,0.0108,radius));
        if (p.y > 0.12) { return col; }
        // Overlapping ridgelines have their own snow apron and sun exposure.
        for (int i = 0; i < 3; i++) {
            float k = float(i);
            float x = p.x*(16.4-1.51*k)+0.003*camera().x*k;
            float peak = fbm(vec2(x,0.621+5.41*k));
            float edge = 0.004+0.051*peak+0.027*bell(21.0*(p.x+0.711))-0.016*k;
            edge -= 0.021*bell(22.0*q.x);
            if (p.y > edge) { continue; }
            float windward = fbm(vec2(x*1.74,0.341+3.27*k))-0.41;
            vec2 coord = vec2(174.31*p.x+186.3*p.y*windward*2.7,77.71*p.y);
            coord.x += 1.81*noise2(p*63.9+vec2(4.0*k));
            float crag = fbm(coord+vec2(0.0,k));
            float snowLine = smoothstep(0.247,0.57,crag-1.51*(edge-p.y)+0.41*windward);
            vec3 snow = mix(vec3(0.036,0.025,0.072),vec3(0.349,0.282,0.592),snowLine);
            snow += vec3(0.92,0.263,0.147)*bell(179.0*(p.y-edge))*sat(0.26-1.4*windward);
            col = snow+vec3(0.72,0.21,0.127)*scatter*(1.0-0.33*k);
        }
        return col;
    }

    vec3 col = vec3(0.0);
    float scatter = 0.0;
    if (domeBlend < 1.0) {
        float radius = length(q);
        vec3 skyHigh = vec3(0.029,0.043,0.113);
        vec3 skyLow = vec3(0.99,0.247,0.349)+vec3(1.44,0.34,0.063)*bell(2.21*q.x);
        col = mix(skyHigh,skyLow,exp(-12.4*h));
        scatter = exp(-4.1*radius);
        float night = sat(0.67*smoothstep(-0.62,0.1,p.x)+0.84*smoothstep(0.133,0.29,h));
        for (int i = 0; i < 3; i++) {
            float k = float(i);
            float stretch = 3.9-0.79*k;
            vec2 s = vec2(p.x*stretch,0.89/(h+0.091)+0.26*sq(p.x+0.17));
            s += vec2(13.7*k,8.6*k)+flow*(0.21+0.06*k);
            float curl = noise2(s*vec2(0.93,0.71)+0.19*flow);
            s.y += 0.69*curl;
            float ash = fbm(s*vec2(2.53,4.17)+vec2(0.69*curl));
            float shape = 0.31*curl+0.77*ash+0.12*noise2(s*vec2(3.4,17.71));
            float cover = smoothstep(0.473+0.031*k,0.661,shape);
            float limb = (1.0-smoothstep(0.51,0.79,shape))*smoothstep(0.29,0.44,shape);
            float light = (0.033+0.91*scatter)*(1.06-0.61*night);
            vec3 shade = mix(vec3(0.129,0.063,0.117),vec3(0.044,0.071,0.154),night);
            shade += vec3(1.91,0.243,0.132)*light*(0.71+0.55*ash);
            shade += vec3(5.31,0.94,0.14)*light*limb*exp(-6.19*abs(h-0.083));
            col = mix(col,shade,cover*0.77);
        }
        col += vec3(1.16,0.265,0.114)*exp(-17.9*radius);
        col += vec3(1.98,0.914,0.293)*bell(45.0*radius);
        col += vec3(91.0,74.0,31.0)*(1.0-smoothstep(0.0081,0.0108,radius));
    }

    float sunGap = length(d-sun);
    float dRadius = sunGap*1.23;
    float sunProj = dot(d.xz,vec2(-0.492574,0.870271));
    float dawn = smoothstep(-0.75,0.30,sunProj);
    float sunBand = exp(-14.5*max(0.0,1.0-sunProj));
    vec3 dHigh = mix(vec3(0.029,0.043,0.113),vec3(0.016,0.025,0.076),smoothstep(0.45,0.98,h));
    vec3 dLow = mix(vec3(0.24,0.13,0.27),vec3(0.99,0.247,0.349),dawn)+vec3(1.44,0.34,0.063)*sunBand;
    vec3 dCol = mix(dHigh,dLow,exp(-12.4*h));
    float dScatter = exp(-5.9*sunGap);
    float dNight = sat(0.67*(1.0-smoothstep(0.42,0.97,sunProj))+0.84*smoothstep(0.133,0.29,h));
    vec2 domeP = d.xz/(h+0.24);
    float horizonFade = smoothstep(-0.04,0.05,d.y);
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        float stretch = 0.96-0.18*k;
        vec2 s = domeP*stretch+vec2(13.7*k,8.6*k)+flow*(0.14+0.04*k);
        float curl = noise2(s*0.93+0.19*flow);
        s += vec2(0.42*curl,0.54*curl);
        float ash = fbm(s*2.85+vec2(0.69*curl));
        float shape = 0.31*curl+0.77*ash+0.12*noise2(s*6.8+vec2(1.7*curl));
        float cover = smoothstep(0.473+0.031*k,0.661,shape)*horizonFade;
        float limb = (1.0-smoothstep(0.51,0.79,shape))*smoothstep(0.29,0.44,shape);
        float light = (0.033+0.91*dScatter)*(1.06-0.61*dNight);
        vec3 shade = mix(vec3(0.129,0.063,0.117),vec3(0.044,0.071,0.154),dNight);
        shade += vec3(1.91,0.243,0.132)*light*(0.71+0.55*ash);
        shade += vec3(5.31,0.94,0.14)*light*limb*exp(-6.19*abs(h-0.083));
        shade += vec3(0.045,0.052,0.102)*dNight*limb*(0.45+0.55*ash)*smoothstep(-0.2,0.5,h);
        dCol = mix(dCol,shade,cover*0.77);
    }
    dCol += vec3(1.16,0.265,0.114)*exp(-17.9*dRadius);
    dCol += vec3(1.98,0.914,0.293)*bell(45.0*dRadius);
    dCol += vec3(91.0,74.0,31.0)*(1.0-smoothstep(0.0081,0.0108,dRadius));
    col = mix(col,dCol,domeBlend);

    if (d.y > 0.14) { return col; }
    vec2 dirH = d.xz/max(0.0001,length(d.xz));
    vec2 tangH = vec2(-dirH.y,dirH.x);
    float elev = clamp(d.y,-0.35,0.14);
    vec3 camPos = camera();
    vec2 camShift = camPos.xz*0.0025;
    float sunRimWeight = 0.22+0.78*smoothstep(-0.35,0.65,sunProj);
    vec3 ridgeHaze = mix(vec3(0.11,0.095,0.18),vec3(0.72,0.21,0.127),smoothstep(-0.5,0.6,sunProj));
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        vec2 ring = dirH*(15.8-1.51*k)+vec2(3.71*k,5.41*k)+camShift*k;
        float dPeak = fbm(ring);
        float ridgeScale = fbm(dirH*3.4+vec2(2.1*k,-1.7*k));
        float dEdge = 0.006+0.052*dPeak+0.024*sq(ridgeScale)-0.016*k;
        dEdge -= 0.021*exp(-180.0*max(0.0,1.0-sunProj));
        float edge = dEdge;
        float aEdge = 0.0;
        float ax = 0.0;
        if (domeBlend < 1.0) {
            ax = p.x*(16.4-1.51*k)+0.003*camPos.x*k;
            float aPeak = fbm(vec2(ax,0.621+5.41*k));
            aEdge = 0.004+0.051*aPeak+0.027*bell(21.0*(p.x+0.711))-0.016*k;
            aEdge -= 0.021*bell(22.0*q.x);
            edge = mix(aEdge*d.z,dEdge,domeBlend);
        }
        if (d.y > edge) { continue; }
        float dWind = fbm(ring*1.74+vec2(0.341,3.27*k))-0.41;
        vec2 dCoord = dirH*(158.0+77.71*elev)+tangH*(145.0*elev*dWind);
        dCoord += vec2(1.81*noise2(dirH*63.9+vec2(4.0*k,elev*42.0)));
        float dCrag = fbm(dCoord+vec2(0.0,k));
        float dSnowLine = smoothstep(0.247,0.57,dCrag-1.51*(dEdge-elev)+0.41*dWind);
        vec3 dSnow = mix(vec3(0.036,0.025,0.072),vec3(0.349,0.282,0.592),dSnowLine);
        dSnow += vec3(0.92,0.263,0.147)*bell(179.0*(d.y-edge))*sat(0.26-1.4*dWind)*sunRimWeight;
        vec3 mtn = dSnow+ridgeHaze*(0.14+dScatter)*(1.0-0.33*k);
        if (domeBlend < 1.0) {
            float aWind = fbm(vec2(ax*1.74,0.341+3.27*k))-0.41;
            vec2 aCoord = vec2(174.31*p.x+186.3*p.y*aWind*2.7,77.71*p.y);
            aCoord.x += 1.81*noise2(p*63.9+vec2(4.0*k));
            float aCrag = fbm(aCoord+vec2(0.0,k));
            float aSnowLine = smoothstep(0.247,0.57,aCrag-1.51*(aEdge-p.y)+0.41*aWind);
            vec3 aSnow = mix(vec3(0.036,0.025,0.072),vec3(0.349,0.282,0.592),aSnowLine);
            aSnow += vec3(0.92,0.263,0.147)*bell(179.0*(p.y-aEdge))*sat(0.26-1.4*aWind);
            vec3 aMtn = aSnow+vec3(0.72,0.21,0.127)*scatter*(1.0-0.33*k);
            mtn = mix(aMtn,mtn,domeBlend);
        }
        col = mtn;
    }
    return col;
}

float surge(float t) {
    return 0.64+(0.317+0.149*sin(2.0*t+0.11))*eruption+0.117*sin(t*7.0)+0.046*cos(t*13.0);
}



vec3 stones(vec3 p, vec3 ray, vec4 prop, float t, float depth) {
    vec2 q = p.xz+vec2(0.396,-0.721)*p.y;
    float e = 0.018+0.003*depth;
    vec2 off = vec2(e,0.0);
    vec2 slopes = vec2(surfaceHeight(p.xz-off)-surfaceHeight(p.xz+off),surfaceHeight(p.xz-off.yx)-surfaceHeight(p.xz+off.yx));
    float grit = noise2(q*279.7);
    float flecks = noise2(q*68.71);
    float folds = fbm(q*9.34);
    float mineral = fbm(q*2.631);
    vec2 lump = vec2(grit+flecks-1.0,folds+0.571*grit-0.81);
    vec3 macroN = normalize(vec3(slopes.x,2.0*e,slopes.y));
    vec3 n = normalize(macroN+vec3(0.36*lump.x,0.47*(flecks-0.46),0.47*lump.y));
    vec3 sun = sunDir();
    float gold = sat(0.69*mineral+0.431*folds+0.27*flecks);
    float salt = smoothstep(0.397,0.573,0.671*folds+0.319*mineral+0.261*bell(3.0*prop.z)+0.086);
    float lava = smoothstep(0.13, 0.711, prop.w);
    if (prop.w > 1.041) {
        lava = 1.0 - smoothstep(0.62, 0.84, n.y + 0.22 * (mineral - 0.5));
    }
    salt *= min(1.0, 1.32 * frost) * (1.0 - lava);

    vec3 bed = mix(vec3(0.28, 0.14, 0.065), vec3(1.42, 0.72, 0.24), sq(gold) * 0.78);
    bed = mix(bed, vec3(1.52, 1.62, 1.82), salt);
    bed = mix(bed, vec3(0.055, 0.052, 0.082), lava);
    float rim = bell(prop.z * 4.21);

    if (prop.w > 1.041) {

        vec2 face = vec2(p.z * 0.85 + 0.14 * p.x, p.y * 0.92 + 0.08 * p.z);
        float s = fbm(face * vec2(1.45, 2.15));
        float horizJoint = 1.0 - smoothstep(0.03, 0.14, abs(fract(p.y * 0.85 + 0.35 * prop.w) - 0.5));
        float colSeam = sat(prop.z);
        float snowCap = smoothstep(0.66, 0.86, n.y + 0.18 * (s - 0.5)) * frost;
        float snowTalus = (1.0 - smoothstep(0.85, 2.95, p.y + 0.75 * s)) * smoothstep(0.32, 0.74, n.y + 0.25 * s) * frost;
        vec3 basaltDark = vec3(0.032, 0.036, 0.056) * (0.48 + 0.72 * s) * (1.0 - 0.62 * colSeam) * (1.0 - 0.32 * horizJoint);
        vec3 cliffSnow = vec3(1.38, 1.54, 1.88);
        bed = mix(basaltDark, cliffSnow, clamp(snowCap + snowTalus * 0.88, 0.0, 1.0));
        n = normalize(n + vec3(0.32 * (s - 0.5) - 0.28 * colSeam, 0.18 * horizJoint, 0.0));
    }
    if (prop.w < -0.061) {

        float h = noise2(p.xz * 61.51 + vec2(0.613 * mineral));
        float flute = 0.5 + 0.5 * sin((p.x * 11.0 + p.z * 7.0) + 4.2 * mineral);
        float wet = 1.0 - smoothstep(0.091, 0.81, prop.z);
        bed = mix(bed, vec3(1.62, 1.48, 1.24) * (0.52 + 0.72 * h + 0.28 * flute), wet * 0.86);
    }
    if (prop.w < 1.04) {
        bed = mix(bed, vec3(1.78, 1.66, 1.42), rim * 0.90);
    }

    if (prop.w < 0.96 && prop.z > -0.143 && prop.z < 0.45) {
        vec2 cell = turn(q * 63.71, 0.671);
        vec2 bump = fract(cell + vec2(1.316 * flecks, 0.891 * folds)) - vec2(0.5);
        float bead = bell(2.91 * length(bump));
        n = normalize(n + 1.85 * rim * bead * vec3(bump.x, 0.381, bump.y));
        bed += vec3(0.42, 0.48, 0.56) * bead * rim;
    }

    if (prop.w >= 0.09 && prop.w <= 1.0) {
        float needle = noise2(q * 118.0 + vec2(4.2 * folds));
        float cap = smoothstep(0.56, 0.88, 0.52 * n.y + 0.36 * folds + 0.42 * needle - 0.08 * prop.w);
        bed = mix(bed, vec3(1.48, 1.72, 2.08), cap * frost);
    }

    float shadow = 1.0;
    float m = 0.047;
    for (int i = 0; i < 8; i++) {
        vec3 v = p + sun * m;
        shadow = min(shadow, smoothstep(-0.061, 0.094, (v.y - surfaceHeight(v.xz) + 0.026) / m));
        m *= 1.961;
    }

    if (prop.w < 1.041 && prop.z > -0.101 && prop.z < 0.62) {
        float band = smoothstep(0.62, 0.86, mineral * 1.08 + 0.14 * folds) * (1.0 - smoothstep(0.18, 0.60, prop.z));
        bed = mix(bed, vec3(1.52, 0.62, 0.09), band * (1.0 - lava) * (1.0 - rim) * 0.72);
    }

    float mineralRim = 1.0-smoothstep(0.17,0.713,abs(prop.z));
    float moved = vistaMotion();
    float fluting = 1.0-moved*smoothstep(0.24,0.82,macroN.y);
    float chimney = 0.5+0.5*cos(56.7*p.x+1.71*sin(p.x*33.7)+0.96*p.z+1.17*folds);
    if (prop.w < -0.1) {
        float ribs = smoothstep(0.24,0.73,chimney);
        n = normalize(n+fluting*vec3(0.39*sin(p.x*56.7+1.71*sin(p.x*33.7)),0.14*grit,-0.09));
        bed *= mix(vec3(1.0),mix(vec3(0.68,0.491,0.264),vec3(1.23,1.16,0.94),ribs),fluting);
    }
    if (prop.w >= 0.0 && prop.w < 1.02) {
        float wet = smoothstep(0.087,0.26,0.19-p.y+0.08*mineral);
        float iron = smoothstep(0.34,0.67,0.66*mineral+0.22*folds+0.18*grit);
        bed = mix(bed,vec3(0.861,0.391,0.097)*(0.37+grit),wet*iron*(1.0-lava)*0.68);
        float crown = sat(0.69*macroN.y+0.63*folds+0.31*grit-0.42);
        bed += vec3(0.74,0.92,1.01)*lava*frost*sq(crown);
    }
    if (prop.w < 1.0) {
        float bloom = smoothstep(0.15,0.74,0.71*mineral+0.51*grit+0.37*flecks);
        float rind = sat(1.0-abs(prop.z)*0.84);
        bed += vec3(0.89,0.85,0.78)*bloom*frost*(0.15+0.69*sq(rind))*(1.0-lava);
    }
    vec3 r = reflect(ray,n);
    float direct = sat(dot(n, sun)) * shadow;
    float wipe = (1.0 - salt) * (1.0 - smoothstep(0.017, 0.103, p.y));
    vec3 amb = vec3(0.24, 0.20, 0.31) * (0.29 + 0.63 * max(0.0,n.y));
    vec3 albedo = bed * (0.55 + 0.27 * folds + 0.44 * grit + 0.18 * flecks);
    vec3 col = (amb + vec3(2.55, 0.86, 0.32) * direct) * albedo;
    float spec = pow(sat(dot(r,sun)),83.0)*shadow*(1.0-0.986*step(1.041,prop.w));
    col += vec3(5.6, 2.45, 0.78) * spec * (0.16 + 0.92 * wipe + 0.28 * lava + 0.19 * grit);
    float fres = pow(1.0 - sat(dot(-ray, n)), 3.2);
    col += vec3(0.32, 0.28, 0.48) * fres * (0.20 + 0.85 * lava + wipe);
    float ice = smoothstep(0.76, 1.08, 0.52 * grit + 0.38 * flecks + 0.32 * folds);
    col += vec3(0.54, 0.60, 0.82) * ice * salt * sat(n.y) * sq(sq(0.72 + 0.30 * grit));
    if (prop.w < -0.1) {
        float filament = noise2(vec2(p.x*42.7,p.y*9.31+0.71*p.z)+vec2(0.071*sin(t),0.74*cos(t)));
        col *= mix(1.0,0.63+0.41*chimney,fluting);
        col += vec3(0.18,0.37,0.43)*mineralRim*sq(filament)*(1.0-chimney)*fluting;
    } else if (prop.w < 1.041) {
        float channel = p.x+0.561*p.z+0.31*sin(p.z*1.47+0.59*folds);
        float wet = bell(channel*1.81)*sat(1.61-7.31*p.y)*(1.0-lava);
        col += vec3(1.23,0.43,0.091)*wet*smoothstep(2.11,4.17,p.z)*(1.0-moved*smoothstep(14.0,26.0,p.z))*(0.37+1.23*grit)*sq(sat(1.16-abs(n.x)));
    }
    if (prop.w > 1.041) {
        float joint = fract(0.71*p.y+0.074*folds+0.37*prop.w);
        float fractured = 1.0-smoothstep(0.014,0.061,abs(joint-0.39));
        float crack = noise2(vec2(3.71*p.z+1.73*p.x,p.y*1.07));
        col *= (0.57+0.86*crack)*(1.0-0.59*fractured);
        col *= 0.39+0.41*sat(n.y)+0.25*grit;
        col += vec3(0.216,0.149,0.094)*sq(sat(-macroN.x))*(0.31+flecks)*fract(prop.w);
        col += vec3(0.74,0.81,0.94)*smoothstep(0.59,0.84,n.y+0.13*folds)*frost;
        col += vec3(0.31,0.34,0.44)*frost*fractured*sq(crack)*smoothstep(0.04,0.31,n.y);
    }
    return col;
}

// The displacement, slope and curvature share the same wave vectors.
// Curvature compresses the footprint of refracted sunlight on the bed.
vec2 ripple(vec2 p, float t) {
    vec2 a = vec2(5.614,15.611);
    vec2 b = vec2(-15.41,20.316);
    vec2 c = vec2(8.16,39.13);
    float u = dot(p,a)-2.0*t;
    float v = dot(p,b)+3.0*t;
    float w = dot(p,c)-5.0*t;
    return (0.00183*cos(u)*a+0.00123*cos(v)*b+0.00077*cos(w)*c)*ripples;
}
vec3 curvature(vec2 p, float t) {
    vec2 a = vec2(5.614,15.611);
    vec2 b = vec2(-15.41,20.316);
    vec2 c = vec2(8.16,39.13);
    vec3 h = -0.00183*sin(dot(p,a)-2.0*t)*vec3(a.x*a.x,a.y*a.y,a.x*a.y);
    h -= 0.00123*sin(dot(p,b)+3.0*t)*vec3(b.x*b.x,b.y*b.y,b.x*b.y);
    h -= 0.00077*sin(dot(p,c)-5.0*t)*vec3(c.x*c.x,c.y*c.y,c.x*c.y);
    return h*ripples;
}
float caustic(vec2 q, float depth, float t) {
    vec2 st = q+sunDir().xz*depth*1.08;
    float spread = depth*0.57;
    vec2 uv = st-spread*ripple(st,t);
    vec3 jac = curvature(uv,t)*spread;
    float area = abs((1.0+jac.x)*(1.0+jac.y)-jac.z*jac.z);
    return min(4.71,1.0/(0.129+area))*exp(-0.34*depth);
}
vec3 thermal(vec3 p, vec3 ray, vec4 prop, float t, float d) {
    vec2 st = p.xz*vec2(3.491,5.93);
    vec2 shift = vec2(0.91*cos(t),0.713*sin(t));
    float k = noise2(st+shift);
    float b = noise2(st*1.71-shift);
    float f = noise2(st*4.93+shift*1.791);
    float a = noise2(st+vec2(3.71*k)+shift*1.361);
    float intensity = 0.018+0.054*ripples;
    vec2 gradient = ripple(p.xz,t);
    vec3 n = normalize(vec3((k+0.71*f-0.837)*intensity-gradient.x,1.0,(a+0.39*b-0.717)*intensity-gradient.y));
    vec3 r = reflect(ray,n);
    vec3 bent = refract(ray,n,0.75);
    float z = min(4.61,trace(p,bent,0.01,4.631,false));
    vec3 floorP = p+bent*z;
    vec4 raw = field(floorP.xz);
    vec2 q = floorP.xz;
    float rock = noise2(q*13.715);
    float cracks = noise2(q*53.107);
    float slope = (raw.x-field(q+vec2(0.056,-0.06)).x)*11.71;
    vec3 sub = mix(vec3(0.639,0.237,0.061),vec3(0.191,0.176,0.086),rock);
    sub *= (0.41+0.891*cracks)*clamp(0.81-slope,0.143,1.31);
    sub *= 0.371+0.711*rock+0.34*noise2(q*131.73);

    float sunlight = caustic(floorP.xz,max(0.0,p.y-floorP.y),t);
    sub *= vec3(1.68,2.06,1.67)*(0.38+1.11*sunlight);

    vec3 shallowPool = vec3(0.004,0.56,0.744) * (0.42 + clarity);
    vec3 deepPool = vec3(0.001,0.23,0.421) * (0.38 + clarity);
    vec3 pool = mix(shallowPool, deepPool, smoothstep(0.45, 2.35, z));
    vec3 color = mix(pool, sub, exp(-z * vec3(1.92,0.79,0.72)));
    color *= exp(-z * 0.34);
    color += vec3(0.002,0.027,0.056);
    float fres = 0.14+0.66 * pow(1.0 - sat(-dot(ray, n)), 3.2);

    vec3 bounced = mix(vec3(0.18, 0.24, 0.44), vec3(4.11,0.841,0.27), bell(4.4*(r.x+0.21)));
    bounced += vec3(1.34,0.53,0.24) * bell(6.0 * length(r.xy - sunDir().xy));
    float wall = smoothstep(0.18, 0.54, r.x);
    bounced *= (1.0 - 0.64 * wall);
    float moved = vistaMotion();
    float sunVisible = 1.0;
    vec3 reflectedRay = r;
    float shore = 160.0;
    if (moved>0.0) {
        // The escarpment, sun and jet share one reflected sight line.
        // Keep the return just above the surface on steep ripples.
        reflectedRay = normalize(vec3(r.x,max(0.006,r.y),r.z));
        // Only the mineral floor can occlude the return through a second pool.
        shore = trace(p,reflectedRay,0.043,52.0,false);
        float cover = 0.0;
        vec3 ledge = vec3(0.0);
        if (shore<52.0) {
            vec3 land = p+shore*reflectedRay;
            vec4 material = field(land.xz);
            if (material.x>=material.y) {
                cover = smoothstep(0.04,0.17,shore)*(1.0-smoothstep(39.0,52.0,shore));
                cover *= smoothstep(0.12,9.21,terrainMargin(land.xz));
                ledge = stones(land,reflectedRay,material,t,d+shore);
                sunVisible -= moved*cover;
            }
        }
        vec3 reflected = ledge;
        if (cover<1.0) {
            vec3 dome = sky(reflectedRay,t);
            reflected = mix(dome/(vec3(1.0)+dome*0.143),ledge,cover);
        }
        bounced = mix(bounced,reflected,moved);
    }
    vec3 vent = vec3(9.071, 0.441, 16.411);
    vec2 jet = p.xy + (vent.z - p.z) * r.xy / max(0.141, r.z) - vent.xy;
    float shine = bell(jet.x * 1.48) * (1.0 - smoothstep(0.1, 1.0, jet.y / ((1.64 + 3.71 * eruption) * surge(t))));
    if (moved>0.0) {
        // Reflect the finite jet axis, including the windward lean.
        vec3 plumeAxis = vec3(0.217*wind,(1.64+3.71*eruption)*surge(t),0.0);
        vec3 transverse = plumeAxis-reflectedRay*dot(plumeAxis,reflectedRay);
        float fraction = sat(dot(p-vent,transverse)/max(0.000001,dot(transverse,transverse)));
        vec3 toJet = vent-p+fraction*plumeAxis;
        float distanceJet = dot(toJet,reflectedRay);
        float reflected = bell(1.48*length(toJet-distanceJet*reflectedRay))*(1.0-smoothstep(0.1,1.0,fraction));
        reflected *= smoothstep(0.0,0.16,distanceJet);
        if (reflected>0.001 && distanceJet>0.05) {
            float obstacle = shore;
            if (distanceJet>52.0 && shore>52.0) {
                obstacle = trace(p,reflectedRay,52.0,distanceJet,false);
            }
            reflected *= smoothstep(-0.11,0.0,obstacle-distanceJet);
        }
        shine = mix(shine,reflected,moved);
    }
    bounced += vec3(1.21,0.82,0.69) * shine;
    float sunGlint = pow(sat(dot(mix(r,reflectedRay,moved), sunDir())), 120.0);
    sunGlint *= sunVisible;
    float flash = mix(1.0,sat(dot(r,sunDir())),moved)*sunVisible*bell((r.x + 0.54) * 5.8) * bell(5.2 * (r.y - 0.14));
    bounced += vec3(0.67,0.24,0.11) * flash;
    float haze = exp(-1.171 * abs(p.x - 9.3)) * bell((p.z - 12.1) * 0.21);
    bounced *= 0.49+0.51*smoothstep(0.71,3.21,-prop.z);
    return mix(color,bounced,fres) + vec3(3.17,0.81,0.219) * sunGlint + vec3(0.62, 0.48, 0.52) * haze;
}


// Ballistic arcs are evaluated at the current loop phase. For each
// stream, invert height to locate nearby drops on both sides of its apex.
vec3 drops(vec3 eye, vec3 ray, float depth, float height, float t) {
    vec3 root = vec3(9.071,0.487,16.411);
    vec3 w = root-eye;
    float along = w.z/rigDivide(ray.z);
    vec2 delta = eye.xy+ray.xy*along-root.xy;
    if (along > depth+2.86 || abs(delta.x) > 3.05 || delta.y < -0.37 || delta.y > 1.27*height+0.62) { return vec3(0.0); }
    vec3 glow = vec3(0.0);
    float px = max(0.0081,along/resolution.y);
    for (int i = 0; i < 27; i++) {
        float k = float(i);
        float u = hashCell(cellIndex(vec2(k,23.0)));
        float seed = hashCell(cellIndex(vec2(k,133.0)));
        float angle = k*2.39996+0.18*sin(t*2.0+k);
        vec2 axis = vec2(cos(angle),sin(angle));
        float h = height*(0.16+0.97*sq(u));
        float spread = (0.52+0.8*seed)*(1.51-0.51*u);
        vec2 reach = spread*axis+vec2(0.61*wind,0.12);
        float y = delta.y+0.49*reach.y*ray.y/rigDivide(ray.z);
        float edge = 1.0-y/max(0.12,h);
        if (edge < -0.119 || edge > 1.18) { continue; }
        float f = 2.0*fract(time)+seed;
        for (int j = 0; j < 2; j++) {
            float v = 0.5+(float(j)-0.5)*sqrt(max(0.0,edge));
            float index = round((v-f)*57.0);
            float a = f+index/57.0;
            if (a < 0.0 || a > 1.0) { continue; }
            float id = index-57.0*floor(index/57.0);
            vec2 r = vec2(hashCell(cellIndex(vec2(id,k))),hashCell(cellIndex(vec2(k,id+75.0))))-vec2(0.5);
            vec2 horizontal = reach*a+vec2(0.086*wind*a*a,0.0)+r*(0.053+0.39*a);
            vec3 center = w+vec3(horizontal.x,4.0*h*a*(1.0-a),horizontal.y);
            float d = dot(ray,center);
            if (d > depth) { continue; }
            vec3 perp = center-d*ray;
            float radius = 0.007+0.008*(r.x+0.5);
            float weight = exp(-dot(perp,perp)/(sq(radius)+0.44*sq(px)));
            weight *= smoothstep(0.0,0.12,a)*(1.0-smoothstep(0.74,1.0,a));
            glow += vec3(3.51,2.71,1.91)*weight*sat(radius/px);
        }
    }
    return glow;
}
vec3 fountain(vec3 eye, vec3 ray, vec4 hit, float t) {
    vec3 c = hit.rgb;
    float dist = (16.411-eye.z)/rigDivide(ray.z);
    if (dist <= 0.0 || dist > hit.a+1.431) { return c; }
    vec2 p = eye.xy+dist*ray.xy-vec2(9.071,0.431);
    float h = (1.64+3.71*eruption)*surge(t);
    c += drops(eye,ray,hit.a,h,t);
    if (p.y < -0.11 || p.y > h+1.91 || abs(p.x) > 2.531) { return c; }
    for (int i = 0; i < 5; i++) {
        float f = float(i);
        float seed = hashCell(cellIndex(vec2(f,11.0)));
        float z = dist+(0.617-0.271*f)/rigDivide(ray.z);
        if (z > hit.a) { continue; }
        vec2 q = eye.xy+z*ray.xy-vec2(9.071,0.431);
        float u = q.y/max(h,0.27);
        float jet = 1.0-0.037*sq(f-2.0)-0.157*seed;
        float center = 0.196*(f-2.0)*(1.47-u)+0.193*wind*u*u;
        center += 0.103*sin(q.y*3.177-4.0*t+f);
        float width = 0.16+0.264*exp(-q.y*1.117);
        vec2 uv = vec2((q.x-center)*5.641+f*47.11,q.y);
        float a = fbm(uv*2.711+vec2(0.47*cos(t*5.0+f),1.317*sin(t*3.0)));
        float b = noise2(q*69.741+vec2(7.89*f+3.01*sin(t),3.611*cos(4.0*t)));
        float edge = u-jet;
        float spray = 1.0-smoothstep(-0.96,0.34,(abs(q.x-center)-width)/width+edge*0.337+(a-0.5)*1.93);
        spray *= 1.0-smoothstep(-0.117,0.147,edge+0.269*(a-0.5));
        float sparkle = smoothstep(0.711,0.941,b)*bell((q.x-center)*1.891)*bell(edge*2.831);
        vec3 lit = mix(vec3(0.201,0.241,0.441),vec3(1.83,1.36,1.31),sat(0.34+1.34*(center-q.x)));
        c = mix(c,lit*(0.22+0.93*a+0.61*b),sat(spray*0.911));
        c += vec3(1.39,0.91,0.67)*sparkle*(1.0-smoothstep(h+1.23,h+1.81,p.y));
    }
    float top = max(0.09,h);
    float u = p.y/top;
    float center = 0.217*wind*u*u+0.057*sin(7.41*p.y-5.0*t);
    float grains = fbm(p*vec2(17.31,3.41)+vec2(0.314*sin(4.0*t),1.83*cos(t*5.0)));
    float envelope = abs(p.x-center)+(grains-0.53)*0.23;
    float mass = (1.0-smoothstep(0.081,0.31+0.24*exp(-2.47*max(0.0,p.y)),envelope))*(1.0-smoothstep(0.56,1.02,u));
    vec3 light = mix(vec3(0.31,0.36,0.59),vec3(1.82,1.81,2.04),sat(0.97*grains+0.241-1.7*p.x));
    return mix(c,light*(0.58+0.91*grains),mass*smoothstep(0.0,0.28,hit.a-dist+0.22));
}


vec2 vapor(vec3 p) {
    vec3 q = (p-vec3(-12.0,-0.58,7.0))/vec3(0.2,0.145,0.5);
    if (q.x <= 0.0 || q.x >= 159.0 || q.y <= 0.0 || q.y >= 63.0 || q.z <= 0.0 || q.z >= 47.0) { return vec2(0.0); }
    int z = int(q.z);
    ivec2 base = ivec2(q.xy)+ivec2(160*(z%8),64*(z/8));
    vec3 f = fract(q);
    vec4 a = mix(texelFetch(mistTex,base,0),texelFetch(mistTex,base+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(mistTex,base+ivec2(0,1),0),texelFetch(mistTex,base+ivec2(1,1),0),f.x);
    vec4 c = mix(a,b,f.y);
    return mix(c.xy,c.zw,f.z);
}
vec3 vents(vec3 eye, vec3 ray, vec4 hit, float t, float jitter) {
    float begin = (7.0-eye.z)/rigDivide(ray.z);
    float stop = min(hit.a,(30.5-eye.z)/rigDivide(ray.z));
    if (rigChanged()) {
        begin = (7.0-eye.z)/rigDivide(ray.z);
        stop = (30.5-eye.z)/rigDivide(ray.z);
        if (ray.z < 0.0) {
            begin = (30.5-eye.z)/rigDivide(ray.z);
            stop = (7.0-eye.z)/rigDivide(ray.z);
        }
        begin = max(0.0,begin);
        stop = min(hit.a,stop);
    }
    if (stop <= begin || ray.y < -0.453) { return hit.rgb; }
    float stride = (stop-begin)/24.0;
    float throughput = 1.0;
    vec3 col = vec3(0.0);
    vec3 cold = vec3(0.181,0.137,0.291);
    vec3 warm = vec3(3.24,1.03,0.63);
    for (int i = 0; i < 24; i++) {
        vec3 p = eye+(begin+(float(i)+0.28+0.44*jitter)*stride)*ray;
        vec2 density = vapor(p);
        if (density.x <= 0.001) { continue; }
        float alpha = 1.0-exp(-1.49*steam*density.x*stride);
        float lit = sat(density.y/density.x);
        float edge = noise2(p.xy*5.21+p.zy*0.83+vec2(0.56*cos(t),0.41*sin(t)));
        col += mix(cold,warm,sq(lit)*mix(1.0,0.51,smoothstep(5.71,11.49,p.x)))*(0.69+0.58*edge)*alpha*throughput;
        throughput *= 1.0-alpha;
    }
    return col+throughput*hit.rgb;
}

// Clip each participating medium independently to the nearest solid.
vec2 plumeSpan(vec3 eye, vec3 ray, vec3 low, vec3 high, float depth) {
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    vec3 a = (low-eye)*inv;
    vec3 b = (high-eye)*inv;
    vec3 enter = min(a,b);
    vec3 leave = max(a,b);
    return vec2(max(max(enter.x,enter.y),max(0.001,enter.z)),min(min(leave.x,leave.y),min(depth,leave.z)));
}

// The columns spread from the original nozzles. Their radiance and
// extinction are integrated together, including the turbulent core.
vec4 plumeWater(vec3 p, float h, float t) {
    float u = p.y/h;
    if (u>1.33 || p.y< -0.11) { return vec4(0.0); }
    vec3 energy = vec3(0.0);
    float density = 0.0;
    float width = 0.16+0.264*exp(-p.y*1.117);
    vec2 st = p.xy+vec2(0.74,0.31)*p.z;
    float b = noise2(st*69.741+vec2(3.01*sin(t),3.611*cos(4.0*t)));
    for (int i = 0; i<5; i++) {
        float f = float(i);
        float seed = hashCell(cellIndex(vec2(f,11.0)));
        float edge = u-(1.0-0.037*sq(f-2.0)-0.157*seed);
        vec2 center = vec2(0.196*(f-2.0)*(1.47-u)+0.193*wind*u*u,0.617-0.271*f);
        center += vec2(0.103*sin(p.y*3.177-4.0*t+f),0.086*cos(3.1*p.y+f-2.0*t));
        vec2 local = p.xz-center;
        float radial = length(local);
        if (radial>2.71*width+0.13 || edge>0.35) { continue; }
        vec2 uv = vec2((local.x+0.71*local.y)*5.641+f*47.11,p.y+0.38*local.y);
        float a = fbm(uv*2.711+vec2(0.47*cos(t*5.0+f),1.317*sin(t*3.0)));
        float spray = 1.0-smoothstep(-0.96,0.34,(radial-width)/width+edge*0.337+(a-0.5)*1.93);
        spray *= 1.0-smoothstep(-0.117,0.147,edge+0.269*(a-0.5));
        float sparkle = smoothstep(0.711,0.941,b)*bell(radial*1.891)*bell(edge*2.831);
        vec3 lit = mix(vec3(0.201,0.241,0.441),vec3(1.83,1.36,1.31),sat(0.34-1.34*local.x+0.76*local.y));
        float amount = 3.49*spray+1.56*sparkle;
        density += amount;
        energy += amount*(lit*(0.22+0.93*a+0.61*b)+vec3(1.39,0.91,0.67)*sparkle);
    }
    vec2 spine = vec2(0.217*wind*u*u+0.057*sin(7.41*p.y-5.0*t),0.048*sin(5.73*p.y+3.0*t));
    float grains = fbm(st*vec2(17.31,3.41)+vec2(0.314*sin(4.0*t),1.83*cos(t*5.0)));
    float envelope = length(p.xz-spine)+(grains-0.53)*0.23;
    float mass = (1.0-smoothstep(0.081,0.31+0.24*exp(-2.47*max(0.0,p.y)),envelope))*(1.0-smoothstep(0.56,1.02,u));
    vec3 light = mix(vec3(0.31,0.36,0.59),vec3(1.82,1.81,2.04),sat(0.97*grains+0.241-1.7*p.x+0.95*p.z));
    energy += 9.21*mass*light*(0.58+0.91*grains);
    density += 9.21*mass;
    return vec4(energy/max(0.0001,density),density*smoothstep(-0.11,0.02,p.y));
}

// Project tangent segments of each ballistic arc onto the plane normal
// to the ray. The segment bound includes curvature, scatter and pixel blur.
vec3 plumeDrops(vec3 eye, vec3 ray, vec2 span, vec4 loss, float height, float t) {
    vec3 w = vec3(9.071,0.487,16.411)-eye;
    float pixel = rigFov()/min(resolution.y,resolution.x*1.36);
    float blur = 3.07*sqrt(sq(0.015)+0.44*sq(clamp(span.y*pixel,0.0081,0.17)));
    float glow = 0.0;
    for (int i = 0; i<27; i++) {
        float k = float(i);
        float u = hashCell(cellIndex(vec2(k,23.0)));
        float seed = hashCell(cellIndex(vec2(k,133.0)));
        float angle = k*2.39996+0.18*sin(t*2.0+k);
        vec2 axis = vec2(cos(angle),sin(angle));
        float h = height*(0.16+0.97*sq(u));
        float spread = (0.52+0.8*seed)*(1.51-0.51*u);
        vec2 reach = spread*axis+vec2(0.61*wind,0.12);
        float f = 2.0*fract(time)+seed;
        float first = ceil(-57.0*f);
        for (int j = 0; j<8; j++) {
            float start = float(j)*8.0;
            float halfSpan = min(7.0,56.0-start)/114.0;
            float mid = f+(first+start)/57.0+halfSpan;
            vec3 point = w+vec3(reach.x*mid+0.086*wind*mid*mid,4.0*h*mid*(1.0-mid),reach.y*mid);
            vec3 tangent = vec3(reach.x+0.172*wind*mid,4.0*h*(1.0-2.0*mid),reach.y);
            vec3 off = point-ray*dot(point,ray);
            vec3 slope = tangent-ray*dot(tangent,ray);
            float s = clamp(-dot(off,slope)/max(0.0000001,dot(slope,slope)),-halfSpan,halfSpan);
            float radius = blur+0.708*(0.053+0.39*(mid+halfSpan))+(4.0*h+0.086)*sq(halfSpan);
            if (length(off+s*slope)>radius) { continue; }
            for (int n = 0; n<8; n++) {
                if (start+float(n)>56.0) { break; }
                float index = first+start+float(n);
                float a = f+index/57.0;
                float id = index-57.0*floor(index/57.0);
                vec2 r = vec2(hashCell(cellIndex(vec2(id,k))),hashCell(cellIndex(vec2(k,id+75.0))))-vec2(0.5);
                vec2 horizontal = reach*a+vec2(0.086*wind*a*a,0.0)+r*(0.053+0.39*a);
                vec3 center = w+vec3(horizontal.x,4.0*h*a*(1.0-a),horizontal.y);
                float d = dot(ray,center);
                if (d<span.x || d>span.y) { continue; }
                vec3 perp = center-d*ray;
                float px = clamp(d*pixel,0.0081,0.17);
                float rad = 0.007+0.008*(r.x+0.5);
                float dist2 = dot(perp,perp)/(sq(rad)+0.44*sq(px));
                if (dist2>=9.0) { continue; }
                float weight = exp(-dist2)*sat(rad/px);
                weight *= smoothstep(0.0,0.12,a)*(1.0-smoothstep(0.74,1.0,a));
                float slot = 3.0*sat((d-span.x)/max(0.00001,span.y-span.x));
                int bin = int(min(2.0,floor(slot)));
                float optical = mix(loss[bin],loss[bin+1],slot-float(bin));
                glow += weight*exp(-optical)*smoothstep(0.0,0.21,d);
            }
        }
    }
    return vec3(3.51,2.71,1.91)*glow;
}

// Merge the atlas and jet samples front to back. Save optical depth
// across the spray so drops behind the core do not shine through it.
vec3 plumeVolume(vec3 eye, vec3 ray, vec4 hit, float t, float jitter) {
    vec3 root = vec3(9.071,0.431,16.411);
    float h = (1.64+3.71*eruption)*surge(t);
    vec2 mist = plumeSpan(eye,ray,vec3(-12.0,-0.58,7.0),vec3(19.8,8.555,30.5),hit.a);
    vec2 jet = plumeSpan(eye-root,ray,vec3(-2.11,-0.11,-1.97),vec3(2.11,1.33*h,1.97),hit.a);
    vec2 spray = plumeSpan(eye-root,ray,vec3(-3.43,-0.34,-2.85),vec3(3.43,1.13*h+0.47,2.85),hit.a);
    float airStep = (mist.y-mist.x)/32.0;
    float waterStep = (jet.y-jet.x)/28.0;
    float airT = 500.0;
    float waterT = 500.0;
    if (airStep>0.0 && steam>0.0) { airT = mist.x+(0.28+0.44*jitter)*airStep; }
    if (waterStep>0.0) { waterT = jet.x+(0.38+0.24*jitter)*waterStep; }
    vec4 loss = vec4(0.0);
    vec3 color = vec3(0.0);
    float through = 1.0;
    for (int i = 0; i<60; i++) {
        float d = min(airT,waterT);
        if (d>=hit.a || through<0.0001) { break; }
        vec3 p = eye+d*ray;
        vec3 light = vec3(0.0);
        float optical = 0.0;
        if (airT<waterT) {
            airT += airStep;
            if (airT>=mist.y) { airT = 500.0; }
            vec2 density = vapor(p);
            if (density.x<=0.001) { continue; }
            float fade = smoothstep(7.0,8.39,p.z)*(1.0-smoothstep(29.21,30.5,p.z));
            optical = 1.49*steam*density.x*airStep*fade;
            float lit = sat(density.y/density.x);
            float edge = noise2(p.xy*5.21+p.zy*0.83+vec2(0.56*cos(t),0.41*sin(t)));
            light = mix(vec3(0.181,0.137,0.291),vec3(3.24,1.03,0.63),sq(lit)*mix(1.0,0.51,smoothstep(5.71,11.49,p.x)))*(0.69+0.58*edge);
        } else {
            waterT += waterStep;
            if (waterT>=jet.y) { waterT = 500.0; }
            vec4 jetLight = plumeWater(p-root,h,t);
            light = jetLight.rgb;
            optical = jetLight.a*waterStep;
        }
        float transmittance = exp(-optical);
        color += through*(1.0-transmittance)*light;
        through *= transmittance;
        float slot = 3.0*(d-spray.x)/max(0.00001,spray.y-spray.x);
        loss += optical*clamp(vec4(0.5,1.5,2.5,3.5)-vec4(slot),vec4(0.0),vec4(1.0));
    }
    if (spray.y>spray.x) { color += plumeDrops(eye,ray,spray,loss,h,t); }
    return color+through*hit.rgb;
}

vec3 plume(vec3 eye, vec3 ray, vec4 hit, float t, float jitter) {
    float amount = vistaMotion();
    vec3 color = hit.rgb;
    if (amount<1.0) {
        color = fountain(eye,ray,hit,t);
        color = vents(eye,ray,vec4(color,hit.a),t,jitter);
    }
    if (amount<=0.0) { return color; }
    return mix(color,plumeVolume(eye,ray,hit,t,jitter),amount);
}

// Follow individual flakes through the sun shafts. Moving the lattice
// with the gust keeps the same flake in view through the whole loop.
vec3 iceFlurry(vec3 eye, vec3 ray, float depth, float t) {
    vec3 flow = vec3(0.39*sin(t),0.441*cos(t),0.32*sin(t+1.41));
    vec3 pos = (eye-flow)/0.97;
    vec3 cell = floor(pos);
    vec3 axis = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    vec3 stride = vec3(0.97)/max(abs(ray),vec3(0.000001));
    vec3 nextT = (vec3(0.5)+axis*(vec3(0.5)-fract(pos)))*stride;
    float energy = 0.0;
    float span = min(16.0,depth);
    for (int j = 0; j<32; j++) {
        vec2 key = cell.xy+cell.z*vec2(113.0,223.0);
        float id = hashCell(cellIndex(key));
        vec3 seed = vec3(id,hashCell(cellIndex(key+vec2(3.0,27.0))),hashCell(cellIndex(key+vec2(47.0,52.0))));
        vec3 center = cell+vec3(0.5)+0.53*(seed-vec3(0.5));
        center -= vec3(sin(t*2.0+id*42.0),cos(t+id*75.0),sin(t+id*31.0))*0.078;
        vec3 delta = center-pos;
        float along = dot(delta,ray);
        float dist = along*0.97;
        if (dist>0.25 && dist<span) {
            float r = length(delta-along*ray);
            if (r<0.148) {
                float blur = 0.000471*abs(dist-6.0*focus-1.2);
                float rad = (0.0027+0.004*id+0.44*blur+dist*0.00074)/0.97;
                float a = sq(r/rad);
                float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,span-dist);
                energy += (exp(-a)+0.058*exp(-0.14*a))*(1.0-smoothstep(0.092,0.148,r))*fade*shine/(1.0+blur*82.0);
            }
        }
        float hop = min(nextT.x,min(nextT.y,nextT.z));
        if (hop>=span) { break; }
        vec3 advance = step(nextT,vec3(hop));
        cell += advance*axis;
        nextT += advance*stride;
    }
    return vec3(0.477,0.391,0.611)*energy*0.53*flurries;
}

// Once the bed is known, intersect a small neighborhood of anchored
// rime sprays. The film footprint widens the finest tips continuously.
vec4 crystals(vec3 eye, vec3 ray, vec4 hit) {
    if (hit.a > 7.4 || frost < 0.001) { return hit; }
    vec3 p = eye+ray*hit.a;
    vec4 rock = field(p.xz);
    float moved = vistaMotion();
    if (moved>=1.0 && rock.w>1.041) { return hit; }
    if (rock.y > rock.x+0.047 || (rock.w < 0.031 && abs(rock.z) > 0.57)) { return hit; }
    float pitch = 0.068;
    vec2 center = floor(p.xz/pitch);
    float closest = hit.a;
    vec3 color = hit.rgb;
    float pixel = max(0.00041,hit.a/resolution.y);
    float reach = (1.0-smoothstep(5.0,7.4,hit.a))*frost;
    for (int i = 0; i < 9; i++) {
        vec2 id = center+vec2(float(i%3),float(i/3))-vec2(1.0);
        float seed = hashCell(cellIndex(id));
        float form = hashCell(cellIndex(id+vec2(93.0,11.0)));
        vec2 a = (id+vec2(0.21)+vec2(seed,form)*0.58)*pitch;
        vec4 base = field(a);
        if (base.y > base.x || (base.w < 0.097 && abs(base.z) > 0.253)) { continue; }
        float size = (0.039+0.051*seed)*frost*(0.52+0.48*smoothstep(0.08,0.67,base.w));
        if (moved>0.0) {
            float steep = smoothstep(0.037,0.137,abs(base.x-p.y));
            float cliff = max(steep,step(1.041,max(rock.w,base.w)));
            size *= 1.0-moved*cliff;
            if (size<0.0001) { continue; }
        }
        vec3 origin = vec3(a.x,base.x-0.012,a.y);
        vec3 w = origin-eye;
        vec3 to = w-ray*dot(w,ray);
        if (dot(to,to) > sq(size+0.014)) { continue; }
        vec2 radial = vec2(cos(form*6.283),sin(form*6.283));
        float fade = 1.0-smoothstep(0.058,0.089,length(a-p.xz));
        for (int j = 0; j < 7; j++) {
            float k = float(j);
            radial = vec2(-0.73737*radial.x+0.67549*radial.y,-0.67549*radial.x-0.73737*radial.y);
            float spread = 0.27+0.117*k;
            vec3 axis = normalize(vec3(radial.x*spread,1.0-0.064*k,radial.y*spread));
            float len = size*(1.0-0.073*k);
            vec3 dir = axis-ray*dot(ray,axis);
            float s = clamp(-dot(to,dir)/max(dot(dir,dir),0.00001),0.0,len);
            float z = dot(w+axis*s,ray);
            if (z >= closest || z <= 0.01) { continue; }
            float width = (0.0014+0.0044*sq(1.0-s/len))*frost;
            float d = length(to+s*dir);
            float cover = sat(0.5+(width-d)/pixel)*sat(2.0*width/pixel);
            if (cover < 0.015) { continue; }
            vec3 needle = mix(vec3(0.21,0.183,0.32),vec3(1.32,1.66,2.37),sat(s/len));
            needle += vec3(2.31,1.06,0.362)*sq(sat(0.27+dot(axis,sunDir())));
            float alpha = cover*reach*fade*(0.44+0.553*form);
            if (alpha > 0.5) { closest = z; }
            color = mix(color,needle,alpha);
        }
    }
    return vec4(color,closest);
}

// The lens can look beyond the fine relief. Continue the valley on
// a snowfield whose wind scours stay fixed to the ground as we fly.
vec3 outlyingSnow(vec3 eye, vec3 ray, float t, float moved) {
    float ground = (moved<=0.0 || ray.y>=-0.003) ? 0.0 : moved*smoothstep(0.003,0.074,-ray.y);
    vec3 skyCol = vec3(0.0);
    if (ground < 1.0) { skyCol = sky(ray,t); }
    if (moved<=0.0 || ray.y>=-0.003) { return skyCol; }
    float d = min(490.0,(eye.y-0.08)/max(0.001,-ray.y));
    vec2 q = eye.xz+ray.xz*d;
    float glow = bell(2.6*(ray.x+0.51))*max(0.0,ray.z);
    float hill = fbm(q*0.061);
    float windward = fbm(q*vec2(0.417,0.192)+vec2(hill*2.71));
    float gravel = noise2(q*2.31);
    float snow = smoothstep(0.39,0.69,0.47*hill+0.38*windward+0.36*gravel);
    vec3 stone = vec3(0.123,0.081,0.168)*(0.67+0.56*gravel);
    vec3 ice = vec3(0.316,0.228,0.337)*(0.59+0.78*windward);
    vec3 plain = mix(stone,ice,snow);
    float facets = noise2(q*5.03+vec2(hill,windward));
    plain += vec3(0.29,0.251,0.35)*sq(facets)*frost*(1.0-smoothstep(52.0,129.0,d));
    plain += vec3(0.86,0.29,0.14)*glow*(0.17+0.38*windward+0.11*gravel);
    vec3 fog = vec3(0.221,0.162,0.259)+vec3(0.62,0.197,0.093)*glow;
    plain = mix(plain,fog,smoothstep(63.0,271.0,d));
    if (ground>=1.0) { return plain; }
    return mix(skyCol,plain,ground);
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float t = tau();
    float moved = vistaMotion();
    float reachD = mix(93.0,145.0,moved);
    float d = trace(eye,ray,mix(0.41,0.023,moved),reachD,true);
    vec3 c = vec3(0.0);
    bool hitGround = (d < reachD+4.0);
    float air = 0.0;
    if (hitGround) {
        vec3 p = eye+d*ray;
        vec4 a = field(p.xz);
        float wet = 0.0;
        if (a.y <= a.x) {
            c = stones(p,ray,a,t,d);
            if (moved>0.0) {
                // The traced envelope interpolates the higher of rock and
                // water at each corner. Keep that water over the bed.
                float film = smoothstep(0.001,0.021,surfaceHeight(p.xz)-a.x);
                float wash = 1.0-smoothstep(0.0,0.042,a.x-a.y);
                wet = moved*max(film,wash);
            }
        }
        if (a.y > a.x || wet > 0.0) {
            vec3 therm = thermal(p,ray,a,t,d);
            c = (a.y > a.x) ? therm : mix(c,therm,wet);
        }
        vec3 fog = vec3(0.271,0.167,0.236)+vec3(0.721,0.139,0.063)*bell((ray.x+0.51)*2.71);
        float west = bell(2.21*(ray.x+0.51))*max(0.0,ray.z);
        vec3 dawn = vec3(0.197,0.147,0.237)+vec3(0.791,0.171,0.064)*west;
        fog = mix(fog,dawn,moved);
        c = mix(c,fog,smoothstep(3.0,69.0,d)*0.417);
        if (moved>0.0) {
            vec2 valley = (p.xz-vec2(0.825,0.675))/vec2(49.625,77.325);
            float gap = 49.625*(1.0-length(valley));
            float fringe = 1.0-smoothstep(0.21,17.71+4.0*noise2(p.xz*0.109),gap);
            float fade = smoothstep(reachD-27.0,reachD-2.0,d);
            air = max(fringe,fade);
        }
    }
    if (!hitGround || (moved>0.0 && air>0.0)) {
        vec3 farCol = outlyingSnow(eye,ray,t,moved);
        if (!hitGround) {
            c = farCol;
        } else {
            c = mix(c,farCol,moved*air);
            d = mix(d,160.0,moved*air);
        }
    }
    vec4 rime = crystals(eye,ray,vec4(c,d));
    d = rime.a;
    c = rime.rgb;
    c = plume(eye,ray,vec4(c,d),t,hashCell(cellIndex(floor(uv*resolution))));
    if (moved>0.0 && flurries>0.0) { c += moved*iceFlurry(eye,ray,d,t); }
    float sight = mix(1.0,smoothstep(reachD+0.5,159.9,d),moved);
    c += vec3(0.74,0.123,0.043)*bell(length(ray-sunDir())*11.31)*sight;
    vec2 q = ray.xy-sunDir().xy;
    if (moved>0.0) {
        vec3 lightAxis = sunDir();
        vec3 tangent = normalize(cross(vec3(0.0,1.0,0.0),lightAxis));
        vec3 vertical = cross(lightAxis,tangent);
        vec2 angular = vec2(dot(ray,tangent),dot(ray,vertical));
        q = mix(q,angular,moved);
        sight *= mix(1.0,smoothstep(0.51,0.99,dot(ray,lightAxis)),moved);
    }
    float beams = 0.0;
    vec2 axis = turn(q,-0.044);
    for (int i = 0; i < 6; i++) {
        beams += bell(axis.y/(0.00071+0.013*abs(axis.x)))*exp(-36.0*abs(axis.x));
        axis = vec2(0.8660254*axis.x-0.5*axis.y,0.5*axis.x+0.8660254*axis.y);
    }
    c += vec3(1.83,0.67,0.123)*beams*step(0.0,ray.z)*sight;
    return vec4(c,d);
}

void main() { fragColor = draw(v_texCoord); }
