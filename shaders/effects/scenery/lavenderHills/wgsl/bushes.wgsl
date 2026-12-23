// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    lavender: f32,
    sunlight: f32,
    breeze: f32,
    haze: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var windowTex: texture_2d<f32>;
@group(0) @binding(2) var stemsTex: texture_2d<f32>;
@group(0) @binding(3) var depthTex: texture_2d<f32>;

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

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor(l/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn ribbon(z: f32) -> f32 {
    var a: f32 = cp(z);
    return 1.301*sin(a-0.719)+0.173*sin(2.0*a+0.811);
}

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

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

fn rail() -> vec3f {
    var t: f32 = wave();
    var z: f32 = fract(uniforms.travel)*24.0;
    var x: f32 = ribbon(z)+0.473+2.791*(uniforms.drift-0.5)+0.161*sin(2.0*t);
    var y: f32 = 1.577+0.976*(uniforms.altitude-0.48)+0.119*cos(cp(z)*2.0)+0.073*sin(t);
    return vec3f(x,y,z);
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
fn shotAxis(a: vec3f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.62,1.51,uniforms.resolution.x/uniforms.resolution.y);
    let xz = turn(a.xz,-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(uniforms.drift-0.5));
    return vec3f(xz.x,a.y,xz.y);
}

fn camera() -> vec3f {
    let eye: vec3f = rail();
    if (!rigChanged()) { return eye; }
    return rigOrigin(eye, shotAxis(vec3f(1.0,0.0,0.0)), shotAxis(vec3f(0.0,1.0,0.0)), shotAxis(vec3f(0.0,0.0,1.0)), 3.2);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.62,1.51,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.21*uniforms.resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.0057*sin(t*2.0));
    var yz: vec2f = turn(vec2f(p.y,1.046-0.179*tall),0.071+0.071*(uniforms.altitude-0.48)+0.011*sin(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(uniforms.drift-0.5));
    let ray: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return ray; }
    return rigDirection(ray, shotAxis(vec3f(1.0,0.0,0.0)), shotAxis(vec3f(0.0,1.0,0.0)), shotAxis(vec3f(0.0,0.0,1.0)));
}

fn mas() -> vec3f {
    var a: f32 = cp(rail().z);
    return vec3f(6.37,1.285,15.81-1.413*sin(a));
}
// Slide both maps in whole columns, keeping every root and seed
// in world coordinates, including when travelling past the field.
fn columnOffset() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var x: f32 = camera().x;
    return floor((x-clamp(x,-1.25,1.25))*32.0);
}
fn anchor() -> f32 {
    // The cache follows the view. Its origin moves by whole plant rows.
    var row: f32 = floor(camera().z*32.0);
    if (!rigChanged()) { return row; }
    var z: f32 = viewRay(vec2f(0.5)).z;
    var share: f32 = sat(0.5-0.671*z/max(1.0,rigFov()));
    return row-2.0*floor(383.0*share);
}
fn stemBase() -> f32 { return anchor()+2.0*floor((floor(camera().z*32.0)-anchor())*0.25); }
// Sweep world-space stem planes. Use ray depth to reject occluded
// florets, and integrate subpixel leaves front to back.
fn pollen(eye: vec3f, ray: vec3f, floorT: f32, oblique: bool) -> vec4f {
    if ((ray.y>0.031 && eye.y>1.28) || floorT>=10.63) { return vec4f(0.0); }
    var signZ: f32 = 1.0;
    var az: f32 = ray.z;
    if (oblique) {
        signZ = 2.0*step(0.0,ray.z)-1.0;
        az = max(0.0001,abs(ray.z));
    }
    var inv: f32 = signZ/az;
    var slope: vec2f = ray.xy*inv;
    var start: f32 = max(0.19*az,floorT*az-0.911);
    var base: f32 = floor(eye.z*32.0);
    if (rigChanged()) { base = stemBase(); }
    // For a grazing view, bound the footprint on the ground and
    // project each rooted shoot onto the plane facing the ray.
    var swivel: f32 = 0.0;
    if (oblique) { swivel = 1.0-smoothstep(0.29,0.51,az); }
    var normal: vec2f = vec2f(0.0,signZ);
    var beginT: f32 = max(0.19,floorT-1.31);
    if (oblique && swivel>0.0) {
        normal = normalize(mix(normal,vec2f(ray.x,ray.z),swivel)+vec2f(0.000001,0.0));
        start = mix(start,beginT*az-0.123,swivel);
    }
    var across: vec2f = vec2f(normal.y,-normal.x);
    var inverseFace: f32 = 1.0/max(0.00001,dot(ray.xz,normal));
    // A horizontal slice through the tilted stalk plane is affine
    // across a packet of roots. Include their maximum jitter before
    // testing any individual shoot against its leaf profile.
    var screenX: vec2f = vec2f(-ray.z,ray.x)*inverseFace;
    var swayBound: f32 = mix(0.933,0.933*abs(normal.y)+0.145*abs(normal.x),swivel);
    var widthBound: f32 = (0.032+0.102*swayBound)*inverseSqrt(1.0+swayBound*swayBound);
    var planePad: f32 = 0.0121*abs(screenX.x)+0.0271*abs(screenX.y);
    var dy: f32 = ray.y*normal.x*inverseFace/32.0;
    var dy4: vec4f = vec4f(0.0,1.0,2.0,3.0)*dy;
    var padded: f32 = 0.127+abs(ray.y*inverseFace)*(0.012*abs(normal.x)+0.027*abs(normal.y));
    var gust: f32 = uniforms.breeze*sin(2.0*wave());
    var gustY: f32 = uniforms.breeze*cos(wave());
    // The paired shoots of each tuft straddle a fixed world plane.
    // Phase the lattice with travel so new rows enter only at the horizon.
    var first: f32 = 2.0*signZ*ceil(signZ*(16.0*(eye.z+signZ*start)-0.25))-base;
    var sum: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    var aa: f32 = 0.731/min(uniforms.resolution.y,uniforms.resolution.x*1.21);
    if (rigChanged()) { aa *= rigFov(); }
    // Pad for the blade tilt, stagger and filter radius. Project the
    // longitudinal offset onto the scan plane at grazing angles.
    // Coverage requires abs(along) <= len/2 + blur. Rotate this
    // envelope at maximum lean and include each shoot's root jitter.
    var reach: vec2f = vec2f(0.1029,0.1147)+0.027*abs(slope);
    for (var j: i32 = 0; j<16; j++) {
        var iz: f32 = first+2.0*signZ*f32(j);
        var rz: f32 = (iz+base+0.5)/32.0-eye.z;
        var dist: f32 = rz*inv;
        if (signZ*rz>(floorT+0.017)*az+0.123*swivel || through<0.027) { break; }
        if (iz<0.0 || iz>=384.0) { continue; }
        var hit: vec2f = eye.xy+rz*slope;
        var stagger: f32 = (fract((iz+base)*0.25)-0.25)*0.029;
        if (oblique && swivel>0.0) {
            var dt: f32 = 0.124/az;
            var a: f32 = max(beginT,dist-dt);
            var b: f32 = min(floorT+0.017,dist+dt);
            if (b<a) { continue; }
            var midT: f32 = (a+b)*0.5;
            hit = eye.xy+ray.xy*midT;
            reach = vec2f(0.119,0.126)+abs(ray.xy)*((b-a)*0.5);
        }
        hit.x += stagger;
        if (!oblique) {
            var b: f32 = clamp(dist*aa,0.00091,0.0093);
            // Maximum reach at this footprint, including both root offsets.
            reach = vec2f(0.0893+1.4143*b,0.1027+1.4143*b)+0.027*abs(slope);
        }
        var x0: f32 = hit.x*32.0+383.5;
        var left: i32 = max(0,i32(ceil(x0-32.0*reach.x)));
        var right: i32 = min(767,i32(floor(x0+32.0*reach.x)));
        if (oblique && swivel>0.0 && az>0.005 && abs(screenX.x)>0.00001) {
            var spanX: f32 = 32.0*(widthBound+planePad)/abs(screenX.x);
            var planeX: f32 = (eye.x+ray.x*dist+stagger)*32.0+383.5;
            left = max(left,i32(ceil(planeX-spanX-0.02)));
            right = min(right,i32(floor(planeX+spanX+0.02)));
        }
        if (left>right) { continue; }
        var blur: f32 = clamp(dist*aa,0.00091,0.0093);
        // Each bit selects a stalk within reach of the ray. The wider
        // fallback also covers unusual projection aspect ratios.
        for (var groupX: i32 = left; groupX<=right; groupX+=8) {
            var low: vec4f = textureLoad(windowTex,vec2i(groupX,i32(iz*0.5)),0);
            var high: vec4f = textureLoad(windowTex,vec2i(min(groupX+4,767),i32(iz*0.5)),0);
            var y0: vec4f = vec4f(hit.y);
            var y1: vec4f = y0;
            var tolerance: f32 = reach.y;
            var mask0: vec4f = vec4f(1.0);
            var mask1: vec4f = vec4f(1.0);
            if (oblique && swivel>0.0) {
                var xw: f32 = (f32(groupX)-383.5)/32.0-stagger-eye.x;
                y0 = vec4f(eye.y+dot(vec2f(xw,rz),normal)*inverseFace*ray.y)+dy4;
                y1 = y0+vec4f(4.0*dy);
                tolerance = padded;
                var horizontal: f32 = dot(vec2f(xw,rz),screenX);
                var px: vec4f = vec4f(horizontal)+vec4f(0.0,1.0,2.0,3.0)*(screenX.x/32.0);
                mask0 = step(abs(px),vec4f(widthBound+planePad));
                mask1 = step(abs(px+vec4f(screenX.x/8.0)),vec4f(widthBound+planePad));
            }
            var lower: vec4f = step(abs(y0-low),vec4f(tolerance));
            var upper: vec4f = step(abs(y1-high),vec4f(tolerance));
            var bits: u32 = u32(dot(mask0*lower+16.0*mask1*upper,vec4f(1.0,2.0,4.0,8.0)));
            for (var pick: i32 = 0; pick<8; pick++) {
                if (bits==0u) { break; }
                var flag: u32 = bits & (~bits+1u);
                bits = bits & (bits-1u);
                var ix: i32 = groupX+i32(bitcast<u32>(f32(flag))>>23u)-127;
                if (ix>right) { break; }
                var stem: vec4f = textureLoad(stemsTex,vec2i(ix,i32(iz*0.5)),0);
                var y: f32 = hit.y-stem.x;
                var x: f32 = hit.x-(f32(ix)-383.5)/32.0;
                var skirt: f32 = 1.0-smoothstep(0.23,0.67,stem.w);
                for (var b: i32 = 0; b<2; b++) {
                    var blade: f32 = f32(b);
                    var random: f32 = fract(stem.z*23.717+0.711*blade);
                    var h: f32 = fract(random*7.67);
                    var dz: f32 = (0.933*blade-0.4665+0.787*(h-0.5))/32.0;
                    var p: vec2f = vec2f(x+(0.5-blade)*0.015+0.009*(random-0.5),y+0.021*(h-0.49))+slope*dz;
                    var leafT: f32 = dist;
                    if (oblique && swivel>0.0) {
                        var xw: f32 = (f32(ix)-383.5)/32.0-stagger-eye.x;
                        xw -= (0.5-blade)*0.015+0.009*(random-0.5);
                        var root: vec2f = vec2f(xw,rz+dz);
                        leafT = dot(root,normal)*inverseFace;
                        if (leafT<beginT || leafT>floorT+0.017) { continue; }
                        p = vec2f(dot(ray.xz*leafT-root,across),eye.y+ray.y*leafT-stem.x+0.021*(h-0.49));
                        blur = clamp(leafT*aa,0.00091,0.0093);
                    }
                    var lean: f32 = clamp(stem.y+0.631*(h-0.5),-0.933,0.933);
                    if (oblique) { lean = mix(lean,lean*normal.y+0.29*normal.x*(h-0.5),swivel); }
                    var invLen: f32 = inverseSqrt(1.0+lean*lean);
                    var along: f32 = (p.y+lean*p.x)*invLen;
                    var side: f32 = (p.x-lean*p.y)*invLen;
                    var len: f32 = 0.097+0.071*random+(0.029*h-0.019)*skirt;
                    var u: f32 = 0.5+along/len;
                    if (abs(side)>0.022+blur || u< -0.053 || u>1.071) { continue; }
                    var vitality: f32 = sat(0.29*stem.w+0.51*random+0.33*stem.z+0.193*uniforms.lavender+0.23*h);
                    var bloom: f32 = smoothstep(0.687,0.808,vitality);
                    bloom *= smoothstep(0.418,0.802,stem.w+0.157*h);
                    var flower: f32 = smoothstep(0.408,0.528,u)*bloom;
                    var whorl: f32 = (u-0.451)*(13.0+3.191*h);
                    var bead: f32 = fract(whorl)-0.5;
                    var turnLeaf: f32 = fract(floor(whorl)*0.618+random);
                    var floret: f32 = 0.52+0.433*sqrt(max(0.0,1.0-4.0*bead*bead));
                    var spike: f32 = (0.00391+0.00269*stem.z)*floret*(1.0-0.593*smoothstep(0.791,1.009,u));
                    var bladeT: f32 = sat((u-0.13)/0.87);
                    var bend: f32 = (2.0*turnLeaf-1.0)*0.0043*flower;
                    var lance: f32 = sin(3.14159*bladeT);
                    var leaf: f32 = 0.00169+0.00237*bell((u-0.23)*6.0);
                    leaf = mix(0.00114+0.00449*lance,leaf,bloom);
                    bend += (1.0-bloom)*0.0151*(h-0.5)*bladeT*bladeT;
                    leaf *= 1.0-0.32*skirt;
                    bend += skirt*0.0141*(0.5-random)*lance;
                    var radial: f32 = mix(leaf,spike,flower);
                    var local: f32 = side+bend;
                    radial *= 1.0-0.89*skirt*smoothstep(0.811,1.0,u);
                    // A shorter leaf branches from the same tuft. Resolve
                    // its taper and light independently of the flowering stem.
                    var branch: f32 = fract(random*17.83+stem.z*0.577);
                    var sideT: f32 = sat((u-0.027-0.201*branch)/(0.603+0.137*h+0.117*(1.0-branch)));
                    var sweep: f32 = 0.0091+0.0052*stem.z+0.0021*gust*(random-0.5)+0.0019*gustY*(branch-0.5);
                    var offshoot: f32 = side+(2.0*step(0.5,random)-1.0)*sweep*sideT*(1.0+(1.49*branch-0.23)*(1.0-sideT));
                    var bud: f32 = flower*smoothstep(0.549,0.767,sideT);
                    var width: f32 = (0.0067+0.0087*skirt)*sideT*(1.0-sideT);
                    width += bud*(0.0039+0.0017*bead)*(1.0-smoothstep(0.809,0.987,sideT));
                    width *= smoothstep(0.063,0.156,branch);
                    if (abs(offshoot)-width<abs(local)-radial && width>0.00001) {
                        local = offshoot;
                        radial = width;
                        flower = bud;
                    }
                    var gap: f32 = max(max(-u,u-1.0)*len,abs(local)-radial);
                    if (gap>blur) { continue; }
                    var cover: f32 = (1.0-smoothstep(-blur,blur,gap))*min(1.0,1.51*radial/blur);
                    var facet: f32 = sat(0.493-0.53*local/max(0.001,radial));
                    var key: f32 = sat(0.66-0.53*lean+0.179*h+0.19*stem.w);
                    var rim: f32 = sat(0.5+turnLeaf*0.37+0.191*bead+0.243*facet);
                    var light: f32 = (0.233+0.913*key)*(0.261+0.781*max(0.0,stem.w))*(0.427+0.723*uniforms.sunlight);
                    var sage: vec3f = mix(vec3f(0.013,0.027,0.016),vec3f(0.231,0.299,0.101),sat(0.781*h+0.437*facet));
                    sage *= (0.899+0.67*facet+0.207*bell(local*1807.0))*(0.717+0.51*h);
                    var lilac: vec3f = mix(vec3f(0.046,0.017,0.081),vec3f(0.386,0.199,0.413),rim*rim);
                    lilac *= (0.413+0.797*uniforms.lavender)*(0.43+0.583*floret);
                    lilac += vec3f(1.257,0.737,0.467)*smoothstep(0.667,0.973,u)*key*facet*rim;
                    sage += vec3f(0.287,0.187,0.057)*smoothstep(0.871,0.993,h)*key*smoothstep(0.5,0.981,u);
                    // The folded leaf catches grazing sunlight along its
                    // pale margin even in the shadow of the flower heads.
                    var edge: f32 = smoothstep(0.51,0.979,facet);
                    var fill: f32 = (0.21+0.57*edge+0.21*key)*(0.43+0.57*random);
                    sage += vec3f(0.177,0.207,0.113)*skirt*fill*(0.21+0.79*h);
                    light += skirt*(0.139+0.247*fill);
                    var rgb: vec3f = mix(sage,lilac,flower)*light*(0.293+0.777*sat(u+0.09));
                    cover *= smoothstep(0.0,0.137,signZ*rz-start)*(1.0-smoothstep(floorT-0.003,floorT+0.017,leafT));
                    cover *= sat(1.0+stem.w);
                    sum += rgb*cover*through;
                    through *= 1.0-cover;
                }
            }
        }
    }
    var sunward: f32 = sat(0.391-0.711*ray.x);
    var light: vec3f = sum;
    light += vec3f(0.067,0.041,0.029)*sunward*(1.0-through)*uniforms.sunlight;
    return vec4f(light,1.0-through);
}

// Keep each column of the original camera. Near the eye every scan
// line is sampled. Above this point the same stalks occupy less area,
// so advance along their long axis and reconstruct between samples.
fn draw(pixel: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(depthTex,0));
    var hinge: f32 = floor(size.y*0.129)+0.5;
    var row: f32 = pixel.y+max(0.0,pixel.y-hinge);
    // Interlace adjacent columns past the transition. Every missing
    // sample then has a measured neighbour on all four sides.
    if (pixel.y>hinge) { row -= fract(floor(pixel.x)*0.5)*2.0; }
    if (row>=size.y) { return vec4f(0.0); }
    var d: f32 = textureLoad(depthTex,vec2i(vec2f(pixel.x,row)),0).x;
    if (!rigChanged() && d>=10.63) { return vec4f(0.0); }
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(vec2f(pixel.x,row)/size);
    // Transform the eye once, outside the per-blade traversal.
    eye.x -= columnOffset()/32.0;
    // Conventional views can skip all of the tilted-plane math.
    // Specialize the same blade integrator with a constant argument.
    if (ray.z>=0.51 && eye.y>=0.812) { return pollen(eye,ray,d,false); }
    var farPlants: vec4f = pollen(eye,ray,d,true);
    // The nearest stalks can project beyond the skyline of a bank.
    // In that case the ground depth belongs to the next hill.
    if (eye.y<0.812 && d>1.32 && ray.y<0.73) {
        var tips: vec4f = pollen(eye,ray,1.24,true);
        tips *= smoothstep(1.32,2.41,d)*(1.0-smoothstep(0.361,0.812,eye.y));
        return tips+(1.0-tips.a)*farPlants;
    }
    return farPlants;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
