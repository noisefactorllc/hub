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
uniform sampler2D landTex;
uniform sampler2D peakTex;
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

float tau() { return fract(time)*6.28318530718; }
float bell(float x) { return exp(-x*x); }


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

float quarryView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.27,max(0.19*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float a = tau();
    return vec3(2.631*(travel-0.5)+0.451*sin(2.0*a),1.071+1.141*altitude,3.271*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),7.0);
    vec3 rawEye = eye;
    vec2 delta = eye.xz-vec2(0.0,5.73);
    float reach = length(delta);
    float limit = 7.79+1.23*smoothstep(11.0,17.0,eye.y);
    float downrange = smoothstep(0.59,0.98,delta.y/max(0.001,reach));
    limit += 6.17*downrange;
    if (reach>limit-2.37) {
        float beyond = reach-limit+2.37;
        float scale = (limit-2.37+2.37*beyond/(2.37+beyond))/reach;
        eye = vec3(delta.x*scale,eye.y,5.73+delta.y*scale);
    }
    float lobe = smoothstep(0.29,5.113,abs(eye.x-0.717));
    float chips = smoothstep(0.87,2.71,eye.z)*(0.84+0.97*lobe);
    float fan = smoothstep(0.831,2.99,-eye.x)*(1.0-smoothstep(1.21,3.07,abs(eye.z-4.731)));
    float bed = 0.247+2.37*lobe*lobe+chips+0.741*fan;
    float radial = length(eye.xz-vec2(0.513,13.1));
    float belt = 1.0-smoothstep(6.71,8.97,radial);
    float halo = 1.0-smoothstep(1.331,5.55,radial);
    float lift = (4.41+1.971*orbHeight)*belt+3.431*halo;
    float rim = max(0.0,length(eye.xz-vec2(0.0,6.137))-7.43);
    float terrace = (1.73-0.29*downrange)*rim+0.43+0.93*smoothstep(0.0,3.0,rim);
    float low = max(terrace,max(bed,lift));
    if (eye.y<low+0.21) { eye.y = low+0.0441/(low+0.42-eye.y); }
    if (eye.y>17.0) { eye.y = 17.0+7.0*(eye.y-17.0)/(eye.y-10.0); }
    return mix(rawEye,eye,quarryView());
}
vec3 source() {
    return vec3(0.513,4.141+1.971*orbHeight,13.1);
}
vec3 viewRay(vec2 uv) {
    float phase = tau();
    float tall = 1.0-smoothstep(0.61,1.37,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.201);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.017*sin(phase)+0.017*sin(3.0*phase));
    vec3 offset = source()-shotEye();
    float yaw = atan(offset.x,offset.z)-0.193+0.211*tall+0.045*sin(phase)+0.057*sin(2.0*phase);
    float pitch = atan(offset.y,length(offset.xz))-0.117-0.051*tall;
    vec2 yz = turn(vec2(film.y,0.989-0.369*tall),-pitch);
    vec2 xz = turn(vec2(film.x,yz.y),-yaw);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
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
    bool moving = quarryView()>0.0;
    vec2 best = vec2(limit,-1.0);
    vec2 slope = dir.xy/max(vec2(0.000001),abs(dir.xy)+vec2(abs(dir.z)));
    ivec2 cell = clamp(ivec2((slope+vec2(1.0))*vec2(48.0,32.0)),ivec2(0),ivec2(95,63));
    for (int g = 0; g<9; g++) {
        vec4 bits = texelFetch(binsTex,cell+ivec2(96*g,row),0);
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
                if (span.y<=span.x) { continue; }
                bool chipped = i>=288 && i<480;
                if (span.x<=0.0) {
                    if (!moving) { continue; }
                    if (!chipped) {
                        // A closer object can truncate the far bound.
                        if (span.y<best.x) { best = vec2(span.y,float(i)); }
                        continue;
                    }
                    // The envelope can contain the eye while a fissure is empty.
                    // Match the surface bias of crag before selecting the crossing.
                    float room = 0.001-relief(o,k);
                    if (room>= -0.000002) {
                        float stepScale = 1.0/max(length(d),0.0001);
                        float depth = 0.0;
                        for (int it = 0; it<256; it++) {
                            // Bound support, ridge, groove and lip slopes in local space.
                            float nextT = min(span.y,depth+max(0.0001,0.27*room)*stepScale);
                            // Reserve the tail for grazing passages along a groove.
                            if (it>=224) {
                                nextT = max(nextT,depth+(span.y-depth)/float(256-it));
                            }
                            room = 0.001-relief(o+d*nextT,k);
                            if (room<=0.0) {
                                if (it>=224 || nextT>=span.y) {
                                    for (int n = 0; n<8; n++) {
                                        float mid = 0.5*(depth+nextT);
                                        if (relief(o+d*mid,k)<0.001) { depth = mid; }
                                        else { nextT = mid; }
                                    }
                                }
                                if (nextT<best.x) { best = vec2(nextT,float(i)); }
                                break;
                            }
                            if (nextT>=span.y) { break; }
                            depth = nextT;
                        }
                        continue;
                    }
                }
                if (chipped) { span.x = crag(o,d,k,span); }
                if (span.x>0.0 && span.x<span.y) { best = vec2(span.x,float(i)); }
            }
        }
    }
    return best;
}
// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.

float pitDepth(vec3 eye, vec3 ray, float limit) {
    vec2 origin = eye.xz/0.084+vec2(319.5,85.5);
    vec2 velocity = ray.xz/0.084;
    vec2 inv = reciprocal(ray).xz*0.084;
    vec2 dir = step(vec2(0.0),velocity);
    float span = min(33.0,limit);
    if (quarryView()>0.0) { span = min(46.0,limit); }
    float a = 0.0;
    float checkTo = 0.0;
    for (int k = 0; k<256; k++) {
        if (a>=span) { break; }
        float h = eye.y+ray.y*a;
        if (ray.y>=0.0 && h>3.34) { break; }
        vec2 g = origin+velocity*(a+0.000015);
        if (min(g.x,g.y)<0.0 || g.x>=639.0 || g.y>=511.0) { break; }
        if (a>=checkTo-0.00001) {
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-origin)*inv;
            checkTo = min(span,min(boundary.x,boundary.y));
            float ceiling = texelFetch(peakTex,ivec2(tile),0).x;
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-origin)*inv;
        float b = min(span,min(next.x,next.y));
        ivec2 i = ivec2(cell);
        float h00 = texelFetch(landTex,i,0).x;
        float h10 = texelFetch(landTex,i+ivec2(1,0),0).x;
        float h01 = texelFetch(landTex,i+ivec2(0,1),0).x;
        float h11 = texelFetch(landTex,i+ivec2(1,1),0).x;
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            vec2 uv = origin+velocity*a-cell;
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
// A bank of spoil fills the backs of the benches and grades into the
// broken plain. Heights live at shared grid vertices in world space.
float quarryBank(vec2 id, float view) {
    vec2 v = id*1.571;
    float radius = length(v);
    if (radius<9.171) { return -0.083; }
    vec2 q = vec2(dot(v,vec2(0.087,0.043)),dot(v,vec2(-0.043,0.087)));
    float dust = noise2(q);
    float block = hashCell(ivec2(id));
    float bearing = (v.y-0.119*v.x)/radius;
    float exposure = 1.0-0.273*smoothstep(0.239,0.973,bearing);
    float ramp = 1.137*min(10.93,radius-10.311)*exposure;
    ramp += 0.47*(dust-0.5)+0.39*(block-0.5);
    float apron = smoothstep(20.711,30.19,radius+1.39*(dust-0.5));
    float bed = ramp;
    if (apron>0.0) {
        float fold = noise2(q*0.517+vec2(0.673*dust,0.341*dust));
        float vein = 1.0-abs(2.0*noise2(q*1.713+vec2(1.741,5.371))-1.0);
        float mesas = smoothstep(0.23,0.879,0.71*fold+0.391*dust);
        float hills = 2.719+0.679*block+1.191*dust+mesas*(5.417+2.971*vein);
        float rim = smoothstep(35.73,54.77,radius)*(1.0-smoothstep(59.71,71.13,radius));
        hills += rim*(2.51+3.11*dust);
        bed = mix(ramp,hills,apron);
    }
    // The rear edge of the old atlas lies under the bank even during a
    // small camera departure. The front ledges retain their authored cut.
    float rear = smoothstep(6.7,10.9,-v.y);
    float weight = max(view,rear);
    return mix(-0.083,bed,weight);
}

vec4 bankCorners(vec2 id, float view) {
    return vec4(quarryBank(id,view),quarryBank(id+vec2(1.0,0.0),view),
                quarryBank(id+vec2(0.0,1.0),view),quarryBank(id+vec2(1.0),view));
}

// Solve the height gap on each bilinear patch before crossing its edge.
// Traversal starts inside the pit. Once the ray exits a cell it cannot
// return to it, so only the new pair of corners needs evaluating.
float bankDepth(vec3 eye, vec3 ray, float limit, float view) {
    if (ray.y>=0.0 && eye.y>=19.0) { return 180.0; }
    vec2 origin = (eye.xz-vec2(0.0,6.137))/1.571;
    vec2 velocity = ray.xz/1.571;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 stride = dir*2.0-vec2(1.0);
    vec2 inv = stride/max(abs(velocity),vec2(0.0000001));
    vec2 id = floor(origin);
    vec2 exitAt = (id+dir-origin)*inv;
    vec2 hop = abs(inv);
    float a = 0.0;
    vec4 h = bankCorners(id,view);
    for (int k = 0; k<84; k++) {
        float b = min(limit,min(exitAt.x,exitAt.y));
        float y = eye.y+a*ray.y;
        if (min(y,eye.y+b*ray.y)<=max(max(h.x,h.y),max(h.z,h.w))) {
            vec2 uv = origin+velocity*a-id;
            vec2 sl = vec2(h.y-h.x,h.z-h.x);
            float twist = h.x-h.y-h.z+h.w;
            float c = y-h.x-dot(uv,sl)-twist*uv.x*uv.y;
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
        if (b>=limit || (ray.y>=0.0 && y>=19.0)) { break; }
        if (exitAt.x<=exitAt.y) {
            id.x += stride.x;
            exitAt.x += hop.x;
            float low = quarryBank(id+vec2(dir.x,0.0),view);
            float high = quarryBank(id+vec2(dir.x,1.0),view);
            if (stride.x>0.0) { h = vec4(h.y,low,h.w,high); }
            else { h = vec4(low,h.x,high,h.z); }
        } else {
            id.y += stride.y;
            exitAt.y += hop.y;
            float low = quarryBank(id+vec2(0.0,dir.y),view);
            float high = quarryBank(id+vec2(1.0,dir.y),view);
            if (stride.y>0.0) { h = vec4(h.z,h.w,low,high); }
            else { h = vec4(low,high,h.x,h.y); }
        }
        a = b;
    }
    return 180.0;
}

float terrain(vec3 eye, vec3 ray, float limit) {
    float view = quarryView();
    float land = pitDepth(eye,ray,limit);
    if (view<=0.0) { return land; }
    return min(land,bankDepth(eye,ray,min(limit,land),view));
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec3 v = source()-eye;
    float d = dot(v,ray);
    vec3 radial = v-ray*d;
    float h = 2.941*2.941-dot(radial,radial);
    float limit = 55.0+30.0*quarryView();
    float index = -1.0;
    if (h>0.0 && (d>0.0 || d*d<h)) {
        limit = d-sqrt(h);
        if (limit<=0.0) { limit = d+sqrt(h); }
        index = -2.0;
    }
    vec2 hit = trace(eye,ray,ray,0,limit);
    hit = backCut(eye,ray,hit);
    if (hit.y<0.0) { hit.y = index; }
    float floorD = terrain(eye,ray,hit.x);
    if (floorD<hit.x) { hit = vec2(floorD,-3.0); }
    return vec4(hit,0.0,1.0);
}

void main() { fragColor = draw(v_texCoord); }
