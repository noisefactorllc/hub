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
uniform sampler2D caveTex;
uniform sampler2D dayTex;
uniform sampler2D rootTex;
uniform sampler2D maskTex;
uniform sampler2D shaftTex;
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
vec4 rootAt(int id, float y) {
    float row = clamp(y*32.0-0.5,0.0,254.999);
    int j = int(floor(row));
    return mix(texelFetch(rootTex,ivec2(id,j),0),texelFetch(rootTex,ivec2(id,j+1),0),fract(row));
}
// Integrate the light column once. Each layer only contributes along
// its visible interval. Thin roots partially cover the back layer.
vec3 mistLight(vec3 eye, vec3 ray, vec3 stops, vec3 weights, int layer) {
    vec2 start = eye.xz+(6.631-eye.y)*sunSlope();
    vec2 stepDir = ray.xz-ray.y*sunSlope();
    float span = max(0.041,dot(stepDir,stepDir));
    float u = dot(vec2(0.391,3.271)-start,stepDir)/span;
    float begin = max(0.0,u-4.671*inversesqrt(span));
    float stop = min(23.1,stops.x);
    float end = min(stop,u+4.671*inversesqrt(span));
    if (begin>=end) { return vec3(0.0); }
    // Bound the projected light column including the rim filter footprint.
    vec2 delta = start-vec2(0.391,3.271);
    float along = clamp(-dot(delta,stepDir)/max(0.0000001,dot(stepDir,stepDir)),begin,end);
    vec2 nearestBeam = delta+along*stepDir;
    if (dot(nearestBeam,nearestBeam)>24.01) { return vec3(0.0); }
    int count = 17;
    if (layer==1) { count = 9; }
    float spacing = (end-begin)/float(count);
    vec2 light = vec2(0.0);
    vec2 origin = (start-vec2(0.391,3.271))*46.0+vec2(255.5);
    vec2 deltaUV = stepDir*46.0;
    for (int i = 0; i<26; i++) {
        if (i>=count) { break; }
        float offset = begin+spacing*float(i);
        vec3 widths = clamp(stops-vec3(offset),vec3(0.0),vec3(spacing));
        float width = dot(weights,widths);
        if (width<=0.0) { break; }
        float d = offset+0.5*dot(weights,widths*widths)/max(0.000001,width);
        vec2 coord = clamp(origin+d*deltaUV,vec2(0.0),vec2(510.999));
        vec4 corners = texelFetch(shaftTex,ivec2(floor(coord)),0);
        vec2 f = fract(coord);
        float beam = mix(mix(corners.x,corners.y,f.x),mix(corners.z,corners.w,f.x),f.y);
        float y = eye.y+d*ray.y;
        float plume = beam*smoothstep(-0.5,0.37,y)*(1.0-smoothstep(5.97,7.51,y));
        light += vec2(1.0,sat(y*0.147))*plume*(0.683+0.065*y)*width;
    }
    vec3 shafts = vec3(0.015,0.178,0.186)*light.x+vec3(0.211,0.189,0.107)*light.y;
    return shafts*sunbeam*(0.117+0.811*mist);
}
vec4 vines(vec3 eye, vec3 ray, vec4 base, int layer) {
    float slope = ray.y/max(0.001,dot(ray.xz,ray.xz));
    float planar = length(ray.xz);
    vec2 side = vec2(1.0,0.0);
    if (planar>0.000001) { side = normalize(vec2(-ray.z,ray.x)); }
    int page = layer;
    if (ray.z<0.0) { page += 2; }
    float nearest = base.w;
    float coverage = 0.0;
    float second = base.w;
    vec4 rear = vec4(0.0);
    vec3 plant = vec3(0.0);
    vec2 angles = ray.xy/max(0.000001,planar);
    vec2 cell = floor(angles*vec2(96.0,32.0)+vec2(96.0,24.0));
    ivec2 tile = ivec2(clamp(cell,vec2(0.0),vec2(191.0,79.0)));
    vec4 lanes = texelFetch(maskTex,tile+ivec2(0,page*80),0);
    for (int c = 0; c<3; c++) {
        if (!moved && ray.z<0.11) { break; }
        uint bits = uint(lanes[c]);
        for (int j = 0; j<16; j++) {
            if (bits==0u) { break; }
            uint lowBit = bits & (~bits+1u);
            int i = c*16+int(floatBitsToUint(float(lowBit)) >> 23u)-127;
            bits = bits & (bits-1u);
            vec4 seed = texelFetch(rootTex,ivec2(i,96),0);
            float h = eye.y+dot(seed.xy-eye.xz,ray.xz)*slope;
            vec4 root = vec4(0.0);
            float d = 0.0;
            float x = 0.0;
            if (moved && abs(ray.y)>planar) {
                // Near the zenith, solve along height rather than azimuth.
                vec2 run = ray.xz/ray.y;
                h = clamp(h,0.0,7.86);
                vec2 lean = vec2(0.0);
                for (int stepId = 0; stepId<4; stepId++) {
                    vec2 gap = rootAt(i,h).xy-eye.xz-run*(h-eye.y);
                    lean = 2.5*(rootAt(i,h+0.2).xy-rootAt(i,h-0.2).xy);
                    vec2 slip = lean-run;
                    h = clamp(h-dot(gap,slip)/max(0.01,dot(slip,slip)),-0.3,8.16);
                }
                if (h<0.0 || h>7.86) { continue; }
                root = rootAt(i,h);
                d = (h-eye.y)/ray.y;
                if (d<0.01 || d>second || root.z<0.0001) { continue; }
                vec2 gap = root.xy-eye.xz-ray.xz*d;
                vec3 lateral = cross(ray,vec3(lean.x,1.0,lean.y));
                x = length(gap);
                if (dot(lateral,lateral)>0.0000001) {
                    x = dot(vec3(gap.x,0.0,gap.y),normalize(lateral));
                }
            } else {
                if (abs(dot(seed.xy-eye.xz,side))>2.531) { continue; }
                if (h< -1.0 || h>10.0) { continue; }
                root = rootAt(i,h);
                if (abs(dot(root.xy-eye.xz,side))>0.931) { continue; }
                for (int k = 0; k<2; k++) {
                    h = eye.y+dot(root.xy-eye.xz,ray.xz)*slope;
                    root = rootAt(i,h);
                }
                if (h<0.0 || h>7.86 || root.z<0.0001) { continue; }
                d = dot(root.xy-eye.xz,ray.xz)/dot(ray.xz,ray.xz);
                if (d<0.01 || d>second) { continue; }
                x = dot(root.xy-eye.xz,side);
            }
            if (abs(x)>0.573) { continue; }
            float aa = clamp(0.791*d*rigFov()/(0.71875*min(resolution.y,1.257*resolution.x)),0.002,0.061);
            if (layer==1) {
                // The mirrored eye projects a wider horizontal footprint.
                float reach = d+station().y/max(0.0001,ray.y);
                float projected = reach*mix(ray.z*ray.z,dot(ray.xz,ray.xz),viewShift)/max(0.001,planar);
                aa = clamp(0.791*projected*(3.24/448.0),0.002,0.19);
            }
            float body = smoothstep(-aa,aa,x+root.z)-smoothstep(-aa,aa,x-root.z);
            float thick = root.z*(0.89+0.11*sin(24.0*h+66.7*root.w));
            float rad = x/max(thick,0.001);
            float u = 3.17*(h+1.77*x*x)+6.11*root.w;
            float s = hashCell(ivec2(vec2(float(i),floor(u))));
            float wing = x*sign(s-0.5);
            float taper = sq(sin(fract(u)*3.1415926));
            float leaf = (0.118+0.367*root.w)*taper*(0.61+0.37*sin(91.7*x+33.7*h+2.74*sin(21.0*x)));
            float fern = smoothstep(0.011,0.081,wing)*(1.0-smoothstep(leaf-aa,leaf+aa,wing));
            fern *= smoothstep(0.0,aa,leaf)*smoothstep(0.21,0.69,foliage+0.7*s-0.43)*smoothstep(2.71,4.41,h)*smoothstep(0.001,0.014,thick);
            float alpha = max(body,fern);
            if (alpha<0.021) { continue; }
            vec3 p = vec3(root.x,h,root.y);
            float lighting = sunlightAt(p);
            float vein = sq(0.5+0.5*cos(61.7*x-2.73*h));
            float rim = smoothstep(0.47,1.07,abs(rad));
            vec3 bark = vec3(0.114,0.049,0.017)*(0.31+0.61*vein);
            vec3 color = mix(bark,vec3(0.113,0.381,0.041)*(0.31+1.171*vein),fern);
            vec3 pigment = color*(0.481+1.31*lighting+0.59*rim)+vec3(0.163,0.169,0.097)*rim*(0.127+lighting)*(0.311+0.84*vein);
            if (d<nearest) {
                rear = vec4(plant,coverage);
                second = nearest;
                coverage = alpha;
                plant = pigment;
                nearest = d;
            } else {
                rear = vec4(pigment,alpha);
                second = d;
            }
        }
    }
    vec3 stops = vec3(base.w,second,nearest);
    vec3 weights = vec3((1.0-coverage)*(1.0-rear.a),(1.0-coverage)*rear.a,coverage);
    vec3 trans = exp(-(0.002+0.0183*mist)*min(vec3(21.71),stops));
    vec3 energy = weights*trans;
    vec3 color = base.rgb*energy.x+rear.rgb*energy.y+plant*energy.z;
    color += vec3(0.013,0.043,0.047)*(1.0-dot(trans,weights));
    color += mistLight(eye,ray,stops,weights,layer);
    return vec4(color,dot(weights,stops));
}
// Reconstruct the opaque background with a bounded cubic kernel. Keep
// depth positive and within the nearest cell during silhouette crossings.
vec4 cubic(float x) {
    float x2 = x*x;
    vec2 tail = -0.53*vec2(x*(1.0-x)*(1.0-x),x2*(1.0-x));
    float center = x+tail.x-2.0*tail.y;
    return vec4(tail.x,1.0-tail.x-center-tail.y,center,tail.y);
}
vec4 caveAt(ivec2 p) {
    ivec2 upper = ivec2(textureSize(caveTex,0))-ivec2(1);
    return texelFetch(caveTex,clamp(p,ivec2(0),upper),0);
}
vec4 rowAt(ivec2 ij, vec4 weights) {
    vec4 a = caveAt(ij+ivec2(-1,0));
    vec4 b = caveAt(ij);
    vec4 c = caveAt(ij+ivec2(1,0));
    vec4 d = caveAt(ij+ivec2(2,0));
    return weights.x*a+weights.y*b+weights.z*c+weights.w*d;
}
vec4 opaqueAt(vec2 uv) {
    vec2 size = vec2(textureSize(caveTex,0));
    vec2 p = clamp(size*uv-vec2(0.5),vec2(0.0),max(vec2(0.0),size-vec2(1.001)));
    ivec2 ij = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 x = cubic(f.x);
    vec4 y = cubic(f.y);
    vec4 a = rowAt(ij+ivec2(0,-1),x);
    vec4 b = rowAt(ij,x);
    vec4 c = rowAt(ij+ivec2(0,1),x);
    vec4 d = rowAt(ij+ivec2(0,2),x);
    vec4 q = a*y.x+b*y.y+c*y.z+d*y.w;
    vec4 s0 = caveAt(ij);
    vec4 s1 = caveAt(ij+ivec2(1,0));
    vec4 s2 = caveAt(ij+ivec2(0,1));
    vec4 s3 = caveAt(ij+ivec2(1));
    vec4 lo = min(min(s0,s1),min(s2,s3));
    vec4 hi = max(max(s0,s1),max(s2,s3));
    vec4 nearColor = mix(mix(s0,s1,f.x),mix(s2,s3,f.x),f.y);
    vec4 center = caveAt(ivec2(floor(p+vec2(0.5))));
    vec4 filtered = clamp(q,lo,hi);
    float edge = smoothstep(0.031,0.571,hi.w-lo.w);
    filtered.w = mix(filtered.w,center.w,edge);
    filtered = vec4(mix(filtered.rgb,nearColor.rgb,0.19*edge),filtered.w);
    return filtered;
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = leaving();
    vec3 eye = station();
    vec3 ray = sight(uv);
    vec4 scene = opaqueAt(uv);
    if (moved && (eye.y<0.0 || scene.w<=0.0)) { return vec4(0.004,0.021,0.024,0.0); }
    // Microscopic mineral grains resolve on the surface, independent
    // of the travel direction, rather than following the screen.
    vec3 p = eye+scene.w*ray;
    float weight = smoothstep(0.051,0.21,p.y)*(1.0-smoothstep(10.0,21.0,scene.w));
    vec2 q = p.xy+vec2(0.431,-0.711)*p.z;
    float pore = noise2(q*33.71);
    float grit = noise2(q*69.17+vec2(0.571*pore));
    float contrast = 0.51*(pore-0.5)+0.37*(grit-0.5);
    scene = vec4(scene.rgb*(1.0+contrast*weight),scene.w);
    return vines(eye,ray,scene,0);
}

void main() { fragColor = draw(v_texCoord); }
