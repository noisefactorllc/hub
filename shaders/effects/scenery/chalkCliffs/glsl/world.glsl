#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float surf;
uniform float sunlight;
uniform float chalk;
uniform float turf;
uniform float warmth;
uniform sampler2D wallTex;
uniform sampler2D archTex;
uniform sampler2D shingleTex;
uniform sampler2D waveTex;
uniform sampler2D cloudTex;
uniform sampler2D hitTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 48.0;
float wrapMod(float x, float m) { return x-m*floor(x/m); }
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

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hash21(ivec2(i)),hash21(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hash21(ivec2(i+vec2(0.0,1.0))),hash21(ivec2(i+vec2(1.0))),f.x),f.y);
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

float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(ivec2(vec2(i.x,y0))),hash21(ivec2(vec2(i.x+1.0,y0))),u.x),
               mix(hash21(ivec2(vec2(i.x,y1))),hash21(ivec2(vec2(i.x+1.0,y1))),u.x),u.y);
}


float alongNoise(vec2 p, float cycles) {
    return mappedNoise(p*(cycles/PERIOD_Z),cycles);
}
float cove(float z) { return wrapMod(z+9.0,PERIOD_Z)-24.0; }
float strata(vec3 p) {
    float z = TAU*(p.z/PERIOD_Z);
    return p.y+0.187*sin(z*2.0+0.241*p.x)+0.016*p.x+0.056*sin(0.91*p.x+3.0*z);
}
float inshore(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 0.17+0.89*sin(3.0*a-1.1)+1.11*sin(2.0*a+0.13)-1.171*bell(0.61*(cove(z)-13.0))-3.971*bell(0.41*(cove(z)+10.5));
}
vec4 wallAt(vec2 uv) {
    vec2 size = vec2(textureSize(wallTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(wallTex,i,0),texelFetch(wallTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(wallTex,i+ivec2(0,1),0),texelFetch(wallTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 archAt(vec2 uv) {
    vec2 size = vec2(textureSize(archTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(archTex,i,0),texelFetch(archTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(archTex,i+ivec2(0,1),0),texelFetch(archTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 shingleAt(vec2 uv) {
    vec2 size = vec2(textureSize(shingleTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(shingleTex,i,0),texelFetch(shingleTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(shingleTex,i+ivec2(0,1),0),texelFetch(shingleTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 waveAt(vec2 uv) {
    vec2 size = vec2(textureSize(waveTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(waveTex,i,0),texelFetch(waveTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(waveTex,i+ivec2(0,1),0),texelFetch(waveTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 cloudAt(vec2 uv) {
    vec2 size = vec2(textureSize(cloudTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(cloudTex,i,0),texelFetch(cloudTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(cloudTex,i+ivec2(0,1),0),texelFetch(cloudTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 hitAt(vec2 uv) {
    vec2 size = vec2(textureSize(hitTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(hitTex,i,0),texelFetch(hitTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(hitTex,i+ivec2(0,1),0),texelFetch(hitTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec3 skyKey() { return normalize(vec3(-0.831,0.401,-0.37)); }
vec3 camera() {
    float a = tau();
    return vec3(-12.51-0.91*sin(a-0.591)+1.641*(drift-0.5),4.23+0.293*sin(2.0*a)+2.13*(altitude-0.5),PERIOD_Z*fract(travel));
}
vec3 sight(vec2 uv) {
    vec3 eye = camera();
    float t = tau();
    vec3 axis = normalize(vec3(0.419+0.083*sin(t-0.641)-0.099*(drift-0.5),-0.044-0.029*sin(t)-0.121*(altitude-0.5),1.0));
    vec3 right = normalize(vec3(axis.z,0.0,-axis.x));
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.x*1.24,resolution.y);
    return normalize(axis*0.973+p.x*right+p.y*cross(axis,right));
}
// The axes of the original shot, and the program view set upon them.
mat3 shot() {
    float t = tau();
    vec3 axis = normalize(vec3(0.419+0.083*sin(t-0.641)-0.099*(drift-0.5),-0.044-0.029*sin(t)-0.121*(altitude-0.5),1.0));
    vec3 right = normalize(vec3(axis.z,0.0,-axis.x));
    return mat3(right,cross(axis,right),axis);
}
vec3 station() {
    vec3 eye = camera();
    if (rigChanged()) {
        mat3 axes = shot();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.0);
        eye.z = wrapMod(eye.z,PERIOD_Z);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!rigChanged()) { return sight(uv); }
    mat3 axes = shot();
    vec2 p = rigFov()*(uv-vec2(0.5))*resolution/min(resolution.x*1.24,resolution.y);
    return rigDirection(normalize(axes[2]*0.973+p.x*axes[0]+p.y*axes[1]),axes[0],axes[1],axes[2]);
}
// The haze counts distance at the height of the original shot. The air
// thins out from there up to a higher eye.
float reachOf(vec3 eye, vec3 ray, float d) {
    if (!rigChanged()) { return d; }
    float lift = max(0.0,eye.y-camera().y);
    float thin = exp(-lift/6.0);
    if (-ray.y*d<0.001) { return d*thin; }
    return 6.0*(exp(-max(0.0,lift+ray.y*d)/6.0)-thin)/(-ray.y)+max(0.0,d+lift/ray.y);
}
// Elevation and plan are sampled independently, so the front can
// project beyond a hollow foot. Half a turn puts the seam offshore.
vec4 fault(vec3 p) {
    return wallAt(vec2((p.y+1.0)/10.0,(fract(p.z/PERIOD_Z)*1536.0+1.0)/1538.0));
}
vec4 portal(vec3 p) {
    return archAt((p.xy+vec2(13.5,1.0))/vec2(18.0,10.0));
}
vec4 coveFloor(vec2 p) {
    return shingleAt(vec2((p.x*24.0+272.0)/384.0,(fract(p.y/PERIOD_Z)*1152.0+1.0)/1154.0));
}
// Single-scattering approximation near the sun, grading from the
// cool zenith to the maritime haze reflected in the Channel.
vec3 skyTint(vec3 rd) {
    vec3 sunDir = normalize(vec3(-0.821,0.197,0.59));
    float sunAmt = 0.58 + 0.58 * sat(sunlight);
    float up = sat(rd.y);
    float sunCos = dot(rd, sunDir);
    float sunDot = sat(sunCos);

    float g = 0.68;
    float hg = (1.0 - g * g) / (4.0 * 3.14159265 * pow(max(0.07, 1.0 + g * g - 2.0 * g * sunCos), 1.5));
    float mieGlow = sat(hg * 0.24) * exp(-up * 4.8);

    vec3 zenBlue = vec3(0.026, 0.119, 0.281);
    vec3 midBlue = vec3(0.091, 0.211, 0.359);
    vec3 coolHor = vec3(0.271, 0.317, 0.351);
    vec3 warmHor = vec3(0.57, 0.413, 0.261) * sunAmt;
    float sunSide = sat(pow(max(0.0001, sunDot), 1.35) * 0.88 + 0.16);
    vec3 horCol = mix(coolHor, warmHor, sunSide);

    vec3 sky = mix(horCol, midBlue, smoothstep(0.0, 0.22, up));
    sky = mix(sky, zenBlue, smoothstep(0.18, 0.68, up));
    sky += vec3(0.98, 0.78, 0.46) * (pow(max(0.0001, sunDot), 14.0) * 0.24 + mieGlow * 0.34) * sunAmt;

    return sky;
}
vec4 wave(vec2 v) {
    vec2 uv = (fract(v/vec2(12.0,48.0))*vec2(384.0,1536.0)+vec2(1.0))/vec2(386.0,1538.0);
    return waveAt(uv);
}

float mineralAt(vec3 p, float cycles) {
    vec3 v = p*(cycles*64.0/PERIOD_Z);
    float y = floor(v.y);
    float f = fract(v.y);
    vec2 q = vec2(v.x+113.0*y,v.z);
    return mix(mappedNoise(q,cycles*64.0),mappedNoise(q+vec2(113.0,0.0),cycles*64.0),f*f*(3.0-2.0*f));
}

// Flint nodules interrupt fine laminated beds. Decimetre bedding
// relief and exposed seams modulate both albedo and the grazing light.
vec3 chalkLight(vec3 p, vec4 hit, vec3 ray) {
    float d = hit.x;
    float ao = hit.y;
    float direct = hit.z;
    float split = strata(p);
    vec2 v = vec2(p.x+0.311*p.y,p.z);
    float joint = mineralAt(p,1.0);
    float n = mineralAt(p,4.0);
    float fine = mineralAt(p,16.0);
    float grain = mineralAt(p,31.0);
    float level = split+0.083*(joint-0.5)+0.031*(n-0.5)+0.011*fine;
    float relief = noise2(vec2(level*19.17,0.391*p.x+0.53*n));
    float tint = noise2(vec2(level*3.31,0.111*p.x+0.11*joint));
    float band = level*5.891+0.381*sin(6.71*level)+0.139*joint+0.051*relief;
    float flint = abs(fract(band)-0.5);
    float black = (1.0-smoothstep(0.007,0.047+0.00073*d,flint))*smoothstep(0.351,0.618,n+0.191*fine);
    float wall = min(1.0,smoothstep(0.011,0.081,abs(joint-0.541))+0.73*fine);
    float crack = abs(fract(4.911*split+0.391*joint)-0.5);
    float undercut = (1.0-smoothstep(0.0,0.113,crack))*(1.0-smoothstep(14.31,33.1,d));
    float detail = 0.23+0.237*relief+0.253*fine+0.139*tint+0.573*grain;
    detail *= (1.0-0.501*black)*(0.417+0.583*wall)*(1.0-0.201*undercut);
    vec3 plaster = mix(vec3(0.37,0.183,0.087),vec3(0.911,0.803,0.67),sat(0.19+0.311*chalk+0.313*tint+0.217*joint));
    vec3 earth = vec3(0.103,0.069,0.047);
    float tidal = smoothstep(0.209,0.371,p.y+0.087*(n-0.5));
    float wet = smoothstep(0.11,1.007,p.y+0.211*n);
    plaster = mix(earth,plaster,0.39*wet+0.61*tidal);
    float cap = 9.17;
    vec4 tile = fault(p);
    cap = tile.y-p.y;
    if (rigChanged()) { cap = mix(cap,-1.5,smoothstep(24.0,43.0,p.x-tile.x)); }
    if (hit.w>2.5) {
        float turfed = cap;
        cap = portal(p).w;
        if (rigChanged()) { cap = mix(cap,min(cap,turfed),smoothstep(7.0,12.0,p.x)); }
    }
    if (p.x< -2.0 && abs(cove(p.z-7.811))<2.31) { cap = 5.311-p.y; }
    float root = 1.0-smoothstep(-0.39,0.57,cap-1.471*(n-0.54)-1.76*joint+0.267);
    root *= smoothstep(0.57,1.91,p.y);
    float grass = sat(root*(0.39+1.331*turf));
    float shoot = alongNoise(vec2(p.x+0.177*p.y,p.z+0.057*p.y),1584.0);
    float straw = sat(0.571*joint+0.431*shoot+0.211*n);
    vec3 cover = mix(vec3(0.027,0.041,0.011),vec3(0.287,0.231,0.063),straw*straw);
    float scatter = 0.113*max(0.0,shoot-grain);
    if (hit.w>1.5 && hit.w<2.5) {
        vec4 deposit = coveFloor(p.xz);
        float chalkRock = smoothstep(0.044,0.177,deposit.y);
        float pocket = smoothstep(0.213,0.48,deposit.z+0.13*n);
        float dark = smoothstep(-0.091,0.41,p.y);
        vec3 wetStone = mix(vec3(0.082,0.084,0.041),vec3(0.301,0.255,0.167),grain);
        vec3 pale = mix(vec3(0.359,0.319,0.279),vec3(0.691,0.639,0.533),deposit.z);
        vec3 shingle = mix(wetStone,pale,dark);
        plaster = mix(shingle,plaster,0.371*chalkRock*pocket);
        detail = 0.611+0.431*grain+0.451*fine;
        grass = 0.0;
    }
    vec3 base = mix(plaster,cover,grass)*detail;
    vec3 ambient = vec3(0.086,0.089,0.113)+vec3(0.079,0.047,0.031)*smoothstep(0.51,4.09,p.y);
    float energy = 0.371+1.121*sunlight;
    vec3 light = vec3(1.09,0.781,0.497)*energy*(direct+scatter*grass);
    return base*(ambient*(0.83+0.17*joint)*ao*ao+light*mix(0.591,1.0,ao))*(0.481+0.551*tidal);
}
vec3 chalkSky(vec3 ray) {
    vec2 q = vec2(0.33+atan(ray.x,ray.z)/2.43,max(0.0,ray.y)/0.91);
    if (!rigChanged()) { return cloudAt(q).rgb; }
    // The chart covers the sky above the coast. Set it up three times
    // around the horizon. Each copy dissolves into the next at its edge.
    float turnTo = (q.x-0.5)*2.43;
    vec3 sky = vec3(0.0);
    vec3 tint = skyTint(ray);
    float sum = 0.0;
    for (int i = 0; i<3; i++) {
        float a = wrapMod(turnTo-float(i)*TAU/3.0+0.5*TAU,TAU)-0.5*TAU;
        float w = 1.0-smoothstep(0.881,1.213,abs(a));
        if (w>0.0) {
            // Take the light of the painted sky out and put the light of
            // this direction in, so the sun stays on its own side.
            float b = a+0.17*2.43;
            vec3 painted = vec3(sin(b)*length(ray.xz),ray.y,cos(b)*length(ray.xz));
            sky += w*max(vec3(0.0),cloudAt(vec2(0.5+a/2.43,q.y)).rgb+tint-skyTint(painted));
            sum += w;
        }
    }
    return mix(sky/sum,tint,smoothstep(0.71,0.93,ray.y));
}
vec2 projectRay(vec3 r) {
    if (rigChanged()) {
        // The mirror looks up the visible coast through the program view.
        mat3 axes = shot();
        vec3 a = rigDirection(axes[0],axes[0],axes[1],axes[2]);
        vec3 b = rigDirection(axes[1],axes[0],axes[1],axes[2]);
        vec3 c = rigDirection(axes[2],axes[0],axes[1],axes[2]);
        vec2 q = vec2(dot(r,a),dot(r,b))*0.973/(rigFov()*max(0.071,dot(r,c)));
        return q*min(resolution.x*1.24,resolution.y)/resolution+vec2(0.5);
    }
    float t = tau();
    vec3 axis = normalize(vec3(0.419+0.083*sin(t-0.641)-0.099*(drift-0.5),-0.044-0.029*sin(t)-0.121*(altitude-0.5),1.0));
    vec3 right = normalize(vec3(axis.z,0.0,-axis.x));
    vec2 p = vec2(dot(r,right),dot(r,cross(axis,right)))*0.973/max(0.071,dot(r,axis));
    return p*min(resolution.x*1.24,resolution.y)/resolution+vec2(0.5);
}
vec3 channel(vec3 p, vec4 hit, vec3 ray) {
    float d = hit.x;
    vec4 w = wave(p.xz);
    vec2 cap = wave(p.xz*4.0+vec2(0.719,1.331)).yz;
    vec2 ripple = wave(p.xz*9.0+vec2(0.71,3.91)).yz;
    float lobe = 1.0-smoothstep(8.0,33.0,d);
    float swell = 1.0-smoothstep(12.0,57.0,d);
    vec2 grad = (w.yz+0.431*cap*lobe+0.211*ripple*lobe*lobe)*swell;
    vec3 n = normalize(vec3(-grad.x,1.0,-grad.y));
    vec3 bounce = reflect(ray,n);
    bounce.y = abs(bounce.y);
    vec3 sky = chalkSky(bounce);
    float fresnel = 0.027+0.557*pow(1.0-sat(-dot(ray,n)),4.1);
    float shadow = hit.z;
    vec2 test = projectRay(bounce);
    vec4 mirror = hitAt(test);
    float coverage = smoothstep(0.091,0.89,mirror.w)*smoothstep(0.41,0.971,mirror.x/max(0.01,d));
    float fade = smoothstep(0.0,0.27,min(min(test.x,test.y),min(1.0-test.x,1.0-test.y)));
    sky = mix(sky,vec3(0.079,0.061,0.051)+vec3(0.637,0.411,0.23)*mirror.z,coverage*fade);
    vec3 deep = vec3(0.013,0.059,0.067);
    vec3 jade = vec3(0.032,0.127,0.087);
    vec3 body = mix(deep,jade,lobe)*mix(0.317,1.0,shadow)*(0.921+0.93*w.x*swell-0.49*grad.y);
    vec3 color = mix(body,sky,fresnel);
    float glint = pow(sat(dot(bounce,normalize(vec3(-0.739,0.139,0.571)))),157.0);
    color += vec3(1.7,1.13,0.71)*glint*(0.13+0.51*sunlight);
    if (d<61.0) {
        vec2 q = p.xz+vec2(0.141*sin(tau()),w.x*1.19);
        float wash = alongNoise(q,129.0);
        float comb = alongNoise(q*1.0+vec2(0.173*wash),597.0);
        float lace = alongNoise(q+vec2(0.53*wash,0.33*comb),1248.0);
        float nearRock = 1.0-smoothstep(0.011,0.391+0.59*wash,hit.y);
        float top = smoothstep(0.063,0.131,w.x-0.047*grad.y+0.079*(wash-0.5));
        float pulse = smoothstep(0.17,0.73,0.73*comb+0.57*lace-0.231*wash);
        float white = nearRock*(0.271+0.71*pulse)+top*(0.119+1.21*pulse)*smoothstep(-23.0,-6.0,p.x);
        float eddy = alongNoise(q+vec2(0.311*wash),31.0);
        white *= 0.43+0.83*smoothstep(0.11,0.71,eddy+0.371*nearRock);
        float foam = sat(white)*(1.0-smoothstep(16.0,36.0,d));
        color = mix(color,vec3(0.761,0.791,0.781)*(0.313+0.611*shadow)*(0.31+1.21*lace),foam);
    }
    float shoreMist = smoothstep(23.0,71.0,d);
    vec3 slate = vec3(0.051,0.136,0.164)+vec3(0.071,0.081,0.064)*skyTint(ray);
    return mix(color,slate,shoreMist);
}
// Use the same horizon at the far clip and behind every bank. Water,
// air and distant silhouettes then converge before the coast repeats.
vec3 horizonColor(vec3 eye, vec3 ray) {
    vec3 sky = chalkSky(ray);
    vec3 tint = skyTint(ray);
    float plane = min(650.0,eye.y/max(0.001,-ray.y));
    vec3 sea = mix(vec3(0.051,0.136,0.164)+vec3(0.071,0.081,0.064)*tint,
        vec3(0.067,0.111,0.136)+0.098*tint,0.631*smoothstep(21.0,211.0,plane));
    float haze = 0.37*smoothstep(91.0,271.0,plane);
    return mix(mix(sea,tint,haze),sky,smoothstep(-0.016,0.005,ray.y));
}
vec4 draw(vec2 uv) {
    vec3 ray = gaze(uv);
    vec3 eye = station();
    // The visibility and shading passes share an identical pixel grid.
    ivec2 size = ivec2(textureSize(hitTex,0));
    ivec2 center = clamp(ivec2(uv*vec2(size)),ivec2(0),size-ivec2(1));
    vec4 hit = texelFetch(hitTex,center,0);
    if (hit.w<0.0) { return vec4(0.012,0.019,0.021,1.0); }
    float reach = max(reachOf(eye,ray,hit.x),hit.x*exp(-7.0/6.0));
    if (hit.x>=649.0 || reach>53.11) { return vec4(horizonColor(eye,ray),1.0); }
    vec3 p = eye+ray*hit.x;
    vec3 color = vec3(0.0);
    if (hit.w>0.5) {
        color = chalkLight(p,hit,ray);
        float air = 1.0-exp(-0.0067*max(0.0,reach-8.0));
        color = mix(color,horizonColor(eye,ray),air);
    } else {
        color = channel(p,hit,ray);
        float fog = smoothstep(21.0,211.0,hit.x);
        color = mix(color,vec3(0.067,0.111,0.136)+0.098*skyTint(ray),0.631*fog);
    }
    if (reach>34.0) {
        color = mix(color,horizonColor(eye,ray),smoothstep(34.0,52.91,reach));
    }
    return vec4(max(color,vec3(0.0)),1.0);
}

void main() { fragColor = draw(v_texCoord); }
