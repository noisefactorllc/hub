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
uniform sampler2D mesaTex;
uniform sampler2D pathTex;
uniform sampler2D sunTex;
uniform sampler2D hitTex;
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
vec4 sunMap(vec2 p) {
    vec2 q = vec2(log((21.0+p.x)/16.0)/0.0064,(p.y+20.0)/0.194666667)-vec2(0.5);
    q = clamp(q,vec2(0.0),vec2(382.99,226.99));
    ivec2 i = ivec2(floor(q));
    vec2 f = fract(q);
    vec4 a = mix(texelFetch(sunTex,i,0),texelFetch(sunTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(sunTex,i+ivec2(0,1),0),texelFetch(sunTex,i+ivec2(1),0),f.x);
    return mix(a,b,f.y);
}

// Behind the mapped valley, sample the same projected western rim
// along the sunbeam instead of extending the last shadow texel.
vec4 sundial(vec2 p) {
    vec4 mapped = sunMap(vec2(max(-5.0,p.x),p.y));
    if (p.x>= -5.0) { return mapped; }
    vec3 sun = keyLight();
    vec2 slope = sun.xy/sun.z;
    vec2 rim = vec2(-500.0);
    for (int i = 0; i < 14; i++) {
        float f = float(i);
        float reach = 0.41+0.751*f+0.241*f*f;
        vec2 u = vec2(p.x+reach,p.y+slope.y*reach);
        if (u.y>21.31) { break; }
        float lipX = strata(u).x-slope.x*reach;
        rim = max(rim,vec2(lipX,lipX-(0.049+0.043*haze)*reach));
    }
    return mix(mapped,vec4(rim,0.0,1.0),smoothstep(5.0,8.0,-p.x));
}

float litAt(vec3 p, float width) {
    vec2 bounds = sundial(p.zy).xy;
    return 0.67*smoothstep(-width,width,p.x-bounds.x)+0.33*smoothstep(-width,width,p.x-bounds.y);
}

// The original view looks down the gorge. Keep its projection at rest
// and bring in the surrounding sky smoothly as the view opens or turns.
float canyonOpening() {
    if (!rigChanged()) { return 0.0; }
    float bend = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    return smoothstep(0.0,0.24,max(bend,rigFov()-1.0));
}

vec2 canyonClouds(vec2 p, vec2 scale, float t) {
    float g = fbm(p*scale+vec2(0.071*sin(t),0.061*cos(t)));
    float n = fbm(p*14.671+vec2(0.97*g));
    return vec2(g,n);
}

// Sample each distant escarpment at its own elevation. The ledges rise
// in steps and thin beds follow the slopes under the eroded cap.
vec2 distantMesa(vec2 arc, float f) {
    float az = arc.x+0.031*sin(arc.x*37.0);
    float terrace = fbm(vec2(az*4.7,11.0+9.717*f));
    float spur = fbm(vec2(arc.x*10.1+4.1*f,0.717+17.31*f));
    float cap = smoothstep(0.36,0.71,spur);
    float peak = 0.081+0.123*terrace-0.079*f+floor(terrace*6.0)*0.009;
    peak += 0.091*cap+0.021*noise2(vec2(arc.x*47.1,9.1*f));
    float bed = arc.y+0.011*terrace+0.003*spur;
    float band = noise2(vec2(az*4.1,bed*147.0+f));
    float flutes = noise2(vec2(arc.x*81.0+f,bed*6.71));
    float grit = noise2(arc*vec2(157.7,243.1));
    float shade = 0.461+0.207*band+0.239*flutes+0.171*grit+0.119*cap;
    shade += 0.137*bell(117.0*(peak-arc.y-0.003));
    return vec2(peak,shade);
}

vec3 sky(vec3 d, float t) {
    float opening = canyonOpening();
    vec2 s = d.xy/max(0.063,d.z);
    float radius = max(length(d.xz),0.00001);
    float side = opening*(1.0-smoothstep(0.39,0.74,d.z/radius));
    // The angular cut lies inside the forward projection, where the
    // surrounding chart contributes nothing. Overhead use the tangent
    // plane at the zenith instead of stretching longitude to a point.
    vec2 arc = vec2(0.0,d.y/max(0.21,radius));
    if (side>0.0 && radius>0.00001) { arc.x = 6.41+atan(d.x,-d.z); }
    float overhead = opening*smoothstep(0.39,0.73,d.y);
    vec2 clouds = vec2(0.0);
    if (overhead<1.0) {
        if (side<1.0) { clouds = canyonClouds(s,vec2(2.141,7.31),t); }
        if (side>0.0) {
            vec2 farClouds = canyonClouds(arc,vec2(2.141,7.31),t);
            clouds = mix(clouds,farClouds,side);
        }
    }
    if (overhead>0.0) {
        vec2 dome = d.xz*(2.31/(1.0+d.y));
        clouds = mix(clouds,canyonClouds(dome,vec2(3.27,4.11),t),overhead);
    }
    float g = clouds.x;
    float n = clouds.y;
    float sun = length(d-keyLight());
    vec3 c = mix(vec3(0.913,0.461,0.287),vec3(0.167,0.161,0.25),smoothstep(0.09,0.49,d.y));
    c *= 0.3+0.631*g+0.371*n;
    c += vec3(0.817,0.347,0.131)*smoothstep(0.551,0.78,0.61*g+0.39*n);
    c += vec3(0.381,0.261,0.091)*exp(-2.271*sun);
    c += vec3(2.11,0.91,0.391)*exp(-7.611*sun);
    c += vec3(43.7,35.7,21.71)*bell(sun*97.7);
    vec2 sheet = d.xz/max(d.y,0.061);
    vec2 q = sheet*1.871+vec2(0.137*sin(t),0.144*cos(t));
    float cumulus = fbm(q+0.91*vec2(g,n));
    float puff = fbm(q*3.41+vec2(1.731*cumulus));
    float mass = smoothstep(0.313,0.701,cumulus*0.711+puff*0.291);
    float cover = mass*(1.0-bell(23.41*sun));
    vec3 under = mix(vec3(0.076,0.039,0.091),vec3(0.449,0.237,0.193),sat(2.17*puff-0.213));
    float rim = bell((mass-0.247)*5.11);
    c = mix(c,under,0.911*cover);
    c += vec3(3.21,1.071,0.223)*rim*exp(-6.93*sun)*(0.56+0.79*puff);
    if (d.y>0.47) { return c; }
    float height = mix(s.y,arc.y,side);
    float az = s.x+0.031*sin(s.x*37.0);
    for (int ridge = 0; ridge < 4; ridge++) {
        float f = float(ridge);
        vec2 profile = vec2(0.0);
        if (side<1.0) {
            float terrace = fbm(vec2(az*4.7,11.0+9.717*f));
            float peak = 0.091+0.046*terrace-0.079*f+floor(terrace*6.0)*0.009+terrace*0.073+0.031*abs(s.x);
            profile = vec2(peak,0.71+0.24*noise2(s*71.7));
        }
        if (side>0.0) { profile = mix(profile,distantMesa(arc,f),side); }
        float veil = smoothstep(profile.x-0.002,profile.x+0.001,height);
        vec3 rock = vec3(0.641,0.317,0.237)*(1.0-0.209*f);
        c = mix(rock*profile.y,c,veil);
    }
    // Downward views can see the distant canyon floor. Its rock grain
    // remains continuous as the view passes through the nadir.
    if (d.y< -0.51 && opening>0.0) {
        vec2 floorUV = d.xz/(-d.y);
        float scree = fbm(floorUV*9.17)+0.31*noise2(floorUV*141.0);
        vec3 floorRock = vec3(0.641,0.317,0.237)*0.373*(0.53+0.46*scree);
        c = mix(c,floorRock,opening*smoothstep(0.51,0.92,-d.y));
    }
    return c;
}


vec3 normalAt(vec3 p, float e) {
    vec3 a = vec3(e,-e,-e);
    vec3 n = vec3(0.0);
    for (int ni = 0; ni < 4; ni++) {
        vec3 o = (ni == 0) ? a : ((ni == 1) ? a.yxy : ((ni == 2) ? a.yyx : vec3(e)));
        n += o*sdf(p+o).x;
    }
    return n/max(0.00001,length(n));
}
float shadow(vec3 p, vec3 n, float dist) {
    vec3 l = keyLight();
    float d = 0.157;
    float sh = 1.0;
    for (int i = 0; i<6; i++) {
        vec3 v = p+l*d+n*(0.041+0.00041*dist);
        float x = v.x-faceX(v.z);
        float h = 2.0;
        if (v.z<12.37 && x< -1.031) {
            vec4 path = trailAt(vec2(x,v.z));
            h = max(v.y-path.x,-path.y);
        } else if (v.z<55.51 && v.y> -7.01 && v.y<10.97 && x> -17.33) {
            h = sdf(v).x;
        } else {
            h = strata(v.zy).y-v.x;
        }
        sh = min(sh,11.71*h/d);
        if (sh<0.001 || d>10.3) { break; }
        d += clamp(h,0.057,2.41);
    }
    return sat(sh);
}
vec3 river(vec3 p, vec3 ray, float t) {
    vec2 q = p.xz*vec2(1.73,3.71);
    vec2 ripple = vec2(cos(t),sin(t));
    float flow = fbm(q+1.71*ripple);
    float waterline = abs(p.x-meander(p.z));
    float wake = sq(smoothstep(0.971,1.83,waterline+0.33*flow));
    float glint = noise2(p.xz*vec2(7.7,16.91)+vec2(0.81*flow)+0.79*ripple);
    float beam = bell(9.311*(ray.x+0.591+0.134*(glint-0.5)));
    vec3 water = mix(vec3(0.007,0.031,0.029),vec3(0.079,0.161,0.191),flow);
    water *= 0.691+0.43*glint-0.34*wake;
    vec3 sun = vec3(1.371,0.771,0.231)*sq(beam)*(0.119+1.27*smoothstep(0.431,0.769,flow+0.137*glint));
    sun *= 0.261+0.739*bell((ray.x+0.597)*14.61);
    return water+sun*(0.79+0.21*litAt(p,0.91));
}
vec3 warmPetraMasonryAlbedo(vec3 mat, vec3 q, vec4 b, float hitDist, float vStrata, float crust) {
    vec3 petraRose = mix(vec3(0.42, 0.165, 0.105), vec3(1.18, 0.72, 0.43), smoothstep(0.28, 0.78, vStrata));
    vec3 res = mix(mat, petraRose * (0.58 + 0.42 * crust), 0.52);

    float collar = min(q.y, b.z - 0.941 - q.y);
    if (collar < 0.931 && collar > 0.091 && length(q.xz) < 0.64) {
        vec2 rot = q.xz / max(0.001, length(q.xz));
        for (int i = 0; i < 4; i++) {
            rot = vec2(sq(rot.x) - sq(rot.y), 2.0 * rot.x * rot.y);
        }
        float leaf = 0.5 + 0.5 * rot.x;
        float ribs = sq(leaf) * smoothstep(0.051, 0.251, collar) * (1.0 - smoothstep(0.541, 0.881, collar));
        float emboss = bell((collar - 0.614 + 0.097 * leaf) * 32.0);
        res *= 0.82 + 0.88 * ribs + 0.62 * emboss;
        res += vec3(0.19, 0.085, 0.025) * emboss;
    }
    float flute = cos(57.41 * q.z) * cos(57.41 * q.x);
    float arc = length(vec2(abs(q.z) - b.w * 0.5, max(q.y - 1.517, 0.0)));
    float ring = bell((arc - 0.781) * 36.71);
    if (q.x > 3.2) { res *= 0.78 + 0.60 * ring; }
    float framing = min(q.y, b.z - 0.93 - q.y);
    float fret = (0.51 + 0.49 * cos(117.71 * q.z)) * bell(14.11 * (framing - 0.531));
    res *= 1.0 + 0.65 * fret + 0.28 * bell((framing - 0.661) * 64.7);
    res *= 1.12 + 0.11 * flute;
    float block = abs(wrap(q.y, 0.561));
    res *= 0.66 + 0.34 * smoothstep(0.0, 0.017 + 0.0004 * hitDist, block);
    return res;
}

vec3 templeShrineGlow(vec3 p, vec3 q, vec4 b, float fire, float t) {
    if (p.z <= 5.0 || p.z >= 58.0 || q.x <= 1.2) { return vec3(0.0); }
    float dish = abs(q.z) - b.w * 0.5;
    float innerWash = smoothstep(1.21, 2.78, q.x) * (1.0 - smoothstep(0.20, 2.85, abs(q.y - 1.15)));
    float archCenter = exp(-sq(dish * 1.45));
    vec3 spill = vec3(1.65, 0.56, 0.09) * fire * innerWash * (0.38 + 0.62 * archCenter);

    float sillArea = smoothstep(4.25, 5.63, q.x);
    float pools = bell(4.20 * dish) * bell(3.40 * (q.y - 0.34));
    float votive = bell(15.0 * (q.y - 0.34)) * bell(dish * 3.45);
    float candles = pow(sat(cos(dish * 36.0 + 0.06 * sin(11.0 * t))), 3.0);
    vec3 shrine = sillArea * fire * (vec3(6.4, 1.55, 0.14) * pools + vec3(28.0, 9.2, 0.95) * votive * candles);
    // Fade the spill into the rock around the end bays.
    vec2 rn = hall(p.z);
    float interior = smoothstep(0.0,0.43,min(p.z-rn.x,rn.y-p.z));
    return (1.117*spill+shrine)*interior;
}

vec3 stone(vec3 p, vec3 ray, vec4 hit, float t) {
    float e = 0.0087+hit.x*0.000811;
    vec3 norm = vec3(0.0,1.0,0.0);
    float ao = 1.0;
    float occlusion = 1.0;
    if (hit.y==3.0) {
        vec2 v = vec2(p.x-faceX(p.z),p.z);
        float ePath = 0.031;
        vec2 rx = vec2(ePath,0.0);
        vec2 rz = vec2(0.307*ePath,ePath);
        float dx = 0.0;
        float dz = 0.0;
        float ahead = 0.0;
        for (int ti = 0; ti < 5; ti++) {
            vec2 off = (ti == 0) ? -rx : ((ti == 1) ? rx : ((ti == 2) ? -rz : ((ti == 3) ? rz : vec2(0.13,0.161))));
            float tv = trailAt(v+off).x;
            if (ti == 0) { dx += tv; }
            else if (ti == 1) { dx -= tv; }
            else if (ti == 2) { dz += tv; }
            else if (ti == 3) { dz -= tv; }
            else { ahead = tv; }
        }
        norm = normalize(vec3(dx,2.0*ePath,dz));
        ao = sat(1.0+1.31*(p.y-ahead));
        occlusion = 1.0-0.591*hit.z;
    } else if (hit.y==1.125) {
        float slope = 0.307+0.499*cos(p.z*0.841+0.33)+0.261*cos(p.z*1.78);
        norm = normalize(vec3(-1.0,0.109+noise2(p.zy*8.41),slope));
        ao = 0.71;
        occlusion = 0.781;
    } else if (p.x-faceX(p.z)< -17.71 || p.z>56.71 || p.y>11.41) {
        float eps = 0.047+hit.x*0.0019;
        vec2 rx = vec2(eps,0.0);
        vec2 pos = vec2(0.0);
        vec2 dz = vec2(0.0);
        vec2 dy = vec2(0.0);
        vec2 covePos = vec2(0.0);
        for (int si = 0; si < 6; si++) {
            vec2 off = (si == 0) ? vec2(0.0) : ((si == 1) ? -rx : ((si == 2) ? rx : ((si == 3) ? -rx.yx : ((si == 4) ? rx.yx : vec2(0.416,1.13)))));
            vec2 sv = strata(p.zy+off).xy;
            if (si == 0) { pos = sv; }
            else if (si == 1) { dz += sv; }
            else if (si == 2) { dz -= sv; }
            else if (si == 3) { dy += sv; }
            else if (si == 4) { dy -= sv; }
            else { covePos = sv; }
        }
        vec2 dir = vec2(1.0,0.0);
        if (p.x>0.5*(pos.x+pos.y)) { dir = vec2(0.0,-1.0); }
        norm = normalize(vec3(2.0*eps*(dir.x+dir.y),dot(dir,dy),dot(dir,dz)));
        float cove = dot(dir,covePos-pos);
        ao = 0.281+0.719*smoothstep(-2.41,0.69,-cove);
    } else {
        norm = normalAt(p,e);
        for (int ai = 0; ai < 2; ai++) {
            float sVal = sdf(p+norm*((ai == 0) ? 0.239 : 0.871)).x;
            if (ai == 0) { ao = sat(sVal*4.173); } else { occlusion = sat(sVal*1.117); }
        }
    }
    float x = p.x-faceX(p.z);
    vec4 b = bay(x,p.y,p.z);
    float start = hall(p.z).x;
    vec3 q = vec3(x-b.x,p.y-b.y,wrap(p.z-start-0.391,b.w));
    vec3 lantern = vec3(q.x-0.817,q.y-b.z+1.831,abs(q.z)-0.5*b.w);
    float d = length(lantern);
    // Attach flicker to the fixture. Blend the phase where adjacent
    // lamps contribute equally at the dividing column.
    float fixture = p.z-q.z+b.w*(smoothstep(-0.411,0.411,q.z)-0.5);
    float fire = lamps*(0.79+0.097*sin(7.0*t+fixture)+0.091*cos(13.0*t+1.217*fixture));
    vec2 borders = hall(p.z);
    fire *= smoothstep(borders.x,borders.x+1.19,p.z)*(1.0-smoothstep(borders.y-0.79,borders.y,p.z));
    if (hit.y>5.5) {
        float ember = bell(13.71*hit.z);
        return vec3(1.87,0.47,0.047)*fire+vec3(11.9,4.29,0.41)*ember*fire;
    }
    if (hit.y > 4.5) {
        if (hit.z > -0.013 && hit.z < 0.137) {
            float wick = bell((hit.z-0.043)*23.7);
            float lattice = 0.24+0.76*smoothstep(0.0,0.71,abs(sin(lantern.x*41.711)));
            return vec3(12.17,2.971,0.171)*fire*lattice*(0.31+wick);
        }
        return vec3(0.861,0.291,0.071)*(0.671+0.591*norm.y)*fire;
    }
    vec2 uv = vec2(0.831*p.z+p.x*0.371,p.y+p.x*0.171);
    if (hit.y > 2.5 && hit.y < 3.5) {
        uv = vec2(p.x+0.117*p.y,p.z+0.911*p.y);
    }
    if (hit.y<1.5) {
        uv = vec2(p.z+p.x*0.593,p.y+0.131*p.x+0.111*p.z);
    }
    float patchy = fbm(0.741*uv);
    float seams = fbm(vec2(0.671*uv.x,7.11*(uv.y+0.471*patchy)));
    float crust = fbm(17.541*uv);
    float grain = mix(noise2(uv*111.1),0.51,smoothstep(2.31,14.0,hit.x));
    float veins = noise2(vec2(8.31*uv.x,36.41*(uv.y+0.081*seams)));
    vec3 n = normalize(norm+vec3(veins-0.5,crust-0.51,grain-0.5)*(0.107+0.421*erosion));
    float v = 0.44*patchy+0.349*seams+0.251*crust;
    vec3 pale = vec3(1.131,0.677,0.43);
    vec3 red = vec3(0.213,0.072,0.059);
    vec3 mat = mix(red,pale,smoothstep(0.341,0.76,v));
    mat *= (0.331+0.471*veins+0.376*grain+0.317*crust);
    if (hit.y > 3.5) {
        mat = warmPetraMasonryAlbedo(mat,q,b,hit.x,v,crust);
    }
    if (hit.y > 2.5 && hit.y < 3.5) {
        mat = mix(mat,vec3(0.873,0.471,0.307)*(0.437+0.881*crust),0.411);
        mat *= (1.19-0.391*hit.z);
    }
    vec3 sun = keyLight();
    float direct = sat(dot(n,sun)+0.091);
    if (hit.y==3.0) { direct = mix(direct,0.491,0.46); }
    float bounce = 0.173*sat(-n.y)+0.12*sat(-n.x)+0.211*sat(n.y);
    vec3 ambient = vec3(0.467,0.341,0.441)*(0.441+0.636*sat(n.y))+vec3(0.571,0.271,0.143)*bounce;
    float sh = 0.0;
    if (direct > 0.0) {
        float masonry = smoothstep(-7.17,-3.73,x);
        if (hit.y==1.125) { masonry = 0.0; }
        if (masonry < 1.0) {
            float shadeX = p.x-strata(p.zy+vec2(1.31,0.91)).x;
            sh = smoothstep(0.87,1.741,shadeX)*smoothstep(-19.1,1.0,p.y);
        }
        if (masonry > 0.0) { sh = mix(sh,shadow(p,norm,hit.x),masonry); }
    }
    if (hit.y>3.5 && d>0.417) { sh = max(sh,0.41*sat(1.0-q.x*0.613)); }
    float facingSun = litAt(p,0.431+hit.x*0.013);
    sh *= 0.11+0.89*facingSun;
    vec3 light = vec3(3.71,2.271,1.317)*direct*sh*sunlight;
    if (hit.y<1.5) {
        float layer = noise2(vec2(uv.x*1.77,uv.y*0.417));
        float gash = fbm(vec2(uv.x*3.711+0.74*layer,uv.y*0.431));
        float band = abs(2.0*fract(uv.y*0.47+0.361*layer)-1.0);
        mat *= mix(vec3(0.361,0.231,0.371),vec3(1.39,1.13,0.99),smoothstep(0.11,0.741,0.67*gash+0.31*band));
        float crest = smoothstep(0.29,0.771,layer+0.217*crust)*sq(sat(-ray.z*norm.z+0.131))*smoothstep(15.21,39.81,hit.x);
        light += vec3(2.31,0.931,0.441)*sunlight*crest*facingSun;
    }
    float facing = sat(dot(n,-lantern/max(0.014,d)));
    vec3 lamp = vec3(13.11,3.931,0.371)*fire*facing*exp(-d*0.861)/(0.097+d*d);
    if (hit.y>3.5) {
        float facingRim = pow(sat(1.0+dot(norm,ray)),3.0);
        light += vec3(1.741,0.731,0.271)*facingRim*sat(-n.x+0.37)*sunlight;
    }
    float cavity = 0.19+0.81*ao*(0.21+0.79*occlusion);
    vec3 col = mat*(ambient*cavity+light+lamp);
    col += templeShrineGlow(p,q,b,fire,t);
    vec3 shrine = vec3(q.x-0.431,q.y-0.361,abs(q.z)-0.5*b.w+0.291);
    float spill = dot(shrine,shrine);
    float sideLight = sat(-dot(n,shrine)/sqrt(spill+0.003));
    col += vec3(1.59,0.391,0.037)*fire*(0.29+0.71*sideLight)*exp(-spill*0.83)/(0.293+spill);

    col += vec3(1.13,0.271,0.033)*fire*bell(d*2.23)*smoothstep(4.91,5.41,p.z);
    col += vec3(2.91,1.33,0.381)*sh*pow(sat(dot(sun,reflect(ray,n))),21.0)*sat(grain-0.711);
    if (hit.y<1.5 && p.y< -7.1) {
        float gap = abs(p.x-meander(p.z));
        float apron = (1.0-smoothstep(2.9,8.11,gap))*smoothstep(7.1,12.41,-p.y);
        vec2 bank = vec2(p.x+0.19*p.y,p.z-0.39*p.y);
        float brush = noise2(bank*vec2(1.73,2.41));
        float clump = smoothstep(0.33,0.711,brush+0.177*grain);
        vec3 leaf = vec3(0.081,0.107,0.039)*(0.27+0.71*crust+0.461*grain);
        col = mix(col,leaf*sq(0.49+0.57*ao),clump*apron);
        col *= 1.0-0.47*apron;
    }
    return col;
}

vec3 atmosphere(vec3 eye, vec3 ray, vec3 c, float dist, float t) {
    float angle = length(ray-keyLight());
    vec3 fog = mix(vec3(0.219,0.191,0.269),vec3(0.461,0.239,0.176),exp(-2.79*angle));
    float depth = 1.0-exp(-max(0.0,dist-4.21)*(0.0031+0.009*haze));
    vec3 col = mix(c,fog,depth);
    // Continue the same dust veil across the distant ridges and the
    // last measured section of the gorge. Leave the sun clear above it.
    float ridge = canyonOpening()*(1.0-smoothstep(-0.02,0.16,ray.y));
    if (dist>190.0) { col = mix(c,fog,ridge*0.81); }
    else { col = mix(col,fog,0.33*ridge*smoothstep(97.0,188.0,dist)); }
    float reach = min(dist,84.0);
    float opening = canyonOpening();
    float sunward = mix(1.0,smoothstep(0.0,0.23,ray.z-0.73*ray.x),opening);
    if (dist>7.19 && sunward>0.0) {
        float u = (ray.y+ray.x*0.411)/max(0.23,ray.z-0.73*ray.x);
        float v = ray.x-0.51*ray.y;
        float w = fbm(vec2(u*113.91+0.131*sin(t),v*2.911+0.173*cos(t)));
        float integral = 0.0;
        for (int i = 0; i<8; i++) {
            float d = (float(i)+0.5)*reach/8.0;
            vec3 p = eye+ray*d;
            // The logarithmic shadow atlas begins at the mouth of the
            // gorge. Stop sampling sunlight as the ray leaves the atlas.
            float sun = 0.0;
            if (p.z> -8.0) {
                sun = litAt(vec3(p.xy,max(p.z,-5.0)),1.73)*smoothstep(-8.0,-5.0,p.z);
            }
            float thick = 0.89*bell((p.y-0.17)*0.147)+0.11;
            integral += thick*exp(-0.024*d)*sun;
        }
        float a = 0.53+1.03*w;
        float beam = 0.00691*integral*reach*sq(a)*smoothstep(6.71,21.1,dist);
        col += vec3(0.791,0.281,0.079)*beam*sunlight*exp(-3.761*angle)*bell((u+0.067)*11.17)*sunward;
    }
    float valley = smoothstep(28.0,94.0,reach)*bell((ray.y+0.047)*8.01);
    float rear = opening*(1.0-smoothstep(0.31,0.74,ray.z));
    if (rear>0.0 && reach>28.0) {
        float drift = fbm(ray.xz*3.51+vec2(0.111*sin(t),0.127*cos(t)));
        float dust = smoothstep(28.0,94.0,reach)*bell((ray.y+0.091-0.119*drift)*6.71);
        valley = mix(valley,dust*(0.341+0.73*drift),rear);
    }
    col += valley*vec3(0.349,0.177,0.083)*sunlight;
    col += vec3(0.231,0.141,0.091)*exp(-6.317*angle);
    return col;
}

// Shading for the rear rock-cut canyon sanctuary (hit.y >= 6.5).
// Matches stone()'s Petra sandstone albedo, stratification, sunlight, and warm sanctuary firelight.

float rearShadow(vec3 p, vec3 n, float dist) {
    vec3 l = keyLight();
    float d = 0.16;
    float sh = 1.0;
    for (int i = 0; i < 6; i++) {
        vec3 v = p+l*d+n*(0.042+0.00041*dist);
        float h = sdf(v).x;
        sh = min(sh,11.5*h/d);
        if (sh < 0.001 || d > 9.5) { break; }
        d += clamp(h,0.06,2.2);
    }
    return sat(sh);
}

vec3 rearLampLocal(int k) {
    // Returns (localX, y, z) in cliff-local coordinates for each sanctuary light source.
    if (k == 0) { return vec3(0.18,3.88,-7.6); }
    if (k == 1) { return vec3(0.18,3.88,-10.6); }
    if (k == 2) { return vec3(-2.45,3.74,-13.55); }
    if (k == 3) { return vec3(-2.45,2.05,-15.75); }
    if (k == 4) { return vec3(-1.47,1.35,-12.75); }
    return vec3(-3.43,1.35,-12.75);
}

vec3 rearStone(vec3 p, vec3 ray, vec4 hit, float t) {
    float e = 0.0087+hit.x*0.000811;
    vec3 norm = normalAt(p,e);
    float ao = 0.0;
    float occlusion = 0.0;
    for (int ai = 0; ai < 2; ai++) {
        float sVal = sdf(p+norm*((ai == 0) ? 0.239 : 0.871)).x;
        if (ai == 0) { ao = sat(sVal*4.173); } else { occlusion = sat(sVal*1.117); }
    }
    float x = p.x-faceX(p.z);

    // Loop-exact sanctuary fire flicker tied to world z so adjacent fixtures vary organically.
    float fire = lamps*(0.81+0.095*sin(7.0*t+p.z*0.73)+0.088*cos(13.0*t+p.z*1.17));

    // Emissive votive flames (mat 9.5) and hanging hammered-brass oil lamps (mat 9.0).
    if (hit.y > 9.25) {
        float ember = bell(13.71*hit.z);
        return vec3(1.87,0.47,0.047)*fire+vec3(11.9,4.29,0.41)*ember*fire;
    }
    if (hit.y > 8.5) {
        if (hit.z > -0.015 && hit.z < 0.137) {
            float wick = bell((hit.z-0.043)*23.7);
            float lattice = 0.24+0.76*smoothstep(0.0,0.71,abs(sin(x*41.711+p.z*19.3)));
            return vec3(12.17,2.971,0.171)*fire*lattice*(0.31+wick);
        }
        return vec3(0.861,0.291,0.071)*(0.671+0.591*norm.y)*fire;
    }

    // Sandstone UV & stratification matching stone() for path (7.0), cliff rock (7.25), and carved masonry (8.0).
    vec2 uv = vec2(0.831*p.z+p.x*0.371,p.y+p.x*0.171);
    if (hit.y < 7.15) {
        uv = vec2(p.x+0.117*p.y,p.z+0.911*p.y);
    } else if (hit.y < 7.5) {
        uv = vec2(p.z+p.x*0.593,p.y+0.131*p.x+0.111*p.z);
    }

    float patchy = fbm(0.741*uv);
    float seams = fbm(vec2(0.671*uv.x,7.11*(uv.y+0.471*patchy)));
    float crust = fbm(17.541*uv);
    float grain = mix(noise2(uv*111.1),0.51,smoothstep(2.31,14.0,hit.x));
    float veins = noise2(vec2(8.31*uv.x,36.41*(uv.y+0.081*seams)));
    vec3 n = normalize(norm+vec3(veins-0.5,crust-0.51,grain-0.5)*(0.107+0.421*erosion));
    float v = 0.44*patchy+0.349*seams+0.251*crust;
    vec3 pale = vec3(1.131,0.677,0.43);
    vec3 red = vec3(0.213,0.072,0.059);
    vec3 mat = mix(red,pale,smoothstep(0.341,0.76,v));
    mat *= (0.331+0.471*veins+0.376*grain+0.317*crust);

    if (hit.y >= 7.5) {
        // Warm Petra rose-gold carved sandstone masonry with ashlar block courses & capital ribs.
        vec3 petraRose = mix(vec3(0.42,0.165,0.105),vec3(1.18,0.72,0.43),smoothstep(0.28,0.78,v));
        mat = mix(mat,petraRose*(0.58+0.42*crust),0.52);
        float cap = hit.z;
        if (cap > 0.09 && cap < 0.88) {
            float emboss = bell((cap-0.58)*24.0);
            float ribs = smoothstep(0.06,0.26,cap)*(1.0-smoothstep(0.52,0.84,cap));
            mat *= 0.88+0.46*ribs+0.42*emboss;
            mat += vec3(0.18,0.08,0.024)*emboss;
        }
        float flute = cos(48.0*x)*cos(48.0*p.z);
        mat *= 1.08+0.09*flute;
        float blockY = abs(wrap(p.y-0.92,0.561));
        float blockX = abs(wrap(x+p.z*0.5+0.45*floor((p.y-0.92)/0.561),1.15));
        float mortar = min(blockY,blockX);
        mat *= 0.68+0.32*smoothstep(0.0,0.018+0.0004*hit.x,mortar);
    } else if (hit.y < 7.15) {
        // Worn sandstone flagstones on the ascending trail & forecourt.
        mat = mix(mat,vec3(0.873,0.471,0.307)*(0.437+0.881*crust),0.411);
        float flagX = abs(wrap(x+0.31*sin(0.9*p.z),0.92));
        float flagZ = abs(wrap(p.z+0.12*sin(1.2*x),0.60));
        float crack = 1.0-smoothstep(0.012,0.055,min(flagX,flagZ));
        mat *= (1.16-0.36*crack);
    } else {
        // Stratified sandstone cliff spur & gorge apron matching stone()'s cliff strata.
        float layer = noise2(vec2(uv.x*1.77,uv.y*0.417));
        float gash = fbm(vec2(uv.x*3.711+0.74*layer,uv.y*0.431));
        float band = abs(2.0*fract(uv.y*0.47+0.361*layer)-1.0);
        mat *= mix(vec3(0.361,0.231,0.371),vec3(1.39,1.13,0.99),smoothstep(0.11,0.741,0.67*gash+0.31*band));
    }

    vec3 sun = keyLight();
    float direct = sat(dot(n,sun)+0.091);
    if (hit.y < 7.15) { direct = mix(direct,0.491,0.46); }
    float bounce = 0.173*sat(-n.y)+0.12*sat(-n.x)+0.211*sat(n.y);
    vec3 ambient = vec3(0.467,0.341,0.441)*(0.441+0.636*sat(n.y))+vec3(0.571,0.271,0.143)*bounce;

    float sh = 0.0;
    if (direct > 0.0) {
        sh = rearShadow(p,norm,hit.x);
    }
    float facingSun = litAt(p,0.431+hit.x*0.013);
    sh *= 0.16+0.84*facingSun;
    vec3 light = vec3(3.71,2.271,1.317)*direct*sh*sunlight;

    // Warm sanctuary firelight from hanging brass lamps, threshold votive bowls, and inner altar.
    vec3 lampSum = vec3(0.0);
    for (int k = 0; k < 6; k++) {
        vec3 ll = rearLampLocal(k);
        vec3 lp = vec3(faceX(ll.z)+ll.x,ll.y,ll.z);
        vec3 dl = lp-p;
        float r2 = dot(dl,dl);
        float d = sqrt(max(0.0004,r2));
        float facing = 0.24+0.76*sat(dot(n,dl/d));
        float gain = 1.0;
        if (k == 3) { gain = 1.65; }
        if (k >= 4) { gain = 0.55; }
        lampSum += vec3(11.8,3.65,0.36)*fire*gain*facing*exp(-d*0.68)/(0.12+r2);
    }

    if (hit.y >= 7.5) {
        float facingRim = sat(1.0+dot(norm,ray));
        facingRim = facingRim*sq(facingRim);
        light += vec3(1.55,0.68,0.25)*facingRim*sat(-n.x+0.35+0.25*n.z)*sunlight;
    }

    float cavity = 0.21+0.79*ao*(0.24+0.76*occlusion);
    vec3 col = mat*(ambient*cavity+light+lampSum);

    // Warm golden sanctuary interior wash spilling out of the deep arched portal (z < -13.2).
    if (p.z < -12.8 && abs(x+2.45) < 1.35 && p.y > 0.9 && p.y < 4.8) {
        float depthIn = smoothstep(13.0,15.6,-p.z);
        float centerW = exp(-sq((x+2.45)*1.15))*exp(-sq((p.y-2.3)*0.65));
        col += vec3(2.45,0.82,0.14)*fire*depthIn*(0.35+0.65*centerW);
    }

    // Subtle sunlit sandstone sparkle & canyon floor greenery matching stone().
    float spec = sat(dot(sun,reflect(ray,n)));
    float s2 = sq(spec);
    float s4 = sq(s2);
    float s8 = sq(s4);
    float s16 = sq(s8);
    col += vec3(2.6,1.18,0.34)*sh*s16*s4*spec*sat(grain-0.711);

    if (hit.y >= 7.15 && hit.y < 7.5 && p.y < -7.1) {
        float gap = abs(p.x-meander(p.z));
        float apron = (1.0-smoothstep(2.9,8.11,gap))*smoothstep(7.1,12.41,-p.y);
        vec2 bank = vec2(p.x+0.19*p.y,p.z-0.39*p.y);
        float brush = noise2(bank*vec2(1.73,2.41));
        float clump = smoothstep(0.33,0.711,brush+0.177*grain);
        vec3 leaf = vec3(0.081,0.107,0.039)*(0.27+0.71*crust+0.461*grain);
        col = mix(col,leaf*sq(0.49+0.57*ao),clump*apron);
        col *= 1.0-0.47*apron;
    }

    return col;
}

vec4 draw(vec2 uv) {
    float t = tau();
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    ivec2 extent = ivec2(textureSize(hitTex,0));
    vec4 hit = texelFetch(hitTex,min(ivec2(uv*vec2(extent)),extent-ivec2(1)),0);
    vec3 p = eye+ray*hit.x;
    vec3 c = vec3(0.0);
    if (hit.y < 0.5) { c = sky(ray,t); }
    else if (hit.y > 1.5 && hit.y < 2.5) { c = river(p,ray,t); }
    else if (hit.y>=6.5) { c = rearStone(p,ray,hit,t); }
    else { c = stone(p,ray,hit,t); }
    return vec4(atmosphere(eye,ray,c,hit.x,t),hit.x);
}

void main() { fragColor = draw(v_texCoord); }
