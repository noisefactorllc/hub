#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float arc;
uniform float drift;
uniform sampler2D poseTex;
uniform sampler2D solarTex;
uniform sampler2D landTex;
uniform sampler2D massifTex;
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

float snowView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float phase = 6.28318530718*fract(time);
    return vec3(1.91*(travel-0.5),1.41+0.46*altitude-0.33*approach,4.2*(approach-0.5));

}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.1);
    eye = clamp(eye,vec3(-11.0,0.7,-17.0),vec3(11.0,26.0,26.0));
    // Follow the inside curve to the open edge, then clear the roof.
    float height = 3.73+0.991*arc;
    float ascent = smoothstep(height-1.49,height-0.27,eye.y);
    float sideRoom = sqrt(max(0.0,(height-0.711)*(height-0.711)-(eye.y-0.531)*(eye.y-0.531)));
    float leftWall = 4.61-0.049*eye.z-8.23*sideRoom/height;
    float apron = smoothstep(-16.91,-14.13,eye.z)*(1.0-smoothstep(13.51,20.97,eye.z));
    float roof = 1.0-smoothstep(9.77,15.91,eye.y);
    float edge = mix(leftWall,10.13,ascent);
    eye.x = mix(eye.x,max(eye.x,edge),apron*roof);
    eye.y = max(eye.y,0.53+0.281*smoothstep(1.4,6.0,abs(eye.x)));
    return eye;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.032*cos(2.0*phase));
    vec2 yz = turn(vec2(film.y,0.83),-(0.19-0.15*approach));
    vec2 xz = turn(vec2(film.x,yz.y),-(0.14*(0.5-travel)));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Clip a ray against opposite faces of one bevelled crystal. Keep
// both distances to estimate the optical path through the plate.
vec2 faces(vec2 span, float p, float v, float h) {
    float a = (-h-p)*v;
    float b = (h-p)*v;
    return vec2(max(span.x,min(a,b)),min(span.y,max(a,b)));
}
vec3 inverseRay(vec3 d) {
    vec3 side = step(vec3(0.0),d)*2.0-vec3(1.0);
    return side/max(abs(d),vec3(0.000001));
}
vec2 facetSpan(vec3 p, vec3 d) {
    vec3 inv = inverseRay(d);
    vec3 a = (-vec3(1.0)-p)*inv;
    vec3 b = (vec3(1.0)-p)*inv;
    vec3 nearV = min(a,b);
    vec3 farV = max(a,b);
    vec2 span = vec2(max(nearV.x,max(nearV.y,nearV.z)),min(farV.x,min(farV.y,farV.z)));
    if (span.x>=span.y) { return span; }
    vec3 slant = inverseRay(vec3(d.x+0.53*d.z,d.x-0.81*d.z,d.y-0.37*d.x+0.21*d.z));
    span = faces(span,p.x+0.53*p.z,slant.x,1.317);
    span = faces(span,p.x-0.81*p.z,slant.y,1.493);
    span = faces(span,p.y-0.37*p.x+0.21*p.z,slant.z,1.279);
    return span;
}
// Clip the quadratic to the finite stem. A ray along the axis can
// leave through the cap, and a ray inside starts on the far root.
vec2 pendantSpan(vec3 o, vec3 d) {
    float shift = -dot(o,d)/max(0.0000001,dot(d,d));
    vec3 p = o+shift*d;
    float r = 0.5+0.5*p.y;
    float a = dot(d.xz,d.xz)-0.25*d.y*d.y;
    float b = dot(p.xz,d.xz)-0.5*r*d.y;
    float c = dot(p.xz,p.xz)-r*r;
    vec2 chord = vec2(-10000.0,10000.0);
    if (abs(d.y)>0.0000001) {
        chord = faces(chord,p.y,1.0/d.y,1.0);
    } else if (abs(p.y)>1.0) { return vec2(0.0); }
    if (abs(a)<0.0000001) {
        if (abs(b)<0.0000001) {
            if (c>0.0) { return vec2(0.0); }
        } else {
            float root = -0.5*c/b;
            if (b>0.0) { chord.y = min(chord.y,root); }
            else { chord.x = max(chord.x,root); }
        }
    } else {
        float disc = b*b-a*c;
        if (disc<0.0 && a>0.0) { return vec2(0.0); }
        if (disc>=0.0) {
            float h = -b-(2.0*step(0.0,b)-1.0)*sqrt(disc);
            float first = h/a;
            float last = -b/a;
            if (abs(h)>0.0000001) { last = c/h; }
            float lo = min(first,last);
            float hi = max(first,last);
            if (a>0.0) { chord = vec2(max(chord.x,lo),min(chord.y,hi)); }
            else if (d.y>0.0) { chord.x = max(chord.x,hi); }
            else { chord.y = min(chord.y,lo); }
        }
    }
    return chord+vec2(shift);
}
vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    float motion = snowView();
    ivec2 tile = clamp(ivec2(floor(32.0*ray.xy/max(0.051,ray.z)))+ivec2(48,40),ivec2(0),ivec2(95,79));
    if (motion>0.0) {
        vec2 slope = ray.xy/(abs(ray.xy)+vec2(max(0.0000001,abs(ray.z))));
        tile = clamp(ivec2(floor((slope+vec2(1.0))*vec2(48.0,40.0))),ivec2(0),ivec2(95,79));
        if (ray.z<0.0) { tile.x += 480; }
    }
    for (int g = 0; g < 20; g++) {
        if (g>=9 && motion<=0.0) { break; }
        uint bits = uint(texelFetch(solarTex,tile+ivec2(96*(g%5),80*(g/5)),0).w);
        if (motion<=0.0 && ray.z<=0.051) { bits = 16777215u; }
        for (int j = 0; j < 24; j++) {
            if (bits==0u) { break; }
            uint first = bits & (~bits+1u);
            int slot = int(floatBitsToUint(float(first)) >> 23u)-127;
            bits = bits & (bits-1u);
            int i = g*24+slot;
            if (motion<=0.0 && i>=200) { break; }
            vec3 rel = eye-texelFetch(poseTex,ivec2(0,i),0).xyz;
            if (i>=460) { rel.y += 6.917*(1.0-motion); }
            vec4 u = texelFetch(poseTex,ivec2(1,i),0);
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            vec3 extent = vec3(u.w,v.w,w.w);
            // Analytic tapered icicle, apex at the lower end.
            vec3 a = o/extent;
            vec3 b = d/extent;
            if (motion>0.0) {
                vec2 chord = vec2(0.0);
                if (i<110 || (i>=200 && i<290)) { chord = pendantSpan(a,b); }
                else { chord = facetSpan(a,b); }
                if (chord.x>=chord.y || chord.y<=0.0001) { continue; }
                float depth = chord.x;
                if (depth<=0.0001) { depth = chord.y; }
                if (depth<best.x) { best = vec3(depth,float(i),chord.y-max(0.0,chord.x)); }
                continue;
            }
            if (i>=110) {
                vec2 chord = facetSpan(a,b);
                if (chord.x>0.0 && chord.x<min(best.x,chord.y)) {
                    best = vec3(chord.x,float(i),chord.y-chord.x);
                }
                continue;
            }
            // Shift to closest axis approach before solving the
            // cone. The two roots can be millimetres apart.
            float middle = -dot(a.xz,b.xz)/max(0.000001,dot(b.xz,b.xz));
            a += middle*b;
            float radius = 0.5+0.5*a.y;
            float aa = dot(b.xz,b.xz)-0.25*b.y*b.y;
            float ab = dot(a.xz,b.xz)-radius*0.5*b.y;
            float det = ab*ab-aa*(dot(a.xz,a.xz)-radius*radius);
            if (det < 0.0 || aa < 0.00001) { continue; }
            float nearT = (-ab-sqrt(det))/aa;
            float farT = nearT+2.0*sqrt(det)/aa;
            if (abs(a.y+nearT*b.y) > 1.0) { continue; }
            nearT += middle;
            farT += middle;
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3(nearT,float(i),farT-nearT);
            }
        }
    }
    return best;
}

vec3 sun() { return normalize(vec3(0.771,0.281,1.0)); }

float transmission(vec3 p) {
    vec2 xy = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2(255.5,127.5);
    if (xy.x< -224.0 || xy.y< -112.0 || xy.x>734.99 || xy.y>366.99) { return 1.0; }
    ivec2 base = ivec2(floor(xy))+ivec2(224,112);
    vec2 f = fract(xy);
    vec4 z = vec4(texelFetch(solarTex,base,0).x,texelFetch(solarTex,base+ivec2(1,0),0).x,
                  texelFetch(solarTex,base+ivec2(0,1),0).x,texelFetch(solarTex,base+ivec2(1,1),0).x);
    vec4 amount = smoothstep(vec4(-0.15),vec4(0.36),vec4(p.z)-z+vec4(0.29));
    float light = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    float border = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    float old = smoothstep(0.0,19.0,border);
    float wider = min(min(xy.x+224.0,xy.y+112.0),min(735.0-xy.x,367.0-xy.y));
    return mix(1.0,light,mix(old,smoothstep(0.0,19.0,wider),snowView()));
}

float snowSample(vec2 pixel) {
    ivec2 i = ivec2(floor(pixel))+ivec2(192,576);
    vec2 f = fract(pixel);
    return mix(mix(texelFetch(landTex,i,0).r,texelFetch(landTex,i+ivec2(1,0),0).r,f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0).r,texelFetch(landTex,i+ivec2(1,1),0).r,f.x),f.y);
}

float floorAt(vec2 p) {
    vec2 q = p/0.084+vec2(319.5,85.5);
    float live = snowView();
    vec2 old = clamp(q,vec2(0.0),vec2(638.999,510.999));
    if (live<=0.0 || (q.x==old.x && q.y==old.y)) { return snowSample(old); }
    vec2 nearGrid = clamp(q,vec2(-32.0,-416.0),vec2(671.0,543.0));
    vec2 span = q-nearGrid;
    vec2 pixel = nearGrid+2.0*span/(vec2(1.0)+sqrt(vec2(1.0)+0.324*abs(span)));
    float h = snowSample(clamp(pixel,vec2(-192.0,-576.0),vec2(830.999,702.999)));
    if (live>=1.0) { return h; }
    return mix(snowSample(old),h,live);
}

float terrain(vec3 eye, vec3 ray, float limit) {
    float live = snowView();
    float endT = min(mix(38.0,90.0,live),limit);
    float top = mix(0.661,2.551,live);
    if (eye.y+min(ray.y,0.0)*endT>top) { return 180.0; }
    float d = mix(0.35,0.017,live);
    if (eye.y>top && ray.y<0.0) {
        d = max(d,live*(eye.y-top)/max(0.00001,-ray.y));
    }
    float last = 0.0;
    int count = 60+int(121.0*live);
    for (int k = 0; k < 181; k++) {
        if (k>=count) { break; }
        d = min(d,endT);
        vec3 p = eye+ray*d;
        float h = p.y-floorAt(p.xz);
        if (h < 0.0) {
            for (int i = 0; i < 7; i++) {
                float mid = (last+d)*0.5;
                vec3 pos = eye+ray*mid;
                if (pos.y > floorAt(pos.xz)) { last = mid; } else { d = mid; }
            }
            return d;
        }
        if (d>=endT) { break; }
        last = d;
        float stride = mix(0.06+d*0.039,0.037+d*0.0131+0.00087*d*d,live);
        d += max(stride,mix(0.52,0.413,live)*h);
    }
    return 180.0;
}

float ceilingRadius() { return 3.73+0.991*arc; }
float endOfIce(float x) {
    return 8.97-0.479*(x+2.37)+0.249*cos(x*1.31)+0.107*sin(3.09*x);
}
float bulge(vec3 p) {
    float u = 0.73*p.y+0.491*p.x;
    float broad = p.z+0.317*u+0.291*sin(u*1.31+p.z*0.331);
    float roll = 0.211*cos(3.11*broad)+0.127*sin(1.27*u-1.391*p.z);
    float fold = 0.091*sin(6.17*broad-1.781*u+1.11*cos(p.z+u*2.17));
    return roll+fold;
}

// The land texture carries both the snow bed and a second chart
// unrolled along the glacier. Pendants and eye rays meet the same lip.
vec2 chart(vec3 p) {
    return vec2(0.749*p.y+0.619*p.x,p.z);
}
vec3 hollow(vec2 q) {
    vec2 pos = clamp((q+vec2(6.0,4.0))*32.0-vec2(0.5),vec2(0.0),vec2(638.999,510.999));
    if (snowView()>0.0) {
        pos=clamp((q+vec2(6.0,4.0))*32.0-vec2(0.5),vec2(-192.0,-576.0),vec2(830.999,702.999));
    }
    vec2 f = fract(pos);
    ivec2 a = ivec2(floor(pos))+ivec2(192,576);
    vec3 r = mix(texelFetch(landTex,a,0).yzw,texelFetch(landTex,a+ivec2(1,0),0).yzw,f.x);
    vec3 s = mix(texelFetch(landTex,a+ivec2(0,1),0).yzw,texelFetch(landTex,a+ivec2(1),0).yzw,f.x);
    return mix(r,s,f.y);
}
float vault(vec3 p) {
    float height = ceilingRadius();
    float left = max(0.0,4.61-p.x-0.049*p.z);
    vec2 q = vec2(left/8.23,(p.y-0.531)/height);
    float roof = height*(1.0-length(q));
    float face = p.z-endOfIce(p.x);
    float ripple = bulge(p);
    roof += ripple;
    if (abs(roof)<0.347) { roof += hollow(chart(p)).x*(1.0-smoothstep(0.211,0.347,abs(roof))); }
    face += 0.341*ripple;
    float h = max(0.0,0.317-abs(face-roof));
    return max(face,roof)+0.789*h*h;
}
float headroom(vec3 p) {
    float height = ceilingRadius();
    vec2 q = vec2(max(0.0,4.61-p.x-0.049*p.z)*height/8.23,p.y-0.531);
    return height-length(q);
}


// The rear fringe shares its lip station with the hanging crystals.
float rearLip(float x) {
    return -11.71+0.173*x+0.391*sin(0.91*x+1.13)+0.113*cos(2.31*x);
}

float roundedEdge(float a, float b, float r) {
    float h = max(0.0,r-abs(a-b));
    return max(a,b)+0.25*h*h/r;
}

float crownLevel(vec2 q) {
    float shoulder = 0.331*cos(0.47*q.x+0.31*q.y)+0.341*sin(0.31*q.y-0.15*q.x);
    float saddle = 0.18*sin(0.77*q.x-0.84*q.y);
    return 8.091+0.23*(arc-0.5)+shoulder+saddle;
}

// Close the arch with a wind-scoured crown, scalloped flanks and
// a second opening. The underside retains the original relief.
float glacier(vec3 p) {
    float ripple = bulge(p);
    float west = -8.47+0.81*sin(0.49*p.z+0.37*p.y)+0.39*cos(0.781*p.z)+0.237*ripple;
    float east = 8.171+0.61*sin(0.451*p.z)+0.19*cos(1.351*p.y+0.371*p.z)+0.37*ripple;
    float shoulder = max(west-p.x,p.x-east);
    float rear = rearLip(p.x)-p.z+0.341*ripple;
    float top = p.y-crownLevel(p.xz)-0.27*ripple;
    float coat = roundedEdge(shoulder,top,0.711);
    coat=roundedEdge(coat,rear,0.47);
    float ice = vault(p);
    return roundedEdge(ice,coat,0.317);
}

// Intersect the finite glacier from either opening, over the crown,
// or within a fold. The concave clearance bound skips empty chords.
float glacierHit(vec3 eye, vec3 ray, float stopT, float motion) {
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    vec3 low = (vec3(-10.0,-0.37,-14.31)-eye)*inv;
    vec3 high = (vec3(9.6,9.5,13.41)-eye)*inv;
    vec3 nearV = min(low,high);
    vec3 farV = max(low,high);
    float start = max(0.0,max(nearV.x,max(nearV.y,nearV.z)));
    float endT = min(stopT,min(farV.x,min(farV.y,farV.z)));
    float rate = ray.z+0.479*ray.x;
    float lip = 9.491-0.479*(eye.x+2.37)-eye.z;
    if (rate>0.000001) { endT=min(endT,lip/rate); }
    if (rate< -0.000001) { start=max(start,lip/rate); }
    float reverseRate = -ray.z+0.173*ray.x;
    float rear = 12.397-0.173*eye.x+eye.z;
    if (reverseRate>0.000001) { endT=min(endT,rear/reverseRate); }
    if (reverseRate< -0.000001) { start=max(start,rear/reverseRate); }
    if (start>=endT) { return stopT; }
    float room = headroom(eye+ray*start);
    if (room>0.561 && headroom(eye+ray*endT)>0.561) { return stopT; }
    float side = 1.0;
    if (start<=0.0 && room<=0.561 && glacier(eye)<0.0) { side=-1.0; }
    float last = start;
    float d = min(endT,max(start,mix(0.073,0.0007,motion)));
    for (int j = 0; j<156; j++) {
        vec3 p = eye+ray*d;
        float gap = side*glacier(p);
        if (gap<0.007) {
            float hi = d;
            for (int k = 0; k<6; k++) {
                float m = 0.5*(last+hi);
                if (side*glacier(eye+ray*m)>0.007) { last=m; } else { hi=m; }
            }
            return max(hi,0.0001);
        }
        if (d>=endT) { break; }
        float advance = max(0.011,gap*mix(0.291,0.441,smoothstep(0.27,0.97,gap)));
        if (side>0.0) {
            float clear = headroom(p)-0.559;
            float above = p.y-9.191;
            float farLip = p.z+0.479*p.x-8.357;
            float behind = -p.z+0.173*p.x-12.397;
            advance=max(advance,max(max(clear,above),max(0.89*farLip,0.98*behind)));
        }
        last=d;
        d=min(endT,d+mix(max(0.017,0.461*gap),advance,motion));
    }
    return stopT;
}

float glazeHit(vec3 eye, vec3 ray, float stopT) {
    float motion = snowView();
    if (motion>0.0) { return glacierHit(eye,ray,stopT,motion); }
    // The tunnel inside the maximum fold and melt displacement is
    // convex. Beyond the slanted lip the open face bounds the field.
    float rate = ray.z+0.479*ray.x;
    float exitT = (9.491-0.479*(eye.x+2.37)-eye.z)/max(0.001,rate);
    float endT = stopT;
    if (rate>0.001) { endT = min(endT,exitT); }
    if (headroom(eye)>0.561 && headroom(eye+ray*endT)>0.561) { return stopT; }
    float d = 0.073;
    float last = 0.0;
    for (int j = 0; j < 74; j++) {
        if (d>endT) { break; }
        vec3 p = eye+ray*d;
        if (p.z>15.71 || (p.z>endOfIce(p.x)+0.281 && ray.x>0.0 && ray.z>0.397)) { break; }
        float gap = vault(p);
        if (gap<0.007) {
            float hi = d;
            for (int k = 0; k < 6; k++) {
                float m = 0.5*(last+hi);
                if (vault(eye+ray*m)>0.007) { last=m; } else { hi=m; }
            }
            return hi;
        }
        last = d;
        d += max(0.017,0.461*gap);
    }
    return stopT;
}

vec3 glaze(vec3 p, vec3 ray) {
    vec3 e = vec3(0.017,0.0,0.0);

    float motion = snowView();
    vec3 grad = vec3(0.0);
    if (motion<1.0) { grad=vec3(vault(p+e),vault(p+e.yxz),vault(p+e.yzx))-vec3(vault(p)); }
    if (motion>0.0) {
        vec3 forward = vec3(glacier(p+e),glacier(p+e.yxz),glacier(p+e.yzx));
        vec3 back = vec3(glacier(p-e),glacier(p-e.yxz),glacier(p-e.yzx));
        vec3 localGrad = (forward-back)*0.5;
        if (dot(localGrad,ray)>0.0) { localGrad=-localGrad; }
        grad=mix(grad,localGrad,motion);
    }
    vec2 uv = chart(p);
    vec3 cup = hollow(uv);
    vec2 q = uv+vec2(0.19*bulge(p),0.217*sin(uv.x)+0.31*uv.x);
    float frost = fbm(q*3.19);
    float glitter = noise2(q*63.77);
    vec3 n = normalize(grad+vec3(0.003*(frost-0.5),0.001*(glitter-0.5),0.002*(noise2(q*17.13)-0.5)));
    vec3 bounce = reflect(ray,n);
    vec3 bent = refract(ray,n,0.763);
    float lip = exp(-0.641*abs(endOfIce(p.x)-p.z));
    if (motion>0.0) { lip=max(lip,motion*exp(-0.641*abs(rearLip(p.x)-p.z))); }
    float edge = sq(1.0-sat(-dot(n,ray)));
    float beam = pow(sat(dot(bounce,sun())),87.0);
    float light = sat(0.61+0.41*bent.z+0.317*n.z+0.331*cup.z-0.37*frost);
    float path = max(0.051,1.94-5.41*cup.x-0.417*lip-0.67*light+0.211*cup.y);
    vec3 transmitted = exp(-vec3(4.711,0.947,0.821)*path);
    vec2 inside = chart(p+0.59*bent);
    vec3 inner = hollow(inside);
    float lobe = sat(0.481+cup.z*2.171+0.317*n.z);
    float rawLight = 0.113+3.017*sq(lobe)+0.817*lip+0.37*sq(bounce.y);
    float glow = rawLight/(1.0+0.087*rawLight);
    vec3 clear = vec3(0.001,0.079,0.117)+transmitted*glow*vec3(0.071,1.217,1.117)*(0.373+0.547*frost);
    float crack = exp(-111.0*abs(fbm(inside*vec2(0.871,3.641))-0.459));
    float scale = (0.571+0.471*sat(0.317+0.11*p.z)+0.317*inner.z);
    vec3 sapphire = clear*(0.491+0.431*frost+0.149*glitter)*scale;
    sapphire *= 1.0-0.491*inner.y*sq(light);
    sapphire += vec3(0.21,0.71,0.99)*(0.113*crack+0.417*edge+0.431*cup.y)*frost;
    float rib = sin(8.71*(p.z+0.37*p.y+0.417*n.x+0.41*q.x)+1.17*frost);
    float gold = pow(sat(dot(bounce,sun())),6.0)*(0.21+1.17*sq(rib))*(0.173+0.47*sq(glitter));
    sapphire += vec3(1.771,1.137,0.621)*(0.611*beam+0.917*gold+0.477*lip*sq(sat(n.z+0.311))*sq(frost));
    float cold = sat(0.731*bounce.y+0.311*bounce.z);
    sapphire += vec3(0.341,0.571,0.73)*edge*(0.231+0.917*cold);
    sapphire += vec3(0.271,0.537,0.817)*sq(inner.y)*sq(light)*glow;
    // A finer scale of hollows, seen through refracted ice. Mirror
    // the chart at its limits and break up the thin sun-facing lips.
    vec2 sub = chart(p+0.191*bent)*2.711+vec2(0.213,1.71);
    vec2 span = vec2(19.87,15.87);
    vec2 coord = abs(fract(sub/(span*2.0))*2.0-vec2(1.0))*span-vec2(5.931,3.931);
    vec3 lace = hollow(coord);
    float detail = smoothstep(0.331,0.817,glitter+0.417*inner.z+0.671*(frost-0.5));
    float underside = smoothstep(-0.17,0.317,cup.z);
    sapphire *= 1.037+1.511*lace.x+0.127*lip;
    sapphire += vec3(0.517,0.711,0.971)*sq(lace.y)*underside*detail;
    float faults = 0.0;
    for (int i = 0; i < 5; i++) {
        float k = float(i);
        vec3 plane = vec3(0.37-0.241*k,0.631-0.137*k,1.0);
        vec3 pt = p+bent*(0.131+0.07*k);
        float cut = dot(plane,pt)-(k*2.197-0.391)+0.019*glitter;
        faults += exp(-sq(cut*57.3));
    }
    float glint = sat(bounce.x+0.47)*sq(edge);
    sapphire += vec3(0.511,0.731,0.837)*faults*(0.041+glint+0.271*detail);
    sapphire += vec3(1.37,0.937,0.571)*glint*sq(detail)*sat(1.19-0.341*p.y);

    if (motion>0.0 && p.y>6.31) {
        float crest = 1.0-smoothstep(0.19,0.731,abs(p.y-crownLevel(p.xz)));
        float powder = smoothstep(0.31,0.87,n.y)*crest;
        float wind = fbm(p.xz*vec2(0.931,3.71)+vec2(0.171*frost));
        float snowfall = noise2(p.xz*61.97);
        float sunward = sat(dot(n,sun()));
        float soft = (0.37+0.53*wind+0.37*snowfall)*(0.71+0.71*sunward);
        vec3 veilIce = vec3(0.511,0.657,0.799)*soft;
        veilIce+=vec3(1.61,1.13,0.731)*sq(sunward)*(0.193+0.47*wind);
        float veins = smoothstep(0.33,0.61,0.419*cup.y+0.341*glitter+0.61*wind);
        sapphire=mix(sapphire,veilIce,powder*(0.571+0.37*veins)*motion);
    }
    return sapphire;
}

float bell(float x) { return exp(-x*x); }
float snowHash3(ivec3 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u) ^ (uint(p.z) * 2798796415u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float snowNoise3(vec3 p) {
    ivec3 i = ivec3(floor(p));
    vec3 f = fract(p);
    f = f * f * (vec3(3.0) - 2.0 * f);
    float n00 = mix(snowHash3(i), snowHash3(i + ivec3(1, 0, 0)), f.x);
    float n10 = mix(snowHash3(i + ivec3(0, 1, 0)), snowHash3(i + ivec3(1, 1, 0)), f.x);
    float n01 = mix(snowHash3(i + ivec3(0, 0, 1)), snowHash3(i + ivec3(1, 0, 1)), f.x);
    float n11 = mix(snowHash3(i + ivec3(0, 1, 1)), snowHash3(i + ivec3(1, 1, 1)), f.x);
    return mix(mix(n00, n10, f.y), mix(n01, n11, f.y), f.z);
}

float snowFbm3(vec3 q) {
    vec3 p = q;
    float a = 0.52;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * snowNoise3(p);
        p = vec3(
            1.62 * p.x - 1.18 * p.z,
            1.94 * p.y + 0.36 * p.x + 0.34 * p.z,
            1.18 * p.x + 1.62 * p.z
        ) + vec3(5.31, 3.17, 7.13);
        a *= 0.5;
    }
    return v;
}

vec3 sunlightRest(vec3 ray, float t) {
    float glint = length(ray-sun());
    vec2 s = ray.xy/max(0.091,ray.z);
    vec2 uv = s*vec2(3.71,17.1);
    uv.y -= 1.89*uv.x;
    float layer = fbm(uv+0.49*vec2(cos(t),sin(t)));
    float band = bell((s.y-0.221-0.27*(layer-0.481))*12.97);
    vec3 c = mix(vec3(0.016,0.039,0.071),vec3(0.241,0.317,0.431),sq(layer))*1.171;
    vec3 haze = vec3(1.71,0.87,0.29);
    c += haze*(0.087+1.13*exp(-glint*8.31))*band;
    c += vec3(1.31,0.931,0.581)*(0.339+layer)*(1.717*exp(-29.17*glint)+4.17*bell(139.1*glint));
    return c;
}

vec3 sunlightWorld(vec3 ray, float t) {
    vec3 sunDir = sun();
    float glint = length(ray - sunDir);
    vec3 driftV = vec3(0.37 * cos(t), 0.19 * sin(t), 0.31 * sin(t));
    vec3 cloudP = vec3(
        ray.x * 3.4 - ray.y * 2.1,
        ray.y * 9.5 + ray.x * 2.2 - ray.z * 1.4,
        ray.z * 3.4 + ray.y * 1.6
    );
    float c0 = snowFbm3(cloudP + driftV);
    float c1 = snowNoise3(cloudP * vec3(2.4, 3.8, 2.4) + vec3(3.1, 7.7, 1.9) + driftV * 1.6);
    float layer = clamp(0.76 * c0 + 0.24 * c1, 0.0, 1.0);
    float zenithFade = mix(1.0, 0.76, smoothstep(0.32, 0.96, ray.y));
    float band = bell((ray.y - 0.175 - 0.21 * (layer - 0.481)) * 11.4);
    vec3 c = mix(vec3(0.016, 0.039, 0.071), vec3(0.241, 0.317, 0.431), sq(layer)) * 1.171 * zenithFade;
    vec3 haze = vec3(1.71, 0.87, 0.29);
    float sunGlow = 0.087 + 1.13 * exp(-glint * 8.31);
    c += haze * sunGlow * band;
    float lowBelt = bell(ray.y * 7.2);
    c = mix(c, vec3(0.211, 0.267, 0.337) + haze * 0.19 * exp(-glint * 4.5), lowBelt * 0.42);
    float belowSky = smoothstep(0.02, 0.38, -ray.y);
    c = mix(c, vec3(0.165, 0.215, 0.285), belowSky * 0.65);
    c += vec3(1.31, 0.931, 0.581) * (0.339 + layer) * (1.717 * exp(-29.17 * glint) + 4.17 * bell(139.1 * glint));
    return c;
}

vec3 sunlight(vec3 ray, float t) {
    float view = snowView();
    if (view <= 0.0) { return sunlightRest(ray, t); }
    if (view >= 1.0) { return sunlightWorld(ray, t); }
    return mix(sunlightRest(ray, t), sunlightWorld(ray, t), view);
}

vec4 summit(vec2 p) {
    vec2 a = vec2(447.5+349.125*p.x/max(1.0,p.y),(p.y-21.0)/0.4764-0.5);
    vec2 q = clamp(a,vec2(0.0),vec2(894.991,318.991));
    vec2 w = fract(q);
    ivec2 i = ivec2(floor(q));
    vec4 x = mix(texelFetch(massifTex,i,0),texelFetch(massifTex,i+ivec2(1,0),0),w.x);
    vec4 y = mix(texelFetch(massifTex,i+ivec2(0,1),0),texelFetch(massifTex,i+ivec2(1),0),w.x);
    return mix(x,y,w.y);
}

float snowAuthWin(vec2 p) {
    float sRatio = abs(p.x) / max(1.0, p.y);
    float zIn = smoothstep(21.5, 34.0, p.y) * (1.0 - smoothstep(154.0, 170.0, p.y));
    float xIn = 1.0 - smoothstep(0.92, 1.22, sRatio);
    return zIn * xIn;
}

float snowProcHeight(vec2 p) {
    vec2 v = p - vec2(0.0, 4.0);
    float rad = length(v);
    float skirt = smoothstep(40.0, 86.0, rad);
    if (skirt <= 0.001) { return -0.15; }
    vec2 w = p * 0.0098;
    float n0 = noise2(w * 1.45 + vec2(4.1, 7.3));
    float n1 = noise2(w * 1.45 + vec2(19.7, 3.1));
    vec2 q = w + 0.34 * vec2(n0 - 0.5, n1 - 0.5);
    float r1 = 1.0 - abs(2.0 * noise2(q * 2.35 + vec2(2.7, 8.9)) - 1.0);
    float r2 = 1.0 - abs(2.0 * noise2(vec2(q.x * 4.1 - q.y * 3.1, q.x * 3.1 + q.y * 4.1) + vec2(11.3, 5.1)) - 1.0);
    float r3 = 1.0 - abs(2.0 * noise2(vec2(q.x * 7.9 + q.y * 5.7, -q.x * 5.7 + q.y * 7.9) + vec2(3.7, 17.9)) - 1.0);
    float ridge = 0.56 * sq(r1) + 0.31 * sq(r2) + 0.13 * sq(r3);
    float rangeBand = 0.72 + 0.42 * smoothstep(65.0, 155.0, rad);
    float env = (7.5 + 26.5 * ridge) * rangeBand * skirt;
    float farDrop = 1.0 - 0.25 * smoothstep(185.0, 235.0, rad);
    return max(-0.15, env * farDrop - 1.4 * skirt);
}

float snowMassifHeight(vec2 p) {
    float win = snowAuthWin(p);
    if (win >= 0.999) { return summit(p).x; }
    float ph = snowProcHeight(p);
    if (win <= 0.001) { return ph; }
    return mix(ph, summit(p).x, win);
}

vec4 snowMassifSample(vec2 p) {
    float win = snowAuthWin(p);
    if (win >= 0.999) { return summit(p); }
    float ph = snowProcHeight(p);
    vec2 w = p * 0.0091;
    float grit = noise2(w * 211.3);
    float crags = fbm(w * vec2(26.5, 24.3));
    float flute = abs(fbm(vec2(w.x + w.y * 0.331, w.y) * vec2(32.1, 16.4)) - 0.471);
    vec4 proc = vec4(ph, flute, crags, grit);
    if (win <= 0.001) { return proc; }
    return mix(proc, summit(p), win);
}

vec3 horizonRest(vec3 eye, vec3 ray, float t) {
    vec3 sky = sunlightRest(ray,t);
    vec2 slope = ray.xy/max(0.091,ray.z);
    if (slope.y>0.337) { return sky; }
    float z = 21.0;
    float last = z;
    vec3 col = sky;
    vec3 gold = vec3(1.57,0.847,0.319);
    float blaze = exp(-5.37*length(ray-sun()));
    for (int j = 0; j < 76; j++) {
        if (z>171.0) { break; }
        vec2 xy = eye.xy+slope*(z-eye.z);
        float gap = xy.y-summit(vec2(xy.x,z)).x;
        if (gap<0.0) {
            for (int k = 0; k < 7; k++) {
                float m = 0.5*(z+last);
                vec2 pt = eye.xy+slope*(m-eye.z);
                if (pt.y>summit(vec2(pt.x,m)).x) { last=m; } else { z=m; }
            }
            vec2 p = vec2(eye.x+slope.x*(z-eye.z),z);
            vec4 rock = summit(p);
            vec2 e = vec2(0.451,0.0);
            vec3 n = normalize(vec3(summit(p-e).x-summit(p+e).x,0.902,summit(p-e.yx).x-summit(p+e.yx).x));
            float light = sat(dot(n,sun()));
            float shade = 1.0;
            for (int i = 1; i <= 5; i++) {
                float d = 0.811*sq(float(i));
                shade = min(shade,smoothstep(-0.271,0.331,rock.x+sun().y*d-summit(p+d*sun().xz).x));
            }
            float seam = noise2(p*4.197);
            float cold = 0.231*rock.z+0.243*rock.y+0.079*seam;
            float snow = smoothstep(0.581,0.861,n.y+cold);
            float detail = 0.391+0.611*rock.w+0.531*seam;
            vec3 stone = vec3(0.031,0.059,0.087)*detail;
            vec3 ice = vec3(0.291,0.351,0.471)*(0.67+0.337*detail);
            vec3 body = mix(stone,ice,snow)*(0.211+0.371*n.y);
            body += gold*(0.47+1.37*snow)*shade*(0.071+light)*detail;
            float haze = 1.0-exp(-z*0.0061);
            col = mix(body,vec3(0.211,0.267,0.337),haze);
            col += gold*blaze*(0.371+1.397*haze*shade);
            break;
        }
        last = z;
        z += max(0.731+0.013*z,0.431*gap);
    }
    return col;
}

vec3 horizonWorld(vec3 eye, vec3 ray, float t) {
    vec3 sky = sunlightWorld(ray, t);
    if (ray.y > 0.42) { return sky; }
    vec3 sunDir = sun();
    float d = 10.0;
    float last = d;
    vec3 col = sky;
    vec3 gold = vec3(1.57, 0.847, 0.319);
    float blaze = exp(-5.37 * length(ray - sunDir));
    for (int j = 0; j < 96; j++) {
        if (d > 225.0) { break; }
        vec3 pt3 = eye + d * ray;
        float gap = pt3.y - snowMassifHeight(pt3.xz);
        if (gap < 0.0) {
            for (int k = 0; k < 7; k++) {
                float m = 0.5 * (d + last);
                vec3 midP = eye + m * ray;
                if (midP.y > snowMassifHeight(midP.xz)) { last = m; } else { d = m; }
            }
            vec3 hitP = eye + d * ray;
            vec2 p = hitP.xz;
            vec4 rock = snowMassifSample(p);
            vec2 e = vec2(0.38, 0.0);
            vec3 n = normalize(vec3(
                snowMassifHeight(p - e) - snowMassifHeight(p + e),
                0.76,
                snowMassifHeight(p - e.yx) - snowMassifHeight(p + e.yx)
            ));
            float light = sat(dot(n, sunDir));
            float shade = 1.0;
            for (int i = 1; i <= 5; i++) {
                float sd = 0.811 * sq(float(i));
                shade = min(shade, smoothstep(-0.271, 0.331, rock.x + sunDir.y * sd - snowMassifHeight(p + sd * sunDir.xz)));
            }
            float seam = noise2(p * 4.197);
            float cold = 0.231 * rock.z + 0.243 * rock.y + 0.079 * seam;
            float snow = smoothstep(0.581, 0.861, n.y + cold);
            float detail = 0.391 + 0.611 * rock.w + 0.531 * seam;
            vec3 stone = vec3(0.031, 0.059, 0.087) * detail;
            vec3 ice = vec3(0.291, 0.351, 0.471) * (0.67 + 0.337 * detail);
            vec3 body = mix(stone, ice, snow) * (0.211 + 0.371 * n.y);
            body += gold * (0.47 + 1.37 * snow) * shade * (0.071 + light) * detail;
            float haze = 1.0 - exp(-d * 0.0061);
            col = mix(body, vec3(0.211, 0.267, 0.337), haze);
            col += gold * blaze * (0.371 + 1.397 * haze * shade);
            float farFade = smoothstep(185.0, 222.0, d);
            col = mix(col, sky, farFade);
            break;
        }
        last = d;
        d += max(0.75 + 0.014 * d, 0.28 * gap);
    }
    return col;
}

vec3 horizon(vec3 eye, vec3 ray, float t) {
    float view = snowView();
    if (view <= 0.0) { return horizonRest(eye, ray, t); }
    if (view >= 1.0) { return horizonWorld(eye, ray, t); }
    return mix(horizonRest(eye, ray, t), horizonWorld(eye, ray, t), view);
}

float snowCover(vec3 p, vec2 center, vec2 low, vec2 highEdge) {
    vec2 pad = center-low;
    vec2 rim = highEdge-center;
    if (min(pad.x,pad.y)<2.0 || min(rim.x,rim.y)<1.0) { return 1.0; }
    ivec2 a = ivec2(floor(center));
    vec2 f = fract(center);
    float total = 0.0;
    for (int i = 0; i<4; i++) {
        ivec2 b = a+ivec2(i%2,i/2);
        vec4 high = vec4(texelFetch(solarTex,b+ivec2(-1,-1),0).z,texelFetch(solarTex,b+ivec2(1,-1),0).z,texelFetch(solarTex,b+ivec2(-1,1),0).z,texelFetch(solarTex,b+ivec2(1,1),0).z);
        vec4 occ = smoothstep(vec4(0.0),vec4(0.237),high-vec4(p.y));
        vec2 w = mix(vec2(1.0)-f,f,vec2(float(i%2),float(i/2)));
        total += dot(occ,vec4(0.25))*w.x*w.y;
    }
    return 1.0-0.857*total*smoothstep(0.0,11.0,min(min(pad.x,pad.y),min(rim.x,rim.y)));
}

float shelter(vec3 p) {
    float live = snowView();
    float local = 1.0;
    if (live<1.0) {
        local = snowCover(p,vec2(155.5,23.5)+p.xz/0.063,vec2(0.0),vec2(309.0,170.0));
        if (live<=0.0) { return local; }
    }
    float fieldShade = snowCover(p,vec2(635.5,239.5)+p.xz/0.111,vec2(312.0,0.0),vec2(958.0,478.0));
    return mix(local,fieldShade,live);
}

// The wind scours the lee faces into shallow flutes and intermittent fissures.
vec3 snowFlute(vec2 p) {
    float along = p.y+0.39*p.x;
    float bend = 0.511*sin(0.417*p.x)+0.321*sin(0.91*along+0.17*p.x);
    float scallop = noise2(vec2(0.311*p.x,along*0.793)+vec2(3.17,1.73));
    float reach = max(abs(p.x)-26.88,max(-7.224-p.y,p.y-35.784));
    float ridge = smoothstep(0.0,3.11,reach);
    float seam = abs(sin(0.871*along+0.43*bend+0.19*scallop));
    float cut = (1.0-smoothstep(0.009,0.21,seam))*smoothstep(0.271,0.731,scallop);
    float gust = 0.5+0.5*sin(4.17*along+1.731*bend+2.317*scallop);
    return vec3(ridge,cut,gust);
}
vec3 ground(vec3 p, vec3 ray, float t, float sunlit) {
    vec2 d = vec2(0.061,0.0);
    vec2 wind = vec2(sin(t),cos(t));
    vec2 uv = vec2(p.x,p.z+0.39*p.x);
    float sand = noise2(uv*131.97);
    float groove = fbm(uv*vec2(0.931,17.19));
    float ridge = noise2(uv*vec2(1.17,39.17)+wind*drift);
    float live = snowView();
    if (live>0.0) {
        float depth = length(p-camera());
        float footprint = live*smoothstep(3.7,23.0,depth)*min(1.0,721.0/resolution.y);
        sand = mix(sand,0.5,footprint*0.73);
        ridge = mix(ridge,0.5,footprint*0.49);
    }
    vec3 norm = normalize(vec3(floorAt(p.xz-d)-floorAt(p.xz+d),0.122,floorAt(p.xz-d.yx)-floorAt(p.xz+d.yx))+vec3(0.053*(sand-0.5),0.0,0.049*(ridge-0.5)));
    float light = sat(dot(norm,sun()))*sunlit;
    float glitter = smoothstep(0.877,0.971,sand)*sq(ridge);
    vec3 sky = vec3(0.411,0.477,0.617)*(0.317+0.49*groove+0.39*sand+0.219*ridge);
    vec3 color = (sky*(0.719+0.471*sunlit)+vec3(1.611,1.19,0.83)*(glitter+0.517*light*light))*shelter(p);
    if (live>0.0 && (abs(p.x)>26.88 || p.z< -7.224 || p.z>35.784)) {
        vec3 flute = snowFlute(p.xz);
        float crest = smoothstep(0.79,0.991,flute.z);
        float lip = smoothstep(0.03,0.13,flute.y)*(1.0-smoothstep(0.23,0.61,flute.y));
        float sheen = pow(sat(dot(reflect(ray,norm),sun())),43.0);
        vec3 ice = color*vec3(0.17,0.57,0.81)+vec3(0.013,0.039,0.061);
        vec3 glazeBand = mix(color,ice,flute.y);
        glazeBand += vec3(0.31,0.51,0.71)*(lip+0.411*crest)*(0.091+0.29*light+sheen)*sunlit;
        color = mix(color,glazeBand,flute.x*live);
    }
    return color;
}

vec3 objectLight(vec3 p, vec3 ray, vec3 hit, float t, float sunlit) {
    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex,ivec2(0,i),0);
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    if (i>=460) { origin.y -= 6.917*(1.0-snowView()); }
    vec3 rel = p-origin.xyz;
    vec3 q = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    vec3 size = vec3(u.w,v.w,w.w);
    vec3 st = q/size;
    float key = origin.w;
    vec3 light = vec3(1.91,1.211,0.531);
    if (i<110 || (i>=200 && i<290)) {
        // The transmitted sky bends in the long axial flutes. Disturb
        // the vertical slope gently so glints break into separate beads.
        float scale = max(0.051,0.5+0.5*st.y);
        vec2 disk = st.xz/scale;
        float keyline = dot(disk,vec2(0.917,-0.471));
        float flake = noise2(vec2(keyline*7.317,0.971*q.y+key*63.77));
        vec2 uv = vec2(53.3*st.y+2.37*disk.x,12.71*keyline+41.17*key);
        float air = noise2(uv);
        float ring = noise2(vec2(q.y*31.3+0.67*flake,2.11*keyline+key*71.1));
        vec3 side = u.xyz*(disk.x+0.211*(flake-0.5))+w.xyz*disk.y;
        vec3 n = normalize(side-v.xyz*(0.5*u.w/v.w+0.077*(ring-0.5)+0.093*(air-0.5)));
        if (snowView()>0.0) {
            if (st.y>0.99991) { n = v.xyz; }
            if (dot(n,ray)>0.0) { n = -n; }
        }
        vec3 through = refract(ray,n,0.761);
        float center = bell(4.71*length(ray-sun()));
        float rim = sq(1.0-sat(-dot(n,ray)));
        float lens = pow(sat(dot(through,sun())),197.0);
        float back = pow(sat(dot(reflect(ray,n),sun())),97.0);
        float glint = smoothstep(0.611,0.911,air)*sq(flake);
        vec3 face = sunlight(through,t)*vec3(0.317,0.471,0.519)*exp(-5.31*hit.z);
        vec3 ice = mix(vec3(0.107,0.211,0.271),vec3(0.631,0.411,0.241),center);
        vec3 body = ice*exp(-2.31*hit.z)*(0.41+0.731*flake+0.63*air);
        vec3 silver = vec3(0.541,0.711,0.871)+light*(0.137+1.911*center);
        float flash = (0.121+0.917*rim)*sq(air+0.113)+glint;
        float point = 1.0-smoothstep(-1.0,-0.951,st.y);
        return face+body+silver*(flash+point+0.271*lens)+light*(0.771*lens+3.11*back)*sunlit;
    }
    vec3 a = abs(st);
    vec3 g = vec3(0.0,1.0,0.0);
    if (a.x>max(a.y,a.z)) { g=vec3(1.0,0.0,0.0); }
    if (a.z>max(a.x,a.y)) { g=vec3(0.0,0.0,1.0); }
    if (abs(st.x+0.53*st.z)>1.316) { g=vec3(1.0,0.0,0.53); }
    if (abs(st.x-0.81*st.z)>1.492) { g=vec3(1.0,0.0,-0.81); }
    if (abs(st.y-0.37*st.x+0.21*st.z)>1.278) { g=vec3(-0.37,1.0,0.21); }
    vec3 grad = g/size;
    vec3 n = normalize(u.xyz*grad.x+v.xyz*grad.y+w.xyz*grad.z);
    if (dot(n,ray)>0.0) { n = -n; }
    vec2 uv = vec2(q.x+q.y*0.571,q.z+q.y*1.27)+vec2(key*13.11);
    float iceFog = fbm(uv*2.41);
    float grit = noise2(uv*129.31);
    vec2 rough = vec2(noise2(uv*33.19),grit)-vec2(0.5);
    n = normalize(n+(u.xyz*rough.x+w.xyz*rough.y)*0.083);
    if (snowView()>0.0 && dot(n,ray)>0.0) { n = -n; }
    float edge = sq(1.0-sat(-dot(n,ray)));
    float thin = exp(-2.711*hit.z);
    vec3 mirror = reflect(ray,n);
    vec3 bent = refract(ray,n,0.751);
    float cover = smoothstep(0.579,0.777,0.297*iceFog+0.531*n.y+0.017*grit);
    float glint = pow(sat(dot(mirror,sun())),71.1);
    // Refract into the plate, clip against the exit bevels and
    // attenuate the light travelling back through the crystal.
    vec3 local = vec3(dot(u.xyz,bent),dot(v.xyz,bent),dot(w.xyz,bent))/size;
    float thickness = max(0.0,facetSpan(st,local).y);
    float d = 1.341*(1.0-exp(-0.93*thickness));
    vec3 exitPoint = st+local*thickness;
    vec3 aExit = abs(exitPoint);
    vec3 gExit = vec3(0.0,1.0,0.0);
    if (aExit.x>max(aExit.y,aExit.z)) { gExit=vec3(1.0,0.0,0.0); }
    if (aExit.z>max(aExit.x,aExit.y)) { gExit=vec3(0.0,0.0,1.0); }
    if (abs(exitPoint.x+0.53*exitPoint.z)>1.316) { gExit=vec3(1.0,0.0,0.53); }
    if (abs(exitPoint.x-0.81*exitPoint.z)>1.492) { gExit=vec3(1.0,0.0,-0.81); }
    if (abs(exitPoint.y-0.37*exitPoint.x+0.21*exitPoint.z)>1.278) { gExit=vec3(-0.37,1.0,0.21); }
    vec3 eGrad = gExit/size;
    vec3 outN = normalize(eGrad.x*u.xyz+eGrad.y*v.xyz+eGrad.z*w.xyz);
    if (dot(outN,bent)>0.0) { outN = -outN; }
    vec3 outRay = refract(bent,outN,1.331);
    float clear = dot(outRay,outRay);
    vec3 internal = mix(reflect(bent,outN),outRay,clear);
    float skyGlow = sat(internal.y+0.49);
    vec3 blue = vec3(0.083,0.491,0.61)*(0.179+0.817*sq(skyGlow));
    vec3 absorbed = exp(-d*vec3(3.971,0.731,0.691));
    vec3 sunlightIn = light*pow(sat(dot(internal,sun())),21.37)*sunlit;
    vec3 transmitted = (blue+sunlightIn+vec3(0.191,0.117,0.079)*sq(skyGlow))*absorbed;
    float vein = 0.0;
    float frost = 0.0;
    float fault = 0.0;
    for (int j = 0; j < 3; j++) {
        float k = float(j);
        vec3 plane = normalize(vec3(0.271+key-0.61*k,0.991-1.37*key,0.411+0.13*k));
        vec3 pt = p+bent*(d*(0.11+0.29*k));
        vec2 coord = vec2(pt.x+0.53*pt.z,pt.y-0.31*pt.x+0.17*pt.z);
        float bubbles = noise2(coord*vec2(27.1,61.37)+vec2(k));
        float view = dot(plane,pt-origin.xyz)+0.57*key-0.317*k+0.019*bubbles;
        fault += bell(119.71*view)*(0.19+sq(bubbles));
        float fissure = noise2(coord*vec2(7.11,17.51)+vec2(k,key));
        vein += bell(41.11*(fissure+0.147*bubbles-0.697))*sq(fissure);
        frost += smoothstep(0.731,0.941,bubbles)*sq(noise2(coord*83.17));
    }
    vec3 ice = mix(vec3(0.013,0.109,0.187),vec3(0.061,0.311,0.347),thin);
    ice += vec3(0.067,0.231,0.297)*sq(iceFog)*smoothstep(-0.571,0.413,st.x);
    ice *= 0.33+0.511*iceFog+0.171*grit;
    ice += transmitted*(0.417+1.171*sq(iceFog)+0.431*vein);
    ice += vec3(0.231,0.311,0.417)*frost*(0.131+sq(iceFog));
    float glimmer = pow(sat(dot(mirror,sun())),21.71);
    float channel = bell((iceFog+0.067*grit-0.579)*34.11);
    ice += vec3(0.13,0.411,0.671)*channel*vein;
    ice += light*sat(0.17+mirror.x)*glimmer*(0.411+1.071*grit);
    ice *= 0.679+0.521*sat(n.y+0.179)+0.671*sat(dot(n,sun()));
    ice += vec3(0.231,0.413,0.511)*(0.61*fault+0.191*frost+0.091*edge);
    vec3 reflected = mix(vec3(0.071,0.191,0.291),sunlight(mirror,t),sat(mirror.y*2.17));
    ice += (0.091+1.317*edge)*reflected;
    float border = max(min(a.x,a.y),max(min(a.x,a.z),min(a.z,a.y)));
    float bevel = max(abs(st.x+0.53*st.z)-0.317,abs(st.x-0.81*st.z)-0.493);
    bevel = max(bevel,abs(st.y-0.37*st.x+0.21*st.z)-0.279);
    float join = min(bevel,max(a.x,max(a.y,a.z)));
    float rime = smoothstep(0.971,1.011,max(border,join)+0.017*(grit-0.5))*(0.073+1.37*sat(n.y+0.041))*(0.27+0.971*iceFog);
    float beam = sat(dot(n,sun()))*sunlit;
    vec3 snow = vec3(0.297,0.397,0.541)*(0.47+0.531*grit+0.49*iceFog)+beam*light*0.771;
    float twinkle = smoothstep(0.871,0.973,grit)*(0.017+0.539*edge+0.137*sat(n.y));
    vec3 bright = light*(glint*1.417+0.911*rime+twinkle)*sunlit*(0.17+sq(grit));
    float foot = p.y-floorAt(p.xz);
    float footFrost = 1.0-smoothstep(0.017,0.097+0.119*iceFog,foot-0.039*(grit-0.5));
    float occlusion = smoothstep(0.0,0.197,foot);
    if (i>=140 && p.y<0.63) { occlusion *= 0.61+0.39*shelter(p); }
    vec3 plate = (mix(ice,snow,sat(max(cover,rime)))+bright)*(0.319+0.681*occlusion)*(0.793+0.419*sunlit);
    return mix(plate,snow*(0.31+0.111*sunlit),footFrost);
}

vec3 caveMist(vec3 eye, vec3 ray, vec3 col, float depth, float t, float offset) {
    float zFar = eye.z+depth*ray.z;
    vec2 dir = ray.xy/max(0.13,ray.z);
    vec2 eddy = vec2(cos(t),sin(t));
    float nearAir = 1.0-exp(-min(depth,27.0)*0.0111*(0.21+veil));
    vec3 color = mix(col,vec3(0.309,0.417,0.53),nearAir*nearAir);
    if (zFar<=3.0 || dir.y>0.37) { return color; }
    float glare = length(ray-sun());
    float fan = bell((dir.x-0.69-dir.y*0.371)*4.39);
    vec3 gold = vec3(1.81,1.017,0.421);
    vec3 diffuse = vec3(0.517,0.591,0.697);
    float warm = exp(-4.37*glare);
    vec3 scatter = vec3(0.0);
    float passThrough = 1.0;
    for (int k = 1; k < 8; k++) {
        float f = float(k)+0.137*offset;
        float z = 3.091+1.831*f+0.743*f*f;
        if (z>=zFar) { break; }
        vec3 p = vec3(eye.xy+(z-eye.z)*dir,z);
        float lift = p.y-0.043*z-0.277*sin(0.417*p.x+0.23*z);
        float under = 1.0/(1.017+0.077*z);
        float density = bell(1.83*lift*under);
        if (abs(lift*under)>2.617) { continue; }
        vec2 uv = vec2(p.x*0.671,p.y*3.11-p.x*0.937)*under+vec2(floor(f)*11.47);
        float curl = noise2(uv*1.731+eddy*drift);
        float cloud = noise2(uv*4.131+vec2(0.41*curl)+0.517*eddy.yx);
        float ash = smoothstep(0.157,0.917,0.671*curl+0.471*cloud);
        float light = transmission(p);
        float weight = smoothstep(3.91,17.1,z)*smoothstep(0.0,4.17,zFar-z);
        float bank = density*(0.11+ash)*0.163;
        float beam = bell(0.93*lift*under)*light*fan*0.059;
        float alpha = (0.079+1.631*veil)*weight*(bank+beam);
        vec3 radiance = diffuse*(0.419+0.411*light)+gold*warm*(light+0.117)*(0.931+1.471*ash);
        scatter += passThrough*radiance*alpha;
        passThrough *= 1.0-alpha;
    }
    return color*passThrough+scatter;
}

// Integrate the drift along the ray. Wind carries the snow in low
// ribbons over the surface, with a warmer fringe toward the sun.
vec3 mist(vec3 eye, vec3 ray, vec3 col, float depth, float t, float offset) {
    float movement = snowView();
    if (movement<=0.0) { return caveMist(eye,ray,col,depth,t,offset); }
    float glare = length(ray-sun());
    float warm = exp(-4.37*glare);
    float fan = bell(dot(ray,normalize(vec3(1.0,-0.371,-0.69)))*5.37)*smoothstep(0.0,0.7,dot(ray,sun()));
    vec2 eddy = vec2(cos(t),sin(t));
    vec3 gold = vec3(1.81,1.017,0.421);
    vec3 diffuse = vec3(0.517,0.591,0.697);
    float bound = min(depth,63.0);
    float air = 1.0-exp(-min(depth,27.0)*0.0111*(0.21+veil));
    vec3 color = mix(col,vec3(0.309,0.417,0.53),air*air);
    vec3 glow = vec3(0.0);
    float through = 1.0;
    for (int k = 0; k < 18; k++) {
        float f = (float(k)+0.37+0.26*offset)/18.0;
        float d = bound*f*f;
        vec3 p = eye+ray*d;
        float ridge = length(p.xz);
        float lift = p.y-0.019*ridge-0.277*sin(0.417*p.x+0.23*p.z);
        float under = 1.0/(1.017+0.057*ridge);
        if (abs(lift*under)>3.33) { continue; }
        vec2 q = vec2(0.671*p.x+0.37*p.z,3.11*p.y-0.937*p.x+0.57*p.z)*under;
        float curl = noise2(q*1.731+eddy*drift);
        float cloud = noise2(q*4.131+vec2(0.41*curl)+0.517*eddy.yx);
        float ash = smoothstep(0.157,0.917,0.671*curl+0.471*cloud);
        float light = transmission(p);
        float bank = bell(1.83*lift*under)*(0.11+ash)*0.043;
        float beam = bell(0.93*lift*under)*light*fan*0.017;
        float weight = (0.17+0.83*smoothstep(3.91,17.1,ridge))*smoothstep(0.0,2.17,depth-d);
        float alpha = 1.0-exp(-(0.079+1.631*veil)*weight*(bank+beam)*bound*f/9.0);
        vec3 radiance = diffuse*(0.419+0.411*light)+gold*warm*(light+0.117)*(0.931+1.471*ash);
        glow += through*radiance*alpha;
        through *= 1.0-alpha;
    }
    vec3 moved = color*through+glow;
    if (movement>=1.0) { return moved; }
    return mix(caveMist(eye,ray,col,depth,t,offset),moved,movement);
}

vec4 draw(vec2 uv) {
    float t = 6.28318530718*fract(time);
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec3 hit = trace(eye,ray,180.0);
    float landT = terrain(eye,ray,hit.x);
    float depth = min(hit.x,landT);
    depth = glazeHit(eye,ray,depth);
    vec3 p = eye+ray*depth;
    vec3 color = vec3(0.0);
    if (depth < min(hit.x,landT)) {
        color = glaze(p,ray);
    } else if (landT < hit.x) {
        color = ground(p,ray,t,transmission(p));
    } else if (hit.y >= 0.0) {
        color = objectLight(p,ray,hit,t,transmission(p));
    } else {
        color = horizon(eye,ray,t);
    }
    if (snowView()>0.0 && depth>36.0 && depth<180.0) {
        color = mix(color,horizon(eye,ray,t),smoothstep(36.0,74.0,depth)*snowView());
    }
    float dither = hashCell(ivec2(floor(uv*resolution)));
    return vec4(mist(eye,ray,color,depth,t,dither),depth);
}

void main() { fragColor = draw(v_texCoord); }
