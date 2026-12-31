@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(4) var<uniform> drift: f32;
@group(0) @binding(5) var<uniform> gloss: f32;
@group(0) @binding(6) var<uniform> balloons: f32;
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

fn avenue(eye: vec3f, ray: vec3f, t: f32) -> Hit {
    var h: Hit = Hit(18.0,vec3f(0.0),vec3f(0.0),0.0,vec3f(0.0));
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
    var dir: f32 = 2.0*step(0.0,ray.z)-1.0;
    var start: f32 = floor(eye.z/blockLength());
    var invZ: f32 = dir/max(0.00001,abs(ray.z));
    if (ray.y < -0.0001 && eye.y > 0.0) {
        h.depth = min(h.depth,-eye.y/ray.y+0.011);
    }
    for (var j: i32 = -1; j < 17; j++) {
        var rowIndex: f32 = start+f32(j)*dir;
        var z: f32 = (rowIndex+0.5)*blockLength();
        var block: f32 = district(rowIndex);
        var key: f32 = block*19.0;
        if (j>0 && abs(z-eye.z)>h.depth+1.4) { break; }
        var nearZ: f32 = max(0.0,(z-eye.z)*invZ-0.662*abs(invZ));
        var farZ: f32 = min(h.depth,(z-eye.z)*invZ+0.662*abs(invZ));
        if (farZ<nearZ) { continue; }
        var first: vec2f = eye.xy+ray.xy*nearZ;
        var last: vec2f = eye.xy+ray.xy*farZ;
        var low: vec2f = min(first,last);
        var high: vec2f = max(first,last);
        for (var k: i32 = 0; k < 2; k++) {
            var side: f32 = 2.0*f32(k)-1.0;
            var seed: f32 = key+412.0*side;
            var height: f32 = 0.89+2.47*dice(seed+1.0);
            var width: f32 = 0.4+0.43*dice(seed+3.0);
            var dist: f32 = 0.67+0.27*dice(seed+2.0);
            var tint: vec3f = mix(jelly(dice(seed)),vec3f(1.0,0.58,0.74),0.60);
            var sail: vec2f = (vec2f(side*(dist-0.071),0.0)-eye.xy)*ray.z-(z-eye.z)*ray.xy;
            if (max(side*low.x,side*high.x)>dist-0.506 && min(side*low.x,side*high.x)<3.451) {
                var stagger: f32 = dice(seed+96.0);
                var mid: f32 = 0.683+stagger*0.792;
                var bay: f32 = 0.27*(dice(seed+91.0)-0.5);
                var slope: f32 = 0.194+0.177*dice(seed+115.0);
                h = shop(h,eye,ray,inv,vec3f((dist+width)*side,height*0.5,z),vec3f(width,0.5*height,0.49),tint,seed);
                h = shop(h,eye,ray,inv,vec3f(2.47*side,height,z),vec3f(0.97,height,0.51),tint,seed+43.0);
                var tip: f32 = 3.1+1.37*dice(seed+6.0);
                h = shop(h,eye,ray,inv,vec3f(1.33*side,tip*0.5,z),vec3f(0.24,tip*0.5,0.31),mix(tint,vec3f(0.79,0.63,0.85),0.5),seed);
                h = shop(h,eye,ray,inv,vec3f(1.33*side,tip+0.22,z),vec3f(0.021,0.25,0.032),tint,seed);
                h = shop(h,eye,ray,inv,vec3f(side*(dist-0.035),0.133,z),vec3f(0.136,0.132,0.492),tint,seed);
                // A stepped upper silhouette, scalloped roof and staggered projecting bays.
                if (high.y>mid-0.47) {
                    var tower: vec3f = vec3f(side*(dist-0.046),mid,z+bay);
                    h = shop(h,eye,ray,inv,tower,vec3f(0.123,0.441,slope),tint,seed);
                    h = shop(h,eye,ray,inv,tower+vec3f(-side*0.032,0.341,0.0),vec3f(0.156,0.041,slope+0.064),tint,seed+19.0);
                    h = shop(h,eye,ray,inv,tower+vec3f(0.045*side,0.488,0.0),vec3f(0.119,0.17,slope*0.659),tint,seed+83.0);
                    h = gum(h,eye,ray,tower+vec3f(0.02*side,0.651,0.0),vec3f(0.182,0.102,slope*0.78),jelly(dice(seed+31.0)),1.0);
                }
                if (high.y>height-0.162 && low.y<height+0.413) {
                    h = gum(h,eye,ray,vec3f((dist+0.18)*side,height,z),vec3f(0.449,0.169+0.233*stagger,0.427),tint,1.0);
                }
                h = shop(h,eye,ray,inv,vec3f(side*(dist-0.141),0.217,z-bay),vec3f(0.123,0.239,slope*0.81),tint,seed+43.0);
                h = gum(h,eye,ray,vec3f((dist-0.149)*side,0.33+0.23*stagger,z-bay),vec3f(0.186,0.072,slope),jelly(dice(seed+5.0)),4.0);
                if (abs(sail.x)<0.668) {
                    var trim: f32 = 0.437+0.667*dice(seed+173.0);
                    var stall: vec3f = vec3f(side*(dist-0.114),trim,z-0.19);
                    var signColor: vec3f = jelly(dice(seed+176.0));
                    h = gum(h,eye,ray,stall,vec3f(0.232,0.069,0.247),signColor,4.0);
                    if (dice(seed+212.0)>0.363) {
                        var w: f32 = 0.081+0.062*dice(seed+329.0);
                        h = gum(h,eye,ray,stall+vec3f(-0.18*side,0.097,0.026),vec3f(w,0.049,0.033),signColor,5.0);
                    }
                    h = gum(h,eye,ray,stall+vec3f(-0.12*side,-0.066,0.097),vec3f(0.051),vec3f(0.97,0.366,0.049),1.0);
                    h = gum(h,eye,ray,vec3f(side*(dist-0.062),mid+0.054,z+bay),vec3f(0.216,0.073,slope),tint,4.0);
                }
                for (var m: i32 = 0; m < 4; m++) {
                    var f: f32 = f32(m);
                    if (abs(sail.x)>0.572 || abs(sail.y+(0.19+0.54*f)*ray.z)>0.609) { continue; }
                    var id: f32 = seed+f*23.0;
                    var radius: f32 = 0.062+0.143*dice(id+8.0);
                    var pos: vec3f = vec3f((dist-0.075)*side,0.19+0.54*f,z+0.45*dice(id+7.0)-0.24);
                    h = gum(h,eye,ray,pos,vec3f(radius,radius*(0.68+dice(id+1.0)),radius),jelly(dice(id+3.0)),1.0);
                    var grape: vec3f = pos+vec3f(-0.65*side,-0.74,0.42)*radius;
                    h = gum(h,eye,ray,grape,vec3f(0.543*radius),jelly(dice(id+12.0)),1.0);
                    h = gum(h,eye,ray,pos+vec3f(-side,0.53,0.15)*radius,vec3f(radius*0.32),jelly(dice(id+33.0)),1.0);
                }
            }
            var scale: f32 = 0.58+balloons*0.84;
            var size: f32 = (0.027+0.067*dice(seed+16.0))*scale;
            var lift: f32 = 1.11+2.29*dice(seed+71.0)+0.152*sin(t+seed);
            var x: f32 = -0.93+1.86*dice(seed+4.0)+0.047*sin(t+seed);
            var foil: vec3f = jelly(dice(seed+30.0));
            var stretch: f32 = 1.011+0.461*dice(seed+72.0);
            if (block==12.0) {
                x = 0.254*side-0.046+0.013*sin(t);
                lift = 1.114-0.121*side+0.052*sin(t);
                foil = mix(vec3f(1.0,0.416,0.067),vec3f(0.012,0.741,0.805),f32(k));
                size = (0.099-0.037*side)*scale;
            } else if (block==11.0) {
                x = 0.173*side+0.101+0.043*sin(t);
                lift = 1.519+0.062*side+0.034*sin(t+seed);
                size = (0.072-0.007*side)*scale;
                foil = mix(vec3f(1.0,0.483,0.114),vec3f(0.957,0.043,0.512),f32(k));
                stretch = 1.351+0.473*side;
            }
            for (var l: i32 = 0; l < 4; l++) {
                var beadSeed: f32 = seed+13.0*f32(l);
                var bead: vec3f = vec3f(0.68*sin(beadSeed),0.16+2.88*dice(beadSeed+1.0)+0.072*sin(t+beadSeed),z+0.213);
                var r: f32 = 0.012+0.042*dice(beadSeed+15.0);
                if (abs(ray.x*(bead.z-eye.z)-ray.z*(bead.x-eye.x))>r) { continue; }
                h = gum(h,eye,ray,bead,vec3f(r,r*1.17,r),jelly(dice(beadSeed+20.0)),1.0);
            }
            if (abs(ray.x*(z-eye.z)-ray.z*(x-eye.x)) < size*1.21) {
                var bottom: f32 = lift-size*stretch;
                h = gum(h,eye,ray,vec3f(x,bottom,z),vec3f(0.14,0.13,0.14)*size,foil,1.0);
                h = gum(h,eye,ray,vec3f(x,bottom-0.142,z),vec3f(0.0016,0.156,0.0016),vec3f(0.91,0.63,0.75),1.0);
                h = gum(h,eye,ray,vec3f(x,lift,z),vec3f(size,size*stretch,size),foil,2.0);
            }
            if (low.y>0.226) { continue; }
            var radius: f32 = 0.034+0.103*dice(seed+19.0);
            if (district(rowIndex) == 12.0) { radius = 0.129+0.014*side; }
            if (district(rowIndex) == 11.0) { radius = 0.097-0.015*side; }
            var xp: f32 = side*(0.12+0.46*dice(seed+14.0));
            if (district(rowIndex) == 12.0) { xp = side*0.247; }
            if (district(rowIndex) == 11.0) { xp = side*0.157-0.051; }
            var candy: vec3f = jelly(dice(seed+23.0));
            if (block==11.0) { candy = mix(vec3f(0.966,0.497,0.599),vec3f(0.522,0.311,0.763),f32(k)); }
            if (dice(seed+18.0)<0.70 || district(rowIndex)>=11.0) {
                h = gum(h,eye,ray,vec3f(xp,0.52*radius,z),vec3f(1.24,0.82,1.06)*radius,candy,1.0);
            }
        }
    }
    return h;
}

fn avenueLight(h: Hit, ray: vec3f) -> vec3f {
    var sky: vec3f = mix(vec3f(1.0,0.57,0.75),vec3f(0.13,0.79,0.919),smoothstep(0.06,0.28,ray.y));
    sky = mix(sky,vec3f(0.15,0.19,0.41),smoothstep(0.27,0.6,ray.y));
    var fog: vec3f = mix(vec3f(0.94,0.46,0.68),sky,smoothstep(0.03,0.38,ray.y));
    var daze: f32 = 1.0/(1.0+167.0*dot(ray.xy-vec2f(0.026,0.159),ray.xy-vec2f(0.026,0.159)));
    var haze: vec3f = vec3f(0.211,0.256,0.237)*daze;
    if (h.material < 0.5) {
        var u: f32 = ray.x*82.0;
        var roof: f32 = 0.055+0.231*dice(floor(u)+2.0);
        var towers: f32 = (1.0-smoothstep(roof,roof+0.01,ray.y))*smoothstep(-0.02,0.06,ray.y);
        fog = mix(fog,vec3f(0.416,0.279,0.599),towers*0.421);
        fog += vec3f(0.26,0.121,0.119)*towers*stripe(abs(fract(u)-0.5)-0.26,0.019);
        var stacks: f32 = 0.071+0.116*dice(floor(u*0.46)+59.0);
        var detail: f32 = stripe(fract(u*0.46)-0.41,0.159)*smoothstep(0.0,0.053,ray.y)*(1.0-smoothstep(stacks,stacks+0.019,ray.y));
        fog = mix(fog,vec3f(0.332,0.539,0.752),0.69*detail);
        fog += vec3f(0.211,0.148,0.174)*stripe(fract(53.0*ray.y)-0.421,0.067)*detail;
        return fog+haze+vec3f(0.141,0.101,0.087)*grain(ray.xy*25.0)*smoothstep(0.41,0.89,1.0-ray.y); }
    var sun: vec3f = normalize(vec3f(-0.52,0.73,-0.34));
    var col: vec3f = glaze(h.tint,h.normal,ray,sun);
    var r: vec3f = reflect(ray,h.normal);
    var film: f32 = smoothstep(0.79,0.97,r.z+0.34*r.y);
    col += vec3f(0.52,0.43,0.52)*film*gloss;
    col += vec3f(0.21,0.065,0.15)*smoothstep(0.11,0.61,-h.normal.y);
    if (h.material != 3.0) {
        col = polished(col,h,ray);
        var rim: f32 = 1.0+dot(h.normal,ray);
        col += vec3f(0.349,0.15,0.061)*rim*rim;
    }
    if (h.material == 2.0) {
        var e: vec2f = vec2f(abs(h.local.x)-0.43,h.local.y+0.09);
        var eyes: f32 = 1.0-smoothstep(0.082,0.102,length(e*vec2f(1.0,0.71)));
        col = mix(col,vec3f(0.121,0.047,0.216),eyes);
        col += vec3f(0.79)*max(0.0,1.0-46.0*length(e-vec2f(0.02,0.051)));
        col += vec3f(0.34,0.13,0.073)*stripe(h.local.y+0.361,0.008)*smoothstep(0.28,0.7,sin(41.0*h.local.x));
    }
    if (h.material==4.0) {
        var u: f32 = atan2(h.local.x,h.local.z+0.000001)/TAU;
        var scallop: f32 = sin(18.0*TAU*u);
        col = mix(col,vec3f(1.0,0.821,0.342),smoothstep(0.0,0.11,scallop)*0.342);
        col *= 0.814+0.16*abs(scallop);
        col += vec3f(0.34,0.221,0.142)*stripe(h.local.y+0.131,0.058);
    }
    if (h.material==5.0) {
        var q: vec2f = h.local.xy;
        var lamp: f32 = length(vec2f(max(abs(q.x)-0.55,0.0),q.y*0.59));
        col = mix(col,vec3f(0.106,0.283,0.361),0.632*stripe(lamp,0.312));
        col += vec3f(1.0,0.651,0.129)*stripe(lamp-0.341,0.029);
        col += vec3f(1.0,0.345,0.151)*stripe(abs(fract(q.x*3.6)-0.5),0.12)*stripe(lamp,0.151);
    }
    if (h.material==3.0) {
        var trim: f32 = dice(h.local.z+53.0);
        var cell: vec2f = vec2f(5.0,2.1+1.37*trim)*h.local.xy+vec2f(0.0,trim);
        var q: vec2f = abs(fract(cell)-vec2f(0.5));
        var pane: f32 = (1.0-smoothstep(0.23,0.29,q.x))*(1.0-smoothstep(0.27,0.36,q.y));
        var room: f32 = dice(floor(cell.x)+floor(cell.y)*71.0+h.local.z);
        var lamp: vec3f = mix(vec3f(0.55,0.31,0.66),vec3f(1.0,0.78,0.42),smoothstep(0.42,0.80,room));
        col = mix(h.tint*vec3f(0.95,0.90,0.96),lamp,pane);
        col *= 0.84+0.16*abs(h.normal.z)-0.20*max(0.0,-h.normal.y);
        col += vec3f(0.396,0.18,0.157)*stripe(q.y-0.45,0.018);
        col += vec3f(0.27,0.09,0.17)*stripe(q.x-0.46,0.026);
        if (abs(h.normal.y)>0.5) { col = h.tint*(0.92-0.24*max(0.0,-h.normal.y)); } else { col = gild(col,h.local.xy,h.local.z); }
        col *= vec3f(0.826,0.703,0.819)+vec3f(0.178,0.234,0.194)*smoothstep(-0.41,0.71,h.normal.x-0.48*h.normal.y);
        col += vec3f(0.258,0.136,0.113)*smoothstep(0.38,0.76,h.normal.y);
    }
    var halo: f32 = pow(max(0.0,dot(ray,normalize(vec3f(-0.023,0.141,-1.0)))),83.0);
    col += vec3f(0.21,0.083,0.105)*smoothstep(0.0,0.43,ray.y);
    return mix(col,fog,0.72*smoothstep(0.3,14.0,h.depth)+0.28*smoothstep(10.0,18.0,h.depth))+vec3f(0.177,0.134,0.078)*halo+0.326*haze;
}

fn sceneColor(offset: vec3f, p: vec2f, t: f32) -> vec3f {
    var eye: vec3f = vec3f(0.0,0.63,0.0)+0.57*offset;
    if (drift > 0.0) { eye.z -= 14.0*blockLength()*t/TAU; }
    var ray: vec3f = rig(normalize(vec3f((p+vec2f(0.0,0.086))*(viewTanHalfFov/0.57735026919),-1.1)));
    var h: Hit = avenue(eye,ray,t);
    var color: vec3f = avenueLight(h,ray);
    if (ray.y < -0.0001 && eye.y>0.0) {
        var ground: f32 = -eye.y/ray.y;
        if (ground < h.depth) {
            var pos: vec3f = eye+ray*ground;
            var z: f32 = district(pos.z/blockLength());
            var uv: vec2f = vec2f(pos.x,sin(z*TAU/14.0)*2.22);
            var wave: f32 = grain(uv*vec2f(9.0,76.0)+vec2f(0.0,sin(t)));
            var row: f32 = grain(uv*vec2f(2.4,16.0));
            var bounce: vec3f = normalize(vec3f(ray.x+ripples*(row-0.5)*0.089,-ray.y+ripples*(wave-0.5)*0.071,ray.z));
            var mirror: vec3f = avenueLight(avenue(pos,bounce,t),bounce);
            var rose: vec3f = mix(vec3f(0.091,0.044,0.326),vec3f(0.758,0.177,0.453),smoothstep(-0.33,-0.085,ray.y));
            color = mix(rose,mirror*vec3f(0.732,0.746,0.882),0.24+0.39*gloss);
            color += vec3f(0.629,0.271,0.208)*dust(uv*vec2f(15.0,31.0),0.206)*smoothstep(0.366,0.831,wave);
            color += vec3f(0.177,0.071,0.129)*smoothstep(0.49,0.951,wave)*smoothstep(0.0,0.76,0.76-abs(pos.x));
            var strip: f32 = smoothstep(0.21,0.24,abs(pos.x));
            color += vec3f(0.319,0.132,0.257)*(1.0-strip)*(0.27+wave)*gloss;
            color += vec3f(0.249,0.101,0.145)*stripe(abs(pos.x)-0.562,0.012);
        }
    }
    var bright: vec3f = max(vec3f(0.0),color-vec3f(0.758));
    return min(vec3f(0.758),color)+bright/(vec3f(1.0)+3.411*bright);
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
