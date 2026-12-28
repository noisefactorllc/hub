// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    filaments: f32,
    fluting: f32,
    spread: f32,
    undulation: f32,
    transmission: f32,
    dew: f32,
    veil: f32,
    focus: f32,
    aperture: f32,
    drift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var beadsTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;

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

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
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

fn sporeView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = phase();
    var z: f32 = (uniforms.approach-0.5)*1.131;
    return vec3f(-0.133+0.761*(uniforms.travel-0.5)+0.117*sin(2.0*t),0.611+0.381*uniforms.altitude-0.091*cos(t),z);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    eye = clamp(eye,vec3f(-4.0,0.3,-9.0),vec3f(4.0,9.0,9.0));
    // Follow the stream banks and the moss cushion around the main stalk.
    var z: f32 = eye.z;
    var channel: f32 = -0.67+0.331*sin(z*1.471-2.311)+0.159*cos(z*3.319+0.197)+0.151*sin(z*0.473);
    var bank: f32 = abs(eye.x-channel)-0.093-0.077*sin(3.137*z)-0.091*cos(1.731*z);
    var mound: vec2f = (eye.xz-vec2f(1.61,4.43))*vec2f(1.091,1.37);
    var floorY: f32 = 0.66+0.481*smoothstep(-0.26,1.211,bank)
        +0.147*sin(1.317*z)*smoothstep(-0.131,1.711,bank)
        +0.19*exp(-dot(mound,mound))
        -0.471*(1.0-smoothstep(0.93,2.47,z)-smoothstep(1.071,2.84,-z));
    eye.y = mix(eye.y,max(eye.y,floorY),sporeView());
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = phase();
    var tall: f32 = 1.0-smoothstep(0.67,1.439,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.271*uniforms.resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.033*sin(t+0.171)+0.013*cos(2.0*t));
    var yz: vec2f = turn(vec2f(p.y,0.891-0.151*tall),-0.177+0.077*(uniforms.altitude-0.5)-0.041*cos(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.043-0.171*tall-0.091*(0.5-uniforms.travel));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn kernel(f: f32) -> vec4f {
    var g: f32 = 1.0-f;
    return vec4f(-0.5*f*g*g, g*(1.0+f*(1.0-1.5*f)), f*(1.0+g*(1.0-1.5*g)), -0.5*g*f*f);
}
fn reconstruct(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(worldTex,0));
    var p: vec2f = uv*vec2f(size)-vec2f(0.5);
    var base: vec2i = vec2i(floor(p));
    var wx: vec4f = kernel(fract(p.x));
    var wy: vec4f = kernel(fract(p.y));
    var v: vec3f = vec3f(0.0);
    var hi: vec3f = vec3f(0.0);
    var lo: vec3f = vec3f(100.0);
    for (var j: i32 = 0; j < 4; j++) {
        for (var i: i32 = 0; i < 4; i++) {
            var pos: vec2i = clamp(base+vec2i(i-1,j-1),vec2i(0),size-vec2i(1));
            var c: vec3f = textureLoad(worldTex,pos,0).rgb;
            if (i > 0 && i < 3 && j > 0 && j < 3) {
                lo = min(lo,c);
                hi = max(hi,c);
            }
            v += c*wx[i]*wy[j];
        }
    }
    var z: f32 = textureLoad(worldTex,clamp(vec2i(p+vec2f(0.5)),vec2i(0),size-vec2i(1)),0).a;
    return vec4f(clamp(v,lo,hi),z);
}

// Young bracken within the near focal plane. Bend the rachis before
// measuring the individual pinnae and integrate their edges over the pupil.
fn frond(light: vec3f, pos: vec2f, t: f32, layer: f32) -> vec3f {
    var p: vec2f = pos;
    var reach: f32 = 0.891+0.041*sin(t+layer);
    p.y -= 0.114*sin(p.x*3.371+layer*0.43)+0.045*sin(t*2.0+p.x*1.871);
    var x: f32 = p.x-0.62*abs(p.y)-0.31*p.y*p.y;
    if (x < -0.51 || x > reach+0.09 || abs(p.y)>0.371) { return light; }
    var k: f32 = x*11.71+0.31*(2.0*step(0.0,p.y)-1.0);
    var row: f32 = floor(k);
    var rand: f32 = hashCell(vec2i(vec2f(row+11.0,23.0+2.0*layer+2.0*step(0.0,p.y)-1.0)));
    var width: f32 = 1.0-smoothstep(0.19,reach,x);
    var span: f32 = (0.237+0.147*rand)*width+0.006;
    var u: f32 = abs(p.y)/span;
    var offset: f32 = fract(k)-0.5+0.077*sin(11.71*u+row);
    var blade: f32 = 0.379*(1.0-u*u)*(0.83+0.17*rand);
    var coc: f32 = 0.004+0.021*uniforms.aperture;
    var d: f32 = max((abs(offset)-blade)*0.081,abs(p.y)-span);
    var spine: f32 = abs(p.y)-0.007*width;
    var mask: f32 = 1.0-smoothstep(-coc,coc,min(d,spine));
    mask *= (1.0-smoothstep(0.31,0.371,abs(p.y)))*(1.0-smoothstep(reach-0.041,reach,x))*smoothstep(-0.51,-0.25,x);
    var speck: f32 = bell(6.0*offset)*bell((u-0.53)*9.0)*uniforms.dew;
    var gold: f32 = (0.23+0.77*rand)*sat(u)*sat(0.53+offset);
    var col: vec3f = mix(vec3f(0.007,0.011,0.001),vec3f(0.311,0.307,0.047),gold);
    col += vec3f(0.61,0.479,0.133)*speck;
    var rim: f32 = bell(d*57.11)*width;
    col += vec3f(0.271,0.217,0.051)*rim*rand;
    var bead: f32 = length(vec2f(offset*0.071,(u-0.31-0.317*rand)*span));
    var radius: f32 = (0.011+0.013*uniforms.aperture)*sqrt(width);
    var disc: f32 = (1.0-smoothstep(0.491*radius,0.003+radius,bead))*sq(rand);
    col += vec3f(1.71,1.311,0.71)*disc*uniforms.dew;
    return mix(light,col,0.997*mask);
}

// Trace both refractions through the bead. The ray leaving the rear
// interface samples the deflected backdrop, retaining off-axis highlights.
fn pearl(eye: vec3f, ray: vec3f, field: vec4f, uv: vec2f, spatial: bool) -> vec4f {
    var best: f32 = field.a;
    var n: vec3f = vec3f(0.0);
    var size: f32 = 0.0;
    if (!spatial) {
        var authored: vec2i = vec2i(floor(24.0*ray.xy/max(ray.z,0.01)+vec2f(48.0,16.0)));
        if (authored.x<0 || authored.x>=96 || authored.y<0 || authored.y>=88) { return field; }
    }
    var axis: vec3f = abs(ray);
    var p: vec3f = ray;
    var face: i32 = 0;
    if (axis.x>axis.z && axis.x>=axis.y) { p=ray.yzx; face=1; }
    if (axis.y>axis.z && axis.y>axis.x) { p=ray.zxy; face=2; }
    var row: i32 = 0;
    if (p.z<0.0) { row=1; }
    var local: vec2f = (p.xy/abs(p.z)+vec2f(1.0))*12.0;
    var tile: vec2i = clamp(vec2i(local),vec2i(0),vec2i(23))+vec2i(face*24,row*24);
    var groups: i32 = 3;
    if (spatial) { groups=7; }
    for (var k: i32 = 0; k < groups; k++) {
        var words: vec4f = textureLoad(binsTex,tile+vec2i(72*k,0),0);
        if (dot(words,vec4f(1.0)) < 0.5) { continue; }
        for (var c: i32 = 0; c < 4; c++) {
            var bits: u32 = u32(words[c]);
            for (var j: i32 = 0; j < 14; j++) {
                if (bits == 0u) { break; }
                var i: i32 = k*56+c*14+i32(log2(f32(bits & (0u-bits)))+0.1);
                bits = bits & (bits-1u);
                var bead: vec4f = textureLoad(beadsTex,vec2i(i,0),0);
                var q: vec3f = bead.xyz-eye;
                var d: f32 = dot(q,ray);
                if (d+bead.w<=0.0 || d-bead.w >= best) { continue; }
                var sep: vec3f = q-d*ray;
                var disc: f32 = bead.w*bead.w-dot(sep,sep);
                if (disc < 0.0) { continue; }
                var root: f32 = sqrt(disc);
                if (spatial && d-root<0.001 && d+root>0.001 && d+root<best) {
                    best=d+root;
                    n=(sep-ray*root)/bead.w;
                    size=bead.w;
                }
                if (((!spatial && d-root>0.041) || (spatial && d-root>=0.001)) && d-root<best) {
                    best = d-root;
                    n = (-sep-ray*root)/bead.w;
                    size = bead.w;
                }
            }
        }
    }
    if (size <= 0.0 || uniforms.dew <= 0.001) { return field; }
    var sun: vec3f = normalize(vec3f(-0.617,0.641,0.997));
    var inside: vec3f = refract(ray,n,0.751);
    var back: vec3f = n-2.0*dot(n,inside)*inside;
    var outRay: vec3f = refract(inside,-back,1.33156);
    var reflected: vec3f = reflect(ray,n);
    var off: vec2f = (outRay.xy-ray.xy)*min(uniforms.resolution.y,uniforms.resolution.x*1.271)/uniforms.resolution;
    if (spatial) {
        var xAxis: vec3f = normalize(viewRay(vec2f(0.75,0.5))-viewRay(vec2f(0.25,0.5)));
        var yAxis: vec3f = normalize(viewRay(vec2f(0.5,0.75))-viewRay(vec2f(0.5,0.25)));
        var change: vec3f = outRay-ray;
        off=vec2f(dot(change,xAxis),dot(change,yAxis))*min(uniforms.resolution.y,uniforms.resolution.x*1.271)/(uniforms.resolution*max(0.091,rigFov()));
    }
    var edge: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    var coord: vec2f = clamp(uv+off*0.143,vec2f(0.0),vec2f(1.0));
    var through: vec3f = textureLoad(worldTex,vec2i(coord*vec2f(edge)),0).rgb;
    var f: f32 = 0.071+0.781*pow(1.0-sat(dot(n,-ray)),3.91);
    var light: vec3f = mix(0.871*through+vec3f(0.091,0.063,0.071),vec3f(0.911,0.731,1.311),f);
    light += vec3f(8.111,4.31,1.37)*pow(sat(dot(sun,outRay)),19.0);
    light += vec3f(11.71,8.31,5.71)*pow(sat(dot(sun,reflected)),23.71);
    light += vec3f(1.77,1.141,0.641)*smoothstep(0.91,0.99,reflected.y);
    return vec4f(mix(field.rgb,light,smoothstep(0.01,0.471,uniforms.dew)),best);
}

fn spores(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i < 13; i++) {
        var id: f32 = f32(i);
        var z: f32 = 0.671+0.631*id;
        var d: f32 = (z-eye.z)/max(ray.z,0.07);
        if (d < 0.17 || d > depth) { continue; }
        var q: vec2f = eye.xy+d*ray.xy;
        var bank: f32 = q.y+q.x*0.53+0.147*sin(1.97*q.x+z+t);
        var stream: f32 = bell(2.19*(bank-1.591-0.33*sin(t+z)));
        var size: f32 = 0.063+0.103*hashCell(vec2i(vec2f(id,7.0)));
        var p: vec2f = (q+vec2f(0.671*cos(t+id),0.29*sin(t+id)+0.071*cos(t+q.x)))/size;
        var cell: vec2f = floor(p);
        var a: f32 = hashCell(vec2i(cell));
        var b: f32 = hashCell(vec2i(cell+vec2f(7.0,31.0)));
        var delta: vec2f = fract(p)-vec2f(0.131)-vec2f(a,b)*0.741;
        var blur: f32 = min(0.061,0.0047*abs(d-2.1-4.71*uniforms.focus));
        var radius: f32 = 0.00139+0.00153*a+blur*0.37;
        var r: f32 = length(delta)*size/radius;
        var fade: f32 = smoothstep(0.17,0.691,d)*smoothstep(0.0,0.127,depth-d);
        var flicker: f32 = 0.461+0.53*sin(4.0*t+71.0*b);
        var weight: f32 = (0.019+stream*2.319*bell((ray.x+0.319)*3.71))*fade*sq(flicker)/(1.0+blur*91.71);
        light += mix(vec3f(0.761,0.671,1.73),vec3f(2.711,1.169,0.31),a)*weight*bell(r);
    }
    return light*uniforms.drift;
}

// A ray visits only the drifting cells it actually crosses. Spore
// centres and their soft discs stay within those cells throughout flight.
fn airborne(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var limit: f32 = min(depth,8.41);
    if (limit<=0.17 || uniforms.drift<=0.0) { return vec3f(0.0); }
    var light: vec3f = vec3f(0.0);
    var pitch: f32 = 0.311;
    var breeze: vec3f = vec3f(0.671*cos(t),0.29*sin(t),0.371*cos(t-0.73));
    var sway: vec3f = vec3f(sin(t),cos(2.0*t),sin(2.0*t+0.731));
    var origin: vec3f = (eye+breeze)/pitch;
    var cell: vec3f = floor(origin);
    var direction: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    var hop: vec3f = vec3f(pitch)/max(abs(ray),vec3f(0.000001));
    var edge: vec3f = (cell+max(direction,vec3f(0.0))-origin)*direction*hop;
    for (var i: i32 = 0; i<50; i++) {
        var key: vec2f = cell.xy+cell.z*vec2f(137.0,73.0);
        var a: f32 = hashCell(vec2i(key));
        var b: f32 = fract(171.119*a);
        var shift: vec3f = vec3f(a,b,fract(3117.71*a))-vec3f(0.5);
        var pos: vec3f = (cell-origin+vec3f(0.5)+shift*0.519+sway*shift.yzx*0.091)*pitch;
        var d: f32 = dot(ray,pos);
        if (d>0.17 && d<limit) {
            var sep: vec3f = pos-d*ray;
            var r2: f32 = dot(sep,sep);
            if (r2<0.00336) {
                var q: vec3f = eye+pos;
                var bank: f32 = q.y+0.979*sin(0.541*q.x)+0.147*sin(1.97*q.x+q.z+t);
                var stream: f32 = bell(2.19*(bank-1.591-0.33*sin(t+q.z)));
                var blur: f32 = min(0.061,0.0047*abs(d-2.1-4.71*uniforms.focus));
                var radius: f32 = 1.67*(0.00139+0.00153*a+blur*0.37);
                var fade: f32 = smoothstep(0.17,0.691,d)*smoothstep(0.0,0.127,depth-d);
                fade *= (1.0-smoothstep(7.03,8.41,d))*(1.0-smoothstep(0.00191,0.00336,r2));
                var flicker: f32 = 0.461+0.53*sin(4.0*t+71.0*b);
                var glint: f32 = 0.23+0.77*bell((ray.x+0.319)*3.71);
                var weight: f32 = (0.019+stream*2.319*glint)*fade*sq(flicker)/(1.0+blur*91.71);
                light += mix(vec3f(0.761,0.671,1.73),vec3f(2.711,1.169,0.31),a)*weight*exp(-r2/sq(radius));
            }
        }
        if (min(edge.x,min(edge.y,edge.z))>=limit) { break; }
        if (edge.x<=edge.y && edge.x<=edge.z) {
            cell.x+=direction.x;
            edge.x+=hop.x;
        } else if (edge.y<=edge.z) {
            cell.y+=direction.y;
            edge.y+=hop.y;
        } else {
            cell.z+=direction.z;
            edge.z+=hop.z;
        }
    }
    return light*uniforms.drift;
}

// Stems emerge from the substrate and meet the wind-bent leaf midrib.
fn fernStem(eye: vec3f, ray: vec3f, a: vec3f, b: vec3f, under: vec4f) -> vec4f {
    var axis: vec3f = b-a;
    var delta: vec3f = a-eye;
    var ortho: vec3f = axis-ray*dot(ray,axis);
    var s: f32 = sat(-dot(delta,ortho)/max(0.0000001,dot(ortho,ortho)));
    var offset: vec3f = delta+axis*s;
    var d: f32 = dot(offset,ray);
    if (d<=0.003 || d>=under.a) { return under; }
    var gap: vec3f = offset-d*ray;
    var width: f32 = 0.017-0.009*s;
    var radius: f32 = length(gap);
    if (radius>width) { return under; }
    var stem: vec3f = vec3f(0.091,0.107,0.019)*(0.39+0.731*sat(1.0-radius/width));
    return vec4f(stem,d);
}

fn bracken(light: vec3f, eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var h: vec4f = vec4f(light,depth);
    for (var i: i32 = 0; i<2; i++) {
        var layer: f32 = f32(i);
        var signY: f32 = 1.0-2.0*layer;
        var anchor: vec3f = vec3f(-1.661,1.773,1.311);
        var tangent: vec2f = normalize(vec2f(1.0,0.143));
        var tilt: f32 = -0.041;
        if (i==1) {
            anchor=vec3f(1.291,0.503,1.311);
            tangent=normalize(vec2f(-1.0,0.217));
            tilt=-0.091;
        }
        var normal: vec2f = vec2f(-tangent.y,tangent.x);
        var foot: f32 = -0.351;
        var bend: f32 = 0.114*sin(foot*3.371+layer*0.43)+0.045*sin(t*2.0+foot*1.871);
        var node: vec2f = turn(vec2f(foot,bend),tilt)*1.311;
        var tip: vec3f = anchor+vec3f(tangent.x*node.x,node.y*signY,tangent.y*node.x);
        var root: vec3f = vec3f(tip.x-0.177*tangent.x,0.027,tip.z-0.331);
        h=fernStem(eye,ray,root,tip,h);
        var rate: f32 = dot(ray.xz,normal);
        if (abs(rate)<0.00001) { continue; }
        var d: f32 = dot(anchor.xz-eye.xz,normal)/rate;
        if (d<=0.003 || d>=h.a) { continue; }
        var offset: vec3f = eye+d*ray-anchor;
        var q: vec2f = turn(vec2f(dot(offset.xz,tangent),offset.y*signY)/1.311,-tilt);
        if (q.x< -0.511 || q.x>1.337 || abs(q.y)>0.551) { continue; }
        var leaf: vec3f = frond(h.rgb,q,t,layer);
        h=vec4f(mix(h.rgb,leaf,smoothstep(0.003,0.057,d)),h.a);
    }
    return h.rgb;
}
fn finishView(uv: vec2f, src: vec4f, spatial: bool) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var drop: vec4f = pearl(camera(),viewRay(uv),src,uv,spatial);
    var light: vec3f = drop.rgb;
    var plane: f32 = 2.1+4.71*uniforms.focus;
    var coc: f32 = min(9.0,abs(1.0/max(0.171,src.a)-1.0/plane)*mix(23.71,14.91,smoothstep(9.0,21.0,src.a)))*uniforms.aperture;
    var w: f32 = 1.0;
    var edge: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    if (coc > 0.59 && drop.a >= src.a) {
        for (var i: i32 = 1; i < 18; i++) {
            var k: f32 = f32(i);
            var uv2: vec2f = vec2f(cos(k*2.399963),sin(k*2.399963))*coc*sqrt(k/17.0);
            var nearC: vec4f = textureLoad(worldTex,clamp(pixel+vec2i(round(uv2)),vec2i(0),edge),0);
            var trust: f32 = smoothstep(-0.147,0.0,(nearC.a-src.a)/max(src.a,0.13));
            trust *= 1.0+smoothstep(0.731,2.311,nearC.r)*sat(3.711-src.a);
            light += trust*nearC.rgb;
            w += trust;
        }
    }
    if (spatial) {
        var eye: vec3f = camera();
        var dir: vec3f = viewRay(uv);
        var lit: vec3f = bracken(light/w,eye,dir,drop.a,phase());
        return vec4f(expose(lit+airborne(eye,dir,drop.a,phase())),1.0);
    }
    var col: vec3f = light/w+spores(camera(),viewRay(uv),drop.a,phase());
    var ray: vec3f = viewRay(uv);
    var q: vec2f = ray.xy/max(0.07,ray.z)+0.197*(camera().xy-vec2f(-0.13,0.81));
    q *= 1.0-0.09*camera().z;
    if (q.x < 0.13 && q.y > 0.109) { col = frond(col,turn(q-vec2f(-1.171,0.737),0.041),phase(),0.0); }
    if (q.x > -0.13 && q.y < 0.53) { col = frond(col,turn(vec2f(1.091,-0.229)-q,0.091),phase(),1.0); }
    return vec4f(expose(col),1.0);
}


fn draw(uv: vec2f) -> vec4f {
    var src: vec4f = reconstruct(uv);
    var motion: f32 = sporeView();
    if (motion<=0.0) { return finishView(uv,src,false); }
    var moved: vec4f = finishView(uv,src,true);
    if (motion>=1.0) { return moved; }
    return mix(finishView(uv,src,false),moved,motion);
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
