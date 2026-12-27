// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    blossom: f32,
    sunbeams: f32,
    breeze: f32,
    moss: f32,
    petals: f32,
    drift: f32,
    warmth: f32,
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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.

// A sprig in local coordinates. Each whorl has its own orientation,
// keel, folded wings and raised standard, with tighter buds at the tip.
// Store premultiplied coverage so the finest edges can be filtered.
fn raceme(pos: vec2f, seed: f32) -> vec4f {
    var u: f32 = pos.y;
    var axis: f32 = 0.013*sin((5.1+0.23*seed)*u+seed)+(0.007+0.019*fract(seed*0.41))*sin(4.1*u+seed*5.71);
    var p: vec2f = vec2f(pos.x-axis*smoothstep(0.0,0.137,u),pos.y);
    var s: f32 = 1.0-smoothstep(0.0017,0.006,abs(p.x));
    var best: vec4f = vec4f(vec3f(0.046,0.029,0.011),1.0)*s*(1.0-smoothstep(0.89,0.95,u));
    var h: f32 = -1.4;
    var tier: f32 = floor((u-0.069)/0.01439+0.5);
    for (var j: i32 = -5; j < 6; j++) {
        var idx: f32 = tier+f32(j);
        if (idx<1.0 || idx>61.0) { continue; }
        var a: f32 = hashCell(vec2i(vec2f(idx,seed)));
        var b: f32 = hashCell(vec2i(vec2f(idx+131.0,seed)));
        var ang: f32 = 2.4*idx+seed*1.7+0.41*b;
        var y: f32 = 0.069+idx*0.01439+0.014*(a-0.5);
        var mass: f32 = (1.0-0.97*pow(y,1.237+0.671*fract(0.317*seed)))*smoothstep(0.012,0.165,y);
        var x: f32 = (0.049+0.045*a)*mass*cos(ang);
        var r: f32 = (0.010+0.027*mass)*(0.87+0.39*b);
        var stalk: vec2f = vec2f(x,0.029);
        var foot: vec2f = p-vec2f(0.0,y-0.029);
        var nearStalk: f32 = length(foot-stalk*sat(dot(foot,stalk)/dot(stalk,stalk)));
        var branch: f32 = (1.0-smoothstep(0.0003,0.0027,nearStalk))*(1.0-best.w);
        best += vec4f(0.051,0.043,0.012,1.0)*branch;
        var q: vec2f = (p-vec2f(x,y))/r;
        q.x /= 0.49+0.58*abs(sin(ang));
        if (dot(q,q)>2.37) { continue; }
        var v: vec2f = turn(q,0.973*cos(ang)+1.19*(b-0.5));
        var cup: f32 = v.y+0.31-0.17*sq(v.x);
        cup -= 0.33*exp(-19.0*sq(v.x));
        var broad: f32 = length(vec2f(v.x*(1.0+0.32*y),1.931*cup));
        var wing: f32 = length(vec2f((abs(v.x)-0.317+0.217*v.y)*2.37,1.91*(v.y-0.19)));
        var keel: f32 = length(vec2f(3.41*v.x,1.63*(v.y-0.47)));
        var shape: f32 = min(min(wing,keel),broad);
        if (shape>1.081) { continue; }
        var depth: f32 = 0.71*sin(ang)+0.47*(1.0-shape)+0.33*b-0.069*v.y;
        if (depth<=h) { continue; }
        var lip: f32 = smoothstep(0.77,1.0,shape);
        var crease: f32 = 0.19*exp(-9.1*abs(wing-1.0))+0.09*exp(-11.3*abs(keel-1.0));
        var light: f32 = max(0.11,0.71+0.31*v.x-0.31*v.y-crease+0.58*lip);
        var veins: f32 = 0.019*cos(31.0*v.x/(1.31+abs(v.y)));
        var throat: f32 = exp(-31.0*dot(v,v));
        light *= 0.83+0.34*smoothstep(-0.11,0.25,-v.y);
        light += 0.22*smoothstep(0.53,0.97,1.0-abs(wing-0.473))*step(wing,broad);
        var petalsLit: vec3f = mix(vec3f(0.101,0.042,0.127),vec3f(0.45,0.337,0.421),sat(0.19+0.57*a+0.23*cup));
        petalsLit *= (light+veins)*(0.697+0.41*b+0.38*depth);
        petalsLit += vec3f(0.337,0.201,0.079)*throat*step(0.69,b);
        petalsLit += vec3f(0.027,0.019,0.032)*sq(lip)*(0.23+0.77*b);
        var alpha: f32 = 1.0-smoothstep(0.907,1.079,shape);
        best = vec4f(petalsLit,1.0)*alpha+best*(1.0-alpha);
        h = depth;
    }
    return best*(1.0-smoothstep(0.127,0.138,abs(pos.x)));
}

// Odd-pinnate leaf with a raised midrib and serrated leaflets.
// Assemble the fan from branches with different roll and foreshortening.
fn leaflet(p: vec2f, seed: f32) -> vec4f {
    var x: f32 = p.x+0.041*sin(4.31*p.y+seed);
    var side: f32 = 2.0*step(0.0,x)-1.0;
    var rib: f32 = abs(x)*1.071;
    var stem: f32 = (1.0-smoothstep(0.002,0.007,rib))*(1.0-smoothstep(0.81,0.843,p.y));
    var col: vec4f = vec4f(0.109,0.079,0.021,1.0)*stem;
    var coord: f32 = p.y-0.531*rib;
    var j: f32 = clamp(floor(7.1*coord),0.0,5.0);
    var a: f32 = hashCell(vec2i(vec2f(j+side*7.0,seed)));
    var span: f32 = 0.27+0.063*a-0.029*j;
    var f: f32 = (rib-0.003)/span;
    var v: f32 = coord-(j+0.711)*0.14+0.027*sin(f*3.1+seed+j*0.53);
    if (p.y>0.771 && rib<0.063) { v=x; f=(p.y-0.747)*4.13; }
    var vein: f32 = abs(v);
    var d: f32 = vein-0.053*sqrt(sat(f*(1.0-f)*4.0))*(1.297-0.71*f+0.047*sin(f*71.0));
    d = max(d,max(-f,f-1.0)*0.17);
    var coverage: f32 = 1.0-smoothstep(-0.004,0.004,d);
    var gloss: f32 = sq(sat(0.53+0.44*sin(7.1*f+seed)+7.51*v));
    var ridges: f32 = 0.81+0.117*sin(47.0*f-vein*89.0)+0.51*exp(-511.0*vein);
    var c: vec3f = mix(vec3f(0.017,0.027,0.007),vec3f(0.139,0.171,0.026),a);
    c *= ridges*(0.57+0.71*f+0.97*gloss);
    c += vec3f(0.271,0.263,0.057)*exp(-243.0*abs(d))*a;
    return mix(col,vec4f(c,1.0),coverage);
}

// Small leaf sprays on a rounded, lobed crown. Let the lip dissolve
// into separate leaves, with cooler light down in the interior.
fn shrub(p: vec2f) -> vec4f {
    var st: vec2f = vec2f(p.x,p.y-0.41);
    var d: f32 = dot(st,st);
    var crown: f32 = 0.43-0.83*d;
    var limit: f32 = 0.369+0.141*noise2(st*11.7)-length(st);
    var lobe: f32 = noise2(st*8.0)+0.73*noise2(st*14.3);
    var rim: f32 = smoothstep(-0.037,0.043,limit);
    var weight: f32 = sat(0.16+0.37*st.x+0.43*st.y+crown);
    var base: vec3f = vec3f(0.009,0.014,0.004)*weight;
    var color: vec4f = vec4f(base,1.0)*rim;
    for (var j: i32 = 0; j<3; j++) {
        var k: f32 = f32(j);
        var grid: vec2f = turn(p,1.13*k+0.291)*vec2f(37.0+3.11*k,31.0+0.97*k)+vec2f(43.7*k,7.19*k);
        grid += vec2f(2.37*lobe+0.93*sin(grid.y),1.67*lobe+0.81*cos(grid.x));
        var cell: vec2f = floor(grid);
        var a: f32 = hashCell(vec2i(cell));
        var b: f32 = hashCell(vec2i(cell+vec2f(71.0,10.0)));
        var q: vec2f = turn(fract(grid)-vec2f(0.5)-0.29*vec2f(a-0.5,b-0.5),3.11*b+0.79*st.x+0.391*k);
        var form: f32 = abs(q.y+0.417*sq(q.x))-0.217*(1.0-4.0*sq(q.x));
        var blade: f32 = 1.0-smoothstep(-0.09,0.089,form);
        var facing: f32 = sat((0.39*st.x+st.y)*0.79+0.73*lobe-0.43*a);
        var tint: vec3f = mix(vec3f(0.021,0.039,0.007),vec3f(0.23,0.249,0.031),sq(b));
        tint *= (0.37+1.41*facing)*(0.41+0.83*step(0.0,q.y)+0.29*exp(-23.0*abs(q.y)));
        tint += vec3f(0.271,0.209,0.053)*smoothstep(0.79,1.0,a)*facing;
        var alpha: f32 = blade*smoothstep(-0.027,0.061,limit+0.053*(b-0.5));
        color = mix(color,vec4f(tint,1.0),alpha);
    }
    return color;
}
fn draw(pixel: vec2f) -> vec4f {
    if (pixel.x<576.0) {
        var j: f32 = floor(pixel.x/96.0);
        return raceme(vec2f((pixel.x-j*96.0-48.0)/320.0,pixel.y/320.0),j+17.0);
    }
    var tile: vec2f = floor((pixel-vec2f(576.0,0.0))/vec2f(224.0,160.0));
    var q: vec2f = (pixel-vec2f(576.0,0.0)-tile*vec2f(224.0,160.0))/vec2f(224.0,160.0);
    var p: vec2f = vec2f(q.x-0.5,1.0-q.y);
    var seed: f32 = 11.0+tile.x*7.0+tile.y*13.0;
    var finalCol: vec4f = vec4f(0.0);
    if (tile.y>0.0 && tile.x>0.0) {
        for (var j: i32 = 0; j < 27; j++) {
            var a: f32 = hashCell(vec2i(vec2f(f32(j),11.0)));
            var b: f32 = hashCell(vec2i(vec2f(f32(j),37.0)));
            var u: f32 = p.y/(0.39+0.55*b);
            var tang: f32 = (a-0.5)*0.91;
            var x: f32 = p.x-0.14*(a-0.5)-tang*u*(1.01-0.33*u)-0.041*sin(4.19*u+b*19.0);
            var width: f32 = 0.011*(1.0-u);
            var fade: f32 = (1.0-smoothstep(width-0.003,width+0.003,abs(x)))*(1.0-smoothstep(0.89,1.0,u));
            var c: vec3f = mix(vec3f(0.011,0.021,0.003),vec3f(0.19,0.211,0.041),a);
            c *= (0.41+1.27*u+0.39*step(0.0,x))*b;
            finalCol = mix(finalCol,vec4f(c,1.0),fade);
        }
    } else if (tile.y>0.0) {
        finalCol = shrub(p);
    } else {
        for (var j: i32 = 0; j < 5; j++) {
            var b: f32 = hashCell(vec2i(vec2f(f32(j),seed)));
            var turnBy: f32 = (f32(j)-2.0)*0.337+0.27*(b-0.5);
            var size: f32 = (0.97-0.151*abs(f32(j)-2.0))*(0.83+0.16*b);
            var loc: vec2f = turn(p,turnBy)/size;
            if (loc.y<0.0 || loc.y>1.0 || abs(loc.x)>0.37) { continue; }
            var l: vec4f = leaflet(loc,seed+f32(j));
            l *= 1.0-smoothstep(0.439,0.499,abs(p.x));
            finalCol = vec4f(l.rgb*(0.439+0.89*b),l.w)+finalCol*(1.0-l.w);
        }
    }
    return finalCol*smoothstep(0.0,0.034,min(q.y,1.0-q.y))*(1.0-smoothstep(0.459,0.481,abs(p.x)));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
