#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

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
vec2 sunSlope() { return vec2(0.419,0.604); }
vec3 airSun() { return normalize(vec3(sunSlope().x,1.0,sunSlope().y)); }
vec3 underwaterSun() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75019); }
vec3 camera() {
    float t = tau();
    return vec3((drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
vec3 sight(vec2 uv) {
    vec3 eye = camera();
    vec3 fwd = normalize(vec3(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.257);
    return normalize(fwd*0.859+p.x*right+p.y*up);
}
float smin(float a, float b, float k) {
    float h = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
// Fragmented littoral apron, with separate trench and drowned benches.
// Depth, dissolution hollows and coloration all follow the same joints.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(320.0,216.0))*(1.0/27.0);
    float k = fbm(p*0.479);
    vec2 warped = p+vec2(0.373*k+0.127*noise2(3.1*p),0.371*noise2(p*1.971));
    float s = warped.x+0.287*warped.y+0.77*sin(warped.y*1.47);
    float wall = -2.1-3.191*smoothstep(0.27,4.11,s)-0.611*k;
    float shore = 1.0-smoothstep(-5.81,-3.91,s);
    float stepA = 1.0-smoothstep(-5.61,-5.317,s+1.97*(k-0.5));
    float stepB = 1.0-smoothstep(-2.373,-1.91,s-1.71*(k-0.5));
    float stepC = 1.0-smoothstep(-1.171,-0.67,s+0.773*(k-0.5));
    float density = noise2(0.831*warped);
    float joint = 1.0-smoothstep(0.007,0.091,abs(noise2(warped*1.19)-0.511));
    float crumb = fbm(p*2.311);
    float layer = smoothstep(0.31,0.661,density)*0.441+0.47*(crumb-0.5)-0.139*joint;
    float ridge = -1.347+0.593*stepB+0.31*stepC+0.457*shore+0.331*stepA+layer;
    ridge += 0.163*smoothstep(-3.31,-1.79,p.y)+0.19*(k-0.5);
    float sink = smoothstep(0.391,1.791,warped.x+0.219*p.y+1.971*k);
    ridge = mix(ridge,wall+1.271*layer,sink);
    // Carry the submerged shelf below the last row without moving either endpoint.
    float coast = smoothstep(-8.0,-6.0,p.y);
    ridge -= leaving()*(2.9*(1.0-coast)+coast*(1.0-coast)*(2.4*(k-0.5)+0.45*(crumb-0.5)));
    // Sink breaks along two oblique joint sets. Keep the top of each
    // drowned shelf intact between the dark, eroded slots.
    vec2 jointUV = vec2(0.891*p.x+0.461*p.y,-0.41*p.x+0.811*p.y);
    jointUV += vec2(k+0.117*crumb,density*0.377+0.081*crumb);
    vec2 cuts = abs(fract(jointUV*vec2(0.911,1.171))-vec2(0.5));
    float groove = 1.0-smoothstep(0.007,0.053,min(cuts.x,cuts.y));
    ridge -= 0.063*smoothstep(0.29,0.49,fract(3.11*ridge+0.27*k))+0.079*groove;
    return vec4(ridge+0.061*noise2(p*9.331),layer-0.113*groove,crumb*(0.83+0.25*foliage),max(groove,joint));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
