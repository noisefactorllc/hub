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
uniform float wind;
uniform float ember;
uniform sampler2D fieldTex;
uniform sampler2D lobesTex;
out vec4 fragColor;

float tau() { return 6.28318530718*fract(time); }

float cloudNoise(vec3 p) {
    vec3 f = fract(p);
    f = f*f*(vec3(3.0)-2.0*f);
    vec2 cell = floor(p.xy)+floor(p.z)*vec2(17.0,7.0);
    cell -= vec2(128.0,16.0)*floor(cell/vec2(128.0,16.0));
    ivec2 i = ivec2(cell);
    vec2 a = mix(texelFetch(fieldTex,i,0).xy,texelFetch(fieldTex,i+ivec2(1,0),0).xy,f.x);
    vec2 b = mix(texelFetch(fieldTex,i+ivec2(0,1),0).xy,texelFetch(fieldTex,i+ivec2(1),0).xy,f.x);
    vec2 pair = mix(a,b,f.y);
    return mix(pair.x,pair.y,f.z);
}

// Wind shears the plume to the right. The atlas follows that shear to
// keep samples concentrated in the active region above the fire line.
vec3 voxel(vec2 pixel) {
    ivec2 ij = ivec2(pixel)/128;
    float z = (float(ij.x+ij.y*8)+0.5)/64.0;
    vec2 uv = pixel/128.0-vec2(ij);
    return vec3((uv.x-0.5)*0.85,uv.y*0.75,(z-0.5)*0.768);
}

vec4 draw(vec2 pixel) {
    vec3 local = voxel(pixel);
    float h = local.y;
    float t = tau();
    float phase = fract(time);
    float scale = 0.147+h;
    float x = local.x-0.013*sin(15.0*h+t)-0.008*sin(28.0*h-2.0*t);
    float r = length(vec2(x,local.z)*vec2(0.87,1.16));
    float width = 0.075+0.444*h;
    if (r/width>=1.71 || h>=0.741) { return vec4(0.0); }
    float cycle = 4.53*log(scale/0.143)-3.0*phase;
    int row = int(floor(cycle))+6;
    float mass = -2.0;
    // Billows grow and curl about a drifting core. Smaller vortices
    // roll under the outer edge as the plume entrains clear air.
    vec3 flow = vec3(x,scale,local.z);
    for (int j = -1; j<=2; j++) {
        vec4 lobe = texelFetch(lobesTex,ivec2(row+j,0),0);
        vec3 q = (flow-lobe.xyz)*lobe.w;
        vec3 tip = texelFetch(lobesTex,ivec2(row+j,1),0).xyz;
        float center = 0.363-length(q*vec3(0.939,1.06,1.139));
        float hood = 0.256-length(q-1.17*tip);
        float curl = 0.187-length(q-tip*vec3(-1.277,0.41,1.295)-vec3(0.0,0.088,-0.093));
        float shoulder = 0.159-length(q-tip*vec3(0.68,-0.63,1.43)-vec3(0.137,0.127,-0.057));
        float flank = 0.178-length(q-tip*vec3(-0.84,0.57,1.42)-vec3(-0.138,0.11,-0.041));
        float d = max(max(center,max(hood,curl)),max(shoulder,flank));
        // Remove a lobe only after its contribution has gone to zero.
        float edge = abs(float(j)-fract(cycle));
        mass = max(mass,d-smoothstep(1.43,2.0,edge)*0.72);
    }
    // Even with every noise sample at its maximum, the fringe adds
    // less than 0.175. Empty voxels cannot scatter or cast shadows.
    if (mass+0.175+0.119*veil-0.069 < -0.004) { return vec4(0.0); }
    vec3 q = vec3(14.72*x+6.0*h,16.0*h-16.0*phase,16.61*local.z);
    float roll = cloudNoise(q+vec3(1.3,0.414,9.9));
    float cap = cloudNoise(q+vec3(0.71*roll));
    vec3 w = 2.0*q+vec3(1.39*cap,1.74*roll,0.41+1.43*cap);
    float a = cloudNoise(w);
    float b = cloudNoise(2.0*w+vec3(1.13*a));
    float c = cloudNoise(4.0*w+vec3(2.41*b));
    float fringe = 0.143*(cap-0.52)+0.113*(a-0.49)+0.058*(b-0.51)+0.036*(c-0.46);
    float plume = mass+fringe+0.119*veil-0.069;
    float envelope = (1.0-smoothstep(1.13,1.71,r/width))*smoothstep(0.001,0.054,h);
    envelope *= 1.0-smoothstep(0.319,0.382,max(abs(local.z),abs(local.x)*0.849));
    envelope *= 1.0-smoothstep(0.639,0.741,h);
    float d = smoothstep(-0.004,0.076,plume)*envelope;
    float charred = 0.263+0.441*cap+0.132*a+0.086*c;
    return vec4(d,charred,fringe,plume);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
