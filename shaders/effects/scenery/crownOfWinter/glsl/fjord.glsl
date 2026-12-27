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
uniform float curtain;
uniform float braid;
uniform float power;
uniform float beacon;
uniform float ripples;
uniform float wind;
uniform float snow;
uniform float focus;
uniform highp sampler2D weatherTex;
uniform highp sampler2D cityTex;
out vec4 fragColor;

float phaseAngle() {
    return 6.28318530718*fract(time);
}

float zoom() {
    return mix(1.083,1.346,approach);
}

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

float rigDivide(float d) {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

float rigMotion() {
    float shift = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    float arc = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    arc = max(arc,length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0)));
    return smoothstep(0.0,0.76,max(shift,max(arc,abs(rigFov()-1.0))));
}

vec3 rigEye() {
    vec3 pos = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.8);
    // The authored horizon sits on the water. Leave the surface
    // gradually and retain a little clearance on low tracking moves.
    float under = min(0.0,pos.y);
    pos.y = max(0.0,pos.y)+rigMotion()*(0.31+0.43*exp(under*2.31));
    // Cross the snow banks above their trees. Follow the same
    // travel offset as the near shore and leave the channel clear.
    vec2 bank = pos.xz+vec2((travel-0.5)*1.16,0.0);
    float radius = length(bank);
    float coast = max(abs(bank.x)-1.36-0.204*abs(bank.y-0.84),-bank.y-4.29);
    float canopy = smoothstep(3.25,5.08,radius)*(1.0-smoothstep(11.45,13.5,radius));
    float ground = rigMotion()*(0.46+2.94*canopy)*smoothstep(-1.32,-0.24,coast);
    float lift = max(0.0,ground-pos.y);
    pos.y += lift*lift/(lift+0.032);
    // Rise over the roofs when crossing the island.
    float lateral = min(1.0,resolution.x/(1.14*resolution.y));
    vec2 q = (pos.xz-vec2(0.0,16.0))/(16.0*mix(1.083,1.346,approach));
    q.x += (-0.003+0.233*(travel-0.5))*lateral;
    float outerWall = 1.0-smoothstep(0.94,1.41,max(abs(q.x)/0.352,abs(q.y)/0.182));
    float keep = 1.0-smoothstep(0.0,1.0,length((q-vec2(0.037,0.062))/vec2(0.346,0.267)));
    float rise = max(0.0,outerWall*(0.217+0.337*keep)*16.0*mix(1.083,1.346,approach)-pos.y);
    pos.y += rise*rise/(rise+0.086);
    return pos;
}

vec3 rigRay(vec2 screenPos) {
    return rigDirection(vec3(screenPos * rigFov() + vec2(0.0,0.0),1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Intersect the program ray with each authored layer in its own depth plane.
vec2 rigAtDepth(vec2 screenPos, float distanceZ) {
    if (!rigChanged()) { return screenPos; }
    vec3 eyePos = rigEye();
    vec3 dir = rigRay(screenPos);
    float travelZ = (distanceZ*1.0-eyePos.z)/rigDivide(dir.z);
    if (travelZ<=0.0) { return vec2(8.0); }
    return (eyePos.xy+travelZ*dir.xy)/distanceZ-vec2(0.0,0.0);
}

vec2 rigDistant(vec2 screenPos) {
    if (!rigChanged()) { return screenPos; }
    vec3 dir = normalize(rigRay(screenPos));
    float horizontal = length(dir.xz);
    float azimuth = 0.0;
    if (horizontal>0.00001) { azimuth = atan(dir.x,dir.z); }
    vec2 dome = vec2(azimuth,dir.y/max(0.17,horizontal));
    float facing = dir.z/max(0.00001,horizontal);
    return mix(dome,dir.xy/max(0.081,dir.z),smoothstep(0.19,0.52,facing)*smoothstep(0.13,0.35,horizontal));
}

vec2 projectView(vec2 pixel) {
    float span = max(1.0,1.03*resolution.y/resolution.x);
    return (pixel-vec2(0.5,0.211+0.052*altitude)*resolution)*span/resolution.y;
}

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

vec4 field(vec2 p) {
    vec2 g = fract(p)*512.0;
    ivec2 i = ivec2(floor(g));
    ivec2 j = (i+ivec2(1)) & ivec2(511);
    vec2 f = fract(g);
    return mix(mix(texelFetch(weatherTex,i,0),texelFetch(weatherTex,ivec2(j.x,i.y),0),f.x),
               mix(texelFetch(weatherTex,ivec2(i.x,j.y),0),texelFetch(weatherTex,j,0),f.x),f.y);
}

vec4 mirror(vec2 uv) {
    ivec2 dims = ivec2(textureSize(cityTex,0));
    vec2 q = uv*vec2(dims)-vec2(0.5);
    ivec2 base = ivec2(floor(q));
    vec2 t = fract(q);
    ivec2 hi = dims-ivec2(1);
    ivec2 i = clamp(base,ivec2(0),hi);
    ivec2 j = clamp(base+ivec2(1),ivec2(0),hi);
    return mix(mix(texelFetch(cityTex,i,0),texelFetch(cityTex,ivec2(j.x,i.y),0),t.x),
               mix(texelFetch(cityTex,ivec2(i.x,j.y),0),texelFetch(cityTex,j,0),t.x),t.y);
}

// Project a world direction relative to the camera into cityTex UV and forward depth.
vec3 projectToScreen(vec3 worldDir) {
    vec3 sensor = (viewMatrix[0].xyz*worldDir.x+viewMatrix[1].xyz*worldDir.y-viewMatrix[2].xyz*worldDir.z)*vec3(1.0,1.0,-1.0);
    float span = max(1.0,1.03*resolution.y/resolution.x);
    float yHoriz = 0.211+altitude*0.052;
    vec2 uv = vec2(0.5,yHoriz)+sensor.xy*resolution.y/(resolution*span*rigFov()*max(0.0001,sensor.z));
    return vec3(uv,sensor.z);
}

float polarArc(float edge, float angle) {
    return edge+angle*(1.0+edge*edge/(1.0+6.0*angle));
}

vec4 polarFold(float x0, float s, float ph) {
    float warp = 0.46*braid+0.13;
    float u = (x0+0.068*sin(4.0*x0+ph))*(1.0-0.52*s)-0.13*s;
    float a = 5.8*u+ph+0.9*sin(8.0*u-2.0*ph);
    float x = u+0.076*warp*sin(2.6*(a-ph)+5.0*ph)+0.19*sin(ph);
    float baseY = 0.345+0.157*curtain+0.048*sin(a)+0.024*sin(14.0*u-2.0*ph)+0.019*sin(29.0*u+ph)+0.036*field(vec2(u*0.63,0.09*sin(ph))).r;
    float pleat = sin(28.0*u+2.0*ph+2.1*sin(a+ph));
    baseY += 0.028*warp*pleat+0.007*warp*sin(55.0*u-3.0*ph);
    float origin = baseY+0.58*s;
    float fold = origin+0.083+0.058*sin((a-ph)*1.55+2.0*ph+1.7);
    float ray = field(vec2(x*1.41+0.025*cos(ph),0.08*x+0.013*sin(ph))).r;
    float striation = field(vec2(4.2*x+0.018*sin(2.0*ph),0.44)).r;
    float thread = field(vec2(x*12.2,0.16*cos(2.0*ph))).r;
    float energy = (0.11+3.15*ray*ray)*(0.17+2.23*striation*striation);
    energy *= 0.24+1.42*thread;
    energy *= 0.86+0.29*sin(21.0*x+3.0*ph+2.0*ray);
    float filament = field(vec2(x*5.06+0.036*sin(ph),0.28)).g;
    energy *= 0.48+1.05*filament;
    return vec4(origin,fold,energy*exp(-5.2*s),s);
}

vec2 iceVeil(vec2 p, float ph) {
    vec2 drift = vec2(sin(ph),cos(ph));
    float veil = field(vec2(p.x*0.23,p.y*1.78)+0.04*drift).r;
    float streak = field(vec2(p.x*0.68,p.y*3.4)+0.08*drift).r;
    float frost = smoothstep(0.39,0.83,0.58*veil+0.42*streak);
    float cloud = field(vec2(0.46*p.x,4.8*p.y)+0.22*(vec2(veil,streak)-vec2(0.5))+0.047*drift).r;
    float rayX = p.x*(1.0-0.17*p.y)+0.057*sin(ph)+0.031*p.y;
    vec2 fibre = field(vec2(rayX*3.36+0.018*cos(ph*2.0),0.62+0.016*sin(ph))).rg;
    float ray = smoothstep(0.33,0.87,0.24*fibre.x+0.76*fibre.y);
    return vec2(frost*(0.17+0.98*cloud),ray);
}

// Reconstruct 360-degree aurora curtains and polar haze directly from a reflected ray.
vec3 auroraReflect(vec3 beam, float ph) {
    float horizontal = length(beam.xz);
    if (horizontal<0.00001) { return vec3(0.0); }
    float edge = 0.5*max(1.03,resolution.x/resolution.y);
    vec2 p = vec2(0.0);
    float seam = 0.0;
    float offset = 0.0;
    if (abs(beam.x)<=edge*beam.z) {
        p = beam.xy/beam.z;
    } else {
        float arc = atan(beam.x,beam.z);
        float angle = max(0.0,abs(arc)-atan(edge));
        float extent = polarArc(edge,3.14159265359-atan(edge));
        float x = polarArc(edge,angle);
        float across = (extent-x)/(extent-edge);
        seam = 0.5*(1.0-smoothstep(0.0,0.19,across));
        offset = 2.0*sign(arc)*extent;
        float secant = length(vec2(1.0,edge));
        float u = 1.0-smoothstep(0.0,0.69,angle);
        float v = max(0.0,1.0-angle/0.69);
        float scale = 1.0+(secant-1.0)*u+secant*edge*angle*v*v;
        p = vec2(sign(arc)*x,scale*beam.y/horizontal);
    }
    float ceiling = max(2.0,0.79*max(1.0,1.03*resolution.y/resolution.x));
    if (p.y<-0.012 || p.y>ceiling+0.42) { return vec3(0.0); }
    p.x += 0.08*(travel-0.5);
    vec3 light = vec3(0.0);
    vec4 nearFold = polarFold(p.x,0.006944,ph);
    if (seam>0.0) { nearFold = mix(nearFold,polarFold(p.x-offset,0.006944,ph),seam); }
    for (int i = 0; i<12; i++) {
        float s = (float(i)+0.5)/12.0;
        vec4 fold = polarFold(p.x,s,ph);
        if (seam>0.0) { fold = mix(fold,polarFold(p.x-offset,s,ph),seam); }
        float band = exp(-36.0*max(0.0,p.y-fold.x)-18.0*max(0.0,fold.x-p.y))+0.46*exp(-28.0*abs(p.y-fold.y));
        vec3 tint = mix(vec3(0.014,1.27,0.44),vec3(0.013,0.83,0.94),smoothstep(0.02,0.22,s));
        tint = mix(tint,vec3(0.44,0.134,0.77),smoothstep(0.15,0.45,s));
        light += 1.794*tint*fold.z*band;
    }
    vec2 haze = iceVeil(p,ph);
    if (seam>0.0) { haze = mix(haze,iceVeil(p-vec2(offset,0.0),ph),seam); }
    vec3 air = vec3(0.14,0.178,0.233)*haze.x*(1.0-smoothstep(0.23,0.61,p.y));
    float dy = p.y-nearFold.x;
    float ray = haze.y;
    float hem = exp(-120.0*abs(dy+0.006));
    float fall = smoothstep(-0.028,0.026,dy)*exp(-10.0*max(0.0,dy));
    float density = 0.4+min(1.31,nearFold.z);
    light *= 0.53+1.24*ray;
    light += density*vec3(0.93,0.061,0.48)*hem*(0.22+0.92*ray);
    light += density*mix(vec3(0.09,0.92,0.56),vec3(0.53,0.14,0.87),smoothstep(0.0,0.19,dy))*fall*ray;
    air += (0.026+0.181*power)*light;
    return air*(1.0-smoothstep(ceiling,ceiling+0.42,p.y));
}

float arete(vec2 arm, float skew) {
    vec2 sloped = vec2(arm.x+arm.y*skew,arm.y-0.21*arm.x);
    vec2 ridge = abs(sloped);
    float cliff = max(ridge.x+0.23*ridge.y,0.59*ridge.x+0.71*ridge.y);
    return max(cliff,0.32*ridge.x+1.36*ridge.y);
}

float buttress(vec2 bearing, vec2 axis, vec2 arm, float depth, float skew) {
    float side = bearing.x*axis.y-bearing.y*axis.x;
    vec2 delta = arm+vec2(side*depth,0.0);
    return arete(delta,skew)+max(0.0,0.48-dot(bearing,axis))*3.0;
}

float rangeScale(vec2 bearing) {
    return mix(0.79,bearing.y,smoothstep(0.12,0.65,bearing.y));
}

// Reconstruct offscreen 360-degree sky, moon, aurora, fjord mountains, and citadel glow.
vec3 reflectEnv(vec3 beam, vec3 hitGeo, vec2 citCenter, float ph) {
    float horiz = length(beam.xz);
    float elev = beam.y/max(0.0001,horiz);
    vec3 sky = mix(vec3(0.042,0.098,0.195),vec3(0.012,0.023,0.051),smoothstep(0.0,0.68,elev));
    vec3 air = auroraReflect(beam,ph);
    float starlight = 1.0/(1.0+0.92*(sky.g+air.g));
    // Pole-safe stereographic stars so nadir reflections show the night zenith cleanly.
    float starScale = 1.42/(1.0+max(0.0,beam.y));
    vec2 starPos = (vec2(beam.x,-beam.z)*starScale+vec2(0.08*(travel-0.5),0.0))*126.0;
    vec2 sCell = floor(starPos);
    float sh = hashCell(ivec2(sCell));
    if (sh>0.85) {
        vec2 sDelta = fract(starPos)-vec2(0.105)-0.79*vec2(hashCell(ivec2(sCell+vec2(1.0))),hashCell(ivec2(sCell+vec2(4.0))));
        float sb = 0.75+0.25*sin(sh*412.0+ph*3.0);
        float sBright = smoothstep(0.85,1.0,sh);
        float sd2 = dot(sDelta,sDelta);
        float sDisc = (1.37+0.91*sh)*exp(-38.0*sd2);
        vec3 spectral = mix(vec3(0.52,0.80,1.0),vec3(1.0,0.73,0.44),hashCell(ivec2(sCell+vec2(7.0,14.0))));
        sky += spectral*sb*sBright*sBright*starlight*sDisc*0.72;
    }
    // Moon, halo, and lunar disc on the forward azimuth.
    if (beam.z>0.04) {
        float moonFade = smoothstep(0.04,0.18,beam.z);
        vec2 mp = beam.xy/max(0.04,beam.z);
        float moonX = min(0.544,0.366+0.215*max(0.0,resolution.x/resolution.y-0.72))-0.06*travel;
        vec2 moon = mp-vec2(moonX,0.53+0.021*altitude);
        float mr = length(moon);
        vec3 moonGlow = vec3(0.16,0.36,0.50)*exp(-10.0*mr)+vec3(0.81,0.88,0.76)*exp(-32.0*mr);
        vec2 halo = moon*vec2(1.0,1.03);
        float hFrost = 0.48+field(vec2(halo.x*3.4,halo.y)).r;
        float hArc = length(halo);
        float hDog = exp(-134.0*abs(halo.y));
        moonGlow += (0.036+0.18*hDog)*hFrost*vec3(exp(-143.0*abs(hArc-0.144)),exp(-128.0*abs(hArc-0.15)),exp(-121.0*abs(hArc-0.156)));
        sky += moonGlow*moonFade;
        float moonEdge = (1.0-smoothstep(0.036,0.052,mr))*moonFade;
        sky = mix(sky,vec3(1.72,1.88,2.08),moonEdge);
    }
    sky += air;
    // Analytical 360-degree mountain ring silhouette along the horizon.
    if (elev<0.52 && horiz>0.0001) {
        vec2 rDir = beam.xz/horiz;
        float along0 = dot(hitGeo.xz,rDir);
        float lat0 = hitGeo.x*rDir.y-hitGeo.z*rDir.x;
        float hitZ = -1.0;
        float hitH = 0.0;
        float hitRough = 0.5;
        vec2 hitBear = rDir;
        for (int s = 0; s<6; s++) {
            float z = 0.12+0.16*float(s);
            float radius = 28.0+132.0*z;
            float walk = sqrt(max(0.0,radius*radius-lat0*lat0))-along0;
            if (walk<=0.05) { continue; }
            vec2 bearing = (hitGeo.xz+rDir*walk)/radius;
            float scale = rangeScale(bearing);
            float depth = 0.97+0.68*z-0.065*approach;
            float x = bearing.x*depth/scale+0.323*(travel-0.5);
            float flank = 1.0-smoothstep(0.32,0.65,bearing.y);
            float bendZ = max(0.0,0.65-bearing.y)*(1.19+0.21*z);
            vec2 xy = vec2(x,z+bendZ);
            vec2 bend = field(xy*vec2(0.51,0.71)+vec2(0.3,0.17)).rg-vec2(0.5);
            vec2 eroded = xy+vec2(0.097,0.065)*bend;
            vec2 coarse = field(eroded*vec2(1.27,1.37)+vec2(0.03,0.57)).rg;
            vec2 ridge = eroded-vec2(0.0,bendZ);
            float rear = 0.39+0.39*bend.x+0.16*(coarse.r-0.5)-1.67*abs(ridge.y-0.88);
            float west = 0.612-1.34*arete(ridge-vec2(-0.715,0.638),-0.43);
            float east = 0.511-0.99*arete(ridge-vec2(0.91,0.72),0.71);
            float saddle = 0.369-0.91*arete(ridge-vec2(0.59,0.588),-0.56);
            float nearWest = 0.39-0.82*arete(ridge-vec2(-0.99,0.34),0.48);
            float nearEast = 0.28-0.69*arete(ridge-vec2(0.77,0.25),-0.44);
            float mountain = max(max(max(west,east),saddle),max(nearWest,nearEast));
            if (flank>0.0) {
                vec2 arm = vec2(ridge.x-x+0.323*(travel-0.5),ridge.y);
                float rise = 0.512-1.03*buttress(bearing,vec2(0.943,0.333),arm-vec2(0.0,0.58),depth,0.31);
                rise = max(rise,0.437-0.94*buttress(bearing,vec2(0.964,-0.266),arm-vec2(0.0,0.42),depth,-0.47));
                rise = max(rise,0.694-1.28*buttress(bearing,vec2(0.648,-0.762),arm-vec2(0.0,0.73),depth,0.53));
                rise = max(rise,0.447-0.81*buttress(bearing,vec2(0.145,-0.989),arm-vec2(0.0,0.40),depth,0.14));
                rise = max(rise,0.581-0.99*buttress(bearing,vec2(-0.304,-0.953),arm-vec2(0.0,0.69),depth,-0.56));
                rise = max(rise,0.366-0.87*buttress(bearing,vec2(-0.743,-0.669),arm-vec2(0.0,0.31),depth,-0.37));
                rise = max(rise,0.657-1.16*buttress(bearing,vec2(-0.951,-0.309),arm-vec2(0.0,0.62),depth,0.38));
                rise = max(rise,0.419-0.74*buttress(bearing,vec2(-0.971,0.239),arm-vec2(0.0,0.36),depth,-0.64));
                mountain = mix(mountain,rise,flank);
            }
            float facet = 1.0-abs(2.0*coarse.x-1.0);
            float base = 0.058+0.124*smoothstep(0.27,0.91,abs(x))+0.23*bend.x-0.78*abs(z-0.27);
            float h = max(base,max(rear,mountain))+0.066*(facet-0.75)-(0.047+0.019*altitude)*(1.0-z);
            h = min(h,-0.036+1.24*z);
            float slopeScale = (radius/walk)*(scale/rangeScale(rDir));
            float profY = (h/depth)*slopeScale;
            float rayY = elev/rangeScale(rDir);
            if (profY>rayY) {
                hitZ = z;
                hitH = profY-rayY;
                hitRough = coarse.y;
                hitBear = bearing;
                break;
            }
        }
        if (hitZ>=0.0) {
            float mCover = smoothstep(0.0,0.035,hitH);
            float snowBand = smoothstep(0.06,0.22,elev)*(0.45+0.45*hitRough);
            float moonSide = smoothstep(-0.35,0.85,dot(hitBear,vec2(0.77,0.18)));
            vec3 rockCol = mix(vec3(0.014,0.028,0.052),vec3(0.09,0.13,0.19),moonSide);
            vec3 snowCol = mix(vec3(0.08,0.135,0.22),vec3(0.42,0.56,0.70),moonSide);
            vec3 mCol = mix(rockCol,snowCol,snowBand*0.58);
            float mist = field(vec2(hitBear.x*1.2,elev*3.0)+vec2(0.05*cos(ph),0.06*sin(ph))).r;
            float vapor = exp(-elev*14.0)*(0.24+0.76*mist);
            float haze = min(0.84,0.36*hitZ*hitZ+0.34*vapor);
            mCol = mix(mCol,vec3(0.231,0.316,0.436),haze*0.82);
            // Dark forested lower shore and faint far-shore amber lights.
            float pineBand = 1.0-smoothstep(0.04,0.11,elev);
            mCol = mix(mCol,vec3(0.014,0.030,0.050),pineBand*0.52);
            sky = mix(sky,mCol,mCover);
        }
    }
    // Soft offscreen citadel stone silhouette and warm lantern glow when citadel scrolls offscreen.
    float rHoriz2 = dot(beam.xz,beam.xz);
    if (rHoriz2>0.0001) {
        vec2 toCit = citCenter-hitGeo.xz;
        float sCit = dot(toCit,beam.xz)/rHoriz2;
        if (sCit>0.0) {
            vec3 qCit = hitGeo+beam*sCit;
            float lat = length(qCit.xz-citCenter);
            float spanCit = 5.8*zoom();
            float keepH = (0.36+0.26*exp(-0.22*lat*lat))*16.0*zoom()*(1.0-smoothstep(0.25*spanCit,spanCit,lat));
            if (qCit.y<keepH && lat<spanCit) {
                float cMask = smoothstep(0.0,0.9,keepH-qCit.y)*(1.0-smoothstep(0.75*spanCit,spanCit,lat));
                float winNoise = field(vec2(lat*0.42+qCit.y*0.18,qCit.y*0.35)).r;
                vec3 stoneCol = mix(vec3(0.018,0.032,0.056),vec3(0.065,0.098,0.145),smoothstep(0.0,keepH,qCit.y));
                float litWin = smoothstep(0.48,0.82,winNoise)*smoothstep(0.4,2.2,qCit.y)*(1.0-smoothstep(4.2,7.2,qCit.y));
                stoneCol += vec3(0.92,0.42,0.095)*beacon*(0.14+0.88*litWin)*exp(-0.075*lat*lat);
                sky = mix(sky,stoneCol,cMask*0.86);
            }
        }
    }
    return sky;
}

// Sample cityTex safely with edge feathering, local citadel parallax, and analytical fallback.
vec3 sampleReflected(vec3 eye, vec3 hitGeo, vec3 reflDir, vec2 citCenter, float dCit, float motion, vec3 envCol) {
    float margin = 0.085*motion;
    // Check parallax-accurate reflection of the 3D citadel at (citCenter.x, *, 16).
    float citWeight = 0.0;
    vec3 citCol = envCol;
    float rHoriz2 = dot(reflDir.xz,reflDir.xz);
    float sCit = -1.0;
    float latCit = 999.0;
    float qCitY = 999.0;
    if (rHoriz2>0.0001) {
        sCit = dot(citCenter-hitGeo.xz,reflDir.xz)/rHoriz2;
        if (sCit>0.0) {
            vec3 qCit = hitGeo+reflDir*sCit;
            latCit = length(qCit.xz-citCenter);
            qCitY = qCit.y;
            float maxLat = 9.5*zoom();
            if (latCit<maxLat && qCitY<12.5) {
                vec3 scrCit = projectToScreen(qCit-eye);
                if (scrCit.z>0.02) {
                    float cEdge = smoothstep(0.0,max(0.0001,margin),scrCit.x)*smoothstep(0.0,max(0.0001,margin),1.0-scrCit.x);
                    cEdge *= smoothstep(0.0,max(0.0001,margin),scrCit.y)*smoothstep(0.0,max(0.0001,margin),1.0-scrCit.y);
                    cEdge *= smoothstep(0.02,0.12,scrCit.z);
                    if (cEdge>0.0) {
                        vec4 cHit = mirror(scrCit.xy);
                        float distMatch = (1.0-smoothstep(dCit+5.5,dCit+10.5,cHit.a))*smoothstep(max(0.0,dCit-11.0),max(0.1,dCit-6.5),cHit.a);
                        citWeight = cEdge*distMatch*(1.0-smoothstep(0.78*maxLat,maxLat,latCit));
                        citCol = cHit.rgb;
                    }
                }
            }
        }
    }
    // Distant sky and mountain screen-space reflection with smooth border feather to envCol.
    vec3 skyCol = envCol;
    vec3 scrSky = projectToScreen(reflDir);
    if (scrSky.z>0.02) {
        float sEdge = smoothstep(0.0,max(0.0001,margin),scrSky.x)*smoothstep(0.0,max(0.0001,margin),1.0-scrSky.x);
        sEdge *= smoothstep(0.0,max(0.0001,margin),scrSky.y)*smoothstep(0.0,max(0.0001,margin),1.0-scrSky.y);
        sEdge *= smoothstep(0.02,0.14,scrSky.z);
        if (sEdge>0.0) {
            vec4 sHit = mirror(scrSky.xy);
            // Suppress phantom citadel double-hits when the local reflected ray misses the citadel.
            float isCitTexel = (1.0-smoothstep(dCit+5.5,dCit+9.5,sHit.a))*smoothstep(max(0.0,dCit-11.0),max(0.1,dCit-6.5),sHit.a);
            float allowCit = 1.0-motion*smoothstep(6.5*zoom(),9.0*zoom(),latCit);
            if (sCit<=0.0) { allowCit = 1.0-motion; }
            float validSky = sEdge*(1.0-isCitTexel*(1.0-allowCit));
            skyCol = mix(envCol,sHit.rgb,validSky);
        }
    }
    return mix(skyCol,citCol,citWeight);
}

// Pin the Fresnel reflection to the same eye as the mountain and its lights.
vec4 quietFjord(vec2 pixel) {
    vec2 p = rigDistant(projectView(pixel));
    vec2 uv = pixel/resolution;
    if (p.y>=0.0) { return texelFetch(cityTex,ivec2(pixel),0); }
    float ph = phaseAngle();
    vec2 orbit = vec2(cos(ph),sin(ph));
    float dep = -p.y;
    vec2 world = vec2(p.x,0.89)/(dep+0.045);
    world.x += 1.36*(travel-0.5);
    vec3 n = field(world*vec2(0.084,0.81)+0.086*orbit).rgb;
    float crest = field(world*vec2(0.21,1.82)+0.07*orbit.yx).r;
    float wave = n.r-0.5+0.46*(crest-0.5);
    float rough = (0.013+dep*0.27)*(0.43+ripples);
    float y = 0.211+altitude*0.052;
    vec2 pos = vec2(uv.x,2.0*y-uv.y);
    pos += vec2(0.084*(n.g-0.5),wave)*rough;
    float ridge = y+0.6/resolution.y;
    pos.y = max(ridge,pos.y);
    vec3 reflected = mirror(pos).rgb;
    vec3 glimmer = vec3(0.0);
    for (int i = 1;i<=2;i++) {
        vec2 drift = vec2(0.004,crest)*float(i)*rough;
        glimmer += mirror(pos+drift).rgb;
        glimmer += mirror(vec2(pos.x-drift.x,max(ridge,pos.y-drift.y))).rgb;
    }
    vec3 lake = reflected*0.68+glimmer*0.08;
    lake *= vec3(0.76,0.84,0.94)*(0.66-0.81*min(0.54,dep));
    float mx = p.x-min(0.544,0.366+0.215*max(0.0,resolution.x/resolution.y-0.72))+0.06*travel;
    float spread = 0.017+0.21*dep;
    float pathX = (mx+0.82*spread*(n.g-0.5))/spread;
    float sheen = exp(-1.55*pathX*pathX);
    float scale = min(1.0,dep*5.4);
    float normal = wave+0.37*(crest-0.5)+0.16*(n.g-0.5);
    float glitter = smoothstep(0.111,0.248,normal)*smoothstep(0.40,0.64,crest);
    lake += vec3(0.45,0.86,1.09)*sheen*scale*(0.039+2.14*glitter);
    float spec = smoothstep(0.26,0.38,wave);
    lake += vec3(0.05,0.29,0.36)*spec;

    if (dep > 0.028) {
        vec2 floeWorld = world * vec2(0.24, 0.35);
        vec3 air = field(floeWorld * 2.4).rgb;
        float shoreIce = smoothstep(0.028, 0.18, dep);
        float bankCluster = smoothstep(0.095, 0.56, abs(p.x + 0.21 * (travel - 0.5)) + 0.16 * dep);
        float patchMask = field(floeWorld * 0.72 + 0.05 * (air.rg - vec2(0.5))).r;

        vec2 plateCoord = world * vec2(1.18, 1.85) + 0.34 * (air.rg - vec2(0.5));
        vec2 cell = floor(plateCoord);
        vec2 f = fract(plateCoord);
        float closest = 4.0;
        float second = 4.0;
        float cellId = 0.0;
        for (int j = -1; j <= 1; j++) {
            for (int i = -1; i <= 1; i++) {
                vec2 off = vec2(float(i), float(j));
                vec2 cid = cell + off;
                vec2 seed = vec2(hashCell(ivec2(cid)), hashCell(ivec2(cid + vec2(17.0, 38.0))));
                vec2 v = off + vec2(0.14) + 0.72 * seed - f;
                float d = dot(v, v);
                if (d < closest) {
                    second = closest;
                    closest = d;
                    cellId = hashCell(ivec2(cid + vec2(53.0, 91.0)));
                } else {
                    second = min(second, d);
                }
            }
        }
        float edgeGap = sqrt(second) - sqrt(closest);
        float floePresent = smoothstep(0.43, 0.56, patchMask + 0.57 * bankCluster + 0.26 * cellId - 0.46);
        float plateBody = smoothstep(0.045, 0.125, edgeGap) * floePresent * shoreIce;
        float snowRim = smoothstep(0.032, 0.095, edgeGap) * (1.0 - smoothstep(0.11, 0.22, edgeGap)) * floePresent * shoreIce;
        float fineRime = field(world * vec2(4.2, 6.4) + vec2(cellId * 3.1, 0.4)).r;

        vec3 warmBounce = vec3(0.072, 0.035, 0.012) * beacon * exp(-5.5 * p.x * p.x) * (1.0 - smoothstep(0.03, 0.35, dep));
        vec3 auroraTint = vec3(0.018, 0.033, 0.026) * power;
        vec3 plateCol = mix(vec3(0.14, 0.28, 0.42), vec3(0.38, 0.58, 0.74), 0.38 + 0.44 * fineRime + 0.18 * cellId);
        plateCol += auroraTint * (0.4 + 0.6 * air.g) + warmBounce * (0.55 + 0.45 * fineRime);
        vec3 rimCol = vec3(0.725, 1.0, 1.2) * (0.65 + 0.35 * air.r) + warmBounce * 1.4;
        plateCol = mix(plateCol, rimCol, snowRim * 0.78);

        float brash = smoothstep(0.012, 0.052, edgeGap) * (1.0 - plateBody) * floePresent * shoreIce * smoothstep(0.45, 0.82, air.b);
        lake = mix(lake, vec3(0.18, 0.36, 0.48), brash * 0.42);
        lake = mix(lake, plateCol * (0.48 + 0.3 * fineRime), plateBody * (0.76 + 0.20 * shoreIce));
    }
    return vec4(lake, min(22.0, 1.3 / (dep + 0.015)));
}

vec4 draw(vec2 pixel) {
    if (!rigChanged()) { return quietFjord(pixel); }
    vec2 sensor = projectView(pixel);
    vec3 dir = normalize(rigRay(sensor));
    vec4 city = texelFetch(cityTex,ivec2(pixel),0);
    if (dir.y>=0.0) { return city; }
    vec3 eye = rigEye();
    float motion = rigMotion();
    float tPlane = max(0.0,eye.y)/max(0.00001,-dir.y);
    if (city.a<449.0 && city.a<tPlane) { return city; }

    float ph = phaseAngle();
    vec2 orbit = vec2(cos(ph),sin(ph));
    float sinDep = -dir.y;
    float restDep = -dir.y/max(0.2,dir.z);
    float dep = mix(restDep,sinDep,motion);
    float hSurf = eye.y+0.74*(1.0-motion);
    float horizSoft = 0.045*(1.0-motion)*max(0.0,dir.z);
    float tSurf = min(450.0,hSurf/max(0.0005,sinDep+horizSoft));
    vec2 surfXZ = eye.xz+dir.xz*tSurf;
    vec2 world = surfXZ*vec2(1.0,0.89)/0.74;
    world.x += 1.36*(travel-0.5);

    // Anti-alias wave crests and ice edges using the ray-plane pixel footprint.
    float span = max(1.0,1.03*resolution.y/resolution.x);
    float dAng = rigFov()*span/resolution.y;
    float fp = (tSurf*dAng/max(0.06,sinDep))/0.74;
    float waveFade = mix(1.0,1.0/(1.0+0.35*fp),motion);
    float crestFade = mix(1.0,1.0/(1.0+0.85*fp),motion);
    vec3 n = field(world*vec2(0.084,0.81)+0.086*orbit).rgb;
    float crest = field(world*vec2(0.21,1.82)+0.07*orbit.yx).r;
    vec3 nFilt = mix(vec3(0.5),n,waveFade);
    float crestFilt = mix(0.5,crest,crestFade);
    float wave = nFilt.r-0.5+0.46*(crestFilt-0.5);
    float rough = (0.013+min(0.55,dep)*0.27)*(0.43+ripples);

    // Perturb the 3D water normal so reflections stay free of screen-space shear on roll, wide, or nadir.
    vec2 worldSlope = vec2(nFilt.g-0.5,crestFilt-0.5)*(0.055*(0.43+ripples)*waveFade*motion);
    vec2 radialSlope = dir.xz*(0.52*wave*rough);
    vec2 crossSlope = vec2(-dir.z,dir.x)*(0.084*(nFilt.g-0.5)*rough);
    vec3 waterN = normalize(vec3(worldSlope.x+radialSlope.x+crossSlope.x,1.0,worldSlope.y+radialSlope.y+crossSlope.y));
    vec3 refl3d = reflect(dir,waterN);
    refl3d.y = max(0.002,abs(refl3d.y));
    refl3d = normalize(refl3d);
    vec3 reflDir = refl3d;
    if (motion<1.0) {
        vec2 restSensor = vec2(sensor.x+0.084*(n.g-0.5)*rough*span*(resolution.x/resolution.y),max(0.6*span/resolution.y,-sensor.y+wave*rough*span));
        vec3 reflRest = normalize(rigRay(restSensor));
        reflRest.y = max(0.002,reflRest.y);
        reflDir = normalize(mix(reflRest,refl3d,motion));
    }

    float lateral = min(1.0,resolution.x/(1.14*resolution.y));
    vec2 citCenter = vec2(-(-0.003+0.233*(travel-0.5))*lateral*16.0*zoom(),16.0);
    vec3 hitGeo = eye+dir*min(450.0,tPlane);
    hitGeo.y = 0.0;
    float dCit = length(vec3(citCenter.x,1.5,citCenter.y)-eye);

    vec3 scrCheck = projectToScreen(reflDir);
    float tapPad = 0.11+2.2*rough;
    bool needEnv = scrCheck.z<0.22 || scrCheck.x<tapPad || scrCheck.x>1.0-tapPad || scrCheck.y<tapPad || scrCheck.y>1.0-tapPad;
    if (!needEnv) {
        vec4 cProbe = mirror(scrCheck.xy);
        if (cProbe.a<dCit+10.5 && cProbe.a>max(0.0,dCit-11.0)) { needEnv = true; }
    }
    vec3 envCol = vec3(0.042,0.098,0.195);
    if (needEnv) { envCol = reflectEnv(reflDir,hitGeo,citCenter,ph); }
    vec3 reflected = sampleReflected(eye,hitGeo,reflDir,citCenter,dCit,motion,envCol);
    vec3 glimmer = vec3(0.0);
    float hLen = length(dir.xz);
    vec2 hAxis = vec2(0.0,1.0);
    if (hLen>0.0001) { hAxis = dir.xz/hLen; }
    vec2 sideAxis = vec2(-hAxis.y,hAxis.x);
    for (int i = 1; i<=2; i++) {
        float fi = float(i);
        float dyTap = crestFilt*fi*rough*span;
        float dxTap = 0.004*fi*rough*span*mix(resolution.x/resolution.y,1.0,motion);
        vec3 rPlus = normalize(vec3(reflDir.x+sideAxis.x*dxTap,max(0.002,reflDir.y+dyTap),reflDir.z+sideAxis.y*dxTap));
        vec3 rMinus = normalize(vec3(reflDir.x-sideAxis.x*dxTap,max(0.002,reflDir.y-dyTap),reflDir.z-sideAxis.y*dxTap));
        glimmer += sampleReflected(eye,hitGeo,rPlus,citCenter,dCit,motion,envCol);
        glimmer += sampleReflected(eye,hitGeo,rMinus,citCenter,dCit,motion,envCol);
    }
    vec3 lake = reflected*0.68+glimmer*0.08;
    float reflGain = 0.66-0.81*min(0.54,dep);
    lake *= vec3(0.76,0.84,0.94)*reflGain;
    // Deep cold glacial water absorption visible when looking steeply down into the fjord.
    vec3 deepBody = mix(vec3(0.011,0.028,0.048),vec3(0.022,0.056,0.078),0.5+0.5*wave)+vec3(0.005,0.015,0.014)*power;
    lake += deepBody*motion*smoothstep(0.28,0.85,sinDep);

    // Pole-safe 3D moon glitter path aligned with the forward lunar azimuth.
    float moonX = min(0.544,0.366+0.215*max(0.0,resolution.x/resolution.y-0.72))-0.06*travel;
    vec2 moonHoriz = normalize(vec2(moonX,1.0));
    float fwdMoon = dot(dir.xz,moonHoriz);
    float crossMoon = dir.x*moonHoriz.y-dir.z*moonHoriz.x;
    float mx3d = (crossMoon/max(0.18,fwdMoon))*(1.0+moonX*moonX);
    float mxRest = sensor.x-moonX;
    float mx = mix(mxRest,mx3d,motion);
    float moonGate = mix(1.0,smoothstep(-0.06,0.28,fwdMoon/max(0.0001,hLen))*smoothstep(0.04,0.22,hLen),motion);
    float spread = 0.017+0.21*min(0.85,dep);
    float pathX = (mx+0.82*spread*(nFilt.g-0.5))/spread;
    // At steep angles only wave faces that tilt toward the moon can
    // return a glint. Keep its path out of the vertical view.
    float lunarSlope = (0.53+0.021*altitude)/length(vec2(moonX,1.0));
    float tilt = max(0.0,sinDep-lunarSlope*hLen);
    moonGate *= exp(-tilt*tilt*motion/(0.038+0.077*ripples));
    float sheen = exp(-1.55*pathX*pathX)*moonGate;
    float scale = min(1.0,dep*5.4);
    float normalVal = wave+0.37*(crestFilt-0.5)+0.16*(nFilt.g-0.5);
    float glitter = smoothstep(0.111,0.248,normalVal)*smoothstep(0.40,0.64,crestFilt)*waveFade;
    lake += vec3(0.45,0.86,1.09)*sheen*scale*(0.039+2.14*glitter);
    float spec = smoothstep(0.26,0.38,wave)*waveFade;
    lake += vec3(0.05,0.29,0.36)*spec;

    // World-space Voronoi Arctic ice floes with footprint anti-aliasing.
    float plateFp = fp*1.85*motion;
    float floeVis = 1.0-smoothstep(0.45,1.45,plateFp);
    float shoreIceRest = smoothstep(0.028,0.18,dep);
    float basinR = length(surfXZ);
    float shoreIceWorld = (1.0-smoothstep(14.0,29.0,basinR))*smoothstep(0.012,0.09,sinDep);
    float shoreIce = mix(shoreIceRest,shoreIceWorld,motion)*floeVis;
    if (shoreIce>0.001) {
        vec2 floeWorld = world*vec2(0.24,0.35);
        vec3 air = field(floeWorld*2.4).rgb;
        float bankRest = smoothstep(0.095,0.56,abs(sensor.x+0.21*(travel-0.5))+0.16*dep);
        float channelX = abs(surfXZ.x+0.21*(travel-0.5)*4.0)/max(3.6,abs(surfXZ.y)+1.4);
        float citRing = 1.0-smoothstep(4.5,10.5,length(surfXZ-citCenter));
        float rimBank = smoothstep(14.0,25.0,basinR);
        float bankWorld = clamp(smoothstep(0.10,0.58,channelX)+0.42*rimBank+0.28*citRing,0.0,1.0);
        float bankCluster = mix(bankRest,bankWorld,motion);
        float patchMask = field(floeWorld*0.72+0.05*(air.rg-vec2(0.5))).r;

        vec2 plateCoord = world*vec2(1.18,1.85)+0.34*(air.rg-vec2(0.5));
        vec2 cell = floor(plateCoord);
        vec2 f = fract(plateCoord);
        float closest = 4.0;
        float second = 4.0;
        float cellId = 0.0;
        for (int j = -1; j<=1; j++) {
            for (int i = -1; i<=1; i++) {
                vec2 off = vec2(float(i),float(j));
                vec2 cid = cell+off;
                vec2 seed = vec2(hashCell(ivec2(cid)),hashCell(ivec2(cid+vec2(17.0,38.0))));
                vec2 v = off+vec2(0.14)+0.72*seed-f;
                float d = dot(v,v);
                if (d<closest) {
                    second = closest;
                    closest = d;
                    cellId = hashCell(ivec2(cid+vec2(53.0,91.0)));
                } else {
                    second = min(second,d);
                }
            }
        }
        float edgeGap = sqrt(second)-sqrt(closest);
        float aaEdge = 0.38*plateFp;
        float floePresent = smoothstep(0.43,0.56,patchMask+0.57*bankCluster+0.26*cellId-0.46);
        float plateBody = smoothstep(max(0.001,0.045-0.25*aaEdge),0.125+aaEdge,edgeGap)*floePresent*shoreIce;
        float snowRimFade = 1.0/(1.0+3.2*plateFp);
        float snowRim = smoothstep(0.032,0.095+aaEdge,edgeGap)*(1.0-smoothstep(0.11,0.22+aaEdge,edgeGap))*floePresent*shoreIce*snowRimFade;
        float rimeFade = 1.0/(1.0+2.4*plateFp);
        float fineRime = mix(0.5,field(world*vec2(4.2,6.4)+vec2(cellId*3.1,0.4)).r,rimeFade);

        float warmRest = exp(-5.5*sensor.x*sensor.x)*(1.0-smoothstep(0.03,0.35,dep));
        float citDist = length(surfXZ-citCenter);
        float warmWorld = exp(-0.014*citDist*citDist);
        vec3 warmBounce = vec3(0.072,0.035,0.012)*beacon*mix(warmRest,warmWorld,motion);
        vec3 auroraTint = vec3(0.018,0.033,0.026)*power;
        vec3 plateCol = mix(vec3(0.14,0.28,0.42),vec3(0.38,0.58,0.74),0.38+0.44*fineRime+0.18*cellId);
        plateCol += auroraTint*(0.4+0.6*air.g)+warmBounce*(0.55+0.45*fineRime);
        vec3 rimCol = vec3(0.725,1.0,1.2)*(0.65+0.35*air.r)+warmBounce*1.4;
        plateCol = mix(plateCol,rimCol,snowRim*0.78);

        float brash = smoothstep(0.012,0.052+aaEdge,edgeGap)*(1.0-plateBody)*floePresent*shoreIce*smoothstep(0.45,0.82,air.b);
        lake = mix(lake,vec3(0.18,0.36,0.48),brash*0.42);
        lake = mix(lake,plateCol*(0.48+0.3*fineRime),plateBody*(0.76+0.20*shoreIce));
    }

    // Finite atmospheric distance falloff toward the Arctic fjord horizon mist.
    float trueDist = min(450.0,tPlane);
    float distFog = motion*(1.0-exp(-max(0.0,trueDist-12.0)*0.0085))*0.62;
    vec3 horizMist = vec3(0.088,0.151,0.249)+vec3(0.008,0.026,0.024)*power;
    lake = mix(lake,horizMist,distFog);

    float origDist = min(22.0,1.3/(dep+0.015));
    // The authored shot uses a reflected screen coordinate. Match
    // that first sample while the lens rises from water level.
    float carry = smoothstep(0.0,0.19,motion);
    if (carry<1.0) { lake = mix(quietFjord(pixel).rgb,lake,carry); }
    return vec4(lake,mix(origDist,trueDist,motion));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
