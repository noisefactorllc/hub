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
uniform float breath;
uniform float curl;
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



float spine(float z) {
    return 0.213*z+0.197*sin(0.493*z)+0.276*smoothstep(4.0,8.0,z)+10.63*smoothstep(11.0,26.0,z);
}
float scaleAt(float z) {
    return 1.0-0.842*smoothstep(11.0,27.0,z);
}
float crest(float z) {
    return 0.251*sin(z*0.631)+0.049*z+1.137*smoothstep(16.0,22.0,z)-1.31*smoothstep(22.0,26.3,z);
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

vec3 authoredEye() {
    return vec3(spine(6.3*approach-0.27)+0.113+0.591*(travel-0.5),1.419+0.699*altitude+crest(6.3*approach-0.27),6.3*approach-0.27);
}

vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 pos = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    // Keep the eye clear of the raised joints when flying low along the
    // path. Outside the spine the camera can descend into the cloud deck.
    float s = scaleAt(pos.z);
    float height = crest(pos.z);
    float track = 1.0-smoothstep(1.61,2.76,abs(pos.x-spine(pos.z))/s);
    track *= smoothstep(-8.1,-6.7,pos.z)*(1.0-smoothstep(23.81,25.2,pos.z));
    float clearance = max(0.0,height+1.03*s-pos.y);
    pos.y += track*clearance*clearance/(0.36*s+clearance);
    return pos;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.013*cos(phase));
    vec2 yz = turn(vec2(film.y,0.749),0.211+0.021*sin(phase));
    vec2 xz = turn(vec2(film.x,yz.y),-(0.029*cos(0.417*(6.3*approach+2.47))+0.417));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}


// World-aligned sheets, each with its own wind phase and focus distance.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    float incidence = abs(ray.z);
    float grazing = 0.0;
    if (rigChanged() && incidence<0.41) {
        if (incidence<=0.00001) { return light; }
        float departure = length(eye-authoredEye())+length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+abs(rigFov()-1.0);
        grazing = smoothstep(0.0,0.21,departure)*(1.0-smoothstep(0.09,0.41,incidence));
    }
    float pixelAngle = rigFov()/(0.749*min(resolution.y,resolution.x*1.24));
    for (int k = 0; k < 7; k++) {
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
        float gain = 1.0;
        if (grazing>0.0) {
            // At a glancing angle a pixel covers a longer interval along
            // the projected ray. Broaden the Gaussian and conserve its flux.
            float along = sq(dot(delta,normalize(ray.xy)));
            float across = max(0.0,dot(delta,delta)-along);
            float footprint = sq(pixelAngle*dist/span)/6.0;
            float shortAxis = sq(rad)+footprint;
            float longAxis = sq(rad)+footprint/sq(incidence);
            r = mix(r,along/longAxis+across/shortAxis,grazing);
            float energy = sq(rad)/sqrt(shortAxis*longAxis);
            // Fade before the footprint spans neighboring random cells.
            gain = mix(1.0,energy*(1.0-smoothstep(0.09,0.29,sqrt(longAxis))),grazing);
        }
        if (r>41.0) { continue; }
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(0.94302,1.73,1.73)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine*gain/(1.0+blur*82.0);
    }
    return light*motes*0.19;
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec2 dims = vec2(textureSize(worldTex,0));
    vec2 q = clamp(uv*dims-vec2(0.5),vec2(0.0),dims-vec2(1.001));
    ivec2 lo = ivec2(q);
    vec2 f = fract(q);
    vec4 ab = texelFetch(worldTex,lo,0);
    vec4 ac = texelFetch(worldTex,lo+ivec2(1,0),0);
    vec4 ad = texelFetch(worldTex,lo+ivec2(0,1),0);
    vec4 ae = texelFetch(worldTex,lo+ivec2(1,1),0);
    vec4 sampleColor = mix(mix(ab,ac,f.x),mix(ad,ae,f.x),f.y);
    sampleColor.a = texelFetch(worldTex,pixel,0).a;
    vec3 radiance = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 5; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.371*float(i*i))*resolution.y/720.0;
        vec3 spill = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0).rgb;
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance += halo*0.0417;
    float peak = max(max(radiance.r,radiance.g),radiance.b);
    float surplus = max(peak-0.89,0.0);
    radiance *= (0.89+surplus/(1.0+surplus*0.831))/max(0.89,peak);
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
