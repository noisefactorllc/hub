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
uniform float subsurface;
uniform float glaze;
uniform float spindrift;
uniform float motes;
uniform float focus;
uniform sampler2D iceTex;
uniform sampler2D pathTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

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

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    float a = hashCell(ivec2(i));
    float b = hashCell(ivec2(i + vec2(1.0, 0.0)));
    float c = hashCell(ivec2(i + vec2(0.0, 1.0)));
    float d = hashCell(ivec2(i + vec2(1.0, 1.0)));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), f.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), f.x),
        f.y
    );
}

float fbm4(vec2 q) {
    vec2 p = q;
    float a = 0.50;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2(1.62 * p.x - 1.22 * p.y, 1.22 * p.x + 1.62 * p.y) + vec2(7.13, 4.29);
        a *= 0.50;
    }
    return v;
}

// Periodic Voronoi conchoidal meltwater scallop field: x = cup depth, y = sharp cusp ridge distance
vec2 scallopCellZ(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    float d1 = 4.0;
    float d2 = 4.0;
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            vec2 g = vec2(float(dx), float(dy));
            float cy = wrapMod(i.y + g.y, repY);
            vec2 id = vec2(i.x + g.x, cy);
            vec2 o = vec2(hashCell(ivec2(id)), hashCell(ivec2(id + vec2(17.0, 41.0))));
            vec2 r = g + vec2(0.16) + 0.68 * o - f;
            float d = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
            } else {
                d2 = min(d2, d);
            }
        }
    }
    return vec2(sqrt(d1), sqrt(d2) - sqrt(d1));
}

float caveCenterX(float pz) {
    float a = pz * (TAU / PERIOD_Z);
    return 1.19*sin(2.0*a-0.73)+0.671*cos(a+0.13)-2.91*exp(5.4*(cos(a-3.36)-1.0))+0.81*exp(9.4*(cos(a-4.61)-1.0));
}
float bell(float x) { return exp(-x*x); }


vec3 camera(float t) {
    float bob = 0.033*sin(2.0*t+0.3);
    float z = 1.71+24.0*fract(time)+1.85*(approach-0.5);
    float x = caveCenterX(z)+0.83*(travel-0.5);
    return vec3(x,0.748+0.57*(altitude-0.5)+bob,z+24.0);
}

vec3 viewRay(vec2 uv, float t) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    float z = 1.71+24.0*fract(time)+1.85*(approach-0.5);
    float lift = 0.25+0.073*(altitude-0.5)+0.017*cos(2.0*t);
    float yaw = (caveCenterX(z+7.61)-caveCenterX(z))/7.61-0.087*(travel-0.5);
    vec2 yz = turn(vec2(film.y,0.791),-lift);
    vec2 xz = turn(vec2(film.x,yz.y),-yaw);
    return normalize(vec3(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station(float t) {
    vec3 eye = camera(t);
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5),t));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],1.75);
    }
    return eye;
}
vec3 gaze(vec2 uv, float t) {
    if (!rigChanged()) { return viewRay(uv,t); }
    mat3 axes = level(viewRay(vec2(0.5),t));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5),t),axes[0],axes[1],axes[2]);
}


vec3 grid(vec3 p) {
    return vec3(clamp(p.x*(384.0/16.0)+192.0,0.0,382.999),
                clamp(p.y*48.0,0.0,382.999),wrapMod(p.z*(768.0/24.0),768.0));
}
ivec2 nextZ(ivec2 q) { return ivec2(q.x,(q.y+1)%768); }
vec4 fieldPair(vec3 u) {
    ivec2 a = ivec2(u.yz);
    ivec2 b = ivec2(u.xz);
    return vec4(texelFetch(iceTex,a,0).xy,texelFetch(iceTex,b,0).zw);
}
vec4 shape(vec3 p) {
    vec3 q = grid(p);
    vec3 f = fract(q);
    ivec2 a = ivec2(q.yz);
    ivec2 b = ivec2(q.xz);
    ivec2 c = nextZ(a);
    ivec2 d = nextZ(b);
    ivec2 u = ivec2(1,0);
    vec2 v = mix(mix(texelFetch(iceTex,a,0).xy,texelFetch(iceTex,a+u,0).xy,f.y),
                 mix(texelFetch(iceTex,c,0).xy,texelFetch(iceTex,c+u,0).xy,f.y),f.z);
    vec2 h = mix(mix(texelFetch(iceTex,b,0).zw,texelFetch(iceTex,b+u,0).zw,f.x),
                 mix(texelFetch(iceTex,d,0).zw,texelFetch(iceTex,d+u,0).zw,f.x),f.z);
    return vec4(v,h);
}
// Match the snow line at the lip of the measured ice, then roll it
// into longer drifts. The lengthwise frequencies close over the valley.
float snowCap(vec3 p) {
    float phaseZ = p.z*(TAU/PERIOD_Z);
    float shoulder = smoothstep(7.91,12.3,abs(p.x));
    float crest = 4.93+0.91*sin(0.57*p.x+phaseZ)+0.41*cos(p.x*1.37-3.0*phaseZ);
    crest += 0.81*noise2Z(p.xz*vec2(0.43,0.375),9.0);
    if (shoulder>=1.0) { return crest; }
    return mix(shape(p).w,crest,shoulder);
}

float rangeIce(vec3 eye) {
    return 54.0+max(0.0,eye.y-4.0)*2.8;
}

float mapGlacier(vec3 p) {
    vec4 h = shape(p);
    if (rigChanged() && abs(p.x)>7.91) { return p.y-snowCap(p); }
    return max(p.y-h.w,min(min(p.x-h.x,h.y-p.x),h.z-p.y));
}
vec3 iceNormal(vec3 p) {
    float e = 0.0107;
    vec3 k = vec3(1.0,-1.0,-1.0);
    return normalize(k*mapGlacier(p+k*e)+k.yxy*mapGlacier(p+k.yxy*e)
                    +k.yyx*mapGlacier(p+k.yyx*e)+k.xxx*mapGlacier(p+k.xxx*e));
}



vec3 waterNormal(vec3 p, vec3 ray, float t) {
    float x = abs(p.x-caveCenterX(p.z));
    float a = noise2Z(p.xz*1.25,30.0);
    float b = noise2Z(p.xz*4.25+vec2(a),102.0);
    float strata = noise2Z(p.xz*19.0+vec2(b),456.0);
    float edge = smoothstep(1.41,2.8,x+1.11*(a-0.53)+0.43*(b-0.51));
    float ripple = noise2Z(p.xz*11.0-vec2(0.213*sin(t),0.146*cos(t)),264.0);
    float roughness = 0.0018+0.007*(1.0-glaze)+0.013*edge;
    vec3 n = normalize(vec3(b+0.43*ripple-0.71,1.0/roughness,strata+0.43*a-0.71));
    return n;
}
vec3 waterRay(vec3 ray, vec3 n) {
    vec3 r = reflect(ray,n);
    return normalize(vec3(r.x,max(0.002,r.y),r.z));
}


vec3 sun() { return normalize(vec3(0.37,0.71,0.74)); }
vec3 polarSky(vec3 ray, float t) {
    vec2 uv = ray.xz/max(ray.y,0.18);
    float fog = fbm4(uv*vec2(2.2,5.9)+vec2(0.31*sin(t),0.57*cos(t)));
    vec3 dome = mix(vec3(0.71,0.91,1.18),vec3(0.11,0.29,0.67),smoothstep(0.12,0.59,ray.y));
    dome += vec3(0.29,0.37,0.49)*smoothstep(0.34,0.76,fog);
    return dome+vec3(0.34,0.39,0.46)*pow(sat(dot(ray,sun())),9.91);
}

vec3 shadeIce(vec3 p, vec3 n, vec3 ray, float t, bool crystal) {
    float a = p.z*(TAU/PERIOD_Z);
    float x = p.x-caveCenterX(p.z);
    float arch = 1.0-smoothstep(0.76,2.98,abs(wrapMod(p.z-7.72+6.0,12.0)-6.0));
    if (crystal) {
        float rim = pow(1.0-sat(dot(-ray,n)),1.84);
        float filigree = noise2Z(vec2(114.0*p.x+0.47*p.y,88.0*p.z),2112.0);
        float light = (0.81+0.74*smoothstep(1.41,4.62,p.y))*(0.67+0.43*smoothstep(0.0,0.24,mapGlacier(p)));
        float shine = pow(sat(dot(reflect(ray,n),sun())),23.0);
        return (vec3(0.211,0.389,0.494)+vec3(0.84,1.04,1.21)*(rim+0.67*filigree))*light
               +vec3(0.76,1.13,1.46)*shine*(0.43+glaze);
    }
    // Cracks cut the bands of old snow and air trapped in the flow.
    float z = p.z;
    float melt = noise2Z(vec2(1.54*p.y+0.93*p.x,z*1.375),33.0);
    float corrugation = noise2Z(vec2(4.71*p.y+0.57*p.x,z*3.25),78.0);
    float layer = p.y+0.29*(melt-0.5)+0.061*(corrugation-0.5)+0.26*p.x+0.38*sin(2.0*a+0.49*p.y)+0.13*sin(a+p.y*2.31);
    float seam = noise2Z(vec2(1.83*layer,0.5*z),12.0);
    float strata = noise2Z(vec2(12.8*layer+1.45*seam,z),24.0);
    float ribbon = noise2Z(vec2(61.3*layer+3.6*seam,z*3.75),90.0);
    float fracture = noise2Z(vec2(2.73*p.y-2.14*p.x+0.27*seam,z*2.25+1.17*p.y),54.0);
    float hairline = bell(96.0*(fracture+0.089*strata-0.54));
    float grain = noise2Z(vec2(94.0*layer+43.0*p.x,129.0*z+63.0*p.x),3096.0);
    float speck = smoothstep(0.89,0.996,grain)*smoothstep(0.33,0.83,ribbon);
    vec2 face = vec2((p.y+0.73*p.x)*2.77+0.57*melt,z*2.125+0.86*corrugation);
    vec2 cells = scallopCellZ(face,51.0);
    float cusp = bell(8.0*cells.y)*smoothstep(0.24,0.67,melt);
    float chill = sat(0.135*strata+0.28*seam+0.115*ribbon+0.173*melt+0.28*cells.x+0.107*cusp+0.14*hairline-0.03);
    vec3 normal = normalize(n+vec3(0.077*(strata-0.48),0.064*(ribbon-0.43)+0.13*(cells.x-0.47),0.079*(grain-0.5)+0.136*(cells.y-0.21)));
    float skylight = smoothstep(0.78,4.76,p.y+0.284*abs(x));
    vec4 rock = shape(p);
    float thin = 1.0-smoothstep(-0.091,1.66,rock.w-p.y);
    float sunlit = sat(dot(normal,sun()));
    float gloom = smoothstep(0.12,1.38,p.y);
    float windowIce = arch*bell(0.84*x)*smoothstep(1.43,2.38,p.y);
    float throat = windowIce*(0.41+0.66*sat(-normal.y)+0.41*thin);
    float moraine = (1.0-smoothstep(0.02,0.59,p.y+0.32*seam+0.19*grain))*sat(0.69+fracture);
    vec3 base = mix(vec3(0.001,0.011,0.027),vec3(0.019,0.117,0.195),chill);
    base *= 0.33+0.59*gloom+0.39*sunlit;
    base += vec3(0.106,0.239,0.317)*(hairline*0.06*strata+speck*0.39+0.034*ribbon);
    vec3 scatter = vec3(0.001,0.57,0.77)*throat*(0.23+1.44*sq(chill)+0.21*cusp)*(0.23+1.19*subsurface);
    scatter += vec3(0.026,0.111,0.153)*(0.33+0.94*subsurface)*(skylight+0.42*arch)*chill;
    vec3 refl = reflect(ray,normal);
    float rim = pow(1.0-sat(dot(normal,-ray)),3.72);
    float wet = pow(sat(dot(refl,sun())),39.0);
    float sheen = pow(sat(refl.y*0.706+refl.z*0.708),15.0);
    float gleam = (0.24+0.89*cusp)*(0.81*sheen+0.68*rim)*(0.32+0.94*chill);
    gleam *= smoothstep(0.5,2.4,p.y)*sat(0.5*dot(refl,sun())+0.5);
    float fres = (rim+0.116)*smoothstep(-0.24,0.52,refl.y);
    vec3 glazeLight = vec3(0.47,0.69,0.87)*(0.15+0.77*glaze)*(fres+1.16*wet)*(0.26+0.91*chill);
    vec3 ice = base+scatter+glazeLight+vec3(0.46,0.76,0.97)*gleam*(0.41+glaze);
    // Dot the grooves with glints where the ice wall bends toward a skylight.
    float shine = sq(sat(0.49*normal.y+0.63*normal.z+0.77*rim));
    float facet = smoothstep(0.39,0.86,corrugation+0.27*grain);
    ice += vec3(0.094,0.192,0.26)*shine*facet*glaze;
    ice += vec3(0.016,0.059,0.091)*sq(chill)*smoothstep(0.28,0.66,grain);
    ice = mix(ice,vec3(0.026,0.041,0.063)*(0.16+1.26*grain+0.48*sunlit),moraine);
    float oldSnow = smoothstep(0.32,0.79,0.57*melt+0.62*corrugation+0.27*grain-0.18);
    float welt = 0.73*thin+0.31*skylight+0.073*arch;
    float cover = sat(thin*(0.64+0.41*normal.y)+skylight*(0.91*sat(normal.y)+0.31*oldSnow)+0.05*melt);
    float flange = smoothstep(0.64,0.95,0.54*melt+0.43*seam+0.18*corrugation);
    cover = max(cover,welt*(0.47+flange));
    ice *= (0.73+0.33*grain+0.21*oldSnow)*(0.61+0.63*skylight);
    ice += vec3(0.031,0.052,0.063)*oldSnow*sq(strata)+vec3(0.014,0.097,0.147)*throat;
    float rimSnow = smoothstep(0.179,0.56,normal.y)*smoothstep(2.19,3.11,p.y);
    // Hairline inclusions brighten only along a broken section of the fault.
    float flake = smoothstep(0.54,0.87,0.42*grain+0.62*strata+0.11*chill);
    float crack = hairline*smoothstep(0.25,0.74,seam)*(0.14+0.96*flake);
    float glitter = pow(sat(dot(refl,normalize(vec3(-0.51,0.86,0.31)))),38.0);
    ice += vec3(0.56,0.81,1.0)*(0.38+glaze)*(crack*0.14*smoothstep(0.35,0.8,flake)*(0.25+0.75*sunlit)+(0.21+flake)*(0.73*glitter+0.34*rim));
    float snow = smoothstep(0.18,0.84,cover)*(0.78+0.22*ribbon)*max(rimSnow,0.97*thin);
    vec3 white = vec3(0.69,0.89,1.07)*(0.42+0.24*chill+0.66*sunlit+0.53*thin);
    return mix(ice,white,snow);
}

vec4 cavern(vec3 eye, vec3 ray, float limit, float t, vec4 pathData) {
    float d = abs(pathData.x);
    float nz = sqrt(max(0.0,1.0-dot(pathData.zw,pathData.zw)));
    vec4 ic = vec4(pathData.zw,nz*sign(pathData.y),abs(pathData.y));
    vec3 p = eye+ray*d;
    // The path pass stores its far plane. Allow for rounding when this pass rebuilds it.
    if (d >= limit || (rigChanged() && d >= limit*0.999999)) {
        if (!rigChanged() && ray.y < 0.0 && ic.w >= d) { return vec4(0.0,0.0,0.0,limit); }
        vec3 zenith = polarSky(ray,t);
        if (ic.w < d) { return vec4(mix(zenith,shadeIce(eye+ray*ic.w,ic.xyz,ray,t,true),0.46),ic.w); }
        return vec4(zenith,limit);
    }
    vec3 n = iceNormal(p);
    float chamber = smoothstep(5.13,11.67,d);
    vec3 c = shadeIce(p,n,ray,t,false);
    float gateZ = wrapMod(p.z-7.72+6.0,12.0)-6.0;
    float exposed = smoothstep(1.41,3.87,abs(gateZ));
    float beam = smoothstep(-0.24,0.66,-n.z);
    // Occlusion from the same ice field as the reflected chamber.
    vec3 light = normalize(vec3(-0.61,1.0,-0.347));
    float nearVoid = mapGlacier(p+0.124*light+0.037*n);
    float farVoid = mapGlacier(p+0.677*light+0.041*n);
    float bounce = 0.34+0.66*smoothstep(-0.32,0.58,farVoid);
    float shadow = bounce*(0.49+0.51*smoothstep(-0.057,0.124,nearVoid));
    c *= 0.41+0.86*shadow;
    c += vec3(0.29,0.451,0.67)*sq(exposed)*(0.17+0.89*shadow)*beam*chamber*smoothstep(0.38,1.51,p.y);
    float lateral = smoothstep(0.17,2.73,p.y);
    float driftSnow = noise2Z(vec2(1.91*p.x,1.5*p.z),36.0);
    float rim = smoothstep(0.41,1.71,abs(p.x-caveCenterX(p.z)));
    float ledge = 1.0-smoothstep(0.0,0.21,p.y-driftSnow*0.316);
    vec3 skySnow = vec3(0.69,0.79,0.99)*(0.23+0.47*driftSnow+0.51*sat(n.y)+0.66*sat(dot(n,light)))*(0.32+1.25*shadow);
    float line = p.y+0.27*driftSnow+0.116*sin(1.19*p.x+gateZ*TAU/3.0);
    float gravel = noise2Z(vec2(34.0*p.x+61.0*p.y,p.z*31.75),762.0);
    float band = smoothstep(0.27,0.49,line+0.15*gravel)*(1.0-smoothstep(0.49,0.921,line+0.097*gravel));
    c *= 1.0+chamber*(0.46+0.39*driftSnow);
    c = mix(c,skySnow,chamber*rim*sat(ledge+0.86*lateral*sat(n.y+0.37)+0.36*exposed*beam));
    vec3 shale = vec3(0.019,0.027,0.038)*(0.53+1.56*gravel+0.83*sat(n.y));
    c = mix(c,shale,band*chamber*rim*sat(0.35+0.81*driftSnow));
    // The clear core transmits the actual wall behind it, including
    // the retreating snow line. Rim thickness controls the specular.
    if (ic.w < d) {
        vec3 hit = eye+ray*ic.w;
        vec3 crystal = shadeIce(hit,ic.xyz,ray,t,true);
        float wall = sat(dot(-ray,ic.xyz));
        float f = 0.16+0.64*sq(1.0-wall);
        vec3 glass = c*vec3(0.74,0.91,0.97)+vec3(0.008,0.047,0.061);
        float joinIce = smoothstep(0.0,0.12,mapGlacier(hit));
        return vec4(mix(c,mix(glass,crystal,f),joinIce),ic.w);
    }
    return vec4(c,d);
}
// Scatter along the channel before the last bend leaves the trace.
// Keep clear sky above the rim even when the ray leaves the volume.
vec3 distanceIce(vec3 c, float depth, float y) {
    float haze = smoothstep(24.0,53.0,depth)*(1.0-smoothstep(4.1,7.39,y));
    return mix(c,vec3(0.13,0.246,0.363),haze);
}

vec3 channel(vec3 p, vec3 ray, float t, vec4 refl, vec3 n, vec3 bounce) {
    float x = abs(p.x-caveCenterX(p.z));
    float a = noise2Z(p.xz*1.25,30.0);
    float b = noise2Z(p.xz*4.25+vec2(a),102.0);
    float strata = noise2Z(p.xz*19.0+vec2(b),456.0);
    float frost = noise2Z(p.xz*92.0,2208.0);
    float edge = smoothstep(1.41,2.8,x+1.11*(a-0.53)+0.43*(b-0.51));
    vec2 chip = scallopCellZ(p.xz*vec2(0.91,0.75)+vec2(0.371*a-0.16*b,0.41*a+0.09*b),18.0);
    float seam = 1.0-smoothstep(0.003,0.012,abs(chip.y-0.021*b));
    vec3 ice = mix(vec3(0.008,0.055,0.086),vec3(0.053,0.173,0.24),a*0.45+strata*0.41);
    ice += vec3(0.24,0.41,0.53)*(seam*0.062+0.084*frost);
    float grazing = pow(1.0-sat(dot(n,-ray)),3.6);
    float film = (0.314+0.529*grazing)*(0.48+0.67*glaze);
    vec3 reflected = distanceIce(refl.rgb,refl.w,bounce.y*refl.w);
    reflected = reflected/(vec3(1.0)+reflected*0.48);
    vec3 c = mix(ice,reflected,film);
    float snow = edge*smoothstep(0.35,0.816,b*0.65+a*0.23+0.27*frost);
    return mix(c,vec3(0.293,0.438,0.627)*(0.32+0.61*b+0.41*frost),snow);
}

// Beyond the shelf, layer ridges by angular height. Keep cloud
// perspective above the horizon and snow in the air below it.
vec3 divideLight(vec3 ray, float t) {
    vec2 view = ray.xz/max(length(ray.xz),0.001);
    // A curved cloud deck foreshortens continuously into the haze.
    float y = max(0.0,ray.y);
    float reach = 2.0/(y+sqrt(y*y+0.047));
    vec2 q = ray.xz*reach;
    float vapour = fbm4(q*vec2(1.41,3.71)+vec2(0.31*sin(t),0.57*cos(t)));
    vec3 c = mix(vec3(0.67,0.845,1.11),vec3(0.11,0.29,0.67),smoothstep(0.0,0.61,y));
    c += vec3(0.29,0.37,0.49)*smoothstep(0.29,0.78,vapour);
    c += vec3(0.34,0.39,0.46)*pow(sat(dot(ray,sun())),9.91);
    c = mix(vec3(0.824,1.02,1.24),c,smoothstep(0.0,0.19,y));
    if (ray.y>0.244 || ray.y < -0.48) { return c; }
    vec2 slope = vec2(-view.y,view.x);
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        vec2 site = view*(6.6+4.1*k)+vec2(14.73*k,0.47*k);
        float peak = fbm4(site);
        float crest = 0.228*peak+0.052*abs(noise2(site*3.77)-0.61)-0.073*k-0.021;
        float basin = crest-ray.y;
        if (basin < -0.003 || basin>0.241) { continue; }
        vec2 rockSite = site+7.5*basin*slope;
        float strata = fbm4(rockSite*2.84+vec2(7.0,1.0)*basin);
        float face = noise2(rockSite+slope*0.12)-noise2(rockSite-slope*0.12);
        float rime = smoothstep(0.22,0.61,strata+face-1.23*basin);
        vec3 rock = mix(vec3(0.154,0.262,0.418),vec3(0.91,1.132,1.543),rime);
        float veil = (0.367+0.174*k)*(1.0-smoothstep(0.017,0.211,basin));
        c = mix(c,rock,veil*smoothstep(-0.0017,0.0023,basin));
    }
    return c;
}

vec4 draw(vec2 uv) {
    float t = TAU*fract(time);
    vec3 eye = station(t);
    vec3 ray = gaze(uv,t);
    float floorT = eye.y/max(0.00001,-ray.y);
    if (rigChanged() && eye.y<=0.0) { floorT = rangeIce(eye); }
    ivec2 dims = ivec2(textureSize(pathTex,0));
    vec4 pathData = texelFetch(pathTex,clamp(ivec2(uv*vec2(dims)),ivec2(0),dims-ivec2(1)),0);
    if (rigChanged() && (pathData.x==0.0 || pathData.x>=rangeIce(eye)*0.999999) &&
        (eye.y<=0.0 || mapGlacier(eye)<0.0)) {
        // Light transmitted through the shelf dies away at grazing
        // incidence. A ray trapped in ice sees only its deep blue strata.
        vec3 nearIce = eye+ray*2.9;
        float bed = fbm4(vec2(nearIce.x+0.31*nearIce.y,2.4*nearIce.y+0.27*sin(nearIce.z*(TAU/PERIOD_Z))));
        float rift = noise2Z(vec2(nearIce.x-3.7*nearIce.y+bed,nearIce.z*0.5),12.0);
        float band = sin(37.0*nearIce.y+rift*4.6+bed*8.0);
        vec3 deep = vec3(0.012,0.052,0.091)*(0.37+bed+0.48*rift+0.12*band);
        if (pathData.x==0.0) { return vec4(deep,0.0); }
        float elevation = (ray.y-0.095)*(4.0+max(0.0,eye.y));
        float through = smoothstep(0.0,1.67,elevation)*(0.71+0.29*bed);
        return vec4(mix(deep,divideLight(ray,t),through),pathData.x);
    }
    vec3 start = eye;
    vec3 dir = ray;
    vec3 n = vec3(0.0,1.0,0.0);
    float stop = min(rangeIce(eye),floorT);
    if (pathData.x < 0.0) {
        vec3 p = eye+ray*floorT;
        start = p+vec3(0.0,0.00043,0.0);
        n = waterNormal(p,ray,t);
        dir = waterRay(ray,n);
        stop = 54.0;
    }
    vec4 shot = cavern(start,dir,stop,t,pathData);
    vec3 col = shot.rgb;
    float d = shot.a;
    if (pathData.x < 0.0) {
        d = floorT;
        col = channel(eye+ray*d,ray,t,shot,n,dir);
    }
    col = distanceIce(col,d,eye.y+ray.y*d);
    float scatter = 1.0-exp(-max(0.0,d-3.21)*(0.009+0.016*spindrift));
    vec3 fog = mix(vec3(0.139,0.246,0.336),vec3(0.43,0.67,0.92),sat(ray.y*1.56+0.23));
    float beam = 0.0;
    for (int i = 0; i < 6; i++) {
        float s = (float(i)+0.57)*min(d,17.6)/6.0;
        vec3 u = eye+s*ray;
        float z = wrapMod(u.z-7.72+6.0,12.0)-6.0;
        float width = smoothstep(1.61,3.31,abs(z));
        float steam = noise2Z(vec2(u.x-u.y*0.451+0.47*sin(t),1.25*u.z),30.0);
        beam += width*bell(0.89*(u.x-0.31*u.y))*steam;
    }
    vec3 air = fog*scatter+vec3(0.324,0.601,0.812)*beam*min(1.0,d*0.084)*spindrift*0.039;
    if (rigChanged() && eye.y>4.0 && d>0.51*rangeIce(eye)) {
        float distanceHaze = smoothstep(0.0,9.0,eye.y-4.0)*smoothstep(0.51,1.0,d/rangeIce(eye));
        air += distanceHaze*(divideLight(ray,t)-col*(1.0-0.58*scatter)-air);
    }
    return vec4(max(col*(1.0-0.58*scatter)+air,vec3(0.0)),d);
}

void main() { fragColor = draw(v_texCoord); }
