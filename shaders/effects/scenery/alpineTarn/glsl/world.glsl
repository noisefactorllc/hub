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
uniform float alpenglow;
uniform float snow;
uniform float clarity;
uniform float ripples;
uniform float mist;
uniform sampler2D rangeTex;
uniform sampler2D bedTex;
uniform sampler2D groveTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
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

float surveyColumn(float angle) {
    if (abs(angle)<=1.05) { return 321.0+(angle/2.10+0.5)*1152.0; }
    return 897.0+sign(angle)*(576.0+(abs(angle)-1.05)*(320.0/(3.14159265-1.05)));
}

#include "shared/sceneryHash.glsl"

float tarnCenterX(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 0.62*sin(a)-0.28*cos(2.0*a+0.7);
}

vec3 sunVector() {
    return normalize(vec3(-0.76,0.28,-0.58));
}

// Directional radiance is shared between transmission through the air
// and specular lake rays. Angular coordinates keep sampling continuous at
// the vanishing line, including at portrait aspect ratios.
vec3 surveyOffset() {
    if (!rigChanged()) { return vec3(0.0); }
    float t = fract(time)*TAU;
    float scroll = fract(travel)*24.0;
    float driftX = (drift-0.5)*1.15+0.14*sin(t);
    vec3 eye = vec3(tarnCenterX(scroll)+driftX,1.39+(altitude-0.5)*0.62+0.025*cos(t),scroll);
    vec3 lookAt = vec3(tarnCenterX(scroll+12.0)+driftX*0.35,1.38+(altitude-0.5)*0.24,scroll+14.0);
    vec3 fwd = normalize(lookAt-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    return rigOrigin(vec3(0.0),right,up,fwd,5.0);
}

vec2 cirqueUV(vec3 d) {
    float bearing = atan(d.x,d.z);
    float elevation = asin(clamp(d.y,-1.0,1.0));
    elevation += atan(max(0.0,surveyOffset().y)/60.0);
    return vec2(surveyColumn(bearing),(sqrt(max(0.0,0.366025+2.30*(elevation+0.022)))-0.605)/1.15);
}

vec3 distantLight(vec3 d) {
    if (d.y>0.9999) { return vec3(0.017,0.050,0.159); }
    vec2 pos = clamp(cirqueUV(d)*vec2(1.0,344.0)-vec2(0.5),vec2(0.0),vec2(1792.999,342.999));
    ivec2 i = ivec2(pos);
    vec2 f = fract(pos);
    vec3 rangeLight = mix(mix(texelFetch(rangeTex,i,0).rgb,texelFetch(rangeTex,i+ivec2(1,0),0).rgb,f.x),
               mix(texelFetch(rangeTex,i+ivec2(0,1),0).rgb,texelFetch(rangeTex,i+ivec2(1,1),0).rgb,f.x),f.y);
    float top = 0.985;
    if (rigChanged()) { top = sin(1.155-atan(max(0.0,surveyOffset().y)/60.0)); }
    float blendStart = 0.80;
    if (rigChanged()) { blendStart = top-0.115; }
    return mix(rangeLight,vec3(0.017,0.050,0.159),smoothstep(blendStart,top,d.y));
}

vec2 outcrop(vec2 p) {
    // Bend the survey back into the rocky shelf beyond the last firs.
    // Phase the turns along the lake so the two banks do not mirror.
    float span = abs(p.x)-14.28;
    if (!rigChanged() || span<=0.0) { return p; }
    float ramp = smoothstep(0.0,6.0,span);
    float drift = ramp*(0.61*sin(p.y*0.2617994)+0.22*sin(span*0.31+p.y*0.7853982));
    float x = 14.28-2.39*(1.0-cos(span/2.39+drift));
    float z = p.y+ramp*(0.37*p.x+2.48*sin(0.29*p.x+0.5235988*p.y));
    return vec2(sign(p.x)*x,z);
}

vec4 bedSurvey(vec2 xz) {
    vec2 bank = outcrop(xz);
    float u = clamp((bank.x+14.4)/0.045-0.5,0.0,638.999);
    float v = clamp(wrapMod(bank.y/0.0375-0.5,640.0),0.0,639.99994);
    int ix = int(u);
    int iy = int(v);
    int jy = (iy+1)%640;
    return mix(mix(texelFetch(bedTex,ivec2(ix,iy),0),texelFetch(bedTex,ivec2(ix+1,iy),0),fract(u)),
               mix(texelFetch(bedTex,ivec2(ix,jy),0),texelFetch(bedTex,ivec2(ix+1,jy),0),fract(u)),fract(v));
}

float traceBank(vec3 eye, vec3 dir, float limit, float shortest) {
    float t = 0.008;
    float prev = 0.0;
    // Skip the empty space above the highest bank.
    if (rigChanged() && eye.y>5.4 && dir.y<0.0) {
        t = max(t,(eye.y-5.4)/(-dir.y));
        prev = t;
    }
    float startT = t-0.008;
    for (int i = 0; i < 68; i++) {
        if (t>=limit) { break; }
        vec3 p = eye+t*dir;
        if ((abs(p.x)>14.28 && (!rigChanged() || dir.y>=0.0)) || (p.y>5.4 && dir.y>=0.0)) { break; }
        vec2 uvBank = outcrop(p.xz);
        vec2 texel = vec2(clamp((uvBank.x+14.4)/0.045,0.0,639.0),clamp(wrapMod(uvBank.y/0.0375,640.0),0.0,639.99994));
        float h = texelFetch(bedTex,ivec2(texel),0).x;
        if (p.y-h < 0.18) { h = bedSurvey(p.xz).x; }
        float gap = p.y-h;
        if (gap<0.0) {
            float a = prev;
            float b = t;
            for (int j = 0; j < 6; j++) {
                float m = 0.5*(a+b);
                vec3 testPoint = eye+dir*m;
                if (testPoint.y<bedSurvey(testPoint.xz).x) { b = m; } else { a = m; }
            }
            return b;
        }
        prev = t;
        float axis = abs(p.x);
        if (axis<2.30) { axis = abs(p.x-tarnCenterX(p.z)); }
        float skip = max(0.0,1.38-axis)/max(0.055,abs(dir.x)+0.35*abs(dir.z));
        if (dir.y<0.0) { skip = min(skip,p.y/(-dir.y)); }
        t += max(skip,max(shortest+0.009*(t-startT),0.45*gap));
    }
    return limit;
}

// Wind-bent flower spikes rooted in the same relief as the granite.
// Clip each projected stem against the first rock on the view ray.
vec3 lupines(vec3 p, vec3 dir, float depth, vec3 base) {
    if (p.y<0.025 || p.y>1.55 || depth>12.5) { return base; }
    float dotXZ = dot(dir.xz,dir.xz);
    float spread = smoothstep(0.36,0.71,nm_scenery_mapped_noise(p.xz*vec2(0.92,0.875),21.0));
    if (spread<0.03) { return base; }
    vec2 grid = floor(p.xz*6.0);
    float aa = 0.002+0.00082*depth;
    vec3 col = base;
    float front = 0.05;
    for (int j = 0; j < 12; j++) {
        vec2 cell = grid+vec2(float(j%3)-1.0,1.0-float(j/3));
        vec2 id = vec2(cell.x,wrapMod(cell.y,144.0));
        float h = nm_scenery_hash(ivec2(roundEven((id+vec2(7.3,91.45))*100.0)));
        float k = nm_scenery_hash(ivec2(roundEven((id+vec2(17.14,26.63))*100.0)));
        if (k<0.28) { continue; }
        vec2 center = (cell+vec2(0.04)+vec2(h,k)*0.92)/6.0;
        float d = dot(center-p.xz,dir.xz)/max(dotXZ,0.01);
        if (d>front) { continue; }
        vec2 off = p.xz+dir.xz*d-center;
        if (dot(off,off)>0.0031) { continue; }
        vec4 soil = bedSurvey(center);
        if (soil.x<0.05 || soil.z<0.41) { continue; }
        float height = (0.058+0.19*h)*(0.65+0.47*k);
        float u = (p.y+dir.y*d-soil.x)/height;
        if (u<0.0 || u>=1.0) { continue; }
        float bend = (0.014*sin(2.0*fract(time)*TAU+center.x*0.84+center.y*TAU*0.25)+0.016*(h-0.5))*u*u;
        float r = length(off-vec2(bend,0.0));
        float petal = smoothstep(0.49,0.64,u)*(1.0-smoothstep(0.76,1.0,u));
        float lobe = 0.66+0.34*cos(73.0*u+13.0*k);
        float width = 0.002+0.020*petal*lobe;
        float cover = (1.0-smoothstep(width-aa,width+aa,r))*spread*(1.0-smoothstep(7.5,12.5,depth));
        vec3 bloomCol = mix(vec3(0.052,0.025,0.094),vec3(0.145,0.063,0.249),h*lobe);
        vec3 stem = mix(vec3(0.035,0.068,0.010),bloomCol,smoothstep(0.48,0.60,u));
        col = mix(col,stem,cover);
        if (cover>0.62) { front = d; }
    }
    return col;
}

vec3 rockLight(vec3 p, vec3 dir, float dist) {
    vec4 layer = bedSurvey(p.xz);
    float epsilon = min(0.136,0.016+0.0021*dist);
    vec2 edge = vec2(epsilon,0.0);
    vec3 n = normalize(vec3(bedSurvey(p.xz-edge).x-bedSurvey(p.xz+edge).x,2.0*epsilon,
                           bedSurvey(p.xz-edge.yx).x-bedSurvey(p.xz+edge.yx).x));
    vec2 q = vec2(2.8*p.x+0.92*p.y,p.z*3.0);
    float salt = nm_scenery_mapped_noise(q*10.0,720.0);
    float mica = nm_scenery_mapped_noise(q*26.0,1872.0);
    float grain = nm_scenery_mapped_noise(q*4.0,288.0);
    float fissure = nm_scenery_mapped_noise(q*vec2(2.6,0.5)+vec2(0.28*grain,0.0),36.0);
    float dust = nm_scenery_mapped_noise(vec2(137.0*p.x+95.0*p.y,121.0*p.z),2904.0);
    float quartz = nm_scenery_mapped_noise(vec2(29.0*p.x+11.0*p.y,53.0*p.z),1272.0);
    // Fade unresolved grit into the mean albedo as the viewing footprint grows.
    float footprint = dist/(max(1.0,min(resolution.x,resolution.y))*max(0.22,abs(dot(dir,n))));
    dust = mix(dust,0.5,smoothstep(0.002,0.009,footprint));
    mica = mix(mica,0.5,smoothstep(0.004,0.014,footprint));
    quartz = mix(quartz,0.5,smoothstep(0.006,0.022,footprint));
    salt = mix(salt,0.5,smoothstep(0.012,0.034,footprint));
    float joint = abs(2.0*nm_scenery_mapped_noise(vec2(9.8*p.x-3.5*p.y,7.25*p.z+0.36*grain),174.0)-1.0);
    float mineral = (0.48+0.70*grain+0.56*salt)*(0.39+0.74*mica+0.43*dust);
    float tone = (0.35+layer.y*0.42+0.36*quartz)*min(1.58,mineral);
    float crack = mix(0.28,1.0,smoothstep(0.015,0.12,joint));
    tone *= crack;
    float inclusion = smoothstep(0.72,0.93,0.85*mica+0.15*grain);
    float band = 1.0-smoothstep(0.01,0.10,abs(fissure-0.62));
    float moisture = 1.0-smoothstep(0.0,0.088+0.039*grain,p.y);
    float moss = smoothstep(0.49,0.74,layer.z+0.21*grain-0.23*layer.w+0.12*n.y-0.21)*(1.0-moisture);
    vec3 stone = mix(vec3(0.062,0.084,0.125),vec3(0.265,0.251,0.229),smoothstep(0.4,0.95,layer.y));
    stone *= tone*(0.68+0.45*grain+0.70*inclusion+0.18*band);
    stone = mix(stone,vec3(0.063,0.093,0.032)*(0.12+0.64*grain+0.62*dust)*mineral,moss);
    vec3 lightDir = sunVector();
    float ao = smoothstep(0.0,0.09,layer.w)*0.68+0.32;
    float concavity = 0.25*(bedSurvey(p.xz+vec2(0.085,0.0)).x+bedSurvey(p.xz-vec2(0.085,0.0)).x+
                            bedSurvey(p.xz+vec2(0.0,0.085)).x+bedSurvey(p.xz-vec2(0.0,0.085)).x)-p.y;
    ao *= 0.46+0.54*(1.0-smoothstep(-0.034,0.024,concavity));
    float over = bedSurvey(p.xz+lightDir.xz*0.39).x-p.y-0.39*lightDir.y;
    ao *= 0.44+0.56*(1.0-smoothstep(-0.13,0.15,over));
    vec3 micro = normalize(n+vec3(salt-0.5,grain-0.5,mica-0.5)*(0.48-0.22*moisture));
    float lambert = sat(dot(micro,lightDir));
    vec3 fill = vec3(0.20,0.285,0.41)*(0.33+0.67*sat(micro.y));
    vec3 col = stone*(fill+vec3(0.26,0.19,0.125)*lambert)*(0.52+0.48*ao);
    float rim = 0.02+0.53*pow(1.0-sat(dot(micro,-dir)),4.0);
    vec3 sky = vec3(0.078,0.129,0.21)*smoothstep(-0.1,0.58,reflect(dir,micro).y);
    if (p.y>0.0) { col = mix(col*(1.0-0.43*moisture),sky,moisture*rim); }
    else {
        vec2 gritUV = p.xz*vec2(18.0,16.0);
        float noisy = nm_scenery_mapped_noise(gritUV*0.5,192.0);
        float size = smoothstep(0.60,0.94,noisy+0.18*grain);
        float ridge = smoothstep(0.02,0.062,layer.w);
        float bright = 0.13+0.84*layer.y+0.60*salt;
        vec3 chips = mix(vec3(0.019,0.023,0.026),vec3(0.11,0.103,0.094),size)*bright;
        col = mix(chips,col*(0.67+1.68*ao),0.32+0.68*ridge);
        col *= vec3(1.12,1.04,0.89)*(0.36+0.85*ao);
    }
    if (p.y>0.0) { col = lupines(p,dir,dist,col); }
    return col;
}

// Integrate the closest half of each 3D crown, ordered front to back.
// The cylinder is clipped to the same terrain hit as the main view.
vec3 bankFirs(vec3 eye, vec3 dir, float depth, float path, vec3 back) {
    float speed = abs(dir.x);
    if (speed<0.12 || path>17.0 || (dir.y>0.0 && eye.y>6.75)) { return back; }
    float bound = min(19.0-path,depth);
    float cur = max(0.0,(4.1-abs(eye.x))/speed);
    if (path<0.0 && eye.y>6.75) { cur = max(cur,(eye.y-6.75)/max(0.0001,-dir.y)); }
    if (cur>=bound) { return back; }
    vec2 cell = floor((eye.xz+dir.xz*cur)/1.50);
    vec2 stepDir = 2.0*step(vec2(0.0),dir.xz)-vec2(1.0);
    vec2 stride = vec2(1.5)/max(vec2(0.0001),abs(dir.xz));
    vec2 edge = (cell+max(vec2(0.0),stepDir))*1.5;
    vec2 nextEdge = (edge-eye.xz)/(stepDir*max(abs(dir.xz),vec2(0.0001)));
    float invD = 1.0/max(0.0001,dot(dir.xz,dir.xz));
    float trans = 1.0;
    vec3 result = vec3(0.0);
    for (int j = 0; j < 20; j++) {
        if (cur>=bound || trans<0.025 || cell.x < -9.0 || cell.x >= 9.0) { break; }
        vec4 tree = texelFetch(groveTex,ivec2(int(cell.x)+9,int(wrapMod(cell.y,16.0))),0);
        if (tree.w>0.0 && eye.y+dir.y*cur<tree.y+tree.w+1.65*abs(dir.y)) {
            vec2 center = tree.xz+vec2(0.0,24.0*floor(cell.y/16.0));
            vec2 delta = center-eye.xz;
            float mid = dot(delta,dir.xz)*invD;
            vec2 perp = mid*dir.xz-delta;
            vec2 shift = abs(center-1.5*(cell+vec2(0.5)));
            float rad = min(0.74-max(shift.x,shift.y),tree.w*0.205);
            float h2 = rad*rad-dot(perp,perp);
            if (h2>0.0) {
                float chord = sqrt(h2*invD);
                float k = fract(tree.w*14.167);
                float fade = 1.0-smoothstep(12.0,19.0,path+mid);
                for (int i = 0; i < 4; i++) {
                    float travelD = mid+chord*(float(i)-1.55)*0.50;
                    float y = eye.y+travelD*dir.y-tree.y;
                    if (travelD>=bound || y<0.0 || y>=tree.w) { continue; }
                    float height = y/tree.w;
                    vec2 q = dir.xz*travelD-delta;
                    float r = length(q);
                    float branch = y*4.65+1.87*r+2.4*k;
                    float rot = atan(q.y,q.x+0.00001);
                    float lobe = 0.81+0.18*sin(7.0*rot+2.40*floor(branch));
                    float turf = nm_scenery_noise(vec2(q.x*8.2+q.y*5.3,y*16.0+3.0*k));
                    float crown = lobe*rad*pow(1.0-height,0.73)*(1.0-0.38*fract(branch))+(turf-0.50)*0.14;
                    float width = max(0.027*(1.0-height),crown*smoothstep(0.0,0.16,height));
                    float alpha = (1.0-smoothstep(width-0.058,width+0.043,r))*fade;
                    vec3 pine = mix(vec3(0.0017,0.004,0.006),vec3(0.026,0.052,0.033),sat(0.12+0.32*turf+0.25*k+0.36*height));
                    float key = sat(dot(q,sunVector().xz)/max(0.01,r));
                    pine *= 0.32+0.44*turf+0.78*key*height;
                    result += pine*alpha*trans;
                    trans *= 1.0-alpha;
                }
            }
        }
        if (nextEdge.x<nextEdge.y) {
            cur = nextEdge.x;
            nextEdge.x += stride.x;
            cell.x += stepDir.x;
        } else {
            cur = nextEdge.y;
            nextEdge.y += stride.y;
            cell.y += stepDir.y;
        }
    }
    return result+back*trans;
}

// Intersect a periodic capillary wave field before tracing the reflected bank
// and the refracted gravel. Derivatives come from the same displaced surface.
vec3 rippleField(vec2 p, float t) {
    float t1 = dot(vec2(1.43,TAU*0.5),p)-t;
    float t2 = dot(vec2(-5.81,TAU*1.25),p)+t*2.0;
    float t3 = dot(vec2(14.6,TAU*2.125),p)+t*3.0;
    float t4 = dot(vec2(-9.2,TAU*3.625),p)-t*4.0;
    vec4 phase = vec4(t1,t2,t3,t4);
    vec4 a = vec4(0.0035,0.00081,0.00034,0.00029)*(0.050+0.53*ripples);
    vec4 grad = a*cos(phase);
    return vec3(dot(a,sin(phase)),dot(grad,vec4(1.43,-5.81,14.6,-9.2)),dot(grad,TAU*vec4(0.5,1.25,2.125,3.625)));
}

// The lake from the ray it mirrors and the gravel under it. Both carry in
// alpha how far their ray went.
vec3 waterLight(vec3 p, vec3 dir, float d, float t, vec3 n, vec4 shore, vec4 gravel) {
    vec3 reflected = reflect(dir,n);
    vec3 env = distantLight(reflected);
    if (shore.a<17.0-d) { env = mix(shore.rgb,env,smoothstep(8.0,17.0,d+shore.a)); }
    env = bankFirs(p+0.006*n,reflected,shore.a,d,env);
    vec3 deep = vec3(0.005,0.031,0.032);
    vec3 body = deep;
    float clarityAmt = 0.63+sat(clarity);
    if (d<12.8) {
        vec3 q = p+gravel.a*refract(dir,n,0.75019);
        float convergence = nm_scenery_mapped_noise(vec2(3.1*q.x+0.12*cos(t),3.0*q.z+0.08*sin(t)),72.0);
        float focus = sq(1.0-smoothstep(0.014,0.128,abs(convergence-0.54)));
        vec3 absorb = exp(-vec3(1.14,0.58,0.67)*gravel.a/clarityAmt);
        body = mix(deep,gravel.rgb*(0.79+0.24*focus),absorb);
    }
    float nv = sat(dot(-dir,n));
    float fresnel = 0.0204+0.9796*pow(1.0-nv,5.0);
    float mirror = smoothstep(3.0,6.7,d);
    vec3 reflectedLight = env*vec3(0.57,0.68,0.66);
    return mix(body,reflectedLight,mix(0.38*fresnel,max(fresnel,0.83),mirror));
}

vec4 draw(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    float t = fract(time)*TAU;
    float scroll = fract(travel)*PERIOD_Z;
    float driftX = (drift-0.5)*1.15+0.14*sin(t);
    vec3 eye = vec3(tarnCenterX(scroll)+driftX,1.39+(altitude-0.5)*0.62+0.025*cos(t),scroll);
    vec3 lookAt = vec3(tarnCenterX(scroll+12.0)+driftX*0.35,1.38+(altitude-0.5)*0.24,scroll+14.0);
    vec3 fwd = normalize(lookAt-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    vec3 dir = normalize(fwd*0.94+right*film.x+up*film.y);
    float railY = eye.y;
    bool under = false;
    float upward = 0.0;
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,5.0);
        dir = normalize(rigDirection(fwd*0.94+rigFov()*(right*film.x+up*film.y),right,up,fwd));
        under = eye.y<rippleField(eye.xz,t).x;
        if (under) {
            // Under the surface the interface is visible only within
            // the refraction cone. Outside it the gravel reflects back.
            upward = min(80.0,-min(eye.y,-0.0001)/max(0.0001,dir.y));
            if (dir.y>0.0001) {
                upward = max(0.0,(rippleField(eye.xz+dir.xz*upward,t).x-eye.y)/dir.y);
            }
        } else if (eye.y<bedSurvey(eye.xz).x) { return vec4(0.005,0.010,0.016,1.0); }
    }
    // Measure fading from the rail altitude on descent. The rock,
    // water and needles must all cross the same visibility interval.
    float extra = 0.0;
    if (rigChanged() && dir.y<0.0) { extra = max(0.0,eye.y-railY)/max(0.05,-dir.y); }
    float plane = max(0.0,eye.y)/max(-dir.y,0.001);
    if (plane<32.0 && dir.y< -0.0001) {
        vec3 q = eye+dir*plane;
        plane = max(0.0,(eye.y-rippleField(q.xz,t).x)/(-dir.y));
    }
    float limit = min(plane,17.0+extra);
    float shortest = 0.032;
    float before = -extra;
    if (under) {
        limit = min(upward,17.0);
        shortest = 0.018;
        before = 0.0;
    }
    // The view, then what the lake mirrors and the gravel under it: each one a
    // walk over the banks and a look at the rock, by one call. Under water the
    // second ray is the one that the surface throws back. Direct3D would write
    // out a loop whose length it knows.
    vec3 start = eye;
    vec3 way = dir;
    vec3 p = eye;
    vec3 n = vec3(0.0,1.0,0.0);
    float away = 0.0;
    float solid = 0.0;
    bool land = false;
    bool twice = false;
    vec3 rock = vec3(0.0);
    vec4 shore = vec4(0.0);
    vec4 gravel = vec4(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<3; i++) {
        float hit = traceBank(start,way,limit,shortest);
        bool met = hit<limit;
        vec4 seen = vec4(0.0,0.0,0.0,hit);
        if (met || i==2 || (i==1 && under)) { seen = vec4(rockLight(start+way*hit,way,max(0.0,before+hit)),hit); }
        if (i==0) {
            solid = hit;
            land = met;
            rock = seen.rgb;
            before = hit;
            if (under) {
                twice = !met && dir.y>0.0 && upward<17.0;
                if (!twice) { break; }
                p = eye+dir*upward;
                vec3 wave = rippleField(p.xz,t);
                n = normalize(vec3(wave.y,-1.0,wave.z));
                start = p;
                way = reflect(dir,n);
                limit = 3.0;
                shortest = 0.015;
            } else {
                twice = dir.y<0.0 && (!land || solid>8.0+extra);
                if (!twice) { break; }
                float d = min(plane,128.0+extra);
                p = eye+d*dir;
                away = max(0.0,d-extra);
                vec3 ripple = rippleField(p.xz,t);
                float attenuation = 1.0-0.86*smoothstep(2.0,10.0,away);
                n = normalize(vec3(-ripple.y*attenuation,1.0,-ripple.z*attenuation));
                start = p+0.006*n;
                way = reflect(dir,n);
                limit = max(0.0,17.0-away);
                shortest = 0.044;
                before = away;
            }
        } else if (i==1) {
            shore = seen;
            if (under || away>=12.8) { break; }
            start = p;
            way = refract(dir,n,0.75019);
            limit = 1.45;
            shortest = 0.015;
        } else { gravel = seen; }
    }
    if (under) {
        vec3 light = rock;
        if (twice) {
            light = 0.47*shore.rgb;
            vec3 skyRay = refract(dir,n,1.333);
            if (dot(skyRay,skyRay)>0.5) {
                light = mix(light,distantLight(skyRay),0.98*(1.0-pow(1.0-clamp(skyRay.y,0.0,1.0),5.0)));
            }
        }
        vec3 filterLight = exp(-vec3(0.76,0.27,0.17)*solid);
        return vec4(mix(vec3(0.004,0.037,0.046),light,filterLight),1.0);
    }
    vec3 col = vec3(0.0);
    if (!land || solid>8.0+extra) {
        if (dir.y<0.0) {
            float d = min(plane,128.0+extra);
            col = waterLight(p,dir,away,t,n,shore,gravel);
            if (d>20.0+extra) {
                float haze = smoothstep(20.0,120.0,d-extra)*mist;
                col = mix(col,distantLight(vec3(dir.x,0.0001,dir.z)),0.54*haze);
            }
        } else { col = distantLight(dir); }
    }
    if (land) { col = mix(rock,col,smoothstep(8.0,17.0,solid-extra)); }
    col = bankFirs(eye,dir,solid,-extra,col);
    if (extra>0.0) {
        // Project the cirque down to its foot. Let the lake and the
        // descending forest meet it through the same aerial perspective.
        float lift = max(0.0,eye.y-railY);
        float depression = atan(lift/60.0);
        float angle = asin(clamp(-dir.y,0.0,1.0));
        float band = smoothstep(0.0,3.0,lift);
        float reach = min(plane,solid)*length(dir.xz);
        float veil = smoothstep(15.0,86.0,reach)*band;
        vec3 air = mix(vec3(0.46,0.58,0.68),vec3(0.26,0.36,0.42),smoothstep(0.08,0.76,angle));
        col = mix(col,air,0.58*veil);
        if (angle<depression+0.021) {
            float edge = smoothstep(0.38*depression,depression+0.021,angle);
            col = mix(col,distantLight(dir),band*(1.0-edge));
        }
    }
    return vec4(max(col,vec3(0.0)),1.0);
}

void main() { fragColor = draw(v_texCoord); }
