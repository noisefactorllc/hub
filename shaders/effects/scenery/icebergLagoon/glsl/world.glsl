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
uniform float icebergs;
uniform float glacierBlue;
uniform float ripples;
uniform float twilight;
uniform float warmth;
uniform sampler2D floeTex;
uniform sampler2D groupTex;
uniform sampler2D ridgeTex;
uniform sampler2D grainTex;
uniform sampler2D cloudTex;
uniform sampler2D stonesTex;
uniform sampler2D mirrorTex;
uniform sampler2D bandsTex;
uniform sampler2D boundTex;
uniform sampler2D peaksTex;
uniform sampler2D cornersTex;
in vec2 v_texCoord;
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


float swing() {
    if (!rigChanged()) { return 0.0; }
    // Resolve the quarter-turn through the dominant component. The
    // matrix can carry a signed zero exactly on the transverse axis.
    float x = -viewMatrix[0].z;
    float z = viewMatrix[2].z;
    if (abs(x)>abs(z)) { return sign(x)*(1.57079632679-atan(z/abs(x))); }
    if (abs(z)<0.000001) { return 0.0; }
    return atan(x,z);
}

float survey() {
    float pitch = abs(viewMatrix[1].z);
    // A frustum containing the pole needs all longitudes. Overscan
    // the wrap by a texel on either side for the filtered lookups.
    float lens = max(0.0,rigFov()-1.0);
    float pole = pitch+0.235*lens;
    return min(6.31,2.24+1.19*lens+4.07*smoothstep(0.31,0.84,pole));
}

float principal(float a) {
    return a-6.28318530718*floor(a/6.28318530718+0.5);
}

float bearingOf(vec3 ray) {
    if (!rigChanged()) { return atan(ray.x, max(0.00001, ray.z)); }
    return principal(atan(ray.x,ray.z)+0.479-swing())-0.479;
}

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float wrapMod(float x, float m) { return x-m*floor(x/m); }
float bell(float x) { return exp(-x*x); }
float phase() { return 6.28318530718*fract(time); }
float shore(float x) {
    float t = x*0.2617993878;
    return 2.411+0.191*sin(t)+0.139*sin(3.0*t+0.36)+0.085*sin(8.0*t+2.17);
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

vec4 mineral(vec2 p) {
    vec2 q = abs(fract(p*0.5)*2.0-vec2(1.0))*574.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(grainTex,i,0),texelFetch(grainTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(grainTex,i+ivec2(0,1),0),texelFetch(grainTex,i+ivec2(1,1),0),f.x),f.y);
}

vec3 skyLight(vec3 ray) {
    float az = bearingOf(ray);
    vec2 q = clamp(vec2(((az+0.479)/survey()+0.5)*704.0,sqrt(abs(ray.y))*176.0)-vec2(0.5),vec2(0.0),vec2(702.99,174.99));
    ivec2 uv = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(cloudTex,uv,0).rgb,texelFetch(cloudTex,uv+ivec2(1,0),0).rgb,f.x),
        mix(texelFetch(cloudTex,uv+ivec2(0,1),0).rgb,texelFetch(cloudTex,uv+ivec2(1,1),0).rgb,f.x),f.y);
}

vec4 massif(ivec2 p) {
    return texelFetch(ridgeTex,clamp(p,ivec2(0),ivec2(1791,160)),0);
}

// Follow a radial cross-section through the moraine, tongue and cirque.

vec3 valley(vec3 ray) {
    vec3 col = skyLight(ray);
    if (ray.y > 0.41) { return col; }
    float az = bearingOf(ray) + 0.479;
    float x = clamp((az / survey() + 0.5) * 1792.0 - 0.5, 0.0, 1790.99);
    float y = max(-0.017, ray.y);
    for (int group = 0; group < 5; group++) {
        ivec2 tile = ivec2(int(x),group);
        vec4 tops = mix(texelFetch(boundTex,tile,0),texelFetch(boundTex,tile+ivec2(1,0),0),fract(x));
        for (int m = 0; m < 4; m++) {
            if (tops[m]<y) { continue; }
            int row = group*32+m*8;
            float lastH = -0.033;
            for (int k = 0; k <= 8; k++) {
                int i = row+k;
                ivec2 cell = ivec2(int(x), i);
                vec4 a = massif(cell);
                vec4 b = massif(cell + ivec2(1, 0));
                float h = mix(a.x, b.x, fract(x));
                if (h >= y) {
                    float v = sat((y - lastH) / max(0.00001, h - lastH));
                    vec4 data = mix(a, b, fract(x));
                    vec4 previous = mix(massif(cell - ivec2(0, 1)), massif(cell + ivec2(1, -1)), fract(x));
                    vec4 soil = mix(previous, data, v);
                    float dz = h - lastH;
                    float dx = mix(massif(cell+ivec2(1,-1)).x-massif(cell-ivec2(0,1)).x,b.x-a.x,v);
                    float hard = 1.0-smoothstep(0.12,0.671,soil.y);
                    vec3 n = normalize(vec3(-dx*(236.0+246.0*hard), 1.0, -dz*(59.0+46.0*hard)));
                    float sun = sat(dot(n, normalize(vec3(-0.92, 0.21, 0.053))));
                    float snow = smoothstep(0.179, 0.543, soil.y - (0.38 - 0.213 * soil.w) * (1.0 - n.y) + 0.40 * (soil.z - 0.72));
                    // Crisp dark Icelandic basalt ridges contrasting with bright blue-white glacier tongue.
                    vec3 rock = vec3(0.021, 0.029, 0.046) * (0.68 + 0.88 * soil.z);
                    vec3 crevasse = mix(vec3(0.076, 0.121, 0.173), vec3(0.234, 0.276, 0.337), smoothstep(0.22, 0.78, soil.z));
                    vec3 outcrop = mix(rock, crevasse, snow);
                    vec3 key = vec3(0.31, 0.36, 0.43) * (0.64 + 0.36 * sat(n.y)) + vec3(0.68, 0.461, 0.321) * sun * (0.55 + 0.55 * twilight);
                    // Light trapped in the blue snout keeps steep, shaded
                    // cavities translucent even below the powder line.
                    vec3 scatter = vec3(0.062,0.125,0.173)*(0.41+0.764*sat(soil.z));
                    outcrop = mix(outcrop,scatter,soil.w*(0.91-0.82*snow));
                    outcrop *= key;
                    vec4 talus = mineral(vec2(az*2.381+0.009*soil.z,0.911*y+0.113*float(i)));
                    float ashLine = smoothstep(0.59,0.78,talus.y+0.23*(1.0-talus.z));
                    outcrop *= (0.68+0.641*talus.x)*(1.0-snow*ashLine*0.409);
                    outcrop += vec3(0.006,0.011,0.024)*(1.0-snow)*sq(sat(1.0-n.y));
                    float f = float(i) / 160.0;
                    // The distant slopes share the horizon skylight.
                    float haze = smoothstep(0.08, 1.0, f) * (0.129 + 0.107 * (1.0 - smoothstep(-0.005, 0.11, ray.y)));
                    vec3 horizonMist = mix(col, vec3(0.048, 0.078, 0.126), 0.93);
                    return mix(outcrop, horizonMist, haze);
                }
                lastH = h;
            }
        }
    }
    return col;
}

vec4 slab(int i, int j) { return texelFetch(floeTex,ivec2(j,i),0); }

vec3 relative(vec3 p, vec3 origin) {
    vec3 delta = p-origin;
    return vec3(wrapMod(delta.x+12.0,24.0)-12.0,delta.yz);
}

// Lobes of ablation in the local frame of each floe. The same
// ellipsoids carve the silhouette, its reflection and the buried edge.
vec4 pocket(int i, int k) {
    float a = hashCell(ivec2(vec2(float(i),float(k)+43.0)));
    float b = hashCell(ivec2(vec2(float(i),float(k)+63.0)));
    if (k==0) { return vec4(-0.416+0.27*b,0.192+0.144*a,-0.723+0.107*b,0.154+0.071*a); }
    if (k==1) { return vec4(0.216+0.22*b,0.174+0.15*a,-0.731+0.137*b,0.174+0.071*a); }
    return vec4(0.23*(b-0.5),0.213+0.12*a,-0.732,0.166+0.081*b);
}

vec3 stretch(int k) {
    if (k==2) { return vec3(0.881,0.721,1.19); }
    return vec3(0.811,0.51,1.1);
}

// Intersect the front and rear faces of each convex cut, retaining
// the entry facet and the chord length through cold ice.
vec4 traceIce(vec3 eye, vec3 ray, float limit, bool gems, bool secondary) {
    vec4 best = vec4(limit,-1.0,0.0,0.0);
    // Intersect each slab in the direction of travel. Near parallel
    // rays use the full segment, leaving the final test to the hull.
    float sense = 2.0*step(0.0,ray.z)-1.0;
    float dzRay = sense*max(0.00001,abs(ray.z));
    float slope = ray.x/dzRay;
    uint mask = 16777215u;
    int bias = 0;
    if (!secondary) {
        float az = bearingOf(ray);
        int lane = int(clamp(((az+0.479)/survey()+0.5)*1536.0,0.0,1535.0));
        vec2 bits = texelFetch(bandsTex,ivec2(lane,0),0).xy;
        mask = uint(bits.x);
        if (gems) { mask = uint(bits.y); }
        if (abs(az+0.479)>0.5*survey()) { mask = 16777215u; }
    }
    if (secondary && gems && ray.z>=0.0 && limit<=3.0 && eye.z>=0.0 && eye.z<4.5) {
        int col = int(clamp(wrapMod(eye.x,24.0)/0.1875,0.0,127.0));
        int row = int(clamp(eye.z/0.375,0.0,11.0));
        vec4 localBits = texelFetch(bandsTex,ivec2(128*row+col,0),0);
        mask = uint(localBits.z);
        if (ray.x>=0.0) { mask = uint(localBits.w); }
    }
    if (gems) { bias = 21; } else { mask &= 2097151u; }
    while (mask!=0u) {
        uint bit = mask & (~mask+1u);
        int cluster = bias+int(floatBitsToUint(float(bit))>>23u)-127;
        mask ^= bit;
        vec4 center = texelFetch(groupTex,ivec2(0,cluster),0);
        vec4 extent = texelFetch(groupTex,ivec2(1,cluster),0);
        float dz = center.z-eye.z;
        if (dz*sense+extent.z<0.0 || dz*sense-extent.z>abs(ray.z)*best.x) { continue; }
        float gap = wrapMod(eye.x+dz*slope-center.x+12.0,24.0)-12.0;
        if (abs(gap)>extent.x+extent.z*abs(slope) && abs(ray.z)>=0.00001) { continue; }
        if (abs((eye.y-center.y)*ray.z+ray.y*dz)>extent.y*abs(ray.z)+extent.z*abs(ray.y)+0.00001) { continue; }
        for (int i = int(center.w); i<int(extent.w); i++) {
            vec4 sphere = slab(i,0);
            // Bound the periodic copies by the ray segment crossing
            // the slab's Z interval. Oblique views can see two images.
            float front = max(0.0,(sphere.z-eye.z-sense*sphere.w)/dzRay);
            float back = min(best.x,(sphere.z-eye.z+sense*sphere.w)/dzRay);
            if (abs(ray.z)<0.00001) { front = 0.0; back = best.x; }
            if (front>back) { continue; }
            float xc = eye.x-sphere.x;
            float begin = ceil((xc+min(front*ray.x,back*ray.x)-sphere.w)/24.0);
            float stop = floor((xc+max(front*ray.x,back*ray.x)+sphere.w)/24.0);
            for (float copyId = begin; copyId<=stop; copyId+=1.0) {
                float shift = 24.0*copyId;
                vec3 o = eye-sphere.xyz-vec3(shift,0.0,0.0);
                float ahead = -dot(ray,o);
                if (ahead< -sphere.w || ahead>best.x+sphere.w) { continue; }
                vec3 d = o+ray*ahead;
                if (dot(d,d)>sphere.w*sphere.w) { continue; }
                float lo = -1000.0;
                float hi = 1000.0;
                float face = 0.0;
                float blend = sphere.w*0.131;
                for (int j = 1; j<13; j++) {
                    vec4 plane = slab(i,j);
                    float u = dot(o,plane.xyz);
                    float v = dot(ray,plane.xyz);
                    float div = 1.0/max(abs(v),0.0000001);
                    if (v<0.0) { div = -div; }
                    float m = -u*div;
                    float span = abs(plane.w*div);
                    float inT = m-span;
                    float outT = m+span;
                    if (inT>lo) { face = -sign(div)*float(j); }
                    float inlet = max(0.0,1.0-abs(lo-inT)/blend);
                    float exitR = max(0.0,1.0-abs(hi-outT)/blend);
                    lo = max(lo,inT)+0.25*blend*sq(inlet);
                    hi = min(hi,outT)-0.25*blend*sq(exitR);
                    if (lo>=hi) { break; }
                }
                if (lo<hi && hi>0.001 && lo<best.x) {
                    // An undercut at the waterline and the uneven cleavage of
                    // the surface trim the same solid in both views.
                    vec3 q = (o+ray*max(0.0,lo))/sphere.w;
                    vec2 erosionUV = vec2(q.x+0.49*q.z,q.y-0.557*q.z);
                    vec4 peel = mineral(erosionUV*0.343+vec2(float(i)));
                    float loss = 0.004+0.067*sq(peel.x)+0.004*(1.0-peel.z);
                    if (gems) {
                        float split = sat(1.0-abs(q.x-0.347*q.y+0.249*q.z)*3.971);
                        vec4 chip = mineral(0.107*erosionUV+vec2(0.73*float(i)));
                        float edge = smoothstep(0.32,0.88,chip.x+0.63*(peel.y-0.41));
                        loss += 0.251*split*split*sat(q.y+0.271)+0.043*sq(1.0-peel.z)+0.123*abs(peel.y-0.464);
                        loss += 0.137*edge+0.061*(1.0-chip.z);
                    } else {
                        loss += 0.084*sq(peel.y)*sat(q.y+0.071)+0.057*bell((eye.y+ray.y*lo-0.083)*9.13);
                    }
                    float cut = sphere.w*loss;
                    lo += cut;
                    hi -= cut;
                    if (lo>=hi || lo>=best.x || hi<=0.0) { continue; }
                    if (!gems) {
                        vec3 u = slab(i,1).xyz;
                        vec3 v = slab(i,2).xyz;
                        vec3 w = slab(i,3).xyz;
                        vec3 pivot = o+lo*ray;
                        vec3 p = vec3(dot(u,pivot),dot(v,pivot),dot(w,pivot))/sphere.w;
                        vec3 dir = vec3(dot(u,ray),dot(v,ray),dot(w,ray));
                        float head = 0.0;
                        float tail = (hi-lo)/sphere.w;
                        vec3 entrances = vec3(100.0);
                        vec3 exits = vec3(100.0);
                        for (int k = 0; k<3; k++) {
                            vec4 pit = pocket(i,k);
                            vec3 base = (p-pit.xyz)*stretch(k);
                            vec3 along = dir*stretch(k);
                            float aa = dot(along,along);
                            float bb = dot(base,along);
                            float cc = dot(base,base)-sq(pit.w);
                            float disc = bb*bb-aa*cc;
                            if (disc<=0.0) { continue; }
                            float chord = sqrt(disc);
                            entrances[k] = (-bb-chord)/aa;
                            exits[k] = (-bb+chord)/aa;
                        }
                        // Advance through the union of overlapping hollows.
                        for (int hop = 0; hop<3; hop++) {
                            float prev = head;
                            for (int k = 0; k<3; k++) {
                                if (entrances[k]<=head && exits[k]>head) {
                                    head = exits[k];
                                    face = 13.0+float(k);
                                }
                            }
                            if (head==prev) { break; }
                        }
                        for (int k = 0; k<3; k++) {
                            if (entrances[k]>head) { tail = min(tail,entrances[k]); }
                        }
                        hi = lo+tail*sphere.w;
                        lo += head*sphere.w;
                    }
                    if (lo<hi && lo<best.x && hi>0.0) {
                        best = vec4(max(0.0,lo),float(i),face,hi-lo);
                    }
                }
            }
        }
    }
    return best;
}

vec4 floorNode(ivec2 i) {
    return texelFetch(stonesTex,ivec2(i.x%1536,i.y),0);
}
vec4 bed(vec2 p) {
    vec2 q = vec2(wrapMod(p.x*64.0-0.5,1536.0),clamp(p.y*64.0+31.5,0.0,318.999));
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(floorNode(i),floorNode(i+ivec2(1,0)),f.x),
               mix(floorNode(i+ivec2(0,1)),floorNode(i+ivec2(1,1)),f.x),f.y);
}

// Clip against the beach envelope. Traverse the remaining cells
// front to back, solving ray height minus the bilinear surface exactly.
float beach(vec3 eye, vec3 ray, float end) {
    float d = max(0.0,(eye.y-0.445)/(-ray.y));
    vec2 origin = eye.xz*64.0+vec2(-0.5,31.5);
    vec2 v = 64.0*ray.xz;
    // A camera over the dunes can enter the finite beach from inland.
    if (origin.y<0.0 && v.y>0.0) { d = max(d,(0.01-origin.y)/v.y); }
    if (origin.y>=319.0 && v.y<0.0) { d = max(d,(318.99-origin.y)/v.y); }
    vec2 inv = vec2(1.0)/max(abs(v),vec2(0.0000001));
    vec2 side = step(vec2(0.0),ray.xz);
    for (int k = 0; k<416; k++) {
        if (d>end) { break; }
        vec2 grid = origin+d*v;
        if (grid.y<0.0 || grid.y>=319.0) { break; }
        vec2 uv = vec2(wrapMod(floor(grid.x),1536.0),floor(grid.y));
        float y = eye.y+d*ray.y;
        float high = texelFetch(peaksTex,ivec2(uv*0.125),0).x;
        vec2 tileEnd = abs(side-fract(grid*0.125))*inv*8.0;
        float stepLen = min(tileEnd.x,tileEnd.y);
        if (y+ray.y*stepLen>high) {
            d += stepLen+0.000005;
            continue;
        }
        vec2 a = fract(grid);
        vec2 leave = abs(side-a)*inv;
        float span = min(leave.x,leave.y);
        vec4 h = texelFetch(cornersTex,ivec2(uv),0);
        float bend = h.w-h.z-h.y+h.x;
        vec2 grad = vec2(h.y-h.x,h.z-h.x);
        float c = y-h.x-dot(a,grad)-bend*a.x*a.y;
        if (c<=0.0) { return d; }
        float b = ray.y-dot(v,grad)-bend*(v.x*a.y+v.y*a.x);
        float disc = b*b+4.0*bend*v.x*v.y*c;
        if (disc>=0.0) {
            float denom = sqrt(disc)-b;
            if (denom*span>=2.0*c) { return d+2.0*c/max(0.0000001,denom); }
        }
        d += span+0.000005;
    }
    return 110.0;
}


// The field of coarse volcanic sand continues inland. Its long waves
// share the loop of the shore. Shorter ripples expose the dark scree.
vec2 alluvium(vec2 p) {
    float inland = max(0.0,-p.y-0.4921875);
    float a = 0.2617993878*p.x;
    float x = p.x+(0.113*inland+0.173*sin(2.0*a+0.137*inland))*smoothstep(0.0,3.23,inland);
    float shift = smoothstep(0.0,3.61,inland)*(0.29*sin(4.0*a+0.313*inland)+0.083*sin(9.0*a-0.64*inland));
    float run = 0.88*inland+shift;
    float z = -0.4921875+2.331-abs(wrapMod(run,4.662)-2.331);
    return vec2(x,z);
}

float dune(vec2 p) {
    float inland = max(0.0,-p.y-0.4921875);
    float a = 0.5235987756*p.x;
    float lift = 0.32+0.47*sin(a-0.62*inland)+0.27*sin(3.0*a+0.96*inland);
    float trough = 0.295+0.37*noise2Z(p.yx*0.5,12.0);
    float cut = noise2Z(p.yx*2.5,60.0)-0.47;
    float wind = sin(9.0*a+7.01*inland+1.98*cut);
    float base = 0.091*(shore(p.x)+0.4921875)+smoothstep(0.0,9.0,inland)*(trough+lift*0.58)
        +smoothstep(0.0,1.7,inland)*(cut*0.11+0.017*wind);
    if (inland<3.7) {
        vec2 uv = alluvium(p);
        // The beach pass already packed the four exact heights.
        vec2 grid = vec2(wrapMod(uv.x*64.0-0.5,1536.0),clamp(uv.y*64.0+31.5,0.0,318.999));
        vec4 heights = texelFetch(cornersTex,ivec2(grid),0);
        vec2 f = fract(grid);
        float h = mix(mix(heights.x,heights.y,f.x),mix(heights.z,heights.w,f.x),f.y);
        float shelf = h+0.091*(uv.y+0.4921875);
        base += (1.0-smoothstep(0.67,3.7,inland))*(shelf-0.091*(shore(p.x)+0.4921875));
    }
    return base;
}
float duneHit(vec3 eye, vec3 ray, float limit) {
    float d = 0.03;
    float stop = min(88.0,limit);
    if (eye.z>=-0.4921875) {
        if (ray.z>=0.0 || ray.y>0.134) { return 110.0; }
        d = max(d,(-0.4921875-eye.z)/ray.z);
    } else if (ray.z>0.0) {
        stop = min(stop,(-0.4921875-eye.z)/ray.z);
    }
    if (d>=stop) { return 110.0; }
    float lo = d;
    for (int i = 0; i<40; i++) {
        vec3 p = eye+d*ray;
        float gap = p.y-dune(p.xz);
        if (gap<=0.0004) { break; }
        if (d>=stop) { return 110.0; }
        lo = d;
        float marchStep = gap/max(0.013,0.791+0.435*(1.0-smoothstep(0.0,0.106,gap))-ray.y);
        d = min(stop,d+max(0.009,marchStep));
    }
    // When a grazing ray exhausts the fine steps, close the bracket at
    // the near edge of the beach or the water plane. Never skip a bank
    // that still lies above the ray at this edge.
    vec3 tip = eye+d*ray;
    if (tip.y>dune(tip.xz)+0.0004) {
        lo = d;
        d = stop;
        tip = eye+d*ray;
        if (tip.y>dune(tip.xz)) { return 110.0; }
    }
    for (int j = 0; j<12; j++) {
        if (d-lo<0.002) { break; }
        float m = (d+lo)*0.5;
        vec3 q = eye+m*ray;
        if (q.y>dune(q.xz)) { lo = m; } else { d = m; }
    }
    return d;
}

vec3 sunDir() { return normalize(vec3(-0.882,0.137,0.47)); }

vec3 basalt(vec3 p, vec3 ray) {
    vec2 e = vec2(0.011, 0.0);
    vec4 rock = bed(p.xz);
    float dx = bed(p.xz + e).x - bed(p.xz - e).x;
    float dz = bed(p.xz + e.yx).x - bed(p.xz - e.yx).x;
    float wet = 1.0 - smoothstep(0.022, 0.148, p.y + 0.028 * (rock.w - 0.5));
    float grit = noise2Z(p.zx * 116.0, 2784.0);
    float micro = noise2Z(p.zx * 240.0, 5760.0);
    // Sharper cobble crowns with dark wet volcanic interstices.
    vec3 n = normalize(vec3(-dx * 1.28, 0.024, -dz * 1.28) + 0.0024 * vec3(grit - 0.5, 0.0, rock.a - 0.5));
    float spot = pow(sat(dot(n, normalize(sunDir() - ray))), 92.0 + 165.0 * wet);
    float rim = 1.0 - sat(dot(-ray, n));
    float sheen = (0.021 + 0.296 * pow(rim, 3.4)) * (0.28 + 0.72 * wet);
    vec3 spec = skyLight(reflect(ray, n)) * sheen + vec3(0.419, 0.345, 0.267) * spot * (0.6 + 0.6 * warmth);
    float pebble = smoothstep(0.18, 0.86, rock.z);
    float occlusion = (0.48 + 0.52 * n.y) * (0.561 + 0.529 * pebble);
    vec3 sand = vec3(0.026, 0.027, 0.036) * (0.46 + 1.15 * rock.y + 0.34 * micro);
    sand *= mix(1.0, 0.52, wet);
    // Thin glossy sheet of receding tide film mirroring sky along the shoreline shelf.
    float silt = 1.0 - smoothstep(0.014, 0.056, p.y + 0.005 * (grit - 0.5));
    vec3 film = skyLight(reflect(ray, normalize(vec3((rock.a - 0.5) * 0.045, 1.0, 0.028 + 0.08 * (grit - 0.5)))));
    float scatter = smoothstep(0.13,0.47,rock.z);
    spec *= 0.11+0.89*scatter;
    spec += vec3(0.026,0.041,0.059)*pebble*pow(sat(n.y),6.0);
    float skim = (1.0-scatter)*bell((p.y-0.019)*28.0);
    float grain = noise2Z(p.zx*348.0,8352.0);
    vec3 beachGrit = vec3(0.119,0.103,0.083)*smoothstep(0.68,0.95,grain)*sq(grit);
    return beachGrit+film*skim*0.195+occlusion * (sand + spec + film * silt * 0.108) * (0.271 + 0.637 * grit + 0.61 * micro);
}


vec3 shoreSurface(vec3 p, vec3 ray, float d) {
    float a = 0.2617993878*p.x;
    float inland = -p.z-0.4921875;
    vec2 e = vec2(0.034,0.0);
    vec3 n = normalize(vec3(dune(p.xz-e)-dune(p.xz+e),0.068,dune(p.xz-e.yx)-dune(p.xz+e.yx)));
    float dust = noise2Z(p.zx*6.0,144.0);
    vec2 uv = alluvium(p.xz);
    vec3 rock = basalt(vec3(uv.x,0.31,uv.y),ray);
    float key = sat(dot(n,sunDir()));
    float rim = pow(1.0-sat(-dot(ray,n)),4.0);
    float fleck = noise2Z(p.zx*84.0,2016.0);
    vec3 sand = mix(vec3(0.018,0.024,0.039),vec3(0.19,0.119,0.087),key);
    sand *= 0.523+0.51*dust+0.53*fleck;
    vec3 bank = mix(rock,rock*(0.55+1.353*key)+sand*(0.135+0.31*rim),smoothstep(0.0,3.35,inland));
    return mix(bank,vec3(0.164,0.169,0.219),1.0-exp(-0.012*d*smoothstep(1.0,6.0,inland)));
}

vec3 iceSurface(vec3 p, vec3 ray, vec4 hit, bool clear) {
    int i = int(hit.y);
    vec4 center = slab(i, 0);
    vec3 local = relative(p, center.xyz);
    vec3 axis = sign(hit.z) * slab(i, min(12,int(abs(hit.z)))).xyz;
    vec3 u = slab(i, 1).xyz;
    vec3 v = slab(i, 2).xyz;
    vec3 w = slab(i, 3).xyz;
    vec3 q = vec3(dot(local, u), dot(local, v), dot(local, w)) / center.w;
    if (hit.z>=13.0) {
        int slot = int(hit.z-13.0);
        vec3 tangent = (pocket(i,slot).xyz-q)*stretch(slot)*stretch(slot);
        axis = normalize(u*tangent.x+v*tangent.y+w*tangent.z+vec3(0.00001));
    }
    vec2 uv = vec2(q.x + q.z * 0.83, q.y - 0.337 * q.z) * 0.327 + vec2(hit.y * 0.324, 0.491);
    vec4 frost = mineral(uv);
    vec4 grit = mineral(uv * 3.671);
    vec4 flutes = mineral(uv * vec2(1.73, 0.378));
    float fine = grit.y + 0.26 * frost.a;
    float cracks = sat((1.0 - frost.z) * 0.87 + (1.0 - grit.z) * 0.37);
    vec3 radial = vec3(0.0);
    for (int j = 1; j < 13; j++) {
        vec4 plane = slab(i, j);
        float depth = dot(plane.xyz, local);
        float edge = sat(1.0 - (plane.w - abs(depth)) / (center.w * 0.20));
        radial += plane.xyz * (sign(depth) * edge * edge);
    }
    vec3 rounded = normalize(radial + 0.01 * axis);
    float wave = flutes.x * 0.613 + flutes.y - 0.831;
    // Crisper glassy bevels on clear beach diamonds vs scalloped faces on bergs.
    float facetMix = 0.082;
    if (hit.z>=13.0) { facetMix = 0.286; }
    float nPerturb = 1.0;
    if (clear) {
        facetMix = 0.44;
        nPerturb = 0.395;
    }
    vec3 n = normalize(mix(rounded, axis, facetMix) + nPerturb * (u * wave * 1.15 + v * (fine - 0.62) * 0.92 + w * (frost.x - 0.5) * 0.58));
    float grazing = 1.0 - sat(-dot(n, ray));
    vec3 r = reflect(ray, n);
    float roughness = clamp(0.18 + 0.58 * (grit.y - 0.281) + 0.14 * cracks, 0.12, 0.72);
    if (clear) { roughness = clamp(0.08 + 0.24 * cracks + 0.18 * (grit.y - 0.35), 0.06, 0.38); }
    float alpha2 = sq(sq(roughness));
    vec3 halfDir = normalize(sunDir() - ray);
    float lobe = (alpha2 - 1.0) * sq(sat(dot(n, halfDir))) + 1.0;
    float shine = min(2.6, 0.028 * alpha2 / (lobe * lobe)) * sat(dot(n, sunDir()));
    vec3 glint = vec3(1.24, 0.74, 0.40) * shine * (0.65 + 0.55 * warmth);
    float factor = 0.026 + 0.91 * pow(grazing, 4.2);
    vec3 sky = skyLight(r);

    if (clear) {
        // Crystal-clear refractive Diamond Beach glass ice with dark wet basalt
        // seen cleanly through the core and sparkling sunset bevel edges.
        vec3 facet = n;
        if (dot(ray, n) > -0.011) { facet = axis; }
        vec3 through = refract(ray, facet, 0.763);
        float chord = 2.0 * center.w;
        vec3 rear = -axis;
        for (int j = 1; j < 13; j++) {
            vec4 plane = slab(i, j);
            float cosExit = dot(through, plane.xyz);
            float path = (plane.w - sign(cosExit) * dot(local, plane.xyz)) / max(0.00001, abs(cosExit));
            if (path < chord && abs(cosExit) > 0.00001) {
                chord = max(0.0, path);
                rear = sign(cosExit) * plane.xyz;
            }
        }
        vec3 exitPoint = p + chord * through;
        float ct = sat(dot(rear, through));
        vec3 bent = refract(through, -rear, 1.31);
        vec3 bounce = reflect(through, rear);
        float total = 1.0 - smoothstep(0.58, 0.67, ct);
        vec3 behind = normalize(mix(bent, through, total) + through * 0.0001);
        vec3 ground = exitPoint + behind * clamp((exitPoint.y - bed(exitPoint.xz).x) / max(-behind.y, 0.075), 0.0, 0.341);
        vec3 below = mix(basalt(ground, behind), skyLight(behind), smoothstep(-0.10, 0.08, behind.y));
        // Optical glass transmission (low extinction so dark sand reads right through).
        vec3 absorb = exp(-chord * vec3(1.18, 0.52, 0.28));
        below = below * absorb + vec3(0.016, 0.056, 0.082) * (vec3(1.0) - absorb);
        vec3 prism = skyLight(bounce);
        below += prism * (0.047 + 0.35 * total) * smoothstep(-0.28, 0.48, bounce.y);
        // Sharp internal crystal fracture plane + fine sparse trapped air bubbles.
        float bubbles = smoothstep(0.74, 0.95, 0.92 * grit.y + 0.20 * frost.x);
        vec4 fracture = mineral(vec2(0.341*q.x+0.713*q.z,0.327*q.y+0.41*q.x)+vec2(float(i)));
        float shear = q.y+0.37*q.x+0.29*q.z+0.04*(grit.y-0.39);
        float fault = (1.0-smoothstep(0.001,0.012,abs(shear-0.042-0.17*frost.x)))*smoothstep(0.19,0.48,flutes.x);
        fault += (1.0-fracture.z)*smoothstep(0.32,0.82,frost.y);
        vec3 mid = q+0.41*chord*vec3(dot(u,through),dot(v,through),dot(w,through))/center.w;
        float bubble = mineral(vec2(0.81*mid.x-0.57*mid.z,mid.y+0.13*mid.z)).z;
        fault += (1.0-bubble)*smoothstep(0.438,0.81,grit.y);
        float bevel = smoothstep(0.45, 0.94, length(radial));
        float backSun = pow(sat(0.44 + 0.56 * dot(n, sunDir())), 3.2);
        vec3 core = below + prism * (0.021 + 0.08 * backSun);
        core += vec3(0.24, 0.32, 0.42) * (0.55 * bubbles + 0.387 * fault + 0.22 * bevel * grazing);
        // Warm rose-gold sunset bevel caustic catching sharp faceted rims.
        core += vec3(1.42, 0.82, 0.40) * backSun * (0.174 * bevel + 0.24 * fault + 0.18 * bubbles) * (0.55 + 0.65 * warmth);
        float crust = smoothstep(0.501,0.792,grit.y+0.256*frost.x);
        float rimFlash = bell((grazing-0.712)*13.71);
        float rimLine = bell(63.0*hit.w/center.w);
        core += vec3(0.81,0.793,0.728)*(rimLine+0.089*bell(7.6*hit.w/center.w));
        core += vec3(0.391,0.466,0.518)*sq(grazing)*sq(sq(crust));
        core += vec3(0.953,0.861,0.757)*(rimFlash+0.087*bevel)*sq(sq(fracture.a));
        return mix(core, sky * 1.08, factor) + 1.65 * glint;
    }

    // Sculpted glacial lagoon icebergs: crisp volcanic ash strata + turquoise undercuts.
    float az = hashCell(ivec2(vec2(floor(hit.y / 5.0), 0.57)));
    float bedding = q.y * (1.13 - az) + q.x * (az + 0.167) + q.z * 0.184 + 0.59 * (frost.x - 0.5) + 0.193 * (grit.y - 0.5);
    float carbon = 1.0 - smoothstep(0.015, 0.056, min(abs(bedding), abs(bedding - 0.071) * 2.37));
    float ash = carbon * smoothstep(0.20, 0.68, flutes.x + 0.12 * az);
    float rim = smoothstep(0.36, 0.84, n.y + 0.391 * (grit.y - 0.417));
    float frostCover = sat(0.42 * rim + 0.38 * flutes.y + 0.14 * cracks + 0.38 * (flutes.x - 0.511)) * smoothstep(0.0, 0.36, p.y);
    vec3 albedo = mix(vec3(0.135, 0.175, 0.235), vec3(0.074, 0.153, 0.177), glacierBlue);
    vec3 deep = albedo * exp(-vec3(1.52, 0.58, 0.44) * hit.w);
    vec3 light = vec3(0.84, 0.92, 1.04) * (0.36 + 0.64 * sat(n.y));
    light += vec3(1.16, 0.68, 0.44) * sat(dot(n, sunDir())) * (0.45 + 0.75 * twilight);
    vec3 col = mix(0.228 * albedo + deep, vec3(0.46, 0.50, 0.58), frostCover);
    col *= light * (0.36 + 0.92 * frost.y + 0.40 * grit.y);
    // Glowing sea-green/teal translucent undercut along the lagoon waterline.
    float melt = 1.0 - smoothstep(0.032, 0.28, p.y + 0.075 * (frost.x - 0.5));
    col += vec3(0.012, 0.059, 0.077) * (0.35 + 0.65 * glacierBlue) * (melt * 1.15 + 0.28 * (1.0 - rim));
    col = mix(col, vec3(0.012, 0.015, 0.024), ash * 0.789);
    col += (sky * ((1.0 - roughness) * 0.24 * factor) + glint * 0.48) * (1.0 - 0.88 * ash);
    float vein = 0.39 * q.y + 0.221 * q.x + 0.671 * q.z + 0.047 * flutes.x + 0.016 * (grit.y - 0.51);
    float seam = 1.0 - smoothstep(0.002, 0.015, abs(vein - 0.147 * az));
    col *= 1.0 - 0.438 * seam * smoothstep(0.28, 0.68, frost.x);
    col += vec3(0.173, 0.194, 0.214) * frostCover * sat((n.y - 0.30) * 1.55) * smoothstep(0.30, 0.62, grit.y);
    float furrows = bell((flutes.x+0.21*grit.y-0.637)*22.0);
    float cavities = smoothstep(0.36,0.87,wave+0.52);
    col *= 1.0-0.212*furrows-0.09*cavities;
    col *= 0.818+0.182*smoothstep(0.04,0.71,frost.x+0.281*n.y);
    float waterline = smoothstep(-0.02, 0.175, p.y);
    return col * (0.297 + 0.703 * waterline);
}

vec3 rail() {
    float t = phase();
    return vec3(9.672+24.0*fract(travel)-0.713*sin(t),0.881+altitude*0.673+0.037*cos(2.0*t),0.07*sin(t));
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
vec3 lagoonAxis(vec3 p) {
    vec2 xz = turn(p.xz,0.479-0.317*(drift-0.5));
    return vec3(xz.x,p.y,xz.y);
}

// The virtual eye in the water reflects this same translated origin.
vec3 camera() {
    if (!rigChanged()) { return rail(); }
    return rigOrigin(rail(),lagoonAxis(vec3(1.0,0.0,0.0)),lagoonAxis(vec3(0.0,1.0,0.0)),lagoonAxis(vec3(0.0,0.0,1.0)),0.961);
}

vec3 glacialIce(vec3 eye, vec3 ray, vec4 hit) {
    vec3 p = eye+ray*hit.x;
    vec3 shade = iceSurface(p,ray,hit,false);
    return mix(shade,vec3(0.103,0.134,0.181),0.63*smoothstep(12.0,51.0,hit.x));
}

vec3 swash(vec2 p, float t) {
    float f = sat((p.y-3.3)/2.61);
    float fade = 1.0-f*f*(3.0-2.0*f);
    float df = -6.0*f*(1.0-f)/2.61;
    float scale = 0.006+0.013*ripples;
    float a = dot(p,vec2(0.785398163,4.01))+2.0*t;
    float b = dot(p,vec2(-1.832595715,6.39))+3.0*t+1.08;
    float c = dot(p,vec2(2.879793266,9.91))+5.0*t+2.17;
    float h = 0.59*sin(a)+0.267*sin(b)+0.143*sin(c);
    vec2 grad = 0.59*cos(a)*vec2(0.785398163,4.01)
        +0.267*cos(b)*vec2(-1.832595715,6.39)
        +0.143*cos(c)*vec2(2.879793266,9.91);
    return vec3(fade*grad+vec2(0.0,h*df),fade*h)*scale;
}

// Start at the still surface. Along the near bank refine the first
// crossing, staying inside the largest possible trough and crest.
float waterHit(vec3 eye, vec3 ray, float still, float t) {
    if (ray.y>=-0.01 || eye.z+ray.z*still>6.17) { return still; }
    float a = max(0.0,still-0.026/(-ray.y));
    float b = still+0.026/(-ray.y);
    for (int i = 0; i<7; i++) {
        float m = 0.5*(a+b);
        vec3 p = eye+ray*m;
        if (p.y>swash(p.xz,t).z) { a = m; } else { b = m; }
    }
    return 0.5*(a+b);
}

vec4 silver(vec2 p) {
    vec2 q = clamp(p,vec2(0.0),vec2(1022.99,190.99));
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(mirrorTex,i,0),texelFetch(mirrorTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(mirrorTex,i+ivec2(0,1),0),texelFetch(mirrorTex,i+ivec2(1,1),0),f.x),f.y);
}

vec2 mirrorUV(vec3 ray) {
    float az = bearingOf(ray);
    return vec2(((az+0.479)/survey()+0.5)*1024.0,sqrt(abs(ray.y)/0.89)*192.0)-vec2(0.5);
}

float contact(vec3 p) {
    int x = int(floor(wrapMod(p.x+0.5,24.0)));
    float cover = 1.0;
    for (int row = 0; row<4; row++) {
        for (int k = -1; k<=1; k++) {
            int i = 105+row*24+(x+24+k)%24;
            vec4 gem = slab(i,0);
            vec3 delta = relative(p,gem.xyz);
            float size = length(delta.xz)/gem.w;
            float touch = smoothstep(0.287,0.873,size);
            touch = mix(1.0,touch,smoothstep(-0.079,0.041,gem.y-p.y+0.11*gem.w));
            cover *= 0.314+0.686*touch;
        }
    }
    return cover;
}

vec3 waterShore(vec3 base, vec3 view, vec3 p, float a, float b, vec2 uv, float t) {
    vec3 result = base;
    float depth = p.y + (p.z - shore(p.x)) * 0.091;
    if (depth < 0.147) {
        vec4 shelf = bed(p.xz);
        float edge = p.y - shelf.x;
        float trans = (1.0 - smoothstep(0.0, 0.068, edge)) * (1.0 - smoothstep(0.070, 0.144, depth));
        result = mix(result, view * 0.38 + vec3(0.016, 0.020, 0.026) * (0.24 + shelf.y + 0.52 * shelf.z), trans);
        float line = 0.006 + 0.004 * sin(2.35619449 * p.x - 3.0 * t) + 0.003 * b;
        // Sharp delicate sparkling white foam lip + secondary receding lace thread.
        float lip = bell((edge - line + 0.005 * a) * 269.0);
        float lace = bell((edge - line - 0.022 + 0.006 * b) * 135.0) * 0.155;
        float foam = noise2Z(uv * 52.0, 1248.0);
        float lacy = smoothstep(0.28, 0.82, foam);
        result *= (0.58 + 0.42 * smoothstep(0.0, 0.11, depth)) * mix(1.0,contact(p),1.0-smoothstep(0.004,0.026,edge));
        result += vec3(0.182, 0.196, 0.207) * (lip + lace) * (0.192 + 0.91 * lacy) * (0.45 + 0.55 * shelf.a);
    }
    return result;
}

vec3 water(vec3 p, vec3 ray, float d) {
    float t = phase();
    vec2 uv = p.zx+vec2(0.37*sin(t*2.0),0.16*cos(t));
    float a = noise2Z(uv*vec2(33.73,8.0),192.0)-0.5;
    float b = noise2Z(uv*vec2(59.0,16.0)+vec2(0.981*sin(t),0.431*cos(t)),384.0)-0.5;
    float c = sin(p.z*31.0+9.42477796*p.x-5.0*t+1.71*a);
    float amount = (0.008+0.049*ripples)/(1.0+0.019*d)*(1.0-0.83*smoothstep(15.0,41.0,d));
    vec3 n = normalize(vec3(amount*(0.431*a-0.15*b),1.0,amount*(0.086*c+0.61*b+0.821*a)));
    if (p.z<5.91) {
        vec2 slope = swash(p.xz,t).xy;
        n = normalize(n-vec3(slope.x,0.0,slope.y)*0.48);
    }
    vec3 direction = reflect(ray,n);
    vec3 bounce = normalize(vec3(direction.x,max(0.001,direction.y),direction.z));
    vec2 origin = mirrorUV(ray);
    vec4 base = silver(origin);
    float anchor = sat((base.w-d)/max(0.17,base.w));
    vec3 view = base.rgb;
    if (anchor>0.013) {
        vec2 uvHit = mix(origin,mirrorUV(bounce),anchor*(1.0-smoothstep(19.0,74.0,d)));
        vec2 blur = vec2(0.0,0.4575+anchor*1.32);
        view = silver(uvHit).rgb*0.37;
        view += (silver(uvHit-blur).rgb+silver(uvHit+blur).rgb)*0.23;
        view += (silver(uvHit-2.41*blur).rgb+silver(uvHit+2.41*blur).rgb)*0.085;
        view = mix(base.rgb,view,smoothstep(0.013,0.181,anchor));
    }
    // Nearby transparent ice has too much parallax for the distant
    // reflection buffer. Follow the actual outgoing ray at the wave.
    if (p.z<4.1 && direction.y>0.0 && direction.z>0.01) {
        vec4 chip = traceIce(p,bounce,3.0,true,true);
        if (chip.y>=0.0 && chip.x>0.0001) {
            float edge = smoothstep(0.001,0.018,chip.w)*(1.0-smoothstep(1.71,2.99,chip.x));
            vec3 reflected = iceSurface(p+bounce*chip.x,bounce,chip,true);
            view = mix(view,reflected,0.781*edge);
        }
    }
    float capillary = 0.991+0.621*a+0.357*b+0.132*c;
    float weight = 0.291+0.462*pow(1.0-sat(dot(n,-ray)),3.71);
    capillary = mix(capillary,1.0,smoothstep(11.0,43.0,d));
    vec3 result = mix(vec3(0.018,0.029,0.038),view,weight*capillary);
    if (d<10.1) {
        float band = (0.37+0.926*ripples)*(1.0-smoothstep(2.0,10.1,d));
        float ripple = noise2Z(uv*vec2(57.0,9.0)+vec2(0.74*b,0.37*a),216.0);
        float line = bell((ripple+0.161*c-0.647)*6.9);
        result *= 1.0+band*(0.441*(ripple-0.5)+0.113*(line-0.36));
        result += vec3(0.036,0.026,0.017)*line*band*bell((ray.x+0.704)*2.46);
    }
    return waterShore(result,view,p,a,b,uv,t);
}

vec3 basin(vec3 eye, vec3 ray, vec3 peaks) {
    // Continue the low plain between the last detailed dunes and
    // the foot of the glacier. Its extent follows the eye elevation.
    float foot = 104.0+max(0.0,eye.y-1.65)*255.0;
    float reach = eye.y/max(0.00001,-ray.y);
    if (ray.y>=0.0 || reach>=foot) { return peaks; }
    vec2 p = eye.xz+reach*ray.xz;
    float farWeight = smoothstep(64.0,134.0,reach);
    // Carry the large formations across the camera loop in the same
    // frame as the peaks. Sample the basalt texture for weathering.
    vec2 q = vec2(p.y,p.x-rail().x);
    float driftLine = 12.0*sin(0.021*q.y+0.3)+7.0*cos(0.039*q.y);
    vec2 wash = turn(q,0.61)+vec2(7.0*sin(0.031*q.y),4.3*sin(q.x*0.052+0.17));
    vec4 rock = mineral(wash*0.0013+vec2(0.57,0.35));
    float trough = noise2Z(wash*vec2(0.048,0.019),4096.0);
    float erosion = 0.53*trough+0.29*rock.x+0.18*rock.y;
    float shoreZ = shore(p.x)+(driftLine+6.2*(erosion-0.5))*farWeight;
    float inland = 1.0-smoothstep(shoreZ-1.8,shoreZ+0.44,p.y);
    float snow = smoothstep(0.42,0.67,erosion)*smoothstep(9.0,82.0,-p.y+21.0*(trough-0.5));
    vec3 slope = mix(vec3(0.091,0.079,0.102),vec3(0.206,0.218,0.268),snow);
    float shingle = 1.0-smoothstep(1.8,9.1,abs(p.y-shoreZ));
    slope = mix(slope,vec3(0.025,0.024,0.037),shingle*(1.0-smoothstep(74.0,271.0,reach)));
    vec3 ice = silver(mirrorUV(ray)).rgb;
    float waterWeight = 0.291+0.462*pow(1.0-sat(-ray.y),3.71);
    vec3 lake = mix(vec3(0.018,0.029,0.038),ice,waterWeight);
    vec3 land = mix(lake,slope*(0.71+0.64*erosion),inland);
    float fog = 1.0-exp(-0.0059*max(0.0,reach-57.0));
    vec3 hazeColor = mix(vec3(0.174,0.187,0.228),vec3(0.233,0.225,0.244),sat(-ray.x));
    land = mix(land,hazeColor,0.76*fog);
    float edge = smoothstep(0.31*foot,foot,reach);
    return mix(land,peaks,edge);
}

vec4 draw(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/max(resolution.x*0.475,min(resolution.y,resolution.x*1.24));
    if (rigChanged()) { film *= rigFov(); }
    float t = phase();
    float yaw = -0.479+0.317*(drift-0.5);
    vec2 yz = turn(vec2(film.y,1.046),0.135+0.011*cos(t));
    vec2 xz = turn(vec2(film.x,yz.y),-yaw);

    vec3 ray = normalize(vec3(xz.x,yz.x,xz.y));
    if (rigChanged()) {
        ray = rigDirection(ray,lagoonAxis(vec3(1.0,0.0,0.0)),lagoonAxis(vec3(0.0,1.0,0.0)),lagoonAxis(vec3(0.0,0.0,1.0)));
    }
    vec3 eye = camera();
    float waterT = waterHit(eye,ray,min(104.0,eye.y/max(0.0001,-ray.y)),t);
    float groundT = 110.0;
    if (ray.y< -0.0001) { groundT = beach(eye,ray,waterT); }
    // One shore intersection for both crossings. On the way inland
    // the stones and slivers of ice can be in front of the bank.
    bool outbound = eye.z< -0.4921875 && ray.z>=0.0;
    float limit = min(waterT,groundT);
    float bankT = 110.0;
    if (outbound || (ray.z<0.0 && eye.z+limit*ray.z< -0.4921875)) {
        bankT = duneHit(eye,ray,waterT);
    }
    bool onBank = bankT<limit || (outbound && bankT<waterT);
    if (ray.y< -0.0001 && !(onBank && outbound)) {
        vec4 jewel = traceIce(eye,ray,limit,true,false);
        if (jewel.y>=0.0) { return vec4(iceSurface(eye+ray*jewel.x,ray,jewel,true),1.0); }
    }
    // Shade each material once. The original rail only needs the local beach.
    vec3 color = vec3(0.0);
    float dist = waterT;
    float lift = 0.0;
    if (eye.y>1.65) { lift = smoothstep(1.65,2.6,eye.y); }
    float nearEnd = 81.0-21.0*lift;
    float outer = 104.0-21.0*lift;
    if (onBank) {
        color = shoreSurface(eye+ray*bankT,ray,bankT);
        dist = bankT;
    } else if (groundT<waterT) {
        color = basalt(eye+ray*groundT,ray)*contact(eye+ray*groundT);
        dist = groundT;
    } else {
        if ((waterT>3.77 && ray.y<0.49) || eye.z>0.07) {
            vec4 ice = traceIce(eye,ray,waterT,false,false);
            if (ice.y>=0.0) { return vec4(glacialIce(eye,ray,ice),1.0); }
        }
        if (waterT<outer) {
            color = water(eye+ray*waterT,ray,waterT);
            if (waterT<=nearEnd) { return vec4(color,1.0); }
        }
    }
    if ((onBank || groundT<waterT) && (lift<=0.0 || dist<=60.0)) { return vec4(color,1.0); }
    vec3 peaks = valley(ray);
    if (lift<=0.0) {
        if (waterT>=104.0) { return vec4(peaks,1.0); }
        return vec4(mix(color,peaks,smoothstep(81.0,104.0,waterT)),1.0);
    }
    vec3 farColor = mix(peaks,basin(eye,ray,peaks),lift);
    if (onBank || groundT<waterT) {
        return vec4(mix(color,farColor,smoothstep(60.0,83.0,dist)*lift),1.0);
    }
    if (waterT>=outer) { return vec4(farColor,1.0); }
    return vec4(mix(color,farColor,smoothstep(nearEnd,outer,waterT)),1.0);
}

void main() { fragColor = draw(v_texCoord); }
