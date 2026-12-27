#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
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
vec3 camera() {
    float t = tau();
    float z = 3.931*approach-2.661;
    return vec3(-1.691+0.601*(travel-0.5)-0.307*z+0.131*sin(2.0*t),1.871+0.741*altitude+0.056*sin(8.0*t),z);
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.67,1.49,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.241);
    p = turn(p,0.019*sin(2.0*t)-0.016*cos(t));
    vec2 yz = turn(vec2(p.y,1.029-0.347*tall),0.011+0.061*(0.5-altitude)+0.026*cos(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.202-0.098*(travel-0.5)-0.154*tall);
    return normalize(vec3(xz.x,yz.x,xz.y));
}


vec3 keyLight() { return normalize(vec3(-1.131,0.417,1.0)); }
float faceX(float z) { return 3.917-0.307*z; }
float lip(float z) {
    return -4.421+0.594*sin(0.841*z+0.33)+0.151*sin(1.78*z)+0.49*smoothstep(5.7,8.7,z);
}
float meander(float z) {
    return -12.97-0.494*z+3.831*sin(z*0.251+0.781)+1.13*sin(0.413*z)+1.317*sin(0.586*z);
}
float bench(float z) {
    return -3.01*smoothstep(14.71,18.41,z)-4.33*smoothstep(17.13,34.71,z)-3.69*smoothstep(34.71,41.19,z)-3.14*smoothstep(41.19,60.0,z);
}
// Sample the two walls in vertical sections. Terraces follow bedding
// planes, with channels along the joints and talus against the foot.
vec4 draw(vec2 pixel) {
    float z = 16.0*exp(pixel.x*0.00290)-21.0;
    float y = pixel.y*0.086667-20.0;
    vec2 p = vec2(z,y);
    float beds = fbm(p*vec2(0.061,0.117));
    float dip = y-0.037*z+1.19*beds;
    float strata = fbm(vec2(z*0.113,dip*1.317));
    float fault = noise2(p*vec2(0.271,0.031));
    float flute = noise2(vec2(z*1.17+y*0.136+0.51*beds,y*0.109));
    float plate = 0.91*noise2(p*vec2(0.063,0.026))+0.091*strata;
    float bedding = smoothstep(0.11,0.36,fract(0.213*dip+0.271*beds));
    float ledge = (1.0-smoothstep(0.69,0.997,fract(0.213*dip+0.271*beds)))*bedding;
    float cut = 1.07*ledge+0.971*strata+0.234*noise2(p*2.11);
    float block = 0.5-abs(fault-0.5);
    float cleft = 1.31*flute+4.63*block+0.241*fbm(p*1.31);
    float crest = 2.11+12.31*noise2(vec2(z*0.043,3.1))+0.43*cut;
    float stepBack = 9.61*smoothstep(crest-1.21,crest+1.107,y)+29.3*smoothstep(crest+2.671,crest+4.61,y);
    float river = meander(z);
    float splay = 0.271*flute+0.641*cut+0.341*fault;
    float apron = exp(-max(0.0,y+13.03)*(0.263+0.169*splay));
    float west = -29.17-0.39*z+7.414*sin(0.179*z+0.17)+9.17*(plate-0.5);
    float terrace = smoothstep(0.0,0.096,fract(0.121*dip+0.071*flute));
    float blocks = smoothstep(0.316,0.467,fault+0.173*block);
    west += 3.791*blocks-1.36*terrace+(cut-1.07)*1.49+cleft-2.1-stepBack-max(0.0,y-crest-4.01)*4.0;
    west = mix(min(west,river-2.1),river-1.33-0.63*strata-0.47*fault,apron);
    west += 31.0*smoothstep(106.0,147.0,z)*(1.0-smoothstep(crest,crest+3.71,y));
    float right = faceX(z)+bench(z)+0.31;
    float top = 9.9+8.77*plate+2.11*cut-11.91*smoothstep(48.0,81.71,z);
    float recess = 0.681+0.737*noise2(vec2(z*0.071,y*0.031));
    float ribs = (0.731*cut+0.81*cleft-2.63)*(0.73+0.571*erosion);
    right -= ribs*recess+3.87*(fbm(p*vec2(0.131,0.062))-0.431);
    right += 9.11*smoothstep(top-1.731,top+0.973,y)+61.0*smoothstep(top,top+4.0,y);
    right = mix(max(right,river+2.191),river+1.31+0.481*strata+0.53*fault,apron);
    if (z<6.291) { right = max(right,faceX(z)+1.113); }
    if (z>12.4 && z<35.41 && y> -8.71) { right = mix(right,max(right,faceX(z)+bench(z)-0.44-0.39*strata),smoothstep(-8.71,-3.71,y)); }
    if (z<12.4 && y< -0.159) { right = mix(right,min(right,faceX(z)+lip(z)+0.53+0.167*y-0.411*cut),smoothstep(0.159,0.71,-y)); }
    float debris = noise2(p*vec2(1.731,0.971)+vec2(2.071*flute,0.431*beds));
    float riprap = smoothstep(3.71,9.31,-y)*(1.0-smoothstep(10.91,12.99,-y));
    west += riprap*(1.181*blocks+2.391*debris+1.13*cut-2.211);
    right -= riprap*(1.091*ledge+2.911*debris+0.91*cleft-3.11);
    return vec4(west,right,strata,cleft);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
