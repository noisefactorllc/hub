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
uniform float aurora;
uniform float biolum;
uniform float snow;
uniform float ripples;
uniform float stars;
uniform sampler2D rangeTex;
uniform sampler2D wallTex;
uniform sampler2D seaTex;
uniform sampler2D patchTex;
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

ivec2 cell(vec2 p) { return ivec2(floor(p*vec2(71.0,83.0)+vec2(4.0,3.0))); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

float axisX(float z) {
    float a = TAU*z/24.0;
    return 0.49*sin(a-0.74)-0.24*cos(2.0*a+0.29);
}
vec3 kayak() {
    float z = PERIOD_Z*fract(travel);
    float t = TAU*fract(time);
    return vec3(0.57*axisX(z)+1.44*(drift-0.5)+0.12*sin(t),1.584+0.61*(altitude-0.5)+0.041*cos(2.0*t),z);
}
// The axes of the original shot, and the program view set upon them.
mat3 shot() {
    vec3 eye = kayak();
    vec3 f = normalize(vec3(-0.84*eye.x,2.19+(altitude-0.5)*0.128,18.56));
    vec3 r = normalize(cross(vec3(0.0,1.0,0.0),f));
    return mat3(r,cross(f,r),f);
}
vec3 station() {
    vec3 eye = kayak();
    if (rigChanged()) {
        mat3 axes = shot();
        eye = rigOrigin(eye,axes[0],vec3(0.0,1.0,0.0),cross(axes[0],vec3(0.0,1.0,0.0)),2.5);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/max(1.0,min(resolution.y,1.24*resolution.x));
    mat3 axes = shot();
    if (!rigChanged()) { return normalize(axes[2]*1.028+axes[0]*film.x+axes[1]*film.y); }
    film *= rigFov();
    return rigDirection(normalize(axes[2]*1.028+axes[0]*film.x+axes[1]*film.y),axes[0],vec3(0.0,1.0,0.0),cross(axes[0],vec3(0.0,1.0,0.0)));
}
// A high eye enters the land at its highest fell, and sees farther than
// one on the water. This is the distance it gains.
float surplus(vec3 eye, vec3 ray) {
    if (!rigChanged()) { return 0.0; }
    float entry = 0.0;
    if (eye.y>25.0) { entry = (eye.y-25.0)/max(0.0001,-ray.y); }
    return entry+1.9*clamp(eye.y-3.5,0.0,21.5);
}

float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(cell(vec2(i.x,y0))),hash21(cell(vec2(i.x+1.0,y0))),u.x),
               mix(hash21(cell(vec2(i.x,y1))),hash21(cell(vec2(i.x+1.0,y1))),u.x),u.y);
}

float mineralAt(vec3 p, float cycles) {
    vec3 v = p*(cycles*64.0/PERIOD_Z);
    float y = floor(v.y);
    float f = fract(v.y);
    vec2 q = vec2(v.x+113.0*y,v.z);
    return mix(mappedNoise(q,cycles*64.0),mappedNoise(q+vec2(113.0,0.0),cycles*64.0),f*f*(3.0-2.0*f));
}

// At portrait and panoramic aspect ratios the film includes the
// survey margins. Extend them continuously when the lens turns.
float surveyBlend() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))
        +length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))+abs(rigFov()-1.0));
}
// The survey spans 110 degrees ahead. From its ends it runs back and
// forth around the horizon, and closes on itself astern.
float bearing(vec3 d) {
    if (!rigChanged()) { return atan(d.x,max(0.001,d.z)); }
    float a = atan(d.x,d.z+0.000001*step(abs(d.z),0.0000005));
    float turn = (abs(a)-0.955)*1.3103;
    if (turn<=0.0) { return a; }
    float fold = 0.955-turn;
    if (turn>1.91) { fold = turn-2.865; }
    return mix(a,(2.0*step(0.0,a)-1.0)*fold,surveyBlend());
}

vec4 mountain(vec3 d) {
    float az = bearing(d);
    float grade = d.y/max(0.01,length(d.xz));
    vec2 q = vec2(az/1.92+0.5,(grade+0.081)/1.001)*vec2(992.0,496.0)-vec2(0.5);
    q = clamp(q,vec2(0.0),vec2(990.999,494.999));
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(rangeTex,i,0),texelFetch(rangeTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(rangeTex,i+ivec2(0,1),0),texelFetch(rangeTex,i+ivec2(1),0),f.x),f.y);
}

// The survey ends 42 degrees up. Dark sky and its stars close the zenith.
vec3 zenith(vec3 d) {
    vec2 p = d.xz/(1.0+max(0.0,d.y))*140.0;
    vec2 s = floor(p);
    float star = hash21(cell(s));
    vec3 sky = vec3(0.003,0.007,0.027);
    if (star>0.857) {
        vec2 r = fract(p)-vec2(0.19)-0.62*vec2(hash21(cell(s+vec2(1.0))),hash21(cell(s+vec2(6.0))));
        sky += vec3(0.39,0.44,0.512)*0.51*exp(-dot(r,r)*71.0)*stars*(0.68+0.32*sin(2.0*TAU*fract(time)+14.1*star));
    }
    return sky;
}
vec3 farColor(vec3 eye, vec3 d) {
    if (!rigChanged()) { return mountain(d).rgb; }
    if (d.y>=0.0) {
        float up = smoothstep(0.69,0.9,d.y/max(0.0001,length(d.xz)))*surveyBlend();
        vec3 sky = vec3(0.0);
        if (up<1.0) { sky = mountain(d).rgb; }
        if (up>0.0) { sky = mix(sky,zenith(d),up); }
        return sky;
    }
    // From above, night mist lies over the land beyond the survey.
    vec3 land = mountain(d).rgb;
    float down = -d.y/max(0.0001,length(d.xz));
    float cover = smoothstep(2.5,9.0,eye.y)*smoothstep(0.0,0.13,down);
    if (cover<=0.0) { return land; }
    float t = TAU*fract(time);
    float dist = (eye.y-1.0)/max(0.004,down);
    vec2 q = eye.xz+normalize(d.xz+vec2(0.0,0.000001))*dist+0.31*vec2(sin(t),cos(t));
    float bank = 0.61*mappedNoise(q*vec2(0.117,0.125),3.0)+0.39*mappedNoise(q*vec2(0.41,0.375)+vec2(17.0,0.0),9.0);
    bank = mix(bank,0.5,smoothstep(45.0,190.0,dist));
    return mix(land,vec3(0.021,0.033,0.058)*(0.49+1.02*bank),cover);
}

vec4 wall(vec2 p) {
    vec2 xy = vec2(clamp(319.5+p.x*16.0,0.0,638.999),clamp(wrapMod(p.y*40.0-0.5,960.0),0.0,959.9999));
    ivec2 i = ivec2(xy);
    ivec2 j = ivec2(i.x,(i.y+1)%960);
    vec2 f = fract(xy);
    return mix(mix(texelFetch(wallTex,i,0),texelFetch(wallTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(wallTex,j,0),texelFetch(wallTex,j+ivec2(1,0),0),f.x),f.y);
}
float bankX(vec2 p) {
    vec2 xy = vec2(clamp(319.5+p.x*16.0,0.0,638.999),clamp(wrapMod(p.y*40.0-0.5,960.0),0.0,959.9999));
    vec2 f = fract(xy);
    vec4 c = texelFetch(patchTex,ivec2(xy),0);
    return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}
vec2 cliffSpace(vec3 p) {
    return vec2((2.0*step(0.0,p.x)-1.0)*max(0.032,p.y),p.z);
}
// Snow fields join the shoulders of both walls above the survey.
float fell(vec2 p) {
    float a = mappedNoise(p*vec2(0.21,0.25),6.0);
    float b = mappedNoise(p*vec2(0.93,1.0),24.0);
    float c = mappedNoise(p*vec2(0.077,2.0/24.0),2.0);
    return 18.4+1.7*a+0.6*b*sq(a)+4.2*smoothstep(24.0,60.0,abs(p.x))*c;
}
// The walls part into a bay ahead of the kayak.
float openAt(vec3 p) {
    float reach = max(0.0,p.z-PERIOD_Z*fract(travel)-12.7);
    return sq(reach)*(0.006+0.036*smoothstep(2.0,9.0,p.y));
}
float gap(vec3 p) {
    vec2 q = cliffSpace(p);
    float openBay = openAt(p);
    float side = sign(q.x)*(bankX(q)-p.x)+openBay;
    if (p.y>18.0 && rigChanged()) { side = max(side,p.y-fell(p.xz)); }
    return side;
}
float trace(vec3 eye, vec3 ray, float limit) {
    float d = 0.0;
    float a = 0.0;
    float reach = 34.5;
    float roof = 19.91;
    if (rigChanged()) {
        reach += surplus(eye,ray);
        roof = 25.01;
        if (eye.y>25.0) {
            if (ray.y>=-0.0001) { return limit; }
            d = (eye.y-25.0)/(-ray.y);
            a = d;
        }
    }
    for (int i = 0; i<340; i++) {
        vec3 p = eye+ray*d;
        if (d>=limit || d>=reach || p.y>roof) { break; }
        float h = gap(p);
        if (h<0.0) {
            for (int k = 0; k<7; k++) {
                float mid = 0.5*(d+a);
                if (gap(eye+ray*mid)<0.0) { d = mid; } else { a = mid; }
            }
            return d;
        }
        a = d;
        float stride = (2.37-abs(p.x))/max(0.045,abs(ray.x));
        float slack = 0.224;
        if (p.y>18.0 && rigChanged()) { slack = 0.47; }
        d += max(max(stride,0.005+0.0012*d),h*slack);
    }
    return limit;
}
vec3 cliffLight(vec3 p, vec3 ray, float depth) {
    vec2 q = cliffSpace(p);
    vec4 survey = wall(q);
    float side = sign(q.x);
    vec2 e = vec2(0.018+0.0011*depth,0.0);
    vec2 section = vec2(side*max(abs(q.x),0.032+e.x),q.y);
    float dx = (bankX(section+e)-bankX(section-e))/(2.0*e.x);
    float dz = (bankX(q+e.yx)-bankX(q-e.yx))/(2.0*e.x);
    // Seen from above, snow has filled the gullies of the shoulders.
    float above = 0.0;
    if (rigChanged()) {
        above = smoothstep(8.6,13.6,p.y)*smoothstep(0.0,0.23,-ray.y);
        dz *= 1.0-0.87*above;
    }
    float reach = max(0.0,p.z-PERIOD_Z*fract(travel)-12.7);
    float u = sat((p.y-2.0)/7.0);
    float slope = reach*reach*0.036*6.0*u*(1.0-u)/7.0;
    float spread = 2.0*reach*(0.006+0.036*u*u*(3.0-2.0*u));
    vec3 n = normalize(vec3(-side,dx+slope,dz*side+spread));
    float crest = 0.0;
    float run = p.y;
    if (p.y>18.0 && rigChanged()) {
        // On the fells the snow follows the ground instead of the wall.
        crest = smoothstep(-0.37,0.0,p.y-fell(p.xz)-side*(bankX(q)-p.x)-openAt(p));
        vec2 h = vec2(0.11+0.004*depth,0.0);
        vec3 top = normalize(vec3(fell(p.xz-h)-fell(p.xz+h),2.0*h.x,fell(p.xz-h.yx)-fell(p.xz+h.yx)));
        n = normalize(mix(n,top,crest));
        run += 0.71*crest*(abs(p.x)-20.0);
    }
    above = max(above,crest);
    float shadow = 0.0;
    vec3 moon = normalize(vec3(0.167,0.61,-0.697));
    for (int j = 0; j<5; j++) {
        float dist = 0.21*exp2(float(j));
        shadow = max(shadow,1.0-smoothstep(-0.099,0.13,gap(p+moon*dist)));
    }
    float ore = mineralAt(p*vec3(0.71,1.68,1.0),1.0);
    float grain = mineralAt(p,6.0);
    float fines = mineralAt(p,11.0);
    float grit = mineralAt(p,23.0);
    grit = mix(grit,0.5,smoothstep(6.3,17.3,depth));
    vec3 micro = normalize(n+vec3(grain-0.5,fines-0.5,ore-0.5)*0.304);
    float stripe = abs(sin(2.11*q.x+0.59*p.x+1.18*sin(p.z*TAU/6.0)+0.31*ore+0.29*grain));
    float crack = smoothstep(0.02,0.19,stripe);
    float mask = smoothstep(0.533,0.886,0.59*micro.y+0.327*grain+0.16*grit+0.21*ore+snow*0.31-0.293+0.17*smoothstep(1.2,8.6,p.y));
    float light = (0.47+0.53*sat(dot(micro,moon)))*(1.0-0.66*shadow);
    float rim = pow(1.0-sat(dot(-ray,micro)),3.0);
    vec3 gneiss = mix(vec3(0.005,0.006,0.008),vec3(0.039,0.031,0.034),survey.y);
    gneiss *= (0.13+1.03*ore+0.67*grain)*sq(0.22+0.71*fines+0.89*grit)*(0.34+0.66*crack);
    vec3 dust = vec3(0.129,0.15,0.178)*(0.469+0.65*grain+0.37*grit);
    vec3 col = mix(gneiss,dust,mask)*(vec3(0.125,0.164,0.233)+vec3(0.676,0.741,0.795)*light);
    col += vec3(0.003,0.009,0.012)*aurora*rim*sat(micro.y);
    float height = smoothstep(0.0,0.86,p.y);
    float gulch = mappedNoise(vec2(run*0.286+0.19*sin(p.z*TAU/3.0),p.z*2.0+0.15*run),48.0);
    float seam = 1.0-smoothstep(0.009,0.121,abs(gulch-0.46));
    col *= (0.57+0.43*height)*(1.0-0.58*seam*(1.0-above));
    // The snow up there takes some green from the sky.
    col += vec3(0.004,0.021,0.012)*aurora*above*mask*(0.31+grain);
    col += vec3(0.015,0.013,0.012)*sat(dot(micro,vec3(0.62,0.58,-0.311)))*smoothstep(0.29,0.78,ore);
    float haze = 0.48*smoothstep(6.0,37.0,depth);
    return mix(col,vec3(0.019,0.029,0.047),haze);
}

// Follow the free-fall trajectory under gravity. The tributary is
// narrower than the main chute, and the two join in a plume at the toe.
vec3 plunge(vec3 eye, vec3 ray, float limit, vec3 bg) {
    float wallD = limit-surplus(eye,ray);
    if (wallD>=34.5 || abs(ray.x)<0.071) { return bg; }
    float side = sign(ray.x);
    float t = TAU*fract(time);
    float a2 = 0.033*sq(ray.y);
    float b2 = abs(ray.x)-(0.061+0.066*eye.y)*ray.y;
    float c2 = 4.82+0.061*eye.y+0.033*sq(eye.y)-side*eye.x;
    float disc = b2*b2-4.0*a2*c2;
    if (b2<0.001 || disc<=0.0 || c2<0.0) { return bg; }
    float depth = 2.0*c2/(b2+sqrt(disc));
    if (depth<=0.0 || depth>=limit) { return bg; }
    vec3 p = eye+ray*depth;
    float dist = p.z-kayak().z;
    if (dist>21.64 || p.y>7.1 || p.y< -0.056) { return bg; }
    float y = max(p.y,0.0);
    float fan = 1.0-smoothstep(0.0,2.13,y);
    float dx = wrapMod(p.z+2.16*side*24.0/TAU+6.0,12.0)-6.0;
    if (abs(dx)>1.49) { return bg; }
    // A plume belongs to a chute in the near wall. Fade the sheet as
    // it separates from its backing, before looking through to the sky.
    float separation = gap(p);
    float backing = 1.0-smoothstep(0.71,1.46,separation);
    float overlap = 1.0-smoothstep(0.86,3.08,limit-depth);
    float cling = backing*mix(overlap,1.0,fan);
    if (cling<=0.0) { return bg; }
    float height = -sqrt(max(0.013,7.28-y));
    float wind = fract(time);
    float plume = mappedNoise(vec2(7.81*dx+1.2*side,height*6.82+8.0*wind),8.0);
    dx += 0.068*sin(1.06*y+1.07*side)+0.039*cos(t+y*1.46)+(0.089+0.199*fan)*(plume-0.5);
    float a = mappedNoise(vec2(24.63*dx,height*4.57+8.0*wind),8.0);
    float b = mappedNoise(vec2(52.44*dx+0.58*a,height*8.84+17.0*wind),17.0);
    float stream = exp(-sq(dx/(0.096+fan*0.274+0.059*plume)));
    float fork = exp(-sq((dx-side*(0.207-0.094*fan+0.049*a))/(0.046+0.093*fan)));
    float foam = (stream+0.72*fork)*(0.11+0.64*a+0.34*b+0.43*plume);
    float mist = exp(-sq(dx*1.51))*(0.24+0.95*fan)*(0.35+0.65*plume);
    float fade = smoothstep(0.0,0.0032,disc)*smoothstep(0.0,0.14,limit-depth);
    fade *= (1.0-smoothstep(12.8,19.41,dist))*(1.0-smoothstep(5.94,6.91,y));
    fade *= (1.0-smoothstep(0.82,1.19,abs(dx)))*(1.0-smoothstep(30.0,34.5,wallD));
    return bg+vec3(0.16,0.22,0.29)*(0.61*foam+0.64*mist)*fade*cling;
}
vec3 swellAt(vec2 p) {
    vec2 q = vec2(clamp(p.x/0.046875+255.5,0.0,510.999),clamp(wrapMod(p.y*32.0-0.5,768.0),0.0,767.9999));
    ivec2 i = ivec2(q);
    ivec2 j = ivec2(i.x,(i.y+1)%768);
    vec2 f = fract(q);
    return mix(mix(texelFetch(seaTex,i,0).xyz,texelFetch(seaTex,i+ivec2(1,0),0).xyz,f.x),
               mix(texelFetch(seaTex,j,0).xyz,texelFetch(seaTex,j+ivec2(1,0),0).xyz,f.x),f.y);
}

float oceanDepth(vec3 eye, vec3 ray) {
    if (ray.y>=-0.007) { return 360.0; }
    float a = max(0.0,eye.y-0.026)/(-ray.y);
    float b = (eye.y+0.026)/(-ray.y);
    if (a>42.0) { return -eye.y/ray.y; }
    for (int i = 0; i<8; i++) {
        float mid = 0.5*(a+b);
        vec3 p = eye+mid*ray;
        if (p.y>swellAt(p.xz).x*(1.0-smoothstep(24.0,42.0,mid))) { a = mid; } else { b = mid; }
    }
    return 0.5*(a+b);
}

vec3 panorama(vec3 eye, vec3 d, float depth) {
    vec3 radiance = farColor(eye,d);
    float near = depth-surplus(eye,d);
    if (near<34.5) {
        vec3 p = eye+d*depth;
        vec3 stone = cliffLight(p,d,depth);
        float veil = smoothstep(30.0,34.5,near);
        if (rigChanged()) { veil = max(veil,smoothstep(70.0,130.0,depth)); }
        radiance = mix(stone,radiance,veil);
    }
    return plunge(eye,d,depth,radiance);
}

vec3 fjord(vec3 p, vec3 ray, float depth, float t) {
    vec3 sea = swellAt(p.xz);
    vec2 q = p.xz+vec2(0.14*sin(t),0.24*cos(t));
    float fine = mappedNoise(q*vec2(4.4,19.0),456.0);
    float glint = mappedNoise(q*vec2(17.4,37.0),888.0);
    float fade = (1.0-smoothstep(7.97,27.0,depth))*(0.36+0.65*ripples);
    float span = depth*rigFov()/(1.028*min(resolution.y,1.24*resolution.x)*max(0.019,-ray.y));
    float resolved = inversesqrt(1.0+sq(2.31*span));
    float gravel = inversesqrt(1.0+sq(24.0*span));
    vec3 n = normalize(vec3(-sea.y*resolved+0.014*(fine-0.5)*fade*gravel,1.0,-sea.z*resolved+0.031*(glint-0.5)*fade*gravel));
    vec3 bounce = reflect(ray,n);
    bounce.y = max(0.001,bounce.y);
    bounce = normalize(bounce);
    vec3 o = p+vec3(0.0,0.011,0.0);
    float d = trace(o,bounce,34.5);
    vec3 reflected = panorama(o,bounce,d);
    float fres = 0.165+0.677*pow(1.0-sat(dot(-ray,n)),3.5);
    vec3 col = mix(vec3(0.0025,0.0046,0.0071),(0.79-0.298*smoothstep(1.62,4.9,abs(p.x)))*reflected,fres);
    float phase = TAU*p.z/PERIOD_Z;
    float x = p.x-axisX(p.z)-1.17*sin(phase*2.0+0.029)-0.21*cos(phase*3.0-0.7);
    float vortex = mappedNoise(vec2(x*1.93+0.18*cos(t),p.z*0.75+0.12*sin(t)),18.0);
    float twist = mappedNoise(vec2(6.05*x+2.43*vortex+0.109*sin(2.0*t),p.z*3.25),78.0);
    float u = x+(vortex-0.5)*0.54+(twist-0.5)*0.208+sea.z*1.19;
    float wisp = mappedNoise(vec2(u*13.71,p.z*5.0+0.22*twist),120.0);
    float path = exp(-sq(u/(0.098+depth*0.0109)));
    float lace = exp(-sq((wisp+0.33*twist-0.552)*6.18));
    float vein = exp(-sq(u*13.97));
    float plankton = smoothstep(0.68,0.91,glint+0.17*twist);
    float spark = pow(sat((fine+glint)*0.64),8.0);
    float pocket = 0.25*exp(-sq(gap(p)*2.33))*(spark+0.16*plankton);
    float energy = (0.055*vein+path*(0.006+0.131*lace+0.244*plankton+0.71*spark*lace)+pocket)*biolum;
    float ease = sq(1.0-abs(2.0*twist-1.0));
    float wispFlow = abs(u)+0.19*smoothstep(0.1,0.86,wisp)-0.21-0.341*ease;
    float branch = exp(-sq(32.0*wispFlow))*(0.076+0.351*plankton+0.044*lace);
    energy += branch*biolum*sq(vortex);
    float shoreZ = wrapMod(p.z+2.16*sign(p.x)*24.0/TAU+6.0,12.0)-6.0;
    float source = length(vec2(abs(p.x)-4.82,shoreZ));
    float spray = exp(-sq(source*1.91))*(spark+0.33*plankton+0.97*fine);
    float wave = sin(43.2*source+1.31*glint-TAU*fract(time)*6.0);
    col += vec3(0.071,0.133,0.191)*spray*(0.69+0.31*wave);
    col += vec3(0.009,0.741,1.013)*energy*exp(-depth*0.037/(1.0+0.03*max(0.0,p.y-ray.y*depth-3.5)));
    return mix(col,vec3(0.009,0.017,0.029),0.36*smoothstep(21.0,59.0,depth));
}
vec4 draw(vec2 uv) {
    float t = TAU*fract(time);
    vec3 eye = station();
    vec3 ray = gaze(uv);
    if (rigChanged()) {
        // One dark tone inside the rock and under the water.
        if (eye.y<swellAt(eye.xz).x) { return vec4(0.0025,0.0046,0.0071,1.0); }
        if (gap(eye)<0.0) { return vec4(0.003,0.004,0.006,1.0); }
    }
    float w = oceanDepth(eye,ray);
    float d = trace(eye,ray,w);
    vec3 col = vec3(0.0);
    // The profile gives horizontal distance to the mountains. Use it
    // for the waterline instead of stretching a single row of rock.
    bool wet = w<=d && w<156.0;
    if (rigChanged()) { wet = w<=d && ray.y<-0.007; }
    if (wet) {
        vec3 toward = ray;
        float range = w*length(ray.xz);
        if (rigChanged()) {
            // The far shore stays where the kayak sees it.
            toward = eye+ray*w-kayak();
            range = length(toward.xz);
        }
        vec4 coast = mountain(toward);
        float shore = smoothstep(-0.69,0.71,range-coast.w);
        col = coast.rgb;
        if (rigChanged()) {
            shore = max(smoothstep(70.0,130.0,w),shore*step(20.0,toward.z));
            col = mix(col,farColor(eye,ray),smoothstep(2.5,9.0,eye.y)*smoothstep(0.0,27.0,max(range-coast.w,w-70.0)));
        }
        if (shore<1.0) { col = mix(fjord(eye+ray*w,ray,w,t),col,shore); }
        col = plunge(eye,ray,w,col);
    }
    else { col = panorama(eye,ray,d); }
    return vec4(col,1.0);
}

void main() { fragColor = draw(v_texCoord); }
