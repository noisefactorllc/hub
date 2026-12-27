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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float scan;
uniform float ion;
uniform sampler2D atlasTex;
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

float fbm4(vec2 q) {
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

float loopTime() { return 6.28318530718*fract(time); }

vec3 stormDir() { return normalize(vec3(0.47, 0.42, 0.82)); }

vec2 stormSurges(float t) {
    float s1 = pow(sat(0.46 + 0.54 * sin(t - 0.45) + 0.24 * sin(3.0 * t + 0.55)), 2.8);
    float s2 = pow(sat(0.42 + 0.58 * cos(2.0 * t + 1.05)), 3.6);
    return vec2(s1, s2);
}

vec4 fieldAt(vec2 p) {
    vec2 q = abs(fract(p/9.0)*2.0-vec2(1.0))*766.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(atlasTex,i,0),texelFetch(atlasTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(atlasTex,i+ivec2(0,1),0),texelFetch(atlasTex,i+ivec2(1,1),0),f.x),f.y);
}
// March through a sloping deck of low scud, lit from within the storm.
// Wind shear varies with height and the optical depth tracks the flash.
vec4 draw(vec2 pixel) {
    vec2 uv = pixel/vec2(576.0,288.0);
    vec2 dir = (uv-vec2(0.5,0.137))*vec2(2.847,1.261);
    float fold = clamp(dir.y-0.713,0.0,0.291);
    dir.y = min(dir.y,0.713)+fold/(1.0-fold*2.983);
    float t = loopTime();
    vec2 surge = stormSurges(t);
    vec2 wind = vec2(cos(t),sin(t));
    vec2 source = vec2(0.514,0.516);
    float charge = (0.31+0.71*ion)*(0.7+0.97*surge.x);
    float halo = ridge(length((dir-source)*vec2(1.0,1.2)),0.276);
    float vein = ridge(dir.y-0.322-0.45*dir.x,0.117)*ridge(dir.x-0.351,0.43);
    vec3 high = vec3(0.042,0.073,0.071);
    vec3 sage = vec3(0.621,0.877,0.679);
    vec3 sky = mix(vec3(0.339,0.463,0.377),high,smoothstep(-0.066,0.587,dir.y));
    sky += sage*charge*(0.713*halo+0.383*vein);
    vec3 color = vec3(0.0);
    float through = 1.0;
    vec2 q0 = dir*vec2(3.613,5.39)+vec2(3.141,0.292)+0.169*wind;
    vec4 shear = fieldAt(q0*0.573+vec2(2.513,0.411));
    q0 += (shear.xy-vec2(0.49))*0.59;
    vec4 bank = fieldAt(q0);
    vec4 billow = fieldAt(q0*2.391+0.297*bank.zx+0.171*wind.yx);
    vec4 lint = fieldAt(q0*6.379+0.473*billow.xy);
    float depth0 = 0.714*bank.x+0.413*billow.y+0.211*lint.x;
    float wall = 0.518+0.179*halo+0.064*vein+0.957*max(0.0,0.393-dir.y);
    float offset = fract(52.982*fract(dot(pixel,vec2(0.06711056,0.00583715))));
    vec2 fromLight = normalize(source-dir+vec2(0.0001));
    for (int k = 0; k<10; k++) {
        float d = (float(k)+offset)/10.0;
        vec2 q = q0*(1.0+0.042*d)+vec2(0.41,-0.117)*d;
        vec4 scud = fieldAt(q+vec2(0.53*d,0.211));
        vec2 curl = (scud.zy-vec2(0.47))*0.183;
        vec4 detail = fieldAt(q*2.61+curl+vec2(0.31*d,0.33)+wind.yx*0.271);
        float vapor = 0.653*depth0+0.393*scud.x+0.319*detail.y+0.101*scud.z;
        float limit = wall+0.31-0.241*d;
        float density = smoothstep(limit-0.121,limit+0.089,vapor);
        density *= smoothstep(-0.02,0.241,dir.y);
        if (density<0.001) { continue; }
        vec4 top = fieldAt(q+fromLight*0.117+vec2(0.53*d,0.211));
        float edge = sat((limit-vapor)*4.77+0.61);
        float penumbra = exp(-5.971*max(0.0,top.x+0.21*top.y-limit+0.201));
        float rim = sat(0.731+1.211*(scud.x-top.x))*penumbra;
        float contrast = 0.411*rim+0.357*d+0.211*detail.x+0.33*edge;
        vec3 base = mix(vec3(0.007,0.014,0.017),vec3(0.153,0.214,0.169),sat(contrast));
        vec3 scatter = sage*(0.23+0.871*rim)*(0.781*halo+0.367*vein+0.076*surge.y)*charge;
        float depth = 1.0-exp(-0.8556*density);
        color += (base+scatter*(0.18+0.463*d*d+0.159*edge))*(through*depth);
        through *= 1.0-depth;
        if (through<0.002) { break; }
    }
    sky = color+sky*through;
    float stripe = dir.x-0.43*dir.y;
    float fall = fract(time);
    vec2 rain = vec2(stripe*9.4,dir.y*1.471);
    float sheet = mix(fieldAt(rain+vec2(0.0,fall)).x,fieldAt(rain+vec2(0.0,fall-1.0)).x,smoothstep(0.0,1.0,fall));
    float mist = smoothstep(0.237,0.794,sheet)*(1.0-smoothstep(-0.173,0.237,dir.y));
    sky = mix(sky,vec3(0.167,0.217,0.191),mist*0.47);
    float opening = 1.0-smoothstep(0.053,0.381,dir.y+0.11*(billow.x-0.5)+0.19*(bank.y-0.45));
    vec3 air = vec3(0.254,0.37,0.319)*(0.70+0.471*sheet);
    sky += air*(0.093+0.84*opening+0.141*billow.z);
    sky += sage*charge*0.113*vein*(0.433+0.611*lint.x);
    return vec4(sky,through);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
