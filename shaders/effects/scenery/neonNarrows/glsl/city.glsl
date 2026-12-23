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
uniform float neon;
uniform float windows;
uniform float vapor;
uniform float traffic;
uniform float rain;
uniform float focus;
uniform sampler2D blocksTex;
uniform sampler2D sectorsTex;
in vec2 v_texCoord;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
// The view is constant during traversal. Evaluate it once per ray.
bool moved;
float viewShift = 0.0;
float camPhase = 0.0;
vec3 baseEye;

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

// 0 in the original shot, 1 after the first degrees of a turn.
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
vec3 camera() {
    float t = camPhase;
    return vec3(1.397*(travel-0.5)+0.143*sin(2.0*t),1.921+1.064*altitude+0.079*sin(t),1.217*(approach-0.5));
}
vec3 viewRay(vec2 uv) {
    float t = camPhase;
    float tall = 1.0-smoothstep(0.63,1.57,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.271);
    p = turn(p,0.069+0.021*sin(t)+0.011*sin(3.0*t));
    vec2 yz = turn(vec2(p.y,1.018-0.249*tall),0.121+0.118*altitude+0.013*sin(2.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),-0.063*(travel-0.5)+0.039*sin(t)+0.113*tall);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = baseEye;
    if (moved) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}
// The city is alike on both sides of the roof. A ray that turns back runs
// forward through the mirrored half.
vec3 faced(vec3 v, float back) {
    return vec3(v.xy,v.z*(1.0-2.0*back));
}
// The roof the shot stands on. x and y are where a ray enters and leaves its
// outline, z and w the sides: 1 and 2 the long ledges, 3 and 4 the ends.
vec4 yard(vec3 eye, vec3 d, float wider) {
    vec4 result = vec4(-100000.0,100000.0,0.0,0.0);
    for (int i = 0; i < 4; i++) {
        vec2 n = vec2(0.1391,1.0);
        float c = 4.473;
        if (i == 1) { n = vec2(0.1391,-1.0); }
        if (i == 2) { n = vec2(1.0,0.0); c = 10.0; }
        if (i == 3) { n = vec2(-1.0,0.0); c = 22.0; }
        float speed = dot(n,d.xz);
        float gap = c+wider-dot(n,eye.xz);
        if (abs(speed) < 0.000001) {
            if (gap < 0.0) { return vec4(1.0,0.0,0.0,0.0); }
            continue;
        }
        float at = gap/speed;
        if (speed > 0.0) {
            if (at < result.y) { result = vec4(result.x,at,result.z,float(i+1)); }
        } else if (at > result.x) { result = vec4(at,result.y,float(i+1),result.w); }
    }
    return result;
}
// The road and its lamps are measured from the roof, on both sides.
float along(float z) {
    if (!moved) { return z; }
    return abs(z);
}
// The sky stands on a flat screen ahead. Past its ends it follows the
// bearing, and both halves meet straight abeam.
vec2 screenOf(vec3 d) {
    vec2 q = d.xy/d.z;
    if (!moved) { return q; }
    float a = atan(abs(d.x),d.z);
    float rise = d.y/max(0.0001,length(d.xz));
    float side = 2.0*step(0.0,d.x)-1.0;
    if (a > 0.8203) { q = mix(q,vec2(side*(1.0724+2.15*(a-0.8203)),1.4663*rise),viewShift); }
    return vec2(q.x,clamp(q.y,-3.0,3.0));
}
vec3 reciprocal(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.000001));
}
vec4 slab(vec3 p, vec3 inv, vec3 dim) {
    vec3 a = -inv*p;
    vec3 b = abs(inv)*dim;
    vec3 lo = a-b;
    vec3 hi = a+b;
    float h = max(max(lo.x,lo.y),lo.z);
    if (h < 0.012 || h >= min(min(hi.x,hi.y),hi.z)) { return vec4(0.0,0.0,0.0,10000.0); }
    vec3 n = vec3(0.0,0.0,-(2.0*step(0.0,inv.z)-1.0));
    if (h == lo.x) { n = vec3(-(2.0*step(0.0,inv.x)-1.0),0.0,0.0); }
    if (h == lo.y) { n = vec3(0.0,-(2.0*step(0.0,inv.y)-1.0),0.0); }
    return vec4(n,h);
}
float thread(vec3 eye, vec3 d, vec3 a, vec3 b, float r) {
    vec3 axis = b-a;
    vec3 rel = a-eye;
    vec3 skew = axis-d*dot(axis,d);
    float u = sat(-dot(rel,skew)/max(0.00001,dot(skew,skew)));
    vec3 c = rel+u*axis;
    float depth = dot(c,d);
    vec3 v = c-d*depth;
    float gap = r*r-dot(v,v);
    if (depth < r || gap < 0.0) { return 10000.0; }
    return depth-sqrt(gap);
}
vec3 rooms(vec3 p, vec3 d, vec3 n, vec4 box, vec4 spec, int id, float dist, float t) {
    float u = p.x-box.x;
    float hw = box.z;
    if (abs(n.x) > 0.5) { u = p.z-box.y; hw = box.w; }
    float seed = float(id);
    vec2 uv = vec2(u,spec.x-p.y);
    float w = 2.617+spec.z*0.714;
    float strip = (u+hw)/w;
    float pitch = 1.0;
    if (id > 2) { pitch = 1.42+0.79*spec.w; }
    vec2 grid = vec2(strip,uv.y/2.716)*pitch;
    vec2 floorID = floor(grid)+vec2(39.0*seed,27.0*seed);
    vec2 f = fract(grid);
    float r = hashCell(ivec2(floorID));
    float b = hashCell(ivec2(floorID+vec2(17.0,11.0)));
    float a = hashCell(ivec2(floorID+vec2(61.0,4.0)));
    float damp = noise2(uv*vec2(3.375,0.647));
    float leak = noise2(uv*vec2(13.37,0.791));
    float pit = noise2(uv*50.73);
    float seamX = exp(-28.7*abs(f.x-0.09));
    float joint = bell((f.y-0.936)*42.0);
    float grain = (0.086+1.13*damp*leak+0.769*pit)*(1.0-0.75*seamX-0.22*joint);
    float farA = smoothstep(51.0,187.0,dist);
    vec3 wall = mix(vec3(0.004,0.011,0.019),vec3(0.029,0.043,0.057),spec.w);
    wall *= (0.061+0.93*grain)*(0.46+0.59*abs(n.x));
    float hwid = 0.233+0.071*spec.z;
    vec2 glass = abs(f-vec2(0.47,0.436))-vec2(hwid,0.18);
    float gap = max(glass.x,glass.y);
    float sill = bell((gap-0.021)*55.71);
    wall *= 0.211+0.75*smoothstep(0.008,0.217,gap);
    wall += vec3(0.014,0.023,0.044)*sill;
    float room = sat(0.214+0.191*spec.z+0.050*sin(seed+grid.x*2.26));
    float powered = step(r,room);
    float stack = hashCell(ivec2(vec2(seed+111.0,floor(grid.x))));
    float belt = hashCell(ivec2(vec2(seed+913.0,floor(grid.y*0.32))));
    float distanceGain = mix(1.0,0.086+0.83*sq(stack)+0.34*belt,smoothstep(28.0,159.0,dist));
    if (id < 2) { powered = step(r,0.473); }
    if (id == 0 && n.x > 0.5) {
        if ((floor(grid.x) == 1.0 && floor(grid.y) == 10.0) || (floor(grid.x) == 3.0 && floor(grid.y) == 11.0)) {
            powered = 1.0;
            b = 0.71;
            a = 0.81;
        }
    }
    float heat = 0.77+0.23*sin(2.0*t+19.47*r);
    vec3 light = mix(vec3(0.21,0.633,1.217),vec3(2.31,1.14,0.372),step(0.311,b));
    vec3 inside = light*powered*heat*((0.051+sq(a)*a*3.19)*distanceGain)*(0.21+windows*1.271);
    float bars = smoothstep(0.018,0.047,abs(fract(f.x*5.0)-0.5));
    bars *= smoothstep(0.006,0.029,abs(f.y-0.319));
    float blind = 0.19+0.81*smoothstep(0.134,0.22,f.x+0.119*d.x+0.04*sin(b*91.0));
    float angle = d.x;
    if (abs(n.x)>0.5) { angle = d.z; }
    vec2 inset = f+vec2(angle,-d.y)*0.091/max(0.18,-dot(n,d));
    float recess = max(abs(inset.x-0.47)-hwid,abs(inset.y-0.436)-0.188);
    float shadow = 1.0-0.81*smoothstep(-0.007,0.012,recess);
    float lampShade = bell((inset.y-0.309)*59.0);
    float shade = (0.73+0.27*cos(87.1*inset.y))*step(b,0.81);
    inside *= mix((1.0-0.55*shade+2.9*lampShade)*shadow,1.0,farA);
    float roomAO = 0.247+0.59*damp+0.14*leak;
    vec3 glassCol = (vec3(0.008,0.024,0.034)+inside*blind)*(0.63+0.571*roomAO)*mix(0.111+0.889*bars,0.88,farA);
    float footprint = pitch*dist/max(200.0,resolution.y*2.62);
    float aa = 0.004+min(0.23,footprint*0.49);
    float blindBand = smoothstep(0.56,0.73,footprint);
    glassCol = mix(glassCol,vec3(0.019,0.031,0.046)+0.391*inside,blindBand);
    vec3 base = mix(wall,glassCol,1.0-smoothstep(-aa,aa,gap));
    base += inside*0.048*exp(-12.1*max(0.0,gap))*(0.26+damp);
    float sx = hw-u;
    vec3 tint = vec3(0.004,0.864,1.741);
    if (box.x < 0.0) { tint = vec3(1.553,0.004,0.244); }
    float nx = abs(sx-0.651);
    if (n.x > 0.5) { nx = abs(u+hw-3.11); }
    if (n.x < -0.5) { nx = abs(u+hw-2.23); }
    if ((id < 2 && abs(n.x)>0.5) || (id >= 2 && spec.z > 0.934)) {
        float lamp = bell(nx/0.064)+0.71*bell((nx-0.146)/0.034);
        if (id == 1 && n.x < 0.0) { nx = abs(u+hw-5.11); lamp = bell(nx/0.069)+0.41*bell((nx-0.213)/0.042); }
        float live = 0.81+0.13*sin(3.0*t+0.71*uv.y);
        float glow = (2.61+10.89*neon)*lamp*step(1.5,seed)+neon*exp(-nx*4.81)*grain*0.69;
        float wireDepth = exp(-min(nx*0.571,7.0));
        base += tint*wireDepth*(0.026+0.531*sill+0.219*leak)*grain;
        base += tint*live*glow;
        base += tint*0.004*neon*grain;
    }
    if (id < 2) {
        float wetEdge = bell((abs(f.x-0.49)-0.37)*46.31);
        float dirt = noise2(uv*vec2(11.81,1.271));
        float bean = noise2(uv*vec2(27.81,21.271));
        float lime = noise2(uv*vec2(1.78,0.93));
        float stain = smoothstep(0.381,0.711,0.73*lime+0.37*dirt);
        float edgeSpill = bell((f.y-0.77)*9.16);
        float streak = noise2(uv*vec2(37.0,0.44));
        float splash = (0.11+1.63*bean)*sq(grain)*stain;
        base *= 0.729+0.361*streak+0.21*lime;
        base += (vec3(0.041,0.056,0.057)+tint*0.082*edgeSpill)*splash;
        base += vec3(0.371,0.19,0.013)*edgeSpill*powered*bean*streak;
        base += (vec3(0.009,0.017,0.024)+tint*(0.039*wetEdge+0.005))*(0.177+1.471*dirt)*bean;
        base += vec3(0.27,0.063,0.009)*powered*exp(-5.311*abs(gap))*sq(grain);
    }
    if (id == 8) {
        float line = min(fract(grid.y/7.0),1.0-fract(grid.y/7.0));
        base += vec3(0.817,0.367,2.71)*(1.0-smoothstep(0.013,0.051,line))*neon*9.71*smoothstep(28.0,101.0,p.y);
    }
    if (dist < 108.0) {
        float ledge = bell((f.y-0.794)/0.019);
        float rails = 1.0-smoothstep(0.016,0.043,abs(fract(f.x*13.0)-0.5));
        rails *= step(0.601,f.y)*step(f.y,0.815);
        float shutter = max(rails,bell((f.y-0.607)/0.013));
        base = mix(base,vec3(0.009,0.012,0.021)+tint*(0.031*grain+0.14*exp(-nx)),shutter*0.92);
        base = mix(base,vec3(0.021,0.026,0.047)+tint*(0.043+0.47*exp(-nx))*grain,ledge);
        vec2 ac = (f-vec2(0.828,0.892))*vec2(1.21,1.0);
        if (abs(ac.x) < 0.116 && abs(ac.y) < 0.081 && b > 0.32) {
            float vent = 1.0-smoothstep(0.046,0.061,length(ac+vec2(0.033,0.0)));
            base = (vec3(0.054,0.068,0.093)+tint*0.081)*grain*(1.0-0.94*vent);
        }
        float conduit = 1.0-smoothstep(0.01,0.023,abs(f.x-0.946));
        base = mix(base,(vec3(0.041,0.053,0.076)+tint*0.046)*grain,conduit);
    }
    if (n.y > 0.5) {
        float boxes = step(0.619,noise2(p.xz*1.911));
        base = vec3(0.012,0.027,0.049)*grain+vec3(0.014,0.021,0.028)*boxes;
    }
    if (id > 2) {
        float vertical = abs(fract((u+hw)*0.301)-0.5);
        float bar = (1.0-smoothstep(0.014,0.047+0.032*farA,vertical));
        float edge = exp(-4.71*abs(abs(u)-hw));
        float edgeLight = 0.013+0.134*stack+0.069*belt;
        base = base*(1.0-0.68*bar)+vec3(0.193,0.437,0.718)*edgeLight*(bar*0.44+edge)*grain;
        base *= (0.831+0.361*abs(n.x))*(0.782+0.261*belt);
    }
    return base;
}
vec4 skyline(vec3 origin, vec3 way, float t, float back) {
    vec3 eye = origin;
    vec3 d = way;
    vec3 inv = reciprocal(d);
    int slot = int(clamp(floor(192.0*d.x/d.z)+256.0,0.0,511.0));
    vec3 seenFrom = origin;
    vec3 seenAlong = way;
    vec3 lens = vec3(0.0);
    float lensDist = 10000.0;
    float best = 870.0;
    int id = -1;
    vec4 boxHit = vec4(0.0);
    vec4 towerData = vec4(0.0);
    vec3 norm = vec3(0.0);
    int kind = 0;
    int pages = 2;
    if (moved && origin.z < -18.0) { pages = 4; }
    for (int sheet = 0; sheet < 4; sheet++) {
        if (sheet >= pages) { break; }
        int page = sheet%2;
        int row = sheet;
        if (moved) { row = 4*(sheet/2)+2*int(back)+page; }
        if (sheet == 2) {
            // From beyond the other half of the city, that half comes first.
            eye = faced(origin,1.0);
            d = faced(way,1.0);
            inv = reciprocal(d);
        }
        vec4 mask = texelFetch(sectorsTex,ivec2(slot,row),0);
        for (int k = 0; k < 4; k++) {
            uint bits = uint(mask[k]);
            for (int j = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                uint first = bits & (~bits+1u);
                int index = int(floatBitsToUint(float(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                int i = page*96+k*24+index;
                vec4 box = texelFetch(blocksTex,ivec2(0,i),0);
                if (d.z > 0.0 && box.y-box.w > best*d.z+eye.z+4.0) { continue; }
                if (d.z < 0.0 && box.y+box.w < best*d.z+eye.z-4.0) { continue; }
                vec4 info = texelFetch(blocksTex,ivec2(1,i),0);
                vec3 p = eye-vec3(box.x,info.x,box.y);
                float top = 7.17+11.66*info.z;
                if (i == 8) { top = 27.76; }
                vec2 glow = (p.xy+(-p.z/d.z)*d.xy-vec2(0.0,top))/max(1.0,abs(p.z));
                float beacon = bell(length(glow)*561.0)+0.091*bell(length(glow)*157.1);
                vec3 hot = vec3(1.239,0.013,0.077);
                if (i == 8) { hot = vec3(1.59,1.277,3.14); }
                if (beacon > 0.001 && -p.z*inv.z < lensDist) {
                    lens = hot*beacon*(0.14+0.81*sq(0.5+0.5*sin(3.0*t+39.61*info.y)));
                    lensDist = -p.z/d.z;
                }
                vec4 h = slab(p+vec3(0.0,172.0,0.0),inv,vec3(box.z,172.0,box.w));
                int m = 0;
                if (p.y+(box.y-eye.z)*d.y*inv.z > -abs(d.y*inv.z)*box.w) {
                    vec4 pent = slab(p-vec3(0.0,1.67,0.0),inv,vec3(0.506*box.z,1.72,0.594*box.w));
                    if (pent.a < h.a) { h = pent; m = 1; }
                    float width = 0.081+0.000831*box.y;
                    float ht = 3.75+5.83*info.z;
                    if (i == 8) {
                        ht = 14.0;
                        for (int tier = 0; tier < 4; tier++) {
                            float stepY = float(tier);
                            float wd = 6.18-1.31*stepY;
                            vec4 crown = slab(p-vec3(0.0,1.93+3.87*stepY,0.0),inv,vec3(wd,1.963,1.26*wd));
                            if (crown.a < h.a) { h = crown; m = 3; }
                        }
                    }
                    vec4 spire = slab(p-vec3(0.0,ht,0.0),inv,vec3(width,ht,width));
                    if (spire.a < h.a) { h = spire; m = 2; }
                }
                if (h.a < best) {
                    best = h.a;
                    id = i;
                    boxHit = box;
                    towerData = info;
                    norm = h.xyz;
                    kind = m;
                    seenFrom = eye;
                    seenAlong = d;
                }
            }
        }
    }
    if (id < 0) {
        vec2 q = screenOf(way);
        float clouds = fbm(q*vec2(6.61,11.72)+vec2(sin(t),cos(t))*0.349);
        return vec4(mix(vec3(0.007,0.039,0.073),vec3(0.047,0.321,0.621),sat(0.337+clouds*0.571-1.781*q.y))+lens,870.0);
    }
    vec3 pos = seenFrom+best*seenAlong;
    vec3 col = rooms(pos,seenAlong,norm,boxHit,towerData,id,best,t);
    if (kind == 1) { col *= 0.347; }
    if (kind == 2) {
        float height = 7.5+11.66*towerData.z;
        if (id == 8) { height = 28.0; }
        float beacon = smoothstep(height-0.97,height-0.491,pos.y-towerData.x);
        float blink = 0.48+0.52*sq(0.5+0.5*sin(3.0*t+39.61*towerData.y));
        col = vec3(0.013,0.017,0.027)+vec3(4.791,0.041,0.067)*blink*beacon;
    }
    if (id == 8) {
        if (kind == 3) {
            float rimEdge = bell((fract((pos.y-towerData.x)*0.2584)-0.87)*5.17);
            col = vec3(0.731,0.871,2.161)+vec3(4.91,3.19,6.31)*rimEdge;
        }
        float rim = bell((abs(pos.x-boxHit.x)-boxHit.z+0.37)*1.41);
        col += vec3(0.351,0.49,1.61)*((0.293+3.91*rim+0.491*float(kind))*smoothstep(24.0,105.0,pos.y));
    }
    return vec4(col+lens*(1.0-smoothstep(1.0,4.0,lensDist-best)),best);
}
// Intersect projecting service decks in the two nearest towers' facade frames.
// The front and flank share the same space, so rails stand proud of windows.
vec4 serviceDecks(vec3 eye, vec3 ray, vec4 behind, float t) {
    vec4 hit = behind;
    for (int i = 0; i < 3; i++) {
        vec4 box = texelFetch(blocksTex,ivec2(0,i),0);
        vec4 info = texelFetch(blocksTex,ivec2(1,i),0);
        if (ray.x*box.x <= 0.0 && !moved) { continue; }
        float side = (2.0*step(0.0,box.x)-1.0);
        float w = 2.617+info.z*0.714;
        for (int face = 0; face < 2; face++) {
            vec3 o = vec3(eye.x-box.x+box.z,eye.y-info.x,box.y-box.w-eye.z);
            vec3 d = vec3(ray.x,ray.y,-ray.z);
            float spanX = 2.0*box.z;
            if (face > 0) {
                o = vec3(eye.z-box.y+box.w,eye.y-info.x,side*(box.x-eye.x)-box.z);
                d = vec3(ray.z,ray.y,-side*ray.x);
                spanX = 2.0*box.w;
            }
            if (d.z >= -0.141 || o.z < 0.0) { continue; }
            float wallT = -o.z/d.z;
            float frontT = (0.881-o.z)/d.z;
            if (frontT >= hit.a) { continue; }
            vec3 inv = reciprocal(d);
            vec3 front = o+frontT*d;
            vec3 rear = o+wallT*d;
            if (min(front.x,rear.x) > spanX || max(front.x,rear.x) < 0.0) { continue; }
            vec3 tint = vec3(0.029,0.379,0.701);
            if (side < 0.0) { tint = vec3(1.113,0.007,0.194); }
            // Project a luminous tube, spine and bolted wall ties out beyond
            // the balcony cage. The collars cast dark gaps across the tube.
            if (face > 0 && i < 2) {
                float mount = 3.11;
                if (i == 1) { mount = 5.11; }
                vec3 delta = o-vec3(mount,-14.0,1.069);
                vec4 arch = slab(delta,inv,vec3(0.161,13.9,0.103));
                vec4 trim = slab(delta-vec3(0.29,0.31,-0.24),inv,vec3(0.046,14.1,0.087));
                float nearLine = min(trim.a,arch.a);
                if (nearLine < hit.a) {
                    vec3 point = delta+d*nearLine;
                    float wet = noise2(point.xy*vec2(143.7,69.0));
                    float gap = abs(fract((point.y-14.0)/2.716)-0.21);
                    float crossbar = smoothstep(0.011,0.034,gap);
                    float edge = bell((abs(point.x)-0.146)*81.7);
                    float tube = bell(point.x*17.0)+0.437*edge+bell(point.z*26.0);
                    if (trim.a < arch.a) { tube = 0.053; }
                    float pulse = (0.59+0.461*wet)+0.061*sin(4.0*t+0.331*point.y);
                    vec3 neonLight = tint*neon*pulse*(0.171+13.47*tube);
                    vec3 casing = vec3(0.017,0.019,0.027)+tint*wet*0.213;
                    hit = vec4(mix(casing,neonLight,crossbar),nearLine);
                }
            }
            float row = floor(-front.y/2.716);
            float unit = floor(front.x/w);
            for (int a = 0; a < 3; a++) {
                float column = unit+float(a)-1.0;
                float x = (column+0.481)*w;
                if (x > spanX-0.21 || x < 0.0) { continue; }
                for (int k = -1; k < 2; k++) {
                    float floorNum = row+float(k);
                    if (moved && floorNum < -40.0*(1.0-viewShift)) { continue; }
                    float y = -(floorNum+0.791)*2.716;
                    vec2 cell = vec2(column+39.0*float(i),floorNum+27.0*float(i));
                    float coin = hashCell(ivec2(cell+vec2(36.0,44.0)));
                    vec3 local = o-vec3(x,y,0.0);
                    if (coin < 0.421) {
                        vec4 h = slab(local-vec3(0.491,-0.24,0.231),inv,vec3(0.58,0.343,0.241));
                        if (h.a < hit.a) {
                            vec3 pp = local+d*h.a;
                            vec2 vent = pp.xy-vec2(0.36,-0.227);
                            float r = length(vent);
                            float cover = 0.31+0.69*noise2(pp.xy*11.71);
                            if (r < 0.271 && h.z > 0.0) {
                                float rotor = sq(sin(5.0*atan(vent.y,vent.x+0.000001)+9.0*r+2.0*t));
                                cover = 0.041+0.23*rotor+0.34*sq(sin(119.3*r))+1.61*bell((r-0.239)*107.3);
                            }
                            vec3 col = (vec3(0.081,0.079,0.093)+0.11*tint)*cover*(1.0+0.69*h.y);
                            hit = vec4(col,h.a);
                        }
                        continue;
                    }
                    vec4 plate = slab(local-vec3(0.0,0.0,0.43),inv,vec3(0.462*w,0.069,0.442));
                    float z = plate.a;
                    vec4 lip = slab(local-vec3(0.0,0.961,0.797),inv,vec3(0.461*w,0.027,0.029));
                    z = min(z,lip.a);
                    float z1 = (0.797-o.z)/d.z;
                    vec3 lattice = local+d*z1;
                    if (lattice.y > 0.0 && lattice.y < 0.961 && abs(lattice.x) < 0.461*w) {
                        float rib = abs(fract(lattice.x*5.44)-0.5);
                        if (rib < 0.085 || abs(lattice.y-0.327) < 0.013) { z = min(z,z1); }
                    }
                    float post = 0.45*w*(2.0*step(0.0,lattice.x)-1.0);
                    vec4 postHit = slab(local-vec3(post,0.487,0.791),inv,vec3(0.022,0.518,0.025));
                    z = min(z,postHit.a);
                    if (z < hit.a) {
                        vec3 p = local+z*d;
                        float wet = noise2(p.xy*43.712);
                        float grime = noise2(p.xz*5.76);
                        float inside = step(hashCell(ivec2(cell)),0.364);
                        float rim = bell((p.y-0.054)*91.6)+bell((p.y-0.968)*112.3);
                        vec3 color = vec3(0.009,0.012,0.021)*(0.157+0.84*grime);
                        color += vec3(0.207,0.075,0.009)*inside*rim;
                        color += tint*wet*(0.008+0.047*grime+0.341*rim);
                        hit = vec4(color,z);
                    }
                }
            }
        }
    }
    return hit;
}
float highwayX(float z) {
    return 0.139*z+0.066*z*sin(z*0.038-2.74)+0.013*z*sin(z*0.025+1.38);
}
// Piers stand every 17 m on both sides of the roof.
float pier(float n) {
    if (n < 0.0) { return n*17.0+15.0; }
    return n*17.0+2.0;
}
vec4 viaduct(vec3 eye, vec3 d, vec4 back, float t, float turned) {
    if ((d.y > -0.044 || abs(d.x) > 0.519) && (!moved || d.y > -0.004 || eye.y < -34.4)) { return back; }
    float dist = (-34.5-eye.y)/d.y;
    if (dist*d.z > 351.0) { return back; }
    vec3 p = eye+d*dist;
    float x = p.x-highwayX(along(p.z));
    // The traffic goes on through the roof's own tower, in the same lanes.
    float flow = 1.0;
    if (moved) {
        if (abs(p.z) > 351.0 || abs(x) > 90.0) { return back; }
        flow = (2.0*step(0.0,p.z)-1.0)*(1.0-2.0*turned);
    }
    vec3 base = vec3(0.0);
    if (abs(x) > 6.26 || dist > back.a) {
        float first = floor((p.z-2.0)/17.0);
        if (p.z < 0.0 && moved) { first = floor((p.z-15.0)/17.0); }
        float z = pier(first);
        vec3 inv = reciprocal(d);
        float best = back.a;
        for (int j = 1; j < 8; j++) {
            float sampleDist = (-34.5-0.236*float(j)-eye.y)/d.y;
            vec3 testPt = eye+d*sampleDist;
            if (sampleDist < best && abs(testPt.x-highwayX(along(testPt.z))) < 6.26) { best = sampleDist; }
        }
        float beamLight = 0.0;
        for (int j = 0; j < 21; j++) {
            if (z > 341.0 || z-1.56 > eye.z+best*d.z) { break; }
            vec4 h = slab(eye-vec3(highwayX(along(z)),-99.0,z),inv,vec3(1.421,64.5,1.521));
            vec4 beam = slab(eye-vec3(highwayX(along(z)),-36.27,z),inv,vec3(5.761,1.317,1.224));
            if (beam.a < h.a) { h = beam; }
            if (h.a < best) {
                best = h.a;
                beamLight = h.x*0.48+0.523;
            }
            z = pier(first+float(j)+1.0);
        }
        if (best == back.a) { return back; }
        return vec4(vec3(0.018,0.018,0.031)+beamLight*vec3(0.157,0.048,0.036),best);
    }
    float lane = abs(x);
    float far = along(p.z);
    float edge = bell((lane-5.87)*5.7);
    float divider = bell(x*3.3);
    float wet = noise2(vec2(p.x,far)*vec2(1.711,0.121));
    base = vec3(0.006,0.008,0.013)+vec3(0.021,0.027,0.037)*(wet+edge+divider);
    float tick = bell((fract(far/9.0)-0.5)*11.0);
    base += vec3(1.64,0.561,0.216)*edge*(0.64+13.7*tick);
    for (int i = 0; i < 4; i++) {
        float f = float(i);
        float speed = 3.0+f;
        float id = -(2.0*step(0.0,x*flow)-1.0)*(speed+1.0);
        float c = 0.849+1.331*f;
        float v = far/(11.72+f*1.91)+id*fract(time)+3.44*f;
        float n = 0.33+0.476*sin(v*6.2831853)+0.16*cos(12.56637*v);
        n *= 0.57+0.49*sin(4.17*f+3.0*t+0.133*far);
        float q = abs(lane-c-0.106*sin(0.133*far+f*2.51+2.0*t));
        float aa = max(0.029,dist/max(216.0,resolution.y)*0.37);
        float core = bell((q-0.296)/aa)*0.034/aa;
        float glow = bell(q*1.131);
        vec3 light = vec3(7.61,0.019,0.043);
        if (x*flow < 0.0) { light = vec3(6.91,3.016,1.21); }
        float tail = 0.14+1.41*sat(n)+2.19*bell((fract(v)-0.51)*4.79);
        base += light*tail*(core+0.019*glow*(0.333+wet))*traffic;
    }
    // Only the illuminated roadway carries a negative depth into the haze pass.
    return vec4(base,-dist);
}
// The tower under the roof, seen from outside.
vec4 home(vec3 eye, vec3 d, vec4 behind, float t) {
    vec4 edge = yard(eye,d,0.231);
    if (edge.x < 0.02 || edge.x >= edge.y || edge.x >= abs(behind.a)) { return behind; }
    vec3 p = eye+d*edge.x;
    if (p.y > 0.341) { return behind; }
    vec3 n = vec3(0.0,0.0,1.0);
    float deep = 5.1;
    if (edge.z == 2.0) { n = vec3(0.0,0.0,-1.0); }
    if (edge.z == 3.0) { n = vec3(1.0,0.0,0.0); deep = 3.313; }
    if (edge.z == 4.0) { n = vec3(-1.0,0.0,0.0); deep = 7.796; }
    vec3 col = rooms(p,d,n,vec4(-6.0,0.0,16.231,deep),vec4(0.341,0.31,0.62,0.47),2,edge.x,t);
    return vec4(col*smoothstep(-0.9,0.0,-0.341-p.y+0.2)+vec3(0.021,0.034,0.049)*(1.0-smoothstep(-0.9,0.0,-0.341-p.y+0.2)),edge.x);
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    camPhase = tau();
    baseEye = camera();
    vec3 eye = station();
    vec3 ray = gaze(uv);
    float t = camPhase;
    float back = 0.0;
    if (moved) {
        // An eye in a tower sees one dark tone. The next pass knows it by the zero.
        if (texelFetch(sectorsTex,ivec2(0,8),0).x > 0.5) { return vec4(0.0); }
        back = 1.0-step(0.0,ray.z);
        eye = faced(eye,back);
        ray = faced(ray,back);
        ray = vec3(ray.xy,max(0.00001,ray.z));
        float floorT = -eye.y/min(-0.00001,ray.y);
        vec4 edge = yard(eye,ray,0.0);
        float over = eye.y+ray.y*max(0.0,yard(eye,ray,0.231).x);
        if (ray.y < -0.02 && over > 0.341 && floorT > 0.0 && floorT < 10.0 && floorT > edge.x && floorT < edge.y) { return vec4(0.0,0.0,0.0,870.0); }
    } else if (ray.y < -0.05 && eye.y*(ray.z+ray.x*0.1391) < -ray.y*(4.473-0.1391*eye.x-eye.z)) {
        float floorT = -eye.y/ray.y;
        vec4 edge = yard(eye,ray,0.0);
        if (floorT>edge.x && floorT<edge.y) { return vec4(0.0,0.0,0.0,870.0); }
    }
    vec4 hit = skyline(eye,ray,t,back);
    hit = viaduct(eye,ray,hit,t,back);
    vec4 decks = serviceDecks(eye,ray,vec4(hit.rgb,abs(hit.a)),t);
    if (decks.a<abs(hit.a)) { hit = decks; }
    if (moved) { hit = home(eye,ray,hit,t); }
    return hit;
}

void main() { fragColor = draw(v_texCoord); }
