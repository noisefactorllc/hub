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
@group(0) @binding(1) var rockTex: texture_2d<f32>;
@group(0) @binding(2) var ridgeTex: texture_2d<f32>;
@group(0) @binding(3) var rimTex: texture_2d<f32>;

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


@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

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

// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
fn cutPatch(h: vec4f, uv: vec2f, vel: vec2f, height: f32, dy: f32, span: f32, roaming: bool) -> f32 {
    if (height+min(dy,0.0)*span>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
    var sl: vec2f = h.yz-vec2f(h.x);
    var twist: f32 = h.x-h.y-h.z+h.w;
    var c: f32 = height-h.x-dot(uv,sl)-twist*uv.x*uv.y;
    if (c<=0.0) { return 0.0; }
    var m: f32 = dy-dot(vel,sl)-twist*dot(uv,vel.yx);
    var q: f32 = -twist*vel.x*vel.y;
    var disc: f32 = m*m-4.0*q*c;
    if (disc>=0.0) {
        if (roaming && m>0.0 && q<0.0) {
            var later: f32 = (m+sqrt(disc))/(-2.0*q);
            if (later<=span) { return later; }
            return 100.0;
        }
        var denom: f32 = sqrt(disc)-m;
        if (denom>0.0000001) {
            var root: f32 = 2.0*c/denom;
            if (root<=span) { return root; }
        }
    }
    return 100.0;
}

fn corners(cell: vec2i, index: i32) -> vec4f {
    var j: i32 = (cell.y+3072)%768;
    var k: i32 = (j+1)%768;
    var i: i32 = cell.x;
    return vec4f(textureLoad(rockTex,vec2i(i,j),0)[index],textureLoad(rockTex,vec2i(i+1,j),0)[index],
                textureLoad(rockTex,vec2i(i,k),0)[index],textureLoad(rockTex,vec2i(i+1,k),0)[index]);
}

// Snap the crossed edge to the entering cell instead of nudging the ray.
// At a nearly parallel edge a time nudge can round back to the same texel.
fn nextCaveCell(origin: vec2f, velocity: vec2f, dir: vec2f, blockId: vec2f, spanCells: f32, edge: vec2f, atT: f32) -> vec2f {
    var lower: vec2f = blockId*spanCells;
    var upper: vec2f = lower+vec2f(spanCells-1.0);
    var atEdge: vec2f = clamp(floor(origin+velocity*atT),lower,upper);
    if (edge.x<=atT) { atEdge.x = lower.x+dir.x*(spanCells+1.0)-1.0; }
    if (edge.y<=atT) { atEdge.y = lower.y+dir.y*(spanCells+1.0)-1.0; }
    return atEdge;
}

fn contact(coord: vec2f, direction: vec2f, h0: f32, dy: f32, index: i32, start: f32, end: f32, roaming: bool) -> f32 {
    var origin: vec2f = coord*64.0;
    var velocity: vec2f = direction*64.0;
    var dir: vec2f = step(vec2f(0.0),velocity);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(0.0000001));
    var a: f32 = max(0.0001,start);
    if (roaming) { inv = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(1.0e-20)); }
    var cursor: vec2f = floor(origin+velocity*a);
    var checkTo: f32 = 0.0;
    var verifyTo: f32 = 0.0;
    for (var k: i32 = 0; k<1728; k++) {
        if (a>=end || (!roaming && k>=247)) { break; }
        var g: vec2f = origin+velocity*(a+0.000011);
        if (roaming) { g = cursor; }
        if (g.x<0.0 || g.x>=512.0) { break; }
        if (a>=checkTo-0.000001) {
            var blockId: vec2f = floor(g/16.0);
            var edge: vec2f = ((blockId+dir)*16.0-origin)*inv;
            checkTo = min(end,min(edge.x,edge.y));
            var roof: f32 = textureLoad(rimTex,vec2i(i32(blockId.x),(i32(blockId.y)+192)%48),0)[index];
            if (h0+min(dy*a,dy*checkTo)>roof) {
                if (roaming) {
                    cursor = nextCaveCell(origin,velocity,dir,blockId,16.0,edge,checkTo);
                    a = max(a,checkTo);
                } else { a = max(a+0.000009,checkTo); }
                continue;
            }
        }
        if (a>=verifyTo-0.000001) {
            var blockId: vec2f = floor(g*0.25);
            var edge: vec2f = ((blockId+dir)*4.0-origin)*inv;
            verifyTo = min(end,min(edge.x,edge.y));
            var roof: f32 = textureLoad(ridgeTex,vec2i(i32(blockId.x),(i32(blockId.y)+768)%192),0)[index];
            if (h0+min(dy*a,dy*verifyTo)>roof) {
                if (roaming) {
                    cursor = nextCaveCell(origin,velocity,dir,blockId,4.0,edge,verifyTo);
                    a = max(a,verifyTo);
                } else { a = max(a+0.000009,verifyTo); }
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var next: vec2f = (cell+dir-origin)*inv;
        var b: f32 = min(end,min(next.x,next.y));
        var h: vec4f = corners(vec2i(cell),index);
        var cut: f32 = cutPatch(h,origin+velocity*a-cell,velocity,h0+dy*a,dy,b-a,roaming);
        if (cut<99.0) { return a+cut; }
        if (roaming) {
            cursor = nextCaveCell(origin,velocity,dir,cell,1.0,next,b);
            a = max(a,b);
        } else { a = max(a+0.000009,b); }
    }
    return 100.0;
}

// Intersect the enclosing gallery in its two wall charts and floor chart.
// Rising reflected rays can still graze the bank before reaching the roof.
fn trace(eye: vec3f, ray: vec3f) -> vec2f {
    var roaming: bool = horseView()>0.0;
    var limit: f32 = 19.0;
    var materialId: f32 = 4.0;
    var h: f32 = 0.163;
    if (ray.y< -0.0001 && eye.y>h+0.001) {
        var water: f32 = (h-eye.y)/ray.y;
        if (water<limit) { limit = water; materialId = 5.0; }
    }
    if (ray.y>0.0001) {
        var hole: f32 = (5.617-eye.y)/ray.y;
        if (hole<limit) { limit = hole; materialId = 6.0; }
    }
    if (ray.x>0.0 || eye.x>=1.113) {
        var start: f32 = (1.113-eye.x)/max(0.000001,ray.x);
        var wall: f32 = contact(eye.yz,ray.yz,-eye.x,-ray.x,0,start,limit,roaming);
        if (wall<limit) { limit = wall; materialId = 0.0; }
    }
    if (ray.x<0.0 || eye.x<= -1.117) {
        var start: f32 = (eye.x+1.117)/max(0.000001,-ray.x);
        var left: f32 = contact(eye.yz,ray.yz,eye.x,ray.x,3,start,limit,roaming);
        if (left<limit) { limit = left; materialId = 3.0; }
    }
    var pos: vec2f = eye.xz+vec2f(3.75,0.0);
    var cap: f32 = 0.913;
    if (eye.x+min(0.0,ray.x*limit)< -0.841) { cap = 2.21; }
    if (eye.y<=cap || ray.y<0.0) {
        var start: f32 = (eye.y-cap)/max(0.000001,-ray.y);
        var stopAt: f32 = limit;
        if (ray.y>0.0) { stopAt = min(limit,(cap-eye.y)/ray.y); }
        var ground: f32 = contact(pos,ray.xz,eye.y,ray.y,1,start,stopAt,roaming);
        if (ground<limit) { limit = ground; materialId = 1.0; }
    }
    if (ray.y>0.0 || (roaming && eye.y>=2.179)) {
        var start: f32 = 0.0;
        var stopAt: f32 = limit;
        if (ray.y>0.0) { start = (2.179-eye.y)/ray.y; }
        if (ray.y<0.0) { stopAt = min(stopAt,(2.179-eye.y)/ray.y); }
        var roof: f32 = contact(pos,ray.xz,-eye.y,-ray.y,2,start,stopAt,roaming);
        if (roof<limit) { limit = roof; materialId = 2.0; }
    }
    return vec2f(limit,materialId);
}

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

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var h: vec2f = vec2f(0.0);
    var first: f32 = 0.0;
    for (var hop: i32 = 0; hop<2; hop++) {
        h = trace(eye,ray);
        if (hop==0) { first = h.x; }
        if (h.y!=5.0) { break; }
        var bounce: vec4f = poolRefined(eye,ray,h.x);
        eye += ray*h.x;
        ray = bounce.xyz;
        first = -first;
    }
    return vec4f(h,first,0.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
