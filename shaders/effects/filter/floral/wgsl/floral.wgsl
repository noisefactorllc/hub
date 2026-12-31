struct Uniforms {
    fullResolution: vec2f,
    tileOffset: vec2f,
    time: f32,
    scale: f32,
    seed: i32,
    threshold: f32,
    warp: f32,
    flowers: f32,
    petalSpread: f32,
    leafWidth: f32,
    thickness: f32,
    motion: f32,
    speed: i32,
    sourceColor: f32,
    flowerColor: vec3f,
    leafColor: vec3f,
    stemColor: vec3f,
    bgColor: vec3f,
    alpha: f32,
}
@group(0) @binding(1) var inputTex: texture_2d<f32>;
@group(0) @binding(2) var<uniform> params: Uniforms;

#include "shared/hash.wgsl"

// Lingdong Huang's non-overlapping floral patterns (MIT Media Lab).
// Use the dual triangles of a weighted Voronoi diagram. Each triangle
// owns a junction and each cell holds a flower, bud or leaf.
const H: f32 = 0.8660254;
const TAU: f32 = 6.28318530718;

fn turnCS(p: vec2f, c: f32, s: f32) -> vec2f {
    return vec2f(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn turn(p: vec2f, a: f32) -> vec2f {
    return turnCS(p, cos(a), sin(a));
}

fn ink(d: f32, aa: f32) -> f32 {
    // Resolve each ink's coverage to a byte before combining the plates.
    let coverage: f32 = 1.0 - smoothstep(-aa, aa, d);
    return floor(coverage * 255.0 + 0.5) / 255.0;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h: f32 = max(k - abs(a - b), 0.0);
    return min(a, b) - 0.25 * h * h / max(k, 0.0001);
}

fn site(id: vec2i) -> u32 {
    return nm_cell_hash2(id, u32(params.seed));
}

fn bendField(p: vec2f) -> vec2f {
    if (params.warp <= 0.0001) { return vec2f(0.0); }
    return params.warp * (0.118 * sin(1.45 * p.yx + 0.78 * p)
                        + 0.036 * sin(2.45 * p - 1.21 * p.yx + vec2f(1.8, 0.6)));
}

fn sitePixel(id: vec2i, unit: f32, halfRes: vec2f, texScale: vec2f, maxPx: vec2i) -> vec2i {
    let center: vec2f = vec2f(f32(id.x) + 0.5 * f32(id.y), H * f32(id.y));
    let coord: vec2f = (center - bendField(center)) / unit + halfRes;
    let scaled: vec2f = (coord - params.tileOffset) * texScale + vec2f(0.37, 0.37);
    return clamp(vec2i(floor(scaled)), vec2i(0), maxPx);
}

fn siteLight(id: vec2i, unit: f32, halfRes: vec2f, texScale: vec2f, maxPx: vec2i) -> f32 {
    let src: vec4f = textureLoad(inputTex, sitePixel(id, unit, halfRes, texScale, maxPx), 0);
    if (src.a <= 0.0001) { return 0.0; }
    return clamp(dot(src.rgb, vec3f(0.2126, 0.7152, 0.0722)) / src.a, 0.0, 1.0);
}

fn siteRgb(id: vec2i, unit: f32, halfRes: vec2f, texScale: vec2f, maxPx: vec2i) -> vec3f {
    let src: vec4f = textureLoad(inputTex, sitePixel(id, unit, halfRes, texScale, maxPx), 0);
    if (src.a <= 0.0001) { return vec3f(0.0); }
    return clamp(src.rgb / src.a, vec3f(0.0), vec3f(1.0));
}

// Four-class probability simplex (dormant, domain 1, domain 2, domain 3).
// Sites wake into domain 1 across staggered brightness contours (forming broad
// sweeping loops at mid-gray), then subdivide into three balanced domains at
// higher brightness (rewiring junctions and multiplying enclosed loops).
// L1 distance on the simplex obeys the triangle inequality, so no triangle
// can ever activate a single orphaned dead-end edge.
fn region(key: u32, light: f32) -> vec4f {
    let base: f32 = mix(-0.46, 0.96, params.threshold);
    let h1: f32 = nm_hash_to_unorm(nm_hash_u32(key));
    let h2: f32 = nm_hash_to_unorm(nm_hash_u32(key ^ 417u));
    let first: f32 = base + 0.04 + 0.56 * h1;
    let second: f32 = base + 0.42 + 0.42 * h2;
    let lo: f32 = smoothstep(first - 0.032, first + 0.032, light);
    let hi: f32 = smoothstep(second - 0.032, second + 0.032, light);

    var p: vec4f = vec4f(1.0 - lo, 0.0, 0.0, 0.0);
    let m: u32 = key % 3u;
    if (m == 0u) {
        p.y = lo;
    } else if (m == 1u) {
        p.y = lo * (1.0 - hi);
        p.z = lo * hi;
    } else {
        p.y = lo * (1.0 - hi);
        p.w = lo * hi;
    }
    return p;
}

fn linkStrength(ra: vec4f, rb: vec4f) -> f32 {
    let diff: f32 = 0.5 * dot(abs(ra - rb), vec4f(1.0));
    return smoothstep(0.0, 0.50, diff);
}

// Light expands the cell and shifts the knots shared by its neighbors.
fn weight(key: u32, light: f32) -> f32 {
    var room: f32 = 0.12 * (f32(key & 255u) / 255.0 - 0.5);
    if (nm_hash_to_unorm(key) < params.flowers) { room = 0.176; }
    return mix(-0.06, room, light);
}

// Project onto a quadratic spline, refining the chord parameter locally.
fn vine(p: vec2f, a: vec2f, b: vec2f, c: vec2f) -> f32 {
    let chord: vec2f = c - a;
    let ab: vec2f = b - a;
    let bend: vec2f = chord - 2.0 * ab;
    var t: f32 = clamp(dot(p - a, chord) / max(dot(chord, chord), 0.0001), 0.0, 1.0);
    let v: vec2f = ab + t * bend;
    let r: vec2f = a - p + t * (ab + v);
    t = clamp(t - 0.5 * dot(r, v) / max(dot(v, v), 0.0001), 0.0, 1.0);
    return length(a - p + t * (2.0 * ab + t * bend));
}

// Fade a weak branch at printable width instead of thinning it to a hairline.
fn branchDistance(d: f32, strength: f32, width: f32, stroke: f32, aa: f32) -> f32 {
    let coverage: f32 = smoothstep(0.08, 0.60, strength);
    let radius: f32 = width * stroke * (0.7 + 0.3 * coverage);
    return stroke + max(d - radius, aa * (1.0 - 2.0 * coverage));
}

fn attach(path: f32, d: f32, coverage: f32, stroke: f32, aa: f32) -> f32 {
    let joined: f32 = smin(path, d, stroke * 0.5 * coverage);
    return min(path, max(joined, stroke + aa * (1.0 - 2.0 * coverage)));
}

fn arm(p: vec2f, knot: vec2f, j: vec2f, fork: vec2f, strength: f32, stroke: f32, aa: f32) -> f32 {
    if (strength <= 0.08) { return 2.0; }
    return branchDistance(vine(p, knot, 0.5 * (knot + j), fork), strength, 1.0, stroke, aa);
}

fn junction(p: vec2f, a: u32, b: u32, c: u32, u: f32, v: f32, w: f32, weights: vec3f, stroke: f32, aa: f32) -> f32 {
    if (u <= 0.08 && v <= 0.08 && w <= 0.08) { return 2.0; }

    let x: f32 = 0.5 + 0.5 * (weights.x - weights.y);
    let y: f32 = 0.5 + 0.5 * (weights.x - weights.z);
    let j: vec2f = vec2f(x, (y - 0.5 * x) / H);
    let ab: vec2f = vec2f(x, 0.0);
    let ac: vec2f = vec2f(0.5, H) * y;
    let bc: vec2f = vec2f(1.0, 0.0) + vec2f(-0.5, H) * (0.5 + y - x);

    var uv: f32 = u * v;
    var uw: f32 = u * w;
    var vw: f32 = v * w;
    if (b > a && b > c) {
        uv *= 1.0 - w;
        vw *= 1.0 - u;
    } else if (c > a && c > b) {
        uv *= 1.0 - w;
        uw *= 1.0 - v;
    } else {
        uw *= 1.0 - v;
        vw *= 1.0 - u;
    }
    let curve: f32 = 0.25 / max(uv + uw + vw, 0.08);
    let fork: vec2f = j + curve * ((uv + uw) * (ab - j) + (uv + vw) * (ac - j) + (uw + vw) * (bc - j));

    let da: f32 = arm(p, ab, j, fork, u, stroke, aa);
    let db: f32 = arm(p, ac, j, fork, v, stroke, aa);
    let dc: f32 = arm(p, bc, j, fork, w, stroke, aa);
    let coverage: f32 = smoothstep(0.08, 0.60, max(u, max(v, w)));
    let fillet: f32 = stroke * 0.42 * coverage;
    return max(smin(smin(da, db, fillet), dc, fillet), stroke + aa * (1.0 - 2.0 * coverage));
}

// An asymmetric, pointed blade with a tapered midrib that stops before the tip.
fn blade(p: vec2f, reach: f32, widthScale: f32, curl: f32, aa: f32) -> f32 {
    if (abs(p.y) > reach + aa || abs(p.x) > widthScale + abs(curl) + aa) { return 0.0; }
    let t: f32 = clamp(0.5 + p.y / (2.0 * reach), 0.0, 1.0);
    let arch: f32 = 4.0 * t * (1.0 - t);
    let x: f32 = p.x - curl * arch;
    let width: f32 = widthScale * (0.76 - 0.50 * t) * arch;
    let edge: f32 = max(abs(x) - width, abs(p.y) - reach);
    let veinTaper: f32 = smoothstep(0.06, 0.16, t) * (1.0 - smoothstep(0.58, 0.78, t));
    let vein: f32 = max(abs(x + 0.036 * arch - 0.03 * t) - 0.017 * veinTaper, max(0.06 - t, t - 0.78));
    return ink(max(edge, -vein), aa);
}

// Petal in already-rotated coordinates (no trig inside).
fn petalLocal(q: vec2f, tilt: f32, span: f32, width: f32, notch: f32) -> f32 {
    if (q.y < -0.05 || q.y > span + 0.05 || abs(q.x) > width * 1.45 + 0.05) { return 1.0; }
    let t: f32 = clamp(q.y / span, 0.0, 1.0);
    let x: f32 = q.x - 0.072 * tilt * t * (1.0 - t);
    let rim: f32 = width * sqrt(max(0.0, 4.0 * t * (1.0 - t))) * (0.44 + 0.90 * t);
    var tip: f32 = q.y - span;
    if (notch > 0.0) {
        let env: f32 = clamp(1.0 - abs(x) / max(width * 1.1, 0.05), 0.0, 1.0);
        tip += notch * env * (0.5 + 0.5 * cos(x * 32.0));
    }
    return max(abs(x) - rim, max(tip, -q.y));
}

fn layer(base: f32, d: f32, aa: f32) -> f32 {
    if (d > 0.03 + aa) { return base; }
    return mix(base, 0.0, ink(d - 0.025, aa)) + ink(d, aa);
}

fn blossom(p: vec2f, spread: f32, variation: f32, aa: f32) -> f32 {
    if (p.y < -0.08 - aa) { return 0.0; }

    var mask: f32 = 0.0;
    let stepA: f32 = 0.34 * spread;
    let baseA: f32 = variation * 0.055;
    let c1: f32 = cos(stepA);
    let s1: f32 = sin(stepA);
    var q: vec2f = turn(p, baseA - 2.0 * stepA);
    let sv: f32 = 13.0 * variation;

    for (var i: i32 = -2; i <= 2; i++) {
        let k: f32 = f32(i);
        let tilt: f32 = k * stepA + baseA;
        let span: f32 = 0.855 - 0.092 * abs(k) + 0.032 * sin(sv + 4.0 * k);
        mask = layer(mask, petalLocal(q, tilt, span, 0.141, 0.044), aa);
        q = turnCS(q, c1, s1);
    }

    let sdA: f32 = 0.28 * spread;
    let cd: f32 = cos(sdA);
    let sd: f32 = sin(sdA);
    var qs: vec2f = turnCS(p, cd, -sd);
    for (var i: i32 = -1; i <= 1; i++) {
        let yDot: f32 = 0.629 - 0.069 * abs(f32(i));
        mask = layer(mask, length(qs - vec2f(0.0, yDot)) - 0.037, aa);
        qs = turnCS(qs, cd, sd);
    }

    // 3 inner foreground petals in one compact loop to keep register count low.
    for (var i: i32 = 0; i < 3; i++) {
        let a: f32 = select(select(0.13 * variation, -0.43 * spread, i == 1), 0.50 * spread, i == 0);
        let sp: f32 = select(select(0.505 + 0.075 * variation, 0.548, i == 1), 0.535, i == 0);
        let wd: f32 = select(select(0.144, 0.136, i == 1), 0.126, i == 0);
        mask = layer(mask, petalLocal(turn(p, a), a, sp, wd, 0.0), aa);
    }

    let calyx: f32 = length((p - vec2f(0.0, 0.03)) * vec2f(1.25, 1.55)) - 0.095;
    mask = max(mask, ink(calyx, aa));
    return mask;
}

fn garden(xy: vec2f, srcPixel: vec4f, texSize: vec2i) -> vec4f {
    let res: vec2f = select(vec2f(texSize), params.fullResolution, params.fullResolution.x > 0.0);
    let halfRes: vec2f = 0.5 * res;
    let texScale: vec2f = vec2f(texSize) / res;
    let maxPx: vec2i = texSize - vec2i(1);
    let unit: f32 = params.scale / min(res.x, res.y);
    let aa: f32 = 0.67 * unit;
    let clockAngle: f32 = TAU * f32(params.speed) * fract(params.time);
    let world: vec2f = (xy - halfRes) * unit;
    let p: vec2f = world + bendField(world);

    // Reflect the upper triangle of each rhombus onto the lower triangle.
    let grid: vec2f = vec2f(p.x - 0.5 * p.y / H, p.y / H);
    var baseId: vec2i = vec2i(floor(grid));
    var f: vec2f = fract(grid);
    var side: i32 = 1;
    if (f.x + f.y > 1.0) {
        baseId += vec2i(1);
        f = vec2f(1.0) - f;
        side = -1;
    }
    let local: vec2f = vec2f(f.x + 0.5 * f.y, H * f.y);
    let dx: vec2i = vec2i(side, 0);
    let dy: vec2i = vec2i(0, side);

    let idA: vec2i = baseId;
    let idB: vec2i = baseId + dx;
    let idC: vec2i = baseId + dy;
    let a: u32 = site(idA);
    let b: u32 = site(idB);
    let c: u32 = site(idC);
    let lA: f32 = siteLight(idA, unit, halfRes, texScale, maxPx);
    let lB: f32 = siteLight(idB, unit, halfRes, texScale, maxPx);
    let lC: f32 = siteLight(idC, unit, halfRes, texScale, maxPx);
    let rA: vec4f = region(a, lA);
    let rB: vec4f = region(b, lB);
    let rC: vec4f = region(c, lC);
    let weights: vec3f = vec3f(weight(a, lA), weight(b, lB), weight(c, lC));

    let uAB: f32 = linkStrength(rA, rB);
    let vAC: f32 = linkStrength(rA, rC);
    let wBC: f32 = linkStrength(rB, rC);
    let stroke: f32 = params.thickness * 0.044;
    var path: f32 = junction(local, a, b, c, uAB, vAC, wBC, weights, stroke, aa);

    // Power-diagram cell ownership among the triangle's three sites.
    var id: vec2i = idA;
    var key: u32 = a;
    var tone: f32 = lA;
    var power: f32 = weights.x;
    var ownRegion: vec4f = rA;
    var q: vec2f = local;
    var nb1Id: vec2i = idB;
    var nb2Id: vec2i = idC;
    var nb1Weight: f32 = weights.y;
    var nb2Weight: f32 = weights.z;
    var nb1Edge: f32 = uAB;
    var nb2Edge: f32 = vAC;
    var nb1Dir: vec2f = vec2f(1.0, 0.0);
    var nb2Dir: vec2f = vec2f(0.5, H);

    let db: f32 = 1.0 - 2.0 * local.x - weights.y;
    let dc: f32 = 1.0 - local.x - 2.0 * H * local.y - weights.z;
    if (db < -weights.x && db <= dc) {
        id = idB; key = b; tone = lB; power = weights.y; ownRegion = rB;
        q = local - vec2f(1.0, 0.0);
        nb1Id = idA; nb1Weight = weights.x; nb1Edge = uAB; nb1Dir = vec2f(-1.0, 0.0);
        nb2Id = idC; nb2Weight = weights.z; nb2Edge = wBC; nb2Dir = vec2f(-0.5, H);
    } else if (dc < -weights.x) {
        id = idC; key = c; tone = lC; power = weights.z; ownRegion = rC;
        q = local - vec2f(0.5, H);
        nb1Id = idA; nb1Weight = weights.x; nb1Edge = vAC; nb1Dir = vec2f(-0.5, -H);
        nb2Id = idB; nb2Weight = weights.y; nb2Edge = wBC; nb2Dir = vec2f(0.5, -H);
    }
    q *= f32(side);
    nb1Dir *= f32(side);
    nb2Dir *= f32(side);

    let m1: f32 = select(0.022, stroke + 0.028, nb1Edge > 0.08);
    let m2: f32 = select(0.022, stroke + 0.028, nb2Edge > 0.08);
    let reach1: f32 = 0.5 + 0.5 * (power - nb1Weight);
    let reach2: f32 = 0.5 + 0.5 * (power - nb2Weight);
    let clearance: f32 = min(path - (stroke + 0.026), min(reach1 - dot(q, nb1Dir) - m1, reach2 - dot(q, nb2Dir) - m2));

    let awake: f32 = 1.0 - ownRegion.x;
    var mask: f32 = 0.0;
    var pigment: vec3f = params.leafColor;

    if (awake > 0.06) {
        let choice: f32 = nm_hash_to_unorm(key);
        let variation: f32 = f32((key >> 8u) & 255u) / 127.5 - 1.0;
        let wave: f32 = params.motion * sin(clockAngle + 0.68 * f32(id.x) + 0.45 * f32(id.y) + 2.0 * variation);
        let baseThresh: f32 = mix(-0.46, 0.96, params.threshold);
        let lifted: f32 = tone + max(-baseThresh, 0.0) * 1.4;
        let toneNorm: f32 = clamp((lifted - max(baseThresh, 0.0) * 0.55) / max(1.0 - max(baseThresh, 0.0) * 0.55, 0.15), 0.0, 1.0);
        let sprout: f32 = awake * (0.45 + 0.55 * smoothstep(0.04, 0.55, toneNorm));

        // Choose the same attachment in every triangle that meets this site.
        var walls: array<f32, 6>;
        var axis: vec2f = vec2f(0.0, 1.0);
        var best: f32 = -1.0;
        var bestId: vec2i = id;
        var bestKey: u32 = key;
        var safeRoom: f32 = 0.52;
        let keyFullWeight: f32 = weight(key, 1.0);
        var stepId: vec2i = vec2i(1, 0);
        for (var i: i32 = 0; i < 6; i++) {
            let nId: vec2i = id + stepId;
            let nextKey: u32 = site(nId);
            let maxNw: f32 = weight(nextKey, 1.0);
            let conservativeReach: f32 = 0.5 + 0.5 * (power - maxNw);
            walls[i] = conservativeReach - (stroke + 0.028);
            safeRoom = min(safeRoom, walls[i]);

            let score: f32 = 0.5 + 0.5 * (keyFullWeight - maxNw) + 0.26 * nm_hash_to_unorm(nm_hash_u32(nextKey));
            if (key % 3u != nextKey % 3u && score > best) {
                best = score;
                bestId = nId;
                bestKey = nextKey;
                axis = -vec2f(f32(stepId.x) + 0.5 * f32(stepId.y), H * f32(stepId.y));
            }
            stepId = vec2i(-stepId.y, stepId.x + stepId.y);
        }
        safeRoom = max(safeRoom, 0.0);

        if (safeRoom > 0.05) {
            if (best < 0.0) {
                if (choice < params.flowers) { pigment = params.flowerColor; }
                let fit: f32 = min(sprout, safeRoom / 0.34);
                if (dot(q, q) < (0.55 * fit + aa) * (0.55 * fit + aa)) {
                    let loose: vec2f = turn(q, 3.1 * variation + 0.15 * wave);
                    let fallen: f32 = petalLocal(loose / max(fit, 0.001) + vec2f(0.0, 0.24), 0.0, 0.50, 0.15, 0.03);
                    mask = ink(fallen * fit, aa);
                }
            } else {
                var root: f32;
                var connection: f32;
                if (all(bestId == nb1Id)) {
                    root = reach1;
                    connection = nb1Edge;
                } else if (all(bestId == nb2Id)) {
                    root = reach2;
                    connection = nb2Edge;
                } else {
                    let bLight: f32 = siteLight(bestId, unit, halfRes, texScale, maxPx);
                    root = 0.5 + 0.5 * (power - weight(bestKey, bLight));
                    connection = linkStrength(ownRegion, region(bestKey, bLight));
                }
                let shoot: f32 = sprout * smoothstep(0.08, 0.60, connection);
                if (shoot > 0.08) {
                    let uv: vec2f = vec2f(dot(q, vec2f(axis.y, -axis.x)), dot(q, axis));
                    let start: vec2f = vec2f(0.0, -root);
                    let strength: f32 = min(connection, sprout);
                    let joinCoverage: f32 = smoothstep(0.08, 0.60, strength);
                    if (choice >= params.flowers + 0.33 * (1.0 - params.flowers)) {
                        let lean: f32 = 0.32 * variation + 0.17 * wave;
                        let growth: f32 = smoothstep(0.02, 0.65, toneNorm);
                        let reach: f32 = min((0.365 + 0.025 * variation) * sprout, safeRoom * 0.93);
                        let curl: f32 = (0.085 * variation + 0.052 * wave) * min(sprout, safeRoom / 0.38);
                        let bladeWidth: f32 = min(params.leafWidth * (0.54 + 0.46 * growth) * reach, (0.98 * safeRoom - abs(curl)) / 0.56);
                        // Meet the blade just inside its base, below the cut of the vein.
                        let endPoint: vec2f = turn(vec2f(0.1719 * curl, -0.91 * reach), -lean);
                        let bend: vec2f = mix(start, endPoint, 0.5) + vec2f(0.07 * root * variation, 0.0);
                        let d: f32 = vine(uv, start, bend, endPoint);
                        path = attach(path, branchDistance(d, strength, 0.72, stroke, aa), joinCoverage, stroke, aa);
                        mask = blade(turn(uv, lean), reach, bladeWidth, curl, aa) * shoot;
                    } else if (choice < params.flowers) {
                        let opening: f32 = smoothstep(0.14 + 0.10 * variation, 0.78 + 0.10 * variation, toneNorm);
                        let base: vec2f = mix(start, vec2f(0.0, -safeRoom * 0.46), shoot);
                        let spread: f32 = params.petalSpread * (0.28 + 0.72 * opening) * (0.93 + 0.24 * variation + 0.15 * wave);
                        let lean: f32 = 0.16 * variation + 0.09 * wave;
                        // Fit the central petal and fan against each wall in the direction of growth.
                        let forwardDir: vec2f = turn(axis, -lean);
                        let centerDir: vec2f = turn(axis, -lean - 0.055 * variation);
                        let wing: f32 = max(0.13, 0.68 * spread + 0.055);
                        let wingCos: f32 = cos(wing);
                        let wingSin: f32 = sin(wing);
                        var size: f32 = shoot * (0.46 + 0.54 * opening);
                        var normal: vec2f = vec2f(1.0, 0.0);
                        for (var i: i32 = 0; i < 6; i++) {
                            let along: f32 = dot(normal, forwardDir);
                            let across: f32 = abs(dot(normal, vec2f(forwardDir.y, -forwardDir.x)));
                            let support: f32 = select(max(0.0, along * wingCos + across * wingSin), 1.0, along >= wingCos);
                            let extent: f32 = max(mix(0.195, 0.888, max(0.0, dot(normal, centerDir))), mix(0.22, 0.796, support));
                            size = min(size, (walls[i] - dot(normal, axis) * base.y) / extent);
                            normal = turnCS(normal, 0.5, H);
                        }
                        size = max(0.001, size);
                        let endPoint: vec2f = base + turn(vec2f(0.0, 0.045 * size), -lean);
                        let bend: vec2f = mix(start, base, 0.5) + vec2f(0.09 * root * variation * shoot, 0.0);
                        let d: f32 = vine(uv, start, bend, endPoint);
                        path = attach(path, branchDistance(d, strength, 1.0, stroke, aa), joinCoverage, stroke, aa);
                        let dv: vec2f = uv - base;
                        let bound: f32 = size * 0.94 + aa;
                        if (dot(dv, dv) < bound * bound && size > 0.001) {
                            mask = blossom(turn(dv, lean) / size, spread, variation, aa / size);
                        }
                        pigment = params.flowerColor;
                    } else {
                        let tipTarget: vec2f = vec2f(0.14 * safeRoom * variation + 0.06 * safeRoom * wave, 0.02 * safeRoom);
                        let tip: vec2f = mix(start, tipTarget, shoot);
                        let ctrl: vec2f = mix(start, tip, 0.5) + vec2f(0.05 * safeRoom * variation, 0.0);
                        let stalkD: f32 = branchDistance(vine(uv, start, ctrl, tip), strength, 1.0, stroke, aa);
                        path = attach(path, stalkD, joinCoverage, stroke, aa);

                        let budR: f32 = min(0.18, safeRoom * 0.52) * shoot;
                        let dv: vec2f = uv - tip;
                        let bound: f32 = budR * 1.35 + aa;
                        if (dot(dv, dv) < bound * bound) {
                            let bud: vec2f = turn(dv, 0.45 * variation + 0.18 * wave);
                            let shell: f32 = length(bud * vec2f(1.22, 0.92)) - budR;
                            let split: f32 = abs(abs(bud.x) - 0.56 * budR + 0.26 * min(bud.y, 0.0)) - 0.068 * budR;
                            mask = ink(max(shell, min(-split, 0.08 * budR - bud.y)), aa);
                        }
                    }
                }
            }
        }
    }

    mask *= ink(-clearance, aa);

    var finalPigment: vec3f = pigment;
    var finalStem: vec3f = params.stemColor;
    if (params.sourceColor > 0.0001) {
        let ownRgb: vec3f = siteRgb(id, unit, halfRes, texScale, maxPx);
        var pxStraight: vec3f = ownRgb;
        if (srcPixel.a > 0.0001) {
            pxStraight = clamp(srcPixel.rgb / srcPixel.a, vec3f(0.0), vec3f(1.0));
        }
        finalPigment = mix(pigment, ownRgb, params.sourceColor);
        finalStem = mix(params.stemColor, mix(ownRgb, pxStraight, 0.5) * 0.85 + 0.15 * params.stemColor, params.sourceColor);
    }

    let baseCol: vec3f = mix(params.bgColor, finalStem, ink(path - stroke, aa));
    let printColor: vec3f = mix(baseCol, finalPigment, clamp(mask, 0.0, 1.0));
    let outRgb: vec3f = mix(srcPixel.rgb, printColor * srcPixel.a, params.alpha);
    return vec4f(outRgb, srcPixel.a);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    let texSize: vec2i = vec2i(textureDimensions(inputTex));
    let px: vec2i = clamp(vec2i(position.xy), vec2i(0), texSize - vec2i(1));
    let src: vec4f = textureLoad(inputTex, px, 0);
    return garden(position.xy + params.tileOffset, src, texSize);
}
