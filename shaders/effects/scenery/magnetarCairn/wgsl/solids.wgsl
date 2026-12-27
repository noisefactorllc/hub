// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    umbra: f32,
    storm: f32,
    corona: f32,
    current: f32,
    flux: f32,
    lift: f32,
    mercury: f32,
    roughness: f32,
    dustfall: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var depthTex: texture_2d<f32>;
@group(0) @binding(2) var debrisTex: texture_2d<f32>;
@group(0) @binding(3) var fieldTex: texture_2d<f32>;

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
    for (var i: i32 = 0; i < 4; i++) {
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

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn magView() -> f32 {
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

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
    var x: f32 = 2.18*(uniforms.travel-0.5)+0.366*sin(2.0*t);
    var y: f32 = 1.614+0.761*(uniforms.altitude-0.5)+0.053*sin(t*3.0);
    var z: f32 = 2.99*(uniforms.approach-0.5);
    return vec3f(x,y,z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Follow the rising basalt beyond the river with a smooth lower bound.
    var radius: f32 = length(eye.xz);
    if (radius>20.0) {
        var scale: f32 = (20.0+10.0*(radius-20.0)/(radius-10.0))/radius;
        eye.x *= scale;
        eye.z *= scale;
    }
    var bank: f32 = abs(eye.x)+2.1;
    var clearance: f32 = 1.15+0.93*smoothstep(2.1,14.0,length(eye.xz))*smoothstep(2.21,11.71,bank)
        +2.78*smoothstep(3.1,19.0,bank)*smoothstep(7.71,27.17,abs(eye.z));
    if (eye.y<clearance+0.16) {
        var floorY: f32 = clearance+0.0256/(clearance+0.32-eye.y);
        eye.y = mix(eye.y,floorY,smoothstep(0.0,0.11,length(eye-shotEye())));
    }
    if (eye.y>7.0) { eye.y = 7.0+5.0*(eye.y-7.0)/(eye.y-2.0); }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var up: f32 = 1.0-smoothstep(0.62,1.55,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.188);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.032*sin(2.0*t+0.451));
    var yz: vec2f = turn(vec2f(p.y,0.967-0.437*up-0.061*(uniforms.approach-0.5)),-0.003+0.064*(uniforms.altitude-0.5)+0.024*cos(t+0.17));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.127*(uniforms.travel-0.5)+0.079*up+0.056*sin(t));
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }

fn eclipseAxis(t: f32) -> vec3f {
    return normalize(vec3f(0.342+0.026*cos(t),0.332+0.019*sin(t),1.0));
}

fn rockYaw(i: i32, seed: f32, t: f32) -> f32 {
    if (i<15) {
        var angle: f32 = f32(i)*1.911-0.52+0.271*sin(t+seed*4.6);
        if (i%3==1) { angle += 0.641; }
        return angle;
    }
    if (i>=144) { return seed*5.1+t; }
    return seed*5.1;
}

// Oblique joint planes intersect a narrowed base. Several sizes of
// fracture break their silhouette before the finer ore is shaded.
fn intoRock(p: vec3f, id: f32) -> vec3f {
    var q: vec3f = p;
    var turnB: f32 = 0.41*id-0.177;
    q = vec3f(turn(p.xy,turnB),p.z);
    q = vec3f(q.x,turn(q.yz,0.44*id-0.295));
    return q;
}

fn block(q: vec3f, id: f32, i: i32) -> f32 {
    if (i < 15) {
        var taper: f32 = 0.652;
        if (i%3 == 0) { taper = 0.868; }
        var side: f32 = max(abs(q.x)-0.957,abs(q.z+0.211*q.x)-0.684);
        var end: f32 = max(abs(0.798*q.x+0.621*q.z)-0.793,abs(0.65*q.x-0.76*q.z)-0.78);
        var y: f32 = q.y+0.037*q.x+0.141*q.z;
        y -= 0.039*(0.5-abs(q.x))*sin(7.0*q.z+3.7*q.y);
        var heel: f32 = max(0.0,abs(q.x)-0.476);
        y += 0.17*heel;
        side = max(side,0.531*q.x-0.947*q.z-0.723);
        side = max(side,-0.361*q.x-0.892*q.z-0.631);
        var cap: f32 = max(y-0.244,-y-0.273);
        if (i%3 == 1) { cap = max(y-0.279,-y-0.371); }
        if (i%3 == 0) { cap = max(y-0.361,-y-0.673); }
        var d: f32 = max(max(side,end)-taper*y,cap);
        if (d > 0.161) { return d-0.061; }
        var u: vec2f = vec2f(q.x-0.317*q.y,q.z+q.y*0.511)+vec2f(22.0*id);
        var fissure: f32 = abs(noise2(vec2f(q.x+0.911*q.z,q.y-0.31*q.z)*3.34)-0.427);
        var splinter: f32 = 1.0-smoothstep(0.003,0.113,fissure);
        var joint: f32 = abs(noise2(u*3.7)-0.56);
        d += 0.174*joint+0.031*noise2(u*9.43)+0.027*splinter-0.043;
        d = max(d,0.837*q.x-0.461*q.y+0.341*q.z-0.747);
        d = max(d,-0.674*q.x+0.391*q.y-0.877*q.z-0.797);
        d = max(d,abs(0.524*q.x+0.664*q.y+0.536*q.z)-0.794);
        return d;
    }
    var d: f32 = max(abs(q.y+(0.62*id-0.269)*q.x-0.142*q.z)-0.543,max(abs(q.x)-0.856,abs(q.z)-0.685));
    d = max(d,abs(0.601*q.x-0.797*q.z+0.294*q.y)-0.783);
    d = max(d,abs(0.627*q.z+0.537*q.x+0.537*q.y)-0.692);
    d = max(d,abs(-0.426*q.y+0.824*q.z+0.367*q.x)-0.648);
    if (d > 0.209) { return d-0.093; }
    if (i < 144) {
        var u: vec2f = vec2f(q.x-0.316*q.y,q.z+0.789*q.y);
        var crack: f32 = abs(noise2(u*3.49+vec2f(id*57.5))-0.497);
        var groove: f32 = 1.0-smoothstep(0.003,0.121,crack);
        d += 0.113*groove+0.093*noise2((q.xy+q.yz*0.58)*6.45)-0.067;
        d = max(d,abs(0.67*q.y+0.614*q.z-0.777*q.x)-0.727);
    }
    return d;
}

// A half turn carries the stones and mercury to the rear basin.
// Its channel and magnetic poles use this same world transform.
fn rearStone(item: vec4f) -> vec4f {
    return vec4f(-item.x,item.y,-item.z-2.27,item.w);
}

fn spikeDistance(q: vec3f) -> f32 {
    var h: f32 = sat((0.769-q.y)/1.427);
    return max(length(q.xz)-0.369*h*h-0.098*h*h*sq(sq(h))-0.003,abs(q.y-0.0555)-0.7135);
}

fn obstacles(ro: vec3f, rd: vec3f, t: f32, farD: f32) -> vec4f {
    var tile: vec2i = clamp(vec2i(floor(32.0*rd.xy/max(0.00001,rd.z)))+vec2i(48,40),vec2i(0),vec2i(95,79));
    var depth: f32 = farD;
    var which: i32 = -1;
    var local: vec3f = vec3f(0.0);
    var count: i32 = 6;
    var face: i32 = 0;
    var motion: f32 = 0.0;
    var moving: bool = rigChanged();
    if (moving) {
        motion = magView();
        count = 12;
        var facing: vec3f = rd;
        var mag: vec3f = abs(rd);
        if (mag.x>mag.z && mag.x>=mag.y) {
            facing = rd.zyx;
            face = 2;
        } else if (mag.y>mag.z) {
            facing = rd.xzy;
            face = 4;
        }
        if (facing.z<0.0) { face++; }
        var size: vec2f = vec2f(24.0,26.0);
        var cell: vec2f = floor((0.5*facing.xy/abs(facing.z)+vec2f(0.5))*size);
        tile = vec2i(clamp(cell,vec2f(0.0),size-vec2f(1.0)));
    }
    for (var layer: i32 = 0; layer < count; layer++) {
        var g: i32 = layer%6;
        var rear: bool = layer>=6;
        if (rear && g==2) { continue; }
        var panel: i32 = face+6*(layer/6);
        var cell: vec2i = tile+vec2i(24*(panel%4),26*(panel/4));
        var bins: vec4f = textureLoad(fieldTex,cell+vec2i(96*g,0),0);
        if (max(max(bins.x,bins.y),max(bins.z,bins.w))<0.5) { continue; }
        for (var c: i32 = 0; c < 4; c++) {
            var bits: u32 = u32(bins[c]);
            for (var j: i32 = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                // Extract only occupied slots. Powers of two are exact in a float.
                var first: u32 = bits & (~bits+1u);
                var slot: i32 = i32(bitcast<u32>(f32(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                var i: i32 = g*96+c*24+slot;
                var entry: vec4f = textureLoad(debrisTex,vec2i(0,i),0);
                if (rear) { entry = rearStone(entry); }
                var offset: vec3f = entry.xyz-ro;
                var mid: f32 = dot(rd,offset);
                var r: f32 = entry.w;
                if (mid-1.56*r >= depth || r < 0.001) { continue; }
                if (moving) {
                    if (mid+1.56*r<=0.0) { continue; }
                } else if (mid<0.0) { continue; }
                var rel: vec3f = (rd*mid-offset)/r;
                var rr: f32 = dot(rel,rel);
                if (rr > 2.4336 || (i >= 288 && rr > 1.0)) { continue; }
                var seed: f32 = hashCell(vec2i(vec2f(f32(i),1.0)));
                var x: f32 = -sqrt(max(0.0,2.4336-rr));
                // Work in local radii measured from closest approach.
                // A camera inside the bounding sphere starts at the eye.
                var startX: f32 = (0.00002-mid)/r;
                var found: bool = false;
                if (i >= 384) {
                    if (rr < 1.0) {
                        x = -sqrt(1.0-rr);
                        if (moving && x<startX) { x = -x; }
                        found = true;
                    }
                } else if (i >= 288) {
                    // The magnetic field narrows the tip of each ferrofluid peak.
                    var radial: f32 = rel.x*rd.z-rel.z*rd.x;
                    if (radial*radial > 0.231*dot(rd.xz,rd.xz)) { continue; }
                    x = -sqrt(max(0.0,1.0-rr));
                    var endX: f32 = 1.0;
                    if (moving) {
                        endX = min(-x,(depth-mid)/r);
                        x = max(x,startX);
                        if (x>=endX) { continue; }
                    }
                    var signD: f32 = 1.0;
                    var prior: f32 = x;
                    var steps: i32 = 24;
                    if (moving) { steps = 48; }
                    for (var m: i32 = 0; m < steps; m++) {
                        var f: f32 = spikeDistance(rel+rd*x);
                        if (m==0 && moving && x==startX && f<0.0) { signD = -1.0; }
                        f *= signD;
                        var eps: f32 = mix(0.003,0.0007,motion);
                        if (moving && (signD<0.0 || x<startX+0.007)) { eps = 0.0; }
                        if (f<eps) {
                            if (moving && f<0.0) {
                                var end: f32 = x;
                                for (var b: i32 = 0; b<5; b++) {
                                    var p: f32 = (prior+end)*0.5;
                                    if (signD*spikeDistance(rel+rd*p)>0.0) { prior = p; }
                                    else { end = p; }
                                }
                                x = mix(x,(prior+end)*0.5,motion);
                            }
                            found = true;
                            break;
                        }
                        prior = x;
                        x += max(0.0003,f*0.693);
                        if (x>endX) { break; }
                    }
                    // A near-tangent exit can outlast the steps above.
                    // Use the known outer bound only if it brackets the exit.
                    if (!found && signD<0.0 && spikeDistance(rel+rd*endX)>=0.0) {
                        var end: f32 = endX;
                        for (var refine: i32 = 0; refine<12; refine++) {
                            var p: f32 = (prior+end)*0.5;
                            if (spikeDistance(rel+rd*p)<0.0) { prior = p; }
                            else { end = p; }
                        }
                        x = (prior+end)*0.5;
                        found = true;
                    }
                } else {
                    var yaw: f32 = rockYaw(i,seed,t);
                    if (rear) { yaw += 3.14159265359; }
                    var base: vec3f = intoRock(vec3f(turn(rel.xz,yaw),rel.y).xzy,seed);
                    var ray: vec3f = intoRock(vec3f(turn(rd.xz,yaw),rd.y).xzy,seed);
                    // Bound the fractured blocks in their own axes.
                    if (i>=15) {
                        var inv: vec3f = vec3f(1.0)/max(abs(ray),vec3f(0.000001));
                        var halfBox: vec3f = inv*vec3f(0.939,1.073,0.767);
                        var center: vec3f = -base*mix(-inv,inv,step(vec3f(0.0),ray));
                        var lo: vec3f = center-halfBox;
                        var hi: vec3f = center+halfBox;
                        var a: f32 = max(lo.x,max(lo.y,lo.z));
                        var b: f32 = min(hi.x,min(hi.y,hi.z));
                        if (b<a || mid+r*a>depth) { continue; }
                        x = max(x,a);
                    }
                    var ratio: f32 = 0.541;
                    if (i<15) { ratio = 0.433; }
                    var endX: f32 = 1.56;
                    if (moving) {
                        endX = min(sqrt(max(0.0,2.4336-rr)),(depth-mid)/r);
                        x = max(x,startX);
                        if (x>=endX) { continue; }
                    }
                    var signD: f32 = 1.0;
                    var prior: f32 = x;
                    var steps: i32 = 64;
                    if (moving) { steps = 80; }
                    for (var m: i32 = 0; m < steps; m++) {
                        var d: f32 = block(base+x*ray,seed,i);
                        if (m==0 && moving && x==startX && d<0.0) { signD = -1.0; }
                        d *= signD;
                        var eps: f32 = mix(0.0025,0.00081,motion);
                        if (moving && (signD<0.0 || x<startX+0.007)) { eps = 0.0; }
                        if (d<eps) {
                            // Refine sign changes on fissured faces rather
                            // than shading a point beyond the surface.
                            if (moving && d<0.0) {
                                var end: f32 = x;
                                for (var j2: i32 = 0; j2<5; j2++) {
                                    var p: f32 = (prior+end)*0.5;
                                    if (signD*block(base+p*ray,seed,i)>0.0) { prior = p; }
                                    else { end = p; }
                                }
                                x = mix(x,(prior+end)*0.5,motion);
                            }
                            found = true;
                            break;
                        }
                        prior = x;
                        x += max(0.0003,ratio*d);
                        if (x > endX || mid+r*x > depth) { break; }
                    }
                    // A near-tangent exit can outlast the steps above.
                    // Use the known outer bound only if it brackets the exit.
                    if (!found && signD<0.0 && block(base+endX*ray,seed,i)>=0.0) {
                        var end: f32 = endX;
                        for (var refine: i32 = 0; refine<12; refine++) {
                            var p: f32 = (prior+end)*0.5;
                            if (block(base+p*ray,seed,i)<0.0) { prior = p; }
                            else { end = p; }
                        }
                        x = (prior+end)*0.5;
                        found = true;
                    }
                }
                if (found && mid+r*x < depth && (!moving || mid+r*x>0.0)) {
                    depth = mid+r*x;
                    which = i+576*(layer/6);
                    local = rel+rd*x;
                }
            }
        }
    }
    return vec4f(local,f32(which+1));
}

fn draw(uv: vec2f) -> vec4f {
    var limit: f32 = textureLoad(depthTex,vec2i(uv*vec2f(textureDimensions(depthTex,0))),0).x;
    return obstacles(camera(),viewRay(uv),clockPhase(),limit);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
