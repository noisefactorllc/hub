@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(4) var<uniform> drift: f32;
@group(0) @binding(5) var<uniform> gloss: f32;
@group(0) @binding(6) var<uniform> rings: f32;
@group(0) @binding(7) var<uniform> ripples: f32;
@group(0) @binding(8) var<uniform> alpha: f32;
@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(11) var inputTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;

struct Hit {
    depth: f32,
    normal: vec3f,
    tint: vec3f,
    material: f32,
    local: vec3f,
};

fn rig(v: vec3f) -> vec3f {
    return vec3f(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v));
}

fn dice(i: f32) -> f32 {
    var v: u32 = u32(i32(floor(i))) * 2246822519u;
    v = (v ^ (v >> 16u))*3266489917u;
    return f32(v ^ (v >> 13u))*2.32830643654e-10;
}

fn stripe(p: f32, size: f32) -> f32 {
    return 1.0-smoothstep(size,size+0.016,abs(p));
}

fn grain(p: vec2f) -> f32 {
    var f: vec2f = fract(p);
    var k: f32 = floor(p.x)+floor(p.y)*2731.0;
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(dice(k),dice(k+1.0),u.x),mix(dice(k+2731.0),dice(k+2732.0),u.x),u.y);
}

fn jelly(k: f32) -> vec3f {
    if (k < 0.17) { return vec3f(1.0,0.12,0.49); }
    if (k < 0.32) { return vec3f(1.0,0.41,0.09); }
    if (k < 0.49) { return vec3f(0.035,0.82,0.91); }
    if (k < 0.68) { return vec3f(0.91,0.19,0.56); }
    if (k < 0.79) { return vec3f(1.0,0.74,0.15); }
    if (k < 0.86) { return vec3f(0.51,0.78,0.19); }
    return vec3f(0.52,0.25,0.71);
}

fn gum(h: Hit, eye: vec3f, ray: vec3f, center: vec3f, axes: vec3f, tint: vec3f, material: f32) -> Hit {
    var q: vec3f = (center-eye)/axes;
    var dir: vec3f = ray/axes;
    var inv: f32 = 1.0/dot(dir,dir);
    var b: f32 = dot(q,dir)*inv;
    var off: vec3f = q-b*dir;
    var span: f32 = 1.0-dot(off,off);
    if (span <= 0.0) { return h; }
    var d: f32 = b-sqrt(max(span*inv,0.0));
    if (d < 0.001 || d >= h.depth) { return h; }
    var n: vec3f = d*dir-q;
    return Hit(d,normalize(n/axes),tint,material,n);
}

fn glaze(tint: vec3f, n: vec3f, ray: vec3f, sun: vec3f) -> vec3f {
    var light: f32 = dot(n,sun);
    var edge: f32 = 1.0-clamp(dot(n,-ray),0.0,1.0);
    var r: vec3f = reflect(ray,n);
    var col: vec3f = mix(tint*vec3f(0.38,0.16,0.42)+vec3f(0.13,0.012,0.121),tint,smoothstep(-0.54,0.63,light+0.19*n.y));
    col += vec3f(0.18,0.20,0.21)*smoothstep(0.38,1.0,light);
    var strip: f32 = smoothstep(0.38,0.93,r.y-0.33*r.x)*smoothstep(-0.7,0.62,r.z);
    var spot: f32 = pow(max(0.0,dot(r,sun)),16.0);
    var rim: f32 = smoothstep(-0.09,0.89,n.y)*edge;
    col += gloss*vec3f(0.79,0.82,0.95)*(strip*0.46+spot*0.85+0.75*rim);
    col += vec3f(0.43,0.11,0.31)*smoothstep(0.51,1.0,-r.y)*edge;
    return col;
}
// A softbox highlight, a low fill and translucent body color in the glaze.
fn polished(base: vec3f, h: Hit, ray: vec3f) -> vec3f {
    var r: vec3f = reflect(ray,h.normal);
    var facing: f32 = clamp(-dot(ray,h.normal),0.0,1.0);
    var rim: f32 = 1.0-facing;
    var lit: f32 = smoothstep(-0.7,0.2,h.normal.y+0.3*h.normal.x);
    // A studio softbox, its smaller fill and light carried through the candy.
    var q: vec2f = r.xy-vec2f(-0.36,0.61);
    var pane: vec2f = max(abs(vec2f(q.x+0.22*q.y,q.y))-vec2f(0.20,0.11),vec2f(0.0));
    var box: f32 = (1.0-smoothstep(0.0,0.075,length(pane)))*(0.72+0.9*q.y);
    var fill: f32 = 1.0-smoothstep(0.05,0.30,length(r.xy-vec2f(0.67,0.05)));
    var glow: f32 = smoothstep(0.15,1.0,-0.72*h.normal.y+0.38*h.normal.x+0.35*facing);
    var sky: vec3f = mix(vec3f(0.99,0.47,0.52),vec3f(0.36,0.60,0.99),smoothstep(-0.46,0.46,r.y));
    var col: vec3f = base*(0.79+0.24*lit);
    col += base*base*vec3f(0.44,0.33,0.38)*glow;
    col += (0.16+0.22*gloss)*sky*(0.16*lit+0.80*rim*rim);
    col += gloss*vec3f(1.0,0.95,0.93)*(0.78*box+0.13*fill);
    return col;
}

// Irregular clusters of four-point glints on the confection's surface.
fn dust(p: vec2f, density: f32) -> f32 {
    var c: vec2f = floor(p);
    var id: f32 = c.x+53.0*c.y;
    var v: vec2f = fract(p)-vec2f(0.203)-0.594*vec2f(dice(id),dice(id+289.0));
    var l: f32 = length(v);
    var size: f32 = 0.054+0.126*dice(id+11.0);
    var tail: f32 = max(0.0,1.0-2.86*l);
    var star: f32 = 1.0-smoothstep(0.009,0.049,min(abs(v.x),abs(v.y)));
    return smoothstep(1.0-density,1.043-density,dice(id+341.0))*(0.87*tail*star+0.68*(1.0-smoothstep(0.0,size,l)));
}

fn gild(base: vec3f, p: vec2f, seed: f32) -> vec3f {
    var soft: f32 = grain(p*vec2f(2.7,1.9)+vec2f(seed));
    var level: f32 = fract(p.y*2.455);
    var scallop: f32 = 0.5+0.5*cos(TAU*7.0*p.x);
    var hem: f32 = 0.885-0.105*scallop*scallop;
    var icing: f32 = smoothstep(hem-0.018,hem+0.018,level);
    var under: f32 = smoothstep(hem-0.17,hem,level)*(1.0-icing);
    var cream: vec3f = mix(vec3f(1.0,0.87,0.88),vec3f(1.0,0.93,0.80),dice(seed*17.0));
    var col: vec3f = base*vec3f(1.03,0.97,1.03)+vec3f(0.078,0.030,0.058)*(0.6+soft);
    col *= 1.0-0.19*under;
    col = mix(col,cream*(0.80+0.20*smoothstep(hem,1.0,level)),0.86*icing);
    // Rounded sprinkles pressed into the plaster between the icing hems.
    var spot: vec2f = p*vec2f(14.0,13.0);
    var id: f32 = floor(spot.x)+97.0*floor(spot.y)+seed;
    var v: vec2f = fract(spot)-vec2f(0.5)-0.28*vec2f(dice(id)-0.5,dice(id+31.0)-0.5);
    var bead: f32 = (1.0-smoothstep(0.12,0.17,length(v*vec2f(1.0,1.6))))*step(0.80,dice(id+7.0));
    return mix(col,jelly(dice(id+3.0)),0.62*bead*(1.0-icing));
}

// Preserve the loop at every speed by varying the distance between successive blocks.
fn blockLength() -> f32 {
    return 1.0 + (drift - 0.55)*0.37;
}

fn district(tile: f32) -> f32 {
    return tile-floor(tile/14.0)*14.0;
}

// Layer the awnings and window bays over the receding shopfronts.
fn shop(h: Hit, eye: vec3f, ray: vec3f, inv: vec3f, center: vec3f, span: vec3f, paint: vec3f, mark: f32) -> Hit {
    var mid: vec3f = (center-eye)*inv;
    var radius: vec3f = abs(inv)*span*vec3f(1.0,1.0,blockLength());
    var enter: vec3f = mid-radius;
    var leave: vec3f = mid+radius;
    var d: f32 = max(enter.x,max(enter.y,enter.z));
    if (d<=0.001 || d>min(leave.x,min(leave.y,leave.z)) || d>=h.depth) { return h; }
    var p: vec3f = eye+ray*d-center;
    var face: vec3f = vec3f(0.0,0.0,1.0);
    if (d == enter.x) { face = vec3f(-sign(ray.x),0.0,0.0); }
    if (d == enter.y) { face = vec3f(0.0,-sign(ray.y),0.0); }
    if (d == enter.z) { face.z = -sign(ray.z); }
    var u: f32 = p.z/blockLength()+district(center.z/blockLength());
    if (d == enter.z) { u = p.x+center.x; }
    return Hit(d,face,paint,3.0,vec3f(u,p.y+span.y,mark));
}

fn lantern(h: Hit, eye: vec3f, ray: vec3f, c: vec3f, radius: f32, mark: f32) -> Hit {
    var v: vec3f = c-eye;
    var y: vec3f = normalize(vec3f(0.178*cos(mark),1.0,-0.41-0.085*sin(mark)));
    var x: vec3f = normalize(cross(y,vec3f(0.0,0.0,1.0)));
    var z: vec3f = cross(x,y);
    var q: vec3f = vec3f(dot(v,x),dot(v,y),dot(v,z));
    var d: vec3f = vec3f(dot(ray,x),dot(ray,y),dot(ray,z));
    var shell: Hit = gum(h,vec3f(0.0),d,q,vec3f(1.0,0.86,1.0)*radius,vec3f(0.0),4.0);
    if (shell.depth >= h.depth) { return h; }
    var p: vec3f = shell.local;
    var ring: f32 = length(p.xz);
    var edge: f32 = 0.54+0.128*(rings-0.5);
    var tint: vec3f = vec3f(0.98,0.052,0.296);
    if (sin(mark)>0.67) { tint = vec3f(0.021,0.731,0.904); }
    var band: vec3f = mix(vec3f(1.0,0.778,0.13),vec3f(0.08,0.94,0.895),step(0.63,-cos(mark)));
    var col: vec3f = mix(tint,vec3f(0.51,0.022,0.285),smoothstep(edge-0.1,edge,ring));
    col = mix(col,band,smoothstep(edge,edge+0.015,ring));
    col = mix(col,vec3f(1.0,0.049,0.34),smoothstep(0.76,0.78,ring));
    col = mix(col,vec3f(0.023,0.732,0.87),smoothstep(-0.44,-0.365,p.y));
    col = mix(col,vec3f(0.993,0.457,0.134),smoothstep(0.08,0.15,p.y));
    col = mix(col,vec3f(0.983,0.078,0.403),smoothstep(0.263,0.312,p.y));
    var lip: f32 = stripe(ring-(edge+0.033),0.036)+stripe(ring-0.75,0.047);
    var n: vec3f = shell.normal;
    if (p.y<0.0) {
        n = normalize(n+vec3f(p.x,0.0,p.z)*((ring-edge-0.026)*17.0*lip-0.83*stripe(ring-edge,0.043)));
        col += band*lip*0.23;
    }
    if (mark == 10.0) { col = mix(col,vec3f(0.012,0.961,0.865),stripe(ring-0.67,0.108)); }
    if (mark == 8.0) { col = mix(col,vec3f(1.0,0.49,0.036),stripe(ring-0.702,0.106)); }
    return Hit(shell.depth,x*n.x+y*n.y+z*n.z,col,4.0,p);
}

fn town(eye: vec3f, ray: vec3f, t: f32) -> Hit {
    var h: Hit = Hit(18.0,vec3f(0.0),vec3f(0.0),0.0,vec3f(0.0));
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
    var dir: f32 = 2.0*step(0.0,ray.z)-1.0;
    var start: f32 = floor(eye.z/blockLength());
    var overhang: f32 = 0.656*abs(inv.z);
    if (ray.y < -0.0001 && eye.y>0.0 && eye.y< -8.0*ray.y) {
        h.depth = min(h.depth,-eye.y/ray.y+0.015);
    }
    for (var j: i32 = -1; j < 18; j++) {
        var rowIndex: f32 = start+f32(j)*dir;
        var z: f32 = (rowIndex+0.5)*blockLength();
        if (abs(z-eye.z)>h.depth+1.1) { break; }
        var along: f32 = (z-eye.z)*inv.z;
        var nearZ: f32 = max(0.0,along-overhang);
        var farZ: f32 = min(h.depth,along+overhang);
        if (nearZ>farZ) { continue; }
        var first: vec2f = eye.xy+ray.xy*nearZ;
        var last: vec2f = eye.xy+ray.xy*farZ;
        var low: vec2f = min(first,last);
        var high: vec2f = max(first,last);
        var key: f32 = district(rowIndex);
        var seed: f32 = key*17.0;
        if (high.y>0.961 && low.y<3.513 && low.x<0.817 && high.x> -0.817 && (key == 12.0 || key == 10.0 || key == 8.0 || key == 5.0 || key == 2.0 || key == 0.0)) {
            var radius: f32 = 0.27+0.215*dice(seed+6.0);
            var x: f32 = 0.181*sin(key*3.0+0.13)+0.031*sin(t+seed);
            var height: f32 = 1.99+0.69*dice(seed+2.0)+0.07*sin(t+key);
            if (key == 12.0) { height = 1.575+0.058*sin(t); radius = 0.245; x = -0.048; }
            if (key == 10.0) { height = 1.987+0.061*sin(t+1.0); radius = 0.396; x = -0.058; }
            if (key == 8.0) { height = 1.795+0.095*sin(t-0.6); radius = 0.51; x = -0.054; }
            h = lantern(h,eye,ray,vec3f(x,height,z),radius,key);
            for (var m: i32 = 0; m < 5; m++) {
                var mark: f32 = seed+f32(m)*4.0;
                var bead: vec3f = vec3f(x+1.03*radius*sin(mark),height+radius*(0.6-1.82*dice(mark+2.0)),z+radius*cos(mark));
                h = gum(h,eye,ray,bead,vec3f(radius*(0.06+0.145*dice(mark+3.0))),jelly(dice(mark)),1.0);
            }
        }
        for (var k: i32 = 0; k < 2; k++) {
            var side: f32 = 2.0*f32(k)-1.0;
            var mark: f32 = seed+side*131.0;
            var dist: f32 = 0.944+0.285*dice(mark)+0.157*sin(0.8975979*key)*side;
            var upper: f32 = max(side*low.x,side*high.x);
            var lower: f32 = min(side*low.x,side*high.x);
            var bank: f32 = (side*(dist+0.31)-eye.x)*ray.z-(z-eye.z)*ray.x;
            if (upper>dist-0.568 && lower<dist+1.04 && abs(bank)<0.894*abs(ray.z)+0.652*abs(ray.x)) {
                var height: f32 = 1.046+dice(mark+2.0)*2.24;
                var level: f32 = dice(mark-19.0);
                var hinge: f32 = 0.27*(level-0.5);
                var scale: f32 = 0.68+0.47*dice(mark-41.0);
                var paint: vec3f = mix(vec3f(0.97,0.50,0.62),vec3f(1.0,0.79,0.68),dice(mark+6.0));
                var base: vec3f = vec3f(side*(dist+0.43),0.5*height,z);
                h = shop(h,eye,ray,inv,base,vec3f(0.49,0.5*height,0.5),paint,mark);
                var honey: vec3f = mix(paint,vec3f(1.0,0.568,0.467),0.62);
                if (high.y>height-0.391) {
                    h = shop(h,eye,ray,inv,vec3f(side*(dist+0.41),height,z),vec3f(0.56,0.084,0.509),paint,mark);
                    if (level>0.48) {
                        h = gum(h,eye,ray,vec3f(side*(dist+0.41),height+0.06,z),vec3f(0.62,0.45*level,0.65),honey,1.0);
                    } else {
                        h = shop(h,eye,ray,inv,vec3f(side*(dist+0.21),height+0.18,z+hinge),vec3f(0.21,0.19,0.287),paint,mark+6.0);
                        h = gum(h,eye,ray,vec3f(side*(dist+0.248),height+0.36,z+hinge),vec3f(0.32,0.201,0.337),honey,1.0);
                    }
                }
                if (dice(mark+5.0)>0.52) {
                    h = shop(h,eye,ray,inv,vec3f(side*(dist+0.78),height,z),vec3f(0.19,height*0.88,0.23),paint,mark);
                    h = gum(h,eye,ray,vec3f(side*(dist+0.78),height*1.88,z),vec3f(0.24,0.46,0.23),paint,1.0);
                }
                if (low.y<2.194) {
                    h = shop(h,eye,ray,inv,vec3f(side*(dist+0.31),0.038,z),vec3f(0.551,0.047,0.501),paint,mark);
                    // Recessed shop doors and a rounded overhang, staggered along the quay.
                    var ledgeY: f32 = 0.485+0.615*dice(mark+13.0);
                    var portico: vec3f = vec3f(side*(dist-0.139),ledgeY,z+hinge);
                    h = shop(h,eye,ray,inv,vec3f(portico.x,ledgeY*0.5,portico.z),vec3f(0.137,ledgeY*0.5,0.263*scale),paint,mark+17.0);
                    h = gum(h,eye,ray,portico,vec3f(0.23,0.107*scale,0.379*scale),honey,5.0);
                    var balcony: f32 = min(height-0.115,1.093+0.902*dice(mark+41.0));
                    h = shop(h,eye,ray,inv,vec3f(side*(dist-0.088),balcony,z+0.083),vec3f(0.21,0.039,0.273),paint,mark+13.0);
                    h = shop(h,eye,ray,inv,vec3f(side*(dist-0.266),balcony+0.082,z+0.083),vec3f(0.022,0.089,0.273),paint,mark+12.0);
                    h = gum(h,eye,ray,vec3f(side*(dist-0.217),0.211,z-0.252),vec3f(0.179,0.205,0.176),mix(jelly(dice(mark+27.0)),vec3f(0.98,0.44,0.08),0.36),1.0);
                    h = gum(h,eye,ray,vec3f(side*(dist-0.31),0.201,z-0.113),vec3f(0.062),vec3f(1.0,0.56,0.12),1.0);
                    h = gum(h,eye,ray,vec3f(side*(dist-0.212),0.403,z-0.238),vec3f(0.045),vec3f(1.0,0.428,0.089),1.0);
                    var green: vec3f = mix(vec3f(0.42,0.70,0.36),vec3f(1.0,0.43,0.60),smoothstep(0.18,0.46,dice(mark+11.0)));
                    var bud: vec3f = vec3f(side*(dist-0.182),0.156+0.359*dice(mark+12.0),z-0.057);
                    var vertical: f32 = (bud.y-eye.y)*ray.z-(bud.z-eye.z)*ray.y;
                    if (abs(vertical)<0.619) {
                        h = gum(h,eye,ray,bud,vec3f(0.238,0.276*scale,0.313),green,2.0);
                        for (var b: i32 = 0; b < 5; b++) {
                            var index: f32 = f32(b);
                            var n: f32 = index*29.0+mark;
                            var foliage: vec3f = mix(green,vec3f(1.0,0.539,0.166),0.53*dice(n+61.0));
                            var center: vec3f = bud+vec3f(side*(-0.19+0.261*dice(n)),0.119*dice(n+7.0),0.137*(index-2.0));
                            var size: f32 = 0.086+0.084*dice(n+8.0);
                            h = gum(h,eye,ray,center,vec3f(size,0.77*size,size),foliage,2.0);
                        }
                    }
                    if (level>0.392) {
                        h = gum(h,eye,ray,portico+vec3f(0.014*side,0.079,0.0),vec3f(0.218,0.233*scale,0.318*scale),green,2.0);
                        h = gum(h,eye,ray,portico+vec3f(-0.055*side,0.104,-0.184),vec3f(0.179,0.123,0.172),green,2.0);
                    } else {
                        h = shop(h,eye,ray,inv,portico+vec3f(-0.046*side,0.123,0.056),vec3f(0.116,0.112,0.143),paint,mark+67.0);
                        h = gum(h,eye,ray,portico+vec3f(-0.052*side,0.232,0.056),vec3f(0.182,0.081,0.201),honey,5.0);
                    }
                    h = gum(h,eye,ray,portico+vec3f(-side*0.242,-0.024,0.22),vec3f(0.052,0.071,0.052),vec3f(1.0,0.417,0.029),1.0);
                    h = gum(h,eye,ray,vec3f(side*(dist-0.107),0.19,z),vec3f(0.174,0.2*scale,0.252),green,2.0);
                    h = gum(h,eye,ray,vec3f(side*dist,0.352,z+0.168),vec3f(0.198,0.19*level+0.113,0.183),green,2.0);
                }
            }
            if (lower>1.082 || upper< -0.081 || low.y>3.338) { continue; }
            var fleckY: f32 = 0.861+1.561*dice(mark+5.0);
            var mote: vec3f = vec3f(side*0.574*dice(mark+113.0),fleckY+0.06*sin(mark+t),z-0.382);
            h = gum(h,eye,ray,mote,vec3f(0.012+0.021*dice(mark+16.0)),jelly(dice(mark+96.0)),1.0);
            var lift: f32 = dice(mark+9.0)*3.14+0.11*sin(t+mark);
            h = gum(h,eye,ray,vec3f(side*dice(mark+13.0),lift,z+0.2),vec3f(0.016+0.061*dice(mark+4.0)),jelly(dice(mark+7.0)),1.0);
        }
    }
    return h;
}

fn evening(h: Hit, ray: vec3f) -> vec3f {
    var sky: vec3f = mix(vec3f(1.0,0.823,0.779),vec3f(0.31,0.419,0.764),smoothstep(0.04,0.49,ray.y));
    var clouds: f32 = grain(ray.xy*vec2f(11.0,23.0))+0.46*grain(ray.xy*vec2f(22.0,46.0));
    sky = mix(sky,vec3f(1.0,0.824,0.909),smoothstep(0.75,1.22,clouds));
    var bell: f32 = 1.0-smoothstep(0.005,0.007,abs(ray.x+0.016));
    var steeple: f32 = 1.0-smoothstep(0.005,0.006,abs(ray.x+0.016)+max(0.0,ray.y-0.053)*0.277);
    var cloudBase: f32 = smoothstep(0.0,0.042,ray.y);
    sky = mix(sky,vec3f(0.74,0.369,0.516),0.57*bell*steeple*cloudBase);
    var u: f32 = ray.x*98.0;
    var roof: f32 = 0.054+0.223*dice(floor(u));
    var peak: f32 = roof-max(0.0,abs(fract(u)-0.5)-0.17)*0.118;
    var city: f32 = (1.0-smoothstep(peak-0.008,peak,ray.y))*smoothstep(-0.007,0.08,ray.y);
    sky = mix(sky,vec3f(0.692,0.373,0.561),0.42*city);
    sky += vec3f(0.263,0.11,0.063)*stripe(fract(u)-0.26,0.028)*city;
    var sunspot: f32 = length(ray.xy-vec2f(0.014,0.137));
    var bloom: vec3f = vec3f(0.343,0.206,0.126)/(1.0+135.0*sunspot*sunspot);
    if (h.material<0.5) { return sky+bloom; }
    var sun: vec3f = normalize(vec3f(0.61,0.72,-0.27));
    var col: vec3f = glaze(h.tint,h.normal,ray,sun);
    if (h.material == 3.0) {
        var p: vec2f = h.local.xy;
        var cell: vec2f = fract(p*vec2f(3.0,1.89))-vec2f(0.5);
        var arch: vec2f = vec2f(cell.x,max(0.0,cell.y*1.49-0.201));
        var portal: f32 = (1.0-smoothstep(0.29,0.339,length(arch)))*smoothstep(-0.385,-0.349,cell.y);
        var tint: vec3f = h.tint*(0.80+0.18*abs(h.normal.z)-0.26*max(0.0,-h.normal.y));
        var window: vec3f = mix(vec3f(0.53,0.34,0.62),vec3f(1.0,0.73,0.50),smoothstep(0.35,0.86,dice(h.local.z+7.0*floor(p.x*3.0)+31.0*floor(p.y*1.89))));
        col = mix(tint,window,portal);
        col += stripe(abs(cell.y)-0.452,0.023)*vec3f(0.302,0.122,0.128);
        col += stripe(cell.x,0.018)*vec3f(0.178,0.076,0.075)*portal;
        col += stripe(length(arch)-0.35,0.01)*vec3f(0.381,0.192,0.182);
        if (abs(h.normal.y)>0.5) { col = tint; } else { col = gild(col,p,h.local.z); }
        col += vec3f(0.092,0.034,0.123)*smoothstep(-0.75,0.69,-h.normal.x);
        col *= mix(vec3f(0.612,0.527,0.723),vec3f(0.788,0.763,0.829),smoothstep(0.004,0.546,p.y));
        col += vec3f(0.154,0.061,0.074)*portal*stripe(arch.x,0.036);
        col += vec3f(0.367,0.187,0.128)*smoothstep(0.37,0.98,h.normal.y);
    }
    if (h.material == 2.0) {
        var leaf: vec2f = h.local.xy+vec2f(0.56*h.local.z);
        var mass: f32 = grain(leaf*15.7)+0.62*grain(leaf*41.0);
        var petal: f32 = smoothstep(0.841,1.464,mass);
        col = mix(col,h.tint,0.47)*(0.639+0.356*mass);
        col *= 0.713+0.315*smoothstep(-0.448,0.745,h.normal.y);
        col += vec3f(0.42,0.24,0.22)*petal;
        col += vec3f(0.378,0.175,0.161)*petal*smoothstep(0.036,0.816,h.normal.y);
    }
    if (h.material == 4.0) {
        var q: vec2f = h.local.xz;
        var u: f32 = 25.0*atan2(q.x,q.y+0.000001)/TAU;
        var ring: f32 = length(q);
        var dotDist: f32 = length(vec2f((fract(u)-0.5)*0.188,ring-0.804));
        var bulb: vec3f = vec3f(1.0,0.799,0.222);
        col = mix(col,h.tint*1.02+vec3f(0.043,0.064,0.026),smoothstep(0.084,0.322,-h.local.y)*0.69);
        col += bulb*(0.64*exp(-dotDist*34.0)+0.84*stripe(dotDist,0.013));
        col += vec3f(0.911,0.396,0.291)*pow(max(0.0,1.0-length(q-vec2f(-0.231,0.149))),5.0);
        col += vec3f(0.136,0.109,0.032)*smoothstep(0.25,0.97,-h.local.y);
        col += vec3f(0.35,0.227,0.167)*pow(max(0.0,dot(h.normal,-ray)),9.0)*gloss;
    }
    if (h.material==4.0) {
            var shell: vec2f = h.local.xz;
            var radius: f32 = length(shell);
            var rim: f32 = 0.54+0.128*(rings-0.5);
            var iris: f32 = 1.0-smoothstep(rim-0.041,rim,radius);
            col *= 1.0-0.339*stripe(radius-rim+0.013,0.023);
            var vein: f32 = grain(8.0*shell+vec2f(0.97*sin(shell.x*15.0)));
            col += vec3f(0.798,0.442,0.362)*iris*(0.111*vein+0.329*dust(14.0*shell,0.183));
            col += vec3f(0.469,0.221,0.184)*stripe(radius-0.931,0.003);
            col = polished(col,h,ray);
        } else if (h.material==1.0 || h.material==5.0) {
            col = polished(col,h,ray);
        }
    var white: vec3f = max(vec3f(0.0),col-vec3f(0.839));
    col = min(col,vec3f(0.839))+white/(vec3f(1.0)+white*4.78);
    var mist: f32 = smoothstep(0.88,16.64,h.depth);
    if (h.material==3.0 || h.material==2.0 || h.material==5.0) {
        var sunlit: f32 = smoothstep(-0.043,0.408,ray.y+ray.x*0.58);
        col += vec3f(0.248,0.105,0.103)*sunlit;
        mist = mix(mist,1.0,0.24*smoothstep(0.68,5.32,h.depth));
    }
    if (h.material == 4.0) { mist *= 0.69+0.31*smoothstep(9.7,16.0,h.depth); }
    var haze: vec3f = mix(vec3f(0.974,0.763,0.817),sky,smoothstep(0.0,0.36,ray.y));
    col += bloom*(0.461+0.32*mist);
    col += vec3f(0.287,0.145,0.125)*max(0.0,h.normal.y)*smoothstep(0.59,0.9,clouds);
    return mix(col,haze+bloom*0.545,mist);
}

fn sceneColor(offset: vec3f, p: vec2f, t: f32) -> vec3f {
    var eye: vec3f = vec3f(0.0,0.611,0.0)+0.67*offset;
    if (drift>0.0) { eye.z -= 14.0*blockLength()*t/TAU; }
    var ray: vec3f = rig(normalize(vec3f((p+vec2f(0.0,0.227))*(viewTanHalfFov/0.57735026919),-1.067)));
    // The eye and reflection traverse the same scene, up to the first opaque surface.
    var ground: f32 = 19.0;
    if (ray.y < -0.0001 && eye.y>0.0) { ground = -eye.y/ray.y; }
    var pos: vec3f = eye;
    var direction: vec3f = ray;
    var wave: f32 = 0.0;
    var passes: i32 = 1;
    var distanceTint: vec3f = vec3f(0.0);
    var h: Hit = Hit(18.0,vec3f(0.0),vec3f(0.0),0.0,vec3f(0.0));
    for (var j: i32 = 0; j < passes; j++) {
        h = town(pos,direction,t);
        if (j==0 && ground<h.depth) {
            if (ground>8.0) { distanceTint = evening(h,ray); }
            pos = eye+ray*ground;
            var a: f32 = TAU*pos.z/(14.0*blockLength());
            var uv: vec2f = vec2f(pos.x,cos(a)*2.23);
            wave = 0.66*grain(uv*vec2f(4.0,5.0)+vec2f(0.0,sin(t)))+0.34*grain(uv*vec2f(2.0,19.0));
            direction = normalize(vec3f(ray.x+ripples*0.024*sin(8.0*wave),-ray.y+ripples*0.039*(wave-0.5),ray.z));
            passes = 2;
        }
    }
    var color: vec3f = evening(h,direction);
    // The outer field picks up the violet cast of the shaded quays.
    var edge: f32 = dot(p,p);
    var glass: vec3f = vec3f(1.007,1.004,1.014)/(vec3f(1.0)+edge*vec3f(0.171,0.244,0.077));
    if (passes==1) { return color*glass; }
    var pool: vec3f = mix(vec3f(0.343,0.164,0.49),color,0.29+0.47*gloss)+vec3f(0.38,0.09,0.145)*wave;
    pool += vec3f(0.747,0.34,0.103)*smoothstep(0.637,0.921,wave)*smoothstep(0.0,0.86,0.84-abs(pos.x));
    return mix(pool,distanceTint,smoothstep(8.0,18.0,ground))*glass;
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
    let t = TAU * fract(fract(time)+phase);
    let p = (pos.xy-0.5*fullResolution)/(fullResolution.y*zoom);
    let v = -viewMatrix[3].xyz;
    var eye = vec3f(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v))-vec3f(0.0,0.0,5.0);
    return nmCompositeAlpha(vec4f(sceneColor(eye,p,t),1.0), pos.xy);
}
