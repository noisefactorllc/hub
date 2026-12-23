// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    lanterns: f32,
    sunbeams: f32,
    brass: f32,
    incense: f32,
    glaze: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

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

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}
fn walkEye() -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    return vec3f((uniforms.sway-0.5)*1.25+0.10*sin(t),1.617+(uniforms.altitude-0.5)*0.65+0.025*sin(t*2.0),fract(uniforms.travel)*PERIOD_Z+0.912);
}
// The wares are shared by the camera and the mirrored eye below the tiles.
// Each record holds the centre and shape, physical radii and finish.
fn draw(pixel: vec2f) -> vec4f {
    var eye: vec3f = walkEye();
    var fwd: vec3f = normalize(vec3f(-0.75*eye.x,3.226+(uniforms.altitude-0.5)*0.25-eye.y,18.0));
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    // Build the view and its mirror from one point in the aisle.
    var reach: f32 = 0.0;
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.8);
        eye.x = clamp(eye.x,-2.37,2.37);
        eye.y = clamp(eye.y,0.045,4.98);
        eye.z = wrapMod(eye.z,PERIOD_Z);
        reach = 0.25;
    }
    var t: f32 = TAU*fract(uniforms.time);
    var lane: i32 = i32(pixel.x)%4;
    var bay: i32 = i32(pixel.y)/192+((i32(pixel.x)/4)%2)*6;
    var index: i32 = i32(pixel.y)%192;
    var i: i32 = index%96;
    var side: f32 = 1.0;
    if (index<96) { side = -1.0; }
    // The rear atlas walks the same bays in reverse order. Keep
    // positions in world space so their materials and shadows agree.
    if (pixel.x>=8.0) { bay = -bay; reach = -reach; }
    var cell: f32 = floor((eye.z-reach)/4.0)+f32(bay);
    var z: f32 = 4.0*cell+2.0;
    var id: f32 = wrapMod(cell,6.0);
    var key: vec2f = vec2f(f32(index),id);
    var a: f32 = hash21(vec2i(key));
    var b: f32 = hash21(vec2i(key+vec2f(137.0)));
    var c: f32 = hash21(vec2i(key+vec2f(129.0,57.0)));
    var kind: f32 = 1.0;
    var p: vec3f = vec3f(0.0);
    var r: vec3f = vec3f(0.0);
    var shop: f32 = wrapMod(cell+step(0.0,side)*3.0,6.0);
    var dense: f32 = hash21(vec2i(vec2f(shop,76.0)));
    if (i<28) {
        // Deep shelves with changes of scale and irregular spacing.
        var row: f32 = f32(i/7);
        var col: f32 = f32(i%7)-3.0;
        p = vec3f(3.611+0.321*c,0.681+row*0.729,z+col*0.389+0.049*(a-0.5));
        r = vec3f(0.131+0.059*a,0.311+0.339*b,0.133+0.057*a);
    } else if (i<34) {
        kind = 2.0;
        p = vec3f(3.867,0.639+0.729*f32(i-28),z);
        r = vec3f(0.493,0.042,1.376);
    } else if (i<48) {
        // Wall-mounted and leaning platters overlap the edges of the shop.
        var row: f32 = f32((i-34)/2);
        var nearZ: f32 = 1.0-2.0*f32(i%2);
        var width: f32 = 0.173+0.043*b;
        p = vec3f(2.576,0.792+0.447*row+0.259*step(3.5,row),z+nearZ*(1.657+0.087*c));
        if (row>4.5) {
            width = 0.304+0.149*a;
            if (row>5.5 && shop!=1.0) { width *= 0.713; }
            p = vec3f(2.379-(row-5.0)*0.226,width,z+nearZ*(1.761-0.614*(row-5.0)));
        }
        if (row<4.5 && (shop==0.0 || shop==3.0 || (nearZ>0.0 && (shop==2.0 || shop==5.0)) || (shop==1.0 && row>=2.0))) {
            p = vec3f(3.525,1.03+row*0.519,z+nearZ*1.226);
        }
        if (row>5.5 && (shop==3.0 || shop==0.0 || nearZ>0.0)) {
            p = vec3f(3.234,width,z+nearZ*1.193);
        }
        r = vec3f(0.068,width,width);
        kind = 3.0;
    } else if (i<60) {
        // Low cedar tables, carved feet and rails facing the aisle.
        var atEnd: f32 = 2.0*f32(i%2)-1.0;
        var zone: f32 = 2.0*f32(i/2%2)-1.0;
        var level: f32 = floor(f32(i-48)*0.25);
        kind = 2.0;
        p = vec3f(2.543+zone*0.218,0.296,z+atEnd*0.887);
        r = vec3f(0.039,0.296,0.039);
        if (level==1.0) {
            p = vec3f(2.543+zone*0.249,0.21+0.297*f32(i%2),z);
            r = vec3f(0.017,0.029,0.934);
        }
        if (level==2.0) {
            p = vec3f(2.543,0.568,z+atEnd*0.497);
            r = vec3f(0.351,0.032,0.501);
            if (zone>0.0) { p = vec3f(2.543,0.373,z+atEnd*0.887); r = vec3f(0.241,0.031,0.041); }
        }
    } else if (i<76) {
        var col: f32 = f32((i-60)%5)-2.0;
        p = vec3f(2.409+0.283*f32((i-60)/5),0.60,z+0.379*col+0.043*(c-0.5));
        r = vec3f(0.104+0.057*a,0.203+0.316*b,0.098+0.031*a);
        if (i>=70) {
            p = vec3f(2.137+0.141*a,0.0,z+0.383*(f32(i-70)-2.5));
            r = vec3f(0.141+0.079*c,0.326+0.443*b,0.119+0.056*c);
        }
    } else if (i<82) {
        var row: f32 = f32((i-76)/2);
        var nearZ: f32 = 1.0-2.0*f32(i%2);
        p = vec3f(3.079,1.019+0.749*row,z+nearZ*1.241);
        kind = 4.0;
        r = vec3f(0.293,0.293,0.064);
    } else {
        var k: i32 = (i-82)/2;
        var dk: f32 = f32(k);
        var dx: f32 = 0.0;
        var scale: f32 = 1.0;
        var dz: f32 = -1.14;
        var dy: f32 = 3.753;
        if (k==0) { dx = 1.811; dy = 3.953; dz = -1.074; scale = 0.89; }
        if (k==1) { dx = 1.18; dy = 3.811; dz = 0.23; }
        if (k==2) { dx = 1.983; dy = 3.126; dz = 1.301; scale = 0.79; }
        if (k==3) { dx = 0.71; dy = 3.849; dz = 1.409; scale = 0.849; }
        if (k==4) { dx = 2.728; dy = 2.339; dz = 0.853; scale = 0.677; }
        if (k==5) { dx = 3.039; dy = 2.633; dz = -0.753; scale = 0.653; }
        if (k==6) { dz = side*1.07; dy = 3.651; }
        var pairKey: vec2f = vec2f(floor(f32(index)*0.5),id);
        var seed: f32 = hash21(vec2i(pairKey+vec2f(76.0)));
        var phase: f32 = seed*6.28+id+dk;
        var tilt: f32 = 0.048*sin(t*2.0+phase)+0.031*sin(t+phase*2.0);
        kind = 5.0;
        r = vec3f(0.245,0.231+0.099*seed,0.245)*scale;
        if (k==6 || (k==1 && seed>0.61)) { kind = 6.0; r = vec3f(0.224,0.382,0.224); }
        if ((k==0 && seed>0.31) || (k==2 && seed>0.81)) { kind = 7.0; r = vec3f(0.342,0.342,0.342); }
        p = vec3f(dx+tilt,dy+0.317*(seed-0.5),z+dz+0.071*cos(phase+t));
        if (i%2==1) {
            kind = 8.0;
            r = vec3f(0.008,(5.37-p.y)*0.5,0.008);
            p.y += r.y;
        }
        a = seed;
    }
    if (i<76 && i>=48) {
        var shift: f32 = 0.681*step(0.73,dense)-0.224*step(dense,0.51);
        p.x += shift;
    }
    if (i>=70 && i<76 && (shop==0.0 || shop==2.0 || shop==4.0 || i%2==1)) { p.x += 0.996; }
    p.x *= side;
    if (kind==1.0) { p.y += 0.5*r.y; r.y *= 0.5; }
    if (lane==0) { return vec4f(p,kind); }
    if (lane==1) { return vec4f(r,a); }
    if (lane==3) { eye.y = -eye.y; }
    var head: vec3f = p-eye;
    if (pixel.x>=8.0) { head.z = -head.z; }
    var pad: vec3f = r;
    if (kind==1.0) { pad = r*vec3f(1.06,1.03,1.89); }
    if (kind==3.0) { pad.x += 0.147; }
    if (kind>=5.0 && kind<7.0) { pad.y *= 1.39; }
    if (head.z+pad.z<=0.0) { return vec4f(2.0,2.0,-2.0,-2.0); }
    var a0: vec2f = (head.xy-pad.xy)/max(0.0000001,head.z-pad.z);
    var a1: vec2f = (head.xy+pad.xy)/max(0.0000001,head.z-pad.z);
    var b0: vec2f = (head.xy-pad.xy)/max(0.0000001,head.z+pad.z);
    var b1: vec2f = (head.xy+pad.xy)/max(0.0000001,head.z+pad.z);
    return vec4f(min(a0,b0),max(a1,b1));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
