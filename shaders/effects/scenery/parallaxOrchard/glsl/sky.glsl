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
uniform float sunset;
uniform float storm;
uniform float curl;
uniform float ferrous;
uniform float sway;
uniform float charge;
uniform float buoyancy;
uniform sampler2D vaporTex;
uniform sampler2D rangeTex;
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

float sweep() { return 6.28318530718*fract(time); }
float bell(float d) { return exp(-d*d); }

vec3 west() { return normalize(vec3(0.279,0.039,1.0)); }

vec2 volumeAt(vec3 p) {
    vec3 q = min(fract(p)*64.0,vec3(63.99991));
    float z = floor(q.z);
    vec2 tile = vec2(z-8.0*floor(z/8.0),floor(z/8.0));
    vec2 coord = q.xy+tile*65.0;
    ivec2 i = ivec2(coord);
    vec2 u = fract(coord);
    vec4 a = mix(texelFetch(vaporTex,i,0),texelFetch(vaporTex,i+ivec2(1,0),0),u.x);
    vec4 b = mix(texelFetch(vaporTex,i+ivec2(0,1),0),texelFetch(vaporTex,i+ivec2(1,1),0),u.x);
    vec4 f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// The same spiralling tower field lights the dunes and every chrome lobe.
vec3 thunderhead(vec2 v,float h,float t,vec3 low) {
    vec2 disk = v/(0.26+1.69*h);
    vec2 cell = disk-vec2(0.347,0.974);
    float r = length(cell);
    vec2 q = turn(cell,-1.61/(0.251+r)+0.161*cos(t));
    vec3 wind = vec3(0.119*cos(t),0.079*sin(t),0.137*sin(t));
    vec3 a = vec3(0.441*q.x,0.817*h,0.451*q.y)+wind;
    vec2 n = volumeAt(a);
    vec2 m = volumeAt(a*3.47+vec3(0.097*n.x,0.217*n.x,0.241*n.x));
    vec2 detail = volumeAt(a*11.7+vec3(0.14*m.x));
    float roll = n.x*0.49+m.x*0.36+0.15*detail.x;
    float fracture = exp(-sq((cell.x+0.657)*3.29)-sq((cell.y-0.057)*3.01));
    float pressure = smoothstep(0.06,0.31,h);
    float front = smoothstep(0.041,0.136,h+0.19*(roll-0.51));
    float tower = exp(-sq((r-0.483)*4.26));
    float pulse = 0.89+0.17*sin(3.0*t)+0.277*pow(0.5+0.5*cos(11.0*t),9.0);
    float optical = 0.0;
    vec3 lit = vec3(0.0);
    for (int j = 0; j<7; j++) {
        float d = float(j)/6.0;
        vec3 p = a+vec3(q.x,1.31,q.y)*0.169*d;
        vec2 puff = volumeAt(2.14*p+vec3(0.193*n.x,0.091*m.x,0.142*roll));
        vec2 curlField = volumeAt(6.61*p+vec3(0.231*puff.x));
        float mass = 0.561*roll+0.281*puff.x+0.158*curlField.x;
        float dense = smoothstep(0.273,0.66,mass+0.117*storm-0.184*fracture+0.21*d);
        float edge = sat(0.43+0.119*puff.y+0.098*m.y+0.046*curlField.y-0.44*d);
        float shine = (0.12+1.31*sq(edge))*exp(-2.3*max(0.0,mass-0.43));
        vec3 haze = vec3(0.019,0.017,0.041)*(0.59+0.67*detail.x+0.44*mass);
        haze += vec3(0.219,0.166,0.319)*shine*(0.371+1.79*tower+0.66*detail.x);
        haze += vec3(0.793,0.549,1.37)*pulse*(0.221+shine)*(1.71*fracture+0.91*pow(tower,6.0)*sq(edge));
        float opacity = (1.0-optical)*dense;
        lit += opacity*haze;
        optical += opacity;
        if (optical>0.991) { break; }
    }
    vec3 silver = vec3(2.31,1.93,3.41)*pulse*fracture*exp(-5.21*sq(roll));
    vec3 sky = lit+silver+(1.0-optical)*vec3(0.169,0.117,0.28);
    sky *= 0.43+0.81*sq(detail.x)+0.093*sat(detail.y);
    float rip = volumeAt(vec3(v.x*3.11,v.y*3.17+23.0*h,fract(time))).x;
    float scud = smoothstep(0.311,0.633,rip+0.39*(roll-0.5));
    vec3 sunsetCloud = low*(0.26+0.511*scud);
    sky += sunsetCloud*(1.0-pressure)*(0.046+0.39*sq(1.0-roll));
    float sunbreak = exp(-5.73*sq(h-0.537)-6.31*sq(v.x+0.39)-4.21*sq(v.y+0.74));
    sky += vec3(1.21,1.19,1.47)*sunbreak*sq(roll)*smoothstep(0.17,0.71,detail.x);
    return mix(sunsetCloud,sky,front);
}
// The panorama is sampled by the eye, sand and curved metallic surfaces.
// Pack extra rows around the horizon to resolve the afterglow in reflections.
vec4 draw(vec2 pixel) {
    float w = (pixel.x/1728.0-0.5)*2.0;
    float theta = w*(1.183+1.95859265*abs(w));
    float q = 2.0*pixel.y/512.0-1.0;
    float h = q*(0.271+0.729*abs(q));
    vec2 v = vec2(sin(theta),cos(theta));
    vec2 plane = v*sqrt(sat(1.0-h*h));
    if (h<= -0.193) {
        float grain = fbm(plane*17.1+vec2(h*31.3,0.0));
        vec3 soil = vec3(0.017,0.011,0.021)*(0.37+sq(grain));
        soil += vec3(0.47,0.011,0.003)*bell((grain-0.71)*81.3)*sq(grain);
        return vec4(soil,1.0);
    }
    float t = sweep();
    float dx = length(v-normalize(west().xz));
    float light = 0.51+1.117*sunset;
    float amber = bell(dx*2.53)*bell((h-0.031)*7.71);
    vec3 low = vec3(0.417,0.211,0.284)+vec3(1.49,0.34,0.061)*sunset*bell((h-0.075)*13.1)*smoothstep(0.1,0.91,-v.y)+light*vec3(4.61,0.799,0.081)*amber;
    float disc = length(vec3(plane.x,h,plane.y)-west());
    low += light*(vec3(19.11,11.21,3.31)*bell(disc*83.31)+vec3(4.11,2.11,0.571)*bell(disc*17.1));
    vec3 color = low;
    if (h>0.0) { color = thunderhead(plane,h,t,low); }
    if (h < 0.217) {
        vec3 ranges = texelFetch(rangeTex,ivec2(int(pixel.x),0),0).xyz;
        for (int i = 0; i<3; i++) {
            float k = float(i);
            float ridge = ranges[i];
            float depth = ridge-h;
            if (depth<0.0) { continue; }
            vec2 dir = vec2(v.x*27.71,v.y*15.71+37.19*h);
            float g = fbm(dir+vec2(k*11.71));
            float teeth = noise2(dir*3.71+vec2(g));
            float flank = fbm(vec2(v.x*137.31+131.31*h,11.9*h)+vec2(3.17*g));
            float ice = sq(sat(1.0-depth*17.31))*sq(flank+0.19);
            ice += sq(sat(1.0-depth*11.37))*noise2(vec2(v.x*211.0+111.0*h,g*1.73+7.0*h));
            vec3 rock = vec3(0.033,0.021,0.073)+vec3(0.117,0.091,0.207)*ice;
            float serration = pow(sat(flank),3.71)*ice;
            rock *= 0.39+0.711*teeth;
            rock += vec3(0.21,0.17,0.291)*serration;
            float air = (0.29-0.097*k)*(1.0-0.491*ice);
            float dust = smoothstep(0.03,0.09,depth);
            vec3 glow = min(low*0.373+vec3(0.0,0.017,0.114),vec3(0.651,0.287,0.341));
            vec3 peak = mix(rock,glow,air+0.117*dust)+vec3(0.119,0.083,0.131)*pow(sat(ice*0.97),4.21);
            color = mix(color,peak,smoothstep(0.0,0.0031,depth));
        }
        float base = fbm(plane*17.1+vec2(h*31.3,0.0));
        vec3 sand = vec3(0.017,0.011,0.021)*(0.37+sq(base));
        sand += vec3(0.47,0.011,0.003)*bell((base-0.71)*81.3)*sq(base);
        if (h<0.039) {
            // A windblown succession of fine ridges below the mountain line.
            float scud = fbm(v*vec2(11.4,37.71)+vec2(2.71*h+0.31*cos(t),127.0*h));
            for (int i = 0; i<4; i++) {
                float k = float(i);
                float slope = noise2(v*9.71+vec2(3.791*k,1.711*k));
                float row = fbm(vec2(v.x*91.7+v.y*163.3+1.33*k,h*49.17+17.11*k));
                float crest = 0.009*(row-0.49)+0.033*scud+0.043*(slope-0.71)+0.011*(noise2(v*57.31+vec2(13.71*k))-0.5)-0.023*k;
                float gap = crest-h;
                float edge = smoothstep(0.0,0.004,gap);
                vec3 ash = vec3(0.193,0.119,0.191)*(1.071-0.131*k);
                ash *= 0.23+0.43*scud+0.89*smoothstep(0.0,0.029,gap);
                ash += vec3(0.59,0.451,0.631)*sq(scud)*bell(gap*211.0);
                float thread = noise2(vec2(v.x*131.71+v.y*170.39+31.71*k,gap*623.11+1.77*row));
                float ridgeLine = bell((gap-0.007-0.017*row)*319.0);
                float trough = bell((gap-0.004-0.019*row)*183.0);
                ash *= 0.69+0.24*row+0.227*thread+0.15*scud-0.171*trough;
                ash += vec3(0.371,0.331,0.43)*ridgeLine*sq(scud);
                ash += vec3(0.93,0.147,0.037)*charge*pow(sat(thread*row*1.39),9.0);
                color = mix(color,ash,edge);
            }
        }
        color = mix(color,sand,smoothstep(0.117,0.193,-h));
    }
    return vec4(color,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
