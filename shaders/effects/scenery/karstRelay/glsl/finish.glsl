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
uniform float sag;
uniform float sunrise;
uniform float overgrowth;
uniform float haze;
uniform float enamel;
uniform float swing;
uniform sampler2D worldTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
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
float wrap(float v, float per) { return per*fract(v/per+0.5)-0.5*per; }
float bell(float v) { return exp(-v*v); }
float taper(float y) { return 0.0171*(y+13.0); }
float bedJoint(float layer) {
    return max(0.0,0.107-0.671*abs(fract(layer)-0.5));
}
float bedding(vec3 p) { return 0.431*p.y+0.079*p.x; }
float cycle() { return 6.28318530718*fract(time); }
float lineHeight(float z) {
    float x = wrap(z-10.0,48.0)/24.0;
    return (x*x-1.0)*(1.171+0.511*sag);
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

vec3 shotEye() {
    float z = 48.0*fract(travel);
    float t = cycle();
    return vec3(-2.137+0.111*sin(3.0*t)+0.191*(approach-0.5),lineHeight(z)-3.041+(altitude-0.5)*1.1,z);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 place = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    place.z = 48.0*fract(place.z/48.0);
    return place;
}
vec3 viewRay(vec2 uv) {
    float t = cycle();
    float tall = 1.0-smoothstep(0.69,1.59,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.157*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.023*sin(3.0*t+0.431)+0.009*cos(t));
    vec2 yz = turn(vec2(p.y,1.073-0.307*tall),0.103+0.031*sin(2.0*t+0.171)+0.031*tall);
    vec2 xz = turn(vec2(p.x,yz.y),-0.057-0.121*(approach-0.5)-0.071*tall);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 sun() { return normalize(vec3(-0.311,0.049+0.043*sunrise,1.0)); }
// The summits, cliff gardens and way stations share these coordinates.
vec4 summit(int k) {
    if (k==0) { return vec4(-11.113,10.671,4.017,-1.937); }
    if (k==1) { return vec4(-11.31,18.79,2.317,-12.791); }
    if (k==2) { return vec4(-14.63,26.5,2.17,-13.7); }
    if (k==3) { return vec4(-17.8,39.2,3.35,-16.2); }
    if (k==4) { return vec4(12.731,17.2,2.57,-16.8); }
    if (k==5) { return vec4(10.91,39.97,3.171,-7.291); }
    if (k==6) { return vec4(9.8,43.2,2.55,-11.4); }
    if (k==7) { return vec4(3.41,6.8,1.93,-22.9); }
    if (k==8) { return vec4(-3.8,28.8,1.85,-18.2); }
    return vec4(0.0,34.0,3.85,-13.631);
}
vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.26*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}

float box(vec3 p, vec3 b) {
    vec3 v = abs(p)-b;
    return length(max(v,vec3(0.0)))+min(max(v.x,max(v.y,v.z)),0.0);
}
vec2 slab(vec3 p, vec3 ray, vec3 b) {
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    vec3 h = -p*inv;
    vec3 e = abs(inv)*b;
    vec3 a = h-e;
    vec3 z = h+e;
    return vec2(max(max(a.x,a.y),a.z),min(min(z.x,z.y),z.z));
}
vec3 distant(vec3 c, float k) {
    return mix(c,vec3(0.281,0.377,0.417),1.0-exp(-max(k-4.0,0.0)*0.0131*haze));
}
// Solve the closest approach to each tension span in the plane of the ray.
// Account for the kink in slope at the rail saddle by clamping each span.
vec4 cables(vec3 eye, vec3 ray, vec4 bg) {
    if (ray.y < 0.001) { return bg; }
    vec2 slope = ray.xy/max(ray.z,0.011);
    // Reject rays outside both projected cable fans before solving a span.
    float h = -eye.y;
    float alt = h-1.171-0.511*sag;
    float slopeX = slope.x/slope.y;
    float limit0 = -2.611-eye.x;
    float limit1 = 2.611-eye.x;
    if (slopeX < (limit0-0.13)/(alt-0.13) || slopeX > (limit1+0.287)/(alt-0.13)) { return bg; }
    if (slopeX > (limit0+0.27)/(h+0.171) && limit0+0.27<0.0 && slopeX < (limit1-0.13)/(h+0.171)) { return bg; }
    vec4 result = bg;
    float z0 = 34.0+48.0*floor((eye.z-34.0)/48.0)-eye.z;
    for (int j = 0; j < 3; j++) {
        float start = z0+48.0*float(j);
        if (start >= result.a*ray.z) { break; }
        for (int i = 0; i < 4; i++) {
            float x = -2.611+5.222*floor(float(i)*0.5);
            float extra = 2.0*fract(float(i)*0.5);
            float dx = x-eye.x+extra*0.157;
            if (dx*slope.x < -0.007) { continue; }
            float t = clamp(dot(vec2(dx,-0.717-eye.y),slope)/max(dot(slope,slope),0.0001),max(0.0,start),start+48.0);
            for (int k = 0; k < 4; k++) {
                float u = (t-start-24.0)/24.0;
                float a = 1.171+0.511*sag;
                vec2 tangent = slope-vec2(0.0,a*u/12.0);
                vec2 delta = vec2(dx,a*(u*u-1.0)+extra*0.031-eye.y)-t*slope;
                t = clamp(t+dot(delta,tangent)/max(dot(tangent,tangent),0.0001),max(0.0,start),start+48.0);
            }
            float d = t/max(0.01,ray.z);
            if (d >= result.a || d < 0.05) { continue; }
            vec2 off = vec2(dx,lineHeight(eye.z+t)+extra*0.031-eye.y)-t*slope;
            float aa = clamp(d/max(200.0,resolution.y),0.002,0.141);
            float width = 0.038-0.011*extra;
            float mask = sat((width+aa*0.5-length(off))/aa)*sat(2.0*width/aa);
            float sheen = bell((off.x+off.y+0.024)*107.0);
            float rope = 0.47+0.531*sin(119.380520836*(eye.z+t)+63.31*off.x);
            vec3 c = vec3(0.011,0.013,0.017)+vec3(0.431,0.293,0.121)*sheen*(0.27+0.711*rope);
            float coverage = mask*(1.0-smoothstep(63.0,93.0,d));
            float nearest = result.a;
            if (coverage > 0.51) { nearest = d; }
            result = vec4(mix(result.rgb,distant(c,d),coverage),nearest);
        }
    }
    return result;
}
float ironwork(vec3 p) {
    float h = clamp(-p.y,0.0,14.0);
    float span = 0.46+0.053*h;
    vec3 q = abs(p);
    float leg = box(vec3(q.x-span,p.y+6.25,q.z-span),vec3(0.073,7.061,0.073));
    float band = abs(wrap(p.y+0.41,1.61));
    float bar = max(abs(max(q.x,q.z)-span)-0.051,band-0.061);
    float stepY = 0.805-abs(wrap(p.y+0.41,1.61));
    vec2 diag = abs(vec2(q.x,q.z)-vec2(span*stepY/0.805));
    float brace = min(max(diag.x*0.63-0.043,abs(q.z-span)-0.043),max(diag.y*0.63-0.043,abs(q.x-span)-0.043));
    float pin = max(max(abs(q.x-span),abs(q.z-span))-0.093,band-0.151);
    float web = max(min(min(bar,pin),brace),abs(p.y+6.541)-6.31);
    // In the open span, advance to the closest truss member or the
    // boundary of the machine housing instead of evaluating both decks.
    if (p.y > -11.21 && p.y < -0.21) {
        return min(min(leg,web),min(-0.11-p.y,p.y+11.31));
    }
    float deck = box(p+vec3(0.0,12.911,0.0),vec3(2.99,0.14,2.231));
    float foot = box(p+vec3(0.0,14.57,0.0),vec3(2.13,1.611,1.611));
    float guard = max(abs(max(q.x-2.91,q.z-2.151))-0.024,min(abs(p.y+12.131)-0.031,max(abs(p.y+12.461)-0.321,abs(wrap(p.x+p.z,0.61))-0.031)));
    float beam = box(vec3(p.x,p.y-0.511,q.z-0.531),vec3(3.173,0.083,0.057));
    float cap = box(vec3(p.x,p.y-1.31,q.z-0.531),vec3(3.173,0.061,0.051));
    float crossBar = max(max(abs(abs(wrap(p.x,1.21))-0.621*abs(p.y-0.911)*2.39)-0.071,abs(q.z-0.531)-0.047),abs(p.y-0.911)-0.419);
    float axle = box(vec3(q.x-2.611,p.y-0.187,p.z),vec3(0.071,0.277,0.491));
    float bolt = max(length(vec2(q.x-2.61,p.y-0.711))-0.291,q.z-0.51);
    float upright = box(vec3(q.x-3.091,p.y-0.911,q.z-0.471),vec3(0.061,0.391,0.071));
    float joint = box(vec3(q.x-1.41,p.y-0.91,q.z-0.47),vec3(0.061,0.391,0.071));
    float mount = min(min(axle,bolt),min(joint,upright));
    float roller = box(vec3(q.x-2.611,p.y-0.291,p.z),vec3(0.331,0.18,0.911));
    float booth = box(p+vec3(0.211,12.13,0.39),vec3(0.611,0.651,0.671));
    float hood = box(p+vec3(0.211,11.48,0.39),vec3(0.71,0.047,0.741));
    float frame = max(max(abs(p.z+1.13)-0.039,abs(p.y+12.171)-0.611),abs(p.x+0.191)-0.49);
    float inner = max(max(abs(p.z+1.13)-0.081,abs(p.y+12.171)-0.541),abs(p.x+0.191)-0.431);
    float panel = max(frame,-inner);
    float works = min(min(panel,min(hood,booth)),min(leg,web));
    return min(works,min(min(guard,min(deck,foot)),min(min(cap,beam),min(max(crossBar,q.x-3.091),min(mount,roller)))));
}
// Minimize distance from the ray to a sagging span in the plane
// perpendicular to the ray. The projected curve is quadratic even
// when the view is parallel to the towers or the cable is overhead.
vec4 tensionLines(vec3 eye, vec3 ray, vec4 bg) {
    vec4 result = bg;
    float sagDepth = 1.171+0.511*sag;
    float filterWidth = rigFov()/max(200.0,min(resolution.y,1.157*resolution.x));
    vec3 arc = vec3(0.0,sagDepth,0.0)-ray*(sagDepth*ray.y);
    vec3 run = vec3(0.0,0.0,24.0)-ray*(24.0*ray.z);
    float cubic = 2.0*dot(arc,arc);
    float quadratic = 3.0*dot(arc,run);
    for (int i = 0; i<4; i++) {
        float extra = float(i%2);
        float dx = -2.611+5.222*float(i/2)+extra*0.157-eye.x;
        float dy = 0.031*extra-eye.y;
        vec2 rangeHit = slab(vec3(-dx,0.5*sagDepth-dy,0.0),ray,vec3(0.115,0.5*sagDepth+0.115,94.0));
        float nearD = max(0.0,rangeHit.x);
        float farD = min(min(93.0,result.a),rangeHit.y);
        if (nearD>farD) { continue; }
        float low = eye.z+min(nearD*ray.z,farD*ray.z)-0.117;
        float high = eye.z+max(nearD*ray.z,farD*ray.z)+0.117;
        float first = 34.0+48.0*floor((low-34.0)/48.0);
        float width = 0.038-0.011*extra;
        vec4 best = vec4(0.0,0.0,result.a,0.0);
        for (int j = 0; j<3; j++) {
            float mid = first+24.0+48.0*float(j);
            if (mid-24.0>high) { break; }
            float lo = max(-1.0,(low-mid)/24.0);
            float hi = min(1.0,(high-mid)/24.0);
            if (lo>hi) { continue; }
            vec3 root = vec3(dx,dy-sagDepth,mid-eye.z);
            vec3 base = root-ray*dot(ray,root);
            float firstOrder = dot(run,run)+2.0*dot(arc,base);
            float constantTerm = dot(run,base);
            // The derivative of squared distance is cubic. Split it at
            // the turning points so neither possible minimum is skipped.
            float det = quadratic*quadratic-3.0*cubic*firstOrder;
            float left = hi;
            float right = hi;
            if (det>0.0 && cubic>0.000001) {
                float spread = sqrt(det);
                left = clamp((-quadratic-spread)/(3.0*cubic),lo,hi);
                right = clamp((-quadratic+spread)/(3.0*cubic),lo,hi);
            }
            for (int k = 0; k<2; k++) {
                float lower = lo;
                float upper = left;
                if (k==1) {
                    if (left>=hi) { break; }
                    lower = right;
                    upper = hi;
                }
                float f0 = ((cubic*lower+quadratic)*lower+firstOrder)*lower+constantTerm;
                float f1 = ((cubic*upper+quadratic)*upper+firstOrder)*upper+constantTerm;
                float u = lower;
                if (f1<=0.0) { u = upper; }
                else if (f0<0.0) {
                    for (int iter = 0; iter<10; iter++) {
                        float p = 0.5*(lower+upper);
                        float slope = ((cubic*p+quadratic)*p+firstOrder)*p+constantTerm;
                        if (slope<0.0) { lower = p; f0 = slope; }
                        else { upper = p; f1 = slope; }
                    }
                    u = mix(lower,upper,-f0/max(0.000000001,f1-f0));
                }
                vec3 wire = root+vec3(0.0,sagDepth*u*u,24.0*u);
                float d = dot(wire,ray);
                if (d<=0.005 || d>=result.a || d>=93.0) { continue; }
                vec3 off = wire-d*ray;
                float aa = clamp(d*filterWidth,0.002,0.141);
                float mask = sat((width+aa*0.5-length(off))/aa)*sat(2.0*width/aa);
                float cover = mask*smoothstep(0.005,0.045,d)*(1.0-smoothstep(63.0,93.0,d));
                if (cover>best.w || (cover==best.w && d<best.z)) {
                    float slopeY = sagDepth*u/12.0;
                    float lateral = (off.y-slopeY*off.z)/sqrt(1.0+slopeY*slopeY);
                    float sheen = bell((off.x+lateral+0.024)*107.0);
                    float rope = 0.47+0.531*sin(119.380520836*wrap(mid+24.0*u,48.0)+63.31*off.x);
                    best = vec4(sheen,rope,d,cover);
                }
            }
        }
        if (best.w>0.0) {
            vec3 c = vec3(0.011,0.013,0.017)+vec3(0.431,0.293,0.121)*best.x*(0.27+0.711*best.y);
            float nearest = result.a;
            if (best.w>0.51) { nearest = best.z; }
            result = vec4(mix(result.rgb,distant(c,best.z),best.w),nearest);
        }
    }
    return result;
}

vec4 pylon(vec3 eye, vec3 ray, vec4 src, float motion) {
    vec4 col = src;
    float base = 48.0*floor((eye.z+11.45)/48.0)+34.0;
    if (ray.z<0.0) { base = 48.0*floor((eye.z-31.45)/48.0)-14.0; }
    float towerStep = 48.0;
    if (motion>0.0 && ray.z<0.0) {
        base = 34.0+48.0*floor((eye.z-34.0+2.55)/48.0);
        towerStep = -48.0;
    }
    for (int i = 0; i < 2; i++) {
        vec3 origin = eye-vec3(0.0,0.0,base+towerStep*float(i));
        vec2 bounds = slab(origin+vec3(0.0,7.0,0.0),ray,vec3(3.31,9.19,2.31));
        float d = max(0.09,bounds.x);
        float end = min(col.a,bounds.y);
        if (d > end) { continue; }
        if (motion>0.0) { end = min(71.0,end); }
        for (int j = 0; j < 168; j++) {
            if (d > end || (j>=88 && motion==0.0)) { break; }
            vec3 p = origin+d*ray;
            float h = ironwork(p);
            float gap = h;
            if (motion>0.0) { gap = abs(h); }
            if (gap < 0.002+0.0004*d) {
                vec3 e = vec3(0.009,0.0,0.0);
                vec3 n = normalize(vec3(ironwork(p+e),ironwork(p+e.yxy),ironwork(p+e.yyx))-vec3(h-0.00001));
                float worn = fbm((p.xy+p.zy*0.41)*7.317);
                float glint = pow(sat(dot(reflect(ray,n),sun())),21.0);
                vec3 oxide = mix(vec3(0.031,0.057,0.061),vec3(0.331,0.139,0.051),smoothstep(0.411,0.639,worn));
                float l = sat(dot(n,sun()));
                vec3 c = oxide*(vec3(0.311,0.417,0.491)*(0.611+0.311*n.y)+vec3(3.17,1.57,0.691)*l);
                c += vec3(3.711,1.731,0.571)*(glint+0.097*l*bell(h*67.11));
                float y = abs(wrap(p.y+0.41,1.61));
                float leg = 0.46+0.053*clamp(-p.y,0.0,14.0);
                float boss = abs(abs(p.x)-leg);
                float bolt = length(vec2(boss,abs(y-0.083)));
                c += vec3(0.39,0.19,0.061)*bell(43.0*bolt)*smoothstep(-11.7,-11.4,p.y);
                c *= 0.53+0.811*worn;
                if (p.y < -11.3) {
                    float slat = 0.071+0.539*smoothstep(0.001,0.017,abs(wrap(p.x,0.179)));
                    c *= slat;
                    if (abs(p.x+0.211) < 0.617 && p.z < -1.01 && p.z > -1.091 && p.y > -12.71) {
                        c = vec3(0.031,0.081,0.087)*(0.711+worn);
                    }
                }
                float amount = 1.0-smoothstep(41.0,71.0,d);
                float depth = d;
                if (motion>0.0 && amount<1.0) { depth = mix(min(col.a,93.0),d,amount); }
                col = vec4(mix(col.rgb,distant(c,d),amount),depth);
                break;
            }
            if (motion>0.0 && (p.y> -0.29 || h<0.0)) { d += mix(max(0.0091,gap*0.77),max(0.0023,gap*0.53),motion); }
            else { d += max(0.0091,h*0.77); }
        }
    }
    return col;
}

// A relay mast stands on the isolated eastern summit. Render the narrow
// truss and antennae at output density so the obstruction lamp stays visible.
vec4 relay(vec3 eye, vec3 ray, vec4 src) {
    if (ray.x < 0.11) { return src; }
    vec4 result = src;
    float dz = 48.0*fract((summit(5).y+2.0-eye.z)/48.0)-2.0;
    if (ray.z<0.0) { dz = 48.0*fract((eye.z+2.0-summit(5).y)/48.0)-2.0; }
    for (int i = 0; i < 2; i++) {
        float z = dz+48.0*float(i);
        float d = z/max(0.019,abs(ray.z));
        if (d>result.a || d<1.0 || d>79.0) { continue; }
        vec2 p = eye.xy+ray.xy*d-summit(5).xw+vec2(0.0,0.101);
        if (abs(p.x)>1.19 || p.y< -0.391 || p.y>5.891) { continue; }
        float u = sat(p.y/4.71);
        float w = 0.56-0.51*u;
        float post = abs(abs(p.x)-w)-0.071;
        float brace = abs(p.x-w*4.0*(abs(fract(p.y*0.73)-0.5)-0.25))*0.51-0.031;
        float beam = max(max(abs(p.x)-w,abs(wrap(p.y,0.711))-0.041),abs(p.y-2.21)-2.39);
        float iron = max(min(post,min(beam,brace)),abs(p.y-2.31)-2.511);
        float rim = min(length(p-vec2(-0.27,2.71))-0.239,length(p-vec2(0.23,3.67))-0.163);
        float strut = min(iron,min(rim,max(abs(p.x)-0.037,abs(p.y-4.91)-0.691)));
        float aa = d/max(resolution.y,171.0);
        float f = 1.0-smoothstep(-aa*0.73,aa*0.73,strut);
        vec3 base = mix(vec3(0.431,0.027,0.011),vec3(0.531,0.631,0.731),step(0.5,fract(0.79*p.y)));
        if (rim < 0.011) { base = vec3(0.73,0.697,0.617); }
        base *= 0.47+0.49*sat(0.39-p.x*2.11);
        float led = bell(length(p-vec2(0.0,5.57))*11.71)*pow(sat(0.5+0.5*cos(4.0*cycle())),7.0);
        vec3 c = mix(result.rgb,distant(base,d),f)+vec3(15.0,1.31,0.11)*led;
        result = vec4(mix(result.rgb,c,1.0-smoothstep(53.0,79.0,d)),src.a);
    }
    return result;
}

float girth(float y) {
    return 0.093*sq(sat(-y))+0.047*sq(sat(y));
}
// The counterweight, bogie and sprung yoke meet at the saddle.
// Bound each assembly vertically before evaluating its small parts.
float cabin(vec3 p) {
    vec3 q = abs(p);
    float d = 99.0;
    if (p.y > 1.13) {
        float loopX = length(vec2(p.x+0.092,p.y-2.241));
        float beam = abs(loopX-0.867);
        float cheek = max(beam-0.084,q.z-0.067);
        float flange = max(abs(beam-0.087)-0.015,q.z-0.109);
        float arm = max(min(cheek,flange),-0.171-p.x);
        float grip = box(p-vec3(0.041,3.125,0.0),vec3(0.197,0.081,0.631))-0.031;
        float fork = box(vec3(abs(p.x-0.049)-0.221,p.y-3.29,p.z),vec3(0.021,0.118,0.477))-0.017;
        float axle = length(vec2(q.z-0.371,p.y-3.393));
        float wheel = min(max(axle-0.167,abs(p.x-0.049)-0.189),max(axle-0.069,abs(p.x-0.049)-0.29));
        float rod = length(vec2(p.x-0.581,p.z));
        float coil = length(vec2(rod-0.091,wrap(p.y,0.057)))-0.016;
        float spring = max(min(coil,rod-0.061),abs(p.y-1.491)-0.219);
        float socket = box(p-vec3(0.181,1.334,0.0),vec3(0.531,0.047,0.131))-0.023;
        d = min(min(min(wheel,fork),min(arm,grip)),min(spring,socket));
    } else { d = 1.27-p.y; }
    if (p.y > 1.47) { return min(d,p.y-1.347); }
    float roll = girth(p.y);
    float body = box(p,vec3(0.907-roll,1.019,1.126-roll))-0.211;
    float vent = box(p-vec3(0.0,1.241,0.0),vec3(0.617,0.057,0.811))-0.031;
    float roof = box(p-vec3(0.0,1.071,0.0),vec3(0.973,0.017,1.191))-0.119;
    float base = box(p+vec3(0.0,1.23,0.0),vec3(0.821,0.047,1.03))-0.027;
    float bumper = box(p+vec3(0.0,1.141,0.0),vec3(0.901,0.006,1.131))-0.083;
    float runner = box(vec3(q.x-0.761,p.y+1.343,p.z),vec3(0.049,0.071,0.891))-0.017;
    float rail = max(length(vec2(p.y+1.371,q.z-0.737))-0.043,q.x-0.923);
    float lamp = max(length(p.xy+vec2(0.0,0.551))-0.207,abs(p.z+1.331)-0.091);
    float dome = length(vec3(p.xy+vec2(0.0,0.551),1.49*(p.z+1.37)))-0.17;
    lamp = min(lamp,dome*0.67);
    float latch = box(vec3(q.x-1.111,p.y+0.347,p.z-0.219),vec3(0.037,0.009,0.067))-0.023;
    float floorwork = min(min(rail,runner),min(bumper,base));
    return min(d,min(min(latch,floorwork),min(min(lamp,roof),min(vent,body*0.84))));
}
// A curved pane samples both the sky and the darker, nearer line of trees.
vec3 mirrorSky(vec3 r) {
    float motion = 0.0;
    if (rigChanged()) {
        float turnAmount = max(length(viewMatrix[0].xyz - vec3(1.0, 0.0, 0.0)), length(viewMatrix[2].xyz - vec3(0.0, 0.0, 1.0)));
        float shift = length(viewMatrix[3].xyz - vec3(0.0, 0.0, -5.0));
        motion = smoothstep(0.0, 0.12, max(turnAmount, max(0.32 * shift, abs(1.0 - rigFov()))));
    }
    vec3 cAuth = vec3(0.0);
    if (motion < 1.0) {
        vec3 v = normalize(vec3(0.433,0.029,-1.0));
        float dist = min(length(r-v),length(r+v)*1.031);
        float path = r.x+0.871*r.z;
        float f = fbm(vec2(16.11*path,3.13*r.z));
        float h = fbm(vec2(5.31*path,19.71*r.y));
        float sky = fbm(r.xy*vec2(7.27,21.71)+vec2(r.z*4.5));
        float horizon = -0.091+0.173*smoothstep(0.39,0.73,f)+0.053*(h-0.5);
        float wash = bell(dist*2.79);
        vec3 c = mix(vec3(0.131,0.23,0.33),vec3(1.39,0.491,0.171),wash);
        c *= 0.19+0.69*smoothstep(0.29,0.61,sky);
        c += vec3(1.97,0.791,0.13)*bell(21.17*(sky-0.61))*wash;
        c += vec3(3.17,1.079,0.179)*bell(27.0*dist);
        float farLine = smoothstep(horizon+0.009,horizon+0.089,r.y);
        vec3 bank = mix(vec3(0.017,0.071,0.073),vec3(0.311,0.161,0.071),wash);
        c = mix(bank*(0.417+0.71*h),c,farLine);
        vec3 woods = vec3(0.011,0.031,0.043)*(0.31+1.131*h);
        cAuth = mix(woods,c,smoothstep(horizon-0.049,horizon+0.039,r.y));
        if (motion <= 0.0) { return cAuth; }
    }
    // Seamless 360 sky dome and grounded karst silhouette reflection (zero zenith stretch or rear seam).
    vec3 rDir = normalize(r);
    float rHoriz = length(rDir.xz);
    float rElev = atan(rDir.y, max(0.0001, rHoriz));
    vec2 rXZ = rDir.xz / max(0.0001, rHoriz);
    vec2 rbw = rXZ * rXZ;
    float rbNorm = inversesqrt(max(0.0001, dot(rbw, rbw)));
    vec3 sDir = sun();
    float rDist = length(rDir - sDir);
    float backWash = 0.18 * bell(length(rDir + sDir) * 1.9);
    vec2 rDome = rDir.xz / (max(rDir.y, 0.0) + 0.34);
    float sky360 = fbm(rDome * 2.85 + vec2(3.17, 1.93));
    float f360 = fbm(rXZ * 6.4 + vec2(4.71, 2.13));
    float hA = fbm(vec2(rXZ.x * 5.31, rElev * 14.0));
    float hB = fbm(vec2(rXZ.y * 5.31 + 19.7, rElev * 14.0 + 7.3));
    float h360 = mix(0.5, sat(0.5 + (rbw.y * hA + rbw.x * hB - 0.5) * rbNorm), smoothstep(-0.95, -0.35, rElev));
    float horizon360 = -0.065 + 0.155 * smoothstep(0.36, 0.72, f360) + 0.048 * (h360 - 0.5);
    float wash360 = sat(bell(rDist * 2.55) + backWash);
    vec3 c360 = mix(vec3(0.131, 0.23, 0.33), vec3(1.39, 0.491, 0.171), wash360);
    c360 *= 0.22 + 0.66 * smoothstep(0.28, 0.62, sky360);
    c360 += vec3(1.97, 0.791, 0.13) * bell(18.0 * (sky360 - 0.61)) * wash360;
    c360 += vec3(3.17, 1.079, 0.179) * bell(24.0 * rDist);
    float farLine360 = smoothstep(horizon360 + 0.009, horizon360 + 0.089, rElev);
    vec3 bank360 = mix(vec3(0.017, 0.071, 0.073), vec3(0.311, 0.161, 0.071), wash360);
    c360 = mix(bank360 * (0.417 + 0.71 * h360), c360, farLine360);
    vec3 woods360 = vec3(0.011, 0.031, 0.043) * (0.31 + 1.131 * h360);
    c360 = mix(woods360, c360, smoothstep(horizon360 - 0.049, horizon360 + 0.039, rElev));
    if (motion < 1.0) { return mix(cAuth, c360, motion); }
    return c360;
}
vec3 lacquer(vec3 p,vec3 ray,vec3 n) {
    vec3 q = abs(p);
    bool front = p.z < -1.313;
    float lamp = length(p.xy+vec2(0.0,0.551));
    // The brass headlamp surrounds a ribbed lens and wire cage.
    if (front && lamp < 0.215) {
        vec3 brassRim = vec3(0.72, 0.40, 0.11) * (0.65 + 0.35 * sat(dot(n, sun())));
        if (lamp < 0.168) {
            float lensR = lamp / 0.168;
            float cage = min(abs(p.x), abs(p.y + 0.551));
            float rings = 0.72 + 0.28 * cos(lensR * 26.0);
            vec3 filament = vec3(5.8, 3.2, 0.95) * exp(-sq(lensR * 1.45)) * rings;
            filament += vec3(1.1, 0.55, 0.14) * (1.0 - lensR);
            float wire = 1.0 - smoothstep(0.008, 0.014, cage);
            return mix(filament, vec3(0.09, 0.06, 0.03), wire * 0.88);
        }
        return brassRim;
    }
    // Use a stable tangent on each face, including the curved corner posts.
    float end = step(q.x+0.219,q.z);
    float x = mix(p.z,p.x,end);
    float y = p.y-0.401;
    float pitch = mix(0.591,0.649,end);
    float across = wrap(x+0.5*pitch*(1.0-end),pitch);
    vec2 uv = vec2(x,p.y);
    float grit = noise2(uv*95.0);
    float rough = fbm(uv*18.0);
    float patina = fbm(uv*7.5+vec2(3.1,1.7));
    float seam = pitch*0.5-abs(across);
    float lip = mix(1.137,0.911,end)-abs(x);
    vec2 corner = max(vec2(0.123-min(seam,lip),abs(y)-0.437),vec2(0.0));
    float win = length(corner)-0.091;
    float mould = min(abs(abs(y)-0.579),abs(p.y+1.021));
    float weather = sat(0.17+0.681*rough+0.27*grit);
    float wear = smoothstep(0.67,0.86,patina+0.26*(rough-0.5)+0.13*(1.0-grit));
    float dirt = bell((p.y+0.93)*3.71);
    float scratch = bell((patina-0.393)*181.0)*smoothstep(0.45,0.83,grit);
    vec3 base = vec3(0.781,0.018,0.007)*enamel;
    base = mix(base,vec3(0.091,0.027,0.013),wear*(0.17+0.81*dirt));
    vec3 brass = vec3(0.671,0.319,0.087)*(0.57+0.79*patina);
    float metal = 0.0;
    bool hardware = p.y>1.207 || p.y< -1.073;
    if (hardware || abs(y)<0.553 || mould<0.029) {
        metal = 1.0;
        base = vec3(0.067,0.063,0.057);
        if (!hardware && (mould<0.021 || (win>0.009 && win<0.026))) { base = brass; }
        if (win<0.009) { base *= 0.081; }
    }
    if (p.y>1.331 && p.y<3.047) {
        float band = abs(length(vec2(p.x+0.092,p.y-2.241))-0.867);
        float rib = bell((band-0.089)*91.0);
        float spring = length(vec2(p.x-0.581,p.z));
        base += brass*(0.37*rib+0.29*bell(119.0*(spring-0.091)));
        float boss = length(vec2(wrap(atan(p.y-2.241,p.x+0.092),0.271),band));
        base *= 1.0+2.131*bell(37.0*boss);
    }
    if (p.y>3.047 && abs(p.x-0.049)>0.151) {
        float axle = length(vec2(q.z-0.371,p.y-3.393));
        if (abs(axle-0.131)<0.017 || axle<0.051) { base = brass; }
    }
    if (!hardware && p.y< -0.197 && p.y> -1.013) {
        if (end<0.5) {
            float door = abs(abs(x)-0.591);
            base *= 1.0-0.94*bell(door*57.7);
            if (door<0.031 && abs(abs(p.y+0.631)-0.247)<0.079) { base = brass*0.57; }
            if (q.x>1.113 && abs(x-0.219)<0.111 && abs(p.y+0.347)<0.051) { base = brass; }
            vec2 vent = abs(vec2(x-0.891,p.y+0.741));
            if (max(vent.x-0.137,vent.y-0.109)<0.0) {
                base *= 0.11+0.53*bell(107.0*wrap(p.y,0.047));
            }
        }
        float bolt = length(vec2(wrap(x,0.131),abs(p.y+0.619)-0.347));
        base = mix(base,brass,0.67*bell(bolt*83.0));
        base += vec3(0.33,0.131,0.071)*scratch;
    }
    float glass = 1.0-smoothstep(-0.017,0.003,win);
    vec3 axis = vec3(end,0.0,1.0-end);
    float ripple = 0.0047*(rough-0.5)+0.0017*(grit-0.5);
    vec3 normal = normalize(n+axis*(glass*(0.053*x+0.073*across)+ripple)+vec3(0.0,0.067*y*glass,0.0));
    vec3 r = reflect(ray,normal);
    float key = sat(dot(normal,sun()));
    vec3 lit = vec3(0.41,0.50,0.63)*sat(0.73+0.47*n.y)+vec3(2.41,1.17,0.431)*key;
    float rim = pow(1.0-sat(dot(-ray,normal)),3.0);
    float glint = pow(sat(dot(r,sun())),121.0);
    vec3 col = base*lit*(0.21+1.13*weather);
    col += vec3(3.1,1.49,0.57)*glint*(0.13+0.81*weather)*(0.13+0.87*metal);
    vec3 reflected = mirrorSky(r);
    col += vec3(0.71,0.311,0.097)*(0.53+0.47*weather)*sat(-n.x)*bell((p.y-0.371)*1.31);
    col += reflected*(0.031+0.109*metal+0.21*rim);
    col += vec3(1.31,0.67,0.17)*bell(179.0*(mould-0.013))*weather;
    if (glass>0.0) {
        vec2 rear = uv-0.43*vec2(dot(axis,ray),ray.y)/max(0.27,-dot(ray,n));
        float frame = abs(wrap(rear.x,0.717));
        float trans = smoothstep(0.023,0.071,frame)*smoothstep(-0.031,0.11,rear.y);
        float gasket = smoothstep(0.0,0.071,-win);
        float trace = noise2(uv*vec2(81.37,4.71));
        vec3 inside = vec3(0.003,0.006,0.011)+vec3(0.009,0.027,0.037)*trans;
        inside += vec3(1.93,0.891,0.27)*bell(13.71*length(r+normalize(vec3(0.481,-0.09,-1.0))))*gasket;
        inside += reflected*(0.27+0.37*rim)*(0.47+0.53*gasket)*(0.89+0.17*trace);
        col = mix(col,inside,glass);
    }
    return col;
}
// The relay has trussed sides as well as the front face. Keep its
// foundations on the same repeating summit as the rock field.
vec2 relaySteel(vec3 p) {
    float w = 0.56-0.51*sat(p.y/4.71);
    vec2 edge = abs(p.xz)-vec2(w,0.74*w);
    float post = length(edge)-0.071;
    float slope = 4.0*(abs(fract(p.y*0.73)-0.5)-0.25);
    float face = max(abs(p.x-w*slope)*0.51-0.031,abs(edge.y)-0.037);
    float side = max(abs(p.z+0.74*w*slope)*0.61-0.031,abs(edge.x)-0.037);
    float beam = max(max(abs(max(edge.x,edge.y))-0.039,abs(wrap(p.y,0.711))-0.041),abs(p.y-2.21)-2.39);
    float iron = max(min(min(post,beam),min(face,side)),abs(p.y-2.31)-2.511);
    float rim = min(max(length(p.xy-vec2(-0.27,2.71))-0.239,abs(p.z+0.204)-0.049),
                    max(length(p.xy-vec2(0.23,3.67))-0.163,abs(p.z+0.137)-0.047));
    float mast = max(length(p.xz)-0.037,abs(p.y-4.91)-0.691);
    return vec2(min(iron,min(rim,mast)),rim);
}

vec4 relayMast(vec3 eye, vec3 ray, vec4 src) {
    vec4 result = src;
    vec4 site = summit(5);
    float side = 2.0*step(0.0,ray.z)-1.0;
    float start = 48.0*fract((side*(site.y-eye.z)+0.81)/48.0)-0.81;
    float pixel = rigFov()/max(171.0,min(resolution.y,1.157*resolution.x));
    for (int i = 0; i<2; i++) {
        vec3 origin = vec3(eye.x-site.x,eye.y-site.w+0.101,-side*(start+48.0*float(i)));
        vec2 bound = slab(origin-vec3(0.0,2.71,0.0),ray,vec3(0.793,3.29,0.691));
        float d = max(0.025,bound.x);
        float stop = min(min(result.a,79.0),bound.y);
        if (d>stop) { continue; }
        float gap = 100.0;
        float nearest = d;
        float rim = 0.0;
        for (int j = 0; j<108; j++) {
            if (d>stop) { break; }
            vec2 hit = relaySteel(origin+d*ray);
            float h = abs(hit.x);
            if (h<gap) { gap = h; nearest = d; rim = hit.y; }
            if (h<0.0017) { break; }
            d += max(0.003,0.64*h);
        }
        vec3 p = origin+nearest*ray;
        float aa = clamp(nearest*pixel,0.0019,0.151);
        float f = 1.0-smoothstep(0.0017,0.0017+0.73*aa,gap);
        vec3 paint = mix(vec3(0.431,0.027,0.011),vec3(0.531,0.631,0.731),step(0.5,fract(0.79*p.y)));
        if (rim<0.011) { paint = vec3(0.73,0.697,0.617); }
        paint *= 0.47+0.49*sat(0.39-p.x*2.11);
        float amount = f*(1.0-smoothstep(53.0,79.0,nearest));
        vec3 c = mix(result.rgb,distant(paint,nearest),amount);
        vec3 lamp = vec3(0.0,5.57,0.0)-origin;
        float glowDepth = dot(lamp,ray);
        if (glowDepth>0.0 && glowDepth<stop && (f<0.5 || glowDepth<nearest+0.16)) {
            float led = bell(length(lamp-ray*glowDepth)*11.71)*pow(sat(0.5+0.5*cos(4.0*cycle())),7.0);
            c += vec3(15.0,1.31,0.11)*led*(1.0-smoothstep(53.0,79.0,glowDepth));
        }
        float depth = result.a;
        if (amount>0.51) { depth = nearest; }
        result = vec4(c,depth);
    }
    return result;
}

vec4 gondolas(vec3 eye, vec3 ray, vec4 bg, float motion) {
    if (motion==0.0 && ray.x < -0.11 && eye.x<1.2) { return bg; }
    vec4 result = bg;
    float u = 24.0*fract((11.171-2.0*eye.z)/24.0)-2.0;
    // The tram travels with the authored journey. A camera dolly
    // changes the distance to the cars, never their locations.
    if (motion>0.0) { u = 24.0*fract((11.171-shotEye().z-eye.z)/24.0)-2.0; }
    if (ray.z<0.0) { u = 24.0*fract((2.0-u)/24.0)-2.0; }
    for (int i = 0; i < 4; i++) {
        float dz = u+24.0*float(i);
        if (dz > 81.0) { break; }
        float z = eye.z+dz;
        if (ray.z<0.0) { z = eye.z-dz; }
        vec3 q = eye-vec3(2.611,lineHeight(z),z);
        float angle = 0.071*swing*sin(0.26179939*z+cycle()*3.0);
        vec3 origin = vec3(turn(q.xy,angle),q.z)+vec3(0.0,3.211,0.0);
        vec3 dir = vec3(turn(ray.xy,angle),ray.z);
        vec2 bounds = slab(origin-vec3(0.0,1.011,0.0),dir,vec3(1.203,2.613+0.12*motion,1.53));
        float d = max(0.11,bounds.x);
        float stop = min(bounds.y,result.a);
        if (d>stop) { continue; }
        for (int j = 0; j < 256; j++) {
            if (d > stop) { break; }
            vec3 p = origin+d*dir;
            // The roller assembly follows the grade at each wheel
            // while the suspended cabin remains free to swing.
            if (motion>0.0 && p.y>2.71) {
                float grade = lineHeight(z+p.z)-lineHeight(z);
                p.y -= grade*motion*smoothstep(2.71,3.11,p.y);
            }
            float h = cabin(p);
            if (motion>0.0) { h = abs(h); }
            if (h < 0.00063+0.00023*d) {
                vec3 e = vec3(0.0071,0.0,0.0);
                vec3 a = vec3(cabin(p+e),cabin(p+e.yxy),cabin(p+e.yyx));
                vec3 b = vec3(cabin(p-e),cabin(p-e.yxy),cabin(p-e.yyx));
                vec3 n = normalize(a-b+vec3(0.000001));
                vec3 c = lacquer(p,dir,n);
                float opacity = 1.0-smoothstep(57.0,79.0,d);
                result = vec4(mix(result.rgb,distant(c,d),opacity),d);
                break;
            }
            if (motion>0.0 && p.y>2.55) { d += max(h*mix(0.981,0.69,motion),0.00071); }
            else { d += max(h*0.981,0.00071); }
        }
    }
    return result;
}

vec4 lineView(vec3 eye, vec3 ray, vec4 src) {
    float motion = 0.0;
    if (rigChanged()) {
        vec3 shift = eye-shotEye();
        shift.z = wrap(shift.z,48.0);
        float turnAmount = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        motion = smoothstep(0.0,0.29,length(shift)+turnAmount+abs(rigFov()-1.0));
    }
    vec4 c = src;
    if (motion<1.0) { c = relay(eye,ray,src); }
    if (motion>0.0) { c = mix(c,relayMast(eye,ray,src),motion); }
    c = pylon(eye,ray,c,motion);
    vec4 background = c;
    if (motion<1.0) {
        if (ray.z<0.0) { c = cables(vec3(eye.xy,68.0-eye.z),vec3(ray.xy,-ray.z),c); }
        else { c = cables(eye,ray,c); }
    }
    if (motion>0.0) { c = mix(c,tensionLines(eye,ray,background),motion); }
    return gondolas(eye,ray,c,motion);
}

vec4 draw(vec2 uv) {
    ivec2 size = ivec2(textureSize(worldTex,0));
    vec4 c = texelFetch(worldTex,min(ivec2(uv*vec2(size)),size-ivec2(1)),0);
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    c = lineView(eye,ray,c);
    float grain = (hashCell(ivec2(floor(uv*resolution)))-0.5)*0.009;
    return vec4(clamp(expose(c.rgb)+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(v_texCoord)); }
