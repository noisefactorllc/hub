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
uniform sampler2D profileTex;
uniform sampler2D curtainTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }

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
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(mix(hash21(cell(i)), hash21(cell(i + vec2(1.0, 0.0))), u.x),
               mix(hash21(cell(i + vec2(0.0, 1.0))), hash21(cell(i + vec2(1.0, 1.0))), u.x), u.y);
}

vec3 curtains(vec3 d, int ix) {
    if (d.y<0.064) { return vec3(0.0); }
    float el = asin(d.y);
    vec3 col = vec3(0.0);
    for (int i = 0; i<28; i++) {
        vec4 sheet = texelFetch(curtainTex,ivec2(ix,i),0);
        float z = float(i)/27.0;
        float fold = el-sheet.x;
        float echo = sheet.z+0.21*el;
        col += vec3(0.006,0.017,0.018)*exp(-sq(echo*18.3))*sheet.w;
        if (abs(fold)>0.131) { continue; }
        float weight = exp(-sq(fold*34.0));
        float lower = smoothstep(0.27,0.47,z)*exp(-4.63*max(0.0,z-0.48));
        float edge = exp(-sq((z-0.46)*10.8));
        vec3 green = vec3(0.047,0.356,0.186)*lower+vec3(0.127,0.216,0.091)*edge;
        vec3 violet = vec3(0.073,0.019,0.122)*exp(-sq((z-0.763)*4.1));
        col += (green+violet)*(weight*sheet.y);
    }
    return col*aurora*0.212*smoothstep(0.064,0.198,d.y);
}
float elevation(int x, int i) {
    return texelFetch(profileTex,ivec2(x,i/4),0)[i%4];
}
float relief(vec2 q) {
    vec2 f = fract(q);
    int x = int(q.x);
    int i = int(q.y);
    return mix(mix(elevation(x,i),elevation(x+1,i),f.x),mix(elevation(x,i+1),elevation(x+1,i+1),f.x),f.y);
}

vec4 draw(vec2 pixel) {
    float az = (pixel.x/992.0-0.5)*1.92;
    float grade = pixel.y/496.0*1.001-0.081;
    vec2 along = vec2(sin(az),cos(az));
    vec3 d = normalize(vec3(along.x,grade,along.y));
    vec3 eye = kayak();
    int ix = int(pixel.x);
    float prev = -1.0;
    int endRow = 48;
    if (grade>texelFetch(curtainTex,ivec2(ix,28),0).x) { endRow = 0; }
    for (int j = 0; j<endRow; j++) {
        vec4 h = texelFetch(profileTex,ivec2(ix,j),0);
        h -= vec4(eye.y)+(vec4(28.0,28.5,29.0,29.5)+vec4(float(j)*2.0))*grade;
        if (max(max(h.x,h.y),max(h.z,h.w))>=0.0) {
            for (int k = 0; k<4; k++) {
                if (h[k]>=0.0) {
                    float i = float(j*4+k)-h[k]/max(0.0001,h[k]-prev);
                    float dist = 28.0+0.5*i;
                    vec3 p = vec3(eye.x+dist*along.x,eye.y+grade*dist,dist*along.y+0.57*cos(TAU*travel));
                    vec2 q = clamp(vec2(float(ix),i),vec2(2.0),vec2(988.0,188.0));
                    float x = relief(q+vec2(1.0,0.0))-relief(q-vec2(1.0,0.0));
                    float z = relief(q+vec2(0.0,1.0))-relief(q-vec2(0.0,1.0));
                    vec2 u = vec2(p.x-0.44*p.y,p.z+0.51*p.y);
                    float crag = noise2(u*1.95);
                    float grit = noise2(u*6.23);
                    vec3 n = normalize(vec3(-x/(dist*0.00387)+crag-0.5,0.96,-z+grit-0.5));
                    float key = sat(dot(n,normalize(vec3(-0.66,0.39,-0.71))));
                    float frost = smoothstep(1.27,12.4,p.y)*(0.26+0.96*n.y+0.27*crag+0.24*grit);
                    float mask = smoothstep(0.513,0.895,frost+0.75*(snow-0.5));
                    vec3 gneiss = vec3(0.012,0.015,0.021)*(0.43+grit+0.74*crag);
                    vec3 ice = vec3(0.139,0.158,0.192)*(0.35+0.63*grit);
                    vec3 color = mix(gneiss,ice,mask)*(0.427+key);
                    float air = 0.57*smoothstep(34.0,119.0,dist);
                    return vec4(mix(color,vec3(0.026,0.043,0.081),air),dist);
                }
                prev = h[k];
            }
        }
        prev = h.w;
    }
    float t = TAU*fract(time);
    vec3 sky = mix(vec3(0.059,0.083,0.149),vec3(0.003,0.007,0.027),smoothstep(0.0,0.57,d.y));
    vec2 uv = vec2(az,d.y)*89.0;
    vec2 s = floor(uv);
    float star = hash21(cell(s));
    if (star>0.857) {
        vec2 r = fract(uv)-vec2(0.19)-0.62*vec2(hash21(cell(s+vec2(1.0))),hash21(cell(s+vec2(6.0))));
        sky += vec3(0.39,0.44,0.512)*exp(-dot(r,r)*194.0)*stars*(0.68+0.32*sin(2.0*t+14.1*star));
    }
    return vec4(sky+curtains(d,ix),156.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
