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
uniform float weathering;
uniform float rain;
uniform float focus;
uniform float lamps;
uniform highp sampler2D alloyTex;
uniform highp sampler2D poseTex;
uniform highp sampler2D boundsTex;
uniform highp sampler2D rigTex;
uniform highp sampler2D binsTex;
in vec2 v_texCoord;
out vec4 fragColor;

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

float cycle() { return fract(time)*6.28318530718; }
float bell(float x) { return exp(-x*x); }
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
    float t = cycle();
    return vec3(0.351+0.537*(travel-0.5),0.871+0.319*(altitude-0.5)+0.027*sin(4.0*t),2.117*(approach-0.5)+0.231*sin(2.0*t));
}
vec3 camera() {
    vec3 origin = authoredEye();
    if (!rigChanged()) { return origin; }
    vec3 pos = rigOrigin(origin,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),12.0);
    // Follow the graving dock when low. The side tracks rise past the
    // hull and the crane rail to carry the camera over the quay.
    float clearance = max(0.0,0.46-pos.y);
    pos.y += clearance*clearance/(clearance+0.23);
    float basin = smoothstep(-18.0,-8.0,pos.z)*(1.0-smoothstep(62.0,83.0,pos.z));
    float port = smoothstep(1.18,5.7,-pos.x);
    float hull = smoothstep(1.03,4.5,pos.x)*(1.0-smoothstep(12.0,21.0,pos.x));
    float quay = smoothstep(10.0,16.5,pos.x);
    float lift = max(11.63*port,max(14.77*hull,9.27*quay));
    lift *= 1.0-smoothstep(28.0,61.0,abs(pos.x));
    float height = basin*lift;
    float climb = max(0.0,height+0.9-pos.y);
    pos.y += smoothstep(0.0,1.21,height)*climb*climb/(0.81+climb);
    // A rising lateral track skims the curved plating before clearing
    // the hatch coamings. Keep the eye outside the metal on the way up.
    float side = 0.657+0.041*(pos.y-7.919)*(pos.y-7.919)+0.00141*(pos.z-22.51)*(pos.z-22.51);
    float approachEdge = smoothstep(-10.7,-4.0,pos.z)*(1.0-smoothstep(61.0,67.0,pos.z));
    float rail = smoothstep(0.03,0.71,hull)*(1.0-smoothstep(12.97,14.53,pos.y));
    float drift = max(0.0,pos.x-side+0.211);
    pos.x -= rail*approachEdge*drift*drift/(0.087+drift);
    return pos;
}
vec3 viewRay(vec2 uv) {
    float t = cycle();
    float portrait = 1.0-smoothstep(0.67,1.511,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.29);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y,0.979-0.213*portrait),-0.173+0.013*cos(t));
    vec2 xz = turn(vec2(film.x,yz.y),0.051+0.027*sin(t+0.13));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,max(0.001,xz.y))); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
// The inboard ends of the shores and the shell use this same quadratic section.
float skin(float y, float z) { return 0.657+0.041*sq(y-7.919)+0.00141*sq(z-22.51); }
float spacing(float i) { return 7.117+4.611*i; }
vec3 lamp(float i) { return vec3(-3.611,4.731,spacing(i*2.0)+0.411); }
vec3 sodium() { return vec3(1.0,0.363,0.101)*(0.137+1.61*lamps); }


// Use a continuous footprint for broad stains, painted plates,
// and the moving boundary between rough concrete and standing water.
vec4 wash(vec2 p) {
    vec2 q = abs(fract(p/8.0)*2.0-vec2(1.0))*894.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    vec4 a = mix(texelFetch(alloyTex,i,0),texelFetch(alloyTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(alloyTex,i+ivec2(0,1),0),texelFetch(alloyTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}

// Evaluate the storm on an oblique deck above the dock. Sample
// the lit edges toward the break in the overcast at the far gate.
float cloudColumn(vec2 p) {
    vec4 a = wash(p);
    vec4 b = wash(p*2.311+vec2(0.17*a.x));
    return 0.591*a.x+0.213*b.x+0.153*wash(p*6.731).x+0.043*b.z;
}
vec2 stormProfile(vec2 sky) {
    float cloud = cloudColumn(sky*3.97+vec2(1.381,0.717));
    float edge = cloudColumn(sky*3.97+vec2(1.361,0.683));
    return vec2(cloud,edge);
}

// The deck at the far gate meets a stereographic dome before its
// projection reaches grazing incidence. Blend the sampled densities
// so neither the horizon nor the zenith has a longitude seam.
vec3 storm(vec3 ray) {
    float t = cycle();
    vec2 wind = vec2(0.133*cos(t),0.113*sin(t));
    float dome = 1.0-smoothstep(0.23,0.51,ray.z);
    if (dome>0.0) {
        // A panoramic lens can already see the overlap in the source shot.
        float change = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+abs(rigFov()-1.0);
        dome *= smoothstep(0.0,0.131,change);
    }
    vec2 uv = ray.xy/max(0.011,ray.z);
    vec2 profile = vec2(0.0);
    if (dome<1.0) {
        vec2 sky = vec2(uv.x,uv.y*1.63)/(0.73+abs(uv.y))+wind;
        profile = stormProfile(sky);
    }
    if (dome>0.0) {
        vec2 cap = turn(vec2(ray.x,-ray.z),0.631)*(1.61/(0.91+abs(ray.y)));
        vec2 shear = wash(1.17*cap+wind+vec2(0.47,1.93)).xy-vec2(0.5);
        vec2 overcast = stormProfile(cap+wind+0.17*shear);
        profile = mix(profile,overcast,dome);
        uv.y = ray.y/mix(max(0.011,ray.z),0.83,dome);
    }
    float cloud = profile.x;
    float edge = profile.y;
    float castLight = sat(0.51+2.531*(cloud-edge));
    float lid = smoothstep(0.213,0.731,cloud);
    float amber = exp(-7.331*abs(uv.y));
    vec3 clearSky = mix(vec3(0.089,0.171,0.393),vec3(0.879,0.397,0.219),amber);
    vec3 cloudLight = vec3(0.021,0.061,0.157)*(1.67-1.33*lid)*castLight+vec3(0.311,0.099,0.051)*amber;
    vec3 c = mix(clearSky,cloudLight,lid*smoothstep(-0.003,0.097,uv.y));
    c += vec3(0.103,0.259,0.631)*castLight*(1.0-lid)*smoothstep(0.051,0.417,uv.y);
    float veil = smoothstep(0.013,0.127,uv.y);
    c *= 1.0-0.34*(1.0-veil);
    c += vec3(0.217,0.071,0.019)*exp(-27.1*abs(uv.y-0.031))*edge;
    return c+vec3(0.971,0.269,0.071)*bell(length((uv-vec2(0.019,0.027))*vec2(12.7,34.11)))*(1.0-dome);
}

vec3 haze(vec3 c, vec3 ray, float d) {
    vec3 dusk = mix(vec3(0.111,0.179,0.317),vec3(0.277,0.226,0.277),pow(sat(ray.z),13.11));
    return mix(c,dusk,1.0-exp(-0.0141*max(0.0,d-6.31)*(0.37+0.71*rain)));
}

vec3 lightAt(vec3 p, vec3 n, vec3 ray, vec3 base, float gloss, float tight) {
    float k = clamp(floor((p.z-7.528)/9.222+0.5),0.0,6.0);
    vec3 r = reflect(ray,n);
    vec3 diffuse = base*vec3(0.149,0.227,0.389)*(0.447+0.61*sat(n.y+0.27));
    float fresnel = 0.119+0.881*pow(1.0-sat(-dot(ray,n)),5.0);
    vec3 ambient = vec3(0.261,0.331,0.617)*smoothstep(0.311,0.817,r.y)+vec3(0.479,0.239,0.107)*pow(sat(r.z),28.31);
    vec3 c = diffuse+ambient*gloss*fresnel;
    for (int j = -1; j<=1; j++) {
        float id = k+float(j);
        if (id<0.0 || id>6.0) { continue; }
        vec3 delta = lamp(id)-p;
        float dist = dot(delta,delta);
        vec3 l = delta*inversesqrt(max(0.00001,dist));
        float light = sat(dot(l,n));
        float spec = pow(sat(dot(r,l)),tight);
        float strength = 12.91*(1.0-smoothstep(8.171,13.71,abs(delta.z)))/(0.571+dist);
        c += sodium()*strength*(base*(0.153+light)+vec3(gloss*spec*(0.391+3.71*fresnel)));
    }
    return c;
}

// Solve the convex hull section directly, then shade the rivet rows and lap joints.
// Intersect a convex quadratic with the part of the ray still in the
// hull. Use the product of the roots for the near-parallel solution.
vec2 plateInterval(vec2 span, vec3 coeff) {
    float a = coeff.x;
    float b = coeff.y;
    float c = coeff.z;
    if (a<0.0000000001) {
        if (b>0.0) { return vec2(span.x,min(span.y,-c/b)); }
        if (b<0.0) { return vec2(max(span.x,-c/b),span.y); }
        if (c<=0.0) { return span; }
        return vec2(1.0e6,-1.0e6);
    }
    float det = b*b-4.0*a*c;
    if (det<=0.0) { return vec2(1.0e6,-1.0e6); }
    float q = 0.5*(-b+sqrt(det));
    if (b>0.0) { q = -0.5*(b+sqrt(det)); }
    float x = q/a;
    float y = c/q;
    return vec2(max(span.x,min(x,y)),min(span.y,max(x,y)));
}

float hullCrossing(vec2 span, float limit) {
    if (span.x>span.y || span.y<=0.00001) { return limit; }
    if (span.x>0.00001) { return min(limit,span.x); }
    return min(limit,span.y);
}

float bowRun(vec2 yz) {
    return -yz.y-2.61-0.115*(yz.x-7.919);
}

// Close the original port section around the keel. A second quadratic
// bends both sides into a raked stem forward of the first cradle.
float shipSection(vec3 eye, vec3 ray, vec3 inv, float limit) {
    vec2 endA = (vec2(0.619,-10.0)-eye.yz)*inv.yz;
    vec2 endB = (vec2(12.51,65.31)-eye.yz)*inv.yz;
    vec2 nearT = min(endA,endB);
    vec2 farT = max(endA,endB);
    vec2 span = vec2(max(nearT.x,nearT.y),min(farT.x,farT.y));
    if (span.x>span.y || span.x>=limit || span.y<=0.0) { return limit; }
    vec2 w = vec2(0.041,0.00141);
    vec2 o = eye.yz-vec2(7.919,22.51);
    float run = bowRun(eye.yz);
    float slope = -ray.z-0.115*ray.y;
    vec3 prow = 0.085*vec3(slope*slope,2.0*slope*run,run*run);
    vec3 profile = vec3(dot(w*ray.yz,ray.yz),2.0*dot(w*ray.yz,o),dot(w*o,o)+0.657);
    for (int i = 0; i<2; i++) {
        vec3 side = profile-vec3(0.0,ray.x,eye.x);
        if (i==1) { side = profile+vec3(0.0,ray.x,eye.x-12.9); }
        span = plateInterval(span,side);
        if (span.x>span.y || span.x>=limit || span.y<=0.0) { return limit; }
        vec2 nose = vec2(run)+slope*span;
        if (max(nose.x,nose.y)>0.0) {
            vec2 bent = plateInterval(span,side+prow);
            if (nose.x>0.0) { span.x = bent.x; }
            if (nose.y>0.0) { span.y = bent.y; }
        }
    }
    return hullCrossing(span,limit);
}

float hatchBeam(float z) {
    return 2.691-0.00111*sq(z-22.51);
}

float deckHatches(vec3 eye, vec3 inv, float limit) {
    vec2 band = (vec2(12.51,12.91)-vec2(eye.y))*inv.y;
    if (min(band.x,band.y)>=limit || max(band.x,band.y)<=0.0) { return limit; }
    float best = limit;
    for (int i = 0; i<7; i++) {
        float z = 2.506+9.222*float(i);
        vec3 center = vec3(6.45,12.71,z);
        vec3 size = vec3(hatchBeam(z),0.2,3.591);
        vec3 a = (center-size-eye)*inv;
        vec3 b = (center+size-eye)*inv;
        vec3 entry = min(a,b);
        vec3 exitT = max(a,b);
        vec2 span = vec2(max(entry.x,max(entry.y,entry.z)),min(exitT.x,min(exitT.y,exitT.z)));
        best = hullCrossing(span,best);
    }
    return best;
}

float shell(vec3 eye, vec3 ray, float limit) {
    if (rigChanged()) {
        vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(1e-8));
        float side = shipSection(eye,ray,inv,limit);
        return deckHatches(eye,inv,side);
    }
    vec2 w = vec2(0.041,0.00141);
    vec2 o = eye.yz-vec2(7.919,22.51);
    float a = dot(w*ray.yz,ray.yz);
    float b = 2.0*dot(w*ray.yz,o)-ray.x;
    float c = dot(w*o,o)+0.657-eye.x;
    float det = b*b-4.0*a*c;
    if (b>=0.0 || det<=0.0) { return limit; }
    float d = (2.0*c)/(-b+sqrt(det));
    vec3 p = eye+ray*d;
    if (p.y<0.619 || p.y>12.51 || p.z>65.31 || d<=0.0) { return limit; }
    return min(d,limit);
}

vec3 plating(vec3 p, vec3 ray) {
    vec3 n = normalize(vec3(-1.0,0.082*(p.y-7.919),0.00282*(p.z-22.51)));
    vec2 uv = vec2(p.z,p.y);
    float interior = 0.0;
    float lower = 0.0;
    float deck = 0.0;
    float cover = 0.0;
    float border = 0.0;
    if (rigChanged()) {
        float side = 2.0*step(6.45,p.x)-1.0;
        float stem = max(0.0,bowRun(p.yz));
        n = normalize(vec3(side,0.082*(p.y-7.919)-0.01955*stem,0.00282*(p.z-22.51)-0.17*stem));
        uv.x -= 0.0041*stem*stem*stem;
        if (p.y>12.5101) {
            deck = 1.0;
            cover = 1.0;
            float z = 2.506+9.222*floor((p.z-2.506)/9.222+0.5);
            vec2 q = p.xz-vec2(6.45,z);
            vec2 rim = vec2(hatchBeam(z),3.591)-abs(q);
            border = min(rim.x,rim.y);
            n = vec3(0.0,1.0,0.0);
            uv = p.zx;
            if (border<12.91-p.y) {
                if (rim.x<rim.y) {
                    n = vec3(side,0.0,0.0);
                    uv = p.zy;
                } else {
                    n = vec3(0.0,0.0,sign(q.y));
                    uv = p.xy;
                }
            }
        } else if (abs(p.y-12.51)<0.0001) {
            deck = 1.0;
            n = vec3(0.0,1.0,0.0);
            uv = p.zx;
            border = 6.45-abs(p.x-6.45)-skin(12.51,p.z)-0.085*stem*stem;
        } else if (abs(p.y-0.619)<0.0001) {
            lower = 1.0;
            n = vec3(0.0,-1.0,0.0);
            uv = p.zx;
        } else if (abs(p.z-65.31)<0.0001) {
            n = vec3(0.0,0.0,1.0);
            uv = vec2(65.31+p.x-skin(p.y,65.31),p.y);
        }
        if (dot(ray,n)>0.0) {
            interior = 1.0;
            n = -n;
        }
    }
    vec3 tangent = vec3(0.0,0.0,1.0);
    if (abs(n.y)<0.999) { tangent = normalize(cross(vec3(0.0,1.0,0.0),n)); }
    vec3 up = cross(n,tangent);
    vec2 plates = uv*vec2(0.369,1.131);
    plates.x += floor(plates.y)*0.411;
    vec2 edge = fract(plates)-vec2(0.5);
    vec2 wall = (vec2(0.5)-abs(edge))/vec2(0.369,1.131);
    float joint = min(wall.x,wall.y);
    vec2 bolt = vec2(fract(uv.x*9.1)-0.5,(wall.y-0.057)*9.1);
    if (wall.x<wall.y) { bolt = vec2((wall.x-0.051)*9.1,fract(uv.y*9.1)-0.5); }
    float head = 1.0-smoothstep(0.139,0.229,length(bolt));
    vec4 s = wash(uv*1.71);
    vec4 m = wash(uv*0.531);
    float red = 1.0 - smoothstep(2.617, 2.671, p.y + 0.065 * m.z - 0.42 * m.w);
    vec3 paint = mix(vec3(0.013, 0.093, 0.293), vec3(0.557, 0.046, 0.013), red);
    paint *= (0.70 + 0.44 * hashCell(ivec2(floor(plates)))) * (0.36 + 0.72 * m.y + 0.46 * s.z);
    vec2 streak = vec2(uv.x * 17.11, uv.y * 0.731 + 8.0 * fract(time));
    vec4 rivulet = wash(streak);
    float bead = smoothstep(0.71, 0.839, rivulet.x) * smoothstep(0.417, 0.591, s.y) * rain;
    vec4 stains = wash(vec2(uv.x * 3.671, uv.y * 0.171));
    // Runoff bleeds from fastener rows onto the paint below.
    float flake = smoothstep(0.52, 0.78, stains.y + 0.25 * m.w) * (0.45 + 0.75 * weathering);
    float jointRust = (1.0 - smoothstep(0.010, 0.115, joint)) * (0.27 + 0.38 * weathering);
    float decay = sat(m.w * (0.173 + 0.617 * s.y) + 0.19 * s.w + 0.29 * flake + jointRust);
    vec3 rustCol = mix(vec3(0.145, 0.048, 0.024), vec3(0.365, 0.115, 0.032), smoothstep(0.28, 0.78, s.z * 0.6 + m.y * 0.4));
    vec3 steel = mix(paint, rustCol, decay);
    steel *= 0.18 + 0.82 * smoothstep(0.001, 0.020, joint);
    steel = mix(steel, vec3(0.165, 0.095, 0.058), head);
    steel *= 1.0 - 0.58 * bead;
    steel *= 0.74 + 0.48 * stains.y;
    steel += vec3(0.016, 0.038, 0.118) * (1.0 - red) * (1.0 - decay);
    float pit = smoothstep(0.419,0.713,0.69*s.z+0.31*stains.y);
    float lap = smoothstep(0.003,0.039,wall.y)*(1.0-smoothstep(0.039,0.079,wall.y));
    float seam = bell((joint-0.021)*179.0);
    vec2 relief = vec2(0.079*(s.y-0.5)+bead*0.069+0.139*(m.y-0.5),0.081*(s.x-0.5)+lap*0.047)+head*bolt*3.91;
    if (wall.x<wall.y) { relief.x += 0.41*seam*sign(edge.x); }
    else { relief.y += 0.53*seam*sign(edge.y); }
    relief += vec2(pit-0.5,m.z-0.5)*(0.017+0.077*decay);
    float retain = 1.0/(1.0+0.179*max(0.0,length(p-camera())-4.91));
    vec3 normal = normalize(n+(tangent*relief.x+up*relief.y)*retain);
    float shiny = 0.431+0.817*rain-0.39*decay;
    if (interior>0.0) {
        // The back of the steelwork is dry. Straps follow the frames
        // and the overhead work lights pool between the bulkheads.
        float rib = abs(fract((p.z-7.117)/4.611+0.5)-0.5)*4.611;
        float beam = 1.0-smoothstep(0.091,0.119,rib);
        float lip = bell((rib-0.103)*133.0);
        float span = abs(p.x-6.45);
        float high = bell((p.y-12.51)*1.31);
        float pool = bell((rib-1.17)*1.03);
        float panel = (1.0-smoothstep(0.097,0.147,abs(rib-1.17)))*(1.0-smoothstep(0.63,0.68,span))*deck;
        vec3 primer = mix(vec3(0.081,0.133,0.177),rustCol,decay);
        primer *= (0.33+0.71*m.x+0.39*s.y)*(0.241+0.759*smoothstep(0.001,0.016,joint));
        primer *= 1.0-0.63*beam;
        primer += vec3(0.13,0.17,0.21)*(lip+head*0.7);
        vec3 ambient = vec3(0.131,0.247,0.431)*(0.69+0.57*sat(normal.y+0.31));
        vec3 work = sodium()*(0.24+0.71*pool)*(0.41+high+0.31*sat(normal.y));
        return primer*(ambient+work)+sodium()*(panel*2.31+high*pool*bell(span*0.67)*0.21);
    }
    if (deck>0.0) {
        // Non-skid coamings, a folded lip and scuffed safety lines.
        float lineWidth = mix(0.297,0.113,cover);
        float paintLine = 1.0-smoothstep(0.027,0.041,abs(border-lineWidth));
        float ridge = bell((border-0.043)*47.0);
        float split = cover*(1.0-smoothstep(0.021,0.039,abs(p.x-6.45)));
        float tread = cover*bell((fract(uv.x*3.11)-0.5)*9.73);
        vec3 zinc = vec3(0.133,0.201,0.279)*(0.61+0.49*m.y+0.23*s.x);
        zinc = mix(zinc,steel,0.471+0.29*decay);
        zinc = mix(zinc,vec3(0.811,0.511,0.181),paintLine*sat(1.0-0.91*decay));
        zinc *= (1.0-0.81*split)*(1.0-0.27*tread)*(0.29+0.71*smoothstep(0.001,0.029,joint));
        zinc += vec3(0.079,0.137,0.229)*(ridge+0.63*head);
        vec3 sheen = lightAt(p,normal,ray,zinc,shiny,117.0);
        return sheen+zinc*(0.27+0.41*sat(normal.y))+vec3(0.17,0.279,0.371)*(head+0.31*bead)*retain;
    }
    if (lower>0.0) {
        float girder = bell((fract((p.x-6.45)*0.73+0.5)-0.5)*8.73);
        vec3 bounce = vec3(0.091,0.117,0.183)+sodium()*0.19*bell((fract((p.z-7.528)/9.222+0.5)-0.5)*4.71);
        return (steel+vec3(0.021,0.031,0.047))*bounce*(0.71-0.49*girder)+vec3(0.047,0.081,0.139)*head*retain;
    }
    vec3 light = lightAt(p,normal,ray,steel,shiny,89.0);
    // Rain deposits iron along the lower edge. Scoring runs in
    // the direction of gravity and exposes cool bare metal.
    float score = smoothstep(0.547,0.831,0.719*stains.y+0.417*s.z);
    float line = bell((wall.y-0.031)*87.61);
    float stripe = bell((fract((p.z-7.117)/4.611+0.5)-0.5)*19.1);
    float stiffener = stripe*(1.0-smoothstep(1.11,3.39,p.y));
    light *= 1.0-0.71*stiffener;
    light += vec3(0.093,0.159,0.293)*(0.471+0.611*score)*line*retain;
    vec3 r = reflect(ray,normal);
    vec3 reflection = vec3(0.119,0.197,0.321)*smoothstep(-0.119,0.511,r.y);
    float lampZ = p.z+(-3.611-p.x)*r.z/min(-0.01,r.x);
    float glint = bell((fract((lampZ-7.528)/9.222+0.5)-0.5)*15.91);
    glint *= smoothstep(-1.711,7.528,lampZ)*(1.0-smoothstep(62.86,72.082,lampZ));
    float footprint = length(p-camera())/max(320.0,resolution.y);
    float rough = sat(0.041+0.097*m.w+1.311*footprint);
    glint = mix(glint,0.1,smoothstep(0.043,0.211,rough));
    reflection += sodium()*1.611*glint*bell((r.y-0.061)*4.671);
    float occlusion = smoothstep(0.41,2.113,p.y);
    float scab = smoothstep(0.61,0.84,0.79*s.z+0.377*stains.w);
    light += mix(vec3(0.009,0.047,0.157),vec3(0.159,0.014,0.003),red)*(1.0-0.811*decay)*(0.39+0.891*m.x);
    light += vec3(0.237,0.113,0.043)*decay*scab*retain;
    light *= 0.641+0.231*pit+0.17*stains.z;
    light += vec3(0.671,0.817,1.169)*bead*retain*sat(stains.z)*smoothstep(0.611,0.841,stains.y);
    light += vec3(0.317,0.49,0.771)*head*sat(bolt.y*7.117)*retain;
    float cradle = abs(fract((p.z-7.117)/4.611+0.5)-0.5);
    light *= 1.0-0.69*bell((p.y-4.897)*1.371)*bell(cradle*11.311);
    return (light+reflection*shiny*pow(1.0-sat(dot(-n,ray)),3.1))*(0.21+0.79*occlusion);
}

vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = vec3(1.0)/(ray+vec3(1e-8));
    for (int g = 0; g < 27; g++) {
        vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
        vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
        vec3 t0g = (lo.xyz-eye)*inv;
        vec3 t1g = (hi.xyz-eye)*inv;
        vec3 entry = min(t0g,t1g);
        vec3 exitT = max(t0g,t1g);
        float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (int i = int(lo.w); i < int(hi.w); i++) {
            vec3 rel = eye-texelFetch(poseTex,ivec2(0,i),0).xyz;
            vec4 u = texelFetch(poseTex,ivec2(1,i),0);
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            vec3 extent = vec3(u.w,v.w,w.w);
            vec3 invLocal = vec3(1.0)/(d+vec3(1e-8));
            vec3 m = -o*invLocal;
            vec3 r = abs(invLocal)*extent;
            vec3 a = m-r;
            vec3 b = m+r;
            float nearT = max(a.x,max(a.y,a.z));
            float farT = min(b.x,min(b.y,b.z));
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3(nearT,float(i),farT-nearT);
            }
        }
    }
    return best;
}

// Use the dominant axis of the actual ray. The projection remains finite
// for sideways and vertical rays, including perturbed puddle reflections.
ivec2 cableCell(vec3 ray, int mirror) {
    int face = 2;
    float span = 20.0;
    vec3 d = ray;
    if (abs(ray.x)>abs(ray.z) && abs(ray.x)>=abs(ray.y)) {
        d = ray.zyx; face = 0; span = 18.0;
    } else if (abs(ray.y)>abs(ray.z)) {
        d = ray.xzy; face = 1; span = 18.0;
    }
    vec2 q = 0.5*(d.xy/abs(d.z)+vec2(1.0));
    vec2 size = vec2(span,23.0);
    ivec2 tile = ivec2(clamp(floor(q*size),vec2(0.0),size-vec2(1.0)));
    int row = 46*mirror;
    if (d.z<0.0) { row += 23; }
    return tile+ivec2(18*face,row);
}

// Test the tubular side and both rounded ends. The clipping plane can
// cut through a cable, so either root may be the first visible surface.
vec4 cableHit(vec3 ray, vec3 a, vec3 b, float radius, float clipT, float limit) {
    vec3 axis = b-a;
    float axis2 = dot(axis,axis);
    vec3 n = cross(ray,axis);
    float n2 = dot(n,n);
    vec4 best = vec4(0.0,0.0,0.0,limit);
    if (n2>0.0000000001*axis2) {
        vec3 m = cross(a,axis);
        float centerT = dot(m,n)/n2;
        vec3 delta = m-centerT*n;
        float h = radius*radius*axis2-dot(delta,delta);
        if (h>0.0) {
            float span = sqrt(h/n2);
            for (int j = 0; j<2; j++) {
                float d = centerT+(2.0*float(j)-1.0)*span;
                if (d<=clipT || d>=best.w) { continue; }
                vec3 p = ray*d-a;
                float u = dot(p,axis)/axis2;
                if (u>=0.0 && u<=1.0) { best = vec4(normalize(p-axis*u),d); }
            }
        }
    }
    for (int endId = 0; endId<2; endId++) {
        vec3 p = a;
        if (endId==1) { p = b; }
        float centerT = dot(ray,p);
        vec3 delta = ray*centerT-p;
        float h = radius*radius-dot(delta,delta);
        if (h<=0.0) { continue; }
        float span = sqrt(h);
        for (int j = 0; j<2; j++) {
            float d = centerT+(2.0*float(j)-1.0)*span;
            if (d<=clipT || d>=best.w) { continue; }
            vec3 normal = ray*d-p;
            if (dot(normal,axis)*(2.0*float(endId)-1.0)>=0.0) {
                best = vec4(normalize(normal),d);
            }
        }
    }
    return best;
}

vec4 rigging(vec3 ray, vec4 bg, int mirror, float clipT) {
    ivec2 cell = cableCell(ray,mirror);
    float nearest = bg.a+clipT;
    vec3 eye = camera();
    float moved = 0.0;
    if (rigChanged()) {
        float bend = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        bend = max(bend,length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0)));
        moved = smoothstep(0.0,0.18,max(max(bend,length(eye-authoredEye())),abs(rigFov()-1.0)));
    }
    if (mirror>0) { eye.y = -eye.y; }
    float pixelAngle = 0.61*rigFov()/min(resolution.y,resolution.x*1.29);
    float coverage = 1.0;
    vec3 normal = vec3(0.0,1.0,0.0);
    vec3 point = vec3(0.0);
    float seed = 0.0;
    int kind = -1;
    for (int i = 0; i < 16; i++) {
        vec4 words = texelFetch(binsTex,cell+ivec2(56*i,0),0);
        if (dot(vec4(1.0),words)<0.5) { continue; }
        for (int lane = 0; lane < 4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j < 20; j++) {
                if (bits == 0u) { break; }
                int k = 20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 a = texelFetch(rigTex,ivec2(k,2*i),0);
                vec4 b = texelFetch(rigTex,ivec2(k,2*i+1),0);
                a -= vec4(eye,0.0);
                b -= vec4(eye,0.0);
                vec3 axis = b.xyz-a.xyz;
                vec3 proj = axis-ray*dot(ray,axis);
                float s = sat(-dot(proj,a.xyz)/max(0.000001,dot(proj,proj)));
                vec3 c = a.xyz+s*axis;
                float d = dot(ray,c);
                float w = mix(a.w,b.w,s);
                vec3 delta = ray*d-c;
                float h = w*w-dot(delta,delta);
                vec4 surface = vec4(0.0,0.0,0.0,nearest);
                float cover = 0.0;
                // Keep the authored point sample at rest. As the eye
                // departs, resolve the finite depth of oblique cables.
                if (moved<1.0 && h>0.0 && d-w<nearest && d>0.1) {
                    float hit = d-sqrt(h);
                    if (hit<nearest && hit>clipT) {
                        surface = vec4(normalize(ray*hit-c),hit);
                        cover = 1.0;
                    }
                }
                if (moved>0.0) {
                    vec3 ortho = cross(ray,axis);
                    float v = sat(-dot(cross(ray,a.xyz),ortho)/max(0.000000000001,dot(ortho,ortho)));
                    vec3 foot = a.xyz+v*axis;
                    float centerT = dot(ray,foot);
                    float gap = length(foot-ray*centerT);
                    float spread = 0.0;
                    if (i<10 && (mirror>0 || ray.y>0.0)) {
                        spread = clamp(centerT*pixelAngle,0.0,0.08);
                    }
                    float weight = 0.0;
                    if (gap<w+spread) {
                        vec4 tube = vec4(0.0,0.0,0.0,nearest);
                        if (gap<w) {
                            tube = cableHit(ray,a.xyz,b.xyz,w,clipT,nearest);
                        } else if (centerT>clipT && centerT<nearest) {
                            // Only a fraction of the pixel touches this silhouette.
                            tube = vec4((ray*centerT-foot)/gap,centerT);
                        }
                        if (tube.w<nearest) {
                            weight = 1.0;
                            if (spread>0.000001) {
                                weight = min(sat((w+spread-gap)/(2.0*spread)),sat(w/spread));
                            }
                            if (cover>0.0) {
                                tube = mix(surface,tube,moved);
                                tube = vec4(tube.xyz*inversesqrt(max(0.0000001,dot(tube.xyz,tube.xyz))),tube.w);
                            }
                            surface = tube;
                        }
                    }
                    cover = mix(cover,weight,moved);
                }
                if (cover>0.001 && surface.w<nearest) {
                    nearest = surface.w;
                    normal = surface.xyz;
                    point = eye+ray*nearest;
                    coverage = cover;
                    seed = hashCell(ivec2(vec2(float(i),float(k))));
                    kind = i;
                }
            }
        }
    }
    if (kind<0) { return bg; }
    vec4 s = wash(point.zy*7.17+point.xy);
    vec3 base = vec3(0.051,0.069,0.091)+vec3(0.111,0.043,0.009)*s.w;
    vec3 c = lightAt(point,normal,ray,base,1.51,87.0);
    if (kind<4) {
        float rim = pow(1.0-sat(dot(normal,-ray)),2.41);
        float bulb = bell(length(point-lamp(0.0))*0.397);
        vec3 patina = vec3(0.061,0.029,0.011)*weathering*(0.21+0.79*s.z);
        c += (patina+vec3(0.021,0.053,0.107)*rim)*(0.79+0.71*s.x);
        c += sodium()*(0.039+0.373*rim)*bulb*(0.27+0.87*s.z);
    }
    if (kind>=10) {
        vec3 r = reflect(ray,normal);
        float edge = bell((r.y-0.519)*6.31);
        c += vec3(0.059,0.071,0.113)*s.z*sat(r.z);
        c += mix(vec3(0.39,0.511,0.719),sodium(),sat(0.5-r.x))*(0.691+seed*0.471)*edge;
    }
    return vec4(mix(bg.rgb,haze(c,ray,nearest),coverage),nearest-clipT);
}

vec3 shadeMember(vec3 hit, vec3 eye, vec3 ray) {
    vec3 p = eye+hit.x*ray;

    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex,ivec2(0,i),0);
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    vec3 rel = p-origin.xyz;
    vec3 q = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    vec3 size = vec3(u.w,v.w,w.w);
    vec3 st = q/size;
    float key = origin.w;

    vec3 edge = size-abs(q);
    vec3 normal = u.xyz*sign(q.x);
    if (edge.y < edge.x) { normal = v.xyz*sign(q.y); }
    if (edge.z < min(edge.x,edge.y)) { normal = w.xyz*sign(q.z); }

    vec2 coord = q.xy;
    if (edge.x<min(edge.y,edge.z)) { coord = q.zy; }
    if (edge.y<min(edge.x,edge.z)) { coord = q.xz; }
    vec4 s = wash(coord*vec2(1.713,0.631));
    vec4 m = wash(coord*4.731);
    vec3 albedo = vec3(0.381,0.211,0.099);
    float gloss = 0.471;
    if (key==1.0) {
        vec4 wet = wash(coord*vec2(4.91,0.117));
        vec4 knot = wash(coord*vec2(2.117,0.559));
        float grain = coord.x+0.011*(wet.y-0.5)+0.037*(knot.x-0.5);
        float tip = 1.0-smoothstep(7.0,22.0,hit.x);
        vec4 check = wash(vec2(grain*12.11,coord.y*0.49));
        float groove = sat(0.731*check.y+0.519*wet.z-0.171*check.x);
        float plank = smoothstep(0.591,0.749,0.71*wet.y+0.29*knot.x);
        float fibre = mix(0.531,groove,tip);
        albedo = mix(vec3(0.097,0.067,0.051),vec3(0.461,0.283,0.159),sat(0.591*wet.x+0.539*s.y));
        albedo *= (0.61+0.97*fibre)*(1.0-0.737*plank);
        albedo *= (0.613+0.61*m.z)*(0.471+0.53*smoothstep(0.0,0.817,p.y));
        normal = normalize(normal+u.xyz*0.167*(fibre-0.49)+w.xyz*0.109*(m.y-0.53));
        gloss = 0.19+0.571*wet.x*rain;
    }
    if (key==2.0) {
        albedo = mix(vec3(0.073,0.081,0.111),vec3(0.317,0.081,0.031),s.w);
        gloss = 1.37;
    }
    if (key==3.0) {
        // The stepped face has a high water line and fractured mortar.
        vec2 stoneUV = coord*vec2(0.631,0.917);
        stoneUV.x += floor(stoneUV.y)*0.479+0.043*(m.x-0.5);
        vec2 lip = fract(stoneUV)-vec2(0.5);
        vec2 cut = abs(lip)-vec2(0.451);
        float grout = smoothstep(-0.021,0.046,max(cut.x,cut.y)+0.097*(m.z-0.5));
        vec4 wet = wash(vec2(p.z*3.47,p.y*0.213));
        vec4 stone = wash(vec2(p.z,p.y)*5.791);
        vec3 tideColor = mix(vec3(0.086,0.091,0.103),vec3(0.167,0.169,0.181),hashCell(ivec2(floor(stoneUV))));
        float seep = sat(wet.y*1.871-0.561+0.263*m.y);
        float tidal = 1.0-smoothstep(0.81,2.671,p.y+0.59*(wet.x-0.5));
        float algae = tidal*smoothstep(0.27,0.691,wet.w+0.33*s.y);
        float mica = smoothstep(0.531,0.891,0.63*stone.z+0.37*m.z);
        albedo = tideColor*(0.471+0.83*s.z+0.37*stone.z)*(1.0-grout*0.73);
        albedo *= 1.13-0.41*seep-0.291*tidal;
        albedo = mix(albedo,vec3(0.063,0.103,0.043)*(0.37+0.891*m.z),algae*0.79);
        albedo += vec3(0.091,0.047,0.023)*smoothstep(0.651,0.879,wet.x)*seep*weathering;
        vec2 bump = sign(lip)*exp(-vec2(719.0)*cut*cut)*(0.121+0.13*stone.z);
        vec3 chisel = vec3(0.0,bump.y+0.247*(stone.z-0.5),bump.x+0.21*(m.y-0.5));
        normal = normalize(normal+chisel*abs(normal.x));
        gloss = 0.273+0.617*seep+0.717*mica;
    }
    if (key==5.0) {
        // Water darkens the checks in the end grain and between tiers.
        vec2 grain = coord*vec2(1.17,9.31);
        vec4 wood = wash(grain+vec2(0.29*s.x,0.413*s.y));
        float crack = smoothstep(0.531,0.791,wood.x+0.139*m.y);
        float chip = smoothstep(0.73,1.03,abs(st.y)+0.131*(s.x-0.5));
        albedo = mix(vec3(0.071,0.051,0.039),vec3(0.419,0.239,0.103),sat(0.31*s.x+0.79*wood.z));
        albedo *= (1.0-0.71*crack)*(1.0-0.47*chip)*(0.39+0.731*m.z);
        gloss = 0.47+rain*0.61;
    }
    if (key==4.0) {
        float glass = sat(0.671+0.931*s.x-0.211*abs(st.x));
        float intensity = 9.71;
        if (p.y>7.0) { intensity = 4.611; }
        return sodium()*vec3(1.0,0.817,0.39)*intensity*glass;
    }
    vec3 tang = normalize(cross(normal,vec3(0.371,0.271,0.871)));
    vec3 b = cross(normal,tang);
    vec3 n = normalize(normal+0.231*(s.z-0.5)*tang+0.211*(m.x-0.5)*b);
    vec3 chamfer = smoothstep(vec3(0.941),vec3(1.0),abs(st))*sign(st);
    n = normalize(n+0.531*(chamfer.x*u.xyz+chamfer.y*v.xyz+chamfer.z*w.xyz));
    vec3 c = lightAt(p,n,ray,albedo*(0.311+0.311*m.z+0.711*s.x),gloss,47.0);
    if (key==1.0 || key==2.0) {
        float grazed = max(max(abs(st.x)*abs(st.y),abs(st.x)*abs(st.z)),abs(st.z)*abs(st.y));
        float rim = smoothstep(0.931,0.999,grazed+0.053*(s.y-0.5));
        float worn = rim*(0.119+0.81*m.z);
        c += (sodium()*0.711+vec3(0.079,0.131,0.251))*worn*sat(n.y+0.371);
        if (key==1.0) {
            float fastener = length(vec2(q.x,abs(q.y)-size.y+0.217));
            c *= 0.311+0.71*smoothstep(0.039,0.077,fastener);
            c += vec3(0.411,0.29,0.171)*bell((fastener-0.041)*173.1);
            c += vec3(0.129,0.089,0.069)*smoothstep(0.39,0.731,s.y);
            c += sodium()*0.547*smoothstep(0.61,0.99,abs(st.x))*(0.219+0.771*m.z)*sat(-st.x);
            c *= 0.471+0.581*sat(0.89*m.y+0.39*s.y);
        } else if (p.y<0.711 && p.x< -0.471 && normal.z< -0.531) {
            vec2 face = vec2(q.x,abs(q.y)-0.117);
            float rivet = length(vec2(abs(face.x)-0.139,face.y));
            c += vec3(0.217,0.171,0.131)*bell((rivet-0.037)*219.0)*sat(0.471+face.y*11.13);
            c += vec3(0.151,0.063,0.019)*m.w*s.y;
        }
    } else if (key==3.0) {
        float line = smoothstep(0.943,1.0,st.y+0.061*(s.z-0.531));
        c += vec3(0.049,0.071,0.099)*line*(0.179+0.811*m.z)*sat(0.279+0.731*s.y);
        // Vertical runoff breaks up the courses below the metal cap.
        vec4 leach = wash(vec2(p.z*2.117,p.y*0.137));
        float track = smoothstep(0.381,0.691,0.79*leach.y+0.273*s.y);
        float chalk = smoothstep(0.39,0.73,m.y+0.19*m.w);
        float shoulder = bell((fract((p.z-7.528)/9.222+0.5)-0.5)*3.711);
        float drain = 0.21+0.73*smoothstep(0.17,0.713,track+0.131*s.w);
        c *= (0.339+0.551*shoulder)*(1.19-0.591*drain);
        c += (vec3(0.031,0.049,0.097)*chalk+vec3(0.019,0.043,0.011)*leach.w)*(0.131+0.869*track);
        c += vec3(0.093,0.081,0.063)*line*chalk*(0.21+0.711*s.z);
        float mist = smoothstep(0.611,0.87,0.611*s.z+0.39*m.z+0.079*leach.x);
        c += (vec3(0.109,0.141,0.209)+sodium()*0.43*shoulder)*mist*drain;
        float salt = smoothstep(0.479,0.827,s.z*0.57+m.z*0.43);
        c += vec3(0.061,0.089,0.131)*salt*(0.131+0.617*rain)*sat(1.27-0.33*p.y);
    }
    if (key==5.0) {
        float edgeLight = smoothstep(0.73,0.997,st.y+0.173*(m.y-0.5));
        c += (sodium()*0.187+vec3(0.031,0.073,0.119))*edgeLight*(0.311+0.791*m.z);
        c += (vec3(0.393,0.227,0.132)+0.371*sodium())*albedo*(0.431+0.531*s.z);
        float growth = smoothstep(0.311,0.713,m.x+s.w*0.17)*(1.0-smoothstep(0.091,0.781,p.y));
        c *= mix(vec3(0.777),vec3(0.417,0.591,0.319),growth)*(0.191+0.809*smoothstep(-1.0,-0.57,st.y));
    }
    if (key==2.0 && p.y<0.11 && size.z>33.0 && p.x>0.0) {
        float strip = smoothstep(0.03,0.071,p.y);
        float score = 0.24+0.751*wash(p.xz*vec2(7.119,0.073)).y;
        vec3 railGlint = mix(vec3(0.261,0.379,0.597),sodium(),sat(0.19+0.71*s.x));
        float flash = bell((fract((p.z-3.6)/7.113+0.5)-0.5)*6.417);
        c += railGlint*strip*score*sat(n.y+0.531)*(0.131+0.497*flash+0.617*m.z);
        c += vec3(0.327,0.477,0.721)*score*smoothstep(0.71,0.99,abs(st.x))*strip*sat(n.y);
    }
    return c*(0.37+0.71*smoothstep(0.0,0.341,p.y));
}
vec4 berth(vec3 eye, vec3 ray, float limit) {
    float stopT = limit;
    if (!rigChanged() && ray.y>0.001 && eye.y<0.619) {
        float t = (0.619-eye.y)/ray.y;
        vec3 p = eye+ray*t;
        if (p.z<65.31 && p.x>=skin(0.619,p.z)) { stopT = min(stopT,t); }
    }
    float wall = shell(eye,ray,stopT);
    vec3 hit = trace(eye,ray,wall);
    if (hit.y>=0.0) { return vec4(haze(shadeMember(hit,eye,ray),ray,hit.x),hit.x); }
    if (stopT==wall && stopT<limit) { return vec4(0.009,0.005,0.003,stopT); }
    if (wall<limit) { return vec4(haze(plating(eye+ray*wall,ray),ray,wall),wall); }
    return vec4(storm(ray),limit);
}

// Aft drydock headwall, riveted caisson boat gate, overhead hoist gantry,
// and floodlit pump house closing the slipway behind the rails (z < -12).
vec4 aftBox(vec3 eye, vec3 inv, vec3 lo, vec3 hi, float limit) {
    vec3 t0 = (lo - eye) * inv;
    vec3 t1 = (hi - eye) * inv;
    vec3 n0 = min(t0, t1);
    vec3 f0 = max(t0, t1);
    float tN = max(n0.x, max(n0.y, n0.z));
    float tF = min(f0.x, min(f0.y, f0.z));
    if (tF <= max(0.001, tN) || tN >= limit || tN <= 0.001) {
        return vec4(limit, 0.0, 0.0, 1.0);
    }
    vec3 n = vec3(0.0, 0.0, inv.z > 0.0 ? -1.0 : 1.0);
    if (n0.x >= n0.y && n0.x >= n0.z) {
        n = vec3(inv.x > 0.0 ? -1.0 : 1.0, 0.0, 0.0);
    } else if (n0.y >= n0.z) {
        n = vec3(0.0, inv.y > 0.0 ? -1.0 : 1.0, 0.0);
    }
    return vec4(tN, n);
}

vec4 aftCylY(vec3 eye, vec3 ray, vec2 center, vec2 ySpan, float rad, float limit) {
    vec2 o = eye.xz - center;
    float a = dot(ray.xz, ray.xz);
    if (a < 0.000001) { return vec4(limit, 0.0, 0.0, 1.0); }
    float b = dot(o, ray.xz);
    float c = dot(o, o) - rad * rad;
    float disc = b * b - a * c;
    if (disc <= 0.0) { return vec4(limit, 0.0, 0.0, 1.0); }
    float t = (-b - sqrt(disc)) / a;
    if (t <= 0.001 || t >= limit) { return vec4(limit, 0.0, 0.0, 1.0); }
    float py = eye.y + ray.y * t;
    if (py < ySpan.x || py > ySpan.y) { return vec4(limit, 0.0, 0.0, 1.0); }
    vec2 nr = o + ray.xz * t;
    vec2 un = nr / max(0.00001, length(nr));
    return vec4(t, un.x, 0.0, un.y);
}

bool aftOverlap(vec3 eye, vec3 inv, vec3 lo, vec3 hi, float limit) {
    vec3 t0 = (lo - eye) * inv;
    vec3 t1 = (hi - eye) * inv;
    vec3 n0 = min(t0, t1);
    vec3 f0 = max(t0, t1);
    float tN = max(0.001, max(n0.x, max(n0.y, n0.z)));
    float tF = min(limit, min(f0.x, min(f0.y, f0.z)));
    return tN < tF;
}

vec3 aftLampPos(int idx) {
    if (idx == 0) { return vec3(-3.55, 5.64, -13.12); }
    if (idx == 1) { return vec3(4.05, 5.64, -13.12); }
    if (idx == 2) { return vec3(-1.45, 10.95, -16.45); }
    if (idx == 3) { return vec3(-3.16, 2.75, -13.05); }
    return vec3(3.72, 2.75, -13.05);
}

float aftLampPower(int idx) {
    if (idx == 2) { return 15.5; }
    if (idx >= 3) { return 6.8; }
    return 13.5;
}

vec3 aftLight(vec3 p, vec3 n, vec3 ray, vec3 base, float gloss, float tight) {
    vec3 c = lightAt(p, n, ray, base, gloss, tight);
    vec3 r = reflect(ray, n);
    float fresnel = 0.119 + 0.881 * pow(1.0 - sat(-dot(ray, n)), 5.0);
    for (int i = 0; i < 5; i++) {
        vec3 delta = aftLampPos(i) - p;
        float dist = dot(delta, delta);
        vec3 l = delta * inversesqrt(max(0.00001, dist));
        float ndotl = sat(dot(l, n));
        float spec = pow(sat(dot(r, l)), tight);
        float power = aftLampPower(i) / (0.65 + dist);
        c += sodium() * power * (base * (0.14 + ndotl) + vec3(gloss * spec * (0.38 + 3.4 * fresnel)));
    }
    return c;
}

vec3 aftHalos(vec3 eye, vec3 ray, float limit) {
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 5; i++) {
        vec3 lp = aftLampPos(i);
        vec3 p = lp - eye;
        float d = dot(ray, p);
        if (d > limit + 0.12 || d < 0.15) { continue; }
        vec3 r = p - d * ray;
        float ds = dot(r, r);
        float scale = i >= 3 ? 0.52 : 1.0;
        float cone = (0.42 + 0.017 * d) * scale;
        float amount = 0.42 * exp(-ds / (cone * cone)) + 3.8 * exp(-ds * (i >= 3 ? 62.0 : 34.0));
        float skirt = bell((r.x - 0.18 * r.y) / (0.16 + 0.28 * abs(r.y)));
        amount += 0.17 * skirt * bell((r.y + 0.62 * scale) * (0.68 / scale)) * rain;
        sum += sodium() * amount * (scale * 11.2 / (6.8 + d));
    }
    return sum;
}

vec3 aftTangent(vec3 n) {
    if (abs(n.y) > 0.5) { return vec3(1.0, 0.0, 0.0); }
    vec3 raw = cross(vec3(0.0, 1.0, 0.0), n);
    return raw / max(0.00001, length(raw));
}

vec3 aftShade(vec3 p, vec3 n, vec3 ray, int mat, float t) {
    vec2 uv = p.xy;
    if (abs(n.x) > 0.5) { uv = p.zy; }
    else if (abs(n.y) > 0.5) { uv = p.xz; }
    vec4 s = wash(uv * vec2(1.45, 0.72));
    vec4 m = wash(uv * 4.35);

    // 4: Glowing multi-pane industrial windows (pump house & control bay).
    if (mat == 4) {
        bool isMonitor = p.y > 11.75;
        bool isAnnex = p.x > 2.20;
        vec2 grid = isMonitor ? vec2(p.x * 1.45, (p.y - 11.88) * 1.65)
                  : isAnnex   ? vec2(p.x * 1.15, (p.y - 7.95) * 1.45)
                              : vec2(p.x * 1.85, (p.y - 7.35) * 1.32);
        vec2 cell = floor(grid);
        vec2 f = abs(fract(grid) - vec2(0.5));
        float mullion = smoothstep(0.415, 0.455, max(f.x, f.y));
        float paneSeed = hashCell(ivec2(cell + vec2(31.0, 17.0)));
        float litPane = mix(0.42, 1.18, smoothstep(0.12, 0.88, paneSeed));
        float innerGlow = 0.66 + 0.42 * s.x - 0.28 * length(f);
        vec3 glass = sodium() * vec3(1.0, 0.805, 0.38) * (isMonitor ? 4.4 : 6.8) * litPane * sat(innerGlow);
        vec3 frame = aftLight(p, n, ray, vec3(0.055, 0.062, 0.075), 0.85, 64.0);
        return mix(glass, frame, mullion);
    }

    // 6: Sodium floodlamp and bulkhead sconce bulbs.
    if (mat == 6) {
        return sodium() * vec3(1.0, 0.84, 0.44) * 9.2 * (0.72 + 0.28 * s.x);
    }

    vec3 albedo = vec3(0.12, 0.13, 0.14);
    float gloss = 0.45;
    float tight = 48.0;
    vec3 normal = n;

    if (mat == 1) {
        // Stepped wet granite ashlar masonry matching shadeMember key == 3.0.
        vec2 stoneUV = uv * vec2(0.58, 0.92);
        stoneUV.x += floor(stoneUV.y) * 0.479 + 0.041 * (m.x - 0.5);
        vec2 lip = fract(stoneUV) - vec2(0.5);
        vec2 cut = abs(lip) - vec2(0.452);
        float grout = smoothstep(-0.020, 0.045, max(cut.x, cut.y) + 0.092 * (m.z - 0.5));
        vec4 wet = wash(vec2(uv.x * 3.15, p.y * 0.213));
        vec4 stone = wash(uv * 5.65);
        vec3 baseStone = mix(vec3(0.084, 0.090, 0.104), vec3(0.165, 0.168, 0.180), hashCell(ivec2(floor(stoneUV))));
        float seep = sat(wet.y * 1.82 - 0.54 + 0.25 * m.y);
        float tidal = 1.0 - smoothstep(0.85, 2.75, p.y + 0.55 * (wet.x - 0.5));
        float algae = tidal * smoothstep(0.28, 0.69, wet.w + 0.32 * s.y);
        float mica = smoothstep(0.54, 0.89, 0.62 * stone.z + 0.38 * m.z);
        albedo = baseStone * (0.48 + 0.80 * s.z + 0.36 * stone.z) * (1.0 - grout * 0.72);
        albedo *= 1.12 - 0.40 * seep - 0.28 * tidal;
        albedo = mix(albedo, vec3(0.060, 0.102, 0.044) * (0.38 + 0.86 * m.z), algae * 0.76);
        albedo += vec3(0.088, 0.046, 0.022) * smoothstep(0.65, 0.88, wet.x) * seep * weathering;
        vec2 bump = vec2(lip.x < 0.0 ? -1.0 : 1.0, lip.y < 0.0 ? -1.0 : 1.0) * exp(-vec2(620.0) * cut * cut) * (0.11 + 0.11 * stone.z);
        vec3 tA = aftTangent(n);
        vec3 tB = cross(n, tA);
        normal = normalize(n + tA * (bump.x + 0.18 * (m.y - 0.5)) + tB * (bump.y + 0.20 * (stone.z - 0.5)));
        gloss = 0.28 + 0.58 * seep + 0.65 * mica * rain;
        tight = 44.0;
    } else if (mat == 2) {
        // Riveted cobalt-slate & rusted industrial steel (caisson gate, girders, gantry, stacks).
        vec2 plates = uv * vec2(0.52, 0.96);
        plates.x += floor(plates.y) * 0.43;
        vec2 edge = fract(plates) - vec2(0.5);
        vec2 wall = (vec2(0.5) - abs(edge)) / vec2(0.52, 0.96);
        float joint = min(wall.x, wall.y);
        vec2 bolt = wall.x < wall.y
            ? vec2((wall.x - 0.052) * 8.8, fract(uv.y * 8.8) - 0.5)
            : vec2(fract(uv.x * 8.8) - 0.5, (wall.y - 0.056) * 8.8);
        float head = 1.0 - smoothstep(0.14, 0.23, length(bolt));
        vec4 stains = wash(vec2(uv.x * 3.4, p.y * 0.19));
        vec4 rivulet = wash(vec2(uv.x * 16.0, uv.y * 0.72 + 8.0 * fract(time)));
        float bead = smoothstep(0.71, 0.84, rivulet.x) * smoothstep(0.42, 0.60, s.y) * rain;
        float flake = smoothstep(0.50, 0.78, stains.y + 0.24 * m.w) * (0.45 + 0.72 * weathering);
        float jointRust = (1.0 - smoothstep(0.010, 0.11, joint)) * (0.30 + 0.40 * weathering);
        float decay = sat(m.w * (0.20 + 0.58 * s.y) + 0.18 * s.w + 0.30 * flake + jointRust);
        vec3 paint = vec3(0.036, 0.072, 0.155) * (0.72 + 0.40 * hashCell(ivec2(floor(plates)))) * (0.45 + 0.65 * m.y);
        vec3 rust = mix(vec3(0.15, 0.052, 0.025), vec3(0.35, 0.118, 0.034), smoothstep(0.28, 0.78, s.z * 0.6 + m.y * 0.4));
        albedo = mix(paint, rust, decay) * (0.22 + 0.78 * smoothstep(0.002, 0.022, joint));
        albedo = mix(albedo, vec3(0.16, 0.095, 0.06), head);
        albedo *= (1.0 - 0.48 * bead) * (0.76 + 0.44 * stains.y);
        // Sluice culvert grille slats near lower caisson gate leaves.
        if (p.z < -14.35 && p.y > 0.52 && p.y < 1.92 && (abs(p.x + 1.55) < 0.72 || abs(p.x - 2.15) < 0.72)) {
            float grate = smoothstep(0.28, 0.42, abs(fract(p.x * 7.5) - 0.5));
            albedo *= 0.22 + 0.78 * grate;
        }
        vec3 tA = aftTangent(n);
        vec3 tB = cross(n, tA);
        normal = normalize(n + tA * (0.14 * (s.y - 0.5) + bead * 0.07 + head * bolt.x * 1.8)
                             + tB * (0.14 * (m.x - 0.5) + head * bolt.y * 1.8));
        gloss = 0.52 + 0.78 * rain - 0.34 * decay;
        tight = 76.0;
    } else if (mat == 3) {
        // Weathered dark industrial concrete & brickwork for pump house & control annex.
        vec2 course = uv * vec2(0.85, 2.15);
        course.x += floor(course.y) * 0.5;
        vec2 cf = abs(fract(course) - vec2(0.5));
        float mortar = smoothstep(0.43, 0.485, max(cf.x, cf.y));
        vec4 streak = wash(vec2(uv.x * 2.4, p.y * 0.16));
        float grime = sat(streak.y * 1.5 - 0.35 + 0.28 * weathering);
        vec3 brick = mix(vec3(0.078, 0.074, 0.082), vec3(0.155, 0.125, 0.108), hashCell(ivec2(floor(course))));
        albedo = brick * (0.48 + 0.72 * s.z) * (1.0 - 0.52 * mortar) * (1.08 - 0.42 * grime);
        vec3 tA = aftTangent(n);
        vec3 tB = cross(n, tA);
        normal = normalize(n + tA * 0.16 * (m.x - 0.5) + tB * 0.16 * (s.z - 0.5));
        gloss = 0.24 + 0.46 * grime * rain;
        tight = 38.0;
    } else if (mat == 5) {
        // Water-logged timber rail bumper chocks matching shadeMember key == 5.0.
        vec4 wood = wash(uv * vec2(1.2, 8.8) + vec2(0.28 * s.x, 0.39 * s.y));
        float crack = smoothstep(0.54, 0.79, wood.x + 0.14 * m.y);
        albedo = mix(vec3(0.068, 0.049, 0.036), vec3(0.39, 0.22, 0.098), sat(0.32 * s.x + 0.76 * wood.z));
        albedo *= (1.0 - 0.68 * crack) * (0.42 + 0.68 * m.z);
        gloss = 0.44 + 0.58 * rain;
        tight = 44.0;
    }

    vec3 col = aftLight(p, normal, ray, albedo, gloss, tight);
    // Ground contact and architectural overhang occlusion.
    float floorAO = 0.38 + 0.62 * smoothstep(0.0, 0.42, p.y);
    float deckAO = 1.0 - 0.42 * (1.0 - smoothstep(0.0, 0.55, abs(p.y - 6.18))) * smoothstep(-15.5, -13.6, p.z);
    float corniceAO = 1.0 - 0.34 * (1.0 - smoothstep(0.0, 0.48, abs(p.y - 11.40))) * smoothstep(-17.8, -16.2, p.z);
    // Soft amber interior bounce on the recessed window surrounds.
    float winGlow = (bell((p.y - 9.05) * 0.62) * smoothstep(-7.2, -5.8, p.x) * (1.0 - smoothstep(1.2, 2.2, p.x))
                   + bell((p.y - 8.55) * 1.15) * smoothstep(2.4, 3.2, p.x) * (1.0 - smoothstep(7.4, 8.4, p.x)))
                   * smoothstep(-17.8, -16.8, p.z);
    col += sodium() * vec3(0.18, 0.14, 0.08) * albedo * winGlow;
    return haze(col * floorAO * deckAO * corniceAO, ray, t);
}

vec4 aftYard(vec3 eye, vec3 ray, vec4 hit) {
    if (!rigChanged()) { return hit; }
    vec3 safeRay = vec3(
        abs(ray.x) > 0.0000001 ? ray.x : 0.0000001,
        abs(ray.y) > 0.0000001 ? ray.y : 0.0000001,
        abs(ray.z) > 0.0000001 ? ray.z : 0.0000001
    );
    vec3 inv = vec3(1.0) / safeRay;
    vec3 outerLo = vec3(-10.1, -0.1, -24.5);
    vec3 outerHi = vec3(12.1, 16.5, -12.02);
    if (!aftOverlap(eye, inv, outerLo, outerHi, hit.w)) {
        return hit;
    }

    float bestT = hit.w;
    vec3 bestN = vec3(0.0, 0.0, 1.0);
    int bestMat = 0;
    vec4 h = vec4(0.0);

    // Sub-box A: Lower stepped headwall, altar stairs, rail chocks, and riveted caisson boat gate.
    if (aftOverlap(eye, inv, vec3(-10.1, -0.1, -24.2), vec3(12.1, 6.65, -12.02), bestT)) {
        // Port stepped masonry return closing wall g=13 seamlessly at z = -12.05.
        h = aftBox(eye, inv, vec3(-10.0, 0.0, -17.4), vec3(-4.05, 0.78, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3(-10.0, 0.78, -17.4), vec3(-4.46, 1.56, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3(-10.0, 1.56, -17.4), vec3(-4.88, 2.35, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3(-10.0, 2.35, -17.4), vec3(-5.35, 6.32, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

        // Monumental granite gate piers framing the recessed caisson gate.
        h = aftBox(eye, inv, vec3(-4.48, 0.0, -17.4), vec3(-3.24, 6.32, -12.60), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3(3.82, 0.0, -17.4), vec3(5.12, 6.32, -12.60), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

        // Starboard stepped masonry headwall extending behind the curved hull to x = +12.
        h = aftBox(eye, inv, vec3(4.52, 0.0, -17.4), vec3(12.0, 0.85, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3(4.82, 0.85, -17.4), vec3(12.0, 1.75, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3(5.10, 1.75, -17.4), vec3(12.0, 6.32, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

        // Continuous upper granite quay deck & rear dock coping.
        h = aftBox(eye, inv, vec3(-10.0, 6.32, -24.0), vec3(12.0, 6.60, -12.40), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

        // Recessed stone dock stairs along the port return corner.
        h = aftBox(eye, inv, vec3(-5.25, 0.0, -13.25), vec3(-3.92, 0.68, -12.08), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3(-5.32, 0.68, -13.95), vec3(-4.26, 1.48, -12.58), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3(-5.40, 1.48, -14.68), vec3(-4.58, 2.36, -13.18), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

        // Caisson sill apron and timber rail terminus bumper chocks (x = 0.211, 1.508).
        h = aftBox(eye, inv, vec3(-3.30, 0.0, -15.30), vec3(3.88, 0.42, -13.32), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3(-0.02, 0.0, -12.78), vec3(0.44, 0.34, -12.14), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 5; }
        h = aftBox(eye, inv, vec3(1.28, 0.0, -12.78), vec3(1.74, 0.34, -12.14), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 5; }

        // Colossal riveted steel caisson boat gate, 4 horizontal box girders, and 3 vertical ribs.
        h = aftBox(eye, inv, vec3(-3.28, 0.35, -15.40), vec3(3.86, 6.18, -14.48), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(-3.28, 0.92, -14.52), vec3(3.86, 1.24, -14.10), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(-3.28, 2.24, -14.52), vec3(3.86, 2.56, -14.10), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(-3.28, 3.60, -14.52), vec3(3.86, 3.92, -14.10), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(-3.28, 4.96, -14.52), vec3(3.86, 5.28, -14.10), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(0.13, 0.35, -14.52), vec3(0.45, 6.24, -14.00), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(-1.74, 0.35, -14.52), vec3(-1.52, 6.18, -14.16), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(2.12, 0.35, -14.52), vec3(2.34, 6.18, -14.16), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }

        // Pier floodlamp and lower bulkhead sconce fixtures.
        h = aftBox(eye, inv, vec3(-3.78, 5.66, -13.34), vec3(-3.32, 5.88, -13.02), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 6; }
        h = aftBox(eye, inv, vec3(3.82, 5.66, -13.34), vec3(4.28, 5.88, -13.02), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 6; }
        h = aftBox(eye, inv, vec3(-3.28, 2.66, -13.20), vec3(-3.08, 2.88, -12.96), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 6; }
        h = aftBox(eye, inv, vec3(3.64, 2.66, -13.20), vec3(3.84, 2.88, -12.96), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 6; }
    }

    // Sub-box B: Caisson service catwalk, safety rail stanchions, sluice capstans, and portal gantry.
    if (aftOverlap(eye, inv, vec3(-4.6, 6.15, -15.5), vec3(5.2, 11.75, -13.4), bestT)) {
        h = aftBox(eye, inv, vec3(-4.35, 6.18, -15.40), vec3(4.95, 6.48, -13.52), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(-4.30, 7.26, -13.66), vec3(4.90, 7.36, -13.56), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(-4.30, 6.84, -13.64), vec3(4.90, 6.91, -13.58), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        // Catwalk rail posts and twin sluice operating capstans.
        h = aftBox(eye, inv, vec3(-1.72, 6.48, -14.32), vec3(-1.42, 7.28, -14.02), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(2.02, 6.48, -14.32), vec3(2.32, 7.28, -14.02), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(-2.60, 6.48, -13.65), vec3(-2.51, 7.36, -13.56), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(0.24, 6.48, -13.65), vec3(0.34, 7.36, -13.56), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(3.10, 6.48, -13.65), vec3(3.19, 7.36, -13.56), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        // Overhead steel portal hoist gantry framing the boat gate.
        h = aftBox(eye, inv, vec3(-4.14, 6.50, -14.22), vec3(-3.76, 11.15, -13.78), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(4.34, 6.50, -14.22), vec3(4.72, 11.15, -13.78), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(-4.48, 10.82, -14.34), vec3(5.06, 11.48, -13.66), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(-0.32, 10.22, -14.24), vec3(0.92, 10.84, -13.74), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    }

    // Sub-box C: Main floodlit drydock pump house hall, pilasters, glowing windows, monitor, and stack.
    if (aftOverlap(eye, inv, vec3(-10.0, 6.50, -24.0), vec3(2.35, 16.3, -16.20), bestT)) {
        h = aftBox(eye, inv, vec3(-7.40, 6.55, -23.20), vec3(1.98, 11.48, -17.18), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3(-7.66, 11.38, -23.45), vec3(2.24, 11.82, -16.86), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        // Structural masonry pilasters across the pump house front.
        h = aftBox(eye, inv, vec3(-7.48, 6.55, -17.24), vec3(-6.85, 11.44, -16.92), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3(-5.20, 6.55, -17.24), vec3(-4.68, 11.44, -16.92), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3(-2.95, 6.55, -17.24), vec3(-2.43, 11.44, -16.92), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3(-0.70, 6.55, -17.24), vec3(-0.18, 11.44, -16.92), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3(1.46, 6.55, -17.24), vec3(2.06, 11.44, -16.92), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        // 4 tall glowing amber multi-pane pump-house windows.
        h = aftBox(eye, inv, vec3(-6.54, 7.45, -17.22), vec3(-5.50, 10.52, -17.06), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        h = aftBox(eye, inv, vec3(-4.34, 7.45, -17.22), vec3(-3.28, 10.52, -17.06), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        h = aftBox(eye, inv, vec3(-2.10, 7.45, -17.22), vec3(-1.04, 10.52, -17.06), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        h = aftBox(eye, inv, vec3(0.14, 7.45, -17.22), vec3(1.16, 10.52, -17.06), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        // Upper cornice floodlamp fixture.
        h = aftBox(eye, inv, vec3(-1.72, 10.98, -16.82), vec3(-1.18, 11.20, -16.40), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 6; }
        // Roof clerestory lantern & glowing monitor strip.
        h = aftBox(eye, inv, vec3(-6.35, 11.80, -21.60), vec3(1.05, 12.92, -18.25), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(-6.05, 12.00, -18.28), vec3(0.75, 12.56, -18.18), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        // Port switchgear annex closing the far left quay.
        h = aftBox(eye, inv, vec3(-9.85, 6.55, -22.20), vec3(-7.42, 9.15, -17.60), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        // Tall riveted pump-house exhaust stack & external dewatering riser.
        h = aftCylY(eye, ray, vec2(-6.10, -20.60), vec2(11.6, 15.6), 0.54, bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftCylY(eye, ray, vec2(-4.48, -16.55), vec2(6.55, 10.8), 0.23, bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    }

    // Sub-box D: Starboard control annex, harbourmaster ribbon windows, and vent stack.
    if (aftOverlap(eye, inv, vec3(2.15, 6.50, -23.0), vec3(11.8, 13.8, -16.20), bestT)) {
        h = aftBox(eye, inv, vec3(2.38, 6.55, -22.50), vec3(8.85, 9.65, -17.35), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3(2.18, 9.56, -22.70), vec3(9.08, 9.94, -17.08), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3(2.92, 7.98, -17.38), vec3(7.68, 9.08, -17.24), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        h = aftBox(eye, inv, vec3(8.85, 6.55, -21.60), vec3(11.60, 8.35, -17.65), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftCylY(eye, ray, vec2(7.65, -19.50), vec2(9.8, 13.4), 0.35, bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftCylY(eye, ray, vec2(5.25, -16.55), vec2(6.55, 9.4), 0.22, bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    }

    vec3 halo = aftHalos(eye, ray, bestT);
    if (bestMat == 0) {
        return vec4(hit.rgb + halo, hit.w);
    }
    vec3 p = eye + ray * bestT;
    vec3 col = aftShade(p, bestN, ray, bestMat, bestT) + halo;
    return vec4(col, bestT);
}

// Adjacent quays and the lofts across the channel. The index travels
// with the closest intersection so the material is evaluated only once.
vec4 pierBlock(vec3 eye, vec3 inv, vec3 center, vec3 extent, float material, vec4 best) {
    vec4 blockHit = aftBox(eye,inv,center-extent,center+extent,best.w);
    if (blockHit.x>=best.w) { return best; }
    float face = dot(blockHit.yzw,vec3(1.0,3.0,2.0));
    return vec4(face,material,center.y+extent.y,blockHit.x);
}

vec4 piers(vec3 eye, vec3 ray, vec4 scene) {
    vec3 inv = (step(vec3(0.0),ray)*2.0-vec3(1.0))/max(abs(ray),vec3(0.000001));
    vec4 best = vec4(0.0,0.0,0.0,scene.w);
    best = pierBlock(eye,inv,vec3(-5.511,6.936,67.471),vec3(0.039,0.905,0.039),4.0,best);
    for (int k = 0; k<2; k++) {
        float side = 2.0*float(k)-1.0;
        float lip = 4.71+11.53*side;
        float x = lip+side*9.33;
        vec3 yard = vec3(x,6.11,27.0);
        vec3 halfSize = vec3(10.1,8.11,45.91);
        if (!aftOverlap(eye,inv,yard-halfSize,yard+halfSize,best.w)) { continue; }
        float top = 5.841-0.47*side;
        best = pierBlock(eye,inv,vec3(x,top-3.17,27.0),vec3(9.37,3.17,44.19),1.0,best);
        best = pierBlock(eye,inv,vec3(lip,top-0.113,27.0),vec3(0.197,0.17,44.21),2.0,best);
        for (int j = 0; j<5; j++) {
            float lane = float(j);
            float z = -7.0+lane*17.1;
            float h = 1.77+0.51*sin(41.7*lane+side);
            float rack = lip+side*11.1;
            best = pierBlock(eye,inv,vec3(rack,top+h,z),vec3(4.93,h,7.89),3.0,best);
            best = pierBlock(eye,inv,vec3(rack,top+2.0*h,z),vec3(5.27,0.11,8.21),4.0,best);
            best = pierBlock(eye,inv,vec3(rack-side*2.0,top+2.0*h+0.43,z+4.1),vec3(0.71,0.37,1.71),2.0,best);
            vec3 pole = vec3(lip+side*1.25,top+2.33,z+3.61);
            best = pierBlock(eye,inv,pole,vec3(0.048,2.33,0.048),4.0,best);
            best = pierBlock(eye,inv,pole+vec3(-side*0.29,2.31,0.0),vec3(0.431,0.109,0.227),5.0,best);
        }
    }
    // The gate closes off the drained berth. Across the inlet the scale
    // and spacing of the foundries change with distance from the slip.
    for (int j = 0; j<3; j++) {
        float dir = 2.0*float(j)-2.0;
        vec3 base = vec3(5.0,0.0,138.0);
        vec3 along = vec3(1.0,0.0,0.0);
        if (j!=1) {
            base = vec3(5.0+dir*42.7,0.0,38.0);
            along = vec3(0.0,0.0,1.0);
        }
        vec3 broad = vec3(along.z,0.0,along.x);
        for (int i = -5; i<=5; i++) {
            float cell = float(i);
            vec3 center = base+along*(cell*18.71)+broad*(6.41*sin(cell*13.1+dir));
            float size = 3.01+2.53*sin(cell*61.73+dir+1.41);
            center.y = size-0.31;
            best = pierBlock(eye,inv,center,along*8.911+broad*4.03+vec3(0.0,size,0.0),6.0,best);
            best = pierBlock(eye,inv,center+along*3.81+vec3(0.0,3.73,0.0),vec3(0.79,size+3.97,0.79),7.0,best);
        }
    }
    if (best.w>=scene.w) { return scene; }
    vec3 n = vec3(0.0);
    n.x = sign(best.x)*(1.0-step(1.5,abs(best.x)));
    n.z = sign(best.x)*(1.0-step(0.5,abs(abs(best.x)-2.0)));
    n.y = sign(best.x)*step(2.5,abs(best.x));
    vec3 p = eye+ray*best.w;
    vec2 st = vec2(p.z,p.y);
    if (abs(n.z)>0.5) { st = p.xy; }
    if (abs(n.y)>0.5) { st = p.xz; }
    vec4 scale = wash(st*0.73);
    vec4 rust = wash(st*vec2(3.47,1.71));
    float wall = 1.0-abs(n.y);
    float below = best.z-p.y;
    float grit = 0.31+0.37*rust.z+0.54*scale.x;
    vec3 tint = mix(vec3(0.213,0.251,0.319),vec3(0.41,0.147,0.059),scale.w*weathering);
    float rim = smoothstep(0.437,0.49,abs(fract(st.x*0.53)-0.5));
    float joint = smoothstep(0.457,0.49,abs(fract(st.y*0.71)-0.5));
    vec3 base = tint*grit*(1.0-0.49*max(rim,joint));
    vec3 emission = vec3(0.0);
    if (best.y==1.0) {
        float line = abs(abs(p.x-4.71)-8.94);
        float track = (1.0-smoothstep(0.051,0.09,line))*(1.0-wall);
        base = mix(base,vec3(0.691,0.41,0.079),track*grit);
        base *= 0.33+0.67*smoothstep(0.0,2.17,p.y+scale.x);
        float glow = bell((fract((p.z+5.0)/17.1+0.5)-0.5)*8.11);
        emission += sodium()*(0.117*glow*grit*bell((line-1.3)*0.49));
    } else if (best.y==2.0) {
        float stripe = smoothstep(0.41,0.49,fract(1.71*st.x+1.11*st.y));
        base = mix(vec3(0.061,0.071,0.087),vec3(0.89,0.47,0.039),stripe)*grit;
    } else if (best.y==3.0 || best.y==6.0) {
        vec2 glass = vec2(st.x*0.91,below*1.23);
        vec2 edge = abs(fract(glass)-vec2(0.5));
        float panes = (1.0-smoothstep(0.33,0.43,edge.x))*(1.0-smoothstep(0.17,0.29,edge.y));
        float lit = hashCell(ivec2(floor(glass)));
        float row = smoothstep(0.57,0.73,below)*(1.0-smoothstep(2.51,2.61,below));
        float sheet = 0.79+0.21*sin(st.x*39.7);
        base *= vec3(0.47,0.73,1.03)*sheet;
        vec3 lampColor = mix(sodium(),vec3(0.51,0.831,1.61),step(0.71,lit));
        emission += lampColor*wall*row*panes*smoothstep(0.31,0.71,lit)*(0.87+1.31*rust.x);
        // Steel dock doors, hazard paint and clerestory frames.
        float bay = abs(fract(st.x/4.31+0.5)-0.5);
        float door = (1.0-smoothstep(0.271,0.301,bay))*smoothstep(1.41,1.51,below)*wall;
        float louvre = 0.43+0.31*fract(p.y*8.31);
        base = mix(base,vec3(0.093,0.151,0.211)*louvre,door);
        emission += sodium()*wall*bell((bay-0.29)*41.7)*bell((below-1.49)*13.1);
        emission += sodium()*door*bell((below-1.62)*13.1)*0.217;
    } else if (best.y==5.0) {
        emission = (0.61+lamps)*vec3(1.9,2.71,5.17);
    } else if (best.y==7.0) {
        base *= 0.41+0.59*smoothstep(0.39,0.47,fract(0.37*p.y));
        emission += sodium()*2.97*(1.0-smoothstep(0.01,0.25,below));
    }
    vec3 c = lightAt(p,n,ray,base,0.41,27.1)+emission;
    return vec4(haze(c,ray,best.w),best.w);
}

float yardView() {
    if (!rigChanged()) { return 0.0; }
    float travelDistance = length(camera()-authoredEye());
    float turnAngle = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    return smoothstep(0.0,0.61,max(travelDistance,max(turnAngle,abs(rigFov()-1.0))));
}

vec4 dock(vec3 eye, vec3 ray, float limit) {
    vec4 seen = berth(eye,ray,limit);
    float amount = yardView();
    if (amount<=0.0) { return seen; }
    vec4 complete = piers(eye,ray,seen);
    complete = aftYard(eye,ray,complete);
    // A hit at the floor limit must retain that exact depth. Rounding a
    // blended distance inward would discard puddles on shallow pans.
    return vec4(mix(seen.rgb,complete.rgb,amount),complete.w);
}

vec3 lampsAt(vec3 eye, vec3 ray, float limit) {
    vec3 sum = vec3(0.0);
    for (int j = 0; j<7; j++) {
        vec3 p = lamp(float(j))-eye;
        float d = dot(ray,p);
        if (d>limit+0.47 || d<0.1) { continue; }
        vec3 r = p-d*ray;
        float ds = dot(r,r);
        float cone = 0.47+0.019*d;
        float amount = 0.471*exp(-ds/(cone*cone))+4.417*exp(-ds*36.7);
        float skirt = bell((r.x-0.23*r.y)/(0.17+0.29*abs(r.y)));
        skirt *= mix(1.0,exp(-0.27*r.z*r.z),yardView());
        amount += 0.197*skirt*bell((r.y+0.689)*0.637)*rain;
        sum += sodium()*amount*(12.37/(7.311+d));
    }
    float reveal = yardView();
    if (reveal>0.0) {
        vec3 cool = vec3(0.313,0.483,1.07)*(0.61+lamps);
        for (int i = 0; i<2; i++) {
            float side = 2.0*float(i)-1.0;
            for (int j = 0; j<5; j++) {
                vec3 delta = vec3(4.71+12.49*side,10.481-0.47*side,-3.39+17.1*float(j))-eye;
                float d = dot(delta,ray);
                if (d<0.1 || d>limit+0.53) { continue; }
                vec3 h = delta-d*ray;
                float fall = dot(h,h);
                float glow = exp(-fall/(0.51+0.0017*d*d));
                sum += reveal*cool*(0.47*glow+exp(-fall*6.03))*13.7/(11.0+d);
            }
        }
    }
    return sum;
}
float bitt(vec3 p) {
    float r = length(p.xz);
    float body = max(r-0.191+0.029*sin(5.411*p.y),abs(p.y-0.279)-0.271);
    float crown = length(vec2(max(0.0,r-0.123),p.y-0.517))-0.137;
    float footing = max(r-0.29,abs(p.y-0.097)-0.071);
    float fillet = length(vec2(r-0.173,p.y-0.171))-0.057;
    footing = min(footing,fillet);
    vec3 q = abs(p)-vec3(0.391,0.071,0.371);
    float base = length(max(q+vec3(0.013),vec3(0.0)))+min(0.0,max(max(q.x,q.y),q.z)+0.013)-0.013;
    vec2 bolt = abs(p.xz)-vec2(0.291,0.279);
    float pin = max(length(bolt)-0.041,p.y-0.151);
    return min(min(body,crown),min(footing,min(base,pin)));
}
vec4 mooring(vec3 eye, vec3 ray, vec4 hit) {
    vec3 origin = vec3(-1.911,0.0,3.811);
    vec3 o = eye-origin;
    vec3 mid = o-vec3(0.0,0.261,0.0);
    float d = -dot(mid,ray);
    vec3 miss = mid+ray*d;
    if (dot(miss,miss)>0.531 || d>hit.w+0.79) { return hit; }
    d = max(0.0,d-0.739);
    for (int i = 0; i<26; i++) {
        if (d>=hit.w) { break; }
        vec3 p = o+ray*d;
        float h = bitt(p);
        if (h<0.001) {
            vec3 world = p+origin;
            vec2 e = vec2(0.0021,0.0);
            vec3 n = normalize(vec3(bitt(p+e.xyy),bitt(p+e.yxy),bitt(p+e.yyx))-vec3(h)+vec3(0.0000001));
            vec4 m = wash(p.xy+p.zy*vec2(0.471,0.331));
            vec4 s = wash((p.xy+p.zy*vec2(0.471,0.331))*4.619);
            vec3 normal = normalize(n+0.317*(s.xyz-vec3(0.5))+0.123*(m.xyz-vec3(0.5)));
            vec3 r = reflect(ray,normal);
            vec3 rust = mix(vec3(0.041,0.049,0.067),vec3(0.247,0.083,0.029),m.w);
            vec3 c = lightAt(world,normal,ray,rust*(0.49+0.731*s.z),1.17,101.0);
            c += vec3(0.171,0.241,0.319)*smoothstep(0.37,0.731,r.y)*(0.211+0.49*s.x+0.471*s.z);
            float scuff = bell((length(p.xz)-0.211)*29.17);
            c += vec3(0.19,0.113,0.069)*s.w*scuff*(0.31+s.z);
            c += vec3(0.121,0.093,0.081)*s.z*sat(r.z)*(0.291+m.z);
            c += sodium()*(0.171+1.11*m.z)*bell((r.x+0.731)*6.1)*sat(r.y+0.29);
            c += sodium()*2.171*bell((r.y-0.29)*11.1)*smoothstep(0.21,0.91,-r.x);
            return vec4(c,d);
        }
        d += 0.831*h;
    }
    return hit;
}

vec2 rings(vec2 p) {
    vec2 grid = p*2.391;
    vec2 cell = floor(grid);
    vec2 f = fract(grid)-vec2(0.5);
    float id = hashCell(ivec2(cell));
    vec2 v = f-vec2(0.131*sin(27.3*id),0.131*cos(51.1*id));
    float d = length(v);
    float u = fract(7.0*fract(time)+id);
    float wave = (d-u*0.337)*91.7;
    float swell = sin(wave)*bell(wave*0.27)*u*sat(1.0-u);
    return v/max(0.001,d)*swell;
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float depth = min(91.0,eye.y/max(-ray.y,0.0001));
    vec4 hit = dock(eye,ray,depth);
    hit = mooring(eye,ray,hit);
    hit = rigging(ray,hit,0,0.0);
    vec3 c = hit.rgb;
    if (hit.w >= depth && depth < 91.0) {
        vec3 p = eye + depth * ray;
        vec4 s = wash(p.xz * 0.54);
        vec4 m = wash(p.xz * 3.85);
        vec4 grit = wash(p.xz * (vec2(6.3, 3.7)));
        grit.z = mix(grit.z, 0.5, smoothstep(5.0, 25.0, depth));
        // Concrete slab expansion joints + drainage channel pooling puddles near the rail tracks & bollard apron.
        vec2 slabUV = p.xz * vec2(0.55, 0.36);
        vec2 slabEdge = abs(fract(slabUV) - vec2(0.5));
        float joint = smoothstep(0.472, 0.498, max(slabEdge.x, slabEdge.y));
        float railChannel = exp(-sq((p.x - 0.211) * 1.15)) * 0.123 + exp(-sq((p.x - 1.508) * 1.45)) * 0.073;
        float runoff = wash(p.xz*vec2(1.419,0.411)+vec2(m.x*0.33)).x;
        float puddleField = s.x * 0.527 + m.y * 0.117 + runoff * 0.296 + railChannel + 0.267 * (rain - 0.511) - joint * 0.127 + 0.039 * (grit.z-0.5);
        float puddleMask = smoothstep(0.469, 0.512, puddleField);
        float dampRim = smoothstep(0.36, 0.52, puddleField) * (1.0 - puddleMask);

        vec3 concreteN = normalize(vec3(0.11 * (m.x - 0.5) + 0.06 * (grit.x - 0.5), 1.0, 0.09 * (m.y - 0.5) + 0.06 * (grit.y - 0.5)));
        vec3 n = normalize(mix(concreteN, vec3(0.0, 1.0, 0.0), puddleMask));
        vec2 ripple = rings(p.xz);
        n = normalize(n + (0.227 * puddleMask + 0.018 * dampRim) * rain * vec3(ripple.x, 0.0, ripple.y));

        // Wind-driven ripples are coherent across the inlet. Reduce the
        // high frequency gravel reflection outside the drained channel.
        float channel = max(abs(p.x-4.71)-27.0,max(-19.0-p.z,p.z-71.0));
        float inlet = yardView()*smoothstep(-0.39,0.77,channel);
        if (inlet>0.0) {
            float swell = cycle();
            // Cross two long wave trains with a shorter capillary wave.
            // Filter the short train when the footprint stretches offshore.
            float crossSea = sin(dot(p.xz,vec2(1.13,3.71))+swell);
            float chop = cos(dot(p.xz,vec2(-0.57,7.53))-2.0*swell+0.31*crossSea);
            float wind = cos(dot(p.xz,vec2(1.73,29.11))+4.0*swell+chop);
            float attenuation = 1.0-smoothstep(8.7,28.7,depth);
            float slope = 0.0067*crossSea+0.0051*chop+0.0027*wind*attenuation;
            float curl = 0.0039*crossSea-0.0031*chop+0.0017*wind*attenuation;
            vec3 waterN = normalize(vec3(curl,1.0,slope));
            n = normalize(mix(n,waterN,inlet));
        }

        // Keep the waterline and the mirrored cable bins on the same ray.
        vec3 virtualEye = vec3(eye.x, -eye.y, eye.z);
        vec3 ideal = vec3(ray.x, -ray.y, ray.z);
        vec3 delta = reflect(ray, n) - ideal;
        float fade = (1.0 - smoothstep(11.0, 67.0, depth)) * min(1.0, depth * 0.231);
        delta.y = max(-0.531 * ideal.y, delta.y);
        vec3 r = normalize(ideal + fade * delta);
        float cut = eye.y / r.y;
        vec3 source = virtualEye + r * cut + vec3(0.0, 0.0001, 0.0);
        vec4 reflected = dock(source, r, 91.0);
        reflected = mooring(source, r, reflected);
        reflected = rigging(r, reflected, 1, cut);
        vec3 reflection = reflected.rgb + lampsAt(source, r, reflected.w);

        vec3 concCol = vec3(0.077, 0.081, 0.087) * (0.28 + 0.86 * s.y + 0.34 * m.z + 0.22 * grit.z);
        concCol *= (1.0 - 0.42 * joint) * (1.0 - 0.36 * dampRim);
        vec3 stone = lightAt(p, concreteN, ray, concCol, 0.37 + 0.57 * dampRim, 26.0);
        float fresnel = 0.251 + 0.749 * pow(sat(1.0 + ray.y), 2.93);
        float reflAmt = mix(0.089 + 0.217 * dampRim, 0.97, puddleMask) * fresnel;
        c = mix(stone, reflection, sat(reflAmt));

        float gravel = smoothstep(0.49, 0.713, grit.z * 0.55 + m.z * 0.30 + s.y * 0.15);
        c += sodium() * (0.04 + 0.48 * gravel * gravel) * bell((p.x + 1.317) * 1.911) * bell((p.z - 4.11) * 0.431) * (1.0 - puddleMask);
        float anchor = 1.0 - 0.841 * bell(length(p.xz - vec2(-1.911, 3.811)) * 2.171);
        float spill = sat(1.0 - smoothstep(1.83, 3.719, p.x));
        float damp = (0.41+0.517*rain)*bell((p.z-4.571)*0.73);
        float gleam = smoothstep(0.49,0.831,0.79*grit.z+0.491*m.z);
        c += damp*(vec3(0.093,0.141,0.247)+sodium()*bell((p.x+1.411)*1.611))*gleam*(0.73-0.491*puddleMask);
        float scatter = smoothstep(0.279,0.821,0.331*m.z+0.637*grit.z+0.191*s.y);
        // The wet dock stretches each floodlamp along the sightline.
        // Rough aggregate throws off small sharp glints beside the pools.
        float flare = 0.0;
        float cool = 0.0;
        float splinter = (grit.z-0.5)*0.013+(m.z-0.5)*0.037;
        for (int k = 0; k<5; k++) {
            vec3 incident = normalize(lamp(float(k))-p);
            vec3 mirrored = reflect(ray,vec3(0.0,1.0,0.0));
            vec3 err = mirrored-incident;
            float crossFall = bell((err.x+splinter*0.83)*(47.0+39.0*puddleMask));
            float spread = bell(err.y*(7.311+6.71*puddleMask));
            flare += crossFall*spread/(1.0+0.43*float(k));
            cool += bell((err.x+splinter)*7.1)*bell(err.y*2.31);
        }
        float fracture = 0.173+0.827*smoothstep(0.361,0.637,0.413*grit.z+0.531*m.y+0.121*s.x);
        float glint = fracture*mix(0.011+0.297*gravel,0.231+1.53*scatter,puddleMask);
        c += vec3(0.053,0.107,0.199)*scatter*(0.13+0.531*puddleMask)*(0.37+cool);
        c += sodium()*(1.71+2.41*rain)*flare*glint;
        float warped = 0.671*m.z+0.39*grit.y;
        float steel = bell((p.x-0.21)*13.7)+bell((p.x-1.509)*13.7);
        float rim = smoothstep(0.281,0.491,puddleField)*(1.0-puddleMask);
        float fleck = smoothstep(0.61,0.93,warped)*sat(1.17-depth*0.047);
        c += mix(vec3(0.079,0.169,0.313),sodium(),sat(0.31+0.69*cool))*fleck*(0.11+0.71*rim);
        c *= 1.0-0.61*steel;
        float reveal = yardView();
        if (reveal>0.0) {
            // Retain the contact shadow between the keel blocks. Beyond
            // the mitre gate and the quays the slab gives way to open water.
            float beneath = smoothstep(3.0,4.5,p.x)*(1.0-smoothstep(10.0,12.0,p.x));
            beneath *= smoothstep(-10.0,-3.0,p.z)*(1.0-smoothstep(59.0,66.0,p.z));
            float shadow = 1.0-0.79*beneath;
            float revealFloor = max(spill,shadow);
            vec3 slab = c*anchor*revealFloor;
            float openSea = max(abs(p.x-4.71)-27.0,max(-19.0-p.z,p.z-71.0));
            float swell = smoothstep(-0.39,0.77,openSea);
            float t = cycle();
            vec2 tide = p.xz*vec2(0.137,0.411)+0.117*vec2(cos(t),sin(t));
            float cell = wash(tide).z;
            float flecks = wash(tide*3.71+vec2(0.37*sin(t),cell*0.39)).x;
            float wave = (cell-0.5)*0.39+flecks-0.5;
            vec3 surfaceColor = vec3(0.013,0.047,0.099)*(0.37+0.77*cell);
            float sheen = sat(0.39+0.65*sq(1.0+ray.y)+0.29*wave);
            vec3 water = mix(surfaceColor,reflection,sheen);
            float ribbon = bell((fract((p.x+0.47)/2.31+0.5)-0.5+wave*0.17)*4.01);
            water += sodium()*0.37*ribbon*bell((p.z-78.0)*0.041)*smoothstep(0.31,0.91,flecks)*sat(-ray.z);
            vec3 pier = mix(slab,water,swell);
            float mistFade = smoothstep(51.0,91.0,depth);
            vec3 fogged = mix(haze(pier,ray,depth),storm(ray),mistFade);
            c = mix(haze(c*anchor*spill,ray,depth),fogged,reveal);
        } else {
            c = haze(c * anchor * spill, ray, depth);
        }
    }
    return vec4(c+lampsAt(eye,ray,hit.w),hit.w);
}

void main() { fragColor = draw(v_texCoord); }
