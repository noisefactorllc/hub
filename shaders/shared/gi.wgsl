// Screen-space gather, filter and upsampling of bounced diffuse light (WGSL).
// Shared module shared/gi.wgsl. Contains no enable or requires directive.
//
// The including shader defines these functions. They describe a guide: one
// perspective or orthographic image of the scene, usually smaller than the output.
//   fn nm_gi_size() -> vec2<i32>                the guide's size in pixels
//   fn nm_gi_texel(p: vec2<i32>) -> vec4<f32>   rgb: light at pixel p. a: depth of the
//                                               surface along the view axis, or 0 for
//                                               no surface
//   fn nm_gi_normal(p: vec2<i32>) -> vec3<f32>  unit surface normal at pixel p
//   fn nm_gi_forward() -> vec3<f32>             the view axis, with length 1
//   fn nm_gi_right() -> vec3<f32>               from the middle of the guide to its right
//   fn nm_gi_up() -> vec3<f32>                  edge and to its upper edge, at depth 1 in
//                                               a perspective view
//   fn nm_gi_parallel() -> bool                 whether the view is orthographic
// Pixel rows and uv count from the bottom left.
//
// nm_gi_gather reads the diffuse light that leaves each surface, without fog or
// specular light. nm_gi_filter reads the gathered light, once with spacing 1 and
// once with spacing 4. nm_gi_upsample reads the filtered light. The result times
// a surface's diffuse colour is the light that surface sends on.
//
// The gather follows Therrien, Levesque and Gilet, "Screen Space Indirect
// Lighting with Visibility Bitmask" (2023). Here each step covers the patch of
// surface between its neighbours, so few steps are enough for a smooth surface.
// All of it happens in one plane through the view ray, in two dimensions: x leads
// away from the ray, y along it toward the camera.

const NM_GI_PI: f32 = 3.141592653589793;
const NM_GI_STEPS: i32 = 6;
// How far a surface reaches behind what the view shows, as a share of the radius.
const NM_GI_THICKNESS: f32 = 0.02;

// A pixel centre or a uv, from -1 to 1 across the guide.
fn nm_gi_at(p: vec2<i32>) -> vec2<f32> {
    return (vec2<f32>(p) * 2.0 + 1.0) / vec2<f32>(nm_gi_size()) - 1.0;
}

// Each value from 0 to 15 occurs once in every four by four block of pixels.
fn nm_gi_order(p: vec2<i32>) -> i32 {
    let a = p.x ^ p.y;
    let b = p.y;
    return ((a & 1) << 3u) | ((b & 1) << 2u) | (a & 2) | ((b & 2) >> 1u);
}

// Each value from 0 to 8 belongs to one such block in every three by three. The
// two passes of the filter together cover each pair of values once.
fn nm_gi_block(p: vec2<i32>) -> i32 {
    return ((p.x >> 2u) % 3) * 3 + (p.y >> 2u) % 3;
}

// The sectors that a span covers, out of 32 in a half circle. Both ends carry the
// pixel's own offset of 0 to 1, so the count is right on average, and spans that
// share an end share no sector.
fn nm_gi_span(lo: f32, hi: f32) -> u32 {
    let first = clamp(floor(lo), 0.0, 32.0);
    let count = clamp(floor(hi), 0.0, 32.0) - first;
    if (count < 0.5) { return 0u; }
    var mask = 0xffffffffu;
    if (count < 31.5) { mask = (1u << u32(count)) - 1u; }
    return mask << u32(first);
}

fn nm_gi_count(sectors: u32) -> f32 {
    var v = sectors - ((sectors >> 1u) & 0x55555555u);
    v = (v & 0x33333333u) + ((v >> 2u) & 0x33333333u);
    return f32((((v + (v >> 4u)) & 0x0f0f0f0fu) * 0x01010101u) >> 24u);
}

// The cosine, the sine and the angle of v from the direction to the camera. A
// point on the other side of the view ray counts as on the ray.
fn nm_gi_turn(v_in: vec2<f32>) -> vec3<f32> {
    var v = vec2<f32>(max(v_in.x, 0.0), v_in.y);
    v *= inverseSqrt(max(dot(v, v), 1e-30));
    let x = min(abs(v.y), 1.0);
    // The arc cosine to within 0.0001.
    let angle = sqrt(1.0 - x) * (1.5707288 + (-0.2121144 + (0.0742610 - 0.0187293 * x) * x) * x);
    return vec3<f32>(v.y, v.x, select(angle, NM_GI_PI - angle, v.y < 0.0));
}

// Integral of cos(angle - n) sin(angle): the cosine at the surface times the
// width of the slice. lean holds the sine and the cosine of n.
fn nm_gi_arc(turn: vec3<f32>, lean: vec2<f32>) -> f32 {
    return 0.5 * turn.z * lean.x - 0.25 * ((2.0 * turn.x * turn.x - 1.0) * lean.y + 2.0 * turn.x * turn.y * lean.x);
}

// From a surface point to where the view ray that passes at side meets the plane of
// the surface, or as far along that ray as light can come from. ray is its change
// for one unit of depth, and face the normal of the surface. The point can lie
// beside the plane of the slice. beside is how much that moves the surface there.
fn nm_gi_meet(side: vec2<f32>, ray: vec2<f32>, face: vec2<f32>, beside: f32, back: f32, reach: f32) -> vec2<f32> {
    let facing = dot(ray, face);
    var t = reach;
    if (facing < -0.0001) { t = (beside - dot(side, face)) / facing; }
    return side + ray * clamp(t, -back, reach);
}

// Light that arrives at pixel p from surfaces up to radius away, and in a the
// depth of p.
fn nm_gi_gather(p: vec2<i32>, radius: f32) -> vec4<f32> {
    let depth = nm_gi_texel(p).a;
    if (depth <= 0.0) { return vec4<f32>(0.0); }
    let dark = vec4<f32>(0.0, 0.0, 0.0, depth);
    if (radius <= 0.0) { return dark; }
    let parallel = nm_gi_parallel();
    let size = vec2<f32>(nm_gi_size());
    let right = nm_gi_right();
    let up = nm_gi_up();
    let at = nm_gi_at(p);
    var ray = nm_gi_forward();
    if (!parallel) { ray += right * at.x + up * at.y; }
    let ray_length = length(ray);
    let view = -ray / ray_length;
    let order = nm_gi_order(p);
    let block = nm_gi_block(p);
    let offset = (vec3<f32>(vec3<i32>(order, (order * 5 + 3) & 15, (order * 11 + 6) & 15)) +
        (vec3<f32>(vec3<i32>(block, (block * 2 + 5) % 9, (block * 4 + 7) % 9)) + 0.5) / 9.0) / 16.0;

    // One slice through the view ray, at a different angle around it for each
    // pixel. On the guide a slice is a straight line, at an angle of its own.
    let lift = vec2<f32>(dot(right, view), dot(up, view));
    var x_axis = right - view * lift.x;
    let north = up - view * lift.y;
    let wide = length(x_axis);
    if (!(wide > 0.0)) { return dark; }
    x_axis /= wide;
    var y_axis = cross(view, x_axis);
    var high = dot(north, y_axis);
    if (high < 0.0) {
        // The guide is mirrored.
        y_axis = -y_axis;
        high = -high;
    }
    if (!(high > 0.0)) { return dark; }
    let turn = NM_GI_PI * offset.x;
    let across = x_axis * cos(turn) + y_axis * sin(turn);
    var line = vec2<f32>((cos(turn) * high - sin(turn) * dot(north, x_axis)) / wide, sin(turn)) * size;
    let stretch = max(abs(line.x), abs(line.y));
    line /= stretch;
    let line_length = length(line);
    let pixel = line / line_length;
    // How far one pixel along the line leads, at depth 1 in a perspective view.
    let rise = vec2<f32>(2.0 * high / (stretch * line_length), dot(lift, pixel * 2.0 / size));
    let out_axis = cross(across, view);
    let spread = vec2<f32>(dot(right, across), dot(up, across));
    let aside = vec2<f32>(dot(right, out_axis), dot(up, out_axis));

    let normal = nm_gi_normal(p);
    var lean = vec2<f32>(dot(normal, across), dot(normal, view));
    let share = length(lean);
    if (share < 0.0001) { return dark; }
    lean /= share;
    let tilt = atan2(lean.x, lean.y);
    let here = vec2<f32>(p) + 0.5;
    let reach = radius / (rise.x * select(depth, 1.0, parallel));
    let deep = radius / ray_length;

    var light = vec3<f32>(0.0);
    var blocked = 0u;
    for (var side = 0; side < 2; side++) {
        let sign_side = select(-1.0, 1.0, side == 0);
        let way = pixel * sign_side;
        // Stop at the edge of the guide, so that no step is wasted outside it.
        let room = select(size - here, here, way < vec2<f32>(0.0)) / max(abs(way), vec2<f32>(0.000000001));
        let span = min(reach, min(room.x, room.y) - 1.0);
        if (span <= 0.0) { continue; }
        let gain = vec2<f32>(rise.x, rise.y * sign_side);
        let slope = vec2<f32>(lean.x * sign_side, lean.y);
        // Nothing behind the surface's own horizon gives it light.
        let top = clamp(0.5 * NM_GI_PI + tilt * sign_side, 0.0, NM_GI_PI);
        let top_arc = nm_gi_arc(vec3<f32>(cos(top), sin(top), top), slope);
        var far_step = 1.0;
        for (var i = 0; i < NM_GI_STEPS; i++) {
            let middle = (f32(i) + offset.y) / f32(NM_GI_STEPS);
            let end = (f32(i) + 1.0) / f32(NM_GI_STEPS);
            let near_step = far_step;
            far_step = end * end * span + 1.0;
            let q = vec2<i32>(clamp(here + way * (middle * middle * span + 1.0), vec2<f32>(0.0), size - 1.0));
            let texel = nm_gi_texel(q);
            if (texel.a <= 0.0) { continue; }
            let scale = select(texel.a, 1.0, parallel);
            let apart = nm_gi_at(q) - at;
            let q_fan = vec2<f32>(dot(apart, spread) * sign_side, dot(apart, lift));
            let q_side = q_fan * scale;
            let gap = q_side + vec2<f32>(0.0, ray_length * (depth - texel.a));
            // How far the sample lies beside the plane of the slice.
            let off = dot(apart, aside) * scale;
            let share_of_radius = vec3<f32>(gap, off) / radius;
            if (dot(share_of_radius, share_of_radius) > 1.0) { continue; }
            let q_normal = nm_gi_normal(q);
            let face = vec2<f32>(dot(q_normal, across) * sign_side, dot(q_normal, view));

            // The patch of surface from the last step's end to this one's.
            let fan = select(gain, vec2<f32>(0.0), parallel);
            let axis = vec2<f32>(0.0, -ray_length);
            let beside = off * dot(q_normal, out_axis);
            let back = select(min(texel.a, deep), deep, parallel);
            let a = nm_gi_turn(gap + nm_gi_meet(gain * (near_step * scale) - q_side, axis + fan * near_step, face, beside, back, deep));
            let b = nm_gi_turn(gap + nm_gi_meet(gain * (far_step * scale) - q_side, axis + fan * far_step, face, beside, back, deep));
            let lo = select(b, a, a.z < b.z);
            let hi = select(a, b, a.z < b.z);
            let behind = max(hi.z, nm_gi_turn(gap + (axis + select(q_fan, vec2<f32>(0.0), parallel)) * (deep * NM_GI_THICKNESS)).z);
            let sector = (sign_side * min(vec3<f32>(lo.z, hi.z, behind), vec3<f32>(top)) - tilt + 0.5 * NM_GI_PI) * (32.0 / NM_GI_PI) + offset.z;
            var front = 0u;
            var whole = 0u;
            if (side == 0) {
                front = nm_gi_span(sector.x, sector.y);
                whole = nm_gi_span(sector.x, sector.z);
            } else {
                front = nm_gi_span(sector.y, sector.x);
                whole = nm_gi_span(sector.z, sector.x);
            }
            let seen = front & ~blocked;
            if (seen != 0u && dot(face, gap) + beside < 0.0) {
                var lo_arc = top_arc;
                var hi_arc = top_arc;
                if (lo.z < top) { lo_arc = nm_gi_arc(lo, slope); }
                if (hi.z < top) { hi_arc = nm_gi_arc(hi, slope); }
                light += texel.rgb * max((hi_arc - lo_arc) / abs(sector.y - sector.x) * nm_gi_count(seen), 0.0);
            }
            blocked |= whole;
        }
    }
    return vec4<f32>(light * share, depth);
}

// A surface on the guide's view, in the form that nm_gi_match compares with: the
// change of the distance from its plane across the guide, the same for one unit of
// depth, and how far apart two surfaces can be and still share light.
fn nm_gi_plane(at: vec2<f32>, depth: f32, normal: vec3<f32>) -> vec4<f32> {
    let slope = vec2<f32>(dot(normal, nm_gi_right()), dot(normal, nm_gi_up()));
    let facing = dot(normal, nm_gi_forward());
    // A few guide pixels.
    let near = 12.0 * length(nm_gi_up()) / f32(nm_gi_size().y);
    if (nm_gi_parallel()) { return vec4<f32>(slope, facing, max(near, 1e-30)); }
    return vec4<f32>(slope, facing + dot(slope, at), max(near * depth, 1e-30));
}

// How well light at guide pixel p stands for that surface: 1 on the same plane.
fn nm_gi_match(p: vec2<i32>, p_depth: f32, at: vec2<f32>, depth: f32, normal: vec3<f32>, plane: vec4<f32>) -> f32 {
    if (p_depth <= 0.0) { return 0.0; }
    let aside = dot(plane.xy, nm_gi_at(p) - at);
    let apart = select(aside * depth + (p_depth - depth) * (plane.z + aside), aside + (p_depth - depth) * plane.z, nm_gi_parallel());
    var turn = max(dot(normal, nm_gi_normal(p)), 0.0);
    turn *= turn;
    turn *= turn;
    return exp(-abs(apart) / plane.w) * turn * turn;
}

// Averages a four by four block with spacing 1, which holds every order of the
// gather, and nine wider taps with spacing 4.
fn nm_gi_filter(p: vec2<i32>, spacing: i32) -> vec4<f32> {
    let center = nm_gi_texel(p);
    if (center.a <= 0.0) { return vec4<f32>(0.0); }
    let last = nm_gi_size() - 1;
    let at = nm_gi_at(p);
    let normal = nm_gi_normal(p);
    let plane = nm_gi_plane(at, center.a, normal);
    let end = select(1, 2, spacing == 1);
    var sum = vec4<f32>(0.0);
    for (var y = -1; y <= end; y++) {
        for (var x = -1; x <= end; x++) {
            let q = p + vec2<i32>(x, y) * spacing;
            if (q.x < 0 || q.y < 0 || q.x > last.x || q.y > last.y) { continue; }
            let texel = nm_gi_texel(q);
            sum += vec4<f32>(texel.rgb, 1.0) * nm_gi_match(q, texel.a, at, center.a, normal, plane);
        }
    }
    if (sum.a > 0.0001) { return vec4<f32>(sum.rgb / sum.a, center.a); }
    return center;
}

// Light for a surface that the output sees at uv of the guide and at this depth.
fn nm_gi_upsample(uv: vec2<f32>, depth: f32, normal: vec3<f32>) -> vec3<f32> {
    let last = nm_gi_size() - 1;
    let place = uv * vec2<f32>(nm_gi_size()) - 0.5;
    let corner = vec2<i32>(floor(place));
    let part = place - vec2<f32>(corner);
    let at = uv * 2.0 - 1.0;
    let plane = nm_gi_plane(at, depth, normal);
    var sum = vec4<f32>(0.0);
    for (var y = 0; y < 2; y++) {
        for (var x = 0; x < 2; x++) {
            let q = clamp(corner + vec2<i32>(x, y), vec2<i32>(0), last);
            let texel = nm_gi_texel(q);
            let nearness = select(part.x, 1.0 - part.x, x == 0) * select(part.y, 1.0 - part.y, y == 0) + 0.001;
            // The small floor keeps a value where no neighbour matches.
            var weight = 0.0;
            if (texel.a > 0.0) { weight = nearness * (nm_gi_match(q, texel.a, at, depth, normal, plane) + 0.00001); }
            sum += vec4<f32>(texel.rgb, 1.0) * weight;
        }
    }
    if (sum.a > 0.0) { return sum.rgb / sum.a; }
    return vec3<f32>(0.0);
}
