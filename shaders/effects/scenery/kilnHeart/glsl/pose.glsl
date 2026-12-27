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
uniform float incline;
uniform float lift;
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

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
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

float turnTime() { return fract(time)*6.28318530718; }
float bell(float a) { return exp(-a*a); }
float sideOf(float x) { return 2.0*step(0.0,x)-1.0; }
float reciprocal(float x) { return sideOf(x)/max(0.00000001,abs(x)); }
vec3 inverseRay(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.00000001));
}
vec3 camera() {
    return vec3(2.717*(travel-0.5),2.719+0.93*(altitude-0.5),2.19*(approach-0.5));
}
vec3 sun() { return vec3(-0.213,1.0,0.171); }
vec2 projectSun(vec3 p) {
    return (p.xz-p.y*sun().xz-vec2(0.0,14.31))/12.0;
}
// The tilt frame carries the tooth roots, heated rims, suspension
// and discharge nozzles. Only the rim and teeth turn in this frame.
float wheelR(float k) { return 1.817+1.907*k; }
float wheelA(float k) {
    return (incline-0.51)*(0.173-0.049*k)*cos(2.91*k)+0.023*sin(turnTime()+k*2.1);
}
float spin(float k) {
    float t = turnTime();
    return t*(1.0-4.0*fract(0.5*k))+0.079*sin(3.0*t+k)+0.191*k;
}
float gauge(float k) { return 0.193+0.061*k; }
vec3 wheel(float k) {
    return vec3(0.0,5.371+1.373*k+0.719*(lift-0.5),14.31);
}
vec3 axial(float k) {
    float a = wheelA(k);
    return vec3(0.0,cos(a),sin(a));
}
vec3 radiusAxis(float k, float theta) {
    float a = wheelA(k);
    return vec3(cos(theta),-sin(theta)*sin(a),sin(theta)*cos(a));
}
// Each row is a local orthonormal frame, three half-extents and a
// material index. Axial components store the journal radius in xz.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    float t = turnTime();
    vec3 p = vec3(0.0);
    vec3 y = vec3(0.0,1.0,0.0);
    vec3 x = vec3(1.0,0.0,0.0);
    vec3 e = vec3(0.0);
    float key = 5.0;
    if (i<240) {
        float k = step(40.0,float(i))+step(120.0,float(i));
        float count = 40.0*(k+1.0);
        float a = 6.28318530718*(float(i)-20.0*k*(k+1.0))/count+spin(k);
        x = radiusAxis(k,a);
        vec3 up = axial(k);
        vec3 tangent = cross(x,up);
        float rake = 0.597*(1.0-4.0*fract(k*0.5));
        y = up*cos(rake)+tangent*sin(rake);
        float r = wheelR(k);
        p = wheel(k)+(r+0.039)*x+0.057*up;
        e = vec3(0.197,1.179*gauge(k),1.831*r/count);
        key = k;
    } else if (i<360) {
        int unit = (i-240)/8;
        int j = (i-240)%8;
        float k = float(unit/5);
        float a = -1.571+float(unit%5)*1.256637061+0.173*(k-2.0);
        float r = wheelR(k)+0.449;
        x = radiusAxis(k,a);
        y = axial(k);
        vec3 tangent = cross(x,y);
        vec3 foot = wheel(k)+r*x;
        if (j==0) {
            p = foot+y*4.711;
            e = vec3(0.117,4.617,0.117);
            key = 21.0;
        } else if (j==1) {
            p = foot+y*0.411;
            e = vec3(0.181,0.577,0.191);
        } else if (j<4) {
            float side = 2.0*float(j)-5.0;
            p = foot+tangent*(0.199*side);
            e = vec3(0.171,0.427,0.047);
            key = 9.0;
        } else if (j<6) {
            p = foot+y*(0.519*float(j-4)-0.257);
            e = vec3(0.157,0.289,0.157);
            y = tangent;
            key = 22.0;
        } else if (j==6) {
            p = foot-0.237*x-y*(gauge(k)+0.187);
            e = vec3(0.391,0.071,0.171);
        } else {
            p = foot-0.41*x-y*(gauge(k)+0.281);
            e = vec3(0.111,0.171,0.111);
            key = 23.0;
        }
    } else if (i<520) {
        // Paired reduction drives, flanged shells and service lines.
        float side = 2.0*float((i-360)/80)-1.0;
        int j = (i-360)%80;
        float k = float(j);
        vec3 hub = vec3(side*6.71,3.451,9.91);
        y = vec3(-side,0.0,0.0);
        x = vec3(0.0,1.0,0.0);
        if (j<12) {
            float radius = 1.437;
            float shift = 0.0;
            float span = 0.871;
            if (j==1) { radius = 1.531; span = 0.091; shift = -0.63; }
            if (j==2) { radius = 1.517; span = 0.117; shift = 0.771; }
            if (j==3) { radius = 1.171; span = 0.161; shift = 1.013; }
            if (j==4) { radius = 0.971; span = 0.211; shift = 1.317; }
            if (j==5) { radius = 1.071; span = 0.071; shift = 1.391; }
            if (j==6) { radius = 0.711; span = 0.177; shift = 1.631; }
            if (j==7) { radius = 0.871; span = 0.047; shift = 1.719; }
            if (j==8) { radius = 0.481; span = 0.191; shift = 1.911; }
            if (j==9) { radius = 0.271; span = 0.231; shift = 2.231; }
            if (j==10) { radius = 0.337; span = 0.051; shift = 2.371; }
            if (j==11) { radius = 0.141; span = 0.071; shift = 2.487; }
            p = hub+shift*y;
            e = vec3(radius,span,radius);
            key = 21.0+float(j%3);
        } else if (j<44) {
            float r = 1.331;
            float h = 0.923;
            float size = 0.073;
            float angle = (k-12.0)*0.39269908;
            if (j>=28) { r = 0.787; h = 1.789; size = 0.053; angle += t; }
            p = hub+y*h+vec3(0.0,cos(angle),sin(angle))*r;
            e = vec3(size,0.079,size);
            key = 24.0;
        } else if (j<60) {
            float angle = (k-44.0)*0.39269908;
            x = vec3(0.0,cos(angle),sin(angle));
            p = hub+x*1.437;
            e = vec3(0.059,0.649,0.109);
            key = 8.0;
        } else if (j<76) {
            float index = floor((k-60.0)/2.0);
            vec3 pipe = hub+y*(1.111+index*0.131)+vec3(0.0,-0.97,-0.319-0.097*index);
            e = vec3(0.051,1.387,0.051);
            if (j%2==0) {
                p = pipe+vec3(0.0,-1.281,0.0);
                x = vec3(1.0,0.0,0.0);
                y = vec3(0.0,1.0,0.0);
            } else {
                p = pipe-0.681*y;
                e.y = 0.739;
            }
            key = 21.0;
        } else {
            float a = (k-76.0)*1.571+0.79;
            p = hub+vec3(0.0,cos(a),sin(a))*1.479+1.019*y;
            e = vec3(0.051,0.103,0.051);
            key = 6.0;
        }
    } else if (i<800) {
        float side = 2.0*float((i-520)/140)-1.0;
        float bay = float(((i-520)/14)%5);
        float upper = float(((i-520)/70)%2);
        int j = (i-520)%14;
        float k = float(j);
        vec3 deck = vec3(side*7.39,1.511+upper*5.471,6.691+4.311*bay);
        if (j==0) {
            p = deck;
            e = vec3(1.173,0.119,2.157);
            key = 8.0;
        } else if (j<6) {
            p = deck+vec3(-side*1.147,0.541,(k-3.0)*0.861);
            e = vec3(0.031,0.437,0.031);
            key = 7.0;
        } else if (j<8) {
            p = deck+vec3(-side*1.147,0.521+0.427*(k-6.0),0.0);
            e = vec3(0.027,0.027,2.157);
            key = 7.0;
        } else if (j==8) {
            p = deck+vec3(-side*0.93,1.411,1.151);
            e = vec3(0.059,0.063,0.073);
            key = 6.0;
        } else if (j==9) {
            p = deck+vec3(-side*0.93,0.733,1.151);
            e = vec3(0.031,0.699,0.031);
        } else if (j<12) {
            p = deck+vec3(-side*0.311,-0.619,(k-10.5)*2.31);
            y = normalize(vec3(side*0.97,-1.0,0.0));
            x = vec3(y.y,-y.x,0.0);
            e = vec3(0.069,0.873,0.087);
        } else {
            p = deck+vec3(-side*(k-12.0),-0.193,0.0);
            e = vec3(0.093,0.079,2.157);
            key = 9.0;
        }
    } else if (i<960) {
        int j = (i-800)%10;
        float k = float(j);
        float side = 2.0*float((i-800)/80)-1.0;
        float z = 5.71+float(((i-800)/10)%8)*3.311;
        if (j==0) {
            p = vec3(9.31*side,6.731,z);
            e = vec3(0.791,7.31,1.657);
        } else if (j<4) {
            p = vec3((7.93+0.211*abs(k-2.0))*side,6.831,z+0.361*(k-2.0));
            e = vec3(0.27,7.337,0.19);
            key = 8.0;
        } else if (j<8) {
            p = vec3((7.71+0.137*(k-4.0))*side,6.919,z-1.371+0.33*(k-4.0));
            e = vec3(0.119,7.311,0.119);
            key = 23.0;
        } else if (j==8) {
            p = vec3(7.531*side,11.731,z);
            e = vec3(0.271,0.17,0.127);
            key = 6.0;
        } else {
            p = vec3(4.19*side,13.77,z);
            e = vec3(4.531,0.291,0.331);
        }
    } else {
        int j = (i-960)%80;
        float k = float(j);
        float side = 2.0*float((i-960)/80)-1.0;
        vec3 foot = vec3(side*3.731,0.011,9.991);
        vec3 top = vec3(side*5.171,1.573,8.871);
        vec3 rise = top-foot;
        vec3 lateral = normalize(vec3(1.121*side,0.0,1.441));
        if (j<12) {
            p = mix(foot,top,k/11.0);
            x = lateral;
            e = vec3(0.391,0.043,0.091);
            key = 9.0;
        } else if (j<28) {
            float span = 2.0*float((j-12)/8)-1.0;
            int n = (j-12)%8;
            if (n<5) {
                p = mix(foot,top,0.25*float(n))+0.369*span*lateral+vec3(0.0,0.371,0.0);
                e = vec3(0.021,0.391,0.021);
            } else {
                p = mix(foot,top,0.5)+0.369*span*lateral+vec3(0.0,-0.059+0.391*float(n-5),0.0);
                y = normalize(rise);
                x = normalize(cross(y,vec3(0.0,1.0,0.0)));
                e = vec3(0.029,1.211,0.029);
            }
            key = 7.0;
        } else if (j==28) {
            p = vec3(6.379*side,1.519,8.331);
            e = vec3(1.491,0.111,1.071);
            key = 9.0;
        } else if (j<40) {
            if (j<37) {
                p = vec3(side*(4.911+0.417*(k-29.0)),2.059,7.291);
                e = vec3(0.023,0.47,0.023);
            } else {
                p = vec3(side*6.379,1.761+0.377*(k-37.0),7.291);
                e = vec3(1.491,0.027,0.027);
            }
            key = 7.0;
        } else if (j<48) {
            float left = 2.0*float(j%2)-1.0;
            float end = 2.0*float((j/2)%2)-1.0;
            p = vec3(side*(6.671+left*0.671),0.711,8.331+0.831*end);
            e = vec3(0.141,0.743,0.119);
            if (j>=44) {
                p.y = 1.811;
                e = vec3(0.197,0.217,0.177);
            }
        } else if (j<64) {
            float u = float(j-48);
            float angle = u*0.39269908+0.117;
            x = vec3(side,0.0,0.0);
            y = vec3(0.0,cos(angle),sin(angle));
            p = vec3(5.479*side,3.451,9.91)+1.171*y;
            e = vec3(0.229,0.213,0.041);
            key = 8.0;
        } else if (j<76) {
            float u = float(j-64);
            float r = 0.66+0.091*cos(3.111*k);
            p = vec3(side*(4.871+0.091*u),3.451-r,9.31-0.091*u);
            e = vec3(0.061,0.571,0.061);
            key = 21.0;
        } else if (j<78) {
            p = vec3(4.921*side,2.077,7.291);
            if (j==76) { e = vec3(0.061,0.599,0.063); }
            else { p.y = 2.671; e = vec3(0.063,0.051,0.061); key = 6.0; }
        } else {
            p = vec3(5.311*side,1.291,9.91+0.391*(k-78.0));
            e = vec3(0.231,1.319,0.221);
            key = 8.0;
        }
    }
    if (pixel.x<1.0) { return vec4(p,key); }
    if (pixel.x<2.0) { return vec4(x,e.x); }
    if (pixel.x<3.0) { return vec4(y,e.y); }
    return vec4(cross(x,y),e.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
