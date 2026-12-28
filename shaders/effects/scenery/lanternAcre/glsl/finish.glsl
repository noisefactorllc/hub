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
uniform float draft;
uniform float flame;
uniform sampler2D worldTex;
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

float clockPhase() { return 6.28318530718*fract(time); }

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
    float t = clockPhase();
    return vec3(0.774*(travel-0.5),1.282+0.321*(altitude-0.5)+0.066*sin(t),0.882*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0);
    if (eye.y<0.99) { eye.y = 0.55+0.1936/(1.43-eye.y); }
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float portrait = 1.0-smoothstep(0.631,1.466,resolution.x/resolution.y);
    vec2 p = turn((uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.131),0.013*sin(t*2.0));
    if (rigChanged()) { p *= rigFov(); }
    vec2 yz = turn(vec2(p.y,0.961+0.04*portrait),-0.009+0.018*cos(t+0.1)+0.051*portrait);
    vec2 xz = turn(vec2(p.x,yz.y),0.082*(travel-0.5)+0.119*portrait);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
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

// World-aligned sheets, each with its own wind phase and focus distance.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    // Cross-fade to the side and overhead sections at grazing angles.
    // Only the nearest planes in front of the eye can contribute.
    vec3 weights = vec3(0.0,0.0,1.0);
    int sections = 1;
    int count = 7;
    float motion = 0.0;
    if (rigChanged()) {
        float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        motion = smoothstep(0.0,0.64,length(eye-shotEye())+1.9*tilt+abs(rigFov()-1.0));
        float side = 1.0-smoothstep(0.24,0.55,abs(ray.z));
        float up = smoothstep(0.39,0.79,abs(ray.y));
        weights = vec3(side*(1.0-up),side*up,1.0-side);
        if (side>0.0) { sections = 3; }
        count = 8;
    }
    for (int section = 0; section<sections; section++) {
        vec3 o = eye;
        vec3 d = ray;
        float weight = weights.z;
        float seed = 0.0;
        if (section==1) {
            o = eye.zyx;
            d = ray.zyx;
            weight = weights.x;
            seed = 43.7;
        }
        if (section==2) {
            o = eye.xzy;
            d = ray.xzy;
            weight = weights.y;
            seed = 73.1;
        }
        if (weight<=0.0) { continue; }
        float first = 0.0;
        float stride = 1.0;
        if (rigChanged()) {
            stride = flank(d.z);
            first = floor((o.z-1.5)/2.45)+step(0.0,d.z);
        }
        for (int k = 0; k<count; k++) {
            float layer = first+stride*float(k);
            float z = layer*2.45+1.5;
            float dist = (z-o.z)/max(0.05,d.z);
            if (rigChanged()) { dist = (z-o.z)/d.z; }
            if (dist <= 0.25 || dist >= depth) { continue; }
            vec2 p = o.xy+d.xy*dist;
            float span = 0.56+0.04*min(abs(z),16.2);
            float phase = z+seed;
            vec2 flow = (p-(vec2(1.3*sin(t+phase),0.56*cos(t*2.0+phase))))/span+vec2(phase*17.0);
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
            if (rigChanged()) {
                float glancing = 1.0-smoothstep(0.39,0.59,abs(d.z));
                r = max(0.0,r-glancing*sq(dot(delta,d.xy)/rad));
                if (layer>6.0 || layer<0.0) { fade *= motion; }
                fade *= weight*(1.0-motion*smoothstep(16.2,19.59,abs(z-o.z)));
                fade *= 1.0-motion*smoothstep(3.1,8.1,eye.y+ray.y*dist);
            }
            light += (1.0-smoothstep(0.072,0.096,length(delta)))*vec3(3.0,1.02353,0.12941)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
        }
    }
    float band = 1.0-smoothstep(0.029,0.32,abs(ray.y));
    return light*motes*0.201*(0.17+0.83*band);
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*resolution.y/720.0;
        vec3 spill = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0).rgb;
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance += halo*0.023;
    float nearFocus = 1.0-smoothstep(1.1,2.991+focus,sampleColor.a);
    if (nearFocus>0.001) {
        vec3 gather = radiance;
        float count = 1.0;
        for (int j = 0; j<8; j++) {
            float f = float(j);
            vec2 disk = vec2(cos(f*2.39996),sin(f*2.39996))*(0.87+0.22*f)*nearFocus;
            ivec2 ij = clamp(pixel+ivec2(round(disk*resolution.y/720.0)),ivec2(0),hi);
            vec4 tap = texelFetch(worldTex,ij,0);
            float weight = 1.0-smoothstep(0.35,1.0,abs(tap.a-sampleColor.a))*0.871;
            gather += tap.rgb*weight;
            count += weight;
        }
        radiance = mix(radiance,gather/count,0.8*nearFocus);
    }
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

void main() { fragColor = nmCompositeAlpha(draw((floor(v_texCoord*resolution)+vec2(0.5))/resolution)); }
