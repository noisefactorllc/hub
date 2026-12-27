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
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var paintTex: texture_2d<f32>;
@group(0) @binding(3) var rockTex: texture_2d<f32>;
@group(0) @binding(4) var contactTex: texture_2d<f32>;
@group(0) @binding(5) var vaporTex: texture_2d<f32>;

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

fn cycle() -> f32 { return 6.28318530718*fract(uniforms.time); }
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


@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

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

fn horseView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

// Keep the free camera within the limestone passage. Ease toward the
// sides, ceiling and uneven bank while leaving longitudinal uniforms.travel free.
fn clearance(value: f32, anchor: f32, lo: f32, hi: f32) -> f32 {
    var rise: f32 = hi-anchor;
    var fall: f32 = anchor-lo;
    if (value>anchor) { return anchor+rise*(value-anchor)/(rise+value-anchor); }
    return anchor-fall*(anchor-value)/(fall+anchor-value);
}

fn shotEye() -> vec3f {
    var t: f32 = cycle();
    return vec3f(-0.323+0.619*(uniforms.approach-0.5)+0.181*sin(t*2.0),0.989+0.431*uniforms.altitude+0.031*cos(t*5.0),12.0*fract(uniforms.travel));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var place: vec3f = rigOrigin(shotEye(),vec3f(cos(0.637),0.0,-sin(0.637)),vec3f(0.0,1.0,0.0),vec3f(sin(0.637),0.0,cos(0.637)),2.0);
    place.z = 12.0*fract(place.z/12.0);
    var home: vec3f = shotEye();
    place.x = clearance(place.x,home.x,-0.84,1.019);
    place.y = clearance(place.y,home.y,0.932,2.078);
    return place;
}
fn viewRay(uv: vec2f) -> vec3f {
    var portrait: f32 = 1.0-smoothstep(0.63,1.317,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.23);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.019*cos(cycle()));
    var yz: vec2f = turn(vec2f(p.y,0.953-0.31*portrait),-0.089-0.037*sin(cycle()*2.0));
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.637-0.031*cos(cycle())-0.157*portrait);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(cos(0.637),0.0,-sin(0.637)),vec3f(0.0,1.0,0.0),vec3f(sin(0.637),0.0,cos(0.637)));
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
// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.

fn corners(cell: vec2i, index: i32) -> vec4f {
    var j: i32 = (cell.y+3072)%768;
    var k: i32 = (j+1)%768;
    var i: i32 = cell.x;
    return vec4f(textureLoad(rockTex,vec2i(i,j),0)[index],textureLoad(rockTex,vec2i(i+1,j),0)[index],
                textureLoad(rockTex,vec2i(i,k),0)[index],textureLoad(rockTex,vec2i(i+1,k),0)[index]);
}

// Intersect the enclosing gallery in its two wall charts and floor chart.
// Rising reflected rays can still graze the bank before reaching the roof.

fn chart(p: vec3f, id: i32) -> vec2f {
    if (id==0 || id==3) { return p.yz; }
    return p.xz+vec2f(3.75,0.0);
}
fn stone(uv: vec2f, id: i32) -> f32 {
    var g: vec2f = uv*64.0;
    g.x = clamp(g.x,0.0,511.999);
    var h: vec4f = corners(vec2i(floor(g)),id);
    var f: vec2f = fract(g);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
fn normalAt(p: vec3f, id: i32, dist: f32) -> vec3f {
    var uv: vec2f = chart(p,id);
    var eps: f32 = min(0.029,0.0083+0.00111*dist);
    var dx: vec2f = vec2f(eps,0.0);
    var x: f32 = stone(uv-dx,id)-stone(uv+dx,id);
    var z: f32 = stone(uv-dx.yx,id)-stone(uv+dx.yx,id);
    if (id==0) { return normalize(vec3f(-2.0*eps,x,z)); }
    if (id==3) { return normalize(vec3f(2.0*eps,x,z)); }
    if (id==1) { return normalize(vec3f(x,2.0*eps,z)); }
    return normalize(vec3f(x,-2.0*eps,z));
}
// Never blend separate sides of a silhouette or across the waterline.
fn related(s: vec3f, anchor: vec3f) -> f32 {
    if (s.y!=anchor.y || s.z*anchor.z<0.0) { return 0.0; }
    return 1.0-smoothstep(0.063,0.237,abs(s.x-anchor.x)/max(0.571,anchor.x));
}
fn gatherHit(uv: vec2f) -> vec4f {
    var dim: vec2i = vec2i(textureDimensions(contactTex,0));
    var pos: vec2f = clamp(uv*vec2f(dim)-vec2f(0.5),vec2f(0.0),vec2f(dim)-vec2f(1.001));
    var i: vec2i = vec2i(pos);
    var f: vec2f = fract(pos);
    var a: vec3f = textureLoad(contactTex,i,0).xyz;
    var b: vec3f = textureLoad(contactTex,i+vec2i(1,0),0).xyz;
    var c: vec3f = textureLoad(contactTex,i+vec2i(0,1),0).xyz;
    var d: vec3f = textureLoad(contactTex,i+vec2i(1),0).xyz;
    var anchor: vec3f = textureLoad(contactTex,vec2i(pos+vec2f(0.5)),0).xyz;
    var area: vec4f = vec4f(1.0-f.x,f.x,1.0-f.x,f.x)*vec4f(1.0-f.y,1.0-f.y,f.y,f.y);
    var weights: vec4f = area*vec4f(related(a,anchor),related(b,anchor),related(c,anchor),related(d,anchor));
    var depth: f32 = dot(weights,vec4f(a.x,b.x,c.x,d.x))/max(0.01,dot(weights,vec4f(1.0)));
    var sky: f32 = dot(area,step(vec4f(5.5),vec4f(a.y,b.y,c.y,d.y)));
    return vec4f(depth,anchor.y,anchor.z,sky);
}
fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let i = vec2i(coord);
    let u = fract(coord);
    let a = mix(textureLoad(vaporTex,i,0),textureLoad(vaporTex,i+vec2i(1,0),0),u.x);
    let b = mix(textureLoad(vaporTex,i+vec2i(0,1),0),textureLoad(vaporTex,i+vec2i(1,1),0),u.x);
    let f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
fn readPaint(uv: vec2f) -> vec4f {
    var p: vec2f = clamp(uv*vec2f(896.0,448.0)-vec2f(0.5),vec2f(0.0),vec2f(894.99,446.99));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    return mix(mix(textureLoad(paintTex,i,0),textureLoad(paintTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(paintTex,i+vec2i(0,1),0),textureLoad(paintTex,i+vec2i(1),0),f.x),f.y);
}
fn mural(pos: vec2f) -> vec4f {
    var z: f32 = 12.0*fract((pos.x-0.47)/12.0);
    var bay: f32 = floor(z/4.0);
    var phase: f32 = 4.0*fract(z/4.0);
    var altitudeY: f32 = 1.917+0.073*sin(2.517*bay);
    var u: f32 = 1.0-(phase-0.017)/3.966;
    var v: f32 = 0.5-(pos.y-altitudeY)/1.811;
    v += (u-0.51)*0.039-0.193*sq(u-0.61);
    if (bay>0.5) {
        var h: f32 = max(0.0,0.39-v);
        v += (u-0.51)*(0.29-0.19*bay);
        v += 0.087*bay*smoothstep(0.83,1.0,u)*h;
        u += (bay-0.89)*smoothstep(0.61,1.0,v)*(0.51-u)*0.211*smoothstep(0.0,0.231,min(u,1.0-u));
        v -= 0.039*bay*bell((u-0.69)*17.0);
        v -= 0.031*bay*bell((u-0.891)*11.0);
        u += 0.051*bay*smoothstep(0.51,0.93,v)*bell((u-0.69)*13.0);
    }
    var uv: vec2f = vec2f(u,v);
    if (min(u,v)<0.0 || max(u,v)>=1.0) { return vec4f(0.0); }
    var ink: vec4f = readPaint(uv);
    var fade: vec2f = smoothstep(vec2f(0.0),vec2f(0.061),min(uv,vec2f(1.0)-uv));
    return ink*fade.x*fade.y;
}

fn handStroke(p: vec2f, root: vec2f, tip: vec2f) -> f32 {
    var q: vec2f = p-root;
    var axis: vec2f = tip-root;
    var t: f32 = sat(dot(q,axis)/dot(axis,axis));
    return length(q-axis*t)-mix(0.041,0.027,t);
}
fn stencil(p: vec2f) -> f32 {
    var q: vec2f = turn(p,0.19);
    var d: f32 = (length(q*vec2f(0.91,0.73))-0.131)*1.13;
    d = min(d,handStroke(q,vec2f(-0.079,0.009),vec2f(-0.233,0.113)));
    d = min(d,handStroke(q,vec2f(-0.091,0.091),vec2f(-0.147,0.359)));
    d = min(d,handStroke(q,vec2f(-0.031,0.117),vec2f(-0.031,0.401)));
    d = min(d,handStroke(q,vec2f(0.039,0.119),vec2f(0.079,0.367)));
    d = min(d,handStroke(q,vec2f(0.092,0.081),vec2f(0.171,0.291)));
    var mist: f32 = bell(length(q-vec2f(0.0,0.071))*3.1);
    return smoothstep(-0.011,0.017,d)*smoothstep(0.117,0.611,mist);
}

fn daub(p: vec2f, seed: f32) -> f32 {
    if (dot(p,p)>0.061) { return 0.0; }
    var mark: f32 = 1.0-smoothstep(0.031,0.049,length(p));
    for (var i: i32 = 0; i<6; i++) {
        var b: f32 = hashCell(vec2i(vec2f(f32(i),seed)));
        var offset: vec2f = turn(vec2f(0.091+0.073*b,0.0),f32(i)*1.04719755+0.229*b+seed);
        var dist: f32 = length((p-offset)*vec2f(0.941,1.111));
        mark += (1.0-smoothstep(0.021+0.013*b,0.041+0.013*b,dist))*(0.411+0.559*b);
    }
    return mark;
}
// Oxide settles in the pores and erodes on the exposed ridges.
fn pigmentRefined(base: vec3f, p: vec3f, grain: f32, wet: f32) -> vec3f {
    var ink: vec4f = mural(p.zy+vec2f(grain-0.5,wet-0.5)*0.021);
    var upper: vec2f = vec2f(1.0-6.0*fract((p.z-2.701)/6.0)/2.491, (3.179-p.y)/1.11);
    if (min(upper.x, upper.y) >= 0.0 && max(upper.x, upper.y) < 1.0) {
        var older: vec4f = readPaint(upper);
        var age: f32 = 0.797*smoothstep(0.17,0.541,grain)*smoothstep(2.247,2.559,p.y);
        ink += older * smoothstep(0.0,0.037,min(upper.x,1.0-upper.x))*age * (1.0 - sat(ink.b));
    }

    var salt: f32 = tile(p.yz*31.0+vec2f(p.x*4.19,0.0),372.0);
    var spatter: f32 = tile(p.yz * 92.0, 1104.0);

    var erosion: f32 = smoothstep(0.391, 0.591, 0.31*salt+0.271*grain+0.139*wet+0.31*spatter);
    var mask: f32 = 0.113 + 0.831 * erosion;

    var rawOchre: vec3f = mix(vec3f(0.239, 0.043, 0.009), vec3f(0.117, 0.013, 0.004), spatter);
    var charcoal: vec3f = vec3f(0.006, 0.005, 0.007);
    var wash: vec3f = vec3f(0.839,0.511,0.283)*(0.773+0.373*salt);
    var calcite: vec3f = mix(base,wash,sat(ink.b*(0.37+0.391*mask)));
    var c: vec3f = mix(calcite,rawOchre,sat((ink.r*1.237+ink.b*(0.147+0.14*salt))*mask));
    c = mix(c, charcoal, sat(1.27 * ink.g * (0.437+0.69*mask)));

    var printZ: f32 = cellAt(p.z - 1.791, 4.0);
    var q: vec2f = vec2f(-printZ, p.y - 0.973) * 1.417;
    var hand: f32 = stencil(q + vec2f(grain - 0.5, salt - 0.5) * 0.047)*(0.417+0.831*salt);

    var spotHi: vec2f = vec2f(cellAt(p.z - 2.131, 4.0), p.y - 2.791);
    var spotLo: vec2f = vec2f(cellAt(p.z-2.817,4.0),p.y-1.057);
    var spread: vec2f = vec2f(grain-0.5,wet-0.5)*0.053;
    var dotsHi: f32 = daub(spotHi+spread,13.0);
    var dotsLo: f32 = daub(spotLo+spread,29.0);
    var stencilOchre: vec3f = vec3f(0.143, 0.017, 0.003);
    c = mix(c, stencilOchre, sat((hand*1.23+dotsHi*1.89+dotsLo*1.93)*(0.359+0.691*mask)*uniforms.ochre));
    return c * (0.56 + 0.88 * grain);
}

// Continuous mineral veins under the iron oxide. Keep all octaves locked
// to the same length of gallery as the horse and the wall relief.
// Tapered charcoal strokes and soft joins follow the local rock chart.
fn chalkLine(p: vec2f, a: vec2f, b: vec2f, thick: f32, thin: f32) -> f32 {
    var v: vec2f = b-a;
    var u: f32 = sat(dot(p-a,v)/dot(v,v));
    return length(p-a-u*v)-mix(thick,thin,u);
}
fn chalkOval(p: vec2f, center: vec2f, radii: vec2f, angle: f32) -> f32 {
    var q: vec2f = turn(p-center,angle);
    return (length(q/radii)-1.0)*min(radii.x,radii.y);
}
fn chalkJoin(a: f32, b: f32, width: f32) -> f32 {
    return min(a,b)-0.25*width*sq(sat(1.0-abs(a-b)/width));
}

// Broad iron-oxide shoulder, dark wool, a lowered poll and paired horns.
fn chalkBison(p: vec2f, soot: f32) -> vec3f {
    var d: f32 = chalkOval(p,vec2f(-14.0,7.0),vec2f(90.0,37.0),-0.133);
    d = chalkJoin(d,chalkOval(p,vec2f(-80.0,3.0),vec2f(37.0,28.0),0.13),17.0);
    d = chalkJoin(d,chalkOval(p,vec2f(37.0,16.0),vec2f(54.0,47.0),-0.23),18.0);
    d = chalkJoin(d,chalkLine(p,vec2f(-47.0,25.0),vec2f(26.0,48.0),9.0,14.0),12.0);
    d = chalkJoin(d,chalkOval(p,vec2f(88.0,13.0),vec2f(37.0,30.0),0.69),14.0);
    d = chalkJoin(d,chalkLine(p,vec2f(108.0,4.0),vec2f(133.0,-12.0),19.0,10.5),7.0);
    d = min(d,chalkLine(p,vec2f(101.0,-7.0),vec2f(111.0,-38.0),12.0,0.7));
    var hind: f32 = chalkLine(p,vec2f(-77.0,-6.0),vec2f(-98.0,-36.0),18.0,8.0);
    hind = min(hind,chalkLine(p,vec2f(-98.0,-36.0),vec2f(-126.0,-65.0),7.3,2.0));
    hind = min(hind,chalkLine(p,vec2f(-126.0,-65.0),vec2f(-119.0,-68.0),3.0,1.0));
    var fore: f32 = chalkLine(p,vec2f(47.0,-13.0),vec2f(55.0,-47.0),21.0,7.0);
    fore = min(fore,chalkLine(p,vec2f(55.0,-47.0),vec2f(77.0,-77.0),6.0,2.3));
    fore = min(fore,chalkLine(p,vec2f(77.0,-77.0),vec2f(86.0,-77.0),3.1,0.7));
    d = chalkJoin(d,min(hind,fore),12.1);

    var hair: f32 = chalkLine(p,vec2f(-107.0,14.0),vec2f(-132.0,4.0),3.1,1.7);
    hair = min(hair,chalkLine(p,vec2f(-132.0,4.0),vec2f(-148.0,21.0),2.1,0.9));
    hair = min(hair,chalkOval(p,vec2f(-150.0,26.0),vec2f(3.3,10.1),-0.117));
    var leg: f32 = chalkLine(p,vec2f(-74.0,-13.0),vec2f(-59.0,-38.0),13.0,4.1);
    leg = min(leg,chalkLine(p,vec2f(-59.0,-38.0),vec2f(-64.0,-73.0),4.7,1.3));
    leg = min(leg,chalkLine(p,vec2f(33.0,-19.0),vec2f(17.0,-42.0),9.7,5.1));
    leg = min(leg,chalkLine(p,vec2f(17.0,-42.0),vec2f(31.0,-67.0),4.1,1.7));
    var horn: f32 = chalkLine(p,vec2f(91.0,31.0),vec2f(108.0,42.0),6.7,3.9);
    horn = min(horn,chalkLine(p,vec2f(108.0,42.0),vec2f(115.0,53.0),4.1,2.1));
    horn = min(horn,chalkLine(p,vec2f(115.0,53.0),vec2f(113.0,66.0),2.1,0.1));
    horn = min(horn,chalkLine(p,vec2f(87.0,34.0),vec2f(80.0,50.0),5.1,3.3));
    horn = min(horn,chalkLine(p,vec2f(80.0,50.0),vec2f(84.0,63.0),3.3,0.1));
    var ink: f32 = min(horn,min(hair,max(leg,-d)));
    ink = min(ink,chalkLine(p,vec2f(98.0,14.0),vec2f(115.0,13.0),1.3,2.7));
    ink = min(ink,chalkOval(p,vec2f(110.0,10.0),vec2f(3.7,2.9),0.31));
    ink = min(ink,chalkOval(p,vec2f(135.0,-11.0),vec2f(3.1,4.7),0.41));
    ink = min(ink,chalkLine(p,vec2f(117.0,-12.0),vec2f(135.0,-18.0),0.17,1.7));
    ink = min(ink,chalkLine(p,vec2f(-80.0,-16.0),vec2f(-59.0,9.0),2.3,0.17));
    ink = min(ink,chalkLine(p,vec2f(-59.0,9.0),vec2f(-55.0,17.0),0.7,0.1));
    ink = min(ink,chalkLine(p,vec2f(62.0,41.0),vec2f(77.0,16.0),3.1,0.1));
    var beard: f32 = smoothstep(27.0,86.0,p.x+7.0*soot)*(1.0-smoothstep(87.0,119.0,p.x));
    var wool: f32 = beard*(1.0-smoothstep(-33.0,17.0,p.y+17.0*soot));
    var line: f32 = 1.0-smoothstep(-1.3,1.27,ink);
    var shade: f32 = max(wool,0.87*smoothstep(11.0,46.0,p.y)*beard);
    var wash: f32 = smoothstep(-24.0,13.0,p.y-8.0*soot)+0.17*bell((p.x+67.0)*0.061);
    return vec3f(d,max(line,shade*(1.0-smoothstep(-1.0,0.0,d))),sat(wash));
}

// A lighter, older ibex above the wash, its horns swept toward the rump.
fn chalkIbex(p: vec2f, soot: f32) -> vec3f {
    var d: f32 = chalkOval(p,vec2f(-13.0,1.0),vec2f(83.0,28.0),-0.117);
    d = chalkJoin(d,chalkOval(p,vec2f(-71.0,-5.0),vec2f(28.0,23.0),0.471),11.0);
    d = chalkJoin(d,chalkLine(p,vec2f(49.0,3.0),vec2f(73.0,49.0),21.0,11.7),14.7);
    d = chalkJoin(d,chalkLine(p,vec2f(75.0,52.0),vec2f(101.0,41.0),13.7,6.1),9.0);
    d = min(d,chalkLine(p,vec2f(72.0,54.0),vec2f(51.0,60.0),5.0,0.17));
    d = min(d,chalkLine(p,vec2f(87.0,39.0),vec2f(85.0,23.0),4.1,0.17));
    d = min(d,chalkLine(p,vec2f(-89.0,6.0),vec2f(-106.0,23.0),5.7,0.17));
    var leg: f32 = chalkLine(p,vec2f(44.0,-1.0),vec2f(83.0,-18.0),11.3,4.3);
    leg = min(leg,chalkLine(p,vec2f(83.0,-18.0),vec2f(104.0,-56.0),4.7,1.3));
    leg = min(leg,chalkLine(p,vec2f(-63.0,-11.0),vec2f(-81.0,-39.0),13.1,6.1));
    leg = min(leg,chalkLine(p,vec2f(-81.0,-39.0),vec2f(-117.0,-58.0),5.3,0.7));
    d = chalkJoin(d,leg,12.0);
    var ink: f32 = chalkLine(p,vec2f(-71.0,-17.0),vec2f(-109.0,-26.0),6.7,2.9);
    ink = min(ink,chalkLine(p,vec2f(-109.0,-26.0),vec2f(-133.0,-23.0),2.7,0.7));
    ink = min(ink,chalkLine(p,vec2f(43.0,4.0),vec2f(79.0,3.0),7.9,3.1));
    ink = min(ink,chalkLine(p,vec2f(79.0,3.0),vec2f(113.0,-9.0),3.1,0.91));
    ink = max(ink,-d);
    for (var j: i32 = 0; j<2; j++) {
        var f: f32 = f32(j);
        var q: vec2f = p-vec2f(6.0*f,2.0*f);
        var horn: f32 = chalkLine(q,vec2f(71.0,59.0),vec2f(52.0,87.0),4.3,4.1);
        horn = min(horn,chalkLine(q,vec2f(52.0,87.0),vec2f(18.0,98.0+8.0*f),4.1,2.9));
        horn = min(horn,chalkLine(q,vec2f(18.0,98.0+8.0*f),vec2f(-19.0,93.0+13.0*f),3.1,1.7));
        horn = min(horn,chalkLine(q,vec2f(-19.0,93.0+13.0*f),vec2f(-46.0,74.0+16.0*f),1.9,0.11));
        ink = min(ink,horn);
    }
    ink = min(ink,chalkOval(p,vec2f(81.0,53.0),vec2f(3.7,2.9),0.13));
    ink = min(ink,chalkLine(p,vec2f(93.0,39.0),vec2f(104.0,41.0),0.1,2.1));
    ink = min(ink,chalkLine(p,vec2f(-89.0,4.0),vec2f(-69.0,-8.0),2.7,0.17));
    ink = min(ink,chalkLine(p,vec2f(63.0,17.0),vec2f(71.0,34.0),0.1,3.1));
    var wash: f32 = smoothstep(-7.0,19.0,p.y+6.0*soot);
    return vec3f(d,1.0-smoothstep(-1.71,1.73,ink),wash*0.81);
}

fn reverseFresco(base: vec3f, p: vec3f, grain: f32, wet: f32) -> vec3f {
    if (p.y<0.49 || p.y>3.31 || uniforms.ochre<=0.0) { return base; }
    var scuff: f32 = tile(p.yz*31.0+vec2f(4.19*p.x,0.0),372.0);
    var salt: f32 = tile(p.zy*67.0,804.0);
    var chalk: f32 = tile(p.zy*6.0,72.0);
    var soot: f32 = tile(p.zy*vec2f(43.0,7.0),516.0);
    var ripple: vec2f = vec2f(grain-0.5,scuff-0.5)*0.031+vec2f(chalk-0.5,salt-0.5)*0.017;
    var q: vec2f = vec2f(cellAt(p.z-2.071,12.0),p.y-1.739)+ripple;
    var mark: vec3f = vec3f(100.0,0.0,0.0);
    var age: f32 = 1.0;
    if (abs(q.x)<1.91 && abs(q.y)<1.147) {
        mark = chalkBison(turn(q,0.073)*91.0,soot);
    }
    var goat: vec2f = vec2f(-cellAt(p.z-6.597,12.0),p.y-1.573)+ripple;
    if (abs(goat.x)<1.71 && abs(goat.y)<1.39) {
        mark = chalkIbex(turn(goat,-0.097)*91.0,soot);
        age = 0.877;
    }
    var ground: f32 = 1.0-smoothstep(-1.0,1.39,mark.x);
    var outline: f32 = bell((mark.x+1.17*grain-0.39)/(1.71+2.41*chalk));
    var powder: f32 = max(mark.y,outline*(0.571+0.531*soot));
    var pores: f32 = smoothstep(0.231,0.593,0.371*salt+0.29*grain+0.29*scuff+0.131*wet);
    var tint: f32 = uniforms.ochre*age*(0.211+0.79*pores);
    var wash: vec3f = mix(vec3f(0.123,0.017,0.007),vec3f(0.413,0.071,0.013),chalk);
    var bone: vec3f = vec3f(0.951,0.691,0.417)*(0.671+0.53*scuff);
    var c: vec3f = mix(base,bone,sat(ground*tint*0.831));
    c = mix(c,wash,sat(ground*tint*(0.19+1.071*mark.z)));
    c = mix(c,vec3f(0.009,0.006,0.007),sat(powder*(0.77+0.39*pores)*age*uniforms.ochre));
    // Hand-blown oxide and a loose track of thumb marks occupy the gap.
    var palm: vec2f = vec2f(cellAt(p.z-9.739,12.0),p.y-1.827)+ripple;
    var hand: f32 = stencil(turn(palm,-0.479)*0.877);
    hand += 0.81*stencil(turn(palm-vec2f(0.71,0.477),0.73)*vec2f(-1.171,1.171));
    var dots: f32 = daub(vec2f(cellAt(p.z-4.34,12.0),p.y-1.471)+ripple,27.0);
    dots += daub(vec2f(cellAt(p.z-11.429,12.0),p.y-1.113)+ripple,49.0);
    dots += 0.831*daub(vec2f(cellAt(p.z-5.11,12.0),p.y-2.431)+ripple,19.0);
    return mix(c,vec3f(0.237,0.031,0.004)*(0.69+0.59*soot),sat((hand+dots)*uniforms.ochre*(0.51+0.611*pores)));
}

fn weathering(p: vec3f) -> vec4f {
    var poolBand: f32 = 1.0-smoothstep(0.39,1.171,p.y);
    var bedding: vec2f = vec2f(0.617*p.x+0.931*p.y,p.z+0.373*p.x-0.301*p.y);
    var flint: f32 = mineral(bedding,9.0);
    var warp: vec2f = bedding+vec2f(0.131*flint,0.071*flint);
    var chalk: f32 = mineral(warp,37.0);
    var chip: vec2f = volumeAt(p*(13.0/12.0)+vec3f(0.117*chalk));
    var speck: vec2f = volumeAt(p*(97.0/12.0)+vec3f(0.147*flint));
    var split: f32 = abs(0.493-(0.619*flint+0.381*chalk));
    var line: f32 = 1.0-smoothstep(0.0011,0.013,split+0.011*(chip.x-0.47));
    var vein: f32 = 1.0-smoothstep(0.003,0.031,abs(chalk-0.341+0.183*(flint-0.41)));
    var micro: f32 = tile(warp*273.0,3276.0);
    var pores: f32 = sat(0.437+1.37*(speck.x-0.431)+0.617*(micro-0.471));
    var grit: f32 = 0.517*chip.x+0.317*chalk+0.371*pores;
    var wet: f32 = sat(0.49*poolBand+0.34*chip.x+0.63*flint+0.271*grit);
    return vec4f(grit,flint,wet,0.687*line+0.277*vein);
}
fn fireVisibility(p: vec3f, dir: vec3f, id: i32) -> vec2f {
    var shadow: f32 = 1.0;
    var ambient: f32 = 1.0;
    for (var j: i32 = 0; j<4; j++) {
        var d: f32 = 0.039+0.093*sq(f32(j));
        var u: vec3f = p+dir*d;
        var height: f32 = -u.x;
        if (id==1) { height = u.y; }
        if (id==2) { height = -u.y; }
        if (id==3) { height = u.x; }
        var gap: f32 = height-stone(chart(u,id),id);
        shadow = min(shadow,smoothstep(-0.121,0.191,gap/d));
        ambient = min(ambient,0.19+0.81*smoothstep(-0.537,0.357,gap/d));
    }
    return vec2f(shadow,ambient);
}

fn shaft(p: vec3f) -> f32 {
    var portal: vec2f = p.xz+vec2f(0.163,0.273)*(5.617-p.y);
    if (portal.x< -0.583 || portal.x>1.923) { return 0.0; }
    var gap: f32 = fissure(portal);
    var stria: f32 = tile(portal*vec2f(31.0,2.0),24.0);
    return smoothstep(-0.191,0.123,gap)*(0.447+0.79*stria);
}
fn horseRiftSky(p: vec3f, ray: vec3f, t: f32, sky: vec3f) -> vec3f {
    let dir: vec3f = normalize(ray);
    let el: f32 = max(dir.y, 0.0);
    let sunDir: vec3f = normalize(vec3f(0.163, 1.0, 0.273));
    let sunAng: f32 = acos(clamp(dot(dir, sunDir), -1.0, 1.0));

    // Pinch-free curved overhead cloud shell (looping 2*pi-periodic drift, zero zenith streak).
    let tShell: f32 = sqrt(144.0 * el * el + 25.0) - 12.0 * el;
    let shellUV: vec2f = dir.xz * tShell;
    let drift: vec2f = vec2f(0.18 * sin(t), 0.14 * cos(t));
    let cA: f32 = mineral(shellUV * 2.2 + drift, 24.0);
    let cB: f32 = mineral(turn(shellUV, 0.37) * 4.4 - drift * 0.7 + vec2f(0.45 * cA), 36.0);
    let clouds: f32 = smoothstep(0.34, 0.76, 0.62 * cA + 0.38 * cB);

    var dome: vec3f = mix(sky * vec3f(1.95, 1.85, 1.65), sky * vec3f(0.95, 1.28, 1.72), smoothstep(0.12, 0.92, el));
    let cloudCol: vec3f = sky * vec3f(2.35, 2.22, 1.98) + vec3f(0.42, 0.36, 0.26) * uniforms.skylight * exp(-2.4 * sunAng);
    dome = mix(dome, cloudCol, 0.58 * clouds);
    dome += vec3f(0.68, 0.64, 0.52) * uniforms.skylight * exp(-5.4 * sunAng);

    // Backlit mossy canyon-rim foliage framing the jagged karst skylight lip.
    let lipDist: f32 = max(0.0, fissure(p.xz));
    let lipBand: f32 = exp(-lipDist * 14.0);
    let fern: f32 = mineral(p.xz * 7.5 + vec2f(0.06 * sin(t), 0.04 * cos(t)), 48.0);
    let frond: f32 = smoothstep(0.46, 0.72, fern) * lipBand;
    let rimLeaf: vec3f = mix(vec3f(0.025, 0.055, 0.032), vec3f(0.24, 0.34, 0.16) * uniforms.skylight, 0.35 + 0.65 * exp(-3.2 * sunAng));
    dome = mix(dome, rimLeaf, 0.72 * frond);
    return dome + sky * 0.28 * lipBand;
}

fn horseJoinAO(p: vec3f, id: i32, origJoinAO: f32, viewW: f32) -> f32 {
    if (viewW <= 0.0) { return origJoinAO; }
    var ao: f32 = origJoinAO;
    if (id == 3 && p.y > 2.019) {
        let clearTop: f32 = -stone(chart(p, 2), 2) - p.y;
        ao = min(ao, smoothstep(0.0, 0.451, clearTop));
    } else if (id == 2 && p.x < -1.1) {
        let clearLeft: f32 = p.x - stone(chart(p, 3), 3);
        ao = min(ao, smoothstep(0.0, 0.451, clearLeft));
    }
    if ((id == 0 || id == 3) && p.y < 1.15) {
        let clearFloor: f32 = p.y - stone(chart(p, 1), 1);
        ao = min(ao, 0.35 + 0.65 * smoothstep(0.0, 0.42, clearFloor));
    } else if (id == 1) {
        if (p.x > 0.75) {
            let clearR: f32 = -stone(chart(p, 0), 0) - p.x;
            ao = min(ao, 0.38 + 0.62 * smoothstep(0.0, 0.52, clearR));
        } else if (p.x < -0.75) {
            let clearL: f32 = p.x - stone(chart(p, 3), 3);
            ao = min(ao, 0.38 + 0.62 * smoothstep(0.0, 0.52, clearL));
        }
    }
    return mix(origJoinAO, ao, viewW);
}

fn horseWarmBounce(p: vec3f, normal: vec3f, id: i32, vis: vec2f, glow: f32, joinAO: f32) -> vec3f {
    let dz: f32 = cellAt(p.z - (camera().z + 0.95), 12.0);
    let along: f32 = exp(-0.072 * dz * dz);
    let bounceDir: vec3f = normalize(vec3f(2.85 - p.x, 1.38 - p.y, -dz * 0.45));
    let faceWall: f32 = sat(dot(normal, bounceDir) * 0.85 + 0.15);
    let heightBand: f32 = bell((p.y - 1.42) * 0.62);
    var backFocus: f32 = 0.24;
    if (id == 3) { backFocus = 1.0; }
    else if (id == 2) { backFocus = 0.55 * sat(-normal.y * 0.7 + 0.3); }
    else if (id == 1) { backFocus = 0.38 * sat(normal.y); }
    let floorUp: f32 = sat(-normal.y) * exp(-max(0.0, p.y - 0.4) * 0.62) * (0.35 + 0.65 * along);
    var warm: vec3f = vec3f(1.52, 0.68, 0.24) * uniforms.torch * glow * backFocus * faceWall * (0.28 + 0.72 * along) * (0.38 + 0.62 * heightBand) * (0.32 + 0.68 * vis.y);
    warm += vec3f(0.84, 0.36, 0.12) * uniforms.torch * glow * floorUp * vis.y;
    return warm * (0.45 + 0.55 * joinAO);
}

fn horseGrazingWet(p: vec3f, ray: vec3f, normal: vec3f, r: vec3f, sky: vec3f, key: vec3f, vis: vec2f,
                   light: f32, wet: f32, grain: f32, poolBand: f32, joinAO: f32, glow: f32) -> vec3f {
    let fres: f32 = pow(max(0.0001, 1.0 - sat(dot(-ray, normal))), 3.4);
    let damp: f32 = pow(max(0.0001, wet), 3.6) * (0.35 + 0.65 * grain) * (0.42 + 0.58 * joinAO);
    let riftSpec: f32 = pow(max(0.0001, sat(dot(r, key))), 6.0) * (0.32 + 0.88 * light)
                      + 0.45 * pow(max(0.0001, sat(r.y)), 3.2) * (0.22 + 0.78 * light);
    let coolWet: vec3f = sky * (0.58 * riftSpec + (0.26 + 0.54 * light) * fres) * (0.45 + 0.55 * poolBand);
    let dz: f32 = cellAt(p.z - (camera().z + 0.95), 12.0);
    let bounceDir: vec3f = normalize(vec3f(2.85 - p.x, 1.38 - p.y, -dz * 0.45));
    let warmSpec: f32 = pow(max(0.0001, sat(dot(r, bounceDir))), 14.0) * exp(-0.08 * dz * dz);
    let warmWet: vec3f = vec3f(1.28, 0.58, 0.21) * uniforms.torch * glow * (0.42 * warmSpec + 0.16 * fres * (0.35 + 0.65 * poolBand)) * (0.25 + 0.75 * vis.y);
    return (coolWet + warmWet) * damp;
}

fn shade(eye: vec3f, ray: vec3f, hit: vec2f) -> vec3f {
    let p: vec3f = eye + ray * hit.x;
    let t: f32 = cycle();
    let sky: vec3f = vec3f(0.221, 0.429, 0.731) * uniforms.skylight;
    let viewW: f32 = sat(horseView());
    // Backscattered light wraps the high edge of the opening.
    var daylight: vec3f = vec3f(0.0);
    var scatter: f32 = 0.0;
    if (p.y > 4.39 && (hit.y == 6.0 || hit.y == 2.0)) {
        let mineralRim: f32 = sat(0.481 + 3.19 * fissure(p.xz));
        let cloud: f32 = volumeAt(p / 3.0 + vec3f(0.0, fract(uniforms.time), 0.0)).x;
        let edge: f32 = 0.5 * cloud + 0.5 * tile(p.xz * 17.0, 204.0);
        daylight = sky * (1.391 + 1.911 * edge + 1.711 * mineralRim);
        if (hit.y == 6.0) {
            if (viewW <= 0.0) { return daylight; }
            return mix(daylight, horseRiftSky(p, ray, t, sky), viewW);
        }
        let depth: f32 = 5.617 - p.y;
        scatter = exp(-depth * (6.91 + 8.31 * edge));
        scatter += 0.113 * bell(depth * 2.31) * (0.617 + cloud);
        scatter = sat(scatter);
        if (viewW > 0.0) {
            daylight = mix(daylight, horseRiftSky(p, ray, t, sky) * 0.92, 0.65 * viewW);
        }
    }
    if (hit.y == 6.0 && viewW > 0.0) {
        let origFar: vec3f = sky * (0.071 + 0.397 * bell((p.y - 1.071) * 1.61));
        return mix(origFar, horseRiftSky(p, ray, t, sky), viewW);
    }
    if (hit.y >= 4.0) {
        var farCol: vec3f = sky * (0.071 + 0.397 * bell((p.y - 1.071) * 1.61));
        if (viewW > 0.0) {
            let deepCave: vec3f = sky * (0.062 + 0.34 * bell((p.y - 1.15) * 1.45)) + vec3f(0.085, 0.038, 0.015) * uniforms.torch * bell((p.y - 0.85) * 1.1);
            farCol = mix(farCol, deepCave, viewW);
        }
        return farCol;
    }
    let id: i32 = i32(hit.y);
    let n: vec3f = normalAt(p, id, hit.x);
    let crust: vec4f = weathering(p);
    var grain: f32 = crust.x;
    let flint: f32 = crust.y;
    var wet: f32 = crust.z;
    let chip: vec2f = volumeAt(p * (107.0 / 12.0));
    var bump: vec3f = vec3f(grain - 0.53, chip.y * 0.09, chip.x - 0.51);
    if (id == 1) {
        let sand: f32 = tile(vec2f(p.x * 131.0 + 37.0 * p.y, p.z * 147.0 + 117.0 * p.y), 1764.0);
        grain = sat(0.51 + 1.453 * (grain - 0.531) + 0.271 * (sand - 0.5));
        bump = vec3f(grain - 0.5, chip.y * 0.19, chip.x + 0.67 * sand - 0.821) * 1.531;
        wet *= 0.79 + 0.21 * smoothstep(0.23, 0.71, grain + 0.31 * (sand - 0.5));
    }
    let normal: vec3f = normalize(n + 0.317 * bump);
    var base: vec3f = mix(vec3f(0.199, 0.111, 0.063), vec3f(0.879, 0.681, 0.537), smoothstep(0.29, 0.719, 0.611 * flint + 0.391 * grain));
    // Fade the paint into the overhang using clearance from the opposite
    // chart. Shadow the crease from either face with the same falloff.
    var joinAO: f32 = 1.0;
    var marble: f32 = smoothstep(1.713, 2.951, p.x) * (1.0 - smoothstep(2.579, 3.731, p.y));
    if (id == 0) {
        if (p.y > 2.019) {
            let clearance: f32 = -stone(chart(p, 2), 2) - p.y;
            joinAO = smoothstep(0.0, 0.451, clearance);
        }
        base = mix(base, pigmentRefined(base, p, grain, wet), 0.317 + 0.683 * joinAO);
    } else if (id == 2) {
        if (p.x > 1.471) {
            let clearance: f32 = -stone(chart(p, 0), 0) - p.x;
            joinAO = smoothstep(0.0, 0.451, clearance);
        }
    }
    if (viewW > 0.0) {
        joinAO = horseJoinAO(p, id, joinAO, viewW);
        if (id == 3) {
            let backFace: f32 = smoothstep(1.45, 2.85, -p.x) * (1.0 - smoothstep(2.65, 3.85, p.y));
            marble = mix(marble, max(marble, 0.78 * backFace), viewW);
        } else if (id == 1 || id == 2) {
            marble = mix(marble, max(marble, 0.26), viewW);
        }
    }
    if (id==3 && rigChanged()) {
        base = mix(base,reverseFresco(base,p,grain,wet),horseView());
    }
    base *= (0.317 + 0.683 * marble) * (0.473 + 0.527 * joinAO);
    base *= (0.287 + 1.131 * grain) * (1.0 - 0.863 * crust.w);

    let flame: vec3f = camera() + vec3f(1.571 + 0.11 * cos(5.0 * t), -0.119 + 0.157 * sin(3.0 * t), 1.231 + 0.317 * cos(4.0 * t));
    let l: vec3f = flame - p;
    let dir: vec3f = normalize(l);
    let vis: vec2f = fireVisibility(p, dir, id);
    let glow: f32 = 0.937 + 0.051 * sin(t * 11.0) + 0.037 * sin(21.0 * t + 1.41) + 0.021 * cos(43.0 * t);
    let diffuse: f32 = sat(dot(normal, dir));
    let lit: f32 = diffuse * vis.x + 0.193 * vis.y;
    var bias: f32 = 0.181 + 0.819 * smoothstep(2.031, 3.39, p.x + 0.471);
    if (viewW > 0.0 && id == 3) {
        bias = mix(bias, max(bias, 0.56), viewW);
    }
    let fire: vec3f = vec3f(15.39, 8.417, 3.31) * uniforms.torch * glow / (1.131 + dot(l, l));
    var bounced: vec3f = vec3f(0.239, 0.119, 0.061) * uniforms.torch * vis.y;
    let further: f32 = bell((hit.x - 5.71) * 0.53);
    bounced += vec3f(1.11, 0.413, 0.111) * further * uniforms.torch;
    let spill: f32 = smoothstep(1.173, 2.571, abs(p.y - 1.491));
    let dark: f32 = (1.0 - 0.781 * spill) * (0.239 + 0.761 * smoothstep(0.317, 1.073, p.y));
    let light: f32 = shaft(p);
    let key: vec3f = normalize(vec3f(0.163, 1.0, 0.273));
    let blue: f32 = sat(dot(normal, key) + 0.137);
    let r: vec3f = reflect(ray, normal);
    let rim: f32 = pow(sat(dot(r, normalize(vec3f(-0.271, 0.191, 0.771)))), 7.3);
    let fres: f32 = pow(1.0 - sat(dot(-ray, normal)), 3.0);
    let shine: f32 = pow(sat(dot(r, dir)), 47.0);
    let poolBand: f32 = bell((p.y - 0.391) * 2.19);
    var oil: f32 = pow(wet, 7.0) * (0.081 + 1.493 * poolBand + 0.231 * spill);
    if (id == 1) { oil *= 0.49 + 0.791 * grain; }
    let dist: f32 = smoothstep(3.31, 11.31, hit.x);
    var cool: vec3f = sky * (0.013 + blue * (1.171 * light + 0.593 * dist) + 0.093 * dist);
    var gloss: vec3f = fire * (0.121 * shine * vis.x + 0.013 * fres);
    gloss += sky * (0.47 * rim + 0.391 * light * fres + 0.039 * poolBand * fres);
    var heat: vec3f = (fire * lit + bounced) * dark * (0.297 + 0.703 * bias);
    let rake: f32 = smoothstep(0.17, 0.661, abs(normal.x));
    let pendant: vec3f = mix(sky * 0.691, vec3f(0.657, 0.271, 0.051) * uniforms.torch, smoothstep(-0.21, 0.39, normal.x));
    let overhang: f32 = smoothstep(2.239, 3.431, p.y) * (0.231 + 0.769 * wet);
    let collar: f32 = (0.117 + 0.237 * fres) * rake * (0.39 + grain);
    let caveFire: f32 = smoothstep(1.939, 2.487, p.x) * bell((p.y - 0.263) * 5.317) * uniforms.torch * bell((p.z - camera().z - 0.391) * 1.63);
    let foot: f32 = smoothstep(0.17, 0.43, p.y) * (1.0 - smoothstep(0.61, 0.93, p.y));
    heat *= 1.0 - 0.617 * foot * sat(1.0 - normal.y);
    let back: f32 = bell((p.y - 1.3) * 0.877) * dist;
    cool += sky * (0.317 + 0.731 * rim) * back;
    gloss += sky * dist * (0.231 * rim + 0.197 * fres);
    if (id == 1) { heat += uniforms.torch * vec3f(1.831, 0.661, 0.191) * sat(normal.y); }
    let lower: vec3f = vec3f(0.663, 0.217, 0.047) * poolBand * oil * (0.059 + 0.337 * shine) * uniforms.torch;
    var extraWet: vec3f = vec3f(0.0);
    if (viewW > 0.0) {
        heat += horseWarmBounce(p, normal, id, vis, glow, joinAO) * viewW;
        cool += sky * (0.085 + 0.26 * light) * sat(normal.y * 0.5 + 0.5) * joinAO * (0.35 + 0.65 * vis.y) * viewW;
        extraWet = horseGrazingWet(p, ray, normal, r, sky, key, vis, light, wet, grain, poolBand, joinAO, glow) * viewW;
    }
    let color: vec3f = base * (cool + heat + vec3f(0.014)) + gloss * oil + lower + extraWet + vec3f(1.813, 0.397, 0.061) * caveFire * (0.037 + 0.971 * grain) + pendant * overhang * (collar + 0.411 * rim);
    return mix(color, daylight, scatter);
}

fn veil(eye: vec3f, ray: vec3f, hit: vec2f, color: vec3f) -> vec3f {
    var farZ: f32 = min(hit.x,18.9);
    var away: f32 = horseView();
    if (farZ<mix(3.0,0.39,away) || (away<=0.0 && ray.x>0.411)) { return color; }
    var through: f32 = 1.0;
    var sum: vec3f = vec3f(0.0);
    var span: f32 = farZ/14.0;
    var t: f32 = fract(uniforms.time);
    var sky: vec3f = vec3f(0.191,0.361,0.577)*uniforms.skylight;
    for (var i: i32 = 0; i<14; i++) {
        var d: f32 = (f32(i)+0.5)*span;
        var p: vec3f = eye+d*ray;
        var q: vec3f = p*vec3f(0.117,0.193,0.08333333333)-vec3f(t,0.0,0.0);
        var vapor: vec2f = volumeAt(q);
        var wet: f32 = bell((p.y-0.731)*1.513);
        var fog: f32 = smoothstep(0.27,0.711,vapor.x+0.131*wet);
        var beam: f32 = shaft(p)*smoothstep(1.791,5.31,d);
        var density: f32 = (0.071+0.143*wet+0.073*beam)*fog;
        var a: f32 = 1.0-exp(-density*span);
        var second: f32 = smoothstep(5.0,11.71,d);
        var cloud: f32 = smoothstep(0.271,0.733,vapor.x+0.071*vapor.y);
        var source: vec3f = sky*(0.073+1.511*beam+0.053*wet);
        source += vec3f(0.437,0.671,0.941)*uniforms.skylight*second*(0.079+0.913*cloud)*(wet+0.271);
        if (away>0.0) {
            var pulse: f32 = cycle();
            var flame: vec3f = eye+vec3f(1.571+0.11*cos(5.0*pulse),-0.119+0.157*sin(3.0*pulse),1.231+0.317*cos(4.0*pulse));
            var delta: vec3f = flame-p;
            var glow: f32 = 0.937+0.051*sin(pulse*11.0)+0.037*sin(21.0*pulse+1.41)+0.021*cos(43.0*pulse);
            var falloff: f32 = 1.0/(0.491+dot(delta,delta));
            var scatter: f32 = smoothstep(0.027,0.651,vapor.y)*falloff*(0.21+0.79*cloud);
            source += vec3f(2.67,1.127,0.419)*uniforms.torch*away*glow*scatter;
        }
        sum += source*a*through;
        through *= 1.0-a;
    }
    var blend: f32 = smoothstep(3.0,6.31,farZ)*(1.0-smoothstep(0.191,0.411,ray.x));
    blend = mix(blend,smoothstep(0.39,4.19,farZ),away);
    return mix(color,sum+through*color,blend);
}
// Mirror the gallery across the pool. Each drop expands into a fading
// packet of capillaries. Both the drop positions and the wave slope wrap.
fn poolRefined(eye: vec3f, ray: vec3f, depth: f32) -> vec4f {
    var p: vec3f = eye+ray*depth;
    var t: f32 = cycle();
    var q: vec2f = p.xz*vec2f(1.0,3.0);
    var surge: f32 = tile(q*3.5-vec2f(0.0,0.331*sin(t)),126.0);
    var choppy: f32 = tile(q*6.5+vec2f(0.317*cos(t*2.0),0.491*sin(t)),234.0);
    var cell: vec2f = floor(p.xz);
    var seed: f32 = hashCell(vec2i(vec2f(cell.x,cell.y-12.0*floor(cell.y/12.0))));
    var age: f32 = fract(5.0*fract(uniforms.time)+seed*41.3);
    var delta: vec2f = fract(p.xz)-vec2f(0.37+0.26*seed,0.51+0.11*cos(73.1*seed));
    var radius: f32 = length(delta);
    var s: f32 = radius-0.359*age;
    var ring: f32 = sin(s*229.7)*bell(s*17.0)*sq(sin(3.14159*age))*smoothstep(0.17,0.67,seed);
    var ripple: vec2f = 0.017*ring*delta/max(0.011,radius);
    var n: vec3f = normalize(vec3f(0.017*(surge-0.5)+ripple.x,1.0,0.027*(choppy-0.5)+ripple.y));
    var motion: f32 = horseView();
    if (motion>0.0) {
        // Average the shortest wave packets across the projected footprint.
        var footprint: f32 = depth*rigFov()/max(1.0,min(uniforms.resolution.y,1.23*uniforms.resolution.x)*max(0.049,-ray.y));
        var packet: f32 = 1.0-smoothstep(0.0061,0.0261,footprint);
        var swell: f32 = 1.0-smoothstep(0.043,0.191,footprint);
        var reach: f32 = 1.0-smoothstep(0.077,0.31,footprint);
        var current: vec2f = vec2f(0.023*(surge-0.5)*reach,0.034*(choppy-0.5)*swell);
        var phase: f32 = 5.235987756*p.z+3.11*p.x+2.0*t+0.77*surge;
        var secondary: f32 = 2.617993878*p.z-5.23*p.x-3.0*t+1.23*choppy;
        current += vec2f(0.0036,0.004)*sin(phase)*reach;
        current += vec2f(-0.004,0.002)*sin(secondary)*reach;
        current += ripple*packet;
        // Limit local slope at grazing incidence so the bounce exits the pool.
        current = mix(n.xz/n.y,current,motion);
        var slope: f32 = max(0.00001,length(current));
        current *= min(1.0,0.461*max(0.0001,-ray.y)/slope);
        n = normalize(vec3f(current.x,1.0,current.y));
    }
    var fresnel: f32 = 0.147+0.791*pow(1.0-sat(-dot(ray,n)),3.0);
    var edge: f32 = smoothstep(0.0,0.141,0.163-stone(chart(p,1),1));
    return vec4f(reflect(ray,n),uniforms.pools*(fresnel+0.37)*(0.59+0.41*edge));
}

fn poolFire(eye: vec3f, p: vec3f, dir: vec3f, reach: f32) -> vec3f {
    var motion: f32 = horseView();
    if (motion<=0.0 || uniforms.torch<=0.0 || uniforms.pools<=0.0) { return vec3f(0.0); }
    var t: f32 = cycle();
    var flame: vec3f = eye+vec3f(1.571+0.11*cos(5.0*t),-0.119+0.157*sin(3.0*t),1.231+0.317*cos(4.0*t));
    var gap: vec3f = flame-p;
    var d: f32 = dot(gap,dir);
    if (d<0.001 || d>reach+0.091) { return vec3f(0.0); }
    var miss: vec3f = gap-dir*d;
    var visible: f32 = smoothstep(-0.091,0.031,reach-d);
    var heat: f32 = 0.937+0.051*sin(t*11.0)+0.037*sin(21.0*t+1.41)+0.021*cos(43.0*t);
    var scale: f32 = 0.039+0.013*d;
    var radial: vec3f = miss*vec3f(1.0,0.51,1.0)/scale;
    var spot: f32 = dot(radial,radial);
    var fire: vec3f = vec3f(2.63,1.21,0.31)*exp(-spot);
    fire += vec3f(0.277,0.093,0.021)*exp(-0.097*spot);
    return fire*(motion*visible*uniforms.torch*uniforms.pools*heat/(1.0+0.131*d*d));
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var record: vec4f = gatherHit(uv);
    var h: vec2f = record.xy;
    var c: vec3f = vec3f(0.0);
    var z: f32 = h.x;
    var origin: vec3f = eye;
    var dir: vec3f = ray;
    var gain: f32 = 1.0;
    if (record.z<0.0) {
        z = (eye.y-0.163)/min(-0.0001,ray.y);
        var bounce: vec4f = poolRefined(eye,ray,-z);
        origin = eye-ray*z;
        dir = bounce.xyz;
        gain = bounce.w;
    }
    c = shade(origin,dir,h);
    if (record.w>0.0 && record.w<1.0) {
        var upper: f32 = smoothstep(4.51,5.551,origin.y+dir.y*h.x);
        var lip: vec3f = vec3f(0.073,0.163,0.27)*uniforms.skylight;
        if (h.y==6.0) { c = mix(lip,c,mix(sq(record.w),1.0,upper)); }
        else { c = mix(c,lip*4.1,record.w*(1.0-upper)); }
    }
    if (z<0.0) {
        c = vec3f(0.013,0.009,0.009)+c*gain/(vec3f(1.0)+0.419*c);
        c += poolFire(eye,origin,dir,h.x);
        h = vec2f(-z,5.0);
    }
    return vec4f(veil(eye,ray,h,c),z);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
