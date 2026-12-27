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
    arc: f32,
    drift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// A tube of ice opening to the right. The elevation of the cornice
// and the points of attachment of the pendants use the same curve.
fn ceilingRadius() -> f32 { return 3.73+0.991*uniforms.arc; }
fn endOfIce(x: f32) -> f32 {
    return 8.97-0.479*(x+2.37)+0.249*cos(x*1.31)+0.107*sin(3.09*x);
}
fn bulge(p: vec3f) -> f32 {
    var u: f32 = 0.73*p.y+0.491*p.x;
    var broad: f32 = p.z+0.317*u+0.291*sin(u*1.31+p.z*0.331);
    var roll: f32 = 0.211*cos(3.11*broad)+0.127*sin(1.27*u-1.391*p.z);
    var fold: f32 = 0.091*sin(6.17*broad-1.781*u+1.11*cos(p.z+u*2.17));
    return roll+fold;
}

// The land texture carries both the snow bed and a second chart
// unrolled along the glacier. Pendants and eye rays meet the same lip.
fn chart(p: vec3f) -> vec2f {
    return vec2f(0.749*p.y+0.619*p.x,p.z);
}
fn hollow(q: vec2f) -> vec3f {
    var pos: vec2f = clamp((q+vec2f(6.0,4.0))*32.0-vec2f(0.5),vec2f(-192.0,-576.0),vec2f(830.999,702.999));
    var f: vec2f = fract(pos);
    var a: vec2i = vec2i(floor(pos))+vec2i(192,576);
    var r: vec3f = mix(textureLoad(landTex,a,0).yzw,textureLoad(landTex,a+vec2i(1,0),0).yzw,f.x);
    var s: vec3f = mix(textureLoad(landTex,a+vec2i(0,1),0).yzw,textureLoad(landTex,a+vec2i(1),0).yzw,f.x);
    return mix(r,s,f.y);
}
fn vault(p: vec3f) -> f32 {
    var height: f32 = ceilingRadius();
    var left: f32 = max(0.0,4.61-p.x-0.049*p.z);
    var q: vec2f = vec2f(left/8.23,(p.y-0.531)/height);
    var roof: f32 = height*(1.0-length(q));
    var face: f32 = p.z-endOfIce(p.x);
    var ripple: f32 = bulge(p);
    roof += ripple;
    if (abs(roof)<0.347) { roof += hollow(chart(p)).x*(1.0-smoothstep(0.211,0.347,abs(roof))); }
    face += 0.341*ripple;
    var h: f32 = max(0.0,0.317-abs(face-roof));
    return max(face,roof)+0.789*h*h;
}

fn snowSample(pixel: vec2f) -> f32 {
    var i: vec2i = vec2i(floor(pixel))+vec2i(192,576);
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).r,textureLoad(landTex,i+vec2i(1,0),0).r,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).r,textureLoad(landTex,i+vec2i(1,1),0).r,f.x),f.y);
}

fn floorAt(p: vec2f) -> f32 {
    var q: vec2f = p/0.084+vec2f(319.5,85.5);
    var nearGrid: vec2f = clamp(q,vec2f(-32.0,-416.0),vec2f(671.0,543.0));
    var span: vec2f = q-nearGrid;
    var pixel: vec2f = nearGrid+2.0*span/(vec2f(1.0)+sqrt(vec2f(1.0)+0.324*abs(span)));
    var h: f32 = snowSample(clamp(pixel,vec2f(-192.0,-576.0),vec2f(830.999,702.999)));
    return h;
}

fn rearLip(x: f32) -> f32 {
    return -11.71+0.173*x+0.391*sin(0.91*x+1.13)+0.113*cos(2.31*x);
}

// The roof crossing is evaluated in the pose pass. Even the fine fringe
// is set into the displaced ice, and follows the rise of the whole arch.
fn draw(pixel: vec2f) -> vec4f {
    var i: f32 = floor(pixel.y);
    var g: f32 = floor(i*0.1);
    var j: f32 = i-g*10.0;
    var a: f32 = hashCell(vec2i(vec2f(i,21.0)));
    var b: f32 = hashCell(vec2i(vec2f(i,13.0)));
    var c: f32 = hashCell(vec2i(vec2f(i,47.0)));
    var x: f32 = -3.871+0.941*g+0.084*j+0.141*(a-0.5);
    var z: f32 = 0.0;
    var span: f32 = 0.317+1.231*b*b;
    var r: f32 = 0.027+0.061*a*b;
    var yaw: f32 = 0.0;
    var tilt: f32 = (a-0.5)*0.039;
    var center: vec3f = vec3f(0.0);
    var axis: vec3f = vec3f(0.0,1.0,0.0);
    var right: vec3f = vec3f(1.0,0.0,0.0);
    var front: vec3f = vec3f(0.0,0.0,1.0);
    var extent: vec3f = vec3f(0.0);
    if (i<110.0 || (i>=200.0 && i<290.0)) {
        if (i==85.0) { x = 3.911; span = 2.191; r = 0.14; }
        if (i==92.0) { x = 4.517; span = 2.421; r = 0.159; }
        if (i==81.0) { x = 3.431; span = 1.617; r = 0.071; }
        if (i==22.0) { x = -1.631; span = 1.791; r = 0.077; }
        z = endOfIce(x)-0.637-0.491*c*c-0.731*r;
        if (i>=200.0) {
            x = -2.251+0.939*(g-20.0)+0.091*j+0.121*(a-0.5);
            z = rearLip(x)+0.683+0.771*c*c+0.37*r;
            span = 0.293+1.811*b*b+0.391*a;
            if (j==4.0) { span += 0.619; r += 0.057; }
        }
        var lo: f32 = 0.531;
        var hi: f32 = 6.63;
        for (var k: i32 = 0; k < 11; k++) {
            var y: f32 = (lo+hi)*0.5;
            if (vault(vec3f(x,y,z))>0.0) { lo=y; } else { hi=y; }
        }
        span = min(span+0.597,lo+0.137);
        var top: f32 = hi+0.671+0.397*(1.0-smoothstep(-3.37,-1.83,x));
        span += top-hi-0.671;
        center = vec3f(x,top-0.5*span,z);
        extent = vec3f(r,span*0.5,r);
        axis = normalize(vec3f(tilt,1.0,0.017*(b-0.5)));
        right = normalize(cross(axis,front));
        front = cross(right,axis);
    } else {
        var index: f32 = i-110.0;
        var row: f32 = floor(index*0.2);
        var lane: f32 = index-row*5.0;
        x = (lane-2.0)*2.49+0.771*(a-0.5)+0.471;
        z = 4.317+2.847*row+1.317*(b-0.5);
        var y: f32 = 0.171+0.241*c;
        var pitch: f32 = -0.17-0.311*b;
        var roll: f32 = (a-0.5)*1.73;
        yaw = 0.317+1.87*(c-0.5);
        extent = vec3f(0.641+1.241*a,0.261+0.217*b,0.397+0.51*c);
        if (index==0.0) { x=-2.73; z=5.91; yaw=0.71; roll=0.93; pitch=-0.471; }
        if (index==1.0) { x=-2.67; z=3.93; y=0.071; yaw=-0.311; roll=-0.24; pitch=-0.211; extent=vec3f(1.791,0.437,0.731); }
        if (index==2.0) { x=0.917; z=3.641; y=0.091; yaw=0.311; roll=0.331; pitch=-0.237; extent=vec3f(1.521,0.371,0.631); }
        if (index==3.0) { x=3.117; z=5.261; y=0.157; yaw=-0.53; roll=0.91; pitch=-0.241; extent=vec3f(1.97,0.61,0.649); }
        if (index==6.0) { x=-2.931; z=9.314; y=0.171; yaw=0.061; roll=0.51; pitch=-0.437; }
        if (index==7.0) { x=0.137; z=6.91; y=0.217; yaw=0.171; roll=0.139; pitch=-0.197; extent=vec3f(2.13,0.481,0.783); }
        if (index==8.0) { x=2.17; z=9.337; yaw=0.157; pitch=-0.291; roll=0.71; }
        if (index>=30.0) {
            var l: f32 = index-30.0;
            var band: f32 = floor(l*0.1);
            x = (l-10.0*band-4.5)*0.831+0.79*(a-0.41);
            z = 2.739+band*1.111+0.791*c;
            y = 0.141+0.187*b;
            extent = vec3f(0.081+0.317*c,0.051+0.17*b,0.107+0.171*a);
            yaw = 4.139*b;
            if (z<4.941 && x< -0.91) { z += 3.191; }
            if (z<4.471 && x>0.31 && x<2.31) { z += 2.671; }
            roll += 0.67;
        }
        if (i>=290.0) {
            var bank: f32 = g-29.0;
            var side: f32 = 4.0*fract(bank*0.5)-1.0;
            var stretch: f32 = floor(bank*0.5);
            // The high columns lean away from the channel. Each band
            // has its own fracture strike, with smaller chips at its foot.
            if (i<350.0) {
                x = side*(3.81+1.07*j+0.991*(a-0.5));
                z = -5.517-6.171*stretch+2.137*(b-0.5)+0.991*sin(x);
                var crown: f32 = 0.611+1.931*c*c+0.251*a;
                if (abs(x)<6.731 && z> -12.63) { crown *= 0.461; }
                y = floorAt(vec2f(x,z))+0.531*crown;
                extent = vec3f(0.391+0.757*b,crown,0.511+0.417*a);
                yaw = 0.691*side+0.561*a+0.817*stretch;
                pitch = side*(0.17+0.193*a);
                roll = 0.741*(b-0.5);
            } else if (i<460.0) {
                x = (j-4.5)*1.131+1.471*(a-0.5)+0.631*sin(1.73*bank);
                z = -3.631-1.811*(g-35.0)-1.031*c;
                yaw = 3.131*a+0.911*b;
                pitch = 0.731*(b-0.5);
                roll = 1.197*(c-0.5);
                var chip: f32 = 0.19+0.931*b*b;
                extent = chip*vec3f(0.611+0.531*a,0.191+0.311*c,0.21+0.317*b);
                y = floorAt(vec2f(x,z))+0.127*chip;
            } else {
                x = side*(11.73+2.19*c);
                z = 2.37*j+1.337*(a-0.5);
                var crown: f32 = 0.619+2.317*c*c;
                y = floorAt(vec2f(x,z))+0.513*crown;
                extent = vec3f(0.931+0.571*a,crown,0.711+0.719*b);
                yaw = 0.491+0.613*c;
                pitch = side*(0.271+0.131*a);
                roll = 0.711*(b-0.5);
            }
        }
        center = vec3f(x,y,z);
        right = normalize(vec3f(cos(yaw),pitch,sin(yaw)));
        front = normalize(cross(right,vec3f(-sin(yaw)*roll,1.0,cos(yaw)*roll)));
        axis = cross(front,right);
    }
    if (pixel.x<1.0) { return vec4f(center,a); }
    if (pixel.x<2.0) { return vec4f(right,extent.x); }
    if (pixel.x<3.0) { return vec4f(axis,extent.y); }
    return vec4f(front,extent.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
