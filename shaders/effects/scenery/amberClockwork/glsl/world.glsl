#version 300 es
precision highp float;
precision highp sampler2D;

uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float gearTurn;
uniform float pendulum;
uniform float sunbeams;
uniform float dialGlow;
uniform float brass;
uniform float dust;
uniform float altitude;

uniform sampler2D gearTex;
uniform sampler2D naveTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float BAY_Z = 6.0;
const float PERIOD_Z = 12.0;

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

float sat(float x) { return clamp(x, 0.0, 1.0); }

float sq(float x) { return x * x; }

float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    vec2 uv = vec2((((p+ivec2(1000000000))%ivec2(1000000))*1031)%ivec2(1000000))*0.000001;
    vec3 p3 = uv.xyx;
    // Bound each stage before reducing. A contracted dot product can
    // otherwise move a stone or a tree across the cell boundary.
    vec3 term = min(p3*(p3.yzx+vec3(33.33)),vec3(35.0));
    float pair = min(term.x+term.y,70.0);
    p3 += vec3(min(pair+term.z,105.0));
    return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash21(ivec2(roundEven((i)*100.0))), hash21(ivec2(roundEven((i + vec2(1.0, 0.0))*100.0))), u.x),
        mix(hash21(ivec2(roundEven((i + vec2(0.0, 1.0))*100.0))), hash21(ivec2(roundEven((i + vec2(1.0, 1.0))*100.0))), u.x),
        u.y
    );
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(ivec2(roundEven((vec2(i.x, y0))*100.0))), hash21(ivec2(roundEven((vec2(i.x + 1.0, y0))*100.0))), u.x),
        mix(hash21(ivec2(roundEven((vec2(i.x, y1))*100.0))), hash21(ivec2(roundEven((vec2(i.x + 1.0, y1))*100.0))), u.x),
        u.y
    );
}

float fbm4(vec2 p) {
    float s = 0.0;
    float a = 0.5;
    mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
    for (int i = 0; i < 4; i++) {
        s += a * noise2(p);
        p = rot * p * 2.03 + vec2(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

float sdBox(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, vec3(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float sdSeg2(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a;
    vec2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(1e-6, dot(ba, ba)), 0.0, 1.0);
    return length(pa - ba * h);
}

// Crisp Roman numeral SDF in local upright glyph space (x left-to-right, y bottom-to-top).
float hourStroke(float y, float x, float hour) {
    float ones = wrapMod(hour, 5.0);
    float before = step(3.5, ones);
    float countI = mix(ones, 1.0, before);
    float wide = step(4.0, hour);
    float glyphW = 0.088 * countI + 0.21 * wide;
    float at = x + 0.50 * glyphW;
    float ink = 0.8;
    if (wide > 0.0) {
        float center = before * 0.088 + 0.105;
        float u = abs(at - center);
        float v = abs(u - (0.044 + 0.27 * (y + 0.02)));
        if (hour > 8.5) { v = abs(u - 0.45 * abs(y)); }
        ink = min(ink, v - 0.020);
    }
    float k = at - 0.21 * wide * (1.0 - before);
    float d = abs(wrapMod(k, 0.088) - 0.044);
    if (k >= 0.0 && k < 0.088 * countI) {
        ink = min(ink, d - 0.019);
    }
    // Subtle Roman top & bottom horizontal serif bars spanning the glyph width.
    float serif = max(abs(abs(y) - 0.142) - 0.014, abs(x) - (0.50 * glyphW + 0.005));
    ink = min(ink, serif);
    return max(ink, abs(y) - 0.156);
}

vec3 shadeClockRoseWall(vec3 p, float phase, float sun, float glow) {
    vec2 c = p.xy - vec2(0.0, 4.85);
    float r = length(c);
    float angle = atan(c.x, c.y + 1e-6);
    float radius = 2.48;
    float aa = 0.016;
    float sec = wrapMod(angle + PI / 12.0, TAU / 12.0) - PI / 12.0;
    float wedge = floor(wrapMod(angle + PI / 12.0, TAU) / (TAU / 12.0));
    float hour = wedge;
    if (hour == 0.0) { hour = 12.0; }
    float age = fbm4(c * 4.38);
    float stain = noise2(c * 18.0);
    if (r > radius) {
        float a = abs(p.x);
        float y = p.y;
        float arch = length(vec2(a + 0.24, max(0.0, y - 0.63))) - 1.38;
        float jamb = abs(a - 2.76);
        float drum = r - 2.48;
        float courses = y * 3.60;
        float stone = p.x * 1.64 + floor(courses) * 0.5;
        float mortar = smoothstep(0.422, 0.49, max(abs(fract(courses) - 0.5), abs(fract(stone) - 0.5)));
        float m = hash21(ivec2(roundEven((vec2(floor(stone), floor(courses)))*100.0)));
        float rib = 1.0 - smoothstep(0.02, 0.08, abs(drum - 0.28));
        float ring = 1.0 - smoothstep(0.01, 0.055, abs(drum - 0.12));
        float radial = 1.0 - smoothstep(0.56, 0.76, drum);
        float cuts = 1.0 - smoothstep(0.031, 0.084, abs(sin(36.0 * angle)));
        // Carve the oculus molding into the masonry.
        float bevel = (0.042 + 0.095 * ring + 0.038 * rib) * radial * (1.0 - 0.78 * cuts);
        float post = 1.0 - smoothstep(0.12, 0.28, jamb);
        float shadow = 1.0 - 0.74 * smoothstep(0.0, 0.045, y - 1.93) * (1.0 - smoothstep(0.045, 0.49, y - 1.93));
        float solid = mix(0.018, 0.046, m) * (1.0 - 0.45 * mortar) * shadow;
        solid *= 1.0 - 0.65 * radial;
        solid += bevel + post * (0.016 + 0.023 * cos(35.0 * jamb));
        solid += 0.042 * (1.0 - smoothstep(0.0, 0.17, abs(arch - 0.212)));
        solid *= 0.32 + age * 0.84 + stain * 0.42;
        solid *= 0.19 + 0.81 * smoothstep(0.0, 0.14, arch);
        vec3 stoneCol = vec3(0.84, 0.72, 0.58) * solid;
        return stoneCol * (0.42 + 0.34 * glow) + vec3(0.16, 0.085, 0.026) * glow * exp(-drum * 3.15);
    }
    // Keep the lower arc upright in the frame of the viewer.
    float bottomFlip = step(3.5, hour) * (1.0 - step(8.5, hour));
    float gx = mix(sec * r, -sec * r, bottomFlip);
    float gy = mix(r - 2.045, -(r - 2.045), bottomFlip);
    float hourInk = hourStroke(gy, gx, hour);

    float division = (PI / 12.0 - abs(sec)) * r;
    float spoke = abs(sec) * r;
    float tick = abs(wrapMod(angle + PI / 60.0, TAU / 60.0) - PI / 60.0) * r;
    float ribs = min(abs(r - 2.42) - 0.048, abs(r - 2.30) - 0.024);
    ribs = min(ribs, min(abs(r - 1.80) - 0.034, abs(r - 1.71) - 0.020));
    ribs = min(ribs, min(abs(r - 0.64) - 0.026, abs(r - 0.30) - 0.018));
    ribs = min(ribs, max(division - 0.026, 0.12 - r));
    ribs = min(ribs, max(tick - 0.012, 2.24 - r));
    float lobes = length(vec2(sin(sec) * r, cos(sec) * r - 1.340));
    ribs = min(ribs, abs(lobes - 0.342) - 0.024);
    float nimbus = abs(r - 1.19 - 0.32 * cos(angle * 12.0)) - 0.028;
    ribs = min(ribs, nimbus);
    ribs = min(ribs, max(max(spoke - 0.028, r - 1.72), 0.30 - r));

    // Light diffuses through the petals toward the center.
    float cells = hash21(ivec2(roundEven((vec2(wedge, floor(r * 5.0)))*100.0)));
    float radCore = 1.0 - smoothstep(0.18, 2.35, r);
    vec3 deepAmber = vec3(0.88, 0.34, 0.055);
    vec3 honeyGold = vec3(1.22, 0.74, 0.19);
    vec3 sunCore = vec3(1.44, 1.08, 0.46);
    vec3 glass = mix(deepAmber, honeyGold, sat(0.28 + 0.34 * cells + 0.38 * age));
    glass = mix(glass, sunCore, radCore * (0.48 + 0.28 * glow));
    float spot = exp(-dot(c - vec2(0.75, 0.22), c - vec2(0.75, 0.22)) * 0.58);
    glass *= (0.72 + 0.38 * age + 0.16 * stain) * (0.42 + 0.68 * glow + 0.24 * sun * spot);
    glass *= 1.0 - 0.26 * smoothstep(1.35, 2.44, r);

    vec3 aged = vec3(0.016, 0.011, 0.006) + vec3(0.048, 0.032, 0.012) * stain;
    vec3 col = mix(aged, glass, smoothstep(-aa, aa, min(hourInk, ribs)));

    float minute = phase * TAU + 0.65;
    float hr = 2.15 + 0.11 * sin(phase * TAU);
    vec2 m = vec2(sin(minute), cos(minute));
    vec2 h = vec2(sin(hr), cos(hr));
    float hands = min(sdSeg2(c, -m * 0.44, m * 2.22) - 0.052, sdSeg2(c, -h * 0.34, h * 1.52) - 0.070);
    hands = min(hands, min(length(c - m * 1.76) - 0.102, length(c - h * 1.12) - 0.132));
    hands = min(hands, r - 0.155);
    vec3 iron = vec3(0.012, 0.009, 0.006) + vec3(0.042, 0.025, 0.008) * glow;
    return mix(iron, col, smoothstep(-aa, aa, hands));
}

// Compound piers and ribbed vaults meet on the same repeating spring line.
vec2 mapCathedral(vec3 p, float zScroll) {
    float z = p.z+zScroll;
    float ax = abs(p.x);
    float bz = wrapMod(z,BAY_Z)-3.0;
    float dz = 3.0-abs(bz);
    float x = ax-4.65;
    float y = p.y;
    float crown = max(9.77-0.115*ax-0.127*ax*ax,7.55-0.68*abs(ax-6.35));
    float thrust = abs(abs(bz)-0.652*ax);
    float ribs = min(dz,thrust);
    float vault = (crown-y)*(0.99-0.067*min(4.7,ax));
    float diagonal = max(ribs-0.080,vault-0.23);
    vault = min(vault,min(diagonal,max(abs(ribs-0.135)-0.033,vault-0.14)));
    float radius = length(vec2(x,dz));
    float shaft = min(radius-0.398,length(vec2(abs(x)-0.356,dz))-0.148);
    shaft = min(shaft,length(vec2(x,dz-0.344))-0.147);
    shaft = min(shaft,length(vec2(abs(x)-0.303,dz-0.270))-0.104);
    float neck = max(radius-0.578,abs(y-5.48)-0.124);
    neck = min(neck,max(radius-0.632,abs(y-5.67)-0.068));
    float tier = max(radius-0.58,abs(y-0.22)-0.33);
    float pier = min(shaft,min(neck,tier));
    float opening = length(vec2(abs(bz)+0.63,max(0.0,y-4.46)))-2.93;
    float tunnel = max(abs(x)-0.285,max(4.33-y,-opening));
    float reveal = max(max(abs(x)-0.436,abs(opening-0.116)-0.115),4.45-y);
    float arc = min(tunnel,reveal);
    float sill = min(max(abs(x)-0.54,abs(y-2.72)-0.19),max(abs(x)-0.60,abs(y-2.98)-0.043));
    float top = max(abs(x+0.41)-0.119,abs(y-3.48)-0.073);
    float spindle = length(vec2(x+0.42,wrapMod(z+0.25,0.50)-0.25));
    float rail = min(top,max(spindle-0.047-0.039*smoothstep(0.06,0.18,abs(y-3.25)),abs(y-3.25)-0.26));
    float parapet = abs(wrapMod(z,0.50)-0.25);
    float crest = length(vec2(parapet+0.049,max(0.0,y-3.25)))-0.244;
    float laceStone = max(max(abs(x+0.42)-0.048,min(abs(crest-0.042)-0.036,-crest)),max(3.18-y,y-3.541));
    rail = min(rail,laceStone);
    float door = length(vec2(abs(bz)+0.975,max(y-0.26,0.0)))-2.32;
    sill = min(sill,max(max(abs(x)-0.342,y-2.71),-door));
    sill = min(sill,max(max(abs(x)-0.493,y-2.62),abs(door-0.096)-0.10));
    float inner = min(vault,min(pier,min(arc,min(rail,sill))));
    float entrance = length(vec2(ax+0.24,max(y-0.63,0.0)))-1.38;
    float casing = max(min(abs(p.z-19.28),abs(p.z+16.48))-0.12,min(abs(entrance-0.115)-0.11,abs(y-1.992)-0.063));
    float walk = max(ax-1.28,abs(y+0.17)-0.17);
    float floorD = min(walk,y+3.46);
    float aperture = max(length(vec2(abs(bz)+0.32,max(0.0,y-4.96)))-2.58,3.1-y);
    float wall = max(6.65-ax,-aperture);
    float stone = min(casing,min(wall,min(inner,floorD)));
    float glass = max(6.96-ax,aperture);
    float railTop = max(abs(ax-1.24)-0.032,abs(y-0.82)-0.03);
    float baluster = max(max(abs(ax-1.24)-0.025,abs(y-0.40)-0.42),abs(wrapMod(z,0.75)-0.375)-0.028);
    float column = max(max(abs(ax-3.68)-0.068,abs(y-3.19)-3.98),abs(abs(bz)-1.55)-0.077);
    float frame = max(max(abs(ax-3.68)-0.078,abs(abs(y-3.50)-2.40)-0.08),abs(bz)-1.635);
    float overhead = min(max(abs(ax-3.68)-0.067,abs(y-7.1)-0.111),max(abs(ax-3.66)-0.45,abs(y-7.20)-0.039));
    float lattice = abs(wrapMod(z,0.30)-0.15);
    float lace = max(max(abs(ax-3.66)-0.32,lattice-0.032),abs(y-7.28)-0.026);
    float bolts = max(abs(ax-3.68)-0.062,min(abs(abs(bz)-0.60)-0.090,abs(abs(bz)-0.1227)-0.082));
    bolts = max(bolts,abs(y-3.29)-2.25);
    float iron = min(min(railTop,baluster),min(bolts,min(frame,min(column,min(overhead,lace)))));
    if (y<2.0) {
        float deck = max(max(1.23-ax,ax-3.10),abs(y+0.02)-0.079);
        float latticeD = max(abs(bz)-1.45,deck);
        float stile = max(abs(abs(bz)-1.46)-0.026,max(1.23-ax,ax-3.20));
        float post = max(abs(wrapMod(ax,0.60)-0.31)-0.026,abs(y-0.54)-0.5);
        float hand = max(stile,min(abs(y-0.96)-0.040,min(abs(y-0.55)-0.023,post)));
        iron = min(iron,min(hand,latticeD));
    } else { iron = min(iron,y-1.0); }
    float shaftArm = max(abs(ax-3.22)-0.54,abs(y-7.15)-0.061);
    float brace = max(abs(ax-2.75)-0.054,max(abs(y-7.51)-0.41,abs(dz-0.11)-0.139));
    float joist = max(shaftArm,abs(wrapMod(z,0.60)-0.30)-0.041);
    float girder = max(abs(ax-2.73)-0.067,abs(y-7.12)-0.085);
    iron = min(iron,min(girder,min(joist,brace)));
    if (glass<iron && glass<stone) { return vec2(glass,3.0); }
    if (iron<stone) { return vec2(iron,2.0); }
    return vec2(stone,1.0);
}

// Cross the clock walls and the masonry from behind. Both passes use
// the same segment so depth, gears and dust start at the same point.
bool inAisle(vec3 eye) {
    return abs(eye.x)<2.63 && eye.y>1.07 && eye.y<6.52 && eye.z> -16.28 && eye.z<19.08;
}
float hallEntry(vec3 eye, vec3 ray, float scroll) {
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    vec3 slab0 = (vec3(-6.96,-3.46,-16.6)-eye)*inv;
    vec3 slab1 = (vec3(6.96,9.77,19.4)-eye)*inv;
    vec3 lo = min(slab0,slab1);
    vec3 hi = max(slab0,slab1);
    float walkT = max(0.0,max(max(lo.x,lo.y),lo.z));
    float exitT = min(min(hi.x,hi.y),hi.z);
    float lastT = walkT;
    for (int j=0; j<48; j++) {
        if (walkT>=exitT) { break; }
        float stoneD = mapCathedral(eye+ray*walkT,scroll).x;
        if (stoneD>=0.0145) {
            if (j==0) { return walkT; }
            for (int k=0; k<6; k++) {
                float midT = 0.5*(lastT+walkT);
                if (mapCathedral(eye+ray*midT,scroll).x>=0.0145) { walkT=midT; }
                else { lastT=midT; }
            }
            return walkT;
        }
        lastT = walkT;
        walkT += max(0.019,1.8*(0.015-stoneD));
    }
    return -1.0;
}

// Rose light and sidelight sample the same tracery that breaks the shafts.
float tracery(vec2 zy) {
    float z = wrapMod(zy.x,6.0)-3.0;
    float y = zy.y;
    float opening = max(length(vec2(abs(z)+0.32,max(0.0,y-4.96)))-2.58,3.12-y);
    float narrow = abs(wrapMod(z+0.37,0.74)-0.37);
    float crossbar = abs(wrapMod(y-3.16,0.91)-0.455);
    float lead = min(narrow,0.73*crossbar);
    float quatre = length(vec2(abs(z)-0.48,y-5.92));
    float stained = 0.18+0.82*smoothstep(0.016,0.079,min(lead,abs(quatre-0.38)));
    return stained*(1.0-smoothstep(-0.095,0.0,opening));
}

float sidelight(vec3 p, float zScroll) {
    float reach = 6.96-p.x;
    vec2 lightZY = vec2(p.z+zScroll+0.37*reach,p.y+0.58*reach);
    if (lightZY.y<3.0 || lightZY.y>7.55) { return 0.0; }
    float gateX = max(0.0,4.65-p.x);
    float aperture = abs(wrapMod(p.z+zScroll+0.37*gateX,6.0)-3.0);
    float gateY = p.y+0.58*gateX;
    float hoop = length(vec2(aperture+0.63,max(0.0,gateY-4.46)));
    float span = 1.0-smoothstep(2.73,3.0,hoop);
    return tracery(lightZY)*mix(span,1.0,smoothstep(4.25,4.90,p.x));
}

vec3 shadeLancetGlass(vec3 p, float z, float y, float g) {
    float windowLight = mix(0.54, 1.24, step(0.0, p.x));
    float b = wrapMod(z, 6.0) - 3.0;
    // Diamond lead cames and wavy crown glass.
    float qA = abs(fract((b * 2.25 + y * 1.65) * 1.35) - 0.5);
    float qB = abs(fract((b * 2.25 - y * 1.65) * 1.35) - 0.5);
    float came = smoothstep(0.022, 0.068, min(qA, qB));
    float wavy = noise2Z(vec2(y * 3.8 + b * 1.4, z * 2.0), 24.0);
    float topSun = smoothstep(3.1, 6.4, y);
    vec3 skyTint = mix(vec3(0.58, 0.60, 0.66), vec3(1.22, 0.96, 0.62), sat(0.42 + 0.42 * topSun + 0.16 * wavy));
    vec3 glowWash = mix(vec3(0.18, 0.15, 0.12), skyTint, 0.32 + 0.68 * came);
    return glowWash * tracery(vec2(z, y)) * windowLight * g;
}

vec3 shadeStoneWalkway(vec3 p, vec3 n, vec3 d, vec3 r, vec3 L, vec3 back, float z, float chip, float spot, float g, float dialGlow) {
    float row = floor(z * (4.0 / 3.0));
    float colIdx = floor(p.x * 1.45 + wrapMod(row, 2.0) * 0.5);
    vec2 slabUV = vec2(p.x * 1.45 + wrapMod(row, 2.0) * 0.5, z * (4.0 / 3.0));
    vec2 edge = abs(fract(slabUV) - vec2(0.5));
    float mortar = smoothstep(0.455, 0.496, max(edge.x, edge.y));
    float slabTone = hash21(ivec2(roundEven((vec2(colIdx, wrapMod(row, 16.0)))*100.0)));
    float grit = noise2Z(vec2(p.x * 14.0, z * 11.0), 132.0);
    vec3 flagstone = mix(vec3(0.068, 0.062, 0.056), vec3(0.185, 0.165, 0.138), sat(0.45 * slabTone + 0.35 * grit + 0.20 * chip));
    vec3 stoneN = normalize(n + vec3((grit - 0.5) * 0.14, 0.0, (chip - 0.5) * 0.14));
    float sun = g * spot * (0.28 + 0.72 * sat(dot(stoneN, L)));
    float sheen = 0.025 * pow(sat(dot(d, r)), 14.0) + 0.14 * pow(sat(dot(d, r)), 72.0);
    return (flagstone * (vec3(0.085, 0.082, 0.078) + back * 0.85 + vec3(0.76, 0.58, 0.36) * sun)
           + vec3(0.95, 0.66, 0.34) * sheen * dialGlow * (0.45 + 0.55 * grit)) * (1.0 - 0.48 * mortar);
}

// Extrude the shared profile in the local frame of each wheel train.
float edgeBevel(vec2 ab, float r) {
    return length(max(ab,vec2(0.0)))+min(max(ab.x,ab.y),0.0)-r;
}

vec2 mapGearTrain3D(vec3 p, float gx, float axleCenter, float zScroll, int planeI) {
    float z = p.z+zScroll;
    float bay = floor(z/BAY_Z);
    float bz = z-(bay+0.5)*BAY_Z;
    float alt = wrapMod(bay,2.0);
    float dy = 0.14*alt;
    if (planeI==1) { bz = -bz; dy = 1.28-0.12*alt; }
    vec2 xy = vec2(bz,p.y-dy);
    vec2 st = clamp((xy+vec2(3.0,0.5))*96.0-vec2(0.5),vec2(0.0),vec2(574.999,526.999));
    vec2 a = fract(st);
    ivec2 i = ivec2(st);
    vec4 plane = mix(mix(texelFetch(gearTex,i,0),texelFetch(gearTex,i+ivec2(1,0),0),a.x),
                     mix(texelFetch(gearTex,i+ivec2(0,1),0),texelFetch(gearTex,i+ivec2(1,1),0),a.x),a.y);
    float web = edgeBevel(vec2(plane.x,abs(p.x-gx)-plane.w),0.012);
    float boss = edgeBevel(vec2(plane.y,abs(p.x-gx)-0.15),0.014);
    float axle = edgeBevel(vec2(plane.z,abs(p.x-axleCenter)-0.44),0.007);
    if (axle<min(web,boss)) { return vec2(axle,2.0); }
    return vec2(min(web,boss),1.0);
}

vec3 shadeGear(vec3 p, vec3 ray, vec3 n, float part, float zScroll, int planeI, float phase, float bBoost, float gBoost, float sBoost) {
    float z = p.z+zScroll;
    float bay = floor(z/BAY_Z);
    float y = wrapMod(bay,2.0);
    vec2 q = vec2(z-(bay+0.5)*BAY_Z,p.y-0.14*y);
    if (planeI==1) { q = vec2(-q.x,p.y-1.28+0.12*y); }
    vec2 a = q-vec2(-0.58,1.48);
    vec2 b = q-vec2(0.6588,3.2495);
    vec2 c = q-vec2(-0.1227,4.1601);
    float f1 = length(a)-1.44;
    float f2 = length(b)-0.72;
    float f3 = length(c)-0.48;
    float angle = phase+0.15;
    float pitch = 1.44;
    vec2 coord = a;
    if (f2<f1) { pitch = 0.72; coord = b; angle = 5.54706-2.0*phase; }
    if (f3<min(f1,f2)) { pitch = 0.48; coord = c; angle = 0.25920+3.0*phase; }
    vec2 grainDir = vec2(cos(angle),sin(angle));
    vec2 uv = vec2(dot(grainDir,coord),dot(vec2(-grainDir.y,grainDir.x),coord));
    float r = length(uv);
    float grooves = 0.5+0.5*sin(251.0*r);
    float wear = 1.0-smoothstep(0.0,0.045,abs(r-pitch+0.084));
    float ring = 1.0-smoothstep(0.011,0.024,abs(r-pitch*0.224));
    float patina = 0.64*noise2(uv*6.9)+0.36*noise2(uv*19.3);
    float grit = noise2(uv*74.4);
    float body = (0.37+0.67*patina+0.14*grooves)*(0.51+0.9*grit);
    float polish = sat(0.17+0.27*grooves+0.38*wear+0.55*ring+0.28*grit);
    vec3 alloy = mix(vec3(0.022,0.018,0.014),vec3(0.263,0.181,0.084),polish*bBoost);
    alloy = mix(alloy,vec3(0.02,0.065,0.061),smoothstep(0.65,0.93,patina));
    if (part>1.5) { alloy = vec3(0.043,0.042,0.042); }
    vec3 l = normalize(vec3(1.0,0.58,0.37));
    vec3 clockDir = normalize(vec3(0.0,4.85,19.4)-p);
    vec3 rfl = reflect(ray,n);
    float lit = sidelight(p,zScroll);
    float edge = pow(1.0-sat(dot(-ray,n)),3.0);
    float sky = sat(0.30+0.70*rfl.y);
    float window = smoothstep(0.92,0.994,dot(l,rfl))*sBoost;
    float rose = pow(sat(dot(clockDir,rfl)),46.0)*gBoost;
    float sun = sat(dot(n,l))*(0.15+lit)*sBoost;
    float face = sat(dot(n,clockDir))*gBoost;
    vec3 litCol = vec3(0.121,0.118,0.123)*(0.74+0.4*sky)+vec3(0.96,0.77,0.49)*(sun+0.46*face);
    vec3 spec = vec3(0.90,0.71,0.47)*body*polish*(window*(0.47+lit)+rose*0.74+0.058*edge);
    float facing = sat(dot(n,normalize(vec3(-sign(p.x),0.53,0.64))));
    float chase = 1.0-smoothstep(0.014,0.046,abs(r-pitch*0.825));
    float nearRim = 1.0-smoothstep(0.042,0.141,abs(r-pitch*0.918));
    float lip = (0.024*nearRim+0.085*chase+0.069*ring)*sky;
    vec3 edgeTint = vec3(1.0,0.73,0.43)*lip*body;
    float grate = 1.0-smoothstep(0.2,0.6,abs(rfl.y));
    vec3 cool = vec3(0.030,0.035,0.041)*sat(0.2+0.8*rfl.y)*grate;
    return body*alloy*(litCol+vec3(0.104,0.098,0.090)*facing)+spec+edgeTint+cool;
}

bool traceClockworkGears(vec3 eye, vec3 ray, float tMax, float zScroll, float t, out float outT, out vec3 outN, out vec3 outCol) {
    outT = tMax;
    outN = vec3(1.0, 0.0, 0.0);
    outCol = vec3(0.0);
    if (abs(ray.x) < 0.0001) { return false; }

    bool hitAny = false;
    float bBoost = 0.45 + 0.85 * sat(brass);
    float gBoost = 0.35 + 1.05 * sat(dialGlow);
    float sBoost = 0.35 + 0.90 * sat(sunbeams);

    float side = (ray.x > 0.0) ? 1.0 : -1.0;
    for (int planeI = 0; planeI < 2; planeI++) {
            float gx = side * ((planeI == 0) ? 3.36 : 4.00);
            float axleCenter = side * ((planeI == 0) ? 3.54 : 3.83);
            float xLo = min(gx - 0.19, axleCenter - 0.46);
            float xHi = max(gx + 0.19, axleCenter + 0.46);
            float tA = (xLo - eye.x) / ray.x;
            float tB = (xHi - eye.x) / ray.x;
            float t0 = max(0.45, min(tA, tB));
            float t1 = min(outT, max(tA, tB));
            if (t0 >= t1) { continue; }

            vec3 pStart = eye + ray * t0;
            vec3 pEnd = eye + ray * t1;
            if (max(pStart.z, pEnd.z) < -16.60 || min(pStart.z, pEnd.z) > 19.40) { continue; }
            if (max(pStart.y, pEnd.y) < -0.2 || min(pStart.y, pEnd.y) > 6.8) { continue; }

            float tm = t0;
            for (int st = 0; st < 20; st++) {
                if (tm >= t1) { break; }
                vec3 p = eye + ray * tm;
                if (p.z < -16.60 || p.z > 19.40) { tm += 0.25; continue; }
                vec2 gRes = mapGearTrain3D(p, gx, axleCenter, zScroll, planeI);
                if (gRes.x < 0.008) {
                    float e = 0.010;
                    float dx = mapGearTrain3D(p + vec3(e, 0.0, 0.0), gx, axleCenter, zScroll, planeI).x - gRes.x;
                    float dy = mapGearTrain3D(p + vec3(0.0, e, 0.0), gx, axleCenter, zScroll, planeI).x - gRes.x;
                    float dz = mapGearTrain3D(p + vec3(0.0, 0.0, e), gx, axleCenter, zScroll, planeI).x - gRes.x;
                    vec3 n = normalize(vec3(dx, dy, dz) + vec3(1e-6));

                    vec3 col = shadeGear(p,ray,n,gRes.y,zScroll,planeI,fract(gearTurn)*TAU,bBoost,gBoost,sBoost);
                    outT = tm;
                    outN = n;
                    outCol = col;
                    hitAny = true;
                    break;
                }
                tm += max(0.014, gRes.x * 0.93);
            }
    }
    return hitAny;
}

// A swinging polished counterweight reflects repeated high windows and
// dark rails. Turned flutes and medallions rotate with the pendulum.
vec3 weightLight(vec3 p, vec3 normal, vec3 axis, vec3 ray, float metal, float rod) {
    float vertical = dot(normal,axis);
    float az = atan(normal.z,normal.x*axis.y-normal.y*axis.x);
    float edge = abs(vertical);
    float band = 1.0-smoothstep(0.022,0.038,abs(edge-0.31));
    float rib = smoothstep(0.96,0.995,cos(az*12.0));
    float chased = sat(band+rib*0.56+smoothstep(0.92,0.96,edge));
    float turning = sin(295.0*vertical+2.0*az);
    vec3 n = normalize(normal+axis*(turning*0.009+band*0.12*sign(vertical)));
    vec3 r = reflect(ray,n);
    float angle = atan(r.z,abs(r.x)+1e-5);
    float wall = sat(1.0-abs(r.y-0.34)*2.5);
    float aperture = smoothstep(0.26,0.70,cos(11.0*angle-0.4));
    float bars = 1.0-smoothstep(0.06,0.12,abs(sin(39.0*angle)));
    float glass = aperture*wall*(1.0-0.95*bars)*(0.075+1.72*smoothstep(-0.15,0.12,r.x));
    float glint = pow(sat(dot(r,normalize(vec3(0.69,0.5,-0.41)))),mix(115.0,31.0,rod));
    float fresnel = pow(1.0-sat(dot(n,-ray)),4.0);
    float polish = 0.55+0.34*metal+(0.1-0.079*rod)*turning;
    float stain = noise2(vec2(az*17.0,vertical*31.5));
    vec3 alloy = mix(vec3(0.23,0.145,0.059),vec3(0.41,0.293,0.141),chased);
    vec3 sky = vec3(0.007,0.006,0.004)+vec3(0.113,0.067,0.018)*smoothstep(-0.12,0.91,r.y);
    float key = pow(sat(dot(r,normalize(vec3(0.792,0.47,-0.40)))),mix(29.0,12.0,rod));
    float stripe = 1.0-smoothstep(0.013,0.059,abs(dot(n,axis)+0.38));
    vec3 light = vec3(1.0,0.75,0.43)*(glass*(0.76-0.29*rod)+(2.0-1.61*rod)*glint+0.10*fresnel+key*0.74+0.18*stripe*sky.r);
    vec3 shine = mix(sky,light+sky,0.52+0.46*metal);
    return (0.21+0.30*stain+0.18*rod)*alloy*(0.22+0.48*sat(n.x*0.84+n.y*0.47))+shine*polish;
}

bool tracePendulums(vec3 eye, vec3 ray, float tMax, float t, out float outT, out vec3 outN, out vec3 outCol) {
    outT = tMax;
    outN = vec3(0.0, 0.0, -1.0);
    outCol = vec3(0.0);


    bool hitAny = false;
    float swing = 0.351 * sin(fract(pendulum) * TAU + 0.42);
    for (int k = 0; k < 2; k++) {
        float second = float(k);
        float angle = mix(swing, 0.286 - 0.76 * swing, second);
        vec3 axis = vec3(sin(angle), -cos(angle), 0.0);
        vec3 side = vec3(cos(angle), sin(angle), 0.0);
        vec3 pivot = vec3(0.0, 10.02, mix(8.82, 15.23, second));
        float lengthRod = mix(5.61, 6.92, second);
        float radius = mix(0.54, 0.42, second);
        float halfThick = mix(0.145, 0.115, second);
        vec3 center = pivot + axis * lengthRod;
        // Bound both shafts and the full thickness of the cylinder on
        // the pivot plane. Account for parallax through the front cap.
        float reachZ = eye.z+outT*ray.z;
        if (pivot.z-halfThick>max(eye.z,reachZ) || pivot.z+halfThick<min(eye.z,reachZ)) { continue; }
        float signZ = 2.0*step(0.0,ray.z)-1.0;
        float rayZ = signZ*max(0.000001,abs(ray.z));
        vec2 projected = eye.xy+(pivot.z-eye.z)*ray.xy/rayZ-pivot.xy;
        float across = abs(dot(projected,side.xy));
        float along = dot(projected,axis.xy);
        float pad = radius+0.001+halfThick*length(ray.xy)/abs(rayZ);
        if (across>pad || along< -pad || along>lengthRod+pad) { continue; }

        vec2 qo = eye.xy - center.xy;
        vec2 rd2 = ray.xy;
        float a2 = dot(rd2, rd2);
        // Front cap first. A central ray parallel to the cylinder axis
        // still sees the face even though its radial quadratic is singular.
        float tFront = max(0.0,(center.z-signZ*halfThick-eye.z)/rayZ);
        float tExit = (center.z+signZ*halfThick-eye.z)/rayZ;
        vec2 offset = qo+tFront*rd2;
        float residual = dot(offset,offset)-radius*radius;
        float tEnter = tFront;
        float inward = -dot(offset,rd2);
        float disc = inward*inward-a2*residual;
        if (residual<=0.0 || (inward>0.0 && disc>0.0)) {
            if (residual>0.0) { tEnter += residual/(inward+sqrt(disc)); }
            if (tExit > tEnter && tEnter > 0.0001 && tEnter < outT) {
                vec3 hitP = eye + tEnter * ray;
                vec2 locXY = hitP.xy - center.xy;
                float locR = length(locXY);
                float locZ = hitP.z - center.z;
                // Smooth chamfer bevel normal blending rim edge into flat lathe-turned face.
                vec3 faceN = vec3(0.0, 0.0, -signZ);
                vec3 rimN = vec3(locXY / max(1e-4, locR), 0.0);
                float edgeBlend = smoothstep(radius * 0.78, radius * 0.99, locR);
                float zRim = step(abs(locZ), halfThick - 0.008);
                vec3 n = normalize(mix(faceN, rimN, max(zRim, edgeBlend * 0.72)));
                // Turned concentric brass grooves + center brass medallion boss.
                float groove = sin(locR * 46.0) * 0.06 * (1.0 - zRim);
                float boss = 1.0-smoothstep(radius * 0.08, radius * 0.18, locR);
                n = normalize(n + vec3(locXY / max(0.04, locR) * (groove + boss * 0.25 + 0.46 * locR / radius), 0.0));
                vec3 bobCol = weightLight(hitP, n, axis, ray, brass, 0.0);
                // Slightly burnish recessed concentric ring and outer rim contrast.
                float unit = locR/radius;
                float ring = 1.0-smoothstep(0.011,0.043,min(abs(unit-0.69),abs(unit-0.829)));
                float rose = atan(dot(locXY,axis.xy),dot(locXY,side.xy)+0.000001);
                float engraving = smoothstep(0.79,0.99,cos(24.0*rose))*(1.0-smoothstep(0.031,0.071,abs(unit-0.76)));
                float ringShade = (0.97-0.54*ring)*(1.0-0.47*engraving);
                bobCol += vec3(0.391,0.237,0.061)*(0.091+0.731*boss+0.19*(1.0-smoothstep(0.011,0.033,abs(unit-0.91))))*(0.57+0.61*brass);
                outCol = bobCol * ringShade * (0.58 + 0.48 * sunbeams + 0.22 * dialGlow);
                outN = n;
                outT = tEnter;
                hitAny = true;
            }
        }

        // The two shafts cross the same fixed pivot and end inside the disc.
        for (int rIdx = 0; rIdx < 2; rIdx++) {
            float offSign = mix(-1.0, 1.0, float(rIdx));
            float railSep = mix(0.068, 0.046, second);
            vec3 railPivot = pivot + side * (offSign * railSep);
            vec3 fromPivot = eye - railPivot;
            vec3 v = ray - axis * dot(ray, axis);
            vec3 u = fromPivot - axis * dot(fromPivot, axis);
            float inv = 1.0 / max(1e-5, dot(v, v));
            float tRod = -dot(v, u) * inv;
            vec3 perpendicular = u + tRod * v;
            float height = dot(fromPivot + tRod * ray, axis);
            float hFrac = sat(height / lengthRod);
            float collar = smoothstep(0.84, 0.90, hFrac) + 0.55 * exp(-sq((hFrac - 0.48) * 28.0));
            float thick = mix(0.053, 0.041, second) * (1.0 + 0.86 * collar);
            float d2 = thick * thick - dot(perpendicular, perpendicular);
            if (d2 > 0.0 && height > 0.0 && height < lengthRod - radius * 0.78) {
                float s = tRod - sqrt(d2 * inv);
                if (s > 0.0001 && s < outT) {
                    vec3 n = normalize(u + s * v);
                    outCol = weightLight(eye + s * ray, n, axis, ray, brass, 1.0);
                    outN = n;
                    outT = s;
                    hitAny = true;
                }
            }
        }
    }
    return hitAny;
}

vec3 shadeCathedral(vec3 p, vec3 n, vec3 ray, float matId, float zScroll, float sunbeams, float dialGlow) {
    float z = p.z+zScroll;
    float a = abs(p.x);
    float b = wrapMod(z,6.0);
    float y = p.y;
    vec3 L = normalize(vec3(1.0,0.58,0.37));
    float g = 0.50+sunbeams;
    if (matId>2.5) {
        return shadeLancetGlass(p,z,y,g);
    }
    vec3 toClock = vec3(0.0,4.85,19.4)-p;
    vec3 d = normalize(toClock+vec3(1e-5));
    float closeness = 1.0/(1.0+0.21*dot(toClock,toClock));
    float lamp = (0.08+0.62*closeness)*dialGlow;
    vec3 back = vec3(0.86,0.56,0.29)*lamp;
    float spot = sidelight(p,zScroll);
    float rim = pow(1.0-sat(dot(-ray,n)),3.0);
    float chip = noise2Z(vec2(y*33.0+p.x*20.0,z*31.0),372.0);
    vec3 r = reflect(ray,n);
    float glint = pow(sat(dot(r,L)),17.0);
    if (matId>1.5) {
        float patina = noise2Z(vec2(y*2.8,z*2.5),30.0);
        vec3 iron = mix(vec3(0.016,0.018,0.022),vec3(0.065,0.039,0.021),patina);
        vec3 forge = iron*(vec3(0.18)+back+vec3(sat(dot(n,L))*(0.21+0.45*spot)));
        vec3 sheen = vec3(0.43,0.31,0.18)*(0.05+0.95*spot)*(rim*0.46+glint*1.48)*g;
        float deck = 1.0-smoothstep(0.06,0.17,y);
        float louvre = 0.5+0.5*cos(20.0*TAU*z)*(1.0-smoothstep(4.1,11.3,p.z));
        float rib = smoothstep(0.026,0.034,abs(y-0.94));
        float polished = mix(0.6+0.4*chip,0.32+0.56*louvre,deck);
        float topRim = 0.17*sat(n.y)*(1.0-rib);
        vec3 worn = vec3(0.18,0.15,0.13)*(topRim+0.018*deck+0.027*rim);
        return worn+(forge+sheen+back*(0.95*pow(sat(dot(d,r)),12.0)+0.35*rim))*(0.54+0.62*polished);
    }
    bool walkway = p.y<=0.035;
    if (walkway) {
        return shadeStoneWalkway(p,n,d,r,L,back,z,chip,spot,g,dialGlow);
    }
    float archR = length(vec2(abs(b-3.0)+0.63,max(y-4.46,0.0)));
    float course = y*3.0+smoothstep(5.5,7.5,y)*a*1.80;
    float brick = 1.5*z+floor(course)*0.50+p.x*0.76;
    float stone = hash21(ivec2(roundEven((vec2(floor(course),wrapMod(floor(brick),18.0)))*100.0)));
    vec2 stoneUV = vec2(brick,course);
    if (abs(a-4.65)<0.59 && y>4.43 && abs(archR-3.07)<0.204) {
        float angle = atan(y-4.46,abs(b-3.0)+0.63);
        stoneUV = vec2(angle*16.0,(archR-2.93)*4.34);
    }
    vec2 joint = abs(fract(stoneUV)-vec2(0.50));
    float mortar = smoothstep(0.413,0.498,max(joint.x,joint.y));
    float chalk = noise2Z(vec2(a*5.72+y*9.73,z*8.0),96.0);
    float water = noise2Z(vec2(a*6.0+0.67*y,z*5.0),60.0);
    vec3 porous = normalize(n+vec3(chip-0.46,stone-0.5,water-0.5)*(0.23+0.36*mortar));
    vec3 limestone = mix(vec3(0.115,0.102,0.089),vec3(0.346,0.292,0.221),0.43*stone+0.38*chalk+0.19*water);
    float occ = 0.30+0.70*sat(mapCathedral(p+0.42*n,zScroll).x*2.34);
    float clear = 0.45+0.55*sat(mapCathedral(p+0.89*n,zScroll).x*1.13);
    vec3 sky = vec3(0.125,0.145,0.172)*(0.67+0.31*porous.y);
    vec3 rose = back*(0.22+0.78*sat(dot(porous,d)))*(1.0+2.2*smoothstep(3.5,8.0,y));
    vec3 sun = vec3(1.9,1.41,0.78)*g*spot*(0.07+0.93*sat(dot(porous,L)));
    float weather = (0.76+chip*0.47)*(0.56+0.26*water+0.39*chalk)*(1.0-0.52*mortar);
    float side = abs(b-3.0);
    float bounce = (0.27+0.73*smoothstep(0.24,1.90,side))*smoothstep(3.0,5.0,a)*smoothstep(2.40,5.1,y);
    float peak = 1.0-smoothstep(0.0,0.95,abs(a-4.34));
    float opening = 1.0-smoothstep(0.0,0.55,abs(archR-2.92));
    vec3 lift = vec3(0.38,0.34,0.28)*bounce*(0.38+0.48*peak+0.31*opening);
    float pier = length(vec2(a-4.65,abs(b-3.0)-3.0));
    float windowKey = (0.45+0.55*sat(dot(n,normalize(vec3(-0.67,0.14,0.48)))))*exp(-2.45*abs(pier-0.47));
    float fluting = cos(pier*41.0);
    vec3 crossLight = vec3(0.65,0.535,0.390)*windowKey*(0.73+0.21*fluting+0.30*n.z);
    float low = exp(-sq((y-1.86)*1.65)-sq((pier-0.49)*3.93));
    vec3 lantern = vec3(2.34,1.46,0.58)*low*(0.21+0.77*sat(-n.x*sign(p.x)));
    float footing = max(low,smoothstep(1.2,4.8,y));
    return limestone*weather*((occ*clear*(sky+rose+lift)+sun+crossLight)*(0.81+0.24*footing)+lantern);
}

// March the light path through the same windows and lancets as the nave.
// Stratify motes in world-space slices and clip them to the visible surface.
vec3 applyAtmosphere(vec3 eye, vec3 ray, vec3 col, float depth, float zScroll, float t, float sunbeams, float dialGlow, float dust) {
    float fog = 1.0-exp(-0.0058*depth);
    vec3 scatter = mix(vec3(0.027,0.028,0.031),vec3(0.156,0.113,0.068),dialGlow*0.73);
    vec3 c = mix(col,scatter,fog);
    float stepD = depth/10.0;
    float extinction = exp(-0.059*stepD);
    float trans = 1.0;
    float shaft = 0.0;
    for (int i = 0; i<10; i++) {
        float s = (float(i)+0.50)*stepD;
        vec3 p = eye+s*ray;
        float light = sidelight(p,zScroll);
        shaft += trans*light;
        trans *= extinction;
    }
    float wisp = 0.82+0.18*noise2(vec2(4.0*ray.x+0.25*cos(t),7.0*ray.y+0.22*sin(t)));
    c += vec3(1.0,0.74,0.43)*shaft*stepD*(0.001+0.014*sunbeams)*wisp;
    // A high slit above the far clock station throws a thin fan through
    // the moving galleries. Integrate each ribbon up to the first hit.
    float beamT = 12.85/max(0.02,ray.z-0.16*ray.x);
    if (rigChanged()) {
        float projectedZ = ray.z-0.16*ray.x;
        float toSlit = 12.85-eye.z+0.16*eye.x;
        beamT = 80.0;
        if (toSlit*projectedZ>0.0 && abs(projectedZ)>0.00001) { beamT = toSlit/projectedZ; }
    }
    vec3 bp = eye+ray*beamT;
    float crossY = bp.y-0.67*bp.x-2.64;
    float height = 0.64+0.09*sin(t);
    float fan = exp(-sq(crossY*1.72))+0.56*exp(-sq((crossY-height)*4.3));
    fan += 0.30*exp(-sq((crossY+0.74)*6.6))+0.14*exp(-sq((crossY-1.06)*12.1));
    float gate = smoothstep(-2.94,1.53,bp.x)*(1.0-smoothstep(4.0,6.1,bp.x));
    float dustLight = wisp*gate*smoothstep(-1.13,1.13,depth-beamT);
    c += vec3(0.131,0.106,0.074)*fan*dustLight*sunbeams;

    // The side and vault views cross the main dust planes edge-on.
    // Feather into world-locked grains lit by the same rose window.
    float longitudinal = smoothstep(0.012,0.14,abs(ray.z));
    float transverse = smoothstep(0.4,0.8,abs(ray.x));
    for (int layer = 0; layer<3; layer++) {
        if (layer>0 && longitudinal>=1.0) { break; }
        float sweep = ray.z;
        float eyeAxis = eye.z;
        float visibility = longitudinal;
        float travelAxis = zScroll;
        if (layer>0) { travelAxis = 0.0; }
        if (layer==1) { sweep = ray.x; eyeAxis = eye.x; visibility = (1.0-longitudinal)*transverse; }
        if (layer==2) { sweep = ray.y; eyeAxis = eye.y; visibility = (1.0-longitudinal)*(1.0-transverse); }
        if (visibility<=0.0) { continue; }
        for (int k = 0; k<10; k++) {
            float plane = floor((eyeAxis+travelAxis)/2.0)+sign(sweep)*float(k);
            float seed = wrapMod(plane,6.0);
            float z = (plane+0.37+0.11*sin(t+seed))*2.0-travelAxis;
            float s = (z-eyeAxis)/(sign(sweep)*max(0.001,abs(sweep)));
            if (s>depth) { break; }
            if (s<0.38) { continue; }
            vec3 p = eye+s*ray;
            vec2 patchPos = p.xy;
            if (layer==1) { patchPos = vec2((p.z+zScroll)*(56.0/(PERIOD_Z*4.7)),p.y); }
            if (layer==2) { patchPos = vec2(p.x,(p.z+zScroll)*(56.0/(PERIOD_Z*4.7))); }
            vec2 q = patchPos*4.7+vec2(0.25*sin(t+seed),0.32*cos(t-seed));
            vec2 id = floor(q)+vec2(27.61*seed,47.37);
            if (layer==1) { id.x = wrapMod(floor(q.x),56.0)+27.61*seed; }
            if (layer==2) { id.y = wrapMod(floor(q.y),56.0)+47.37; }
            float h = hash21(ivec2(roundEven((id)*100.0)));
            if (h<0.875) { continue; }
            vec2 off = fract(q)-vec2(0.5)-0.54*(vec2(hash21(ivec2(roundEven((id+vec2(10.1))*100.0))),hash21(ivec2(roundEven((id+vec2(5.63))*100.0))))-vec2(0.5));
            if (max(abs(off.x),abs(off.y))>0.42) { continue; }
            float r = 0.013+0.004*s+0.008*abs(6.1-s);
            float mote = exp(-dot(off,off)/(r*r));
            float weight = (0.037+0.26*sidelight(p,zScroll))*smoothstep(0.43,2.8,s);
            weight *= smoothstep(0.0,0.14,depth-s)*(1.0-smoothstep(12.0,18.0,s));
            c += vec3(1.10,0.89,0.51)*mote*weight*dust*visibility;
        }
    }
    float align = sat(dot(ray,normalize(vec3(0.0,4.85,19.4)-eye)));
    return c+vec3(0.107,0.081,0.056)*pow(align,41.0)*dialGlow*0.28*smoothstep(5.6,20.0,depth);
}

vec2 folded(vec2 p) {
    return (vec2(1.0)-abs(p.yx))*(step(vec2(0.0),p)*2.0-vec2(1.0));
}
vec3 recover(vec2 p) {
    float z = 1.0-abs(p.x)-abs(p.y);
    vec2 v = p;
    if (z<0.0) { v = folded(p); }
    return normalize(vec3(v,z));
}
// At depth breaks use the closest sample in the image plane.
// Within a course reconstruct depth continuously to keep the
// diamond panes and stone joints fixed in world space.
vec4 masonry(vec2 uv) {
    ivec2 size = ivec2(textureSize(naveTex,0));
    vec2 q = clamp(uv*vec2(size)-vec2(0.5),vec2(0.0),max(vec2(0.0),vec2(size)-vec2(1.001)));
    ivec2 ij = ivec2(floor(q));
    ivec2 next = min(ij+ivec2(1),size-ivec2(1));
    vec4 center = texelFetch(naveTex,ivec2(floor(q+vec2(0.5))),0);
    vec4 a = texelFetch(naveTex,ij,0);
    vec4 b = texelFetch(naveTex,ivec2(next.x,ij.y),0);
    vec4 c = texelFetch(naveTex,ivec2(ij.x,next.y),0);
    vec4 e = texelFetch(naveTex,next,0);
    vec2 f = fract(q);
    vec4 weights = vec4((1.0-f.x)*(1.0-f.y),f.x*(1.0-f.y),(1.0-f.x)*f.y,f.x*f.y);
    vec4 diff = abs(vec4(a.x,b.x,c.x,e.x)-vec4(center.x));
    vec4 tag = abs(vec4(a.y,b.y,c.y,e.y)-vec4(center.y));
    weights *= vec4(1.0)-smoothstep(vec4(0.089),vec4(0.371),diff+tag);
    float d = dot(weights,vec4(a.x,b.x,c.x,e.x))/max(0.0001,dot(weights,vec4(1.0)));
    return vec4(d,center.yzw);
}

void main() {
    vec2 res = max(resolution, vec2(1.0));
    vec2 uv = ((v_texCoord-vec2(0.5))*res) / min(res.y, res.x * 1.24);
    float t = fract(time) * TAU;
    float zScroll = fract(travel) * PERIOD_Z+1.30;

    float alt = sat(altitude) - 0.5;
    vec3 eye = vec3(
        0.16 * sin(t),
        4.32 + 0.74 * alt + 0.06 * cos(t),
        0.0
    );
    vec3 lookAt = vec3(
        -0.06 * sin(t),
        5.28 + 0.36 * alt,
        19.4
    );
    vec3 fwd = normalize(lookAt - eye);
    vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
    vec3 up = cross(fwd, right);
    vec3 ray = normalize(fwd * 1.02 + right * uv.x + up * uv.y);
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.50);
        ray = normalize(rigDirection(fwd*1.02+rigFov()*(right*uv.x+up*uv.y),right,up,fwd));
        if (!inAisle(eye)) {
            float entryT = hallEntry(eye,ray,zScroll);
            if (entryT<0.0) { fragColor = vec4(0.009,0.005,0.002,1.0); return; }
            eye = eye+ray*entryT;
        }
    }

    float bestT = 40.0;
    if (ray.z>0.001) { bestT = (19.4-eye.z)/ray.z; }
    if (ray.z< -0.001) { bestT = (-16.6-eye.z)/ray.z; }

    vec4 stoneHit = masonry(v_texCoord);
    if (stoneHit.y>0.5) { bestT = stoneHit.x; }
    vec3 finalCol = vec3(0.04, 0.035, 0.03);
    bool hitSolid = false;

    // The masonry depth clips wheels, axles and both pendulums.
    float gT;
    vec3 gN;
    vec3 gCol;
    if (traceClockworkGears(eye, ray, bestT, zScroll, t, gT, gN, gCol)) {
        bestT = gT;
        finalCol = gCol;
        hitSolid = true;
    }
    if (tracePendulums(eye, ray, bestT, t, gT, gN, gCol)) {
        bestT = gT;
        finalCol = gCol;
        hitSolid = true;
    }

    if (!hitSolid && stoneHit.y>0.5) {
        vec3 p = eye+bestT*ray;
        finalCol = shadeCathedral(p,recover(stoneHit.zw),ray,stoneHit.y,zScroll,sunbeams,dialGlow);
        hitSolid = true;
    }
    if (!hitSolid && ray.z > 0.001) {
        finalCol = shadeClockRoseWall(eye + ray * bestT, fract(gearTurn), sunbeams, dialGlow);
    } else if (!hitSolid && ray.z< -0.001) {
        // The west clock is seen from the back through cooler hammered glass.
        vec3 west = eye + ray*bestT;
        west.x = -west.x;
        finalCol = vec3(0.48,0.61,0.75)*shadeClockRoseWall(west,fract(1.0-gearTurn),0.64*sunbeams,0.79*dialGlow);
    }

    finalCol = applyAtmosphere(eye, ray, finalCol, bestT, zScroll, t, sunbeams, dialGlow, dust);
    fragColor = vec4(max(finalCol, vec3(0.0)), 1.0);
}
