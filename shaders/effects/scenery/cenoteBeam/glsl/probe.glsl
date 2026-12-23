#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
uniform sampler2D rimTex;
uniform sampler2D cellTex;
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
    for (int i = 0; i < 4; i++) {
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
vec2 sunSlope() { return vec2(0.419,0.604); }
vec3 airSun() { return normalize(vec3(sunSlope().x,1.0,sunSlope().y)); }
vec3 underwaterSun() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75019); }
vec3 camera() {
    float t = tau();
    return vec3((drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
vec3 station() {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
}

vec3 sight(vec2 uv) {
    vec3 eye = camera();
    vec3 fwd = normalize(vec3(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.257);
    if (moved) { p *= rigFov(); }
    vec3 axis = normalize(fwd*0.859+p.x*right+p.y*up);
    if (!moved) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
float smin(float a, float b, float k) {
    float h = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
float aperture(vec2 p) {
    vec2 v = (p-vec2(0.391,3.271))*vec2(0.893,0.899);
    float u = v.x/max(0.00001,abs(v.x)+abs(v.y));
    float j = 1024.0*(1.0+u);
    if (v.y<0.0) { j = 1024.0*(3.0-u); }
    vec2 span = texelFetch(rimTex,ivec2(int(j)%4096,0),0).xy;
    return mix(span.x,span.y,fract(j))-length(v);
}
// Stereographic chart for the roof and the entire wraparound wall.
// Continue the chart below the waterline to eliminate a longitude seam.
vec3 shellCoord(vec3 p) {
    return (p-vec3(0.0,1.391,1.401))/vec3(11.91,5.861,12.171);
}
vec2 chart(vec3 q) {
    return vec2(0.5)+q.xz*(0.337/max(0.101,length(q)+q.y));
}
vec3 chartPoint(vec2 uv) {
    vec2 s = (uv-vec2(0.5))/0.337;
    float r = dot(s,s);
    return vec3(0.0,1.391,1.401)+vec3(11.91,5.861,12.171)*vec3(2.0*s.x,1.0-r,2.0*s.y)/(1.0+r);
}


float cellZ(vec2 p, int offsetY) {
    ivec2 ij = ivec2(floor(p))+ivec2(0,offsetY);
    vec4 corners = texelFetch(cellTex,ij,0);
    vec2 f = fract(p);
    return mix(mix(corners.x,corners.y,f.x),mix(corners.z,corners.w,f.x),f.y);
}
float shellZ(vec2 uv) {
    vec2 p = clamp(uv*768.0-vec2(0.5),vec2(0.0),vec2(766.999));
    return cellZ(p,0);
}
float vault(vec3 p) {
    vec3 q = shellCoord(p);
    float shell = 5.861*(1.0-length(vec3(q.x,max(q.y,0.0),q.z)));
    // The rear wall recedes into a sheltered chamber behind the camera.
    shell += 1.021*smoothstep(6.431,8.019,-p.z);
    float trace = shell-shellZ(chart(q));
    if (p.y>3.611 && dot(p.xz,p.xz)<88.0) {
        float hole = aperture(p.xz);
        float chip = 0.143*(noise2(p.xz*2.71+vec2(p.y*1.371))-0.5);
        hole += chip+0.142*(p.y-6.271);
        float edge = min(hole,p.y-3.67);
        trace = -smin(-trace,-edge,0.291);
    }
    return trace;
}

vec2 probeVault(vec3 eye, vec3 ray, float first, float limit) {
    float roof = (7.951-eye.y)/max(0.00001,ray.y);
    if (eye.y>=7.951) {
        roof = 0.0;
        if (ray.y<0.0) { roof = limit+1.0; }
    }
    float d = min(first,roof);
    float nearEdge = limit;
    float last = d;
    vec3 o = shellCoord(eye);
    vec3 v = ray/vec3(11.91,5.861,12.171);
    float vv = dot(v,v);
    float mid = -dot(o,v)/vv;
    vec3 closest = o+mid*v;
    float span = sqrt(max(0.0,(0.449411-dot(closest,closest))/vv));
    float enter = mid-span;
    float leave = mid+span;
    for (int i = 0; i<405; i++) {
        // No relief can enter this inscribed ellipsoid.
        if (d>enter && d<leave) { d = leave; }
        vec3 p = eye+ray*d;
        if (d>=limit) { return vec2(limit,nearEdge); }
        float gap = vault(p);
        if (gap<0.034 && nearEdge>=limit) { nearEdge = d; }
        if (gap<0.0013) {
            for (int k = 0; k<6; k++) {
                float at = 0.5*(last+d);
                if (vault(eye+at*ray)>0.0) { last = at; } else { d = at; }
            }
            return vec2(d,nearEdge);
        }
        if (d>=roof) { return vec2(limit,nearEdge); }
        last = d;
        float stepLen = max(0.0171,mix(0.201,0.691,smoothstep(0.791,2.471,gap))*gap);
        if (p.y>4.57 && gap<1.191) { stepLen = max(0.0031,mix(0.171,0.133,smoothstep(0.16,0.4,gap))*gap); }
        d = min(d+stepLen,roof);
    }
    // A grazing ray may run along a ledge before fully crossing it.
    // Only rays that cleared the roof above can expose open sky.
    return vec2(min(limit,d),nearEdge);
}

// Probe the roof along each camera ray. Finer rays only retrace
// areas where the depth interval spans a silhouette or cavity.
// A moved lens can pass through the rock surrounding this shaft.
// Clip to the air side of the first crossing before tracing the pool.
float entryDistance(vec3 eye, vec3 ray) {
    if (!moved) { return 0.0; }
    if (eye.y<0.0) { return 36.0; }
    float gap = vault(eye);
    if (gap>=0.07) { return 0.0; }
    float hi = 0.0;
    for (int j = 0; j<48; j++) {
        float lo = hi;
        hi += max(0.02,0.6*(0.8-gap));
        if (hi>=36.0) { break; }
        gap = vault(eye+hi*ray);
        if (gap>=0.8) {
            for (int k = 0; k<5; k++) {
                float mid = 0.5*(lo+hi);
                if (vault(eye+mid*ray)>0.8) { hi = mid; }
                else { lo = mid; }
            }
            return hi+0.064;
        }
    }
    return 36.0;
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = leaving();
    vec3 eye = station();
    vec3 ray = sight(uv);
    float skipRock = entryDistance(eye,ray);
    if (skipRock>0.0) {
        eye += skipRock*ray;
        if (skipRock>=36.0 || eye.y<0.0) { return vec4(0.004,0.021,0.024,0.0); }
    }
    float limit = min(36.0,(eye.y+0.026)/max(-ray.y,0.0001));
    vec2 probe = probeVault(eye,ray,0.0,limit);
    float d = probe.x;
    float z = d;
    if (d>=limit) { z = 36.0; }
    // A thin land bridge may pass between adjacent probe rays.
    // Encode the first close approach for the full-resolution march.
    if (probe.y<limit && z>probe.y+0.311) { z = -probe.y; }
    return vec4(z,0.0,0.0,1.0);
}

void main() { fragColor = draw(v_texCoord); }
