@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> travel: f32;
@group(0) @binding(3) var<uniform> bend: f32;
@group(0) @binding(4) var<uniform> archHeight: f32;
@group(0) @binding(5) var<uniform> bounce: f32;
@group(0) @binding(6) var<uniform> gloss: f32;
@group(0) @binding(7) var<uniform> alpha: f32;
@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(10) var inputTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
var<private> eye: vec3f;
var<private> ray: vec3f;
var<private> rr_phase: f32;
var<private> depth: f32;
var<private> rr_normal: vec3f;
var<private> dye: f32;
var<private> occlusion: f32;
var<private> ground: vec3f;
var<private> contact: f32;
var<private> crownCoverage: f32;
var<private> valley: f32;
var<private> glint: vec3f;

fn hash(key: u32) -> f32 {
    var k = key;
    k = (k^(k>>16u))*2246822519u;
    k = (k^(k>>13u))*3266489917u;
    return f32(k>>8u)/16777216.0;
}

fn cellValue(id: f32) -> f32 {
    return hash(u32(i32(floor(id*64.0+0.3))));
}

fn candy(c: f32) -> vec3f {
    if (c < 0.0) { return vec3f(1.0,0.97,0.84); }
    if (c < 0.18) { return vec3f(0.19,0.74,1.0); }
    if (c < 0.34) { return vec3f(1.0,0.51,0.70); }
    if (c < 0.49) { return vec3f(0.98,0.19,0.34); }
    if (c < 0.64) { return vec3f(1.0,0.69,0.055); }
    if (c < 0.77) { return vec3f(0.98,0.84,0.91); }
    if (c < 0.88) { return vec3f(0.47,0.40,0.90); }
    return vec3f(1.0,0.43,0.21);
}

fn course(z: f32) -> f32 {
    return bend * (0.35*sin(z*2.3+1.3)+0.12*sin(z*4.9+0.41)) * smoothstep(0.6,3.4,abs(z));
}

fn widthAt(z: f32) -> f32 {
    return 0.605 + 0.14*cos(z*2.1) + 0.009*abs(z) + 0.15*(1.0-smoothstep(2.95,4.15,abs(z)));
}

fn hill(x: f32,z: f32) -> f32 {
    var d: f32 = max(0.0,abs(x-course(z))-widthAt(z));
    return min(d*0.92, 0.46+abs(z)*0.104+0.37*sin(x*1.8+z*0.61));
}

fn pearl(rr_center: vec3f,radius: f32,rr_tint: f32,rr_shade: f32) {
    var dif: vec3f = rr_center-eye;
    var b: f32 = dot(dif,ray);
    var v: vec3f = ray*b - dif;
    var h: f32 = radius*radius-dot(v,v);
    if (h>0.0 && b>0.0 && b-radius<depth) {
        var d: f32 = b-sqrt(h);
        if (d>0.0 && d<depth) {
            depth = d;
            rr_normal = (v-ray*sqrt(h))/radius;
            dye = rr_tint;
            occlusion = rr_shade;
        }
    }
}

// At a grazing angle the curved shell hides the cords behind it.
// Follow the distance to the nearest cord inside its bounded depth.
fn archSide(rr_center: vec3f,size: f32,rr_seed: f32) {
    var tube: f32 = size*0.083;
    var limit: f32 = tube*1.24;
    var p: vec3f = eye-rr_center;
    var start: f32 = 0.0;
    var stopAt: f32 = depth;
    if (abs(ray.z)>0.00001) {
        var mid: f32 = -p.z/ray.z;
        var span: f32 = limit/abs(ray.z);
        start = max(0.0,mid-span);
        stopAt = min(depth,mid+span);
    } else if (abs(p.z)>limit) { return; }
    if (abs(ray.x)>0.00001) {
        var mid: f32 = -p.x/ray.x;
        var span: f32 = (size+limit)/abs(ray.x);
        start = max(start,mid-span);
        stopAt = min(stopAt,mid+span);
    }
    if (start>=stopAt) { return; }
    for (var i: i32 =0;i<20;i++) {
        var v: vec3f = p+ray*start;
        var q: vec2f = vec2f(v.x,max(0.0,v.y));
        var r: f32 = max(length(q),0.00001);
        var rr_index: f32 = clamp(floor((size-r)/(tube*1.95)),0.0,4.0);
        var delta: f32 = r-size+tube*(rr_index*1.95+1.0);
        var d: f32 = length(vec2f(delta,v.z))-limit;
        if (d<0.0008) {
            depth = start;
            rr_normal = normalize(vec3f(q*delta/r,v.z));
            dye = 3.0+fract(rr_seed+0.179*rr_index);
            valley = smoothstep(0.06,0.88,1.0-abs(delta)/tube);
            crownCoverage = 1.0;
            occlusion = 1.0;
            return;
        }
        start += d;
        if (start>=stopAt) { return; }
    }
}

// Sweeping a round cord around the crown and down each vertical leg
// keeps the color and lighting continuous at the spring line.
fn arch(rr_center: vec3f,size: f32,rr_seed: f32) {
    if (abs(ray.z)<0.37) { archSide(rr_center,size,rr_seed); return; }
    var t: f32 = (rr_center.z-eye.z)/ray.z;
    if (t<0.0 || t>depth+size) { return; }
    var rr_offset: vec2f = eye.xy + ray.xy*t - rr_center.xy;
    if (rr_offset.y>size || abs(rr_offset.x)>size) { return; }
    var q: vec2f = vec2f(rr_offset.x,max(0.0,rr_offset.y));
    var r: f32 = length(q);
    var tube: f32 = size*0.083;
    var rr_index: f32 = floor((size-r)/(tube*1.95));
    if (rr_index<0.0 || rr_index>4.0 || r<0.001) { return; }
    var rr_dir: vec2f = q/r;
    var core: vec2f = rr_center.xy + rr_dir*(size-tube*(rr_index*1.95+1.0));
    core.y += min(0.0,rr_offset.y);
    var previous: f32 = depth;
    pearl(vec3f(core,rr_center.z),tube*1.24,3.0+fract(rr_seed+0.179*rr_index),1.0);
    if (depth < previous) {
        var footprint: f32 = t*viewTanHalfFov*2.0/resolution.y;
        var edge: f32 = min(size-r,r-size+tube*9.75);
        crownCoverage = smoothstep(-0.18,0.94,edge/footprint);
        valley = smoothstep(0.06,0.88,1.0-abs(size-r-tube*(rr_index*1.95+1.0))/tube);
    }
}

fn stem(bottom: vec3f,lengthY: f32,r: f32,color: f32) {
    var t: f32 = dot(bottom.xz-eye.xz,ray.xz)/max(0.00001,dot(ray.xz,ray.xz));
    var core: vec3f = bottom;
    core.y += clamp(eye.y+t*ray.y-bottom.y,0.0,lengthY);
    pearl(core,r,color,0.95);
}

// A softened drop spreads across the bank as it lands.
fn pool(rr_center: vec3f,axes: vec3f,color: f32) {
    var v: vec3f = ray/axes;
    var q: vec3f = (rr_center-eye)/axes;
    var a: f32 = dot(v,v);
    var b: f32 = dot(v,q);
    var c: f32 = dot(q,q)-1.0;
    var disc: f32 = b*b-a*c;
    if (disc>0.0) {
        var t: f32 = (b-sqrt(disc))/a;
        if (t>0.0 && t<depth) {
            depth = t;
            rr_normal = normalize((v*t-q)/axes);
            dye = color;
            occlusion = 0.91;
        }
    }
}

// Repeat the same procession in world space. The distance covered in
// one loop also sets the spacing, so every setting joins at the seam.
fn reach() -> f32 {
    return 2.9+5.7*travel;
}

fn droplet(site: vec2f,size: f32,color: f32,ride: f32) {
    if (size<0.0002) { return; }
    var wave: f32 = bounce*0.34*(1.0+sin(3.0*rr_phase+5.0*site.y+17.0*color));
    pearl(vec3f(site.x,(ride+wave)*size,site.y),size,color,1.0);
    if (abs(ground.z-site.y)>size*3.8) { return; }
    var d: vec2f = (ground.xz-site)/size;
    var ring: f32 = length(d);
    var rr_shade: f32 = length(d-vec2f(0.31,-0.18));
    contact = min(contact,0.49+0.51*smoothstep(0.71,1.90,rr_shade));
    var shine: f32 = max(0.0,1.0-length(vec2f(0.89,0.46)*d+vec2f(0.0,0.70)));
    glint += (candy(color)-vec3f(0.51))*shine*gloss;
    glint += vec3f(1.0,0.68,0.45)*exp(-20.0*abs(ring-1.11))*gloss*(1.0-ride);
}

// Intersect the ray with the band of floating sweets, then visit only
// the rows crossed between the upper surface and the river bed.
fn syrupFlow() {
    if (travel<=0.0) { return; }
    var lo: f32 = 0.0;
    var hi: f32 = depth;
    if (abs(ray.y)>0.00001) {
        var t0: f32 = -eye.y/ray.y;
        var t1: f32 = (0.62-eye.y)/ray.y;
        lo = max(lo,min(t0,t1));
        hi = min(hi,max(t0,t1));
    } else if (eye.y<0.0 || eye.y>0.62) { return; }
    if (hi<lo) { return; }
    var a: vec2f = eye.xz+ray.xz*lo;
    var b: vec2f = eye.xz+ray.xz*hi;
    if (min(a.x,b.x)>1.90 || max(a.x,b.x)< -1.90) { return; }
    var pitch: f32 = reach()/32.0;
    var advance: f32 = fract(time)*32.0;
    var strength: f32 = smoothstep(0.0,0.29,travel);
    var rr_scale: f32 = strength*sqrt(pitch/0.19);
    var first: f32 = floor(max(-18.0,min(a.y,b.y)-0.54)/pitch+advance);
    var last: f32 = ceil(min(18.0,max(a.y,b.y)+0.54)/pitch+advance);
    for (var i: i32 =0;i<128;i++) {
        var row: f32 = first+f32(i);
        if (row>last) { break; }
        var id: f32 = row-32.0*floor(row/32.0);
        var z: f32 = (row+0.56*cellValue(id+9.2)-advance)*pitch;
        var amount: f32 = rr_scale*(1.0-smoothstep(13.0,17.5,abs(z)));
        if (amount<0.001) { continue; }
        var bendX: f32 = course(z);
        var halfWidth: f32 = widthAt(z);
        var lane: f32 = 1.54*(fract(id*0.40625+0.17)-0.5);
        var u: f32 = bendX+halfWidth*lane;
        var m: f32 = cellValue(id+0.63);
        var size: f32 = (0.043+0.083*m*m)*amount;
        var ride: f32 = 0.11+0.75*cellValue(id+7.1);
        droplet(vec2f(u,z),size,cellValue(id+11.4),ride);
        var v: f32 = bendX+halfWidth*(0.86-1.72*cellValue(id+21.1));
        droplet(vec2f(v,z+pitch*0.36),(0.018+0.035*cellValue(id+4.5))*amount,cellValue(id+13.3),0.75);
        // A pair of higher streams rolls just above the two lips.
        for (var j: i32 =0;j<2;j++) {
            var key: f32 = id+f32(j)*13.01;
            var radius: f32 = (0.046+0.065*cellValue(key+3.14))*amount;
            var x: f32 = bendX+(f32(j)*2.0-1.0)*(halfWidth+0.04+0.16*cellValue(key+5.1));
            var y: f32 = radius*(0.97+0.32*bounce*(1.0+sin(key+rr_phase*2.0)))+0.92*(abs(x-bendX)-halfWidth);
            pearl(vec3f(x,y,z),radius,cellValue(key+2.5),0.98);
        }
    }
}

fn friendAt(site: vec3f,radius: f32,color: f32,id: f32) {
    var lift: f32 = 0.19*bounce*(1.0-cos(rr_phase*2.0+id));
    var p: vec3f = site+vec3f(0.0,lift*radius,0.0);
    var axis: vec3f = p-eye;
    var nearPoint: vec3f = dot(axis,ray)*ray-axis;
    if (dot(nearPoint,nearPoint)>12.0*radius*radius) { return; }
    pearl(p,radius,color+2.0,1.0);
    if (id==0.0) {
        stem(p+vec3f(0.075,0.30,-0.08),0.32,0.055,5.25);
        var foot: vec3f = site-vec3f(0.0,0.49,0.0);
        pool(foot,vec3f(0.41,0.18,0.40),0.72);
        pool(foot+vec3f(0.21,-0.06,-0.19),vec3f(0.22,0.15,0.24),0.72);
        pool(foot+vec3f(-0.09,-0.19,-0.09),vec3f(0.54,0.18,0.61),0.11);
        for (var i: i32 =0;i<4;i++) {
            var u: f32 = (f32(i)-1.5)*0.54;
            var v: f32 = sqrt(1.0-u*u);
            var h: f32 = 0.99+cellValue(f32(i)+4.3)*0.47;
            var start: vec3f = p+radius*vec3f(0.85*u,-h,-0.81*v);
            stem(start,radius*(h-0.12),radius*0.168,color);
        }
        return;
    }
    for (var j: i32 =0;j<2;j++) {
        var s: f32 = f32(j)*2.0-1.0;
        pearl(p+radius*vec3f(s*0.50,0.80,-0.05),radius*0.31,color,0.98);
        pearl(p+radius*vec3f(s*0.42,-0.75,-0.37),radius*0.34,color,0.83);
        pearl(p+radius*vec3f(s*0.83,-0.26,-0.20),radius*0.32,color,0.93);
    }
}

fn bankCell(k: f32,rowZ: f32,z: f32,cell: f32,rr_scale: f32,rr_offset: f32,p: vec2f) {
    var rr_seed: f32 = k*5.3125+cell*1.46875;
    var x: f32 = (cell+0.5-rr_offset)*rr_scale;
    var r: f32 = rr_scale*(0.26+cellValue(rr_seed)*0.216)/clamp(0.87*sqrt(1.0+x*x/(rowZ*rowZ)),1.0,1.19);
    var h: f32 = hill(x,z);
    var roll: f32 = smoothstep(3.65,6.0,abs(x))*(1.0-smoothstep(8.0,12.4,rowZ));
    h *= 1.0-0.75*roll;
    r *= 1.0-0.25*roll;
    if (h>0.0 && z<4.61 && x<0.0) { h *= smoothstep(0.0,0.75,length(vec2f(x+1.09,z-4.15))); }
    if (h>r*0.03 || rowZ>16.0) {
        var y: f32 = h+(cellValue(rr_seed+4.1)-0.42)*rr_scale*(1.0-0.7*roll);
        if (p.y>y+r && p.y>h+0.74*rr_scale && abs(ray.z)>0.54) { return; }
        var dz: f32 = rr_scale*0.63*(cellValue(rr_seed+6.2)-0.5)*smoothstep(2.70,4.90,abs(x));
        pearl(vec3f(x,y,z+dz),r,cellValue(rr_seed+2.31),0.97);
        pearl(vec3f(x,y-r*1.68,z-dz*0.42),r*0.90,cellValue(rr_seed+5.84),0.62);
        // Grazing rays cross several cells. Anchor each sprinkle to its own cell.
        if (abs(y-p.y)<rr_scale*1.8 && rr_scale>0.23 && abs(ray.z)>0.01) {
            var u: f32 = floor(select(x,p.x-0.12*ray.x*rr_scale/ray.z,abs(ray.z)>0.54)*3.0/rr_scale);
            var cx: f32 = (u+0.5)*rr_scale/3.0;
            var cy: f32 = h+(cellValue(rr_seed+u)-0.39)*rr_scale*(1.0-0.68*roll);
            pearl(vec3f(cx,cy,z-rr_scale*0.12),rr_scale*0.13,cellValue(rr_seed+u+5.33),0.93);
        }
    } else if ((p.y<0.69*rr_scale || abs(ray.z)<0.54) && cellValue(rr_seed+1.73)>0.72) {
        var radius: f32 = r*mix(0.47,0.13,smoothstep(0.0,0.29,travel));
        var lift: f32 = radius*0.55*bounce*(1.0+sin(rr_phase*2.0+rr_seed));
        var pigment: f32 = cellValue(rr_seed+4.0);
        pearl(vec3f(x,radius*0.84+lift,z),radius,pigment,1.0);
        if (abs(ground.z-z)>radius*4.0) { return; }
        var feet: vec2f = (ground.xz-vec2f(x,z))/radius;
        var shadow: f32 = max(0.0,1.0-length(0.55*feet-vec2f(0.62,-0.24)));
        contact = min(contact,1.0-0.45*shadow);
        var shine: f32 = max(0.0,1.0-length(vec2f(0.92,0.47)*feet+vec2f(0.0,0.78)));
        glint += (candy(pigment)-vec3f(0.64))*shine*gloss;
    }
}

// The two reaches join behind the opening shot. Each follows its own
// spacing outward from the join, with independent bead placement.
fn banks(along: f32) {
    var eyeZ: f32 = 2.035+along*(eye.z-2.035);
    var stepZ: f32 = along*ray.z;
    // On the return reach, reject rays above the entire bank envelope.
    if (stepZ < -0.001 && eye.y + min(ray.y,0.0)*min(depth,max(0.0,eyeZ-1.1)/(-stepZ)) > 1.04 + 0.167*eyeZ) { return; }
    if (stepZ<=0.0 && eyeZ<1.8) { return; }
    if (stepZ>=0.0 && eyeZ>28.4) { return; }
    var zEnd: f32 = eyeZ+depth*stepZ;
    var startZ: f32 = max(2.07,min(eyeZ,zEnd)-0.95);
    if (stepZ>0.0) {
        var above: f32 = eye.y-1.04-0.167*eyeZ;
        var middle: f32 = eye.y-abs(eye.x)-0.35-0.11*eyeZ;
        var enter: f32 = max(above/max(0.00001,0.167*stepZ-ray.y),middle/max(0.00001,0.11*stepZ+abs(ray.x)-ray.y));
        startZ = max(startZ,eyeZ+max(enter,0.0)*stepZ);
        if (enter>depth+1.2 || startZ>27.4) { return; }
    }
    var q: f32 = 0.069/0.0052;
    var row: f32 = sqrt(q*q+max(startZ-2.07,0.0)/0.0026)-q;
    var first: i32 = i32(max(row-1.0,0.0));
    var invZ: f32 = 1.0/max(0.00001,abs(stepZ));
    if (stepZ<0.0) { invZ = -invZ; }
    for (var i: i32 =first;i<87;i++) {
        var k: f32 = f32(i);
        var rowZ: f32 = 2.07+k*(0.069+0.0026*k);
        if (rowZ>max(eyeZ,eyeZ+depth*stepZ)+0.95) { break; }
        var z: f32 = 2.035+along*(rowZ-2.035);
        var t: f32 = (rowZ-eyeZ)*invZ;
        var id: f32 = k+97.0*(1.0-along);
        var m: f32 = cellValue(id+0.9);
        var rr_scale: f32 = (0.081+rowZ*0.025)*(0.5+2.23*m*m);
        var rr_offset: f32 = cellValue(id+7.1);
        var p: vec2f = eye.xy+t*ray.xy;
        if (abs(stepZ)>0.54) {
            if (t<=0.0 || t>depth+1.2 || p.y>rowZ*0.167+1.04 || p.y < -0.55) { continue; }
            var cell: f32 = floor(p.x/rr_scale+rr_offset);
            bankCell(id,rowZ,z,cell,rr_scale,rr_offset,p);
        } else {
            // A grazing ray can cross multiple cells in the thickness of
            // a row. Intersect the whole slab so the sides stay round.
            var halfSpan: f32 = rr_scale*0.78*abs(invZ);
            var lo: f32 = max(0.0,t-halfSpan);
            var hi: f32 = min(depth,t+halfSpan);
            if (hi<lo || min(eye.y+ray.y*lo,eye.y+ray.y*hi)>rowZ*0.167+1.04) { continue; }
            var nearCell: f32 = floor((eye.x+lo*ray.x)/rr_scale+rr_offset);
            var farCell: f32 = floor((eye.x+hi*ray.x)/rr_scale+rr_offset);
            var steps: i32 = i32(min(64.0,abs(farCell-nearCell)+1.0));
            for (var j: i32 =0;j<steps;j++) {
                var cell: f32 = nearCell+f32(j)*sign(ray.x);
                bankCell(id,rowZ,z,cell,rr_scale,rr_offset,p);
            }
        }
    }
}


// A rolling, glazed base joins the candy piles below the loose beads.
fn glazeHeight(p: vec2f) -> f32 {
    var x: f32 = abs(p.x);
    var row: f32 = abs(p.y-2.035)+2.035;
    var rise: f32 = smoothstep(3.65,6.0,x)*(1.0-smoothstep(8.0,12.4,row));
    var h: f32 = hill(p.x,p.y)*(1.0-0.75*rise);
    var swirl: f32 = sin(6.1*p.x+2.63*p.y+sin(p.y*2.8))+0.45*sin(7.8*p.y-5.4*p.x);
    return (0.86*h+0.041*swirl-0.064)*smoothstep(0.95,1.75,x);
}

fn glaze() {
    var tip: vec3f = eye+depth*ray;
    if (max(abs(tip.x),abs(eye.x))<0.95) { return; }
    var high: f32 = 0.718+0.09*abs(eye.z);
    var rate: f32 = 0.09*abs(ray.z)-ray.y;
    if (eye.y>high && rate<=0.0) { return; }
    var t: f32 = max(0.0,(eye.y-high)/max(0.00001,rate));
    var stepSize: f32 = 0.85/max(0.001,1.33*abs(ray.x)+1.86*abs(ray.z)-ray.y);
    for (var i: i32 =0;i<44;i++) {
        if (t>=depth) { break; }
        var p: vec3f = eye+t*ray;
        var h: f32 = glazeHeight(p.xz);
        var gap: f32 = p.y-h;
        if (gap<0.0035 && h>0.002) {
            var e: vec2f = vec2f(0.007,0.0);
            var dx: f32 = glazeHeight(p.xz+e.xy)-glazeHeight(p.xz-e.xy);
            var dz: f32 = glazeHeight(p.xz+e.yx)-glazeHeight(p.xz-e.yx);
            rr_normal = normalize(vec3f(-dx,0.014,-dz));
            depth = t;
            dye = 6.0;
            occlusion = 0.84;
            break;
        }
        t += max(0.018,gap*stepSize);
    }
}

fn scene() {
    arch(vec3f(-4.56,3.56*archHeight,19.0),2.0,0.65);
    arch(vec3f(0.96,3.13*archHeight,21.0),1.86,0.09);
    arch(vec3f(-1.85,2.97*archHeight,16.0),0.69,0.02);
    arch(vec3f(-3.18,1.25*archHeight,10.0),1.35,0.79);
    arch(vec3f(2.05,1.52*archHeight,12.1),0.54,0.27);
    arch(vec3f(1.53,1.14*archHeight,6.17),0.375,0.54);
    arch(vec3f(-1.01,0.66*archHeight,7.21),0.375,0.82);
    arch(vec3f(-1.67,1.15*archHeight,5.42),0.62,0.12);
    arch(vec3f(3.64,1.98*archHeight,13.55),1.22,0.30);
    arch(vec3f(-1.14,1.42*archHeight,17.3),1.29,0.03);
    arch(vec3f(0.86,1.29*archHeight,17.5),0.96,0.23);
    pearl(vec3f(1.54,4.67+0.14*bounce*sin(rr_phase),16.2),0.17,0.56,1.0);
    arch(vec3f(-4.83,2.00*archHeight,8.91),1.13,0.61);
    arch(vec3f(-6.83,3.51*archHeight,10.92),1.54,0.23);
    arch(vec3f(-2.25,1.33*archHeight,4.17),0.67,0.32);
    arch(vec3f(3.15,1.92*archHeight,7.03),0.36,0.16);
    arch(vec3f(5.33,2.24*archHeight,8.71),0.92,0.74);
    arch(vec3f(8.95,3.38*archHeight,15.13),1.61,0.10);
    arch(vec3f(2.23,1.17*archHeight,3.93),0.56,0.62);
    pool(vec3f(1.04,0.13,3.81),vec3f(0.40,0.18,0.37),0.39);
    pearl(vec3f(0.96,0.51,4.32),0.32,4.12,1.0);
    friendAt(vec3f(-1.09,0.84,4.31),0.39,0.07,0.0);
    friendAt(vec3f(1.18,0.78,5.81),0.25,0.70,2.0);
    friendAt(vec3f(1.05,0.51,3.81),0.20,0.56,1.5);
    friendAt(vec3f(-1.56,1.35,7.84),0.30,0.24,2.2);
    friendAt(vec3f(-1.03,1.18,11.21),0.23,0.21,3.5);
    syrupFlow();
    banks(1.0);
    banks(-1.0);
    glaze();
}

fn sky(d: vec3f) -> vec3f {
    var color: vec3f = mix(vec3f(1.0,0.83,0.87),vec3f(0.185,0.525,0.78),smoothstep(-0.054,0.381,d.y+0.26*d.x));
    var glow: f32 = length(d-vec3f(-0.19,0.065,0.98));
    color += vec3f(0.27,0.16,0.07)*exp(-8.0*glow);
    var solar: vec3f = normalize(vec3f(0.358,0.025,1.0));
    var sun: f32 = length(d-solar);
    color += vec3f(0.42,0.16,0.11)*exp(-31.0*abs(sun-0.208));
    if (sun>0.207) { return color; }
    var transverse: vec3f = (d*dot(d,solar)-solar)/0.206;
    var n: vec3f = transverse-d*sqrt(max(0.0,1.0-dot(transverse,transverse)));
    var light: f32 = dot(n,normalize(vec3f(-0.77,0.54,-0.10)));
    var disc: vec3f = mix(vec3f(1.03,0.31,0.22),vec3f(1.40,0.89,0.34),smoothstep(-0.04,0.71,light));
    disc += vec3f(0.19,0.23,0.40)*pow(max(0.0,light),3.0);
    return mix(color,disc,1.0-smoothstep(0.205,0.207,sun));
}

fn syrup(p: vec3f) -> vec3f {
    var x: f32 = abs(p.x-course(p.z))/widthAt(p.z);
    var color: vec3f = mix(vec3f(0.47,0.41,0.91),vec3f(1.0,0.25,0.41),smoothstep(2.78,3.52,p.z+0.51*p.x));
    color = mix(color,vec3f(1.0,0.69,0.19),smoothstep(3.21,4.07,p.z+0.26*p.x));
    color = mix(color,vec3f(0.98,0.35,0.52),smoothstep(4.45,6.25,p.z));
    var flow: f32 = rr_phase+TAU*p.z/reach();
    var strength: f32 = smoothstep(0.0,0.29,travel);
    var curl: f32 = 0.67*sin(x*3.6+flow*2.0)+x*x*2.1;
    var ripple: f32 = sin(p.z*31.0+sin(p.x*18.0))*sin(p.z*14.2);
    ripple += strength*0.92*sin(flow*18.0+curl+sin(p.x*24.0));
    color = mix(color,vec3f(0.26,0.58,0.95)+vec3f(0.35,0.19,0.18)*(sin(p.x*15.0+ripple*0.43)+ripple)*0.49,smoothstep(5.01,7.92,p.z));
    // A broad ribbon of pigment, thin wakes and reflected light travel
    // downstream together, while the banks keep their authored shape.
    var ribbon: f32 = 0.5+0.5*sin(2.0*flow+curl);
    var paint: vec3f = mix(vec3f(0.95,0.21,0.52),vec3f(1.0,0.75,0.21),ribbon);
    color = mix(color,paint,strength*0.43*(1.0-smoothstep(4.8,7.5,p.z)));
    var shine: f32 = 0.5+0.5*cos(7.0*flow+curl*2.0+sin(x*6.8));
    color += strength*gloss*vec3f(0.25,0.20,0.15)*pow(shine,16.0);
    color = mix(color,vec3f(0.33,0.57,0.92),smoothstep(0.82,0.997,x));
    color += vec3f(0.5,0.37,0.35)*exp(-90.0*abs(x-0.991));
    color = mix(color,vec3f(0.80,0.24,0.43),smoothstep(1.05,1.09,x));
    var lightBand: f32 = 0.72+0.28*smoothstep(-0.12,0.32,p.x);
    color += vec3f(0.26,0.20,0.06)*gloss*lightBand*exp(-4.0*abs(p.z-4.04));
    return (color+glint)*contact*(1.0-0.48*smoothstep(0.99,1.42,x));
}

fn sweet(p: vec3f) -> vec3f {
    var n: vec3f = rr_normal;
    var refl: vec3f = reflect(ray,n);
    var key: vec3f = normalize(vec3f(-0.77,0.60,0.26));
    var diffuse: f32 = dot(n,key);
    var edge: f32 = pow(1.0-clamp(dot(n,-ray),0.0,1.0),3.0);
    var base: vec3f = candy(fract(dye));
    if (dye>=4.0 && dye<5.0) {
        base = mix(vec3f(1.0,0.20,0.36),vec3f(1.0,0.97,0.90),smoothstep(-0.09,-0.06,n.y+0.46*n.x));
    }
    if (dye>=6.0) {
        var swirls: f32 = sin(3.7*p.x+2.2*p.z+1.7*sin(p.x*3.1-p.z*1.32)+p.y*5.5);
        base = mix(vec3f(0.42,0.39,0.84),vec3f(1.0,0.43,0.56),0.5+0.5*swirls);
        base += vec3f(0.22,0.12,0.09)*exp(-19.0*abs(swirls-0.61));
    }
    if (dye>=5.0 && dye<6.0) { base = vec3f(1.0,0.78,0.73); }
    if (dye>1.5 && dye<3.0) {
        var q: vec2f = vec2f(abs(n.x+0.26*n.z*sign(-p.x)),n.y+0.23*n.z);
        var ear: f32 = length(q-vec2f(0.57,-0.24));
        base = mix(base,vec3f(1.0,0.30,0.58),1.0-smoothstep(0.09,0.21,ear));
        var face: f32 = length(q-vec2f(0.36,0.07));
        var hood: f32 = smoothstep(0.49,0.69,q.y+0.04*sin(14.0*q.x));
        if (dye>2.31) {
            base = mix(base,vec3f(0.86,0.13,0.32),hood);
            base += vec3f(0.25,0.21,0.10)*smoothstep(0.61,0.72,q.y)*smoothstep(0.49,0.84,cos(23.0*q.x));
        }
        var mouth: f32 = length(vec2f(q.x-0.076,q.y+0.14));
        var ink: f32 = min(face-0.123,max(0.15+q.y,abs(mouth-0.079)-0.018));
        if (ink<0.0 && n.z<0.0) {
            base = vec3f(0.14,0.02,0.16);
            if (q.y>0.15-0.31*q.x && face<0.123) { base += vec3f(0.064,0.031,0.10); }
            if (length(q-vec2f(0.329,0.107))<0.046 || length(q-vec2f(0.397,0.066))<0.016) { base = vec3f(1.0); }
        }
    }
    var lit: vec3f = base*(vec3f(0.64,0.44,0.62)+vec3f(0.61,0.73,0.58)*smoothstep(-0.43,0.85,diffuse));
    lit += vec3f(0.39,0.23,0.12)*smoothstep(0.2,1.0,diffuse);
    lit += vec3f(0.17,0.014,0.08)*max(0.0,-n.y);
    var archFactor: f32 = 1.0;
    if (dye>=3.0 && dye<4.0) {
        archFactor = 0.42+0.52*valley;
        lit *= 0.93+0.17*valley;
        lit += vec3f(0.25,0.21,0.19)*max(0.0,-n.x)*valley;
    }
    var sideLight: f32 = smoothstep(-0.25,0.36,ray.x);
    lit *= mix(vec3f(0.88,0.81,0.87),vec3f(1.05,1.00,0.95),sideLight);
    lit += vec3f(0.32,0.19,0.06)*pow(max(0.0,dot(n,key)),4.0);
    lit += gloss*edge*archFactor*(vec3f(0.90,0.48,0.50)*max(0.0,diffuse)+vec3f(0.11,0.31,0.43));
    lit += gloss*archFactor*vec3f(1.0,0.94,0.85)*pow(max(0.0,dot(refl,normalize(vec3f(-0.49,0.78,-0.43)))),37.0);
    lit += gloss*archFactor*vec3f(0.57,0.73,0.96)*pow(max(0.0,dot(refl,normalize(vec3f(0.92,0.35,0.11)))),61.0);
    lit += gloss*archFactor*vec3f(0.18,0.15,0.17)*smoothstep(0.69,0.85,refl.y);
    if (dye>=5.0 && dye<6.0) { lit += vec3f(0.44,0.29,0.18); }
    var sweep: f32 = 0.5+0.5*sin(2.0*(rr_phase+TAU*p.z/reach())+0.9*p.x);
    var reflected: f32 = gloss*smoothstep(0.0,0.29,travel)*sweep*sweep;
    lit += reflected*vec3f(0.18,0.105,0.075)*(0.48+max(0.0,n.y));
    var distanceToFeet: f32 = length((p.xz-vec2f(-1.09,4.31))*vec2f(1.0,0.86));
    var under: f32 = 1.0-smoothstep(0.33,0.51,p.y);
    lit *= 1.0-0.55*under*(1.0-smoothstep(0.18,0.55,distanceToFeet));
    var gems: vec2f = n.xy*8.5+vec2f(7.1*n.z,3.81*fract(dye));
    var beadXY: vec2f = fract(gems)-vec2f(0.5);
    var fleck: f32 = length(beadXY*vec2f(1.0,1.24));
    var motif: f32 = fract(dot(floor(gems),vec2f(0.372,0.712)));
    if (dye<1.5) {
        var pearls: f32 = (1.0-smoothstep(0.084,0.15,fleck))*smoothstep(0.77,0.91,motif);
        lit = mix(lit,vec3f(1.0,0.74,0.51),0.83*pearls);
        var filling: f32 = 1.0-smoothstep(0.035,0.063,abs(n.y-0.33*n.x+0.07*sin(n.x*19.0)));
        lit = mix(lit,base*0.45+vec3f(0.61,0.43,0.48),filling*smoothstep(0.46,0.79,fract(dye)));
    }
    if (dye>=3.0 && dye<4.0) {
        var arc: f32 = sin(n.z*21.7+2.0*n.x+0.9*n.y);
        lit += vec3f(0.12,0.11,0.16)*valley*smoothstep(0.87,0.98,arc);
        lit *= 0.76+0.21*valley;
    }
    if (dye>1.5 && dye<3.0 && n.z<0.0) {
        var muzzle: vec2f = vec2f(abs(n.x+0.26*n.z*sign(-p.x)),n.y+0.23*n.z);
        var cheek: f32 = length((muzzle-vec2f(0.48,-0.16))*vec2f(1.0,1.63));
        lit = mix(lit,vec3f(0.97,0.14,0.36),0.48*(1.0-smoothstep(0.04,0.20,cheek)));
        var pupil: f32 = length(muzzle-vec2f(0.39,0.024));
        lit += vec3f(0.42,0.63,0.81)*(1.0-smoothstep(0.012,0.028,pupil));
    }
    lit += gloss*vec3f(0.64,0.71,0.91)*smoothstep(0.95,0.991,dot(refl,normalize(vec3f(-0.64,0.29,-0.64))));
    return lit*occlusion*(0.65+0.35*smoothstep(0.0,0.075,p.y));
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
fn main(@builtin(position) fragPos: vec4f) -> @location(0) vec4f {
    rr_phase = TAU*fract(time);
    var uv: vec2f = (fragPos.xy-0.5*resolution)/resolution.y;
    var rr_offset: vec3f = -viewMatrix[3].xyz;
    var rig: vec3f = vec3f(dot(viewMatrix[0].xyz,rr_offset),dot(viewMatrix[1].xyz,rr_offset),dot(viewMatrix[2].xyz,rr_offset));
    var ahead: vec3f = normalize(vec3f(0.0,-0.18,1.0));
    var up: vec3f = vec3f(0.0,ahead.z,-ahead.y);
    var shift: vec3f = vec3f(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3f(0.0,2.4,0.0)+shift*1.38;
    var lens: vec2f = uv*viewTanHalfFov*2.0;
    var rr_local: vec3f = vec3f(lens,-1.0);
    var rr_dir: vec3f = vec3f(dot(viewMatrix[0].xyz,rr_local),dot(viewMatrix[1].xyz,rr_local),dot(viewMatrix[2].xyz,rr_local));
    // Round the forward term separately so the camera rotation contracts consistently.
    let bound = vec3f(resolution.x*1e20);
    let forward = clamp(rr_dir.z*ahead,-bound,bound);
    ray = normalize(vec3f(rr_dir.x,0.0,0.0)+rr_dir.y*up-forward);
    depth = 120.0;
    if (ray.y < -0.00001 && eye.y>0.0) { depth = min(depth,-eye.y/ray.y); }
    ground = eye+ray*depth;
    contact = 1.0;
    glint = vec3f(0.0);
    dye = -1.0;
    scene();
    var p: vec3f = eye+ray*depth;
    var color: vec3f = sky(ray);
    if (depth<119.0) {
        if (dye<0.0) { color = syrup(p); }
        else { color = sweet(p); }
        color = mix(color,vec3f(1.0,0.77,0.72),smoothstep(3.0,35.0,depth)*0.64);
    }
    if (dye>=3.0 && dye<4.0 && p.y>2.35) {
        color = mix(sky(ray),color,crownCoverage);
    }
    var kicker: f32 = length(ray-normalize(vec3f(-0.24,0.15,1.0)));
    color += vec3f(0.33,0.21,0.08)*exp(-9.4*kicker);
    var cap: vec3f = vec3f(0.89,0.84,0.85);
    var light: vec3f = max(color-cap,vec3f(0.0));
    var room: vec3f = vec3f(1.0)-cap;
    color = min(color,cap)+light*room/(light+room);
    return nmCompositeAlpha(vec4f(color,1.0),fragPos.xy);
}
