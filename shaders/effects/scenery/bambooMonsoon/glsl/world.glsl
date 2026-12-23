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
uniform float rain;
uniform float lanterns;
uniform float mist;
uniform float wind;
uniform float focus;
uniform sampler2D stemTex;
uniform sampler2D listTex;
uniform sampler2D standTex;
uniform sampler2D stationTex;
uniform sampler2D bedTex;
uniform sampler2D patchTex;
uniform sampler2D mirrorTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

float pathX(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 0.807*sin(a+0.21)-0.339*cos(2.0*a+0.32)+0.16*sin(3.0*a-1.13);
}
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

vec3 trail(float t) {
    float z = fract(time)*PERIOD_Z+1.46*(approach-0.5);
    float bob = 0.026*sin(4.0*t);
    return vec3(pathX(z)+0.63*(travel-0.5),1.473+0.37*(altitude-0.5)+bob,z);
}

mat3 groveAxes(float t) {
    vec3 eye = trail(t);
    vec3 aim = vec3(pathX(eye.z+9.46),1.85+0.28*(altitude-0.5),eye.z+9.46);
    vec3 f = normalize(aim-eye);
    vec3 r = normalize(cross(vec3(0.0,1.0,0.0),f));
    return mat3(r,cross(f,r),f);
}

vec3 camera(float t) {
    vec3 eye = trail(t);
    if (rigChanged()) {
        mat3 axes = groveAxes(t);
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],3.65);
    }
    return eye;
}

mat3 groveFrame(float t) {
    mat3 a = groveAxes(t);
    return mat3(rigDirection(a[0],a[0],a[1],a[2]),rigDirection(a[1],a[0],a[1],a[2]),rigDirection(a[2],a[0],a[1],a[2]));
}

float lookBack(float t) {
    if (!rigChanged()) { return 0.0; }
    return 0.5*(1.0-clamp(groveFrame(t)[2].z*1.06,-1.0,1.0));
}

vec3 viewRay(vec2 uv, float t) {
    vec3 eye = camera(t);
    vec2 film = (uv-vec2(0.5))*resolution/max(1.0,min(resolution.y,resolution.x*1.24));
    vec3 aim = vec3(pathX(eye.z+9.46),1.85+0.28*(altitude-0.5),eye.z+9.46);
    vec3 f = normalize(aim-eye);
    vec3 r = normalize(cross(vec3(0.0,1.0,0.0),f));
    if (rigChanged()) { return normalize(groveFrame(t)*vec3(film*rigFov(),0.98)); }
    return normalize(0.98*f+r*film.x+cross(f,r)*film.y);
}
float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(ivec2(floor((vec2(i.x,y0))*vec2(71.0,83.0)+vec2(4.0,3.0)))),hash21(ivec2(floor((vec2(i.x+1.0,y0))*vec2(71.0,83.0)+vec2(4.0,3.0)))),u.x),
               mix(hash21(ivec2(floor((vec2(i.x,y1))*vec2(71.0,83.0)+vec2(4.0,3.0)))),hash21(ivec2(floor((vec2(i.x+1.0,y1))*vec2(71.0,83.0)+vec2(4.0,3.0)))),u.x),u.y);
}

float mineralAt(vec3 p, float cycles) {
    vec3 v = p*(cycles*64.0/PERIOD_Z);
    float y = floor(v.y);
    float f = fract(v.y);
    vec2 q = vec2(v.x+113.0*y,v.z);
    return mix(mappedNoise(q,cycles*64.0),mappedNoise(q+vec2(113.0,0.0),cycles*64.0),f*f*(3.0-2.0*f));
}

// Intersect a tapered circular frustum and close each end with a sphere.
// Keep the normal in world coordinates for grazing and wet-bark highlights.
vec4 limbHit(vec3 eye, vec3 ray, vec4 a, vec4 b, float clipDepth, float limit) {
    vec3 axis = b.xyz-a.xyz;
    float len = max(0.001,length(axis));
    axis /= len;
    vec3 q = eye-a.xyz;
    float w = dot(axis,ray);
    float s = dot(axis,q);
    float slope = (b.w-a.w)/len;
    vec3 delta = q-axis*s;
    vec3 v = ray-axis*w;
    float r = a.w+s*slope;
    float k = w*slope;
    float A = dot(v,v)-k*k;
    float B = dot(v,delta)-k*r;
    float C = dot(delta,delta)-r*r;
    float disc = B*B-A*C;
    float d = limit;
    vec3 normal = vec3(0.0);
    if (disc>0.0 && abs(A)>1e-7) {
        float t = (-B-sqrt(disc))/A;
        float h = s+t*w;
        if (h>=0.0 && h<=len && t>clipDepth && t<d) {
            d = t;
            normal = (delta+t*v)-axis*(slope*(r+k*t));
        }
    }
    float nearT = -dot(q,ray);
    vec3 da = q+ray*nearT;
    float da2 = a.w*a.w-dot(da,da);
    if (da2>0.0) {
        float t = nearT-sqrt(da2);
        if (t>clipDepth && t<d) { d = t; normal = q+t*ray; }
    }
    vec3 db = da-axis*len+ray*(w*len);
    float db2 = b.w*b.w-dot(db,db);
    if (db2>0.0) {
        float t = nearT+w*len-sqrt(db2);
        if (t>clipDepth && t<d) { d = t; normal = q-axis*len+t*ray; }
    }
    return vec4(normal,d);
}

vec4 forestTrace(vec3 eye, vec3 ray, float limit, int layer) {
    // A reflected ray only sees geometry above the water plane.
    float clipDepth = 0.025;
    float caneOrigin = 0.5*floor(2.0*eye.z-55.0*lookBack(TAU*fract(time)))-eye.z;
    if (layer==1) { clipDepth = -eye.y/max(0.0001,ray.y); }
    vec2 uv = ray.xy/max(ray.z,0.001)*vec2(0.3125,0.45)+vec2(0.5);
    if (rigChanged()) {
        vec3 direction = ray;
        if (layer%2==1) { direction.y = -direction.y; }
        vec3 localDir = transpose(groveFrame(TAU*fract(time)))*direction;
        uv = localDir.xy/max(localDir.z,0.001)*vec2(0.3125,0.45)+vec2(0.5);
    }
    ivec2 tile = ivec2(clamp(uv,vec2(0.0),vec2(0.99999))*vec2(72.0,48.0));
    vec4 closest = vec4(0.0,0.0,0.0,limit);
    vec4 jump = texelFetch(standTex,tile+ivec2(0,48*layer),0);
    for (int block = 0; block<2; block++) {
        uint activeSet = uint(jump[block]);
        for (int j = 0; j<16; j++) {
            if (activeSet==0u) { break; }
            uint lowest = activeSet & (~activeSet+1u);
            int col = int(floatBitsToUint(float(lowest)) >> 23u)-127;
            activeSet = activeSet & (activeSet-1u);
            int groupId = block*16+col;
            // Include the two rear stands, cell phase and full cane lean.
            // Cover both rows including the full lean, radius and wind.
            float band = caneOrigin+float(groupId);
            if (band-2.94>max(0.0,closest.w*ray.z)) { return closest; }
            if (band<min(0.0,closest.w*ray.z)) { continue; }
            vec4 bits = texelFetch(listTex,tile+ivec2((groupId%16)*72,layer*96+48*block),0);
            uint left = uint(bits.x) | (uint(bits.y)<<16u);
            uint right = uint(bits.z) | (uint(bits.w)<<16u);
            for (int i = 0; i<64; i++) {
                uint mask = left;
                int offset = 0;
                if (left==0u) { mask = right; offset = 32; }
                if (mask==0u) { break; }
                uint lowBit = mask & (~mask+1u);
                int index = int(floatBitsToUint(float(lowBit)) >> 23u)-127;
                if (offset==0) { left = left & (left-1u); }
                else { right = right & (right-1u); }
                int id = groupId*64+offset+index;
                vec4 a = texelFetch(stemTex,ivec2(id,0),0);
                vec4 b = texelFetch(stemTex,ivec2(id,1),0);
                vec4 hit = limbHit(eye,ray,a,b,clipDepth,closest.w);
                if (hit.w<closest.w) { closest = vec4(normalize(hit.xyz+vec3(0.000001))*(float(id)+1.0),hit.w); }
            }
        }
    }
    return closest;
}

// The roof, collar, fluted neck and pierced firebox share the same
// profile in both views. The air behind the openings is empty.
vec2 toro(vec3 p, float size) {
    float r = length(p.xz);
    float box = max(abs(p.x),abs(p.z));
    float oct = max(box,0.7071*(abs(p.x)+abs(p.z)));
    float base = max(abs(p.y-0.09)-0.137,box-0.319+0.223*p.y);
    float skirt = max(abs(p.y-0.236)-0.052,oct-0.185+0.46*(p.y-0.23));
    float trunk = max(abs(p.y-0.503)-0.239,oct-0.102+0.012*sin(p.y*8.22));
    float ring = max(abs(p.y-0.72)-0.041,oct-0.147);
    float seat = max(abs(p.y-0.798)-0.061,oct-0.201-0.97*(p.y-0.798));
    seat = min(seat,max(abs(p.y-0.879)-0.032,oct-0.274));
    float chamber = max(box-0.167,abs(p.y-1.073)-0.169);
    float cutout = max(min(abs(p.x),abs(p.z))-0.092,abs(p.y-1.073)-0.111);
    chamber = max(chamber,-cutout);
    float apex = 1.437-0.165*smoothstep(0.02,0.319,oct);
    float rim = 1.168+0.071*smoothstep(0.244,0.374,oct);
    float cap = max(oct-0.368,max(rim-p.y,p.y-apex));
    float knob = length(vec2(r,1.06*(p.y-1.471)))-0.094;
    float top = max(abs(p.y-1.571)-0.057,r-0.052+0.61*(p.y-1.571));
    float d = min(min(min(base,skirt),min(trunk,ring)),min(min(seat,chamber),min(cap,min(knob,top))));
    float flame = length((p-vec3(0.0,1.055,0.0))*vec3(1.04,0.68,1.04))-0.063;
    if (size>0.717 && flame<d) { return vec2(flame,1.0); }
    return vec2(d,0.0);
}

vec4 station(float k, float side) {
    float id = wrapMod(k,4.0);
    float seed = hash21(ivec2(floor((vec2(id+6.0,side))*vec2(71.0,83.0)+vec2(4.0,3.0))));
    float a = 0.75+0.21*seed;
    float z = (k+0.921+0.13*seed+0.11*side)*6.0;
    float offset = 1.69+0.11*seed;
    float plinth = -0.031;
    if (fract(k)>0.1) {
        offset = 1.97+0.18*seed;
        a = 0.624+0.091*seed;
        plinth = 0.019;
    }
    return vec4(pathX(z)+side*offset,0.081*sin(z*TAU/12.0)+plinth,z,a);
}

vec4 toroHit(vec3 eye, vec3 ray, float limit, float start) {
    float d = limit;
    float face = -1.0;
    float key = floor(eye.z/6.0-4.0*lookBack(TAU*fract(time)))-2.0;
    float sideHit = 0.0;
    float keyHit = 0.0;
    for (int j = 0; j<14; j++) {
        float k = key+0.5*float(j);
        if (6.0*k+4.48>eye.z+max(start*ray.z,d*ray.z)) { break; }
        if (6.0*k+7.34<eye.z+min(start*ray.z,d*ray.z)) { continue; }
        for (int i = 0; i<2; i++) {
            float side = 2.0*float(i)-1.0;
            vec4 s = texelFetch(stationTex,ivec2(j,i),0);
            vec3 rel = eye-s.xyz;
            float a = start;
            float end = d;
            if (abs(ray.z)<0.000001) {
                if (abs(rel.z)>0.378*s.w) { continue; }
            } else {
                float z0 = (-0.378*s.w-rel.z)/ray.z;
                float z1 = ( 0.378*s.w-rel.z)/ray.z;
                a = max(start,min(z0,z1));
                end = min(d,max(z0,z1));
            }
            if (end<a) { continue; }
            vec3 mid = rel+ray*(0.5*(a+end));
            if (abs(mid.x)>0.378*s.w+0.5*(end-a)*abs(ray.x) || abs(mid.y-0.799*s.w)>0.863*s.w+0.5*(end-a)*abs(ray.y)) { continue; }
            for (int l = 0; l<45; l++) {
                if (a>=end) { break; }
                vec2 h = toro((rel+ray*a)/s.w,s.w);
                if (h.x<0.001+0.00032*a) {
                    d = a;
                    keyHit = k;
                    sideHit = side;
                    face = h.y;
                    break;
                }
                a += s.w*max(0.001,0.81*h.x);
            }
        }
    }
    return vec4(keyHit,sideHit,face,d);
}

float lanternLight(vec4 place, float t) {
    float f = 0.67+0.49*lanterns;
    float phase = TAU*place.z/6.0;
    float warm = smoothstep(0.717,0.757,place.w);
    return warm*f*(0.879+0.086*sin(7.0*t+phase)+0.035*sin(13.0*t-3.0*phase));
}

vec3 lantern(vec3 p, vec3 ray, vec4 hit, float t) {
    vec4 s = station(hit.x,hit.y);
    vec3 q = (p-s.xyz)/s.w;
    float hot = lanternLight(s,t);
    if (hit.z>0.5) { return vec3(0.059,0.039,0.011)+vec3(5.16,2.19,0.47)*hot; }
    vec2 e = vec2(0.0025,0.0);
    float h = toro(q,s.w).x;
    vec3 n = normalize(vec3(toro(q+e.xyy,s.w).x,toro(q+e.yxy,s.w).x,toro(q+e.yyx,s.w).x)-vec3(h)+vec3(0.000001));
    float lichen = mineralAt(q,3.0);
    float grit = mineralAt(q,34.0);
    float dust = mineralAt(q,58.0);
    float stain = mineralAt(q,9.0);
    float erosion = 0.42*stain+0.28*lichen+0.39*grit+0.33*dust;
    float tuft = smoothstep(0.54,0.86,0.31*n.y+0.73*lichen+0.45*grit-0.224);
    vec3 stone = mix(vec3(0.153,0.147,0.132),vec3(0.133,0.185,0.052),tuft);
    vec3 surf = normalize(n+vec3(lichen-0.5,grit-0.5,dust-0.5)*0.46);
    float ao = smoothstep(0.0,0.17,q.y)*(1.0-0.41*exp(-sq((q.y-0.711)*14.7)));
    vec3 base = stone*erosion*erosion*(0.43+0.63*grit+0.69*dust)*ao;
    vec3 fill = vec3(0.51,0.566,0.57)+vec3(0.64,0.84,0.93)*sat(dot(surf,normalize(vec3(-hit.y,1.82,0.97))));
    vec3 toFire = vec3(0.0,1.06,0.0)-q;
    float light = sat(dot(surf,normalize(toFire)))*hot*exp(-dot(toFire,toFire)*18.7);
    float shine = pow(sat(dot(reflect(ray,surf),normalize(vec3(0.25,0.62,0.89)))),11.0);
    return base*fill+vec3(1.07,0.382,0.058)*light*(0.73+0.49*grit)+vec3(0.086,0.117,0.16)*shine;
}

vec3 stalk(vec3 p, vec4 hit, vec3 ray, float t) {
    int id = int(round(length(hit.xyz)))-1;
    vec4 foot = texelFetch(stemTex,ivec2(clamp(id,0,2047),0),0);
    vec3 n = normalize(hit.xyz);
    float seed = fract(13.73*foot.w+0.42*foot.x);
    float course = p.y*(1.89+0.48*seed)+4.93*seed;
    float y = fract(course)-0.5;
    // Close the grain around the entire culm, including its reflected side.
    float az = atan(n.x,-n.z+0.00001)/TAU;
    float pitch = hit.w/(0.765625*max(0.021,foot.w)*TAU*min(resolution.y,resolution.x*1.24)*max(0.23,-dot(n,ray)));
    float ridge = smoothstep(0.004,0.018,abs(y+0.015))*(1.0-smoothstep(0.020,0.035,abs(y)));
    float channel = 1.0-smoothstep(0.0,0.024,abs(y-0.032));
    float grain = mix(0.5,mappedNoise(vec2(p.y*1.69,az*123.0+seed*36.0),123.0),1.0-smoothstep(0.33,1.43,pitch*123.0));
    float mold = mappedNoise(vec2(p.y*6.92,az*12.0+seed*27.0),12.0);
    float drops = mix(0.5,mappedNoise(vec2(p.y*39.83,az*63.0+seed),63.0),1.0-smoothstep(0.36,1.53,pitch*63.0));
    vec3 skin = mix(vec3(0.074,0.142,0.04),vec3(0.232,0.291,0.125),seed);
    skin = mix(skin,vec3(0.175,0.181,0.141),smoothstep(0.59,0.85,mold+0.13*drops));
    float bloom = exp(-max(0.0,y+0.46)*6.7);
    skin += vec3(0.034,0.048,0.033)*bloom;
    vec3 seam = mix(skin,vec3(0.231,0.211,0.113),0.71*ridge)*(1.0-0.83*channel);
    vec3 normal = normalize(n+vec3(grain-0.5,0.024*(drops-0.4),mold-0.5)*0.14+vec3(0.0,0.73*ridge,0.0));
    vec3 sky = normalize(vec3(0.28*sign(pathX(p.z)-p.x),0.79,0.56));
    float light = sat(dot(normal,sky));
    float wet = pow(sat(dot(reflect(ray,normal),normalize(vec3(0.32,0.32,0.83)))),37.0);
    float occl = smoothstep(0.0,0.81,p.y)*(1.0-smoothstep(2.52,7.3,abs(p.x-pathX(p.z))));
    float speckle = smoothstep(0.81,0.961,drops);
    float inset = smoothstep(0.28,0.87,mappedNoise(vec2(p.x*1.93-0.72*p.y,p.z*1.5+0.26*p.y),36.0));
    vec3 lum = seam*(0.36+0.88*light+0.22*inset)*(0.17+0.91*grain+0.59*drops+0.12*mold)*(0.64+0.36*inset);
    float rim = pow(1.0-sat(dot(normal,-ray)),5.0);
    vec3 spec = vec3(0.55,0.75,0.86)*(0.032*rim+0.009*speckle+wet*0.231)*(0.51+rain*0.49);
    return (lum+spec)*(0.21+occl*0.79);
}

// Leaf blades grow in opposing fans along a fine drooping rachis.
// The same ranks of sprays occlude the stems, sky and reflected grove.
float frond(vec2 uv, float key) {
    float ax = abs(uv.x);
    float y = uv.y+0.38*ax*ax+0.074*sin(3.0*uv.x+key);
    float twig = 1.0-smoothstep(0.005,0.022,abs(y));
    float width = 0.264*(1.0-0.32*ax);
    float k = floor((uv.x+0.61*y)*6.7);
    float w = fract((uv.x+0.61*y)*6.7);
    float id = hash21(ivec2(floor((vec2(k,key))*vec2(71.0,83.0)+vec2(4.0,3.0))));
    float u = abs(y)/(width*(0.55+0.83*id));
    float f = abs(w-0.5+0.179*sin(3.11*u));
    float blade = 1.0-smoothstep(0.0,0.081,f-0.30*sat(3.65*u*(1.0-u)));
    return max(blade*(1.0-smoothstep(0.89,1.01,u)),twig)*(1.0-smoothstep(0.56,0.96,ax));
}
vec3 canopy(vec3 eye, vec3 ray, float limit, vec3 bg, float t, vec3 axis) {
    vec3 col = vec3(0.0);
    float through = 1.0;
    for (int i = 0; i<12; i++) {
        float across = dot(axis,ray);
        if (abs(across)<0.001) { break; }
        float row = floor(dot(axis,eye)*0.5)+sign(across)*float(i);
        float k = wrapMod(row,12.0);
        float d = (row*2.0+0.75-dot(axis,eye))/across;
        if (d>=limit || through<0.029) { break; }
        if (d<0.61 || eye.y+ray.y*d<0.0) { continue; }
        vec3 p = eye+ray*d;
        float x = p.x-pathX(p.z);
        float outer = smoothstep(1.87,4.12,abs(x));
        float vault = smoothstep(2.44,6.41,p.y+0.30*abs(x));
        float edge = max(vault,0.87*outer);
        if (rigChanged()) {
            // Feather the windward leaves around the tips of the culms.
            edge *= 1.0-smoothstep(9.06,10.85,p.y+0.37*sin(1.83*x+1.1*k));
        }
        if (edge<0.13) { continue; }
        float gust = 0.16*wind*sin(t+0.82*x+2.67*k);
        vec2 q = vec2(x+gust,p.y+0.47*gust)+vec2(13.5*k,2.65*k);
        if (axis.x>0.5) { q.x = p.z+gust+13.5*k; }
        if (axis.y>0.5) { q.y = p.z+0.47*gust+2.65*k; }
        float bough = mappedNoise(q*vec2(0.77,1.17),256.0);
        float clump = mappedNoise(q*vec2(2.41,1.96),512.0);
        if (axis.x>0.5) {
            bough = mappedNoise(vec2(q.y*1.17,q.x*0.75),18.0);
            clump = mappedNoise(vec2(q.y*1.96,q.x*(58.0/24.0)),58.0);
        } else if (axis.y>0.5) {
            bough = mappedNoise(q*vec2(0.77,28.0/24.0),28.0);
            clump = mappedNoise(q*vec2(2.41,47.0/24.0),47.0);
        }
        float mass = bough*0.52+clump*0.48;
        if (mass+0.25*edge<0.49) { continue; }
        vec2 u = vec2(q.x+0.23*q.y,q.y-0.21*q.x);
        vec2 uvLeaf = u*vec2(0.47,0.99);
        if (axis.x>0.5) {
            uvLeaf = vec2(u.x*(11.0/24.0),q.y*0.99-q.x*(5.0/24.0));
        } else if (axis.y>0.5) {
            uvLeaf = vec2(q.x*0.47+q.y*0.125,u.y);
        }
        float strand = frond((fract(uvLeaf)-vec2(0.5))*vec2(1.83,1.03),k);
        float needles = mappedNoise(vec2(q.x*23.74+q.y*13.9,q.y*6.73),1024.0);
        float fleck = mappedNoise(vec2(q.x*12.37-q.y*10.32,q.y*22.71),2048.0);
        if (axis.x>0.5) {
            needles = mappedNoise(vec2(q.y*6.73,q.x*23.75+q.y*13.9),570.0);
            fleck = mappedNoise(vec2(q.y*22.71,q.x*12.375-q.y*10.32),297.0);
        } else if (axis.y>0.5) {
            needles = mappedNoise(vec2(q.x*23.74,q.y*6.75+q.x*13.9),162.0);
            fleck = mappedNoise(vec2(q.x*12.37,q.y*22.75-q.x*10.32),546.0);
        }
        float bulk = mass*0.53+needles*0.32+fleck*0.15;
        float a = smoothstep(0.658,0.742,bulk+0.167*edge);
        a = max(a,strand*0.99)*smoothstep(0.09,0.65,edge)*smoothstep(0.0,0.66,limit-d);
        a *= smoothstep(0.61,1.34,d)*(1.0-smoothstep(18.3,21.24,d));
        float silver = smoothstep(0.53,0.92,fleck*0.68+0.51*needles-0.13*clump);
        float back = sat(1.0-0.15*abs(x))*smoothstep(2.7,7.8,p.y);
        vec3 green = mix(vec3(0.016,0.038,0.011),vec3(0.142,0.25,0.061),sq(needles)*bough);
        vec3 leavesLit = green*(0.54+0.94*fleck+2.59*back)+vec3(0.105,0.16,0.18)*silver*silver;
        leavesLit *= 1.0-0.36*strand;
        leavesLit += vec3(0.093,0.138,0.128)*smoothstep(5.8,22.0,d);
        col += leavesLit*a*through;
        through *= 1.0-a;
    }
    return col+bg*through;
}
vec3 roof(vec3 eye, vec3 ray, float limit, vec3 bg, float t) {
    // The crowns extend over the path. Cross the lateral rows or
    // overhead boughs when the sightline lies in the main row planes.
    vec3 base = canopy(eye,ray,limit,bg,t,vec3(0.0,0.0,1.0));
    if (!rigChanged()) { return base; }
    float crownView = smoothstep(6.3,10.5,eye.y)*smoothstep(0.19,0.74,-ray.y);
    if (abs(ray.z)>=0.34 && crownView<=0.0) { return base; }
    float over = max(crownView,smoothstep(0.52,0.83,abs(ray.y)));
    vec3 side = bg;
    if (over<1.0) { side = canopy(eye,ray,limit,bg,t,vec3(1.0,0.0,0.0)); }
    if (over>0.0) { side = mix(side,canopy(eye,ray,limit,bg,t,vec3(0.0,1.0,0.0)),over); }
    return mix(side,base,(1.0-crownView)*smoothstep(0.06,0.34,abs(ray.z)));
}

vec3 groveSky(vec3 ray) {
    float cleft = exp(-sq((ray.x-0.07)*4.5))*smoothstep(0.012,0.51,ray.y);
    return vec3(0.046,0.073,0.058)+vec3(2.53,3.35,3.44)*cleft;
}
vec3 humidAir(vec3 p, vec3 ray, float depth, vec3 col) {
    float shaft = pow(sat(dot(ray,normalize(vec3(0.08,0.42,1.0)))),14.0);
    float distanceFade = smoothstep(17.0,25.4,depth);
    float haze = 1.0-exp(-max(0.0,depth-1.40)*(0.043+0.039*mist));
    vec3 fog = vec3(0.134,0.171,0.157)+vec3(0.81,0.924,0.961)*shaft;
    vec3 c = mix(col,fog,haze*haze);
    if (distanceFade>0.0) {
        float t = TAU*fract(time);
        vec3 eye = camera(t);
        vec3 farColor = groveSky(ray);
        for (int j = 0; j<4; j++) {
            float i = float(j);
            vec3 q = eye+ray*(43.0-i*4.84);
            float x = q.x-pathX(q.z);
            float rise = 1.97+abs(x)*0.94+0.23*sin(x*1.58)+0.82*(3.0-i);
            float tier = mineralAt(q*vec3(0.63,0.61,1.0),1.0);
            float foliage = mineralAt(q,3.0);
            float edge = rise+tier*2.43+foliage*1.08;
            float stand = mappedNoise(vec2(x*2.86+q.y*0.21,q.z),24.0);
            float seeds = mappedNoise(vec2(x*14.71+q.y*7.23,q.z*6.0),144.0);
            float mask = smoothstep(-0.97,0.46,edge-q.y);
            float gap = 1.0-smoothstep(0.46,0.78,stand);
            vec3 leavesColor = vec3(0.017,0.039,0.011)*(0.48*seeds+0.51*tier+foliage);
            float distant = mappedNoise(vec2(x*3.9+q.y*0.41,q.y*0.63),64.0);
            float leaf = mappedNoise(vec2(x*16.3+q.y*2.7,q.y*14.61),128.0);
            vec3 distanceMist = fog*(0.758-0.103*i)*(0.32+0.26*tier+0.11*seeds+0.52*distant+0.48*leaf);
            farColor = mix(farColor,distanceMist+leavesColor,mask*(0.71+0.23*gap));
        }
        c = mix(c,farColor,distanceFade);
    }
    return c;
}
// Continue the banks under the outer rows. Fold only the forest
// floor, never the central path or the drainage channel.
float bankX(float x) {
    if (abs(x)<=5.95 || !rigChanged()) { return x; }
    return sign(x)*(4.05+abs(wrapMod(abs(x)-5.95,3.8)-1.9));
}

vec4 readBed(vec2 p) {
    vec2 q = vec2(clamp(bankX(p.x)*53.333333+319.5,0.0,638.999),clamp(wrapMod(p.y/0.025-0.5,960.0),0.0,959.9999));
    ivec2 i = ivec2(q);
    ivec2 j = ivec2(i.x,(i.y+1)%960);
    vec2 f = fract(q);
    return mix(mix(texelFetch(bedTex,i,0),texelFetch(bedTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(bedTex,j,0),texelFetch(bedTex,j+ivec2(1,0),0),f.x),f.y);
}

float heightAt(vec2 p) {
    vec2 q = vec2(clamp(bankX(p.x)*53.333333+319.5,0.0,638.999),clamp(wrapMod(p.y/0.025-0.5,960.0),0.0,959.9999));
    vec4 c = texelFetch(patchTex,ivec2(q),0);
    vec2 f = fract(q);
    return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}

float floorDepth(vec3 eye, vec3 ray) {
    float d = 0.63;
    float prev = 0.0;
    float entry = 0.0;
    if (rigChanged()) {
        if (eye.y>4.05) {
            if (ray.y>=-0.0001) { return -1.0; }
            entry = (4.05-eye.y)/ray.y;
        }
        prev = entry;
        d = entry+0.005;
    }
    for (int i = 0; i<224; i++) {
        vec3 p = eye+d*ray;
        if (rigChanged()) {
            if (p.y>4.06 || d-entry>=26.5) { break; }
        } else if (abs(p.x)>5.95 || p.y>3.78 || d>=26.5) { break; }
        float delta = p.y-heightAt(p.xz);
        if (delta<=0.0) {
            float lo = prev;
            float hi = d;
            for (int j = 0; j<6; j++) {
                float mid = 0.5*(lo+hi);
                vec3 pt = eye+ray*mid;
                if (pt.y<heightAt(pt.xz)) { hi = mid; } else { lo = mid; }
            }
            return hi;
        }
        prev = d;
        float clearance = max(0.0,1.75-abs(p.x-pathX(p.z)))/max(0.08,abs(ray.x)+0.56*abs(ray.z));
        float stride = max(0.0,p.y-0.156)/max(0.022,-ray.y);
        float grazing = max(0.0,float(i)-93.0);
        float advance = 0.008+0.0021*(d-entry)+0.000024*grazing*grazing;
        d += max(max(advance,0.264*delta),min(clearance,stride));
    }
    return -1.0;
}

// Distort the mirror image around local impacts in the gutter and
// shallow depressions in the stone. The mirror pass uses a virtual eye.
vec3 reflection(vec2 uv) {
    vec2 extent = vec2(textureSize(mirrorTex,0));
    vec2 q = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(mirrorTex,i,0).rgb,texelFetch(mirrorTex,i+ivec2(1,0),0).rgb,f.x),
               mix(texelFetch(mirrorTex,i+ivec2(0,1),0).rgb,texelFetch(mirrorTex,i+ivec2(1),0).rgb,f.x),f.y);
}

vec2 ripple(vec2 p, float t) {
    vec2 uv = p*3.0;
    vec2 cell = floor(uv);
    vec2 id = vec2(cell.x,wrapMod(cell.y,72.0));
    float seed = hash21(ivec2(floor((id)*vec2(71.0,83.0)+vec2(4.0,3.0))));
    vec2 r = fract(uv)-vec2(0.34)-0.32*vec2(seed,hash21(ivec2(floor((id+vec2(31.0,4.0))*vec2(71.0,83.0)+vec2(4.0,3.0)))));
    float h = length(r);
    float phase = fract(t*3.0/TAU+seed);
    float wave = h-0.32*phase;
    float d = sin(wave*71.0)*exp(-sq(wave*12.0))*(1.0-phase);
    return r/max(0.01,h)*d*smoothstep(0.0,0.11,phase)*(1.0-smoothstep(0.225,0.332,h));
}

// Project the pixel onto the sloping pavement. Integrate microstructure
// into its mean as the sample spans more than a noise cell.
float gravel(vec3 p, float freq, float span) {
    float fade = smoothstep(0.34,1.35,span*freq);
    if (fade>=1.0) { return 0.5; }
    return mix(mineralAt(p,freq),0.5,fade);
}

vec3 paving(vec2 uv, vec3 p, vec3 ray, float depth, float t) {
    float x = abs(p.x-pathX(p.z));
    vec4 bed = readBed(p.xz);
    vec2 e = vec2(0.012+0.0011*depth,0.0);
    vec2 g = vec2(heightAt(p.xz-e)-heightAt(p.xz+e),heightAt(p.xz-e.yx)-heightAt(p.xz+e.yx));
    vec3 n = normalize(vec3(g.x,2.0*e.x,g.y));
    float footprint = depth/(0.765625*0.98*min(resolution.y,resolution.x*1.24)*max(0.16,abs(dot(n,ray))));
    float span = footprint*(64.0/PERIOD_Z);
    float grit = gravel(p,29.0,span);
    float mica = gravel(p,46.0,span);
    float vein = gravel(p,4.0,span);
    float patchy = gravel(p,1.0,span);
    float chips = gravel(p,13.0,span);
    float dirt = 0.51*grit+0.26*mica+0.33*chips+0.38*vein;
    vec3 stone = mix(vec3(0.079,0.086,0.09),vec3(0.264,0.253,0.231),bed.z);
    float joint = 1.0-bed.y;
    float wet = sat(bed.w*0.88+rain*0.32-0.16*chips);
    float growth = smoothstep(0.616,0.833,0.26*patchy+0.26*vein+0.31*chips+0.16*grit+0.16*joint);
    vec3 moss = mix(vec3(0.017,0.037,0.006),vec3(0.114,0.197,0.048),dirt*grit);
    vec3 base = mix(stone,moss,growth);
    float ao = 0.67+0.33*bed.y;
    if (x>=1.51 && x<1.70) {
        base = vec3(0.011,0.018,0.012);
        wet = 1.0;
        n = vec3(0.0,1.0,0.0);
    } else if (x>=1.70) {
        float dark = smoothstep(0.54,0.78,0.65*bed.y+0.51*patchy);
        vec3 soil = mix(vec3(0.085,0.058,0.029),vec3(0.14,0.132,0.099),bed.z);
        base = mix(soil,moss,smoothstep(0.32,0.74,0.63*dirt+0.36*patchy+0.18*n.y-0.35*dark));
        ao = smoothstep(0.13,0.71,bed.w)*0.64+0.36;
        wet = 0.08+0.13*dark;
        float straw = mappedNoise(vec2(p.x*68.31+63.1*p.y-0.126*sin(p.z*TAU),p.z*11.0),264.0);
        base += vec3(0.206,0.146,0.066)*smoothstep(0.68,0.885,straw)*(1.0-smoothstep(0.008,0.024,footprint));
    }
    vec3 sky = vec3(0.84,0.97,1.09)*(0.42+0.58*sat(n.y));
    float aoLamp = 1.0;
    vec3 light = vec3(0.0);
    float glint = 0.0;
    float k = floor(p.z/6.0-0.914);
    for (int j = -1; j<2; j++) {
        for (int m = 0; m<2; m++) {
            vec4 s = station(k+float(j),2.0*float(m)-1.0);
            vec3 l = s.xyz-p;
            aoLamp *= 1.0-0.93*exp(-dot(l.xz,l.xz)*8.13);
            l.y += s.w*1.06;
            float pathLight = lanternLight(s,t);
            vec3 bounce = normalize(l);
            float shine = sat(dot(bounce,reflect(ray,vec3(0.0,1.0,0.0))));
            glint += pathLight*pow(shine,24.0)*exp(-sq((ray.x-bounce.x)*7.0)-0.11*dot(l,l));
            light += vec3(0.317,0.146,0.032)*pathLight*sat(dot(n,normalize(l)))*exp(-dot(l,l)*0.71);
        }
    }
    vec3 rgb = base*(sky+light)*aoLamp*ao*sq(0.032+1.28*dirt);
    if (x>=1.7) {
        float mud = smoothstep(0.31,0.78,vein*0.54+patchy*0.58);
        rgb = mix(rgb,vec3(0.093,0.066,0.04)*dirt,0.33*mud);
    }
    if (x<1.7) {
        vec2 rippleN = rain*(1.0-smoothstep(0.012,0.046,footprint))*(ripple(p.xz,t)+0.74*ripple(p.xz+vec2(2.61,0.48),t));
        float gutter = smoothstep(1.46,1.51,x);
        vec2 offset = n.xz*0.179+vec2(grit-0.5,mica-0.5)*mix(0.029,0.006,gutter)+rippleN*0.035;
        vec3 reflected = reflection(uv+offset);
        float fres = 0.191+0.69*pow(1.0-sat(-dot(n,ray)),3.0);
        float mask = sat(1.09*wet+0.31*vein)*(1.0-0.86*growth);
        rgb = mix(rgb,reflected,mask*fres);
        rgb += vec3(0.774,0.323,0.066)*glint*mask*sat(0.13+0.8*grit+0.54*n.x);
        rgb += vec3(0.116,0.154,0.16)*length(rippleN)*wet;
    }
    return rgb;
}

// Each crown grows out of the sampled bank. Intersect the arch of the
// fronds, then cut the radial pinnae back toward each central stem.
vec4 ferns(vec3 eye, vec3 ray, vec4 bg, float t, int layer, float clipDepth) {
    // Composite the two closest silhouettes back to front. Faint
    // tips transmit the depth behind them to the rain and mist.
    vec4 nearLeaf = vec4(0.0);
    vec4 farLeaf = vec4(0.0);
    float firstD = bg.a;
    float secondD = bg.a;
    float fernOrigin = floor(1.5*eye.z-39.0*lookBack(TAU*fract(time)))-1.5*eye.z;
    vec2 uv = ray.xy/max(ray.z,0.001)*vec2(0.3125,0.45)+vec2(0.5);
    if (rigChanged()) {
        vec3 direction = ray;
        if (layer%2==1) { direction.y = -direction.y; }
        vec3 localDir = transpose(groveFrame(TAU*fract(time)))*direction;
        uv = localDir.xy/max(localDir.z,0.001)*vec2(0.3125,0.45)+vec2(0.5);
    }
    ivec2 tile = ivec2(clamp(uv,vec2(0.0),vec2(0.99999))*vec2(72.0,48.0));
    float A = dot(ray.xz,ray.xz);
    vec4 jump = texelFetch(standTex,tile+ivec2(0,48*layer),0);
    for (int block = 0; block<2; block++) {
        uint activeSet = uint(jump[block]);
        for (int j = 0; j<16; j++) {
            if (activeSet==0u) { break; }
            uint lowest = activeSet & (~activeSet+1u);
            int groupIndex = int(floatBitsToUint(float(lowest)) >> 23u)-127;
            activeSet = activeSet & (activeSet-1u);
            int groupId = block*16+groupIndex;
            float rowZ = fernOrigin+float(groupId*2);
            if (rowZ-12.66>max(0.0,1.5*secondD*ray.z)) { break; }
            if (rowZ-9.30<min(0.0,1.5*secondD*ray.z)) { continue; }
            vec4 bits = texelFetch(listTex,tile+ivec2((groupId%16)*72,layer*96+48*block),0);
            uint left = uint(bits.x) | (uint(bits.y)<<16u);
            uint right = uint(bits.z) | (uint(bits.w)<<16u);
            for (int i = 0; i<64; i++) {
                uint mask = left;
                int offset = 0;
                if (left==0u) { mask = right; offset = 32; }
                if (mask==0u) { break; }
                uint lowBit = mask & (~mask+1u);
                int index = int(floatBitsToUint(float(lowBit)) >> 23u)-127;
                if (offset==0) { left = left & (left-1u); }
                else { right = right & (right-1u); }
                int id = groupId*64+offset+index;
                vec4 bush = texelFetch(stemTex,ivec2(id,2),0);
                vec2 root = bush.xz;
                float radius = bush.w;
                vec2 q = eye.xz-root;
                float along = dot(q,ray.xz);
                float D = along*along-A*(dot(q,q)-radius*radius);
                if (D<0.0 || along>0.0) { continue; }
                vec4 seed = texelFetch(stemTex,ivec2(id,3),0);
                vec2 key = seed.xy;
                float a = seed.z;
                float b = seed.w;
                float h = 0.24+0.28*b;
                float rootY = bush.y;
                float inv = radius*radius/h;
                float B = along+0.5*ray.y*inv;
                float C = dot(q,q)+(eye.y-rootY-h)*inv;
                float disc = B*B-A*C;
                if (disc<0.0) { continue; }
                for (int side = 0; side<2; side++) {
                    float d = (-B+(2.0*float(side)-1.0)*sqrt(disc))/max(0.001,A);
                    if (d>secondD || d<max(0.2,clipDepth)) { continue; }
                    vec2 leaf = q+ray.xz*d;
                    float u = length(leaf)/radius;
                    if (u>1.0) { continue; }
                    float tilt = 0.082*wind*sin(t+2.9*root.x+3.7*b);
                    float angle = atan(leaf.y,leaf.x+0.000001)+tilt+1.31*a;
                    float count = 7.0+floor(5.0*b);
                    float w = (angle+0.142*u*u*sin(angle*3.0+4.35*a))*count/TAU;
                    float ribs = hash21(ivec2(floor((vec2(wrapMod(floor(w),count),key.y+key.x))*vec2(71.0,83.0)+vec2(4.0,3.0))));
                    u *= 0.91+0.33*ribs;
                    float az = abs(fract(w)-0.5)*u;
                    float taper = 4.0*u*(1.0-u);
                    float blade = 0.184*taper*abs(sin((u*15.0-az*5.2)*3.14159))+0.007;
                    float opacity = 1.0-smoothstep(blade-0.011,blade+0.012,az);
                    if (opacity<0.04) { continue; }
                    float vein = 1.0-smoothstep(0.0,0.014,az);
                    float shine = sq(sat(0.46+0.61*cos(angle+0.76)*u+0.19*cos(u*71.1)));
                    float scatter = 0.16+0.43*b+0.35*sq(sin(28.0*az+11.3*u));
                    vec3 fern = mix(vec3(0.025,0.076,0.008),vec3(0.229,0.383,0.053),scatter);
                    fern *= (0.17+0.51*taper+0.32*vein)*(0.31+1.06*ribs);
                    fern += vec3(0.127,0.194,0.21)*shine*scatter*scatter;
                    float sideLight = sign(root.x-pathX(root.y));
                    float stationId = floor(root.y/6.0-0.49-0.11*sideLight);
                    vec4 fixture = station(stationId,sideLight);
                    vec3 delta = fixture.xyz+vec3(0.0,1.06*fixture.w,0.0)-(eye+ray*d);
                    float glow = lanternLight(fixture,t)*exp(-2.18*dot(delta,delta));
                    fern += vec3(0.438,0.252,0.047)*glow*(0.37+0.64*vein+shine);
                    if (d<firstD) {
                        secondD = firstD;
                        farLeaf = nearLeaf;
                        firstD = d;
                        nearLeaf = vec4(fern,opacity);
                    } else {
                        secondD = d;
                        farLeaf = vec4(fern,opacity);
                    }
                }
            }
        }
    }
    vec3 behind = mix(bg.rgb,farLeaf.rgb,farLeaf.a);
    float depth = bg.a;
    if (farLeaf.a>=0.5) { depth = secondD; }
    if (nearLeaf.a>=0.5) { depth = firstD; }
    return vec4(mix(behind,nearLeaf.rgb,nearLeaf.a),depth);
}

vec3 crowns(vec3 eye, vec3 ray, float depth, vec3 bg, float t) {
    // The same wet foliage seen from above. Integrate between the cane
    // tips and the bent branches, stopping at the first solid object.
    vec3 cloud = vec3(0.364,0.441,0.418);
    vec3 zenith = vec3(0.174,0.296,0.349)+vec3(0.27)*pow(sat(dot(ray,normalize(vec3(0.15,0.46,1.0)))),9.0);
    vec3 air = mix(cloud,zenith,smoothstep(-0.02,0.54,ray.y));
    if (ray.y>=-0.001 && eye.y>=12.45) { return air; }
    float reach = min(118.0,(eye.y-10.62)/max(0.001,-ray.y));
    float mistDistance = max(0.0,reach);
    float haze = mix(1.0-exp(-mistDistance*0.014),1.0,smoothstep(51.0,111.0,mistDistance));
    if (haze>=1.0) { return air; }
    float farBlend = smoothstep(17.2,30.0,reach);
    vec3 under = mix(bg,vec3(0.031,0.061,0.037),farBlend);
    float top = max(0.0,(eye.y-12.45)/max(0.001,-ray.y));
    float stride = min(2.6,0.53/max(0.055,-ray.y));
    float endAt = mix(depth,122.0,farBlend);
    vec3 lit = vec3(0.0);
    float trans = 1.0;
    for (int j = 0; j<10; j++) {
        float d = top+(float(j)+0.31)*stride;
        if (d>endAt || d>116.0 || trans<0.028) { break; }
        vec3 p = eye+ray*d;
        if (p.y<7.22 || p.y>12.45) { break; }
        float x = p.x-pathX(p.z);
        float lane = smoothstep(0.38,2.96,abs(x));
        float gust = wind*0.18*sin(2.0*t+0.53*p.x+TAU*(p.z/8.0));
        vec2 q = vec2(p.x+gust,p.z);
        float bank = mappedNoise(q*vec2(0.41,10.0/24.0),10.0);
        float spray = mappedNoise(q*vec2(1.97,37.0/24.0)+p.y*0.33,37.0);
        float high = 11.02+0.98*bank+0.41*spray-1.97*(1.0-lane);
        float fill = smoothstep(-0.23,0.48,high-p.y);
        if (fill<=0.0) { continue; }
        vec2 tips = vec2(q.x*1.3+q.y*0.25,q.y*1.5-0.34*q.x)+p.y*0.37;
        float sprig = frond((fract(tips)-vec2(0.5))*vec2(1.65,1.12),floor(p.y*1.4));
        float blade = mappedNoise(vec2(13.13*q.x+9.0*q.y,16.0*q.y-3.14*q.x)+p.y*2.88,384.0);
        float a = fill*max(sprig,smoothstep(0.27,0.76,0.71*blade+0.39*spray+0.14*lane))*mix(0.34,1.0,lane);
        float shade = smoothstep(7.22,11.8,p.y)*(0.53+0.47*bank);
        vec3 leaf = mix(vec3(0.016,0.038,0.011),vec3(0.19,0.316,0.09),shade)*(0.58+0.67*blade);
        leaf += vec3(0.20,0.28,0.26)*smoothstep(0.72,0.96,blade)*shade;
        lit += trans*a*leaf;
        trans *= 1.0-a;
    }
    return mix(lit+trans*under,air,haze);
}

vec4 draw(vec2 uv) {
    float t = TAU*fract(time);
    vec3 eye = camera(t);
    vec3 ray = viewRay(uv,t);
    if (rigChanged() && eye.y<heightAt(eye.xz)) {
        return vec4(0.002,0.003,0.001,0.0);
    }
    float floorT = floorDepth(eye,ray);
    float groundT = floorT;
    if (floorT<0.0) { floorT = 27.0; }
    float clipDepth = 0.027;
    vec4 lamp = toroHit(eye,ray,floorT,clipDepth);
    vec4 canes = forestTrace(eye,ray,lamp.w,0);
    float depth = canes.w;
    vec3 p = eye+ray*depth;
    vec3 col = groveSky(ray);
    if (depth<lamp.w) { col = stalk(p,canes,ray,t); }
    else if (lamp.z>=0.0) { col = lantern(p,ray,lamp,t); }
    else if (groundT>=0.0) { col = paving(uv,p,ray,depth,t); }
    vec4 flora = ferns(eye,ray,vec4(col,depth),t,2,clipDepth);
    depth = flora.a;
    p = eye+depth*ray;
    col = flora.rgb;
    // Measure the bank haze from the crown when looking down from above.
    float airT = depth;
    if (groundT>=0.0 && eye.y>10.62 && ray.y<0.0) {
        airT = max(0.0,depth-(10.62-eye.y)/ray.y);
    }
    col = humidAir(p,ray,airT,col);
    float above = smoothstep(8.42,11.72,eye.y);
    if (above<1.0) { col = roof(eye,ray,depth,col,t); }
    if (above>0.0) { col = mix(col,crowns(eye,ray,depth,col,t),above); }
    return vec4(max(col,vec3(0.0)),depth);
}

void main() { fragColor = draw(v_texCoord); }
