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
uniform float corrosion;
uniform float mistDepth;
uniform float wetness;
uniform float cutting;
uniform float sprayMist;
uniform float focus;
uniform sampler2D embersTex;
out vec4 fragColor;

float clockPhase() { return 6.28318530718*fract(time); }
float yard() { return 48.0*fract(travel); }
float saw(float z, float scale) { return z-scale*floor(z/scale); }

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

float choirView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = clockPhase();
    return vec3((approach-0.5)*0.831+0.037*sin(5.0*t),1.011+0.571*altitude+0.013*sin(16.0*t),yard());
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.5);
    float outboard = max(0.0,abs(eye.x)-1.18);
    float flank = mix(1.34,3.67,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(1.18,abs(eye.x))+outboard/(1.0+outboard/flank));
    float railClearance = 0.39+0.36*smoothstep(0.75,1.72,abs(eye.x));
    eye.y = max(railClearance,eye.y);
    return eye;
}

float arcZ(float t) { return 12.61+0.93*sin(2.0*t); }
float arcY(float t) { return 5.617+0.717*cos(2.0*t)+0.147*sin(6.0*t); }

vec3 arcSource(float z, float t) {
    return vec3(5.571,arcY(t),z);
}

// Opposite views share a mask. Test each projection against its own
// source plane before taking the union of visible spark indices.
bool emberInTile(vec2 tile, vec2 offset, vec2 xy, float z, float depth, bool mirror) {
    if (z<1.31 || z>45.01 || depth<0.071) { return false; }
    vec2 uv = xy*(z/depth)-offset;
    vec2 gap = abs(uv-tile);
    float bound = 0.231+(0.241+0.0061*z)*max(1.0,z/depth);
    if (mirror) { bound += 0.017*z; }
    return max(gap.x,gap.y) < bound;
}


// Fold both directions down the yard onto the same tile. A spark is
// bounded by the whole exposure segment, including the defocused halo.
// The final row pair is beyond the axial shot's far cutoff.
vec4 directionBins(vec2 cell,vec3 eye,float t,int groupIndex,bool mirror) {
    vec2 slope = cell/12.0-vec2(1.0);
    vec2 low = slope-vec2(0.04178);
    vec2 high = slope+vec2(0.04178);
    vec2 left = low/max(vec2(0.000001),vec2(1.0)-abs(low));
    vec2 right = high/max(vec2(0.000001),vec2(1.0)-abs(high));
    float z = saw(arcZ(t)-eye.z+12.0,24.0)-12.0;
    vec3 origin = vec3(5.571-eye.x,arcY(t)-eye.y,z);
    vec4 words = vec4(0.0);
    for (int c = 0; c < 4; c++) {
        uint bits = 0u;
        for (int i = 0; i < 20; i++) {
            int id = groupIndex*80+20*c+i;
            vec3 local = texelFetch(embersTex,ivec2(id,0),0).xyz;
            vec4 velocity = texelFetch(embersTex,ivec2(id,1),0);
            vec3 halfTrail = 0.5*velocity.a*velocity.xyz;
            vec3 mid = origin+local-halfTrail;
            for (int j = -2; j<=2; j++) {
                float axial = abs(mid.z+24.0*float(j));
                float dist = sqrt(dot(mid.xy,mid.xy)+axial*axial);
                if (dist>45.5) { continue; }
                float halo = 0.0042+0.00031*dist+0.00057*abs(dist-13.0*focus);
                if (mirror) { halo *= 2.31; }
                vec3 radius = abs(halfTrail)+vec3(19.0*halo);
                float z0 = max(0.0,axial-radius.z);
                float z1 = axial+radius.z;
                vec2 lo = min(left*z0,left*z1)-step(vec2(1.0),-low)*1000.0;
                vec2 hi = max(right*z0,right*z1)+step(vec2(1.0),high)*1000.0;
                if (mid.x+radius.x>=lo.x && mid.y+radius.y>=lo.y &&
                    mid.x-radius.x<=hi.x && mid.y-radius.y<=hi.y) {
                    bits |= 1u << uint(i);
                    break;
                }
            }
        }
        words[c] = float(bits);
    }
    return words;
}

vec4 draw(vec2 pixel) {
    float t = clockPhase();
    vec3 eye = camera();
    int groupIndex = int(pixel.x)/24;
    int row = int(pixel.y)/24;
    int cluster = row/2;
    bool mirror = row-2*cluster == 1;
    if (mirror) { eye.y = -eye.y; }
    if (cluster==2) {
        if (choirView()<=0.0) { return vec4(0.0); }
        vec2 cell = pixel-24.0*vec2(float(groupIndex),float(row));
        return directionBins(cell,eye,t,groupIndex,mirror);
    }
    if (choirView()>=1.0) { return vec4(0.0); }
    float z = saw(arcZ(t)-eye.z+1.0,24.0)-1.0+24.0*float(cluster);
    float backZ = saw(eye.z-arcZ(t)+1.0,24.0)-1.0+24.0*float(cluster);
    if ((z < 1.31 || z > 45.01) && (backZ < 1.31 || backZ > 45.01 || !rigChanged())) {
        return vec4(0.0);
    }
    vec2 tile = (pixel-24.0*vec2(float(groupIndex),float(row)))*0.4375-vec2(6.5,8.5);
    vec3 src = arcSource(z+eye.z,t)-eye;
    vec4 words = vec4(0.0);
    for (int c = 0; c < 4; c++) {
        uint bits = 0u;
        for (int i = 0; i < 20; i++) {
            int id = groupIndex*80+20*c+i;
            vec3 p = texelFetch(embersTex,ivec2(id,0),0).xyz+src;
            if (emberInTile(tile,src.xy,p.xy,z,p.z,mirror) ||
                (rigChanged() && emberInTile(tile,src.xy,p.xy,backZ,backZ-(p.z-src.z),mirror))) {
                bits = bits | (1u << uint(i));
            }
        }
        words[c] = float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
