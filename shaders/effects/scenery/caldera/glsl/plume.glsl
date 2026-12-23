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
uniform float eruption;
uniform float wind;
uniform float charge;
uniform float river;
uniform float shimmer;
uniform float embers;
uniform sampler2D lightTex;
uniform sampler2D rimTex;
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
float lensRatio;
vec3 rimOrigin;
float sweep;
vec3 observer;

float openArc() {
    if (!moved) { return 0.0; }
    float moveBy = length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(lensRatio-1.0));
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

float fbm(vec2 p) {
    vec2 q = p;
    float a = 0.52;
    float h = 0.0;
    for (int i = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2(3.75);
        a *= 0.5;
    }
    return h;
}

float sat(float a) {
    return clamp(a,0.0,1.0);
}

float sq(float x) {
    return x*x;
}

vec2 unit(float a) {
    return vec2(cos(a),sin(a));
}

float ink(float d, float aa) {
    return 1.0-smoothstep(-aa,aa,d);
}

float glow(float r, float s) {
    return 1.0/(1.0+sq(r/s));
}

float scaleView() {
    return max(1.0/resolution.y,1.12/resolution.x);
}

vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
}

vec2 summit(vec2 pixel) {
    float lens = 1.0;
    if (moved) { lens = lensRatio; }
    return view(pixel)*lens/(0.85+0.34*approach)+vec2(0.279*(travel-0.5),0.091*(altitude-0.5)+0.076);
}
float blast(float t) {
    return 0.31+0.39*eruption+0.45*sq(sq(0.5+0.5*cos(3.0*t-0.24)));
}

vec3 rimEye() {
    float phase = 6.28318530718*fract(time);
    return vec3(0.178*(travel-0.5)+0.026*sin(phase),0.244+0.057*(altitude-0.5),0.147*(approach-0.5));
}
vec3 station() {
    if (!moved) { return rimOrigin; }
    return rigOrigin(rimOrigin,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.0);
}
// One depth coordinate serves both the vent plane and the full panorama.
float depthAxis(vec3 d,float turn) {
    return mix(max(0.0001,d.z),max(0.00001,length(d.xz)),turn);
}
float distanceScale(vec3 eye) {
    return 1.0+max(0.0,eye.y-0.4)*2.5;
}
vec3 horizonGrid(float turn) {
    vec3 baseEye = rimOrigin;
    float k = mix(1.0/(1.0-baseEye.z),0.001,turn);
    float spread = mix(1.0,3.14159265359/atan(703.5*k/493.0,1.0),turn);
    return vec3(baseEye.x*(1.0-turn),k,spread);
}
vec2 radialRay(float x,float turn) {
    vec3 chart = horizonGrid(turn);
    float phi = atan((x-chart.x)*chart.y,1.0)*chart.z;
    return vec2(sin(phi),cos(phi));
}

vec3 ventRay(vec2 film) {
    vec3 local = normalize(vec3(film,1.0)-rimOrigin);
    if (!moved) { return local; }
    return rigDirection(local,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}


// Track the vent in the moving view, keeping the blast upright at the rim.
vec3 ventPlane(vec3 eye,vec3 d,vec2 p,float turn) {
    if (turn==0.0) { return vec3(p,1.0); }
    vec3 delta = vec3(0.0,0.0,1.0)-eye;
    float pitch = smoothstep(0.56,0.96,abs(delta.y)/max(0.0001,length(delta)));
    vec3 normal = normalize(mix(vec3(0.0,0.0,1.0),delta*vec3(1.0,pitch,1.0),turn)+vec3(0.000001,0.0,0.0));
    float face = dot(normal,d);
    float range = dot(delta,normal)/max(0.0001,face);
    if (face<0.0001 || range<0.0 || range>500.0) { return vec3(2.0,2.0,0.0); }
    vec3 east = normalize(vec3(normal.z,0.0,-normal.x)+vec3(0.00001,0.0,0.0));
    vec3 offset = d*range-delta;
    return vec3(dot(offset,east),dot(offset,cross(normal,east)),range);
}
float rockRange(float hit,vec3 d,float turn) {
    if (hit>2.2*(1.0+max(0.0,observer.y-0.4)*2.5)) { return 600.0; }
    return (hit-rimOrigin.z)/depthAxis(d,turn);
}
vec4 ashLayer(vec2 f,int layer) {
    ivec2 i = ivec2(f)+ivec2(layer%8,layer/8)*128;
    vec2 w = fract(f);
    vec4 a = mix(texelFetch(lightTex,i,0),texelFetch(lightTex,i+ivec2(1,0),0),w.x);
    vec4 b = mix(texelFetch(lightTex,i+ivec2(0,1),0),texelFetch(lightTex,i+ivec2(1),0),w.x);
    return mix(a,b,w.y);
}
// Clip against the sheared volume. Samples are equally spaced along the
// most rapidly changing atlas axis, with a continuous optical path length.
vec4 plumeRay(vec3 eye,vec3 d,vec2 bend,float shear,float limit,float turn) {
    vec3 origin = vec3(eye.x+bend.x-shear*(eye.y+bend.y),eye.y+bend.y,eye.z);
    vec3 v = vec3(d.x-shear*d.y,d.y,d.z);
    vec3 inv = (2.0*step(vec3(0.0),v)-vec3(1.0))/max(abs(v),vec3(0.000001));
    vec3 a = (vec3(-0.509,-0.067,0.68008)-origin)*inv;
    vec3 b = (vec3(0.509,0.937,1.31992)-origin)*inv;
    vec3 lo = min(a,b);
    vec3 hi = max(a,b);
    float begin = max(0.0,max(max(lo.x,lo.y),lo.z));
    float endT = min(limit,min(min(hi.x,hi.y),hi.z));
    vec3 sum = vec3(0.0);
    float trans = 1.0;
    if (endT<=begin) { return vec4(sum,trans); }
    float steps = max(abs(v.z)/0.01333,max(abs(v.x)/0.016,abs(v.y)/0.01581));
    float dt = 1.0/steps;
    float power = mix(1.0,dt/0.01333,turn);
    for (int i = 0; i<65; i++) {
        float t = begin+(float(i)+0.5)*dt;
        if (t>endT+0.5*dt || trans<0.008) { break; }
        vec3 pt = origin+v*t;
        float slot = clamp((pt.z-0.686745)/0.01333,0.0,47.0);
        int layer = int(slot);
        vec2 xy = clamp((pt.xy+vec2(0.512,0.071))*vec2(125.0,126.48221344)-vec2(0.5),vec2(0.0),vec2(126.999));
        vec4 cloud = ashLayer(xy,layer);
        if (fract(slot)>0.0001) { cloud = mix(cloud,ashLayer(xy,min(layer+1,47)),fract(slot)); }
        if (cloud.a<0.00001) { continue; }
        float opacity = (1.0-pow(max(0.0,1.0-cloud.a),power))*sat(0.5+(endT-t)/dt);
        sum += cloud.rgb*(trans*opacity/cloud.a);
        trans *= 1.0-opacity;
    }
    return vec4(sum,trans);
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    lensRatio = rigFov();
    rimOrigin = rimEye();
    sweep = openArc();
    observer = station();
    vec2 p = summit(uv*resolution);
    float t = 6.2831853*fract(time);
    float power = blast(t);
    vec3 eye = rimOrigin;
    vec3 slope = (vec3(p,1.0)-eye)/(1.0-eye.z);
    float through = 1.0;
    vec3 c = vec3(0.0);
    float shear = 0.469*(wind-0.43)-0.161;
    vec2 bend = 0.00591*(vec2(fbm(131.0*p+unit(t)),fbm(76.0*p+unit(3.0*t)))-vec2(0.5));
    ivec2 size = ivec2(textureSize(rimTex,0));
    float clipZ = texelFetch(rimTex,clamp(ivec2(uv*vec2(size)),ivec2(0),size-ivec2(1)),0).a;
    float turn = sweep;
    if (moved && turn>0.0) {
        vec3 ray = ventRay(p);
        vec3 origin = observer;
        float stop = rockRange(clipZ,ray,turn);
        vec3 projected = ventPlane(origin,ray,p,turn);
        vec4 ash = plumeRay(origin,ray,bend,shear,stop,turn);
        c = ash.rgb;
        through = ash.w;
        p = projected.xy;
        clipZ = 1.0+stop-projected.z;
        if (projected.z<=0.0) { clipZ = 0.0; }
    } else if (p.y> -0.223 && abs(p.x)<1.124) {
        for (int i = 0; i<48; i++) {
            float z = 0.686745+float(i)*0.01333;
            if (z>clipZ+0.006665) { break; }
            vec2 pt = eye.xy+slope.xy*(z-eye.z)+bend;
            vec2 uvw = vec2((pt.x-shear*pt.y)/1.024+0.5,(pt.y+0.071)/1.012);
            if (uvw.x<=0.0041 || uvw.y<=0.0041 || uvw.x>=0.9959 || uvw.y>=0.9959) { continue; }
            vec2 f = uvw*128.0-vec2(0.5);
            ivec2 lo = ivec2(f)+ivec2(i%8,i/8)*128;
            vec2 fr = fract(f);
            vec4 a = mix(texelFetch(lightTex,lo,0),texelFetch(lightTex,lo+ivec2(1,0),0),fr.x);
            vec4 b = mix(texelFetch(lightTex,lo+ivec2(0,1),0),texelFetch(lightTex,lo+ivec2(1),0),fr.x);
            vec4 cloud = mix(a,b,fr.y)*sat(0.5+(clipZ-z)/0.01333);
            c += through*cloud.rgb;
            through *= 1.0-cloud.w;
            if (through<0.008) { break; }
        }
    }
    if (through<0.99) {
        vec2 q = p*vec2(31.7,41.1)+vec2(0.71*sin(p.y*16.1-2.0*t),0.661*cos(t+21.3*p.x));
        float a = fbm(q);
        float b = fbm(q+vec2(0.163,-0.21));
        float ridge = sat(0.411+3.17*(a-b));
        float lit = sat((c.x-c.z)*1.27);
        c *= (0.801+0.42*ridge)*(0.851+0.37*a);
        c += vec3(0.491,0.059,0.012)*lit*sq(1.0-ridge);
    }
    float y = max(0.0,p.y);
    float roll = 0.5+0.5*sin(t*5.0+4.0*wind);
    float discharge = 0.5+0.5*cos(5.0*t+1.27*sin(3.0*t)+0.26);
    float flash = sq(sq(sq(sq(discharge))))*charge;
    float flicker = 0.37+0.63*sq(sq(0.5+0.5*sin(41.0*t)));
    float surge = flash*flicker;
    c += vec3(0.913,0.066,0.017)*power*smoothstep(0.86,0.99,clipZ)*glow(length(p*vec2(1.0,0.869)),0.063);
    // A fork propagates through the charged plume.
    if (p.y>0.024 && p.y<0.612 && flash>0.001) {
        float bend = 0.39*sin(2.0*t+0.71);
        float path = 0.051+shear*y+bend*(0.39-y);
        float strike = floor((5.0*t+1.27*sin(3.0*t)+3.40159)*0.15915494);
        float r = 7.03+5.0*fract(strike*0.2);
        float jitter = fbm(vec2(11.6*y,r))-0.478;
        float split = fbm(vec2(51.0*y,2.1*r))-0.49;
        float x = path+0.221*jitter+0.046*split;
        float d = abs(p.x-x);
        float leader = glow(d,0.0016)+0.28*glow(d,0.009);
        for (int j = 0; j<5; j++) {
            float id = float(j);
            float dir = cos(3.14159265*id);
            float drop = 0.487-0.061*id-y;
            float tip = 0.147+0.094*sin(id*12.0+1.82);
            float crawl = noise2(vec2(48.0*drop,19.0*id+r))-0.51;
            float crooked = 0.031*crawl+0.021*sin(drop*76.0+id*2.49)+0.063*split;
            float spread = drop*(0.37+0.51*roll+0.18*id+1.03*sin(id*9.0+roll));
            spread += crooked*smoothstep(0.0,0.041,drop)+2.1*drop*drop;
            float branch = abs(p.x-x+dir*spread);
            float envelope = smoothstep(-0.003,0.006,drop)*(1.0-smoothstep(0.066,0.125+tip,drop));
            leader += envelope*((0.73-0.089*id)*glow(branch,0.00221)+0.07*glow(branch,0.011));
        }
        float energy = surge*smoothstep(0.033,0.167,y)*ink(y-0.495,0.103);
        if (moved) { energy *= mix(1.0,smoothstep(0.83,0.99,clipZ),turn); }
        c += vec3(0.967,0.873,1.39)*energy*(2.89*leader+0.19*glow(d,0.058));
    }
    return vec4(c,through);
}

void main() { fragColor = draw(v_texCoord); }
