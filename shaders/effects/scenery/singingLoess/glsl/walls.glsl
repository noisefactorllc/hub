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
uniform float suspension;
uniform float striation;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool moved;
float viewShift = 0.0;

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

// 0 in the original shot, 1 after the first degrees of a turn.
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
// Behind the shot the canyon runs back into itself, mirrored. It bends round
// there, so no crease shows where both halves meet.
float bent(float z) {
    float far = abs(z);
    if (!moved || far >= 1.2) { return far; }
    return mix(far,0.5*(far*far/1.2+1.2),viewShift);
}
float sq(float a) { return a*a; }

float passage(float z) {
    float a = 0.25*z+6.28318530718*fract(time);
    return 0.611*sin(2.0*a)+0.321*sin(3.0*a+0.713)+0.157*sin(5.0*a-0.617);
}

vec3 camera() {
    float phase = 6.28318530718*fract(time);
    float z = 0.571+0.397*(approach-0.5);
    float x = mix(passage(z),passage(5.37),0.433)+0.25*(travel-0.5)+0.109*sin(3.0*phase);
    return vec3(x,1.041+0.56*altitude+0.079*cos(3.0*phase),z);
}

vec2 shaftBase() {
    return vec2(passage(5.37)+0.923,5.37);
}

// Paired ledges. The strata are anchored to the same periodic rock
// as the particles. Vertical offsets move the undercuts and their rims.
float jamb(float y, float a, float s) {
    float p = y+0.51*sin(5.0*a+1.31*s+0.51*y)+0.19*sin(7.0*a+0.83*y*s);
    float layer = p+0.163*sin(1.61*y+3.0*a)+0.23*s;
    float undercut = sin(2.73*layer+0.417*sin(3.81*layer));
    float flute = 0.519*sin(3.0*a+1.33*s+1.11*y)+0.317*sin(6.0*a+0.971*p);
    float rib = 0.5+0.5*sin(layer*8.71+0.39*sin(9.0*a));
    float fold = 0.353*undercut+0.111*sq(rib)+0.113*flute;
    return flute+fold+striation*0.043*sin(26.7*layer+0.87*sin(19.0*a));
}

vec4 draw(vec2 pixel) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    float z = floor(pixel.x)*0.05;
    if (moved) { z = bent(z); }
    float y = floor(pixel.y)*0.05;
    float a = 0.25*z+6.28318530718*fract(time);
    float run = passage(z);
    float upper = smoothstep(2.29,6.17,y);
    float drift = 0.261*sin(0.81*y+5.0*a)+0.13*(suspension-0.5);
    float span = 1.711+0.317*cos(4.0*a+0.71*y)+0.237*sin(1.71*y+3.0*a);
    float foot = 0.179*exp(-sq(1.97*y));
    float neckZ = smoothstep(4.1,14.7,z);
    float width = span-0.23*upper-foot-0.691*neckZ;
    float left = max(1.171-0.47*upper,width+0.817*jamb(y,a,-1.0));
    float right = max(1.171-0.47*upper,width+0.817*jamb(y,a,1.0));
    float roll = 0.39*sin(2.0*a+0.391*y+0.83*sin(4.0*a-0.97*y));
    float neck = smoothstep(4.0,5.7,y+0.719*sin(3.0*a-0.317*y));
    float center = mix(run,0.37*run+0.63*passage(5.37),0.69*(1.0-smoothstep(2.11,7.1,z)))+drift+roll*smoothstep(0.83,4.31,z)+neckZ*1.089*sin(0.893*z+1.51+0.29*sin(a));
    float screenL = 0.493*exp(-sq((z-3.97+0.69*y+0.637*sin(2.0*a))*0.911));
    float screenR = 0.297*exp(-sq((z-3.13-0.39*y-0.713*sin(3.0*a))*1.131));
    float direct = 1.0-smoothstep(5.7,14.3,z);
    float prop = 0.26*sin(0.95*z+0.89*y+0.27*sin(6.0*a));
    float course = mix(center,passage(5.37)+prop,0.631*smoothstep(1.13,4.7,z)*direct);
    vec2 lip = vec2(course-left+neck+screenL,course+right-neck-screenR);
    float eyeRelief = exp(-sq(0.639*(z-1.69)))*sq(0.5-0.5*cos(6.28318530718*fract(time)));
    lip.x -= eyeRelief*(0.719+0.317*sin(y*2.73+z*0.581)+0.109*sin(y*6.19+z*1.51));
    vec2 beam = shaftBase()+y*vec2(0.197,-0.137);
    float openSlot = 1.0-smoothstep(0.473,1.731,abs(z-beam.y));
    vec2 aperture = vec2(min(lip.x,beam.x-0.737),max(lip.y,beam.x+0.53));
    lip = mix(lip,aperture,openSlot);
    // Open the sightline into the well while keeping the foreground
    // shelves out of the moving column of sediment.
    float rel = clamp((z-0.57)/4.8,0.0,1.0);
    float arch = mix(camera().x,beam.x,rel);
    float influence = smoothstep(0.89,2.391,z)*(1.0-smoothstep(4.91,6.11,z));
    float limit = arch+0.311+0.071*sin(2.97*y+3.0*a)+0.097*cos(7.73*y+5.0*a);
    float ceiling = smoothstep(0.0,0.493,limit-lip.y);
    lip.y += influence*ceiling*(limit-lip.y);
    float roof = smoothstep(2.97,4.13,y+0.41*sin(2.0*a));
    float gap = smoothstep(6.7,9.81,z)*(1.0-smoothstep(10.17,13.31,z));
    float well = passage(5.37)-0.29+0.13*sin(2.79*y+0.61*z);
    lip.x = mix(lip.x,min(lip.x,well-0.51),gap);
    lip.y = mix(lip.y,max(lip.y,well+0.47),gap);
    float frame = mix(center,beam.x,openSlot);
    lip = mix(lip,vec2(frame)+vec2(1.0,-1.0)*(0.371-0.693*openSlot),roof);
    return vec4(lip,0.0,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
