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
uniform float shutter;
uniform float lamps;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D solarTex;
uniform sampler2D landTex;
uniform sampler2D binsTex;
uniform sampler2D vaporTex;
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

bool moved;
float viewShift;
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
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
vec3 binFrame(vec3 p) {
    vec3 v = p.x*viewMatrix[0].xyz+p.y*viewMatrix[1].xyz-p.z*viewMatrix[2].xyz;
    return vec3(v.xy,-v.z);
}
vec3 camera() {
    float t = 6.28318530718*fract(time);
    return vec3(0.373*(travel-0.5)-0.19,1.564+0.357*(altitude-0.5)+0.019*cos(4.0*t),0.811*(approach-0.5)-0.241);
}
vec3 station() {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.0);
}


vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.29);
    float t = 6.28318530718*fract(time);
    float tall = 1.0-smoothstep(0.61,1.42,resolution.x/resolution.y);
    if (moved) { film *= rigFov(); }
    film = turn(film,0.006*sin(2.0*t));
    vec2 yz = turn(vec2(film.y,0.929-0.052*tall),-0.152-0.021*cos(t+0.69)-0.09*(altitude-0.5));
    vec2 xz = turn(vec2(film.x,yz.y),-0.031-0.021*(travel-0.5)+0.143*tall);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 reciprocal(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.000001));
}
vec2 clipSlabs(vec3 o, vec3 d, vec3 ext, vec2 span) {
    vec3 inv = reciprocal(d);
    vec3 a = (-ext-o)*inv;
    vec3 b = (ext-o)*inv;
    vec3 enter = min(a,b);
    vec3 leave = max(a,b);
    return vec2(max(max(enter.x,enter.y),max(enter.z,span.x)),min(min(leave.x,leave.y),min(leave.z,span.y)));
}

float roundover(float kind) {
    if (kind==4.0) { return 0.019; }
    if (kind==3.0) { return 0.063; }
    return 0.115;
}
// Bevel the fired clay at the rim. Intersect sloping sides of the earthen towers.
vec2 masonry(vec3 o, vec3 d, vec3 e, vec2 span, float key) {
    vec2 bounds = span;
    float r = roundover(floor(key));
    float slope = 0.0;
    if (key<2.0 || key>=14.0) { slope = 0.037*min(min(e.x,e.z)/e.y,1.0); }
    for (int k = 0; k<2; k++) {
        float s = 2.0*float(k)-1.0;
        vec3 a = vec3(o.y+s*o.x,o.y+s*o.z,o.x+s*o.z);
        vec3 b = vec3(d.y+s*d.x,d.y+s*d.z,d.x+s*d.z);
        vec3 l = vec3(e.y+e.x,e.y+e.z,e.x+e.z)-vec3(r);
        vec3 inv = reciprocal(b);
        vec3 enter = (-l-a)*inv;
        vec3 exitT = (l-a)*inv;
        vec3 nearT = min(enter,exitT);
        vec3 farT = max(enter,exitT);
        bounds = vec2(max(bounds.x,max(nearT.x,max(nearT.y,nearT.z))),min(bounds.y,min(farT.x,min(farT.y,farT.z))));
        if (slope>0.0) {
            vec2 dw = s*d.xz+vec2(slope*d.y);
            vec2 dist = (e.xz-s*o.xz-vec2(slope*(o.y+e.y)))*reciprocal(vec3(dw,1.0)).xy;
            if (dw.x<0.0) { bounds.x = max(bounds.x,dist.x); } else { bounds.y = min(bounds.y,dist.x); }
            if (dw.y<0.0) { bounds.x = max(bounds.x,dist.y); } else { bounds.y = min(bounds.y,dist.y); }
        }
    }
    return bounds;
}
vec3 trace(vec3 eye, vec3 ray, int row, float start, float limit, ivec2 sunCell) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 along = ray;
    if (moved) { along = binFrame(ray); }
    vec2 slope = along.xy/max(vec2(0.000001),abs(along.xy)+vec2(max(along.z,0.0)));
    ivec2 cell = clamp(ivec2((slope+vec2(1.0))*vec2(48.0,32.0)),ivec2(0),ivec2(95,63));
    if (row == 64) { cell = sunCell; }
    for (int g = 0; g<20; g++) {
        if (!moved && g>=10) { break; }
        if (g==12 || g==19) { continue; }
        // Later groups start beyond the foreground stalls, terraces and keep.
        // A closer solid already masks the whole remaining depth interval.
        if (!moved && row==0 && ray.z>0.0 && g>=3) {
            float z = eye.z+ray.z*best.x;
            if (z<3.61 || (g>=5 && z<5.37) || (g>=7 && z<16.71) || (g>=8 && z<37.41) || (g==9 && z<47.61)) { break; }
        }
        vec4 bits = texelFetch(binsTex,cell+ivec2(96*g,row),0);
        if (along.z<=0.0 && row<64) { bits = vec4(16777215.0); }
        if (dot(bits,vec4(1.0))<0.5) { continue; }
        for (int lane = 0; lane<4; lane++) {
            uint mask = uint(bits[lane]);
            for (int j = 0; j<24; j++) {
                if (mask==0u) { break; }
                uint first = mask & (~mask+1u);
                mask = mask & (mask-1u);
                int i = 96*g+24*lane+int(floatBitsToUint(float(first))>>23u)-127;
                vec4 center = texelFetch(boundsTex,ivec2(0,i),0);
                vec3 rel = eye-center.xyz;
                vec3 box = texelFetch(boundsTex,ivec2(1,i),0).xyz;
                vec2 test = clipSlabs(rel,ray,box,vec2(start,best.x));
                if (test.y<=test.x) { continue; }
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 o = vec3(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                vec3 d = vec3(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                vec2 slab = clipSlabs(o,d,vec3(u.w,v.w,w.w),vec2(-1000.0,1000.0));
                if (slab.x>=min(slab.y,best.x)) { continue; }
                if (center.w<5.0 || center.w>=14.0 || floor(center.w)==8.0) {
                    slab = masonry(o,d,vec3(u.w,v.w,w.w),slab,center.w);
                }
                // A thin curved sheet with deep cuts between the palm leaflets.
                if (floor(center.w)==10.0) {
                    vec3 dim = vec3(u.w,v.w,w.w);
                    vec3 a = o/dim;
                    vec3 b = d/dim;
                    float aa = 0.89*b.y*b.y;
                    float bb = 0.89*a.y*b.y-0.5*b.z;
                    float cc = 0.89*(a.y*a.y-1.0)-a.z;
                    float disc = bb*bb-aa*cc;
                    if (disc<=0.0) { continue; }
                    float safe = -bb-(step(0.0,bb)*2.0-1.0)*sqrt(disc);
                    for (int root = 0; root<2; root++) {
                        float dist = safe/max(0.00000001,aa);
                        if (root==1) { dist = cc/safe; }
                        if (dist<=start || dist>=best.x || dist<slab.x-0.001 || dist>slab.y+0.001) { continue; }
                        vec3 pt = (o+dist*d)/dim;
                        float cut = 1.0-sq(pt.y);
                        float rib = fract(11.271*pt.y-1.431*abs(pt.x)+0.079*sin(17.0*pt.y));
                        if (center.w>=10.81) { cut *= 0.151+0.849*smoothstep(0.063,0.407,rib); }
                        if (sq(pt.x)<cut) { best = vec3(dist,float(i),0.007); }
                    }
                    continue;
                }
                if (center.w>=9.0 && center.w<12.0) {
                    vec3 extent = vec3(u.w,v.w,w.w);
                    vec3 a = o/extent;
                    vec3 b = d/extent;
                    float aa = max(0.0000001,dot(b,b));
                    float mid = -dot(a,b)/aa;
                    vec3 radial = a+mid*b;
                    float gap = 1.0-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    float dt = sqrt(gap/aa);
                    slab = vec2(mid-dt,mid+dt);
                }
                if (center.w>=12.0 && center.w<14.0) {
                    float aa = dot(d.xz,d.xz);
                    float mid = -dot(o.xz,d.xz)/max(0.0000001,aa);
                    vec2 radial = o.xz+mid*d.xz;
                    float gap = u.w*u.w-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    float dt = sqrt(gap/max(0.0000001,aa));
                    slab = vec2(max(mid-dt,slab.x),min(mid+dt,slab.y));
                }
                if (slab.x>start && slab.x<min(slab.y,best.x)) {
                    best = vec3(slab.x,float(i),slab.y-slab.x);
                }
            }
        }
    }
    return best;
}
vec3 sun() { return normalize(vec3(-0.51,0.217,1.0)); }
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
vec2 volumeAt(vec3 p) {
    vec3 q = min(fract(p)*64.0,vec3(63.99991));
    float z = floor(q.z);
    vec2 tile = vec2(z-8.0*floor(z/8.0),floor(z/8.0));
    vec2 coord = q.xy+tile*65.0;
    ivec2 i = ivec2(coord);
    vec2 u = fract(coord);
    vec4 a = mix(texelFetch(vaporTex,i,0),texelFetch(vaporTex,i+ivec2(1,0),0),u.x);
    vec4 b = mix(texelFetch(vaporTex,i+ivec2(0,1),0),texelFetch(vaporTex,i+ivec2(1,1),0),u.x);
    vec4 f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// Sheared cellular folds in the lower deck and a faster ragged underlayer.
float deck(vec3 p) {
    vec3 uv = p*vec3(0.193,0.373,0.217)+vec3(0.579,0.413,0.769);
    vec2 base = volumeAt(uv+vec3(0.171,0.0,-0.117)*p.y);
    vec2 scud = volumeAt(uv*3.27+vec3(0.134*base.x,0.0,-0.091*base.x));
    float center = 1.49+0.28*(base.x-0.5);
    float depth = 0.457+0.66*base.x;
    float loft = 1.0-sq((p.y-center)/depth);
    return sat(0.71*loft+2.77*(base.x-0.511)+0.81*(scud.x-0.51)+0.021*base.y);
}

// Integrate storm cells along each camera ray. The low break reveals direct sun below the rain shelf.
vec2 ridgeChart(vec3 ray, float cutoff, float side) {
    float horizontal = length(ray.xz);
    if (horizontal < 0.00001) { return vec2(0.0,ray.y/cutoff); }
    if (!moved || ray.z>=0.40848744*horizontal) { return ray.xy/max(cutoff,ray.z); }
    float angle = atan(abs(ray.x),ray.z);
    float u = angle-1.15;
    float span = tan(1.15)+1.2*u+(1.0/sq(cos(1.15))-1.2)*0.15*(1.0-exp(-u/0.15));
    float magnify = 1.1+(1.0/cos(1.15)-1.1)*exp(-u*4.0);
    float east = 1.0;
    if (ray.x<0.0) { east = -1.0; }
    return vec2(span*east*side,ray.y/max(cutoff,horizontal/magnify));
}
vec4 rainShelf(vec3 rd, float side) {
    vec2 slope = ridgeChart(rd,0.08,side);
    float t = 6.28318530718*fract(time);
    float el = max(0.0,rd.y);
    float az = slope.x;
    float mu = sat(dot(sun(),rd));
    float gap = exp(-sq((az+0.487)*3.091));
    float falloff = exp(-sq((slope.y-0.213)*10.721));
    float rag = fbm(slope*vec2(12.371,36.61)+vec2(0.517*cos(t),0.343*sin(t)));
    float lace = fbm(slope*vec2(31.17,57.23)+vec2(2.713*rag,0.651*sin(t)));
    float light = gap*falloff*(0.281+1.319*lace);
    float phase = 0.081/pow(1.4489-1.34*mu,1.5);
    vec3 sky = mix(vec3(0.361,0.411,0.449),vec3(0.034,0.134,0.197),sat(slope.y*1.793));
    sky += vec3(2.11,0.686,0.077)*light*(0.21+1.21*rag);
    sky += vec3(3.21,1.61,0.34)*gap*exp(-sq((slope.y-0.216)*45.9));
    float tau = 1.0;
    vec3 clouds = vec3(0.0);
    for (int i = 0; i<14; i++) {
        float s = (float(i)+0.5)/14.0;
        float dist = (0.488+1.881*s)/(el+0.03);
        vec3 q = rd*dist+vec3(0.211*sin(t),0.0,0.173*cos(t));
        float rho = deck(q);
        if (rho<=0.001) { continue; }
        float d = 0.653*deck(q+sun()*0.213)+0.347*deck(q+sun()*0.61);
        float shield = exp(-4.71*d-0.93*rho);
        float stepA = 1.0-exp(-rho*0.811/(0.11+el));
        vec3 ambient = mix(vec3(0.009,0.043,0.064),vec3(0.327,0.503,0.673),sat(0.36+0.77*(q.y-1.21)-0.471*rho));
        vec3 gold = vec3(1.0,0.443,0.179)*(0.046+0.297*phase)*shield*(0.293+gap);
        clouds += tau*stepA*(ambient+gold+vec3(0.037,0.084,0.103)*shield);
        tau *= 1.0-stepA;
        if (tau<0.007) { break; }
    }
    float torn = 0.131*(rag-0.5)+0.17*(fbm(slope*vec2(3.2,11.7))-0.5);
    float lid = smoothstep(0.127,0.183,slope.y-0.113*gap+torn);
    vec3 skyField = mix(sky,clouds+tau*sky,lid);
    skyField += vec3(0.961,0.316,0.073)*light*lid;
    return vec4(skyField*(0.293+0.613*rag+0.551*lace),1.0);
}
vec3 foothills(vec3 eye, vec3 ray, float side) {
    vec3 sky = rainShelf(ray,side).rgb;
    vec2 dir = ridgeChart(ray,0.09,side);
    float slit = exp(-sq((dir.x+0.51)*3.719));
    for (int k = 0; k < 4; k++) {
        float layer = float(k);
        float farZ = 143.0-21.0*layer;
        vec2 a = (eye.xy+dir*(farZ-eye.z))/farZ;
        float x = a.x*(6.1+layer*0.881)+61.71*layer;
        float peak = fbm(vec2(x,8.23+layer));
        float h = 0.087+0.137*peak-0.043*layer;
        float below = h-a.y;
        if (below > 0.0) {
            float crag = fbm(vec2(12.0*x,21.0*below+32.0*peak));
            vec3 ridgeCol = vec3(0.159,0.107,0.089)*(0.389+1.13*crag);
            vec3 hazeCol = mix(vec3(0.23,0.29,0.336),vec3(0.891,0.419,0.17),slit);
            sky = mix(ridgeCol,hazeCol,0.1+(3.0-layer)*0.136+0.221*sat(below*11.0));
        }
    }
    return sky;
}
vec3 horizon(vec3 eye, vec3 ray) {
    vec3 base = foothills(eye,ray,1.0);
    if (moved && ray.z<0.0 && abs(ray.x)<-0.2*ray.z) {
        float weight = 0.5*(1.0-smoothstep(0.0,-0.2*ray.z,abs(ray.x)));
        return mix(base,foothills(eye,ray,-1.0),weight);
    }
    return base;
}

vec4 gritAt(vec2 q) {
    vec2 s = q*512.0;
    ivec2 i = ivec2(floor(fract(q)*512.0));
    ivec2 j = (i+ivec2(1)) & ivec2(511);
    vec2 f = fract(s);
    vec4 a = mix(texelFetch(landTex,i,0),texelFetch(landTex,ivec2(j.x,i.y),0),f.x);
    vec4 b = mix(texelFetch(landTex,ivec2(i.x,j.y),0),texelFetch(landTex,j,0),f.x);
    return mix(a,b,f.y);
}

float star(vec2 uv, float blur) {
    vec2 a = abs(uv);
    vec2 b = abs(vec2(uv.x+uv.y,uv.x-uv.y))*0.707107;
    float shaft = abs(min(min(a.x,a.y),min(b.x,b.y)));
    float border = min(max(a.x,a.y),max(b.x,b.y));
    float bar = min(shaft,abs(border-0.381));
    float diamond = abs(max(max(a.x,a.y),max(b.x,b.y))-0.313);
    float spoke = abs(shaft-0.119);
    return smoothstep(0.009,0.043+blur,min(min(diamond,bar),spoke));
}

// Rain on each exposed stone tread. The light streak runs through the lantern's reflected position.
vec3 pavement(vec3 p, vec3 ray, vec3 n, vec3 local, vec3 extent, float t, float lit) {
    vec2 uv = vec2(p.x,p.z+p.y*0.711);
    vec4 s = gritAt(uv*0.214);
    vec4 f = gritAt(uv*0.791);
    float joint = abs(fract(p.x*1.369+0.31*floor(p.z*2.21)+s.y*0.017)-0.5);
    float nosing = 1.0-smoothstep(0.008,0.054,min(extent.y-local.y,extent.z+local.z));
    float puddle = smoothstep(0.35,0.654,s.x*0.71+f.x*0.29+0.137);
    vec2 grid = p.xz*2.14;
    float drop = hashCell(ivec2(floor(grid)));
    float cycle = fract(4.0*fract(time)+drop);
    vec2 dp = fract(grid)-vec2(0.5);
    float dist = length(dp);
    float ring = sin(114.0*dist-47.0*cycle)*exp(-sq((dist-cycle*0.439)*14.0))*(1.0-cycle);
    vec2 tilt = (s.yz+0.461*f.yz)*(0.29-0.211*puddle)+dp*0.19*ring;
    vec3 normal = normalize(n+vec3(tilt.x,0.167*nosing,tilt.y));
    float fres = 0.041+0.959*pow(1.0-sat(-dot(normal,ray)),3.2);
    vec3 mud = mix(vec3(0.087,0.043,0.027),vec3(0.342,0.199,0.132),s.x);
    mud *= (0.623+0.716*f.w)*(0.326+0.351*lit+0.21*n.y)*(1.0-0.393*puddle);
    float front = smoothstep(0.003,0.051,extent.y-local.y);
    vec3 reflected = reflect(ray,normal);
    float lane = reflected.x/max(0.04,reflected.z);
    float lamp = exp(-sq((lane-0.229+0.21*(s.x-0.5))*28.9))+0.23*exp(-sq((lane-0.371)*41.0));
    vec3 gold = vec3(6.91,2.43,0.196)*lamp*(0.211+0.869*lamps);
    vec3 teal = vec3(0.143,0.246,0.343)*(0.591+0.731*s.x);
    vec3 gleam = (teal+gold)*(0.29+0.88*fres)*(0.36+0.63*puddle);
    mud += gleam*(0.073+0.927*n.y)*(0.761+0.329*ring);
    mud += (teal+gold)*nosing*(0.064+0.686*sq(f.w))*(1.0-0.8*front);
    return mud*(0.21+0.79*smoothstep(0.0,0.039,joint));
}

vec3 objectLightRefined(vec3 p, vec3 ray, vec3 hit, float t, float sunlit) {
    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex, ivec2(0, i), 0);
    vec4 u = texelFetch(poseTex, ivec2(1, i), 0);
    vec4 v = texelFetch(poseTex, ivec2(2, i), 0);
    vec4 w = texelFetch(poseTex, ivec2(3, i), 0);
    vec3 rel = p - origin.xyz;
    vec3 q = vec3(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    vec3 size = vec3(u.w, v.w, w.w);
    float key = origin.w;

    vec3 edge = size - abs(q);
    float kind = floor(key);
    if (key<2.0 || key>=14.0) {
        float taper = 0.037*min(min(size.x,size.z)/size.y,1.0)*(q.y+size.y);
        edge -= vec3(taper,0.0,taper);
    }
    vec3 normal = u.xyz * mix(-1.0, 1.0, step(0.0, q.x));
    if (edge.y < edge.x) { normal = v.xyz * mix(-1.0, 1.0, step(0.0, q.y)); }
    if (edge.z < min(edge.x, edge.y)) { normal = w.xyz * mix(-1.0, 1.0, step(0.0, q.z)); }

    if (key<5.0 || key>=14.0 || kind==8.0) {
        float r = roundover(kind);
        vec3 corner = max(vec3(0.0),vec3(r*1.33)-edge)*(2.0*step(vec3(0.0),q)-vec3(1.0));
        if (dot(corner,corner)>0.000001) { normal = normalize(corner.x*u.xyz+corner.y*v.xyz+corner.z*w.xyz); }
    }
    if (kind==4.0) { return pavement(p,ray,normal,q,size,t,sunlit); }
    if (kind>=9.0 && kind<12.0) {
        vec3 axis = q/(size*size);
        normal = normalize(u.xyz*axis.x+v.xyz*axis.y+w.xyz*axis.z);
    } else if (kind==12.0 || kind==13.0) {
        if (edge.y>0.00015) { normal = normalize(q.x*u.xyz+q.z*w.xyz); }
    }
    vec2 wall = vec2(q.x+q.z,p.y);
    if (normal.y>0.89) { wall = p.xz; }
    vec4 a = gritAt(wall*0.127);
    vec4 b = gritAt(wall*0.473+vec2(a.x,-a.x)*0.037);
    vec4 c = gritAt(wall*vec2(0.913,0.054));
    float rainRun = c.x;
    float clay = a.x;
    float plaster = b.x;
    float grit = mix(b.w,0.43,smoothstep(3.41,14.21,hit.x));
    vec3 wet = normalize(normal+vec3(a.y+0.81*b.y,a.z+0.71*b.z,c.y)*0.237);
    vec3 view = reflect(ray,wet);
    float spec = smoothstep(0.149,0.731,view.y);
    float fres = pow(1.0-sat(-dot(wet,ray)),3.0);
    vec3 gloss = vec3(0.361,0.527,0.737)*(0.117+1.03*fres)*spec;
    gloss += vec3(0.661,0.929,1.39)*sq(sq(sat(dot(view,normalize(vec3(-0.61,0.641,0.31))))))*fres;
    if (kind==11.0) {
        if (key==11.0) { return vec3(0.143,0.061,0.027)+vec3(0.241,0.257,0.273)*spec; }
        vec3 pearl = mix(vec3(0.249,0.107,0.073),vec3(0.357,0.371,0.407),smoothstep(0.04,0.27,fract(key)));
        return pearl*(0.751+0.79*fres)+vec3(0.83,0.661,0.419)*sq(spec);
    }
    if (kind==9.0 || kind==13.0) {
        float lathe = 0.963+0.037*cos(p.y*83.0);
        float stripe = abs(fract(4.71*p.y)-0.41);
        float drip = exp(-sq((c.x-0.621)*21.0))*sat(c.y+0.56);
        float motif = abs(fract(atan(q.x,q.z+0.00001)*7.639)-0.5);
        float band = exp(-sq((p.y-1.321)*21.0));
        gloss += vec3(0.53,0.711,0.811)*(0.107+0.833*spec)*drip;
        float relief = 0.811+0.189*smoothstep(0.013,0.093,stripe);
        vec3 glaze = vec3(0.479,0.157,0.051)*relief*lathe*(0.231+0.679*a.x+0.717*b.w);
        gloss += vec3(0.161,0.224,0.281)*smoothstep(0.17,0.83,wet.y)*smoothstep(0.34,0.79,-wet.z);
        glaze *= 1.0-0.811*band*(1.0-smoothstep(0.07,0.19,abs(motif-abs(p.y-1.321)*7.0)));
        return glaze*(0.276+0.517*sat(wet.y)+0.73*sat(-wet.x))+gloss*(0.241+1.319*sq(b.x));
    }
    if (kind==10.0) {
        float x = q.x/size.x;
        float y = q.y/size.y;
        float rib = exp(-sq(x*19.0));
        float pin = abs(fract(y*12.1-abs(x)*1.57)-0.5);
        float green = 0.19+0.479*abs(wet.y)+0.471*a.x+0.161*b.w;
        normal = normalize(v.xyz*(y*1.13)-w.xyz+u.xyz*x);
        float flash = pow(sat(dot(normal,normalize(vec3(-0.041,0.93,-0.41)))),17.0);
        vec3 leaf = mix(vec3(0.021,0.049,0.009),vec3(0.074,0.149,0.023),fract(key));
        return leaf*green*(0.441+0.461*pin+0.67*rib)+vec3(0.113,0.161,0.221)*flash+gloss*0.29;
    }
    if (kind==6.0 || kind==12.0) {
        float grain = noise2(vec2((q.x+q.z)*131.0,q.y*4.07));
        return vec3(0.161,0.077,0.031)*(0.19+0.49*grain+0.531*a.x)+gloss*0.511;
    }
    if (kind==7.0) {

        float stripe = fract(q.z * 2.83);
        float redStripe = smoothstep(0.18, 0.24, stripe) * (1.0 - smoothstep(0.56, 0.62, stripe));
        float darkStripe = smoothstep(0.76, 0.80, stripe) * (1.0 - smoothstep(0.90, 0.94, stripe));
        vec3 cloth = mix(vec3(0.68, 0.48, 0.30), vec3(0.42, 0.048, 0.032), redStripe);
        cloth = mix(cloth, vec3(0.06, 0.04, 0.03), darkStripe);
        float weave = 0.72 + 0.36 * noise2(vec2(q.x * 38.0, q.z * 38.0));
        return cloth * weave * (0.21 + 0.47 * sunlit + 0.241 * rainRun);
    }

    if (kind==5.0) {
        vec2 st = vec2(q.x/size.x+q.z/size.z,q.y/size.y);
        float mesh = star(fract(st*vec2(0.917,1.871))-vec2(0.5),0.021);
        return vec3(0.089,0.031,0.012)+vec3(7.81,3.36,0.561)*lamps*mesh*(0.671+0.61*grit);
    }
    // Warm sun-baked terracotta ochre mud-plaster darkened by monsoon rain streaks
    vec3 deepOchre = vec3(0.16, 0.068, 0.028);
    vec3 warmAdobe = vec3(0.68, 0.32, 0.135);
    vec3 wetSheen = vec3(0.12, 0.22, 0.28);
    vec3 mud = mix(deepOchre, warmAdobe, sat(clay * 0.62 + plaster * 0.38 + 0.14 * fract(key)));
    // Carved geometric mud-brick diamond frieze along top parapet course
    float topBand = smoothstep(size.y - 0.42, size.y - 0.18, q.y) * (1.0 - smoothstep(size.y - 0.10, size.y, q.y));
    if (kind!=1.0 && kind!=14.0) { topBand = 0.0; }
    float frieze = abs(fract(wall.x * 7.5 + wall.y * 7.5) - 0.5) + abs(fract(wall.x * 7.5 - wall.y * 7.5) - 0.5);
    float scar = abs(b.y)+0.787*abs(b.z);
    float chips = 1.0-0.493*smoothstep(0.519,0.739,scar);
    float ledge = 1.0-smoothstep(0.017,0.121,abs(q.y-size.y+0.639));
    float socket = abs(fract(wall.x*2.141)-0.5);
    float cut = smoothstep(0.097,0.066+0.079,socket);
    if (kind==1.0 || kind==14.0 || kind==8.0) {
        chips *= (1.0-0.83*ledge*(1.0-cut))*(1.0-0.231*ledge);
    }
    mud *= chips*(0.819+0.433*grit)*(0.39+1.13*clay);
    float carve = 1.0 - 0.25 * topBand * (1.0-abs(normal.y)) * smoothstep(0.45, 0.72, frieze);

    vec3 color = mud * carve * (0.62 + 0.48 * rainRun) * (0.419 + 0.581 * sunlit + 0.65 * max(0.0, normal.y));
    color += wetSheen * pow(rainRun * grit, 3.2) * (0.28 + 0.72 * sq(normal.y));

    color += vec3(0.131,0.214,0.321)*pow(max(0.0,wet.y),7.0)*grit;
    color += gloss*(0.197+1.09*sq(grit))*(0.617+0.383*step(1.0,key));
    color *= mix(vec3(0.917,0.927,1.051),vec3(1.181,0.963,0.813),sat(0.531-0.39*normal.x+0.12*sunlit));
    if (kind==0.0 || kind==3.0 || kind==2.0) {
        float drip = smoothstep(0.461,0.793,rainRun+0.104*c.y);
        return color*(1.0-0.38*drip);
    }
    if (kind==14.0) {
        float torch = fract(0.291*(p.x+0.31*p.z))-0.51;
        float cone = p.y-23.619-0.739*sin(p.z*1.39);
        float flood = exp(-sq(cone*0.671)-sq(torch*4.31/(1.0+0.4*max(cone,0.0))));
        flood += 1.77*exp(-sq(cone*3.41)-sq(torch*28.43));
        color += vec3(2.49,0.921,0.131)*flood*lamps;
        color += vec3(0.721,0.331,0.109)*sat(-normal.x)*(0.21+0.79*clay);
    }
    // Ornate Moroccan arched mashrabiya star-lattice windows casting warm amber lantern light onto wet walls
    vec2 grid = wall / vec2(1.83, 2.31) + vec2(fract(key), 0.36);
    vec2 cell = fract(grid) - vec2(0.5);
    float salt = hashCell(ivec2(floor(grid) + vec2(floor(31.0 * key))));
    float crown = length(vec2(cell.x, max(0.0, cell.y - 0.092) * 1.3));
    float arch = max(crown, -cell.y * 0.88);
    float reveal = min(size.x + size.z - abs(q.x) - abs(q.z), size.y - abs(q.y));
    float frame = smoothstep(0.281, 0.423, reveal) * step(0.121+0.223*smoothstep(14.0,26.0,hit.x), salt) * step(abs(normal.y), 0.4);

    float emit = smoothstep(0.541,0.837,salt);
    float edgeGlow = exp(-9.5 * abs(arch - 0.169));
    color += vec3(0.311, 0.107, 0.019) * edgeGlow * frame * lamps * emit;
    if (frame > 0.05 && arch < 0.159) {
        // 8-point Moroccan geometric star-rosette lattice
        float screen = mix(star(fract(cell*vec2(4.51,5.71))-vec2(0.5),0.043),0.48,smoothstep(8.0,28.0,hit.x));
        float gate = smoothstep(0.10, 0.15, 0.50 + cell.x - shutter * 0.24 - salt * 0.28);
        float plank = fract(wall.x*8.29);
        float groove = smoothstep(0.043,0.17,min(plank,1.0-plank));
        float crosspiece = smoothstep(0.39,0.47,abs(fract(2.971*wall.y)-0.5));
        float strip = 0.291+0.671*groove+0.571*crosspiece;
        float warmth = strip*(0.61+0.39*rainRun)*(0.636+0.511*grit);
        vec3 cedar = vec3(0.087,0.039,0.021)*warmth+vec3(0.093,0.057,0.024)*sq(sat(-cell.x*6.91));
        color = mix(color*0.661,cedar,smoothstep(0.0,0.031,0.159-arch));
        color += vec3(3.4, 1.25, 0.167) * lamps * gate * screen * frame * emit * (0.45 + 0.55 * salt) * smoothstep(0.0, 0.055, 0.153 - arch);
    }
    return color;
}

vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = leaving();
    vec3 eye = station();
    vec3 ray = viewRay(uv);
    vec3 hit = trace(eye,ray,0,0.001,161.0,ivec2(0));
    float t = 6.28318530718*fract(time);
    if (hit.y<0.0) { return vec4(horizon(eye,ray),hit.x); }
    vec3 p = eye+ray*hit.x;
    float lit = transmission(p);
    vec3 color = objectLightRefined(p,ray,hit,t,lit);
    float rain = noise2(p.xz*0.046+vec2(sin(t),cos(t))*0.19);
    float air = 1.0-exp(-hit.x*(0.0049+0.0091*veil)*(0.78+0.44*rain));
    float gold = exp(-sq(length(ray-sun())*3.081));
    vec3 haze = mix(vec3(0.163,0.187,0.204),vec3(1.137,0.447,0.131),gold);
    float valley = exp(-sq((p.y-4.3)*0.166))*smoothstep(7.1,28.0,hit.x)*(0.061+0.199*rain);
    color = mix(color,vec3(0.559,0.311,0.174),valley);
    vec3 litStone = mix(color,haze,air);
    return vec4(litStone,hit.x);
}

void main() { fragColor = draw(v_texCoord); }
