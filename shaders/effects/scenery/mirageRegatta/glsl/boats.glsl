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
uniform float wind;
uniform float spray;
uniform float daylight;
uniform float caustics;
uniform float breakers;
uniform float cloudsHigh;
uniform float focus;
uniform sampler2D depthTex;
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

float sailView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.241,max(0.29*displacement,max(direction,0.66*roll)+lens));
}

vec4 cayShape(int i) {
    if (i==0) { return vec4(-25.0,39.0,9.0,30.0); }
    if (i==1) { return vec4(-36.0,-8.0,6.7,15.9); }
    if (i==2) { return vec4(-12.0,-41.0,6.8,23.1); }
    if (i==3) { return vec4(25.0,-34.0,5.4,12.3); }
    return vec4(44.0,4.0,7.7,20.3);
}

float cayAngle(int i) {
    if (i==0) { return 0.20; }
    if (i==1) { return -0.38; }
    if (i==2) { return 1.39; }
    if (i==3) { return -0.72; }
    return 0.27;
}

vec3 sailClear(vec3 eye) {
    float floorY = eye.y;
    for (int i = 0; i<5; i++) {
        vec4 cay = cayShape(i);
        vec2 rel = eye.xz-cay.xy;
        float a = cayAngle(i);
        vec2 local = rel*cos(a)+vec2(rel.y,-rel.x)*sin(a);
        vec2 pad = max(abs(local)-vec2(5.17),vec2(0.0));
        float r = length(pad/cay.zw);
        float crown = 1.0-smoothstep(0.97,1.69,r);
        floorY = max(floorY,10.53*crown);
    }
    float reach = length(eye.xz-vec2(-9.40,15.71));
    float overhang = 1.0-smoothstep(4.41,9.37,reach);
    floorY = max(floorY,11.21*overhang);
    return vec3(eye.x,floorY,eye.z);
}

vec3 shotEye() {
    float t = tau();
    return vec3(1.917*(travel-0.5),0.711+0.517*altitude+0.117*sin(4.0*t),1.717*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    float radius = length(eye.xz);
    if (radius>36.0) {
        float factor = (36.0+18.0*(radius-36.0)/(radius-18.0))/radius;
        eye = vec3(eye.x*factor,eye.y,eye.z*factor);
    }
    float crossing = (1.0-smoothstep(3.91,5.63,abs(eye.z-7.73)))*(1.0-smoothstep(4.37,6.91,abs(eye.x-1.69)));
    float freeboard = 0.511+0.56*crossing;
    if (eye.y<freeboard+0.08) { eye.y = freeboard+0.0064/(freeboard+0.16-eye.y); }
    if (eye.y>18.0) { eye.y = 18.0+8.0*(eye.y-18.0)/(eye.y-10.0); }
    return sailClear(eye);
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.61,1.4,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.11);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.021*sin(3.0*t)+0.015*sin(t));
    vec2 yz = turn(vec2(p.y,0.917-0.341*tall),0.009+0.013*sin(t)+0.009*sin(5.0*t)-0.142*tall);
    vec2 xz = turn(vec2(p.x,yz.y),0.111*(travel-0.5)+0.039*sin(t)-0.251*tall);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float polarity(float x) { return 2.0*step(0.0,x)-1.0; }

vec3 reciprocal(vec3 ray) {
    vec3 direction = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    return direction/max(abs(ray),vec3(0.0000001));
}

vec4 vessel(int i, float t) {
    float f = float(i);
    float a = hashCell(ivec2(vec2(3.0,f)));
    float b = hashCell(ivec2(vec2(7.0,f)));
    float z = 39.7+10.71*(f-2.0)+16.0*a;
    float x = z*(0.537+0.081*(f-2.0))+5.1*sin(t*2.0+f);
    float yaw = 0.33+0.151*b;
    if (i == 0) {
        x = 1.691+0.337*sin(t)+0.314*sin(2.0*t);
        z = 8.031+0.311*sin(2.0*t)+0.261*cos(t);
        yaw = -0.233+0.053*sin(t+0.21);
    }
    if (i == 1) {
        x = -12.117+0.531*sin(t+0.39);
        z = 19.73+1.87*sin(t*2.0+1.7);
        yaw = -0.171+0.231*cos(t);
    }
    return vec4(x,0.039*sin(4.0*t+f)+0.021*cos(7.0*t+3.0*f),z,yaw);
}
vec3 boatRay(vec3 p, vec4 boat, float a) {
    vec2 q = turn(p.xz,-boat.w);
    return vec3(turn(vec2(q.x,p.y),a),q.y);
}

// The luff and leech meet at a swept tip. The concave foot tightens in a gust.
vec2 edges(float v) {
    float curl = sq(sq(v));
    return vec2(-2.717+4.717*v+0.973*curl,1.179+0.181*v+0.297*v*v+1.316*curl);
}
float tension(float u, float v) {
    return 0.443+0.874*(1.0-v)*u*(1.0-u);
}
float panel(float u, float v, float t) {
    float s = sin(3.14159265*u)*(1.0-v);
    return -s*(0.351+0.217*wind+0.057*sin(t*4.0+v*7.419))-0.19*v;
}
vec2 boatSpan(vec3 o, vec3 d, vec3 lo, vec3 hi, float limit) {
    vec3 inv = reciprocal(d);
    vec3 a = (lo-o)*inv;
    vec3 b = (hi-o)*inv;
    vec3 start = min(a,b);
    vec3 stop = max(a,b);
    return vec2(max(0.001,max(start.x,max(start.y,start.z))),min(limit,min(stop.x,min(stop.y,stop.z))));
}

// Invert the curved sail's height and width, then measure displacement
// from the billowing panel along the boat's transverse axis.
vec4 sailSample(vec3 p, float t) {
    float v = sat((p.y-0.443)/3.84);
    vec2 ab = edges(v);
    float u = sat((p.x-ab.x)/max(0.00001,ab.y-ab.x));
    for (int j = 0; j<4; j++) {
        float bow = 0.874*u*(1.0-u);
        v = sat((p.y-0.443-bow)/(3.84-bow));
        ab = edges(v);
        float dv = -0.874*(1.0-2.0*u)*(1.0-v)/(3.84-bow);
        float cube = v*v*v;
        float sweep = mix(4.717+3.892*cube,0.181+0.594*v+5.264*cube,u);
        float dx = ab.y-ab.x+sweep*dv;
        u = sat(u+(p.x-mix(ab.x,ab.y,u))/max(0.00001,dx));
    }
    float lift = 0.874*u*(1.0-u);
    v = sat((p.y-0.443-lift)/(3.84-lift));
    ab = edges(v);
    float f = p.z-panel(u,v,t);
    float excess = max(ab.x-p.x,p.x-ab.y);
    float gap = max(abs(f),max(excess,abs(p.y-tension(u,v)-3.84*v)));
    return vec4(f,u,v,gap);
}

// Search front to back, including rays that cross a fold more than once.
vec3 sailCrossing(vec3 o, vec3 d, float limit, float t) {
    vec2 span = boatSpan(o,d,vec3(-2.731,0.431,-0.67),vec3(2.987,4.296,0.001),limit);
    if (span.x>span.y) { return vec3(-1.0); }
    vec2 y = vec2(o.y)+d.y*span;
    float left = edges(sat((min(y.x,y.y)-0.662)/3.621)).x;
    float right = edges(sat((max(y.x,y.y)-0.443)/3.84)).y;
    if (abs(d.x)>0.00001) {
        vec2 ends = (vec2(left-0.014,right+0.014)-vec2(o.x))/d.x;
        span = vec2(max(span.x,min(ends.x,ends.y)),min(span.y,max(ends.x,ends.y)));
    } else if (o.x<left-0.014 || o.x>right+0.014) { return vec3(-1.0); }
    if (span.x>span.y) { return vec3(-1.0); }
    float count = min(24.0,4.0+ceil(3.0*(span.y-span.x)));
    float a = span.x;
    vec4 startUV = sailSample(o+d*a,t);
    float fa = startUV.x;
    float prevGap = 1.0;
    float gap = startUV.w;
    uint minima = 0u;
    for (int k = 1; k<=24; k++) {
        float b = mix(span.x,span.y,float(k)/count);
        vec4 nextUV = sailSample(o+d*b,t);
        float fb = nextUV.x;
        if (gap<0.16 && gap<=min(prevGap,nextUV.w)+0.002) {
            minima = minima | (1u<<uint(k-1));
        }
        prevGap = gap;
        gap = nextUV.w;
        if (fa*fb<=0.0) {
            float lo = a;
            float hi = b;
            float fl = fa;
            float fh = fb;
            for (int j = 0; j<6; j++) {
                float split = mix(lo,hi,clamp(abs(fl)/max(0.0000001,abs(fl)+abs(fh)),0.1,0.9));
                float f = sailSample(o+d*split,t).x;
                if (f*fl<=0.0) { hi = split; fh = f; }
                else { lo = split; fl = f; }
            }
            float dist = mix(lo,hi,abs(fl)/max(0.0000001,abs(fl)+abs(fh)));
            vec3 p = o+d*dist;
            vec4 sampleUV = sailSample(p,t);
            vec2 bounds = edges(sampleUV.z);
            float dy = p.y-tension(sampleUV.y,sampleUV.z)-3.84*sampleUV.z;
            if (abs(dy)<0.012 && p.x>=bounds.x-0.013 && p.x<=bounds.y+0.013) {
                return vec3(dist,sampleUV.yz);
            }
        }
        if (float(k)>=count) { break; }
        a = b;
        fa = fb;
    }
    // A grazing ray can cross a fold twice between samples. Search
    // the local minima in depth order so a distant fold cannot hide a hem.
    if (gap<0.16 && gap<=prevGap+0.002) { minima = minima | (1u<<uint(count)); }
    for (int j = 0; j<=24; j++) {
        if (minima==0u) { break; }
        bool refine = (minima & 1u)!=0u;
        minima = minima>>1u;
        if (!refine) { continue; }
        float bestT = mix(span.x,span.y,float(j)/count);
        float closest = sailSample(o+d*bestT,t).w;
        float strideT = (span.y-span.x)/count;
        for (int k = 0; k<8; k++) {
            strideT *= 0.5;
            float aT = max(span.x,bestT-strideT);
            float bT = min(span.y,bestT+strideT);
            float ga = sailSample(o+d*aT,t).w;
            float gb = sailSample(o+d*bT,t).w;
            if (ga<closest && ga<gb) { bestT = aT; closest = ga; }
            else if (gb<closest) { bestT = bT; closest = gb; }
        }
        if (closest<0.008) { return vec3(bestT,sailSample(o+d*bestT,t).yz); }
    }
    return vec3(-1.0);
}

vec4 cloth(vec3 o, vec3 d, vec4 h, int i, float t, bool mirror) {
    float dist = 0.0;
    vec2 p = vec2(0.0);
    float u = 0.5;
    float v = 0.0;
    if (sailView()>0.0 && (d.z<0.47+0.36*sailView() || o.z> -1.0 || abs(d.y)>0.58-0.21*sailView())) {
        vec3 crossing = sailCrossing(o,d,h.a,t);
        if (crossing.x<0.0) { return h; }
        dist = crossing.x;
        u = crossing.y;
        v = crossing.z;
        p = o.xy+d.xy*dist;
    } else {
        if (d.z < 0.051) { return h; }
        dist = -o.z / d.z;
        p = o.xy + d.xy * dist;
        if (p.y < -0.187 || p.y > 5.13 || abs(p.x) > 3.74 || dist > h.a + 1.84 || dist < 0.0) { return h; }
        v = sat((p.y - 0.51) * 0.26041667);
        u = 0.5;
        for (int k = 0; k < 5; k++) {
            vec2 ab = edges(v);
            u = sat((p.x - ab.x) / max(0.001, ab.y - ab.x));
            dist = (panel(u, v, t) - o.z) / d.z;
            p = o.xy + d.xy * dist;
            v = sat((p.y - tension(u, v)) * 0.26041667);
        }
    }
    vec2 edge = edges(v);
    float y = p.y - tension(u, v) - 3.84 * v;
    float margin = min(p.x - edge.x, edge.y - p.x);
    float trim = min(margin, 3.84 * v);
    if (y > 0.012 || y < -0.012 || margin < -0.013 || dist < 0.01 || dist >= h.a) { return h; }

    float a = v + 0.028 * sin(v * 6.283185 + 0.78 * u);
    float band = abs(a - 0.275);

    // Rich sunlit vermilion-tangerine hero sail, warm saffron-gold left canoe sail
    vec3 base = vec3(4.31, 0.211, 0.007);
    if (i == 1) { base = vec3(3.18, 1.32, 0.065); }
    if (i > 1) {
        base = mix(vec3(2.25, 0.14, 0.025), vec3(2.85, 1.18, 0.12), hashCell(ivec2(vec2(float(i), 9.0))));
    }
    vec3 creamStripe = vec3(3.893, 3.011, 1.947);
    if ((u > 0.885 || abs(v - 0.845) < 0.032 || v > 0.942) && i != 1) {
        base = creamStripe;
    }

    if (mirror) {
        float folded = 0.77+0.17*sin(28.11*u+v*5.31)+0.11*cos(v*21.11);
        float tapa = 1.0-smoothstep(0.081,0.113,band);
        base = mix(base,vec3(0.827,0.293,0.074),tapa*(1.0-smoothstep(0.83,0.93,u)));
        return vec4(base*folded,dist);
    }
    float seam = abs(fract(12.0 * u) - 0.5);
    float batten = abs(fract(6.0 * v + 0.5) - 0.5);
    float weave = noise2(vec2(480.0 * u, 340.0 * v));
    // Diagonal billow creases radiating from clew and tack
    float crease = 0.5 + 0.5 * sin(24.0 * (u * 0.65 - v * 0.85) + 2.4 * noise2(vec2(u * 11.0, v * 9.0)));
    float fold = noise2(vec2(u * 42.0 + v * 1.1, 6.2 * v));

    float translucency = 0.62 + 0.42 * sin(u * 3.14159) + 0.24 * fold + 0.16 * crease;
    translucency *= 0.84 + 0.24 * smoothstep(0.0, 0.43, seam);
    translucency *= 0.64 + 0.36 * (1.0 - smoothstep(0.435, 0.496, seam));

    float hem = bell((u-0.881)*137.0)+bell((v-0.812)*187.0);
    float seamLight = bell((seam-0.421)*53.1)+0.717*bell((seam-0.451)*87.3);
    float foldDark = cos(4.0*t+v*11.7+u*5.311);
    translucency *= 0.791+0.179*foldDark+0.313*seamLight+0.213*sin(u*75.39+0.619*fold);
    vec3 paint = base*(1.0-0.671*hem);
    if (band < 0.112 && u < 0.885) {
        // Intricate Polynesian bark-cloth (tapa) rosette & chevron geometric motif
        vec2 tile = vec2(6.331*u-1.917*(a-0.275),(a-0.275)*6.13);
        if (band > 0.082) { tile *= 2.0; }
        vec2 q = abs(fract(tile + vec2(0.0, 0.5)) - vec2(0.5));
        float diamond = abs(q.x + q.y - 0.50);
        float rosette = abs(length(vec2(min(q.x, q.y) * 2.55, max(q.x, q.y) - 0.24)) - 0.152);
        float chevron = abs(abs(q.x - q.y) - 0.163);
        float theta = atan(q.y,q.x+0.000001);
        float ray = 0.5+0.5*cos(8.0*theta);
        float flower = abs(length(q)-0.081-0.291*ray);
        if (band<0.082) { chevron = min(flower,abs(q.x-q.y)*1.379); }
        float leaf = abs(q.x*q.x+q.y*q.y-0.071);
        float motif = 1.0 - smoothstep(0.011, 0.041, min(diamond, min(rosette, chevron)));
        motif = max(motif,(1.0-smoothstep(0.013,0.027,leaf))*sat(1.7-12.0*abs(q.x-q.y)));
        if (band > 0.103 || abs(band - 0.082) < 0.0065) { motif = 1.0; }
        vec3 darkBark = vec3(0.183, 0.047, 0.011);
        vec3 warmTapa = vec3(2.45, 1.56, 0.64);
        paint = mix(darkBark, warmTapa, motif);
    }

    float shirr = noise2(vec2(215.0 * u, 6.5 * v + fold * 0.55));
    paint *= translucency * (0.72 + 0.38 * shirr + 0.14 * weave);
    // Warm sunlit subsurface orange glow near billowing center-lower belly
    paint += vec3(1.18, 0.351, 0.041) * sq(1.0 - u) * sat(1.65 - 1.85 * v) * daylight;
    paint *= 1.0 - 0.38 * bell(20.0 * (batten - 0.012));

    if (batten < 0.022 || trim < 0.026) {
        float m = min(trim * 32.0, batten * 34.0);
        paint = vec3(0.24, 0.078, 0.022) * (0.45 + 0.65 * weave) + vec3(1.15, 0.74, 0.36) * bell(4.2 * (m - 0.31));
        if (seam > 0.38) { paint = mix(paint, creamStripe, 0.52); }
    }
    return vec4(paint, dist);
}

vec3 timber(vec3 p, vec3 n, vec3 ray) {
    float seam = p.y+0.11*p.z-0.017*p.x*p.x;
    float grain = noise2(vec2(3.71*p.x,331.73*seam));
    float rib = noise2(vec2(11.31*p.x,97.11*seam+0.61*grain));
    vec3 v = normalize(n+vec3(0.037*(grain-0.5),0.071*(rib-0.5),0.01));
    vec3 r = reflect(ray,v);
    float sky = smoothstep(-0.19,0.71,r.y);
    float fres = 0.037+0.791*pow(sat(1.0+dot(v,ray)),4.0);
    float sun = pow(sat(dot(r,normalize(vec3(0.791,0.511,0.317)))),83.31);
    float top = sat(dot(v,vec3(0.71,0.63,-0.286)));
    vec3 varnish = vec3(0.071,0.023,0.009)*(0.17+0.63*sq(grain)+0.591*sq(rib));
    vec3 glint = mix(vec3(0.019,0.147,0.173),vec3(0.617,1.071,1.511),sky);
    return varnish*(0.137+top)+glint*(fres+0.027*grain)+vec3(8.71,6.11,3.171)*sun;
}
vec4 hull(vec3 eye, vec3 d, vec4 h, int i) {
    vec3 o = eye;
    vec3 scale = vec3(3.891,0.327,0.461);
    if (i == 1) {
        o += vec3(1.319,0.071,2.107);
        scale = vec3(1.89,0.211,0.181);
    }
    vec3 inv = reciprocal(d);
    vec3 ta = (-scale*vec3(1.0,2.46,1.0)-o)*inv;
    vec3 tb = (scale*vec3(1.0,2.46,1.0)-o)*inv;
    vec3 front = min(ta,tb);
    vec3 back = max(ta,tb);
    float z = max(0.001,max(front.x,max(front.y,front.z)));
    float end = min(h.a,min(back.x,min(back.y,back.z)));
    for (int k = 0; k < 96; k++) {
        if (k>=18+int(78.0*sailView())) { break; }
        if (z > end) { break; }
        vec3 p = o+z*d;
        float f = clamp(p.x/scale.x,-1.0,1.0);
        float up = 0.377*f*f+0.967*sq(f*f);
        float y = p.y/scale.y-up;
        float taper = 1.0-0.903*sq(f);
        vec2 q = vec2(y,p.z/scale.z/taper);
        float r = length(q);
        float tip = 1.0-smoothstep(0.803,1.0,abs(f));
        float gap = max(r-1.0,max(y-0.85,0.81-y-1.93*tip));
        if (gap < 0.012) {
            float du = (0.754+3.868*f*f)*f;
            float dx = (-q.x*du+1.806*f*sq(q.y)/taper)/scale.x;
            vec3 n = normalize(vec3(dx,q.x/scale.y,q.y/(taper*scale.z)));
            if (y > 0.831) { n = normalize(vec3(-0.29*f,1.0,0.0)); }
            vec3 c = timber(p,n,d);
            float rail = bell((y-0.661)*17.3)+0.591*bell((y-0.79)*43.71);
            float carve = bell((y-0.417-0.031*cos(51.17*p.x))*41.71);
            float gild = 0.37+0.611*noise2(vec2(p.x*10.73,y*47.9));
            c += vec3(0.791,0.281,0.053)*gild*(rail+0.31*carve);
            c += vec3(1.131,0.391,0.071)*smoothstep(0.71,0.85,y)*(0.11+1.39*sat(n.y));
            if (y > 0.819) { c = mix(c,vec3(0.051,0.023,0.011),1.0-smoothstep(0.267,0.419,abs(q.y))); }
            return vec4(c,z);
        }
        z += max(0.003,0.631*gap*min(scale.y,taper*scale.z));
    }
    return h;
}

vec4 spar(vec3 o, vec3 d, vec4 h, vec3 a, vec3 b, float r) {
    vec3 axis = b-a;
    vec3 p = a-o;
    vec3 proj = axis-d*dot(d,axis);
    float u = sat(-dot(p,proj)/max(dot(proj,proj),0.00001));
    vec3 v = p+axis*u;
    float z = dot(v,d);
    vec3 delta = z*d-v;
    float gap = r*r-dot(delta,delta);
    if (gap < 0.0) { return h; }
    float dist = z-sqrt(gap);
    if (sailView()>0.0) {
        float startDist = dist;
        float startAlong = u;
        // A nearly end-on ray can reach a spar well before its closest approach.
        float len2 = dot(axis,axis);
        float axial = dot(d,axis)/len2;
        float startU = -dot(p,axis)/len2;
        vec3 lateral = d-axis*axial;
        float speed2 = dot(lateral,lateral);
        bool body = false;
        if (speed2>0.0000001) {
            float centerT = dot(p,lateral)/speed2;
            vec3 dif = centerT*lateral-p-axis*startU;
            float span = r*r-dot(dif,dif);
            if (span>=0.0) {
                float sideT = centerT-sqrt(span/speed2);
                float sideU = startU+axial*sideT;
                if (sideU>=0.0 && sideU<=1.0) {
                    u = sideU;
                    dist = sideT;
                    body = true;
                }
            }
        }
        if (!body) {
            u = step(0.0,-axial);
            v = p+axis*u;
            z = dot(v,d);
            delta = z*d-v;
            gap = r*r-dot(delta,delta);
            if (gap<0.0) { return h; }
            dist = z-sqrt(gap);
        }
        u = mix(startAlong,u,sailView());
        dist = mix(startDist,dist,sailView());
        v = p+axis*u;
    } else if (z>h.a+r) { return h; }
    if (dist >= h.a || dist <= 0.0) { return h; }
    vec3 n = normalize(dist*d-v);
    vec3 c = timber(o+dist*d,n,d)*1.71;
    if (r<0.009) { c = mix(c,vec3(0.891,0.511,0.231),0.51); }
    if (r>0.009 && r<0.041) { c += vec3(0.317,0.091,0.029)*(0.57+sat(n.y)); }
    if (r>0.041 && (u < 0.14 || u > 0.86)) { c = vec3(0.96,0.569,0.183)*(0.317+0.341*sin(u*199.7)+0.616*sat(n.y)); }
    if (r>0.049) {
        vec3 pt = o+dist*d;
        float light = sat(dot(n,vec3(0.611,0.717,-0.481)));
        float grain = noise2(vec2(131.1*(pt.x+pt.y),pt.z*7.33));
        float rim = pow(sat(dot(reflect(d,n),normalize(vec3(0.571,0.677,0.217)))),29.0);
        float tie = min(abs(pt.z+2.071),abs(pt.z+0.351));
        vec3 color = vec3(0.793,0.231,0.041)*(0.271+1.171*grain)*(0.211+1.271*light);
        if (tie<0.167) {
            float turnA = atan(n.y,n.x+0.00001);
            float wrap = 0.5+0.5*cos(pt.z*241.0+turnA);
            color = vec3(1.711,1.061,0.381)*(0.37+light)*(0.17+1.171*wrap);
            rim *= 0.271;
        }
        c = color+vec3(4.911,3.391,1.97)*rim;
    }
    return vec4(c,dist);
}

// Intersect only the nearby segments of each curved yard. These use
// the same edge and tension functions as the sail, including its billow.
vec4 yard(vec3 o, vec3 d, vec4 prior, float t) {
    vec4 hit = prior;
    float row = 0.0;
    float last = 0.0;
    bool foot = false;
    if ((o.z< -4.0 && d.z>0.4) || sailView()<=0.0) {
        if (d.z<0.051) { return hit; }
        float slope = d.y/d.z;
        float y = o.y-o.z*slope;
        float v = (y-0.443)/max(0.117,3.84+0.19*slope);
        if (v>1.031 || v< -0.147) { return hit; }
        row = floor(clamp(v,0.0,0.999)*18.0)-1.0;
        last = row+2.0;
        foot = y>0.291-abs(slope) && y<0.711+abs(slope);
    } else {
        vec2 path = boatSpan(o,d,vec3(-2.76,0.401,-0.23),vec3(3.01,4.32,0.031),hit.a);
        float rate = d.z+(0.19/3.84)*d.y;
        float bias = o.z+0.003+(0.19/3.84)*(o.y-0.443);
        if (abs(rate)>0.000001) {
            vec2 rangeT = (vec2(-0.029,0.029)-vec2(bias))/rate;
            path = vec2(max(path.x,min(rangeT.x,rangeT.y)),min(path.y,max(rangeT.x,rangeT.y)));
        }
        if (path.x<=path.y) {
            vec2 crossings = vec2(o.y-0.443)+d.y*path;
            row = max(0.0,floor((min(crossings.x,crossings.y)-0.029)*(18.0/3.84)));
            last = min(17.0,floor((max(crossings.x,crossings.y)+0.029)*(18.0/3.84)));
        } else { last = -1.0; }
        vec2 low = boatSpan(o,d,vec3(-2.76,0.409,-0.69),vec3(1.22,0.70,0.04),hit.a);
        foot = low.x<=low.y;
    }
    for (int j = 0; j<18; j++) {
        if (row+float(j)>last) { break; }
        float a = clamp((row+float(j))/18.0,0.0,1.0);
        float b = min(a+1.0/18.0,1.0);
        if (a>=b) { continue; }
        vec2 left = edges(a);
        vec2 right = edges(b);
        float da = -0.19*a-0.003;
        float db = -0.19*b-0.003;
        hit = spar(o,d,hit,vec3(left.x,0.443+3.84*a,da),vec3(right.x,0.443+3.84*b,db),0.019-0.013*a);
        hit = spar(o,d,hit,vec3(left.y,0.443+3.84*a,da),vec3(right.y,0.443+3.84*b,db),0.027-0.017*a);
    }
    if (foot) {
        vec3 pt = vec3(-2.717,0.443,0.0);
        for (int j = 1; j<=11; j++) {
            float u = float(j)/11.0;
            vec3 b = vec3(-2.717+3.896*u,tension(u,0.0),panel(u,0.0,t));
            hit = spar(o,d,hit,pt,b,0.031);
            pt = b;
        }
    }
    return hit;
}
vec4 regatta(vec3 eye, vec3 ray, vec4 scene, float t, int count) {
    vec4 hit = scene;
    for (int i = 0; i < 9; i++) {
        if (i >= count) { break; }
        if (i>=2 && (ray.y>0.117+0.89*sailView() || ray.x<0.239-1.25*sailView())) { break; }
        vec4 boat = vessel(i,t);
        vec3 w = boat.xyz-eye;
        float mid = dot(w,ray);
        vec3 delta = w-mid*ray;
        if (mid < -5.81 || mid > hit.a+5.81 || dot(delta,delta) > 32.1) { continue; }
        float rock = 0.026*sin(t*4.0+float(i)*2.311)+0.019*sin(2.0*t);
        vec3 o = boatRay(-w,boat,rock);
        vec3 d = boatRay(ray,boat,rock);
        vec4 obj = vec4(vec3(0.0),hit.a);
        obj = cloth(o,d,obj,i,t,count<9);
        obj = hull(o,d,obj,0);
        if (i < 2) {
            obj = hull(o,d,obj,1);
            float refT = -o.z/max(0.011,d.z);
            bool crossbar = abs(o.y+refT*d.y)<0.711+2.317*abs(d.y)/max(0.11,d.z);
            if (sailView()>0.0) {
                vec2 span = boatSpan(o,d,vec3(-2.81,0.0,-2.19),vec3(0.29,0.52,0.21),obj.a);
                crossbar = span.x<=span.y;
            }
            if (crossbar) {
                for (int k = 0; k < 2; k++) {
                    float x = float(k)*2.031-1.83;
                    vec3 a = vec3(x,0.179,0.127);
                    for (int j = 1; j<=9; j++) {
                        float u = float(j)/9.0;
                        float arch = sin(3.14159265*u);
                        vec3 b = vec3(x-0.891*u+0.117*arch,0.179+0.253*arch-0.093*sq(sq(u)),0.127-2.235*u);
                        float radius = 0.057+0.021*smoothstep(0.83,0.96,u)+0.017*bell((u-0.217)*11.3);
                        obj = spar(o,d,obj,a,b,radius);
                        a = b;
                    }
                }
            }
            obj = yard(o,d,obj,t);
            obj = spar(o,d,obj,vec3(1.177,0.14,0.0),vec3(1.179,0.471,0.0),0.043);
            obj = spar(o,d,obj,vec3(-2.717,0.19,0.0),vec3(-2.717,0.461,0.0),0.034);
            obj = spar(o,d,obj,vec3(2.119,0.229,0.021),vec3(edges(0.571).y,2.635,-0.109),0.0073);
            obj = spar(o,d,obj,vec3(-3.591,0.579,0.0),vec3(2.973,4.283,-0.19),0.0061);
        }
        if (obj.a < hit.a) {
            hit = vec4(mix(obj.rgb,vec3(0.247,0.627,1.06),1.0-exp(-max(0.0,obj.a-11.1)*0.0064)),obj.a);
        }
    }
    return hit;
}

float seaDepth(vec2 uv) {
    ivec2 cell = ivec2(uv*vec2(textureSize(depthTex,0)));
    return texelFetch(depthTex,cell,0).x;
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float z = seaDepth(uv);
    vec4 prior = vec4(0.0,0.0,0.0,z);
    if (sailView()<=0.0 && (z<3.011 || ray.x< -0.881)) { return vec4(0.0); }
    vec4 h = regatta(eye,ray,prior,tau(),9);
    if (h.a>=z) { return vec4(0.0); }
    return h;
}

void main() { fragColor = draw(v_texCoord); }
