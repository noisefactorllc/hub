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
uniform float pulse;
uniform float tide;
uniform float radiance;
uniform float sunlight;
uniform float coral;
uniform float particles;
uniform float focus;
uniform highp sampler2D sceneTex;
uniform highp sampler2D bedTex;
uniform highp sampler2D branchTex;
uniform highp sampler2D binTex;
uniform highp sampler2D fluxTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

vec2 spin(vec2 p, float a) {
    return vec2(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}


float square(float a) {
    return a*a;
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

vec3 rigEye() {
    return rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.8);
}

vec3 rigRay(vec2 screenPos) {
    return rigDirection(vec3(screenPos * rigFov() + vec2(0.0,0.081),0.519),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec2 centered(vec2 pixel) {
    return (pixel-0.5*resolution)/resolution.y*max(1.0,1.16*resolution.y/resolution.x);
}

vec2 eyeShift() {
    return vec2(1.65*(travel-0.5),0.58*(altitude-0.5));
}

vec4 fluxLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(fluxTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(fluxTex,a,0),texelFetch(fluxTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(fluxTex,a+ivec2(0,1),0),texelFetch(fluxTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}


vec3 airSun() { return normalize(vec3(0.53,0.623,1.0)); }
vec3 subSun() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75); }
vec2 slopeSun() { return subSun().xz/subSun().y; }
float causticAt(vec2 p, float depth) {
    vec2 uv = (fract(p/vec2(6.0,9.0))*vec2(240.0,360.0)+vec2(1.0))/vec2(242.0,362.0);
    vec2 flux = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.29,3.227,depth));
}

vec4 polyp(vec4 back, vec2 p, vec2 cam, float t, vec4 hitInfo, vec4 shape, float volume) {
    float depth = hitInfo.x;
    float root = hitInfo.y;
    float crown = hitInfo.w;
    float coverage = shape.w;
    vec3 normal = shape.xyz;
    float planeDepth = 3.417-1.211*step(20.0,root);
    float pigment = hashCell(ivec2(vec2(root,24.0)));
    float facing = hashCell(ivec2(vec2(hitInfo.z,root)));
    vec2 uv = p*planeDepth+cam*vec2(1.0,0.41);
    float height = p.y;
    float incidence = normal.z;
    // Anchor the grain and the sun caustics in the colony, independent
    // of which face of the branch the camera sees.
    float distanceY = 3.456-(1.698+cam.y+(p.y+0.081)*depth);
    vec2 focal = vec2(cam.x,0.643*approach)+vec2(p.x,0.519)*depth+distanceY*slopeSun();
    if (rigChanged()) {
        vec3 point = rigEye()+rigRay(p)*depth;
        vec2 chart = point.xy*(0.519/max(0.001,point.z))-vec2(0.0,0.081);
        uv = chart*planeDepth+cam*vec2(1.0,0.41);
        height = chart.y;
        distanceY = 3.456-(1.698+cam.y+point.y);
        focal = vec2(cam.x,0.643*approach)+point.xz+distanceY*slopeSun();
        incidence = mix(-normal.z,-dot(normal,normalize(rigRay(p))),volume);
        normal.z = -normal.z;
    }
    float grains = noise2(uv*137.0);
    float flux = min(3.71,causticAt(focal,distanceY));
    float key = clamp(0.27+dot(normal,vec3(0.17,0.811,0.39)),0.0,1.0);
    float edge = 1.0-clamp(incidence,0.0,1.0);
    float wave = square(square(0.51+0.49*sin(t*3.0+13.91*height+root)));
    vec3 ink = mix(vec3(0.017,0.091,0.139),vec3(0.441,0.039,0.031),pigment);
    vec3 spore = mix(vec3(0.031,0.551,0.931),vec3(1.43,0.307,0.047),pigment);
    vec3 c = ink*(0.259+0.71*key)*(0.316+0.361*flux)*(0.39+0.69*grains);
    c += spore*coral*(0.057+0.417*wave)*(crown+0.097*edge)*(0.571+0.731*facing);
    c *= smoothstep(-0.679,-0.243,height)*(0.29+0.691*sunlight);
    return vec4(mix(back.rgb,c,coverage),mix(back.a,min(back.a,depth),smoothstep(0.31,0.71,coverage)));
}

// Keep a second hit behind a translucent edge. Otherwise the water
// shows through wherever a thin foreground tip crosses a solid branch.
vec4 reef(vec4 back, vec2 p, vec2 cam, float px, float t) {
    bool liveView = rigChanged();
    if (!liveView && (p.y>0.183 || p.y< -0.828)) { return back; }
    int band = int(floor(p.y*111.0))+92;
    int tile = int(floor(p.x*55.5))+192;
    if (liveView) {
        vec2 grid = p/(vec2(1.0)+abs(p));
        band = int(floor((grid.y+1.0)*64.0));
        tile = int(floor((grid.x+1.0)*192.0));
    }
    if (tile<0 || tile>=384 || band<0 || band>=128) { return back; }
    vec4 field = texelFetch(bedTex,ivec2(tile,band),0);
    if (field.x+field.y<0.5) { return back; }
    vec4 front = vec4(back.a,0.0,0.0,0.0);
    vec4 rear = front;
    vec4 shape = vec4(0.0);
    vec4 behind = shape;
    vec3 ray = vec3(p*rigFov()+vec2(0.0,0.081),0.519);
    float rayLen = length(ray);
    vec3 sight = ray/rayLen;
    // Ease the authored round profiles into their physical cross-sections
    // as the eye and lens depart from the original shot.
    float shift = length(rigEye())+abs(rigFov()-1.0);
    float turn = max(length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0)));
    float volume = smoothstep(0.0,0.19,shift+turn);
    for (int i = 0; i<2; i++) {
        uint rows = uint(field[i]);
        for (int j = 0; j<20; j++) {
            if (rows==0u) { break; }
            uint rootBit = rows&(0u-rows);
            int cell = int(floatBitsToUint(float(rootBit))>>23u)-127;
            rows = rows&(rows-1u);
            int row = i*20+cell;
            vec4 masks = texelFetch(binTex,ivec2(row,band),0);
            vec4 cols = texelFetch(binTex,ivec2(row,tile+128),0);
            for (int k = 0; k<3; k++) {
                uint bits = uint(masks[k])&uint(cols[k]);
                for (int l = 0; l<21; l++) {
                    if (bits==0u) { break; }
                    uint low = bits&(0u-bits);
                    int node = 1+k*21+int(floatBitsToUint(float(low))>>23u)-127;
                    bits = bits&(bits-1u);
                    vec4 a = texelFetch(branchTex,ivec2(node/2,row),0);
                    vec4 b = texelFetch(branchTex,ivec2(node,row),0);
                    if (a.w==0.0 || b.w==0.0) { continue; }
                    vec4 sampleHit = vec4(0.0);
                    vec4 geometry = vec4(0.0);
                    if (liveView) {
                        vec3 startPos = vec3(a.xy*rigFov()+vec2(0.0,0.081*a.z),0.519*a.z);
                        vec3 endPos = vec3(b.xy*rigFov()+vec2(0.0,0.081*b.z),0.519*b.z);
                        vec2 radii = -vec2(a.w,b.w)*min(1.0,rigFov());
                        float closest = rear.x;
                        // The swollen tip has a second taper. Intersect the
                        // swept spheres in camera space, before perspective.
                        for (int part = 0; part<2; part++) {
                            float lo = 0.0;
                            float hi = 1.0;
                            float flare = 1.0;
                            if (node>=32) {
                                if (part==0) { hi = 0.61; }
                                else { lo = 0.61; flare = 1.691; }
                            } else if (part>0) { break; }
                            vec3 base = mix(startPos,endPos,lo);
                            vec3 stem = mix(startPos,endPos,hi)-base;
                            float r0 = mix(radii.x,radii.y,lo);
                            float dr = mix(radii.x,radii.y,hi)*flare-r0;
                            float axial = dot(base,sight);
                            float slope = dot(stem,sight);
                            vec3 offset = base-sight*axial;
                            vec3 run = stem-sight*slope;
                            float qa = dot(run,run)-dr*dr;
                            float qb = dot(run,offset)-r0*dr;
                            float along = clamp(-qb/max(qa,0.00000001),0.0,1.0);
                            if (qa<=0.0) { along = step(qa+2.0*qb,0.0); }
                            vec3 side = offset+along*run;
                            float len = length(side);
                            float r = r0+dr*along;
                            float center = (axial+slope*along)/rayLen;
                            float aa = min(0.0041,0.761*px+0.0017*abs(focus-center*0.31))*rigFov()*max(0.001,center);
                            if (len>r+aa) { continue; }
                            float coverage = 1.0-smoothstep(r-aa,r+aa,len);
                            if (coverage<0.001) { continue; }
                            // The closest surface lies toward the nearer end
                            // of a receding shaft. Include its round end cap.
                            float chord = max(0.0,r*r-len*len);
                            if (chord>0.0) {
                                float grad = qa*along+qb;
                                float rad = sqrt(max(0.0,(grad*grad+qa*chord)/max(qa+slope*slope,0.00000001)));
                                float contact = clamp((-qb-slope*rad)/max(qa,0.00000001),0.0,1.0);
                                if (qa<0.00000001) { contact = step(slope,0.0); }
                                vec3 radial = offset+contact*run;
                                float width = r0+dr*contact;
                                float depth2 = width*width-dot(radial,radial);
                                if (depth2>=0.0) {
                                    chord = depth2;
                                    along = contact;
                                    side = radial;
                                }
                            }
                            float frontSpan = sqrt(chord);
                            float distanceAlong = axial+slope*along-frontSpan;
                            if (distanceAlong<0.0001) {
                                distanceAlong += 2.0*frontSpan;
                                if (distanceAlong<0.0001) { continue; }
                                frontSpan = -frontSpan;
                            }
                            float hit = distanceAlong/rayLen;
                            if (hit>=closest) { continue; }
                            closest = hit;
                            vec3 outward = normalize(-side-sight*frontSpan);
                            vec3 normal = rigDirection(outward,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
                            float lobe = 0.0;
                            if (node>=32) { lobe = smoothstep(0.61,0.99,mix(lo,hi,along)); }
                            sampleHit = vec4(hit,float(row),float(node),lobe);
                            geometry = vec4(normal,coverage);
                        }
                    }
                    if (volume<1.0 && a.z>0.0 && b.z>0.0) {
                        if (liveView) {
                            a = vec4(a.xy/a.z,a.z,-a.w/(max(1.0,rigFov())*a.z));
                            b = vec4(b.xy/b.z,b.z,-b.w/(max(1.0,rigFov())*b.z));
                        }
                        vec2 axis = b.xy-a.xy;
                        float along = clamp(dot(p-a.xy,axis)/max(dot(axis,axis),0.00000001),0.0,1.0);
                        vec4 stalk = mix(a,b,along);
                        vec2 delta = p-stalk.xy;
                        float len = length(delta);
                        float lobe = 0.0;
                        if (node>=32) { lobe = smoothstep(0.61,0.99,along); }
                        float r = stalk.w*(1.0+0.691*lobe);
                        float aa = min(0.0041,0.761*px+0.0017*abs(focus-stalk.z*0.31));
                        float h = sqrt(max(0.0,r*r-len*len));
                        float hit = stalk.z*(1.0-h);
                        float coverage = 1.0-smoothstep(r-aa,r+aa,len);
                        if (hit>=rear.x) { coverage = 0.0; }
                        float opacity = mix(coverage,geometry.w,volume);
                        if (coverage>=0.001) {
                            vec4 roundHit = vec4(hit,float(row),float(node),lobe);
                            vec3 profile = vec3(delta,h)/max(r,0.00001);
                            if (liveView) { profile.z = -profile.z; }
                            if (geometry.w>0.0) {
                                sampleHit.x = mix(hit,sampleHit.x,volume);
                                sampleHit.w = mix(lobe,sampleHit.w,volume);
                                profile = mix(profile,geometry.xyz,volume);
                            } else {
                                sampleHit = roundHit;
                            }
                            geometry = vec4(profile,opacity);
                        } else {
                            geometry.w *= volume;
                        }
                    }
                    if (geometry.w<0.001) { continue; }
                    if (sampleHit.x<front.x) {
                        rear = front;
                        behind = shape;
                        front = sampleHit;
                        shape = geometry;
                    } else {
                        rear = sampleHit;
                        behind = geometry;
                    }
                }
            }
        }
    }
    if (shape.w==0.0) { return back; }
    vec4 ground = back;
    if (shape.w<1.0 && behind.w>0.0) { ground = polyp(back,p,cam,t,rear,behind,volume); }
    return polyp(ground,p,cam,t,front,shape,volume);
}
// The sand takes the same refracted sun as the branching coral. Trace
// its relief in world space so a tilt down can pass between the beds.
float sandRise(vec2 q) {
    float bank = noise2(q*1.73);
    float furrow = 0.5+0.5*cos(42.0*q.y+17.0*q.x+6.5*noise2(q*2.1));
    return 0.22*bank+0.023*furrow+0.074*noise2(q*6.81);
}

// The branching colonies grow on a limestone sill above the sand.
float terrace(vec2 q, vec2 root) {
    float d = abs(q.y-root.y-1.38+0.084*sin(2.8*q.x));
    float edge = 1.0-smoothstep(4.1,5.34,abs(q.x));
    float plinth = 1.0-smoothstep(0.14,0.96,d);
    return sandRise(q)+edge*plinth*(0.49+0.16*noise2(q*4.71));
}

vec4 seabed(vec4 back, vec3 eye, vec3 ray, vec2 cam, float activeBed, float t) {
    if (ray.y>=-0.001 || activeBed<=0.0) { return back; }
    vec3 origin = eye+vec3(cam.x,cam.y,0.643*approach);
    float fall = max(0.11,1.612+origin.y);
    float along = -fall/ray.y;
    if (along*length(ray)>21.0) { return back; }
    vec2 base = vec2(cam.x,0.643*approach);
    float strength = smoothstep(0.12,1.02,fall);
    along = max(0.0,(0.98*strength-fall)/ray.y);
    for (int j = 0; j<14; j++) {
        vec2 xy = origin.xz+along*ray.xz;
        float gap = fall+along*ray.y-terrace(xy,base)*strength;
        if (abs(gap)<0.001) { break; }
        float slope = 0.29;
        if (abs(xy.y-base.y-1.38)<1.11) { slope = 1.18; }
        along += gap/(-ray.y+slope*length(ray.xz));
    }
    if (along>=back.a || along<=0.0) { return back; }
    vec3 hit = origin+ray*along;
    vec2 uv = hit.xz;
    float height = terrace(uv,base);
    vec3 normal = normalize(vec3(height-terrace(uv+vec2(0.013,0.0),base),0.022,height-terrace(uv+vec2(0.0,0.013),base)));
    float solar = 3.456-hit.y;
    float caustic = min(3.7,causticAt(uv+solar*slopeSun(),solar));
    float facing = max(0.0,dot(normal,subSun()));
    float silt = 0.28+0.38*noise2(uv*29.0)+0.49*noise2(uv*147.0);
    float pools = smoothstep(0.36,0.72,noise2(uv*2.9)+0.17*noise2(uv*13.1));
    vec3 silica = mix(vec3(0.006,0.062,0.097),vec3(0.014,0.152,0.168),pools);
    vec3 light = silica*silt*(0.165+facing*(0.14+0.84*caustic))*(0.19+sunlight);
    // Star polyps dot the sheltered hollows. The rings pulse outwards
    // in phase with the luminous tips higher on the reef.
    for (int i = 0; i<2; i++) {
        float k = float(i);
        vec2 tile = spin(uv,0.79*k)*(6.9+9.8*k);
        vec2 cell = floor(tile);
        float seed = hashCell(ivec2(cell+vec2(79.0,102.0*k)));
        if (seed<0.57) { continue; }
        vec2 d = fract(tile)-vec2(0.5)+0.25*(vec2(seed,hashCell(ivec2(cell)))-vec2(0.5));
        float r = length(d)/(0.123+0.249*seed);
        if (r>1.12) { continue; }
        float turn = atan(d.y,d.x+0.000001);
        float petal = 0.5+0.5*cos((13.0+floor(9.0*seed))*turn+3.8*r+0.67*sin(2.0*t+seed*15.0));
        float tip = 0.73+0.18*sin(7.0*turn+14.0*seed)+0.12*petal;
        float glow = exp(-370.0*square(r-tip))*petal+0.73*exp(-201.0*square(r-0.19));
        float beat = 0.56+0.44*sin(seed*51.0+3.0*t-4.1*r);
        vec3 pigment = mix(vec3(0.029,0.49,0.72),vec3(1.0,0.098,0.031),smoothstep(0.73,0.87,seed));
        light *= 0.41+0.59*smoothstep(0.52,1.06,r);
        light += pigment*coral*(0.055*petal*smoothstep(-1.0,-0.3,-r)+glow*(0.09+0.81*beat));
    }
    float range = along*length(ray);
    light = mix(light,vec3(0.002,0.015,0.047),smoothstep(2.3,10.0,range));
    float opacity = activeBed*(1.0-smoothstep(8.0,14.0,range));
    return vec4(mix(back.rgb,light,opacity),mix(back.a,along,opacity));
}

// Round each planted bank at its ends. Both sides of the perimeter
// meet at a tangent, with the authored frond spacing across the front.
vec4 bankHit(vec3 eye, vec3 ray, float z, float side) {
    float radius = 0.519*z;
    float span = max(1.24,0.5*resolution.x/resolution.y+0.019);
    float straight = span*z;
    float along = -1.0;
    float arc = 0.0;
    float across = 0.0;
    float face = side*sign(ray.z);
    float first = (face*radius-eye.z)/rigDivide(ray.z);
    float x = eye.x+ray.x*first;
    if (abs(x)<=straight && abs(ray.z)>0.00001) {
        along = first;
        arc = x/z;
        if (face<0.0) { arc = 2.0*span+1.6304866-x/z; }
        across = abs(ray.z);
    } else {
        float m = dot(ray.xz,ray.xz);
        if (m<=0.000001) { return vec4(0.0); }
        for (int j = 0; j<2; j++) {
            float endSign = 2.0*float(j)-1.0;
            vec2 rel = eye.xz-vec2(straight*endSign,0.0);
            float b = dot(rel,ray.xz);
            float discr = b*b-m*(dot(rel,rel)-radius*radius);
            if (discr<=0.0) { continue; }
            float root = sqrt(discr);
            float a = (side*root-b)/m;
            vec2 at = rel+a*ray.xz;
            if (endSign*at.x<0.0) { continue; }
            along = a;
            across = root/radius;
            arc = endSign*(span+0.519*atan(abs(at.x),at.y));
        }
    }
    if (along<=0.0) { return vec4(0.0); }
    float opacity = smoothstep(0.005,0.095,across/length(ray))*smoothstep(0.021,0.159,along*length(ray));
    // Stagger a short break in each colony at the rear join.
    float split = -span-1.6304866+0.17*(z-2.5);
    float period = 4.0*span+3.2609732;
    if (arc<split) { arc += period; }
    if (arc>split+period) { arc -= period; }
    opacity *= smoothstep(0.0,0.095,min(arc-split,split+period-arc));
    return vec4(arc,(eye.y+along*ray.y)/z-0.081,along,opacity);
}

vec4 draw(vec2 pixel) {
    vec2 p = centered(pixel);
    float t = 6.2831853*fract(time);
    vec2 cam = eyeShift();
    float px = max(1.0/resolution.y,1.16/resolution.x);
    vec4 col = texelFetch(sceneTex,ivec2(pixel),0);
    vec3 eye = rigEye();
    vec3 ray = rigRay(p);
    vec3 unitRay = normalize(ray);
    float away = 0.0;
    if (rigChanged()) {
        vec3 standard = vec3(p+vec2(0.0,0.081),0.519);
        away = smoothstep(0.001,0.5,length(eye)+length(ray-standard));
        col = seabed(col,eye,ray,cam,away,t);
    }
    // Traverse the far bank from outside in and the near bank in
    // reverse. Only the front planting is visible in the original shot.
    for (int layer = 0; layer<8; layer++) {
        float k = float(layer);
        float signHit = 1.0;
        if (layer>=4) {
            if (!rigChanged()) { break; }
            signHit = -1.0;
            k = 7.0-k;
        }
        float z = 3.45-0.61*k;
        vec4 bed = vec4(p,z,1.0);
        if (rigChanged()) {
            bed = bankHit(eye,ray,z,signHit);
            if (bed.w<=0.0 || bed.z>=col.a) { continue; }
        }
        float x = bed.x+cam.x/z;
        float h = bed.y+0.49+0.066*k+0.36*cam.y/z;
        h -= 0.17*smoothstep(0.33,0.94,abs(bed.x));
        if (h>0.384) { continue; }
        h -= 0.114*noise2(vec2(x*5.1,k*13.0));
        if (h>0.27) { continue; }
        vec4 under = col;
        float drift = 0.4*sin(8.0*h+t*2.0+x*9.0)+0.27*sin(13.0*h+t+11.7*x)+0.61*(tide-0.5);
        float zoom = 28.0-5.1*k;
        float g = (x+drift*h)*zoom;
        float base = floor(g);
        float cover = 1.0-smoothstep(-0.012,0.016,h);
        vec3 cold = vec3(0.002,0.028,0.044)*(1.0-0.28*k);
        // At a grazing angle the source silhouettes read like long,
        // dark strips. Ground the colonies in irregular patches of
        // encrusted stone lit through the same moving surface.
        if (away>0.0 && h<0.038) {
            vec3 root = eye+ray*bed.z;
            vec2 wall = vec2(x*z,root.y);
            float mass = noise2(wall*4.5+vec2(k*30.0,0.0));
            float pores = noise2(wall*47.0);
            float nodule = noise2(wall*11.0);
            float refuge = mass+0.61*nodule+0.32*pores;
            float shadow = smoothstep(0.49,1.19,refuge+0.31*smoothstep(-0.071,0.014,h));
            float depthY = 1.758-root.y-cam.y;
            vec2 tile = root.xz+vec2(cam.x,0.643*approach)+depthY*slopeSun();
            float flux = min(4.3,causticAt(tile,depthY));
            vec3 stone = mix(vec3(0.061,0.018,0.033),vec3(0.003,0.083,0.114),mass);
            stone *= (0.096+0.61*flux)*(0.25+sunlight)*(0.12+0.91*nodule)*pores;
            float speck = smoothstep(0.68,0.89,pores)*smoothstep(0.43,0.8,nodule);
            stone += vec3(0.42,0.093,0.047)*coral*speck*square(sin(2.0*t+13.0*nodule));
            cold = mix(cold,stone,away);
            cover *= mix(1.0,0.35+0.65*shadow,away);
        }
        col = vec4(mix(col.rgb,cold,cover),col.a);
        for (int j = -1; j<2; j++) {
            float id = base+float(j);
            float seed = hashCell(ivec2(vec2(id,k)));
            float b = hashCell(ivec2(vec2(id+27.0,k)));
            float c = hashCell(ivec2(vec2(id-44.0,k+89.0)));
            float size = (0.056+0.19*seed*seed)*(0.91-0.10*k);
            float u = h/size;
            float d = g-id-0.5+0.61*(b-0.5)+0.42*u*(c-0.5);
            if (abs(d)>0.94 || u < -0.34 || u > 1.24) { continue; }
            float w = 0.103-0.074*u;
            float body = 1.0-smoothstep(w-0.024,w+0.045,abs(d));
            float stem = body*(1.0-smoothstep(0.96,1.025,u));
            float thickness = 0.35+0.63*seed;
            float v = u-abs(d)*(0.49+0.22*c);
            float leaves = v*(7.0+8.0*b);
            float lobes = abs(fract(leaves+0.38*step(0.0,d))-0.5);
            float span = (0.13+0.58*b)*sqrt(max(0.0,1.0-square(v*2.0-0.80)));
            float width = 0.13+0.09*sin(leaves);
            float branch = (1.0-smoothstep(width,width+0.13,lobes))*(1.0-smoothstep(span*0.48,span+0.054,abs(d)));
            branch *= smoothstep(-0.15,0.15,v)*(1.0-smoothstep(0.73,0.92,v));
            float opacity = max(stem,branch)*smoothstep(-0.32,-0.03,u)*(1.0-0.35*k/3.0);
            vec3 pigment = mix(vec3(0.005,0.132,0.149),vec3(0.13,0.015,0.061),smoothstep(0.53,0.81,b));
            vec3 tissue = pigment*(0.16+0.88*u)*thickness*(0.35+0.62*branch)*(1.0-0.21*k);
            // The brighter side of the plume faces the opening overhead.
            float rim = exp(-49.0*abs(d-w*0.69))*smoothstep(-0.12,0.64,u);
            tissue += vec3(0.039,0.182,0.185)*rim*(0.29+0.69*sunlight);
            col = vec4(mix(col.rgb,tissue,opacity),col.a);
            vec3 ember = mix(vec3(0.084,0.78,0.93),vec3(1.63,0.16,0.046),smoothstep(0.31,0.64,c));
            float flame = coral*(0.035+0.96*square(sin(13.0*seed+2.0*t)))*b;
            float distanceTip = length(vec2(d,(u-1.0)*size*zoom));
            float tip = 1.0-smoothstep(0.015,0.067+0.07*b,distanceTip);
            float sparks = branch*square(smoothstep(0.03,0.52,abs(d)));
            float glow = tip+0.24*exp(-8.0*distanceTip)+0.61*sparks;
            // Pin lights fold around the stem, firing in waves from root
            // to tip. Backlit lobes glow through the nearer forest.
            float wave = 0.5+0.5*cos(8.2*u-4.0*t+2.2*x+5.0*seed);
            float impulse = square(square(wave));
            float bud = exp(-square((abs(d)-0.76*span)/0.10)-square(lobes/0.17));
            float fade = smoothstep(0.08,0.24,v)*(1.0-smoothstep(0.64,0.86,v));
            float flare = (0.85*bud+0.11*branch)*fade*(0.091+1.02*impulse);
            vec3 spores = mix(vec3(0.063,0.55,0.72),vec3(1.06,0.177,0.11),smoothstep(0.24,0.61,c));
            col = vec4(col.rgb+ember*flame*glow+spores*coral*flare*(0.66+0.23*b),col.a);
            cover = max(cover,opacity);
        }
        if (rigChanged()) {
            float range = bed.z*length(ray);
            float support = bed.w*(1.0-away*(1.0-smoothstep(-0.19,-0.032,h)));
            support *= 1.0-smoothstep(5.0,12.0,range);
            col = mix(under,col,support);
            cover *= support;
        }
        if (cover>0.57) { col.a = bed.z; }
    }
    col = reef(col,p,cam,px,t);
    if (particles>0.0) {
        // Additional curtains of drifting snow fill the oblique
        // views. Fade at glancing angles before the projected pitch
        // collapses, and test the true distance against the reef.
        for (int i = 0; i<42; i++) {
            float k = float(i);
            float weight = 1.0;
            vec3 flakes = ray;
            vec3 start = eye;
            float sheet = 0.0;
            if (i>=14) {
                if (!rigChanged() || abs(unitRay.z)>=0.46) { break; }
                k -= 14.0;
                sheet = 43.0;
                weight = away*(1.0-smoothstep(0.09,0.46,abs(unitRay.z)));
                flakes = ray.zyx;
                start = eye.zyx;
                float sideBlend = smoothstep(-0.18,0.18,abs(unitRay.y)-abs(unitRay.x));
                if (i>=28) {
                    k -= 14.0;
                    weight *= sideBlend;
                    flakes = ray.xzy;
                    start = eye.xzy;
                    sheet = 81.0;
                } else { weight *= 1.0-sideBlend; }
            } else if (rigChanged()) {
                weight = mix(1.0,smoothstep(0.09,0.46,abs(unitRay.z)),away);
            }
            float z = 0.92+0.34*k+0.058*k*k;
            vec2 point = p*z+cam;
            if (rigChanged()) {
                if (weight<=0.0) { continue; }
                float depth = (sign(flakes.z)*z*0.519-start.z)/rigDivide(flakes.z);
                if (depth<=0.01 || depth>=col.a) { continue; }
                point = start.xy+flakes.xy*depth-vec2(0.0,0.081*z)+cam;
                z = depth;
            }
            if (z>=col.a) { break; }
            k += sheet;
            float pitch = 0.37+0.11*sin(k*4.6);
            vec2 drift = vec2(0.24*sin(t+0.53*k+point.y),0.36*cos(2.0*t+point.x+k));
            vec2 grid = (point+drift)/pitch;
            vec2 id = floor(grid)+vec2(730.0*k,51.0*k);
            float seed = hashCell(ivec2(id));
            if (seed>particles*0.39) { continue; }
            float a = hashCell(ivec2(id+vec2(72.0,8.0)));
            float b = hashCell(ivec2(id+vec2(13.0,37.0)));
            vec2 delta = (fract(grid)-vec2(0.5)-0.61*(vec2(a,b)-vec2(0.5)))*pitch;
            float d2 = dot(delta,delta);
            float body = 0.0028+0.0055*pow(a,7.0);
            float blur = 0.0018*abs(z-8.0*focus);
            float area = min(square(body)+square(blur)+square(px*z*0.53),square(0.074*pitch));
            float r = d2/area;
            float areaRate = square(body)/area;
            float sparkle = areaRate*(exp(-r)+0.08*exp(-0.19*r));
            vec3 tint = mix(vec3(0.3,0.81,1.0),vec3(1.0,0.48,0.12),smoothstep(0.83,0.95,b));
            col = vec4(col.rgb+tint*(1.0-smoothstep(particles*0.28,particles*0.39,seed))*weight*sparkle*(0.28+1.45*square(sin(2.0*t+33.0*b))),col.a);
        }
    }
    return col;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
