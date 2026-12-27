// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunlight: f32,
    flowers: f32,
    wind: f32,
    clouds: f32,
    chop: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var townTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn aegeanView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = wave();
    return vec3f(0.791*(uniforms.travel-0.5)+0.121*sin(2.0*t),1.761+0.41*(uniforms.altitude-0.5)-0.17*(uniforms.approach-0.5),1.57*(uniforms.approach-0.5)-0.621);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
    // Follow the staircase below roof height. Above the ridge the
    // view can move freely out over the harbour and across the roofs.
    var highView: f32 = smoothstep(9.41,13.37,eye.y);
    var run: f32 = max(0.0,abs(eye.z)-1.41);
    var lengthLimit: f32 = mix(9.59,5.69,step(0.0,eye.z))+12.31*highView;
    eye.z = sign(eye.z)*(min(1.41,abs(eye.z))+run/(1.0+run/lengthLimit));
    var sideRun: f32 = max(0.0,abs(eye.x)-0.52);
    var halfLane: f32 = mix(0.16,0.18,step(0.0,eye.x))+15.32*highView;
    eye.x = sign(eye.x)*(min(0.52,abs(eye.x))+sideRun/(1.0+sideRun/halfLane));
    var rise: f32 = 0.146*max(0.0,-2.38-eye.z);
    eye.y = max(1.06+rise,eye.y);
    return eye;
}

fn trunk(id: f32, u: f32) -> vec3f {
    var root: f32 = 3.531+4.111*id;
    var z: f32 = root+0.113*sin(17.0*u+id)+0.391*u*u;
    var x: f32 = 1.077-0.171*u-0.11*cos(11.47*u+id);
    return vec3f(x,3.191*u-0.391-0.47*id,z);
}

fn branch(layer: f32, u: f32) -> vec3f {
    var t: f32 = wave();
    var id: f32 = max(0.0,floor(layer/8.0)-2.0);
    var az: f32 = layer*2.399+0.371*cos(t+layer*7.3);
    var h: f32 = 0.69+0.271*hashCell(vec2i(vec2f(layer,73.0)));
    var a: vec3f = trunk(id,h);
    var b: vec3f = vec3f(1.09+0.17*sin(az),2.831+0.43*sin(1.71*layer)-0.471*id,3.491+1.511*cos(az)+4.111*id);
    var curve: vec3f = vec3f(0.071*sin(az*3.1+u*5.1),0.13*cos(az+u*2.1),0.061*sin(az));
    return mix(a,b,u)+u*(1.0-u)*3.71*curve;
}
// Tangled flowering thyrses growing from twisting branches and terrace pots.
// The climbing vines start just inside the terracotta pots on the stair.
fn stairStem(id: f32, u: f32) -> vec3f {
    var z: f32 = -2.93-4.11*id;
    var grade: f32 = 0.264-0.146*(z+2.38);
    var bend: f32 = 0.077*sin(id*4.71+10.3*u)+0.052*cos(id+3.71*u);
    return vec3f(1.13+u*bend,grade+0.665+u*(1.91+0.16*cos(id*2.3)),
                z+u*(0.144*sin(u*8.0+id)+0.097*cos(wave()+id)));
}

fn stairBranch(node: f32, u: f32) -> vec3f {
    var id: f32 = floor(node*0.2);
    var j: f32 = node-id*5.0;
    var seed: f32 = hashCell(vec2i(vec2f(node,21.0)));
    var az: f32 = node*2.399+0.15*sin(wave()+node);
    var sense: f32 = 2.0*step(0.5,fract(j*0.5))-1.0;
    var stem: vec3f = stairStem(id,0.27+0.138*j);
    var reach: f32 = (0.57+0.46*seed)*sense;
    var offset: vec3f = vec3f(-0.071+0.123*sin(az),0.42+0.27*seed,reach);
    var curl: vec3f = vec3f(0.113*cos(az+5.7*u),0.33+0.113*cos(az),0.107*sin(az));
    return stem+u*offset+u*(1.0-u)*3.47*curl;
}

fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.x);
    var k: f32 = f32(i);
    var bundle: i32 = i/80;
    var groupId: f32 = f32(bundle);
    var j: f32 = f32(i%80);
    var a: f32 = hashCell(vec2i(vec2f(k,71.0)));
    var b: f32 = hashCell(vec2i(vec2f(k,113.0)));
    var c: f32 = hashCell(vec2i(vec2f(k,49.0)));
    var r: f32 = hashCell(vec2i(vec2f(floor(k/10.0),91.0)));
    var u: f32 = fract(j*0.1);
    var t: f32 = wave();
    var key: f32 = 0.0;
    var p: vec3f = vec3f(0.0);
    var e: vec3f = vec3f(0.0);
    if (i>=2640) {
        if (i<2800) {
            var id: f32 = floor(f32(i-2640)/20.0);
            var v: f32 = f32(i%20)*0.05;
            var base: vec3f = stairStem(id,v);
            var tip: vec3f = stairStem(id,v+0.05);
            var radius: f32 = 0.049-0.031*v;
            if (i>=2720) {
                var node: f32 = floor(f32(i-2720)/4.0);
                var w: f32 = f32(i%4)*0.25;
                base = stairBranch(node,w);
                tip = stairBranch(node,w+0.25);
                radius = 0.021-0.011*w;
            }
            p = 0.5*(base+tip);
            e = 0.5*abs(tip-base)+vec3f(radius);
            key = 1.0;
        } else {
            var node: f32 = floor(f32(i-2800)/24.0);
            var phase: f32 = f32((i-2800)%24);
            var v: f32 = 0.15+0.85*fract(phase*0.61803);
            var stem: vec3f = stairBranch(node,v);
            var phi: f32 = 2.399*phase+0.371*node+0.21*sin(t+node+4.31*v);
            var dir: vec3f = vec3f(0.73*cos(phi),0.51*sin(phi*3.0)-0.33,sin(phi));
            p = stem+(0.049+0.117*b)*dir;
            e = vec3f(0.061+0.049*c);
            key = 0.54*b+0.39*hashCell(vec2i(vec2f(node,17.0)))+0.21*c;
        }
        if (pixel.y<1.0) { return vec4f(p-camera(),key); }
        return vec4f(e,a);
    }
    if (bundle<7) {
        var layer: f32 = floor(k/10.0);
        var az: f32 = layer*2.399+0.371*cos(t+layer*7.3);
        var x: f32 = 1.071+0.211*sin(az);
        var y: f32 = 2.911+0.411*sin(1.71*layer)-0.611*sq(u);
        var z: f32 = 3.417+1.531*cos(az)+0.211*u;
        var size: f32 = 0.039+0.039*a;
        if (bundle>=3 && bundle<5) {
            var h: f32 = groupId-2.0;
            y -= 0.471*h;
            z += h*4.111;
        } else if (bundle>=5) {
            var id: f32 = floor((k-400.0)/20.0);
            x = -3.719-0.83*id+0.591*sin(az);
            y = -1.071+0.37*r-0.111*id;
            z = 7.771+id*2.711;
            var bed: vec3f = textureLoad(townTex,vec2i(136+i32(id),0),0).xyz+camera();
            x = bed.x+0.43*sin(az);
            y = bed.y+0.11+0.113*sin(az);
            z = bed.z-0.371;
            size *= 1.917;
        }
        var stem: f32 = 0.39+0.217*r;
        var offset: vec3f = vec3f(0.171*(b-0.5),0.171*(c-0.5),0.217*(a-0.5));
        offset += vec3f(0.11*u*cos(az),stem*(u-0.33),0.171*u*sin(az));
        offset += 0.071*u*vec3f(sin(t+layer),cos(2.0*t+az),sin(t*3.0+layer));
        p = vec3f(x,y,z)+offset;
        e = vec3f(1.0,0.79+0.31*c,0.911+0.31*b)*size;
        key = 0.01+0.971*sat(0.59*r+0.41*b);
    } else if (bundle==7) {
        var id: f32 = floor(j/20.0);
        var v: f32 = fract(j/20.0);
        var q: vec3f = trunk(id,v);
        var next: vec3f = trunk(id,v+0.05);
        p = 0.5*(q+next);
        e = abs(q-next)*0.5+vec3f(0.061-0.031*v);
        key = 1.0+id*0.21;
    } else if (bundle==8) {
        if (j<36.0) {
            var id: f32 = floor(j/12.0);
            var part: i32 = i32(j)%12;
            var middle: vec3f = vec3f(-1.21+id*0.731,-1.373,9.631+0.231*id);
            if (part<4) {
                p = middle+vec3f(0.191*(2.0*f32(part%2)-1.0),0.221,0.171*(f32(part/2)*2.0-1.0));
                e = vec3f(0.023,0.221,0.023);
            } else if (part<6) {
                p = middle+vec3f(0.191*(2.0*f32(part%2)-1.0),0.671,0.171);
                e = vec3f(0.023,0.27,0.023);
            } else if (part<9) {
                p = middle+vec3f(0.0,0.431,-0.131+0.131*f32(part-6));
                e = vec3f(0.231,0.031,0.061);
            } else {
                p = middle+vec3f(0.0,0.691+0.103*f32(part-9),0.171);
                e = vec3f(0.217,0.033,0.017);
            }
            key = 2.0;
        } else if (j<41.0) {
            p = vec3f(-0.481,-0.713,9.131);
            e = vec3f(0.731,0.037,0.331);
            if (j>36.0) {
                p = vec3f(-0.481+0.619*(f32(i%2)*2.0-1.0),-1.033,8.891+0.49*floor((j-37.0)*0.5));
                e = vec3f(0.037,0.369,0.037);
            }
            key = 3.0;
        } else if (j<64.0) {
            p = vec3f(-0.211,0.349,8.471+(j-41.0)*0.137);
            e = vec3f(2.199,0.027,0.057);
            key = 3.0;
        } else {
            var id: f32 = floor((j-64.0)/4.0);
            var offset: f32 = 4.10+id*4.111;
            var house: vec4f = textureLoad(townTex,vec2i(30+i32(id),0),0);
            var face: f32 = camera().x+house.x-textureLoad(townTex,vec2i(30+i32(id),1),0).x;
            var side: f32 = 2.0*f32(i%2)-1.0;
            p = vec3f(face-0.036,1.007-0.37*id,offset+0.593*side);
            e = vec3f(0.037,0.634,0.197);
            key = 2.0;
            if ((i/2)%2==1) {
                p = vec3f(face-0.051,1.007-0.37*id+0.633*side,offset);
                e = vec3f(0.055,0.041,0.416);
                key=4.0;
            }
        }
    }
    if (i>=720 && i<880) {
        var layer: f32 = floor(f32(i-720)/4.0);
        var w: f32 = 0.25*f32(i%4);
        var start: vec3f = branch(layer,w);
        var tip: vec3f = branch(layer,w+0.25);
        p = (start+tip)*0.5;
        e = abs(start-tip)*0.5+vec3f(0.021-0.011*w);
        key = 1.0;
    }
    if (i>=880) {
        var node: f32 = f32((i-880)/24);
        var phase: f32 = f32((i-880)%24);
        var v: f32 = 0.39+0.61*fract(phase*0.61803);
        var origin: vec3f = branch(node,v);
        var phi: f32 = phase*2.399+node*0.371+0.23*sin(t+v*4.1+node);
        var width: f32 = 0.121+0.211*b;
        var dir: vec3f = vec3f(cos(phi),-0.41-0.73*a,sin(phi));
        var lengthY: f32 = 0.043+0.047*c;
        p = origin+width*dir+vec3f(0.0,0.19*(c-0.5),0.0);
        e = vec3f(1.0,1.0,1.0)*lengthY;
        key = 0.271*b+0.61*hashCell(vec2i(vec2f(node,17.0)))+0.19*c;
    }
    if (i>=640 && i<704) { p.x -= 0.731; }
    if (i>=1840 && i<2320) {
        var id: f32 = floor((k-1840.0)/120.0);
        var segment: f32 = floor(j*0.1);
        var phi: f32 = 2.399*segment+id+0.291*sin(t+segment);
        var width: f32 = (0.071+0.391*u)*(0.79+0.31*r);
        var origin: vec3f = vec3f(1.071,1.013-0.391*id,3.441+2.731*id);
        p = origin+vec3f(width*cos(phi),0.091+0.391*u-0.431*r*sq(u),width*sin(phi));
        p += vec3f(b-0.5,c-0.5,a-0.5)*0.069;
        e = vec3f(0.043+0.046*a);
        key = 0.31*a+0.131*c;
        if (u>0.69 && c>0.57) { key = 0.671+0.29*a; }
    }
    if (i>=2320) {
        var id: f32 = floor((k-2320.0)/20.0);
        var phi: f32 = 2.399*id;
        var tip: vec3f = branch(floor(id*0.5),1.0);
        var p0: vec3f = vec3f(1.19+0.151*cos(phi),3.211+0.27*sin(phi),1.34+0.93*r);
        var f: f32 = f32(i%20)*0.05;
        p = mix(tip,p0,f);
        p.y += 0.27*sin(3.14*f)+0.071*sin(t+phi);
        p += vec3f(c-0.5,a-0.5,b-0.5)*0.331;
        e = vec3f(0.051+0.057*a);
        key = 0.23*c+0.73*b;
    }
    if (pixel.y<1.0) { return vec4f(p-camera(),key); }
    return vec4f(e,a);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
