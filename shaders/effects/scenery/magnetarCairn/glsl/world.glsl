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
uniform sampler2D bedTex;
uniform sampler2D debrisTex;
uniform sampler2D solidsTex;
uniform sampler2D nebulaTex;
uniform sampler2D mistTex;
uniform sampler2D rangeTex;
uniform sampler2D snowTex;
uniform sampler2D depthTex;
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

float atlasAngle() {
    // Once a ray can cross a pole, sample the entire circumference.
    return mix(2.431,6.28318530718,magView());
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

vec4 clouds(vec2 p) {
    vec2 uv = fract(p)*512.0-vec2(0.5);
    ivec2 a = (ivec2(floor(uv))+ivec2(512))%ivec2(512);
    ivec2 b = (a+ivec2(1))%ivec2(512);
    vec4 x = texelFetch(mistTex,a,0);
    vec4 y = texelFetch(mistTex,ivec2(b.x,a.y),0);
    vec4 z = texelFetch(mistTex,ivec2(a.x,b.y),0);
    vec4 w = texelFetch(mistTex,b,0);
    vec2 f = fract(uv);
    return mix(mix(x,y,f.x),mix(z,w,f.x),f.y);
}

float distanceAt(float z) { return 0.191+z*(0.0131+0.000241*z); }
// A meander whose wavelength increases down-valley.
float bend(float z) {
    float arm = 1.417-0.411*exp(-sq((z-4.79)*1.161))+0.233*sin(2.49*z+0.78);
    float curve = 1.579*cos(0.951*z+0.511)+0.973*cos(0.417*z+0.417);
    return mix(arm,curve,smoothstep(4.879,7.271,z));
}

vec2 channel(vec2 p) {
    float width = 1.011+0.131*cos(1.427*p.y)+0.12*sin(p.y*0.43)+0.022*p.y;
    return vec2(p.x-bend(p.y),width);
}

// Magnetic poles bind the wet basalt pools to their spike clusters.
vec2 poleSite(int k) {
    if (k == 1) { return vec2(4.73,7.17); }
    if (k == 2) { return vec2(-6.935,10.754); }
    if (k == 3) { return vec2(5.5,15.693); }
    if (k == 4) { return vec2(-6.37,6.17); }
    if (k == 5) { return vec2(2.613,11.12); }
    return vec2(-1.477,5.793);
}

float basin(vec2 x) {
    float depth = 4.0;
    for (int i = 0; i<6; i++) {
        vec2 q = (x-poleSite(i))*vec2(1.21,1.771);
        depth = min(depth,dot(q,q));
    }
    return depth;
}
vec3 stormAt(vec2 coord) {
    if (rigChanged() && atlasAngle() > 6.28) {
        float px = fract(coord.x) * 1024.0 - 0.5;
        float py = clamp(coord.y * 384.0 - 0.5, 0.0, 382.999);
        int x0 = int(floor(px));
        x0 = ((x0 % 1024) + 1024) % 1024;
        int x1 = (x0 + 1) % 1024;
        int y0 = int(py);
        int y1 = min(y0 + 1, 383);
        vec2 f = vec2(fract(px), fract(py));
        vec3 c = mix(texelFetch(nebulaTex, ivec2(x0, y0), 0).xyz, texelFetch(nebulaTex, ivec2(x1, y0), 0).xyz, f.x);
        vec3 d = mix(texelFetch(nebulaTex, ivec2(x0, y1), 0).xyz, texelFetch(nebulaTex, ivec2(x1, y1), 0).xyz, f.x);
        return mix(c, d, f.y);
    }
    vec2 p = clamp(coord * vec2(1024.0, 384.0) - vec2(0.5), vec2(0.0), vec2(1022.999, 382.999));
    ivec2 a = ivec2(p);
    vec2 f = fract(p);
    vec3 c = mix(texelFetch(nebulaTex, a, 0).xyz, texelFetch(nebulaTex, a + ivec2(1, 0), 0).xyz, f.x);
    vec3 d = mix(texelFetch(nebulaTex, a + ivec2(0, 1), 0).xyz, texelFetch(nebulaTex, a + ivec2(1, 1), 0).xyz, f.x);
    return mix(c, d, f.y);
}

// Isotropic overhead crimson plasma canopy eliminating nebulaTex zenith row compression & pole pinch.
vec3 zenithCanopy(vec3 ray, float t) {
    vec2 swell = vec2(cos(t), sin(t));
    vec2 uv = ray.xz / (0.34 + max(0.0, ray.y)) * 0.42 + 0.067 * swell;
    vec4 a = clouds(uv);
    vec2 knot = 0.139 * turn(a.xy - vec2(0.5), a.z * 3.71 + 0.391);
    vec4 b = clouds(uv + knot + vec2(0.31, 0.041));
    vec2 vortex = uv + 0.071 * (b.xz - vec2(0.5)) + 0.021 * (a.wz - vec2(0.5)) + 0.511 * knot;
    vec4 flame = clouds(vortex * 2.33);
    vec4 cirrus = clouds(vortex * 4.33 + 0.057 * flame.xw);
    float charge = 0.337 * storm - 0.159 + 0.411 * (a.y - 0.5) + 0.271 * (b.z - 0.5);
    float energy = 0.691 + 0.417 * storm;
    float d0 = 0.52 * a.x + 0.30 * b.z + 0.24 * (flame.z - 0.5) + charge;
    float tr = 1.0 - smoothstep(0.34, 0.78, d0) * 0.84;
    float stripe = abs(0.461 * b.z + 0.41 * a.x + 0.139 * flame.w - 0.537);
    float fBase = sat(flame.x + 0.387 * flame.z);
    float fork = bell(stripe * 96.0) * fBase * sq(fBase);
    vec3 shadow = vec3(0.011, 0.0023, 0.0067) * (0.463 + 1.39 * cirrus.x);
    vec3 scatter = vec3(0.531, 0.019, 0.027) * (0.14 + 0.55 * sq(b.x) + 0.093 * sq(flame.w));
    vec3 plasma = vec3(1.623, 0.011, 0.017) * (0.147 + 0.911 * sq(b.y) + 1.093 * sq(flame.z));
    plasma += vec3(3.911, 0.087, 0.031) * (0.173 + 0.827 * storm) * fork;
    float jets = sq(sat(1.0 - abs(0.451 * flame.x + 0.371 * cirrus.w + 0.211 * b.y - 0.541) * 27.0));
    plasma += vec3(1.771, 0.139, 0.073) * jets * sq(cirrus.w);
    vec3 light = (1.0 - tr) * (shadow + scatter) + tr * plasma + vec3(1.173, 0.035, 0.016) * tr * sq(1.0 - tr) * sq(flame.w);
    light += vec3(2.431, 0.073, 0.017) * sq(1.0 - tr) * fork * sq(cirrus.z);
    return light * energy;
}

vec3 polarSky(vec3 ray) {
    float t = clockPhase();
    float x = atan(ray.x, max(0.00001, ray.z));
    if (rigChanged()) {
        x = 0.0;
        if (dot(ray.xz, ray.xz) > 0.000001) { x = atan(ray.x, ray.z); }
    }
    float y = ray.y / max(0.011, length(ray.xz));
    if (y > 0.5) { y = 1.0 - 0.5 * exp(1.0 - 2.0 * y); }
    vec3 cloud = stormAt(vec2(0.5 + x / atlasAngle(), y));
    if (rigChanged() && ray.y > 0.50) {
        float zW = magView() * smoothstep(0.52, 0.84, ray.y);
        if (zW > 0.0001) {
            cloud = mix(cloud, zenithCanopy(ray, t), zW);
        }
    }
    vec3 axis = eclipseAxis(t);
    if (dot(axis, ray) < 0.917) { return cloud; }
    float yaw = 0.127 * (travel - 0.5) + 0.079 * (1.0 - smoothstep(0.62, 1.55, resolution.x / resolution.y)) + 0.056 * sin(t);
    float pitch = -0.003 + 0.064 * (altitude - 0.5) + 0.024 * cos(t + 0.17);
    vec2 u = turn(axis.xz, -yaw);
    vec2 v = turn(ray.xz, -yaw);
    vec2 a = turn(vec2(axis.y, u.y), -pitch);
    vec2 b = turn(vec2(ray.y, v.y), -pitch);
    vec2 q = vec2(v.x, b.x) / max(0.12, b.y) - vec2(u.x, a.x) / max(0.12, a.y);
    float r = length(q);
    float extent = 0.058 + 0.061 * umbra;
    float d = r - extent;
    vec2 polar = q / max(0.0001, r);
    vec2 spin = turn(polar, t);
    vec2 swell = vec2(cos(t), sin(t));
    float fire = fbm(spin * 15.5 + 0.45 * swell + vec2(d * 24.0));
    float shard = noise2(polar * 76.0 + 0.65 * swell);
    float streamer = pow(sat(0.35 + 0.65 * fire), 2.4) * (0.55 + 0.45 * shard);
    float rayBand = exp(-max(d, 0.0) * (38.0 + 135.0 * (1.0 - streamer)));
    vec3 rim = vec3(3.6, 0.72, 0.42) * (0.12 + 2.2 * streamer) * rayBand;
    rim += vec3(11.5, 8.2, 6.4) * exp(-abs(d) * 920.0);
    vec3 inner = vec3(0.0027, 0.0007, 0.0013) + vec3(0.04, 0.003, 0.001) * exp(min(0.0, d) * 85.0);
    if (d < -0.003) { return inner; }

    float knot = bell((polar.x + 0.843) * 10.0) * sat(polar.y + 0.11);
    float feather = noise2(13.71 * polar + vec2(d * 43.0, 0.171 * cos(t)));
    rim += vec3(5.3, 2.17, 1.611) * knot * bell(d * 79.0);
    rim += vec3(1.317, 0.441, 0.369) * exp(-abs(d) * 57.0) * (0.591 + 0.91 * sq(feather));
    vec3 light = cloud + rim * (0.69 + 1.107 * corona);
    return mix(inner, light, smoothstep(-0.00137, 0.00131, d));
}

vec4 ridgeHeight(int column, int row, float f) {
    int r0 = clamp(row, 0, 191);
    if (rigChanged() && atlasAngle() > 6.28) {
        int c0 = ((column % 1536) + 1536) % 1536;
        int c1 = (c0 + 1) % 1536;
        return mix(texelFetch(rangeTex, ivec2(c0, r0), 0), texelFetch(rangeTex, ivec2(c1, r0), 0), f);
    }
    ivec2 lo = ivec2(clamp(column, 0, 1534), r0);
    return mix(texelFetch(rangeTex, lo, 0), texelFetch(rangeTex, lo + ivec2(1, 0), 0), f);
}

vec3 ridgeLightAuthored(int ix, int iz, float u, vec4 field, vec3 rd) {
    float r = 22.0+(float(iz)+0.5)*0.57;
    float across = ridgeHeight(ix+1,iz,u).y-ridgeHeight(ix-1,iz,u).y;
    float along = ridgeHeight(ix,iz+1,u).y-ridgeHeight(ix,iz-1,u).y;
    vec3 n = normalize(vec3(-across/(0.003166*(atlasAngle()/2.431)*r),1.0,-along/1.14));
    float x = (float(ix)+0.5+u)/1536.0;
    if (rigChanged()) { x = 0.5+(x-0.5)*(atlasAngle()/2.431); }
    float strata = 0.073*sin(21.1*x+1.7)+0.039*sin(47.19*x);
    vec2 face = vec2(x,rd.y)*vec2(14.7,6.73);
    vec4 fold = clouds(face*0.41);
    vec4 ice = clouds(vec2(face.x*0.937+face.y*0.27+0.086*fold.y,face.y*0.44));
    float fiss = (face.x+0.211*face.y+0.371*fold.z)*2.71;
    vec4 wind = clouds(vec2(fiss*0.23,rd.y+1.17*strata));
    float gully = 1.0-abs(wind.y*2.0-1.0);
    float high = smoothstep(0.019,0.119,field.x);
    float deposits = (0.19*n.y+0.091*n.x+0.14*field.w+0.217*fold.z+0.227*gully+0.171*ice.w+0.173*wind.w);
    float snow = smoothstep(0.717,0.931,deposits)*field.z*high*(0.271+0.837*smoothstep(0.371,0.693,fold.x+0.33*ice.z));
    float rib = 0.613*face.x+face.y+0.137*fold.z+0.081*wind.z;
    float snowbank = smoothstep(0.717,0.937,0.919*clouds(vec2(rib*0.717,0.197*face.x)).z+0.31*gully);
    snow = sat(snow+snowbank*field.z*high*smoothstep(0.337,0.651,x));
    float sun = sat(0.31+0.617*n.y-0.476*n.x);
    float fissure = sat(0.31*fold.y+0.33*ice.w+0.29*ice.z+0.19*gully);
    float crust = sat(0.27+0.551*n.y+0.387*n.x-0.317*n.z);
    vec3 rock = mix(vec3(0.011,0.006,0.013),vec3(0.107,0.057,0.073),fissure);
    rock *= (0.217+0.971*crust)*(0.111+0.891*ice.z+0.391*wind.w);
    vec3 frost = vec3(0.573,0.481,0.533)*(0.117+0.813*ice.w);
    rock = mix(rock,frost,snow*(0.19+0.713*crust));
    rock += vec3(0.481,0.119,0.047)*high*pow(sun,3.1)*sq(fissure);
    vec2 atlas = vec2(x+0.000371*r,rd.y);
    float t = clockPhase();
    vec4 mist = clouds(atlas*vec2(1.17,4.77)+vec2(0.031*cos(t),0.007*sin(t)));
    vec4 vapor = clouds(atlas*vec2(2.21,9.31)+0.071*mist.xy);
    float billow = 0.531*mist.x+0.387*vapor.z+0.101*mist.w;
    float horizon = 0.017+0.261*abs(x-0.427)+0.191*(billow-0.47);
    float optical = bell((rd.y-horizon)*16.9)*(0.33+1.157*billow);
    float pigment = sat(0.441+0.413*mist.w+0.381*vapor.z);
    float low = bell((rd.y+0.007+0.047*(billow-0.5))*21.3);
    float scatter = sat(0.00117*r+low*(0.097+0.231*billow)+optical*(0.161+0.291*dustfall));
    vec3 red = vec3(0.701,0.237,0.191)*(0.471+0.489*mist.z);
    vec3 haze = mix(red,vec3(0.241,0.091,0.097),sat(1.073*high-0.291*pigment));
    float distanceFog = smoothstep(41.0,81.0,r);
    vec3 lit = rock+vec3(0.121,0.061,0.073)*sq(distanceFog)*sq(ice.x+0.137);
    lit *= 0.71+0.37*distanceFog;
    return mix(lit,haze,scatter);
}

vec3 ridgeLightDome(int ix, int iz, float u, vec4 field, vec3 rd, float az) {
    float angle = atlasAngle();
    float r = 22.0 + (float(iz) + 0.5) * 0.57;
    float across = ridgeHeight(ix + 1, iz, u).y - ridgeHeight(ix - 1, iz, u).y;
    float along = ridgeHeight(ix, iz + 1, u).y - ridgeHeight(ix, iz - 1, u).y;
    vec3 n = normalize(vec3(-across / (0.003166 * (angle / 2.431) * r), 1.0, -along / 1.14));
    float ca = cos(az);
    float sa = sin(az);
    vec3 nW = vec3(n.x * ca - n.z * sa, n.y, n.x * sa + n.z * ca);
    float turnU = az * 0.15915494309;
    float strata = 0.073 * sin(22.0 * az + 1.7) + 0.039 * sin(48.0 * az);
    // Exact integer multiples of turnU -> mathematically 0 seam at +-180 deg.
    vec4 fold = clouds(vec2(16.0 * turnU, rd.y * 2.76));
    vec4 ice = clouds(vec2(36.0 * turnU + 0.086 * fold.y, rd.y * 2.96));
    vec4 wind = clouds(vec2(24.0 * turnU + 0.12 * fold.z, rd.y + 1.17 * strata));
    float gully = 1.0 - abs(wind.y * 2.0 - 1.0);
    float high = smoothstep(0.019, 0.119, field.x);
    float deposits = (0.19 * n.y + 0.091 * n.x + 0.14 * field.w + 0.217 * fold.z + 0.227 * gully + 0.171 * ice.w + 0.173 * wind.w);
    float snow = smoothstep(0.717, 0.931, deposits) * field.z * high * (0.271 + 0.837 * smoothstep(0.371, 0.693, fold.x + 0.33 * ice.z));
    float snowbank = smoothstep(0.717, 0.937, 0.919 * clouds(vec2(18.0 * turnU + 0.09 * fold.z, rd.y * 4.8 + 0.06 * wind.z)).z + 0.31 * gully);
    snow = sat(snow + snowbank * field.z * high * 0.55);
    float t = clockPhase();
    vec3 eAxis = eclipseAxis(t);
    float sun = sat(0.26 + 0.52 * nW.y + 0.56 * dot(nW, eAxis));
    float fissure = sat(0.31 * fold.y + 0.33 * ice.w + 0.29 * ice.z + 0.19 * gully);
    float crust = sat(0.27 + 0.551 * n.y + 0.387 * n.x - 0.317 * n.z);
    vec3 rock = mix(vec3(0.011, 0.006, 0.013), vec3(0.107, 0.057, 0.073), fissure);
    rock *= (0.217 + 0.971 * crust) * (0.111 + 0.891 * ice.z + 0.391 * wind.w);
    vec3 frost = vec3(0.573, 0.481, 0.533) * (0.117 + 0.813 * ice.w);
    rock = mix(rock, frost, snow * (0.19 + 0.713 * crust));
    rock += vec3(0.481, 0.119, 0.047) * high * sun * sq(sun) * sq(fissure);
    vec4 mist = clouds(vec2(3.0 * turnU + 0.00043 * r + 0.031 * cos(t), rd.y * 4.77 + 0.007 * sin(t)));
    vec4 vapor = clouds(vec2(6.0 * turnU + 0.00081 * r + 0.071 * mist.x, rd.y * 9.31 + 0.071 * mist.y));
    float billow = 0.531 * mist.x + 0.387 * vapor.z + 0.101 * mist.w;
    float eAz = atan(eAxis.x, eAxis.z);
    float dE = abs(atan(sin(az - eAz), cos(az - eAz)));
    float horizon = 0.017 + 0.085 * min(dE, 1.8) + 0.191 * (billow - 0.47);
    float optical = bell((rd.y - horizon) * 16.9) * (0.33 + 1.157 * billow);
    float pigment = sat(0.441 + 0.413 * mist.w + 0.381 * vapor.z);
    float low = bell((rd.y + 0.007 + 0.047 * (billow - 0.5)) * 21.3);
    float scatter = sat(0.00117 * r + low * (0.097 + 0.231 * billow) + optical * (0.161 + 0.291 * dustfall));
    vec3 red = vec3(0.701, 0.237, 0.191) * (0.471 + 0.489 * mist.z);
    vec3 haze = mix(red, vec3(0.241, 0.091, 0.097), sat(1.073 * high - 0.291 * pigment));
    float distanceFog = smoothstep(41.0, 81.0, r);
    vec3 lit = rock + vec3(0.121, 0.061, 0.073) * sq(distanceFog) * sq(ice.x + 0.137);
    lit *= 0.71 + 0.37 * distanceFog;
    return mix(lit, haze, scatter);
}

vec3 ridgeLight(int ix, int iz, float u, vec4 field, vec3 rd) {
    if (!rigChanged()) {
        return ridgeLightAuthored(ix, iz, u, field, rd);
    }
    float angle = atlasAngle();
    float az = ((float(ix) + 0.5 + u) / 1536.0 - 0.5) * angle;
    float fwdW = mix(1.0, 1.0 - smoothstep(0.82, 1.18, abs(az)), magView());
    if (fwdW >= 0.9999) {
        return ridgeLightAuthored(ix, iz, u, field, rd);
    }
    if (fwdW <= 0.0001) {
        return ridgeLightDome(ix, iz, u, field, rd, az);
    }
    return mix(ridgeLightDome(ix, iz, u, field, rd, az), ridgeLightAuthored(ix, iz, u, field, rd), fwdW);
}

vec3 valley(vec3 dir) {
    float h = dir.y / max(0.31, length(dir.xz));
    float az = atan(dir.x, max(0.0001, dir.z));
    if (rigChanged()) {
        az = 0.0;
        if (dot(dir.xz, dir.xz) > 0.000001) { az = atan(dir.x, dir.z); }
    }
    float ceilH = 0.369;
    if (rigChanged()) { ceilH = mix(0.369, 0.58, magView()); }
    if (h > ceilH) { return polarSky(dir); }
    float angle = atlasAngle();
    float rawPx = (az / angle + 0.5) * 1536.0 - 0.5;
    int ix = 0;
    int ix1 = 1;
    float f = 0.0;
    if (rigChanged() && angle > 6.28) {
        int iBase = int(floor(rawPx));
        ix = ((iBase % 1536) + 1536) % 1536;
        ix1 = (ix + 1) % 1536;
        f = fract(rawPx);
    } else {
        float px = clamp(rawPx, 1.0, 1533.99);
        ix = int(px);
        ix1 = ix + 1;
        f = fract(px);
    }
    for (int j = 0; j < 12; j++) {
        vec4 high = max(texelFetch(snowTex, ivec2(ix, j), 0), texelFetch(snowTex, ivec2(ix1, j), 0));
        if (h > high.w) { continue; }
        for (int i = 0; i < 16; i++) {
            if (h > high[i / 4]) { continue; }
            int z = j * 16 + i;
            vec4 p = ridgeHeight(ix, z, f);
            if (h > p.x) { continue; }
            return ridgeLight(ix, z, f, p, dir);
        }
    }
    if (rigChanged() && dir.y < -0.02) {
        vec3 baseHaze = vec3(0.28, 0.11, 0.10);
        return mix(polarSky(dir), baseHaze, magView() * (1.0 - smoothstep(-0.18, -0.02, dir.y)));
    }
    return polarSky(dir);
}

vec3 chrome(vec3 ray, float t) {
    float y = ray.y;
    float h = y/max(length(ray.xz),0.031);
    vec3 axis = eclipseAxis(t);
    float alignment = sat(dot(ray,axis));
    float az = atan(ray.x,ray.z+0.000001);
    float motion = magView();
    // Match the phase and slope of each metallic band across the rear meridian.
    float wrapPhase = az*smoothstep(1.79,3.08,abs(az))*smoothstep(0.0,0.23,motion);
    vec4 curl = clouds(ray.xy*0.317+vec2(0.371*ray.z,0.053*sin(t)));
    float whorl = curl.x+0.237*(curl.z-0.5);
    float metal = 0.5+0.5*sin(21.71*h+7.43*whorl+0.317*sin(t));
    vec3 soil = mix(vec3(0.002,0.002,0.007),vec3(0.137,0.091,0.109),sq(whorl));
    float low = 0.073+0.087*sin(7.17*az-0.17*wrapPhase)+0.193*(curl.z-0.5);
    if (y<low-0.22) { return soil; }
    vec3 plasma = vec3(0.317,0.019,0.023)*sq(whorl);
    float weight = (1.0-smoothstep(0.981,1.21,abs(az)))*(1.0-smoothstep(0.761,0.981,h));
    if (motion>0.0) {
        float edge = 0.5*atlasAngle()-0.006;
        float cover = 1.0-smoothstep(edge-0.23,edge,abs(az));
        cover *= smoothstep(-0.073,0.011,y)*(1.0-smoothstep(1.19,1.97,h));
        weight = mix(weight,cover,motion);
    }
    if (weight>0.0) { plasma = mix(plasma,polarSky(ray),weight); }
    float silver = smoothstep(0.141,0.53,y+0.417*(whorl-0.51));
    vec3 band = mix(vec3(0.011,0.007,0.017),vec3(0.681,0.653,0.731),silver);
    band *= 0.137+0.511*whorl;
    float strip = bell((h-0.261+0.097*sin(4.31*az-0.31*wrapPhase)-0.17*(curl.y-0.5))*27.0);
    float broad = bell((h-0.351+0.073*sin(4.71*az+0.29*wrapPhase))*7.31);
    vec3 key = vec3(1.21,1.127,1.16);
    band += key*(2.431*strip+0.617*broad*metal)*pow(alignment,4.0);
    band += key*bell((h-0.487+0.137*cos(3.171*az-0.171*wrapPhase)+0.071*(curl.z-0.5))*47.0)*2.383;
    band += vec3(0.751,0.039,0.017)*bell((y-low)*9.71)*(0.29+0.811*curl.z);
    band += plasma*(0.113+0.387*pow(alignment,9.0));
    band *= 0.397+0.737*smoothstep(0.217,0.419,abs(h-0.417+0.097*cos(6.53*az+0.47*wrapPhase))+0.569*whorl);
    return mix(soil,band,smoothstep(low-0.22,low+0.18,y));
}

vec3 wetSpike(vec3 local, vec3 rd, float t) {
    float r = length(local.xz);
    float v = sat((0.769-local.y)/1.427);
    float az = atan(local.z,local.x+0.000001);
    float slope = 0.513*v+0.411*pow(v,5.0);
    vec3 plane = vec3(local.x,r*slope,local.z);
    plane += vec3(-local.z,0.0,local.x)*0.071*sin(6.0*az+0.763*local.y);
    vec3 n = normalize(plane+vec3(0.0,0.000001,0.0));
    vec3 refl = reflect(rd,n);
    float fres = pow(1.0-sat(dot(-rd,n)),2.2);
    float spec = pow(sat(dot(refl,eclipseAxis(t))),57.0);
    float tip = smoothstep(0.031,0.73,local.y);
    vec3 mirror = chrome(refl,t)*(0.231+0.617*fres);
    mirror = mix(mirror,vec3(dot(mirror,vec3(0.237,0.679,0.084))),0.461);
    float strip = bell((refl.x+0.311+0.163*refl.z)*17.31);
    mirror += vec3(1.77,1.63,1.91)*(spec+0.781*strip)*(0.41+0.619*tip);
    mirror += vec3(0.193,0.091,0.107)*fres*(0.157+0.41*(1.0-tip));
    return vec3(0.003,0.003,0.007)+mirror;
}
vec3 mineral(vec3 q, vec3 normal, vec3 view, float t, float seed) {
    vec2 p = vec2(q.x+0.563*q.y+seed,q.z+1.072*q.y);
    float nick = fbm(p*6.89);
    float chip = noise2((p+q.yz*0.793)*86.37+vec2(nick*5.31));
    float foil = fbm(vec2(28.46*q.x+7.37*q.z,26.79*q.y-4.93*q.z)+vec2(nick*3.59));
    float face = noise2(p*13.51+vec2(nick*2.0));
    vec3 flake = vec3(chip-0.5,nick-0.42,foil-0.467);
    vec3 n = normalize(normal+flake*(0.197+0.621*roughness));
    vec3 axis = eclipseAxis(t);
    vec3 r = reflect(view,n);
    float day = sat(dot(axis,n));
    float fres = pow(1.0-sat(dot(-view,n)),3.8);
    float light = smoothstep(0.36,0.697,nick*0.52+foil*0.64);
    float gleam = pow(sat(dot(axis,r)),28.0);
    float paper = pow(sat(dot(normalize(vec3(-0.37,0.71,-0.282)),r)),10.0);
    vec3 base = mix(vec3(0.008,0.006,0.008),vec3(0.071,0.049,0.044),light);
    vec3 color = base*(0.36+0.336*n.y+0.56*face);
    color += vec3(0.691,0.031,0.009)*day*day*(0.24+0.86*chip)*(0.24+0.65*light);
    color += vec3(0.173,0.047,0.031)*fres*(0.34+0.7*face);
    color += vec3(0.601,0.557,0.64)*(0.107*paper+0.831*gleam)*(0.058+light*0.819)*sq(chip*1.23);
    color += vec3(0.448,0.072,0.041)*ridge(nick-0.594,0.018)*ridge(foil-0.426,0.045)*chip;
    float cleavage = abs(foil+0.19*nick-0.593);
    float fissure = 1.0-smoothstep(0.001,0.027,cleavage);
    float scratch = bell((cleavage-0.027)*97.0);
    float quartz = pow(sat(0.217+0.617*chip+0.331*foil),7.1);
    vec3 source = normalize(vec3(0.593,0.693,0.417));
    float flash = pow(sat(dot(source,r)),16.11);
    color *= 0.87-0.57*fissure;
    color += vec3(0.419,0.371,0.421)*quartz*(0.033+0.717*scratch+0.19*sq(day));
    color += vec3(1.823,1.713,1.769)*flash*(0.059+quartz*1.971);
    color += vec3(0.931,0.071,0.019)*scratch*sq(foil)*sq(day);
    return color;
}

vec3 ash(vec3 color, float depth, float h, float plume) {
    float optical = max(0.0,depth-4.4)*(0.0079+0.014*dustfall);
    optical *= (0.347+plume*1.17)*exp(-max(0.0,h)*0.33);
    return mix(color,vec3(0.613,0.237,0.211)*(0.72+0.48*plume),sat(optical));
}

// A half turn carries the stones and mercury to the rear basin.
// Its channel and magnetic poles use this same world transform.
vec4 rearStone(vec4 item) {
    return vec4(-item.x,item.y,-item.z-2.27,item.w);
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

float planeDistance(vec3 p, float id, int i) { return block(intoRock(p,id),id,i); }

vec3 facet(vec3 q, float id, int i) {
    vec2 k = vec2(0.004,-0.004);
    return normalize(vec3(0.0,0.0000001,0.0)+k.xyy*planeDistance(q+k.xyy,id,i)+k.yyx*planeDistance(q+k.yyx,id,i)+k.yxy*planeDistance(q+k.yxy,id,i)+k.xxx*planeDistance(q+k.xxx,id,i));
}

vec4 polish(vec3 ro, vec3 rd, float t, vec4 stone) {
    int slot = int(stone.w)-1;
    bool rear = slot>=576;
    int which = slot%576;
    vec3 local = stone.xyz;
    vec4 item = texelFetch(debrisTex,ivec2(0,which),0);
    if (rear) { item = rearStone(item); }
    float depth = dot(item.xyz-ro+local*item.w,rd);
    float id = hashCell(ivec2(vec2(float(which),1.0)));
    float angle = rockYaw(which,id,t);
    if (rear) { angle += 3.14159265359; }
    vec3 p = ro+rd*depth;
    vec3 color = vec3(0.0);
    if (which >= 384) {
        vec3 n = normalize(local+vec3(0.0,0.000001,0.0));
        if (rigChanged() && dot(n,rd)>0.0) { n = -n; }
        vec3 r = reflect(rd,n);
        color = chrome(r,t)*vec3(0.93,0.971,1.091);
        color += vec3(0.671,0.673,0.731)*smoothstep(0.0,0.819,n.y)*sq(1.0-0.371*n.x);
        color += vec3(1.073,0.049,0.017)*bell((n.y-0.073)*21.7)*(0.163+0.771*abs(n.x));
        color += vec3(4.1,3.45,2.93)*pow(sat(dot(r,normalize(vec3(0.141,0.87,-0.45)))),17.0);
        color += vec3(0.224,0.115,0.116)*pow(1.0-sat(dot(-rd,n)),3.0);
    } else if (which >= 288) {
        color = wetSpike(local,rd,t);
    } else {
        vec3 q = vec3(turn(local.xz,angle),local.y).xzy;
        vec3 face = facet(q,id,which);
        vec3 n = vec3(turn(face.xz,-angle),face.y).xzy;
        if (rigChanged() && dot(n,rd)>0.0) { n = -n; }
        color = mineral(q*1.86,n,rd,t,id*31.4);
        float sheen = fbm(vec2(4.17*q.y-2.84*q.z,2.63*q.x+1.68*q.y)+vec2(id));
        color += vec3(0.047,0.045,0.051)*sq(sheen)*sat(n.y+0.187);
        color += vec3(0.276,0.031,0.019)*sq(sat(n.x))*sq(sheen)*smoothstep(0.21,0.28,id);
        vec2 grain = vec2(q.x-0.44*q.z,q.y+0.478*q.z)+vec2(0.057*sheen);
        float plate = fbm(grain*9.81);
        float glint = noise2(grain*109.77);
        float spec = smoothstep(0.49,0.95,dot(n,normalize(vec3(0.554,0.613,-0.381))));
        float top = smoothstep(0.15,0.91,n.y);
        color += vec3(0.249,0.093,0.061)*spec*(0.12+sq(plate))*(0.13+glint);
        color += vec3(0.023,0.031,0.051)*top*plate;
        color += vec3(0.583,0.061,0.027)*sq(sat(-0.92*n.x+0.272*n.y))*sq(plate);
        color += vec3(0.197,0.165,0.159)*smoothstep(0.785,1.0,glint)*sq(sat(n.x+n.y));
        if (which < 15) {
            float cleavage = noise2(vec2(q.z+0.384*q.x,q.y)*18.21);
            float fleck = noise2(vec2(q.x-0.324*q.y,q.z+q.y)*121.53);
            vec3 silver = vec3(0.813,0.703,0.677)*sq(fleck)*sq(cleavage);
            color += silver*(0.093+3.371*sat(n.y+n.x*0.873));
            color += vec3(0.377,0.074,0.026)*sat(-n.y)*(0.092+0.793*sq(cleavage))*sat(n.z+0.817);
            float broken = abs(noise2(vec2(q.x+q.y,q.z-q.y)*3.34)-0.37);
            float crack = 1.0-smoothstep(0.001,0.028,broken);
            color *= 1.0-0.692*crack;
            float planar = sat(dot(n,normalize(vec3(0.711,0.517,-0.671))));
            color += vec3(0.743,0.527,0.477)*sq(sq(planar))*cleavage*(0.071+1.73*sq(fleck));
        } else if (which < 144) {
            vec3 cuts = intoRock(q,id);
            vec2 veinPlane = vec2(cuts.x-0.437*cuts.y,cuts.z-0.397*cuts.y);
            float metal = noise2(veinPlane*69.37+vec2(3.13*sheen));
            float split = abs(noise2(veinPlane*8.341+vec2(0.119*metal))-0.631);
            color *= (0.411+0.491*metal)*(0.317+0.71*smoothstep(0.173,0.441,p.y));
            float vein = abs(0.677*metal+0.373*sheen-0.423);
            color *= (0.73+0.391*smoothstep(0.003,0.13,vein))*smoothstep(0.0,0.061,split);
            color += vec3(1.091,0.073,0.027)*sat(n.x+0.107)*sq(metal)*sq(sheen);
            color += vec3(1.171,0.971,0.913)*sq(sq(metal))*sq(sat(n.y))*sq(sheen);
        }
    }
    return vec4(ash(color,depth,p.y,0.42),depth);
}

// Distribute the innermost samples down to the point beneath the eye.
// Outside this short interval the authored radial spacing is unchanged.
float bedRadius(float z) {
    float spread = magView();
    if (spread<=0.0) { return distanceAt(z); }
    if (z<=0.5) { return 0.0; }
    return distanceAt(z)-distanceAt(0.5)*spread*(1.0-smoothstep(0.5,31.5,z));
}

vec4 sampleBed(int ix, int iz, float u) {
    int x = (ix+1536)%1536;
    int z = clamp(iz,0,511);
    return mix(texelFetch(bedTex,ivec2(x,z),0),texelFetch(bedTex,ivec2((x+1)%1536,z),0),u);
}

vec4 section(float x, float z) {
    int ix = int(floor(x));
    int iz = int(floor(z));
    return mix(sampleBed(ix,iz,fract(x)),sampleBed(ix,iz+1,fract(x)),fract(z));
}

// The river bank folds over itself in a plan view. Sample the same
// packed stone at three angles, suppressing the edge-on projections.
vec4 aggregate(vec3 p, vec3 axes) {
    vec4 sx = clouds(p.zy+vec2(0.131,0.97));
    vec4 sy = clouds(p.xz+vec2(0.571,0.23));
    vec4 sz = clouds(p.xy+vec2(0.73,0.117));
    return axes.x*sx+axes.y*sy+axes.z*sz;
}

vec3 scree(vec3 n, vec3 rd, vec4 chips, vec4 dust, float wet, float width, float t) {
    float grain = smoothstep(0.37,0.739,0.419*dust.w+0.581*dust.y);
    float nick = sat(2.371*(chips.w-0.491)+0.517);
    float facet = smoothstep(0.281,0.813,0.351*chips.y+0.713*chips.z);
    float wetEdge = sat(wet+0.171*facet);
    float clear = 1.0-smoothstep(0.0057,0.031,width);
    float cleavage = chips.z+0.213*dust.y+0.091*dust.w-0.583;
    float seam = smoothstep(0.013,0.051+width,abs(cleavage));
    float lip = bell(28.71*(cleavage-0.043));
    float cut = sat(0.73*nick+0.427*facet);
    vec3 offset = (chips.xwy-vec3(0.5))*0.877+(dust.zyw-vec3(0.5))*clear;
    vec3 face = normalize(n+offset*(0.29+0.67*roughness));
    vec3 r = reflect(rd,face);
    float day = sat(dot(face,eclipseAxis(t)));
    float fresnel = 1.0-sat(dot(-rd,face));
    vec3 shale = mix(vec3(0.007,0.004,0.006),vec3(0.097,0.059,0.051),cut);
    float albedo = 0.891+0.531*clear*(grain-0.5);
    vec3 color = shale*albedo*(0.43+0.31*face.y+0.39*facet);
    color += vec3(0.673,0.063,0.021)*sq(day)*(0.21+0.57*nick)*(0.271+0.71*facet);
    color += vec3(0.187,0.039,0.023)*sq(sq(fresnel))*(0.27+0.57*facet);
    float hot = pow(sat(dot(eclipseAxis(t),r)),19.0);
    float reflection = pow(sat(dot(normalize(vec3(0.593,0.693,0.417)),r)),21.0);
    float quartz = smoothstep(0.69,0.89,0.571*chips.w+0.59*dust.z);
    float flash = (hot+0.73*reflection)*(0.061+0.27*nick+0.37*wetEdge);
    color += vec3(0.93,0.857,0.891)*flash*(0.417+0.719*quartz*clear);
    color += vec3(0.31,0.191,0.173)*sq(grain)*quartz*clear*(0.21+wet);
    float glint = smoothstep(0.457,0.729,dust.w)*smoothstep(0.31,0.77,nick);
    float lobe = pow(sat(dot(normalize(vec3(0.317,0.711,-0.517)),r)),5.0);
    float broken = clear*(0.113+0.871*sq(glint))*(0.49+0.79*wetEdge);
    color *= 1.0-0.719*(1.0-seam)*clear;
    color += vec3(0.931,0.233,0.107)*lip*sq(day)*broken;
    color += vec3(0.811,0.711,0.637)*broken*(0.061+0.51*lip+0.49*lobe+0.291*quartz);
    return color;
}

vec3 surface(vec3 p, vec3 rd, vec4 hit, float t) {
    float x = hit.y;
    float z = hit.z;
    float r = hit.x*length(rd.xz);
    vec4 cell = section(x,z);
    float arc = atlasAngle();
    float spread = magView();
    float span = 1.0;
    if (arc>=6.28318) {
        span = clamp(0.0061*1536.0/(arc*max(0.001,r)),1.0,57.0);
    }
    float across = (section(x+span,z).w-section(x-span,z).w)/(0.00316536*(arc/2.431)*max(0.0001,r)*span);
    float along = (section(x,z+1.0).w-section(x,z-1.0).w)/(bedRadius(z+1.5)-bedRadius(z-0.5));
    vec2 dir = vec2(0.0,1.0);
    if (length(rd.xz)>0.0000001) { dir = normalize(rd.xz); }
    vec2 grad = along*dir+across*vec2(dir.y,-dir.x);
    if (arc>=6.28318 && r<0.081 && spread>0.0) {
        // At the pole use the same world-space gradient for every azimuth.
        float dx = section(1151.5,1.0).w-section(383.5,1.0).w;
        float dz = section(767.5,1.0).w-section(1535.5,1.0).w;
        grad = mix(vec2(dx,dz)/(2.0*bedRadius(1.5)),grad,smoothstep(0.013,0.081,r));
    }
    vec3 n = normalize(vec3(-grad.x,1.0,-grad.y));
    vec2 g = p.xz;
    vec3 color = vec3(0.0);
    if (hit.w < 0.0) {
        float lateral = g.x-bend(g.y);
        if (g.y< -1.55) { lateral = mix(lateral,g.x+bend(-g.y-2.27),smoothstep(1.55,4.71,-g.y)); }
        float curl = 0.741*sin(2.381*lateral+g.y-2.0*t);
        vec2 stream = vec2(lateral+0.361*curl,0.376*g.y-0.083*cos(t));
        vec4 film = clouds(stream*0.061);
        vec4 ripple = clouds(stream*0.191+0.046*film.xy);
        float edge = exp(9.71*hit.w);
        float drag = 0.113*cos(2.73*g.y+3.51*lateral+2.13*film.y-t*3.0);
        vec2 bias = (film.xy-vec2(0.5))*0.201+(ripple.wz-vec2(0.5))*0.079;
        bias += vec2(0.171*curl,drag);
        vec2 slope = bias-grad*(1.043+0.141*edge);
        vec3 normal = normalize(vec3(slope.x,1.0,slope.y));
        vec3 reflection = reflect(rd,normal);
        float caul = 0.121*sin(3.53*g.y+4.31*lateral+1.691*film.z-2.0*t);
        float coil = bell((reflection.y-0.731+caul+0.217*reflection.x)*13.9);
        color = chrome(reflection,t)*(0.181+0.891*mercury);
        color += vec3(0.931,0.871,0.891)*coil*(0.317+0.771*mercury);
        float distant = smoothstep(3.1,12.1,r);
        float streak = bell((reflection.y-0.11-0.12*film.y)*7.31);
        color += vec3(0.711,0.617,0.579)*distant*(0.117+streak*(0.093+1.217*sq(ripple.x)));
        float bead = bell((hit.w+0.031)*31.0);
        float glint = sat(dot(reflection,eclipseAxis(t)));
        color += vec3(1.182,1.071,1.107)*bead*(0.041+0.341*glint*glint)*(0.163+0.939*film.z);
        color += vec3(0.561,0.079,0.013)*edge*(0.181+0.231*ripple.z);
        color *= 0.917+0.083*cos(38.7*lateral+3.11*g.y+4.073*film.x+3.0*t);
    } else {
        float wet = exp(-4.371*hit.w);
        float cavity = 1.0-smoothstep(0.183,0.471,cell.w);
        vec3 soft = n*n;
        vec3 weights = soft*soft;
        vec3 axes = weights/dot(weights,vec3(1.0));
        vec4 broken = aggregate(p*0.853,axes);
        vec4 fine = aggregate(p*2.17+0.011*broken.xyz,axes);
        float width = hit.x*rigFov()/(min(resolution.y,1.188*resolution.x)*max(0.17,abs(dot(n,rd))));
        float grit = fine.w;
        color = scree(n,rd,broken,fine,wet,width,t)*(0.847-0.317*cavity);
        color += vec3(0.173,0.037,0.023)*wet*sat(n.y);
        float shard = smoothstep(0.319,0.447,broken.y+0.417*(broken.z-0.5));
        float facet = smoothstep(0.617,0.853,broken.w+0.371*broken.x);
        color *= 0.171+0.811*shard;
        color += vec3(0.491,0.417,0.39)*facet*sq(grit)*exp(-0.085*r)*(0.241+0.617*wet);
        float fall = smoothstep(5.0,24.0,r);
        color *= 1.0-0.773*fall;
        if (hit.w>0.141 && cell.z<1.11) {
            float rise = 0.09+0.251*cell.z;
            vec3 dome = normalize(n+rise*vec3(broken.x-0.5,0.0,broken.y-0.5));
            vec3 metal = chrome(reflect(rd,dome),t);
            vec3 ink = (vec3(0.003,0.001,0.003)+metal*vec3(0.081,0.071,0.073))*smoothstep(0.0,0.471,cell.z);
            ink += vec3(0.511,0.177,0.103)*bell((cell.z-0.643)*12.7)*sq(broken.y);
            color = mix(ink,color,smoothstep(0.421,1.081,cell.z+0.11*broken.z));
        }
    }
    float shore = bell(hit.w*21.9);
    color = mix(color,vec3(0.141,0.051,0.043),0.891*shore);
    float shadow = exp(-sq((p.x+5.74)*0.294)-sq((p.z-12.11)*0.237));
    vec4 mist = clouds(g*0.017+vec2(0.031*cos(t),0.017*sin(t)));
    return ash(color*(1.0-0.471*shadow),hit.x,max(0.0,p.y-0.573),0.31*mist.x+0.631*mist.z);
}

vec3 driftMist(vec3 color, vec3 ro, vec3 rd, float depth, float t) {
    if (rd.y>0.181 || depth<11.71) { return color; }
    vec3 wind = vec3(1.73*cos(t),0.33*sin(2.0*t),1.17*sin(t));
    float tr = 1.0;
    vec3 glow = vec3(0.0);
    for (int j = 0; j<4; j++) {
        float span = 12.73+float(j)*7.17;
        float enter = smoothstep(span,span+7.17,depth);
        if (enter<=0.0) { break; }
        vec3 p = ro+rd*span+wind;
        vec4 f = clouds(vec2(p.x*0.0091+p.z*0.0173,p.y*0.027+p.z*0.011));
        vec4 w = clouds(vec2(p.x*0.0193,p.y*0.0473)+0.071*f.zw);
        float lint = 0.51*f.y+0.313*f.z+0.197*w.z;
        float v = (p.y-1.391-3.19*(f.y-0.457)-0.057*abs(p.x));
        float density = smoothstep(0.421,0.637,lint)*bell(v*0.617)*enter*(1.0-smoothstep(0.101,0.181,rd.y));
        float opacity = (0.167+0.641*dustfall)*density;
        glow += tr*opacity*vec3(0.741,0.231,0.183)*(0.317+0.891*w.z);
        tr *= 1.0-opacity;
    }
    return color*tr+glow;
}

vec4 draw(vec2 uv) {
    vec3 ro = camera();
    vec3 rd = viewRay(uv);
    float t = clockPhase();
    vec4 hit = texelFetch(depthTex,ivec2(uv*vec2(textureSize(depthTex,0))),0);
    float d = hit.x;
    vec4 stone = texelFetch(solidsTex,ivec2(uv*vec2(textureSize(solidsTex,0))),0);
    if (stone.a > 0.0) {
        vec4 polished = polish(ro,rd,t,stone);
        if (polished.a>12.73 && rigChanged()) {
            vec3 fogged = driftMist(polished.rgb,ro,rd,polished.a,t);
            return vec4(mix(polished.rgb,fogged,magView()),polished.a);
        }
        return polished;
    }
    if (d > 190.0) { return vec4(driftMist(valley(rd),ro,rd,d,t),d); }
    vec3 p = ro+rd*d;
    vec3 ground = surface(p,rd,hit,t);
    if (d > 34.0) {
        ground = mix(ground,valley(rd),smoothstep(34.0,61.0,d));
    }
    return vec4(driftMist(ground,ro,rd,d,t),d);
}

void main() { fragColor = draw(v_texCoord); }
