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
uniform float eruption;
uniform float wind;
uniform float charge;
uniform float river;
uniform float shimmer;
uniform float embers;
uniform sampler2D basinTex;
uniform sampler2D crestTex;
uniform sampler2D prefixTex;
uniform sampler2D silhouetteTex;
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

bool moved;
float lensRatio;
vec3 rimOrigin;
float sweep;
vec3 observer;

float openArc() {
    if (!moved) { return 0.0; }
    float moveBy = length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(lensRatio-1.0));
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

float fbm(vec2 p) {
    vec2 q = p;
    float a = 0.52;
    float h = 0.0;
    for (int i = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2(3.75);
        a *= 0.5;
    }
    return h;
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

float lineDist(vec2 p, vec2 a, vec2 b) {
    vec2 v = b-a;
    return length(p-a-v*sat(dot(p-a,v)/max(1e-9,dot(v,v))));
}

float ink(float d, float aa) {
    return 1.0-smoothstep(-aa,aa,d);
}

float glow(float r, float s) {
    return 1.0/(1.0+sq(r/s));
}

float scaleView() {
    return max(1.0/resolution.y,1.12/resolution.x);
}

vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
}

vec2 summit(vec2 pixel) {
    float lens = 1.0;
    if (moved) { lens = lensRatio; }
    return view(pixel)*lens/(0.85+0.34*approach)+vec2(0.279*(travel-0.5),0.091*(altitude-0.5)+0.076);
}
float blast(float t) {
    return 0.31+0.39*eruption+0.45*sq(sq(0.5+0.5*cos(3.0*t-0.24)));
}

vec3 rimEye() {
    float phase = 6.28318530718*fract(time);
    return vec3(0.178*(travel-0.5)+0.026*sin(phase),0.244+0.057*(altitude-0.5),0.147*(approach-0.5));
}
vec3 station() {
    if (!moved) { return rimOrigin; }
    return rigOrigin(rimOrigin,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.0);
}
// One depth coordinate serves both the vent plane and the full panorama.
float depthAxis(vec3 d,float turn) {
    return mix(max(0.0001,d.z),max(0.00001,length(d.xz)),turn);
}
float distanceScale(vec3 eye) {
    return 1.0+max(0.0,eye.y-0.4)*2.5;
}
vec3 horizonGrid(float turn) {
    vec3 baseEye = rimOrigin;
    float k = mix(1.0/(1.0-baseEye.z),0.001,turn);
    float spread = mix(1.0,3.14159265359/atan(703.5*k/493.0,1.0),turn);
    return vec3(baseEye.x*(1.0-turn),k,spread);
}
vec2 radialRay(float x,float turn) {
    vec3 chart = horizonGrid(turn);
    float phi = atan((x-chart.x)*chart.y,1.0)*chart.z;
    return vec2(sin(phi),cos(phi));
}

vec3 ventRay(vec2 film) {
    vec3 local = normalize(vec3(film,1.0)-rimOrigin);
    if (!moved) { return local; }
    return rigDirection(local,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Crack moving lava rafts along their Voronoi boundaries. Wrapping
// cell identities downstream keeps the flow continuous on every cycle.
float rafts(vec2 q) {
    vec2 cell = floor(q);
    vec2 st = fract(q);
    float first = 9.0;
    float second = 9.0;
    for (int i = 0; i<9; i++) {
        vec2 o = vec2(float(i%3),float(i/3))-vec2(1.0);
        vec2 id = cell+o;
        id.y = 4.0*fract(id.y*0.25);
        vec2 jitter = vec2(hashCell(ivec2(id)),hashCell(ivec2(id+vec2(0.0,239.0))));
        vec2 u = o+vec2(0.07)+0.86*jitter-st;
        float d = dot(u,u);
        second = min(second,max(first,d));
        first = min(first,d);
    }
    return sqrt(second)-sqrt(first);
}
vec3 clinker(vec3 point, vec3 n, vec4 data, float t, float power) {
    vec2 q = point.xz+vec2(0.21,0.77)*point.y;
    float z = point.z;
    float radius = length(point.xz-vec2(0.0,1.0));
    float cooled = noise2(q*137.0);
    float rock = fbm(q*241.0+vec2(1.23*cooled));
    float grit = noise2(q*711.0);
    float fleck = noise2(q*vec2(1231.0,941.0));
    vec3 eye = observer;
    float px = (z-eye.z)*scaleView()/((1.0-rimOrigin.z)*(0.85+0.34*approach));
    if (moved) {
        float pitch = lensRatio*scaleView()/((1.0-rimOrigin.z)*(0.85+0.34*approach));
        px = mix(px,length(eye-point)*pitch,sweep);
    }
    float footprint = px/max(0.24,abs(dot(n,normalize(eye-point))));
    grit = mix(grit,0.5,smoothstep(0.37,1.47,711.0*footprint));
    fleck = mix(fleck,0.5,smoothstep(0.31,1.27,1231.0*footprint));
    rock = mix(rock,0.51,0.71*smoothstep(0.43,1.36,241.0*footprint));
    float crust = 0.521*rock+0.264*grit+0.215*fleck;
    vec3 normal = normalize(n+vec3(crust-0.61,0.196*(fleck-0.41),grit-0.57)*0.891);
    float key = sat(dot(normal,vec3(0.461,0.774,-0.421)));
    float rim = sat(dot(normal,vec3(0.271,0.519,0.81)));
    float flake = sq(sat(1.0-abs(2.0*rock-1.0)));
    float albedo = (0.039+0.961*sq(data.z))*(0.37+1.46*crust);
    vec3 shade = vec3(0.019,0.023,0.041)*albedo*(0.142+key+0.71*rim);
    shade += vec3(0.041,0.056,0.081)*sq(sq(key))*sq(crust)*flake;
    float band = z;
    if (moved) { band = mix(z,1.0-radius,sweep); }
    if (band<0.521) {
        float view = 1.0-smoothstep(0.31,0.496,band);
        float edge = sat(0.091+2.191*(crust-0.37));
        float hard = sq(sq(sat(dot(normal,vec3(0.473,0.781,0.402)))));
        // The folded glassy faces pick up the vent at grazing angles.
        vec3 toEye = normalize(eye-point);
        vec3 source = normalize(vec3(0.0,0.141,1.0)-point);
        vec3 halfRay = normalize(source+toEye);
        float incidence = sat(dot(normal,source));
        float fresnel = sq(1.0-sat(dot(normal,toEye)));
        float facet = sq(sq(sq(sat(dot(normal,halfRay)))));
        float gloss = mix(facet*facet,sq(facet*facet),sat(0.37+flake-0.73*grit));
        vec3 basalt = vec3(0.031,0.042,0.069)*(0.39+0.79*key)*sq(data.z)*edge;
        basalt += vec3(0.217,0.291,0.427)*sq(hard)*sq(edge)*sq(grit);
        basalt += vec3(0.411,0.093,0.017)*power*incidence*gloss*(0.31+fresnel)*edge;
        shade = mix(shade,basalt,view);
    }
    float lava = data.y;
    float hot = glow(data.w,0.039);
    float spray = 1.0-smoothstep(0.029,0.141,radius);
    shade += vec3(0.311,0.029,0.014)*pow(sat(1.0-radius*3.1),2.0)*power*sq(rock);
    shade += vec3(0.031,0.006,0.001)*hot*sq(crust)*river*smoothstep(0.0,0.091,1.0-z);
    if (lava>0.002) {
        float progression = 4.0*fract(time);
        vec2 bed = vec2(data.w*63.7,point.z*21.0+progression);
        float fold = sin(bed.y*3.14159265+2.47*cooled+bed.x*4.16);
        float face = rafts(bed+vec2(0.43*fold+0.83*cooled,0.417*cooled+0.29*crust));
        float fissure = glow(face,0.023+0.041*river)+0.67*glow(lava-0.43,0.147);
        float skin = 1.0-smoothstep(0.081,0.201,face-0.174*cooled+0.071*fold);
        float pulse = 0.561+0.439*sin(39.0*z+3.0*t+3.71*cooled);
        float heat = lava*(0.37+0.719*river)*(0.061+0.18*skin+1.351*fissure)*(0.641+0.491*pulse);
        shade += vec3(2.89,0.213,0.009)*heat+vec3(1.297,0.91,0.133)*sq(heat);
    }
    float haze = smoothstep(0.36,1.93,mix(z,length(point-eye)/distanceScale(eye),sweep));
    shade = mix(shade,vec3(0.008,0.011,0.024)*(0.86+0.341*cooled),0.91*haze);
    shade += vec3(0.754,0.073,0.027)*spray*power*(0.269+crust);
    return shade;
}
float rangeAt(float row) {
    float u = row/447.0;
    return 0.131+0.45*u+1.284*u*u;
}
float sectionDepth(float row) {
    float origin = rimOrigin.z;
    float distant = rangeAt(max(0.0,row));
    if (row<0.0) { distant = mix(origin+0.00001,0.131,(row+64.0)/64.0); }
    return origin+(distant-origin)*distanceScale(observer);
}

vec2 sheet(vec2 film) {
    if (!moved) { return film; }
    float turn = sweep;
    vec3 ray = ventRay(film);
    vec3 chart = horizonGrid(turn);
    float az = 0.0;
    if (dot(ray.xz,ray.xz)>0.000000001) { az = atan(ray.x,ray.z); }
    float x = chart.x+tan(clamp(az/chart.z,-1.51,1.51))/chart.y;
    return vec2(x,observer.y+ray.y*(1.0-rimOrigin.z)/depthAxis(ray,turn));
}
vec3 ashVeil(vec2 p, float t) {
    float chop = fbm(p*vec2(3.39,9.74)+unit(t)*0.263);
    // The ash veil shears up over the distant ridges.
    float loft = fbm(p*vec2(6.19,7.41)+0.211*unit(t));
    float driftY = 0.029*(loft-0.5)+0.017*sin(3.07*p.x+1.3*chop);
    vec2 streak = vec2(4.31*p.x,26.71*(p.y+driftY))+vec2(1.13*chop,1.31*chop);
    float cirrus = fbm(streak+unit(t)*0.13);
    float h = p.y-0.117+0.69*driftY+0.031*(chop-0.5)+0.0027*sin(9.0*p.x);
    vec3 sky = mix(vec3(0.091,0.141,0.279),vec3(0.016,0.032,0.079),smoothstep(0.01,0.437,h));
    float mist = 0.43+0.69*smoothstep(0.341,0.749,cirrus+0.16*chop);
    sky = sky*mist+vec3(0.186,0.221,0.313)*glow(h,0.071)*sq(cirrus);
    sky += vec3(0.342,0.247,0.143)*glow(h-0.017,0.043)*sq(cirrus);
    return sky;
}

vec3 skyColor(vec2 screen, float t) {
    vec2 p = screen+vec2(-0.121*(travel-0.5),0.0);
    float wrap = 0.0;
    float overhead = 0.0;
    vec2 pole = vec2(0.0);
    if (moved) {
        vec2 radial = radialRay(screen.x,sweep);
        float elevation = atan(screen.y-observer.y,1.0-rimOrigin.z);
        vec2 arc = vec2(atan(radial.x,radial.y),0.244+screen.y-observer.y);
        overhead = smoothstep(0.66,0.93,elevation)*sweep;
        if (overhead>0.0) {
            pole = radial*(cos(elevation)/(0.3+sin(elevation)))*vec2(1.5,0.62)+vec2(7.3,3.1);
        }
        wrap = 0.5*smoothstep(2.87,3.14159265,abs(arc.x));
        p = mix(p,arc,sweep);
    }
    // Crossfade radiance. Interpolating coordinates folds the cloud sheet at the pole.
    vec3 sky = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<3; i++) {
        vec2 place = p;
        float share = 1.0;
        if (i==1) {
            place = p-vec2(sign(p.x)*6.28318530718*sweep,0.0);
            share = wrap;
        } else if (i==2) {
            place = pole;
            share = overhead;
        }
        if (share>0.0) {
            vec3 veil = ashVeil(place,t);
            if (i>0) { veil = mix(sky,veil,share); }
            sky = veil;
        }
    }
    for (int j = 0; j<3; j++) {
        float k = float(j);
        float x = clamp(screen.x*493.0+703.5,0.0,1406.99);
        vec2 horizon = mix(texelFetch(silhouetteTex,ivec2(int(x),j),0).xy,texelFetch(silhouetteTex,ivec2(int(x)+1,j),0).xy,fract(x));
        float peak = horizon.x;
        float jag = horizon.y;
        vec3 rock = vec3(0.033,0.049,0.097)*(1.36-0.48*k)*(0.76+0.47*jag);
        sky = mix(sky,rock,ink(p.y-peak,0.0039));
    }
    return sky;
}
// Height is stored in vent-centred projection. Recover the local
// world-space tangent using a pair of adjacent profile samples.
vec3 terrainPoint(vec3 eye, float i, float j, float elevation) {
    if (moved) {
        float z = sectionDepth(j);
        float dz = z-rimOrigin.z;
        vec2 axis = radialRay((i-703.5)/493.0,sweep);
        vec2 plan = eye.xz+axis*(dz/depthAxis(vec3(axis.x,0.0,axis.y),sweep));
        return vec3(plan.x,eye.y+(elevation-eye.y)*dz/(1.0-rimOrigin.z),plan.y);
    }
    float z = rangeAt(j);
    float blend = (z-eye.z)/(1.0-rimOrigin.z);
    return vec3(mix(eye.xy,vec2((i-703.5)/493.0,elevation),blend),z);
}
vec4 terrain(vec2 p, float t, float power) {
    vec3 eye = observer;
    float x = clamp(p.x*493.0+703.5,1.0,1405.99);
    int col = int(x);
    float f = fract(x);
    if (p.y<0.371 || moved) {
        int start = 0;
        int stop = 32;
        for (int i = 0; i<5; i++) {
            if (start>=stop) { break; }
            int mid = (start+stop)/2;
            vec4 l = texelFetch(prefixTex,ivec2(col,mid/4),0);
            vec4 r = texelFetch(prefixTex,ivec2(col+1,mid/4),0);
            if (mix(l[mid%4],r[mid%4],f)<p.y) { start = mid+1; }
            else { stop = mid; }
        }
        // Find the crest first, then shade it once outside the loops.
        int row = -1;
        vec4 lo = vec4(0.0);
        vec4 hi = vec4(0.0);
        vec4 data = vec4(0.0);
        for (int j = start; j<32 && row<0; j++) {
            vec4 a = texelFetch(crestTex,ivec2(col,j),0);
            vec4 b = texelFetch(crestTex,ivec2(col+1,j),0);
            vec4 line = mix(a,b,f)-vec4(p.y);
            if (max(max(line.x,line.y),max(line.z,line.w))>=0.0) {
                for (int k = resolution.x<0.0 ? 1 : 0; k<16 && row<0; k++) {
                    if (line[k/4]>=0.0) {
                        lo = texelFetch(basinTex,ivec2(col,j*16+k),0);
                        hi = texelFetch(basinTex,ivec2(col+1,j*16+k),0);
                        data = mix(lo,hi,f);
                        if (data.x>=p.y) { row = j*16+k; }
                    }
                }
            }
        }
        if (row>=0) {
            if (row==0 && moved && data.x>=eye.y) { return vec4(0.001,0.001,0.002,-1.0); }
            int prev = max(row-1,64);
            if (moved) { prev = max(row-1,0); }
            vec4 l = texelFetch(basinTex,ivec2(col,prev),0);
            vec4 r = texelFetch(basinTex,ivec2(col+1,prev),0);
            vec4 old = mix(l,r,f);
            float u = sat((p.y-old.x)/max(data.x-old.x,0.0000001));
            if (moved) {
                // A linear height segment is hyperbolic in projected elevation.
                float a0 = sectionDepth(float(prev)-64.0)-rimOrigin.z;
                float a1 = sectionDepth(float(row)-64.0)-rimOrigin.z;
                float along = u*a0/max(0.000001,mix(a1,a0,u));
                u = mix(u,along,sweep);
            }
            vec4 surface = mix(old,data,u);
            float y = max(-64.0,float(row)-65.0+u);
            vec3 point = terrainPoint(eye,x,y,p.y);
            vec3 side = terrainPoint(eye,x,float(row)-64.0,data.x)-terrainPoint(eye,x,float(prev)-64.0,old.x);
            vec3 east = vec3((point.z-eye.z)/((1.0-rimOrigin.z)*493.0),mix(r.x-l.x,hi.x-lo.x,u)*(point.z-eye.z)/(1.0-rimOrigin.z),0.0);
            if (moved) {
                float rise = mix(r.x-l.x,hi.x-lo.x,u);
                east = terrainPoint(eye,x+0.5,y,p.y+0.5*rise)-terrainPoint(eye,x-0.5,y,p.y-0.5*rise);
            }
            vec3 n = normalize(cross(side,east)+vec3(0.0,0.000000001,0.0));
            vec3 shade = clinker(point,n,surface,t,power);
            if (moved) { return vec4(shade,sectionDepth(y)); }
            return vec4(shade,point.z);
        }
    }
    float farZ = 2.3;
    if (moved) { farZ = max(farZ,2.3*distanceScale(eye)); }
    return vec4(skyColor(p,t),farZ);
}

// The alpha channel carries the first rock hit to the ash integrator.

vec4 draw(vec2 pixel) {
    moved = rigChanged();
    lensRatio = rigFov();
    rimOrigin = rimEye();
    sweep = openArc();
    observer = station();
    vec2 film = summit(pixel);
    vec2 p = sheet(film);
    float t = 6.2831853*fract(time);
    float power = blast(t);
    float x = clamp(p.x*493.0+703.5,1.0,1405.99);
    float l = texelFetch(prefixTex,ivec2(int(x),7),0).w;
    float r = texelFetch(prefixTex,ivec2(int(x)+1,7),0).w;
    float dist = p.y-mix(l,r,fract(x));
    float aa = scaleView()/(0.85+0.34*approach);
    if (moved) { aa *= lensRatio; }
    // The three samples of an edge take the same call. Direct3D would write
    // out a loop whose length it knows.
    bool edge = abs(dist)<aa+abs(r-l);
    vec4 nearHit = vec4(0.0);
    vec3 beside = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<3; i++) {
        vec2 place = p;
        if (i>0) { place = sheet(film+aa*(3.0-2.0*float(i))*vec2(0.227,0.394)); }
        vec4 hit = terrain(place,t,power);
        if (i>0) {
            beside += hit.rgb;
        } else {
            nearHit = hit;
            if (hit.a<0.0 || !edge) { break; }
        }
    }
    if (edge && nearHit.a>=0.0) { nearHit = vec4((beside+nearHit.rgb)*0.33333333,nearHit.a); }
    return nearHit;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
