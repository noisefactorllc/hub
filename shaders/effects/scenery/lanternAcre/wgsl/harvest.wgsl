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
    draft: f32,
    flame: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var riceTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;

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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }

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

fn shotEye() -> vec3f {
    var t: f32 = clockPhase();
    return vec3f(0.774*(uniforms.travel-0.5),1.282+0.321*(uniforms.altitude-0.5)+0.066*sin(t),0.882*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0);
    if (eye.y<0.99) { eye.y = 0.55+0.1936/(1.43-eye.y); }
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var portrait: f32 = 1.0-smoothstep(0.631,1.466,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = turn((uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.131),0.013*sin(t*2.0));
    if (rigChanged()) { p *= rigFov(); }
    var yz: vec2f = turn(vec2f(p.y,0.961+0.04*portrait),-0.009+0.018*cos(t+0.1)+0.051*portrait);
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.082*(uniforms.travel-0.5)+0.119*portrait);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn curveError(p: vec2f, v: vec2f, k: f32, u: f32) -> f32 {
    var gap: vec2f = p+u*(v-vec2f(0.0,u*k));
    return dot(gap,gap);
}

// Find a projected point on the leaf. Both branches of a grain head
// are visible where it bends over, even if the curve is nearly vertical.
fn closestArc(p: vec2f, v: vec2f, k: f32) -> f32 {
    if (k<0.00005) { return sat(-dot(p,v)/max(0.00000001,dot(v,v))); }
    var base: f32 = sat(-p.x*flank(v.x)/max(0.00001,abs(v.x)));
    var h: f32 = 0.5*v.y/k;
    var dx: f32 = sqrt(max(0.0,h*h+p.y/k));
    var a: f32 = sat(h-dx);
    var b: f32 = sat(h+dx);
    var u: f32 = base;
    if (curveError(p,v,k,a)<curveError(p,v,k,u)) { u = a; }
    if (curveError(p,v,k,b)<curveError(p,v,k,u)) { u = b; }
    for (var k2: i32 = 0; k2<2; k2++) {
        var gap: vec2f = p+u*(v-vec2f(0.0,u*k));
        var dir: vec2f = v-vec2f(0.0,2.0*k*u);
        u = sat(u-dot(gap,dir)/max(0.000001,dot(dir,dir)));
    }
    return u;
}

fn shoots(eye: vec3f, ray: vec3f, scene: vec4f, panel: i32, nominal: vec3f, motion: f32) -> vec4f {
    if (!rigChanged() && abs(ray.z)<0.00001) { return scene; }
    var slope: vec2f = ray.xy/max(ray.z,0.05);
    var cell: vec2f = floor(slope*vec2f(32.0,48.0)+vec2f(64.0,48.0));
    var acrossRay: vec3f = vec3f(1.0,0.0,0.0);
    var upRay: vec3f = vec3f(0.0,1.0,0.0);
    var spatial: f32 = 0.0;
    if (rigChanged()) {
        var facing: vec3f = nominal;
        var mag: vec3f = abs(facing);
        var face: i32 = 0;
        if (mag.x>mag.z && mag.x>=mag.y) {
            facing = facing.zyx;
            face = 2;
        } else if (mag.y>mag.z) {
            facing = facing.xzy;
            face = 4;
        }
        if (facing.z<0.0) { face++; }
        var size: vec2f = vec2f(32.0,48.0);
        var tile: vec2f = floor((0.5*facing.xy/abs(facing.z)+vec2f(0.5))*size);
        var block: vec2f = vec2f(f32(face%4),f32(face/4))*size;
        cell = clamp(tile,vec2f(0.0),size-vec2f(1.0))+block;
        // A horizontal basis perpendicular to the ray keeps all of
        // the sag in the other coordinate. At the pole it vanishes.
        var horiz: f32 = length(ray.xz);
        if (horiz>0.000001) { acrossRay = vec3f(ray.z,0.0,-ray.x)/horiz; }
        upRay = cross(ray,acrossRay);
        spatial = max(motion,1.0-smoothstep(0.5,0.66,ray.z));
    }
    var crop: vec4f = scene;
    var t: f32 = clockPhase();
    var aa: f32 = 1.39/min(uniforms.resolution.y,uniforms.resolution.x*1.131);
    if (rigChanged()) { aa *= rigFov(); }
    for (var layer: i32 = 0; layer<2; layer++) {
        var words: vec4f = vec4f(1048575.0);
        if (rigChanged() || (ray.z>0.0 && cell.x>=0.0 && cell.y>=0.0 && cell.x<128.0 && cell.y<96.0)) {
            words = textureLoad(binsTex,vec2i(cell)+vec2i(0,96*(panel+layer)),0);
        }
        for (var lane: i32 = 0; lane<4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j<20; j++) {
                if (bits==0u) { break; }
                var i: i32 = 80*layer+20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var a: vec4f = textureLoad(riceTex,vec2i(0,i),0);
                var b: vec4f = textureLoad(riceTex,vec2i(1,i),0);
                var origin: vec3f = a.xyz-eye;
                var p: vec2f = origin.xy-slope*origin.z;
                var v: vec2f = b.xy-slope*b.z;
                var sag: f32 = b.w;
                if (spatial>0.0) {
                    var foot: vec2f = vec2f(dot(origin,acrossRay),dot(origin,upRay));
                    var drift: vec2f = vec2f(dot(b.xyz,acrossRay),dot(b.xyz,upRay));
                    if (spatial>=1.0) {
                        p = foot;
                        v = drift;
                        sag *= upRay.y;
                    } else {
                        p = mix(p,foot,spatial);
                        v = mix(v,drift,spatial);
                        sag *= mix(1.0,upRay.y,spatial);
                    }
                }
                var u: f32 = closestArc(p,v,sag);
                var dist: f32 = (origin.z+u*b.z)/max(0.05,ray.z);
                if (spatial>0.0) {
                    var point: vec3f = origin+u*(b.xyz-vec3f(0.0,u*b.w,0.0));
                    if (spatial>=1.0) { dist = dot(point,ray); }
                    else { dist = mix(dist,dot(point,ray),spatial); }
                } else if (!rigChanged()) {
                    dist = (origin.z+u*b.z)/ray.z;
                }
                var blur: f32 = min(0.0039,aa*dist+0.0019*abs(2.0+uniforms.focus*1.43-dist));
                if (dist<=0.0 || dist>=crop.a || eye.y+dist*ray.y<0.0) { continue; }
                var gap: vec2f = p+u*(v-vec2f(0.0,u*sag));
                var across: f32 = length(gap);
                if (across>a.w+blur) { continue; }
                var seed: vec4f = textureLoad(riceTex,vec2i(2,i),0);
                var tangent: vec2f = v-vec2f(0.0,2.0*u*sag);
                var dir: f32 = flank(tangent.y*gap.x-tangent.x*gap.y);
                var arc: f32 = across*dir;
                var side: f32 = arc/a.w;
                var sway: f32 = 0.53+0.451*cos(u*6.01+t+seed.x*21.07);
                var wide: f32 = a.w*(0.36+0.64*sway)*pow(max(0.0,1.0-u),0.39);
                if (i<24) { wide = a.w*(1.0-0.43*u); }
                var r: f32 = arc/max(0.0001,wide);
                var light: f32 = sat(0.17+0.573*seed.y+0.34*u);
                var vein: f32 = 0.497+0.42*sq(sin(r*13.81))+0.267*ridge(r,0.083);
                var back: f32 = smoothstep(0.22,0.97,u);
                var catchLight: f32 = ridge(r-0.81,0.19)*back*light;
                var green: vec3f = mix(vec3f(0.011,0.021,0.002),vec3f(0.143,0.223,0.019),sat(vein*light*light));
                green += vec3f(0.171,0.141,0.009)*back*seed.y*sq(sat(r*0.5+0.49));
                green += vec3f(0.137,0.084,0.007)*light*sat(u+0.03)*vein*seed.z;
                green += vec3f(0.169,0.26,0.391)*catchLight;
                var edge: f32 = across-wide;
                if (i<12) {
                    var cap: f32 = 0.21+0.787*pow(sat(sin(3.14159*u)),0.444);
                    var f: f32 = u*(23.0+8.0*seed.z);
                    var h: f32 = hashCell(vec2i(vec2f(floor(f),f32(i))));
                    var k: f32 = 0.269*flank(h-0.5);
                    var grain: vec2f = vec2f((fract(f)-0.5)*1.73,side*2.19+k*cap);
                    grain.y += k*grain.x;
                    var grainD: f32 = length(grain)-0.799*cap;
                    var kernel: vec2f = vec2f(2.0*(fract(f+0.42)-0.5),2.19*side-k*2.31*cap);
                    kernel.y -= 0.87*kernel.x;
                    var inner: f32 = length(kernel)-0.701*cap;
                    if (inner<grainD) { grain = kernel; grainD = inner; }
                    edge = min(across-0.0037,grainD*a.w*0.5);
                    var hull: f32 = sat(0.47+0.537*grain.y+0.29*h);
                    green = mix(vec3f(0.021,0.027,0.006),vec3f(0.454,0.381,0.077),hull*hull);
                    green *= (0.61+0.389*h)*(0.441+0.609*smoothstep(-0.81,-0.057,grain.x));
                    green += vec3f(0.141,0.211,0.333)*ridge(grain.y-0.25,0.21)*ridge(grain.x+0.1,0.57);
                }
                var pearl: f32 = hashCell(vec2i(vec2f(floor(u*9.31),f32(i)+1.0)));
                var wet: f32 = ridge(fract(u*9.31)-0.417,0.053)*ridge(r-0.67,0.281)*smoothstep(0.74,0.97,pearl);
                green += vec3f(0.41,0.81,0.94)*wet*pow(sat(sway),5.0);
                var opacity: f32 = 1.0-smoothstep(-blur,blur,edge);
                if (dist>6.0 && motion>0.0) {
                    var cover: f32 = sat((wide+0.006)/max(0.0001,aa*dist));
                    opacity *= mix(1.0,cover,motion*smoothstep(6.0,18.0,dist));
                }
                if (opacity>0.021) {
                    crop = vec4f(mix(crop.rgb,green,opacity),dist);
                }
            }
        }
    }
    return crop;
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var scene: vec4f = textureLoad(worldTex,pixel,0);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var motion: f32 = 0.0;
    if (rigChanged()) {
        var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        motion = smoothstep(0.0,0.64,length(eye-shotEye())+1.9*tilt+abs(rigFov()-1.0));
    }
    var direct: vec4f = shoots(eye,ray,scene,0,ray,motion);
    if (direct.a<scene.a || (scene.a>6.0 && motion<=0.0) || ray.y>=-0.001) { return direct; }
    var contact: vec3f = eye+ray*scene.a;
    var tolerance: f32 = 0.007;
    if (rigChanged()) { tolerance = max(tolerance,min(0.06,eye.y*0.00051)); }
    if (abs(contact.y)>tolerance) { return direct; }
    var nominal: vec3f = vec3f(ray.x,-ray.y,ray.z);
    var mirror: vec3f = vec3f(eye.x,-eye.y,eye.z);
    var advance: f32 = 0.0;
    var reach: f32 = 18.0;
    if (motion>0.0) {
        // Reconstruct the plane before perturbing the ray, so the roots
        // and their reflections share a contact point at grazing angles.
        var poolT: f32 = eye.y/nominal.y;
        advance = motion*poolT;
        var pool: vec3f = vec3f(eye.x+ray.x*poolT,0.0,eye.z+ray.z*poolT);
        contact = mix(contact,pool,motion);
        mirror = mix(mirror,pool,motion);
        reach = mix(18.0,314.0,motion);
    }
    // Local catspaws corrugate the virtual stems at their waterline.
    var t: f32 = clockPhase();
    var wave: vec2f = contact.xz*vec2f(21.0,46.0)+vec2f(cos(t),sin(t));
    var ripple: f32 = noise2(wave)-0.5;
    var reflected: vec3f = normalize(vec3f(ray.x+0.008*ripple,-ray.y+0.021*(noise2(wave.yx)-0.5),ray.z));
    if (motion>0.0 && reflected.y<0.001) {
        reflected = normalize(vec3f(reflected.x,0.001,reflected.z));
    }
    var wet: vec4f = shoots(mirror,reflected,vec4f(scene.rgb,reach-advance),2,nominal,motion);
    var water: vec3f = scene.rgb;
    if (wet.a<reach-advance) {
        var blur: f32 = smoothstep(0.0,1.21,abs(scene.a-(wet.a+advance)));
        var shade: f32 = 0.93-0.51*blur;
        water = mix(water,wet.rgb*vec3f(0.59,0.61,0.73),shade);
    }
    var p: vec2f = contact.xz;
    var dist: f32 = min(length(p-vec2f(-1.87,1.88)),min(length(p-vec2f(-0.739,1.93)),length(p-vec2f(0.651,2.42))));
    var caustic: f32 = cos(74.1*dist-5.0*t+0.73*ripple);
    water *= mix(0.35+0.13*caustic,1.0,smoothstep(0.04,0.39,dist));
    water += vec3f(0.013,0.043,0.071)*ridge(caustic-0.81,0.16)*ridge(dist-0.17,0.261);
    if (scene.a>6.0) { water = mix(scene.rgb,water,motion); }
    return vec4f(water,scene.a);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw((floor(vec2f(uv.x,1.0-uv.y)*uniforms.resolution)+vec2f(0.5))/uniforms.resolution);
}
