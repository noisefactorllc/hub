// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    palette: f32,
    light: f32,
    inclination: f32,
    precession: f32,
    corona: f32,
    incense: f32,
    polish: f32,
    dust: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sceneTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn rnd(j: f32) -> f32 {
    return hashCell(vec2i(vec2f(j,87.0)));
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(p: vec2f) -> f32 {
    var q: vec2f = p;
    var a: f32 = 0.52;
    var h: f32 = 0.0;
    for (var i: i32 = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2f(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2f(3.75);
        a *= 0.5;
    }
    return h;
}

fn sq(x: f32) -> f32 {
    return x*x;
}

fn unit(a: f32) -> vec2f {
    return vec2f(cos(a),sin(a));
}

fn box(p: vec2f, h: vec2f) -> f32 {
    var q: vec2f = abs(p)-h;
    return min(max(q.x,q.y),0.0)+length(max(q,vec2f(0.0)));
}

fn ink(d: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(-aa,aa,d);
}

fn glow(r: f32, s: f32) -> f32 {
    return 1.0/(1.0+sq(r/s));
}

fn scaleView() -> f32 {
    return max(1.0/uniforms.resolution.y,1.12/uniforms.resolution.x);
}

fn view(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*scaleView();
}

fn film(c: vec3f) -> vec3f {
    var x: vec3f = max(c,vec3f(0.0));
    var mapped: vec3f = x*(x*2.51+vec3f(0.03))/(x*(2.43*x+vec3f(0.59))+vec3f(0.14));
    return sqrt(clamp(mapped,vec3f(0.0),vec3f(1.0)));
}

fn sampleScene(pixel: vec2f) -> vec3f {
    var size: vec2i = vec2i(textureDimensions(sceneTex,0));
    var q: vec2f = pixel*vec2f(size)/uniforms.resolution-vec2f(0.5);
    var f: vec2f = fract(q);
    var i: vec2i = clamp(vec2i(floor(q)),vec2i(0),size-vec2i(1));
    var j: vec2i = clamp(vec2i(floor(q))+vec2i(1),vec2i(0),size-vec2i(1));
    return mix(mix(textureLoad(sceneTex,i,0).rgb,textureLoad(sceneTex,vec2i(j.x,i.y),0).rgb,f.x),
               mix(textureLoad(sceneTex,vec2i(i.x,j.y),0).rgb,textureLoad(sceneTex,j,0).rgb,f.x),f.y);
}

// The rose window is on the far wall. Turn the camera up slightly
// so the verticals converge as the eye moves down the aisle.
@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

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

fn roseView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    return vec3f(0.35*(uniforms.travel-0.5),-0.087+0.134*(uniforms.altitude-0.5),1.0-0.96/(0.82+0.31*uniforms.approach));
}

fn pitch() -> vec2f {
    return unit(0.096+0.014*(uniforms.altitude-0.5));
}


// The two ends of the nave share the same bay spacing and glazing.
// Keep the wall and its reflection in one longitudinal frame.
fn aisleRay(pixel: vec2f) -> vec3f {
    var s: vec2f = view(pixel)*rigFov();
    var cs: vec2f = pitch();
    var axis: vec3f = vec3f(s.x,cs.x*s.y+0.96*cs.y,0.96*cs.x-cs.y*s.y);
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn eyePoint(pixel: vec2f) -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),0.16);
    // Keep the dolly clear of the piers and the suspended instrument.
    var crossAisle: f32 = max(abs(eye.x)-0.18,0.0);
    eye.x = sign(eye.x)*(min(abs(eye.x),0.18)+crossAisle/(1.0+8.31*crossAisle));
    var lift: f32 = max(eye.y-0.23,0.0);
    eye.y = max(-0.171,min(0.23,eye.y)+lift/(1.0+4.61*lift));
    var pushZ: f32 = max(abs(eye.z)-0.56,0.0);
    eye.z = sign(eye.z)*(min(abs(eye.z),0.56)+pushZ/(1.0+3.38*pushZ));
    if (aisleRay(pixel).z<0.0) { eye.z = -eye.z; }
    return eye;
}

fn projectAt(pointOnWall: vec3f, eye: vec3f, pixel: vec2f) -> vec2f {
    var ray: vec3f = pointOnWall-eye;
    if (aisleRay(pixel).z<0.0) { ray.z = -ray.z; }
    var local: vec3f = (viewMatrix * vec4f(ray.x,ray.y,-ray.z,0.0)).xyz;
    var cs: vec2f = pitch();
    var plane: vec2f = vec2f(local.x,cs.x*local.y+cs.y*local.z);
    var depth: f32 = max(0.001,cs.y*local.y-cs.x*local.z);
    return 0.5*uniforms.resolution+(0.96/(depth*rigFov()*scaleView()))*plane;
}

fn nave(pixel: vec2f) -> vec2f {
    if (rigChanged()) {
        var axis: vec3f = aisleRay(pixel);
        var origin: vec3f = eyePoint(pixel);
        return origin.xy+axis.xy*((1.0-origin.z)/max(0.001,abs(axis.z)));
    }
    var s: vec2f = view(pixel);
    var cs: vec2f = pitch();
    var eye: vec3f = eyePoint(pixel);
    var ray: vec2f = vec2f(s.x,cs.x*s.y+0.96*cs.y)/max(0.08,0.96*cs.x-cs.y*s.y);
    return eye.xy+ray*(1.0-eye.z);
}
// Project a reflected world point back into the lit nave buffer.
fn project(pt: vec3f, eye: vec3f) -> vec2f {
    var v: vec3f = pt-eye;
    var cs: vec2f = pitch();
    var s: vec2f = vec2f(v.x,cs.x*v.y-cs.y*v.z)/max(0.001,dot(v.yz,cs.yx));
    return 0.5*uniforms.resolution+0.96*s/scaleView();
}

// A hit carries world depth, section radius, face orientation and coverage.
// Fold heights below the pavement across it. The reflected ray can then
// meet the very same stone as the direct ray, including the plinth.
fn drum(hit: vec4f, chord: vec3f, rise: vec2f, band: vec2f, radius: f32, aa: f32) -> vec4f {
    if (chord.y>radius+aa) { return hit; }
    var halfSpan: f32 = sqrt(max(0.0,sq(radius)-sq(chord.y)))*chord.z;
    var front: f32 = chord.x-halfSpan;
    if (front>=hit.x) { return hit; }
    var y: f32 = rise.x+rise.y*front;
    var h: f32 = abs(y);
    var dy: f32 = (2.0*step(0.0,y)-1.0)*rise.y;
    var cap: f32 = 0.0;
    if (h<band.x || h>band.y) {
        // The ray can still strike the annular ledge from above or below.
        if (abs(dy)<0.000001) { return hit; }
        var shift: f32 = (clamp(h,band.x,band.y)-h)/dy;
        if (shift<0.0 || shift>2.0*halfSpan || front+shift>=hit.x) { return hit; }
        front += shift;
        cap = -(2.0*step(0.0,dy)-1.0);
    }
    var mask: f32 = ink(chord.y-radius,aa);
    return vec4f(front,radius,cap,max(mask,hit.w));
}

// A transverse arch is a pointed annulus extruded along the aisle.
// If the front is open, intersect its circular soffit or outer curve.
fn vault(hit: vec4f, eye: vec3f, ray: vec3f, bayZ: f32, aa: f32) -> vec4f {
    var nearZ: f32 = bayZ-0.039;
    var thickness: f32 = 0.078;
    // At a crossing, begin at the lens or the springing line. The
    // near face of the arch can be behind the eye or below the impost.
    if (eye.z>bayZ-0.069 && rigChanged()) {
        nearZ = max(nearZ,eye.z);
        if (eye.y+ray.y*(nearZ-eye.z)<0.226) {
            if (ray.y<=0.0) { return hit; }
            nearZ = eye.z+(0.226-eye.y)/ray.y;
        }
        thickness = bayZ+0.039-nearZ;
        if (thickness<=0.0) { return hit; }
    }
    if (nearZ>=hit.x) { return hit; }
    var wall: vec2f = eye.xy+ray.xy*(nearZ-eye.z);
    // The two inside curves meet at a cusp. Solve each half when the
    // ray crosses the centre line within the thickness of the arch.
    var v: vec2f = vec2f(abs(wall.x)+0.11,wall.y-0.226);
    if (eye.z>bayZ-0.069 && rigChanged()) { v.y = max(0.0,v.y); }
    if (v.y+max(0.0,thickness*ray.y)< -aa) { return hit; }
    var d: f32 = length(v)-0.494;
    if (abs(d)<0.042 && v.y>=0.0) {
        return vec4f(nearZ,-0.494,0.0,1.0);
    }
    var outer: f32 = (2.0*step(0.0,d)-1.0);
    var radius: f32 = 0.494+0.042*outer;
    var k: f32 = dot(ray.xy,ray.xy);
    if (k<1e-7) { return hit; }
    var endX: f32 = wall.x+ray.x*thickness;
    var side: f32 = 2.0*step(0.0,wall.x)-1.0;
    for (var i: i32 = 0; i<2; i++) {
        var center: vec2f = vec2f(side*wall.x+0.11,v.y);
        var b: f32 = center.x*side*ray.x+center.y*ray.y;
        var delta: f32 = b*b-k*(dot(center,center)-radius*radius);
        if (delta>0.0) {
            var dz: f32 = (-b-outer*sqrt(delta))/k;
            if (dz>=0.0 && dz<=thickness && nearZ+dz<hit.x && v.y+ray.y*dz>=0.0 && side*(wall.x+ray.x*dz)>=0.0) {
                return vec4f(nearZ+dz,-radius,outer,ink(dz-thickness,aa));
            }
        }
        if (side*endX>=0.0) { break; }
        side = -side;
    }
    return hit;
}

fn bayHit(eye: vec3f, ray: vec3f, bayZ: f32, aa: f32) -> vec4f {
    var hit: vec4f = vec4f(2.0,0.0,0.0,0.0);
    var atBay: vec2f = eye.xy+ray.xy*(bayZ-eye.z);
    var x: f32 = abs(atBay.x)-0.384;
    // Within a pier's depth interval the bay plane may lie behind the
    // eye. The eye is always between the two rows of shafts.
    var crossing: bool = eye.z>bayZ-0.069 && rigChanged();
    var pierSide: f32 = 2.0*step(0.0,atBay.x)-1.0;
    if (crossing) {
        pierSide = 2.0*step(0.0,ray.x)-1.0;
        x = pierSide*atBay.x-0.384;
    }
    var inv: f32 = inverseSqrt(1.0+ray.x*ray.x);
    var across: f32 = abs(x)*inv;
    if (across<0.067+aa) {
        var mid: f32 = bayZ-x*pierSide*ray.x*inv*inv;
        var chord: vec3f = vec3f(mid,across,inv);
        var rise: vec2f = vec2f(eye.y+0.209-eye.z*ray.y,ray.y);
        hit = drum(hit,chord,rise,vec2f(0.0,0.017),0.058,aa);
        hit = drum(hit,chord,rise,vec2f(0.017,0.031),0.052,aa);
        hit = drum(hit,chord,rise,vec2f(0.031,0.044),0.043,aa);
        hit = drum(hit,chord,rise,vec2f(0.044,0.376),0.030,aa);
        // Engaged shafts are independent cylinders, including in the floor.
        if (across<0.039+aa) {
            for (var j: i32 = 0; j<8; j++) {
                var azimuth: f32 = f32(j)*0.785398163;
                var joint: vec2f = unit(azimuth)*0.028;
                var depth: f32 = bayZ+joint.y;
                var side: f32 = pierSide;
                var q: f32 = x-joint.x+side*joint.y*ray.x;
                var center: f32 = depth-q*side*ray.x*inv*inv;
                var cut: vec3f = vec3f(center,abs(q)*inv,inv);
                var member: vec4f = drum(hit,cut,rise,vec2f(0.044,0.376),0.0096,aa);
                if (member.x<hit.x) { hit = vec4f(member.xy,azimuth,max(hit.w,member.w)); }
                else if (abs(rise.x+rise.y*center)>=0.044 && abs(rise.x+rise.y*center)<=0.376) {
                    hit.w = max(hit.w,ink(cut.y-0.0096,aa));
                }
            }
        }
        hit = drum(hit,chord,rise,vec2f(0.376,0.389),0.044,aa);
        hit = drum(hit,chord,rise,vec2f(0.389,0.423),0.051,aa);
        hit = drum(hit,chord,rise,vec2f(0.423,0.438),0.058,aa);
    }
    if (crossing) {
        // Test each side of the pavement separately: at grazing angles
        // the bay centre no longer identifies the visible half.
        var reach: f32 = bayZ+0.039-eye.z;
        var endY: f32 = eye.y+reach*ray.y;
        if (reach>0.0 && max(eye.y,endY)>=0.226) {
            hit = vault(hit,eye,ray,bayZ,aa);
        }
        if (reach>0.0 && endY<=-0.644) {
            var mirrorEye: vec3f = vec3f(eye.x,-0.418-eye.y,eye.z);
            hit = vault(hit,mirrorEye,vec3f(ray.x,-ray.y,1.0),bayZ,aa);
        }
    } else if (abs(atBay.y+0.209)+0.039*abs(ray.y)>=0.435 && x<0.13) {
        var halfSpace: f32 = (2.0*step(0.0,atBay.y+0.209)-1.0);
        var origin: vec3f = vec3f(eye.x,halfSpace*(eye.y+0.209)-0.209,eye.z);
        hit = vault(hit,origin,vec3f(ray.x,halfSpace*ray.y,1.0),bayZ,aa);
    }
    return hit;
}

fn chainAngle(t: f32, side: f32) -> f32 {
    return 0.074*sin(2.0*t+0.45*side)+0.016*sin(4.0*t-0.32*side);
}

fn suspensionPoint(t: f32, side: f32) -> vec2f {
    var swing: f32 = chainAngle(t,side);
    return 0.58*(vec2f(0.484*side,0.781)+0.806*vec2f(sin(swing),-cos(swing)));
}

// Cut the flutes, stone courses and gilt bands in local surface
// coordinates. Their silhouettes and highlights move at different rates.

fn sat(x: f32) -> f32 { return clamp(x,0.0,1.0); }

fn marbleVeinField(uv: vec2f, seed: f32) -> f32 {
    var warp: f32 = fbm(uv * vec2f(1.8, 1.3) + vec2f(seed * 7.3, -seed * 4.1));
    var primary: f32 = abs(sin((uv.x * 4.6 + uv.y * 2.1 + warp * 4.2) * 3.14159));
    var veinA: f32 = exp(-sq(primary * 6.5));
    var secondary: f32 = abs(sin((uv.x * 9.2 - uv.y * 5.4 + warp * 6.5) * 3.14159));
    var veinB: f32 = exp(-sq(secondary * 9.5)) * 0.45;
    return sat(veinA + veinB);
}

fn masonry(hit: vec4f, at: vec3f, ray: vec3f, bayZ: f32, t: f32, aa: f32) -> vec3f {
    var side: f32 = (2.0*step(0.0,at.x)-1.0);
    var h: f32 = abs(at.y+0.209);
    var radial: vec2f = vec2f(abs(at.x)-0.384,at.z-bayZ);
    var phi: f32 = atan2(radial.x,-radial.y+1e-7);
    var azimuth: f32 = phi;
    if (hit.y>0.0 && hit.y<0.013) {
        var offset: vec2f = 0.028*unit(hit.z);
        var u: vec2f = radial-offset;
        phi = atan2(u.x,-u.y+1e-7);
    }
    var normal: vec3f = vec3f(0.0);
    var flute: f32 = 0.0;
    var joint: f32 = 0.0;
    var trim: f32 = 0.0;
    var occ: f32 = 1.0;
    var uv: vec2f = vec2f(0.039*azimuth,h);
    if (hit.y>0.0) {
        var top: f32 = hit.z;
        if (hit.y<0.013) { top = 0.0; }
        var f: f32 = 16.0*azimuth;
        var facing: f32 = abs(cos(phi)-side*ray.x*sin(phi))*inverseSqrt(1.0+sq(ray.x));
        var resolved: f32 = smoothstep(1.5*aa,6.0*aa,0.011*facing);
        flute = (0.5+0.5*cos(f))*resolved;
        var bend: f32 = 0.096*sin(f)*resolved;
        joint = abs(fract(0.5+(h-0.044)*12.0482)-0.5)/12.0482;
        if (h<0.044 || h>0.376) {
            var band: f32 = min(abs(h-0.017),abs(h-0.031));
            band = min(band,min(abs(h-0.388),abs(h-0.423)));
            var lip: f32 = min(abs(h-0.436),abs(h-0.378));
            var fillet: f32 = min(abs(band-0.0023),lip);
            var arc: f32 = abs(fract(phi*5.092958)-0.5);
            var leaf: f32 = length(vec2f(arc*0.014,h-0.406))-0.0062;
            var bead: f32 = length(vec2f(0.009*arc,h-0.398))-0.0025;
            trim = glow(fillet,0.00124)+0.65*glow(leaf,0.00108)+0.63*glow(bead,0.001);
            flute *= 0.32;
            joint = band;
            bend = 0.18*sin(32.0*phi)*glow(h-0.406,0.016);
            var leafH: f32 = sat((h-0.388)/0.036);
            var lobe: f32 = abs(fract(2.54648*azimuth+smoothstep(0.328,0.73,leafH)*0.5)-0.5);
            var incision: f32 = abs(lobe-0.21-0.146*sin(20.1*leafH+lobe*5.0));
            var rib: f32 = glow(lobe,0.064)+0.64*glow(incision,0.056);
            var relief: f32 = smoothstep(0.0,0.08,leafH)*(1.0-smoothstep(0.78,0.99,leafH));
            occ *= 1.0-0.34*relief*glow(incision-0.097,0.077);
            trim += rib*relief*0.51;
            var tip: f32 = length(vec2f(0.019*arc,0.43*(h-0.406)))-0.006;
            trim += 0.43*glow(tip,0.00074)+0.23*glow(bead-0.007,0.00071);
            occ *= 1.0-0.42*glow(leaf+0.0018,0.0011);
        }
        if (top==0.0) {
            normal = vec3f(side*sin(phi+bend),0.0,-cos(phi+bend));
        } else {
            normal = vec3f(0.0,top,0.0);
            uv = radial;
            joint = abs(hit.y-length(radial));
            flute = 0.0;
            trim = 0.53*glow(joint-0.0019,0.0011);
        }
        occ *= (0.43+0.57*smoothstep(0.0,0.048,h))*(1.0-0.52*glow(h-0.372,0.014));
    } else {
        var v: vec2f = vec2f(abs(at.x)+0.11,h-0.435);
        var theta: f32 = atan2(v.y,v.x);
        var offset: f32 = length(v)-0.494;
        if (hit.z==0.0) {
            var roll: f32 = offset*474.0;
            var slope: f32 = 0.38*sin(roll);
            normal = normalize(vec3f(side*cos(theta)*slope,sin(theta)*slope,-1.0));
            flute = 0.5+0.5*cos(roll);
        } else {
            normal = vec3f(side*cos(theta),sin(theta),0.0)*hit.z;
            offset = at.z-bayZ;
            flute = 0.5+0.5*cos(469.0*offset);
            occ = 0.61;
        }
        joint = abs(fract(theta*13.0+0.5)-0.5)*0.038;
        trim = 0.64*glow(abs(offset)-0.033,0.0013)+0.15*glow(offset,0.001);
        uv = vec2f(0.49*theta,offset);
    }
    var eyeDir: vec3f = normalize(vec3f(-ray.x,-ray.y*(2.0*step(0.0,at.y+0.209)-1.0),-1.0));
    var towardRose: vec3f = normalize(vec3f(-at.x,0.312-h,1.0-at.z));
    var edge: f32 = sq(1.0-clamp(dot(eyeDir,normal),0.0,1.0));
    var moon: f32 = max(0.0,dot(towardRose,normal));
    var flame: f32 = max(0.0,dot(normal,normalize(vec3f(-0.154*side,0.094-h,-0.097))));
    var gilding: f32 = pow(max(0.0,dot(normal,normalize(eyeDir+towardRose))),18.0);
    var pier: f32 = step(0.0,hit.y);
    var seed: f32 = bayZ*17.71+side;
    var chart: vec2f = vec2f(0.9*radial.x+0.53*radial.y,h+0.68*radial.y);
    if (pier<0.5) { chart = uv; }
    var grit: f32 = noise2(chart*692.0+vec2f(seed));
    var swirl: f32 = fbm(chart*vec2f(29.0,17.0)+vec2f(seed,-seed));
    var vein: f32 = marbleVeinField(chart*vec2f(9.1,5.37)+vec2f(0.034*swirl),seed);
    var fine: f32 = 0.248*glow(swirl-0.62,0.017);
    var silica: f32 = sat((0.73*vein+fine)*smoothstep(0.25,0.62,swirl)*sq(0.43+0.81*grit));
    var marble: vec3f = mix(vec3f(0.014,0.021,0.031),vec3f(0.121,0.139,0.155),silica);
    var limestone: vec3f = vec3f(0.158,0.136,0.115)*(0.43+0.59*swirl+0.51*grit);
    var base: vec3f = mix(limestone,marble,pier)*(0.46+0.61*swirl+0.49*grit);
    var skylight: vec3f = mix(vec3f(0.76,0.67,0.51),vec3f(0.55,0.62,0.76),0.34+uniforms.palette*0.31);
    var back: vec3f = vec3f(0.96,0.703,0.38)*(0.72*moon+0.17*edge);
    var candle: vec3f = vec3f(0.62,0.35,0.13)*sq(flame)*glow(h-0.081,0.113);
    var c: vec3f = base*(vec3f(0.22,0.21,0.218)+(0.27+uniforms.light)*(back+0.24*skylight)+candle);
    c *= (1.0-0.28*flute)*(0.58+0.42*smoothstep(0.0,0.0014,joint));
    var shine: f32 = pow(max(0.0,dot(normal,normalize(eyeDir+vec3f(-0.66*side,0.52,0.14)))),33.0);
    c += skylight*pier*(0.011*edge+0.043*shine)*(0.29+0.71*uniforms.light);
    // A hanging lamp throws a warm, moving reflection across the fluting.
    var bob: vec2f = suspensionPoint(t,side);
    var delta: vec3f = vec3f(bob.x-at.x,bob.y+0.209-h,0.573-at.z);
    var lamp: vec3f = normalize(delta);
    var lit: f32 = max(0.0,dot(normal,lamp));
    var spec: f32 = max(0.0,dot(reflect(-lamp,normal),eyeDir));
    var heat: f32 = (0.7+0.24*sin(6.0*t-1.3*side)+0.09*sin(17.0*t+side))/(1.0+66.0*dot(delta,delta));
    c += vec3f(0.153,0.064,0.014)*heat*lit*(0.089+0.86*pow(spec,23.0));
    c += vec3f(0.298,0.171,0.058)*trim*(0.52+0.76*grit)*(0.31+0.33*flame+0.78*moon+1.82*gilding);
    c += vec3f(0.61,0.573,0.421)*gilding*(0.042+0.075*uniforms.light);
    return c*occ+vec3f(0.013,0.012,0.011)*uniforms.incense*bayZ;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    var cs: vec2f = unit(a);
    return vec2f(dot(vec2f(cs.x,-cs.y),p),dot(cs.yx,p));
}

fn brass(s: f32) -> vec3f {
    var f: f32 = clamp(s,0.0,1.0);
    return vec3f(0.013,0.007,0.004)+vec3f(0.41,0.198,0.061)*sq(f)+vec3f(1.75,1.1,0.49)*sq(sq(sq(f)));
}
// Suspended censers in the side aisles. Sweep the smoke away from
// the brass as the bowls slow and reverse at the top of each swing.
fn thurible(base: vec3f, p: vec2f, t: f32, a: f32, side: f32) -> vec3f {
    var phase: f32 = 2.0*t+0.45*side;
    var swing: f32 = chainAngle(t,side);
    var center: vec2f = suspensionPoint(t,side)/0.58;
    var q: vec2f = p-center;
    if (abs(q.x)>0.192 || q.y< -0.116) { return base; }
    var c: vec3f = base;
    var heat: f32 = 0.61+0.34*sin(6.0*t-1.3*side)+0.11*sin(17.0*t+side);
    if (q.y>0.021 && q.y<0.511) {
        var height: f32 = q.y-0.025;
        var v: vec2f = vec2f(q.x+0.11*sin(swing)-0.11*sin(0.084*sin(phase-4.0*height)),q.y);
        var plume: f32 = v.x+height*(0.19*cos(phase-3.0*height)+0.088*sin(22.0*height-4.0*t));
        var z: f32 = plume/(0.024+0.29*height);
        var fog: f32 = noise2(vec2f(2.14*z+side,15.0*height)+0.62*unit(t*3.0));
        var trail: f32 = glow(z+0.74*(fog-0.5),0.286)*fog;
        trail *= smoothstep(0.0,0.021,height)*(1.0-smoothstep(0.11,0.436,height));
        c += vec3f(0.159,0.208,0.362)*trail*uniforms.incense*ink(abs(q.x)-0.126,0.05);
    }
    var v: vec2f = spin(q,-swing);
    var x: f32 = abs(v.x);
    var h: f32 = v.y;
    var chain: f32 = abs(x-0.002*sin(564.0*h+2.0*t));
    var sling: f32 = abs(x-0.031+0.31*h);
    var thread: f32 = min(max(chain-0.00158,abs(h-0.451)-0.359),max(sling-0.0012,abs(h-0.051)-0.049));
    var finial: f32 = length(v-vec2f(0.0,0.099))-0.0064;
    var shine: f32 = 0.57+0.28*cos(508.0*h+2.0*t+side);
    c = mix(c,brass(shine),ink(min(thread,finial),a));
    var bowl: f32 = length(v*vec2f(0.91,0.84))-0.028;
    var lip: f32 = max(x-0.039,abs(h)-0.004);
    var spire: f32 = max(x+0.54*h-0.024,-h);
    var point: f32 = length(v+vec2f(0.0,0.034))-0.007;
    var shell: f32 = min(min(min(bowl,lip),spire),point);
    var flutes: f32 = sq(sin(351.0*v.x+1.91*sin(126.0*h)));
    var lit: f32 = 0.236+0.324*flutes+0.27*glow(v.x+0.008,0.004)+0.35*glow(shell+0.002,0.002);
    var alloy: vec3f = brass(lit);
    var lattice: f32 = abs(sin(312.0*v.x)-cos(297.0*h));
    var wick: f32 = ink(lattice-0.33,0.168)*ink(abs(h-0.012)-0.009,a);
    alloy += vec3f(3.67,1.27,0.177)*wick*heat;
    c = mix(c,alloy,ink(shell,a));
    var halo: f32 = glow(length(q-vec2f(0.0,0.014)),0.031)*ink(length(q)-0.074,0.036);
    return c+vec3f(0.59,0.19,0.017)*halo*heat;
}

// Longitudinal arcade. The two inner reveal planes are thick enough
// to see the backs of the arches as the camera crosses the nave.
fn arcFrame(p: vec3f) -> vec2f {
    var z: f32 = 0.181*(fract((p.z-0.211)/0.181)-0.5);
    return vec2f(z,abs(p.y+0.209)-0.435);
}

fn wallShape(p: vec3f) -> f32 {
    var q: vec2f = arcFrame(p);
    var outer: f32 = abs(abs(p.x)-0.384);
    var end: f32 = max(0.211-p.z,p.z-0.94);
    var hollow: f32 = 0.112-length(vec2f(abs(q.x)+0.045,q.y));
    var opening: f32 = max(-q.y,hollow);
    var wall: f32 = max(outer-0.028,opening);
    var lintel: f32 = max(outer-0.036,abs(q.y-0.129)-0.005);
    var frame: f32 = max(outer-0.033,max(abs(hollow+0.006)-0.005,-q.y));
    var u: f32 = abs(fract(p.z*22.099447+0.337)-0.5)*0.04525;
    var bay: f32 = 0.025-length(vec2f(u+0.009,max(0.0,q.y-0.16)));
    var triforium: f32 = min(q.y-0.136,bay);
    var cut: f32 = max(wall,triforium);
    return max(end,min(cut,min(frame,lintel)));
}

fn arcadeDepth(eye: vec3f, ray: vec3f, stopZ: f32) -> f32 {
    var startZ: f32 = max(0.211,eye.z+(0.348-(2.0*step(0.0,ray.x)-1.0)*eye.x)/max(abs(ray.x),0.00001));
    var nearest: f32 = startZ;
    if (eye.z< -0.211 && roseView()>0.0) {
        nearest = max(eye.z,eye.z+(0.348-(2.0*step(0.0,ray.x)-1.0)*eye.x)/max(abs(ray.x),0.00001));
    }
    var farthest: f32 = min(0.94,stopZ);
    if (nearest>=farthest) { return stopZ; }
    var edge: vec3f = eye+ray*(farthest-eye.z);
    if (max(abs(edge.y+0.209),abs(eye.y+0.209))<0.434) { return stopZ; }
    var factor: f32 = 0.98*inverseSqrt(dot(ray,ray));
    for (var i: i32 = 0; i<40; i++) {
        if (abs(nearest)<0.211) { nearest = 0.211; }
        if (nearest>=farthest) { break; }
        var p: vec3f = eye+ray*(nearest-eye.z);
        var d: f32 = wallShape(vec3f(p.xy,abs(p.z)));
        if (d<0.00017) { return nearest; }
        nearest += factor*d;
    }
    return stopZ;
}

fn arcadeColor(p: vec3f, ray: vec3f, a: f32) -> vec3f {
    var q: vec2f = arcFrame(p);
    var e: vec3f = vec3f(0.00034,0.0,0.0);
    var n: vec3f = normalize(vec3f(wallShape(p+e.xyy)-wallShape(p-e.xyy),wallShape(p+e.yxy)-wallShape(p-e.yxy),wallShape(p+e.yyx)-wallShape(p-e.yyx))+vec3f(0.0000001));
    var groove: f32 = length(vec2f(abs(q.x)+0.045,q.y))-0.112;
    var joint: f32 = abs(fract(atan2(q.y,abs(q.x)+0.045)*13.0)-0.5);
    var lip: f32 = glow(groove-0.009,0.0012)+0.43*glow(groove-0.015,0.001);
    var strip: f32 = abs(fract(q.y*34.0)-0.5);
    var block: f32 = mix(joint,strip,smoothstep(0.017,0.04,groove));
    // A soffit spans the thickness of the arcade. Include this third
    // coordinate on the returns or each grain becomes a stripe.
    var reveal: f32 = smoothstep(0.19,0.87,1.0-abs(n.x));
    var across: f32 = abs(p.x)-0.384;
    var bed: vec2f = vec2f(q.x+0.41*across,p.y+0.31*across);
    var stone: f32 = fbm(bed*vec2f(45.0,68.0)+vec2f(11.0*p.z));
    var grain: f32 = noise2((vec2f(p.z,p.y)+vec2f(0.81,0.57)*across)*717.0);
    var shade: f32 = smoothstep(0.0,0.037,across+0.031);
    block = mix(block,abs(fract(30.0*across+0.359)-0.5),reveal*0.81);
    var limestone: vec3f = vec3f(0.135,0.108,0.079)*(0.35+0.72*stone+0.56*grain);
    limestone *= (0.63+0.37*smoothstep(0.01,0.09,block))*(1.0-0.711*reveal*shade);
    var edge: f32 = 1.0-sat(dot(n,-normalize(ray)));
    var window: f32 = 1.0-smoothstep(0.0,0.19,abs(q.y-0.15));
    var facing: f32 = sat(dot(n,normalize(vec3f(-p.x,-0.25,1.0-p.z))));
    return limestone*(0.14+0.24*edge+0.46*facing+0.4*lip)*(0.53+0.88*uniforms.light)+vec3f(0.065,0.048,0.027)*window*glow(q.y-0.125,a+0.0012);
}

// Sunward window coordinates stay constant along a beam. Integrate
// through the air in front of the actual hit, including the paving.
fn beam(at: vec3f, t: f32) -> f32 {
    var dx: f32 = 0.547-at.x;
    var q: vec2f = vec2f(mix(at.z,abs(at.z),roseView()),at.y)+vec2f(0.24+0.059*sin(t),0.60+0.053*cos(t))*dx;
    var bay: f32 = (q.x-0.095)/0.181;
    var u: f32 = fract(bay)-0.5;
    var mullion: f32 = smoothstep(0.018,0.097,abs(u));
    var opening: f32 = 1.0-smoothstep(0.298,0.454,abs(u)+sq(max(0.0,q.y-0.29)*5.9));
    var mask: f32 = smoothstep(0.119,0.268,q.y)*(1.0-smoothstep(0.353,0.517,q.y));
    mask *= smoothstep(0.166,0.45,q.x)*(1.0-smoothstep(0.83,1.09,q.x));
    // Project both diagonals of the leaded glass through the haze.
    var panes: f32 = abs(sin(14.3*u+63.1*q.y)*sin(14.3*u-63.1*q.y));
    var trace: f32 = 0.193+0.439*smoothstep(0.09,0.29,panes);
    trace *= 0.74+0.29*cos(43.0*q.y+sin(11.17*u));
    return mask*opening*mullion*trace;
}

fn lightInAir(eye: vec3f, ray: vec3f, endZ: f32, t: f32, footprint: f32) -> vec3f {
    var farZ: f32 = min(1.0,endZ);
    var span: f32 = max(0.0,farZ-eye.z);
    var width: f32 = span/12.0;
    var haze: f32 = 0.0;
    for (var k: i32 = 0; k<12; k++) {
        var z: f32 = width*(f32(k)+0.5);
        var p: vec3f = eye+ray*z;
        var intensity: f32 = beam(p,t);
        haze += intensity*width;
    }
    var shafts: vec3f = vec3f(0.671,0.479,0.231)*haze*uniforms.incense*(0.23+0.95*uniforms.light);
    var motion: f32 = roseView();
    var distanceScale: f32 = mix(1.0,length(ray),motion);
    shafts *= distanceScale;
    // Sparse suspended flecks share the world-space window mask. Each
    // layer uses its own velocity and parallax, with a finite depth stop.
    for (var j: i32 = 0; j<28; j++) {
        if (j>=7 && motion<=0.0) { break; }
        var k: f32 = f32(j%7);
        var z: f32 = 0.173+0.119*k+0.022*sin(2.0*t+k*3.14);
        if (j>=7 && j<14) { z = -z; }
        var blend: f32 = mix(1.0,1.0/dot(ray,ray),motion);
        if (j>=14) {
            var d: f32 = -0.415+0.143*k+0.019*sin(t+k*4.8);
            var rate: f32 = ray.x;
            var start: f32 = eye.x;
            if (j>=21) { rate = ray.y; start = eye.y; d += 0.235; }
            if (abs(rate)<0.018) { continue; }
            z = eye.z+(d-start)/rate;
            blend = motion*sq(rate)/dot(ray,ray);
            k += 8.0;
        }
        if (z>=farZ || (z-eye.z)*distanceScale<=0.035) { continue; }
        var p: vec3f = eye+ray*(z-eye.z);
        var sheet: vec2f = p.xy;
        if (j>=14) { sheet = vec2f(abs(p.z),p.y); }
        if (j>=21) { sheet = vec2f(p.x,abs(p.z)); }
        var seed: f32 = rnd(k+39.0);
        var field: f32 = 17.0+9.0*seed;
        var u: vec2f = sheet*field+0.39*unit(t+5.0*seed)+0.18*unit(2.0*t+k);
        var id: vec2f = floor(u);
        var r: f32 = hashCell(vec2i(id+vec2f(76.0,163.0)*k));
        if (r<0.65) { continue; }
        var theta: f32 = 73.0*r+2.0*t;
        var centre: vec2f = vec2f(0.5)+0.283*unit(91.0*r)+0.086*unit(theta);
        var dist: f32 = length(fract(u)-centre);
        var aa: f32 = field*footprint*(z-eye.z)*distanceScale;
        var size: f32 = 0.009+0.012*sq(seed)+0.47*aa;
        var point: f32 = glow(dist,size)*ink(dist-0.081,0.035);
        var layerAlpha: f32 = blend*smoothstep(0.0,0.032,(farZ-z)*distanceScale)*smoothstep(0.035,0.103,(z-eye.z)*distanceScale);
        var sun: f32 = beam(p,t);
        var flash: f32 = 0.28+sq(0.5+0.5*sin(t*3.0+80.0*r));
        shafts += vec3f(0.87,0.56,0.253)*point*uniforms.dust*layerAlpha*flash*(0.021+2.13*sun)*(0.57+uniforms.light);
    }
    return shafts;
}

// Reconstruct the lit opening at the reflected world point when its
// projection falls outside the camera image. Stone is composited afterwards.
fn reflectedOpening(wall: vec3f, t: f32, aa: f32) -> vec3f {
    var x: f32 = abs(wall.x);
    var y: f32 = wall.y;
    var grain: f32 = noise2(vec2f(x+wall.z,y)*vec2f(112.0,83.0));
    var stoneColor: vec3f = vec3f(0.087,0.072,0.054)*(0.36+0.56*grain);
    var a: f32 = clamp(aa,0.0018,0.009);
    if (x>0.347) {
        var along: f32 = (x-0.347)/0.2;
        if (x>=0.54699) { along = (1.0-abs(wall.z))/0.181; }
        var k: f32 = floor(along);
        var u: f32 = (fract(along)-0.5)*0.161;
        var d: f32 = max(length(vec2f(abs(u)+0.077,max(0.0,y-0.106)))-0.132,-0.174-y);
        var tint: f32 = noise2(vec2f(u,y)*vec2f(195.0,117.0));
        if (y>0.234) {
            var upper: f32 = max(length(vec2f(abs(u)+0.037,max(0.0,y-0.354)))-0.077,0.266-y);
            var rib: f32 = min(abs(u),abs(abs(u)-0.021));
            var sky: vec3f = mix(vec3f(0.162,0.218,0.296),vec3f(0.81,0.568,0.256),tint);
            return mix(stoneColor,sky*(0.24+uniforms.light)*smoothstep(0.002,0.004,rib),ink(upper,a));
        }
        var leaf: f32 = length(vec2f(abs(abs(u)-0.025)+0.064,max(0.0,y-0.089)))-0.086;
        var mullion: f32 = length(vec2f(u,y-0.159))-0.014;
        var opening: f32 = ink(min(leaf,mullion),a);
        var jewel: f32 = sin(33.0*y+k+uniforms.palette*4.0+cos(157.0*u));
        var pane: vec3f = mix(vec3f(0.035,0.231,0.418),vec3f(0.391,0.036,0.024),smoothstep(0.48,0.82,jewel));
        var medallion: vec2f = vec2f(u,0.63*(y+0.017));
        var motif: f32 = min(abs(length(medallion)-0.043),abs(length(abs(medallion)-vec2f(0.017))-0.017));
        var bar: f32 = min(abs(fract(y*15.0+0.5)-0.5)*0.067,abs(u));
        pane = (pane*0.53+vec3f(0.61,0.485,0.359)*sq(tint))*(0.24+uniforms.light)*opening;
        pane += vec3f(1.17,0.71,0.171)*glow(motif,0.003)*(0.49+tint)*uniforms.light;
        return mix(stoneColor,pane*(0.18+0.82*smoothstep(0.0007,0.0025,bar)),ink(d,a));
    }
    var v: vec2f = spin((wall.xy-vec2f(0.0,0.103))/0.293,0.072*sin(2.0*t)+0.113*uniforms.palette);
    var rho: f32 = length(v);
    if (rho>1.18) { return stoneColor; }
    var theta: f32 = atan2(v.y,v.x+0.0000001);
    var petal: vec2f = unit((fract(theta*2.54647909+0.5)-0.5)*0.39269908)*rho;
    var heart: f32 = length(vec2f(petal.x-0.583,abs(petal.y)+0.384))-0.475;
    var panel: f32 = 19.0*rho+0.29*sin(32.0*theta);
    var radial: vec3f = mix(vec3f(0.022,0.105,0.365),vec3f(0.49,0.05,0.02),smoothstep(0.31,0.67,0.54+0.33*sin(panel*0.93)+0.15*grain)*ink(heart,0.02));
    radial += vec3f(1.0,0.62,0.24)*(glow(heart,0.026)+glow(rho-0.88,0.026)+glow(rho-0.25,0.085));
    radial *= (0.44+0.78*grain)*uniforms.light;
    radial = mix(vec3f(0.019,0.009,0.004),radial,smoothstep(0.13,0.18,rho));
    return mix(stoneColor,radial,ink(rho-1.0,0.031));
}

// Local bay coordinates measure distance to both groins and the
// ridge moulding. The crossing has a wider span than the nave bays.
fn vaultWeb(p: vec2f) -> vec4f {
    var z: f32 = abs(p.y);
    var hz: f32 = 0.211;
    if (z>0.211) {
        hz = 0.0905;
        z = abs(fract((z-0.211)/0.181)-0.5)*0.181;
    }
    var x: f32 = abs(p.x);
    var u: f32 = min(1.0,x/0.384);
    var v: f32 = z/hz;
    var diagonal: f32 = abs(z-u*hz)*0.917;
    var ridge: f32 = min(0.731*x,0.79*z);
    var rib: f32 = min(diagonal,min(ridge,hz-z));
    var roof: f32 = 0.741-0.158*u*u+0.067*max(0.0,u*u-v*v)*(1.0-u*u);
    if (x>0.384) {
        var sideX: f32 = abs(x-0.4655)/0.0815;
        roof = 0.583+0.063*(1.0-sideX*sideX);
        rib = min(min(hz-z,abs(x-0.4655)),0.071*abs(sideX-v));
    }
    rib = min(rib,abs(x-0.384));
    var size: f32 = 0.037+0.036*step(0.13,hz);
    var r: f32 = length(vec2f(x,z))/size;
    var flute: f32 = 0.0051*glow(rib-0.012,0.0032)+0.013*glow(rib,0.0077);
    var boss: f32 = size*(0.46*(1.0-smoothstep(0.21,1.07,r))+0.13*glow(r-0.81,0.161));
    return vec4f(roof-flute-boss,rib,r,z);
}

// The ceiling is a continuous height field. Bound the directional
// slope to advance safely through the curved panels and projecting boss.
fn vaultCeiling(eye: vec3f, ray: vec3f, stopZ: f32, aa: f32) -> vec4f {
    var flip: f32 = 2.0*step(0.0,ray.y)-1.0;
    var o: vec3f = vec3f(eye.x,flip*(eye.y+0.209)-0.209,eye.z);
    var rd: vec3f = normalize(vec3f(ray.x,abs(ray.y),ray.z));
    if (rd.y<0.00001) { return vec4f(0.0,0.0,0.0,2.0); }
    var dist: f32 = max(0.0,(0.553-o.y)/rd.y);
    var finishAt: f32 = min((0.743-o.y)/rd.y,(stopZ-eye.z)/rd.z);
    if (dist>=finishAt) { return vec4f(0.0,0.0,0.0,2.0); }
    var rate: f32 = 0.92/(rd.y+2.93*abs(rd.x)+2.09*abs(rd.z));
    var p: vec3f = o+dist*rd;
    var web: vec4f = vaultWeb(p.xz);
    for (var i: i32 = 0; i<64; i++) {
        var delta: f32 = web.x-p.y;
        if (delta<0.000087) { break; }
        dist += delta*rate;
        if (dist>=finishAt) { return vec4f(0.0,0.0,0.0,2.0); }
        p = o+dist*rd;
        web = vaultWeb(p.xz);
    }
    if (web.x-p.y>0.00074) { return vec4f(0.0,0.0,0.0,2.0); }
    var px: f32 = clamp(aa*dist,0.00031,0.006);
    var e: vec2f = vec2f(max(0.00061,px*0.41),0.0);
    var n: vec3f = normalize(vec3f(vaultWeb(p.xz+e).x-vaultWeb(p.xz-e).x,-2.0*e.x,
                            vaultWeb(p.xz+e.yx).x-vaultWeb(p.xz-e.yx).x));
    var q: vec2f = vec2f(p.x,web.w);
    var phi: f32 = atan2(q.y,q.x+0.0000001);
    var rib: f32 = web.y;
    var r: f32 = web.z;
    var boss: f32 = ink(r-1.0,px*19.0);
    var raised: f32 = ink(rib-0.016,px);
    var uv: vec2f = vec2f(p.x+0.71*clamp(p.x*3.91,-1.0,1.0)*(0.741-p.y),abs(p.z));
    var row: f32 = floor(uv.y*37.0);
    var seam: vec2f = abs(fract(uv*vec2f(17.0,37.0)+vec2f(0.5*row,0.0))-vec2f(0.5));
    var joint: f32 = min((0.5-seam.x)/17.0,(0.5-seam.y)/37.0);
    var grain: f32 = noise2(uv*531.0);
    var stains: f32 = fbm(uv*vec2f(27.0,36.0));
    var stone: f32 = (0.47+0.71*stains+0.29*grain)*(1.0-0.47*ink(joint-0.00077,px));
    var fall: f32 = 0.36+0.64*smoothstep(0.0,0.031,rib);
    var panel: vec3f = mix(vec3f(0.061,0.047,0.031),vec3f(0.041,0.057,0.089),0.33+0.42*uniforms.palette);
    var base: vec3f = mix(panel*fall,vec3f(0.133,0.103,0.071),raised)*stone;
    var weave: f32 = cos(8.0*phi);
    var leaf: f32 = length(vec2f((r-0.51)*1.21,0.41*sin(4.0*phi)));
    var lobes: f32 = glow(leaf-0.249,0.061)+0.45*glow(leaf-0.117,0.037);
    var molding: f32 = glow(rib-0.012,0.0012)+0.37*glow(rib-0.004,0.0012);
    var bead: f32 = glow(r-0.832,0.044)+0.68*glow(r-0.977,0.029);
    var star: f32 = glow(r-0.219-0.051*weave,0.041)+glow(r,0.133);
    var gilt: f32 = mix(molding,bead+lobes+star,boss);
    base = mix(base,vec3f(0.053,0.026,0.017)*(0.53+0.61*grain),boss);
    var lamp: vec3f = normalize(vec3f(-0.34-p.x,-0.51,0.87-abs(p.z)));
    lamp.z *= clamp(31.0*p.z,-1.0,1.0);
    var lit: f32 = sat(dot(n,lamp));
    var shine: f32 = pow(sat(dot(n,normalize(lamp-rd))),19.0);
    var gold: vec3f = brass(0.31+0.41*lit+0.18*grain+0.31*shine);
    var c: vec3f = base*(0.43+0.61*lit+0.27*uniforms.light);
    c += gold*gilt*(0.43+0.67*uniforms.light);
    c += vec3f(0.19,0.093,0.021)*raised*(0.13+0.31*grain)*(0.17+lit+shine);
    return vec4f(c,p.z);
}


fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = nave(pixel);
    var t: f32 = 6.2831853*fract(uniforms.time);
    var a: f32 = scaleView();
    if (rigChanged()) { a *= rigFov(); }
    var c: vec3f = textureLoad(sceneTex,vec2i(pixel),0).rgb;
    var eye: vec3f = eyePoint(pixel);
    var ray: vec3f = vec3f((p-eye.xy)/(1.0-eye.z),1.0);
    var wallZ: f32 = 1.0;
    if (abs(p.x)>0.547) { wallZ = eye.z+((2.0*step(0.0,p.x)-1.0)*0.547-eye.x)/ray.x; }
    var z: f32 = eye.z+(eye.y+0.209)/max(0.0001,-ray.y);
    var floorPoint: vec2f = vec2f(eye.x+ray.x*(z-eye.z),z);
    var bayZ: f32 = 0.0;
    var filterWidth: f32 = 0.0;
    var hit: vec4f = vec4f(2.0,0.0,0.0,0.0);
    // Piers never overlap along the nave axis. Stop at the first bay
    // that occludes the stained glass or its reflection.
    // Account for the bays behind the crossing as well as those facing the rose.
    var firstBay: i32 = 0;
    if (eye.z< -0.14 && roseView()>0.0) { firstBay = -5; }
    for (var i: i32 = firstBay; i<5; i++) {
        var row: f32 = 0.211+0.181*f32(i);
        if (i<0) { row = -0.211+0.181*f32(i+1); }
        if (row+0.069<eye.z) { continue; }
        if (row-0.067>wallZ) { break; }
        var aa: f32 = max(0.00004,a*(row-eye.z));
        var test: vec4f = bayHit(eye,ray,row,aa);
        if (test.x>eye.z && test.x<wallZ && test.w>0.0) {
            hit = test;
            bayZ = row;
            filterWidth = aa;
            break;
        }
    }
    var solidZ: f32 = min(hit.x,wallZ);
    var gallery: f32 = arcadeDepth(eye,ray,solidZ);
    var screenHit: bool = gallery<solidZ;
    if (screenHit) { solidZ = gallery; }
    var at: vec3f = eye+ray*(solidZ-eye.z);
    var stone: vec3f = vec3f(0.0);
    if (screenHit) {
        stone = arcadeColor(vec3f(at.xy,abs(at.z)),ray,a*(solidZ-eye.z));
        hit.w = 1.0;
    } else if (hit.w>0.0) { stone = masonry(hit,vec3f(at.xy,abs(at.z)),ray,abs(bayZ),t,filterWidth); }
    if (roseView()>0.0) {
        var ceilingHit: vec4f = vaultCeiling(eye,ray,solidZ,a);
        if (ceilingHit.w>eye.z && ceilingHit.w<solidZ) {
            var coverage: f32 = roseView();
            hit.w = mix(hit.w,1.0,coverage);
            stone = mix(stone,ceilingHit.rgb,coverage/max(0.000001,hit.w));
            solidZ = mix(solidZ,ceilingHit.w,coverage);
            at = eye+ray*(solidZ-eye.z);
        }
    }

    if (z<solidZ) {
        var y: f32 = -at.y-0.209;
        var motion: f32 = roseView();
        // Keep the stone slabs fixed while the longitudinal tracing frame flips.
        var paving: vec2f = floorPoint;
        var floorSign: f32 = 1.0;
        if (rigChanged() && aisleRay(pixel).z<0.0) {
            paving.y = -paving.y;
            floorSign = -1.0;
        }
        var slab: vec2f = paving*vec2f(7.0,11.0);
        var uv: vec2f = fract(slab)-vec2f(0.5);
        var joint: f32 = 0.5-max(abs(uv.x),abs(uv.y));
        var n: f32 = fbm(slab*vec2f(2.0,3.2));
        var marble: f32 = sq(sq(sin(n*13.0+slab.y)));
        var vein: f32 = marbleVeinField(paving*vec2f(5.2,4.9),0.343);
        var grain: f32 = noise2(slab*38.0);
        var check: f32 = hashCell(vec2i(floor(slab)));
        var blur: f32 = (0.73+0.55*marble)*(1.19-uniforms.polish)*(0.39+0.87*smoothstep(0.0,0.25,y));
        var virtualPoint: vec3f = vec3f(at.x,-0.209+y,at.z);
        var q: vec2f = project(virtualPoint,eye);
        if (rigChanged()) { q = projectAt(virtualPoint,eye,pixel); }
        var smear: vec2f = vec2f(3.7*(n-0.5),13.0*(marble-0.29))*blur;
        var screenWeight: f32 = 1.0;
        var streak: vec2f = vec2f(0.0,14.0*blur);
        if (motion>0.0) {
            var delta: vec3f = virtualPoint-eye;
            var probe: vec3f = (viewMatrix*vec4f(delta.x,delta.y,-floorSign*delta.z,0.0)).xyz;
            var cs: vec2f = pitch();
            var forward: f32 = cs.y*probe.y-cs.x*probe.z;
            var up: vec2f = vec2f(viewMatrix[1].x,cs.x*viewMatrix[1].y+cs.y*viewMatrix[1].z);
            up /= max(0.08,length(up));
            var rollBlur: f32 = clamp(0.0011*uniforms.resolution.y,0.13,0.86);
            smear = mix(smear,(up*smear.y+vec2f(up.y,-up.x)*smear.x)*rollBlur,motion);
            streak = mix(streak,up*(14.0*blur*rollBlur),motion);
            var rim: vec2f = min(q,uniforms.resolution-q)-abs(smear)-abs(streak);
            var inside: f32 = smoothstep(0.0,0.067*min(uniforms.resolution.x,uniforms.resolution.y),min(rim.x,rim.y));
            screenWeight = mix(1.0,inside*smoothstep(0.001,0.012,forward),motion);
        }
        var mirror: vec3f = vec3f(0.0);
        if (screenWeight>0.0) {
            mirror = 0.56*sampleScene(q+smear);
            mirror += 0.22*sampleScene(q+smear+streak);
            mirror += 0.22*sampleScene(q+smear-streak);
        }
        if (screenWeight<1.0 && hit.w<1.0) {
            var reflectedWall: vec3f = reflectedOpening(virtualPoint,t,a*length(virtualPoint-eye));
            mirror = mix(reflectedWall,mirror,screenWeight);
        }
        mirror = mix(mirror,stone,hit.w);
        var litZ: f32 = mix(z,abs(z),motion);
        var grazing: f32 = pow(1.0-sat(-normalize(ray).y),4.0);
        var strength: f32 = (0.032+0.27*uniforms.polish)*(0.43+0.84*grazing);
        var slabColor: vec3f = mix(vec3f(0.014,0.017,0.021),vec3f(0.081,0.086,0.089),vein*0.57);
        c = slabColor*(0.52+check*0.69)*(0.28+0.73*n+0.31*grain)+mirror*strength*(0.63+0.47*n);
        c += vec3f(0.097,0.061,0.043)*beam(vec3f(floorPoint.x,-0.209,litZ),t)*uniforms.light*(0.29+1.13*n);
        // Project broken pools of ruby and cobalt through the marble
        // joints in perspective. The glass and sun move at separate rates.
        var sun: vec2f = vec2f(0.243*sin(t+0.87),0.14*cos(t));
        var floorUV: vec2f = vec2f(floorPoint.x*0.91,(litZ-0.52)*0.591)-sun;
        floorUV.x -= 0.31*floorUV.y;
        var rho: f32 = length(floorUV);
        var az: f32 = atan2(floorUV.y,floorUV.x+1e-7);
        var rose: f32 = sin(8.0*az-2.0*t+0.39*sin(4.0*t));
        var pane: f32 = smoothstep(0.19,0.6,abs(rose))*glow(rho-0.193-0.048*sq(rose),0.058);
        var bevel: f32 = glow(rho-0.342,0.012)*sq(cos(24.0*az-3.0*t));
        var glass: vec3f = mix(vec3f(0.279,0.027,0.011),vec3f(0.011,0.093,0.364),smoothstep(-0.47,0.47,rose));
        c += glass*(0.076+0.269*uniforms.light)*smoothstep(0.0,0.059,y)*(0.17+0.92*n)*(pane+bevel);
        c *= 0.22+0.78*smoothstep(0.003,0.024,joint);
        c += vec3f(0.036,0.031,0.026)*glow(joint-0.009,0.003);
        // The cylindrical foot meets the marble at its own distance.
        var row: f32 = clamp(floor((litZ-0.211)/0.181+0.5),0.0,4.0);
        var foot: vec2f = vec2f(abs(floorPoint.x)-0.384,litZ-0.211-0.181*row);
        var contact: f32 = max(0.0,length(foot)-0.058);
        var spill: vec2f = normalize(vec2f(0.384,-1.0+0.181*row));
        var shadow: vec2f = foot-spill*clamp(dot(foot,spill),0.0,0.207);
        var umbra: f32 = ink(length(shadow)-0.058,0.045)*glow(length(foot),0.143);
        c *= 1.0-0.77*glow(contact,0.023)-0.21*umbra;
    } else {
        c = mix(c,stone,hit.w);
    }

    // Project each votive stand from its position on the marble. Fold its
    // light across that same contact point and respect foreground stone.
    for (var j: i32 = 0; j<18; j++) {
        if (j>=9 && eye.z>= -0.235) { break; }
        var k: f32 = f32(j);
        var halfNave: f32 = 1.0;
        if (j>=9) { k = 17.0-k; halfNave = -1.0; }
        var r: f32 = rnd(k);
        // The censers hang from the middle arch, between rows of candles.
        var chainZ: f32 = halfNave*0.573;
        if (k==5.0 && solidZ>chainZ && eye.z<chainZ) {
            var suspension: vec2f = eye.xy+ray.xy*(chainZ-eye.z);
            var bowlPos: vec2f = vec2f(suspension.x,abs(suspension.y+0.209)-0.209);
            var brasswork: vec3f = thurible(c,bowlPos/0.58,t,a*(chainZ-eye.z)/0.58,(2.0*step(0.0,suspension.x)-1.0));
            var amount: f32 = mix(0.071+0.23*uniforms.polish,1.0,step(-0.209,suspension.y));
            c = mix(c,brasswork,amount);
        }
        var standZ: f32 = halfNave*(0.963-0.091*k);
        if (standZ>=solidZ || standZ<eye.z) { continue; }
        var depth: f32 = standZ-eye.z;
        var pos: vec2f = eye.xy+ray.xy*depth;
        var q: vec2f = vec2f(abs(pos.x)-0.259-0.023*r,pos.y+0.209);
        if (abs(q.x)>0.085 || abs(q.y)>0.22) { continue; }
        var aa: f32 = a*depth;
        var under: vec3f = c;
        var reflected: f32 = step(q.y,0.0);
        q.y = abs(q.y);
        var h: f32 = 0.066+0.047*r;
        var phase: f32 = 13.0*t+17.4*r+2.3*(2.0*step(0.0,pos.x)-1.0);
        var stir: f32 = sin(phase)+0.49*sin(19.0*t-6.7*r);
        var flame: f32 = h+0.006+0.0027*stir;
        var bowl: f32 = h-0.017;
        var width: f32 = 0.00158+0.0109*glow(q.y,0.0038)+0.0078*glow(q.y-bowl,0.0036)+0.0038*glow(q.y-0.018,0.004);
        var stand: f32 = max(abs(q.x)-width,max(q.y-bowl,-q.y));
        var wick: f32 = box(q-vec2f(0.0,h-0.009),vec2f(0.0025,0.009));
        var polishLine: f32 = glow(q.x-0.42*width,width*0.23);
        var candlestick: vec3f = vec3f(0.012,0.009,0.006)+vec3f(0.337,0.141,0.051)*polishLine*(0.43+0.36*sin(q.y*673.0));
        c = mix(c,candlestick,ink(stand,aa));
        c = mix(c,vec3f(0.41,0.214,0.094)*(0.42+0.38*glow(q.x,0.002)),ink(wick,aa));
        var height: f32 = q.y-flame;
        var flick: f32 = 0.0023*stir+0.002*sin(t*4.0+1.6*k)+0.001*sin(356.0*height-16.0*t);
        var bend: f32 = smoothstep(-0.006,0.019,height)*flick;
        var widthF: f32 = 0.41+0.55*smoothstep(0.0,0.022,height);
        var d: f32 = length(vec2f(q.x-bend,height*widthF));
        var core: f32 = ink(d-0.0026,0.00184);
        c += vec3f(1.53,0.361,0.046)*core;
        c += vec3f(0.082,0.197,0.46)*glow(length(vec2f(q.x,height+0.005)),0.00146);
        var flicker: f32 = 0.74+0.17*stir+0.079*sin(18.0*t+123.0*r);
        c += vec3f(2.96,1.33,0.31)*flicker*(glow(d,0.00198)+0.0031*glow(d,0.013))*ink(d-0.06,0.027);
        c += vec3f(0.086,0.033,0.007)*glow(length(vec2f(q.x+0.58*flick,0.103*(q.y+h))),0.003)*flicker;
        // Pairs of branches grow out of the central stem. The side
        // candles are shorter and throw separate, time-varying glints.
        if (j%2==0 && abs(q.x)<0.056) {
            var local: vec2f = vec2f(abs(q.x),q.y-bowl);
            var armU: f32 = sat((local.y+0.029)/0.022);
            var curve: f32 = smoothstep(0.0,1.0,armU);
            var section: f32 = 0.018*curve;
            var rod: f32 = max(abs(local.x-section)-0.00117,max(-0.029-local.y,local.y+0.007));
            var cup: f32 = length((local-vec2f(0.018,-0.008))*vec2f(0.68,1.46))-0.0037;
            var metal: f32 = glow(local.x-section-0.00057,0.00068);
            var bronze: vec3f = brass(0.226+0.34*metal+0.11*cos(armU*17.0));
            c = mix(c,bronze,ink(min(rod,cup),aa));
            var turn: f32 = phase+1.56*(2.0*step(0.0,q.x)-1.0);
            var small: f32 = box(local-vec2f(0.018,-0.001),vec2f(0.00195,0.0068));
            c = mix(c,vec3f(0.33,0.168,0.069)*(0.62+metal),ink(small,aa));
            var lip: f32 = local.y-0.0094-0.0012*sin(turn);
            var flex: f32 = smoothstep(-0.0035,0.007,lip)*0.0016*sin(turn+324.0*lip);
            var flameD: f32 = length(vec2f(local.x-0.018-flex,lip*0.53));
            var spark: f32 = 0.67+0.14*sin(turn)+0.083*cos(21.0*t+4.0*k);
            c += vec3f(1.49,0.876,0.247)*spark*(ink(flameD-0.00179,aa)+glow(flameD,0.00169));
        }
        c = mix(under,c,(1.0-reflected*(0.951-0.14*uniforms.polish))*ink(abs(q.y)-0.196,0.022));
    }
    c += lightInAir(eye,ray,min(z,solidZ),t,a);
    return vec4f(film(c*1.12),1.0);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return nmCompositeAlpha(draw(pos.xy), pos.xy); }
