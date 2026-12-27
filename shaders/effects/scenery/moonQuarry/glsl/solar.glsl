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
uniform float orbHeight;
uniform float orbit;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D binsTex;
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

float tau() { return fract(time)*6.28318530718; }
float bell(float x) { return exp(-x*x); }

vec3 camera() {
    float a = tau();
    return vec3(2.631*(travel-0.5)+0.451*sin(2.0*a),1.071+1.141*altitude,3.271*(approach-0.5));
}
vec3 source() {
    return vec3(0.513,4.141+1.971*orbHeight,13.1);
}
vec3 viewRay(vec2 uv) {
    float phase = tau();
    float tall = 1.0-smoothstep(0.61,1.37,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.201);
    film = turn(film,0.017*sin(phase)+0.017*sin(3.0*phase));
    vec3 offset = source()-camera();
    float yaw = atan(offset.x,offset.z)-0.193+0.211*tall+0.045*sin(phase)+0.057*sin(2.0*phase);
    float pitch = atan(offset.y,length(offset.xz))-0.117-0.051*tall;
    vec2 yz = turn(vec2(film.y,0.989-0.369*tall),-pitch);
    vec2 xz = turn(vec2(film.x,yz.y),-yaw);
    return normalize(vec3(xz.x,yz.x,xz.y));
}

float polarity(float x) { return 2.0*step(0.0,x)-1.0; }

vec3 reciprocal(vec3 ray) {
    vec3 direction = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    return direction/max(abs(ray),vec3(0.0000001));
}

// Transform into crystal coordinates before clipping. Each cut removes
// a pair of opposing corners. The same planes give the normals at the hit.
vec3 cutA(float k) { return vec3(1.0,0.193*k,0.83); }
vec3 cutB(float k) { return vec3(-0.78,0.127*k,1.0); }
vec3 cutC(float k) { return vec3(0.63*k,1.0,-0.97); }
vec3 cutD(float k) { return vec3(-0.41,1.0,0.91); }
vec3 cutE(float k) { return vec3(1.0,-1.0,0.29*k); }
vec3 cutF(float k) { return vec3(0.88,0.86,-0.19*k); }

vec3 limitsA(float k, float blocky) {
    return vec3(1.21+0.17*k,1.32-0.19*k,1.28+0.23*k)+vec3(0.391,0.397,0.711)*blocky;
}
vec3 limitsB(float k, float blocky) {
    return vec3(1.42-0.21*k,1.19+0.19*k,1.22-0.11*k)+vec3(0.771,0.791,0.633)*blocky;
}

vec2 clipSlabs(vec3 o, vec3 d, vec3 ext, vec2 span) {
    vec3 inv = reciprocal(d);
    vec3 a = (-ext-o)*inv;
    vec3 b = (ext-o)*inv;
    vec3 enter = min(a,b);
    vec3 leave = max(a,b);
    return vec2(max(max(enter.x,enter.y),max(enter.z,span.x)),min(min(leave.x,leave.y),min(leave.z,span.y)));
}
vec3 axesA(vec3 q, float k) {
    return vec3(dot(cutA(k),q),dot(cutB(k),q),dot(cutC(k),q));
}
vec3 axesB(vec3 q, float k) {
    return vec3(dot(cutD(k),q),dot(cutE(k),q),dot(cutF(k),q));
}
// Cut fissures into the solid after analytic clipping. The interval
// bounds the search even for a grazing ray through a narrow chip.
vec3 facets(vec3 p) {
    return vec3(dot(p,vec3(1.91,-0.31,0.57)),dot(p,vec3(0.51,1.37,0.47)),dot(p,vec3(-0.91,0.69,2.11)));
}
float chisel(vec3 q, float k) {
    vec3 p = q+vec3(k,0.411*k,-0.731*k);
    vec3 a = abs(fract(facets(p))-vec3(0.5));
    float ridge = max(a.x,max(a.y,a.z));
    vec3 b = abs(fract(4.37*p.zxy+1.61*a)-vec3(0.5));
    float seam = min(b.x,min(b.y,b.z));
    return 0.009+0.149*ridge+0.119*seam+0.183*max(0.0,0.161-abs(a.x-a.y));
}
float relief(vec3 q, float k) {
    vec3 r = max(abs(q),max(abs(axesA(q,k))/limitsA(k,0.0),abs(axesB(q,k))/limitsB(k,0.0)));
    return max(r.x,max(r.y,r.z))-1.0+chisel(q,k);
}
// Walk the ray between creases of the folded coordinates. While those
// slopes are fixed, the active support planes bound the largest facets
// from below. The seam can close from either side of each groove.
float nearestCut(vec3 v) { return min(v.x,min(v.y,v.z)); }
vec2 leading(vec3 p, vec3 slope) {
    vec3 x = abs(p);
    if (x.x>=max(x.y,x.z)) { return vec2(x.x,polarity(p.x)*slope.x); }
    if (x.y>=x.z) { return vec2(x.y,polarity(p.y)*slope.y); }
    return vec2(x.z,polarity(p.z)*slope.z);
}
float crag(vec3 o, vec3 d, float k, vec2 span) {
    vec3 u = facets(d);
    vec3 delta = reciprocal(u);
    vec3 offsets = vec3(k,0.411*k,-0.731*k);
    vec3 da = axesA(d,k)/limitsA(k,0.0);
    vec3 db = axesB(d,k)/limitsB(k,0.0);
    float speed = max(length(d),0.0001);
    float eps = 0.000012/speed;
    vec3 entry = o+d*span.x;
    float t = 0.0;
    for (int j = 0; j<96; j++) {
        vec3 q = entry+d*t;
        vec3 p = q+offsets;
        vec3 m = facets(p);
        vec3 f = fract(m)-vec3(0.5);
        vec3 a = abs(f);
        vec3 slope = u*(2.0*step(vec3(0.0),f)-vec3(1.0));
        vec3 nextFold = (0.5*step(vec3(0.0),u)-0.5*fract(2.0*m))*delta;
        float stopAt = nearestCut(nextFold+vec3(1000000.0)*(vec3(1.0)-step(vec3(0.0000001),abs(u))));
        vec3 b = fract(4.37*p.zxy+1.61*a+vec3(0.5));
        vec3 dbdt = 4.37*d.zxy+1.61*slope;
        vec2 plane = leading(q,d);
        vec2 pa = leading(axesA(q,k)/limitsA(k,0.0),da);
        vec2 pb = leading(axesB(q,k)/limitsB(k,0.0),db);
        if (pa.x>plane.x) { plane = pa; }
        if (pb.x>plane.x) { plane = pb; }
        vec2 ridge = leading(f,u);
        float width = a.x-a.y;
        float rate = polarity(width)*(slope.x-slope.y);
        if (rate<0.0) { stopAt = min(stopAt,-abs(width)/rate); }
        vec2 lip = vec2(0.161-abs(width),-rate);
        vec2 g = plane+vec2(-0.992,0.0)+0.149*ridge+0.183*step(0.0,lip.x)*lip;
        vec3 left = vec3(g.x)+0.119*b;
        vec3 right = vec3(g.x)+0.119*(vec3(1.0)-b);
        if (nearestCut(min(left,right))<0.000002) { return span.x+t; }
        vec3 rise = vec3(g.y)+0.119*dbdt;
        vec3 fall = vec3(g.y)-0.119*dbdt;
        float skip = nearestCut(min(left/max(vec3(0.0000001),-rise),right/max(vec3(0.0000001),-fall)));
        t += max(eps,min(stopAt,skip));
        if (t>=span.y-span.x) { break; }
    }
    return span.y;
}
// Continue the original bench around the open arc. Match the phase of
// the strata at both joins without a discontinuity across the rear axis.
mat4 bankPose(int id) {
    float s = float(id+864);
    float level = float(id/17);
    float sector = float(id%17);
    float a = hashCell(ivec2(vec2(s,3.0)));
    float b = hashCell(ivec2(vec2(s,7.0)));
    float c = hashCell(ivec2(vec2(s,41.0)));
    float d = hashCell(ivec2(vec2(s,21.0)));
    float angle = 3.14159265359+(sector-8.0)*0.11767696151+0.04403*sin(level*1.317)+0.010829*(a-0.5);
    float join = smoothstep(2.0825,4.20068530718,angle);
    float strata = angle*7.73+1.696460033*join;
    float seam = 0.117*sin(strata+level*1.13)+0.091*cos(17.71*angle+1.822123739*join)+0.151*(d-0.5);
    float r = 9.971+level*1.419+seam;
    float shelf = 1.734+0.139*cos(angle*5.713+1.731+1.803274183*join);
    float top = shelf*(level+1.0)+0.339*(b-0.531)+0.213*sin(strata+level);
    float halfH = 1.568+0.229*c;
    vec3 center = vec3(r*sin(angle),top-halfH,6.137+r*cos(angle));
    float yaw = angle+0.137*(a-0.491);
    vec3 axis = normalize(vec3(0.231*(a-0.5),1.0,0.181*(c-0.39)));
    vec3 right = normalize(cross(axis,vec3(sin(yaw),0.0,cos(yaw))));
    vec3 front = cross(right,axis);
    return mat4(vec4(center,c),vec4(right,(0.0717+0.009*b)*r),vec4(axis,halfH),vec4(front,1.137+0.317*c));
}

vec2 backCut(vec3 eye, vec3 ray, vec2 prior) {
    vec2 best = prior;
    vec2 box = clipSlabs(eye-vec3(0.0,6.5,-6.0),ray,vec3(21.5,9.8,10.0),vec2(0.0,prior.x));
    if (box.x>=box.y) { return prior; }
    vec2 p = eye.xz-vec2(0.0,6.137);
    vec2 v = ray.xz;
    float speed = dot(v,v);
    float along = -dot(p,v);
    float perp = sq(p.x*v.y-p.y*v.x);
    float invY = polarity(ray.y)/max(0.0000001,abs(ray.y));
    // Clip to a horizontal band and an annulus per bench. The polar
    // angle varies monotonically across each surviving chord.
    for (int tier = 0; tier<8; tier++) {
        float level = float(tier);
        float lo = (1.595*(level+1.0)-4.49-eye.y)*invY;
        float hi = (1.873*(level+1.0)+0.88-eye.y)*invY;
        float start = max(box.x,min(lo,hi));
        float stop = min(best.x,min(box.y,max(lo,hi)));
        if (start>=stop) { continue; }
        float r = 9.971+level*1.419;
        float gapLo = stop;
        float gapHi = stop;
        if (speed>0.00000001) {
            float outer = sq(r+2.49)*speed-perp;
            if (outer<=0.0) { continue; }
            float reach = sqrt(outer);
            start = max(start,(along-reach)/speed);
            stop = min(stop,(along+reach)/speed);
            if (start>=stop) { continue; }
            float inner = sq(r-2.23)*speed-perp;
            gapLo = stop;
            gapHi = stop;
            if (inner>0.0) {
                float radius = sqrt(inner);
                gapLo = clamp((along-radius)/speed,start,stop);
                gapHi = clamp((along+radius)/speed,start,stop);
            }
        }
        float shift = 0.04403*sin(level*1.317);
        float spread = atan(0.081*r+0.49,r-2.23)+0.007;
        for (int piece = 0; piece<2; piece++) {
            float nearT = start;
            float farT = min(gapLo,best.x);
            if (piece==1) { nearT = gapHi; farT = min(stop,best.x); }
            if (nearT>=farT) { continue; }
            vec2 a = p+v*nearT;
            vec2 b = p+v*farT;
            float first = atan(-a.x,-a.y)-shift;
            float last = atan(-b.x,-b.y)-shift;
            int lower = max(0,8+int(ceil((min(first,last)-spread)/0.11767696151)));
            int upper = min(16,8+int(floor((max(first,last)+spread)/0.11767696151)));
            for (int sector = lower; sector<=upper; sector++) {
                int id = tier*17+sector;
                mat4 frame = bankPose(id);
                vec4 u = frame[1];
                vec4 up = frame[2];
                vec4 w = frame[3];
                vec3 size = vec3(u.w,up.w,w.w);
                vec3 rel = eye-frame[0].xyz;
                vec3 o = vec3(dot(rel,u.xyz),dot(rel,up.xyz),dot(rel,w.xyz))/size;
                vec3 d = vec3(dot(ray,u.xyz),dot(ray,up.xyz),dot(ray,w.xyz))/size;
                vec2 span = clipSlabs(o,d,vec3(1.0),vec2(0.0,best.x));
                if (span.y<=span.x) { continue; }
                float key = frame[0].w;
                span = clipSlabs(axesA(o,key),axesA(d,key),limitsA(key,1.0),span);
                span = clipSlabs(axesB(o,key),axesB(d,key),limitsB(key,1.0),span);
                if (span.y<=span.x) { continue; }
                float depth = span.x;
                if (depth<=0.0) { depth = span.y; }
                if (depth<best.x) { best = vec2(depth,float(864+id)); }
            }
        }
    }
    return best;
}

vec2 trace(vec3 eye, vec3 ray, vec3 dir, int row, float limit) {
    vec2 best = vec2(limit,-1.0);
    vec2 slope = dir.xy/max(vec2(0.000001),abs(dir.xy)+vec2(max(dir.z,0.0)));
    ivec2 cell = clamp(ivec2((slope+vec2(1.0))*vec2(48.0,32.0)),ivec2(0),ivec2(95,63));
    for (int g = 0; g<9; g++) {
        vec4 bits = texelFetch(binsTex,cell+ivec2(96*g,row),0);
        if (dir.z<=0.0) { bits = vec4(16777215.0); }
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
                vec2 test = clipSlabs(rel,ray,box,vec2(0.0,best.x));
                if (test.y<=test.x) { continue; }
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 size = max(vec3(u.w,v.w,w.w),vec3(0.0001));
                vec3 o = vec3(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz))/size;
                vec3 d = vec3(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz))/size;
                vec2 span = clipSlabs(o,d,vec3(1.0),vec2(0.0,best.x));
                if (span.y<=span.x) { continue; }
                float k = center.w;
                float wall = 1.0-step(288.0,float(i));
                span = clipSlabs(axesA(o,k),axesA(d,k),limitsA(k,wall),span);
                span = clipSlabs(axesB(o,k),axesB(d,k),limitsB(k,wall),span);
                if (i>=288 && i<480 && span.x>0.0 && span.x<span.y) { span.x = crag(o,d,k,span); }
                if (span.x>0.0 && span.x<span.y) { best = vec2(span.x,float(i)); }
            }
        }
    }
    return best;
}
vec4 draw(vec2 pixel) {
    vec2 q = pixel/192.0-vec2(1.0);
    vec2 slope = q/(vec2(1.0)-abs(q));
    vec3 ray = normalize(vec3(slope.x,-1.0,slope.y));
    vec2 hit = trace(source(),ray,vec3(ray.x,ray.z,-ray.y),64,50.0);
    hit = backCut(source(),ray,hit);
    return vec4(hit,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
