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
uniform float shutter;
uniform float lamps;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

bool moved;
float viewShift;
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }

float gradeSign;
float stair(float i) { return gradeSign*0.136*max(0.0,i-9.0); }
float bend(float i) { return 0.071*i+0.693*sin(i*0.21-2.013)+0.449; }

vec4 draw(vec2 pixel) {
    moved = rigChanged();
    viewShift = leaving();
    float g = floor(pixel.y/96.0);
    float j = floor(pixel.y)-g*96.0;
    gradeSign = 1.0;
    float salt = 0.0;
    if (g >= 10.0) {
        g -= 10.0;
        if (!moved || g==2.0 || g==9.0) { return vec4(0.0); }
        gradeSign = -1.0;
        salt = 960.0;
    }
    float a = hashCell(ivec2(vec2(j+salt,g)));
    float b = hashCell(ivec2(vec2(j+311.0+salt,g)));
    float c = hashCell(ivec2(vec2(j+127.0+salt,g)));
    float t = 6.28318530718*fract(time);
    vec3 center = vec3(0.0);
    vec3 extent = vec3(1.0);
    vec3 direction = vec3(0.0,1.0,0.0);
    float yaw = 0.0;
    float key = 0.0;
    // Offset nosings keep the landing in front of the climbing street.
    if (g==0.0) {
        float i = j;
        if (i>=48.0) { i = 2.0*floor((i-48.0)*0.5)+0.5; }
        float z = 0.452*i;
        float x = bend(i);
        float y = stair(i);
        float lean = (bend(i+1.0)-bend(i-1.0))*1.09;
        float width = 1.55-0.452*smoothstep(0.0,28.0,i);
        center = vec3(x,y-0.379,z);
        extent = vec3(width+0.34,0.379,0.254);
        key = 4.0+a*0.91;
        if (j>=48.0) {
            float side = 4.0*fract(j*0.5)-1.0;
            float crown = y+0.826+0.081*cos(i*0.57)+0.041*a;
            float grade = gradeSign*0.301*smoothstep(7.7,10.1,i);
            direction = normalize(vec3(0.0,1.0,-grade));
            center = vec3(x+side*(width+0.193),crown,z)-direction*1.51;
            extent = vec3(0.211,1.51,0.569);
            yaw = lean;
            key = 3.0+b*0.91;
        }
    }
    // Plastered corner workshop, deep opening, split reed eave and angled timber braces.
    if (g==1.0) {
        center = vec3(-4.067,1.82,3.866);
        extent = vec3(1.439,3.24,0.681);
        yaw = -0.389;
        key = 0.131;
        if (j>=1.0 && j<=10.0) {
            center = vec3(-2.623,2.101,3.126);
            extent = vec3(0.313,0.558,0.136);
            yaw = -0.471;
            key = 5.0;
            if (j>1.0) {
                key = 6.19;
                float side = 1.0-4.0*fract(j*0.5);
                center += vec3(0.891,0.0,0.454)*side*0.327;
                extent = vec3(0.053,0.63,0.187);
                if (j>=4.0) {
                    center = vec3(-2.623,2.101+0.571*side,3.126);
                    extent = vec3(0.394,0.048,0.19);
                }
                if (j>=6.0) {
                    center = vec3(-2.558,2.101+0.199*(j-8.0),2.994);
                    extent = vec3(0.318,0.011,0.018);
                }
            }
        }
        if (j>=11.0 && j<=36.0) {
            float x = -3.951+0.091*(j-11.0);
            center = vec3(x,3.993-0.19*(x+2.91)+0.023*a,3.722+0.083*b);
            direction = vec3(0.0,0.097,1.0);
            extent = vec3(0.064,0.941+0.069*c,0.061);
            yaw = -0.41;
            key = 12.0+0.83*a;
        }
        if (j>=37.0 && j<=39.0) {
            center = vec3(-2.51,3.733,2.997+0.491*(j-37.0));
            direction = vec3(1.0,-0.19,0.0);
            extent = vec3(0.073,1.161,0.081);
            key = 6.12;
            if (j==39.0) {
                center = vec3(-2.171,3.137,3.611);
                direction = vec3(1.0,0.837,-0.19);
                extent = vec3(0.063,0.741,0.061);
            }
        }
        if (j>=40.0 && j<=69.0) {
            float offset = fract(a+3.0*fract(time));
            float x = -3.519+2.271*c;
            direction = vec3(-0.089,1.0,0.0);
            center = vec3(x+0.297*sq(offset),3.756-0.19*(x+2.91)-3.381*sq(offset),2.805+0.077*b);
            extent = vec3(0.0037,0.008+0.061*offset,0.0037)*(smoothstep(0.0,0.07,offset)*(1.0-smoothstep(0.38,0.93,offset)))+vec3(0.0001);
            key = 11.61;
        }
        if (j>=70.0) {
            float lane = floor((j-70.0)*0.5);
            a = hashCell(ivec2(vec2(lane,118.0)));
            b = hashCell(ivec2(vec2(lane,119.0)));
            c = hashCell(ivec2(vec2(lane,120.0)));
            center = vec3(-4.397-1.19*a,-0.796+0.31*b+0.079*lane,5.741+1.363*lane);
            extent = vec3(1.531+0.73*c,2.443,0.769);
            yaw = -0.193*(a-0.5);
            key = 1.0+0.91*c;
            if (fract(j*0.5)>0.1) {
                center.y += 2.461;
                extent = vec3(extent.x+0.05,0.066,0.819);
                key = 3.417;
            }
        }
    }
    // Thrown jar with a collared neck, rolled rim, beaded glaze and a clump of long leaves.
    if (g==2.0) {
        vec3 pot = vec3(-1.793,0.901,2.846);
        center = pot;
        extent = vec3(0.573,0.681,0.573);
        key = 9.0;
        if (j==1.0 || j==2.0) {
            center.y += 0.593+0.13*(j-1.0);
            extent = vec3(0.259,0.14,0.259);
            if (j==2.0) { extent = vec3(0.319,0.039,0.319); }
            key = 13.0;
        }
        if (j>=3.0 && j<34.0) {
            float h = 0.633*(a-0.21)-0.047*sin(2.0*t+9.93*c);
            float r = 0.574*sqrt(max(0.0,1.0-sq(h/0.681)));
            center += vec3(r*sin(3.01*b-1.1),h,-r*cos(3.01*b-1.1));
            extent = vec3(0.0051,0.0173,0.0051)*(0.62+c);
            key = 11.0;
        }
        if (j>=34.0) {
            float theta = j*2.39996+0.051*sin(t+4.23*b);
            vec3 stalk = vec3(-2.199,0.266,2.442);
            float branch = j-7.0*floor(j/7.0);
            float rho = branch*2.39996;
            float high = 0.81+0.473*hashCell(ivec2(vec2(branch,136.0)));
            vec3 stem = vec3(0.231*sin(rho),high,0.149*cos(rho));
            center = stalk+stem*(0.371+0.631*b);
            direction = vec3(sin(theta),0.493-0.813*b+0.991*(a-0.39),cos(theta));
            extent = vec3(0.039+0.048*c,0.146+0.099*a,0.087);
            center += 0.983*extent.y*normalize(direction);
            yaw = theta;
            key = 10.0+0.81*a;
            if (j>=89.0) {
                direction = stem;
                center = stalk+0.49*direction;
                extent = vec3(0.013,0.497*length(stem),0.013);
                key = 12.1;
            }
        }
    }
    // Arching fronds have separate rising and dropping pinnae.
    if (g==3.0) {
        float palm = floor(j/24.0);
        float i = j-24.0*palm;
        vec3 foot = vec3(-2.574,-2.391,12.19);
        float h = 5.093;
        if (palm==1.0) { foot = vec3(3.719,4.091,26.9); h = 4.871; }
        if (palm==2.0) { foot = vec3(-8.71,0.53,22.1); h = 3.671; }
        if (palm==3.0) { foot = vec3(10.19,7.3,32.71); h = 5.84; }
        if (gradeSign<0.0) { foot.y += 2.0*stair(foot.z/0.452); }
        direction = vec3(0.081,1.0,-0.017);
        center = foot+direction*h*0.5;
        extent = vec3(0.119,h*0.546,0.119);
        key = 12.84;
        if (i>0.0) {
            float angle = 2.39996*i+0.059*cos(t+3.7*a);
            float lift = 0.591-1.811*b+0.127*sin(2.0*t+7.11*b);
            float size = 0.147*h+0.329*a;
            vec3 crown = foot+h*direction;
            direction = normalize(vec3(sin(angle),lift,cos(angle)));
            center = crown+direction*size*0.953;
            extent = vec3(0.153+0.071*a,size,0.537*size);
            yaw = angle;
            key = 10.81+0.18*a;
        }
    }
    // Woven roofs run from a high fixing rail across pitched ribs to the sagging valance.
    if (g==4.0 || g==5.0) {
        float slot = floor(j/24.0)+4.0*(g-4.0);
        float i = j-24.0*floor(j/24.0);
        float sd = 1.0;
        if (slot>=6.0) { sd = -1.0; slot += 1.711; }
        float k = 12.17+slot*6.81;
        float y = stair(k);
        float z = k*0.452;
        if (sd<0.0) { y -= 2.79; }
        float x = bend(k)+sd*(3.077+0.047*sin(1.73*k));
        float h = 2.357+0.229*sin(2.11*k);
        float r = 1.279+0.156*hashCell(ivec2(vec2(slot,17.0)));
        center = vec3(x+sd*1.494,y+h-2.427+0.49*sin(k),z);
        extent = vec3(1.513,4.831,1.613);
        key = 8.08+0.83*a;
        if (i>=1.0 && i<=6.0) {
            float v = (i-0.5)/6.0;
            float sag = 1.327-2.341*v+1.066*v*v;
            float slope = 2.341-2.132*v;
            center = vec3(x-sd*v*r,y+h+sag,z);
            direction = vec3(-sd*slope,r,0.0);
            extent = vec3(length(direction)*0.091,0.033,1.471);
            key = 7.0+0.11*slot;
        }
        if (i==7.0 || i==8.0) {
            float poleZ = z+2.839*(i-7.5);
            float idx = poleZ/0.452;
            float lip = bend(idx)+sd*(1.72-0.452*smoothstep(0.0,28.0,idx));
            vec3 foot = vec3(lip,stair(idx)+0.56,poleZ);
            if (sd<0.0) { foot = vec3(x-sd*r,y-0.41,poleZ); }
            vec3 high = vec3(x-sd*r,y+h+0.133,poleZ);
            direction = high-foot;
            center = mix(high,foot,0.5);
            extent = vec3(0.059,length(direction)*0.5+0.059,0.059);
            key = 12.61;
        }
        if (i==9.0) {
            center = vec3(x-sd*r,y+h+0.039,z);
            extent = vec3(0.061,0.058,1.571);
            key = 6.48;
        }
        if (i==10.0 || i==11.0) {
            center = vec3(x-sd*r*0.53,y+h-0.269,z+2.839*(i-10.5));
            direction = vec3(-sd*r,0.61,0.0);
            extent = vec3(0.043,0.803,0.041);
            key = 6.3;
        }
        if (i>=12.0 && i<=17.0) {
            float local = i-12.0;
            vec3 lantern = vec3(x-sd*(r-0.051),y+h-0.541,z-1.179);
            center = lantern;
            extent = vec3(0.191,0.341,0.191);
            key = 5.121;
            if (local==1.0 || local==2.0) {
                center.y += (local-1.5)*0.639;
                extent = vec3(0.213,0.041,0.213);
                key = 6.13;
            }
            if (local==3.0 || local==4.0) {
                center += vec3(-sd*0.191,0.0,(local-3.5)*0.379);
                extent = vec3(0.021,0.339,0.021);
                key = 6.41;
            }
            if (local==5.0) {
                center.y += 0.441;
                extent = vec3(0.047,0.144,0.047);
                key = 6.21;
            }
        }
        if (i>=18.0) {
            float age = fract(2.0*fract(time)+a);
            direction = vec3(-0.091,1.0,0.0);
            center = vec3(x-sd*r+0.081*sq(age),y+h-0.047-0.841*sq(age),z+(b-0.5)*2.93);
            extent = vec3(0.0061,0.023+0.063*age,0.0061)*(1.01-age);
            key = 11.31;
        }
    }
    // Walled courtyards step up the shoulder of the hill, tapering to the west.
    if (g>=6.0 && g<9.0) {
        float i = floor(j*0.25)+24.0*(g-6.0);
        float part = j-4.0*floor(j*0.25);
        float row = floor(i/12.0);
        float rank = i-12.0*row;
        float seed = hashCell(ivec2(vec2(i,73.0)));
        float bias = hashCell(ivec2(vec2(i,139.0)));
        float tilt = hashCell(ivec2(vec2(i,331.0)));
        float z = 17.37+6.47*row+3.139*seed;
        float x = (rank-3.0)*4.97-0.121*z+2.31*tilt;
        if (rank>=4.0 && row<=2.0) { z -= 7.21; x += 7.28; }
        if (rank<4.0 && row<3.0) { x -= 5.77; z += 6.61; }
        float u = max(-0.71,min(x/z,0.25));
        float high = max(0.0,0.059+0.56*(u+0.295)+0.047*sin(x*0.93));
        float top = 0.47+gradeSign*z*(high*(0.407+0.1*row)+0.083*bias)+1.19*seed;
        if (rank<=3.0 && row<1.0) { top *= 0.521; }
        if (rank>=4.0 && row<=1.0) { top += 1.31+2.37*tilt; }
        if (rank<4.0 && row>2.0) { top += row*(0.531+0.791*seed); }
        top *= 0.47+0.53*smoothstep(-0.33,0.013,x/z);
        float wid = 1.52+1.87*seed;
        float dep = 1.54+1.42*tilt;
        float tall = 4.87+0.54*abs(top);
        yaw = 0.561*(bias-0.3);
        key = 1.0+0.921*seed;
        center = vec3(x,top-tall,z);
        extent = vec3(wid,tall,dep);
        vec3 along = vec3(cos(yaw),0.0,-sin(yaw));
        vec3 forward = vec3(sin(yaw),0.0,cos(yaw));
        if (part==1.0) {
            center.y = top-0.611;
            extent = vec3(wid+0.119,0.079,dep+0.117);
            key = 3.781;
        }
        if (part>1.0) {
            float side = (part-2.5)*2.0;
            center += along*(wid-0.367)*side-forward*(dep-0.337);
            center.y = top-0.353+0.139*bias;
            extent = vec3(0.451,0.73,0.447);
            if (seed>0.62 && side<0.0) {
                extent = vec3(0.931,1.381,0.971);
                center.y += 0.543;
            }
            key = 2.01+0.817*bias;
        }
    }
    // Torchlit keep. Stepped crowns sit on the raised corner bastions.
    if (g==9.0) {
        float k = floor(j/16.0);
        float i = j-k*16.0;
        float w = 2.751;
        float h = 27.69+1.57*sin(k*1.7);
        float z = 55.71+1.91*cos(3.51*k);
        float x = 0.973+4.599*k;
        if (k==0.0 || k==5.0) { h -= 2.319; }
        if (k==1.0 || k==2.0) { h += 1.391; }
        yaw = 0.153*sin(1.37*k);
        vec3 rightAxis = vec3(cos(yaw),0.0,-sin(yaw));
        vec3 fore = vec3(sin(yaw),0.0,cos(yaw));
        center = vec3(x,h-15.0,z);
        extent = vec3(w,15.0,3.331);
        key = 14.07+0.91*a;
        if (i>=1.0 && i<=9.0) {
            center = vec3(x,h,z)+rightAxis*((i-5.0)*0.713)-3.133*fore;
            extent = vec3(0.203,0.41,0.25);
            key = 2.01+0.81*b;
        }
        if (i>=10.0) {
            float side = 4.0*fract(i*0.5)-1.0;
            center = vec3(x,h-3.211,z)+rightAxis*side*(w-0.953)-3.043*fore;
            extent = vec3(0.991,5.721,0.941);
            if (i>=12.0 && i<14.0) {
                center.y = h+1.583;
                extent = vec3(1.123,0.126,1.1);
                key = 3.42;
            }
            if (i>=14.0) {
                center.y = h+2.549;
                center -= fore*0.701;
                extent = vec3(0.813,0.421,0.267);
                key = 2.33;
            }
        }
    }
    if (gradeSign<0.0) {
        center = vec3(-0.362-center.x,center.y,-0.452-center.z);
        direction = vec3(-direction.x,direction.y,-direction.z);
        yaw += 3.14159265359;
    }
    vec3 axis = normalize(direction);
    vec3 right = normalize(cross(axis,vec3(sin(yaw),0.0,cos(yaw))));
    if (floor(key)==10.0) { right = vec3(cos(yaw),0.0,-sin(yaw)); }
    vec3 front = cross(right,axis);
    if (pixel.x < 1.0) { return vec4(center,key); }
    if (pixel.x < 2.0) { return vec4(right,extent.x); }
    if (pixel.x < 3.0) { return vec4(axis,extent.y); }
    return vec4(front,extent.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
