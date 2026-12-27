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
uniform sampler2D seaTex;
uniform sampler2D coralTex;
uniform sampler2D peaksTex;
uniform sampler2D depthTex;
uniform sampler2D boatTex;
uniform sampler2D fieldTex;
uniform sampler2D lightTex;
uniform sampler2D skyTex;
uniform sampler2D shelfTex;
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

// The reflection keeps the curved sail, hull and float. The high
// frequency fabric pattern is integrated into its mean dye color.
vec4 reflectedBoat(vec3 origin, vec3 ray, vec4 prior, float t) {
    vec4 hit = prior;
    for (int i = 0; i<2; i++) {
        vec4 boat = vessel(i,t);
        vec3 w = boat.xyz-origin;
        float mid = dot(w,ray);
        if (mid>hit.a+5.81 || (mid< -3.911 && (sailView()<=0.0 || mid< -5.81)) || dot(w,w)-mid*mid>29.11) { continue; }
        float rock = 0.026*sin(t*4.0+float(i)*2.311)+0.019*sin(2.0*t);
        vec3 o = boatRay(-w,boat,rock);
        vec3 d = boatRay(ray,boat,rock);
        hit = cloth(o,d,hit,i,t,true);
        if (o.y<1.11 || sailView()>0.0) {
            hit = hull(o,d,hit,0);
            hit = hull(o,d,hit,1);
        }
    }
    return hit;
}

float seaDepth(vec2 uv) {
    ivec2 cell = ivec2(uv*vec2(textureSize(depthTex,0)));
    return texelFetch(depthTex,cell,0).x;
}
// A flight of white terns, each banking on a different beat above the lagoon.
vec3 terns(vec2 p, vec3 skyColor, float t) {
    vec3 col = skyColor;
    if (p.y < 0.133 || p.x < 0.249) { return col; }
    for (int i = 0; i < 4; i++) {
        float f = float(i);
        float a = hashCell(ivec2(vec2(f,6.0)));
        float b = hashCell(ivec2(vec2(f,14.0)));
        float phase = t+f*0.57;
        vec2 center = vec2(0.597+0.247*sin(phase)+0.126*b,0.269+0.051*cos(phase)+0.131*a);
        vec2 q = turn(p-center,0.411*cos(phase)+0.31*sin(phase*2.0));
        float size = 0.014+0.009*b;
        q /= size;
        float flap = 0.18+0.26*sin(6.0*t+13.1*b);
        float w = abs(q.x);
        float ridge = w*flap+0.171*sin(3.27*w);
        float d = abs(q.y-ridge)-0.083*(1.0-w*w);
        d = min(d,length(q*vec2(1.0,0.46))-0.097);
        float alpha = (1.0-smoothstep(-0.033,0.027,d))*(1.0-smoothstep(0.931,1.0,w));
        vec3 wing = mix(vec3(0.039,0.079,0.146),vec3(3.071,3.231,2.97),smoothstep(-0.052,0.011,q.y-ridge+0.057));
        col = mix(col,wing,alpha);
    }
    return col;
}

vec4 weather(vec2 p) {
    vec2 uv = fract(p/512.0)*512.0;
    ivec2 a = ivec2(floor(uv))%ivec2(512);
    ivec2 b = (a+ivec2(1))%ivec2(512);
    vec2 f = fract(uv);
    vec4 r = mix(texelFetch(fieldTex,a,0),texelFetch(fieldTex,ivec2(b.x,a.y),0),f.x);
    vec4 s = mix(texelFetch(fieldTex,ivec2(a.x,b.y),0),texelFetch(fieldTex,b,0),f.x);
    return mix(r,s,f.y);
}

vec3 sky(vec2 p, float t) {
    float wing = max(0.0,abs(p.x)-0.811);
    float offset = wing-wing/(1.0+2.861*wing);
    vec2 domain = p+vec2(1.125-polarity(p.x)*offset,0.0);
    vec2 q = clamp(domain*384.0-vec2(0.5),vec2(0.0),vec2(862.997,222.997));
    ivec2 b = ivec2(q);
    vec2 uv = fract(q);
    vec3 x = mix(texelFetch(skyTex,b,0).xyz,texelFetch(skyTex,b+ivec2(1,0),0).xyz,uv.x);
    vec3 y = mix(texelFetch(skyTex,b+ivec2(0,1),0).xyz,texelFetch(skyTex,b+ivec2(1),0).xyz,uv.x);
    vec3 c = mix(x,y,uv.y);
    float fine = weather(p*1191.0+vec2(17.1*sin(t),13.1*cos(t))).w;
    c *= 1.0+0.231*(fine-0.5)*smoothstep(0.111,0.819,c.x);
    vec3 clear = vec3(0.031,0.277,0.839)+vec3(0.287,0.711,0.917)*exp(-max(0.0,p.y)*5.9);
    return mix(c,clear,max(smoothstep(0.509,0.577,p.y),smoothstep(2.13,3.49,abs(p.x))));
}

float sailBankDensity(vec2 hz, float qy, float t) {
    vec2 drift = vec2(0.031 * cos(t), 0.025 * sin(t));
    // Continuous trade-wind horizon bank plus four sculpted Pacific cumulus towers around E/SE/SW/W.
    float baseTop = 0.088 + 0.024 * cos(hz.x * 3.71 + hz.y * 2.83) + 0.018 * sin(hz.x * 6.41 - hz.y * 5.13);
    float tE  = 0.195 * exp(-sq(length(hz - normalize(vec2( 0.94, -0.34))) * 3.35));
    float tSE = 0.245 * exp(-sq(length(hz - normalize(vec2( 0.42, -0.91))) * 3.10));
    float tSW = 0.265 * exp(-sq(length(hz - normalize(vec2(-0.56, -0.83))) * 2.95));
    float tW  = 0.185 * exp(-sq(length(hz - normalize(vec2(-0.96,  0.28))) * 3.55));
    float tower = max(max(tE, tSE), max(tSW, tW));
    float crestH = baseTop + tower;
    vec4 wA = weather(vec2(hz.x * 168.0 + hz.y * 94.0, qy * 292.0 + hz.y * 58.0) + drift * 155.0);
    vec4 wB = weather(vec2(-hz.y * 214.0 + hz.x * 78.0, qy * 418.0 - hz.x * 46.0) - drift * 110.0);
    float billow = 0.068 * (wA.z - 0.46) + 0.036 * (wB.w - 0.48) + 0.022 * (wA.w - 0.5);
    float body = (crestH + billow * (0.55 + 2.2 * tower)) - qy;
    float baseCut = smoothstep(0.006, 0.058, qy);
    return smoothstep(-0.012, 0.062, body) * baseCut;
}

vec3 sailSky(vec3 d, float t) {
    vec3 dir = normalize(d);
    float viewW = sat(sailView());
    if (viewW <= 0.0 && dir.z > 0.0001) {
        return sky(dir.xy / dir.z, t);
    }

    float el = max(dir.y, 0.0);
    vec3 sun = normalize(vec3(0.831, 0.371, 0.491));
    float sunCos = sat(dot(dir, sun));
    vec3 dome = mix(vec3(0.491, 1.671, 2.997), vec3(0.011, 0.291, 0.797), 1.0 - exp(-6.11 * el));

    // Pinch-free curved planetary cloud shell coordinates (isotropic at zenith, bounded at horizon).
    float tCloud = sqrt(196.0 * el * el + 29.0) - 14.0 * el;
    vec2 shellUV = dir.xz * tCloud;
    vec2 drift = vec2(0.052 * cos(t), 0.039 * sin(t));

    // Soft horizon mist wisps matching cloud.glsl's horizon glow.
    float horizon = 1.0 - smoothstep(0.0, 0.193, el);
    vec4 wHoriz = weather(shellUV * 74.0 + drift * 220.0);
    dome += vec3(0.317, 0.351, 0.493) * horizon * smoothstep(0.41, 0.713, wHoriz.z + 0.251 * wHoriz.w);

    // High windswept trade-wind cirrus across the zenith and upper sky.
    vec2 ciUV = turn(shellUV, 0.52) * vec2(0.44, 1.48) + drift * 0.75;
    vec4 wCirrus = weather(ciUV * 88.0 + vec2(17.3, -29.1));
    float cirrusMask = smoothstep(0.51, 0.84, wCirrus.z + 0.28 * (wCirrus.w - 0.5)) * smoothstep(0.11, 0.42, el);
    vec3 cirrusCol = vec3(1.58, 1.88, 2.32) * (0.56 + 0.54 * daylight);
    dome = mix(dome, cirrusCol, cirrusMask * 0.34);

    // Scattered overhead trade-wind cumulus puffs on the curved shell (zero pole pinch).
    vec2 puffUV = shellUV * 0.68 + drift;
    float pField = fbm(puffUV * 0.82 + vec2(2.31, -1.73));
    float pSunField = fbm((puffUV + sun.xz * 0.085) * 0.82 + vec2(2.31, -1.73));
    vec4 wPuff = weather(shellUV * 126.0 + drift * 195.0);
    float puffRaw = pField + 0.22 * (wPuff.z - 0.5) + 0.11 * (wPuff.w - 0.5);
    float puffAlpha = smoothstep(0.51, 0.82, puffRaw) * smoothstep(0.07, 0.29, el);
    if (puffAlpha > 0.001) {
        float sunLit = sat(0.52 + 2.4 * (pField - pSunField) + 0.32 * sunCos);
        vec3 pShade = mix(vec3(0.42, 0.63, 0.98), vec3(1.06, 1.38, 1.78), 0.35 + 0.65 * el);
        vec3 pLit = vec3(2.92, 2.46, 1.96) * (0.42 + 0.74 * daylight);
        vec3 pCol = mix(pShade, pLit, sunLit);
        pCol += vec3(0.85, 0.64, 0.38) * pow(sunCos, 5.0) * (1.0 - smoothstep(0.45, 0.92, puffAlpha));
        dome = mix(dome, pCol, puffAlpha * 0.72);
    }

    // 360-degree sculpted horizon cumulus cloud banks (unit-circle hz: zero atan seam).
    float yScale = 1.421 - 0.531 * cloudsHigh;
    float qy = el * yScale;
    float bankAlpha = 0.0;
    if (qy < 0.48) {
        vec2 hz = normalize(dir.xz + vec2(0.00001, 0.0));
        float dens = sailBankDensity(hz, qy, t);
        if (dens > 0.001) {
            vec2 sunStepH = normalize(hz + sun.xz * 0.055);
            float densSun = sailBankDensity(sunStepH, qy + sun.y * 0.055, t);
            float thick = sat(densSun * 0.85 + 0.15 * dens);
            float through = exp(-2.35 * thick);
            vec4 micro = weather(vec2(hz.x * 380.0 - hz.y * 190.0, qy * 610.0) + drift * 240.0);
            float bounce = sat(0.28 + 0.52 * (micro.z - 0.35) + 0.82 * (el - 0.05) + 0.35 * sunCos);
            vec3 shade = mix(vec3(0.323, 0.493, 0.771), vec3(1.07, 1.417, 1.817), bounce);
            vec3 lit = shade * (0.46 + 0.42 * el) + vec3(3.17, 2.41, 1.711) * through * (0.74 + 0.42 * micro.w) * (0.273 + 0.839 * daylight + 0.52 * bounce);
            float haze = 1.0 - smoothstep(0.047, 0.157, el);
            lit = mix(lit, vec3(0.839, 1.419, 2.517), 0.69 * haze);
            lit += vec3(1.12, 0.78, 0.38) * smoothstep(0.14, 0.38, qy) * through * sat(0.45 + 0.55 * sunCos);
            bankAlpha = dens;
            dome = mix(dome, lit, bankAlpha);
        }
    }

    // Subtle tropical solar aureole aligned with cloud.glsl's sun vector.
    float aboveH = smoothstep(-0.02, 0.14, dir.y);
    float cloudCover = sat(max(bankAlpha, puffAlpha * 0.72));
    vec3 solar = vec3(0.24, 0.28, 0.25) * pow(sunCos, 6.0)
               + vec3(0.95, 0.82, 0.61) * pow(sunCos, 42.0)
               + vec3(2.20, 1.92, 1.48) * pow(sunCos, 240.0);
    dome += solar * aboveH * (0.58 + 0.52 * daylight) * (1.0 - 0.65 * cloudCover);

    // Blend smoothly into the authored forward skyTex hero cumulus tower without dark-clear cliffs.
    vec3 full360 = dome;
    if (dir.z > 0.22) {
        vec2 p = dir.xy / dir.z;
        float wing = max(0.0, abs(p.x) - 0.811);
        float offset = wing - wing / (1.0 + 2.861 * wing);
        vec2 domain = p + vec2(1.125 - polarity(p.x) * offset, 0.0);
        vec2 q = clamp(domain * 384.0 - vec2(0.5), vec2(0.0), vec2(862.997, 222.997));
        ivec2 b = ivec2(q);
        vec2 uv = fract(q);
        vec3 x = mix(texelFetch(skyTex, b, 0).xyz, texelFetch(skyTex, b + ivec2(1, 0), 0).xyz, uv.x);
        vec3 y = mix(texelFetch(skyTex, b + ivec2(0, 1), 0).xyz, texelFetch(skyTex, b + ivec2(1), 0).xyz, uv.x);
        vec3 cTex = mix(x, y, uv.y);
        float fine = weather(p * 1191.0 + vec2(17.1 * sin(t), 13.1 * cos(t))).w;
        cTex *= 1.0 + 0.231 * (fine - 0.5) * smoothstep(0.111, 0.819, cTex.x);
        float coneX = 1.0 - smoothstep(0.82, 1.48, abs(p.x));
        float coneY = 1.0 - smoothstep(0.40, 0.53, p.y);
        float coneZ = smoothstep(0.35, 0.58, dir.z);
        float fwdW = coneX * coneY * coneZ;
        full360 = mix(dome, cTex, fwdW);
    }

    if (dir.z > 0.0001 && viewW < 1.0) {
        return mix(sky(dir.xy / dir.z, t), full360, viewW);
    }
    return full360;
}

// Segment the curved trunk along its growth axis. Closest approach is
// measured on the ray, so the end and back views share the same bark.
vec4 palmWood(vec3 eye, vec3 d, vec4 prior, vec3 base, float height, float lean) {
    vec4 hit = prior;
    vec3 a = base-eye;
    for (int j = 1; j<=7; j++) {
        float u = float(j)/7.0;
        vec3 b = base-eye+vec3(lean*u*(1.673-0.673*u),height*u,0.0);
        vec3 v = b-a;
        vec3 proj = v-d*dot(v,d);
        float f = sat(-dot(a,proj)/max(0.0000001,dot(proj,proj)));
        vec3 center = a+v*f;
        float t = dot(center,d);
        float g = (float(j)-1.0+f)/7.0;
        float width = height*(0.029-0.016*g+0.011*bell(g*17.1));
        vec3 side = d*t-center;
        float h = width*width-dot(side,side);
        if (h>0.0 && t>0.0 && t-width<hit.a) {
            float stepD = sqrt(h);
            float depth = t-stepD;
            if (depth>0.0 && depth<hit.a) {
                vec3 n = (side-stepD*d)/width;
                float x = n.x-0.221*n.z;
                float bark = (eye.y+d.y*depth-base.y)*6.71+0.19*x+0.17*sq(x);
                float lip = bell((fract(bark)-0.17)*9.317);
                float rings = 0.391+0.931*fract(bark)+0.173*noise2(vec2(47.1*x,bark));
                vec3 trunk = mix(vec3(0.079,0.047,0.029),vec3(2.031,1.371,0.761),sq(sat(0.391+0.67*x)));
                hit = vec4(trunk*rings*(1.0-0.69*lip),depth);
            }
        }
        a = b;
    }
    return hit;
}

vec4 relief(vec2 p) {
    vec2 a = p*768.0+vec2(407.5,200.5);
    ivec2 b = ivec2(floor(a));
    if (b.x < 0 || b.y < 0 || b.x >= 767 || b.y >= 383) { return vec4(-0.1); }
    vec2 f = fract(a);
    vec4 lo = mix(texelFetch(peaksTex,b,0),texelFetch(peaksTex,b+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(peaksTex,b+ivec2(0,1),0),texelFetch(peaksTex,b+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

vec4 jungle(vec3 eye, vec2 p, vec3 c, float t, bool spatial) {
    if (spatial) {
        if (p.y>0.59 || p.x>0.71 || p.x< -1.31) { return vec4(c,500.0); }
    } else if (p.y > 0.391 || p.x > 0.33 || p.x < -0.901) { return vec4(c,500.0); }
    vec3 origin = eye*0.0021+vec3(0.161,0.0,-1.0);
    vec3 d = vec3(p,1.0);
    float z = 0.741;
    if (spatial) { z = -0.26-origin.z; }
    for (int i = 0; i < 79; i++) {
        vec3 v = origin+d*z;
        if (v.z > 0.236 || (spatial && v.y<0.0)) { break; }
        vec4 a = relief(v.xz);
        float delta = v.y-a.x;
        if (delta <= 0.0) {
            float low = z-0.009;
            for (int j = 0; j < 4; j++) {
                float mid = 0.5*(z+low);
                vec3 q = origin+d*mid;
                if (q.y < relief(q.xz).x) { z = mid; } else { low = mid; }
            }
            v = origin+d*z;
            a = relief(v.xz);
            vec2 e = vec2(0.0027,0.0);
            vec2 slope = vec2(relief(v.xz-e).x-relief(v.xz+e).x,relief(v.xz-e.yx).x-relief(v.xz+e.yx).x);
            vec3 n = normalize(vec3(slope.x,0.0063,slope.y));
            float lit = sat(dot(n,vec3(0.771,0.63,-0.069)));
            float shadow = 1.0;
            float radius = 0.0031;
            for (int j = 0; j < 8; j++) {
                float caster = relief(v.xz+radius*vec2(0.914,-0.19)).x;
                shadow = min(shadow,smoothstep(-0.166,0.29,0.741+(v.y-caster)/radius));
                radius *= 1.649;
            }
            float foliage = noise2(943.0*vec2(v.x+0.19*v.z,v.y-0.53*v.z));
            vec3 forest = mix(vec3(0.009,0.113,0.037),vec3(0.277,0.481,0.037),sat(a.z+foliage*0.661-0.48));
            vec3 rock = vec3(0.173,0.151,0.133)*(0.38+a.w);
            vec3 land = mix(forest,rock,smoothstep(0.131,0.211,v.y-0.096*n.y+0.069*(foliage-0.5)));
            land *= (0.147+2.397*lit*(0.071+0.887*shadow))*(0.57+0.651*foliage);
            land += vec3(0.017,0.093,0.181)*(0.49+1.72*(z-0.73)+0.71*a.z);
            float reliefEdge = 0.093+0.051*bell((p.x+0.161)*5.71)+0.139*(p.x+0.31);
            float moisture = weather(p*vec2(469.0,717.0)+vec2(17.37*cos(t),14.71*sin(t))).z;
            float roll = p.y-reliefEdge+0.071*(z-0.83)+0.051*(moisture-0.5);
            vec2 stream = vec2(p.x+0.029*sin(t),roll+0.007*cos(t));
            float belt = fbm(stream*vec2(17.7,64.7));
            float flank = bell((p.x+0.267)*6.13);
            float bank = 0.239+0.761*flank;
            float fog = smoothstep(0.377,0.811,belt+0.271*(moisture-0.5))*bell(roll*(29.1-11.1*flank))*smoothstep(0.69,0.91,z);
            fog *= bank*(1.0-smoothstep(-0.311,-0.071,p.x));
            return vec4(mix(land,vec3(1.36,1.913,2.171),fog),min(499.0,z*length(d)/0.0021));
        }
        z += clamp(delta*0.156,0.0037,0.0171);
    }
    return vec4(c,500.0);
}

// Each frond occupies its own tilted plane through the crown.
// Opposed ranks of individual folded leaflets droop away from the midrib.
vec4 palm(vec3 eye, vec3 d, vec4 prior, vec3 base, float height, float lean, float key, float t, bool spatial) {
    vec4 hit = prior;
    vec3 crown = base+vec3(lean,height,0.0);
    float dist = (crown.z-eye.z)/max(0.011,d.z);
    vec3 off3 = vec3(0.0);
    if (spatial) {
        vec3 rel = crown-eye;
        dist = dot(rel,d);
        off3 = d*dist-rel;
        if (dist < -2.0*height || dist>prior.w+2.0*height) { return hit; }
        float r2 = dot(off3,off3);
        if (r2>sq(1.59*height)) { return hit; }
        hit = palmWood(eye,d,hit,base,height,lean);
        if (r2>sq(height*1.071)) { return hit; }
    } else {
        if (dist>prior.w+height) { return hit; }
        vec2 delta = eye.xy+d.xy*dist-base.xy;
        float u = delta.y/height;
        if (u>0.0 && u<=1.031) {
            float bend = lean*u*(1.673-0.673*u);
            float width = height*(0.029-0.016*u+0.011*bell(u*17.1));
            float x = (delta.x-bend)/width;
            if (abs(x)<1.0) {
                float bark = delta.y*6.71+0.19*x+0.17*sq(x);
                float lip = bell((fract(bark)-0.17)*9.317);
                float rings = 0.391+0.931*fract(bark)+0.173*noise2(vec2(47.1*x,bark));
                float light = sq(sat(0.391+0.67*x));
                vec3 trunk = mix(vec3(0.079,0.047,0.029),vec3(2.031,1.371,0.761),light);
                hit = vec4(trunk*rings*(1.0-0.69*lip),dist-width*sqrt(1.0-x*x));
            }
        }
        vec2 off = delta-vec2(lean,height);
        if (dot(off,off)>sq(height*0.917)) { return hit; }
        off3 = vec3(off,0.0);
    }
    for (int j = 0; j<17; j++) {
        float k = float(j);
        float seed = hashCell(ivec2(vec2(k,key)));
        float az = k*2.39996+1.713*key+0.21*seed;
        float swing = 0.071*wind*sin(2.0*t+az+key);
        vec3 axis = vec3(cos(az+swing),0.0,sin(az+swing));
        vec3 side = vec3(-axis.z,0.0,axis.x);
        float bank = 0.51+0.69*seed;
        float lengthF = height*(0.309+0.171*seed);
        float rise = 1.341-0.097*k+0.21*seed;
        float curve = 0.911+0.211*seed+swing;
        vec3 offset = off3/lengthF;
        float s0 = dot(offset,axis);
        float ds = dot(d,axis);
        float rise0 = offset.y+dot(offset,side)/bank;
        float dr = d.y+dot(d,side)/bank;
        float aa = curve*ds*ds;
        float bb = dr+(2.0*curve*s0-rise)*ds;
        float cc = rise0+(curve*s0-rise)*s0;
        float disc = bb*bb-4.0*aa*cc;
        if (disc<0.0) { continue; }
        float root = -0.5*(bb+polarity(bb)*sqrt(disc));
        float x1 = root/max(aa,0.000001);
        float x2 = cc*polarity(root)/max(0.000001,abs(root));
        for (int choice = 0; choice<2; choice++) {
            float w = x2;
            if (choice==1) { w = x1; }
            float s = s0+w*ds;
            float depth = dist+w*lengthF;
            if (s<0.0 || s>=1.0 || depth>hit.a || depth<0.0) { continue; }
            float y = -dot(offset+d*w,side)/bank;
            if (abs(y)>0.31) { continue; }
            float signY = polarity(y);
            float arc = s-abs(y)*(0.331+0.91*s)-1.17*y*y;
            float rank = arc*(29.0+11.0*seed)+0.311*signY+0.131*sin(37.7*s+4.11*y);
            float id = hashCell(ivec2(vec2(floor(rank)+key*41.0,k+37.0*signY)));
            float sub = abs(fract(rank)-0.51);
            float width = (0.171+0.109*id)*sqrt(4.0*s*(1.0-s));
            if (y>0.0) { width *= 0.639; }
            float blade = abs(y)/max(0.00001,width);
            float fold = 0.501-0.277*sq(blade);
            float midrib = 0.013*(1.0-0.861*s);
            if ((blade>1.0 || sub>fold) && abs(y)>midrib) { continue; }
            float sun = sat(0.311+0.371*axis.x-0.191*axis.z+0.231*signY+0.317*id);
            float ribs = 0.47+0.873*bell((sub-0.171)*7.1)+0.417*bell((sub-fold)*17.3);
            float bright = sat(0.31+0.71*seed+0.31*id+0.141*signY);
            vec3 leaf = mix(vec3(0.011,0.057,0.009),vec3(0.251,0.361,0.019),bright*bright);
            leaf *= (0.237+1.97*sq(sun))*ribs*(0.37+0.63*smoothstep(0.0,0.417,s));
            leaf += vec3(1.391,0.879,0.119)*sq(sq(sun))*bell((sub-fold)*14.1);
            if (abs(y)<midrib) { leaf = vec3(1.413,0.791,0.097)*(0.317+sun); }
            hit = vec4(leaf,depth);
        }
    }
    return hit;
}
vec4 coast(vec3 eye, vec3 d, vec4 back, float t, bool spatial) {
    vec4 hit = back;
    for (int i = 0; i<13; i++) {
        float k = float(i);
        float a = hashCell(ivec2(vec2(k,5.0)));
        float b = hashCell(ivec2(vec2(k,42.0)));
        float z = 22.1+k*3.37;
        float x = -25.91-0.079*z+4.21*a;
        float height = 2.51+4.37*b-0.11*k;
        float lean = 1.33+3.97*a;
        if (i==0) { z = 15.71; x = -17.471; height = 7.691; lean = 8.071; }
        if (i==1) { z = 16.731; x = -19.13; height = 7.371; lean = 4.871; }
        if (i==2) { x = -24.71; height = 6.471; lean = 3.441; }
        float y = 0.003;
        if (spatial) {
            y = -0.18;
            if (i>=3) { height = max(height,4.19+1.31*b); }
        }
        hit = palm(eye,d,hit,vec3(x,y,z),height,lean,k,t,spatial);
    }
    return hit;
}
vec4 originalIsland(vec3 eye, vec3 d, float t) {
    if (d.z<=0.001) {
        return vec4(sky(vec2(d.x,max(0.0,d.y)/max(0.01,length(d.xz))),t),500.0);
    }
    vec2 p = d.xy/d.z;
    vec3 c = vec3(0.009,0.194,0.317);
    if (p.y > -0.004) { c = jungle(eye,p,terns(p,sky(p,t),t),t,false).rgb; }
    vec4 hit = vec4(c,500.0);
    if (p.x < -0.216 && p.y < 0.176) {
        float h = -0.081*sat(-p.x-0.329)-0.011*noise2(vec2(19.13*p.x,1.73));
        if (p.y > h && p.y < 0.047+0.236*(-p.x-0.26)) {
            float a = fbm(p*91.7);
            float depth = smoothstep(-0.819,-0.371,p.x);

            if (p.y < h+0.039*sat(-p.x-0.341)+0.001*sin(p.x*23.73)) { hit = vec4(vec3(3.741,2.311,1.09)*(0.593+1.711*a+0.261*noise2(p*397.7)),27.0); }
            else if (p.y < h+smoothstep(0.311,0.791,-p.x)*(0.093+0.051*noise2(vec2(p.x*27.61,1.0))+0.019*noise2(vec2(p.x*93.71,1.0))+0.014*noise2(vec2(p.x*281.7,2.0)))) { hit = vec4(mix(vec3(0.021,0.113,0.007),vec3(0.391,0.641,0.019),sq(sat(2.37*a+0.516*noise2(p*597.0)-0.81)))*(0.63+0.97*noise2(p*329.7)),39.0); }
            if (hit.a<45.0) {
                float bank = smoothstep(0.0,0.021,p.y-h);
                hit = vec4(hit.rgb*(0.817+0.681*bank)+vec3(0.013,0.091,0.157)*depth,hit.a);
            }
        }
    }
    if (p.x < -0.117) { hit = coast(eye,d,hit,t,false); }
    return hit;
}

// A sloping bank of wet coral sand gives way to broken scrub inland.
float cayHeight(vec2 local, vec2 radii, vec2 site) {
    vec2 p = local+site;
    vec2 q = local/radii;
    float ridge = noise2(p*0.211);
    float leaf = noise2(p*1.371);
    float edge = 1.0-length(q)+0.173*(ridge-0.5)+0.039*(leaf-0.5);
    float bush = smoothstep(0.173,0.39,edge+0.069*(leaf-0.5));
    return edge*1.17+bush*(0.41+1.97*ridge+0.69*leaf);
}

vec4 sandCay(vec3 eye, vec3 d, vec4 prior, int i, float t) {
    vec4 site = cayShape(i);
    float yaw = cayAngle(i);
    vec2 o = turn(eye.xz-site.xy,-yaw);
    vec2 v = turn(d.xz,-yaw);
    vec3 inv = reciprocal(vec3(v.x,d.y,v.y));
    vec3 center = vec3(-o.x,5.51-eye.y,-o.y)*inv;
    vec3 ext = vec3(site.z+13.7,5.81,site.w+13.7)*abs(inv);
    vec3 a = center-ext;
    vec3 b = center+ext;
    float enter = max(0.001,max(a.x,max(a.y,a.z)));
    float leave = min(prior.a,min(b.x,min(b.y,b.z)));
    if (enter>=leave) { return prior; }
    vec4 hit = prior;
    vec3 mid = vec3(-o.x,2.19-eye.y,-o.y)*inv;
    vec3 r = vec3(1.121*site.z,2.49,1.121*site.w)*abs(inv);
    a = mid-r;
    b = mid+r;
    float z = max(enter,max(a.x,max(a.y,a.z)));
    float stop = min(leave,min(b.x,min(b.y,b.z)));
    float low = z;
    for (int j = 0; j<86; j++) {
        if (z>stop) { break; }
        vec2 q = o+v*z;
        float gap = eye.y+z*d.y-cayHeight(q,site.zw,site.xy);
        if (gap<=0.0) {
            for (int k = 0; k<6; k++) {
                float m = (z+low)*0.5;
                if (eye.y+d.y*m<cayHeight(o+v*m,site.zw,site.xy)) { z = m; }
                else { low = m; }
            }
            vec3 p = eye+d*z;
            q = o+v*z;
            vec2 e = vec2(0.117,0.0);
            float sx = cayHeight(q-e,site.zw,site.xy)-cayHeight(q+e,site.zw,site.xy);
            float sz = cayHeight(q-e.yx,site.zw,site.xy)-cayHeight(q+e.yx,site.zw,site.xy);
            vec2 slope = turn(vec2(sx,sz),yaw);
            vec3 n = normalize(vec3(slope.x,0.234,slope.y));
            float light = sat(dot(n,vec3(0.771,0.63,-0.069)));
            vec2 tex = vec2(p.x-0.317*p.z,p.y+0.781*p.z);
            float grove = fbm(tex*3.91);
            float fleck = noise2(tex*23.9);
            float shade = 0.279+1.291*light;
            vec3 sand = vec3(3.741,2.311,1.09)*(0.61+0.81*grove+0.21*fleck);
            sand *= 0.413+0.587*smoothstep(0.01,0.21,p.y);
            vec3 scrub = mix(vec3(0.021,0.113,0.007),vec3(0.391,0.641,0.019),sq(sat(2.37*grove+0.516*fleck-0.81)));
            scrub *= 0.63+0.97*noise2(tex*13.77);
            float cover = smoothstep(0.32,0.53,p.y+0.291*(grove-0.5));
            vec3 c = mix(sand,scrub,cover)*shade;
            c += vec3(0.013,0.091,0.157)*smoothstep(17.0,71.0,z);
            hit = vec4(c,z);
            break;
        }
        low = z;
        z += clamp(0.53*gap,0.213,2.19);
    }
    if (i==0) { return coast(eye,d,hit,t,true); }
    for (int j = 0; j<9; j++) {
        float key = float(i*17+j);
        float seed = hashCell(ivec2(vec2(key,5.0)));
        float h = hashCell(ivec2(vec2(key,42.0)));
        float side = polarity(seed-0.5);
        vec2 local = vec2(side*(0.371+0.219*h),(float(j)-4.0)*0.174+0.127*(seed-0.5));
        vec2 base = site.xy+turn(site.zw*local,yaw);
        float height = 3.81+3.31*h;
        float lean = side*(0.771+3.71*abs(seed-0.5));
        hit = palm(eye,d,hit,vec3(base.x,-0.19,base.y),height,lean,key,t,true);
    }
    return hit;
}

vec4 island(vec3 eye, vec3 d, float t) {
    if (!rigChanged()) { return originalIsland(eye,d,t); }
    vec3 c = sailSky(d,t);
    vec4 hit = vec4(c,500.0);
    if (d.z>0.431 && d.y> -0.117) {
        vec2 p = d.xy/d.z;
        hit = jungle(eye,p,terns(p,c,t),t,true);
    }
    for (int i = 0; i<5; i++) { hit = sandCay(eye,d,hit,i,t); }
    float amount = sailView();
    if (amount<1.0) {
        vec4 old = originalIsland(eye,d,t);
        hit = mix(old,hit,amount);
    }
    return hit;
}

vec4 wave(vec2 p) {
    vec2 g = fract(p/vec2(12.0,8.0))*vec2(768.0,512.0);
    ivec2 a = ivec2(floor(g))%ivec2(768,512);
    ivec2 b = (a+ivec2(1))%ivec2(768,512);
    vec2 f = fract(g);
    vec4 u = mix(texelFetch(seaTex,a,0),texelFetch(seaTex,ivec2(b.x,a.y),0),f.x);
    vec4 v = mix(texelFetch(seaTex,ivec2(a.x,b.y),0),texelFetch(seaTex,b,0),f.x);
    return mix(u,v,f.y);
}

vec3 swell(vec2 p) { return wave(p).xyz; }

float roller(vec2 p, float t) {
    vec2 local = p-shotEye().xz;
    float s = local.x+1.113+0.31*sin(2.0*t);
    float z = local.y-1.719+0.591*s+0.037*sq(s)-0.137*cos(t);
    z -= 0.071*sin(6.93*s+3.0*t)+0.031*sin(11.73*s-5.0*t);
    if (abs(z)>1.37 || abs(s)>5.71) { return 0.0; }
    float width = 4.31+2.31*smoothstep(-0.071,0.191,z);
    float lip = bell(z*width)+0.311*bell((z-0.231)*7.73);
    return lip*bell((s-0.311)*0.689)*breakers;
}

float periodic(vec2 p, float n) {
    vec2 q = p*n/12.0;
    float x = fract(q.x/n);
    float s = smoothstep(0.29,0.71,x);
    q.x = 1.0+x*n;
    return mix(noise2(q),noise2(q-vec2(n,0.0)),s);
}

vec4 outcrop(vec2 p) {
    vec2 g = fract(p/vec2(12.0,8.0))*vec2(864.0,576.0);
    ivec2 a = ivec2(floor(g))%ivec2(864,576);
    ivec2 b = (a+ivec2(1))%ivec2(864,576);
    vec2 f = fract(g);
    vec4 u = mix(texelFetch(coralTex,a,0),texelFetch(coralTex,ivec2(b.x,a.y),0),f.x);
    vec4 v = mix(texelFetch(coralTex,ivec2(a.x,b.y),0),texelFetch(coralTex,b,0),f.x);
    return mix(u,v,f.y);
}

float bed(vec2 p) {
    vec2 g = fract(p/vec2(12.0,8.0))*vec2(864.0,576.0);
    vec4 h = texelFetch(shelfTex,ivec2(g)%ivec2(864,576),0);
    vec2 f = fract(g);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

vec2 lace(vec2 p) {
    vec2 g = fract(p/vec2(12.0,8.0))*vec2(768.0,512.0);
    ivec2 a = ivec2(floor(g))%ivec2(768,512);
    ivec2 b = (a+ivec2(1))%ivec2(768,512);
    vec2 f = fract(g);
    vec2 u = mix(texelFetch(lightTex,a,0),texelFetch(lightTex,ivec2(b.x,a.y),0),f.x).xy;
    vec2 v = mix(texelFetch(lightTex,ivec2(a.x,b.y),0),texelFetch(lightTex,b,0),f.x).xy;
    return mix(u,v,f.y);
}

vec3 shallows(vec3 start, vec3 bent, float t) {
    vec3 d = bent / (-min(-0.30, bent.y));
    float z = start.y + 0.271;
    vec3 p = start;
    for (int k = 0; k < 17; k++) {
        p = start + z * d;
        float gap = p.y - bed(p.xz);
        if (gap < 0.002) { break; }
        z += clamp(gap * 0.501, 0.003, 0.094);
    }
    vec4 reef = outcrop(p.xz);
    float e = 0.014;
    vec3 n = normalize(vec3(
        reef.x - bed(p.xz + vec2(e, 0.0)),
        e,
        reef.x - bed(p.xz + vec2(0.0, e))
    ));
    float sun = sat(dot(n, vec3(0.62, 0.74, 0.25)));
    float shade = smoothstep(-0.14, 0.04, p.y - bed(p.xz + vec2(0.09, 0.03)));
    float grain = periodic(p.xz, 473.0);
    float polyp = periodic(p.xz + vec2(0.05 * grain), 211.0);

    // Bright tropical sunlit turquoise-aqua coral sand
    vec3 sand = vec3(0.017, 0.651, 0.517) * (0.64 + 0.38 * reef.z + 0.22 * grain);

    // Sculpted brain/staghorn coral heads: deep emerald-teal, warm golden-ochre & subtle mauve-coral tips
    vec3 coralEmerald = vec3(0.037, 0.253, 0.109);
    vec3 coralGold = vec3(1.63, 0.991, 0.191);
    vec3 coralMauve = vec3(1.271, 0.417, 0.831);
    vec3 coral = mix(coralEmerald, coralGold, smoothstep(0.46, 0.80, reef.w));
    coral = mix(coral, coralMauve, smoothstep(0.64, 0.821, reef.w+0.17*(polyp-0.5))*0.91);
    coral *= sq(0.42 + 0.72 * reef.z + 0.42 * polyp);

    // Vivid double-layer dancing sunlight caustic filigree across sand and coral tops
    vec2 lens = lace(p.xz+vec2(0.311,0.077)*p.y);
    float density = mix(lens.x,lens.y,smoothstep(0.49,1.07,-p.y));
    float web = pow(max(0.0,density-0.79),1.481);
    vec2 flow = p.xz+vec2(0.037*sin(t),0.033*cos(t));
    float net = periodic(flow*vec2(1.0,1.311)+vec2(0.017*reef.z),41.0);
    web += 1.037*bell((net-0.511)*17.3)*smoothstep(0.491,1.391,density);
    float cap = smoothstep(0.151,0.511,reef.y);
    float rim = smoothstep(0.311,0.821,reef.z)*bell((polyp-0.719)*5.1);
    coral += vec3(1.741,0.931,0.147)*rim*cap*(0.47+0.531*reef.w);
    vec3 caustCol = vec3(1.931,1.371,0.451)*web*(0.17+0.83*sun);

    vec3 base = mix(sand, coral, smoothstep(0.045, 0.38, reef.y));
    vec3 lit = base*(0.371+shade*sun*(1.147+caustics*2.93*caustCol));
    lit += vec3(1.471,1.231,0.239)*web*shade*sun*caustics;
    // Subtle sunlit aquamarine water absorption glow
    return lit + vec3(0.007, 0.079, 0.093);
}

float wake(vec3 p, float t, float g) {
    float s = 0.0;
    for (int i = 0; i < 2; i++) {
        vec4 b = vessel(i,t);
        vec2 k = turn(p.xz-b.xz,-b.w);
        for (int j = 0; j < 2; j++) {
            vec2 q = k;
            float w = 0.41;
            float l = 3.431;
            if (j == 1) { q += vec2(1.319,2.107); w = 0.19; l = 1.89; }
            float d = l-q.x;
            float ridge = abs(q.y)-w*sat(d*1.07)-0.289*d;
            float f = 0.941*bell((ridge+g*0.13)/(0.106+0.109*abs(d)))*exp(-abs(d)*0.107);
            f += 1.61*bell(q.y*1.417)*bell((d-0.64)*1.161);
            f += 0.81*bell(abs(q.y)*1.233)*bell((d-2.0*l)*0.327);
            s = max(s,f*smoothstep(-0.39,0.241,d));
        }
    }
    return s;
}

vec3 lagoon(vec3 eye, vec3 ray, float dist, float t) {
    float away = sailView();
    vec3 p = eye + ray * dist;
    // Offshore the coarse wave energy and water clarity vary across
    // deep channels and submerged shelves. Offset the finer caustic
    // and coral pattern in world space, leaving physical crests in place.
    float openSea = away*max(smoothstep(5.1,17.1,dist),smoothstep(7.1,21.7,length(p.xz)));
    float bank = 0.5;
    vec2 current = vec2(0.0);
    if (away>0.0) {
        vec2 basin = vec2(dot(p.xz,vec2(0.053,0.031)),dot(p.xz,vec2(-0.037,0.069)));
        current = vec2(noise2(basin+vec2(4.71,2.3)),noise2(basin.yx*1.49-vec2(2.17,7.13)))-vec2(0.5);
        bank = smoothstep(0.19,0.89,noise2(basin*1.31+current*0.91)+0.297*current.y);
    }
    vec2 q = p.xz + vec2(t * 1.909859317, 0.0);
    vec3 h = swell(q);
    vec2 slope = 0.419 * h.yz + 0.093 * swell(q * 3.0).yz;
    if (openSea>0.0) {
        vec2 ripple = vec2(0.819*p.x+0.571*p.z,0.819*p.z-0.571*p.x);
        vec3 crossSea = swell(ripple*1.373+current*2.19+vec2(t*1.909859317,0.0));
        vec2 crossSlope = vec2(0.819*crossSea.y-0.571*crossSea.z,0.571*crossSea.y+0.819*crossSea.z);
        slope = mix(slope,0.242*slope+0.36*crossSlope,openSea);
        h.x = mix(h.x,0.17*h.x+0.43*crossSea.x+0.079*(bank-0.5),openSea);
    }
    float channel = roller(p.xz, t);
    if (channel > 0.0001) {
        vec2 e = vec2(0.009, 0.0);
        slope += 29.7 * (vec2(roller(p.xz + e, t), roller(p.xz + e.yx, t)) - vec2(channel));
    }
    vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
    vec3 r = reflect(ray, n);

    vec3 deepWater = vec3(0.017, 0.597, 0.691);
    float reach = mix(dist,length(vec3(p.x-eye.x,0.39*(p.y-eye.y),p.z-eye.z)),openSea);
    if (openSea>0.0) {
        vec3 shoal = mix(vec3(0.013,0.269,0.487),vec3(0.033,0.891,0.723),bank);
        deepWater = mix(deepWater,shoal,openSea);
    }
    vec3 col = deepWater;
    if (reach < 18.5) {
        vec3 bent = refract(ray, n, 0.751);
        vec2 shelf = q+3.71*current*away*smoothstep(3.1,11.1,length(p.xz));
        vec3 reef = shallows(vec3(shelf.x, p.y, shelf.y), bent, t);
        float clarity = mix(1.0,0.111+0.771*bank,openSea);
        float blend = smoothstep(3.4,18.5,reach);
        col = mix(reef,deepWater,blend+(1.0-blend)*(1.0-clarity));
    }

    float fres = 0.038 + 0.68 * pow(1.0 - sat(-dot(n, ray)), 4.0);
    vec3 skyRefl = mix(vec3(0.08, 0.36, 0.82), vec3(0.717, 1.131, 1.573), sat(0.55 - r.y + 0.48 * r.x));
    if (away>0.0) {
        vec3 skyDir = normalize(vec3(r.x,max(0.011,abs(r.y)),r.z));
        vec3 reflectedSky = min(sailSky(skyDir,t),vec3(3.47));
        skyRefl = mix(skyRefl,reflectedSky,away*(0.29+0.147*openSea));
    }
    vec3 reflectance = skyRefl;

    // A lower frequency normal preserves the reflected sail across capillary waves.
    bool frontSail = r.y>0.0 && r.z>0.12;
    float reflectionRange = 13.5+away*17.5;
    if (dist < reflectionRange && (frontSail || away>0.0)) {
        vec3 smoothN = normalize(vec3(-slope.x * 0.48, 1.0, -slope.y * 0.48));
        vec3 smoothR = reflect(ray, smoothN);
        vec4 reflection = vec4(skyRefl, 200.0);
        if (frontSail || smoothR.y>0.0) {
            reflection = reflectedBoat(p,smoothR,reflection,t);
        }
        if (reflection.a > 0.0 && reflection.a < 199.0) {
            float refFade = 1.0-smoothstep(4.0,reflectionRange,dist);
            float original = 0.0;
            if (frontSail) { original = 1.0; }
            refFade *= mix(original,smoothstep(0.0,0.037,smoothR.y),away);
            reflectance = mix(skyRefl, reflection.rgb * vec3(1.32,0.72,0.28), 0.673 * refFade);
            fres = mix(fres, 0.643 + 0.239 * fres, refFade);
        }
    }

    vec4 b = vessel(0, t);
    vec2 shadow = turn(p.xz - b.xz, -b.w);
    col *= 1.0 - 0.48 * bell((shadow.x + 0.75) * 0.40) * bell((shadow.y + 0.52) * 1.08);
    col = mix(col, reflectance, fres);
    col += vec3(0.011,0.091,0.093)*bell((dist-10.31)*0.181);

    // Translucent emerald-aquamarine sunlight scattering inside curling foreground breaker crest
    col *= vec3(0.711,0.831,0.879)*(0.719+0.431*smoothstep(-0.103,0.071,h.x));
    col += vec3(0.009, 0.293, 0.237) * channel * (0.45 + 0.55 * sat(-dot(n, ray))) * daylight;

    float m = periodic(q, 61.0);
    float g = periodic(q + vec2(0.117 * h.x), 183.0);
    float w = wake(p, t, m);
    vec4 churn = weather((q+vec2(0.0131*m,0.071*h.x))*vec2(512.0*14.0/12.0,1671.0));
    float tissue = abs(g+0.14*m-0.571+0.167*(churn.z-0.5));
    float crestFoam = smoothstep(0.54, 0.68, 0.40 * w + 0.24 * m + 0.30 * g + 1.08 * h.x + (0.14 + 0.61 * channel) * bell(tissue * 24.0) + 0.233 * channel+channel*(0.819*(churn.z-0.43)+0.711*(churn.w-0.43)));
    col = mix(col, vec3(2.95, 3.18, 3.28) * (0.54 + 0.62 * g), sat(spray*crestFoam*(0.079+1.113*churn.w+0.271*g)));

    float glint = pow(sat(dot(r, normalize(vec3(0.71, 0.294, 0.71)))), 360.0);
    col += vec3(3.7, 3.3, 3.1) * glint;
    col += vec3(0.17, 0.83, 0.81) * sat(w) * sq(m) * spray;
    vec3 horizon = vec3(0.018,0.165,0.42);
    if (openSea>0.0) {
        float haze = smoothstep(62.0,149.0,dist);
        horizon = mix(horizon,vec3(0.093,0.377,0.597),haze*openSea);
    }
    return mix(col,horizon,smoothstep(20.0,74.0,reach));
}

vec3 spindrift(vec3 eye, vec3 ray, vec4 hit, float t) {
    vec3 glow = vec3(0.0);
    if (abs(ray.z)<0.00001 || ray.y>0.1 || ray.y< -0.44) { return glow; }
    vec4 b = vessel(0,t);
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        vec2 source = vec2(3.071,-0.391);
        if (i == 1) { source = vec2(-3.27,-0.143); }
        if (i == 2) { source = vec2(-2.921,-2.107); }
        vec2 base = b.xz+turn(source,b.w);
        float nearT = (base.y-eye.z)/ray.z;
        vec2 proj = eye.xy+nearT*ray.xy;
        if (abs(proj.x-base.x+0.397) > 2.13 || proj.y > 1.034 || proj.y < -0.311) { continue; }
        for (int k = 0; k < 4; k++) {
            float m = float(k);
            float z = base.y-0.076-0.177*m;
            float depth = (z-eye.z)/ray.z;
            if (depth<=0.0 || depth > hit.a+0.014) { continue; }
            vec2 p = eye.xy+ray.xy*depth-vec2(base.x,0.0);
            float x = p.x+0.124+0.133*m;
            float s = 0.131+0.117*sin(4.0*t+f+2.31*x)+0.067*m;
            float crest = s*bell((x-0.137)*1.416);
            vec2 q = vec2(x,p.y-crest);
            float weight = bell(q.y*6.711)*bell(x*1.371)*smoothstep(-0.079,0.069,p.y);
            vec2 uv = q*vec2(38.0,47.0)+vec2(43.0*f+72.0*m+3.31*sin(3.0*t+m),11.27*m-1.91*cos(t*4.0+f));
            uv += vec2(noise2(q*6.913),noise2(7.17*q))*1.71;
            vec2 cell = floor(uv);
            float a = hashCell(ivec2(cell));
            vec2 delta = fract(uv)-vec2(0.5)-(vec2(a,hashCell(ivec2(cell+vec2(4.0))))-vec2(0.5))*0.841;
            float flicker = 0.201+0.811*sin(t*5.0+a*31.3+f);
            float gleam = exp(-dot(delta,delta)*(10.31+29.0*a))*sat(flicker);
            float mist = noise2(uv*0.127+vec2(0.137*m));
            float jet = smoothstep(0.391,0.871,mist+0.171*a-0.791*p.y);
            glow += vec3(1.071,1.531,1.711)*weight*(jet+0.117*mist);
            glow += vec3(8.39,9.71,11.136)*gleam*weight;
        }
    }
    return glow;
}

// Follow a rising sheet of spray just ahead of the moving lip.
// Project each layer against the water depth before adding defocused glints.
vec3 droplets(vec3 eye, vec3 ray, float depth, float t) {
    vec2 offset = eye.xz-shotEye().xz;
    float angle = ray.z+0.591*ray.x;
    if (abs(angle)<0.107 || (sailView()==0.0 && (angle<0.107 || ray.y> -0.031 || ray.x>0.311))) { return vec3(0.0); }
    float base = 1.113+0.31*sin(2.0*t);
    float z = (1.719-0.591*base+0.137*cos(t)-offset.y-0.591*offset.x)/angle;
    if (z<0.37 || z>5.51+length(offset)) { return vec3(0.0); }
    float s = z*ray.x+base+offset.x;
    z += (-0.037*s*s+0.071*sin(6.93*s+3.0*t)+0.031*sin(11.73*s-5.0*t))/angle;
    vec3 foot = eye+z*ray;
    float along = exp(-sq((s-0.311)*0.841));
    float sea = swell(foot.xz+vec2(t*1.909859317,0.0)).x;
    float level = sea+0.277*along*breakers;
    if (abs(foot.y-level)>0.461 || z>depth+0.617) { return vec3(0.0); }
    vec3 light = vec3(0.0);
    for (int j = 0; j<5; j++) {
        float k = float(j);
        float dist = z-0.031-0.047*k;
        float fade = smoothstep(0.0,0.071,depth-dist);
        vec3 p = eye+dist*ray;
        float x = p.x-shotEye().x;
        float y = p.y-level;
        float lift = 0.063+0.071*sin(17.71*x+t*5.0+k);
        float density = bell((y-lift)*14.71)*along;
        vec2 uv = vec2(x,y)*vec2(43.1+5.17*k,39.13+4.37*k)+vec2(13.11*k+1.39*sin(t*3.0+k),k*19.11);
        uv += vec2(0.83*noise2(uv*0.231),1.17*noise2(uv*0.173));
        float bounce = 0.5+0.5*sin(5.0*t+hashCell(ivec2(vec2(floor(uv.x),k)))*43.41);
        uv.y -= 7.11*bounce;
        vec2 cell = floor(uv);
        float a = hashCell(ivec2(cell));
        float b = hashCell(ivec2(cell+vec2(51.0)));
        vec2 delta = fract(uv)-vec2(0.5)-0.711*(vec2(a,b)-vec2(0.5));
        float radius = 0.031+0.061*b+0.297*focus*sq(sq(a));
        float q = dot(delta,delta)/sq(radius);
        float disk = 0.911*exp(-q)+0.261*bell((q-1.0)*2.091);
        float glow = disk*(0.131+sq(sq(a))*3.41)*(0.29+1.31*bounce);
        light += vec3(3.73,4.31,4.79)*fade*density*glow;
    }
    return light*breakers*smoothstep(0.107,0.371,abs(angle));
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float t = tau();
    float z = seaDepth(uv);
    vec4 boat = texelFetch(boatTex,ivec2(uv*vec2(textureSize(boatTex,0))),0);
    vec4 hit = vec4(0.0,0.0,0.0,z);
    if (rigChanged() || (ray.y > -0.091 && (boat.a<=0.0 || boat.a>=10.31))) {
        vec4 shore = island(eye,ray,t);
        if (shore.a < hit.a && (shore.a < 500.0 || ray.y>= -0.0013 || !rigChanged())) { hit = shore; }
    }
    if (boat.a>0.0 && (hit.a==z || boat.a<hit.a)) { hit = boat; }
    else if (hit.a == z) { hit = vec4(lagoon(eye,ray,z,t),z); }
    return vec4(hit.rgb+spray*(spindrift(eye,ray,hit,t)+droplets(eye,ray,hit.a,t)),hit.a);
}

void main() { fragColor = draw(v_texCoord); }
