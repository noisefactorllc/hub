// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    bloom: f32,
    sunset: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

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

fn flank(v: f32) -> f32 { return step(0.0,v)*2.0-1.0; }
fn pathX(z: f32) -> f32 {
    var k: f32 = 0.628318531*z;
    return 0.274*sin(k)+0.084*sin(2.0*k-0.79);
}
fn soilAt(x: f32) -> f32 { return 0.061*x+0.041*abs(x); }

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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn shotEye() -> vec3f {
    var t: f32 = wave();
    var z: f32 = 10.0*fract(uniforms.time)+0.327*(uniforms.approach-0.5);
    return vec3f(0.831*pathX(z)+0.203*(uniforms.travel-0.5)+0.051*sin(t*2.0),0.978+0.267*(uniforms.altitude-0.59)+0.037*sin(t*3.0),z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    // Ease the moving eye into the outer beds and keep it above both slopes.
    var side: f32 = max(0.0,abs(eye.x)-3.5);
    eye.x = sign(eye.x)*(min(abs(eye.x),3.5)+1.7*side/(1.7+side));
    var forward: f32 = eye.z-shotEye().z;
    var reach: f32 = max(0.0,abs(forward)-4.0);
    eye.z = shotEye().z+sign(forward)*(min(abs(forward),4.0)+2.0*reach/(2.0+reach));
    var floorY: f32 = soilAt(eye.x)+0.23;
    if (eye.y<floorY+0.28) { eye.y = floorY+0.0784/(floorY+0.56-eye.y); }
    if (eye.y>3.0) { eye.y = 3.0+3.0*(eye.y-3.0)/eye.y; }
    return eye;
}
fn juneView() -> f32 {
    var shift: f32 = max(length(camera()-shotEye()),abs(viewTanHalfFov/0.5773502691896258-1.0));
    var angle: f32 = max(length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0)));
    return smoothstep(0.0,0.50,max(shift,angle));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.23);
    film = turn(film,0.013*cos(2.0*t+0.5));
    var yz: vec2f = turn(vec2f(film.y,0.954),0.081+0.019*sin(t+0.86));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.103*(uniforms.travel-0.5)-0.021*cos(t)+0.023*sin(2.0*t));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
fn sun() -> vec3f { return normalize(vec3f(-0.497,0.119+0.061*uniforms.sunset,1.0)); }
// Place a new bed behind the eye before the old one clears the valley.
// The texture keeps roots, flowering heads and joint positions coherent.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.y);
    var f: f32 = f32(i);
    var a: f32 = hashCell(vec2i(vec2f(f,13.0)));
    var b: f32 = hashCell(vec2i(vec2f(f,37.0)));
    var c: f32 = hashCell(vec2i(vec2f(f,79.0)));
    var side: f32 = 1.0-4.0*fract(f*0.5);
    var t: f32 = wave();
    var z: f32 = (f+0.739*b)/6.0;
    if (i>=60) { z = (f-60.0+0.811*c)*0.5; }
    if (i>=80) { z = (f-80.0+0.811*a)*0.125; }
    var r: f32 = 0.043+0.087*sq(c);
    var h: f32 = 0.401+0.541*b;
    var off: f32 = side*(0.459+1.571*sq(a));
    var bow: f32 = -0.091-0.543*a;
    if (i<60 && (i%10)==0) {
        off = 0.431+0.271*c;
        r = 0.193+0.095*a;
        h = 0.539+0.277*c;
    }
    if (i>=60) {
        off = side*(0.297+0.817*sq(a));
        h = 0.433+0.594*b;
        r = 0.023+0.017*c;
    }
    if (i>=80) {
        h += 0.216*a;
        r *= 0.457;
    }
    if (i==0) { off = 0.429; z = 1.067; h = 0.387; r = 0.467; bow = 0.079; }
    if (i==1) { off = -1.221; z = 1.017; h = 1.013; r = 0.203; bow = -0.484; }
    if (i==3) { off = -1.361; z = 1.317; h = 0.389; r = 0.151; }
    if (i==5) { off = -0.637; z = 1.827; h = 0.991; r = 0.094; }
    if (i==11) { off = -0.569; z = 2.631; h = 0.88; r = 0.093; }
    if (i==61) { off = -0.811; z = 1.101; h = 0.691; r = 0.033; }
    if (i==63) { off = -0.717; z = 1.167; h = 0.379; r = 0.023; }
    if (i==81) { off = -1.361; z = 1.361; h = 1.517; }
    if (i==83) { off = -1.141; z = 1.011; h = 1.137; }
    if (i==6 || i==8) { off += 0.531; }
    if (i==10) { off = 0.537; h = 0.911; r = 0.081; }
    if (i==12) { off += 0.423; h = 0.941; r = 0.069; }
    if (i==86) { off -= 0.231; h -= 0.331; }
    if (i==89 || i==95) { off -= 0.557; }
    if (i>=80 && abs(off)<0.31) { off = 0.33*flank(off); }
    if (i==66 || i==142 || i==144) { off += 0.731; }
    if (i==106 || i==108) { off += 0.617; }
    if (i==20) { off += 0.061; h = 0.469; r = 0.387; bow = -0.169; }
    if (i==50) { off += 0.263; h = 0.516; r = 0.317; bow = -0.211; }
    if (i==81) { h -= 0.051; }
    if (i==85) { z = 1.133; h = 1.317; off = -1.167; }
    if (i==76 || i==74 || i==78) { off += 1.157; }
    if (i==146 || i==140) { off += 0.519; }
    if (i==7) { off = -0.623; h = 0.399; r = 0.057; bow = -0.177; }
    if (i==5) { off -= 0.271; }
    if (i==11) { off -= 0.371; }
    if (i==9) { off -= 0.219; h -= 0.199; }
    if (i==81) { off += 0.239; }
    if (i==83) { off -= 0.053; h = 1.29; }
    if (i==82 || i==84) { off += 0.57; }
    if (i==91 || i==97) { h += 0.171; }
    if (i==88 || i==90) { off += 0.673; h += 0.201; }
    if (i==48) { off += 0.671; h -= 0.211; }
    if (i==145) { off = -0.811; h = 0.691; }
    var eyeZ: f32 = camera().z;
    // Each plant now supplies the two adjoining periods. Changing the
    // viewing direction must never transport a plant through the eye.
    if (rigChanged()) { z = eyeZ+10.0*fract((z-eyeZ)*0.1); }
    else { z = eyeZ-0.673+10.0*fract((z-eyeZ+0.673)*0.1); }
    var x: f32 = pathX(z)+off;
    var u: f32 = 3.0*t+1.31*x+7.913*a;
    var swing: f32 = uniforms.wind*(0.117*sin(u)+0.073*cos(t*2.0+7.4*c));
    var lean: f32 = 0.163*(a-0.47)+swing;
    var axis: vec3f = normalize(vec3f(-0.287*side+lean,0.718+0.407*b,bow));
    if (r>0.291) { axis = normalize(vec3f(-0.581+0.11*lean,0.831,bow)); }
    var y: f32 = soilAt(x);
    var root: vec3f = vec3f(x,y-0.089,z);
    var joint: vec3f = vec3f(x+0.243*lean,y+0.453*h,z+0.041*cos(u));
    var tip: vec3f = vec3f(x+lean,y+h+0.231*swing,z+0.063*sin(u));
    if (i>=60) {
        var span: f32 = 0.193+0.137*a;
        if (i>=80) { span = 0.263+0.377*c; }
        var k: f32 = 0.813+0.433*b;
        if (i>=80) { k = 0.353+0.591*b; }
        // Root the culm below the bend at rest. Keep the grain head
        // free to swing, even when a short plant bows close to the soil.
        var rootX: f32 = x+side*span;
        var rootZ: f32 = z-0.079*c;
        var drop: f32 = 0.223*k;
        if (i>=80) {
            rootX = x-span+0.167;
            rootZ = z-0.127*a;
            drop = 0.817*k;
        }
        // Keep rooted stalks in the planted verge. The overhanging
        // tassels can still sweep across the open track in a gust.
        var bank: f32 = flank(off);
        var lane: f32 = pathX(rootZ);
        var verge: f32 = 0.299+0.211*sq(c)+0.107*b;
        rootX = lane+bank*max(verge,bank*(rootX-lane));
        var ground: f32 = soilAt(rootX);
        root = vec3f(rootX,ground-0.089,rootZ);
        var height: f32 = max(0.101,tip.y-ground);
        var rise: f32 = max(0.117,height-min(drop,0.641*height));
        joint = vec3f(rootX+0.257*lean,ground+rise,rootZ+0.031*sin(u));
        axis = vec3f(k,0.0,0.0);
    }
    if (pixel.x<1.0) { return vec4f(tip,r); }
    if (pixel.x<2.0) { return vec4f(axis,a); }
    if (pixel.x<3.0) { return vec4f(joint,b); }
    return vec4f(root,c);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
