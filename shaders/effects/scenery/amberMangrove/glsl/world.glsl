#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunbeams;
uniform float canopy;
uniform float ripples;
uniform float mist;
uniform float tannin;
uniform sampler2D branchTex;
uniform sampler2D listTex;
uniform sampler2D standTex;
uniform sampler2D mirrorTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
float sat(float x) { return clamp(x,0.0,1.0); }
float sq(float x) { return x*x; }
float wrapMod(float x, float m) { return x-m*floor(x/m); }
float hash21(ivec2 p) {
    vec2 uv = vec2((((p+ivec2(1000000000))%ivec2(1000000))*1031)%ivec2(1000000))*0.000001;
    vec3 p3 = uv.xyx;
    // Bound each stage before reducing. A contracted dot product can
    // otherwise move a stone or a tree across the cell boundary.
    vec3 term = min(p3*(p3.yzx+vec3(33.33)),vec3(35.0));
    float pair = min(term.x+term.y,70.0);
    p3 += vec3(min(pair+term.z,105.0));
    return fract((p3.x + p3.y) * p3.z);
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

float rigBlend() {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float shift = 0.2*length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

float lagoonCenterX(float z) {
    float a = z*TAU/PERIOD_Z;
    return 1.13*sin(a)-0.38*cos(2.0*a+0.5)+0.086*cos(3.0*a-0.71);
}

vec3 boat() {
    float t = fract(time)*TAU;
    float z = fract(travel)*PERIOD_Z;
    float x = lagoonCenterX(z)+(drift-0.5)*0.86+0.065*sin(t);
    float h = 1.24+(altitude-0.5)*0.62+0.022*cos(2.0*t);
    return vec3(x,h,z);
}

mat3 lagoonBasis() {
    vec3 eye = boat();
    vec3 look = vec3(lagoonCenterX(eye.z+10.4),2.14+(altitude-0.5)*0.24,eye.z+12.0);
    vec3 front = normalize(look-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),front));
    return mat3(right,cross(front,right),front);
}
vec3 lagoonEye() {
    vec3 eye = boat();
    if (rigChanged()) {
        mat3 axes = lagoonBasis();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],3.2);
    }
    return eye;
}
mat3 lagoonFrame() {
    mat3 a = lagoonBasis();
    return mat3(rigDirection(a[0],a[0],a[1],a[2]),rigDirection(a[1],a[0],a[1],a[2]),rigDirection(a[2],a[0],a[1],a[2]));
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(mix(hash21(ivec2(roundEven((i)*100.0))), hash21(ivec2(roundEven((i + vec2(1.0, 0.0))*100.0))), u.x),
               mix(hash21(ivec2(roundEven((i + vec2(0.0, 1.0))*100.0))), hash21(ivec2(roundEven((i + vec2(1.0, 1.0))*100.0))), u.x), u.y);
}

float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(ivec2(roundEven((vec2(i.x,y0))*100.0))),hash21(ivec2(roundEven((vec2(i.x+1.0,y0))*100.0))),u.x),
               mix(hash21(ivec2(roundEven((vec2(i.x,y1))*100.0))),hash21(ivec2(roundEven((vec2(i.x+1.0,y1))*100.0))),u.x),u.y);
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

vec4 rootTunnel(vec3 eye, vec3 ray, float limit, int layer) {
    // A reflected ray only sees geometry above the water plane.
    float clipDepth = 0.025;
    if (layer==1) { clipDepth = -eye.y/max(0.0001,ray.y); }
    vec2 uv = ray.xy/max(ray.z,0.001)*vec2(0.3125,0.45)+vec2(0.5);
    if (rigChanged()) {
        vec3 direction = ray;
        if (layer==1) { direction.y = -direction.y; }
        vec3 localDir = transpose(lagoonFrame())*direction;
        uv = localDir.xy/max(localDir.z,0.001)*vec2(0.3125,0.45)+vec2(0.5);
    }
    ivec2 tile = ivec2(clamp(uv,vec2(0.0),vec2(0.99999))*vec2(72.0,48.0));
    vec4 closest = vec4(0.0,0.0,0.0,limit);
    vec4 jump = texelFetch(standTex,tile+ivec2(0,48*layer),0);
    for (int block = 0; block<3; block++) {
        uint activeSet = uint(jump[block]);
        for (int j = 0; j<18; j++) {
            if (activeSet==0u) { break; }
            uint lowest = activeSet & (~activeSet+1u);
            int col = int(floatBitsToUint(float(lowest)) >> 23u)-127;
            activeSet = activeSet & (activeSet-1u);
            int groupId = block*18+col;
            // Include the two rear stands, cell phase and full root reach.
            if (!rigChanged() && float(groupId/3)*2.0-10.0>closest.w*ray.z) { return closest; }
            vec4 bits = texelFetch(listTex,tile+ivec2(col*72,(block+3*layer)*48),0);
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
                int id = (groupId%27)*64+offset+index;
                int row = 2*(groupId/27);
                vec4 a = texelFetch(branchTex,ivec2(id,row),0);
                vec4 b = texelFetch(branchTex,ivec2(id,row+1),0);
                vec4 hit = limbHit(eye,ray,a,b,clipDepth,closest.w);
                if (hit.w<closest.w) { closest = hit; }
            }
        }
    }
    return closest;
}

// Lenticels soften with distance and a band of moss follows the tide mark.
vec3 bark(vec3 p, vec3 n, vec3 d, float depth, float t) {
    float y = p.y;
    float mottle = mappedNoise(vec2(p.x * 3.8 + p.y * 0.65, p.z * 3.5 + p.y * 0.45), 84.0);
    float grain = mappedNoise(vec2(p.x * 11.5 + mottle * 1.6, p.z * 11.0 + p.y * 4.2), 264.0);
    float lenticel = mappedNoise(vec2(p.x * 26.0 + p.y * 14.0, p.z * 24.0 - p.y * 9.0), 576.0);
    float footprint = smoothstep(6.5, 17.0, depth);
    lenticel = mix(lenticel, 0.5, 0.80 * footprint);
    float fissure = smoothstep(0.04, 0.24, abs(grain - 0.52));
    float dry = smoothstep(0.08, 0.56, y + 0.22 * (mottle - 0.5));
    float canopyShade = mappedNoise(vec2(p.x * 1.65 - 0.45 * y + 0.12 * cos(t), p.z * (32.0/PERIOD_Z) - 0.22 * y), 32.0);
    float sun = smoothstep(0.30, 0.72, canopyShade + 0.22 * (mottle - 0.50));
    vec3 light = normalize(vec3(0.35, 0.56, 0.63));
    vec3 perturbed = normalize(n + vec3(grain - 0.5, (lenticel - 0.5) * 0.65, mottle - 0.5) * (0.28 + 0.14 * mottle));
    float lambert = sat(dot(perturbed, light));
    float rim = pow(1.0 - sat(dot(-d, perturbed)), 2.8);
    float moist = pow(sat(dot(reflect(d, perturbed), light)), 22.0);
    vec3 darkBark = vec3(0.068, 0.048, 0.034);
    vec3 warmBark = vec3(0.245, 0.178, 0.122);
    vec3 lichenGrey = vec3(0.311, 0.318, 0.294);
    vec3 wood = mix(darkBark, warmBark, sat(0.45 * mottle + 0.35 * grain + 0.20 * lenticel));
    vec3 shell = mix(wood, lichenGrey, smoothstep(0.56, 0.79, mottle * 0.65 + lenticel * 0.35) * dry);
    float mossBand = smoothstep(0.16, 0.52, y) * (1.0 - smoothstep(0.62, 1.45, y)) * smoothstep(0.56, 0.84, grain);
    shell = mix(shell, vec3(0.062, 0.088, 0.032), mossBand * 0.45);
    vec3 base = shell * (0.68 + 0.32 * fissure) * (0.22 + 0.78 * dry);
    vec3 indirect = vec3(0.128, 0.152, 0.177) * (0.52 + 0.48 * perturbed.y);
    vec3 key = vec3(1.14, 0.96, 0.794) * (0.14 + 1.18 * sun * sunbeams) * (lambert * 0.78 + 0.68 * rim);
    vec3 sideFill = vec3(0.185, 0.155, 0.115) * sat(dot(perturbed, normalize(vec3(lagoonCenterX(p.z) - p.x, 1.6, 1.6)))) * dry;
    vec3 wet = vec3(0.92, 0.72, 0.48) * (sun + 0.14) * (0.015 * rim + moist * (0.125 - 0.105 * dry));
    float caustic = sq(sat(0.65 - 0.5 * cos(9.0 * y + 1.45 * sin(3.6 * p.x + t) + 0.65 * mottle)));
    float bounce = smoothstep(0.32, 0.90, mottle + 0.38 * lenticel) * caustic;
    vec3 waterFill = vec3(0.125, 0.072, 0.018) * bounce * sat(1.30 - y) * sat(0.42 - perturbed.y);
    float cavity = smoothstep(0.02, 0.68, y) * 0.46 + 0.54;
    vec3 glint = vec3(0.061,0.082,0.099) * dry * rim * (0.2 + 0.8 * fissure);
    return glint + base * (indirect + key + sideFill) * cavity + wet + waterFill;
}

// Integrate backlit leaves across the dome and denser bank vegetation.
vec3 crown(vec3 eye, vec3 ray, float extent, vec3 bg, float t) {
    float v = length(vec2(0.54 * ray.x, max(0.0, ray.y)));
    float A = max(0.00001, v * v);
    float B = ray.y * eye.y + 0.54 * 0.54 * eye.x * ray.x;
    float C = eye.y * eye.y + sq(0.54 * eye.x);
    if (v * extent + sqrt(C) < 2.50) { return bg; }
    vec3 sun = normalize(vec3(0.285, 0.42, 0.88));
    float halo = pow(sat(dot(sun, ray)), 12.0);
    vec3 col = vec3(0.0);
    float through = 1.0;
    for (int i = 0; i < 11; i++) {
        float h = float(i) * 0.46 + 2.66;
        if (rigChanged() && C>=h*h) { continue; }
        float path = (sqrt(max(0.001, B * B - A * (C - h * h))) - B) / A;
        if (path >= extent || through < 0.020) { break; }
        vec3 p = eye + ray * path;
        float x = p.x - lagoonCenterX(p.z);
        float u = h * atan(0.54 * p.x, p.y + 0.0001);
        float air = 1.0 - smoothstep(9.0, 24.5, path);
        float warp = mappedNoise(vec2(u * 0.42 + h * 0.37, p.z * (8.0/PERIOD_Z) + h * 0.29), 8.0);
        float a = mappedNoise(vec2(u * 0.56 + 0.48 * warp + 0.25 * h, p.z * (10.0/PERIOD_Z) + 0.35 * h), 10.0);
        if (i==0 && a+0.52*warp<0.88) { continue; }
        float b = mappedNoise(vec2(1.42 * u + 1.05 * h, (38.0/PERIOD_Z) * p.z + 0.65 * warp), 38.0);
        float c = mappedNoise(vec2(u * 4.85 + h * 5.7, p.z * (118.0/PERIOD_Z)), 118.0);
        float flankWall = smoothstep(1.35, 3.85, abs(x)) * smoothstep(0.65, 3.2, p.y);
        float density = 0.42 * a + 0.33 * b + 0.25 * c + 0.14 * canopy + 0.14 * flankWall;
        float edge = 0.785 - 0.115 * flankWall - 0.115 * smoothstep(4.1, 7.6, h);
        edge += (1.0-smoothstep(2.86,4.64,h)) * (0.215-0.34*warp);
        if (density < edge - 0.15) { continue; }
        vec2 q = vec2(u * 9.8 + h * 3.4 + 0.20 * sin(t + h + 2.8 * u), p.z * (268.0/PERIOD_Z) + 1.25 * h);
        float leaf = mappedNoise(q, 268.0);
        float vein = mix(mappedNoise((590.0/268.0)*q, 590.0), 0.50, smoothstep(8.5, 18.5, path));
        float clump = smoothstep(edge - 0.042, edge + 0.028, density + 0.44 * (leaf - 0.50) + 0.24 * (vein - 0.50));
        float sunPass = sat(0.28 + 0.72 * (c - 0.46) + 0.52 * (vein - 0.42) + 0.36 * halo + 0.32 * (a - 0.48));
        vec3 deepGreen = vec3(0.008, 0.018, 0.006);
        vec3 midGreen = vec3(0.068, 0.128, 0.024);
        vec3 goldenLeaf = vec3(0.341, 0.393, 0.079);
        vec3 lit = mix(deepGreen, midGreen, sat(sunPass * 1.15));
        lit *= 0.36 + 0.64 * smoothstep(0.18, 0.80, a);
        float backlit = smoothstep(0.56, 0.90, leaf * 0.48 + vein * 0.52) * (0.55 + 1.35 * halo + 0.45 * sunbeams);
        lit += goldenLeaf * backlit * (1.0 - 0.45 * flankWall);
        lit = mix(vec3(0.115, 0.118, 0.058) * (0.70 + 0.45 * sunbeams), lit, air);
        clump *= smoothstep(0.0, 0.42, extent - path);
        col += lit * through * clump;
        through *= 1.0 - clump;
    }
    return col + bg * through;
}

vec3 endStand(vec3 eye, vec3 dir, float distanceZ) {
    // An irregular stand on the outside of the bend, behind the near trees.
    vec3 p = eye+dir*(distanceZ/max(0.56,abs(dir.z)));
    float x = p.x-lagoonCenterX(p.z);
    float y = p.y-0.91;
    float twist = p.z*TAU/24.0;
    float tilt = sin(twist);
    float a = mappedNoise(vec2(1.37*x+0.76*y,p.z*0.375+1.63*y),9.0);
    float b = mappedNoise(vec2(x*4.9+1.81*y,p.z*0.5+5.73*y),12.0);
    float c = mappedNoise(vec2(x*18.6-4.83*y,p.z+16.80*y),24.0);
    float d = mappedNoise(vec2(x*34.8+4.68*y,p.z*2.5+37.0*y),60.0);
    float height = y+0.39*abs(x)+0.9*a;
    float light = smoothstep(0.18,0.93,a*0.65+0.31*b+0.19*c);
    vec3 floorCol = vec3(0.051,0.031,0.024)*(0.14+0.88*b+0.67*c);
    vec3 distant = mix(vec3(0.009,0.025,0.024),vec3(0.119,0.160,0.032),light);
    vec3 shade = mix(floorCol,distant,smoothstep(-0.25,1.81,height));
    shade *= (0.17+c*0.96+d*0.81);
    float sapling = x*1.03-0.11*y+0.11*sin(1.47*y+1.19*x+tilt)+0.27*tilt;
    float stem = abs(fract(sapling)-0.5);
    float small = 1.0-smoothstep(0.025,0.066,stem);
    shade *= 1.0-small*(0.76-0.23*c);
    float sky = smoothstep(7.3,12.2,height+2.8*b+3.20*d);
    float halo = pow(sat(dot(dir,normalize(vec3(0.25,0.52,0.87)))),17.0);
    vec3 sun = vec3(0.49,0.60,0.72)+vec3(1.13,0.93,0.70)*halo;
    return mix(shade,sun,sky);
}
// Cross the far bank continuously as the boat advances into a new stand.
vec3 distantGrove(vec3 eye, vec3 dir, float t) {
    float phase = fract(eye.z*sign(dir.z)/8.0);
    vec3 a = endStand(eye,dir,30.0-8.0*phase);
    vec3 b = endStand(eye,dir,38.0-8.0*phase);
    if (rigChanged() && abs(dir.z)<0.50) {
        vec3 bank = endStand(eye,dir,30.0);
        return mix(bank,mix(a,b,smoothstep(0.22,0.95,phase)),1.0-rigBlend()*(1.0-smoothstep(0.0,0.50,abs(dir.z))));
    }
    return mix(a,b,smoothstep(0.22,0.95,phase));
}

vec3 humidAir(vec3 eye, vec3 dir, float dist, float t, vec3 col) {
    float haze = 1.0-exp(-max(0.0,dist-2.6)*(0.017+0.028*mist));
    vec3 result = mix(col,vec3(0.216,0.197,0.173),haze*haze);
    float amount = 0.0;
    for (int i = 0; i<7; i++) {
        float worldZ = (floor(eye.z/4.0)+sign(dir.z)*float(i)+0.52)*4.0;
        float s = (worldZ-eye.z)*sign(dir.z)/max(0.001,abs(dir.z));
        if (s>=dist+1.35) { break; }
        if (s<0.2) { continue; }
        vec3 p = eye+s*dir;
        float key = wrapMod(floor(worldZ/4.0),6.0);
        float u = p.x-lagoonCenterX(worldZ)-((0.64+0.14*cos(4.7*key))*p.y-1.69+2.68*cos(key*4.7));
        float width = 0.34+0.27*smoothstep(2.72,6.21,p.y);
        float streak = 0.41+0.59*noise2(vec2(39.0*u+0.33*sin(t),key*6.2));
        float band = exp(-sq(u/width))+0.52*exp(-sq((u-width)*6.35));
        float fade = smoothstep(0.8,3.68,s)*(1.0-smoothstep(14.0,25.0,s));
        fade *= smoothstep(-1.3,1.3,dist-s)*smoothstep(0.1,2.6,p.y)*(1.0-smoothstep(4.8,7.0,p.y));
        amount += fade*band*streak;
    }
    return result+vec3(0.276,0.222,0.139)*amount*sunbeams*(0.31+1.12*mist);
}

vec3 viewForest(vec3 eye, vec3 dir, vec4 hit, float t) {
    vec3 col = vec3(0.0);
    float depth = min(26.0,hit.w);
    if (dot(hit.xyz,hit.xyz)>0.0 && hit.w<26.0) {
        vec3 p = eye+dir*depth;
        col = bark(p,normalize(hit.xyz),dir,depth,t);
        if (depth>20.5) { col = mix(col,distantGrove(eye,dir,t),smoothstep(20.5,26.0,depth)); }
    } else {
        col = distantGrove(eye,dir,t);
    }
    vec3 bg = crown(eye,dir,depth,col,t);
    float nearLeaf = max(0.0,4.41-eye.y)/max(0.001,dir.y);
    return humidAir(eye,dir,min(depth,nearLeaf+2.14),t,bg);
}

// The water and the mirrored camera share a horizontal projection.
// Overscan admits rays bent past the film edge by the ripple normals.
vec3 bankAxis(vec3 eye) {
    return normalize(vec3(lagoonCenterX(eye.z+10.4)-eye.x,0.0,12.0));
}

vec2 lakeFilm() {
    vec2 size = resolution/min(resolution.y,resolution.x*1.24);
    return size*vec2(0.566,0.545)+vec2(0.032,0.021);
}

// Mirror and resolve share the viewport aspect even though the mirror
// stores fewer rows. Ease the authored upper half into the reflected lens.
vec2 reflectedFilm(float w) {
    vec2 viewSize = resolution;
    vec2 filmSize = viewSize/min(viewSize.y,viewSize.x*1.24);
    return mix(lakeFilm()*vec2(1.0,0.5),filmSize*(0.52*rigFov()/0.98)+vec2(0.086),w);
}

vec2 reflectedBias(float w) {
    return vec2(0.0,0.5*(1.0-w)*lakeFilm().y);
}

mat3 reflectedFrame(float w) {
    mat3 axes = lagoonFrame();
    vec3 flip = vec3(1.0,-1.0,1.0);
    vec3 front = normalize(mix(bankAxis(boat()),flip*axes[2],w));
    vec3 pole = mix(vec3(0.0,1.0,0.0),-flip*axes[1],w);
    vec3 right = normalize(cross(pole,front));
    return mat3(right,cross(front,right),front);
}

vec3 inWater(vec3 eye, vec3 reflected) {
    vec3 front = bankAxis(eye);
    vec3 side = vec3(front.z,0.0,-front.x);
    vec2 q = vec2(dot(reflected,side),reflected.y)/max(0.01,dot(reflected,front))/lakeFilm();
    vec2 uv = vec2(q.x*0.5+0.5,q.y);
    if (rigChanged()) {
        float w = rigBlend();
        vec3 projected = transpose(reflectedFrame(w))*reflected;
        uv = 0.5*((projected.xy/max(0.001,projected.z)-reflectedBias(w))/reflectedFilm(w)+vec2(1.0));
    }
    vec2 dims = vec2(textureSize(mirrorTex,0));
    vec2 pos = clamp(uv*dims-vec2(0.5),vec2(0.0),max(vec2(0.0),dims-vec2(1.0)));
    ivec2 a = ivec2(floor(pos));
    ivec2 b = ivec2(ceil(pos));
    vec2 f = fract(pos);
    vec3 lo = mix(texelFetch(mirrorTex,a,0).rgb,texelFetch(mirrorTex,ivec2(b.x,a.y),0).rgb,f.x);
    vec3 hi = mix(texelFetch(mirrorTex,ivec2(a.x,b.y),0).rgb,texelFetch(mirrorTex,b,0).rgb,f.x);
    return mix(lo,hi,f.y);
}

// Leaves ride the displaced water. Rotate the blade around its midrib,
// taper the tip and keep the edge soft at grazing angles.
vec3 floatingLeaves(vec3 p, float t, float depth, vec3 base) {
    if (depth>10.0) { return base; }
    vec2 q = p.xz*vec2(2.2,2.0);
    vec2 id = vec2(floor(q.x),wrapMod(floor(q.y),48.0));
    float h = hash21(ivec2(roundEven((id+vec2(31.0,17.0))*100.0)));
    if (h<0.86) { return base; }
    float k = hash21(ivec2(roundEven((id+vec2(9.0))*100.0)));
    vec2 jitter = vec2(hash21(ivec2(roundEven((id+vec2(3.0))*100.0))),k)-vec2(0.5);
    vec2 d = fract(q)-vec2(0.5)-0.54*jitter-0.063*vec2(sin(t+6.0*h),cos(t+6.0*k));
    float angle = 5.1*k+0.31*sin(t+3.26*h);
    vec2 axis = vec2(cos(angle),sin(angle));
    float u = dot(d,axis);
    float v = dot(d,vec2(-axis.y,axis.x))+0.65*u*u;
    float len = 0.087+0.052*k;
    float aa = 0.0021*depth;
    float edgeD = max(abs(u)-len,abs(v)-0.042*(1.0-sq(u/len)));
    float cover = (1.0-smoothstep(-aa,aa,edgeD))*(1.0-smoothstep(5.6,10.0,depth));
    float rib = 1.0-smoothstep(0.001,0.006+aa,abs(v));
    vec3 blade = mix(vec3(0.045,0.026,0.008),vec3(0.38,0.23,0.025),k);
    return mix(base,blade*(0.59+0.58*sunbeams)*(0.76+0.28*rib+1.78*v),cover);
}

// Intersect a periodic capillary wave field before tracing the reflected bank
// and the refracted gravel. Derivatives come from the same displaced surface.
vec3 rippleField(vec2 p, float t) {
    float t1 = dot(vec2(1.43,TAU*0.5),p)-t;
    float t2 = dot(vec2(-5.81,TAU*1.25),p)+t*2.0;
    float t3 = dot(vec2(14.6,TAU*2.125),p)+t*3.0;
    float t4 = dot(vec2(-9.2,TAU*3.625),p)-t*4.0;
    vec4 phase = vec4(t1,t2,t3,t4);
    vec4 a = vec4(0.0035,0.00081,0.00034,0.00029)*(0.18+1.00*ripples);
    vec4 grad = a*cos(phase);
    return vec3(dot(a,sin(phase)),dot(grad,vec4(1.43,-5.81,14.6,-9.2)),dot(grad,TAU*vec4(0.5,1.25,2.125,3.625)));
}

vec3 shadeMangroveWater(vec3 eye, vec3 dir, float water, vec3 ripple, float t) {
    vec3 lake = eye + dir * water;
    float turbulence = 0.22 + 0.52 * (1.0 - smoothstep(2.2, 14.0, water));
    float swellA = mappedNoise(lake.xz * vec2(1.85, 3.25) + vec2(0.18 * cos(t), 0.26 * sin(t)), 78.0);
    float swellB = mappedNoise(lake.xz * vec2(4.20, 164.0/PERIOD_Z) - vec2(0.24 * sin(t), 0.18 * cos(t)), 164.0);
    float nx = -ripple.y * turbulence * 0.72 + (swellA - 0.5) * 0.022 * turbulence;
    float nz = (-ripple.z * 0.82 + (swellB - 0.5) * 0.036) * turbulence;
    vec3 normal = normalize(vec3(nx, 1.0, nz));
    vec3 reflected = reflect(dir, normal);
    vec3 env = inWater(eye,reflected);
    float angular = pow(1.0 - sat(dot(-dir, normal)), 4.6);
    vec3 body = mix(vec3(0.008, 0.005, 0.002), vec3(0.034, 0.019, 0.006), tannin);
    float pool = exp(-sq((lake.x - lagoonCenterX(lake.z)) * 0.42)) * smoothstep(3.0, 14.0, water);
    float sunSpot = mappedNoise(vec2(0.85 * lake.x + 0.35 * cos(t), (16.0/PERIOD_Z) * lake.z), 16.0);
    vec3 amberPool = vec3(0.147, 0.098, 0.034) * smoothstep(0.45, 0.86, sunSpot) * pool * sunbeams;
    vec3 c = amberPool + body * (0.90 - angular * 0.58) + env * vec3(0.84, 0.74, 0.56) * (0.62 + 0.52 * angular);
    float flare = pow(sat(dot(reflected, normalize(vec3(0.28, 0.44, 0.87)))), 54.0);
    c += vec3(0.62, 0.46, 0.24) * flare * sunbeams * (0.35 + 0.65 * smoothstep(0.08, 0.32, env.g));
    float shadow = smoothstep(0.63,3.92,abs(lake.x-lagoonCenterX(lake.z)));
    c *= 0.90-0.58*shadow;
    c = floatingLeaves(lake, t, water, c);
    if (water > 20.0) {
        vec3 shore = viewForest(eye, dir, vec4(0.0, 0.0, 0.0, 26.0), t);
        c = mix(c, shore, smoothstep(20.0, 25.9, water));
    }
    return max(c, vec3(0.0));
}


// Follow the outer arc of the leaf vault from above. The wet upper
// crowns split at different heights and fade into the same humid air.
vec3 overstory(vec3 eye, vec3 dir, float t) {
    vec3 haze = vec3(0.216,0.197,0.173);
    float halo = pow(sat(dot(dir,normalize(vec3(0.25,0.52,0.87)))),17.0);
    vec3 sky = vec3(0.49,0.60,0.72)+vec3(1.13,0.93,0.70)*halo;
    vec3 col = mix(haze,sky,smoothstep(0.0,0.25,dir.y));
    if (dir.y>=0.0) { return col; }
    float dist = (eye.y-5.0)/max(0.0001,-dir.y);
    if (dist>165.0) { return haze; }
    for (int layer = 0; layer < 4; layer++) {
        float i = float(layer);
        float s = max(0.0,(eye.y-5.0-0.47*i)/max(0.0001,-dir.y));
        if (s>164.0 || eye.y<=5.0+0.47*i) { continue; }
        vec3 p = eye+s*dir;
        float u = p.x+0.057*sin(t+p.x*2.4)+3.65*i;
        float clump = mappedNoise(vec2(0.56*u,p.z*(10.0/PERIOD_Z)),10.0);
        float cut = mappedNoise(vec2(2.64*u,p.z*(71.0/PERIOD_Z)),71.0);
        float leaf = mappedNoise(vec2(9.8*u,p.z*(268.0/PERIOD_Z)),268.0);
        float lit = sat(0.54*clump+0.28*cut+0.18*leaf);
        vec3 branch = mix(vec3(0.008,0.018,0.006),vec3(0.068,0.128,0.024),sat(0.30+0.70*clump))*(0.36+0.64*leaf);
        branch += vec3(0.341,0.393,0.079)*smoothstep(0.52,0.82,lit)*(0.55+0.45*sunbeams+halo);
        float fog = 1.0-exp(-max(0.0,s-2.6)*(0.017+0.028*mist));
        float cover = smoothstep(0.30+0.077*i,0.42+0.077*i,lit)*smoothstep(0.0,0.71,s);
        if (layer==0) { cover = 1.0; }
        col = mix(col,mix(branch,haze,max(fog*fog,smoothstep(90.0,164.0,s))),cover);
    }
    return col;
}

vec4 draw(vec2 uv) {
    vec3 eye = boat();
    float t = fract(time)*TAU;
    vec3 look = vec3(lagoonCenterX(eye.z+10.4),2.14+(altitude-0.5)*0.24,eye.z+12.0);
    vec3 front = normalize(look-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),front));
    vec3 up = cross(front,right);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    vec3 dir = normalize(front*0.98+film.x*right+film.y*up);
    if (rigChanged()) {
        eye = lagoonEye();
        dir = normalize(lagoonFrame()*vec3(film*rigFov(),0.98));
    }
    if (rigChanged()) {
        if (eye.y<=0.0) { return vec4(0.002,0.006,0.004,1.0); }
        if (eye.y>5.0) {
            return vec4(overstory(eye,dir,t),1.0);
        }
    }
    float water = eye.y/max(0.0001,-dir.y);
    vec3 ripple = vec3(0.0);
    if (water<29.0) {
        ripple = rippleField(eye.xz+dir.xz*water,t);
        water = (eye.y-ripple.x)/max(-dir.y,0.001);
    }
    vec4 primary = rootTunnel(eye,dir,min(water,26.0),0);
    if (primary.w<water || water>25.99) {
        return vec4(viewForest(eye,dir,primary,t),1.0);
    }
    return vec4(shadeMangroveWater(eye,dir,water,ripple,t),1.0);
}

void main() { fragColor = draw(v_texCoord); }
