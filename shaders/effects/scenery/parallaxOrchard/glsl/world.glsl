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
uniform float sunset;
uniform float storm;
uniform float curl;
uniform float ferrous;
uniform float sway;
uniform float charge;
uniform float buoyancy;
uniform sampler2D skyTex;
uniform sampler2D sandTex;
uniform sampler2D seedTex;
uniform sampler2D maskTex;
uniform sampler2D peakTex;
uniform sampler2D tuftTex;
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

float sweep() { return 6.28318530718*fract(time); }
float bell(float d) { return exp(-d*d); }

float origin() { return 42.0*fract(travel); }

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

float podView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float t = sweep();
    return vec3(1.471*(approach-0.5)+0.419*cos(t),0.917+1.171*altitude+0.117*sin(2.0*t),origin());
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 place = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    place.z = 42.0*fract(place.z/42.0);
    // Let the rig approach the tips without crossing the magnetic sand.
    float freeY = max(0.0,shotEye().y-place.y);
    float clearance = max(podView(),smoothstep(0.0,0.41,freeY));
    if (place.y<1.69) { place.y = mix(place.y,1.54+0.0225/(1.84-place.y),clearance); }
    if (place.y>24.0) { place.y = 38.0-196.0/(place.y-10.0); }
    return place;
}
vec3 viewRay(vec2 uv) {
    float t = sweep();
    float tall = 1.0-smoothstep(0.731,1.491,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.23*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.017*sin(t));
    vec2 yz = turn(vec2(p.y,1.03-0.291*tall),-0.011-0.057*sin(t*2.0)-0.109*tall);
    vec2 xz = turn(vec2(p.x,yz.y),0.071*cos(t+1.1)+0.041*sin(2.0*t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 west() { return normalize(vec3(0.279,0.039,1.0)); }

float tile(vec2 p, float size) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-floor(l/size)*size;
    vec2 b = a+vec2(1.0);
    b -= floor(b/size)*size;
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}
float mineral(vec2 p, float size) {
    vec2 v = vec2(p*size/42.0);
    return 0.53*tile(v,size)+0.27*tile(v*2.0,size*2.0)+0.139*tile(v*4.0,size*4.0)+0.061*tile(v*8.0,size*8.0);
}

vec4 relief(vec2 p) {
    vec2 q = fract(p/42.0+vec2(0.5,0.0))*768.0-vec2(0.5);
    if (podView()>0.0) {
        // Use the same cell centers as the contact walk and tuft roots.
        q = p/0.0546875+vec2(383.5,-0.5);
        q -= floor(q/768.0)*768.0;
    }
    vec2 f = fract(q);
    ivec2 a = (ivec2(floor(q))+ivec2(768))%ivec2(768);
    ivec2 b = (a+ivec2(1))%ivec2(768);
    return mix(mix(texelFetch(sandTex,a,0),texelFetch(sandTex,ivec2(b.x,a.y),0),f.x),
               mix(texelFetch(sandTex,ivec2(a.x,b.y),0),texelFetch(sandTex,b,0),f.x),f.y);
}

vec3 origSky(vec3 d) {
    float theta = 0.0;
    if (dot(d.xz, d.xz) > 0.00000001) { theta = atan(d.x, d.z); }
    float h = (2.0 * step(0.0, d.y) - 1.0) * (sqrt(0.271 * 0.271 + 2.916 * abs(d.y)) - 0.271) / 1.458;
    vec2 p = vec2(864.0 * ((2.0 * step(0.0, theta) - 1.0) * (sqrt(1.183 * 1.183 + 7.8343706 * abs(theta)) - 1.183) / 3.9171853 + 1.0) - 0.5, clamp(256.0 * (h + 1.0) - 0.5, 0.0, 510.99));
    vec2 f = fract(p);
    int u = (int(floor(p.x)) + 1728) % 1728;
    int v = (u + 1) % 1728;
    int j = int(floor(p.y));
    vec3 top = mix(texelFetch(skyTex, ivec2(u, j), 0).rgb, texelFetch(skyTex, ivec2(v, j), 0).rgb, f.x);
    vec3 low = mix(texelFetch(skyTex, ivec2(u, j + 1), 0).rgb, texelFetch(skyTex, ivec2(v, j + 1), 0).rgb, f.x);
    return mix(top, low, f.y);
}

vec3 podZenithStorm(vec3 dir, float t) {
    // Isotropic Cartesian zenith projection (zero atan, zero radial pole pinch).
    vec2 dome = dir.xz / (0.36 + 0.64 * max(dir.y, 0.0));
    vec2 cell = dome * 0.88 - vec2(0.14, 0.22);
    float r = length(cell);
    vec2 q = turn(cell, -1.15 / (0.48 + r) + 0.161 * cos(t));
    vec2 drift = vec2(0.119 * cos(t), 0.137 * sin(t));

    float nA = fbm(q * 2.15 + drift);
    float nB = fbm(turn(q, 0.42) * 4.65 - drift * 0.72 + vec2(0.42 * nA, -0.34 * nA));
    float fine = noise2(dome * 11.4 + vec2(0.65 * nB, -0.55 * nA) + drift * 0.5);
    float roll = 0.50 * nA + 0.34 * nB + 0.16 * fine;

    float pulse = 0.89 + 0.17 * sin(3.0 * t) + 0.277 * pow(max(0.0001, 0.5 + 0.5 * cos(11.0 * t)), 9.0);
    float fracture = exp(-sq((cell.x + 0.34) * 2.45) - sq((cell.y - 0.12) * 2.35)) * smoothstep(0.28, 0.68, 1.0 - nB);
    float vein = exp(-sq((nA - nB) * 14.5)) * smoothstep(0.44, 0.76, fine) * (0.35 + 0.65 * exp(-1.6 * r));
    float tower = exp(-sq((r - 0.52) * 3.1));

    // Anchor pole luminance/hue to the live unpinched skyTex ring at y = 0.76.
    vec3 ringMean = 0.25 * (origSky(vec3(0.6499, 0.76, 0.0)) + origSky(vec3(-0.6499, 0.76, 0.0))
                          + origSky(vec3(0.0, 0.76, 0.6499)) + origSky(vec3(0.0, 0.76, -0.6499)));

    float mass = smoothstep(0.24, 0.78, roll + 0.117 * storm);
    float rimEdge = smoothstep(0.32, 0.62, nB) * (1.0 - smoothstep(0.62, 0.86, roll));
    vec3 darkBellies = vec3(0.022, 0.019, 0.048) * (0.58 + 0.72 * fine + 0.42 * mass);
    vec3 lilacBillow = mix(ringMean * 1.18, vec3(0.245, 0.185, 0.365), 0.45) * (0.45 + 1.25 * rimEdge + 0.55 * tower);
    vec3 col = mix(darkBellies, lilacBillow, 0.28 + 0.72 * (1.0 - mass));

    // Electric violet-silver thunderhead breaks & internal cloud discharge.
    col += vec3(0.793, 0.549, 1.37) * pulse * (0.52 * fracture + 0.34 * vein + 0.28 * pow(max(0.0001, tower), 4.0) * rimEdge);
    col += vec3(1.65, 1.38, 2.42) * pulse * fracture * exp(-4.8 * sq(roll)) * (0.45 + 0.55 * storm);
    float highBreak = exp(-3.4 * sq(dome.x + 0.28) - 2.9 * sq(dome.y + 0.42));
    col += vec3(0.72, 0.68, 0.92) * highBreak * sq(roll) * smoothstep(0.24, 0.72, fine);
    return col * (0.58 + 0.62 * sq(fine));
}

vec3 podNadirGround(vec3 dir) {
    // Isotropic Cartesian nadir volcanic ash & ferrous ember veins (zero nadir pole pinch).
    vec2 nUV = dir.xz / (0.38 + 0.62 * max(-dir.y, 0.0));
    float grain = fbm(nUV * 12.6 + vec2(3.1, -1.7));
    float micro = noise2(nUV * 29.4 + vec2(grain * 1.8));
    vec3 soil = vec3(0.017, 0.011, 0.021) * (0.37 + sq(grain) * (0.75 + 0.45 * micro));
    soil += vec3(0.47, 0.011, 0.003) * (0.55 + 0.45 * charge) * bell((grain - 0.71) * 58.0) * sq(grain);
    return soil;
}

vec3 sky(vec3 d) {
    float viewW = sat(podView());
    if (viewW <= 0.0) { return origSky(d); }
    vec3 dir = normalize(d);
    float zenithW = smoothstep(0.46, 0.78, dir.y) * viewW;
    if (zenithW >= 1.0) { return podZenithStorm(dir, sweep()); }
    float nadirW = smoothstep(0.48, 0.82, -dir.y) * viewW;
    if (nadirW >= 1.0) { return podNadirGround(dir); }
    vec3 col = origSky(dir);
    if (zenithW > 0.0) { col = mix(col, podZenithStorm(dir, sweep()), zenithW); }
    if (nadirW > 0.0) { col = mix(col, podNadirGround(dir), nadirW); }
    return col;
}

float duneHit(vec3 eye, vec3 ray, float limit) {
    vec2 gridOrigin = eye.xz/0.0546875+vec2(383.5,-0.5);
    vec2 velocity = ray.xz/0.0546875;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    float span = min(109.0,limit);
    float motion = podView();
    if (motion>0.0) {
        gridOrigin -= floor(gridOrigin/768.0)*768.0;
    }
    // The dune octaves sum to one or less. Even at a crest, the
    // relief plus needle bed cannot reach above this plane.
    float a = 0.0;
    if (eye.y>1.023) {
        if (ray.y>=0.0) { return 111.0; }
        a = (1.023-eye.y)/ray.y;
    }
    float checkTo = 0.0;
    for (int k = 0; k<2832; k++) {
        if (a>=span || (motion<=0.0 && k>=798)) { break; }
        float h = eye.y+ray.y*a;
        if (ray.y>0.0 && h>1.023) { break; }
        vec2 g = gridOrigin+velocity*(a+0.000026);
        if (motion>0.0) { g += sign(velocity)*0.00019; }
        if (a>=checkTo-0.000001) {
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-gridOrigin)*inv;
            if (velocity.x==0.0) { boundary.x = span; }
            if (velocity.y==0.0) { boundary.y = span; }
            checkTo = min(span,min(boundary.x,boundary.y));
            float ceiling = texelFetch(peakTex,(ivec2(tile)+ivec2(384))%ivec2(96),0).x;
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-gridOrigin)*inv;
        if (velocity.x==0.0) { next.x = span; }
        if (velocity.y==0.0) { next.y = span; }
        float b = min(span,min(next.x,next.y));
        ivec2 i = (ivec2(cell)+ivec2(3072))%ivec2(768);
        ivec2 j = (i+ivec2(1))%ivec2(768);
        float h00 = texelFetch(sandTex,i,0).x;
        float h10 = texelFetch(sandTex,ivec2(j.x,i.y),0).x;
        float h01 = texelFetch(sandTex,ivec2(i.x,j.y),0).x;
        float h11 = texelFetch(sandTex,j,0).x;
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            vec2 uv = gridOrigin+velocity*a-cell;
            vec2 sl = vec2(h10-h00,h01-h00);
            float twist = h00-h10-h01+h11;
            float c = h-h00-dot(uv,sl)-twist*uv.x*uv.y;
            if (c<=0.0) { return a; }
            float m = ray.y-dot(velocity,sl)-twist*dot(uv,velocity.yx);
            float q = -twist*velocity.x*velocity.y;
            float disc = m*m-4.0*q*c;
            if (disc>=0.0) {
                float denom = sqrt(disc)-m;
                if (denom>0.0000001) {
                    float root = a+2.0*c/denom;
                    if (root<=b) { return root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    return 111.0;
}
vec3 groundNormal(vec2 p,float eps) {
    vec2 e = vec2(eps,0.0);
    float dx = relief(p-e).x-relief(p+e).x;
    float dz = relief(p-e.yx).x-relief(p+e.yx).x;
    return normalize(vec3(dx,2.0*eps,dz));
}
vec3 iron(vec3 p,vec3 ray,vec4 data,float d,float blur) {
    float footprint = min(0.119,d/(min(resolution.x,resolution.y)*max(0.17,-ray.y)));
    float motion = podView();
    footprint *= mix(1.0,rigFov(),motion);
    float scatter = smoothstep(0.007,0.083,footprint);
    float broad = max(scatter,blur);
    vec3 n = groundNormal(p.xz,0.047+0.067*broad);
    vec3 r = reflect(ray,n);
    float fres = pow(sat(1.0+dot(ray,n)),2.8);
    float dust = tile(p.xz*41.0,1722.0);
    float grain = tile(p.xz*83.0,3486.0);
    float mica = pow(sat((dust+grain)*0.544),13.0);
    float foil = mix(grain,0.51,broad);
    float flake = mix(dust,0.53,broad);
    vec3 rock = vec3(0.022,0.016,0.031)*(0.39+0.73*flake);
    vec3 light = sky(r);
    vec3 broadLight = vec3(0.193,0.157,0.267)*(0.17+0.471*smoothstep(-0.29,0.29,r.y));
    broadLight += vec3(0.68,0.253,0.111)*bell(length(r-west())*4.71);
    light = mix(light/(vec3(1.0)+0.57*light),broadLight,0.71);
    vec3 color = rock+light*(0.113+0.937*fres)*(0.27+0.66*foil);
    color += vec3(3.14,2.63,3.63)*mica*(0.089+1.567*smoothstep(0.27,0.877,data.y))*(1.0-0.981*broad)*(0.23+0.77*fres);
    float scud = mineral(p.xz*vec2(1.0,3.0)+vec2(42.0*fract(time),0.097*sin(sweep())),13.0);
    float wind = 0.11+0.89*sq(scud);
    float crest = smoothstep(0.011,0.77,data.y);
    color += vec3(0.34,0.249,0.319)*wind*crest*(0.23+0.97*fres);
    color += vec3(2.131,0.113,0.031)*charge*sq(data.a)*(0.009+1.31*sq(sq(dust))*sq(grain));
    if (motion>0.0) {
        // Raking light picks out the leeward bank and the magnetite seam
        // when the camera looks vertically down through the atmosphere.
        float rake = sat(dot(n,normalize(vec3(0.371,0.281,1.0))));
        float crust = sat(0.51+0.47*data.y+1.19*data.z);
        vec3 glimmer = vec3(0.143,0.089,0.127)*sq(rake)*crust;
        glimmer += vec3(0.211,0.181,0.251)*data.z*(0.21+0.79*wind);
        color += glimmer*motion*(0.43+0.57*sat(-ray.y));
    }
    return color;
}
// A crust of magnetic needles grows around exposed grains on each crest.
// Contain each cluster inside its cell so hidden roots need no depth bias.
vec4 bristles(vec3 eye,vec3 ray,vec4 bg) {
    float motion = podView();
    if (ray.y>0.19 && motion<=0.0) { return bg; }
    vec2 offset = (eye.xz/0.0546875+vec2(383.5,-0.5))*0.125;
    vec2 velocity = ray.xz/0.4375;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    float depth = bg.a;
    float reach = mix(14.71,33.0,motion);
    if (motion>0.0) { offset -= floor(offset/96.0)*96.0; }
    float a = 0.0;
    if (eye.y>1.541) {
        if (ray.y>=0.0) { return bg; }
        a = (1.541-eye.y)/ray.y;
    }
    vec3 c = bg.rgb;
    for (int i = 0; i<112; i++) {
        if (a>=min(depth,reach) || (motion<=0.0 && i>=52)) { break; }
        if (ray.y>0.0 && eye.y+ray.y*a>1.541) { break; }
        vec2 cell = floor(offset+(a+0.000019)*velocity);
        if (motion>0.0) { cell = floor(offset+(a+0.000019)*velocity+sign(velocity)*0.000023); }
        vec2 farEdge = (cell+dir-offset)*inv;
        if (velocity.x==0.0) { farEdge.x = reach; }
        if (velocity.y==0.0) { farEdge.y = reach; }
        float b = min(farEdge.x,farEdge.y);
        ivec2 index = (ivec2(cell)+ivec2(192))%ivec2(96);
        vec4 tuftCell = texelFetch(peakTex,index,0);
        float low = eye.y+min(a*ray.y,b*ray.y);
        a = max(a+0.00001,b);
        if (tuftCell.y<0.049 || low>tuftCell.x+0.51) { continue; }
        vec2 ij = vec2(index);
        float strength = smoothstep(0.049,0.43,tuftCell.y)*(0.31+0.69*ferrous);
        float amp = (0.151+0.351*strength);
        if (low>tuftCell.x+amp) { continue; }
        vec2 corner = 0.4375*(cell-offset);
        for (int j = 0; j<23; j++) {
            ivec2 addr = ivec2(index.x*23+j,index.y);
            vec4 footData = texelFetch(tuftTex,addr,0);
            vec4 tipData = texelFetch(tuftTex,addr+ivec2(0,96),0);
            vec3 edge = tipData.xyz;
            vec3 anchor = footData.xyz+vec3(corner.x,-eye.y,corner.y);
            vec3 across = edge-ray*dot(ray,edge);
            float u = sat(-dot(anchor,across)/max(0.0000001,dot(across,across)));
            vec3 p = anchor+edge*u;
            float d = dot(ray,p);
            if (d<=0.01 || d>=depth+0.028*motion) { continue; }
            float px = d/min(resolution.y,resolution.x);
            float footprint = max(0.000001,px*rigFov());
            px = mix(px,min(0.027,footprint),motion);
            vec3 foot = p-d*ray;
            float side = length(foot);
            float z = tipData.w;
            float rad = (0.013+0.014*z)*(0.071+0.941*sq(1.0-u));
            if (side>rad+px) { continue; }
            // Test the front surface rather than burying the foot when
            // the ray looks nearly along a needle from above.
            if (motion>0.0) {
                float front = sqrt(max(0.0,rad*rad-side*side));
                d = max(0.001,d-motion*front);
                if (d>=depth) { continue; }
            }
            float alpha = sat(0.5+(rad-side)/px)*sat(2.0*rad/px);
            alpha *= smoothstep(0.049,0.13,tuftCell.y)*(1.0-smoothstep(mix(9.31,20.0,motion),reach,d));
            alpha *= mix(1.0,min(1.0,0.035/footprint),motion);
            if (alpha<=0.0) { continue; }
            vec3 n = cross(ray,edge);
            float x = dot(foot,n)/max(0.0000001,length(n)*rad);
            float h = footData.w;
            float w = hashCell(ivec2(ij+vec2(-float(j),131.0)));
            // Broaden the steel reflection as the taper falls below pixel
            // width. Preserve its integrated light and the tip coverage.
            float ratio = px/max(0.00001,rad);
            float roll = sqrt(1.0+5.41*ratio*ratio);
            float focused = bell((x-0.49+0.14*w)*5.71/roll)/roll;
            float flash = mix(focused,0.151,smoothstep(0.71,1.71,ratio));
            vec3 steel = vec3(0.031,0.021,0.043)*(0.39+z)+vec3(0.781,0.711,0.87)*flash*(0.41+0.97*h);
            steel += vec3(2.171,0.843,0.331)*sq(u)*pow(z,9.0);
            c = mix(c,steel,alpha);
            if (alpha>0.57) { depth = d; }
        }
    }
    return vec4(c,depth);
}

vec3 distantLight(vec3 ray) {
    vec3 ridge = sky(ray);
    float basin = 1.0-smoothstep(-0.131,-0.069,ray.y);
    float haze = 0.21*bell((ray.y+0.039)*19.31);
    return mix(ridge,vec3(0.301,0.147,0.241),sat(0.397*basin+0.39*haze));
}
vec4 horizon(vec3 eye, vec3 ray) {
    float reach = mix(29.1,98.0,podView());
    float d = duneHit(eye,ray,reach);
    vec3 distant = distantLight(ray);
    vec3 c = distant;
    if (d<reach) {
        vec3 p = eye+ray*d;
        vec4 data = relief(p.xz);
        float grain = tile(p.xz*53.0,2226.0);
        c = iron(p,ray,data,d,0.0);
        vec3 spot = vec3(0.0);
        for (int k = 0; k<16; k++) {
            if (k==8 && !rigChanged()) { break; }
            int slot = k+72*(k/8);
            vec4 seed = texelFetch(seedTex,ivec2(slot,0),0);
            vec4 prop = texelFetch(seedTex,ivec2(slot,1),0);
            vec2 sep = (p.xz-eye.xz-seed.xz)/seed.w;
            float power = dot(sep-vec2(0.9,0.0),sep-vec2(0.9,0.0));
            float spark = sq(data.a)*sq(grain)*0.39;
            float flash = 0.391+0.61*sq(cos(2.0*sweep()+prop.w*27.31));
            if (k>=8) { flash *= podView(); }
            spot += vec3(2.13,0.109,0.027)*exp(-1.91*power)*flash*(0.019+spark)*prop.x;
        }
        c += spot*charge;

        float veil = 0.133+0.89*mineral(p.xz+vec2(42.0*fract(time),0.371*cos(sweep())),13.0);
        c = mix(c,vec3(0.477,0.283,0.371),smoothstep(8.93,23.39,d)*veil*mix(1.0,0.39,podView()));
        c = mix(c,distant,mix(smoothstep(16.0,29.0,d),smoothstep(44.0,96.0,d),podView()));
    }
    return bristles(eye,ray,vec4(c,d));
}
vec3 localFrame(vec3 p, float tilt) {
    return vec3(turn(p.xy,tilt),p.z);
}
// Axial ribs and the narrow swept calyx use a single continuous profile.
vec2 profile(vec3 p, float spin) {
    float y = p.y;
    float crest = smoothstep(0.39,1.13,y);
    float neck = crest*sqrt(crest);
    vec2 q = p.xz-vec2((0.331+0.331*curl)*neck-0.131*crest,0.19*neck);
    float u = sat((y+1.061)/2.191);
    float bearing = 0.0;
    if (dot(q,q)>0.00000001) { bearing = atan(q.x,q.y); }
    float phase = 10.0*bearing+spin-(2.117+2.74*curl)*y-0.31*sin(y*3.31+0.17*cos(spin));
    float groove = 0.5+0.5*cos(phase);
    float r = pow(max(0.0,sin(3.14159265*u)),1.131)*(1.079-0.163*y);
    float calyx = smoothstep(0.67,1.051,y)*(1.0-smoothstep(1.089,1.13,y));
    r += 0.047*calyx;
    float lobe = r*(1.015-0.107*sq(sq(groove))-0.056*groove);
    float shell = length(q)-lobe;
    return vec2(max(shell,max(y-1.13,-1.061-y)),groove);
}

vec3 chrome(vec3 p, vec3 ray, vec4 prop, float size, float d) {
    float e = max(0.00003*podView(),min(0.032, 0.00145 * d / size));
    vec3 h = vec3(e, 0.0, 0.0);
    vec3 n = normalize(vec3(
        profile(p + h, prop.y).x - profile(p - h, prop.y).x,
        profile(p + h.yxz, prop.y).x - profile(p - h.yxz, prop.y).x,
        profile(p + h.yzx, prop.y).x - profile(p - h.yzx, prop.y).x
    ) + vec3(0.000001));
    n = localFrame(n, -prop.z);

    float ndv = sat(mix(dot(n, -ray),abs(dot(n,ray)),podView()));
    float rim = 1.0 - ndv;
    float fres = 0.26 + 0.74 * pow(rim, 3.2);
    vec3 r = reflect(ray, n);
    float brush = fbm(vec2(17.1*p.x+14.31*p.z,31.17*p.y+12.31*p.x));
    float patina = 0.051*(brush-0.5)*(1.0-smoothstep(5.0,31.0,d));
    r = normalize(r+vec3(0.67*patina,patina+0.089*ndv+0.039*(brush-0.5),-0.37*patina));

    float seam = profile(p, prop.y).y;

    float cleft = smoothstep(0.68, 0.99, seam);
    float lobeAO = 1.0 - 0.751 * cleft;

    vec3 envSky = sky(r);
    vec3 refl = envSky*vec3(3.17,3.31,3.71);
    float cloudHighlight = pow(sat(envSky.b*0.75+envSky.r*0.45),1.45);
    // The weathered coat reflects a wider arc than polished metal. Split
    // the reflection with the real silhouette from the panorama.
    float scuff = noise2(p.xy*vec2(31.37,17.7)+vec2(17.1*p.z,31.7*p.z));
    float distortion = 0.153*(brush-0.5)+0.037*(scuff-0.5);
    vec3 coatRay = normalize(vec3(r.x,0.461*r.y+distortion+0.031,r.z));
    vec3 lacquer = sky(coatRay);
    float hills = smoothstep(0.091,0.517,lacquer.r+0.121*scuff-0.037);
    float horizonRibbon = bell((coatRay.y-0.061)*10.41)*hills;
    float coat = bell((r.y-0.047)*4.017);
    refl = mix(refl,3.21*lacquer,0.81*coat);
    refl *= mix(vec3(1.0),vec3(1.0,0.831,0.293),horizonRibbon);
    refl += vec3(2.17,0.483,0.057)*horizonRibbon*(0.31+sunset)*(0.439+1.191*scuff);
    vec3 start = camera()+ray*d;
    float path = duneHit(start,r,18.0);
    if (path<19.0) {
        vec3 hit = start+r*path;
        vec4 data = relief(hit.xz);
        vec3 bounce = iron(hit,r,data,path,0.791);
        refl = mix(bounce*1.531,refl,smoothstep(11.7,18.0,path));
    }
    float lightwell = smoothstep(0.11,0.33,r.y)*smoothstep(0.067,0.43,envSky.b);
    refl += vec3(0.439,0.421,0.581)*lightwell;
    float eyeSpec = pow(sat(dot(r,normalize(vec3(-0.38,0.58,0.72)))),48.0);
    float sunSpec = pow(sat(dot(r,west())),91.0);
    refl += vec3(1.71,1.41,2.77)*eyeSpec*storm;
    refl += vec3(3.85,1.95,0.78)*sunSpec*sunset;
    vec3 silverF0 = mix(vec3(0.88, 0.91, 0.974), vec3(0.98, 0.96, 1.04), fres);
    vec3 chromeCol = refl * silverF0 * (0.59 + 0.67 * fres) * lobeAO;

    chromeCol += vec3(0.78, 0.74, 0.98) * pow(rim, 3.6) * (0.45 + 0.65 * cloudHighlight);

    float seamLine = bell((seam - 0.74) * 61.0);
    float sparkField = fbm(p.xy * vec2(88.0, 38.0) + vec2(6.4 * p.z));
    float rubyNode = pow(sat(sparkField + 0.14), 10.5);
    float lowerBelly = smoothstep(0.18, 0.92, -p.y);
    float voltage = charge * (0.49 + 0.23 * sin(sweep() * 3.0 + prop.w * 31.0));
    vec3 rubyEmber = vec3(4.6, 0.14, 0.12);
    chromeCol += rubyEmber * voltage * lowerBelly * (seamLine * 0.75 + 0.031 * cleft + 1.761 * rubyNode);

    chromeCol += vec3(5.2, 1.45, 1.65) * voltage * lowerBelly * pow(sat(sparkField + 0.10), 16.0);

    float occluded = smoothstep(0.79,0.993,seam)*(1.0-smoothstep(0.61,1.073,abs(p.y)));
    return chromeCol*(1.0-0.891*occluded)+rubyEmber*voltage*0.601*occluded*rubyNode;
}

vec4 orchard(vec3 ray, vec4 bg) {
    bool roaming = podView()>0.0;
    if (!roaming && ray.z<=0.0) { return bg; }
    vec2 q = ray.xy/max(vec2(0.0000001),abs(ray.xy)+vec2(abs(ray.z)));
    ivec2 uv = clamp(ivec2(floor((q+vec2(1.0))*vec2(48.0,32.0))),ivec2(0),ivec2(95,63));
    vec4 words = texelFetch(maskTex,uv,0);
    float depth = bg.a;
    vec4 pick = vec4(0.0);
    vec3 point = vec3(0.0);
    float radius = 1.0;
    for (int i = 0; i<8; i++) {
        if (i==4) {
            if (!roaming) { break; }
            words = texelFetch(maskTex,uv+ivec2(96,0),0);
        }
        uint bits = uint(words[i%4]);
        for (int j = 0; j<20; j++) {
            if (bits==0u) { break; }
            int k = i*20+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
            bits = bits & (bits-1u);
            vec4 pod = texelFetch(seedTex,ivec2(k,0),0);
            float dist = dot(ray,pod.xyz);
            if ((!roaming && dist<0.0) || dist+1.57*pod.w<0.0 || dist-1.57*pod.w>depth) { continue; }
            vec3 v = (ray*dist-pod.xyz)/pod.w;
            float sqr = 2.31-dot(v,v);
            if (sqr<=0.0) { continue; }
            vec4 prop = texelFetch(seedTex,ivec2(k,1),0);
            if (prop.x<0.001) { continue; }
            vec3 start = localFrame(v,prop.z);
            vec3 dir = localFrame(ray,prop.z);
            float low = -sqrt(sqr);
            float high = min(-low,(depth-dist)/pod.w);
            // Start at the lens when it lies in the bounding sphere. If the
            // camera is inside the skin, seek its first exit along the ray.
            bool clipped = roaming && dist+low*pod.w<0.00001;
            float sense = 1.0;
            if (clipped) {
                low = (0.00001-dist)/pod.w;
                if (low>=high) { continue; }
                if (profile(start+low*dir,prop.y).x<0.0) { sense = -1.0; }
            }
            float t = low;
            float bias = min(0.021,0.0011+0.00019*dist/pod.w);
            if (roaming) { bias *= smoothstep(0.0,0.237,dist/pod.w-sqrt(sqr)); }
            for (int s = 0; s<108; s++) {
                if (t>high || (!roaming && s>=54)) { break; }
                float f = sense*profile(start+t*dir,prop.y).x;
                if (f < bias) {
                    for (int b = 0; b<12; b++) {
                        if (b>=4 && s<107) { break; }
                        float m = 0.5*(low+t);
                        if (sense*profile(start+m*dir,prop.y).x<bias) { t=m; } else { low=m; }
                    }
                    depth = dist+t*pod.w;
                    point = start+dir*t;
                    radius = pod.w;
                    pick = prop;
                    break;
                }
                low = t;
                if (clipped) {
                    t += max(0.0027,f*0.317);
                    if (sense<0.0 && s==106) { t = high; }
                }
                else { t += max(0.0027,f*0.358); }
            }
        }
    }
    if (pick.x<=0.0) { return bg; }
    vec3 c = chrome(point,ray,pick,radius,depth);
    float fog = 1.0-exp(-0.0271*max(0.0,depth-6.1));
    c = mix(c,vec3(0.331,0.171,0.291),fog);
    return vec4(c,depth);
}

vec4 draw(vec2 uv) {
    vec3 ray = viewRay(uv);
    vec4 bg = horizon(camera(),ray);
    return orchard(ray,bg);
}

void main() { fragColor = draw(v_texCoord); }
