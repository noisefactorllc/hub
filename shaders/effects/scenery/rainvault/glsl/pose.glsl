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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float wind;
uniform float runnel;
out vec4 fragColor;

// The creek crosses the fallen shelf before bending toward the clearing.
float course(float z) {
    return 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
}

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }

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

    float row = floor(g*0.5);
    float angle = j*2.39996+seed*6.28;
    vec3 direction = vec3(0.0,1.0,0.0);
    float yaw = angle;
    vec3 extent = vec3(1.0);
    vec3 center = vec3(0.0);

    // The near redwoods have raised ribs. Each rib rolls out toward
    // the stream at the foot, emerging through the humus independently.
    float z = 5.4+g*1.36+seed*2.13;
    float x = course(z)+side*(2.29+seed*6.4);
    float radius = 0.38+0.76*hashCell(ivec2(vec2(g,33.0)));
    if (g == 0.0) { x = -3.37; z = 3.97; radius = 1.39; }
    if (g == 1.0) { x = 5.61; z = 3.71; radius = 0.61; }
    if (g == 2.0) { x = -2.19; z = 7.81; radius = 0.731; }
    if (g == 3.0) { x = 7.17; z = 8.51; radius = 0.49; }
    if (g == 4.0) { x = -0.39; z = 10.74; radius = 0.56; }
    vec3 foot = vec3(x,0.0,z);
    vec3 lean = vec3(0.081*(seed-0.39),1.0,0.063*(seed-0.5));
    direction = lean;
    center = foot+lean*6.0;
    extent = vec3(radius,19.0,radius);
    if (j > 0.0) {
        float phi = j*0.567+0.18*a;
        vec3 spoke = vec3(cos(phi),0.0,sin(phi));
        float size = radius*(0.099+0.139*a);
        float h = 2.76+7.4*sq(c);
        center = foot+spoke*radius*(0.86+0.127*b)+lean*(0.44*h);
        direction = lean-spoke*(size/h*1.39);
        extent = vec3(size,0.78*h,size*1.28);
    }

    // Tapered, twisting roots alternate between buried wood and clear air.
    if (g >= 10.0 && g < 18.0) {
        float k = floor((g-10.0)*0.5);
        float u = (j+0.5)/12.0;
        float rootX = 3.779-1.539*side;
        float rootZ = 3.8-0.12*side;
        float drop = 1.87-0.209*k+0.771*side;
        float reach = rootX-0.98-0.18*k+0.37*side;
        float bend = 0.21*sin(6.9*u+g)+0.039*sin(18.0*u+0.61*g);
        float width = (0.026+(0.233-0.036*k)*(1.0-u)*(1.0-0.36*u))*(0.89+0.18*b);
        float y = 0.66+drop*sq(1.0-u)+0.131*sin(7.1*u+g)+0.029*cos(17.0*u+g)-0.729*u;
        center = vec3(-side*(rootX-reach*u+bend),y,rootZ-u*(0.48+0.637*k));
        direction = vec3(side*(reach-1.449*cos(6.9*u+g)-0.702*cos(18.0*u+0.61*g)),2.0*drop*(u-1.0)+0.9301*cos(7.1*u+g)-0.493*sin(17.0*u+g)-0.729,-0.48-0.637*k);
        extent = vec3(width,0.093*length(direction)+width*1.72,width*1.24);
        yaw = 0.0;
        key = 1.0+seed;
    }
    // Stream cobbles group into gravel bars, with a few isolated wet crowns.
    if (g >= 18.0 && g < 28.0) {
        float reach = g-18.0;
        float d = 1.14+reach*0.71+1.36*a;
        float r = 0.061+sq(c)*0.28;
        float lateral = side*(0.48+b*1.04);
        if (j < 4.0) { lateral = 1.61*(b-0.5); r *= 0.713; }
        center = vec3(course(d)+lateral,0.013+r*(a-0.83),d);
        extent = r*vec3(1.17+0.38*b,0.46+0.26*b,0.98);
        direction = vec3(0.63*(a-0.46),1.0,0.55*(c-0.5));
        key = 3.0+a;
    }
    // Scoured rock shelves and the sprays of boulders above the waterline.
    if (g >= 28.0 && g < 32.0) {
        float d = 1.24+floor((g-28.0)*0.5)*2.7+2.18*b;
        float r = 0.07+0.321*sq(c);
        float lateral = 0.96+a*0.92;
        center = vec3(course(d)-side*lateral,0.008+0.35*r,d);
        extent = r*vec3(1.41-0.59*seed,0.57+0.43*seed,0.73+0.64*a);
        direction = vec3(a-0.46,1.0,0.55*(c-0.5));
        key = 3.0+a;
    }
    // Boughs turn at different depths above the water.
    if (g >= 32.0) {
        float u = j/11.0;
        float branch = g-32.0;
        float h = 3.219+0.51*branch+0.097*sin(u*13.1)+0.429*sin(u*4.3+branch)+0.011*cos(j*2.1);
        center = vec3(-2.46+u*3.93,h,4.08+branch*1.75+0.47*sin(u*4.0)+0.046*sin(14.0*u));
        direction = vec3(3.93,1.271*cos(u*13.1)+1.8447*cos(u*4.3+branch),1.88*cos(u*4.0)+0.644*cos(14.0*u));
        float width = 0.017+0.207*sq(1.0-u)+0.042*(1.0-u)*a;
        extent = vec3(width,0.37,width*0.89);
        yaw = 0.0;
        key = 1.6;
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
