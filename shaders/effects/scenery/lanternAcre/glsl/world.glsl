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
uniform float draft;
uniform float flame;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D solarTex;
uniform sampler2D landTex;
uniform sampler2D atlasTex;
uniform sampler2D windowsTex;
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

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

vec3 shotEye() {
    float t = clockPhase();
    return vec3(0.774*(travel-0.5),1.282+0.321*(altitude-0.5)+0.066*sin(t),0.882*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0);
    if (eye.y<0.99) { eye.y = 0.55+0.1936/(1.43-eye.y); }
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float portrait = 1.0-smoothstep(0.631,1.466,resolution.x/resolution.y);
    vec2 p = turn((uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.131),0.013*sin(t*2.0));
    if (rigChanged()) { p *= rigFov(); }
    vec2 yz = turn(vec2(p.y,0.961+0.04*portrait),-0.009+0.018*cos(t+0.1)+0.051*portrait);
    vec2 xz = turn(vec2(p.x,yz.y),0.082*(travel-0.5)+0.119*portrait);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec4 fieldAt(vec2 p) {
    vec2 q = abs(fract(p/9.0)*2.0-vec2(1.0))*766.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(atlasTex,i,0),texelFetch(atlasTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(atlasTex,i+ivec2(0,1),0),texelFetch(atlasTex,i+ivec2(1,1),0),f.x),f.y);
}
// Open at the base. Join two ellipsoidal shells of different height
// along their common equator. Both roots matter through the aperture.
float envelope(vec3 p, vec3 v, float limit) {
    float nearT = limit;
    for (int j = 0; j < 2; j++) {
        float scale = 0.59;
        if (j==1) { scale = 1.66666667; }
        vec3 a = vec3(p.x,(p.y-0.4)*scale,p.z);
        vec3 d = vec3(v.x,v.y*scale,v.z);
        float k = 1.0/dot(d,d);
        float m = -dot(a,d)*k;
        vec3 foot = a+m*d;
        float h = (1.0-dot(foot,foot))*k;
        if (h<=0.0) { continue; }
        float halfT = sqrt(h);
        float first = m-halfT;
        float last = m+halfT;
        float y0 = p.y+v.y*first;
        float y1 = p.y+v.y*last;
        if (first>0.0 && y0>=-1.0 && ((j==0 && y0<=0.4) || (j==1 && y0>=0.4))) { nearT = min(first,nearT); }
        if (last>0.0 && y1>=-1.0 && ((j==0 && y1<=0.4) || (j==1 && y1>=0.4))) { nearT = min(last,nearT); }
    }
    return nearT;
}

uint flocks(vec3 ray) {
    vec2 cell = vec2(0.0);
    if (rigChanged()) {
        vec3 facing = ray;
        vec3 mag = abs(facing);
        int face = 0;
        if (mag.x>mag.z && mag.x>=mag.y) {
            facing = facing.zyx;
            face = 2;
        } else if (mag.y>mag.z) {
            facing = facing.xzy;
            face = 4;
        }
        if (facing.z<0.0) { face++; }
        vec2 size = vec2(32.0,32.0);
        vec2 tile = floor((0.5*facing.xy/abs(facing.z)+vec2(0.5))*size);
        vec2 block = vec2(float(face%4),float(face/4))*size;
        cell = clamp(tile,vec2(0.0),size-vec2(1.0))+block;
    } else {
        if (ray.z<=0.0) { return 33554431u; }
        cell = floor(ray.xy/ray.z*32.0+vec2(64.0,32.0));
        if (cell.x<0.0 || cell.x>=128.0 || cell.y<0.0 || cell.y>=64.0) { return 33554431u; }
    }
    vec4 words = texelFetch(windowsTex,ivec2(cell),0);
    return uint(words.x) | (uint(words.y)<<13u);
}

vec3 trace(vec3 eye, vec3 ray, float limit, uint groups) {
    vec3 best = vec3(limit,-1.0,0.0);
    if (groups==0u) { return best; }
    vec3 inv = vec3(flank(ray.x),flank(ray.y),flank(ray.z))/max(abs(ray),vec3(0.0000001));
    float rayInv = 1.0/dot(ray,ray);
    uint bits = groups;
    for (int j2 = 0; j2<25; j2++) {
        if (bits==0u) { break; }
        int g = int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
        bits = bits & (bits-1u);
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
            vec3 foot = rel-dot(ray,rel)*rayInv*ray;
            if (dot(foot,foot)>sq(u.w*1.411)) { continue; }
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            vec3 size = vec3(u.w,v.w,w.w);
            vec3 a = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel))/size;
            vec3 b = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray))/size;
            float hit = envelope(a,b,best.x);
            if (hit<best.x) { best = vec3(hit,float(i),0.0); }
            if (abs(b.y)>0.00001) {
                float span = (-1.0-a.y)/b.y;
                float r = length(a.xz+span*b.xz);
                if (span>0.0 && span<best.x && r<0.574 && r>0.528) {
                    best = vec3(span,float(i),1.0);
                }
            }
            vec3 p = (a+vec3(0.0,0.867,0.0))*vec3(11.91,4.37,11.91);
            vec3 d = b*vec3(11.91,4.37,11.91);
            float invD = 1.0/dot(d,d);
            float z = -dot(p,d)*invD;
            vec3 q = p+z*d;
            float h = 1.0-dot(q,q);
            if (h>0.0) {
                float flameT = z-sqrt(h*invD);
                if (flameT>0.0 && flameT<best.x) { best = vec3(flameT,float(i),2.0); }
            }
        }
    }
    return best;
}
vec3 sun() { return normalize(vec3(-0.14,0.07,1.0)); }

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

vec3 objectLight(vec3 p, vec3 ray, vec3 hit, float t, float sunlit) {
    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex, ivec2(0, i), 0);
    vec4 u = texelFetch(poseTex, ivec2(1, i), 0);
    vec4 v = texelFetch(poseTex, ivec2(2, i), 0);
    vec4 w = texelFetch(poseTex, ivec2(3, i), 0);
    vec3 rel = p - origin.xyz;
    vec3 q = vec3(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    vec3 size = vec3(u.w, v.w, w.w);
    vec3 st = q / size;
    float key = origin.w;

    float burn = (0.431+flame*1.37)*(0.86+0.14*cos(8.0*t+key*23.0));
    if (hit.z>1.5) {
        float wick = smoothstep(-1.053,-1.011,st.y);
        vec3 fire = vec3(12.7,6.27,2.03)+vec3(23.0,19.3,11.0)*ridge(st.y+0.94,0.11);
        return mix(vec3(0.181,0.083,0.014),fire*burn,wick);
    }
    if (hit.z>0.5) { return vec3(1.671,0.503,0.056)*burn; }
    float scale = 0.59;
    if (st.y>0.4) { scale = 1.66666667; }
    vec3 grad = vec3(st.x,(st.y-0.4)*scale*scale,st.z)/size;
    vec3 normal = safeUnit(grad.x*u.xyz+grad.y*v.xyz+grad.z*w.xyz);
    float az = atan(st.z,st.x+0.0000001);
    vec2 paperUV = vec2(st.x*2.317+st.z*0.917+key*2.1,st.y*2.4+st.z*0.693);
    vec4 pulp = fieldAt(paperUV*3.77);
    vec4 fiber = fieldAt(paperUV*vec2(13.7,19.4));
    vec4 crepe = fieldAt(paperUV*2.17);
    float crinkle = noise2(paperUV*vec2(29.0,22.0)+fiber.xy);
    // A crease has one illuminated bank and a much thinner occluded fold.
    float wrinkle = sin(51.0*pulp.y+7.3*crepe.x+7.0*crinkle);
    float crimp = smoothstep(0.34,0.87,abs(wrinkle))*wrinkle;
    float rib = ridge(sin(5.0*az+0.018*(fiber.y-0.5)),0.048);
    float seam = max(ridge(st.y+0.565,0.011),max(ridge(st.y-0.026,0.008),ridge(st.y-0.419,0.013)));
    float split = ridge(cos(5.0*az),0.21);
    float frame = sat(0.456*crimp*seam+0.513*ridge(sin(5.0*az+0.023*st.y),0.037)+0.081*rib+0.36*seam+0.12*split);
    float collar = ridge(st.y+1.0,0.021);
    float facing = abs(dot(normal,ray));
    float inside = smoothstep(-0.01,0.021,dot(normal,ray));
    float radius = length(st.xz);
    float dist = length(vec2(0.53*radius,st.y+0.73));
    float coreLight = 1.0/(0.068+sq(dist)*3.07);
    float topSoft = smoothstep(-0.81,0.66,st.y);
    vec3 whiteFlame = vec3(4.8,3.1,1.05);
    vec3 warmGold = vec3(2.55,0.592,0.053);
    vec3 softPeach = vec3(1.183,0.261,0.179);
    vec3 tissue = mix(warmGold,softPeach,topSoft);
    tissue = mix(tissue,whiteFlame,sat(0.063*coreLight));
    float spread = sat(18.0/max(hit.x,0.1));
    float scatter = 0.31+0.63*pulp.x+0.45*crepe.y+0.54*crinkle+0.251*crimp+0.47*(fiber.y-0.5);
    float thin = sat(0.4+0.33*sat(facing)+0.271*(pulp.z-0.36));
    vec3 paper = tissue*(0.026+0.617*(coreLight+0.201*exp(-max(0.0,st.y+0.39)*1.8))*burn)*(0.301+0.75*thin);
    paper *= mix(1.0,max(0.031,scatter),spread);
    paper *= max(0.101,1.0-frame*mix(0.143,1.353,spread));
    vec3 moon = vec3(0.081,0.133,0.27)*(0.87+0.631*sunlit)*(0.68+0.48*crinkle);
    paper += moon*sat(0.51*normal.y+0.49)*topSoft;
    paper *= (0.603+0.393*facing)*(1.0-0.38*inside);
    float folds = sin(17.0*az+1.71*st.y+1.03*crepe.x)*0.057;
    paper *= 1.0+folds-0.261*frame*spread;
    paper += vec3(0.24,0.081,0.027)*(1.0-facing)*burn*ridge(st.y+0.83,0.45);
    paper += vec3(0.039,0.087,0.18)*ridge(st.y-0.64,0.531)*(1.0-frame*spread);
    paper += vec3(1.715,0.441,0.041)*collar*burn;
    return paper;
}
// The far bank launches flights across the lower pools. Trace instances
// in their own coordinate systems so the paper, hoops and burner also
// appear in the water when the camera turns toward them.
vec3 paddyFlight(vec3 eye, vec3 ray, vec3 prior) {
    if (min(eye.z,eye.z+prior.x*ray.z)>-2.0) { return prior; }
    vec3 direction = vec3(-ray.x,ray.y,-ray.z);
    vec3 bank = vec3(-eye.x,eye.y,-eye.z);
    vec3 best = prior;
    vec3 nearHit = trace((bank-vec3(4.1,0.54,2.6))/0.83,direction,best.x/0.83,524287u);
    if (nearHit.y>=0.0) {
        best = vec3(nearHit.x*0.83,nearHit.y,nearHit.z+4.0);
    }
    vec3 rightHit = trace((bank-vec3(-10.4,1.13,-0.31))/1.21,direction,best.x/1.21,1u);
    if (rightHit.y>=0.0) {
        best = vec3(rightHit.x*1.21,rightHit.y,rightHit.z+8.0);
    }
    return best;
}
vec3 lanternPaper(vec3 p, vec3 ray, vec3 hit, float t) {
    if (hit.z<4.0) { return objectLight(p,ray,hit,t,transmission(p)); }
    vec3 direction = vec3(-ray.x,ray.y,-ray.z);
    vec3 bank = vec3(-p.x,p.y,-p.z);
    if (hit.z<8.0) {
        vec3 local = (bank-vec3(4.1,0.54,2.6))/0.83;
        return objectLight(local,direction,vec3(hit.x/0.83,hit.y,hit.z-4.0),t,transmission(local))*vec3(1.0,0.79,0.64);
    }
    vec3 launch = (bank-vec3(-10.4,1.13,-0.31))/1.21;
    return objectLight(launch,direction,vec3(hit.x/1.21,hit.y,hit.z-8.0),t,transmission(launch))*vec3(0.97,1.12,1.43);
}

float acreView() {
    float shift = max(length(camera()-shotEye()),abs(rigFov()-1.0));
    float angle = max(length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0)));
    return smoothstep(0.0,0.41,max(shift,angle));
}

vec4 contour(vec2 p) {
    vec2 uv = vec2(p.x/(2.88*max(0.19,3.0+p.y))+0.5,log(max(0.0001,1.0+0.25*p.y))/3.2);
    vec2 q = clamp(uv*vec2(1024.0,640.0)-vec2(0.5),vec2(0.0),vec2(1022.99,638.99));
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0),texelFetch(landTex,i+ivec2(1,1),0),f.x),f.y);
}

// Bend the atlas coordinates around the hill, holding the launch banks
// fixed. Both the rear fold and the lateral returns have a level join.
vec4 paddyContour(vec2 p, float extent) {
    if (extent<=0.0) { return contour(p); }
    float front = 0.5*(p.y+sqrt(p.y*p.y+2.1));
    float west = max(0.0,-p.x-0.82*front-1.57);
    float east = max(0.0,p.x-1.02*front-2.381);
    float rear = max(0.0,1.19-p.y);
    west *= west/(1.41+west);
    east *= east/(1.31+east);
    rear *= rear/(1.29+rear);
    vec2 offset = vec2(0.73*west-0.94*east-0.143*rear,1.97*rear+0.952*west+0.89*east);
    float bend = smoothstep(0.0,11.0,west+east+rear);
    offset += bend*vec2(1.41*sin(0.241*p.x+0.157*p.y),1.87*sin(0.163*p.x-0.213*p.y));
    vec4 level = contour(p+extent*offset);

    // Sweep the outside rims down to the river instead of clipping their
    // eastern ends. The outermost hillside lies below the final pool.
    float lip = 4.88-3.05*smoothstep(11.0,42.0,p.y)+0.35*sin(0.59*p.y+0.39);
    float hollow = p.y+1.39*bend*sin(0.317*p.x);
    float gorge = smoothstep(1.83,9.41,hollow)*smoothstep(lip,lip+5.71,p.x);
    level.x += extent*gorge*max(0.0,9.31-level.x);
    return level;
}

float paddyLevel(vec2 p) {
    vec4 c = paddyContour(p,1.0);
    float tier = max(0.0,ceil(c.x-c.y));
    if (tier>8.0) { return -4.67; }
    return -0.39*tier;
}

// A ray looking uphill from outside a pool can strike its earthen face
// below the water line. Locate the contour within that height interval.
float paddyWall(vec3 eye, vec3 v, float tier, float t0, float t1, float x0, float x1, float extent) {
    float lo = t0;
    float hi = t1;
    float above = x0;
    float below = x1;
    for (int k = 0; k<2; k++) {
        float t = mix(lo,hi,clamp(above/max(0.00001,above-below),0.079,0.921));
        vec4 c = paddyContour(eye.xz+t*v.xz,extent);
        float side = c.x-tier-c.y;
        if (side>0.0) {
            lo = t;
            above = side;
        } else {
            hi = t;
            below = side;
        }
    }
    return mix(lo,hi,sat(above/max(0.00001,above-below)));
}

// Visit the pools in descending order. Each level has a planted crest,
// a flat water surface and a riser connecting it to the following level.
vec4 terrace(vec3 eye, vec3 v) {
    vec4 miss = vec4(314.0,-1.0,0.0,0.0);
    if (v.y>=-0.001) { return miss; }
    float inv = -1.0/v.y;
    float extent = acreView();
    float limit = min(311.0,(eye.y+4.67)*inv);
    float priorT = 0.0;
    float priorSide = -1.0;
    for (int j = 0; j<9; j++) {
        float i = float(j);
        float planeT = (eye.y+0.39*i)*inv;
        if (planeT<0.0) { continue; }
        if (planeT*v.z>76.0+241.0*extent) { break; }
        if (extent<1.0 && i>1.0 && eye.x+planeT*v.x>1.173+(8.0-i)*0.617+0.619*sin(1.596*i)+8.71*extent/max(0.001,1.0-extent)) {
            priorSide = -1.0;
            continue;
        }
        float rim = (eye.y+0.37*i-0.091)*inv;
        vec4 c = paddyContour(eye.xz+v.xz*rim,extent);
        vec4 w = paddyContour(eye.xz+v.xz*planeT,extent);
        float bank = w.x-i;
        float side = bank-w.y;
        if (priorSide>0.0 && extent>0.0) {
            float crest = c.x-(i-1.0)-c.y;
            float floorSide = side+1.0;
            if (min(crest,floorSide)<0.0) {
                float wallT = planeT;
                if (crest<0.0) {
                    wallT = paddyWall(eye,v,i-1.0,priorT,rim,priorSide,crest,extent);
                } else {
                    wallT = paddyWall(eye,v,i-1.0,rim,planeT,crest,floorSide,extent);
                }
                if (wallT<limit) { return vec4(wallT,i-1.0,1.0,0.0); }
                return miss;
            }
        }
        priorSide = side;
        priorT = planeT;
        bool pool = max(w.x,c.x)<i-c.y;
        bool entering = c.x>i+c.y && c.x<i+0.66;
        bool returning = c.x<i-c.y && c.x>i-0.66*extent;
        if ((entering || returning) && i<6.0) {
            // Reconstruct the blades at the same crest from either side.
            float highT = (eye.y+0.376*i-0.413)*inv;
            float pre = paddyContour(eye.xz+highT*v.xz,extent).x;
            if ((entering && pre<i && c.x>pre+0.0001) || (returning && pre>i && c.x<pre-0.0001)) {
                float bladeT = mix(highT,rim,(i-pre)/(c.x-pre));
                if (bladeT>=limit) { return miss; }
                vec3 q = eye+v*bladeT;
                float x = q.x-0.673*q.z;
                float s = q.y+0.37*i-0.079;
                float a = sat(0.14+1.073*noise2(vec2(x*2.319,i)));
                float bent = x+0.181*s*sin(3.619*x+clockPhase())+0.039*s*sin(17.0*x);
                float tuft = bent*6.73;
                for (int n = -1; n<=1; n++) {
                    float id = floor(tuft)+float(n);
                    float key = hashCell(ivec2(vec2(id,i)));
                    float span = tuft-id-0.16-0.69*key;
                    float mask = smoothstep(0.196,0.73,key);
                    float dx = span/(0.59+2.91*s);
                    float point = 4.17*dx+0.261*sin(11.0*dx+key)+key;
                    float seed = hashCell(ivec2(vec2(floor(point)+21.11*id,i)));
                    float bladeH = (0.047+0.25*a)*(0.36+0.64*seed)*mask*ridge(dx,0.473);
                    float taper = 0.41*(1.0-sat(s/max(0.001,bladeH)));
                    if (s<bladeH && abs(fract(point)-0.153-0.667*seed)<taper) { return vec4(bladeT,i,2.0,seed); }
                }
            }
        }
        if (pool) {
            if (planeT>=limit) { return miss; }
            return vec4(planeT,i,0.0,bank);
        }
        if (min(w.x,c.x)>i+c.y) {
            if (planeT>=limit) { return miss; }
            if (j==8 && extent>0.0 && side>0.0) {
                vec4 foot = paddyContour(eye.xz+v.xz*limit,extent);
                float lower = foot.x-i-foot.y;
                if (lower<0.0) {
                    float wallT = paddyWall(eye,v,i,planeT,limit,side,lower,extent);
                    if (wallT<limit) { return vec4(wallT,i,1.0,0.0); }
                }
            }
            continue;
        }
        float u = sat((i-c.y-c.x)/max(w.x-c.x,0.0001));
        if (c.x>i+c.y && w.x<c.x) { u = sat((c.x-i-c.y)/(c.x-w.x)); }
        float h = max(0.014,c.z*(0.85+0.26*c.w)*(1.0-sq(sat(abs(c.x-i)*9.7))));
        float d = mix(planeT-h*inv,planeT,u);
        if (d>=limit) { return miss; }
        return vec4(d,i,1.0,bank);
    }
    return miss;
}

// The moon is just below the pass. Overlapping limestone domes
// separate into the mist each time a valley opens up between them.
float dome(vec2 q, float i) {
    float u = floor(q.x)+i;
    float key = hashCell(ivec2(vec2(u,39.0+q.y)));
    float x = q.x-u-0.31-0.37*key;
    float h = 0.316+0.191*fract(key*31.7);
    return h*inversesqrt(1.0+sq(sq(x/(0.376+0.273*key))));
}

float domeRing(float turnU, int iRing, float layerId) {
    float ringN = float(iRing);
    float pos = turnU * ringN;
    int iBase = int(floor(pos + 0.5));
    float best = 0.0;
    for (int n = -1; n <= 1; n++) {
        int wCell = ((iBase + n) % iRing + iRing) % iRing;
        float wrapped = float(wCell);
        float key = hashCell(ivec2(vec2(wrapped, 71.0 + layerId)));
        float center = wrapped + 0.18 + 0.64 * key;
        float delta = fract((pos - center) / ringN + 0.5) - 0.5;
        float x = delta * ringN;
        float h = 0.285 + 0.215 * fract(key * 31.7);
        float w = 0.345 + 0.265 * key;
        float peak = h * inversesqrt(1.0 + sq(sq(x / w)));
        best = max(best, peak);
    }
    return best;
}

vec3 mountainAuthored(vec3 eye, vec3 ray, float t) {
    vec2 dir = ray.xy/max(0.12,ray.z);
    vec2 cloudUV = dir*vec2(2.6,7.2)+0.18*vec2(sin(t),cos(t));
    vec4 head = fieldAt(cloudUV);
    float vapor = head.x+0.247*(head.z-0.5);
    vec3 zenith = vec3(0.051,0.134,0.314);
    vec3 moonHorizon = vec3(0.236,0.386,0.669);
    vec3 sky = mix(zenith,moonHorizon,exp(-4.2*max(0.0,dir.y-0.10*vapor)))*(0.48+0.72*vapor);
    float glare = length(ray-sun());
    sky += moonHorizon*(0.42*exp(-3.8*glare)+0.72*exp(-28.0*glare));
    // Composite front to back so a solid bluff hides all farther ridges.
    vec3 ridges = vec3(0.0);
    float through = 1.0;
    for (int k = 4; k>=0; k--) {
        float f = float(k);
        float z = 391.0/(1.0+0.288*f*f);
        if (z<=eye.z) { continue; }
        vec2 q = (eye.xy+dir*(z-eye.z))/z;
        float x = q.x*(6.07-0.971*f)+41.3*f;
        vec2 uv = vec2(x,5.0+f);
        float h = max(max(dome(uv,-1.0),dome(uv,0.0)),dome(uv,1.0));
        float hill = smoothstep(0.051,0.71,abs(q.x-0.098));
        h = -0.016*f+h*(1.0-0.089*f)*(0.74+0.364*hill);
        h -= f*0.055*ridge(q.x-0.023,0.151+0.031*f);
        if (q.y>h+0.18) { continue; }
        vec2 p = q+vec2(3.393*f,4.047*f);
        vec4 ridgeV = fieldAt(p*vec2(6.71,4.79));
        vec4 fissure = fieldAt(p*vec2(18.31,3.17)+0.231*ridgeV.zy);
        vec4 trees = fieldAt(p*vec2(21.5,26.0)+ridgeV.xy*0.47);
        float canopy = 0.41*trees.x+0.34*trees.z+0.266*trees.w;
        float below = h-q.y+0.048*(ridgeV.y-0.41)+0.032*(fissure.y-0.39)+0.027*(canopy-0.55);
        if (below< -0.002) { continue; }
        float limestone = smoothstep(0.493,0.801,0.71*fissure.x+0.59*fissure.y+0.187*fissure.w-0.491*canopy);
        limestone *= smoothstep(0.029,0.16,below+0.21*(ridgeV.x-0.55));
        vec3 forest = vec3(0.0037,0.011,0.023)*(0.274+2.69*canopy*canopy);
        vec3 karst = mix(forest,vec3(0.091,0.133,0.215)*(0.17+1.71*sq(fissure.w)),limestone);
        vec2 drift = vec2(0.306*sin(t+f),0.131*cos(t+f));
        vec4 fog = fieldAt(p*vec2(4.871,13.41)+drift+0.431*ridgeV.xy);
        vec4 puff = fieldAt(p*vec2(9.17,27.0)+0.21*fog.xy+drift);
        float layer = ridge(q.y-0.231+0.041*f+0.073*(ridgeV.x-0.49),0.021+0.051*fog.x);
        float mist = layer*smoothstep(0.281,0.82,0.54*fog.x+0.21*puff.y+0.31*ridgeV.y+0.099);
        float density = (0.357+veil)*(0.00297*z+1.081*mist+0.27*ridge(q.y,0.055));
        vec3 air = mix(vec3(0.063,0.142,0.289),vec3(0.239,0.398,0.691),mist);
        vec3 bluff = mix(karst,air,1.0-exp(-density));
        float opacity = smoothstep(-0.001,0.001,below)*smoothstep(0.0,13.0,z-eye.z);
        ridges += bluff*(opacity*through);
        through *= 1.0-opacity;
        if (through<=0.0) { break; }
    }
    sky = ridges+sky*through;
    vec2 q = (eye.xy+dir*(41.7-eye.z))/41.7;
    if (eye.z<41.7 && q.x>0.171) {
        vec4 crown = fieldAt(q*vec2(12.173,11.931));
        vec4 leaf = fieldAt(q*vec2(29.3,17.47)+0.319*crown.yz);
        float bank = -0.18+0.37*smoothstep(0.267,1.22,q.x)+0.093*sin(q.x*7.31);
        float h = bank+0.16*(crown.x-0.5)+0.067*(leaf.y-0.43)+0.039*(leaf.w-0.37)-q.y;
        float tint = sq(sat(0.71*crown.y+0.97*leaf.w-0.39));
        vec3 soil = vec3(0.003,0.011,0.016)+tint*vec3(0.019,0.046,0.033);
        sky = mix(sky,soil,smoothstep(-0.001,0.001,h)*smoothstep(0.0,4.0,41.7-eye.z)*smoothstep(0.23,0.31,q.x));
    }
    return sky;
}

vec3 mountainDome(vec3 eye, vec3 ray, float t) {
    float elev = ray.y;
    float horizLen = sqrt(max(0.000001, dot(ray.xz, ray.xz)));
    vec2 dirXZ = ray.xz / horizLen;
    float turnSky = atan(dirXZ.x, dirXZ.y) * 0.15915494309;

    // Isotropic zenith dome clouds blended smoothly into 360-degree nocturnal horizon cloud strata.
    vec2 domeUV = ray.xz / (max(elev, 0.0) + 0.46);
    vec2 domeRot = vec2(0.8 * domeUV.x - 0.6 * domeUV.y, 0.6 * domeUV.x + 0.8 * domeUV.y);
    vec4 domA = fieldAt(domeUV * 1.48 + 0.18 * vec2(sin(t), cos(t)));
    vec4 domB = fieldAt(domeRot * 2.75 - 0.13 * vec2(cos(t), sin(t)));
    float domeVapor = 0.62 * (domA.x + 0.24 * (domA.z - 0.5)) + 0.38 * (domB.x + 0.20 * (domB.z - 0.5));

    // Seam-free periodic horizon strata (fieldAt is periodic with period 9.0).
    vec4 bandA = fieldAt(vec2(18.0 * turnSky + 0.18 * sin(t), elev * 6.9 + 0.18 * cos(t)));
    vec4 bandB = fieldAt(vec2(36.0 * turnSky - 0.14 * cos(t), elev * 11.4 + 0.11 * sin(t)));
    float bandVapor = 0.68 * (bandA.x + 0.247 * (bandA.z - 0.5)) + 0.32 * (bandB.x + 0.20 * (bandB.z - 0.5));
    float highMix = smoothstep(0.18, 0.62, elev);
    float vapor = mix(bandVapor, domeVapor, highMix);

    vec3 zenith = vec3(0.051, 0.134, 0.314);
    vec3 moonHorizon = vec3(0.236, 0.386, 0.669);
    float elevCurve = max(0.0, elev) / max(0.42, 0.42 + 0.58 * horizLen);
    vec3 sky = mix(zenith, moonHorizon, exp(-4.2 * max(0.0, elevCurve - 0.10 * vapor))) * (0.48 + 0.72 * vapor);
    float glare = length(ray - sun());
    sky += moonHorizon * (0.42 * exp(-3.8 * glare) + 0.72 * exp(-28.0 * glare));

    // Subtle warm festival lantern haze lingering near the river-valley horizon.
    float lowBand = exp(-sq((elev - 0.015) * 9.5));
    float warmPool = 0.38 + 0.62 * smoothstep(-0.35, 0.75, dirXZ.y);
    sky += vec3(0.135, 0.042, 0.010) * flame * lowBand * warmPool * (0.55 + 0.45 * bandA.y);

    // 5 concentric 360-degree cylindrical Guilin karst limestone mountain rings (front to back, no flat planes).
    vec3 ridges = vec3(0.0);
    float through = 1.0;
    float rEye2 = dot(eye.xz, eye.xz);
    float bCyl = dot(eye.xz, ray.xz);
    float aCyl = dot(ray.xz, ray.xz);
    if (aCyl > 0.00001 && elev < 0.62) {
        float invACyl = 1.0 / aCyl;
        for (int k = 4; k >= 0; k--) {
            float f = float(k);
            float rad = 391.0 / (1.0 + 0.288 * f * f);
            float cCyl = rEye2 - rad * rad;
            float disc = bCyl * bCyl - aCyl * cCyl;
            if (disc <= 0.0) { continue; }
            float dHit = (-bCyl + sqrt(disc)) * invACyl;
            if (dHit <= 0.5) { continue; }
            vec2 hitXZ = eye.xz + ray.xz * dHit;
            float hitLen = sqrt(max(0.000001, dot(hitXZ, hitXZ)));
            vec2 uXZ = hitXZ / hitLen;
            float turnU = atan(uXZ.x, uXZ.y) * 0.15915494309;
            float qy = (eye.y + ray.y * dHit) / rad;

            int iRing = 32 - 4 * k;
            float h = domeRing(turnU + 0.073 * f, iRing, 5.0 + f);
            // Natural river-valley passes along the N-S bend and east-west tributary notch.
            float northPass = exp(-sq((1.0 - uXZ.y) * 4.5)) * exp(-sq((uXZ.x - 0.09) * 3.2));
            float southPass = exp(-sq((1.0 + uXZ.y) * 5.0)) * exp(-sq((uXZ.x + 0.14) * 2.8));
            float valleyDrop = 0.72 + 0.28 * (1.0 - sat(northPass + 0.72 * southPass));
            h = -0.015 * f + h * (1.0 - 0.085 * f) * valleyDrop;
            h -= f * 0.048 * northPass + f * 0.032 * southPass;

            if (qy > h + 0.18) { continue; }

            // Seamless periodic texture coordinates on S^1 (exact integer multiples of fieldAt period 9.0).
            vec2 p1 = vec2(36.0 * turnU + 3.393 * f, qy * 4.79 + 4.047 * f);
            vec4 ridgeV = fieldAt(p1);
            vec4 fissure = fieldAt(vec2(9.0 * 11.0 * turnU + 0.231 * ridgeV.z + 1.9 * f, qy * 3.17 + 0.231 * ridgeV.y + 2.7 * f));
            vec4 trees = fieldAt(vec2(9.0 * 13.0 * turnU + ridgeV.x * 0.47, qy * 26.0 + ridgeV.y * 0.47 + 1.3 * f));
            float canopy = 0.41 * trees.x + 0.34 * trees.z + 0.266 * trees.w;
            float below = h - qy + 0.046 * (ridgeV.y - 0.41) + 0.030 * (fissure.y - 0.39) + 0.025 * (canopy - 0.55);
            if (below < -0.002) { continue; }

            float limestone = smoothstep(0.493, 0.801, 0.71 * fissure.x + 0.59 * fissure.y + 0.187 * fissure.w - 0.491 * canopy);
            limestone *= smoothstep(0.029, 0.16, below + 0.21 * (ridgeV.x - 0.55));
            vec3 forest = vec3(0.0037, 0.011, 0.023) * (0.274 + 2.69 * canopy * canopy);
            vec3 karst = mix(forest, vec3(0.091, 0.133, 0.215) * (0.17 + 1.71 * sq(fissure.w)), limestone);

            vec2 drift = vec2(0.306 * sin(t + f), 0.131 * cos(t + f));
            vec4 fog = fieldAt(vec2(9.0 * 3.0 * turnU + drift.x + 0.431 * ridgeV.x, qy * 13.41 + drift.y + 0.431 * ridgeV.y + 2.1 * f));
            vec4 puff = fieldAt(vec2(9.0 * 6.0 * turnU + 0.21 * fog.x + drift.x, qy * 27.0 + 0.21 * fog.y + drift.y));
            float layer = ridge(qy - 0.225 + 0.041 * f + 0.070 * (ridgeV.x - 0.49), 0.022 + 0.050 * fog.x);
            float mist = layer * smoothstep(0.281, 0.82, 0.54 * fog.x + 0.21 * puff.y + 0.31 * ridgeV.y + 0.099);
            float density = (0.357 + veil) * (0.00297 * dHit + 1.081 * mist + 0.27 * ridge(qy, 0.055));
            vec3 air = mix(vec3(0.063, 0.142, 0.289), vec3(0.239, 0.398, 0.691), mist);
            vec3 bluff = mix(karst, air, 1.0 - exp(-density));

            // Faint warm lantern glow along the lower valley foot of near karst ridges.
            float footGlow = ridge(qy + 0.012 * f, 0.038) * smoothstep(0.45, 0.88, fog.y) * smoothstep(1.5, 4.0, f);
            bluff += vec3(0.11, 0.036, 0.008) * flame * footGlow;

            float opacity = smoothstep(-0.001, 0.001, below) * smoothstep(0.0, 14.0, dHit);
            ridges += bluff * (opacity * through);
            through *= 1.0 - opacity;
            if (through <= 0.001) { break; }
        }
    }
    sky = ridges + sky * through;

    // Near wooded valley foothill ring (radius 44 m) continuing the eastern wooded bank seamlessly.
    if (aCyl > 0.00001 && elev < 0.38) {
        float radNear = 44.0;
        float discN = bCyl * bCyl - aCyl * (rEye2 - radNear * radNear);
        if (discN > 0.0) {
            float dNear = (-bCyl + sqrt(discN)) / aCyl;
            if (dNear > 1.5) {
                vec2 hitN = eye.xz + ray.xz * dNear;
                vec2 uN = hitN / sqrt(max(0.000001, dot(hitN, hitN)));
                float turnN = atan(uN.x, uN.y) * 0.15915494309;
                float qyN = (eye.y + ray.y * dNear) / radNear;
                vec4 crown = fieldAt(vec2(9.0 * 7.0 * turnN, qyN * 11.931));
                vec4 leaf = fieldAt(vec2(9.0 * 16.0 * turnN + 0.319 * crown.y, qyN * 17.47 + 0.319 * crown.z));
                // Rises naturally on the east/south wooded hills while keeping the +Z river bend & west terraces open.
                float eastBank = smoothstep(0.18, 0.65, uN.x) * smoothstep(-0.65, 0.45, uN.y);
                float southHills = smoothstep(0.15, 0.72, -uN.y) * (0.55 + 0.45 * smoothstep(-0.4, 0.6, -uN.x));
                float bankMask = sat(eastBank + 0.78 * southHills);
                if (bankMask > 0.005) {
                    float hillH = -0.17 + 0.30 * bankMask + 0.065 * sin(turnN * 6.28318530718 * 5.0 + 1.1);
                    float hN = hillH + 0.13 * (crown.x - 0.5) + 0.055 * (leaf.y - 0.43) + 0.032 * (leaf.w - 0.37) - qyN;
                    float tint = sq(sat(0.71 * crown.y + 0.97 * leaf.w - 0.39));
                    vec3 soil = vec3(0.003, 0.011, 0.016) + tint * vec3(0.019, 0.046, 0.033);
                    float nearFog = 1.0 - exp(-(0.357 + veil) * (0.00297 * dNear + 0.18 * ridge(qyN, 0.055)));
                    soil = mix(soil, vec3(0.063, 0.142, 0.289), nearFog * 0.65);
                    sky = mix(sky, soil, smoothstep(-0.001, 0.001, hN) * smoothstep(1.5, 6.0, dNear) * smoothstep(0.02, 0.28, bankMask));
                }
            }
        }
    }

    // Nadir-safe nocturnal valley mist fallback below the horizon if a ray ever misses ground/water.
    float belowMask = 1.0 - smoothstep(-0.14, 0.02, elev);
    if (belowMask > 0.001) {
        vec4 vTex = fieldAt(dirXZ * 2.4 + vec2(0.08 * sin(t), 0.08 * cos(t)));
        vec3 deepValley = vec3(0.012, 0.032, 0.068) * (0.65 + 0.55 * vTex.y);
        sky = mix(sky, deepValley, belowMask * 0.82);
    }
    return sky;
}

vec3 mountain(vec3 eye, vec3 ray, float t) {
    float authoredW = 1.0;
    if (rigChanged()) {
        float zFwd = smoothstep(0.32, 0.70, ray.z);
        float elevOk = 1.0 - smoothstep(0.46, 0.76, ray.y);
        float eyeOk = (1.0 - smoothstep(14.0, 32.0, abs(eye.z))) * (1.0 - smoothstep(16.0, 36.0, abs(eye.x)));
        authoredW = zFwd * elevOk * eyeOk;
    }
    vec3 auth = vec3(0.0);
    if (authoredW > 0.0001) { auth = mountainAuthored(eye, ray, t); }
    if (authoredW >= 0.9999) { return auth; }
    vec3 dome = mountainDome(eye, ray, t);
    if (authoredW <= 0.0001) { return dome; }
    return mix(dome, auth, authoredW);
}

float river(float z) {
    float mainFlow = 10.011+6.97*cos(0.163*(z-20.0))+0.107*(z-20.0)+2.4*sin(0.313*z);
    float wall = smoothstep(21.0,25.0,z)*(1.0-smoothstep(33.0,38.0,z));
    return mix(mainFlow,55.76-1.52*z,wall);
}
float embankment(vec2 p) {
    return abs(p.x-river(p.y))-8.031-0.913*noise2(p*0.344);
}

// Stagger houses on the opposite bank. Each cluster looks into the same
// water from above and from below through the reflected ray.
vec3 village(vec3 eye, vec3 ray, float t) {
    vec3 sky = mountain(eye,ray,t);
    bool moved = rigChanged();
    float motion = acreView();
    if (!moved && (ray.y>0.097 || ray.z<=0.0)) { return sky; }
    if (moved && (abs(ray.z)<0.023 || (ray.y>=0.0 && eye.y>=1.061))) { return sky; }
    // Composite distant banks in signed depth order. The foreground
    // houses take over as a bank becomes close or nearly edge-on.
    for (int i = 0; i<11; i++) {
        if (!moved && i>=7) { break; }
        float f = float(i);
        if (ray.z<0.0) { f = 10.0-f; }
        float z = 181.0/(1.0+0.123*f*f);
        if (f>6.0) { z = -53.71-(f-7.0)*(29.73+0.871*f); }
        float d = (z-eye.z)/max(0.1,ray.z);
        float opacity = 1.0;
        if (moved) {
            d = (z-eye.z)/ray.z;
            opacity = smoothstep(0.023,0.293,abs(ray.z))*smoothstep(3.0,17.0,abs(z-eye.z));
            if (f>6.0 || ray.z<0.0) { opacity *= motion; }
        }
        if (d<=0.0 || opacity<=0.0) { continue; }
        vec2 p = eye.xy+d*ray.xy;
        float x = p.x-river(z);
        float span = 1.793+0.81*fract(f*0.631);
        float j = floor(x/span);
        float key = hashCell(ivec2(vec2(j,17.0+f)));
        float gap = abs(x)-7.907;
        if (gap<0.0 || gap>=21.0 || (x<0.0 && f>2.0 && f<7.0)) { continue; }
        float ridgeLine = 0.21+0.0687*gap+0.19*sin(x*0.373+f)+0.34*key;
        float y = p.y+4.67-ridgeLine;
        if (y>3.7 || (ray.y<0.0 && p.y< -4.87)) { continue; }
        float group = noise2(vec2(f,j*0.319));
        float halfW = 0.61+0.283*key;
        float dx = abs(fract(x/span)-0.5)*2.0/halfW;
        float roof = 0.426+0.419*key+0.46*sq(1.0-dx)+0.171*sq(sq(dx));
        float shingle = smoothstep(0.123,0.317,key)*smoothstep(0.12,1.0,gap)*(1.0-smoothstep(0.91,1.07,dx));
        shingle *= smoothstep(0.301,0.538,group)*(1.0-smoothstep(6.0,21.0,gap));
        float window = ridge(y-0.286,0.143)*(0.183+0.817*smoothstep(-0.4,0.18,sin(13.0*dx)));
        float wall = 1.0-smoothstep(0.68,0.895,dx);
        float lit = sat(0.637+0.38*cos(key*21.71+2.0*t));
        vec3 timber = vec3(0.024,0.051,0.081)*(0.49+0.31*key);
        vec3 building = timber+vec3(8.153,2.159,0.294)*window*wall*flame*lit;
        building += vec3(0.67,0.217,0.053)*ridge(y-roof+0.17,0.089)*flame*lit;
        sky = mix(sky,building,shingle*(1.0-smoothstep(roof,roof+0.071,y))*smoothstep(0.0,5.0,d)*opacity);
        float path = ridge(y+0.13,0.147)*ridge(dx-0.63,0.19)*(1.0-smoothstep(5.0,17.0,gap));
        sky += vec3(3.37,0.927,0.13)*path*key*opacity;
    }
    return sky;
}
// Trace light from the procession at the far bend in several depth
// bands. The lowest strings follow switchbacks on the hillsides.
vec3 procession(vec3 eye, vec3 ray, float depth, float t) {
    bool moved = rigChanged();
    float motion = acreView();
    vec2 dir = ray.xy/max(ray.z,0.17);
    if (!moved && (dir.y>0.27 || dir.y< -0.16 || depth<40.0)) { return vec3(0.0); }
    if (depth<=2.0) { return vec3(0.0); }
    vec3 glow = vec3(0.0);
    for (int j = 0; j<12; j++) {
        if (!moved && j>=4) { break; }
        float band = float(j);
        float f = band;
        float z = 61.0+26.17*f;
        vec2 n = vec2(0.0,1.0);
        if (j>=4) {
            // Lantern groups use distinct hill bearings and offsets. They
            // remain fixed in the valley when the camera crosses a ridge.
            float key = hashCell(ivec2(vec2(band,433.0)));
            float phi = 1.319+0.521*(band-4.0)+0.171*(key-0.5);
            n = vec2(sin(phi),cos(phi));
            z = 58.17+72.9*key;
            f = floor(3.99*hashCell(ivec2(vec2(band,121.0))));
        }
        float d = (z-eye.z)/max(0.1,ray.z);
        vec2 p = eye.xy+dir*(z-eye.z);
        float opacity = 1.0;
        if (moved) {
            float along = dot(n,ray.xz);
            if (abs(along)<0.091) { continue; }
            float delta = z-dot(n,eye.xz);
            d = delta/along;
            if (d>=depth || d<=0.0) { continue; }
            vec3 site = eye+ray*d;
            p = vec2(dot(site.xz,vec2(n.y,-n.x)),site.y);
            opacity = smoothstep(0.091,0.49,abs(along))*smoothstep(1.71,17.13,abs(delta));
            if (j>=4) {
                opacity *= motion*(1.0-smoothstep(0.47,0.71,abs(p.x/z)));
                opacity *= 1.0-smoothstep(0.47,0.83,site.z/max(0.001,length(site.xz)));
            }
            if (opacity<=0.0 || abs(p.x)>1.71*z || abs(p.y)>0.47*z) { continue; }
        }
        if (d>=depth || d<0.0) { continue; }
        float x = p.x/z;
        float y = p.y/z;
        float shelf = -0.026+0.092*abs(x-0.13)*sin(f+0.39)+0.014*sin(17.0*x+4.13*f);
        vec2 q = turn(p,0.217+f*1.319)*(1.36-0.253*f)+vec2(0.149*sin(p.y*0.794),0.213*sin(p.x*1.19));
        if (f>=2.0) {
            q -= vec2(1.31*sin(t+f),1.33*sin(t*2.0-f));
            shelf += 0.081+0.031*cos(6.31*x+f);
        }
        vec2 cell = floor(q);
        float seed = hashCell(ivec2(cell+vec2(17.0,band)));
        float bright = hashCell(ivec2(cell+vec2(0.0,134.0+band)));
        vec2 c = fract(q)-vec2(0.251+seed*0.471,0.279+0.431*fract(seed*41.91));
        float width = 0.008+0.0034*f;
        float line = ridge(y-shelf,width);
        float path = ridge(x-0.09,0.39+0.026*f)*line;
        float fire = smoothstep(0.441,0.971,bright);
        float dotR = length(c);
        float glowR = ridge(dotR,0.161)*0.41+ridge(dotR,0.073)*1.91;
        glowR *= 1.0-smoothstep(0.19,0.249,dotR);
        float strength = 1.0;
        if (f>=2.0) {
            strength = 0.619;
            path = ridge(x-0.079,0.293)*ridge(y-shelf,0.071);
            fire = smoothstep(0.833,0.966,bright);
        }
        float lamp = fire*glowR*(0.78+0.22*sin(3.0*t+13.17*seed));
        vec3 light = vec3(8.16,2.171,0.34)*lamp+vec3(0.131,0.029,0.01)*ridge(y-shelf,0.067);
        glow += light*strength*(0.37+0.71*flame)*path*smoothstep(0.0,3.51,depth-d)*opacity;
    }
    return glow;
}
// The near turn of the river runs along a timber quay. Trace the
// veranda and swept roof faces in the local frame of the waterfront.
vec4 waterfront(vec3 eye, vec3 ray, float limit, float t) {
    vec2 N = vec2(0.54962,0.83539);
    vec2 U = vec2(N.y,-N.x);
    float along = dot(ray.xz,N);
    vec4 best = vec4(0.0,0.0,0.0,limit);
    if (along<0.113 || ray.y>0.611) { return best; }
    float rcp = 1.0/along;
    float z0 = dot(eye.xz,N);
    float dx = dot(ray.xz,U);
    for (int j = 0; j<3; j++) {
        float f = float(2-j);
        float d = (35.156+f*1.573-z0)*rcp;
        if (d<0.0 || d-0.417>best.a) { continue; }
        vec3 p = eye+d*ray;
        float v = p.y+4.67-0.133-0.416*f;
        if (p.x<7.4 || p.x>26.1 || v< -0.34 || v>3.3) { continue; }
        float lateral = dot(p.xz,U)+0.331*f;
        float clump = noise2(vec2(lateral*0.376,12.41*f));
        if (p.x<11.5+1.47*f || clump<0.291) { continue; }
        float cell = floor(lateral/1.731);
        float key = hashCell(ivec2(vec2(cell,11.0+f)));
        float a = hashCell(ivec2(vec2(cell,89.0+f)));
        float u = lateral-1.731*(cell+0.5)+0.14*(key-0.5);
        float base = 0.261*a+0.041*f+0.31*abs(sin(1.91*cell+3.413*f));
        float r = 0.339+0.256*a;
        float height = 0.513+floor(1.594*key)*0.289;
        float edge = abs(u)/r;
        float y = v-base;
        float visible = smoothstep(7.91,11.0,p.x)*(1.0-smoothstep(23.51,25.99,p.x));
        float warm = 0.73+0.17*cos(3.0*t+a*34.0)+0.22*flame;
        float crack = 0.51+0.47*ridge(fract(u*4.11)-0.31,0.314);
        vec3 wood = vec3(0.047,0.031,0.027)*crack;
        vec3 gold = vec3(3.31,1.113,0.221)*warm*(0.49+0.44*a);
        gold *= 0.271+0.911*smoothstep(0.381,0.748,key);
        float yFloor = fract((height-y)*2.81);
        float bay = abs(fract(u*3.61+0.5)-0.5);
        float win = (1.0-smoothstep(0.29,0.437,bay))*ridge(yFloor-0.481,0.25);
        win *= smoothstep(0.101,0.274,y)*smoothstep(0.11,0.46,hashCell(ivec2(vec2(floor(lateral*3.61),6.0+floor(y*2.81)))));
        if (edge<0.943 && y<height && y> -0.251 && key>0.13 && visible>0.15 && d<best.a) {
            vec3 walls = wood+gold*win*visible;
            walls += gold*0.43*ridge(height-y-0.09,0.04)*visible;
            walls += vec3(0.098,0.047,0.013)*crack*sat(height-y);
            if (y<0.031) { walls = vec3(0.016,0.023,0.027)*crack; }
            best = vec4(walls,d);
        }
        // Roof extends over the facade. The rise towards the ridge is
        // linear in the depth of each tile, with a kick up at the ends.
        float pitch = 0.831;
        float den = pitch*along-ray.y;
        if (abs(den)<0.001) { continue; }
        float lift = 0.159*sq(sq(sat(edge*0.921)));
        float delta = (v-base-height-lift-0.181)/den;
        float depth = delta*along;
        float eave = abs(u+delta*dx)/(r+0.112);
        if (eave<=1.0 && depth>=-0.219 && depth<0.381 && d+delta<best.a && key>0.13 && visible>0.15) {
            float tile = 0.604+0.371*cos(97.0*(u+delta*dx));
            vec3 roof = vec3(0.031,0.077,0.156)*tile;
            roof += vec3(0.064,0.119,0.187)*ridge(depth-0.346,0.031);
            roof += gold*visible*0.217*ridge(depth+0.213,0.057);
            best = vec4(roof,d+delta);
        }
    }
    // A thicket at the waterline leaves glimpses of the facades.
    float dist = (34.787-z0)*rcp;
    vec3 p = eye+dist*ray;
    if (dist>0.0 && dist<best.a && p.x>8.9 && p.x<32.0 && p.y> -4.67 && p.y< -1.71) {
        float s = dot(p.xz,U);
        float id = floor(s*0.69);
        float seed = hashCell(ivec2(vec2(id,271.0)));
        float x = fract(s*0.69)-0.41-0.166*seed;
        float y = p.y+4.67;
        vec4 fol = fieldAt(vec2(s*0.467,y*0.693));
        float rough = 0.68*(fol.y-0.49)+0.57*(fol.w-0.5);
        float h = 0.241+2.086*sq(seed);
        float radius = (0.19+0.234*seed);
        float branch = abs(x-0.091*sin(y*3.71))*(1.411+0.4*y);
        vec2 twig = vec2(x/radius,(y-h*0.74)/(0.51*h));
        float canopy = length(twig);
        canopy = min(canopy,length((twig-vec2(-0.681,0.07+0.29*seed))*1.32));
        canopy = min(canopy,length((twig-vec2(0.61,-0.49+0.72*seed))*1.37))+rough;
        float shrubs = 0.067+0.329*fol.x+0.174*fol.z;
        if (canopy<0.97 || (branch<0.041 && y<h) || y<shrubs) {
            vec3 leaves = vec3(0.011,0.031,0.027)*(0.24+0.71*fol.w);
            leaves += vec3(0.173,0.081,0.013)*ridge(canopy-0.89,0.16)*fol.z*fol.w*sat(1.31*twig.x);
            best = vec4(leaves,dist);
        }
    }
    return best;
}

// Trace the same occupied volumes from the river, the terraces and the air.
float quayInv(float x) { return flank(x)/max(0.0000001,abs(x)); }

float quayBlock(vec3 o, vec3 inv, vec3 span, float limit) {
    vec3 a = (-span-o)*inv;
    vec3 b = (span-o)*inv;
    vec3 lo = min(a,b);
    vec3 hi = max(a,b);
    float d = max(lo.x,max(lo.y,lo.z));
    if (d>0.0001 && d<min(limit,min(hi.x,min(hi.y,hi.z)))) { return d; }
    return limit;
}

vec4 quayGrove(vec3 o, vec3 v, vec3 inv, float floorY, float seed, vec4 prior) {
    float h = min(0.37+1.77*sq(seed),(0.47-floorY)/1.307);
    float r = 0.317+0.249*seed;
    vec3 q = o-vec3(0.163*(seed-0.5),floorY+0.709*h,-0.71);
    vec3 scale = vec3(r,0.593*h,0.831*r);
    vec3 u = q/scale;
    vec3 d = v/scale;
    float k = 1.0/dot(d,d);
    float a = -k*dot(u,d);
    vec3 foot = u+a*d;
    float disc = k*(1.0-dot(foot,foot));
    vec4 best = prior;
    if (disc>0.0) {
        float depth = a-sqrt(disc);
        if (depth>0.0001 && depth<best.w) {
            vec3 p = u+depth*d;
            vec4 leaf = fieldAt(vec2(p.x+0.31*p.z+seed,p.y-0.71*p.z)*1.17);
            float edge = 1.0-sat(-dot(p,v));
            vec3 canopy = vec3(0.011,0.031,0.027)*(0.24+0.71*leaf.w);
            canopy += vec3(0.173,0.081,0.013)*edge*leaf.z*leaf.w*sat(1.31*p.x);
            best = vec4(canopy,depth);
        }
    }
    float trunk = quayBlock(q+vec3(0.0,0.71*h,0.0),inv,vec3(0.041,0.79*h,0.041),best.w);
    if (trunk<best.w) { return vec4(0.011,0.019,0.021,trunk); }
    return best;
}

vec4 quayHouse(vec3 o, vec3 v, vec3 inv, float base, float r, float key, float a, float t, vec4 prior) {
    float height = 0.513+floor(1.594*key)*0.289;
    float top = base+height+0.497;
    float pitch = 0.831;
    float depth = quayBlock(o-vec3(0.0,0.5*(top-4.77),0.0),inv,vec3(0.943*r,0.5*(top+4.77),0.381),prior.w);
    if (o.y+depth*v.y>top-pitch*abs(o.z+depth*v.z)) { depth = prior.w; }
    float roofT = depth;
    // The overhanging tiled wings sweep up at both ends. Shear each
    // plane in its own frame to preserve the ridge from oblique views.
    float eave = r+0.112;
    for (int wing = 0; wing<2; wing++) {
        float slope = pitch*(2.0*float(wing)-1.0);
        float offsetZ = 0.3*(2.0*float(wing)-1.0);
        for (int j = -1; j<=1; j++) {
            float tilt = float(j)*0.311;
            float offsetX = 0.79*eave*float(j);
            float width = 0.58*eave;
            if (j!=0) { width = 0.21*eave; }
            float rise = o.y-top+slope*o.z-tilt*(o.x-0.58*eave*float(j));
            vec3 q = vec3(o.x-offsetX,rise,o.z-offsetZ);
            vec3 w = vec3(inv.x,quayInv(v.y+slope*v.z-tilt*v.x),inv.z);
            roofT = quayBlock(q,w,vec3(width+0.0001,0.039,0.3001),roofT);
        }
    }
    if (roofT>=prior.w) { return prior; }
    vec3 p = o+roofT*v;
    float warm = 0.73+0.17*cos(3.0*t+a*34.0)+0.22*flame;
    vec3 gold = vec3(3.31,1.113,0.221)*warm*(0.49+0.44*a);
    gold *= 0.271+0.911*smoothstep(0.381,0.748,key);
    float aa = min(0.33,roofT*rigFov()/min(resolution.y,resolution.x*1.131));
    if (roofT<depth) {
        float tile = 0.604+0.371*cos(97.0*p.x)*(1.0-smoothstep(0.01,0.069,aa));
        vec3 roof = vec3(0.031,0.077,0.156)*tile;
        roof += vec3(0.064,0.119,0.187)*ridge(abs(p.z)-0.035,0.031);
        roof += gold*0.217*ridge(abs(p.z)-0.594,0.057);
        return vec4(roof,roofT);
    }
    float u = p.x;
    if (0.943*r-abs(p.x)<0.381-abs(p.z)) { u = p.z; }
    float y = p.y-base;
    float crack = 0.51+0.47*ridge(fract(u*4.11)-0.31,0.314);
    float yFloor = fract((height-y)*2.81);
    float bay = abs(fract(u*3.61+0.5)-0.5);
    float win = (1.0-smoothstep(0.29,0.437,bay))*ridge(yFloor-0.481,0.25);
    win = mix(win,0.31,smoothstep(0.049,0.23,aa));
    win *= smoothstep(0.101,0.274,y)*(1.0-smoothstep(height-0.07,height+0.01,y));
    win *= smoothstep(0.11,0.46,hashCell(ivec2(vec2(floor(u*3.61)+floor(key*37.0),6.0+floor(y*2.81)))));
    vec3 walls = vec3(0.047,0.031,0.027)*crack+gold*win;
    walls += gold*0.43*ridge(height-y-0.09,0.04);
    walls += vec3(0.098,0.047,0.013)*crack*sat(height-y);
    if (y<0.031) {
        vec2 joints = vec2(u*3.71,p.y*6.13);
        joints.x += 0.49*floor(joints.y);
        float mortar = max(abs(fract(joints.x)-0.5),abs(fract(joints.y)-0.5));
        vec3 stone = vec3(0.021,0.039,0.053)*(0.47+0.59*hashCell(ivec2(floor(joints))));
        walls = stone*(1.0-0.47*smoothstep(0.39,0.49,mortar));
    }
    return vec4(walls,depth);
}

vec4 quayRow(vec3 eye, vec3 ray, vec4 prior, float t, vec2 origin, vec2 n, float row, float salt) {
    vec2 u = vec2(n.y,-n.x);
    vec2 rel = eye.xz-origin;
    vec3 o = vec3(dot(rel,u),eye.y,dot(rel,n)-0.381);
    vec3 v = vec3(dot(ray.xz,u),ray.y,dot(ray.xz,n));
    vec3 inv = vec3(quayInv(v.x),quayInv(v.y),quayInv(v.z));
    bool original = row>=0.0;
    float high = 0.49;
    if (original) { high = -1.31; }
    vec2 zRange = (vec2(-1.217,0.617)-vec2(o.z))*inv.z;
    vec2 yRange = (vec2(-4.67,high)-vec2(o.y))*inv.y;
    float entry = max(0.0,max(min(zRange.x,zRange.y),min(yRange.x,yRange.y)));
    float exitT = min(prior.w,min(max(zRange.x,zRange.y),max(yRange.x,yRange.y)));
    if (entry>=exitT) { return prior; }
    float shift = 0.0;
    if (original) { shift = 0.331*row; }
    float x0 = o.x+entry*v.x+shift;
    float x1 = o.x+exitT*v.x+shift;
    float span = 3.0;
    if (original) { span = 6.0; }
    float lo = max(-span,floor(min(x0,x1)/1.731));
    float hi = min(span-1.0,floor(max(x0,x1)/1.731));
    vec4 best = prior;
    for (int i = 0; i<12; i++) {
        float cell = lo+float(i);
        if (cell>hi) { break; }
        float key = hashCell(ivec2(vec2(cell,11.0+salt)));
        float a = hashCell(ivec2(vec2(cell,89.0+salt)));
        float lateral = 1.731*(cell+0.5)-0.14*(key-0.5);
        vec2 center = origin+u*(lateral-shift);
        vec3 q = o-vec3(lateral-shift,0.0,0.0);
        float level = -4.67;
    float base = 0.261*a+0.31*abs(sin(1.91*cell+3.413*salt));
        float density = key;
        if (original) {
            if (center.x<11.5+1.47*row || center.x>25.99) { continue; }
            base += level+0.133+0.457*row;
            if (noise2(vec2(lateral*0.376,12.41*row))<0.291) { density = 0.0; }
        } else {
            if (abs(center.x-river(center.y))<8.9) { continue; }
            level = paddyLevel(center);
            if (level> -1.55) { continue; }
            base = min(-1.11,level+0.151+base);
            density *= smoothstep(0.17,0.51,hashCell(ivec2(vec2(cell,227.0+salt))));
        }
        if (density>0.131) {
            best = quayHouse(q,v,inv,base,0.339+0.256*a,key,a,t,best);
        }
        if (row<0.5 && (density<0.29 || a>0.731)) {
            best = quayGrove(q,v,inv,level,hashCell(ivec2(vec2(cell,271.0+salt))),best);
        }
    }
    return best;
}

vec4 townView(vec3 eye, vec3 ray, vec4 prior, float t, bool mirror) {
    float motion = acreView();
    float replace = motion*smoothstep(0.0,17.0,length(camera()-shotEye()));
    vec4 view = prior;
    bool alongQuay = ray.x>0.0 && ray.y<0.0;
    if (mirror) { alongQuay = eye.y< -4.1; }
    if (replace<1.0 && alongQuay) {
        vec4 quay = waterfront(eye,ray,prior.w,t);
        if (quay.w<prior.w && (!rigChanged() || quay.w>0.0)) { view = quay; }
    }
    if (!rigChanged() || motion<=0.0) { return view; }
    if (replace>0.0) {
        vec2 n = vec2(0.54962,0.83539);
        vec4 current = prior;
        for (int i = 0; i<3; i++) {
            float row = float(i);
            current = quayRow(eye,ray,current,t,n*(35.156+row*1.573),n,row,row);
        }
        view = mix(view,current,replace);
    }

    // Occupy separate bends of the river, aligned with the local bank.
    // A whole cluster fits its strip, including the canopy and eaves.
    vec2 levels = (vec2(-4.67,0.49)-vec2(eye.y))*quayInv(ray.y);
    float start = max(0.001,min(levels.x,levels.y));
    float stopT = min(min(131.0,view.w),max(levels.x,levels.y));
    vec4 closest = view;
    if (start<stopT) {
        float first = floor((eye.z+ray.z*start)/14.0);
        float last = floor((eye.z+ray.z*stopT)/14.0);
        for (int i = 0; i<11; i++) {
            float strip = first+flank(ray.z)*float(i);
            if (abs(strip-first)>abs(last-first)) { break; }
            if (strip>=0.0 && (strip<3.0 || replace<=0.0)) { continue; }
            for (int j = 0; j<2; j++) {
                float side = 2.0*float(j)-1.0;
                float salt = 401.0+strip*19.0+7.0*side;
                float key = hashCell(ivec2(vec2(strip,391.0+side)));
                if (key<0.12) { continue; }
                float z = (strip+0.5)*14.0+1.47*(key-0.5);
                float bank = river(z);
                float gap = 10.31+3.79*hashCell(ivec2(vec2(strip,77.0+side)));
                vec2 center = vec2(bank+side*gap,z);
                vec2 offset = center-eye.xz;
                float nearT = clamp(dot(offset,ray.xz)/max(0.000001,dot(ray.xz,ray.xz)),start,stopT);
                vec2 miss = offset-nearT*ray.xz;
                if (dot(miss,miss)>31.0) { continue; }
                float slope = (river(z+1.0)-river(z-1.0))*0.5;
                vec2 normal = side*normalize(vec2(1.0,-slope));
                closest = quayRow(eye,ray,closest,t,center,normal,-1.0,salt);
            }
        }
    }
    if (closest.w<view.w) {
        float follow = motion*(1.0-smoothstep(91.0,131.0,closest.w));
        if (eye.z+ray.z*closest.w>0.0) { follow *= replace; }
        view = mix(view,closest,follow);
    }
    if (mirror) { view = vec4(view.rgb+motion*procession(eye,ray,view.w,t),view.w); }
    return view;
}

vec3 ground(vec3 p, vec3 ray, float t, float sunlit) {
    vec2 stalk = p.xz*vec2(2.171,2.47)+vec2(0.056*sin(t+0.91*p.z),0.0);
    vec4 clump = fieldAt(stalk*0.44);
    vec4 straw = fieldAt(stalk*vec2(1.119,0.517));
    float blade = smoothstep(0.21,0.714,0.34*straw.y+0.79*clump.x);
    float tuft = 0.346*straw.w+0.547*clump.z;
    vec3 deepPaddy = vec3(0.002,0.009,0.011);
    vec3 lushGrass = vec3(0.044,0.113,0.036);
    vec3 leaves = mix(deepPaddy,lushGrass,blade);
    vec3 moonSheen = vec3(0.08,0.17,0.317)*pow(tuft,7.0);
    vec3 amber = vec3(0.261,0.102,0.013)*flame*smoothstep(0.59,0.95,tuft)*(0.28+0.72*sunlit);
    return leaves*(0.267+0.61*tuft*(0.297+0.55*sunlit))+moonSheen+amber;
}
vec3 bankLight(vec3 p, float t, vec3 col) {
    vec4 grove = fieldAt(p.xz*0.17);
    float thicket = 0.407*grove.x+0.44*grove.y+0.124*grove.w;
    vec3 trees = col*(0.23+0.77*thicket);
    float d = abs(embankment(p.xz));
    float trail = ridge(d-1.477,0.67)+0.273*ridge(d-7.11,1.713);
    vec2 house = p.xz*vec2(1.19,0.671);
    vec2 j = floor(house);
    float key = hashCell(ivec2(j));
    vec2 delta = fract(house)-vec2(0.207+0.519*key,0.241+0.467*fract(key*21.03));
    float a = 0.629+0.34*cos(2.0*t+key*38.17);
    float lights = key*trail*(ridge(length(delta),0.124)+0.039*ridge(length(delta),0.41));
    return trees+vec3(10.0,3.17,0.51)*lights*flame*a;
}
// Spill follows the same lanterns that cast a reflection in the paddy.
vec3 terraceGrass(vec3 p, vec3 ray, vec4 info, float t) {
    vec3 wet = ground(p,ray,t,transmission(p));
    float fiber = noise2(p.xz*vec2(53.0,47.0));
    float light = 0.0;
    if (info.y<6.0) {
        for (int j = 0; j<8; j++) {
            vec4 bulb = texelFetch(poseTex,ivec2(0,152+int(info.y)*8+j),0);
            vec3 d = bulb.xyz-p;
            float flicker = 0.71+0.29*cos(3.0*t+bulb.w*29.131);
            light += 0.041*flicker/(0.037+dot(d,d));
        }
    }
    wet *= 0.711+0.77*fiber;
    wet += vec3(0.649,0.276,0.031)*light*flame*(0.31+fiber);
    if (info.z>1.5) { wet *= 0.79+info.w*1.393; }
    // The cut face of the bank exposes compacted earth below the turf.
    // Follow its height as well as its footprint down to the lower pool.
    float cut = -p.y-0.39*info.y;
    if (cut>0.0) {
        vec2 strata = vec2(p.x+0.46*p.z,p.z-0.58*p.x);
        vec2 relief = strata*3.7+vec2(2.8,8.3)*cut;
        float loam = noise2(relief+vec2(0.16,0.43)*sin(51.0*cut));
        float grit = noise2(4.7*relief+vec2(-17.0,31.0)*cut);
        float seep = smoothstep(0.24,0.39,cut+0.06*(grit-0.5));
        float moss = smoothstep(0.34,0.69,loam+0.35*grit-1.23*cut);
        vec3 layer = mix(vec3(0.039,0.024,0.019),vec3(0.026,0.056,0.018),moss);
        layer *= (0.24+0.81*grit+0.35*loam)*(1.0-0.49*seep);
        layer += vec3(0.014,0.026,0.061)*seep*sq(grit);
        layer += vec3(0.49,0.172,0.04)*light*flame*(0.17+0.51*loam+0.23*grit);
        wet = mix(wet,layer,smoothstep(0.0,0.062,cut));
    }
    return wet;
}
vec3 terraceWater(vec3 p, vec3 ray, vec3 eye, float t, float edge) {
    vec2 flow = vec2(cos(t * 2.0), sin(t * 2.0));
    float eddy = fbm(p.xz * vec2(2.4, 3.8) + flow * 0.55);
    float current = noise2(p.xz * vec2(7.0, 18.0) + flow * 0.8 + vec2(eddy * 1.8));
    vec3 up = normalize(vec3((eddy - 0.5) * 0.022, 1.0, (current - 0.5) * 0.071));
    vec3 bounce = reflect(ray, up);
    bounce.y = max(0.002, bounce.y);
    bounce = normalize(bounce);
    vec3 rh = paddyFlight(p,bounce,trace(p, bounce, 140.0,33554431u));
    vec3 skyMirror = village(p, bounce, t) * 1.43;
    vec3 reflection = skyMirror;
    if (rh.y > -0.5) {
        vec3 rp = p + bounce * rh.x;
        reflection = mix(lanternPaper(rp,bounce,rh,t)*(1.0+step(151.5,rh.y)*3.151), skyMirror, 1.0 - exp(-0.014 * rh.x));
    }
    reflection = townView(p,bounce,vec4(reflection,rh.x),t,true).rgb;

    float bundEdge = exp(-12.0*abs(edge));
    float fres = 0.45 + 0.531 * pow(1.0 - sat(-ray.y), 2.8);
    vec3 col = mix(vec3(0.031, 0.067, 0.131), reflection, fres);
    col += vec3(0.079, 0.041, 0.017) * bundEdge * (0.22 + 0.55 * current) * flame;
    return col;
}

vec4 draw(vec2 uv) {
    float t = clockPhase();
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec4 stepHit = terrace(eye,ray);
    float riverT = min(311.0,(eye.y+4.67)/max(0.0001,-ray.y));
    float limit = min(riverT,stepHit.x);
    vec3 hit = paddyFlight(eye,ray,trace(eye,ray,limit,flocks(ray)));
    float depth = hit.x;
    vec3 p = eye+ray*depth;
    vec3 color = vec3(0.0);
    bool needWater = false;
    float waterArg = 0.0;
    bool isRiverWater = false;
    bool needVillage = false;
    bool villageDirect = false;
    if (hit.y>=0.0) {
        color = lanternPaper(p,ray,hit,t);
        color *= mix(1.0,4.8,smoothstep(17.0,53.0,depth));
        if (hit.y>=152.0) { color *= vec3(2.78,2.16,0.799); }
    } else if (stepHit.y>=0.0) {
        if (stepHit.z>0.5) {
            color = terraceGrass(p,ray,stepHit,t);
        } else {
            needWater = true;
            waterArg = stepHit.w;
        }
    } else if (riverT<180.0) {
        float bank = embankment(p.xz);
        if (bank>0.0) {
            color = bankLight(p,t,ground(p,ray,t,transmission(p)));
        } else {
            needWater = true;
            waterArg = bank;
            isRiverWater = true;
        }
        if (riverT>96.0) { needVillage = true; }
    } else {
        needVillage = true;
        villageDirect = true;
    }
    if (needWater) {
        color = terraceWater(p,ray,eye,t,waterArg);
        if (isRiverWater) {
            float ripple = fieldAt(p.xz*vec2(0.29,1.34)+vec2(sin(t),cos(t))).y;
            float lamp = exp(-0.369*abs(waterArg))*sq(ripple);
            color += vec3(0.661,0.18,0.041)*lamp*flame;
        }
    }
    if (needVillage) {
        vec3 distant = village(eye,ray,t);
        color = villageDirect ? distant : mix(color,distant,smoothstep(96.0,180.0,riverT));
    }
    vec4 harbor = townView(eye,ray,vec4(color,depth),t,false);
    color = harbor.rgb;
    depth = harbor.w;

    color += procession(eye,ray,depth,t);
    float haze = 1.0-exp(-min(depth,74.0)*0.00371*(0.37+veil));
    vec3 air = vec3(0.039,0.097,0.24)*(0.64+0.38*ray.y);
    return vec4(mix(color,air,haze),depth);
}

void main() { fragColor = draw((floor(v_texCoord*resolution)+vec2(0.5))/resolution); }
