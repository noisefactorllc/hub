#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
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
out vec4 fragColor;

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

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

vec2 sheet(vec2 pixel) {
    return (pixel-0.5*resolution)*(scaleFactor()/resolution.y);
}

float stroke(float d, float r, float aa) {
    return 1.0-smoothstep(r-aa,r+aa,d);
}

// A wet stroke can turn sharply at the joint and taper to a dry point.

float brush(vec2 p, vec2 a, vec2 b, float ra, float rb) {
    vec2 axis = b-a;
    float along = clamp(dot(p-a,axis)/max(0.00001,dot(axis,axis)),0.0,1.0);
    return length(p-a-along*axis)-mix(ra,rb,along);
}

// The shoulder, wrist and tips follow the same stroke with a delay.
// The near and far wings separate in projection as the pair banks.
vec3 primaries(vec3 bg, vec2 q, float side, float beat, float bank, float aa) {
    float lead = sin(beat);
    float wrist = sin(beat-0.47);
    float curl = sin(beat-0.86);
    float tilt = side*bank;
    float lift = 0.46*lead+tilt;
    vec2 joint = vec2(-0.084+0.16*side,0.25*lift);
    vec2 shoulder = vec2(-0.053,0.015);
    vec2 bend = joint+vec2(0.114+0.134*side-0.063*cos(beat),0.31*(0.78*wrist+tilt));
    float fore = brush(q,shoulder,joint,0.093,0.118);
    float arm = brush(q,joint,bend,0.118,0.082);
    float wing = min(fore,arm);
    vec3 jet = vec3(0.024,0.043,0.047);
    vec3 shadow = vec3(0.46,0.55,0.514);
    vec3 feather = mix(vec3(0.824,0.84,0.746),vec3(1.0,0.977,0.863),0.5+0.5*side);
    float plume = 2.0;
    float barbs = 2.0;
    float groove = 2.0;
    for (int i = 0; i<9; i++) {
        float f = float(i)*0.125;
        float s = sin(3.14159265*f);
        vec2 base = mix(bend,joint,f*0.63)+vec2(0.018-0.116*f,0.0);
        vec2 tip = bend+vec2(0.20*side-0.548*f+0.038,0.52*(0.84*curl+tilt)*(1.0-0.46*f+0.19*s));
        tip += vec2(-0.039,0.04*side)*sin(beat-0.91-f*0.3);
        vec2 elbow = mix(base,tip,0.55)+vec2(0.019,0.025*lift);
        float shaft = min(brush(q,base,elbow,0.059,0.052),brush(q,elbow,tip,0.052,0.001));
        vec2 rootFeather = mix(shoulder,bend,0.74-0.63*f)+vec2(0.047,0.017*lift);
        vec2 quill = mix(elbow,base,0.66);
        barbs = min(barbs,brush(q,rootFeather,quill,0.002,0.011));
        plume = min(plume,shaft);
        groove = min(groove,brush(q,base,elbow,0.012,0.002));
    }
    vec3 tips = mix(jet,shadow,0.47*stroke(groove,0.0,aa));
    vec3 c = mix(bg,tips,stroke(plume,0.0,aa));
    vec2 aft = joint+vec2(-0.12,-0.011);
    float cover = min(wing,min(brush(q,aft,bend,0.079,0.069),brush(q,shoulder,aft,0.086,0.079)));
    c = mix(c,jet,stroke(cover,0.012,aa));
    float stripe = stroke(groove,0.0,aa)*smoothstep(-0.12,-0.029,cover);
    feather = mix(feather,shadow,0.47*stripe+0.22*smoothstep(-0.074,0.0,cover));
    feather = mix(feather,shadow,0.68*stroke(barbs,0.0,aa));
    return mix(c,feather,stroke(cover,-0.007,aa));
}

vec3 craneBody(vec3 bg, vec2 p, float x, float companion, float phase, float aa) {
    float glide = phase*2.0-0.68*companion;
    float beat = phase*(18.0+3.0*companion)+1.8*sin(glide)+0.97+1.61*companion;
    float y = 0.283+0.046*sin(glide)+0.017*cos(phase*3.0+companion)+0.073*companion-0.006*sin(beat-0.4);
    float span = (0.093+0.014*flock)*(1.0-0.32*companion);
    vec2 q = (p-vec2(x,y))/span;
    if (abs(q.x)>1.55 || abs(q.y)>1.55) { return bg; }
    float angle = 0.175*cos(glide)-0.104*sin(phase*3.0+companion);
    q = vec2(q.x*cos(angle)+q.y*sin(angle),q.y*cos(angle)-q.x*sin(angle));
    float bank = 0.49+0.13*sin(phase+companion);
    float px = 0.78*aa/span;
    vec3 c = primaries(bg,q,1.0,beat,bank,px);
    vec3 jet = vec3(0.021,0.043,0.052);
    vec3 cream = vec3(1.0,0.976,0.859);
    // Trailing legs and hooked toes turn slightly with the breeze.
    for (int i = 0; i<2; i++) {
        float k = float(i);
        vec2 heel = vec2(-0.90-0.064*k,-0.075+0.048*k+0.027*sin(glide+0.55*k));
        float leg = brush(q,vec2(-0.17,0.0),heel,0.014,0.007);
        float toe = brush(q,heel,heel-vec2(0.09,0.038),0.015,0.002);
        c = mix(c,jet,stroke(min(leg,toe),0.0,px));
    }
    float body = min(brush(q,vec2(-0.402,-0.016),vec2(-0.022,0.0),0.022,0.117),
                     brush(q,vec2(-0.022,0.0),vec2(0.201,0.013),0.117,0.058));
    c = mix(c,jet,stroke(body,0.011,px));
    c = mix(c,mix(vec3(0.655,0.72,0.69),cream,smoothstep(-0.092,-0.027,q.y)),stroke(body,-0.004,px));
    vec2 head = vec2(0.729,0.116+0.031*sin(glide));
    vec2 base = vec2(0.201,0.015);
    vec2 bend = vec2(0.456,0.123);
    vec2 bill = head+vec2(0.258,-0.018);
    float neck = min(brush(q,base,bend,0.051,0.027),brush(q,bend,head,0.027,0.031));
    float eye = length(q-head);
    c = mix(c,jet,stroke(min(neck,eye-0.048),0.004,px));
    c = mix(c,jet,stroke(brush(q,head,bill,0.021,0.0005),0.0,px));
    c = mix(c,cream,stroke(brush(q,bend+vec2(0.0,0.017),head+vec2(0.0,0.024),0.011,0.012),0.0,px));
    c = mix(c,vec3(0.91,0.078,0.024),stroke(length((q-head-vec2(-0.003,0.035))*vec2(0.65,1.0)),0.03,px));
    c = mix(c,cream,stroke(eye,0.010,px));
    c = mix(c,vec3(0.831,0.516,0.134),stroke(brush(q,head+vec2(0.039,0.009),bill,0.008,0.0),0.0,px));
    return primaries(c,q,-1.0,beat,bank,px);
}

float craneLeg(float companion, float halfSpan) {
    float cycle = fract(time);
    float passT = fract(cycle+0.5+(0.132-0.239*companion)/(2.0*halfSpan));
    return 2.0*passT-1.0;
}

vec3 crane(vec3 bg, vec2 p, float companion, float phase, float aa) {
    float halfSpan = 0.5*resolution.x*aa+0.28;
    float x = craneLeg(companion,halfSpan)*halfSpan;
    return craneBody(bg,p,x,companion,phase,aa);
}

// The first wash sets broad, asymmetric outcrops. Break only the
// shoulders with smaller ledges, leaving the valley open to the light.
float crown(float x, float centre, float width) {
    float v = (x-centre)/width;
    return exp(-v*v*(0.39+v*v*0.43));
}

float ridgePine(vec2 v, float seed, float aa) {
    if (abs(v.x)>0.79 || v.y< -0.19 || v.y>1.19) { return 0.0; }
    float x = v.x-0.31*(seed-0.5)*v.y-0.057*sin(7.77*v.y+12.93*seed);
    float d = max(abs(x)-0.041*(1.1-v.y),v.y-1.0);
    float height = v.y+0.119*abs(x);
    float indexY = floor(height*6.0);
    float h = abs(fract(height*6.0)-0.43)+0.251*(noise2(v*21.0)-0.5);
    float spread = (0.31+0.219*sin(indexY*18.37+seed*121.0))*(1.21-height);
    float width = abs(x-0.081*sin(17.41*indexY));
    float branch = max(0.161*(h-0.41),width-spread+0.217*h);
    branch = max(branch,max(0.211-height,height-1.09));
    return stroke(min(d,branch),0.0,aa);
}

float ridgeHeight(float x, float k) {
    float side = 2.0*step(0.0,x)-1.0;
    float reach = abs(x);
    float shoulder = smoothstep(0.127,0.471,reach-0.039*k);
    float high = 0.591-0.019*side+0.039*(k-3.0);
    float level = crown(reach,high,0.119);
    float ridge = strata(vec2(x*4.117,21.71*k));
    float grit = noise2(vec2(x*33.17,13.71*k));
    float height = -0.081-0.023*k+(0.197+0.016*k)*shoulder;
    height += 0.039*cos(17.0*x+4.71*k)+(ridge-0.47)*(0.149+0.151*shoulder);
    if (k>2.5) {
        float mass = 0.203*level+0.131*crown(reach,0.416,0.077)+0.107*crown(reach,0.833,0.129);
        height = -0.137+0.119*shoulder+mass*(0.901-0.15*side)+0.133*(ridge-0.49);
    }
    height += (grit-0.53)*0.031;
    return height;
}

vec4 mountain(vec2 p, float k, float phase, float aa) {
    float shift = (travel-0.5)*(0.039+0.077*k);
    float x = p.x+shift;
    float side = 2.0*step(0.0,x)-1.0;
    float reach = abs(x);
    float shoulder = smoothstep(0.127,0.471,reach-0.039*k);
    float high = 0.591-0.019*side+0.039*(k-3.0);
    float height = ridgeHeight(x,k);
    float d = height-p.y;
    if (d< -0.159) { return vec4(0.0); }
    float skew = x+side*(0.137*p.y+0.217*p.y*p.y);
    float chisel = strata(vec2(skew*18.1,p.y*13.17+21.0*k));
    float chip = noise2(vec2(x*131.0,113.0*p.y));
    float contour = d+0.057*(chisel-0.417)+0.007*(chip-0.511);
    float edge = smoothstep(-aa,aa,contour);
    float copse = 0.0;
    if (k>1.5 && shoulder>0.1 && abs(d)<0.154) {
        float id = floor(x*8.0);
        float seed = hashCell(ivec2(vec2(id,k+51.0)));
        float crownX = (id+0.41+0.17*seed)/8.0;
        float h = 0.033+0.026*seed;
        float rootY = ridgeHeight(crownX,k)-0.019;
        vec2 b = vec2(x-crownX,p.y-rootY);
        copse = ridgePine(b/h,seed,aa/h)*smoothstep(0.071,0.457,shoulder);
    }
    if (edge+copse<=0.0) { return vec4(0.0); }
    vec2 uv = vec2(skew*13.0,3.7*p.y+11.37*k);
    float shelf = strata(vec2(x*9.17,27.1*p.y+11.31*k));
    float folded = uv.x+0.691*(chisel-0.49)+0.361*shelf+0.131*sin(uv.y*7.0+5.31*noise2(uv));
    float tilt = fract(folded-0.31*side*uv.y);
    float plane = smoothstep(0.09,0.611,tilt)*(1.0-smoothstep(0.831,1.0,tilt));
    if (side>0.0) { plane = 1.0-plane; }
    float exposed = noise2(uv);
    float roll = 0.5-0.44*clamp((reach-high)*8.11,-1.0,1.0);
    float shade = smoothstep(0.287,0.731,0.103*plane+0.317*exposed+0.437*chisel+0.153*roll);
    float overlap = smoothstep(0.431,0.617,shelf);
    vec3 slate = mix(vec3(0.237,0.257,0.217),vec3(0.641,0.641,0.511),shade);
    vec3 col = mix(slate,vec3(0.937,0.797,0.637),shade*(0.691+0.29*chisel));
    col *= 0.811+0.091*overlap+0.131*chip+0.179*chisel;
    float fault = stroke(abs(tilt-0.143),0.019,13.0*aa);
    float split = stroke(abs(shelf-0.457),0.023,0.037);
    col *= 1.0-0.593*fault*(1.0-smoothstep(0.29,0.63,chisel))-0.197*split*exposed;
    col = mix(col,vec3(0.251,0.311,0.207),0.819*smoothstep(0.511,0.771,shelf+0.241*(chip-0.5))*smoothstep(0.451,0.617,chisel));
    col = mix(col,vec3(0.167,0.201,0.146),copse*0.93);
    edge = max(edge,copse);
    // A split lip of pale water breaks into spray on the lower ledge.
    if (k>2.5 && abs(reach-0.467)<0.091) {
        float seam = reach-0.467-0.029*side;
        float fallY = 0.087-0.017*side;
        float stream = seam-0.0011*sin(47.1*p.y+k)-0.039*(p.y-fallY);
        float water = noise2(vec2(517.0*stream+11.71*k,0.71));
        float span = 0.006+0.013*torrent+0.0041*water;
        float fall = stroke(abs(stream),span,aa);
        float run = 0.811+0.189*sin(197.0*p.y+phase*11.0+9.0*water);
        float strand = 0.71+0.29*smoothstep(0.23,0.657,water);
        strand *= 1.0-0.371*stroke(abs(stream-0.317*span),0.0017,aa);
        fall *= smoothstep(-0.017,0.021,fallY-p.y+0.013*water);
        col = mix(col,vec3(1.0,0.981,0.883),fall*run*strand);
    }
    vec3 cloud = vec3(0.941,0.883,0.761);
    vec2 drift = vec2(0.331*sin(phase+k),0.317*cos(phase));
    float smoke = strata(p*vec2(5.11,27.1)+drift+vec2(5.19*k));
    float fog = smoothstep(0.017,0.171,-p.y+0.026*k+0.137*(smoke-0.5));
    float fade = 0.209+0.209*k+0.211*shoulder;
    float strength = fade*(1.0-0.89*fog)*(1.0-0.371*mist);
    vec3 mistColor = mix(cloud,vec3(0.821,0.851,0.811),0.19+0.111*k);
    return vec4(mix(mistColor,col,strength),edge);
}
vec3 skyPaint(vec2 p, float phase, float aa, float elevation) {
    vec2 sun = vec2(0.013-0.051*(travel-0.5),0.223+0.093*(solar-0.5));
    vec3 paper = vec3(0.997,0.947,0.811);
    float n = strata(p*vec2(2.4,13.0)+vec2(sin(phase),0.32*cos(phase)));
    vec3 c = mix(paper,vec3(0.803,0.671,0.491),smoothstep(0.017,0.661,elevation+0.151*(n-0.5)));
    float dist = length(p-sun);
    float radius = 0.181+0.051*approach;
    float grainWash = strata(p*vec2(27.1,33.1));
    float disc = stroke(dist+0.0027*(grainWash-0.41),radius,aa);
    float pool = smoothstep(-0.173,0.141,p.y-sun.y);
    vec3 cinnabar = mix(vec3(1.0,0.727,0.51),vec3(0.881,0.293,0.217),pool);
    cinnabar += vec3(0.191,0.237,0.163)*(grainWash-0.511);
    c = mix(c,cinnabar,disc);
    float cloud = strata(p*vec2(4.6,70.0)+vec2(1.5*sin(phase),cos(phase)));
    float ribbon = exp(-47.0*(elevation-0.201)*(elevation-0.201));
    c = mix(c,paper,(0.231+0.59*ribbon)*smoothstep(0.503,0.781,0.46*n+0.54*cloud));
    c += vec3(0.113*(n-0.5));
    // A distant flock wheels in front of the sun.
    vec2 flight = p-vec2(0.458*cos(phase+1.1)-0.096,0.344+0.055*sin(phase));
    if (abs(flight.x)<0.31 && abs(flight.y)<0.24) {
        for (int i = 0; i<18; i++) {
            float k = float(i);
            float seed = hashCell(ivec2(vec2(k,71.0)));
            float v = (k-8.5)/8.5;
            vec2 q = flight-vec2(v*0.24+0.023*sin(k+phase),-0.11*abs(v)+0.12*(seed-0.5)+0.06*sin(phase*2.0+v*1.9));
            float span = (0.005+0.011*seed)*(0.58+flock);
            float u = abs(q.x)/span;
            if (u>=1.08) { continue; }
            float beat = sin(phase*11.0+7.0*seed);
            float f = q.y-span*(0.67*beat*u+0.34*sin(3.14*u)+0.14*q.x/span);
            float wing = stroke(abs(f),span*0.114*max(0.0,1.0-u),aa*0.66)*(1.0-smoothstep(0.78,1.08,u));
            c = mix(c,vec3(0.045,0.068,0.063),wing);
        }
    }
    return c;
}

vec3 sky(vec2 p, float phase, float aa) {
    return skyPaint(p,phase,aa,p.y);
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

vec4 drawPrint(vec2 pixel) {
    vec2 p = printPoint(pixel,-75.0);
    float aa = scaleFactor()/resolution.y;
    float phase = 6.28318530718*fract(time);
    float waterline = -0.291-0.073*(altitude-0.5);
    if (p.y<waterline-0.011-aa) { return vec4(0.0,0.0,0.0,1.0); }
    float farWater = -0.131-0.031*(altitude-0.5);
    float depth = max(0.0,farWater-p.y);
    vec2 q = p;
    float waves = 0.0;
    if (depth>0.0) {
        vec2 flow = vec2(0.431*sin(phase),0.719*cos(phase));
        waves = strata(p*vec2(9.17,157.71)+flow)-0.49;
        q += vec2(0.053*waves,depth*(2.15+1.111*waves));
    }
    vec2 land = q*mix(1.05,0.92,approach)+vec2(0.0,0.03*(altitude-0.5));
    vec3 c = vec3(0.0);
    float clearPaper = 1.0;
    for (int i = 3; i>=0; i--) {
        vec4 layer = mountain(land,float(i),phase,aa);
        c += layer.rgb*(clearPaper*layer.a);
        clearPaper *= 1.0-layer.a;
        if (clearPaper<=0.0) { break; }
    }
    if (clearPaper>0.0) { c += clearPaper*sky(q,phase,aa); }
    if (depth>0.0) {
        float reach = smoothstep(0.0,0.211,depth);
        c = mix(c,vec3(0.471,0.571,0.531),0.141+0.417*reach);
        float glitter = exp(-19.0*(q.x+waves*0.117)*(q.x+waves*0.117));
        c = mix(c,vec3(0.977,0.831,0.553),glitter*(0.39+waves));
        c += vec3(0.37*waves+0.117*smoothstep(0.091,0.331,waves));
    }
    c = crane(c,p,1.0,phase,aa);
    c = crane(c,p,0.0,phase,aa);
    return vec4(c,1.0);
}

// Project the sun and distant flock onto their original bearing.
// Overhead the fibres cross a plane so the wash has no pole.
vec3 worldSky(vec3 ray, float phase, float aa) {
    vec2 gust = vec2(sin(phase),0.32*cos(phase));
    vec2 wind = vec2(1.5*gust.x,cos(phase));
    vec3 paper = vec3(0.997,0.947,0.811);
    vec3 ochre = vec3(0.803,0.671,0.491);
    float cap = smoothstep(0.53,0.68,ray.y);
    vec3 overhead = vec3(0.0);
    if (cap>0.0) {
        vec2 fibre = ray.xz/(ray.y+0.23);
        float wash = strata(fibre*vec2(2.4,13.0)+gust);
        float wisp = strata(fibre*vec2(4.6,70.0)+wind);
        float veil = smoothstep(0.503,0.781,0.46*wash+0.54*wisp);
        overhead = mix(ochre,paper,0.231*veil)+vec3(0.113*(wash-0.5));
        if (cap>=1.0) { return overhead; }
    }
    float front = smoothstep(0.47,0.65,-ray.z);
    vec3 sunward = vec3(0.0);
    if (front>0.0) {
        sunward = skyPaint(ray.xy*(0.8660254/(-ray.z)),phase,aa/(-ray.z),0.94*ray.y);
        if (front>=1.0) { return mix(sunward,overhead,cap); }
    }
    vec2 high = vec2(ray.x+0.27*ray.z,ray.y+0.17*ray.z);
    vec2 low = vec2(ray.z-0.39*ray.x,ray.y-0.083*ray.x);
    float n = strata(high*vec2(2.41,13.0)+gust);
    float cloud = strata(low*vec2(4.6,70.0)+wind);
    float height = 0.94*ray.y;
    float ribbon = exp(-47.0*(height-0.201)*(height-0.201));
    vec3 c = mix(paper,ochre,smoothstep(0.017,0.661,height+0.151*(n-0.5)));
    c = mix(c,paper,(0.231+0.59*ribbon)*smoothstep(0.503,0.781,0.46*n+0.54*cloud));
    return mix(mix(c+vec3(0.113*(n-0.5)),sunward,front),overhead,cap);
}

// The most distant hills meet the water at the horizon. Set their
// silhouettes by bearing so the openings between ridges continue behind us.
vec3 distantHills(vec3 skyColor, vec3 ray, float phase, float aa) {
    if (ray.y>0.22) { return skyColor; }
    float run = max(0.001,length(ray.xz));
    vec2 bearing = ray.xz/run;
    float elevation = ray.y/run;
    float opening = smoothstep(0.90,1.0,-bearing.y);
    vec3 haze = vec3(0.912,0.861,0.739);
    vec3 c = skyColor;
    for (int i = 0; i<2; i++) {
        float k = float(i);
        vec2 axis = bearing*vec2(7.3,9.1)+vec2(18.37*k,-11.51*k);
        float fold = strata(axis);
        float grit = strata(axis*4.31);
        float height = 0.034+0.129*fold+0.043*(grit-0.5)-0.041*k;
        height *= 1.0-0.64*opening;
        float cover = smoothstep(-aa*1.25,aa*1.25,height-elevation);
        if (cover<=0.0) { continue; }
        vec2 slope = vec2(0.31,0.72)*elevation;
        float crag = strata(3.3*axis+18.13*slope);
        float vapor = strata(0.43*axis+vec2(0.33*sin(phase),elevation*51.7));
        float wash = smoothstep(0.18,0.83,0.63*crag+0.37*grit);
        vec3 rock = mix(vec3(0.493,0.523,0.457),vec3(0.919,0.827,0.681),wash);
        float reveal = smoothstep(-0.026,0.103,elevation+0.061*(vapor-0.5));
        float weight = (0.21+0.23*k)*(1.0-0.38*mist)*(0.14+0.86*reveal);
        c = mix(c,mix(haze,rock,weight),cover);
    }
    return c;
}

// Follow the print across the front of the lake. Beyond the margins
// the birds bank around the back, meeting at equal speed across the loop.
vec3 flyingCrane(vec3 bg, vec3 eye, vec3 ray, float limit, float companion, float phase, float aa) {
    float halfSpan = 0.5*resolution.x*(scaleFactor()/resolution.y)+0.28;
    float leg = craneLeg(companion,halfSpan);
    float start = min(0.84,1.0-0.18/halfSpan);
    float bank = max(0.0,(abs(leg)-start)/(1.0-start));
    float heading = 3.14159265359*sign(leg)*bank*bank*(2.0-bank);
    float x = leg*halfSpan*(1.0-smoothstep(0.0,1.0,bank));
    float radius = 7.13+1.16*companion;
    vec3 normal = vec3(sin(heading),0.0,-cos(heading));
    float cosine = dot(ray,normal);
    if (abs(cosine)<0.00001) { return bg; }
    vec3 offset = eye-vec3(0.0,0.0,5.0);
    float t = (radius-dot(offset,normal))/cosine;
    if (t<=0.0 || t>=limit) { return bg; }
    vec3 hit = offset+ray*t;
    vec2 p = vec2(dot(hit.xz,vec2(-normal.z,normal.x)),hit.y)*(0.8660254/radius);
    return craneBody(bg,p,x,companion,phase,aa*t/radius);
}

// The inner and outer cylinders bound the width of each range. Divide
// the chord at its closest approach so the crossings stay in depth order.
vec2 ridgeSpan(vec3 eye, vec3 ray, float radius, float side, float lake) {
    vec2 offset = eye.xz-vec2(0.0,5.0);
    float nearT = 0.0;
    float farT = lake;
    float top = 0.81*radius;
    if (ray.y>0.000001) { farT = min(farT,(top-eye.y)/ray.y); }
    if (ray.y< -0.000001) { nearT = max(nearT,(top-eye.y)/ray.y); }
    if (eye.y<waterLevel()) {
        if (ray.y<=0.0) { return vec2(0.0); }
        nearT = max(nearT,(waterLevel()-eye.y)/ray.y);
    }
    if (nearT>=farT) { return vec2(0.0); }
    float a = dot(ray.xz,ray.xz);
    float inner = 0.82*radius;
    float outer = 1.18*radius;
    if (a<0.00000001) {
        float reach = length(offset);
        if (side<0.0 || reach<inner || reach>outer) { return vec2(0.0); }
    } else {
        float along = dot(offset,ray.xz);
        float crossD = offset.x*ray.z-offset.y*ray.x;
        float outerD = a*outer*outer-crossD*crossD;
        if (outerD<=0.0) { return vec2(0.0); }
        float hi = sqrt(outerD);
        float lo = sqrt(max(0.0,a*inner*inner-crossD*crossD));
        float mid = 0.5*side*(hi+lo)-along;
        float halfLen = 0.5*(hi-lo);
        nearT = max(nearT,(mid-halfLen)/a);
        farT = min(farT,(mid+halfLen)/a);
    }
    return vec2(nearT,farT);
}

// Stagger neighbouring valleys. Overlap adjacent strokes where they meet.
vec4 ridgeArc(vec3 hit, float k) {
    vec2 across = hit.xz-vec2(0.0,5.0);
    float reach = length(across);
    vec2 unit = across/reach;
    float turn = atan(unit.x,-unit.y);
    float opening = 1.0+unit.y;
    turn += opening*(0.082*(3.0-k)+0.093*sin(2.0*turn+1.83*k));
    float interval = 2.09439510239;
    float arc = interval*(fract(turn/interval+0.5)-0.5);
    float lift = opening*(0.037*sin(5.0*turn+3.7*k)+0.041*cos(3.0*turn-1.23*k));
    float overlap = 0.5*smoothstep(0.88,0.5*interval,abs(arc));
    return vec4(arc,0.8660254*hit.y/reach,lift,overlap);
}

vec2 ridgePoint(vec4 info, float adjacent) {
    float arc = info.x-adjacent*sign(info.x)*2.09439510239;
    float x = 0.8660254*arc*(1.0+0.34*arc*arc);
    float y = info.y*(1.0+0.47*arc*arc)-info.z;
    return vec2(x,y)*mix(1.05,0.92,approach)+vec2(0.0,0.03*(altitude-0.5));
}

// The painted crest gives the height along the spine. Both slopes
// fall to the water in a rounded profile across it.
float ridgeGap(vec3 hit, float radius, float k) {
    float across = (length(hit.xz-vec2(0.0,5.0))-radius)/(0.18*radius);
    vec4 info = ridgeArc(hit,k);
    vec2 p = ridgePoint(info,0.0);
    float shift = (travel-0.5)*(0.039+0.077*k);
    float gap = ridgeHeight(p.x+shift,k)-p.y;
    if (info.w>0.0) {
        vec2 q = ridgePoint(info,1.0);
        gap = mix(gap,ridgeHeight(q.x+shift,k)-q.y,info.w);
    }
    return gap-across*across;
}

float ridgeT(vec3 eye, vec3 ray, vec2 span, float radius, float k) {
    float steps = ceil(4.0+13.0*(span.y-span.x)/radius);
    float best = -0.08;
    float nearest = -1.0;
    float stepT = (span.y-span.x)/steps;
    float previous = ridgeGap(eye+ray*span.x,radius,k);
    for (int j = 1; j<=32; j++) {
        if (float(j)>steps) { break; }
        float t = span.x+float(j)*stepT;
        float gap = ridgeGap(eye+ray*t,radius,k);
        // Only a crossing into the rock is a front face. An eye inside
        // the range clears the current slope before seeing the next one.
        if (previous<0.0 && gap>=0.0) {
            float lo = t-stepT;
            float hi = t;
            for (int b = 0; b<4; b++) {
                float mid = 0.5*(lo+hi);
                if (ridgeGap(eye+ray*mid,radius,k)>=0.0) { hi = mid; }
                else { lo = mid; }
            }
            return hi;
        }
        if (gap>previous && gap>best && gap<0.0) {
            best = gap;
            nearest = t;
        }
        previous = gap;
    }
    // Allow the pine tips and chipped silhouette to extend above the rock.
    return nearest;
}

vec4 cliffFace(vec3 hit, float radius, float k, float phase, float aa) {
    vec4 info = ridgeArc(hit,k);
    float across = (length(hit.xz-vec2(0.0,5.0))-radius)/(0.18*radius);
    float slope = across*across;
    float gap = ridgeGap(hit,radius,k);
    float fringe = slope*(1.0-smoothstep(-0.013,0.0,gap));
    vec4 layer = vec4(0.0);
    for (int s = 0; s<2; s++) {
        if (s==1 && info.w<=0.0) { break; }
        vec2 pt = ridgePoint(info,float(s));
        vec4 m = mountain(pt+vec2(0.0,fringe),k,phase,aa);
        if (s==0) {
            layer = m;
        } else {
            float cover = mix(layer.a,m.a,info.w);
            vec3 paint = mix(layer.rgb*layer.a,m.rgb*m.a,info.w);
            layer = vec4(paint/max(cover,0.00001),cover);
        }
    }
    return layer;
}

vec4 drawWorld(vec2 pixel) {
    vec3 eye = printEye();
    vec3 ray = printRay(pixel);
    float phase = 6.28318530718*fract(time);
    float aa = 1.73205081*viewTanHalfFov*scaleFactor()/resolution.y;
    float lake = waterT(eye,ray);
    vec3 result = vec3(0.0);
    float transmission = 1.0;
    float initialLake = lake;
    float directLimit = lake;
    for (int bounce = 0; bounce<2; bounce++) {
        vec3 c = vec3(0.0);
        float clearPaper = 1.0;
        float limit = lake;
        // Traverse each slope in depth order, including the far bank.
        for (int i = 0; i<8; i++) {
            float k = float(i);
            float side = -1.0;
            if (i>=4) { k = float(7-i); side = 1.0; }
            float radius = 67.0+(3.0-k)*(25.0+8.9*(3.0-k));
            vec2 span = ridgeSpan(eye,ray,radius,side,lake);
            if (span.y<=span.x) { continue; }
            float t = ridgeT(eye,ray,span,radius,k);
            if (t<=0.0) { continue; }
            vec4 layer = cliffFace(eye+t*ray,radius,k,phase,aa*t/radius);
            c += layer.rgb*(clearPaper*layer.a);
            clearPaper *= 1.0-layer.a;
            if (layer.a>0.5) { limit = min(limit,t); }
            if (clearPaper<=0.0) { break; }
        }
        if (lake>=1e6 && clearPaper>0.0) {
            c += clearPaper*distantHills(worldSky(ray,phase,aa),ray,phase,aa);
            clearPaper = 0.0;
        }
        if (bounce==0) {
            directLimit = limit;
        } else {
            for (int ci = 0; ci<2; ci++) {
                c = flyingCrane(c,eye,ray,limit,1.0-float(ci),phase,aa);
            }
        }
        result += transmission*c;
        transmission *= clearPaper;
        if (transmission<=0.0) { break; }
        eye += lake*ray;
        eye.y = waterLevel();
        ray = waterBounce(eye,ray);
        lake = 1e6;
    }
    vec3 directEye = printEye();
    vec3 directRay = printRay(pixel);
    for (int ci = 0; ci<2; ci++) {
        result = flyingCrane(result,directEye,directRay,directLimit,1.0-float(ci),phase,aa);
    }
    float distanceToRock = 0.0;
    if (directLimit<initialLake) { distanceToRock = min(4096.0,directLimit); }
    return vec4(result,distanceToRock);
}

vec4 draw(vec2 pixel) {
    float weight = viewWeight();
    vec4 printed = vec4(0.0);
    if (weight<1.0) { printed = drawPrint(pixel); }
    if (weight==0.0) { return printed; }
    vec4 world = drawWorld(pixel);
    if (weight==1.0) { return world; }
    return vec4(mix(printed.rgb,world.rgb,weight),world.a);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
