// Diffuse light from boxes, flat panels, spheres and rings that glow evenly (WGSL).
// Shared module shared/emitter.wgsl. Contains no enable or requires directive.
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
// matter.

const NM_EMITTER_PI: f32 = 3.141592653589793;

// Where the outline goes below the horizon, and where it comes back.
struct NmEmitterCut {
    leave: vec3<f32>,
    enter: vec3<f32>,
}

fn nm_emitter_reach(v: vec3<f32>) -> f32 {
    let a = abs(v);
    return max(a.x, max(a.y, a.z));
}

// The power of two that brings a length near 1. Scaling with it is exact.
fn nm_emitter_unit(size: f32) -> f32 {
    return bitcast<f32>(0x7f000000u - min(bitcast<u32>(size) & 0x7f800000u, 0x7e800000u));
}

// The angle between two points of the outline, turned toward the surface normal.
// The points are relative to the surface point and need no unit length.
fn nm_emitter_edge(start: vec3<f32>, stop: vec3<f32>, normal: vec3<f32>) -> f32 {
    let turn = cross(stop, start);
    let along = dot(start, stop);
    let square = dot(turn, turn);
    // The surface point lies on the line through both points.
    if (square <= 0.0) { return 0.0; }
    let scale = inverseSqrt(square + along * along);
    let x = abs(along) * scale;
    // angle / sin(angle), fitted for an angle up to a right angle.
    var fit = (1.5707956 + (0.9094041 + 0.0263629 * x) * x) / (1.0 + (1.2155301 + 0.2910308 * x) * x) * scale;
    if (along < 0.0) { fit = NM_EMITTER_PI * inverseSqrt(square) - fit; }
    return fit * dot(turn, normal);
}

// A corner relative to the surface point, with its height above the horizon in w.
// Both sides that meet in a corner share it, so they agree where it lies.
fn nm_emitter_corner(at: vec3<f32>, normal: vec3<f32>) -> vec4<f32> {
    return vec4<f32>(at, dot(at, normal));
}

// One straight side of the outline. Where the horizon cuts it, the cut keeps the
// points where the outline goes below the horizon and comes back.
fn nm_emitter_side(start: vec4<f32>, stop: vec4<f32>, normal: vec3<f32>, cut: ptr<function, NmEmitterCut>) -> f32 {
    if (start.w <= 0.0 && stop.w <= 0.0) { return 0.0; }
    var a = start.xyz;
    var b = stop.xyz;
    if (start.w <= 0.0) {
        a = mix(a, b, start.w / (start.w - stop.w));
        (*cut).enter = a;
    } else if (stop.w <= 0.0) {
        b = mix(a, b, start.w / (start.w - stop.w));
        (*cut).leave = b;
    }
    return nm_emitter_edge(a, b, normal);
}

// A panel that spans center +- u +- v and glows on the side that face points to.
fn nm_emitter_panel(point: vec3<f32>, normal: vec3<f32>, center: vec3<f32>, u_in: vec3<f32>, v_in: vec3<f32>, face: vec3<f32>) -> f32 {
    var to_center = center - point;
    if (dot(to_center, face) >= 0.0) { return 0.0; }
    let unit = nm_emitter_unit(nm_emitter_reach(to_center) + nm_emitter_reach(u_in) + nm_emitter_reach(v_in));
    to_center *= unit;
    let u = u_in * unit;
    let v = v_in * unit;
    // Go around the panel in the order that faces the surface point.
    let turned = dot(cross(u, v), face) < 0.0;
    let p0 = nm_emitter_corner(to_center - u - v, normal);
    let p1 = nm_emitter_corner(select(to_center + u - v, to_center - u + v, turned), normal);
    let p2 = nm_emitter_corner(to_center + u + v, normal);
    let p3 = nm_emitter_corner(select(to_center - u + v, to_center + u - v, turned), normal);
    var cut = NmEmitterCut(vec3<f32>(0.0), vec3<f32>(0.0));
    var sum = nm_emitter_side(p0, p1, normal, &cut);
    sum += nm_emitter_side(p1, p2, normal, &cut);
    sum += nm_emitter_side(p2, p3, normal, &cut);
    sum += nm_emitter_side(p3, p0, normal, &cut);
    if (any(cut.leave != cut.enter)) { sum += nm_emitter_edge(cut.leave, cut.enter, normal); }
    return max(sum, 0.0) / (2.0 * NM_EMITTER_PI);
}

// A box that spans center +- a +- b +- c. The axes need no right angles. A box
// without thickness gives no light. Use a panel for each side.
fn nm_emitter_box(point: vec3<f32>, normal: vec3<f32>, center: vec3<f32>, a_in: vec3<f32>, b_in: vec3<f32>, c_in: vec3<f32>) -> f32 {
    var to_center = center - point;
    let unit = nm_emitter_unit(nm_emitter_reach(to_center) + nm_emitter_reach(a_in) + nm_emitter_reach(b_in) + nm_emitter_reach(c_in));
    to_center *= unit;
    var a = a_in * unit;
    var b = b_in * unit;
    var c = c_in * unit;
    if (dot(to_center, normal) + abs(dot(a, normal)) + abs(dot(b, normal)) + abs(dot(c, normal)) <= 0.0) { return 0.0; }
    let across = cross(b, c);
    let volume = dot(a, across);
    if (volume == 0.0) { return 0.0; }
    let at = -vec3<f32>(dot(to_center, across), dot(to_center, cross(c, a)), dot(to_center, cross(a, b))) / volume;
    // Turn the axes toward the point. Then only the three positive faces can face it.
    let flip = select(vec3<f32>(1.0), vec3<f32>(-1.0), at < vec3<f32>(0.0));
    a *= flip.x;
    b *= flip.y;
    c *= flip.z;
    var facing = abs(at) > vec3<f32>(1.0);
    // Exchange two axes of a mirrored box, so that every box turns the same way.
    if (flip.x * flip.y * flip.z * volume < 0.0) {
        let other = a;
        a = b;
        b = other;
        facing = facing.yxz;
    }
    // Corners by the sign of a, b and c. The outline is each edge between a face
    // that faces the point and one that does not.
    let ppp = nm_emitter_corner(to_center + a + b + c, normal);
    let mpp = nm_emitter_corner(to_center - a + b + c, normal);
    let pmp = nm_emitter_corner(to_center + a - b + c, normal);
    let ppm = nm_emitter_corner(to_center + a + b - c, normal);
    let mmp = nm_emitter_corner(to_center - a - b + c, normal);
    let mpm = nm_emitter_corner(to_center - a + b - c, normal);
    let pmm = nm_emitter_corner(to_center + a - b - c, normal);
    var cut = NmEmitterCut(vec3<f32>(0.0), vec3<f32>(0.0));
    var sum = 0.0;
    if (facing.x) {
        sum += nm_emitter_side(pmp, pmm, normal, &cut);
        sum += nm_emitter_side(pmm, ppm, normal, &cut);
    }
    if (facing.y) {
        sum += nm_emitter_side(ppm, mpm, normal, &cut);
        sum += nm_emitter_side(mpm, mpp, normal, &cut);
    }
    if (facing.z) {
        sum += nm_emitter_side(mpp, mmp, normal, &cut);
        sum += nm_emitter_side(mmp, pmp, normal, &cut);
    }
    if (facing.y != facing.z) { sum += nm_emitter_side(select(ppp, mpp, facing.y), select(mpp, ppp, facing.y), normal, &cut); }
    if (facing.z != facing.x) { sum += nm_emitter_side(select(ppp, pmp, facing.z), select(pmp, ppp, facing.z), normal, &cut); }
    if (facing.x != facing.y) { sum += nm_emitter_side(select(ppp, ppm, facing.x), select(ppm, ppp, facing.x), normal, &cut); }
    if (any(cut.leave != cut.enter)) { sum += nm_emitter_edge(cut.leave, cut.enter, normal); }
    return max(sum, 0.0) / (2.0 * NM_EMITTER_PI);
}

// A sphere by the way to its centre and the square of its radius.
fn nm_emitter_ball(to_center: vec3<f32>, normal: vec3<f32>, inner: f32) -> f32 {
    let square = dot(to_center, to_center);
    if (inner <= 0.0 || square <= inner) { return 0.0; }
    let scale = inverseSqrt(square);
    let size = inner * scale * scale;
    let high = dot(to_center, normal) * scale;
    if (high * high > size || size < 0.0000000001) { return max(high, 0.0) * size; }
    // The sphere crosses the horizon.
    let side = sqrt(max(1.0 - high * high, 0.000000000001));
    let x = sqrt(max(1.0 / size - 1.0, 0.0));
    let y = clamp(-x * high / side, -1.0, 1.0);
    let z = side * sqrt(1.0 - y * y);
    return max((high * acos(y) - x * z) * size + atan2(z, x), 0.0) / NM_EMITTER_PI;
}

fn nm_emitter_sphere(point: vec3<f32>, normal: vec3<f32>, center: vec3<f32>, radius_in: f32) -> f32 {
    if (radius_in <= 0.0) { return 0.0; }
    let to_center = center - point;
    let unit = nm_emitter_unit(max(nm_emitter_reach(to_center), radius_in));
    let radius = radius_in * unit;
    return nm_emitter_ball(to_center * unit, normal, radius * radius);
}

// A thin tube between two points relative to the surface point. It looks equally
// wide from every side. The integral of the cosine at the surface over the angle
// that each short piece fills has a closed form along a straight line.
fn nm_emitter_tube(tube_start: vec3<f32>, tube_stop: vec3<f32>, normal: vec3<f32>, radius: f32) -> f32 {
    var along = tube_stop - tube_start;
    let size = length(along);
    if (size <= 0.0) { return 0.0; }
    along /= size;
    var start = dot(tube_start, along);
    var stop = start + size;
    // The point of the line that is nearest to the surface point.
    let foot = tube_start - along * start;
    let high = dot(foot, normal);
    let rise = dot(along, normal);
    // Leave out the part below the horizon.
    if (rise > 0.0) { start = max(start, -high / rise); }
    else if (rise < 0.0) { stop = min(stop, -high / rise); }
    else if (high <= 0.0) { return 0.0; }
    if (stop <= start) { return 0.0; }
    let square = max(dot(foot, foot), radius * radius);
    let dist = sqrt(square);
    let a = 1.0 / (square + start * start);
    let b = 1.0 / (square + stop * stop);
    let angle = atan2(dist * (stop - start), square + start * stop);
    let level = high * ((stop * b - start * a) / dist + angle / square);
    return max(radius * (level + rise * dist * (a - b)), 0.0) / NM_EMITTER_PI;
}

// A thin round tube through center + u * cos(t) + v * sin(t), with u and v of the
// same length and at right angles. Seven straight tubes to each side of its nearest
// point stand for it. Their ends lie at angles that grow as the distance from the
// surface point does, so they are short where the ring is close.
fn nm_emitter_ring(point: vec3<f32>, normal: vec3<f32>, center: vec3<f32>, u_in: vec3<f32>, v_in: vec3<f32>, radius_in: f32) -> f32 {
    var to_center = center - point;
    let unit = nm_emitter_unit(nm_emitter_reach(to_center) + nm_emitter_reach(u_in) + nm_emitter_reach(v_in));
    to_center *= unit;
    let u = u_in * unit;
    let v = v_in * unit;
    let radius = radius_in * unit;
    let size = length(u);
    if (size <= 0.0 || radius <= 0.0) { return 0.0; }
    if (dot(to_center, normal) + abs(dot(u, normal)) + abs(dot(v, normal)) <= 0.0) { return 0.0; }
    var side = -vec2<f32>(dot(to_center, u), dot(to_center, v));
    let reach = length(side);
    if (reach > 0.0) { side /= reach; } else { side = vec2<f32>(1.0, 0.0); }
    let toward = u * side.x + v * side.y;
    let around = v * side.x - u * side.y;
    // The angles are close * sinh(i * pace), up to a half turn. From afar they are
    // even, and a larger number would only lose precision.
    let close = min(max(length(to_center + toward), radius) / size, 32.0);
    let turns = NM_EMITTER_PI / close;
    let grow = exp(log(turns + sqrt(turns * turns + 1.0)) / 7.0);
    let twice_cosh = grow + 1.0 / grow;
    var before = 0.0;
    var now = 0.5 * (grow - 1.0 / grow);
    var angle = 0.0;
    var start = vec2<f32>(1.0, 0.0);
    var sum = 0.0;
    for (var i = 1; i <= 7; i++) {
        let next_angle = select(close * now, NM_EMITTER_PI, i == 7);
        let stop = vec2<f32>(cos(next_angle), sin(next_angle));
        // Make each tube as long as its arc.
        let half_arc = 0.5 * (next_angle - angle);
        var chord = 1.0;
        if (half_arc > 0.001) { chord = half_arc / sin(half_arc); }
        let near_x = to_center + toward * (start.x * chord);
        let far_x = to_center + toward * (stop.x * chord);
        let near_y = around * (start.y * chord);
        let far_y = around * (stop.y * chord);
        sum += nm_emitter_tube(near_x + near_y, far_x + far_y, normal, radius);
        sum += nm_emitter_tube(near_x - near_y, far_x - far_y, normal, radius);
        let next = twice_cosh * now - before;
        before = now;
        now = next;
        angle = next_angle;
        start = stop;
    }
    return min(sum, 1.0);
}

// The share of any emitter, by kind: 0 a sphere with its radius in a.x, 1 a box, 2 a
// panel that glows along c, 3 a ring with the radius of its tube in c.x. This costs
// little for an emitter that is far away. From 4 times its size on, a box, a panel
// or a ring turns into a sphere that looks as large from the surface point, and
// from 6.5 times its size it is one. The share is then off by at most 0.004. Here
// lengths lie between 1e-8 and 1e8.
fn nm_emitter_share(point: vec3<f32>, normal: vec3<f32>, kind: f32, center: vec3<f32>, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>) -> f32 {
    let way = center - point;
    if (kind < 0.5) { return nm_emitter_ball(way, normal, a.x * a.x); }
    let size = dot(a, a) + dot(b, b) + select(0.0, dot(c, c), kind < 1.5);
    // All of it is below the horizon.
    let high = dot(way, normal);
    if (high < 0.0 && high * high >= 3.0 * size) { return 0.0; }
    let square = dot(way, way);
    let near = 1.0 - smoothstep(16.0, 42.0, square / size);
    var share = 0.0;
    if (near < 1.0) {
        // The area that the surface point sees.
        let ray = way * inverseSqrt(square);
        var seen = 0.0;
        if (kind < 1.5) {
            let side = cross(b, c);
            if (dot(a, side) == 0.0) { return 0.0; }
            seen = 4.0 * (abs(dot(ray, side)) + abs(dot(ray, cross(c, a))) + abs(dot(ray, cross(a, b))));
        } else if (kind < 2.5) {
            seen = select(0.0, 4.0 * abs(dot(ray, cross(a, b))), dot(way, c) < 0.0);
        } else {
            // The mean width of a circle of tubes, from flat on to edge on.
            let axis = cross(a, b);
            let area = length(axis);
            if (area <= 0.0) { return 0.0; }
            let facing = abs(dot(ray, axis)) / area;
            seen = 4.0 * NM_EMITTER_PI * sqrt(area) * c.x * (0.63662 + 0.36338 * facing * sqrt(facing));
        }
        share = nm_emitter_ball(way, normal, seen / NM_EMITTER_PI);
    }
    if (near > 0.0) {
        var exact = 0.0;
        if (kind < 1.5) { exact = nm_emitter_box(point, normal, center, a, b, c); }
        else if (kind < 2.5) { exact = nm_emitter_panel(point, normal, center, a, b, c); }
        else { exact = nm_emitter_ring(point, normal, center, a, b, c.x); }
        share = mix(share, exact, near);
    }
    return share;
}
