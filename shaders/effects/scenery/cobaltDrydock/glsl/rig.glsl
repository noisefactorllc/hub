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

float cycle() { return fract(time)*6.28318530718; }
// The inboard ends of the shores and the shell use this same quadratic section.
float spacing(float i) { return 7.117+4.611*i; }
vec3 lamp(float i) { return vec3(-3.611,4.731,spacing(i*2.0)+0.411); }

// Build the wirework once for both the direct and mirrored camera.
vec4 draw(vec2 pixel) {
    int i = int(pixel.x);
    float k = float(i);
    int groupId = int(pixel.y)/2;
    float g = float(groupId);
    float v = floor(pixel.y)-2.0*g;
    float t = cycle();
    vec3 p = vec3(0.0);
    float r = 0.0;
    // The last half of the ladder atlas wraps around the nearest
    // ladder, with the upright rails meeting the hoops at their joints.
    if (groupId==3 && i>=40) {
        float h = k-40.0;
        float row = floor(h/7.0);
        float arc = h-7.0*row+v;
        r = 0.019;
        if (h>=35.0) {
            arc = h-34.0;
            row = 4.0*v;
            r = 0.013;
        }
        float az = 3.14159265*arc/7.0;
        p = vec3(-3.891+0.493*sin(az),1.351+1.107*row,lamp(0.0).z+1.0065-0.2455*cos(az));
    } else if (groupId<4) {
        float bay = 2.0*g+floor(k/40.0);
        float z = lamp(bay).z;
        float j = k-40.0*floor(k/40.0);
        if (j<22.0) {
            p = vec3(-3.891,0.251+0.279*j,z+0.761+0.491*v);
            r = 0.021;
        } else if (j<29.0) {
            p = vec3(-5.491,6.141+1.171*v,z+1.317*(j-25.0));
            r = 0.044;
        } else if (j<31.0) {
            p = vec3(-3.891-1.871*v,5.971,z+0.761+0.491*(j-29.0));
            r = 0.051;
        } else if (j<36.0) {
            float u = (j-31.0+v)/5.0;
            p = vec3(-5.511,7.831-0.571*sin(u*3.14159265),z-4.611+9.222*u);
            r = 0.019;
        } else {
            p = vec3(-5.511,6.031+1.81*v,z-4.611);
            r = 0.039;
        }
    } else if (groupId<10) {
        float id = floor((g-4.0)*0.5);
        float z = 18.311+17.719*id;
        vec3 root = vec3(-6.39,6.13,z);
        vec3 bearing = vec3(-6.39,9.731+1.317*id,z);
        float sway = 0.071*sin(t+id*2.11);
        vec3 tip = bearing+vec3(5.21+1.171*id,2.171+0.511*cos(2.0*t+id),-0.71+0.611*sin(t+id));
        if (groupId%2==0) {
            float tier = floor(k/16.0);
            float limb = floor(k/4.0)-4.0*tier;
            float az = float(i%4)*1.57079632679;
            float angle = az;
            float u = (tier+v)/5.0;
            if (limb==1.0) { angle += v*1.57079632679; }
            if (limb==2.0) { angle -= v*1.57079632679; }
            if (limb==3.0) { angle += v*1.57079632679; u = (tier+1.0)/5.0; }
            p = mix(root,bearing,u)+vec3(cos(angle),0.0,sin(angle))*(1.011-0.411*u);
            r = 0.047;
            if (limb==0.0) { r = 0.111; }
        } else if (i<72) {
            float u = (floor(k/6.0)+v)/12.0;
            float off = float(i%6);
            float az = 2.09439510239*off;
            if (off>2.5) { az += v*2.09439510239; }
            float w = 0.511-0.357*u;
            p = mix(bearing,tip,u)+vec3(-0.31*sin(az),sin(az),cos(az))*w;
            r = 0.031;
            if (off<2.5) { r = 0.051; }
        } else {
            vec3 hook = tip+vec3(sway,-1.737-0.431*sin(t+id),0.0);
            if (i<74) {
                p = mix(tip,hook,v)+vec3(0.041*(k-72.5)*(1.0-v),0.0,0.0);
                r = 0.011;
            } else if (i<76) {
                vec3 mast = bearing+vec3(-0.41,2.871,0.0);
                p = mix(bearing,mast,v);
                if (i==75) { p = mix(mast,tip,v); }
                r = 0.031;
            } else {
                float angle = (k-76.0+v)*1.517;
                p = hook+vec3(-0.091*sin(angle),0.091*(cos(angle)-1.0),0.0);
                r = 0.049;
            }
        }
    } else {
        // Lay each link along the previous link's tangent. The chain
        // wraps around the bitt before turning toward the camera.
        float link = (g-10.0)*5.0+floor(k/16.0);
        float phi = float(i%16)*0.392699081699+v*0.392699081699;
        vec2 xy = vec2(-1.911,3.811)+vec2(0.641,0.359);
        float az = 0.493;
        for (int j = 0; j<29; j++) {
            if (float(j)>=link) { break; }
            float h = float(j);
            az = 0.493+0.229*min(h,20.0)-1.87*smoothstep(20.0,27.0,h)+0.093*sin(1.127*h);
            xy += 0.166*vec2(-sin(az),cos(az));
        }
        az += 0.117-0.313*smoothstep(20.0,24.0,link);
        vec3 across = vec3(cos(az),0.0,sin(az));
        vec3 along = vec3(-across.z,0.0,across.x);
        float twist = 0.479+0.189*sin(link*0.731)+1.57*float(int(link)%2);
        vec3 crossway = cos(twist)*across+vec3(0.0,sin(twist),0.0);
        vec3 origin = vec3(xy.x,0.024+0.067*abs(sin(twist)),xy.y);
        p = origin+0.121*along*cos(phi)+0.067*crossway*sin(phi);
        r = 0.024;
    }
    return vec4(p,r);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
