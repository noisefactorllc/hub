// Shared normalized starting positions. Include shared/hash first.
struct NmSpawn {
    mode: i32,
    scale: f32,
    spread: f32,
    count: i32,
    rotation: f32,
    offset: vec3f,
    jitter: f32,
    seed: u32,
};

const NM_SPAWN_TAU: f32 = 6.28318530718;

fn nm_spawn_draw(key: u32) -> vec3f {
    return vec3f(nm_rand_f32(key, 0u), nm_rand_f32(key, 1u), nm_rand_f32(key, 2u));
}

fn nm_spawn_rotate(p: vec2f, degrees: f32) -> vec2f {
    let a: f32 = degrees * (NM_SPAWN_TAU / 360.0);
    return vec2f(dot(p, vec2f(cos(a), -sin(a))), dot(p, vec2f(sin(a), cos(a))));
}

fn nm_spawn_angle(s: NmSpawn) -> f32 {
    if (s.mode == 2 || s.mode == 3 || s.mode == 4) { return 0.0; }
    return s.rotation;
}

fn nm_spawn_circle(turns: f32) -> vec2f {
    return vec2f(cos(turns * NM_SPAWN_TAU), sin(turns * NM_SPAWN_TAU));
}

fn nm_spawn_direction(r: vec3f, volume: bool) -> vec3f {
    if (!volume) { return vec3f(nm_spawn_circle(r.x), 0.0); }
    var z: f32 = r.y * 2.0 - 1.0;
    return vec3f(nm_spawn_circle(r.x) * sqrt(max(0.0, 1.0 - z * z)), z);
}

fn nm_spawn_ball(r: vec3f, volume: bool) -> vec3f {
    var radius: f32 = sqrt(r.z);
    if (volume) { radius = pow(r.z, 1.0 / 3.0); }
    return nm_spawn_direction(r, volume) * radius;
}

fn nm_spawn_cluster(id: u32, s: NmSpawn, volume: bool) -> vec3f {
    var p: vec3f = nm_spawn_draw(nm_rand_u32(s.seed, id + 101u)) * 2.0 - vec3f(1.0);
    if (!volume) { p.z = 0.0; }
    return p * (1.0 - 0.55 * s.spread);
}

fn nm_spawn_ray(id: f32, count: f32, volume: bool) -> vec3f {
    if (!volume) { return vec3f(nm_spawn_circle(id / count), 0.0); }
    return nm_spawn_direction(vec3f(id * 0.618033989, (id + 0.5) / count, 0.0), true);
}

// Preserve exact texel centers for planar height maps. Power-of-two pools
// split the slot bits evenly over the volume for local neighbor searches.
fn nm_spawn_lattice(slot: u32, total: u32, volume: bool, within: vec3f, count: f32) -> vec3f {
    var nx: u32 = max(1u, u32(ceil(sqrt(f32(total)))));
    var ny: u32 = nx;
    var nz: u32 = 1u;
    if (volume) {
        var bits: u32 = 0u;
        for (var n: u32 = total - 1u; n > 0u; n >>= 1u) { bits += 1u; }
        nx = 1u << ((bits + 2u) / 3u);
        ny = 1u << ((bits + 1u) / 3u);
        nz = max(1u, (total + nx * ny - 1u) / (nx * ny));
    }
    var cell: vec3f = vec3f(f32(slot % nx), f32((slot / nx) % ny), f32(slot / (nx * ny)));
    let size: vec3f = vec3f(f32(nx), f32(ny), f32(nz));
    var p: vec3f = (cell + within) / size;
    if (count != 5.0) {
        let dims: vec3f = vec3f(count);
        p = (floor(p * dims) + vec3f(0.5)) / dims;
    }
    return p;
}

// Keep the layout seed fixed while a new generation draws fresh samples.
fn nm_spawn_birth(slot: u32, total: u32, s: NmSpawn, volume: bool, drawSeed: u32) -> vec3f {
    let key: u32 = nm_hash_uvec2(vec2u(slot, drawSeed));
    let r: vec3f = nm_spawn_draw(key);
    if (s.mode == 0 || s.mode == 13) {
        if (volume) { return nm_spawn_lattice(slot, total, true, r, 5.0); }
        return r;
    }
    let n: f32 = f32(max(s.count, 1));
    let id: f32 = floor(nm_rand_f32(key, 3u) * n);
    var p: vec3f = 2.0 * r - vec3f(1.0);
    let w: f32 = s.spread;
    if (s.mode == 1) {
        p = 2.0 * nm_spawn_lattice(slot, total, volume, vec3f(0.5), n) - vec3f(1.0);
    } else if (s.mode == 2) {
        p = nm_spawn_ball(r, volume);
    } else if (s.mode == 3) {
        var radius: f32 = (id + 0.75 + p.z * 0.25 * w) / n;
        p = nm_spawn_direction(r, volume) * radius;
        if (volume && s.count == 1) {
            let tube: vec2f = nm_spawn_circle(r.y) * (0.25 * w * sqrt(r.z));
            p = vec3f(nm_spawn_circle(r.x) * (0.75 + tube.x), tube.y);
        }
    } else if (s.mode == 4) {
        p = nm_spawn_cluster(u32(id), s, volume) + nm_spawn_ball(r, volume) * (0.55 * w);
    } else if (s.mode == 5) {
        let turns: f32 = 1.5 * r.x + id / n + p.y * (0.45 * w / n);
        p = vec3f(nm_spawn_circle(turns) * r.x, p.x);
    } else if (s.mode == 6) {
        p.y = (2.0 * id + 1.0 + p.y * w) / n - 1.0;
    } else if (s.mode == 7 || s.mode == 8) {
        var axes: f32 = 2.0;
        if (volume) { axes = 3.0; }
        let axis: f32 = floor(nm_rand_f32(key, 4u) * axes);
        if (s.mode == 7) {
            p = vec3f(p.x, p.yz * (0.32 * w));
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
        var cell: vec3f = floor(r * n);
        if (!volume) { cell.z = 0.0; }
        if (fract((cell.x + cell.y + cell.z) * 0.5) > 0.0) {
            cell.x += 1.0;
            if (cell.x >= n) { cell.x -= 2.0; }
        }
        p = (cell + fract(r * n)) * (2.0 / n) - vec3f(1.0);
    } else if (s.mode == 12) {
        let corner: vec3f = 2.0 * step(vec3f(0.5), nm_spawn_draw(key ^ 567u)) - vec3f(1.0);
        p = corner * (1.0 - 0.5 * w) + nm_spawn_ball(r, volume) * (0.5 * w);
    }
    let jitter: vec3f = (nm_spawn_draw(key ^ 1589u) - vec3f(0.5)) * (0.4 * s.jitter);
    var local: vec3f = p + jitter;
    return fract(vec3f(0.5) + s.offset + s.scale * vec3f(nm_spawn_rotate(local.xy, nm_spawn_angle(s)), local.z));
}

fn nm_spawn_point_2d(slot: u32, total: u32, s: NmSpawn) -> vec2f {
    return nm_spawn_birth(slot, total, s, false, s.seed).xy;
}

fn nm_spawn_point_3d(slot: u32, total: u32, s: NmSpawn) -> vec3f {
    return nm_spawn_birth(slot, total, s, true, s.seed);
}

// Invert the point transform about the domain center. Keep thin structures
// at least a cell wide, including on coarse volume grids.
fn nm_spawn_local(uv: vec3f, cellSize: vec3f, s: NmSpawn, volume: bool) -> vec3f {
    var p: vec3f = fract(uv - s.offset) - vec3f(0.5);
    p = vec3f(nm_spawn_rotate(p.xy, -nm_spawn_angle(s)), p.z) / max(s.scale, 0.0001);
    if (s.jitter > 0.0) {
        let key: u32 = nm_cell_hash3(vec3i(uv / cellSize), s.seed);
        p -= (nm_spawn_draw(key ^ 1589u) - vec3f(0.5)) * (0.4 * s.jitter);
    }
    if (!volume) { p.z = 0.0; }
    return p;
}

fn nm_spawn_shape(p: vec3f, pixel: f32, s: NmSpawn, volume: bool) -> f32 {
    let n: f32 = f32(max(1, s.count));
    let w: f32 = s.spread;
    let a: vec3f = abs(p);
    let edge: f32 = max(max(a.x, a.y), a.z);
    var radius: f32 = length(p);
    if (edge > 1.0 + pixel) { return 0.0; }
    if (s.mode == 1) {
        var d: vec3f = fract((p + vec3f(1.0)) * (0.5 * n)) - vec3f(0.5);
        if (!volume) { d.z = 0.0; }
        let width: f32 = clamp(pixel * n / 2.2, 0.22, 0.375);
        if (min(min(d.x, d.y), d.z) < -width) { return 0.0; }
        if (max(max(d.x, d.y), d.z) >= width) { return 0.0; }
        return 1.0;
    }
    if (s.mode == 2) { return step(radius, 1.0); }
    if (s.mode == 3) {
        if (volume && s.count == 1) {
            return step(length(vec2f(length(p.xy) - 0.75, p.z)), max(pixel, 0.25 * w));
        }
        return step(abs(fract(radius * n) - 0.75), max(pixel * n, 0.25 * w)) * step(radius, 1.0);
    }
    if (s.mode == 4 || s.mode == 9) {
        for (var i: i32 = 0; i < s.count; i++) {
            if (s.mode == 4) {
                if (distance(p, nm_spawn_cluster(u32(i), s, volume)) <= max(pixel, 0.55 * w)) { return 1.0; }
            } else {
                let ray: vec3f = nm_spawn_ray(f32(i), n, volume);
                if (distance(p, ray * clamp(dot(ray, p), 0.0, 1.0)) <= max(pixel, 0.18 * w)) { return 1.0; }
            }
        }
        return 0.0;
    }
    if (s.mode == 5) {
        let r: f32 = length(p.xy);
        var t: f32 = r;
        if (volume) { t = p.z * 0.5 + 0.5; }
        let phase: f32 = atan2(p.y, p.x + 0.0000001) / NM_SPAWN_TAU - 1.5 * t;
        let arm: f32 = abs(fract(phase * n + 0.5) - 0.5);
        var ribbon: f32 = step(arm, max(0.45 * w, min(0.24, pixel * n * 1.5)));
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
        var y: f32 = 0.75 * sin(NM_SPAWN_TAU * n * (0.5 + 0.5 * p.x));
        return step(abs(p.y - y), max(pixel, 0.25 * w));
    }
    if (s.mode == 11) {
        var cell: vec3f = floor((p + vec3f(1.0)) * (0.5 * n));
        if (!volume) { cell.z = 0.0; }
        return 1.0 - 2.0 * fract(0.5 * (cell.x + cell.y + cell.z));
    }
    if (s.mode == 12) {
        var d: vec3f = a - vec3f(1.0 - 0.5 * w);
        if (!volume) { d.z = 0.0; }
        return step(length(d), max(1.8 * pixel, 0.5 * w));
    }
    return 1.0;
}

// Check neighboring periods when the scaled, rotated shape crosses a seam.
// The default centered transform needs only the nearest copy.
fn nm_spawn_period(p: vec3f, pixel: f32, s: NmSpawn, volume: bool) -> vec3f {
    let rotation: f32 = nm_spawn_angle(s);
    if (s.scale * (1.0 + 0.2 * s.jitter) <= 0.5 && rotation == 0.0) { return p; }
    if (nm_spawn_shape(p, pixel, s, volume) > 0.0) { return p; }
    var layers: i32 = 0;
    if (volume && s.scale * (1.0 + 0.2 * s.jitter) > 0.5) { layers = 1; }
    for (var z: i32 = -layers; z <= layers; z++) {
        for (var y: i32 = -1; y <= 1; y++) {
            for (var x: i32 = -1; x <= 1; x++) {
                if (x == 0 && y == 0 && z == 0) { continue; }
                let shift: vec2f = nm_spawn_rotate(vec2f(f32(x), f32(y)), -rotation);
                let other: vec3f = p + vec3f(shift, f32(z)) / s.scale;
                if (nm_spawn_shape(other, pixel, s, volume) > 0.0) { return other; }
            }
        }
    }
    return p;
}

fn nm_spawn_mask_2d(uv: vec2f, cellSize: vec2f, s: NmSpawn) -> f32 {
    if (s.mode == 0 || s.mode == 13) { return 1.0; }
    var p: vec3f = nm_spawn_local(vec3f(uv, 0.5), vec3f(cellSize, 1.0), s, false);
    let pixel: f32 = 0.55 * max(cellSize.x, cellSize.y) / s.scale;
    return nm_spawn_shape(nm_spawn_period(p, pixel, s, false), pixel, s, false);
}

fn nm_spawn_mask_3d(uv: vec3f, cellSize: vec3f, s: NmSpawn) -> f32 {
    if (s.mode == 0 || s.mode == 13) { return 1.0; }
    var p: vec3f = nm_spawn_local(uv, cellSize, s, true);
    let pixel: f32 = 0.55 * max(max(cellSize.x, cellSize.y), cellSize.z) / s.scale;
    return nm_spawn_shape(nm_spawn_period(p, pixel, s, true), pixel, s, true);
}

fn nm_spawn_fluid_2d(uv: vec2f, cellSize: vec2f, s: NmSpawn) -> vec3f {
    var v: vec2f = vec2f(0.0);
    var dye: f32 = 0.0;
    if (s.mode == 0 || s.mode == 13) {
        for (var i: i32 = 0; i < s.count; i++) {
            let k: u32 = u32(i) * 4u;
            let c: vec2f = vec2f(nm_rand_f32(s.seed, k), nm_rand_f32(s.seed, k + 1u));
            var direction: f32 = 2.0 * step(0.5, nm_rand_f32(s.seed, k + 2u)) - 1.0;
            var radius: f32 = 0.10 + 0.06 * nm_rand_f32(s.seed, k + 3u);
            var d: vec2f = uv - c;
            let falloff: f32 = exp(-dot(d, d) / (2.0 * radius * radius));
            v += vec2f(-d.y, d.x) * (direction * falloff * 12.0);
            dye += falloff;
        }
        return vec3f(v, clamp(dye, 0.0, 1.0));
    }

    var local: vec3f = nm_spawn_local(vec3f(uv, 0.5), vec3f(cellSize, 1.0), s, false);
    let pixel: f32 = 0.55 * max(cellSize.x, cellSize.y) / s.scale;
    local = nm_spawn_period(local, pixel, s, false);
    var p: vec2f = local.xy;
    let n: f32 = f32(s.count);
    let spin: f32 = 0.7 + 0.6 * nm_rand_f32(s.seed, 0u);
    dye = nm_spawn_shape(local, pixel, s, false);
    v = vec2f(-p.y, p.x);
    if (s.mode == 1 || s.mode == 11) {
        let a: vec2f = (p + vec2f(1.0)) * (0.25 * NM_SPAWN_TAU * n);
        v = vec2f(sin(a.x) * cos(a.y), -cos(a.x) * sin(a.y));
    } else if (s.mode == 4 || s.mode == 12) {
        var d: vec2f = p - sign(p) * (1.0 - 0.5 * s.spread);
        var direction: f32 = sign(p.x * p.y);
        if (s.mode == 4) {
            d = vec2f(10.0);
            for (var i: i32 = 0; i < s.count; i++) {
                let delta: vec2f = p - nm_spawn_cluster(u32(i), s, false).xy;
                if (dot(delta, delta) < dot(d, d)) {
                    d = delta;
                    direction = 1.0 - 4.0 * fract(0.5 * f32(i));
                }
            }
        }
        v = vec2f(-d.y, d.x) * (direction / max(pixel, 0.5 * s.spread));
    } else if (s.mode == 6) {
        v = vec2f(1.0 - 4.0 * fract(0.5 * floor((p.y + 1.0) * 0.5 * n)), 0.0);
    } else if (s.mode == 7 || s.mode == 8) {
        v = -p;
        if (abs(p.x) > abs(p.y)) { v.y = 0.0; } else { v.x = 0.0; }
    } else if (s.mode == 9) {
        let ray: f32 = floor(n * atan2(p.y, p.x + 0.0000001) / NM_SPAWN_TAU + 0.5);
        v = p * (1.0 - 4.0 * fract(0.5 * ray));
    } else if (s.mode == 10) {
        let slope: f32 = 0.375 * NM_SPAWN_TAU * n * cos(NM_SPAWN_TAU * n * (0.5 + 0.5 * p.x));
        v = normalize(vec2f(1.0, slope));
    }
    var strength: f32 = dye;
    if (s.mode == 1 || s.mode == 11) { strength = mix(dye, 1.0, 0.75); }
    if (max(abs(p.x), abs(p.y)) > 1.0) { strength = 0.0; }
    return vec3f(nm_spawn_rotate(v, nm_spawn_angle(s)) * (spin * strength), dye);
}
