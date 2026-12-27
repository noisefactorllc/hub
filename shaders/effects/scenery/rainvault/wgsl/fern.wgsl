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
    wind: f32,
    runnel: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var solarTex: texture_2d<f32>;
@group(0) @binding(3) var frondsTex: texture_2d<f32>;
@group(0) @binding(4) var bowerTex: texture_2d<f32>;
@group(0) @binding(5) var visibilityTex: texture_2d<f32>;
@group(0) @binding(6) var creekTex: texture_2d<f32>;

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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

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

fn rainView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    return vec3f(0.791*(uniforms.travel-0.5),0.839+0.37*(uniforms.altitude-0.5),1.37*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    // Follow the valley bend as the dolly passes the lower buttresses.
    var bend: f32 = smoothstep(2.08,4.79,-eye.z)*(1.0-smoothstep(7.43,11.12,-eye.z));
    eye.x -= 1.67*bend;
    var z: f32 = clamp(eye.z,-2.1,11.6);
    var center: f32 = 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
    var rise: f32 = smoothstep(0.38,2.18,abs(eye.x-center));
    var outer: f32 = max(1.0-smoothstep(-1.04,-0.66,eye.z),smoothstep(10.3,11.6,eye.z));
    var floorY: f32 = 0.44+0.90*max(outer,rise);
    eye.y = max(eye.y,mix(min(floorY,shotOrigin().y),floorY,rainView()));
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y,0.89),-(0.099+0.033*(uniforms.altitude-0.5)));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.12*(uniforms.travel-0.5)-0.036);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn sun() -> vec3f { return normalize(vec3f(0.613,0.554,1.0)); }

fn canopySample(p: vec3f, expanded: bool) -> f32 {
    var at: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.045333333+vec2f(287.5,220.0);
    if (expanded) { at = (p.xy-p.z*sun().xy/sun().z)/0.094+vec2f(191.5,115.5); }
    var pos: vec2f = clamp(at,vec2f(0.0),vec2f(382.999,286.999));
    var i: vec2i = vec2i(floor(pos));
    var f: vec2f = fract(pos);
    var cella: vec4f = textureLoad(solarTex,i,0);
    var a: vec2f = cella.xy;
    if (expanded) { a = cella.zw; }
    var cellb: vec4f = textureLoad(solarTex,i+vec2i(1,0),0);
    var b: vec2f = cellb.xy;
    if (expanded) { b = cellb.zw; }
    var cellc: vec4f = textureLoad(solarTex,i+vec2i(0,1),0);
    var c: vec2f = cellc.xy;
    if (expanded) { c = cellc.zw; }
    var celld: vec4f = textureLoad(solarTex,i+vec2i(1,1),0);
    var d: vec2f = celld.xy;
    if (expanded) { d = celld.zw; }
    var lit: vec4f = vec4f(a.y,b.y,c.y,d.y)*smoothstep(vec4f(-0.04),vec4f(0.11),vec4f(p.z+0.083)-vec4f(a.x,b.x,c.x,d.x));
    var sunlit: f32 = mix(mix(lit.x,lit.y,f.x),mix(lit.z,lit.w,f.x),f.y);
    return mix(sunlit,0.22,smoothstep(0.0,16.0,length(pos-at)));
}

fn shaft(p: vec3f) -> f32 {
    var motion: f32 = rainView();
    if (motion<=0.0) { return canopySample(p,false); }
    if (motion>=1.0) { return canopySample(p,true); }
    return mix(canopySample(p,false),canopySample(p,true),motion);
}

// Solve the rib curvature in the local frond frame. Invert the oblique
// leaflet pitch so the mask and venation track the very same pinna.
fn pinnae(pos: vec2f, kind: f32, width: f32, t: f32) -> vec4f {
    var s: f32 = pos.x;
    var id: f32 = fract(kind);
    var rise: f32 = (0.17+0.093*id)*sin(s*3.14159);
    if (kind > 1.0) { rise = 0.054*sin(4.71*s); }
    if (kind > 2.0) {
        rise = 0.017*sin(s*19.0+id*10.0+2.0*t);
        if (s<0.17) { rise *= mix(1.0,smoothstep(0.0,0.17,s),rainView()); }
    }
    var y: f32 = pos.y-rise;
    var side: f32 = 2.0*step(0.0,y)-1.0;
    var across: f32 = abs(y);
    var aa: f32 = clamp(width,0.00035,0.009);
    var midrib: f32 = 1.0-smoothstep(0.0011,0.0026+aa,across*(0.56+0.81*s));
    if (kind>3.0) {
        var petiole: f32 = 1.0-smoothstep(0.009,0.011+aa,abs(pos.y));
        var reach: f32 = sat((s-0.27)/0.73);
        var halfLeaf: f32 = 0.143*pow(max(0.0,sin(3.14159*reach)),0.67)*(1.37-0.74*reach);
        var warp: f32 = pos.y-0.037*sin(3.14159*reach);
        var edge: f32 = abs(warp)-halfLeaf;
        var lamina: f32 = (1.0-smoothstep(-aa,aa,edge))*smoothstep(0.0,0.07,reach);
        var rib: f32 = exp(-131.0*abs(warp))+0.29*pow(0.5+0.5*sin(59.0*(reach-abs(warp))),7.0);
        var stem: f32 = petiole*(1.0-smoothstep(0.27,0.43,s));
        return vec4f(max(stem,lamina),warp*2.3,id,rib);
    }
    var count: f32 = 27.0+floor(id*23.0);
    var span: f32 = 0.113*pow(max(0.001,sin(3.14159*s)),0.57)*(1.09-0.56*s);
    var k: f32 = 0.48;
    if (kind > 1.0) { count = 11.0+floor(id*11.0); span *= 0.73; k = 0.71; }
    if (kind > 2.0) { count = 47.0; span = 0.079*(1.1-s); k = 1.04; }
    if (across > span*1.25+aa && midrib <= 0.0) { return vec4f(0.0); }
    var u: f32 = (s-k*across-0.93*sq(across))*count+0.21*side+0.053*sin(s*94.0+id*47.0);
    var seed: f32 = hashCell(vec2i(vec2f(floor(u),floor(kind*317.0)+side)));
    var reach: f32 = across/max(0.001,span*(0.68+0.41*seed));
    var rib: f32 = fract(u)-0.5;
    var halfWidth: f32 = (0.271+0.088*seed)*sqrt(sat(4.0*reach*(1.0-reach)));
    if (kind > 1.0 && kind < 2.0) { halfWidth *= 1.01; }
    var fall: f32 = 1.0-smoothstep(0.71,1.02,reach);
    var cut: f32 = max((abs(rib)-halfWidth)/count,(reach-1.0)*span);
    var blade: f32 = (1.0-smoothstep(-aa,aa,cut))*step(0.046,s)*fall;
    var vein: f32 = exp(-32.0*abs(rib))+0.44*sq(sin(46.0*reach+8.1*abs(rib)));
    var coverage: f32 = max(midrib,blade)*smoothstep(0.0,0.066,1.0-s);
    return vec4f(coverage,rib*side,seed,vein+midrib);
}

fn candidates(ray: vec3f) -> u32 {
    if (ray.z <= 0.001) { return 4294967295u; }
    var coord: vec2f = (ray.xy/ray.z)/vec2f(0.04,0.05)+vec2f(64.0,32.0);
    if (coord.x < 0.0 || coord.y < 0.0 || coord.x >= 128.0 || coord.y >= 64.0) {
        return 4294967295u;
    }
    var pair: vec2f = textureLoad(visibilityTex,vec2i(coord),0).zw;
    return u32(pair.x) | (u32(pair.y) << 16u);
}
// Reject bank samples and avoid bleeding the far current over the near one.
fn receiver(uv: vec2f, depth: f32) -> vec3f {
    var size: vec2i = vec2i(textureDimensions(creekTex,0));
    var center: vec2f = uv*vec2f(size)-vec2f(0.5);
    var f: vec2f = fract(center);
    var color: vec3f = vec3f(0.0);
    var total: f32 = 0.0;
    for (var i: i32 = 0; i<4; i++) {
        var cell: vec2i = vec2i(i%2,i/2);
        var p: vec2i = clamp(vec2i(floor(center))+cell,vec2i(0),size-vec2i(1));
        var s: vec4f = textureLoad(creekTex,p,0);
        if (s.w<=0.0) { continue; }
        var d: vec2f = abs(f-vec2f(cell));
        var z: f32 = (s.w-depth)/(0.032+0.017*depth);
        var weight: f32 = (1.0-d.x)*(1.0-d.y)/(1.0+z*z);
        color += s.xyz*weight;
        total += weight;
    }
    return (color+vec3f(0.048,0.072,0.049)*0.0007)/(total+0.0007);
}

fn draw(uv: vec2f) -> vec4f {
    var px: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var hit: vec4f = textureLoad(worldTex,px,0);
    if (hit.w<0.0) { hit = vec4f(hit.rgb+receiver(uv,-hit.w),-hit.w); }
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    var motion: f32 = rainView();
    var mask: u32 = candidates(ray);
    var groups: u32 = mask;
    var extra: u32 = 0u;
    var groupOffset: i32 = 0;
    var clipNear: f32 = 0.16;
    var pixelWidth: f32 = 0.49;
    if (motion>0.0) {
        var film: vec2f = ray.xy/max(abs(ray.xy)+vec2f(abs(ray.z)),vec2f(0.0000001));
        var cell: vec2i = clamp(vec2i(floor(vec2f(32.0)+32.0*film)),vec2i(0),vec2i(63));
        if (ray.z<0.0) { cell.x += 64; }
        var bits: vec4f = textureLoad(visibilityTex,cell+vec2i(0,640),0);
        groups = u32(bits.x) | (u32(bits.y)<<16u);
        extra = u32(bits.z) | (u32(bits.w)<<16u);
        clipNear = mix(clipNear,0.005,motion);
        pixelWidth *= rigFov();
    }
    for (var stepId: i32 = 0; stepId<64; stepId++) {
        if (groups==0u) {
            if (extra==0u) { break; }
            groups = extra;
            extra = 0u;
            groupOffset = 32;
        }
        var g: i32 = groupOffset+i32(bitcast<u32>(f32(groups & (~groups+1u)))>>23u)-127;
        groups = groups & (groups-1u);
        var lo: vec4f = textureLoad(bowerTex,vec2i(0,g),0);
        var hi: vec4f = textureLoad(bowerTex,vec2i(1,g),0);
        var a: vec3f = (lo.xyz-eye)*inv;
        var b: vec3f = (hi.xyz-eye)*inv;
        var nearD: vec3f = min(a,b);
        var farD: vec3f = max(a,b);
        var start: f32 = max(0.0,max(nearD.x,max(nearD.y,nearD.z)));
        if (start >= hit.a || start > min(farD.x,min(farD.y,farD.z))) { continue; }
        var activeSet: u32 = 511u;
        if (motion<=0.0 && mask!=4294967295u) {
            var tile: vec2f = (ray.xy/ray.z)/vec2f(0.04,0.05)+vec2f(64.0,32.0);
            var row: i32 = 64*(6+g/8);
            var words: vec4f = textureLoad(visibilityTex,vec2i(tile)+vec2i(0,row),0);
            activeSet = (u32(words[(g/2)%4]) >> u32(9*(g%2))) & 511u;
        }
        for (var bit: i32 = 0; bit<9; bit++) {
            if (activeSet==0u) { break; }
            var i: i32 = i32(lo.w)+i32(bitcast<u32>(f32(activeSet & (~activeSet+1u)))>>23u)-127;
            activeSet = activeSet & (activeSet-1u);
            var root: vec4f = textureLoad(frondsTex,vec2i(0,i),0);
            var normal: vec3f = textureLoad(frondsTex,vec2i(3,i),0).xyz;
            var spine: vec4f = textureLoad(frondsTex,vec2i(1,i),0);
            var across: vec4f = textureLoad(frondsTex,vec2i(2,i),0);
            var scale: f32 = 2.0*spine.w;
            var along: vec3f = spine.xyz;
            // Exact intersection with a drooping parabolic ribbon.
            // Anchor both ends and tilt the normal with its tangent.
            var offset: vec3f = (eye-root.xyz)/scale;
            var arch: f32 = 0.119*sin(17.03*root.w+0.41*uniforms.wind*sin(t*3.0+f32(g)));
            var z: f32 = dot(ray,normal);
            var b0: f32 = dot(ray,along);
            var x0: f32 = dot(offset,along);
            var qa: f32 = 4.0*arch*b0*b0;
            var qb: f32 = z+8.0*arch*x0*b0;
            var qc: f32 = dot(offset,normal)-arch*(1.0-4.0*x0*x0);
            var disc: f32 = qb*qb-4.0*qa*qc;
            if (disc<0.0) { continue; }
            var rootQ: f32 = -0.5*(qb+(2.0*step(0.0,qb)-1.0)*sqrt(disc));
            for (var side: i32 = 0; side<2; side++) {
                var depth: f32 = 0.0;
                if (side==0) {
                    if (abs(rootQ)<0.0000001) { continue; }
                    depth = scale*qc/rootQ;
                } else {
                    if (abs(qa)<0.0000001) { continue; }
                    depth = scale*rootQ/qa;
                }
                if (depth<=clipNear || depth>=hit.a) { continue; }
                var point: vec3f = eye+ray*depth;
                var rel: vec3f = point-root.xyz;
                var pos: vec2f = vec2f(dot(rel,spine.xyz),dot(rel,across.xyz))/scale+vec2f(0.5,0.0);
                if (pos.x < 0.0 || pos.x > 1.0 || abs(pos.y) > 0.39) { continue; }
                var leaf: vec4f = pinnae(pos,root.w,pixelWidth*depth/(min(uniforms.resolution.y,uniforms.resolution.x*1.24)*scale),t);
                if (g>=32) { leaf.x *= motion; }
                if (leaf.x < 0.028) { continue; }
                var n: vec3f = normalize(normal+across.xyz*leaf.y*1.17+spine.xyz*(pos.x-0.5)*(8.0*arch));
                var lit: f32 = shaft(point);
                var glint: f32 = abs(dot(n,sun()));
                var spec: f32 = pow(max(0.0,dot(reflect(ray,n),sun())),28.0);
                var base: f32 = 0.15+0.61*leaf.z+0.18*leaf.w;
                var blade: vec3f = mix(vec3f(0.014,0.042,0.006),vec3f(0.121,0.314,0.036),sq(base));
                var opening: f32 = smoothstep(0.0,0.72,pos.x);
                var mottling: f32 = noise2(pos*vec2f(187.0,91.0)+vec2f(root.w*31.0));
                var green: vec3f = blade*(0.26+0.57*glint)*(0.43+0.57*opening);
                green += vec3f(0.963,0.879,0.043)*lit*glint*base*opening;
                green += vec3f(0.43,0.61,0.69)*spec*(0.36+1.12*lit);
                green *= 0.54+0.64*mottling+0.23*leaf.w;
                if (root.w>3.0) {
                    green *= vec3f(0.49,0.83,1.14);
                    green += vec3f(0.041,0.123,0.017)*(0.49+leaf.w+0.39*mottling);
                } else if (root.w>2.0) {
                    green *= vec3f(0.63,0.59,0.19);
                }
                hit = vec4f(mix(hit.rgb,green,leaf.x),mix(hit.a,depth,smoothstep(0.0,0.77,leaf.x)));
            }
        }
    }
    return hit;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
