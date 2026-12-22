// Screen-space gather, filter and upsampling of bounced diffuse light (GLSL ES 3.00).
// Shared module shared/gi.glsl. Contains no version directive.
//
// The including shader defines these functions before the #include line. They
// describe a guide: one perspective or orthographic image of the scene, usually
// smaller than the output.
//   ivec2 nm_gi_size()           the guide's size in pixels
//   vec4 nm_gi_texel(ivec2 p)    rgb: light at pixel p. a: depth of the surface
//                                along the view axis, or 0 for no surface
//   vec3 nm_gi_normal(ivec2 p)   unit surface normal at pixel p
//   vec3 nm_gi_forward()         the view axis, with length 1
//   vec3 nm_gi_right()           from the middle of the guide to its right edge and
//   vec3 nm_gi_up()              to its upper edge, at depth 1 in a perspective view
//   bool nm_gi_parallel()        whether the view is orthographic
// Pixel rows and uv count from the bottom left. The including shader also declares
// precision highp float.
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

const float NM_GI_PI = 3.141592653589793;
const int NM_GI_STEPS = 6;
// How far a surface reaches behind what the view shows, as a share of the radius.
const float NM_GI_THICKNESS = 0.02;

// A pixel centre or a uv, from -1 to 1 across the guide.
vec2 nm_gi_at(ivec2 p) {
    return (vec2(p) * 2.0 + 1.0) / vec2(nm_gi_size()) - 1.0;
}

// Each value from 0 to 15 occurs once in every four by four block of pixels.
int nm_gi_order(ivec2 p) {
    int a = p.x ^ p.y;
    int b = p.y;
    return ((a & 1) << 3) | ((b & 1) << 2) | (a & 2) | ((b & 2) >> 1);
}

// Each value from 0 to 8 belongs to one such block in every three by three. The
// two passes of the filter together cover each pair of values once.
int nm_gi_block(ivec2 p) {
    return ((p.x >> 2) % 3) * 3 + (p.y >> 2) % 3;
}

// The sectors that a span covers, out of 32 in a half circle. Both ends carry the
// pixel's own offset of 0 to 1, so the count is right on average, and spans that
// share an end share no sector.
highp uint nm_gi_span(float lo, float hi) {
    float first = clamp(floor(lo), 0.0, 32.0);
    float count = clamp(floor(hi), 0.0, 32.0) - first;
    if (count < 0.5) return 0u;
    highp uint mask = count > 31.5 ? 0xffffffffu : (1u << uint(count)) - 1u;
    return mask << uint(first);
}

float nm_gi_count(highp uint sectors) {
    highp uint v = sectors - ((sectors >> 1u) & 0x55555555u);
    v = (v & 0x33333333u) + ((v >> 2u) & 0x33333333u);
    return float((((v + (v >> 4u)) & 0x0f0f0f0fu) * 0x01010101u) >> 24u);
}

// The cosine, the sine and the angle of v from the direction to the camera. A
// point on the other side of the view ray counts as on the ray.
vec3 nm_gi_turn(vec2 v) {
    v.x = max(v.x, 0.0);
    v *= inversesqrt(max(dot(v, v), 1e-30));
    float x = min(abs(v.y), 1.0);
    // The arc cosine to within 0.0001.
    float angle = sqrt(1.0 - x) * (1.5707288 + (-0.2121144 + (0.0742610 - 0.0187293 * x) * x) * x);
    return vec3(v.y, v.x, v.y < 0.0 ? NM_GI_PI - angle : angle);
}

// Integral of cos(angle - n) sin(angle): the cosine at the surface times the
// width of the slice. lean holds the sine and the cosine of n.
float nm_gi_arc(vec3 turn, vec2 lean) {
    return 0.5 * turn.z * lean.x - 0.25 * ((2.0 * turn.x * turn.x - 1.0) * lean.y + 2.0 * turn.x * turn.y * lean.x);
}

// From a surface point to where the view ray that passes at side meets the plane of
// the surface, or as far along that ray as light can come from. ray is its change
// for one unit of depth, and face the normal of the surface. The point can lie
// beside the plane of the slice. beside is how much that moves the surface there.
vec2 nm_gi_meet(vec2 side, vec2 ray, vec2 face, float beside, float back, float reach) {
    float facing = dot(ray, face);
    float t = facing < -0.0001 ? (beside - dot(side, face)) / facing : reach;
    return side + ray * clamp(t, -back, reach);
}

// Light that arrives at pixel p from surfaces up to radius away, and in a the
// depth of p.
vec4 nm_gi_gather(ivec2 p, float radius) {
    float depth = nm_gi_texel(p).a;
    if (depth <= 0.0) return vec4(0.0);
    vec4 dark = vec4(0.0, 0.0, 0.0, depth);
    if (radius <= 0.0) return dark;
    bool parallel = nm_gi_parallel();
    vec2 size = vec2(nm_gi_size());
    vec3 right = nm_gi_right();
    vec3 up = nm_gi_up();
    vec2 at = nm_gi_at(p);
    vec3 ray = nm_gi_forward();
    if (!parallel) ray += right * at.x + up * at.y;
    float ray_length = length(ray);
    vec3 view = -ray / ray_length;
    int order = nm_gi_order(p);
    int block = nm_gi_block(p);
    vec3 offset = (vec3(order, (order * 5 + 3) & 15, (order * 11 + 6) & 15) +
        (vec3(block, (block * 2 + 5) % 9, (block * 4 + 7) % 9) + 0.5) / 9.0) / 16.0;

    // One slice through the view ray, at a different angle around it for each
    // pixel. On the guide a slice is a straight line, at an angle of its own.
    vec2 lift = vec2(dot(right, view), dot(up, view));
    vec3 x_axis = right - view * lift.x;
    vec3 north = up - view * lift.y;
    float wide = length(x_axis);
    if (!(wide > 0.0)) return dark;
    x_axis /= wide;
    vec3 y_axis = cross(view, x_axis);
    float high = dot(north, y_axis);
    if (high < 0.0) {
        // The guide is mirrored.
        y_axis = -y_axis;
        high = -high;
    }
    if (!(high > 0.0)) return dark;
    float turn = NM_GI_PI * offset.x;
    vec3 across = x_axis * cos(turn) + y_axis * sin(turn);
    vec2 line = vec2((cos(turn) * high - sin(turn) * dot(north, x_axis)) / wide, sin(turn)) * size;
    float stretch = max(abs(line.x), abs(line.y));
    line /= stretch;
    float line_length = length(line);
    vec2 pixel = line / line_length;
    // How far one pixel along the line leads, at depth 1 in a perspective view.
    vec2 rise = vec2(2.0 * high / (stretch * line_length), dot(lift, pixel * 2.0 / size));
    vec3 out_axis = cross(across, view);
    vec2 spread = vec2(dot(right, across), dot(up, across));
    vec2 aside = vec2(dot(right, out_axis), dot(up, out_axis));

    vec3 normal = nm_gi_normal(p);
    vec2 lean = vec2(dot(normal, across), dot(normal, view));
    float share = length(lean);
    if (share < 0.0001) return dark;
    lean /= share;
    float tilt = atan(lean.x, lean.y);
    vec2 here = vec2(p) + 0.5;
    float reach = radius / (rise.x * (parallel ? 1.0 : depth));
    float deep = radius / ray_length;

    vec3 light = vec3(0.0);
    highp uint blocked = 0u;
    for (int side = 0; side < 2; side++) {
        float sign_side = side == 0 ? 1.0 : -1.0;
        vec2 way = pixel * sign_side;
        // Stop at the edge of the guide, so that no step is wasted outside it.
        vec2 room = vec2(way.x < 0.0 ? here.x : size.x - here.x, way.y < 0.0 ? here.y : size.y - here.y) / max(abs(way), vec2(0.000000001));
        float span = min(reach, min(room.x, room.y) - 1.0);
        if (span <= 0.0) continue;
        vec2 gain = vec2(rise.x, rise.y * sign_side);
        vec2 slope = vec2(lean.x * sign_side, lean.y);
        // Nothing behind the surface's own horizon gives it light.
        float top = clamp(0.5 * NM_GI_PI + tilt * sign_side, 0.0, NM_GI_PI);
        float top_arc = nm_gi_arc(vec3(cos(top), sin(top), top), slope);
        float far_step = 1.0;
        for (int i = 0; i < NM_GI_STEPS; i++) {
            float middle = (float(i) + offset.y) / float(NM_GI_STEPS);
            float end = (float(i) + 1.0) / float(NM_GI_STEPS);
            float near_step = far_step;
            far_step = end * end * span + 1.0;
            ivec2 q = ivec2(clamp(here + way * (middle * middle * span + 1.0), vec2(0.0), size - 1.0));
            vec4 texel = nm_gi_texel(q);
            if (texel.a <= 0.0) continue;
            float scale = parallel ? 1.0 : texel.a;
            vec2 apart = nm_gi_at(q) - at;
            vec2 q_fan = vec2(dot(apart, spread) * sign_side, dot(apart, lift));
            vec2 q_side = q_fan * scale;
            vec2 gap = q_side + vec2(0.0, ray_length * (depth - texel.a));
            // How far the sample lies beside the plane of the slice.
            float off = dot(apart, aside) * scale;
            vec3 share_of_radius = vec3(gap, off) / radius;
            if (dot(share_of_radius, share_of_radius) > 1.0) continue;
            vec3 q_normal = nm_gi_normal(q);
            vec2 face = vec2(dot(q_normal, across) * sign_side, dot(q_normal, view));

            // The patch of surface from the last step's end to this one's.
            vec2 fan = parallel ? vec2(0.0) : gain;
            vec2 axis = vec2(0.0, -ray_length);
            float beside = off * dot(q_normal, out_axis);
            float back = parallel ? deep : min(texel.a, deep);
            vec3 a = nm_gi_turn(gap + nm_gi_meet(gain * (near_step * scale) - q_side, axis + fan * near_step, face, beside, back, deep));
            vec3 b = nm_gi_turn(gap + nm_gi_meet(gain * (far_step * scale) - q_side, axis + fan * far_step, face, beside, back, deep));
            vec3 lo = a.z < b.z ? a : b;
            vec3 hi = a.z < b.z ? b : a;
            float behind = max(hi.z, nm_gi_turn(gap + (parallel ? axis : axis + q_fan) * (deep * NM_GI_THICKNESS)).z);
            vec3 sector = (sign_side * min(vec3(lo.z, hi.z, behind), vec3(top)) - tilt + 0.5 * NM_GI_PI) * (32.0 / NM_GI_PI) + offset.z;
            highp uint front = side == 0 ? nm_gi_span(sector.x, sector.y) : nm_gi_span(sector.y, sector.x);
            highp uint whole = side == 0 ? nm_gi_span(sector.x, sector.z) : nm_gi_span(sector.z, sector.x);
            highp uint seen = front & ~blocked;
            if (seen != 0u && dot(face, gap) + beside < 0.0) {
                float lo_arc = lo.z < top ? nm_gi_arc(lo, slope) : top_arc;
                float hi_arc = hi.z < top ? nm_gi_arc(hi, slope) : top_arc;
                light += texel.rgb * max((hi_arc - lo_arc) / abs(sector.y - sector.x) * nm_gi_count(seen), 0.0);
            }
            blocked |= whole;
        }
    }
    return vec4(light * share, depth);
}

// A surface on the guide's view, in the form that nm_gi_match compares with: the
// change of the distance from its plane across the guide, the same for one unit of
// depth, and how far apart two surfaces can be and still share light.
vec4 nm_gi_plane(vec2 at, float depth, vec3 normal) {
    vec2 slope = vec2(dot(normal, nm_gi_right()), dot(normal, nm_gi_up()));
    float facing = dot(normal, nm_gi_forward());
    // A few guide pixels.
    float near = 12.0 * length(nm_gi_up()) / float(nm_gi_size().y);
    if (nm_gi_parallel()) return vec4(slope, facing, max(near, 1e-30));
    return vec4(slope, facing + dot(slope, at), max(near * depth, 1e-30));
}

// How well light at guide pixel p stands for that surface: 1 on the same plane.
float nm_gi_match(ivec2 p, float p_depth, vec2 at, float depth, vec3 normal, vec4 plane) {
    if (p_depth <= 0.0) return 0.0;
    float aside = dot(plane.xy, nm_gi_at(p) - at);
    float apart = nm_gi_parallel() ? aside + (p_depth - depth) * plane.z : aside * depth + (p_depth - depth) * (plane.z + aside);
    float turn = max(dot(normal, nm_gi_normal(p)), 0.0);
    turn *= turn;
    turn *= turn;
    return exp(-abs(apart) / plane.w) * turn * turn;
}

// Averages a four by four block with spacing 1, which holds every order of the
// gather, and nine wider taps with spacing 4.
vec4 nm_gi_filter(ivec2 p, int spacing) {
    vec4 center = nm_gi_texel(p);
    if (center.a <= 0.0) return vec4(0.0);
    ivec2 last = nm_gi_size() - 1;
    vec2 at = nm_gi_at(p);
    vec3 normal = nm_gi_normal(p);
    vec4 plane = nm_gi_plane(at, center.a, normal);
    int end = spacing == 1 ? 2 : 1;
    vec4 sum = vec4(0.0);
    for (int y = -1; y <= end; y++) {
        for (int x = -1; x <= end; x++) {
            ivec2 q = p + ivec2(x, y) * spacing;
            if (q.x < 0 || q.y < 0 || q.x > last.x || q.y > last.y) continue;
            vec4 texel = nm_gi_texel(q);
            sum += vec4(texel.rgb, 1.0) * nm_gi_match(q, texel.a, at, center.a, normal, plane);
        }
    }
    return sum.a > 0.0001 ? vec4(sum.rgb / sum.a, center.a) : center;
}

// Light for a surface that the output sees at uv of the guide and at this depth.
vec3 nm_gi_upsample(vec2 uv, float depth, vec3 normal) {
    ivec2 last = nm_gi_size() - 1;
    vec2 place = uv * vec2(nm_gi_size()) - 0.5;
    ivec2 corner = ivec2(floor(place));
    vec2 part = place - vec2(corner);
    vec2 at = uv * 2.0 - 1.0;
    vec4 plane = nm_gi_plane(at, depth, normal);
    vec4 sum = vec4(0.0);
    for (int y = 0; y < 2; y++) {
        for (int x = 0; x < 2; x++) {
            ivec2 q = clamp(corner + ivec2(x, y), ivec2(0), last);
            vec4 texel = nm_gi_texel(q);
            float nearness = (x == 0 ? 1.0 - part.x : part.x) * (y == 0 ? 1.0 - part.y : part.y) + 0.001;
            // The small floor keeps a value where no neighbour matches.
            float weight = texel.a > 0.0 ? nearness * (nm_gi_match(q, texel.a, at, depth, normal, plane) + 0.00001) : 0.0;
            sum += vec4(texel.rgb, 1.0) * weight;
        }
    }
    return sum.a > 0.0 ? sum.rgb / sum.a : vec3(0.0);
}
