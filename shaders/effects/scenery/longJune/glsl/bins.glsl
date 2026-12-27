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
uniform float wind;
uniform float bloom;
uniform float sunset;
uniform float motes;
uniform float focus;
uniform sampler2D plantsTex;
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

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor(l/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float flank(float v) { return step(0.0,v)*2.0-1.0; }
float pathX(float z) {
    float k = 0.628318531*z;
    return 0.274*sin(k)+0.084*sin(2.0*k-0.79);
}
float soilAt(float x) { return 0.061*x+0.041*abs(x); }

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

vec3 shotEye() {
    float t = wave();
    float z = 10.0*fract(time)+0.327*(approach-0.5);
    return vec3(0.831*pathX(z)+0.203*(travel-0.5)+0.051*sin(t*2.0),0.978+0.267*(altitude-0.59)+0.037*sin(t*3.0),z);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0);
    // Ease the moving eye into the outer beds and keep it above both slopes.
    float side = max(0.0,abs(eye.x)-3.5);
    eye.x = sign(eye.x)*(min(abs(eye.x),3.5)+1.7*side/(1.7+side));
    float forward = eye.z-shotEye().z;
    float reach = max(0.0,abs(forward)-4.0);
    eye.z = shotEye().z+sign(forward)*(min(abs(forward),4.0)+2.0*reach/(2.0+reach));
    float floorY = soilAt(eye.x)+0.23;
    if (eye.y<floorY+0.28) { eye.y = floorY+0.0784/(floorY+0.56-eye.y); }
    if (eye.y>3.0) { eye.y = 3.0+3.0*(eye.y-3.0)/eye.y; }
    return eye;
}
float juneView() {
    float shift = max(length(camera()-shotEye()),abs(viewTanHalfFov/0.5773502691896258-1.0));
    float angle = max(length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0)));
    return smoothstep(0.0,0.50,max(shift,angle));
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.23);
    film = turn(film,0.013*cos(2.0*t+0.5));
    vec2 yz = turn(vec2(film.y,0.954),0.081+0.019*sin(t+0.86));
    vec2 xz = turn(vec2(film.x,yz.y),0.103*(travel-0.5)-0.021*cos(t)+0.023*sin(2.0*t));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
vec3 sun() { return normalize(vec3(-0.497,0.119+0.061*sunset,1.0)); }
// Place complete plants, including the crown and both stem segments.
// Stagger the outer beds and follow the same slope as the grass.
vec4 plantShift(vec4 root, vec4 joint, vec4 head, float eyeZ, int i, int bed) {
    vec3 offset = vec3(0.0);
    float radius = head.w;
    if (bed>=2) {
        float side = 1.0-4.0*fract(0.5*float(i));
        float spread = fract(7.41*joint.w+12.77*root.w);
        float x = side*(2.27+5.89*spread);
        offset.x = x-root.x;
        offset.y = soilAt(x)-soilAt(root.x);
        float along = fract(17.53*joint.w+3.91*root.w);
        offset.z = 10.0*along;
        offset.z -= 10.0*floor((head.z-eyeZ+offset.z)*0.1);
        if (i<60) { radius = min(0.191,radius*(0.71+0.54*root.w)); }
    }
    offset.z -= 10.0*float(bed%2);
    return vec4(offset,radius);
}
// Slope tiles reject the empty sky and the spaces between stems.
// Clip the projected stalk and the actual curved span of each awn.
vec4 draw(vec2 pixel) {
    int layer = int(pixel.y)/96;
    vec3 eye = camera();
    vec2 lo = (floor(pixel)-vec2(64.0,48.0+96.0*float(layer)))/vec2(32.0,48.0);
    vec2 hi = lo+vec2(0.03125,0.020833334);
    // Each panel contains a cube map for each side of each period.
    int face = 0;
    int bed = 0;
    if (rigChanged()) {
        vec2 size = vec2(32.0,16.0);
        vec2 at = floor(pixel)-vec2(0.0,96.0*float(layer));
        vec2 block = floor(at/size);
        int panel = int(block.x)+4*int(block.y);
        face = panel%6;
        bed = panel/6;
        lo = 2.0*(at-block*size)/size-vec2(1.0);
        hi = lo+vec2(2.0)/size;
    }
    vec4 words = vec4(0.0);
    for (int lane = 0; lane<4; lane++) {
        uint bits = 0u;
        for (int j = 0; j<20; j++) {
            int i = layer*80+lane*20+j;
            vec4 head = texelFetch(plantsTex,ivec2(0,i),0);
            vec4 joint = texelFetch(plantsTex,ivec2(2,i),0);
            vec4 foot = texelFetch(plantsTex,ivec2(3,i),0);
            vec3 mid = joint.xyz-eye;
            vec3 root = foot.xyz-eye;
            vec3 top = head.xyz-eye;
            if (rigChanged()) {
                vec4 shift = plantShift(foot,joint,head,eye.z,i,bed);
                top += shift.xyz;
                if (abs(top.z)>9.411) { continue; }
                root += shift.xyz;
                mid += shift.xyz;
                vec3 lower = min(root,mid)-vec3(0.043);
                vec3 upper = max(root,mid)+vec3(0.043);
                if (i<60) {
                    float radius = max(0.043,1.76*shift.w);
                    lower = min(lower,top-vec3(radius));
                    upper = max(upper,top+vec3(radius));
                } else {
                    float k = texelFetch(plantsTex,ivec2(1,i),0).x;
                    float radius = 1.08*(1.81*shift.w+0.009)+0.0001;
                    float vy = top.y-mid.y+k;
                    float u = sat(0.5*vy/k);
                    vec3 apex = max(mid,top);
                    apex.y = mid.y+u*(vy-u*k);
                    lower = min(lower,min(mid,top)-vec3(radius));
                    upper = max(upper,apex+vec3(radius));
                }
                vec3 center = 0.5*(lower+upper);
                vec3 halfSize = 0.5*(upper-lower);
                if (face>=4) { center = center.xzy; halfSize = halfSize.xzy; }
                else if (face>=2) { center = center.zyx; halfSize = halfSize.zyx; }
                if (face%2==1) { center.z = -center.z; }
                if (center.z< -halfSize.z) { continue; }
                vec2 gap = max(lo*center.z-center.xy,center.xy-hi*center.z);
                vec2 pad = halfSize.xy+max(abs(lo),abs(hi))*halfSize.z;
                if (gap.x<=pad.x && gap.y<=pad.y) { bits = bits | (1u<<uint(j)); }
                continue;
            }
            float extent = 0.043;
            vec2 low = min(root.xy-hi*root.z,mid.xy-hi*mid.z)-vec2(extent);
            vec2 high = max(root.xy-lo*root.z,mid.xy-lo*mid.z)+vec2(extent);
            float r = 1.571*head.w;
            float reach = 0.0;
            if (i>=60) {
                r = head.w*1.871+0.011;
                vec3 vel = top-mid;
                float k = texelFetch(plantsTex,ivec2(1,i),0).x;
                float vy = vel.y-lo.y*vel.z+k;
                float u = sat(0.5*vy/k);
                reach = mid.y-lo.y*mid.z+u*(vy-u*k);
                high.y = max(high.y,reach+r);
                low = min(low,mid.xy-hi*mid.z-vec2(r));
                high = max(high,mid.xy-lo*mid.z+vec2(r));
            }
            low = min(low,top.xy-hi*top.z-r*sqrt(vec2(1.0)+hi*hi));
            high = max(high,top.xy-lo*top.z+r*sqrt(vec2(1.0)+lo*lo));
            if (low.x<=0.0 && low.y<=0.0 && high.x>=0.0 && high.y>=0.0) { bits = bits | (1u<<uint(j)); }
        }
        words[lane] = float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
