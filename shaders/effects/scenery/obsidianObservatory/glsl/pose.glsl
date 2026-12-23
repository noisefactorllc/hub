#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float orbit;
uniform float track;
uniform float altitude;
uniform float starlight;
uniform float lamps;
uniform float brass;
uniform float polish;
uniform float motes;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float clockPhase() { return TAU*fract(time); }
float latitude() { return 0.563+0.19*(track-0.5); }
float meridian() { return 1.023-0.493*(track-0.5); }
vec3 radial(float az) { return vec3(sin(az),0.0,cos(az)); }
vec3 tangentAt(float az) { return vec3(cos(az),0.0,-sin(az)); }

// Both the wall lining and the furniture use the same wrapped bay index.
float chartBay(float bay) {
    float k = bay-16.0*floor(bay/16.0+0.5);
    return 1.0-step(0.5,abs(abs(k)-3.0));
}

// Oriented solids in the room. The first column stores center and
// profile/material key. The next columns hold axes and half spans.
vec4 draw(vec2 pixel) {
    int id = int(pixel.y);
    int lane = id%96;
    int g = lane/24;
    float j = float(lane%24);
    float pairSide = 2.0*step(12.0,j)-1.0;
    float k = wrapMod(j,12.0);
    vec3 pc = vec3(0.0,0.38,0.0);
    vec3 up = vec3(0.0,1.0,0.0);
    vec3 along = up;
    vec3 across = vec3(1.0,0.0,0.0);
    vec3 size = vec3(0.001);
    float kind = 1.0;
    float mat = 1.0;
    if (id<96) {
        // The barrel, finder and counterpoise share the optical axis.
        float az = meridian();
        float el = latitude();
        vec3 axis = radial(az)*cos(el)+up*sin(el);
        vec3 lift = up*cos(el)-radial(az)*sin(el);
        vec3 crossbar = tangentAt(az);
        vec3 pivot = vec3(0.0,4.161,0.0);
        vec3 tube = pivot-crossbar*0.517;
        across = crossbar;
        along = axis;
        kind = 2.0;
        mat = 2.0;
        float r = 0.207;
        float len = 0.03;
        if (g==0) {
            float u = -2.31+0.246*j;
            r = 0.189+0.0032*j;
            len = 0.126;
            if (j<2.0) { r = 0.055+0.035*j; }
            if (j>=2.0 && j<4.0) { r = 0.137+0.038*(j-2.0); }
            if (j>=4.0 && j<21.0) { mat = 3.0; }
            if (j>=21.0) { r = 0.284; }
            pc = tube+axis*u;
        } else if (g==1) {
            float u = -2.411+0.524*k+0.081*pairSide;
            r = 0.211+0.0067*k;
            if (k<0.5) { r = 0.073; }
            if (k>0.5 && k<1.5) { r = 0.117; }
            if (k>1.5 && k<2.5) { r = 0.195; }
            if (k>9.5) { r = 0.305; }
            len = 0.011+0.006*pairSide;
            if (k>2.5 && k<9.5 && pairSide<0.0) { mat = 1.0; len = 0.021; };
            pc = tube+axis*u;
        } else if (g==2) {
            if (j<8.0) {
                pc = tube+lift*0.341+axis*(-1.853+0.173*j);
                r = 0.061;
                len = 0.087;
                if (j<1.0 || j>6.0) { r = 0.082; }
                if (j>0.0 && j<3.0) { mat = 3.0; }
            } else if (j<10.0) {
                along = lift;
                pc = tube+lift*0.254+axis*(-1.66+(j-8.0)*0.897);
                len = 0.096;
                r = 0.033;
            } else if (j<14.0) {
                pc = tube-lift*0.194+crossbar*0.133+axis*(-1.911+(j-10.0)*0.75);
                r = 0.031;
                len = 0.384;
            } else {
                // A skew declination shaft clears the pier and optical tube.
                along = normalize(crossbar*0.693-up*0.826+axis*0.446);
                float offset = (j-14.0)*0.192;
                len = 0.103;
                r = 0.077;
                mat = 1.0;
                if (j<16.0) { r = 0.158; }
                if (j==16.0 || j==19.0) { r = 0.109; mat = 2.0; }
                if (j==21.0 || j==22.0) { r = 0.231; mat = 2.0; len = 0.094; }
                if (j==23.0) { r = 0.092; mat = 2.0; }
                pc = pivot+offset*along;
            }
        } else {
            vec3 shaft = normalize(radial(az)*0.641+up*0.768);
            vec3 hub = pivot-0.53*shaft;
            along = shaft;
            mat = 1.0;
            pc = pivot-0.25*shaft;
            len = 0.52;
            r = 0.179;
            if (j==1.0) { pc = pivot+0.124*shaft; len = 0.077; r = 0.247; mat = 2.0; }
            if (j==2.0) { pc = pivot; len = 0.542; r = 0.144; along = crossbar; across = lift; }
            if (j==3.0) { pc = pivot-crossbar*0.229; len = 0.053; r = 0.237; along = crossbar; across = lift; }
            if (j==4.0) { pc = hub; len = 0.181; r = 0.091; mat = 2.0; }
            if (j==5.0 || j==6.0) {
                pc = hub-0.106*shaft;
                r = 0.297+0.057*(j-5.0);
                len = 0.027;
                kind = 3.0;
                mat = 2.0;
            }
            if (j>=7.0 && j<13.0) {
                float a = (j-7.0)*PI/6.0+clockPhase();
                pc = hub-0.106*shaft;
                along = crossbar*cos(a)+cross(shaft,crossbar)*sin(a);
                across = shaft;
                len = 0.34;
                r = 0.013;
                mat = 2.0;
            }
            if (j>=13.0 && j<16.0) {
                pc = pivot+axis*(0.08+0.188*(j-14.0))-crossbar*0.449;
                len = 0.068;
                along = axis;
                r = 0.268;
                if (j==14.0) { mat = 2.0; }
            }
            if (j>=16.0) {
                float a = (j-16.0)*PI*0.25;
                along = crossbar;
                across = lift;
                pc = pivot+crossbar*0.335+0.131*(lift*sin(a)+axis*cos(a));
                r = 0.027;
                len = 0.051;
                mat = 2.0;
            }
        }
        size = vec3(r,len,r);
    } else if (id<192) {
        // Cast base, stepped mouldings, fluted panels and setting dials.
        float phi = 0.354;
        vec3 face = radial(phi+PI);
        vec3 rail = tangentAt(phi);
        across = rail;
        if (g==0) {
            float y = 0.049+j*0.072;
            float r = 0.706-0.046*j;
            float len = 0.042;
            if (j==0.0) { r = 0.737; len = 0.049; }
            if (j>=5.0 && j<18.0) {
                y = 0.477+(j-5.0)*0.228;
                r = 0.459-0.007*(j-5.0);
                len = 0.115;
                if (j==11.0) { r += 0.047; }
            }
            if (j>=18.0) {
                y = 3.323+0.083*(j-18.0);
                r = 0.359+0.077*cos(1.29*(j-19.0));
                len = 0.047;
                if (j>=21.0) { r = 0.27; }
            }
            if (j==1.0 || j==4.0 || j==19.0) { mat = 3.0; }
            kind = 5.0;
            size = vec3(r,len,r);
            pc = up*y;
        } else if (g==1) {
            float a = phi+floor(j*0.33333334)*PI/4.0;
            float b = wrapMod(j,3.0);
            float y = 1.838;
            float r = 0.417;
            along = normalize(up-0.035*radial(a));
            across = tangentAt(a);
            size = vec3(0.052,1.538,0.044);
            if (b==1.0) {
                y = 0.238;
                r = 0.561;
                along = normalize(up-0.53*radial(a));
                size = vec3(0.044,0.235,0.057);
            }
            if (b==2.0) {
                y = 0.135;
                r = 0.649;
                along = up;
                kind = 2.0;
                mat = 2.0;
                size = vec3(0.026,0.053,0.026);
            }
            pc = up*y+r*radial(a);
        } else if (g==2) {
            float a = phi+0.785398163*floor(k*0.5)+0.392699082;
            float y = 1.886;
            float dy = 1.441;
            float r = 0.439;
            float shift = pairSide*0.148;
            size = vec3(0.019,dy,0.019);
            across = tangentAt(a);
            along = normalize(up-0.035*radial(a));
            if (wrapMod(k,2.0)>0.5) {
                y = 1.88+pairSide*1.296;
                r = 0.451-0.046*pairSide;
                size = vec3(0.167,0.035,0.038);
                shift = 0.0;
                mat = 3.0;
            }
            pc = up*y+radial(a)*r+shift*across;
        } else {
            float radius = 0.181-0.061*step(12.0,j);
            float angle = k*TAU/10.0+clockPhase()*pairSide;
            vec3 hub = (0.961+0.512*step(12.0,j))*up+face*(0.517-0.012*pairSide);
            pc = hub;
            along = face;
            mat = 2.0;
            kind = 3.0;
            size = vec3(radius,0.023,radius);
            if (k==1.0) { kind = 2.0; size = vec3(0.036,0.068,0.036); }
            if (k>=2.0 && k<7.0) {
                kind = 2.0;
                along = up*cos(angle)+rail*sin(angle);
                across = face;
                size = vec3(0.009,radius,0.009);
            }
            if (k>=7.0) {
                float y = 1.879+pairSide*1.45;
                pc = up*y+radial(phi+PI+0.785398163*(k-9.0))*(0.472-0.051*pairSide);
                kind = 4.0;
                size = vec3(0.022);
            }
        }
    } else if (id<480) {
        // Wind treads, turned pickets and joined segments of the banister.
        int piece = (id-192)%144;
        int layer = piece/24;
        float stepId = float(piece%24);
        float side = 2.0*step(336.0,float(id))-1.0;
        vec3 origin = vec3(side*3.531,0.0,5.371);
        float rise = 4.37/24.0;
        float sweep = TAU*1.35/24.0;
        float angle = (stepId-23.0)*sweep*side+0.586*side;
        float y = (stepId+1.0)*rise;
        vec3 radialDir = radial(angle);
        across = tangentAt(angle);
        pc = origin+0.537*radialDir+up*(y-0.035);
        size = vec3(0.17,0.035,0.494);
        if (layer==1) {
            pc = origin+up*(y-0.079);
            kind = 2.0;
            size = vec3(0.081,0.112,0.081);
        }
        if (layer==2) {
            pc = origin+0.99*radialDir+up*(y+0.414);
            kind = 2.0;
            size = vec3(0.017,0.46,0.017);
        }
        if (layer==3 || layer==4) {
            float delta = 0.5*float(layer-3);
            vec3 a = radial(angle+delta*side*sweep)*0.99+up*(y+0.861+rise*delta);
            vec3 b = radial(angle+(delta+0.5)*side*sweep)*0.99+up*(y+0.861+rise*(delta+0.5));
            pc = origin+0.5*(a+b);
            along = normalize(b-a);
            across = radialDir;
            kind = 2.0;
            size = vec3(0.027,0.5*length(b-a)+0.006,0.027);
            mat = 3.0;
        }
        if (layer==5) {
            vec3 a = radialDir*0.972+up*(y-0.085);
            vec3 b = radial(angle+side*sweep)*0.972+up*(y-0.085+rise);
            pc = origin+0.5*(a+b);
            along = normalize(b-a);
            across = radialDir;
            size = vec3(0.018,0.5*length(b-a)+0.008,0.055);
        }
    } else if (id<576) {
        int part = lane%6;
        float ang = (float(lane/6)+0.5)*(TAU/16.0);
        vec3 dir = radial(ang);
        across = tangentAt(ang);
        mat = 3.0;
        kind = 2.0;
        pc = dir*7.093+up*2.274;
        if (part==0) {
            kind = 4.0;
            mat = 4.0;
            size = vec3(0.084);
        } else if (part==1) {
            pc += up*0.103;
            size = vec3(0.078,0.029,0.078);
        } else if (part==2) {
            pc += up*0.173;
            size = vec3(0.028,0.078,0.028);
        } else if (part==3) {
            pc += dir*0.137+up*0.232;
            along = dir;
            size = vec3(0.012,0.166,0.012);
        } else if (part==4) {
            pc += dir*0.343+up*0.232;
            along = dir;
            size = vec3(0.049,0.123,0.049);
        } else {
            pc = dir*7.324+up*4.827;
            kind = 4.0;
            mat = 4.0;
            size = vec3(0.056);
        }
    } else {
        int part = (id-576)%12;
        int bay = (id-576)/12;
        float az = float(bay)*TAU/16.0;
        float side = 2.0*step(2.0,wrapMod(float(bay),4.0))-1.0;
        vec3 dir = radial(az);
        across = tangentAt(az);
        vec3 table = dir*6.702+across*0.15*side;
        pc = table+up*0.485;
        mat = 5.0;
        if (part==0) {
            size = vec3(0.079,0.48,0.079);
        } else if (part==1) {
            pc = table+up*0.052;
            size = vec3(0.221,0.054,0.207);
        } else if (part==2) {
            pc = table+up*0.152;
            size = vec3(0.122,0.064,0.122);
        } else if (part==3) {
            pc = table+up*0.924;
            size = vec3(0.174,0.069,0.171);
        } else if (part<7) {
            along = normalize(up-dir*0.463);
            pc = table+up*1.061;
            size = vec3(0.374,0.038,0.264);
            if (part>4) {
                float page = 2.0*float(part-5)-1.0;
                pc += 0.076*along+across*page*0.162;
                along = normalize(along-across*0.133*page);
                size = vec3(0.158,0.037,0.207);
                mat = 6.0;
            }
        } else {
            vec3 armillary = dir*7.796+up*1.419-across*0.721*side;
            pc = armillary;
            kind = 3.0;
            mat = 2.0;
            size = vec3(0.221,0.013,0.221);
            if (part==7) { along = dir; }
            if (part==8) { along = normalize(dir+0.74*across); }
            if (part==9) { along = normalize(up-0.53*dir); }
            if (part==10) { kind = 4.0; size = vec3(0.107); }
            if (part==11) { pc -= up*0.193; size = vec3(0.051,0.177,0.051); kind = 2.0; }
        }
        // The lecterns alternate with carved brackets and keystones.
        if (part<7 && bay!=3 && bay!=13 && bay!=5 && bay!=11) {
            float a = az+PI/16.0;
            across = tangentAt(a);
            along = up;
            kind = 1.0;
            mat = 7.0;
            pc = 7.459*radial(a)+up*0.383;
            size = vec3(0.277,0.168,0.083);
            if (part==1) {
                pc = 7.431*radial(a)+up*2.604;
                size = vec3(0.269,0.037,0.116);
            }
            if (part==2) {
                pc = 7.421*radial(a)+up*2.671;
                size = vec3(0.33,0.039,0.137);
            }
            if (part==3) {
                pc = 7.464*dir+up*3.659;
                size = vec3(0.114,0.171,0.119);
                across = tangentAt(az);
            }
            if (part==4) {
                pc = 7.207*radial(a)+up*3.694;
                size = vec3(0.039,0.491,0.054);
                along = normalize(up-0.761*radial(a));
                mat = 1.0;
            }
            if (part==5 || part==6) {
                pc = 7.419*radial(a)+up*1.482+across*(float(part)-5.5)*0.291;
                kind = 2.0;
                size = vec3(0.047,1.111,0.047);
            }
        }
        if (part>=7 && (bay%3==1 || bay==0) && chartBay(float(bay))<0.5) {
            pc = dir*7.68+across*0.75+up*0.571;
            along = up;
            kind = 2.0;
            mat = 2.0;
            size = vec3(0.018,0.539,0.018);
            if (part==8) { pc -= 1.501*across; }
            if (part>=9) {
                pc = dir*7.749+up*(1.134+float(part-9)*0.48);
                size = vec3(1.123,0.022,0.089);
                kind = 1.0;
                mat = 5.0;
            }
        }
    }
    vec3 normal = normalize(cross(across,along));
    vec3 right = cross(along,normal);
    if (pixel.x<1.0) { return vec4(pc,10.0*kind+mat); }
    if (pixel.x<2.0) { return vec4(right,size.x); }
    if (pixel.x<3.0) { return vec4(along,size.y); }
    return vec4(normal,size.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
