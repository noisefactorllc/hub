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
uniform float neon;
uniform float windows;
uniform float vapor;
uniform float traffic;
uniform float rain;
uniform float focus;
uniform sampler2D cityTex;
uniform sampler2D curtainTex;
uniform sampler2D vaporTex;
in vec2 v_texCoord;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
// The view is constant during traversal. Evaluate it once per ray.
bool moved;
float viewShift = 0.0;
float camPhase = 0.0;
vec3 baseEye;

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

// 0 in the original shot, 1 after the first degrees of a turn.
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
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    // The four corners at once. Direct3D copies this into every place that calls it.
    uvec4 h = (uvec4(i.xxxx+ivec4(0,1,0,1))*1597334677u) ^ (uvec4(i.yyyy+ivec4(0,0,1,1))*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    vec4 v = vec4(h ^ (h >> 16u)) * 2.32830643654e-10;
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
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
float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
vec3 camera() {
    float t = camPhase;
    return vec3(1.397*(travel-0.5)+0.143*sin(2.0*t),1.921+1.064*altitude+0.079*sin(t),1.217*(approach-0.5));
}
vec3 viewRay(vec2 uv) {
    float t = camPhase;
    float tall = 1.0-smoothstep(0.63,1.57,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.271);
    p = turn(p,0.069+0.021*sin(t)+0.011*sin(3.0*t));
    vec2 yz = turn(vec2(p.y,1.018-0.249*tall),0.121+0.118*altitude+0.013*sin(2.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),-0.063*(travel-0.5)+0.039*sin(t)+0.113*tall);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = baseEye;
    if (moved) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}
// The city is alike on both sides of the roof. A ray that turns back runs
// forward through the mirrored half.
vec3 faced(vec3 v, float back) {
    return vec3(v.xy,v.z*(1.0-2.0*back));
}
// The roof the shot stands on. x and y are where a ray enters and leaves its
// outline, z and w the sides: 1 and 2 the long ledges, 3 and 4 the ends.
vec4 yard(vec3 eye, vec3 d, float wider) {
    vec4 result = vec4(-100000.0,100000.0,0.0,0.0);
    for (int i = 0; i < 4; i++) {
        vec2 n = vec2(0.1391,1.0);
        float c = 4.473;
        if (i == 1) { n = vec2(0.1391,-1.0); }
        if (i == 2) { n = vec2(1.0,0.0); c = 10.0; }
        if (i == 3) { n = vec2(-1.0,0.0); c = 22.0; }
        float speed = dot(n,d.xz);
        float gap = c+wider-dot(n,eye.xz);
        if (abs(speed) < 0.000001) {
            if (gap < 0.0) { return vec4(1.0,0.0,0.0,0.0); }
            continue;
        }
        float at = gap/speed;
        if (speed > 0.0) {
            if (at < result.y) { result = vec4(result.x,at,result.z,float(i+1)); }
        } else if (at > result.x) { result = vec4(at,result.y,float(i+1),result.w); }
    }
    return result;
}
vec3 reciprocal(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.000001));
}
vec4 slab(vec3 p, vec3 inv, vec3 dim) {
    vec3 a = -inv*p;
    vec3 b = abs(inv)*dim;
    vec3 lo = a-b;
    vec3 hi = a+b;
    float h = max(max(lo.x,lo.y),lo.z);
    if (h < 0.012 || h >= min(min(hi.x,hi.y),hi.z)) { return vec4(0.0,0.0,0.0,10000.0); }
    vec3 n = vec3(0.0,0.0,-(2.0*step(0.0,inv.z)-1.0));
    if (h == lo.x) { n = vec3(-(2.0*step(0.0,inv.x)-1.0),0.0,0.0); }
    if (h == lo.y) { n = vec3(0.0,-(2.0*step(0.0,inv.y)-1.0),0.0); }
    return vec4(n,h);
}
float thread(vec3 eye, vec3 d, vec3 a, vec3 b, float r) {
    vec3 axis = b-a;
    vec3 rel = a-eye;
    vec3 skew = axis-d*dot(axis,d);
    float u = sat(-dot(rel,skew)/max(0.00001,dot(skew,skew)));
    vec3 c = rel+u*axis;
    float depth = dot(c,d);
    vec3 v = c-d*depth;
    float gap = r*r-dot(v,v);
    if (depth < r || gap < 0.0) { return 10000.0; }
    return depth-sqrt(gap);
}
// Blend into the far span along the tangent before the projected minimum.
float hang(float z) { return 7.58-0.202*z+0.000291*(z*z-sq(max(0.0,z-89.0))); }
float span(float z) { return 5.371-0.051*z; }
// Nonuniform station spacing gives the nearest cabin time to pass the roof.
float tramZ(float i) {
    // Binary station offsets keep the wrapped phase identical at both endpoints.
    float station = (21627.0+21845.0*i)/65536.0;
    float s = fract(station-fract(time));
    return -6.0+53.0*s+200.0*sq(sq(s));
}
// How far a cabin still is from the roof. Beyond the roof the same cabin goes
// on down the other half of the cable, at the same pace.
float cabinAt(int i, float part) {
    if (part < 0.5) { return tramZ(float(i)); }
    float s = fract(0.2252018-(21627.0+21845.0*float(i))/65536.0+fract(time));
    return -6.0+53.0*s+200.0*sq(sq(s));
}
// The cable from every side. It is a straight line near the point where the
// ray passes it.
vec4 cable(vec3 eye, vec3 d, vec4 behind) {
    vec4 hit = behind;
    for (int i = 0; i < 2; i++) {
        float side = 1.0-2.0*float(i);
        float slope = d.x+0.051*side*d.z;
        if (abs(slope) < 0.0004) { slope = 0.0004*(2.0*step(0.0,slope)-1.0); }
        float far = 30.0;
        // Rounds 0 and 1 find the bundle, the last three its strands.
        for (int k = 0; k < 5; k++) {
            float n = 1.0;
            if (k > 1) { n = float(k-2); }
            float entry = (5.371-0.051*side*eye.z-eye.x+n*0.157)/slope;
            vec3 p = eye+d*entry;
            if (k == 0) { far = clamp(side*p.z,0.0,247.0); }
            float steep = 0.202-0.000582*min(far,89.0);
            float delta = p.y-(hang(far)-0.079*n-steep*(side*p.z-far));
            vec3 line = vec3(-0.051*side,-side*steep,1.0);
            float b = dot(d,line);
            float c = dot(line,line);
            float dist = (b*line.y*delta-c*d.y*delta)/max(0.000001,c-b*b);
            far = clamp(side*(p.z+(line.y*delta+dist*b)/c),0.0,247.0);
            dist += entry;
            float width = abs(delta*slope)/length(vec2(slope,d.y+steep*side*d.z));
            float pixel = 0.83*dist*rigFov()/resolution.y;
            if (k < 2) {
                if (k == 1 && (width > 0.4+pixel || dist < 0.0)) { break; }
                continue;
            }
            if (dist > hit.a || dist < 0.4 || far >= 247.0 || far <= 0.0) { continue; }
            float alpha = (1.0-smoothstep(0.026-pixel,0.026+pixel,width))*(1.0-smoothstep(124.0,216.0,far));
            vec3 steel = vec3(0.004,0.011,0.018)+vec3(0.043,0.13,0.201)*smoothstep(0.009,0.021,delta);
            steel = mix(steel,vec3(0.026,0.107,0.151),smoothstep(20.0,172.0,dist));
            hit = vec4(mix(hit.rgb,steel,alpha),hit.a);
        }
    }
    return hit;
}
// The mast on the roof that carries the cable, out of the picture of the shot.
vec4 mast(vec3 eye, vec3 d, vec4 behind) {
    vec3 rel = vec3(5.6,4.2,0.0)-eye;
    float near = dot(rel,d);
    if (dot(rel,rel)-near*near > 26.0 || near < -5.1) { return behind; }
    float best = 10000.0;
    for (int i = 0; i < 2; i++) {
        float side = 2.0*float(i)-1.0;
        vec3 foot = vec3(5.6+2.5*side,0.0,0.0);
        vec3 head = vec3(5.6+2.0*side,8.3,0.0);
        best = min(best,thread(eye,d,foot,head,0.13));
        best = min(best,thread(eye,d,foot+vec3(0.0,0.0,1.3),mix(foot,head,0.62),0.07));
        best = min(best,thread(eye,d,foot-vec3(0.0,0.0,1.3),mix(foot,head,0.62),0.07));
    }
    best = min(best,thread(eye,d,vec3(3.4,8.3,0.0),vec3(7.8,8.3,0.0),0.15));
    best = min(best,thread(eye,d,vec3(5.53,8.3,0.0),vec3(5.53,7.5,0.0),0.09));
    if (best >= behind.a) { return behind; }
    vec3 p = eye+best*d;
    float wear = noise2((p.xy+vec2(0.39,0.71)*p.z)*vec2(19.0,8.1));
    vec3 col = vec3(0.002,0.007,0.011)+vec3(0.032,0.026,0.018)*sq(wear)+vec3(0.027,0.067,0.111)*(0.23+wear)*smoothstep(-1.0,6.0,p.y);
    return vec4(col,best);
}
vec3 cabin(vec3 p, vec3 n, vec3 localRay, float hw, float cells, float t) {
    float x = p.x;
    if (abs(n.x) > 0.5) { x = p.z; }
    float u = (x / hw + 1.0) * 0.5;
    float y = p.y;
    float pane = fract(cells * u);
    float run = noise2(vec2(x * 78.0, 5.8 * y));
    float bead = noise2(vec2(x * 124.0, y * 82.0));
    float speck = 0.38 * run + 0.62 * bead;
    float wet = pow(speck, 6.5) * rain * 0.61;
    float edge = bell(28.0 * (hw - abs(x)));

    vec3 rimTint = mix(vec3(0.62, 0.055, 0.22), vec3(0.065, 0.68, 1.18), u);
    if (n.x != 0.0) { rimTint = vec3(0.62, 0.055, 0.22); }

    // Deep weathered wet crimson steel hull (lower panel)
    float rustVar = fbm(vec2(x * 6.5, y * 7.5));
    vec3 crimsonBody = mix(vec3(0.224, 0.003, 0.009), vec3(0.71, 0.013, 0.019), sat(0.35 + 0.65 * rustVar));
    vec3 col = crimsonBody * (0.389 + 0.42 * sq(speck)) * (0.42 + 0.68 * abs(n.z));

    float seam = smoothstep(0.423, 0.489, abs(pane - 0.5));
    if (y > -0.24 && y < 0.85) {
        // Recessed warm cabin depth: dark shadowed lower seats, warm overhead ceiling light bar & handrails
        float depthShade = smoothstep(-0.24, 0.72, y);
        float seatSil = 1.0 - 0.68 * (1.0 - smoothstep(-0.18, 0.18, y + 0.14 * noise2(vec2(x * 3.8, 1.7))));
        float walk = localRay.x;
        if (abs(n.x) > 0.5) { walk = localRay.z; }
        float along = max(0.24,-dot(localRay,n));
        float cabinX = x+0.913*walk/along;
        float cabinY = y+0.913*localRay.y/along;
        float post = fract(2.17*cabinX);
        float handrail = 1.0-0.916*bell(29.0*(post-0.53));
        float blind = smoothstep(0.021,0.284,abs(fract(cabinX*0.617)-0.5));
        float rail = 0.63*bell((cabinY-0.277)*87.0);
        float lengthTo = 0.317+0.083*hashCell(ivec2(vec2(floor(2.17*cabinX),3.0)));
        float cable = post-0.761-0.049*(0.71-cabinY)*sin(t*3.0+floor(2.17*cabinX));
        float strap = bell(cable*35.0)*smoothstep(lengthTo,lengthTo+0.051,cabinY)*smoothstep(0.0,0.037,0.711-cabinY);
        float grip = length(vec2(cable*0.46,cabinY-lengthTo));
        float ring = max(strap,bell((grip-0.044)*83.0));
        handrail *= (1.0-0.847*ring)*(1.0-rail)*(0.629+0.371*blind);
        float ceilingBar = bell((cabinY - 0.711) * 42.0);
        vec3 cabinAmb = vec3(1.18, 0.62, 0.14) * (0.134 + 0.614 * depthShade) * seatSil * (0.38 + windows);
        vec3 cabinLamp = vec3(4.8, 3.1, 1.15) * ceilingBar * (0.55 + 0.65 * windows);
        // Dark wet tinted glass reflection mixing over cabin interior
        vec3 inside = (cabinAmb + cabinLamp) * handrail * (0.68 + 0.42 * run);
        col = inside + rimTint * (0.049 + 0.95 * wet);
        seam = max(seam, bell(44.0 * (y - 0.60)));
    }

    float band = min(abs(y + 0.25), abs(y - 0.86));
    seam = max(seam, 1.0 - smoothstep(0.016, 0.038, band));
    seam = max(seam, step(0.90, abs(y)));
    seam = max(seam, abs(n.y));

    float frame = bell((abs(y) - 1.04) * 36.0) + bell((abs(x) - hw + 0.05) * 40.0);
    vec3 darkSteel = vec3(0.012, 0.018, 0.025) + rimTint * (0.046 * edge + 0.85 * wet + 0.04 * speck);
    col = mix(col, darkSteel, seam);
    col += (vec3(0.085, 0.19, 0.28) + rimTint * 0.086) * frame * (0.58 + 0.78 * run);
    col *= 0.34 + 0.66 * smoothstep(-1.20, -0.40, y);
    // Wet neon sky highlight along curved upper roof shoulder
    col += vec3(0.28, 1.08, 1.68) * bell((y - 1.12) * 72.0) * (0.38 + 0.55 * run);
    float rivet = bell((abs(pane-0.5)-0.372)*59.0)*bell((fract(4.03*y)-0.5)*9.3);
    float corner = bell((hw-abs(x)-0.085)*69.0);
    col *= 1.0-0.817*corner;
    col += vec3(0.51,0.42,0.319)*rivet;
    col += rimTint * (0.38 * bell((band - 0.036) * 90.0) + 0.08 * edge + wet * 0.75);

    // Vivid glowing red corner tail marker lamps
    vec2 tc = vec2(abs(x) - hw + 0.21, y + 1.01);
    float tail = max(abs(tc.x) - 0.13, abs(tc.y) - 0.042);
    col += vec3(22.0, 0.08, 0.10) * (1.0 - smoothstep(-0.02, 0.016, tail) + 0.15 * exp(-10.5 * length(tc)));
    return col;
}

vec4 tram(vec3 eye, vec3 d, vec4 back, float t, float turned) {
    vec4 result = back;
    if ((d.z < 0.01 || d.x < -0.272) && !moved) { return result; }
    vec3 inv = reciprocal(d);
    for (int i = resolution.x<0.0 ? 1 : 0; i < 6; i++) {
        if (i > 2 && !moved) { break; }
        float part = float(i/3);
        float far = cabinAt(i%3,part);
        float z = far;
        if (moved) {
            // At the mast one half hands the cabin over to the other.
            if (far < 0.0) { continue; }
            if (part != turned) { z = -far; }
        }
        if (z < eye.z-2.55 || far > 246.0) { continue; }
        vec3 pivot = vec3(span(far)+0.144,hang(far)-0.081,z);
        vec3 body = pivot+vec3(0.123*sin(3.0*t+0.024*far),-3.463,0.0);
        vec3 o = eye-body;
        float ahead = max(0.0,-o.z/d.z);
        vec3 closest = o+d*ahead;
        if (abs(closest.x) > 1.86+abs(d.x/d.z)*2.49 || abs(closest.y-0.873) > 3.077+abs(d.y/d.z)*2.49) { continue; }
        float turnA = (-0.021+0.042*sin(2.0*t+far*0.021))*(1.0-2.0*turned);
        vec2 dir = turn(d.xz,turnA);
        vec2 pos = turn(o.xz,turnA);
        vec3 localRay = vec3(dir.x,d.y,dir.y);
        vec3 localEye = vec3(pos.x,o.y,pos.y);
        vec4 h = slab(localEye,reciprocal(localRay),vec3(1.143,1.169,1.861));
        float dist = h.a;
        vec3 col = vec3(0.0);
        if (dist < result.a) {
            vec3 p = localEye+localRay*dist;
            vec3 n = h.xyz;
            float hw = 1.143;
            float cells = 4.0;
            if (abs(n.x) > 0.5) { hw = 1.861; cells = 7.0; }
            col = cabin(p,n,localRay,hw,cells,t);
        }
        // Separate convex wheelhouse, drip cap and undercarriage.
        vec3 frameInv = reciprocal(localRay);
        vec4 cap = slab(localEye-vec3(0.0,1.146,0.0),frameInv,vec3(1.184,0.057,1.91));
        vec4 belly = slab(localEye+vec3(0.0,1.191,0.0),frameInv,vec3(1.076,0.083,1.739));
        vec4 crown = slab(localEye-vec3(0.0,1.249,0.0),frameInv,vec3(0.921,0.125,1.584));
        if (cap.a < dist) {
            dist = cap.a;
            vec3 hp = localEye+dist*localRay;
            float rim = bell((hp.y-1.187)*151.0);
            col = vec3(0.008,0.017,0.031)+vec3(0.137,0.514,0.75)*(rim+0.061)*noise2(hp.xz*36.0);
        }
        if (belly.a < dist) {
            dist = belly.a;
            vec3 axle = localEye+dist*localRay;
            col = vec3(0.049,0.019,0.018)*sq(sin(21.0*axle.x+19.0*axle.z));
            if (belly.y > 0.5) {
                // The floor, for an eye in the cabin.
                col = vec3(0.021,0.024,0.031)*(0.31+0.69*smoothstep(0.11,0.19,abs(fract(axle.x*3.7)-0.5)))*(0.4+0.6*noise2(axle.xz*9.0));
            }
        }
        if (crown.a < dist) {
            dist = crown.a;
            vec3 panelPoint = localEye+dist*localRay;
            float wetBand = bell((panelPoint.y-1.35)*64.3);
            col = (vec3(0.012,0.039,0.052)+wetBand*vec3(0.27,0.55,0.811))*(0.27+0.731*noise2(panelPoint.xz*43.71));
        }
        float support = 10000.0;
        if (closest.y > -1.431-abs(d.y/d.z)*1.43) {
            vec3 beam = pivot+vec3(0.0,0.071,0.0);
            for (int j = 0; j < 2; j++) {
                float side = float(j)*2.0-1.0;
                vec3 top = beam+vec3(0.0,-0.15*side,0.738*side);
                vec3 base = body+vec3(0.0,1.061,1.251*side);
                support = min(support,thread(eye,d,top,base,0.074));
                support = min(support,thread(eye,d,top,base+vec3(0.534*side,0.0,0.0),0.051));
                support = min(support,thread(eye,d,base+vec3(0.534*side,0.0,0.0),base+vec3(-0.519*side,0.0,0.0),0.052));
                for (int k = 0; k < 6; k++) {
                    float stepY = float(k)*0.139;
                    vec3 start = mix(base,top,stepY);
                    support = min(support,thread(eye,d,start,start+vec3(0.534*(1.0-stepY)*side,0.0,0.0),0.021));
                }
                support = min(support,thread(eye,d,top,top+vec3(0.0,-0.61,-0.726*side),0.049));
                support = min(support,thread(eye,d,beam,top,0.193));
                support = min(support,thread(eye,d,beam+vec3(0.0,-0.173,0.0),base+vec3(-0.51*side,0.12,0.0),0.082));
                support = min(support,thread(eye,d,top+vec3(0.0,0.153,0.0),top+vec3(0.0,-0.17,0.0),0.256));
                support = min(support,thread(eye,d,top,top+vec3(0.049,0.0,0.0),0.198));
            }
            vec4 roof = slab(eye-body-vec3(0.0,1.217,0.0),inv,vec3(0.52,0.093,1.49));
            support = min(support,roof.a);
        }
        if (support < dist) {
            dist = support;
            vec3 pp = eye+d*dist-pivot;
            float wear = noise2((pp.xy+vec2(0.39,0.71)*pp.z)*vec2(19.0,8.1));
            float sky = smoothstep(-0.67,0.13,pp.y);
            col = vec3(0.002,0.007,0.011)+vec3(0.032,0.026,0.018)*sq(wear);
            col += vec3(0.027,0.067,0.111)*sky*(0.23+wear);
        }
        if (dist < result.a) {
            vec3 c = mix(col,back.rgb,smoothstep(186.0,246.0,far));
            result = vec4(c,dist);
        }
    }
    return result;
}
vec3 glints(vec2 p, float t) {
    vec2 uv = p*2.113;
    vec2 cell = floor(uv);
    float start = hashCell(ivec2(cell));
    vec2 rel = fract(uv)-vec2(0.5)-0.337*(vec2(start,hashCell(ivec2(cell+vec2(3.1,1.0))))-vec2(0.5));
    float age = fract(3.0*fract(time)+start);
    float r = length(rel);
    float dr = r-0.289*age;
    float ring = sin(128.9*dr)*bell(dr*11.7)*sq(sin(3.14159*age))*(1.0-smoothstep(0.289,0.33,r));
    float drop = bell(19.71*r)*bell(15.3*(age-0.154))*smoothstep(0.0,0.043,age);
    return vec3(ring*rel/max(0.0001,r),drop);
}
vec3 rooftop(vec3 p, vec3 d, float t, float kind, float turned) {
    vec2 q = vec2(p.x, p.z + 0.1391 * p.x);
    vec3 splash = glints(q, t) * rain;
    float low = fbm(q * 2.1);
    float pebble = noise2(q * 28.0);
    float pore = noise2(q * 165.0);
    float bead = pow(pore, 5.5);

    // Rich contiguous glassy rain puddles across riveted steel & dark concrete rooftop slab
    float water = smoothstep(0.394, 0.526, low + 0.23 * rain - 0.19 + 0.136 * (pebble-0.5));
    vec3 spray = glints(q.yx*1.436+vec2(0.89,3.61),t)*rain;
    splash += 0.43*vec3(spray.y,spray.x,spray.z);
    splash *= water;
    vec2 micro = vec2(pebble - 0.52, pore - 0.52);
    vec2 bump = (micro * 0.23 + 0.091 * (vec2(low) - vec2(0.50))) * (1.0 - 0.79 * water) + splash.xy * 0.21;

    // Riveted industrial steel roof seam plates
    float joint = min(abs(fract(p.x * 1.134) - 0.5), abs(fract(q.y * 1.79) - 0.5));
    float line = 1.0 - smoothstep(0.003, 0.012, joint);
    float edge = bell(160.0 * (joint - 0.015))*pebble;
    float seam = 0.54 * line;
    bump.x += 0.16 * edge;

    vec3 n = normalize(vec3(bump.x, 1.0, bump.y));
    vec3 reflected = reflect(d, n);
    float rx = reflected.x / max(reflected.z, 0.01);

    // Vivid saturated neon-cyan, crimson tram tail & electric-magenta left-fan puddle reflections
    float cyanPool = bell((rx - 0.16) * 15.2) + 0.78 * bell((rx - 0.72) * 21.5);
    float crimsonPool = 0.21 * bell((rx - 0.45) * 19.5);
    float goldPool = 0.0;
    for (int i = 0; i < 3; i++) {
        float z = cabinAt(i,turned);
        if (z < 5.0 || z > 71.0) { continue; }
        float scale = smoothstep(5.0, 8.71, z) * (1.0 - smoothstep(19.0, 71.0, z));
        float closer = (span(z) - p.x) / max(z - p.z - 1.4, 0.3);
        float size = 0.021 + 0.28 / z;
        crimsonPool += scale * 1.35 * bell((abs(rx - closer) - 0.96 / z) / size);
        goldPool += scale * 0.85 * bell((rx - closer) / (size * 1.45));
    }
    float magentaPool = 1.15 * bell((rx + 0.32) * 12.8);

    vec3 reflLight = vec3(0.012, 0.058, 0.105) * (0.23 + low + 0.38 * pore);
    reflLight += vec3(0.025, 1.85, 2.75) * cyanPool;
    reflLight += vec3(2.85, 0.045, 0.14) * crimsonPool;
    reflLight += vec3(0.87, 0.28, 0.06) * goldPool * (0.45 + 0.55 * pebble);
    reflLight += vec3(2.15, 0.018, 0.62) * magentaPool;

    float fres = 0.08 + 0.92 * pow(1.0 - sat(-dot(n, d)), 3.2);
    vec3 wetConcrete = vec3(0.012, 0.018, 0.026) * (0.38 + low) * (0.42 + pebble);
    wetConcrete += vec3(0.085, 0.042, 0.016) * sq(low) * pebble;
    vec3 base = mix(wetConcrete, reflLight * (0.231 + 0.86 * fres), sat(water * (0.32 + 0.56 * neon) * (0.25 + 0.75 * rain)));
    // Crisp bright concentric raindrop ring highlights inside puddles
    float rippleRing = sat(abs(splash.x) + abs(splash.y)) * water;
    base += (vec3(0.14, 0.34, 0.44) + reflLight * 0.65) * (0.12 * bead + 0.24 * edge + 1.85 * splash.z + 0.43 * rippleRing);
    base *= (1.0 - seam) * (0.82 + 0.36 * pore);

    if (kind == 1.0) {
        // Dark wet weathered parapet coping top catching crimson/cyan rim reflections cleanly
        return base * (0.58 + 0.62 * pore);
    }

    vec2 drain = abs(q - vec2(1.871, 4.109));
    if (drain.x < 0.361 && drain.y < 0.173) {
        float bars = smoothstep(0.26, 0.41, abs(fract(q.x * 15.0) - 0.5));
        if (drain.x > 0.336 || drain.y > 0.147) { bars = 1.0; }
        base *= 0.010 + 0.44 * bars;
    }
    return base;
}

vec3 curb(float x, float y) {
    // Concrete vertical inner parapet face with 3 tight dark rubber conduit cables pinned by steel clamps
    float grit = fbm(vec2(x, y) * vec2(14.0, 18.0));
    float rainStreak = noise2(vec2(x, y) * vec2(85.0, 6.5));
    float cableBand = step(0.021,y)*step(y,0.163);
    float profile = 2.0*fract((y-0.021)/0.071)-1.0;
    float pipe = abs(profile)*0.5;
    float cableMask = (1.0 - smoothstep(0.32, 0.49, pipe)) * cableBand;
    float cableSpec = bell((profile-0.49)*3.57)*cableMask*(0.137+0.47*sq(rainStreak));
    float clampBracket = smoothstep(0.46, 0.485, abs(fract(x * 1.16) - 0.5)) * step(0.01, y) * step(y, 0.22);

    vec3 concrete = vec3(0.018, 0.025, 0.034) * (0.137 + 1.63 * grit) * (0.28 + 1.14 * rainStreak);
    // Warm neon crimson/cyan bounce along wet parapet rim
    float chip = noise2(vec2(x, y)*103.73);
    float topRim = exp(-abs(y+0.034*chip-0.343)*86.0)*(0.17+1.63*chip);
    vec3 bounceCol = mix(vec3(1.65, 0.06, 0.26), vec3(0.06, 1.35, 1.95), smoothstep(-0.8, 1.8, x));
    concrete += bounceCol * (0.053 * rainStreak * chip + 0.193 * topRim) * (0.35 + 0.65 * rain);
    // Dark glossy conduit cables and steel saddle clamps
    vec3 cableCol = vec3(0.008, 0.011, 0.016) + (vec3(0.18, 0.42, 0.56) + bounceCol * 0.25) * cableSpec;
    vec3 outCol = mix(concrete, cableCol, cableMask * 0.92);
    outCol = mix(outCol, vec3(0.065, 0.088, 0.115) * (0.4 + 0.6 * grit) + bounceCol * (0.019+0.34*chip), clampBracket);
    outCol *= 0.24 + 0.76 * smoothstep(-0.02, 0.28, y);
    return outCol;
}

// The whole roof with its parapet all around, for an eye anywhere.
vec4 terrace(vec3 eye, vec3 d, float t, float turned) {
    vec4 none = vec4(0.0,0.0,0.0,1000.0);
    vec4 outer = yard(eye,d,0.231);
    if (outer.x >= outer.y || outer.y <= 0.0) { return none; }
    if (outer.x > 0.0 && eye.y+d.y*outer.x < 0.341) { return none; }
    vec4 inner = yard(eye,d,0.0);
    bool well = inner.x < inner.y && inner.y > 0.0;
    // First where the ray meets the ledge or the floor. Both are shaded at one place.
    float dist = -1.0;
    float kind = 0.0;
    if (d.y < 0.0) {
        float cope = (0.341-eye.y)/d.y;
        if (cope > max(0.0,outer.x) && cope < outer.y && (!well || cope < inner.x || cope > inner.y)) {
            dist = cope;
            kind = 1.0;
        }
    }
    if (kind < 0.5) {
        if (!well) { return none; }
        vec3 p = eye+inner.y*d;
        if (p.y > 0.341) { return none; }
        if (p.y > 0.0) {
            float x = p.x;
            if (inner.w > 2.5) { x = p.z; }
            return vec4(curb(x,p.y),inner.y);
        }
        dist = -eye.y/d.y;
    }
    return vec4(rooftop(eye+dist*d,d,t,kind,turned),dist);
}

vec4 exhaust(vec3 eye, vec3 d, vec4 back, float t) {
    if (d.x > 0.33 && !moved) { return back; }
    vec4 hit = back;
    float pipeEnd = 0.641;
    if (moved) {
        vec3 rel = vec3(-2.7,0.8,1.9)-eye;
        float near = dot(rel,d);
        if (dot(rel,rel)-near*near > 11.0 || near < -3.4) { return back; }
        pipeEnd = 0.641*(1.0-viewShift);
    }
    vec3 center = vec3(-3.074,1.403,2.139);
    vec3 n = normalize(vec3(0.261,0.936,-0.414));
    vec3 u = normalize(cross(vec3(0.0,1.0,0.0),n));
    vec3 v = cross(n,u);
    vec3 p = eye-center;
    float dp = dot(p,n);
    float ds = dot(d,n);
    if (ds > -0.0001 && !moved) { return hit; }
    float z = -dp/ds;
    vec3 local = p+z*d;
    vec2 q = vec2(dot(local,u),dot(local,v));
    float r = length(q);
    if (ds < -0.0001 && r < 1.109 && z > 0.0 && z < hit.a) {
        float theta = atan(q.y,q.x+0.000001);
        float dirt = noise2(q*62.18);
        float fleck = noise2(q*212.7);
        float rainDrop = smoothstep(0.73,0.964,fleck)*rain;
        vec3 tint = mix(vec3(0.175,0.591,1.027),vec3(1.913,0.011,0.391),smoothstep(-1.09,0.261,q.x+0.33*q.y));
        vec3 rim = tint*(0.053+dirt*0.096+0.728*rainDrop);
        vec3 steel = vec3(0.024,0.028,0.039)*(dirt+fleck)+rim;
        float bolt = abs(fract(4.7746483*theta)-0.5);
        if (abs(r-1.061) < 0.024 && bolt < 0.098) { steel *= 0.083+sq(bolt*9.0); }
        steel += tint*(0.17+0.331*dirt)*(bell((r-1.007)*187.1)+bell((r-1.098)*271.0));
        if (r < 0.992) {
            float dist = (-0.104-dp)/ds;
            vec3 a = p+dist*d;
            vec2 rotor = vec2(dot(a,u),dot(a,v));
            float rr = length(rotor);
            float phi = atan(rotor.y,rotor.x+0.000001);
            float w = fract(1.1140846*phi+6.0*fract(time)-0.419*rr);
            float vane = smoothstep(0.013,0.056,w)*(1.0-smoothstep(0.667,0.771,w));
            float spec = bell((w-0.292+0.18*cos(phi*2.0))*5.7);
            float light = 0.096+0.84*sq(cos(2.0*phi+0.414));
            vec3 blade = vec3(1.33,0.002,0.243)*neon*light*(0.034+vane*(0.14+4.17*spec));
            blade *= 0.174+0.951*fleck+0.701*dirt;
            blade += vec3(2.317,0.733,1.047)*vane*spec*sq(sq(light))*0.227;
            if (rr > 0.961) { blade = rim*0.394; }
            // Perforated domed guard, with a separate surface above the rotor.
            float coverDepth = z+0.105*(1.0-r*r)/ds;
            vec3 shield = p+coverDepth*d;
            vec2 crown = vec2(dot(shield,u),dot(shield,v));
            coverDepth = z+0.105*(1.0-dot(crown,crown))/ds;
            shield = p+coverDepth*d;
            crown = vec2(dot(shield,u),dot(shield,v));
            float radialDist = length(crown);
            float angle = atan(crown.y,crown.x+0.000001);
            float circle = abs(fract(14.21*radialDist)-0.5)/14.21;
            float spoke = radialDist*abs(sin(6.0*angle))/6.0;
            float cage = min(circle,spoke-0.005);
            float wire = 1.0-smoothstep(0.0031,0.0055,cage);
            vec3 rod = vec3(0.004,0.007,0.009)+rim*(0.073+1.217*rainDrop+0.71*bell((cage-0.003)*1301.0));
            float bulb = exp(-36.0*abs(r-0.819));
            float edgeGlow = sq(0.5+0.5*cos(3.0*phi));
            blade += vec3(2.361,0.026,0.363)*neon*(0.143+0.29*edgeGlow)*bulb;
            blade *= (0.37+0.63*dirt)*(0.821+0.219*sin(0.917+rr*18.0));
            blade += vec3(1.09,0.008,0.131)*neon*exp(-3.7*rr)*sq(cos(phi*3.0));
            steel = mix(blade,rod,wire);
            if (radialDist < 0.122) { steel = rod+rim*(0.171+bell((radialDist-0.107)*183.0)); }
        }
        hit = vec4(steel,z);
    }
    vec3 radial = p-n*dp;
    vec3 secant = d-n*ds;
    float len = max(0.0001,dot(secant,secant));
    float foot = -dot(radial,secant)/len;
    vec3 nearest = radial+foot*secant;
    float gap = sq(1.109)-dot(nearest,nearest);
    if (gap > 0.0) {
        float depth = foot-sqrt(gap/len);
        float h = dp+depth*ds;
        if (h < 0.0 && depth > 0.0 && depth < hit.a) {
            vec3 m = normalize(radial+depth*secant);
            float thetaSide = atan(dot(m,v),dot(m,u)+0.000001);
            vec2 drum = vec2(thetaSide,h);
            float bead = 0.63*noise2(drum*vec2(119.371,6.1))+0.37*noise2(drum*171.3);
            float rib = bell((fract(h*2.15)-0.71)*37.19);
            vec3 steel = vec3(0.021,0.047,0.079)*(0.166+0.86*bead);
            steel += vec3(1.29,0.031,0.181)*pow(sat(m.x),8.0)*sq(bead)*0.367;
            float studs = bell((fract(thetaSide*8.912677)-0.5)*8.31)*rib;
            float panel = bell((fract(thetaSide*3.819718)-0.5)*18.0);
            steel += vec3(0.17,0.199,0.273)*(0.13*panel+1.91*studs+0.21*rib)*bead;
            hit = vec4(steel*(0.427+1.146*rib),depth);
        }
    }
    vec3 housing = eye-vec3(-1.617,0.218,3.738);
    vec4 mount = slab(housing,reciprocal(d),vec3(0.453,0.218,0.253));
    if (mount.a < hit.a) {
        vec3 uvw = housing+d*mount.a;
        float seam = bell((uvw.y-0.164)*81.63);
        vec2 face = uvw.xy;
        if (mount.y > 0.5) { face = uvw.xz; }
        if (abs(mount.x) > 0.5) { face = uvw.zy; }
        float wet = noise2(face*92.71);
        float bolt = bell((abs(uvw.x)-0.416)*49.61)*bell((abs(uvw.z)-0.209)*53.81);
        float louver = smoothstep(0.14,0.39,abs(fract(uvw.y*25.6)-0.5));
        vec3 patina = mix(vec3(0.216,0.073,0.021),vec3(0.019,0.17,0.253),wet)*(0.17+noise2(face*16.91));
        vec3 material = patina*(1.0-0.881*seam)*(0.07+0.62*mount.y+0.31*louver+5.71*bolt);
        float edge = max(abs(uvw.x)/0.453,abs(uvw.z)/0.253);
        float rim = bell((edge-0.946)*37.0);
        float diode = bell((face.x+0.072)*52.0)*bell((face.y-0.117)*91.0);
        float shine = pow(wet,5.0);
        material += vec3(0.14,0.63,1.391)*mount.y*(0.43*rim*wet+0.47*shine);
        material += vec3(3.19,0.014,0.103)*diode*max(-mount.z,0.0);
        hit = vec4(material,mount.a);
    }
    {
        vec3 inv = reciprocal(d);
        vec3 mid = (vec3(-2.18,0.19,1.93)-eye)*inv;
        vec3 ext = abs(inv)*vec3(1.13,0.23,1.96);
        vec3 lo = mid-ext;
        vec3 hi = mid+ext;
        if (max(max(lo.x,lo.y),max(lo.z,0.0)) > min(min(hi.x,hi.y),min(hi.z,hit.a))) { return hit; }
    }
    for (int i = 0; i < 3; i++) {
        float j = float(i);
        float radius = 0.121-0.034*j;
        vec3 start = vec3(-1.516+0.184*j,0.251-0.036*j,pipeEnd);
        vec3 end = vec3(start.x,start.y,3.369+0.143*j);
        float radiusTurn = 0.243+0.018*j;
        vec3 elbow = end-vec3(0.0,0.0,radiusTurn);
        float depth = thread(eye,d,start,elbow,radius);
        for (int k = 1; k <= 5; k++) {
            float arc = float(k)*0.314159265;
            vec3 nextP = end+radiusTurn*vec3(cos(arc)-1.0,0.0,sin(arc)-1.0);
            depth = min(depth,thread(eye,d,elbow,nextP,radius));
            elbow = nextP;
        }
        depth = min(depth,thread(eye,d,elbow,end-vec3(1.674,0.0,0.0),radius));
        if (depth < hit.a) {
            vec3 point = eye+depth*d;
            vec2 curve = max(point.xz-end.xz+vec2(radiusTurn),vec2(0.0));
            float wave = (length(curve)-radiusTurn)/radius;
            float h = point.z;
            if (point.x < end.x-radius) { h = point.x; }
            float groove = abs(fract(h*1.396)-0.5);
            float band = 0.13+0.63*smoothstep(0.081,0.126,groove)+bell((groove-0.041)*113.0);
            wave += 0.067*(noise2(point.xz*141.41)-0.5);
            vec3 shine = vec3(1.741,0.031,0.283)*bell((wave+0.571)*9.381)+vec3(0.039,0.561,0.971)*bell((wave-0.411)*7.14);
            hit = vec4((vec3(0.012,0.026,0.039)+shine*neon+0.34*vec3(pow(noise2(point.xz*153.1),4.0)))*band,depth);
        }
    }
    return hit;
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
vec4 column(vec2 uv) {
    ivec2 size = ivec2(textureSize(curtainTex,0));
    vec2 pos = clamp(uv*vec2(size)-vec2(0.5),vec2(0.0),vec2(size)-vec2(1.0));
    ivec2 i = ivec2(pos);
    ivec2 j = min(i+ivec2(1),size-ivec2(1));
    vec2 f = fract(pos);
    vec4 a = mix(texelFetch(curtainTex,i,0),texelFetch(curtainTex,ivec2(j.x,i.y),0),f.x);
    vec4 b = mix(texelFetch(curtainTex,ivec2(i.x,j.y),0),texelFetch(curtainTex,j,0),f.x);
    return mix(a,b,f.y);
}
vec3 haze(vec3 d, vec4 hit, vec2 uv, float highway) {
    vec4 path = clamp((vec4(hit.a)-vec4(12.0,58.0,150.0,334.0))/vec4(46.0,92.0,184.0,368.0),vec4(0.0),vec4(1.0));
    float depth = dot(path*vec4(0.83,0.81,0.78,0.41),column(uv));
    float hazeDepth = min(427.0,hit.a)*(0.00053+0.00121*vapor)+depth*(0.376+1.123*vapor);
    float fog = 1.0-exp(-hazeDepth);
    fog *= 1.0-0.52*highway;
    float low = 1.0-smoothstep(-0.38,0.27,d.y);
    float beam = bell((d.x/d.z-0.064)*8.7)*bell((d.y-0.087)*5.31);
    vec3 tint = mix(vec3(0.022,0.158,0.249),vec3(0.111,0.337,0.468),low);
    tint += vec3(0.193,0.311,0.438)*beam;
    tint += vec3(0.075,0.167,0.219)*smoothstep(0.231,0.937,depth);
    vec3 clear = hit.rgb*(1.0-0.928*fog);
    return clear+tint*fog;
}

// March the exhaust cone from the camera to the first solid surface.
vec3 steam(vec3 eye, vec3 d, float dist, vec3 color, float lean) {
    if ((d.x > -0.031 || d.z < 0.001) && !moved) { return color; }
    vec3 o = eye-vec3(-3.109,1.403,2.339);
    vec3 e = vec3(o.x-0.537*o.y,o.y,o.z-0.51*lean*o.y);
    vec3 r = vec3(d.x-0.537*d.y,d.y,d.z-0.51*lean*d.y);
    vec3 inv = reciprocal(r);
    vec3 entry = (-vec3(1.83,0.18,1.83)-e)*inv;
    vec3 exitPt = (vec3(1.83,4.5,1.83)-e)*inv;
    vec3 lo = min(entry,exitPt);
    vec3 hi = max(entry,exitPt);
    float front = max(max(0.12,lo.y),max(lo.x,lo.z));
    float rear = min(min(dist,hi.y),min(hi.x,hi.z));
    if (moved) {
        // The plume fills a round column, the corners of its box stay empty.
        float a = max(0.00001,dot(r.xz,r.xz));
        float b = dot(e.xz,r.xz)/a;
        float c = b*b-(dot(e.xz,e.xz)-3.35)/a;
        if (c <= 0.0) { return color; }
        float turned = viewShift;
        front = mix(front,max(front,-b-sqrt(c)),turned);
        rear = mix(rear,min(rear,-b+sqrt(c)),turned);
    }
    float dh = (rear-front)/13.0;
    if (dh < 0.001) { return color; }
    float u = fract(time);
    float sum = 0.0;
    float sun = 0.0;
    for (int i = 0; i<13; i++) {
        vec3 p = e+r*(front+(float(i)+0.5)*dh);
        if (p.y < -0.18 || p.y > 4.5) { continue; }
        float h = max(0.0,p.y);
        vec3 q = p*vec3(0.271,0.214,0.272);
        vec2 g = volumeAt(q-vec3(0.0,u,0.0));
        // Far from the wandering core nothing is left to see.
        float curl = 0.237*g.x+0.0071*g.y;
        vec2 a = volumeAt(q*3.31+vec3(curl)-vec3(0.0,3.0*u,u));
        vec2 radial = p.xz+vec2(1.83*g.x-0.915,1.14*a.x-0.57);
        float envelope = bell(length(radial)/(0.457+0.149*h))*smoothstep(-0.18,0.22,p.y);
        float density = smoothstep(0.367,0.677,0.541*g.x+0.459*a.x+0.0161*a.y);
        float rho = envelope*density*dh*exp(-0.457*h)*(1.0-smoothstep(1.29,1.83,length(p.xz)))*(1.0-smoothstep(2.71,4.5,h));
        sun += rho*sat(0.52+0.137*g.y+0.08*a.y);
        sum += rho;
    }
    vec3 glow = vec3(1.39,0.075,0.361)*(0.41+neon);
    vec3 rim = vec3(0.531,0.30,0.48)*sun;
    float fade = smoothstep(0.031,0.281,-d.x);
    if (moved) {
        // The second fan, behind the shot, comes with the first degrees.
        fade = mix(fade*step(0.0,lean),1.0,viewShift);
    }
    return mix(color,glow,(1.0-exp(-3.61*sum*vapor))*fade)+rim*vapor*fade;
}
// The shot and the roof from everywhere, with the city, the cable and both fans.
// Both go one way, so that every part is asked at one place.
vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    camPhase = tau();
    baseEye = camera();
    float t = camPhase;
    vec3 eye = station();
    vec3 ray = gaze(uv);
    vec4 city = texelFetch(cityTex,ivec2(uv*vec2(textureSize(cityTex,0))),0);
    float back = 0.0;
    if (moved) {
        vec4 around = yard(eye,vec3(0.0,0.0,1.0),0.231);
        bool within = around.x < 0.0 && around.y > 0.0;
        vec4 inside = yard(eye,vec3(0.0,0.0,1.0),0.0);
        bool curbed = eye.y < 0.341 && !(inside.x < 0.0 && inside.y > 0.0);
        // One dark tone inside the towers and in the roof.
        if (city.a == 0.0 || (within && (eye.y < 0.0 || curbed))) { return vec4(0.004,0.006,0.009,0.0); }
        back = 1.0-step(0.0,ray.z);
        eye = faced(eye,back);
        ray = faced(ray,back);
        ray = vec3(ray.xy,max(0.00001,ray.z));
    }
    float roadDepth = -city.a;
    vec4 hit = vec4(city.rgb,abs(city.a));
    vec4 roof = terrace(eye,ray,t,back);
    // In the shot the roof covers all behind it. The free view compares depths.
    bool open = moved || roof.a > 991.0;
    if (!open || (moved && roof.a < hit.a)) { hit = roof; }
    bool own = false;
    if (moved) {
        hit = mast(eye,ray,hit);
        own = hit.a < abs(city.a);
    }
    if (open) {
        float solid = hit.a;
        hit = tram(eye,ray,hit,t,back);
        float highway = 0.0;
        if (hit.a == roadDepth) { highway = 1.0; }
        float mistDepth = hit.a;
        // Near things on the roof stay clear of the haze, as in the shot.
        if (own && hit.a == solid) { mistDepth = hit.a*smoothstep(8.0,24.0,hit.a)*viewShift; }
        hit = vec4(haze(ray,vec4(hit.rgb,mistDepth),uv,highway),hit.a);
        hit = cable(eye,ray,hit);
    }
    // The second fan stands behind the shot. Direct3D would write out a loop
    // whose length it knows.
    for (int i = resolution.x<0.0 ? 1 : 0; i < 2; i++) {
        if (i == 1 && !moved) { break; }
        vec4 fan = exhaust(faced(eye,float(i)),faced(ray,float(i)),hit,t);
        if (fan.a < hit.a) {
            if (moved && fan.a > 9.0) { fan = vec4(haze(ray,vec4(fan.rgb,fan.a*smoothstep(8.0,24.0,fan.a)),uv,0.0),fan.a); }
            hit = fan;
        }
    }
    for (int i = resolution.x<0.0 ? 1 : 0; i < 2; i++) {
        if (i == 1 && !moved) { break; }
        // The wind carries both plumes the same way.
        float lean = 1.0-2.0*abs(float(i)-back);
        hit = vec4(steam(faced(eye,float(i)),faced(ray,float(i)),hit.a,hit.rgb,lean),hit.a);
    }
    return hit;
}

void main() { fragColor = draw(v_texCoord); }
