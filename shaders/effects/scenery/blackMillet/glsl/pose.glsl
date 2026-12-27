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
uniform float ember;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float tau() { return 6.28318530718*fract(time); }
float heave(vec2 p) {
    return 0.071*sin(0.64*p.x+0.43*p.y)+0.19*smoothstep(1.67,7.32,p.y)*(0.31+sin(p.x*0.81+0.13*p.y));
}
vec3 arch(vec3 a, vec3 b, vec3 c, float u) {
    return mix(mix(a,b,u),mix(b,c,u),u);
}

// Quadratic arcs share an attachment point on the live culm. Controls
// move with a traveling gust. Heads lag the stem and droop under load.
vec4 draw(vec2 pixel) {
    float row = floor(pixel.y);
    float i = floor(row*0.25);
    int organ = int(row)%4;
    float t = tau();
    float alpha = hashCell(ivec2(vec2(i,23.0)));
    float seed = hashCell(ivec2(vec2(i,68.0)));
    float id = hashCell(ivec2(vec2(i,97.0)));
    float spin = hashCell(ivec2(vec2(i,37.0)));
    float rank = floor(i/16.0);
    float z = 1.1+0.271*(rank+alpha)+0.024*rank*rank;
    float x = ((i-16.0*rank+seed)/16.0-0.5)*(2.17*z+0.59)-0.426;
    float height = 0.643+0.43*id+0.176*spin;
    if (i<16.0) { height *= 0.589; }
    if (i==4.0) { x = -1.979; height = 1.527; z = 1.214; }
    if (i==7.0) { x = -1.213; height = 1.114; z = 0.759; }
    if (i==20.0) { x = -1.99; height = 1.473; z = 2.14; }
    if (i==5.0) { x = -1.904; height = 1.129; z = 0.972; }
    if (i==6.0) { x = -1.793; height = 1.151; z = 0.749; }
    if (i==3.0) { x = -1.859; height = 1.256; z = 1.19; }
    if (i==1.0) { x = -2.128; height = 1.658; z = 1.232; }
    if (i==19.0) { x = -2.36; height = 1.732; z = 1.919; }
    if (i==10.0) { x = -0.721; height = 1.055; z = 1.016; }
    if (i==9.0) { x = -0.848; height = 1.123; z = 1.104; }
    if (i==25.0) { x = 0.041; height = 1.37; z = 2.41; }
    if (i==43.0) { x = 0.263; height = 1.139; z = 2.344; }
    // Continue the field around the sides and behind the path. Leave a
    // clear wedge for the authored shot, including its traveling gusts.
    float bearing = 0.0;
    if (i>=240.0) {
        float arc = floor((i-240.0)/48.0);
        float slot = i-240.0-48.0*arc;
        float radial = 1.61+0.31*(arc+alpha)+0.024*arc*arc;
        float across = (slot+seed)/24.0-1.0;
        float tuft = 0.5+0.5*sin(13.43*across+0.46*arc+0.21);
        height *= 0.94+0.16*tuft;
        if (arc<2.0) { height *= 1.0+0.31*tuft; }
        float spread = 0.66+0.285/radial+acos(min(0.95,(0.99+0.66*height)*0.79/radial));
        bearing = across*(1.0+0.24*(1.0-across*across))*spread;
        x = radial*sin(bearing);
        z = -radial*cos(bearing);
    }
    float v = 2.0*t-1.43*x+0.791*z;
    float gust = wind*(0.287+0.211*sin(v)+0.043*sin(3.0*t+z+11.0*seed));
    float lean = 0.121+0.283*spin+gust;
    if (i<21.0) { lean += 0.11; }
    float thick = 0.0061+0.0049*seed;
    if (i<=7.0 || i==9.0) { thick *= 1.46; }
    vec3 root = vec3(x,heave(vec2(x,z))-0.127,z);
    vec3 elbow = root+height*vec3(0.043+0.209*lean,0.787,0.131*(seed-0.5));
    vec3 joint = root+height*vec3(lean,1.02-0.193*gust,0.303*(spin-0.5));
    vec3 a = root;
    vec3 b = elbow;
    vec3 c = joint;
    if (organ==1) {
        float under = 0.13+0.079*id+0.092*gust;
        float bow = 0.104+0.096*alpha;
        float span = 0.261+0.194*seed;
        if (i<=7.0 || i==9.0) { span += 0.171; }
        a = joint;
        b = a+height*vec3(0.39*span,bow,0.118*(spin-0.5));
        c = a+height*vec3(span,bow-under+0.047*wind*sin(v-0.7),0.234*(alpha-0.5));
        thick = height*(0.016+0.012*id);
        if (i<=7.0 || i==9.0) { thick *= 1.62; }
    }
    if (organ>=2) {
        float dir = 1.0;
        if (organ==3) { dir = -1.0; }
        float h = 0.18+0.36*hashCell(ivec2(vec2(i,float(organ))));
        float side = 0.56*(alpha-0.5);
        a = arch(root,elbow,joint,h);
        b = a+height*vec3(dir*0.233+0.109*gust,0.343+0.191*id,side*0.51);
        c = a+height*vec3(dir*(0.474+0.148*seed)+0.22*gust,0.043+0.137*spin+0.089*sin(v+dir),side);
        thick = height*(0.011+0.021*alpha);
        if (i==7.0 && organ==2) {
            a = arch(root,elbow,joint,0.627);
            b = a+vec3(0.301,0.27,0.032);
            c = a+vec3(0.873,0.061,0.159);
            thick = 0.024;
        }
        if (i==6.0 && organ==2) {
            a = arch(root,elbow,joint,0.507);
            b = a+vec3(0.44,0.41,-0.04);
            c = a+vec3(0.917,0.119,0.063);
            thick = 0.036;
        }
    }
    // Wind curls along the flanks of the path. Rotate every control
    // about its own root, keeping the leaves attached as the culm bends.
    if (i>=240.0) {
        float curl = smoothstep(0.11,1.03,abs(bearing));
        float angle = mix(0.34*(spin-0.5),0.66*sign(bearing),curl);
        vec3 along = vec3(cos(angle),0.0,sin(angle));
        vec3 side = vec3(-along.z,0.0,along.x);
        a = root+along*(a.x-root.x)+side*(a.z-root.z)+vec3(0.0,a.y-root.y,0.0);
        b = root+along*(b.x-root.x)+side*(b.z-root.z)+vec3(0.0,b.y-root.y,0.0);
        c = root+along*(c.x-root.x)+side*(c.z-root.z)+vec3(0.0,c.y-root.y,0.0);
    }
    if (pixel.x<1.0) { return vec4(a,thick); }
    if (pixel.x<2.0) { return vec4(b,seed); }
    return vec4(c,spin);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
