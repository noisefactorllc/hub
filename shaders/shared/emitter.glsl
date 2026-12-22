// Diffuse light from boxes, flat panels and spheres that glow evenly (GLSL ES 3.00).
// Shared module shared/emitter.glsl. Contains no version directive.
//
// Each function gives the share of a surface's light that an emitter fills, from
// 0 to 1. The share times the emitter's radiance times the surface's diffuse
// colour is the light that the surface sends on. The values are exact, also where
// the emitter reaches below the surface's horizon. Nothing blocks the light.
//
// The outline of a box or panel is integrated with Lambert's formula for the
// light from a polygon, after the outline is cut at the horizon. The geometry is
// first scaled by a power of two to a size near 1, so the unit of length does not
// matter. The including shader declares precision highp float.

const float NM_EMITTER_PI = 3.141592653589793;

float nm_emitter_reach(vec3 v) {
    vec3 a = abs(v);
    return max(a.x, max(a.y, a.z));
}

// The power of two that brings a length near 1. Scaling with it is exact.
float nm_emitter_unit(float size) {
    return uintBitsToFloat(0x7f000000u - min(floatBitsToUint(size) & 0x7f800000u, 0x7e800000u));
}

// The angle between two points of the outline, turned toward the surface normal.
// The points are relative to the surface point and need no unit length.
float nm_emitter_edge(vec3 from, vec3 to, vec3 normal) {
    vec3 turn = cross(to, from);
    float along = dot(from, to);
    float square = dot(turn, turn);
    // The surface point lies on the line through both points.
    if (square <= 0.0) return 0.0;
    float scale = inversesqrt(square + along * along);
    float x = abs(along) * scale;
    // angle / sin(angle), fitted for an angle up to a right angle.
    float fit = (1.5707956 + (0.9094041 + 0.0263629 * x) * x) / (1.0 + (1.2155301 + 0.2910308 * x) * x) * scale;
    return (along >= 0.0 ? fit : NM_EMITTER_PI * inversesqrt(square) - fit) * dot(turn, normal);
}

// A corner relative to the surface point, with its height above the horizon in w.
// Both sides that meet in a corner share it, so they agree where it lies.
vec4 nm_emitter_corner(vec3 at, vec3 normal) {
    return vec4(at, dot(at, normal));
}

// One straight side of the outline. Where the horizon cuts it, leave and enter
// keep the points where the outline goes below the horizon and comes back.
float nm_emitter_side(vec4 from, vec4 to, vec3 normal, inout vec3 leave, inout vec3 enter) {
    if (from.w <= 0.0 && to.w <= 0.0) return 0.0;
    vec3 a = from.xyz;
    vec3 b = to.xyz;
    if (from.w <= 0.0) {
        a = mix(a, b, from.w / (from.w - to.w));
        enter = a;
    } else if (to.w <= 0.0) {
        b = mix(a, b, from.w / (from.w - to.w));
        leave = b;
    }
    return nm_emitter_edge(a, b, normal);
}

// A panel that spans center +- u +- v and glows on the side that face points to.
float nm_emitter_panel(vec3 point, vec3 normal, vec3 center, vec3 u, vec3 v, vec3 face) {
    vec3 to_center = center - point;
    if (dot(to_center, face) >= 0.0) return 0.0;
    float unit = nm_emitter_unit(nm_emitter_reach(to_center) + nm_emitter_reach(u) + nm_emitter_reach(v));
    to_center *= unit;
    u *= unit;
    v *= unit;
    // Go around the panel in the order that faces the surface point.
    bool turned = dot(cross(u, v), face) < 0.0;
    vec4 p0 = nm_emitter_corner(to_center - u - v, normal);
    vec4 p1 = nm_emitter_corner(turned ? to_center - u + v : to_center + u - v, normal);
    vec4 p2 = nm_emitter_corner(to_center + u + v, normal);
    vec4 p3 = nm_emitter_corner(turned ? to_center + u - v : to_center - u + v, normal);
    vec3 leave = vec3(0.0);
    vec3 enter = vec3(0.0);
    float sum = nm_emitter_side(p0, p1, normal, leave, enter);
    sum += nm_emitter_side(p1, p2, normal, leave, enter);
    sum += nm_emitter_side(p2, p3, normal, leave, enter);
    sum += nm_emitter_side(p3, p0, normal, leave, enter);
    if (leave != enter) sum += nm_emitter_edge(leave, enter, normal);
    return max(sum, 0.0) / (2.0 * NM_EMITTER_PI);
}

// A box that spans center +- a +- b +- c. The axes need no right angles. A box
// without thickness gives no light. Use a panel for each side.
float nm_emitter_box(vec3 point, vec3 normal, vec3 center, vec3 a, vec3 b, vec3 c) {
    vec3 to_center = center - point;
    float unit = nm_emitter_unit(nm_emitter_reach(to_center) + nm_emitter_reach(a) + nm_emitter_reach(b) + nm_emitter_reach(c));
    to_center *= unit;
    a *= unit;
    b *= unit;
    c *= unit;
    if (dot(to_center, normal) + abs(dot(a, normal)) + abs(dot(b, normal)) + abs(dot(c, normal)) <= 0.0) return 0.0;
    vec3 across = cross(b, c);
    float volume = dot(a, across);
    if (volume == 0.0) return 0.0;
    vec3 at = -vec3(dot(to_center, across), dot(to_center, cross(c, a)), dot(to_center, cross(a, b))) / volume;
    // Turn the axes toward the point. Then only the three positive faces can face it.
    vec3 flip = vec3(at.x < 0.0 ? -1.0 : 1.0, at.y < 0.0 ? -1.0 : 1.0, at.z < 0.0 ? -1.0 : 1.0);
    a *= flip.x;
    b *= flip.y;
    c *= flip.z;
    bvec3 facing = greaterThan(abs(at), vec3(1.0));
    // Exchange two axes of a mirrored box, so that every box turns the same way.
    if (flip.x * flip.y * flip.z * volume < 0.0) {
        vec3 other = a;
        a = b;
        b = other;
        facing = facing.yxz;
    }
    // Corners by the sign of a, b and c. The outline is each edge between a face
    // that faces the point and one that does not.
    vec4 ppp = nm_emitter_corner(to_center + a + b + c, normal);
    vec4 mpp = nm_emitter_corner(to_center - a + b + c, normal);
    vec4 pmp = nm_emitter_corner(to_center + a - b + c, normal);
    vec4 ppm = nm_emitter_corner(to_center + a + b - c, normal);
    vec4 mmp = nm_emitter_corner(to_center - a - b + c, normal);
    vec4 mpm = nm_emitter_corner(to_center - a + b - c, normal);
    vec4 pmm = nm_emitter_corner(to_center + a - b - c, normal);
    vec3 leave = vec3(0.0);
    vec3 enter = vec3(0.0);
    float sum = 0.0;
    if (facing.x) {
        sum += nm_emitter_side(pmp, pmm, normal, leave, enter);
        sum += nm_emitter_side(pmm, ppm, normal, leave, enter);
    }
    if (facing.y) {
        sum += nm_emitter_side(ppm, mpm, normal, leave, enter);
        sum += nm_emitter_side(mpm, mpp, normal, leave, enter);
    }
    if (facing.z) {
        sum += nm_emitter_side(mpp, mmp, normal, leave, enter);
        sum += nm_emitter_side(mmp, pmp, normal, leave, enter);
    }
    if (facing.y != facing.z) sum += nm_emitter_side(facing.y ? mpp : ppp, facing.y ? ppp : mpp, normal, leave, enter);
    if (facing.z != facing.x) sum += nm_emitter_side(facing.z ? pmp : ppp, facing.z ? ppp : pmp, normal, leave, enter);
    if (facing.x != facing.y) sum += nm_emitter_side(facing.x ? ppm : ppp, facing.x ? ppp : ppm, normal, leave, enter);
    if (leave != enter) sum += nm_emitter_edge(leave, enter, normal);
    return max(sum, 0.0) / (2.0 * NM_EMITTER_PI);
}

float nm_emitter_sphere(vec3 point, vec3 normal, vec3 center, float radius) {
    if (radius <= 0.0) return 0.0;
    vec3 to_center = center - point;
    float unit = nm_emitter_unit(max(nm_emitter_reach(to_center), radius));
    to_center *= unit;
    radius *= unit;
    float square = dot(to_center, to_center);
    if (square <= radius * radius) return 0.0;
    float size = radius * radius / square;
    float high = dot(to_center, normal) * inversesqrt(square);
    if (high * high > size || size < 0.0000000001) return max(high, 0.0) * size;
    // The sphere crosses the horizon.
    float side = sqrt(max(1.0 - high * high, 0.000000000001));
    float x = sqrt(1.0 / size - 1.0);
    float y = clamp(-x * high / side, -1.0, 1.0);
    float z = side * sqrt(1.0 - y * y);
    return max((high * acos(y) - x * z) * size + atan(z, x), 0.0) / NM_EMITTER_PI;
}
