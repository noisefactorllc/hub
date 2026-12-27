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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float heave;
uniform float wash;
uniform sampler2D poseTex;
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

float phaseAngle() { return fract(time)*6.28318530718; }
float bell(float a) { return exp(-a*a); }
float polar(float a) { return 2.0*step(0.0,a)-1.0; }

// The centre is specified as a half-integral column and an integer
// row. The nearest-site test and the ray walk use the same bisectors.
vec2 siteAt(vec2 p) {
    float row = floor(p.y*1.15470054+0.5);
    float shift = fract(0.5*row);
    vec2 site = vec2(floor(p.x-shift+0.5)+shift,row);
    vec2 q = p-vec2(site.x,site.y*0.8660254);
    if (0.5*abs(q.x)+0.8660254*abs(q.y)>0.5) {
        site += vec2(0.5*polar(q.x),polar(q.y));
    }
    return site;
}
vec2 centre(vec2 site) { return vec2(site.x,site.y*0.8660254); }
vec4 basalt(vec2 site, float surfaceZ) {
    if (surfaceZ>=0.0 && site.x<=-3.0 && site.y<=0.0) { return vec4(-97.0); }
    ivec2 key = ivec2(floor(site)+vec2(36.0,40.0));
    if (key.x<0 || key.x>=72 || key.y<0 || key.y>=80) { return vec4(-97.0); }
    return texelFetch(poseTex,key,0);
}

float hexagon(vec2 q) { return max(abs(q.x),0.5*abs(q.x)+0.8660254*abs(q.y)); }
vec3 planeNormal(int i) {
    if (i==0) { return vec3(1.0,0.0,0.0); }
    if (i==1) { return vec3(0.5,0.0,0.8660254); }
    return vec3(-0.5,0.0,0.8660254);
}

// Crests progress toward the shore, with a steep front and long
// shoulder. Each crest arrives at the rock on the next impact phase.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(517.0,512.0))/16.0;
    float t = phaseAngle();
    vec2 drift = vec2(cos(t),sin(t));
    float sway = 0.071*sin(0.763*p.x+1.39*p.y+3.0*t);
    float longWave = 0.133*cos(1.131*p.y-0.371*p.x+2.0*t);
    float f = fbm(p*vec2(0.91,1.319)+0.771*drift);
    float front = p.y-11.971+0.217*p.x+0.187*sin(1.7*p.x)+0.691*(f-0.5);
    float a = 5.71*(fract(front/5.71+3.0*fract(time)+0.637)-0.5);
    float high = 0.891*bell(p.y*0.117-1.291)*smoothstep(4.0,8.91,p.y);
    if (p.y<0.0) {
        // The lee of the headland shelters the inner cove.
        high = 0.711*bell(p.y*0.093+1.171)*smoothstep(3.91,9.17,-p.y);
    }
    float crest = bell(a*mix(2.19,1.11,smoothstep(-0.09,0.191,a)));
    float breaking = smoothstep(0.219,0.79,noise2(p*vec2(0.471,0.337)+drift*0.711));
    float crestHeight = crest*(0.079+0.781*f+0.167*wash+0.461*breaking)*high;
    float y = sway+longWave+crestHeight+0.311*(f-0.5)+0.103*wash;
    float froth = 0.0;
    if ((p.x<5.19 && p.y<22.0) || (p.y<0.0 && p.x<23.7)) {
        vec2 site = siteAt(p);
        float nearest = 3.0;
        for (int i = 0; i<7; i++) {
            vec2 other = site;
            if (i<6) {
                float s = 2.0*step(3.0,float(i))-1.0;
                other += planeNormal(i%3).xz*vec2(1.0,1.15470054)*s;
                other.y = floor(other.y+0.5);
            }
            vec4 b = basalt(other,p.y);
            float d = hexagon(p-centre(other))-b.y;
            nearest = min(nearest,max(d,0.131-b.x));
        }
        float lather = sat(1.0-max(0.0,nearest));
        froth = lather*lather*(0.411+wash*0.417);
        y += froth*(0.017+0.191*f);
    }
    y *= 1.0-smoothstep(24.0,31.9,p.y);
    vec4 state = vec4(y,crest*high*(0.739+0.791*breaking),f,froth);
    if (p.x< -23.0 || p.x>27.71 || p.y< -24.0) {
        float rim = max(smoothstep(23.0,32.1,-p.x),smoothstep(27.71,31.51,p.x));
        rim = max(rim,smoothstep(24.0,31.9,-p.y));
        state = mix(state,vec4(0.0,0.0,0.5,0.0),rim);
    }
    return state;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
