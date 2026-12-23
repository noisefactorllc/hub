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
uniform float traffic;
uniform float rain;
uniform float focus;
uniform sampler2D sceneTex;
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

// The stock shot uses the whole image for the road mirror. Fade to
// the extra sky and off-screen reflections as the view turns or widens.
// Half of (3 - trace) is 1 - cos of the rotation angle.
float rigCoverage() {
    float turnWeight = 0.5*(3.0-viewMatrix[0].x-viewMatrix[1].y-viewMatrix[2].z);
    float lensDelta = rigFov()-1.0;
    return smoothstep(0.0,0.035,turnWeight+lensDelta*lensDelta);
}

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

float rnd(float j) {
    return hashCell(ivec2(vec2(j,87.0)));
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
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

vec2 spin(vec2 p, float a) {
    vec2 cs = unit(a);
    return vec2(dot(vec2(cs.x,-cs.y),p),dot(cs.yx,p));
}

float box(vec2 p, vec2 h) {
    vec2 q = abs(p)-h;
    return min(max(q.x,q.y),0.0)+length(max(q,vec2(0.0)));
}

float ink(float d, float aa) {
    return 1.0-smoothstep(-aa,aa,d);
}

float glow(float r, float s) {
    return 1.0/(1.0+sq(r/s));
}

float angleOf(vec2 p) {
    return atan(p.y,p.x+1e-8);
}

float scaleView() {
    return max(1.0/resolution.y,1.12/resolution.x);
}

vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
}

vec3 sampleScene(vec2 pixel) {
    ivec2 size = textureSize(sceneTex,0);
    vec2 q = pixel*vec2(size)/resolution-vec2(0.5);
    vec2 f = fract(q);
    ivec2 i = clamp(ivec2(floor(q)),ivec2(0),size-ivec2(1));
    ivec2 j = clamp(ivec2(floor(q))+ivec2(1),ivec2(0),size-ivec2(1));
    return mix(mix(texelFetch(sceneTex,i,0).rgb,texelFetch(sceneTex,ivec2(j.x,i.y),0).rgb,f.x),
               mix(texelFetch(sceneTex,ivec2(i.x,j.y),0).rgb,texelFetch(sceneTex,j,0).rgb,f.x),f.y);
}

float horizon() {
    return 0.066+0.083*(altitude-0.5);
}
float mile() {
    float t = 6.2831853*fract(time);
    // Surge out of the apex. The final mark lines up with the starting grid.
    return 90.0*fract(time)+1.13*(approach-0.5)+0.98*sin(4.0*t+0.72)+0.36*sin(7.0*t-1.31);
}
float bend(float t) {
    return 0.366*sin(2.0*t+0.36)+0.143*sin(3.0*t-1.12)+0.054*sin(5.0*t+1.76);
}
float leftRacer(float t) {
    return 2.57+2.11*sin(2.0*t+0.37)+0.164*sin(4.0*t);
}
float rightRacer(float t) {
    return 2.44+1.93*cos(3.0*t+1.19)+0.136*sin(5.0*t);
}
float racingLine(float t) {
    float line = 0.116*sin(2.0*t+1.12)+0.031*sin(5.0*t-0.78);
    float spaceL = smoothstep(2.57,4.42,leftRacer(t));
    float spaceR = smoothstep(2.57,4.21,rightRacer(t));
    return line+0.277*(spaceR-spaceL);
}
float avenue(float t) {
    // Ease out of the slipstream to see down the flank of the leader.
    float peek = (0.165*sin(t-0.31)+0.086*sin(2.0*t+0.61)+0.145*pow(max(0.0,sin(t-0.27)),4.0))*smoothstep(0.39,1.55,resolution.x/resolution.y);
    return 0.79*racingLine(t-0.087)+0.101*(travel-0.5)-peek;
}
float bank(float t) {
    return 0.163*bend(t-0.072)+0.014*sin(5.0*t);
}
float sight(float t) {
    return 0.349*bend(t+0.096);
}
// The projected centre converges to the next straight. Inverting it in
// reciprocal depth gives the first intersection with either track edge.
float centre(float z, float turn) {
    return turn*z/(3.2+z);
}
float intercept(float rayX, float offset, float turn) {
    float side = sign(offset);
    float d = abs(offset);
    float v = side*rayX-d/3.2;
    float disc = v*v+1.25*d*side*(rayX-turn);
    if (disc<0.0) { return 96.0; }
    return min(96.0,2.0*d/max(0.001,v+sqrt(disc)));
}
vec3 signHue(float h) {
    return mix(vec3(0.004,1.34,3.52),vec3(3.35,0.002,0.704),smoothstep(0.33,0.58,h));
}

// Wrap lattice addresses, preserving the surface slopes across the loop.
float aggregate(vec2 p, float tiles) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    float lo = i.y-tiles*floor(i.y/tiles);
    float hi = lo+1.0-tiles*step(tiles-1.0,lo);
    float l = mix(hashCell(ivec2(vec2(i.x,lo))),hashCell(ivec2(vec2(i.x+1.0,lo))),f.x);
    float h = mix(hashCell(ivec2(vec2(i.x,hi))),hashCell(ivec2(vec2(i.x+1.0,hi))),f.x);
    return mix(l,h,f.y);
}
// Concentric raindrop impact rings tiled across the wet track loop.
// Returns vec3(normalTilt.xy, crestGlint).
vec3 rainRipples(vec2 asphalt, float tFrac, float a) {
    float detail = 1.0-smoothstep(0.0045,0.019,a);
    if (detail <= 0.001 || rain <= 0.01) { return vec3(0.0); }
    vec2 tilt = vec2(0.0);
    float glint = 0.0;
    for (int k = 0; k < 2; k++) {
        float fk = float(k);
        vec2 sc = (k == 0) ? vec2(19.0, 16.0) : vec2(31.0, 26.0);
        float tiles = (k == 0) ? 1440.0 : 2340.0;
        vec2 uv = asphalt * sc + vec2(3.7 * fk, 0.0);
        vec2 cell = floor(uv);
        vec2 f = fract(uv);
        float wy = cell.y - tiles * floor(cell.y / tiles);
        vec2 id = vec2(cell.x, wy);
        float h0 = hashCell(ivec2(id + vec2(17.0 * fk, 53.0)));
        float h1 = hashCell(ivec2(id + vec2(91.0, 31.0 * fk + 7.0)));
        float h2 = hashCell(ivec2(id + vec2(43.0, 113.0 + 19.0 * fk)));
        float rate = (k == 0) ? 18.0 : 24.0;
        float age = fract(tFrac * rate + h2);
        vec2 center = vec2(0.256 + 0.488 * h0, 0.256 + 0.488 * h1);
        vec2 delta = f - center;
        float dist = length(delta);
        float rad = 0.016 + 0.265 * age;
        float band = dist - rad;
        float clipEdge = smoothstep(0.0,0.067,min(min(f.x,f.y),min(1.0-f.x,1.0-f.y)));
        float env = sin(3.14159265 * age) * (1.0 - age) * smoothstep(0.58, 0.92, h2)*rain;
        float envRing = exp(-sq(band / 0.057)) * env * clipEdge;
        float wave = sin(band * 36.0) * envRing;
        vec2 dir = delta / max(0.015, dist);
        tilt += dir * wave * (k == 0 ? 1.0 : 0.65);
        glint += max(0.0, wave) * (k == 0 ? 1.0 : 0.75);
    }
    return vec3(tilt, glint) * detail;
}
// Domed rain beads clinging to wet coachwork clearcoat (distance-filtered).
vec3 carRainBeads(vec3 p, vec3 n, float a) {
    float detail = (1.0 - smoothstep(0.0055, 0.023, a)) * rain;
    float cover = sat(n.y + 0.42);
    if (detail * cover <= 0.001) { return vec3(0.0); }
    vec2 uv = vec2(p.x * 26.0, p.z * 26.0 + p.y * 9.0);
    vec2 cell = floor(uv);
    vec2 f = fract(uv);
    float h0 = hashCell(ivec2(cell + vec2(13.0, 41.0)));
    float h1 = hashCell(ivec2(cell + vec2(79.0, 23.0)));
    float h2 = hashCell(ivec2(cell + vec2(37.0, 97.0)));
    vec2 center = vec2(0.24 + 0.52 * h0, 0.24 + 0.52 * h1);
    vec2 d = f - center;
    float rad = 0.09 + 0.16 * h2;
    float r2 = dot(d, d) / max(0.001, rad * rad);
    float bead = (1.0 - smoothstep(0.42, 1.0, r2)) * smoothstep(0.22, 0.76, h2 + 0.28 * rain);
    vec2 slope = (d / max(0.01, rad)) * bead * detail * cover;
    float rim = smoothstep(0.32, 0.86, r2) * bead * detail * cover;
    return vec3(slope, rim);
}
vec3 paintLight(float r) {
    return mix(vec3(0.009,1.33,2.64),vec3(1.62,0.028,2.22),smoothstep(0.21,0.79,r));
}
// Smooth intersections retain a real shoulder between the panels.
float fillet(float a, float b, float radius) {
    float delta = max(0.0,radius-abs(a-b));
    return max(a,b)+0.25*delta*delta/radius;
}

// In local space the rear deck starts at z = 0. The tyre centres and the
// cuts in the fenders use the same axle spacing. Keep each material's
// distance until the hit so a grazing ray can see into the wheel well.
vec4 coachwork(vec3 p, float r) {
    float x = abs(p.x);
    float y = p.y;
    float z = p.z;
    float axle = abs(z-1.75)-1.09;
    float hub = length(vec2(axle,y-0.271));
    float flare = max(0.0,1.0-3.12*axle*axle);
    float bow = max(0.0,z-2.62);
    float waist = 0.878+0.124*flare+0.03*max(0.0,1.0-z);
    waist -= 0.19*bow*bow+0.62*sq(y-0.365);
    float stern = 0.017+0.124*x*x*x+0.74*sq(y-0.43)-z;
    // Recess the light bar and lower valance into the tail skin.
    float bar = max(abs(y-0.491-0.05*x*x)-0.081,x-0.86);
    stern += 0.037*ink(bar,0.052)+0.067*ink(max(y-0.284,x-0.68),0.079);
    float prow = z-3.52+0.218*x*x+0.39*max(0.0,y-0.245);
    float shoulder = 0.612-0.045*z-0.421*bow*bow;
    shoulder += (0.106+0.069*r)*flare*smoothstep(0.31,0.81,x);
    shoulder += 0.071*max(0.0,z-1.34)*flare;
    float bottom = 0.104+0.018*sq(z-1.81)+0.037*sq(x)-y;
    float flank = fillet(x-waist,max(stern,prow),0.178);
    float shell = fillet(flank,max(bottom,y-shoulder+0.022*x*x),0.127);
    float arch = min(0.321-hub,x-0.688);
    shell = fillet(shell,arch,0.021);
    float sill = max(max(x-0.921-0.098*sq(z-1.75),abs(y-0.139-0.018*sq(z-1.72))-0.022),abs(z-1.75)-0.729);
    shell = min(shell,sill+0.061*sq(1.0-x));

    // A crowned compound curve runs from the rear glass to the windscreen.
    float spine = z-1.62;
    float top = 0.982-0.108*r-0.148*x*x-0.162*spine*spine;
    float fastback = 0.526+(0.343+0.158*r)*(z-0.212)-0.109*x*x;
    float screen = 0.426+0.537*(2.98-z);
    float tumble = x+0.657*(y-0.508)+0.096*spine*spine-0.793;
    float canopy = fillet(y-top,y-min(fastback,screen),0.164);
    canopy = max(fillet(canopy,0.853*tumble,0.093),0.452-y);
    float tyre = fillet(hub-0.271,abs(x-0.833)-0.141,0.045);

    // The uprights rake backwards into a cambered aerofoil.
    float bladeZ = z-0.122-0.129*x*x;
    float wing = 1.0;
    if (r>0.36 && r<0.82) {
        float blade = max(abs(bladeZ)-0.088,abs(y-0.766-0.069*x*x+0.16*z)-0.018);
        wing = max(blade,x-0.992);
        float strut = max(abs(x-0.571)-0.02,max(abs(y-0.668)-0.103,abs(z+0.626*y-0.61)-0.049));
        float cap = max(abs(x-0.977)-0.015,max(abs(y-0.794+0.24*(z-0.24))-0.059,abs(z-0.239)-0.126));
        wing = min(wing,min(cap,strut));
    }
    if (r<0.36) {
        float lip = abs(y-0.642-0.038*x*x+0.361*(z-0.136))-0.016;
        wing = max(max(lip,abs(z-0.136-0.114*x*x)-0.087),x-0.896);
    }
    if (r>0.81) {
        float vane = abs(x-0.759+0.198*(y-0.621))-0.022;
        wing = max(max(vane,y-0.652-0.33*z),max(abs(z-0.405)-0.221,0.529-y));
    }
    float stalk = max(abs(z-2.082)-0.03,max(abs(x-0.818)-0.12,abs(y-0.656-0.41*(x-0.818))-0.018));
    vec3 mirrorPos = vec3(x-0.991,y-0.718-0.103*(x-0.99),z-2.049);
    float mirror = (length(mirrorPos*vec3(0.459,1.0,0.561))-0.047);
    wing = min(wing,min(mirror,stalk));
    return vec4(shell,canopy,tyre,wing);
}
float surfaceDist(vec3 p, float r) {
    vec4 d = coachwork(p,r);
    return min(min(d.x,d.y),min(d.z,d.w));
}
vec3 bodyNormal(vec3 p, float r) {
    vec2 e = vec2(0.004,-0.004);
    vec3 n = e.xyy*surfaceDist(p+e.xyy,r)+e.yyx*surfaceDist(p+e.yyx,r);
    n += e.yxy*surfaceDist(p+e.yxy,r)+e.xxx*surfaceDist(p+e.xxx,r);
    return n/max(0.0000001,length(n));
}
// Reflect long cyan rails, magenta shopfronts and overhead lights in the
// lacquer. Sweep the light sources past the car in road coordinates.
vec3 studio(vec3 p, vec3 d, float pulse) {
    vec3 rim = mix(vec3(0.011,0.86,1.98),vec3(2.39,0.008,0.462),smoothstep(-0.48,0.38,d.x));
    float stripe = d.y+0.126*d.z+0.092*p.y;
    float rail = 0.35*glow(stripe+0.087,0.056)+1.66*glow(stripe-0.224,0.031);
    float high = glow(d.y-0.73+0.18*d.x,0.051);
    float spec = glow(sin(5.26*d.z+1.45*p.z+2.55*p.x+1.42*pulse),0.23);
    float window = 0.044+0.086*spec+0.15*high;
    vec3 sky = mix(vec3(0.001,0.003,0.01),vec3(0.056,0.011,0.121),smoothstep(0.07,0.89,d.y));
    sky += vec3(0.21,0.151,0.162)*glow(d.z-0.61,0.118)*sat(d.y);
    vec3 strip = vec3(3.28,2.71,2.56)*high*spec*sq(sat(0.65+0.33*pulse));
    // Use the actual passing signs and gantries as a second reflection
    // lobe. Fold rear-facing rays onto the matching side of the avenue.
    vec2 sampleUV = vec2(0.5,0.563)+vec2(0.435*d.x,0.371*abs(d.y))+vec2(0.027*p.x,0.017*p.z);
    vec2 hit = clamp(sampleUV,vec2(0.012),vec2(0.988))*resolution;
    vec2 lobe = vec2(0.0042,0.0031)*resolution;
    vec3 signs = sampleScene(hit)*0.46;
    signs += (sampleScene(hit+lobe)+sampleScene(hit-lobe))*0.27;
    float top = smoothstep(-0.47,0.12,d.y);
    vec3 railLight = rim*(window+rail)*(0.14+0.61*abs(d.x));
    // Hard highlights travel along the clear coat as each streetlamp passes.
    float zenith = d.y-0.81+0.17*d.x+0.056*p.z;
    float beam = glow(zenith,0.024)*glow(d.z+0.32*p.x-0.61*pulse,0.25);
    vec3 sodium = vec3(4.37,2.41,1.04)*beam*(0.42+0.58*sat(pulse+0.25));
    vec3 city = signs/(vec3(1.0)+signs*0.27);
    return sky+railLight+strip+top*city*0.81+sodium;
}
vec3 wheelPaint(vec3 p, vec3 n, vec3 env, float a) {
    vec2 uv = vec2(abs(p.z-1.75)-1.09,p.y-0.271);
    float radius = length(uv);
    float band = abs(n.x);
    float angle = angleOf(uv);
    // Alternating swept spokes show through a polished rim. Average the
    // highlights at subpixel widths to keep distant wheels quiet.
    float phase = 7.0*angle+radius*8.3+6.2831853*37.0*fract(time);
    float spoke = abs(abs(sin(phase))-0.31);
    float line = mix(ink(spoke-0.161,0.1+a*5.0),0.24,smoothstep(0.013,0.05,a));
    vec3 side = mix(vec3(0.006,0.24,0.74),vec3(0.75,0.012,0.137),step(0.0,p.x));
    float shine = 0.27+0.71*sq(0.51+0.49*sin(angle*2.0));
    vec3 alloy = vec3(0.006,0.008,0.018)+side*0.049;
    alloy += vec3(0.219,0.161,0.217)*line*shine;
    alloy += vec3(1.05,0.091,0.021)*ink(length((uv-vec2(0.107,0.0))*vec2(2.0,0.84))-0.07,a)*(1.0-line);
    alloy += (side+vec3(0.492,0.421,0.41))*shine*(glow(radius-0.181,0.005)+0.61*glow(radius-0.055,0.007));
    alloy += vec3(0.471,0.217,0.059)*ink(radius-0.021,a);
    float tyreGroove = abs(fract((abs(p.x)-0.833)*16.0+0.5)-0.5);
    float tread = smoothstep(0.051,0.187,tyreGroove);
    // Resolve directional wet tread only on the nearest tyres.
    float tyreAngle = angleOf(vec2(p.z-1.75-1.09*sign(p.z-1.75),p.y-0.271));
    float channel = sin(19.0*tyreAngle+31.0*abs(abs(p.x)-0.833)+6.2831853*49.0*fract(time));
    float detail = 1.0-smoothstep(0.007,0.023,a);
    tread *= 1.0-0.78*detail*glow(channel,0.31);
    alloy += vec3(0.73,0.79,1.0)*detail*glow(radius-0.067,0.004)*glow(sin(phase),0.34);
    vec3 rubber = (vec3(0.006,0.006,0.011)+env*(0.026+0.019*sq(sin(98.0*p.x))))*(0.31+0.69*tread);
    rubber += side*0.066*glow(radius-0.22,0.007)*band;
    return mix(rubber,alloy,ink(radius-0.193,a)*smoothstep(0.48,0.97,band))*smoothstep(-0.05,0.196,p.y);
}
vec3 finishCar(vec3 p, vec3 n, vec3 rd, float a, float r, float pulse) {
    vec4 parts = coachwork(p,r);
    float d = min(min(parts.x,parts.y),min(parts.z,parts.w));
    vec3 v0 = reflect(rd, n);
    if (d==parts.z) { return wheelPaint(p,n,studio(p,v0,pulse),a); }
    vec3 beads = carRainBeads(p, n, a);
    vec3 wetN = normalize(n + vec3(beads.x, 0.0, beads.y) * 0.42);
    vec3 v = reflect(rd, wetN);
    vec3 env = studio(p,v,pulse);
    float x = abs(p.x);
    float y = p.y;
    float z = p.z;
    float grazing = sq(1.0-sat(-dot(wetN,rd)));
    vec3 tint = paintLight(r);
    vec3 base = vec3(0.247,0.0015,0.003);
    if (r<0.36) { base = vec3(0.002,0.052,0.176); }
    if (r>0.81) { base = vec3(0.092,0.043,0.202); }
    float light = 0.097+0.673*sat(wetN.y)+0.146*sq(wetN.x);
    // Separate the lacquer's sharp source from colour scattered in the paint.
    float fresnel = 0.047+0.953*grazing*grazing*sqrt(grazing);
    float metallic = 0.027+0.095*sq(wetN.y);
    vec3 pigment = base*(0.63+0.69*light);
    vec3 coat = pigment*(vec3(light)+env*0.43)*(1.0-fresnel)+env*(fresnel+metallic);
    // Wet rain-bead micro-glints catching passing neon & overhead lights on drenched panels.
    coat += (vec3(0.15, 0.17, 0.25) + env * 1.15) * beads.z * (0.48 + 0.62 * rain);
    // Passing light sweeps down the two ridges of the engine cover.
    float ridge = x-0.489-0.171*z+0.16*sq(z);
    float fold = glow(ridge,0.018)*sat(n.y)*ink(z-1.042,a);
    coat += (vec3(0.14,0.18,0.23)+env*0.58)*fold;
    float rimBand = glow(v.y-0.096*v.x+0.31-0.114*z,0.028);
    vec3 rimTint = mix(vec3(0.12,0.7,1.0),vec3(1.0,0.13,0.34),sat(0.5+v.x));
    coat += rimTint*rimBand*(0.073+0.36*grazing)*sat(y*3.1);
    coat += vec3(0.026,0.047,0.097)*grazing;
    // Flakes under the clear coat follow the body, not the camera.
    vec2 flakeUV = vec2(p.x+p.y*0.61,p.z-p.y*0.82)*132.0;
    float flake = hashCell(ivec2(floor(flakeUV)));
    float paintAA = 1.0-smoothstep(0.003,0.012,a);
    coat *= 1.0+0.39*(flake-0.5)*paintAA;
    coat += vec3(0.63,0.42,0.56)*smoothstep(0.95,1.0,flake)*paintAA*sat(env.r+env.b);
    float stripe = abs(x-0.112);
    if (r>0.36 && r<0.82) {
        float tape = ink(stripe-0.052,a)+0.39*glow(stripe-0.071,0.006);
        coat += vec3(0.199,0.146,0.186)*tape*sat(n.y);
    }
    if (d==parts.w) {
        float edge = glow(y+0.16*z-0.761-0.069*x*x,0.009);
        vec3 trim = vec3(0.003,0.002,0.006)+0.24*env+0.043*base+tint*edge*0.164;
        if (z>1.86) {
            trim += tint*glow(y-0.716,0.008)*0.116;
        } else {
            trim += vec3(1.9,0.017,0.066)*edge*ink(x-0.195,a);
        }
        return trim;
    }
    if (d==parts.y) {
        // The backlight rolls away from the centreline, leaving painted
        // buttresses at the base and a thin bright surround at the roof.
        float rear = fillet(x-0.58+0.092*z,max(z-1.23+0.22*x*x,0.382+0.41*x*x-z),0.127);
        float side = max(0.526-x,max(0.804+1.84*(y-0.591)-z,z-2.543+1.43*(y-0.55)));
        float quarter = fillet(side,max(0.619-y-0.04*(z-1.0),y-0.839+0.136*sq(z-1.62)),0.064);
        float windshield = fillet(1.93+0.29*x*x-z,x-0.592,0.112);
        float glass = min(min(rear,quarter),windshield);
        float louver = abs(fract(9.0*z+0.762*x*x)-0.5);
        vec3 smoked = vec3(0.001,0.002,0.009)+env*(0.094+0.27*grazing);
        if (rear<0.0) {
            // The louvre edges stand away from a second, reflected light bar.
            float slat = ink(louver-0.29,0.08+2.5*a);
            float echo = glow(z-0.72+0.51*x*x-0.29*rd.y,0.022);
            smoked *= 0.09+0.63*slat;
            smoked += vec3(0.56,0.004,0.026)*echo*slat;
            smoked += vec3(0.26,0.34,0.48)*glow(louver-0.35,0.042)*glow(v.z+pulse*0.47,0.28);
            smoked += (vec3(0.095,0.108,0.165)+0.105*tint)*glow(louver-0.294,0.052)*(0.78+0.19*pulse);
            smoked += (vec3(0.24, 0.28, 0.38) + env * 0.55) * beads.z * slat * 0.55;
        }
        smoked *= 1.0-0.93*ink(abs(z-1.38+0.47*y)-0.039,a)*ink(quarter,a);
        coat = mix(coat,smoked,ink(glass,a));
        coat *= 1.0-0.89*glow(glass-0.017,0.007);
        coat += tint*0.151*glow(glass,0.006);
        return coat;
    }
    float wheel = length(vec2(abs(z-1.75)-1.09,y-0.271));
    float line = y-0.409+0.029*z-0.043*sq(z-1.77);
    float scoop = fillet(max(1.03-z,z-1.664+0.533*(y-0.152)),max(0.174-y,line+0.009+0.273*(z-1.12)),0.077);
    float skirt = max(abs(z-1.783)-0.719,abs(y-0.155-0.018*sq(z-1.72))-0.004);
    float groove = fillet(abs(z-1.798+0.132*(y-0.42))-0.568,abs(y-0.349)-0.177,0.131);
    float flank = smoothstep(0.67,0.93,x);
    coat *= 1.0-flank*(0.892*glow(groove,0.006)+0.16*glow(line+0.057,0.022));
    vec3 carbonIntake = vec3(0.003,0.002,0.009)+0.022*tint*sq(sin(y*78.0));
    float intake = ink(scoop,a)*flank;
    float vanes = abs(fract(23.0*(y+0.13*z))-0.5);
    carbonIntake += 0.15*env*glow(vanes-0.18,0.064)*(1.0-smoothstep(0.009,0.023,a));
    coat = mix(coat,carbonIntake,intake);
    coat += rimTint*flank*(0.28*glow(line-0.074,0.005)+0.18*glow(groove+0.009,0.004))*sat(n.y+0.29);
    coat += flank*tint*(0.114*glow(skirt,0.006)+0.097*glow(line,0.013)+0.062*glow(scoop,0.006));
    coat += flank*vec3(0.22,0.13,0.261)*glow(wheel-0.332,0.006);
    float handle = box(vec2(z-1.392,y-0.438),vec2(0.095,0.009));
    coat += flank*vec3(0.342,0.21,0.12)*ink(handle,a);
    if (z>2.42) {
        float lamp = fillet(abs(x-0.681)-0.108,abs(z-3.22+0.47*(x-0.71))-0.047,0.046);
        coat += vec3(1.72,2.61,3.48)*ink(lamp,a)*sat(n.y);
        float slot = max(abs(z-2.93)-0.164,abs(x-0.43)-0.086);
        coat *= 1.0-0.84*ink(slot,a)*step(0.193,fract(z*16.0))*sat(n.y);
    }
    if (z<0.34) {
        float back = 1.0-smoothstep(0.187,0.336,z);
        float arc = y-0.456-0.121*x*x+0.038*sq(sq(x));
        float tail = box(vec2(x,arc),vec2(0.784,0.012+0.019*x))-0.051;
        if (r<0.36) { tail = box(vec2(x,arc),vec2(0.769,0.032))-0.053; }
        float diffuser = max(y-0.281-0.041*x,x-0.726+0.29*y);
        float fins = abs(fract((x-0.47*x*(y-0.139))*7.3)-0.5);
        vec3 carbon = vec3(0.004,0.003,0.011)+tint*(0.003+0.046*glow(fins,0.061));
        vec3 panel = mix(coat,carbon,ink(diffuser,a));
        panel += vec3(0.16,0.14,0.253)*glow(fins,0.061)*ink(diffuser,a);
        panel *= 1.0-0.85*glow(max(y-0.394,x-0.207+0.14*y),0.006);
        vec3 lensGlass = vec3(0.004,0.0006,0.006)+env*(0.038+0.19*fresnel);
        float prism = sin(165.0*(x+0.36*arc));
        float flutes = (1.0-smoothstep(0.005,0.023,a))*sq(prism);
        lensGlass += vec3(0.127,0.001,0.011)*flutes*glow(arc,0.052)*smoothstep(0.41,0.57,x);
        panel = mix(panel,lensGlass,ink(tail,a));
        panel += vec3(0.29,0.16,0.23)*glow(tail-0.011,0.004)*smoothstep(-0.071,0.064,arc);
        panel += tint*(0.083*glow(diffuser,0.008)+0.079*glow(tail,0.008));
        float slot = box(vec2(x-0.753,y-0.322),vec2(0.08,0.041))-0.016;
        panel *= 1.0-0.93*ink(slot,a);
        panel += 0.054*tint*ink(slot,a)*sq(sin(94.0*y));
        float pipe = length(vec2(x-0.558,y-0.227));
        panel = mix(panel,vec3(0.002,0.003,0.006),ink(pipe-0.059,a));
        panel += vec3(0.61,0.45,0.48)*glow(pipe-0.053,0.007)*(0.66+0.34*sin(54.0*y));
        float bore = ink(pipe-0.044,a);
        float hot = sq(sq(sat(pulse)));
        float nozzle = 0.42+0.58*sq(sin(127.0*y+57.0*x));
        panel += vec3(0.027,0.21,1.21)*bore*hot*nozzle;
        panel += vec3(0.76,1.43,2.24)*hot*glow(pipe,0.016);
        panel += vec3(0.18,0.117,0.068)*glow(pipe-0.039,0.004);
        float plate = box(vec2(x,y-0.343),vec2(0.118,0.032));
        float stencil = smoothstep(-0.41,0.47,sin(149.0*p.x)*sin(53.0*p.x+0.89));
        float mark = stencil*ink(plate+0.011,a)*(1.0-smoothstep(0.009,0.021,a));
        panel += vec3(0.117,0.178,0.221)*ink(plate,a)*(0.87-0.69*mark);
        panel += vec3(0.171,0.189,0.238)*glow(plate,0.004);
        float diode = max(abs(arc)-0.009,x-0.811);
        float hook = abs(abs(arc)-0.031-0.051*(x-0.645))-0.009;
        diode = min(diode,fillet(hook,abs(x-0.663)-0.147,0.015));
        diode = min(diode,max(abs(x-0.809)-0.006,abs(arc)-0.039));
        if (r<0.36) {
            float pair = abs(abs(x-0.654)-0.104);
            diode = abs(length(vec2(pair,arc))-0.059)-0.013;
        }
        if (r>0.81) {
            float blade = abs(fract((x+0.516*y)*10.0)-0.5);
            diode = max(max(abs(x-0.648)-0.177,abs(arc)-0.058),0.091*(blade-0.205));
        }
        float lit = 0.143+0.857*smoothstep(0.214,0.56,x);
        vec3 red = mix(vec3(3.98,0.006,0.035),vec3(4.61,0.018,0.204),r);
        float lamp = ink(diode,a);
        float slatBar = mix(1.0, 0.68 + 0.32 * smoothstep(-0.25, 0.45, sin(arc * 240.0)), 1.0 - smoothstep(0.006, 0.022, a));
        float emitter = (0.63+0.37*flutes)*sat(1.1-0.33*pulse)*slatBar;
        panel += lit*red*(0.55*glow(diode,0.008)+0.056*glow(diode,0.049));
        panel += vec3(4.85,0.39,0.089)*lit*lamp*emitter;
        panel += vec3(0.86,0.12,0.045)*lit*glow(diode+0.007,0.003)*emitter;
        // Warm crimson tail-bar spill reflected onto the wet diffuser and rear bumper valance.
        panel += vec3(0.68,0.018,0.032)*lit*glow(arc+0.14,0.11)*(0.25+0.75*rain)*sat(1.0-ink(tail,a));
        coat = mix(coat,panel,back);
    }
    return coat*(0.43+0.57*smoothstep(0.04,0.219,y));
}
// Start a ray at the tail plane and clip it to the car. A second eye
// below the tarmac resolves the underside and wheel contacts in puddles.
// Paint in rgb, coverage in alpha.
vec4 marchCoupe(vec3 origin, vec3 ray, float start, float stop, float a, float r, float pulse, float gloss) {
    if (start>stop) { return vec4(0.0); }
    float invLength = inversesqrt(dot(ray,ray));
    float at = start;
    float closest = 12.0;
    float best = at;
    float width = clamp(a*0.74,0.002,0.039);
    for (int j = 0; j<34; j++) {
        float h = surfaceDist(origin+ray*at,r);
        if (h<closest) {
            best = at;
            closest = h;
        }
        if (h<min(0.0018,width*0.41)) { break; }
        at += max(0.003,0.82*h)*invLength;
        if (at>stop) { break; }
    }
    if (closest>width+0.002) { return vec4(0.0); }
    vec3 pos = origin+best*ray;
    vec3 normal = bodyNormal(pos,r);
    float coverage = 1.0-smoothstep(0.0018,width+0.002,closest);
    vec3 paint = finishCar(pos,normal,ray*invLength,min(0.051,a),r,pulse);
    return vec4(paint*gloss,coverage);
}

vec2 clipSpan(vec3 origin, vec3 ray) {
    vec3 inv = mix(vec3(-1.0),vec3(1.0),step(vec3(0.0),ray))/max(abs(ray),vec3(0.000001));
    vec3 lo = (vec3(-1.121,-0.024,0.0)-origin)*inv;
    vec3 hi = (vec3(1.121,1.026,3.57)-origin)*inv;
    vec3 entryT = min(lo,hi);
    vec3 exitT = max(lo,hi);
    float firstT = max(0.0,max(max(entryT.x,entryT.y),entryT.z));
    float lastT = min(min(exitT.x,exitT.y),exitT.z);
    return vec2(firstT,lastT);
}

vec2 tailSpan(vec3 origin, vec3 ray) {
    vec2 inv = mix(vec2(-1.0),vec2(1.0),step(vec2(0.0),ray.xy))/max(abs(ray.xy),vec2(0.00001));
    vec2 nearPlane = (vec2(-1.121,-0.024)-origin.xy)*inv;
    vec2 farPlane = (vec2(1.121,1.026)-origin.xy)*inv;
    vec2 enter = min(nearPlane,farPlane);
    vec2 leave = max(nearPlane,farPlane);
    float start = max(0.0,max(enter.x,enter.y));
    float stop = min(3.57,min(leave.x,leave.y));
    return vec2(start,stop);
}
vec4 draw(vec2 pixel) {
    float t = 6.2831853*fract(time);
    float turn = bend(t);
    float camera = avenue(t);
    float look = sight(t);
    vec2 p = spin(view(pixel),bank(t))-vec2(0.0,horizon());
    float rayX = p.x+look;
    // Express a sightline in the banked road frame. The two axial
    // charts share the same facade addresses at the side windows.
    vec3 shift = vec3(0.0);
    vec3 streetRay = vec3(rayX,p.y,1.0);
    float heading = 1.0;
    float axial = 1.0;
    if (rigChanged()) {
        vec3 rightAxis = vec3(1.0,0.0,0.0);
        vec3 upAxis = vec3(0.0,1.0,0.0);
        vec3 aheadAxis = vec3(0.0,0.0,1.0);
        shift = rigOrigin(shift,rightAxis,upAxis,aheadAxis,0.36);
        camera += shift.x;
        vec2 filmUV = spin(view(pixel)*rigFov(),bank(t));
        streetRay = rigDirection(vec3(filmUV.x+look,filmUV.y-horizon(),1.0),rightAxis,upAxis,aheadAxis);
        if (streetRay.z<0.0) { heading = -1.0; }
        axial = max(0.0001,abs(streetRay.z));
        rayX = streetRay.x/axial;
        p = vec2(rayX-look,streetRay.y/axial);
    }
    float m = mile()+shift.z;
    float aa = scaleView();
    if (rigChanged()) { aa *= rigFov()/axial; }
    float coverage = max(rigCoverage(),smoothstep(0.0,0.037,length(shift)));
    vec3 c = texelFetch(sceneTex,ivec2(pixel),0).rgb;
    float z = (0.3+shift.y)/max(-p.y,0.0005);
    float x = (rayX-centre(z,turn))*z+camera;
    float a = aa*z;
    vec2 asphalt = vec2(x,heading*z+m);
    float wet = aggregate(asphalt*vec2(32.0,9.0),162.0);
    float seam = abs(x)-0.91;
    float slope = 0.0;
    if (p.y<0.0) {
        float n = aggregate(asphalt*vec2(13.0,39.0),702.0);
        slope = n-0.5;
        // Deep puddles still the short capillary waves while catching concentric
        // raindrop impact rings and sharp reflections of the skyline.
        float pool = smoothstep(0.32,0.72,aggregate(asphalt*vec2(7.0,4.0),360.0)+0.29*(wet-0.5));
        float filmDepth = pool*rain;
        vec3 rip = rainRipples(asphalt, fract(time), a);
        vec2 ripple = vec2((wet-0.5)*0.021,0.168*(n-0.5))*(1.0-0.82*filmDepth);
        ripple += rip.xy * (0.019 * filmDepth);
        vec2 hit = pixel+spin(vec2(ripple.x,-2.0*p.y+ripple.y*sat(-9.0*p.y)),-bank(t))/aa;
        float inFrame = 1.0;
        if (rigChanged()) {
            vec3 echoRay = vec3(streetRay.x,-streetRay.y,-streetRay.z);
            echoRay += vec3(ripple.x,ripple.y*sat(-9.0*p.y),0.0);
            vec3 film = viewMatrix[0].xyz*echoRay.x+viewMatrix[1].xyz*echoRay.y+viewMatrix[2].xyz*echoRay.z;
            vec2 chart = film.xy/max(0.01,-film.z)+vec2(-look,horizon());
            hit = 0.5*resolution+spin(chart,-bank(t))/(rigFov()*scaleView());
            vec2 margin = min(hit/resolution,vec2(1.0)-hit/resolution);
            inFrame = mix(1.0,smoothstep(0.0,0.032,min(margin.x,margin.y))*smoothstep(0.0,0.04,-film.z),rigCoverage());
            hit = clamp(hit,-resolution,2.0*resolution);
        }
        vec3 reflection = 0.51*sampleScene(hit);
        float spread = 0.011*sat(-p.y*6.0)/aa;
        reflection += 0.245*(sampleScene(hit+vec2(0.0,spread))+sampleScene(hit-vec2(0.0,spread)));
        if (inFrame<1.0) {
            // Use the lacquer's environment lobe for reflected rays
            // outside the image instead of extending the viewport edge.
            vec3 echoDir = normalize(vec3(streetRay.x+ripple.x,-streetRay.y+ripple.y*sat(-9.0*p.y),streetRay.z));
            vec3 environment = studio(vec3(0.5+0.5*sin(3.14159265*x),0.0,0.5-0.5*cos(3.14159265*asphalt.y)),echoDir,cos(3.14159265*asphalt.y));
            reflection = mix(environment,reflection,inFrame);
        }
        float tracks = glow(abs(abs(fract(x*1.65+0.5)-0.5)-0.202),0.071);
        // Break the bright solar path into rippled patches of clear water with darker wet tarmac grain.
        float coat = (0.064+0.48*wet+0.15*tracks)*(0.22+0.84*rain);
        float breakUp = aggregate(asphalt*vec2(66.0,102.0),1836.0);
        float rim = 4.0*pool*(1.0-pool);
        float glint = smoothstep(0.70,0.96,breakUp)*(1.0-smoothstep(0.0028,0.0095,a));
        coat *= (0.24+0.78*breakUp)*(0.66+1.26*filmDepth)+glint*(0.32+0.72*rim);
        coat *= 0.78+0.45*sq(sat(1.0+p.y));
        vec3 road = vec3(0.002,0.002,0.009)+reflection*coat;
        // Neon-lit concentric raindrop ripple crests shimmering on slick puddles.
        vec3 ripLight = reflection * 1.26 + signHue(0.46 + 0.5 * sign(x)) * 0.073;
        road += ripLight * rip.z * (sq(filmDepth)) * (0.45 + 0.55 * neon) * 0.32;
        float d = abs(abs(x)-0.31);
        float dash = ink(d-0.016,a)*ink(abs(fract((heading*z+m)*0.5)-0.5)-0.2,a);
        float railLine = abs(abs(x)-0.726);
        float railPair = min(railLine,abs(railLine-0.028));
        vec3 railColor = signHue(0.46+0.5*sign(x));
        float cadence = 0.5+0.5*cos((heading*z+m)*6.2831853);
        float shine = (0.42+0.79*neon)*(0.41+wet);
        road += railColor*shine*(0.094*glow(railPair,0.062)+0.41*ink(railPair-0.004,a));
        float along = min(abs(fract(2.0*x)-0.5),abs(fract((heading*z+m)*2.0)-0.5));
        float grid = glow(along,0.012+0.27*a);
        road += mix(vec3(0.086,0.002,0.256),vec3(0.211,0.002,0.088),cadence)*grid*shine*(1.0-smoothstep(2.2,6.6,z));
        road += vec3(0.048,0.294,0.61)*(dash+ink(abs(seam+0.059)-0.008,a))*(0.17+wet);
        road += vec3(0.63,0.068,0.229)*glow(x,0.42)*wet*sq(sat(z*0.153))*neon;
        // Wet rumble strips and a start line anchored beneath the timing gate.
        float kerb = ink(abs(abs(x)-0.774)-0.054,a);
        float block = smoothstep(-a*15.0,a*15.0,sin(12.56637*(heading*z+m)));
        vec3 strips = mix(vec3(0.71,0.007,0.059),vec3(0.61,0.63,0.82),block);
        road = mix(road,strips*(0.28+0.54*wet)+reflection*0.107,kerb*0.82);
        float line = 90.0*(fract((heading*z+m)/90.0+0.5)-0.5);
        float square = floor(x*12.0)+floor(line*12.0);
        float check = step(0.5,fract(0.5*square));
        float stripe = ink(abs(line)-0.166,1.4*a)*ink(abs(x)-0.713,a);
        road = mix(road,vec3(0.72,0.79,1.0)*check*(0.49+0.39*wet)+0.19*reflection,stripe*0.74);
        float onTrack = ink(abs(x)-0.916,a)*(1.0-smoothstep(14.0,32.0,z));
        if (rigChanged()) {
            // A wet service walk fills the space from the crash rail to
            // the shops. It meets the facade at the same ground depth.
            float curb = abs(x)-0.916;
            vec3 edgeLight = signHue(0.5+0.4*sign(x));
            vec2 slab = abs(fract(asphalt*vec2(13.0,4.0))-vec2(0.5));
            float drain = ink(abs(curb-0.073)-0.027,a)*ink(slab.y-0.26,4.0*a);
            vec3 walk = vec3(0.019,0.013,0.046)*(0.5+wet)+reflection*(0.034+0.155*pool);
            walk *= 1.0-0.34*smoothstep(0.41,0.49,max(slab.x,slab.y));
            walk += edgeLight*(0.58*glow(curb,0.085)+0.068*glow(curb-0.264,0.019))*(0.37+wet);
            walk *= 1.0-0.78*drain;
            float clearance = ink(curb-0.344,a*1.1);
            if (abs(camera)>1.26) {
                float firstWall = 96.0;
                for (int row = 0; row<3; row++) {
                    float facade = 1.26+0.52*float(row);
                    firstWall = min(firstWall,min(intercept(rayX,facade-camera,turn),intercept(rayX,-facade-camera,turn)));
                }
                clearance = ink(z-firstWall,max(0.001,a*1.1));
                onTrack *= clearance;
            }
            c = mix(c,walk,coverage*clearance*(1.0-smoothstep(14.0,32.0,z)));
        }
        c = mix(c,road,onTrack);
    }
    float leftZ = intercept(rayX,-0.91-camera,turn);
    float rightZ = intercept(rayX,0.91-camera,turn);
    float vz = min(leftZ,rightZ);
    float side = 2.0*step(rightZ,leftZ)-1.0;
    vec2 wall = vec2(heading*vz+m,p.y*vz+shift.y);
    float d = wall.y+0.167;
    float sideFade = 1.0-smoothstep(12.0,28.0,vz);
    float barrier = ink(d,aa*vz)*ink(-wall.y-0.30,aa*vz);
    if (barrier>0.0 && vz<28.0) {
        vec3 carbon = vec3(0.006,0.002,0.018)+vec3(0.023,0.012,0.058)*aggregate(wall.yx*vec2(58.0,10.0),180.0);
        carbon += vec3(1.49,0.175,0.184)*ink(box(vec2(fract(wall.x)-0.5,d+0.036),vec2(0.078,0.009)),vz*aa);
        float runner = abs(fract(1.5*wall.x+abs(d+0.087)*6.7)-0.5);
        carbon += signHue(0.5+0.4*side)*ink(runner-0.094,3.0*vz*aa)*ink(abs(d+0.087)-0.026,vz*aa)*0.34;
        c = mix(c,carbon,barrier*sideFade);
    }
    c += signHue(0.5+0.4*side)*(0.98*glow(d,0.004)+0.099*glow(d,0.037)+0.38*glow(d+0.012,0.0024))*sideFade;
    // The outside cars trade places on independent clocks. They leave room
    // at the apex and tuck back towards the racing line on the straight.
    float hero = 0.638+0.63*traffic+0.059*cos(4.0*t+0.72)-0.036*sq(sat(sin(t-0.35)));
    float leftGap = leftRacer(t);
    float rightGap = rightRacer(t);
    // Break depth ties in a stable order, even when scrubbing a pass.
    float centreRank = 3.0+step(hero,leftGap)+step(hero,rightGap);
    float leftRank = 4.0-step(hero,leftGap)+step(leftGap,rightGap);
    float contact = (0.276-0.3)/0.185;
    for (int j = 0; j<6; j++) {
        float k = float(j);
        if (heading<0.0) { k = 5.0-k; }
        float depth = 12.8-3.13*k+0.85*sin(t*2.0+2.1*k);
        float lane = 0.49*sin(2.0*t+2.73*k);
        float r = rnd(4.0+k);
        float steering = 0.09*cos(2.0*t+2.73*k);
        if (k>=3.0) {
            float sideCar = 1.0;
            depth = rightGap;
            if (k==leftRank) {
                sideCar = -1.0;
                depth = leftGap;
            }
            float merge = smoothstep(2.68,4.68,depth);
            lane = sideCar*(0.614-0.341*merge)+0.031*sin(5.0*t+sideCar);
            steering = 0.134*cos(3.0*t+sideCar);
            r = 0.606+0.312*sideCar;
            if (k==centreRank) {
                depth = hero;
                lane = racingLine(t);
                steering = 0.86*(racingLine(t+0.068)-racingLine(t-0.068))+0.111*turn;
                r = 0.637;
            }
        }
        float tail = depth;
        float curve = centre(tail,turn);
        float tangent = curve*(1.0+3.2/(3.2+tail))+0.72*steering;
        depth -= shift.z;
        // Clip the entire car as its tail crosses the eye. Overlap the
        // two projections, keeping the wheel and ground passes shared.
        float axleDepth = depth*heading;
        if (axleDepth< -0.86 || axleDepth>15.5) { continue; }
        float nearCar = 0.0;
        if (rigChanged()) {
            nearCar = 1.0-smoothstep(0.2,0.39,depth);
            // Only the clipped ray can reach the roof above the rear
            // projection or the far flank when travelling off the road.
            nearCar = max(nearCar,smoothstep(0.025,0.12,max(abs(shift.y),abs(shift.x))));
            if (heading<0.0) { nearCar = 1.0; }
        }
        float alpha = 1.0-smoothstep(11.0,15.5,axleDepth);
        vec2 q = vec2(rayX*axleDepth+camera-lane-curve*tail,p.y*axleDepth+0.276+shift.y)/0.185;
        float slip = 0.0;
        vec2 lens = vec2(0.0);
        float shrink = 0.0;
        float extension = 0.0;
        if (nearCar<1.0) {
            float axis = centre(depth,turn);
            if (shift.z!=0.0) { axis = curve*tail/depth; }
            q = vec2((rayX-axis)*depth+camera-lane,p.y*depth+0.276+shift.y)/0.185;
            slip = axis*3.2/(3.2+depth)+(camera-lane)/depth+0.72*steering;
            if (shift.z!=0.0) { slip = tangent-axis+(camera-lane)/depth; }
            shrink = depth/(depth+0.654);
            lens = vec2(slip,0.185/depth);
            extension = 3.52*abs(slip)*shrink;
        }
        // A descending ray can hit the roof before it reaches the tail plane.
        float roofReach = 0.0;
        if (rigChanged()) { roofReach = 3.57*max(0.0,-p.y); }
        if (nearCar==0.0 && (abs(q.x)>3.46 || q.y>1.74+roofReach || alpha<0.0001)) { continue; }
        float approachLight = cos(3.14159265*(m+depth));
        float pixelWidth = aa*abs(depth)/0.185;
        vec3 origin = vec3(camera-lane-curve*tail+depth*tangent,0.3+shift.y,-depth)/0.185;
        vec3 sightline = streetRay;
        sightline.x -= tangent*streetRay.z;
        float carAA = 0.0;
        if (nearCar>0.0) { carAA = scaleView()*rigFov()*max(0.12,length(origin-vec3(0.0,0.47,1.77))); }
        float below = contact-q.y;
        float rx = abs(q.x);
        bool mirrors = nearCar>0.0 && streetRay.y<0.0 && origin.y>0.0;
        bool echoes = nearCar<1.0 && below> -1.622*(1.0-shrink) && below<1.29 && rx<1.27+extension;
        bool shows = nearCar<1.0 && below<0.15 && rx<1.23+extension && q.y<1.0+roofReach;
        vec2 mirrored = q;
        float blur = 0.0;
        float clarity = 0.0;
        float echo = 0.0;
        if (echoes) {
            // A virtual car below the road shares the original wheel contacts.
            // Long ripples bend the reflected body, shorter waves split its lights.
            float distanceFade = smoothstep(0.0,0.86,max(below,0.47*extension*smoothstep(0.87,1.41,rx)));
            float puddle = smoothstep(0.1,0.76,wet);
            float jitter = (0.73+0.55*rain)*(0.39+0.99*(1.0-puddle))*distanceFade;
            float rippleY = aggregate(asphalt*vec2(24.0,84.0),1512.0)-0.5;
            vec2 corrugation = vec2(0.071*(wet-0.5)+0.033*rippleY,0.177*slope+0.12*rippleY);
            mirrored = vec2(q.x,contact+below)+jitter*corrugation;
            blur = pixelWidth+distanceFade*(0.008+0.031*(1.0-puddle));
            float fresnel = 0.42+0.14*sat((depth-1.0)*0.39)+0.42*puddle;
            clarity = (0.71+0.29*rain)*fresnel*(1.0-0.31*distanceFade);
            float fade = ink(rx-1.16-extension,0.109)*ink(below-1.04,0.25);
            float layer = (0.52+0.35*puddle+0.116*rain)*(1.0-0.27*smoothstep(0.89,1.32,rx));
            echo = alpha*layer*fade;
        }
        // Integrate the bright filaments and the thin aerofoil in car
        // space. A single wide footprint suffices for distant traffic.
        vec2 offset = vec2(0.241,0.269)*pixelWidth*(1.0-smoothstep(4.1,5.4,depth));
        // The road and the air each show the car, by the projection of its tail
        // and by the clipped ray. One search and one paint serve all five views.
        // Direct3D would write out a loop whose length it knows.
        vec4 echoCar = vec4(0.0);
        vec4 leftBody = vec4(0.0);
        vec4 rightBody = vec4(0.0);
        vec4 mirrorCar = vec4(0.0);
        vec4 closeBody = vec4(0.0);
        for (int view = resolution.x<0.0 ? 1 : 0; view<5; view++) {
            if (view==0 && !echoes) { continue; }
            if (view==1 && !shows) { continue; }
            if (view==2 && (!shows || depth>=5.4)) { continue; }
            if (view==3 && !mirrors) { continue; }
            if (view==4 && nearCar<=0.0) { continue; }
            vec3 begin = origin;
            vec3 along = sightline;
            float width = carAA;
            float gloss = 1.0;
            vec2 span = vec2(0.0);
            if (view<3) {
                vec2 at = mirrored;
                float rise = -(1.62162+shift.y/0.185);
                width = blur;
                gloss = clarity;
                if (view>0) {
                    at = q-offset;
                    if (view==2) { at = q+offset; }
                    rise = 1.62162+shift.y/0.185;
                    width = pixelWidth;
                    gloss = 1.0;
                }
                begin = vec3(at.x,at.y+0.12973,0.0);
                along = vec3(at.x*lens.y-lens.x,(begin.y-rise)*lens.y,1.0);
                span = tailSpan(begin,along);
            } else {
                if (view==3) {
                    begin = origin*vec3(1.0,-1.0,1.0);
                    along = sightline*vec3(1.0,-1.0,1.0);
                    along.y += 0.021*slope;
                    width = carAA+0.008;
                    gloss = 0.42+0.42*wet;
                }
                span = clipSpan(begin,along);
            }
            vec4 car = marchCoupe(begin,along,span.x,span.y,width,r,approachLight,gloss);
            if (view==0) { echoCar = car; }
            if (view==1) { leftBody = car; }
            if (view==2) { rightBody = car; }
            if (view==3) { mirrorCar = car; }
            if (view==4) { closeBody = car; }
        }
        vec3 mirror = c;
        if (mirrors) { mirror = mix(c,mix(c,mirrorCar.rgb,mirrorCar.a),alpha*(0.52+0.35*wet+0.116*rain)); }
        if (echoes) { c = mix(c,mix(c,echoCar.rgb,echoCar.a),echo); }
        if (nearCar>0.0) { c = mix(c,mirror,nearCar); }
        if (axleDepth>0.0 && below>0.0) {
            float streak = smoothstep(0.0,0.12,below)*glow(rx-0.654+0.088*slope,0.17+0.106*wet)*exp(-0.78*below);
            c += vec3(1.72,0.002,0.264)*streak*sq(wet)*alpha*(0.12+0.29*rain);
        }
        // The wakes expand behind each wheel and pick up the colour of the
        // underbody. Streaks narrow back to the contact patch at their source.
        if (axleDepth>0.0 && below>0.0 && below<1.68 && axleDepth<5.5) {
            float wake = below/(1.622+below);
            float offset = ((lane-camera)/0.185-2.1*steering)*wake;
            float tread = abs(q.x*(1.0-wake)-offset);
            float plume = glow(tread-0.812,0.096+0.27*wake)*exp(-2.46*below);
            float flick = noise2(vec2(tread*41.0,below*4.0-0.4*sin(13.0*t)+r*21.0)+0.73*unit(t*7.0));
            vec3 sprayLight = mix(vec3(0.46,0.34,0.58),paintLight(r),0.32) + vec3(0.38,0.08,0.16)*exp(-3.4*below);
            float fan = plume*sq(flick)*(0.32+1.18*rain);
            float pop = sq(sq(sat(0.46+0.53*cos(4.0*t+0.72))));
            float thrust = glow(tread-0.568,0.042+0.12*below)*glow(below-0.113,0.206);
            c += alpha*(sprayLight*fan+vec3(0.05,0.414,1.63)*thrust*pop*1.36)*(1.0-smoothstep(0.9,1.68,below));
        }
        // Intersect the ground ray in vehicle coordinates. The shadow and
        // tyre contacts stay under the actual axles through a passing manoeuvre.
        float roadZ = (heading*z-depth)/0.185;
        if (roadZ> -1.71 && roadZ<4.63) {
            float roadX = abs(q.x+roadZ*(q.x*lens.y-slip));
            if (nearCar>0.0) { roadX = abs((rayX*z+camera-lane-curve*tail)/0.185-roadZ*tangent); }
            float atAxle = abs(roadZ-1.75)-1.09;
            float treadMark = box(vec2(roadX-0.833,atAxle),vec2(0.128,0.069));
            float shade = box(vec2(roadX,roadZ-1.75),vec2(0.848,1.527))-0.109;
            float contactAO = ink(treadMark-0.027,0.19);
            float shadow = 0.81*ink(shade,0.427)+0.176*ink(shade,0.128);
            c *= 1.0-alpha*max(0.97*contactAO,shadow);
            float neonPool = glow(shade-0.036,0.136)*ink(roadX-1.16,0.22);
            neonPool += 0.58*glow(roadZ+0.041,0.25)*glow(roadX,0.56);
            c += paintLight(r)*alpha*(0.143+0.054*approachLight)*neonPool*(0.46+wet)*(1.0-contactAO);
        }
        float rearScale = abs(depth)/max(0.061,abs(depth+0.1221));
        float tyreX = abs(q.x-0.66*slip*rearScale)/max(rearScale,0.0001);
        float tyreY = below+(1.62162+shift.y/0.185)*(1.0-rearScale);
        if (nearCar>0.0) {
            tyreX = abs(q.x+0.66*(heading*rayX-tangent));
            tyreY = -(origin.y+p.y*heading*(depth+0.1221)/0.185)*max(rearScale,0.76);
        }
        float spray = glow(tyreX-1.01,0.12+0.12*wet)*glow(tyreY,0.182)*smoothstep(0.03,0.15,heading*(depth+0.1221));
        c += alpha*rain*spray*vec3(0.15,0.061,0.23)*sq(0.31+wet);
        vec3 baseCar = c;
        if (shows) {
            vec3 body = mix(c,leftBody.rgb,leftBody.a);
            if (depth<5.4) { body = 0.5*(body+mix(c,rightBody.rgb,rightBody.a)); }
            c = mix(c,body,alpha);
        }
        if (nearCar>0.0) { c = mix(c,mix(baseCar,closeBody.rgb,closeBody.a),alpha*nearCar); }
        // Lift turbulent rooster-tail spray and crisp flying droplets off the rear tyres.
        if (axleDepth<6.1 && tyreY> -0.58 && below<1.55 && rx<2.85) {
            float mist = 0.0;
            float flecks = 0.0;
            float sparks = 0.0;
            for (int layer = 0; layer<5; layer++) {
                float age = (float(layer)+0.42)*0.20;
                float backZ = 0.68-3.55*age;
                float scale = 1.0+backZ*lens.y;
                if (heading*(depth+0.185*backZ)<0.26*max(axleDepth,0.0)) { continue; }
                float outX = q.x*scale-slip*backZ;
                float up = (1.62162+shift.y/0.185)+(q.y-contact-(1.62162+shift.y/0.185))*scale;
                if (nearCar>0.0) {
                    outX = q.x+backZ*(heading*rayX-tangent);
                    up = q.y-contact+backZ*heading*p.y;
                }
                vec2 drop = vec2(abs(outX)-0.82-0.38*age,up-0.82*age*(1.0-0.72*age));
                vec2 radius = vec2(0.085+0.36*age,0.062+0.23*age);
                float weight = exp(-dot(drop/radius,drop/radius))*smoothstep(-0.024,0.072,up);
                vec2 field = vec2(outX,up)+age*vec2(7.23,2.89)+0.094*unit(11.0*t+27.0*age);
                float plume = noise2(field*vec2(9.7,16.5));
                float billow = noise2(field*vec2(21.0,29.0)+vec2(plume*1.4));
                mist += weight*sq(0.62*plume+0.38*billow)*(1.0-age*0.48);
                float grains = noise2(field*vec2(64.0,44.0));
                float fine = noise2(field*vec2(108.0,74.0)+vec2(13.0*age));
                flecks += weight*smoothstep(0.74,0.97,grains)*(1.0-age*0.35);
                sparks += weight*smoothstep(0.84,0.99,fine)*(1.0-age*0.25);
            }
            float fade = smoothstep(-0.58,-0.28,tyreY)*(1.0-smoothstep(0.88,1.55,below));
            fade *= (1.0-smoothstep(4.0,6.1,axleDepth))*(1.0-smoothstep(2.28,2.85,rx));
            vec3 sideNeon = mix(vec3(0.28,0.68,1.08),vec3(1.18,0.22,0.44),sat(0.48+0.51*q.x));
            float tailWash = exp(-1.8*max(0.0, below+0.15))*glow(rx-0.68,0.45);
            vec3 mistTint = mix(sideNeon, vec3(1.05,0.82,0.88), 0.42) + vec3(0.95,0.12,0.16)*tailWash;
            vec3 dropTint = mix(vec3(1.18,1.08,1.22), sideNeon, 0.35) + vec3(1.25,0.18,0.22)*tailWash;
            float closeDrops = 1.0-smoothstep(0.008,0.025,pixelWidth);
            c += fade*alpha*rain*(mistTint*0.89*mist + dropTint*(1.03*flecks + 0.73*sparks)*closeDrops);
        }
    }
    return vec4(c,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
