// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    surf: f32,
    sheen: f32,
    twilight: f32,
    incandescence: f32,
    steam: f32,
    ejecta: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }
fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cycle(s: f32) -> f32 { return 24.0*fract(s/24.0+0.5)-12.0; }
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
fn weather(p: vec2f, size: f32) -> f32 {
    var k: vec2f = vec2f(size);
    var u: vec2f = p*(size/24.0);
    return tile(u,k)*0.549+tile(u*2.0,k*2.0)*0.271+tile(u*4.0,k*4.0)*0.131+tile(u*8.0,k*8.0)*0.049;
}
fn coastline(z: f32) -> f32 {
    var a: f32 = cp(z);
    return 2.237+2.291*cos(2.0*a-4.189)+0.319*sin(7.0*a+1.73)+0.139*cos(a*19.0+0.71);
}

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(384.0,0.0))/40.0;
    var t: f32 = wave();
    var x: f32 = p.x;
    var z: f32 = p.y;
    var grit: f32 = weather(p,53.0);
    var buckle: f32 = weather(p,11.0);
    var rock: f32 = weather(p,27.0);
    var edge: f32 = coastline(z)-x+0.671*(buckle-0.511)+0.461*(rock-0.51);
    // The brittle shoreline sheds chunks on the ocean side. The
    // broken foot slopes into the surf below the steep upper scarp.
    var apron: f32 = (0.11+0.39*buckle)*smoothstep(0.217,0.611,grit);
    var cliff: f32 = edge+0.267*(grit-0.491)+0.127*(rock-0.53);
    var shore: f32 = 0.57*smoothstep(-0.541-apron,0.191,cliff)+0.43*smoothstep(-0.17,0.21,cliff);
    var drop: f32 = smoothstep(-0.73,0.09,edge+0.071*(grit-0.471));
    var tube: f32 = 0.0;
    var axis: f32 = 0.0;
    var inside: f32 = 100.0;
    for (var i: i32 = 0; i < 4; i++) {
        var side: f32 = f32(i);
        var cluster: f32 = floor(side*0.5);
        var alt: f32 = fract(side*0.5)*2.0;
        var base: f32 = 4.211+cluster*12.0+alt*4.211;
        var offset: f32 = 0.591*sin(x*1.331+side*3.21)+0.137*sin(x*2.971+1.3)+0.63*(rock-0.5)+0.147*(grit-0.5);
        var dz: f32 = cycle(z-base+x*(0.773-alt*0.211)+offset);
        var width: f32 = 0.39+0.617*buckle+0.213*cos(x*2.171+3.19*side)+0.071*sin(t*2.0+side);
        var across: f32 = abs(dz)/max(0.13,width);
        if (across < inside) {
            inside = across;
            axis = dz;
            tube = x+0.373*side;
        }
    }
    var u: f32 = sat(inside);
    var river: f32 = 1.0-smoothstep(0.71,1.07,inside+1.211*(grit-0.5)+0.37*(rock-0.49));
    var path: f32 = tube+(1.0-drop)*1.77;
    var run: f32 = 2.0*fract(uniforms.time);
    var shear: f32 = 0.237*sin(1.731*path+3.71*axis-t*3.0);
    var advect: vec2f = vec2f(1.137*path-run+0.111*u+shear,axis*5.91+0.49*buckle+0.21*grit+0.473*sin(1.31*x+0.91*axis-2.0*t));
    var raft: f32 = tile(advect,vec2f(2.0,31.0));
    var streak: f32 = tile(advect*vec2f(3.0,3.7),vec2f(6.0,127.0));
    var flame: f32 = tile(advect*vec2f(7.0,11.7),vec2f(14.0,371.0));
    var swirl: f32 = tile(p*0.625+vec2f(0.731*buckle,0.131*rock),vec2f(15.0));
    // Cold lobes twist round the slower heart of each flow.
    var cell: vec2f = vec2f((p.x+0.73)/2.61,p.y/3.0+0.411);
    var curl: vec2f = fract(cell)-vec2f(0.5);
    var pol: f32 = sin(floor(cell.x)*7.933+floor(cell.y)*3.14159265);
    var spin: f32 = (1.0-smoothstep(0.04,0.49,length(curl)))*(2.673+0.871*pol);
    var ca: f32 = cos(spin);
    var sa: f32 = sin(spin);
    var v: vec2f = (vec2f(ca*curl.x-sa*curl.y,sa*curl.x+ca*curl.y)-curl)*vec2f(2.61,3.0);
    var bent: vec2f = p+v;
    var rope: f32 = 4.73*bent.x+cp(bent.y)*51.0+6.33*swirl+1.79*buckle+0.871*rock;
    var phase: f32 = rope+0.393*sin(1.713*x+3.0*rock);
    var fold: f32 = sqrt(0.0001+abs(sin(phase)));
    var seam: f32 = bell(6.17*sin(phase))*smoothstep(0.42,0.677,buckle*0.581+grit*0.627);
    var fissure: f32 = sat(1.0-fold*1.711);
    var body: f32 = 1.571+0.071*max(0.0,-x)+0.79*(buckle-0.491)+0.37*(rock-0.439)+0.061*(grit-0.5);
    var y: f32 = body+(0.091+0.047*swirl)*(fold-0.51)+0.0067*sin(phase*6.0+rock*2.731);
    y += 0.057*(grit-0.517)+0.117*(rock-0.437);
    var flow: f32 = 1.567+0.083*max(-x,0.0)+0.141*(buckle-0.5)+0.071*(raft+streak-0.89);
    var bank: f32 = 1.0-smoothstep(0.93,1.731,inside);
    y = mix(y,flow+0.049*u*u,bank*(0.47+0.531*river));
    y = mix(-1.07,y,mix(shore,drop,river));
    var molten: f32 = smoothstep(0.211,0.69,0.39*raft+0.41*streak+0.29*flame+0.131*(1.0-u));
    var veins: f32 = fissure*(0.37+0.57*bank)*smoothstep(0.25,0.611,grit);
    var broken: f32 = smoothstep(0.331,0.591,raft*0.61+streak*0.39+0.089*(1.0-drop));
    var ribbon: f32 = bell((broken-0.63)*6.71);
    var heat: f32 = 0.061+(0.241+0.617*molten)*broken+0.317*ribbon+0.21*(1.0-shore);
    var crack: f32 = smoothstep(0.01,0.57,drop)*bell((inside-1.11+0.21*grit)*17.1)*0.461;
    var threads: f32 = (1.0-smoothstep(0.071,0.271,abs(streak-0.43)))*flame;
    var rafts: f32 = tile(vec2f(1.5*advect.x+0.731*buckle+0.213*grit,advect.y*1.121+1.131*raft+0.491*shear+0.273*rock),vec2f(3.0,43.0));
    var skin: f32 = smoothstep(0.491,0.813,0.571*rafts+0.353*raft+0.191*streak+0.173*grit);
    var shell: f32 = skin*smoothstep(0.291,0.973,drop)*river;
    var baked: f32 = 1.0-0.973*sq(shell);
    y += 0.031*shell;
    var warmth: f32 = max(max(veins,crack),river*(0.063+0.87*heat+0.367*threads)*baked);
    warmth += 0.099*seam*(1.0-river)*smoothstep(0.21,0.731,swirl);
    return vec4f(y,warmth*max(smoothstep(-0.019,0.443,edge),river),edge,river);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
