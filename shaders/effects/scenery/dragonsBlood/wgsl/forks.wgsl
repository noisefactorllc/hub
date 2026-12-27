// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    spread: f32,
    wind: f32,
    veil: f32,
    resin: f32,
    sunset: f32,
    focus: f32,
    motes: f32,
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

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn rigFrame(p: vec3f) -> vec3f {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3f(1.0,1.0,-1.0);
}

// Return the limestone planting site and the tree's growth scale.
fn groveSite(tree: f32) -> vec3f {
    if (tree==0.0) { return vec3f(-2.86,7.53,1.0); }
    if (tree==1.0) { return vec3f(2.76,15.51,0.77); }
    if (tree==2.0) { return vec3f(-5.16,18.2,0.73); }
    if (tree<9.0) {
        var rnd: f32 = hashCell(vec2i(vec2f(tree,55.0)));
        return vec3f(-12.7+2.74*(tree-3.0)+0.53*rnd,12.61+1.91*(tree-3.0)+1.9*rnd,0.31+0.28*rnd);
    }
    if (tree==9.0) { return vec3f(-9.71,0.93,0.86); }
    if (tree==10.0) { return vec3f(-4.62,-7.81,0.80); }
    if (tree==11.0) { return vec3f(1.03,-10.38,0.71); }
    if (tree==12.0) { return vec3f(-13.92,7.09,0.47); }
    if (tree==13.0) { return vec3f(-13.45,-4.85,0.55); }
    if (tree==14.0) { return vec3f(-10.5,-11.82,0.42); }
    if (tree==15.0) { return vec3f(-7.29,-12.28,0.42); }
    if (tree==16.0) { return vec3f(-13.69,-0.71,0.37); }
    return vec3f(1.6,-4.32,0.46);
}

fn authoredEye() -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    return vec3f(0.11+1.28*(uniforms.travel-0.5),1.81+0.71*(uniforms.altitude-0.5)+0.057*sin(3.0*t),-0.33+1.72*(uniforms.approach-0.5)+0.27*sin(2.0*t));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var pos: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),7.0);
    // Keep a low travelling lens clear of the high bedding plane.
    var floorY: f32 = 1.13-0.057*pos.x;
    // Raise a crossing over the umbrella of branches. Read the same
    // sites used for the wood, including the smaller hillside trees.
    if (pos.x<8.0 && pos.x> -21.0 && pos.z<30.0 && pos.z> -19.0) {
        for (var i: i32 = 0; i<18; i++) {
            var site: vec3f = groveSite(f32(i));
            var r: f32 = length(pos.xz-site.xy)/site.z;
            var crown: f32 = 1.0-smoothstep(4.66,6.37,r);
            var canopy: f32 = 0.47-0.057*site.x+site.z*4.99;
            floorY = max(floorY,mix(1.13-0.057*pos.x,canopy,crown));
        }
    }
    var above: f32 = pos.y-floorY;
    if (above<0.23) { pos.y = floorY+0.23*exp((above-0.23)/0.23); }
    return pos;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.32);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y,0.896),-0.047+0.03*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.117*(uniforms.travel-0.5)+0.034);
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn plateau(p: vec2f) -> f32 {
    var z: f32 = p.y;
    var edge: f32 = 4.06+0.69*sin(p.y*0.571)+0.91*sin(p.y*0.24+0.6);
    return 0.041-0.057*p.x+0.086*sin(p.x*0.76+z*0.81)+0.069*cos(z*0.49)-3.91*smoothstep(edge,edge+1.3,p.x);
}
fn trailOff(p: vec2f) -> f32 {
    var s: f32 = p.y;
    return p.x-0.42-0.064*s-0.87*sin(0.73*s-1.5)-0.24*sin(1.28*s+0.67)+0.079*noise2(p*1.57);
}

fn basin(p: vec2f, trail: f32) -> f32 {
    var nearBowl: f32 = length(vec2f((trail-0.027)*2.91,(p.y-4.55)*1.61));
    var farBowl: f32 = length(vec2f((trail+0.085)*2.4,(p.y-7.45)*1.47));
    return min(nearBowl,farBowl)+0.79*(noise2(p*5.6)-0.5)+0.441*(noise2(p*13.3)-0.5);
}

fn karst(p: vec2f) -> f32 {
    var track: f32 = trailOff(p);
    var bank: f32 = smoothstep(0.33,1.17,abs(track));
    var small: f32 = noise2(p*11.0);
    var crumble: f32 = noise2(p*4.64);
    var uv: vec2f = turn(p,0.38)*vec2f(1.28,1.93);
    uv += vec2f(0.15,0.087)*noise2(1.3*p)+vec2f(0.043*small,0.083*crumble);
    // Project intersecting sets of joints through the sloped bedding.
    var cell: vec2f = floor(uv);
    var f: vec2f = fract(uv);
    var seam: vec2f = min(f,vec2f(1.0)-f);
    var fissure: f32 = min(seam.x,seam.y*0.82);
    var stratum: f32 = hashCell(vec2i(cell));
    var folded: f32 = noise2(vec2f(p.x*1.13+p.y*0.39,2.35*p.y));
    var cap: f32 = 0.46*stratum+0.54*folded-0.55*f.x*0.26+0.18*f.y;
    var lip: f32 = smoothstep(0.008,0.103+0.081*small,fissure+0.039*(crumble-0.5));
    var slab: f32 = 0.061+0.167*cap+0.14*smoothstep(0.33,0.41,cap)+0.11*smoothstep(0.62,0.71,cap);
    var floorZ: f32 = plateau(p)-7.11*smoothstep(0.0,7.4,max(-p.x-16.3,p.y-26.3));
    var debris: f32 = 0.016*small+0.047*crumble+0.035*smoothstep(0.41,0.68,folded);
    var fracture: f32 = 0.036*small+0.061*crumble+0.27*slab+0.67*slab*lip;
    var level: f32 = p.y*0.73+0.37*p.x+0.22*folded+0.15*noise2(turn(p,0.84)*0.52)+0.076*crumble;
    var band: f32 = fract(level);
    var bed: f32 = smoothstep(0.016,0.079,band)*(1.0-smoothstep(0.66,0.993,band));
    var flint: f32 = smoothstep(0.03,0.17,seam.x+0.035*small);
    var ledge: f32 = 0.032+0.13*bed+0.154*bed*flint+0.062*stratum;
    var ridges: f32 = mix(fracture,ledge+0.196*fracture,1.0-smoothstep(3.1,11.8,p.y));
    var height: f32 = floorZ+debris+(0.72+0.15*smoothstep(3.0,9.0,p.y))*ridges*bank*smoothstep(0.46,1.95,distance(p,vec2f(-2.86,7.53)));
    var shore: f32 = basin(p,track);
    var water: f32 = mix(-0.136,-0.036,step(6.0,p.y));
    var stones: f32 = smoothstep(0.57,0.83,0.58*small+0.42*crumble);
    return mix(water+0.059*stones,height,smoothstep(0.98,1.43,shore));
}

fn spoke(a: f32) -> vec3f { return vec3f(cos(a),0.0,sin(a)); }

// Keep the inner fans behind the original silhouette during small
// changes of view, then reveal the growth over the crown's center.
fn crownCover() -> f32 {
    var shift: f32 = length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    var angle: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    return smoothstep(0.0,1.15,max(shift,angle));
}

// A fork has a shared parent endpoint. Alternating radial and angular
// splits distribute leaf rosettes across the dome rather than on its rim.
fn junction(path: f32, theta: f32, id: f32, stages: f32, t: f32, rest: f32) -> vec4f {
    var bias: f32 = hashCell(vec2i(vec2f(id,37.0)))-0.5;
    if (path < 0.5) { return vec4f(spoke(theta+0.31)*0.311 + vec3f(-0.062,1.44+0.61*bias,0.051),0.289); }
    var depth: f32 = floor(log2(path)+0.001);
    var h: f32 = (depth+1.0)/(stages+1.0);
    var node: f32 = path;
    var alpha: f32 = theta;
    var outward: f32 = 0.0;
    for (var j: i32 = 0; j < 4; j++) {
        var k: f32 = depth-f32(j);
        if (k < 0.5) { break; }
        var branch: f32 = 4.0*fract(node*0.5)-1.0;
        var a: f32 = hashCell(vec2i(vec2f(node,id+1.0)));
        if (k == 1.0) { alpha += branch*(0.185+0.094*a); }
        if (k == 2.0) { outward += branch*(0.49+0.43*a)*min(1.0,0.62+0.28*(depth-2.0)); }
        if (k == 3.0) { alpha += branch*(0.071+0.064*a); }
        if (k == 4.0) { outward += branch*(0.28+0.25*a); }
        node = floor(node*0.5);
    }
    // Parent and child resolve to the same knuckle, including its rest pose.
    var roll: f32 = hashCell(vec2i(vec2f(id+2.0,path)))-0.5;
    var twist: f32 = hashCell(vec2i(vec2f(path,id+22.0)))-0.5;
    var r: f32 = 0.37+2.46*pow(h,0.817)+outward+0.42*roll+0.33*bias;
    if (h>0.99 && outward<0.0 && rigChanged()) {
        var inner: f32 = smoothstep(0.15,0.44,-outward)*(0.29+0.39*(4.0-stages));
        r -= inner*(0.83+0.34*twist)*crownCover();
    }
    r *= 0.88+0.25*mix(uniforms.spread,0.56,rest)+0.067*sin(theta*3.0);
    var y: f32 = 1.24+3.29*h-0.157*h*h-0.071*r*r*h+0.137*roll+0.18*bias;
    var sway: f32 = 0.125*uniforms.wind*h*h*sin(t*2.0+theta*0.91)+0.020*sin(3.0*t+theta*7.0)*h;
    var pos: vec3f = vec3f(0.11+sway*(1.0-rest),y,0.0)+spoke(alpha+0.25*sin(3.1*h+theta)+0.184*twist)*r;
    return vec4f(pos,(0.343*exp(-2.1*h)+0.011)*(1.0+0.31*twist));
}

// Tangents of the axis-aligned ellipsoid projected onto z = 1.
// Enclosing both caps also encloses the entire tapered trunk segment.
fn silhouette(p: vec3f, r: f32, squash: f32) -> vec4f {
    var k: f32 = max(0.0001,p.z*p.z-r*r);
    var mid: vec2f = p.xy*p.z/k;
    var halfArc: vec2f = r*sqrt(p.xy*p.xy+vec2f(1.0,squash*squash)*k)/k+vec2f(0.00002);
    return vec4f(mid-halfArc,mid+halfArc);
}

// Undo the authored yaw and pitch after applying the program view.
// Bounds and tile lookups then share the sensor's full field of view.
fn groveFrame(v: vec3f) -> vec3f {
    var p: vec3f = rigFrame(v);
    var xz: vec2f = turn(p.xz,-(0.117*(uniforms.travel-0.5)+0.034));
    var yz: vec2f = turn(vec2f(p.y,xz.y),0.047-0.03*(uniforms.altitude-0.5));
    return vec3f(xz.x,yz);
}

fn groveScale() -> vec2f {
    return vec2f(4.0,2.5)*0.896*min(uniforms.resolution.y,uniforms.resolution.x*1.32)/(uniforms.resolution*rigFov());
}

// A capsule crossing the eye plane never projects to a bounded ellipse.
// Clip it against the side planes before admitting it to every tile.
fn groveBounds(p: vec3f, q: vec3f, a: f32, b: f32) -> vec4f {
    var scale: vec2f = groveScale();
    if (max(p.z+a,q.z+b)<=0.0) { return vec4f(9.0); }
    if (min(p.z-a,q.z-b)<=0.01) {
        var rangeXY: vec2f = vec2f(2.0,1.25)/scale;
        var normal: vec2f = sqrt(vec2f(1.0)+rangeXY*rangeXY);
        var pa: vec2f = rangeXY*p.z+normal*a;
        var qb: vec2f = rangeXY*q.z+normal*b;
        var gap: vec2f = min(max(pa-p.xy,qb-q.xy),max(pa+p.xy,qb+q.xy));
        if (min(gap.x,gap.y)< -0.00001) { return vec4f(9.0); }
        return vec4f(-9.0,-9.0,9.0,9.0);
    }
    var lo: vec4f = silhouette(p,a,1.0);
    var hi: vec4f = silhouette(q,b,1.0);
    return vec4f(min(lo.xy,hi.xy)*scale,max(lo.zw,hi.zw)*scale);
}

// Each mask starts with a coarse tile rectangle in the otherwise
// unused radius of its resting endpoint. Mixed-tree masks stay open.
fn groveMask(root: vec3f, scale: f32) -> f32 {
    var center: vec3f = groveFrame(root+vec3f(0.0,1.8*scale,0.0)-camera());
    var radius: f32 = 7.61*scale;
    if (root.x>0.0) { radius += 4.4; }
    var box: vec4f = groveBounds(center,center,radius,radius);
    if (box.x>2.0 || box.y>1.25 || box.z< -2.0 || box.w< -1.25) { return 0.0; }
    var tile: vec4f = clamp(floor(box*16.0+vec4f(32.0,20.0,32.0,20.0)),vec4f(0.0),vec4f(63.0,39.0,63.0,39.0));
    return 1.0+dot(tile,vec4f(1.0,64.0,4096.0,262144.0));
}

// Paired endpoints and their radii, followed by the projected bounds.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = fract(uniforms.time)*6.28318531;
    var rest: f32 = step(3.0,pixel.x);
    var row: f32 = floor(pixel.y);
    if (row>=1906.0 && !rigChanged()) { return vec4f(9.0,9.0,9.0,0.0); }
    var i: f32 = row;
    var tree: f32 = 0.0;
    var arms: f32 = 16.0;
    var count: f32 = 60.0;
    var stages: f32 = 4.0;
    if (i>=960.0 && i<1194.0) {
        tree = 1.0;
        i -= 960.0;
        arms = 9.0; count = 26.0; stages = 3.0;
    } else if (i>=1194.0 && i<1402.0) {
        tree = 2.0;
        i -= 1194.0;
        arms = 8.0; count = 26.0; stages = 3.0;
    } else if (i>=1402.0 && i<1906.0) {
        i -= 1402.0;
        tree = 3.0+floor(i/84.0);
        i -= (tree-3.0)*84.0;
        arms = 6.0; count = 14.0; stages = 2.0;
    } else if (i>=1906.0 && i<2530.0) {
        i -= 1906.0;
        tree = 9.0+floor(i/208.0);
        i -= (tree-9.0)*208.0;
        arms = 8.0; count = 26.0; stages = 3.0;
    } else if (i>=2530.0 && i<3034.0) {
        i -= 2530.0;
        tree = 12.0+floor(i/84.0);
        i -= (tree-12.0)*84.0;
        arms = 6.0; count = 14.0; stages = 2.0;
    } else if (i>=3034.0) {
        i -= 3034.0;
        tree = floor(0.5*i);
        i -= 2.0*tree;
        arms = 1.0; count = 2.0; stages = 0.0;
    }
    var planting: vec3f = groveSite(tree);
    var site: vec2f = planting.xy;
    var scale: f32 = planting.z;
    var k: f32 = floor(i/count);
    var j: f32 = i-count*k;
    var id: f32 = 31.0*tree+k;
    var a: f32 = hashCell(vec2i(vec2f(id,7.0)));
    var b: f32 = hashCell(vec2i(vec2f(id,13.0)));
    var theta: f32 = (k+0.41*a)*6.28318531/arms+1.23*tree;
    var root: vec3f = vec3f(site.x,plateau(site)+0.21,site.y);
    if (tree == 0.0) { root.y -= 0.11; }
    var base: vec3f = spoke(theta+0.17*b)*(0.57+0.24*a)+vec3f(0.0,0.35+0.41*b,0.0);
    var start: vec4f = vec4f(base,0.341+0.043*b);
    var end: vec4f = junction(0.0,theta,id,stages,t,rest);
    if (row>=3034.0) {
        // Offset the paired rosettes in height, bearing and wind phase.
        var fill: f32 = crownCover();
        if (fill<0.005) { return vec4f(9.0,9.0,9.0,0.0); }
        var seed: f32 = hashCell(vec2i(vec2f(tree+57.0,i+21.0)));
        var az: f32 = 6.28318531*hashCell(vec2i(vec2f(tree+21.0,81.0)))+2.96*i+0.26*seed;
        var sway: f32 = 0.095*uniforms.wind*sin(2.0*t+az)*(1.0-rest);
        var center: vec3f = spoke(az)*(0.41+0.19*seed)+vec3f(0.11+sway,3.92+0.15*seed,0.0);
        var r: f32 = (1.22+0.17*hashCell(vec2i(vec2f(tree,i+90.0))))*(0.88+0.25*mix(uniforms.spread,0.56,rest))*fill;
        start = vec4f(center,-r);
        end = vec4f(center,r);
    } else if (j == 0.0) {
        end = vec4f(spoke(theta)*(1.25+0.66*a)+vec3f(0.0,0.211*b,0.0),0.21);
        start = vec4f(base,0.33);
    } else if (j == 1.0) {
        start = vec4f(spoke(theta)*(1.25+0.66*a)+vec3f(0.0,0.211*b,0.0),0.21);
        end = vec4f(spoke(theta+0.49*(b-0.46))*(2.25+0.88*b)+vec3f(0.0,-0.46,0.0),0.081);
    } else if (j == 2.0 || j == 50.0) {
        if (tree == 0.0) {
            var offset: vec3f = vec3f(-0.061,0.06*b,0.04)+spoke(theta+0.91)*(0.046+0.161*b);
            var waist: vec4f = vec4f(mix(base,end.xyz,0.43)+offset,0.298+0.042*a);
            if (j == 2.0) { end = waist; } else { start = waist; }
        }
    } else if (j >= 58.0) {
        var hand: f32 = (j-58.5)*2.0;
        start = vec4f(spoke(theta)*(1.25+0.66*a)+vec3f(0.0,0.211*b,0.0),0.126);
        end = vec4f(spoke(theta+hand*(0.18+0.15*b))*(1.89+0.41*a+0.19*hand),0.061);
    } else if (j >= 3.0) {
        var leaves: f32 = exp2(stages);
        var first: f32 = min(50.0,count)-leaves;
        var path: f32 = j-2.0;
        if (j >= first && j < 50.0) { path = j-first+leaves; }
        if (j >= 51.0) { path = j-50.0; }
        start = junction(floor(path*0.5),theta,id,stages,t,rest);
        end = junction(path,theta,id,stages,t,rest);
        if (tree == 0.0 && path <= 7.0) {
            var side: f32 = hashCell(vec2i(vec2f(path+15.0,id)));
            var torque: f32 = hashCell(vec2i(vec2f(id,path+23.0)));
            var bend: vec3f = spoke(theta+1.55)*(side-0.5)*0.41+vec3f(0.0,0.29*(torque-0.5),0.0);
            var knuckle: vec4f = vec4f(mix(start.xyz,end.xyz,0.47)+bend,mix(start.w,end.w,0.74)*(0.84+0.23*side));
            if (j < 50.0) { end = knuckle; } else { start = knuckle; }
        }
        if (j >= first && j < 50.0) {
            var r: f32 = 0.521+0.074*hashCell(vec2i(vec2f(path,id)))+0.145*(4.0-stages);
            start = vec4f(end.xyz+vec3f(0.0,0.08,0.0),-r);
            end = vec4f(start.xyz,r);
        }
    }
    // Different exposures to prevailing wind give the smaller trees a lean.
    if (tree > 0.5) {
        var lean: f32 = 0.28*cos(tree*7.16);
        var shape: f32 = 0.79+0.17*hashCell(vec2i(vec2f(79.0,tree)));
        start.x += lean*start.y;
        end.x += lean*end.y;
        start.y *= shape;
        end.y *= shape;
    }
    start = vec4f(root+scale*start.xyz,scale*start.w);
    end = vec4f(root+scale*end.xyz,scale*end.w);
    if (row<3034.0 && j == 0.0) { end.y = mix(end.y,karst(end.xz),0.43); }
    if (row<3034.0 && (j == 1.0 || j >= 58.0)) {
        start.y = mix(start.y,karst(start.xz),0.43);
        end.y = karst(end.xz)-0.093;
    }
    // Bind grain and resin to the undeformed endpoints, including the joins.
    if (pixel.x > 4.0) { return end; }
    if (pixel.x > 3.0) {
        if (i32(row)%24==0) {
            var code: f32 = -1.0;
            if (rigChanged() && i+23.0<arms*count) { code = groveMask(root,scale); }
            return vec4f(start.xyz,code);
        }
        return start;
    }
    if (pixel.x < 1.0) { return start; }
    if (pixel.x < 2.0) { return end; }
    var p: vec3f = start.xyz-camera();
    var q: vec3f = end.xyz-camera();
    if (rigChanged()) {
        return groveBounds(groveFrame(p),groveFrame(q),abs(start.w),abs(end.w));
    }
    if (start.w < 0.0) { return silhouette(p,-start.w,1.0/2.04); }
    var aCap: vec4f = silhouette(p,start.w,1.0);
    var bCap: vec4f = silhouette(q,end.w,1.0);
    return vec4f(min(aCap.xy,bCap.xy),max(aCap.zw,bCap.zw));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
