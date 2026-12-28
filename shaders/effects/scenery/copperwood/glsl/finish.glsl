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
uniform float spread;
uniform float twist;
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
    float phase = 6.28318530718*fract(time);
    return vec3(0.28*sin(phase)+0.69*(travel-0.5),1.07+0.53*altitude,1.11*(approach-0.5));
}
vec3 camera() {
    vec3 origin = authoredEye();
    if (!rigChanged()) { return origin; }
    vec3 pos = rigOrigin(origin,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.2);
    vec3 delta = pos-origin;
    // Pass outside the flared trunk on a left orbit. Forward tracks
    // thread the opening between its long root and the low bough.
    float west = smoothstep(-0.63,0.63,-delta.x-0.53*delta.z+1.24*smoothstep(2.05,3.74,-delta.x));
    float lane = 1.0-smoothstep(0.45,2.35,abs(delta.x));
    float turnIn = smoothstep(0.4,1.5,length(delta.xz));
    float bend = smoothstep(0.25,2.94,pos.z)*(1.0-smoothstep(4.78+1.28*lane,7.45+1.24*lane,pos.z));
    bend *= turnIn*(1.0-smoothstep(4.0,10.0,pos.y));
    pos.x += bend*mix(max(0.0,1.16-0.78*origin.x-0.88*delta.x),-2.71,west);
    pos.z -= 0.84*bend*west;
    float bough = (1.0-smoothstep(0.72,3.74,abs(pos.z-4.1)))*(1.0-smoothstep(0.91,3.01,abs(pos.x-0.74)));
    pos.y -= 0.66*max(0.0,delta.y)*bough*turnIn*(1.0-smoothstep(4.52,7.18,pos.y));

    // Ease up from the moss to the higher banks and exposed roots.
    float bank = 0.61+1.27*smoothstep(0.5,3.1,length(pos.xz));
    float root = 0.47*(1.0-smoothstep(0.8,2.87,length(pos.xz-vec2(-2.77,2.7))));
    float lift = max(0.0,bank+root-pos.y);
    pos.y += lift*lift/(0.16+lift);
    return pos;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.021*sin(phase));
    vec2 yz = turn(vec2(film.y,0.84),-(0.202+0.052*spread));
    vec2 xz = turn(vec2(film.x,yz.y),0.079*sin(phase)-0.011*cos(2.0*phase));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    vec3 ray = rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    // Swing the whole image plane toward the original point of aim
    // as the eye rises and turns. Keep the authored roll and lens.
    vec3 direct = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.2);
    vec3 forward = rigDirection(vec3(0.0,0.0,1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    vec3 aim = direct-camera();
    aim += forward*max(4.2,1.0-dot(aim,forward));
    aim = normalize(aim);
    vec3 axis = cross(forward,aim);
    vec3 swing = cross(axis,ray);
    return ray+swing+cross(axis,swing)/(1.0+dot(forward,aim));
}

// World-aligned sheets, each with its own wind phase and focus distance.
float airMove() {
    if (!rigChanged()) { return 0.0; }
    float shift = length(camera() - authoredEye());
    float turnAng = length(viewMatrix[2].xyz - vec3(0.0, 0.0, 1.0));
    return smoothstep(0.0, 0.45, max(shift, max(turnAng, abs(rigFov() - 1.0))));
}

float airHash3(ivec3 p) {
    return hashCell(ivec2(p.x + p.z * 37, p.y - p.z * 19));
}

vec3 airScatterAuthored(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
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
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.53;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.0024*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(1.86,1.116,0.29906)*(exp(-r)+0.058*exp(-0.14*r))*(1.0-smoothstep(0.092,0.148,length(delta)))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes;
}

vec3 airMoteCell(vec3 cell, vec3 eye, vec3 ray, float maxD, float t, float fovScale) {
    float cellSize = 1.62;
    vec3 acc = vec3(0.0);
    for (int s = 0; s < 2; s++) {
        vec3 key = cell + vec3(float(s) * 13.0, float(s) * 29.0, float(s) * 47.0);
        float id = airHash3(ivec3(key));
        float jx = airHash3(ivec3(key + vec3(3.0, 17.0, 5.0)));
        float jy = airHash3(ivec3(key + vec3(19.0, 7.0, 23.0)));
        float jz = airHash3(ivec3(key + vec3(11.0, 31.0, 13.0)));
        vec3 baseLocal = vec3(0.24) + 0.52 * vec3(jx, jy, jz);
        vec3 drift = vec3(
            0.082 * sin(t + id * 41.0 + float(s) * 2.1),
            0.074 * cos(t * 2.0 + id * 53.0),
            0.082 * sin(t - id * 37.0)
        );
        vec3 pos = (cell + baseLocal + drift) * cellSize;
        float proj = dot(pos - eye, ray);
        if (proj <= 0.28 || proj >= maxD) { continue; }
        vec3 perp = (eye + ray * proj) - pos;
        float dPerp = length(perp);
        if (dPerp > 0.24) { continue; }
        float blur = 0.0024 * abs(proj - 6.0 * focus - 1.2);
        float rad = 0.0036 + 0.0052 * id + blur + proj * 0.00078 * fovScale;
        float r2 = dot(perp, perp) / sq(rad);
        float shine = sq(sq(0.5 + 0.5 * sin(3.0 * t + id * 73.0 + float(s) * 1.9)));
        float heightBand = smoothstep(-0.45, 0.35, pos.y) * (1.0 - smoothstep(12.5, 21.0, pos.y));
        float distBand = smoothstep(0.28, 1.45, proj) * (1.0 - smoothstep(14.5, 22.5, proj)) * smoothstep(0.0, 0.48, maxD - proj);
        float shellClip = 1.0 - smoothstep(0.14, 0.23, dPerp);
        float energy = (exp(-r2) + 0.058 * exp(-0.14 * r2)) * shellClip * heightBand * distBand * shine / (1.0 + blur * 78.0);
        acc += vec3(1.86, 1.116, 0.29906) * energy;
    }
    return acc;
}

// World-space isotropic 3D mote lattice traversed by DDA for 360-degree moved lenses.
vec3 airWorldMotes(vec3 eye, vec3 ray, float depth, float t) {
    float cellSize = 1.62;
    float maxD = min(depth, 23.0);
    if (maxD <= 0.28) { return vec3(0.0); }
    float fovScale = clamp(rigFov(), 0.25, 2.5);
    vec3 startP = (eye + ray * 0.28) / cellSize;
    vec3 cell = floor(startP);
    vec3 stepDir = vec3(
        ray.x >= 0.0 ? 1.0 : -1.0,
        ray.y >= 0.0 ? 1.0 : -1.0,
        ray.z >= 0.0 ? 1.0 : -1.0
    );
    vec3 absRay = max(abs(ray), vec3(0.00001));
    vec3 tDelta = vec3(cellSize) / absRay;
    vec3 nextBound = (cell + max(stepDir, vec3(0.0))) * cellSize;
    vec3 safeDen = vec3(
        abs(ray.x) > 0.00001 ? ray.x : 1.0,
        abs(ray.y) > 0.00001 ? ray.y : 1.0,
        abs(ray.z) > 0.00001 ? ray.z : 1.0
    );
    vec3 tMax = vec3(
        abs(ray.x) > 0.00001 ? (nextBound.x - eye.x) / safeDen.x : 100000.0,
        abs(ray.y) > 0.00001 ? (nextBound.y - eye.y) / safeDen.y : 100000.0,
        abs(ray.z) > 0.00001 ? (nextBound.z - eye.z) / safeDen.z : 100000.0
    );
    vec3 light = vec3(0.0);
    for (int stepIdx = 0; stepIdx < 20; stepIdx++) {
        light += airMoteCell(cell, eye, ray, maxD, t, fovScale);
        float tNext = min(tMax.x, min(tMax.y, tMax.z));
        if (tNext >= maxD) { break; }
        if (tMax.x <= tMax.y && tMax.x <= tMax.z) {
            cell.x += stepDir.x;
            tMax.x += tDelta.x;
        } else if (tMax.y <= tMax.z) {
            cell.y += stepDir.y;
            tMax.y += tDelta.y;
        } else {
            cell.z += stepDir.z;
            tMax.z += tDelta.z;
        }
    }
    return light * motes;
}

// World-aligned sheets at rest; isotropic 3D world-space motes as the lens departs.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    float motion = airMove();
    if (motion <= 0.0) { return airScatterAuthored(eye, ray, depth, t); }
    if (motion >= 1.0) { return airWorldMotes(eye, ray, depth, t); }
    return mix(airScatterAuthored(eye, ray, depth, t), airWorldMotes(eye, ray, depth, t), motion);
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
    radiance += halo*0.041;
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
