// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    aurora: f32,
    biolum: f32,
    snow: f32,
    ripples: f32,
    stars: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;

fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn cell(p: vec2f) -> vec2i { return vec2i(floor(p*vec2f(71.0,83.0)+vec2f(4.0,3.0))); }
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

fn axisX(z: f32) -> f32 {
    var a: f32 = TAU*z/24.0;
    return 0.49*sin(a-0.74)-0.24*cos(2.0*a+0.29);
}
fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(cell(vec2f(i.x,y0))),hash21(cell(vec2f(i.x+1.0,y0))),u.x),
               mix(hash21(cell(vec2f(i.x,y1))),hash21(cell(vec2f(i.x+1.0,y1))),u.x),u.y);
}

// Elevation and distance along the fjord index the walls directly.
// Slabs overhang their talus. Subtract the hanging valleys before
// adding broken granite ribs and their smaller dislocated shelves.
fn chine(q: vec2f, n: f32) -> f32 {
    var h: f32 = abs(2.0*mappedNoise(q*vec2f(0.249,1.0)*n/24.0,n)-1.0);
    return sq(1.0-h);
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(320.0,0.0))*vec2f(0.0625,0.025);
    var side: f32 = sign(p.x);
    var y: f32 = abs(p.x);
    var a: f32 = p.y*TAU/24.0;
    var q: vec2f = vec2f(p.x+0.31*sin(2.0*a+0.4*p.x),p.y+0.164*p.x);
    var shoulder: f32 = mappedNoise(q*vec2f(0.16,0.125),3.0);
    var buttress: f32 = chine(q,6.0);
    var ridge: f32 = chine(q+vec2f(1.3*buttress,0.0),15.0);
    var horn: f32 = chine(q*vec2f(1.24,1.0),33.0);
    var scree: f32 = mappedNoise(vec2f(p.x*3.19+horn,p.y*3.0),72.0);
    var grain: f32 = mappedNoise(vec2f(p.x*9.27,p.y*8.0),192.0);
    var seam: f32 = abs(2.0*mappedNoise(vec2f(p.x*2.13+0.83*sin(a*4.0)+0.12*grain,p.y*0.5),12.0)-1.0);
    var split: f32 = (1.0-smoothstep(0.01,0.14,seam))*0.068;
    var incision: f32 = abs(sin(a+2.16*side));
    var trench: f32 = exp(-sq(incision*5.7));
    var toe: f32 = 5.75+0.84*sin(a+side)+0.47*cos(2.0*a+side);
    var bay: f32 = smoothstep(0.18,2.23,y);
    var shoulderX: f32 = smoothstep(5.27,13.81,y);
    var fjord: f32 = toe+bay*0.98+y*0.265+shoulderX*(0.61+1.41*shoulder);
    var joint: f32 = 0.32*smoothstep(0.07,0.29,abs(sin(1.72*p.x+0.41*sin(3.0*a)+scree*0.21)));
    var face: f32 = 3.09*shoulder-1.39-1.079*buttress-0.347*ridge-0.241*horn;
    var foot: f32 = smoothstep(0.0,1.54,y);
    var width: f32 = fjord+mix(0.43,1.0,foot)*face+0.316*trench+split;
    width += (scree-0.5)*0.139+(grain-0.5)*0.061+(joint-0.31)*0.23;
    var notch: f32 = 6.56+0.336*y+0.12*sin(0.86*y);
    var basin: f32 = smoothstep(0.09,1.24,y)*(1.0-smoothstep(1.72,3.14,y));
    var debris: f32 = sq(1.0-abs(2.0*mappedNoise(vec2f(p.x*0.697,p.y*1.25),30.0)-1.0));
    width -= (0.19+basin*0.39+0.67*debris)*(1.0-smoothstep(1.6,3.0,y));
    width = mix(width,notch+0.19*(scree-0.5)+0.21*horn,(1.0-smoothstep(0.092,0.37,incision))*0.82*(1.0-smoothstep(4.28,9.91,y)));
    var butt: f32 = abs(2.0*mappedNoise(vec2f(0.107*p.x+0.047*sin(a*4.0),1.25*p.y+0.21*p.x),30.0)-1.0);
    var ridgeX: f32 = 0.42*smoothstep(0.25,0.93,butt)+0.67*(1.0-smoothstep(0.095,0.37,butt));
    width += (ridgeX-0.36)*smoothstep(0.46,5.0,y);
    var lip: f32 = 1.0-smoothstep(0.054,0.27,incision);
    width += smoothstep(7.39,13.69,y)*(2.31+1.67*shoulder)+0.655*smoothstep(1.8,4.7,y);
    width = mix(width,7.69-side*axisX(p.y)+0.183*horn+0.256*scree+0.54*smoothstep(5.35,8.2,y),lip*smoothstep(3.01,4.83,y)*(1.0-smoothstep(6.2,8.03,y)));
    // Intersect foliation planes and throw alternating ledges forward.
    var plane: f32 = 3.0*a+0.233*p.x+0.14*sin(2.0*a+0.47*p.x);
    var slip: f32 = abs(fract((plane*3.0+1.16*side)/TAU+0.04*horn)-0.5);
    var slab: f32 = min(0.51,abs(fract(plane/TAU+0.047*ridge)-0.5)*1.22);
    var rail: f32 = y+0.42*cos(3.0*a)-0.19*sin(7.0*a-0.43*p.x);
    var shelf: f32 = fract(rail*0.69+0.05*grain);
    var seamY: f32 = smoothstep(0.46,0.64,shelf)-shelf;
    var schist: f32 = 1.38*slab+0.69*slip+0.371*seamY-0.632;
    width += schist*(0.37+0.82*smoothstep(0.0,2.4,y));
    width -= 0.39*smoothstep(2.81,5.1,y)+0.437*smoothstep(1.87,7.5,y);
    width += 0.92*smoothstep(3.54,7.1,y)*smoothstep(0.14,0.66,-side);
    var ribbon: f32 = 4.82+0.061*y+0.033*y*y;
    var eroded: f32 = ribbon+0.43+0.28*ridge-0.21*slip-0.97*smoothstep(5.83,7.18,y);
    var ravine: f32 = 1.0-smoothstep(0.111,0.363,incision);
    var gully: f32 = mix(width,eroded-side*axisX(p.y),ravine*(1.0-smoothstep(7.23,9.23,y)));
    width = max(gully,2.71-side*axisX(p.y));
    width += 14.0*smoothstep(13.61,20.0,y);
    return vec4f(axisX(p.y)+width*side,shoulder,incision,ridge);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
