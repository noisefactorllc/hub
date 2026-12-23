// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    twist: f32,
    lightning: f32,
    sunbreak: f32,
    wind: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var hillsTex: texture_2d<f32>;
@group(0) @binding(2) var stormTex: texture_2d<f32>;
@group(0) @binding(3) var seedsTex: texture_2d<f32>;
@group(0) @binding(4) var cropTex: texture_2d<f32>;
@group(0) @binding(5) var peakTex: texture_2d<f32>;

@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn openArc() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
}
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

fn camera() -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    return vec3f(0.41*(uniforms.travel-0.5)+0.073*sin(2.0*t),1.61+0.4*(uniforms.altitude-0.5)+0.04*sin(3.0*t),0.86*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    var plane: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.42);
    if (moved) { plane *= rigFov(); }
    plane = turn(plane,0.019*sin(t)+0.007*cos(3.0*t));
    var yz: vec2f = turn(vec2f(plane.y,0.986),-0.084+0.039*(uniforms.altitude-0.5)+0.014*sin(2.0*t));
    var xz: vec2f = turn(vec2f(plane.x,yz.y),0.081*(uniforms.travel-0.5)-0.028*cos(t)+0.254*(1.0-smoothstep(0.637,1.32,uniforms.resolution.x/uniforms.resolution.y)));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));

}
fn pulse(phase: f32) -> f32 {
    var p: f32 = abs(fract(phase+0.5)-0.5);
    return exp(-187.0*p)+0.57*exp(-371.0*abs(p-0.021));
}
fn strike() -> f32 {
    return uniforms.lightning*(pulse(fract(uniforms.time)-0.002)+0.81*pulse(fract(uniforms.time)-0.639));
}

// Reflect the tile grid, including its shared vertices. The cell walk and
// the pressure of the wheel tracks use the same coordinates as the normals.
fn mirrorCell(grid: vec2f) -> vec2f {
    var lo: vec2f = vec2f(48.0,8.0);
    var span: vec2f = vec2f(416.0,272.0);
    var u: vec2f = grid-lo;
    u -= floor(u/(2.0*span))*(2.0*span);
    return lo+span-abs(u-span);
}
fn survey(p: vec2f) -> vec2f {
    var cell: vec2f = p/vec2f(0.25,0.19)+vec2f(255.5,10.5);
    if (cell.x>=48.0 && cell.y>=8.0 && cell.x<464.0 && cell.y<280.0) { return p; }
    return (mirrorCell(cell)-vec2f(255.5,10.5))*vec2f(0.25,0.19);
}
// Project the entire bent stalk onto the rig, with the same axes as viewRay.
fn filmVector(v: vec3f) -> vec3f {
    var q: vec3f = vec3f(v.x,v.y,-v.z);
    var film: vec3f = viewMatrix[0].xyz*q.x+viewMatrix[1].xyz*q.y+viewMatrix[2].xyz*q.z;
    return vec3f(film.xy,-film.z);
}
fn fieldData(p: vec2f) -> vec3f {
    var coord: vec2f = p/vec2f(0.25,0.19)+vec2f(255.5,10.5);
    var slopeSign: vec2f = vec2f(1.0);
    if (viewShift>0.0 && (coord.x<48.0 || coord.y<8.0 || coord.x>=464.0 || coord.y>=280.0)) {
        var period: vec2f = floor((coord-vec2f(48.0,8.0))/vec2f(416.0,272.0));
        slopeSign -= 4.0*fract(period*0.5);
        coord = mirrorCell(coord);
    }
    var k: vec2i = clamp(vec2i(floor(coord)),vec2i(0),vec2i(510,382));
    var w: vec2f = fract(coord);
    var a: vec3f = textureLoad(hillsTex,k,0).xyz;
    var b: vec3f = textureLoad(hillsTex,k+vec2i(1,0),0).xyz;
    var c: vec3f = textureLoad(hillsTex,k+vec2i(0,1),0).xyz;
    var d: vec3f = textureLoad(hillsTex,k+vec2i(1),0).xyz;
    return mix(mix(a,b,w.x),mix(c,d,w.x),w.y)*vec3f(1.0,slopeSign);
}

// The wheel pair, crop buffers and the eroded clay all follow this meander.
fn lane(point: vec2f) -> f32 {
    var p: vec2f = point;
    if (viewShift>0.0) { p = survey(point); }
    var z: f32 = p.y;
    return p.x+0.397*z+0.011+0.187*z*smoothstep(3.91,9.37,z)-0.21*z*smoothstep(9.1,14.57,z)+0.057*sin(z*1.357);
}
fn rut(p: vec2f) -> f32 {
    return abs(abs(lane(p))-0.441);
}

fn keyLight(p: vec2f, t: f32) -> f32 {
    var ray: f32 = 0.33*p.x-0.78*p.y+0.88*sin(0.531*p.y+0.227*p.x)+0.51*sin(t*2.0);
    var v: f32 = 0.39+0.29*sin(ray+t)+0.41*noise2(p*0.33+vec2f(sin(t),cos(t)));
    var level: f32 = smoothstep(0.49,0.87,v);
    var ridge: f32 = exp(-sq(0.091*(p.x-13.1))-sq(0.37*(p.y-19.2)));
    return (0.331+0.731*max(level,ridge))*(0.273+0.974*uniforms.sunbreak);
}
// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
fn fieldHit(startEye: vec3f, ray: vec3f) -> f32 {
    var eye: vec3f = startEye;
    var reach: f32 = 1.0+0.10*max(0.0,eye.y-3.0);
    if (ray.y>0.0 && (!moved || eye.y>0.49)) { return 131.0*reach; }
    // Keep the cell walk near zero, even for a long descent from above the hills.
    var lead: f32 = 0.0;
    if (moved && eye.y>3.0) {
        if (ray.y>=0.0) { return 131.0*reach; }
        lead = (eye.y-0.49)/(-ray.y);
        if (lead>=128.0*reach) { return 131.0*reach; }
        eye += ray*lead;
        eye.y = 0.49;
    }
    var origin: vec2f = eye.xz/vec2f(0.25,0.19)+vec2f(255.5,10.5);
    var velocity: vec2f = ray.xz/vec2f(0.25,0.19);
    var dir: vec2f = step(vec2f(0.0),velocity);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(0.0000001));
    var span: f32 = 128.0*reach-lead;
    if (ray.y>0.0) { span = min(span,(0.49-eye.y)/ray.y); }
    // The static loess rises less than the clearance here, including across the crest.
    var a: f32 = max(0.0,(eye.y-0.49)/max(0.000001,-ray.y));
    var checkTo: f32 = 0.0;
    for (var k: i32 = 0; k<644; k++) {
        if (a>=span) { break; }
        var h: f32 = eye.y+ray.y*a;
        var g: vec2f = origin+velocity*(a+0.000015);
        if (viewShift==0.0 && (min(g.x,g.y)<0.0 || g.x>=511.0 || g.y>=383.0)) { break; }
        if (a>=checkTo-0.000001) {
            var tile: vec2f = floor(g*0.125);
            var boundary: vec2f = ((tile+dir)*8.0-origin)*inv;
            checkTo = min(span,min(boundary.x,boundary.y));
            var sampleTile: vec2f = tile;
            if (viewShift>0.0) { sampleTile = floor(mirrorCell(tile*8.0+vec2f(4.0))*0.125); }
            var ceiling: f32 = textureLoad(peakTex,vec2i(sampleTile),0).x;
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var next: vec2f = (cell+dir-origin)*inv;
        var b: f32 = min(span,min(next.x,next.y));
        var corner: vec2f = cell;
        var reverseCell: vec2f = vec2f(0.0);
        if (viewShift>0.0) {
            corner = floor(mirrorCell(cell+vec2f(0.5)));
            reverseCell = 2.0*fract(0.5*floor((cell-vec2f(48.0,8.0))/vec2f(416.0,272.0)));
        }
        var i: vec2i = vec2i(corner);
        var h00: f32 = textureLoad(hillsTex,i,0).x;
        var h10: f32 = textureLoad(hillsTex,i+vec2i(1,0),0).x;
        var h01: f32 = textureLoad(hillsTex,i+vec2i(0,1),0).x;
        var h11: f32 = textureLoad(hillsTex,i+vec2i(1,1),0).x;
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            var uv: vec2f = origin+velocity*a-cell;
            if (reverseCell.x>0.0) {
                var swapX: f32 = h00;
                h00 = h10; h10 = swapX;
                swapX = h01; h01 = h11; h11 = swapX;
            }
            if (reverseCell.y>0.0) {
                var swapZ: f32 = h00;
                h00 = h01; h01 = swapZ;
                swapZ = h10; h10 = h11; h11 = swapZ;
            }
            var sl: vec2f = vec2f(h10-h00,h01-h00);
            var curve: f32 = h00-h10-h01+h11;
            var c: f32 = h-h00-dot(uv,sl)-curve*uv.x*uv.y;
            if (c<=0.0) { return lead+a; }
            var m: f32 = ray.y-dot(velocity,sl)-curve*dot(uv,velocity.yx);
            var q: f32 = -curve*velocity.x*velocity.y;
            var disc: f32 = m*m-4.0*q*c;
            if (disc>=0.0) {
                var denom: f32 = sqrt(disc)-m;
                if (denom>0.0000001) {
                    var root: f32 = a+2.0*c/denom;
                    if (root<=b) { return lead+root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    return 131.0*reach;
}
fn fieldLight(p: vec3f, t: f32, depth: f32) -> vec3f {
    var g: vec2f = p.xz;
    var land: vec3f = fieldData(g);
    var sway: f32 = sin(1.27*g.y-2.71*g.x+4.0*t)+0.43*sin(4.16*g.y+1.41*g.x+2.0*t);
    var q: vec2f = vec2f(g.x+0.27*g.y+0.23*sin(g.y+0.16*g.x),g.y);
    var stripe: f32 = sq(sin(17.0*q.x+6.0*land.x+4.0*sin(1.03*q.x-0.37*g.y)));
    var fur: f32 = noise2(q*vec2f(57.0,16.0)+vec2f(sway*0.74,0.0));
    var heads: f32 = noise2(q*97.0+vec2f(3.47*sway));
    var shoal: f32 = noise2(g*0.773+vec2f(cos(3.0*t),sin(t)));
    var tissue: f32 = fbm(vec2f(q.x*6.61,q.y*1.13)+vec2f(sway*0.041));
    var sun: f32 = keyLight(g,t);
    // The bilinear terrain already contains the compressed wheel tracks.
    var slope: vec2f = land.yz;

    var n: vec3f = normalize(vec3f(-slope.x,1.0,-slope.y));
    var side: f32 = sat(dot(n,normalize(vec3f(0.861,0.264,0.439)))+0.19*shoal);
    var hillSun: f32 = exp(-sq(0.229*(p.x-12.1))-sq(0.536*(p.z-18.89)));
    side += hillSun*0.46;
    var v: f32 = 0.21+0.66*sun+0.34*tissue;
    var windward: f32 = sat(0.42+0.34*sway+0.51*shoal);
    var green: vec3f = mix(vec3f(0.042,0.096,0.024),vec3f(0.113,0.214,0.021),0.53*smoothstep(0.26,0.71,windward));
    var tint: f32 = sq(sun)*sq(0.18+1.29*side);
    var col: vec3f = green*0.51*(0.51+side);
    col += (green*2.56+vec3f(0.361,0.242,0.027)*v)*tint;
    var proximity: f32 = 1.0-smoothstep(7.0,34.0,depth);
    var contour: f32 = g.x+0.39*g.y+0.67*land.x+0.39*sin(0.27*g.y-0.33*g.x);
    var parcel: f32 = noise2(vec2f(0.24*contour,g.y*0.12));
    var drill: f32 = sq(sin(8.614*contour+11.16*parcel));
    var ridgeLight: f32 = smoothstep(0.24,0.89,parcel+0.21*sway);
    var rows: f32 = (0.861+0.183*drill+0.114*ridgeLight)*(0.79+0.33*parcel);
    col *= mix(1.0,rows,smoothstep(9.0,20.0,depth));
    col += vec3f(0.079,0.052,0.007)*sq(sun)*sq(ridgeLight)*drill;
    col *= (0.43+0.89*tissue+0.24*windward)*(0.86+proximity*(0.38*(stripe-0.5)+0.57*(fur-0.5)+0.29*(heads-0.41)));
    if (p.z < 17.9) {
        var dirt: f32 = fbm(g*12.31);
        var track: f32 = (1.0-smoothstep(0.102,0.207,rut(g)+0.051*(dirt-0.53)))*(1.0-smoothstep(12.1,17.9,p.z));
        var clay: vec3f = vec3f(0.099,0.051,0.018)*(0.24+0.64*sun)*(0.21+sq(dirt)+0.49*sq(fur)+0.27*side);
        var scuff: f32 = noise2(vec2f((g.x+g.y*0.33)*104.0,g.y*21.6));
        clay *= 0.63+0.71*scuff+0.21*sq(sin(38.0*g.y+scuff));
        clay += vec3f(0.162,0.124,0.037)*sq(scuff)*smoothstep(0.43,0.66,dirt);
        col = mix(col,clay,track);
    }
    var shadow: vec2f = vec2f(p.x-11.23,p.z-19.41);
    var contact: f32 = 1.0-0.69*exp(-sq(shadow.x*0.803)-sq(shadow.y*0.97));
    // Low western light draws the roof, silo and the row of poplars over the ridge.
    if (g.y > 13.2 && g.y < 21.6 && g.x > 2.0 && g.x < 18.0) {
        var tower: vec2f = g-vec2f(12.58,19.13);
        var wall: f32 = abs(shadow.y-0.44*shadow.x);
        var barn: f32 = (1.0-smoothstep(0.74,1.06,wall))*smoothstep(-4.9,-2.9,shadow.x)*(1.0-smoothstep(0.12,0.83,shadow.x));
        var bin: f32 = 1.0-smoothstep(0.23,0.39,abs(tower.y-0.44*tower.x));
        bin *= smoothstep(-5.61,-3.1,tower.x)*(1.0-smoothstep(-0.07,0.26,tower.x));
        contact *= 1.0-0.724*max(bin,barn);
        var line: f32 = 0.0;
        for (var k: i32 = 0; k < 5; k++) {
            var j: f32 = f32(k);
            var seed: f32 = hashCell(vec2i(vec2f(j,2.0)));
            var q: vec2f = g-vec2f(13.36+0.666*j,19.23-0.14*j+0.26*seed);
            var y: f32 = abs(q.y-0.44*q.x+0.051*sin(21.0*q.x+t*3.0));
            var width: f32 = 0.057+0.154*smoothstep(0.0,1.16,-q.x);
            var height: f32 = 3.16+1.4*seed;
            var dark: f32 = (1.0-smoothstep(width*0.66,width+0.14,y))*smoothstep(-height,-0.61*height,q.x)*(1.0-smoothstep(-0.11,0.14,q.x));
            line = max(line,dark);
        }
        contact *= 1.0-0.641*line;
    }
    var edge: f32 = exp(-sq(3.87*(slope.x-0.069))-sq(1.19*(slope.y+0.21)));
    var ribbon: f32 = exp(-sq(2.1*(g.y-19.01+0.22*(g.x-12.0)))-sq((g.x-12.0)*0.089));
    col += vec3f(0.36,0.29,0.033)*(1.51*ribbon+0.25*sq(edge)*sq(sun))*uniforms.sunbreak;
    col *= contact;
    col += vec3f(0.052,0.081,0.111)*strike()*(0.48+side);
    return mix(col,vec3f(0.133,0.171,0.183)*(0.51+0.21*sun),0.82*smoothstep(17.0,77.0,depth));
}

// Jagged leaders with secondary forks sharing their parent's exact attachment point.
fn leader(u: f32, seed: f32) -> f32 {
    var pos: vec2f = vec2f(u,seed);
    return 0.027*(noise2(pos*7.1)-0.5)+0.011*(noise2(pos*23.1)-0.5)+0.0041*(noise2(pos*61.0)-0.5)+0.0017*(noise2(pos*129.1)-0.5);
}
fn branchPath(u: f32, key: f32) -> f32 {
    return 0.544-0.069*u+leader(u,key);
}
fn discharge(s: vec2f, bg: vec3f) -> vec3f {
    var pulseLight: f32 = strike();
    if (pulseLight < 0.0002 || s.y < -0.01 || s.y > 0.261 || s.x < 0.193 || s.x > 0.89) { return bg; }
    var v: f32 = (0.227-s.y)/0.239;
    var key: f32 = 2.0+step(0.39,fract(uniforms.time))*step(fract(uniforms.time),0.861);
    var d: f32 = abs(s.x-branchPath(v,key));
    var core: f32 = 1.0-smoothstep(0.00032,0.00236,d);
    var heat: f32 = 2.19*core+0.41*exp(-173.0*d);
    for (var i: i32 = 0; i < 8; i++) {
        var j: f32 = f32(i);
        var start: f32 = 0.061+0.094*j;
        if (v < start) { continue; }
        var base: f32 = branchPath(start,key);
        var z: f32 = v-start;
        var side: f32 = 1.0-4.0*fract(0.5*j);
        var path: f32 = base+side*z*(0.17+0.26*hashCell(vec2i(vec2f(key,j))));
        path += 0.83*(leader(z,j)-leader(0.0,j));
        var width: f32 = abs(s.x-path);
        heat += 0.77*(1.0-smoothstep(0.0,0.00219,width))*(1.0-smoothstep(0.03,0.57,z));
    }
    var fade: f32 = smoothstep(-0.085,0.16,v)*(1.0-smoothstep(0.78,1.0,v));
    return bg+vec3f(0.641,0.733,1.02)*heat*fade*sqrt(pulseLight);
}

fn ridge(limits: vec2f, a: f32, b: f32, edge: f32) -> vec2f {
    var h: f32 = edge-a;
    if (abs(b) < 0.00001) {
        if (h < 0.0) { return vec2f(199.0,-1.0); }
        return limits;
    }
    if (b < 0.0) { return vec2f(max(limits.x,h/b),limits.y); }
    return vec2f(limits.x,min(limits.y,h/b));
}
fn ellipse(o: vec3f, d: vec3f, radii: vec3f) -> vec2f {
    var q: vec3f = o/radii;
    var ray: vec3f = d/radii;
    var b: f32 = dot(ray,ray);
    var t: f32 = -dot(q,ray)/b;
    var nearPos: vec3f = q+t*ray;
    var det: f32 = (1.0-dot(nearPos,nearPos))/b;
    if (det < 0.0) { return vec2f(199.0,-1.0); }
    var h: f32 = sqrt(det);
    return vec2f(t-h,t+h);
}

fn homestead(eye: vec3f, rd: vec3f, t: f32, bg: vec4f) -> vec4f {
    if (viewShift==0.0) {
        if (rd.x < 0.307*rd.z || rd.y < -0.192 || rd.y > 0.088 || bg.a < 17.0) { return bg; }
    } else {
        var farm: vec3f = vec3f(12.9,1.21,19.3)-eye;
        var miss: vec3f = farm-rd*clamp(dot(farm,rd),0.0,bg.a);
        if (dot(miss,miss)>25.0) { return bg; }
    }
    var hit: vec4f = bg;
    var site: vec2f = vec2f(11.34,19.4);
    var base: f32 = fieldData(site).x-0.32;
    var center: vec3f = vec3f(site.x,base,site.y);
    var local: vec3f = eye-center;
    var ep: vec2f = turn(local.xz,1.193);
    var rp: vec2f = turn(rd.xz,1.193);
    var o: vec3f = vec3f(ep.x,local.y,ep.y);
    var ray: vec3f = vec3f(rp.x,rd.y,rp.y);
    // Extrude the gambrel profile between the gable walls, including both roof pitches.
    if (moved && abs(o.x)<0.634 && abs(o.z)<0.841 && abs(o.x)*1.47+o.y<1.72 && abs(o.x)*0.42+o.y<1.368) {
        return vec4f(0.014,0.009,0.004,0.0);
    }
    var block: vec2f = vec2f(0.0,199.0);
    for (var i: i32 = 0; i < 2; i++) {
        var side: f32 = 2.0*f32(i)-1.0;
        block = ridge(block,o.x*side,ray.x*side,0.634);
        block = ridge(block,o.z*side,ray.z*side,0.841);
        block = ridge(block,o.x*side*1.47+o.y,ray.x*side*1.47+ray.y,1.72);
        block = ridge(block,o.x*side*0.42+o.y,ray.x*side*0.42+ray.y,1.368);
    }
    if (block.x < block.y && block.x < hit.a) {
        var p: vec3f = o+ray*block.x;
        var rib: f32 = abs(p.x);
        var u: f32 = p.z;
        var gable: bool = abs(p.z) > 0.8407;
        if (gable) { u = p.x; }
        var grain: f32 = noise2(vec2f(43.0*u,14.0*p.y));
        var plank: f32 = abs(fract(13.0*u)-0.52);
        var color: vec3f = vec3f(0.454,0.079,0.032)*(0.27+0.59*grain)*(0.52+0.47*smoothstep(0.02,0.17,plank));
        if (gable && ((p.y < 0.75 && rib < 0.31) || (p.y > 0.91 && p.y < 1.16 && rib < 0.116))) {
            color *= 0.094;
            if (abs(p.y-0.71) < 0.03 || abs(rib-0.27) < 0.017 || abs(rib-abs(p.y-0.42)) < 0.014) {
                color += vec3f(0.181,0.089,0.029);
            }
        }
        var line: f32 = min(1.72-1.47*rib,1.368-0.42*rib);
        if (p.y > line-0.052) {
            var seam: f32 = sq(sin(18.0*p.z));
            color = mix(vec3f(0.134,0.061,0.033),vec3f(0.59,0.27,0.11),(0.351+0.53*grain))*(0.67+0.36*seam);
            if (rib < 0.046 || gable) { color += vec3f(0.29,0.21,0.11); }
        } else if (p.y > 0.729 && p.y < 0.792) { color *= 0.16; }
        if (gable) { color *= 0.27; }
        if (p.y>line-0.061 && (rib<0.089 || abs(p.z)>0.789)) { color += vec3f(0.412,0.319,0.171)*uniforms.sunbreak; }
        hit = vec4f(color,block.x);
    }
    var silo: vec3f = center+vec3f(1.29,0.0,-0.34);
    var q: vec3f = eye-silo;
    var drum: vec2f = ellipse(q,rd,vec3f(0.272,671.0,0.272));
    drum = ridge(drum,q.y,rd.y,1.481);
    var dome: vec3f = q-vec3f(0.0,1.481,0.0);
    if (moved) {
        var inside: vec3f = vec3f(dome.x,max(0.0,dome.y),dome.z)/vec3f(0.272,0.249,0.272);
        if (dot(inside,inside)<1.0) { return vec4f(0.012,0.014,0.013,0.0); }
    }
    var cap: f32 = ellipse(dome,rd,vec3f(0.272,0.249,0.272)).x;
    var dist: f32 = cap;
    if (drum.x < drum.y) { dist = min(dist,drum.x); }
    if (dist < hit.a) {
        var p: vec3f = q+dist*rd;
        var n: vec3f = normalize(vec3f(p.x,max(0.0,p.y-1.481),p.z));
        var seam: f32 = smoothstep(0.72,0.93,sin(57.0*p.y));
        var side: f32 = sat(n.x*0.81+0.74*n.y+0.58);
        var alloy: vec3f = vec3f(0.241,0.241,0.229)*(0.274+side)*(1.0-0.26*seam);
        alloy += vec3f(1.51,1.177,0.591)*pow(side,7.0);
        if (p.y > 1.48) { alloy *= 0.31+0.49*sq(sin(41.0*n.x)); }
        hit = vec4f(alloy,dist);
    }

    // The main bole leans slowly. The higher secondary sprays yield first to each gust.
    for (var i: i32 = 0; i < 5; i++) {
        var j: f32 = f32(i);
        var id: f32 = hashCell(vec2i(vec2f(j,2.0)));
        var siteTree: vec2f = vec2f(13.36+0.666*j,19.23-0.14*j+0.26*id);
        var level: f32 = fieldData(siteTree).x-0.087;
        var ro: vec3f = eye-vec3f(siteTree.x,level,siteTree.y);
        var size: f32 = 0.929+0.319*id+0.018*j;
        var lean: f32 = 0.111+0.306*uniforms.wind+0.027*j+0.067*uniforms.wind*sin(t*3.0+j);
        if (viewShift>0.0) {
            var pivotTree: vec3f = ro-vec3f(0.56*lean,1.26,0.0)*size;
            var offset: vec3f = pivotTree+rd*clamp(-dot(rd,pivotTree),0.0,hit.a);
            if (dot(offset,offset)>3.0*size*size) { continue; }
        } else {
            var distTree: f32 = -ro.z/rd.z;
            var nearTree: vec3f = ro+rd*distTree;
            if (nearTree.y< -0.207 || nearTree.y>2.83*size || abs(nearTree.x-0.5*lean*nearTree.y)>1.21) { continue; }
        }
        var oTrunk: vec3f = vec3f(ro.x-0.33*lean*ro.y,ro.y,ro.z);
        var dTrunk: vec3f = vec3f(rd.x-0.33*lean*rd.y,rd.y,rd.z);
        var trunk: vec2f = ellipse(oTrunk,dTrunk,vec3f(0.039,1.32*size,0.045));
        if (trunk.x < hit.a) {
            var bark: vec3f = oTrunk+trunk.x*dTrunk;
            hit = vec4f(vec3f(0.061,0.041,0.021)*(1.0+19.0*bark.x),trunk.x);
        }
        for (var m: i32 = 0; m<16; m++) {
            var k: f32 = f32(m);
            var h: f32 = k/15.0;
            var a: f32 = k*2.43+7.3*id;
            var spread: f32 = (1.0-0.811*h*h)*(0.101+0.091*hashCell(vec2i(vec2f(k,j+1.0))));
            var bend: f32 = lean*(0.39+1.11*h);
            var pivot: vec3f = vec3f(lean*(0.18+1.001*h*h)*size+spread*cos(a),(0.711+1.517*h)*size,spread*sin(a));
            var localSpray: vec3f = ro-pivot;
            var oLeaf: vec3f = vec3f(localSpray.x-bend*localSpray.y,localSpray.y,localSpray.z);
            var dLeaf: vec3f = vec3f(rd.x-bend*rd.y,rd.y,rd.z);
            var radius: f32 = (0.154+0.061*id)*(1.0-0.639*h*h);
            var radii: vec3f = vec3f(radius,0.321*size,radius);
            var span: vec2f = ellipse(oLeaf,dLeaf,radii);
            if (span.x>=hit.a) { continue; }
            var leaf: vec3f = (oLeaf+dLeaf*span.x)/radii;
            var cell: vec2f = leaf.xy+vec2f(0.42*leaf.z,k*5.17+j);
            var grain: f32 = noise2(cell*vec2f(5.7,11.0));
            var cluster: f32 = noise2(cell*vec2f(1.591,3.18));
            if (grain+cluster*0.81<0.466+0.166*leaf.y) { continue; }
            var edge: f32 = sat(leaf.x*0.612+leaf.y*0.553+0.35+0.47*(cluster-0.44));
            var tree: vec3f = vec3f(0.023,0.041,0.005)*(0.39+0.99*grain+0.57*cluster);
            tree += vec3f(0.841,0.674,0.117)*sq(edge)*sq(grain+0.09)*(0.51+uniforms.sunbreak)*(0.51+0.58*h);
            hit = vec4f(tree,span.x);
        }
    }
    if (hit.a < bg.a) {
        hit = vec4f(hit.rgb+vec3f(0.021,0.017,0.014)*(0.44+strike()),hit.a);
    }
    return hit;
}

fn depthRow(row: f32) -> f32 {
    return 1.06+row*0.144+0.083*hashCell(vec2i(vec2f(row,19.0)))+0.00083*row*row;
}
fn originX(id: vec2f) -> f32 {
    return (id.x-63.5+0.79*(hashCell(vec2i(id))-0.5))*0.3125;
}
// Invert the quadratic row pitch to locate a small patch of standing wheat.
// Tuft IDs stay in the field as the texture window follows the camera.
fn rowOf(z: f32) -> f32 {
    var strip: f32 = floor((z-1.06)/11.88);
    var dz: f32 = max(0.0,z-1.06-strip*11.88);
    return strip*61.0+2.0*dz/(0.144+sqrt(0.020736+0.00332*dz));
}
fn rowZ(row: f32) -> f32 {
    var strip: f32 = floor(row/61.0);
    return strip*11.88+depthRow(row-strip*61.0);
}

fn awnFan(id: vec2f, root: vec4f, x: f32, y: f32, pix: f32, rangeFade: f32, bg: vec4f) -> vec4f {
    if (x < -0.52*root.y || x>1.04*root.y) { return vec4f(0.0); }
    var seed: f32 = hashCell(vec2i(id+vec2f(0.0,163.0)));
    var dx: f32 = x/root.y;
    var dy: f32 = y/root.y+0.471*dx*dx;
    var sx: f32 = dx-root.z*dy*dy;
    var h: f32 = length(vec2f(sx,dy));
    if (h>1.088 || dy<0.0) { return vec4f(0.0); }
    var angle: f32 = atan2(sx,dy);
    var bent: f32 = angle+0.113*sin(4.71*h+14.21*seed)+0.034*sin(9.28*h+11.12*angle+seed*41.0);
    if (abs(bent)>0.939) { return vec4f(0.0); }
    var bunch: f32 = 14.13+5.74*seed;
    var fan: f32 = bunch*(bent+0.911);
    var tag: f32 = floor(fan);
    var variety: f32 = hashCell(vec2i(vec2f(tag+113.0*id.x,917.0*id.y)));
    var wax: f32 = fract(32.61*variety);
    var ear: f32 = smoothstep(0.77,0.83,wax)*(1.0-smoothstep(0.16,0.53,abs(bent)));
    var size: f32 = 0.716+0.277*variety-0.294*sq(angle)+0.081*ear;
    if (h>=size) { return vec4f(0.0); }
    var along: f32 = h/size;
    var spacing: f32 = root.y*h/bunch;
    var n: f32 = fract(fan)-0.37-0.253*wax;
    var grain: f32 = sq(sin(along*116.0+1.69*step(0.0,n)));
    var head: f32 = ear*smoothstep(0.748,0.79,along);
    var width: f32 = (0.436+0.184*variety)*sqrt(sat(1.0-along*along));
    width = mix(width,(0.221+0.121*grain)*sat(17.0*(1.0-along)),head);
    var aa: f32 = clamp(pix*(1.0+1.31*abs(root.z*dy))/max(0.0001,spacing),0.027,0.81);
    var cover: f32 = 1.0-smoothstep(width-aa,width+aa,abs(n));
    cover *= smoothstep(0.0,0.039,1.0-along)*(1.0-smoothstep(6.0,12.61,rangeFade));
    if (cover<0.001) { return vec4f(0.0); }
    var fold: f32 = clamp(n/max(width,0.01),-1.0,1.0);
    var vein: f32 = exp(-13.4*abs(fold));
    var side: f32 = sat(0.419+0.47*fold*(2.0*wax-1.0)+0.347*bent+0.32*root.z);
    var tip: f32 = smoothstep(0.36,0.937,along);
    var sun: f32 = root.w*(0.31+0.79*tip);
    var green: vec3f = mix(vec3f(0.021,0.097,0.01),vec3f(0.139,0.173,0.021),variety*0.81);
    var albedo: vec3f = green*(0.419+0.58*side+0.33*vein);
    var shadow: f32 = 0.19+0.77*sq(h)+0.24*along;
    var blade: vec3f = albedo*shadow*(0.67+sun*1.06);
    blade += vec3f(0.376,0.283,0.061)*sun*(0.063+0.62*sq(side)*tip+0.271*sq(sq(fold))+head*(0.16+grain));
    blade *= (0.61+0.61*wax)*shadow;
    blade = mix(blade,bg.rgb,smoothstep(6.4,12.1,rangeFade));
    blade += vec3f(0.022,0.032,0.043)*strike()*h;
    return vec4f(blade,cover);
}
// In the original view each ray crosses the straw in increasing row order.
// Start below the earliest possible crossing of the blade envelope.
fn barleyLane(eye: vec3f, rd: vec3f, bg: vec4f) -> vec4f {
    if (rd.y > -0.015 || rd.z<0.1) { return bg; }
    var entry: f32 = (eye.y-1.159)/(-rd.y);
    if (entry>bg.a+0.018) { return bg; }
    var nearZ: f32 = max(0.0,eye.z+rd.z*entry-1.06);
    var beginRow: i32 = max(0,i32(2.0*nearZ/(0.144+sqrt(0.020736+0.00332*nearZ)))-1);
    var sum: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    var depth: f32 = bg.a;
    var screen: f32 = 0.68/min(uniforms.resolution.y,1.42*uniforms.resolution.x);
    for (var j: i32 = beginRow; j<61; j++) {
        var row: f32 = f32(j);
        var z: f32 = depthRow(row);
        var dist: f32 = (z-eye.z)/rd.z;
        if (dist>bg.a+0.017 || through<0.024) { break; }
        var p: vec2f = eye.xy+rd.xy*dist;
        if (p.y>1.159) { continue; }
        var column: i32 = i32(floor(p.x*3.2+64.0));
        for (var k: i32 = -3; k<=2; k++) {
            var ix: i32 = column+k;
            if (ix<0 || ix>127) { continue; }
            var root: vec4f = textureLoad(cropTex,vec2i(ix,j),0);
            var y: f32 = p.y-root.x;
            if (root.y<0.021 || y< -0.009 || y>root.y*1.1) { continue; }
            var id: vec2f = vec2f(f32(ix),row);
            var spray: vec4f = awnFan(id,root,p.x-originX(id),y,dist*screen,z,bg);
            if (spray.a<=0.0) { continue; }
            sum += through*spray.a*spray.rgb;
            through *= 1.0-spray.a;
            depth = min(depth,dist+0.17*(1.0-spray.a));
        }
    }
    return vec4f(sum+bg.rgb*through,depth);
}
// Undo sag and gust shear in the plane of the tuft, then intersect its radial blades.
// The transverse pixel footprint controls coverage of the crease, hull and leaf margins.
fn barley(eye: vec3f, rd: vec3f, t: f32, bg: vec4f) -> vec4f {
    if ((eye.y>14.0 || (eye.y>1.18 && rd.y>=0.0))) { return bg; }
    var sum: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    var depth: f32 = bg.a;
    var screen: f32 = 0.68/min(uniforms.resolution.y,1.42*uniforms.resolution.x);
    var forward: vec2f = vec2f(0.0,1.0);
    var across: vec2f = vec2f(1.0,0.0);
    var horizontal: f32 = length(rd.xz);
    var originRow: f32 = 0.0;
    var originCol: f32 = 0.0;
    var stepDir: f32 = 1.0;
    var start: f32 = 0.0;
    var tilt: f32 = 0.0;
    var sideOn: bool = false;
    screen *= rigFov();
    originRow = floor(rowOf(eye.z))-96.0;
    originCol = floor(eye.x*3.2);
    if (horizontal>0.00001) { forward = rd.xz/horizontal; }
    across = vec2f(forward.y,-forward.x);
    sideOn = abs(rd.x)>abs(rd.z);
    var entryDist: f32 = 0.0;
    if (rd.y< -0.001) { entryDist = max(0.0,(eye.y-1.18)/(-rd.y)); }
    if (entryDist>13.0 || entryDist>bg.a+1.0) { return bg; }
    tilt = smoothstep(0.42,0.98,-rd.y);
    if (sideOn) {
        stepDir = step(0.0,rd.x)*2.0-1.0;
        start = floor((eye.x+rd.x*entryDist)*3.2+64.0)-4.0*stepDir;
    } else {
        stepDir = step(0.0,rd.z)*2.0-1.0;
        start = floor(rowOf(eye.z+rd.z*entryDist))-7.0*stepDir;
    }
    // Walk the dominant axis. The blade lies in the same plane on both
    // walks, including at the diagonal where the row order changes.
    for (var j: i32 = 0; j<104; j++) {
        if (through<0.024) { break; }
        var row: f32 = start+f32(j)*stepDir;
        var z: f32 = 0.0;
        var planeDist: f32 = 0.0;
        var u: f32 = 0.0;
        if (sideOn) {
            planeDist = ((row-63.5)*0.3125-eye.x)/rd.x;
            u = rowOf(eye.z+rd.z*planeDist);
        } else {
            z = rowZ(row);
            planeDist = (z-eye.z)*stepDir/max(abs(rd.z),0.00001);
            u = (eye.x+rd.x*planeDist)*3.2+64.0;
        }
        var alongRow: f32 = planeDist*horizontal;
        if (alongRow>min(bg.a,12.61)*horizontal+1.4) { break; }
        if (alongRow< -1.4) { continue; }
        var base: i32 = i32(floor(u));
        var firstCell: i32 = -3;
        var lastCell: i32 = 2;
        if (sideOn) { firstCell = -5; lastCell = 5; }
        for (var k: i32 = -5; k<=5; k++) {
            if (k<firstCell || k>lastCell) { continue; }
            var id: vec2f = vec2f(f32(base+k),row);
            var tuftZ: f32 = z;
            if (sideOn) { id = id.yx; tuftZ = rowZ(id.y); }
            var address: vec2f = id-vec2f(originCol,originRow);
            if (address.x<0.0 || address.x>127.0 || address.y<0.0 || address.y>191.0) { continue; }
            var root: vec4f = textureLoad(cropTex,vec2i(address),0);
            if (root.y<0.021) { continue; }
            var tuftX: f32 = originX(id);
            var dist: f32 = planeDist;
            var rangeFade: f32 = tuftZ;
            var x: f32 = eye.x+rd.x*dist-tuftX;
            var y: f32 = eye.y+rd.y*dist-root.x;
            var offset: vec2f = vec2f(tuftX,tuftZ)-eye.xz;
            var alongRay: f32 = dot(offset,forward);
            var facing: f32 = mix(1.0,horizontal,tilt);
            var upright: f32 = -tilt*rd.y;
            var denom: f32 = horizontal*facing-rd.y*upright;
            var hitDist: f32 = (alongRay*facing+(eye.y-root.x)*upright)/max(0.00001,denom);
            var lift: f32 = (eye.y-root.x+rd.y*hitDist)/max(0.00001,facing);
            if (facing<0.15) { lift = (horizontal*hitDist-alongRay)/max(0.00001,upright); }
            x = mix(x,-dot(offset,across),viewShift);
            y = mix(y,lift,viewShift);
            dist = mix(dist,hitDist,viewShift);
            if (dist<=0.022 || dist>bg.a+0.017 || dist>13.0) { continue; }
            rangeFade = mix(tuftZ,dist,viewShift);
            if (y< -0.009 || y>root.y*1.1) { continue; }
            var pix: f32 = dist*screen;
            var spray: vec4f = awnFan(id,root,x,y,pix,rangeFade,bg);
            var cover: f32 = spray.a;
            if (cover<=0.0) { continue; }
            var blade: vec3f = spray.rgb;
            sum += through*cover*blade;
            through *= 1.0-cover;
            depth = min(depth,dist+0.17*(1.0-cover));
        }
    }
    return vec4f(sum+bg.rgb*through,depth);
}
fn limb(eye: vec3f, rd: vec3f, begin: vec3f, tip: vec3f) -> vec3f {
    var axis: vec3f = tip-begin;
    var p: vec3f = begin-eye;
    var ortho: vec3f = axis-rd*dot(rd,axis);
    var u: f32 = sat(-dot(ortho,p)/max(0.0000001,dot(ortho,ortho)));
    var q: vec3f = p+u*axis;
    var t: f32 = dot(q,rd);
    var d: vec3f = q-t*rd;
    return vec3f(length(d),u,t);
}

fn awns(eye: vec3f, rd: vec3f, t: f32, background: vec4f) -> vec4f {
    var hit: vec4f = background;
    var light: vec3f = normalize(vec3f(0.91,0.41,0.63));
    var px: f32 = 0.81/uniforms.resolution.y;
    var stalks: i32 = 26;
    var projected: vec3f = rd;
    if (viewShift>0.0) {
        stalks = 52;
        projected = filmVector(rd);
        px *= rigFov();
    }
    var uv: vec2f = projected.xy/max(0.00001,projected.z);
    for (var i: i32 = 0; i < 52; i++) {
        if (i>=stalks || (viewShift==0.0 && i>2 && rd.y>0.0)) { break; }
        var bounds: vec4f = textureLoad(seedsTex,vec2i(4,i),0);
        if (uv.x < bounds.x || uv.x > bounds.z || uv.y < bounds.y || uv.y > bounds.w) { continue; }
        var root: vec4f = textureLoad(seedsTex,vec2i(0,i),0);
        if (root.w == 0.0 || (viewShift==0.0 && root.z-eye.z > hit.a+0.33)) { continue; }
        var k: f32 = f32(i);
        var mid: vec4f = textureLoad(seedsTex,vec2i(1,i),0);
        var pose: vec4f = textureLoad(seedsTex,vec2i(2,i),0);
        var tip: vec3f = pose.xyz;
        var joint: vec3f = mid.xyz;
        var base: vec3f = root.xyz;
        var b: f32 = mid.w;
        var c: f32 = pose.w;
        for (var j: i32 = 0; j < 9; j++) {
            var s: f32 = f32(j+1)/9.0;
            var endPos: vec3f = mix(mix(root.xyz,joint,s),mix(joint,tip,s),s);
            var stem: vec3f = limb(eye,rd,base,endPos);
            var width: f32 = 0.0083-0.0049*(f32(j)+stem.y)/9.0;
            var cover: f32 = 1.0-smoothstep(width,width+stem.z*px,stem.x);
            if (cover > 0.01 && stem.z > 0.11 && stem.z < hit.a) {
                var color: vec3f = vec3f(0.193,0.191,0.023)*(1.16-0.76*sat(stem.x/width));
                hit = vec4f(mix(hit.rgb,color,cover),stem.z);
            }
            base = endPos;
        }
        var head: vec3f = textureLoad(seedsTex,vec2i(3,i),0).xyz;
        var axis: vec3f = normalize(head-tip);
        var span: vec3f = limb(eye,rd,tip,head+axis*0.29);
        if (span.x > 0.208 || span.z > hit.a+0.24) { continue; }
        var left: vec3f = normalize(cross(axis,vec3f(0.0,0.0,1.0)));
        var back: vec3f = cross(axis,left);
        for (var j: i32 = 0; j < 19; j++) {
            var m: f32 = f32(j);
            var u: f32 = m/19.0;
            var theta: f32 = m*2.823+0.91*k;
            var outward: vec3f = left*cos(theta)+back*sin(theta);
            var point: vec3f = mix(tip,head,u)+outward*0.014*(1.0-u*0.37);
            var kernel: vec3f = limb(eye,rd,point-axis*0.016,point+axis*0.019+outward*0.006);
            if (kernel.x < 0.039) {
                var local: vec3f = eye-point;
                var q: vec3f = vec3f(dot(local,left),dot(local,back),dot(local,axis));
                var d: vec3f = vec3f(dot(rd,left),dot(rd,back),dot(rd,axis));
                var size: vec3f = vec3f(0.0151,0.0164,0.034)*(1.0-u*0.381);
                var dist: f32 = ellipse(q,d,size).x;
                if (dist < hit.a && dist > 0.0) {
                    var normal: vec3f = normalize((q+dist*d)/(size*size));
                    var n: vec3f = left*normal.x+back*normal.y+axis*normal.z;
                    var lit: f32 = 0.41+1.41*sat(dot(n,light))+0.21*sq(dot(n,rd));
                    var hull: vec3f = mix(vec3f(0.171,0.18,0.027),vec3f(0.92,0.69,0.179),u*0.56+c*0.36);
                    var ridge: f32 = exp(-sq(8.0*(normal.x+0.36*normal.z)));
                    var seam: f32 = 0.36+0.64*smoothstep(-0.93,-0.041,normal.z);
                    hull *= (0.79+0.18*sq(cos(normal.y*14.0))+0.37*ridge)*seam;
                    hull += vec3f(0.19,0.127,0.047)*sq(normal.x);
                    hit = vec4f(hull*lit*(0.77+0.62*uniforms.sunbreak),dist);
                }
            }
            var needle: vec3f = point+outward*(0.039+0.065*u)+axis*(0.187+0.116*b)+vec3f(0.066,0.006,0.0);
            var knot: vec3f = mix(point,needle,0.47)+outward*0.016+vec3f(-0.024,0.023,0.0);
            var startHair: vec3f = point;
            for (var l: i32 = 0; l<4; l++) {
                var arc: f32 = 0.25*f32(l+1);
                var endHair: vec3f = mix(mix(point,knot,arc),mix(knot,needle,arc),arc);
                var hair: vec3f = limb(eye,rd,startHair,endHair);
                startHair = endHair;
                if (hair.z < hit.a && hair.z > 0.12) {
                    var w: f32 = (1.0-smoothstep(0.0,0.00086+hair.z*px,hair.x))*(1.0-0.24*(f32(l)+hair.y));
                    var glint: vec3f = vec3f(0.921,0.776,0.299)*(0.54+0.42*b);
                    hit = vec4f(mix(hit.rgb,glint,0.78*w),hit.a);
                }
            }
        }
    }
    return hit;
}

fn stormAt(uv: vec2f) -> vec3f {
    var xy: vec2f = clamp(uv*vec2f(textureDimensions(stormTex,0))-vec2f(0.5),vec2f(0.0),vec2f(textureDimensions(stormTex,0))-vec2f(1.001));
    var k: vec2i = clamp(vec2i(floor(xy)),vec2i(0),vec2i(textureDimensions(stormTex,0))-vec2i(2));
    var f: vec2f = fract(xy);
    var a: vec3f = textureLoad(stormTex,k,0).rgb;
    var b: vec3f = textureLoad(stormTex,k+vec2i(1,0),0).rgb;
    var c: vec3f = textureLoad(stormTex,k+vec2i(0,1),0).rgb;
    var d: vec3f = textureLoad(stormTex,k+vec2i(1),0).rgb;
    return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
}

fn vista(eye: vec3f, rd: vec3f, t: f32, uv: vec2f) -> vec4f {
    var reach: f32 = 1.0+0.10*max(0.0,eye.y-3.0);
    var dist: f32 = fieldHit(eye,rd);
    var rgb: vec3f = vec3f(0.0);
    if (dist < 130.0*reach) {
        rgb = fieldLight(eye+dist*rd,t,dist/reach);
        if (viewShift>0.0 && dist>96.0*reach) {
            rgb = mix(rgb,stormAt(uv),smoothstep(96.0,128.0,dist/reach)*viewShift);
        }
    } else {
        rgb = stormAt(uv);
        if (rd.z>0.0001) { rgb = discharge(rd.xy/rd.z,rgb); }
    }
    return vec4f(rgb,dist);
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = openArc();
    var eye: vec3f = station();
    var rd: vec3f = viewRay(uv);
    var t: f32 = fract(uniforms.time)*6.28318531;
    if (moved && eye.y<fieldData(eye.xz).x) { return vec4f(0.009,0.012,0.003,0.0); }
    var hit: vec4f = vista(eye,rd,t,uv);
    if (viewShift>0.0 && viewShift<1.0 && hit.a>40.0) {
        var weight: f32 = viewShift;
        moved = false;
        viewShift = 0.0;
        var front: vec4f = vista(eye,rd,t,uv);
        viewShift = weight;
        moved = true;
        hit = mix(front,hit,weight);
    }
    hit = homestead(eye,rd,t,hit);
    if (hit.a==0.0) { return hit; }
    if (viewShift>0.0) { hit = barley(eye,rd,t,hit); }
    else { hit = barleyLane(eye,rd,hit); }
    hit = awns(eye,rd,t,hit);
    return hit;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
