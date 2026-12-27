#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float sunlight;
uniform float flowers;
uniform float wind;
uniform float clouds;
uniform float chop;
uniform sampler2D townTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }

float wave() { return 6.28318530718*fract(time); }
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

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

float aegeanView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = wave();
    return vec3(0.791*(travel-0.5)+0.121*sin(2.0*t),1.761+0.41*(altitude-0.5)-0.17*(approach-0.5),1.57*(approach-0.5)-0.621);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.5);
    // Follow the staircase below roof height. Above the ridge the
    // view can move freely out over the harbour and across the roofs.
    float highView = smoothstep(9.41,13.37,eye.y);
    float run = max(0.0,abs(eye.z)-1.41);
    float lengthLimit = mix(9.59,5.69,step(0.0,eye.z))+12.31*highView;
    eye.z = sign(eye.z)*(min(1.41,abs(eye.z))+run/(1.0+run/lengthLimit));
    float sideRun = max(0.0,abs(eye.x)-0.52);
    float halfLane = mix(0.16,0.18,step(0.0,eye.x))+15.32*highView;
    eye.x = sign(eye.x)*(min(0.52,abs(eye.x))+sideRun/(1.0+sideRun/halfLane));
    float rise = 0.146*max(0.0,-2.38-eye.z);
    eye.y = max(1.06+rise,eye.y);
    return eye;
}

vec3 trunk(float id, float u) {
    float root = 3.531+4.111*id;
    float z = root+0.113*sin(17.0*u+id)+0.391*u*u;
    float x = 1.077-0.171*u-0.11*cos(11.47*u+id);
    return vec3(x,3.191*u-0.391-0.47*id,z);
}

vec3 branch(float layer, float u) {
    float t = wave();
    float id = max(0.0,floor(layer/8.0)-2.0);
    float az = layer*2.399+0.371*cos(t+layer*7.3);
    float h = 0.69+0.271*hashCell(ivec2(vec2(layer,73.0)));
    vec3 a = trunk(id,h);
    vec3 b = vec3(1.09+0.17*sin(az),2.831+0.43*sin(1.71*layer)-0.471*id,3.491+1.511*cos(az)+4.111*id);
    vec3 curve = vec3(0.071*sin(az*3.1+u*5.1),0.13*cos(az+u*2.1),0.061*sin(az));
    return mix(a,b,u)+u*(1.0-u)*3.71*curve;
}
// Tangled flowering thyrses growing from twisting branches and terrace pots.
// The climbing vines start just inside the terracotta pots on the stair.
vec3 stairStem(float id, float u) {
    float z = -2.93-4.11*id;
    float grade = 0.264-0.146*(z+2.38);
    float bend = 0.077*sin(id*4.71+10.3*u)+0.052*cos(id+3.71*u);
    return vec3(1.13+u*bend,grade+0.665+u*(1.91+0.16*cos(id*2.3)),
                z+u*(0.144*sin(u*8.0+id)+0.097*cos(wave()+id)));
}

vec3 stairBranch(float node, float u) {
    float id = floor(node*0.2);
    float j = node-id*5.0;
    float seed = hashCell(ivec2(vec2(node,21.0)));
    float az = node*2.399+0.15*sin(wave()+node);
    float sense = 2.0*step(0.5,fract(j*0.5))-1.0;
    vec3 stem = stairStem(id,0.27+0.138*j);
    float reach = (0.57+0.46*seed)*sense;
    vec3 offset = vec3(-0.071+0.123*sin(az),0.42+0.27*seed,reach);
    vec3 curl = vec3(0.113*cos(az+5.7*u),0.33+0.113*cos(az),0.107*sin(az));
    return stem+u*offset+u*(1.0-u)*3.47*curl;
}

vec4 draw(vec2 pixel) {
    int i = int(pixel.x);
    float k = float(i);
    int bundle = i/80;
    float groupId = float(bundle);
    float j = float(i%80);
    float a = hashCell(ivec2(vec2(k,71.0)));
    float b = hashCell(ivec2(vec2(k,113.0)));
    float c = hashCell(ivec2(vec2(k,49.0)));
    float r = hashCell(ivec2(vec2(floor(k/10.0),91.0)));
    float u = fract(j*0.1);
    float t = wave();
    float key = 0.0;
    vec3 p = vec3(0.0);
    vec3 e = vec3(0.0);
    if (i>=2640) {
        if (i<2800) {
            float id = floor(float(i-2640)/20.0);
            float v = float(i%20)*0.05;
            vec3 base = stairStem(id,v);
            vec3 tip = stairStem(id,v+0.05);
            float radius = 0.049-0.031*v;
            if (i>=2720) {
                float node = floor(float(i-2720)/4.0);
                float w = float(i%4)*0.25;
                base = stairBranch(node,w);
                tip = stairBranch(node,w+0.25);
                radius = 0.021-0.011*w;
            }
            p = 0.5*(base+tip);
            e = 0.5*abs(tip-base)+vec3(radius);
            key = 1.0;
        } else {
            float node = floor(float(i-2800)/24.0);
            float phase = float((i-2800)%24);
            float v = 0.15+0.85*fract(phase*0.61803);
            vec3 stem = stairBranch(node,v);
            float phi = 2.399*phase+0.371*node+0.21*sin(t+node+4.31*v);
            vec3 dir = vec3(0.73*cos(phi),0.51*sin(phi*3.0)-0.33,sin(phi));
            p = stem+(0.049+0.117*b)*dir;
            e = vec3(0.061+0.049*c);
            key = 0.54*b+0.39*hashCell(ivec2(vec2(node,17.0)))+0.21*c;
        }
        if (pixel.y<1.0) { return vec4(p-camera(),key); }
        return vec4(e,a);
    }
    if (bundle<7) {
        float layer = floor(k/10.0);
        float az = layer*2.399+0.371*cos(t+layer*7.3);
        float x = 1.071+0.211*sin(az);
        float y = 2.911+0.411*sin(1.71*layer)-0.611*sq(u);
        float z = 3.417+1.531*cos(az)+0.211*u;
        float size = 0.039+0.039*a;
        if (bundle>=3 && bundle<5) {
            float h = groupId-2.0;
            y -= 0.471*h;
            z += h*4.111;
        } else if (bundle>=5) {
            float id = floor((k-400.0)/20.0);
            x = -3.719-0.83*id+0.591*sin(az);
            y = -1.071+0.37*r-0.111*id;
            z = 7.771+id*2.711;
            vec3 bed = texelFetch(townTex,ivec2(136+int(id),0),0).xyz+camera();
            x = bed.x+0.43*sin(az);
            y = bed.y+0.11+0.113*sin(az);
            z = bed.z-0.371;
            size *= 1.917;
        }
        float stem = 0.39+0.217*r;
        vec3 offset = vec3(0.171*(b-0.5),0.171*(c-0.5),0.217*(a-0.5));
        offset += vec3(0.11*u*cos(az),stem*(u-0.33),0.171*u*sin(az));
        offset += 0.071*u*vec3(sin(t+layer),cos(2.0*t+az),sin(t*3.0+layer));
        p = vec3(x,y,z)+offset;
        e = vec3(1.0,0.79+0.31*c,0.911+0.31*b)*size;
        key = 0.01+0.971*sat(0.59*r+0.41*b);
    } else if (bundle==7) {
        float id = floor(j/20.0);
        float v = fract(j/20.0);
        vec3 q = trunk(id,v);
        vec3 next = trunk(id,v+0.05);
        p = 0.5*(q+next);
        e = abs(q-next)*0.5+vec3(0.061-0.031*v);
        key = 1.0+id*0.21;
    } else if (bundle==8) {
        if (j<36.0) {
            float id = floor(j/12.0);
            int part = int(j)%12;
            vec3 middle = vec3(-1.21+id*0.731,-1.373,9.631+0.231*id);
            if (part<4) {
                p = middle+vec3(0.191*(2.0*float(part%2)-1.0),0.221,0.171*(float(part/2)*2.0-1.0));
                e = vec3(0.023,0.221,0.023);
            } else if (part<6) {
                p = middle+vec3(0.191*(2.0*float(part%2)-1.0),0.671,0.171);
                e = vec3(0.023,0.27,0.023);
            } else if (part<9) {
                p = middle+vec3(0.0,0.431,-0.131+0.131*float(part-6));
                e = vec3(0.231,0.031,0.061);
            } else {
                p = middle+vec3(0.0,0.691+0.103*float(part-9),0.171);
                e = vec3(0.217,0.033,0.017);
            }
            key = 2.0;
        } else if (j<41.0) {
            p = vec3(-0.481,-0.713,9.131);
            e = vec3(0.731,0.037,0.331);
            if (j>36.0) {
                p = vec3(-0.481+0.619*(float(i%2)*2.0-1.0),-1.033,8.891+0.49*floor((j-37.0)*0.5));
                e = vec3(0.037,0.369,0.037);
            }
            key = 3.0;
        } else if (j<64.0) {
            p = vec3(-0.211,0.349,8.471+(j-41.0)*0.137);
            e = vec3(2.199,0.027,0.057);
            key = 3.0;
        } else {
            float id = floor((j-64.0)/4.0);
            float offset = 4.10+id*4.111;
            vec4 house = texelFetch(townTex,ivec2(30+int(id),0),0);
            float face = camera().x+house.x-texelFetch(townTex,ivec2(30+int(id),1),0).x;
            float side = 2.0*float(i%2)-1.0;
            p = vec3(face-0.036,1.007-0.37*id,offset+0.593*side);
            e = vec3(0.037,0.634,0.197);
            key = 2.0;
            if ((i/2)%2==1) {
                p = vec3(face-0.051,1.007-0.37*id+0.633*side,offset);
                e = vec3(0.055,0.041,0.416);
                key=4.0;
            }
        }
    }
    if (i>=720 && i<880) {
        float layer = floor(float(i-720)/4.0);
        float w = 0.25*float(i%4);
        vec3 start = branch(layer,w);
        vec3 tip = branch(layer,w+0.25);
        p = (start+tip)*0.5;
        e = abs(start-tip)*0.5+vec3(0.021-0.011*w);
        key = 1.0;
    }
    if (i>=880) {
        float node = float((i-880)/24);
        float phase = float((i-880)%24);
        float v = 0.39+0.61*fract(phase*0.61803);
        vec3 origin = branch(node,v);
        float phi = phase*2.399+node*0.371+0.23*sin(t+v*4.1+node);
        float width = 0.121+0.211*b;
        vec3 dir = vec3(cos(phi),-0.41-0.73*a,sin(phi));
        float lengthY = 0.043+0.047*c;
        p = origin+width*dir+vec3(0.0,0.19*(c-0.5),0.0);
        e = vec3(1.0,1.0,1.0)*lengthY;
        key = 0.271*b+0.61*hashCell(ivec2(vec2(node,17.0)))+0.19*c;
    }
    if (i>=640 && i<704) { p.x -= 0.731; }
    if (i>=1840 && i<2320) {
        float id = floor((k-1840.0)/120.0);
        float segment = floor(j*0.1);
        float phi = 2.399*segment+id+0.291*sin(t+segment);
        float width = (0.071+0.391*u)*(0.79+0.31*r);
        vec3 origin = vec3(1.071,1.013-0.391*id,3.441+2.731*id);
        p = origin+vec3(width*cos(phi),0.091+0.391*u-0.431*r*sq(u),width*sin(phi));
        p += vec3(b-0.5,c-0.5,a-0.5)*0.069;
        e = vec3(0.043+0.046*a);
        key = 0.31*a+0.131*c;
        if (u>0.69 && c>0.57) { key = 0.671+0.29*a; }
    }
    if (i>=2320) {
        float id = floor((k-2320.0)/20.0);
        float phi = 2.399*id;
        vec3 tip = branch(floor(id*0.5),1.0);
        vec3 p0 = vec3(1.19+0.151*cos(phi),3.211+0.27*sin(phi),1.34+0.93*r);
        float f = float(i%20)*0.05;
        p = mix(tip,p0,f);
        p.y += 0.27*sin(3.14*f)+0.071*sin(t+phi);
        p += vec3(c-0.5,a-0.5,b-0.5)*0.331;
        e = vec3(0.051+0.057*a);
        key = 0.23*c+0.73*b;
    }
    if (pixel.y<1.0) { return vec4(p-camera(),key); }
    return vec4(e,a);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
