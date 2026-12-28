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
uniform float erosion;
uniform float lamps;
uniform float sunlight;
uniform float haze;
uniform float motes;
uniform float focus;
uniform sampler2D worldTex;
uniform sampler2D ledgeTex;
uniform sampler2D tileTex;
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
    float t = tau();
    float z = 3.931*approach-2.661;
    return vec3(-1.691+0.601*(travel-0.5)-0.307*z+0.131*sin(2.0*t),1.871+0.741*altitude+0.056*sin(8.0*t),z);
}
float faceX(float z) { return 3.917-0.307*z; }
float lip(float z) {
    return -4.421+0.594*sin(0.841*z+0.33)+0.151*sin(1.78*z)+0.49*smoothstep(5.7,8.7,z);
}
float bench(float z) {
    return -3.01*smoothstep(14.71,18.41,z)-4.33*smoothstep(17.13,34.71,z)-3.69*smoothstep(34.71,41.19,z)-3.14*smoothstep(41.19,60.0,z);
}

// Travel down the canyon along the line cut by the galleries. The
// cross-canyon rail bends up the east wall as it approaches the stone.
vec3 camera() {
    vec3 eye = authoredEye();
    if (!rigChanged()) { return eye; }
    vec3 place = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),7.5);
    float dz = place.z-eye.z;
    float bend = bench(place.z);
    float side = max(0.0,place.x-eye.x-2.11);
    float lift = side*side/(side+6.41);
    place.x += bend-0.307*dz-side+1.76*side/(1.76+side);
    // Follow the west rim past the outer pillar of the return gallery.
    place.x -= 1.27*smoothstep(10.5,14.0,-place.z);
    place.y += 0.631*lift;
    float floorY = -0.89+2.31*smoothstep(-4.69,-3.87,place.x-faceX(place.z)-bend);
    float gap = max(0.0,floorY+0.571-place.y);
    place.y += gap*gap/(gap+0.521);
    return place;
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.67,1.49,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.241);
    float focal = 1.029-0.347*tall;
    if (rigChanged()) { focal /= rigFov(); }
    p = turn(p,0.019*sin(2.0*t)-0.016*cos(t));
    vec2 yz = turn(vec2(p.y,focal),0.011+0.061*(0.5-altitude)+0.026*cos(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.202-0.098*(travel-0.5)-0.154*tall);
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}


vec3 keyLight() { return normalize(vec3(-1.131,0.417,1.0)); }
float meander(float z) {
    return -12.97-0.494*z+3.831*sin(z*0.251+0.781)+1.13*sin(0.413*z)+1.317*sin(0.586*z);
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
    // A sheet seen edge-on is subpixel. Fade before its intersections diverge.
    float sheet = smoothstep(0.01,0.19,abs(ray.z));
    if (sheet == 0.0) { return light; }
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth || dist >= 63.0) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.47+0.027*z;
        vec2 flow = (p-(vec2(0.73*sin(t+z),0.39*cos(2.0*t+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.00089*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        if (r>127.0) { continue; }
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        fade *= sheet*(1.0-smoothstep(39.0,63.0,dist));
        light += vec3(1.783,0.591,0.071)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes;
}


vec4 kernel(float f) {
    float g = 1.0-f;
    return vec4(-0.5*f*g*g, g*(1.0+f*(1.0-1.5*f)), f*(1.0+g*(1.0-1.5*g)), -0.5*g*f*f);
}
vec4 reconstruct(vec2 uv) {
    ivec2 size = ivec2(textureSize(worldTex,0));
    vec2 p = uv*vec2(size)-vec2(0.5);
    ivec2 base = ivec2(floor(p));
    vec4 wx = kernel(fract(p.x));
    vec4 wy = kernel(fract(p.y));
    vec3 v = vec3(0.0);
    vec3 hi = vec3(0.0);
    vec3 lo = vec3(100.0);
    for (int j = 0; j < 4; j++) {
        for (int i = 0; i < 4; i++) {
            ivec2 pos = clamp(base+ivec2(i-1,j-1),ivec2(0),size-ivec2(1));
            vec3 c = texelFetch(worldTex,pos,0).rgb;
            if (i > 0 && i < 3 && j > 0 && j < 3) {
                lo = min(lo,c);
                hi = max(hi,c);
            }
            v += c*wx[i]*wy[j];
        }
    }
    float z = texelFetch(worldTex,clamp(ivec2(p+vec2(0.5)),ivec2(0),size-ivec2(1)),0).a;
    return vec4(clamp(v,lo,hi),z);
}


vec4 scree(vec3 eye, vec3 ray, vec4 background, float t, vec2 uvTile) {
    vec4 result = background;
    vec3 ground = eye+ray*background.a;
    float occlusion = 1.0;
    float visible = 1.0;
    vec3 mask = texelFetch(tileTex,clamp(ivec2(uvTile*vec2(128.0,72.0)),ivec2(0),ivec2(127,71)),0).xyz;
    uint stones = uint(mask.x);
    uint geometry = uint(mask.z);
    if (stones==0u && mask.y<0.5) { return background; }
    for (int jRock = 0; jRock<23; jRock++) {
        if (stones==0u) { break; }
        uint low = stones&(0u-stones);
        int i = int(floatBitsToUint(float(low))>>23u)-127;
        stones = stones&(stones-1u);
        vec4 place = texelFetch(ledgeTex,ivec2(i,0),0);
        vec4 data = texelFetch(ledgeTex,ivec2(i,1),0);
        float seed = data.x;
        float rand = data.y;
        float h = data.z;
        float z = place.z;
        float r = place.w;
        vec3 center = place.xyz;
        vec3 rel = ground-center;
        vec3 radial = rel-dot(rel,keyLight())*keyLight();
        float shadeMask = smoothstep(-0.17,0.13,-dot(rel,keyLight()));
        float castShade = (1.0-smoothstep(0.513,1.36,dot(radial,radial)/(r*r)))*shadeMask;
        castShade *= 1.0-smoothstep(6.31,14.44,dot(rel,rel)/(r*r));
        occlusion = min(occlusion,1.0-0.631*castShade);
        if ((geometry&low)==0u) { continue; }
        float nearZ = center.z-eye.z;
        if (nearZ < min(0.0,result.a*ray.z)-1.31*r || nearZ > max(0.0,result.a*ray.z)+1.31*r) { continue; }
        vec3 origin = eye-center;
        float a = (rand-0.5)*0.79;
        vec3 q = vec3(turn(origin.xy,a),origin.z);
        vec3 v = vec3(turn(ray.xy,a),ray.z);
        vec3 width = vec3(1.231,0.549+0.351*rand,1.31)*r;
        // Chamfered blocks, split at a second oblique fracture plane.
        vec3 inv = mix(vec3(-1.0),vec3(1.0),step(vec3(0.0),v))/max(abs(v),vec3(0.000001));
        vec3 b = -q*inv;
        vec3 e = abs(inv)*width;
        vec3 f = b-e;
        vec3 g = b+e;
        float lo = max(f.x,max(f.y,f.z));
        float hi = min(g.x,min(g.y,g.z));
        if (hi >= max(lo,0.0) && lo < result.a) {
            // The eye may be inside the slab, even when outside the stone.
            vec3 farNormal = sign(v)*step(g,vec3(hi));
            vec3 norm = vec3(0.0,0.0,-sign(v.z));
            if (lo == f.x) { norm = vec3(-sign(v.x),0.0,0.0); }
            else if (lo == f.y) { norm = vec3(0.0,-sign(v.y),0.0); }
            for (int j = 0; j < 4; j++) {
                float l = 1.571*float(j)+seed+0.417*rand;
                vec3 axis = normalize(vec3(cos(l),0.811+rand*0.671,sin(l)));
                float den = dot(axis,v);
                float gap = r*(0.541+0.257*rand)-dot(axis,q);
                if (den == 0.0 && gap < 0.0) { hi = -1.0; break; }
                float cut = gap/max(abs(den),0.0000001)*sign(den);
                if (den < 0.0 && cut > lo) { lo = cut; norm = axis; }
                if (den > 0.0 && cut < hi) { hi = cut; farNormal = axis; }
            }
            // Round the broken lower corners with an ellipsoid inscribed in
            // the slab bounds. Keep the split planes on the exposed crown.
            vec3 axes = vec3(0.913+0.081*rand,1.093,0.893+0.103*seed)*width;
            vec3 w = q/axes;
            vec3 dir = v/axes;
            float av = dot(dir,dir);
            float peak = -dot(w,dir)/av;
            vec3 closest = w+peak*dir;
            float chord = (1.0-dot(closest,closest))/av;
            if (chord<0.0) { continue; }
            float reach = sqrt(chord);
            hi = min(hi,peak+reach);
            lo = max(lo,peak-reach);
            if (hi < lo || hi <= 0.0 || lo > result.a) { continue; }
            bool inside = lo <= 0.0;
            if (inside) { lo = hi; norm = farNormal; }
            vec3 pos = q+v*lo;
            vec3 bevel = normalize(pos/(axes*axes));
            float blend = smoothstep(0.709,0.999,dot(pos/axes,pos/axes));
            norm = normalize(mix(norm,bevel,blend));
            if (inside) { norm = -norm; }
            if (hi >= lo && lo < result.a) {
                vec3 p = eye+ray*lo;
                vec3 normal = vec3(turn(norm.xy,-a),norm.z);
                vec2 uv = vec2(p.x+0.71*p.z,p.y+0.41*p.z-0.23*p.x);
                float chip = fbm(uv*vec2(3.631,5.791));
                float k = 0.46*chip+0.54*fbm(uv*vec2(12.91,16.13)+vec2(1.91*chip));
                // Filter detail below one pixel as the lens or viewpoint departs
                // from the authored shot. Oblique surfaces span a wider footprint.
                float pixel = rigFov()/min(resolution.y,resolution.x*1.241);
                float footprint = lo*pixel/max(0.13,abs(dot(ray,normal)));
                float motion = length(eye-authoredEye())+abs(rigFov()-1.0)+length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
                float weight = smoothstep(0.0,0.39,motion);
                float du = mix(noise2(uv*84.71),0.5,weight*smoothstep(0.5,1.8,84.71*footprint));
                k = 0.77*k+0.23*noise2(vec2(p.z+0.57*p.x,p.y+0.131*chip)*vec2(13.0,43.0));
                float strataY = p.y+0.11*p.x+0.039*chip+0.011*du;
                float bands = noise2(vec2(3.71*p.z,51.07*strataY));
                float facets = noise2(139.71*uv+vec2(0.037*strataY));
                bands = mix(bands,0.5,weight*smoothstep(0.5,1.8,51.07*footprint));
                facets = mix(facets,0.5,weight*smoothstep(0.5,1.8,139.71*footprint));
                k += 0.227*(bands-0.5)+0.19*(facets-0.5);
                float crack = 1.0-smoothstep(0.013,0.063,abs(chip-0.391));
                vec3 n = normalize(normal+vec3(k-0.5,du-0.5,chip-0.43)*0.69);
                n = normalize(n+vec3(0.13,0.26,-0.076)*crack);
                float ao = smoothstep(-0.217,0.21,p.y-h);
                float lit = sat(dot(n,keyLight())+0.11);
                vec3 albedo = mix(vec3(0.091,0.021,0.013),vec3(0.83,0.451,0.291),smoothstep(0.19,0.816,k+0.219*(du-0.5)));
                vec3 col = albedo*(vec3(0.719,0.461,0.527)+vec3(2.16,1.13,0.611)*lit*sunlight)*(0.62+0.38*ao);
                col *= (1.0-0.39*crack)*(0.697+0.23*du+0.221*facets+0.169*bands);
                col += vec3(0.34,0.191,0.109)*pow(sat(1.0+dot(n,ray)),4.0);
                result = vec4(col,lo);
                visible = 0.0;
            }
        }
    }
    vec3 solid = result.rgb-visible*(1.0-occlusion)*background.rgb;
    // Back to front, after all opaque intersections are known.
    uint turf = uint(mask.y);
    float facing = smoothstep(0.01,0.15,abs(ray.z));
    if (turf == 0u || facing == 0.0) { return vec4(solid,result.a); }
    for (int order = 14; order >= 0; order--) {
        int i = order;
        if (ray.z < 0.0) { i = 14-order; }
        if ((turf & (1u << uint(i)))==0u) { continue; }
        float id = float(i);
        vec4 place = texelFetch(ledgeTex,ivec2(i,0),0);
        vec4 data = texelFetch(ledgeTex,ivec2(i,1),0);
        float seed = data.x;
        float rand = data.y;
        float h = data.z;
        float z = place.z;
        float r = place.w;
        vec3 center = place.xyz;
        float nearZ = center.z-eye.z;
        if (nearZ*ray.z <= 0.0 || abs(nearZ) >= result.a*abs(ray.z)) { continue; }
        vec3 delta = eye+ray*nearZ/rigDivide(ray.z)-center;
        if (abs(delta.x) > 0.931+0.711*r || abs(delta.y) > 0.97+1.69*r) { continue; }
        float stalk = nearZ/rigDivide(ray.z);
        if (stalk > 0.071 && stalk < result.a && delta.y > 0.051 && delta.y < 0.881) {
            vec2 root = delta.xy-vec2(0.651*r+0.071,0.051);
            float s = root.x/max(0.091,root.y)-0.171*root.y*sin(t*2.0+id);
            float stem = floor(14.0*s);
            float lengthY = (0.191+0.291*hashCell(ivec2(vec2(stem,id))))*bell(0.981*s);
            float d = abs(fract(14.0*s)-0.5)*max(0.091,root.y);
            float blade = (1.0-smoothstep(0.014,0.037+0.009*stalk,d))*(1.0-smoothstep(lengthY-0.041,lengthY,root.y));
            vec3 hay = mix(vec3(0.119,0.039,0.007),vec3(1.31,0.671,0.237),sat(root.y*1.43));
            solid = mix(solid,hay,0.89*blade*facing*smoothstep(0.071,0.23,stalk));
        }
    }
    return vec4(solid,result.a);
}
// Swifts bank on different thermals. Project each pair of tapered,
// articulated wings through the same ray as the terrain.
vec4 swift(float k, float t) {
    float id = hashCell(ivec2(vec2(k,34.0)));
    float phase = t+1.93*id+0.097*k;
    float z = 26.13+6.11*sin(phase)+9.031*id;
    vec3 pos = vec3(-13.17+4.73*cos(phase)+2.631*cos(3.61*k),9.51+2.31*sin(2.0*phase+1.21*k)+1.71*cos(0.71*k),z);
    return vec4(pos,id);
}
vec3 flock(vec3 eye, vec3 ray, vec4 scene, float t, uint lanes) {
    if (lanes == 0u || abs(ray.z) <= 0.01) { return scene.rgb; }
    float m = 0.0;
    uint birds = lanes;
    for (int j = 0; j<23; j++) {
        if (birds==0u) { break; }
        uint bit = birds&(0u-birds);
        float k = float(int(floatBitsToUint(float(bit))>>23u)-127);
        birds = birds&(birds-1u);
        vec4 bird = swift(k,t);
        float id = bird.w;
        float phase = t+1.93*id+0.097*k;
        vec3 pos = bird.xyz;
        float d = (pos.z-eye.z)/rigDivide(ray.z);
        if (d <= 0.0 || d > scene.a) { continue; }
        vec2 q = (eye+ray*d-pos).xy;
        if (dot(q,q) > 0.751) { continue; }
        q = turn(q,sin(phase+k)*0.941)/(0.69+0.371*id);
        float u = abs(q.x)*2.137;
        float flap = 0.19*sin(8.0*t+6.21*id);
        float wing = abs(q.y-u*(flap+0.24-0.24*u))-0.057*(1.0-u);
        float hull = length(vec2(q.x*1.87,q.y))-0.096;
        float aa = clamp(d*rigFov()/max(resolution.y,120.0),0.00001,0.39);
        float body = min(hull,max(wing,u-1.0));
        m = max(m,(1.0-smoothstep(-aa,aa,body))*smoothstep(0.0,0.25,d)*smoothstep(0.01,0.15,abs(ray.z)));
    }
    return mix(scene.rgb,vec3(0.059,0.031,0.049),m);
}
vec4 draw(vec2 uv) {
    vec4 field = reconstruct(uv);
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float t = tau();
    vec4 layer = scree(eye,ray,field,t,uv);
    ivec2 tile = clamp(ivec2(uv*vec2(128.0,72.0)),ivec2(0),ivec2(127,71));
    uint birds = uint(texelFetch(tileTex,tile,0).w);
    vec3 c = flock(eye,ray,layer,t,birds);
    vec3 radiance = c+scatter(eye,ray,layer.a,t);
    float grain = (hashCell(ivec2(floor(uv*resolution)))-0.5)*0.016;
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
