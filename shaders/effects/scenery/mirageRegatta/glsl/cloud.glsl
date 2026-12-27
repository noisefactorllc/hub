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
uniform float wind;
uniform float spray;
uniform float daylight;
uniform float caustics;
uniform float breakers;
uniform float cloudsHigh;
uniform float focus;
uniform sampler2D fieldTex;
out vec4 fragColor;

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tau() { return fract(time)*6.28318530718; }
float bell(float x) { return exp(-x*x); }

vec4 weather(vec2 p) {
    vec2 uv = fract(p/512.0)*512.0;
    ivec2 a = ivec2(floor(uv))%ivec2(512);
    ivec2 b = (a+ivec2(1))%ivec2(512);
    vec2 f = fract(uv);
    vec4 r = mix(texelFetch(fieldTex,a,0),texelFetch(fieldTex,ivec2(b.x,a.y),0),f.x);
    vec4 s = mix(texelFetch(fieldTex,ivec2(a.x,b.y),0),texelFetch(fieldTex,b,0),f.x);
    return mix(r,s,f.y);
}
float vapor(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f*f*(vec3(3.0)-2.0*f);
    vec2 slice = i.xy+vec2(37.0,131.0)*i.z+f.xy;
    vec2 v = weather(slice).xy;
    return mix(v.x,v.y,f.z)-0.5;
}
float lobes(vec3 p) {
    float s = length((p-vec3(0.0,0.197,0.031))*vec3(0.91,1.0,1.31))-0.221;
    s = min(s,length(p-vec3(-0.109,0.306,0.007))-0.106);
    s = min(s,length(p-vec3(-0.031,0.393,0.061))-0.091);
    s = min(s,length(p-vec3(0.091,0.297,0.017))-0.136);
    s = min(s,length(p-vec3(0.197,0.193,-0.071))-0.139);
    s = min(s,length((p-vec3(-0.271,0.171,0.0))*vec3(0.661,1.0,1.0))-0.119);
    s = min(s,length((p-vec3(0.511,0.109,0.0))*vec3(0.739,1.0,1.0))-0.097);
    s = min(s,length(p-vec3(-0.241,0.231,-0.107))-0.109);
    s = min(s,length(p-vec3(-0.197,0.287,-0.071))-0.081);
    float bank = 0.057+0.017*cos(p.x*31.0)+0.019*cos(p.x*19.0);
    return min(s,length((p.yz-vec2(0.073,0.091))*vec2(1.0,0.61))-bank);
}
// Integrate through rising cloud lobes, probing optical thickness
// toward the sun at two scales. Erosion travels with the updraft.
vec3 sky(vec2 p, float t) {
    float h = max(p.y,0.0);
    vec3 c = mix(vec3(0.491,1.671,2.997),vec3(0.011,0.291,0.797),1.0-exp(-6.11*h));
    vec2 q = p+vec2(0.081+0.019*sin(t),0.0);
    q.y *= 1.421-0.531*cloudsHigh;
    float horizon = 1.0-smoothstep(0.0,0.193,p.y);
    vec3 sun = normalize(vec3(0.831,0.371,0.491));
    vec3 flow = vec3(sin(t)*0.027,cos(t)*0.031,0.041*sin(t+1.17));
    vec4 wisps = weather(q*vec2(153.71,581.13)+flow.xy*313.1);
    c += vec3(0.317,0.351,0.493)*horizon*smoothstep(0.41,0.713,wisps.z+0.251*wisps.w);
    if (q.y>0.551 || q.y<0.0) { return c; }
    vec3 sum = vec3(0.0);
    float trans = 1.0;
    float z = -0.261;
    float mask = smoothstep(0.011,0.097,q.y);
    for (int j = 0; j<23; j++) {
        if (trans<0.019 || z>0.311) { break; }
        vec3 v = vec3(q,z);
        float dist = lobes(v);
        if (dist>0.077) { z += dist-0.063; continue; }
        vec3 local = v+flow;
        float billow = vapor(local*18.91);
        float fluff = vapor(local*41.33+vec3(billow));
        float rim = vapor(local*93.11+vec3(fluff));
        float edge = dist-0.091*billow-0.047*fluff-0.027*rim-0.017*(wisps.w-0.51);
        if (edge>0.021) { z += max(0.014,edge*0.49); continue; }
        float opacity = smoothstep(0.0,0.043,0.017-edge)*mask;
        float thickness = max(0.0,0.019-lobes(v+0.033*sun)+0.067*vapor((local+0.033*sun)*18.91));
        float deep = max(0.0,-lobes(v+0.087*sun));
        float micro = vapor(211.73*local+vec3(1.7*rim));
        float crest = smoothstep(-0.021,0.011,edge+0.011*micro);
        float scatter = 0.71+0.49*fluff+0.391*micro+0.571*rim;
        float through = exp(-41.0*thickness-23.7*deep);
        float bounce = sat(0.237+0.731*fluff+0.391*rim+0.53*billow+0.87*(h-0.117));
        vec3 shade = mix(vec3(0.323,0.493,0.771),vec3(1.07,1.417,1.817),bounce);
        vec3 lit = shade*(0.417+0.417*h+0.291*trans)+vec3(3.17,2.41,1.711)*through*scatter*(0.273+0.839*daylight+0.611*bounce);
        float haze = 1.0-smoothstep(0.047,0.157,p.y);
        lit = mix(lit,vec3(0.839,1.419,2.517),0.69*haze);
        lit += vec3(1.291,0.873,0.411)*crest*scatter*sat(0.711+q.x)*smoothstep(0.17,0.417,q.y);
        lit += vec3(1.031,0.879,0.637)*through*bell((edge-0.007)*103.17);
        sum += lit*opacity*trans;
        trans *= 1.0-opacity;
        z += 0.019;
    }
    return sum+c*trans;
}
vec4 draw(vec2 pixel) {
    vec2 p = pixel/384.0-vec2(1.125,0.0);
    // Pack the outer cloud banks more tightly so a wide lens
    // can look past the central formation without a vertical seam.
    float wing = max(0.0,abs(p.x)-0.811);
    p.x += (wing/(1.0-2.861*wing)-wing)*(2.0*step(0.0,p.x)-1.0);
    return vec4(sky(p,tau()),1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
