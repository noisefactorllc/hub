#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float sway;
uniform float altitude;
uniform float sunbeam;
uniform float bounce;
uniform float strata;
uniform float dust;
uniform float shadows;
uniform sampler2D wallTex;
uniform sampler2D sandTex;
uniform sampler2D sunTex;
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

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
float sat(float x) { return clamp(x,0.0,1.0); }
float sq(float x) { return x*x; }
float wrapMod(float x, float m) { return x-m*floor(x/m); }
float bell(float x) { return exp(-x*x); }
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2Z(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hashCell(ivec2(vec2(i.x,y0))),hashCell(ivec2(vec2(i.x+1.0,y0))),u.x),
               mix(hashCell(ivec2(vec2(i.x,y1))),hashCell(ivec2(vec2(i.x+1.0,y1))),u.x),u.y);
}


float fbm3Z(vec2 p, float repY) {
    vec2 s = vec2(7.13,0.0);
    return 0.571*noise2Z(p,repY)+0.286*noise2Z(p*2.0+s,repY*2.0)+0.143*noise2Z(p*4.0+s*3.0,repY*4.0);
}
vec4 wallAt(vec2 uv) {
    vec2 size = vec2(textureSize(wallTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(wallTex,i,0),texelFetch(wallTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(wallTex,i+ivec2(0,1),0),texelFetch(wallTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 sides(float y, float z) {
    vec2 uv = vec2((y+0.75)*32.0+0.5,fract(z/PERIOD_Z)*1152.0+1.0);
    return wallAt(uv/vec2(352.0,1154.0));
}
vec2 slope() { return vec2(-0.191,0.11); }
vec4 sandAt(vec2 uv) {
    vec2 size = vec2(textureSize(sandTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(sandTex,i,0),texelFetch(sandTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(sandTex,i+ivec2(0,1),0),texelFetch(sandTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 floorField(vec2 p) {
    return sandAt(vec2(40.0*p.x+256.0,fract(p.y/PERIOD_Z)*960.0+1.0)/vec2(512.0,962.0));
}
float field(vec3 p) {
    vec4 f = sides(p.y,p.z);
    float rock = min(p.x-f.x,f.y-p.x);
    if (p.y>0.61) { return rock; }
    return min(rock,p.y-floorField(p.xz).x);
}
vec3 camera() {
    float z = PERIOD_Z*fract(travel);
    float y = 1.461+0.781*(altitude-0.5)+0.039*sin(4.0*TAU*fract(time));
    vec4 f = sides(y,z);
    return vec3(mix(f.x,f.y,0.5+0.26*(sway-0.5)),y,z);
}
float axisAt(float z) {
    vec2 f = sides(1.51,z).xy;
    return 0.5*(f.x+f.y);
}
vec3 heading(vec3 eye) {
    float tx = 0.29*axisAt(eye.z+2.43)+0.51*axisAt(eye.z+4.57)+0.20*axisAt(eye.z+7.33);
    vec3 f = normalize(vec3(0.56*(tx-eye.x),0.381+0.131*sin(TAU*fract(time)),4.23));
    return f;
}
vec3 sight(vec2 uv, vec3 f) {
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.x*1.17,resolution.y);
    if (rigChanged()) { p *= rigFov(); }
    vec3 r = normalize(vec3(f.z,0.0,-f.x));
    return normalize(f*0.817+r*p.x+cross(f,r)*p.y);
}
float stoneRay(vec3 eye, vec3 ray) {
    float d = 0.027;
    float prev = 0.0;
    // Enter the same aperture from above. Outside it the upper face
    // of the sandstone is visible before any wall.
    if (eye.y>8.37) {
        if (ray.y>=0.0) { return 27.0; }
        float roof = (8.37-eye.y)/ray.y;
        if (roof>26.73) { return 27.0; }
        vec3 entry = eye+ray*roof;
        if (field(entry)<=0.0017) { return roof; }
        prev = roof;
        d = max(d,roof+0.0001);
    }
    // Leave room for rays that graze a flute or skim the sand.
    for (int i = 0; i<1300; i++) {
        vec3 p = eye+ray*d;
        if (d>26.73 || (p.y>8.37 && ray.y>0.0)) { break; }
        float gap = field(p);
        if (gap<0.0017) {
            for (int j = 0; j<5; j++) {
                float mid = (prev+d)*0.5;
                if (field(eye+ray*mid)>0.0) { prev = mid; } else { d = mid; }
            }
            return d;
        }
        prev = d;
        // A ray skimming the sand can follow it to the far plane.
        // Widen the minimum stride only after the near traversal.
        d += max((0.0047+d*0.0011)*(i>=800 ? 2.0 : 1.0),0.194*gap);
    }
    return 27.0;
}
vec3 stoneNormal(vec3 p, float e) {
    vec3 dx = vec3(e,0.0,0.0);
    vec3 dy = dx.yxy;
    vec3 dz = dx.yyx;
    vec3 n = vec3(field(p+dx)-field(p-dx),field(p+dy)-field(p-dy),field(p+dz)-field(p-dz));
    return normalize(n+vec3(0.0,0.000001,0.0));
}
vec4 sunAt(vec2 uv) {
    vec2 size = vec2(textureSize(sunTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(sunTex,i,0),texelFetch(sunTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(sunTex,i+ivec2(0,1),0),texelFetch(sunTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 solar(vec3 p) {
    vec2 s = p.xz-p.y*slope();
    vec2 uv = vec2((p.y+0.5)*12.0+0.5,fract(s.y/PERIOD_Z)*576.0+1.0)/vec2(124.0,578.0);
    vec4 span = sunAt(uv);
    float edge = min(s.x-span.x,span.y-s.x);
    float width = 0.021+0.014*max(0.0,9.1-p.y);
    float lit = smoothstep(-width,width,edge);
    float glow = exp(1.27*min(0.0,edge));
    return vec4(lit,glow,span.z,span.w);
}
vec3 reflected(vec3 p, vec3 n, vec4 light, vec3 ray) {
    vec3 sw = normalize(vec3(slope().x,1.0,slope().y));
    float direct = sat(dot(n,sw))*light.x;
    float exposed = sat(0.45+0.53*n.y);
    float ao1 = sat(field(p+n*0.21)/0.21);
    float ao2 = sat(field(p+n*0.71)/0.71);
    float cavity = 0.19+0.39*ao1+0.42*ao2;
    float high = sat(p.y/8.71);
    vec2 nearWall = sides(p.y,p.z).xy;
    float side = sign(nearWall.x+nearWall.y-2.0*p.x);
    float opposite = mix(nearWall.x,nearWall.y,sat(side));
    vec3 crossWall = vec3(opposite-0.117*side,p.y+0.47,p.z);
    vec4 litWall = solar(crossWall);
    float lift = 0.048+0.37*high+0.213*light.z+1.671*pow(high,1.81);
    float sky = sat(0.171+0.571*exposed+0.279*sat(n.z))*lift;
    float plum = 0.073+0.391*(1.0-shadows);
    float cool = sky*0.97+0.39*high*exposed;
    vec3 diff = vec3(0.069,0.067,0.117)*plum+vec3(0.691,0.871,1.097)*cool;
    diff += vec3(0.279,0.327,0.471)*exposed*(0.531+0.39*light.z)*(1.0-high);
    float energy = 0.13+1.31*bounce;
    float tip = pow(1.0-sat(-dot(n,ray)),3.0);
    float back = (0.21+0.79*sat(dot(n,vec3(side,0.19,0.13))))*energy;
    vec3 radiance = vec3(1.271,0.457,0.147)*back*(0.279*litWall.y+1.17*litWall.x);
    radiance += vec3(0.589,0.219,0.097)*(0.47+tip)*(0.061+0.631*light.y)*energy;
    if (p.y<3.19) {
        vec4 pool = solar(vec3(p.x+0.471*side,0.15,p.z));
        float reflectedPool = (0.219*pool.y+0.67*pool.x)*(1.0-smoothstep(0.291,3.19,p.y));
        radiance += vec3(1.67,0.571,0.153)*reflectedPool*energy*(0.67-0.41*n.y)*sunbeam;
    }
    return (diff+radiance)*cavity+vec3(3.619,2.61,1.917)*direct*sunbeam;
}
vec3 sediment(vec3 p, vec3 nIn, vec3 ray, vec4 light, float dist) {
    float pzLin = p.z;
    float stAmp = 0.319+0.811*strata;
    // Shifting dune slopes are truncated by the next bed of sediment.
    float a = pzLin * (TAU / PERIOD_Z);
    float macroWarp = 0.71 * sin(a * 2.0 + p.x * 0.91) + 0.24 * cos(a * 3.0 - p.y * 0.46)
                    + 0.263 * fbm3Z(vec2(p.y * 1.15, pzLin * 1.0), 24.0);
    float packet = smoothstep(0.35, 0.65, 0.5 + 0.5 * sin(p.y * 1.15 + 0.45 * sin(a)));
    float crossTilt = mix(0.641, -0.401, packet) * p.x;
    float bedY = p.y * 3.71 + macroWarp * 1.27 + crossTilt * 0.95;

    float fbmLayer = fbm3Z(vec2(bedY * 1.45, pzLin * 0.5), 12.0);
    float fineBed = fbm3Z(vec2(bedY * 5.4 + p.x * 0.35, pzLin * 2.0), 48.0);
    float aeolian = noise2Z(vec2(p.y*0.57+p.x*0.37,p.z),24.0);
    float rockGrain = noise2Z(vec2(p.y * 14.0 + p.x * 5.0, pzLin * 8.0), 192.0);
    float microGrit = noise2Z(vec2(p.y * 28.0 - p.x * 7.0, pzLin * 16.0), 384.0);

    float ironSeam = pow(1.0 - abs(fract(bedY * 1.65 + fbmLayer * 0.72) * 2.0 - 1.0), 6.0);
    float fineLamina = 0.5 + 0.5 * sin(bedY * 18.0 + fineBed * 4.2);
    float mottle = noise2Z(vec2(bedY*27.01-5.1*p.x,p.z*37.0),888.0);
    float fabric = noise2Z(vec2(bedY*13.73+p.x*3.77,p.z*0.5),12.0);
    float hair = sin(119.0*bedY+6.93*fineBed+4.71*rockGrain);
    float focus = 1.0-smoothstep(2.83,9.57,dist);
    float paperCut = pow(sat(1.0 - abs(sin(bedY * 11.5 + fineBed * 3.4))), 7.0) * smoothstep(0.30, 0.80, rockGrain);
    float bandVal = sat(fbmLayer*0.27+fineBed*0.23+fabric*0.29+fineLamina*0.13+mottle*0.08);

    vec3 n = normalize(nIn + vec3(
        (rockGrain - 0.5) * 0.18,
        (fineBed - 0.5) * 0.34 * stAmp + (fineLamina - 0.5) * 0.18 * stAmp - paperCut * 0.18,
        (microGrit - 0.5) * 0.16
    ));

    vec3 deepPlum = vec3(0.115, 0.052, 0.056);
    vec3 cinnabar = vec3(0.391, 0.235, 0.163);
    vec3 copperSienna = vec3(0.641, 0.421, 0.293);
    vec3 buffSand = vec3(0.84, 0.58, 0.38);

    vec3 rockAlbedo = mix(deepPlum, cinnabar, smoothstep(0.16, 0.54, bandVal));
    rockAlbedo = mix(rockAlbedo, copperSienna, smoothstep(0.46, 0.78, bandVal) * stAmp);
    rockAlbedo = mix(rockAlbedo, buffSand, smoothstep(0.72, 0.94, fineBed * 0.58 + fineLamina * 0.42) * 0.48 * stAmp);
    rockAlbedo *= (1.0 - ironSeam * 0.44 * stAmp - paperCut * 0.28) * (0.74 + 0.34 * rockGrain + 0.16 * microGrit);


    rockAlbedo = mix(rockAlbedo,vec3(0.631,0.379,0.271),0.189);
    float ledge = 0.041+0.018*dist;
    float shadow = sat(field(p+vec3(0.0,ledge,0.0)+ledge*nIn)/ledge);
    float grain = 0.631+0.173*mottle+0.253*noise2Z(vec2(71.99*p.x+38.9*p.y,pzLin*81.0),1944.0)+0.079*hair*focus+0.09*fabric+0.11*aeolian;
    vec3 response = reflected(p,n,light,ray);
    vec3 tint = mix(vec3(1.0,0.671,0.413),vec3(0.87,0.721,0.71),sat(0.611*packet+0.46*rockGrain));
    float polish = pow(sat(dot(n,normalize(vec3(-0.31,0.73,-0.41)-ray))),18.1);
    return rockAlbedo*tint*grain*response*(0.49+0.511*shadow)+vec3(0.047,0.063,0.107)*polish*shadow;
}
vec3 wash(vec3 p, vec3 n, vec4 light) {
    vec4 sand = floorField(p.xz);
    float ripple = 0.5+0.5*sand.w;
    float grit = noise2Z(p.xz*vec2(47.0,53.0),1272.0);
    float pebbles = noise2Z(p.xz*vec2(13.9,21.0),504.0);
    float shine = sat(dot(n,normalize(vec3(0.63,0.61,0.23))));
    vec3 mineral = mix(vec3(0.419,0.259,0.173),vec3(0.61,0.381,0.261),sat(0.28*sand.y+0.29*pebbles+0.591*grit));
    vec2 span = sides(0.29,p.z).xy;
    float ao = smoothstep(-0.031,0.811,min(p.x-span.x,span.y-p.x));
    vec3 indirect = vec3(0.251,0.211,0.27)*(0.36+light.z)+vec3(0.573,0.309,0.169)*bounce*(0.61+light.y);
    vec3 noon = vec3(6.1,5.81,4.971)*sunbeam*light.x*sat(n.y);
    float rough = (0.39+0.801*shine)*(0.811+0.193*ripple+0.171*grit);
    return mineral*(indirect*(0.47+0.71*ao)+noon)*rough*(1.0-0.207*sand.z);
}
// Integrate through the same aperture that lights the sandstone.
// The staggered steps are in world units and end at the first surface.
vec3 shaft(vec3 eye, vec3 ray, vec3 color, float limit) {
    float stepSize = min(limit,14.0)/44.0;
    float t = TAU*fract(time);
    vec3 glow = vec3(0.0);
    float u = dot(ray,normalize(vec3(slope().x,1.0,slope().y)));
    for (int j = 0; j<44; j++) {
        float at = (float(j)+0.51+0.31*sin(2.37*float(j)))*stepSize;
        vec3 p = eye+ray*at;
        if (p.y>8.26) {
            if (ray.y<0.0) { continue; }
            break;
        }
        vec4 path = solar(p);
        if (path.x<0.001) { continue; }
        vec2 base = p.xz-p.y*slope();
        float streak = 0.63+0.37*noise2Z(base*vec2(11.71,8.0),192.0);
        float swirl = 0.711+0.31*sin(2.0*t+2.17*p.y+4.31*p.x+0.7853981634*p.z);
        float endWeight = smoothstep(0.0,0.391,limit-at)*smoothstep(0.017,2.37,at)*(1.0+0.57*(1.0-smoothstep(0.0,1.51,p.y)));
        float fall = noise2Z(vec2(base.x*56.0+0.51*cos(t),base.y*21.0),504.0);
        streak *= (0.691+0.59*fall);
        vec3 tint = mix(vec3(1.13,0.869,0.671),vec3(1.41,1.29,1.151),sat(0.13*p.y));
        glow += tint*(streak*swirl*path.x*endWeight);
    }
    float amt = 0.007+0.029*dust;
    float trans = exp(-amt*max(0.0,limit-2.11));
    vec3 fog = vec3(0.187,0.117,0.118)*bounce;
    return mix(fog,color,trans)+glow*(sunbeam*stepSize*(0.049+0.117*dust)*(0.831+0.671*u));
}
// Independent advected flecks in the air. Sample the illumination where
// the ray crosses each particle, including shadowing by distant fins.
float motes(vec3 eye, vec3 ray, float limit, int axis) {
    float t = TAU*fract(time);
    float light = 0.0;
    float depth = eye.z;
    float direction = ray.z;
    if (axis==1) { depth = eye.x; direction = ray.x; }
    if (axis==2) { depth = eye.y; direction = ray.y; }
    float advance = 1.0;
    if (direction<0.0) { advance = -1.0; }
    for (int i = 0; i<10; i++) {
        float layer = floor(depth)+advance*float(i);
        float seed = wrapMod(layer,24.0)+float(axis)*31.0;
        float z = layer+0.5+0.29*sin(t+7.14*seed);
        float at = (z-depth)*advance/max(0.071,abs(direction));
        if (at<=0.21 || at>=limit || at>9.01) { continue; }
        vec3 p = eye+ray*at;
        vec2 grid = p.xy*3.79;
        if (axis!=0) {
            // Wrap whole cells down the gorge, including the hash at the seam.
            grid = vec2(p.z*(91.0/24.0),p.y*3.79);
            if (axis==2) { grid.y = p.x*3.79; }
        }
        vec2 xy = grid+vec2(0.41*sin(t+seed*19.51),0.53*cos(t*2.0+0.731*seed));
        vec2 id = floor(xy);
        if (axis!=0) { id.x = wrapMod(id.x,91.0); }
        id += vec2(17.0*seed);
        float a = hashCell(ivec2(id));
        if (a<0.737) { continue; }
        vec2 offset = vec2(hashCell(ivec2(id+vec2(13.0))),hashCell(ivec2(id+vec2(71.0))));
        offset = (offset-vec2(0.5))*0.53+0.107*vec2(sin(t+a*177.1),cos(2.0*t+a*197.0));
        vec2 q = fract(xy)-vec2(0.5)-offset;
        float radius = 0.0049+0.0043*at+0.037*bell(at*1.39);
        float r = dot(q,q)/sq(radius);
        if (r>14.0) { continue; }
        float fade = smoothstep(0.21,0.83,at)*(1.0-smoothstep(6.1,9.0,at));
        float fleck = exp(-r)+0.081*exp(-r*0.31);
        light += solar(p).x*fade*fleck*(0.619+0.411*cos(4.0*t+74.0*a));
    }
    return light;
}
vec3 specks(vec3 eye, vec3 ray, vec3 color, float limit) {
    float side = 0.0;
    if (rigChanged()) {
        float swing = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        float offAxis = smoothstep(0.0,0.15,max(swing,abs(rigFov()-1.0)));
        side = offAxis*(1.0-smoothstep(0.38,0.62,abs(ray.z)));
    }
    float light = 0.0;
    if (side<1.0) { light = (1.0-side)*motes(eye,ray,limit,0); }
    if (side>0.0) {
        float up = smoothstep(-0.17,0.17,abs(ray.y)-abs(ray.x));
        if (up<1.0) { light += side*(1.0-up)*motes(eye,ray,limit,1); }
        if (up>0.0) { light += side*up*motes(eye,ray,limit,2); }
    }
    return color+vec3(0.52,0.38,0.24)*(light*dust*sunbeam);
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 f = heading(eye);
    vec3 ray = sight(uv,f);
    if (rigChanged()) {
        vec3 r = normalize(vec3(f.z,0.0,-f.x));
        vec3 up = vec3(0.0,1.0,0.0);
        vec3 ahead = cross(r,up);
        eye = rigOrigin(eye,r,up,ahead,1.0);
        ray = rigDirection(ray,r,up,ahead);
    }
    float d = stoneRay(eye,ray);
    vec3 p = eye+d*ray;
    vec3 c = vec3(0.129,0.057,0.033);
    if (d<26.99) {
        vec3 n = stoneNormal(p,0.0037+0.00117*d);
        vec4 illumination = solar(p+0.039*n);
        if (eye.y>8.37 && p.y>=8.36999) {
            n = vec3(0.0,1.0,0.0);
            illumination = vec4(1.0);
        }
        if (p.y<0.61 && p.y-floorField(p.xz).x<0.0037) {
            c = wash(p,n,illumination);
        } else {
            c = sediment(p,n,ray,illumination,d);
        }
    } else if (p.y>8.37) {
        c = vec3(2.79,1.73,1.031)*(0.517+sunbeam);
    }
    if (eye.y>7.37) {
        float height = smoothstep(7.37,8.37,eye.y);
        float glare = max(0.0,dot(ray,normalize(vec3(slope().x,1.0,slope().y))));
        vec3 sky = mix(vec3(2.79,1.73,1.031),vec3(0.47,0.56,0.78),smoothstep(0.0,0.84,ray.y));
        sky += vec3(4.3,3.3,1.9)*pow(glare,83.0);
        c = mix(c,sky*(0.517+sunbeam),height*smoothstep(13.0,26.73,d));
    }
    vec3 volume = shaft(eye,ray,c,d);
    return vec4(specks(eye,ray,volume,d),1.0);
}

void main() { fragColor = draw(v_texCoord); }
