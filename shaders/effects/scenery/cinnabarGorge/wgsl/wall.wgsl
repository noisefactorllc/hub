// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    sunbeam: f32,
    bounce: f32,
    strata: f32,
    dust: f32,
    shadows: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2Z(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hashCell(vec2i(vec2f(i.x,y0))),hashCell(vec2i(vec2f(i.x+1.0,y0))),u.x),
               mix(hashCell(vec2i(vec2f(i.x,y1))),hashCell(vec2i(vec2f(i.x+1.0,y1))),u.x),u.y);
}


fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var s: vec2f = vec2f(7.13,0.0);
    return 0.571*noise2Z(p,repY)+0.286*noise2Z(p*2.0+s,repY*2.0)+0.143*noise2Z(p*4.0+s*3.0,repY*4.0);
}
fn slotCenterX(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 1.313*sin(a)+0.347*cos(2.0*a+0.65)-0.483*sin(3.0*a-0.41)+0.169*cos(5.0*a+0.441);
}

// Hydraulic gouges meet at narrow ribs of more resistant sandstone.
fn flute(phase: f32, radius: f32) -> f32 {
    var w: f32 = sin(phase);
    return 2.0*(sqrt(w*w+radius*radius)-radius)-1.0;
}
fn bank(side: f32, y: f32, z: f32, a: f32, shift: f32) -> f32 {
    var base: f32 = mix(1.947,1.269,smoothstep(1.041,5.771,y))+0.58*smoothstep(6.71,9.451,y);
    var h: f32 = y+0.13*sin(a*4.0+shift)+0.169*cos(3.0*a+0.371*y);
    var wave: f32 = 0.37*h+3.0*a*side+shift;
    var v: f32 = 0.731*sin(0.739*h-2.0*a+shift)+0.531*sin(7.0*a+0.361*h);
    var ridge: f32 = flute(wave+0.531*v,0.087);
    var ledge: f32 = flute(0.731*h+2.0*a+0.73*shift+0.389*cos(wave),0.173);
    var scour: f32 = flute(1.871*h+side*2.0*a+0.47*ridge,0.18);
    var groove: f32 = fbm3Z(vec2f(0.449*h+2.79*shift,z*0.625+0.061*ledge),15.0);
    var beds: f32 = noise2Z(vec2f(14.21*h+2.71*ledge+0.23*shift,z*2.0),48.0);
    var scallop: f32 = 0.763*ridge+0.419*ledge+0.163*scour+0.437*(groove-0.521);
    var width: f32 = base+scallop+0.191*sin(5.0*a+0.41*y+shift);
    var inner: f32 = mix(0.791,0.273,smoothstep(1.741,5.61,y));
    width = max(inner,width)+0.047*(beds-0.51)*(0.39+uniforms.strata);
    return width;
}
// One column of the atlas describes both banks at a single elevation.
// A narrow notch in the upper gorge admits the midday shaft.
fn draw(pixel: vec2f) -> vec4f {
    var y: f32 = (pixel.x-0.5)/32.0-0.75;
    var z: f32 = (pixel.y-1.0)/48.0;
    var a: f32 = z*(TAU/PERIOD_Z);
    var shift: f32 = 0.671*sin(0.481*y+a+0.45)+0.419*cos(0.861*y-a*2.0+0.9);
    var lean: f32 = smoothstep(0.1,3.819,y)*shift;
    var sx: f32 = slotCenterX(z)+lean;
    var lo: f32 = sx-bank(-1.0,y,z,a,0.341);
    var hi: f32 = sx+bank(1.0,y,z,a,1.967);
    var slit: f32 = 0.681+0.371*sin(a*3.0+0.751)+0.227*cos(5.0*a+0.49*y);
    var crown: f32 = smoothstep(4.53,7.39,y);
    lo += 0.24*crown;
    hi -= 0.19*crown;
    var cx: f32 = (lo+hi)*0.5;
    var span: f32 = max(0.231,0.5*(hi-lo)-crown*(0.51-0.31*slit));
    var opening: f32 = bell(4.31*sin(a-1.331))*smoothstep(1.13,4.671,y);
    var center: f32 = mix(cx,1.381*sin(a)+0.381*cos(2.0*a)+0.691-0.11*y,opening);
    var w: f32 = mix(span,max(0.491,span),opening);
    // The river cut a deeper winding channel beneath a more direct
    // fracture. Seen from the trail this leaves a wedge of open sky.
    var aisle: f32 = smoothstep(-0.341,0.891,sin(a+0.147));
    var high: f32 = smoothstep(2.01,5.93,y)*aisle;
    var spine: f32 = 1.307+0.137*cos(4.0*a+0.69*y)+0.113*sin(2.0*a+0.29*y);
    var crest: f32 = smoothstep(4.81,7.25,y);
    var flank: f32 = sin(2.0*a+1.03);
    var bend: f32 = 0.389*sin(7.31*y+4.0*a)+0.431*cos(11.0*a-0.89*y);
    center = mix(center,spine,high);
    w = max(0.279,w-0.817*crest*(1.0-opening));
    w = mix(w,0.547+0.19*bend+0.19*flank*flank,0.711*high*crest);
    var mask: f32 = 1.0-smoothstep(0.23,0.59,abs(sin(a-1.31)));
    var targetX: f32 = 1.901*sin(a)+0.393-0.131*y;
    center = mix(center,targetX,mask*crest*0.79);
    var split: f32 = smoothstep(4.31,7.17,y)*(1.0-mask);
    center += split*(1.0-high)*(0.89*cos(a*4.0+0.77*y)+0.31*flank);
    var knot: f32 = smoothstep(0.031,0.27,cos(a-0.31));
    var throat: f32 = knot*(1.0-smoothstep(0.241,0.871,abs(sin(a-0.291))));
    var lip: f32 = smoothstep(3.17,5.33,y)*(1.0-smoothstep(5.33,7.37,y));
    center -= 1.131*throat*lip;
    w = mix(w,0.437+0.137*bend,throat*lip);
    // A spur projects into the narrowing throat. Height and curvature
    // also govern the shadow on the floor under its lip.
    var spur: f32 = smoothstep(2.039,3.57,y)*(1.0-smoothstep(3.81,5.11,y));
    var reach: f32 = 1.0-smoothstep(0.361,0.637,abs(sin(a-0.211)));
    var ceiling: f32 = 0.79+0.093*cos(9.0*a)+0.079*bend;
    var hiEdge: f32 = mix(center+w,min(center+w,ceiling),spur*reach);
    var land: f32 = center-w;
    var incised: f32 = 0.083*flute(9.0*a+0.27*y+0.119*cos(y*3.731),0.17);
    hiEdge += incised+0.111*flute(4.0*a-0.51*y+0.619,0.071);
    land -= 0.087*flute(10.0*a+0.91*y,0.231);
    var keyhole: f32 = bell(6.1*sin(a-1.231));
    var shade: f32 = smoothstep(3.79,6.67,y)*(1.0-smoothstep(6.89,8.2,y));
    var spineX: f32 = 1.149+0.113*sin(3.0*a+0.77*y);
    var axis: f32 = smoothstep(3.1,6.91,y)*smoothstep(0.01,0.531,sin(a-0.11));
    var spanX: f32 = 0.571+0.117*sin(2.0*a+1.691*y);
    land = mix(land,min(land,spineX-spanX),axis);
    hiEdge = mix(hiEdge,max(hiEdge,spineX+spanX),axis);
    var brow: f32 = 0.79*shade*keyhole;
    hiEdge = mix(hiEdge,min(hiEdge,1.217+0.119*sin(2.67*y+a)),brow);
    // The flash flood left a lower ledge on the inner bank. Its
    // undercut truncates the patch of direct light on the wash.
    var shelf: f32 = smoothstep(1.397,3.049,y)*(1.0-smoothstep(3.431,5.93,y));
    var collar: f32 = smoothstep(0.85,1.0,cos(a-1.683));
    var brink: f32 = 1.829+0.211*cos(7.0*a-0.671*y)+0.171*incised;
    land = mix(land,max(land,brink),0.31*collar*shelf);
    hiEdge = max(hiEdge,land+0.79*shelf*collar);
    var crack: f32 = smoothstep(3.3,5.9,y)*smoothstep(-0.67,0.373,sin(a-0.491));
    var tip: f32 = 1.33+0.113*cos(a*6.0+0.67*y);
    hiEdge = mix(hiEdge,max(hiEdge,tip+0.591),crack);
    land = mix(land,min(land,tip-0.63),crack);
    var crestLine: f32 = smoothstep(2.131,3.19,y)*(1.0-smoothstep(3.27,4.54,y));
    var headland: f32 = smoothstep(0.851,0.987,cos(a-2.117))*crestLine;
    var threshold: f32 = 1.131+0.231*cos(a*9.0+0.17*y)+0.031*bend;
    hiEdge = mix(hiEdge,min(hiEdge,threshold),headland);
    // Cut back the inside of the first bend. Secondary flutes
    // pick up skylight between the two outcrops downstream.
    var foot: f32 = 1.0-smoothstep(2.71,4.81,y);
    var elbow: f32 = smoothstep(0.829,0.993,cos(a-0.511));
    var scour: f32 = smoothstep(0.871,1.0,cos(a-1.201));
    land -= (0.537*elbow+0.671*scour)*(0.53+0.47*foot);
    var arch: f32 = smoothstep(0.941,0.998,cos(a-2.141));
    hiEdge -= 0.67*arch*foot*flute(2.31*a+0.39*y,0.13);
    var notch: f32 = smoothstep(1.93,4.63,y)*smoothstep(0.11,0.89,cos(a-2.693));
    var ridgeX: f32 = 0.719+0.17*sin(a*3.0+y*0.69);
    hiEdge = mix(hiEdge,max(hiEdge,ridgeX+0.31),notch);
    land = mix(land,min(land,ridgeX-0.411),notch);
    var fin: f32 = smoothstep(0.77,0.939,cos(a-1.149))*smoothstep(4.31,6.41,y);
    land += 0.193*fin;
    // Wind-cut cornice over the sunlit bank. The narrow gap
    // behind it keeps the solar footprint off the near path.
    var shell: f32 = smoothstep(0.71,0.931,cos(a-1.151))*smoothstep(3.91,5.79,y)*(1.0-smoothstep(6.01,7.03,y));
    var gouge: f32 = 1.049+0.273*cos(a*7.0-3.341)+0.061*bend;
    hiEdge = mix(hiEdge,min(hiEdge,gouge),shell);
    var reserve: f32 = 0.517+0.511*(1.0-smoothstep(1.76,2.31,y));
    var leftEdge: f32 = min(land,hiEdge-reserve);
    return vec4f(leftEdge,hiEdge,shift,slit);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
