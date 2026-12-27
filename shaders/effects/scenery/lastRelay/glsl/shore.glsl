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
uniform sampler2D landTex;
uniform sampler2D rangeTex;
in vec2 v_texCoord;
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

vec3 shotEye() {
    float t = loopTime();
    return vec3(-0.27+1.713*(travel-0.5),1.113+0.484*(altitude-0.5)+0.051*sin(t),-2.01+1.71*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    // Keep the moving eye clear of the bog and its rising outer ridges.
    float front = max(0.0,eye.z);
    float side = max(0.0,abs(eye.x)-4.77-1.13*front);
    float reach = front+length(vec2(max(0.0,-eye.z-2.9),0.88*side));
    float clearance = 0.71+0.81*smoothstep(0.0,2.1,reach)+6.67*smoothstep(11.0,54.0,reach);
    if (eye.y<clearance+0.1) { eye.y = clearance+0.01/(clearance+0.2-eye.y); }
    return eye;
}

vec3 viewRay(vec2 uv) {
    float portrait = 1.0-smoothstep(0.711,1.493,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.211);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.0063*sin(2.0*loopTime()+0.13));
    vec2 yz = turn(vec2(film.y,1.011-0.061*portrait),-0.191+0.027*(altitude-0.5)-0.039*portrait);
    vec2 xz = turn(vec2(film.x,yz.y),0.072*(travel-0.5)+0.317*portrait);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec4 surveyedLand(vec2 p) {
    vec2 uv = vec2(p.x/(2.619*max(0.0001,p.y+4.0))+0.5,log(max(0.0001,1.0+p.y/4.0))/2.917);
    vec2 px = clamp(uv*vec2(1024.0,704.0)-vec2(0.5),vec2(0.0),vec2(1022.999,702.999));
    ivec2 i = ivec2(px);
    vec2 f = fract(px);
    return mix(mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0),texelFetch(landTex,i+ivec2(1,1),0),f.x),f.y);
}

// Return the projected marsh relief to either side of the basin. Keep
// the surveyed station pads and the whole forward runway in atlas space.
vec4 marshAt(vec2 p, float extent) {
    if (extent<=0.0) { return surveyedLand(p); }
    float front = max(0.0,p.y);
    float side = max(0.0,abs(p.x)-4.77-1.13*front);
    float rear = max(0.0,-p.y-2.9);
    float run = length(vec2(rear,0.88*side));
    if (run<=0.0 && p.y>=0.0 && p.y<=60.0) { return surveyedLand(p); }

    float reach = front+run;
    float bend = smoothstep(0.0,3.1,run);
    float x = p.x-0.61*flank(p.x)*side-0.307*rear+1.113*bend*sin(0.419*p.x+0.553*p.y);
    float z = reach-0.41*bend*(1.0+sin(0.321*p.x-0.41*p.y));
    vec4 bed = surveyedLand(vec2(x,z));
    if (side>0.0) {
        // Turn the material frame along the side banks. Across the level
        // forecourt this keeps both axes of the eroded blocks in relief.
        float wing = smoothstep(0.0,3.31+0.47*abs(p.y),side);
        float across = 0.173*side-0.94*p.y+0.717*sin(0.31*p.x+0.617*p.y);
        vec2 bank = vec2(flank(p.x)*across,reach-0.391*bend*(1.0+cos(0.391*p.x-0.29*p.y)));
        bed = mix(bed,surveyedLand(bank),wing);
    }
    if (p.y<0.0 && run<1.47) {
        float cover = smoothstep(0.0,0.67,-p.y)*(1.0-smoothstep(0.06,1.47,run));
        vec4 turf = surveyedLand(vec2(0.837*p.x-0.41*p.y,9.57-p.y));
        bed = mix(bed,vec4(bed.x,turf.y,turf.z,turf.w),cover);
    }
    if (side>0.0 && reach<18.0) {
        // Water gathers in the peaty cuts between basalt shoulders.
        float line = abs(p.x)-9.771+1.379*sin(0.41*p.y+0.231*p.x);
        float hollow = 1.0-smoothstep(0.57,2.541,abs(line)+0.56*bed.z+0.141*bed.w);
        float wet = hollow*smoothstep(0.0,3.21,side)*(1.0-smoothstep(4.0,18.0,reach));
        bed.x -= 0.661*wet*(1.0-0.43*bed.y);
    }
    if (reach>60.0) {
        // Beyond the atlas keep a world-space ridge instead of stretching
        // the last row along the horizon.
        float swell = noise2(p*0.103);
        float stone = noise2(p*0.417);
        float height = 3.21+0.971*sin(0.137*p.x-0.091*p.y)+1.891*swell+0.619*stone;
        bed = mix(bed,vec4(height,0.0,swell,stone),smoothstep(60.0,68.0,reach));
    }
    if (extent>=1.0) { return bed; }
    return mix(surveyedLand(p),bed,extent);
}

float relayView() {
    float shift = max(length(camera()-shotEye()),abs(rigFov()-1.0));
    float angle = max(length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0)));
    return smoothstep(0.0,0.50,max(shift,angle));
}

vec4 landAt(vec2 p) {
    return marshAt(p,relayView());
}

// Traverse the projected strips in depth order. Only a strip above
// the actual ray needs fine samples and a waterline intersection.
float terrain(vec3 eye, vec3 ray, float limit) {
    float stop = min(60.0,limit);
    // The forward strip index cannot bound a ray entering the marsh
    // from the far side. Intersect the same height surface in ray order.
    if (ray.z<=0.0001 || eye.z>0.0) {
        float lastT = 0.0;
        for (int j = 1; j<=192; j++) {
            float t = stop*float(j)*float(j)/36864.0;
            vec3 p = eye+ray*t;
            if (p.y<surveyedLand(p.xz).x) {
                for (int b = 0; b<5; b++) {
                    float q = 0.5*(lastT+t);
                    vec3 m = eye+ray*q;
                    if (m.y>surveyedLand(m.xz).x) { lastT = q; } else { t = q; }
                }
                return t;
            }
            lastT = t;
        }
        return limit;
    }
    float inv = 1.0/max(0.0001,ray.z);
    float near = (0.008295-eye.z)*inv;
    float ground = (eye.y-0.071)/max(0.0001,-ray.y);
    if (ground<=near && ground<stop) { return ground; }
    if (near>=stop || ray.y>0.311) { return limit; }
    float x = floor(320.0*ray.x*inv+512.0);
    float sy = ray.y*inv;
    for (int i = 0; i<22; i++) {
        vec4 envelope = vec4(1000.0);
        if (x>=0.0 && x<1024.0) { envelope = texelFetch(rangeTex,ivec2(int(x),i),0); }
        if (sy>max(max(envelope.x,envelope.y),max(envelope.z,envelope.w))) {
            continue;
        }
        float start = 4.0*exp((float(i)*32.0+0.5)*(2.917/704.0));
        for (int lane = 0; lane<4; lane++) {
            float first = (start-4.0-eye.z)*inv;
            if (first>=stop) { return limit; }
            if (sy<=envelope[lane]) {
                float last = first;
                float width = start;
                for (int j = 0; j<=24; j++) {
                    float t = min(stop,(width-4.0-eye.z)*inv);
                    vec3 p = eye+ray*t;
                    if (p.y<surveyedLand(p.xz).x) {
                        for (int b = 0; b<5; b++) {
                            float q = 0.5*(last+t);
                            vec3 m = eye+ray*q;
                            if (m.y>surveyedLand(m.xz).x) { last = q; } else { t = q; }
                        }
                        return t;
                    }
                    if (t>=stop) { return limit; }
                    last = t;
                    width *= 1.001382110;
                }
            }
            start *= 1.033703234;
        }
    }
    return limit;
}
// A reverse or cross-slope ray can enter and leave several peat banks.
// Traverse by increasing distance, stopping at the first solid surface
// or the water plane. Refine the crossing against the same filtered bed.
float marshTrace(vec3 eye, vec3 ray, float start, float stop, float extent) {
    float first = start;
    float last = stop;
    if (eye.y>8.41) {
        if (ray.y>=-0.00001) { return stop; }
        first = max(start,(eye.y-8.41)/(-ray.y));
    } else if (ray.y>0.00001) {
        last = min(stop,(8.41-eye.y)/ray.y);
    }
    if (first>=last) { return stop; }
    float t = first;
    float prior = first;
    for (int j = 0; j<896; j++) {
        vec3 p = eye+ray*t;
        float gap = p.y-marshAt(p.xz,extent).x;
        if (gap<0.0) {
            for (int b = 0; b<9; b++) {
                float q = 0.5*(prior+t);
                vec3 m = eye+ray*q;
                if (m.y>marshAt(m.xz,extent).x) { prior = q; } else { t = q; }
            }
            return t;
        }
        if (t>=last) { break; }
        prior = t;
        float advanceT = 0.005+0.00046*(t-first)+0.126*gap;
        if (j>=704) { advanceT = max(advanceT,0.72); }
        t = min(last,t+advanceT);
    }
    return stop;
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float extent = relayView();
    float water = min(140.0,eye.y/max(0.0001,-ray.y));
    float land = water;
    float stop = min(water,60.0+76.0*extent);

    // Strip bounds are valid only inside the original projection. A ray
    // that stays there uses the authored traversal through the near hills.
    bool runway = ray.z>0.0001 && eye.z<=0.0 && eye.z>=-2.9 && abs(eye.x)<=4.77;
    runway = runway && abs(ray.x)<=1.13*ray.z && abs(eye.x-eye.z*ray.x/max(0.0001,ray.z))<=4.77;
    float first = 0.0;
    if (runway || extent<=0.0) {
        land = terrain(eye,ray,water);
        first = 60.0;
    }
    if (extent>0.0 && land==water && first<stop) {
        float hit = marshTrace(eye,ray,first,stop,extent);
        if (hit<stop) { return vec4(hit,0.0,1.0,1.0); }
    }
    if (land==water && water<62.0+74.0*extent && marshAt(eye.xz+ray.xz*water,extent).x<0.002) {
        return vec4(water,1.0,0.0,1.0);
    }
    return vec4(land,0.0,0.0,1.0);
}

void main() { fragColor = draw(v_texCoord); }
