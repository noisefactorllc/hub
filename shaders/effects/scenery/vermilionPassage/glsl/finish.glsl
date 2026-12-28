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
uniform float solar;
uniform float mist;
uniform float torrent;
uniform float breeze;
uniform float flock;
uniform float petals;
uniform float focus;
uniform float ink;
uniform float grain;
uniform sampler2D printTex;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Keep the paper fibres and the silhouettes in register on both backends.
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

float strata(vec2 origin) {
    vec2 p = origin;
    float v = 0.0;
    float a = 0.52;
    for (int i = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float scaleFactor() {
    return max(1.0,1.14*resolution.y/resolution.x);
}

vec2 sheet(vec2 pixel) {
    return (pixel-0.5*resolution)*(scaleFactor()/resolution.y);
}

float river() {
    return -0.291-0.073*(altitude-0.5);
}

float stroke(float d, float r, float aa) {
    return 1.0-smoothstep(r-aa,r+aa,d);
}

float twig(vec2 p, vec2 a, vec2 b, float ra, float rb, float aa) {
    vec2 ax = b-a;
    float t = clamp(dot(p-a,ax)/dot(ax,ax),0.0,1.0);
    return stroke(length(p-a-t*ax),mix(ra,rb,t),aa);
}

// Each broad bough forks into branchlets. A low, uneven crown of needles
// grows at the tips. The lighter marks follow the grain of the bent trunk.
float trunk(float y, float seed, float phase) {
    float bend = 0.24*sin(35.0*seed);
    float sway = 0.057*breeze*sin(phase*3.0+seed*6.0);
    return bend*y+0.055*sin(y*8.0+seed*7.0)+0.012*sin(y*27.0+seed*5.0)+sway*y*y;
}

float pad(vec2 q, float span, float aa) {
    vec2 v = q/vec2(span,span*0.52);
    if (abs(v.x)>1.41 || abs(v.y)>1.32) { return 0.0; }
    float front = 0.435+0.119*cos(9.0*v.x)+0.071*cos(20.0*v.x+1.4);
    float canopy = length(vec2(v.x,v.y-front*0.43));
    float dry = noise2(v*vec2(17.0,10.0));
    float fine = noise2(v*vec2(53.0,34.0));
    float edge = canopy+0.241*(dry-0.5)+0.105*(fine-0.5);
    float mass = min(front+0.49,0.91);
    float clipY = smoothstep(-0.46,-0.20,v.y+0.37*(fine-0.5));
    return stroke(edge,mass,aa/span)*clipY;
}

float pine(vec2 p, float seed, float phase, float aa) {
    if (p.y < -0.04 || p.y>1.19 || abs(p.x)>0.86) { return 0.0; }
    float x = trunk(p.y,seed,phase);
    float width = 0.037*(1.0-p.y)+0.004;
    float tree = stroke(abs(p.x-x),width,aa)*stroke(p.y,1.0,aa);
    if (tree>0.0) {
        float bark = noise2(vec2((p.x-x)*373.0,p.y*11.0));
        tree *= 1.0-0.22*smoothstep(0.64,0.91,bark);
    }
    for (int i = 0; i<8; i++) {
        float k = float(i);
        float rnd = hashCell(ivec2(vec2(k,seed*322.0)));
        float h = 0.24+0.098*k+0.055*(rnd-0.5);
        if (p.y<h-0.21 || p.y>h+0.27) { continue; }
        float d = 1.0-4.0*fract(0.5*k);
        if (seed<0.43) { d = -d; }
        float len = (0.081+0.48*(1.0-h))*(0.74+0.61*rnd);
        float lift = 0.03+0.069*sin(k*7.5+seed*24.0)+0.027*breeze*sin(phase*3.0+11.0*seed+h);
        vec2 q = vec2((p.x-trunk(h,seed,phase))*d,p.y-h);
        // Exclude points beyond the widest needle pad and the twig base.
        if (q.x < -0.104-aa || q.x>len+0.23*len+0.104+aa) { continue; }
        vec2 rootJoint = vec2(0.0);
        vec2 elbow = vec2(0.42*len,lift*0.74+0.026);
        vec2 tip = vec2(len,lift);
        vec2 fork = vec2(len*0.61,lift+0.071);
        float w = 0.0034+0.026*len;
        vec2 bA[3] = vec2[3](rootJoint,elbow,elbow);
        vec2 bB[3] = vec2[3](elbow,tip,fork);
        vec2 bR[3] = vec2[3](vec2(w,0.62*w),vec2(w*0.65,0.002),vec2(w*0.48,0.0015));
        vec2 pC[3] = vec2[3](tip,fork,elbow);
        float pS[3] = float[3](0.073+0.16*len,0.04+0.15*len,0.031+0.11*len);
        for (int bi = 0; bi<3; bi++) {
            tree = max(tree,twig(q,bA[bi],bB[bi],bR[bi].x,bR[bi].y,aa));
            tree = max(tree,pad(q-pC[bi],pS[bi],aa));
        }
    }
    vec2 crown = vec2(trunk(1.0,seed,phase),1.0);
    tree = max(tree,pad(p-crown,0.121,aa));
    return tree;
}
// Layered planes of warm granite. A single broken outline encloses
// the lighter top facet, iron seams and dark contact wash.
vec3 boulder(vec3 paper, vec2 p, vec2 pos, vec2 scale, float seed, float aa) {
    vec2 q = (p-pos)/scale;
    if (abs(q.x)>1.331 || abs(q.y)>1.331) { return paper; }
    vec2 v = q;
    v.x += (0.211-0.431*seed)*q.y;
    float f = strata(v*3.13+vec2(13.7*seed));
    float n = noise2(v*17.71);
    float h = max(abs(v.x)*0.931+0.149*abs(v.y),abs(v.y)+0.171*abs(v.x));
    float d = max(h,0.771*abs(v.x-0.119)+0.73*abs(v.y));
    d += 0.231*(f-0.47)+0.037*(n-0.51)-0.947;
    float px = aa/scale.y;
    float crack = abs(v.x+0.317*v.y+0.379*seed+0.317*f-0.31);
    float ridge = q.y+0.217*q.x-0.119+0.541*(f-0.49);
    vec3 stone = mix(vec3(0.229,0.237,0.199),vec3(0.763,0.671,0.547),smoothstep(-0.611,0.371,ridge));
    stone *= 0.711+0.417*f+0.177*n;
    stone = mix(stone,vec3(0.231,0.307,0.133),smoothstep(0.73,1.11,n+0.71*ridge)*0.81);
    float shadow = stroke(crack,0.011,px)*smoothstep(-0.27,0.19,ridge);
    float joinLine = stroke(abs(ridge),0.023,px)*smoothstep(0.17,0.61,f);
    stone *= (1.0-0.591*shadow)*(1.0-0.311*joinLine);
    vec3 c = mix(paper,vec3(0.147,0.131,0.103),stroke(d,0.037,px));
    c = mix(c,stone,stroke(d,-0.031,px));
    return c;
}
vec3 blades(vec3 paper, vec2 p, float seed, float phase, float px) {
    if (abs(p.x)>0.047 || p.y<0.0 || p.y>0.069) { return paper; }
    float lean = 0.157*breeze*sin(phase*3.0+seed);
    float mass = 0.0;
    for (int i = 0; i<9; i++) {
        float id = float(i);
        float a = (id-4.0)/4.0;
        float rand = hashCell(ivec2(vec2(id,seed)));
        float lengthY = 0.017+0.037*(1.0-a*a)*(0.57+0.431*rand);
        float v = p.y/lengthY;
        if (v>=1.0) { continue; }
        float x = 0.043*lean*v*v+0.041*a*v*(0.411+0.41*v);
        float blade = stroke(abs(p.x-x),0.00161*(1.0-v),px);
        mass = max(mass,blade*(0.43+0.57*rand));
    }
    return mix(paper,vec3(0.117,0.181,0.063),mass);
}
// Broken fans of needles. Measure distance to a radial stroke in paper
// units so the tips thin to a hairline even when the page is reduced.
float tassel(vec2 p, float span, float seed, float aa) {
    vec2 v = p/vec2(span,span*0.817);
    float r = length(v);
    if (r>1.24 || v.y< -0.27) { return 0.0; }
    float phi = atan(v.x,v.y+0.00001);
    float count = 8.07+4.37*seed;
    float sweep = count*phi+seed*3.17+0.31*r*r;
    float n = floor(sweep+0.5);
    float s = hashCell(ivec2(vec2(n,seed*311.0)));
    float theta = abs(sweep-n+0.179*(s-0.5));
    float fall = 1.0-0.3*pow(min(abs(phi)*0.63,1.0),2.0);
    float d = theta*r/count;
    float px = aa/span;
    float endR = (0.53+0.681*s)*fall;
    float tip = stroke(r,endR,px);
    float blade = stroke(d,0.041-0.028*r,px);
    float base = stroke(r,0.217+0.113*s,px);
    return max(0.59*base,blade*tip)*smoothstep(-0.22,-0.041,v.y);
}

// A low bough with a broken elbow. Short shoots grow on alternating sides.
vec2 sprays(vec2 p, vec2 a, vec2 b, float len, float seed, float aa) {
    vec2 delta = b-a;
    if (abs(p.x-a.x)>abs(delta.x)+3.11*len || abs(p.y-a.y)>abs(delta.y)+2.37*len) { return vec2(0.0); }
    float dir = 1.0;
    float olive = 0.0;
    if (delta.x<0.0) { dir = -1.0; }
    vec2 mid = 0.5*(a+b)+vec2(0.0,0.039*(seed-0.38));
    float marks = max(twig(p,a,mid,0.009,0.006,aa),twig(p,mid,b,0.006,0.0023,aa));
    vec2 side = mid+vec2(dir*0.079,-0.027);
    marks = max(marks,twig(p,mid,side,0.0043,0.001,aa));
    for (int i = 0; i<5; i++) {
        float k = float(i);
        float f = hashCell(ivec2(vec2(k,seed*227.0)));
        vec2 stem = mix(mid,b,0.25*k);
        vec2 bud = stem+vec2(dir*len*(0.61*k-0.94),len*(0.387+0.431*f-0.141*(k-2.0)*(k-2.0)));
        if (abs(p.x-bud.x)>len*1.61 || abs(p.y-bud.y)>len*1.21) { continue; }
        marks = max(marks,twig(p,stem,bud,0.0047,0.0019,aa));
        vec2 leaf = p-bud;
        leaf.x -= leaf.y*(0.311*dir*(k-2.0)+0.51*(f-0.5));
        olive = max(olive,tassel(leaf-vec2(len*(f-0.47),0.09*len),len*1.063,seed,aa));
        marks = max(marks,tassel(leaf,len*(0.701+0.337*f),f,aa));
    }
    return vec2(marks,olive);
}

// Blend the tapered limbs before shading. A single grain field can now
// follow the bends of the trunk without an ink ring at every joint.
vec3 graft(vec3 hit, vec2 p, vec2 a, vec2 b, float ra, float rb) {
    vec2 ax = b-a;
    float t = clamp(dot(p-a,ax)/dot(ax,ax),0.0,1.0);
    vec2 v = p-a-t*ax;
    float w = mix(ra,rb,t);
    float d = length(v)-w;
    if (d>hit.x+0.016) { return hit; }
    float u = dot(v,vec2(ax.y,-ax.x))/length(ax);
    float blend = clamp(0.5+31.25*(hit.x-d),0.0,1.0);
    vec3 cp = mix(hit,vec3(d,u,w),blend);
    cp.x -= 0.016*blend*(1.0-blend);
    return cp;
}

vec3 bark(vec3 bg, vec3 hit, vec2 p, float aa) {
    if (hit.x>0.027+aa) { return bg; }
    float u = hit.y;
    float knot = noise2(vec2(117.0*u,13.77*p.y));
    float grainLine = noise2(vec2(298.0*u+1.47*knot,39.31*p.y));
    float sd = hit.x+(knot-0.5)*0.014+0.004*(grainLine-0.5);
    vec3 heart = mix(vec3(0.161,0.116,0.073),vec3(0.691,0.561,0.397),0.36*grainLine+0.33*knot+0.219*u/hit.z);
    heart *= 1.0-0.59*smoothstep(0.61,0.87,grainLine);
    float hole = min(length((p-vec2(0.048,0.119))*vec2(1.0,0.51)),length((p-vec2(0.173,0.384))*vec2(1.0,0.47)));
    heart *= 1.0-0.81*stroke(hole+0.011*(grainLine-0.5),0.011,aa);
    vec3 c = mix(bg,vec3(0.067,0.057,0.049),stroke(sd,0.004,aa));
    return mix(c,heart,stroke(sd,-0.003,aa));
}

// Rooted paper-space silhouette. Bow the whole skeleton in the wind
// before measuring the bark, fine twigs and combs of living needles.
vec4 blackPine(vec3 bg, vec2 paper, float phase, float aa) {
    vec2 p = paper;
    p.x -= p.y*p.y*breeze*(0.029*sin(phase*3.0)+0.009*sin(phase*5.0+3.0*p.y));
    float grainTree = noise2(p*vec2(39.0,57.0));
    p += vec2(0.011*(grainTree-0.47),0.007*(noise2(p*71.0)-0.5));
    vec3 c = bg;
    if (p.y<0.19) {
        const vec2 bpP[3] = vec2[3](vec2(-0.119,-0.082),vec2(0.166,-0.057),vec2(0.329,-0.109));
        const vec2 bpS[3] = vec2[3](vec2(0.18,0.151),vec2(0.227,0.137),vec2(0.231,0.081));
        const float bpK[3] = float[3](0.73,0.37,0.91);
        for (int bi = 0; bi<3; bi++) {
            c = boulder(c,p,bpP[bi],bpS[bi],bpK[bi],aa);
        }
        const vec2 blP[2] = vec2[2](vec2(0.404,-0.067),vec2(-0.081,0.019));
        const vec2 blK[2] = vec2[2](vec2(0.291,133.0),vec2(0.36,37.0));
        for (int bi = 0; bi<2; bi++) {
            c = blades(c,(p-blP[bi])*blK[bi].x,blK[bi].y,phase,aa*blK[bi].x);
        }
    }
    vec2 fan = vec2(0.0);
    const vec4 spAB[11] = vec4[11](
        vec4(0.397,0.324,0.647,0.307), vec4(0.431,0.287,0.623,0.176),
        vec4(0.637,0.181,0.893,0.079), vec4(0.188,0.411,-0.127,0.399),
        vec4(0.247,0.51,0.461,0.477), vec4(0.371,0.587,0.62,0.579),
        vec4(0.611,0.581,0.77,0.529), vec4(0.331,0.72,0.042,0.603),
        vec4(0.389,0.771,0.57,0.739), vec4(0.382,0.775,0.219,0.736),
        vec4(0.341,0.807,0.416,0.848)
    );
    const vec2 spP[11] = vec2[11](
        vec2(0.078,0.41), vec2(0.059,0.17), vec2(0.087,0.89), vec2(0.098,0.93),
        vec2(0.051,0.47), vec2(0.104,0.78), vec2(0.067,0.29), vec2(0.087,0.53),
        vec2(0.081,0.31), vec2(0.083,0.14), vec2(0.086,0.71)
    );
    for (int i = 0; i<11; i++) {
        if ((i<4 && p.y<0.57) || (i>=4 && p.y>0.291)) {
            fan = max(fan,sprays(p,spAB[i].xy,spAB[i].zw,spP[i].x,spP[i].y,aa));
        }
    }
    c = mix(c,vec3(0.307,0.361,0.191),fan.y*0.813);
    c = mix(c,mix(vec3(0.037,0.052,0.043),vec3(0.161,0.193,0.13),grainTree),fan.x);
    if (p.x<0.737) {
        vec3 joint = vec3(1.0,0.0,0.01);
        const vec4 grAB[15] = vec4[15](
            vec4(0.186,0.299,0.32,0.363), vec4(0.32,0.363,0.42,0.294),
            vec4(0.42,0.294,0.613,0.186), vec4(0.308,0.611,0.475,0.573),
            vec4(0.226,0.477,0.076,0.439), vec4(-0.149,-0.13,0.012,0.077),
            vec4(0.247,-0.129,0.037,0.034), vec4(0.016,-0.013,0.06,0.137),
            vec4(0.06,0.137,0.188,0.25), vec4(0.188,0.25,0.178,0.417),
            vec4(0.178,0.417,0.251,0.532), vec4(0.251,0.532,0.336,0.574),
            vec4(0.336,0.574,0.292,0.698), vec4(0.292,0.698,0.397,0.738),
            vec4(0.397,0.738,0.348,0.832)
        );
        const vec2 grR[15] = vec2[15](
            vec2(0.024,0.014), vec2(0.014,0.008), vec2(0.008,0.003),
            vec2(0.021,0.007), vec2(0.013,0.005), vec2(0.012,0.041),
            vec2(0.011,0.049), vec2(0.061,0.042), vec2(0.042,0.029),
            vec2(0.029,0.031), vec2(0.031,0.021), vec2(0.021,0.022),
            vec2(0.022,0.017), vec2(0.017,0.013), vec2(0.013,0.007)
        );
        for (int i = 0; i<15; i++) {
            joint = graft(joint,p,grAB[i].xy,grAB[i].zw,grR[i].x,grR[i].y);
        }
        c = bark(c,joint,p,aa);
    }
    return vec4(c,max(max(fan.x,fan.y),smoothstep(0.037,0.23,length(c-bg))));
}
// A pair of koi circles below the print's surface. Bend the spine with a
// travelling wave, then cut the fins, scales and forked tail in that frame.
vec3 carp(vec3 bg, vec2 p, float phase, float k, float aa, float wave) {
    float orbit = phase+0.971+0.829*k;
    float rangeX = (0.377+0.051*k)*min(1.0,0.657*resolution.x*aa);
    vec2 pond = vec2(rangeX*cos(orbit)+0.113-0.111*(travel-0.5),
                     0.097+0.047*sin(orbit)-0.011*k);
    vec2 v = p-pond;
    if (abs(v.x)>0.27 || abs(v.y)>0.134) { return bg; }
    vec2 swimDir = normalize(vec2(-rangeX*sin(orbit),0.147*cos(orbit)));
    v.y *= 2.11;
    float size = 0.111-0.027*k;
    float px = aa/size;
    float depth = 0.5+0.5*cos(phase*2.0+k*3.41);
    float shine = 0.47+0.51*depth;
    vec2 q = vec2(dot(v,swimDir),dot(v,vec2(-swimDir.y,swimDir.x)))/size;
    vec2 wake = q-vec2(0.65,0.0);
    float cycle = fract(phase*0.63661977237+0.27*k+0.29);
    float crest = length(wake+vec2(0.74*cycle,0.0))+0.105*wave;
    float arcs = stroke(abs(crest-0.22-cycle),0.017,px*2.0);
    arcs += 0.6*stroke(abs(crest-0.37-cycle),0.019,px*2.0);
    arcs *= 4.0*cycle*(1.0-cycle)*smoothstep(-0.9,0.68,wake.x);
    float edge = stroke(abs(crest-0.183-cycle),0.025,px*1.76)*cycle*(1.0-cycle)*3.6;
    vec3 c = mix(bg,vec3(0.101,0.247,0.241),0.49*shine*edge);
    c = mix(c,vec3(1.0,0.948,0.759),shine*0.91*arcs);
    if (abs(q.x)>1.40 || abs(q.y)>1.12) { return c; }
    float beat = phase*(8.0+k)+3.1*k;
    float tail = smoothstep(-0.21,1.28,-q.x);
    q.y += (0.045+0.31*tail)*sin(beat+3.1*q.x)+0.065*wave;
    float x = q.x;
    float y = abs(q.y);
    float spine = max(x,0.76*x);
    float body = length(vec2((spine-0.075)*0.388,q.y))-0.245-0.114*x;
    float root = length(vec2(0.35*(x+0.49),q.y))-0.067;
    body = min(body,root);
    float split = clamp((-x-0.42)*1.27,0.0,1.0);
    float fork = abs(y-0.294*split*split)-0.044-0.084*sin(split*3.14159265);
    fork = max(fork,max(x+0.38,-x-1.19));
    float fin = length(vec2((x-0.22+0.81*y)*1.19,(y-0.243)*0.67))-0.136;
    float silhouette = min(body,min(fork,fin));
    vec3 inkBlue = vec3(0.044,0.136,0.155);
    vec3 rice = vec3(1.0,0.934,0.745);
    float opacity = (0.77+0.207*depth)*stroke(abs(wave),0.41,0.26);
    c = mix(c,inkBlue,stroke(silhouette,0.037,px*1.7)*opacity);
    float rays = 0.72+0.27*cos(46.0*(0.6*x-y));
    c = mix(c,rice,stroke(min(fork,fin),0.0,px*1.54)*opacity*rays);
    float dye = noise2(vec2(x*5.7+6.0*k,8.0*q.y));
    float inkPatch = max(dye,1.0-2.5*length(q-vec2(0.57,0.0)));
    vec3 red = vec3(0.974,0.172+0.086*k,0.042);
    vec3 pigment = mix(rice,red,smoothstep(0.50,0.60,inkPatch));
    pigment = mix(pigment,inkBlue,smoothstep(0.76,0.82,dye)*stroke(x,0.32,px));
    pigment *= 0.65+0.35*smoothstep(-0.18,0.04,q.y);
    // Broken crescent scale impressions follow the curve of the back.
    float scales = abs(fract(x*8.7+0.5*floor(q.y*12.0))-0.5);
    float arc = fract(12.0*q.y)+0.92*scales*scales;
    pigment = mix(pigment,rice,0.29*stroke(abs(arc-0.72),0.06,px*9.0)*stroke(x,0.36,px));
    float gill = abs(x-0.402-1.31*q.y*q.y);
    pigment = mix(pigment,inkBlue,0.42*stroke(gill,0.012,px)*smoothstep(0.026,0.13,y));
    float eye = length(vec2(x-0.61,y-0.15));
    pigment = mix(pigment,inkBlue,stroke(eye,0.037,px*1.02));
    return mix(c,pigment,stroke(body,0.0,px*1.31)*opacity);
}

// A single cut of the gouge tapers from a rounded heel to a sharp point.
// Mirror the side lobes to make a maple fan, leaving the veins unprinted.
float lobe(vec2 p, vec2 axis, float span) {
    float t = dot(p,axis)/span;
    float across = abs(dot(p,vec2(axis.y,-axis.x)));
    float w = 0.24*min(0.50+2.0*t,1.0-t);
    w *= 0.90+0.10*sin(53.0*t);
    return max(across-w*span,-0.064-t);
}

vec3 mapleLeaf(vec3 bg, vec2 q, float lengthScale, float angle, float hue, float windPhase, float aa) {
    if (dot(q,q)>1.16*lengthScale*lengthScale) { return bg; }
    float turn = angle+0.18*breeze*sin(windPhase+13.0*hue);
    vec2 axis = vec2(sin(turn),cos(turn));
    vec2 v = vec2(dot(q,vec2(axis.y,-axis.x)),dot(q,axis))/lengthScale;
    v.x += 0.081*v.y*v.y*sin(2.0*windPhase+4.0*hue);
    v.x = abs(v.x)*(1.0+0.41*abs(sin(windPhase+5.0*hue)));
    const vec3 lb[4] = vec3[4](
        vec3(0.0,1.0,1.0), vec3(0.565,0.825,0.86),
        vec3(0.924,0.382,0.70), vec3(0.969,-0.247,0.42)
    );
    float d = 1e6;
    for (int i = 0; i<4; i++) {
        d = min(d,lobe(v,lb[i].xy,lb[i].z));
    }
    float px = 0.81*aa/lengthScale;
    float vein = min(v.x,min(abs(0.825*v.x-0.565*v.y),abs(0.382*v.x-0.924*v.y)));
    vec3 pigment = mix(vec3(0.559,0.123,0.071),vec3(0.899,0.413,0.131),hue);
    pigment *= 0.82+0.22*v.y+0.13*v.x;
    pigment += vec3(0.21,0.155,0.01)*stroke(vein,0.013,px)*stroke(v.y,0.65,0.16);
    vec3 c = mix(bg,vec3(0.351,0.112,0.059),stroke(d,0.014,px));
    return mix(c,pigment,stroke(d,-0.004,px));
}

// Shear each moving lattice into the current and displace the petal
// independently. The lattice wraps by a whole hash period at the seam.
vec3 leaves(vec3 bg, vec2 paperPoint, float phase, float brushWidth, float mask, float nearMask, vec3 eye, vec3 direction, float maxT) {
    vec3 c = bg;
    if (petals<=0.0) { return c; }
    for (int i = 0;i<6;i++) {
        float k = float(i);
        float z = k/5.0;
        float pitch = 0.083+0.268*z*z;
        vec2 p = paperPoint;
        float aa = brushWidth;
        float density = 1.0;
        if (maxT>0.0) {
            // Tilt successive curtains of falling petals into the wind.
            // An edge-on curtain thins before its projection collapses.
            float angle = 2.39996323*k;
            vec3 axisX = vec3(cos(angle),0.0,sin(angle));
            vec3 normal = normalize(vec3(-axisX.z,0.25*cos(3.0*k),axisX.x));
            float slope = dot(normal,direction);
            if (abs(slope)<0.055) { continue; }
            float spacing = 3.0+0.75*k;
            float d = dot(eye-vec3(0.0,0.0,2.5),normal)/spacing;
            float delta = floor(d)-d;
            if (slope>0.0) { delta += 1.0; }
            float t = spacing*delta/slope;
            if (t>=maxT || t<0.075 || t>20.0) { continue; }
            vec3 hit = eye+t*direction;
            float unit = 6.1-3.5*z;
            p = vec2(dot(hit,axisX),hit.y)/unit;
            aa = min(0.015,brushWidth*1.15470054*t/unit);
            density = smoothstep(0.055,0.36,abs(slope))*smoothstep(0.075,0.6,t);
            density *= 1.0-smoothstep(9.0,20.0,t);
        }
        vec2 q = (p+vec2((travel-0.5)*(0.66+1.14*z),0.13*altitude))/pitch;
        float cycle = phase*0.15915494309;
        q += vec2(-7.0,5.0)*cycle;
        // Keep the current's shear bounded even on the nearest plane.
        vec2 stream = vec2(0.61*sin(p.y*5.0+phase+k),0.56*cos(p.x*6.0-2.0*phase+k));
        q += stream*(0.71/(1.0+2.3*pitch));
        vec2 cell = floor(q);
        vec2 id = cell-vec2(7.0,5.0)*floor(cell/vec2(7.0,5.0))+vec2(19.0*k);
        float seed = hashCell(ivec2(id));
        if (seed>petals*0.73) { continue; }
        float a = hashCell(ivec2(id+vec2(59.0,12.0)));
        float b = hashCell(ivec2(id+vec2(87.0,31.0)));
        float twirl = phase*(3.0+floor(4.0*a))+23.0*b;
        vec2 r = (fract(q)-vec2(0.5)-0.58*(vec2(a,b)-vec2(0.5))-0.059*vec2(cos(twirl),sin(twirl)))*pitch;
        float size = pitch*(0.017+0.043*b);
        float blur = 0.53*abs(focus-z)*size;
        if (length(r)>1.4*(size+blur+aa)) { continue; }
        vec2 axis = vec2(cos(twirl),sin(twirl));
        vec2 uv = vec2(dot(r,axis),dot(r,vec2(-axis.y,axis.x)))/size;
        uv.y += 0.19*(uv.x*uv.x-0.31)*sin(3.0*phase+a*16.0);
        float d = length(vec2(uv.x,uv.y*(1.74+1.09*abs(sin(phase*5.0+31.0*a)))))-0.8+0.24*uv.x;
        // A paired cleft at the outer tip of each plum petal.
        d += 0.21*stroke(abs(uv.y),0.089,0.073)*smoothstep(0.24,0.56,uv.x);
        float coverage = stroke(d*size,0.0,aa+blur)*smoothstep(seed,seed+0.07,petals*0.73);
        coverage *= size*size/(size*size+blur*blur+0.18*aa*aa);
        if (k<2.0) { coverage *= 1.0-mask; }
        if (k<4.0) { coverage *= 1.0-nearMask; }
        vec3 tint = mix(vec3(0.67,0.047,0.024),vec3(1.0,0.492,0.065),a);
        float vein = stroke(abs(uv.y),0.022,aa/size);
        tint = mix(tint,vec3(0.992,0.602,0.125),0.58*vein*z);
        tint = mix(tint,vec3(0.933,0.681,0.457),0.681*b);
        if (k>2.0 && a<0.411) {
            vec3 leaf = mapleLeaf(c,r,1.131*size,twirl,a,phase*3.0,aa+blur);
            float weight = 0.681*smoothstep(seed,seed+0.07,petals*0.73);
            if (k<4.0) { weight *= 1.0-nearMask; }
            c = mix(c,leaf,weight*density);
        } else {
            c = mix(c,tint,coverage*(0.41+0.31*z)*density);
        }
    }
    return c;
}

// Axillary shoots follow the curvature of the longer branch.
// Paired palmate leaves open under it at different stages of autumn.
vec3 mapleShoot(vec3 bg, vec2 p, vec2 a, vec2 b, float seed, float phase, float aa) {
    if (abs(p.x-a.x)>abs(b.x-a.x)+0.117 || abs(p.y-a.y)>abs(b.y-a.y)+0.113) { return bg; }
    vec2 m = mix(a,b,0.511)+vec2(-0.011,0.061*(seed-0.53));
    float limb = max(twig(p,a,m,0.0037,0.0021,aa),twig(p,m,b,0.0021,0.0007,aa));
    vec3 c = mix(bg,vec3(0.211,0.129,0.087),limb);
    for (int j = 0; j<6; j++) {
        float k = float(j);
        float r = hashCell(ivec2(vec2(k,seed*323.0)));
        float hue = hashCell(ivec2(vec2(171.0*seed,k)));
        vec2 stem = mix(a,m,k*0.381);
        if (j>2) { stem = mix(m,b,(k-2.0)/3.0); }
        float s = 1.0-4.0*fract(k*0.5);
        float angle = s*(0.417+1.013*r)+0.617*(hue-0.5);
        vec2 bud = stem+vec2(sin(angle),cos(angle))*(0.023+0.027*hue);
        c = mix(c,vec3(0.331,0.167,0.069),twig(p,stem,bud,0.0013,0.0007,aa));
        float len = 0.031+0.028*r;
        vec3 leaf = mapleLeaf(c,p-bud,len,0.74*angle+0.671*sin(k+phase+seed*11.0),hue,phase+seed,aa);
        c = mix(c,leaf,0.57+0.341*seed);
    }
    return c;
}
vec3 maple(vec3 bg, vec2 p, float phase, float aa) {
    // Lift the bough as each crane re-enters from the left.
    float halfSpan = 0.5*resolution.x*aa+0.28;
    float clearWing = 0.0;
    for (int j = 0; j<2; j++) {
        float companion = float(j);
        float cycle = fract(time);
        float passT = fract(cycle+0.5+(0.132-0.239*companion)/(2.0*halfSpan));
        float margin = 2.0*passT*halfSpan-0.597;
        clearWing = max(clearWing,1.0-smoothstep(0.237,0.591,abs(margin)));
    }
    float sweep = 0.127*(travel-0.035)+0.094*(approach-0.56);
    float weight = 1.0-smoothstep(1.09,1.411,scaleFactor());
    float lift = weight*(0.291*clearWing+0.119*max(0.0,1.47-resolution.x*aa));
    sweep += weight*0.457*clearWing;
    vec2 q = vec2(p.x+0.5*resolution.x*aa+sweep,0.5*resolution.y*aa-p.y+lift);
    q = q/(0.83+0.37*approach);
    if (q.x>0.817 || q.y>0.433) { return bg; }
    q.y += 0.082*(altitude-0.5)+0.019*sweep;
    // The bend travels out along the woody arm before the leaf tips flutter.
    float gust = 3.0*phase;
    q.y += 0.11*breeze*q.x*q.x*sin(gust-6.0*q.x);
    float px = aa/(0.83+0.37*approach);
    vec2 a = vec2(-0.27,-0.043);
    vec2 b = vec2(0.051,0.057);
    vec2 c = vec2(0.112,0.046);
    vec2 d = vec2(0.236,0.088);
    vec2 e = vec2(0.336,0.067);
    vec2 f = vec2(0.422,0.103);
    vec2 g = vec2(0.117,0.120);
    vec2 h = vec2(0.226,0.143);
    vec2 j = vec2(0.295,0.032);
    vec2 m = vec2(0.18,0.015);
    vec2 twA[9] = vec2[9](a,b,c,d,e,b,d,e,c);
    vec2 twB[9] = vec2[9](b,c,d,e,f,g,h,j,m);
    const vec2 twR[9] = vec2[9](
        vec2(0.024,0.008), vec2(0.009,0.0068), vec2(0.007,0.0037),
        vec2(0.0046,0.0022), vec2(0.0024,0.00054), vec2(0.0039,0.00061),
        vec2(0.0029,0.00074), vec2(0.0019,0.0006), vec2(0.003,0.0006)
    );
    float limb = 0.0;
    for (int i = 0; i<9; i++) {
        limb = max(limb,twig(q,twA[i],twB[i],twR[i].x,twR[i].y,px));
    }
    vec2 shA[10] = vec2[10](b,d,c,b,j,b,e,f,h,g);
    const vec2 shB[10] = vec2[10](
        vec2(0.268,0.011), vec2(0.443,0.071), vec2(0.351,0.017), vec2(-0.013,0.204),
        vec2(0.571,0.013), vec2(0.159,0.169), vec2(0.619,0.117), vec2(0.471,0.261),
        vec2(0.417,0.211), vec2(0.073,0.209)
    );
    const float shS[10] = float[10](0.41,0.71,0.13,0.34,0.31,0.61,0.52,0.67,0.79,0.69);
    vec3 under = bg;
    for (int i = 0; i<10; i++) {
        under = mapleShoot(under,q,shA[i],shB[i],shS[i],gust,px);
    }
    vec3 outCol = mix(under,vec3(0.112,0.069,0.054),limb);
    vec2 lfP[9] = vec2[9](c,g,g,h,j,m,e,e,f);
    const vec3 lfD[9] = vec3[9](
        vec3(0.049,-0.18,0.53), vec3(0.066,-0.42,0.18), vec3(0.049,0.89,0.65),
        vec3(0.057,0.36,0.36), vec3(0.038,-1.32,0.57), vec3(0.054,1.18,0.25),
        vec3(0.057,-0.34,0.067), vec3(0.046,0.99,0.81), vec3(0.044,0.59,0.29)
    );
    for (int i = 0; i<9; i++) {
        outCol = mapleLeaf(outCol,q-lfP[i],lfD[i].x,lfD[i].y,lfD[i].z,gust,px);
    }
    return outCol;
}

// Rays point down -Z from the program camera. The waterline on the
// gate plane projects to the same height as in the original print.
vec3 printDirection(vec3 p) {
    return vec3(dot(viewMatrix[0].xyz,p),dot(viewMatrix[1].xyz,p),dot(viewMatrix[2].xyz,p));
}

vec3 printEye() {
    return printDirection(-viewMatrix[3].xyz);
}

vec3 printRay(vec2 pixel) {
    vec2 xy = (pixel*2.0-resolution)*(viewTanHalfFov*scaleFactor()/resolution.y);
    return normalize(printDirection(vec3(xy,-1.0)));
}

float viewWeight() {
    float turn = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    float shift = length(printEye()-vec3(0.0,0.0,5.0));
    return smoothstep(0.0,0.035,turn+0.2*shift+abs(viewTanHalfFov-0.5773502691896258));
}

float waterLevel() {
    return 5.77350269*(-0.291-0.073*(altitude-0.5));
}

float waterT(vec3 eye, vec3 ray) {
    if (ray.y>=-0.00001 || eye.y<=waterLevel()) { return 1e6; }
    return min(1e6,(waterLevel()-eye.y)/ray.y);
}

// Long strokes at the shore become finer towards the horizon. The
// same ripple field reflects the distant hills and the near branches.
vec2 waterInk(vec3 hit) {
    float cycle = 6.28318530718*fract(time);
    vec2 flow = vec2(0.52*sin(cycle),0.88*cos(cycle));
    vec2 lake = hit.xz*vec2(0.17320508,0.043);
    float ripple = noise2(lake*vec2(19.0,313.0)+flow);
    float drift = strata(lake*vec2(8.1,102.0)+flow);
    return vec2((ripple-0.5)*0.62+(drift-0.5)*0.96,drift);
}

vec3 waterBounce(vec3 hit, vec3 ray) {
    vec2 wave = waterInk(hit);
    float chop = (0.019+0.047*torrent)*smoothstep(0.0,0.28,-ray.y);
    vec3 normal = normalize(vec3(chop*(wave.y-0.5),1.0,chop*wave.x));
    vec3 bounced = reflect(ray,normal);
    return normalize(vec3(bounced.x,abs(bounced.y),bounced.z));
}

// Keep the painted outlines registered to their depth as a camera
// first leaves the authored view. The original shot keeps its exact UVs.
vec2 printPoint(vec2 pixel, float z) {
    if (viewWeight()==0.0) { return sheet(pixel); }
    vec3 eye = printEye();
    vec3 ray = printRay(pixel);
    vec3 hit = eye+ray*((eye.z-z)/max(0.001,-ray.z));
    return hit.xy/(1.15470054*(5.0-z));
}

// A reflected point on the gate plane has to be looked up through the
// same camera that painted the gate in the preceding pass.
vec2 mirrorPoint(vec2 q, float aa) {
    if (viewWeight()==0.0) { return q/aa+0.5*resolution; }
    vec4 cameraPoint = viewMatrix*vec4(q*5.77350269,0.0,1.0);
    return 0.5*resolution+cameraPoint.xy*(0.5*resolution.y/(viewTanHalfFov*scaleFactor()*max(0.001,-cameraPoint.z)));
}

vec4 drawPrint(vec2 pixel) {
    vec2 p = printPoint(pixel,0.0);
    float phase = 6.28318530718*fract(time);
    float aa = scaleFactor()/resolution.y;
    float depth = river()-p.y;
    vec4 printed = texelFetch(printTex,ivec2(pixel),0);
    vec3 c = printed.rgb;
    float nearMask = 0.0;

    if (depth>0.0) {
        vec2 flow = vec2(0.52*sin(phase),0.88*cos(phase));
        float ripples = noise2(p*vec2(19.0,313.0)+flow);
        float turbulence = strata(p*vec2(8.1,102.0)+flow);
        float waves = (ripples-0.5)*0.62+(turbulence-0.5)*0.96;
        vec2 q = p+vec2(0.029*waves,depth*(2.12+0.66*waves)+0.004*waves);
        ivec2 hi = ivec2(textureSize(printTex,0))-ivec2(1);
        ivec2 uv = ivec2(clamp(mirrorPoint(q,aa),vec2(0.0),vec2(hi)));
        vec3 mirrored = texelFetch(printTex,uv,0).rgb;
        c = mix(mirrored,vec3(0.493,0.537,0.461),0.239+0.417*smoothstep(0.017,0.281,depth));
        c = mix(c,vec3(0.931,0.819,0.597),0.217+0.281*exp(-41.0*q.x*q.x));
        c += vec3(waves*0.179);
        float u = q.x/(0.887+0.221*approach)+((travel-0.5)*0.349+0.007)/scaleFactor();
        float wet = smoothstep(0.147,0.217,abs(u))*(1.0-smoothstep(0.311,0.427,abs(u)));
        float line = 0.004+0.017*turbulence+0.004*waves;
        c *= 1.0-0.47*wet*stroke(depth,line,aa);
        c = mix(c,vec3(0.923,0.847,0.639),wet*stroke(abs(depth-line),0.0013,aa));
        c = boulder(c,vec2(u,0.013-depth),vec2(-0.317,0.0),vec2(0.041,0.017),0.75,aa);
        c = boulder(c,vec2(u,0.013-depth),vec2(0.451,0.007),vec2(0.031,0.011),0.31,aa);
        float warmPath = exp(-43.0*u*u-4.23*depth)*smoothstep(0.29,0.691,turbulence+0.61*waves);
        c = mix(c,vec3(1.0,0.899,0.651),0.73*warmPath);
        if (depth>0.0 && depth<0.223) {
            vec2 pond = vec2(p.x,depth);
            for (int ci = 0; ci<2; ci++) {
                c = carp(c,pond,phase,1.0-float(ci),aa,waves);
            }
        }
        // Broken strokes of gold follow the lantern reflections downstream.
        float dock = q.x/(0.887+0.221*approach)+((travel-0.5)*0.349+0.007)/scaleFactor();
        float dx = abs(dock)-0.229+0.035*waves;
        float flare = exp(-1040.0*dx*dx-7.0*abs(depth-0.13));
        float cuts = smoothstep(0.18,0.5,abs(waves)+0.18*turbulence);
        c += vec3(0.79,0.372,0.086)*flare*cuts;
        c = mix(c,vec3(1.0,0.921,0.692),smoothstep(0.42,0.63,waves));
    }

    // Foreground pines pass faster than the garden beyond the water.
    if (p.y<0.031*scaleFactor()) {
        float extent = 0.5*resolution.x*aa;
        float base = -0.5*scaleFactor();
        for (int i = 0; i<4; i++) {
            float k = float(i);
            float seed = hashCell(ivec2(vec2(k,168.0)));
            float ht = 0.127+0.179*seed+0.18*(scaleFactor()-1.0);
            float x = extent+0.311+0.141*k;
            if (i>1) { x = -x+0.123; }
            vec2 v = vec2(p.x-x+(travel-0.5)*0.711,p.y-base+0.025)/ht;
            float a = pine(v,seed,phase,aa/ht);
            nearMask = max(nearMask,a);
            c = mix(c,vec3(0.159,0.171,0.139),a);
        }
        float size = (0.391+0.091*approach)*min(scaleFactor(),extent*1.23);
        float drift = (0.073-0.243*travel)*size/0.431;
        vec2 tree = vec2(p.x+extent-drift,p.y-base)/size-vec2(0.0,0.151);
        if (tree.x> -0.501 && tree.x<1.237 && tree.y<1.211) {
            vec4 pineInk = blackPine(c,tree,phase,aa/size);
            nearMask = max(nearMask,pineInk.a);
            c = pineInk.rgb;
        }
    }
    c = leaves(c,p,phase,aa,clamp(printed.a,0.0,1.0),nearMask,vec3(0.0),vec3(0.0),0.0);
    c = maple(c,p,phase,aa);
    float fleck = hashCell(ivec2(floor(pixel)))-0.5;
    float fibre = noise2(p*vec2(64.0,650.0))-0.5;
    float wash = strata(p*14.0)-0.5;
    vec3 paper = vec3(0.985,0.954,0.865);
    c = mix(paper,c,0.82+0.24*ink);
    c += (0.042*fleck+0.043*fibre+0.069*wash)*vec3(grain);
    return vec4(clamp(c,vec3(0.0),vec3(1.0)),1.0);
}

// Water and its reflections see the same low stone banks. Intersect the
// rounded outcrops in local coordinates without rescaling ray distance.
vec4 bankStone(vec4 field, vec3 origin, vec3 velocity, vec3 center, vec3 radius, float seed, float aa) {
    vec3 q = (origin-center)/radius;
    vec3 v = velocity/radius;
    float a = dot(v,v);
    float b = dot(q,v);
    float disc = b*b-a*(dot(q,q)-1.0);
    if (disc<=0.0) { return field; }
    float d = (-b-sqrt(disc))/a;
    if (d<=0.0) { d = (-b+sqrt(disc))/a; }
    if (d<=0.0 || d>=field.a || origin.y+d*velocity.y<0.0) { return field; }

    vec3 hit = q+v*d;
    vec3 normal = normalize(hit/radius);
    vec2 f = vec2(hit.x+0.31*hit.z,hit.y+0.217*hit.x-0.47*hit.z);
    float grainLine = noise2(f*17.71);
    float grainWash = strata(3.13*f+vec2(13.7*seed));
    float ridge = f.y-0.37+0.541*(grainWash-0.49);
    float crack = abs(f.x+0.317*f.y+0.379*seed+0.317*grainWash-0.31);
    float px = clamp(aa*d/radius.x,0.001,0.23);
    vec3 stone = mix(vec3(0.229,0.237,0.199),vec3(0.763,0.671,0.547),smoothstep(-0.611,0.371,ridge));
    stone *= 0.711+0.417*grainWash+0.177*grainLine;
    stone = mix(stone,vec3(0.231,0.307,0.133),smoothstep(0.73,1.11,grainLine+0.71*ridge)*0.81);
    float seam = max(stroke(crack,0.011,px),stroke(abs(ridge),0.023,px)*smoothstep(0.17,0.61,grainWash));
    float rim = stroke(abs(dot(normal,normalize(velocity))),0.113,px);
    stone = mix(stone,vec3(0.147,0.131,0.103),max(rim,0.61*seam));
    return vec4(stone,d);
}

vec4 nearBank(vec4 field, vec3 eye, vec3 ray, vec3 root, float unit, float seed, float aa) {
    vec3 offset = eye-root;
    float along = clamp(-dot(offset,ray),0.0,field.a);
    vec3 separation = offset+along*ray;
    if (dot(separation,separation)>0.091*unit*unit) { return field; }
    vec3 p = offset/unit;
    vec3 v = ray/unit;
    float width = 1.15470054*aa/unit;
    const vec3 bsC[5] = vec3[5](
        vec3(0.003,-0.006,0.0), vec3(-0.091,0.0,0.017), vec3(0.061,0.0,-0.011),
        vec3(-0.163,-0.004,-0.031), vec3(0.187,-0.003,0.013)
    );
    const vec3 bsR[5] = vec3[5](
        vec3(0.199,0.027,0.101), vec3(0.084,0.033,0.063), vec3(0.097,0.034,0.071),
        vec3(0.061,0.019,0.039), vec3(0.041,0.017,0.037)
    );
    float bsS[5] = float[5](seed,0.67*seed,1.0-0.51*seed,0.37,0.81);
    vec4 hit = field;
    for (int i = 0; i<5; i++) {
        hit = bankStone(hit,p,v,bsC[i],bsR[i],bsS[i],width);
    }
    return hit;
}

vec3 bankReeds(vec3 bg, vec2 p, float seed, float phase, float aa) {
    vec3 c = blades(bg,(p-vec2(-0.132,0.021))*1.71,seed,phase,aa*1.71);
    return blades(c,(p-vec2(0.129,0.017))*1.51,seed+7.0,phase,aa*1.51);
}

// Graft the wind-bent end of the printed bough onto a rooted trunk.
// The fork stays planted as the outer shoot lifts to clear the cranes.
vec3 mapleTrunk(vec3 bg, vec2 p, vec2 tip, vec2 endGrain, float span, float phase, float aa) {
    if (p.x< -0.617 || p.x>max(0.59,endGrain.x+0.089) || p.y< -0.181) { return bg; }
    float height = scaleFactor();
    vec2 ankle = vec2(0.061,0.171*height);
    vec2 knee = vec2(-0.021,0.331*height);
    vec2 knot = vec2(0.107,0.513*height);
    vec2 fork = vec2(0.079,0.731*height);
    vec2 shoulder = mix(fork,tip,0.39)+vec2(0.023,0.097);
    vec2 crook = mix(shoulder,tip,0.53)+vec2(0.0,0.077);
    vec2 crown = fork+vec2(-0.137,0.228);
    vec2 spur = knot+vec2(-0.211,0.143);
    vec2 elbow = spur+vec2(-0.149,-0.013);
    vec2 branch = crown+vec2(0.071,0.174);
    vec3 c = bg;
    vec2 flip = vec2(1.0,-1.0);
    float gust = 3.0*phase;
    vec2 msA[8] = vec2[8](elbow,elbow,spur,crown,crown,branch,branch,shoulder);
    const vec2 msD[8] = vec2[8](
        vec2(-0.221,0.091), vec2(-0.179,-0.121), vec2(-0.101,0.141), vec2(-0.261,0.047),
        vec2(-0.207,0.163), vec2(0.217,0.101), vec2(-0.181,0.091), vec2(0.113,-0.141)
    );
    const float msS[8] = float[8](0.31,0.71,0.17,0.81,0.37,0.73,0.23,0.59);
    for (int i = 0; i<8; i++) {
        c = mapleShoot(c,p*flip,msA[i]*flip,(msA[i]+msD[i])*flip,msS[i],gust,aa);
    }
    vec3 joint = vec3(1.0,0.0,0.01);
    vec2 grA[14] = vec2[14](
        vec2(-0.219,-0.053), vec2(0.197,-0.051), vec2(0.0,-0.014), ankle,
        knee, knot, knot, spur, fork, crown, fork, shoulder, crook, tip
    );
    vec2 grB[14] = vec2[14](
        vec2(0.017,0.047), vec2(0.017,0.047), ankle, knee,
        knot, fork, spur, elbow, crown, branch, shoulder, crook, tip, endGrain
    );
    vec2 grR[14] = vec2[14](
        vec2(0.009,0.067), vec2(0.013,0.063), vec2(0.081,0.059), vec2(0.059,0.049),
        vec2(0.051,0.046), vec2(0.046,0.041), vec2(0.023,0.009), vec2(0.009,0.0037),
        vec2(0.027,0.017), vec2(0.017,0.0041), vec2(0.039,0.029), vec2(0.029,0.026),
        vec2(0.026,0.024*span), vec2(0.024*span,0.012*span)
    );
    // Carry the grain down the first brush stroke. Its tapered end fits
    // inside the original limb, with no transverse line at the graft.
    for (int i = 0; i<14; i++) {
        joint = graft(joint,p,grA[i],grB[i],grR[i].x,grR[i].y);
    }
    vec3 etched = bark(c,joint,p,aa);
    float u = (p.x-tip.x)/(0.321*span);
    float gap = abs(p.y-tip.y+0.312*(p.x-tip.x));
    float along = smoothstep(0.0,0.31,u)*(1.0-smoothstep(0.057,0.113,gap));
    return mix(etched,c,along);
}

// The print's maple moves aside when the cranes pass. Recover its
// origin at a given stroke width so zoom only changes the ink width.
vec2 mapleOrigin(float aa) {
    float halfSpan = 0.5*resolution.x*aa+0.28;
    float clearWing = 0.0;
    for (int j = 0; j<2; j++) {
        float companion = float(j);
        float cycle = fract(time);
        float passT = fract(cycle+0.5+(0.132-0.239*companion)/(2.0*halfSpan));
        float margin = 2.0*passT*halfSpan-0.597;
        clearWing = max(clearWing,1.0-smoothstep(0.237,0.591,abs(margin)));
    }
    float sweep = 0.127*(travel-0.035)+0.094*(approach-0.56);
    float weight = 1.0-smoothstep(1.09,1.411,scaleFactor());
    float lift = weight*(0.291*clearWing+0.119*max(0.0,1.47-resolution.x*aa));
    sweep += weight*0.457*clearWing;
    float rise = (0.83+0.37*approach)*(0.082*(altitude-0.5)+0.019*sweep);
    return vec2(-0.5*resolution.x*aa-sweep,0.5*resolution.y*aa+lift+rise);
}

vec2 mapleJoint(vec2 q, float phase) {
    float bend = 0.11*breeze*q.x*q.x*sin(3.0*phase-6.0*q.x);
    return (0.83+0.37*approach)*vec2(q.x,bend-q.y);
}

vec3 foregroundMaple(vec3 bg, vec2 p, vec2 root, float phase, float aa) {
    if (p.x<root.x-0.63) { return bg; }
    vec2 origin = mapleOrigin(scaleFactor()/resolution.y);
    vec2 joint = vec2(-0.27,-0.043);
    vec2 tip = origin+mapleJoint(joint,phase);
    vec2 endGrain = origin+mapleJoint(mix(joint,vec2(0.051,0.057),0.33),phase);
    vec3 c = bankReeds(bg,vec2(p.x-root.x,p.y-root.y+0.046)/1.41,0.87,phase,aa/1.41);
    if (p.x>=tip.x-0.057) {
        c = maple(c,p+(mapleOrigin(aa)-origin),phase,aa);
    }
    return mapleTrunk(c,p-root,tip-root,endGrain-root,0.83+0.37*approach,phase,aa);
}

vec3 sidePines(vec3 bg, vec2 p, float facing, float phase, float aa) {
    vec3 c = bankReeds(bg,p,0.5+0.31*facing,phase,aa);
    for (int i = 0; i<2; i++) {
        float k = float(i)+1.0-facing;
        float seed = hashCell(ivec2(vec2(k,168.0)));
        float ht = 0.127+0.179*seed+0.18*(scaleFactor()-1.0);
        vec2 v = vec2(p.x-facing*(float(i)-0.5)*0.141,p.y-0.03)/ht;
        vec2 foot = vec2(v.x-trunk(0.0,seed,phase),v.y)*ht;
        float width = min(0.016,0.041*ht);
        float roots = twig(foot,vec2(0.0),vec2(-0.041,-0.051),width,0.0017,aa);
        roots = max(roots,twig(foot,vec2(0.0),vec2(0.031,-0.047),width,0.0021,aa));
        float tree = pine(v,seed,phase,aa/ht);
        c = mix(c,vec3(0.159,0.171,0.139),max(roots,tree));
    }
    return c;
}

// Curve a stand away from its bank. Along a ray from the original
// lens, p = hit.xy / u is invariant. Giving u a slope across the
// branches leaves their original projection intact. Substituting the
// viewing ray into u = unit + dot(bend, unit*p - root.xy) gives the
// quadratic below. Oblique rays can cross the crown twice.
vec2 standHits(vec3 eye, vec3 ray, vec3 root, float unit, vec2 bend, float projection, float maxT) {
    float start = (5.0-eye.z)*projection;
    float delta = -ray.z*projection;
    float offset = unit-dot(bend,root.xy);
    float a = delta*delta;
    float b = delta*(2.0*start-offset)-unit*dot(bend,ray.xy);
    float c = start*(start-offset)-unit*dot(bend,eye.xy);
    vec2 crossings = vec2(0.0);
    if (a<0.0000000001) {
        if (abs(b)>0.0000001) { crossings.x = -c/b; }
    } else {
        float disc = b*b-4.0*a*c;
        if (disc<=0.0) { return crossings; }
        float q = -0.5*(b+(2.0*step(0.0,b)-1.0)*sqrt(disc));
        crossings = vec2(q/a,c/q);
    }
    for (int j = 0; j<2; j++) {
        float t = crossings[j];
        if (t<=0.0 || t>=maxT || start+t*delta<0.0001 || eye.y+t*ray.y<root.y) {
            crossings[j] = 0.0;
        }
    }
    return crossings;
}

// Place each stand at the depth where its original base meets the
// lake. The units convert print coordinates to world distances.
vec3 foreground(vec3 bg, vec3 eye, vec3 ray, float maxT, float phase, float aa) {
    if (maxT<=0.0) { return bg; }
    float water = waterLevel();
    float page = scaleFactor();
    float extent = 0.5*resolution.x*(page/resolution.y);
    float base = -0.5*page;
    float size = (0.391+0.091*approach)*min(page,extent*1.23);
    float drift = (0.073-0.243*travel)*size/0.431;
    float shift = (travel-0.5)*0.711;
    float left = -extent-0.5405-shift;
    float right = extent+0.3815-shift;
    vec2 mapleFoot = vec2(-extent-1.091+0.113*(travel-0.5),base-0.043);
    vec3 unit = vec3(water)/(vec3(base)-vec3(0.024,0.055,0.089));
    vec3 plane = vec3(5.0)-unit*(5.0/5.77350269);
    vec3 oldPine = vec3((-extent+drift+0.093*size)*unit.x,water,plane.x);
    vec3 west = vec3(left*unit.y,water,plane.y);
    vec3 east = vec3(right*unit.y,water,plane.y);
    vec3 mapleRock = vec3(mapleFoot.x*unit.z,water,plane.z);

    vec3 nbP[4] = vec3[4](oldPine,west,east,mapleRock);
    float nbU[4] = float[4](unit.x*size*1.91,unit.y,unit.y,unit.z*1.41);
    const float nbS[4] = float[4](0.73,0.19,0.81,0.87);
    vec4 field = vec4(bg,maxT);
    for (int i = 0; i<4; i++) {
        field = nearBank(field,eye,ray,nbP[i],nbU[i],nbS[i],aa);
    }
    vec3 c = field.rgb;
    float projection = 5.77350269/5.0;
    vec2 black = standHits(eye,ray,oldPine,unit.x,vec2(0.641,-0.197/page),projection,field.a);
    vec2 westPines = standHits(eye,ray,west,unit.y,vec2(0.523,-0.147/page),projection,field.a);
    vec2 eastPines = standHits(eye,ray,east,unit.y,vec2(-0.523,-0.147/page),projection,field.a);
    vec2 red = standHits(eye,ray,mapleRock,unit.z,vec2(0.589,-0.147/page),projection,field.a);
    vec4 first = vec4(black.x,westPines.x,eastPines.x,red.x);
    vec4 second = vec4(black.y,westPines.y,eastPines.y,red.y);

    // Interleave the ink in ray order. A gap between leaves can expose
    // either another tree or the back of the same curved surface.
    for (int i = 0; i<8; i++) {
        vec4 depths = max(first,second);
        float t = max(max(depths.x,depths.y),max(depths.z,depths.w));
        if (t<=0.0) { break; }
        int layer = 3;
        if (t==depths.x) { layer = 0; }
        else if (t==depths.y) { layer = 1; }
        else if (t==depths.z) { layer = 2; }
        if (t==first[layer]) { first[layer] = 0.0; }
        else { second[layer] = 0.0; }
        vec3 hit = eye+ray*t;
        float u = (5.0-hit.z)*projection;
        vec2 p = hit.xy/u;
        float px = clamp(aa*1.15470054*t/u,0.00001,0.017);
        if (layer==0) {
            vec2 tree = vec2(p.x+extent-drift,p.y-base)/size-vec2(0.0,0.151);
            if (tree.x> -0.501 && tree.x<1.237 && tree.y<1.211) {
                c = blackPine(c,tree,phase,px/size).rgb;
            }
        } else if (layer==3) {
            if (p.x<1.11-extent) { c = foregroundMaple(c,p,mapleFoot,phase,px); }
        } else {
            float reach = 0.43+0.19*(page-1.0);
            float sideX = (layer==1) ? left : right;
            float sideFacing = (layer==1) ? -1.0 : 1.0;
            if (abs(p.x-sideX)<reach) {
                c = sidePines(c,vec2(p.x-sideX,p.y-base+0.055),sideFacing,phase,px);
            }
        }
    }
    return c;
}

// The gate, pools of lantern light and carp share lake coordinates.
// Water and trees reflect even when their source is outside the frame.
vec3 riverInk(vec3 reflected, vec3 hit, vec3 ray, float phase, float aa) {
    vec2 inkFlow = waterInk(hit);
    float waves = inkFlow.x;
    float reach = smoothstep(0.0,0.56,-ray.y);
    float softness = smoothstep(0.63,0.99,-ray.y);
    vec3 c = mix(reflected,vec3(0.493,0.537,0.461),0.18+0.35*reach+0.14*softness);
    c = mix(c,vec3(0.931,0.819,0.597),0.18);
    c += vec3(waves*(0.153+0.043*torrent))*smoothstep(0.0,0.15,-ray.y);

    float zoom = 0.887+0.221*approach;
    float u = hit.x/(5.77350269*zoom)+((travel-0.5)*0.349+0.007)/scaleFactor();
    float z = hit.z;
    float depth = abs(z)*0.073;
    float band = ray.x-0.013+0.103*waves;
    float warm = exp(-38.0*band*band)*smoothstep(0.33,0.81,-ray.z);
    float glitter = smoothstep(0.29,0.691,inkFlow.y+0.61*waves);
    c = mix(c,vec3(1.0,0.899,0.651),warm*(0.22+0.46*glitter));
    float dx = abs(u)-0.229+0.035*waves;
    float flare = exp(-1040.0*dx*dx-7.0*abs(depth-0.13));
    flare *= exp(-0.39*z*z)*smoothstep(0.32,0.79,abs(ray.z));
    float cuts = smoothstep(0.18,0.5,abs(waves)+0.18*inkFlow.y);
    c += vec3(0.79,0.372,0.086)*flare*cuts;
    c = mix(c,vec3(1.0,0.921,0.692),smoothstep(0.42,0.63,waves));

    if (abs(u)<0.89 && z>0.0 && z<3.55) {
        vec2 pond = vec2(hit.x*0.17320508,z*0.067);
        float pixelSize = scaleFactor()/resolution.y;
        for (int ci = 0; ci<2; ci++) {
            c = carp(c,pond,phase,1.0-float(ci),pixelSize,waves);
        }
    }
    return c;
}

vec4 drawWorld(vec2 pixel) {
    vec3 eye = printEye();
    vec3 ray = printRay(pixel);
    vec4 printed = texelFetch(printTex,ivec2(pixel),0);
    float phase = 6.28318530718*fract(time);
    float aa = 1.73205081*viewTanHalfFov*scaleFactor()/resolution.y;
    float lakeT = waterT(eye,ray);
    float maxT = lakeT;
    vec3 c = printed.rgb;
    // The shrine layer stores positive distance for direct hits,
    // negative distance beyond the lake for reflections, zero for sky.
    bool doRefl = false;
    vec3 hit = vec3(0.0);
    vec3 mirror = vec3(0.0);
    float stopT = 1e6;
    if (printed.a>0.0) {
        maxT = printed.a;
    } else if (lakeT<1e6) {
        doRefl = true;
        hit = eye+lakeT*ray;
        hit.y = waterLevel();
        mirror = waterBounce(hit,ray);
        if (printed.a<0.0) { stopT = -printed.a; }
    }
    for (int fgPass = 0; fgPass<2; fgPass++) {
        if (fgPass==0 && !doRefl) { continue; }
        vec3 fgEye = (fgPass==0) ? hit : eye;
        vec3 fgRay = (fgPass==0) ? mirror : ray;
        float fgMax = (fgPass==0) ? stopT : maxT;
        c = foreground(c,fgEye,fgRay,fgMax,phase,aa);
        if (fgPass==0) {
            float horizon = smoothstep(0.0,0.041,-ray.y);
            c = mix(printed.rgb,riverInk(c,hit,ray,phase,aa),horizon);
        }
    }
    vec2 p = sheet(pixel);
    c = leaves(c,p,phase,aa,0.0,0.0,eye,ray,maxT);
    float fleck = hashCell(ivec2(floor(pixel)))-0.5;
    float fibre = noise2(p*vec2(64.0,650.0))-0.5;
    float wash = strata(p*14.0)-0.5;
    vec3 paper = vec3(0.985,0.954,0.865);
    c = mix(paper,c,0.82+0.24*ink);
    c += (0.042*fleck+0.043*fibre+0.069*wash)*vec3(grain);
    return vec4(clamp(c,vec3(0.0),vec3(1.0)),1.0);
}

vec4 draw(vec2 pixel) {
    float weight = viewWeight();
    vec4 printed = vec4(0.0);
    if (weight<1.0) { printed = drawPrint(pixel); }
    if (weight==0.0) { return printed; }
    vec4 world = drawWorld(pixel);
    if (weight==1.0) { return world; }
    return mix(printed,world,weight);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(gl_FragCoord.xy)); }
