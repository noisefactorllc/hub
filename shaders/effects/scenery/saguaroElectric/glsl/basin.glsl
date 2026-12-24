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
uniform float sunset;
uniform float lightning;
uniform float rain;
uniform float spines;
uniform float wind;
uniform float blossoms;
uniform float petals;
uniform float focus;
uniform sampler2D bedTex;
uniform sampler2D peakTex;
uniform sampler2D ledgeTex;
uniform sampler2D squallTex;
uniform sampler2D forksTex;
in vec2 v_texCoord;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool moved;
float viewShift = 0.0;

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

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// The four corners of a cell at once. Direct3D copies this into every
// place that calls it.
vec4 hashCorners(ivec2 x, ivec2 y) {
    uvec4 h = (uvec4(x.xyxy)*1597334677u) ^ (uvec4(y.xxyy)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return vec4(h ^ (h >> 16u)) * 2.32830643654e-10;
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    vec4 v = hashCorners(ivec2(vec2(i.x,i.x+1.0)),ivec2(vec2(i.y,i.y+1.0)));
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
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

float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float flash() {
    float t = tau();
    float a = pow(sat(0.5+0.5*cos(t)),41.0);
    float b = pow(sat(0.5+0.5*cos(t-2.74)),74.0);
    float c = pow(sat(0.5+0.5*cos(t-4.22)),35.0);
    return (a+0.83*b+0.51*c)*lightning;
}
vec3 camera() {
    float t = tau();
    float x = 1.61*(travel-0.5)+0.067*sin(2.0*t);
    float z = 1.88*(approach-0.5)+0.118*cos(3.0*t);
    return vec3(x,0.653+1.52*altitude+0.027*sin(3.0*t),z);
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float up = 1.0-smoothstep(0.56,1.43,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.23);
    p = turn(p,0.019*sin(2.0*t)-0.016*sin(t));
    vec2 yz = turn(vec2(p.y,0.971-0.289*up),0.032+0.088*altitude-0.014*cos(3.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),0.19*(travel-0.5)-0.026*sin(t)-0.102*up);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// The camera can orbit a point in the valley. Keep the authored
// lens tilt and the roll of the rising shot in film space.
vec3 heading() {
    float angle = 0.19*(travel-0.5)-0.026*sin(tau());
    return vec3(-sin(angle),0.0,cos(angle));
}
vec3 steer(vec3 ray) {
    vec3 h = heading();
    return rigDirection(ray,vec3(h.z,0.0,-h.x),vec3(0.0,1.0,0.0),h);
}
vec3 station() {
    vec3 h = heading();
    return rigOrigin(camera(),vec3(h.z,0.0,-h.x),vec3(0.0,1.0,0.0),h,5.0);
}
// Widen the far end of the fan for panoramic lenses.
float fanSlope() {
    return 0.0042+0.00284*max(0.0,resolution.x/resolution.y*rigFov()-1.86);
}
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
// The bed is a logarithmic fan. Rotate its axes under the eye,
// but sample relief and moisture at their world positions.
vec2 terrainAxis() {
    vec3 f = steer(vec3(0.0,0.0,1.0));
    vec3 u = steer(vec3(0.0,1.0,0.0));
    vec2 h = f.xz-f.y*u.xz;
    if (dot(h,h)<0.000001) { return vec2(0.0,1.0); }
    return normalize(h);
}
float reach() {
    return 1.0+max(station().y-4.0,0.0)*0.125;
}
vec2 fanCenter() {
    float down = -steer(vec3(0.0,0.0,1.0)).y;
    float setback = smoothstep(0.46,0.92,down)*max(0.0,station().y)*1.22*rigFov()/reach();
    return camera().xz+vec2(0.0,setback);
}
vec2 inFan(vec2 v) {
    vec2 h = terrainAxis();
    return vec2(dot(v,vec2(h.y,-h.x)),dot(v,h));
}
vec2 fanPoint(vec2 p) {
    return fanCenter()+inFan(p-station().xz)/reach();
}
vec2 worldPoint(vec2 q) {
    vec2 h = terrainAxis();
    vec2 v = (q-fanCenter())*reach();
    return station().xz+v.x*vec2(h.y,-h.x)+v.y*h;
}
float valley(float z) {
    float u = abs(z+1.4);
    if (u<1.0) { return 0.5*(u*u+1.0)-1.4; }
    return u-1.4;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    return steer(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)));
}

vec3 sun() { return normalize(vec3(-0.263,0.052+0.061*sunset,1.0)); }
float forkX() { return 0.335+0.077*sin(tau())+0.116*(cos(tau())-1.0); }

vec3 discharge(vec2 p) {
    if (p.y < 0.0 || p.y > 0.606 || abs(p.x-forkX()) > 0.56) { return vec3(0.0); }
    float flashA = flash();
    if (flashA < 0.0001) { return vec3(0.0); }
    float v = p.y*1248.0;
    int row = int(floor(v));
    float px = 0.41/min(resolution.y,resolution.x*1.23);
    float bolt = 0.0;
    for (int i = 0; i < 18; i++) {
        vec4 a = texelFetch(forksTex,ivec2(i,row),0);
        vec4 b = texelFetch(forksTex,ivec2(i,row+1),0);
        vec4 k = mix(a,b,fract(v));
        float gap = abs(p.x-k.x);
        float w = sqrt(1.0+sq((a.x-b.x)*1248.0));
        float d = gap/max(1.0,min(2.32,w));
        if (i == 0) {
            bolt += 4.01*bell(d/(0.000684+0.701*px))+0.778*bell(gap/0.0057)+0.226*bell(gap/0.026);
        } else {
            bolt += k.y*(0.369*bell(d/(0.00019+px*1.32))+0.067*bell(gap/0.0022));
            bolt += k.w*0.77*bell((p.x-k.z)/(0.00041+px*1.191));
        }
    }
    float fade = smoothstep(0.003,0.048,p.y)*(1.0-smoothstep(0.337,0.487,p.y));
    return vec3(2.511,1.296,2.18)*flashA*fade*bolt;
}

vec3 thunder(vec2 p, vec2 uv) {
    ivec2 size = textureSize(squallTex,0);
    vec2 q = clamp(uv*vec2(size)-vec2(0.5),vec2(0.0),vec2(size)-vec2(1.001));
    ivec2 g = ivec2(q);
    vec2 f = fract(q);
    vec4 a = mix(texelFetch(squallTex,g,0),texelFetch(squallTex,g+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(squallTex,g+ivec2(0,1),0),texelFetch(squallTex,g+ivec2(1),0),f.x);
    vec4 atmosphere = mix(a,b,f.y);
    float edge = fbm(vec2(42.31*p.x,77.1*p.y)+vec2(0.47*cos(tau()),0.19*sin(tau())));
    vec3 sky = atmosphere.rgb*(0.43+1.14*edge);
    return sky+discharge(p)*(0.41+0.59*atmosphere.a);
}

vec4 bedSample(vec2 p) {
    vec2 g = vec2(319.5+p.x/(0.01572+fanSlope()*p.y),log2(max(0.001,0.5*(p.y+3.5)))*(0.69314718056/0.005936)-0.5);
    g = clamp(g,vec2(0.0),vec2(638.99,638.99));
    ivec2 a = ivec2(floor(g));
    vec2 f = fract(g);
    vec4 lo = mix(texelFetch(bedTex,a,0),texelFetch(bedTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(bedTex,a+ivec2(0,1),0),texelFetch(bedTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}
vec4 silt(vec2 p) {
    if (!moved) { return bedSample(p); }
    vec2 q = fanPoint(p);
    q.y = max(-1.5,q.y);
    vec4 field = bedSample(q);
    field.x *= reach();
    return field;
}

vec3 desertHaze(vec3 color, float d) {
    float air = sat(1.0-exp(-0.00037*sq(max(0.0,d-5.08))));
    return mix(color,vec3(0.167,0.064,0.133)*(0.84+0.33*flash()),air);
}

vec3 headlands(vec3 anchor, vec3 ray, float t, vec2 uv, vec2 p) {
    vec3 result = vec3(0.0);
    float trans = 1.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i < 7; i++) {
        float j = float(i);
        float f = j/6.0;
        if (p.y > 0.142) { break; }
        float z = 91.0+24.0*j+8.4*j*j;
        vec2 q = p+(anchor.xy-p*anchor.z)/z;
        float x = q.x+9.59*j;
        float line = -0.079+0.116*f+0.033*sq(sin(3.131*q.x+2.191*j));
        line -= 0.039*bell(3.4*(q.x+0.53-0.123*f));
        if (q.y > line+0.076) { continue; }
        float high = fbm(vec2(x*13.77,j*9.711));
        line += 0.055*(high-0.537)+0.009*(noise2(vec2(x*61.7,j))-0.587)+0.0041*(noise2(vec2(x*203.4,j))-0.51);
        float dh = line-q.y;
        if (dh < -0.003) { continue; }
        float mist = fbm(vec2(5.771*x+0.37*sin(t+1.711*j),33.1*q.y+0.17*high+0.13*sin(t+0.77*j+4.3*x)));
        float bend = fbm(vec2(x+dh*1.526,q.y)*76.45);
        float veil = smoothstep(0.0,0.081,dh+0.056*(mist-0.54));
        float detail = smoothstep(0.53,0.931,bend-0.834*dh);
        vec3 ridge = mix(vec3(0.026,0.019,0.041),vec3(0.145,0.083,0.143),f);
        ridge += vec3(0.382,0.084,0.023)*detail*bell(q.x*2.13)*high;
        ridge += veil*vec3(0.436,0.37,0.526)*sq(mist)*(0.61+0.71*bend);
        ridge += vec3(0.761,0.182,0.059)*f*f*bell((q.x+0.23)*4.791);
        ridge += vec3(0.689,0.196,0.405)*flash()*bell((q.x-forkX())*4.2)*(f*f+0.3*veil)*mist;
        float cover = smoothstep(-0.0013,0.0013,dh);
        result += trans*cover*ridge;
        trans *= 1.0-cover;
        if (trans == 0.0) { return result; }
    }
    return result+trans*thunder(p,uv);
}
vec3 horizon(vec3 eye, vec3 ray, float t, vec2 uv) {
    vec3 anchor = eye;
    vec2 p = ray.xy/ray.z;
    float angle = 0.0;
    float sweep = 0.0;
    if (moved) {
        float ring = max(0.00001,length(ray.xz));
        vec2 compass = ray.xz/ring;
        if (ring>0.00001) { angle = atan(ray.x,ray.z); }
        sweep = abs(angle);
        float extra = max(0.0,sweep-0.72273425);
        float weight = max(viewShift,1.0-smoothstep(0.08,0.31,compass.y));
        float inv = 1.0/max(0.08,compass.y);
        float x = compass.x*inv;
        if (extra>0.0) {
            x = mix(x,sign(angle)*(0.8819171+1.77777778*extra),weight);
            inv = mix(inv,1.33333333+0.294*(1.0-exp(-4.0*extra)),weight);
        }
        p = vec2(x,ray.y*inv/max(0.06,ring));
        vec2 side = vec2(compass.y,-compass.x);
        vec3 relative = vec3(dot(eye.xz,side),eye.y,dot(eye.xz,compass));
        anchor = mix(eye,relative,smoothstep(0.0,0.31,extra)*weight);
    }
    // Behind the shot the headlands are asked once more from the other end, by the
    // same call. Direct3D would write out a loop whose length it knows.
    vec3 sky = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        vec2 at = p;
        if (i==1) {
            if (sweep<=2.94) { break; }
            at = vec2(-sign(angle)*(0.8819171+1.77777778*(5.56045106-sweep)),p.y);
        }
        vec3 seen = headlands(anchor,ray,t,uv,at);
        if (i==0) { sky = seen; } else { sky = mix(sky,seen,0.5*smoothstep(2.94,3.14159265,sweep)); }
    }
    return sky;
}

// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
float cutPatch(vec4 h, vec2 uv, vec2 vel, float height, float dy, float span) {
    if (height+min(dy,0.0)*span>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
    vec2 sl = h.yz-vec2(h.x);
    float twist = h.x-h.y-h.z+h.w;
    float c = height-h.x-dot(uv,sl)-twist*uv.x*uv.y;
    if (c<=0.0) { return 0.0; }
    float m = dy-dot(vel,sl)-twist*dot(uv,vel.yx);
    float q = -twist*vel.x*vel.y;
    float disc = m*m-4.0*q*c;
    if (disc>=0.0) {
        float denom = sqrt(disc)-m;
        if (denom>0.0000001) {
            float root = 2.0*c/denom;
            if (root<=span) { return root; }
        }
    }
    return 100.0;
}

// Perspective-spaced columns and exponential rows are monotone along
// the view ray. Use their actual boundary times for empty-space skips.
vec2 bedCell(vec2 p) {
    return vec2(319.5+p.x/(0.01572+fanSlope()*p.y),log2(max(0.001,0.5*(p.y+3.5)))*(0.69314718056/0.005936)-0.5);
}
float leaveCell(vec3 eye, vec3 ray, vec2 end, float side) {
    float x = end.x-319.5;
    float dx = side*(ray.x-fanSlope()*x*ray.z);
    float z = 1000.0;
    if (abs(ray.z)>0.0000001) { z = (2.0*exp((end.y+0.5)*0.005936)-3.5-eye.z)/ray.z; }
    if (dx<=0.0000001) { return z; }
    return min(z,side*(x*(0.01572+fanSlope()*eye.z)-eye.x)/dx);
}
float basinHit(vec3 eye, vec3 ray) {
    if (ray.y>0.221) { return 161.0; }
    float a = 0.059;
    float coarse = 0.0;
    float fine = 0.0;
    float right = step(0.0,ray.x*(0.01572+fanSlope()*eye.z)-fanSlope()*ray.z*eye.x);
    vec2 dir = vec2(right,step(0.0,ray.z));
    float side = right*2.0-1.0;
    for (int j = 0; j < 431; j++) {
        if (a>69.0) { break; }
        float t = a+0.000067+0.000002*a;
        vec2 g = bedCell(eye.xz+ray.xz*t);
        if (g.x<0.0 || g.x>=639.0 || g.y>=639.0 || g.y<0.0) { break; }
        float y = eye.y+a*ray.y;
        if (t>=coarse) {
            vec2 tile = floor(g/16.0);
            coarse = leaveCell(eye,ray,(tile+dir)*16.0,side);
            if (min(y,eye.y+coarse*ray.y)>texelFetch(peakTex,ivec2(tile),0).x+0.0003) {
                a = max(t,coarse);
                continue;
            }
        }
        if (t>=fine) {
            vec2 tile = floor(g/4.0);
            fine = leaveCell(eye,ray,(tile+dir)*4.0,side);
            if (min(y,eye.y+fine*ray.y)>texelFetch(ledgeTex,ivec2(tile),0).x+0.0003) {
                a = max(t,fine);
                continue;
            }
        }
        vec2 cell = floor(g);
        ivec2 i = ivec2(cell);
        float b = max(t,leaveCell(eye,ray,cell+dir,side));
        vec4 h = vec4(texelFetch(bedTex,i,0).x,texelFetch(bedTex,i+ivec2(1,0),0).x,
                      texelFetch(bedTex,i+ivec2(0,1),0).x,texelFetch(bedTex,i+ivec2(1),0).x);
        vec2 start = bedCell(eye.xz+ray.xz*a);
        vec2 chord = (bedCell(eye.xz+ray.xz*b)-start)/(b-a);
        float root = cutPatch(h,start-cell,chord,y,ray.y,b-a);
        if (root < 99.0) { return a+root; }
        a = b;
    }
    return 161.0;
}
float wash(float z) {
    return 0.73+0.159*z+(0.21+0.043*z)*sin(1.23*z-0.11)+0.291*sin(0.614*z+0.71)+0.084*sin(3.23*z+0.27);
}
vec3 boulders(vec3 p, vec3 rd, float d, float t) {
    // The silt at the place, and its slope from both sides of each axis, by one call.
    vec2 e = vec2(0.013+d*0.002,0.0);
    vec4 g = vec4(0.0);
    vec2 rise = vec2(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<5; i++) {
        vec2 at = p.xz;
        if (i==1) { at -= e; }
        if (i==2) { at += e; }
        if (i==3) { at -= e.yx; }
        if (i==4) { at += e.yx; }
        vec4 layer = silt(at);
        if (i==0) { g = layer; }
        if (i==1) { rise.x = layer.x; }
        if (i==2) { rise.x -= layer.x; }
        if (i==3) { rise.y = layer.x; }
        if (i==4) { rise.y -= layer.x; }
    }
    vec2 coord = p.xz+vec2(p.y*0.61);
    float rough = fbm(coord*8.57);
    float grain = noise2(coord*87.32);
    float nick = noise2(coord*249.6);
    float distanceFade = smoothstep(0.002,0.019,d/resolution.y);
    nick = mix(nick,rough,distanceFade*0.87);
    grain = mix(grain,g.w,distanceFade*0.674);
    vec3 n = normalize(vec3(rise.x,e.x*2.0,rise.y)+e.x*vec3(grain-0.48,0.0,nick-0.488));
    vec3 ray = reflect(rd,n);
    float key = sat(dot(n,sun())+0.039);
    float grainLight = sq(0.001+rough+0.023*g.w)*(0.38+0.92*grain+0.491*nick);
    vec3 stone = mix(vec3(0.041,0.008,0.009),vec3(0.257,0.091,0.058),rough);
    stone *= (0.48+0.82*key+0.71*g.z)*grainLight;
    stone += vec3(0.179,0.036,0.009)*key*key*grainLight;
    float glint = pow(sat(dot(ray,sun())),19.0);
    float wet = pow(sat(dot(ray,normalize(vec3(forkX(),0.31,1.0)))),22.0);
    stone += vec3(0.271,0.101,0.204)*flash()*grainLight*(0.31+sq(n.y)*0.691);
    stone += vec3(0.413,0.31,0.321)*(glint+wet*flash())*rain*(0.086+sq(nick));
    float creek = p.x-wash(valley(p.z));
    float bed = abs(creek);
    float drift = noise2(p.xz*vec2(0.69,0.28)+vec2(0.381,0.71));
    float wild = smoothstep(0.232,0.61,drift)*mix(smoothstep(1.3,4.07,valley(p.z)),1.0,viewShift*smoothstep(5.0,12.0,abs(p.x)))*smoothstep(0.16,0.83,bed);
    float flowers = smoothstep(0.461,0.84,grain*0.63+nick*0.54);
    flowers = mix(flowers,smoothstep(0.49,0.88,g.z)*0.61,distanceFade*0.897);
    float band = noise2(p.xz*1.017+vec2(1.029,3.917));
    vec3 gold = mix(vec3(0.91,0.061,0.003),vec3(2.91,1.061,0.039),sq(band));
    vec3 florets = mix(gold,vec3(0.341,0.16,0.753),smoothstep(0.61,0.807,band));
    float grass = wild*smoothstep(0.23,0.63,rough);
    stone += vec3(0.083,0.141,0.021)*grass*(0.13+0.74*grain);
    float colony = smoothstep(0.41,0.62,drift*0.71+band*0.29);
    stone += vec3(0.043,0.121,0.019)*wild*grain*(1.0-colony);
    stone += florets*flowers*wild*blossoms*colony*(2.01+2.41*key);
    float fracture = abs(fract((coord.x-0.47*coord.y)*2.93+1.261*rough+0.11*grain)-0.5);
    float basalt = (1.0-smoothstep(0.073,0.56,bed))*(1.0-g.y);
    stone *= 1.0-0.89*basalt*bell(37.0*fracture);
    stone += vec3(0.69,0.47,0.39)*basalt*(0.17+0.73*flash())*(pow(sat(ray.y),8.0)*sq(grain)+0.23*bell(51.0*(fracture-0.037))*nick);
    if (g.y < 0.001 || rain<0.001) { return desertHaze(stone,d); }
    vec2 stream = vec2(creek*6.7,p.z*31.3);
    float wave = noise2(stream+vec2(0.13*cos(t),0.73*sin(t)));
    float riffle = noise2(2.13*stream+vec2(0.27*sin(t),1.37*cos(2.0*t)));
    float rip = wave+0.49*riffle-0.73;
    vec3 r = reflect(rd,normalize(vec3(0.047*rip,1.0,0.093*rip)));
    float spec = pow(sat(dot(r,normalize(vec3(forkX(),0.31,1.0)))),67.0);
    float sunSpec = pow(sat(dot(r,sun())),61.0);
    vec3 pool = vec3(0.136,0.104,0.168)*(0.17+sq(wave));
    pool += vec3(1.21,0.713,0.911)*flash()*(0.031+2.37*spec)*(0.06+3.78*sq(rip));
    pool += vec3(1.47,0.213,0.071)*(0.23+sq(riffle))*(0.038+1.91*sunSpec);
    pool += vec3(0.91,0.811,0.751)*smoothstep(0.23,0.53,rip)*g.y;
    return desertHaze(mix(stone,pool,g.y*rain),d);
}

vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    float t = tau();
    vec3 eye = station();
    vec3 ray = gaze(uv);
    vec3 origin = eye;
    vec3 direction = ray;
    float scale = reach();
    if (moved) {
        vec2 q = fanCenter();
        vec2 v = inFan(ray.xz);
        origin = vec3(q.x,eye.y/scale,q.y);
        direction = vec3(v.x,ray.y,v.y);
        if (eye.y<silt(eye.xz).x) { return vec4(0.012,0.004,0.009,0.0); }
    }
    float d = basinHit(origin,direction);
    vec3 col = vec3(0.0);
    // The horizon stands alone past the basin and fades in over its far end.
    float open = 1.0;
    if (d < 159.0) {
        col = boulders(eye+ray*(d*scale),ray,d,t);
        d = d*scale;
        if (d <= 34.0*scale) { return vec4(col,d); }
        open = smoothstep(34.0*scale,68.0*scale,d);
    }
    return vec4(mix(col,horizon(eye,ray,t,uv),open),d);
}

void main() { fragColor = draw(v_texCoord); }
