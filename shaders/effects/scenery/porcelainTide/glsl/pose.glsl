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
uniform float azure;
uniform float dunes;
uniform float breach;
uniform float lift;
uniform float gilt;
uniform float sunburst;
uniform float spindrift;
uniform float focus;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float lap() { return 6.28318530718*fract(time); }
float wrap(float z) { return z-64.0*floor(z/64.0); }
float runZ() { return 64.0*fract(travel); }

// Position the five wheel-thrown rims along a closed route. A moving
// coordinate frame keeps the same vessel visible until it passes behind.
vec4 kettle(float i) {
    float t = lap();
    float x = 1.11*sin(i*4.51)+0.47*cos(i*6.78);
    float y = -0.191-0.41*lift*(0.5-0.5*sin(t+i));
    float z = 6.43+12.8*i+1.456*sin(4.01*i);
    float r = 4.97+0.724*cos(4.53*i)+0.24*sin(t+i);
    if (i == 0.0) { x = -0.262; r = 5.69; y = 0.081; z = 5.46; }
    if (i == 1.0) { z = 15.18; r = 5.871; x = -0.873; y -= 0.371; }
    if (i == 2.0) { z = 29.73; y -= 0.56; x = 0.631; r += 0.461; }
    if (i == 3.0) { r += 0.527; y -= 0.93; x = -1.371; }
    return vec4(x,y,z,r);
}
vec4 band(float i) {
    float t = lap();
    float w = 1.412+0.358*cos(8.5*i);
    float halfZ = 0.453+0.121*sin(9.27*i);
    float yaw = 0.308*cos(3.07*i+0.35)+0.076*sin(t+2.91*i);
    float lean = 0.154*cos(4.41*i)+0.085*lift*sin(2.0*t+3.33*i);
    if (i == 1.0) { yaw = 0.591; lean = -0.318; w = 1.761; }
    if (i == 2.0) { yaw = -0.31; lean = 0.213; w *= 0.71; }
    if (i == 3.0) { yaw = -0.328; lean = 0.32; }
    return vec4(w,halfZ,yaw,lean);
}
float rupture(float i) {
    if (i == 1.0) { return 0.339+0.184*sin(lap()+0.2); }
    if (i == 2.0) { return -1.21+0.081*cos(lap()*2.0); }
    return 0.671*cos(3.89*i)-0.182*sin(7.2*i)+0.172*sin(lap()*2.0+2.55*i);
}
float aperture(float i) {
    if (i == 1.0) { return 0.251+0.211*breach; }
    if (i == 3.0) { return 0.431+0.204*breach; }
    if (i == 4.0) { return 0.24+0.26*breach; }
    return 0.097+0.246*breach+0.063*sin(3.0*lap()+1.123*i);
}

vec3 fromArc(vec3 p, vec4 frame) {
    vec2 a = turn(p.yz,-frame.w);
    return vec3(turn(vec2(p.x,a.y),-frame.z),a.x).xzy;
}

float tileNoise(vec2 p, float count) {
    vec2 q = vec2(p.x,p.y*count/64.0);
    vec2 i = floor(q);
    vec2 u = fract(q);
    u = u*u*(vec2(3.0)-2.0*u);
    float j = i.y-count*floor(i.y/count);
    float k = j+1.0-count*floor((j+1.0)/count);
    return mix(mix(hashCell(ivec2(vec2(i.x,j))),hashCell(ivec2(vec2(i.x+1.0,j))),u.x),
               mix(hashCell(ivec2(vec2(i.x,k))),hashCell(ivec2(vec2(i.x+1.0,k))),u.x),u.y);
}

float ergs(vec2 p) {
    float crosswind = tileNoise(vec2(0.146*p.x,p.y),6.0);
    float u = p.y*0.09817477;
    float bank = smoothstep(2.21,10.91,abs(p.x)+1.93*crosswind);
    float dune = 0.5+0.5*sin(0.854*p.x+4.0*u+4.11*crosswind);
    float drift = tileNoise(vec2(0.436*p.x,p.y),22.0);
    float ridge = tileNoise(vec2(0.23*p.x,p.y),11.0);
    float trough = 2.83*sin(3.0*u+0.51)+0.811*cos(5.0*u+0.31);
    float distanceToTrail = abs(p.x-trough);
    float field = smoothstep(0.39,4.73,distanceToTrail);
    float h = 0.249*(drift-0.34)+0.39*(crosswind-0.53);
    h += (0.37+0.73*dunes)*field*(0.121+0.23*ridge+0.207*dune);
    h += bank*(0.36+1.23*dunes)*(0.145+0.947*sq(dune)+0.692*crosswind);
    h += 0.023*sin(3.561*p.x+12.0*u+4.2*drift);
    return h;
}
// Store the local frame and the surface key once per solid.
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    float g = floor(pixel.y/12.0);
    float j = floor(pixel.y)-g*12.0;
    float seed = hashCell(ivec2(vec2(g,17.0)));
    float a = hashCell(ivec2(vec2(g,j)));
    float b = hashCell(ivec2(vec2(g,j+23.0)));
    float c = hashCell(ivec2(vec2(g,j+45.0)));
    float side = 1.0-4.0*fract(g*0.5);
    float key = a;

    float turnA = t+42.38*c;
    float yaw = 0.627*(a-0.5);
    vec3 direction = vec3(0.72*(b-0.5),1.0,0.61*(a-0.5));
    vec3 center = vec3(0.0);
    vec3 extent = vec3(1.0);
    if (g < 15.0) {
        float i = floor(g/3.0);
        vec4 vessel = kettle(i);
        float depth = wrap(vessel.z-runZ()+4.0)-4.0;
        vec4 frame = band(i);
        float phase = g-3.0*i+(j+b)/12.0;
        float swing = 0.083*sin(2.0*t+7.7*c)*lift;
        float angle = rupture(i)+(0.69*phase-1.0)*aperture(i)+swing;
        float r = vessel.w-frame.x*(0.031+0.936*a)+0.334*cos(turnA);
        vec3 local = vec3(r*sin(angle),r*cos(angle),1.89*(b-0.5)+0.21*sin(turnA));
        center = vec3(vessel.xy,depth)+fromArc(local,frame);
        direction = vec3(0.837*sin(t+c*18.1),1.0,0.537*cos(2.0*t+7.56*a));
        yaw = t+6.2*a;
        float scale = 0.017+0.243*sq(sq(c));
        extent = scale*vec3(0.73+0.31*b,0.523+0.57*a,0.127+0.069*a);
    } else {
        float k = floor((g-15.0)*0.5);
        float z = wrap(8.0*k+(j+a)*0.66666667);
        float x = side*(2.06+4.51*sq(c)+0.54*sin(5.07*k));
        float scale = 0.038+0.752*sq(sq(a));
        if (j == 0.0) {
            scale = 0.64+0.91*c;
            x = side*(2.513+1.93*b);
            z = 8.0*k+3.4+2.456*a;
        }
        if (g == 15.0 && j == 0.0) { scale = 1.62; x = -2.325; z = 3.621; }
        if (g == 16.0 && j == 0.0) { scale = 2.117; x = 3.53; z = 5.713; }
        if (j == 1.0) {
            x = side*(5.92+3.72*a);
            scale = 0.892+1.681*b;
        }
        float y = ergs(vec2(x,z))-0.023*scale;
        if (j == 0.0) { y -= 0.141*scale; }
        center = vec3(x,y,wrap(z-runZ()+4.0)-4.0);
        extent = scale*vec3(1.016,0.548,0.31);
        direction = vec3(side*(0.331+0.84*c),1.0,0.337+0.366*sin(c*3.14));
        yaw = side*(0.169+0.71*b);
        if (j == 1.0) {
            extent = scale*vec3(0.304,1.165,0.139);
            yaw = side*(0.237+0.278*b);
            direction = vec3(side*(0.251+0.301*c),1.0,0.223*sin(3.31*c));
        }
        if (g == 15.0 && j == 0.0) { yaw = 0.067; direction = vec3(0.337,1.0,0.467); }
        if (g == 16.0 && j == 0.0) { yaw = 0.192; direction = vec3(-0.441,1.0,0.57); }
    }

    vec3 axis = normalize(direction);
    vec3 right = normalize(cross(axis,vec3(sin(yaw),0.0,cos(yaw))));
    vec3 front = cross(right,axis);
    if (pixel.x < 1.0) { return vec4(center,key); }
    if (pixel.x < 2.0) { return vec4(right,extent.x); }
    if (pixel.x < 3.0) { return vec4(axis,extent.y); }
    return vec4(front,extent.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
