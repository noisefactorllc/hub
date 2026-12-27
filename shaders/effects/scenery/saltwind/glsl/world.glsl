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
uniform float sunlight;
uniform float flowers;
uniform float wind;
uniform float clouds;
uniform float chop;
uniform sampler2D townTex;
uniform sampler2D shadeTex;
uniform sampler2D contactTex;
uniform sampler2D sprigBinsTex;
uniform sampler2D sprigsTex;
uniform sampler2D sectorsTex;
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

float wave() { return 6.28318530718*fract(time); }
float gauss(float x) { return exp(-x*x); }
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

float aegeanView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = wave();
    return vec3(0.791*(travel-0.5)+0.121*sin(2.0*t),1.761+0.41*(altitude-0.5)-0.17*(approach-0.5),1.57*(approach-0.5)-0.621);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.5);
    // Follow the staircase below roof height. Above the ridge the
    // view can move freely out over the harbour and across the roofs.
    float highView = smoothstep(9.41,13.37,eye.y);
    float run = max(0.0,abs(eye.z)-1.41);
    float lengthLimit = mix(9.59,5.69,step(0.0,eye.z))+12.31*highView;
    eye.z = sign(eye.z)*(min(1.41,abs(eye.z))+run/(1.0+run/lengthLimit));
    float sideRun = max(0.0,abs(eye.x)-0.52);
    float halfLane = mix(0.16,0.18,step(0.0,eye.x))+15.32*highView;
    eye.x = sign(eye.x)*(min(0.52,abs(eye.x))+sideRun/(1.0+sideRun/halfLane));
    float rise = 0.146*max(0.0,-2.38-eye.z);
    eye.y = max(1.06+rise,eye.y);
    return eye;
}
vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,1.31*resolution.x);
    if (rigChanged()) { film *= rigFov(); }
    float narrow = 1.0-smoothstep(0.7,1.47,resolution.x/resolution.y);
    float t = wave();
    vec2 p = turn(film,0.009*cos(2.0*t));
    vec2 yz = turn(vec2(p.y,0.913-0.071*narrow),0.052+0.033*sin(t-0.9)-0.063*narrow);
    vec2 xz = turn(vec2(p.x,yz.y),0.227+0.033*cos(t)+0.051*sin(2.0*t)-0.101*narrow);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 windmill(int k) {
    if (k==0) { return vec3(0.079,0.23,14.31); }
    if (k==1) { return vec3(-7.71,-0.51,26.71); }
    return vec3(-21.17,-1.17,41.17);
}
vec3 sunshine() { return normalize(vec3(-0.871,0.713,-0.239)); }
float side(float z) { return -2.91-0.591*z+0.971*sin(0.391*z); }

float millShade(vec3 p, int j) {
    float id = float(j);
    float yaw = 0.731+0.085*sin(id*3.71);
    vec3 axis = vec3(-sin(yaw),0.0,-cos(yaw));
    vec3 across = vec3(cos(yaw),0.0,-sin(yaw));
    vec3 hub = windmill(j)+vec3(0.0,3.691,0.0)+2.41*axis;
    vec3 sun = sunshine();
    float depth = dot(hub-p,axis)/dot(sun,axis);
    if (depth<=0.0) { return 1.0; }
    vec3 r = p+depth*sun-hub;
    float t = wave();
    float angle = (1.0+step(0.5,id))*t+0.47*id+0.891*wind+0.113*sin(t*3.0+id);
    vec2 u = turn(vec2(dot(r,across),r.y)/3.091,-angle);
    if (length(u)>1.037) { return 1.0; }
    if (length(u)<0.057) { return 0.11; }
    float sector = floor(atan(u.y,u.x)/0.523598776);
    vec2 v = turn(u,-sector*0.523598776);
    float spar = min(v.y,0.5*v.x-0.8660254*v.y);
    float panel = min(v.y-0.011,0.339*(v.x-0.117)-v.y-0.031);
    float edge = min(panel,0.891-v.x-0.26794919*v.y);
    return 1.0-0.73*max(smoothstep(-0.011,0.011,edge),1.0-smoothstep(0.0,0.019,spar));
}

float portal(vec2 xy) {
    float door = length(vec2(xy.x+0.117,max(0.0,xy.y-1.37)))-0.59;
    float glass = max(abs(xy.x-1.349)-0.397,abs(xy.y-1.317)-0.591);
    return max(min(door,glass),-xy.y);
}

float pottery(vec3 p) {
    float radial = length(p.xz);
    float y = p.y;
    float r = 0.111+0.089*sqrt(sat(1.0-sq((y+0.041)/0.371)));
    r -= 0.071*smoothstep(0.131,0.271,y);
    float jar = max(radial-r,max(-y-0.377,y-0.339));
    jar = max(jar,min(0.079-radial,y-0.191));
    float lip = length(vec2(radial-0.091,y-0.337))-0.023;
    vec2 ear = turn(p.xz,0.571);
    float loopRing = length(vec2(length(vec2(abs(ear.y)-0.179,p.y-0.179))-0.077,ear.x))-0.019;
    return min(loopRing,min(lip,jar));
}

// The drum, thatched roof and pots use the same clipped conic section.
float section(vec3 start, vec3 dir, vec3 extent, float taper, float top) {
    float h = 0.5*(1.0+start.y/extent.y);
    float r = extent.x*(1.0-taper*h);
    float dr = -0.5*extent.x*taper*dir.y/extent.y;
    float a = dot(dir.xz,dir.xz)-dr*dr;
    float b = dot(start.xz,dir.xz)-r*dr;
    float c = dot(start.xz,start.xz)-r*r;
    float disc = b*b-a*c;
    if (disc<0.0) { return 1000.0; }
    float t = c/(-b+sqrt(disc)+0.0000001);
    if (t<top-0.0001) {
        vec3 p = start+top*dir;
        float cap = r+top*dr;
        if (dot(p.xz,p.xz)>cap*cap) { return 1000.0; }
        return top;
    }
    return t;
}
// Split a stratum with oblique joints and a battered crown.
// Each opposing plane pair narrows the same ray interval.
vec3 cragFrame(vec3 p, float key) {
    vec2 q = turn(p.xz,0.309+key*3.19);
    return vec3(q.x+p.y*(key-0.47)*0.38,p.y+0.131*q.x-0.097*q.y,q.y+p.y*0.12);
}
vec3 joints(vec3 h) {
    return vec3(h.x*0.57+h.z,h.x-h.z*0.659,h.y+0.17*h.z+0.231*h.x);
}
vec2 facets(vec3 p, vec3 d, vec3 e, vec2 span) {
    vec3 inv = (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.000001));
    vec3 a = (-e-p)*inv;
    vec3 b = (e-p)*inv;
    vec3 lo = min(a,b);
    vec3 hi = max(a,b);
    return vec2(max(span.x,max(max(lo.x,lo.y),lo.z)),min(span.y,min(min(hi.x,hi.y),hi.z)));
}
float cut(vec3 p, float key) {
    vec3 a = cragFrame(p,key);
    vec3 b = max(abs(a)-vec3(0.673,0.949,0.741),abs(joints(a))-vec3(0.739,0.739,0.911));
    vec3 q = max(abs(p)-vec3(1.0),b);
    float plane = max(max(q.x,q.y),q.z);
    // Fractures penetrate on intersecting bedding and cross-joint
    // planes. Neither noise projection runs along a cliff face.
    vec3 r = a*vec3(3.71,6.19,3.27)+vec3(31.91,4.41,17.23)*key;
    float band = noise2(r.xy+vec2(0.43,-0.29)*r.z);
    float split = noise2(r.zy+vec2(-0.83,0.37)*r.x+vec2(band));
    float seam = abs(noise2(r.xz*1.73+vec2(0.81,-0.97)*r.y+vec2(0.79*split))-0.51);
    float wash = 0.11*band+0.081*split+0.119*(1.0-smoothstep(0.009,0.141,seam));
    return plane+wash+0.003;
}

float crag(vec3 o, vec3 d, float key, vec2 span) {
    vec3 a = cragFrame(o,key);
    vec3 b = cragFrame(d,key);
    vec2 h = facets(a,b,vec3(0.673,0.949,0.741),span);
    vec2 j = facets(joints(a),joints(b),vec3(0.739,0.739,0.911),h);
    if (j.x>=j.y) { return span.y; }
    // Clip the convex hull first. Intersect the broken planes
    // inside it for both the camera ray and the sunlight.
    float t = j.x;
    float stepD = min((j.y-j.x)/14.0,0.047/max(0.000001,length(d)));
    for (int i = 0; i<72; i++) {
        float start = t;
        t += stepD;
        if (t>=j.y) { break; }
        if (cut(o+d*t,key)<=0.0) {
            for (int bisection = 0; bisection<4; bisection++) {
                float mid = (t+start)*0.5;
                if (cut(o+d*mid,key)>0.0) { start = mid; } else { t = mid; }
            }
            return t;
        }
    }
    return span.y;
}

float grid(vec2 p, float width) {
    vec2 f = abs(fract(p)-vec2(0.5));
    return smoothstep(0.5-width,0.5,max(f.x,f.y));
}
vec3 plaster(vec3 p, vec3 n, vec3 c, float v, float t) {
    vec2 uv = p.xz+vec2(p.y*0.71,p.y*1.91);
    float grit = noise2(uv*117.0);
    float pit = fbm(uv*16.71);
    float dirt = pow(sat(1.07-pit),7.31);
    float cavity = smoothstep(0.57,0.731,v);
    return c*(1.119-0.83*dirt-0.39*cavity+0.31*(grit-0.5)-0.11*pit);
}

vec3 trunk(float id, float u) {
    float root = 3.531+4.111*id;
    float z = root+0.113*sin(17.0*u+id)+0.391*u*u;
    float x = 1.077-0.171*u-0.11*cos(11.47*u+id);
    return vec3(x,3.191*u-0.391-0.47*id,z);
}

vec3 branch(float layer, float u) {
    float t = wave();
    float id = max(0.0,floor(layer/8.0)-2.0);
    float az = layer*2.399+0.371*cos(t+layer*7.3);
    float h = 0.69+0.271*hashCell(ivec2(vec2(layer,73.0)));
    vec3 a = trunk(id,h);
    vec3 b = vec3(1.09+0.17*sin(az),2.831+0.43*sin(1.71*layer)-0.471*id,3.491+1.511*cos(az)+4.111*id);
    vec3 curve = vec3(0.071*sin(az*3.1+u*5.1),0.13*cos(az+u*2.1),0.061*sin(az));
    return mix(a,b,u)+u*(1.0-u)*3.71*curve;
}

// Project the same wind-bent sprigs and bracts as the camera sees.
// Keep the window reveals, shutters and woody stems in the light path.
float vineShadow(vec3 receiver) {
    vec3 ray = sunshine();
    vec2 slope = receiver.yz-receiver.x*ray.yz/ray.x;
    ivec2 tile = ivec2(floor((slope+vec2(0.5,1.0))*vec2(10.0,2.5)));
    if (tile.x<0 || tile.x>=64 || tile.y<0 || tile.y>=48) { return 1.0; }
    tile.y += 48;
    float z = 2.731;
    float visibility = 1.0;
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001));
    vec2 occupied = texelFetch(sectorsTex,tile,0).xy;
    uint lowMask = uint(occupied.x);
    uint highMask = uint(occupied.y);
    for (int groupIndex = 0; groupIndex<33; groupIndex++) {
        if ((lowMask|highMask)==0u) { break; }
        int g = 0;
        if (lowMask!=0u) {
            g = int(floatBitsToUint(float(lowMask & (~lowMask+1u)))>>23u)-127;
            lowMask &= lowMask-1u;
        } else {
            g = 17+int(floatBitsToUint(float(highMask & (~highMask+1u)))>>23u)-127;
            highMask &= highMask-1u;
        }
        vec4 words = texelFetch(sprigBinsTex,tile+ivec2(g*64,0),0);
        for (int i = 0; i<4; i++) {
            uint bits = uint(words[i]);
            for (int j = 0; j<20; j++) {
                if (bits==0u) { break; }
                int k = g*80+20*i+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 o = texelFetch(sprigsTex,ivec2(k,0),0);
                vec4 e = texelFetch(sprigsTex,ivec2(k,1),0);
                if (g==8 && k<704) { continue; }
                o = vec4(o.xyz+camera()-receiver,o.w);
                float dist = 0.0;
                float contact = 1.0;
                if (g<7 || g>=11) {
                    vec3 pos = o.xyz;
                    float size = min(e.x,min(e.y,e.z));
                    float a = e.w*81.11+0.12*sin(wave()+float(k));
                    float lift = 1.47*fract(17.71*e.w)-0.41;
                    vec3 stalk = normalize(vec3(cos(a),lift,sin(a)));
                    vec3 right = vec3(-sin(a),0.0,cos(a));
                    vec3 up = cross(stalk,right);
                    bool bloom = o.w>0.47-0.21*(flowers-0.57);
                    float gap = dot(stalk,ray);
                    if (abs(gap)<0.0001) { continue; }
                    dist = dot(stalk,pos)/gap;
                    if (dist>=z || dist<0.01) { continue; }
                    vec3 rel = (dist*ray-pos)/size;
                    vec2 xy = vec2(dot(rel,right),dot(rel,up));
                    if (dot(xy,xy)>1.0) { continue; }
                    vec2 uv = xy;
                    float shape = abs(xy.y)*2.36+sq(xy.x);
                    if (bloom) {
                        float b = 0.0;
                        if (dot(xy,xy)>0.000001) { b = atan(xy.y,xy.x); }
                        float sector = floor(0.5+b*0.477464829);
                        uv = turn(xy,-sector*2.094395102);
                        shape = sq((uv.x-0.422)*1.8)+sq(uv.y*3.31);
                    }
                    if (shape>1.0) { continue; }
                    contact = (1.0-smoothstep(0.63,1.0,shape))*(0.39+0.41*abs(gap));
                } else if (g==7 || g>=9) {
                    float id = floor(float(k-560)/20.0);
                    float u = float(k%20)*0.05;
                    vec3 a = trunk(id,u)-receiver;
                    vec3 b = trunk(id,u+0.05)-receiver;
                    float radius = 0.061-0.031*u;
                    if (g>=9) {
                        float layer = floor(float(k-720)/4.0);
                        float w = 0.25*float(k%4);
                        a = branch(layer,w)-receiver;
                        b = branch(layer,w+0.25)-receiver;
                        radius=0.021-0.011*w;
                    }
                    vec3 dir = b-a;
                    vec3 axis = dir-ray*dot(dir,ray);
                    float along = sat(-dot(a,axis)/max(0.00001,dot(axis,axis)));
                    vec3 p = mix(a,b,along);
                    vec3 q = ray*dot(ray,p)-p;
                    float disc = radius*radius-dot(q,q);
                    if (disc<0.0) { continue; }
                    dist = dot(ray,p)-sqrt(disc);
                    contact = 0.87*smoothstep(0.0,0.61,disc/(radius*radius));
                } else {
                    vec3 lo = (o.xyz-e.xyz)*inv;
                    vec3 hi = (o.xyz+e.xyz)*inv;
                    vec3 entry = min(lo,hi);
                    vec3 leave = max(lo,hi);
                    dist = max(entry.x,max(entry.y,entry.z));
                    if (dist>min(leave.x,min(leave.y,leave.z))) { continue; }
                }
                if (dist>=z || dist<=0.011) { continue; }
                visibility *= 1.0-contact;
                if (visibility<0.02) { return 0.0; }
            }
        }
    }
    return visibility;
}

float townVisibility(vec3 p, int selfId, int page) {
    vec3 sun = sunshine();
    vec2 tile = (p.yz-p.x*sun.yz/sun.x+vec2(14.0,7.0))*vec2(4.0,2.0);
    if (page>0) {
        tile = (p.yz-p.x*sun.yz/sun.x+vec2(24.0,48.0))/vec2(0.5,0.75);
    }
    if (min(tile.x,tile.y)<0.0 || max(tile.x,tile.y)>95.99) { return 1.0; }
    vec3 inv = vec3(1.0)/sun;
    vec3 q = p-camera();
    float visibility = 1.0;
    for (int sector = page; sector<page+4; sector++) {
        vec4 words = texelFetch(shadeTex,ivec2(tile)+ivec2(96*sector,0),0);
        for (int i = 0; i<4; i++) {
            uint bits = uint(words[i]);
            for (int j = 0; j<20; j++) {
                if (bits==0u) { break; }
                int k = 80*sector+20*i+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                if (k==selfId || (selfId>=30 && selfId<35 && ((k>=116 && k<136) || (k>=304 && k<320)))) { continue; }
                vec4 base = texelFetch(townTex,ivec2(k,0),0);
                vec3 e = texelFetch(townTex,ivec2(k,1),0).xyz;
                vec3 rel = base.xyz-q;
                vec3 a = (rel-e)*inv;
                vec3 b = (rel+e)*inv;
                vec3 low = min(a,b);
                vec3 high = max(a,b);
                float t = max(0.011,max(low.x,max(low.y,low.z)));
                float endT = min(high.x,min(high.y,high.z));
                if (t>endT) { continue; }
                int kind = int(base.w);
                if (kind==3 || kind==4) {
                    t = section(-rel,sun,e,mix(0.167,0.977,step(3.5,base.w)),t);
                    if (t>endT) { continue; }
                    visibility=0.0;
                } else if (kind==6) {
                    if (crag(-rel/e,sun/e,texelFetch(townTex,ivec2(k,1),0).w,vec2(t,endT))<endT) { return 0.0; }
                } else if (kind==9 || kind==7 || kind==10) {
                    vec3 d = sun/e;
                    vec3 start = rel/e;
                    float s = dot(start,d)/dot(d,d);
                    vec3 foot = start-d*s;
                    float size = dot(foot,foot);
                    if (size>1.0 || s<0.0) { continue; }
                    if (kind==9) {
                        float mottling = noise2((foot.yz+vec2(foot.x))*9.71+vec2(0.17*sin(wave())));
                        size += 0.97*(mottling-0.31);
                    }
                    visibility *= smoothstep(0.47,1.0,size);
                } else {
                    visibility *= 1.0-smoothstep(0.0,0.027+0.037*t,endT-t);
                }
                if (visibility<0.017) { return 0.0; }
            }
        }
    }
    return visibility;
}
float shadeAt(vec3 p, int selfId) {
    float light = townVisibility(p,selfId,0);
    float motion = aegeanView();
    if (selfId>=320) { motion = 1.0; }
    if (motion<=0.0 || light<=0.0) { return light; }
    return light*mix(1.0,townVisibility(p,selfId,4),motion);
}
vec3 townColor(vec3 ray, vec2 hit) {
    int k = int(hit.y);
    vec4 core = texelFetch(townTex,ivec2(k,0),0);
    int kind = int(core.w);
    vec4 data = texelFetch(townTex,ivec2(k,1),0);
    vec3 e = data.xyz;
    vec3 p = camera()+ray*hit.x;
    vec3 loc = ray*hit.x-core.xyz;
    vec3 unit = loc/e;
    vec3 margin = e-abs(loc);
    vec3 n = normalize((2.0*step(vec3(0.0),loc)-vec3(1.0))*max(vec3(0.057)-margin,vec3(0.0))+vec3(0.0000001));
    vec3 base = vec3(1.0,0.941,0.831);
    float ao = 1.0;
    float shadow = 1.0;
    vec2 q = vec2(p.x+p.z,p.y);
    float v = fbm((q+vec2(0.711*p.z))*2.19);
    bool rearDoor = k>=356 && k<360;
    if (kind==0) {
        vec2 uv = p.xz*vec2(1.491,1.81488)+vec2(0.37*hit.y,0.31);
        uv += vec2(0.171*v);
        float split = fbm(p.xz*13.731);
        uv += vec2(0.13*split);
        float edge = grid(uv,0.044);
        float key = hashCell(ivec2(floor(uv)));
        base = mix(vec3(0.24,0.21,0.17),vec3(0.719,0.671,0.571),key);
        base *= 0.49+0.47*v+0.411*split;
        n = normalize(n+vec3(0.31*(split-0.49),0.0,0.171*(v-0.5)));
        vec2 tileP = p.xz*3.371+vec2(0.19,0.17);
        float slot = hashCell(ivec2(floor(tileP)));
        vec2 petal = turn(fract(tileP)-vec2(0.49),slot*21.17);
        float mark = 1.0-smoothstep(0.103,0.139,length(petal*vec2(1.71,0.91)));
        base = mix(base,vec3(0.97,0.011,0.091),mark*smoothstep(0.39,0.81,slot)*smoothstep(-0.39,1.1,p.x));
        base = mix(base,vec3(0.641,0.591,0.531),edge);
        ao *= 0.53+0.47*smoothstep(0.071,0.371,min(p.x+1.0,1.49-p.x));

    } else if (kind==1) {
        vec2 blocks = vec2(p.z+0.87*p.x,p.y+0.091*v);
        if (n.y>0.57) { blocks = p.xz; }
        vec2 courses = blocks*vec2(1.71,3.41);
        courses.x += floor(courses.y)*0.57;
        float joint = grid(courses+vec2(0.19*fbm(blocks*9.71)),0.046);
        float worn = fbm(blocks*4.31);
        float mortar = smoothstep(0.29,0.67,worn-0.23*joint);
        base = mix(vec3(0.49,0.349,0.217),base,mortar);
        n = normalize(n+0.219*vec3(worn-0.57,joint-0.071,v-0.67));
        base *= 1.0-0.19*joint-0.23*pow(sat(v+0.19),4.71);
        ao *= 0.61+0.39*smoothstep(-1.0,0.631,loc.y);
    } else if (kind==2 || kind==3) {
        if (kind==3) {
            n = normalize(vec3(loc.x,0.113,loc.z));
            ao *= 1.0-0.41*smoothstep(0.831,1.0,unit.y);
        }
        if (n.y<0.5 || (((k>=30 && k<35) || rearDoor) && loc.x+e.x<0.25)) {
            float x = loc.x;
            if (abs(n.x)>0.57 || (((k>=30 && k<35) || rearDoor) && loc.x+e.x<0.25)) { x=loc.z; }
            float y = loc.y+1.89;
            if (kind==2) { y = loc.y-e.y+2.777; }
            if (k>=30 && k<35) { y=p.y+0.31+0.37*float(k-30); }
            if (rearDoor) { y = p.y-0.264-0.146*(0.55+4.11*float(k-356)); }
            float wood = noise2(vec2(x*61.0,y*3.917));
            float door = length(vec2(x+0.117,max(0.0,y-1.371)))-0.591;
            float windowD = max(abs(x-1.349)-0.397,abs(y-1.317)-0.591);
            float inset = min(door,windowD);
            float depth = loc.x+e.x;
            bool arch = (k>=30 && k<35) || rearDoor;
            float recess = 0.241;
            if (x>0.87) { recess = 0.064; }
            bool reveal = arch && depth>0.0001 && depth<recess-0.0001;
            if (reveal) {
                vec2 xy = vec2(x,y);
                vec2 h = vec2(0.0041,0.0);
                n = normalize(vec3(-0.017,portal(xy-h.yx)-portal(xy+h.yx),portal(xy-h)-portal(xy+h))*vec3(0.019,1.0,1.0));
                ao *= 1.0-0.43*smoothstep(0.0,0.241,depth);
            } else if (inset<0.0 && y>0.0) {
                if (arch) { n=vec3(-1.0,0.0,0.0); }
                if (arch && portal(vec2(x,y)+sunshine().zy*(recess/abs(sunshine().x)))>0.0) { shadow=0.0; }
                base = vec3(0.023,0.191,0.411)*(0.59+0.571*wood);
                float stripe = fract((x+0.117)*8.47);
                float groove = smoothstep(0.03,0.079,stripe);
                base *= 0.17+0.83*groove;
                base += vec3(0.117,0.219,0.379)*(1.0-smoothstep(0.071,0.19,stripe))*groove;
                float scar = fbm(vec2(x*36.0,y*11.0));
                base = mix(base,vec3(0.43,0.331,0.211),smoothstep(0.68,0.79,scar)*wood);
                if (door<0.0) {
                    float fitting = length(vec2(x+0.479,y-0.819));
                    if (abs(fitting-0.069)<0.013 || length(vec2(x+0.479,y-0.891))<0.031) {
                        base=vec3(0.111,0.063,0.023)*(0.59+2.71*step(0.069,fitting));
                    }
                }
                if (windowD<0.0) {
                    vec2 pane = vec2(x-1.349,y-1.317);
                    vec2 dist = abs(pane);
                    float muntin = min(dist.x-0.028,abs(dist.y-0.193)-0.023);
                    float frame = min(-windowD-0.037,muntin);
                    vec3 reflected = reflect(ray,n);
                    float horizon = smoothstep(-0.12,0.13,reflected.y+0.159*reflected.z);
                    vec3 glass = mix(vec3(0.009,0.021,0.031),vec3(0.086,0.19,0.31),horizon);
                    glass *= (0.27+0.63*wood+0.43*sq(1.0-abs(dot(ray,n))));
                    glass += vec3(0.037,0.039,0.041)*(1.0-smoothstep(0.01,0.11,abs(pane.x-0.18*pane.y+0.13)));
                    base = mix(vec3(0.271,0.431,0.571)*(0.79+wood),glass,smoothstep(0.0,0.009,frame));
                    base *= 0.53+0.47*smoothstep(-0.019,0.033,abs(frame));
                }
                ao *= 0.39+0.611*smoothstep(0.019,0.111,-inset);
            }
            if (inset>=0.0 && inset<0.131) { base *= 1.11; }
            ao *= 0.411+0.589*smoothstep(-0.21,0.571,y);
        }
    } else if (kind==4) {
        n = normalize(vec3(loc.x,max(0.01,length(loc.xz))*1.431,loc.z));
        vec2 rad = loc.xz/max(0.0001,length(loc.xz));
        float stubble = 0.61*noise2(rad*211.0)+0.39*noise2(rad*83.0+vec2(0.42*p.y));
        n = normalize(n+vec3(stubble-0.5,stubble-0.5,0.0)*0.391);
        float straw = sat(0.19+0.77*stubble+0.34*v);
        float line = fract(4.1*loc.y+0.13*v);
        base = vec3(0.31,0.159,0.061)*straw*(0.31+0.69*smoothstep(0.0,0.19,line));
    } else if (kind==5) {
        vec2 uv = q*vec2(1.917,3.419);
        uv.x += floor(uv.y)*0.431;
        float block = grid(uv+vec2(v*0.21),0.11);
        base = vec3(0.61,0.47,0.331)*(0.33+0.61*v+0.37*hashCell(ivec2(floor(uv)))+0.411*block);
    } else if (kind==6) {
        vec3 d = vec3(0.0091,0.0,0.0);
        n = normalize(vec3(cut(unit+d,data.w)-cut(unit-d,data.w),cut(unit+d.yxz,data.w)-cut(unit-d.yxz,data.w),cut(unit+d.zyx,data.w)-cut(unit-d.zyx,data.w))/e+vec3(0.000001));
        vec2 slope = p.xz+p.y*vec2(0.637,0.431);
        vec2 ledge = p.zy+vec2(0.78,-0.21)*p.x;
        float block = fbm(ledge*vec2(2.71,3.13));
        float grit = fbm(slope*vec2(9.31,17.31)+vec2(1.19*block));
        float chips = noise2(ledge*vec2(91.7,83.1));
        float flake = noise2(slope*vec2(103.1,71.7));
        float vein = abs(fract(ledge.y*2.71+1.91*block+0.37*grit)-0.5);
        float cleft = smoothstep(0.009,0.137,vein);
        float tone = sat(0.91*block-0.191+0.51*grit);
        float wetLine = smoothstep(-6.93,-5.83,p.y+block*0.73);
        base = mix(vec3(0.054,0.048,0.059),vec3(0.461,0.351,0.299),tone);
        base *= (0.49+0.51*cleft)*(0.18+0.79*grit+0.47*flake+0.31*chips);
        base *= 0.39+0.61*wetLine;
        float lichen = smoothstep(0.54,0.71,block*0.51+0.31*grit+0.171*chips);
        base = mix(base,vec3(0.157,0.153,0.039)*(0.197+1.13*flake),lichen*wetLine*sat(n.y));
        vec3 coreN = n;
        n = normalize(n+1.17*vec3(0.64*grit+0.36*chips-0.49,0.57*flake+0.43*block-0.47,0.6*chips+0.4*grit-0.51));
        float overhang = cut(unit+0.18*coreN/e,data.w);
        ao *= 0.43+0.57*smoothstep(0.0,0.11,overhang);
        for (int kSun = 1; kSun<=4; kSun++) {
            float z = float(kSun);
            float clearance = cut(unit+(0.018*coreN+0.043*z*z*sunshine())/e,data.w);
            shadow = min(shadow,0.131+0.869*smoothstep(-0.011,0.021,clearance));
        }
    } else if (kind==10) {
        n = normalize(vec3(0.0,unit.y/e.y,unit.z/e.z)+vec3(0.000001));
        if (abs(unit.x)>0.999) { n = vec3(2.0*step(0.0,unit.x)-1.0,0.0,0.0); }
        base = mix(vec3(0.031,0.21,0.61),base,step(0.367,data.w));
        base *= 0.69+0.33*v;
    } else if (kind==7) {
        vec3 h = vec3(0.0031,0.0,0.0);
        n = normalize(vec3(pottery(loc+h)-pottery(loc-h),pottery(loc+h.yxz)-pottery(loc-h.yxz),pottery(loc+h.zyx)-pottery(loc-h.zyx))+vec3(0.000001));
        ao *= smoothstep(-0.01,0.23,length(loc.xz)+0.19*(1.0-unit.y));
        float weather = fbm(vec2(q.x*11.17,q.y*11.17));
        float wear = smoothstep(0.61,0.79,weather-0.311*unit.y);
        base = mix(vec3(0.491,0.149,0.031)*(0.51+0.79*v),vec3(0.71,0.53,0.39),wear*0.691);
        if (n.y< -0.71 && loc.y>0.19) { ao*=0.31; }
        base *= 0.939+0.061*sin(p.y*149.31);
    } else if (kind==8) {
        base = vec3(0.189,0.097,0.047)*(0.57+0.631*fbm(vec2(13.71*p.y,p.x-p.z)));
    } else if (kind==9) {
        vec2 foliage = vec2(loc.z-loc.x*0.97,loc.y+0.31*loc.z);
        float leaf = noise2(foliage*31.71);
        float split = noise2(foliage*13.3);
        float vein = noise2(foliage*vec2(67.0,49.0));
        float head = fbm(foliage*7.31)+0.39*split-0.191;
        float blossom = smoothstep(0.457,0.571,head+0.31*(flowers-0.5));
        if (k>=304) { blossom = 0.0; }
        n = normalize(unit/e+vec3(leaf-0.41,0.39*sin(leaf*21.0),leaf-0.57));
        base = mix(vec3(0.091,0.127,0.017),vec3(1.61,0.013,0.31),blossom);
        base *= sq(0.31+leaf)*sq(0.391+split)*1.431;
        base += vec3(0.17,0.031,0.051)*vein*leaf;
        ao *= 0.39+0.61*sat(length(unit));
    }
    base = plaster(p,n,base,v,hit.x);
    if (kind==1 || kind==2 || kind==3 || kind==5) {
        vec2 proj = vec2(p.x*0.971-p.z,p.y+0.57*p.z*abs(n.y));
        float patina = fbm(proj*11.917);
        float chipped = fbm(proj*3.791+vec2(0.81*patina));
        float grime = 1.0-smoothstep(0.0,0.91,p.y+0.131*p.z);
        float pits = smoothstep(0.631,0.771,chipped+0.049*grime)*0.731;
        base = mix(base,vec3(0.391,0.291,0.191)*sq(0.431+patina),pits);
        float rim = smoothstep(0.661,0.731,chipped+0.073*grime);
        base *= 1.0+0.27*(rim-pits)-0.071*grime;
        float grain = noise2(proj*137.71);
        n = normalize(n+vec3(patina-0.5,grain-0.5,chipped-0.5)*(0.171+0.39*pits));
    }
    if (kind==3) {
        float seam = noise2(vec2(2.73*(p.x+p.z),p.y*9.0));
        float wear = fbm(vec2((p.x-p.z)*2.41,p.y*3.51))+0.31*(v-0.49);
        float flake = smoothstep(0.591,0.73,wear+0.19*(seam-0.53));
        base *= 1.0-0.57*flake;
        float gauge = abs(loc.y-1.421);
        float notch = max(gauge-0.241,abs(loc.x+0.43)-0.17);
        if (notch<0.061 && loc.z<0.0) {
            base = mix(vec3(0.017,0.029,0.047),vec3(0.391,0.231,0.121),smoothstep(-0.057,-0.031,notch));
        }
    }
    // Set a pair of weathered louvres into the return wall. The
    // opening casts its own shadow onto the wood below the lintel.
    if (k==30 && loc.x+e.x<0.101 && aegeanView()>0.0) {
        vec2 pane = p.zy-vec2(-0.083,1.831);
        vec2 size = vec2(0.471,0.607);
        vec2 rim = size-abs(pane);
        float edge = min(rim.x,rim.y);
        if (edge> -0.081) {
            float motion = aegeanView();
            float inset = 0.089*motion;
            vec2 sunHit = pane+sunshine().zy*inset/max(0.031,-sunshine().x);
            float light = smoothstep(-0.017,0.007,min(size.x-abs(sunHit.x),size.y-abs(sunHit.y)));
            float rail = min(min(rim.x,rim.y),abs(pane.x)+0.017);
            float weather = fbm(pane*vec2(87.0,9.17));
            float slat = fract((pane.y+0.013)*14.91);
            float slats = smoothstep(0.053,0.056,rail);
            float tilt = mix(1.0,0.43+0.51*slat+0.39*exp(-sq(12.0*(slat-0.83))),slats);
            vec3 paint = vec3(0.021,0.149,0.327)*(0.56+0.89*weather);
            float wear = noise2(pane*vec2(23.17,61.71))+0.57*weather;
            paint = mix(paint,vec3(0.41,0.261,0.139),smoothstep(1.109,1.277,wear));
            paint *= tilt*(0.41+0.59*light)*(0.48+0.52*smoothstep(0.001,0.006,abs(pane.x)));
            float hinge = max(abs(abs(pane.y)-0.391)-0.024,abs(rim.x-0.086)-0.083);
            float pin = length(vec2(rim.x-0.114,abs(pane.y)-0.391));
            paint = mix(paint,vec3(0.023,0.031,0.041)+vec3(0.21,0.119,0.049)*exp(-sq(pin*91.0)),1.0-smoothstep(-0.002,0.002,hinge));
            float recess = smoothstep(inset-0.002,inset,loc.x+e.x);
            vec3 reveal = base*(0.47+0.49*light);
            vec3 timber = mix(reveal,paint,recess);
            float sill = smoothstep(-0.081,-0.074,edge);
            vec3 trim = vec3(0.141,0.329,0.61)*(0.57+weather);
            base = mix(base,mix(trim,timber,smoothstep(-0.001,0.001,edge)),motion*sill);
        }
    }
    if (kind==3 || kind==4) { shadow *= millShade(p,(k-35)/2); }
    if (kind==5) { shadow *= millShade(p,k-41); }
    if (kind==0 && p.z>8.311 && p.z<11.73) {
        float slat = fract((p.z-0.781)*7.31);
        shadow *= 0.411+0.589*smoothstep(0.731,0.91,slat);
        ao *= 0.61+0.391*smoothstep(8.39,10.41,p.z);
    }
    float lambert = sat(dot(n,sunshine()));
    if (lambert>0.0) { shadow *= shadeAt(p,k); }
    if (((k>=30 && k<35) || rearDoor) && lambert>0.0) { shadow *= vineShadow(p); }
    if (kind==0) { shadow = 0.091+0.909*shadow; }
    vec3 sun = vec3(2.47,1.711,1.117)*lambert*shadow*(0.571+0.71*sunlight);
    vec3 ambient = vec3(0.131,0.191,0.341)*(0.79+0.39*n.y);
    vec3 bounce = vec3(0.157,0.101,0.061)*(1.0-sat(n.y));
    vec3 c = base*(sun+ambient+bounce)*ao;
    return mix(c,vec3(0.677,0.591,0.531),1.0-exp(-0.0081*max(0.0,hit.x-4.0)));
}

// Sunlit lateen rigs rock with the swell. Hull, gunwale, mast, booms
// and canvas are intersected in the same rolling local frame.

vec3 rollBoat(vec3 p, float angle) {
    vec2 u = turn(p.xz,-0.391);
    return vec3(turn(vec2(u.x,p.y),angle),u.y);
}
vec4 paintedFlotilla(vec3 eye, vec3 ray, vec4 seaColor) {
    vec4 c = seaColor;
    float t = wave();
    for (int k = 0; k<3; k++) {
        float id = float(k);
        vec3 origin = vec3(-32.41,-7.013,30.317);
        if (k==1) { origin=vec3(-59.91,-7.01,64.13); }
        if (k==2) { origin=vec3(-91.77,-7.01,130.019); }
        float wobble = sin(t*4.0+id*13.7);
        origin += vec3(2.47*cos(t+id),0.139*wobble,1.711*sin(t+id));
        float proj = dot(ray,origin-eye);
        if (proj>c.a+6.71 || length(origin-eye-ray*proj)>7.11) { continue; }
        float angle = 0.049*wobble+0.031*sin(t*3.0+id);
        float scale = 0.91+0.119*cos(3.81*id);
        vec3 a = rollBoat(eye-origin,angle)/scale;
        vec3 b = rollBoat(ray,angle)/scale;
        if (abs(b.z)<0.01) { continue; }
        float z = -a.z/b.z;
        for (int s = 0; s<3; s++) {
            vec3 p = a+b*z;
            float kx = sat((p.x+1.01)*0.337);
            float ky = sat((p.y-0.83)*0.221);
            float windage = kx*0.391+0.611*sin(3.14159*kx)*(1.0-ky);
            z = -(a.z+windage)/b.z;
        }
        vec3 local = a+b*z;
        vec2 u = local.xy;
        float halyard = 0.011+z*0.000141;
        float along = sat((u.y-0.871)*0.223);
        float corner = 2.719*(1.0-along);
        float foot = u.y-0.819-0.077*u.x;
        float margin = min(foot,min(u.x+0.911-0.391*along,corner-u.x-0.911));
        margin = max(margin,min(foot,min(-u.x-1.11,0.67*corner+u.x+1.11)));
        float tag = min(abs(u.x+1.0)-0.073,abs(foot)-0.051);
        float cable = min(abs(u.x+0.971-3.811*(1.0-along)),abs(u.x+0.971+2.311*(1.0-along)));
        if (u.y>0.031 && u.y<5.53 && abs(u.x)<3.11 && z<c.a) {
            if (margin>0.0) {
                vec3 cloth = vec3(1.73,1.21,0.719)*(0.491+0.431*sat((u.x+1.0)*0.37)+0.071*cos(u.x*11.3+3.1*along));
                float seam = 1.0-smoothstep(0.019,0.119,margin);
                cloth *= 1.0-0.39*seam;
                c = vec4(cloth,z);
            } else if (tag<0.0 || cable<halyard) {
                c = vec4(0.131,0.049,0.017,z);
            }
        }
        vec3 size = vec3(3.71,1.57,1.093);
        vec3 lens = (a-vec3(0.0,0.917,0.0))/size;
        vec3 axis = b/size;
        float mid = -dot(lens,axis)/dot(axis,axis);
        vec3 footHull = lens+axis*mid;
        float disc = (1.0-dot(footHull,footHull))/dot(axis,axis);
        if (disc<0.0) { continue; }
        float hullZ = mid-sqrt(disc);
        vec3 hull = a+b*hullZ;
        float side = hull.x/3.71;
        float curveH = 0.511+0.317*sq(side);
        if (hull.y>curveH && b.y< -0.001) {
            float dz = (curveH-a.y)/b.y;
            if (dz<=mid+sqrt(disc) && dz<c.a) {
                vec3 plank = a+b*dz;
                vec3 deck = vec3(0.31,0.171,0.091);
                if (abs(plank.z)<0.79 && abs(plank.x)<2.913) { deck*=0.37; }
                c=vec4(deck,dz);
            }
        }
        if (hullZ<c.a && abs(side)<1.0 && hull.y<curveH && hull.y> -0.49) {
            vec3 paint = vec3(0.97,0.791,0.59)*(0.57+0.31*side);
            if (hull.y<0.071 || hull.y>curveH-0.109) { paint=vec3(0.217,0.049,0.017); }
            paint *= 0.59+0.41*smoothstep(-0.211,0.41,hull.y);
            if (abs(hull.y+0.39*side-0.31)<0.017) { paint*=0.27; }
            c=vec4(paint,hullZ);
        }
        float wallZ = -(a.z+0.631)/b.z;
        vec3 wall = a+b*wallZ;
        if (abs(wall.x-1.311)<0.77 && wall.y>0.39 && wall.y<1.217 && wallZ<c.a) {
            vec3 cabin = vec3(1.31,1.13,0.97);
            if (wall.y>0.67 && wall.y<1.031 && abs(wall.x-1.311)<0.611) { cabin=vec3(0.031,0.051,0.091); }
            if (wall.y>1.11) { cabin=vec3(0.231,0.117,0.039); }
            c=vec4(cabin,wallZ);
        }
    }
    return c;
}

vec3 swell(vec2 q, float t) {
    vec2 u = vec2(0.951,-0.337);
    vec2 v = vec2(0.237,1.261);
    vec2 w = vec2(1.441,1.097);
    float a = dot(q,u)+t*3.0;
    float b = dot(q,v)-t*4.0;
    float c = dot(q,w)+t*5.0;
    float h = 0.59*sin(a)+0.29*cos(b)+0.12*sin(c);
    vec2 grad = 0.59*cos(a)*u-0.29*sin(b)*v+0.12*cos(c)*w;
    return vec3(h,grad);
}

// Planar drift, heading and scale are shared with the moving waterline.
vec2 anchorage(int k, float t) {
    vec2 home = vec2(-32.41,30.317);
    if (k==1) { home=vec2(-59.91,64.13); }
    if (k==2) { home=vec2(-91.77,130.019); }
    if (k==3) { home=vec2(-29.17,-18.73); }
    if (k==4) { home=vec2(-55.23,-40.19); }
    if (k==5) { home=vec2(-24.19,-76.91); }
    float phase = t+float(k);
    return home+vec2(2.47*cos(phase),1.711*sin(phase));
}
float bearing(int k, float t) {
    float yaw = 0.391;
    if (k==3) { yaw=-0.821; }
    if (k==4) { yaw=1.817; }
    if (k==5) { yaw=0.079; }
    return yaw+0.087*wind*sin(2.0*t+float(k));
}
vec3 boatFrame(vec3 p, float yaw, float roll) {
    vec2 u = turn(p.xz,-yaw);
    return vec3(turn(vec2(u.x,p.y),roll),u.y);
}

// Wind fills each triangular sail between its sheet and mast. Solve
// the bowed cloth in both directions, even when looking along the keel.
vec4 canvasHit(vec3 a, vec3 b, float rayCenter, float width, float belly, vec4 back) {
    vec3 q = a+b*rayCenter;
    vec2 f = vec2((q.x+1.0)/width,(q.y-0.819-0.077*q.x)/4.61);
    vec2 v = vec2(b.x/width,(b.y-0.077*b.x)/4.61);
    float sheet = 0.391*width/2.719;
    float c0 = q.z+f.x*(sheet+belly*(1.0-f.x-f.y));
    float c1 = b.z+v.x*(sheet+belly*(1.0-2.0*f.x-f.y))-belly*f.x*v.y;
    float c2 = -belly*v.x*(v.x+v.y);
    float det = c1*c1-4.0*c0*c2;
    if (det<0.0) { return back; }
    float r = sqrt(det);
    if (c1<0.0) { r=-r; }
    float h = -0.5*(c1+r);
    vec4 outHit = back;
    for (int j = 0; j<2; j++) {
        float u = 0.0;
        if (j==0) {
            if (abs(h)<0.0000001) { continue; }
            u=c0/h;
        } else {
            if (abs(c2)<0.0000001) { continue; }
            u=h/c2;
        }
        float d = rayCenter+u;
        if (d<=0.001 || d>=outHit.a) { continue; }
        vec2 panel = f+v*u;
        float edge = min(panel.x*abs(width),(1.0-panel.x-panel.y)*abs(width));
        float foot = panel.y*4.61;
        if (edge<0.0 || foot< -0.05) { continue; }
        vec3 p = q+b*u;
        float seam = 1.0-smoothstep(0.019,0.119,min(edge,foot));
        vec3 cloth = vec3(1.73,1.21,0.719)*(0.491+0.431*sat((p.x+1.0)*0.37)+0.071*cos(p.x*11.3+3.1*panel.y));
        cloth *= 1.0-0.39*seam;
        if (foot<0.051) { cloth=vec3(0.131,0.049,0.017); }
        outHit=vec4(cloth,d);
    }
    return outHit;
}

vec4 boatWood(vec3 a, vec3 b, vec4 back) {
    vec4 c = back;
    vec2 span = facets(a-vec3(-1.0,2.97,0.0),b,vec3(0.073,2.56,0.071),vec2(0.001,c.a));
    if (span.x<span.y) { c=vec4(0.131,0.049,0.017,span.x); }
    for (int j = 0; j<2; j++) {
        float tilt = 0.811;
        if (j==1) { tilt=-0.477; }
        vec3 cable = vec3(a.x+1.0+tilt*(a.y-5.35),a.y-3.01,a.z);
        vec3 dir = vec3(b.x+tilt*b.y,b.y,b.z);
        float line = 0.011+0.000141*max(0.0,-dot(a,b)/dot(b,b));
        span=facets(cable,dir,vec3(line,2.34,line),vec2(0.001,c.a));
        if (span.x<span.y) { c=vec4(0.131,0.049,0.017,span.x); }
    }
    vec3 offset = a-vec3(1.311,0.8035,0.0);
    span=facets(offset,b,vec3(0.77,0.4135,0.631),vec2(0.001,c.a));
    if (span.x<span.y) {
        vec3 wall = offset+b*span.x;
        vec3 cabin = vec3(1.31,1.13,0.97);
        if (wall.y> -0.1335 && wall.y<0.2275 && (abs(wall.x)<0.611 || abs(wall.z)<0.491)) { cabin=vec3(0.031,0.051,0.091); }
        if (wall.y>0.3065) { cabin=vec3(0.231,0.117,0.039); }
        c=vec4(cabin,span.x);
    }
    vec3 size = vec3(3.71,1.57,1.093);
    vec3 lens = (a-vec3(0.0,0.917,0.0))/size;
    vec3 axis = b/size;
    float mid = -dot(lens,axis)/dot(axis,axis);
    vec3 closest = lens+axis*mid;
    float disc = (1.0-dot(closest,closest))/dot(axis,axis);
    if (disc<0.0) { return c; }
    float lo = mid-sqrt(disc);
    float hi = mid+sqrt(disc);
    if (lo>=c.a || hi<=0.001) { return c; }
    vec3 hull = a+b*lo;
    float flank = hull.x/3.71;
    float rim = 0.511+0.317*sq(flank);
    if (hull.y<=rim && lo>0.001) {
        vec3 paint = vec3(0.97,0.791,0.59)*(0.57+0.31*flank);
        if (hull.y<0.071 || hull.y>rim-0.109) { paint=vec3(0.217,0.049,0.017); }
        paint *= 0.59+0.41*smoothstep(-0.211,0.41,hull.y);
        if (abs(hull.y+0.39*flank-0.31)<0.017) { paint*=0.27; }
        return vec4(paint,lo);
    }
    vec3 exitP = a+b*hi;
    if (exitP.y>0.511+0.317*sq(exitP.x/3.71)) { return c; }
    for (int j = 0; j<10; j++) {
        float split = 0.5*(lo+hi);
        vec3 p = a+b*split;
        if (p.y>0.511+0.317*sq(p.x/3.71)) { lo=split; }
        else { hi=split; }
    }
    if (hi>0.001 && hi<c.a) {
        vec3 plank = a+b*hi;
        vec3 deck = vec3(0.31,0.171,0.091);
        if (abs(plank.z)<0.79 && abs(plank.x)<2.913) { deck*=0.37; }
        c=vec4(deck,hi);
    }
    return c;
}

vec4 freeFlotilla(vec3 eye, vec3 ray, vec4 back) {
    vec4 c = back;
    float t = wave();
    for (int k = 0; k<6; k++) {
        float id = float(k);
        vec2 berth = anchorage(k,t);
        vec3 delta = vec3(berth.x,-7.01,berth.y)-eye;
        float proj = dot(ray,delta);
        if (proj< -6.71 || proj>c.a+6.71 || length(delta-ray*proj)>6.71) { continue; }
        float wobble = sin(t*4.0+id*13.7);
        float bob = 0.104*(0.41+0.59*chop)*swell(berth,t).x+0.039*wobble;
        vec3 origin = vec3(berth.x,-7.01+bob,berth.y);
        float angle = 0.049*wobble+0.031*sin(t*3.0+id);
        float yaw = bearing(k,t);
        float scale = 0.91+0.119*cos(3.81*id);
        vec3 a = boatFrame(eye-origin,yaw,angle)/scale;
        vec3 b = boatFrame(ray,yaw,angle)/scale;
        float belly = 1.43+0.991*wind+0.17*sin(3.0*t+id);
        c=canvasHit(a,b,proj,2.719,belly,c);
        c=canvasHit(a,b,proj,-1.971,0.647*belly,c);
        c=boatWood(a,b,c);
    }
    return c;
}
vec4 crossFlotilla(vec3 eye, vec3 ray, vec4 back) {
    float m = aegeanView();
    if (m<=0.0) { return back; }
    vec4 c = freeFlotilla(eye,ray,back);
    if (m>=1.0) { return c; }
    return mix(back,c,m);
}
vec4 flotilla(vec3 eye, vec3 ray, vec4 seaColor) {
    float m = aegeanView();
    if (m<=0.0) { return paintedFlotilla(eye,ray,seaColor); }
    vec4 c = freeFlotilla(eye,ray,seaColor);
    if (m>=1.0) { return c; }
    vec4 old = paintedFlotilla(eye,ray,seaColor);
    if (old.a<=0.001) { old=seaColor; }
    return mix(old,c,m);
}

float aegeanWrap(float x, float period) {
    return x - period * floor(x / period);
}

float aegeanRingNoise(vec2 p, float period) {
    vec2 cell = floor(p);
    vec2 frac = fract(p);
    frac = frac * frac * (vec2(3.0) - 2.0 * frac);
    float x0 = aegeanWrap(cell.x, period);
    float x1 = aegeanWrap(cell.x + 1.0, period);
    float a = hashCell(ivec2(vec2(x0, cell.y)));
    float b = hashCell(ivec2(vec2(x1, cell.y)));
    float c = hashCell(ivec2(vec2(x0, cell.y + 1.0)));
    float d = hashCell(ivec2(vec2(x1, cell.y + 1.0)));
    return mix(mix(a, b, frac.x), mix(c, d, frac.x), frac.y);
}

float aegeanRingFbm4(vec2 q, float period) {
    vec2 p = q;
    float per = period;
    float amp = 0.52;
    float acc = 0.0;
    for (int i = 0; i < 4; i++) {
        acc += amp * aegeanRingNoise(p, per);
        p = vec2(p.x * 2.0 + 0.31 * per, p.y * 2.04 + 6.73);
        per *= 2.0;
        amp *= 0.5;
    }
    return acc;
}

vec3 aegeanSkyAuthored(vec3 ray) {
    float t = wave();
    float h = max(0.0, ray.y);
    float sun = gauss((ray.x + 0.87) * 4.3) * gauss(h * 6.7);
    vec3 horizon = vec3(0.971, 1.01, 1.13);
    vec3 skyC = mix(vec3(0.019, 0.34, 0.871), horizon, exp(-14.3 * h));
    skyC = mix(skyC, vec3(0.004, 0.089, 0.371), smoothstep(0.06, 0.47, h));
    skyC += vec3(1.71, 0.71, 0.17) * sun * sunlight;
    vec2 q = ray.xz / (0.19 + h);
    vec2 flow = vec2(0.16 * cos(t), 0.11 * sin(t));
    float curl = fbm(q * 1.871 + flow);
    vec2 brush = turn(q + vec2(0.18 * curl, 0.413 * curl), 0.37 + 0.26 * noise2(q + flow));
    float cirrus = fbm(brush * vec2(3.41, 17.13) + flow);
    float feather = fbm(brush * vec2(7.31, 29.71) + vec2(cirrus * 0.391) - flow);
    float density = smoothstep(0.453, 0.857, 0.31 * feather + 0.69 * cirrus) * smoothstep(0.37, 0.733, curl) * smoothstep(0.011, 0.11, h);
    skyC = mix(skyC, vec3(1.71, 1.49, 1.41), sat(1.17 * density * clouds));
    if (h < 0.104) {
        for (int i = 0; i < 4; i++) {
            float k = float(i);
            vec2 loc = ray.xz * (7.11 + 3.17 * k) + vec2(13.71 * k);
            float hills = fbm(loc);
            float level = hills * 0.113 - 0.021 - 0.017 * k;
            float valleys = fbm(vec2(loc.x * 3.7 + h * 8.31, loc.y * 3.19 + h * 81.0));
            vec3 rock = mix(vec3(0.61, 0.641, 0.88), vec3(0.079, 0.11, 0.23), k * 0.31);
            rock = rock * (0.63 + 0.66 * valleys) + vec3(1.17, 0.57, 0.31) * sun * (0.79 - 0.16 * k);
            rock += vec3(0.191, 0.151, 0.13) * exp(-71.0 * h);
            skyC = mix(skyC, rock, smoothstep(-0.001, 0.001, level - ray.y));
        }
    }
    return skyC;
}

vec3 aegeanSkyVista(vec3 ray) {
    float t = wave();
    vec3 eye = camera();
    float h = max(0.0, ray.y);
    vec3 sunDir = sunshine();
    vec3 blazeDir = normalize(vec3(-0.851, 0.085, 0.522));
    float sunDot = dot(ray, sunDir);
    float sunAlign = sat(0.5 + 0.5 * sunDot);
    float blazeAlign = sat(dot(ray, blazeDir));
    float sunGlow = pow(sat(sunDot), 18.0) * 0.55 + pow(sat(sunDot), 140.0) * 1.45;
    float seaGlare = pow(blazeAlign, 9.0) * gauss(h * 5.8);

    // 360-degree Mediterranean afternoon sky dome with Rayleigh gradient and directional sunlight
    vec3 horizonHaze = mix(vec3(0.84, 0.94, 1.09), vec3(1.06, 1.01, 1.05), sat(sunAlign * 0.65 + seaGlare * 0.55));
    vec3 midCerulean = mix(vec3(0.014, 0.28, 0.79), vec3(0.028, 0.39, 0.92), sunAlign);
    vec3 zenithCobalt = mix(vec3(0.003, 0.068, 0.32), vec3(0.009, 0.128, 0.44), sunAlign);
    vec3 skyCol = mix(midCerulean, horizonHaze, exp(-13.8 * h));
    skyCol = mix(skyCol, zenithCobalt, smoothstep(0.06, 0.52, h));
    skyCol += vec3(1.71, 0.79, 0.26) * seaGlare * sunlight * 0.92;
    skyCol += vec3(1.42, 1.08, 0.64) * sunGlow * sunlight * smoothstep(-0.02, 0.08, ray.y);

    // Seam-free 2D Cartesian dome projection for brushed Aegean cirrus and 3D-lit maritime cumulus
    float domeScale = 1.0 / (0.20 + h + 0.15 * h * h);
    vec2 dome = ray.xz * domeScale + eye.xz * 0.00075;
    vec2 flow = vec2(0.16 * cos(t), 0.11 * sin(t));
    float curl = fbm(dome * 1.45 + flow);
    vec2 brush = turn(dome + vec2(0.16 * curl, 0.36 * curl), 0.37 + 0.22 * noise2(dome * 0.9 + flow));
    float cirrus = fbm(brush * vec2(2.65, 11.4) + flow);
    float feather = fbm(brush * vec2(5.4, 19.2) + vec2(cirrus * 0.39) - flow);
    float cirrusHorizon = smoothstep(0.022, 0.16, h) * (1.0 - 0.28 * smoothstep(0.68, 0.98, h));
    float cirrusMask = smoothstep(0.45, 0.84, 0.31 * feather + 0.69 * cirrus) * smoothstep(0.36, 0.73, curl) * cirrusHorizon;
    vec3 cirrusTint = mix(vec3(1.18, 1.24, 1.38), vec3(1.74, 1.54, 1.42), sat(0.35 + 0.65 * sunAlign));
    skyCol = mix(skyCol, cirrusTint, sat(1.08 * cirrusMask * clouds));

    // Fair-weather Aegean trade-wind cumulus puffs with directional sun-offset 3D lighting
    vec2 cumCoord = dome * 0.64 + vec2(0.065 * cos(t + 0.8), 0.048 * sin(t + 0.8)) + vec2(3.7, -2.4);
    float cumWarp = noise2(cumCoord * 1.85 + vec2(1.9, 5.3));
    float cumShape = fbm(cumCoord * 1.22 + vec2(cumWarp * 0.36, -cumWarp * 0.24));
    vec2 sunOff = sunDir.xz * 0.115;
    float cumLitSample = fbm((cumCoord + sunOff) * 1.22 + vec2(cumWarp * 0.36, -cumWarp * 0.24));
    float cumBand = smoothstep(0.032, 0.14, h) * (1.0 - smoothstep(0.28, 0.62, h));
    float cumMask = smoothstep(0.50, 0.82, cumShape) * cumBand;
    float cumShade = sat((cumShape - cumLitSample) * 3.1 + 0.54);
    vec3 cumDark = mix(vec3(0.49, 0.61, 0.86), vec3(0.76, 0.79, 0.92), sunAlign * 0.45);
    vec3 cumBright = mix(vec3(1.44, 1.46, 1.49), vec3(1.76, 1.58, 1.42), sat(sunAlign * 0.72 + seaGlare * 0.4) * sunlight);
    vec3 cumCol = mix(cumDark, cumBright, cumShade);
    skyCol = mix(skyCol, cumCol, sat(0.78 * cumMask * clouds));

    // Continuous far Aegean Sea band below horizon (d > 499) bridging seamlessly from sea()
    if (ray.y < 0.0) {
        float seaDist = (eye.y + 7.0) / max(0.0005, -ray.y);
        float farMix = smoothstep(460.0, 2600.0, seaDist);
        vec3 farSea = mix(vec3(0.36, 0.44, 0.59), horizonHaze * 0.86, farMix);
        float seaRipple = noise2(ray.xz * 42.0 + vec2(0.8 * cos(t), 0.8 * sin(t)));
        farSea += vec3(1.25, 0.82, 0.42) * pow(blazeAlign, 22.0) * (0.45 + 0.55 * seaRipple) * sunlight * (1.0 - 0.55 * farMix);
        skyCol = mix(skyCol, farSea, smoothstep(0.0, 0.0055, -ray.y));
    }

    // 360-degree cylindrical-parallax Cycladic archipelago: distant islands and inland headlands
    float horizSq = dot(ray.xz, ray.xz);
    if (ray.y < 0.26 && horizSq > 0.000001) {
        float eyeRad = length(eye.xz);
        vec2 panEye = eye.xz / (1.0 + eyeRad / 140.0);
        float projB = dot(panEye, ray.xz);
        float eyeDot = dot(panEye, panEye);
        vec2 inlandAxis = normalize(vec2(0.76, -0.65));
        for (int i = 0; i < 4; i++) {
            float k = float(i);
            float ringRadius = 860.0 - 115.0 * k;
            float quadC = eyeDot - ringRadius * ringRadius;
            float disc = max(0.0, projB * projB - horizSq * quadC);
            float hitDist = (-projB + sqrt(disc)) / horizSq;
            vec2 hitXZ = panEye + ray.xz * hitDist;
            float elev = (eye.y + 7.0 + ray.y * hitDist) / ringRadius;
            if (elev > 0.24 || elev < -0.012) { continue; }
            vec2 radialDir = normalize(hitXZ);
            vec2 tangentDir = vec2(-radialDir.y, radialDir.x);
            float az = atan(hitXZ.x, hitXZ.y);
            float uRing = fract(az * 0.15915494309 + 0.5);

            // Inland flank carries higher sweeping headlands; seaward Aegean opens into discrete Cycladic islands
            float inlandWeight = sat(0.5 + 0.5 * dot(radialDir, inlandAxis));
            float islandFreq = 5.0 + k;
            float archipelago = aegeanRingFbm4(vec2(uRing * islandFreq + 0.23 * k, 4.7 * k + 1.9), islandFreq);
            float islandGate = smoothstep(0.37 - 0.24 * inlandWeight, 0.64 - 0.16 * inlandWeight, archipelago);
            float ridgeFreq = 11.0 + 2.0 * k;
            float ridgeC = aegeanRingFbm4(vec2(uRing * ridgeFreq + 0.17 * k, 13.7 * k + 0.5), ridgeFreq);
            float ridgeL = aegeanRingFbm4(vec2(uRing * ridgeFreq - 0.045 + 0.17 * k, 13.7 * k + 0.5), ridgeFreq);
            float ridgeR = aegeanRingFbm4(vec2(uRing * ridgeFreq + 0.045 + 0.17 * k, 13.7 * k + 0.5), ridgeFreq);
            float peakHeight = (0.042 + 0.095 * ridgeC) * (0.74 + 0.58 * inlandWeight) * (1.0 - 0.11 * k) * islandGate;
            float level = peakHeight - 0.004;

            // Subtle dark coastal reflection directly beneath an island's waterline on the far sea
            if (elev < 0.002 && level > 0.004) {
                float reflBand = smoothstep(-0.006, -0.0005, elev) * (1.0 - smoothstep(-0.0005, 0.0014, elev));
                float reflStrength = reflBand * smoothstep(0.004, 0.032, level) * (0.18 + 0.12 * k);
                skyCol = mix(skyCol, vec3(0.24, 0.31, 0.45), reflStrength);
            }

            float margin = level - elev;
            if (margin < -0.002 || elev < -0.0015) { continue; }
            float footMask = smoothstep(-0.0008, 0.0014, elev);
            float crestMask = smoothstep(-0.0012, 0.0012, margin);
            float detailPeriod = 96.0 - 12.0 * k;
            float rockDetail = aegeanRingFbm4(vec2(uRing * detailPeriod + elev * 9.5, elev * 92.0 + 3.1 * k), detailPeriod);
            float strata = aegeanRingNoise(vec2(uRing * detailPeriod * 0.5, elev * 145.0 + 7.4 * k), detailPeriod * 0.5);

            // True 3D directional sunlight across Cycladic limestone slopes and shadowed valleys
            float slopeAz = clamp((ridgeR - ridgeL) * 7.5 + (rockDetail - 0.5) * 0.65, -1.2, 1.2);
            vec3 isleNorm = normalize(-vec3(radialDir.x, 0.0, radialDir.y) * 0.78 + vec3(tangentDir.x, 0.0, tangentDir.y) * slopeAz + vec3(0.0, 0.58 + 0.28 * (1.0 - strata), 0.0));
            float ndl = sat(dot(isleNorm, sunDir));
            float rimLight = sat(dot(isleNorm, blazeDir));

            vec3 shadowRock = mix(vec3(0.24, 0.31, 0.50), vec3(0.11, 0.16, 0.30), k * 0.28);
            vec3 limestone = mix(vec3(0.68, 0.64, 0.58), vec3(0.86, 0.78, 0.67), rockDetail);
            vec3 scrub = vec3(0.39, 0.43, 0.34);
            vec3 sunlitLand = mix(limestone, scrub, smoothstep(0.014, 0.075, elev) * (0.28 + 0.36 * strata));
            // Pale coastal sea-cliff cut right along the waterline
            float cliffBand = 1.0 - smoothstep(0.002, 0.017, elev);
            sunlitLand = mix(sunlitLand, vec3(0.92, 0.88, 0.81), cliffBand * 0.52);

            vec3 rock = mix(shadowRock, sunlitLand * (0.76 + 0.42 * sunlight), sat(0.18 + 0.82 * ndl));
            // Faint sunlit whitewashed Cycladic hillside village glints on nearer sunlit terraces
            if (k > 1.5) {
                float townNoise = aegeanRingNoise(vec2(uRing * 220.0, elev * 240.0 + 5.1 * k), 220.0);
                float townCluster = aegeanRingNoise(vec2(uRing * 28.0 + 1.3 * k, 9.2 * k), 28.0);
                float townMask = smoothstep(0.76, 0.92, townNoise) * smoothstep(0.62, 0.82, townCluster);
                townMask *= smoothstep(0.008, 0.024, elev) * (1.0 - smoothstep(0.036, 0.068, elev)) * smoothstep(0.25, 0.75, ndl);
                rock = mix(rock, vec3(1.18, 1.15, 1.09), townMask * 0.48);
            }

            // Warm western solar rim and layered marine aerial perspective
            rock += vec3(1.17, 0.57, 0.31) * seaGlare * sunlight * (0.42 + 0.45 * rimLight) * (0.82 - 0.15 * k);
            vec3 hazeTint = mix(vec3(0.58, 0.67, 0.89), horizonHaze * 0.88, 0.35 + 0.35 * sunAlign);
            float distHaze = sat(0.64 - 0.165 * k + 0.24 * exp(-max(0.0, elev) * 58.0));
            rock = mix(rock, hazeTint, distHaze);
            skyCol = mix(skyCol, rock, footMask * crestMask);
        }
    }
    return skyCol;
}

vec3 sky(vec3 ray) {
    float motion = aegeanView();
    if (motion <= 0.0) { return aegeanSkyAuthored(ray); }
    if (motion >= 1.0) { return aegeanSkyVista(ray); }
    return mix(aegeanSkyAuthored(ray), aegeanSkyVista(ray), motion);
}

float amplitude(vec3 ray) {
    return min(0.154,0.54*max(0.0,-ray.y))*(0.41+0.59*chop);
}


// Positive seaward distance along the rock skirt and its sheltered return.
float islandSkirt(vec2 p) {
    float z = p.y;
    float west = mix(-8.2-0.238*min(-z,31.0)+1.13*sin(0.413*z),side(z)-5.47,smoothstep(-3.7,0.0,z));
    float east = mix(11.2+2.1*sin(0.33*z),3.0-0.9*(z-21.0),smoothstep(17.0,21.0,z));
    float tail = -37.0-z+0.931*sin(0.691*p.x);
    float tip = z-47.0+0.713*sin(0.411*p.x);
    return max(max(west-p.x,p.x-east),max(tail,tip));
}

vec3 windWake(vec3 base, vec2 q, float t, float surf, float micro, vec3 ray) {
    vec3 water = base;
    for (int i = 0; i<6; i++) {
        vec2 delta = q-anchorage(i,t);
        if (dot(delta,delta)>196.0) { continue; }
        float id = float(i);
        float scale = 0.91+0.119*cos(3.81*id);
        float yaw = bearing(i,t);
        vec2 wake = turn(delta,-yaw)/scale;
        vec2 shade = wake+1.371*turn(ray.xz,-yaw);
        float reflected = gauss(shade.x*0.37)*gauss(shade.y*0.47);
        water *= 1.0-0.811*reflected;
        float ring = length(wake*vec2(0.291,0.731));
        float churn = gauss((ring-1.117+0.13*surf)*9.71);
        vec2 drift = normalize(vec2(-2.47*sin(t+id),1.711*cos(t+id)));
        float aft = -dot(delta,drift);
        float across = abs(dot(delta,vec2(drift.y,-drift.x)));
        float width = 0.81+0.27*aft+0.29*(surf-0.47);
        float tail = smoothstep(0.7,2.1,aft)*(1.0-smoothstep(3.9,11.1,aft));
        churn += (0.19+0.31*wind)*tail*gauss(2.17*(across-width));
        water += vec3(0.671,0.831,0.911)*churn*micro;
    }
    return water;
}

vec3 sea(vec3 p, vec3 ray, float d) {
    float t = wave();
    vec2 q = p.xz;
    vec3 h = amplitude(ray)*swell(q,t);
    float shore = side(q.y)-q.x-5.47;
    float m = aegeanView();
    float coast = shore;
    if (m>0.0) { coast=islandSkirt(q); }
    vec2 drift = vec2(sin(t),cos(t));
    float choppy = noise2(q*vec2(2.81,2.19)+drift*0.91);
    float detail = fbm(q*vec2(3.15,5.61)+vec2(choppy*0.31)+drift);
    float micro = noise2(q*vec2(13.1,9.73)+vec2(detail));
    float surf = detail+2.11*h.x;
    vec2 slope = -h.yz+(vec2(detail-0.5,choppy+0.59*micro-0.795))*chop*0.57;
    vec3 n = normalize(vec3(slope.x,1.0,slope.y));
    vec3 r = reflect(ray,n);
    float blaze = pow(sat(dot(r,normalize(vec3(-1.63,0.117,1.0)))),411.0);
    float dist = exp(-0.131*abs(shore));
    if (m>0.0) { dist=mix(dist,exp(-0.131*abs(coast)),m); }
    vec3 water = mix(vec3(0.007,0.059,0.143),vec3(0.009,0.39,0.41),dist);
    water *= 0.39+0.87*surf;
    water += vec3(0.111,0.231,0.391)*sq(sat(r.y))*0.79;
    water += vec3(3.79,2.071,1.131)*blaze*sq(micro+0.29);
    float line = shore+0.71*sin(0.71*q.y+2.0*t)+1.57*(detail-0.419);
    float crest = gauss(0.69*line)+0.81*gauss(1.561*(line-2.37+0.359*sin(t*3.0)));
    if (m>0.0) {
        float wash = coast+0.71*sin(0.71*q.y+2.0*t)+1.57*(detail-0.419)+0.31*wind*sin(0.47*q.x-2.0*t);
        float lace = gauss(0.69*wash)+0.81*gauss(1.561*(wash-2.37+0.359*sin(t*3.0)));
        float foamGain = mix(0.53,1.0,smoothstep(-3.11,0.0,q.y)*(1.0-smoothstep(0.0,5.0,q.x)));
        crest=mix(crest,lace*foamGain,m);
    }
    float breaking = smoothstep(0.64,0.99,0.851*surf+0.51*micro);
    float foam = sat(crest*(0.12+0.31*micro+0.91*breaking)+0.41*breaking*dist);
    water += vec3(0.861,1.13,1.241)*foam;
    vec3 beforeWake = water;
    if (m<1.0) {
        for (int i = 0; i<3; i++) {
            vec2 ship = vec2(-32.41,30.317);
            if (i==1) { ship=vec2(-59.91,64.13); }
            if (i==2) { ship=vec2(-91.77,130.019); }
            ship += vec2(2.47*cos(t+float(i)),1.711*sin(t+float(i)));
            vec2 wake = turn(p.xz-ship,-0.391);
            float reflected = gauss(wake.x*0.37)*gauss((wake.y+1.371)*0.47);
            water *= 1.0-0.811*reflected;
            float ring = length(wake*vec2(0.291,0.731));
            water += vec3(0.671,0.831,0.911)*gauss((ring-1.117+0.13*surf)*9.71)*micro;
        }
    }
    if (m>0.0) {
        vec3 moving = windWake(beforeWake,q,t,surf,micro,ray);
        water=mix(water,moving,m);
        if (d>331.0) {
            vec3 distant = mix(water,vec3(0.391,0.46,0.61),smoothstep(19.0,211.0,d)*0.871);
            return mix(distant,sky(ray),m*smoothstep(331.0,497.0,d));
        }
    }
    return mix(water,vec3(0.391,0.46,0.61),smoothstep(19.0,211.0,d)*0.871);
}

vec4 harbor(vec2 uv) {
    vec3 ray = viewRay(uv);
    vec3 eye = camera();
    vec4 firstHit = texelFetch(contactTex,ivec2(uv*vec2(textureSize(contactTex,0))),0);
    float d = firstHit.z;
    vec2 hit = firstHit.xy;
    if (hit.y>=0.0) { return crossFlotilla(eye,ray,vec4(townColor(ray,hit),hit.x)); }
    if (d<499.0) { return flotilla(eye,ray,vec4(sea(eye+d*ray,ray,d),d)); }
    return crossFlotilla(eye,ray,vec4(sky(ray),500.0));
}
vec4 draw(vec2 uv) {
    return harbor(uv);
}

void main() { fragColor = draw(v_texCoord); }
