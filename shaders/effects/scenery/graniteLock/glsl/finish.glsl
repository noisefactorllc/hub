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
uniform float fill;
uniform float pressure;
uniform float lamps;
uniform float weather;
uniform float focus;
uniform float motes;
uniform sampler2D worldTex;
uniform sampler2D stoneTex;
uniform sampler2D woodTex;
uniform sampler2D binsTex;
uniform sampler2D crownTex;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tide() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float level() { return -0.291+0.761*fill+0.037*sin(2.0*tide()); }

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
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3(1.0,1.0,-1.0);
}

vec3 authoredEye() {
    float t = tide();
    return vec3(-2.465+0.876*(travel-0.5)+0.171*cos(t),1.916+0.487*(altitude-0.5),0.43+1.549*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 p = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),7.0);
    // Follow the channel at water level, lifting over the steps, gates and parapets.
    if (abs(p.x)>16.0) { p.x = sign(p.x)*(16.0+23.0*(1.0-exp(-(abs(p.x)-16.0)/23.0))); }
    float along = p.z-6.0;
    if (abs(along)>18.0) { p.z = 6.0+sign(along)*(18.0+15.0*(1.0-exp(-(abs(along)-18.0)/15.0))); }
    float bank = smoothstep(2.88,4.08,abs(p.x));
    float quay = (1.0-smoothstep(-2.06,-1.47,p.x))*smoothstep(-12.5,-10.5,p.z)*(1.0-smoothstep(8.1,10.2,p.z));
    float corridor = smoothstep(-5.1,-2.95,p.z)*(1.0-smoothstep(13.8,17.1,p.z));
    float crest = smoothstep(2.97,3.91,abs(p.x))*corridor;
    float sill = 1.0-smoothstep(2.4,5.4,abs(p.z-12.0));
    float landing = 1.0-smoothstep(2.1,4.9,abs(p.z+12.0));
    float floorY = max(level()+0.57,(1.41+0.73*smoothstep(3.91,9.27,p.z))*quay);
    floorY = max(floorY,bank*(3.09+3.91*smoothstep(4.13,7.22,abs(p.x))));
    floorY = max(floorY,max(6.34*crest,6.23*sill));
    floorY = max(floorY,3.38*landing);
    float grove = (1.0-smoothstep(3.6,7.9,abs(p.z-12.0)))*smoothstep(3.3,5.7,abs(p.x));
    floorY = max(floorY,8.96*grove);
    p.y = max(p.y,floorY);
    return p;
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float shift = length(camera()-authoredEye());
    float pivot = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    return smoothstep(0.0,1.0,max(shift*0.87,pivot*1.37));
}

vec3 viewRay(vec2 uv) {
    float narrow = 1.0-smoothstep(0.69,1.31,resolution.x/resolution.y);
    vec2 screen = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.271);
    if (rigChanged()) { screen *= rigFov(); }
    vec2 yz = turn(vec2(screen.y,1.024-0.031*narrow),-0.004+0.031*sin(tide()));
    vec2 xz = turn(vec2(screen.x,yz.y),-0.216-0.059*narrow+0.091*(travel-0.5));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,max(0.01,xz.y))); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 lantern(float k) {
    return vec3(-3.913,4.105-0.387*k,5.918+2.177*k);
}
float swing(float k) { return 0.071*sin(tide()*3.0+k*2.73)+0.039*sin(5.0*tide()+k); }
float flame(float k) { return (0.961+0.041*sin(tide()*7.0+2.19*k)+0.037*sin(tide()*11.0+1.31*k))*(0.17+1.611*lamps); }

// World-aligned sheets, each with its own wind phase and focus distance.
vec3 authoredScatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 5; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.56+0.04*z;
        vec2 flow = (p-(vec2(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.0024*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        fade *= 1.0-smoothstep(3.47,4.46,p.y);
        fade *= 1.0-smoothstep(0.054,0.094,length(delta));
        light += vec3(0.47,0.531,0.671)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes*(1.0-smoothstep(10.73,13.57,depth));
}

// Keep the gusts and shimmer of each spillway layer. The drifting cells
// carry particles with depth, so their glints stay round at grazing angles.
vec3 driftingMist(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    float limit = min(depth,13.57);
    if (limit <= 0.25 || motes <= 0.0) { return light; }
    vec3 sense = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    float slice = floor((eye.z-0.275)/2.45);
    float entry = 0.0;
    for (int k = 0; k < 7; k++) {
        float z = slice*2.45+1.5;
        float finishT = limit;
        if (abs(ray.z)>0.0000001) {
            finishT = clamp((z+1.225*sense.z-eye.z)/ray.z,entry,limit);
        }
        float span = clamp(0.56+0.04*z,0.62,1.012);
        vec2 wind = vec2(1.3*sin(t+z),0.56*cos(t*2.0+z));
        vec2 flow = (eye.xy+entry*ray.xy-wind)/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        vec2 spacing = vec2(span)/max(abs(ray.xy),vec2(0.0000001));
        vec2 nextT = vec2(entry)+(vec2(0.5)+sense.xy*(vec2(0.5)-fract(flow)))*spacing;
        for (int j = 0; j < 34; j++) {
            float id = hashCell(ivec2(cell));
            vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
            vec2 flutter = vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
            vec2 xy = (cell-flow+vec2(0.5)+(shift-vec2(0.5))*0.65-flutter)*span;
            float dz = 1.96*(hashCell(ivec2(cell+vec2(73.0,19.0)))-0.5)+0.09*cos(t+id*13.0);
            vec3 rel = vec3(xy+entry*ray.xy,z+dz-eye.z);
            float dist = dot(rel,ray);
            vec3 offset = rel-ray*dist;
            float d2 = dot(offset,offset);
            if (dist>0.25 && dist<limit && d2<sq(0.094*span)) {
                float y = eye.y+rel.y;
                float blur = 0.0024*abs(dist-6.0*focus-1.2);
                float rad = 0.0027+0.004*id+blur+dist*0.00074;
                float r = d2/sq(rad);
                float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
                fade *= (1.0-smoothstep(3.47,4.46,y))*smoothstep(-0.12,0.08,y-level());
                fade *= (1.0-smoothstep(0.054,0.094,sqrt(d2)/span))*(1.0-smoothstep(10.73,13.57,dist));
                light += vec3(0.47,0.531,0.671)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
            }
            float crossing = min(nextT.x,nextT.y);
            if (crossing>=finishT) { break; }
            vec2 advance = step(nextT,vec2(crossing));
            cell += sense.xy*advance;
            nextT += spacing*advance;
        }
        if (finishT>=limit) { break; }
        entry = finishT;
        slice += sense.z;
    }
    return light*motes;
}

vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    float motion = vistaMotion();
    if (motion<=0.0) { return authoredScatter(eye,ray,depth,t); }
    vec3 cloud = driftingMist(eye,ray,depth,t);
    if (motion>=1.0) { return cloud; }
    return mix(authoredScatter(eye,ray,depth,t),cloud,motion);
}

vec4 stoneAt(vec2 texel) {
    vec2 p = clamp(texel,vec2(0.0),vec2(766.999));
    ivec2 i = ivec2(p);
    vec2 f = fract(p);
    vec4 low = mix(texelFetch(stoneTex,i,0),texelFetch(stoneTex,i+ivec2(1,0),0),f.x);
    vec4 high = mix(texelFetch(stoneTex,i+ivec2(0,1),0),texelFetch(stoneTex,i+ivec2(1,1),0),f.x);
    return mix(low,high,f.y);
}
vec4 mineral(vec2 q) {
    return stoneAt(abs(fract(q*0.179)*2.0-vec2(1.0))*767.0);
}

vec3 lampAt(float j) {
    float a = swing(j);
    return lantern(j)-vec3(sin(a),cos(a),0.0)*0.379;
}
vec3 hue() { return vec3(1.0,0.331,0.061); }
vec3 lit(vec3 p, vec3 n, vec3 ray, vec3 albedo, float wet, float metal) {
    vec3 r = reflect(ray,n);
    float rim = pow(sat(1.0+dot(n,ray)),3.0);
    vec3 sky = vec3(0.255,0.396,0.682)*(0.591+0.311*n.y);
    vec3 spec = vec3(0.011,0.023,0.041)*rim;
    float top = sat(dot(r,normalize(vec3(-0.19,0.31,0.91))));
    float edge = smoothstep(0.031,0.531,r.y);
    spec += vec3(0.071,0.147,0.271)*(0.19+0.59*metal+1.31*wet)*edge;
    spec += vec3(0.219,0.371,0.731)*pow(top,51.0)*wet;
    vec3 c = albedo*sky+spec*(0.071+0.79*rim+0.37*wet);
    for (int k = 0; k<3; k++) {
        float j = float(k);
        vec3 l = lampAt(j)-p;
        float s = max(dot(l,l),0.001);
        vec3 key = l*inversesqrt(s);
        float shine = pow(sat(dot(r,key)),29.0+117.0*metal);
        vec3 gold = hue()*(1.71*flame(j)/(0.139+s+0.073*s*s));
        c += gold*(albedo*sat(dot(key,n))+vec3(shine*(0.391+1.31*wet+0.19*metal)));
    }
    vec3 street = vec3(-4.29,2.45,2.67)-p;
    float invD = 1.0/(0.48+dot(street,street));
    vec3 soft = hue()*lamps*invD;
    c += soft*(albedo*(0.45+1.21*sat(dot(n,normalize(street))))+vec3(0.071*rim));
    vec3 slit = vec3(1.041,2.841,11.69)-p;
    c += hue()*(0.317*wet+0.41*metal)*pow(sat(dot(r,normalize(slit))),23.0)*bell(slit.x*0.77);
    return c;
}

vec3 mooring() { return vec3(-3.428,0.819,3.965); }

float davit(vec3 p) {
    float r = length(p.xz);
    float shaft = max(r-0.217,abs(p.y-0.331)-0.337);
    float collar = length(vec2(r-0.211,p.y-0.639))-0.091;
    float cap = max(r-0.237,abs(p.y-0.619)-0.107);
    float foot = max(r-0.291,abs(p.y-0.071)-0.051);
    float plinth = max(max(abs(p.x),abs(p.z))-0.319,abs(p.y-0.024)-0.051);
    return min(min(shaft,collar),min(cap,min(foot,plinth)))-0.009;
}
vec4 moorAt(vec3 ray, vec4 hit) {
    vec3 post = mooring();
    vec3 origin = camera()-post;
    vec3 rel = origin-vec3(0.0,0.361,0.0);
    float mid = -dot(rel,ray);
    vec3 m = rel+ray*mid;
    if (dot(m,m)>0.431 || mid+0.66<=0.0001 || mid-0.66>hit.w) { return hit; }
    float d = max(0.0001,mid-0.66);
    for (int j = 0; j<19; j++) {
        if (d>=hit.w || d>mid+0.66) { break; }
        vec3 pos = origin+ray*d;
        float h = abs(davit(pos));
        if (h<0.0011) {
            vec3 e = vec3(0.003,0.0,0.0);
            vec3 n = normalize(vec3(davit(pos+e)-davit(pos-e),davit(pos+e.yxz)-davit(pos-e.yxz),davit(pos+e.zyx)-davit(pos-e.zyx))+vec3(0.000001));
            vec4 s = mineral(pos.xy*2.43+pos.zy);
            float corrosion = smoothstep(0.47,0.71,0.671*s.x+0.331*s.w+0.131*s.y);
            vec3 albedo = mix(vec3(0.011,0.016,0.023),vec3(0.289,0.116,0.041),corrosion);
            vec4 rain = mineral(pos.zy*3.619+pos.xz*13.1);
            n = normalize(n+0.277*(s.xyz-vec3(0.5))+0.158*(rain.xyz-vec3(0.5)));
            vec3 c = lit(pos+post,n,ray,albedo,1.0,1.0);
            float specular = pow(sat(dot(reflect(ray,n),normalize(vec3(-0.23,0.31,1.0)))),117.0);
            float dew = smoothstep(0.699,0.831,rain.x+0.14*s.z)*smoothstep(0.477,0.811,rain.w);
            float oxide = smoothstep(0.417,0.62,s.x+0.231*rain.y)*dew;
            c *= (0.361+0.33*smoothstep(0.0,0.37,abs(pos.y-0.291)))*(1.0-0.71*sat(n.y));
            c += vec3(0.161,0.279,0.51)*specular+vec3(0.16,0.32,0.73)*dew;
            float opening = smoothstep(0.116,0.241,pos.y);
            vec3 iron = vec3(0.016,0.019,0.027)*(0.273+0.771*rain.y);
            c = mix(iron,c,opening);
            c += hue()*oxide*lamps*(0.47+opening*(0.37+1.47*sat(n.y)));
            return vec4(c,d);
        }
        d += h;
    }
    return hit;
}

// Branches and spray are binned in camera space. Return the winning
// surface vectors to world space for lighting and twist along the rope.
vec3 woodVector(vec3 p) {
    if (!rigChanged()) { return p; }
    return vec3(dot(p,rigFrame(vec3(1.0,0.0,0.0))),
                dot(p,rigFrame(vec3(0.0,1.0,0.0))),
                dot(p,rigFrame(vec3(0.0,0.0,1.0))));
}

vec4 canopy(vec3 worldRay, vec4 bg) {
    vec3 ray = rigFrame(worldRay);
    if (ray.z <= 0.0) { return bg; }
    vec2 q = ray.xy/(abs(ray.xy)+vec2(ray.z));
    ivec2 cell = clamp(ivec2(floor((q+vec2(1.0))*vec2(28.0,23.0))),ivec2(0),ivec2(55,45));
    float nearest = bg.a;
    vec3 normal = vec3(0.0,1.0,0.0);
    vec3 point = vec3(0.0);
    vec3 tangent = vec3(0.0);
    float leaf = 0.0;
    int kind = -1;
    vec4 groups = texelFetch(crownTex,cell,0);
    uint activeGroups = uint(groups.x);
    uint fineGroups = uint(groups.y);
    for (int turnId = 0; turnId < 31; turnId++) {
        int i = 0;
        if (activeGroups != 0u) {
            i = int(floatBitsToUint(float(activeGroups & (~activeGroups+1u)))>>23u)-127;
            activeGroups = activeGroups & (activeGroups-1u);
        } else if (fineGroups != 0u) {
            i = 27+int(floatBitsToUint(float(fineGroups & (~fineGroups+1u)))>>23u)-127;
            fineGroups = fineGroups & (fineGroups-1u);
        } else { break; }
        int kindId = i;
        if (kindId >= 27) { kindId -= 22; }
        vec4 words = texelFetch(binsTex,cell+ivec2(56*i,0),0);
        if (dot(vec4(1.0),words)<0.5) { continue; }
        for (int lane = 0; lane < 4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j < 20; j++) {
                if (bits == 0u) { break; }
                int k = 20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 a = texelFetch(woodTex,ivec2(k,2*i),0);
                vec4 b = texelFetch(woodTex,ivec2(k,2*i+1),0);
                float tip = b.w;

                vec3 axis = b.xyz-a.xyz;
                vec3 proj = axis-ray*dot(ray,axis);
                float s = sat(-dot(proj,a.xyz)/max(0.000001,dot(proj,proj)));
                vec3 c = a.xyz+s*axis;
                float d = dot(ray,c);
                float w = mix(a.w,tip,s);
                vec3 delta = ray*d-c;
                float h = w*w-dot(delta,delta);
                if (h>0.0 && d-w < nearest && d+w > 0.0001) {
                    float hit = d-sqrt(h);
                    if (hit<=0.0001) { hit = d+sqrt(h); }
                    if (hit>0.0001 && hit<nearest) {
                        vec3 p = camera()+worldRay*hit;
                        if ((kindId>=13 && (k%4)!=0) || (i>=5 && i<13 && k%3==0)) {
                            vec4 detail = mineral((p.xy+p.z*vec2(0.531,-0.271))*4.91);
                            if (h<0.981*w*w && detail.y+0.36*detail.w<0.653+0.148*(1.0-h/(w*w))) { continue; }
                        }
                        nearest = hit;
                        normal = normalize(ray*hit-c);
                        point = p;
                        tangent = normalize(axis);
                        leaf = s;
                        kind = 0;
                        if (i>=3) { kind = 1; }
                        if (kindId>=5) { kind = 2; }
                        if (i>=5 && i<13 && k%3==0) { kind = 3; }
                        if (kindId>=13) { kind = 4; }
                    }
                }
            }
        }
    }
    if (kind<0) { return bg; }
    normal = woodVector(normal);
    tangent = woodVector(tangent);
    vec4 s = mineral(point.xy*7.31+point.zx);
    vec3 baseColor = vec3(0.719,0.416,0.182);
    float iron = 0.0;
    if (kind==1) { baseColor = vec3(0.047,0.031,0.027); iron = 1.0; }
    if (kind==2) { baseColor = vec3(0.348,0.249,0.052); }
    if (kind==3) { baseColor = mix(vec3(0.207,0.164,0.042),vec3(0.411,0.089,0.146),smoothstep(0.281,0.76,leaf)); }
    if (kind==4) { return vec4(vec3(0.007,0.011,0.023)*(s.x+0.471*normal.y+0.391),nearest); }
    vec3 light = lit(point,normal,worldRay,baseColor,0.27+0.41*iron,iron);
    if (kind==3) { light += vec3(0.422,0.097,0.176)*sq(s.y)*smoothstep(0.311,0.69,s.x); }
    if (kind==2) { light += hue()*0.093*s.y*leaf; }
    if (kind==0) { light += hue()*lamps*0.108*sq(s.z+0.47*max(0.0,normal.y)); }
    float twine = 0.71+0.31*sin(516.71*dot(point,tangent));
    if (kind!=0) { twine = 0.871; }
    return vec4(light*twine*(0.49+0.91*s.w),nearest);
}

vec3 sprayAt(vec3 worldRay, float depth) {
    vec3 ray = rigFrame(worldRay);
    if (ray.z<=0.00001) { return vec3(0.0); }
    vec2 q = ray.xy/(abs(ray.xy)+vec2(ray.z));
    ivec2 cell = clamp(ivec2(floor((q+vec2(1.0))*vec2(28.0,23.0))),ivec2(0),ivec2(55,45));
    float sum = 0.0;
    uint groups = uint(texelFetch(crownTex,cell,0).z);
    for (int turnId = 0; turnId < 9; turnId++) {
        if (groups == 0u) { break; }
        int i = 18+int(floatBitsToUint(float(groups & (~groups+1u)))>>23u)-127;
        groups = groups & (groups-1u);
        vec4 words = texelFetch(binsTex,cell+ivec2(56*i,0),0);
        if (dot(vec4(1.0),words)<0.5) { continue; }
        for (int lane = 0; lane < 4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j < 20; j++) {
                if (bits==0u) { break; }
                int k = 20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 a = texelFetch(woodTex,ivec2(k,2*i),0);
                float d = dot(a.xyz,ray);
                if (d<=0.0001 || d>=depth || a.w<=0.0001) { continue; }
                vec3 delta = ray*d-a.xyz;
                float f = dot(delta,delta)/sq(a.w);
                if (f<1.0) { sum += sq(1.0-f); }
            }
        }
    }
    return vec3(0.41,0.681,1.11)*(1.0-exp(-sum*0.831));
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 ray = viewRay(uv);
    // Compare opposing samples so a flat sloping wall cannot shadow
    // itself. Reject unrelated depths across the silhouette.
    if (sampleColor.a < 18.0) {
        ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
        float motion = vistaMotion();
        vec2 margin = vec2(min(pixel,hi-pixel));
        float shade = 0.0;
        for (int i = 0; i < 5; i++) {
            float a = float(i)*2.39996;
            vec2 span = vec2(cos(a),sin(a))*(2.7+float(i)*2.3)*(resolution.y/720.0);
            ivec2 offset = ivec2(round(span));
            float first = texelFetch(worldTex,clamp(pixel+offset,ivec2(0),hi),0).a;
            float second = texelFetch(worldTex,clamp(pixel-offset,ivec2(0),hi),0).a;
            vec2 over = abs(span)-margin;
            float paired = 1.0-motion*smoothstep(0.0,1.0,max(over.x,over.y));
            float v = 2.0*sampleColor.a-first-second;
            float gap = max(abs(sampleColor.a-first),abs(sampleColor.a-second));
            shade += paired*smoothstep(0.004,0.061,v)*(1.0-smoothstep(0.16,0.463,gap));
        }
        shade *= 1.0-motion*smoothstep(13.5,18.0,sampleColor.a);
        sampleColor = vec4(sampleColor.rgb*(1.0-0.061*shade),sampleColor.a);
    }
    sampleColor = canopy(ray,moorAt(ray,sampleColor));
    vec3 radiance = sampleColor.rgb+sprayAt(ray,sampleColor.a)+scatter(camera(),ray,sampleColor.a,6.28318530718*fract(time));
    float grain = (hashCell(ivec2(vec2(pixel)))-0.5)*0.007;
    return vec4(clamp(expose(radiance*vec3(1.106,1.076,1.088))+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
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
