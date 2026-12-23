// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    cascades: f32,
    emerald: f32,
    sunbeams: f32,
    moss: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const BAY_Z: f32 = 6.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(
        mix(hashCell(vec2i(i)), hashCell(vec2i(i + vec2f(1.0, 0.0))), u.x),
        mix(hashCell(vec2i(i + vec2f(0.0, 1.0))), hashCell(vec2i(i + vec2f(1.0, 1.0))), u.x),
        u.y
    );
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    var q: vec2f = p;
    var r: f32 = repY;
    for (var i: i32 = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2f(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

fn fbm4Clean(st: vec2f) -> f32 {
    var p: vec2f = st;
    var s: f32 = 0.0;
    var a: f32 = 0.5;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(p);
        p = vec2f(0.80 * p.x - 0.60 * p.y, 0.60 * p.x + 0.80 * p.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

fn gorgeCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (TAU / PERIOD_Z);
    return 0.381 * sin(a) - 0.147 * cos(2.0 * a + 0.5);
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn springZ(id: f32) -> f32 { return 5.971+12.0*id; }
fn springY(id: f32) -> f32 { return 3.13+0.31*id; }
fn springX(id: f32) -> f32 { return -2.817+gorgeCenterX(springZ(id)); }
fn halfLight(delta: vec3f) -> vec3f { return delta*inverseSqrt(max(dot(delta,delta),0.00000001)); }
fn season() -> f32 { return fract(uniforms.time)*TAU; }
fn scroll() -> f32 { return fract(uniforms.travel)*PERIOD_Z; }
fn period(s: f32) -> f32 { return (fract(s/24.0+0.5)-0.5)*24.0; }

// Angular granite blocks rounded by the current. The exposed and
// submerged sections share a bed, including their transverse clefts.
fn pillow(p: vec2f, center: vec2f, w: f32, h: f32, seed: f32) -> f32 {
    var off: vec2f = vec2f(p.x-center.x,period(p.y-center.y))/w;
    var q: vec2f = off*cos(seed)+vec2f(-off.y,off.x)*sin(seed);
    q.y *= 1.171;
    var r: f32 = max(max(abs(q.x+q.y*0.33),abs(q.y-0.31*q.x)),length(q)*0.83);
    var facet: f32 = max(0.0,0.19*q.x+0.31*q.y)+0.087*q.x;
    var plane: f32 = min(0.91-0.231*q.x+0.17*q.y,0.97+0.41*q.x-0.039*q.y);
    var profile: f32 = min(plane,min(0.86-0.19*r*r-facet,(1.07-r)*2.19));
    return h+w*(profile-0.787);
}
fn gravel(p: vec2f) -> f32 {
    var x: f32 = p.x-gorgeCenterX(p.y);
    var pool: f32 = 0.19+0.181*sin(TAU*p.y/6.0+0.73);
    var y: f32 = -0.123-pool+smoothstep(1.17,3.91,abs(x))*0.611;
    var sway: f32 = 0.63*noise2Z(vec2f(x*2.17,p.y*3.0),72.0);
    var q: vec2f = vec2f(x,p.y);
    var row: f32 = floor((p.y-2.11)/6.0);
    var bay: f32 = row*6.0+5.11;
    var id: f32 = wrapMod(row,4.0);
    var s: f32 = hashCell(vec2i(vec2f(id,34.0)));
    var f: f32 = hashCell(vec2i(vec2f(id,81.0)));
    var side: f32 = 1.0-2.0*step(1.0,wrapMod(id,2.0));
    var a: f32 = pillow(q,vec2f(-1.69*side,bay+0.57*f),0.418+0.231*f,0.24+0.14*s,id+0.37);
    var b: f32 = pillow(q,vec2f((-0.79+0.281*s)*side,bay-0.43),0.397+0.151*s,0.269+0.091*f,id+1.91);
    var c: f32 = pillow(q,vec2f((1.01+0.67*s)*side,bay-0.81-0.491*s),0.317+0.183*s,0.19+0.141*f,id*1.97);
    var d: f32 = pillow(q,vec2f((2.671+0.33*f)*side,bay+0.73),0.771+0.231*s,0.237+0.211*f,id+0.71);
    var e: f32 = pillow(q,vec2f(-2.73*side,bay-1.31),0.67+0.239*s,0.291+0.31*s,id*3.7);
    var ridge: f32 = max(max(a,b),max(c,max(d,e)));
    var chips: f32 = noise2Z(vec2f(8.31*x,p.y*7.0),168.0);
    return max(y+0.22*(sway-0.31),ridge)+0.071*(chips-0.51)+0.057*(sway-0.31);
}
fn wave(p: vec2f, bed: f32) -> f32 {
    var t: f32 = season();
    var river: f32 = TAU*p.y/24.0;
    var small: f32 = noise2Z(vec2f(10.17*p.x,16.0*p.y+96.0*fract(uniforms.time)),96.0);
    var roll: f32 = sin(river*18.0+5.0*t+sin(3.29*p.x));
    var crossWave: f32 = sin(river*32.0+9.391*p.x+7.0*t+0.71*roll);
    var riffle: f32 = sin(51.0*bed+9.0*t+3.0*small)*bell(bed*6.31);
    return 0.014*roll+0.0071*crossWave+0.013*(small-0.5)+0.017*riffle;
}
// Limestone staircase. Water leaves each lip on the same trajectory
// used for the plunge highlights and the splash volume below.
fn amphitheater(p: vec2f) -> vec4f {
    var a: f32 = fbm4Clean(p*vec2f(0.741,1.331));
    var b: f32 = noise2(p*vec2f(4.111,7.71));
    var c: f32 = noise2(p*vec2f(13.37,16.31));
    var y: f32 = p.y+0.51*(a-0.47)+0.139*(b-0.51)+0.271*sin(2.13*p.x+0.319);
    var z: f32 = 12.31+1.71*smoothstep(2.051,2.21,y);
    z += 1.71*smoothstep(3.56,3.73,y)+1.771*smoothstep(4.91,5.071,y);
    z += 1.411*smoothstep(7.19,7.49,y);
    var joint: f32 = bell((fract(y*1.511+0.29*a)-0.5)*6.73);
    var flank: f32 = smoothstep(0.31,3.97,abs(p.x));
    z += 1.17*(a-0.53)+0.411*(b-0.53)+0.211*(c-0.471)+0.191*joint-1.071*flank;
    var breakline: f32 = 6.331+1.531*a+1.61*smoothstep(0.31,3.29,p.x)+0.211*sin(6.13*p.x);
    var shelf: f32 = 0.981*bell((y-3.571)*3.319)+0.81*bell((y-4.791)*4.71);
    z -= shelf*smoothstep(0.23,1.51,p.x)*(0.57+0.43*noise2(p*7.31));
    var apron: f32 = smoothstep(0.17,0.51,p.x)*(1.0-smoothstep(2.33,2.971,p.x));
    var yLip: f32 = p.y+0.11*(b-0.47)+0.137*(a-0.5);
    var toe: f32 = 11.691+0.17*(b-0.5)+0.23*(c-0.5)+0.417*(a-0.5);
    var stepZ: f32 = toe+1.281*smoothstep(2.119,2.237,yLip)
                      +1.611*smoothstep(3.61,3.77,yLip)
                      +2.171*smoothstep(4.87,5.051,yLip);
    var rockLip: f32 = bell((yLip-2.081)*9.37)+bell((yLip-3.57)*8.71);
    z = mix(z,stepZ-0.197*rockLip,apron*(1.0-smoothstep(5.13,5.69,p.y)));
    var stream: f32 = bell((p.x+1.091)*0.877);
    var stepLeft: f32 = 11.53+0.351*(a-0.47)+0.17*(b-0.57)+0.171*(c-0.47);
    stepLeft += 2.71*smoothstep(1.617,1.751,yLip-0.081*abs(p.x+1.131));
    z = mix(z,stepLeft,sat(1.37*stream)*(1.0-smoothstep(2.91,3.97,p.y)));
    z += 17.71*smoothstep(breakline-0.07,breakline+0.071,p.y);
    return vec4f(-z,flank,joint,a);
}
// Cliff height is the signed distance along the canyon's transverse
// axis. This chart supports undercuts, tilted bedding and hanging moss.
fn abutment(p: vec2f, side: f32) -> vec4f {
    var a: f32 = p.x;
    var z: f32 = p.y;
    var az: f32 = z*TAU/24.0;
    var core: f32 = fbm3Z(vec2f(0.751*a+side*3.67,z*0.5),12.0);
    var cut: f32 = noise2Z(vec2f(2.111*a,z*1.75),42.0);
    var ledge: f32 = a+0.81*(core-0.5)+0.231*sin(az*3.0+side)+0.043*cut;
    var layer: f32 = ledge*0.911-0.091*cos(ledge*2.39);
    var vein: f32 = noise2Z(vec2f(layer+side*11.1,z*0.5+0.07*a),12.0);
    var x: f32 = 3.551+side*gorgeCenterX(z)+0.37*sin(az*3.0+side);
    x += 1.63*(core-0.51)+0.393*(cut-0.5);
    var joint: f32 = bell((fract(layer)-0.5)*5.711);
    x += 0.591*(vein-0.5)+0.251*joint+0.127*sin(6.283*layer);
    x += 1.917*smoothstep(2.319,6.719,a);
    var crag: f32 = noise2Z(vec2f((a+0.47*core)*8.131,z*6.0),144.0);
    var pillowMoss: f32 = smoothstep(0.37,0.61,core+0.31*(crag-0.5)+a*0.016);
    x -= 0.221*pillowMoss*uniforms.moss+0.14*(crag-0.39);
    x -= 0.397*bell((a-2.841)*1.337)*pillowMoss;
    // Each spring cuts through the rock just above a projecting lip.
    if (side<0.0) {
        var id: f32 = floor(z/12.0);
        var dy: f32 = a-springY(id);
        var dz: f32 = z-springZ(id);
        var pocket: f32 = bell(dz*2.43)*bell((dy+0.571)*1.039);
        var lip: f32 = bell((dy+0.043+0.11*(crag-0.5))*11.37);
        var face: f32 = -springX(id)+0.223+0.291*sq(dz)-0.309*lip+0.17*(crag-0.5);
        x = mix(x,face,sat(pocket*1.67));
    }
    // The rim slopes away into the forest. Let outcrops and tufts
    // interrupt the skyline.
    var crown: f32 = min(7.811,5.611+1.371*sin(az*2.0+side*1.91)+1.31*core);
    var rise: f32 = max(0.0,a-crown+0.217+0.171*cut);
    x += rise*(1.29+rise*(1.831+0.61*rise))*(0.77+0.399*crag);
    x += 13.19*smoothstep(8.73,9.31,a);
    return vec4f(-max(1.673,x),pillowMoss,joint,core);
}
fn draw(pixel: vec2f) -> vec4f {
    var v: vec2f = floor(pixel);
    if (v.x<296.0) {
        var p: vec2f = (v-vec2f(144.0,0.0))/24.0;
        var reach: f32 = wrapMod(p.y-scroll(),24.0);
        var basin: f32 = smoothstep(6.71,9.97,reach)*(1.0-smoothstep(15.0,19.0,reach));
        var bed: f32 = gravel(p)-0.79*basin*(1.0-smoothstep(1.531,3.17,abs(p.x)));
        var surface: f32 = wave(p,bed);
        return vec4f(max(bed,surface),bed,surface,surface-bed);
    }
    if (v.x<544.0) { return abutment((v-vec2f(312.0,0.0))/24.0,-1.0); }
    if (v.x<792.0) { return abutment((v-vec2f(560.0,0.0))/24.0,1.0); }
    if (v.y>288.0) { return vec4f(-50.0); }
    return amphitheater((v-vec2f(984.0,16.0))/24.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
