@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(4) var<uniform> irisSize: f32;
@group(0) @binding(5) var<uniform> foam: f32;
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

fn overlaps(limit: f32, eye: vec3f, ray: vec3f, lo: vec3f, hi: vec3f) -> bool {
    var invRay: vec3f = vec3f(1.0)/(max(abs(ray),vec3f(0.0000001))*(step(vec3f(0.0),ray)*2.0-vec3f(1.0)));
    var l: vec3f = (lo-eye)*invRay;
    var u: vec3f = (hi-eye)*invRay;
    var entry: vec3f = min(l,u);
    var exitAt: vec3f = max(l,u);
    return min(min(exitAt.x,exitAt.y),min(exitAt.z,limit)) >= max(0.0,max(entry.z,max(entry.x,entry.y)));
}

fn arc(h: Hit, eye: vec3f, ray: vec3f, a: vec3f, control: vec3f, b: vec3f, radius: f32, dye: f32, layer: f32) -> Hit {
    var ac: vec3f = 0.5*(a+control);
    var bc: vec3f = 0.5*(b+control);
    var lo: vec3f = min(min(a,b),min(ac,bc))-vec3f(radius);
    var hi: vec3f = max(max(a,b),max(ac,bc))+vec3f(radius);
    if (!overlaps(h.dist,eye,ray,lo,hi)) { return h; }
    var result: Hit = fruit(h,eye,ray,a,radius,dye,layer);
    var last: vec3f = a;
    var u: f32 = 0.0;
    var at: f32 = -1.0;
    for (var i: i32 = 1; i<=6; i += 1) {
        var f: f32 = f32(i)/6.0;
        var p: vec3f = mix(mix(a,control,f),mix(control,b,f),f);
        var size: f32 = length(p-last);
        // Most spans project outside the ray even inside the overall box.
        var v: vec3f = last-eye;
        var side: vec3f = v-dot(ray,v)*ray;
        var along: vec3f = p-last;
        var projected: vec3f = along-ray*dot(ray,along);
        var extent: f32 = max(0.0000001,dot(projected,projected));
        var nearest: vec3f = side-projected*clamp(dot(projected,side)/extent,-1.0,0.0);
        if (dot(nearest,nearest)>radius*radius) {
            u += size;
            last = p;
            continue;
        }
        var next: Hit = tube(result,eye,ray,last,p,radius,dye,layer,u);
        if (next.dist<result.dist) {
            at = f-(1.0/6.0)*(1.0-clamp((next.along-u)/size,0.0,1.0));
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
    if (f<0.62) { return vec3f(0.09,0.21,0.39); }
    if (f<0.72) { return vec3f(0.951,0.71,0.45); }
    if (f<0.79) { return vec3f(0.81,0.85,0.89); }
    if (f<0.91) { return vec3f(1.0,0.57,0.04); }
    return vec3f(0.13,0.51,0.04);
}

fn beak(h: Hit, eye: vec3f, ray: vec3f) -> Hit {
    if (!overlaps(h.dist,eye,ray,vec3f(-1.35,-1.15,-7.2),vec3f(0.54,0.84,-5.25))) { return h; }
    var best: Hit = fruit(h,eye,ray,vec3f(-0.52,-0.113,-6.47),0.71,0.82,1.0);
    best = fruit(best,eye,ray,vec3f(-0.521,-0.512,-6.289),0.53,0.852,1.0);
    // Gold mount around a pair of wet, protruding eyes.
    best = fruit(best,eye,ray,vec3f(0.006,0.068,-6.087),0.316,0.85,1.0);
    best = fruit(best,eye,ray,vec3f(0.021,0.068,-5.988),0.248,0.17,2.0);
    best = fruit(best,eye,ray,vec3f(0.311,-0.015,-6.12),0.213,0.88,1.0);
    best = fruit(best,eye,ray,vec3f(0.34,-0.003,-6.033),0.154,0.10,2.0);
    best = fruit(best,eye,ray,vec3f(-0.124,0.43,-6.08),0.166,0.67,2.0);
    best = fruit(best,eye,ray,vec3f(-0.305,0.368,-6.096),0.128,0.81,2.0);
    best = fruit(best,eye,ray,vec3f(-0.397,-0.492,-5.872),0.325,0.51,4.0);
    best = fruit(best,eye,ray,vec3f(-0.215,-0.489,-5.872),0.262,0.51,4.0);
    best = arc(best,eye,ray,vec3f(-0.573,-0.652,-5.714),vec3f(-0.130,-0.434,-5.598),vec3f(0.122,-0.862,-5.636),0.106,0.36,0.0);
    if (overlaps(best.dist,eye,ray,vec3f(-0.51,-0.87,-5.675),vec3f(0.36,-0.16,-5.33))) {
        for (var i: i32 = 0; i<12; i += 1) {
            var j: f32 = f32(i)/11.0;
            var r: f32 = 0.074-0.031*j;
            var tooth: vec3f = vec3f(-0.356+0.656*j,-0.312-0.091*j*j,-5.569+0.115*j);
            var lengthTooth: f32 = 0.028+0.064*abs(sin(13.0*j));
            best = tube(best,eye,ray,tooth+vec3f(0.0,r,0.0),tooth,r,0.73,3.0,0.0);
            if (i==2 || i==8) {
                best = tube(best,eye,ray,tooth,tooth+vec3f(0.016,-lengthTooth,0.006),0.68*r,0.75,3.0,0.0);
                best = fruit(best,eye,ray,tooth+vec3f(0.021,-1.24*lengthTooth,0.005),0.42*r,0.75,3.0);
            }
            best = fruit(best,eye,ray,vec3f(-0.428+0.586*j,-0.606-0.208*j,-5.566+0.143*j),r,0.72,3.0);
        }
    }
    best = arc(best,eye,ray,vec3f(-0.574,-0.422,-5.595),vec3f(-0.421,-0.088,-5.518),vec3f(0.339,-0.323,-5.474),0.079,0.81,0.0);
    best = arc(best,eye,ray,vec3f(-0.583,-0.402,-5.59),vec3f(-0.763,-0.624,-5.492),vec3f(-0.42,-0.72,-5.499),0.065,0.81,0.0);
    best = arc(best,eye,ray,vec3f(-0.47,-0.707,-5.565),vec3f(-0.239,-0.735,-5.537),vec3f(0.195,-0.928,-5.494),0.069,0.84,0.0);
    for (var i: i32 = 0; i<7; i += 1) {
        var a: f32 = f32(i);
        var d: f32 = 0.073*a;
        best = arc(best,eye,ray,vec3f(-0.724-d,-0.62,-5.86),vec3f(-0.767-d,0.468+0.51*d,-5.92),vec3f(-0.456,0.122+d,-5.87),0.063,0.213*a,1.0);
    }
    if (overlaps(best.dist,eye,ray,vec3f(-0.91,-0.11,-6.19),vec3f(0.43,0.62,-5.74))) {
        for (var i: i32 = 0; i<15; i += 1) {
            var j: f32 = f32(i)/14.0;
            var knot: vec3f = vec3f(-0.79+1.13*j,0.36-0.35*j*j+0.13*sin(3.14*j),-6.07+0.15*sin(3.14*j));
            best = fruit(best,eye,ray,knot,0.087,0.04+0.76*j,1.0);
            best = fruit(best,eye,ray,knot+vec3f(0.034,0.042,0.081),0.033,0.861,0.0);
        }
    }
    best = arc(best,eye,ray,vec3f(-0.72,-0.88,-5.63),vec3f(-0.78,0.28,-5.92),vec3f(-0.13,0.31,-5.998),0.049,0.842,1.0);
    best = arc(best,eye,ray,vec3f(-0.77,-0.75,-5.67),vec3f(-0.92,0.39,-5.88),vec3f(-0.11,0.37,-6.041),0.033,0.218,1.0);
    if (overlaps(best.dist,eye,ray,vec3f(-1.17,-0.566,-6.11),vec3f(-0.096,0.691,-5.26))) {
        // Nested loops and pearl berries along the brow.
        best = arc(best,eye,ray,vec3f(-1.014,-0.326,-5.626),vec3f(-0.901,0.257,-5.802),vec3f(-0.812,-0.127,-5.599),0.039,0.379,1.0);
        best = arc(best,eye,ray,vec3f(-0.792,-0.356,-5.57),vec3f(-0.722,0.386,-5.519),vec3f(-0.424,0.393,-5.727),0.042,0.177,1.0);
        best = arc(best,eye,ray,vec3f(-0.598,-0.131,-5.64),vec3f(-0.483,0.294,-5.522),vec3f(-0.241,0.202,-5.609),0.034,0.129,1.0);
        best = fruit(best,eye,ray,vec3f(-0.916,0.26,-5.578),0.154,0.511,6.0);
        best = fruit(best,eye,ray,vec3f(-0.724,0.397,-5.731),0.103,0.339,6.0);
        for (var i: i32 = 0; i<21; i += 1) {
            var j: f32 = f32(i);
            var a: f32 = seed(vec2f(49.0,j));
            var b: f32 = seed(vec2f(j,17.0));
            var f: f32 = j/20.0;
            var center: vec3f = vec3f(-0.978+0.645*f,0.083-0.32*f+0.42*a,-5.662+0.113*b);
            var r: f32 = 0.029+0.073*b;
            best = fruit(best,eye,ray,center,r,0.164+0.69*a,6.0);
            best = fruit(best,eye,ray,center+vec3f(0.036,0.054,r*0.73),r*0.43,0.168+b,0.0);
        }
    }
    best = arc(best,eye,ray,vec3f(-0.221,0.204,-5.839),vec3f(0.042,0.571,-5.844),vec3f(0.331,0.04,-5.931),0.035,0.815,0.0);
    best = arc(best,eye,ray,vec3f(-0.312,0.122,-5.923),vec3f(-0.179,0.681,-5.914),vec3f(0.207,0.315,-5.898),0.026,0.17,0.0);
    best = arc(best,eye,ray,vec3f(-0.601,-0.361,-5.612),vec3f(-0.466,-0.041,-5.529),vec3f(0.321,-0.245,-5.489),0.026,0.871,0.0);
    best = arc(best,eye,ray,vec3f(-0.568,-0.343,-5.629),vec3f(-0.413,-0.026,-5.536),vec3f(-0.127,-0.126,-5.489),0.018,0.147,0.0);
    return best;
}

// Porcelain river seahorse with an ivory crest and overlapping scales.
fn silverCrest(h: Hit, eye: vec3f, ray: vec3f) -> Hit {
    if (!overlaps(h.dist,eye,ray,vec3f(-0.621,-0.44,-10.59),vec3f(1.751,2.22,-9.167))) { return h; }
    var best: Hit = arc(h,eye,ray,vec3f(-0.21,-0.21,-10.19),vec3f(0.973,0.357,-10.11),vec3f(1.021,1.371,-10.09),0.257,0.746,1.0);
    best = fruit(best,eye,ray,vec3f(1.058,1.445,-10.014),0.337,0.71,1.0);
    best = fruit(best,eye,ray,vec3f(1.264,1.338,-9.922),0.199,0.612,1.0);
    best = fruit(best,eye,ray,vec3f(0.948,1.477,-9.763),0.195,0.649,6.0);
    best = fruit(best,eye,ray,vec3f(1.151,1.503,-9.713),0.128,0.804,1.0);
    best = fruit(best,eye,ray,vec3f(1.176,1.484,-9.671),0.103,0.169,2.0);
    best = fruit(best,eye,ray,vec3f(1.355,1.318,-9.781),0.087,0.834,6.0);
    best = arc(best,eye,ray,vec3f(1.021,1.613,-10.057),vec3f(1.329,1.784,-9.997),vec3f(1.372,1.994,-10.041),0.024,0.84,0.0);
    best = fruit(best,eye,ray,vec3f(1.375,1.991,-10.041),0.069,0.82,1.0);
    best = arc(best,eye,ray,vec3f(1.33,1.203,-9.93),vec3f(1.49,1.02,-10.03),vec3f(1.261,0.972,-10.094),0.029,0.177,1.0);
    for (var i: i32 = 0; i<16; i += 1) {
        var f: f32 = f32(i)/15.0;
        var origin: vec3f = vec3f(0.22+1.67*f-0.67*f*f,-0.03+1.203*f,-9.94+0.07*f);
        var r: f32 = 0.041+0.034*seed(vec2f(f32(i),47.0));
        best = fruit(best,eye,ray,origin,r,0.868-0.39*f,1.0);
        best = fruit(best,eye,ray,origin+vec3f(-0.197,0.068,0.034),0.79*r,0.572+f,6.0);
    }
    return best;
}

fn canopy(h: Hit, eye: vec3f, ray: vec3f) -> Hit {
    if (!overlaps(h.dist,eye,ray,vec3f(-2.30,0.44,-10.1),vec3f(1.23,4.18,-8.32))) { return h; }
    // Sweeping necks bend in front of the distant canopy.
    var best: Hit = arc(h,eye,ray,vec3f(-1.853,1.528,-8.641),vec3f(-1.65,4.43,-8.681),vec3f(0.12,3.19,-8.612),0.151,0.846,0.0);
    best = fruit(best,eye,ray,vec3f(0.124,3.173,-8.568),0.178,0.84,0.0);
    best = fruit(best,eye,ray,vec3f(0.167,3.151,-8.432),0.081,0.25,4.0);
    best = fruit(best,eye,ray,vec3f(0.196,3.197,-8.366),0.021,0.72,3.0);
    best = arc(best,eye,ray,vec3f(0.212,3.221,-8.47),vec3f(0.341,3.236,-8.456),vec3f(0.344,3.104,-8.448),0.035,0.849,0.0);
    best = arc(best,eye,ray,vec3f(-1.62,2.41,-8.555),vec3f(-1.408,3.397,-8.449),vec3f(-1.817,3.547,-8.446),0.042,0.38,1.0);
    best = arc(best,eye,ray,vec3f(-1.271,0.651,-9.627),vec3f(-0.024,0.738,-9.54),vec3f(0.348,2.063,-9.627),0.195,0.58,1.0);
    best = arc(best,eye,ray,vec3f(0.206,1.833,-9.61),vec3f(0.498,2.808,-9.68),vec3f(0.947,2.207,-9.61),0.234,0.71,1.0);
    best = fruit(best,eye,ray,vec3f(0.767,2.326,-9.308),0.126,0.64,2.0);
    best = arc(best,eye,ray,vec3f(0.408,2.455,-9.7),vec3f(0.222,2.976,-9.84),vec3f(0.543,2.971,-9.741),0.078,0.312,0.0);
    best = arc(best,eye,ray,vec3f(0.541,2.968,-9.741),vec3f(0.883,3.011,-9.68),vec3f(0.611,3.257,-9.824),0.076,0.311,0.0);
    if (overlaps(best.dist,eye,ray,vec3f(-0.61,1.46,-9.65),vec3f(0.31,2.55,-9.46))) {
        for (var i: i32 = 0; i<16; i += 1) {
            var a: f32 = f32(i)/15.0;
            var q: vec3f = vec3f(0.32*a-0.077+0.081*a*a,1.49+a*0.81,-9.611);
            var fringe: f32 = 0.057*sin(7.7*a);
            var tip: vec3f = q + vec3f(-0.292-fringe,0.041+0.143*a-fringe,0.114);
            best = tube(best,eye,ray,q,tip,0.016,0.779,0.0,0.0);
            best = fruit(best,eye,ray,tip,0.036,0.295,0.0);
        }
    }
    best = arc(best,eye,ray,vec3f(-1.81,1.59,-8.50),vec3f(-1.55,4.45,-8.49),vec3f(0.12,3.27,-8.47),0.073,0.831,0.0);
    best = arc(best,eye,ray,vec3f(-1.58,1.56,-8.54),vec3f(-1.55,4.18,-8.49),vec3f(0.12,3.11,-8.47),0.053,0.84,0.0);
    best = arc(best,eye,ray,vec3f(0.23,2.22,-9.44),vec3f(0.19,2.67,-9.29),vec3f(-0.014,2.754,-9.44),0.023,0.313,0.0);
    best = arc(best,eye,ray,vec3f(0.63,2.381,-9.55),vec3f(0.771,2.71,-9.41),vec3f(0.995,2.879,-9.45),0.014,0.83,0.0);
    best = fruit(best,eye,ray,vec3f(0.995,2.879,-9.45),0.051,0.84,0.0);
    if (overlaps(best.dist,eye,ray,vec3f(-0.291,1.127,-9.82),vec3f(1.315,2.916,-9.021))) {
        best = fruit(best,eye,ray,vec3f(0.632,2.381,-9.279),0.136,0.36,6.0);
        best = arc(best,eye,ray,vec3f(0.982,2.174,-9.466),vec3f(1.108,2.239,-9.471),vec3f(1.085,2.171,-9.461),0.042,0.708,0.0);
        best = arc(best,eye,ray,vec3f(0.211,1.681,-9.446),vec3f(0.197,2.42,-9.369),vec3f(0.705,2.564,-9.334),0.032,0.313,1.0);
        for (var i: i32 = 0; i<18; i += 1) {
            var f: f32 = f32(i)/17.0;
            var spine: vec3f = vec3f(0.064+0.4*f*f,1.321+1.003*f,-9.43+0.054*f);
            best = fruit(best,eye,ray,spine,0.045+0.034*f,f,6.0);
            best = fruit(best,eye,ray,spine+vec3f(0.074,0.03,-0.042),0.03,0.869,0.0);
        }
    }
    return best;
}

fn ropeBridge(h: Hit, eye: vec3f, ray: vec3f) -> Hit {
    if (!overlaps(h.dist,eye,ray,vec3f(-0.10,-1.55,-7.8),vec3f(2.18,-0.53,-6.25))) { return h; }
    var best: Hit = h;
    for (var i: i32 = 0; i<22; i += 1) {
        var f: f32 = f32(i)/21.0;
        var height: f32 = -1.041-0.242*sin(f*3.14159265);
        var q: vec3f = vec3f(0.028+1.92*f,height,-7.45+1.07*f);
        best = tube(best,eye,ray,q, q+vec3f(0.11,0.0,-0.27),0.033,0.68+0.016*sin(f*21.0),0.0,0.0);
        if (i%3==0) {
            best = tube(best,eye,ray,q,q+vec3f(0.0,0.34,0.0),0.017,0.625,0.0,0.0);
            best = fruit(best,eye,ray,q+vec3f(0.0,0.34,0.0),0.028,0.84,0.0);
        }
    }
    for (var j: i32 = 0; j<3; j += 1) {
        var y: f32 = -0.945+0.097*f32(j);
        best = arc(best,eye,ray,vec3f(0.028,y,-7.45),vec3f(0.99,y-0.457,-6.915),vec3f(1.948,y,-6.38),0.012,0.84,0.0);
    }
    return best;
}

// Tiny birds have a copper breast, a fan of long primaries and
// a second row of golden feathers catching the sunlight.
fn firetail(h: Hit, eye: vec3f, ray: vec3f, center: vec3f, scale: f32, tilt: f32) -> Hit {
    var delta: vec3f = center-eye;
    var contact: vec3f = delta-ray*clamp(dot(ray,delta),0.0,h.dist);
    if (dot(contact,contact)>scale*scale*0.249) { return h; }
    var head: vec3f = center+scale*vec3f(0.079,0.062,0.032);
    var best: Hit = fruit(h,eye,ray,center,scale*0.084,0.291,0.0);
    best = fruit(best,eye,ray,head,scale*0.047,0.85,0.0);
    best = fruit(best,eye,ray,head+scale*vec3f(0.012,0.013,0.041),scale*0.016,0.38,4.0);
    best = tube(best,eye,ray,head,head+scale*vec3f(0.118,0.05,0.006),scale*0.009,0.86,0.0,0.0);
    for (var i: i32 = 0; i<8; i += 1) {
        var f: f32 = f32(i)/7.0;
        var feather: f32 = 0.267+0.146*f;
        var wing: vec3f = vec3f(-0.274+0.091*f,0.041+0.266*f+tilt,0.114*f);
        var fork: vec3f = center+scale*vec3f(-0.077,0.081*f,0.08);
        best = tube(best,eye,ray,fork,center+scale*wing,scale*0.021,0.251+0.4*f,7.0,0.0);
        best = tube(best,eye,ray,center,center+scale*vec3f(0.11*f,feather*0.66-tilt,-0.193*f),scale*0.022,0.812,7.0,0.0);
        best = tube(best,eye,ray,center,center+scale*vec3f(-0.217+0.143*f,-0.111-0.143*f,0.02*f),scale*0.019,0.29+0.19*f,7.0,0.0);
    }
    best = tube(best,eye,ray,center,center+scale*vec3f(-0.156,-0.126,0.041),scale*0.03,0.82,0.0,0.0);
    return best;
}

fn roost(h: Hit, eye: vec3f, ray: vec3f, t: f32) -> Hit {
    var best: Hit = firetail(h,eye,ray,vec3f(1.732,1.952,-8.485),1.12,0.028*sin(4.0*t));
    best = firetail(best,eye,ray,vec3f(1.188,3.32,-10.01),0.522,0.082*sin(8.0*t));
    best = firetail(best,eye,ray,vec3f(2.397,2.765,-9.43),0.62,0.062*sin(7.0*t));
    if (!overlaps(best.dist,eye,ray,vec3f(0.733,-1.47,-9.102),vec3f(2.59,2.07,-8.03))) { return best; }
    var root: vec3f = vec3f(1.406,-1.334,-8.613);
    var branch: vec3f = vec3f(1.583,0.544,-8.517);
    var tip: vec3f = vec3f(1.754,1.768,-8.414);
    best = arc(best,eye,ray,root,vec3f(0.927,0.121,-8.581),branch,0.098,0.191,1.0);
    best = arc(best,eye,ray,branch,vec3f(2.389,1.192,-8.568),tip,0.071,0.363,1.0);
    best = arc(best,eye,ray,tip,vec3f(2.012,1.63,-8.224),vec3f(2.07,1.87,-8.226),0.052,0.862,1.0);
    best = arc(best,eye,ray,branch,vec3f(2.001,0.37,-8.412),vec3f(1.906,-0.243,-8.263),0.023,0.532,1.0);
    best = arc(best,eye,ray,tip,vec3f(1.998,0.89,-8.413),vec3f(1.182,0.811,-8.217),0.014,0.58,0.0);
    best = fruit(best,eye,ray,tip,0.167,0.192,6.0);
    for (var i: i32 = 0; i<19; i += 1) {
        var f: f32 = f32(i)/18.0;
        var angle: f32 = 19.0*f;
        var curlicue: vec3f = mix(mix(branch,vec3f(2.389,1.192,-8.568),f),mix(vec3f(2.389,1.192,-8.568),tip,f),f);
        var spiral: vec3f = curlicue+vec3f(0.087*cos(angle),0.0,0.094*sin(angle));
        best = fruit(best,eye,ray,spiral,0.062,0.16+0.81*f,1.0);
        best = fruit(best,eye,ray,spiral+vec3f(0.044,0.031,0.023),0.038,0.891,0.0);
    }
    return best;
}

fn riverBank(h: Hit, eye: vec3f, ray: vec3f) -> Hit {
    var best: Hit = h;
    // A pair of low lacquered roots frames the mouth of the rapids.
    if (overlaps(best.dist,eye,ray,vec3f(-1.85,-2.54,-4.75),vec3f(2.19,-1.14,-3.41))) {
        for (var i: i32 = 0; i<5; i += 1) {
            var f: f32 = f32(i)/4.0;
            best = arc(best,eye,ray,vec3f(-1.634,-1.37-f*0.46,-4.5),vec3f(-0.044,-1.44-0.7*f,-4.39),vec3f(-0.106,-2.4,-3.64),0.094,0.098+f*0.62,1.0);
            best = arc(best,eye,ray,vec3f(1.78,-1.29-f*0.56,-4.16),vec3f(0.47,-1.49-f*0.65,-4.13),vec3f(0.34,-2.38,-3.61),0.097,0.91-0.12*f,0.0);
        }
    }
    // Restrict bank work to the depth reached before the first hit.
    var reach: f32 = -eye.z-min(0.0,best.dist*ray.z)+0.842;
    var lateral: f32 = length(ray.xz);
    for (var i: i32 = 0; i<23; i += 1) {
        var j: f32 = f32(i);
        var d: f32 = 2.94+0.568*j;
        if (d>reach || -d+0.84<eye.z+min(0.0,best.dist*ray.z)) { break; }
        if (abs(eye.z+d)>0.84+max(0.0,-sign(eye.z+d)*ray.z*best.dist)) { continue; }
        var s: f32 = 1.0;
        if (i%2==0) { s=-1.0; }
        var a: f32 = seed(vec2f(j,32.0));
        var b: f32 = seed(vec2f(j,11.0));
        var x: f32 = (1.36+0.19*sin(1.73*j)+b*0.53)*s;
        if (s>0.0) { x += 0.194*smoothstep(3.0,5.0,d)*(1.0-smoothstep(7.0,9.0,d)); }
        var horizontal: f32 = abs((x-eye.x)*ray.z+(d+eye.z)*ray.x);
        if (horizontal>1.271*abs(ray.z)+0.819*abs(ray.x)) { continue; }
        var height: f32 = -1.86+0.098*d+0.42*a;
        if (s>0.0) { height -= 0.39+0.19*sin(7.0*j)+0.321*smoothstep(3.8,5.82,d)*(1.0-smoothstep(7.13,8.75,d)); }
        if (s<0.0) { height += 0.46*d-1.55; }
        var root: vec3f = vec3f(x,-2.62,-d);
        var top: vec3f = vec3f(x+0.53*(b-0.5),height,-d);
        if (!overlaps(best.dist,eye,ray,vec3f(x-1.53,-3.39,-d-0.81),vec3f(x+1.53,height+2.41,-d+0.83))) { continue; }
        if (horizontal<0.861*lateral) {
            best = tube(best,eye,ray,root,top,0.58,0.93,5.0,0.0);
            best = fruit(best,eye,ray,top,0.594,0.97,5.0);
        }
        // Painted shells and balled roots break through the moss.
        if (overlaps(best.dist,eye,ray,top-vec3f(0.833,0.619,0.351),top+vec3f(0.833,0.884,0.815))) {
            for (var k: i32 = 0; k<14; k += 1) {
                var q: f32 = f32(k);
                var yaw: f32 = q*2.39;

                var u: f32 = 0.42-0.061*q;
                var node: vec3f = top+vec3f(-s*(0.31+0.21*sin(yaw)),u,0.414+0.124*cos(yaw));
                var off: vec3f = node-eye;
                var nearLine: vec3f = off-ray*clamp(dot(off,ray),0.0,best.dist);
                if (dot(nearLine,nearLine)>0.156) { continue; }
                var radius: f32 = 0.09+0.135*seed(vec2f(j+4.0,q));
                best = fruit(best,eye,ray,node,radius,b+q*0.179,6.0);
                best = fruit(best,eye,ray,node+radius*vec3f(-0.5*s,0.49,0.683),radius*0.42,a+q*0.291,0.0);
                if (k%3==0) {
                    best = tube(best,eye,ray,node,node+vec3f(-0.108*s,0.282,0.081),0.023,0.859,0.0,0.0);
                    best = fruit(best,eye,ray,node+vec3f(-0.108*s,0.282,0.081),0.069,a+q*0.132,1.0);
                }
            }
        }
        if (overlaps(best.dist,eye,ray,top-vec3f(0.89,0.51,0.39),top+vec3f(0.899,2.32,0.69))) {
            var vine: vec3f = top+vec3f(0.27*s,0.53+1.56*b,0.16);
            best = arc(best,eye,ray,top,vine+vec3f(-0.712*s,0.22,0.36),vine,0.065,a,1.0);
            best = fruit(best,eye,ray,vine,0.128,a+0.12,1.0);
            best = fruit(best,eye,ray,vine+vec3f(0.011,0.01,0.104),0.077,a,2.0);
            var crooked: vec3f = vine+vec3f(-0.831*s,-0.36,0.143);
            best = arc(best,eye,ray,vine,vine+vec3f(-0.62*s,0.24,0.11),crooked,0.018,0.85,0.0);
            best = tube(best,eye,ray,crooked,crooked-vec3f(0.045,0.55,0.025),0.011,0.644,0.0,0.0);
            if (overlaps(best.dist,eye,ray,crooked-vec3f(0.27,0.61,0.067),crooked+vec3f(0.236,0.19,0.134))) {
                for (var k: i32 = 0; k<11; k += 1) {
                    var f: f32 = f32(k)/10.0;
                    var u: f32 = seed(vec2f(j,f32(k)));
                    var v: f32 = seed(vec2f(f32(k),j));
                    var leaf: vec3f = crooked-vec3f(0.045,0.55,0.025)*f;
                    var side: f32 = 1.0;
                    if (k%2==1) { side = -1.0; }
                    best = tube(best,eye,ray,leaf,leaf+vec3f(side*(0.049+0.127*v),0.035+0.102*u,0.069),0.025,0.965,5.0,0.0);
                    if (v>0.77) {
                        best = fruit(best,eye,ray,leaf+vec3f(0.012,0.033,0.049),0.054,0.82+0.16*u,0.0);
                    }
                }
            }
        }
        var axis: f32 = x-0.55*s;
        if (!overlaps(best.dist,eye,ray,vec3f(axis-0.755,-2.93,-d-0.67),vec3f(axis+0.755,height+0.51,-d+0.66))) { continue; }
        for (var k: i32 = 0; k<11; k += 1) {
            var f: f32 = f32(k)/10.0;
            var branch: vec3f = mix(root,top,f);
            var shift: vec3f = branch-eye;
            var slope: f32 = shift.y*ray.z-shift.z*ray.y;
            if (abs(slope)>0.5*abs(ray.z)+0.67*abs(ray.y)) { continue; }
            var u: f32 = seed(vec2f(j,f32(k)));
            var v: f32 = seed(vec2f(f32(k),j));
            var head: vec3f = branch+vec3f(-s*(0.37+0.294*u),0.17*v,0.47-0.84*v);
            var radius: f32 = 0.097+0.182*v;
            best = fruit(best,eye,ray,head,radius,u,1.0);
            best = fruit(best,eye,ray,head+radius*vec3f(-s*0.72,0.39,0.52),0.456*radius,v,0.0);
            if (u>0.87) {
                best = fruit(best,eye,ray,head+vec3f(-s*0.069,0.0,0.79*radius),0.624*radius,v,2.0);
            }
            var bloom: vec3f = head+vec3f(-0.081*s,0.24,0.022);
            best = tube(best,eye,ray,head,bloom,0.013,0.97,0.0,0.0);
            best = fruit(best,eye,ray,bloom,0.079,0.826+v*0.094,1.0);
        }
    }
    return best;
}

fn varnish(h: Hit, eye: vec3f, ray: vec3f) -> vec3f {
    var n: vec3f = normalize(h.normal);
    var p: vec3f = eye+ray*h.dist;
    var az: f32 = atan2(n.x,n.z);
    var base: vec3f = pigments(h.pigment);
    var curls: f32 = sin(9.0*az+4.0*sin(3.0*az+7.0*n.y)+29.0*n.y);
    var plate: f32 = smoothstep(0.78,0.97,curls);
    var spots: f32 = smoothstep(0.89,0.99,sin(26.0*az+5.0*n.y)*cos(38.0*n.y+sin(11.0*az)));
    if (h.surface==1.0) {
        var a: f32 = 18.0*az+7.0*n.y+10.0*h.along;
        var vein: f32 = sin(a+2.0*sin(4.0*az));
        base = mix(base,pigments(h.pigment+0.187),0.33+0.26*vein);
        base = mix(base,vec3f(0.99,0.64,0.12),0.33*plate+0.64*spots);
        n = normalize(n+0.184*vein*vec3f(n.z,0.66,-n.x)+0.163*curls*vec3f(n.y,-n.x,n.z));
    }
    if (h.surface==2.0) {
        base=iris(n,0.072,irisSize);
        var rho: f32 = length((n.xy-vec2f(0.16,-0.09))/irisSize);
        base += vec3f(0.05,0.29,0.31)*smoothstep(0.31,0.573,rho)*(1.0-smoothstep(0.57,0.692,rho));
        base += vec3f(1.0,0.67,0.16)*exp(-63.0*abs(rho-0.68));
    }
    if (h.surface==6.0) {
        var rho: f32 = length(n.xy);
        var angle: f32 = atan2(n.y,n.x);
        var line: f32 = 30.0*rho-angle*2.0;
        var groove: f32 = cos(line);
        base = mix(base,pigments(h.pigment+0.27),0.38+0.21*groove);
        base *= 0.73+0.25*groove;
        base = mix(base,vec3f(1.0,0.589,0.118),0.63*smoothstep(0.84,1.0,sin(line)));
        n = normalize(n+vec3f(n.xy,0.0)*sin(line)*0.49);
    }
    if (h.surface==7.0) {
        var quill: f32 = sin(89.0*h.along+1.57*az);
        base = mix(vec3f(0.969,0.08,0.016),vec3f(1.0,0.891,0.119),smoothstep(0.049,0.268,h.along));
        base *= 0.93+0.069*quill;
    }
    if (h.surface==3.0) { base=vec3f(1.0,0.897,0.736)*(0.738+0.262*n.z); }
    if (h.surface==4.0) { return vec3f(0.11,0.021,0.057); }
    if (h.surface==5.0) {
        var big: f32 = sin(11.64*p.y+12.8*p.x+2.3*sin(6.1*p.z))*sin(19.35*p.x+1.47*cos(12.9*p.y));
        var relief: f32 = sin(28.0*p.x+6.0*sin(11.0*p.z)+3.4*big)*sin(39.0*p.y+2.5*cos(13.0*p.x));
        var pores: f32 = sin(41.0*p.x+1.78*sin(31.0*p.y))*sin(54.0*p.z+1.7*big);
        var spores: f32 = 0.73*sin(81.0*p.z+1.83*relief)*sin(116.0*p.y+1.84*cos(77.0*p.x))+0.42*pores;
        base = mix(vec3f(0.018,0.127,0.077),vec3f(0.41,0.71,0.095),0.53+0.29*relief+0.27*spores+0.23*big);
        base = mix(base,vec3f(0.982,0.722,0.091),smoothstep(0.76,1.1,spores+0.42*big));
        n = normalize(n+vec3f(0.32*spores,0.49*relief,0.38*big));
    }
    var r: vec3f = reflect(ray,n);
    var rim: f32 = 1.0-clamp(dot(-ray,n),0.0,1.0);
    var lit: f32 = max(0.0,dot(n,normalize(vec3f(0.811,0.722,0.257))));
    var sun: f32 = max(0.0,dot(r,normalize(vec3f(0.67,0.75,-0.18))));
    var blue: f32 = max(0.0,dot(r,normalize(vec3f(-0.64,0.7,-0.31))));
    var color: vec3f = base*(vec3f(0.289,0.328,0.362)+vec3f(1.275,1.13,0.791)*lit);
    color += vec3f(0.053,0.112,0.166)*max(n.y,0.0);
    color += vec3f(0.87,0.571,0.162)*pow(rim,2.6)*smoothstep(0.0,0.65,n.x+n.y);
    color += gloss*(vec3f(1.5,1.36,1.11)*pow(sun,31.0)+vec3f(0.52,0.76,0.88)*pow(blue,57.0));
    if (h.surface==7.0) { color += base*0.42; }
    if (h.surface==2.0) {
        color += base*0.29+vec3f(0.081,0.118,0.17)*max(0.0,n.y);
        color += gloss*vec3f(0.79,0.83,0.91)*pow(max(0.0,dot(r,normalize(vec3f(0.19,0.56,0.84)))),32.0);
    }
    color += vec3f(0.32,0.17,0.042)*pow(max(0.0,dot(r,normalize(vec3f(0.54,-0.51,0.81)))),9.0);
    color += vec3f(0.09,0.34,0.56)*gloss*pow(max(0.0,dot(r,normalize(vec3f(-0.373,-0.631,0.462)))),11.0);
    color += vec3f(0.83,0.421,0.071)*pow(max(0.0,dot(n,normalize(vec3f(0.69,0.48,-0.561)))),7.0);
    color += vec3f(0.061,0.09,0.14)*max(0.0,-n.x-0.26*n.y);
    color *= 0.81+0.19*smoothstep(-2.1,-1.38,p.y);
    var bloom: vec3f = max(vec3f(0.0),color-vec3f(0.759));
    color -= bloom*bloom/(bloom+vec3f(0.48));
    return mix(color,vec3f(0.26,0.57,0.64),0.75*smoothstep(7.7,16.0,h.dist));
}

fn crest(p: vec2f, t: f32) -> f32 {
    var f: f32 = 4.34*p.y-3.0*t;
    var tilt: f32 = 1.61*sin(3.37*p.x+1.9*p.y-t)+0.31*cos(5.9*p.x+7.3*p.y-4.0*t);
    return 0.081*sin(f+tilt)+0.012*sin(10.71*p.y+3.0*p.x-8.0*t)
        +0.005*sin(21.6*p.y+tilt-13.0*t);
}

fn river(eye: vec3f, ray: vec3f, t: f32, d: f32) -> vec3f {
    var p: vec2f = eye.xz+ray.xz*d;
    var h: f32 = crest(p,t);
    var x: f32 = crest(p+vec2f(0.008,0.0),t)-h;
    var z: f32 = crest(p+vec2f(0.0,0.008),t)-h;
    var n: vec3f = normalize(vec3f(-x,0.008,-z));
    var r: vec3f = reflect(ray,n);
    var shine: f32 = max(0.0,dot(r,normalize(vec3f(0.25,0.44,-0.73))));
    var sweep: f32 = 0.31*sin(7.12*p.x+3.16*p.y-2.0*t);
    var comb: vec2f = vec2f(16.3*p.x+1.42*sin(8.4*p.y-5.0*t),28.6*p.y-16.0*t);
    var ribbon: f32 = sin(comb.y+sin(1.82*comb.x+sweep)+1.11*sin(1.92*28.6*p.y-31.0*t+sin(comb.x)));
    var mist: f32 = smoothstep(0.7,0.96,sin(2.34*28.6*p.y-37.0*t+sin(2.91*comb.x)+1.62*ribbon));
    var turbulence: f32 = sin(14.2*p.x+t+sin(32.0*p.y-TAU*3.0*h))*sin(19.0*p.y-10.0*t);
    var speckle: f32 = sin(93.0*p.y-51.0*t+3.45*sin(31.0*p.x-2.0*t))*sin(58.0*p.x+1.25*sin(44.0*p.y-22.0*t));
    var froth: f32 = smoothstep(0.043,0.117,h+0.047*turbulence+0.027*speckle);
    // Flowing white water curls around the feet of each bank.
    var bank: f32 = abs(p.x+0.117*sin(3.16*p.y))+0.051*speckle+0.127*turbulence;
    var shore: f32 = smoothstep(0.28,0.89,bank)*(1.0-smoothstep(1.68,3.11,bank));
    var wash: f32 = smoothstep(6.73,8.26,-p.y)*(1.0-smoothstep(1.27,3.18,bank))+shore;
    var water: vec3f = mix(vec3f(0.007,0.126,0.206),vec3f(0.012,0.556,0.574),0.54+3.92*h-0.194*n.z);
    water += vec3f(0.051,0.122,0.109)*(turbulence+0.54*speckle);
    water += vec3f(0.79,0.81,0.59)*pow(shine,26.0)*(0.47+0.27*speckle);
    water += vec3f(0.37,0.49,0.38)*(0.11*ribbon+0.23*mist*(0.49+froth));
    water += vec3f(0.66,0.51,0.24)*pow(max(0.0,dot(r,normalize(vec3f(0.31,0.14,-0.61)))),58.0)*(0.57+0.37*ribbon);
    water += vec3f(0.79,0.71,0.51)*foam*smoothstep(0.081,0.112,h+0.027*turbulence+0.014*speckle);
    var foamLine: f32 = smoothstep(0.44,0.91,bank+0.174*speckle+0.089*ribbon);
    var surge: f32 = 0.91*exp(-1.97*abs(7.71+p.y+0.23*turbulence+0.31*speckle));
    var lace: f32 = 0.64+0.21*speckle+0.14*ribbon;
    water = mix(water,vec3f(1.0,0.967,0.843),foam*clamp(0.97*foamLine*lace+surge,0.0,1.0)*(1.0-smoothstep(1.63,3.21,bank)));
    return mix(water,vec3f(1.0,0.95,0.78),clamp(foam*(0.18+wash)*froth,0.0,1.0));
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
    var phi: f32 = t*TAU;
    var eye: vec3f = rigEye(vec3f(0.0),6.35);
    var ray: vec3f = rigRay(coord,1.13,0.0);
    var h: Hit = Hit(35.0,vec3f(0.0,1.0,0.0),0.0,0.0,0.0);
    // The surface hides all submerged roots before the banks are traced.
    var surfaceDist: f32 = 50.0;
    if (ray.y< -0.01 && eye.y> -2.1) {
        surfaceDist = (-2.1-eye.y)/ray.y;
        surfaceDist += crest(eye.xz+ray.xz*surfaceDist,phi)/ray.y;
        if (surfaceDist>0.01 && surfaceDist<h.dist) {
            h.dist = surfaceDist;
            h.surface = -1.0;
        }
    }
    h = beak(h,eye,ray);
    h = ropeBridge(h,eye-vec3f(0.0,-0.084,0.693),ray);
    h = riverBank(h,eye,ray);
    h = canopy(h,eye,ray);
    h = silverCrest(h,eye,ray);
    h = roost(h,eye,ray,phi);
    // A stream of jewel-like pollen rises past the high branches.
    if (overlaps(h.dist,eye,ray,vec3f(-1.75,-0.91,-9.5),vec3f(1.87,4.43,-6.76))) {
        for (var i: i32 = 0; i<30; i += 1) {
            var j: f32 = f32(i);
            var a: f32 = seed(vec2f(18.0,j));
            var horizontal: f32 = -1.25+2.92*seed(vec2f(j,86.0));
            if (abs((horizontal-eye.x)*ray.z+(8.14+eye.z)*ray.x)>0.095+1.181*abs(ray.x)) { continue; }
            var b: f32 = seed(vec2f(j,93.0));
            var u: f32 = fract(t+b);
            var r: f32 = (0.022+0.071*a)*smoothstep(0.0,0.16,u)*(1.0-smoothstep(0.86,1.0,u));
            var bead: vec3f = vec3f(horizontal,-0.76+4.98*u,-9.32+2.36*b);
            if (r>0.00001) { h = fruit(h,eye,ray,bead,r,0.03+0.89*a,0.0); }
        }
    }
    // Foam rises off the falls and the broad wave crests pass underneath.
    if (overlaps(h.dist,eye,ray,vec3f(-0.85,-2.28,-7.49),vec3f(1.28,-0.88,-5.63))) {
        for (var i: i32 = 0; i<41; i += 1) {
            var j: f32 = f32(i);
            var a: f32 = seed(vec2f(81.0,j));
            if (abs((-0.71+1.83*a-eye.x)*ray.z+(6.62+eye.z)*ray.x)>0.066+0.73*abs(ray.x)) { continue; }
            var b: f32 = seed(vec2f(j,72.0));
            var u: f32 = fract(t*2.0+b);
            var size: f32 = 0.062*sin(3.14159265*u)*(0.23+0.75*b);
            var drop: vec3f = vec3f(-0.71+1.83*a,-2.15+u*1.14,-7.33+1.03*b+0.38*u);
            h = fruit(h,eye,ray,drop,max(size,0.00001),0.79,3.0);
        }
    }
    // A far sill at the head of the rapids, seen under the bridge.
    if (ray.z< -0.01 && eye.y> -2.09) {
        var falls: f32 = (-8.41-eye.z)/ray.z;
        if (falls>0.01 && falls<h.dist) {
            var shelf: vec3f = eye+ray*falls;
            var crestY: f32 = -1.309+0.065*sin(6.7*shelf.x)+0.029*sin(19.4*shelf.x+0.83)-1.22*smoothstep(1.03,2.39,abs(shelf.x));
            if (shelf.y<crestY && shelf.y> -2.095+crest(shelf.xz,phi)) {
                var flow: f32 = shelf.y*17.0+phi*8.0;
                var channel: f32 = 31.0*shelf.x+0.62*cos(flow+9.0*shelf.x);
                var splash: f32 = sin(3.18*channel+1.17*sin(7.3*channel+flow))*cos(flow+0.33*channel);
                var stream: f32 = 0.322*sin(channel)+0.123*splash+0.437*sin(0.094*channel);
                var fallsColor: vec3f = mix(vec3f(0.018,0.174,0.217),vec3f(0.427,0.784,0.671),0.61+0.47*stream);
                var froth: f32 = smoothstep(0.11,0.97,0.33+stream+0.18*splash);
                var plume: f32 = 1.0-smoothstep(-2.19,-1.51,shelf.y+0.143*splash);
                var white: vec3f = mix(vec3f(0.661,0.83,0.841),vec3f(1.0,0.962,0.81),plume);
                var edge: f32 = 1.0-smoothstep(0.0,0.078,abs(crestY-shelf.y));
                return mix(fallsColor,white,clamp(foam*(0.63*froth+plume+0.49*edge),0.0,1.0));
            }
        }
    }
    if (h.surface<0.0) {
        return mix(river(eye,ray,phi,surfaceDist),vec3f(0.091,0.354,0.394),smoothstep(10.0,33.0,surfaceDist));
    }
    if (h.dist<34.0) { return varnish(h,eye,ray); }
    var sky: vec3f = mix(vec3f(0.723,0.927,1.0),vec3f(0.005,0.326,0.834),smoothstep(-0.23,0.51,ray.y));
    var cloud: f32 = 0.64*sin(18.0*ray.y+sin(8.0*ray.x-phi))+0.23*sin(49.0*ray.y+2.1*sin(19.0*ray.x-2.0*phi));
    var detail: f32 = sin(137.0*ray.x-9.0*phi+sin(142.0*ray.y))*sin(181.0*ray.y);
    var folds: f32 = sin(97.0*ray.x-6.0*phi+3.0*sin(32.0*ray.y))*cos(74.0*ray.y);
    sky = mix(sky,vec3f(1.0,0.94,0.804),smoothstep(0.26,0.96,cloud+0.071*detail+0.17*folds));
    var ridge: f32 = 0.038+0.022*sin(21.0*ray.x+1.72*sin(7.4*ray.x))+0.084*cos(5.7*ray.x+1.11*sin(19.3*ray.x))+0.013*sin(97.0*ray.x)+0.014*cos(131.0*ray.x);
    var crag: f32 = sin(134.0*ray.x+sin(36.0*ray.y))*sin(84.0*ray.x+0.31*sin(95.0*ray.y));
    crag += 0.53*sin(22.0*ray.y+2.72*sin(63.0*ray.x))+0.35*sin(133.0*ray.y+0.81*sin(178.0*ray.x));
    var hills: vec3f = mix(vec3f(0.114,0.31,0.367),vec3f(0.336,0.598,0.607),0.49+0.24*crag);
    hills += vec3f(0.31,0.28,0.062)*smoothstep(ridge-0.07,ridge,ray.y);
    var world: vec3f = mix(hills,sky,smoothstep(ridge-0.009,ridge+0.012,ray.y));
    return mix(vec3f(0.091,0.354,0.394),world,smoothstep(-0.052,0.181,ray.y));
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
