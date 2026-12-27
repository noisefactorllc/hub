// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    flight: f32,
    wingbeat: f32,
    silkTint: f32,
    lanterns: f32,
    mist: f32,
    ripples: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;
@group(0) @binding(2) var fieldTex: texture_2d<f32>;
@group(0) @binding(3) var soilTex: texture_2d<f32>;
@group(0) @binding(4) var groveTex: texture_2d<f32>;
@group(0) @binding(5) var shineTex: texture_2d<f32>;
@group(0) @binding(6) var peakTex: texture_2d<f32>;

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

fn polarity(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }

@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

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

fn mothView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.27,max(0.058*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    var a: f32 = phase();
    return vec3f(0.179*(uniforms.travel-0.5)+0.041*sin(2.0*a),0.304+0.091*(uniforms.altitude-0.5)+0.018*sin(a*3.0),0.413*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    var rawEye: vec3f = eye;
    if (abs(eye.x)>1.27) {
        var beyond: f32 = abs(eye.x)-1.27;
        eye.x = sign(eye.x)*(1.27+2.73*beyond/(2.73+beyond));
    }
    if (eye.z< -2.0) { eye.z = -2.0-3.0*(-eye.z-2.0)/(1.0-eye.z); }
    if (eye.z>6.0) { eye.z = 6.0+4.0*(eye.z-6.0)/(eye.z-2.0); }
    if (eye.y>3.61) { eye.y = 3.61+2.39*(eye.y-3.61)/(eye.y-1.22); }
    var distanceZ: f32 = max(eye.z,-eye.z-1.3125);
    var line: f32 = abs(eye.x)+0.409*smoothstep(1.21,5.97,distanceZ);
    var crown: f32 = smoothstep(0.39,1.19,line)*smoothstep(0.21,1.19,distanceZ);
    var slope: f32 = 0.481*max(0.0,line-0.359)+0.477*max(0.0,line-1.27);
    var floorY: f32 = 0.161+slope+0.711*crown+0.79*smoothstep(1.73,3.87,line)*smoothstep(2.01,6.19,distanceZ);
    var t: f32 = phase();
    var frame: f32 = smoothstep(0.59,1.56,uniforms.resolution.x/uniforms.resolution.y);
    var mothZ: f32 = 2.119+0.111*sin(t)+0.081*cos(2.0*t);
    var mothX: f32 = (-0.377+0.791*(uniforms.flight-0.51))*(0.21+0.79*frame);
    var mothY: f32 = 0.251-0.231*uniforms.approach+(0.391+0.063*frame)*mothZ+0.047*sin(2.0*t+0.011)+0.021*cos(t*7.0)+0.11*sin(t);
    var clearance: f32 = length(eye.xz-vec2f(mothX,mothZ));
    floorY = max(floorY,(mothY+0.247)*(1.0-smoothstep(0.189,0.519,clearance)));
    if (eye.y<floorY+0.07) { eye.y = floorY+0.0049/(floorY+0.14-eye.y); }
    return mix(rawEye,eye,mothView());
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = phase();
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.33);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.014*sin(t));
    var yz: vec2f = turn(vec2f(p.y,1.011),-0.231+0.023*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.051*(uniforms.travel-0.5)-0.017*sin(t));
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn fourth(a: f32) -> f32 { return sq(sq(a)); }
fn repeatAt(v: f32) -> f32 { return abs(fract(v+0.5)-0.5); }
fn orb(eye: vec3f, rd: vec3f, p: vec3f, rad: vec3f) -> vec4f {
    var o: vec3f = (eye-p)/rad;
    var r: vec3f = rd/rad;
    var a: f32 = dot(r,r);
    var b: f32 = -dot(o,r)/a;
    var u: vec3f = o+b*r;
    var disc: f32 = 1.0-dot(u,u);
    if (b < 0.0 || disc <= 0.0) { return vec4f(0.0,0.0,0.0,120.0); }
    var h: f32 = sqrt(disc/a);
    return vec4f(normalize((u-r*h)/rad),b-h);
}
fn nearest(eye: vec3f, rd: vec3f, root: vec3f, tip: vec3f) -> vec3f {
    var axis: vec3f = tip-root;
    var side: vec3f = axis-rd*dot(rd,axis);
    var u: f32 = sat(dot(eye-root,side)/max(0.00000001,dot(side,side)));
    var t: vec3f = mix(root,tip,u)-eye;
    var d: f32 = dot(t,rd);
    return vec3f(length(t-d*rd),u,d);
}

fn lattice(p: vec2f) -> vec2f {
    return p/0.0546875+vec2f(384.0,12.0);
}

// Continue the stream through the near edge of the soil atlas. The
// upstream reach turns through half a turn, like the fern and fungus
// colonies. Fold the outlying forest along whole tile boundaries.
fn soilPoint(pixel: vec2f) -> vec2f {
    var width: vec2f = vec2f(1504.0,1520.0);
    var s: vec2f = pixel-vec2f(8.0,0.0);
    s -= width*floor(s/width);
    return vec2f(760.0)-abs(s-0.5*width);
}
fn woodland(pixel: vec2f) -> f32 {
    return max(abs(pixel.x-384.0),abs(pixel.y)-374.0);
}
fn soilCorner(pixel: vec2f) -> f32 {
    var at: vec2f = soilPoint(pixel);
    var u: f32 = at.x;
    if (pixel.y<0.0) { u = 768.0-u; }
    var h: f32 = textureLoad(soilTex,vec2i(vec2f(u,at.y)),0).x;
    if (pixel.y<0.0 && pixel.y> -12.0) {
        var other: f32 = textureLoad(soilTex,vec2i(at),0).x;
        var join: f32 = smoothstep(0.0,12.0,-pixel.y);
        h = mix(other,h,join)-0.079*join*(1.0-join);
    }
    var edge: f32 = woodland(pixel);
    if (edge>340.0) {
        h += 0.83*smoothstep(340.0,487.0,edge)*noise2(pixel*0.01713);
    }
    return h;
}
fn soilCeiling(tile: vec2f) -> f32 {
    var center: vec2f = tile*8.0+vec2f(4.0);
    var at: vec2f = floor(soilPoint(center)*0.125);
    var u: f32 = at.x;
    if (tile.y<0.0) { u = 95.0-u; }
    var h: f32 = textureLoad(peakTex,vec2i(vec2f(u,at.y)),0).x;
    if (tile.y<0.0 && tile.y>= -2.0) {
        h = max(h,textureLoad(peakTex,vec2i(at),0).x);
    }
    return h+0.83*smoothstep(340.0,487.0,woodland(center)+4.0);
}
fn bank(p: vec2f) -> f32 {
    var q: vec2f = lattice(p);
    var i: vec2f = floor(q);
    var f: vec2f = fract(q);
    var a: f32 = mix(soilCorner(i),soilCorner(i+vec2f(1.0,0.0)),f.x);
    var b: f32 = mix(soilCorner(i+vec2f(0.0,1.0)),soilCorner(i+vec2f(1.0)),f.x);
    return mix(a,b,f.y);
}
fn forest(uv: vec2f) -> vec4f {
    var hi: vec2i = vec2i(textureDimensions(groveTex,0))-vec2i(1);
    var p: vec2f = clamp(uv,vec2f(0.0),vec2f(1.0))*(vec2f(hi)+vec2f(1.0))-vec2f(0.5);
    var i: vec2i = vec2i(floor(p));
    var j: vec2i = min(i+vec2i(1),hi);
    i = max(i,vec2i(0));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(groveTex,i,0),textureLoad(groveTex,vec2i(j.x,i.y),0),f.x);
    var b: vec4f = mix(textureLoad(groveTex,vec2i(i.x,j.y),0),textureLoad(groveTex,j,0),f.x);
    return mix(a,b,f.y);
}
// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
fn hill(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var origin: vec2f = lattice(eye.xz);
    var velocity: vec2f = ray.xz/0.0546875;
    var dir: vec2f = step(vec2f(0.0),velocity);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(0.0000001));
    var away: f32 = mothView();
    var span: f32 = min(28.0+19.0*away,limit);
    var a: f32 = 0.0;
    var checkTo: f32 = 0.0;
    for (var k: i32 = 0; k<448; k++) {
        if (k>=256 && away<=0.0) { break; }
        if (a>=span) { break; }
        var h: f32 = eye.y+ray.y*a;
        if (ray.y>=0.0 && h>4.0) { break; }
        var g: vec2f = origin+velocity*(a+0.000015);
        // Bias only across grid boundaries in the direction of travel.
        // Grazing rays otherwise risk revisiting a negative-index cell.
        if (away>0.0) { g += 0.00031*(dir-vec2f(0.5)); }
        if (a>=checkTo-0.000001) {
            var tile: vec2f = floor(g*0.125);
            var boundary: vec2f = ((tile+dir)*8.0-origin)*inv;
            checkTo = min(span,min(boundary.x,boundary.y));
            var ceiling: f32 = soilCeiling(tile);
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var next: vec2f = (cell+dir-origin)*inv;
        var b: f32 = min(span,min(next.x,next.y));
        var h00: f32 = soilCorner(cell);
        var h10: f32 = soilCorner(cell+vec2f(1.0,0.0));
        var h01: f32 = soilCorner(cell+vec2f(0.0,1.0));
        var h11: f32 = soilCorner(cell+vec2f(1.0));
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            var uv: vec2f = origin+velocity*a-cell;
            var sl: vec2f = vec2f(h10-h00,h01-h00);
            var twist: f32 = h00-h10-h01+h11;
            var c: f32 = h-h00-dot(uv,sl)-twist*uv.x*uv.y;
            if (c<=0.0) { return a; }
            var m: f32 = ray.y-dot(velocity,sl)-twist*dot(uv,velocity.yx);
            var q: f32 = -twist*velocity.x*velocity.y;
            var disc: f32 = m*m-4.0*q*c;
            if (disc>=0.0) {
                var denom: f32 = sqrt(disc)-m;
                if (denom>0.0000001) {
                    var root: f32 = a+2.0*c/denom;
                    if (root<=b) { return root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    return 112.0;
}
fn peat(p: vec3f, rd: vec3f, depth: f32) -> vec3f {
    var uv: vec2f = p.xz;
    var grain: f32 = noise2(uv*261.0);
    var flock: f32 = fbm(uv*23.11);
    var wet: f32 = 1.0-smoothstep(0.001,0.169,p.y+0.031*flock);
    var stone: f32 = smoothstep(0.521,0.723,noise2(uv*5.97)-flock*0.13+wet*0.176);
    var e: vec2f = vec2f(0.008,0.0);
    var n: vec3f = normalize(vec3f(bank(uv-e.xy)-bank(uv+e.xy),0.016,bank(uv-e.yx)-bank(uv+e.yx)));
    var normal: vec3f = normalize(n+vec3f(0.711*(flock-0.51),0.11*(grain-0.5),0.52*(grain-0.5)));
    var reflected: vec3f = reflect(rd,normal);
    var src: vec3f = normalize(vec3f(0.24,0.61,0.981));
    var rim: f32 = fourth(1.0-sat(-dot(rd,normal)));
    var light: f32 = sat(0.31+0.91*dot(src,normal));
    var green: vec3f = mix(vec3f(0.009,0.033,0.005),vec3f(0.283,0.593,0.049),sq(flock));
    var rock: vec3f = vec3f(0.031,0.036,0.034)*(0.27+0.76*grain);
    var base: vec3f = mix(green,rock,stone);
    base *= (0.14+1.97*grain)*(0.26+1.47*sq(flock));
    var amber: f32 = exp(-2.36*abs(abs(p.x)-1.071))*(0.71+0.29*cos(3.41*p.z));
    var gold: vec3f = vec3f(3.17,1.083,0.063)*(0.24+uniforms.lanterns)*amber;
    gold *= 0.49+1.87*smoothstep(0.023,0.31,p.y);
    var dew: f32 = smoothstep(0.681,0.83,grain);
    var glow: f32 = sq(1.0-stone)*sat(0.41+1.19*flock)*pow(sat(dot(reflected,src)),7.0);
    gold += vec3f(0.49,0.43,0.147)*dew*glow;
    var spec: f32 = pow(sat(dot(reflected,src)),43.0);
    var flint: f32 = pow(sat(dot(reflected,normalize(vec3f(-polarity(p.x),0.631,0.479)))),37.0);
    var outCol: vec3f = base*(vec3f(0.067,0.231,0.141)+gold*(0.23+sq(light))+vec3f(0.537,0.899,0.329)*sq(light));
    outCol += (0.026+wet+0.101*stone)*(vec3f(0.177,0.611,0.979)*spec+gold*flint)*(0.491+grain*1.36);
    outCol += vec3f(0.433,0.593,0.319)*glow*(0.17+1.49*dew);
    outCol += rim*vec3f(0.099,0.191,0.049)*(0.11+0.37*light);
    return mix(outCol,vec3f(0.026,0.147,0.167),smoothstep(2.19,23.0,depth)*(0.31+uniforms.mist));
}

fn farBank(item: vec4f) -> vec4f {
    return vec4f(-item.x,item.y,-item.z-1.3125,item.w);
}

// Intersect a round stem and both caps. Use the last positive surface
// when the camera or reflection plane begins inside the stem.
fn stalkHit(a: vec3f, b: vec3f, rd: vec3f, radius: f32, cut: f32) -> vec2f {
    var v: vec3f = b-a;
    var len: f32 = max(length(v),0.000001);
    var up: vec3f = v/len;
    var rise: f32 = dot(up,rd);
    var root: f32 = dot(up,a);
    var d: vec3f = rd-up*rise;
    var off: vec3f = a-up*root;
    var first: vec2f = vec2f(200.0,0.0);
    var last: vec2f = vec2f(-200.0,0.0);
    for (var j: i32 = 0; j<3; j++) {
        var dir: vec3f = rd;
        var rel: vec3f = a;
        if (j==1) { rel = b; }
        if (j==2) { dir = d; rel = off; }
        var scale: f32 = dot(dir,dir);
        if (scale<0.00000001) { continue; }
        var mid: f32 = dot(dir,rel)/scale;
        var delta: vec3f = rel-dir*mid;
        var h: f32 = radius*radius-dot(delta,delta);
        if (h<0.0) { continue; }
        var chord: f32 = sqrt(h/scale);
        var nearT: f32 = mid-chord;
        var farT: f32 = mid+chord;
        var u: f32 = f32(j);
        var w: f32 = u;
        if (j==2) { u = (nearT*rise-root)/len; w = (farT*rise-root)/len; }
        if (u>=0.0 && u<=1.0 && nearT<first.x) { first = vec2f(nearT,u); }
        if (w>=0.0 && w<=1.0 && farT>last.x) { last = vec2f(farT,w); }
    }
    if (last.x<=cut) { return vec2f(200.0,0.0); }
    if (first.x<=cut) { return last; }
    return first;
}

fn honeyCap(kind: f32, st: vec3f, normal: vec3f, axis: vec3f, rd: vec3f, src: vec3f, id: f32, pulse: f32) -> vec3f {
    var spec: f32 = pow(sat(dot(reflect(rd, normal), src)), 56.0);
    var rim: f32 = fourth(1.0 - sat(-dot(rd, normal)));
    var amberGlow: vec3f = vec3f(1.719, 0.531, 0.039) * pulse;
    if (kind == 0.0) {
        // Slender luminous cream-gold translucent mushroom stem glowing brightest just under the gills
        var striae: f32 = noise2(vec2f(19.0*sin(st.x),4.5*st.y+17.0*cos(st.x)));
        var subGlow: f32 = 0.057 + 0.873 * pow(sat(st.y), 1.65);
        var stemCol: vec3f = mix(vec3f(0.153, 0.051, 0.009), vec3f(1.391, 0.679, 0.167) * pulse, subGlow);
        stemCol *= (0.56 + 0.64 * striae) * (0.64 + 0.59 * sat(0.35 + dot(normal, src)));
        stemCol += vec3f(0.413, 0.217, 0.057) * rim;
        return stemCol;
    }
    var acrossRef: vec3f = vec3f(0.0, 0.0, 1.0);
    if (abs(axis.z) > 0.95) { acrossRef = vec3f(1.0, 0.0, 0.0); }
    var across: vec3f = normalize(cross(axis, acrossRef));
    var theta: f32 = atan2(dot(st, cross(axis, across)), dot(st, across) + 0.00001);
    var r: f32 = length(st - dot(st, axis) * axis);
    var gills: f32 = 0.5 + 0.5 * sin(theta * floor(38.0 + 22.0 * id) + 0.38 * sin(5.5 * r));
    var disk: vec2f = vec2f(dot(st,across),dot(st,cross(axis,across)));
    var skin: f32 = fbm(disk*31.71);
    if (kind > 1.5) {
        // Incandescent backlit radial gills glowing molten cream-gold at the stipe center
        var gillCol: vec3f = amberGlow * (0.119 + 2.417 * fourth(gills) + 0.161 * skin) * (1.16 - 0.44 * r);
        gillCol += vec3f(3.31, 1.37, 0.237) * pulse * exp(-5.6 * r * r);
        gillCol += vec3f(1.01, 0.411, 0.046) * pulse * smoothstep(0.92, 1.0, r);
        return gillCol;
    }
    // Wet glossy chestnut-amber cap crown with bright translucent honey rim & crystal moonlit dewdrop sheen
    var capCrown: vec3f = vec3f(0.297, 0.081, 0.007) * (0.55 + 0.65 * skin);
    var capRimGlow: vec3f = vec3f(0.717, 0.197, 0.013) * pulse;
    var capCol: vec3f = mix(capCrown, capRimGlow, smoothstep(0.69, 0.993, fourth(r)) * 0.67);
    capCol *= 0.81 + 0.27 * gills;
    // Crisp wet lacquer moonlit cyan-white specular highlights & edge dewdrops
    var condensation: vec2f = disk*27.31;
    var bead: vec2f = fract(condensation)-vec2f(0.5);
    var dewBead: f32 = exp(-19.0*dot(bead,bead))*smoothstep(0.739,0.973,hashCell(vec2i(floor(condensation))))*smoothstep(0.93,0.991,r);
    var reflected: vec3f = reflect(rd,normal);
    var lacquer: f32 = exp(-sq((reflected.y-0.391)*4.77))*sq(sat(reflected.x*0.57+0.63));
    capCol += vec3f(0.361,0.739,0.847)*lacquer*(0.47+0.711*skin);
    capCol *= 0.831+0.331*skin;
    capCol += vec3f(0.68, 1.38, 1.85) * (0.35 + 1.45 * sq(skin)) * (spec * 1.93 + rim * 0.14);
    capCol += vec3f(2.95, 2.55, 1.65) * dewBead * (0.5 + 1.2 * rim);
    capCol += amberGlow * 0.691 * smoothstep(0.987, 1.0, r);
    return capCol;
}

fn toadstools(eye: vec3f, rd: vec3f, bg: vec4f, reflected: i32, t: f32) -> vec4f {
    var tile: vec2i = clamp(vec2i(floor(32.0*rd.xy/max(0.00001,rd.z)))+vec2i(48,24),vec2i(0),vec2i(95,79));
    var moving: bool = rigChanged();
    var amount: f32 = 0.0;
    var face: i32 = 0;
    var count: i32 = 8;
    var clipT: f32 = 0.0;
    if (moving) {
        amount = mothView();
        clipT = 0.00001;
        if (reflected==1) { clipT = -eye.y/max(0.0001,rd.y); }
        count = 16;
        var facing: vec3f = rd;
        var mag: vec3f = abs(rd);
        if (mag.x>mag.z && mag.x>=mag.y) {
            facing = rd.zyx;
            face = 2;
        } else if (mag.y>mag.z) {
            facing = rd.xzy;
            face = 4;
        }
        if (facing.z<0.0) { face++; }
        var size: vec2f = vec2f(24.0,26.0);
        var uv: vec2f = (0.5*facing.xy/abs(facing.z)+vec2f(0.5))*size;
        tile = vec2i(clamp(floor(uv),vec2f(0.0),size-vec2f(1.0)));
    }
    tile.y += 80*reflected;
    var hit: vec4f = bg;
    var halo: f32 = 0.0;
    var glow: f32 = 0.411+1.361*uniforms.lanterns;
    var kind: f32 = -1.0;
    var normal: vec3f = vec3f(0.0);
    var axis: vec3f = normal;
    var st: vec3f = normal;
    var id: f32 = 0.0;
    for (var layer: i32 = 0; layer<count; layer++) {
        var g: i32 = layer%8;
        var rear: bool = layer>=8;
        if (!moving && reflected==1 && g>=5) { break; }
        if (rear && (g==4 || (eye.z>= -1.3125 && rd.z>=0.0))) { continue; }
        if (!rear && eye.z<=0.0 && rd.z<=0.0) { continue; }
        var panel: i32 = face+6*(layer/8);
        var cell: vec2i = tile+vec2i(24*(panel%4),26*(panel/4));
        var bins: vec4f = textureLoad(fieldTex,cell+vec2i(96*g,0),0);
        if (dot(bins,vec4f(1.0))<0.5) { continue; }
        for (var c: i32 = 0; c < 4; c++) {
            var bits: u32 = u32(bins[c]);
            for (var j: i32 = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                var first: u32 = bits & (~bits+1u);
                bits = bits & (bits-1u);
                var i: i32 = g*96+c*24+i32(bitcast<u32>(f32(first))>>23u)-127;
                var stem: vec4f = textureLoad(bedTex,vec2i(0,i),0);
                var head: vec4f = textureLoad(bedTex,vec2i(1,i),0);
                if (rear) { stem = farBank(stem); head = farBank(head); }
                var r: f32 = stem.w;
                if (moving) {
                    var along: vec2f = vec2f(dot(stem.xyz-eye,rd),dot(head.xyz-eye,rd));
                    if (max(along.x,along.y)+1.531*r<=clipT || min(along.x,along.y)-1.531*r>=bg.a) { continue; }
                }
                var up: vec3f = normalize(head.xyz-stem.xyz);
                var foot: vec3f = nearest(eye,rd,stem.xyz,head.xyz);
                if (i>=480) {
                    if (moving && amount>0.001) {
                        // Leaflets are tapered in every direction, even
                        // when the view is parallel to the midrib.
                        if (foot.x>r) { continue; }
                        var origin: vec3f = 0.5*(stem.xyz+head.xyz)-eye;
                        var len: f32 = length(head.xyz-stem.xyz);
                        var aspect: f32 = r/(0.5*len+0.11*r);
                        var mid: f32 = dot(origin,rd);
                        var q: vec3f = rd*mid-origin;
                        var d0: vec3f = rd+up*((aspect-1.0)*dot(up,rd));
                        var q0: vec3f = q+up*((aspect-1.0)*dot(up,q));
                        var a: f32 = dot(d0,d0);
                        var b: f32 = dot(q0,d0);
                        var h: f32 = b*b-a*(dot(q0,q0)-r*r);
                        if (h<0.0) { continue; }
                        var d: f32 = mid+(-b-sqrt(h))/a;
                        if (d<=clipT) { d = mid+(-b+sqrt(h))/a; }
                        if (d<=clipT || d>=hit.a) { continue; }
                        var w: vec3f = rd*(d-mid)+q;
                        var u: f32 = dot(w,up);
                        normal = normalize(w+up*((aspect*aspect-1.0)*u));
                        st = vec3f(sat(foot.x/r),sat(0.5+u/len),f32(i));
                        id = head.w;
                        hit.a = d;
                        kind = 7.0;
                        continue;
                    }
                    if (foot.x>r || foot.z-r>hit.a) { continue; }
                    var width: f32 = r*(0.11+0.89*sqrt(max(0.0,1.0-sq(2.0*foot.y-1.0))));
                    if (foot.x>width) { continue; }
                    var d: f32 = foot.z-sqrt(max(0.0,sq(width)-sq(foot.x)));
                    if (d>=hit.a || (moving && d<=clipT)) { continue; }
                    kind = 7.0;
                    normal = normalize(eye+rd*d-mix(stem.xyz,head.xyz,foot.y)+vec3f(0.000001));
                    st = vec3f(foot.x/width,foot.y,f32(i));
                    id = head.w;
                    hit.a = d;
                    continue;
                }
                if (i >= 384) {
                    if (head.w < 0.0) {
                        if (moving && amount>0.001 && foot.x<r) {
                            foot.z = stalkHit(stem.xyz-eye,head.xyz-eye,rd,r,clipT).x;
                        }
                        if (foot.x < r && foot.z < hit.a) {
                            kind = 6.0;
                            hit.a = foot.z;
                            st = foot;
                        }
                        continue;
                    }
                    if (foot.x > 1.19*r) { continue; }
                    var across: vec3f = normalize(cross(up,vec3f(0.027,0.131,1.0)));
                    var face: vec3f = cross(across,up);
                    var den: f32 = dot(face,rd);
                    if (moving && amount>0.001) {
                        // Solve both halves of the folded blade, including
                        // grazing and edge-on rays that miss the flat plane.
                        var len: f32 = length(head.xyz-stem.xyz);
                        var mid: f32 = dot(stem.xyz-eye,rd);
                        var origin: vec3f = eye+rd*mid-stem.xyz;
                        var u0: f32 = dot(origin,across)/r;
                        var v0: f32 = dot(origin,up)/len;
                        var h0: f32 = dot(origin,face)/r;
                        var du: f32 = dot(rd,across)/r;
                        var dv: f32 = dot(rd,up)/len;
                        for (var halfIndex: i32 = 0; halfIndex<2; halfIndex++) {
                            var side: f32 = 2.0*f32(halfIndex)-1.0;
                            var a: f32 = 1.916*dv*dv;
                            var b: f32 = den/r+0.317*side*du+1.916*dv*(2.0*v0-1.0);
                            var c0: f32 = h0+0.317*side*u0-1.916*v0*(1.0-v0);
                            var disc: f32 = b*b-4.0*a*c0;
                            if (disc<0.0) { continue; }
                            var root: f32 = -0.5*(b+polarity(b)*sqrt(disc));
                            var roots: vec2f = vec2f(root/max(0.00000001,a),c0*polarity(root)/max(0.00000001,abs(root)));
                            for (var j1: i32 = 0; j1<2; j1++) {
                                var x: f32 = roots[j1];
                                var d: f32 = mid+x;
                                var u: f32 = u0+x*du;
                                var v: f32 = v0+x*dv;
                                if (d<=clipT || d>=hit.a || u*side<0.0 || v<=0.0 || v>=1.0) { continue; }
                                var width: f32 = pow(max(0.0,sin(3.14159265*v)),0.717)*(0.877+0.093*sin(27.41*v+head.w*8.1));
                                if (abs(u)>width) { continue; }
                                st = vec3f(u,v,width-abs(u));
                                normal = normalize(face+0.317*side*across-(1.916*r/len)*(1.0-2.0*v)*up);
                                id = head.w;
                                kind = 5.0;
                                hit.a = d;
                            }
                        }
                        continue;
                    }
                    if (abs(den) < 0.081) { continue; }
                    var d: f32 = dot(stem.xyz-eye,face)/den;
                    var len: f32 = length(head.xyz-stem.xyz);
                    var rel: vec3f = eye+rd*d-stem.xyz;
                    var v: f32 = dot(rel,up)/len;
                    if (v <= 0.0 || v >= 1.0) { continue; }
                    var u: f32 = dot(rel,across)/r;
                    var shape: f32 = sin(v*3.14159);
                    d += (0.479*shape-0.317*abs(u))*r/den;
                    rel = eye+rd*d-stem.xyz;
                    v = dot(rel,up)/len;
                    u = dot(rel,across)/r;
                    if (v <= 0.0 || v >= 1.0 || d >= hit.a || (moving && d<=clipT)) { continue; }
                    var width: f32 = pow(sin(3.14159265*v),0.717)*(0.877+0.093*sin(27.41*v+head.w*8.1));
                    if (abs(u) > width) { continue; }
                    hit.a = d;
                    kind = 5.0;
                    st = vec3f(u,v,width-abs(u));
                    normal = -polarity(den)*normalize(face+0.41*polarity(u)*across-0.473*cos(v*3.14159)*up);
                    id = head.w;
                    continue;
                }
                if (i >= 192) {
                    var size: f32 = r;
                    if (i >= 288) { size = 0.00169; }
                    if (foot.x < size) {
                        var d: f32 = foot.z-sqrt(max(0.0,size*size-foot.x*foot.x));
                        if (moving) {
                            var found: vec2f = stalkHit(stem.xyz-eye,head.xyz-eye,rd,size,clipT);
                            d = mix(d,found.x,amount);
                            foot.y = mix(foot.y,found.y,amount);
                        }
                        if (d < hit.a) {
                            normal = normalize(eye+rd*d-mix(stem.xyz,head.xyz,foot.y));
                            st = vec3f(foot.x/size,foot.y,f32(i));
                            hit.a = d;
                            id = head.w;
                            kind = 3.0;
                        }
                    }
                    if (i >= 288) {
                        var drop: vec4f = orb(eye,rd,head.xyz,vec3f(r));
                        if (moving && (drop.a<=clipT || drop.a>=119.0)) {
                            var rel: vec3f = head.xyz-eye;
                            var mid: f32 = dot(rd,rel);
                            var delta: vec3f = rd*mid-rel;
                            var h: f32 = r*r-dot(delta,delta);
                            if (h>0.0) {
                                var exitT: f32 = mid+sqrt(h);
                                drop = vec4f((delta+rd*sqrt(h))/r,exitT);
                            }
                        }
                        if (drop.a < hit.a && drop.a < 119.0 && (!moving || drop.a>clipT)) {
                            normal = drop.xyz;
                            st = head.xyz;
                            id = head.w;
                            kind = 4.0;
                            hit.a = drop.a;
                        }
                    }
                    continue;
                }
                // Nearest point on a bowed stipe in the plane normal
                // to this ray. Then intersect the local tapered tube.
                var axis0: vec3f = head.xyz-stem.xyz;
                var bow: vec3f = vec3f(0.671*(head.w-0.31)+0.219*sin(f32(i)*13.3),0.0,0.19*cos(f32(i)*7.13))*r;
                if (rear) { bow = -bow; }
                if (foot.x<0.911*r && moving && amount>0.001) {
                    var start: vec3f = stem.xyz-eye;
                    for (var m: i32 = 0; m<8; m++) {
                        var v: f32 = (f32(m)+1.0)*0.125;
                        var u: f32 = v-0.0625;
                        var end: vec3f = stem.xyz-eye+v*axis0+bow*(4.0*v*(1.0-v));
                        var radius: f32 = r*(0.061+0.055*sq(u)+0.057*(1.0-u)+0.009*cos(16.3*u+head.w));
                        var pick: vec2f = stalkHit(start,end,rd,radius,clipT);
                        if (pick.x<hit.a) {
                            normal = normalize(rd*pick.x-mix(start,end,pick.y)+vec3f(0.000001));
                            st = vec3f(atan2(normal.x,normal.z),(f32(m)+pick.y)*0.125,0.0);
                            kind = 0.0;
                            id = head.w;
                            hit.a = pick.x;
                        }
                        start = end;
                    }
                } else if (foot.x<0.911*r) {
                    var u: f32 = foot.y;
                    for (var j1: i32 = 0; j1<2; j1++) {
                        var tangent: vec3f = axis0+4.0*(1.0-2.0*u)*bow;
                        var side: vec3f = tangent-rd*dot(rd,tangent);
                        var pos: vec3f = stem.xyz+u*axis0+bow*(4.0*u*(1.0-u));
                        u = sat(u+dot(eye-pos,side)/max(0.000001,dot(side,side)));
                    }
                    var axisPoint: vec3f = stem.xyz+u*axis0+bow*(4.0*u*(1.0-u));
                    var line: vec3f = normalize(axis0+4.0*(1.0-2.0*u)*bow);
                    var offset: vec3f = axisPoint-eye;
                    var at: f32 = dot(offset,rd);
                    var thickness: f32 = r*(0.061+0.055*sq(u)+0.057*(1.0-u)+0.009*cos(16.3*u+head.w));
                    var closest: vec3f = offset-rd*at;
                    var chord: f32 = sq(thickness)-dot(closest,closest);
                    if (chord>0.0) {
                        var d: f32 = at-sqrt(chord/max(0.011,1.0-sq(dot(rd,line))));
                        if (d<hit.a && (!moving || d>clipT)) {
                            var n: vec3f = rd*d-offset;
                            normal = normalize(n-line*dot(n,line)+vec3f(0.000001));
                            st = vec3f(atan2(normal.x,normal.z),u,0.0);
                            kind = 0.0;
                            id = head.w;
                            hit.a = d;
                        }
                    }
                }
                var tiltAxis: vec3f = vec3f(0.21*(head.w-0.51),0.0,0.22*cos(f32(i)*5.137));
                if (rear) { tiltAxis = -tiltAxis; }
                up = normalize(up+tiltAxis);
                var rel: vec3f = eye-head.xyz;
                var mid: f32 = -dot(rd,rel);
                var q: vec3f = (rel+rd*mid)/r;
                var dist: f32 = dot(q,q);
                if (dist > 2.31 || mid-r > bg.a || (moving && mid+r<=clipT)) { continue; }
                halo += exp(-1.691*dist)*(1.0-smoothstep(1.71,2.31,dist))*(0.31+0.69*head.w)*(1.0-smoothstep(11.0,29.0,mid));
                if (dist > 1.0 || mid-r > hit.a) { continue; }
                var tilt: f32 = dot(rd,up);
                var h: f32 = dot(q,up);
                var aspect: f32 = 0.453+0.183*head.w;
                var e: f32 = 1.0/(aspect*aspect)-1.0;
                var a: f32 = 1.0+e*tilt*tilt;
                var b: f32 = e*h*tilt;
                var disc: f32 = b*b-a*(dist+e*h*h-1.0);
                if (disc < 0.0) { continue; }
                var dx: f32 = (-b-sqrt(disc))/a;
                var cap: f32 = 1.0;
                if (h+tilt*dx < 0.0) {
                    if (tilt <= 0.000001) { continue; }
                    dx = -h/tilt;
                    if (dot(q+rd*dx,q+rd*dx) > 1.0) { continue; }
                    cap = 2.0;
                }
                var d: f32 = mid+r*dx;
                if (moving && d<=clipT) {
                    dx = (-b+sqrt(disc))/a;
                    cap = 1.0;
                    if (h+tilt*dx < 0.0) {
                        if (tilt>= -0.000001) { continue; }
                        dx = -h/tilt;
                        if (dot(q+rd*dx,q+rd*dx)>1.0) { continue; }
                        cap = 2.0;
                    }
                    d = mid+r*dx;
                    if (d<=clipT) { continue; }
                }
                if (d < hit.a) {
                    st = q+rd*dx;
                    normal = normalize(st+e*up*dot(st,up)+0.000001*up);
                    if (cap>1.5) { normal = -up; }
                    axis = up;
                    kind = cap;
                    id = head.w;
                    hit.a = d;
                }
            }
        }
    }
    if (moving && dot(normal,rd)>0.0) { normal = mix(normal,-normal,amount); }
    var color: vec3f = bg.rgb;
    if (kind >= 0.0) {
        var pulse: f32 = glow*(0.851+0.149*sin(2.0*t+id*93.4));
        var src: vec3f = normalize(vec3f(0.161,0.61,0.819));
        var spec: f32 = pow(sat(dot(reflect(rd,normal),src)),41.0);
        var rim: f32 = fourth(1.0-sat(-dot(rd,normal)));

        if (kind==7.0) {
            var tip: f32 = sq(st.y);
            var vein: f32 = 1.0-smoothstep(0.0,0.211,st.x);
            color = mix(vec3f(0.009,0.046,0.004),vec3f(0.141,0.337,0.013),id);
            color *= (0.27+0.77*tip+0.43*vein)*(0.419+1.07*sat(dot(normal,src)));
            color += vec3f(0.493,0.631,0.083)*(rim*0.79+tip*0.33);
            color += vec3f(1.21,1.51,0.983)*spec;
        } else if (kind == 6.0) {
            color = vec3f(0.027,0.027,0.013);
        } else if (kind == 5.0) {
            var vein: f32 = repeatAt(9.11*st.y-0.961*abs(st.x)+0.171*sq(st.x));
            var blade: f32 = 1.0-smoothstep(0.021,0.061,abs(st.x));
            var crystal: f32 = noise2(st.xy*vec2f(37.0,171.0));
            color = mix(vec3f(0.011,0.043,0.003),vec3f(0.173,0.323,0.029),id);
            color *= 0.27+0.31*sq(crystal)+0.39*sat(dot(normal,src))+0.29*rim;
            color *= 0.311+0.689*smoothstep(0.021,0.079,vein);
            color += vec3f(0.167,0.207,0.046)*(0.41*blade+exp(-26.1*st.z))*crystal;
            color += vec3f(0.213,0.871,1.471)*spec*sq(crystal);
            color += vec3f(0.317,1.13,1.73)*sq(crystal)*smoothstep(0.573,0.879,crystal)*exp(-14.3*st.z);
        } else if (kind == 4.0) {
            var key: vec3f = reflect(rd,normal);
            var transmission: vec3f = refract(rd,normal,0.751);
            var sky: f32 = smoothstep(0.11,0.61,key.y);
            var dropLight: f32 = pow(sat(dot(key,normalize(vec3f(0.311,0.46,-0.681)))),27.0);
            var gleam: f32 = exp(-13.3*sq(dot(transmission,src)+0.44));
            color = bg.rgb*0.173+vec3f(0.023,0.19,0.169)*(0.29+0.53*sky);
            color += vec3f(0.49,1.193,1.67)*(0.629*rim+2.41*spec+5.131*dropLight);
            color += vec3f(0.961,0.681,0.136)*gleam*(0.11+rim);
        } else if (kind == 3.0) {
            var velvet: f32 = noise2(st.xy*47.13+vec2f(st.z));
            color = vec3f(0.739,0.921,0.083)*(0.411+0.841*sq(velvet));
            color *= 0.41+1.661*sat(0.47+dot(normal,src))+2.419*rim;
            color += vec3f(0.617,0.811,0.137)*pow(sat(st.x),7.3)*(0.291+0.69*velvet);
            if (st.z >= 288.0) { color *= 0.23; }
        } else {
            color = honeyCap(kind,st,normal,axis,rd,src,id,pulse);
        }
        color = mix(color,vec3f(0.034,0.151,0.149),smoothstep(4.61,33.0,hit.a)*0.871);
    }
    return vec4f(color+vec3f(0.179,0.047,0.002)*halo*glow,hit.a);
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = phase();
    var eye: vec3f = camera();
    var rd: vec3f = viewRay(uv);
    var d: f32 = 110.0;
    if (rd.y < -0.001) { d = -eye.y/rd.y; }
    var pool: bool = d < 27.0;
    var woods: vec4f = forest(uv);
    var stone: f32 = hill(eye,rd,min(d,woods.a));
    var hit: vec4f = vec4f(0.0,0.0,0.0,100.0);
    if (stone < min(d,woods.a)) {
        hit = vec4f(peat(eye+rd*stone,rd,stone),stone);
    } else if (pool && d<woods.a) {
        var p: vec3f = eye+rd*d;
        var flow: vec2f = vec2f(0.51*sin(2.0*t),0.43*cos(t));
        var wave: f32 = fbm(p.xz*vec2f(8.31,31.91)+flow);
        var ripple: f32 = noise2(p.xz*vec2f(4.741,17.31)-flow);
        var rr: vec3f = reflect(rd,vec3f(0.0,1.0,0.0));
        rr = normalize(rr+vec3f(0.071*(wave-0.5),0.117*(ripple-0.5),0.0)*(0.19+uniforms.ripples));
        rr.y = max(0.021,rr.y);
        rr = normalize(rr);
        var o: vec3f = vec3f(eye.x,-eye.y,eye.z);
        var waterT: f32 = eye.y/max(0.0001,rr.y);
        p = o+rr*waterT;
        var land: f32 = hill(p+rr*0.009,rr,19.0);
        var water: vec3f = vec3f(0.011,0.037,0.047)*(0.19+1.47*sq(wave));
        if (land < 24.0) { water = peat(p+rr*(land+0.009),rr,land+d); }
        var mirror: vec4f = toadstools(o,rr,vec4f(water,land+waterT),1,t);
        var shine: f32 = smoothstep(0.643,0.771,wave+0.31*ripple);
        var glint: vec3f = vec3f(0.053,0.211,0.237)*sq(shine);
        hit = vec4f(mirror.rgb*(0.57+0.73*ripple)+glint,d);
        var slope: vec2f = rr.xy/max(0.011,rr.z);
        var grid: vec2f = slope*vec2f(213.33333,133.33333)+vec2f(256.0,0.0);
        var gold: vec2f = textureLoad(shineTex,clamp(vec2i(grid),vec2i(0),vec2i(511,95)),0).xy;
        var motion: f32 = mothView();
        if (motion>0.0) {
            var oct: vec2f = rr.xz/(abs(rr.x)+rr.y+abs(rr.z));
            var proj: vec2f = vec2f(oct.x+oct.y,oct.y-oct.x);
            var a: vec2f = clamp((proj+vec2f(1.0))*vec2f(256.0,48.0)-vec2f(0.5),vec2f(0.0),vec2f(510.997,94.997));
            var uvWeight: vec2f = fract(a);
            var rowA: vec2f = mix(textureLoad(shineTex,vec2i(a),0).zw,textureLoad(shineTex,vec2i(a)+vec2i(1,0),0).zw,uvWeight.x);
            var rowB: vec2f = mix(textureLoad(shineTex,vec2i(a)+vec2i(0,1),0).zw,textureLoad(shineTex,vec2i(a)+vec2i(1,1),0).zw,uvWeight.x);
            gold = mix(gold,mix(rowA,rowB,uvWeight.y),motion);
        }
        var ridge: f32 = noise2(p.xz*vec2f(8.11,53.17)-flow);
        var glimmer: f32 = smoothstep(0.34,0.81,wave*0.39+0.61*ridge);
        var indirect: f32 = (gold.x*0.317+gold.y*0.121)*(0.061+2.57*sq(glimmer));
        var silver: f32 = mix(exp(-sq((slope.x-0.063)/0.093)),exp(-sq((rr.x-0.063)/0.093))*smoothstep(0.21,0.69,rr.z),motion)*pow(sat(0.41+ridge-0.57*wave),9.0);
        var scatter: vec3f = vec3f(1.637,0.517,0.033)*indirect*(0.31+uniforms.lanterns)+vec3f(0.091,0.461,0.591)*silver;
        hit = vec4f(hit.rgb*(0.197+0.65*fourth(1.0+rd.y))+vec3f(0.003,0.008,0.011)+scatter,d);
        var openBed: f32 = motion*smoothstep(0.29,0.79,-rd.y)*(1.0-smoothstep(2.7,8.9,d));
        if (openBed>0.0) {
            var bedAt: vec2f = eye.xz+rd.xz*(d+0.113)+vec2f(wave-0.5,ripple-0.5)*0.023;
            var channel: vec2f = bedAt*vec2f(13.3,19.7);
            var block: vec2f = floor(channel);
            var curl: vec2f = fract(channel)-vec2f(0.5);
            var nearest2: f32 = 9.0;
            var seed: f32 = 0.0;
            var stoneUV: vec2f = vec2f(0.0);
            for (var j: i32 = 0; j<9; j++) {
                var neighbor: vec2f = vec2f(f32(j%3)-1.0,f32(j/3)-1.0);
                var fleck: f32 = hashCell(vec2i(block+neighbor));
                var shift: vec2f = vec2f(fleck,hashCell(vec2i(block+neighbor+vec2f(11.0,37.0))))-vec2f(0.5);
                var local: vec2f = curl-neighbor-0.69*shift;
                var radius: f32 = 0.283+0.193*fleck;
                var q: f32 = dot(local,local)/(radius*radius);
                if (q<nearest2) {
                    nearest2 = q;
                    seed = fleck;
                    stoneUV = local/radius;
                }
            }
            var grit: f32 = noise2(bedAt*137.0+vec2f(0.33*wave));
            var dome: f32 = sqrt(max(0.0,1.0-nearest2));
            var light: f32 = sat(0.43*dome+0.57*stoneUV.y-0.45*stoneUV.x);
            var net: f32 = sq(sat(1.0-abs(2.0*wave+ripple-1.61)*7.3));
            var gem: vec3f = mix(vec3f(0.013,0.061,0.059),vec3f(0.093,0.174,0.107),seed);
            var sand: vec3f = vec3f(0.009,0.039,0.047)*(0.5+0.75*grit);
            var shelf: vec3f = mix(sand,gem*(0.21+1.83*light)*(0.68+0.43*grit),1.0-smoothstep(0.77,1.07,nearest2));
            shelf *= vec3f(0.47,0.81,1.12)*(0.51+1.29*net+0.37*ripple);
            hit = vec4f(hit.rgb*(1.0-0.26*openBed)+shelf*openBed,hit.a);
        }
        var distanceFade: f32 = motion*smoothstep(15.0,27.0,d);
        hit = vec4f(mix(hit.rgb,woods.rgb,distanceFade),hit.a);

    } else {
        hit = woods;
    }
    // A near, water-polished pebble cuts through the reflection plane.
    if (rd.y< -0.031) {
        var stoneHit: vec4f = orb(eye,rd,vec3f(-0.117,-0.063,1.133),vec3f(0.193,0.137,0.207));
        if (stoneHit.a<hit.a) {
            var p: vec3f = eye+rd*stoneHit.a;
            var grade: f32 = fbm(p.xz*17.0);
            var n: vec3f = normalize(stoneHit.xyz+vec3f(0.217*(grade-0.5),0.11,0.163*(noise2(p.xz*93.0)-0.5)));
            var shine: vec3f = reflect(rd,n);
            var flash: f32 = pow(sat(dot(shine,normalize(vec3f(0.317,0.51,0.871)))),29.0);
            var polished: vec3f = vec3f(0.003,0.017,0.031)*(0.19+0.81*grade);
            polished += vec3f(0.29,0.93,1.319)*flash+vec3f(0.317,0.149,0.031)*fourth(abs(shine.x));
            hit = vec4f(polished,stoneHit.a);
        }
    }
    var result: vec4f = toadstools(eye,rd,hit,0,t);
    return result;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
