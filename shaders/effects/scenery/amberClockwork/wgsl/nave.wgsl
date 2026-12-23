struct Uniforms {
    data : array<vec4<f32>, 3>,
};
@group(0) @binding(0) var<uniform> uniforms : Uniforms;

const TAU : f32 = 6.28318530718;
const BAY_Z : f32 = 6.0;
const PERIOD_Z : f32 = 12.0;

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

fn sat(x : f32) -> f32 { return clamp(x, 0.0, 1.0); }

fn wrapMod(x : f32, m : f32) -> f32 { return x - m * floor(x / m); }

// Compound piers and ribbed vaults meet on the same repeating spring line.
fn mapCathedral(p: vec3f, zScroll: f32) -> vec2f {
    var z: f32 = p.z+zScroll;
    var ax: f32 = abs(p.x);
    var bz: f32 = wrapMod(z,BAY_Z)-3.0;
    var dz: f32 = 3.0-abs(bz);
    var x: f32 = ax-4.65;
    var y: f32 = p.y;
    var crown: f32 = max(9.77-0.115*ax-0.127*ax*ax,7.55-0.68*abs(ax-6.35));
    var thrust: f32 = abs(abs(bz)-0.652*ax);
    var ribs: f32 = min(dz,thrust);
    var vault: f32 = (crown-y)*(0.99-0.067*min(4.7,ax));
    var diagonal: f32 = max(ribs-0.080,vault-0.23);
    vault = min(vault,min(diagonal,max(abs(ribs-0.135)-0.033,vault-0.14)));
    var radius: f32 = length(vec2f(x,dz));
    var shaft: f32 = min(radius-0.398,length(vec2f(abs(x)-0.356,dz))-0.148);
    shaft = min(shaft,length(vec2f(x,dz-0.344))-0.147);
    shaft = min(shaft,length(vec2f(abs(x)-0.303,dz-0.270))-0.104);
    var neck: f32 = max(radius-0.578,abs(y-5.48)-0.124);
    neck = min(neck,max(radius-0.632,abs(y-5.67)-0.068));
    var tier: f32 = max(radius-0.58,abs(y-0.22)-0.33);
    var pier: f32 = min(shaft,min(neck,tier));
    var opening: f32 = length(vec2f(abs(bz)+0.63,max(0.0,y-4.46)))-2.93;
    var tunnel: f32 = max(abs(x)-0.285,max(4.33-y,-opening));
    var reveal: f32 = max(max(abs(x)-0.436,abs(opening-0.116)-0.115),4.45-y);
    var arc: f32 = min(tunnel,reveal);
    var sill: f32 = min(max(abs(x)-0.54,abs(y-2.72)-0.19),max(abs(x)-0.60,abs(y-2.98)-0.043));
    var top: f32 = max(abs(x+0.41)-0.119,abs(y-3.48)-0.073);
    var spindle: f32 = length(vec2f(x+0.42,wrapMod(z+0.25,0.50)-0.25));
    var rail: f32 = min(top,max(spindle-0.047-0.039*smoothstep(0.06,0.18,abs(y-3.25)),abs(y-3.25)-0.26));
    var parapet: f32 = abs(wrapMod(z,0.50)-0.25);
    var crest: f32 = length(vec2f(parapet+0.049,max(0.0,y-3.25)))-0.244;
    var laceStone: f32 = max(max(abs(x+0.42)-0.048,min(abs(crest-0.042)-0.036,-crest)),max(3.18-y,y-3.541));
    rail = min(rail,laceStone);
    var door: f32 = length(vec2f(abs(bz)+0.975,max(y-0.26,0.0)))-2.32;
    sill = min(sill,max(max(abs(x)-0.342,y-2.71),-door));
    sill = min(sill,max(max(abs(x)-0.493,y-2.62),abs(door-0.096)-0.10));
    var inner: f32 = min(vault,min(pier,min(arc,min(rail,sill))));
    var entrance: f32 = length(vec2f(ax+0.24,max(y-0.63,0.0)))-1.38;
    var casing: f32 = max(min(abs(p.z-19.28),abs(p.z+16.48))-0.12,min(abs(entrance-0.115)-0.11,abs(y-1.992)-0.063));
    var walk: f32 = max(ax-1.28,abs(y+0.17)-0.17);
    var floorD: f32 = min(walk,y+3.46);
    var aperture: f32 = max(length(vec2f(abs(bz)+0.32,max(0.0,y-4.96)))-2.58,3.1-y);
    var wall: f32 = max(6.65-ax,-aperture);
    var stone: f32 = min(casing,min(wall,min(inner,floorD)));
    var glass: f32 = max(6.96-ax,aperture);
    var railTop: f32 = max(abs(ax-1.24)-0.032,abs(y-0.82)-0.03);
    var baluster: f32 = max(max(abs(ax-1.24)-0.025,abs(y-0.40)-0.42),abs(wrapMod(z,0.75)-0.375)-0.028);
    var column: f32 = max(max(abs(ax-3.68)-0.068,abs(y-3.19)-3.98),abs(abs(bz)-1.55)-0.077);
    var frame: f32 = max(max(abs(ax-3.68)-0.078,abs(abs(y-3.50)-2.40)-0.08),abs(bz)-1.635);
    var overhead: f32 = min(max(abs(ax-3.68)-0.067,abs(y-7.1)-0.111),max(abs(ax-3.66)-0.45,abs(y-7.20)-0.039));
    var lattice: f32 = abs(wrapMod(z,0.30)-0.15);
    var lace: f32 = max(max(abs(ax-3.66)-0.32,lattice-0.032),abs(y-7.28)-0.026);
    var bolts: f32 = max(abs(ax-3.68)-0.062,min(abs(abs(bz)-0.60)-0.090,abs(abs(bz)-0.1227)-0.082));
    bolts = max(bolts,abs(y-3.29)-2.25);
    var iron: f32 = min(min(railTop,baluster),min(bolts,min(frame,min(column,min(overhead,lace)))));
    if (y<2.0) {
        var deck: f32 = max(max(1.23-ax,ax-3.10),abs(y+0.02)-0.079);
        var latticeD: f32 = max(abs(bz)-1.45,deck);
        var stile: f32 = max(abs(abs(bz)-1.46)-0.026,max(1.23-ax,ax-3.20));
        var post: f32 = max(abs(wrapMod(ax,0.60)-0.31)-0.026,abs(y-0.54)-0.5);
        var hand: f32 = max(stile,min(abs(y-0.96)-0.040,min(abs(y-0.55)-0.023,post)));
        iron = min(iron,min(hand,latticeD));
    } else { iron = min(iron,y-1.0); }
    var shaftArm: f32 = max(abs(ax-3.22)-0.54,abs(y-7.15)-0.061);
    var brace: f32 = max(abs(ax-2.75)-0.054,max(abs(y-7.51)-0.41,abs(dz-0.11)-0.139));
    var joist: f32 = max(shaftArm,abs(wrapMod(z,0.60)-0.30)-0.041);
    var girder: f32 = max(abs(ax-2.73)-0.067,abs(y-7.12)-0.085);
    iron = min(iron,min(girder,min(joist,brace)));
    if (glass<iron && glass<stone) { return vec2f(glass,3.0); }
    if (iron<stone) { return vec2f(iron,2.0); }
    return vec2f(stone,1.0);
}

// Cross the clock walls and the masonry from behind. Both passes use
// the same segment so depth, gears and dust start at the same point.
fn inAisle(eye: vec3f) -> bool {
    return abs(eye.x)<2.63 && eye.y>1.07 && eye.y<6.52 && eye.z> -16.28 && eye.z<19.08;
}
fn hallEntry(eye: vec3f, ray: vec3f, scroll: f32) -> f32 {
    let inv = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    let slab0 = (vec3f(-6.96,-3.46,-16.6)-eye)*inv;
    let slab1 = (vec3f(6.96,9.77,19.4)-eye)*inv;
    let lo = min(slab0,slab1);
    let hi = max(slab0,slab1);
    var walkT = max(0.0,max(max(lo.x,lo.y),lo.z));
    let exitT = min(min(hi.x,hi.y),hi.z);
    var lastT = walkT;
    for (var j=0; j<48; j++) {
        if (walkT>=exitT) { break; }
        let stoneD = mapCathedral(eye+ray*walkT,scroll).x;
        if (stoneD>=0.0145) {
            if (j==0) { return walkT; }
            for (var k=0; k<6; k++) {
                let midT = 0.5*(lastT+walkT);
                if (mapCathedral(eye+ray*midT,scroll).x>=0.0145) { walkT=midT; }
                else { lastT=midT; }
            }
            return walkT;
        }
        lastT = walkT;
        walkT += max(0.019,1.8*(0.015-stoneD));
    }
    return -1.0;
}

// Intersect the clear aisle once. Inside this box neither a pier nor
// a balustrade can occlude the machinery or the dial.
fn aisleExit(eye: vec3f, ray: vec3f) -> f32 {
    var x: f32 = (2.63-sign(ray.x)*eye.x)/max(abs(ray.x),0.0001);
    var y: f32 = (eye.y-1.07)/max(0.0001,-ray.y);
    if (ray.y>0.0) { y = (6.52-eye.y)/ray.y; }
    return min(min(x,y),min((19.08-eye.z)/max(0.0001,ray.z),(16.28+eye.z)/max(0.0001,-ray.z)));
}

// The stone and ironwork share a depth field. Store a unit
// normal in octahedral coordinates and keep the material separate.
fn folded(p: vec2f) -> vec2f {
    return (vec2f(1.0)-abs(p.yx))*(step(vec2f(0.0),p)*2.0-vec2f(1.0));
}
fn packNormal(n: vec3f) -> vec2f {
    var a: vec3f = abs(n);
    var q: vec2f = n.xy/max(0.000001,a.x+a.y+a.z);
    if (n.z<0.0) { q = folded(q); }
    return q;
}

@fragment
fn main(@location(0) film : vec2f) -> @location(0) vec4<f32> {
    let res = max(uniforms.data[0].xy, vec2<f32>(1.0));
    let time = uniforms.data[0].z;
    let travel = uniforms.data[0].w;
    let altitude = uniforms.data[2].z;

    let uv = ((vec2f(film.x,1.0-film.y)-vec2f(0.5))*res) / min(res.y, res.x * 1.24);
    let t = fract(time) * TAU;
    let zScroll = fract(travel) * PERIOD_Z+1.30;

    let alt = sat(altitude) - 0.5;
    var eye = vec3<f32>(
        0.16 * sin(t),
        4.32 + 0.74 * alt + 0.06 * cos(t),
        0.0
    );
    let lookAt = vec3<f32>(
        -0.06 * sin(t),
        5.28 + 0.36 * alt,
        19.4
    );
    let fwd = normalize(lookAt - eye);
    let right = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), fwd));
    let up = cross(fwd, right);
    var ray = normalize(fwd * 1.02 + right * uv.x + up * uv.y);
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.50);
        ray = normalize(rigDirection(fwd*1.02+rigFov()*(right*uv.x+up*uv.y),right,up,fwd));
        if (!inAisle(eye)) {
            let entryT = hallEntry(eye,ray,zScroll);
            if (entryT<0.0) { return vec4f(0.0,0.0,0.0,0.0); }
            eye = eye+ray*entryT;
        }
    }

    var bestT: f32 = 40.0;
    if (ray.z>0.001) { bestT = (19.4-eye.z)/ray.z; }
    if (ray.z< -0.001) { bestT = (-16.6-eye.z)/ray.z; }
    var tm = 0.0;
    if (inAisle(eye)) { tm = aisleExit(eye,ray); }
    let marchLim = min(bestT, 40.0);
    for (var i : i32 = 0; i < 56; i = i + 1) {
        if (tm >= marchLim) { break; }
        let p = eye + ray * tm;
        let resC = mapCathedral(p, zScroll);
        if (resC.x < 0.014) {
            bestT = tm;
            let e = 0.012+tm*0.00044;
            let dx = mapCathedral(p + vec3<f32>(e, 0.0, 0.0), zScroll).x - resC.x;
            let dy = mapCathedral(p + vec3<f32>(0.0, e, 0.0), zScroll).x - resC.x;
            let dz = mapCathedral(p + vec3<f32>(0.0, 0.0, e), zScroll).x - resC.x;
            let n = normalize(vec3<f32>(dx, dy, dz) + vec3<f32>(1e-6));
            return vec4f(tm,resC.y,packNormal(n));
        }
        tm += max(0.033, resC.x * 0.91);
    }

    return vec4f(bestT,0.0,0.0,0.0);
}
