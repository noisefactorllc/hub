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

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn oval(p: vec2f, c: vec2f, r: vec2f, a: f32) -> f32 {
    return (length(turn(p-c,a)/r)-1.0)*min(r.x,r.y);
}
fn stroke(p: vec2f, a: vec2f, b: vec2f, r: f32, s: f32) -> f32 {
    var v: vec2f = b-a;
    var u: f32 = sat(dot(p-a,v)/max(0.01,dot(v,v)));
    return length((p-a)-v*u)-mix(r,s,u);
}
fn blend(a: f32, b: f32, r: f32) -> f32 {
    return min(a,b)-0.25*r*sq(sat(1.0-abs(a-b)/r));
}
// A charcoal and iron oxide drawing in local wall coordinates.
// The pigment never moves within the calcite.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel*vec2f(1100.0/896.0,540.0/448.0);
    var sponge: f32 = fbm(p*0.079);
    var scuff: f32 = noise2(0.67*p);
    var fleck: f32 = noise2(p*1.37);
    p += vec2f(sponge-0.5,noise2(p*0.041)-0.5)*11.71+vec2f(scuff-0.5,fleck-0.5)*3.1;
    var torso: f32 = oval(p,vec2f(537.0,301.0),vec2f(219.0,96.0),-0.071);
    var hip: f32 = oval(p,vec2f(349.0,268.0),vec2f(111.0,71.0),0.431);
    var rump: f32 = oval(p,vec2f(298.0,311.0),vec2f(83.0,73.0),0.793);
    var shoulder: f32 = oval(p,vec2f(674.0,292.0),vec2f(108.0,103.0),0.71);
    var d: f32 = blend(torso,hip,39.0);
    d = blend(d,rump,31.0);
    d = blend(d,shoulder,33.0);
    var poll: f32 = stroke(p,vec2f(726.0,222.0),vec2f(895.0,128.0),74.0,51.0);
    var throat: f32 = stroke(p,vec2f(721.0,289.0),vec2f(820.0,166.0),62.0,69.0);
    d = blend(d,min(throat,poll),63.0);
    var jaw: f32 = oval(p,vec2f(902.0,142.0),vec2f(71.0,53.0),-0.47);
    var nose: f32 = stroke(p,vec2f(934.0,134.0),vec2f(1031.0,206.0),42.0,28.0);
    var lip: f32 = stroke(p,vec2f(977.0,194.0),vec2f(1022.0,228.0),13.0,11.0);
    d = blend(d,blend(jaw,nose,13.0),19.0);
    d = min(d,lip);
    var ear: f32 = stroke(p,vec2f(899.0,94.0),vec2f(918.0,47.0),13.0,1.0);
    ear = min(ear,stroke(p,vec2f(882.0,96.0),vec2f(861.0,39.0),13.0,1.0));
    d = min(d,ear);
    var fore: f32 = stroke(p,vec2f(706.0,356.0),vec2f(838.0,389.0),36.0,14.0);
    fore = min(fore,stroke(p,vec2f(839.0,389.0),vec2f(953.0,505.0),13.0,4.0));
    fore = min(fore,stroke(p,vec2f(933.0,481.0),vec2f(964.0,512.0),9.0,3.0));
    var rear: f32 = stroke(p,vec2f(311.0,321.0),vec2f(241.0,386.0),53.0,21.0);
    rear = min(rear,stroke(p,vec2f(241.0,387.0),vec2f(169.0,414.0),19.0,11.0));
    rear = min(rear,stroke(p,vec2f(171.0,413.0),vec2f(97.0,514.0),11.0,3.0));
    d = blend(d,min(fore,rear),21.0);
    var farFore: f32 = stroke(p,vec2f(719.0,364.0),vec2f(851.0,349.0),21.0,11.0);
    farFore = min(farFore,stroke(p,vec2f(851.0,349.0),vec2f(977.0,469.0),12.0,3.0));
    var farRear: f32 = stroke(p,vec2f(287.0,331.0),vec2f(144.0,379.0),31.0,12.0);
    farRear = min(farRear,stroke(p,vec2f(144.0,379.0),vec2f(41.0,459.0),13.0,4.0));
    var distant: f32 = min(farFore,farRear);
    var maneX: f32 = sat((899.0-p.x)/441.0);
    var maneY: f32 = 90.0+159.0*sq(maneX)-18.0*sin(maneX*3.91);
    var wave: f32 = 9.0*sin(0.034*p.x+0.19*p.y)+3.71*sin(p.x*0.057);
    var mane: f32 = abs(p.y-maneY+wave)-59.0*pow(max(0.0,sin(maneX*3.14159)),0.61);
    var tailX: f32 = sat((263.0-p.x)/239.0);
    var tailY: f32 = 231.0+141.0*tailX-19.0*sin(tailX*3.91);
    var tail: f32 = abs(p.y-tailY+wave)-47.0*pow(max(0.0,sin(tailX*3.14159)),0.59);
    var flow: f32 = maneY;
    if (p.x<359.0) { flow = tailY; }
    var fibres: f32 = noise2(vec2f(p.x*0.021,(p.y-flow+0.27*wave)*0.163));
    var brush: f32 = smoothstep(0.281,0.781,fibres+0.171*scuff);
    var hair: f32 = smoothstep(-2.0,9.0,-min(mane,tail))*brush;
    var ground: f32 = 1.0-smoothstep(-2.0,3.0,d);
    var h: f32 = 0.63+0.591*sponge+0.21*scuff;
    var red: f32 = smoothstep(0.031,0.511,(371.0-p.y)*0.0041+0.91*(sponge-0.461));
    red = max(red,0.471*bell((p.x-317.0)*0.011));
    var stain: f32 = ground*(0.079+red*0.87)*h;
    var drag: f32 = noise2(vec2f(p.x*0.097,p.y*0.19));
    var edge: f32 = bell((d+3.1*drag)/(2.31+7.91*sponge));
    var dark: f32 = max(edge*sat(0.39+0.63*sponge),hair);
    dark = max(dark,(1.0-smoothstep(0.0,3.1,distant))*(1.0-ground)*0.791);
    dark = max(dark,ground*smoothstep(349.0,443.0,p.y));
    var temple: f32 = stroke(p,vec2f(923.0,126.0),vec2f(951.0,122.0),6.0,2.0);
    var eye: f32 = oval(p,vec2f(937.0,127.0),vec2f(11.0,7.0),0.19);
    var nostril: f32 = oval(p,vec2f(1037.0,203.0),vec2f(9.0,14.0),0.49);
    var mark: f32 = min(min(temple,eye),nostril);
    mark = min(mark,stroke(p,vec2f(918.0,141.0),vec2f(952.0,158.0),6.0,1.0));
    mark = min(mark,stroke(p,vec2f(956.0,181.0),vec2f(1029.0,224.0),1.0,5.0));
    mark = min(mark,stroke(p,vec2f(857.0,133.0),vec2f(817.0,174.0),6.0,2.0));
    mark = min(mark,stroke(p,vec2f(343.0,349.0),vec2f(403.0,288.0),6.0,1.0));
    var sweep: f32 = stroke(p,vec2f(737.0,273.0),vec2f(784.0,189.0),1.0,4.0);
    sweep = min(sweep,stroke(p,vec2f(404.0,216.0),vec2f(487.0,205.0),2.0,5.0));
    sweep = min(sweep,stroke(p,vec2f(285.0,291.0),vec2f(262.0,322.0),7.7,1.0));
    sweep = min(sweep,stroke(p,vec2f(704.0,307.0),vec2f(687.0,349.0),1.0,4.0));
    dark = max(dark,0.691*(1.0-smoothstep(-2.0,1.0,sweep)));
    var pigment: f32 = max(max(1.0-smoothstep(-3.0,2.0,mark),dark),1.0-smoothstep(-7.0,1.0,ear));
    var worn: f32 = smoothstep(0.171,0.531,0.43*fleck+0.511*scuff+0.271*sponge);
    return vec4f(stain*worn,pigment*worn,ground*worn,1.0)*uniforms.ochre;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
