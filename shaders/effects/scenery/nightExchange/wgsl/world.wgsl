// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    energy: f32,
    transit: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var binsTex: texture_2d<f32>;
@group(0) @binding(6) var cloudTex: texture_2d<f32>;
@group(0) @binding(7) var mirrorTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn nightView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    return vec3f(-0.437+0.73*(uniforms.travel-0.5),1.219+0.581*(uniforms.altitude-0.5),-1.39+2.31*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.0);
    // Approach the wet surface tangentially without crossing the rails.
    if (eye.y<0.51) { eye.y = 0.32+0.0361/(0.7-eye.y); }
    // Carry the raised rig over the moving car roofs and the overhead lines.
    var along: f32 = dot(eye.xz-vec2f(0.0,15.1),vec2f(0.6645,0.7473));
    var across: f32 = dot(eye.xz-vec2f(0.0,15.1),vec2f(-0.7473,0.6645));
    var trestle: f32 = smoothstep(-35.0,-28.0,along)*(1.0-smoothstep(67.0,74.0,along));
    trestle *= 1.0-smoothstep(2.31,5.19,abs(across));
    if (eye.y<12.47) {
        var clearY: f32 = 11.83+0.4096/(13.11-eye.y);
        eye.y = mix(eye.y,clearY,trestle*smoothstep(3.71,5.93,eye.y));
    }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var tall: f32 = 1.0-smoothstep(0.641,1.47,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.327);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.013*sin(t));
    var yz: vec2f = turn(vec2f(film.y,0.973-0.127*tall),-0.149+0.061*(uniforms.altitude-0.5)+0.013*sin(t));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.079*(uniforms.travel-0.5)-0.071+0.27*tall);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn reciprocal(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.000001));
}
fn clipSlabs(o: vec3f, d: vec3f, ext: vec3f, span: vec2f) -> vec2f {
    var inv: vec3f = reciprocal(d);
    var a: vec3f = (-ext-o)*inv;
    var b: vec3f = (ext-o)*inv;
    var enter: vec3f = min(a,b);
    var leave: vec3f = max(a,b);
    return vec2f(max(max(enter.x,enter.y),max(enter.z,span.x)),min(min(leave.x,leave.y),min(leave.z,span.y)));
}

fn trace(eye: vec3f, ray: vec3f, row: i32, start: f32, limit: f32, sunCell: vec2i) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var dir: vec3f = ray;
    var slope: vec2f = dir.xy/max(vec2f(0.000001),abs(dir.xy)+vec2f(abs(dir.z)));
    var cell: vec2i = clamp(vec2i((slope+vec2f(1.0))*vec2f(48.0,32.0)),vec2i(0),vec2i(95,63));
    if (row == 128) { cell = sunCell; }
    var moved: bool = nightView()>0.0;
    for (var g: i32 = 0; g<13; g++) {
        if (g==9 && (!moved || row==128)) { break; }
        var bits: vec4f = textureLoad(binsTex,cell+vec2i(96*g,row),0);
        if (dot(bits,vec4f(1.0))<0.5) { continue; }
        for (var lane: i32 = 0; lane<4; lane++) {
            var mask: u32 = u32(bits[lane]);
            for (var j: i32 = 0; j<24; j++) {
                if (mask==0u) { break; }
                var first: u32 = mask & (~mask+1u);
                mask = mask & (mask-1u);
                var i: i32 = 96*g+24*lane+i32(bitcast<u32>(f32(first))>>23u)-127;
                var center: vec4f = textureLoad(boundsTex,vec2i(0,i),0);
                var rel: vec3f = eye-center.xyz;
                var box: vec3f = textureLoad(boundsTex,vec2i(1,i),0).xyz;
                var test: vec2f = clipSlabs(rel,ray,box,vec2f(start,best.x));
                if (test.y<=test.x) { continue; }
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var o: vec3f = vec3f(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                var d: vec3f = vec3f(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                var slab: vec2f = clipSlabs(o,d,vec3f(u.w,v.w,w.w),vec2f(-1000.0,1000.0));
                if (center.w==18.0) {
                    // Plate and hot-driven rivets share the same local frame.
                    slab = clipSlabs(o,d,vec3f(u.w,v.w,0.414),vec2f(-1000.0,1000.0));
                    if (d.z>0.00001) {
                        var atPlate: f32 = (-0.411-o.z)/d.z;
                        var face: vec2f = o.xy+d.xy*atPlate;
                        var base: f32 = floor(face.y/0.237+0.5)*0.237;
                        var col: f32 = 2.0*step(0.0,face.x)-1.0;
                        for (var j0: i32 = 0; j0<2; j0++) {
                            var x: f32 = col*(0.392-f32(j0)*0.113);
                            var delta: vec3f = o-vec3f(x,base,-0.411);
                            var mid: f32 = -dot(delta,d)/dot(d,d);
                            var radial: vec3f = delta+d*mid;
                            var gap: f32 = 0.001936-dot(radial,radial);
                            if (gap<0.0 || abs(base)>3.13) { continue; }
                            var dt: f32 = sqrt(gap/dot(d,d));
                            if (mid-dt>start && mid-dt<slab.x) { slab = vec2f(mid-dt,mid+dt); }
                        }
                    }
                }
                if (center.w==16.0) {
                    var aa: f32 = dot(d.xz,d.xz);
                    var mid: f32 = -dot(o.xz,d.xz)/max(0.0000001,aa);
                    var radial: vec2f = o.xz+mid*d.xz;
                    var gap: f32 = u.w*u.w-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    var dt: f32 = sqrt(gap/max(0.0000001,aa));
                    slab = vec2f(max(mid-dt,slab.x),min(mid+dt,slab.y));
                }
                if (center.w==15.0 && slab.x<slab.y && slab.x<best.x) {
                    // Cut away the deep channels on both sides of the web.
                    var web: vec2f = clipSlabs(o,d,vec3f(u.w*0.29,v.w,w.w),vec2f(-1000.0,1000.0));
                    var flange: vec2f = clipSlabs(o-vec3f(0.0,0.0,w.w*0.879),d,vec3f(u.w,v.w,w.w*0.121),vec2f(-1000.0,1000.0));
                    var rear: vec2f = clipSlabs(o+vec3f(0.0,0.0,w.w*0.879),d,vec3f(u.w,v.w,w.w*0.121),vec2f(-1000.0,1000.0));
                    slab = vec2f(1000.0);
                    if (web.x>start && web.x<web.y) { slab = web; }
                    if (flange.x>start && flange.x<min(flange.y,slab.x)) { slab = flange; }
                    if (rear.x>start && rear.x<min(rear.y,slab.x)) { slab = rear; }
                    if (moved && row==0) {
                        // Merge adjoining pieces when the lens is inside a web or flange.
                        if (web.x<=start && start<web.y) { slab = web; }
                        if (flange.x<=start && start<flange.y) { slab = flange; }
                        if (rear.x<=start && start<rear.y) { slab = rear; }
                        if (slab.x<=start) {
                            if (web.x<=slab.y) { slab.y = max(slab.y,web.y); }
                            if (flange.x<=slab.y) { slab.y = max(slab.y,flange.y); }
                            if (rear.x<=slab.y) { slab.y = max(slab.y,rear.y); }
                        }
                    }
                }
                if (slab.x>start && slab.x<min(slab.y,best.x)) {
                    best = vec3f(slab.x,f32(i),slab.y-slab.x);
                } else if (moved && row==0 && slab.x<=start && slab.y>start && slab.y<best.x) {
                    best = vec3f(slab.y,f32(i),slab.y-slab.x);
                }
            }
        }
    }
    return best;
}

fn sun() -> vec3f { return normalize(vec3f(-0.42,0.28,1.0)); }
fn transmission(p: vec3f) -> f32 {
    var xy: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2f(255.5,127.5);
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    var base: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.15),vec4f(0.36),vec4f(p.z)-z+vec4f(0.29));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}
fn origHorizon(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    let slope: vec2f = ray.xy / max(ray.z, 0.15);
    let sky: f32 = fbm(slope * vec2f(5.0, 8.0) + vec2f(0.12 * cos(t), 0.12 * sin(t)));
    var col: vec3f = vec3f(0.076, 0.239, 0.36) * sq(0.6 + sky);
    for (var j: i32 = 0; j < 5; j++) {
        let k: f32 = f32(j);
        let p: vec2f = eye.xy + slope * (155.0 - 24.0 * k - eye.z);
        let u: f32 = p.x * 0.104 + k * 5.17;
        let id: f32 = hashCell(vec2i(vec2f(floor(u), k)));
        let flank: f32 = abs(fract(u) - 0.5);
        let top: f32 = (14.0 + 66.0 * sq(id)) * (1.09 - 0.183 * k);
        let roof: f32 = top - p.y;
        let w: f32 = 0.28 + 0.18 * id;
        let edge: f32 = w - flank;
        if (edge > 0.0 && roof > 0.0) {
            let floorUV: vec2f = p * vec2f(1.46, 1.73);
            let arch: f32 = abs(fract(p.y * 0.236) - 0.51);
            let lamp: f32 = hashCell(vec2i(floor(floorUV)));
            let cell: vec2f = abs(fract(floorUV) - vec2f(0.5));
            let lit: f32 = step(max(cell.x, cell.y), 0.213) * smoothstep(0.53, 0.96, lamp);
            var wall: vec3f = vec3f(0.007, 0.048, 0.071) * (0.27 + 0.69 * flank + 0.34 * fract(p.x));
            wall += vec3f(0.08, 0.29, 0.56) * exp(-edge * 58.0);
            wall += mix(vec3f(0.31, 0.87, 1.0), vec3f(1.2, 0.49, 0.12), id) * lit;
            wall += vec3f(1.31, 0.009, 0.04) * exp(-abs(roof - 0.67) * 6.9) * step(0.61, id);
            wall *= 0.64 + 0.36 * smoothstep(0.039, 0.09, arch);
            wall += vec3f(0.014, 0.34, 0.58) * exp(-46.0 * abs(edge - 0.17)) * smoothstep(0.58, 0.72, id);
            wall += vec3f(0.62, 0.088, 0.021) * exp(-24.0 * arch) * step(0.73, id);
            col = mix(wall, vec3f(0.067, 0.27, 0.44), 0.69 - 0.152 * k);
        }
        let mast: f32 = abs(flank - 0.12);
        if (id < 0.24) { continue; }
        if (mast < 0.009 && abs(roof) < 5.1) { col *= 0.24; }
        col += vec3f(1.02, 0.003, 0.008) * exp(-12.0 * mast - 3.7 * abs(roof + 5.1));
    }
    // Trace the tank farm and stacks at the end of the tracks.
    if (slope.x > 0.096 && slope.x < 1.37) {
        var best: f32 = 197.0;
        for (var j: i32 = 0; j < 11; j++) {
            let f: f32 = f32(j);
            let seed: f32 = hashCell(vec2i(vec2f(f, 591.0)));
            let r: f32 = 1.411 + 3.389 * seed;
            let z: f32 = 97.0 - 17.9 * hashCell(vec2i(vec2f(f, 371.0)));
            let xx: f32 = 19.61 + 6.91 * f;
            let center: vec2f = vec2f(xx, z) - eye.xz;
            let aa: f32 = dot(ray.xz, ray.xz);
            let mid: f32 = dot(center, ray.xz) / max(0.0001, aa);
            let dt: vec2f = ray.xz * mid - center;
            let gap: f32 = r * r - dot(dt, dt);
            if (gap < 0.0) { continue; }
            let dist: f32 = mid - sqrt(gap / max(0.0001, aa));
            if (dist >= best || dist < 0.0) { continue; }
            let surface: vec3f = ray * dist + eye;
            var top: f32 = 17.11 + 39.11 * seed;
            if (j == 4 || j == 7) { top += 14.71; }
            let h: f32 = top - surface.y;
            if (h < 0.0) { continue; }
            let radial: vec2f = normalize(surface.xz - vec2f(xx, z));
            let angle: f32 = atan2(radial.x, radial.y + 0.000001);
            let rib: f32 = abs(fract(angle * 19.09859) - 0.51);
            let ring: f32 = abs(fract(h * 0.1391) - 0.5);
            let stain: f32 = noise2(vec2f(33.7 * angle, 0.37 * h));
            let rim: f32 = pow(abs(dot(radial, vec2f(ray.z, -ray.x))), 3.71);
            let rungs: f32 = exp(-24.41 * rib);
            let balcony: f32 = exp(-32.91 * ring);
            let hot: f32 = exp(-3.17 * abs(h - 3.01));
            var tank: vec3f = vec3f(0.011, 0.043, 0.061) * (0.41 + 0.53 * stain + 0.89 * rungs);
            tank += vec3f(0.076, 0.376, 0.56) * (0.53 + 0.671 * stain) * (rim + 0.316 * balcony);
            tank += vec3f(1.391, 0.013, 0.093) * hot * step(0.221, seed);
            tank += vec3f(0.19, 1.47, 2.61) * rungs * step(0.74, stain) * smoothstep(0.03, 0.07, ring);
            let windows: f32 = exp(-5.3 * abs(fract(0.61 * h) - 0.5)) * step(0.593, stain);
            tank += vec3f(0.109, 0.537, 0.791) * rungs * windows;
            col = mix(tank, vec3f(0.053, 0.171, 0.249), 0.291 + 0.31 * sky);
            best = dist;
        }
    }
    return col * (0.62 + 0.58 * sky);
}

fn shadeTank360(eye: vec3f, dir: vec3f, xx: f32, z: f32, r: f32, top: f32, seed: f32, sky: f32, prior: vec4f) -> vec4f {
    let aa: f32 = dot(dir.xz, dir.xz);
    if (aa < 0.0001) { return prior; }
    let center: vec2f = vec2f(xx, z) - eye.xz;
    let mid: f32 = dot(center, dir.xz) / aa;
    if (mid <= -r || mid - r >= prior.a) { return prior; }
    let dt: vec2f = dir.xz * mid - center;
    let gap: f32 = r * r - dot(dt, dt);
    if (gap < 0.0) { return prior; }
    let dist: f32 = mid - sqrt(max(0.0, gap / aa));
    if (dist <= 0.2 || dist >= prior.a) { return prior; }
    let surface: vec3f = eye + dir * dist;
    let h: f32 = top - surface.y;
    if (h < 0.0 || surface.y < 0.0) { return prior; }
    let radial: vec2f = normalize(surface.xz - vec2f(xx, z));
    let angle: f32 = atan2(radial.x, radial.y + 0.000001);
    let rib: f32 = abs(fract(angle * 19.09859) - 0.51);
    let ring: f32 = abs(fract(h * 0.1391) - 0.5);
    let stain: f32 = noise2(vec2f(33.7 * angle, 0.37 * h));
    let rim: f32 = pow(max(0.0001, abs(dot(radial, vec2f(dir.z, -dir.x)))), 3.71);
    let rungs: f32 = exp(-24.41 * rib);
    let balcony: f32 = exp(-32.91 * ring);
    let hot: f32 = exp(-3.17 * abs(h - 3.01));
    var tank: vec3f = vec3f(0.011, 0.043, 0.061) * (0.41 + 0.53 * stain + 0.89 * rungs);
    tank += vec3f(0.076, 0.376, 0.56) * (0.53 + 0.671 * stain) * (rim + 0.316 * balcony);
    tank += vec3f(1.391, 0.013, 0.093) * hot * step(0.221, seed);
    tank += vec3f(0.19, 1.47, 2.61) * rungs * step(0.74, stain) * smoothstep(0.03, 0.07, ring);
    let windows: f32 = exp(-5.3 * abs(fract(0.61 * h) - 0.5)) * step(0.593, stain);
    tank += vec3f(0.109, 0.537, 0.791) * rungs * windows;
    let baseMist: f32 = smoothstep(0.0, 2.4, surface.y);
    let hazy: vec3f = mix(tank, vec3f(0.053, 0.171, 0.249), sat(0.291 + 0.31 * sky + 0.36 * (1.0 - baseMist)));
    return vec4f(hazy, dist);
}

fn horizon360(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    let dir: vec3f = normalize(ray);
    let el: f32 = max(dir.y, 0.0);

    // Pinch-free curved overcast storm deck (isotropic across zenith, seamless across 180 deg).
    let tShell: f32 = sqrt(144.0 * el * el + 25.0) - 12.0 * el;
    let shellUV: vec2f = dir.xz * tShell;
    let drift: vec2f = vec2f(0.12 * cos(t), 0.12 * sin(t));
    let cloudA: f32 = fbm(shellUV * 1.35 + drift);
    let cloudB: f32 = fbm(turn(shellUV, 0.42) * 2.65 - drift * 0.72 + vec2f(0.38 * cloudA));
    let sky: f32 = 0.62 * cloudA + 0.38 * cloudB;

    let skyTint: vec3f = mix(vec3f(0.076, 0.239, 0.36), vec3f(0.041, 0.132, 0.215), smoothstep(0.10, 0.85, el));
    var col: vec3f = skyTint * sq(0.6 + sky);

    // Industrial city light-pollution band and distant refinery underglow along the overcast horizon.
    let hDir: vec2f = normalize(dir.xz + vec2f(0.00001, 0.0));
    col += vec3f(0.022, 0.088, 0.145) * exp(-4.8 * abs(dir.y)) * (0.45 + 0.55 * cloudB);
    let warmZone: f32 = 0.65 * smoothstep(-0.1, 0.85, dot(hDir, vec2f(0.64, 0.77)))
                      + 0.35 * smoothstep(0.1, 0.9, dot(hDir, vec2f(-0.78, -0.62)));
    col += vec3f(0.036, 0.019, 0.008) * warmZone * exp(-5.6 * el) * (0.5 + 0.5 * cloudA);

    // Seal below-horizon rays (aerial views beyond 180m ballast) with dark wet industrial yard basin.
    if (dir.y < 0.01) {
        let apron: f32 = 1.0 - smoothstep(-0.045, 0.01, dir.y);
        let yardGrid: f32 = noise2(hDir * 28.0 + vec2f(dir.y * 18.0, 2.1));
        var basin: vec3f = vec3f(0.011, 0.038, 0.062) * (0.72 + 0.45 * yardGrid);
        basin += vec3f(0.026, 0.104, 0.162) * exp(22.0 * min(dir.y, 0.0));
        col = mix(col, basin, apron);
    }

    // 5 concentric 360-degree industrial skyline cylinders around freight yard center (0, 10)
    // with exact integer slot counts so the +-pi seam always falls cleanly inside an empty tower gap.
    let relC: vec2f = eye.xz - vec2f(0.0, 10.0);
    let aCyl: f32 = dot(dir.xz, dir.xz);
    if (aCyl > 0.00001) {
        let bCyl: f32 = dot(relC, dir.xz);
        let rrC: f32 = dot(relC, relC);
        for (var j: i32 = 0; j < 5; j++) {
            let k: f32 = f32(j);
            let radR: f32 = 195.0 - 19.0 * k;
            let cCyl: f32 = rrC - radR * radR;
            let disc: f32 = bCyl * bCyl - aCyl * cCyl;
            if (disc <= 0.0) { continue; }
            let tCyl: f32 = (-bCyl + sqrt(disc)) / aCyl;
            if (tCyl <= 0.2) { continue; }
            let pW: vec3f = eye + dir * tCyl;
            if (pW.y < 0.0) { continue; }
            let relP: vec2f = pW.xz - vec2f(0.0, 10.0);
            let hz: vec2f = normalize(relP);
            let az: f32 = atan2(relP.x, relP.y);
            let nSlots: f32 = 124.0 - 12.0 * k;
            let u: f32 = (az * 0.15915494309 + 0.5) * nSlots;
            let slotIdx: f32 = floor(u);
            let slot: f32 = slotIdx - nSlots * floor(slotIdx / nSlots);
            let id: f32 = hashCell(vec2i(vec2f(slot, k + 13.0)));
            let flank: f32 = abs(fract(u) - 0.5);
            let district: f32 = 0.72 + 0.32 * smoothstep(-0.4, 0.7, hz.y) + 0.18 * fbm(hz * 2.8 + vec2f(1.4, -0.9));
            let top: f32 = (14.0 + 62.0 * sq(id)) * (1.09 - 0.183 * k) * district;
            let roof: f32 = top - pW.y;
            let w: f32 = 0.28 + 0.18 * id;
            let edge: f32 = w - flank;
            if (edge > 0.0 && roof > 0.0) {
                let arcX: f32 = (fract(u) - 0.5) * 9.88;
                let floorUV: vec2f = vec2f(arcX * 1.46, pW.y * 1.73);
                let arch: f32 = abs(fract(pW.y * 0.236) - 0.51);
                let lamp: f32 = hashCell(vec2i(floor(floorUV) + vec2f(slot * 19.0, k * 7.0)));
                let cell: vec2f = abs(fract(floorUV) - vec2f(0.5));
                let lit: f32 = step(max(cell.x, cell.y), 0.213) * smoothstep(0.53, 0.96, lamp);
                var wall: vec3f = vec3f(0.007, 0.048, 0.071) * (0.27 + 0.69 * flank + 0.34 * fract(arcX));
                wall += vec3f(0.08, 0.29, 0.56) * exp(-edge * 58.0);
                wall += mix(vec3f(0.31, 0.87, 1.0), vec3f(1.2, 0.49, 0.12), id) * lit;
                wall += vec3f(1.31, 0.009, 0.04) * exp(-abs(roof - 0.67) * 6.9) * step(0.61, id);
                wall *= 0.64 + 0.36 * smoothstep(0.039, 0.09, arch);
                wall += vec3f(0.014, 0.34, 0.58) * exp(-46.0 * abs(edge - 0.17)) * smoothstep(0.58, 0.72, id);
                wall += vec3f(0.62, 0.088, 0.021) * exp(-24.0 * arch) * step(0.73, id);
                let baseFade: f32 = smoothstep(0.0, 2.5, pW.y);
                let towerCol: vec3f = mix(wall, vec3f(0.067, 0.27, 0.44), sat(0.69 - 0.152 * k + 0.25 * (1.0 - baseFade)));
                col = mix(col, towerCol, baseFade);
            }
            let mast: f32 = abs(flank - 0.12);
            if (id < 0.24) { continue; }
            if (mast < 0.009 && abs(roof) < 5.1) { col *= 0.24; }
            col += vec3f(1.02, 0.003, 0.008) * exp(-12.0 * mast - 3.7 * abs(roof + 5.1)) * smoothstep(0.0, 0.08, 0.5 - flank);
        }
    }

    // 3D tank farms & industrial refinery stacks: exact original 11 NE tanks + 7 complementary SW silos.
    var hit: vec4f = vec4f(col, 240.0);
    for (var j: i32 = 0; j < 11; j++) {
        let f: f32 = f32(j);
        let seed: f32 = hashCell(vec2i(vec2f(f, 591.0)));
        let r: f32 = 1.411 + 3.389 * seed;
        let z: f32 = 97.0 - 17.9 * hashCell(vec2i(vec2f(f, 371.0)));
        let xx: f32 = 19.61 + 6.91 * f;
        var top: f32 = 17.11 + 39.11 * seed;
        if (j == 4 || j == 7) { top += 14.71; }
        hit = shadeTank360(eye, dir, xx, z, r, top, seed, sky, hit);
    }
    for (var j: i32 = 0; j < 7; j++) {
        let f: f32 = f32(j);
        let seed: f32 = hashCell(vec2i(vec2f(f + 23.0, 613.0)));
        let r: f32 = 1.65 + 3.15 * seed;
        let z: f32 = -82.0 - 19.5 * hashCell(vec2i(vec2f(f + 23.0, 419.0)));
        let xx: f32 = -24.5 - 8.4 * f;
        var top: f32 = 15.5 + 34.5 * seed;
        if (j == 2 || j == 5) { top += 12.5; }
        hit = shadeTank360(eye, dir, xx, z, r, top, seed, sky, hit);
    }

    return hit.rgb * (0.62 + 0.58 * sky);
}

fn horizon(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    let viewW: f32 = sat(nightView());
    if (viewW <= 0.0) { return origHorizon(eye, ray, t); }
    if (viewW >= 1.0) { return horizon360(eye, ray, t); }
    return mix(origHorizon(eye, ray, t), horizon360(eye, ray, t), viewW);
}

fn objectLight(p: vec3f, ray: vec3f, hit: vec3f, t: f32, sunlit: f32) -> vec3f {
    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex, vec2i(0, i), 0);
    var u: vec4f = textureLoad(poseTex, vec2i(1, i), 0);
    var v: vec4f = textureLoad(poseTex, vec2i(2, i), 0);
    var w: vec4f = textureLoad(poseTex, vec2i(3, i), 0);
    var rel: vec3f = p - origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    var size: vec3f = vec3f(u.w, v.w, w.w);
    var st: vec3f = q / size;
    var key: f32 = origin.w;

    var edge: vec3f = size - abs(q);
    var normal: vec3f = u.xyz * mix(-1.0, 1.0, step(0.0, q.x));
    if (edge.y < edge.x) { normal = v.xyz * mix(-1.0, 1.0, step(0.0, q.y)); }
    if (edge.z < min(edge.x, edge.y)) { normal = w.xyz * mix(-1.0, 1.0, step(0.0, q.z)); }

    if (key==15.0 && abs(q.x)<size.x*0.317 && abs(q.z)<size.z*0.763) {
        normal = u.xyz*(2.0*step(0.0,q.x)-1.0);
        edge.x = 0.0;
    }
    var face: vec2f = vec2f(q.x,q.y);
    if (edge.x<edge.z) { face = vec2f(q.z,q.y); }
    if (edge.y < min(edge.x,edge.z)) { face = q.xz; }
    // Low/mid-frequency weathered steel patina & vertical rain-runoff streaks
    var patina: f32 = noise2(face*2.8)*0.61+noise2(face*6.11)*0.39;
    var rustPatch: f32 = noise2(face * 6.4 + vec2f(patina * 1.3, -patina * 0.9));
    var rainRun: f32 = noise2(vec2f(face.x * 26.0, face.y * 2.4));
    var fineBrush: f32 = noise2(face * 48.0);
    var n: vec3f = normalize(normal + vec3f((rainRun - 0.5) * 0.14, (fineBrush - 0.5) * 0.08, (patina - 0.5) * 0.14));

    var refl: vec3f = reflect(ray, n);
    var fres: f32 = 0.08 + 0.92 * pow(1.0 - sat(-dot(n, ray)), 3.2);
    var skySheen: f32 = pow(sat(refl.y * 0.65 + 0.35), 2.2) * fres;

    var gunmetal: vec3f = vec3f(0.016, 0.025, 0.036);
    var oxideRust: vec3f = vec3f(0.165, 0.052, 0.018);
    var cyanTube: vec3f = vec3f(0.035, 0.96, 1.78);
    var amberLamp: vec3f = vec3f(2.95, 1.32, 0.32);

    var rivetRow: f32 = length(vec2f(abs(q.x)-size.x+0.055,fract(q.y * 5.4)-0.5));
    var rivetDot: f32 = 1.0-smoothstep(0.027,0.061,rivetRow);
    var flangeRim: f32 = 1.0-smoothstep(0.001,0.017,max(min(edge.x,edge.y),max(min(edge.y,edge.z),min(edge.x,edge.z))));

    var color: vec3f = mix(gunmetal, oxideRust, smoothstep(0.46, 0.78, rustPatch) * 0.68);
    color *= (0.68 + 0.42 * rainRun) * (0.58 + 0.48 * abs(n.z));
    // Glossy rain-slicked specular sheen catching midnight cyan sky & under-bridge fluorescent tubes
    color += vec3f(0.06, 0.22, 0.34) * skySheen * (0.55 + 0.65 * rainRun);
    color += cyanTube * uniforms.energy * (0.045 + 0.24 * skySheen + 0.14 * rainRun) * exp(-1.15 * abs(4.12 - p.y));
    color += oxideRust * (flangeRim * 0.28 + rivetDot * 0.55) + vec3f(0.18, 0.36, 0.48) * rivetDot * skySheen * 0.65;

    // Warm caged industrial bulkhead lantern spill on left foreground steel girder
    var lampDist: f32 = distance(p,vec3f(-3.361,2.51,4.266));
    var lampFall: f32 = exp(-3.51*lampDist);
    color += amberLamp * lampFall * (0.047 + 0.21 * fres + 0.061 * rainRun);

    if (key==15.0) {
        var slot: f32 = abs(q.z)/size.z;
        var gap: f32 = abs(q.x)/size.x;
        var nearEdge: f32 = exp(-18.0*abs(gap-0.917));
        var hole: f32 = length(vec2f(31.0*q.x,6.1*(fract(q.y*5.31)-0.5)));
        var head: f32 = 1.0-smoothstep(0.87,1.19,hole);
        var edgeDot: f32 = exp(-4.61*sq(hole-0.91))*rainRun;
        color = mix(vec3f(0.014,0.019,0.022),oxideRust*1.91,sq(rustPatch));
        color *= (0.19+1.11*slot)*(0.381+0.91*fineBrush)*(1.0-0.91*head);
        color += (0.091+0.391*rustPatch)*vec3f(0.341,0.521,0.671)*(nearEdge+edgeDot);
        color += cyanTube*uniforms.energy*exp(-3.51*abs(p.y-4.011))*0.27*sq(patina);
    }
    if (key < 0.2) {
        // Heavy riveted bridge deck plate & steel truss beams
        var plateSeam: f32 = abs(fract((p.z+p.x)*1.41)-0.5);
        var lip: f32 = exp(-123.0*abs(edge.y-0.023))+exp(-127.0*abs(edge.x-0.024));
        color *= 0.41+0.77*rustPatch;
        color += vec3f(0.481,0.147,0.043)*lip*patina;
        color += vec3f(0.21,0.49,0.671)*flangeRim*sq(fineBrush);
        color += cyanTube * uniforms.energy * (0.073 + 0.41 * skySheen) * exp(-28.0 * edge.y) * 0.32;
        color += vec3f(0.28,0.13,0.042)*exp(-83.0*plateSeam)*0.21;
    }
    if (key > 3.9 && key < 5.1) {
        // Motion-streaked speeding commuter train with luminous warm golden cabin windows
        var pane: vec2f = vec2f(fract(0.81 * q.x + 0.5) - 0.5, q.y - 0.14);
        var frame: f32 = max(abs(pane.x) * 2.52, abs(pane.y) * 1.88);
        var coachLit: f32 = 0.42 + 0.88 * noise2(vec2f(floor(q.x * 0.81 + 0.5), floor(43.0 * key)));
        // Horizontal speed-blur streaks across illuminated train glass
        var streak: f32 = 0.57+0.43*noise2(vec2f(q.x*0.73,q.y*21.0));
        var mullion: f32 = smoothstep(0.015, 0.042, abs(pane.x - 0.16));
        var ceilingBar: f32 = exp(-51.0 * abs(q.y - 0.44));
        var winMask: f32 = 1.0-smoothstep(0.819,1.031,frame);
        var trainSteel: vec3f = vec3f(0.026, 0.038, 0.054) * (0.65 + 0.45 * streak) + vec3f(0.12, 0.34, 0.48) * skySheen;
        var winGlow: vec3f = vec3f(2.85, 1.38, 0.32) * (0.24 + 0.59 * streak + 2.6 * ceilingBar) * mullion * coachLit;
        var inset: f32 = q.x+0.417*dot(ray,u.xyz);
        var corner: f32 = abs(fract(inset*0.89)-0.5);
        var post: f32 = 1.0-0.93*exp(-43.18*corner);
        var grip: f32 = 1.0-0.89*exp(-137.0*abs(q.y-0.347));
        var sill: f32 = smoothstep(-0.113,-0.061,q.y);
        var transom: f32 = 1.0-0.79*exp(-93.0*abs(q.y+0.011));
        var seat: f32 = smoothstep(-0.34,0.091,q.y+0.176*noise2(vec2f(inset*3.08,38.0)));
        var travelBand: f32 = exp(-9.77*abs(q.y-0.29));
        var longSeat: f32 = noise2(vec2f(inset*2.63,q.y*2.91));
        var blade: f32 = abs(fract(0.821*inset+0.071)-0.47);
        var strut: f32 = 0.91*smoothstep(0.007,0.039,blade)+0.09;
        var strap: f32 = length(vec2f(fract(inset*1.41)-0.5,q.y-0.283));
        var handle: f32 = 1.0-0.63*exp(-79.1*abs(strap-0.091));
        var tint: f32 = 0.21+0.87*longSeat+0.26*rainRun;
        color = mix(trainSteel,winGlow*post*strut*grip*transom*handle*(0.17+0.93*seat)*(0.69+0.39*sill)*tint,winMask);
        color += vec3f(0.083,0.36,0.47)*exp(-17.17*abs(q.y+0.131))*patina;
        color += vec3f(1.471,0.931,0.37)*exp(-57.7*abs(q.y-0.413))*streak;
        color += vec3f(1.12,0.481,0.091)*travelBand*(0.43+1.37*streak);
        color += vec3f(0.13,0.16,0.21)*sq(sin(q.y*56.3))*smoothstep(0.41,0.73,-q.y);
        // Subtle warm crimson livery stripe beneath windows
        color += vec3f(0.42, 0.065, 0.022) * exp(-14.0 * abs(q.y + 0.66));
        color *= 0.28 + 0.72 * smoothstep(0.013, 0.042, abs(abs(q.x) - 2.86));
        color *= 0.32 + 0.68 * smoothstep(0.01, 0.18, size.x - abs(q.x));
    }
    if (key>3.9 && key<5.1 && rigChanged()) {
        // The car ends have sealed gangways. The curved ribs collect water across the roof.
        var endFace: f32 = abs(dot(normal,u.xyz));
        var topFace: f32 = abs(dot(normal,v.xyz));
        var corrugation: f32 = abs(fract(q.x*4.73)-0.5);
        var crown: f32 = 1.0-smoothstep(0.07,0.17,corrugation);
        var runoff: f32 = noise2(q.xz*vec2f(37.31,2.61));
        var hatch: f32 = max(abs(abs(q.x)-2.027)-0.64,abs(q.z)-0.671);
        var rimLine: f32 = exp(-72.7*abs(hatch));
        var vents: f32 = (1.0-smoothstep(-0.091,-0.011,hatch))*smoothstep(0.19,0.28,abs(fract(q.x*10.731)-0.5));
        var roofSteel: vec3f = vec3f(0.063,0.103,0.15)*(0.57+0.56*patina+0.41*runoff+0.53*crown)*(1.0-0.81*vents);
        roofSteel += vec3f(0.117,0.249,0.38)*(rimLine+skySheen*runoff);
        var gasket: vec3f = vec3f(0.024,0.036,0.043)*(0.7+0.71*patina);
        gasket += vec3f(0.211,0.327,0.371)*exp(-49.0*abs(abs(q.z)-0.78))*(0.43+0.7*rainRun);
        gasket += vec3f(1.67,0.035,0.013)*exp(-269.0*(sq(abs(q.z)-0.928)+sq(q.y+0.571)));
        color = mix(color,mix(gasket,roofSteel,topFace),nightView()*sat(endFace+topFace));
    }
    if (key == 12.0) {
        // Dark rain-slicked weathered concrete viaduct support piers
        var waterStain: f32 = noise2(vec2f(p.x*6.31+p.z*5.14,p.y*1.11));
        var collar: f32 = abs(fract(0.58 * p.z + origin.x * 0.91) - 0.5);
        color = mix(vec3f(0.028, 0.038, 0.042), vec3f(0.095, 0.088, 0.078), patina * 0.65) * (0.19+0.91*waterStain)*(0.33+0.91*fineBrush);
        color += cyanTube * uniforms.energy * 0.28 * exp(-1.1 * abs(4.2 - p.y)) * (0.45 + 0.55 * rainRun);
        color += amberLamp*lampFall*0.177;
        color += vec3f(0.029,0.073,0.013)*waterStain*exp(-1.39*abs(p.y-0.211))*patina;
        color += vec3f(0.134,0.31,0.317)*(0.071+0.731*sq(rainRun))*flangeRim;
        color += vec3f(0.161,0.111,0.073)*sq(waterStain)*sq(fineBrush);
        color *= 0.72 + 0.38 * smoothstep(0.025, 0.055, collar);
    }
    if (key == 8.0) {
        color = vec3f(0.022, 0.028, 0.036) * (0.55 + 0.45 * sq(sin(42.0 * q.x))) + vec3f(0.08, 0.22, 0.32) * skySheen;
    }
    if (key == 8.5) {
        color = vec3f(0.032, 0.058, 0.082) * (0.65 + 0.35 * rainRun) + vec3f(0.14, 0.38, 0.54) * skySheen;
    }
    if (key == 9.0) {
        var tyre: f32 = length(vec2f(abs(q.x) - 0.461, q.y));
        color *= 0.25 + 0.45 * step(0.28, tyre);
        color += vec3f(0.45, 0.24, 0.06) * exp(-46.0 * abs(tyre - 0.24));
    }
    if (key == 11.0) { color = vec3f(11.5, 5.8, 0.85); }
    if (key > 2.0 && key < 3.1) {
        // Heavy riveted foreground I-beam column & safety railing with glossy wet rivets & warm amber lantern catchlight
        var seam: f32 = min(abs(edge.x - 0.084) + step(edge.x, 0.002), abs(edge.z - 0.076) + step(edge.z, 0.002));
        var nut: vec2f = vec2f(seam * 4.61, fract(3.49 * q.y) - 0.5);
        var d: f32 = length(nut);
        var domed: vec2f = vec2f((abs(face.x)-size.x+0.063)/0.043,(fract(q.y*4.03)-0.5)*5.91);
        var cap: f32 = 1.0-smoothstep(0.87,1.09,length(domed));
        var flash: f32 = exp(-5.3*dot(domed-vec2f(0.367,0.461),domed-vec2f(0.367,0.461)));
        var streak: f32 = noise2(vec2f((q.x + q.z) * 28.0, q.y * 1.4));
        var moss: f32 = noise2(vec2f((q.x + q.z) * 4.2, q.y * 0.65));
        color = mix(vec3f(0.015, 0.020, 0.026), oxideRust * 0.92, smoothstep(0.42, 0.80, rustPatch) * 0.65);
        color *= 0.58 + 0.52 * streak;
        color += vec3f(0.065, 0.095, 0.032) * smoothstep(0.55, 0.88, moss) * (1.0 - smoothstep(0.0, 1.2, p.y)) * 0.45;
        color *= 0.52 + 0.48 * smoothstep(0.003, 0.015, abs(seam - 0.026));
        color = mix(color,vec3f(0.009,0.011,0.014)+vec3f(0.13,0.191,0.231)*flash,cap);
        color += (1.0-smoothstep(0.057,0.093,d))*vec3f(0.079,0.047,0.02)*sat(0.35+2.8*nut.y-1.4*nut.x);
        color *= 0.77+0.273*fineBrush;
        color += vec3f(0.171,0.273,0.391)*sq(patina)*(0.391+0.311*fineBrush)*pow(sat(n.z*-0.81),3.0);
        var hot: f32 = exp(-3.78*lampDist);
        color += amberLamp*(0.191+0.69*fres+0.749*sq(fineBrush))*hot;
        var plate: vec3f = p-vec3f(-3.191,1.74,4.44);
        color += vec3f(0.931,0.023,0.014)*exp(-4.19*abs(plate.x)-1.71*abs(plate.y)-3.31*abs(plate.z))*(0.217+0.71*streak);
        color += vec3f(0.039,0.211,0.271)*uniforms.energy*(0.121+0.19*sq(fineBrush))*exp(-0.81*abs(p.y-3.97));
        color += vec3f(1.95, 0.06, 0.08) * (0.28 + 0.72 * fres) * exp(-1.8 * distance(p, vec3f(-2.24,1.92,10.31)));
    }
    if (key==18.0) {
        var row: f32 = floor(q.y/0.237+0.5)*0.237;
        var col: f32 = 0.279+0.113*step(0.3355,abs(q.x));
        var dome: vec3f = vec3f(abs(q.x)-col,q.y-row,q.z+0.411);
        var occlusion: f32 = 1.0-0.86*exp(-42.7*abs(length(dome.xy)-0.041));
        var seam: f32 = abs(abs(q.x)-0.219);
        var drip: f32 = noise2(face*vec2f(103.71,3.491));
        var gleam: f32 = noise2(face*149.17);
        var oxide: f32 = smoothstep(0.391,0.731,0.317*patina+0.433*rustPatch+0.24*drip);
        var metal: vec3f = mix(vec3f(0.017,0.033,0.049),vec3f(0.153,0.051,0.018),oxide);
        metal *= (0.37+0.731*drip+0.36*gleam)*smoothstep(0.0,0.011,seam);
        var wash: vec3f = vec3f(0.087,0.337,0.509)*uniforms.energy*exp(-1.14*abs(q.y-1.91));
        var ruby: vec3f = vec3f(1.71,0.023,0.026)*exp(-5.17*abs(q.x-0.303)-3.37*abs(q.y+0.831));
        var light: vec3f = amberLamp*exp(-3.63*lampDist);
        color = metal+(wash+ruby+light)*(0.117+0.361*drip+0.63*sq(gleam));
        color *= occlusion*(0.83+0.17*sq(fineBrush));
        color += (wash+vec3f(0.071,0.17,0.27))*exp(-239.0*abs(seam-0.017));
        if (q.z< -0.4141) {
            var normalBolt: vec3f = normalize(dome);
            var rim: f32 = pow(sat(1.0+normalBolt.z),2.0);
            var spec: f32 = pow(sat(dot(normalBolt,normalize(vec3f(0.49,0.71,-0.631)))),16.0);
            color = vec3f(0.007,0.009,0.013)+(vec3f(0.163,0.237,0.297)+wash+light+ruby)*(0.057+0.319*rim+1.31*spec);
        }
    }
    if (key==0.21 || key==0.31) {
        var rim: f32 = exp(-286.0*abs(edge.x-0.004));
        color = vec3f(0.009,0.017,0.027)*(0.381+0.917*patina);
        color += vec3f(0.111,0.343,0.481)*(0.071+1.17*rim)*(0.21+1.431*rainRun)*abs(normal.y);
        color += vec3f(0.493,0.043,0.017)*(0.071+rim)*sq(fineBrush);
    }
    if (key<0.201 && p.y>8.9) {
        color += vec3f(0.073,0.237,0.293)*sq(patina)*flangeRim*(0.47+0.531*normal.y);
    }
    if (key>2.0 && key<3.1 && origin.z>9.0) {
        var damp: f32 = noise2(face*vec2f(13.0,1.136));
        var cement: vec3f = mix(vec3f(0.033,0.051,0.053),vec3f(0.116,0.121,0.107),patina);
        var wash: f32 = exp(-0.517*abs(3.93-p.y))*(0.441+0.461*abs(normal.x)-0.331*normal.x);
        var joint: f32 = exp(-87.0*abs(fract(1.069*p.y)-0.491));
        color = (cement*(0.29+0.61*damp)+cyanTube*wash*uniforms.energy*0.617)*(0.791+0.361*fineBrush)*(1.0-0.79*joint);
        var run: f32 = noise2(vec2f(face.x*26.31,face.y*2.431));
        color *= (0.31+0.69*smoothstep(0.031,0.991,p.y))*(0.31+0.84*damp+0.37*run);
        color += vec3f(0.037,0.149,0.162)*sq(patina)*wash;
        color += vec3f(0.083,0.069,0.026)*sq(run)*exp(-2.73*abs(p.y-0.191));
    }
    if (key==6.0) { color = vec3f(0.071,1.61,1.89)*(2.71+4.81*uniforms.energy); }
    if (key == 7.0) {
        var r: f32 = length(q.xy - vec2f(0.0, 0.16));
        color = vec3f(0.011,0.013,0.016)*(0.171+0.931*patina)+vec3f(31.0,0.26,0.103)*exp(-721.0*r*r);
    }
    if (key == 14.0) {
        var cell: vec2f = abs(fract(face*vec2f(0.81,0.691))-vec2f(0.5));
        var lit: f32 = (1.0-smoothstep(0.31,0.34,max(cell.x,cell.y)))*step(0.519,hashCell(vec2i(floor(face*vec2f(0.81,0.691)))));
        var bars: f32 = smoothstep(0.027,0.081,abs(fract(face.x*4.05)-0.491));
        color += amberLamp*lit*bars*(0.103+0.371*patina)*mix(vec3f(1.0),vec3f(0.291,0.657,1.417),step(0.637,hashCell(vec2i(floor(face)))));
    }
    if (key==16.0) {
        var tube: f32 = sq(1.0-abs(dot(normalize(q.xz),normalize(ray.xz))));
        var cap: f32 = exp(-16.0*abs(fract(0.641*p.y)-0.5));
        color = vec3f(0.021,0.034,0.039)*(0.481+rainRun)+vec3f(0.131,0.591,0.811)*(tube+0.371*cap)*patina;
    }
    if (key == 13.0) { color = vec3f(0.031,0.019,0.013)*(0.55+0.71*patina); }
    if (key>=19.0) {
        // The floodlight at each span grazes the ribs and the roller door slats.
        var spanZ: f32 = min(abs(p.z+11.6),min(abs(p.z+29.3),abs(p.z+54.5)));
        var grazing: f32 = (0.161+0.639*uniforms.energy)*exp(-0.193*spanZ)*smoothstep(0.0,1.63,p.y);
        var wet: f32 = 0.51*rainRun+0.49*patina;
        var spill: vec3f = mix(vec3f(0.047,0.147,0.219),vec3f(0.133,0.917,1.371),grazing);
        var sheen: vec3f = spill*(0.077+0.367*fres+0.19*sq(wet));
        if (key<20.0) {
            var enamel: vec3f = mix(vec3f(0.059,0.233,0.311),vec3f(0.483,0.061,0.016),smoothstep(0.13,0.461,key-19.0));
            enamel = mix(enamel,vec3f(0.561,0.321,0.047),smoothstep(0.77,0.791,key-19.0));
            var wall: f32 = abs(dot(normal,w.xyz));
            var band: f32 = abs(fract(face.x*3.63)-0.5);
            var ribs: f32 = smoothstep(0.179,0.319,band);
            var crests: f32 = exp(-36.7*abs(band-0.316));
            var rim: f32 = 1.0-smoothstep(0.073,0.143,min(size.y-abs(q.y),size.x-abs(q.x)));
            var brace: f32 = exp(-67.9*abs(abs(q.z)-0.417));
            var latches: f32 = exp(-117.0*abs(abs(fract(q.y*0.71)-0.5)-0.267));
            var flake: f32 = smoothstep(0.63,0.813,0.57*rustPatch+0.43*fineBrush);
            enamel = mix(enamel,oxideRust,flake);
            color = enamel*(0.103+0.29*wet+0.41*grazing)*(0.53+0.47*ribs);
            color += sheen*(0.301+0.631*crests+flangeRim);
            color = mix(color,gunmetal+sheen*(0.037+0.91*wet),rim*wall);
            color += vec3f(0.507,0.477,0.397)*(0.11+fres+grazing)*(brace+0.31*latches)*abs(dot(normal,u.xyz));
            var strip: f32 = (1.0-smoothstep(0.037,0.061,abs(q.y+size.y-0.237)))*smoothstep(0.371,0.407,fract(q.x*0.93));
            color += vec3f(1.391,0.583,0.099)*strip*wall*(0.16+grazing);
        } else if (key==20.0) {
            var corrugation: f32 = abs(fract(face.x*4.117)-0.5);
            var rib: f32 = exp(-18.1*abs(corrugation-0.19));
            var seam: f32 = abs(fract(face.x*0.61)-0.5);
            var bolts: f32 = length(vec2f(seam,fract(face.y*1.47)-0.5));
            color = mix(gunmetal,oxideRust,0.47*sq(patina))*(0.69+wet);
            color += sheen*(0.61+0.69*rib+0.211*wet+flangeRim);
            color *= 0.41+0.59*smoothstep(0.007,0.021,seam);
            color += spill*exp(-27.9*bolts);
            var transomY: f32 = abs(q.y-size.y+0.891);
            var grille: f32 = abs(fract(face.x*1.37)-0.5);
            var pane: f32 = (1.0-smoothstep(0.339,0.381,transomY))*smoothstep(0.031,0.069,grille);
            color += amberLamp*pane*(0.131+0.69*wet)*step(0.37,hashCell(vec2i(vec2f(floor(face.x*1.37),37.0))))*sat(1.0-abs(normal.y));
        } else {
            var lath: f32 = abs(fract(q.y*9.41)-0.5);
            var stopBand: f32 = 1.0-smoothstep(0.071,0.13,size.x-abs(q.x));
            var hazard: f32 = smoothstep(0.231,0.279,abs(fract(q.x*2.31+q.y*2.53)-0.5));
            color = (vec3f(0.09,0.141,0.17)+sheen)*(0.471+0.55*wet)*(0.48+0.52*smoothstep(0.031,0.169,lath));
            color += spill*exp(-37.0*abs(lath-0.197))*(0.043+0.411*wet);
            color = mix(color,mix(gunmetal,vec3f(0.857,0.31,0.029),hazard)*(0.29+0.731*wet),stopBand);
        }
        color *= smoothstep(-0.31,0.58,p.y);
    }
    return color*(0.61+0.39*sunlit);
}

fn floorAt(p: vec2f) -> f32 {
    var pixel: vec2f = clamp(p/0.084+vec2f(319.5,85.5),vec2f(0.0),vec2f(638.999,510.999));
    if (rigChanged()) {
        // Fold the roughness field back through the atlas at its edge
        // instead of extruding a single row across the open yard.
        var a: vec2f = p/0.084+vec2f(319.5,85.5);
        var ext: vec2f = vec2f(639.0,511.0);
        var over: vec2f = max(vec2f(0.0),max(-a,a-ext));
        var fade: f32 = smoothstep(0.0,67.0,max(over.x,over.y));
        var warp: vec2f = vec2f(noise2(p*0.21),noise2(p.yx*0.173))-vec2f(0.5);
        var field: vec2f = abs(fract((a+fade*warp*21.7)/(2.0*ext)+vec2f(0.5))-vec2f(0.5))*(2.0*ext);
        pixel = mix(pixel,min(field,ext-vec2f(0.001)),nightView()*smoothstep(0.0,1.0,max(over.x,over.y)));
    }
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).r,textureLoad(landTex,i+vec2i(1,0),0).r,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).r,textureLoad(landTex,i+vec2i(1,1),0).r,f.x),f.y);
}
// Each bend is a pair of tangent parabolas. A segment stores
// vertex height in X, curvature, vertex Z and its far boundary.
fn ribbon(segment: i32) -> vec4f {
    if (segment==-4) { return vec4f(3.749,0.000061,-42.0,-42.0); }
    if (segment==-3) { return vec4f(3.749,-0.0061,-42.0,-27.0); }
    if (segment==-2) { return vec4f(1.004,0.0061,-12.0,-12.0); }
    if (segment==-1) { return vec4f(1.004,0.026875,-12.0,-6.0); }
    if (segment == 0) { return vec4f(2.939,-0.026875,0.0,6.0); }
    if (segment == 1) { return vec4f(1.004,0.026875,12.0,12.0); }
    if (segment == 2) { return vec4f(1.004,0.019,12.0,20.0); }
    if (segment == 3) { return vec4f(3.436,-0.019,28.0,28.0); }
    if (segment == 4) { return vec4f(3.436,-0.009,28.0,38.0); }
    if (segment == 5) { return vec4f(1.636,0.009,48.0,48.0); }
    return vec4f(1.636,0.000123,48.0,181.0);
}

fn trackAxis(z: f32) -> f32 {
    var k: i32 = i32(step(6.0,z)+step(12.0,z)+step(20.0,z)+step(28.0,z)+step(38.0,z)+step(48.0,z));
    if (z< -6.0) { k = -4+i32(step(-42.0,z)+step(-27.0,z)+step(-12.0,z)); }
    var s: vec4f = ribbon(k);
    return s.x+s.y*sq(z-s.z);
}
fn trackGap(x: f32) -> f32 {
    return abs(abs(x-1.647)-1.647)-0.926;
}

// Solve each web against the ray, including the turning point
// when the ray enters and leaves the same side between sleepers.
fn railHit(eye: vec3f, ray: vec3f, groundT: f32) -> vec3f {
    var topT: f32 = (eye.y-0.203)/max(0.0001,-ray.y);
    var result: vec3f = vec3f(groundT,0.0,0.0);
    var motion: f32 = nightView();
    if (topT>=groundT || topT>mix(118.0,180.0,motion)) { return result; }
    var top: vec3f = eye+topT*ray;
    var dist: f32 = abs(trackGap(top.x-trackAxis(top.z)));
    if (dist<0.061) { return vec3f(topT,1.0,dist); }
    // Parallel sidings have straight webs and the same rail section.
    if (motion>0.0) {
        for (var j: i32 = 0; j<2; j++) {
            var origin: f32 = -12.314+25.76*f32(j);
            var span: f32 = top.x-origin;
            var gap: f32 = abs(trackGap(span));
            if (gap<0.061*motion) { return vec3f(topT,1.0,gap); }
            if (abs(ray.x)<0.0000001 || gap>abs(ray.x)*(result.x-topT)+0.061) { continue; }
            for (var lane: i32 = 0; lane<4; lane++) {
                var dx: f32 = 3.294*floor(f32(lane)*0.5)+0.926*(4.0*fract(f32(lane)*0.5)-1.0)-span;
                var depth: f32 = topT+(dx-0.046*motion*(2.0*step(0.0,dx)-1.0))/ray.x;
                if (depth>=topT && depth<result.x) {
                    result = vec3f(depth,2.0,(eye.y+depth*ray.y-0.031)/0.172);
                }
            }
        }
    }
    var last: f32 = -512.0;
    for (var k: i32 = -4; k<7; k++) {
        var curve: vec4f = ribbon(k);
        var end: f32 = curve.w;
        if (k==6) { end = 512.0; }
        var entry: f32 = topT;
        var leave: f32 = result.x;
        if (abs(ray.z)<0.0000001) {
            if (top.z<last || top.z>=end) { last = end; continue; }
        } else {
            var t0: f32 = (last-eye.z)/ray.z;
            var t1: f32 = (end-eye.z)/ray.z;
            entry = max(topT,min(t0,t1));
            leave = min(leave,max(t0,t1));
        }
        last = end;
        if (leave<=entry) { continue; }
        var p: vec3f = eye+ray*entry;
        var a: f32 = -curve.y*ray.z*ray.z;
        var b: f32 = ray.x-2.0*curve.y*ray.z*(p.z-curve.z);
        var c: f32 = p.x-curve.x-curve.y*sq(p.z-curve.z);
        var width: f32 = (leave-entry)*(abs(b)+abs(a)*(leave-entry))+0.063;
        if (abs(trackGap(c))>width) { continue; }
        for (var j: i32 = 0;  j<4; j++) {
            var offset: f32 = 3.294*floor(f32(j)*0.5)+0.926*(4.0*fract(f32(j)*0.5)-1.0);
            var diff: f32 = c-offset;
            if (abs(diff)>width) { continue; }
            var rel: f32 = diff-0.046*(2.0*step(0.0,diff)-1.0);
            var discr: f32 = b*b-4.0*a*rel;
            if (discr<0.0) { continue; }
            var q: f32 = -0.5*(b+(2.0*step(0.0,b)-1.0)*sqrt(discr));
            var dt: f32 = -1.0;
            if (abs(a)<0.00000000001) {
                if (abs(b)>0.00000001) { dt = -rel/b; }
            } else {
                dt = q/a;
                if (abs(q)>0.0000001 && rel/q>0.0 && (dt<0.0 || rel/q<dt)) { dt = rel/q; }
            }
            if (dt>=0.0 && dt+entry<=leave && dt+entry<result.x) {
                var h: f32 = (eye.y+ray.y*(dt+entry)-0.031)/0.172;
                result = vec3f(dt+entry,2.0,h);
            }
        }
    }
    return result;
}
fn mirror(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(mirrorTex,0));
    var pos: vec2f = clamp(uv*vec2f(size)-vec2f(0.5),vec2f(0.0),vec2f(size)-vec2f(1.0));
    var i: vec2i = vec2i(pos);
    var j: vec2i = min(i+vec2i(1),size-vec2i(1));
    var f: vec2f = fract(pos);
    var a: vec4f = mix(textureLoad(mirrorTex,i,0),textureLoad(mirrorTex,vec2i(j.x,i.y),0),f.x);
    var b: vec4f = mix(textureLoad(mirrorTex,vec2i(i.x,j.y),0),textureLoad(mirrorTex,j,0),f.x);
    return mix(a,b,f.y);
}

// The rain rings perturb the reflected ray only inside puddles.
fn rings(p: vec2f, speed: f32) -> vec2f {
    var id: vec2f = floor(p);
    var seed: f32 = hashCell(vec2i(id));
    var local: vec2f = fract(p)-vec2f(0.5)-0.347*(vec2f(seed,hashCell(vec2i(id+vec2f(33.0,5.0))))-vec2f(0.5));
    var r: f32 = length(local);
    var age: f32 = fract(speed*fract(uniforms.time)+seed);
    var dr: f32 = r-0.319*age;
    var a: f32 = sq(sin(3.14159265*age))*(1.0-smoothstep(0.273,0.321,r));
    return local*(a*exp(-137.1*dr*dr)*sin(123.7*dr)/max(0.001,r));
}

fn ballast(p: vec3f, ray: vec3f, dist: f32, rail: vec3f, uv: vec2f) -> vec3f {
    var motion: f32 = nightView();
    var x: f32 = p.x-trackAxis(p.z);
    if (motion>0.0) {
        var siding: f32 = p.x+12.314;
        if (p.x>0.0) { siding = p.x-13.446; }
        if (abs(siding-1.647)<abs(x-1.647)) { x = siding; }
    }
    var gap: f32 = abs(trackGap(x));
    var offset: f32 = min(abs(x),abs(x-3.294));
    var rough: f32 = floorAt(p.xz);
    var grit: f32 = noise2(p.xz*43.11);
    var stain: f32 = noise2(p.xz*2.73);
    var ground: f32 = smoothstep(0.931,1.213,offset);
    var flood: f32 = smoothstep(0.247,0.471,0.531-1.37*rough+0.317*(stain-0.5)+0.104*(grit-0.5));
    var wave: f32 = noise2(p.xz*vec2f(11.83,24.81));
    var slope: vec2f = (vec2f(grit,wave)-vec2f(0.5))*(0.041+1.931*(1.0-flood));
    slope += (rings(p.xz*1.573,4.0)+0.443*rings(p.zx*2.317,5.0).yx)*flood*uniforms.motes;
    var off: vec2f = vec2f(slope.x*0.010,slope.y*0.032);
    if (rail.y>0.0) { off *= 0.21; }
    var reflected: vec4f = mirror(uv+off);
    var refl: vec3f = reflected.rgb;
    var side: vec3f = mirror(uv+off*0.38+vec2f(0.0,0.001)).rgb;
    refl = mix(refl,side,0.28);
    // Distant glints spread vertically through the wave slopes.
    var reach: f32 = smoothstep(14.0,39.0,reflected.w-dist)*flood;
    if (reach>0.011) {
        var dv: vec2f = vec2f(0.0007,0.0031+wave*0.005);
        var spread: vec3f = mirror(uv+off+dv).rgb+mirror(uv+off-dv).rgb;
        spread += mirror(uv+off+dv*2.37).rgb+mirror(uv+off-dv*2.37).rgb;
        refl = mix(refl,spread*0.223,0.737*reach);
    }
    var fresnel: f32 = 0.377+0.831*sq(1.0+ray.y);
    var grain: f32 = noise2(p.xz*92.71);
    var dirt: vec3f = mix(vec3f(0.023,0.039,0.057),vec3f(0.131,0.073,0.038),stain)*sq(0.247+grain);
    var cracks: f32 = abs(fract(p.x*0.97+0.024*wave)-0.5);
    var trough: f32 = exp(-51.0*cracks)*ground;
    dirt *= 1.0-0.91*trough;
    var seam: f32 = abs(fract(p.z*1.316)-0.5);
    var ties: f32 = (1.0-smoothstep(0.121,0.164,seam))*(1.0-smoothstep(1.187,1.33,offset));
    var wood: f32 = noise2(p.xz*vec2f(3.51,91.0));
    var timber: vec3f = vec3f(0.069,0.031,0.014)*(wood+0.31*grain)+refl*0.063;
    var color: vec3f = mix(dirt,refl*fresnel,flood*0.77+0.11)*(0.823+0.43*grit);
    if (offset<1.341 && rail.y==0.0) {
        // Damp angular stones around the fastening plates.
        var cell: vec2f = 21.7*vec2f(x,p.z)+vec2f(0.63*stain,0.41*wave);
        var uvRock: vec2f = fract(cell)-vec2f(0.5);
        var id: f32 = hashCell(vec2i(floor(cell)));
        var edge: f32 = max(abs(uvRock.x)+0.53*abs(uvRock.y),abs(uvRock.y)-0.31*uvRock.x);
        var facet: f32 = smoothstep(0.531,0.89,id+0.53*uvRock.y+0.11*grain);
        var close: f32 = 1.0-smoothstep(9.0,20.0,dist);
        var rock: f32 = (1.0-smoothstep(0.329,0.51,edge))*close;
        color = mix(color,vec3f(0.071,0.116,0.149)*(0.119+0.671*facet)*grit+refl*0.31,rock*0.87);
    }
    color = mix(color,timber,ties*0.93);
    color *= 0.26+0.74*smoothstep(0.041,0.173,gap);
    var lamp: f32 = exp(-0.841*abs(p.z-1.63)-4.23*abs(p.x+0.129));
    color += vec3f(2.391,1.103,0.237)*lamp*sq(wave)*(0.12+0.731*flood);
    var foot: f32 = max(abs(gap-0.099),0.91*seam);
    var plate: f32 = (1.0-smoothstep(0.092,0.111,foot))*ties;
    color = mix(color,vec3f(0.043,0.051,0.063)*(0.471+grain)+refl*(0.097+0.171*wave),plate);
    var stud: f32 = length(vec2f(abs(gap-0.121),0.76*seam));
    color += vec3f(0.431,0.513,0.591)*ties*(1.0-smoothstep(0.021,0.037,stud))*(0.08+grain);
    var sideLamp: f32 = min(abs(p.x+2.24),abs(p.x-8.51));
    color += vec3f(0.39,0.006,0.009)*sq(wave)*exp(-4.9*sideLamp)*(0.29+flood);
    color += vec3f(1.68,0.57,0.059)*exp(-1.91*abs(p.x+3.21)-0.69*abs(p.z-2.61))*wave*grain;
    var joint: f32 = min(abs(fract(p.x*0.861)-0.5),abs(fract(p.z*0.719)-0.5));
    color *= 1.0-0.931*(1.0-smoothstep(0.003,0.016,joint))*ground*(1.0-0.64*flood);
    if (rail.y == 1.0) {
        var bevel: f32 = smoothstep(0.029,0.061,rail.z);
        color = vec3f(0.019,0.028,0.031)*(0.46+grain)+refl*(0.61+0.349*bevel);
        color += vec3f(0.291,0.631,0.751)*(0.12+1.16*grain*bevel);
    } else if (rail.y>1.0) {
        var rust: f32 = smoothstep(0.22,0.731,stain+0.291*(grain-0.5));
        color = mix(vec3f(0.006,0.009,0.014),vec3f(0.102,0.039,0.014),rust);
        color *= 0.11+0.64*grain+0.48*step(0.83,rail.z);
        color += refl*0.071;
    }
    var left: f32 = exp(-7.11*abs(p.x+1.291));
    var right: f32 = exp(-3.41*abs(p.x-8.51));
    color += vec3f(3.13,0.023,0.037)*left*exp(-0.41*abs(p.z-4.31))*(0.011+sq(wave))*flood;
    var cyan: f32 = exp(-7.67*abs(p.x-0.183))*exp(-0.961*abs(p.z-3.031));
    color += vec3f(0.06,1.31,1.61)*cyan*sq(grit)*flood;
    var chip: f32 = noise2(p.xz*21.7);
    color += vec3f(0.111,0.211,0.231)*sq(chip)*sq(grain)*ground;
    color += vec3f(0.116,0.317,0.417)*sq(grain)*pow(sat(abs(slope.y)),3.0)*flood;
    color += vec3f(0.031,0.89,1.31)*uniforms.energy*right*grain*sq(wave);
    if (rail.y==1.0) {
        var glint: f32 = exp(-118.0*abs(rail.z-0.041));
        var warmth: vec3f = mix(vec3f(1.71,0.391,0.041),vec3f(0.074,0.791,1.331),smoothstep(-0.81,0.719,sin(0.931*p.z)));
        color += warmth*glint*(0.241+0.791*wave)*uniforms.energy;
        color += vec3f(1.61,0.031,0.041)*glint*exp(-3.19*abs(p.z-6.3));
    }
    var puddleEdge: f32 = 4.0*flood*(1.0-flood);
    color += vec3f(0.151,0.31,0.411)*sq(grit)*puddleEdge*ground*grain;
    var border: f32 = min(p.x+3.641,9.14-p.x);
    var original: vec3f = mix(dirt*0.417,color,smoothstep(-0.068,0.061,border));
    if (motion<=0.0) { return original; }
    // The service strips alongside the sidings are concrete with a
    // cast drain, worn warning paint and flush amber marker lenses.
    var service: f32 = min(abs(p.x+7.211),abs(p.x-11.631));
    var close: f32 = 1.0-smoothstep(21.0,67.0,dist);
    var gritWear: f32 = sat(1.27*grain+0.64*stain-0.33);
    var jointZ: f32 = abs(fract((p.z+3.09)/3.35+0.5)-0.5);
    var paint: f32 = (1.0-smoothstep(0.047,0.077,service))*smoothstep(0.011,0.051,jointZ);
    var drain: f32 = abs(service-0.331);
    var grate: f32 = (1.0-smoothstep(0.083,0.113,drain))*close;
    var slots: f32 = smoothstep(0.16,0.28,abs(fract(9.71*p.z)-0.5));
    var rear: f32 = 1.0-smoothstep(-6.0,1.0,p.z);
    var apron: f32 = 1.0-smoothstep(-3.11,-0.31,border);
    var concrete: f32 = ground*sat(apron+0.53*rear);
    var slab: vec3f = vec3f(0.051,0.087,0.113)*(0.51+0.337*stain+0.419*grit);
    slab *= 0.437+0.563*smoothstep(0.003,0.021,joint);
    color += slab*concrete*(1.0-0.77*flood);
    color = mix(color,vec3f(0.891,0.437,0.051)*(0.13+0.419*wave)+0.31*refl,paint*gritWear*close);
    color = mix(color,vec3f(0.014,0.023,0.033)*(0.37+grain)+refl*(0.041+0.28*slots),grate);
    var lens: f32 = length(vec2f(service,jointZ*3.35));
    var marker: f32 = exp(-17.1*lens)+0.41*exp(-3.71*service-9.17*jointZ)*flood*wave;
    var amber: vec3f = vec3f(3.73,1.173,0.071);
    var ice: vec3f = vec3f(0.041,1.193,1.817);
    color += amber*uniforms.energy*marker*close;
    // Gantry luminaires throw soft pools across both rails. Metallic
    // edges pick out the light while the wet paint diffuses it.
    var gantry: f32 = min(abs(p.z+11.6),min(abs(p.z+29.3),abs(p.z+54.5)));
    var along: f32 = min(abs(p.x+2.24),abs(p.x-8.51));
    var pool: f32 = exp(-0.63*gantry-0.393*along);
    var gloss: f32 = (0.119+0.73*flood)*(0.31+1.111*sq(wave));
    if (rail.y>0.0) { gloss = 0.611+0.39*grit; }
    color += ice*uniforms.energy*pool*gloss;
    var signal: f32 = abs(fract((p.z+3.09)/6.7+0.5)-0.5)*6.7;
    color += vec3f(1.973,0.011,0.019)*exp(-2.37*along-0.931*signal)*gloss*rear;
    return mix(original,color,motion);
}

fn column(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(cloudTex,0));
    var pos: vec2f = clamp(uv*vec2f(size)-vec2f(0.5),vec2f(0.0),vec2f(size)-vec2f(1.0));
    var i: vec2i = vec2i(pos);
    var j: vec2i = min(i+vec2i(1),size-vec2i(1));
    var f: vec2f = fract(pos);
    var a: vec4f = mix(textureLoad(cloudTex,i,0),textureLoad(cloudTex,vec2i(j.x,i.y),0),f.x);
    var b: vec4f = mix(textureLoad(cloudTex,vec2i(i.x,j.y),0),textureLoad(cloudTex,j,0),f.x);
    return mix(a,b,f.y);
}
fn air(eye: vec3f, ray: vec3f, col: vec3f, pathLength: f32, uv: vec2f) -> vec3f {
    var depth: f32 = max(0.0,pathLength);
    var away: f32 = nightView();
    var weights: vec4f = clamp((vec4f(depth)-vec4f(2.0,9.0,23.0,51.0))/vec4f(7.0,14.0,28.0,56.0),vec4f(0.0),vec4f(1.0));
    var density: f32 = dot(column(uv),weights*vec4f(0.79,1.13,1.73,0.0));
    var extinction: f32 = min(90.0,depth)*(0.0014+0.0067*uniforms.veil)+density*(0.293+1.271*uniforms.veil);
    var beam: f32 = exp(-6.91*abs(ray.y-0.046));
    var mist: vec3f = vec3f(0.053,0.324,0.486)*(0.207+0.237*beam+0.439*density);
    var color: vec3f = mix(col,mist,1.0-exp(-extinction));
    for (var j: i32 = 0; j<12;j++) {
        var f: f32 = f32(j);
        var z: f32 = 3.61+6.7*floor(f*0.5);
        if (j==0 || (j>=10 && away<=0.0)) { continue; }
        var pos: vec3f = vec3f(-2.24+10.75*step(0.25,fract(f*0.5)),1.92,z)-eye;
        var d: f32 = length(pos);
        var alongRay: f32 = dot(pos,ray);
        var clipAt: f32 = mix(d,max(0.0,alongRay),away);
        var r: f32 = length(pos-ray*clipAt);
        var vis: f32 = mix(1.0,smoothstep(0.0,0.29,alongRay),away);
        if (j>=10) { vis *= away; }
        color += vec3f(1.03,0.004,0.011)*(exp(-r*15.6)+0.073*exp(-1.91*r))*smoothstep(clipAt-0.591,clipAt-0.014,depth)*vis;
    }
    var amber: vec3f = vec3f(-3.361,2.51,4.266)-eye;
    var lampT: f32 = dot(amber,ray);
    var frontT: f32 = mix(length(amber),max(0.0,lampT),away);
    var r: f32 = length(amber-ray*frontT);
    color += vec3f(1.33,0.591,0.103)*exp(-7.1*r)*smoothstep(frontT-0.36,frontT-0.089,depth)*mix(1.0,smoothstep(0.0,0.17,lampT),away);
    // Pools of directed light beneath the rain-wet trusses.
    if (away<1.0 && ray.y > -0.23) {
        var along: f32 = max(0.031,ray.z-1.12461*ray.x);
        var approachT: f32 = (12.89-eye.z+1.12461*eye.x)/along;
        var p: vec3f = eye+ray*approachT;
        var idx: f32 = floor((p.x-1.099)/5.316+0.5);
        var edge: f32 = max(0.0,abs((p.x-1.099)-idx*5.316)-0.911);
        var lit: f32 = smoothstep(approachT-1.3,approachT-0.3,depth)*smoothstep(-1.0,0.0,idx)*(1.0-smoothstep(7.0,9.0,idx));
        var pool: f32 = exp(-1.391*edge-0.39*abs(p.y-3.4))*smoothstep(0.0,0.76,4.51-p.y);
        var glow: f32 = exp(-6.13*length(vec2f(edge,p.y-4.02)));
        color += vec3f(0.017,1.39,1.79)*lit*uniforms.energy*(1.0-away)*(glow*0.671+pool*(0.043+0.281*density));
    }
    // In moving views use the real luminous segments of the truss.
    // Solve for the closest point on the segment, then clip the halo
    // to the visible ray instead of projecting onto a forward plane.
    if (away>0.0) {
        var axis: vec3f = normalize(vec3f(0.6645,0.0,0.7473));
        var side: vec3f = axis-ray*dot(axis,ray);
        var inv: f32 = 1.0/max(0.00001,dot(side,side));
        for (var j: i32 = 0; j<11; j++) {
            var bay: f32 = (f32(j)-2.0)*8.0;
            var center: vec3f = vec3f(0.6645*bay+0.7473*1.47,4.02,15.1+0.7473*bay-0.6645*1.47)-eye;
            var s: f32 = clamp(-dot(center,side)*inv,-1.32,1.32);
            var delta: vec3f = center+axis*s;
            var d: f32 = dot(delta,ray);
            if (d<=0.0 || d>depth+1.3) { continue; }
            var gap: vec3f = delta-ray*d;
            var fall: f32 = length(gap.xz);
            var bulb: f32 = exp(-6.13*length(gap));
            var sprayLight: f32 = exp(-1.391*fall-0.39*abs(0.62-gap.y))*smoothstep(0.0,0.76,0.49+gap.y);
            var visibility: f32 = smoothstep(0.0,0.28,d)*smoothstep(d-1.3,d-0.3,depth);
            color += vec3f(0.017,1.39,1.79)*away*visibility*uniforms.energy*(bulb*0.671+sprayLight*(0.043+0.281*density));
        }
    }
    var plume: f32 = column(uv).w*smoothstep(11.91,14.61,depth);
    if (ray.x>0.101 && ray.y>0.106) { plume *= smoothstep(41.0,83.0,depth); }
    if (away>0.0) {
        var vent: vec3f = vec3f(-1.541,1.971,11.71)-eye;
        var ventT: f32 = dot(vent,ray);
        var nearAir: f32 = (1.0-smoothstep(2.21,4.61,length(vent-ray*ventT)))*smoothstep(-2.31,0.0,ventT);
        var steam: f32 = smoothstep(max(0.0,ventT-1.31),max(1.11,ventT+1.31),depth);
        var distant: f32 = smoothstep(76.0,95.0,depth+eye.z);
        plume = mix(plume,column(uv).w*mix(distant,steam,nearAir),away);
    }
    color = mix(color,vec3f(0.313,0.491,0.591)*(0.71+0.38*plume),1.0-exp(-1.37*uniforms.veil*plume));
    return color;
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var flood: f32 = min(180.0,(eye.y-0.031)/max(0.0001,-ray.y));
    var rail: vec3f = railHit(eye,ray,flood);
    var hit: vec3f = trace(eye,ray,0,0.0,rail.x,vec2i(0));
    var depth: f32 = hit.x;
    var p: vec3f = eye+ray*depth;
    var color: vec3f = vec3f(0.0);
    if (hit.y>=0.0) {
        color = objectLight(p,ray,hit,t,transmission(p));
    } else if (depth<180.0) {
        color = ballast(p,ray,depth,rail,uv);
    } else {
        color = horizon(eye,ray,t);
    }
    return vec4f(air(eye,ray,color,depth,uv),depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
