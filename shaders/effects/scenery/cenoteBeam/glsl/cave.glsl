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
uniform sampler2D plateTex;
uniform sampler2D bankTex;
uniform sampler2D waveTex;
uniform sampler2D fluxTex;
uniform sampler2D dayTex;
uniform sampler2D summitTex;
uniform sampler2D crownTex;
uniform sampler2D probeTex;
uniform sampler2D silverTex;
uniform sampler2D rimTex;
uniform sampler2D cellTex;
uniform sampler2D crestTex;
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
vec4 plateAt(vec2 uv) {
    vec2 size = vec2(textureSize(plateTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(plateTex,i,0),texelFetch(plateTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(plateTex,i+ivec2(0,1),0),texelFetch(plateTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 bankAt(vec2 uv) {
    vec2 size = vec2(textureSize(bankTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(bankTex,i,0),texelFetch(bankTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(bankTex,i+ivec2(0,1),0),texelFetch(bankTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 dayAt(vec2 uv) {
    vec2 size = vec2(textureSize(dayTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(dayTex,i,0),texelFetch(dayTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(dayTex,i+ivec2(0,1),0),texelFetch(dayTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec2 windowUV(vec2 p) {
    return (p-vec2(0.391,3.271))*(46.0/512.0)+vec2(0.5);
}
vec4 daylight(vec3 p) {
    return dayAt(windowUV(p.xz+sunSlope()*(6.631-p.y)));
}
float sunlightAt(vec3 p) {
    return daylight(p).w;
}
vec4 waveLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(waveTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(waveTex,a,0),texelFetch(waveTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(waveTex,a+ivec2(0,1),0),texelFetch(waveTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

vec4 fluxLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(fluxTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(fluxTex,a,0),texelFetch(fluxTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(fluxTex,a+ivec2(0,1),0),texelFetch(fluxTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}


vec2 seaUV(vec2 p) {
    return (fract(p/vec2(3.0,4.5))*vec2(384.0,576.0)+vec2(1.0))/vec2(386.0,578.0);
}

vec4 waveAt(vec2 p) { return waveLinear(seaUV(p)); }

float causticAt(vec2 p, float depth) {
    vec2 uv = (fract(p/vec2(3.0,4.5))*vec2(192.0,288.0)+vec2(1.0))/vec2(194.0,290.0);
    vec2 flux = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(0.961,2.392,depth));
}


vec4 rock(vec3 p) {
    vec3 q = shellCoord(p);
    return plateAt(chart(q));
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
vec2 groundUV(vec2 p) {
    return (p*27.0+vec2(320.0,216.0))/vec2(640.0,576.0);
}
float floorHeight(vec2 p) {
    return cellZ(clamp(p*27.0+vec2(319.5,215.5),vec2(0.0),vec2(638.999,574.999)),768);
}
float findBank(vec3 eye, vec3 ray, float limit) {
    if (eye.y>1.171 && ray.y>=0.0) { return limit; }
    vec2 start = eye.xz*27.0+vec2(319.5,215.5);
    vec2 slope = ray.xz*27.0;
    vec2 vel = mix(vec2(-1.0),vec2(1.0),step(vec2(0.0),slope))*max(vec2(0.00001),abs(slope));
    vec2 inv = vec2(1.0)/vel;
    vec2 side = step(vec2(0.0),slope);
    vec2 a = (vec2(0.0)-start)*inv;
    vec2 b = (vec2(638.99,574.99)-start)*inv;
    float nearD = max(0.0,max(min(a.x,b.x),min(a.y,b.y)));
    float farD = min(limit,min(max(a.x,b.x),max(a.y,b.y)));
    float d = nearD;
    if (eye.y>1.171) { d = max(d,(1.171-eye.y)/ray.y); }
    for (int j = 0; j<118; j++) {
        if (d>=farD) { break; }
        vec2 point = clamp(start+vel*d+(side-vec2(0.5))*0.00018,vec2(0.0),vec2(638.99,574.99));
        float h = eye.y+ray.y*d;
        float top = 0.0;
        float end = d;
        for (int level = 0; level<2; level++) {
            float size = 16.0-12.0*float(level);
            vec2 tile = floor(point/size);
            vec2 next = ((tile+side)*size-start)*inv;
            end = min(min(next.x,next.y),farD);
            if (level==0) {
                top = texelFetch(crownTex,ivec2(tile),0).x;
            } else {
                top = texelFetch(summitTex,ivec2(tile),0).x;
            }
            if (min(h,eye.y+ray.y*end)>top) { break; }
        }
        if (min(h,eye.y+ray.y*end)>top) { d = end+0.000001; continue; }
        vec2 tile = floor(point);
        vec2 next = ((tile+side)-start)*inv;
        end = min(min(next.x,next.y),farD);
        ivec2 ij = ivec2(tile);
        vec4 z = texelFetch(cellTex,ij+ivec2(0,768),0);
        // Along a ray the interpolated height in one texel is quadratic.
        vec2 f = clamp(start+vel*d-tile,vec2(0.0),vec2(1.0));
        vec2 delta = vel*(end-d);
        vec2 gradient = vec2(z.y-z.x,z.z-z.x);
        float curve = z.x+z.w-z.y-z.z;
        float c0 = h-z.x-dot(gradient,f)-curve*f.x*f.y;
        if (c0<=0.0) { return d; }
        float b0 = ray.y*(end-d)-dot(gradient,delta)-curve*dot(f.yx,delta);
        float a0 = -curve*delta.x*delta.y;
        float disc = b0*b0-4.0*a0*c0;
        if (disc>=0.0) {
            float den = sqrt(disc)-b0;
            if (den>=2.0*c0) { return d+(end-d)*2.0*c0/den; }
        }
        d = end+0.000001;
    }
    return limit;
}
float scanVault(vec3 eye, vec3 ray, float first, float limit) {
    float roof = (7.951-eye.y)/max(0.00001,ray.y);
    if (eye.y>=7.951) {
        roof = 0.0;
        if (ray.y<0.0) { roof = limit+1.0; }
    }
    float d = min(first,roof);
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
        if (d>=limit) { return limit; }
        float gap = vault(p);
        if (gap<0.0013) {
            for (int k = 0; k<6; k++) {
                float at = 0.5*(last+d);
                if (vault(eye+at*ray)>0.0) { last = at; } else { d = at; }
            }
            return d;
        }
        if (d>=roof) { return limit; }
        last = d;
        float stepLen = max(0.0171,mix(0.201,0.691,smoothstep(0.791,2.471,gap))*gap);
        if (p.y>4.57 && gap<1.191) { stepLen = max(0.0031,mix(0.171,0.133,smoothstep(0.16,0.4,gap))*gap); }
        d = min(d+stepLen,roof);
    }
    // A grazing ray may run along a ledge before fully crossing it.
    // Only rays that cleared the roof above can expose open sky.
    return min(limit,d);
}
float findVault(vec3 eye, vec3 ray, float limit) {
    return scanVault(eye,ray,0.0,limit);
}
vec3 karst(vec3 p, vec3 ray, float d, bool low, bool mirror) {
    vec3 n = vec3(0.0,1.0,0.0);
    vec3 e = vec3(0.031,0.0,0.0);
    float ao = 1.0;
    float deposit = 0.0;
    float moss = 0.0;
    float crust = 0.0;
    if (low) {
        vec4 h = bankAt(groundUV(p.xz));
        n = normalize(vec3(floorHeight(p.xz-e.xz)-floorHeight(p.xz+e.xz),0.062,floorHeight(p.xz-e.zx)-floorHeight(p.xz+e.zx)));
        ao = sat(0.689+0.39*h.y-0.3*h.w);
        deposit = 0.73*h.z;
        moss = h.z;
        crust = 0.587+0.811*h.y;
    } else {
        vec4 layer = rock(p);
        vec3 slope = vec3(vault(p+e)-vault(p-e),vault(p+e.yxz)-vault(p-e.yxz),vault(p+e.yzx)-vault(p-e.yzx));
        n = normalize(slope+vec3(0.0,-0.00001,0.0));
        float a = vault(p+0.187*n);
        float b = vault(p+0.671*n);
        ao = sat(0.211+1.97*a+0.731*b);
        deposit = layer.y;
        moss = layer.w;
        crust = layer.z;
    }
    vec2 q = p.xz+vec2(0.791,-1.17)*p.y;
    float bedding = noise2(vec2(q.x*2.611,p.y*9.371+0.29*q.y));
    float grains = noise2(q*27.9+vec2(p.y*21.91));
    float pits = noise2(q*53.31+vec2(grains*0.361));
    float fissure = noise2(vec2(q.x*2.7+q.y*5.891,p.y*1.187));
    float grain = 0.67+0.57*grains;
    if (!mirror) {
        float crack = abs(noise2(q*5.31+vec2(0.29*grains))-0.49);
        float f = 1.0-smoothstep(0.001,0.103,crack);
        grain *= (1.0-0.581*f)*(0.67+0.67*pits);
        vec3 abrasion = vec3(grains,noise2(p.yz*21.1+vec2(fissure)),noise2(p.xy*31.71))-vec3(0.5);
        n = normalize(n+0.41*abrasion);
    }
    vec3 sun = airSun();
    vec3 face = normalize(vec3(0.391,6.63,3.271)-p+vec3(0.0001));
    float key = sat(dot(n,face));
    float direct = sunlightAt(p)*sat(dot(n,sun));
    float wet = 1.0-smoothstep(-0.09,0.49,p.y+0.191*grains);
    float lime = sat(0.69*crust+0.291*bedding+0.31*fissure+0.39*deposit-0.211);
    vec3 base = mix(vec3(0.079,0.059,0.033),vec3(0.631,0.519,0.411),lime);
    float green = sat(0.91*foliage+0.79*moss+0.271*grain+0.39*n.y-0.691*wet);
    float lichen = smoothstep(0.857,1.131,0.59*moss+0.17*bedding+0.411*green+0.21*fissure+0.201*grains);
    base = mix(base,vec3(0.097,0.167,0.011)*(0.37+0.87*pits),lichen*green);
    base *= (1.0-0.53*wet)*grain;
    vec3 indirect = vec3(0.041,0.041,0.037)+vec3(0.493,0.477,0.417)*key*(0.47+0.63*sunbeam);
    float edge = bell(p.y*0.73);
    float pool = edge*(0.53-0.41*n.y);
    indirect += vec3(0.069,0.137,0.117)*pool;
    float wash = bell(0.671*(p.x+4.19))*bell(0.217*(p.z+0.13));
    wash += 0.67*bell(0.731*(p.x-3.391))*bell(0.471*(p.z-2.19));
    indirect += vec3(0.271,0.257,0.181)*wash*(0.17+0.83*key);
    float overhead = smoothstep(2.17,5.41,p.y);
    float west = bell((p.x+4.431)*0.217);
    float gleam = bell((p.z+0.31)*0.291)*west;
    float wrap = 0.331+0.739*sat(dot(n,normalize(vec3(0.31,0.711,-0.47))));
    indirect += vec3(0.221,0.187,0.107)*overhead*west*wrap;
    indirect += vec3(0.241,0.259,0.171)*(1.0-overhead)*(0.21+0.79*wrap);
    float ledge = (0.43+1.31*sunbeam)*gleam*wrap*sat(n.y+0.437);
    indirect += vec3(0.469,0.381,0.217)*ledge;
    vec3 c = base*indirect*ao*ao;
    c += base*vec3(2.11,1.98,1.413)*direct*(0.471+2.71*sunbeam);
    float sheen = pow(sat(dot(n,normalize(face-ray+vec3(0.0001)))),13.0);
    c += vec3(0.081,0.151,0.181)*sheen*ao*(0.137+0.731*wet+0.43*deposit);
    return c;
}

vec4 silverAt(vec2 uv) {
    vec2 size = vec2(textureSize(silverTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(silverTex,i,0),texelFetch(silverTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(silverTex,i+ivec2(0,1),0),texelFetch(silverTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
// Transport the reflected film with the rig. Use the same axes for
// projecting a wave reflection and for tracing the atlas texels.
vec3 reflectAxis(vec3 v) {
    return rigDirection(v,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0))*vec3(1.0,-1.0,1.0);
}
vec3 mirrorZ() {
    vec3 eye = camera();
    vec3 fwd = normalize(vec3(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    return normalize(mix(vec3(0.0,0.0,1.0),fwd,viewShift));
}
vec3 mirrorBounds(vec3 bx, vec3 by, vec3 bz) {
    float f = rigFov();
    vec2 a = resolution*f/(1.718*min(resolution.y,1.257*resolution.x));
    float r = sqrt(1.0+a.x*a.x);
    float expand = a.x+0.2*(r*r*(sqrt(max(0.0,1.0-by.y*by.y))+0.1)+a.y*r);
    float wide = 1.62*f+viewShift*max(0.0,expand-1.62*f);
    float low = -(a.y+0.2*sqrt((1.0+a.y*a.y)*(1.0+dot(a,a))));
    float k = abs(bx.y)*wide+bz.y;
    float y0 = 0.0;
    if (k+by.y*low>=0.0) { y0 = low; }
    else if (by.y>0.0) { y0 = min(0.0,-k/by.y); }
    float y1 = 0.994*f;
    if (resolution.x*16.0<resolution.y*9.0) { y1 += viewShift*max(0.0,-low-y1); }
    return vec3(wide,0.013+y0,y1);
}
vec2 mirrorCoord(vec3 axis, vec3 bx, vec3 by, vec3 bz, vec3 bounds) {
    vec2 q = vec2(dot(axis,bx),dot(axis,by))/max(0.1,dot(axis,bz));
    return vec2(0.5+0.5*q.x/bounds.x,(q.y-bounds.y)/(bounds.z-bounds.y));
}
vec3 mirrorAt(vec3 p, vec3 bounce) {
    vec3 eye = station()*vec3(1.0,-1.0,1.0);
    if (moved) { eye.y = min(-0.05,eye.y); }
    vec3 toPoint = p-eye;
    vec3 axis = toPoint+max(1.0,14.271-length(toPoint))*bounce;
    vec2 uv = axis.xy/max(0.1,axis.z);
    vec2 lookup = vec2(0.5+uv.x/3.24,(uv.y-0.013)/0.981);
    vec3 bx = vec3(0.0);
    vec3 by = vec3(0.0);
    vec3 bz = vec3(0.0);
    vec3 bounds = vec3(0.0);
    if (moved) {
        vec3 z = mirrorZ();
        vec3 x = normalize(cross(vec3(0.0,1.0,0.0),z));
        bx = reflectAxis(x);
        by = reflectAxis(-cross(z,x));
        bz = reflectAxis(z);
        bounds = mirrorBounds(bx,by,bz);
        lookup = mirrorCoord(axis,bx,by,bz,bounds);
    }
    vec4 estimate = silverAt(lookup);
    axis = toPoint+max(0.0,estimate.w-length(toPoint))*bounce;
    uv = axis.xy/max(0.1,axis.z);
    vec2 refined = vec2(0.5+uv.x/3.24,(uv.y-0.013)/0.981);
    if (moved) { refined = mirrorCoord(axis,bx,by,bz,bounds); }
    return mix(estimate.rgb,silverAt(refined).rgb,smoothstep(0.13,1.571,estimate.w));
}
vec4 envelope(vec2 uv) {
    vec2 size = vec2(textureSize(probeTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = texelFetch(probeTex,i,0);
    vec4 b = texelFetch(probeTex,i+ivec2(1,0),0);
    vec4 c = texelFetch(probeTex,i+ivec2(0,1),0);
    vec4 e = texelFetch(probeTex,i+ivec2(1),0);
    vec4 mean = mix(mix(a,b,f.x),mix(c,e,f.x),f.y);
    float lo = min(min(a.x,b.x),min(c.x,e.x));
    float hi = max(max(a.x,b.x),max(c.x,e.x));
    if (lo<0.0) {
        mean.x = -min(min(abs(a.x),abs(b.x)),min(abs(c.x),abs(e.x)));
    } else if (hi-lo>0.219) { mean.x = -lo; }
    return mean;
}
// Four heights of the interpolated wave cell in one fetch.
float waterHeight(vec2 p) {
    vec2 q = fract(p/vec2(3.0,4.5))*vec2(384.0,576.0)+vec2(0.5);
    vec4 h = texelFetch(crestTex,ivec2(floor(q)),0);
    vec2 f = fract(q);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
// Solve for the first crest crossing. The differential of this same
// wave is used for mirror rays and for the refracted light footprints.
float poolDistance(vec3 eye, vec3 ray) {
    if (ray.y> -0.023) { return 36.0; }
    float d = max(0.0,(eye.y-0.026)/(-ray.y));
    float end = min(33.0,(eye.y+0.026)/(-ray.y));
    if (d>end) { return 36.0; }
    float b = d;
    bool crossed = false;
    float stepSize = (end-d)*0.0625;
    for (int j = 0; j<16; j++) {
        b += stepSize;
        vec3 p = eye+ray*b;
        if (p.y<waterHeight(p.xz)) { crossed = true; break; }
        d = b;
    }
    if (!crossed) { return 36.0; }
    for (int j = 0; j<5; j++) {
        float m = (b+d)*0.5;
        vec3 p = eye+ray*m;
        if (p.y>waterHeight(p.xz)) { d = m; } else { b = m; }
    }
    return (b+d)*0.5;
}
vec3 poolNormal(vec2 p) {
    vec3 w = waveAt(p).xyz;
    vec2 cap = waveAt(2.77*p+vec2(0.613,1.183)).yz;
    vec2 d = p-vec2(-0.671,0.319);
    float dist = length(d);
    float ring = sin(26.71*dist-4.0*tau())*exp(-1.13*dist)*0.061*ripples;
    vec2 slant = w.yz+0.37*cap+ring*d/max(0.001,dist);
    return normalize(vec3(-slant.x,1.0,-slant.y));
}
vec3 poolLight(vec3 p, vec3 ray, vec3 n) {
    vec3 r = refract(ray,n,0.75019);
    float d = findBank(p,r,9.37);
    vec3 bed = p+d*r;
    vec4 strata = bankAt(groundUV(bed.xz));
    vec3 sun = underwaterSun();
    vec2 q = bed.xz-bed.y*sun.xz/sun.y;
    float beam = sunlightAt(vec3(q.x,0.0,q.y));
    float net = min(3.271,causticAt(q,-bed.y));
    float grit = noise2(bed.xz*31.71+vec2(strata.y));
    float groove = sq(2.0*noise2(bed.xz*9.171)-1.0);
    float e = 0.033;
    float x = floorHeight(bed.xz-vec2(e,0.0))-floorHeight(bed.xz+vec2(e,0.0));
    float z = floorHeight(bed.xz-vec2(0.0,e))-floorHeight(bed.xz+vec2(0.0,e));
    vec3 normal = normalize(vec3(x,e*2.0,z));
    float key = sat(dot(normal,sun));
    float occlusion = sat(0.623+0.91*strata.y-0.28*strata.w);
    vec3 rock = mix(vec3(0.059,0.111,0.047),vec3(0.59,0.531,0.307),sat(0.17+strata.z+strata.y));
    rock *= occlusion*(0.41+0.237*groove+0.71*grit);
    float sunlight = (0.43+sunbeam)*(0.061+1.27*beam+0.541*bell((bed.x+1.87)*0.371)*bell(bed.z*0.197));
    float condense = (1.0-caustics*0.91)+caustics*(0.087+0.811*sq(net*net));
    vec3 lit = rock*(vec3(0.039,0.063,0.049)+vec3(1.1,1.47,1.21)*sunlight*key*condense);
    vec3 trans = exp(-vec3(0.931,0.371,0.391)*d*(1.371-0.81*clarity));
    vec3 teal = vec3(0.001,0.021,0.023)+sunlight*vec3(0.001,0.451,0.417);
    return mix(teal,lit,trans);
}
vec4 cave(vec3 eye, vec3 ray, float limit, float hint) {
    float d = min(limit,hint);
    if (hint<0.0) {
        d = scanVault(eye,ray,max(0.0,-hint-0.197),limit);
    }
    if (d>0.113 && d<limit) {
        vec3 hit = eye+ray*d;
        float u = vault(hit);
        float du = vault(hit-0.091*ray)-u;
        d = min(limit,d+clamp(0.091*u/max(0.033,du),-0.097,0.097));
    }
    // A clear corner quartet can still straddle a thin pendant. Test
    // apparent sky directly, as well as surface estimates off the wall.
    if (d>=35.99 || (d<limit && abs(vault(eye+d*ray))>0.041)) {
        d = findVault(eye,ray,limit);
    }
    float bank = findBank(eye,ray,d);
    bool low = bank<d;
    d = min(d,bank);
    vec3 c = vec3(0.0);
    if (d<limit) {
        c = karst(eye+d*ray,ray,d,low,false);
    } else if (limit>35.0) {
        float top = (6.851-eye.y)/max(0.041,ray.y);
        vec2 q = eye.xz+top*ray.xz;
        vec2 v = (q-vec2(0.391,3.271))*vec2(0.91,0.713);
        vec2 back = eye.xy+ray.xy*(9.731-eye.z)/max(0.01,ray.z);
        vec2 canopy = back;
        if (moved) {
            // Unroll an integral number of trunks around the skylight.
            vec2 origin = eye.xz-vec2(0.391,3.271);
            float a = max(0.000001,dot(ray.xz,ray.xz));
            float b = dot(origin,ray.xz);
            float radius = 78.0/(1.91*6.28318530718);
            float reach = max(0.0,(sqrt(max(0.0,b*b+a*(radius*radius-dot(origin,origin))))-b)/a);
            vec2 ring = origin+ray.xz*reach;
            float angle = atan(ring.x,ring.y+0.000001);
            float tall = min(27.0,eye.y+ray.y*reach);
            back = mix(back,vec2(0.391+radius*angle,tall),viewShift);
            canopy = mix(canopy,vec2(0.391+ring.x,tall+0.53*(radius-ring.y)),viewShift);
        }
        vec2 high = turn(canopy-vec2(0.53,9.171),0.191)*vec2(0.621,0.527);
        vec4 lowTree = dayAt(windowUV(high+vec2(0.391,3.271)));
        vec4 crown = dayAt(windowUV(vec2(0.391,3.271)+turn(v*0.87,1.479)));
        float sky = sq(sat(1.0-0.411*length(v-vec2(0.471,0.091))));
        c = mix(crown.rgb,lowTree.rgb,0.071+0.681*crown.a);
        // Beyond the hanging roots, a taller stand breaks up the upper sky.
        vec2 branch = back*vec2(1.91,0.071);
        float bend = 0.163*sin(back.y*1.371+0.491*cos(tau()))+0.11*sin(4.31*back.y+0.61);
        branch.x += 0.671*cos(3.91*branch.y+mix(0.47,0.483321946706122,viewShift)*branch.x)+bend;
        float stem = abs(fract(branch.x)-0.5);
        float trunkId = floor(branch.x);
        float tree = hashCell(ivec2(vec2(trunkId,31.0)));
        if (moved) {
            float wrapped = trunkId-78.0*floor((trunkId+38.0)/78.0);
            tree = mix(tree,hashCell(ivec2(vec2(wrapped,31.0))),viewShift);
        }
        float width = 0.011+0.026*tree;
        float trunk = 1.0-smoothstep(width,width+0.061,stem);
        trunk *= 1.0-viewShift*smoothstep(14.0,26.0,back.y);
        trunk *= smoothstep(0.071,0.311,tree)*smoothstep(0.391,1.331,abs(back.x-0.51));
        c = mix(c,vec3(0.047,0.053,0.019),trunk*(0.83-0.171*crown.a));
        // A second level of leaf clusters projects past the near crown.
        vec2 spray = turn(high*0.94,0.611)+vec2(0.37,3.16);
        vec4 thicket = dayAt(windowUV(spray));
        float spread = smoothstep(0.11,0.9,0.339*length(v)+0.363*noise2(4.7*v));
        float dapple = (1.0-thicket.a)*spread;
        c = mix(c,thicket.rgb*vec3(0.63,0.931,0.511),0.631*dapple);
        sky *= (1.0-0.86*dapple)*(0.41+0.59*lowTree.a);
        c *= 0.161+0.86*sunbeam;
        c += vec3(0.693,1.06,1.21)*sky*(0.073+0.813*crown.a);
        c *= smoothstep(0.091,0.31,ray.y);
    }
    return vec4(c,d);
}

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
    float depth = poolDistance(eye,ray);
    vec4 info = envelope(uv);
    vec4 scene = cave(eye,ray,depth,info.x);
    if (depth<35.0 && scene.w>=depth) {
        vec3 p = eye+depth*ray;
        vec3 n = poolNormal(p.xz);
        vec3 underwater = poolLight(p,ray,n);
        vec3 bounce = reflect(ray,n);
        bounce.y = max(0.011,bounce.y);
        bounce = normalize(bounce);
        vec3 reflection = mirrorAt(p,bounce);
        float fresnel = 0.021+0.957*pow(1.0-sat(-dot(ray,n)),5.0);
        float glint = pow(sat(dot(airSun(),bounce)),371.0)*sunlightAt(p);
        vec3 c = mix(underwater,reflection,fresnel)+vec3(2.03,1.91,1.71)*glint;
        // A broad sky source grazes ripples inside the projected light.
        float glimmer = smoothstep(0.051,0.198,n.x-0.41*n.z);
        float poolRay = sunlightAt(p)*sunbeam*glimmer*glimmer;
        c += vec3(0.127,0.689,0.617)*poolRay*bell(0.277*length(p.xz+vec2(2.37,0.739)));
        scene = vec4(c,depth);
    }
    if (skipRock>0.0) { scene.w += skipRock; }
    return scene;
}

void main() { fragColor = draw(v_texCoord); }
