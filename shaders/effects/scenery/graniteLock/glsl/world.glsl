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
uniform float fill;
uniform float pressure;
uniform float lamps;
uniform float weather;
uniform float focus;
uniform float motes;
uniform sampler2D skyTex;
uniform sampler2D stoneTex;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D screenTex;
uniform sampler2D ashlarTex;
uniform sampler2D foldTex;
uniform sampler2D basinTex;
uniform sampler2D crestTex;
uniform sampler2D cornersTex;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tide() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float level() { return -0.291+0.761*fill+0.037*sin(2.0*tide()); }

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

vec3 rigFrame(vec3 p) {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3(1.0,1.0,-1.0);
}

vec3 authoredEye() {
    float t = tide();
    return vec3(-2.465+0.876*(travel-0.5)+0.171*cos(t),1.916+0.487*(altitude-0.5),0.43+1.549*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 p = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),7.0);
    // Follow the channel at water level, lifting over the steps, gates and parapets.
    if (abs(p.x)>16.0) { p.x = sign(p.x)*(16.0+23.0*(1.0-exp(-(abs(p.x)-16.0)/23.0))); }
    float along = p.z-6.0;
    if (abs(along)>18.0) { p.z = 6.0+sign(along)*(18.0+15.0*(1.0-exp(-(abs(along)-18.0)/15.0))); }
    float bank = smoothstep(2.88,4.08,abs(p.x));
    float quay = (1.0-smoothstep(-2.06,-1.47,p.x))*smoothstep(-12.5,-10.5,p.z)*(1.0-smoothstep(8.1,10.2,p.z));
    float corridor = smoothstep(-5.1,-2.95,p.z)*(1.0-smoothstep(13.8,17.1,p.z));
    float crest = smoothstep(2.97,3.91,abs(p.x))*corridor;
    float sill = 1.0-smoothstep(2.4,5.4,abs(p.z-12.0));
    float landing = 1.0-smoothstep(2.1,4.9,abs(p.z+12.0));
    float floorY = max(level()+0.57,(1.41+0.73*smoothstep(3.91,9.27,p.z))*quay);
    floorY = max(floorY,bank*(3.09+3.91*smoothstep(4.13,7.22,abs(p.x))));
    floorY = max(floorY,max(6.34*crest,6.23*sill));
    floorY = max(floorY,3.38*landing);
    float grove = (1.0-smoothstep(3.6,7.9,abs(p.z-12.0)))*smoothstep(3.3,5.7,abs(p.x));
    floorY = max(floorY,8.96*grove);
    p.y = max(p.y,floorY);
    return p;
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float shift = length(camera()-authoredEye());
    float pivot = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    return smoothstep(0.0,1.0,max(shift*0.87,pivot*1.37));
}

vec3 viewRay(vec2 uv) {
    float narrow = 1.0-smoothstep(0.69,1.31,resolution.x/resolution.y);
    vec2 screen = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.271);
    if (rigChanged()) { screen *= rigFov(); }
    vec2 yz = turn(vec2(screen.y,1.024-0.031*narrow),-0.004+0.031*sin(tide()));
    vec2 xz = turn(vec2(screen.x,yz.y),-0.216-0.059*narrow+0.091*(travel-0.5));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,max(0.01,xz.y))); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 lantern(float k) {
    return vec3(-3.913,4.105-0.387*k,5.918+2.177*k);
}
float swing(float k) { return 0.071*sin(tide()*3.0+k*2.73)+0.039*sin(5.0*tide()+k); }
float flame(float k) { return (0.961+0.041*sin(tide()*7.0+2.19*k)+0.037*sin(tide()*11.0+1.31*k))*(0.17+1.611*lamps); }

vec3 boxHit(vec3 eye, vec3 ray, int i, vec3 keep) {
    vec3 best = keep;
    vec3 rel = eye-texelFetch(poseTex,ivec2(0,i),0).xyz;
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
    vec3 extent = vec3(u.w,v.w,w.w);
    vec3 invLocal = vec3(1.0)/(d+vec3(1e-8));
    vec3 m = -o*invLocal;
    vec3 r = abs(invLocal)*extent;
    vec3 a = m-r;
    vec3 b = m+r;
    float nearT = max(a.x,max(a.y,a.z));
    float farT = min(b.x,min(b.y,b.z));
    if (i>=99 && (i%9==1 || i%9==6)) {
        // Taper the lantern and flare its rain hood in the swinging frame.
        float tilt = 0.091;
        if (i%9==6) { tilt = -0.911; }
        vec4 miter = vec4(o.x,-o.x,o.z,-o.z)-vec4(tilt*o.y);
        vec4 velocity = vec4(d.x,-d.x,d.z,-d.z)-vec4(tilt*d.y);
        vec4 span = (vec4(extent.x-abs(tilt)*extent.y)-miter)/(velocity+vec4(1e-8));
        for (int f = 0; f<4; f++) {
            if (velocity[f]>0.0) { farT = min(farT,span[f]); }
            else { nearT = max(nearT,span[f]); }
        }
    }
    if (nearT > 0.0 && nearT < min(farT,best.x)) {
        best = vec3(nearT,float(i),farT-nearT);
    }
    return best;
}
vec3 primary(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 localDir = rigFrame(ray);
    vec2 q = localDir.xy/(abs(localDir.xy)+vec2(max(0.00001,localDir.z)));
    ivec2 tile = clamp(ivec2((q+vec2(1.0))*384.0),ivec2(0),ivec2(767));
    for (int g = 0; g < 2; g++) {
        vec4 columns = texelFetch(screenTex,ivec2(tile.x,g),0);
        vec4 rows = texelFetch(screenTex,ivec2(tile.y,g+2),0);
        for (int lane = 0; lane < 3; lane++) {
            uint mask = uint(columns[lane]) & uint(rows[lane]);
            for (int j = 0; j < 21; j++) {
                if (mask==0u) { break; }
                uint next = mask & (mask-1u);
                int index = int(floatBitsToUint(float(next ^ mask))>>23u)-127;
                mask = next;
                best = boxHit(eye,ray,63*g+21*lane+index,best);
            }
        }
    }
    return best;
}
vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = vec3(1.0)/(ray+vec3(1e-8));
    for (int g = 0; g < 14; g++) {
        vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
        vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
        vec3 t0g = (lo.xyz-eye)*inv;
        vec3 t1g = (hi.xyz-eye)*inv;
        vec3 entry = min(t0g,t1g);
        vec3 exitT = max(t0g,t1g);
        float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (int i = int(lo.w); i < int(hi.w); i++) {
            best = boxHit(eye,ray,i,best);
        }
    }
    return best;
}

// Logarithmic radial spacing preserves detail in the nearer glens.
// Logarithmic radial spacing preserves detail in the nearer glens.
float ridgeDistance(float row) { return 13.0*exp2(row/47.0); }
float skySpan() {
    if (!rigChanged()) { return 3.144; }
    float blend = max(vistaMotion(),smoothstep(1.05,1.35,rigFov()));
    return mix(3.144,6.28318530718,blend);
}
vec2 compass(float col) {
    float a = (col-895.5)*(skySpan()/1792.0);
    return vec2(sin(a),cos(a));
}
int wrapCol(int i) {
    int w = i-1792*(i/1792);
    if (w < 0) { w += 1792; }
    return w;
}
vec4 ridgeAt(int i, int j, float f, bool full) {
    int i0 = i;
    int i1 = i+1;
    if (full) {
        i0 = wrapCol(i);
        i1 = wrapCol(i+1);
    }
    vec4 a = texelFetch(skyTex,ivec2(i0,j),0);
    vec4 b = texelFetch(skyTex,ivec2(i1,j),0);
    return mix(a,b,f);
}
vec4 ridge(vec3 ray) {
    float span = skySpan();
    bool full = span >= 6.283;
    float col = 895.5+atan(ray.x,ray.z)*(1792.0/span);
    if (full) {
        col = col-1792.0*floor(col/1792.0);
        if (col >= 1792.0 || col < 0.0) { col = 0.0; }
    } else {
        col = clamp(col,1.0,1789.99);
    }
    int i = int(floor(col));
    float f = col-float(i);
    float horiz = length(ray.xz);
    if (horiz < 0.0001) { return vec4(-1.0); }
    float height = ray.y/horiz;
    if (height > 0.74) { return vec4(-1.0); }
    int i0 = i;
    int i1 = i+1;
    if (full) {
        i0 = wrapCol(i);
        i1 = wrapCol(i+1);
    }
    for (int j = 0; j < 6; j++) {
        vec4 a = texelFetch(foldTex,ivec2(i0,j),0);
        vec4 b = texelFetch(foldTex,ivec2(i1,j),0);
        vec4 bounds = mix(a,b,f);
        for (int k = 0; k < 4; k++) {
            if (height > bounds[k]) { continue; }
            int line = j*32+k*8;
            vec4 prev = ridgeAt(i,line,f,full);
            for (int u = 1; u <= 8; u++) {
                int y = line+u;
                vec4 next = ridgeAt(i,y,f,full);
                if (next.x >= height) {
                    float w = sat((height-prev.x)/max(0.000001,next.x-prev.x));
                    return vec4(col,float(y-1)+w,mix(prev.zw,next.zw,w));
                }
                prev = next;
            }
        }
    }
    return vec4(-1.0);
}

vec3 squall(vec3 ray) {
    float t = tide();
    float motion = vistaMotion();
    vec2 wind = vec2(sin(t),cos(t));
    float up = ray.y/max(0.001,length(ray.xz));
    float x = ray.x;
    float sunFwd = 1.0-motion*(1.0-smoothstep(-0.12,0.28,ray.z));
    float glow = bell((x-0.44)*5.98)*sunFwd;
    float dusk = bell((up-0.326)*43.11)*glow;
    float denom = max(ray.y+0.021,0.104);
    if (motion > 0.0) {
        float smoothDenom = sqrt(sq(max(ray.y,0.0)+0.021)+0.011)+0.042*(1.0-smoothstep(0.0,0.34,ray.y));
        denom = mix(denom,smoothDenom,motion*(1.0-smoothstep(0.24,0.42,ray.y)));
    }
    vec2 p = ray.xz/denom;
    p = p*vec2(2.98,4.716)+vec2(19.3,13.22)+wind*0.249;
    float roll = noise2(p*1.69-0.19*wind);
    float upper = fbm(p+vec2(0.37*roll));
    float lower = fbm(p*1.73+vec2(31.41,17.2)+wind*0.35);
    float cover = upper*0.72+lower*0.28;
    float shadow = fbm(p+vec2(0.16*(0.42-x),0.16)+vec2(0.37*roll));
    float w = cover+1.73*(up-0.385);
    if (motion > 0.0) {
        // Carry overcast storm clouds cleanly down to lower saddles away from the sunset break.
        float lowLift = motion*(1.0-sunFwd*glow)*(1.0-smoothstep(0.12,0.38,up))*0.34;
        w += lowLift;
    }
    float lip = bell((w-0.404)*22.0)*glow;
    float overcast = smoothstep(0.316,0.533,w);
    vec3 openSky = vec3(0.116,0.197,0.372)+vec3(3.11,0.847,0.183)*dusk;
    if (motion > 0.0) {
        float coolSky = motion*(1.0-sunFwd)*(1.0-smoothstep(0.12,0.55,ray.y));
        openSky = mix(openSky,vec3(0.074,0.138,0.268),0.45*coolSky);
    }
    vec3 cloud = mix(vec3(0.119,0.209,0.394),vec3(0.009,0.017,0.061),smoothstep(0.277,0.717,cover+0.19*(shadow-0.5)));
    float bounce = (0.163+0.496*sat(0.84-shadow))*dusk+0.41*lip;
    vec3 skyCol = mix(openSky,cloud+vec3(1.61,0.522,0.132)*bounce,overcast);
    if (motion > 0.0) {
        float lowVeil = motion*(1.0-sunFwd*glow)*(1.0-smoothstep(0.02,0.26,ray.y))*0.42;
        skyCol = mix(skyCol,vec3(0.079,0.145,0.274),lowVeil);
    }
    return skyCol;
}
vec3 vista(vec3 ray) {
    vec4 hit = ridge(ray);
    if (hit.x < 0.0) {
        if (!rigChanged() || ray.y >= 0.0) { return squall(ray); }
        vec3 eye = camera();
        float d = clamp((eye.y-1.6)/max(0.001,-ray.y),13.0,220.0);
        vec2 gp = eye.xz+ray.xz*d;
        float heath = fbm(gp*0.085+vec2(17.3,9.1));
        float peat = noise2(gp*0.23+vec2(4.1,11.7));
        vec3 moor = mix(vec3(0.018,0.028,0.044),vec3(0.042,0.049,0.056),heath)*(0.68+0.54*peat);
        float farMist = smoothstep(7.0,48.0,d)*(0.31+0.41*weather);
        return mix(moor,vec3(0.032,0.056,0.102),sat(farMist+0.18*(1.0-smoothstep(0.0,0.25,-ray.y))));
    }
    float span = skySpan();
    bool full = span >= 6.283;
    float col = hit.x;
    if (full && (col >= 1792.0 || col < 0.0)) { col = 0.0; }
    int i = int(floor(col));
    int j = min(191,int(hit.y));
    float f = col-float(i);
    float fy = fract(hit.y);
    float r = ridgeDistance(hit.y);
    float stepZ = ridgeDistance(float(j+1))-ridgeDistance(float(j));
    float dz = (ridgeAt(i,j+1,f,full).y-ridgeAt(i,j,f,full).y)/stepZ;
    float motion = vistaMotion();
    if (motion > 0.0) {
        int jm1 = max(0,j-1);
        int jp2 = min(192,j+2);
        float hjm1 = ridgeAt(i,jm1,f,full).y;
        float hj0 = ridgeAt(i,j,f,full).y;
        float hj1 = ridgeAt(i,j+1,f,full).y;
        float hjp2 = ridgeAt(i,jp2,f,full).y;
        float dz0 = (hj1-hjm1)/max(0.001,ridgeDistance(float(j+1))-ridgeDistance(float(jm1)));
        float dz1 = (hjp2-hj0)/max(0.001,ridgeDistance(float(jp2))-ridgeDistance(float(j)));
        dz = mix(dz,mix(dz0,dz1,fy),motion);
    }
    float side0 = ridgeAt(i+1,j,f,full).y-ridgeAt(i-1,j,f,full).y;
    float side1 = ridgeAt(i+1,j+1,f,full).y-ridgeAt(i-1,j+1,f,full).y;
    float dx = mix(side0,side1,fy)/(r*((2.0*span)/1792.0));
    vec2 dir = normalize(ray.xz);
    vec2 grad = -dx*vec2(dir.y,-dir.x)-dz*dir;
    vec3 n = normalize(vec3(grad.x,1.0,grad.y));
    vec3 p = camera()+ray*(r/max(0.00001,length(ray.xz)));
    float rock = fbm(vec2(p.x+0.53*p.z,p.y*0.77));
    float drift = 0.307*sin(tide());
    float mist = fbm(vec2(p.x*0.092+p.z*0.033+drift,p.y*0.431+0.11*cos(tide())));
    float snowMask = 1.0-smoothstep(-0.132,0.16,ray.x);
    float snow = smoothstep(0.82,1.064,0.0063*p.y+0.379*rock+0.321*n.y)*snowMask;
    if (motion > 0.0) {
        // Keep authored forward peaks crisp; soften non-forward snow onto upper summits/corries.
        float authoredView = smoothstep(0.15,0.65,ray.z)*(1.0-smoothstep(0.55,0.85,abs(ray.x)));
        float rearFade = motion*(1.0-authoredView);
        float altSnow = smoothstep(26.0,62.0,p.y);
        float naturalMask = max(snowMask*0.85,0.52*altSnow);
        float naturalSnow = smoothstep(0.74,1.24,0.0072*p.y+0.41*rock+0.16*n.y)*naturalMask*(0.35+0.65*altSnow);
        snow = mix(snow,naturalSnow,rearFade);
    }
    vec3 blue = mix(vec3(0.012,0.026,0.057),vec3(0.049,0.091,0.176),hit.z);
    vec3 crag = mix(blue,vec3(0.186,0.33,0.478),snow)*(0.63+0.42*n.y+0.54*(rock-0.46));
    float fog = smoothstep(0.392,0.671,mist)*bell(13.1*(ray.y-0.25+0.13*(mist-0.5)));
    float haze = sat(0.00264*r+0.69*fog);
    float sunFwd = 1.0-motion*(1.0-smoothstep(-0.12,0.28,ray.z));
    vec3 twilight = vec3(0.13,0.23,0.416)+vec3(0.522,0.181,0.114)*bell((ray.x-0.423)*7.73)*bell((ray.y-0.306)*20.4)*sunFwd;
    vec3 colOut = mix(crag,twilight,haze*0.48)+vec3(0.084,0.142,0.226)*fog;
    if (motion > 0.0) {
        // Extend lower glen haze into the shared moor far-mist tone with no horizon step.
        float valleyMist = motion*smoothstep(16.0,72.0,r)*(1.0-smoothstep(-2.0,22.0,p.y))*(0.34+0.38*weather)*(0.72+0.28*mist);
        colOut = mix(colOut,vec3(0.032,0.056,0.102),sat(valleyMist));
    }
    return colOut;
}

vec4 stoneAt(vec2 texel) {
    vec2 p = clamp(texel,vec2(0.0),vec2(766.999));
    ivec2 i = ivec2(p);
    vec2 f = fract(p);
    vec4 low = mix(texelFetch(stoneTex,i,0),texelFetch(stoneTex,i+ivec2(1,0),0),f.x);
    vec4 high = mix(texelFetch(stoneTex,i+ivec2(0,1),0),texelFetch(stoneTex,i+ivec2(1,1),0),f.x);
    return mix(low,high,f.y);
}
vec4 mineral(vec2 q) {
    return stoneAt(abs(fract(q*0.179)*2.0-vec2(1.0))*767.0);
}

vec4 reliefAt(vec2 texel) {
    vec2 p = clamp(texel,vec2(0.0),vec2(958.999,430.999));
    ivec2 i = ivec2(p);
    vec2 f = fract(p);
    vec4 low = mix(texelFetch(ashlarTex,i,0),texelFetch(ashlarTex,i+ivec2(1,0),0),f.x);
    vec4 high = mix(texelFetch(ashlarTex,i+ivec2(0,1),0),texelFetch(ashlarTex,i+ivec2(1,1),0),f.x);
    return mix(low,high,f.y);
}
float cutDepth(vec2 start, vec2 velocity, float rate, float span) {
    float last = 0.0;
    float h = reliefAt(start).x;
    for (int k = 1; k <= 8; k++) {
        float d = span*float(k)*0.125;
        float gap = reliefAt(start+velocity*d).x-rate*d;
        if (gap < 0.0) { return mix(last,d,h/(h-gap)); }
        last = d;
        h = gap;
    }
    return last;
}

vec3 lampAt(float j) {
    float a = swing(j);
    return lantern(j)-vec3(sin(a),cos(a),0.0)*0.379;
}
vec3 hue() { return vec3(1.0,0.331,0.061); }
vec3 lit(vec3 p, vec3 n, vec3 ray, vec3 albedo, float wet, float metal) {
    vec3 r = reflect(ray,n);
    float rim = pow(sat(1.0+dot(n,ray)),3.0);
    vec3 sky = vec3(0.255,0.396,0.682)*(0.591+0.311*n.y);
    vec3 spec = vec3(0.011,0.023,0.041)*rim;
    float top = sat(dot(r,normalize(vec3(-0.19,0.31,0.91))));
    float edge = smoothstep(0.031,0.531,r.y);
    spec += vec3(0.071,0.147,0.271)*(0.19+0.59*metal+1.31*wet)*edge;
    spec += vec3(0.219,0.371,0.731)*pow(top,51.0)*wet;
    vec3 c = albedo*sky+spec*(0.071+0.79*rim+0.37*wet);
    for (int k = 0; k<3; k++) {
        float j = float(k);
        vec3 l = lampAt(j)-p;
        float s = max(dot(l,l),0.001);
        vec3 key = l*inversesqrt(s);
        float shine = pow(sat(dot(r,key)),29.0+117.0*metal);
        vec3 gold = hue()*(1.71*flame(j)/(0.139+s+0.073*s*s));
        c += gold*(albedo*sat(dot(key,n))+vec3(shine*(0.391+1.31*wet+0.19*metal)));
    }
    vec3 street = vec3(-4.29,2.45,2.67)-p;
    float invD = 1.0/(0.48+dot(street,street));
    vec3 soft = hue()*lamps*invD;
    c += soft*(albedo*(0.45+1.21*sat(dot(n,normalize(street))))+vec3(0.071*rim));
    vec3 slit = vec3(1.041,2.841,11.69)-p;
    c += hue()*(0.317*wet+0.41*metal)*pow(sat(dot(r,normalize(slit))),23.0)*bell(slit.x*0.77);
    return c;
}

// Wet banks slope into heather below the mountain line. A cut through
// the ground leaves room for the chamber, then closes at both ends.
float braidHeight(vec2 q) {
    float bank = smoothstep(5.61,10.71,abs(q.x));
    float glen = smoothstep(4.36,28.0,abs(q.x));
    float shelf = smoothstep(4.48,7.16,abs(q.x))*(1.0-smoothstep(3.71,8.61,abs(q.y-12.09)));
    float peat = noise2(q*0.133)+0.37*noise2(q*0.273);
    float rolling = 0.85+0.91*noise2(q*0.058+vec2(8.8,2.88));
    return 0.667+0.224*smoothstep(40.1,41.93,abs(q.y-6.0))+0.286*bank+1.43*bank*peat+1.97*shelf+glen*rolling*(1.791*noise2(q*0.093)+0.321);
}

float bankGap(vec3 p) {
    float outside = max(abs(p.x)-5.61,abs(p.z-6.0)-41.94);
    return max(p.y-braidHeight(p.xz),-outside);
}

vec4 moors(vec3 eye, vec3 ray, vec4 hit) {
    if (eye.y>7.78 && ray.y>=0.0) { return hit; }
    float d = 0.0;
    if (eye.y>7.78) { d = (eye.y-7.78)/max(0.0001,-ray.y); }
    for (int i = 0; i<128; i++) {
        if (d >= hit.a || d >= 54.0) { return hit; }
        vec3 p = eye+ray*d;
        if (p.y>7.8 && ray.y>=0.0) { return hit; }
        float gap = bankGap(p);
        if (gap<0.006+0.0015*d) {
            vec2 e = vec2(0.087,0.0);
            vec2 bGrad = vec2(0.0);
            for (int bi = 0; bi < 4; bi++) {
                vec2 off = (bi == 0) ? -e : ((bi == 1) ? e : ((bi == 2) ? -e.yx : e.yx));
                float bv = braidHeight(p.xz+off);
                if (bi < 2) { bGrad.x += (bi == 0) ? bv : -bv; } else { bGrad.y += (bi == 2) ? bv : -bv; }
            }
            vec3 n = normalize(vec3(bGrad.x,0.174,bGrad.y));
            // Heather grows in wind-combed drifts. Fade the wet grit with distance.
            vec2 drift = p.xz*vec2(0.43,0.21)+vec2(0.27*p.y);
            float tufts = fbm(p.xz*vec2(3.97,1.43)+vec2(0.72*p.y));
            float bands = noise2(drift*vec2(1.6,4.51)+vec2(p.y*2.33,1.43*tufts));
            float brush = 0.56*fbm(drift+vec2(3.49,1.11))+0.25*bands+0.19*tufts;
            float bed = noise2(drift*0.51+vec2(5.61,8.11));
            float scree = smoothstep(0.49,0.75,0.51*bed+0.39*brush+1.98*(1.0-n.y));
            vec3 earth = mix(vec3(0.044,0.053,0.034),vec3(0.253,0.11,0.159),smoothstep(0.31,0.62,brush));
            vec3 albedo = mix(earth,vec3(0.181,0.203,0.237),scree);
            float grit = (mineral(0.41*p.xz).x-0.5)*(1.0-smoothstep(2.0,23.0,d));
            float rain = sq(sat(brush+0.5*grit));
            float sunset = smoothstep(0.137,0.83,dot(n,normalize(vec3(0.49,0.173,0.809))));
            vec3 c = albedo*(vec3(0.19,0.31,0.55)*(0.29+0.71*n.y)+hue()*sunset*0.53);
            c *= 0.12+0.79*tufts+0.38*bands+0.63*grit;
            c += vec3(0.041,0.086,0.124)*rain*weather;
            c += vec3(0.157,0.079,0.054)*smoothstep(0.51,0.72,tufts)*bands*sunset;
            float seam = smoothstep(5.97,7.2,abs(p.x));
            c *= mix(0.41+0.59*seam,1.0,smoothstep(41.71,44.39,abs(p.z-6.0)));
            float mist = smoothstep(7.0,48.0,d)*(0.31+0.41*weather);
            c = mix(c,vec3(0.032,0.056,0.102),mist);
            // Match the valley at the far limit and feather grazing hillside silhouettes.
            float fade = smoothstep(18.0,54.0,d);
            fade = max(fade,smoothstep(74.0,127.0,float(i)));
            if (fade>0.0) { c = mix(c,vista(ray),fade); }
            return vec4(c,d);
        }
        d += 0.295*gap;
    }
    return hit;
}

// The chamber opens onto a stepped landing and a second pair of mitre
// gates. Keep the nearest solid in ray units, including in the mirror.
vec4 outerLock(vec3 eye, vec3 ray, vec4 hit) {
    if (eye.y > 2.71 && ray.y >= 0.0) { return hit; }
    float depth = hit.a;
    float tag = -1.0;
    vec3 normal = vec3(0.0);
    vec3 grainU = vec3(1.0,0.0,0.0);
    vec3 grainV = vec3(0.0,1.0,0.0);
    vec3 local = vec3(0.0);
    vec3 unitBox = vec3(0.0);
    float wickIndex = 0.0;
    for (int hand = 0; hand < 2; hand++) {
        float side = 2.0*float(hand)-1.0;
        // Each leaf and its handrails share a frame. The other sections
        // are square to the channel, including the lantern standards.
        for (int partGroup = 0; partGroup < 8; partGroup++) {
            vec3 origin = vec3(0.0);
            vec3 u = vec3(side,0.0,0.0);
            vec3 v = vec3(0.0,1.0,0.0);
            vec3 w = vec3(0.0,0.0,1.0);
            vec3 lo = vec3(2.08,-1.56,-36.08);
            vec3 hi = vec3(6.66,2.23,48.08);
            int parts = 12;
            if (partGroup == 1) {
                origin.z = -11.39;
                u = vec3(0.98006658*side,0.0,-0.19866933);
                w = vec3(0.19866933*side,0.0,0.98006658);
                lo = vec3(-0.04,-0.94,-0.391);
                hi = vec3(6.01,2.45,0.391);
                parts = 22;
            } else if (partGroup == 7) {
                // The closing walls face each other across the valley.
                if (side*(eye.z-6.0)+max(0.0,side*ray.z*depth) < 39.99) { continue; }
                origin.z = 6.0;
                w.z = side;
                lo = vec3(-6.66,-1.56,39.99);
                hi = vec3(6.66,2.66,42.07);
                parts = 41;
            } else if (partGroup >= 2) {
                float z = 15.76+13.52*float(partGroup-4);
                float y = 2.083;
                if (partGroup == 2) { z = -24.47; }
                if (partGroup == 3) { z = -10.95; y = 2.363; }
                origin = vec3(side*4.54,y,z);
                lo = vec3(-0.225,-1.42,-0.225);
                hi = vec3(0.225,0.331,0.225);
                parts = 5;
            }
            vec3 rel = eye-origin;
            vec3 o = vec3(dot(rel,u),rel.y,dot(rel,w));
            vec3 d = vec3(dot(ray,u),ray.y,dot(ray,w));
            vec3 inv = (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.00000001));
            vec3 t0 = (lo-o)*inv;
            vec3 t1 = (hi-o)*inv;
            vec3 enter = min(t0,t1);
            vec3 leave = max(t0,t1);
            float first = max(0.0,max(enter.x,max(enter.y,enter.z)));
            if (first >= min(depth,min(leave.x,min(leave.y,leave.z)))) { continue; }
            for (int k = 0; k < parts; k++) {
                vec3 c = vec3(0.0);
                vec3 b = vec3(0.0);
                float kind = 0.0;
                vec3 rod = u;
                vec3 up = v;
                vec3 localEye = o;
                vec3 reciprocal = inv;
                if (partGroup == 0) {
                    // Bank, coping and backing course against the old walls.
                    if (k == 0) { c = vec3(5.41,-0.24,-19.32); b = vec3(1.24,1.3,16.74); }
                    if (k == 1) { c = vec3(5.41,-0.135,30.33); b = vec3(1.24,1.405,17.73); }
                    if (k == 2) { c = vec3(5.94,-0.135,5.01); b = vec3(0.71,1.405,7.82); }
                    if (k == 3) { c = vec3(4.356,1.073,-19.32); b = vec3(0.231,0.057,16.74); }
                    if (k == 4) { c = vec3(4.356,1.283,30.33); b = vec3(0.231,0.057,17.73); }
                    if (k == 5) { c = vec3(4.79,0.23,-3.137); b = vec3(0.65,1.708,0.613); }
                    if (k == 6) { c = vec3(4.79,0.39,13.21); b = vec3(0.65,1.818,0.636); }
                    if (k == 7) { c = vec3(4.611,0.16,-12.29); b = vec3(0.638,1.53,0.594); }
                    if (k == 8) { c = vec3(4.32,-0.413,-1.47); b = vec3(0.164,1.06,1.13); }
                    if (k > 8 && side > 0.0) { break; }
                    if (k == 9) { c = vec3(3.303,-0.31,-6.74); b = vec3(1.21,1.129,2.696); }
                    if (k == 10) { c = vec3(3.303,-0.25,-9.681); b = vec3(1.21,1.19,0.275); }
                    if (k == 11) { c = vec3(3.303,-0.19,-10.292); b = vec3(1.21,1.25,0.372); }
                } else if (partGroup == 1) {
                    // Oak boards and paired horizontal walers. Keep the
                    // iron straps and the raking brace proud of both faces.
                    kind = 1.0;
                    if (k == 0) { c = vec3(2.149,0.39,0.0); b = vec3(2.141,1.236,0.122); }
                    if (k >= 1 && k <= 3) {
                        c = vec3(2.15,0.171+0.687*float(k-1),0.0);
                        b = vec3(2.137,0.089,0.245);
                        kind = 2.0;
                    }
                    if (k == 4 || k == 5) {
                        // Capstan balance beams run back over the hinges.
                        c = vec3(2.259,1.723,0.0);
                        b = vec3(2.263,0.081,0.31);
                        if (k == 5) { c = vec3(4.53,1.862,0.0); b = vec3(1.461,0.105,0.128); }
                        kind = 2.0;
                    }
                    if (k >= 6 && k <= 9) {
                        c = vec3(0.103+1.334*float(k-6),0.554,0.0);
                        b = vec3(0.079,1.158,0.282);
                        kind = 3.0;
                    }
                    if (k == 10 || k == 11) {
                        float tilt = 0.336;
                        rod = cos(tilt)*u+sin(tilt)*v;
                        up = cos(tilt)*v-sin(tilt)*u;
                        vec3 pivot = vec3(2.143,0.816,0.0);
                        vec3 a = o-pivot;
                        localEye = vec3(dot(a.xy,vec2(cos(tilt),sin(tilt))),dot(a.xy,vec2(-sin(tilt),cos(tilt))),a.z);
                        vec3 slope = vec3(dot(ray,rod),dot(ray,up),d.z);
                        reciprocal = (2.0*step(vec3(0.0),slope)-vec3(1.0))/max(abs(slope),vec3(1e-8));
                        c = vec3(0.0,0.0,0.187*float(2*k-21));
                        b = vec3(2.075,0.081,0.082);
                        kind = 2.0;
                    }
                    if (k >= 12) {
                        c = vec3(0.09+0.578*float(k-12),2.08,-0.206);
                        b = vec3(0.023,0.329,0.023);
                        if (k >= 20) {
                            c = vec3(2.113,2.091+0.306*float(k-20),-0.206);
                            b = vec3(2.049,0.026,0.026);
                        }
                        kind = 3.0;
                    }
                } else if (partGroup == 7) {
                    // The stone headwall returns into the bank on both sides.
                    // The grilles sit behind its face, ahead of the dark throat.
                    kind = 5.0;
                    if (k == 0) { c = vec3(0.0,0.168,40.962); b = vec3(4.51,1.708,0.766); }
                    if (k == 1) { c = vec3(0.0,0.164,41.805); b = vec3(4.51,1.704,0.255); }
                    if (k == 2) { c = vec3(0.0,1.929,41.078); b = vec3(4.561,0.072,0.975); }
                    if (k == 3 || k == 4) {
                        c = vec3(5.552*float(2*k-7),0.039,41.302);
                        b = vec3(1.068,1.579,0.758);
                    }
                    if (k == 5 || k == 6) {
                        c = vec3(5.552*float(2*k-11),1.663,41.269);
                        b = vec3(1.098,0.07,0.79);
                    }
                    if (k >= 7 && k < 15) {
                        float pier = 1.34*float(2*((k-7)%4)-3);
                        c = vec3(pier,0.218,40.29);
                        b = vec3(0.211,1.755,0.241);
                        if (k >= 11) { c = vec3(pier,2.08,40.422); b = vec3(0.294,0.113,0.408); }
                    }
                    if (k >= 15) {
                        kind = 3.0;
                        if (k < 17) {
                            c = vec3(0.0,2.293+0.311*float(k-15),40.517);
                            b = vec3(4.04,0.027,0.032);
                        } else if (k < 24) {
                            c = vec3(1.34*float(k-20),2.31,40.517);
                            b = vec3(0.041,0.34,0.041);
                        } else if (k < 39) {
                            float slot = 2.68*float((k-24)/5-1)+0.34*float((k-24)%5-2);
                            c = vec3(slot,0.521,40.591);
                            b = vec3(0.042,1.122,0.047);
                        } else {
                            c = vec3(0.0,0.541+0.614*float(k-39),40.521);
                            b = vec3(3.883,0.052,0.039);
                        }
                    }
                } else {
                    kind = 3.0;
                    if (k == 0) { c.y = -0.794; b = vec3(0.043,0.621,0.043); }
                    if (k == 1) { c.y = -0.233; b = vec3(0.162,0.049,0.162); }
                    if (k == 2) { b = vec3(0.136,0.192,0.136); kind = 4.0; }
                    if (k == 3) { c.y = 0.228; b = vec3(0.184,0.043,0.184); }
                    if (k == 4) { c.y = 0.291; b = vec3(0.096,0.033,0.096); }
                }
                vec3 a0 = (c-b-localEye)*reciprocal;
                vec3 a1 = (c+b-localEye)*reciprocal;
                vec3 nearT = min(a0,a1);
                vec3 farT = max(a0,a1);
                float start = max(nearT.x,max(nearT.y,nearT.z));
                float stop = min(depth,min(farT.x,min(farT.y,farT.z)));
                if (start < 0.0001 || start >= stop) { continue; }
                vec3 n = rod;
                if (nearT.y > nearT.x) { n = up; }
                if (nearT.z > max(nearT.x,nearT.y)) { n = w; }
                if (partGroup == 7 && k == 0) {
                    // Subtract a vaulted passage from the slab. Inside the
                    // opening, solve for the nearer reveal or curved soffit.
                    vec2 q = o.xy+d.xy*start;
                    q -= vec2(2.68*clamp(floor(q.x/2.68+0.5),-1.0,1.0),0.59);
                    float radius = 0.97;
                    if (sq(q.x)+sq(max(0.0,q.y)) < sq(radius)) {
                        vec2 exitQ = q+d.xy*(stop-start);
                        if (sq(exitQ.x)+sq(max(0.0,exitQ.y)) < sq(radius)) { continue; }
                        float signX = 2.0*step(0.0,d.x)-1.0;
                        float span = (signX*radius-q.x)*inv.x;
                        if (q.y+d.y*span <= 0.0) {
                            n = -signX*u;
                        } else {
                            float a = dot(d.xy,d.xy);
                            float crossQ = q.x*d.y-q.y*d.x;
                            float root = sqrt(max(0.0,sq(radius)*a-sq(crossQ)));
                            span = (root-dot(q,d.xy))/max(a,1e-16);
                            vec2 radial = q+d.xy*span;
                            n = -(radial.x*u+radial.y*v)/radius;
                        }
                        start += span;
                        if (start >= stop) { continue; }
                    }
                }
                depth = start;
                tag = kind;
                normal = n*(1.0-2.0*step(0.0,dot(ray,n)));
                grainU = rod;
                grainV = up;
                local = (localEye-c)+vec3(dot(rod,ray),dot(up,ray),d.z)*start;
                unitBox = local/b;
                wickIndex = float(partGroup)+side;
            }
        }
    }
    if (tag < 0.0) { return hit; }
    vec3 p = eye+depth*ray;
    vec3 n = normal;
    vec3 tint = vec3(0.0);
    float wet = 0.0;
    float metal = 0.0;
    float ao = 1.0;
    if (tag == 4.0) {
        vec3 frame = abs(unitBox);
        float pane = min(frame.x,frame.z);
        float fret = 1.0-smoothstep(0.033,0.067,abs(pane-0.55+0.15*unitBox.y));
        float rim = smoothstep(0.78,0.94,max(frame.y,pane));
        float wick = bell(length(vec2(pane,0.71*unitBox.y))*4.11);
        float rain = noise2(vec2(p.x+p.z,p.y)*63.1);
        vec3 glass = mix(vec3(0.891,0.237,0.029),vec3(1.0,0.751,0.331),rain);
        return vec4(glass*flame(wickIndex)*(0.54+5.93*wick)*(1.0-0.91*rim)*(1.0-0.66*fret),depth);
    }
    if (tag == 0.0 || tag == 5.0) {
        // Turn the weathered ashlar back on itself between courses,
        // leaving the splash line fixed to the lock water level.
        vec3 across = vec3(0.0,0.0,1.0);
        vec3 rise = vec3(0.0,1.0,0.0);
        if (abs(normal.z) > 0.9) { across = vec3(1.0,0.0,0.0); }
        if (abs(normal.y) > 0.9) { rise = vec3(1.0,0.0,0.0); }
        vec2 st = vec2(dot(across,p),dot(rise,p));
        if (abs(normal.z) > 0.9) { st.x += 6.53; }
        if (abs(normal.y) > 0.9) { st.y += 6.57-10.36*step(0.0,st.y); }
        if (tag == 5.0 && abs(normal.z) < 0.001) {
            if (normal.y < -0.001 && p.y < 1.61 && abs(p.x) < 3.89) {
                across = vec3(0.0,0.0,1.0);
                rise = vec3(normal.y,-normal.x,0.0);
                st = vec2(p.z,2.1+atan(normal.x,-normal.y));
            } else if (abs(normal.y) > 0.9) {
                across = vec3(1.0,0.0,0.0);
                rise = vec3(0.0,0.0,sign(p.z-6.0));
                st = vec2(p.x+6.53,abs(p.z-6.0)-39.21);
            }
        }
        float repeatU = fract((st.x+0.21)/25.8);
        st.x = 12.9-abs(25.8*repeatU-12.9);
        if (repeatU > 0.5) { across = -across; }
        vec2 texel = vec2(28.0,81.0)+st*70.0;
        vec4 stone = reliefAt(texel);
        vec2 du = vec2(0.894,0.0);
        vec2 chisel = vec2(reliefAt(texel+du).x-reliefAt(texel-du).x,reliefAt(texel+du.yx).x-reliefAt(texel-du.yx).x);
        vec4 m = mineral(st*0.67);
        vec4 s = mineral(st*3.19);
        vec2 bump = chisel*32.61+vec2(s.x-0.50,s.y-0.49)*0.891;
        n = normalize(normal+bump.x*across+bump.y*rise);
        float seed = stone.w;
        float splash = smoothstep(level()+0.05,level()+0.85,p.y);
        float moss = stone.z*(0.571+0.416*weather);
        tint = mix(vec3(0.042,0.044,0.056),vec3(0.268,0.27,0.289),sat(0.75*s.x+0.65*m.y-0.42+0.42*seed));
        tint = mix(tint,vec3(0.24,0.23,0.17),smoothstep(0.62,0.88,fract(seed*7.41)*0.6+m.z*0.4)*0.35);
        tint = mix(tint,vec3(0.166,0.221,0.016)*(0.55+1.15*sq(s.y)),moss);
        ao = (0.281+0.719*stone.y)*(0.489+0.671*seed)*(0.51+0.78*s.w)*(0.52+0.48*splash);
        wet = sat((m.x-0.38)*2.5+0.48+0.32*normal.y+0.28*(s.w-0.5)+0.336*(1.0-splash));
        if (tag == 5.0 && abs(normal.z) > 0.9 && abs(abs(p.z-6.0)-40.196) < 0.01) {
            // The joints in the dressed stone arch radiate from its spring line.
            vec2 q = vec2(p.x-2.68*clamp(floor(p.x/2.68+0.5),-1.0,1.0),p.y-0.59);
            float r = length(q);
            float band = (1.0-smoothstep(1.211,1.252,r))*smoothstep(-0.02,0.0,q.y);
            float angle = atan(q.x,max(q.y,0.001))*4.138+0.5;
            float joint = smoothstep(0.017,0.103,0.5-abs(fract(angle)-0.5));
            float face = 0.91+0.42*hashCell(ivec2(vec2(floor(angle),floor(p.x/2.68+0.5))));
            tint = mix(tint,vec3(0.192,0.207,0.241)*face*(0.52+0.88*s.x),band);
            ao = mix(ao,(0.17+0.71*joint)*(0.57+0.81*s.w),band);
        }
        if (normal.y > 0.9) {
            float film = smoothstep(0.414,0.56,0.51*m.x+0.41*m.y+0.13*s.y);
            n = normalize(mix(n,normal,0.78*film));
            ao *= 0.82-0.289*film;
            wet = max(wet,film);
        }
    } else {
        vec2 uv = local.xy;
        if (tag == 2.0) { uv = local.yx; }
        vec4 oak = mineral(uv+vec2(0.39*p.x,0.12*p.z));
        vec4 grit = mineral(uv*5.79);
        float edge = max(abs(unitBox.y),abs(unitBox.x));
        float chip = smoothstep(0.98,0.998,edge);
        tint = mix(vec3(0.037,0.019,0.011),vec3(0.231,0.127,0.071),smoothstep(0.291,0.717,oak.z));
        ao = 0.57+0.79*grit.w;
        wet = smoothstep(0.27,0.91,oak.x+oak.y*0.49);
        n = normalize(normal+grainU*(oak.z-0.5)*0.37+grainV*(grit.y-0.5)*0.23);
        if (tag == 1.0) {
            float board = (local.x+2.141)*5.138;
            float seam = fract(board)-0.5;
            float bevel = smoothstep(0.428,0.494,abs(seam));
            ao *= (1.0-0.81*bevel)*(0.53+0.68*hashCell(ivec2(vec2(floor(board),sign(p.x)))));
            n = normalize(n+grainU*sign(seam)*bevel*0.47);
        }
        if (tag == 3.0) {
            float rust = smoothstep(0.52,0.721,oak.y*0.591+grit.y*0.32+grit.w*0.111);
            tint = mix(vec3(0.021,0.027,0.039),vec3(0.437,0.137,0.011),rust);
            metal = 1.0;
            vec2 bolt = vec2(local.x,fract(local.y*4.71)*0.211-0.105);
            float stud = 1.0-smoothstep(0.014,0.023,length(bolt));
            n = normalize(n+stud*(bolt.x*grainU+bolt.y*grainV)*35.0);
            ao *= 1.0-0.81*bell(173.0*(length(bolt)-0.021));
        }
        tint += vec3(0.048,0.068,0.081)*chip;
        ao *= 0.52+0.48*smoothstep(level(),level()+0.47,p.y);
    }
    vec3 color = lit(p,n,ray,tint,wet,metal)*ao;
    vec3 reflected = reflect(ray,n);
    for (int hand = 0; hand < 2; hand++) {
        float s = 2.0*float(hand)-1.0;
        float z = 15.76+13.52*clamp(round((p.z-15.76)/13.52),0.0,2.0);
        float y = 2.083;
        float j = 4.0+round((z-15.76)/13.52);
        if (p.z < 2.405) { z = -10.95; y = 2.363; j = 3.0; }
        if (p.z < -17.71) { z = -24.47; y = 2.083; j = 2.0; }
        vec3 delta = vec3(4.54*s,y,z)-p;
        float r2 = max(0.001,dot(delta,delta));
        vec3 dir = delta*inversesqrt(r2);
        float bright = flame(j+s)*(1.0-smoothstep(4.71,6.73,abs(delta.z)));
        vec3 light = hue()*(2.41*bright/(0.139+r2+0.063*r2*r2));
        float spec = pow(sat(dot(reflected,dir)),29.0+117.0*metal);
        color += light*(tint*(0.19+1.41*sat(dot(n,dir)))+vec3(spec*(0.391+1.31*wet+0.19*metal)));
        if (tag == 0.0 && normal.y > 0.9) {
            float glimmer = pow(sat(dot(reflected,dir)),73.0);
            color += hue()*bright*wet*glimmer*0.64;
        }
    }
    if (abs(p.z-6.0) > 40.19 && abs(p.x) < 3.89 && p.y < 1.61) {
        // Light falls away rapidly beneath the coping, behind the ironwork.
        float recess = smoothstep(40.196,41.55,abs(p.z-6.0));
        color *= 1.0-0.941*recess*(1.0-smoothstep(41.61,41.98,abs(p.z-6.0)));
    }
    return vec4(color,depth);
}

vec4 solidsAt(vec3 eye, vec3 ray, float limit, vec3 record) {
    vec3 hit = record;
    if (hit.y<0.0) {
        if (ray.y>0.0) {
            vec3 slot = eye+ray*((11.97-eye.z)/max(ray.z,0.0001));
            if (eye.z<11.97 && ray.z>0.0 && abs(slot.x-1.041)<0.109 && slot.y<4.29) { return vec4(vec3(1.347,0.453,0.073)*bell((slot.y-3.51)*1.39),limit); }
        }
        return vec4(vista(ray),limit);
    }
    vec3 p = eye+hit.x*ray;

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

    vec3 n = normal;
    vec3 albedo = vec3(0.0);
    float metal = 0.0;
    float wet = 0.0;
    float ao = 1.0;
    vec2 uv = q.xy;
    if (abs(st.y)>0.99991) { uv = q.xz; }
    if (abs(st.x)>0.99991) { uv = q.zy; }
    vec4 m = mineral(uv+vec2(7.733*float(i)));
    vec4 s = mineral(uv*5.79);
    if (key==4.0) {
        float j = float(i/9-11);
        float core = bell(length(vec2(st.x+st.z*0.43,st.y*0.71))*4.113);
        vec3 glass = mix(vec3(0.891,0.237,0.029),vec3(1.0,0.751,0.331),m.y);
        vec3 frame = abs(st);
        float lip = min(max(frame.x,frame.y),min(max(frame.x,frame.z),max(frame.y,frame.z)));
        float rain = smoothstep(0.469,0.744,m.x+0.182*s.w);
        vec3 wick = glass*(0.32+5.93*core+0.277*rain)*(1.0-0.87*smoothstep(0.59,0.914,lip));
        float pane = min(frame.x,frame.z);
        float fret = 1.0-smoothstep(0.033,0.067,abs(pane-0.55+0.15*st.y));
        return vec4(wick*flame(j)*(1.0-0.567*fret),hit.x);
    }
    if (key == 3.0) {
        vec2 pos = vec2(p.z, p.y);
        vec3 h = vec3(0.0, 0.0, 1.0);
        vec3 j = vec3(0.0, 1.0, 0.0);
        if (abs(n.y) > 0.9) { pos = p.zx; j = vec3(1.0, 0.0, 0.0); }
        if (abs(n.z) > 0.9) { pos = p.xy; h = vec3(1.0, 0.0, 0.0); }
        if (abs(n.y)>0.9) { pos.y += 4.73-8.33*step(0.0,pos.y); }
        if (abs(n.z)>0.9) { pos.x += 5.21; }
        if (pos.x < -0.36) { pos.x = -0.72-pos.x; h = -h; }
        vec2 stoneloc = vec2(28.0,81.0)+pos*70.0;
        vec2 velocity = vec2(dot(h,ray),dot(j,ray))*70.0;
        float rate = max(0.13,-dot(normal,ray));
        float span = min(min(0.061/rate,hit.z),limit-hit.x);
        float retreat = cutDepth(stoneloc,velocity,rate,span);
        hit.x += retreat;
        p += ray*retreat;
        stoneloc += velocity*retreat;
        vec4 stone = reliefAt(stoneloc);
        vec2 stepUV = vec2(0.894,0.0);
        vec2 chisels = vec2(reliefAt(stoneloc+stepUV).x-reliefAt(stoneloc-stepUV).x,
                            reliefAt(stoneloc+stepUV.yx).x-reliefAt(stoneloc-stepUV.yx).x);
        float mortar = stone.y;
        float seed = stone.w;
        float seed2 = fract(seed*7.41);
        float moss = stone.z;
        vec2 spot = (stoneloc-vec2(28.0,81.0))/70.0;
        m = mineral(spot*0.67);
        s = mineral(spot*3.19);
        vec2 g = chisels*32.61+vec2(s.x-0.50,s.y-0.49)*0.891;
        n = normalize(n+g.x*h+g.y*j);
        vec3 darkGranite = vec3(0.042, 0.044, 0.056);
        vec3 paleGranite = vec3(0.268, 0.27, 0.289);
        vec3 lichenTint = vec3(0.24, 0.23, 0.17);
        albedo = mix(darkGranite, paleGranite, sat(s.x * 0.75 + m.y * 0.65 - 0.42 + 0.42 * seed));
        albedo = mix(albedo, lichenTint, smoothstep(0.62, 0.88, seed2 * 0.6 + m.z * 0.4) * 0.35);
        albedo = mix(albedo, vec3(0.166, 0.221, 0.016) * (0.55 + 1.15 * sq(s.y)), moss * (0.571+0.416*weather));
        float splashDark = 0.52 + 0.48 * smoothstep(level() + 0.05, level() + 0.85, p.y);
        ao = (0.281 + 0.719 * mortar) * (0.489 + 0.671 * seed) * (0.51 + 0.78 * s.w) * splashDark;
        wet = sat((m.x - 0.38) * 2.5 + 0.48 + 0.32 * normal.y + 0.28 * (s.w - 0.5) + (1.0 - splashDark) * 0.7);
    } else {
        float grain = m.z;
        if (key==1.0) { grain = mineral(uv.yx).z; }
        albedo = mix(vec3(0.037,0.019,0.011),vec3(0.231,0.127,0.071),smoothstep(0.291,0.717,grain));
        ao = 0.57+0.79*s.w;
        wet = smoothstep(0.27,0.91,m.x+m.y*0.49);
        n = normalize(normal+u.xyz*(grain-0.5)*0.37+v.xyz*(s.y-0.5)*0.23);
        if (key==2.0) {
            metal = 1.0;
            float rust = smoothstep(0.52,0.721,m.y*0.591+s.y*0.32+s.w*0.111);
            albedo = mix(vec3(0.021,0.027,0.039),vec3(0.437,0.137,0.011),rust);
            if (size.y>1.0) {
                vec2 bolt = vec2(abs(uv.x)-0.041,fract(uv.y*4.71)*0.211-0.105);
                float cap = 1.0-smoothstep(0.011,0.019,length(bolt));
                n = normalize(n+cap*(bolt.x*u.xyz+bolt.y*v.xyz)*61.0);
                ao *= 1.0-0.81*bell(173.0*(length(bolt)-0.021));
            }
        }
    }
    vec3 c = lit(p,n,ray,albedo,wet,metal)*ao;
    if (key==3.0) {
        float shade = bell((p.x+4.461)*3.77)*smoothstep(0.681,0.921,p.y);
        c *= 1.0-0.19*shade;
        if (p.x>3.91) {
            float runoff = smoothstep(0.41,0.78,mix(mineral(vec2(p.z*0.81,p.y*0.138)).z,mineral(vec2(p.z*0.56+0.059*m.x,p.y*0.491)).z,0.57*vistaMotion()));
            float side = smoothstep(1.32,3.17,p.y+runoff);
            c += vec3(0.091,0.129,0.168)*side*(0.39+0.72*s.x)*sat(0.48+n.y);
            c = mix(c,vec3(0.107,0.124,0.017)*(0.24+1.31*s.y),0.69*side*runoff);
            float crossLight = bell((p.y-1.539)*0.957)*bell((p.z-8.47)*0.421);
            c += hue()*lamps*crossLight*(0.049+0.211*runoff)*sq(s.w+0.671*sat(n.y));
        }
        if (normal.y>0.9) {
            float puddle = smoothstep(0.414,0.56,0.51*m.x+0.41*m.y+0.13*s.y);
            c *= 0.68-0.331*puddle;
            vec3 forward = reflect(ray,normalize(vec3(0.33*(s.y-0.5),1.0,0.48*(m.y-0.5))));
            for (int k = 0; k<3; k++) {
                vec3 keyDir = normalize(lampAt(float(k))-p);
                float d = dot(keyDir,forward);
                c += hue()*(0.156*pow(sat(d),69.71)+1.581*pow(sat(d),191.1))*puddle;
            }
            float heat = bell((p.x+3.61)*3.1)*smoothstep(3.16,7.871,p.z);
            c += vec3(0.021,0.039,0.061)*puddle+hue()*lamps*heat*puddle*sq(s.w)*0.876;
            c *= 1.0-0.51*bell((p.x+3.428)*2.5)*bell((p.z-3.965)*2.43);
        } else {
            float leak = sq(sat((p.z-1.17)/8.71))*bell((p.y-1.611)*0.97);
            c += hue()*lamps*(0.041+0.381*s.w)*leak*sq(sat(m.y+s.x-0.571));
        }
    }
    if (key<3.0 && p.z>10.49) {
        float wetEdge = exp(-min(max(edge.x,edge.y),min(max(edge.y,edge.z),max(edge.z,edge.x)))*73.0);
        c += vec3(0.011,0.018,0.029)*(0.19+1.41*m.z+1.784*wetEdge);
        float runnel = bell((p.y-1.645-1.311*floor((p.y-0.994)/1.311))*23.1);
        c += vec3(0.081,0.126,0.162)*runnel*(0.24+0.83*s.x)*wet;
    }
    if (p.z>11.37 && p.z<12.53) {
        float crack = abs(p.x-1.041);
        c += hue()*(1.89*bell(crack*43.0)+0.163*bell(crack*6.1))*bell((p.y-3.451)*1.631);
    }
    return vec4(c,hit.x);
}

// Each lintel has its own lip. The lowest outlets feed the wave
// surface and the ballistic particles with the same launch conditions.
vec4 spill(int k, int tier) {
    float wing = 1.0;
    if (k%2==0) { wing = -1.0; }
    float along = 0.834-0.097*wing+0.057*float(tier);
    if (k>=2) { along = 2.42+0.118*wing; }
    if (k>=4) { along = 1.418+0.137*wing; }
    if (k>=6) { along = 2.891+0.051*wing; }
    float lip = 0.703-0.134*float(tier);
    float angle = 0.213+0.011*pressure+0.0017*sin(2.0*tide());
    float y = 1.645+1.311*float(tier);
    float x = 1.041+wing*(0.009+0.021*pressure+cos(angle)*along-sin(angle)*lip);
    float z = 11.97-sin(angle)*along-cos(angle)*lip;
    float v = 0.094+pressure*(0.097+0.063*sin(17.91*float(k)));
    if (tier==0) { v = 0.428+pressure*(0.514+0.257*sin(17.91*float(k))); }
    if (k==8) { x = 1.041; z = 11.281; y = 2.471; }
    return vec4(x,y,z,v);
}
vec4 outlet(int k) { return spill(k,0); }

// Vertical noise is periodic in flight time. The water speeds up
// under gravity and every filament passes continuously through wrap.
float ribbon(float x, float y, float cycle) {
    vec2 p = vec2(x,y);
    vec2 a = floor(p);
    vec2 b = a+vec2(1.0);
    a.y -= cycle*floor(a.y/cycle);
    b.y -= cycle*floor(b.y/cycle);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}
// In a cross-section normal to the lintel, the stream follows
// (height, depth) = (lipY - 4.905*t*t, lipZ - speed*t).
// Either crossing may be visible. Recover the smaller root by product
// to avoid cancellation on steep views, including the linear limit.
vec2 cascadeTimes(vec2 rel, vec2 dir, float speed) {
    if (abs(dir.y)<0.0000001) {
        if (abs(dir.x)<0.0000001) { return vec2(-1.0); }
        return vec2(rel.y/speed,-1.0);
    }
    float h = rel.x*dir.y-rel.y*dir.x;
    float b = speed*dir.x;
    float disc = b*b+19.62*dir.y*h;
    if (disc<0.0) { return vec2(-1.0); }
    float root = sqrt(disc);
    if (b<0.0) { root = -root; }
    float q = b+root;
    if (abs(q)<0.0000001) { return vec2(0.0,-1.0); }
    return vec2(q/(9.81*dir.y),-2.0*h/q);
}

vec3 cascade(vec3 eye, vec3 ray, vec4 hit) {
    float motion = vistaMotion();
    float midZ = 10.932;
    float slope = 0.0;
    float guide = 0.0;
    float waterY = level();
    vec3 stop = eye+ray*hit.w;
    vec3 lo = min(eye,stop);
    vec3 hi = max(eye,stop);
    if (motion<=0.0) {
        if (ray.z<0.01 || eye.z+hit.w*ray.z<8.77) { return hit.rgb; }
        slope = ray.y/ray.z;
        guide = eye.y+slope*(midZ-eye.z);
        if (guide>4.52+abs(slope) || guide<waterY-0.29-abs(slope)) { return hit.rgb; }
    } else if (hit.w<=0.0 || hi.z<8.77 || lo.z>12.20 || hi.y<waterY-0.29 || lo.y>4.52 || hi.x< -3.8 || lo.x>5.9) {
        return hit.rgb;
    }
    float mistCloud = 0.0;
    float veilAcc = 0.0;
    float threadAcc = 0.0;
    vec3 c = hit.rgb;
    float curT = tide();
    float angle = 0.213+0.011*pressure+0.0017*sin(2.0*curT);
    float tilt = motion*sin(angle)/cos(angle);
    float lipDepth = motion*0.027/cos(angle);
    for (int strand = 0; strand < 19; strand++) {
        int tier = 0;
        int k = strand;
        if (strand >= 9) { tier = 1; k = strand-9; }
        if (strand >= 13) { k += 2; }
        if (strand >= 15) { tier = 2; k = strand-15; }
        if (strand >= 17) { k += 4; }
        float baseY = waterY;
        if (tier>0) { baseY = 0.334+1.311*float(tier); }
        if (motion<=0.0) {
            if (tier>0 && (guide<baseY-abs(slope)-0.071 || guide>baseY+1.393+abs(slope))) { continue; }
            if (tier==0 && guide>2.48+abs(slope)) { continue; }
        } else if (hi.y<baseY-0.063) { continue; }
        vec4 p = spill(k,tier);
        float id = float(strand);
        vec2 times = vec2(-1.0);
        vec2 rel = p.yz-eye.yz;
        vec2 dir = ray.yz;
        float speed = p.w;
        float grazing = 0.0;
        int count = 1;
        if (motion<=0.0) {
            float a = p.w*slope;
            float h = p.y-eye.y-slope*(p.z-eye.z);
            float disc = a*a+19.62*h;
            if (disc<=0.0) { continue; }
            times = vec2((a+sqrt(disc))/9.81,-1.0);
        } else {
            if (lo.y>p.y+0.06 || hi.x<p.x-2.17 || lo.x>p.x+2.17) { continue; }
            // Follow each angled crossbar across its full width. Bridge the
            // lip to the wood while keeping the original basin impact point.
            if (k!=8) {
                float wing = tilt;
                if (k%2==0) { wing = -tilt; }
                float duration = sqrt((p.y-baseY)/4.905);
                rel = vec2(rel.x,rel.y+lipDepth+wing*(p.x-eye.x));
                dir = vec2(ray.y,ray.z+wing*ray.x);
                speed += lipDepth/duration;
            }
            times = cascadeTimes(rel,dir,speed);
            grazing = 1.0-smoothstep(0.025,0.14,length(dir));
            count = 2;
            if (grazing>0.0) { count = 3; }
        }
        for (int face = 0; face < count; face++) {
            float floorY = baseY;
            float t = times.x;
            float d = 0.0;
            float coverage = 1.0-grazing;
            if (motion<=0.0) {
                float z = p.z-p.w*t;
                d = (z-eye.z)/ray.z;
                if (t<=0.0) { continue; }
            } else if (face==2) {
                // A ray along the lip sees the stream's cross-section.
                d = (p.x-eye.x)/ray.x;
                vec2 delta = rel-dir*d;
                t = sqrt(max(0.0,delta.x)/4.905);
                float gap = length(delta-vec2(4.905*t*t,speed*t));
                coverage = grazing*(1.0-smoothstep(0.017,0.055+0.043*t,gap));
            } else {
                if (face==1) {
                    t = times.y;
                    if (dir.x>=0.0 && dir.y>0.0) { coverage *= motion; }
                    coverage *= smoothstep(0.0,0.007,abs(times.x-times.y));
                }
                if (t<0.0 || t>0.80 || coverage<=0.0) { continue; }
                vec2 displacement = rel-vec2(4.905*t*t,speed*t);
                d = dot(displacement,dir)/max(dot(dir,dir),0.0000001);
            }
            if (coverage<=0.0 || d<=0.0 || d>hit.w) { continue; }
            float y = p.y-4.905*t*t;
            float fallSpread = 0.094*t;
            if (tier==0) { fallSpread = 0.274*t; }
            float span = 0.436+fallSpread+0.104*cos(id*5.31);
            if (k>5) { span = 0.097+fallSpread; }
            if (k==2 || k==3) { span += 0.132; }
            float x = (eye.x+ray.x*d-p.x)/span;
            if (abs(x)>2.4) { continue; }
            float wavelet = 0.043*sin(6.11*x+id+curT*3.0)+0.019*sin(22.31*x+4.0*curT);
            floorY += wavelet;
            if (y<floorY) { continue; }
            float aboveWater = (y - floorY) * 1.91;
            float puff = noise2(vec2(x * 2.4 + 0.24 * sin(curT * 2.0 + id), aboveWater * 3.8 + 0.48 * cos(curT * 3.0)));
            float mistStrength = 1.0;
            if (tier>0) { mistStrength = 0.31; }
            mistCloud += coverage*(mistStrength*bell(aboveWater * (1.35 - 0.92 * puff)) * bell(x * 0.72) * (0.27 + 0.73 * puff));

            float u = x+0.023*sin(13.17*t+id+2.0*curT)+0.041*t*cos(3.0*curT+7.87*x);
            float bank = 1.0-smoothstep(0.061,1.09,abs(u));
            float lane = 12.4*u+id*17.44;
            float fall = t*0.431-fract(time);
            float run = ribbon(lane*0.763,fall*11.0,11.0);
            float spine = noise2(vec2(lane*0.591,id+1.314*t));
            float thread = ribbon(lane*1.67+0.461*run,fall*19.0,19.0);
            float drops = ribbon(lane*2.17+0.38*thread,fall*53.0,53.0);
            float env = bank*(0.064+0.936*smoothstep(0.397,0.723,spine+0.371*(run-0.5)));
            float splash = bell((y-2.87)*6.71)*step(3.319,p.y)+bell((y-1.57)*5.44)*step(2.117,p.y);
            float aerated = smoothstep(0.312,0.773,0.54*thread+0.46*run+0.29*(spine-0.49));
            float spray = smoothstep(floorY,floorY+0.061,y);
            veilAcc += coverage*(env*(0.023+0.167*aerated+0.123*t)*spray);
            threadAcc += coverage*(env*(0.079*aerated+0.263*sq(thread)+0.931*pow(drops,5.0)+0.178*exp(-9.17*t))*spray);
            float crash = (1.0-smoothstep(0.0,0.157,y-floorY))*bank;
            float lip = (1.0-smoothstep(0.0,0.043,p.y-y))*bank;
            threadAcc += coverage*((crash*0.51+lip*0.641)*sq(drops+0.21*thread));
            float shelf = bell((y-floorY)*13.71)*bank;
            threadAcc += coverage*(shelf*(0.239+0.467*sq(drops))*(0.41+0.74*run));
            mistCloud += coverage*(0.693*shelf*(0.41+thread));
            mistCloud += coverage*(splash*bell(x*1.061)*puff*0.431+0.453*crash*(0.36+run));
        }
    }
    vec3 mistTint = vec3(0.29, 0.45, 0.63) + hue() * 0.12 * lamps;
    vec3 bounced = vec3(0.0);
    if (motion<1.0 && ray.z>=0.01 && eye.z<midZ && stop.z>=8.77) {
        float along = eye.x+ray.x*(midZ-eye.z)/ray.z;
        guide = eye.y+(ray.y/ray.z)*(midZ-eye.z);
        bounced = hue()*lamps*bell((along-1.041)*1.31)*bell((guide-2.731)*1.417);
    }
    if (motion>0.0) {
        // Test the amber glow against the same visible segment as the water.
        vec3 slit = vec3(1.041,2.731,midZ)-eye;
        float along = dot(slit,ray);
        vec3 delta = (slit-along*ray)*vec3(1.31,1.417,1.417);
        float visible = smoothstep(0.0,0.07,along)*smoothstep(0.0,0.07,hit.w-along);
        bounced = mix(bounced,hue()*lamps*exp(-dot(delta,delta))*visible,motion);
    }
    vec3 outCol = mix(c+0.126*bounced, mistTint, sat(veilAcc * 0.68 + mistCloud * 0.253));
    outCol += vec3(0.84, 0.98, 1.24) * sat(threadAcc);
    return outCol;
}

vec3 sparkle(vec3 eye, vec3 ray, vec4 hit) {
    vec3 c = cascade(eye,ray,hit);
    for (int k = 0; k < 3; k++) {
        float j = float(k);
        vec3 lamp = lampAt(j)-eye;
        float u = dot(lamp,ray);
        if (u<0.0 || u-0.211>hit.a) { continue; }
        float d = length(ray*u-lamp);
        c += hue()*flame(j)*(bell(d*2.1)*0.131+0.017*bell(d*0.91));
    }
    return c;
}

vec2 basinUV(vec2 p) { return p*40.0+vec2(196.0,18.0); }

// Coordinates passed to waterAt stay in the chamber's units so that
// the slope taps keep a fixed separation across changes of cell size.
vec2 canalGrid(vec2 texel) {
    float row = texel.y;
    if (row < -256.0) { row = -160.0+(row+256.0)*0.25; }
    else if (row < -64.0) { row = -64.0+(row+64.0)*0.5; }
    else if (row > 768.0) { row = 672.0+(row-768.0)*0.25; }
    else if (row > 576.0) { row = 576.0+(row-576.0)*0.5; }
    return vec2(texel.x,row);
}

// Clip to the wave slab, skip dry blocks, then solve the bilinear
// interface in the traversed cells, including tangential crests.
float contact(vec3 eye, vec3 ray) {
    bool shifted = rigChanged();
    if (ray.y >= 0.0 || (!shifted && ray.y >= -0.01)) { return 121.0; }
    float d = (eye.y-level()-0.121)/(-ray.y);
    float end = (eye.y-level()+0.121)/(-ray.y);
    vec2 inv = vec2(1.0)/max(abs(ray.xz),vec2(0.0000001));
    vec2 side = step(vec2(0.0),ray.xz);
    if (shifted) {
        vec2 along = inv*(side*2.0-vec2(1.0));
        vec2 lower = (vec2(-4.456,-36.0)-eye.xz)*along;
        vec2 upper = (vec2(4.26,48.0)-eye.xz)*along;
        vec2 enter = min(lower,upper);
        vec2 leave = max(lower,upper);
        d = max(max(0.0,d),max(enter.x,enter.y));
        end = min(min(end,121.0),min(leave.x,leave.y));
    }
    for (int k = 0; k < 2048; k++) {
        if (d > end+0.0001 || (!shifted && k >= 224)) { break; }
        vec3 p = eye+ray*d;
        vec2 uv = basinUV(p.xz);
        vec2 back = vec2(0.0);
        float nudge = 0.000003;
        if (shifted) {
            uv = canalGrid(uv);
            // A ray exactly on a gridline enters the preceding cell when
            // travelling backwards. Offset the integer fetch, not the ray.
            back = (vec2(1.0)-side)*step(fract(uv),vec2(0.0));
            nudge = max(nudge,0.00000015*d);
        } else if (uv.x < 0.0 || uv.x >= 383.0 || uv.y < 0.0 || uv.y >= 511.0) { break; }
        ivec2 cell = ivec2(floor(uv)-back)+ivec2(0,512);
        float rowScale = 1.0;
        if (cell.y < 352 || cell.y >= 1184) { rowScale = 4.0; }
        else if (cell.y < 448 || cell.y >= 1088) { rowScale = 2.0; }
        float high = texelFetch(crestTex,cell/ivec2(8),0).x;
        vec2 blockEdge = fract((uv-back)*0.125)+back*0.125;
        vec2 nextBlock = abs(side-blockEdge)*inv;
        float skip = 0.2*min(nextBlock.x,nextBlock.y*rowScale);
        if (p.y+ray.y*skip > high) {
            d += skip+nudge;
            continue;
        }
        vec2 a = fract(uv)+back;
        vec2 nextCell = abs(side-a)*inv;
        float span = 0.025*min(nextCell.x,nextCell.y*rowScale);
        vec4 h = texelFetch(cornersTex,cell,0);
        float bend = h.w-h.z-h.y+h.x;
        vec2 grad = vec2(h.y-h.x,h.z-h.x);
        float c = p.y-h.x-dot(a,grad)-bend*a.x*a.y;
        float hit = d;
        if (c > 0.0) {
            vec2 v = 40.0*ray.xz/vec2(1.0,rowScale);
            float b = ray.y-dot(v,grad)-bend*(v.x*a.y+v.y*a.x);
            float disc = b*b+4.0*bend*v.x*v.y*c;
            if (disc < 0.0) { d += span+nudge; continue; }
            float denom = sqrt(disc)-b;
            if (denom*span < 2.0*c) { d += span+nudge; continue; }
            hit = d+2.0*c/max(0.0000001,denom);
        }
        if (shifted) {
            vec2 place = eye.xz+ray.xz*hit;
            if (hit > end+0.0001 || ((place.y < -2.6 || place.y > 12.62) && abs(place.x) > 4.2)) { break; }
        }
        return hit;
    }
    return 121.0;
}

vec4 waterAt(vec2 texel) {
    vec2 p = clamp(texel,vec2(0.0),vec2(382.999,510.999));
    if (rigChanged()) { p = clamp(canalGrid(texel),vec2(0.0,-512.0),vec2(382.999,1022.999)); }
    ivec2 i = ivec2(floor(p))+ivec2(0,512);
    vec2 f = fract(p);
    vec4 low = mix(texelFetch(basinTex,i,0),texelFetch(basinTex,i+ivec2(1,0),0),f.x);
    vec4 high = mix(texelFetch(basinTex,i+ivec2(0,1),0),texelFetch(basinTex,i+ivec2(1,1),0),f.x);
    return mix(low,high,f.y);
}

// The ripple field drives a long specular path. Resolve radiance across
// the continuous sample and its subtexel footprint in the half-float map.
vec4 rippleTap(vec2 q) {
    vec2 p = clamp(abs(fract(q*0.179)*2.0-vec2(1.0))*767.0,vec2(0.0),vec2(766.999));
    ivec2 i = ivec2(p);
    vec2 f = roundEven(fract(p)*256.0)/256.0;
    vec4 low = mix(texelFetch(stoneTex,i,0),texelFetch(stoneTex,i+ivec2(1,0),0),f.x);
    vec4 high = mix(texelFetch(stoneTex,i+ivec2(0,1),0),texelFetch(stoneTex,i+ivec2(1,1),0),f.x);
    vec4 v = mix(low,high,f.y);
    return vec4(unpackHalf2x16(packHalf2x16(v.xy)),unpackHalf2x16(packHalf2x16(v.zw)));
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float dist = contact(eye,ray);
    vec3 record = primary(eye,ray,dist);
    // A wide lens can reach behind the angular bins of the near plane.
    if (rigChanged() && rigFrame(ray).z<=0.0) { record = trace(eye,ray,dist); }
    vec4 edgeHit = moors(eye,ray,outerLock(eye,ray,vec4(0.0,0.0,0.0,record.x)));
    if (edgeHit.a<record.x || record.y >= 0.0 || dist >= 121.0) {
        vec4 hit = (edgeHit.a<record.x) ? edgeHit : solidsAt(eye,ray,dist,record);
        return vec4(sparkle(eye,ray,hit),hit.a);
    }
    vec3 p = eye+ray*dist;
    vec2 texel = basinUV(p.xz);
    vec4 current = waterAt(texel);
    vec2 e = vec2(0.92,0.0);
    vec2 slope = vec2(waterAt(texel+e).x-waterAt(texel-e).x,waterAt(texel+e.yx).x-waterAt(texel-e.yx).x);
    float t = tide();
    float wash = current.y;
    float foam = current.z;
    float curl = current.w;
    vec2 sampleUV = p.xz*vec2(1.14,3.19)+vec2(0.23*cos(t),0.43*sin(t))+vec2(0.149*curl);
    vec3 sum = vec3(0.0);
    for (int tap = 0; tap < 2; tap++) {
        vec4 small = mineral(sampleUV);
        if (tap==1) { small = rippleTap(sampleUV); }
        vec2 wave = slope + (small.xy-vec2(0.5))*(0.029+0.019*wash);
        vec3 n = normalize(vec3(-wave.x,0.046,-wave.y));
        vec3 r = reflect(ray,n);
        float horizon = smoothstep(-0.181,0.033,r.y);
        r.y = max(0.001,r.y);
        r = normalize(r);
        vec4 mirrorHit = moors(p,r,outerLock(p,r,solidsAt(p,r,91.0,trace(p,r,91.0))));
        vec3 sky = sparkle(p,r,mirrorHit);
        float f = 0.12+0.84*pow(sat(1.0+dot(n,ray)),4.4);
        vec3 basinBody = mix(vec3(0.003,0.021,0.039),vec3(0.008,0.105,0.139),sat(0.43*curl+0.316*wash));
        vec3 water = mix(basinBody,sky,horizon*f*0.944);
        water += vec3(0.018,0.163,0.208)*wash*(0.087+0.422*curl);
        float lace = bell(20.6*(small.x+0.286*small.z+foam*0.069-0.705));
        float bubbles = sat(foam*(0.21+1.29*small.x+1.19*small.w+0.911*lace));
        water = mix(water,vec3(0.62,0.82,0.94)*(0.59+0.41*small.y),bubbles);
        water += vec3(0.65,0.82,0.98)*wash*pow(sat(dot(r,normalize(vec3(0.31,0.33,1.0)))),84.0);
        float slit = (1.041-p.x)/max(0.12,11.97-p.z);
        float fire = 2.61*bell(18.1*(r.x-slit*r.z))*bell(3.72*(r.y-0.317));
        for (int j = 0; j < 3; j++) {
            vec3 key = normalize(lampAt(float(j))-p);
            fire += flame(float(j))*pow(sat(dot(key,r)),62.0);
            float x = p.x+max(0.0,9.1-p.z)*r.x;
            fire += 1.047*bell(5.291*(x+1.711-0.76*float(j)))*bell(3.9*(r.y-0.37));
        }
        // Keep reflected gate fire in the chamber, with glints along the other pounds.
        float chamber = smoothstep(-4.81,-0.61,p.z)*(1.0-smoothstep(11.77,13.51,p.z));
        fire *= chamber*mix(1.0,smoothstep(-0.21,0.29,r.z),vistaMotion());
        for (int k = 0; k < 5; k++) {
            float z = -10.95;
            if (k==1) { z = -24.47; }
            if (k==2) { z = 15.76; }
            if (k==3) { z = 29.28; }
            if (k==4) { z = 42.8; }
            vec3 toLamp = vec3(4.54*sign(r.x),2.083+0.28*(1.0-step(0.5,float(k))),z)-p;
            fire += (1.0-chamber)*pow(sat(dot(normalize(toLamp),r)),48.0)*6.9/(3.0+length(toLamp));
        }
        water += hue()*lamps*fire*(0.067+2.167*small.x*small.w)*(1.0-bubbles);
        sum += water;
    }
    vec3 water = 0.5*sum;
    if (vistaMotion()>0.0) { water = mix(water,cascade(eye,ray,vec4(water,dist)),vistaMotion()); }
    return vec4(water,dist);
}

void main() { fragColor = draw(v_texCoord); }
