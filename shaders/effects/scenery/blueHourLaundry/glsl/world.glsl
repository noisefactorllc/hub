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
uniform float lamps;
uniform float wetness;
uniform float twilight;
uniform float focus;
uniform float motes;
uniform highp sampler2D loomTex;
uniform highp sampler2D extentTex;
uniform highp sampler2D binsTex;
uniform highp sampler2D shootTex;
uniform highp sampler2D sprigTex;
uniform highp sampler2D coverTex;
uniform highp sampler2D plasterTex;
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

vec3 rigFrame(vec3 p) {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3(1.0/rigFov(),1.0/rigFov(),-1.0);
}

vec3 authoredEye() {
    float t = 6.28318531*fract(time);
    return vec3(0.16*(travel-0.5)+0.071*sin(2.0*t),1.46+0.33*(altitude-0.5)+0.038*sin(3.0*t),0.681*(approach-0.5)-0.521);
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),3.2);
}
vec3 viewRay(vec2 uv) {
    float t = 6.28318531*fract(time);
    vec2 plane = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.29);
    float focal = 0.892;
    if (rigChanged()) { focal /= rigFov(); }
    plane = turn(plane,0.016*cos(2.0*t));
    vec2 yz = turn(vec2(plane.y,focal),0.032-0.034*(altitude-0.5));
    vec2 xz = turn(vec2(plane.x,yz.y),-0.047+0.061*(travel-0.5)-0.043*sin(t));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float delta(float p) { return abs(fract(p+0.5)-0.5); }
vec3 honey() { return vec3(1.87,0.66,0.12)*(0.35+lamps); }
vec3 primary() { return vec3(-0.876,2.321,2.825); }
float gradeAt(float z) { return -0.141*floor(max(0.0,z-2.83)/0.589); }
vec3 castLight(vec3 p) {
    vec3 d = primary()-p;
    float fall = 0.409/(0.086+dot(d,d));
    float z = clamp(floor((p.z-2.01)/3.39+0.5),1.0,6.0)*3.39+2.01;
    vec3 q = vec3(-1.01,gradeAt(z)+1.96,z)-p;
    return honey()*(fall+0.38/(0.041+dot(q,q)));
}
vec4 box(vec3 eye, vec3 rd, vec3 center, vec3 size) {
    vec3 inv = mix(vec3(-1.0),vec3(1.0),step(vec3(0.0),rd))/max(abs(rd),vec3(0.000001));
    vec3 m = (center-eye)*inv;
    vec3 h = size*abs(inv);
    vec3 a = m-h;
    vec3 b = m+h;
    float d = max(a.x,max(a.y,a.z));
    if (d < 0.001 || d > min(b.x,min(b.y,b.z))) { return vec4(0.0,0.0,0.0,180.0); }
    vec3 n = -sign(rd)*step(vec3(d),a);
    return vec4(n,d);
}
vec3 line(vec3 eye, vec3 rd, vec3 a, vec3 b) {
    vec3 axis = b-a;
    vec3 p = a-eye;
    vec3 d = axis-rd*dot(rd,axis);
    float u = sat(-dot(p,d)/max(0.00000001,dot(d,d)));
    vec3 q = p+axis*u;
    float t = dot(q,rd);
    return vec3(length(q-rd*t),u,t);
}
vec4 orb(vec3 eye, vec3 rd, vec3 center, vec3 r) {
    vec3 p = (eye-center)/r;
    vec3 d = rd/r;
    float l = dot(d,d);
    float h = -dot(p,d)/l;
    vec3 v = p+h*d;
    float det = (1.0-dot(v,v))/l;
    if (det <= 0.0 || h <= 0.0) { return vec4(0.0,0.0,0.0,180.0); }
    float f = sqrt(det);
    return vec4(normalize((v-d*f)/r),h-f);
}

// Keep the original shot and its small camera moves on the same chart.
// The other chart wraps the bay continuously across the rear meridian.
float bayAmount() {
    if (!rigChanged()) { return 0.0; }
    float angle = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    return smoothstep(0.0,0.24,max(angle,rigFov()-1.0));
}

vec4 bayHorizon(vec3 rd, float amount) {
    float radius = length(rd.xz);
    float facing = rd.z/max(0.00001,radius);
    float wrap = amount*(1.0-smoothstep(0.39,0.86,facing));
    float slope = rd.x/max(0.07,rd.z);
    float height = rd.y/max(0.07,mix(rd.z,radius,wrap));
    float bearing = 0.0;
    if (wrap>0.0 && radius>0.00001) { bearing = 8.13+atan(rd.x,-rd.z); }
    return vec4(slope,height,bearing,wrap);
}

float cirrusAt(vec2 u) {
    return smoothstep(0.46,0.68,fbm(u+vec2(0.47*fbm(u*3.41))));
}

vec3 sky(vec3 rd, float t, vec4 horizon, float amount) {
    float h = horizon.y;
    float phase = 0.041*twilight;
    vec3 amber = vec3(1.39,0.514,0.247);
    float east = mix(horizon.x,rd.x/max(length(rd.xz),0.00001),horizon.w);
    vec3 shore = mix(vec3(0.973,0.253,0.336),amber,sat(0.31+0.54*east));
    vec3 violet = mix(vec3(0.414,0.256,0.54),vec3(0.201,0.321,0.972),smoothstep(0.039,0.39,h));
    vec3 col = mix(shore,violet,smoothstep(0.0,0.29+phase,h));
    col = mix(col,vec3(0.083,0.183,0.584),smoothstep(0.22,0.62,h));
    vec2 breeze = vec2(sin(t)*0.21,cos(t)*0.076);
    float overhead = amount*smoothstep(0.36,0.74,rd.y);
    float cover = 0.0;
    if (overhead<1.0) {
        float cirrus = 0.0;
        if (horizon.w<1.0) { cirrus = cirrusAt(vec2(horizon.x*4.8,h*69.0)+breeze); }
        if (horizon.w>0.0) {
            float distant = cirrusAt(vec2(horizon.z*4.8,h*69.0)+breeze);
            cirrus = mix(cirrus,distant,horizon.w);
        }
        cover = cirrus*0.49*exp(-8.16*abs(h-0.069));
    }
    if (overhead>0.0) {
        // Across the zenith use a tangent plane, where longitude is singular.
        vec2 high = rd.xz*(12.0/(1.0+rd.y));
        cover = mix(cover,0.104*cirrusAt(high+breeze),overhead);
    }
    col = mix(col,vec3(0.126,0.074,0.209),cover);
    if (rd.z>0.0) {
        vec2 v = rd.xy/max(0.07,rd.z);
        float d = length(v-vec2(0.498,0.407));
        float e = length(v-vec2(0.494,0.409));
        col += vec3(1.91,1.81,1.39)*(1.0-smoothstep(0.0121,0.0147,d))*smoothstep(0.011,0.014,e);
        col += vec3(0.47,0.36,0.21)*0.11*exp(-21.0*d);
    }
    return col*(0.82+0.69*twilight);
}

// Interpolate the island silhouette before testing visibility. This keeps
// one horizon and one line of lights throughout the overlap.
vec3 islandProfile(float bearing, float h, float k, float moved) {
    float u = bearing*9.61+124.1*k;
    float edge = 0.013+0.041*(fbm(vec2(u,11.0))-0.38)+0.008*(fbm(vec2(7.0*u,61.0))-0.47)+0.016*sin(0.71*u);
    edge -= 0.021*k;
    float lampsAlong = hashCell(ivec2(vec2(floor(u*34.0),k)));
    // The nearest lights in the original shot are already in the fog.
    // In the open bay put that row above the waterline on the island.
    float row = h+0.014*k+0.006*lampsAlong;
    float raised = row-0.010*step(1.5,k);
    float light = mix(1.0-step(0.0014,abs(row)),1.0-step(0.0014,abs(raised)),moved);
    if (lampsAlong<=0.84) { lampsAlong = 0.0; }
    lampsAlong *= light;
    return vec3(edge,noise2(vec2(u*4.1,h*197.0)),lampsAlong);
}

vec4 coast(vec3 eye, vec3 rd, float t) {
    float amount = bayAmount();
    float moved = max(amount,smoothstep(0.0,0.24,max(length(eye-authoredEye()),1.0-rigFov())));
    vec4 horizon = bayHorizon(rd,amount);
    float h = horizon.y;
    vec3 col = vec3(0.0);
    if (h>-0.063) {
        col = sky(rd,t,horizon,amount);
        if (h>0.102) { return vec4(col,159.0); }
        for (int j = 0; j < 3; j++) {
            float k = float(j);
            vec3 island = vec3(0.0);
            if (horizon.w<1.0) { island = islandProfile(horizon.x,h,k,moved); }
            if (horizon.w>0.0) { island = mix(island,islandProfile(horizon.z,h,k,moved),horizon.w); }
            if (h<island.x) {
                vec3 blue = mix(vec3(0.194,0.146,0.316),vec3(0.071,0.082,0.211),k*0.45);
                col = blue*(0.73+0.49*island.y);
                if (h<island.x-0.004) { col += honey()*island.z; }
            }
        }
    }
    if (h > -0.026) { return vec4(col,149.0); }
    float dist = (-6.1-eye.y)/rd.y;
    vec3 p = eye+rd*dist;
    vec2 swell = vec2(sin(t),cos(t)*1.31);
    vec2 ripple = vec2(0.46*cos(t*2.0),0.61*sin(t*3.0));
    float wave = noise2(p.xz*vec2(0.731,5.91)+swell);
    float glint = fbm(p.xz*vec2(1.3,5.91)+ripple);
    // Both swells live on the sea plane. The transverse one resolves
    // detail when the view looks along the original wave crests.
    float across = amount*smoothstep(0.39,0.86,abs(rd.x));
    if (across>0.0) {
        wave = mix(wave,noise2(p.zx*vec2(0.731,5.91)+swell),across);
        glint = mix(glint,fbm(p.zx*vec2(1.3,5.91)+ripple),across);
    }
    vec3 sea = mix(vec3(0.009,0.019,0.089),vec3(0.041,0.149,0.416),wave*0.372+0.39*glint+0.147);
    sea += vec3(0.21,0.11,0.263)*exp(13.7*h)*glint;
    float harbor = smoothstep(0.11,0.32,horizon.x)*(1.0-smoothstep(0.32,0.367,horizon.x+0.091*wave));
    sea += vec3(0.041,0.063,0.127)*sq(wave)*exp(h*3.73);
    if (rd.z>0.0) {
        sea += honey()*harbor*sq(sq(glint))*smoothstep(-0.238,-0.115,h)*(0.36+0.42*sin(horizon.x*187.0+0.439*wave));
    }
    for (int j = 0; j < 6; j++) {
        float a = float(j);
        float bx = 0.161+0.101*a+0.031*sin(a*13.01);
        float z = 41.0+18.0*cos(3.71*a+1.81);
        vec3 q = vec3(bx*z,-6.1+0.121*sin(t*3.0+a),z);
        float s = (z-eye.z)/rigDivide(rd.z);
        if (s<=0.0) { continue; }
        vec3 boat = eye+s*rd-q;
        float dx = abs(boat.x);
        float beam = exp(-4.1*abs(boat.x+0.56*(wave-0.5)))*exp(-0.93*abs(boat.y));
        // The reflection falls on foreground water before the hull.
        // Taper it within the beam of the boat and stop at its waterline.
        float footprint = smoothstep(0.0,0.08,s-dist)*(1.0-smoothstep(0.68,0.91,dx));
        beam *= mix(1.0,footprint,moved);
        sea += honey()*beam*sq(glint)*step(boat.y,0.0);
        if (s > dist+0.61) { continue; }
        if (j==2 || j==4) {
            float sail = 1.0-boat.y*0.478;
            float foot = 0.329+0.29*abs(boat.x);
            if (dx<0.96*sail && boat.y>foot) {
                sea = vec3(0.419,0.359,0.447)*(0.93+0.29*sin(4.81*boat.x)-0.38*step(0.0,boat.x));
            }
        }
        if (dx < 0.042 && boat.y < 2.17 && boat.y > 0.0) { sea = vec3(0.047,0.031,0.039); }
        if (dx < 0.91+0.31*boat.y && boat.y > -0.081 && boat.y < 0.213+0.083*dx) {
            sea = vec3(0.59,0.419,0.436)*(0.33+0.63*smoothstep(0.04,0.12,boat.y));
        }
        if (length(boat.xy-vec2(0.0,0.31)) < 0.097) { sea += honey()*2.7; }
    }
    vec3 fog = mix(sea,col,smoothstep(-0.063,-0.026,h)*0.49);
    return vec4(fog,min(138.0,dist));
}

// A tapering promontory, built in receding terraces of lime-washed roofs.
// Clip each row in world space. A ray along the row may cross several
// homes before reaching the sea, even when it never crosses its centre.
vec3 townInverse(vec3 rd) {
    return mix(vec3(-1.0),vec3(1.0),step(vec3(0.0),rd))/max(abs(rd),vec3(0.000001));
}

vec2 townSpan(vec3 eye, vec3 inv, vec3 lower, vec3 upper, float limit) {
    vec3 a = (lower-eye)*inv;
    vec3 b = (upper-eye)*inv;
    vec3 lo = min(a,b);
    vec3 hi = max(a,b);
    return vec2(max(0.0,max(lo.x,max(lo.y,lo.z))),min(limit,min(hi.x,min(hi.y,hi.z))));
}

// Deep-set openings and a groin vault under a blue cupola.
vec4 church(vec3 eye, vec3 rd, vec4 bg) {
    vec3 seat = vec3(0.69,-0.131,32.28);
    vec3 local = eye-seat;
    vec2 span = townSpan(local,townInverse(rd),vec3(-0.91,-6.43,-0.94),vec3(0.91,1.42,0.94),bg.a);
    if (span.y<=span.x) { return bg; }
    vec4 hit = bg;
    // The belfry footing passes through the neighbouring roofs into the rock.
    vec4 foot = box(local,rd,vec3(0.0,-4.57,0.0),vec3(0.89,1.84,0.92));
    if (foot.a<hit.a) {
        vec3 base = local+foot.a*rd;
        float stone = noise2(vec2(base.x+base.z,base.y)*6.31);
        hit = vec4(vec3(0.17,0.134,0.236)*(0.61+0.39*stone+0.26*foot.y),foot.a);
    }
    vec4 tower = box(local,rd,vec3(0.0,-1.36,0.0),vec3(0.727,1.41,0.74));
    if (tower.a<hit.a) {
        vec3 q = local+tower.a*rd;
        float axis = q.x;
        if (abs(tower.x)>0.5) { axis = q.z; }
        float arch = length(vec2(delta(1.49*axis)*0.671,max(q.y+0.417,0.0)))-0.182;
        vec3 lime = vec3(0.516,0.52,0.724)*(0.36+0.56*sat(-tower.z));
        if (arch<0.0 && q.y> -1.218) {
            lime = mix(honey()*1.83,vec3(0.021,0.018,0.037),smoothstep(-0.117,-0.046,arch));
        }
        if (q.y> -0.131 || abs(q.y+1.34)<0.037) { lime *= 1.39; }
        hit = vec4(lime,tower.a);
    }
    vec4 cap = orb(local,rd,vec3(0.0),vec3(0.817,0.981,0.817));
    if (cap.a>0.001 && cap.a<hit.a && local.y+rd.y*cap.a>0.0) {
        float flutes = abs(sin(6.0*atan(cap.z,cap.x)));
        vec3 blue = vec3(0.049,0.167,0.431)*(0.32+0.76*cap.y+0.29*flutes);
        hit = vec4(blue+vec3(0.24,0.082,0.026)*sat(-cap.x),cap.a);
    }
    vec4 finial = box(local,rd,vec3(0.0,1.13,0.0),vec3(0.043,0.28,0.049));
    vec4 bar = box(local,rd,vec3(0.0,1.25,0.0),vec3(0.174,0.047,0.051));
    if (min(finial.a,bar.a)<hit.a) { hit = vec4(0.234,0.149,0.041,min(finial.a,bar.a)); }
    return hit;
}
vec4 terraces(vec3 eye, vec3 rd, vec4 bg) {
    vec3 inv = townInverse(rd);
    vec2 bounds = townSpan(eye,inv,vec3(-19.0,-6.62,14.41),vec3(17.0,5.1,63.79),bg.a);
    // Uphill shelves connect the village to the back of the lane houses.
    vec2 uphill = townSpan(eye,inv,vec3(-20.8,-6.62,-1.6),vec3(-5.121,6.0,14.55),bg.a);
    int firstRow = 0;
    if (uphill.y>uphill.x) { firstRow = -6; }
    if (bounds.y<=bounds.x && firstRow==0) { return bg; }
    vec4 hit = bg;
    vec3 normal = vec3(0.0);
    vec3 uv = vec3(0.0);
    float tile = 0.0;
    for (int i = firstRow; i < 17; i++) {
        float k = float(i);
        float z = 16.19+2.86*k;
        float shore = -1.41+0.34*k+0.118*sq(k-6.0)+1.33*sin(1.53*k);
        if (i < 4) { shore = -2.79; }
        float width = 8.1+0.91*sin(k*2.31);
        float west = min(shore-6.71-width,-16.1+0.168*sq(max(0.0,k-7.0))+0.47*sin(k*2.55));
        float east = shore-6.71+width;
        float rise = -0.0621*z-0.11*shore-1.21;
        if (k < 6.0) { rise -= 1.34; }
        float depth = 1.72;
        float setback = 0.0;
        if (i<0) {
            float row = k+6.0;
            z = -0.24+2.685*row;
            depth = 1.36;
            west = -12.6-1.016*row+0.58*sin(1.74*row);
            east = -5.121;
            shore = east-1.15;
            rise = -0.12-0.59*row;
            setback = 0.77+0.13*sin(1.87*row);
        } else if (i<4) {
            // Keep the basalt behind the stair edge at the downhill end.
            east = min(east,-1.793-0.041*(z+depth));
        }
        vec2 span = townSpan(eye,inv,vec3(west-2.7,-6.62,z-depth),vec3(east+0.72,6.0,z+depth+0.04),hit.a);
        if (span.y<=span.x) { continue; }
        // Interlocking basalt shelves reach below the waterline.
        vec3 rock = vec3(0.5*(west+east),rise-3.31,z);
        vec4 slab = box(eye,rd,rock,vec3(0.5*(east-west),3.31,depth));
        if (i<0) {
            // Break the exposed edge into rounded spurs at the water.
            vec3 spur = vec3(west+0.24,min(-3.81,rise-3.03),z);
            vec4 crag = orb(eye,rd,spur,vec3(2.23+0.51*sin(k*2.15),2.72,1.35));
            if (crag.a>0.001 && crag.a<slab.a) { slab = crag; }
        }
        if (slab.a < hit.a) {
            hit = vec4(vec3(0.0),slab.a);
            normal = slab.xyz;
            tile = -1.0;
        }
        vec2 ends = vec2(eye.x+setback)+rd.x*span;
        int first = int(ceil((min(ends.x,ends.y)-1.147)/2.29-0.49));
        int last = int(floor((max(ends.x,ends.y)+1.147)/2.29-0.49));
        for (int j = first; j <= last; j++) {
            float col = float(j);
            vec2 key = vec2(k,col);
            float a = hashCell(ivec2(key));
            float b = hashCell(ivec2(key+vec2(51.0,91.0)));
            float x = (col+0.49)*2.29-setback;
            float halfWidth = 0.91+0.236*b;
            if (x > shore || x-halfWidth < west || b < 0.071) { continue; }
            float h = -0.067*z-0.188*x+2.14*a+0.63+0.469*sin(x*1.59)+0.181*cos(2.09*z);
            if (k < 6.0) { h -= 2.94; }
            float offset = 0.36*b;
            float halfDepth = 1.26+0.131*a;
            if (i<0) {
                h = 3.87-0.354*(z+1.16)+0.147*(-x-5.12)+1.64*(a-0.36)+0.18*sin(x*1.59);
                offset = 0.16*(b-0.5);
                halfDepth = 1.07+0.19*a;
            }
            vec3 center = vec3(x,h-3.19,z+offset);
            vec4 house = box(eye,rd,center,vec3(halfWidth,3.19,halfDepth));
            if (house.a < hit.a) {
                normal = house.xyz;
                hit = vec4(vec3(0.0),house.a);
                uv = eye+house.a*rd-center;
                tile = a;
            }
            // Continue the high houses into the shelf with a masonry plinth.
            float top = h-6.34;
            if (top>rise && top> -6.1) {
                float bottom = min(-6.41,rise-0.11);
                vec3 base = vec3(x,0.5*(top+bottom),center.z);
                vec4 foot = box(eye,rd,base,vec3(halfWidth,0.5*(top-bottom),halfDepth));
                if (foot.a<hit.a) {
                    normal = foot.xyz;
                    hit = vec4(vec3(0.0),foot.a);
                    tile = -1.0;
                }
            }
        }
    }
    if (dot(normal,normal) > 0.49) {
        if (tile < 0.0) {
            vec3 p = eye+rd*hit.a;
            vec2 u = vec2(p.x+0.71*p.z,p.y+0.13*p.x);
            if (normal.y > 0.5) { u = p.xz; }
            float fault = fbm(u*vec2(2.7,1.3)+vec2(noise2(u*7.4)));
            vec3 rock = mix(vec3(0.067,0.041,0.097),vec3(0.193,0.147,0.219),fault);
            rock *= 0.39+0.81*noise2(u*6.41)+0.51*normal.y;
            rock += vec3(0.106,0.102,0.171)*(1.0-smoothstep(0.0,0.27,p.y+6.13));
            return vec4(rock,hit.a);
        }
        float x = uv.x;
        if (abs(normal.x) > 0.5) { x = uv.z; }
        vec3 p = eye+rd*hit.a;
        float gap = 3.19-uv.y;
        float wash = noise2(p.xy*8.97)+noise2(p.zy*16.21)*0.32;
        if (normal.y>0.5) {
            float roof = noise2(p.xz*8.97)+noise2(p.zx*16.21)*0.32;
            wash = mix(wash,roof,smoothstep(0.17,0.44,-rd.y));
        }
        vec3 wall = mix(vec3(0.257,0.269,0.431),vec3(0.614,0.598,0.787),tile);
        wall *= (0.491+0.56*normal.y+0.33*sat(-normal.z))*(0.69+0.44*wash);
        if (normal.y < 0.5) {
            vec2 lattice = vec2(x*(0.84+0.57*tile)+1.137*tile,(gap-0.692)*0.849);
            vec2 q = fract(lattice+vec2(0.5))-vec2(0.5);
            vec2 key = floor(lattice+vec2(0.5))+vec2(114.0*tile);
            float glow = smoothstep(0.378,0.569,hashCell(ivec2(key)));
            float arch = max(length(vec2(q.x,max(-q.y-0.089,0.0)))-0.141,q.y-0.219);
            float lintel = max(abs(q.x)-0.213,abs(q.y-0.226)-0.024);
            float shade = 1.0-smoothstep(0.0,0.23,abs(gap-0.193));
            wall *= 1.0-0.39*shade;
            if (abs(q.x)<0.27 && abs(q.y)<0.217 && tile<0.59) { wall *= vec3(0.136,0.229,0.44); }
            if (gap<0.103 || lintel<0.0) { wall += vec3(0.194,0.167,0.243); }
            vec3 emission = honey()*glow*(1.35+2.34*hashCell(ivec2(key+vec2(19.31))));
            wall += emission*(0.157*exp(-6.71*abs(arch))+0.216*exp(-7.91*length(q+vec2(0.31,0.0))));
            if (arch < 0.0) { wall = vec3(0.013,0.017,0.057)+emission*(0.41+0.59*smoothstep(0.01,0.041,abs(q.x))); }
        } else {
            wall *= 0.739+0.287*smoothstep(0.71,0.921,abs(uv.x));
            if (tile>0.72) { wall *= vec3(0.812,0.524,0.48)*(0.69+0.28*sq(sin(p.x*39.0))); }
        }
        wall *= 0.59+0.41*smoothstep(-6.34,-4.61,p.y);
        hit = vec4(mix(wall,vec3(0.159,0.184,0.359),0.36*smoothstep(16.0,73.0,hit.a)),hit.a);
    }
    return hit;
}
// Rough lime and exposed aggregate. Light pooling follows the window and lantern positions.
vec4 recess(vec2 q) {
    vec2 u = min(fract(q/2.33)*448.0,vec2(447.99997));
    ivec2 i = ivec2(u);
    ivec2 j = (i+ivec2(1))%ivec2(448);
    vec2 a = fract(u);
    return mix(mix(texelFetch(plasterTex,i,0),texelFetch(plasterTex,ivec2(j.x,i.y),0),a.x),
               mix(texelFetch(plasterTex,ivec2(i.x,j.y),0),texelFetch(plasterTex,j,0),a.x),a.y);
}
vec3 lime(vec3 p, vec3 n, vec2 u, float corner, vec3 rd) {
    vec3 east = vec3(0.0,0.0,1.0);
    vec3 north = vec3(0.0,1.0,0.0);
    if (abs(n.z)>0.5 || n.y>0.5) { east = vec3(1.0,0.0,0.0); }
    if (n.y>0.5) { north = vec3(0.0,0.0,1.0); }
    vec2 shiftUV = vec2(dot(rd,east),dot(rd,north))*(0.023/max(0.25,abs(dot(n,rd))));
    vec2 start = u+vec2(0.013*sin(3.24*u.y),0.061*sin(u.x*1.63));
    vec4 raw = recess(start);
    vec2 q = start+shiftUV*raw.x;
    vec4 mat = recess(q);
    q = start+shiftUV*mix(raw.x,mat.x,0.62);
    mat = recess(q);
    vec2 slope = vec2(recess(q+vec2(0.0046,0.0)).x,recess(q+vec2(0.0,0.0046)).x)-vec2(mat.x);
    vec3 relief = normalize(n+6.23*(east*slope.x+north*slope.y));
    float hole = smoothstep(0.623,0.751,mat.a+0.076*corner);
    float grain = noise2(q*371.0);
    float dust = fbm(q*2.73+vec2(0.641*mat.z));
    float facing = sat(0.52+0.49*dot(relief,normalize(vec3(0.48,0.86,-0.24))));
    vec3 base = mix(vec3(0.631,0.548,0.708),vec3(0.261,0.143,0.073),max(mat.y,hole));
    float chalk = (0.267+0.92*mat.z+0.62*grain)*(1.39-0.54*dust-0.53*mat.x);
    float skyFill = (0.36+0.64*facing)*(0.54+0.52*twilight);
    float primaryWeight = 1.0-smoothstep(2.91,5.82,p.z);
    vec3 lamp = normalize(mix(vec3(-1.07,gradeAt(p.z)+1.84,p.z+0.371),primary(),primaryWeight)-p);
    vec3 direct = castLight(p)*(0.14+1.91*sat(dot(relief,lamp)));
    vec3 sun = honey()*(0.01+0.121*facing)*sq(mat.z);
    return (base*skyFill+sun+direct)*chalk*(1.0-0.11*corner);
}
vec3 wood(vec3 p, vec2 q) {
    float growth = fbm(q*vec2(21.7,2.06));
    float flake = fbm(q*vec2(64.0,23.1)+vec2(growth));
    float chip = smoothstep(0.721,0.814,flake+0.211*growth);
    vec3 enamel = mix(vec3(0.013,0.046,0.211),vec3(0.46,0.28,0.119),chip);
    float dry = noise2(q*vec2(191.0,67.0));
    enamel *= 0.35+1.19*dry;
    enamel += vec3(0.059,0.054,0.039)*sq(dry)*sq(growth);
    return enamel*(0.513+1.43*sq(growth)+0.47*flake)+castLight(p)*(0.041+0.491*chip);
}
vec3 handle(vec3 p, vec3 n, vec3 rd) {
    vec3 r = reflect(rd,n);
    float shine = pow(sat(dot(r,normalize(primary()-p))),17.0);
    float edge = sq(1.0-sat(-dot(n,rd)));
    return vec3(0.193,0.097,0.036)*(0.26+0.65*sat(n.y))+honey()*(1.93*shine+0.27*edge+0.16*sq(sin(6.4*r.y)));
}
vec3 blueDoor(vec3 p) {
    vec2 q = vec2(p.z-1.99,p.y);
    float x = abs(q.x);
    vec3 paint = wood(p,q);
    float inset = min(0.379-x,0.471-delta((p.y-0.58)/1.201)*1.19);
    float frame = abs(inset-0.035);
    if (inset > 0.0) {
        paint *= 0.17+1.04*smoothstep(0.0,0.061,inset);
        if (inset > 0.083) { paint *= 0.31+0.69*smoothstep(0.0,0.049,delta(q.x*6.3)); }
        paint += vec3(0.432,0.259,0.157)*exp(-167.0*frame);
    }
    paint *= 0.49+0.54*smoothstep(0.0,0.083,0.49-x);
    if (x > 0.491 || p.y > 2.461) { paint *= 0.6; }
    if (abs(x-0.501) < 0.008 || abs(p.y-2.46) < 0.013) { paint *= 0.11; }
    if (abs(q.x+0.324) < 0.046 && abs(p.y-1.29) < 0.183) {
        paint = vec3(0.21,0.071,0.014)*(0.6+0.49*sq(sin(p.z*91.0)));
    }
    return paint;
}
// Project the plaster on the face that the ray entered, including the
// backs of the houses and the outside of the retaining wall.
vec2 wallUV(vec3 p, vec3 normal) {
    if (abs(normal.z)>0.5) { return p.xy; }
    if (abs(normal.y)>0.5) { return p.xz; }
    return p.zy;
}

float landingEdge(float k, float x) {
    float endZ = 3.419+0.589*k+0.081*sin(2.79*k)+0.088*sin(0.93*k);
    endZ += 0.029*sin(1.57*k)*x+0.064*(noise2(vec2(x*3.41,k))-0.51);
    return endZ-0.026*sq(noise2(vec2(x*21.31,k)));
}

vec3 seawall(vec3 p, vec3 normal, vec3 rd) {
    vec2 u = wallUV(p,normal);
    float row = u.y*3.17+0.069*noise2(u*11.2);
    float joint = u.x*1.79+hashCell(ivec2(vec2(floor(row),8.1)))+0.037*noise2(u*9.7);
    float course = smoothstep(0.018,0.085,min(delta(row),delta(joint)));
    float tone = hashCell(ivec2(floor(vec2(joint,row))));
    vec3 wall = lime(p,normal,u,0.4,rd);
    float dry = smoothstep(-6.14,-5.61,p.y-0.11*noise2(u*2.1));
    vec3 chalk = mix(vec3(0.116,0.127,0.213),vec3(0.47,0.43,0.51),dry);
    return wall*chalk*(0.38+0.47*course+0.33*tone);
}

// Close the long sides of the descending stair flight to the water.
// Its risers meet the same irregular nosing as the wet treads.
vec4 supportLane(vec3 eye, vec3 rd, vec4 bg) {
    vec4 result = bg;
    vec3 normal = vec3(0.0);
    float lateral = rd.x+0.041*rd.z;
    if (abs(lateral)>0.00001) {
        float side = -sign(lateral);
        float d = (side*1.793-eye.x-0.041*eye.z)/lateral;
        if (d>0.001 && d<result.a) {
            vec3 p = eye+rd*d;
            float k = max(0.0,floor((p.z-3.419)/0.589));
            if (p.z>landingEdge(k,p.x)) { k += 1.0; }
            if (p.z>landingEdge(k,p.x)) { k += 1.0; }
            if (p.z>= -1.6 && k<=37.0 && p.y<= -0.141*k && p.y>= -6.1) {
                result.a = d;
                normal = normalize(vec3(side,0.0,side*0.041));
            }
        }
    }
    if (rd.z< -0.00001) {
        for (int j = 0; j<38; j++) {
            float k = 37.0-float(j);
            float d = (3.419+0.589*k-eye.z)/rd.z;
            float pad = 0.35/(-rd.z);
            if (d+pad<0.0) { continue; }
            if (d-pad>result.a) { break; }
            float h = -0.141*k;
            float low = h-0.142;
            if (j==0) { low = -6.1; }
            float y = eye.y+d*rd.y;
            if (y-abs(rd.y)*pad>h || y+abs(rd.y)*pad<low) { continue; }
            for (int r = 0; r<3; r++) {
                float x = eye.x+rd.x*d;
                d = (landingEdge(k,x)-eye.z)/rd.z;
            }
            vec3 p = eye+rd*d;
            if (d>0.001 && d<result.a && abs(p.x+0.041*p.z)<=1.793 && p.y<=h && p.y>=low) {
                result.a = d;
                normal = vec3(0.0,0.0,1.0);
            }
        }
    }
    if (result.a<bg.a) {
        vec3 p = eye+rd*result.a;
        result = vec4(seawall(p,normal,rd),result.a);
    }
    return result;
}

// A camera inside a room sees the exit face instead of the street
// fixtures beyond the walls. The exterior keeps its exact intersections.
vec4 room(vec3 eye, vec3 rd, vec3 center, vec3 size) {
    vec3 local = eye-center;
    if (any(greaterThanEqual(abs(local),size))) { return box(eye,rd,center,size); }
    vec3 farSide = (size-sign(rd)*local)/max(abs(rd),vec3(0.000001));
    float d = min(farSide.x,min(farSide.y,farSide.z));
    return vec4(sign(rd)*step(farSide,vec3(d)),d);
}

// Trace a chipped bullnose along each landing. The edge radius
// changes along its length and the wet surface curls over the lip.
vec2 tread(vec3 eye, vec3 rd, float k) {
    float height = -0.141*k;
    float d = (height-eye.y)/rd.y;
    vec3 p = eye+rd*d;
    float endZ = 3.419+0.589*k+0.081*sin(2.79*k)+0.088*sin(0.93*k);
    if (d<=0.001 || p.z< -1.6 || p.z>endZ+0.175 || abs(p.x+0.041*p.z)>1.793) { return vec2(180.0,0.0); }
    float r = 0.043+0.016*sin(0.381*k)+0.018*noise2(vec2(p.x*7.81,k));
    endZ = landingEdge(k,p.x);
    if (p.z<endZ-r) { return vec2(d,0.0); }
    vec2 v = rd.zy;
    vec2 o = vec2(p.z-endZ+r,r);
    float mid = -dot(o,v)/dot(v,v);
    vec2 q = o+v*mid;
    float det = r*r-dot(q,q);
    if (det<0.0 || mid<0.0) { return vec2(180.0,0.0); }
    float deltaT = mid-sqrt(det/dot(v,v));
    return vec2(d+deltaT,sat((o.x+deltaT*v.x)/r));
}
vec3 walk(vec3 p, vec3 rd, float t, float lip) {
    vec2 q = p.xz*vec2(2.513,3.96);
    q += 0.187*vec2(noise2(q*3.4),noise2(q*4.3));
    vec2 base = floor(q);
    float first = 9.0;
    float second = 10.0;
    float id = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 key = base+vec2(float(i),float(j));
            float b = hashCell(ivec2(key));
            vec2 diff = q-key-vec2(0.13)-vec2(b,hashCell(ivec2(key+vec2(71.0))))*0.74;
            float d = dot(diff,diff);
            if (d < first) { id = b; second = first; first = d; }
            else if (d < second) { second = d; }
        }
    }
    float w = sqrt(second)-sqrt(first);
    vec4 stucco = recess(p.xz);
    vec2 curb = p.xz+rd.xz*(stucco.x*0.018/max(abs(rd.y),0.18));
    float grit = recess(curb).x;
    float grain = noise2(q*69.0);
    float relief = fbm(q*2.71);
    float mortar = 1.0-smoothstep(0.021,0.121,w+0.081*(grain-0.5));
    float damp = smoothstep(0.018,0.61,wetness*1.41-0.73*relief);
    vec3 stone = mix(vec3(0.087,0.057,0.091),vec3(0.436,0.294,0.334),id)*(0.23+0.86*relief+0.19*grain);
    vec3 color = mix(stone,vec3(0.651,0.536,0.551)*(0.39+0.89*grain),mortar);
    vec3 n = normalize(vec3(0.218*(grain-0.5)+0.29*(relief-0.47),1.0,0.29*(noise2(q*11.0)-0.5)));
    vec2 slope = vec2(recess(curb+vec2(0.0051,0.0)).x,recess(curb+vec2(0.0,0.0051)).x)-vec2(grit);
    n = normalize(n+vec3(slope.x*1.231,-lip*0.161,lip+1.231*slope.y));
    color *= (1.28-0.786*grit)*(1.0+0.39*n.x-0.58*n.z);
    vec3 r = reflect(rd,n);
    vec3 bounce = vec3(0.036,0.081,0.19)*(0.54+0.71*twilight);
    for (int j = 0; j < 6; j++) {
        float z = float(j)*3.39+2.01;
        vec3 lamp = vec3(-1.01,gradeAt(z)+1.96,z);
        if (j == 0) { lamp = primary(); }
        vec3 d = lamp-p;
        float spec = pow(sat(dot(r,normalize(d))),143.0);
        bounce += honey()*spec*3.38/(1.0+0.047*dot(d,d));
    }
    float chipped = sq(sin(5.81*p.z+2.53*p.x));
    float stepAt = floor(-p.y/0.141+0.01);
    float zEdge = 3.419+0.589*stepAt+0.081*sin(2.79*stepAt)+0.088*sin(0.93*stepAt);
    float edge = zEdge-p.z+0.057*(grain-0.5);
    float worn = 1.0-smoothstep(0.029,0.111,edge);
    color += 0.73*vec3(0.611,0.729,1.18)*sq(sat(abs(p.z-4.8)*0.316))*sq(1.0-abs(rd.y))*grain*(1.0-mortar);
    float ao = 0.27+0.73*smoothstep(0.0,0.419,min(1.29+p.x,1.04-p.x));
    color += castLight(p)*vec3(0.67,0.44,0.29);
    color += bounce*damp*(1.0-mortar*0.81)*(0.37+1.01*grain);
    color += (0.3*grain+0.13*chipped)*worn*vec3(0.921,0.724,0.639);
    color *= ao*(1.0-lip*0.81);
    color *= 0.51+0.49*smoothstep(0.0,0.111,edge);
    color += honey()*worn*grain*(0.151+0.219*sq(grain));
    float gap = p.z-(2.83+0.589*stepAt+0.081*sin(2.79*(stepAt-1.0))+0.088*sin(0.93*(stepAt-1.0)));
    if (stepAt>0.0) { color *= 0.24+0.76*smoothstep(0.0,0.341,gap); }
    vec2 dt = (p.xz-vec2(-0.927,3.007))*vec2(3.19,3.41);
    color *= 1.0-0.91*exp(-0.83*dot(dt,dt));
    color *= 1.0-0.41*exp(-1.11*dot(p.xz-vec2(0.89,2.37),p.xz-vec2(0.89,2.37)));
    vec2 root = p.xz-vec2(0.827,1.789);
    float footprint = exp(-dot(root,root)*15.1);
    color *= 1.0-0.96*footprint;
    float petal = noise2(q*7.1);
    if (petal > 0.905 && abs(p.x) > 0.41) { color = vec3(0.48,0.008,0.071)*(0.51+0.41*id); }
    return color;
}

vec4 laneHit(vec3 eye, vec3 rd, float t, vec4 behind) {
    vec4 hit = behind;
    float face = 0.0;
    float house = 0.0;
    vec3 normal = vec3(0.0);
    float offset = 0.0;
    // The sloping lane is a stack of horizontal slabs. Start at the first reachable rise.
    if (rd.y < -0.001) {
        float visible = (3.749-eye.z+eye.y*rd.z/rd.y)/max(0.000001,0.589+0.141*rd.z/rd.y);
        int first = 0;
        if (rd.y < -0.241*rd.z) { first = int(clamp(floor(-visible),0.0,38.0)); }
        for (int i = first; i < 38; i++) {
            float k = float(i);
            if ((-eye.y-0.141*k)/rd.y>=hit.a) { break; }
            vec2 stone = tread(eye,rd,k);
            if (stone.x<hit.a) {
                hit = vec4(vec3(0.0),stone.x);
                offset = stone.y;
                face = 1.0;
                break;
            }
        }
    }
    for (int i = 0; i < 7; i++) {
        float j = float(i);
        float z = 2.013+3.39*j;
        if (i>0 && z-2.51 > eye.z+max(0.0,rd.z)*hit.a) { break; }
        float rise = gradeAt(z+1.69);
        float x = -1.233-0.151*j-0.19*hashCell(ivec2(vec2(j,67.0)));
        float top = rise+2.41+1.19*hashCell(ivec2(vec2(j,7.0)));
        if (i == 0) { x = -1.289; top = 4.61; }
        // The nearest house wraps the landing and meets the uphill row.
        float centerZ = z;
        float halfDepth = 1.699;
        if (i==0) { centerZ = 1.056; halfDepth = 2.656; }
        vec4 wall = room(eye,rd,vec3(x-1.916,top-3.41,centerZ),vec3(1.916,3.41,halfDepth));
        if (eye.y<top-6.82 || eye.y+rd.y*hit.a<top-6.82) {
            float bottom = top-6.82;
            if (bottom> -6.1) {
                vec4 block = box(eye,rd,vec3(x-1.916,(bottom-6.18)*0.5,centerZ),vec3(1.916,(bottom+6.18)*0.5,halfDepth));
                if (block.a<hit.a) {
                    hit = vec4(vec3(0.0),block.a);
                    normal = block.xyz;
                    face = 7.0;
                }
            }
        }
        if (wall.a < hit.a) {
            normal = wall.xyz;
            face = 2.0;
            hit = vec4(vec3(0.0),wall.a);
            house = j;
            offset = x;
        }
    }
    for (int i = 0; i < 21; i++) {
        float z = 1.11+1.178*float(i);
        float rise = gradeAt(z);
        if (i == 0) { rise = 0.0; }
        float x = 1.083-0.041*z+0.184*sin(0.671*z-1.163)+0.061*sin(1.917*z);
        float top = rise+0.664+0.118*sin(z*2.361)+0.184*cos(1.591*z);
        float dz = 0.592;
        float center = z;
        if (i==0) { center = 0.051; dz = 1.651; }
        vec4 wall = box(eye,rd,vec3(x+0.237,top-1.94,center),vec3(0.237,1.94,dz));
        if (wall.a>=hit.a) { continue; }
        // Replace the exposed arris with a quarter-cylinder clipped
        // to the same pair of end planes as the parapet block.
        float lip = 0.049+0.014*sin(3.11*z);
        vec2 pivot = vec2(x+lip,top-lip);
        vec3 intersection = eye+rd*wall.a;
        vec2 u = intersection.xy-pivot;
        if (u.x<0.0 && u.y>0.0 && dot(u,u)>lip*lip) {
            float gain = dot(rd.xy,rd.xy);
            float proj = dot(rd.xy,u);
            float disc = proj*proj-gain*(dot(u,u)-lip*lip);
            if (proj>=0.0 || disc<0.0 || gain<0.0000001) { continue; }
            float ahead = (-proj-sqrt(disc))/gain;
            if (abs(intersection.z+ahead*rd.z-center)>dz) { continue; }
            wall = vec4(normalize(u+rd.xy*ahead),0.0,wall.a+ahead);
        }
        if (wall.a < hit.a) {
            hit = vec4(vec3(0.0),wall.a);
            normal = wall.xyz;
            house = z;
            offset = x;
            face = 3.0;
        }
    }
    // Shallow stoops between the stairs and the recessed houses.
    for (int i = 0; i<9; i++) {
        float ji = float(i);
        float z = 2.989+0.971*ji;
        if (z>eye.z+max(0.0,rd.z)*hit.a+0.51) { break; }
        float x = -0.659-ji*0.093+0.109*cos(1.36*ji);
        float y = 0.119+gradeAt(z)+0.139*sq(sin(ji*0.671));
        vec4 stepBox = box(eye,rd,vec3(x-0.52,y-0.53,z),vec3(0.52,0.53,0.487));
        if (stepBox.a<hit.a) {
            normal = stepBox.xyz;
            face = 6.0;
            hit = vec4(vec3(0.0),stepBox.a);
            offset = x;
            house = z;
        }
    }
    vec4 door = box(eye,rd,vec3(-1.274,1.306,1.99),vec3(0.069,1.296,0.558));
    if (door.a < hit.a) { hit = vec4(vec3(0.0),door.a); face = 4.0; normal = door.xyz; }
    for (int j = 0; j < 2; j++) {
        float y = 0.581+1.201*float(j);
        for (int k = 0; k < 4; k++) {
            vec3 size = vec3(0.025,0.031,0.417);
            vec3 center = vec3(-1.201,y-0.49+0.98*float(k),1.99);
            if (k > 1) {
                size = vec3(0.026,0.463,0.031);
                center = vec3(-1.201,y,1.601+0.778*float(k-2));
            }
            vec4 trim = box(eye,rd,center,size);
            if (trim.a < hit.a) { hit = vec4(vec3(0.0),trim.a); face = 4.0; normal = trim.xyz; }
        }
    }
    vec4 knob = orb(eye,rd,vec3(-1.136,1.322,1.774),vec3(0.048,0.031,0.131));
    vec4 shaft = box(eye,rd,vec3(-1.17,1.322,1.667),vec3(0.067,0.028,0.029));
    if (shaft.a < knob.a) { knob = shaft; }
    if (knob.a < hit.a) { hit = vec4(vec3(0.0),knob.a); face = 5.0; normal = knob.xyz; }
    vec3 p = eye+rd*hit.a;
    vec3 color = hit.rgb;
    if (face == 1.0) { color = walk(p,rd,t,offset); }
    if (face == 2.0) {
        float z = 2.013+3.39*house;
        float h = p.y-gradeAt(z);
        vec2 u = wallUV(p,normal);
        float d = 1.696-abs(p.z-z);
        color = lime(p,normal,u,exp(-3.81*abs(d)),rd);
        float x = p.z-z-0.061;
        if (house == 0.0) {
            x = p.z-3.294;
            if (p.z<0.314) { x = p.z+0.673; }
        }
        float w = min(0.371-abs(x),0.553-abs(h-1.453));
        if (normal.x > 0.5 && w > -0.113) {
            color = wood(p,u);
            if (w > 0.0 && abs(x) > 0.031 && delta(h-1.453) > 0.029) {
                color = honey()*(0.17+0.81*noise2(vec2(13.11*x,h*2.94)));
            }
            if (w > -0.051 && w < 0.027) { color *= 0.27; }
        }
        if (normal.z>0.5 || normal.x< -0.5) {
            // Set the sea-facing shutters into the plaster. The sill
            // follows the same floor height as the lane-side windows.
            float pane = p.x-offset+1.911;
            if (normal.x< -0.5) { pane = p.z-z; }
            float inner = abs(pane)-0.837;
            vec2 local = vec2(inner,h-1.47);
            float edge = min(0.381-abs(inner),0.568-abs(local.y));
            if (edge> -0.082) {
                vec3 paint = wood(p,local);
                float slat = smoothstep(0.031,0.19,delta(local.y*13.4));
                color = paint*(0.33+0.67*slat);
                if (edge>0.018 && inner> -0.24 && abs(inner-0.072)>0.025 && abs(local.y)>0.023) {
                    color = honey()*(0.38+0.49*noise2(u*vec2(11.7,3.94)));
                }
                color *= 0.43+0.57*smoothstep(-0.07,-0.031,edge);
            }
        }
        color *= 0.44+0.57*smoothstep(0.0,0.63,p.y-gradeAt(p.z));
    }
    if (face == 3.0) {
        vec2 u = wallUV(p,normal);
        float d = min(abs(abs(p.z-house)-0.592),abs(p.x-offset));
        color = lime(p,normal,u,sat(1.0-6.0*d),rd);
        float ivy = exp(-sq((p.z-2.81)*0.476));
        color *= 1.0-0.36*exp(-sq((p.z-1.889)*3.4))*sat(1.33-p.x);
        color *= 1.0-ivy*(0.21+0.58*fbm(p.xz*vec2(9.1,6.7)));
        color *= 0.47+0.49*smoothstep(0.084,0.51,p.y-gradeAt(p.z));
    }
    if (face == 4.0) {
        color = blueDoor(p);
        float outer = max(abs(p.z-1.99)-0.383,abs(fract((p.y-0.581)/1.201+0.5)-0.5)*1.201-0.491);
        color *= 0.37+0.68*smoothstep(0.0,0.079,abs(outer+0.038));
        float relief = exp(-104.0*abs(outer+0.067))+exp(-168.0*abs(outer-0.021));
        color += vec3(0.339,0.218,0.136)*relief*(0.41+0.97*noise2(p.zy*89.4));
        if (abs(normal.x) < 0.51) { color = wood(p,p.xy)*(0.47+0.96*sat(normal.y)); }
        if (p.x > -1.187) { color += vec3(0.043,0.031,0.018)*smoothstep(0.41,0.766,noise2(p.zy*26.1)); }
    }
    if (face == 6.0) {
        vec2 u = wallUV(p,normal);
        float edge = max(1.0-smoothstep(0.0,0.061,abs(p.x-offset)),smoothstep(0.421,0.489,abs(p.z-house)));
        color = lime(p,normal,u,edge,rd)*(0.59+0.29*normal.y+0.19*edge);
        vec2 potShade = p.xz-vec2(-0.934,3.017);
        color *= (1.0-0.843*exp(-8.51*dot(potShade,potShade)))*smoothstep(-0.16,0.15,p.y-gradeAt(p.z));
        if (normal.y<0.5) {
            float stone = delta(u.y*6.29+0.139*noise2(u*19.37));
            float end = delta(u.x*3.19+0.391*floor(6.29*u.y)+0.056*noise2(u*13.1));
            float gap = smoothstep(0.0,0.09,min(stone,end));
            color *= 0.21+0.64*gap;
        }
    }
    if (face == 7.0) { color = seawall(p,normal,rd); }
    if (face == 5.0) { color = handle(p,normal,rd); }
    return vec4(color,hit.a);
}

vec4 lampHit(vec3 eye, vec3 rd, vec4 bg) {
    vec4 hit = bg;
    for (int k = 0; k < 6; k++) {
        float z = float(k)*3.39+2.01;
        vec3 lamp = vec3(-1.01-0.11*float(k),gradeAt(z)+1.96,z);
        if (k == 0) { lamp = primary(); }
        float d = (lamp.z-eye.z)/rigDivide(rd.z);
        vec3 proj = eye+d*rd-lamp;
        // A ray parallel to the bracket plane can still strike the glass.
        float along = dot(lamp-eye,rd);
        vec3 nearLamp = eye+along*rd-lamp;
        bool projected = d>0.0 && d<=hit.a+0.94 && abs(proj.x)<=1.021 && abs(proj.y)<=1.073;
        float grazing = 1.0-smoothstep(0.21,0.70,abs(rd.z));
        if (!projected && (along< -0.78 || along>hit.a+0.78 || dot(nearLamp,nearLamp)>1.0)) { continue; }
        float size = 1.0;
        if (k > 0) { size = 0.76; }
        vec3 q = (eye-lamp)/size;
        vec3 rt = proj/size;
        float glowDistance = mix(length(rt.xy),length(nearLamp)/size,grazing);
        // Tapered glass housing, divided into panes by hammered brass ribs.
        float radius = 0.149+0.19*q.y;
        float a = dot(rd.xz,rd.xz)-sq(rd.y*0.19);
        float b = dot(rd.xz,q.xz)-radius*rd.y*0.19;
        float det = b*b-a*(dot(q.xz,q.xz)-radius*radius);
        if (det > 0.0 && a > 0.0001) {
            float t = (-b-sqrt(det))/a;
            vec3 local = q+rd*t;
            if (t>0.0 && t*size < hit.a && abs(local.y) < 0.176) {
                vec3 normal = normalize(vec3(local.x,-0.014,local.z));
                float az = atan(local.z,local.x)*1.27323954;
                float depth = glowDistance;
                vec3 brass = handle(lamp+local*size,normal,rd)*0.39;
                float pane = 0.61+0.39*noise2(vec2(az*13.0,local.y*113.0));
                vec3 bulb = honey()*(0.78+0.036/(0.006+depth*depth))*pane;
                bulb += vec3(5.14,4.27,1.96)*exp(-429.0*depth*depth);
                float frame = min(0.158-abs(local.y),delta(az)*0.102);
                hit = vec4(mix(brass,bulb,smoothstep(0.006,0.011,frame)),t*size);
            }
        }
        vec4 cap = orb(q,rd,vec3(0.0,0.183,0.0),vec3(0.202,0.079,0.202));
        if (cap.a>0.0 && cap.a < 180.0 && cap.a*size < hit.a) {
            vec3 col = handle(eye+cap.a*size*rd,cap.xyz,rd);
            float spokes = sq(sin(8.0*atan(cap.z,cap.x)));
            hit = vec4(col*(0.13+0.56*spokes),cap.a*size);
        }
        for (int j = 0; j < 3; j++) {

            float height = -0.243;
            if (j == 1) { height = 0.263; }
            if (j == 2) { height = -0.18; }
            float r = 0.034+0.014*float(j);
            if (j == 2) { r = 0.102; }
            vec4 stud = orb(q,rd,vec3(0.0,height,0.0),vec3(r,0.041,r));
            if (stud.a>0.0 && stud.a < 180.0 && stud.a*size < hit.a) {
                vec3 metal = handle(eye+rd*stud.a*size,stud.xyz,rd);
                hit = vec4(metal*(0.39+0.32*sq(sin(13.0*stud.y))),stud.a*size);
            }
        }
        // The forged arm meets the wall even where the houses recede.
        float arm = 0.426;
        if (k>0) { arm = (lamp.x+1.233+0.151*float(k)+0.19*hashCell(ivec2(vec2(float(k),67.0))))/size+0.023; }
        if (d>0.0 && d < hit.a && rt.x < 0.039 && rt.x> -arm) {
            float bar = max(abs(rt.y-0.361)-0.014,rt.x-0.011);
            float hook = max(abs(rt.x)-0.009,abs(rt.y-0.32)-0.09);
            float curl = abs(length(rt.xy-vec2(-0.296,0.269))-0.051)-0.006;
            curl = min(curl,abs(length(rt.xy-vec2(-0.323,0.424))-0.064)-0.008);
            float scroll = min(abs(length(rt.xy-vec2(-0.271,0.251))-0.109),abs(length(rt.xy-vec2(-0.126,0.41))-0.051))-0.008;
            float mount = max(abs(rt.x+0.381)-0.019,abs(rt.y-0.249)-0.219);
            if (k==0) {
                vec2 bow = rt.xy-vec2(-0.193,0.269);
                float angle = atan(bow.y,bow.x+0.000001);
                float roll = length(bow);
                float spiral = abs(roll-0.071-0.0098*angle)-0.0067;
                spiral = min(spiral,abs(roll-0.133-0.0098*angle)-0.0062);
                scroll = min(scroll,max(spiral,rt.y-0.361));
                scroll = min(scroll,max(abs(rt.x+0.397)-0.009,abs(rt.y-0.219)-0.298));
                float chain = abs(length(rt.xy-vec2(-0.003,0.341))-0.034)-0.009;
                scroll = min(scroll,chain);
            }
            if (min(min(hook,bar),min(min(scroll,curl),mount)) < 0.0) {
                hit = vec4(vec3(0.021,0.011,0.004)*(0.49+sq(sin(209.0*rt.y))),d);
            }
        }
        if (grazing>0.0) {
            vec4 rail = box(q,rd,vec3(-arm*0.5,0.361,0.0),vec3(arm*0.5,0.014,0.012*grazing));
            vec4 link = box(q,rd,vec3(0.0,0.321,0.0),vec3(0.009,0.09,0.009*grazing));
            float metal = size*min(rail.a,link.a);
            if (metal<180.0*size && metal<hit.a) { hit = vec4(0.029,0.016,0.006,metal); }
        }
        if (k==3 || k==4) {
            vec4 anchor = box(q,rd,vec3(0.022-arm,0.097,0.0),vec3(0.023,0.278,0.029));
            if (anchor.a<180.0 && anchor.a*size<hit.a) { hit = vec4(0.029,0.016,0.006,anchor.a*size); }
        }
        if (!projected && (grazing<=0.0 || along<=0.0)) { continue; }
        float glare = exp(-6.8*glowDistance);
        float plane = mix(d,along,grazing);
        float fade = smoothstep(plane-0.39,plane+0.004,hit.a);
        hit = vec4(hit.rgb+honey()*0.36*glare*fade,hit.a);
    }
    return hit;
}

// Barycentric thread coordinates stay on the cloth as the hem crosses itself.
vec4 sew(vec3 eye, vec3 rd, vec3 a, vec3 b, vec3 c, float limit) {
    vec3 ab = b-a;
    vec3 ac = c-a;
    vec3 p = cross(rd,ac);
    float d = dot(ab,p);
    if (abs(d) < 0.00000001) { return vec4(0.0,0.0,0.0,limit); }
    vec3 o = eye-a;
    vec3 q = cross(o,ab);
    float u = dot(o,p)/d;
    float v = dot(rd,q)/d;
    float t = dot(ac,q)/d;
    if (min(u,v) < -0.000001 || u+v > 1.000001 || t < 0.0 || t >= limit) {
        return vec4(0.0,0.0,0.0,limit);
    }
    return vec4(u,v,sign(d),t);
}

vec3 threadNormal(ivec2 ij, int sheet) {
    int start = sheet*25;
    vec3 x = texelFetch(loomTex,ivec2(min(48,ij.x+1),ij.y),0).xyz-texelFetch(loomTex,ivec2(max(0,ij.x-1),ij.y),0).xyz;
    vec3 y = texelFetch(loomTex,ivec2(ij.x,min(start+24,ij.y+1)),0).xyz-texelFetch(loomTex,ivec2(ij.x,max(start,ij.y-1)),0).xyz;
    return normalize(cross(x,y));
}

vec4 linen(vec3 eye, vec3 rd, vec4 behind, float t) {
    vec3 localDir = rigFrame(rd);
    vec2 slope = localDir.xy/rigDivide(localDir.z);
    ivec2 tile = clamp(ivec2(floor(slope*32.0))+ivec2(40,20),ivec2(0),ivec2(79,63));
    float limit = behind.a;
    vec2 uv = vec2(0.0);
    int fabricID = -1;
    uint groups = uint(texelFetch(coverTex,tile,0).y);
    for (int g = 0; g < 3; g++) {
        if (groups == 0u) { break; }
        uint occupied = groups & 1u;
        groups = groups >> 1u;
        if (occupied == 0u) { continue; }
        vec4 bins = texelFetch(binsTex,tile+ivec2(g*80,0),0);
        for (int c = 0; c < 4; c++) {
            uint bits = uint(bins[c]);
            for (int j = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                uint on = bits & 1u;
                bits = bits >> 1u;
                if (on == 0u) { continue; }
                int block = g*96+c*24+j;
                int y = block/12;
                int x = block-12*y;
                int sheet = y/6;
                vec4 ext = texelFetch(extentTex,ivec2(x,y),0);
                if (slope.x < ext.x || slope.x > ext.z || slope.y < ext.y || slope.y > ext.w) { continue; }
                for (int row = 0; row < 4; row++) {
                    int h = 4*(y-6*sheet)+row;
                    ivec2 index = ivec2(4*x,h+25*sheet);
                    vec3 a = texelFetch(loomTex,index,0).xyz;
                    vec3 b = texelFetch(loomTex,index+ivec2(0,1),0).xyz;
                    for (int col = 0; col < 4; col++) {
                        index += ivec2(1,0);
                        vec3 p = texelFetch(loomTex,index,0).xyz;
                        vec3 q = texelFetch(loomTex,index+ivec2(0,1),0).xyz;
                        vec4 aHit = sew(eye,rd,a,p,b,limit);
                        vec4 bHit = sew(eye,rd,q,b,p,aHit.a);
                        if (bHit.a < limit || aHit.a < limit) {
                            vec2 w = aHit.xy;
                            if (bHit.a < aHit.a) { w = vec2(1.0)-bHit.xy; }
                            uv = vec2(float(4*x+col),float(h))+w;
                            limit = min(aHit.a,bHit.a);
                            fabricID = sheet;
                        }
                        a = p;
                        b = q;
                    }
                }
            }
        }
    }
    if (fabricID < 0) { return behind; }
    ivec2 ij = min(ivec2(47,23),ivec2(uv));
    ij.y += 25*fabricID;
    vec2 f = fract(uv);
    vec3 nx = mix(threadNormal(ij,fabricID),threadNormal(ij+ivec2(1,0),fabricID),f.x);
    vec3 ny = mix(threadNormal(ij+ivec2(0,1),fabricID),threadNormal(ij+ivec2(1,1),fabricID),f.x);
    vec3 n = normalize(mix(nx,ny,f.y));
    vec2 st = uv/vec2(48.0,24.0);
    vec3 p = eye+rd*limit;
    float spot = noise2(st*vec2(224.0,127.0));
    float weave = noise2(st*vec2(431.0,21.0))*0.61+0.39*noise2(st*vec2(16.0,391.0));
    float crinkle = fbm(st*vec2(27.0,9.31)+vec2(0.31*weave));
    float front = abs(dot(rd,n));
    float sun = sat(dot(n,normalize(vec3(0.87,0.21,-0.44)))+0.36);
    float rim = sq(1.0-front);
    vec3 cloth = vec3(0.613,0.47,0.611)*(0.61+0.38*sun);
    cloth += vec3(0.976,0.5,0.251)*sq(sun)*(0.46+0.61*twilight);
    float trim = abs(st.y-0.723);
    if (fabricID == 0) {
        cloth = vec3(0.018,0.041,0.183)*(0.31+0.79*sun);
        if (trim < 0.012 || abs(trim-0.024) < 0.005 || abs(trim-0.037) < 0.0029) {
            cloth += vec3(0.39,0.263,0.191)*(0.39+0.81*sun);
        }
    }
    float warpEnd = st.x*32.0+0.21*sin(13.0*st.y+st.x*41.0+2.0*t);
    float knots = delta(warpEnd);
    float tuft = noise2(vec2(st.x*299.0,2.0));
    float fringe = 0.921+0.046*tuft;
    if (fabricID==0) { fringe = 0.886+0.029*tuft+0.084*(1.0-smoothstep(0.019,0.147,knots)); }
    else { fringe += 0.033*sq(sin(st.x*211.0)); }
    float seam = min(abs(0.979-st.y),min(st.x,1.0-st.x));
    float edge = 1.0-smoothstep(0.0,0.009,seam);
    float thin = sat(0.26*spot+0.244*weave-0.039)*front;
    if (fabricID>0) { thin += (0.119+0.117*spot)*front; }
    cloth *= (0.29+0.63*crinkle+0.42*weave+0.314*spot)*(1.0-0.36*edge);
    cloth += vec3(0.23,0.081,0.04)*rim*(0.193+0.71*sun);
    cloth += castLight(p)*0.031;
    float hem = abs(st.y-0.891);
    cloth *= 0.78+0.401*spot;
    cloth += vec3(0.161,0.092,0.074)*(1.0-smoothstep(0.001,0.009,hem));
    cloth *= 0.69+0.649*weave;
    float gauze = sq(sin(91.0*st.x+1.34*crinkle));
    cloth += cloth*(0.279*gauze-0.131);
    cloth += vec3(0.211,0.117,0.081)*sq(1.0-front)*smoothstep(0.51,0.711,crinkle);
    float opacity = (1.0-thin)*(1.0-smoothstep(fringe,fringe+0.016,st.y));
    if (opacity<0.004) { return behind; }
    return vec4(mix(behind.rgb,cloth,opacity),limit);
}
float hang(float x) {
    return 3.071-0.22*sin(0.81*(x+1.19));
}

vec4 ropes(vec3 eye, vec3 rd, vec4 bg) {
    vec4 hit = bg;
    float d = (2.811+0.483*(eye.x+1.19)-eye.z)/rigDivide(rd.z-0.483*rd.x);
    vec3 p = eye+d*rd;
    float h = hang(p.x);
    float key = delta((p.x+0.83)/1.211);
    // The pole sits in an iron socket on a timber corbel set into
    // the seaward face of the steps. Its diagonal strut carries the load.
    vec4 mast = box(eye,rd,vec3(2.921,0.293,4.797),vec3(0.031,2.934,0.031));
    if (mast.a < hit.a) { hit = vec4(vec3(0.083,0.039,0.019),mast.a); }
    if (eye.y< -2.40 || rd.y<0.0) {
        vec4 seat = box(eye,rd,vec3(2.22,-2.704,4.797),vec3(0.83,0.091,0.112));
        vec3 foot = eye-vec3(2.188,-3.259,4.797);
        vec3 axis = vec3(0.787,0.617,0.0);
        vec3 up = vec3(-axis.y,axis.x,0.0);
        vec3 origin = vec3(dot(foot,axis),dot(foot,up),foot.z);
        vec3 along = vec3(dot(rd,axis),dot(rd,up),rd.z);
        vec4 brace = box(origin,along,vec3(0.0),vec3(0.875,0.067,0.083));
        if (brace.a<seat.a) { seat = vec4(brace.x*axis+brace.y*up+vec3(0.0,0.0,brace.z),brace.a); }
        if (seat.a<hit.a) {
            vec3 point = eye+rd*seat.a;
            float fibre = noise2(vec2(point.x*4.17,(point.y+point.z)*37.0));
            hit = vec4(vec3(0.146,0.071,0.038)*(0.56+0.39*seat.y+0.51*fibre),seat.a);
        }
        vec4 shoe = box(eye,rd,vec3(2.921,-2.556,4.797),vec3(0.063,0.092,0.063));
        if (shoe.a<hit.a) { hit = vec4(vec3(0.031,0.026,0.029)*(0.91+0.37*shoe.y),shoe.a); }
    }
    if (d > 0.0 && d < hit.a+0.027 && p.x > -1.38 && p.x < 2.931) {
        float strand = p.y-h;
        if (abs(strand) < 0.009) {
            hit = vec4(vec3(0.33,0.131,0.059)*(0.61+0.43*sin(151.0*p.x)+0.19*strand*97.0),d);
        }
        if (d>0.022 && key < 0.014 && p.x < 2.876 && abs(strand) < 0.094) {
            hit = vec4(vec3(0.239,0.078,0.013)*(0.39+0.81*step(0.002,key)),d-0.022);
        }
    }
    // At grazing incidence the line still has a round cross section.
    float side = 1.0-smoothstep(0.04,0.43,abs(rd.z-0.483*rd.x));
    if (side>0.0) {
        vec3 a = vec3(-1.29,hang(-1.29),2.7627);
        for (int i = 1; i<=12; i++) {
            float x = -1.29+4.211*float(i)/12.0;
            vec3 b = vec3(x,hang(x),2.811+0.483*(x+1.19));
            vec3 strand = line(eye,rd,a,b);
            if (strand.z>0.0 && strand.z<hit.a && strand.x<0.008*side) {
                hit = vec4(0.213,0.093,0.046,strand.z);
            }
            a = b;
        }
        for (int i = 0; i<4; i++) {
            float x = -0.83+1.211*float(i);
            vec3 pin = vec3(x,hang(x),2.811+0.483*(x+1.19));
            vec4 peg = box(eye,rd,pin,vec3(0.015,0.094,0.016*side));
            if (peg.a<hit.a) { hit = vec4(0.214,0.067,0.019,peg.a); }
        }
    }
    return hit;
}

vec4 foliage(vec3 eye, vec3 rd, vec4 bg, float t) {
    vec4 hit = bg;
    vec3 localDir = rigFrame(rd);
    vec2 slope = localDir.xy/rigDivide(localDir.z);
    ivec2 tile = clamp(ivec2(floor(slope*32.0))+ivec2(40,20),ivec2(0),ivec2(79,63));
    vec3 normal = vec3(0.0);
    float kind = -1.0;
    float shade = 0.0;
    float ring = 0.0;
    float seed = 0.0;
    float vein = 0.0;
    uint groups = uint(texelFetch(coverTex,tile,0).x);
    for (int g = 0; g < 16; g++) {
        if (groups == 0u) { break; }
        uint occupied = groups & 1u;
        groups = groups >> 1u;
        if (occupied == 0u) { continue; }
        vec4 bins = texelFetch(sprigTex,tile+ivec2(g*80,0),0);
        for (int c = 0; c < 4; c++) {
            uint bits = uint(bins[c]);
            for (int j = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                uint on = bits & 1u;
                bits = bits >> 1u;
                if (on == 0u) { continue; }
                int i = g*96+c*24+j;
                vec4 extent = texelFetch(shootTex,ivec2(2,i),0);
                if (slope.x < extent.x || slope.x > extent.z || slope.y < extent.y || slope.y > extent.w) { continue; }
                vec4 a = texelFetch(shootTex,ivec2(0,i),0);
                vec4 b = texelFetch(shootTex,ivec2(1,i),0);
                vec3 axis = normalize(b.xyz-a.xyz);
                vec3 center = b.xyz;
                float radius = a.w;
                if (b.w < 0.5) {
                    vec3 foot = line(eye,rd,a.xyz,b.xyz);
                    if (foot.x > radius || foot.z-radius*2.0-length(b.xyz-a.xyz) >= hit.a) { continue; }
                    // Solve the cylindrical body first, then the nearer spherical end if needed.
                    vec3 start = eye-a.xyz;
                    vec3 vSide = rd-axis*dot(rd,axis);
                    vec3 oSide = start-axis*dot(start,axis);
                    float den = max(0.0000001,dot(vSide,vSide));
                    float mid = -dot(oSide,vSide)/den;
                    vec3 nearSide = oSide+mid*vSide;
                    float d = mid-sqrt(max(0.0,(radius*radius-dot(nearSide,nearSide))/den));
                    float along = dot(start+d*rd,axis);
                    float len = length(b.xyz-a.xyz);
                    foot.y = sat(along/len);
                    if (along < 0.0 || along > len) {
                        vec3 end = mix(a.xyz,b.xyz,foot.y)-eye;
                        float span = dot(end,rd);
                        vec3 offset = end-rd*span;
                        float edge = radius*radius-dot(offset,offset);
                        if (edge < 0.0) { continue; }
                        d = span-sqrt(edge);
                    }
                    if (d<=0.0 || d >= hit.a) { continue; }
                    vec3 n = normalize(eye+rd*d-mix(a.xyz,b.xyz,foot.y));
                    hit = vec4(vec3(0.0),d);
                    normal = n;
                    kind = 0.0;
                    continue;
                }
                vec3 stem = line(eye,rd,a.xyz,b.xyz);
                if (stem.z>0.0 && stem.z < hit.a && stem.x < 0.0041+0.00039*stem.z) {
                    hit = vec4(vec3(0.0),stem.z);
                    normal = normalize(eye+rd*stem.z-mix(a.xyz,b.xyz,stem.y)+vec3(0.000001));
                    kind = 0.0;
                }
                float d = dot(center-eye,rd);
                vec3 q = eye+rd*d-center;
                if (dot(q,q) > radius*radius || d-radius > hit.a) { continue; }
                vec3 left = normalize(cross(axis,vec3(0.0,1.0,0.0)));
                vec3 up = cross(axis,left);
                vec3 u = vec3(dot(q,left),dot(q,up),dot(q,axis));
                vec3 v = vec3(dot(rd,left),dot(rd,up),dot(rd,axis));
                vec3 size = vec3(0.651,0.201,1.0)*radius;
                if (b.w > 1.5) { size = vec3(0.97,1.0,0.379)*radius; }
                vec3 ray = v/size;
                vec3 p = u/size;
                float h = -dot(p,ray)/dot(ray,ray);
                vec3 offset = p+ray*h;
                float det = 1.0-dot(offset,offset);
                if (det < 0.0) { continue; }
                // Carve bracts radially from the closest approach, retaining the solid core.
                float face = hashCell(ivec2(vec2(float(i),46.0)));
                float lobe = 0.0;
                float span = 1.0;
                if (b.w > 1.5) {
                    float param = atan(offset.y,offset.x+0.000001)+face*6.28318531;
                    lobe = sin(3.0*param);
                    span = 0.778+0.181*lobe+0.041*sin(13.0*param);
                    det = span*span-dot(offset,offset);
                    if (det < 0.0) { continue; }
                }
                float deltaT = h-sqrt(det/dot(ray,ray));
                d += deltaT;
                if (d<=0.0 || d >= hit.a) { continue; }
                vec3 n = (p+ray*deltaT)/span;
                float rr = length(n.xy);
                vec3 bent = normalize(n/size);
                normal = left*bent.x+up*bent.y+axis*bent.z;
                if (b.w < 1.5) { normal = normalize(normal+0.39*left*sin(n.z*23.0+abs(n.x)*7.0)); }
                if (b.w>1.5) {
                    normal = normalize(normal+left*(0.53*lobe-0.17*sin(11.81*n.y))+up*(0.37*sin(13.1*n.x)+0.24*n.y));
                }
                kind = b.w;
                shade = lobe;
                seed = face;
                ring = rr;
                vein = abs(n.x);
                hit = vec4(vec3(0.0),d);
            }
        }
    }
    if (kind < 0.0) { return bg; }
    vec3 p = eye+hit.a*rd;
    vec3 key = normalize(vec3(-0.81,0.73,0.49));
    float wrap = sat(0.28+0.83*dot(normal,key));
    float rim = sq(1.0-sat(-dot(normal,rd)));
    vec3 bounce = castLight(p);
    vec3 col = vec3(0.0);
    if (kind == 0.0) {
        vec2 uv = vec2((p.x-0.53*p.y)*124.0+p.z*37.0,16.0*p.y+p.z*12.0);
        uv += vec2(2.83*noise2(uv*0.097),1.23*noise2(uv*0.24));
        float grain = fbm(uv+vec2(2.41*noise2(uv*0.26)));
        float furrow = pow(sat(1.0-abs(grain-0.48)*2.0),4.0);
        col = mix(vec3(0.067,0.031,0.023),vec3(0.48,0.249,0.117),sq(grain));
        col *= (0.27+1.88*wrap+1.46*rim)*(0.161+1.01*furrow+0.34*noise2(uv*2.731));
        float fissure = 1.0-smoothstep(0.009,0.091,abs(grain+0.161*noise2(uv*4.63)-0.513));
        float ridge = 1.0-smoothstep(0.0,0.039,abs(grain-0.391));
        col *= 1.0-0.861*fissure;
        col += vec3(0.398,0.241,0.156)*(0.16+0.31*wrap)*ridge;
        col += vec3(0.39,0.176,0.039)*sq(rim)*wrap;
    } else if (kind < 1.5) {
        col = vec3(0.051,0.119,0.034)*(0.23+0.99*wrap+0.41*rim)*(0.31+seed);
        col += vec3(0.17,0.113,0.019)*wrap*(0.31*exp(-57.0*vein)+sq(rim));
    } else {
        float core = 1.0-smoothstep(0.059,0.189,ring);
        float fleck = noise2(vec2(shade*7.1,ring*21.0));
        vec3 bract = mix(vec3(0.32,0.001,0.071),vec3(0.981,0.003,0.207),seed);
        if (kind > 2.5) { bract = vec3(1.13,0.059,0.026)*(0.64+0.64*seed); }
        col = bract*(0.29+0.99*wrap+0.38*rim)*(0.46+0.27*shade+0.57*fleck);
        float seam = 1.0-smoothstep(0.013,0.102,abs(shade+0.23*fleck));
        col *= (0.71+0.51*sq(fleck)+0.29*rim)*(1.0-0.36*seam*ring);
        col += vec3(0.393,0.036,0.096)*sq(rim)*(0.29+0.73*fleck);
        col += vec3(1.93,1.197,0.41)*core*seed;
    }
    float shadow = 0.219+0.781*smoothstep(-0.011,0.28,p.y);
    return vec4((col+col*bounce*0.81)*shadow,hit.a);
}

vec4 urn(vec3 eye, vec3 rd, vec4 bg) {
    vec4 hit = bg;
    vec3 pot = vec3(-0.934,0.457,3.017);
    vec3 q = eye-pot;
    vec4 belly = orb(q,rd,vec3(0.0),vec3(0.273,0.396,0.271));
    // Truncate the belly under a thrown clay lip with a recessed bed of soil.
    if (belly.a<=0.0 || q.y+rd.y*belly.a > 0.261) { belly.a = 180.0; }
    vec4 neck = vec4(0.0,0.0,0.0,180.0);
    float den = max(0.000001,dot(rd.xz,rd.xz));
    float mid = -dot(rd.xz,q.xz)/den;
    vec2 closest = q.xz+rd.xz*mid;
    for (int j = 0; j < 2; j++) {
        float signSide = 1.0-2.0*float(j);
        float radius = 0.222+0.026*signSide;
        float disc = radius*radius-dot(closest,closest);
        if (disc <= 0.0) { continue; }
        float d = mid-signSide*sqrt(disc/den);
        vec3 loc = q+rd*d;
        if (d > 0.0 && d < neck.a && loc.y >= 0.246 && loc.y <= 0.329) {
            vec2 n = normalize(loc.xz)*signSide;
            float bevel = 0.69*smoothstep(0.313,0.329,loc.y)-0.46*(1.0-smoothstep(0.246,0.257,loc.y));
            neck = vec4(normalize(vec3(n.x,bevel,n.y)),d);
        }
    }
    if (rd.y < -0.00001) {
        float rim = (0.329-q.y)/rd.y;
        float r = length(q.xz+rd.xz*rim);
        if (r <= 0.248 && r >= 0.196 && rim > 0.0 && rim < neck.a) { neck = vec4(0.0,1.0,0.0,rim); }
        float depth = (0.296-q.y)/rd.y;
        vec2 at = q.xz+rd.xz*depth;
        if (length(at) <= 0.196 && depth > 0.0 && depth < hit.a) {
            vec3 soil = vec3(0.061,0.026,0.019)*(0.24+sq(noise2(at*127.0)));
            hit = vec4(soil,depth);
        }
    }
    vec4 foot = orb(q,rd,vec3(0.0,-0.281,0.0),vec3(0.22,0.061,0.22));
    if (neck.a < belly.a) { belly = neck; }
    if (foot.a>0.0 && foot.a < belly.a) { belly = foot; }
    if (belly.a < hit.a) {
        vec3 p = eye+rd*belly.a;
        vec2 uv = vec2(atan(p.z-pot.z,p.x-pot.x)*0.63661977,p.y);
        if (belly.y > 0.99) { uv = p.xz; }
        float salts = fbm(uv*vec2(9.0,47.0));
        float chip = smoothstep(0.565,0.659,salts+0.111*(fbm(uv*5.11)-0.419));
        float grain = noise2(p.xy*246.0);
        float ring = 0.71+0.23*sq(sin(407.0*p.y+3.67*salts));
        float lit = 0.41+1.12*sat(belly.x*0.61+0.49*belly.y-0.77*belly.z);
        if (dot((p-pot).xz,belly.xz) < 0.0) { lit *= 0.29; }
        vec3 clay = mix(vec3(0.418,0.101,0.033),vec3(0.781,0.617,0.531),chip);
        vec3 color = clay*(vec3(lit)+castLight(p))*ring*(0.47+0.661*grain);
        color += vec3(0.053,0.042,0.071)*sat(-belly.z);
        hit = vec4(color,belly.a);
    }
    return hit;
}

// A second small line between the houses halfway down the flight.
vec4 backyard(vec3 eye, vec3 rd, vec4 bg, float t) {
    vec4 hit = bg;
    float d = (8.32-eye.z)/rigDivide(rd.z);
    vec3 p = eye+d*rd;
    vec4 post = box(eye,rd,vec3(-0.501,-0.224,8.32),vec3(0.017,1.32,0.022));
    if (post.a < hit.a) { hit = vec4(vec3(0.073,0.046,0.021)*(0.71+0.31*post.z),post.a); }
    if (d<=0.0 || p.x < -1.96 || p.x > -0.491 || p.y < -0.41 || p.y > 2.14 || d > hit.a+0.31) { return hit; }
    float height = 0.817+0.241*sq(p.x+1.21);
    if (d < hit.a && abs(p.y-height) < 0.014) { hit = vec4(vec3(0.053,0.026,0.014),d); }
    float v = height-p.y;
    float u = (p.x+1.644-v*(0.19+0.096*wind*sin(t*2.0+v*7.1)))/0.304;
    float k = floor(u);
    if (k < 0.0 || k > 2.0) { return hit; }
    u = fract(u);
    float fold = 12.7*u+t*2.0+4.76*v+1.41*sin(t+4.1*v+k);
    float h = 0.631+0.154*k+0.06*sin(fold);
    if (v > 0.0 && v < h && u > 0.046 && u < 0.954 && d < hit.a) {
        vec3 linen = vec3(0.449,0.357,0.471)*(0.71+0.29*sin(fold));
        if (k == 2.0 && abs(abs(v/h-0.69)-0.033) < 0.019) { linen *= vec3(0.027,0.071,0.231); }
        hit = vec4(linen+0.23*castLight(p),d);
    }
    return hit;
}

// Uphill continuation of the hilltop lane for z < -1.6.
// Keep the rear structures outside the original view.

float rearCenterX(float z) { return -0.041*z; }

float rearGrade(float z) {
    if (z >= -2.25) { return 0.0; }
    if (z <= -11.35) { return 1.974; }
    return 0.141*clamp(floor((-2.25-z)/0.65)+1.0,0.0,14.0);
}

vec2 rearWallUV(vec3 p, vec3 n) {
    if (abs(n.y) > 0.5) { return p.xz; }
    if (abs(n.z) > 0.5) { return p.xy; }
    return p.zy;
}

vec3 rearLampPos(int k) {
    if (k == 0) { return vec3(-0.98,2.24,-3.85); }
    if (k == 1) { return vec3(-0.74,3.16,-8.65); }
    if (k == 2) { return vec3(rearCenterX(-13.45),4.34,-13.45); }
    return vec3(rearCenterX(-15.55)-0.68,3.96,-15.55);
}

vec3 rearLampLight(vec3 p, vec3 n) {
    vec3 acc = vec3(0.0);
    for (int k = 0; k < 4; k++) {
        vec3 lp = rearLampPos(k);
        vec3 d = lp-p;
        float r2 = dot(d,d);
        float att = 0.42/(0.09+r2);
        vec3 dir = d/sqrt(max(0.0001,r2));
        float facing = 0.16+1.65*sat(dot(n,dir));
        acc += honey()*att*facing;
    }
    return acc;
}

vec3 rearBasalt(vec3 p, vec3 n) {
    vec2 u = vec2(p.x+0.71*p.z,p.y+0.13*p.x);
    if (abs(n.y) > 0.5) { u = p.xz; }
    float fault = fbm(u*vec2(2.7,1.3)+vec2(noise2(u*7.4)));
    float strata = noise2(vec2(u.x*1.9,p.y*4.3+fault*1.4));
    vec3 rock = mix(vec3(0.067,0.041,0.097),vec3(0.193,0.147,0.219),fault*0.75+0.25*strata);
    rock *= 0.39+0.81*noise2(u*6.41)+0.48*sat(n.y)+0.16*sat(-n.z);
    rock += vec3(0.106,0.102,0.171)*(1.0-smoothstep(0.0,0.31,p.y+6.13));
    rock += rearLampLight(p,n)*vec3(0.12,0.09,0.08);
    return rock;
}

vec3 rearWindow(vec3 p, vec2 u, float lx, float ly, float wHalf, float hHalf, vec3 base) {
    float w = min(wHalf-abs(lx),hHalf-abs(ly));
    if (w <= -0.105) { return base; }
    vec3 col = wood(p,u);
    if (w > 0.0 && abs(lx) > 0.028 && abs(ly) > 0.028) {
        col = honey()*(0.24+0.78*noise2(vec2(12.3*lx+p.z*1.7,ly*3.4+p.x*1.1)));
    }
    if (w > -0.048 && w < 0.025) { col *= 0.27; }
    return col;
}

vec3 rearWalk(vec3 p, vec3 rd, float t, float lip, float zFront, float zBack, float isStep) {
    float xc = rearCenterX(p.z);
    vec3 pWalk = vec3(p.x-(xc-0.0656),0.0,p.z);
    if (isStep < 0.5) { pWalk = vec3(p.x,0.0,p.z); }
    vec3 col = walk(pWalk,rd,t,lip);
    if (isStep > 0.5) {
        vec2 q = p.xz*vec2(2.513,3.96);
        float grain = noise2(q*69.0);
        float edge = zFront-p.z+0.045*(grain-0.5);
        float worn = 1.0-smoothstep(0.022,0.105,edge);
        float backGap = p.z-zBack;
        col += (0.24*grain+0.09)*worn*vec3(0.921,0.724,0.639);
        col *= 0.58+0.42*smoothstep(0.0,0.095,edge);
        col *= 0.34+0.66*smoothstep(0.0,0.22,backGap);
    }
    float lampBlend = smoothstep(1.6,2.25,-p.z);
    col += rearLampLight(p,vec3(0.0,1.0,0.0))*vec3(0.46,0.31,0.21)*lampBlend;
    return col;
}

vec4 rearLane(vec3 eye, vec3 rd, float t, vec4 behind) {
    if (!rigChanged()) { return behind; }
    if (eye.z > -1.598 && rd.z >= 0.0) { return behind; }
    if (eye.z > -1.598 && (-1.598-eye.z)/rd.z >= behind.a) { return behind; }

    vec4 hit = behind;
    vec3 normal = vec3(0.0);
    int kind = 0;
    vec4 aux = vec4(0.0);

    // The landing continues the level stretch behind the cottage.
    vec4 entry = box(eye,rd,vec3(0.0656,-0.14,-1.925),vec3(1.793,0.14,0.325));
    if (entry.a < hit.a) {
        hit = vec4(vec3(0.0),entry.a);
        normal = entry.xyz;
        kind = 1;
        aux = vec4(-1.6,-2.25,0.0,0.0);
    }

    // Each stair overlaps the riser below it.
    for (int i = 0; i < 14; i++) {
        float fi = float(i);
        float top = 0.141*(fi+1.0);
        float zFront = -2.25-0.65*fi+0.024*sin(2.41*fi);
        float zBack = -2.25-0.65*(fi+1.0)-0.06;
        float zMid = 0.5*(zFront+zBack);
        float dz = 0.5*(zFront-zBack);
        float xc = rearCenterX(zMid);
        vec4 stepBox = box(eye,rd,vec3(xc-0.06,top-0.225,zMid),vec3(1.38,0.225,dz));
        if (stepBox.a < hit.a) {
            hit = vec4(vec3(0.0),stepBox.a);
            normal = stepBox.xyz;
            kind = 2;
            aux = vec4(zFront,zBack,top,fi);
        }
    }

    // Belvedere terrace and courtyard floor.
    float topXC = rearCenterX(-14.0);
    vec4 terrace = box(eye,rd,vec3(topXC-0.28,1.974-0.18,-14.08),vec3(2.34,0.18,2.75));
    if (terrace.a < hit.a) {
        hit = vec4(vec3(0.0),terrace.a);
        normal = terrace.xyz;
        kind = 3;
        aux = vec4(-11.33,-16.83,1.974,0.0);
    }

    // Round the inner edge of the sea parapet.
    for (int i = 0; i < 10; i++) {
        float fi = float(i);
        float zc = -2.175-1.15*fi;
        float dz = 0.578;
        if (i == 0) { dz = 0.575; }
        float xc = rearCenterX(zc);
        float baseY = rearGrade(zc);
        float widen = 0.56*smoothstep(10.6,12.6,-zc);
        float xInner = xc+1.12+0.065*sin(0.67*zc)+widen;
        float top = baseY+0.72+0.075*sin(1.91*zc)+0.065*cos(1.13*zc);
        float halfH = 0.5*(top-(baseY-1.65));
        float midY = 0.5*(top+(baseY-1.65));
        vec4 wall = box(eye,rd,vec3(xInner+0.24,midY,zc),vec3(0.24,halfH,dz));
        if (wall.a < hit.a) {
            float lip = 0.049+0.012*sin(2.9*zc);
            vec2 pivot = vec2(xInner+lip,top-lip);
            vec3 inter = eye+rd*wall.a;
            vec2 u = inter.xy-pivot;
            bool ok = true;
            if (u.x < 0.0 && u.y > 0.0 && dot(u,u) > lip*lip) {
                float gain = dot(rd.xy,rd.xy);
                float proj = dot(rd.xy,u);
                float disc = proj*proj-gain*(dot(u,u)-lip*lip);
                if (proj >= 0.0 || disc < 0.0 || gain < 0.0000001) { ok = false; }
                else {
                    float ahead = (-proj-sqrt(disc))/gain;
                    if (abs(inter.z+ahead*rd.z-zc) > dz) { ok = false; }
                    else { wall = vec4(normalize(u+rd.xy*ahead),0.0,wall.a+ahead); }
                }
            }
            if (ok && wall.a < hit.a) {
                hit = vec4(vec3(0.0),wall.a);
                normal = wall.xyz;
                kind = 4;
                aux = vec4(zc,xInner,baseY,dz);
            }
        }
    }

    // The uphill cottages follow the grade of the lane.
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float z0 = -1.6-2.875*fi;
        float z1 = z0-2.875;
        float zc = 0.5*(z0+z1);
        float dz = 1.439;
        if (i == 0) { dz = 1.4375; }
        float xFace = rearCenterX(zc)-1.31-0.06*sin(1.7*fi);
        if (i == 0) { xFace = -1.289; }
        float baseY = rearGrade(zc);
        float top = 4.46+0.68*fi+0.18*sin(2.1*fi);
        float halfH = 0.5*(top+6.3);
        float midY = 0.5*(top-6.3);
        vec4 hBox = box(eye,rd,vec3(xFace-2.05,midY,zc),vec3(2.05,halfH,dz));
        if (hBox.a < hit.a) {
            hit = vec4(vec3(0.0),hBox.a);
            normal = hBox.xyz;
            kind = 5;
            aux = vec4(zc,baseY,top,fi);
        }
    }

    // Small stepped stone stoops along the uphill house bases.
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float zc = -3.35-3.45*fi;
        float baseY = rearGrade(zc);
        float xEdge = rearCenterX(zc)-0.94;
        vec4 stoop = box(eye,rd,vec3(xEdge-0.46,baseY-0.28,zc),vec3(0.46,0.42,0.58));
        if (stoop.a < hit.a) {
            hit = vec4(vec3(0.0),stoop.a);
            normal = stoop.xyz;
            kind = 4;
            aux = vec4(zc,xEdge,baseY,0.58);
        }
    }

    // Vault the gatehouse over the top of the stairs.
    float archX = rearCenterX(-13.9);
    float rArch = 0.96;
    float ySpring = 3.74;
    float yCrown = ySpring+rArch;
    float zFrontArch = -13.1;
    float zBackArch = -14.7;
    float zMidArch = -13.9;
    float archTop = 6.48;

    // Left pier (-x side of archway).
    float lMidX = 0.5*((archX-2.75)+(archX-rArch));
    float lHalfX = 0.5*((archX-rArch)-(archX-2.75));
    vec4 lPier = box(eye,rd,vec3(lMidX,0.5*(archTop-6.3),zMidArch),vec3(lHalfX,0.5*(archTop+6.3),0.8));
    if (lPier.a < hit.a) {
        hit = vec4(vec3(0.0),lPier.a);
        normal = lPier.xyz;
        kind = 6;
        aux = vec4(archX,ySpring,archTop,0.0);
    }

    // Right pier (+x side of archway).
    float rMidX = 0.5*((archX+rArch)+(archX+2.35));
    float rHalfX = 0.5*((archX+2.35)-(archX+rArch));
    vec4 rPier = box(eye,rd,vec3(rMidX,0.5*(archTop-6.3),zMidArch),vec3(rHalfX,0.5*(archTop+6.3),0.8));
    if (rPier.a < hit.a) {
        hit = vec4(vec3(0.0),rPier.a);
        normal = rPier.xyz;
        kind = 6;
        aux = vec4(archX,ySpring,archTop,1.0);
    }

    // Upper story spanning across the top of the arch crown.
    vec4 upperArch = box(eye,rd,vec3(archX,0.5*(archTop+yCrown),zMidArch),vec3(rArch,0.5*(archTop-yCrown),0.8));
    if (upperArch.a < hit.a) {
        hit = vec4(vec3(0.0),upperArch.a);
        normal = upperArch.xyz;
        kind = 6;
        aux = vec4(archX,ySpring,archTop,2.0);
    }

    // Flat spandrel front/back faces around the semicircular arch opening.
    for (int s = 0; s < 2; s++) {
        float zPlane = zFrontArch;
        float nz = 1.0;
        if (s == 1) { zPlane = zBackArch; nz = -1.0; }
        if (rd.z*nz < -0.00001) {
            float d = (zPlane-eye.z)/rd.z;
            if (d > 0.001 && d < hit.a) {
                vec3 p = eye+rd*d;
                vec2 dv = vec2(p.x-archX,p.y-ySpring);
                if (abs(dv.x) <= rArch+0.002 && dv.y >= -0.002 && dv.y <= rArch+0.002 && dot(dv,dv) >= rArch*rArch) {
                    hit = vec4(vec3(0.0),d);
                    normal = vec3(0.0,0.0,nz);
                    kind = 6;
                    aux = vec4(archX,ySpring,archTop,3.0);
                }
            }
        }
    }

    // Concave cylindrical barrel-vault soffit inside the archway.
    vec2 qv = eye.xy-vec2(archX,ySpring);
    vec2 vv = rd.xy;
    float av = dot(vv,vv);
    if (av > 0.000001) {
        float bv = dot(qv,vv);
        float cv = dot(qv,qv)-rArch*rArch;
        float disc = bv*bv-av*cv;
        if (disc > 0.0) {
            float dVault = (-bv+sqrt(disc))/av;
            if (dVault > 0.001 && dVault < hit.a) {
                vec3 p = eye+rd*dVault;
                if (p.y >= ySpring && p.z >= zBackArch && p.z <= zFrontArch) {
                    hit = vec4(vec3(0.0),dVault);
                    normal = -normalize(vec3(p.x-archX,p.y-ySpring,0.0));
                    kind = 7;
                    aux = vec4(archX,ySpring,rArch,0.0);
                }
            }
        }
    }

    // Turning courtyard house beyond the archway (seen warmly through the vault).
    vec4 courtWall = box(eye,rd,vec3(archX-0.55,0.5*(7.35-6.3),-17.65),vec3(3.15,0.5*(7.35+6.3),1.05));
    if (courtWall.a < hit.a) {
        hit = vec4(vec3(0.0),courtWall.a);
        normal = courtWall.xyz;
        kind = 8;
        aux = vec4(archX,1.974,7.35,0.0);
    }

    // Small Cycladic blue-domed chapel bell-turret crowning the seaward (+x) gatehouse corner.
    vec3 capBase = vec3(archX+1.28,archTop,-13.92);
    vec4 belfry = box(eye,rd,capBase+vec3(0.0,0.54,0.0),vec3(0.56,0.54,0.56));
    if (belfry.a < hit.a) {
        hit = vec4(vec3(0.0),belfry.a);
        normal = belfry.xyz;
        kind = 6;
        aux = vec4(archX,ySpring,archTop+1.08,4.0);
    }
    vec4 dome = orb(eye-capBase-vec3(0.0,1.06,0.0),rd,vec3(0.0),vec3(0.58,0.68,0.58));
    if (dome.a < hit.a && (eye.y+rd.y*dome.a) >= capBase.y+1.04) {
        hit = vec4(vec3(0.0),dome.a);
        normal = dome.xyz;
        kind = 12;
        aux = vec4(capBase,0.0);
    }
    vec4 crossV = box(eye,rd,capBase+vec3(0.0,1.85,0.0),vec3(0.032,0.18,0.035));
    vec4 crossH = box(eye,rd,capBase+vec3(0.0,1.91,0.0),vec3(0.115,0.032,0.035));
    float dCross = min(crossV.a,crossH.a);
    if (dCross < hit.a) {
        hit = vec4(vec3(0.0),dCross);
        normal = vec3(0.0,0.0,1.0);
        kind = 13;
        aux = vec4(0.0);
    }

    // Set the hill village into the ridge behind the lane.
    for (int i = 0; i < 8; i++) {
        int row = i/4;
        int col = i-row*4;
        float fr = float(row);
        float fc = float(col);
        float zc = -3.45-4.15*fc-0.65*fr;
        float xc = -6.65-3.65*fr-0.45*sin(1.9*fc+fr);
        float top = 5.45+1.25*fr+0.62*fc+0.55*hashCell(ivec2(vec2(fc+11.0,fr+3.0)));
        float wx = 1.85+0.32*hashCell(ivec2(vec2(fc,fr+19.0)));
        float wz = 2.08+0.28*hashCell(ivec2(vec2(fc+7.0,fr)));
        if (zc+wz > -1.6) { wz = -1.6-zc; }
        vec4 backHouse = box(eye,rd,vec3(xc,0.5*(top-6.3),zc),vec3(wx,0.5*(top+6.3),wz));
        if (backHouse.a < hit.a) {
            hit = vec4(vec3(0.0),backHouse.a);
            normal = backHouse.xyz;
            kind = 9;
            aux = vec4(zc,xc,top,float(i));
        }
    }

    // Basalt promontory below the stairs.
    // Set the rock below the lowest tread at the downhill edge.
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float z0 = -1.6-3.45*fi;
        float z1 = z0-3.55;
        float zc = 0.5*(z0+z1);
        float dz = 0.5*(z0-z1);
        float xc = rearCenterX(zc);
        float topY = min(rearGrade(z0)-0.24,1.62);
        if (i == 0) { topY = -0.22; }
        float seaEdge = xc+1.84+0.18*sin(1.7*fi)+0.42*smoothstep(1.0,4.0,fi);
        float leftEdge = -12.6;
        float halfX = 0.5*(seaEdge-leftEdge);
        float midX = 0.5*(seaEdge+leftEdge);
        vec4 cliff = box(eye,rd,vec3(midX,0.5*(topY-6.3),zc),vec3(halfX,0.5*(topY+6.3),dz));
        if (cliff.a < hit.a) {
            hit = vec4(vec3(0.0),cliff.a);
            normal = cliff.xyz;
            kind = 10;
            aux = vec4(zc,topY,0.0,fi);
        }
        // Lower volcanic rock shoulder stepping slightly out into the water.
        float lowTop = -2.35+0.45*sin(2.3*fi);
        float lowSea = seaEdge+0.48+0.24*cos(1.9*fi);
        float lhx = 0.5*(lowSea-leftEdge);
        float lmx = 0.5*(lowSea+leftEdge);
        vec4 shoulder = box(eye,rd,vec3(lmx,0.5*(lowTop-6.3),zc),vec3(lhx,0.5*(lowTop+6.3),dz));
        if (shoulder.a < hit.a) {
            hit = vec4(vec3(0.0),shoulder.a);
            normal = shoulder.xyz;
            kind = 10;
            aux = vec4(zc,lowTop,1.0,fi);
        }
    }

    // Brass lanterns and glass shades along the lane and arch.
    for (int k = 0; k < 4; k++) {
        vec3 lp = rearLampPos(k);
        vec4 bulb = orb(eye-lp,rd,vec3(0.0),vec3(0.11,0.14,0.11));
        if (bulb.a < hit.a) {
            hit = vec4(vec3(0.0),bulb.a);
            normal = bulb.xyz;
            kind = 11;
            aux = vec4(lp,0.0);
        }
        vec4 cap = orb(eye-lp,rd,vec3(0.0,0.145,0.0),vec3(0.155,0.062,0.155));
        if (cap.a < hit.a) {
            hit = vec4(vec3(0.0),cap.a);
            normal = cap.xyz;
            kind = 11;
            aux = vec4(lp,1.0);
        }
        vec4 finial = orb(eye-lp,rd,vec3(0.0,-0.148,0.0),vec3(0.068,0.032,0.068));
        if (finial.a < hit.a) {
            hit = vec4(vec3(0.0),finial.a);
            normal = finial.xyz;
            kind = 11;
            aux = vec4(lp,1.0);
        }
        if (k < 2) {
            vec4 arm = box(eye,rd,lp+vec3(-0.18,0.17,0.0),vec3(0.18,0.018,0.018));
            if (arm.a < hit.a) {
                hit = vec4(vec3(0.0),arm.a);
                normal = arm.xyz;
                kind = 11;
                aux = vec4(lp,1.0);
            }
        } else if (k == 2) {
            vec4 rod = box(eye,rd,lp+vec3(0.0,0.24,0.0),vec3(0.016,0.22,0.016));
            if (rod.a < hit.a) {
                hit = vec4(vec3(0.0),rod.a);
                normal = rod.xyz;
                kind = 11;
                aux = vec4(lp,1.0);
            }
        }
    }

    if (kind == 0) { return behind; }

    vec3 p = eye+rd*hit.a;
    vec3 color = vec3(0.0);

    if (kind == 1) {
        if (normal.y > 0.5) {
            color = rearWalk(p,rd,t,0.0,aux.x,aux.y,0.0);
        } else {
            color = rearBasalt(p,normal);
        }
    } else if (kind == 2) {
        if (normal.y > 0.5) {
            color = rearWalk(p,rd,t,0.0,aux.x,aux.y,1.0);
        } else {
            vec2 u = rearWallUV(p,normal);
            float seam = 1.0-smoothstep(0.0,0.04,abs(p.y-aux.z));
            color = lime(p,normal,u,seam*0.6,rd)*0.72;
            float mortar = smoothstep(0.0,0.08,delta(u.x*2.4+0.35*aux.w));
            color *= 0.66+0.34*mortar;
            color *= 0.55+0.45*smoothstep(0.0,0.12,p.y-(aux.z-0.141));
            color += rearLampLight(p,normal)*vec3(0.32,0.22,0.15);
        }
    } else if (kind == 3) {
        if (normal.y > 0.5) {
            color = rearWalk(p,rd,t,0.0,aux.x,aux.y,0.0);
        } else {
            color = rearBasalt(p,normal);
        }
    } else if (kind == 4) {
        vec2 u = rearWallUV(p,normal);
        float d = min(abs(abs(p.z-aux.x)-aux.w),abs(p.x-aux.y));
        color = lime(p,normal,u,sat(1.0-6.0*d),rd);
        color *= 0.52+0.48*smoothstep(0.04,0.48,p.y-aux.z);
        color += rearLampLight(p,normal)*vec3(0.38,0.26,0.18);
    } else if (kind == 5) {
        vec2 u = rearWallUV(p,normal);
        float d = 1.44-abs(p.z-aux.x);
        color = lime(p,normal,u,exp(-3.81*abs(d)),rd);
        if (normal.y > 0.5) {
            float parapetEdge = smoothstep(0.0,0.32,min(abs(p.z-aux.x-1.44),abs(p.z-aux.x+1.44)));
            color *= 0.84+0.16*parapetEdge;
        } else if (normal.x > 0.5) {
            float ly = p.y-(aux.y+1.82);
            float lx = p.z-(aux.x-0.18);
            color = rearWindow(p,u,lx,ly,0.36,0.52,color);
        }
        color *= 0.48+0.52*smoothstep(-0.2,0.55,p.y-aux.y);
        color += rearLampLight(p,normal)*vec3(0.42,0.29,0.20);
    } else if (kind == 6) {
        vec2 u = rearWallUV(p,normal);
        float edge = exp(-4.2*abs(p.y-aux.z));
        color = lime(p,normal,u,edge,rd);
        if (normal.y > 0.5) {
            color *= 0.86;
        } else if (abs(normal.z) > 0.5) {
            // Raised lime arch trim around the semicircular vault opening.
            vec2 dv = vec2(p.x-aux.x,p.y-aux.y);
            if (dv.y >= -0.05) {
                float ring = abs(length(dv)-rArch-0.065);
                if (ring < 0.065) { color *= 1.14-0.28*smoothstep(0.035,0.065,ring); }
            }
            // Twin glowing mullioned upper windows on the gatehouse facade.
            if (aux.w < 3.5) {
                color = rearWindow(p,u,p.x-(aux.x-0.68),p.y-5.58,0.27,0.41,color);
                color = rearWindow(p,u,p.x-(aux.x+0.68),p.y-5.58,0.27,0.41,color);
            } else {
                // Arched bell opening on the hilltop belfry.
                vec2 bp = vec2(p.x-(aux.x+1.28),p.y-(aux.z-0.54));
                float bell = max(length(vec2(bp.x,max(bp.y-0.05,0.0)))-0.16,-bp.y-0.24);
                if (bell < 0.0) { color = vec3(0.035,0.042,0.092)+honey()*0.25; }
            }
        }
        color *= 0.52+0.48*smoothstep(1.75,2.45,p.y);
        color += rearLampLight(p,normal)*vec3(0.44,0.31,0.21);
    } else if (kind == 7) {
        float ang = atan(p.y-aux.y,p.x-aux.x);
        vec2 u = vec2(ang*aux.z,p.z);
        vec4 mat = recess(u);
        float grain = noise2(u*320.0);
        float dust = fbm(u*2.73+vec2(0.641*mat.z));
        vec3 base = mix(vec3(0.631,0.548,0.708),vec3(0.261,0.143,0.073),mat.y);
        float chalk = (0.28+0.88*mat.z+0.54*grain)*(1.34-0.51*dust-0.48*mat.x);
        float amb = 0.24*(0.54+0.52*twilight);
        vec3 direct = rearLampLight(p,normal);
        color = (base*amb+direct*0.62)*chalk;
    } else if (kind == 8) {
        vec2 u = rearWallUV(p,normal);
        color = lime(p,normal,u,0.08,rd);
        if (normal.z > 0.5) {
            // Deep blue arched courtyard door framed inside the archway vista.
            vec2 dp = vec2(p.x-(aux.x+0.08),p.y-2.96);
            float dDoor = max(abs(dp.x)-0.48,dp.y-0.96);
            float archTopD = length(vec2(dp.x,max(dp.y-0.52,0.0)))-0.48;
            if (dp.y > 0.52) { dDoor = archTopD; }
            if (dp.y > -0.98 && dDoor < 0.04) {
                color = wood(p,dp);
                if (dDoor < 0.0) {
                    float panel = min(0.35-abs(dp.x),0.36-delta((dp.y+0.1)/0.85)*0.85);
                    if (panel > 0.0) { color *= 0.35+0.65*smoothstep(0.0,0.05,panel); }
                } else {
                    color *= 0.42;
                }
            }
            color = rearWindow(p,u,p.x-(aux.x-0.92),p.y-5.45,0.30,0.44,color);
            color = rearWindow(p,u,p.x-(aux.x+0.88),p.y-5.45,0.30,0.44,color);
        }
        color *= 0.56+0.44*smoothstep(1.85,2.55,p.y);
        color += rearLampLight(p,normal)*vec3(0.45,0.32,0.22);
    } else if (kind == 9) {
        // Distant hillside village houses harmonized with terraces() Cycladic limewash & arched windows.
        float tile = hashCell(ivec2(vec2(aux.w,29.0)));
        float gap = aux.z-p.y;
        float wash = noise2(p.xy*8.97)+noise2(p.zy*16.21)*0.32;
        vec3 wall = mix(vec3(0.32,0.31,0.47),vec3(0.64,0.61,0.78),tile);
        wall *= (0.49+0.52*sat(normal.y)+0.30*sat(normal.z)+0.22*sat(normal.x))*(0.70+0.42*wash);
        if (normal.y < 0.5) {
            float span = p.x-aux.y;
            if (abs(normal.x) > 0.5) { span = p.z-aux.x; }
            vec2 lat = vec2(span*(0.72+0.28*tile)+tile*1.13,(gap-0.78)*0.68);
            vec2 q = fract(lat+vec2(0.5))-vec2(0.5);
            vec2 key = floor(lat+vec2(0.5))+vec2(47.0*aux.w);
            float glow = smoothstep(0.28,0.52,hashCell(ivec2(key)));
            float arch = max(length(vec2(q.x,max(-q.y-0.08,0.0)))-0.145,q.y-0.22);
            float lintel = max(abs(q.x)-0.21,abs(q.y-0.225)-0.024);
            wall *= 1.0-0.34*(1.0-smoothstep(0.0,0.22,abs(gap-0.19)));
            if (gap < 0.11 || lintel < 0.0) { wall += vec3(0.18,0.16,0.23); }
            if (gap > 0.35 && gap < 5.2) {
                vec3 em = honey()*glow*(1.15+1.85*hashCell(ivec2(key+vec2(19.31))));
                wall += em*(0.13*exp(-6.5*abs(arch)));
                if (arch < 0.0) {
                    wall = vec3(0.014,0.019,0.058)+em*(0.42+0.58*smoothstep(0.01,0.041,abs(q.x)));
                }
            }
        } else {
            wall *= 0.76+0.24*smoothstep(0.68,0.94,abs(p.x-aux.y)/2.1);
            if (tile > 0.58) { wall *= vec3(0.812,0.524,0.48)*(0.70+0.26*sq(sin(p.x*34.0))); }
        }
        color = wall*(0.58+0.42*smoothstep(-6.3,-3.8,p.y));
    } else if (kind == 10) {
        color = rearBasalt(p,normal);
    } else if (kind == 11) {
        if (aux.w < 0.5) {
            float core = sat(dot(-rd,normal));
            float az = atan(normal.z,normal.x)*1.27323954;
            float rib = smoothstep(0.04,0.09,delta(az));
            vec3 glass = honey()*(0.82+2.3*sq(core))+vec3(2.6,2.1,1.0)*sq(sq(core));
            vec3 brass = handle(p,normal,rd)*0.34;
            color = mix(brass,glass,rib);
        } else {
            color = handle(p,normal,rd)*0.36;
        }
    } else if (kind == 12) {
        float flutes = abs(sin(6.0*atan(normal.z,normal.x)));
        vec3 blue = vec3(0.049,0.167,0.431)*(0.34+0.74*sat(normal.y)+0.28*flutes);
        color = blue+vec3(0.24,0.082,0.026)*sat(-normal.x);
    } else if (kind == 13) {
        color = vec3(0.234,0.149,0.041);
    }

    // Soft dusk aerial perspective matching terraces() at long range.
    color = mix(color,vec3(0.159,0.184,0.359),0.36*smoothstep(16.0,73.0,hit.a));

    // Gentle optical glare around visible uphill lanterns.
    for (int k = 0; k < 4; k++) {
        vec3 lp = rearLampPos(k);
        float s = dot(lp-eye,rd);
        if (s > 0.0 && s < hit.a+0.25) {
            float sep = length(eye+rd*s-lp);
            float fade = smoothstep(s-0.35,s+0.02,hit.a);
            color += honey()*0.28*exp(-6.8*sep)*fade;
        }
    }

    return vec4(color,hit.a);
}

vec4 draw(vec2 uv) {
    float t = 6.28318531*fract(time);
    vec3 rd = viewRay(uv);
    vec3 eye = camera();
    vec4 hit = laneHit(eye,rd,t,vec4(0.0,0.0,0.0,180.0));
    hit = supportLane(eye,rd,hit);
    hit = rearLane(eye,rd,t,hit);
    if (hit.a >= 180.0) { hit = coast(eye,rd,t); }
    hit = lampHit(eye,rd,hit);
    hit = terraces(eye,rd,hit);
    hit = church(eye,rd,hit);
    hit = backyard(eye,rd,hit,t);
    hit = urn(eye,rd,hit);
    hit = foliage(eye,rd,hit,t);
    hit = linen(eye,rd,hit,t);
    hit = ropes(eye,rd,hit);
    return hit;
}

void main() { fragColor = draw(v_texCoord); }
