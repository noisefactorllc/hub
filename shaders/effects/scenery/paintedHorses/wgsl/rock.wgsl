// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    ochre: f32,
    torch: f32,
    karst: f32,
    skylight: f32,
    embers: f32,
    pools: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cellAt(x: f32, d: f32) -> f32 { return (fract(x/d+0.5)-0.5)*d; }
fn tile(p: vec2f, size: f32) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-floor(l/size)*size;
    var b: vec2f = a+vec2f(1.0);
    b -= floor(b/size)*size;
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}
fn mineral(p: vec2f, size: f32) -> f32 {
    var v: vec2f = vec2f(p*size/12.0);
    return 0.53*tile(v,size)+0.27*tile(v*2.0,size*2.0)+0.139*tile(v*4.0,size*4.0)+0.061*tile(v*8.0,size*8.0);
}

// The blue light and the ceiling share the same broken limestone opening.
fn rift(z: f32) -> vec2f {
    var t: f32 = z*0.5235987756;
    var fault: f32 = tile(vec2f(1.0,z*2.0),24.0)-0.5;
    var lip: f32 = tile(vec2f(13.0,z*7.0),84.0)-0.5;
    var mid: f32 = 0.497+0.137*sin(2.0*t+0.4)+0.11*cos(3.0*t)+0.127*fault;
    var span: f32 = 0.391+0.177*sin(t*4.0)+0.101*cos(t*7.0)+0.113*lip;
    return vec2f(mid,max(0.063,span));
}
fn fissure(p: vec2f) -> f32 {
    var split: vec2f = rift(p.y);
    return split.y-abs(p.x-split.x);
}
// The fracture planes vary by block, then smaller angular stones fill
// the gaps. Neighbouring blocks own a disjoint, inset footprint.
fn blockHeight(st: vec2f, rate: f32, repeatZ: f32) -> f32 {
    var uv: vec2f = st*rate;
    var i: vec2f = floor(uv);
    i.y -= repeatZ*floor(i.y/repeatZ);
    var a: f32 = hashCell(vec2i(i));
    var b: f32 = hashCell(vec2i(i+vec2f(117.0,31.0)));
    var c: f32 = hashCell(vec2i(i+vec2f(83.0,97.0)));
    var q: vec2f = turn(fract(uv)-vec2f(0.5)-0.129*(vec2f(a,b)-vec2f(0.5)),c*6.2831853);
    var edge: f32 = max(abs(q.x),abs(q.y)*1.239);
    edge = max(edge,abs(q.y-0.71*q.x)*0.913);
    edge = max(edge,abs(0.71*q.y+q.x)*0.833);
    var top: f32 = 0.583+q.y*(b-0.5)+q.x*(a-0.5);
    return max(0.0,min(top,1.93-4.919*edge))*(0.371+0.791*b);
}
// Periodic distances along the wall and roof axes. All four faces
// store an upper bound in their own inward normal coordinates.
fn draw(pixel: vec2f) -> vec4f {
    var z: f32 = floor(pixel.y)/64.0;
    var y: f32 = floor(pixel.x)/64.0;
    var x: f32 = y-3.75;
    var p: vec2f = vec2f(y,z);
    var ebb: f32 = mineral(p,3.0);
    var fold: f32 = mineral(p+vec2f(0.0,ebb),11.0);
    var q: vec2f = p+vec2f(0.237*fold,0.27*ebb);
    var fracture: f32 = abs(mineral(q,21.0)-0.471);
    var grit: f32 = mineral(q,91.0);
    var strength: f32 = 0.571+0.671*uniforms.karst;
    var grain: f32 = 0.779*ebb+0.311*fold+0.283*fracture+0.077*grit;
    var t: f32 = z*0.5235987756;
    var lip: f32 = 0.467+0.113*sin(t*3.0)+0.147*ebb+0.101*fold+0.073*sin(t*7.0+2.39*ebb);
    var apron: f32 = 1.0-smoothstep(0.117,0.903,y);
    var face: f32 = smoothstep(2.897,4.417,y);
    var root: f32 = bell((y-lip)*6.11);
    var drip: f32 = pow(tile(vec2f(0.61*y+0.19*fold,11.0*z+ebb),132.0),3.7);
    var flute: f32 = tile(vec2f(y*1.97,24.0*z+0.431*fold),288.0);
    var sag: f32 = lip-y+0.041*drip;
    var beak: f32 = smoothstep(-0.13,0.019,sag)*(1.0-smoothstep(0.164,0.413,sag-0.289*drip));
    var slot: f32 = z*12.0+0.191*fold+0.367*sin(t*13.0+0.7*y)+0.57*sin(t*4.0+1.791*ebb);
    var dripId: f32 = hashCell(vec2i(vec2f(floor(slot),37.0)));
    var lengthY: f32 = 0.063+0.359*dripId;
    var dent: f32 = abs(fract(slot)-0.5);
    var ribs: f32 = (0.107+0.081*drip+0.04*flute)*beak;
    var fangs: f32 = sat((lip-y)/lengthY);
    var rack: f32 = smoothstep(-0.169,0.041,lip-y)*(1.0-smoothstep(0.613,1.0,fangs));
    var width: f32 = (0.417+0.171*dripId)*(1.0-0.831*fangs);
    ribs += (0.043+0.207*fold)*smoothstep(0.237,0.639,dripId+0.31*drip)*rack*sqrt(max(0.0,1.0-sq(dent/width)));
    var ledge: f32 = (0.243*apron+0.169*root+0.093*bell((y-0.311)*14.71))*(0.173+1.47*fold+0.191*drip);
    var wall: f32 = 3.857-strength*(grain+ledge+ribs+face*(0.37+0.901*fold+0.291*drip));
    wall += 0.231*bell(cellAt(z-7.1,12.0)*0.73);
    wall = mix(wall,max(2.831,wall),smoothstep(2.371,2.931,y));
    var left: f32 = -3.37+strength*(grain+0.617*drip+0.517*face);
    var st: vec2f = vec2f(x,z);
    var lumps: f32 = mineral(st,16.0);
    var slab: f32 = tile(st*2.25,27.0);
    var rocks: f32 = smoothstep(0.479,0.781,slab+0.211*lumps);
    var bank: f32 = 1.0-smoothstep(-0.391,0.971,x+0.181*cos(3.0*t));
    var rubble: f32 = 0.301*bank+0.437*rocks+0.169*grit+0.119*fracture;
    var bed: f32 = -0.467+0.247*lumps+strength*(0.533*rubble);
    var tower: f32 = tile(st*3.25,39.0);
    var loose: vec2f = st+vec2f(0.071*fold,0.171*ebb);
    var slabCap: f32 = blockHeight(loose,1.25,15.0);
    var cobbles: f32 = blockHeight(loose+vec2f(0.531,2.131),2.75,33.0);
    var strand: f32 = 1.0-smoothstep(0.231,1.291,x+0.231*sin(3.0*t));
    bed += bank*(0.081*ebb+0.117*pow(tower,8.0));
    bed += max(0.491*slabCap,0.219*cobbles)*(0.319+0.811*strand);
    bed += 0.311*cobbles*smoothstep(1.631,2.39,x);
    // Fractures follow the same bedding at either side of the skylight.
    var seamRock: f32 = tile(vec2f(2.53*x+fold,z*2.25+0.73*slab),27.0);
    var rawLip: f32 = tile(vec2f(4.71*x+fold,z*11.0+0.81*seamRock),132.0);
    var gap: f32 = fissure(st)+0.237*(seamRock-0.53)+0.151*(lumps-0.47)+0.087*(rawLip-0.51)+0.283;
    var roof: f32 = 4.791-strength*(1.213*ebb+0.431*fold+0.237*grit);
    roof += 1.861*smoothstep(-0.771,0.239,gap);
    var teeth: f32 = pow(tile(st*5.5,66.0),6.7);
    var curtain: f32 = tile(vec2f(x*1.13+fold*0.311,13.0*z),156.0);
    var strip: f32 = bell((x-1.271-0.193*cos(t*5.0))*2.91);
    roof -= (0.331+1.131*uniforms.karst)*teeth+strip*(0.617+1.237*pow(curtain,3.0));
    var bridge: f32 = smoothstep(0.83,1.601,x-0.151*ebb+0.439*(seamRock-0.57)+0.23*(fold-0.57));
    roof = mix(roof,min(roof,3.157+0.231*fold-0.191*curtain),bridge);
    var u: f32 = z*4.0;
    var salt: f32 = hashCell(vec2i(vec2f(floor(u),19.0)));
    var reach: f32 = hashCell(vec2i(vec2f(floor(u),71.0)));
    var seam: f32 = 1.37+0.231*cos(3.0*t)+0.239*salt;
    var dist: vec2f = vec2f(x-seam,0.25*(fract(u)-0.5));
    var spike: f32 = sat(length(dist)/0.117);
    var base: f32 = 2.313+0.771*reach;
    var tip: f32 = base+(0.91+0.211*salt)*sqrt(spike)+0.271*spike+0.037*grit;
    roof = min(roof,mix(tip,roof,smoothstep(0.53,0.97,spike)));
    var notch: f32 = gap-0.053+0.081*(curtain-0.53);
    roof = mix(roof,6.7,smoothstep(-0.413+0.311*fold,0.211-0.113*grit,notch));
    roof += 0.391*(lumps-0.47)+0.271*(slab-0.47);
    var arch: f32 = bell((x-0.071-0.093*cos(t*5.0))*1.791);
    var curtainId: f32 = floor(x*8.0);
    var frost: f32 = hashCell(vec2i(vec2f(curtainId,113.0)));
    var point: f32 = sq(1.0-abs(2.0*fract(x*8.0)-1.0));
    var archZ: f32 = bell(cellAt(z-10.791+0.213*x,12.0)*2.197);
    roof = min(roof,6.711-(3.441+1.09*point*frost)*arch*archZ);
    var lobe: f32 = bell((x-1.153-0.219*sin(3.0*t))*4.731);
    var fall: f32 = 0.61+0.337*cos(t*2.0+0.37);
    var fluteId: f32 = floor(z*6.0);
    var luck: f32 = hashCell(vec2i(vec2f(fluteId,17.0)));
    var needle: f32 = sq(1.0-abs(2.0*fract(z*6.0)-1.0));
    roof -= (0.91+1.631*needle*luck)*lobe*fall*(1.0-smoothstep(-0.173,0.041,gap));
    // Along the lip, taper limestone pendants over uneven ledges.
    var row: f32 = 3.0*z+0.31*slab+0.27*fold;
    var rank: f32 = hashCell(vec2i(vec2f(37.0,cellAt(floor(row),36.0))));
    var pendant: f32 = max(0.0,1.0-length(vec2f(3.3*(gap+0.11),2.03*(fract(row)-0.5))));
    roof -= (1.63+1.473*rank)*pendant*pendant+0.247*seamRock*rawLip;
    // Drip curtains grow under cross joints on either side of the split.
    var blade: f32 = 6.0*x+0.319*fold+0.531*seamRock+0.43*slab;
    var rootId: f32 = hashCell(vec2i(vec2f(floor(blade),71.0)));
    var wick: f32 = abs(fract(blade)*2.0-1.0);
    var tipDrop: f32 = 0.823*(1.0-sqrt(wick))*(0.19+0.939*rootId);
    var hold: f32 = 1.131*smoothstep(0.11,0.63,abs(x-0.247));
    var bridgeZ: f32 = cellAt(z+0.191*slab-0.317*x-0.167*x*x,6.0);
    var throat: f32 = bell(bridgeZ*(2.777+1.37*rootId));
    var apronZ: f32 = 1.0-smoothstep(0.1,0.931,abs(bridgeZ));
    var coping: f32 = 4.481-0.79*hold-0.191*grit-0.991*(fold-0.53)-1.117*tipDrop+0.119*sin(17.31*x);
    roof = min(roof,mix(7.109,coping,throat*(0.719+0.281*apronZ)));
    // Let the tip approach the lower clearance asymptotically. A hard
    // clamp cuts the whole curtain flat at the same elevation.
    var ridge: f32 = 8.0*x+0.71*fold+0.19*sin(4.31*x+3.0*t);
    var dripLine: f32 = 7.0*z+0.53*slab+0.281*ebb;
    var distanceTip: f32 = length(fract(vec2f(ridge,dripLine))-vec2f(0.5));
    var taper: f32 = 1.0-smoothstep(0.0,0.511,distanceTip);
    var rise: f32 = max(0.0,3.041-roof);
    var upperBed: f32 = smoothstep(0.0,0.631,rise);
    var baseDrop: f32 = 2.417+0.257*curtain+0.189*slab-0.231*taper;
    roof = mix(roof,baseDrop+(3.041-baseDrop)*exp(-1.319*rise),upperBed);
    var spikeId: f32 = floor(z*1.5);
    var k: f32 = hashCell(vec2i(vec2f(73.0,spikeId)));
    var spire: f32 = length(vec2f(x+1.167+0.083*sin(t*2.0),0.667*(fract(z*1.5)-0.5)));
    var knob: f32 = max(0.0,1.0-4.717*spire);
    bed += sq(knob)*k*0.217;
    bed += (0.033*(rawLip-0.5)+0.087*abs(lumps-0.47)+0.037*(grit-0.5))*strand;
    if (bed>0.541) { bed = 0.541+0.357*(1.0-exp(-2.79*(bed-0.541))); }
    bed += pow(knob,1.17)*(0.441+0.559*k)*(1.039+0.213*grit);
    return vec4f(-clamp(wall,1.113,4.121),bed,-max(2.179,roof),clamp(left,-3.611,-1.117));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
