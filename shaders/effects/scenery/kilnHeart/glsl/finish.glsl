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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float incline;
uniform float lift;
uniform sampler2D worldTex;
uniform sampler2D steamTex;
uniform sampler2D speckTex;
uniform sampler2D bankTex;
uniform sampler2D landTex;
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

float turnTime() { return fract(time)*6.28318530718; }
float bell(float a) { return exp(-a*a); }
float sideOf(float x) { return 2.0*step(0.0,x)-1.0; }
float reciprocal(float x) { return sideOf(x)/max(0.00000001,abs(x)); }
vec3 inverseRay(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.00000001));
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

vec3 shotEye() {
    return vec3(2.717*(travel-0.5),2.719+0.93*(altitude-0.5),2.19*(approach-0.5));
}
vec3 camera() {
    vec3 origin = shotEye();
    if (!rigChanged()) { return origin; }
    vec3 shift = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.7);
    vec3 span = vec3(2.22,4.13,7.3)-origin;
    if (shift.x<0.0) { span.x = origin.x+2.22; }
    if (shift.y<0.0) { span.y = origin.y-1.45; }
    if (shift.z<0.0) { span.z = origin.z+9.3; }
    vec3 scaled = shift/span;
    return origin+shift/sqrt(vec3(1.0)+scaled*scaled);
}
vec3 sun() { return vec3(-0.213,1.0,0.171); }
vec2 projectSun(vec3 p) {
    return (p.xz-p.y*sun().xz-vec2(0.0,14.31))/12.0;
}
vec3 viewRay(vec2 uv) {
    vec3 eye = shotEye();
    float t = turnTime();
    float aspect = resolution.x/resolution.y;
    float narrow = 1.0-smoothstep(0.69,1.41,aspect);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.191);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.019*sin(t*2.0));
    float pitch = 0.233+0.021*eye.z-0.047*(eye.y-2.719)+0.013*cos(t);
    vec2 yz = turn(vec2(film.y,1.141-0.311*narrow),-pitch);
    vec2 xz = turn(vec2(film.x,yz.y),0.069*eye.x-0.013*sin(t));
    vec3 axis = normalize(vec3(xz.x,yz.x,max(0.001,xz.y)));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec4 ironAt(vec2 p) {
    vec2 q = abs(fract(p/9.0)*2.0-vec2(1.0))*766.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0),texelFetch(landTex,i+ivec2(1,1),0),f.x),f.y);
}
vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.26*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    vec3 outRGB = sqrt(mix(film,colorGain,0.22-0.17*hot));
    outRGB *= vec3(1.031,0.99,0.983);
    return outRGB*(vec3(0.791)+vec3(0.271)*smoothstep(vec3(0.079),vec3(0.571),outRGB));
}

vec4 vaporAt(vec2 uv) {
    vec2 span = vec2(textureSize(steamTex,0));
    vec2 q = clamp(uv*span-vec2(0.5),vec2(0.0),max(vec2(0.0),span-vec2(1.001)));
    ivec2 a = ivec2(q);
    ivec2 b = min(a+ivec2(1),ivec2(span)-ivec2(1));
    vec2 f = fract(q);
    return mix(mix(texelFetch(steamTex,a,0),texelFetch(steamTex,ivec2(b.x,a.y),0),f.x),
               mix(texelFetch(steamTex,ivec2(a.x,b.y),0),texelFetch(steamTex,b,0),f.x),f.y);
}
// World-aligned sheets, each with its own wind phase and focus distance.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    // Continue the same wind field behind the shot. At glancing
    // incidence, crossfade to world X and Y sections of the hall.
    vec3 weights = vec3(0.0,0.0,1.0);
    int count = 7;
    if (rigChanged()) {
        float side = 1.0-smoothstep(0.24,0.55,abs(ray.z));
        float up = smoothstep(0.39,0.79,abs(ray.y));
        weights = vec3(side*(1.0-up),side*up,1.0-side);
        count = 14;
        if (side>0.0) { count = 26; }
    }
    for (int k = 0; k < count; k++) {
        float z = float(k)*2.45+1.5;
        vec3 o = eye;
        vec3 d = ray;
        float strength = weights.z;
        float seed = 0.0;
        if (k>=7) { z = float(6-k)*2.45+1.5; }
        if (k>=14) {
            o = eye.zyx;
            d = ray.zyx;
            z = float(k-14)*2.41-6.01;
            strength = weights.x;
            seed = 61.7;
        }
        if (k>=20) {
            o = eye.xzy;
            d = ray.xzy;
            z = float(k-20)*2.13+0.89;
            strength = weights.y;
            seed = 98.3;
        }
        if (strength<=0.0) { continue; }
        float dist = (z-o.z)/max(0.05,d.z);
        if (rigChanged()) { dist = (z-o.z)/d.z; }
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = o.xy+d.xy*dist;
        float span = 0.56+0.04*abs(z);
        float phase = z+seed;
        vec2 flow = (p-(vec2(1.3*sin(t+phase),0.56*cos(t*2.0+phase))))/span+vec2(phase*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.00161*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        if (rigChanged()) {
            float glancing = 1.0-smoothstep(0.39,0.59,abs(d.z));
            r = max(0.0,r-glancing*sq(dot(delta,d.xy)/rad));
        }
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        float mask = 1.0-smoothstep(0.069,0.096,length(delta));
        light += strength*mask*vec3(3.7,1.131,0.079)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes;
}

vec3 splash(vec3 ray, float depth) {
    ivec2 tile = ivec2(0);
    if (rigChanged()) {
        // The closest feed is just beyond z=6, even at full reach.
        if (camera().z+depth*max(ray.z,0.0)<6.0) { return vec3(0.0); }
        vec2 disk = (ray.xy+vec2(1.0))*vec2(27.0,21.0);
        tile = clamp(ivec2(floor(disk)),ivec2(0),ivec2(53,41));
    } else {
        if (ray.z<=0.00001) { return vec3(0.0); }
        vec2 query = (ray.xy/ray.z+vec2(0.87,0.41))*vec2(31.0,29.0);
        tile = ivec2(floor(query));
        if (tile.x<0 || tile.x>53 || tile.y<0 || tile.y>41 || depth<5.0) { return vec3(0.0); }
    }
    vec3 c = vec3(0.0);
    for (int g = 0; g<24; g++) {
        vec4 words = texelFetch(bankTex,tile+ivec2(54*g,0),0);
        if (dot(words,vec4(1.0))<0.5) { continue; }
        for (int lane = 0; lane<4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j<20; j++) {
                if (bits==0u) { break; }
                int i = 80*g+20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 parcel = texelFetch(speckTex,ivec2(0,i),0);
                float d = dot(parcel.xyz,ray);
                if (d<=0.0 || d>depth+0.017) { continue; }
                vec3 delta = parcel.xyz-ray*d;
                float rad = parcel.w+0.00063*abs(d-2.1-16.1*focus);
                float r = dot(delta,delta)/sq(rad);
                if (r>19.0) { continue; }
                vec4 light = texelFetch(speckTex,ivec2(1,i),0);
                float glow = exp(-1.171*r)+0.031*exp(-0.231*r);
                glow *= smoothstep(0.0,0.11,depth-d)*(1.0-smoothstep(14.0,19.0,r));
                glow *= light.z*sq(parcel.w/rad);
                c += vec3(12.671,5.431*light.w,1.611*sq(light.w))*glow;
            }
        }
    }
    return c*motes;
}
vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec4 smoke = vaporAt(uv);
    vec3 ray = viewRay(uv);
    vec3 eye = camera();
    float plane = (10.31-eye.z)/max(abs(ray.z),0.00001);
    if (ray.z<0.0) { plane = -plane; }
    if (plane>0.0 && sampleColor.w>plane-0.71) {
        vec2 sheet = eye.xy+ray.xy*plane;
        vec4 eddy = ironAt(vec2(0.61*sheet.x,0.471*sheet.y-9.0*fract(time)));
        float heat = bell(0.311*sheet.x)*bell(0.63*(sheet.y-2.931))*smoothstep(1.79,2.21,sheet.y);
        vec2 span = vec2(textureSize(worldTex,0));
        vec2 offset = heat*(0.51+1.41*veil)*(eddy.xy-vec2(0.5))*4.711;
        vec2 coord = clamp(vec2(pixel)+offset*span.y/720.0,vec2(0.0),max(vec2(0.0),span-vec2(1.001)));
        ivec2 a = ivec2(coord);
        ivec2 b = min(ivec2(span)-ivec2(1),a+ivec2(1));
        vec2 f = fract(coord);
        vec3 refracted = mix(mix(texelFetch(worldTex,a,0),texelFetch(worldTex,ivec2(b.x,a.y),0),f.x),
                             mix(texelFetch(worldTex,ivec2(a.x,b.y),0),texelFetch(worldTex,b,0),f.x),f.y).rgb;
        float mask = smoothstep(-0.71,0.11,sampleColor.w-plane);
        sampleColor = vec4(mix(sampleColor.rgb,refracted,mask),sampleColor.w);
    }
    vec3 radiance = sampleColor.rgb*smoke.w+smoke.rgb+scatter(eye,ray,sampleColor.a,6.28318530718*fract(time));
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*resolution.y/720.0;
        vec3 spill = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0).rgb;
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance += halo*0.013+splash(ray,sampleColor.w);
    float grain = (hashCell(ivec2(vec2(pixel)))-0.5)*0.007;
    return vec4(clamp(expose(radiance)+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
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
