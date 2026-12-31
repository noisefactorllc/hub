#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 fullResolution;
uniform vec2 tileOffset;
uniform float time;
uniform float scale;
uniform int seed;
uniform float threshold;
uniform float warp;
uniform float flowers;
uniform float petalSpread;
uniform float leafWidth;
uniform float thickness;
uniform float motion;
uniform int speed;
uniform float sourceColor;
uniform vec3 flowerColor;
uniform vec3 leafColor;
uniform vec3 stemColor;
uniform vec3 bgColor;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

#include "shared/hash.glsl"

// Lingdong Huang's non-overlapping floral patterns (MIT Media Lab).
// Use the dual triangles of a weighted Voronoi diagram. Each triangle
// owns a junction and each cell holds a flower, bud or leaf.
const float H = 0.8660254;
const float TAU = 6.28318530718;

vec2 turnCS(vec2 p, float c, float s) {
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec2 turn(vec2 p, float a) {
    return turnCS(p, cos(a), sin(a));
}

float ink(float d, float aa) {
    // Resolve each ink's coverage to a byte before combining the plates.
    float coverage = 1.0 - smoothstep(-aa, aa, d);
    return floor(coverage * 255.0 + 0.5) / 255.0;
}

float smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0);
    return min(a, b) - 0.25 * h * h / max(k, 0.0001);
}

uint site(ivec2 id) {
    return nm_cell_hash2(id, uint(seed));
}

vec2 bendField(vec2 p) {
    if (warp <= 0.0001) { return vec2(0.0); }
    return warp * (0.118 * sin(1.45 * p.yx + 0.78 * p)
                 + 0.036 * sin(2.45 * p - 1.21 * p.yx + vec2(1.8, 0.6)));
}

ivec2 sitePixel(ivec2 id, float unit, vec2 halfRes, vec2 texScale, ivec2 maxPx) {
    vec2 center = vec2(float(id.x) + 0.5 * float(id.y), H * float(id.y));
    vec2 coord = (center - bendField(center)) / unit + halfRes;
    vec2 scaled = (coord - tileOffset) * texScale + vec2(0.37, 0.37);
    return clamp(ivec2(floor(scaled)), ivec2(0), maxPx);
}

float siteLight(ivec2 id, float unit, vec2 halfRes, vec2 texScale, ivec2 maxPx) {
    vec4 src = texelFetch(inputTex, sitePixel(id, unit, halfRes, texScale, maxPx), 0);
    if (src.a <= 0.0001) { return 0.0; }
    return clamp(dot(src.rgb, vec3(0.2126, 0.7152, 0.0722)) / src.a, 0.0, 1.0);
}

vec3 siteRgb(ivec2 id, float unit, vec2 halfRes, vec2 texScale, ivec2 maxPx) {
    vec4 src = texelFetch(inputTex, sitePixel(id, unit, halfRes, texScale, maxPx), 0);
    if (src.a <= 0.0001) { return vec3(0.0); }
    return clamp(src.rgb / src.a, 0.0, 1.0);
}

// Four-class probability simplex (dormant, domain 1, domain 2, domain 3).
// Sites wake into domain 1 across staggered brightness contours (forming broad
// sweeping loops at mid-gray), then subdivide into three balanced domains at
// higher brightness (rewiring junctions and multiplying enclosed loops).
// L1 distance on the simplex obeys the triangle inequality, so no triangle
// can ever activate a single orphaned dead-end edge.
vec4 region(uint key, float light) {
    float base = mix(-0.46, 0.96, threshold);
    float h1 = nm_hash_to_unorm(nm_hash_u32(key));
    float h2 = nm_hash_to_unorm(nm_hash_u32(key ^ 417u));
    float first = base + 0.04 + 0.56 * h1;
    float second = base + 0.42 + 0.42 * h2;
    float lo = smoothstep(first - 0.032, first + 0.032, light);
    float hi = smoothstep(second - 0.032, second + 0.032, light);

    vec4 p = vec4(1.0 - lo, 0.0, 0.0, 0.0);
    uint m = key % 3u;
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

float linkStrength(vec4 ra, vec4 rb) {
    float diff = 0.5 * dot(abs(ra - rb), vec4(1.0));
    return smoothstep(0.0, 0.50, diff);
}

// Light expands the cell and shifts the knots shared by its neighbors.
float weight(uint key, float light) {
    float room = 0.12 * (float(key & 255u) / 255.0 - 0.5);
    if (nm_hash_to_unorm(key) < flowers) { room = 0.176; }
    return mix(-0.06, room, light);
}

// Project onto a quadratic spline, refining the chord parameter locally.
float vine(vec2 p, vec2 a, vec2 b, vec2 c) {
    vec2 chord = c - a;
    vec2 ab = b - a;
    vec2 bend = chord - 2.0 * ab;
    float t = clamp(dot(p - a, chord) / max(dot(chord, chord), 0.0001), 0.0, 1.0);
    vec2 v = ab + t * bend;
    vec2 r = a - p + t * (ab + v);
    t = clamp(t - 0.5 * dot(r, v) / max(dot(v, v), 0.0001), 0.0, 1.0);
    return length(a - p + t * (2.0 * ab + t * bend));
}

// Fade a weak branch at printable width instead of thinning it to a hairline.
float branchDistance(float d, float strength, float width, float stroke, float aa) {
    float coverage = smoothstep(0.08, 0.60, strength);
    float radius = width * stroke * (0.7 + 0.3 * coverage);
    return stroke + max(d - radius, aa * (1.0 - 2.0 * coverage));
}

float attach(float path, float d, float coverage, float stroke, float aa) {
    float joined = smin(path, d, stroke * 0.5 * coverage);
    return min(path, max(joined, stroke + aa * (1.0 - 2.0 * coverage)));
}

float arm(vec2 p, vec2 knot, vec2 j, vec2 fork, float strength, float stroke, float aa) {
    if (strength <= 0.08) { return 2.0; }
    return branchDistance(vine(p, knot, 0.5 * (knot + j), fork), strength, 1.0, stroke, aa);
}

float junction(vec2 p, uint a, uint b, uint c, float u, float v, float w, vec3 weights, float stroke, float aa) {
    if (u <= 0.08 && v <= 0.08 && w <= 0.08) { return 2.0; }

    float x = 0.5 + 0.5 * (weights.x - weights.y);
    float y = 0.5 + 0.5 * (weights.x - weights.z);
    vec2 j = vec2(x, (y - 0.5 * x) / H);
    vec2 ab = vec2(x, 0.0);
    vec2 ac = vec2(0.5, H) * y;
    vec2 bc = vec2(1.0, 0.0) + vec2(-0.5, H) * (0.5 + y - x);

    float uv = u * v;
    float uw = u * w;
    float vw = v * w;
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
    float curve = 0.25 / max(uv + uw + vw, 0.08);
    vec2 fork = j + curve * ((uv + uw) * (ab - j) + (uv + vw) * (ac - j) + (uw + vw) * (bc - j));

    float da = arm(p, ab, j, fork, u, stroke, aa);
    float db = arm(p, ac, j, fork, v, stroke, aa);
    float dc = arm(p, bc, j, fork, w, stroke, aa);
    float coverage = smoothstep(0.08, 0.60, max(u, max(v, w)));
    float fillet = stroke * 0.42 * coverage;
    return max(smin(smin(da, db, fillet), dc, fillet), stroke + aa * (1.0 - 2.0 * coverage));
}

// An asymmetric, pointed blade with a tapered midrib that stops before the tip.
float blade(vec2 p, float reach, float widthScale, float curl, float aa) {
    if (abs(p.y) > reach + aa || abs(p.x) > widthScale + abs(curl) + aa) { return 0.0; }
    float t = clamp(0.5 + p.y / (2.0 * reach), 0.0, 1.0);
    float arch = 4.0 * t * (1.0 - t);
    float x = p.x - curl * arch;
    float width = widthScale * (0.76 - 0.50 * t) * arch;
    float edge = max(abs(x) - width, abs(p.y) - reach);
    float veinTaper = smoothstep(0.06, 0.16, t) * (1.0 - smoothstep(0.58, 0.78, t));
    float vein = max(abs(x + 0.036 * arch - 0.03 * t) - 0.017 * veinTaper, max(0.06 - t, t - 0.78));
    return ink(max(edge, -vein), aa);
}

// Petal in already-rotated coordinates (no trig inside).
float petalLocal(vec2 q, float tilt, float span, float width, float notch) {
    if (q.y < -0.05 || q.y > span + 0.05 || abs(q.x) > width * 1.45 + 0.05) { return 1.0; }
    float t = clamp(q.y / span, 0.0, 1.0);
    float x = q.x - 0.072 * tilt * t * (1.0 - t);
    float rim = width * sqrt(max(0.0, 4.0 * t * (1.0 - t))) * (0.44 + 0.90 * t);
    float tip = q.y - span;
    if (notch > 0.0) {
        float env = clamp(1.0 - abs(x) / max(width * 1.1, 0.05), 0.0, 1.0);
        tip += notch * env * (0.5 + 0.5 * cos(x * 32.0));
    }
    return max(abs(x) - rim, max(tip, -q.y));
}

float layer(float base, float d, float aa) {
    if (d > 0.03 + aa) { return base; }
    return mix(base, 0.0, ink(d - 0.025, aa)) + ink(d, aa);
}

float blossom(vec2 p, float spread, float variation, float aa) {
    if (p.y < -0.08 - aa) { return 0.0; }

    float mask = 0.0;
    float stepA = 0.34 * spread;
    float baseA = variation * 0.055;
    float c1 = cos(stepA);
    float s1 = sin(stepA);
    vec2 q = turn(p, baseA - 2.0 * stepA);
    float sv = 13.0 * variation;

    for (int i = -2; i <= 2; i++) {
        float k = float(i);
        float tilt = k * stepA + baseA;
        float span = 0.855 - 0.092 * abs(k) + 0.032 * sin(sv + 4.0 * k);
        mask = layer(mask, petalLocal(q, tilt, span, 0.141, 0.044), aa);
        q = turnCS(q, c1, s1);
    }

    float sdA = 0.28 * spread;
    float cd = cos(sdA);
    float sd = sin(sdA);
    vec2 qs = turnCS(p, cd, -sd);
    for (int i = -1; i <= 1; i++) {
        float yDot = 0.629 - 0.069 * abs(float(i));
        mask = layer(mask, length(qs - vec2(0.0, yDot)) - 0.037, aa);
        qs = turnCS(qs, cd, sd);
    }

    // 3 inner foreground petals in one compact loop to keep register count low.
    for (int i = 0; i < 3; i++) {
        float a = i == 0 ? 0.50 * spread : (i == 1 ? -0.43 * spread : 0.13 * variation);
        float sp = i == 0 ? 0.535 : (i == 1 ? 0.548 : 0.505 + 0.075 * variation);
        float wd = i == 0 ? 0.126 : (i == 1 ? 0.136 : 0.144);
        mask = layer(mask, petalLocal(turn(p, a), a, sp, wd, 0.0), aa);
    }

    float calyx = length((p - vec2(0.0, 0.03)) * vec2(1.25, 1.55)) - 0.095;
    mask = max(mask, ink(calyx, aa));
    return mask;
}

vec4 garden(vec2 xy, vec4 srcPixel, ivec2 texSize) {
    vec2 res = fullResolution.x > 0.0 ? fullResolution : vec2(texSize);
    vec2 halfRes = 0.5 * res;
    vec2 texScale = vec2(texSize) / res;
    ivec2 maxPx = texSize - ivec2(1);
    float unit = scale / min(res.x, res.y);
    float aa = 0.67 * unit;
    float clockAngle = TAU * float(speed) * fract(time);
    vec2 world = (xy - halfRes) * unit;
    vec2 p = world + bendField(world);

    // Reflect the upper triangle of each rhombus onto the lower triangle.
    vec2 grid = vec2(p.x - 0.5 * p.y / H, p.y / H);
    ivec2 baseId = ivec2(floor(grid));
    vec2 f = fract(grid);
    int side = 1;
    if (f.x + f.y > 1.0) {
        baseId += ivec2(1);
        f = vec2(1.0) - f;
        side = -1;
    }
    vec2 local = vec2(f.x + 0.5 * f.y, H * f.y);
    ivec2 dx = ivec2(side, 0);
    ivec2 dy = ivec2(0, side);

    ivec2 idA = baseId;
    ivec2 idB = baseId + dx;
    ivec2 idC = baseId + dy;
    uint a = site(idA);
    uint b = site(idB);
    uint c = site(idC);
    float lA = siteLight(idA, unit, halfRes, texScale, maxPx);
    float lB = siteLight(idB, unit, halfRes, texScale, maxPx);
    float lC = siteLight(idC, unit, halfRes, texScale, maxPx);
    vec4 rA = region(a, lA);
    vec4 rB = region(b, lB);
    vec4 rC = region(c, lC);
    vec3 weights = vec3(weight(a, lA), weight(b, lB), weight(c, lC));

    float uAB = linkStrength(rA, rB);
    float vAC = linkStrength(rA, rC);
    float wBC = linkStrength(rB, rC);
    float stroke = thickness * 0.044;
    float path = junction(local, a, b, c, uAB, vAC, wBC, weights, stroke, aa);

    // Power-diagram cell ownership among the triangle's three sites.
    ivec2 id = idA;
    uint key = a;
    float tone = lA;
    float power = weights.x;
    vec4 ownRegion = rA;
    vec2 q = local;
    ivec2 nb1Id = idB;
    ivec2 nb2Id = idC;
    float nb1Weight = weights.y;
    float nb2Weight = weights.z;
    float nb1Edge = uAB;
    float nb2Edge = vAC;
    vec2 nb1Dir = vec2(1.0, 0.0);
    vec2 nb2Dir = vec2(0.5, H);

    float db = 1.0 - 2.0 * local.x - weights.y;
    float dc = 1.0 - local.x - 2.0 * H * local.y - weights.z;
    if (db < -weights.x && db <= dc) {
        id = idB; key = b; tone = lB; power = weights.y; ownRegion = rB;
        q = local - vec2(1.0, 0.0);
        nb1Id = idA; nb1Weight = weights.x; nb1Edge = uAB; nb1Dir = vec2(-1.0, 0.0);
        nb2Id = idC; nb2Weight = weights.z; nb2Edge = wBC; nb2Dir = vec2(-0.5, H);
    } else if (dc < -weights.x) {
        id = idC; key = c; tone = lC; power = weights.z; ownRegion = rC;
        q = local - vec2(0.5, H);
        nb1Id = idA; nb1Weight = weights.x; nb1Edge = vAC; nb1Dir = vec2(-0.5, -H);
        nb2Id = idB; nb2Weight = weights.y; nb2Edge = wBC; nb2Dir = vec2(0.5, -H);
    }
    q *= float(side);
    nb1Dir *= float(side);
    nb2Dir *= float(side);

    float m1 = nb1Edge > 0.08 ? (stroke + 0.028) : 0.022;
    float m2 = nb2Edge > 0.08 ? (stroke + 0.028) : 0.022;
    float reach1 = 0.5 + 0.5 * (power - nb1Weight);
    float reach2 = 0.5 + 0.5 * (power - nb2Weight);
    float clearance = min(path - (stroke + 0.026), min(reach1 - dot(q, nb1Dir) - m1, reach2 - dot(q, nb2Dir) - m2));

    float awake = 1.0 - ownRegion.x;
    float mask = 0.0;
    vec3 pigment = leafColor;

    if (awake > 0.06) {
        float choice = nm_hash_to_unorm(key);
        float variation = float((key >> 8u) & 255u) / 127.5 - 1.0;
        float wave = motion * sin(clockAngle + 0.68 * float(id.x) + 0.45 * float(id.y) + 2.0 * variation);
        float baseThresh = mix(-0.46, 0.96, threshold);
        float lifted = tone + max(-baseThresh, 0.0) * 1.4;
        float toneNorm = clamp((lifted - max(baseThresh, 0.0) * 0.55) / max(1.0 - max(baseThresh, 0.0) * 0.55, 0.15), 0.0, 1.0);
        float sprout = awake * (0.45 + 0.55 * smoothstep(0.04, 0.55, toneNorm));

        // Choose the same attachment in every triangle that meets this site.
        float walls[6];
        vec2 axis = vec2(0.0, 1.0);
        float best = -1.0;
        ivec2 bestId = id;
        uint bestKey = key;
        float safeRoom = 0.52;
        float keyFullWeight = weight(key, 1.0);
        ivec2 stepId = ivec2(1, 0);
        for (int i = 0; i < 6; i++) {
            ivec2 nId = id + stepId;
            uint nextKey = site(nId);
            float maxNw = weight(nextKey, 1.0);
            float conservativeReach = 0.5 + 0.5 * (power - maxNw);
            walls[i] = conservativeReach - (stroke + 0.028);
            safeRoom = min(safeRoom, walls[i]);

            float score = 0.5 + 0.5 * (keyFullWeight - maxNw) + 0.26 * nm_hash_to_unorm(nm_hash_u32(nextKey));
            if (key % 3u != nextKey % 3u && score > best) {
                best = score;
                bestId = nId;
                bestKey = nextKey;
                axis = -vec2(float(stepId.x) + 0.5 * float(stepId.y), H * float(stepId.y));
            }
            stepId = ivec2(-stepId.y, stepId.x + stepId.y);
        }
        safeRoom = max(safeRoom, 0.0);

        if (safeRoom > 0.05) {
            if (best < 0.0) {
                if (choice < flowers) { pigment = flowerColor; }
                float fit = min(sprout, safeRoom / 0.34);
                if (dot(q, q) < (0.55 * fit + aa) * (0.55 * fit + aa)) {
                    vec2 loose = turn(q, 3.1 * variation + 0.15 * wave);
                    float fallen = petalLocal(loose / max(fit, 0.001) + vec2(0.0, 0.24), 0.0, 0.50, 0.15, 0.03);
                    mask = ink(fallen * fit, aa);
                }
            } else {
                float root;
                float connection;
                if (bestId == nb1Id) {
                    root = reach1;
                    connection = nb1Edge;
                } else if (bestId == nb2Id) {
                    root = reach2;
                    connection = nb2Edge;
                } else {
                    float bLight = siteLight(bestId, unit, halfRes, texScale, maxPx);
                    root = 0.5 + 0.5 * (power - weight(bestKey, bLight));
                    connection = linkStrength(ownRegion, region(bestKey, bLight));
                }
                float shoot = sprout * smoothstep(0.08, 0.60, connection);
                if (shoot > 0.08) {
                    vec2 uv = vec2(dot(q, vec2(axis.y, -axis.x)), dot(q, axis));
                    vec2 start = vec2(0.0, -root);
                    float strength = min(connection, sprout);
                    float joinCoverage = smoothstep(0.08, 0.60, strength);
                    if (choice >= flowers + 0.33 * (1.0 - flowers)) {
                        float lean = 0.32 * variation + 0.17 * wave;
                        float growth = smoothstep(0.02, 0.65, toneNorm);
                        float reach = min((0.365 + 0.025 * variation) * sprout, safeRoom * 0.93);
                        float curl = (0.085 * variation + 0.052 * wave) * min(sprout, safeRoom / 0.38);
                        float bladeWidth = min(leafWidth * (0.54 + 0.46 * growth) * reach, (0.98 * safeRoom - abs(curl)) / 0.56);
                        // Meet the blade just inside its base, below the cut of the vein.
                        vec2 endPoint = turn(vec2(0.1719 * curl, -0.91 * reach), -lean);
                        vec2 bend = mix(start, endPoint, 0.5) + vec2(0.07 * root * variation, 0.0);
                        float d = vine(uv, start, bend, endPoint);
                        path = attach(path, branchDistance(d, strength, 0.72, stroke, aa), joinCoverage, stroke, aa);
                        mask = blade(turn(uv, lean), reach, bladeWidth, curl, aa) * shoot;
                    } else if (choice < flowers) {
                        float opening = smoothstep(0.14 + 0.10 * variation, 0.78 + 0.10 * variation, toneNorm);
                        vec2 base = mix(start, vec2(0.0, -safeRoom * 0.46), shoot);
                        float spread = petalSpread * (0.28 + 0.72 * opening) * (0.93 + 0.24 * variation + 0.15 * wave);
                        float lean = 0.16 * variation + 0.09 * wave;
                        // Fit the central petal and fan against each wall in the direction of growth.
                        vec2 forwardDir = turn(axis, -lean);
                        vec2 centerDir = turn(axis, -lean - 0.055 * variation);
                        float wing = max(0.13, 0.68 * spread + 0.055);
                        float wingCos = cos(wing);
                        float wingSin = sin(wing);
                        float size = shoot * (0.46 + 0.54 * opening);
                        vec2 normal = vec2(1.0, 0.0);
                        for (int i = 0; i < 6; i++) {
                            float along = dot(normal, forwardDir);
                            float across = abs(dot(normal, vec2(forwardDir.y, -forwardDir.x)));
                            float support = along >= wingCos ? 1.0 : max(0.0, along * wingCos + across * wingSin);
                            float extent = max(mix(0.195, 0.888, max(0.0, dot(normal, centerDir))), mix(0.22, 0.796, support));
                            size = min(size, (walls[i] - dot(normal, axis) * base.y) / extent);
                            normal = turnCS(normal, 0.5, H);
                        }
                        size = max(0.001, size);
                        vec2 endPoint = base + turn(vec2(0.0, 0.045 * size), -lean);
                        vec2 bend = mix(start, base, 0.5) + vec2(0.09 * root * variation * shoot, 0.0);
                        float d = vine(uv, start, bend, endPoint);
                        path = attach(path, branchDistance(d, strength, 1.0, stroke, aa), joinCoverage, stroke, aa);
                        vec2 dv = uv - base;
                        float bound = size * 0.94 + aa;
                        if (dot(dv, dv) < bound * bound && size > 0.001) {
                            mask = blossom(turn(dv, lean) / size, spread, variation, aa / size);
                        }
                        pigment = flowerColor;
                    } else {
                        vec2 tipTarget = vec2(0.14 * safeRoom * variation + 0.06 * safeRoom * wave, 0.02 * safeRoom);
                        vec2 tip = mix(start, tipTarget, shoot);
                        vec2 ctrl = mix(start, tip, 0.5) + vec2(0.05 * safeRoom * variation, 0.0);
                        float stalkD = branchDistance(vine(uv, start, ctrl, tip), strength, 1.0, stroke, aa);
                        path = attach(path, stalkD, joinCoverage, stroke, aa);

                        float budR = min(0.18, safeRoom * 0.52) * shoot;
                        vec2 dv = uv - tip;
                        float bound = budR * 1.35 + aa;
                        if (dot(dv, dv) < bound * bound) {
                            vec2 bud = turn(dv, 0.45 * variation + 0.18 * wave);
                            float shell = length(bud * vec2(1.22, 0.92)) - budR;
                            float split = abs(abs(bud.x) - 0.56 * budR + 0.26 * min(bud.y, 0.0)) - 0.068 * budR;
                            mask = ink(max(shell, min(-split, 0.08 * budR - bud.y)), aa);
                        }
                    }
                }
            }
        }
    }

    mask *= ink(-clearance, aa);

    vec3 finalPigment = pigment;
    vec3 finalStem = stemColor;
    if (sourceColor > 0.0001) {
        vec3 ownRgb = siteRgb(id, unit, halfRes, texScale, maxPx);
        vec3 pxStraight = srcPixel.a > 0.0001 ? clamp(srcPixel.rgb / srcPixel.a, 0.0, 1.0) : ownRgb;
        finalPigment = mix(pigment, ownRgb, sourceColor);
        finalStem = mix(stemColor, mix(ownRgb, pxStraight, 0.5) * 0.85 + 0.15 * stemColor, sourceColor);
    }

    vec3 baseCol = mix(bgColor, finalStem, ink(path - stroke, aa));
    vec3 printColor = mix(baseCol, finalPigment, clamp(mask, 0.0, 1.0));
    vec3 outRgb = mix(srcPixel.rgb, printColor * srcPixel.a, alpha);
    return vec4(outRgb, srcPixel.a);
}

void main() {
    ivec2 texSize = textureSize(inputTex, 0);
    ivec2 px = clamp(ivec2(gl_FragCoord.xy), ivec2(0), texSize - ivec2(1));
    vec4 src = texelFetch(inputTex, px, 0);
    fragColor = garden(gl_FragCoord.xy + tileOffset, src, texSize);
}
