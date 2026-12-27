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
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }

float wrapMod(float x, float m) { return x - m * floor(x / m); }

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

float sdBox(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, vec3(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

vec3 trestleFrame(vec3 p) {
    float z = (wrapMod(p.z-0.45*p.x-1.5,PERIOD_Z)-12.0)*0.9119215;
    return vec3(p.x*1.0965856+0.45*z,p.y,z);
}

// Square timbers, through-bolted sway braces and low stone footings.
vec2 timberField(vec3 q) {
    float slab = max(abs(q.z)-1.48,max(-0.34-q.y,q.y-6.78));
    if (slab>0.35) { return vec2(slab,1.0); }
    float x = abs(q.x);
    float z = abs(q.z);
    float y = q.y;
    // Nothing occupies the nave below the low chord. Its nearest
    // possible contacts are the footings and the overhead bearer.
    float clearSpan = min(2.38-x,4.24-y);
    if (clearSpan>0.18) { return vec2(clearSpan,1.0); }
    float post = min(abs(x-3.35),abs(x-7.88));
    float local = abs(post-0.74);
    float deck = max(abs(y-6.14)-0.176,abs(z-0.64)-0.15);
    float ties = sdBox(vec3(wrapMod(q.x,0.36)-0.18,y-6.40,z),vec3(0.107,0.083,1.065));
    float rails = max(abs(y-6.554)-0.077,abs(z-0.55)-0.045);
    float cap = sdBox(vec3(local,y-5.86,z),vec3(0.163,0.133,1.18));
    float bearer = max(abs(y-4.35)-0.095,abs(z-0.89)-0.093);
    float low = max(2.48-x,max(abs(y-2.35)-0.097,abs(z-1.04)-0.095));
    float beam = min(min(deck,ties),min(cap,min(low,bearer)));
    float offset = 1.245-y*0.086;
    float uprights = min(abs(z-0.32),abs(z-offset));
    float pier = sdBox(vec3(post,y-0.085,z),vec3(0.897,0.372,1.307))-0.024;
    float sill = sdBox(vec3(post,y-0.505,z),vec3(0.937,0.051,1.377))-0.021;
    pier = min(pier,sill);
    float braceDistance = 45.0;
    float cull = max(post-0.96,max(-y,y-6.13));
    if (cull<0.25) {
        float leg = sdBox(vec3(local,y-3.05,uprights),vec3(0.111,3.05,0.108));
        float yBrace = wrapMod(y-0.35,2.0)-1.0;
        float diagonal = abs(abs(yBrace)*0.74-post)*0.802;
        float brace = max(diagonal-0.067,abs(z-offset-0.132)-0.050);
        braceDistance = max(brace,max(max(0.38-y,y-5.97),post-0.82));
        beam = min(beam,leg);
        float crossCap = sdBox(vec3(local,yBrace,z),vec3(0.084,0.080,offset));
        beam = min(beam,max(crossCap,max(0.64-y,y-5.51)));
    } else {
        beam = min(beam,cull);
    }
    float panel = wrapMod(x+0.655,1.31)-0.655;
    float diagonal = abs(abs(y-5.21)*0.795-abs(panel))*0.782;
    float king = min(abs(x-1.31),abs(x-2.62));
    float truss = max(max(4.34-y,y-6.04),max(x-2.68,abs(z-0.804)-0.082));
    beam = min(beam,max(truss,king-0.076));
    float trussWood = max(truss,diagonal-0.066);
    float sideX = abs(x-5.61);
    float sideDiag = abs(sideX-abs(wrapMod(y-0.35,2.0)-1.0)*1.49)*0.555;
    float sideBrace = max(abs(z-offset)-0.081,max(sideDiag-0.063,sideX-1.54));
    float sideWood = max(sideBrace,max(0.43-y,y-5.82));
    vec2 best = vec2(beam,1.0);
    if (braceDistance<best.x) { best = vec2(braceDistance,1.1); }
    if (trussWood<best.x) { best = vec2(trussWood,1.2); }
    if (sideWood<best.x) { best = vec2(sideWood,1.3); }
    if (pier<best.x) { best = vec2(pier,2.0); }
    if (rails<best.x) { best = vec2(rails,3.0); }
    return best;
}

// The four corners of this texel stay inside the expanding ball.
// An unfinished walk only advances the lower bound for the next pass.
float traceTrestle(vec3 eye, vec3 ray, float tMax, float cone) {
    float depth = 0.025;
    for (int i = 0; i<42; i++) {
        if (depth>=tMax) { break; }
        vec3 p = eye+ray*depth;
        vec3 q = trestleFrame(p);
        float bound = max(abs(q.z)-1.409,max(p.y-6.642,-0.34-p.y));
        if (bound<0.21) { bound = timberField(q).x; }
        float gap = bound-depth*cone-0.0021-0.00024*depth;
        if (gap<0.001) { break; }
        depth += gap*0.91;
    }
    return depth;
}

// A single stem position for bark and crown, including the deck clearing.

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

    // Resolution is the full output. Expand by the half diagonal
    // of a reduced tile, allowing for rounding on odd targets.
    float cone = 2.47/max(1.0,min(res.y,res.x*1.24)-4.0);
    if (rigChanged()) { cone *= rigFov(); }
    return vec4(traceTrestle(eye,ray,34.0,cone),0.0,0.0,0.0);
}

void main() { fragColor = draw(v_texCoord); }
