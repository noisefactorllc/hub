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
uniform float revolve;
uniform float tide;
uniform float basalt;
uniform float rain;
uniform float patina;
uniform float ember;
uniform float storm;
uniform sampler2D coastTex;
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

float tauTime() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
vec3 solar() { return normalize(vec3(-0.649,0.057,1.0)); }

// Equirectangular light probe warped toward the horizon and the sea arch.
vec4 draw(vec2 pixel) {
    // Keep the original angular pitch over the full forward field.
    // Pack the overhead and rear hemispheres for glossy reflections.
    float signedX = pixel.x-544.0;
    float xPixel = abs(signedX);
    float w = (xPixel+3.25*max(0.0,xPixel-416.0))/960.0;
    w *= 2.0*step(0.0,signedX)-1.0;
    float angle = w*(1.217+1.92459265*abs(w));
    float v = (pixel.y+2.0*max(0.0,pixel.y-384.0))/576.0;
    float y = v*(0.371+0.629*v);
    vec2 dir = vec2(sin(angle),cos(angle));
    float t = tauTime();
    // Blend the reverse azimuth into a continuous profile behind the eye.
    float x = mix(angle,sin(angle),smoothstep(1.31,2.711,abs(angle)));
    float dusk = length(dir-normalize(solar().xz));
    float warmth = bell(dusk*4.113)*bell(11.71*(y-0.049));
    vec3 sky = mix(vec3(0.119,0.217,0.391),vec3(0.013,0.041,0.117),1.0-exp(-8.91*y));
    sky += vec3(0.047,0.021,0.009)*warmth;
    float sun = bell(91.0*length(vec2(dusk,y-0.057)));
    sky += vec3(0.211,0.031,0.011)*sun;
    vec2 starCell = vec2(w*217.0,v*139.0);
    float seed = hashCell(ivec2(floor(starCell)));
    vec2 star = fract(starCell)-vec2(0.5);
    vec3 glimmer = vec3(0.731,0.891,1.17)*smoothstep(0.979,1.0,seed)*exp(-dot(star,star)*151.0);
    vec2 moon = vec2(x+0.571,y-0.281);
    float rim = smoothstep(2.691,3.117,abs(angle));
    vec3 seam = vec3(0.031,0.071,0.139)*(1.119-0.71*y);
    if (y>=0.43) {
        sky += glimmer+vec3(0.041,0.071,0.121)*bell(length(moon)*21.1);
        return vec4(mix(sky,seam,rim),1.0);
    }
    vec2 plane = dir/(0.39+1.411*y);
    vec2 flow = turn(vec2(0.291,0.073),t);
    float haze = fbm(plane*1.73+flow);
    vec2 p = plane*vec2(3.171,7.711)+vec2(1.119*haze);
    float cloud = fbm(p*1.371+flow);
    float fine = fbm(p*5.171+vec2(1.191*cloud)+flow);
    float tuft = fbm(p*13.71+vec2(1.371*fine)+flow);
    fine = 0.711*fine+0.289*tuft;
    float rolls = 0.41*cloud+0.39*haze+0.2*fine;
    float deck = 0.391+0.171*storm-0.057*bell((y-0.191)*6.11);
    float windowGap = bell(dusk*6.1)*bell((y-0.029)*71.0);
    float crest = fbm(vec2(x*13.71+0.731*haze,y*47.311+1.011*fine)+flow);
    float cover = smoothstep(deck,deck+0.117,rolls+0.147*crest-0.091*windowGap);
    cover *= 0.93+0.07*tuft;
    cover *= 1.0-smoothstep(0.261,0.43,y);
    vec3 vapor = vec3(0.011,0.027,0.073)*(0.57+0.79*fine);
    vapor += vec3(0.13,0.191,0.311)*sq(sat(1.79-2.37*rolls))*fine;
    vapor += vec3(0.191,0.079,0.011)*warmth*sq(fine+0.171);
    sky = mix(sky,vapor,cover);
    sky += vec3(0.049,0.091,0.171)*sq(crest)*cover;
    sky += vec3(2.117,0.417,0.011)*windowGap*(0.691-0.571*cover)*crest;
    float edge = smoothstep(0.021,0.17,y);
    sky += glimmer*(1.0-cover)*edge;
    float lunar = 1.0-smoothstep(0.0103,0.0127,length(moon));
    float cut = smoothstep(0.0103,0.0127,length(moon-vec2(0.0013,0.0019)));
    sky += vec3(2.71,2.319,2.017)*lunar*cut+vec3(0.041,0.071,0.121)*bell(length(moon)*21.1);
    float tear = smoothstep(0.371,0.691,crest+0.311*(tuft-0.5));
    float beam = bell((y-0.031+0.013*(haze-0.611))*137.0)*bell(dusk*6.73);
    sky += vec3(1.337,0.333,0.017)*beam*(1.0-tear);
    sky += vec3(3.791,0.617,0.011)*bell((y-0.031)*193.31)*bell(dusk*71.0);
    if (y<0.293) {
        float shore = smoothstep(-0.557,-0.411,x);
        float atmosphere = 0.0;
        vec3 cliffs = vec3(0.0);
        float through = 1.0;
        for (int j = 0; j<4; j++) {
            int k = 3-j;
            float layer = float(k);
            vec3 coast = texelFetch(coastTex,ivec2(int(pixel.x),k),0).xyz;
            float h = coast.x;
            float ridge = coast.y;
            float scree = coast.z;
            if (k==0) {
                float arch = length(vec2((x+0.371)*33.0,(y-0.009)*27.0));
                if (arch<0.619+0.199*scree) { continue; }
            }
            float z = h-y;
            if (z<=0.0) { continue; }
            vec2 uv = vec2(x*33.1+y*11.39+layer*7.0,y*61.31-x*17.91);
            float facets = fbm(uv+vec2(1.91*ridge,0.617*scree));
            float seams = fbm(uv*4.13+vec2(0.917*facets));
            float light = smoothstep(0.33,0.691,facets+0.311*(seams-0.5));
            float ledge = bell((z-0.019)*63.1)*sq(seams);
            vec3 rock = vec3(0.013,0.033,0.053)*(0.371+light);
            rock += vec3(0.071,0.109,0.089)*ledge;
            float bank = bell((z+0.057*haze-0.071)*51.13);
            float vapor = smoothstep(0.311,0.719,0.471*cloud+0.391*crest+0.269*seams);
            rock += vec3(0.067,0.097,0.157)*bank*vapor*(0.179+0.73*tuft);
            rock += vec3(0.037,0.061,0.113)*(0.719-0.217*layer);
            float coverage = smoothstep(0.0,0.00171,z);
            cliffs += through*coverage*rock;
            through *= 1.0-coverage;
            atmosphere = 1.0;
            if (through<=0.0) { break; }
        }
        sky = sky*through+cliffs;
        float foot = bell((y-0.003)*103.1)*shore;
        float breakers = smoothstep(0.481,0.719,0.319*fine+0.197*crest+0.47*noise2(vec2(x*27.0,y*391.0)+flow+vec2(1.7*tuft)));
        sky += vec3(0.041,0.073,0.117)*foot*breakers*(0.091+0.91*atmosphere);
        sky += vec3(0.071,0.111,0.179)*atmosphere*bell((y-0.021)*39.1)*sq(cloud);
    }
    sky = mix(sky,seam,rim);
    return vec4(sky,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
