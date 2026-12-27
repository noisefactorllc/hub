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
uniform float breath;
uniform float curl;
uniform highp sampler2D poseTex;
uniform highp sampler2D boundsTex;
uniform highp sampler2D solarTex;
uniform highp sampler2D landTex;
uniform highp sampler2D strataTex;
uniform highp sampler2D bankTex;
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

float spine(float z) {
    return 0.213*z+0.197*sin(0.493*z)+0.276*smoothstep(4.0,8.0,z)+10.63*smoothstep(11.0,26.0,z);
}
float scaleAt(float z) {
    return 1.0-0.842*smoothstep(11.0,27.0,z);
}
float crest(float z) {
    return 0.251*sin(z*0.631)+0.049*z+1.137*smoothstep(16.0,22.0,z)-1.31*smoothstep(22.0,26.3,z);
}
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

vec3 authoredEye() {
    return vec3(spine(6.3*approach-0.27)+0.113+0.591*(travel-0.5),1.419+0.699*altitude+crest(6.3*approach-0.27),6.3*approach-0.27);
}

vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 pos = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    // Keep the eye clear of the raised joints when flying low along the
    // path. Outside the spine the camera can descend into the cloud deck.
    float s = scaleAt(pos.z);
    float height = crest(pos.z);
    float track = 1.0-smoothstep(1.61,2.76,abs(pos.x-spine(pos.z))/s);
    track *= smoothstep(-8.1,-6.7,pos.z)*(1.0-smoothstep(23.81,25.2,pos.z));
    float clearance = max(0.0,height+1.03*s-pos.y);
    pos.y += track*clearance*clearance/(0.36*s+clearance);
    return pos;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.013*cos(phase));
    vec2 yz = turn(vec2(film.y,0.749),0.211+0.021*sin(phase));
    vec2 xz = turn(vec2(film.x,yz.y),-(0.029*cos(0.417*(6.3*approach+2.47))+0.417));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}


// Follow the connected shell outwards. A shared joint or a crossing rib
// can cover the exit of the current sweep, including its signed end cap.
vec3 shellExit(vec3 eye, vec3 ray, float limit) {
    vec3 hit = vec3(0.0,-1.0,-1.0);
    for (int passIndex = 0; passIndex < 28; passIndex++) {
        float prior = hit.x;
        vec3 probe = eye+prior*ray;
        for (int g = 0; g < 28; g++) {
            vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
            vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
            if (any(lessThan(probe,lo.xyz)) || any(greaterThan(probe,hi.xyz))) { continue; }
            for (int i = int(lo.w); i < int(hi.w); i++) {
                vec4 a = texelFetch(poseTex,ivec2(0,i),0);
                vec4 b = texelFetch(poseTex,ivec2(1,i),0);
                vec4 basis = texelFetch(poseTex,ivec2(2,i),0);
                float len = abs(basis.w);
                float k = (a.w-b.w)/len;
                float ortho = 1.0-k*k;
                vec3 o = probe-a.xyz;
                float axial = dot(o,basis.xyz);
                float f = clamp((axial-k*a.w)/ortho,0.0,len);
                vec3 radial = o-f*basis.xyz;
                if (dot(radial,radial)>sq(a.w-k*f+0.000002)) { continue; }
                float proj = dot(ray,basis.xyz);
                float rel = dot(o,ray);
                float rem = dot(o,o);
                float qa = ortho-proj*proj;
                float qb = ortho*rel+proj*(k*a.w-axial);
                float qc = ortho*rem-axial*axial+2.0*k*a.w*axial-a.w*a.w;
                float disc = qb*qb-qa*qc;
                float farT = 0.0;
                if (disc>0.0 && (qb>0.0 || qa>0.0)) {
                    float at = 0.0;
                    if (qb>0.0) { at = -qc/(qb+sqrt(disc)); }
                    else { at = (-qb+sqrt(disc))/qa; }
                    float h = axial+at*proj;
                    if (h>=k*a.w && h<=len+k*b.w) { farT = at; }
                }
                float r = rel*rel-rem+a.w*a.w;
                if (r>0.0) { farT = max(farT,-rel+sqrt(r)); }
                vec3 tail = probe-b.xyz;
                float u = dot(tail,ray);
                float v = u*u-dot(tail,tail)+b.w*b.w;
                if (v>0.0) { farT = max(farT,-u+sqrt(v)); }
                if (prior+farT>hit.x) { hit = vec3(prior+farT,float(i),-1.0); }
            }
        }
        if (hit.x>=limit) { return vec3(limit,-1.0,0.0); }
        if (hit.x<=prior+0.000002) { break; }
    }
    if (hit.y<0.0) { return vec3(limit,-1.0,0.0); }
    return hit;
}
vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(1e-8));
    // Move the origin to each cluster's entry plane to keep the small
    // tip radii significant in the quadratic discriminants.
    float change = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0))+abs(rigFov()-1.0);
    change += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float recenter = smoothstep(0.0,0.031,change);
    for (int g = 0; g < 28; g++) {
        vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
        vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
        vec3 t0g = (lo.xyz-eye)*inv;
        vec3 t1g = (hi.xyz-eye)*inv;
        vec3 entry = min(t0g,t1g);
        vec3 exitT = max(t0g,t1g);
        float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        float advance = start*max(recenter,smoothstep(6.0,9.0,start));
        vec3 localEye = eye+ray*advance;
        for (int i = int(lo.w); i < int(hi.w); i++) {

            // A swept sphere with linearly changing radius. Intersect the
            // tangent cone between its end caps and both spherical joints.
            vec4 startP = texelFetch(poseTex,ivec2(0,i),0);
            vec4 endP = texelFetch(poseTex,ivec2(1,i),0);
            vec4 basis = texelFetch(poseTex,ivec2(2,i),0);
            vec3 o = localEye-startP.xyz;
            float len = abs(basis.w);
            float k = (startP.w-endP.w)/len;
            float axial = dot(o,basis.xyz);
            float proj = dot(ray,basis.xyz);
            float rel = dot(o,ray);
            float rem = dot(o,o);
            float ortho = 1.0-k*k;
            if (start==0.0) {
                float f = clamp((axial-k*startP.w)/ortho,0.0,len);
                vec3 radial = o-f*basis.xyz;
                if (dot(radial,radial)<sq(startP.w-k*f)) {
                    return shellExit(eye,ray,limit);
                }
            }
            float a = ortho-proj*proj;
            float b = ortho*rel+proj*(k*startP.w-axial);
            float c = ortho*rem-axial*axial+2.0*k*startP.w*axial-startP.w*startP.w;
            float disc = b*b-a*c;
            if (disc>0.0 && (abs(a)>0.0000001 || b<0.0)) {
                float at = 0.0;
                if (abs(a)<0.00001 && b<0.0) { at = c/(-b+sqrt(disc)); }
                else { at = (-b-sqrt(disc))/a; }
                float h = axial+at*proj;
                at += advance;
                if (h>=k*startP.w && h<=len+k*endP.w && at>0.0 && at<best.x) {
                    best = vec3(at,float(i),sqrt(disc));
                }
            }
            float r = rel*rel-rem+startP.w*startP.w;
            if (r>0.0) {
                float t = advance+(-rel-sqrt(r));
                if (t>0.0 && t<best.x) { best = vec3(t,float(i),sqrt(r)); }
            }
            // Assign shared joints to the next segment's initial sphere.
            // Preserve an enlarged cap when the taper had to be limited.
            vec3 tail = localEye-endP.xyz;
            float u = dot(tail,ray);
            float v = u*u-dot(tail,tail)+endP.w*endP.w;
            if (v>0.0 && basis.w>0.0) {
                float t = advance+(-u-sqrt(v));
                if (t>0.0 && t<best.x) { best = vec3(t,float(i),sqrt(v)); }
            }
        }
    }
    return best;
}
vec3 sun() { return normalize(vec3(1.213,0.396,1.0)); }
float transmission(vec3 p) {
    vec2 xy = (p.xy-p.z*sun().xy/sun().z)/0.091+vec2(457.5,170.5);
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    ivec2 base = ivec2(floor(xy));
    vec2 f = fract(xy);
    vec4 z = vec4(texelFetch(solarTex,base,0).x,texelFetch(solarTex,base+ivec2(1,0),0).x,
                  texelFetch(solarTex,base+ivec2(0,1),0).x,texelFetch(solarTex,base+ivec2(1,1),0).x);
    vec4 amount = smoothstep(vec4(-0.15),vec4(0.36),vec4(p.z)-z+vec4(0.139));
    float light = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    float border = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}


float sampleSaddle(vec2 p) {
    vec2 pixel = clamp(vec2((p.x-spine(p.y))/0.014,p.y/0.027)+vec2(159.5,64.5),vec2(0.0),vec2(318.999,1150.999));
    return textureLod(landTex,(pixel+vec2(0.5))/vec2(320.0,1152.0),0.0).x;
}
float floorAt(vec2 p) {
    float level = sampleSaddle(p);
    if (p.y< -0.7) {
        float z = -1.4-p.y;
        vec2 folded = vec2(p.x-spine(p.y)+spine(z),z);
        float rear = sampleSaddle(folded)-crest(z)+crest(p.y);
        level = mix(level,rear,smoothstep(-0.7,0.19,z));
    }
    return level;
}

// Close the underside along the articulated spine. Each exposed
// vertebra narrows into its neighbour and carries a fluted keel.
float baseField(vec3 p) {
    float z = p.z;
    float size = scaleAt(z);
    float x = abs(p.x-spine(z))/size;
    float fold = (z-2.51-0.107*sin((z-2.51)*1.138))/1.687;
    float plate = sq(1.0-abs(fract(fold+0.5)*2.0-1.0));
    float y = (p.y-crest(z))/size;
    float flute = 0.047*cos(13.0*x+3.11*z)+0.023*sin(21.71*z+5.1*x);
    float belly = 1.19-0.191*x*x+0.17*plate+flute;
    float root = 1.41+0.38*plate+0.083*cos(4.17*z)+0.31*y;
    float bound = max(-y-belly,x-root+1.87*(1.0-smoothstep(-4.41,-2.41,z)));
    return max(bound*size,max(z-24.38,-4.35-z));
}

float ridgeField(vec3 p) {
    float gap = p.y-floorAt(p.xz);
    float lower = baseField(p);
    float r = max(0.0,0.081-abs(gap-lower));
    return max(gap,lower)+r*r/0.324;
}

float ledgeTrace(vec3 eye, vec3 ray, float limit) {
    float first = 0.021;
    float last = min(limit,35.0);
    // Bound the sloping saddle before sampling its texture. Enter from
    // the far end as well as from the original forward direction.
    if (abs(ray.z)>0.00001) {
        float a = (-4.36-eye.z)/ray.z;
        float b = (24.39-eye.z)/ray.z;
        first = max(first,min(a,b));
        last = min(last,max(a,b));
    }
    if (abs(ray.y)>0.00001) {
        float a = (-2.82-eye.y)/ray.y;
        float b = (3.17-eye.y)/ray.y;
        first = max(first,min(a,b));
        last = min(last,max(a,b));
    }
    float d = first;
    float prev = d;
    for (int i = 0; i<87; i++) {
        if (d>last) { break; }
        vec3 p = eye+ray*d;
        float scale = scaleAt(p.z);
        float gap = abs(p.x-spine(p.z))-2.23*scale;
        if (gap>0.081) {
            prev = d;
            float slope = 0.36+1.38*smoothstep(7.1,11.0,p.z);
            d += gap/(0.001+abs(ray.x)+slope*abs(ray.z));
            continue;
        }
        float field = ridgeField(p);
        if (field<0.0) {
            for (int j = 0; j<9; j++) {
                float mid = 0.5*(prev+d);
                if (ridgeField(eye+mid*ray)>0.0) { prev = mid; } else { d = mid; }
            }
            return d;
        }
        prev = d;
        float bound = max(0.0,p.y-crest(p.z)-0.52*scale);
        d += max(0.005+0.0013*d,max(0.56*bound,min(0.51,field*0.31)));
    }
    return 180.0;
}

float terrain(vec3 eye, vec3 ray, float limit) {
    if (ray.y>0.163) { return 180.0; }
    float d = 0.35;
    float last = 0.0;
    for (int k = 0; k < 66; k++) {
        d = min(d,min(38.0,limit));
        vec3 p = eye+ray*d;
        if (p.z>28.0) { break; }
        float separation = abs(p.x-spine(p.z))-2.103;
        if (separation>0.5) {
            if (d>=limit || d>=38.0) { break; }
            last = d;
            d += separation/(abs(ray.x)+0.511*abs(ray.z)+0.001+1.291*smoothstep(6.0,13.0,p.z));
            continue;
        }
        float h = p.y-floorAt(p.xz);
        if (h < 0.0) {
            for (int i = 0; i < 7; i++) {
                float mid = (last+d)*0.5;
                vec3 pos = eye+ray*mid;
                if (pos.y > floorAt(pos.xz)) { last = mid; } else { d = mid; }
            }
            return d;
        }
        if (d >= limit || d >= 38.0) { break; }
        last = d;
        d += max(0.013+d*0.009,min(0.52+d*0.037,h*0.39));
    }
    return 180.0;
}


vec4 mineral(vec2 p) {
    vec2 uv = (abs(fract(p*0.5)*2.0-vec2(1.0))*638.999+vec2(0.5))/640.0;
    return textureLod(strataTex,uv,0.0);
}

vec3 cancellous(vec3 p, vec3 rawN, vec3 ray, vec2 patchUV, vec3 tangent, float weathering, float distance, float lit) {
    vec3 n = rawN;
    vec3 east = normalize(tangent);
    vec3 north = cross(n,east);
    vec2 stepUV = vec2(0.0029,0.0)*max(1.0,0.19*distance);
    float quality = 1.0-smoothstep(3.0,23.0,distance);
    vec2 slope = vec2(dot(ray,east),dot(ray,north));
    vec2 uv = patchUV;
    // The compact crust gives way to a cellular core. Intersect the
    // visible wall before sampling its normal and aperture to the sky.
    float view = sat(-dot(ray,n));
    vec2 delta = slope*(0.049*quality/(0.47+0.53*view));
    float lumen = mineral(patchUV).z*weathering;
    float recess = 0.0;
    if (lumen>0.017 && quality>0.03) {
        float prev = lumen;
        for (int j = 1; j<=9; j++) {
            float level = float(j)*0.111111111;
            float gap = mineral(patchUV+delta*level).z*weathering-level;
            if (gap<0.0) {
                recess = level-0.111111111*(-gap)/max(0.0001,prev-gap);
                break;
            }
            prev = gap;
            recess = level;
        }
        uv = patchUV+delta*recess;
    }
    vec4 base = mineral(uv);
    vec4 micro = mineral(uv*4.0);
    vec4 fibers = mineral(uv*vec2(3.0,0.331));
    float density = sat(weathering*(0.57+base.x));
    float coarse = base.y+(0.371-0.86*density)*base.z;
    vec4 du = mineral(uv+stepUV);
    vec4 dv = mineral(uv+stepUV.yx);
    float ex = du.y+(0.371-0.86*density)*du.z-coarse;
    float ey = dv.y+(0.371-0.86*density)*dv.z-coarse;
    float fissure = smoothstep(0.62,0.81,micro.z+0.23*base.z);
    float knot = smoothstep(0.39,0.81,fibers.x+base.y*0.31);
    float rough = sat(0.19+0.273*base.x+0.173*micro.a+0.213*weathering+0.19*recess);
    n = normalize(n-(east*ex+north*ey)*(0.471+1.61*quality)+north*(micro.w-0.5)*0.173*quality+east*(fibers.y-0.449)*0.351*quality);
    float wear = sat(0.013+0.873*base.x+0.34*micro.y+0.32*knot);
    vec3 ivory = mix(vec3(0.246,0.19,0.151),vec3(0.957,0.897,0.803),wear);
    float ambient = sat(0.517+0.431*n.y);
    float direct = sat(dot(n,sun()))*lit;
    float rim = pow(sat(1.0-dot(n,-ray)),4.0);
    float occl = 1.0-sat(0.543*recess+0.351*lumen+0.193*fissure*density*quality);
    vec2 lateralSun = vec2(dot(east,sun()),dot(north,sun()));
    float roof = mineral(uv+lateralSun*0.017).z*weathering;
    float recessShadow = smoothstep(0.031,0.471,recess-roof);
    direct *= 1.0-0.93*recessShadow;
    float up = sat(0.311-0.547*n.y);
    vec3 diffuse = vec3(0.447,0.451,0.486)*(0.219+1.087*ambient);
    diffuse += vec3(0.899,0.471,0.203)*up*(0.721+0.417*veil)*sat(1.0-0.37*recess);
    diffuse += vec3(4.59,3.17,1.91)*direct;
    // Mineral gloss follows the individual lamellae. Broad porous patches
    // scatter their glint across a wider angle than polished ivory.
    float alpha = max(0.084,rough*rough);
    vec3 hv = sun()-ray;
    vec3 halfDir = hv*inversesqrt(max(0.0001,dot(hv,hv)));
    float nv = max(0.021,dot(n,-ray));
    float nl = sat(dot(n,sun()));
    float nh = sat(dot(n,halfDir));
    float vm = nv*sqrt(sq(nl)*(1.0-sq(alpha))+sq(alpha));
    float lm = nl*sqrt(sq(nv)*(1.0-sq(alpha))+sq(alpha));
    float d = sq(alpha)/max(0.00001,3.14159265*sq(1.0+sq(nh)*(sq(alpha)-1.0)));
    float fresnel = 0.038+0.962*pow(1.0-sat(dot(sun(),halfDir)),5.0);
    float glaze = nl*d*0.5*fresnel/max(0.005,vm+lm);
    vec3 backlit = vec3(1.0,0.673,0.418)*(0.613*rim*(0.19+0.81*lit)+3.31*glaze*lit);
    float contact = mix(0.867,1.0,smoothstep(0.07,1.11,p.y-crest(p.z)));
    vec3 poreTint = mix(vec3(1.0),vec3(1.29,0.839,0.533),sat(1.1*recess));
    return (poreTint*ivory*diffuse*mix(0.793,1.253,micro.w)+backlit)*(0.227+0.773*occl)*contact;
}

// On a narrow tip even a small angle error travels across a pore.
// Reduce to the nearest octant before mapping the angle onto the enamel.
float enamelAngle(vec2 axis) {
    vec2 q = abs(axis);
    float x = min(q.x,q.y)/max(0.0000001,max(q.x,q.y));
    float a = 0.0;
    if (x>0.41421356) {
        a = 0.785398163;
        x = (x-1.0)/(x+1.0);
    }
    float r = x*x;
    float terms = 0.076923077-r*0.066666667;
    terms = 0.090909091-r*terms;
    terms = 0.111111111-r*terms;
    terms = 0.142857143-r*terms;
    terms = 0.2-r*terms;
    terms = 0.333333333-r*terms;
    a += x*(1.0-r*terms);
    if (q.y>q.x) { a = 1.570796327-a; }
    if (axis.x<0.0) { a = 3.141592654-a; }
    if (axis.y<0.0) { a = -a; }
    return a;
}

vec3 objectLight(vec3 p, vec3 ray, vec3 hit, float lit) {
    int i = int(hit.y);
    vec4 a = texelFetch(poseTex,ivec2(0,i),0);
    vec4 basis = texelFetch(poseTex,ivec2(2,i),0);
    vec4 key = texelFetch(poseTex,ivec2(3,i),0);
    float k = key.x;
    float f = clamp((dot(p-a.xyz,basis.xyz)-k*a.w)/(1.0-k*k),0.0,abs(basis.w));
    vec3 n = normalize(p-a.xyz-f*basis.xyz);
    // Wrap once over the transported radial frame. Arc length fixes
    // the position along the bone as its joints articulate.
    vec3 lateral = cross(vec3(0.0,0.0,1.0),basis.xyz);
    if (dot(lateral,lateral)<0.00000001) { lateral = vec3(1.0,0.0,0.0); }
    lateral = normalize(lateral);
    vec3 field = cross(basis.xyz,lateral);
    vec2 circle = vec2(-dot(n,field),dot(n,lateral));
    if (dot(circle,circle)<0.00000001) { circle = vec2(1.0,0.0); }
    float phi = enamelAngle(circle+vec2(0.00001,0.0))*0.3183098862;
    float s = key.z+f+dot(n,basis.xyz)*0.219;
    vec2 uv = vec2(phi+0.21*key.y,s*0.769+key.y*3.611);
    uv += vec2(0.047,-0.037)*mineral(uv).x;
    vec3 tangent = cross(basis.xyz,n)+0.00001*lateral;
    if (dot(tangent,tangent)<0.00000001) { tangent = lateral; }
    float damage = 0.063+0.811*(1.0-smoothstep(0.0,2.491,s));
    damage += 0.191*smoothstep(0.53,0.78,mineral(uv).x);
    if (key.w>0.5) {
        damage = 0.197+0.311*key.y;
        uv = vec2(p.z+0.319*p.y,p.x+0.547*p.y)*0.491;
    }
    damage = min(1.0,damage);
    float foot = 0.717+0.283*smoothstep(-0.17,0.203,p.y-floorAt(p.xz+n.xz*0.13));
    if (hit.z<0.0) { n = -n; }
    return foot*cancellous(p,n,ray,uv,tangent,damage,hit.x,lit);
}

vec3 ground(vec3 p, vec3 ray, float d, float lit) {
    vec2 e = vec2(0.021+min(0.073,d*0.0043),0.0);
    vec3 n = normalize(vec3(floorAt(p.xz-e)-floorAt(p.xz+e),2.0*e.x,floorAt(p.xz-e.yx)-floorAt(p.xz+e.yx)));
    float center = (p.x-spine(p.z))/scaleAt(p.z);
    float drift = 0.079*sin(1.97*p.z)+0.129*(mineral(p.xz*0.267).x-0.47);
    float dirt = 1.0-smoothstep(0.389,1.011,abs(center+drift));
    // Local horizons also shade the recesses between transverse ridges.
    float horizon = 0.0;
    for (int j = 0; j<5; j++) {
        float stepSize = 0.048*pow(2.0,float(j));
        vec3 testP = p+stepSize*sun();
        horizon = max(horizon,(floorAt(testP.xz)-testP.y-0.007)/stepSize);
    }
    float visible = 1.0-smoothstep(0.021,0.191,horizon);
    vec2 q = vec2(p.x-0.29*spine(p.z),p.z+0.18*p.y);
    vec3 bone = cancellous(p,n,ray,q*0.79,vec3(n.y,-n.x,0.0),0.029+0.271*(1.0-dirt),d,lit*visible);
    float pebbles = mineral(p.xz*0.941).y;
    vec2 off = vec2(0.21,0.0);
    float bowl = floorAt(p.xz+off)+floorAt(p.xz-off)+floorAt(p.xz+off.yx)+floorAt(p.xz-off.yx)-4.0*p.y;
    float cavities = smoothstep(0.0,0.391,bowl);
    vec4 gravel = mineral(q*2.317);
    float driftSand = mineral(q*0.381+vec2(gravel.x*0.013)).x;
    vec3 pigment = mix(vec3(0.291,0.19,0.103),vec3(0.549,0.387,0.273),sat(pebbles+0.31*gravel.a));
    vec3 warmSun = vec3(3.83,2.37,1.39)*lit*visible*sat(dot(n,sun()));
    vec3 gravelLight = vec3(0.363,0.343,0.349)*(0.69+0.431*n.y)+warmSun;
    vec3 track = pigment*gravelLight*(0.379+0.871*gravel.a+0.317*driftSand);
    return (1.0-0.571*cavities*(1.0-0.769*dirt))*mix(bone,track,dirt*0.763);
}

// The column of porous bone below the walking surface catches
// reflected cloud light along the rims of the individual joints.
vec3 keelLight(vec3 p, vec3 ray, float distance, float light) {
    float h = 0.004+distance*0.00065;
    vec2 e = vec2(h,0.0);
    vec3 gradient = vec3(ridgeField(p+e.xyy)-ridgeField(p-e.xyy),ridgeField(p+e.yxy)-ridgeField(p-e.yxy),ridgeField(p+e.yyx)-ridgeField(p-e.yyx));
    vec3 n = gradient/max(0.00001,length(gradient));
    vec3 axis = vec3(spine(p.z+0.1)-spine(p.z-0.1),0.0,0.2);
    vec3 tangent = axis-n*dot(n,axis);
    if (dot(tangent,tangent)<0.00001) { tangent = cross(n,vec3(0.0,1.0,0.0)); }
    float x = p.x-spine(p.z);
    float y = p.y-crest(p.z);
    vec2 uv = vec2(p.z+0.37*y,x+0.91*y+0.043*sin(5.9*p.z));
    float patina = mineral(uv*0.43).x;
    vec3 bone = cancellous(p,n,ray,uv*0.67,tangent,0.53+patina*0.27,distance,light);
    float bounce = 0.047+0.18*sat(-n.y);
    return bone+vec3(1.0,0.61,0.34)*patina*bounce;
}

// The weathered cranium joins the spine at a fused atlas vertebra.
float relicSmin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

float relicSmax(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return max(a, b) + h * h * k * 0.25;
}

float relicCap(vec3 p, vec3 a, vec3 b, float ra, float rb) {
    vec3 ba = b - a;
    float t = sat(dot(p - a, ba) / max(0.00001, dot(ba, ba)));
    return length(p - a - ba * t) - mix(ra, rb, t);
}

float relicEllipsoid(vec3 p, vec3 r) {
    vec3 pr = p / r;
    float k0 = length(pr);
    float k1 = length(pr / r);
    return k0 * (k0 - 1.0) / max(0.0001, k1);
}

float relicArcXY(vec3 p, vec2 center, float radius, float aMid, float halfSpan,
                 float z0, float z1, float zBend, float r0, float r1, float rCrown) {
    vec2 rot = turn(p.xy - center, -aMid);
    float a = clamp(enamelAngle(rot+vec2(0.000001,0.0)), -halfSpan, halfSpan);
    float u = (a + halfSpan) / max(0.00001, 2.0 * halfSpan);
    vec2 arcPt = vec2(cos(a), sin(a)) * radius;
    vec2 dxy = rot - arcPt;
    float arch = 4.0 * u * (1.0 - u);
    float dz = p.z - (mix(z0, z1, u) + zBend * arch);
    float r = mix(r0, r1, u) + rCrown * arch;
    return sqrt(dot(dxy, dxy) + dz * dz) - r;
}

vec3 relicLocal(vec3 p) {
    return vec3(p.x - spine(p.z), p.y - crest(p.z), p.z + 3.8);
}

float relicField(vec3 p) {
    vec3 q = relicLocal(p);
    float ax = abs(q.x);
    vec3 qSym = vec3(ax, q.y, q.z);

    // Elevated vaulted braincase, continuous basioccipital keel, and sagittal fin.
    float domePost = relicEllipsoid(q - vec3(0.0, 1.14, 0.18), vec3(1.78, 1.50, 1.66));
    float domeAnt = relicEllipsoid(q - vec3(0.0, 0.94, -0.90), vec3(1.34, 1.12, 1.32));
    float cranium = relicSmin(domePost, domeAnt, 0.56);

    float keel = relicEllipsoid(q - vec3(0.0, -0.24, 0.18), vec3(1.42, 1.04, 1.98));
    float spineNeck = relicCap(q, vec3(0.0, -0.44, 0.45), vec3(0.0, -0.46, 2.48), 1.24, 1.04);
    float flankWeld = relicCap(qSym, vec3(1.16, -0.46, 1.24), vec3(1.26, -0.32, 2.44), 0.56, 0.46);
    cranium = relicSmin(cranium, keel, 0.40);
    cranium = relicSmin(cranium, spineNeck, 0.36);
    cranium = relicSmin(cranium, flankWeld, 0.30);

    float sagArc = relicArcXY(vec3(q.z, q.y, q.x), vec2(-0.06, 0.80), 1.92, 1.54, 0.94,
                              0.0, 0.0, 0.0, 0.14, 0.19, 0.04);
    float sagBlade = max(sagArc, ax - (0.14 + 0.22 * (1.0 - smoothstep(1.78, 2.74, q.y))));
    float notch = (q.z - 0.42) / 0.20;
    sagBlade += 0.050 * exp(-notch * notch) * smoothstep(2.05, 2.60, q.y);
    cranium = relicSmin(cranium, sagBlade, 0.24);

    // Grounded atlas neural arch plunging deep into the vertebral keel, plus wings.
    float aArc = relicArcXY(q, vec2(0.0, 0.48), 1.38, 1.5707963, 2.08,
                            2.02, 2.02, -0.26, 0.44, 0.44, -0.21);
    float aSpine = relicCap(q, vec3(0.0, 1.76, 1.76), vec3(0.0, 2.16, 1.52), 0.20, 0.085);
    float condyle = relicCap(qSym, vec3(1.22, -0.72, 2.26), vec3(1.38, 0.48, 1.92), 0.48, 0.36);
    float atlas = relicSmin(relicSmin(aArc, aSpine, 0.15), condyle, 0.24);

    float wingMain = relicCap(qSym, vec3(1.32, 0.28, 1.90), vec3(2.52, 0.72, 1.22), 0.36, 0.11);
    float wingRib = relicCap(qSym, vec3(1.22, -0.44, 1.72), vec3(2.08, 0.40, 1.38), 0.34, 0.14);
    float wing = relicSmin(wingMain, wingRib, 0.18);
    atlas = relicSmin(atlas, wing, 0.22);
    float wingHole = relicCap(qSym, vec3(1.66, 0.34, 2.22), vec3(1.80, 0.42, 1.04), 0.16, 0.16);
    atlas = relicSmax(atlas, -wingHole, 0.06);

    // Zygomatic cheekbone arches and overhanging supraorbital brow ridges.
    float zygoA = relicCap(qSym, vec3(1.04, 0.18, -1.72), vec3(1.94, 0.32, -0.58), 0.21, 0.20);
    float zygoB = relicCap(qSym, vec3(1.94, 0.32, -0.58), vec3(1.68, 0.60, 0.62), 0.20, 0.24);
    float jugal = relicCap(qSym, vec3(1.88, 0.34, -0.45), vec3(2.46, 0.56, 0.24), 0.17, 0.06);
    float browA = relicCap(qSym, vec3(0.80, 1.52, -1.48), vec3(1.58, 1.52, -0.60), 0.20, 0.24);
    float browB = relicCap(qSym, vec3(1.58, 1.52, -0.60), vec3(1.56, 1.36, 0.26), 0.24, 0.27);
    float browSpur = relicCap(qSym, vec3(1.32, 1.48, -0.78), vec3(1.78, 2.08, -0.32), 0.19, 0.065);
    float arches = relicSmin(relicSmin(zygoA, zygoB, 0.15), jugal, 0.14);
    arches = relicSmin(arches, relicSmin(relicSmin(browA, browB, 0.15), browSpur, 0.14), 0.18);

    // Tapered weathered rostrum and palatal prow toward z = -6.8.
    float rostrumTop = relicCap(q, vec3(0.0, 1.12, -1.12), vec3(0.0, 0.52, -2.96), 0.66, 0.18);
    float maxilla = relicCap(qSym, vec3(0.92, 0.40, -1.32), vec3(0.26, 0.30, -2.88), 0.38, 0.15);
    float jawKeel = relicCap(q, vec3(0.0, -0.22, -1.16), vec3(0.0, -0.28, -2.58), 0.58, 0.20);
    float rostrum = relicSmin(relicSmin(rostrumTop, maxilla, 0.22), jawKeel, 0.24);

    // Soaring cranial horns: intact port sickle, storm-sheared starboard crest.
    float hornL = relicArcXY(q, vec2(-1.06, 2.24), 1.30, 3.10, 1.26,
                             0.02, 0.20, 0.10, 0.045, 0.31, 0.03);
    float hornLRoot = relicCap(q, vec3(-1.36, 1.22, 0.18), vec3(-2.14, 1.66, 0.38), 0.42, 0.27);
    hornL = relicSmin(hornL, hornLRoot, 0.16);

    float hornR = relicArcXY(q, vec2(1.06, 2.24), 1.28, -0.14, 1.04,
                             0.20, 0.26, 0.08, 0.33, 0.17, 0.03);
    float hornRRoot = relicCap(q, vec3(1.36, 1.22, 0.18), vec3(2.12, 1.64, 0.36), 0.42, 0.27);
    hornR = relicSmin(hornR, hornRRoot, 0.16);
    float shearPlane = dot(q - vec3(2.02, 2.58, 0.26), vec3(-0.48, 0.83, 0.28));
    hornR = relicSmax(hornR, shearPlane, 0.04);

    float horns = min(hornL, hornR);

    float body = relicSmin(cranium, rostrum, 0.28);
    body = relicSmin(body, atlas, 0.26);
    body = relicSmin(body, arches, 0.20);

    // Vaulted foramen magnum, deepened hollow sanctum, pierced orbits and fenestrae.
    float portal = relicCap(vec3(q.x, (q.y - 0.76) * 0.85, q.z),
                            vec3(0.0, 0.0, 2.75), vec3(0.0, 0.06, -0.25), 0.86, 0.68);
    portal = relicSmax(portal, -(q.y + 0.02), 0.10);
    float sanctum = relicEllipsoid(q - vec3(0.0, 0.92, 0.08), vec3(1.18, 0.86, 1.16));
    sanctum = relicSmax(sanctum, -(q.y + 0.04), 0.12);
    float hollow = relicSmin(portal, sanctum, 0.16);

    float orbit = relicCap(vec3(ax, q.y, (q.z + 0.96) * 0.84),
                           vec3(0.42, 0.86, 0.0), vec3(2.25, 0.90, -0.08), 0.48, 0.58);
    float temporal = relicCap(qSym, vec3(0.48, 0.94, 0.16), vec3(2.25, 0.98, 0.06), 0.38, 0.46);
    float neckCleft = relicCap(qSym, vec3(0.96, 1.06, 1.44), vec3(1.94, 1.28, 1.50), 0.22, 0.28);
    float naris = relicCap(qSym, vec3(0.26, 0.68, -2.06), vec3(0.78, 0.76, -2.50), 0.15, 0.21);
    float jawCleft = relicCap(qSym, vec3(0.34, 0.04, -1.78), vec3(1.20, 0.06, -2.64), 0.18, 0.24);

    body = relicSmax(body, -hollow, 0.12);
    body = relicSmax(body, -orbit, 0.10);
    body = relicSmax(body, -temporal, 0.10);
    body = relicSmax(body, -neckCleft, 0.08);
    body = relicSmax(body, -naris, 0.06);
    body = relicSmax(body, -jawCleft, 0.08);

    float d = relicSmin(body, horns, 0.22);

    // Bounded cranial sutures, occipital & atlas fluting, horn grooves, and alveoli.
    float vaultMask = smoothstep(0.55, 1.35, q.y)
                    * smoothstep(-2.20, -0.80, q.z)
                    * (1.0 - smoothstep(0.60, 1.60, q.z));
    float flute = 0.018 * sin(q.x * 6.2) * cos(q.z * 3.6) * vaultMask;
    float sCoronal = 0.016 * (1.0 - smoothstep(0.0, 0.055, abs(q.z + 0.34 + 0.08 * sin(q.x * 5.1)))) * vaultMask;
    float sLambdoid = 0.016 * (1.0 - smoothstep(0.0, 0.055, abs(q.z - 0.76 - 0.07 * cos(q.x * 4.3)))) * vaultMask;
    float atlasMask = smoothstep(1.20, 1.62, q.z)
                    * (1.0 - smoothstep(2.22, 2.55, q.z))
                    * smoothstep(-0.30, 0.25, q.y);
    float atlasFlute = (0.022 * sin(q.x * 7.8 + q.y * 5.4) + 0.015 * cos(q.z * 11.0)) * atlasMask;
    float hornMask = smoothstep(1.45, 2.15, q.y) * smoothstep(1.10, 1.75, ax);
    float striation = 0.014 * sin(q.y * 12.0 + q.z * 7.5) * hornMask;
    float rimMask = (1.0 - smoothstep(-1.75, -1.25, q.z))
                  * smoothstep(-0.15, 0.12, q.y)
                  * (1.0 - smoothstep(0.22, 0.48, q.y));
    float alveoli = 0.016 * sin(q.z * 13.5) * rimMask;

    return d + flute + sCoronal + sLambdoid + atlasFlute + striation + alveoli;
}

vec3 relicNormal(vec3 p, float d) {
    float h = 0.0038 + d * 0.00065;
    vec2 k = vec2(1.0, -1.0);
    vec3 g = k.xyy * relicField(p + k.xyy * h)
           + k.yyx * relicField(p + k.yyx * h)
           + k.yxy * relicField(p + k.yxy * h)
           + k.xxx * relicField(p + k.xxx * h);
    return g / max(0.00001, length(g));
}

float relicShadow(vec3 p, vec3 lightDir) {
    float sh = 1.0;
    float t = 0.08;
    for (int i = 0; i < 14; i++) {
        float sd = relicField(p + lightDir * t);
        sh = min(sh, sat(4.8 * sd / t));
        if (sh < 0.02 || t > 4.4) { break; }
        t += max(0.055, sd * 0.68);
    }
    return sh;
}

vec3 relicHit(vec3 eye, vec3 ray, float limit) {
    vec3 lo = vec3(-4.55, -2.30, -7.05);
    vec3 hi = vec3(2.85, 3.65, -1.00);
    vec3 safeRay = vec3(
        abs(ray.x) > 0.0000001 ? ray.x : 0.0000001,
        abs(ray.y) > 0.0000001 ? ray.y : 0.0000001,
        abs(ray.z) > 0.0000001 ? ray.z : 0.0000001
    );
    vec3 inv = vec3(1.0) / safeRay;
    vec3 t0 = (lo - eye) * inv;
    vec3 t1 = (hi - eye) * inv;
    vec3 entry = min(t0, t1);
    vec3 exitT = max(t0, t1);
    float tStart = max(0.02, max(entry.x, max(entry.y, entry.z)));
    float tEnd = min(limit, min(exitT.x, min(exitT.y, exitT.z)));
    if (tStart >= tEnd) { return vec3(180.0, 0.0, 0.0); }

    float d = tStart;
    float signDistance = 1.0;
    if (tStart<0.021 && relicField(eye)<0.0) { signDistance = -1.0; }
    float prev = d;
    for (int i = 0; i < 72; i++) {
        if (d > tEnd) { break; }
        float dist = signDistance*relicField(eye + ray * d);
        if (dist < 0.002 + 0.0005 * d) {
            if (dist < 0.0) {
                float a = prev;
                float b = d;
                for (int j = 0; j < 6; j++) {
                    float m = 0.5 * (a + b);
                    if (signDistance*relicField(eye + ray * m) > 0.0) { a = m; } else { b = m; }
                }
                d = b;
            }
            vec3 hp = relicLocal(eye + ray * d);
            float part = smoothstep(1.35, 2.05, hp.y) * smoothstep(1.10, 1.65, abs(hp.x));
            return vec3(d, part, 0.0);
        }
        prev = d;
        d += max(0.005 + 0.0012 * d, dist * 0.65);
    }
    return vec3(180.0, 0.0, 0.0);
}

vec3 relicLight(vec3 p, vec3 ray, vec3 hit, float lit) {
    vec3 n = relicNormal(p, hit.x);
    vec3 q = relicLocal(p);
    float ax = abs(q.x);

    // Align trabecular fiber tangent along the spine or upward along the horns.
    vec3 spineAxis = vec3(spine(p.z + 0.1) - spine(p.z - 0.1), 0.0, 0.2);
    float sideSign = q.x < 0.0 ? -1.0 : 1.0;
    vec3 hornAxis = vec3(-0.34 * sideSign, 0.92, -0.16);
    vec3 flow = mix(spineAxis / max(0.00001, length(spineAxis)), hornAxis, hit.y);
    vec3 tangent = flow - n * dot(n, flow);
    if (dot(tangent, tangent) < 0.0001) { tangent = cross(n, vec3(0.0, 1.0, 0.0)); }
    if (dot(tangent, tangent) < 0.0001) { tangent = vec3(1.0, 0.0, 0.0); }

    // Continuous 3D surface UV matching Cloud Ossuary's mineral strata scale.
    vec2 sideUV = vec2(q.z + 0.36 * q.y, q.x + 0.52 * q.y) * 0.58;
    vec2 frontUV = vec2(q.x * 0.66, q.y * 0.70 + q.z * 0.28);
    vec2 uv = mix(sideUV, frontUV, n.z * n.z * 0.55);
    uv += vec2(0.039, -0.031) * mineral(uv).x;

    // Porous cancellous roots, arch haunches, and fractured horn tip vs polished ivory crown.
    float lowRoot = 1.0 - smoothstep(-0.20, 1.15, q.y);
    float atlasWear = smoothstep(1.25, 1.75, q.z) * (1.0 - smoothstep(1.30, 2.02, q.y));
    float hornBase = smoothstep(0.95, 1.46, q.y) * (1.0 - smoothstep(1.70, 2.34, q.y))
                   * smoothstep(1.12, 1.68, ax);
    float fracture = smoothstep(1.55, 2.02, q.x) * smoothstep(2.12, 2.52, q.y);
    float sutureLine = 1.0 - smoothstep(0.0, 0.065,
        min(abs(q.z + 0.34 + 0.08 * sin(q.x * 5.1)), abs(q.z - 0.76 - 0.07 * cos(q.x * 4.3))));
    float crownPolish = smoothstep(1.65, 2.65, q.y) * (1.0 - fracture);
    float weathering = 0.26 + 0.52 * lowRoot + 0.28 * atlasWear + 0.42 * hornBase + 0.66 * fracture
                     + 0.22 * sutureLine * smoothstep(0.65, 1.35, q.y)
                     - 0.16 * crownPolish
                     + 0.24 * smoothstep(0.42, 0.74, mineral(uv * 1.10).x);
    weathering = clamp(weathering, 0.10, 0.96);

    // Local ambient occlusion for deep foramen, orbits, and fenestrae.
    float ao = 1.0;
    ao -= max(0.0, (0.14 - relicField(p + n * 0.14)) / 0.14) * 0.24;
    ao -= max(0.0, (0.36 - relicField(p + n * 0.36)) / 0.36) * 0.26;
    ao -= max(0.0, (0.76 - relicField(p + n * 0.76)) / 0.76) * 0.22;
    ao = clamp(ao, 0.30, 1.0);

    float sunVis = lit;
    sunVis *= relicShadow(p, sun());

    vec3 bone = cancellous(p, n, ray, uv, tangent, weathering, hit.x, sunVis);
    float patina = mineral(uv * 0.43).x;
    float cloudLift = (0.04 + 0.13 * sat(-n.y)) * (0.45 + 0.55 * ao) * (0.72 + 0.38 * veil);
    vec3 warmBounce = vec3(1.0, 0.62, 0.35) * (0.45 + 0.55 * patina) * cloudLift;
    return bone * (0.36 + 0.64 * ao) + warmBounce;
}

vec4 background(vec2 uv) {
    ivec2 dim = ivec2(textureSize(bankTex,0));
    vec2 q = clamp(vec2(dim)*uv-vec2(0.5),vec2(0.0),vec2(dim)-vec2(1.001));
    vec2 f = fract(q);
    ivec2 i = ivec2(q);
    return mix(mix(texelFetch(bankTex,i,0),texelFetch(bankTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(bankTex,i+ivec2(0,1),0),texelFetch(bankTex,i+ivec2(1,1),0),f.x),f.y);
}

vec4 surfaceLight(vec3 eye, vec3 ray, vec3 hit, vec3 relic, float cap, float depth, bool underside, vec3 bg, float cloudDepth, float glare) {
    vec3 p = eye+ray*depth;
    if (depth>=179.0 || p.y< -4.5) { return vec4(bg,cloudDepth); }
    vec3 color = vec3(0.0);
    float lit = transmission(p);
    if (depth<cap) {
        color = ground(p,ray,depth,lit);
        if (underside) {
            float side = smoothstep(-0.14,0.0,baseField(p));
            if (side>0.0) { color = mix(color,keelLight(p,ray,depth,lit),side); }
        }
    } else if (relic.x<hit.x) {
        color = relicLight(p,ray,relic,lit);
    } else {
        color = objectLight(p,ray,hit,lit);
    }
    float air = 1.0-exp(-0.013*depth*(0.48+veil));
    float edge = max(smoothstep(23.0,32.0,depth),1.0-smoothstep(-4.21,-1.01,p.y));
    vec3 mist = vec3(0.621,0.479,0.411)*(0.471+0.611*exp(-4.17*glare));
    color = mix(color,mist,air);
    return vec4(mix(color,bg,edge),depth);
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec4 cloud = background(uv);
    // Hold the sun disc on the authored optical axis during turns.
    float phase = 6.28318530718*fract(time);
    vec2 yz = turn(vec2(0.0,0.749),0.211+0.021*sin(phase));
    vec2 xz = turn(vec2(0.0,yz.y),-(0.029*cos(0.417*(6.3*approach+2.47))+0.417));
    vec3 front = normalize(vec3(xz.x,yz.x,xz.y));
    float glare = 0.679*length(ray/max(dot(ray,front),0.00001)-sun()/max(dot(sun(),front),0.13));
    vec3 bg = cloud.rgb+vec3(2.37,1.88,1.61)*(1.0-smoothstep(0.016,0.021,glare));
    vec3 hit = trace(eye,ray,180.0);
    vec3 relic = relicHit(eye,ray,hit.x);
    float cap = min(hit.x,relic.x);
    float reveal = 0.0;
    if (rigChanged()) {
        float bend = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        reveal = smoothstep(0.0,0.69,max(length(eye-authoredEye()),max(bend,abs(rigFov()-1.0))));
    }
    float landT = 180.0;
    if (reveal<1.0) {
        landT = terrain(eye,ray,cap);
        vec3 ledge = eye+ray*landT;
        if (ledge.y<crest(ledge.z)-0.327*scaleAt(ledge.z) || ledge.z>23.87) { landT = 180.0; }
    }
    float extended = 180.0;
    if (reveal>0.0) { extended = ledgeTrace(eye,ray,cap); }
    // Preserve the authored height field along its camera path. Blend
    // to the closed underside with the actual depth of each hit.
    if (reveal>=1.0) {
        return surfaceLight(eye,ray,hit,relic,cap,min(extended,cap),true,bg,cloud.w,glare);
    }
    vec4 original = surfaceLight(eye,ray,hit,relic,cap,min(landT,cap),false,bg,cloud.w,glare);
    if (reveal<=0.0 || (extended>=cap && landT>=cap)) { return original; }
    vec4 closed = surfaceLight(eye,ray,hit,relic,cap,min(extended,cap),true,bg,cloud.w,glare);
    return mix(original,closed,reveal);
}

void main() { fragColor = draw(v_texCoord); }
