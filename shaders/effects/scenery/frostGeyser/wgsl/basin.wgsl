// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunrise: f32,
    eruption: f32,
    wind: f32,
    steam: f32,
    frost: f32,
    clarity: f32,
    ripples: f32,
    flurries: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn cellIndex(p: vec2f) -> vec2i {
    return vec2i(i32(p.x),i32(p.y));
}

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
    return mix(mix(hashCell(cellIndex(i)),hashCell(cellIndex(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(cellIndex(i+vec2f(0.0,1.0))),hashCell(cellIndex(i+vec2f(1.0))),f.x),f.y);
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
@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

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

fn vistaShift() -> vec3f {
    return rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),9.0);
}

fn vistaMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var yaw: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.5*length(vistaShift())+1.93*max(yaw,roll)+abs(rigFov()-1.0));
}

// Sinter builds a rounded lip just upwind of the point of overflow.
fn shelf(prev: vec4f, q: vec2f, radius: vec2f, level: f32, key: vec2f, rough: f32) -> vec4f {
    var edge: f32 = (length(q/radius)-1.0)*radius.y;
    edge += rough*0.079+0.49*key.y+0.069*noise2(q*3.79)+0.362*sin(0.93*q.x+1.17*q.y)+0.157*cos(2.97*q.x-0.51*q.y);
    if (edge > 1.63) { return prev; }
    var brim: f32 = level+0.034*bell(edge*8.1)+0.029*rough+0.045*(noise2(q*vec2f(6.8,0.47))-0.31);
    brim -= 0.237*smoothstep(0.04,0.331,edge)+0.63*smoothstep(0.47,1.63,edge);
    var depth: f32 = 0.151+0.299*smoothstep(0.0,0.611,-edge)+0.274*smoothstep(0.44,0.99,-edge);
    var h: f32 = brim-depth*smoothstep(0.0,0.161,-edge);
    var wt: f32 = -3.0;
    if (edge < 0.043) { wt = level; }
    if (rigChanged() && edge>0.043) {
        // At a shared shore the mineral bed starts rising under the
        // lower pool. Carry its water level up to the exposed stone.
        var amount: f32 = vistaMotion();
        var apron: f32 = smoothstep(0.23,0.62,edge)*(1.0-smoothstep(0.72,1.46,edge));
        h -= amount*0.082*apron;
        h -= amount*max(0.0,level-0.82)*smoothstep(0.66,1.63,edge);
        if (prev.y>prev.x) {
            if (h<=prev.x) { return prev; }
            if (h<prev.y) {
                return vec4f(mix(prev.x,h,amount),prev.y,prev.z,prev.w);
            }
            wt = mix(wt,prev.y,amount);
        }
    }
    if (max(h,wt) < max(prev.x,prev.y)) { return prev; }
    return vec4f(h,wt,edge,key.x);
}
fn basalt(p: vec2f) -> vec4f {
    var v: vec2f = vec2f(p.x,p.y*0.8660254);
    var g: vec2f = v/vec2f(1.0,1.5);
    var a: vec2f = fract(g)-vec2f(0.5);
    var b: vec2f = fract(g+vec2f(0.5))-vec2f(0.5);
    a.y *= 1.5;
    b.y *= 1.5;
    var q: vec2f = a;
    if (dot(b,b) < dot(a,a)) { q = b; }
    var k: f32 = hashCell(cellIndex(floor((v-q)*4.0+vec2f(0.1))));
    var u: vec2f = abs(q);
    return vec4f(k,max(u.x,dot(u,normalize(vec2f(0.5,0.866)))),(v-q)/vec2f(1.0,0.8660254));
}
// The returning arm of the spring climbs through low sinter shelves.
fn backwater(floorRock: vec4f, p: vec2f, q: vec2f, f: f32, g: f32, rough: f32) -> vec4f {
    var layer: vec4f = floorRock;
    var key: vec2f = vec2f(-1.0,f-0.411);
    if (p.y > -22.0) {
        var bend: vec2f = q+vec2f(0.47*sin(0.51*p.y),0.31*sin(0.86*p.x));
        if (p.y > -16.3) {
            layer = shelf(layer,bend-vec2f(0.73,-6.44),vec2f(4.92,2.27),0.147,key,rough);
            layer = shelf(layer,turn(bend-vec2f(-7.94,-6.83),-0.24),vec2f(4.82,2.44),0.253,key,rough);
            layer = shelf(layer,bend-vec2f(7.61,-6.31),vec2f(3.94,2.14),0.322,key,rough);
            layer = shelf(layer,turn(bend-vec2f(15.91,-8.26),0.24),vec2f(5.87,2.51),0.543,key,rough);
        }
        layer = shelf(layer,bend-vec2f(-2.71,-10.39),vec2f(5.13,2.69),0.369,key,rough);
        layer = shelf(layer,bend-vec2f(4.96,-11.21),vec2f(5.03,3.29),0.516,key,rough);
        layer = shelf(layer,turn(bend-vec2f(-10.19,-13.32),0.31),vec2f(5.61,3.33),0.681,key,rough);
    }
    if (p.y < -5.1 && p.y > -35.0) {
        var bend: vec2f = q+vec2f(0.87*sin(p.y*0.31),0.64*sin(0.63*p.x+0.14*p.y));
        layer = shelf(layer,turn(bend-vec2f(13.14,-14.91),0.47),vec2f(7.39,3.21),0.793,key,rough);
        layer = shelf(layer,bend-vec2f(1.99,-17.24),vec2f(6.87,4.48),0.821,key,rough);
        layer = shelf(layer,bend-vec2f(-7.41,-19.54),vec2f(5.31,3.34),1.071,key,rough);
        layer = shelf(layer,bend-vec2f(4.64,-23.47),vec2f(9.34,4.61),1.164,key,rough);
        layer = shelf(layer,bend-vec2f(14.89,-24.35),vec2f(5.19,4.41),1.474,key,rough);
    }
    // Break the ice into irregular plates. The crust is solid above
    // the liquid, leaving open channels between overlapping shelves.
    if (layer.y > -1.0) {
        var cold: f32 = 0.51*noise2(q*0.48)+0.29*f+0.17*g+0.19*bell(layer.z*1.53);
        var ice: f32 = smoothstep(0.51,0.67,cold*uniforms.frost);
        if (ice > 0.0) {
            var crust: f32 = 0.019+0.069*ice+0.041*rough;
            layer.x = max(layer.x,layer.y+crust-0.22*(1.0-ice));
            if (layer.x > layer.y) {
                layer.z = max(layer.z,-0.28+0.19*ice);
                layer.w = 0.024;
            }
        }
    }
    return layer;
}

// A fractured western headland and the far rim leave a saddle between
// them. Evaluate the strata at column centres so each face stays steep.
fn backRim(terrace: vec4f, p: vec2f, f: f32, g: f32, rough: f32) -> vec4f {
    var warp: vec2f = vec2f(0.39*sin(p.y*0.221),0.31*cos(p.x*0.317));
    var pillar: vec4f = basalt(p*0.542+warp+vec2f(0.071*f,0.031*g));
    var c: vec2f = (pillar.zw-warp)/0.542;
    var fold: f32 = noise2(c*0.091);
    var bed: f32 = noise2(c*0.043+vec2f(7.9,-1.7));
    var valley: f32 = bell(0.083*(c.x+4.7));
    var west: f32 = -c.x-23.4-0.255*c.y+6.31*fold+2.49*sin(c.y*0.37);
    var east: f32 = c.x-26.5-0.213*c.y+3.08*fold+1.96*sin(0.41*c.y);
    var south: f32 = -c.y-32.1+5.37*fold+4.14*sin(0.26*c.x)-9.1*valley;
    var ledge: f32 = max(south,max(west,east));
    var coast: f32 = smoothstep(2.4,9.6,-p.y+0.73*g);
    var joint: f32 = smoothstep(0.396,0.51,pillar.y);
    var cap: f32 = uniforms.frost*(1.0-smoothstep(0.24,0.49,pillar.y));
    var slope: f32 = smoothstep(-6.2,0.4,ledge)*(0.44+1.31*f+0.37*g+0.71*bed);
    var distanceBack: f32 = smoothstep(13.0,29.0,ledge);
    var rise: f32 = 1.91+3.19*fold+1.65*bed+1.41*pillar.x-0.63*joint;
    var shoulder: f32 = 0.33+0.67*smoothstep(0.14,0.79,bed+0.54*fold-0.38*valley);
    var spire: f32 = rise*shoulder*smoothstep(-1.83,0.81,ledge);
    var ice: f32 = 0.29*cap+0.064*rough+0.16*f;
    var high: f32 = coast*(max(slope,spire)+ice*smoothstep(-4.1,0.41,ledge));
    var massif: f32 = distanceBack*(2.41+3.2*bed+2.24*fold+0.57*pillar.x);
    high = max(high,coast*massif);
    if (high > max(0.041,max(terrace.x,terrace.y))) { return vec4f(high,-3.0,joint,2.0+pillar.x); }
    return terrace;
}

// Keep the near pool on a fine grid. Coarser spacing starts on block boundaries.
fn draw(pixel: vec2f) -> vec4f {
    var z: f32 = (pixel.y-576.5)*0.026;
    z += 4.6*max(z-13.312,0.0)+6.2*min(z+4.992,0.0);
    var x: f32 = (pixel.x-608.5)*0.026;
    x += 5.0*(max(x-10.816,0.0)+min(x+9.152,0.0));
    var p: vec2f = vec2f(x,z);
    var f: f32 = fbm(p*0.813);
    var a: f32 = noise2(p*2.071);
    var g: f32 = noise2(p*9.16);
    var b: f32 = noise2(p*26.71);
    var k: f32 = noise2(p*73.71);
    var shift: vec2f = vec2f(1.331*f+0.44*g-0.753,0.777*a+0.191*b-0.516);
    var q: vec2f = p+shift*vec2f(0.533,0.371);
    var rough: f32 = 0.301*a+0.671*g+0.467*b+0.191*k-0.776;
    var scale: f32 = (length((q-vec2f(2.17,5.966))/vec2f(5.257,4.107))-1.0)*4.237+0.22*(f-0.5);
    var snow: f32 = smoothstep(0.143,0.701,f-0.087*rough);
    var h: f32 = 0.049+0.079*(f-0.5)+0.023*rough+0.009*b+0.026*snow;
    var cell: vec2f = p*0.92+vec2f(0.17*f,0.131*a);
    var id: vec2f = floor(cell);
    var pick: f32 = hashCell(cellIndex(id));
    var seed: f32 = hashCell(cellIndex(id+vec2f(11.0,61.0)));
    var uv: vec2f = turn(fract(cell)-vec2f(0.5)+vec2f(0.27*(seed-0.5),0.29*(pick-0.5)),pick*6.283);
    uv.y *= 1.24;
    var pq: vec2f = abs(uv);
    var l: f32 = max(dot(pq,vec2f(0.51,0.87)),max(pq.x,pq.y));
    var lid: f32 = 0.281+0.111*pick;
    var rocks: f32 = smoothstep(0.017,0.168,min(lid-0.61*uv.x-0.047*g,(lid-l)*0.91+0.043*g));
    rocks *= smoothstep(0.17,0.39,seed)*smoothstep(0.113,0.471,scale);
    var split: f32 = 0.072*bell(13.0*(uv.x+0.47*uv.y-0.071+0.14*f));
    var capRock: f32 = 0.107+0.192*pick-0.244*uv.x+0.101*rough-split;
    h += capRock*rocks+0.037*smoothstep(0.711,0.96,g);
    h += (0.092+0.063*(g-0.5))*bell(8.39*scale)+0.062*(b-0.5)*bell(5.7*scale);
    h += 0.057*bell((scale-0.31-0.19*f)*7.3)*(0.29+g+b);
    h += 0.054*noise2(p*14.7)*bell((scale-0.61)*3.19);
    var wt: f32 = -3.0;
    if (scale < 0.061) {
        wt = 0.017;

        var poolWarp: vec2f = q + vec2f(0.24*(f-0.5),0.13*(a-0.5));
        var trough: f32 = length((poolWarp - vec2f(3.85,7.31))*vec2f(0.309,0.291));
        var lip: f32 = 0.115 + 0.195 * f + 0.125 * a + 0.105 * rough;
        h -= smoothstep(-0.03, 0.36, -scale) * lip;

        h -= 0.15 * smoothstep(0.32, 0.58, -scale) + 0.18 * smoothstep(0.74, 1.12, -scale);
        h -= (0.055 * a + 0.038 * rough) * smoothstep(0.0, 0.42, -scale);
        h -= 0.86*(1.0-smoothstep(0.29,1.51,trough))*smoothstep(0.37,2.67,-scale);
        var shelfCut: f32 = -scale+0.09*rough;
        h += 0.11*(a-0.5)+0.096*(g-0.5)+0.116*bell(5.91*(shelfCut-1.614));
        h -= 0.113*smoothstep(1.66,1.91,shelfCut)+0.147*smoothstep(2.31,2.63,shelfCut);
    }
    var layer: vec4f = vec4f(h, wt, scale, rocks);
    if (z > 6.11 && z < 31.0) {
        var key: vec2f = vec2f(-1.0, f - 0.411);
        layer = shelf(layer, q - vec2f(-2.29,12.11), vec2f(3.711,2.86), 0.297, key, rough);
        layer = shelf(layer, q - vec2f(1.783,11.437), vec2f(2.814,2.71), 0.389, key, rough);
        layer = shelf(layer, q - vec2f(10.89, 15.27), vec2f(4.91,3.411), 0.496, key, rough);
        layer = shelf(layer, q - vec2f(-2.897, 15.71), vec2f(6.63, 3.721), 0.576, key, rough);
        layer = shelf(layer, q - vec2f(3.167,15.41), vec2f(3.61, 3.91), 0.764, key, rough);
        layer = shelf(layer, q - vec2f(-4.811, 19.61), vec2f(6.27, 3.641), 0.921, key, rough);
        layer = shelf(layer, q - vec2f(-2.29, 22.76), vec2f(6.211, 3.131), 1.241, key, rough);
        layer = shelf(layer, q - vec2f(-6.31, 25.34), vec2f(6.221, 3.671), 1.475, key, rough);
    }

    var wall: f32 = x + 0.356 * z - 26.31 + 0.085 * rough + 2.65 * noise2(p * 0.165);
    if (wall > -6.0) {
        var block: vec4f = basalt(p*0.437+vec2f(0.021*f,0.019*g));
        var center: vec2f = block.zw/0.437;
        var plane: f32 = center.x+0.356*center.y-24.83+1.3*noise2(center*0.139);
        var colJoint: f32 = smoothstep(0.41, 0.50, block.y);
        var slope: f32 = 0.051 + 2.35 * smoothstep(-6.0, 0.55, wall) * (0.64 + 0.36 * a + 0.22 * g);

        var spire: f32 = (6.17+1.56*block.x+0.25*f-0.59*colJoint)*smoothstep(-2.21,0.41,plane);
        var pillow: f32 = 0.381*(1.0-smoothstep(0.28,0.53,block.y))*uniforms.frost;
        var cliff: f32 = max(slope,spire+pillow+0.036*rough);
        if (cliff > max(layer.x, layer.y)) {

            layer = vec4f(cliff, -3.0, colJoint, 2.0 + block.x);
        }
    }
    if (z < -1.664) {
        layer = backwater(layer,p,q,f,g,rough);
        layer = backRim(layer,p,f,g,rough);
    }
    if (layer.y > -1.0) {
        var phase: f32 = 6.28318530718*fract(uniforms.time);
        var u: f32 = dot(p,vec2f(5.614,15.611))-2.0*phase;
        var v: f32 = dot(p,vec2f(-15.41,20.316))+3.0*phase;
        var w: f32 = dot(p,vec2f(8.16,39.13))-5.0*phase;
        layer.y += uniforms.ripples*(0.00183*sin(u)+0.00123*sin(v)+0.00077*sin(w));
    }
    return layer;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
