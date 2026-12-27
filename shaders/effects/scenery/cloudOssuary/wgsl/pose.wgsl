// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    breath: f32,
    curl: f32,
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

fn spine(z: f32) -> f32 {
    return 0.213*z+0.197*sin(0.493*z)+0.276*smoothstep(4.0,8.0,z)+10.63*smoothstep(11.0,26.0,z);
}
fn scaleAt(z: f32) -> f32 {
    return 1.0-0.842*smoothstep(11.0,27.0,z);
}
fn crest(z: f32) -> f32 {
    return 0.251*sin(z*0.631)+0.049*z+1.137*smoothstep(16.0,22.0,z)-1.31*smoothstep(22.0,26.3,z);
}

// Endpoints of a continuous horn, with short avulsed ribs to starboard.
fn joint(z: f32, side: f32, seed: f32, u: f32, row: f32) -> vec4f {
    var sweep: f32 = 1.391+0.397*seed;
    var reach: f32 = 2.351+0.321*seed+0.31*sin(row+uniforms.breath*2.4);
    var lengthScale: f32 = 0.821+0.177*seed+0.117*sin(row*4.311);
    if (side>0.0) { lengthScale = mix(0.147+0.191*seed,0.589,smoothstep(0.703,0.949,seed)*smoothstep(0.0,2.0,row)); }
    var v: f32 = u*lengthScale;
    var angle: f32 = v*sweep+0.43*uniforms.curl*v*v-0.53;
    var span: f32 = 1.429+reach*(cos(angle)-0.862);
    var y: f32 = crest(z)+0.213+0.931*reach*(0.498+sin(angle));
    var r: f32 = (0.129+0.087*seed)*pow(max(0.0,1.0-v),0.831)+0.231*exp(-v*5.73);
    r *= mix(1.0,0.191,smoothstep(0.69,1.0,u));
    r *= 0.923+0.109*noise2(vec2f(v*11.3,row));
    if (side>0.0) { r *= (0.633+0.153*seed);
        span += (0.653*seed-0.489-0.721*(1.0-smoothstep(0.0,1.0,row)))*smoothstep(0.23,1.0,u);
        y -= 0.139*seed*u*u;
        y += u*0.169*cos(5.311*row)-0.113*u; }
    var flex: f32 = 0.061*sin(8.9*v+row)+0.071*cos(2.9*row);
    var size: f32 = scaleAt(z);
    return vec4f(spine(z)+side*(span+flex)*size,mix(crest(z),y,size),z+(0.54*v+0.117*seed+0.297*v*cos(1.61*row))*size,max(0.009,r*size));
}

fn draw(pixel: vec2f) -> vec4f {
    var idx: f32 = floor(pixel.y);
    var row: f32 = floor(idx/26.0);
    var left: f32 = 18.0-3.0*step(5.0,row);
    var j: f32 = idx-26.0*row;
    var g: f32 = row*2.0;
    var steps: f32 = left-4.0;
    if (j>=left) {
        g += 1.0;
        j -= left;
        steps = 22.0-left;
    }
    var seed: f32 = hashCell(vec2i(vec2f(g,17.0)));
    var side: f32 = 4.0*fract(g*0.5)-1.0;
    var z: f32 = 2.51+row*1.687+0.107*sin(1.92*row);
    var a: vec4f = joint(z,side,seed,j/steps,row);
    var b: vec4f = joint(z,side,seed,(j+1.0)/steps,row);
    if (j==steps) {
        a = vec4f(spine(z)+side*0.267*scaleAt(z),crest(z)-0.063*scaleAt(z),z,0.159*scaleAt(z));
        b = joint(z,side,seed,0.0,row);
        b.y = crest(z)+0.081*scaleAt(z);
        b.w *= 0.861;
    }
    if (j>steps) {
        var r: f32 = hashCell(vec2i(vec2f(g,j)));
        var u: f32 = (2.0+2.0*(j-steps-1.0))/9.0;
        if (side>0.0) { u = 0.631+0.079*r+0.107*(j-steps-1.0); }
        a = joint(z,side,seed,u,row);
        var k: vec4f = joint(z,side,seed,u+0.083,row);
        var da: vec3f = normalize(k.xyz-a.xyz);
        var hook: f32 = (0.139+r*0.429)*scaleAt(z);
        var delta: vec3f = da*(hook*0.813)+vec3f(-side*(0.113+0.231*r),0.077,hook*(1.461*r-0.737));
        if (side<0.0) { delta = da*(0.97*hook)+vec3f(-0.231*hook,0.169*hook,0.419*hook); }
        b = vec4f(a.xyz+delta,0.009);
        a.w *= 0.53;
        if (side>0.0) {
            var shard: f32 = hashCell(vec2i(vec2f(g*7.11,j)));
            var splinter: vec3f = da*(0.169+0.199*shard);
            splinter += vec3f(-0.139*shard+0.015*r,0.051*(seed-0.471),0.069*(j-steps-2.0));
            b = vec4f(a.xyz+splinter*scaleAt(z),0.004+0.005*r);
        }
    }
    // The distant end lifts clear of the clouds. Give it an underside,
    // with vertebrae that narrow and overlap as the path turns away.
    if (j==steps+3.0 && side>0.0 && row>=5.0) {
        var end: f32 = 2.51+(row+1.0)*1.687+0.107*sin(1.92*(row+1.0));
        a = vec4f(spine(z),crest(z)-0.237*scaleAt(z),z,0.363*scaleAt(z));
        b = vec4f(spine(end),crest(end)-0.183*scaleAt(end),end,0.291*scaleAt(end));
    }
    if (j==steps+3.0 && side<0.0 && row>6.0) {
        var mid: f32 = z+0.84;
        a = vec4f(spine(mid),crest(mid),mid,0.361*scaleAt(mid));
        b = joint(mid,side,seed,0.37,row);
    }
    var len: f32 = max(0.00001,length(b.xyz-a.xyz));
    var axis: vec3f = (b.xyz-a.xyz)/len;
    b.w = clamp(b.w,a.w-0.78*len,a.w+0.78*len);
    if (pixel.x<1.0) { return a; }
    if (pixel.x<2.0) { return b; }
    // The sign reserves a shared endcap for its adjacent segment.
    if (pixel.x<3.0) {
        var signedLength: f32 = len;
        if (j<steps-1.0 && (a.w-b.w)<0.77998*len) { signedLength = -len; }
        return vec4f(axis,signedLength);
    }
    // Carry arc length across the joins for fiber-aligned striations.
    var arc: f32 = 0.0;
    if (j<steps) {
        for (var h: i32 = 0; h<14; h++) {
            if (f32(h)>=j) { break; }
            var l: vec4f = joint(z,side,seed,f32(h)/steps,row);
            var r: vec4f = joint(z,side,seed,(f32(h)+1.0)/steps,row);
            arc += length(l.xyz-r.xyz);
        }
    }
    return vec4f((a.w-b.w)/len,seed,arc,step(steps,j));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
