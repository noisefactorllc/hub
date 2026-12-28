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
uniform float scan;
uniform float ion;
uniform sampler2D worldTex;
uniform sampler2D glowTex;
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

float fbm4(vec2 q) {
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

float loopTime() { return 6.28318530718*fract(time); }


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
    float t = loopTime();
    return vec3(-0.27+1.713*(travel-0.5),1.113+0.484*(altitude-0.5)+0.051*sin(t),-2.01+1.71*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    // Keep the moving eye clear of the bog and its rising outer ridges.
    float front = max(0.0,eye.z);
    float side = max(0.0,abs(eye.x)-4.77-1.13*front);
    float reach = front+length(vec2(max(0.0,-eye.z-2.9),0.88*side));
    float clearance = 0.71+0.81*smoothstep(0.0,2.1,reach)+6.67*smoothstep(11.0,54.0,reach);
    if (eye.y<clearance+0.1) { eye.y = clearance+0.01/(clearance+0.2-eye.y); }
    return eye;
}

vec3 viewRay(vec2 uv) {
    float portrait = 1.0-smoothstep(0.711,1.493,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.211);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.0063*sin(2.0*loopTime()+0.13));
    vec2 yz = turn(vec2(film.y,1.011-0.061*portrait),-0.191+0.027*(altitude-0.5)-0.039*portrait);
    vec2 xz = turn(vec2(film.x,yz.y),0.072*(travel-0.5)+0.317*portrait);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 expose(vec3 c) {
    vec3 light = max(c, vec3(0.0));
    float peak = max(light.r, max(light.g, light.b));
    float y = dot(light, vec3(0.24, 0.68, 0.08));
    float hot = smoothstep(1.35, 6.2, y);
    vec3 x = mix(light, vec3(y), 0.24 * hot);
    vec3 film = x * (x + vec3(0.038)) / (x * (x + vec3(0.24)) + vec3(0.32));
    vec3 colorGain = light * ((peak + 0.056) / (peak * (peak + 0.27) + 0.28));
    return sqrt(mix(film, colorGain, 0.24 - 0.18 * hot));
}

// Fine world-aligned storm rain streaks catching the lightning flash.
vec3 stormRain(vec3 eye, vec3 ray, float depth, float t) {
    float surge = pow(sat(0.46 + 0.54 * sin(t - 0.45) + 0.24 * sin(3.0 * t + 0.55)), 2.8);
    float flash = (0.35 + 0.65 * ion) * (0.45 + 0.95 * surge);
    vec3 light = vec3(0.0);
    int sections = 1;
    int count = 6;
    float motion = 0.0;
    vec3 weights = vec3(1.0,0.0,0.0);
    if (rigChanged()) {
        float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        motion = smoothstep(0.0,0.73,length(eye-shotEye())+1.9*tilt+abs(rigFov()-1.0));
        float side = 1.0-smoothstep(0.22,0.53,abs(ray.z));
        float endOn = 1.0-smoothstep(0.19,0.43,abs(ray.x-0.43*ray.y));
        weights = vec3(1.0-side,side*(1.0-endOn),side*endOn);
        count = 8;
        if (side>0.0) { sections = 3; }
    }
    // Rain falls along (0.43,1,0). Rotate the sampling planes around
    // this direction at the sides. Viewed down the wind, drops shorten.
    for (int section = 0; section<sections; section++) {
        float weight = weights[section];
        if (weight<=0.0) { continue; }
        vec3 o = eye;
        vec3 d = ray;
        float base = 1.95;
        if (section==1) {
            o = vec3(eye.z,eye.y,eye.x-0.43*eye.y);
            d = vec3(ray.z,ray.y,ray.x-0.43*ray.y);
        }
        if (section==2) {
            o = vec3(eye.x-0.43*eye.y,eye.z,eye.y);
            d = vec3(ray.x-0.43*ray.y,ray.z,ray.y);
            base -= 5.7*fract(time);
        }
        float first = 0.0;
        float stride = 1.0;
        if (rigChanged()) {
            stride = flank(d.z);
            first = floor((o.z-base)/2.85)+step(0.0,d.z);
        }
        for (int k = 0; k<count; k++) {
            float fk = first+stride*float(k);
            float z = fk * 2.85 + base;
            float dist = (z - o.z) * flank(d.z) / max(0.08, abs(d.z));
            if (dist <= 0.40 || dist >= depth) { continue; }
            vec2 p = o.xy + d.xy * dist;
            float span = 0.58 + 0.045 * min(16.2,abs(z));
            vec2 flow = (p - vec2(0.43 * p.y + 0.12 * sin(t + z), -span * fract(time) * 8.0)) / span + vec2(z * 13.0, 0.0);
            if (section==1) {
                flow = (p-vec2(0.12*sin(t+z),-span*fract(time)*8.0))/span+vec2(z*13.0+47.1,0.0);
            }
            if (section==2) {
                float band = fk-2.0*floor(0.5*fk);
                span = 0.71;
                flow = p/span+vec2(17.91*band+0.12*cos(t),1.71*band);
            }
            vec2 cell = floor(flow);
            cell.y -= 8.0*floor(cell.y/8.0);
            float id = hashCell(ivec2(cell));
            vec2 shift = vec2(id, hashCell(ivec2(cell + vec2(5.0, 29.0))));
            vec2 delta = fract(flow) - vec2(0.5) - (shift - vec2(0.5)) * 0.64;
            float blur = 0.00085 * abs(dist - (1.8 + 8.5 * focus));
            float rad = (0.00046 + 0.00055 * id + blur + dist * 0.00044) / span;
            float windowY = 1.0-smoothstep(0.079,0.171,abs(delta.y));
            delta.x *= 0.97;
            if (section==2) { delta.y *= 0.97; }
            else { delta.y *= 0.091; }
            float r = dot(delta, delta) / sq(rad);
            float glint = 0.30 + 0.70 * sq(0.5 + 0.5 * sin(2.0 * t + id * 51.0));
            float fade = smoothstep(0.40, 1.6, dist) * smoothstep(0.0, 0.55, depth - dist);
            if (rigChanged()) {
                fade *= weight*(1.0-smoothstep(19.2,22.79,abs(z-o.z)));
                if (section!=0 || fk<0.0 || fk>5.0) { fade *= motion; }
            }
            light += vec3(0.47, 0.597, 0.591) * flash * (exp(-r) + 0.04 * exp(-0.18 * r)) * fade * glint * windowY / (1.0 + blur * 88.0);
        }
    }
    return light * motes * 0.934;
}

vec3 sampleGlow(vec2 uv) {
    vec2 dims = vec2(textureSize(glowTex, 0));
    vec2 xy = clamp(uv * dims - vec2(0.5), vec2(0.0), dims - vec2(1.001));
    ivec2 i = ivec2(floor(xy));
    vec2 f = fract(xy);
    vec3 c00 = texelFetch(glowTex, i, 0).rgb;
    vec3 c10 = texelFetch(glowTex, i + ivec2(1, 0), 0).rgb;
    vec3 c01 = texelFetch(glowTex, i + ivec2(0, 1), 0).rgb;
    vec3 c11 = texelFetch(glowTex, i + ivec2(1, 1), 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

vec4 draw(vec2 uv) {
    ivec2 dims = ivec2(textureSize(worldTex, 0));
    ivec2 pixel = clamp(ivec2(uv * vec2(dims)), ivec2(0), dims - ivec2(1));
    vec4 scene = texelFetch(worldTex, pixel, 0);
    float t = 6.28318530718 * fract(time);
    vec3 radiance = scene.rgb + sampleGlow(uv) * 0.30;
    radiance += stormRain(camera(), viewRay(uv), scene.a, t);
    radiance *= 1.06;
    float grain = (hashCell(ivec2(vec2(pixel))) - 0.5) * 0.0065;
    return vec4(clamp(expose(radiance) + vec3(grain), vec3(0.0), vec3(1.0)), 1.0);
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
