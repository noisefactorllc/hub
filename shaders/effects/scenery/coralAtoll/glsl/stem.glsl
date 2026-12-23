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
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
uniform sampler2D rootTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }

// Radially competing leaders bifurcate into upward-seeking branchlets.
// Cache rod centers and radii in world space. Adjacent forks share joints.
vec4 draw(vec2 pixel) {
    int i = int(floor(pixel.y));
    vec4 base = texelFetch(rootTex,ivec2(0,i),0);
    vec4 gene = texelFetch(rootTex,ivec2(1,i),0);
    float j = floor(pixel.x/2.0);
    float stem = floor(j/8.0);
    float shoot = j-8.0*stem;
    vec2 id = vec2(float(i),stem);
    float a = stem*2.39996+6.28*gene.x;
    float b = hashCell(ivec2(id+vec2(55.0)));
    vec3 spoke = vec3(cos(a),0.0,sin(a));
    vec3 fork = vec3(-spoke.z,0.0,spoke.x);
    vec3 up = vec3(-0.183*gene.w,0.86,0.0);
    float spread = sqrt((stem+0.63)/12.0);
    float h = (1.0-0.43*spread*spread)*(0.849+0.191*b);
    float brush = smoothstep(0.36,0.79,gene.z);
    float k = 1.13-0.32*brush;
    vec3 p0 = up*0.013;
    vec3 axis = spoke*spread*(0.76+0.26*b)*k;
    vec3 p1 = up*(h*0.47)+axis*0.516+fork*((b-0.5)*0.291);
    p1.y *= 0.63+0.48*b;
    vec3 p2 = up*(h*0.726)+axis*0.895+fork*(b-0.5)*0.17;
    vec3 p3 = up*h+axis+vec3(0.0,0.034+0.103*b,0.0);
    float radius = (0.056+0.029*brush)*(0.83+0.33*b);
    vec3 pointA = p0;
    vec3 pointB = p1;
    if (shoot>0.5) {
        pointA = p1;
        pointB = p2;
        radius *= 0.681;
    }
    if (shoot>1.5) {
        pointA = p2;
        pointB = p3;
        radius *= 0.77;
    }
    if (shoot>2.5) {
        float f = hashCell(ivec2(vec2(j,float(i)+33.0)));
        float u = 1.0-4.0*fract(shoot*0.5);
        // Buds start at staggered heights on each fork.
        float rank = shoot-3.0;
        float e = 0.14+0.33*rank+0.19*f;
        pointA = mix(p1,p2,min(e,1.0))+max(0.0,e-1.0)*(p3-p2);
        vec3 shootDir = fork*(0.09+0.083*f)*u*k+spoke*(0.071+0.131*(b-0.23));
        pointB = pointA+shootDir+up*(0.114+0.122*f)+vec3(0.0,0.034+0.061*b,0.0);
        radius *= 0.61+0.27*f;
    }
    if (gene.z>=0.235 && gene.z<0.394) {
        // A massive coral grows outward in fused domes from a single head.
        pointA = vec3(0.0,0.041,0.0);
        pointB = pointA+spoke*spread*0.514;
        pointB.y = 0.23+0.361*sqrt(1.0-spread*spread)+0.093*b;
        radius = 0.177+0.111*b;
        if (stem<1.5) {
            pointB=vec3(0.0,0.331,0.0);
            radius=0.503;
        }
    }
    if (gene.z<0.235) {
        // Use tilted oblate lobes around a shared stalk.
        float q = 0.92+0.079*b+0.113*cos(a+gene.x*6.28);
        // Seat the radial lobes in a common plate over the stem.
        pointA = up*0.67;
        pointB = pointA+spoke*(0.279+0.169*b)*q;
        pointB.y += 0.044*b+0.012+0.011*spoke.x;
        if (stem>=6.0) {
            pointB = pointA+spoke*(0.317+0.174*b);
            pointB.y -= 0.119-0.022*b+0.018*spoke.z;
        }
        if (stem>=6.0 && stem<7.0) {
            pointB=pointA-vec3(0.0,0.112,0.0);
        }
        if (stem>=6.0) { pointB += vec3(0.217*gene.w,0.0,-0.091); }
        radius = 0.268+0.143*b;
        if (stem>6.5) { radius *= 1.13; }
        if (stem>=6.0 && stem<7.0) { radius = 0.596; }
        if (stem<1.5) {
            pointB = pointA;
            radius = 0.513;
        }
        if (stem<0.5) {
            pointA = vec3(0.0);
            radius = 0.153;
        }
    }
    if (gene.z<0.235 && stem>=1.5) {
        vec2 tilt = (gene.xy-vec2(0.5))*0.243;
        pointB.y += dot(pointB.xz-pointA.xz,tilt);
    }
    // A ring of fused limestone heads, rooted below the measured shelf.
    if (stem<0.5 && (gene.z>=0.235 || shoot>0.5)) {
        float angle = shoot*2.39996+gene.x*6.28;
        float f = hashCell(ivec2(vec2(shoot,float(i)+81.0)));
        vec3 outDir = vec3(cos(angle),0.0,sin(angle));
        float shelf = 0.31+0.151*f;
        pointA = outDir*(shelf*0.47)+vec3(0.0,-0.192,0.0);
        pointB = outDir*shelf+vec3(0.0,0.039+0.111*f,0.0);
        radius = 0.161+0.13*(1.0-f)+0.021*b;
        if (shoot<0.5) {
            pointA = vec3(0.0,-0.41,0.0);
            pointB = vec3(0.0,0.19,0.0);
            radius = 0.31;
        }
    }
    if (int(pixel.x)%2==0) { return vec4(base.xyz+pointA*base.w,radius*base.w); }
    return vec4(base.xyz+pointB*base.w,(1.0+shoot)/8.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
