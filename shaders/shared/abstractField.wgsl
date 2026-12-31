fn abHash(cell: vec2i) -> f32 {
    return nm_hash_to_unorm(nm_hash_u32(bitcast<u32>(cell.x) + bitcast<u32>(cell.y) * 0x9e3779b9u));
}

fn abNoise(p: vec2f) -> f32 {
    let cell = vec2i(floor(p));
    let f: vec2f = fract(p);
    let u: vec2f = f*f*f*(f*(f*6.0-vec2f(15.0))+vec2f(10.0));
    let low: f32 = mix(abHash(cell), abHash(cell + vec2i(1, 0)), u.x);
    let high: f32 = mix(abHash(cell + vec2i(0, 1)), abHash(cell + vec2i(1, 1)), u.x);
    return mix(low, high, u.y);
}

fn abClock(p: vec2f) -> f32 {
    // Periodic displacement around the selected still, with a local phase lag.
    let u: f32 = TAU * fract(time);
    let lag: f32 = 0.46 * sin(2.3*p.x - 1.9*p.y);
    let sweep: f32 = 2.65 * (sin(u + lag) - sin(lag)) + 0.47 * sin(2.0*u) + 0.65 * (1.0 - cos(u));
    return TAU * fract(phase) + motion * sweep;
}

// Advect with the large eddies. The density field retains the fine octaves.
fn abCurrent(p: vec2f) -> f32 {
    let u = abRotate(p*2.12, 0.72) + vec2f(3.7, 8.1);
    return mix(abNoise(p), abNoise(u), 0.21 + 0.2 * detail);
}

fn abCloud(p: vec2f) -> f32 {
    var u: vec2f = abRotate(p*2.12,0.72)+vec2f(3.7,8.1);
    var v: vec2f = abRotate(u*2.07,-0.43)+vec2f(8.6,4.3);
    let fine: f32 = 1.0 + 1.5 * (detail - 0.6);
    let low: f32 = abNoise(p)*0.537 + abNoise(u)*0.267;
    let high: f32 = abNoise(v)*0.131 + abNoise(v*2.11)*0.065;
    return (low + high * fine) / (0.804 + 0.196 * fine);
}

fn abFog(p: vec2f, a: f32) -> f32 {
    var f: vec2f = p;
    var strength: f32 = 0.5;
    var total: f32 = 0.0;
    for(var j: i32 =0;j<5;j++){
        var k: f32 = f32(j);
        f += 0.66*vec2f(cos(f.y+a+k),sin(f.x-2.0*a+k+0.36*sin(a-k)));
        total += strength*abNoise(f+vec2f(4.51,1.59));
        strength *= 0.51 + 0.3 * (detail - 0.6);
        f = abRotate(f*2.07,0.82);
    }
    return total * (1.0 - (detail - 0.6) * 0.44);
}

fn abVolume(pos: vec3f, angleV: f32) -> f32 {
    var f: vec3f = pos;
    var pattern: f32 = 0.0;
    var weight: f32 = 0.56;
    for(var i: i32 =0;i<4;i++){
        f += 0.74*cos(f.yzx+vec3f(angleV,-angleV,angleV));
        var densityV: f32 = dot(sin(f),cos(f.zxy+vec3f(0.62)))*0.48;
        pattern += weight*densityV;
        f = vec3f(abRotate(f.yz,0.76),f.x)*1.87+vec3f(1.67,3.93,0.67);
        weight *= 0.51 + 0.3 * (detail - 0.6);
    }
    return pattern;
}

fn abDust(p: vec2f, a: f32, softness: f32) -> f32 {
    var cell: vec2f = floor(p);
    var u: vec2f = fract(p)-vec2f(0.5);
    var id: f32 = abHash(vec2i(cell));
    var offset: vec2f = vec2f(0.063*sin(a+id*17.3),0.16*cos(a+0.38*cell.x+id));
    var sizeV: f32 = softness*(0.04+0.11*id)*(0.81+0.38*sin(2.0*a+0.42*cell.y+6.3*id));
    let scatter: vec2f = vec2f(abHash(vec2i(cell) + vec2i(17, 3)), abHash(vec2i(cell) + vec2i(2, 43)));
    let d: vec2f = (u - 0.55*offset - 0.49*(scatter - vec2f(0.5))) / sizeV;
    return exp(-dot(d,d)) * smoothstep(0.48,0.96,id) * (1.0 - smoothstep(0.41, 0.5, max(abs(u.x), abs(u.y))));
}

// Preserve dark ink separation before rolling the highlights into the lens.
fn abExpose(ink: vec4f, light: f32, p: vec2f) -> vec4f {
    let color = max(ink.rgb * light, vec3f(0.0));
    let luma = dot(color, vec3f(0.2126, 0.7152, 0.0722));
    let exposure = color * (1.57 * mix(0.72, 1.0, smoothstep(0.0, 1.0, luma)));
    let bounded = vec3f(1.0) - exp(-exposure);
    let tone = pow(bounded, vec3f(0.53));
    let grain = (abHash(vec2i(floor(p * fullResolution.y))) - 0.5) * 0.006 * detail;
    let depth = clamp(ink.w, 0.06, 0.98);
    if (nmExtendedColor) { return vec4f(max(vec3f(0.0), tone + nmHighlight(exposure) + vec3f(grain)), depth); }
    return vec4f(clamp(tone + vec3f(grain), vec3f(0.0), vec3f(1.0)), depth);
}
