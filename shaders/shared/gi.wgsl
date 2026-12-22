// Screen-space gather, filter and upsampling of bounced diffuse light (WGSL).
// Shared module shared/gi.wgsl. Contains no enable or requires directive.
//
// The including shader defines these functions. They describe a guide: one image
// of the scene, usually smaller than the output.
//   fn nm_gi_size() -> vec2<i32>                the guide's size in pixels
//   fn nm_gi_texel(p: vec2<i32>) -> vec4<f32>   rgb: light at pixel p. a: distance
//                                               to the surface along the view ray,
//                                               or 0 for no surface
//   fn nm_gi_normal(p: vec2<i32>) -> vec3<f32>  unit surface normal at pixel p
//   fn nm_gi_origin(uv: vec2<f32>) -> vec3<f32> where the view ray through uv starts
//   fn nm_gi_ray(uv: vec2<f32>) -> vec3<f32>    its unit direction
// Pixel rows and uv count from the bottom left. Positions are relative to any
// one fixed point, such as the camera.
//
// nm_gi_gather reads the diffuse light that leaves each surface, without fog or
// specular light. nm_gi_filter reads the gathered light, once with spacing 1 and
// once with spacing 4. nm_gi_upsample reads the filtered light. The result times
// a surface's diffuse colour is the light that surface sends on.
//
// The gather follows Therrien, Levesque and Gilet, "Screen Space Indirect
// Lighting with Visibility Bitmask" (2023). Here each step covers the patch of
// surface between its neighbours, so few steps are enough for a smooth surface.

const NM_GI_PI: f32 = 3.141592653589793;
const NM_GI_STEPS: i32 = 8;
// How far a surface reaches behind what the view shows, as a share of the radius.
const NM_GI_THICKNESS: f32 = 0.02;

// From one view ray to another, at the same distance along both. The distance
// alone adds nothing, so a faraway orthographic camera loses no precision.
fn nm_gi_across(a_origin: vec3<f32>, a_ray: vec3<f32>, b_origin: vec3<f32>, b_ray: vec3<f32>, dist: f32) -> vec3<f32> {
    return (b_origin - a_origin) + (b_ray - a_ray) * dist;
}

fn nm_gi_between(a: vec2<f32>, b: vec2<f32>, dist: f32) -> vec3<f32> {
    return nm_gi_across(nm_gi_origin(a), nm_gi_ray(a), nm_gi_origin(b), nm_gi_ray(b), dist);
}

fn nm_gi_uv(p: vec2<i32>) -> vec2<f32> {
    return (vec2<f32>(p) + 0.5) / vec2<f32>(nm_gi_size());
}

// Each value from 0 to 15 occurs once in every four by four block of pixels.
fn nm_gi_order(p: vec2<i32>) -> i32 {
    let a = p.x ^ p.y;
    let b = p.y;
    return ((a & 1) << 3u) | ((b & 1) << 2u) | (a & 2) | ((b & 2) >> 1u);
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

// Integral of cos(angle - n) sin(angle): the cosine at the surface times the
// width of the slice.
fn nm_gi_arc(angle: f32, n: f32) -> f32 {
    return 0.5 * angle * sin(n) - 0.25 * cos(2.0 * angle - n);
}

// The angle from the view direction to v, on the side of the slice that side faces.
fn nm_gi_angle(v: vec3<f32>, view: vec3<f32>, side: vec3<f32>) -> f32 {
    return atan2(max(dot(v, side), 0.0), dot(v, view));
}

// Where a view ray meets the plane of a surface point, or as far along the ray as
// light can come from. side leads from the surface point to the ray, at the same
// distance dist. The result is relative to the surface point.
fn nm_gi_meet(side: vec3<f32>, ray: vec3<f32>, normal: vec3<f32>, dist: f32, radius: f32) -> vec3<f32> {
    let facing = dot(ray, normal);
    var t = radius;
    if (facing < -0.0001) { t = -dot(side, normal) / facing; }
    return side + ray * clamp(t, -min(dist, radius), radius);
}

// Light that arrives at pixel p from surfaces up to radius away, and in a the
// distance of p.
fn nm_gi_gather(p: vec2<i32>, radius: f32) -> vec4<f32> {
    let dist = nm_gi_texel(p).a;
    if (dist <= 0.0) { return vec4<f32>(0.0); }
    if (radius <= 0.0) { return vec4<f32>(0.0, 0.0, 0.0, dist); }
    let size = vec2<f32>(nm_gi_size());
    let uv = nm_gi_uv(p);
    let origin = nm_gi_origin(uv);
    let ray = nm_gi_ray(uv);
    let view = -ray;
    let normal = nm_gi_normal(p);
    let order = nm_gi_order(p);
    let offset = (vec3<f32>(vec3<i32>(order, (order * 5 + 3) & 15, (order * 11 + 6) & 15)) + 0.5) / 16.0;

    // One slice through the view ray, at a different angle around it for each
    // pixel. On the guide a slice is a straight line, at an angle of its own.
    let cell = 4.0 / size;
    var east = nm_gi_between(uv - vec2<f32>(cell.x, 0.0), uv + vec2<f32>(cell.x, 0.0), dist);
    let north = nm_gi_between(uv - vec2<f32>(0.0, cell.y), uv + vec2<f32>(0.0, cell.y), dist);
    east -= view * dot(east, view);
    let wide = length(east);
    if (!(wide > 0.0)) { return vec4<f32>(0.0, 0.0, 0.0, dist); }
    let x_axis = east / wide;
    var y_axis = cross(view, x_axis);
    var high = dot(north, y_axis);
    if (high < 0.0) {
        // The guide is mirrored.
        y_axis = -y_axis;
        high = -high;
    }
    if (!(high > 0.0)) { return vec4<f32>(0.0, 0.0, 0.0, dist); }
    let turn = NM_GI_PI * offset.x;
    let right = x_axis * cos(turn) + y_axis * sin(turn);
    var line = vec2<f32>((cos(turn) * high - sin(turn) * dot(north, x_axis)) / wide, sin(turn));
    let stretch = max(abs(line.x), abs(line.y));
    line /= stretch;
    let line_length = length(line);
    let pixel = line / (line_length * size);
    let axis = cross(right, view);
    let flat_normal = normal - axis * dot(normal, axis);
    let share = length(flat_normal);
    if (share < 0.0001) { return vec4<f32>(0.0, 0.0, 0.0, dist); }
    let lean = atan2(dot(flat_normal, right), dot(flat_normal, view));
    let reach = radius * (8.0 * stretch * line_length / high);

    var light = vec3<f32>(0.0);
    var blocked = 0u;
    for (var side = 0; side < 2; side++) {
        let sign_side = select(-1.0, 1.0, side == 0);
        let toward = right * sign_side;
        let n = lean * sign_side;
        let top = clamp(0.5 * NM_GI_PI + n, 0.0, NM_GI_PI);
        let way = pixel * sign_side;
        // Stop at the edge of the guide, so that no step is wasted outside it.
        let room = select(1.0 - uv, uv, way < vec2<f32>(0.0)) / max(abs(way), vec2<f32>(0.000000001));
        let span = min(reach, min(room.x, room.y) - 1.0);
        if (span <= 0.0) { continue; }
        let near_uv = uv + way;
        var near_origin = nm_gi_origin(near_uv);
        var near_ray = nm_gi_ray(near_uv);
        for (var i = 0; i < NM_GI_STEPS; i++) {
            let at = (f32(i) + offset.y) / f32(NM_GI_STEPS);
            let end = (f32(i) + 1.0) / f32(NM_GI_STEPS);
            let far_uv = uv + way * (end * end * span + 1.0);
            let far_origin = nm_gi_origin(far_uv);
            let far_ray = nm_gi_ray(far_uv);
            let a_origin = near_origin;
            let a_ray = near_ray;
            near_origin = far_origin;
            near_ray = far_ray;

            let q = vec2<i32>(clamp((uv + way * (at * at * span + 1.0)) * size, vec2<f32>(0.0), size - 1.0));
            let texel = nm_gi_texel(q);
            if (texel.a <= 0.0) { continue; }
            let q_uv = nm_gi_uv(q);
            let q_ray = nm_gi_ray(q_uv);
            let q_origin = nm_gi_origin(q_uv);
            let gap = nm_gi_across(origin, ray, q_origin, q_ray, dist) + q_ray * (texel.a - dist);
            let share_of_radius = gap / radius;
            if (dot(share_of_radius, share_of_radius) > 1.0) { continue; }
            let q_normal = nm_gi_normal(q);

            // The patch of surface from the last step's end to this one's.
            let a_side = nm_gi_across(q_origin, q_ray, a_origin, a_ray, texel.a);
            let b_side = nm_gi_across(q_origin, q_ray, far_origin, far_ray, texel.a);
            let a = nm_gi_angle(gap + nm_gi_meet(a_side, a_ray, q_normal, texel.a, radius), view, toward);
            let b = nm_gi_angle(gap + nm_gi_meet(b_side, far_ray, q_normal, texel.a, radius), view, toward);
            let lo = min(min(a, b), top);
            let hi = min(max(a, b), top);
            let back = min(max(hi, nm_gi_angle(gap + q_ray * (radius * NM_GI_THICKNESS), view, toward)), top);
            let sector = (sign_side * vec3<f32>(lo, hi, back) - lean + 0.5 * NM_GI_PI) * (32.0 / NM_GI_PI) + offset.z;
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
            if (seen != 0u && dot(q_normal, gap) < 0.0) {
                let per_sector = (nm_gi_arc(hi, n) - nm_gi_arc(lo, n)) / abs(sector.y - sector.x);
                light += texel.rgb * max(per_sector * nm_gi_count(seen), 0.0);
            }
            blocked |= whole;
        }
    }
    return vec4<f32>(light * share, dist);
}

// How far apart two surfaces can be and still share light: a few guide pixels.
fn nm_gi_near(uv: vec2<f32>, dist: f32) -> f32 {
    let up = vec2<f32>(0.0, 0.5 / f32(nm_gi_size().y));
    return max(6.0 * length(nm_gi_between(uv - up, uv + up, dist)), 1e-30);
}

// How well light at guide pixel p stands for a surface at uv: 1 on the same plane.
fn nm_gi_match(p: vec2<i32>, p_dist: f32, uv: vec2<f32>, dist: f32, normal: vec3<f32>, near: f32) -> f32 {
    if (p_dist <= 0.0) { return 0.0; }
    let p_uv = nm_gi_uv(p);
    let apart = abs(dot(normal, nm_gi_between(uv, p_uv, dist) + nm_gi_ray(p_uv) * (p_dist - dist)));
    var turn = max(dot(normal, nm_gi_normal(p)), 0.0);
    turn *= turn;
    turn *= turn;
    return exp(-apart / near) * turn * turn;
}

// Averages a four by four block with spacing 1, which holds every order of the
// gather, and nine wider taps with spacing 4.
fn nm_gi_filter(p: vec2<i32>, spacing: i32) -> vec4<f32> {
    let center = nm_gi_texel(p);
    if (center.a <= 0.0) { return vec4<f32>(0.0); }
    let last = nm_gi_size() - 1;
    let uv = nm_gi_uv(p);
    let normal = nm_gi_normal(p);
    let near = nm_gi_near(uv, center.a);
    let end = select(1, 2, spacing == 1);
    var sum = vec4<f32>(0.0);
    for (var y = -1; y <= end; y++) {
        for (var x = -1; x <= end; x++) {
            let q = p + vec2<i32>(x, y) * spacing;
            if (q.x < 0 || q.y < 0 || q.x > last.x || q.y > last.y) { continue; }
            let texel = nm_gi_texel(q);
            sum += vec4<f32>(texel.rgb, 1.0) * nm_gi_match(q, texel.a, uv, center.a, normal, near);
        }
    }
    if (sum.a > 0.0001) { return vec4<f32>(sum.rgb / sum.a, center.a); }
    return center;
}

// Light for a surface that the output sees at uv of the guide, at distance dist.
fn nm_gi_upsample(uv: vec2<f32>, dist: f32, normal: vec3<f32>) -> vec3<f32> {
    let last = nm_gi_size() - 1;
    let at = uv * vec2<f32>(nm_gi_size()) - 0.5;
    let corner = vec2<i32>(floor(at));
    let part = at - vec2<f32>(corner);
    let near = nm_gi_near(uv, dist);
    var sum = vec4<f32>(0.0);
    for (var y = 0; y < 2; y++) {
        for (var x = 0; x < 2; x++) {
            let q = clamp(corner + vec2<i32>(x, y), vec2<i32>(0), last);
            let texel = nm_gi_texel(q);
            let nearness = select(part.x, 1.0 - part.x, x == 0) * select(part.y, 1.0 - part.y, y == 0) + 0.001;
            // The small floor keeps a value where no neighbour matches.
            var weight = 0.0;
            if (texel.a > 0.0) { weight = nearness * (nm_gi_match(q, texel.a, uv, dist, normal, near) + 0.00001); }
            sum += vec4<f32>(texel.rgb, 1.0) * weight;
        }
    }
    if (sum.a > 0.0) { return sum.rgb / sum.a; }
    return vec3<f32>(0.0);
}
