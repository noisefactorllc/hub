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
uniform float umbra;
uniform float storm;
uniform float corona;
uniform float current;
uniform float flux;
uniform float lift;
uniform float mercury;
uniform float roughness;
uniform float dustfall;
uniform float focus;
uniform sampler2D mistTex;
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

float bell(float x) { return exp(-x*x); }
float clockPhase() { return 6.28318530718*fract(time); }

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
float magView() {
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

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

float atlasAngle() {
    // Once a ray can cross a pole, sample the entire circumference.
    return mix(2.431,6.28318530718,magView());
}

vec3 shotEye() {
    float t = clockPhase();
    float x = 2.18*(travel-0.5)+0.366*sin(2.0*t);
    float y = 1.614+0.761*(altitude-0.5)+0.053*sin(t*3.0);
    float z = 2.99*(approach-0.5);
    return vec3(x,y,z);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    // Follow the rising basalt beyond the river with a smooth lower bound.
    float radius = length(eye.xz);
    if (radius>20.0) {
        float scale = (20.0+10.0*(radius-20.0)/(radius-10.0))/radius;
        eye.x *= scale;
        eye.z *= scale;
    }
    float bank = abs(eye.x)+2.1;
    float clearance = 1.15+0.93*smoothstep(2.1,14.0,length(eye.xz))*smoothstep(2.21,11.71,bank)
        +2.78*smoothstep(3.1,19.0,bank)*smoothstep(7.71,27.17,abs(eye.z));
    if (eye.y<clearance+0.16) {
        float floorY = clearance+0.0256/(clearance+0.32-eye.y);
        eye.y = mix(eye.y,floorY,smoothstep(0.0,0.11,length(eye-shotEye())));
    }
    if (eye.y>7.0) { eye.y = 7.0+5.0*(eye.y-7.0)/(eye.y-2.0); }
    return eye;
}

vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float up = 1.0-smoothstep(0.62,1.55,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.188);
    p = turn(p,0.032*sin(2.0*t+0.451));
    vec2 yz = turn(vec2(p.y,0.967-0.437*up-0.061*(approach-0.5)),-0.003+0.064*(altitude-0.5)+0.024*cos(t+0.17));
    vec2 xz = turn(vec2(p.x,yz.y),0.127*(travel-0.5)+0.079*up+0.056*sin(t));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
float ridge(float d, float w) { return exp(-sq(d/w)); }

vec3 eclipseAxis(float t) {
    return normalize(vec3(0.342+0.026*cos(t),0.332+0.019*sin(t),1.0));
}

vec4 clouds(vec2 p) {
    vec2 uv = fract(p)*512.0-vec2(0.5);
    ivec2 a = (ivec2(floor(uv))+ivec2(512))%ivec2(512);
    ivec2 b = (a+ivec2(1))%ivec2(512);
    vec4 x = texelFetch(mistTex,a,0);
    vec4 y = texelFetch(mistTex,ivec2(b.x,a.y),0);
    vec4 z = texelFetch(mistTex,ivec2(a.x,b.y),0);
    vec4 w = texelFetch(mistTex,b,0);
    vec2 f = fract(uv);
    return mix(mix(x,y,f.x),mix(z,w,f.x),f.y);
}

float arete(vec2 p, vec2 summit, vec2 span, float height) {
    vec2 q = (p-summit)/span;
    q.x += 0.113*q.y+0.071*sin(q.y*6.21);
    q.y += 0.089*sin(2.91*q.x);
    float cone = length(q)*0.47+(abs(q.x)+abs(q.y))*0.439+0.137*q.x+0.059*sin(q.x*7.41)*cos(q.y*8.31);
    return height*max(0.0,1.0-cone);
}
// Radial sections through the mountains in world metres. Store
// angular elevation along the ray, keeping occlusion in depth order.
vec4 rangeAuthored(vec2 pixel) {
    float theta = (pixel.x/1536.0-0.5)*atlasAngle();
    float r = 22.0+pixel.y*0.57;
    vec3 eye = camera();
    vec2 p = eye.xz+r*vec2(sin(theta),cos(theta));
    vec4 warp = clouds(p*0.0113);
    vec2 q = p+2.891*(warp.xy-vec2(0.5));
    float summit = arete(q,vec2(-55.1,71.0),vec2(31.1,23.1),10.93);
    summit = max(summit,arete(q,vec2(-34.1,76.7),vec2(21.67,19.1),10.18));
    summit = max(summit,arete(q,vec2(-21.911,113.3),vec2(16.73,21.0),8.281));
    summit = max(summit,arete(q,vec2(-2.019,71.3),vec2(16.71,17.91),6.33));
    summit = max(summit,arete(q,vec2(2.4,77.07),vec2(16.11,13.97),12.91));
    summit = max(summit,arete(q,vec2(32.77,81.7),vec2(16.57,19.93),16.71));
    summit = max(summit,arete(q,vec2(60.73,82.1),vec2(30.11,24.3),23.317));
    summit = max(summit,arete(q,vec2(-29.1,111.3),vec2(11.113,17.0),6.833));
    summit = max(summit,arete(q,vec2(-11.03,103.3),vec2(11.11,15.0),7.783));
    float valley = 0.047*abs(p.x+0.213*p.y)+0.011*p.y;
    float ridge = 0.067*abs(q.x+0.173*q.y)+1.137*abs(sin(q.x*0.291));
    summit = max(summit,arete(q,vec2(-45.1,69.3),vec2(16.31,23.17),11.717));
    summit = max(summit,arete(q,vec2(15.7,71.7),vec2(13.71,17.1),11.21));
    summit = max(summit,arete(q,vec2(38.1,72.1),vec2(13.1,16.4),15.0));
    float slope = max(valley,0.297*abs(p.x+0.112*p.y)-0.137*p.y);
    slope += 0.387*ridge*smoothstep(19.0,36.0,r);
    float flanks = abs(p.x+0.153*p.y);
    float bank = max(0.0,flanks-5.17)*(0.111+0.031*cos(p.y*0.571)+0.069*(warp.x-0.5));
    float lip = smoothstep(22.0,33.71,r)*(1.0-smoothstep(41.717,53.177,r));
    float hill = bank*lip + smoothstep(22.0,38.0,r)*(0.377+0.371*ridge+0.327*sin(q.x*0.37));
    summit = max(summit,arete(q,vec2(45.1,68.0),vec2(19.3,15.4),13.717));
    summit = max(summit,arete(q,vec2(11.3,52.77),vec2(17.1,11.39),7.117));
    summit = max(summit,arete(q,vec2(28.3,43.71),vec2(16.91,13.91),8.73));
    float terrain = max(summit,max(hill,0.431*slope*smoothstep(21.0,41.0,r)));
    vec4 rock = clouds(q*0.0531+0.021*warp.xy);
    float crest = 1.0-abs(rock.x*2.0-1.0);
    float detail = 0.869*(warp.z-0.5)+0.53*(warp.w-0.5)+0.61*(crest-0.69)+0.373*(rock.z-0.5)+0.291*(rock.w-0.5);
    float snow = smoothstep(0.173,0.519,r/113.0)*smoothstep(0.0,0.217,summit/21.0);
    terrain += (0.371+sqrt(max(0.0,terrain))*0.471)*detail*(0.533+0.73*snow);
    return vec4((terrain-eye.y)/r,terrain,snow,crest);
}

vec4 rangeRing(vec2 pixel) {
    float theta = (pixel.x / 1536.0 - 0.5) * atlasAngle();
    float r = 22.0 + pixel.y * 0.57;
    vec3 eye = camera();
    vec2 p = eye.xz + r * vec2(sin(theta), cos(theta));
    vec4 warp = clouds(p * 0.0113);
    vec2 q = p + 2.891 * (warp.xy - vec2(0.5));
    float summit = arete(q, vec2(-55.1, 71.0), vec2(31.1, 23.1), 10.93);
    summit = max(summit, arete(q, vec2(-34.1, 76.7), vec2(21.67, 19.1), 10.18));
    summit = max(summit, arete(q, vec2(-21.911, 113.3), vec2(16.73, 21.0), 8.281));
    summit = max(summit, arete(q, vec2(-2.019, 71.3), vec2(16.71, 17.91), 6.33));
    summit = max(summit, arete(q, vec2(2.4, 77.07), vec2(16.11, 13.97), 12.91));
    summit = max(summit, arete(q, vec2(32.77, 81.7), vec2(16.57, 19.93), 16.71));
    summit = max(summit, arete(q, vec2(60.73, 82.1), vec2(30.11, 24.3), 23.317));
    summit = max(summit, arete(q, vec2(-29.1, 111.3), vec2(11.113, 17.0), 6.833));
    summit = max(summit, arete(q, vec2(-11.03, 103.3), vec2(11.11, 15.0), 7.783));
    summit = max(summit, arete(q, vec2(-45.1, 69.3), vec2(16.31, 23.17), 11.717));
    summit = max(summit, arete(q, vec2(15.7, 71.7), vec2(13.71, 17.1), 11.21));
    summit = max(summit, arete(q, vec2(38.1, 72.1), vec2(13.1, 16.4), 15.0));
    summit = max(summit, arete(q, vec2(45.1, 68.0), vec2(19.3, 15.4), 13.717));
    summit = max(summit, arete(q, vec2(11.3, 52.77), vec2(17.1, 11.39), 7.117));
    summit = max(summit, arete(q, vec2(28.3, 43.71), vec2(16.91, 13.91), 8.73));
    summit = max(summit, arete(q, vec2(74.0, 34.0), vec2(26.0, 22.0), 18.4));
    summit = max(summit, arete(q, vec2(68.0, 4.0), vec2(22.0, 24.0), 15.6));
    summit = max(summit, arete(q, vec2(96.0, 12.0), vec2(28.0, 25.0), 21.8));
    summit = max(summit, arete(q, vec2(78.0, -24.0), vec2(24.0, 21.0), 16.9));
    summit = max(summit, arete(q, vec2(52.0, -14.0), vec2(18.0, 16.0), 9.8));
    summit = max(summit, arete(q, vec2(58.0, -64.0), vec2(25.0, 23.0), 18.2));
    summit = max(summit, arete(q, vec2(28.0, -82.0), vec2(23.0, 21.0), 16.4));
    summit = max(summit, arete(q, vec2(12.0, -56.0), vec2(17.0, 16.0), 9.4));
    summit = max(summit, arete(q, vec2(2.0, -96.0), vec2(24.0, 22.0), 15.2));
    summit = max(summit, arete(q, vec2(-26.0, -92.0), vec2(22.0, 20.0), 13.8));
    summit = max(summit, arete(q, vec2(-54.0, -76.0), vec2(26.0, 23.0), 19.6));
    summit = max(summit, arete(q, vec2(-38.0, -52.0), vec2(18.0, 17.0), 10.6));
    summit = max(summit, arete(q, vec2(-82.0, -34.0), vec2(26.0, 24.0), 20.4));
    summit = max(summit, arete(q, vec2(-64.0, -6.0), vec2(21.0, 19.0), 13.7));
    summit = max(summit, arete(q, vec2(-94.0, 6.0), vec2(29.0, 25.0), 22.6));
    summit = max(summit, arete(q, vec2(-72.0, 28.0), vec2(24.0, 22.0), 16.8));
    summit = max(summit, arete(q, vec2(-48.0, 16.0), vec2(18.0, 16.0), 9.2));
    summit = max(summit, arete(q, vec2(-86.0, 52.0), vec2(27.0, 23.0), 18.9));
    vec4 rock = clouds(q * 0.0531 + 0.021 * warp.xy);
    float crest = 1.0 - abs(rock.x * 2.0 - 1.0);
    // Bounded volcanic caldera foothills (eliminating the linear -p.y/|p.x| side/rear wall).
    float passMask = 1.0 - 0.58 * exp(-sq((p.x + 0.24 * p.y) * 0.045));
    float basinRise = smoothstep(24.0, 74.0, r) * (2.6 + 3.4 * warp.x + 1.85 * abs(sin(q.x * 0.11 + q.y * 0.085))) * passMask;
    float nearSwell = smoothstep(22.0, 44.0, r) * (0.95 + 1.15 * warp.y + 0.65 * crest);
    float terrain = max(summit, max(basinRise, nearSwell));
    float detail = 0.869 * (warp.z - 0.5) + 0.53 * (warp.w - 0.5) + 0.61 * (crest - 0.69) + 0.373 * (rock.z - 0.5) + 0.291 * (rock.w - 0.5);
    float snow = smoothstep(0.173, 0.519, r / 113.0) * smoothstep(0.0, 0.217, summit / 21.0);
    terrain += (0.371 + sqrt(max(0.0, terrain)) * 0.471) * detail * (0.533 + 0.73 * snow);
    return vec4((terrain - eye.y) / r, terrain, snow, crest);
}

vec4 draw(vec2 pixel) {
    if (!rigChanged()) {
        return rangeAuthored(pixel);
    }
    float spread = smoothstep(0.0, 0.45, length(viewMatrix[2].xyz - vec3(0.0, 0.0, 1.0)) + max(0.0, viewTanHalfFov / 0.5773502691896258 - 1.0) + 0.08 * length(viewMatrix[3].xyz - vec3(0.0, 0.0, -5.0)));
    float theta = (pixel.x / 1536.0 - 0.5) * atlasAngle();
    float r = 22.0 + pixel.y * 0.57;
    vec3 eye = camera();
    vec2 p = eye.xz + r * vec2(sin(theta), cos(theta));
    vec2 pDir = p / sqrt(max(1.0, dot(p, p)));
    float fwdCone = smoothstep(0.24, 0.62, pDir.y) * (1.0 - smoothstep(0.84, 1.32, abs(p.x) / max(1.0, p.y)));
    float w = mix(1.0, fwdCone, spread);
    if (w >= 0.9999) {
        return rangeAuthored(pixel);
    }
    if (w <= 0.0001) {
        return rangeRing(pixel);
    }
    return mix(rangeRing(pixel), rangeAuthored(pixel), w);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
