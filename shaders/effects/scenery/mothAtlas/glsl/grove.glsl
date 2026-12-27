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
uniform float flight;
uniform float wingbeat;
uniform float silkTint;
uniform float lanterns;
uniform float mist;
uniform float ripples;
uniform float motes;
uniform float focus;
uniform sampler2D vaporTex;
in vec2 v_texCoord;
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

float polarity(float x) { return 2.0*step(0.0,x)-1.0; }

float phase() { return 6.28318530718*fract(time); }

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

float mothView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.27,max(0.058*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float a = phase();
    return vec3(0.179*(travel-0.5)+0.041*sin(2.0*a),0.304+0.091*(altitude-0.5)+0.018*sin(a*3.0),0.413*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    vec3 rawEye = eye;
    if (abs(eye.x)>1.27) {
        float beyond = abs(eye.x)-1.27;
        eye.x = sign(eye.x)*(1.27+2.73*beyond/(2.73+beyond));
    }
    if (eye.z< -2.0) { eye.z = -2.0-3.0*(-eye.z-2.0)/(1.0-eye.z); }
    if (eye.z>6.0) { eye.z = 6.0+4.0*(eye.z-6.0)/(eye.z-2.0); }
    if (eye.y>3.61) { eye.y = 3.61+2.39*(eye.y-3.61)/(eye.y-1.22); }
    float distanceZ = max(eye.z,-eye.z-1.3125);
    float line = abs(eye.x)+0.409*smoothstep(1.21,5.97,distanceZ);
    float crown = smoothstep(0.39,1.19,line)*smoothstep(0.21,1.19,distanceZ);
    float slope = 0.481*max(0.0,line-0.359)+0.477*max(0.0,line-1.27);
    float floorY = 0.161+slope+0.711*crown+0.79*smoothstep(1.73,3.87,line)*smoothstep(2.01,6.19,distanceZ);
    float t = phase();
    float frame = smoothstep(0.59,1.56,resolution.x/resolution.y);
    float mothZ = 2.119+0.111*sin(t)+0.081*cos(2.0*t);
    float mothX = (-0.377+0.791*(flight-0.51))*(0.21+0.79*frame);
    float mothY = 0.251-0.231*approach+(0.391+0.063*frame)*mothZ+0.047*sin(2.0*t+0.011)+0.021*cos(t*7.0)+0.11*sin(t);
    float clearance = length(eye.xz-vec2(mothX,mothZ));
    floorY = max(floorY,(mothY+0.247)*(1.0-smoothstep(0.189,0.519,clearance)));
    if (eye.y<floorY+0.07) { eye.y = floorY+0.0049/(floorY+0.14-eye.y); }
    return mix(rawEye,eye,mothView());
}
vec3 viewRay(vec2 uv) {
    float t = phase();
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.33);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.014*sin(t));
    vec2 yz = turn(vec2(p.y,1.011),-0.231+0.023*(altitude-0.5));
    vec2 xz = turn(vec2(p.x,yz.y),0.051*(travel-0.5)-0.017*sin(t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float fourth(float a) { return sq(sq(a)); }
float repeatAt(float v) { return abs(fract(v+0.5)-0.5); }
vec4 orb(vec3 eye, vec3 rd, vec3 p, vec3 rad) {
    vec3 o = (eye-p)/rad;
    vec3 r = rd/rad;
    float a = dot(r,r);
    float b = -dot(o,r)/a;
    vec3 u = o+b*r;
    float disc = 1.0-dot(u,u);
    if (b < 0.0 || disc <= 0.0) { return vec4(0.0,0.0,0.0,120.0); }
    float h = sqrt(disc/a);
    return vec4(normalize((u-r*h)/rad),b-h);
}
vec3 nearest(vec3 eye, vec3 rd, vec3 root, vec3 tip) {
    vec3 axis = tip-root;
    vec3 side = axis-rd*dot(rd,axis);
    float u = sat(dot(eye-root,side)/max(0.00000001,dot(side,side)));
    vec3 t = mix(root,tip,u)-eye;
    float d = dot(t,rd);
    return vec3(length(t-d*rd),u,d);
}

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
vec3 mothMoonBasis(vec3 dir, vec3 moonDir) {
    vec3 mRight = normalize(cross(vec3(0.0, 1.0, 0.0), moonDir));
    vec3 mUp = cross(moonDir, mRight);
    return vec3(dot(dir, mRight), dot(dir, mUp), dot(dir, moonDir));
}

vec3 moonlight(vec3 rd, float t) {
    vec2 u = rd.xy / max(0.031, rd.z);
    vec2 q = u - vec2(0.231, 0.704);
    float r = length(q);
    vec3 orig = mix(vec3(0.014, 0.094, 0.139), vec3(0.089, 0.51, 0.63), exp(-4.11 * r));
    float veil = fbm(u * vec2(4.27, 7.61) + vec2(sin(t), cos(t)) * 0.17);
    orig *= 0.61 + 0.76 * veil;
    orig += vec3(0.817, 1.916, 2.461) * (1.0 - smoothstep(0.041, 0.0435, r)) * (0.131 + 1.27 * sq(fbm(q * 109.0)));

    float viewW = sat(mothView());
    if (viewW <= 0.0) { return orig; }

    vec3 dir = normalize(rd);
    vec3 moonDir = normalize(vec3(0.231, 0.704, 1.0));
    vec3 mCoord = mothMoonBasis(dir, moonDir);
    float moonDot = mCoord.z;
    float ang = acos(clamp(moonDot, -1.0, 1.0));
    float el = max(dir.y, 0.0);

    vec3 deepSky = mix(vec3(0.014, 0.094, 0.139), vec3(0.005, 0.038, 0.068), smoothstep(0.08, 0.88, el));
    vec3 c = mix(deepSky, vec3(0.089, 0.51, 0.63), exp(-3.45 * ang));

    // Pinch-free curved planetary cloud veil (isotropic across zenith, seamless across 180 deg).
    float tCloud = sqrt(196.0 * el * el + 29.0) - 14.0 * el;
    vec2 shellUV = dir.xz * tCloud;
    vec2 drift = vec2(0.075 * sin(t), 0.055 * cos(t));
    float cloudA = fbm(turn(shellUV, 0.31) * vec2(0.68, 1.24) + drift);
    float cloudB = fbm(shellUV * 1.48 - drift * 0.75 + vec2(0.36 * cloudA));
    float veil360 = 0.64 * cloudA + 0.36 * cloudB;
    c *= 0.59 + 0.78 * veil360;
    c += vec3(0.042, 0.205, 0.255) * exp(-2.35 * ang) * smoothstep(0.42, 0.78, cloudB);

    // Subtle crisp stars peeking through thin overhead cloud breaks.
    vec2 sGrid = shellUV * 46.0;
    vec2 sCell = floor(sGrid);
    vec2 sFrac = fract(sGrid) - vec2(0.5);
    float sHash = hashCell(ivec2(sCell));
    vec2 sOff = (vec2(hashCell(ivec2(sCell + vec2(17.0, 3.0))), hashCell(ivec2(sCell + vec2(5.0, 29.0)))) - vec2(0.5)) * 0.36;
    float star = smoothstep(0.955, 0.999, sHash) * exp(-42.0 * dot(sFrac - sOff, sFrac - sOff));
    float clearSky = smoothstep(0.16, 0.52, el) * (1.0 - smoothstep(0.44, 0.74, veil360)) * smoothstep(0.16, 0.44, ang);
    c += vec3(0.32, 0.68, 0.78) * star * clearSky;

    // Circular full moon disk with lunar maria detail in 3D moon tangent plane.
    if (moonDot > 0.80) {
        vec2 mq = mCoord.xy / max(0.01, moonDot);
        float mr = length(mq);
        float disk = (1.0 - smoothstep(0.0325, 0.0348, mr)) * smoothstep(0.80, 0.95, moonDot);
        c += vec3(0.817, 1.916, 2.461) * disk * (0.131 + 1.27 * sq(fbm(mq * 135.0)));
    }

    return mix(orig, c, viewW);
}

// Integrate moonlight through suspended moisture. Overhead gaps in
// the crown project diagonal shafts through the opening over the brook.
vec3 scattering(vec3 eye, vec3 rd, float depth, float t) {
    float farD = min(21.0, depth);
    vec3 axis = normalize(vec3(0.417, 0.811, 0.31));
    vec3 wind = vec3(0.093 * sin(t), 0.043 * cos(t), 0.061 * cos(2.0 * t));
    float viewW = sat(mothView());
    float total = 0.0;
    float beam = 0.0;
    for (int i = 0; i < 11; i++) {
        float z = 1.29 + 1.61 * float(i);
        if (z > farD) { break; }
        vec3 p = eye + rd * (z + 0.59 * sat((farD - z) / 1.61));
        vec2 gap = p.xz - p.y * axis.xz / axis.y;
        vec2 n = volumeAt(p * vec3(0.081, 0.119, 0.079) + wind);
        float vapor = sat(0.37 + 1.27 * (n.x - 0.39) + 0.019 * n.y);
        float shafts = noise2(gap * vec2(1.941, 0.437) + 0.41 * wind.xz);
        float spill = smoothstep(0.51, 0.81, shafts + 0.207 * (noise2(gap * vec2(7.97, 1.171)) - 0.5));
        float center = exp(-0.169 * sq(p.x - 0.57) - 0.077 * sq(p.z - 7.29));
        if (viewW > 0.0) {
            float rearBeam = 0.54 * exp(-0.14 * sq(p.x + 0.32) - 0.062 * sq(p.z + 5.6));
            center += rearBeam * viewW;
        }
        float width = smoothstep(0.0, 1.61, farD - z);
        total += width * vapor * (0.311 + 0.67 * exp(-abs(p.y) * 1.17));
        beam += center * width * vapor * spill;
    }
    return (vec3(0.002, 0.0097, 0.011) * total + vec3(0.057, 0.159, 0.137) * beam) * (0.31 + mist);
}

vec4 shadeTrunk(vec3 eye, vec3 rd, vec3 root, vec3 end, vec3 a, vec3 middle, vec3 b,
                float top, float id, float side, float k, float t, float vapor, float streak, vec4 prior) {
    vec3 stem = nearest(eye, rd, root, end);
    float radius = (0.169 + 0.271 * id + 0.27 * exp(-1.31 * stem.y * top));
    float knot = 0.079 * sin(18.0 * stem.y + 91.7 * id) + 0.097 * cos(11.13 * stem.y + 11.91 * k) + 0.143 * noise2(vec2(6.1 * stem.y, k));
    radius += knot;
    float gap = stem.x - radius;
    vec3 center = mix(root, end, stem.y);
    float at = stem.z;
    float amount = 1.0;

    vec3 first = nearest(eye, rd, a, middle);
    vec3 second = nearest(eye, rd, middle, b);
    vec3 fork = first;
    vec3 branch = mix(a, middle, first.y);
    fork.y *= 0.53;
    if (second.x < first.x) {
        fork = second;
        branch = mix(middle, b, second.y);
        fork.y = 0.53 + 0.47 * second.y;
    }
    float arm = (0.099 + 0.075 * id) * (1.0 - 0.83 * fork.y);
    if (fork.x - arm < gap) {
        center = branch;
        gap = fork.x - arm;
        radius = arm;
        at = fork.z;
        amount = 0.341;
    }
    if (at <= 0.14 || gap > 0.919 || at - (radius + 0.92) >= prior.a) { return prior; }

    vec3 p = eye + rd * at;
    vec2 q = vec2(p.x + p.z * 0.413, p.y);
    float moss = noise2(q * vec2(5.37, 3.817));
    float tuft = noise2(q * vec2(21.7, 14.31));
    float cover = (0.119 + 0.141 * (1.0 - amount)) * tuft * (0.29 + 1.19 * sq(moss));
    float tendril = noise2(vec2(q.x * 33.7 + 1.179 * sin(q.y * 3.71 + side + t), q.y * 0.67));
    cover += (1.0 - amount) * smoothstep(0.0, 0.139, center.y - p.y) * 0.931 * fourth(tendril);
    cover += 0.093 * noise2(q * vec2(2.71, 5.413)) * amount;
    if (gap > cover) { return prior; }

    float edge = gap - cover;
    float d = at - sqrt(max(0.0, -edge * (2.0 * (radius + cover) + edge)));
    if (d <= 0.12 || d >= prior.a) { return prior; }

    vec3 n = normalize(eye + d * rd - center + vec3(0.001));
    float key = sat(dot(n, normalize(vec3(-side * 0.65 + 0.23, 0.70, 0.92))) + 0.15);
    float grit = fbm(q * vec2(19.7, 2.471));
    vec3 foliage = mix(vec3(0.004, 0.009, 0.007), vec3(0.211, 0.287, 0.036), sq(moss));
    float fissure = noise2(q * vec2(53.11, 4.151) + vec2(1.841 * grit));
    foliage *= (0.131 + 0.981 * sq(tuft) + 0.721 * grit) * (0.51 + 1.137 * fissure) * (0.191 + 2.19 * sq(key));
    foliage += vec3(0.319, 0.659, 0.311) * exp(33.0 * edge) * sq(tuft) * (0.181 + key);
    float leaves = noise2(q * 17.1 + vec2(0.37 * grit));
    foliage += vec3(0.457, 0.617, 0.193) * sq(tuft) * pow(sat(leaves), 4.0) * (0.27 + key);

    vec2 bark = vec2(q.x + 0.067 * grit + 0.033 * sin(4.1 * q.y + id), q.y);
    float seam = noise2(bark * vec2(17.71, 1.73));
    float lift = noise2(bark * vec2(73.19, 16.33) + vec2(1.37 * seam));
    float split = smoothstep(0.041, 0.29, abs(seam - 0.48) + 0.11 * (lift - 0.5));
    float raised = sq(smoothstep(0.17, 0.63, lift + 0.21 * tuft));
    vec3 rind = vec3(0.063, 0.049, 0.019) * raised * (0.27 + 1.37 * key);
    foliage = mix(rind, foliage, 0.27 + 0.73 * smoothstep(0.21, 0.47, moss + 0.18 * lift));
    foliage *= (0.27 + 1.19 * split) * (0.37 + 1.17 * lift);
    foliage += vec3(0.27, 0.319, 0.071) * smoothstep(0.51, 0.97, moss + 0.19 * key) * sq(lift) * split;

    float haze = 1.0 - exp(-0.069 * max(0.0, d - 1.41));
    vec3 fog = vec3(0.031, 0.123, 0.127) * (0.39 + 0.73 * vapor + 0.71 * streak);
    return vec4(mix(foliage, fog, haze), d);
}

vec4 origCanopy(vec3 eye, vec3 rd, float t) {
    vec3 color = moonlight(rd, t);
    vec2 plane = rd.xy / max(0.051, rd.z);
    float depth = 91.0;
    vec2 delta = plane - vec2(0.231, 0.704);
    float angle = atan(delta.y, delta.x);
    float shaft = noise2(vec2(17.1 * angle, 2.73 + 0.271 * sin(t)));
    float vapor = fbm(plane * vec2(7.13, 9.76) + vec2(0.179 * sin(t), 0.131 * cos(t)));
    float streak = exp(-2.07 * length(delta)) * smoothstep(-0.1, 0.44, -delta.x - 0.41 * delta.y);
    for (int j = 0; j < 11; j++) {
        float k = float(j);
        float z = 2.771 + 1.41 * k + 0.091 * k * k;
        float side = polarity(eye.x + rd.x * z / max(0.001, rd.z));
        float id = hashCell(ivec2(vec2(k, 11.0 * side)));
        float span = 1.986 + 0.19 * k + 0.79 * id;
        float yaw = -0.039 + 0.141 * sin(k * 2.73);
        float top = 2.91 + 1.11 * k;
        if (side > 0.0) { span += smoothstep(0.71, 3.0, k) * 0.619; }
        if (side > 0.0) {
            float toLight = 0.231 * z - yaw * (0.704 * z + 0.981);
            float gap = 0.754 + 0.077 * z;
            if (span > toLight - 0.411) { span = max(span, toLight + gap); }
            else { span = min(span, toLight - gap); }
        }
        vec3 root = vec3(side * span, -0.71, z);
        float crown = max(top + 2.91, 1.419 * z + 2.0);
        vec3 end = root + vec3(side * crown * yaw, crown, 0.471 * cos(2.1 * k));
        vec3 stem = nearest(eye, rd, root, end);
        float radius = (0.169 + 0.271 * id + 0.27 * exp(-1.31 * stem.y * top));
        float knot = 0.079 * sin(18.0 * stem.y + 91.7 * id) + 0.097 * cos(11.13 * stem.y + 11.91 * k) + 0.143 * noise2(vec2(6.1 * stem.y, k));
        radius += knot;
        float gap = stem.x - radius;
        vec3 center = mix(root, end, stem.y);
        float at = stem.z;
        float amount = 1.0;
        vec3 a = mix(root, end, (top + 2.91) / crown * (0.241 + 0.143 * id + 0.139 * cos(k * 2.147 + side)));
        vec3 b = a + vec3(-side * span * (0.296 + 0.571 * id), -0.411 + id * 1.793 + 0.731 * sin(k + side * 1.81), 0.619 + id);
        b.x = side * max(0.197, side * b.x);
        if (side > 0.0) { b.y -= 0.89; b.x += 0.191; }
        vec3 middle = mix(a, b, 0.53) + vec3(0.0, 0.461 + 0.341 * sin(4.1 * k + side), 0.227);
        vec3 first = nearest(eye, rd, a, middle);
        vec3 second = nearest(eye, rd, middle, b);
        vec3 fork = first;
        vec3 branch = mix(a, middle, first.y);
        fork.y *= 0.53;
        if (second.x < first.x) {
            fork = second;
            branch = mix(middle, b, second.y);
            fork.y = 0.53 + 0.47 * second.y;
        }
        float arm = (0.099 + 0.075 * id) * (1.0 - 0.83 * fork.y);
        if (fork.x - arm < gap) {
            center = branch;
            gap = fork.x - arm;
            radius = arm;
            at = fork.z;
            amount = 0.341;
        }
        if (gap > 0.919) { continue; }
        vec3 p = eye + rd * at;
        vec2 q = vec2(p.x + p.z * 0.413, p.y);
        float moss = noise2(q * vec2(5.37, 3.817));
        float tuft = noise2(q * vec2(21.7, 14.31));
        float cover = (0.119 + 0.141 * (1.0 - amount)) * tuft * (0.29 + 1.19 * sq(moss));
        float tendril = noise2(vec2(q.x * 33.7 + 1.179 * sin(q.y * 3.71 + side + t), q.y * 0.67));
        cover += (1.0 - amount) * smoothstep(0.0, 0.139, center.y - p.y) * 0.931 * fourth(tendril);
        cover += 0.093 * noise2(q * vec2(2.71, 5.413)) * amount;
        if (gap > cover) { continue; }
        float edge = gap - cover;
        float d = at - sqrt(max(0.0, -edge * (2.0 * (radius + cover) + edge)));
        if (d >= depth) { continue; }
        vec3 n = normalize(eye + d * rd - center + vec3(0.001));
        float key = sat(dot(n, normalize(vec3(-side, 0.631, 1.391))) + 0.13);
        float grit = fbm(q * vec2(19.7, 2.471));
        vec3 foliage = mix(vec3(0.004, 0.009, 0.007), vec3(0.211, 0.287, 0.036), sq(moss));
        float fissure = noise2(q * vec2(53.11, 4.151) + vec2(1.841 * grit));
        foliage *= (0.131 + 0.981 * sq(tuft) + 0.721 * grit) * (0.51 + 1.137 * fissure) * (0.191 + 2.19 * sq(key));
        foliage += vec3(0.319, 0.659, 0.311) * exp(33.0 * edge) * sq(tuft) * (0.181 + key);
        float leaves = noise2(q * 17.1 + vec2(0.37 * grit));
        foliage += vec3(0.457, 0.617, 0.193) * sq(tuft) * pow(sat(leaves), 4.0) * (0.27 + key);
        vec2 bark = vec2(q.x + 0.067 * grit + 0.033 * sin(4.1 * q.y + id), q.y);
        float seam = noise2(bark * vec2(17.71, 1.73));
        float lift = noise2(bark * vec2(73.19, 16.33) + vec2(1.37 * seam));
        float split = smoothstep(0.041, 0.29, abs(seam - 0.48) + 0.11 * (lift - 0.5));
        float raised = sq(smoothstep(0.17, 0.63, lift + 0.21 * tuft));
        vec3 rind = vec3(0.063, 0.049, 0.019) * raised * (0.27 + 1.37 * key);
        foliage = mix(rind, foliage, 0.27 + 0.73 * smoothstep(0.21, 0.47, moss + 0.18 * lift));
        foliage *= (0.27 + 1.19 * split) * (0.37 + 1.17 * lift);
        foliage += vec3(0.27, 0.319, 0.071) * smoothstep(0.51, 0.97, moss + 0.19 * key) * sq(lift) * split;
        float haze = 1.0 - exp(-0.069 * (d - 1.41));
        vec3 fog = vec3(0.031, 0.123, 0.127) * (0.39 + 0.73 * vapor + 0.71 * streak);
        depth = d;
        color = mix(foliage, fog, haze);
        if (gap < -0.13) { break; }
    }
    float fog = smoothstep(1.61, 19.41, depth);
    float light = exp(-5.1 * length(delta)) * fog;
    color += vec3(0.111, 0.317, 0.341) * light * (0.34 + 0.89 * vapor);
    color += vec3(0.117, 0.551, 0.581) * fog * (0.081 + 0.411 * sq(shaft)) * streak;
    color += vec3(0.116, 0.314, 0.301) * mist * sq(vapor) * exp(-4.71 * abs(plane.y - 0.151));
    return vec4(color, depth);
}

vec4 canopy360(vec3 eye, vec3 rd, float t) {
    vec3 dir = normalize(rd);
    vec3 moonDir = normalize(vec3(0.231, 0.704, 1.0));
    vec3 mCoord = mothMoonBasis(dir, moonDir);
    float moonDot = mCoord.z;
    float moonAng = acos(clamp(moonDot, -1.0, 1.0));
    vec2 mUnit = normalize(mCoord.xy + vec2(0.00001, 0.0));
    float shaft = noise2(mUnit * 3.85 + vec2(2.73 + 0.271 * sin(t), 1.41));
    float vapor = volumeAt(dir * 0.92 + vec3(0.032 * sin(t), 0.021 * cos(t), 0.027 * cos(t))).x;
    float moonFwd = smoothstep(0.18, 0.65, moonDot);
    float streak = exp(-2.35 * moonAng) * smoothstep(-0.1, 0.44, -mCoord.x - 0.41 * mCoord.y) * moonFwd;

    vec4 hit = vec4(moonlight(dir, t), 91.0);

    // 1. Distant surrounding misty woodland wall cylinder (R = 25.0 around brook center (0, 2.5))
    // so side, rear and aerial views have continuous deep-woods depth and never expose bare sky below the horizon.
    vec2 relC = eye.xz - vec2(0.0, 2.5);
    float aCyl = dot(dir.xz, dir.xz);
    if (aCyl > 0.00001) {
        float bCyl = dot(relC, dir.xz);
        float cCyl = dot(relC, relC) - 625.0;
        float disc = bCyl * bCyl - aCyl * cCyl;
        if (disc > 0.0) {
            float tCyl = (-bCyl + sqrt(disc)) / aCyl;
            if (tCyl > 0.2 && tCyl < hit.a) {
                vec3 pW = eye + dir * tCyl;
                vec2 hz = normalize(pW.xz - vec2(0.0, 2.5) + vec2(0.00001, 0.0));
                float nWave = fbm(hz * 4.7 + vec2(1.9, -2.3));
                float brookNotchN = exp(-sq(length(hz - vec2(0.12, 0.99)) * 4.2));
                float brookNotchS = exp(-sq(length(hz - vec2(-0.08, -0.99)) * 3.6));
                float rimH = 10.6 + 3.4 * nWave - 5.2 * brookNotchN - 4.1 * brookNotchS;
                if (pW.y < rimH) {
                    float trunks = noise2(vec2(hz.x * 42.0 - hz.y * 37.0, pW.y * 0.65));
                    float foliage = fbm(vec2(hz.x * 16.0 + hz.y * 19.0, pW.y * 1.45));
                    float crownEdge = 1.0 - smoothstep(rimH - 1.8, rimH, pW.y + 0.9 * (foliage - 0.5));
                    vec3 deepWood = mix(vec3(0.005, 0.019, 0.018), vec3(0.036, 0.088, 0.044), sat(0.45 * trunks + 0.55 * foliage));
                    float mistH = exp(-max(0.0, pW.y + 0.4) * 0.24);
                    vec3 fogCol = vec3(0.031, 0.123, 0.127) * (0.42 + 0.68 * vapor + 0.65 * streak);
                    vec3 wallCol = mix(deepWood, fogCol, sat(0.62 + 0.32 * mistH));
                    hit = vec4(mix(hit.rgb, wallCol, crownEdge), mix(hit.a, tCyl, step(0.5, crownEdge)));
                }
            }
        }
    }

    // 2. Overhead leafy forest canopy layers (y = 8.4 and y = 11.4, well above max camera y = 6.0)
    // framing a moonlit glade above the stream so up/zenith views look through mossy boughs into the night sky.
    if (dir.y > 0.06 && eye.y < 8.1) {
        for (int li = 0; li < 2; li++) {
            float layerY = 8.4 + 3.0 * float(li);
            float tL = (layerY - eye.y) / dir.y;
            if (tL <= 0.2 || tL >= hit.a) { continue; }
            vec3 pL = eye + dir * tL;
            float sway = 0.08 * sin(t + pL.x * 0.4 + pL.z * 0.3);
            vec2 lUV = pL.xz * (0.28 + 0.11 * float(li)) + vec2(sway, -sway * 0.7);
            float bough = fbm(lUV * 1.7 + vec2(3.1 * float(li), -2.4));
            float leaf = noise2(pL.xz * (2.6 + 1.1 * float(li)) + vec2(bough * 1.6));
            // Keep an organic glade clearing over the stream & around the moon direction.
            float streamOpen = exp(-sq((pL.x - 0.18 * pL.z) * 0.29)) * smoothstep(-14.0, 22.0, pL.z + 18.0);
            float moonOpen = exp(-sq(moonAng * 3.1));
            float density = bough * 0.72 + leaf * 0.34 - 0.38 * streamOpen - 0.58 * moonOpen;
            float alpha = smoothstep(0.46, 0.68, density) * (1.0 - 0.28 * float(li));
            if (alpha > 0.01) {
                float rimMoon = smoothstep(0.44, 0.62, density) * (1.0 - smoothstep(0.62, 0.80, density));
                vec3 leafBase = mix(vec3(0.005, 0.016, 0.012), vec3(0.042, 0.118, 0.056), sat(leaf + 0.3 * bough));
                leafBase += vec3(0.095, 0.34, 0.31) * rimMoon * (0.35 + 0.85 * exp(-1.8 * moonAng));
                float hazeL = 1.0 - exp(-0.052 * max(0.0, tL - 1.4));
                vec3 fogL = vec3(0.031, 0.123, 0.127) * (0.39 + 0.73 * vapor + 0.71 * streak);
                vec3 cL = mix(leafBase, fogL, hazeL);
                hit = vec4(mix(hit.rgb, cL, alpha), mix(hit.a, tL, step(0.45, alpha)));
            }
        }
    }

    // 3. Original 11 forward mossy tree pairs (both left & right banks) with strict positive-depth guard.
    for (int j = 0; j < 11; j++) {
        float k = float(j);
        float z = 2.771 + 1.41 * k + 0.091 * k * k;
        for (int si = 0; si < 2; si++) {
            float side = -1.0 + 2.0 * float(si);
            float id = hashCell(ivec2(vec2(k, 11.0 * side)));
            float span = 1.986 + 0.19 * k + 0.79 * id;
            float yaw = -0.039 + 0.141 * sin(k * 2.73);
            float top = 2.91 + 1.11 * k;
            if (side > 0.0) { span += smoothstep(0.71, 3.0, k) * 0.619; }
            if (side > 0.0) {
                float toLight = 0.231 * z - yaw * (0.704 * z + 0.981);
                float gapL = 0.754 + 0.077 * z;
                if (span > toLight - 0.411) { span = max(span, toLight + gapL); }
                else { span = min(span, toLight - gapL); }
            }
            vec3 root = vec3(side * span, -0.71, z);
            float crown = max(top + 2.91, 1.419 * z + 2.0);
            vec3 end = root + vec3(side * crown * yaw, crown, 0.471 * cos(2.1 * k));
            vec3 a = mix(root, end, (top + 2.91) / crown * (0.241 + 0.143 * id + 0.139 * cos(k * 2.147 + side)));
            vec3 b = a + vec3(-side * span * (0.296 + 0.571 * id), -0.411 + id * 1.793 + 0.731 * sin(k + side * 1.81), 0.619 + id);
            b.x = side * max(0.197, side * b.x);
            if (side > 0.0) { b.y -= 0.89; b.x += 0.191; }
            vec3 middle = mix(a, b, 0.53) + vec3(0.0, 0.461 + 0.341 * sin(4.1 * k + side), 0.227);
            hit = shadeTrunk(eye, dir, root, end, a, middle, b, top, id, side, k, t, vapor, streak, hit);
        }
    }

    // 4. Mid-flank mossy trunks strictly outside camera x in [-4, 4] (placed at |x| = 5.4..7.4) for side/orbit views.
    for (int j = 0; j < 6; j++) {
        float k = float(j);
        float z = -4.2 + 2.65 * k;
        for (int si = 0; si < 2; si++) {
            float side = -1.0 + 2.0 * float(si);
            float id = hashCell(ivec2(vec2(k + 31.0, 17.0 * side)));
            float span = 5.55 + 1.65 * id;
            float yaw = -0.045 + 0.11 * sin(k * 2.1 + side);
            float top = 4.6 + 0.85 * id;
            vec3 root = vec3(side * span, -0.75, z);
            float crown = 11.2 + 2.4 * id;
            vec3 end = root + vec3(side * crown * yaw, crown, 0.42 * cos(1.9 * k + side));
            vec3 a = mix(root, end, 0.36 + 0.16 * id);
            vec3 b = a + vec3(-side * (1.8 + 1.1 * id), 0.55 + 0.85 * id, 0.55 * sin(k + side));
            vec3 middle = mix(a, b, 0.52) + vec3(0.0, 0.52, 0.18);
            hit = shadeTrunk(eye, dir, root, end, a, middle, b, top, id, side, k + 20.0, t, vapor, streak, hit);
        }
    }

    // 5. South/rear stream-corridor mossy trunks behind camera z = -5 limit (z = -6.8..-17.5).
    for (int j = 0; j < 5; j++) {
        float k = float(j);
        float z = -6.75 - 2.15 * k - 0.14 * k * k;
        for (int si = 0; si < 2; si++) {
            float side = -1.0 + 2.0 * float(si);
            float id = hashCell(ivec2(vec2(k + 61.0, 23.0 * side)));
            float span = 2.65 + 0.34 * k + 1.05 * id;
            float yaw = -0.055 + 0.12 * sin(k * 2.4 - side);
            float top = 4.2 + 1.05 * k;
            vec3 root = vec3(side * span, -0.72, z);
            float crown = 10.8 + 1.6 * k;
            vec3 end = root + vec3(side * crown * yaw, crown, -0.45 * cos(2.2 * k));
            vec3 a = mix(root, end, 0.34 + 0.15 * id);
            vec3 b = a + vec3(-side * span * (0.34 + 0.38 * id), 0.35 + 1.1 * id, -0.65 - 0.5 * id);
            vec3 middle = mix(a, b, 0.52) + vec3(0.0, 0.48 + 0.25 * sin(3.4 * k + side), -0.22);
            hit = shadeTrunk(eye, dir, root, end, a, middle, b, top, id, side, k + 40.0, t, vapor, streak, hit);
        }
    }

    // 6. Outer deep-woods ancient redwood ring (R = 13.5..17.5 around center (0, 2.5)).
    for (int j = 0; j < 10; j++) {
        float k = float(j);
        float az = (k + 0.35) * 0.62831853;
        float id = hashCell(ivec2(vec2(k + 89.0, 7.0)));
        float radR = 13.5 + 3.6 * id;
        vec3 root = vec3(cos(az) * radR, -0.85, 2.5 + sin(az) * radR);
        float side = polarity(root.x);
        float crown = 13.5 + 3.2 * id;
        vec3 end = root + vec3(-cos(az) * 0.9, crown, -sin(az) * 0.9);
        vec3 a = mix(root, end, 0.42 + 0.14 * id);
        vec3 b = a + vec3(-cos(az) * 2.8, 0.9 + 0.9 * id, -sin(az) * 2.8);
        vec3 middle = mix(a, b, 0.52) + vec3(0.0, 0.65, 0.0);
        hit = shadeTrunk(eye, dir, root, end, a, middle, b, 5.8, id, side, k + 70.0, t, vapor, streak, hit);
    }

    float fog = smoothstep(1.61, 19.41, hit.a);
    float light = exp(-4.8 * moonAng) * fog * moonFwd;
    vec3 color = hit.rgb;
    color += vec3(0.111, 0.317, 0.341) * light * (0.34 + 0.89 * vapor);
    color += vec3(0.117, 0.551, 0.581) * fog * (0.081 + 0.411 * sq(shaft)) * streak;
    color += vec3(0.116, 0.314, 0.301) * mist * sq(vapor) * exp(-4.71 * abs(dir.y - 0.12));
    return vec4(color, hit.a);
}

// Depth-ordered, tapered boughs growing toward the light.
vec4 canopy(vec3 eye, vec3 rd, float t) {
    float viewW = sat(mothView());
    if (viewW <= 0.0) { return origCanopy(eye, rd, t); }
    if (viewW >= 1.0) { return canopy360(eye, rd, t); }
    return mix(origCanopy(eye, rd, t), canopy360(eye, rd, t), viewW);
}

vec4 draw(vec2 uv) {
    vec3 ray = viewRay(uv);
    vec3 eye = camera();
    float t = phase();
    vec4 woods = canopy(eye,ray,t);
    return vec4(woods.rgb+scattering(eye,ray,woods.a,t),woods.a);
}

void main() { fragColor = draw(v_texCoord); }
