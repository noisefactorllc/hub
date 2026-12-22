// Screen-space gather, filter and upsampling of bounced diffuse light (GLSL ES 3.00).
// Shared module shared/gi.glsl. Contains no version directive.
//
// The including shader defines these functions before the #include line. They
// describe a guide: one image of the scene, usually smaller than the output.
//   ivec2 nm_gi_size()           the guide's size in pixels
//   vec4 nm_gi_texel(ivec2 p)    rgb: light at pixel p. a: distance to the
//                                surface along the view ray, or 0 for no surface
//   vec3 nm_gi_normal(ivec2 p)   unit surface normal at pixel p
//   vec3 nm_gi_origin(vec2 uv)   where the view ray through uv starts
//   vec3 nm_gi_ray(vec2 uv)      its unit direction
// Pixel rows and uv count from the bottom left. Positions are relative to any
// one fixed point, such as the camera. The including shader also declares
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

const float NM_GI_PI = 3.141592653589793;
const int NM_GI_STEPS = 8;
// How far a surface reaches behind what the view shows, as a share of the radius.
const float NM_GI_THICKNESS = 0.02;

// From one view ray to another, at the same distance along both. The distance
// alone adds nothing, so a faraway orthographic camera loses no precision.
vec3 nm_gi_across(vec3 from_origin, vec3 from_ray, vec3 to_origin, vec3 to_ray, float dist) {
    return (to_origin - from_origin) + (to_ray - from_ray) * dist;
}

vec3 nm_gi_between(vec2 from, vec2 to, float dist) {
    return nm_gi_across(nm_gi_origin(from), nm_gi_ray(from), nm_gi_origin(to), nm_gi_ray(to), dist);
}

vec2 nm_gi_uv(ivec2 p) {
    return (vec2(p) + 0.5) / vec2(nm_gi_size());
}

// Each value from 0 to 15 occurs once in every four by four block of pixels.
int nm_gi_order(ivec2 p) {
    int a = p.x ^ p.y;
    int b = p.y;
    return ((a & 1) << 3) | ((b & 1) << 2) | (a & 2) | ((b & 2) >> 1);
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

// Integral of cos(angle - n) sin(angle): the cosine at the surface times the
// width of the slice.
float nm_gi_arc(float angle, float n) {
    return 0.5 * angle * sin(n) - 0.25 * cos(2.0 * angle - n);
}

// The angle from the view direction to v, on the side of the slice that side faces.
float nm_gi_angle(vec3 v, vec3 view, vec3 side) {
    return atan(max(dot(v, side), 0.0), dot(v, view));
}

// Where a view ray meets the plane of a surface point, or as far along the ray as
// light can come from. side leads from the surface point to the ray, at the same
// distance dist. The result is relative to the surface point.
vec3 nm_gi_meet(vec3 side, vec3 ray, vec3 normal, float dist, float radius) {
    float facing = dot(ray, normal);
    float t = facing < -0.0001 ? -dot(side, normal) / facing : radius;
    return side + ray * clamp(t, -min(dist, radius), radius);
}

// Light that arrives at pixel p from surfaces up to radius away, and in a the
// distance of p.
vec4 nm_gi_gather(ivec2 p, float radius) {
    float dist = nm_gi_texel(p).a;
    if (dist <= 0.0) return vec4(0.0);
    if (radius <= 0.0) return vec4(0.0, 0.0, 0.0, dist);
    vec2 size = vec2(nm_gi_size());
    vec2 uv = nm_gi_uv(p);
    vec3 origin = nm_gi_origin(uv);
    vec3 ray = nm_gi_ray(uv);
    vec3 view = -ray;
    vec3 normal = nm_gi_normal(p);
    int order = nm_gi_order(p);
    vec3 offset = (vec3(order, (order * 5 + 3) & 15, (order * 11 + 6) & 15) + 0.5) / 16.0;

    // One slice through the view ray, at a different angle around it for each
    // pixel. On the guide a slice is a straight line, at an angle of its own.
    vec2 cell = 4.0 / size;
    vec3 east = nm_gi_between(uv - vec2(cell.x, 0.0), uv + vec2(cell.x, 0.0), dist);
    vec3 north = nm_gi_between(uv - vec2(0.0, cell.y), uv + vec2(0.0, cell.y), dist);
    east -= view * dot(east, view);
    float wide = length(east);
    if (!(wide > 0.0)) return vec4(0.0, 0.0, 0.0, dist);
    vec3 x_axis = east / wide;
    vec3 y_axis = cross(view, x_axis);
    float high = dot(north, y_axis);
    if (high < 0.0) {
        // The guide is mirrored.
        y_axis = -y_axis;
        high = -high;
    }
    if (!(high > 0.0)) return vec4(0.0, 0.0, 0.0, dist);
    float turn = NM_GI_PI * offset.x;
    vec3 right = x_axis * cos(turn) + y_axis * sin(turn);
    vec2 line = vec2((cos(turn) * high - sin(turn) * dot(north, x_axis)) / wide, sin(turn));
    float stretch = max(abs(line.x), abs(line.y));
    line /= stretch;
    float line_length = length(line);
    vec2 pixel = line / (line_length * size);
    vec3 axis = cross(right, view);
    vec3 flat_normal = normal - axis * dot(normal, axis);
    float share = length(flat_normal);
    if (share < 0.0001) return vec4(0.0, 0.0, 0.0, dist);
    float lean = atan(dot(flat_normal, right), dot(flat_normal, view));
    float reach = radius * (8.0 * stretch * line_length / high);

    vec3 light = vec3(0.0);
    highp uint blocked = 0u;
    for (int side = 0; side < 2; side++) {
        float sign_side = side == 0 ? 1.0 : -1.0;
        vec3 toward = right * sign_side;
        float n = lean * sign_side;
        float top = clamp(0.5 * NM_GI_PI + n, 0.0, NM_GI_PI);
        vec2 way = pixel * sign_side;
        // Stop at the edge of the guide, so that no step is wasted outside it.
        vec2 room = vec2(way.x < 0.0 ? uv.x : 1.0 - uv.x, way.y < 0.0 ? uv.y : 1.0 - uv.y) / max(abs(way), vec2(0.000000001));
        float span = min(reach, min(room.x, room.y) - 1.0);
        if (span <= 0.0) continue;
        vec2 near_uv = uv + way;
        vec3 near_origin = nm_gi_origin(near_uv);
        vec3 near_ray = nm_gi_ray(near_uv);
        for (int i = 0; i < NM_GI_STEPS; i++) {
            float at = (float(i) + offset.y) / float(NM_GI_STEPS);
            float end = (float(i) + 1.0) / float(NM_GI_STEPS);
            vec2 far_uv = uv + way * (end * end * span + 1.0);
            vec3 far_origin = nm_gi_origin(far_uv);
            vec3 far_ray = nm_gi_ray(far_uv);
            vec3 a_origin = near_origin;
            vec3 a_ray = near_ray;
            near_origin = far_origin;
            near_ray = far_ray;

            ivec2 q = ivec2(clamp((uv + way * (at * at * span + 1.0)) * size, vec2(0.0), size - 1.0));
            vec4 texel = nm_gi_texel(q);
            if (texel.a <= 0.0) continue;
            vec2 q_uv = nm_gi_uv(q);
            vec3 q_ray = nm_gi_ray(q_uv);
            vec3 q_origin = nm_gi_origin(q_uv);
            vec3 gap = nm_gi_across(origin, ray, q_origin, q_ray, dist) + q_ray * (texel.a - dist);
            vec3 share_of_radius = gap / radius;
            if (dot(share_of_radius, share_of_radius) > 1.0) continue;
            vec3 q_normal = nm_gi_normal(q);

            // The patch of surface from the last step's end to this one's.
            vec3 a_side = nm_gi_across(q_origin, q_ray, a_origin, a_ray, texel.a);
            vec3 b_side = nm_gi_across(q_origin, q_ray, far_origin, far_ray, texel.a);
            float a = nm_gi_angle(gap + nm_gi_meet(a_side, a_ray, q_normal, texel.a, radius), view, toward);
            float b = nm_gi_angle(gap + nm_gi_meet(b_side, far_ray, q_normal, texel.a, radius), view, toward);
            float lo = min(min(a, b), top);
            float hi = min(max(a, b), top);
            float back = min(max(hi, nm_gi_angle(gap + q_ray * (radius * NM_GI_THICKNESS), view, toward)), top);
            vec3 sector = (sign_side * vec3(lo, hi, back) - lean + 0.5 * NM_GI_PI) * (32.0 / NM_GI_PI) + offset.z;
            highp uint front = side == 0 ? nm_gi_span(sector.x, sector.y) : nm_gi_span(sector.y, sector.x);
            highp uint whole = side == 0 ? nm_gi_span(sector.x, sector.z) : nm_gi_span(sector.z, sector.x);
            highp uint seen = front & ~blocked;
            if (seen != 0u && dot(q_normal, gap) < 0.0) {
                float per_sector = (nm_gi_arc(hi, n) - nm_gi_arc(lo, n)) / abs(sector.y - sector.x);
                light += texel.rgb * max(per_sector * nm_gi_count(seen), 0.0);
            }
            blocked |= whole;
        }
    }
    return vec4(light * share, dist);
}

// How far apart two surfaces can be and still share light: a few guide pixels.
float nm_gi_near(vec2 uv, float dist) {
    vec2 up = vec2(0.0, 0.5 / float(nm_gi_size().y));
    return max(6.0 * length(nm_gi_between(uv - up, uv + up, dist)), 1e-30);
}

// How well light at guide pixel p stands for a surface at uv: 1 on the same plane.
float nm_gi_match(ivec2 p, float p_dist, vec2 uv, float dist, vec3 normal, float near) {
    if (p_dist <= 0.0) return 0.0;
    vec2 p_uv = nm_gi_uv(p);
    float apart = abs(dot(normal, nm_gi_between(uv, p_uv, dist) + nm_gi_ray(p_uv) * (p_dist - dist)));
    float turn = max(dot(normal, nm_gi_normal(p)), 0.0);
    turn *= turn;
    turn *= turn;
    return exp(-apart / near) * turn * turn;
}

// Averages a four by four block with spacing 1, which holds every order of the
// gather, and nine wider taps with spacing 4.
vec4 nm_gi_filter(ivec2 p, int spacing) {
    vec4 center = nm_gi_texel(p);
    if (center.a <= 0.0) return vec4(0.0);
    ivec2 last = nm_gi_size() - 1;
    vec2 uv = nm_gi_uv(p);
    vec3 normal = nm_gi_normal(p);
    float near = nm_gi_near(uv, center.a);
    int end = spacing == 1 ? 2 : 1;
    vec4 sum = vec4(0.0);
    for (int y = -1; y <= end; y++) {
        for (int x = -1; x <= end; x++) {
            ivec2 q = p + ivec2(x, y) * spacing;
            if (q.x < 0 || q.y < 0 || q.x > last.x || q.y > last.y) continue;
            vec4 texel = nm_gi_texel(q);
            sum += vec4(texel.rgb, 1.0) * nm_gi_match(q, texel.a, uv, center.a, normal, near);
        }
    }
    return sum.a > 0.0001 ? vec4(sum.rgb / sum.a, center.a) : center;
}

// Light for a surface that the output sees at uv of the guide, at distance dist.
vec3 nm_gi_upsample(vec2 uv, float dist, vec3 normal) {
    ivec2 last = nm_gi_size() - 1;
    vec2 at = uv * vec2(nm_gi_size()) - 0.5;
    ivec2 corner = ivec2(floor(at));
    vec2 part = at - vec2(corner);
    float near = nm_gi_near(uv, dist);
    vec4 sum = vec4(0.0);
    for (int y = 0; y < 2; y++) {
        for (int x = 0; x < 2; x++) {
            ivec2 q = clamp(corner + ivec2(x, y), ivec2(0), last);
            vec4 texel = nm_gi_texel(q);
            float nearness = (x == 0 ? 1.0 - part.x : part.x) * (y == 0 ? 1.0 - part.y : part.y) + 0.001;
            // The small floor keeps a value where no neighbour matches.
            float weight = texel.a > 0.0 ? nearness * (nm_gi_match(q, texel.a, uv, dist, normal, near) + 0.00001) : 0.0;
            sum += vec4(texel.rgb, 1.0) * weight;
        }
    }
    return sum.a > 0.0 ? sum.rgb / sum.a : vec3(0.0);
}
