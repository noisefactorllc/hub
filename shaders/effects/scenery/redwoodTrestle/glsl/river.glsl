#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunbeams;
uniform float mist;
uniform float foliage;
uniform float water;
uniform float warmth;
uniform sampler2D landTex;
uniform sampler2D peakTex;
uniform sampler2D rangeTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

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

float timberView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}


float sat(float x) { return clamp(x, 0.0, 1.0); }

// Gently meandering coastal redwood ravine creek centerline.
float creekCenterX(float pzLin) {
    float a = pzLin * (TAU / PERIOD_Z);
    return 0.72 * sin(a) - 0.28 * cos(2.0 * a + 0.6);
}

// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
// Extend the channel's rocky upper slopes with staggered strips
// outside the existing banks. The longitudinal wrap stays unchanged.
vec4 ravineVertex(ivec2 cell) {
    int y = (cell.y%768+768)%768;
    if (cell.x>=0 && cell.x<512) { return texelFetch(landTex,ivec2(cell.x,y),0); }
    int strip = int(floor(float(cell.x-64)/448.0));
    int x = cell.x-strip*448;
    int z = ((y+strip*288)%768+768)%768;
    vec4 h = texelFetch(landTex,ivec2(x,z),0);
    if (x>448) {
        vec4 nextBank = texelFetch(landTex,ivec2(x-448,(z+288)%768),0);
        h = mix(h,nextBank,smoothstep(448.0,511.0,float(x)));
    }
    h.x = 3.29+0.53*h.x;
    int edge = clamp(cell.x,0,511);
    float reach = smoothstep(0.0,32.0,float(abs(edge-cell.x)));
    return mix(texelFetch(landTex,ivec2(edge,y),0),h,reach);
}

float ravinePeak(ivec2 cell, int unit, int band) {
    int period = 768/unit;
    int y = (cell.y%period+period)%period;
    int scale = unit/8;
    int edge = clamp(cell.x,0,512/unit-1);
    float bank = texelFetch(peakTex,ivec2(edge,y)*scale,0)[band];
    if (cell.x>=0 && cell.x<512/unit-1) { return bank; }
    if (band==1 || band==3) { return 0.014; }
    int strip = int(floor(float(cell.x*unit-64)/448.0));
    int x = cell.x-strip*(448/unit);
    int z = ((y+strip*(288/unit))%period+period)%period;
    float h = texelFetch(peakTex,ivec2(x,z)*scale,0)[band];
    if (x>=448/unit) {
        h = max(h,texelFetch(peakTex,ivec2(x-448/unit,(z+288/unit)%period)*scale,0)[band]);
    }
    h = 3.29+0.53*h;
    if (cell.x*unit>= -32 && cell.x*unit<544) { h = max(h,bank); }
    return h;
}

float terrain(vec3 eye, vec3 ray, float limit, int layer) {
    vec2 gridOrigin = eye.xz*32.0+vec2(255.5,-0.5);
    vec2 velocity = ray.xz*32.0;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    float motion = timberView();
    bool outside = gridOrigin.x<0.001 || gridOrigin.x>510.999;
    if (outside && motion<=0.0) { return 180.0; }
    float span = min(limit,(mix(0.001,510.999,dir.x)-gridOrigin.x)*inv.x);
    if (motion>0.0) {
        if (outside) { span = 0.0; }
        span = mix(span,limit,motion);
    }
    float a = 0.0;
    vec2 slope = ray.xy/max(0.00001,ray.z);
    ivec2 tileId = ivec2(floor(slope*vec2(120.0,128.0)+vec2(192.0,128.0)));
    if (ray.z>0.0 && tileId.x>=0 && tileId.x<384 && tileId.y>=0 && tileId.y<256) {
        vec4 startAt = texelFetch(rangeTex,ivec2(tileId.x,tileId.y/4),0);
        a = max(0.0,startAt[tileId.y%4]/ray.z-0.00012);
    }
    if (layer==1 && eye.y>0.014) {
        if (ray.y>=0.0) { return 180.0; }
        a = max(a,(0.014-eye.y)/ray.y);
    }
    if (motion>0.0 && layer==0 && eye.y>7.71) {
        if (ray.y>=0.0) { return 180.0; }
        a = max(a,(7.71-eye.y)/ray.y);
    }
    float coarseTo = 0.0;
    float checkTo = 0.0;
    for (int k = 0; k<1650; k++) {
        if (a>=span) { break; }
        float h = eye.y+ray.y*a;
        if (ray.y>0.0 && h>7.71) { break; }
        vec2 g = gridOrigin+velocity*(a+0.000026);
        if (motion>0.0) { g += sign(velocity)*(0.00011*motion); }
        if (a>=checkTo-0.000001) {
            if (a>=coarseTo-0.000001) {
                vec2 block = floor(g*0.03125);
                vec2 edge = ((block+dir)*32.0-gridOrigin)*inv;
                if (velocity.x==0.0) { edge.x = span; }
                if (velocity.y==0.0) { edge.y = span; }
                coarseTo = min(span,min(edge.x,edge.y));
                float upper = ravinePeak(ivec2(block),32,layer+2);
                if (min(h,eye.y+ray.y*coarseTo)>upper) {
                    a = max(a+0.00001,coarseTo);
                    continue;
                }
            }
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-gridOrigin)*inv;
            if (velocity.x==0.0) { boundary.x = span; }
            if (velocity.y==0.0) { boundary.y = span; }
            checkTo = min(span,min(boundary.x,boundary.y));
            float ceiling = ravinePeak(ivec2(tile),8,layer);
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-gridOrigin)*inv;
        if (velocity.x==0.0) { next.x = span; }
        if (velocity.y==0.0) { next.y = span; }
        float b = min(span,min(next.x,next.y));
        ivec2 i = ivec2(cell);
        ivec2 j = i+ivec2(1);
        float h00 = ravineVertex(i)[layer];
        float h10 = ravineVertex(ivec2(j.x,i.y))[layer];
        float h01 = ravineVertex(ivec2(i.x,j.y))[layer];
        float h11 = ravineVertex(j)[layer];
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            vec2 uv = gridOrigin+velocity*a-cell;
            vec2 sl = vec2(h10-h00,h01-h00);
            float twist = h00-h10-h01+h11;
            float c = h-h00-dot(uv,sl)-twist*uv.x*uv.y;
            if (c<=0.0) { return a; }
            float m = ray.y-dot(velocity,sl)-twist*dot(uv,velocity.yx);
            float q = -twist*velocity.x*velocity.y;
            float disc = m*m-4.0*q*c;
            if (disc>=0.0) {
                float denom = sqrt(disc)-m;
                if (denom>0.0000001) {
                    float root = a+2.0*c/denom;
                    if (root<=b) { return root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    return 180.0;
}

// Project the same crown openings onto the understory and onto the
// suspended droplets. Follow the light path rather than the view plane.

// Fixed tree lines beyond the ravine. Reproject the same canopy from
// the water hit so its reflected crowns track the moving viewpoint.

// Square timbers, through-bolted sway braces and low stone footings.

// A single stem position for bark and crown, including the deck clearing.

// Trace towering furrowed coastal redwood trunks flanking the ravine.

// Sample both layers on the same footprint for the wet contact line.

// Solve the rib curvature in the local frond frame. Invert the oblique
// leaflet pitch so the mask and venation track the very same pinna.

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

vec3 shotOrigin() {
    float t = TAU*fract(time);
    float zScroll = fract(travel)*PERIOD_Z;
    float swayX = (sat(drift)-0.5)*1.45+0.14*sin(t);
    float altY = 1.27+(sat(altitude)-0.5)*0.75+0.04*cos(2.0*t);
    return vec3(creekCenterX(zScroll)+swayX,altY,zScroll);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0);
    float center = creekCenterX(eye.z);
    float lateral = eye.x-center;
    float beyond = max(0.0,abs(lateral)-1.85);
    float crossBank = min(1.85,abs(lateral))+beyond/(1.0+0.23*beyond);
    eye.x = center+sign(lateral)*crossBank;
    float floorY = 0.43+0.47*smoothstep(0.69,2.0,crossBank)+1.9*smoothstep(1.8,4.97,crossBank)+3.5*smoothstep(4.5,7.13,crossBank);
    eye.y = max(eye.y,mix(0.39,floorY,timberView()));
    return eye;
}
vec4 draw(vec2 uv) {
    vec2 res = max(resolution, vec2(1.0));
    vec2 film = (uv - vec2(0.5)) * res / min(res.y, res.x * 1.24);
    float t = fract(time) * TAU;
    float zScroll = fract(travel) * PERIOD_Z;

    float swayX = (sat(drift) - 0.5) * 1.45 + 0.14 * sin(t);
    vec3 eye = camera();
    vec3 lookAt = vec3(creekCenterX(zScroll + 14.0) + swayX * 0.25, 2.77 + (sat(altitude) - 0.5) * 0.35, 16.0+zScroll);
    vec3 fwd = normalize(lookAt - shotOrigin());
    vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
    vec3 up = cross(fwd, right);
    vec3 ray = normalize(fwd * 1.084 + right * film.x + up * film.y);
    if (rigChanged()) {
        ray = rigDirection(normalize(fwd * 1.084 + rigFov() * (right * film.x + up * film.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    }

    vec3 sunDir = normalize(vec3(-0.34, 0.558, 0.79));

    // Below the lowest possible wave, the stream bed is only
    // visible to the refracted ray. Stop the primary there.
    float floorLimit = min(34.0,(eye.y+0.014)/max(-ray.y,0.00001));
    float ground = terrain(eye,ray,floorLimit,0);
    float lake = 180.0;
    if (eye.y+ray.y*min(34.0,ground)<0.024) { lake = terrain(eye,ray,min(34.0,ground),1); }
    return vec4(ground,lake,0.0,0.0);
}

void main() { fragColor = draw(v_texCoord); }
