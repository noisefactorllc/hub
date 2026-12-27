#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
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
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }

float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Gently meandering coastal redwood ravine creek centerline.
float creekCenterX(float pzLin) {
    float a = pzLin * (TAU / PERIOD_Z);
    return 0.72 * sin(a) - 0.28 * cos(2.0 * a + 0.6);
}

// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.

// Project the same crown openings onto the understory and onto the
// suspended droplets. Follow the light path rather than the view plane.

// Fixed tree lines beyond the ravine. Reproject the same canopy from
// the water hit so its reflected crowns track the moving viewpoint.

vec3 trestleFrame(vec3 p) {
    float z = (wrapMod(p.z-0.45*p.x-1.5,PERIOD_Z)-12.0)*0.9119215;
    return vec3(p.x*1.0965856+0.45*z,p.y,z);
}

// Square timbers, through-bolted sway braces and low stone footings.

// A single stem position for bark and crown, including the deck clearing.
vec3 treeRoot(float row, float side, float fc) {
    float r = wrapMod(row,6.0);
    float a = hash21(ivec2(vec2(r*73.0+fc*31.0,side*190.0+50.0)));
    float b = hash21(ivec2(vec2(r*117.0+fc*59.0,side*290.0+130.0)));
    float z = (row+0.5)*4.0;
    float x = creekCenterX(z)+side*(4.71+fc*2.23+1.15*(a-0.5));
    float depth = z+(b-0.5)*2.1;
    return vec3(x,a,depth);
}
// Trace towering furrowed coastal redwood trunks flanking the ravine.

// Sample both layers on the same footprint for the wet contact line.

// Solve the rib curvature in the local frond frame. Invert the oblique
// leaflet pitch so the mask and venation track the very same pinna.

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


vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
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
vec4 trunkAt(float rMod, float side, float fc) {
    vec3 root = treeRoot(rMod,side,fc);
    float h3 = hash21(ivec2(vec2(rMod*171.0+fc*93.0,side*370.0+70.0)));
    float rad = 0.44+0.34*h3;
    if (abs(trestleFrame(root).z)<1.94) { rad = -1.0; }
    return vec4(root,rad);
}

// Bin whole leaning trunks in slope space. The disk includes the
// flared foot, expanded by the width of the pencil at its far edge.
float trunkMask(vec3 eye, float slope, float heading) {
    float size = sqrt(1.0+slope*slope);
    uint mask = 0u;
    bool moved = rigChanged();
    for (int r = 0; r<11; r++) {
        if (!moved && r==10) { break; }
        float row = floor(eye.z/4.0)+heading*float(r);
        if (moved) { row -= heading; }
        float dz = ((row+0.5)*4.0-eye.z)*heading;
        if (moved) {
            if (dz< -2.96 || dz>36.96) { continue; }
        } else if (dz< -1.21 || dz>34.01) { continue; }
        float k = wrapMod(row,6.0);
        for (int j = 0; j<4; j++) {
            vec4 tree = trunkAt(k,2.0*step(2.0,float(j))-1.0,float(j%2));
            float z = tree.z+(row-k)*4.0-eye.z;
            float radius = 1.69*tree.w;
            // Include the lean of the upper bole and the widest fluting at the root.
            if (moved) { radius = max(radius,max(1.605*tree.w+0.07,0.865*tree.w+0.75)); }
            float extent = size*radius+0.004*(abs(z)+radius)+0.003;
            if (tree.w>0.0 && abs(tree.x-eye.x-slope*z*heading)<=extent) {
                mask |= 1u<<uint(r*2+j%2);
            }
        }
    }
    return float(mask);
}

vec4 draw(vec2 pixel) {
    if (pixel.y<6.0) {
        if (pixel.x>=4.0) { return vec4(0.0); }
        return trunkAt(floor(pixel.y),2.0*step(2.0,pixel.x)-1.0,wrapMod(floor(pixel.x),2.0));
    }
    vec3 eye = camera();
    float slope = (pixel.x-256.0)/128.0;
    float rear = 0.0;
    if (rigChanged()) { rear = trunkMask(eye,slope,-1.0); }
    return vec4(trunkMask(eye,slope,1.0),rear,0.0,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
