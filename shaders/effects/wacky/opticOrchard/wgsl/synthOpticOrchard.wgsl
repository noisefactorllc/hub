@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(4) var<uniform> pupilSize: f32;
@group(0) @binding(5) var<uniform> striping: f32;
@group(0) @binding(6) var<uniform> gloss: f32;
@group(0) @binding(7) var<uniform> alpha: f32;
@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(10) var inputTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;

struct Hit {
    dist: f32,
    normal: vec3f,
    pigment: f32,
    surface: f32,
    along: f32,
};

fn seed(cell: vec2f) -> f32 {
    var a: u32 = u32(i32(cell.x+8192.0))*374761393u + u32(i32(cell.y+8192.0))*668265263u;
    a = (a ^ (a >> 13u))*1274126177u;
    return f32((a ^ (a >> 16u)) & 65535u)/65536.0;
}

fn fruit(h: Hit, eye: vec3f, ray: vec3f, c: vec3f, radius: f32, dye: f32, layer: f32) -> Hit {
    var v: vec3f = c-eye;
    var t: f32 = dot(v,ray);
    var p: vec3f = v-ray*t;
    var k: f32 = radius*radius-dot(p,p);
    if (k>0.0) {
        var d: f32 = t-sqrt(k);
        if (d>0.01 && d<h.dist) { return Hit(d,(ray*d-v)/radius,dye,layer,0.0); }
    }
    return h;
}

// A cylindrical section with a rounded end. The distance along the center
// line lets the lacquer continue from one section to the next.
fn tube(h: Hit, eye: vec3f, ray: vec3f, a: vec3f, b: vec3f, radius: f32, dye: f32, layer: f32, u: f32) -> Hit {
    var v: vec3f = a-eye;
    var axis: vec3f = normalize(b-a);
    var r: vec3f = ray-axis*dot(ray,axis);
    var d: vec3f = v-axis*dot(v,axis);
    var inv: f32 = 1.0/max(0.000001,dot(r,r));
    var at: f32 = dot(r,d)*inv;
    var side: vec3f = d-r*at;
    var k: f32 = radius*radius-dot(side,side);
    if (k<=0.0) { return h; }
    var t: f32 = at-sqrt(k*inv);
    if (t>=h.dist) { return h; }
    var axial: f32 = dot(t*ray-v,axis);
    if (t>0.01 && axial>=0.0 && axial<=length(b-a)) {
        return Hit(t,(r*t-d)/radius,dye,layer,u+axial);
    }
    var tip: Hit = fruit(h,eye,ray,b,radius,dye,layer);
    if (tip.dist<h.dist) { tip.along = u+length(b-a); }
    return tip;
}

fn arc(h: Hit, eye: vec3f, ray: vec3f, a: vec3f, control: vec3f, b: vec3f, radius: f32, dye: f32, layer: f32) -> Hit {
    var ac: vec3f = 0.5*(a+control);
    var bc: vec3f = 0.5*(b+control);
    var lo: vec3f = min(min(a,b),min(ac,bc))-vec3f(radius);
    var hi: vec3f = max(max(a,b),max(ac,bc))+vec3f(radius);
    var invRay: vec3f = vec3f(1.0)/(max(abs(ray),vec3f(0.0000001))*(step(vec3f(0.0),ray)*2.0-vec3f(1.0)));
    var l: vec3f = (lo-eye)*invRay;
    var delHi: vec3f = (hi-eye)*invRay;
    var start: vec3f = min(l,delHi);
    var finish: vec3f = max(l,delHi);
    if (min(min(finish.x,finish.y),min(finish.z,h.dist)) < max(0.0,max(start.z,max(start.x,start.y)))) { return h; }
    var result: Hit = fruit(h,eye,ray,a,radius,dye,layer);
    var last: vec3f = a;
    var u: f32 = 0.0;
    var at: f32 = -1.0;
    for (var i: i32 = 1; i<=8; i += 1) {
        var f: f32 = f32(i)/8.0;
        var p: vec3f = mix(mix(a,control,f),mix(control,b,f),f);
        var size: f32 = length(p-last);
        var next: Hit = tube(result,eye,ray,last,p,radius,dye,layer,u);
        if (next.dist<result.dist) {
            at = f-0.125*(1.0-clamp((next.along-u)/size,0.0,1.0));
            result = next;
        }
        u += size;
        last = p;
    }
    // Slide the contact onto the true curve, so that no joint shows. The
    // rounded caps at both ends are exact already.
    if (at<=0.0 || at>=1.0) { return result; }
    var slope: vec3f = 2.0*(control-a);
    var turn: vec3f = a-2.0*control+b;
    for (var i: i32 = 0; i<2; i += 1) {
        var tangent: vec3f = slope+2.0*at*turn;
        var speed: f32 = length(tangent);
        var axis: vec3f = tangent/speed;
        var v: vec3f = a+at*(slope+at*turn)-eye;
        var r: vec3f = ray-axis*dot(ray,axis);
        var d: vec3f = v-axis*dot(v,axis);
        var inv: f32 = 1.0/max(0.000001,dot(r,r));
        var along: f32 = dot(r,d)*inv;
        var side: vec3f = d-r*along;
        var t: f32 = along-sqrt(max(0.0,radius*radius-dot(side,side))*inv);
        var moved: f32 = at+dot(t*ray-v,axis)/speed;
        if (moved<=0.0 || moved>=1.0) { return result; }
        at = moved;
        result.normal = normalize(r*t-d);
        if (t>0.01 && t<h.dist) { result.dist = t; }
    }
    return result;
}

fn iris(n: vec3f, color: f32, size: f32) -> vec3f {
    var q: vec2f = (n.xy - vec2f(0.16,-0.09))/size;
    var rho: f32 = length(q);
    var az: f32 = atan2(q.y,q.x);
    var glass: vec3f = mix(vec3f(0.01,0.45,0.72),vec3f(0.99,0.23,0.045),color);
    var filament: f32 = 0.71+0.28*sin(73.0*az+3.1*sin(14.0*az)+rho*3.7);
    var ring: vec3f = glass*filament*(1.0-smoothstep(0.48,0.68,rho));
    ring += vec3f(0.07,0.12,0.03)*sin(6.0*rho);
    var pupil: vec3f = mix(vec3f(0.008,0.018,0.064),ring,smoothstep(0.257,0.293,rho));
    return mix(pupil,vec3f(0.98,0.921,0.83),smoothstep(0.65,0.72,rho));
}

fn pigments(kind: f32) -> vec3f {
    var f: f32 = fract(kind);
    if (f<0.12) { return vec3f(0.08,0.26,0.65); }
    if (f<0.24) { return vec3f(0.07,0.68,0.67); }
    if (f<0.33) { return vec3f(0.96,0.26,0.055); }
    if (f<0.45) { return vec3f(0.88,0.12,0.41); }
    if (f<0.53) { return vec3f(0.53,0.14,0.71); }
    if (f<0.62) { return vec3f(0.98,0.46,0.62); }
    if (f<0.72) { return vec3f(0.951,0.71,0.45); }
    if (f<0.79) { return vec3f(0.81,0.85,0.89); }
    if (f<0.91) { return vec3f(1.0,0.57,0.04); }
    return vec3f(0.13,0.51,0.04);
}

// The camera tracks along a repeating thicket. Bound the ray by its
// depth and height before looking up the spans it crosses horizontally.
const TRACK: f32 = 3.84;

fn sections(eye: vec3f, ray: vec3f, limit: f32, lo: vec3f, hi: vec3f) -> vec2f {
    var inv: vec2f = vec2f(1.0)/(max(abs(ray.yz),vec2f(0.0000001))*(step(vec2f(0.0),ray.yz)*2.0-vec2f(1.0)));
    var l: vec2f = (lo.yz-eye.yz)*inv;
    var u: vec2f = (hi.yz-eye.yz)*inv;
    var enter: vec2f = min(l,u);
    var leave: vec2f = max(l,u);
    var begin: f32 = max(0.0,max(enter.x,enter.y));
    var endAt: f32 = min(limit,min(leave.x,leave.y));
    if (endAt<begin) { return vec2f(1.0,0.0); }
    var a: f32 = eye.x+begin*ray.x;
    var b: f32 = eye.x+endAt*ray.x;
    return vec2f(ceil((min(a,b)-hi.x)/TRACK),floor((max(a,b)-lo.x)/TRACK));
}

fn clusterVisible(h: Hit, eye: vec3f, ray: vec3f, center: vec3f, radius: f32) -> bool {
    var delta: vec3f = center-eye;
    var closest: vec3f = delta-ray*clamp(dot(delta,ray),0.0,h.dist);
    return dot(closest,closest)<radius*radius;
}

// Coral banks with lattice cells at several depths, each bearing curved
// stalks, ribbed buds, glass pupils and smaller spores around the root.
fn bed(h: Hit, eye: vec3f, ray: vec3f, cell: vec2f, gap: f32, depth: f32, column: f32) -> Hit {
    var root: vec3f = vec3f(cell*gap,-depth);
    var v: vec3f = root-eye;
    var lateral: f32 = abs(v.x*ray.z-v.z*ray.x);
    if (lateral>1.017*gap*length(ray.xz)) { return h; }
    var lift: f32 = v.y*ray.z-v.z*ray.y;
    if (min(lift,lift+1.28*gap*ray.z)>gap*0.83 || max(lift,lift+1.28*gap*ray.z)< -0.83*gap) { return h; }
    var idx: vec2f = vec2f(column+floor(depth*13.0),cell.y);
    var a: f32 = seed(idx);
    var b: f32 = seed(idx+vec2f(11.0,9.0));
    var c: f32 = seed(idx+vec2f(73.0,43.0));
    root += vec3f(0.37*(b-0.5),0.33*(c-0.5),0.25*(a-0.5))*gap;
    var width: f32 = 0.072+0.173*a;
    var reach: f32 = 0.24+0.69*b;
    var curve: f32 = 0.386*(2.0*c-1.0);
    var stem: vec3f = root+vec3f(curve*0.21,reach,0.187)*gap;
    var lip: vec3f = stem+vec3f(curve,0.085+0.12*a,0.318)*gap;
    var r: f32 = width*gap;
    var best: Hit = h;
    if (clusterVisible(h,eye,ray,root+vec3f(0.0,0.5*reach,0.26)*gap,1.13*gap)) {
        best = tube(best,eye,ray,root,stem,0.77*r,b,1.0,0.0);
        best = tube(best,eye,ray,stem,lip,0.77*r,b,1.0,reach);
        best = fruit(best,eye,ray,lip,r,b,3.0);
        if (a>0.61 && c<0.66) {
            best = fruit(best,eye,ray,lip+vec3f(0.01,0.04,r*0.71),0.78*r,c,2.0);
        }
    }
    if (!clusterVisible(best,eye,ray,root,0.706*gap)) { return best; }
    best = fruit(best,eye,ray,root,(0.458+0.157*c)*gap,c,4.0);
    best = fruit(best,eye,ray,root+vec3f(-0.239,0.07,0.363)*gap,(0.067+0.149*b)*gap,a,3.0);
    best = fruit(best,eye,ray,root+vec3f(0.23,0.23,0.358)*gap,(0.083+0.149*c)*gap,b+0.81,0.0);
    if (b>0.49) {
        var core: vec3f = root+gap*vec3f(-0.022,-0.052,0.337);
        var feeler: vec3f = core+gap*vec3f(0.171,-0.302,0.092);
        best = tube(best,eye,ray,core,feeler,0.111*gap,c,1.0,0.0);
        best = fruit(best,eye,ray,feeler,0.155*gap,a+0.14,3.0);
    }
    best = fruit(best,eye,ray,root+vec3f(0.312,0.045,0.416)*gap,0.082*gap,b,0.0);
    best = fruit(best,eye,ray,root+vec3f(0.125,0.005,0.445)*gap,0.107*gap,a,3.0);
    best = fruit(best,eye,ray,root+vec3f(-0.25,0.326,0.31)*gap,0.124*gap,a+0.27,0.0);
    best = fruit(best,eye,ray,root+vec3f(-0.052,0.155,0.46)*gap,0.082*gap,b,0.0);
    best = fruit(best,eye,ray,root+vec3f(0.162,-0.163,0.422)*gap,0.074*gap,c+0.2,0.0);
    return best;
}

fn wall(h: Hit, eye: vec3f, ray: vec3f, gap: f32, depth: f32, ceiling: f32) -> Hit {
    if (abs(ray.z)<0.001) { return h; }
    var d: f32 = (-depth-eye.z)/ray.z;
    if (d<0.0 || d>h.dist+gap/abs(ray.z)) { return h; }
    var atWall: vec2f = (eye.xy+d*ray.xy)/gap;
    var row: vec2f = floor(atWall+vec2f(0.5,0.22));
    var span: f32 = floor(TRACK/gap+0.5);
    var best: Hit = h;
    for (var j: i32 = -1; j<=1; j += 1) {
        for (var i: i32 = -1; i<=1; i += 1) {
            var tile: vec2f = row+vec2f(f32(i),f32(j));
            var column: f32 = tile.x-span*floor(tile.x/span+0.5);
            var crest: f32 = ceiling-0.39*sin(TAU*column/span)+0.39*sin(TAU*column*2.0/span);
            if (tile.y*gap>crest) { continue; }
            best = bed(best,eye,ray,tile,gap,depth,column);
        }
    }
    return best;
}

fn orchard(eye: vec3f, ray: vec3f, t: f32) -> Hit {
    var h: Hit = Hit(40.0,vec3f(0.0),0.0,0.0,0.0);
    // Low lacquered reeds are set among the glass eggs.
    var banks: vec2f = sections(eye,ray,h.dist,vec3f(-2.118,-2.47,-6.147),vec3f(2.59,0.176,-4.944));
    for (var k: i32 = 0; k<12; k += 1) {
        var lane: f32 = banks.x+f32(k);
        if (lane>banks.y) { break; }
        var local: vec3f = eye-vec3f(lane*TRACK,0.0,0.0);
        for (var j: i32 = 0; j<17; j += 1) {
            var id: f32 = f32(j);
            var u: f32 = seed(vec2f(3.0,id));
            var v: f32 = seed(vec2f(id,71.0));
            var w: f32 = seed(vec2f(11.0,id));
            var x: f32 = 0.227*id-1.61;
            var root: vec3f = vec3f(x,-2.158+0.371*u,-5.937+0.583*v);
            var hgt: f32 = 0.683+0.952*w;
            var high: vec3f = root+vec3f(0.24*u,hgt-0.21,0.038);
            var end: vec3f = high+vec3f(-0.327+0.517*v,0.19+0.117*u,0.147);
            if (abs((x-local.x)*ray.z-(root.z-local.z)*ray.x)>0.66) { continue; }
            if (!clusterVisible(h,local,ray,root+vec3f(0.09,hgt*0.5,0.086),hgt*0.5+0.287)) { continue; }
            var radius: f32 = 0.028+0.089*v;
            h = tube(h,local,ray,root,high,radius,u,1.0,0.0);
            h = tube(h,local,ray,high,end,0.76*radius,u,1.0,hgt);
            h = fruit(h,local,ray,end,radius*1.31,w,0.0);
            h = fruit(h,local,ray,end+radius*vec3f(-0.51,0.643,0.783),radius*0.632,v,3.0);
            h = fruit(h,local,ray,high+vec3f(-0.042,0.006,radius),radius*0.727,u+0.471,0.0);
        }
    }
    // A moving fringe carries glass eggs from left to right along the foot
    // of the bank. The pattern repeats in world coordinates.
    if (abs(ray.z)>0.0001) {
        for (var i: i32 = 0; i<5; i += 1) {
            var j: f32 = f32(i);
            var z: f32 = -4.21-0.34*j;
            var d: f32 = (z-eye.z)/ray.z;
            var u: f32 = eye.x + d*ray.x;
            var pitch: f32 = 1.04+0.134*j;
            var offsetX: f32 = (3.0*pitch-TRACK)*t;
            var x: f32 = offsetX+pitch*(0.316*j+floor((u-offsetX)/pitch-0.316*j+0.5));
            var y: f32 = -1.893+0.164*j;
            var above: f32 = (y-eye.y)*ray.z-(z-eye.z)*ray.y;
            if (abs(above)>0.31*abs(ray.z)+0.26*abs(ray.y)) { continue; }
            for (var k: i32 = -1; k<=1; k += 1) {
                var q: vec3f = vec3f(x+f32(k)*pitch,y,z);
                h = fruit(h,eye,ray,q,0.105+0.036*j,0.371*j,0.0);
                h = fruit(h,eye,ray,q+vec3f(0.29,0.052,0.097),0.097,0.17+0.161*j,3.0);
                if (i==2) {
                    h = fruit(h,eye,ray,q+vec3f(-0.06,0.073,0.129),0.103,0.16,2.0);
                    h = fruit(h,eye,ray,q+vec3f(0.09,0.082,0.118),0.091,0.77,2.0);
                }
            }
        }
    }
    var ribbons: vec2f = sections(eye,ray,h.dist,vec3f(-1.991,-2.45,-5.192),vec3f(2.61,-0.999,-3.177));
    for (var k: i32 = 0; k<12; k += 1) {
        var lane: f32 = ribbons.x+f32(k);
        if (lane>ribbons.y) { break; }
        var localEye: vec3f = eye-vec3f(lane*TRACK,0.0,0.0);
        for (var i: i32 = 0; i<5; i += 1) {
            var j: f32 = f32(i);
            var z: f32 = -3.717-0.195*j;
            var y: f32 = -1.801+0.038*j;
            var a: f32 = seed(vec2f(j,29.0));
            var b: f32 = seed(vec2f(47.0,j));
            // Symmetric handles give the ribbons a shared tangent at the
            // midpoint and where each strand joins the following repeat.
            var knot: vec3f = vec3f(-1.61,y+0.166*a,z+0.061*b);
            var crossAt: vec3f = knot+vec3f(0.5*TRACK,0.0,0.0);
            var tangent: vec3f = vec3f(0.92+0.083*b,0.144+0.167*a-0.239*b,-0.245-0.052*b);
            var radius: f32 = 0.062+0.037*b;
            h = arc(h,localEye,ray,knot,crossAt-tangent,crossAt,radius,0.367*j,5.0);
            h = arc(h,localEye,ray,crossAt,crossAt+tangent,knot+vec3f(TRACK,0.0,0.0),radius,0.367*j,5.0);
        }
        if (clusterVisible(h,localEye,ray,vec3f(0.935,-1.391,-4.161),0.591)) {
            h = arc(h,localEye,ray,vec3f(0.877,-1.73,-4.138),vec3f(0.693,-1.012,-4.125),vec3f(1.027,-1.274,-4.13),0.068,0.84,0.0);
            h = arc(h,localEye,ray,vec3f(1.027,-1.274,-4.13),vec3f(1.361,-1.536,-4.135),vec3f(1.095,-1.705,-4.111),0.068,0.84,0.0);
            h = fruit(h,localEye,ray,vec3f(0.827,-1.279,-4.082),0.044,0.881,0.0);
        }
    }
    var flowers: vec2f = sections(eye,ray,h.dist,vec3f(-1.69,-2.11,-7.31),vec3f(2.192,2.04,-4.968));
    for (var k: i32 = 0; k<12; k += 1) {
        var lane: f32 = flowers.x+f32(k);
        if (lane>flowers.y) { break; }
        var localEye: vec3f = eye-vec3f(lane*TRACK,0.0,0.0);
        // The bow travels with the planting row. At the end of a glide the
        // neighboring row has taken its place at exactly the same inclination.
        var arcPhase: f32 = lane+t;
        var wave: f32 = sin(1.84*arcPhase);
        var drop: f32 = 1.0-cos(2.53*arcPhase);
        var canopyEye: vec3f = localEye-vec3f(0.184*wave,0.553*wave-0.161*drop,-0.086*drop);
        var seedEye: vec3f = localEye-vec3f(-0.171*wave,-0.283*wave+0.114*drop,0.0);
        var vineEye: vec3f = localEye-vec3f(0.19*wave,0.43*sin(2.37*arcPhase)+0.132*drop,0.0);
        var budEye: vec3f = localEye-vec3f(-0.114*wave,-0.535*wave-0.075*drop,0.0);
        // Monocular flowers nested in porcelain leaf cups.
        h = fruit(h,canopyEye,ray,vec3f(-0.312,0.735,-6.61),0.458,0.19,1.0);
        h = fruit(h,canopyEye,ray,vec3f(-0.235,0.725,-6.23),0.324,0.23+0.244*drop,2.0);
        if (clusterVisible(h,seedEye,ray,vec3f(-0.953,-1.021,-5.544),0.846)) {
            h = fruit(h,seedEye,ray,vec3f(-0.949,-1.083,-5.76),0.512,0.082,1.0);
            h = fruit(h,seedEye,ray,vec3f(-0.953,-0.882,-5.39),0.243,0.87,2.0);
            h = arc(h,seedEye,ray,vec3f(-1.247,-0.86,-5.27),vec3f(-0.967,-0.577,-5.08),vec3f(-0.682,-0.86,-5.25),0.062,0.71,0.0);
            h = arc(h,seedEye,ray,vec3f(-1.24,-0.89,-5.24),vec3f(-0.974,-1.115,-5.15),vec3f(-0.671,-0.88,-5.268),0.056,0.71,0.0);
        }
        h = arc(h,canopyEye,ray,vec3f(-0.697,0.14,-6.57),vec3f(-0.55,1.72,-6.39),vec3f(0.128,0.844,-6.43),0.099,0.85,1.0);
        if (clusterVisible(h,canopyEye,ray,vec3f(-0.275,0.695,-6.179),0.752)) {
            // A gilded pearl comb embraces the main eye.
            h = arc(h,canopyEye,ray,vec3f(-0.622,0.822,-6.155),vec3f(-0.448,1.296,-6.117),vec3f(-0.018,1.011,-6.146),0.053,0.179,1.0);
            h = arc(h,canopyEye,ray,vec3f(-0.684,0.607,-6.058),vec3f(-0.304,0.094,-6.094),vec3f(0.051,0.588,-6.203),0.048,0.184,0.0);
            h = arc(h,canopyEye,ray,vec3f(-0.712,0.604,-6.117),vec3f(-0.341,0.021,-6.069),vec3f(0.103,0.54,-6.146),0.032,0.878,1.0);
            for (var i: i32 = 0; i<9; i += 1) {
                var j: f32 = f32(i);
                var f: f32 = 0.125*j;
                var q: vec3f = vec3f(-0.68+0.768*f,0.511-0.96*f*(1.0-f),-6.022+0.08*f);
                h = fruit(h,canopyEye,ray,q,0.033+0.037*seed(vec2f(j,2.0)),0.17*j,0.0);
            }
        }
        if (clusterVisible(h,seedEye,ray,vec3f(-0.949,-1.211,-5.431),0.657)) {
            h = arc(h,seedEye,ray,vec3f(-1.349,-0.959,-5.572),vec3f(-0.995,-1.603,-5.272),vec3f(-0.493,-1.106,-5.43),0.066,0.182,1.0);
            h = arc(h,seedEye,ray,vec3f(-1.341,-0.965,-5.598),vec3f(-0.981,-1.698,-5.343),vec3f(-0.482,-1.133,-5.421),0.04,0.095,1.0);
        }
        if (clusterVisible(h,vineEye,ray,vec3f(0.625,-0.116,-5.958),0.624)) {
            // The snout and open lower jaw of a small chattering vine.
            h = fruit(h,vineEye,ray,vec3f(0.491,-0.092,-6.09),0.261,0.51,0.0);
            h = fruit(h,vineEye,ray,vec3f(0.609,0.046,-5.872),0.149,0.76,2.0);
            h = arc(h,vineEye,ray,vec3f(0.449,-0.121,-5.841),vec3f(0.593,0.017,-5.636),vec3f(0.894,-0.077,-5.753),0.069,0.84,0.0);
            h = arc(h,vineEye,ray,vec3f(0.453,-0.181,-5.822),vec3f(0.666,-0.437,-5.697),vec3f(0.911,-0.287,-5.762),0.065,0.30,1.0);
            for (var i: i32 = 0; i<8; i += 1) {
                var j: f32 = f32(i);
                h = fruit(h,vineEye,ray,vec3f(0.579+0.042*j,-0.102-0.001*j*j,-5.694),0.027,0.74,0.0);
            }
        }
        if (clusterVisible(h,vineEye,ray,vec3f(0.366,-0.753,-5.697),0.712)) {
            // A tiny climber on a curving shoot below the snapping flower.
            h = arc(h,vineEye,ray,vec3f(0.161,-1.327,-5.783),vec3f(0.084,-0.472,-5.643),vec3f(0.531,-0.538,-5.714),0.042,0.87,0.0);
            h = arc(h,vineEye,ray,vec3f(0.295,-1.248,-5.759),vec3f(0.223,-0.743,-5.619),vec3f(0.608,-0.604,-5.683),0.048,0.34,1.0);
            var hips: vec3f = vec3f(0.486,-0.427,-5.587);
            var neck: vec3f = hips+vec3f(-0.034,0.121,-0.015);
            h = tube(h,vineEye,ray,hips,neck,0.043,0.852,0.0,0.0);
            h = fruit(h,vineEye,ray,neck+vec3f(-0.018,0.059,0.018),0.049,0.683,0.0);
            for (var i: i32 = 0; i<2; i += 1) {
                var signSide: f32 = 2.0*f32(i)-1.0;
                var knee: vec3f = hips+vec3f(signSide*0.061,-0.049,0.012);
                h = tube(h,vineEye,ray,hips,knee,0.019,0.832,0.0,0.0);
                h = tube(h,vineEye,ray,knee,knee+vec3f(-0.012,-0.063,0.018),0.017,0.827,0.0,0.0);
                h = tube(h,vineEye,ray,neck,neck+vec3f(signSide*0.083,-0.079,0.021),0.017,0.829,0.0,0.0);
            }
        }
        if (clusterVisible(h,budEye,ray,vec3f(1.658,0.211,-6.361),0.608)) {
            // A smaller flower faces the opening between the two larger pods.
            h = fruit(h,budEye,ray,vec3f(1.66,0.14,-6.43),0.396,0.349,1.0);
            h = fruit(h,budEye,ray,vec3f(1.62,0.204,-6.16),0.277,0.853-0.243*drop,2.0);
            h = arc(h,budEye,ray,vec3f(1.284,0.188,-6.061),vec3f(1.498,0.679,-5.917),vec3f(1.989,0.226,-6.043),0.071,0.19,0.0);
            h = arc(h,budEye,ray,vec3f(1.293,0.146,-6.092),vec3f(1.712,-0.185,-5.959),vec3f(1.979,0.194,-6.056),0.058,0.812,1.0);
        }
    }
    // Each bank repeats in the same world frame. Choose only the columns
    // whose enclosing cylinders intersect the horizontal projection.
    var inv: f32 = 1.0/max(length(ray.xz),0.00001);
    if ((eye.y>1.68 || ray.y>0.0) && h.dist>abs(eye.z+9.22)-1.1) {
        var span: f32 = TRACK/7.0;
        var reach: f32 = 0.78;
        var rows: vec2f = sections(eye,ray,h.dist,vec3f(-reach,1.68,-10.30),vec3f(TRACK+reach,5.34,-8.14));
        for (var k: i32 = 0; k<12; k += 1) {
            var lane: f32 = rows.x+f32(k);
            if (lane>rows.y) { break; }
            for (var i: i32 = 0; i<7; i += 1) {
                var j: f32 = f32(i);
                var x: f32 = span*j+TRACK*lane;
                if (abs((x-eye.x)*ray.z+(9.36+eye.z)*ray.x)*inv>1.41) { continue; }
                var a: f32 = seed(vec2f(j,31.0));
                var b: f32 = seed(vec2f(j,14.0));
                var c: f32 = seed(vec2f(j,12.0));
                var y: f32 = 2.62-0.41*sin(TAU*j/7.0);
                var q: vec3f = vec3f(x,y,-8.62-1.47*b);
                var knob: vec3f = q+vec3f(0.73*(a-0.5),0.43+1.45*c,0.21);
                var r: f32 = 0.034+0.139*b;
                h = arc(h,eye,ray,q,q+vec3f(0.89*(c-0.5),1.73*a,0.31),knob,r,a,1.0);
                h = fruit(h,eye,ray,knob,r*1.19,a,0.0);
                var tip: vec3f = q+vec3f(0.169+0.161*b,0.22+1.26*a,0.142);
                h = tube(h,eye,ray,q,tip,r*0.37,b,1.0,0.0);
                h = fruit(h,eye,ray,tip,r*0.68,c,3.0);
            }
        }
    }
    var rows: vec2f = sections(eye,ray,h.dist,vec3f(-3.041,-3.15,-8.286),vec3f(3.29,4.35,-5.468));
    for (var k: i32 = 0; k<12; k += 1) {
        var lane: f32 = rows.x+f32(k);
        if (lane>rows.y) { break; }
        for (var i: i32 = 0; i<9; i += 1) {
            var j: f32 = f32(i)+6.0;
            var x: f32 = TRACK*(lane+(j-10.217)/9.0);
            if (abs((x+0.08-eye.x)*ray.z+(7.01+eye.z)*ray.x)*inv>1.412) { continue; }
            var a: f32 = seed(vec2f(j,43.0));
            var b: f32 = seed(vec2f(j,32.0));
            var lift: f32 = sin(1.97*(lane+t));
            b += 0.418*lift*b*(1.0-b)*cos(4.23*j);
            var c: f32 = seed(vec2f(j,29.0));
            var p: vec3f = vec3f(x,-2.41+2.36*b,-6.84-0.85*c);
            var side: f32 = 1.0;
            if (i%2==1) { side = -1.0; }
            var lengthUp: f32 = 1.16+2.32*b;
            var r: f32 = 0.094+0.186*a;
            var apex: vec3f = p+vec3f(side*(0.083+0.284*c),lengthUp,0.243);
            var crook: vec3f = apex+vec3f(side*(0.204+0.178*b),0.104-0.348*c,0.213);
            if (!clusterVisible(h,eye,ray,p+vec3f(side*0.212,lengthUp*0.5,0.179),lengthUp*0.5+0.611)) { continue; }
            // The stalk sways left first and then curls over like a fiddlehead.
            var knot: vec3f = p+vec3f(-0.639*side,0.67*lengthUp,0.371);
            var arch: vec3f = apex+vec3f(side*0.271,0.29+0.206*a,0.106);
            h = arc(h,eye,ray,p,knot,apex,r,c,1.0);
            h = arc(h,eye,ray,apex,arch,crook,0.967*r,c,1.0);
            h = fruit(h,eye,ray,crook,r*1.16,b+0.44,3.0);
            h = fruit(h,eye,ray,crook+vec3f(-r*0.393,-0.016,r*0.97),r*0.478,b+0.071,0.0);
            h = fruit(h,eye,ray,crook+vec3f(r*0.45,-0.471*r,r*0.874),r*0.329,b+0.392,0.0);
            var cord: vec3f = vec3f(-side*0.53*r,0.0,0.92*r);
            h = arc(h,eye,ray,p+cord,knot+cord,apex+cord,r*0.354,b,0.0);
            if (clusterVisible(h,eye,ray,apex,0.834)) {
                h = arc(h,eye,ray,apex+cord,arch+cord+vec3f(0.0,0.07,0.0),crook+cord,r*0.334,b,0.0);
                var sprig: vec3f = apex+vec3f(-0.093*side,0.312+0.211*b,0.142);
                h = tube(h,eye,ray,apex,sprig,r*0.224,a,0.0,0.0);
                h = fruit(h,eye,ray,sprig,r*0.412,a+0.186,0.0);
            }
        }
    }
    if (h.dist<7.36+eye.z && ray.z<0.0 && eye.z<2.58) { return h; }
    h = wall(h,eye,ray,0.48,7.87,2.31);
    h = wall(h,eye,ray,0.96,9.41,2.84);
    if (h.dist>abs(10.88+eye.z)-1.31) { h = wall(h,eye,ray,1.28,10.88,3.37); }
    h = wall(h,vec3f(-eye.x,eye.y,-eye.z-12.8),vec3f(-ray.x,ray.y,-ray.z),0.96,16.36,4.07);
    return h;
}

fn colorOrchard(h: Hit, eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var n: vec3f = normalize(h.normal);
    var p: vec3f = eye+h.dist*ray;
    var angle: f32 = atan2(n.x,n.z);
    var v: f32 = h.along+0.12*n.y;
    var base: vec3f = pigments(h.pigment);
    var gold: vec3f = vec3f(1.0,0.671,0.146);
    var trim: f32 = 0.0;
    var phaseAt: f32 = TAU*h.pigment;
    var fold: f32 = 1.92*sin(6.0*angle+4.6*n.y+phaseAt)+0.35*sin(17.0*angle-8.0*n.y);
    var filigree: f32 = sin(18.0*angle+fold+7.1*v);
    if (h.surface==1.0) {
        var bands: f32 = 0.5+0.5*sin(14.0*v-TAU*3.0*t+0.81*cos(3.0*angle));
        var threads: f32 = 12.0*angle+4.0*v-TAU*t+0.8*fold;
        var fibers: f32 = sin(threads);
        var edge: f32 = smoothstep(0.81,0.97,cos(threads*2.0));
        base = mix(base,pigments(h.pigment+0.214),0.79*bands*striping);
        base *= 0.772+0.108*fibers+0.024*edge;
        trim = smoothstep(0.88,1.0,bands)*edge*0.69;
        n = normalize(n+vec3f(n.z*fibers,0.55*filigree,-n.x*fibers)*0.178*striping);
    }
    if (h.surface==2.0) {
        base = iris(n,smoothstep(0.48,0.68,h.pigment),pupilSize);
        var radius: f32 = length((n.xy-vec2f(0.16,-0.09))/pupilSize);
        var irisBlue: vec3f = mix(vec3f(0.09,0.305,0.98),vec3f(1.0,0.27,0.033),smoothstep(0.48,0.68,h.pigment));
        base += irisBlue*smoothstep(0.27,0.42,radius)*(1.0-smoothstep(0.51,0.69,radius))*0.35;
        trim = 0.68*exp(-115.0*abs(radius-0.655));
    }
    if (h.surface==3.0) {
        var radial: f32 = length(n.xy);
        var thread: f32 = 37.0*radial-TAU*t+0.38*fold;
        var corrugation: f32 = 0.5+0.5*cos(thread);
        base = mix(base,pigments(h.pigment+0.26),0.49*corrugation);
        base *= 0.54+0.49*corrugation;
        trim = 0.69*smoothstep(0.86,1.0,cos(thread+1.9));
        n = normalize(n+vec3f(n.xy,0.0)*(sin(thread)*0.37));
    }
    if (h.surface==4.0 || h.surface==0.0) {
        // Embedded grains catch the same lights as the larger glass buds.
        var row: f32 = 9.0*n.y+0.43*fold;
        var bead: vec2f = fract(vec2f(20.0*angle/TAU+0.5*floor(row),row))-vec2f(0.5);
        var d: f32 = dot(bead,bead);
        var weight: f32 = smoothstep(0.17,0.89,0.57+0.46*filigree-0.43*n.y);
        if (h.surface==0.0) { weight *= 0.3; }
        var relief: f32 = weight*(1.0-smoothstep(0.057,0.184,d));
        trim = relief*0.24;
        base = mix(base,pigments(h.pigment+0.15),weight*0.30);
        base *= 1.0-0.20*weight*exp(-19.0*abs(d-0.132));
        n = normalize(n+relief*(vec3f(n.z,0.0,-n.x)*bead.x+vec3f(0.0,bead.y,0.0))*1.14);
    }
    base = mix(base,gold,trim);
    var r: vec3f = reflect(ray,n);
    var key: f32 = max(0.0,dot(n,normalize(vec3f(0.754,0.731,0.232))));
    var rim: f32 = pow(1.0-clamp(dot(n,-ray),0.0,1.0),2.0);
    var ambient: f32 = 0.283+0.717*smoothstep(-0.8,0.9,n.y);
    var blue: f32 = max(0.0,dot(r,normalize(vec3f(-0.72,0.84,-0.4))));
    var warm: f32 = max(0.0,dot(r,normalize(vec3f(0.88,0.68,0.3))));
    var col: vec3f = base*(ambient*vec3f(0.86,0.80,0.98)+key*vec3f(1.14,0.90,0.62));
    col += gloss*(vec3f(1.46,1.23,0.92)*pow(warm,32.0)+vec3f(0.77,0.95,1.32)*pow(blue,21.0));
    col += rim*vec3f(0.44,0.26,0.35)*(0.31+0.59*n.y);
    col += vec3f(0.21,0.15,0.27)*max(0.0,0.65*n.y-0.39*n.x);
    var cool: vec3f = vec3f(0.213,0.588,1.0);
    var sunrise: f32 = pow(max(0.0,dot(r,normalize(vec3f(0.72,0.49,-0.47)))),12.0);
    var sky: f32 = pow(max(0.0,dot(r,normalize(vec3f(-0.16,0.85,0.2)))),18.0);
    col += gloss*(vec3f(1.03,0.411,0.098)*sunrise+cool*0.91*sky);
    col += 0.21*gold*trim+0.27*cool*max(0.0,-0.49*n.x+0.89*n.y);
    col += 0.17*vec3f(0.976,0.23,0.39)*pow(max(0.0,dot(n,normalize(vec3f(-0.22,-0.58,0.69)))),5.0);
    if (h.surface==5.0) {
        col *= 0.57+0.274*smoothstep(0.44,0.93,n.y);
        col += gloss*vec3f(0.38,0.291,0.314)*pow(warm,42.0);
    }
    if (h.surface==2.0) {
        col += 0.21*base+0.23*cool*pow(max(0.0,r.y),3.0);
        col += gloss*vec3f(0.96,0.88,0.76)*pow(max(0.0,dot(r,normalize(vec3f(0.53,0.29,0.54)))),91.0);
    }
    var bankShadow: f32 = smoothstep(6.11,8.35,h.dist);
    var lamp: f32 = max(0.0,dot(r,normalize(vec3f(0.029,0.294,0.85))));
    col *= 1.0-0.211*bankShadow;
    col += gloss*vec3f(1.0,0.77,0.518)*pow(lamp,58.0)*0.47;
    col += vec3f(0.096,0.033,0.184)*rim*(1.0-key);
    col = max(vec3f(0.0),col*1.12-vec3f(0.048,0.041,0.045));
    var over: vec3f = max(vec3f(0.0),col-vec3f(0.742));
    col -= over*over/(over+vec3f(0.47));
    col *= mix(1.0,0.96,smoothstep(7.16,10.3,h.dist));
    return mix(col,vec3f(0.83,0.50,0.80),0.46*smoothstep(6.75,12.1,h.dist));
}

fn rigEye(eye: vec3f, distanceToSubject: f32) -> vec3f {
    var v: vec3f = -viewMatrix[3].xyz;
    var position: vec3f = vec3f(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v));
    return eye+(position-vec3f(0.0,0.0,5.0))*(distanceToSubject/5.0);
}

fn rigRay(coord: vec2f, lens: f32, pitch: f32) -> vec3f {
    var uv: vec2f = (coord-0.5*fullResolution)/(fullResolution.y*zoom);
    var d: vec3f = normalize(vec3f(uv*(viewTanHalfFov/0.57735026919),-lens));
    var v: vec3f = vec3f(dot(viewMatrix[0].xyz,d),dot(viewMatrix[1].xyz,d),dot(viewMatrix[2].xyz,d));
    var c: f32 = cos(pitch);
    var s: f32 = sin(pitch);
    return vec3f(v.x, c*v.y-s*v.z, s*v.y+c*v.z);
}

fn renderAt(coord: vec2f) -> vec3f {
    var t: f32 = fract(fract(time)+phase);
    var eye: vec3f = rigEye(vec3f(-TRACK*t,0.0,0.0),6.4);
    var ray: vec3f = rigRay(coord,1.0,0.0);
    var h: Hit = orchard(eye,ray,t);
    if (h.dist>37.0) {
        return mix(vec3f(1.0,0.70,0.62),vec3f(0.42,0.40,0.98),smoothstep(0.12,0.46,ray.y));
    }
    return colorOrchard(h,eye,ray,t);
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
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(vec4f(renderAt(pos.xy), 1.0), pos.xy);
}
