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
uniform float dawn;
uniform float patina;
uniform float mist;
uniform float rings;
uniform float ripples;
uniform float petals;
uniform float motes;
uniform float focus;
uniform sampler2D atlasTex;
uniform sampler2D chaseTex;
uniform sampler2D bedsTex;
uniform sampler2D reedsTex;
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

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

float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
float clockPhase() { return 6.28318530718*fract(time); }
vec3 camera() {
    float t = clockPhase();
    return vec3((travel-0.5)*1.72,0.638+0.29*(altitude-0.5)+0.033*sin(3.0*t),1.96*(approach-0.5));
}

vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float upright = 1.0-smoothstep(0.6,1.48,resolution.x/resolution.y);
    vec2 p = turn((uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.16),0.014*sin(2.0*t));
    vec2 yz = turn(vec2(p.y,0.989+0.028*upright),-0.096-0.068*upright+0.016*cos(2.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),0.084*(travel-0.5)-0.205*upright+0.014*sin(t));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// Yaw defines the axes of the valley. The small pitch and roll
// still belong to the camera on board.
vec3 heading(vec3 forward) {
    return normalize(vec3(forward.x,0.0,forward.z));
}
vec3 station(vec3 eye) {
    if (!rigChanged()) { return eye; }
    vec3 ahead = heading(viewRay(vec2(0.5)));
    return rigOrigin(eye,vec3(ahead.z,0.0,-ahead.x),vec3(0.0,1.0,0.0),ahead,4.2);
}
vec3 gaze(vec2 uv) {
    if (!rigChanged()) { return viewRay(uv); }
    vec3 ahead = heading(viewRay(vec2(0.5)));
    vec3 ray = viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5));
    return rigDirection(ray,vec3(ahead.z,0.0,-ahead.x),vec3(0.0,1.0,0.0),ahead);
}

vec3 sunway() {
    return normalize(vec3(-0.367,0.142+0.168*dawn,1.0));
}

vec4 fieldAt(vec2 p) {
    vec2 q = abs(fract(p/9.0)*2.0-vec2(1.0))*766.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(atlasTex,i,0),texelFetch(atlasTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(atlasTex,i+ivec2(0,1),0),texelFetch(atlasTex,i+ivec2(1,1),0),f.x),f.y);
}
float summit(float x, float width) {
    float d = abs(x)/width;
    return 1.0/sqrt(1.0+sq(sq(d)));
}

// A V of egrets crosses the pass. The outer primaries open behind the
// elbow on the downstroke, slightly out of phase from bird to bird.
float feather(vec2 q, vec2 a, vec2 b, float r0, float r1) {
    vec2 v = b-a;
    float f = sat(dot(q-a,v)/max(0.00001,dot(v,v)));
    return length(q-a-f*v)-mix(r0,r1,f);
}

vec3 flight(vec3 base, vec3 eye, vec3 ray, float t) {
    vec3 result = base;
    if (ray.z<=0.0 || ray.y < 0.071 || ray.y > 0.489) { return result; }
    for (int j = 0; j < 5; j++) {
        float k = float(j);
        float side = 1.0-4.0*fract(0.5*k);
        float z = 27.0+1.61*k+4.17*sin(t+0.1);
        float d = (z-eye.z)/max(0.1,ray.z);
        vec3 bird = vec3(-0.73+3.43*sin(t+0.016*k)-0.151*k,7.51+0.37*k+0.585*cos(t*2.0+0.44*k),z);
        bird.x += side*k*1.104;
        bird.y += side*0.537+0.068*sin(14.0*t+k);
        vec2 q = (eye.xy+d*ray.xy-bird.xy)*1.396;
        if (abs(q.x) > 1.19 || abs(q.y) > 1.11) { continue; }
        float beat = t*14.0+1.146*k+0.36*cos(t*2.0+k);
        float stroke = sin(beat);
        vec2 v = turn(q,0.15*sin(3.0*t+1.47*k));
        vec2 a = vec2(abs(v.x),v.y);
        vec2 elbow = vec2(0.464,0.137+0.27*stroke);
        vec2 tip = vec2(1.004-0.28*sq(stroke),0.109+0.687*sin(beat-0.45));
        float wing = min(feather(a,vec2(0.0),elbow,0.044,0.084),feather(a,elbow,tip,0.082,0.002));
        float body = length(q*vec2(0.49,1.0))-0.112;
        float throat = feather(q,vec2(0.0,0.025),vec2(0.043,0.169),0.043,0.062);
        float beak = feather(q,vec2(0.044,0.146),vec2(0.253,0.124),0.033,0.004);
        float tail = feather(q,vec2(-0.057,-0.029),vec2(-0.347,0.003),0.067,0.021);
        float contour = min(min(min(body,throat),wing),min(beak,tail));
        float day = sat(0.42+1.6*v.y+0.27*stroke+0.19*v.x);
        vec3 white = mix(vec3(0.531,0.362,0.224),vec3(2.2,1.33,0.927),day);
        white += vec3(0.476,0.322,0.154)*smoothstep(-0.06,0.0,contour);
        white *= mix(0.58,1.0,smoothstep(-0.019,0.044,q.y+0.029*stroke));
        float mask = 1.0-smoothstep(-0.041,0.041,contour);
        result = mix(result,white,mask*smoothstep(0.0,11.0,d));
    }
    return result;
}

// Camera and reflected rays use the same depth planes. A rounded summit
// breaks into almost vertical walls below the forest.
float tower(float x, float w) {
    float k = sq(x/w);
    return inversesqrt(1.0+sq(k)*(0.71+0.29*k));
}

float terrace(float x, int j) {
    if (j==0) { return 0.099+0.183*summit(x+0.071,0.173)+0.391*summit(x-0.697,0.222); }
    if (j==1) { return 0.021+0.151*tower(x+0.127,0.178)+0.237*summit(x-0.074,0.211)+0.41*summit(x-0.717,0.158); }
    if (j==2) { return 0.029+0.377*tower(x-0.322,0.193)+0.17*summit(x-0.197,0.179)+0.337*tower(x-0.69,0.165); }
    if (j==3) { return 0.038+0.461*tower(x+0.804,0.217)+0.119*tower(x+0.883,0.121)+0.553*tower(x-0.97,0.33); }
    return -0.076+0.499*tower(x+0.998,0.352)+0.203*summit(x-0.016,0.194)+0.288*tower(x-0.582,0.315);
}

// The nearest crowns obscure the fluted limestone. Overlap lobes at the
// cell corners and use their upper envelope for light and self-shadow.
vec3 canopy(vec2 p, float relief) {
    vec2 i = floor(p);
    vec2 q = p-i;
    float crown = -2.0;
    vec2 d = vec2(0.0);
    for (int k = 0; k<4; k++) {
        vec2 v = vec2(float(k%2),float(k/2));
        float r = hashCell(ivec2(i+v));
        vec2 a = q-v-0.31*(vec2(r,fract(31.139*r))-vec2(0.5));
        float ball = sq(0.431+0.319*r)-dot(a,a);
        if (ball>crown) { d = a; crown = ball; }
    }
    return vec3(d,sqrt(max(0.0,crown+0.19*relief)));
}

float bench(vec2 q, int j, float f) {
    float h = terrace(q.x,j);
    if (rigChanged() && abs(q.x)>2.29) {
        // Each limestone bench continues around the lake, with
        // independent spires at the inside of each distant bend.
        float spacing = 0.97+0.091*f;
        float section = floor(q.x/spacing-0.71*f);
        float rise = 0.0;
        for (int side = -1; side<=1; side++) {
            float cell = section+float(side);
            vec4 detail = fieldAt(vec2(0.593*cell,0.673*f+2.316));
            float crest = (cell+0.71*f+0.31+0.33*detail.z)*spacing;
            float width = 0.111+0.275*detail.w;
            float drum = tower(q.x-crest,width);
            float buttress = summit(q.x-crest-0.16,width*0.91);
            rise += (0.35+0.49*detail.y)*(drum+buttress*0.45);
        }
        h += leaving()*smoothstep(2.29,2.94,abs(q.x))*(rise-0.079*f);
    }
    if (j==3 && q.x<0.0) { h += 0.031*tower(q.x+0.674,0.092); }
    return h;
}

vec3 landscape(vec3 eye, vec3 ray, float t, vec2 p, float stitch) {
    vec3 light = sunway();
    float sep = length(ray-light);
    float air = exp(-sep*4.15);
    vec2 weather = vec2(1.19*p.x+0.077*sin(t),3.19*p.y+0.091*cos(t));
    vec4 bulk = fieldAt(weather+vec2(0.173,4.13));
    vec2 curl = weather*vec2(1.22,1.87)+0.086*bulk.yx;
    vec4 cloud = fieldAt(curl);
    vec4 billow = fieldAt(curl+vec2(0.001,-0.017));
    float edge = sat(0.471+4.31*(cloud.y-billow.y)+0.13*cloud.z);
    float vapor = 0.711*cloud.y+0.231*cloud.x+0.17*bulk.y+0.091*cloud.z;
    float high = smoothstep(0.171,0.587,p.y+0.087*(bulk.x-0.5));
    vec3 sky = mix(vec3(2.19,0.419,0.117),vec3(1.057,0.431,0.491),high);
    vec3 clouds = mix(vec3(0.631,0.311,0.391),vec3(1.59,0.547,0.342),edge);
    clouds += vec3(0.571,0.244,0.16)*(cloud.z+0.81*sat(bulk.z-0.4));
    sky = mix(sky,clouds,0.96*smoothstep(0.424,0.767,vapor)*smoothstep(0.211,0.517,p.y));
    sky += vec3(1.39,0.253,0.061)*air+vec3(2.17,0.627,0.08)*exp(-25.0*sep);
    sky += vec3(14.0,7.3,2.01)*(1.0-smoothstep(0.0151,0.0179,sep));
    if (p.y>0.91+0.4*leaving()) { return sky; }
    for (int j = 0; j<5; j++) {
        float f = float(j);
        float z = 507.0/(1.0+0.534*f*f);
        if (z<=eye.z) { continue; }
        vec2 q = p*(1.0-eye.z/z)+eye.xy/z;
        float r = q.x+f*3.711;
        float y = q.y;
        float h = bench(q,j,f);
        if (stitch>0.0) {
            // Join the two ends of each ridge before testing its silhouette.
            vec2 across = q;
            across.x -= flank(p.x)*13.59662136*(1.0-eye.z/z);
            h = mix(h,bench(across,j,f),stitch);
        }
        if (y>h+0.146) { continue; }
        vec2 proj = vec2(r,y);
        float outcrop = fieldAt(vec2(4.171*r,1.71*f)).x;
        float notch = ridge(q.x+0.367,0.127);
        float grain = 0.132*(outcrop-0.492)-0.037*notch;
        if (stitch>0.0) {
            float otherR = r-flank(p.x)*13.59662136*(1.0-eye.z/z);
            grain = mix(grain,0.132*(fieldAt(vec2(4.171*otherR,1.71*f)).x-0.492),stitch);
        }
        h += grain;
        vec4 clump = fieldAt(proj*vec2(3.17,1.193));
        float offset = 0.153*sqrt(max(0.0,0.49*sat(h-y)))*(clump.x+0.4);
        vec2 uv = proj-p*offset;
        vec4 flute = fieldAt(uv*vec2(12.39,1.974)+0.259*clump.zy);
        vec4 cut = fieldAt(uv*vec2(19.17,6.872)+vec2(0.037*flute.y+0.33*clump.x,flute.y*0.271));
        vec4 foliage = fieldAt(uv*vec2(9.731,10.03)+vec2(0.035*flute.z));
        vec3 bough = canopy(turn(uv*vec2(37.7,35.1),0.731+0.31*f)+0.413*foliage.zy+clump.xy*1.7,foliage.z-0.5);
        float leaf = 0.391*foliage.z+0.591*foliage.w+0.113*cut.w;
        h += mix(0.016*clump.y+0.008*flute.z+smoothstep(0.5,2.9,f)*(0.028*bough.z+0.016*(leaf-0.5)),0.017,2.0*min(stitch,1.0-stitch));
        float bank = h-y;
        if (bank< -0.003) { continue; }
        float slope = sat(0.661-1.697*clump.y+0.871*flute.x+0.343*cut.x);
        float crack = smoothstep(0.358,0.497,cut.y*0.641+0.457*cut.x+0.097*cut.z);
        float ribs = sat(0.711*flute.x+0.391*cut.z+0.271*cut.y-0.149);
        float scar = slope+0.29*(1.0-cut.y)+0.27*flute.z;
        float rock = smoothstep(0.491,0.798,scar+0.377*(0.4-foliage.z));
        rock *= smoothstep(0.039,0.112,bank+0.06*(0.5-foliage.x)-0.131*bough.z);
        float cutaway = sat(rock*(1.0-smoothstep(0.31,0.64,bank)));
        float dusk = smoothstep(0.17,0.73,flute.x*0.6+clump.x*0.43);
        float warm = smoothstep(0.22,0.86,0.49+0.61*flute.y-0.41*cut.y);
        vec3 limestone = mix(vec3(0.118,0.091,0.087),vec3(0.738,0.561,0.407),sat(1.17*ribs*(0.119+0.881*crack)*(0.48+0.621*dusk)*(0.411+0.71*warm)));
        float bounce = sat(0.311+bough.y+0.381*bough.z+0.59*(leaf-0.49)+0.171*bough.x);
        float leaflets = sq(sat(1.7*leaf-0.271));
        float foliageLight = (0.071+0.929*bounce)*leaflets*(0.11+1.07*smoothstep(0.231,0.841,foliage.x+0.39*bough.z));
        vec3 jungle = vec3(0.006,0.016,0.023)+foliageLight*vec3(0.148,0.181,0.042);
        jungle += vec3(0.141,0.104,0.031)*foliageLight*ridge(bank,0.017);
        vec3 stone = mix(jungle,limestone,cutaway);
        vec2 waft = proj*vec2(1.971,4.771)+vec2(0.122*cos(t+f),0.04*sin(t));
        vec4 w = fieldAt(waft+0.193*clump.xy);
        float steam = smoothstep(0.357,0.739,0.66*w.x+0.31*w.y+0.137*w.z-0.311*y);
        float extinction = (0.269+mist)*(z*0.0077*(0.27+2.6*exp(-8.4*max(-0.035,y)))+1.11*steam+1.83*exp(-15.0*max(0.0,y)));
        vec3 veil = mix(vec3(0.221,0.223,0.337),vec3(1.013,0.441,0.344),exp(-max(-0.035,y)*6.5));
        veil += vec3(1.115,0.351,0.069)*air;
        vec3 mountain = mix(veil,stone,exp(-extinction));
        mountain += vec3(0.731,0.241,0.031)*air*air;
        sky = mix(sky,mountain,smoothstep(-0.0013,0.0013,bank)*smoothstep(0.0,10.0,z-eye.z));
    }
    float ground = exp(-max(0.0,ray.y)*38.0-fieldAt(p*vec2(1.3,3.1)).x*0.61);
    sky = mix(sky,vec3(0.941,0.453,0.313)+vec3(0.59,0.173,0.037)*air,ground);
    return sky;
}
vec3 hills(vec3 eye, vec3 ray, float t) {
    vec2 p = ray.xy/max(ray.z,0.1);
    float horizontal = length(ray.xz);
    bool plain = !rigChanged() || (ray.z>=0.4 && ray.y<=0.64);
    vec2 axis = ray.xz/max(horizontal,0.00001);
    vec2 lateral = vec2(axis.y,-axis.x);
    float az = atan(ray.x,ray.z+0.00000001);
    float angle = abs(az);
    float stepArc = max(0.0,angle-1.15927948);
    float stretch = 2.29128785+1.7*stepArc+1.1375*(1.0-exp(-4.0*stepArc));
    float distanceToAxis = max(0.4,axis.y);
    vec3 focusEye = vec3(dot(eye.xz,lateral),eye.y,dot(eye.xz,axis));
    float nearArc = leaving()*smoothstep(0.0,0.19,stepArc);
    vec3 anchor = mix(eye,focusEye,nearArc);
    float x = axis.x/distanceToAxis;
    if (stepArc>0.0) { x = flank(az)*stretch; }
    p = mix(p,vec2(x,ray.y/max(0.21,horizontal*distanceToAxis)),leaving());
    float stitch = 0.5*smoothstep(2.91,3.14159265,angle);
    if (plain) {
        anchor = eye;
        p = ray.xy/max(ray.z,0.1);
        stitch = 0.0;
    }
    // Both ends of the folded panorama are drawn by the same call. Direct3D
    // would write out a loop whose length it knows.
    vec3 sky = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        if (i==1 && (plain || angle<=2.91)) { break; }
        vec2 q = p;
        float share = stitch;
        if (i==1) {
            q.x = flank(az)*(stretch-13.59662136);
            share = 1.0-stitch;
        }
        vec3 land = landscape(anchor,ray,t,q,share);
        if (i==1) { land = mix(sky,land,stitch); }
        sky = land;
    }
    // Above the valley the cloud layer crosses the zenith.
    float y = max(0.0,ray.y);
    if (y>0.64 && !plain) {
        // Project a gently bowed dome. Shear the high wisps against
        // the lower billows, away from the atlas reflection axes.
        vec2 site = turn(ray.xz,0.473)/(y+0.18*dot(ray.xz,ray.xz));
        vec2 flow = vec2(0.15*sin(t),0.093*cos(t));
        vec2 base = site*vec2(1.43,1.16)+vec2(2.14,2.35)+flow;
        vec4 curl = fieldAt(1.93*turn(site,0.721)-flow.yx+vec2(2.05,2.69));
        vec4 mass = fieldAt(base+0.43*(curl.zx-vec2(0.5)));
        vec4 wisp = fieldAt(site*5.17+mass.xz*0.28+vec2(0.77,1.41));
        float vapour = smoothstep(0.25,0.82,0.82*mass.y+0.17*wisp.z+0.091*curl.y);
        vec3 cloud = mix(vec3(0.311,0.218,0.382),vec3(1.177,0.437,0.39),vapour);
        sky = mix(sky,cloud,leaving()*smoothstep(0.64,0.96,y));
    }
    return flight(sky,eye,ray,t);
}
vec4 bell(int j) {
    if (j == 0) { return vec4(3.894,0.006,8.624,3.251); }
    if (j == 1) { return vec4(-12.2,-0.12,20.54,2.989); }
    if (j == 2) { return vec4(-9.31,-0.375,31.75,2.31); }
    if (j == 3) { return vec4(-5.4,-0.42,47.0,1.82); }
    return vec4(1.42,-0.24,43.8,1.69);
}

float lean(int j) {
    if (j == 0) { return -0.041; }
    if (j == 2) { return 0.263; }
    return 0.05*sin(4.0*float(j));
}

// Cast bronze. The lip, shoulder, finial and lifting eye all participate
// in the silhouette of both the direct and water-reflected rays.
float casting(vec3 p) {
    float r = length(p.xz);
    float d = (r+0.235*p.y-1.022)*0.96;
    d = min(d,max(r+0.235*p.y-1.035,abs(p.y-0.451)-0.014));
    d = min(d,max(r+0.235*p.y-1.035,abs(p.y-0.668)-0.012));
    {
        float shoulder = length(vec2(max(0.0,r-0.234),max(0.0,p.y-0.617)))-0.636;
        shoulder -= 0.37*max(0.0,0.635-p.y);
        float shoulderMix = sat(0.5+0.5*(d-shoulder)/0.047);
        d = mix(shoulder,d,shoulderMix)+0.047*shoulderMix*(1.0-shoulderMix);
        d = min(d,length(max(vec2(r-0.362,abs(p.y-1.225)-0.050),vec2(0.0)))-0.006);
        d = min(d,length(max(vec2(r-0.317,abs(p.y-1.262)-0.044),vec2(0.0)))-0.006);
        if (p.y>0.61 && p.y<1.12) {
            // Fold the cast around the bell axis. In the nearest of the
            // eight sectors, resolve the bosses as raised bronze solids.
            vec2 folded = abs(turn(p.xz,0.441));
            float along = min(min(folded.x,folded.y),abs(folded.x-folded.y)*0.70710678);
            float across = sqrt(max(0.0,dot(folded,folded)-along*along));
            float column = 0.087*step(0.0435,along);
            float y = 0.861+0.092*clamp(floor((p.y-0.861)/0.092+0.5),-1.0,1.0);
            float profile = min(1.022-y*0.235,0.234+sqrt(0.404496-sq(y-0.617)));
            vec3 dotP = vec3(along-column,p.y-y,across-profile+0.011+0.51*sq(column));
            float stud = length(dotP)-0.027;
            float mount = length(vec3(dotP.xy,dotP.z*1.39+0.004))-0.033;
            d = min(d,min(stud,mount));
        }
        if (p.y>1.10) {
            vec2 arch = vec2(p.x*0.884,p.y-1.454);
            vec2 tube = vec2(length(arch)-0.177,p.z);
            float eye = length(tube)-0.049;
            float band = abs(p.x)-0.047;
            float collar = length(vec2(max(band,0.0),max(0.0,length(tube)-0.052)))-0.009;
            eye = min(eye,collar);
            vec3 coil = vec3(abs(p.x)-0.207,p.y-1.358,abs(p.z));
            float cuff = length((coil-vec3(0.003,0.032,0.0))*vec3(1.13,0.64,1.02))-0.083;
            vec2 face = turn(coil.xy,-0.42);
            float snout = length(vec3(face.x*0.69,face.y,coil.z*1.2))-0.073;
            vec3 brow = vec3(coil.x-0.03,coil.y-0.091,coil.z-0.044);
            float bead = length(brow)-0.028;
            float lid = length(vec2(length(brow.xy)-0.031,brow.z+0.008))-0.011;
            float crest = length(vec3(coil.x+0.011,0.89*(coil.y-0.131),coil.z))-0.064;
            vec2 top = coil.xy-vec2(-0.047,0.17);
            float curl = length(vec2(length(top)-0.052,coil.z-0.012))-0.017;
            vec2 lip = coil.xy-vec2(-0.077,-0.003);
            float fang = length(vec2(length(lip)-0.036,coil.z-0.058))-0.014;
            float whisker = length(vec2(length(coil.xy-vec2(0.04,0.022))-0.069,coil.z-0.038))-0.014;
            float dragon = min(min(min(cuff,snout),min(bead,lid)),min(min(crest,curl),min(whisker,fang)));
            d = min(d,min(eye,dragon));
        }
    }
    d = min(d,length(vec2(max(0.0,r-1.001),p.y-0.042))-0.029);
    return d;
}

vec3 castNormal(vec3 p) {
    vec2 b = vec2(0.001,-0.001);
    return safeUnit(b.xyy*casting(p+b.xyy)+b.yyx*casting(p+b.yyx)+b.yxy*casting(p+b.yxy)+b.xxx*casting(p+b.xxx));
}

vec2 bellRay(vec3 ro, vec3 rd, float farD) {
    float best = farD;
    float which = -1.0;
    for (int k = 0; k < 5; k++) {
        vec4 b = bell(k);
        vec3 q = (ro-b.xyz)/b.w;
        vec3 v = q-vec3(0.0,0.406,0.0);
        float nearD = -dot(v,rd);
        float h = nearD*nearD+1.717-dot(v,v);
        if (h <= 0.0 || nearD < -1.311 || (nearD-sqrt(h))*b.w > best) { continue; }
        q = vec3(turn(q.xy,-lean(k)),q.z);
        vec3 dir = vec3(turn(rd.xy,-lean(k)),rd.z);
        float a = max(0.0,nearD-sqrt(h));
        float e = min(nearD+sqrt(h),best/b.w);
        // Clip to the bronze flare. In the local frame the crown, raised
        // bosses and rolled lip all fit inside this cone. Near its axis the
        // quadratic degenerates so keep the outer sphere alone.
        float slope = 0.226;
        float r = 1.067-slope*q.y;
        float dr = slope*dir.y;
        float aa = dot(dir.xz,dir.xz)-dr*dr;
        float bb = dot(q.xz,dir.xz)+r*dr;
        float cc = dot(q.xz,q.xz)-r*r;
        if (aa > 0.07) {
            float disc = bb*bb-aa*cc;
            if (disc<=0.0) { continue; }
            float halfChord = sqrt(disc);
            a = max(a,(-bb-halfChord)/aa);
            e = min(e,(-bb+halfChord)/aa);
        }
        for (int i = 0; i < 336; i++) {
            if (a > e) { break; }
            vec3 pos = q+a*dir;
            float d = casting(pos);
            if (pos.y>0.57 && pos.y<1.24 && length(pos.xz)<1.1) { d = min(d,0.063); }
            if (d < 0.00048) {
                best = a*b.w;
                which = float(k);
                break;
            }
            // Test the clipped waterline once before ending a grazing ray.
            if (a>=e) { break; }
            // Approach the hit envelope conservatively, including the
            // narrow part of a limb where two surfaces almost touch.
            float stride = max(0.00023,(d-0.000371)*0.81);
            // A ray skimming the broad round shoulder can still meet
            // the handle behind it. Clear the tangent before testing it.
            if (pos.y>1.061 && pos.y<1.199 && length(pos.xz)>0.393) {
                stride = max(stride,0.00069);
            }
            a = min(e,a+stride);
        }
    }
    return vec2(best,which);
}

vec4 carving(vec2 p) {
    vec2 q = vec2(0.5+fract(p.x*4.0)*768.0,clamp(p.y*480.0,0.0,670.99));
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(chaseTex,i,0),texelFetch(chaseTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(chaseTex,i+ivec2(0,1),0),texelFetch(chaseTex,i+ivec2(1,1),0),f.x),f.y);
}
float emboss(vec2 uv) { return carving(uv).x; }
vec3 bronze(vec3 point, vec3 ray, float dist, int j) {
    vec4 b = bell(j);
    vec3 q = (point - b.xyz) / b.w;
    vec3 p = vec3(turn(q.xy, -lean(j)), q.z);
    vec3 n = castNormal(p);
    float a = atan(p.x, -p.z) * 0.159154943;
    vec2 uv = vec2(a, p.y);
    vec3 v = vec3(turn(ray.xy, -lean(j)), ray.z);
    if (p.y > 0.104 && p.y < 1.16 && dist < 24.0) {
        float stop = -dot(n, v);
        float limit = smoothstep(0.16, 0.47, stop) / max(0.25, stop);
        vec2 driftUV = vec2(dot(v.xz, vec2(-p.z, p.x)) / (6.2831853 * max(0.08, dot(p.xz, p.xz))), v.y);
        driftUV *= -limit;
        float top = 0.036;
        for (int k = 0; k < 7; k++) {
            float delta = top - emboss(uv + driftUV * top);
            top -= 0.59 * clamp(delta, -0.004, 0.011);
        }
        float weight = smoothstep(0.104,0.134,p.y)*(1.0-smoothstep(1.13,1.16,p.y));
        uv += driftUV * top * weight * (1.0-smoothstep(21.0,24.0,dist));
    }
    float r = length(p.xz);
    float footprint = dist;
    if (rigChanged()) { footprint *= rigFov(); }
    float e = clamp(0.00079 * footprint / b.w, 0.00183, 0.0112);
    vec2 da = vec2(e / (6.28318 * max(r, 0.18)), 0.0);
    vec2 dh = vec2(0.0, e);
    vec4 trim = carving(uv);
    float g = trim.x;
    float neck = max(0.0,p.y-0.617);
    float form = min(1.022-0.235*p.y,0.234+sqrt(max(0.0,0.404496-neck*neck)));
    float dome = smoothstep(0.001,0.019,r-form)*smoothstep(0.688,0.716,p.y)*(1.0-smoothstep(0.995,1.051,p.y));
    float handle = smoothstep(1.269,1.338,p.y);
    float polish = max(dome,0.61*handle);
    float line = sat(trim.y);
    vec2 grad = vec2(emboss(uv + da) - emboss(uv - da), emboss(uv + dh) - emboss(uv - dh)) / (2.0 * e);
    vec3 tangent = normalize(vec3(-p.z, 0.0, p.x) + vec3(0.0001, 0.0, 0.0001));
    vec2 metal = vec2(uv.x*5.7+float(j)*7.2,uv.y);
    vec4 rust = fieldAt(1.77*metal+vec2(0.766,0.191));
    float stain = 0.731*rust.x+0.269*rust.y;
    float pit = fieldAt(3.791*metal+vec2(0.13*rust.z,0.27*stain)).z;
    float grain = noise2(metal * vec2(407.0, 183.0));
    // Cross the longitude seam in both weathering charts.
    if (abs(a)>0.47) {
        vec2 other = metal-vec2(5.7*sign(a),0.0);
        float blend = 0.5*smoothstep(0.47,0.5,abs(a));
        vec4 oxideField = fieldAt(1.77*other+vec2(0.766,0.191));
        float film = 0.731*oxideField.x+0.269*oxideField.y;
        float fleck = fieldAt(3.791*other+vec2(0.13*oxideField.z,0.27*film)).z;
        rust = mix(rust,oxideField,blend);
        stain = mix(stain,film,blend);
        pit = mix(pit,fleck,blend);
        grain = mix(grain,noise2(other*vec2(407.0,183.0)),blend);
    }
    // Weathering settles in hollows. Wear exposes the boss caps and raised ornament.
    float crevice = 1.0 - sat(g * 22.0);
    float oxide = smoothstep(0.767 - 0.255 * patina, 0.974 - 0.255 * patina, stain * 0.68 + pit * 0.34 + 0.109 * crevice + 0.07 * grain - 0.23*polish + 0.067*trim.z + 0.061*(rust.w-0.5));
    float wear = sat((pit - 0.24) * 1.65 + 0.42 * grain + g * 11.0 + 0.41*line + 0.62*polish);
    float chip = smoothstep(0.64, 0.83, pit) * 0.62;
    float rim = sat(length(grad) * 1.24) * (1.0 - 0.42 * smoothstep(13.0, 24.0, footprint));
    vec2 scar = vec2(grain - 0.5, pit - 0.5);
    grad += scar * (0.14 + chip * 0.28);
    vec3 cut = tangent * grad.x + vec3(0.0, grad.y, 0.0);
    n = normalize(n - (0.94 - 0.38 * smoothstep(11.5, 26.0, footprint)) * (cut - n * dot(n, cut)));
    n = vec3(turn(n.xy, lean(j)), n.z);
    vec3 refl = reflect(ray, n);
    vec3 sun = sunway();
    float diff = max(0.0, dot(n, sun));
    float fres = 1.0 - sat(dot(-ray, n));
    float fleck = pow(sat(dot(refl, sun)), 48.0);
    float glint = pow(sat(dot(refl, sun)), 116.0);
    float warmth = sat(0.35 + 0.65 * n.y);
    // A worn alloy catches the bright edge of the dawn.
    vec3 umber = mix(vec3(0.027, 0.023, 0.021), vec3(0.153, 0.107, 0.057), wear * wear);
    vec3 verdigris = vec3(0.061, 0.275, 0.204) * (0.48 + 1.15 * pit);
    vec3 alloy = mix(umber, verdigris, oxide * 0.96);
    float boss = smoothstep(0.697,0.736,p.y)*(1.0-smoothstep(0.981,1.025,p.y));
    float gild = (0.24 + wear * 0.67 + rim * 0.27 + 0.39*polish + 0.22*line) * (1.0 - 0.82 * oxide);
    vec3 col = alloy * (vec3(0.36, 0.41, 0.48) + warmth * vec3(0.42, 0.36, 0.26) + vec3(2.55, 1.32, 0.34) * diff);
    col += vec3(1.38, 0.72, 0.22) * ((0.039*rim+0.097*line+0.107*polish)*warmth + 3.8 * fleck + 3.91 * glint + 2.61 * diff * diff) * gild;
    col += vec3(0.081, 0.065, 0.043) * sat(refl.y) * (0.11 + 0.53*gild + 0.65*polish);
    col += vec3(0.68, 0.38, 0.18) * pow(fres, 2.8) * (0.64 + 1.65 * diff);
    float skyKey = pow(sat(dot(refl,normalize(vec3(-0.61,0.70,-0.56)))),39.0);
    col += (0.023+0.65*boss*polish)*gild*vec3(1.44,0.85,0.393)*skyKey;
    col += vec3(0.039,0.054,0.07)*sat(refl.y+0.271)*(1.0-0.31*wear);
    float curl = sat(-n.x*1.21+0.037)*smoothstep(0.201,0.663,fres+0.671*diff);
    col += vec3(1.071,0.286,0.047)*curl*gild*(0.521+0.47*pit);
    float petalsBand = smoothstep(0.097,0.121,p.y)*(1.0-smoothstep(0.407,0.437,p.y));
    col += vec3(0.037,0.021,0.011)*petalsBand*sat(1.4*pit-0.239);
    col *= 1.0-0.273*handle;
    col *= 0.78 + 0.24 * grain + 0.15 * wear;
    col *= mix(0.73, 1.0, smoothstep(-0.01, 0.20, point.y));
    float fog = (0.54 + mist) * (0.00038 * dist * dist) * (0.55 + 1.42 * exp(-1.65 * max(0.0, point.y)));
    vec3 haze = vec3(0.90, 0.54, 0.38) + vec3(0.82, 0.34, 0.10) * exp(-length(ray - sun) * 6.5);
    return mix(haze, col, exp(-fog));
}

vec3 lakeNormal(vec3 p, float t) {
    vec2 flow = p.xz*vec2(0.964,2.53);
    vec2 adv = vec2(0.624*cos(t),0.96*sin(t));
    float chop = fbm(flow*1.49+adv);
    float run = fbm(flow*3.42-adv+vec2(0.38*chop));
    vec2 tilt = vec2((chop-0.48)*0.592,run-0.50);
    for (int j = 0; j < 3; j++) {
        vec4 b = bell(j);
        vec2 outward = p.xz-b.xz;
        float x = length(outward)-b.w;
        float pulse = 0.59+0.41*cos(t*2.0-float(j)*3.0-x*2.3);
        tilt += outward*inversesqrt(max(dot(outward,outward),0.000001))*cos(19.0*x-6.0*t+chop)*pulse*exp(-abs(x)*1.24)*(0.09+rings*0.46);
    }
    float catspaw = noise2(12.0*flow+adv*2.04);
    tilt += vec2(catspaw-0.5,noise2(20.0*flow-adv)-0.5)*0.135/(1.0+sq(p.z*0.17));
    tilt *= (0.027+0.107*ripples)/(1.0+max(0.0,p.z)*0.019);
    return normalize(vec3(tilt.x,1.0,tilt.y));
}

// The bow pitches about the seat. Both gunwales meet a short cap over
// the stem. Side planks, ribs and boards use their own grain directions.
vec4 prow(vec3 ro, vec3 ray, float t) {
    vec2 plan = turn(ray.xz,-0.117+0.037*sin(t));
    vec2 pitch = turn(vec2(ray.y,plan.y),0.013*sin(2.0*t));
    vec3 rd = vec3(plan.x,pitch.x,pitch.y);
    float z = 2.123;
    float height = -0.436+0.013*cos(3.0*t);
    float thickness = 0.033;
    float hit = 10000.0;
    float face = 0.0;
    float rib = 0.0;
    float crossbar = 0.0;
    float side = 1.0;
    float x = 0.0;
    vec3 p = vec3(0.0);
    vec3 shift = ro-camera();
    if (dot(shift,shift)<0.000000001 && rd.z>0.0) {
        if (rd.y>= -0.058 || rd.z<=0.0) { return vec4(0.0); }
        float lip = height/(rd.y-0.029*rd.z);
        side = flank(rd.x);
        float slope = abs(rd.x)+0.283*rd.z;
        float bow = z-lip*rd.z;
        x = 0.283*z-slope*lip-0.035*bow*bow;
        if (x<0.0 || bow<0.047+9.6*sq(rd.x*lip)) { return vec4(0.0); }
        float deck = (height-0.098)/rd.y;
        float speed = slope-0.044*(rd.y-0.029*rd.z);
        // Solve the curved side plank in its local frame. Use the
        // conjugate root to avoid cancellation at the outer gunwale.
        float offset = 0.283*z-thickness-0.044*height-0.035*z*z;
        float axial = speed-0.07*rd.z*z;
        float wall = 2.0*offset/(axial+sqrt(axial*axial+0.14*rd.z*rd.z*offset));
        hit = min(wall,deck);
        if (wall<deck) { face = 1.0; }
        if (x<thickness || bow<0.153) { hit = lip; face = 2.0; }
        for (int j = 0; j<3; j++) {
            float start = 0.893+0.251*float(j);
            float h = max((height-0.087)/rd.y,start/rd.z);
            if (h<hit && h*rd.z<start+0.057) {
                hit = h;
                rib = 1.0;
                face = 0.0;
                crossbar = start;
            }
        }
        p = hit*rd;
    } else {
        // Resolve both sides of the curved gunwale in the frame of
        // the skiff. The rig changes the observer, not the waterline.
        vec2 basePlan = turn(shift.xz,-0.117+0.037*sin(t));
        vec2 basePitch = turn(vec2(shift.y,basePlan.y),0.013*sin(2.0*t));
        vec3 o = vec3(basePlan.x,basePitch.x,basePitch.y);
        float stern = -1.127;
        float dy = flank(rd.y)/max(abs(rd.y),0.000001);
        float dz = flank(rd.z)/max(abs(rd.z),0.000001);
        float fall = rd.y-0.029*rd.z;
        float lip = (height+0.029*o.z-o.y)*flank(fall)/max(abs(fall),0.000001);
        vec3 atLip = o+rd*lip;
        float bow = z-atLip.z;
        float inset = bow*(0.283-0.035*bow)-abs(atLip.x);
        if (lip>0.0 && atLip.z>=stern && inset>=0.0 && bow>=0.047+9.6*sq(atLip.x) &&
            (inset<thickness || bow<0.153 || atLip.z<stern+0.053)) {
            hit = lip;
            face = 2.0;
        }
        float deck = (height-0.098-o.y)*dy;
        vec3 floorPos = o+rd*deck;
        float d = z-floorPos.z;
        if (deck>0.0 && deck<hit && floorPos.z>=stern && d>0.047 && abs(floorPos.x)<d*(0.283-0.035*d)) {
            hit = deck;
            face = 0.0;
        }
        float aft = (stern-o.z)*dz;
        vec3 rear = o+rd*aft;
        if (aft>0.0 && aft<hit && abs(rear.x)<(z-stern)*(0.283-0.035*(z-stern)) &&
            rear.y<=height+0.029*stern && rear.y>height-0.39) {
            hit = aft;
            face = 1.0;
        }
        // Each plank cuts the ray in a quadratic. Test the inboard
        // and outboard faces and retain only roots below the lip.
        float along = z-o.z;
        float a = 0.035*rd.z*rd.z;
        for (int k = 0; k<4; k++) {
            float hand = 2.0*float(k%2)-1.0;
            float inner = step(1.5,float(k));
            float c = hand*o.x-along*(0.283-0.035*along)+inner*thickness+0.044*(height+0.029*o.z-o.y);
            float b = hand*rd.x+rd.z*(0.283-0.07*along)-0.044*fall;
            float disc = b*b-4.0*a*c;
            if (disc<0.0) { continue; }
            float q = -0.5*(b+flank(b)*sqrt(disc));
            for (int j = 0; j<2; j++) {
                float h = q/max(a,0.000000001);
                if (j==1) { h = c*flank(q)/max(0.000000001,abs(q)); }
                if (h<=0.0 || h>=hit) { continue; }
                vec3 pointAt = o+h*rd;
                float submergence = height+0.029*pointAt.z-pointAt.y;
                if (pointAt.z<stern || pointAt.z>z-0.047 || pointAt.x*hand<0.0 || submergence<0.0 ||
                    pointAt.y<height-0.39) { continue; }
                hit = h;
                face = 1.0;
            }
        }
        for (int j = 0; j<3; j++) {
            float start = 0.893+0.251*float(j);
            float lo = (start-o.z)*dz;
            float hi = (start+0.057-o.z)*dz;
            float h = max((height-0.087-o.y)*dy,min(lo,hi));
            vec3 pointAt = o+h*rd;
            float rem = z-pointAt.z;
            if (h>0.0 && h<hit && h<max(lo,hi) && pointAt.y>height-0.098 && pointAt.y<=height-0.08699 &&
                abs(pointAt.x)<rem*(0.283-0.035*rem)) {
                hit = h;
                rib = 1.0;
                face = 0.0;
                crossbar = start;
            }
        }
        if (hit>=10000.0) { return vec4(0.0); }
        p = o+hit*rd;
        side = flank(p.x);
        x = (z-p.z)*(0.283-0.035*(z-p.z))-abs(p.x);
    }
    float rim = step(1.9,face);
    float y = height+0.029*p.z-p.y;
    float u = p.x;
    float v = p.z;
    if (face==1.0) { u = y+side*1.2; v = p.z; }
    if (face==2.0) { u = x+side*3.03; v = p.z; }
    if (rib>0.5) { u = p.z-0.47*p.y; v = p.x+2.0*crossbar; }
    float grainId = u*11.391+0.5;
    float board = floor(grainId);
    float edge = abs(fract(grainId)-0.5);
    float join = smoothstep(0.431,0.486,edge)*(1.0-rib)*(1.0-rim);
    vec2 plank = vec2(u,v);
    vec4 wave = fieldAt(plank*vec2(6.21,1.331));
    vec4 cedar = fieldAt(plank*vec2(19.39,2.17)+vec2(0.21*wave.y,0.319*wave.x));
    float groove = 0.5+0.5*cos(u*831.0+9.41*wave.x+1.91*cedar.y);
    float tone = sat(0.33*wave.y+0.32*wave.x+0.191*cedar.x+0.17*hashCell(ivec2(vec2(board,5.0)))+0.15*cedar.z);
    float scar = smoothstep(0.65,0.88,cedar.z)*(1.0-0.67*groove);
    vec3 color = mix(vec3(0.013,0.007,0.009),vec3(0.317,0.113,0.049),tone*tone);
    color *= (0.779+0.144*groove+0.321*cedar.w)*(1.0-0.53*scar);
    float bevel = ridge(edge-0.41,0.031)*(1.0-rim);
    float wet = smoothstep(0.381,0.741,0.29*wave.y+0.51*cedar.y+0.316*cedar.w);
    float contact = sat((0.283*(z-p.z)-0.035*sq(z-p.z)-abs(p.x)-thickness)*21.0);
    float shine = wet*wet;
    if (face<0.5) {
        float distanceRib = abs(fract((p.z-0.922)/0.251+0.5)-0.5);
        float occlusion = mix(1.0,0.36,ridge(distanceRib,0.198)*(1.0-rib));
        color *= (0.39+0.67*contact)*occlusion;
        color += vec3(0.477,0.228,0.226)*shine*(0.241+0.711*contact)*occlusion;
        color += vec3(0.265,0.133,0.041)*bevel;
        if (rib>0.5) {
            color *= 0.71+0.37*smoothstep(0.001,0.006,p.z-crossbar);
            color += vec3(0.31,0.149,0.074)*ridge(p.z-crossbar-0.003,0.002);
        }
    } else if (face<1.5) {
        color *= (0.49+0.93*smoothstep(0.0,0.096,p.y-height+0.098))*(0.91+side*0.291);
        color += vec3(0.19,0.094,0.038)*(bevel+shine)*(0.53+0.41*side);
        color *= 1.0-0.46*ridge(y-0.016,0.017);
    } else {
        float bevelLip = ridge(x-0.005,0.0031)+ridge(x-thickness+0.005,0.003);
        float bevelCap = ridge(p.z-z+0.071,0.006)+ridge(p.z-z+0.213,0.007);
        color *= 1.0+0.471*cedar.z;
        color += vec3(1.84,0.654,0.199)*(0.341-0.26*side)*(0.173+shine+bevelLip+bevelCap);
        color += vec3(1.16,0.376,0.104)*bevelLip*(0.31+wet);
        color *= mix(0.47,1.0,smoothstep(0.0,0.008,x));
    }
    color *= 1.0-0.74*join;
    vec2 nail = vec2((fract(grainId)-0.5)*0.088,(fract((v-0.059)/0.247)-0.5)*0.247);
    if (face>1.5) { nail = vec2(x-0.024,0.218*(fract(v/0.218)-0.5)); }
    float bead = length(nail);
    color *= 0.34+0.66*smoothstep(0.0049,0.008,bead);
    color += vec3(0.31,0.16,0.076)*ridge(bead-0.004,0.0011);
    color += vec3(0.89,0.717,0.47)*ridge(length(nail+vec2(0.002)),0.0014);
    return vec4(color,hit);
}
// Every petal is an inclined ellipsoid. The spiralling whorls shade
// each other from the calyx outward. A closed bud rises on a green stem.
vec4 blossom(vec3 to, vec3 rd, float size, float a, float t, float limit) {
    vec4 best = vec4(0.0,0.0,0.0,limit);
    float scale = abs(size);
    vec3 origin = to+vec3(0.0,0.061*scale,0.0);
    if (size<0.0) {
        origin.y += 0.193*scale;
        vec2 crossRay = vec2(-rd.z,rd.x);
        float l = length(crossRay);
        float h = dot(to.xz,rd.xz)/max(1.0e-6,l*l);
        float y = h*rd.y-to.y;
        if (y>0.0 && y<0.237*scale && h<limit && h>0.0) {
            float k = dot(crossRay,to.xz)/max(0.0001,l);
            if (abs(k)<0.006) { best = vec4(vec3(0.101,0.111,0.017)*(0.71+101.0*k),h); }
        }
    }
    float testD = dot(origin,rd);
    if (testD<0.0 || testD>limit+0.148*scale || length(origin-testD*rd)>0.148*scale) { return best; }
    for (int k = 0; k<21; k++) {
        float f = float(k);
        float turnA = f*2.39996+a;
        float incline = 0.171+0.059*f+0.111*cos(2.0*t+a+0.11*f);
        if (size<0.0) { incline = 1.177+0.0163*f; }
        vec3 side = vec3(cos(turnA),0.0,sin(turnA));
        vec3 axis = side*cos(incline)+vec3(0.0,sin(incline),0.0);
        vec3 across = vec3(side.z,0.0,-side.x);
        vec3 norm = cross(across,axis);
        vec3 base = origin+(0.064-0.001*f)*scale*axis;
        vec3 radii = scale*vec3(0.023+0.006*abs(sin(turnA)),0.009,0.073-0.0007*f);
        vec3 w = vec3(dot(base,across),dot(base,norm),dot(base,axis))/radii;
        vec3 v = vec3(dot(rd,across),dot(rd,norm),dot(rd,axis))/radii;
        float b = dot(w,v)/dot(v,v);
        vec3 c = w-b*v;
        float hh = 1.0-dot(c,c);
        if (hh>0.0) {
            float d = b-sqrt(hh/dot(v,v));
            if (d>0.0 && d<best.a) {
                vec3 q = d*v-w;
                float core = smoothstep(-0.91,0.77,q.z);
                float band = 0.93+0.07*cos(17.0*q.x+1.131*q.z);
                vec3 petal = mix(vec3(0.517,0.167,0.027),vec3(2.171,1.641,1.121),core);
                float blush = smoothstep(0.43,0.91,q.z)*smoothstep(0.061,0.711,sin(turnA*4.0));
                petal *= vec3(1.0,1.0-0.18*blush,1.0-0.16*blush);
                if (size<0.0) { petal = mix(vec3(0.089,0.131,0.017),vec3(1.49,0.61,0.417),core); }
                float longEdge = 0.63+0.37*sq(q.x)+0.23*q.z;
                float light = (0.49+0.37*hh+0.36*sat(dot(sunway(),axis)))*band;
                best = vec4(petal*light*longEdge,d);
            }
        }
    }
    return best;
}

vec3 blade(vec2 q, float l, float az, float edge, float seed, vec3 normal, vec3 rd) {
    float split = az+0.017*sin(5.19*l+seed);
    float angle = 9.0*split;
    float capillary = ridge(sin(angle),0.107);
    float twig = ridge(sin(55.0*l+2.51*abs(sin(angle))+0.31*sin(8.0*split)),0.227);
    vec4 tissue = fieldAt(q*vec2(0.531,0.639)+vec2(seed,0.311*seed));
    float wax = 0.467*tissue.y+0.43*tissue.x+0.189*tissue.z;
    float rim = smoothstep(edge-0.071,edge-0.008,l);
    float decay = smoothstep(0.401,0.887,tissue.y+0.29*rim+0.11*tissue.w);
    float vein = 0.141*capillary+0.044*twig;
    float glow = sat(0.359+0.107*cos(angle*2.0)+0.671*wax-0.309*l+vein);
    vec3 leaf = mix(vec3(0.012,0.034,0.011),vec3(0.337,0.451,0.086),glow*glow);
    leaf = mix(leaf,vec3(0.286,0.117,0.021)*(wax+0.09),0.391*decay);
    float facing = sat(0.5+0.5*dot(normal,-rd));
    float sunlight = sat(dot(normal,sunway()));
    leaf *= (0.269+0.91*facing+0.73*sunlight)*(0.69+0.57*fract(seed*131.731));
    leaf += vec3(0.837,0.451,0.171)*(0.037*capillary+0.131*rim+0.114*ridge(l,0.097));
    leaf += vec3(1.39,0.717,0.271)*pow(sat(dot(reflect(rd,normal),sunway())),49.0)*tissue.y;
    vec2 tile = q*11.0+vec2(seed);
    float id = hashCell(ivec2(floor(tile)));
    vec2 local = fract(tile)-vec2(0.191+0.56*fract(id*31.716),0.251+0.54*fract(id*101.1));
    float dropSize = 0.057+0.146*sq(id);
    vec2 lens = local/dropSize;
    float radius = length(lens);
    if (id>0.583 && radius<1.391) {
        float dotLight = ridge(length(lens-vec2(-0.342,0.319)),0.331);
        float dew = (1.0-smoothstep(0.63,1.18,radius))*smoothstep(0.583,0.677,id);
        leaf *= 1.0-0.61*ridge(radius-0.94,0.213);
        vec3 c = leaf*(0.41+1.7*sat(-lens.y))+vec3(0.94,0.731,0.477)*(2.93*dotLight+0.321*ridge(radius-0.78,0.117));
        leaf = mix(leaf,c,dew);
    }
    return leaf;
}
// Intersect each leaf's tilted paraboloid along the view ray. Both
// roots matter where an upturned edge obscures the far side of a pad.
vec4 lilies(vec3 ro, vec3 rd, vec3 water, float t) {
    if (rd.y*ro.y>=0.0 || (rd.z<=0.0 && ro.z<0.51)) { return vec4(0.0); }
    vec2 slope = vec2(rd.x,abs(rd.y))/max(0.000001,rd.z);
    vec2 lookup = (slope+vec2(2.0,0.0))*vec2(32.0,64.0);
    vec4 words = vec4(1048575.0);
    if (rd.z>0.0 && lookup.x>=0.0 && lookup.x<128.0 && lookup.y<96.0) {
        words = texelFetch(reedsTex,ivec2(lookup),0);
    }
    vec4 best = vec4(0.0,0.0,0.0,1000.0);
    float shadow = 0.0;
    for (int lane = 0; lane<4; lane++) {
        uint bits = uint(words[lane]);
        for (int j = 0; j<20; j++) {
            if (bits==0u) { break; }
            int i = 20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
            bits = bits & (bits-1u);
            vec4 bed = texelFetch(bedsTex,ivec2(0,i),0);
            vec4 shape = texelFetch(bedsTex,ivec2(1,i),0);
            vec3 to = bed.xyz-ro;
            if (shape.w!=0.0) {
                vec4 flower = blossom(to,rd,shape.w,shape.x,t,best.a);
                if (flower.a<best.a) { best = flower; }
            }
            float r = bed.w;
            vec2 horizontal = to.xz;
            float z = dot(horizontal,rd.xz)/max(0.000001,dot(rd.xz,rd.xz));
            vec2 v = rd.xz/r;
            vec2 base = (rd.xz*z-horizontal)/r;
            if (dot(base,base)>1.591) { continue; }
            float distancePad = length(water.xz-bed.xz)/r;
            shadow = max(shadow,1.0-smoothstep(0.656,1.261,distancePad));
            vec2 tilt = shape.y*vec2(cos(shape.x),sin(shape.x));
            float a = shape.z*dot(v,v);
            float b = 0.5*(dot(tilt,v)-rd.y)+shape.z*dot(v,base);
            float c = to.y-z*rd.y+dot(tilt,base)+shape.z*dot(base,base);
            float discrim = b*b-a*c;
            if (discrim<=0.0) { continue; }
            float root = -b-flank(b)*sqrt(discrim);
            for (int which = 0; which<2; which++) {
                float shift = root/max(a,0.00000001);
                if (which==1) { shift = c*flank(root)/max(0.00000001,abs(root)); }
                float d = z+shift;
                if (d<=0.0 || d>=best.a || ro.y+rd.y*d<0.0) { continue; }
                vec2 q = base+shift*v;
                float l = length(q);
                if (l>1.091) { continue; }
                float az = atan(q.y,q.x+0.00000001)+shape.x;
                float cut = 1.0-0.901*smoothstep(0.976,0.996,cos(az));
                float lip = cut+0.039*cos(13.0*az)+0.024*sin(27.0*az+shape.x)+0.011*sin(54.0*az);
                if (l>=lip) { continue; }
                vec2 grad = (tilt+2.0*shape.z*q)/r;
                grad += 0.066*vec2(-q.y,q.x)*sin(13.0*az);
                vec3 normal = normalize(vec3(-grad.x,1.0,-grad.y));
                best = vec4(blade(q,l,az,lip,float(i)+0.3,normal,rd),d);
            }
        }
    }
    if (best.a<990.0) { return best; }
    return vec4(shadow,0.0,0.0,0.0);
}
// Exclude the lake surface and floating leaves inside the moving hull.
bool insideBow(vec3 p,float t) {
    vec3 shift = p-camera();
    vec2 plan = turn(shift.xz,-0.117+0.037*sin(t));
    vec2 pitch = turn(vec2(shift.y,plan.y),0.013*sin(2.0*t));
    float bow = 2.123-pitch.y;
    float drop = -0.436+0.013*cos(3.0*t)+0.029*pitch.y-pitch.x;
    return pitch.y>=-1.127 && bow>=0.047 && abs(plan.x)<=bow*(0.283-0.035*bow)-0.044*max(0.0,drop);
}
vec4 draw(vec2 uv) {
    float t = clockPhase();
    vec3 ro = station(camera());
    vec3 rd = gaze(uv);
    if (ro.y<=0.0) { return vec4(0.003,0.011,0.014,0.0); }
    vec4 boat = prow(ro,rd,t);
    if (!rigChanged() && boat.a>0.0) { return boat; }
    float dist = 184.0;
    if (rd.y < -0.001) { dist = min(dist,-ro.y/rd.y); }
    vec2 object = bellRay(ro,rd,dist);
    // A zero-length hit puts the eye in the bronze.
    if (object.y>=0.0 && object.x<=0.0) { return vec4(0.003,0.011,0.014,0.0); }
    vec3 p = ro+rd*dist;
    if (boat.a>=dist && dist<184.0 && object.y<0.0 && insideBow(p,t)) { return boat; }
    vec4 leaf = lilies(ro,rd,p,t);
    if (leaf.a>0.0 && insideBow(ro+rd*leaf.a,t)) { leaf = vec4(0.0); }
    if (boat.a>0.0 && boat.a<object.x && (leaf.a<=0.0 || boat.a<leaf.a)) { return boat; }
    if (leaf.a > 0.0 && leaf.a < object.x) { return leaf; }
    // The mirror image in the lake and the view itself look at the bells and
    // the hills by the same call.
    bool lake = object.y<0.0 && dist<184.0;
    bool high = lake && ro.y>1.1 && dist>92.0;
    vec3 n = vec3(0.0,1.0,0.0);
    vec3 bounce = rd;
    vec2 mirrored = vec2(0.0,-1.0);
    if (lake) {
        n = lakeNormal(p,t);
        bounce = reflect(rd,n);
        bounce = normalize(vec3(bounce.x,max(0.001,bounce.y),bounce.z));
        mirrored = bellRay(p,bounce,185.0);
    }
    vec3 color = vec3(0.0);
    vec3 direct = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        bool mirror = i==0;
        if ((mirror && lake) || (!mirror && (!lake || high))) {
            vec3 origin = ro;
            vec3 along = rd;
            vec2 bell = object;
            float before = 0.0;
            if (mirror) {
                origin = p;
                along = bounce;
                bell = mirrored;
                before = dist;
            }
            vec3 seen = vec3(0.0);
            if (bell.y>=0.0) {
                seen = bronze(origin+along*bell.x,along,before+bell.x,int(bell.y));
            } else {
                if (mirror) {
                    // At the back of the lake the folded panorama belongs to the
                    // reflected eye, not to a moving point on a distant wave.
                    float arc = 1.0-smoothstep(-0.43,0.35,bounce.z);
                    origin = mix(p,vec3(ro.x,-ro.y,ro.z),0.9*leaving()*arc);
                }
                seen = hills(origin,along,t);
            }
            if (mirror) { color = seen; } else { direct = seen; }
        }
    }
    if (object.y>=0.0) { return vec4(direct,object.x); }
    if (dist>=184.0) { return vec4(direct,dist); }
    float shadowPad = 0.0;
    if (dist<8.7) {
        vec3 virtualEye = vec3(ro.x,-ro.y,ro.z);
        vec3 virtualRay = normalize(vec3(rd.x+0.21*n.x,-rd.y+0.13*n.z,rd.z));
        vec4 pad = lilies(virtualEye,virtualRay,p,t);
        if (pad.a>0.0 && pad.a<dist+mirrored.x) {
            float reflectPad = 1.0-smoothstep(7.31,8.7,dist);
            color = mix(color,pad.rgb,reflectPad);
            shadowPad = reflectPad;
        }
    }
    float fres = 0.294+0.703*pow(1.0-sat(dot(-rd,n)),2.55);
    vec3 tide = vec3(0.011,0.062,0.046)*(0.76+0.45*noise2(p.xz));
    color = mix(tide,color,fres);
    // The unresolved short waves broaden the reflection down the lake.
    vec3 sun = sunway();
    float crossSun = bounce.x*sun.z-bounce.z*sun.x;
    float width = 0.0169+0.072*abs(rd.y);
    vec2 flow = vec2(1.67*p.x+0.23*sin(t),8.13*p.z+0.49*cos(2.0*t));
    vec4 crest = fieldAt(flow);
    float crestLight = smoothstep(0.527,0.77,0.42*crest.y+0.547*crest.x+0.153*crest.z+2.91*(n.z+n.x));
    float gleam = ridge(crossSun,width)*ridge(bounce.y-sun.y,0.271);
    float trail = ridge(crossSun,width*3.671);
    float visible = (1.0-step(-0.5,mirrored.y))*(1.0-shadowPad);
    if (rigChanged()) { visible *= smoothstep(0.0,0.1,dot(bounce.xz,sun.xz)); }
    color += visible*(vec3(0.637,0.119,0.031)*trail*(0.35+crestLight)+vec3(11.6,4.1,0.919)*gleam*crestLight);
    color += visible*vec3(1.11,0.417,0.11)*pow(sat(dot(sun,bounce)),1189.0);
    // Detached petal boats with small menisci, carried by the breeze.
    vec2 flotsam = p.xz*vec2(1.66,1.73)+vec2(0.32*cos(t),0.44*sin(t));
    vec2 tile = floor(flotsam);
    float seed = hashCell(ivec2(tile));
    if (seed > 0.472 && dist < 12.0) {
        vec2 pos = fract(flotsam)-vec2(0.235+0.54*fract(seed*81.3),0.219+0.556*fract(seed*31.7));
        pos = turn(pos,seed*57.36+0.42*sin(2.0*t+seed));
        float fold = length(vec2(pos.x,pos.y*1.65+0.016*cos(pos.x*34.0)));
        float edge = 1.0-smoothstep(0.057,0.078,fold);
        float contact = ridge(fold-0.069,0.034)*(1.0-smoothstep(6.0,12.0,dist))*petals;
        color *= 1.0-0.67*contact;
        vec3 blush = mix(vec3(1.85,0.574,0.394),vec3(2.12,1.77,1.14),sat(pos.x*9.0+0.5));
        blush *= 0.61+0.391*ridge(pos.y+0.019,0.011)+0.41*smoothstep(0.013,0.053,fold);
        color = mix(color,blush,edge*(1.0-smoothstep(6.0,12.0,dist))*petals);
    }
    // At altitude the limit of the reflection trace falls below the
    // horizon. Let the same valley mist take over on both sides.
    if (high) {
        color = mix(color,direct,smoothstep(1.1,3.4,ro.y)*smoothstep(92.0,181.0,dist));
    }
    return vec4(color*(1.0-0.66*leaf.x),dist);
}

void main() { fragColor = draw(v_texCoord); }
