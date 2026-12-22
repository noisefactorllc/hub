// Diffuse light from boxes, flat panels and spheres that glow evenly (WGSL).
// Shared module shared/emitter.wgsl. Contains no enable or requires directive.
//
// Each function gives the share of a surface's light that an emitter fills, from
// 0 to 1. The share times the emitter's radiance times the surface's diffuse
// colour is the light that the surface sends on. The values are exact, also where
// the emitter reaches below the surface's horizon. Nothing blocks the light.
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

fn nm_emitter_sphere(point: vec3<f32>, normal: vec3<f32>, center: vec3<f32>, radius_in: f32) -> f32 {
    if (radius_in <= 0.0) { return 0.0; }
    var to_center = center - point;
    let unit = nm_emitter_unit(max(nm_emitter_reach(to_center), radius_in));
    to_center *= unit;
    let radius = radius_in * unit;
    let square = dot(to_center, to_center);
    if (square <= radius * radius) { return 0.0; }
    let size = radius * radius / square;
    let high = dot(to_center, normal) * inverseSqrt(square);
    if (high * high > size || size < 0.0000000001) { return max(high, 0.0) * size; }
    // The sphere crosses the horizon.
    let side = sqrt(max(1.0 - high * high, 0.000000000001));
    let x = sqrt(1.0 / size - 1.0);
    let y = clamp(-x * high / side, -1.0, 1.0);
    let z = side * sqrt(1.0 - y * y);
    return max((high * acos(y) - x * z) * size + atan2(z, x), 0.0) / NM_EMITTER_PI;
}
