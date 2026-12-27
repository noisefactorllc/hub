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
uniform float umbra;
uniform float storm;
uniform float corona;
uniform float current;
uniform float flux;
uniform float lift;
uniform float mercury;
uniform float roughness;
uniform float dustfall;
uniform float focus;
uniform sampler2D depthTex;
uniform sampler2D debrisTex;
uniform sampler2D fieldTex;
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

float bell(float x) { return exp(-x*x); }
float clockPhase() { return 6.28318530718*fract(time); }

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
float magView() {
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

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
    float t = clockPhase();
    float x = 2.18*(travel-0.5)+0.366*sin(2.0*t);
    float y = 1.614+0.761*(altitude-0.5)+0.053*sin(t*3.0);
    float z = 2.99*(approach-0.5);
    return vec3(x,y,z);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    // Follow the rising basalt beyond the river with a smooth lower bound.
    float radius = length(eye.xz);
    if (radius>20.0) {
        float scale = (20.0+10.0*(radius-20.0)/(radius-10.0))/radius;
        eye.x *= scale;
        eye.z *= scale;
    }
    float bank = abs(eye.x)+2.1;
    float clearance = 1.15+0.93*smoothstep(2.1,14.0,length(eye.xz))*smoothstep(2.21,11.71,bank)
        +2.78*smoothstep(3.1,19.0,bank)*smoothstep(7.71,27.17,abs(eye.z));
    if (eye.y<clearance+0.16) {
        float floorY = clearance+0.0256/(clearance+0.32-eye.y);
        eye.y = mix(eye.y,floorY,smoothstep(0.0,0.11,length(eye-shotEye())));
    }
    if (eye.y>7.0) { eye.y = 7.0+5.0*(eye.y-7.0)/(eye.y-2.0); }
    return eye;
}

vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float up = 1.0-smoothstep(0.62,1.55,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.188);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.032*sin(2.0*t+0.451));
    vec2 yz = turn(vec2(p.y,0.967-0.437*up-0.061*(approach-0.5)),-0.003+0.064*(altitude-0.5)+0.024*cos(t+0.17));
    vec2 xz = turn(vec2(p.x,yz.y),0.127*(travel-0.5)+0.079*up+0.056*sin(t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
float ridge(float d, float w) { return exp(-sq(d/w)); }

vec3 eclipseAxis(float t) {
    return normalize(vec3(0.342+0.026*cos(t),0.332+0.019*sin(t),1.0));
}

float rockYaw(int i, float seed, float t) {
    if (i<15) {
        float angle = float(i)*1.911-0.52+0.271*sin(t+seed*4.6);
        if (i%3==1) { angle += 0.641; }
        return angle;
    }
    if (i>=144) { return seed*5.1+t; }
    return seed*5.1;
}

// Oblique joint planes intersect a narrowed base. Several sizes of
// fracture break their silhouette before the finer ore is shaded.
vec3 intoRock(vec3 p, float id) {
    vec3 q = p;
    float turnB = 0.41*id-0.177;
    q = vec3(turn(p.xy,turnB),p.z);
    q = vec3(q.x,turn(q.yz,0.44*id-0.295));
    return q;
}

float block(vec3 q, float id, int i) {
    if (i < 15) {
        float taper = 0.652;
        if (i%3 == 0) { taper = 0.868; }
        float side = max(abs(q.x)-0.957,abs(q.z+0.211*q.x)-0.684);
        float end = max(abs(0.798*q.x+0.621*q.z)-0.793,abs(0.65*q.x-0.76*q.z)-0.78);
        float y = q.y+0.037*q.x+0.141*q.z;
        y -= 0.039*(0.5-abs(q.x))*sin(7.0*q.z+3.7*q.y);
        float heel = max(0.0,abs(q.x)-0.476);
        y += 0.17*heel;
        side = max(side,0.531*q.x-0.947*q.z-0.723);
        side = max(side,-0.361*q.x-0.892*q.z-0.631);
        float cap = max(y-0.244,-y-0.273);
        if (i%3 == 1) { cap = max(y-0.279,-y-0.371); }
        if (i%3 == 0) { cap = max(y-0.361,-y-0.673); }
        float d = max(max(side,end)-taper*y,cap);
        if (d > 0.161) { return d-0.061; }
        vec2 u = vec2(q.x-0.317*q.y,q.z+q.y*0.511)+vec2(22.0*id);
        float fissure = abs(noise2(vec2(q.x+0.911*q.z,q.y-0.31*q.z)*3.34)-0.427);
        float splinter = 1.0-smoothstep(0.003,0.113,fissure);
        float joint = abs(noise2(u*3.7)-0.56);
        d += 0.174*joint+0.031*noise2(u*9.43)+0.027*splinter-0.043;
        d = max(d,0.837*q.x-0.461*q.y+0.341*q.z-0.747);
        d = max(d,-0.674*q.x+0.391*q.y-0.877*q.z-0.797);
        d = max(d,abs(0.524*q.x+0.664*q.y+0.536*q.z)-0.794);
        return d;
    }
    float d = max(abs(q.y+(0.62*id-0.269)*q.x-0.142*q.z)-0.543,max(abs(q.x)-0.856,abs(q.z)-0.685));
    d = max(d,abs(0.601*q.x-0.797*q.z+0.294*q.y)-0.783);
    d = max(d,abs(0.627*q.z+0.537*q.x+0.537*q.y)-0.692);
    d = max(d,abs(-0.426*q.y+0.824*q.z+0.367*q.x)-0.648);
    if (d > 0.209) { return d-0.093; }
    if (i < 144) {
        vec2 u = vec2(q.x-0.316*q.y,q.z+0.789*q.y);
        float crack = abs(noise2(u*3.49+vec2(id*57.5))-0.497);
        float groove = 1.0-smoothstep(0.003,0.121,crack);
        d += 0.113*groove+0.093*noise2((q.xy+q.yz*0.58)*6.45)-0.067;
        d = max(d,abs(0.67*q.y+0.614*q.z-0.777*q.x)-0.727);
    }
    return d;
}

// A half turn carries the stones and mercury to the rear basin.
// Its channel and magnetic poles use this same world transform.
vec4 rearStone(vec4 item) {
    return vec4(-item.x,item.y,-item.z-2.27,item.w);
}

float spikeDistance(vec3 q) {
    float h = sat((0.769-q.y)/1.427);
    return max(length(q.xz)-0.369*h*h-0.098*h*h*sq(sq(h))-0.003,abs(q.y-0.0555)-0.7135);
}

vec4 obstacles(vec3 ro, vec3 rd, float t, float farD) {
    ivec2 tile = clamp(ivec2(floor(32.0*rd.xy/max(0.00001,rd.z)))+ivec2(48,40),ivec2(0),ivec2(95,79));
    float depth = farD;
    int which = -1;
    vec3 local = vec3(0.0);
    int count = 6;
    int face = 0;
    float motion = 0.0;
    bool moving = rigChanged();
    if (moving) {
        motion = magView();
        count = 12;
        vec3 facing = rd;
        vec3 mag = abs(rd);
        if (mag.x>mag.z && mag.x>=mag.y) {
            facing = rd.zyx;
            face = 2;
        } else if (mag.y>mag.z) {
            facing = rd.xzy;
            face = 4;
        }
        if (facing.z<0.0) { face++; }
        vec2 size = vec2(24.0,26.0);
        vec2 cell = floor((0.5*facing.xy/abs(facing.z)+vec2(0.5))*size);
        tile = ivec2(clamp(cell,vec2(0.0),size-vec2(1.0)));
    }
    for (int layer = 0; layer < count; layer++) {
        int g = layer%6;
        bool rear = layer>=6;
        if (rear && g==2) { continue; }
        int panel = face+6*(layer/6);
        ivec2 cell = tile+ivec2(24*(panel%4),26*(panel/4));
        vec4 bins = texelFetch(fieldTex,cell+ivec2(96*g,0),0);
        if (max(max(bins.x,bins.y),max(bins.z,bins.w))<0.5) { continue; }
        for (int c = 0; c < 4; c++) {
            uint bits = uint(bins[c]);
            for (int j = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                // Extract only occupied slots. Powers of two are exact in a float.
                uint first = bits & (~bits+1u);
                int slot = int(floatBitsToUint(float(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                int i = g*96+c*24+slot;
                vec4 entry = texelFetch(debrisTex,ivec2(0,i),0);
                if (rear) { entry = rearStone(entry); }
                vec3 offset = entry.xyz-ro;
                float mid = dot(rd,offset);
                float r = entry.w;
                if (mid-1.56*r >= depth || r < 0.001) { continue; }
                if (moving) {
                    if (mid+1.56*r<=0.0) { continue; }
                } else if (mid<0.0) { continue; }
                vec3 rel = (rd*mid-offset)/r;
                float rr = dot(rel,rel);
                if (rr > 2.4336 || (i >= 288 && rr > 1.0)) { continue; }
                float seed = hashCell(ivec2(vec2(float(i),1.0)));
                float x = -sqrt(max(0.0,2.4336-rr));
                // Work in local radii measured from closest approach.
                // A camera inside the bounding sphere starts at the eye.
                float startX = (0.00002-mid)/r;
                bool found = false;
                if (i >= 384) {
                    if (rr < 1.0) {
                        x = -sqrt(1.0-rr);
                        if (moving && x<startX) { x = -x; }
                        found = true;
                    }
                } else if (i >= 288) {
                    // The magnetic field narrows the tip of each ferrofluid peak.
                    float radial = rel.x*rd.z-rel.z*rd.x;
                    if (radial*radial > 0.231*dot(rd.xz,rd.xz)) { continue; }
                    x = -sqrt(max(0.0,1.0-rr));
                    float endX = 1.0;
                    if (moving) {
                        endX = min(-x,(depth-mid)/r);
                        x = max(x,startX);
                        if (x>=endX) { continue; }
                    }
                    float signD = 1.0;
                    float prior = x;
                    int steps = 24;
                    if (moving) { steps = 48; }
                    for (int m = 0; m < steps; m++) {
                        float f = spikeDistance(rel+rd*x);
                        if (m==0 && moving && x==startX && f<0.0) { signD = -1.0; }
                        f *= signD;
                        float eps = mix(0.003,0.0007,motion);
                        if (moving && (signD<0.0 || x<startX+0.007)) { eps = 0.0; }
                        if (f<eps) {
                            if (moving && f<0.0) {
                                float end = x;
                                for (int b = 0; b<5; b++) {
                                    float p = (prior+end)*0.5;
                                    if (signD*spikeDistance(rel+rd*p)>0.0) { prior = p; }
                                    else { end = p; }
                                }
                                x = mix(x,(prior+end)*0.5,motion);
                            }
                            found = true;
                            break;
                        }
                        prior = x;
                        x += max(0.0003,f*0.693);
                        if (x>endX) { break; }
                    }
                    // A near-tangent exit can outlast the steps above.
                    // Use the known outer bound only if it brackets the exit.
                    if (!found && signD<0.0 && spikeDistance(rel+rd*endX)>=0.0) {
                        float end = endX;
                        for (int refine = 0; refine<12; refine++) {
                            float p = (prior+end)*0.5;
                            if (spikeDistance(rel+rd*p)<0.0) { prior = p; }
                            else { end = p; }
                        }
                        x = (prior+end)*0.5;
                        found = true;
                    }
                } else {
                    float yaw = rockYaw(i,seed,t);
                    if (rear) { yaw += 3.14159265359; }
                    vec3 base = intoRock(vec3(turn(rel.xz,yaw),rel.y).xzy,seed);
                    vec3 ray = intoRock(vec3(turn(rd.xz,yaw),rd.y).xzy,seed);
                    // Bound the fractured blocks in their own axes.
                    if (i>=15) {
                        vec3 inv = vec3(1.0)/max(abs(ray),vec3(0.000001));
                        vec3 halfBox = inv*vec3(0.939,1.073,0.767);
                        vec3 center = -base*mix(-inv,inv,step(vec3(0.0),ray));
                        vec3 lo = center-halfBox;
                        vec3 hi = center+halfBox;
                        float a = max(lo.x,max(lo.y,lo.z));
                        float b = min(hi.x,min(hi.y,hi.z));
                        if (b<a || mid+r*a>depth) { continue; }
                        x = max(x,a);
                    }
                    float ratio = 0.541;
                    if (i<15) { ratio = 0.433; }
                    float endX = 1.56;
                    if (moving) {
                        endX = min(sqrt(max(0.0,2.4336-rr)),(depth-mid)/r);
                        x = max(x,startX);
                        if (x>=endX) { continue; }
                    }
                    float signD = 1.0;
                    float prior = x;
                    int steps = 64;
                    if (moving) { steps = 80; }
                    for (int m = 0; m < steps; m++) {
                        float d = block(base+x*ray,seed,i);
                        if (m==0 && moving && x==startX && d<0.0) { signD = -1.0; }
                        d *= signD;
                        float eps = mix(0.0025,0.00081,motion);
                        if (moving && (signD<0.0 || x<startX+0.007)) { eps = 0.0; }
                        if (d<eps) {
                            // Refine sign changes on fissured faces rather
                            // than shading a point beyond the surface.
                            if (moving && d<0.0) {
                                float end = x;
                                for (int j2 = 0; j2<5; j2++) {
                                    float p = (prior+end)*0.5;
                                    if (signD*block(base+p*ray,seed,i)>0.0) { prior = p; }
                                    else { end = p; }
                                }
                                x = mix(x,(prior+end)*0.5,motion);
                            }
                            found = true;
                            break;
                        }
                        prior = x;
                        x += max(0.0003,ratio*d);
                        if (x > endX || mid+r*x > depth) { break; }
                    }
                    // A near-tangent exit can outlast the steps above.
                    // Use the known outer bound only if it brackets the exit.
                    if (!found && signD<0.0 && block(base+endX*ray,seed,i)>=0.0) {
                        float end = endX;
                        for (int refine = 0; refine<12; refine++) {
                            float p = (prior+end)*0.5;
                            if (block(base+p*ray,seed,i)<0.0) { prior = p; }
                            else { end = p; }
                        }
                        x = (prior+end)*0.5;
                        found = true;
                    }
                }
                if (found && mid+r*x < depth && (!moving || mid+r*x>0.0)) {
                    depth = mid+r*x;
                    which = i+576*(layer/6);
                    local = rel+rd*x;
                }
            }
        }
    }
    return vec4(local,float(which+1));
}

vec4 draw(vec2 uv) {
    float limit = texelFetch(depthTex,ivec2(uv*vec2(textureSize(depthTex,0))),0).x;
    return obstacles(camera(),viewRay(uv),clockPhase(),limit);
}

void main() { fragColor = draw(v_texCoord); }
