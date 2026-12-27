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
uniform float erosion;
uniform float lamps;
uniform float sunlight;
uniform float haze;
uniform float motes;
uniform float focus;
uniform highp sampler2D mesaTex;
uniform highp sampler2D pathTex;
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
    for (int i = 0; i < 4; i++) {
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

float tau() { return 6.28318530718*fract(time); }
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
    float t = tau();
    float z = 3.931*approach-2.661;
    return vec3(-1.691+0.601*(travel-0.5)-0.307*z+0.131*sin(2.0*t),1.871+0.741*altitude+0.056*sin(8.0*t),z);
}
float faceX(float z) { return 3.917-0.307*z; }
float lip(float z) {
    return -4.421+0.594*sin(0.841*z+0.33)+0.151*sin(1.78*z)+0.49*smoothstep(5.7,8.7,z);
}
float bench(float z) {
    return -3.01*smoothstep(14.71,18.41,z)-4.33*smoothstep(17.13,34.71,z)-3.69*smoothstep(34.71,41.19,z)-3.14*smoothstep(41.19,60.0,z);
}

// Travel down the canyon along the line cut by the galleries. The
// cross-canyon rail bends up the east wall as it approaches the stone.
vec3 camera() {
    vec3 eye = authoredEye();
    if (!rigChanged()) { return eye; }
    vec3 place = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),7.5);
    float dz = place.z-eye.z;
    float bend = bench(place.z);
    float side = max(0.0,place.x-eye.x-2.11);
    float lift = side*side/(side+6.41);
    place.x += bend-0.307*dz-side+1.76*side/(1.76+side);
    // Follow the west rim past the outer pillar of the return gallery.
    place.x -= 1.27*smoothstep(10.5,14.0,-place.z);
    place.y += 0.631*lift;
    float floorY = -0.89+2.31*smoothstep(-4.69,-3.87,place.x-faceX(place.z)-bend);
    float gap = max(0.0,floorY+0.571-place.y);
    place.y += gap*gap/(gap+0.521);
    return place;
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.67,1.49,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.241);
    float focal = 1.029-0.347*tall;
    if (rigChanged()) { focal /= rigFov(); }
    p = turn(p,0.019*sin(2.0*t)-0.016*cos(t));
    vec2 yz = turn(vec2(p.y,focal),0.011+0.061*(0.5-altitude)+0.026*cos(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.202-0.098*(travel-0.5)-0.154*tall);
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}


vec3 keyLight() { return normalize(vec3(-1.131,0.417,1.0)); }
float meander(float z) {
    return -12.97-0.494*z+3.831*sin(z*0.251+0.781)+1.13*sin(0.413*z)+1.317*sin(0.586*z);
}

vec4 mesaSection(vec2 p) {
    vec2 q = vec2(log((21.0+max(-5.0,p.x))/16.0)/0.00290,(p.y+20.0)/0.086667)-vec2(0.5);
    q = clamp(q,vec2(0.0),vec2(846.99,510.99));
    ivec2 i = ivec2(floor(q));
    vec2 f = fract(q);
    vec4 a = mix(texelFetch(mesaTex,i,0),texelFetch(mesaTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(mesaTex,i+ivec2(0,1),0),texelFetch(mesaTex,i+ivec2(1),0),f.x);
    return mix(a,b,f.y);
}

// A shoulder behind each cap of resistant sandstone leads to the higher shelf.
float rimSlope(float y, float cap) {
    float h = y-cap;
    float rise = max(0.0,h-2.41);
    return 8.71*smoothstep(-1.271,1.131,h)+18.71*smoothstep(1.91,4.11,h)+1.31*rise*rise;
}

vec4 strata(vec2 p) {
    float z = p.x;
    if (z>= -5.0) { return mesaSection(p); }

    // Read sediment and fissures back along the survey, bending the beds
    // behind the entrance. Fold high samples back beneath the survey limit.
    float y = p.y;
    float run = -5.0-z;
    float bend = sin(0.183*run);
    float along = 0.93*run+1.13*bend;
    float across = y+0.57*bend*smoothstep(0.0,4.71,run);
    float mappedZ = 147.0-abs(152.0-304.0*fract(along/304.0));
    float mappedY = mix(across,22.0-abs(22.0-across),smoothstep(0.0,4.71,run));
    vec4 layer = mesaSection(vec2(mappedZ,mappedY));
    float fault = noise2(vec2(0.091*run,4.13+0.019*y));
    float dip = fract(0.213*(y-0.031*z+0.77*layer.z)+0.19*fault);
    float ledge = smoothstep(0.11,0.36,dip)*(1.0-smoothstep(0.69,0.997,dip));
    float cut = 1.07*ledge+0.971*layer.z+0.234*fault;
    float ribs = (0.731*cut+0.81*layer.w-2.63)*(0.73+0.571*erosion);

    float valley = -12.97-0.494*z;
    float river = meander(z);
    float apron = exp(-max(0.0,y+13.03)*(0.311+0.117*cut));
    float spur = smoothstep(0.36,0.67,fault+0.193*bend);
    float cap = 2.31+7.71*fault+5.13*spur+0.47*cut;
    float west = valley-19.41+6.81*bend+6.13*spur+(cut-1.07)*1.49+layer.w-2.1;
    west -= rimSlope(y,cap);
    west = mix(min(west,river-2.1),river-1.33-0.63*layer.z-0.47*fault,apron);

    // The road rests on a broad rock foot until the river swings east.
    float recede = smoothstep(25.0,51.0,run);
    float mesa = faceX(z);
    float bluff = sin(0.137*run+0.47);
    float top = 10.1+6.41*(1.0-fault)+1.91*bluff+0.74*cut;
    float east = mix(mesa+2.97,valley+14.41,recede)+2.31*bluff+3.11*fault-1.31-ribs;
    east += rimSlope(y,top);
    east = mix(max(east,mesa+1.121),east,recede);
    float toe = mesa+lip(z)+0.53+0.167*y-0.411*cut;
    east = mix(east,min(east,toe),(1.0-recede)*smoothstep(0.159,0.71,-y));
    east = mix(max(east,river+2.191),river+1.31+0.481*layer.z+0.53*fault,apron*smoothstep(0.0,6.31,-y));

    // Match the first measured section, letting both faces follow the bend
    // until they separate into distinct spurs.
    if (run<4.71) {
        float seam = smoothstep(0.0,4.71,run);
        float drift = run+along;
        float rise = max(0.0,y-20.41);
        west = mix(layer.x+mix(0.39*drift,river-meander(mappedZ),apron)-seam*rise*rise,west,seam);
        float shoulder = layer.y+0.307*drift+seam*rise*rise+0.011*smoothstep(0.0,0.03,run);
        shoulder = mix(shoulder,min(shoulder,toe),smoothstep(0.159,0.71,-y)*smoothstep(0.0,0.91,run));
        east = mix(shoulder,east,seam);
    }
    return vec4(west,east,layer.zw);
}

float box(vec3 p, vec3 w) {
    vec3 q = abs(p)-w;
    return length(max(q,vec3(0.0)))+min(0.0,max(q.x,max(q.y,q.z)));
}
float wrap(float x, float span) {
    return (fract(x/span+0.5)-0.5)*span;
}

vec4 pathMap(vec2 p) {
    vec2 q = (p+vec2(6.0,0.521))*vec2(73.0,61.0)-vec2(0.5);
    float over = min(q.x,0.0)/73.0;
    q = clamp(q,vec2(0.0),vec2(510.99,830.99));
    ivec2 i = ivec2(floor(q));
    vec2 f = fract(q);
    vec4 a = mix(texelFetch(pathTex,i,0),texelFetch(pathTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(pathTex,i+ivec2(0,1),0),texelFetch(pathTex,i+ivec2(1),0),f.x);
    return mix(a,b,f.y)+vec4(0.0,over,0.0,0.0);
}
// Use fresh worn paving below the last mapped course. Match both
// the height and the exposed edge of the existing trail at the join.
vec4 trailAt(vec2 p) {
    vec4 samplePath = pathMap(p);
    if (p.y>= -0.512) { return samplePath; }
    float into = -0.512-p.y;
    float joinWeight = smoothstep(0.0,1.35,into);
    vec2 grid = vec2(p.x-0.039*p.y,p.y)*vec2(1.19,1.68);
    grid.x += 0.37*floor(grid.y);
    float rock = noise2(p*vec2(3.83,2.67));
    float ledge = p.x-lip(p.y)-0.19*(rock-0.5);
    vec2 seam = abs(fract(grid+0.026*rock)-vec2(0.5));
    float joint = smoothstep(0.459,0.496,max(seam.x,seam.y));
    float flag = hashCell(ivec2(floor(grid)));
    float height = 0.011+0.027*flag+0.024*rock-0.026*joint;
    height -= (0.84+0.32*flag)*smoothstep(-0.37,0.21,-ledge);
    float fall = smoothstep(27.0,34.0,into);
    return mix(samplePath,vec4(height-14.0*fall,ledge-10.0*fall,joint,rock),joinWeight);
}

vec4 bay(float x, float y, float z) {
    vec4 b = vec4(0.0,0.917,4.877,2.507);
    if (z>14.81) {
        b = vec4(-3.131,0.271,3.13,2.143);
        if (y>4.212) { b = vec4(-2.411,4.961,5.041,2.411); }
        if (y< -1.817) { b = vec4(-4.131,-6.831,3.571,2.49); }
    }
    if (z>36.41) {
        b = vec4(-7.64,2.013,3.373,2.013);
        if (y<0.731) { b = vec4(-8.571,-4.911,3.731,2.571); }
    }
    if (z>14.81 && z<=36.41) { b.x += -0.717-0.197*(z-17.63); }
    if (z>36.41) { b.x += -4.241-0.181*(z-39.431); }
    return b;
}
vec2 hall(float z) {
    if (z<14.81) { return vec2(6.11,13.63); }
    if (z<36.41) { return vec2(17.63,33.161); }
    return vec2(39.431,54.721);
}
// Rear rock-cut canyon sanctuary & ascending trail for z < -1.5.



float rearLip(float z) {
    float back = smoothstep(3.2,6.2,-z);
    return -4.40+0.32*sin(0.62*z+0.5)*back-0.65*smoothstep(5.8,11.8,-z);
}

float rearFloorY(float x, float z) {
    float st = (-3.25-z+0.12*sin(0.95*x+0.4*z))/0.48;
    float stair = clamp(floor(st)+smoothstep(0.76,1.0,fract(st)),0.0,5.0)*0.18;
    float thresh = 0.14*smoothstep(12.2,12.6,-z)+0.14*smoothstep(12.8,13.2,-z);
    return 0.02+stair+thresh;
}

vec2 rearColumn(vec3 q, float h) {
    float capital = min(q.y,h-0.84-q.y);
    float radius = 0.215+0.055*sq(1.0-sat(q.y/h));
    radius += 0.125*(1.0-smoothstep(0.11,0.40,capital));
    radius += 0.072*bell(25.7*(capital-0.33))+0.040*bell(36.3*(capital-0.46));
    float petal = 0.0;
    if (capital < 0.85 && capital > 0.05) {
        vec2 rot = q.xz/max(0.001,length(q.xz));
        for (int i = 0; i < 4; i++) {
            rot = vec2(sq(rot.x)-sq(rot.y),2.0*rot.x*rot.y);
        }
        float leaf = 0.5+0.5*rot.x;
        float foliage = smoothstep(0.12,0.34,capital)*(1.0-smoothstep(0.49,0.77,capital+0.075*leaf));
        float bud = bell((capital-0.59+0.09*leaf)*26.7);
        petal = foliage*(0.018+0.031*leaf)+0.021*bud;
    }
    float col = length(q.xz)-radius-petal;
    float foot = box(q-vec3(0.0,0.09,0.0),vec3(0.39,0.12,0.39))-0.02;
    float head = box(q-vec3(0.0,h-0.90,0.0),vec3(0.40,0.10,0.40))-0.025;
    return vec2(min(min(foot,head),max(col,max(-q.y,q.y-h+0.84))),capital);
}

vec3 rearShrine(vec3 p, vec3 base) {
    if (!rigChanged()) { return base; }
    float x = p.x-faceX(p.z);
    // Conservative skewed AABB around z in [-23.2, -1.5], x in [-7.8, 3.6], y in [-14.2, 10.6].
    vec3 bq = abs(vec3(x+2.1,p.y+1.8,p.z+12.35))-vec3(5.7,12.4,10.85);
    float bound = (length(max(bq,vec3(0.0)))+min(0.0,max(bq.x,max(bq.y,bq.z))))*0.93;
    if (bound >= base.x) { return base; }
    if (bound > 0.28) { return vec3(bound,base.y,base.z); }

    // Clip all rear geometry strictly behind z = -1.5.
    float clipZ = p.z+1.5;
    float dMin = base.x;
    float mat = base.y;
    float key = base.z;

    // The trail climbs from the landing to the forecourt.
    float zFront = max(clipZ,-16.8-p.z);
    float edge = rearLip(p.z);
    float flY = rearFloorY(x,p.z);
    float wearNoise = noise2(vec2(x*2.1+0.4*p.z,p.z*2.3));
    float stoneFloor = flY+0.016*(wearNoise-0.5);
    float drop = max(0.0,flY-p.y);
    float strataRib = 0.22*sin(0.72*p.y+0.21*p.z)+0.14*sin(1.91*p.y-0.37*p.z);
    float cliffEdge = edge+0.12*drop-0.16*smoothstep(0.0,2.5,drop)+strataRib*smoothstep(0.20,1.2,drop);
    float ledgeOuter = max(max(zFront,cliffEdge-x),x-2.6);
    float dTrail = max(ledgeOuter,max(p.y-stoneFloor,-13.8-p.y))*0.86;
    if (dTrail < dMin) {
        dMin = dTrail;
        if (p.y > stoneFloor-0.18 && x > edge+0.04) {
            mat = 7.0;
            key = wearNoise;
        } else {
            mat = 7.25;
            key = 0.0;
        }
    }

    // Low weathered sandstone parapet along the forecourt canyon brink (z in [-13.15, -5.75]).
    float px = edge+0.34;
    float paraRaw = box(vec3(x-px,p.y-1.22,p.z+9.45),vec3(0.21,0.32,3.70))-0.04;
    if (paraRaw*0.90 < dMin) {
        float emb = abs(wrap(p.z+7.4,2.4))-0.55;
        float para = max(max(paraRaw,-max(emb,1.28-p.y)),clipZ)*0.90;
        if (para < dMin) { dMin = para; mat = 8.0; key = 0.0; }
    }

    // Carve the gallery into the east wall.
    vec3 cq = abs(vec3(x-0.6,p.y-3.2,p.z+9.6))-vec3(2.2,2.9,4.5);
    float cBound = (length(max(cq,vec3(0.0)))+min(0.0,max(cq.x,max(cq.y,cq.z))))*0.92;
    if (cBound < dMin) {
        float rimWall = max(-13.65-p.z,p.z+5.35);
        // Solid sandstone pier/back mass anchored into the cliff at x >= 0.78 and mitered into the rock spur.
        float backMass = max(rimWall,max(0.78-x,max(0.88-p.y,p.y-5.52)));
        // Recess the arches in the pier face.
        float bayZ = wrap(p.z+7.6,3.0);
        float bayMask = max(-12.1-p.z,p.z+6.1);
        float nicheArch = length(vec2(bayZ,max(p.y-2.75,0.0)))-0.76;
        float nicheCut = max(max(bayMask,nicheArch),max(0.68-x,max(x-1.45,1.22-p.y)));
        backMass = max(backMass,-nicheCut);
        // Heavy stepped entablature cornice crowning the side gallery (y in [4.72, 5.36]), mitered into the facade.
        float cornice = abs(p.y-5.04);
        float entab = max(rimWall,max(-0.82-x-0.12*smoothstep(0.16,0.26,cornice),max(x-1.65,cornice-0.32)));
        // Raised stone apron along the colonnade stylobate.
        float stylo = max(rimWall,max(-0.82-x,max(x-1.45,abs(p.y-0.96)-0.16)));
        float gal = min(backMass,min(entab,stylo));
        float gKey = 0.0;
        // The column heads meet the cornice.
        float colZ = wrap(p.z+6.1,3.0);
        float colBox = max(max(-12.55-p.z,p.z+5.65),max(abs(x+0.35)-0.45,max(0.86-p.y,p.y-4.76)));
        if (colBox < gal) {
            vec2 colC = rearColumn(vec3(x+0.35,p.y-0.92,colZ),4.50);
            if (colC.x < gal) { gal = colC.x; gKey = colC.y; }
        }
        // Semicircular arches spanning between the side columns.
        float archDist = length(vec2(bayZ,max(p.y-3.82,0.0)));
        float sideArch = max(max(bayMask,abs(x+0.35)-0.31),max(3.82-p.y,max(p.y-4.78,1.12-archDist)));
        if (sideArch < gal) { gal = sideArch; gKey = 0.0; }
        gal = max(gal,clipZ)*0.90;
        if (gal < dMin) { dMin = gal; mat = 8.0; key = gKey; }

        // Suspend brass lamps in the side bays.
        float sLampBox = max(max(-10.9-p.z,p.z+7.3),max(abs(x-0.18)-0.22,max(3.65-p.y,p.y-4.88)))*0.92;
        if (sLampBox < dMin) {
            vec3 lp = vec3(x-0.18,p.y-3.88,bayZ);
            float pot = length(lp*vec3(1.0,1.42,1.0))-0.175;
            float chain = max(length(lp.xz)-0.017,abs(lp.y-0.46)-0.46);
            float dLamp = min(pot,chain)*0.92;
            if (dLamp < dMin) { dMin = dLamp; mat = 9.0; key = lp.y; }
        }
        // Carved stone votive bowls & flames on the side stylobate.
        float sBowlBox = max(max(-10.9-p.z,p.z+7.3),max(abs(x+0.08)-0.28,max(0.92-p.y,p.y-1.45)))*0.92;
        if (sBowlBox < dMin) {
            vec2 bv = vec2(x+0.08,bayZ);
            float bowl = max(length(bv)-0.22-0.025*cos(p.y*35.0),abs(p.y-1.08)-0.13)*0.92;
            if (bowl < dMin) { dMin = bowl; mat = 8.0; key = 0.0; }
            float flame = length(vec3(bv.x,0.65*(p.y-1.27),bv.y))-0.082;
            if (flame < dMin) { dMin = flame; mat = 9.5; key = p.y-1.27; }
        }
    }

    // Vaulted doorway and broken pediment around the tholos.
    float archX = -2.45;
    vec3 sqB = abs(vec3(x+2.0,p.y+2.0,p.z+17.5))-vec3(5.5,12.2,5.5);
    float sBound = (length(max(sqB,vec3(0.0)))+min(0.0,max(sqB.x,max(sqB.y,sqB.z))))*0.92;
    if (sBound < dMin) {
        // Massive stratified red-sandstone cliff spur projecting from the east wall across the path head.
        float spurNoise = 0.34*sin(0.51*p.y+0.27*x)+0.22*sin(1.43*p.y-0.31*p.z);
        float topRidge = 8.95+0.55*sin(0.45*x+0.3*p.z)+0.30*sin(1.1*x);
        float westSlope = -5.95+0.11*max(0.0,p.y-1.0)+0.06*max(0.0,-p.y)+0.36*spurNoise;
        float spur = max(max(p.z+13.45,-22.6-p.z),max(westSlope-x,max(x-3.1,max(p.y-topRidge,-13.8-p.y))));
        // Step the cliff brow back to z = -15.45 above the entablature so the upper tholos sits in a recessed alcove.
        float alcoveBack = max(-15.45-p.z,max(abs(x-archX)-3.65,5.48-p.y));
        spur = max(spur,-alcoveBack);

        // Carve deep vaulted central sanctuary portal into the rock spur (z = -13.45 to -16.65).
        float dx = x-archX;
        float portalArc = length(vec2(dx,max(p.y-3.32,0.0)))-0.92;
        float portalCut = max(portalArc,max(1.18-p.y,max(p.z+13.15,-16.65-p.z)));
        spur = max(spur,-portalCut);

        // Recess the niches beside the arch.
        float sideDx = abs(dx)-1.92;
        float sideArc = length(vec2(sideDx,max(p.y-3.12,0.0)))-0.46;
        float sideCut = max(sideArc,max(1.56-p.y,max(p.z+13.30,-14.18-p.z)));
        spur = max(spur,-sideCut);

        // Inner sacred altar stone inside the deep sanctuary chamber.
        float altar = box(vec3(dx,p.y-1.52,p.z+15.95),vec3(0.58,0.34,0.34))-0.025;
        float dSpur = spur*0.86;
        if (dSpur < dMin) { dMin = dSpur; mat = 7.25; key = 0.0; }

        // Carved architectural masonry of the Petra sanctuary facade (mat 8.0).
        float dArch = 99.0;
        float aKey = 0.0;
        if (altar < dArch) { dArch = altar; aKey = 0.0; }

        // Carved semicircular arch voussoir trim framing the central sanctuary portal.
        float ring = max(abs(portalArc-0.07)-0.085,max(1.18-p.y,abs(p.z+13.40)-0.16));
        dArch = min(dArch,ring);

        // Project the fluted columns from the facade.
        float colFBox = max(abs(p.z+13.02)-0.45,max(abs(dx)-3.12,max(0.86-p.y,p.y-5.05)));
        if (colFBox < dArch) {
            float c1 = abs(dx)-1.20;
            float c2 = abs(dx)-2.66;
            float cx = c1;
            if (abs(c2) < abs(c1)) { cx = c2; }
            vec2 colF = rearColumn(vec3(cx,p.y-0.92,p.z+13.02),4.78);
            if (colF.x < dArch) { dArch = colF.x; aKey = colF.y; }
        }

        // Main Nabataean stepped entablature & projecting cornice (y in [4.78, 5.54]).
        float eCorn = abs(p.y-5.16);
        float zEnt = p.z+13.45;
        float entMain = box(vec3(dx,eCorn,zEnt),vec3(3.38+0.14*smoothstep(0.16,0.28,eCorn),0.38,0.82+0.14*smoothstep(0.16,0.28,eCorn)))-0.02;
        dArch = min(dArch,entMain);

        // Upper Petra broken-pediment wing pavilions & central cylindrical Tholos (y in [5.50, 8.65]).
        float upperBox = max(max(-15.10-p.z,p.z+12.70),max(abs(dx)-3.35,max(5.45-p.y,p.y-8.75)));
        if (upperBox < dArch) {
            float wingX = abs(dx)-2.22;
            float wingRoof = 6.42+0.52*sat((3.10-abs(dx))/1.65);
            float wing = max(box(vec3(wingX,p.y-6.25,p.z+13.75),vec3(0.92,0.82,0.68)),p.y-wingRoof);
            float wingTrim = box(vec3(wingX,p.y-wingRoof+0.06,p.z+13.70),vec3(0.99,0.10,0.75));
            dArch = min(dArch,min(wing,wingTrim));

            // Central cylindrical rock-cut Tholos (Petra Treasury rotunda) at (archX, z = -13.90).
            vec2 tv = vec2(dx,p.z+13.90);
            float tr = length(tv);
            float drum = max(tr-0.84,max(5.52-p.y,p.y-7.36));
            // Ring the drum with fluted half-columns.
            float tAng = atan(tv.y,tv.x+0.000001);
            float sAng = wrap(tAng,1.04719755);
            vec2 cPos = vec2(tr*cos(sAng)-0.82,tr*sin(sAng));
            float miniCol = max(length(cPos)-0.135,max(5.56-p.y,p.y-7.30));
            // Stepped circular tholos cornice, conical roof (Lipschitz-normalized), and carved stone urn finial.
            float tCorn = max(tr-0.98,abs(p.y-7.46)-0.12);
            float coneR = max(0.0,0.94*(1.0-(p.y-7.58)/0.62));
            float tRoof = max((tr-coneR)*0.55,max(7.58-p.y,p.y-8.20));
            float urn = length(vec3(tv.x,0.72*(p.y-8.36),tv.y))-0.18;
            float tholos = min(min(drum,miniCol),min(min(tCorn,tRoof),urn));
            dArch = min(dArch,tholos);
        }

        dArch = max(dArch,clipZ)*0.90;
        if (dArch < dMin) { dMin = dArch; mat = 8.0; key = aKey; }

        // Hanging brass oil-lamp inside the grand sanctuary portal (z = -13.55, y = 3.74).
        float pLampBox = max(abs(dx)-0.22,max(abs(p.z+13.55)-0.22,max(3.52-p.y,p.y-4.42)))*0.92;
        if (pLampBox < dMin) {
            vec3 lp = vec3(dx,p.y-3.74,p.z+13.55);
            float pot = length(lp*vec3(1.0,1.42,1.0))-0.185;
            float chain = max(length(lp.xz)-0.017,abs(lp.y-0.32)-0.32);
            float dLamp = min(pot,chain)*0.92;
            if (dLamp < dMin) { dMin = dLamp; mat = 9.0; key = lp.y; }
        }

        // Flanking votive stone bowls & flames at the portal threshold.
        float pBowlBox = max(abs(abs(dx)-0.98)-0.30,max(abs(p.z+12.75)-0.30,max(0.95-p.y,p.y-1.55)))*0.92;
        if (pBowlBox < dMin) {
            vec2 bv = vec2(abs(dx)-0.98,p.z+12.75);
            float bowl = max(length(bv)-0.24-0.028*cos(p.y*35.0),abs(p.y-1.14)-0.14)*0.92;
            if (bowl < dMin) { dMin = bowl; mat = 8.0; key = 0.0; }
            float flame = length(vec3(bv.x,0.65*(p.y-1.35),bv.y))-0.088;
            if (flame < dMin) { dMin = flame; mat = 9.5; key = p.y-1.35; }
        }

        // Inner altar candle cluster inside the glowing sanctuary chamber.
        float aBox = max(abs(dx)-0.22,max(abs(p.z+15.90)-0.20,abs(p.y-1.96)-0.22))*0.92;
        if (aBox < dMin) {
            vec2 av = vec2(dx,p.z+15.90);
            float aFlame = length(vec3(av.x*0.75,0.65*(p.y-1.96),av.y))-0.11;
            if (aFlame < dMin) { dMin = aFlame; mat = 9.5; key = p.y-1.96; }
        }
    }

    return vec3(dMin,mat,key);
}

vec3 sdf(vec3 p) {
    float x = p.x-faceX(p.z);
    vec4 r = strata(p.zy);
    float west = p.x-r.x;
    float bed = p.y+13.03;
    float rock = min(west,bed);
    float mat = 1.0;
    if (bed<west) { mat = 2.0; }
    float east = r.y-p.x;
    float key = 0.0;
    if (p.z<14.81) {
        float frame = max(5.813-p.z,max(-p.y-0.39,p.y-6.37));
        east = max(east,min(-frame,0.61-x));
        if (x<0.77 && p.z<12.97 && x> -9.91) {
            vec4 path = trailAt(vec2(x,p.z));
            float ledge = max(-path.y,p.z-12.411);
            float trail = max(ledge,p.y-path.x);
            float base = max(max(ledge-0.31+0.111*p.y+0.146*(r.w-1.71),p.y-path.x+0.131),p.z-12.714);
            if (base<rock) { rock = base; mat = 1.125; }
            if (trail<rock) { rock = trail; mat = 3.0; key = path.z; }
        }
    }
    if (p.z<5.03) {
        east = min(east,5.43-p.z);
        vec3 result = vec3(rock,mat,key);
        if (east<rock) { result = vec3(east,1.0,0.0); }
        return rearShrine(p,result);
    }
    if (p.z>56.0 || p.y< -9.41 || p.y>11.041 || x< -19.11) {
        if (east<rock) { return vec3(east,1.0,0.0); }
        return vec3(rock,mat,key);
    }
    vec4 b = bay(x,p.y,p.z);
    vec2 rn = hall(p.z);
    float rim = max(rn.x-p.z,p.z-rn.y);
    vec3 q = vec3(x-b.x,p.y-b.y,wrap(p.z-rn.x-0.391,b.w));
    float lid = abs(q.y - 0.5 * b.z) - 0.5 * b.z;
    float broad = max(rim - 0.617, lid - 0.591);
    east = min(east, max(broad, -q.x + 0.24));
    east = max(east, min(-broad, -q.x + 0.24));
    float cut = max(rim, max(lid, q.x - 4.75));
    east = max(east, -cut);
    float gap = abs(q.z) - 0.5 * b.w;
    float portal = length(vec2(gap, max(q.y - 1.517, 0.0))) - 0.72;
    float niche = max(portal, max(q.x - 6.65, max(-q.y, rim)));
    east = max(east, -niche);
    // Let the stone under each gallery spread back into the cliff.
    float dropY = max(0.0, -(q.y + 0.24));
    float talus = smoothstep(0.0,1.541,dropY);
    float toe = 0.44 - dropY * 0.78 + 0.241*talus*(r.w-1.53);
    float corbelSlope = -q.x - toe;
    float corbel = max(rim - 0.58 + dropY*0.21, max(corbelSlope, max(q.y + 0.04, -q.y - 2.45)));
    east = min(east, corbel);
    if (east < rock) { rock = east; mat = 1.0; }
    rock = min(rock, max(0.761, max(-q.x - 0.691, broad)));
    if (broad > 0.641 || q.x < -1.91) { return vec3(rock, mat, key); }
    float cornice = abs(q.y - b.z - 0.201);
    float entab = max(rim - 0.311, max(-q.x - 0.44 - 0.14 * smoothstep(0.257, 0.323, cornice), cornice - 0.33));
    float apron = max(rim - 0.56, max(-q.x - 0.46, abs(q.y + 0.22) - 0.24));
    float shelf = min(apron, entab);
    if (shelf < rock) { rock = shelf; mat = 4.0; key = 0.0; }
    if (q.x > 3.25 && rim < 0.0) {
        float carved = max(max(abs(portal - 0.087) - 0.079, abs(q.x - 4.68) - 0.14), -q.y);
        if (carved < rock) { rock = carved; mat = 4.0; }
    }
    // The wide carving and lintel are resolved above. Bound the
    // column, basin, and lantern together before carving the capital.
    float outer = max(rim,max(-q.x-0.713,q.x-1.011));
    if (outer>=rock) { return vec3(rock,mat,key); }
    float capital = min(q.y,b.z-0.941-q.y);
    float radius = 0.229+0.063*sq(1.0-q.y/b.z);
    radius += 0.141*(1.0-smoothstep(0.114,0.42,capital));
    radius += 0.081*bell(25.71*(capital-0.339))+0.044*bell(36.31*(capital-0.467));
    float petal = 0.0;
    if (capital<0.891) {
        vec2 rot = q.xz/max(0.001,length(q.xz));
        for (int i = 0; i<4; i++) {
            rot = vec2(sq(rot.x)-sq(rot.y),2.0*rot.x*rot.y);
        }
        float leaf = 0.5+0.5*rot.x;
        float foliage = smoothstep(0.131,0.357,capital)*(1.0-smoothstep(0.51,0.791,capital+0.079*leaf));
        float bud = bell((capital-0.614+0.097*leaf)*26.71);
        petal = foliage*(0.019+0.033*leaf)+0.023*bud;
    }
    float col = length(q.xz)-radius-petal;
    float foot = box(q-vec3(0.0,0.09,0.0),vec3(0.434,0.124,0.434))-0.021;
    float head = box(q-vec3(0.0,b.z-1.021,0.0),vec3(0.441,0.103,0.441))-0.029;
    float pillar = min(min(foot,head),max(col,-capital));
    float v = q.y-b.z+1.19;
    float barrel = length(vec2(gap,max(v,0.0)));
    float arch = max(abs(q.x)-0.341,max(-v-0.041,0.391*b.w-barrel));
    arch = max(arch,q.y-b.z);
    float trim = max(abs(q.x)-0.421,max(abs(barrel-0.421*b.w)-0.047,-v));
    float shell = max(rim,min(pillar,min(arch,trim)));
    if (shell<rock) { mat = 4.0; rock = shell; key = capital; }
    vec3 lamp = vec3(q.x-0.817,q.y-b.z+1.831,gap);
    float pot = length(lamp*vec3(1.0,1.421,1.0))-0.184;
    float thread = max(length(lamp.xz)-0.017,abs(lamp.y-0.951)-0.931);
    float fire = max(rim,min(pot,thread));
    if (fire<rock) { rock = fire; mat = 5.0; key = lamp.y; }
    // Raised votive basins at the entry to each excavated bay.
    vec2 bowl = vec2(q.x-0.431,gap+0.291);
    float basin = max(rim,max(length(bowl)-0.241-0.031*cos(q.y*37.0),abs(q.y-0.137)-0.149));
    if (basin<rock) { rock = basin; mat = 4.0; key = 0.0; }
    float wick = max(rim,length(vec3(bowl.x,0.64*(q.y-0.361),bowl.y))-0.087);
    if (wick<rock) { rock = wick; mat = 6.0; key = q.y-0.361; }
    return vec3(rock,mat,key);
}

// The cliffs are height fields in ZY. When the sight line leaves the
// galleries, switch to bracketing and refining the bank intersection.
// A lower bound on advance avoids pinning the ray to a grazing ridge.
vec2 valley(vec3 p) {
    vec2 limits = strata(p.zy).xy;
    float r = p.y+13.03;
    float side = min(p.x-limits.x,limits.y-p.x);
    if (r < side) { return vec2(r,2.0); }
    return vec2(side,1.0);
}
vec4 approachHit(vec3 eye, vec3 ray) {
    if (ray.x+ray.z*0.307 < -0.391 || (ray.x+ray.z*0.307 < -0.251 && ray.y>0.091)) {
        float z = 5.31;
        float pre = z;
        for (int k = 0; k < 103; k++) {
            vec3 u = eye+ray*z;
            if (u.z > 149.0 || u.y > 31.91) { return vec4(230.0,0.0,0.0,0.0); }
            vec2 s = valley(u);
            if (s.x < 0.0) {
                for (int j = 0; j < 6; j++) {
                    float mid = 0.5*(pre+z);
                    if (valley(eye+ray*mid).x < 0.0) { z = mid; } else { pre = mid; }
                }
                return vec4(z,valley(eye+ray*z).y,0.0,float(k));
            }
            pre = z;
            z += clamp(s.x*0.89,0.19+0.0117*z,1.77+0.039*z);
        }
        return vec4(230.0,0.0,0.0,0.0);
    }
    float d = 1.817;
    if (ray.y> -0.06) { d = max(4.019,(5.21-eye.z)/max(0.1,ray.z)); }
    float lo = d;
    for (int i = 0; i < 94; i++) {
        vec3 p = eye+d*ray;
        if (p.y > 31.91 || p.z > 149.0) { break; }
        if (p.z<12.13 && p.x-faceX(p.z)< -1.19) {
            vec4 path = trailAt(vec2(p.x-faceX(p.z),p.z));
            float gap = max(-path.y-0.89,p.y-path.x);
            float span = min(gap,min(12.61-p.z,faceX(p.z)-p.x-0.87));
            if (span>0.023) {
                lo = d;
                d += max(0.031,0.901*span);
                continue;
            }
        }
        bool gorge = p.x-faceX(p.z) < -17.71 || p.z > 55.71 || p.y > 12.1;
        vec3 h = vec3(0.0);
        if (gorge) { h = vec3(valley(p),0.0); }
        else { h = sdf(p); }
        if (h.x < 0.0019+0.000221*d) {
            float hi = d;
            if (gorge || h.x < -0.0021) {
                for (int j = 0; j < 4; j++) {
                    float mid = 0.5*(lo+hi);
                    if (sdf(eye+ray*mid).x < 0.0019+0.000221*mid) { hi = mid; } else { lo = mid; }
                }
                h = sdf(eye+ray*hi);
            }
            return vec4(hi,h.yz,float(i));
        }
        lo = d;
        float stepLength = max(0.0091+d*0.00193,h.x*0.78);
        if (p.z < 3.41 && p.y > 1.317) {
            float reach = 3.51-p.z;
            if (ray.y < -0.001) { reach = min(reach,(p.y-1.211)/(-ray.y)); }
            stepLength = max(stepLength,reach*0.93);
        }
        if (gorge) { stepLength = clamp(0.61*h.x,0.149+0.011*d,1.457+0.027*d); }
        d += stepLength;
    }
    return vec4(230.0,0.0,0.0,0.0);
}



bool openValley(vec3 p) {
    return p.x-faceX(p.z)< -17.71 || p.z>55.71 || p.y>13.9 || p.z< -35.0;
}

// Outside the approach use a short, conservative stride from the eye.
vec4 traverse(vec3 eye, vec3 ray) {
    float d = 0.017;
    float lo = d;
    for (int i = 0; i < 164; i++) {
        vec3 p = eye+ray*d;
        if ((p.y>31.91 && ray.y>=0.0) || abs(p.z)>149.0 || d>191.0) { break; }
        bool gorge = openValley(p);
        vec3 h = vec3(0.0);
        if (gorge) { h = vec3(valley(p),0.0); }
        else { h = sdf(p); }
        float pixel = 0.0019+0.000221*d;
        if (h.x<pixel) {
            float hi = d;
            for (int j = 0; j < 6; j++) {
                float mid = 0.5*(lo+hi);
                vec3 q = eye+ray*mid;
                float surface = 0.0;
                if (openValley(q)) { surface = valley(q).x; }
                else { surface = sdf(q).x; }
                if (surface<0.0019+0.000221*mid) { hi = mid; }
                else { lo = mid; }
            }
            vec3 q = eye+ray*hi;
            if (openValley(q)) { h = vec3(valley(q),0.0); }
            else { h = sdf(q); }
            return vec4(hi,h.yz,float(i));
        }
        lo = d;
        float advance = clamp(0.639*h.x,0.0071+0.0017*d,1.051+0.017*d);
        if (gorge) { advance = clamp(0.57*h.x,0.085+0.008*d,1.76+0.034*d); }
        if (p.y>14.11 && ray.y<0.0) { advance = min(advance,max(0.1,p.y-13.77)); }
        d += advance;
    }
    return vec4(230.0,0.0,0.0,0.0);
}

// The approach uses coarser depth refinement. Phase in the extra
// precision on the same surface, keeping separate silhouettes distinct.
vec4 hitWorld(vec3 eye, vec3 ray) {
    if (!rigChanged()) { return approachHit(eye,ray); }
    float shift = length(eye-authoredEye());
    float angle = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    angle = max(angle,length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0)));
    float departure = max(shift*0.83,max(angle*4.81,(rigFov()-1.0)*3.27));
    if (departure>=1.0) { return traverse(eye,ray); }
    vec4 front = approachHit(eye,ray);
    if (departure<=0.0001) { return front; }
    vec4 full = traverse(eye,ray);
    float weight = smoothstep(0.0,1.0,departure);
    float span = abs(front.x-full.x);
    float tolerance = 0.03+0.018*min(front.x,full.x);
    if (front.y==full.y && span<tolerance) {
        return mix(front,full,weight);
    }
    float threshold = 0.31+0.41*sat(span/(0.11+span));
    if (weight<threshold) { return front; }
    return full;
}

vec4 draw(vec2 uv) {
    return hitWorld(camera(),viewRay(uv));
}

void main() { fragColor = draw(v_texCoord); }
