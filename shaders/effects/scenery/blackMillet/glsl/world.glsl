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
uniform float wind;
uniform float ember;
uniform sampler2D poseTex;
uniform sampler2D tilesTex;
uniform sampler2D grainsTex;
uniform sampler2D solarTex;
uniform sampler2D landTex;
uniform sampler2D hillTex;
uniform sampler2D crestTex;
uniform sampler2D clumpTex;
in vec2 v_texCoord;
out vec4 fragColor;

vec4 solarLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(solarTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(solarTex,a,0),texelFetch(solarTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(solarTex,a+ivec2(0,1),0),texelFetch(solarTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

vec4 landLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(landTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(landTex,a,0),texelFetch(landTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(landTex,a+ivec2(0,1),0),texelFetch(landTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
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
    if (!rigChanged()) { return 1.0; }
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

vec3 rigFrame(vec3 p) {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3(1.0/rigFov(),1.0/rigFov(),-1.0);
}

vec3 authoredEye() {
    float phase = 6.28318530718*fract(time);
    return vec3(0.823*(travel-0.5)+0.127*sin(phase),0.933+0.274*altitude+0.21*sq(approach),1.071*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.5);
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    // Keep the film coordinates unchanged at the edges of the fine bristles.
    float focal = 0.946;
    if (rigChanged()) { focal /= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.029*wind*sin(2.0*phase+0.64));
    vec2 yz = turn(vec2(film.y,focal),0.046+0.061*approach);
    vec2 xz = turn(vec2(film.x,yz.y),0.087*sin(phase+0.48));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float bell(float x) { return exp(-x*x); }
float tau() { return 6.28318530718*fract(time); }

vec3 arch(vec3 a, vec3 b, vec3 c, float u) {
    return mix(mix(a,b,u),mix(b,c,u),u);
}
vec3 sundir() { return normalize(vec3(-0.078,0.324,1.0)); }


// Let the awn catch the wind independently of the kernel below it.
// Its taper flattens toward a fine specular tip.
vec4 filament(vec3 eye, vec3 ray, vec3 a, vec3 b, float pixel, vec4 current, int id, int tooth) {
    vec3 q = a-eye;
    vec3 v = b-a;
    vec3 u = v-ray*dot(ray,v);
    float f = sat(-dot(q,u)/max(0.00000001,dot(u,u)));
    vec3 p = q+v*f;
    float z = dot(p,ray);
    if (z<=0.12 || z>current.x+0.001) { return current; }
    vec3 e = p-ray*z;
    float radius = max(0.00076*(1.0-0.84*f),0.521*pixel*z);
    float disc = sq(radius)-dot(e,e);
    if (disc<=0.0) { return current; }
    float depth = z-sqrt(disc);
    if (depth>=current.x) { return current; }
    return vec4(depth,float(id),f,float(tooth)+82.0);
}
// The grain atlas packs only the heads closest to the path.
int grainIndex(int id) {
    if (id<273) { return id/4; }
    if (id>=960 && id<1248) { return id/4-172; }
    return -1;
}

float headDetail(int id, vec3 eye, float depth, float radius) {
    float detail = smoothstep(0.0035,0.016,radius/max(0.01,depth*rigFov()));
    if (id<960) {
        float dolly = length(eye-authoredEye())+max(0.0,1.0-rigFov());
        detail *= smoothstep(0.0,0.31,dolly);
    }
    return detail;
}

// Unroll the husk around the curved spine. The winding wraps on a cell
// boundary so a kernel keeps its shape and heat as the eye circles it.
vec4 huskRelief(float u, vec3 axis, vec3 radial, float seed) {
    vec3 side = normalize(cross(axis,vec3(0.0,0.0,1.0)));
    vec2 ring = vec2(dot(side,radial),dot(cross(axis,side),radial));
    float arc = ring.y/max(0.00001,abs(ring.x)+abs(ring.y));
    if (ring.x<0.0) { arc = 2.0-arc; }
    vec2 shell = vec2(u*(14.3+5.1*seed),arc*1.5+u*6.77+seed);
    vec2 cell = floor(shell-vec2(0.5));
    vec4 crest = vec4(0.46,0.041,0.0,0.0);
    for (int k = 0; k<4; k++) {
        vec2 site = cell+vec2(float(k%2),float(k/2));
        vec2 index = vec2(site.x,site.y-6.0*floor(site.y/6.0));
        float key = hashCell(ivec2(index+vec2(37.0,floor(seed*253.0))));
        vec2 offset = (fract(key*vec2(33.71,117.43))-vec2(0.5))*0.43;
        vec2 delta = shell-site-vec2(0.5)-offset;
        delta.y -= 0.33*delta.x;
        vec2 local = delta*vec2(1.41,1.74);
        float cap = sqrt(sat(1.0-dot(local,local)));
        float barb = (1.0-smoothstep(0.0,0.13,abs(delta.y+0.23*delta.x)))*smoothstep(0.17,0.56,delta.x)*(1.0-smoothstep(0.56,0.77,delta.x));
        float relief = min(1.84,0.46+(0.59+0.42*fract(8.37*key))*cap+0.63*barb);
        if (relief>crest.x) {
            float heat = (0.17+0.93*key)*cap+0.37*barb;
            crest = vec4(relief,heat,local*cap);
        }
    }
    return crest;
}

uvec4 candidates(ivec2 tile, int row) {
    uvec4 x = uvec4(texelFetch(clumpTex,ivec2(tile.x,row),0));
    uvec4 y = uvec4(texelFetch(clumpTex,ivec2(96+tile.y,row),0));
    return x & y;
}

// Solve the closest approach to the arch in the plane normal to the ray.
// Two subarcs keep both sides of the folded blades reachable.
vec4 stalks(vec3 eye, vec3 ray, float depth) {
    ivec2 tile;
    float pitch;
    if (!rigChanged()) {
        tile = clamp(ivec2(floor(ray.xy/ray.z*32.0))+ivec2(48,40),ivec2(0),ivec2(95,79));
        pitch = 1.022/min(resolution.y,1.24*resolution.x);
    } else {
        vec3 localDir = rigFrame(ray);
        tile = clamp(ivec2(floor(localDir.xy/rigDivide(localDir.z)*32.0))+ivec2(48,40),ivec2(0),ivec2(95,79));
        pitch = 1.022*rigFov()/min(resolution.y,1.24*resolution.x);
    }
    vec4 hit = vec4(depth,-1.0,0.0,0.0);
    float reach = length(eye.xz);
    // Preserve page order for closest-hit ties and the distance cutoff.
    uvec2 pages = uvec2(texelFetch(tilesTex,tile,0).xy);
    for (int visit = 0; visit<40; visit++) {
        if ((pages.x | pages.y)==0u) { break; }
        int halfIndex = pages.x==0u ? 1 : 0;
        uint activePages = pages[halfIndex];
        uint nextPage = activePages & (~activePages+1u);
        pages[halfIndex] = activePages & (activePages-1u);
        int g = halfIndex*20+int(floatBitsToUint(float(nextPage)) >> 23u)-127;
        if (g<10) {
            float row = floor(1.5*float(g));
            if (ray.z>0.35 && eye.z+hit.x*ray.z<0.391+0.271*row+0.024*row*row) { continue; }
        } else {
            // The remaining pages step outward in pairs. Include the
            // longest curved head before rejecting all later rows.
            float ring = float((g-10)/2);
            if (reach+hit.x<0.31*ring+0.024*ring*ring-1.15) { break; }
        }
        uvec4 mask = candidates(tile,140+g);
        for (int k = 0; k<4; k++) {
            uint bits = mask[k];
            for (int j = 0; j<24; j++) {
                if (bits==0u) { break; }
                uint first = bits & (~bits+1u);
                int id = g*96+k*24+int(floatBitsToUint(float(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                int organ = id%4;
                vec4 root = texelFetch(poseTex,ivec2(0,id),0);
                vec3 a = root.xyz-eye;
                if (id<960 && ray.z>0.35 && a.z>hit.x*ray.z+0.83) { continue; }
                vec4 elbow = texelFetch(poseTex,ivec2(1,id),0);
                vec4 tip = texelFetch(poseTex,ivec2(2,id),0);
                vec3 b = elbow.xyz-eye;
                vec3 c = tip.xyz-eye;
                int stem = grainIndex(id);
                if (organ==1 && stem>=0) {
                    uvec4 seeds = candidates(tile,stem);
                    for (int m = 0; m<3; m++) {
                        uint word = seeds[m];
                        for (int stepIndex = 0; stepIndex<24; stepIndex++) {
                            if (word==0u) { break; }
                            uint lsb = word & (~word+1u);
                            int tooth = m*24+int(floatBitsToUint(float(lsb))>>23u)-127;
                            word = word & (word-1u);
                            vec4 baseSeed = texelFetch(grainsTex,ivec2(tooth*3,stem),0);
                            vec3 seg = texelFetch(grainsTex,ivec2(tooth*3+1,stem),0).xyz-baseSeed.xyz;
                            if (stem<12 || stem>=68) {
                                vec3 spike = texelFetch(grainsTex,ivec2(tooth*3+2,stem),0).xyz;
                                hit = filament(eye,ray,baseSeed.xyz+0.517*seg,spike,pitch,hit,id,tooth);
                            }
                            vec3 offset = baseSeed.xyz-eye;
                            vec3 proj = seg-ray*dot(ray,seg);
                            float s = sat(-dot(offset,proj)/max(0.0000001,dot(proj,proj)));
                            vec3 e = offset+seg*s;
                            float drop = dot(e,ray);
                            vec3 delta = e-drop*ray;
                            float seedWidth = baseSeed.w*(0.043+0.89*sqrt(sat(1.0-sq(3.04*s-0.765))))*(1.0-0.731*s);
                            float radius = max(seedWidth,pitch*drop*(0.36+0.17*(1.0-s)));
                            float d2 = dot(delta,delta);
                            if (drop<0.12 || d2>radius*radius) { continue; }
                            float nearZ = drop-sqrt(max(0.0,radius*radius-d2));
                            if (nearZ<hit.x) { hit = vec4(nearZ,float(id),s,float(tooth)+2.0); }
                        }
                    }
                }
                vec3 q = a-ray*dot(a,ray);
                vec3 v = 2.0*(b-a);
                vec3 w = a+c-2.0*b;
                vec3 qv = v-ray*dot(v,ray);
                vec3 qw = w-ray*dot(w,ray);
                for (int h = 0; h<2; h++) {
                    float lo = 0.5*float(h);
                    vec3 start = q+lo*(qv+qw*lo);
                    vec3 dir = qv+qw*(0.5+2.0*lo);
                    float u = lo+clamp(-dot(start,dir)/max(0.000001,dot(dir,dir)),0.0,0.5);
                    for (int it = 0; it<2; it++) {
                        vec3 local = q+u*(qv+u*qw);
                        vec3 tangent = qv+2.0*u*qw;
                        u = clamp(u-dot(local,tangent)/max(0.000001,dot(tangent,tangent)),lo,lo+0.5);
                    }
                    if (u==0.5 && dot(q+0.5*(qv+0.5*qw),qv+qw)*(float(h)-0.5)>0.0) { continue; }
                    vec3 p = a+u*(v+u*w);
                    float z = dot(p,ray);
                    if (z<0.12 || z>hit.x+4.78*root.w) { continue; }
                    vec3 diff = ray*z-p;
                    float width = root.w;
                    if (organ==0) { width *= 1.0-0.51*u; }
                    if (organ==1) { width *= (0.29+0.74*sqrt(sat(1.0-sq(2.0*u-1.0))))*(1.0-0.48*u*u); }
                    if (organ>=2) {
                        width *= (0.46+0.54*abs(cos(tip.w*8.0+u*4.287)))*(0.731+1.23*u)*(1.0-u*u);
                    }
                    float distance2 = dot(diff,diff);
                    float bound = width*1.92;
                    if (organ==1 && stem>=0) { width *= 0.51; }
                    if (distance2>sq(bound+pitch*z)) { continue; }
                    vec3 bt = normalize(cross(v+2.0*u*w,ray));
                    float across = dot(diff,bt)/max(width,pitch*z);
                    float form = 0.0;
                    if (organ==1 && stem<0) {
                        float roll = 0.36*across+tip.w;
                        float kernel = u*22.0+roll+0.41*sin(13.0*u+elbow.w*31.0);
                        float key = hashCell(ivec2(vec2(floor(kernel),float(id))));
                        float d = abs(fract(kernel)-0.5);
                        float awn = sin(6.2831853*(kernel*2.0+roll*3.41+across*across));
                        float barbs = smoothstep(0.81-2.0*pitch*z,0.99,awn);
                        float spine = width;
                        width *= 0.539+key*0.171+0.412*sqrt(sat(1.0-4.0*d*d))+0.216*barbs*key;
                        form = key+0.161*barbs;
                        float detail = headDetail(id,eye,z,root.w);
                        if (detail>0.0) {
                            vec3 axis = normalize(v+2.0*u*w);
                            vec4 crest = huskRelief(u,axis,bt*sign(across),tip.w);
                            width = mix(width,spine*crest.x,detail);
                            form = mix(form,crest.y,detail);
                        }
                    }
                    width = max(width,0.46*pitch*z);
                    if (distance2>width*width) { continue; }
                    float front = z-sqrt(max(0.0,width*width-distance2));
                    if (front<hit.x) { hit = vec4(front,float(id),u,form); }
                }
            }
        }
    }
    return hit;
}

// Reflect only the fine ash texture at the edge of its atlas. The
// underlying ground follows the same world coordinates as the roots.
float groundLift(vec2 p) {
    return 0.071*sin(0.64*p.x+0.43*p.y)+0.19*smoothstep(1.67,7.32,p.y)*(0.31+sin(p.x*0.81+0.13*p.y));
}
vec4 bedAt(vec2 p) {
    vec2 uv = (p*58.0+vec2(320.0,83.0))/vec2(640.0,720.0);
    if (min(uv.x,uv.y)>=0.0 && max(uv.x,uv.y)<=1.0) { return landLinear(uv); }
    vec2 beyond = uv-clamp(uv,vec2(0.0),vec2(1.0));
    uv += beyond.yx*vec2(0.37,-0.29);
    vec2 folded = vec2(1.0)-abs(2.0*fract(uv*0.5)-vec2(1.0));
    vec2 local = (folded*vec2(640.0,720.0)-vec2(320.0,83.0))/58.0;
    vec4 sampleBed = landLinear(folded);
    sampleBed.x += groundLift(p)-groundLift(local);
    return sampleBed;
}
float terrain(vec3 eye, vec3 ray) {
    if (ray.y> -0.038) { return 99.0; }
    float a = max(0.25,(eye.y-0.35)/(-ray.y));
    float d = a;
    // Trace across the field on lateral walks and beyond the front row.
    float spread = max(1.0-smoothstep(0.31,0.56,ray.z),
        smoothstep(0.65,4.0,max(abs(eye.x),abs(eye.z))));
    spread = max(spread,smoothstep(1.48,2.35,eye.y));
    float extent = mix(5.43,16.0,spread);
    for (int j = 0; j<61; j++) {
        vec3 p = eye+ray*d;
        if (p.z>10.73+spread*max(5.0,eye.z) || abs(p.x-eye.x*spread)>extent || d>22.0) { break; }
        float y = p.y-bedAt(p.xz).x;
        if (y<=0.0) {
            for (int k = 0; k<4; k++) {
                float mid = (a+d)*0.5;
                vec3 hit = eye+ray*mid;
                if (hit.y>bedAt(hit.xz).x) { a = mid; } else { d = mid; }
            }
            return d;
        }
        a = d;
        // A shallow ray crosses more ground per vertical step. Restrict
        // the near steps to the width of the clinker height samples.
        float footprint = mix(0.058,0.016,smoothstep(0.12,0.38,-ray.y));
        d += footprint+max(y-0.041,0.0)*0.84;
    }
    return 99.0;
}
vec3 cinder(vec3 p, vec3 ray) {
    vec4 at = bedAt(p.xz);
    vec2 e = vec2(0.018,0.0);
    float dx = bedAt(p.xz-e).x-bedAt(p.xz+e).x;
    float dz = bedAt(p.xz-e.yx).x-bedAt(p.xz+e.yx).x;
    float grit = noise2(p.xz*117.19);
    vec3 n = normalize(vec3(dx+0.019*(grit-0.5),0.036,dz));
    float skylight = 0.046+0.331*sq(sat(dot(n,sundir())));
    float fleck = pow(sat(dot(reflect(ray,n),sundir())),13.0)*sq(grit);
    vec3 ash = vec3(0.279,0.257,0.246)*(0.118+1.01*at.g*grit)*skylight;
    return ash+vec3(0.54,0.426,0.321)*fleck+vec3(0.742,0.072,0.018)*ember*at.w;
}
// Continue the forward projection from its last pixel centre around
// the ash field to its first. The two end samples belong to the front.
float ridgeEdge() { return atan(639.5/424.0); }
float ridgePitch() { return (6.28318530718-2.0*ridgeEdge())/2049.0; }

vec2 ridgeDirection(float column) {
    float angle = ridgeEdge()+(column-1279.0)*ridgePitch();
    return vec2(sin(angle),cos(angle));
}

// Each row advances in Z across the original field. At its sides
// ease into radial steps without changing the signed world coordinates.
vec3 ridgeStep(vec3 eye, vec2 bearing) {
    float forward = smoothstep(0.04,0.50,bearing.y);
    float advance = mix(0.78,bearing.y,forward);
    return vec3(bearing/advance,min(7.5,eye.z*forward));
}

vec2 ridgeCoords(vec2 p) {
    float reach = length(p);
    float side = 1.0-smoothstep(0.04,0.50,p.y/max(0.0001,reach));
    return vec2(p.x+0.47*side*p.y,mix(p.y,0.78*reach,side));
}

// Smooth departure weight so the rest frame stays exact while camera moves
// enter the skirt and interpolated ridge intersection without a jump.
float frontierWeight() {
    if (!rigChanged()) { return 0.0; }
    vec3 offset = -viewMatrix[3].xyz;
    vec3 pos = vec3(dot(viewMatrix[0].xyz,offset),dot(viewMatrix[1].xyz,offset),dot(viewMatrix[2].xyz,offset));
    float turnDelta = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    float shiftDelta = length(pos-vec3(0.0,0.0,5.0));
    return smoothstep(0.0,0.035,turnDelta+0.2*shiftDelta+abs(viewTanHalfFov-0.5773502691896258));
}

float hillSampleH(int col, int row) {
    return texelFetch(hillTex,ivec2(col,clamp(row,0,191)),0).x;
}

// Match the near ash bed across the terrain-to-ridge skirt before rising
// into the first foothill crest.
float frontierHeight(vec2 p, float depth, float hillH, float w) {
    if (w<=0.0 || depth>=15.0) { return hillH; }
    float skirt = smoothstep(10.5,15.0,depth);
    return mix(hillH,mix(bedAt(p).x,hillH,skirt),w);
}

// Recover the extended ash surface when a downward ray reaches the first
// ridge ring already below ground level, avoiding a vertical slice wall.
vec3 frontierBed(vec3 eye, vec3 ray, float maxT) {
    float d = maxT;
    bool found = false;
    if (ray.y< -0.0005) {
        float tLo = max(0.25,(eye.y-0.45)/(-ray.y));
        if (tLo<maxT) {
            d = tLo;
            float prevD = d;
            float stepSize = max(0.05,(maxT-tLo)/24.0);
            for (int s = 0; s<25; s++) {
                vec3 p = eye+ray*d;
                float y = p.y-bedAt(p.xz).x;
                if (y<=0.0) {
                    if (s>0) {
                        float lo = prevD;
                        float hi = d;
                        for (int b = 0; b<4; b++) {
                            float mid = 0.5*(lo+hi);
                            vec3 hp = eye+ray*mid;
                            if (hp.y>bedAt(hp.xz).x) { lo = mid; } else { hi = mid; }
                        }
                        d = hi;
                    }
                    found = true;
                    break;
                }
                prevD = d;
                if (prevD>=maxT) { break; }
                d = min(maxT,d+max(stepSize,max(y-0.041,0.0)*0.84));
            }
        }
    }
    vec3 hitPos = eye+ray*d;
    if (!found) { hitPos.y = bedAt(hitPos.xz).x; }
    vec3 col = cinder(hitPos,ray);
    return mix(col,vec3(0.193,0.188,0.191),veil*smoothstep(0.74,7.11,d)*0.96);
}

vec3 ridgeNormal(vec3 eye, vec3 stride, int col, float depth, float delta, float slope) {
    float dx = delta*424.0/max(depth-stride.z,1.0);
    vec3 n = normalize(vec3(-dx,1.0,dx*stride.x-slope));
    if (col>=1279) {
        vec3 left = ridgeStep(eye,ridgeDirection(float(col)));
        vec3 right = ridgeStep(eye,ridgeDirection(float(col+1)));
        vec2 crossStep = (depth-right.z)*right.xy-(depth-left.z)*left.xy;
        vec3 across = vec3(crossStep.x,delta,crossStep.y);
        vec3 away = vec3(stride.x,slope,stride.y);
        n = normalize(cross(away,across));
    }
    return n;
}

vec3 ridgeColor(vec3 n, float x, float y, float z, float layer, float t) {
    float key = sat(dot(n,normalize(vec3(-0.64,0.479,0.57))));
    float grit = noise2(vec2(x*12.6+y*8.11,y*29.0));
    float fold = sq(noise2(vec2(x*2.913-y*3.81+2.31*layer,y*6.4+z*0.22)));
    vec3 stone = vec3(0.097,0.089,0.088)*(0.341+0.83*layer+0.87*fold)*(0.36+0.844*key)*(0.538+0.78*grit);
    float breeze = noise2(vec2(0.57*x+0.43*sin(t)+0.42*layer,3.63*y+0.17*cos(t)));
    float smoke = bell((y-1.21-1.19*layer)*1.69)*smoothstep(10.0,19.0,z)*(0.46+0.91*breeze);
    float veilZ = sat(0.171+0.617*smoke+0.318*smoothstep(25.0,63.0,z));
    vec3 colOut = mix(stone,vec3(0.311,0.314,0.339),veilZ);
    colOut += vec3(0.135,0.035,0.016)*ember*exp(-0.45*abs(z-32.3));
    return colOut;
}

// Intersect a sloping ray with the ridge profile before adding the
// smoke layer. Reconstruct the cross-slope normal in physical units.
vec3 frontier(vec3 eye, vec3 ray, vec2 uv) {
    vec3 sky = solarLinear(uv).rgb;
    float run = length(ray.xz);
    if (run<0.00001) { return sky; }
    vec3 stride = vec3(0.0,1.0,min(eye.z,7.5));
    float riseStep = 0.0;
    float ix = 0.0;
    if (ray.z>0.0 && abs(ray.x)*424.0<=639.5*ray.z) {
        vec2 slope = ray.xy/ray.z;
        stride.x = slope.x;
        riseStep = slope.y;
        ix = clamp(slope.x*424.0+639.5,0.0,1279.0);
    } else {
        vec2 bearing = ray.xz/run;
        stride = ridgeStep(eye,bearing);
        riseStep = ray.y*length(stride.xy)/run;
        float angle = atan(ray.x,ray.z);
        if (angle<0.0) { angle += 6.28318530718; }
        ix = clamp(1279.0+(angle-ridgeEdge())/ridgePitch(),1279.0,3328.0);
    }
    if (riseStep>0.349 && !rigChanged()) { return sky; }
    float w = frontierWeight();
    float t = tau();
    int col = int(ix)%3328;
    int neighbor = (col+1)%3328;
    float blend = fract(ix);
    vec3 heat = vec3(0.0);
    for (int j = 0; j<48; j++) {
        vec4 h0 = texelFetch(crestTex,ivec2(col,j),0);
        vec4 h1 = texelFetch(crestTex,ivec2(neighbor,j),0);
        vec4 z4 = vec4(8.5,8.83,9.16,9.49)+vec4(float(j)*1.32);
        vec4 y4 = vec4(eye.y)+(z4-vec4(stride.z))*riseStep;
        vec4 line = mix(h0,h1,blend)-y4;
        bool inSkirt = w>0.0 && j<6;
        if (max(max(line.x,line.y),max(line.z,line.w))<0.0) {
            if (!inSkirt || min(min(y4.x,y4.y),min(y4.z,y4.w))>0.45) { continue; }
        }
        for (int k = 0; k<4; k++) {
            if (line[k]<0.0 && (!inSkirt || y4[k]>0.45)) { continue; }
            int row = 4*j+k;
            ivec2 i = ivec2(col,row);
            vec4 a = texelFetch(hillTex,i,0);
            vec4 b = texelFetch(hillTex,ivec2(neighbor,row),0);
            vec4 survey = mix(a,b,blend);
            float depth = z4[k];
            vec2 p = eye.xz+(depth-stride.z)*stride.xy;
            if (col<1279 && eye.z<=7.5) { p.y = depth; }
            vec2 ridge = ridgeCoords(p);
            float x = ridge.x;
            float z = ridge.y;
            float y = y4[k];
            float hCurr = frontierHeight(p,depth,survey.x,w);
            float rise = y-hCurr;
            if (survey.y>0.001) {
                float flame = noise2(vec2(6.83*x+0.71*sin(t*4.0+4.47*y),11.7*y+2.51*cos(t*2.0)));
                float lick = noise2(vec2(18.0*x+0.36*cos(6.0*t+y),19.0*y-0.88*sin(4.0*t)));
                float span = 0.69*survey.y*(0.28+0.72*sq(flame+0.173*lick));
                float hot = smoothstep(-0.067,0.043,span-max(rise,0.0));
                heat += ember*vec3(3.47,0.597,0.044)*sq(survey.y)*(0.08+sq(lick))*hot;
            }
            if (rise>0.0) { continue; }
            if (w<=0.0 || row==0) {
                float along = hillSampleH(col,row+1)-hillSampleH(col,row-1);
                vec3 n = ridgeNormal(eye,stride,col,depth,b.x-a.x,along/0.66);
                vec3 rock = ridgeColor(n,x,y,z,survey.z,t);
                if (w<=0.0) { return rock+heat; }
                float t0 = max(0.25,(depth-stride.z)*length(stride.xy)/run);
                return mix(rock,frontierBed(eye,ray,t0),w)+heat;
            }
            // Linearly refine the crossing between row-1 and row so steep
            // downward views intersect a smooth continuous ridge profile.
            vec4 aPrev = texelFetch(hillTex,ivec2(col,row-1),0);
            vec4 bPrev = texelFetch(hillTex,ivec2(neighbor,row-1),0);
            vec4 surveyPrev = mix(aPrev,bPrev,blend);
            float depthPrev = depth-0.33;
            float yPrev = y-0.33*riseStep;
            vec2 pPrev = eye.xz+(depthPrev-stride.z)*stride.xy;
            if (col<1279 && eye.z<=7.5) { pPrev.y = depthPrev; }
            float hPrev = frontierHeight(pPrev,depthPrev,surveyPrev.x,w);
            float prevRise = yPrev-hPrev;
            float alpha = (prevRise>0.0) ? sat(prevRise/max(0.00001,prevRise-rise)) : 1.0;
            float alphaHit = mix(1.0,alpha,w);
            float depthHit = mix(depthPrev,depth,alphaHit);
            float yHit = mix(yPrev,y,alphaHit);
            vec4 surveyHit = mix(surveyPrev,survey,alphaHit);
            vec2 pHit = eye.xz+(depthHit-stride.z)*stride.xy;
            if (col<1279 && eye.z<=7.5) { pHit.y = depthHit; }
            vec2 ridgeHit = ridgeCoords(pHit);
            float xHit = ridgeHit.x;
            float zHit = ridgeHit.y;

            float hPlus = mix(hillSampleH(col,row+1),hillSampleH(neighbor,row+1),blend);
            float hMinus2 = (row>1) ? mix(hillSampleH(col,row-2),hillSampleH(neighbor,row-2),blend) : surveyPrev.x;
            float spanCurr = (row==191) ? 0.33 : 0.66;
            float spanPrev = (row<=1) ? 0.33 : 0.66;
            float alongSlope = mix((survey.x-hMinus2)/spanPrev,(hPlus-surveyPrev.x)/spanCurr,alphaHit);
            float dxDiff = mix(bPrev.x-aPrev.x,b.x-a.x,alphaHit);
            vec3 n = ridgeNormal(eye,stride,col,depthHit,dxDiff,alongSlope);
            if (w<1.0) {
                float originalSlope = (hillSampleH(col,row+1)-aPrev.x)/0.66;
                vec3 initial = ridgeNormal(eye,stride,col,depth,b.x-a.x,originalSlope);
                n = normalize(mix(initial,n,w));
            }
            vec3 colOut = ridgeColor(n,xHit,yHit,zHit,surveyHit.z,t);
            float skirtBlend = w*(1.0-smoothstep(10.5,15.0,depthHit));
            if (skirtBlend>0.0) {
                vec3 hitPos = vec3(pHit.x,yHit,pHit.y);
                float tHit = length(hitPos-eye);
                vec3 bedCol = cinder(hitPos,ray);
                bedCol = mix(bedCol,vec3(0.193,0.188,0.191),veil*smoothstep(0.74,7.11,tHit)*0.96);
                colOut = mix(colOut,bedCol,skirtBlend);
            }
            return colOut+heat;
        }
    }
    return sky+heat;
}
vec3 husk(vec4 hit, vec3 eye, vec3 ray) {
    int id = int(hit.y);
    int organ = id%4;
    vec4 a = texelFetch(poseTex,ivec2(0,id),0);
    vec4 b = texelFetch(poseTex,ivec2(1,id),0);
    vec4 c = texelFetch(poseTex,ivec2(2,id),0);
    float u = hit.z;
    vec3 center = arch(a.xyz,b.xyz,c.xyz,u);
    vec3 p = eye+hit.x*ray;
    vec3 axis = normalize(mix(b.xyz-a.xyz,c.xyz-b.xyz,u));
    float kernel = hit.w;
    float bristle = 0.0;
    if (organ==1 && hit.w>1.5) {
        bool silk = hit.w>=82.0;
        int tooth = int(hit.w)-2;
        if (silk) { tooth -= 80; }
        int stem = grainIndex(id);
        vec4 baseSeed = texelFetch(grainsTex,ivec2(tooth*3,stem),0);
        vec4 endSeed = texelFetch(grainsTex,ivec2(tooth*3+1,stem),0);
        if (silk) {
            vec3 spike = texelFetch(grainsTex,ivec2(tooth*3+2,stem),0).xyz;
            vec3 pivot = mix(baseSeed.xyz,endSeed.xyz,0.517);
            baseSeed = vec4(pivot,baseSeed.w);
            endSeed = vec4(spike,endSeed.w);
        }
        center = mix(baseSeed.xyz,endSeed.xyz,u);
        axis = normalize(endSeed.xyz-baseSeed.xyz);
        kernel = endSeed.w;
        bristle = smoothstep(0.49,0.631,u);
        if (silk) { bristle = 1.0; }
    }
    vec3 radial = normalize(p-center);
    vec3 n = radial;
    if (organ==1 && grainIndex(id)<0) {
        float detail = headDetail(id,eye,hit.x,a.w);
        if (detail>0.0) {
            vec4 crest = huskRelief(u,axis,radial,c.w);
            n += detail*(axis*crest.z+cross(axis,radial)*crest.w);
            kernel = mix(kernel,crest.y,detail);
            bristle = detail*smoothstep(0.41,1.09,crest.x);
        }
    }
    float az = dot(radial,normalize(cross(axis,vec3(0.17,0.13,1.0))));
    vec2 st = vec2(az,u);
    float grain = noise2(st*vec2(11.57,164.31)+vec2(35.0*c.w));
    float fiber = noise2(st*vec2(32.3,13.4)+vec2(7.3*grain,0.0));
    float chop = noise2(st*vec2(5.3,38.7));
    float curl = 0.079*grain+0.094*sin(az*16.1+u*4.7);
    n = normalize(n+axis*curl+vec3(0.19*(fiber-0.5)));
    float sheen = pow(sat(dot(reflect(ray,n),sundir())),13.0);
    float edge = pow(1.0-sat(-dot(n,ray)),3.0);
    float gloss = 0.737*sheen+0.241*edge+0.179*pow(sat(n.y),4.0)*chop;
    // Lengthwise fire-polished fibers split the lobe along the stalk.
    vec3 halfLight = normalize(sundir()-ray+vec3(0.00001,0.0,0.0));
    float ribbon = bell(dot(halfLight,axis)*5.3)*pow(sat(dot(n,halfLight)),4.0);
    gloss += (0.71+0.85*chop)*ribbon*(0.04+0.52*sq(fiber));
    float diffuse = 0.543+1.01*sat(dot(n,sundir()));
    vec3 col = vec3(0.107,0.092,0.084)*(0.35+0.81*chop)*diffuse*(0.54+0.81*fiber);
    col += vec3(0.917,0.831,0.758)*gloss*(0.31+1.4*grain);
    float glow = 0.087*smoothstep(0.734,0.892,grain+0.171*chop)*fiber;
    if (organ==1) {
        col += vec3(0.658,0.46,0.32)*grain*(0.19+0.74*kernel)*bristle;
        float seam = sin(149.0*u+az*4.21+1.83*chop);
        float hot = smoothstep(0.551,0.867,0.557*kernel+0.31*grain+0.221*chop+0.097*seam);
        float burn = 0.526+0.326*sin(3.0*tau()+float(id)*4.71-6.41*u);
        col *= vec3(0.93,0.803,0.747);
        float shell = smoothstep(0.11,0.71,dot(sundir(),n)+0.37)*kernel;
        col += vec3(0.369,0.062,0.017)*shell*(0.16+0.738*grain);
        col += vec3(0.327,0.019,0.007)*grain*(0.08+edge)*kernel;
        glow += smoothstep(0.03,0.91,hot)*(0.112+1.32*sq(grain)+0.71*edge+0.54*bristle)*burn;
    }
    if (organ>=2) {
        float rib = exp(-sq((az+0.17)*16.3));
        float line = noise2(vec2(53.0*az,11.3*u));
        col *= 0.41+0.79*line+0.42*rib;
        col += vec3(0.178,0.135,0.127)*edge*line;
    }
    if (organ==1) {
        col += vec3(1.81,1.13,0.766)*edge*sq(kernel)*pow(fiber,3.0);
        glow += 0.43*sq(kernel)*bristle*edge;
    }
    if (organ==1 && bristle<0.529) {
        float glint = smoothstep(0.61,0.907,0.46*fiber+0.41*grain+0.48*kernel);
        col += vec3(0.991,0.593,0.372)*pow(sat(dot(halfLight,n)),5.71)*glint;
        glow += 0.108*glint*sq(0.54+0.51*kernel);
    }
    if (organ==1 && hit.w>1.5) {
        float stripe = 0.68+0.32*cos(az*11.76+1.69*u);
        float scale = 0.33+0.64*stripe*sq(0.42+0.75*chop);
        col *= scale;
        glow *= (0.469+0.64*scale+0.37*bristle);
        float rim = sat(0.35+dot(n,normalize(vec3(-0.429,0.75,0.43))));
        col += vec3(0.471,0.184,0.043)*sq(rim)*grain;
        if (hit.w>=82.0) {
            col += vec3(0.414,0.213,0.082)*pow(fiber,3.0);
            glow += 0.28*sq(kernel);
            float taper = (0.26+0.89*kernel)*(1.0-0.65*u);
            glow *= taper;
            col *= 0.075+0.61*taper;
        }
    }
    col += ember*vec3(2.161,0.093,0.027)*glow;
    return col*(0.27+0.73*smoothstep(-0.03,0.68,p.y));
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float d = terrain(eye,ray);
    vec4 hit = stalks(eye,ray,d);
    vec3 color = vec3(0.0);
    if (hit.y>=0.0) { color = husk(hit,eye,ray); }
    else if (d<50.0) { color = cinder(eye+ray*d,ray); }
    else { color = frontier(eye,ray,uv); }
    if (hit.x<40.0) {
        color = mix(color,vec3(0.193,0.188,0.191),veil*smoothstep(0.74,7.11,hit.x)*0.96);
    }
    // Feather the distant ash into the ridge when looking down on the field.
    if (hit.y<0.0 && d<50.0 && eye.y>1.48) {
        float fade = smoothstep(1.48,2.35,eye.y)*smoothstep(7.0,14.5,length(ray.xz)*d);
        if (fade>0.0) { color = mix(color,frontier(eye,ray,uv),fade); }
    }
    return vec4(color,hit.x);
}

void main() { fragColor = draw(v_texCoord); }
