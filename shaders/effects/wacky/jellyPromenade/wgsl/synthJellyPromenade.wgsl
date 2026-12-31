@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(4) var<uniform> drift: f32;
@group(0) @binding(5) var<uniform> gloss: f32;
@group(0) @binding(6) var<uniform> squash: f32;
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
    var col: vec3f = base*(0.782+0.243*lit);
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
    var col: vec3f = base*vec3f(1.024,0.966,1.022)+vec3f(0.076,0.031,0.057)*(0.6+soft);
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

fn drum(h: Hit, eye: vec3f, ray: vec3f, c: vec3f, r: f32, height: f32, tint: vec3f, style: f32) -> Hit {
    var v: vec3f = c-eye;
    var a: f32 = max(dot(ray.xz,ray.xz),0.000001);
    var crossZ: f32 = ray.x*v.z-ray.z*v.x;
    var delta: f32 = r*r*a-crossZ*crossZ;
    if (delta <= 0.0) { return h; }
    var d: f32 = (dot(ray.xz,v.xz)-sqrt(max(0.0,delta)))/a;
    var p: vec3f = ray*d-v;
    if (d < 0.001 || d >= h.depth || abs(p.y)>height) { return h; }
    var n: vec3f = vec3f(p.x/r,0.0,p.z/r);
    return Hit(d,n,tint,style,vec3f(n.x,p.y/height,n.z));
}

// Upper and lower rolled rims meet the glazed wall of the turret.
fn turret(h0: Hit, eye: vec3f, ray: vec3f, c: vec3f, r: f32, height: f32, tint: vec3f, roof: vec3f) -> Hit {
    var h: Hit = h0;
    var v: vec3f = c-eye;
    if (abs(ray.x*v.z-ray.z*v.x)>1.21*r || abs(ray.y*v.z-ray.z*v.y)>height+1.46*r) { return h; }
    h = drum(h,eye,ray,c,r,height,tint,2.0);
    var eave: vec3f = c+vec3f(0.0,height,0.0);
    h = gum(h,eye,ray,eave,vec3f(1.17,0.22,1.17)*r,tint,3.0);
    h = gum(h,eye,ray,eave+vec3f(0.0,0.21*r,0.0),vec3f(1.04,0.84,1.04)*r,roof,4.0);
    h = gum(h,eye,ray,c-vec3f(0.0,height,0.0),vec3f(1.081,0.181,1.081)*r,roof,3.0);
    return h;
}

fn enamel(h: Hit, ray: vec3f, flecks: f32) -> vec3f {
    var n: vec3f = h.normal;
    var tint: vec3f = h.tint;
    var u: f32 = atan2(h.local.x,h.local.z+0.000001)/TAU;
    var v: f32 = h.local.y;
    var p: vec2f = vec2f(u,v);
    var r: vec3f = reflect(ray,n);
    var sun: vec3f = normalize(vec3f(-0.66,0.65,0.36));
    var col: vec3f = glaze(tint,n,ray,sun);
    var wall: f32 = 0.0;
    if (h.material==2.0 || h.material==6.0 || h.material==7.0) {
        var arc: f32 = abs(fract(9.0*u+0.5)-0.5);
        var bend: f32 = length(vec2f(arc,max(0.0,0.67*v-0.151)));
        var jamb: f32 = smoothstep(0.279,0.324,bend);
        var glow: f32 = 1.0-smoothstep(-0.8,0.9,v);
        var glass: vec3f = mix(vec3f(0.36,0.36,0.70),vec3f(0.98,0.60,0.58),0.72*glow);
        glass += vec3f(0.076,0.51,0.75)*stripe(arc-0.18,0.018);
        glass += vec3f(0.75,0.217,0.179)*stripe(v+0.37,0.028);
        if (h.material == 7.0) { jamb = 1.0; }
        col = mix(glass,col,jamb);
        col += vec3f(0.51,0.265,0.197)*stripe(bend-0.326,0.009);
        col += vec3f(0.25,0.11,0.153)*stripe(abs(v)-0.83,0.05);
        col *= 0.95-0.18*pow(abs(v),4.0);
        wall = 1.0;
    }
    if (h.material==4.0) {
        var border: f32 = 1.0-smoothstep(-0.28,0.07,v);
        col = mix(col,mix(tint,vec3f(0.06,0.87,0.873),0.59),border*0.84);
        col += stripe(v+0.21,0.017)*vec3f(0.52,0.28,0.15);
    }
    if (h.material==3.0) {
        col += vec3f(0.27,0.11,0.12)*stripe(v-0.263,0.063);
    }
    var edge: f32 = 1.0-clamp(dot(n,-ray),0.0,1.0);
    var light: f32 = smoothstep(0.65,1.0,r.z*0.71+r.y*0.6-r.x*0.415);
    col += gloss*vec3f(0.91,0.801,0.979)*light;
    col += vec3f(0.078,0.503,0.617)*gloss*pow(edge,2.0);
    col += vec3f(0.42,0.086,0.168)*smoothstep(0.7,0.96,-r.y);
    var cell: vec2f = p*vec2f(24.0,4.73);
    var code: f32 = floor(cell.x)+57.0*floor(cell.y);
    var size: f32 = dice(code+481.0);
    var center: vec2f = 0.22*vec2f(sin(code*4.72),cos(code));
    var q: vec2f = fract(cell)-vec2f(0.5)-center;
    q.y += q.x*(size-0.5);
    var l: f32 = length(q*vec2f(1.02,1.25+wall));
    var d: f32 = (0.12+0.15*size)*flecks;
    var sweet: vec3f = jelly(dice(code))*(0.69+0.88*smoothstep(-0.125,0.13,q.y));
    sweet += vec3f(0.71)*stripe(length(q-vec2f(-0.047,0.061)),0.025);
    col = mix(col,sweet,(1.0-smoothstep(d,d+0.015,l))*smoothstep(0.27,0.36,size));
    return col;
}

fn wrapEye(eye: vec3f, ray: vec3f, center: vec3f, width: f32) -> vec3f {
    var slope: f32 = ray.x/max(0.12,abs(ray.z));
    var x: f32 = eye.x+abs(center.z-eye.z)*slope-center.x;
    return eye-vec3f(width*floor(x/width+0.5),0.0,0.0);
}

fn sherbet(seed: f32) -> vec3f {
    var u: f32 = dice(seed);
    if (u<0.19) { return vec3f(1.0,0.313,0.056); }
    if (u<0.386) { return vec3f(0.03,0.711,0.837); }
    if (u<0.49) { return vec3f(0.124,0.798,0.579); }
    return jelly(dice(seed+47.0));
}


fn lozenge(prior: Hit, eye: vec3f, ray: vec3f, center: vec3f, radius: f32, seed: f32, t: f32) -> Hit {
    var v: vec3f = center-eye;
    var off: vec3f = v-ray*dot(ray,v);
    if (dot(off,off)>1.2*radius*radius) { return prior; }
    var angle: f32 = seed+0.68*sin(t+seed);
    var u: vec2f = vec2f(cos(angle),sin(angle));
    var w: vec2f = vec2f(-u.y,u.x);
    var q: vec3f = vec3f(dot(v.xy,u),dot(v.xy,w),v.z);
    var d: vec3f = vec3f(dot(ray.xy,u),dot(ray.xy,w),ray.z);
    var axes: vec3f = vec3f(1.0,0.64-0.42*squash,0.72)*radius;
    var h: Hit = gum(prior,vec3f(0.0),d,q,axes,sherbet(seed+40.0),5.0);
    if (h.depth>=prior.depth) { return prior; }
    return Hit(h.depth,vec3f(u*h.normal.x+w*h.normal.y,h.normal.z),h.tint,h.material,h.local);
}

fn orchard(eye: vec3f, ray: vec3f, t: f32) -> Hit {
    var h: Hit = Hit(19.0,vec3f(0.0),vec3f(0.0),0.0,vec3f(0.0));
    var start: f32 = floor(eye.z/blockLength());
    if (ray.y < -0.0001 && eye.y > 0.0) {
        h.depth = min(h.depth,-eye.y/ray.y+0.011);
    }
    var dir: f32 = 2.0*step(0.0,ray.z)-1.0;
    var invZ: f32 = dir/max(0.00001,abs(ray.z));
    for (var j: i32 = -1; j < 18; j++) {
        var rowIndex: f32 = start+f32(j)*dir;
        var z: f32 = (rowIndex+0.5)*blockLength();
        if (j>0 && abs(z-eye.z)>h.depth+1.0) { break; }
        var nearZ: f32 = max(0.0,(z-eye.z)*invZ-0.785*abs(invZ));
        var farZ: f32 = min(h.depth,(z-eye.z)*invZ+0.785*abs(invZ));
        if (farZ<nearZ) { continue; }
        var first: vec2f = eye.xy+ray.xy*nearZ;
        var last: vec2f = eye.xy+ray.xy*farZ;
        var low: vec2f = min(first,last);
        var high: vec2f = max(first,last);
        var key: f32 = rowIndex-12.0*floor(rowIndex/12.0);
        if (high.y>0.395) {
            var bulb: vec3f = vec3f(sin(key*13.5)*0.77,2.382+0.728*cos(key*2.93),z);
            var a: vec3f = sherbet(key*71.0);
            var b: vec3f = jelly(dice(key*47.0));
            h = gum(h,eye,ray,bulb,vec3f(0.832,0.546,0.763),b,10.0);
            h = gum(h,eye,ray,bulb-vec3f(0.48,0.19,-0.13),vec3f(0.534,0.388,0.392),b,10.0);
            var lamp: vec3f = bulb-vec3f(-0.114,0.684,0.162);
            h = drum(h,eye,ray,lamp,0.016,0.42,a,1.0);
            h = gum(h,eye,ray,lamp,vec3f(0.243,0.067,0.244),a,4.0);
            h = gum(h,eye,ray,lamp-vec3f(0.0,0.307,0.0),vec3f(0.092,0.263,0.092),a,1.0);
        }
        if (key==9.0 || key==3.0) {
            var shift: f32 = 1.0-2.0*step(5.0,key);
            var tower: vec3f = vec3f(shift*0.253,0.116,z-0.166);
            var top: vec3f = vec3f(0.947,0.043,0.554);
            h = turret(h,eye,ray,tower,0.153,0.134,vec3f(0.856,0.141,0.107),top);
            h = gum(h,eye,ray,tower+vec3f(0.0,0.207,0.0),vec3f(0.174,0.169,0.184),top,1.0);
            h = gum(h,eye,ray,tower+vec3f(-shift*0.043,0.393,0.0),vec3f(0.043,0.032,0.047),top,1.0);
        }
        for (var k: i32 = 0; k < 2; k++) {
            var side: f32 = 2.0*f32(k)-1.0;
            var seed: f32 = 19.0*key+31.0*side;
            var nearSide: f32 = min(low.x*side,high.x*side);
            var farSide: f32 = max(low.x*side,high.x*side);
            if (farSide< -0.244) { continue; }
            var span: f32 = 0.201+0.241*dice(seed+4.0);
            var altitude: f32 = 0.47+2.19*dice(seed+2.0);
            var tint: vec3f = sherbet(seed+7.0);
            var top: vec3f = jelly(dice(seed+5.0));
            var body: vec3f = vec3f(side*(span+0.57),0.5*altitude,z);
            if (key == 7.0 && k==0) { body = vec3f(-0.583,0.39,z); span = 0.311; top = vec3f(0.991,0.076,0.474); }
            var across: f32 = (side*0.353-eye.x)*ray.z-(z-eye.z)*ray.x;
            if (abs((body.x-eye.x)*ray.z-(z-eye.z)*ray.x)<span*1.18) {
                h = turret(h,eye,ray,body,span,body.y,tint,top);
            }
            if (farSide>0.248) {
                var rise: f32 = 0.111+0.592*dice(seed+13.0);
                var needle: vec3f = vec3f(side*(0.453+0.276*dice(seed+7.0)),rise,z+0.45);
                if (abs((needle.x-eye.x)*ray.z-(needle.z-eye.z)*ray.x)<0.198) {
                    h = turret(h,eye,ray,needle,0.082,rise+0.016,top,tint);
                    h = gum(h,eye,ray,needle+vec3f(0.0,rise+0.146,0.0),vec3f(0.063,0.326,0.063),tint,1.0);
                    h = gum(h,eye,ray,needle+vec3f(0.0,0.697*rise,0.0),vec3f(0.197,0.086,0.171),top,4.0);
                }
                var tower: vec3f = vec3f(side*1.79,1.738,z+0.049);
                h = turret(h,eye,ray,tower,0.521,1.789,tint,top);
            }
            var lodge: f32 = (side*0.31-eye.x)*ray.z-(z-0.22-eye.z)*ray.x;
            if (abs(lodge)<0.325) {
                var lift: f32 = 0.074+0.407*dice(seed+18.0);
                var spire: vec3f = vec3f(side*(0.213+0.184*dice(seed+9.0)),lift,z-0.22);
                var scale: f32 = dice(seed+122.0);
                var width: f32 = 0.044+0.059*scale;
                h = turret(h,eye,ray,spire,width,lift,tint,top);
                // Alternating little fruit belfries and rolled canopies.
                if (scale<0.38) {
                    var peak: vec3f = spire+vec3f(0.0,lift+0.153,0.0);
                    h = gum(h,eye,ray,peak,vec3f(0.043,0.194,0.046),tint,1.0);
                    h = gum(h,eye,ray,spire+vec3f(0.0,lift*0.71,0.0),vec3f(0.087,0.037,0.081),top,4.0);
                    h = gum(h,eye,ray,peak+vec3f(0.0,0.181,0.0),vec3f(0.021),top,1.0);
                } else {
                    var canopy: vec3f = spire+vec3f(-side*0.026,lift+0.023,0.0);
                    h = gum(h,eye,ray,canopy,vec3f(0.123,0.073,0.133),top,1.0);
                    h = gum(h,eye,ray,canopy+vec3f(side*0.041,0.047,0.0),vec3f(0.086,0.085,0.093),tint,1.0);
                    h = gum(h,eye,ray,canopy+vec3f(side*0.061,0.126,0.008),vec3f(0.027),top,1.0);
                }
                var landing: vec3f = spire+vec3f(-side*width,-0.263*lift,0.052);
                h = gum(h,eye,ray,landing,vec3f(0.067,0.029,0.063),top,3.0);
                h = gum(h,eye,ray,landing+vec3f(0.0,0.041,0.0),vec3f(0.033,0.037,0.033),tint,1.0);
                h = gum(h,eye,ray,landing-vec3f(0.0,0.037,0.0),vec3f(0.018,0.066,0.018),top,1.0);
            }
            if (nearSide<0.621 && farSide>0.012 && low.y<1.161) {
                var pitch: f32 = dice(seed+388.0);
                var center: vec3f = vec3f(side*(0.173+0.067*pitch),0.076+0.563*dice(seed-42.0),z+0.211);
                var w: f32 = 0.063+0.04*dice(seed+157.0);
                h = gum(h,eye,ray,center,vec3f(w,0.91*w,w),top,1.0);
                var crown: vec3f = center+vec3f(-side*0.044,0.91*w,0.0);
                h = gum(h,eye,ray,crown,vec3f(0.89*w,0.41*w,0.86*w),sherbet(seed+334.0),1.0);
                h = gum(h,eye,ray,crown+vec3f(0.032*side,0.043,0.0),vec3f(w*0.51),tint,1.0);
                if (pitch>0.49) {
                    h = gum(h,eye,ray,center+vec3f(0.029*side,-0.144,0.0),vec3f(0.026,0.173,0.032),top,1.0);
                }
            }
            var height: f32 = (1.367-eye.y)*ray.z-(z-eye.z)*ray.y;
            if (abs(across)<0.813 && abs(height)<1.222 && high.y>0.299 && low.y<2.478) {
                for (var m: i32 = 0; m < 5; m++) {
                    var mark: f32 = seed+f32(m)*17.0;
                    var liftBase: f32 = 0.599+1.553*dice(mark+113.0);
                    var z0: f32 = z+0.49*sin(mark);
                    if (abs((liftBase-eye.y)*ray.z-(z0-eye.z)*ray.y)>0.301) { continue; }
                    var lift: f32 = liftBase+0.059*sin(t+mark*0.4);
                    var x: f32 = side*(0.074+0.557*dice(mark+32.0));
                    var r: f32 = 0.056+0.183*dice(mark+9.0);
                    var c: vec3f = vec3f(x,lift,z0);
                    h = lozenge(h,eye,ray,c,r,mark,t);
                    if (m<2) {
                        var drop: vec3f = c+vec3f(0.058*side,0.075,0.082);
                        h = gum(h,eye,ray,drop,vec3f(0.016+0.037*dice(mark+141.0)),sherbet(mark+191.0),1.0);
                    }
                }
            }
            if (low.y>0.203) { continue; }
            var x: f32 = side*(0.199+0.29*dice(seed+17.0));
            var r: f32 = 0.082+0.069*dice(seed+21.0);
            var pos: vec3f = vec3f(x,0.074*r,z);
            var hue: vec3f = jelly(dice(seed+43.0));
            if (key == 10.0) {
                pos.x = side*0.192;
                r = 0.146;
                hue = mix(vec3f(0.919,0.084,0.624),vec3f(1.0,0.63,0.004),f32(k));
            }
            if (key == 9.0 && k == 0) { pos.x = -0.126; hue = vec3f(1.0,0.622,0.042); }
            h = gum(h,eye,ray,pos,vec3f(1.14,1.117-0.46*squash,1.0)*r,hue,8.0);
        }
    }
    return h;
}

fn confit(h: Hit, ray: vec3f) -> vec3f {
    var amber: vec3f = vec3f(0.982,0.387,0.526);
    var fog: vec3f = mix(amber,vec3f(0.871,0.236,0.574),smoothstep(0.0,0.46,ray.y));
    if (h.material < 0.5) { return fog; }
    var col: vec3f = h.tint;
    if (h.material!=8.0 && h.material!=5.0) {
        col = enamel(h,ray,0.389);
    }
    if (h.material==10.0) {
        var r: vec3f = reflect(ray,h.normal);
        var mottle: f32 = grain(h.local.xy*7.0+vec2f(13.0*grain(3.0*r.xy)));
        col = mix(col,vec3f(0.728,0.11,0.392),0.211)+0.222*mottle*vec3f(0.71,0.563,0.613);
    }
    if (h.material==2.0 || h.material==3.0) {
        col = 0.66*col + 0.27*h.tint + vec3f(0.093,0.047,0.101);
        var bearing: f32 = atan2(h.local.x,h.local.z+0.000001)/TAU;
        var p: vec2f = vec2f(bearing*2.0,h.local.y);
        var light: vec2f = vec2f(fract(17.0*bearing)-0.5,fract(1.877*p.y)-0.5);
        col += vec3f(0.96,0.547,0.196)*stripe(length(light),0.036);
        col = mix(col,gild(col,p,21.0),0.699);
        var frill: f32 = 0.262+0.091*sin(12.0*TAU*bearing);
        col += vec3f(0.34,0.188,0.218)*stripe(frill-p.y,0.009);
        col += vec3f(0.179,0.076,0.117)*stripe(frill-p.y+0.071,0.022);
    }
    if (h.material == 8.0 || h.material == 5.0) {
        var n: vec3f = h.normal;
        var r: vec3f = reflect(ray,n);
        col = glaze(h.tint,n,ray,normalize(vec3f(-0.45,0.881,0.26)));
        col += vec3f(0.657,0.749,0.78)*gloss*smoothstep(0.892,0.982,r.y-r.x*0.538);
        col += vec3f(0.15,0.28,0.363)*smoothstep(0.74,1.0,r.x);
        if (h.material==8.0) {
            var d: vec2f = h.local.xy-vec2f(-0.42,0.218);
            var pip: f32 = length(vec2f(max(abs(d.x)-0.067,0.0),d.y));
            col = mix(col,vec3f(0.455,0.058,0.112),1.0-smoothstep(0.04,0.055,pip));
        }
    }
    if (h.material==1.0 || h.material==4.0 || h.material==8.0 || h.material==5.0) {
        col = polished(col,h,ray);
        var uv: vec2f = h.local.xy+vec2f(0.45*h.local.z);
        var fleck: f32 = grain(uv*5.0);
        col += vec3f(0.932,0.545,0.224)*dust(10.0*uv,0.196)*smoothstep(0.16,0.81,fleck);
        col *= vec3f(0.916,0.897,0.904)+0.143*fleck*vec3f(1.0);
    }
    var excess: vec3f = max(vec3f(0.0),col-vec3f(0.752));
    col = min(col,vec3f(0.752))+excess/(vec3f(1.0)+excess*3.037);
    var beam: f32 = length(vec2f(ray.x-0.064,ray.y-0.183));
    col += vec3f(0.276,0.23,0.248)/(1.0+119.0*beam*beam);
    col = mix(col,vec3f(0.701,0.275,0.513),0.084);
    fog += vec3f(0.26,0.167,0.197)*smoothstep(0.137,0.55,ray.y);
    return mix(col,fog,0.43*smoothstep(0.53,5.8,h.depth)+0.57*smoothstep(5.4,16.0,h.depth));
}

fn sceneColor(offset: vec3f, p: vec2f, t: f32) -> vec3f {
    var eye: vec3f = vec3f(0.0,0.325,0.0)+offset*0.48;
    if (drift>0.0) { eye.z -= 12.0*blockLength()*t/TAU; }
    var ray: vec3f = rig(normalize(vec3f((p+vec2f(0.0,0.221))*(viewTanHalfFov/0.57735026919),-1.229)));
    var depth: f32 = 20.0;
    if (ray.y < -0.0001 && eye.y > 0.0) {
        depth = -eye.y/ray.y;
    }
    // Share the geometry traversal between the eye ray and the reflected ray.
    var origin: vec3f = eye;
    var direction: vec3f = ray;
    var ripple: f32 = 0.0;
    var passes: i32 = 1;
    var closest: Hit = Hit(19.0,vec3f(0.0),vec3f(0.0),0.0,vec3f(0.0));
    for (var j: i32 = 0; j < passes; j++) {
        closest = orchard(origin,direction,t);
        if (j==0 && depth<closest.depth) {
            origin = eye+depth*ray;
            var a: f32 = origin.z*TAU/(12.0*blockLength());
            var wave: f32 = sin(23.0*origin.x+23.0*cos(a)+sin(t));
            ripple = grain(vec2f(origin.x*17.0,sin(a)*62.0+wave*0.33));
            direction = normalize(vec3f(ray.x+wave*ripples*0.012,-ray.y+ripples*0.033*(ripple-0.5),ray.z));
            passes = 2;
        }
    }
    var mirror: vec3f = confit(closest,direction);
    if (passes==1) { return mirror; }
    var point: vec3f = origin;
    var pool: vec3f = mix(vec3f(0.061,0.857,0.898),vec3f(1.0,0.35,0.627),smoothstep(-0.22,-0.031,ray.y));
    var p0: vec2f = point.xz/vec2f(1.0,blockLength());
    var line: f32 = abs(fract(p0.y)-0.5);
    var shadow: f32 = smoothstep(0.074,0.177,length(vec2f(abs(p0.x)-0.229,line*0.821)));
    var film: vec3f = mix(pool,mirror,0.24+0.253*gloss)+vec3f(0.17,0.116,0.109)*ripple;
    film *= 0.587+0.413*shadow;
    film += vec3f(0.229,0.091,0.067)*stripe(shadow-0.7,0.08);
    film += vec3f(0.438,0.247,0.116)*smoothstep(0.419,0.921,ripple)*stripe(point.x-0.136,0.124);
    return mix(film,vec3f(0.982,0.387,0.526),smoothstep(9.0,19.0,depth));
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
