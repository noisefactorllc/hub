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
@group(0) @binding(1) var depthTex: texture_2d<f32>;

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

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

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

struct Canopy {
    @location(0) outPasture: vec4f,
    @location(1) outCover: vec4f,
}
fn farPasture(eye: vec3f, ray: vec3f, distanceIn: f32, shadow: f32, lift: f32) -> Canopy {
    // The near atlas ends at a rectangle. Cross over to the same
    // curved planting lines before its last rows leave the view.
    if (eye.y<=0.71 || ray.y>=-0.001) { return Canopy(vec4f(0.0),vec4f(distanceIn,1.0,0.0,0.0)); }
    // The crowns shade the near ground and the meadow alike.
    var shade: f32 = 1.0-0.58*shadow*lift*smoothstep(0.71,1.1,eye.y);
    var cover: f32 = 1.0;
    if (distanceIn<91.0) {
        var hit: vec2f = eye.xz+distanceIn*ray.xz;
        var width: f32 = abs(hit.x-columnOffset()/32.0);
        var span: f32 = abs(hit.y-anchor()/32.0-12.0);
        cover = max(smoothstep(11.7,17.72,width),smoothstep(6.9,11.3,span));
        cover = max(cover,smoothstep(25.0,33.0,distanceIn));
        cover *= smoothstep(4.0,11.0,distanceIn);
        if (cover==0.0) { return Canopy(vec4f(0.0),vec4f(distanceIn,shade,0.0,0.0)); }
    }
    var reach: f32 = (eye.y-0.71)/(-ray.y);
    var horizon: f32 = 145.0+eye.y*9.3;
    if (reach>=horizon) { return Canopy(vec4f(0.0),vec4f(distanceIn,shade,0.0,0.0)); }
    var ground: vec2f = eye.xz+reach*ray.xz;
    var rise: f32 = 0.46+0.23*sin(ground.x*0.19+cp(ground.y))+0.14*cos(ground.x*0.39-2.0*cp(ground.y));
    var rel: f32 = ground.y-rail().z;
    rise += 0.36*smoothstep(5.0,17.0,abs(rel))*(1.0-smoothstep(21.0,32.0,abs(rel)));
    var depth: f32 = (eye.y-rise)/(-ray.y);
    var p: vec2f = eye.xz+ray.xz*depth;
    var x: f32 = p.x;
    var z: f32 = p.y-rail().z;
    var a: f32 = cp(p.y);
    var flow: f32 = ribbon(p.y);
    var contour: f32 = x-flow-1.479*smoothstep(3.0,14.0,z)+0.146*sin(0.739*x+2.0*a)+0.087*sin(0.811*x-a);
    var lane: f32 = contour/1.077;
    var ravine: f32 = x+4.541+0.903*cos(2.0*a);
    if (ravine<0.0) { lane = p.y*1.375+0.37*sin(x*1.09)+0.616*x+0.29*sin(a); }
    var cone: f32 = depth*rigFov()/(uniforms.resolution.y*max(0.12,-ray.y));
    var visible: f32 = 1.0-smoothstep(0.12,0.71,cone);
    var petal: f32 = tile(p*vec2f(17.13,21.0),vec2f(512.0,504.0));
    var rows: f32 = 0.55-0.34*visible*cos(6.2831853*lane+0.45*(petal-0.5));
    var grain: f32 = tile(p*vec2f(3.91,4.0),vec2f(512.0,96.0));
    var tuft: f32 = tile(p*vec2f(0.81,0.75),vec2f(512.0,18.0));
    var detail: f32 = tile(p*vec2f(5.61,5.5),vec2f(512.0,132.0));
    var hill: f32 = 0.58+0.12*sin(x*0.41-a)+0.16*tuft+0.32*grain+0.46*(petal-0.3)+0.16*(detail-0.44);
    hill = mix(0.78+0.21*tuft,hill,1.0-smoothstep(0.09,0.54,cone));
    var field: vec3f = mix(vec3f(0.049,0.023,0.028),vec3f(0.248,0.129,0.185),rows);
    var color: vec3f = hill*field;
    var air: f32 = (0.21+0.36*uniforms.haze)*(1.0-exp(-0.013*max(0.0,depth-14.0)));
    color = mix(color,vec3f(0.41,0.284,0.292),air);
    var blend: f32 = lift*cover*(1.0-smoothstep(horizon*0.87,horizon,reach));
    var soil: f32 = min(distanceIn,depth);
    return Canopy(vec4f(color*shade,blend),vec4f(mix(distanceIn,soil,blend),shade,0.0,0.0));
}

fn draw(uv: vec2f) -> Canopy {
    if (!rigChanged()) { return Canopy(vec4f(0.0),vec4f(0.0)); }
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var terrain: f32 = textureLoad(depthTex,vec2i(uv*vec2f(textureDimensions(depthTex,0))),0).x;
    // Clip against the canopy and each planting strip in world space.
    // A grazing ray can cross many trees in the same strip.
    var shadow: f32 = 0.0;
    var attenuation: f32 = smoothstep(0.3,3.0,distance(eye,rail()));
    if (attenuation<=0.0) { return Canopy(vec4f(0.0),vec4f(terrain,1.0,0.0,0.0)); }
    var best: f32 = terrain;
    var groundT: f32 = min(best,(eye.y-0.52)/max(0.01,-ray.y));
    var groundXZ: vec2f = eye.xz+groundT*ray.xz;
    var lighting: vec2f = vec2f(0.0);
    var first: f32 = 0.0;
    var last: f32 = min(best,73.0);
    if (eye.y>4.02) { first = (eye.y-4.02)/max(0.00001,-ray.y); }
    if (ray.y<0.0) { last = min(last,eye.y/(-ray.y)); }
    if (ray.y>0.0) { last = min(last,(4.02-eye.y)/ray.y); }
    var dx: f32 = max(abs(ray.x),0.00001);
    if (attenuation>=0.15 && first<=last) {
        for (var flank: i32 = 0; flank<2; flank++) {
            var side: f32 = 1.0-2.0*f32(flank);
            var sx: f32 = side*eye.x;
            var vx: f32 = side*ray.x;
            if (max(sx+first*vx,sx+last*vx)<16.3 || min(sx+first*vx,sx+last*vx)>32.9) { continue; }
            for (var stepX: i32 = 0; stepX<9; stepX++) {
                var band: i32 = stepX;
                if (vx<0.0) { band = 8-stepX; }
                var row: f32 = 18.1+f32(band)*1.62;
                var span: f32 = row-sx;
                if (vx<0.0) { span = -span; }
                var enter: f32 = max(first,(span-1.79)/dx);
                var leave: f32 = min(min(best,last),(span+1.79)/dx);
                if (enter>leave) { continue; }
                var nearZ: f32 = eye.z+ray.z*enter;
                var farZ: f32 = eye.z+ray.z*leave;
                var along: f32 = 1.0;
                if (ray.z<0.0) { along = -1.0; }
                var column: f32 = floor((nearZ-1.37*along)/1.5);
                for (var j: i32 = 0; j<53; j++) {
                    var targetZ: f32 = column+f32(j)*along;
                    if (((targetZ+0.5)*1.5-farZ)*along>1.89) { break; }
                    var id: f32 = targetZ-16.0*floor(targetZ/16.0);
                    var seed: f32 = hashCell(vec2i(i32(id),band+i32(side)*19));
                    var r: f32 = fract(seed*79.17);
                    var g: f32 = fract(seed*137.79);
                    var z: f32 = (targetZ+0.21+0.58*g)*1.5;
                    var margin: f32 = 19.8+1.86*sin(cp(z)+side)+1.47*cos(2.0*cp(z)+1.13);
                    var scale: f32 = smoothstep(margin-2.3,margin+1.3,row+0.57*g);
                    if (scale<0.07 || r<0.071) { continue; }
                    var h: f32 = (1.25+1.69*seed)*sqrt(scale);
                    var size: vec3f = vec3f(0.61+0.44*r,0.32+h*0.46,0.61+0.41*g);
                    var center: vec3f = vec3f(side*(row+0.63*r-0.38),0.32+0.47*h*attenuation,z);
                    var shade: vec2f = (groundXZ-center.xz-vec2f(0.38*h,-0.15*h))/vec2f(1.69,1.22);
                    shadow = max(shadow,attenuation*(1.0-smoothstep(39.0,73.0,groundT))*(1.0-smoothstep(0.13,1.29,dot(shade,shade))));
                    // Only the leaf texture follows the cross section. The
                    // ellipsoid, normal, sunlight and specular rim stay in world space.
                    let localEye = eye-center;
                    let origin = localEye/size;
                    let dir = ray/size;
                    let invD = 1.0/dot(dir,dir);
                    let t = -dot(origin,dir)*invD;
                    let delta = origin+t*dir;
                    let d2 = dot(delta,delta);
                    if (d2>1.69 || t<0.0 || t>best+1.3*max(size.x,size.y)) { continue; }
                    let axis = vec2f(-localEye.z,localEye.x)*inverseSqrt(max(0.000001,dot(localEye.xz,localEye.xz)));
                    let pt = localEye+length(localEye)*ray;
                    let plane = vec2f(dot(pt.xz,axis)*1.1835,pt.y)+vec2f(seed*23.1);
                    let cluster = noise2(plane*11.33);
                    let foliage = noise2(plane*73.91);
                    let tips = noise2(plane*163.63);
                    let fill = attenuation*smoothstep(1.0,1.8,length(origin))*(1.0-smoothstep(39.0,73.0,t));
                    // Thin the silhouette instead of mixing the sky through opaque leaves.
                    let radius = fill*(0.387+0.51*cluster+0.371*foliage+0.36*tips);
                    if (d2>radius*radius) { continue; }
                    let front = t-sqrt(max(0.0,(radius*radius-d2)*invD));
                    if (front<=0.0 || front>=best) { continue; }
                    best = front;
                    farZ = eye.z+ray.z*front;
                    let normal = normalize((origin+front*dir)/size);
                    let light = sat(dot(normal,vec3f(-0.919,0.371,0.099))*0.787+0.249);
                    let rim = smoothstep(0.457,1.05,d2);
                    let gold = sat(0.91*foliage+0.56*tips+0.381*cluster-0.443);
                    let sparkle = sat(-delta.x+delta.y*0.293)*rim*(0.193+0.771*foliage);
                    var keyLight: f32 = (0.139+light+0.33*rim)*gold*gold;
                    // Store the tree's hash coordinates in the integer parts.
                    // Sparkle stays below one and keyLight below two.
                    lighting = vec2f(id+sparkle,f32(band+i32(side)*19)+0.5*keyLight);
                }
            }
        }
    }
    if (best<terrain) {
        var col: vec3f = vec3f(0.0);
        var d: f32 = best;
        // Recover the per-tree tint without reducing either depth's precision.
        var g: f32 = fract(hashCell(vec2i(floor(lighting)))*137.79);
        var sparkle: f32 = fract(lighting.x);
        var direct: f32 = 2.0*fract(lighting.y)*(0.61+0.66*uniforms.sunlight);
        var brush: vec3f = vec3f(0.0194,0.0304,0.0131)+vec3f(0.376,0.193,0.023)*sparkle+vec3f(0.283,0.293,0.057)*direct;
        var foot: f32 = smoothstep(0.13,0.89,eye.y+d*ray.y);
        col = brush*vec3f(0.84,0.81,0.89)*(0.46+0.46*foot)*(0.68+0.47*g);
        col += vec3f(0.083,0.044,0.059)*(0.35+uniforms.haze)*smoothstep(7.0,49.0,d);
        return Canopy(vec4f(col,1.0),vec4f(best,1.0,1.0,0.0));
    }
    return farPasture(eye,ray,terrain,shadow,attenuation);
}

@fragment
fn main(@location(0) uv: vec2f) -> Canopy {
    return draw(vec2f(uv.x,1.0-uv.y));
}
