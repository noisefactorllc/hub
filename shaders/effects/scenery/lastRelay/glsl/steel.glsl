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
uniform sampler2D poseTex;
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

// Store world-space endpoints once. The front and rear intersections
// use the same feed, braces, maintenance deck and trailing wires.
vec3 rimPoint(float angle, float rn, vec3 hub, vec3 right, vec3 up, vec3 axis, float offset) {
    return hub+rn*(right*cos(angle)+up*sin(angle))+axis*(0.3320053*rn*rn+offset);
}
vec4 draw(vec2 pixel) {
    int d = int(pixel.y)/160;
    int id = int(pixel.y)%160;
    float t = loopTime();
    vec4 one = texelFetch(poseTex,ivec2(0,d),0);
    vec4 aim = texelFetch(poseTex,ivec2(1,d),0);
    vec4 base = texelFetch(poseTex,ivec2(3,d),0);
    vec3 axis = aim.xyz;
    vec3 right = texelFetch(poseTex,ivec2(2,d),0).xyz;
    vec3 up = cross(axis,right);
    vec3 hub = (one.xyz-base.xyz)/one.w;
    vec3 a = vec3(0.0);
    vec3 b = vec3(0.0);
    float width = 0.0097;
    float kind = 1.0;
    float pi2 = 6.28318530718;
    float f = float(id);
    float phi = pi2*(f*0.25+0.125);
    vec3 v = vec3(cos(phi),0.0,sin(phi));
    if (id<4) {
        a = rimPoint(phi,0.851,hub,right,up,axis,0.0);
        b = hub+axis*0.793;
        width = 0.0141;
    } else if (id<8) {
        a = vec3(0.0,0.773,0.0)+v*0.127;
        b = hub-axis*0.146+(right*cos(phi)+up*sin(phi))*0.173;
        width = 0.033;
    } else if (id<12) {
        a = v*0.493+vec3(0.0,0.311,0.0);
        b = v*0.119+vec3(0.0,0.711,0.0);
        width = 0.0241;
    } else if (id<32) {
        int side = (id-12)/5;
        int n = (id-12)%5;
        float theta = float(side)*1.57079633+0.231;
        vec3 edge = vec3(cos(theta),0.0,sin(theta));
        vec3 across = vec3(-edge.z,0.0,edge.x);
        vec3 deck = 0.436*edge+vec3(0.0,0.319,0.0);
        float height = 0.209;
        if (n<3) {
            a = deck+0.436*across*(float(n)-1.0);
            b = a+vec3(0.0,height,0.0);
        } else {
            deck.y += height*(0.56+0.44*float(n-3));
            a = deck-across*0.438;
            b = deck+across*0.438;
        }
        width = 0.0057;
    } else if (id<48) {
        float y = 0.036*float(id-34)-0.013;
        vec3 tr = vec3(0.974,0.0,0.229);
        vec3 p = tr*0.179+vec3(0.229,0.0,-0.974)*0.487;
        if (id<34) {
            a = p+tr*((f-32.5)*0.151);
            b = a+vec3(0.0,0.532,0.0);
        } else {
            a = p+vec3(0.0,y,0.0)-tr*0.08;
            b = a+tr*0.16;
        }
        width = 0.0053;
    } else if (id<88) {
        float k = float((id-48)/8);
        float angle = 3.469+0.591*k;
        vec3 end = rimPoint(angle,0.991,hub,right,up,axis,-0.087);
        vec3 back = hub-axis*0.247;
        if (id<64 || id>=80) {
            back = rimPoint(angle+0.531,0.991,hub,right,up,axis,-0.087);
        }
        float j = float(id%8)*0.125;
        float l = j+0.125;
        vec3 sag = vec3(0.034*cos(t+2.527*k),-0.114-0.137*hashCell(ivec2(vec2(k,13.0))),0.0);
        a = mix(back,end,j)+sag*(4.0*j*(1.0-j));
        b = mix(back,end,l)+sag*(4.0*l*(1.0-l));
        kind = 5.0;
        width = 0.00363;
    } else if (id<104) {
        float bunch = floor(float(id-88)*0.25);
        float r = hashCell(ivec2(vec2(bunch,float(d))));
        float angle = 4.093+0.446*bunch+0.091*r;
        vec3 root = rimPoint(angle,0.991,hub,right,up,axis,-0.087);
        float u = float(id%4)*0.25;
        float l = u+0.25;
        float x = 0.036*cos(t+bunch*1.37)-0.029;
        vec3 droop = vec3(x,-0.049-0.119*sq(r),0.014*r);
        a = root+droop*u+0.013*u*vec3(sin(6.13*u+bunch+t),0.0,cos(3.13*u+bunch));
        b = root+droop*l+0.013*l*vec3(sin(6.13*l+bunch+t),0.0,cos(3.13*l+bunch));
        width = 0.00213+(0.00361+0.001*r)*sq(1.0-u);
        kind = 6.0;
    } else if (id<152) {
        int j = id-104;
        float angle = float(j%24)*pi2/24.0;
        float ring = 0.541;
        if (j>=24) { ring = 0.991; }
        a = rimPoint(angle,ring,hub,right,up,axis,0.0);
        b = rimPoint(angle-0.131,ring,hub,right,up,axis,-0.087);
        width = 0.0063;
    } else if (id<156) {
        a = rimPoint(phi,0.467,hub,right,up,axis,0.0);
        b = hub+0.291*axis;
        width = 0.0087;
    } else if (id==156) {
        a = hub+axis*0.701;
        b = hub+axis*0.869;
        width = 0.041;
    } else if (id==157) {
        a = hub+axis*0.869;
        b = hub+axis*0.896;
        width = 0.0131;
        kind = 4.0;
    } else if (id==158) {
        a = hub+axis*0.896;
        b = a+axis*0.096;
        width = 0.005;
    } else {
        a = hub-axis*0.253;
        b = hub+axis*0.121;
        width = 0.191;
        kind = 7.0;
    }
    if (pixel.x<1.0) { return vec4(base.xyz+a*one.w,width*one.w); }
    return vec4(base.xyz+b*one.w,kind);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
