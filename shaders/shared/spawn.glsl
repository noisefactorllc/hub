// Shared normalized starting positions. Include shared/hash first.
struct NmSpawn {
    int mode;
    float scale;
    float spread;
    int count;
    float rotation;
    vec3 offset;
    float jitter;
    uint seed;
};

const float NM_SPAWN_TAU = 6.28318530718;

vec3 nm_spawn_draw(uint key) {
    return vec3(nm_rand_f32(key, 0u), nm_rand_f32(key, 1u), nm_rand_f32(key, 2u));
}

vec2 nm_spawn_rotate(vec2 p, float degrees) {
    float a = degrees * (NM_SPAWN_TAU / 360.0);
    return vec2(dot(p, vec2(cos(a), -sin(a))), dot(p, vec2(sin(a), cos(a))));
}

float nm_spawn_angle(NmSpawn s) {
    if (s.mode == 2 || s.mode == 3 || s.mode == 4) { return 0.0; }
    return s.rotation;
}

vec2 nm_spawn_circle(float turns) {
    return vec2(cos(turns * NM_SPAWN_TAU), sin(turns * NM_SPAWN_TAU));
}

vec3 nm_spawn_direction(vec3 r, bool volume) {
    if (!volume) { return vec3(nm_spawn_circle(r.x), 0.0); }
    float z = r.y * 2.0 - 1.0;
    return vec3(nm_spawn_circle(r.x) * sqrt(max(0.0, 1.0 - z * z)), z);
}

vec3 nm_spawn_ball(vec3 r, bool volume) {
    float radius = sqrt(r.z);
    if (volume) { radius = pow(r.z, 1.0 / 3.0); }
    return nm_spawn_direction(r, volume) * radius;
}

vec3 nm_spawn_cluster(uint id, NmSpawn s, bool volume) {
    vec3 p = nm_spawn_draw(nm_rand_u32(s.seed, id + 101u)) * 2.0 - vec3(1.0);
    if (!volume) { p.z = 0.0; }
    return p * (1.0 - 0.55 * s.spread);
}

vec3 nm_spawn_ray(float id, float count, bool volume) {
    if (!volume) { return vec3(nm_spawn_circle(id / count), 0.0); }
    return nm_spawn_direction(vec3(id * 0.618033989, (id + 0.5) / count, 0.0), true);
}

// Preserve exact texel centers for planar height maps. Power-of-two pools
// split the slot bits evenly over the volume for local neighbor searches.
vec3 nm_spawn_lattice(uint slot, uint total, bool volume, vec3 within, float count) {
    uint nx = max(1u, uint(ceil(sqrt(float(total)))));
    uint ny = nx;
    uint nz = 1u;
    if (volume) {
        uint bits = 0u;
        for (uint n = total - 1u; n > 0u; n >>= 1u) { bits += 1u; }
        nx = 1u << ((bits + 2u) / 3u);
        ny = 1u << ((bits + 1u) / 3u);
        nz = max(1u, (total + nx * ny - 1u) / (nx * ny));
    }
    vec3 cell = vec3(float(slot % nx), float((slot / nx) % ny), float(slot / (nx * ny)));
    vec3 size = vec3(float(nx), float(ny), float(nz));
    vec3 p = (cell + within) / size;
    if (count != 5.0) {
        vec3 dims = vec3(count);
        p = (floor(p * dims) + vec3(0.5)) / dims;
    }
    return p;
}

// Keep the layout seed fixed while a new generation draws fresh samples.
vec3 nm_spawn_birth(uint slot, uint total, NmSpawn s, bool volume, uint drawSeed) {
    uint key = nm_hash_uvec2(uvec2(slot, drawSeed));
    vec3 r = nm_spawn_draw(key);
    if (s.mode == 0 || s.mode == 13) {
        if (volume) { return nm_spawn_lattice(slot, total, true, r, 5.0); }
        return r;
    }
    float n = float(max(s.count, 1));
    float id = floor(nm_rand_f32(key, 3u) * n);
    vec3 p = 2.0 * r - vec3(1.0);
    float w = s.spread;
    if (s.mode == 1) {
        p = 2.0 * nm_spawn_lattice(slot, total, volume, vec3(0.5), n) - vec3(1.0);
    } else if (s.mode == 2) {
        p = nm_spawn_ball(r, volume);
    } else if (s.mode == 3) {
        float radius = (id + 0.75 + p.z * 0.25 * w) / n;
        p = nm_spawn_direction(r, volume) * radius;
        if (volume && s.count == 1) {
            vec2 tube = nm_spawn_circle(r.y) * (0.25 * w * sqrt(r.z));
            p = vec3(nm_spawn_circle(r.x) * (0.75 + tube.x), tube.y);
        }
    } else if (s.mode == 4) {
        p = nm_spawn_cluster(uint(id), s, volume) + nm_spawn_ball(r, volume) * (0.55 * w);
    } else if (s.mode == 5) {
        float turns = 1.5 * r.x + id / n + p.y * (0.45 * w / n);
        p = vec3(nm_spawn_circle(turns) * r.x, p.x);
    } else if (s.mode == 6) {
        p.y = (2.0 * id + 1.0 + p.y * w) / n - 1.0;
    } else if (s.mode == 7 || s.mode == 8) {
        float axes = 2.0;
        if (volume) { axes = 3.0; }
        float axis = floor(nm_rand_f32(key, 4u) * axes);
        if (s.mode == 7) {
            p = vec3(p.x, p.yz * (0.32 * w));
        } else {
            p.x = (2.0 * step(0.5, nm_rand_f32(key, 5u)) - 1.0) * (1.0 - 0.5 * w * r.x);
        }
        if (axis == 1.0) { p = p.yxz; }
        if (axis == 2.0) { p = p.zyx; }
    } else if (s.mode == 9) {
        p = nm_spawn_ray(id, n, volume) * r.x + nm_spawn_ball(nm_spawn_draw(key ^ 833u), volume) * (0.18 * w);
    } else if (s.mode == 10) {
        p.y = 0.75 * sin(NM_SPAWN_TAU * n * r.x) + p.y * (0.25 * w);
    } else if (s.mode == 11) {
        vec3 cell = floor(r * n);
        if (!volume) { cell.z = 0.0; }
        if (fract((cell.x + cell.y + cell.z) * 0.5) > 0.0) {
            cell.x += 1.0;
            if (cell.x >= n) { cell.x -= 2.0; }
        }
        p = (cell + fract(r * n)) * (2.0 / n) - vec3(1.0);
    } else if (s.mode == 12) {
        vec3 corner = 2.0 * step(vec3(0.5), nm_spawn_draw(key ^ 567u)) - vec3(1.0);
        p = corner * (1.0 - 0.5 * w) + nm_spawn_ball(r, volume) * (0.5 * w);
    }
    vec3 jitter = (nm_spawn_draw(key ^ 1589u) - vec3(0.5)) * (0.4 * s.jitter);
    vec3 local = p + jitter;
    return fract(vec3(0.5) + s.offset + s.scale * vec3(nm_spawn_rotate(local.xy, nm_spawn_angle(s)), local.z));
}

vec2 nm_spawn_point_2d(uint slot, uint total, NmSpawn s) {
    return nm_spawn_birth(slot, total, s, false, s.seed).xy;
}

vec3 nm_spawn_point_3d(uint slot, uint total, NmSpawn s) {
    return nm_spawn_birth(slot, total, s, true, s.seed);
}

// Invert the point transform about the domain center. Keep thin structures
// at least a cell wide, including on coarse volume grids.
vec3 nm_spawn_local(vec3 uv, vec3 cellSize, NmSpawn s, bool volume) {
    vec3 p = fract(uv - s.offset) - vec3(0.5);
    p = vec3(nm_spawn_rotate(p.xy, -nm_spawn_angle(s)), p.z) / max(s.scale, 0.0001);
    if (s.jitter > 0.0) {
        uint key = nm_cell_hash3(ivec3(uv / cellSize), s.seed);
        p -= (nm_spawn_draw(key ^ 1589u) - vec3(0.5)) * (0.4 * s.jitter);
    }
    if (!volume) { p.z = 0.0; }
    return p;
}

float nm_spawn_shape(vec3 p, float pixel, NmSpawn s, bool volume) {
    float n = float(max(1, s.count));
    float w = s.spread;
    vec3 a = abs(p);
    float edge = max(max(a.x, a.y), a.z);
    float radius = length(p);
    if (edge > 1.0 + pixel) { return 0.0; }
    if (s.mode == 1) {
        vec3 d = fract((p + vec3(1.0)) * (0.5 * n)) - vec3(0.5);
        if (!volume) { d.z = 0.0; }
        float width = clamp(pixel * n / 2.2, 0.22, 0.375);
        if (min(min(d.x, d.y), d.z) < -width) { return 0.0; }
        if (max(max(d.x, d.y), d.z) >= width) { return 0.0; }
        return 1.0;
    }
    if (s.mode == 2) { return step(radius, 1.0); }
    if (s.mode == 3) {
        if (volume && s.count == 1) {
            return step(length(vec2(length(p.xy) - 0.75, p.z)), max(pixel, 0.25 * w));
        }
        return step(abs(fract(radius * n) - 0.75), max(pixel * n, 0.25 * w)) * step(radius, 1.0);
    }
    if (s.mode == 4 || s.mode == 9) {
        for (int i = 0; i < s.count; i++) {
            if (s.mode == 4) {
                if (distance(p, nm_spawn_cluster(uint(i), s, volume)) <= max(pixel, 0.55 * w)) { return 1.0; }
            } else {
                vec3 ray = nm_spawn_ray(float(i), n, volume);
                if (distance(p, ray * clamp(dot(ray, p), 0.0, 1.0)) <= max(pixel, 0.18 * w)) { return 1.0; }
            }
        }
        return 0.0;
    }
    if (s.mode == 5) {
        float r = length(p.xy);
        float t = r;
        if (volume) { t = p.z * 0.5 + 0.5; }
        float phase = atan(p.y, p.x + 0.0000001) / NM_SPAWN_TAU - 1.5 * t;
        float arm = abs(fract(phase * n + 0.5) - 0.5);
        float ribbon = step(arm, max(0.45 * w, min(0.24, pixel * n * 1.5)));
        if (volume) { ribbon *= step(abs(r - t), max(pixel, 0.12 * w)); }
        return ribbon * step(r, 1.0);
    }
    if (s.mode == 6) {
        return step(abs(fract((p.y + 1.0) * 0.5 * n) - 0.5), max(0.5 * w, pixel * n * 0.5));
    }
    if (s.mode == 7) {
        return step(min(max(a.x, a.y), max(min(a.x, a.y), a.z)), max(pixel, 0.32 * w));
    }
    if (s.mode == 8) { return step(1.0 - max(pixel, 0.5 * w), edge); }
    if (s.mode == 10) {
        float y = 0.75 * sin(NM_SPAWN_TAU * n * (0.5 + 0.5 * p.x));
        return step(abs(p.y - y), max(pixel, 0.25 * w));
    }
    if (s.mode == 11) {
        vec3 cell = floor((p + vec3(1.0)) * (0.5 * n));
        if (!volume) { cell.z = 0.0; }
        return 1.0 - 2.0 * fract(0.5 * (cell.x + cell.y + cell.z));
    }
    if (s.mode == 12) {
        vec3 d = a - vec3(1.0 - 0.5 * w);
        if (!volume) { d.z = 0.0; }
        return step(length(d), max(1.8 * pixel, 0.5 * w));
    }
    return 1.0;
}

// Check neighboring periods when the scaled, rotated shape crosses a seam.
// The default centered transform needs only the nearest copy.
vec3 nm_spawn_period(vec3 p, float pixel, NmSpawn s, bool volume) {
    float rotation = nm_spawn_angle(s);
    if (s.scale * (1.0 + 0.2 * s.jitter) <= 0.5 && rotation == 0.0) { return p; }
    if (nm_spawn_shape(p, pixel, s, volume) > 0.0) { return p; }
    int layers = 0;
    if (volume && s.scale * (1.0 + 0.2 * s.jitter) > 0.5) { layers = 1; }
    for (int z = -layers; z <= layers; z++) {
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                if (x == 0 && y == 0 && z == 0) { continue; }
                vec2 shift = nm_spawn_rotate(vec2(float(x), float(y)), -rotation);
                vec3 other = p + vec3(shift, float(z)) / s.scale;
                if (nm_spawn_shape(other, pixel, s, volume) > 0.0) { return other; }
            }
        }
    }
    return p;
}

float nm_spawn_mask_2d(vec2 uv, vec2 cellSize, NmSpawn s) {
    if (s.mode == 0 || s.mode == 13) { return 1.0; }
    vec3 p = nm_spawn_local(vec3(uv, 0.5), vec3(cellSize, 1.0), s, false);
    float pixel = 0.55 * max(cellSize.x, cellSize.y) / s.scale;
    return nm_spawn_shape(nm_spawn_period(p, pixel, s, false), pixel, s, false);
}

float nm_spawn_mask_3d(vec3 uv, vec3 cellSize, NmSpawn s) {
    if (s.mode == 0 || s.mode == 13) { return 1.0; }
    vec3 p = nm_spawn_local(uv, cellSize, s, true);
    float pixel = 0.55 * max(max(cellSize.x, cellSize.y), cellSize.z) / s.scale;
    return nm_spawn_shape(nm_spawn_period(p, pixel, s, true), pixel, s, true);
}

vec3 nm_spawn_fluid_2d(vec2 uv, vec2 cellSize, NmSpawn s) {
    vec2 v = vec2(0.0);
    float dye = 0.0;
    if (s.mode == 0 || s.mode == 13) {
        for (int i = 0; i < s.count; i++) {
            uint k = uint(i) * 4u;
            vec2 c = vec2(nm_rand_f32(s.seed, k), nm_rand_f32(s.seed, k + 1u));
            float direction = 2.0 * step(0.5, nm_rand_f32(s.seed, k + 2u)) - 1.0;
            float radius = 0.10 + 0.06 * nm_rand_f32(s.seed, k + 3u);
            vec2 d = uv - c;
            float falloff = exp(-dot(d, d) / (2.0 * radius * radius));
            v += vec2(-d.y, d.x) * (direction * falloff * 12.0);
            dye += falloff;
        }
        return vec3(v, clamp(dye, 0.0, 1.0));
    }

    vec3 local = nm_spawn_local(vec3(uv, 0.5), vec3(cellSize, 1.0), s, false);
    float pixel = 0.55 * max(cellSize.x, cellSize.y) / s.scale;
    local = nm_spawn_period(local, pixel, s, false);
    vec2 p = local.xy;
    float n = float(s.count);
    float spin = 0.7 + 0.6 * nm_rand_f32(s.seed, 0u);
    dye = nm_spawn_shape(local, pixel, s, false);
    v = vec2(-p.y, p.x);
    if (s.mode == 1 || s.mode == 11) {
        vec2 a = (p + vec2(1.0)) * (0.25 * NM_SPAWN_TAU * n);
        v = vec2(sin(a.x) * cos(a.y), -cos(a.x) * sin(a.y));
    } else if (s.mode == 4 || s.mode == 12) {
        vec2 d = p - sign(p) * (1.0 - 0.5 * s.spread);
        float direction = sign(p.x * p.y);
        if (s.mode == 4) {
            d = vec2(10.0);
            for (int i = 0; i < s.count; i++) {
                vec2 delta = p - nm_spawn_cluster(uint(i), s, false).xy;
                if (dot(delta, delta) < dot(d, d)) {
                    d = delta;
                    direction = 1.0 - 4.0 * fract(0.5 * float(i));
                }
            }
        }
        v = vec2(-d.y, d.x) * (direction / max(pixel, 0.5 * s.spread));
    } else if (s.mode == 6) {
        v = vec2(1.0 - 4.0 * fract(0.5 * floor((p.y + 1.0) * 0.5 * n)), 0.0);
    } else if (s.mode == 7 || s.mode == 8) {
        v = -p;
        if (abs(p.x) > abs(p.y)) { v.y = 0.0; } else { v.x = 0.0; }
    } else if (s.mode == 9) {
        float ray = floor(n * atan(p.y, p.x + 0.0000001) / NM_SPAWN_TAU + 0.5);
        v = p * (1.0 - 4.0 * fract(0.5 * ray));
    } else if (s.mode == 10) {
        float slope = 0.375 * NM_SPAWN_TAU * n * cos(NM_SPAWN_TAU * n * (0.5 + 0.5 * p.x));
        v = normalize(vec2(1.0, slope));
    }
    float strength = dye;
    if (s.mode == 1 || s.mode == 11) { strength = mix(dye, 1.0, 0.75); }
    if (max(abs(p.x), abs(p.y)) > 1.0) { strength = 0.0; }
    return vec3(nm_spawn_rotate(v, nm_spawn_angle(s)) * (spin * strength), dye);
}
