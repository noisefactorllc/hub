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
uniform float surf;
uniform float sunlight;
uniform float chalk;
uniform float turf;
uniform float warmth;
uniform sampler2D weatherTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 48.0;
float wrapMod(float x, float m) { return x-m*floor(x/m); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hash21(ivec2(i)),hash21(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hash21(ivec2(i+vec2(0.0,1.0))),hash21(ivec2(i+vec2(1.0))),f.x),f.y);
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

float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(ivec2(vec2(i.x,y0))),hash21(ivec2(vec2(i.x+1.0,y0))),u.x),
               mix(hash21(ivec2(vec2(i.x,y1))),hash21(ivec2(vec2(i.x+1.0,y1))),u.x),u.y);
}


float alongNoise(vec2 p, float cycles) {
    return mappedNoise(p*(cycles/PERIOD_Z),cycles);
}
float cove(float z) { return wrapMod(z+9.0,PERIOD_Z)-24.0; }
float strata(vec3 p) {
    float z = TAU*(p.z/PERIOD_Z);
    return p.y+0.187*sin(z*2.0+0.241*p.x)+0.016*p.x+0.056*sin(0.91*p.x+3.0*z);
}
float inshore(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 0.17+0.89*sin(3.0*a-1.1)+1.11*sin(2.0*a+0.13)-1.171*bell(0.61*(cove(z)-13.0))-3.971*bell(0.41*(cove(z)+10.5));
}
vec4 weatherAt(vec2 uv) {
    vec2 size = vec2(textureSize(weatherTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(weatherTex,i,0),texelFetch(weatherTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(weatherTex,i+ivec2(0,1),0),texelFetch(weatherTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
// Single-scattering approximation near the sun, grading from the
// cool zenith to the maritime haze reflected in the Channel.
vec3 skyTint(vec3 rd) {
    vec3 sunDir = normalize(vec3(-0.821,0.197,0.59));
    float sunAmt = 0.58 + 0.58 * sat(sunlight);
    float up = sat(rd.y);
    float sunCos = dot(rd, sunDir);
    float sunDot = sat(sunCos);

    float g = 0.68;
    float hg = (1.0 - g * g) / (4.0 * 3.14159265 * pow(max(0.07, 1.0 + g * g - 2.0 * g * sunCos), 1.5));
    float mieGlow = sat(hg * 0.24) * exp(-up * 4.8);

    vec3 zenBlue = vec3(0.026, 0.119, 0.281);
    vec3 midBlue = vec3(0.091, 0.211, 0.359);
    vec3 coolHor = vec3(0.271, 0.317, 0.351);
    vec3 warmHor = vec3(0.57, 0.413, 0.261) * sunAmt;
    float sunSide = sat(pow(max(0.0001, sunDot), 1.35) * 0.88 + 0.16);
    vec3 horCol = mix(coolHor, warmHor, sunSide);

    vec3 sky = mix(horCol, midBlue, smoothstep(0.0, 0.22, up));
    sky = mix(sky, zenBlue, smoothstep(0.18, 0.68, up));
    sky += vec3(0.98, 0.78, 0.46) * (pow(max(0.0001, sunDot), 14.0) * 0.24 + mieGlow * 0.34) * sunAmt;

    return sky;
}
// Integrate extinction along an oblique path through the layer.
// Following the sun into adjacent columns gives each tower a dark base.
vec4 draw(vec2 pixel) {
    float a = (pixel.x/864.0-0.33)*2.43;
    float h = 0.91*pixel.y/256.0;
    vec2 horizontal = vec2(sin(a),cos(a));
    vec3 ray = vec3(horizontal.x*sqrt(1.0-h*h),h,horizontal.y*sqrt(1.0-h*h));
    vec3 clearAir = skyTint(ray);
    if (h<0.013) { return vec4(clearAir,1.0); }
    vec2 dir = horizontal*(1.045*sqrt(1.0-h*h)/(0.127+h));
    vec2 driftUV = vec2(256.0,64.0);
    vec2 size = vec2(512.0,384.0);
    vec4 thin = weatherAt((driftUV+dir*46.0)/size);
    float veil = smoothstep(0.47,0.811,thin.w)*smoothstep(0.39,0.63,thin.x);
    clearAir += vec3(0.057,0.054,0.047)*veil;
    float through = 1.0;
    vec3 cloud = vec3(0.0);
    vec3 key = mix(vec3(0.89,0.831,0.761),vec3(1.739,1.091,0.531),sunlight);
    for (int j = 0; j<18; j++) {
        float level = (float(j)+0.5)/18.0;
        vec2 q = driftUV+36.0*dir*(0.887+0.201*level);
        vec4 w = weatherAt(q/size);
        float cap = sat((w.x-0.623)*4.17);
        float mass = w.x-0.679-0.75*sq(level-0.37-0.27*cap+0.67*(w.y-1.0));
        mass += (w.w-0.47)*0.19*sin(23.1*level+w.z*7.13);
        if (mass<=0.0) { continue; }
        vec4 s = weatherAt((q+vec2(-3.7,-1.1))/size);
        float occlusion = max(0.0,(s.x-0.573)-0.81*sq(level-0.23));
        mass *= 0.587+0.48*smoothstep(0.29,0.631,w.z);
        float alpha = 1.0-exp(-mass*6.171/(h+0.47));
        vec4 upwind = weatherAt((q+vec2(-7.97,-2.67))/size);
        vec4 outer = weatherAt((q+vec2(-15.1,-4.31))/size);
        float castDepth = max(0.0,upwind.x-0.593-sq(level-0.181));
        castDepth += 0.74*max(0.0,outer.x-0.597-sq(level+0.13));
        float solar = exp(-14.9*occlusion-1.81*mass-9.17*castDepth);
        vec3 light = vec3(0.083,0.107,0.173)*(0.91+level)+key*solar*(0.63+0.731*level)
            +vec3(0.309,0.187,0.081)*smoothstep(0.019,0.139,mass)*(1.0-occlusion);
        cloud += through*alpha*light;
        through *= 1.0-alpha;
    }
    return vec4(mix(clearAir,cloud+through*clearAir,smoothstep(0.013,0.189,h)),1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
