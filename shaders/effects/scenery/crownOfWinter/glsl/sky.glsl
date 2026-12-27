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
uniform highp sampler2D sheetTex;
in vec2 v_texCoord;
out vec4 fragColor;

float phaseAngle() {
    return 6.28318530718*fract(time);
}

float zoom() {
    return mix(1.083,1.346,approach);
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

vec2 projectView(vec2 pixel) {
    float span = max(1.0,1.03*resolution.y/resolution.x);
    return (pixel-vec2(0.5,0.211+0.052*altitude)*resolution)*span/resolution.y;
}

vec4 field(vec2 p) {
    vec2 g = fract(p)*512.0;
    ivec2 i = ivec2(floor(g));
    ivec2 j = (i+ivec2(1)) & ivec2(511);
    vec2 f = fract(g);
    return mix(mix(texelFetch(weatherTex,i,0),texelFetch(weatherTex,ivec2(j.x,i.y),0),f.x),
               mix(texelFetch(weatherTex,ivec2(i.x,j.y),0),texelFetch(weatherTex,j,0),f.x),f.y);
}

// Match the slope and the angular derivative of the forward chart,
// then ease into uniform sampling along the outer arc.
float polarArc(float edge, float angle) {
    return edge+angle*(1.0+edge*edge/(1.0+6.0*angle));
}

// Treat the atlas as a continuous ring of columns. Interpolate adjoining
// folds across band boundaries as well as within a band.
ivec2 foldAddress(int index, int width, bool reversed) {
    int column = (index+5*width)%(5*width);
    int panel = column/width;
    if (reversed) { panel = 4-panel; }
    return ivec2(column%width,panel*72);
}

vec2 iceVeil(vec2 p, float ph) {
    vec2 drift = vec2(sin(ph),cos(ph));
    float veil = field(vec2(p.x*0.23,p.y*1.78)+0.04*drift).r;
    float streak = field(vec2(p.x*0.68,p.y*3.4)+0.08*drift).r;
    float frost = smoothstep(0.39,0.83,0.58*veil+0.42*streak);
    float cloud = field(vec2(0.46*p.x,4.8*p.y)+0.22*(vec2(veil,streak)-vec2(0.5))+0.047*drift).r;
    float rayX = p.x*(1.0-0.17*p.y)+0.057*sin(ph)+0.031*p.y;
    vec2 fibre = field(vec2(rayX*3.36+0.018*cos(ph*2.0),0.62+0.016*sin(ph))).rg;
    float ray = smoothstep(0.33,0.87,0.24*fibre.x+0.76*fibre.y);
    return vec2(frost*(0.17+0.98*cloud),ray);
}

// Only the foreground haze and auroral emission belong ahead of the moon.
vec4 draw(vec2 uv) {
    vec2 p = projectView(uv*resolution);
    int width = int(textureSize(sheetTex,0).x);
    float column = floor(uv.x*float(width));
    float seam = 0.0;
    float offset = 0.0;
    if (rigChanged()) {
        vec3 beam = normalize(rigRay(p));
        float horizontal = length(beam.xz);
        if (horizontal<0.00001) { return vec4(0.0,0.0,0.0,1.0); }
        float edge = 0.5*max(1.03,resolution.x/resolution.y);
        if (abs(beam.x)<=edge*beam.z) {
            p = beam.xy/beam.z;
            column = (p.x/(2.0*edge)+0.5)*float(width)-0.5;
            // Release the original nearest-column sampling as the lens moves.
            float origin = floor(uv.x*float(width));
            float shift = (p.x-projectView(uv*resolution).x)*float(width)/(2.0*edge);
            column = mix(origin+shift,column,smoothstep(0.0,0.12,rigMotion()));
        } else {
            float arc = atan(beam.x,beam.z);
            float angle = max(0.0,abs(arc)-atan(edge));
            float extent = polarArc(edge,3.14159265359-atan(edge));
            float x = polarArc(edge,angle);
            float across = (extent-x)/(extent-edge);
            column = (3.0-2.0*sign(arc)*across)*float(width)-0.5;
            seam = 0.5*(1.0-smoothstep(0.0,0.19,across));
            offset = 2.0*sign(arc)*extent;
            // Ease the slant at the edge of the projected sheet to the
            // true elevation, matching the incoming vertical scale.
            float secant = length(vec2(1.0,edge));
            float u = 1.0-smoothstep(0.0,0.69,angle);
            float v = max(0.0,1.0-angle/0.69);
            float scale = 1.0+(secant-1.0)*u+secant*edge*angle*v*v;
            p = vec2(sign(arc)*x,scale*beam.y/horizontal);
        }
    }
    float ceiling = max(2.0,0.79*max(1.0,1.03*resolution.y/resolution.x));
    if (p.y< -0.012 || p.y>ceiling+0.42) { return vec4(0.0,0.0,0.0,1.0); }
    p.x += 0.08*(travel-0.5);
    float ph = phaseAngle();
    bool reversed = texelFetch(sheetTex,ivec2(0,0),0).w>0.5;
    int first = int(floor(column));
    ivec2 left = foldAddress(first,width,reversed);
    ivec2 right = foldAddress(first+1,width,reversed);
    float amount = fract(column);
    vec3 light = vec3(0.0);
    vec4 nearFold = vec4(0.0);
    for (int i = 0; i < 72; i++) {
        vec4 fold = texelFetch(sheetTex,left+ivec2(0,i),0);
        if (amount>0.0) {
            fold = mix(fold,texelFetch(sheetTex,right+ivec2(0,i),0),amount);
        }
        float s = fold.w;
        if (s<0.013) { nearFold = fold; }
        float band = exp(-92.0*max(0.0,p.y-fold.x)-34.0*max(0.0,fold.x-p.y))+0.46*exp(-62.0*abs(p.y-fold.y));
        vec3 tint = mix(vec3(0.014,1.27,0.44),vec3(0.013,0.83,0.94),smoothstep(0.02,0.22,s));
        tint = mix(tint,vec3(0.44,0.134,0.77),smoothstep(0.15,0.45,s));
        light += 0.63*tint*fold.z*band;
    }
    vec2 haze = iceVeil(p,ph);
    if (seam>0.0) { haze = mix(haze,iceVeil(p-vec2(offset,0.0),ph),seam); }
    vec3 air = vec3(0.14,0.178,0.233)*haze.x*(1.0-smoothstep(0.23,0.61,p.y));
    // Resolve separated rays and a pink lower edge at the front of the
    // sheet. Fan rays towards a common magnetic zenith above the frame.
    float dy = p.y-nearFold.x;
    float ray = haze.y;
    float hem = exp(-205.0*abs(dy+0.006));
    float fall = smoothstep(-0.028,0.026,dy)*exp(-10.0*max(0.0,dy));
    float density = 0.4+min(1.31,nearFold.z);
    light *= 0.53+1.24*ray;
    light += density*vec3(0.93,0.061,0.48)*hem*(0.22+0.92*ray);
    light += density*mix(vec3(0.09,0.92,0.56),vec3(0.53,0.14,0.87),smoothstep(0.0,0.19,dy))*fall*ray;
    air += (0.026+0.181*power)*light;
    return vec4(air*(1.0-smoothstep(ceiling,ceiling+0.42,p.y)),1.0);
}

void main() { fragColor = draw(v_texCoord); }
