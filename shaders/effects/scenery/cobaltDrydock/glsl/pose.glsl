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
uniform float weathering;
uniform float rain;
uniform float focus;
uniform float lamps;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}



float sq(float a) { return a*a; }


// The inboard ends of the shores and the shell use this same quadratic section.
float skin(float y, float z) { return 0.657+0.041*sq(y-7.919)+0.00141*sq(z-22.51); }
float spacing(float i) { return 7.117+4.611*i; }
vec3 lamp(float i) { return vec3(-3.611,4.731,spacing(i*2.0)+0.411); }
// Store the local frame and the surface key once per solid.
vec4 draw(vec2 pixel) {
    float g = floor(pixel.y/12.0);
    float j = floor(pixel.y)-g*12.0;
    if (pixel.y>=156.0) {
        g = 13.0+floor((pixel.y-156.0)/8.0);
        j = floor(pixel.y)-156.0-(g-13.0)*8.0;
    }
    float seed = hashCell(ivec2(vec2(g,17.0)));
    float a = hashCell(ivec2(vec2(g,j)));
    float key = 1.0;
    vec3 center = vec3(0.0);
    vec3 direction = vec3(0.0,1.0,0.0);
    float yaw = 0.0;
    vec3 extent = vec3(0.0);
    if (g<13.0) {
        float z = spacing(g);
        float h = 4.897+0.157*cos(2.117*g);
        vec3 anchor = vec3(-2.917,0.151,z);
        vec3 shoe = vec3(skin(h,z)+0.157,h,z);
        vec3 base = vec3(-1.817,0.189,z);
        vec3 brace = mix(anchor,shoe,0.369);
        if (j<2.0) {
            vec3 p = mix(anchor,base,j);
            vec3 q = mix(shoe,brace,j);
            direction = q-p;
            center = (q+p)*0.5;
            extent = vec3(0.181-0.071*j,length(direction)*0.5,0.173-0.041*j);
        } else if (j==2.0) {
            center = shoe-vec3(0.091,0.0,0.0);
            direction = vec3(0.082*(h-7.919),1.0,0.0);
            extent = vec3(0.107,0.379,0.291);
            key = 2.0;
        } else if (j==3.0) {
            center = vec3(-2.331,0.083,z);
            extent = vec3(1.037,0.091,0.527);
            key = 2.0;
        } else if (j==4.0) {
            center = anchor+vec3(0.119,0.221,0.0);
            extent = vec3(0.323,0.261,0.241);
            direction = vec3(0.29,1.0,0.0);
            key = 2.0;
        } else if (j==5.0) {
            center = base;
            extent = vec3(0.27,0.19,0.269);
            key = 2.0;
        } else if (j<11.0) {
            // Cross-laid keel blocks follow the curved lower hull.
            float tier = j-6.0;
            float y = 0.149+0.297*tier;
            float x = skin(y,z);
            float along = 2.0*fract(tier*0.5);
            center = vec3(x-0.207+0.103*(a-0.5)+0.153*(seed-0.5),y,z+0.179*(a-0.5));
            extent = vec3(0.783-0.061*tier-0.213*along,0.151,0.39+0.137*along);
            yaw = (a-0.5)*0.079;
            key = 5.0;
        } else {
            // Seat the iron shoe in the matching curve.
            float y = 1.587;
            center = vec3(skin(y,z)-0.087,y,z);
            direction = vec3(0.082*(y-7.919),1.0,0.0);
            extent = vec3(0.137,0.263,0.297);
            key = 2.0;
        }
    } else if (g==13.0) {
        center = vec3(-5.041-0.371*min(3.0,j)-0.051*j,0.361+0.791*j,27.0);
        extent = vec3(0.981,0.411,39.0);
        key = 3.0;
    } else if (g==14.0) {
        float rail = floor(j/4.0);
        float stepId = j-rail*4.0;
        center = vec3(0.211+1.297*rail,0.013+0.019*stepId,27.0);
        extent = vec3(0.023+0.007*sq(stepId-1.5),0.018,39.0);
        key = 2.0;
    } else if (g<22.0) {
        float z = spacing((g-15.0)*2.0)+0.411;
        vec3 light = lamp(g-15.0);
        if (j==0.0) {
            center = light+vec3(-1.071,0.191,0.0);
            extent = vec3(1.231,0.051,0.047);
        } else if (j==1.0) {
            center = light+vec3(0.0,0.11,0.0);
            extent = vec3(0.199,0.089,0.173);
        } else if (j==2.0) {
            center = light;
            extent = vec3(0.139,0.077,0.117);
            key = 4.0;
        } else if (j<5.0) {
            center = vec3(-3.891,3.141,z+0.761+(j-3.0)*0.491);
            extent = vec3(0.041,3.141,0.037);
        } else {
            center = vec3(-5.491,6.347+(j-5.0)*0.461,z);
            extent = vec3(0.039,0.041,4.613);
        }
        if (key<3.0) { key=2.0; }
    } else if (g==25.0) {
        // The mitre gate and its iron cap sit beyond the last prop.
        key = 2.0;
        center = vec3(-3.781+1.26*j,0.597+0.051*a,70.0+0.61*abs(j-3.5));
        extent = vec3(0.607,0.667,0.41);
        if (j==7.0) {
            center = vec3(0.0,1.291,70.9);
            extent = vec3(5.231,0.073,1.117);
        }
    } else if (g==26.0) {
        key = 2.0;
        center = vec3(-3.991+2.311*j,4.571,75.7+2.431*a);
        extent = vec3(0.097,4.571,0.089);
        if (j==4.0) {
            center = vec3(0.0,8.831,76.9);
            extent = vec3(4.911,0.217,1.231);
        } else if (j>4.0) {
            key = 4.0;
            center = vec3(-3.071+2.39*(j-5.0),1.439,70.0);
            extent = vec3(0.121,0.151,0.127);
        }
    } else {
        float id = g-22.0;
        vec3 origin = vec3(-6.39,9.731+1.317*id,18.311+17.719*id);
        center = origin+vec3(0.0,0.211,0.0);
        extent = vec3(0.891,0.751,0.931);
        key = 2.0;
        if (j==1.0) {
            center = origin+vec3(0.0,-0.539,0.0);
            extent = vec3(1.191,0.081,1.231);
        }
        if (j==2.0) {
            center = origin+vec3(0.0,1.019,0.0);
            extent = vec3(1.031,0.109,1.131);
        }
        if (j>2.0) {
            key = 4.0;
            center = origin+vec3(-0.621+0.31*(j-3.0),0.519,-0.933);
            extent = vec3(0.119,0.211,0.039);
        }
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
