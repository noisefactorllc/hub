// Diffuse light from boxes, flat panels, spheres and rings that glow evenly (GLSL ES 3.00).
// Shared module shared/emitter.glsl. Contains no version directive.
//
// Each function gives the share of a surface's light that an emitter fills, from
// 0 to 1. The share times the emitter's radiance times the surface's diffuse
// colour is the light that the surface sends on. Boxes, panels and spheres are
// exact, also where they reach below the surface's horizon. A ring stands for a
// thin tube and is within a few percent from a few times the width of the tube on.
// nm_emitter_share is cheaper and less exact far away. Nothing blocks the light.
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

// A sphere by the way to its centre and the square of its radius.
float nm_emitter_ball(vec3 to_center, vec3 normal, float inner) {
    float square = dot(to_center, to_center);
    if (inner <= 0.0 || square <= inner) return 0.0;
    float scale = inversesqrt(square);
    float size = inner * scale * scale;
    float high = dot(to_center, normal) * scale;
    if (high * high > size || size < 0.0000000001) return max(high, 0.0) * size;
    // The sphere crosses the horizon.
    float side = sqrt(max(1.0 - high * high, 0.000000000001));
    float x = sqrt(max(1.0 / size - 1.0, 0.0));
    float y = clamp(-x * high / side, -1.0, 1.0);
    float z = side * sqrt(1.0 - y * y);
    return max((high * acos(y) - x * z) * size + atan(z, x), 0.0) / NM_EMITTER_PI;
}

float nm_emitter_sphere(vec3 point, vec3 normal, vec3 center, float radius) {
    if (radius <= 0.0) return 0.0;
    vec3 to_center = center - point;
    float unit = nm_emitter_unit(max(nm_emitter_reach(to_center), radius));
    radius *= unit;
    return nm_emitter_ball(to_center * unit, normal, radius * radius);
}

// A thin tube between two points relative to the surface point. It looks equally
// wide from every side. The integral of the cosine at the surface over the angle
// that each short piece fills has a closed form along a straight line.
float nm_emitter_tube(vec3 from, vec3 to, vec3 normal, float radius) {
    vec3 along = to - from;
    float size = length(along);
    if (size <= 0.0) return 0.0;
    along /= size;
    float start = dot(from, along);
    float stop = start + size;
    // The point of the line that is nearest to the surface point.
    vec3 foot = from - along * start;
    float high = dot(foot, normal);
    float rise = dot(along, normal);
    // Leave out the part below the horizon.
    if (rise > 0.0) start = max(start, -high / rise);
    else if (rise < 0.0) stop = min(stop, -high / rise);
    else if (high <= 0.0) return 0.0;
    if (stop <= start) return 0.0;
    float square = max(dot(foot, foot), radius * radius);
    float dist = sqrt(square);
    float a = 1.0 / (square + start * start);
    float b = 1.0 / (square + stop * stop);
    float angle = atan(dist * (stop - start), square + start * stop);
    float level = high * ((stop * b - start * a) / dist + angle / square);
    return max(radius * (level + rise * dist * (a - b)), 0.0) / NM_EMITTER_PI;
}

// A thin round tube through center + u * cos(t) + v * sin(t), with u and v of the
// same length and at right angles. Seven straight tubes to each side of its nearest
// point stand for it. Their ends lie at angles that grow as the distance from the
// surface point does, so they are short where the ring is close.
float nm_emitter_ring(vec3 point, vec3 normal, vec3 center, vec3 u, vec3 v, float radius) {
    vec3 to_center = center - point;
    float unit = nm_emitter_unit(nm_emitter_reach(to_center) + nm_emitter_reach(u) + nm_emitter_reach(v));
    to_center *= unit;
    u *= unit;
    v *= unit;
    radius *= unit;
    float size = length(u);
    if (size <= 0.0 || radius <= 0.0) return 0.0;
    if (dot(to_center, normal) + abs(dot(u, normal)) + abs(dot(v, normal)) <= 0.0) return 0.0;
    vec2 side = -vec2(dot(to_center, u), dot(to_center, v));
    float reach = length(side);
    side = reach > 0.0 ? side / reach : vec2(1.0, 0.0);
    vec3 toward = u * side.x + v * side.y;
    vec3 around = v * side.x - u * side.y;
    // The angles are close * sinh(i * pace), up to a half turn. From afar they are
    // even, and a larger number would only lose precision.
    float close = min(max(length(to_center + toward), radius) / size, 32.0);
    float turns = NM_EMITTER_PI / close;
    float grow = exp(log(turns + sqrt(turns * turns + 1.0)) / 7.0);
    float twice_cosh = grow + 1.0 / grow;
    float before = 0.0;
    float now = 0.5 * (grow - 1.0 / grow);
    float angle = 0.0;
    vec2 from = vec2(1.0, 0.0);
    float sum = 0.0;
    for (int i = 1; i <= 7; i++) {
        float next_angle = i == 7 ? NM_EMITTER_PI : close * now;
        vec2 to = vec2(cos(next_angle), sin(next_angle));
        // Make each tube as long as its arc.
        float half_arc = 0.5 * (next_angle - angle);
        float chord = half_arc > 0.001 ? half_arc / sin(half_arc) : 1.0;
        vec3 near_x = to_center + toward * (from.x * chord);
        vec3 far_x = to_center + toward * (to.x * chord);
        vec3 near_y = around * (from.y * chord);
        vec3 far_y = around * (to.y * chord);
        sum += nm_emitter_tube(near_x + near_y, far_x + far_y, normal, radius);
        sum += nm_emitter_tube(near_x - near_y, far_x - far_y, normal, radius);
        float next = twice_cosh * now - before;
        before = now;
        now = next;
        angle = next_angle;
        from = to;
    }
    return min(sum, 1.0);
}

// The share of any emitter, by kind: 0 a sphere with its radius in a.x, 1 a box, 2 a
// panel that glows along c, 3 a ring with the radius of its tube in c.x. This costs
// little for an emitter that is far away. From 4 times its size on, a box, a panel
// or a ring turns into a sphere that looks as large from the surface point, and
// from 6.5 times its size it is one. The share is then off by at most 0.004. Here
// lengths lie between 1e-8 and 1e8.
float nm_emitter_share(vec3 point, vec3 normal, float kind, vec3 center, vec3 a, vec3 b, vec3 c) {
    vec3 way = center - point;
    if (kind < 0.5) return nm_emitter_ball(way, normal, a.x * a.x);
    float size = dot(a, a) + dot(b, b) + (kind < 1.5 ? dot(c, c) : 0.0);
    // All of it is below the horizon.
    float high = dot(way, normal);
    if (high < 0.0 && high * high >= 3.0 * size) return 0.0;
    float square = dot(way, way);
    float near = 1.0 - smoothstep(16.0, 42.0, square / size);
    float share = 0.0;
    if (near < 1.0) {
        // The area that the surface point sees.
        vec3 ray = way * inversesqrt(square);
        float seen;
        if (kind < 1.5) {
            vec3 side = cross(b, c);
            if (dot(a, side) == 0.0) return 0.0;
            seen = 4.0 * (abs(dot(ray, side)) + abs(dot(ray, cross(c, a))) + abs(dot(ray, cross(a, b))));
        } else if (kind < 2.5) {
            seen = dot(way, c) < 0.0 ? 4.0 * abs(dot(ray, cross(a, b))) : 0.0;
        } else {
            // The mean width of a circle of tubes, from flat on to edge on.
            vec3 axis = cross(a, b);
            float area = length(axis);
            if (area <= 0.0) return 0.0;
            float facing = abs(dot(ray, axis)) / area;
            seen = 4.0 * NM_EMITTER_PI * sqrt(area) * c.x * (0.63662 + 0.36338 * facing * sqrt(facing));
        }
        share = nm_emitter_ball(way, normal, seen / NM_EMITTER_PI);
    }
    if (near > 0.0) {
        float exact;
        if (kind < 1.5) exact = nm_emitter_box(point, normal, center, a, b, c);
        else if (kind < 2.5) exact = nm_emitter_panel(point, normal, center, a, b, c);
        else exact = nm_emitter_ring(point, normal, center, a, b, c.x);
        share = mix(share, exact, near);
    }
    return share;
}
