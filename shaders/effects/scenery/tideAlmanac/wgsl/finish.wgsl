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
    heave: f32,
    wash: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var maskTex: texture_2d<f32>;
@group(0) @binding(3) var arcTex: texture_2d<f32>;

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

fn phaseAngle() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(a: f32) -> f32 { return exp(-a*a); }

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(6) var<uniform> alpha: f32;
@group(0) @binding(7) var inputTex: texture_2d<f32>;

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

fn almanacView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = phaseAngle();
    return vec3f(1.61*(uniforms.travel-0.05)+0.107*sin(t),2.271+0.681*(uniforms.altitude-0.37)+0.051*sin(3.0*t),2.371*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0);
    // Limit the dolly to the mapped inlet, easing out toward its margins.
    var xRun: f32 = max(0.0,abs(eye.x)-1.71);
    var zRun: f32 = max(0.0,abs(eye.z)-1.37);
    var xLimit: f32 = mix(9.29,10.29,step(0.0,eye.x));
    var zLimit: f32 = mix(14.63,11.63,step(0.0,eye.z));
    eye.x = sign(eye.x)*(min(1.71,abs(eye.x))+xRun/(1.0+xRun/xLimit));
    eye.z = sign(eye.z)*(min(1.37,abs(eye.z))+zRun/(1.0+zRun/zLimit));
    var lift: f32 = max(0.0,eye.y-4.1);
    var tide: f32 = 1.61+0.85*smoothstep(2.0,4.0,abs(eye.z));
    var inland: f32 = max(0.0,-eye.x-0.36);
    var shelf: f32 = 1.71+0.61*inland+2.43*smoothstep(0.21,3.31,inland)+min(2.93,0.59*max(0.0,inland-1.4));
    var reef: f32 = 4.7*smoothstep(3.71,6.13,eye.x)*smoothstep(5.3,8.7,-eye.z);
    var ridge: f32 = max(shelf,reef);
    ridge = max(ridge,14.0*smoothstep(7.31,9.0,-eye.x)*smoothstep(9.31,11.5,eye.z));
    eye.y = max(max(tide,ridge),min(eye.y,4.1)+lift/(1.0+lift/27.9));
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = phaseAngle();
    var portrait: f32 = 1.0-smoothstep(0.619,1.481,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.19);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.0091*sin(2.0*t));
    var yz: vec2f = turn(vec2f(film.y,0.951-0.211*portrait),0.0491-0.031*(uniforms.altitude-0.371)+0.011*sin(t));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.143*(uniforms.travel-0.05)+0.037*sin(t)-0.043*portrait);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
// Integrate spherical, backlit droplets only up to the visible
// surface. The screen footprint is circular even in portrait.
fn spindrift(eye: vec3f, ray: vec3f, depth: f32) -> vec3f {
    var axis: vec3f = abs(ray);
    var p: vec3f = ray;
    var column: i32 = 0;
    if (axis.x>axis.z && axis.x>=axis.y) { p=ray.yzx; column=1; }
    if (axis.y>axis.z && axis.y>axis.x) { p=ray.zxy; column=2; }
    var row: i32 = 0;
    if (p.z<0.0) { row=1; }
    var at: vec2f = (p.xy/abs(p.z)+vec2f(1.0))*vec2f(32.0,36.0);
    var cell: vec2i = clamp(vec2i(at),vec2i(0),vec2i(63,71))+vec2i(64*column,72*row);
    var words: vec4f = textureLoad(maskTex,cell,0);
    var lit: f32 = 0.0;
    var warm: f32 = 0.0;
    var fog: f32 = 0.0;
    var pixel: f32 = 0.691/min(uniforms.resolution.y,uniforms.resolution.x*1.19);
    for (var i: i32 = 0; i<4; i++) {
        var word: u32 = u32(words[i]);
        for (var j: i32 = 0; j<20; j++) {
            if (word==0u) { break; }
            var bit: u32 = word & (~word+1u);
            word = word & (word-1u);
            var strand: i32 = 20*i+i32(bitcast<u32>(f32(bit))>>23u)-127;
            for (var k: i32 = 0; k<32; k++) {
                var drop: vec4f = textureLoad(arcTex,vec2i(k,strand),0);
                if (drop.w<=0.00001) { continue; }
                var delta: vec3f = drop.xyz-eye;
                var d: f32 = dot(ray,delta);
                var diff: vec3f = delta-d*ray;
                var radius: f32 = drop.w;
                if (d<=0.0 || d>depth+radius) { continue; }
                var r2: f32 = dot(diff,diff);
                var blur: f32 = 0.0021*abs(d-7.0*uniforms.focus-1.811);
                var spread: f32 = pixel*d+blur;
                var width: f32 = radius+spread;
                if (r2>sq(width)) { continue; }
                var r: f32 = sqrt(r2);
                var cover: f32 = (1.0-smoothstep(radius-spread,width,r))*sat(1.37*radius/max(spread,0.0001));
                cover *= smoothstep(-radius,radius,depth-d);
                if (d<0.119) { cover*=smoothstep(0.0,0.119,d); }
                var light: f32 = sat(0.219+0.217*drop.x+0.191*drop.y);
                lit += cover*(0.461+light+0.611*bell((r/width-0.53)*5.91));
                fog += cover*0.81;
                warm += cover*0.81*light;
            }
        }
    }
    return vec3f(lit,fog,warm);
}
// Thin films collect along shared boundaries as perforations spread.
fn joint(p: vec2f) -> f32 {
    var key: vec2f = floor(p);
    var a: f32 = 7.0;
    var b: f32 = 7.0;
    for (var i: i32 = 0; i<9; i++) {
        var id: vec2f = key+vec2f(f32(i%3)-1.0,f32(i/3)-1.0);
        var q: vec2f = p-id-vec2f(0.13)-0.74*vec2f(hashCell(vec2i(id)),hashCell(vec2i(id+vec2f(11.0,21.0))));
        var d: f32 = dot(q,q);
        b = min(b,max(a,d));
        a = min(a,d);
    }
    return sqrt(b)-sqrt(a);
}
// Invert the flight on inclined fans of ejecta. Adjacent launch
// velocities share a membrane until gravity stretches it apart.
fn lace(eye: vec3f, ray: vec3f, depth: f32) -> vec3f {
    var result: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<3; i++) {
        var layer: f32 = f32(i);
        var eventTime: f32 = 3.0*fract(uniforms.time)+0.211-0.023*layer;
        var age: f32 = fract(eventTime)*2.091;
        var key: f32 = floor(eventTime)-3.0*floor(eventTime/3.0);
        var open: f32 = smoothstep(0.029,0.157,age)*(1.0-smoothstep(0.61,0.919,age));
        if (open<0.001) { continue; }
        var axis: vec3f = vec3f(0.117*(1.0-layer),0.173*(layer-1.31),1.0);
        var root: vec3f = vec3f(0.139+0.061*layer,0.471,5.21+0.37*layer);
        var rate: f32 = dot(ray,axis);
        var motion: f32 = almanacView();
        if (abs(rate)<0.00001 || (motion<=0.0 && rate<=0.071)) { continue; }
        var d: f32 = (dot(root-eye,axis)-0.379*age)/rate;
        if (d>depth || d<=0.0) { continue; }
        var p: vec3f = eye+d*ray;
        var lift: vec2f = vec2f(0.37*age,9.41*age*age);
        var v: vec2f = (p.xy-root.xy+lift)/max(0.011,age);
        var outline: f32 = length(v*vec2f(0.277,0.129));
        if (p.y<0.0 || outline>=1.79 || v.y<0.071) { continue; }
        var u: f32 = v.x-0.117*v.y*sin(2.371*key+3.11*layer);
        var fingers: f32 = bell((u+0.711)*6.31)+0.729*bell((u-1.331)*7.1);
        outline -= 0.201*fingers*smoothstep(3.91,7.19,v.y);
        var uv: vec2f = v*vec2f(3.311,2.91)+vec2f(17.13*layer+13.0*key);
        var f: f32 = fbm(uv*0.619);
        var jitter: f32 = noise2(uv*3.31+vec2f(f));
        var body: f32 = 1.0-smoothstep(0.419,1.073,outline+0.737*(f-0.539));
        var lip: f32 = smoothstep(0.0,0.391,p.y)*smoothstep(0.0,0.071,depth-d);
        var bent: vec2f = uv+vec2f(1.71*f+0.327*jitter,0.891*noise2(uv+vec2f(f))+0.137*jitter);
        bent += vec2f(noise2(bent*3.731),noise2(bent*4.17+vec2f(11.37)))*0.231;
        var web: f32 = joint(bent);
        var thickness: f32 = 0.039+0.093*body*body+0.141*sq(jitter);
        var aa: f32 = min(0.21,2.211*d/(uniforms.resolution.y*age));
        if (motion>0.0) {
            var footprint: f32 = min(uniforms.resolution.y,uniforms.resolution.x*1.19);
            var spatialAA: f32 = min(0.21,2.211*d*rigFov()/(footprint*age*max(0.171,abs(rate))));
            aa=mix(aa,max(0.00001,spatialAA),motion);
        }
        var thread: f32 = 1.0-smoothstep(thickness-aa,thickness+aa,web);
        var torn: f32 = smoothstep(0.119,0.471,0.71*f+0.619*jitter-age*0.573);
        torn *= smoothstep(0.197,0.611,jitter+0.371*body);
        var finger: f32 = smoothstep(5.0,7.1,v.y);
        torn = mix(torn,0.811+0.189*jitter,finger*0.671);
        thread = mix(thread,1.0,smoothstep(0.31,0.91,body)*(1.0-smoothstep(0.21,1.13,p.y)));
        var layerAlpha: f32 = open*pow(body,0.731)*lip*torn*thread*1.391;
        if (motion>0.0) {
            var signedCover: f32 = smoothstep(0.0001,0.039,abs(rate))*smoothstep(0.0,0.091,d);
            layerAlpha*=mix(step(0.071,rate),signedCover,motion);
        }
        var backlight: f32 = sat(0.291+0.51*jitter+0.37*p.x);
        result += vec3f(layerAlpha*(0.79+1.19*backlight),layerAlpha,layerAlpha*backlight*(0.671+0.329*finger));
    }
    return result;
}
// Drift of atomised seawater around the breaking crest.
fn sprayCloud(eye: vec3f, ray: vec3f, depth: f32, spatial: bool) -> vec3f {
    var t: f32 = phaseAngle();
    var cycle: f32 = fract(3.0*fract(uniforms.time)+0.197);
    var burst: f32 = smoothstep(0.0,0.159,cycle)*(1.0-smoothstep(0.271,0.739,cycle));
    if (burst<0.0001) { return vec3f(0.0); }
    var high: f32 = 0.37+1.03*smoothstep(0.011,0.263,cycle);
    var stepSize: f32 = 0.217/max(0.19,ray.z);
    var p: vec3f = eye+ray*((3.99-eye.z)/max(0.19,ray.z));
    if (spatial) {
        var center: vec3f = vec3f(0.331,1.811,5.91-1.17*cycle);
        var extent: vec3f = vec3f(3.119,1.811,1.871);
        var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
        var a: vec3f = (center-extent-eye)*inv;
        var b: vec3f = (center+extent-eye)*inv;
        var lo: vec3f = min(a,b);
        var hi: vec3f = max(a,b);
        var start: f32 = max(0.0,max(lo.x,max(lo.y,lo.z)));
        var stop: f32 = min(hi.x,min(hi.y,hi.z));
        if (stop<=start || start>=depth+0.117) { return vec3f(0.0); }
        stepSize=(stop-start)/17.0;
        p=eye+ray*(start+0.5*stepSize);
    } else if (abs(p.x)>4.91 || p.y>4.19 || p.y< -0.91) { return vec3f(0.0); }
    var sum: f32 = 0.0;
    var direct: f32 = 0.0;
    for (var i: i32 = 0; i<17; i++) {
        var q: vec3f = p+ray*(f32(i)*stepSize);
        var d: f32 = dot(q-eye,ray);
        if (d>depth+0.117) { break; }
        if (d<=0.0) { continue; }
        var h: f32 = max(-0.471,q.y-0.37-0.57*cycle);
        var x: f32 = q.x-0.331+0.19*h;
        var z: f32 = q.z-5.91+1.17*cycle;
        var lobe: f32 = sq(x/(0.571+0.211*h))+sq(z/(0.63+0.191*h))+sq(h/high);
        var base: f32 = sq(0.63*x)+sq(0.99*z)+sq(h*1.731);
        var reach: f32 = min(lobe,base);
        var body: f32 = bell(0.887*reach)*smoothstep(0.117,0.571,q.y)*(1.0-smoothstep(1.31,2.53,h));
        if (body<0.011) { continue; }
        var uv: vec2f = vec2f(2.41*x+1.19*z,1.93*h-1.61*z)+vec2f(0.71*cycle+0.49*cos(t),-3.73*cycle+0.49*sin(t));
        var w: f32 = noise2(uv);
        var grit: f32 = noise2(uv*5.19+vec2f(2.91*w));
        var flecks: f32 = noise2(uv*vec2f(19.17,12.31)+vec2f(grit));
        var density: f32 = smoothstep(0.37,0.73,w*0.469+grit*0.301+flecks*0.23)*body;
        var m: f32 = density*smoothstep(-0.117,0.117,depth-d)*stepSize;
        sum += m;
        direct += m*(0.53+0.731*grit+0.091*x);
    }
    var a: f32 = 1.0-exp(-sum*(3.719*burst)*(0.53+uniforms.veil));
    return vec3f(a,direct/max(0.001,sum),burst);
}

fn saltFog(eye: vec3f, ray: vec3f, depth: f32) -> vec3f {
    var m: f32 = almanacView();
    if (m<=0.0) { return sprayCloud(eye,ray,depth,false); }
    var cloud: vec3f = sprayCloud(eye,ray,depth,true);
    if (m>=1.0) { return cloud; }
    return mix(sprayCloud(eye,ray,depth,false),cloud,m);
}

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c,vec3f(0.0));
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,vec3f(0.24,0.68,0.08));
    var hot: f32 = smoothstep(1.2,6.0,y);
    var x: vec3f = mix(light,vec3f(y),0.26*hot);
    var film: vec3f = x*(x+vec3f(0.046))/(x*(x+vec3f(0.25))+vec3f(0.32));
    var colorGain: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}

// World-aligned sheets, each with its own wind phase and focus distance.
fn shotScatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/max(0.05,ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.56+0.04*z;
        var flow: vec2f = (p-(vec2f(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3f(0.88024,1.74,1.74)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes*0.13;
}


// Follow the ray through drifting cells. Each small defocused disc
// stays within its home cell, so the path needs no neighbour search.
fn seaAir(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    var stop: f32 = min(16.2,depth);
    if (stop<=0.25 || uniforms.motes<=0.0) { return light; }
    var pitch: f32 = 1.249;
    var flow: vec3f = vec3f(1.3*sin(t),0.56*cos(2.0*t),0.71*sin(t+1.31));
    var origin: vec3f = (eye-flow)/pitch;
    var cell: vec3f = floor(origin);
    var direction: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    var hop: vec3f = vec3f(pitch)/max(abs(ray),vec3f(0.000001));
    var boundary: vec3f = (cell+max(direction,vec3f(0.0))-origin)*direction*hop;
    for (var k: i32 = 0; k<26; k++) {
        var key: vec2f = cell.xy+cell.z*vec2f(137.0,31.0);
        var id: f32 = hashCell(vec2i(key));
        var shift: vec3f = vec3f(id,hashCell(vec2i(key+vec2f(3.0,27.0))),hashCell(vec2i(key+vec2f(19.0,71.0))));
        var drift: vec3f = vec3f(sin(t*2.0+id*42.0),cos(t+id*75.0),sin(3.0*t+id*13.0));
        var delta: vec3f = (cell-origin+vec3f(0.5)+(shift-vec3f(0.5))*0.531-drift*0.063)*pitch;
        var dist: f32 = dot(delta,ray);
        if (dist>0.25 && dist<stop) {
            var off: vec3f = delta-dist*ray;
            var r2: f32 = dot(off,off);
            if (r2<0.0361) {
                var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
                var rad: f32 = 0.0027+0.004*id+blur+dist*0.00074;
                var r: f32 = r2/sq(rad);
                var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
                fade *= (1.0-smoothstep(12.1,16.2,dist))*(1.0-smoothstep(0.017,0.0361,r2));
                light += vec3f(0.88024,1.74,1.74)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
            }
        }
        if (min(boundary.x,min(boundary.y,boundary.z))>=stop) { break; }
        if (boundary.x<=boundary.y && boundary.x<=boundary.z) {
            cell.x+=direction.x;
            boundary.x+=hop.x;
        } else if (boundary.y<=boundary.z) {
            cell.y+=direction.y;
            boundary.y+=hop.y;
        } else {
            cell.z+=direction.z;
            boundary.z+=hop.z;
        }
    }
    return light*uniforms.motes*0.13;
}

fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var m: f32 = almanacView();
    if (m<=0.0) { return shotScatter(eye,ray,depth,t); }
    var light: vec3f = seaAir(eye,ray,depth,t);
    if (m>=1.0) { return light; }
    return mix(shotScatter(eye,ray,depth,t),light,m);
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var ray: vec3f = viewRay(uv);
    var mist: vec3f = saltFog(camera(),ray,sampleColor.a);
    var spray: vec3f = spindrift(camera(),ray,sampleColor.a)+lace(camera(),ray,sampleColor.a);
    radiance = mix(radiance,vec3f(0.761,1.037,1.43)*mist.y,mist.x);
    var cover: f32 = 1.0-exp(-spray.y*(0.39+0.711*uniforms.motes));
    var sunlit: vec3f = mix(vec3f(0.719,1.053,1.551),vec3f(1.451,1.281,1.171),smoothstep(0.417,1.0,spray.z/max(0.001,spray.y)));
    radiance = mix(radiance,sunlit*(0.211+0.517*spray.x/max(spray.y,0.001)),cover*(1.0-0.197*mist.x));
    var halo: vec3f = vec3f(0.0);
    var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    for (var i: i32 = 0; i < 8; i++) {
        var a: f32 = f32(i)*2.39996;
        var delta: vec2f = vec2f(cos(a),sin(a))*(0.96+0.14*f32(i*i))*uniforms.resolution.y/720.0;
        var spill: vec3f = textureLoad(worldTex,clamp(pixel+vec2i(round(delta)),vec2i(0),hi),0).rgb;
        halo += max(spill-vec3f(0.54),vec3f(0.0));
    }
    radiance += halo*0.033;
    var grain: f32 = (hashCell(vec2i(vec2f(pixel)))-0.5)*0.007;
    return vec4f(clamp(expose(radiance)+vec3f(grain),vec3f(0.0),vec3f(1.0)),1.0);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@location(0) uv: vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(draw(vec2f(uv.x,1.0-uv.y)), position.xy);
}
