#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float foliage;
uniform float daylight;
uniform float steam;
uniform float ripple;
uniform float focus;
uniform float motes;
uniform sampler2D gardenTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }

float bell(float a) { return exp(-a*a); }

vec3 sunDir() { return normalize(vec3(-0.047+0.143*(daylight-0.5),0.547,1.0)); }
vec4 bark(vec2 q) {
    vec2 pos = fract(q/3.0)*512.0-vec2(0.5);
    ivec2 i = (ivec2(floor(pos))+ivec2(512))%ivec2(512);
    ivec2 j = (i+ivec2(1))%ivec2(512);
    vec4 a = mix(texelFetch(gardenTex,i,0),texelFetch(gardenTex,ivec2(j.x,i.y),0),fract(pos.x));
    vec4 b = mix(texelFetch(gardenTex,ivec2(i.x,j.y),0),texelFetch(gardenTex,j,0),fract(pos.x));
    return mix(a,b,fract(pos.y));
}
float grid(float x, float w, float aa) {
    return 1.0-smoothstep(max(0.0,w-aa),w+aa,abs(fract(x+0.5)-0.5));
}
float smoothBand(float d, float w, float aa) {
    return 1.0-smoothstep(w-aa,w+aa,abs(d));
}
float exitRoof(vec3 eye,vec3 ray) {
    vec2 o = eye.xy-vec2(0.0,3.551);
    float a = max(0.000001,dot(ray.xy,ray.xy));
    float b = dot(ray.xy,o);
    float disc = b*b-a*(dot(o,o)-3.281*3.281);
    if (disc<0.0) { return 10000.0; }
    float t = (sqrt(disc)-b)/a;
    if (t<=0.0 || eye.y+t*ray.y<3.551) { return 10000.0; }
    return t;
}
// Each iron hoop spans a bay. Copper purlins separate the panes.
// Direct and reflected views and the sun projection use the same cells.
// Integrate a narrow line across a pixel with a smooth filter.
// Subpixel strands lose opacity in proportion to their projected area.
float filament(float x,float radius,float width) {
    float d = abs(fract(x+0.5)-0.5);
    float halfSpan = clamp(width,0.0001,0.49);
    float front = smoothstep(-halfSpan,halfSpan,d+radius);
    float back = smoothstep(-halfSpan,halfSpan,d-radius);
    return front-back;
}

vec4 panes(vec3 p,vec2 extent) {
    float a = atan(p.x,max(0.0001,p.y-3.551));
    vec2 cell = vec2((p.z-1.611)*(7.0/3.71),a*5.729578+9.0);
    float aa = max(extent.x,extent.y);
    float major = filament(cell.x/7.0,0.025,extent.x/3.71);
    float rim = max(major,filament(cell.y/3.0,0.023,extent.y*0.5821));
    float rail = filament(cell.x,0.023,extent.x*1.887);
    float hoop = filament(cell.y,0.023,extent.y*1.7463);
    float sash = max(rim,max(rail,hoop));
    float key = hashCell(ivec2(floor(cell)));
    float keep = smoothstep(0.401,0.412,key);
    float chip = fract(cell.x)+fract(cell.y)*0.71;
    if (key>0.17 && key<0.34) { keep = smoothstep(1.09-aa,1.09+aa,chip); }
    float bead = filament(abs(fract(cell.x/7.0+0.5)-0.5)*2.0-0.037,0.004,0.5391*extent.x)*major;
    return vec4(sash,rim,keep,bead);
}
// Rounded end of the nave. The wall and dome meet with a common
// tangent at the spring line and a continuous meridian at each mullion.
float exitApse(vec3 eye,vec3 ray) {
    vec3 o = eye-vec3(0.0,3.551,16.451);
    float b = dot(o,ray);
    float h = b*b+sq(3.281)-dot(o,o);
    float t = -b+sqrt(max(0.0,h));
    if (h>0.0 && o.y+t*ray.y>=0.0 && o.z+t*ray.z>=0.0) { return t; }
    float a = max(0.000001,dot(ray.xz,ray.xz));
    b = dot(o.xz,ray.xz);
    h = b*b+a*(sq(3.281)-dot(o.xz,o.xz));
    return (sqrt(max(0.0,h))-b)/a;
}
vec4 lantern(vec3 p,float aa) {
    vec3 dp = p-vec3(0.0,3.551,16.451);
    float az = atan(dp.x,max(0.0001,dp.z));
    float r = length(dp.xz);
    float bay = az*2.228169;
    float rib = grid(bay+0.5,0.059,aa);
    float web = grid((bay+0.5)*5.0,0.053,aa*3.397);
    float sill = smoothBand(dp.y,0.123,aa);
    if (dp.y>0.0) {
        float theta = atan(dp.y,r);
        float hoop = max(grid(theta*5.72958,0.069,1.7*aa),smoothBand(r-0.617,0.117,aa));
        float crown = 1.0-smoothstep(0.491,0.531,r);
        float heavy = max(max(crown,rib),sill);
        float frame = max(heavy,max(hoop,web*0.81));
        return vec4(frame,heavy,0.071,hoop*0.611);
    }
    float x = 1.471*(fract(bay+0.5)-0.5);
    float arc = length(vec2(x,max(0.0,dp.y+0.947)))-0.597;
    float ring = 1.0-smoothstep(-0.031,0.043,-arc);
    float edge = max(sill,max(ring,1.0-smoothstep(0.43,0.53,p.y)));
    float thin = max(web,grid(p.y*2.239,0.039,aa*1.79));
    float gild = max(smoothBand(arc-0.039,0.017,aa),sill);
    return vec4(max(edge,thin),edge,0.37,gild);
}
// Project the ironwork and broken panes onto the water plane.
// A shaft anywhere above it is addressed by following the sun ray back down.
vec4 draw(vec2 pixel) {
    vec2 q = (pixel-vec2(0.0,308.0))/vec2(32.0,22.0)-vec2(6.0,14.0);
    vec3 start = vec3(q.x,0.0,q.y);
    vec3 dir = sunDir();
    float t = exitRoof(start,dir);
    bool dome = q.y+t*dir.z>=16.451;
    if (dome) { t = max(0.0,exitApse(start,dir)); }
    vec3 p = start+t*dir;
    vec4 info = panes(p,vec2(0.027));
    if (dome) { info = lantern(p,0.027); }
    float aperture = (1.0-0.987*info.x)*(1.0-0.647*info.z);
    if (abs(p.x)>3.281 || p.y<3.551) { aperture = 0.617; }
    vec2 u = vec2(q.x*0.263,q.y*0.169)+vec2(0.071,0.63);
    vec4 leaves = bark(u+0.071*bark(u*0.517).xy);
    float clear = smoothstep(-0.133,0.091,leaves.z);
    float curtain = bell(1.53*(q.x-2.179))*bell(0.477*(q.y-8.17));
    float lateral = bell(1.27*(q.x+2.77))*bell(0.413*(q.y-1.53));
    float beam = max(lateral,curtain);
    float key = aperture*mix(0.091,1.0,max(clear,beam));
    return vec4(0.047+key,key*(0.671+beam*5.73),leaves.x,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
