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
uniform float surf;
uniform float foam;
uniform float basalt;
uniform float horizonGlow;
uniform float mist;
uniform float exposure;
uniform sampler2D vaporTex;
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

float rigBlend() {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float shift = 0.2*length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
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
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }

vec2 volumeAt(vec3 p) {
    vec3 q = min(fract(p)*64.0,vec3(63.99991));
    float z = floor(q.z);
    vec2 tile = vec2(z-8.0*floor(z/8.0),floor(z/8.0));
    vec2 coord = q.xy+tile*65.0;
    ivec2 i = ivec2(coord);
    vec2 u = fract(coord);
    vec4 a = mix(texelFetch(vaporTex,i,0),texelFetch(vaporTex,i+ivec2(1,0),0),u.x);
    vec4 b = mix(texelFetch(vaporTex,i+ivec2(0,1),0),texelFetch(vaporTex,i+ivec2(1,1),0),u.x);
    vec4 f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}

// Sheared cellular folds in the lower deck and a faster ragged underlayer.
float deck(vec3 p) {
    vec3 uv = p*vec3(0.076,0.139,0.083)+vec3(0.579,0.413,0.769);
    vec2 base = volumeAt(uv+vec3(0.171,0.0,-0.117)*p.y);
    vec2 scud = volumeAt(uv*3.27+vec3(0.134*base.x,0.0,-0.091*base.x));
    float center = 1.49+0.28*(base.x-0.5);
    float depth = 0.457+0.66*base.x;
    float loft = 1.0-sq((p.y-center)/depth);
    return sat(0.71*loft+2.77*(base.x-0.511)+0.81*(scud.x-0.51)+0.021*base.y);
}

// A storm deck lit from the sea. Advect the density, probe into the sun
// for self-shadow, and accumulate single scattering front to back.
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    // Preserve the original angular grid. Only a free view needs the rear sky.
    if (!rigChanged() && (pixel.x<224.0 || pixel.x>=800.0)) { return vec4(0.0); }
    float az = ((pixel.x-224.0)/576.0-0.5)*3.6;
    float el = pixel.y/208.0;
    // Change from equal heights to finer angles as the eye turns up.
    // Match the slope at the join and end the map on the zenith.
    if (rigChanged() && el>0.7) {
        float bend = rigBlend();
        float u = (208.0-0.5*bend-pixel.y)/(62.4-0.5*bend);
        float delta = bend*u*(1.0-u);
        el = 1.0-0.3*(u-delta)/(1.0-delta);
    }
    vec3 rd = vec3(sin(az)*sqrt(1.0-el*el),el,cos(az)*sqrt(1.0-el*el));
    vec3 sun = normalize(vec3(0.639,0.022,1.0));
    float mu = sat(dot(sun,rd));
    float glow = 0.36+0.94*horizonGlow;
    float slit = exp(-sq((az-0.569)*5.91));
    float rift = fbm(vec2(az*9.1+0.27*sin(t),el*157.0-0.51*cos(t)));
    float fray = fbm(vec2(az*29.1+0.61*sin(t),el*107.0-0.77*cos(t)));
    if (abs(az)>2.81) {
        float wrapAz = az-sign(az)*6.28318530718;
        float blend = 0.5*smoothstep(2.81,3.141592654,abs(az));
        rift = mix(rift,fbm(vec2(wrapAz*9.1+0.27*sin(t),el*157.0-0.51*cos(t))),blend);
        fray = mix(fray,fbm(vec2(wrapAz*29.1+0.61*sin(t),el*107.0-0.77*cos(t))),blend);
    }
    // The azimuth collapses at the zenith. Sample the tangent plane there.
    float pole = smoothstep(0.77,0.98,el)*rigBlend();
    if (pole>0.0) {
        slit *= 1.0-pole;
        rift = mix(rift,fbm(rd.xz*9.1+vec2(0.27*sin(t),-0.51*cos(t))),pole);
        fray = mix(fray,fbm(rd.xz*29.1+vec2(0.61*sin(t),-0.77*cos(t))),pole);
    }
    float rayleigh = 1.0-exp(-5.1*el);
    vec3 sky = mix(vec3(0.292,0.387,0.472),vec3(0.087,0.148,0.259),rayleigh);
    sky += glow*vec3(0.852,0.371,0.021)*slit*exp(-el*9.17);
    sky += glow*vec3(8.51,3.31,0.339)*slit*(0.014+1.91*smoothstep(0.32,0.64,rift))*exp(-sq((el-0.041)*122.0));
    float tau = 1.0;
    vec3 clouds = vec3(0.0);
    float range = 1.68/(0.101+el);
    vec3 origin = vec3(0.61*sin(t),0.0,0.32*cos(t));
    float phase = 0.067/pow(1.4489-1.34*mu,1.5);
    for (int i = 0; i<12; i++) {
        float s = (float(i)+0.5)/12.0;
        float distance = (0.571+1.68*s)/(el+0.061);
        vec3 q = rd*distance+origin;
        q.y += 0.019*distance;
        float rho = deck(q);
        if (rho<=0.0) { continue; }
        float d = 0.68*deck(q+sun*0.27)+0.32*deck(q+sun*0.74);
        float light = exp(-4.21*d-0.73*rho);
        float stepA = 1.0-exp(-rho*range*0.43);
        vec3 ambient = mix(vec3(0.123,0.191,0.263),vec3(0.413,0.588,0.795),sat(0.38+0.77*(q.y-1.21)-0.42*rho));
        vec3 gold = glow*vec3(1.0,0.549,0.216)*(0.019+0.32*phase)*light*(0.183+slit);
        vec3 local = ambient+gold+vec3(0.081,0.122,0.197)*light;
        clouds += tau*stepA*local;
        tau *= 1.0-stepA;
        if (tau<0.01) { break; }
    }
    float cloudMask = smoothstep(0.001,0.029+0.051*slit,el+0.039*(rift-0.5));
    float rim = exp(-sq((el-0.056)*77.0))*slit;
    vec3 storm = (clouds+tau*sky)*(0.563+0.478*fray+0.129*rift);
    return vec4(mix(sky,storm,cloudMask)+vec3(4.11,1.97,0.24)*rim*glow*rift,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
