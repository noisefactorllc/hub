struct Uniforms {
    data : array<vec4<f32>, 3>,
};
@group(0) @binding(0) var<uniform> uniforms : Uniforms;

@group(0) @binding(1) var gearTex: texture_2d<f32>;

@group(0) @binding(2) var naveTex: texture_2d<f32>;

const PI : f32 = 3.14159265359;
const TAU : f32 = 6.28318530718;
const BAY_Z : f32 = 6.0;
const PERIOD_Z : f32 = 12.0;

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn sat(x : f32) -> f32 { return clamp(x, 0.0, 1.0); }

fn sq(x : f32) -> f32 { return x * x; }

fn wrapMod(x : f32, m : f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var uv: vec2f = vec2f((((p+vec2i(1000000000))%vec2i(1000000))*1031)%vec2i(1000000))*0.000001;
    var p3: vec3f = uv.xyx;
    // Bound each stage before reducing. A contracted dot product can
    // otherwise move a stone or a tree across the cell boundary.
    var term: vec3f = min(p3*(p3.yzx+vec3f(33.33)),vec3f(35.0));
    var pair: f32 = min(term.x+term.y,70.0);
    p3 += vec3f(min(pair+term.z,105.0));
    return fract((p3.x + p3.y) * p3.z);
}

fn noise2(p : vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (vec2<f32>(3.0) - 2.0 * f);
    return mix(
        mix(hash21(vec2i(round((i)*100.0))), hash21(vec2i(round((i + vec2<f32>(1.0, 0.0))*100.0))), u.x),
        mix(hash21(vec2i(round((i + vec2<f32>(0.0, 1.0))*100.0))), hash21(vec2i(round((i + vec2<f32>(1.0, 1.0))*100.0))), u.x),
        u.y
    );
}

fn noise2Z(p : vec2<f32>, repY : f32) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (vec2<f32>(3.0) - 2.0 * f);
    let y0 = wrapMod(i.y, repY);
    let y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(vec2i(round((vec2<f32>(i.x, y0))*100.0))), hash21(vec2i(round((vec2<f32>(i.x + 1.0, y0))*100.0))), u.x),
        mix(hash21(vec2i(round((vec2<f32>(i.x, y1))*100.0))), hash21(vec2i(round((vec2<f32>(i.x + 1.0, y1))*100.0))), u.x),
        u.y
    );
}

fn fbm4(pIn : vec2<f32>) -> f32 {
    var p = pIn;
    var s = 0.0;
    var a = 0.5;
    for (var i : i32 = 0; i < 4; i = i + 1) {
        s += a * noise2(p);
        p = vec2<f32>(0.80 * p.x + 0.60 * p.y, -0.60 * p.x + 0.80 * p.y) * 2.03 + vec2<f32>(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

fn sdBox(p : vec3<f32>, b : vec3<f32>) -> f32 {
    let q = abs(p) - b;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn sdSeg2(p : vec2<f32>, a : vec2<f32>, b : vec2<f32>) -> f32 {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / max(1e-6, dot(ba, ba)), 0.0, 1.0);
    return length(pa - ba * h);
}

// Crisp Roman numeral SDF in local upright glyph space (x left-to-right, y bottom-to-top).
fn hourStroke(y: f32, x: f32, hour: f32) -> f32 {
    var ones: f32 = wrapMod(hour, 5.0);
    var before: f32 = step(3.5, ones);
    var countI: f32 = mix(ones, 1.0, before);
    var wide: f32 = step(4.0, hour);
    var glyphW: f32 = 0.088 * countI + 0.21 * wide;
    var at: f32 = x + 0.50 * glyphW;
    var ink: f32 = 0.8;
    if (wide > 0.0) {
        var center: f32 = before * 0.088 + 0.105;
        var u: f32 = abs(at - center);
        var v: f32 = abs(u - (0.044 + 0.27 * (y + 0.02)));
        if (hour > 8.5) { v = abs(u - 0.45 * abs(y)); }
        ink = min(ink, v - 0.020);
    }
    var k: f32 = at - 0.21 * wide * (1.0 - before);
    var d: f32 = abs(wrapMod(k, 0.088) - 0.044);
    if (k >= 0.0 && k < 0.088 * countI) {
        ink = min(ink, d - 0.019);
    }
    // Subtle Roman top & bottom horizontal serif bars spanning the glyph width.
    var serif: f32 = max(abs(abs(y) - 0.142) - 0.014, abs(x) - (0.50 * glyphW + 0.005));
    ink = min(ink, serif);
    return max(ink, abs(y) - 0.156);
}

fn shadeClockRoseWall(p: vec3f, phase: f32, sun: f32, glow: f32) -> vec3f {
    var c: vec2f = p.xy - vec2f(0.0, 4.85);
    var r: f32 = length(c);
    var angle: f32 = atan2(c.x, c.y + 1e-6);
    var radius: f32 = 2.48;
    var aa: f32 = 0.016;
    var sec: f32 = wrapMod(angle + PI / 12.0, TAU / 12.0) - PI / 12.0;
    var wedge: f32 = floor(wrapMod(angle + PI / 12.0, TAU) / (TAU / 12.0));
    var hour: f32 = wedge;
    if (hour == 0.0) { hour = 12.0; }
    var age: f32 = fbm4(c * 4.38);
    var stain: f32 = noise2(c * 18.0);
    if (r > radius) {
        var a: f32 = abs(p.x);
        var y: f32 = p.y;
        var arch: f32 = length(vec2f(a + 0.24, max(0.0, y - 0.63))) - 1.38;
        var jamb: f32 = abs(a - 2.76);
        var drum: f32 = r - 2.48;
        var courses: f32 = y * 3.60;
        var stone: f32 = p.x * 1.64 + floor(courses) * 0.5;
        var mortar: f32 = smoothstep(0.422, 0.49, max(abs(fract(courses) - 0.5), abs(fract(stone) - 0.5)));
        var m: f32 = hash21(vec2i(round((vec2f(floor(stone), floor(courses)))*100.0)));
        var rib: f32 = 1.0 - smoothstep(0.02, 0.08, abs(drum - 0.28));
        var ring: f32 = 1.0 - smoothstep(0.01, 0.055, abs(drum - 0.12));
        var radial: f32 = 1.0 - smoothstep(0.56, 0.76, drum);
        var cuts: f32 = 1.0 - smoothstep(0.031, 0.084, abs(sin(36.0 * angle)));
        // Carve the oculus molding into the masonry.
        var bevel: f32 = (0.042 + 0.095 * ring + 0.038 * rib) * radial * (1.0 - 0.78 * cuts);
        var post: f32 = 1.0 - smoothstep(0.12, 0.28, jamb);
        var shadow: f32 = 1.0 - 0.74 * smoothstep(0.0, 0.045, y - 1.93) * (1.0 - smoothstep(0.045, 0.49, y - 1.93));
        var solid: f32 = mix(0.018, 0.046, m) * (1.0 - 0.45 * mortar) * shadow;
        solid *= 1.0 - 0.65 * radial;
        solid += bevel + post * (0.016 + 0.023 * cos(35.0 * jamb));
        solid += 0.042 * (1.0 - smoothstep(0.0, 0.17, abs(arch - 0.212)));
        solid *= 0.32 + age * 0.84 + stain * 0.42;
        solid *= 0.19 + 0.81 * smoothstep(0.0, 0.14, arch);
        var stoneCol: vec3f = vec3f(0.84, 0.72, 0.58) * solid;
        return stoneCol * (0.42 + 0.34 * glow) + vec3f(0.16, 0.085, 0.026) * glow * exp(-drum * 3.15);
    }
    // Keep the lower arc upright in the frame of the viewer.
    var bottomFlip: f32 = step(3.5, hour) * (1.0 - step(8.5, hour));
    var gx: f32 = mix(sec * r, -sec * r, bottomFlip);
    var gy: f32 = mix(r - 2.045, -(r - 2.045), bottomFlip);
    var hourInk: f32 = hourStroke(gy, gx, hour);

    var division: f32 = (PI / 12.0 - abs(sec)) * r;
    var spoke: f32 = abs(sec) * r;
    var tick: f32 = abs(wrapMod(angle + PI / 60.0, TAU / 60.0) - PI / 60.0) * r;
    var ribs: f32 = min(abs(r - 2.42) - 0.048, abs(r - 2.30) - 0.024);
    ribs = min(ribs, min(abs(r - 1.80) - 0.034, abs(r - 1.71) - 0.020));
    ribs = min(ribs, min(abs(r - 0.64) - 0.026, abs(r - 0.30) - 0.018));
    ribs = min(ribs, max(division - 0.026, 0.12 - r));
    ribs = min(ribs, max(tick - 0.012, 2.24 - r));
    var lobes: f32 = length(vec2f(sin(sec) * r, cos(sec) * r - 1.340));
    ribs = min(ribs, abs(lobes - 0.342) - 0.024);
    var nimbus: f32 = abs(r - 1.19 - 0.32 * cos(angle * 12.0)) - 0.028;
    ribs = min(ribs, nimbus);
    ribs = min(ribs, max(max(spoke - 0.028, r - 1.72), 0.30 - r));

    // Light diffuses through the petals toward the center.
    var cells: f32 = hash21(vec2i(round((vec2f(wedge, floor(r * 5.0)))*100.0)));
    var radCore: f32 = 1.0 - smoothstep(0.18, 2.35, r);
    var deepAmber: vec3f = vec3f(0.88, 0.34, 0.055);
    var honeyGold: vec3f = vec3f(1.22, 0.74, 0.19);
    var sunCore: vec3f = vec3f(1.44, 1.08, 0.46);
    var glass: vec3f = mix(deepAmber, honeyGold, sat(0.28 + 0.34 * cells + 0.38 * age));
    glass = mix(glass, sunCore, radCore * (0.48 + 0.28 * glow));
    var spot: f32 = exp(-dot(c - vec2f(0.75, 0.22), c - vec2f(0.75, 0.22)) * 0.58);
    glass *= (0.72 + 0.38 * age + 0.16 * stain) * (0.42 + 0.68 * glow + 0.24 * sun * spot);
    glass *= 1.0 - 0.26 * smoothstep(1.35, 2.44, r);

    var aged: vec3f = vec3f(0.016, 0.011, 0.006) + vec3f(0.048, 0.032, 0.012) * stain;
    var col: vec3f = mix(aged, glass, smoothstep(-aa, aa, min(hourInk, ribs)));

    var minute: f32 = phase * TAU + 0.65;
    var hr: f32 = 2.15 + 0.11 * sin(phase * TAU);
    var m: vec2f = vec2f(sin(minute), cos(minute));
    var h: vec2f = vec2f(sin(hr), cos(hr));
    var hands: f32 = min(sdSeg2(c, -m * 0.44, m * 2.22) - 0.052, sdSeg2(c, -h * 0.34, h * 1.52) - 0.070);
    hands = min(hands, min(length(c - m * 1.76) - 0.102, length(c - h * 1.12) - 0.132));
    hands = min(hands, r - 0.155);
    var iron: vec3f = vec3f(0.012, 0.009, 0.006) + vec3f(0.042, 0.025, 0.008) * glow;
    return mix(iron, col, smoothstep(-aa, aa, hands));
}

// Compound piers and ribbed vaults meet on the same repeating spring line.
fn mapCathedral(p: vec3f, zScroll: f32) -> vec2f {
    var z: f32 = p.z+zScroll;
    var ax: f32 = abs(p.x);
    var bz: f32 = wrapMod(z,BAY_Z)-3.0;
    var dz: f32 = 3.0-abs(bz);
    var x: f32 = ax-4.65;
    var y: f32 = p.y;
    var crown: f32 = max(9.77-0.115*ax-0.127*ax*ax,7.55-0.68*abs(ax-6.35));
    var thrust: f32 = abs(abs(bz)-0.652*ax);
    var ribs: f32 = min(dz,thrust);
    var vault: f32 = (crown-y)*(0.99-0.067*min(4.7,ax));
    var diagonal: f32 = max(ribs-0.080,vault-0.23);
    vault = min(vault,min(diagonal,max(abs(ribs-0.135)-0.033,vault-0.14)));
    var radius: f32 = length(vec2f(x,dz));
    var shaft: f32 = min(radius-0.398,length(vec2f(abs(x)-0.356,dz))-0.148);
    shaft = min(shaft,length(vec2f(x,dz-0.344))-0.147);
    shaft = min(shaft,length(vec2f(abs(x)-0.303,dz-0.270))-0.104);
    var neck: f32 = max(radius-0.578,abs(y-5.48)-0.124);
    neck = min(neck,max(radius-0.632,abs(y-5.67)-0.068));
    var tier: f32 = max(radius-0.58,abs(y-0.22)-0.33);
    var pier: f32 = min(shaft,min(neck,tier));
    var opening: f32 = length(vec2f(abs(bz)+0.63,max(0.0,y-4.46)))-2.93;
    var tunnel: f32 = max(abs(x)-0.285,max(4.33-y,-opening));
    var reveal: f32 = max(max(abs(x)-0.436,abs(opening-0.116)-0.115),4.45-y);
    var arc: f32 = min(tunnel,reveal);
    var sill: f32 = min(max(abs(x)-0.54,abs(y-2.72)-0.19),max(abs(x)-0.60,abs(y-2.98)-0.043));
    var top: f32 = max(abs(x+0.41)-0.119,abs(y-3.48)-0.073);
    var spindle: f32 = length(vec2f(x+0.42,wrapMod(z+0.25,0.50)-0.25));
    var rail: f32 = min(top,max(spindle-0.047-0.039*smoothstep(0.06,0.18,abs(y-3.25)),abs(y-3.25)-0.26));
    var parapet: f32 = abs(wrapMod(z,0.50)-0.25);
    var crest: f32 = length(vec2f(parapet+0.049,max(0.0,y-3.25)))-0.244;
    var laceStone: f32 = max(max(abs(x+0.42)-0.048,min(abs(crest-0.042)-0.036,-crest)),max(3.18-y,y-3.541));
    rail = min(rail,laceStone);
    var door: f32 = length(vec2f(abs(bz)+0.975,max(y-0.26,0.0)))-2.32;
    sill = min(sill,max(max(abs(x)-0.342,y-2.71),-door));
    sill = min(sill,max(max(abs(x)-0.493,y-2.62),abs(door-0.096)-0.10));
    var inner: f32 = min(vault,min(pier,min(arc,min(rail,sill))));
    var entrance: f32 = length(vec2f(ax+0.24,max(y-0.63,0.0)))-1.38;
    var casing: f32 = max(min(abs(p.z-19.28),abs(p.z+16.48))-0.12,min(abs(entrance-0.115)-0.11,abs(y-1.992)-0.063));
    var walk: f32 = max(ax-1.28,abs(y+0.17)-0.17);
    var floorD: f32 = min(walk,y+3.46);
    var aperture: f32 = max(length(vec2f(abs(bz)+0.32,max(0.0,y-4.96)))-2.58,3.1-y);
    var wall: f32 = max(6.65-ax,-aperture);
    var stone: f32 = min(casing,min(wall,min(inner,floorD)));
    var glass: f32 = max(6.96-ax,aperture);
    var railTop: f32 = max(abs(ax-1.24)-0.032,abs(y-0.82)-0.03);
    var baluster: f32 = max(max(abs(ax-1.24)-0.025,abs(y-0.40)-0.42),abs(wrapMod(z,0.75)-0.375)-0.028);
    var column: f32 = max(max(abs(ax-3.68)-0.068,abs(y-3.19)-3.98),abs(abs(bz)-1.55)-0.077);
    var frame: f32 = max(max(abs(ax-3.68)-0.078,abs(abs(y-3.50)-2.40)-0.08),abs(bz)-1.635);
    var overhead: f32 = min(max(abs(ax-3.68)-0.067,abs(y-7.1)-0.111),max(abs(ax-3.66)-0.45,abs(y-7.20)-0.039));
    var lattice: f32 = abs(wrapMod(z,0.30)-0.15);
    var lace: f32 = max(max(abs(ax-3.66)-0.32,lattice-0.032),abs(y-7.28)-0.026);
    var bolts: f32 = max(abs(ax-3.68)-0.062,min(abs(abs(bz)-0.60)-0.090,abs(abs(bz)-0.1227)-0.082));
    bolts = max(bolts,abs(y-3.29)-2.25);
    var iron: f32 = min(min(railTop,baluster),min(bolts,min(frame,min(column,min(overhead,lace)))));
    if (y<2.0) {
        var deck: f32 = max(max(1.23-ax,ax-3.10),abs(y+0.02)-0.079);
        var latticeD: f32 = max(abs(bz)-1.45,deck);
        var stile: f32 = max(abs(abs(bz)-1.46)-0.026,max(1.23-ax,ax-3.20));
        var post: f32 = max(abs(wrapMod(ax,0.60)-0.31)-0.026,abs(y-0.54)-0.5);
        var hand: f32 = max(stile,min(abs(y-0.96)-0.040,min(abs(y-0.55)-0.023,post)));
        iron = min(iron,min(hand,latticeD));
    } else { iron = min(iron,y-1.0); }
    var shaftArm: f32 = max(abs(ax-3.22)-0.54,abs(y-7.15)-0.061);
    var brace: f32 = max(abs(ax-2.75)-0.054,max(abs(y-7.51)-0.41,abs(dz-0.11)-0.139));
    var joist: f32 = max(shaftArm,abs(wrapMod(z,0.60)-0.30)-0.041);
    var girder: f32 = max(abs(ax-2.73)-0.067,abs(y-7.12)-0.085);
    iron = min(iron,min(girder,min(joist,brace)));
    if (glass<iron && glass<stone) { return vec2f(glass,3.0); }
    if (iron<stone) { return vec2f(iron,2.0); }
    return vec2f(stone,1.0);
}

// Cross the clock walls and the masonry from behind. Both passes use
// the same segment so depth, gears and dust start at the same point.
fn inAisle(eye: vec3f) -> bool {
    return abs(eye.x)<2.63 && eye.y>1.07 && eye.y<6.52 && eye.z> -16.28 && eye.z<19.08;
}
fn hallEntry(eye: vec3f, ray: vec3f, scroll: f32) -> f32 {
    let inv = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    let slab0 = (vec3f(-6.96,-3.46,-16.6)-eye)*inv;
    let slab1 = (vec3f(6.96,9.77,19.4)-eye)*inv;
    let lo = min(slab0,slab1);
    let hi = max(slab0,slab1);
    var walkT = max(0.0,max(max(lo.x,lo.y),lo.z));
    let exitT = min(min(hi.x,hi.y),hi.z);
    var lastT = walkT;
    for (var j=0; j<48; j++) {
        if (walkT>=exitT) { break; }
        let stoneD = mapCathedral(eye+ray*walkT,scroll).x;
        if (stoneD>=0.0145) {
            if (j==0) { return walkT; }
            for (var k=0; k<6; k++) {
                let midT = 0.5*(lastT+walkT);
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
fn tracery(zy: vec2f) -> f32 {
    var z: f32 = wrapMod(zy.x,6.0)-3.0;
    var y: f32 = zy.y;
    var opening: f32 = max(length(vec2f(abs(z)+0.32,max(0.0,y-4.96)))-2.58,3.12-y);
    var narrow: f32 = abs(wrapMod(z+0.37,0.74)-0.37);
    var crossbar: f32 = abs(wrapMod(y-3.16,0.91)-0.455);
    var lead: f32 = min(narrow,0.73*crossbar);
    var quatre: f32 = length(vec2f(abs(z)-0.48,y-5.92));
    var stained: f32 = 0.18+0.82*smoothstep(0.016,0.079,min(lead,abs(quatre-0.38)));
    return stained*(1.0-smoothstep(-0.095,0.0,opening));
}

fn sidelight(p: vec3f, zScroll: f32) -> f32 {
    var reach: f32 = 6.96-p.x;
    var lightZY: vec2f = vec2f(p.z+zScroll+0.37*reach,p.y+0.58*reach);
    if (lightZY.y<3.0 || lightZY.y>7.55) { return 0.0; }
    var gateX: f32 = max(0.0,4.65-p.x);
    var aperture: f32 = abs(wrapMod(p.z+zScroll+0.37*gateX,6.0)-3.0);
    var gateY: f32 = p.y+0.58*gateX;
    var hoop: f32 = length(vec2f(aperture+0.63,max(0.0,gateY-4.46)));
    var span: f32 = 1.0-smoothstep(2.73,3.0,hoop);
    return tracery(lightZY)*mix(span,1.0,smoothstep(4.25,4.90,p.x));
}

fn shadeLancetGlass(p: vec3f, z: f32, y: f32, g: f32) -> vec3f {
    var windowLight: f32 = mix(0.54, 1.24, step(0.0, p.x));
    var b: f32 = wrapMod(z, 6.0) - 3.0;
    // Diamond lead cames and wavy crown glass.
    var qA: f32 = abs(fract((b * 2.25 + y * 1.65) * 1.35) - 0.5);
    var qB: f32 = abs(fract((b * 2.25 - y * 1.65) * 1.35) - 0.5);
    var came: f32 = smoothstep(0.022, 0.068, min(qA, qB));
    var wavy: f32 = noise2Z(vec2f(y * 3.8 + b * 1.4, z * 2.0), 24.0);
    var topSun: f32 = smoothstep(3.1, 6.4, y);
    var skyTint: vec3f = mix(vec3f(0.58, 0.60, 0.66), vec3f(1.22, 0.96, 0.62), sat(0.42 + 0.42 * topSun + 0.16 * wavy));
    var glowWash: vec3f = mix(vec3f(0.18, 0.15, 0.12), skyTint, 0.32 + 0.68 * came);
    return glowWash * tracery(vec2f(z, y)) * windowLight * g;
}

fn shadeStoneWalkway(p: vec3f, n: vec3f, d: vec3f, r: vec3f, L: vec3f, back: vec3f, z: f32, chip: f32, spot: f32, g: f32, dialGlow: f32) -> vec3f {
    var row: f32 = floor(z * (4.0 / 3.0));
    var colIdx: f32 = floor(p.x * 1.45 + wrapMod(row, 2.0) * 0.5);
    var slabUV: vec2f = vec2f(p.x * 1.45 + wrapMod(row, 2.0) * 0.5, z * (4.0 / 3.0));
    var edge: vec2f = abs(fract(slabUV) - vec2f(0.5));
    var mortar: f32 = smoothstep(0.455, 0.496, max(edge.x, edge.y));
    var slabTone: f32 = hash21(vec2i(round((vec2f(colIdx, wrapMod(row, 16.0)))*100.0)));
    var grit: f32 = noise2Z(vec2f(p.x * 14.0, z * 11.0), 132.0);
    var flagstone: vec3f = mix(vec3f(0.068, 0.062, 0.056), vec3f(0.185, 0.165, 0.138), sat(0.45 * slabTone + 0.35 * grit + 0.20 * chip));
    var stoneN: vec3f = normalize(n + vec3f((grit - 0.5) * 0.14, 0.0, (chip - 0.5) * 0.14));
    var sun: f32 = g * spot * (0.28 + 0.72 * sat(dot(stoneN, L)));
    var sheen: f32 = 0.025 * pow(sat(dot(d, r)), 14.0) + 0.14 * pow(sat(dot(d, r)), 72.0);
    return (flagstone * (vec3f(0.085, 0.082, 0.078) + back * 0.85 + vec3f(0.76, 0.58, 0.36) * sun)
           + vec3f(0.95, 0.66, 0.34) * sheen * dialGlow * (0.45 + 0.55 * grit)) * (1.0 - 0.48 * mortar);
}

// Extrude the shared profile in the local frame of each wheel train.
fn edgeBevel(ab: vec2f, r: f32) -> f32 {
    return length(max(ab,vec2f(0.0)))+min(max(ab.x,ab.y),0.0)-r;
}

fn mapGearTrain3D(p: vec3f, gx: f32, axleCenter: f32, zScroll: f32, planeI: i32) -> vec2f {
    var z: f32 = p.z+zScroll;
    var bay: f32 = floor(z/BAY_Z);
    var bz: f32 = z-(bay+0.5)*BAY_Z;
    var alt: f32 = wrapMod(bay,2.0);
    var dy: f32 = 0.14*alt;
    if (planeI==1) { bz = -bz; dy = 1.28-0.12*alt; }
    var xy: vec2f = vec2f(bz,p.y-dy);
    var st: vec2f = clamp((xy+vec2f(3.0,0.5))*96.0-vec2f(0.5),vec2f(0.0),vec2f(574.999,526.999));
    var a: vec2f = fract(st);
    var i: vec2i = vec2i(st);
    var plane: vec4f = mix(mix(textureLoad(gearTex,i,0),textureLoad(gearTex,i+vec2i(1,0),0),a.x),
                     mix(textureLoad(gearTex,i+vec2i(0,1),0),textureLoad(gearTex,i+vec2i(1,1),0),a.x),a.y);
    var web: f32 = edgeBevel(vec2f(plane.x,abs(p.x-gx)-plane.w),0.012);
    var boss: f32 = edgeBevel(vec2f(plane.y,abs(p.x-gx)-0.15),0.014);
    var axle: f32 = edgeBevel(vec2f(plane.z,abs(p.x-axleCenter)-0.44),0.007);
    if (axle<min(web,boss)) { return vec2f(axle,2.0); }
    return vec2f(min(web,boss),1.0);
}

fn shadeGear(p: vec3f, ray: vec3f, n: vec3f, part: f32, zScroll: f32, planeI: i32, phase: f32, bBoost: f32, gBoost: f32, sBoost: f32) -> vec3f {
    var z: f32 = p.z+zScroll;
    var bay: f32 = floor(z/BAY_Z);
    var y: f32 = wrapMod(bay,2.0);
    var q: vec2f = vec2f(z-(bay+0.5)*BAY_Z,p.y-0.14*y);
    if (planeI==1) { q = vec2f(-q.x,p.y-1.28+0.12*y); }
    var a: vec2f = q-vec2f(-0.58,1.48);
    var b: vec2f = q-vec2f(0.6588,3.2495);
    var c: vec2f = q-vec2f(-0.1227,4.1601);
    var f1: f32 = length(a)-1.44;
    var f2: f32 = length(b)-0.72;
    var f3: f32 = length(c)-0.48;
    var angle: f32 = phase+0.15;
    var pitch: f32 = 1.44;
    var coord: vec2f = a;
    if (f2<f1) { pitch = 0.72; coord = b; angle = 5.54706-2.0*phase; }
    if (f3<min(f1,f2)) { pitch = 0.48; coord = c; angle = 0.25920+3.0*phase; }
    var grainDir: vec2f = vec2f(cos(angle),sin(angle));
    var uv: vec2f = vec2f(dot(grainDir,coord),dot(vec2f(-grainDir.y,grainDir.x),coord));
    var r: f32 = length(uv);
    var grooves: f32 = 0.5+0.5*sin(251.0*r);
    var wear: f32 = 1.0-smoothstep(0.0,0.045,abs(r-pitch+0.084));
    var ring: f32 = 1.0-smoothstep(0.011,0.024,abs(r-pitch*0.224));
    var patina: f32 = 0.64*noise2(uv*6.9)+0.36*noise2(uv*19.3);
    var grit: f32 = noise2(uv*74.4);
    var body: f32 = (0.37+0.67*patina+0.14*grooves)*(0.51+0.9*grit);
    var polish: f32 = sat(0.17+0.27*grooves+0.38*wear+0.55*ring+0.28*grit);
    var alloy: vec3f = mix(vec3f(0.022,0.018,0.014),vec3f(0.263,0.181,0.084),polish*bBoost);
    alloy = mix(alloy,vec3f(0.02,0.065,0.061),smoothstep(0.65,0.93,patina));
    if (part>1.5) { alloy = vec3f(0.043,0.042,0.042); }
    var l: vec3f = normalize(vec3f(1.0,0.58,0.37));
    var clockDir: vec3f = normalize(vec3f(0.0,4.85,19.4)-p);
    var rfl: vec3f = reflect(ray,n);
    var lit: f32 = sidelight(p,zScroll);
    var edge: f32 = pow(1.0-sat(dot(-ray,n)),3.0);
    var sky: f32 = sat(0.30+0.70*rfl.y);
    var window: f32 = smoothstep(0.92,0.994,dot(l,rfl))*sBoost;
    var rose: f32 = pow(sat(dot(clockDir,rfl)),46.0)*gBoost;
    var sun: f32 = sat(dot(n,l))*(0.15+lit)*sBoost;
    var face: f32 = sat(dot(n,clockDir))*gBoost;
    var litCol: vec3f = vec3f(0.121,0.118,0.123)*(0.74+0.4*sky)+vec3f(0.96,0.77,0.49)*(sun+0.46*face);
    var spec: vec3f = vec3f(0.90,0.71,0.47)*body*polish*(window*(0.47+lit)+rose*0.74+0.058*edge);
    var facing: f32 = sat(dot(n,normalize(vec3f(-sign(p.x),0.53,0.64))));
    var chase: f32 = 1.0-smoothstep(0.014,0.046,abs(r-pitch*0.825));
    var nearRim: f32 = 1.0-smoothstep(0.042,0.141,abs(r-pitch*0.918));
    var lip: f32 = (0.024*nearRim+0.085*chase+0.069*ring)*sky;
    var edgeTint: vec3f = vec3f(1.0,0.73,0.43)*lip*body;
    var grate: f32 = 1.0-smoothstep(0.2,0.6,abs(rfl.y));
    var cool: vec3f = vec3f(0.030,0.035,0.041)*sat(0.2+0.8*rfl.y)*grate;
    return body*alloy*(litCol+vec3f(0.104,0.098,0.090)*facing)+spec+edgeTint+cool;
}
struct HitRes {
    hit : bool,
    t : f32,
    n : vec3<f32>,
    col : vec3<f32>,
};

fn traceClockworkGears(eye : vec3<f32>, ray : vec3<f32>, tMax : f32, zScroll : f32, gearTurn : f32, sunbeams : f32, dialGlow : f32, brass : f32) -> HitRes {
    var outT = tMax;
    var outN = vec3<f32>(1.0, 0.0, 0.0);
    var outCol = vec3<f32>(0.0);
    if (abs(ray.x) < 0.0001) {
        return HitRes(false, tMax, outN, outCol);
    }

    var hitAny = false;
    let bBoost = 0.45 + 0.85 * sat(brass);
    let gBoost = 0.35 + 1.05 * sat(dialGlow);
    let sBoost = 0.35 + 0.90 * sat(sunbeams);

    let side = select(-1.0, 1.0, ray.x > 0.0);
    for (var planeI : i32 = 0; planeI < 2; planeI = planeI + 1) {
            let gx = side * select(4.00, 3.36, planeI == 0);
            let axleCenter = side * select(3.83, 3.54, planeI == 0);
            let xLo = min(gx - 0.19, axleCenter - 0.46);
            let xHi = max(gx + 0.19, axleCenter + 0.46);
            let tA = (xLo - eye.x) / ray.x;
            let tB = (xHi - eye.x) / ray.x;
            let t0 = max(0.45, min(tA, tB));
            let t1 = min(outT, max(tA, tB));
            if (t0 >= t1) { continue; }

            let pStart = eye + ray * t0;
            let pEnd = eye + ray * t1;
            if (max(pStart.z, pEnd.z) < -16.60 || min(pStart.z, pEnd.z) > 19.40) { continue; }
            if (max(pStart.y, pEnd.y) < -0.2 || min(pStart.y, pEnd.y) > 6.8) { continue; }

            var tm = t0;
            for (var st : i32 = 0; st < 20; st = st + 1) {
                if (tm >= t1) { break; }
                let p = eye + ray * tm;
                if (p.z < -16.60 || p.z > 19.40) { tm += 0.25; continue; }
                let gRes = mapGearTrain3D(p, gx, axleCenter, zScroll, planeI);
                if (gRes.x < 0.008) {
                    let e = 0.010;
                    let dx = mapGearTrain3D(p + vec3<f32>(e, 0.0, 0.0), gx, axleCenter, zScroll, planeI).x - gRes.x;
                    let dy = mapGearTrain3D(p + vec3<f32>(0.0, e, 0.0), gx, axleCenter, zScroll, planeI).x - gRes.x;
                    let dz = mapGearTrain3D(p + vec3<f32>(0.0, 0.0, e), gx, axleCenter, zScroll, planeI).x - gRes.x;
                    let n = normalize(vec3<f32>(dx, dy, dz) + vec3<f32>(1e-6));

                    var col: vec3f = shadeGear(p,ray,n,gRes.y,zScroll,planeI,fract(gearTurn)*TAU,bBoost,gBoost,sBoost);
                    outT = tm;
                    outN = n;
                    outCol = col;
                    hitAny = true;
                    break;
                }
                tm += max(0.014, gRes.x * 0.93);
            }
    }
    return HitRes(hitAny, outT, outN, outCol);
}

// A swinging polished counterweight reflects repeated high windows and
// dark rails. Turned flutes and medallions rotate with the pendulum.
fn weightLight(p: vec3f, normal: vec3f, axis: vec3f, ray: vec3f, metal: f32, rod: f32) -> vec3f {
    var vertical: f32 = dot(normal,axis);
    var az: f32 = atan2(normal.z,normal.x*axis.y-normal.y*axis.x);
    var edge: f32 = abs(vertical);
    var band: f32 = 1.0-smoothstep(0.022,0.038,abs(edge-0.31));
    var rib: f32 = smoothstep(0.96,0.995,cos(az*12.0));
    var chased: f32 = sat(band+rib*0.56+smoothstep(0.92,0.96,edge));
    var turning: f32 = sin(295.0*vertical+2.0*az);
    var n: vec3f = normalize(normal+axis*(turning*0.009+band*0.12*sign(vertical)));
    var r: vec3f = reflect(ray,n);
    var angle: f32 = atan2(r.z,abs(r.x)+1e-5);
    var wall: f32 = sat(1.0-abs(r.y-0.34)*2.5);
    var aperture: f32 = smoothstep(0.26,0.70,cos(11.0*angle-0.4));
    var bars: f32 = 1.0-smoothstep(0.06,0.12,abs(sin(39.0*angle)));
    var glass: f32 = aperture*wall*(1.0-0.95*bars)*(0.075+1.72*smoothstep(-0.15,0.12,r.x));
    var glint: f32 = pow(sat(dot(r,normalize(vec3f(0.69,0.5,-0.41)))),mix(115.0,31.0,rod));
    var fresnel: f32 = pow(1.0-sat(dot(n,-ray)),4.0);
    var polish: f32 = 0.55+0.34*metal+(0.1-0.079*rod)*turning;
    var stain: f32 = noise2(vec2f(az*17.0,vertical*31.5));
    var alloy: vec3f = mix(vec3f(0.23,0.145,0.059),vec3f(0.41,0.293,0.141),chased);
    var sky: vec3f = vec3f(0.007,0.006,0.004)+vec3f(0.113,0.067,0.018)*smoothstep(-0.12,0.91,r.y);
    var key: f32 = pow(sat(dot(r,normalize(vec3f(0.792,0.47,-0.40)))),mix(29.0,12.0,rod));
    var stripe: f32 = 1.0-smoothstep(0.013,0.059,abs(dot(n,axis)+0.38));
    var light: vec3f = vec3f(1.0,0.75,0.43)*(glass*(0.76-0.29*rod)+(2.0-1.61*rod)*glint+0.10*fresnel+key*0.74+0.18*stripe*sky.r);
    var shine: vec3f = mix(sky,light+sky,0.52+0.46*metal);
    return (0.21+0.30*stain+0.18*rod)*alloy*(0.22+0.48*sat(n.x*0.84+n.y*0.47))+shine*polish;
}

fn tracePendulums(eye : vec3<f32>, ray : vec3<f32>, tMax : f32, pendulum : f32, sunbeams : f32, dialGlow : f32, brass : f32) -> HitRes {
    var outT = tMax;
    var outN = vec3<f32>(0.0, 0.0, -1.0);
    var outCol = vec3<f32>(0.0);


    var hitAny = false;
    var swing: f32 = 0.351 * sin(fract(pendulum) * TAU + 0.42);
    for (var k: i32 = 0; k < 2; k++) {
        var second: f32 = f32(k);
        var angle: f32 = mix(swing, 0.286 - 0.76 * swing, second);
        var axis: vec3f = vec3f(sin(angle), -cos(angle), 0.0);
        var side: vec3f = vec3f(cos(angle), sin(angle), 0.0);
        var pivot: vec3f = vec3f(0.0, 10.02, mix(8.82, 15.23, second));
        var lengthRod: f32 = mix(5.61, 6.92, second);
        var radius: f32 = mix(0.54, 0.42, second);
        var halfThick: f32 = mix(0.145, 0.115, second);
        var center: vec3f = pivot + axis * lengthRod;
        // Bound both shafts and the full thickness of the cylinder on
        // the pivot plane. Account for parallax through the front cap.
        var reachZ: f32 = eye.z+outT*ray.z;
        if (pivot.z-halfThick>max(eye.z,reachZ) || pivot.z+halfThick<min(eye.z,reachZ)) { continue; }
        var signZ: f32 = 2.0*step(0.0,ray.z)-1.0;
        var rayZ: f32 = signZ*max(0.000001,abs(ray.z));
        var projected: vec2f = eye.xy+(pivot.z-eye.z)*ray.xy/rayZ-pivot.xy;
        var across: f32 = abs(dot(projected,side.xy));
        var along: f32 = dot(projected,axis.xy);
        var pad: f32 = radius+0.001+halfThick*length(ray.xy)/abs(rayZ);
        if (across>pad || along< -pad || along>lengthRod+pad) { continue; }

        var qo: vec2f = eye.xy - center.xy;
        var rd2: vec2f = ray.xy;
        var a2: f32 = dot(rd2, rd2);
        // Front cap first. A central ray parallel to the cylinder axis
        // still sees the face even though its radial quadratic is singular.
        var tFront: f32 = max(0.0,(center.z-signZ*halfThick-eye.z)/rayZ);
        var tExit: f32 = (center.z+signZ*halfThick-eye.z)/rayZ;
        var offset: vec2f = qo+tFront*rd2;
        var residual: f32 = dot(offset,offset)-radius*radius;
        var tEnter: f32 = tFront;
        var inward: f32 = -dot(offset,rd2);
        var disc: f32 = inward*inward-a2*residual;
        if (residual<=0.0 || (inward>0.0 && disc>0.0)) {
            if (residual>0.0) { tEnter += residual/(inward+sqrt(disc)); }
            if (tExit > tEnter && tEnter > 0.0001 && tEnter < outT) {
                var hitP: vec3f = eye + tEnter * ray;
                var locXY: vec2f = hitP.xy - center.xy;
                var locR: f32 = length(locXY);
                var locZ: f32 = hitP.z - center.z;
                // Smooth chamfer bevel normal blending rim edge into flat lathe-turned face.
                var faceN: vec3f = vec3f(0.0, 0.0, -signZ);
                var rimN: vec3f = vec3f(locXY / max(1e-4, locR), 0.0);
                var edgeBlend: f32 = smoothstep(radius * 0.78, radius * 0.99, locR);
                var zRim: f32 = step(abs(locZ), halfThick - 0.008);
                var n: vec3f = normalize(mix(faceN, rimN, max(zRim, edgeBlend * 0.72)));
                // Turned concentric brass grooves + center brass medallion boss.
                var groove: f32 = sin(locR * 46.0) * 0.06 * (1.0 - zRim);
                var boss: f32 = 1.0-smoothstep(radius * 0.08, radius * 0.18, locR);
                n = normalize(n + vec3f(locXY / max(0.04, locR) * (groove + boss * 0.25 + 0.46 * locR / radius), 0.0));
                var bobCol: vec3f = weightLight(hitP, n, axis, ray, brass, 0.0);
                // Slightly burnish recessed concentric ring and outer rim contrast.
                var unit: f32 = locR/radius;
                var ring: f32 = 1.0-smoothstep(0.011,0.043,min(abs(unit-0.69),abs(unit-0.829)));
                var rose: f32 = atan2(dot(locXY,axis.xy),dot(locXY,side.xy)+0.000001);
                var engraving: f32 = smoothstep(0.79,0.99,cos(24.0*rose))*(1.0-smoothstep(0.031,0.071,abs(unit-0.76)));
                var ringShade: f32 = (0.97-0.54*ring)*(1.0-0.47*engraving);
                bobCol += vec3f(0.391,0.237,0.061)*(0.091+0.731*boss+0.19*(1.0-smoothstep(0.011,0.033,abs(unit-0.91))))*(0.57+0.61*brass);
                outCol = bobCol * ringShade * (0.58 + 0.48 * sunbeams + 0.22 * dialGlow);
                outN = n;
                outT = tEnter;
                hitAny = true;
            }
        }

        // The two shafts cross the same fixed pivot and end inside the disc.
        for (var rIdx: i32 = 0; rIdx < 2; rIdx++) {
            var offSign: f32 = mix(-1.0, 1.0, f32(rIdx));
            var railSep: f32 = mix(0.068, 0.046, second);
            var railPivot: vec3f = pivot + side * (offSign * railSep);
            var fromPivot: vec3f = eye - railPivot;
            var v: vec3f = ray - axis * dot(ray, axis);
            var u: vec3f = fromPivot - axis * dot(fromPivot, axis);
            var inv: f32 = 1.0 / max(1e-5, dot(v, v));
            var tRod: f32 = -dot(v, u) * inv;
            var perpendicular: vec3f = u + tRod * v;
            var height: f32 = dot(fromPivot + tRod * ray, axis);
            var hFrac: f32 = sat(height / lengthRod);
            var collar: f32 = smoothstep(0.84, 0.90, hFrac) + 0.55 * exp(-sq((hFrac - 0.48) * 28.0));
            var thick: f32 = mix(0.053, 0.041, second) * (1.0 + 0.86 * collar);
            var d2: f32 = thick * thick - dot(perpendicular, perpendicular);
            if (d2 > 0.0 && height > 0.0 && height < lengthRod - radius * 0.78) {
                var s: f32 = tRod - sqrt(d2 * inv);
                if (s > 0.0001 && s < outT) {
                    var n: vec3f = normalize(u + s * v);
                    outCol = weightLight(eye + s * ray, n, axis, ray, brass, 1.0);
                    outN = n;
                    outT = s;
                    hitAny = true;
                }
            }
        }
    }
    return HitRes(hitAny, outT, outN, outCol);
}

fn shadeCathedral(p: vec3f, n: vec3f, ray: vec3f, matId: f32, zScroll: f32, sunbeams: f32, dialGlow: f32) -> vec3f {
    var z: f32 = p.z+zScroll;
    var a: f32 = abs(p.x);
    var b: f32 = wrapMod(z,6.0);
    var y: f32 = p.y;
    var L: vec3f = normalize(vec3f(1.0,0.58,0.37));
    var g: f32 = 0.50+sunbeams;
    if (matId>2.5) {
        return shadeLancetGlass(p,z,y,g);
    }
    var toClock: vec3f = vec3f(0.0,4.85,19.4)-p;
    var d: vec3f = normalize(toClock+vec3f(1e-5));
    var closeness: f32 = 1.0/(1.0+0.21*dot(toClock,toClock));
    var lamp: f32 = (0.08+0.62*closeness)*dialGlow;
    var back: vec3f = vec3f(0.86,0.56,0.29)*lamp;
    var spot: f32 = sidelight(p,zScroll);
    var rim: f32 = pow(1.0-sat(dot(-ray,n)),3.0);
    var chip: f32 = noise2Z(vec2f(y*33.0+p.x*20.0,z*31.0),372.0);
    var r: vec3f = reflect(ray,n);
    var glint: f32 = pow(sat(dot(r,L)),17.0);
    if (matId>1.5) {
        var patina: f32 = noise2Z(vec2f(y*2.8,z*2.5),30.0);
        var iron: vec3f = mix(vec3f(0.016,0.018,0.022),vec3f(0.065,0.039,0.021),patina);
        var forge: vec3f = iron*(vec3f(0.18)+back+vec3f(sat(dot(n,L))*(0.21+0.45*spot)));
        var sheen: vec3f = vec3f(0.43,0.31,0.18)*(0.05+0.95*spot)*(rim*0.46+glint*1.48)*g;
        var deck: f32 = 1.0-smoothstep(0.06,0.17,y);
        var louvre: f32 = 0.5+0.5*cos(20.0*TAU*z)*(1.0-smoothstep(4.1,11.3,p.z));
        var rib: f32 = smoothstep(0.026,0.034,abs(y-0.94));
        var polished: f32 = mix(0.6+0.4*chip,0.32+0.56*louvre,deck);
        var topRim: f32 = 0.17*sat(n.y)*(1.0-rib);
        var worn: vec3f = vec3f(0.18,0.15,0.13)*(topRim+0.018*deck+0.027*rim);
        return worn+(forge+sheen+back*(0.95*pow(sat(dot(d,r)),12.0)+0.35*rim))*(0.54+0.62*polished);
    }
    var walkway: bool = p.y<=0.035;
    if (walkway) {
        return shadeStoneWalkway(p,n,d,r,L,back,z,chip,spot,g,dialGlow);
    }
    var archR: f32 = length(vec2f(abs(b-3.0)+0.63,max(y-4.46,0.0)));
    var course: f32 = y*3.0+smoothstep(5.5,7.5,y)*a*1.80;
    var brick: f32 = 1.5*z+floor(course)*0.50+p.x*0.76;
    var stone: f32 = hash21(vec2i(round((vec2f(floor(course),wrapMod(floor(brick),18.0)))*100.0)));
    var stoneUV: vec2f = vec2f(brick,course);
    if (abs(a-4.65)<0.59 && y>4.43 && abs(archR-3.07)<0.204) {
        var angle: f32 = atan2(y-4.46,abs(b-3.0)+0.63);
        stoneUV = vec2f(angle*16.0,(archR-2.93)*4.34);
    }
    var joint: vec2f = abs(fract(stoneUV)-vec2f(0.50));
    var mortar: f32 = smoothstep(0.413,0.498,max(joint.x,joint.y));
    var chalk: f32 = noise2Z(vec2f(a*5.72+y*9.73,z*8.0),96.0);
    var water: f32 = noise2Z(vec2f(a*6.0+0.67*y,z*5.0),60.0);
    var porous: vec3f = normalize(n+vec3f(chip-0.46,stone-0.5,water-0.5)*(0.23+0.36*mortar));
    var limestone: vec3f = mix(vec3f(0.115,0.102,0.089),vec3f(0.346,0.292,0.221),0.43*stone+0.38*chalk+0.19*water);
    var occ: f32 = 0.30+0.70*sat(mapCathedral(p+0.42*n,zScroll).x*2.34);
    var clear: f32 = 0.45+0.55*sat(mapCathedral(p+0.89*n,zScroll).x*1.13);
    var sky: vec3f = vec3f(0.125,0.145,0.172)*(0.67+0.31*porous.y);
    var rose: vec3f = back*(0.22+0.78*sat(dot(porous,d)))*(1.0+2.2*smoothstep(3.5,8.0,y));
    var sun: vec3f = vec3f(1.9,1.41,0.78)*g*spot*(0.07+0.93*sat(dot(porous,L)));
    var weather: f32 = (0.76+chip*0.47)*(0.56+0.26*water+0.39*chalk)*(1.0-0.52*mortar);
    var side: f32 = abs(b-3.0);
    var bounce: f32 = (0.27+0.73*smoothstep(0.24,1.90,side))*smoothstep(3.0,5.0,a)*smoothstep(2.40,5.1,y);
    var peak: f32 = 1.0-smoothstep(0.0,0.95,abs(a-4.34));
    var opening: f32 = 1.0-smoothstep(0.0,0.55,abs(archR-2.92));
    var lift: vec3f = vec3f(0.38,0.34,0.28)*bounce*(0.38+0.48*peak+0.31*opening);
    var pier: f32 = length(vec2f(a-4.65,abs(b-3.0)-3.0));
    var windowKey: f32 = (0.45+0.55*sat(dot(n,normalize(vec3f(-0.67,0.14,0.48)))))*exp(-2.45*abs(pier-0.47));
    var fluting: f32 = cos(pier*41.0);
    var crossLight: vec3f = vec3f(0.65,0.535,0.390)*windowKey*(0.73+0.21*fluting+0.30*n.z);
    var low: f32 = exp(-sq((y-1.86)*1.65)-sq((pier-0.49)*3.93));
    var lantern: vec3f = vec3f(2.34,1.46,0.58)*low*(0.21+0.77*sat(-n.x*sign(p.x)));
    var footing: f32 = max(low,smoothstep(1.2,4.8,y));
    return limestone*weather*((occ*clear*(sky+rose+lift)+sun+crossLight)*(0.81+0.24*footing)+lantern);
}

// March the light path through the same windows and lancets as the nave.
// Stratify motes in world-space slices and clip them to the visible surface.
fn applyAtmosphere(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, zScroll: f32, t: f32, sunbeams: f32, dialGlow: f32, dust: f32) -> vec3f {
    var fog: f32 = 1.0-exp(-0.0058*depth);
    var scatter: vec3f = mix(vec3f(0.027,0.028,0.031),vec3f(0.156,0.113,0.068),dialGlow*0.73);
    var c: vec3f = mix(col,scatter,fog);
    var stepD: f32 = depth/10.0;
    var extinction: f32 = exp(-0.059*stepD);
    var trans: f32 = 1.0;
    var shaft: f32 = 0.0;
    for (var i: i32 = 0; i<10; i++) {
        var s: f32 = (f32(i)+0.50)*stepD;
        var p: vec3f = eye+s*ray;
        var light: f32 = sidelight(p,zScroll);
        shaft += trans*light;
        trans *= extinction;
    }
    var wisp: f32 = 0.82+0.18*noise2(vec2f(4.0*ray.x+0.25*cos(t),7.0*ray.y+0.22*sin(t)));
    c += vec3f(1.0,0.74,0.43)*shaft*stepD*(0.001+0.014*sunbeams)*wisp;
    // A high slit above the far clock station throws a thin fan through
    // the moving galleries. Integrate each ribbon up to the first hit.
    var beamT: f32 = 12.85/max(0.02,ray.z-0.16*ray.x);
    if (rigChanged()) {
        var projectedZ: f32 = ray.z-0.16*ray.x;
        var toSlit: f32 = 12.85-eye.z+0.16*eye.x;
        beamT = 80.0;
        if (toSlit*projectedZ>0.0 && abs(projectedZ)>0.00001) { beamT = toSlit/projectedZ; }
    }
    var bp: vec3f = eye+ray*beamT;
    var crossY: f32 = bp.y-0.67*bp.x-2.64;
    var height: f32 = 0.64+0.09*sin(t);
    var fan: f32 = exp(-sq(crossY*1.72))+0.56*exp(-sq((crossY-height)*4.3));
    fan += 0.30*exp(-sq((crossY+0.74)*6.6))+0.14*exp(-sq((crossY-1.06)*12.1));
    var gate: f32 = smoothstep(-2.94,1.53,bp.x)*(1.0-smoothstep(4.0,6.1,bp.x));
    var dustLight: f32 = wisp*gate*smoothstep(-1.13,1.13,depth-beamT);
    c += vec3f(0.131,0.106,0.074)*fan*dustLight*sunbeams;

    // The side and vault views cross the main dust planes edge-on.
    // Feather into world-locked grains lit by the same rose window.
    var longitudinal: f32 = smoothstep(0.012,0.14,abs(ray.z));
    var transverse: f32 = smoothstep(0.4,0.8,abs(ray.x));
    for (var layer: i32 = 0; layer<3; layer++) {
        if (layer>0 && longitudinal>=1.0) { break; }
        var sweep: f32 = ray.z;
        var eyeAxis: f32 = eye.z;
        var visibility: f32 = longitudinal;
        var travelAxis: f32 = zScroll;
        if (layer>0) { travelAxis = 0.0; }
        if (layer==1) { sweep = ray.x; eyeAxis = eye.x; visibility = (1.0-longitudinal)*transverse; }
        if (layer==2) { sweep = ray.y; eyeAxis = eye.y; visibility = (1.0-longitudinal)*(1.0-transverse); }
        if (visibility<=0.0) { continue; }
        for (var k: i32 = 0; k<10; k++) {
            var plane: f32 = floor((eyeAxis+travelAxis)/2.0)+sign(sweep)*f32(k);
            var seed: f32 = wrapMod(plane,6.0);
            var z: f32 = (plane+0.37+0.11*sin(t+seed))*2.0-travelAxis;
            var s: f32 = (z-eyeAxis)/(sign(sweep)*max(0.001,abs(sweep)));
            if (s>depth) { break; }
            if (s<0.38) { continue; }
            var p: vec3f = eye+s*ray;
            var patchPos: vec2f = p.xy;
            if (layer==1) { patchPos = vec2f((p.z+zScroll)*(56.0/(PERIOD_Z*4.7)),p.y); }
            if (layer==2) { patchPos = vec2f(p.x,(p.z+zScroll)*(56.0/(PERIOD_Z*4.7))); }
            var q: vec2f = patchPos*4.7+vec2f(0.25*sin(t+seed),0.32*cos(t-seed));
            var id: vec2f = floor(q)+vec2f(27.61*seed,47.37);
            if (layer==1) { id.x = wrapMod(floor(q.x),56.0)+27.61*seed; }
            if (layer==2) { id.y = wrapMod(floor(q.y),56.0)+47.37; }
            var h: f32 = hash21(vec2i(round((id)*100.0)));
            if (h<0.875) { continue; }
            var off: vec2f = fract(q)-vec2f(0.5)-0.54*(vec2f(hash21(vec2i(round((id+vec2f(10.1))*100.0))),hash21(vec2i(round((id+vec2f(5.63))*100.0))))-vec2f(0.5));
            if (max(abs(off.x),abs(off.y))>0.42) { continue; }
            var r: f32 = 0.013+0.004*s+0.008*abs(6.1-s);
            var mote: f32 = exp(-dot(off,off)/(r*r));
            var weight: f32 = (0.037+0.26*sidelight(p,zScroll))*smoothstep(0.43,2.8,s);
            weight *= smoothstep(0.0,0.14,depth-s)*(1.0-smoothstep(12.0,18.0,s));
            c += vec3f(1.10,0.89,0.51)*mote*weight*dust*visibility;
        }
    }
    var align: f32 = sat(dot(ray,normalize(vec3f(0.0,4.85,19.4)-eye)));
    return c+vec3f(0.107,0.081,0.056)*pow(align,41.0)*dialGlow*0.28*smoothstep(5.6,20.0,depth);
}

fn folded(p: vec2f) -> vec2f {
    return (vec2f(1.0)-abs(p.yx))*(step(vec2f(0.0),p)*2.0-vec2f(1.0));
}
fn recover(p: vec2f) -> vec3f {
    var z: f32 = 1.0-abs(p.x)-abs(p.y);
    var v: vec2f = p;
    if (z<0.0) { v = folded(p); }
    return normalize(vec3f(v,z));
}
// At depth breaks use the closest sample in the image plane.
// Within a course reconstruct depth continuously to keep the
// diamond panes and stone joints fixed in world space.
fn masonry(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(naveTex,0));
    var q: vec2f = clamp(uv*vec2f(size)-vec2f(0.5),vec2f(0.0),max(vec2f(0.0),vec2f(size)-vec2f(1.001)));
    var ij: vec2i = vec2i(floor(q));
    var next: vec2i = min(ij+vec2i(1),size-vec2i(1));
    var center: vec4f = textureLoad(naveTex,vec2i(floor(q+vec2f(0.5))),0);
    var a: vec4f = textureLoad(naveTex,ij,0);
    var b: vec4f = textureLoad(naveTex,vec2i(next.x,ij.y),0);
    var c: vec4f = textureLoad(naveTex,vec2i(ij.x,next.y),0);
    var e: vec4f = textureLoad(naveTex,next,0);
    var f: vec2f = fract(q);
    var weights: vec4f = vec4f((1.0-f.x)*(1.0-f.y),f.x*(1.0-f.y),(1.0-f.x)*f.y,f.x*f.y);
    var diff: vec4f = abs(vec4f(a.x,b.x,c.x,e.x)-vec4f(center.x));
    var tag: vec4f = abs(vec4f(a.y,b.y,c.y,e.y)-vec4f(center.y));
    weights *= vec4f(1.0)-smoothstep(vec4f(0.089),vec4f(0.371),diff+tag);
    var d: f32 = dot(weights,vec4f(a.x,b.x,c.x,e.x))/max(0.0001,dot(weights,vec4f(1.0)));
    return vec4f(d,center.yzw);
}

@fragment
fn main(@location(0) film : vec2f) -> @location(0) vec4<f32> {
    let res = max(uniforms.data[0].xy, vec2<f32>(1.0));
    let time = uniforms.data[0].z;
    let travel = uniforms.data[0].w;
    let gearTurn = uniforms.data[1].x;
    let pendulum = uniforms.data[1].y;
    let sunbeams = uniforms.data[1].z;
    let dialGlow = uniforms.data[1].w;
    let brass = uniforms.data[2].x;
    let dust = uniforms.data[2].y;
    let altitude = uniforms.data[2].z;

    let uv = ((vec2f(film.x,1.0-film.y)-vec2f(0.5))*res) / min(res.y, res.x * 1.24);
    let t = fract(time) * TAU;
    let zScroll = fract(travel) * PERIOD_Z+1.30;

    let alt = sat(altitude) - 0.5;
    var eye = vec3<f32>(
        0.16 * sin(t),
        4.32 + 0.74 * alt + 0.06 * cos(t),
        0.0
    );
    let lookAt = vec3<f32>(
        -0.06 * sin(t),
        5.28 + 0.36 * alt,
        19.4
    );
    let fwd = normalize(lookAt - eye);
    let right = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), fwd));
    let up = cross(fwd, right);
    var ray = normalize(fwd * 1.02 + right * uv.x + up * uv.y);
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.50);
        ray = normalize(rigDirection(fwd*1.02+rigFov()*(right*uv.x+up*uv.y),right,up,fwd));
        if (!inAisle(eye)) {
            let entryT = hallEntry(eye,ray,zScroll);
            if (entryT<0.0) { return vec4f(0.009,0.005,0.002,1.0); }
            eye = eye+ray*entryT;
        }
    }

    var bestT: f32 = 40.0;
    if (ray.z>0.001) { bestT = (19.4-eye.z)/ray.z; }
    if (ray.z< -0.001) { bestT = (-16.6-eye.z)/ray.z; }
    var stoneHit: vec4f = masonry(vec2f(film.x,1.0-film.y));
    if (stoneHit.y>0.5) { bestT = stoneHit.x; }
    var finalCol = vec3<f32>(0.04, 0.035, 0.03);
    var hitSolid = false;

    let gHit = traceClockworkGears(eye, ray, bestT, zScroll, gearTurn, sunbeams, dialGlow, brass);
    if (gHit.hit) {
        bestT = gHit.t;
        finalCol = gHit.col;
        hitSolid = true;
    }
    let pHit = tracePendulums(eye, ray, bestT, pendulum, sunbeams, dialGlow, brass);
    if (pHit.hit) {
        bestT = pHit.t;
        finalCol = pHit.col;
        hitSolid = true;
    }

    if (!hitSolid && stoneHit.y>0.5) {
        var p: vec3f = eye+bestT*ray;
        finalCol = shadeCathedral(p,recover(stoneHit.zw),ray,stoneHit.y,zScroll,sunbeams,dialGlow);
        hitSolid = true;
    }
    if (!hitSolid && ray.z > 0.001) {
        finalCol = shadeClockRoseWall(eye + ray * bestT, fract(gearTurn), sunbeams, dialGlow);
    } else if (!hitSolid && ray.z< -0.001) {
        // The west clock is seen from the back through cooler hammered glass.
        var west: vec3f = eye + ray*bestT;
        west.x = -west.x;
        finalCol = vec3f(0.48,0.61,0.75)*shadeClockRoseWall(west,fract(1.0-gearTurn),0.64*sunbeams,0.79*dialGlow);
    }

    finalCol = applyAtmosphere(eye, ray, finalCol, bestT, zScroll, t, sunbeams, dialGlow, dust);
    return vec4<f32>(max(finalCol, vec3<f32>(0.0)), 1.0);
}
