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
uniform float curtain;
uniform float braid;
uniform float power;
uniform float beacon;
uniform float ripples;
uniform float wind;
uniform float snow;
uniform float focus;
uniform highp sampler2D weatherTex;
out vec4 fragColor;

vec4 field(vec2 p) {
    vec2 g = fract(p)*512.0;
    ivec2 i = ivec2(floor(g));
    ivec2 j = (i+ivec2(1)) & ivec2(511);
    vec2 f = fract(g);
    return mix(mix(texelFetch(weatherTex,i,0),texelFetch(weatherTex,ivec2(j.x,i.y),0),f.x),
               mix(texelFetch(weatherTex,ivec2(i.x,j.y),0),texelFetch(weatherTex,j,0),f.x),f.y);
}

// Cross sections through a single folded relief. The horizontal coordinate
// follows the eye ray, so a section can be shared by every pixel in the column.
float arete(vec2 arm, float skew) {
    vec2 sloped = vec2(arm.x+arm.y*skew,arm.y-0.21*arm.x);
    vec2 ridge = abs(sloped);
    float cliff = max(ridge.x+0.23*ridge.y,0.59*ridge.x+0.71*ridge.y);
    return max(cliff,0.32*ridge.x+1.36*ridge.y);
}

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

float rigDivide(float d) {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

float rigMotion() {
    float shift = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    float arc = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    arc = max(arc,length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0)));
    return smoothstep(0.0,0.76,max(shift,max(arc,abs(rigFov()-1.0))));
}

vec3 rigEye() {
    vec3 pos = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.8);
    // The authored horizon sits on the water. Leave the surface
    // gradually and retain a little clearance on low tracking moves.
    float under = min(0.0,pos.y);
    pos.y = max(0.0,pos.y)+rigMotion()*(0.31+0.43*exp(under*2.31));
    // Cross the snow banks above their trees. Follow the same
    // travel offset as the near shore and leave the channel clear.
    vec2 bank = pos.xz+vec2((travel-0.5)*1.16,0.0);
    float radius = length(bank);
    float coast = max(abs(bank.x)-1.36-0.204*abs(bank.y-0.84),-bank.y-4.29);
    float canopy = smoothstep(3.25,5.08,radius)*(1.0-smoothstep(11.45,13.5,radius));
    float ground = rigMotion()*(0.46+2.94*canopy)*smoothstep(-1.32,-0.24,coast);
    float lift = max(0.0,ground-pos.y);
    pos.y += lift*lift/(lift+0.032);
    // Rise over the roofs when crossing the island.
    float lateral = min(1.0,resolution.x/(1.14*resolution.y));
    vec2 q = (pos.xz-vec2(0.0,16.0))/(16.0*mix(1.083,1.346,approach));
    q.x += (-0.003+0.233*(travel-0.5))*lateral;
    float outerWall = 1.0-smoothstep(0.94,1.41,max(abs(q.x)/0.352,abs(q.y)/0.182));
    float keep = 1.0-smoothstep(0.0,1.0,length((q-vec2(0.037,0.062))/vec2(0.346,0.267)));
    float rise = max(0.0,outerWall*(0.217+0.337*keep)*16.0*mix(1.083,1.346,approach)-pos.y);
    pos.y += rise*rise/(rise+0.086);
    return pos;
}

vec3 rigRay(vec2 screenPos) {
    return rigDirection(vec3(screenPos * rigFov() + vec2(0.0,0.0),1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Intersect the program ray with each authored layer in its own depth plane.
vec2 rigAtDepth(vec2 screenPos, float distanceZ) {
    if (!rigChanged()) { return screenPos; }
    vec3 eyePos = rigEye();
    vec3 dir = rigRay(screenPos);
    float travelZ = (distanceZ*1.0-eyePos.z)/rigDivide(dir.z);
    if (travelZ<=0.0) { return vec2(8.0); }
    return (eyePos.xy+travelZ*dir.xy)/distanceZ-vec2(0.0,0.0);
}

vec2 rigDistant(vec2 screenPos) {
    if (!rigChanged()) { return screenPos; }
    vec3 dir = normalize(rigRay(screenPos));
    float horizontal = length(dir.xz);
    float azimuth = 0.0;
    if (horizontal>0.00001) { azimuth = atan(dir.x,dir.z); }
    vec2 dome = vec2(azimuth,dir.y/max(0.17,horizontal));
    float facing = dir.z/max(0.00001,horizontal);
    return mix(dome,dir.xy/max(0.081,dir.z),smoothstep(0.19,0.52,facing)*smoothstep(0.13,0.35,horizontal));
}

// The height atlas spans the horizontal support of the entire frustum.
// A tilted lens can look over a pole, requiring a full circle of columns.
vec4 rangeFrame() {
    float span = max(1.0,1.03*resolution.y/resolution.x);
    float low = 0.211+0.052*altitude;
    vec2 f = rigRay(vec2(0.0)).xz;
    vec2 r = rigRay(vec2(0.5*span*resolution.x/resolution.y,0.0)).xz-f;
    vec2 u = rigRay(vec2(0.0,span)).xz-f;
    vec2 front = vec2(0.0,1.0);
    if (length(f)>0.00001) { front = normalize(f); }
    vec2 side = vec2(front.y,-front.x);
    float along = length(f)-abs(dot(r,front))+min(-low*dot(u,front),(1.0-low)*dot(u,front));
    float across = abs(dot(r,side))+(1.0-low)*abs(dot(u,side));
    float slope = max(0.0001,across/max(0.08,along));
    float circle = 1.0-smoothstep(0.08,0.65,along);
    float curve = mix(slope,0.12,circle);
    float sweep = mix(atan(slope),3.14159265359,circle);
    if (length(f)<0.08) { front = vec2(0.0,1.0); }
    return vec4(front,curve,sweep/atan(curve));
}

// Near the authored valley preserve its rectilinear scale exactly.
float rangeScale(vec2 bearing) {
    return mix(0.79,bearing.y,smoothstep(0.12,0.65,bearing.y));
}

// Intersect the concentric relief samples in front-to-back order.
// Outside the basin, trace both sides of the mountains along the chord.
vec2 rangeSlice(vec2 origin, vec2 dir, float slice) {
    float along = dot(origin,dir);
    float lateral = origin.x*dir.y-origin.y*dir.x;
    float farR = 160.0;
    float radius = 28.0+132.0*slice;
    float extent = length(origin);
    float walk = sqrt(max(0.0,radius*radius-lateral*lateral))-along;
    if (extent>25.5) {
        float chord = sqrt(max(0.0,farR*farR-lateral*lateral));
        float start = max(0.025,-along-chord);
        float stop = max(start,-along+chord);
        walk = mix(walk,mix(start,stop,slice),smoothstep(25.5,28.0,extent));
        radius = length(origin+dir*walk);
    }
    return vec2(max(0.025,walk),radius);
}

// Give each outlying summit a tangent direction on the same relief.
float buttress(vec2 bearing, vec2 axis, vec2 arm, float depth, float skew) {
    float side = bearing.x*axis.y-bearing.y*axis.x;
    vec2 delta = arm+vec2(side*depth,0.0);
    return arete(delta,skew)+max(0.0,0.48-dot(bearing,axis))*3.0;
}

vec4 draw(vec2 pixel) {
    vec2 dims = resolution;
    float u = (pixel.x/resolution.x-0.5)*max(1.03,dims.x/dims.y);
    float z = (pixel.y-0.5)/191.0;
    float depth = 0.97+0.68*z-0.065*approach;
    float x = u*depth+0.323*(travel-0.5);
    vec2 bearing = vec2(0.0,1.0);
    float flank = 0.0;
    float slopeScale = 1.0;
    float eyeHeight = 0.0;
    float bendZ = 0.0;
    if (rigChanged()) {
        vec4 frame = rangeFrame();
        float tangent = (2.0*pixel.x/resolution.x-1.0)*frame.z;
        vec2 dir = normalize(vec2(tangent,1.0));
        if (frame.w>1.000001) {
            float yaw = atan(tangent)*frame.w;
            dir = vec2(sin(yaw),cos(yaw));
        }
        dir = frame.xy*dir.y+vec2(frame.y,-frame.x)*dir.x;
        vec3 eye = rigEye();
        vec2 path = rangeSlice(eye.xz,dir,z);
        if (path.y<27.99 || path.y>160.01) { return vec4(-8192.0,0.0,0.0,0.0); }
        bearing = (eye.xz+dir*path.x)/path.y;
        float scale = rangeScale(bearing);
        z = clamp((path.y-28.0)/132.0,0.0,1.0);
        depth = 0.97+0.68*z-0.065*approach;
        x = bearing.x*depth/scale+0.323*(travel-0.5);
        eyeHeight = eye.y/(path.x*rangeScale(dir));
        slopeScale = (path.y/path.x)*(scale/rangeScale(dir));
        flank = 1.0-smoothstep(0.32,0.65,bearing.y);
        bendZ = max(0.0,0.65-bearing.y)*(1.19+0.21*z);
    }
    vec2 xy = vec2(x,z+bendZ);
    vec2 bend = field(xy*vec2(0.51,0.71)+vec2(0.3,0.17)).rg-vec2(0.5);
    vec2 eroded = xy+vec2(0.097,0.065)*bend;
    vec2 coarse = field(eroded*vec2(1.27,1.37)+vec2(0.03,0.57)).rg;
    vec2 fracture = field(eroded*vec2(3.43,2.8)+vec2(0.53,0.11)).rg;
    vec2 grain = field(xy*vec2(10.1,5.1)+vec2(0.06,0.71)).rg;
    vec2 ridge = eroded+0.011*(fracture-vec2(0.5));
    ridge.y -= bendZ;
    float rear = 0.39+0.39*bend.x+0.16*(coarse.r-0.5)-1.67*abs(ridge.y-0.88);
    float west = 0.612-1.34*arete(ridge-vec2(-0.715,0.638),-0.43);
    float east = 0.511-0.99*arete(ridge-vec2(0.91,0.72),0.71);
    float saddle = 0.369-0.91*arete(ridge-vec2(0.59,0.588),-0.56);
    float nearWest = 0.39-0.82*arete(ridge-vec2(-0.99,0.34),0.48);
    float nearEast = 0.28-0.69*arete(ridge-vec2(0.77,0.25),-0.44);
    float mountain = max(max(max(west,east),saddle),max(nearWest,nearEast));
    if (flank>0.0) {
        vec2 arm = vec2(ridge.x-x+0.323*(travel-0.5),ridge.y);
        float rise = 0.512-1.03*buttress(bearing,vec2(0.943,0.333),arm-vec2(0.0,0.58),depth,0.31);
        rise = max(rise,0.437-0.94*buttress(bearing,vec2(0.964,-0.266),arm-vec2(0.0,0.42),depth,-0.47));
        rise = max(rise,0.694-1.28*buttress(bearing,vec2(0.648,-0.762),arm-vec2(0.0,0.73),depth,0.53));
        rise = max(rise,0.447-0.81*buttress(bearing,vec2(0.145,-0.989),arm-vec2(0.0,0.40),depth,0.14));
        rise = max(rise,0.581-0.99*buttress(bearing,vec2(-0.304,-0.953),arm-vec2(0.0,0.69),depth,-0.56));
        rise = max(rise,0.366-0.87*buttress(bearing,vec2(-0.743,-0.669),arm-vec2(0.0,0.31),depth,-0.37));
        rise = max(rise,0.657-1.16*buttress(bearing,vec2(-0.951,-0.309),arm-vec2(0.0,0.62),depth,0.38));
        rise = max(rise,0.419-0.74*buttress(bearing,vec2(-0.971,0.239),arm-vec2(0.0,0.36),depth,-0.64));
        mountain = mix(mountain,rise,flank);
    }
    float facet = 1.0-abs(2.0*coarse.x-1.0);
    float couloir = 1.0-abs(2.0*fracture.x-1.0);
    float base = 0.058+0.124*smoothstep(0.27,0.91,abs(x))+0.23*bend.x-0.78*abs(z-0.27);
    float h = max(base,max(rear,mountain));
    h += 0.066*(facet-0.75)+0.014*(couloir-0.74)+0.008*(grain.r-0.48);
    h -= (0.047+0.019*altitude)*(1.0-z);
    h = min(h,-0.036+1.24*z);
    if (rigChanged()) {
        float edge = smoothstep(130.0,160.0,length(rigEye().xz));
        h = mix(h,min(h,7.9*(1.0-z)-0.02),edge);
        return vec4(h/depth*slopeScale-eyeHeight,x,coarse.y,grain.y);
    }
    return vec4(h/depth,x,coarse.y,grain.y);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
