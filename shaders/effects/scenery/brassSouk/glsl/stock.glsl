#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float sway;
uniform float altitude;
uniform float lanterns;
uniform float sunbeams;
uniform float brass;
uniform float incense;
uniform float glaze;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float wrapMod(float x, float m) { return x - m * floor(x / m); }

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

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}
vec3 walkEye() {
    float t = TAU*fract(time);
    return vec3((sway-0.5)*1.25+0.10*sin(t),1.617+(altitude-0.5)*0.65+0.025*sin(t*2.0),fract(travel)*PERIOD_Z+0.912);
}
// The wares are shared by the camera and the mirrored eye below the tiles.
// Each record holds the centre and shape, physical radii and finish.
vec4 draw(vec2 pixel) {
    vec3 eye = walkEye();
    vec3 fwd = normalize(vec3(-0.75*eye.x,3.226+(altitude-0.5)*0.25-eye.y,18.0));
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    // Build the view and its mirror from one point in the aisle.
    float reach = 0.0;
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.8);
        eye.x = clamp(eye.x,-2.37,2.37);
        eye.y = clamp(eye.y,0.045,4.98);
        eye.z = wrapMod(eye.z,PERIOD_Z);
        reach = 0.25;
    }
    float t = TAU*fract(time);
    int lane = int(pixel.x)%4;
    int bay = int(pixel.y)/192+((int(pixel.x)/4)%2)*6;
    int index = int(pixel.y)%192;
    int i = index%96;
    float side = 1.0;
    if (index<96) { side = -1.0; }
    // The rear atlas walks the same bays in reverse order. Keep
    // positions in world space so their materials and shadows agree.
    if (pixel.x>=8.0) { bay = -bay; reach = -reach; }
    float cell = floor((eye.z-reach)/4.0)+float(bay);
    float z = 4.0*cell+2.0;
    float id = wrapMod(cell,6.0);
    vec2 key = vec2(float(index),id);
    float a = hash21(ivec2(key));
    float b = hash21(ivec2(key+vec2(137.0)));
    float c = hash21(ivec2(key+vec2(129.0,57.0)));
    float kind = 1.0;
    vec3 p = vec3(0.0);
    vec3 r = vec3(0.0);
    float shop = wrapMod(cell+step(0.0,side)*3.0,6.0);
    float dense = hash21(ivec2(vec2(shop,76.0)));
    if (i<28) {
        // Deep shelves with changes of scale and irregular spacing.
        float row = float(i/7);
        float col = float(i%7)-3.0;
        p = vec3(3.611+0.321*c,0.681+row*0.729,z+col*0.389+0.049*(a-0.5));
        r = vec3(0.131+0.059*a,0.311+0.339*b,0.133+0.057*a);
    } else if (i<34) {
        kind = 2.0;
        p = vec3(3.867,0.639+0.729*float(i-28),z);
        r = vec3(0.493,0.042,1.376);
    } else if (i<48) {
        // Wall-mounted and leaning platters overlap the edges of the shop.
        float row = float((i-34)/2);
        float nearZ = 1.0-2.0*float(i%2);
        float width = 0.173+0.043*b;
        p = vec3(2.576,0.792+0.447*row+0.259*step(3.5,row),z+nearZ*(1.657+0.087*c));
        if (row>4.5) {
            width = 0.304+0.149*a;
            if (row>5.5 && shop!=1.0) { width *= 0.713; }
            p = vec3(2.379-(row-5.0)*0.226,width,z+nearZ*(1.761-0.614*(row-5.0)));
        }
        if (row<4.5 && (shop==0.0 || shop==3.0 || (nearZ>0.0 && (shop==2.0 || shop==5.0)) || (shop==1.0 && row>=2.0))) {
            p = vec3(3.525,1.03+row*0.519,z+nearZ*1.226);
        }
        if (row>5.5 && (shop==3.0 || shop==0.0 || nearZ>0.0)) {
            p = vec3(3.234,width,z+nearZ*1.193);
        }
        r = vec3(0.068,width,width);
        kind = 3.0;
    } else if (i<60) {
        // Low cedar tables, carved feet and rails facing the aisle.
        float atEnd = 2.0*float(i%2)-1.0;
        float zone = 2.0*float(i/2%2)-1.0;
        float level = floor(float(i-48)*0.25);
        kind = 2.0;
        p = vec3(2.543+zone*0.218,0.296,z+atEnd*0.887);
        r = vec3(0.039,0.296,0.039);
        if (level==1.0) {
            p = vec3(2.543+zone*0.249,0.21+0.297*float(i%2),z);
            r = vec3(0.017,0.029,0.934);
        }
        if (level==2.0) {
            p = vec3(2.543,0.568,z+atEnd*0.497);
            r = vec3(0.351,0.032,0.501);
            if (zone>0.0) { p = vec3(2.543,0.373,z+atEnd*0.887); r = vec3(0.241,0.031,0.041); }
        }
    } else if (i<76) {
        float col = float((i-60)%5)-2.0;
        p = vec3(2.409+0.283*float((i-60)/5),0.60,z+0.379*col+0.043*(c-0.5));
        r = vec3(0.104+0.057*a,0.203+0.316*b,0.098+0.031*a);
        if (i>=70) {
            p = vec3(2.137+0.141*a,0.0,z+0.383*(float(i-70)-2.5));
            r = vec3(0.141+0.079*c,0.326+0.443*b,0.119+0.056*c);
        }
    } else if (i<82) {
        float row = float((i-76)/2);
        float nearZ = 1.0-2.0*float(i%2);
        p = vec3(3.079,1.019+0.749*row,z+nearZ*1.241);
        kind = 4.0;
        r = vec3(0.293,0.293,0.064);
    } else {
        int k = (i-82)/2;
        float dk = float(k);
        float dx = 0.0;
        float scale = 1.0;
        float dz = -1.14;
        float dy = 3.753;
        if (k==0) { dx = 1.811; dy = 3.953; dz = -1.074; scale = 0.89; }
        if (k==1) { dx = 1.18; dy = 3.811; dz = 0.23; }
        if (k==2) { dx = 1.983; dy = 3.126; dz = 1.301; scale = 0.79; }
        if (k==3) { dx = 0.71; dy = 3.849; dz = 1.409; scale = 0.849; }
        if (k==4) { dx = 2.728; dy = 2.339; dz = 0.853; scale = 0.677; }
        if (k==5) { dx = 3.039; dy = 2.633; dz = -0.753; scale = 0.653; }
        if (k==6) { dz = side*1.07; dy = 3.651; }
        vec2 pairKey = vec2(floor(float(index)*0.5),id);
        float seed = hash21(ivec2(pairKey+vec2(76.0)));
        float phase = seed*6.28+id+dk;
        float tilt = 0.048*sin(t*2.0+phase)+0.031*sin(t+phase*2.0);
        kind = 5.0;
        r = vec3(0.245,0.231+0.099*seed,0.245)*scale;
        if (k==6 || (k==1 && seed>0.61)) { kind = 6.0; r = vec3(0.224,0.382,0.224); }
        if ((k==0 && seed>0.31) || (k==2 && seed>0.81)) { kind = 7.0; r = vec3(0.342,0.342,0.342); }
        p = vec3(dx+tilt,dy+0.317*(seed-0.5),z+dz+0.071*cos(phase+t));
        if (i%2==1) {
            kind = 8.0;
            r = vec3(0.008,(5.37-p.y)*0.5,0.008);
            p.y += r.y;
        }
        a = seed;
    }
    if (i<76 && i>=48) {
        float shift = 0.681*step(0.73,dense)-0.224*step(dense,0.51);
        p.x += shift;
    }
    if (i>=70 && i<76 && (shop==0.0 || shop==2.0 || shop==4.0 || i%2==1)) { p.x += 0.996; }
    p.x *= side;
    if (kind==1.0) { p.y += 0.5*r.y; r.y *= 0.5; }
    if (lane==0) { return vec4(p,kind); }
    if (lane==1) { return vec4(r,a); }
    if (lane==3) { eye.y = -eye.y; }
    vec3 head = p-eye;
    if (pixel.x>=8.0) { head.z = -head.z; }
    vec3 pad = r;
    if (kind==1.0) { pad = r*vec3(1.06,1.03,1.89); }
    if (kind==3.0) { pad.x += 0.147; }
    if (kind>=5.0 && kind<7.0) { pad.y *= 1.39; }
    if (head.z+pad.z<=0.0) { return vec4(2.0,2.0,-2.0,-2.0); }
    vec2 a0 = (head.xy-pad.xy)/max(0.0000001,head.z-pad.z);
    vec2 a1 = (head.xy+pad.xy)/max(0.0000001,head.z-pad.z);
    vec2 b0 = (head.xy-pad.xy)/max(0.0000001,head.z+pad.z);
    vec2 b1 = (head.xy+pad.xy)/max(0.0000001,head.z+pad.z);
    return vec4(min(a0,b0),max(a1,b1));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
