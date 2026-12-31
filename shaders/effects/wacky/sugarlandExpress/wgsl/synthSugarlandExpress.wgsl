@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(4) var<uniform> drift: f32;
@group(0) @binding(5) var<uniform> gloss: f32;
@group(0) @binding(6) var<uniform> candy: f32;
@group(0) @binding(7) var<uniform> sunlight: f32;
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

fn sherbet(value: f32) -> vec3f {
    if (value < 0.18) { return vec3f(0.163,0.768,0.759); }
    if (value < 0.38) { return vec3f(1.0,0.609,0.074); }
    if (value < 0.59) { return vec3f(0.982,0.243,0.186); }
    if (value < 0.81) { return vec3f(0.919,0.361,0.478); }
    return vec3f(0.998,0.808,0.518);
}

fn bend(z: f32) -> f32 {
    var phaseZ: f32 = (z+5.5)*TAU/7.0;
    return 0.224*sin(phaseZ-0.104)-0.165*sin(phaseZ*2.0+0.007);
}

fn kingdom(eye: vec3f, ray: vec3f, t: f32) -> Hit {
    var h: Hit = Hit(18.0,vec3f(0.0),vec3f(0.0),0.0,vec3f(0.0));
    var start: f32 = floor(eye.z/blockLength());
    if (ray.y < -0.0001 && eye.y > 0.0) {
        h.depth = min(h.depth,-eye.y/ray.y+0.015);
    }
    // Project the largest possible side cluster onto the ray's two axial planes.
    var margin: vec2f = vec2f(0.331*abs(ray.z))+0.647*abs(ray.xy);
    var dir: f32 = 2.0*step(0.0,ray.z)-1.0;
    var invZ: f32 = dir/max(0.00001,abs(ray.z));
    var overhang: f32 = 0.934*abs(invZ);
    for (var j: i32 = -1; j < 19; j++) {
        var rowIndex: f32 = start+f32(j)*dir;
        var z: f32 = (rowIndex+0.5)*blockLength();
        if (j>0 && abs(z-eye.z)>h.depth+1.156) { break; }
        // Bound the visible portion of this row before walking either bank.
        var along: f32 = (z-eye.z)*invZ;
        var nearT: f32 = max(0.0,along-overhang);
        var farT: f32 = min(h.depth,along+overhang);
        if (nearT>farT) { continue; }
        var a: vec2f = eye.xy+ray.xy*nearT;
        var b0: vec2f = eye.xy+ray.xy*farT;
        var lower: vec2f = min(a,b0);
        var upper: vec2f = max(a,b0);
        var key: f32 = rowIndex-14.0*floor(rowIndex/14.0);
        var arc: f32 = bend(key+0.5);
        if ((key==9.0 || key==2.0) && upper.y>1.014 && lower.y<2.194 && lower.x<1.008 && upper.x> -1.008) {
            var side: f32 = 2.0*step(4.0,key)-1.0;
            var head: vec3f = vec3f(side*0.48,1.584+0.046*sin(t+key),z);
            h = gum(h,eye,ray,head,vec3f(0.522),vec3f(0.671,0.793,0.257),9.0);
            h = gum(h,eye,ray,head+vec3f(-0.149,0.265,0.383),vec3f(0.207,0.097,0.121),vec3f(1.0,0.139,0.251),1.0);
            var c: vec3f = head;
            var red: vec3f = vec3f(0.977,0.123,0.208);
            h = gum(h,eye,ray,c+vec3f(0.019,0.358,0.341),vec3f(0.167,0.117,0.101),red,1.0);
            h = gum(h,eye,ray,c+vec3f(0.099,0.403,0.263),vec3f(0.152,0.117,0.092),red,1.0);
            h = gum(h,eye,ray,c+vec3f(-0.265,0.213,0.332),vec3f(0.102,0.072,0.127),red,1.0);
            h = gum(h,eye,ray,c+vec3f(-0.336,0.154,0.311),vec3f(0.061,0.071,0.086),red,1.0);
            h = gum(h,eye,ray,c+vec3f(0.077,0.466,0.196),vec3f(0.095,0.091,0.089),vec3f(0.988,0.687,0.139),1.0);
        }
        if ((key==8.0 || key==1.0) && lower.y<0.331) {
            var gate: vec3f = vec3f(arc,0.054,z);
            h = gum(h,eye,ray,gate,vec3f(0.214,0.276,0.187),vec3f(0.894,0.573,0.21),10.0);
        }
        if ((key==8.0 || key==1.0) && upper.y>1.131 && lower.y<2.241) {
            var lolli: vec3f = vec3f(-0.279+0.088*sin(key+t),1.811+0.059*sin(t),z);
            h = gum(h,eye,ray,lolli,vec3f(0.293,0.301,0.197),vec3f(1.0,0.891,0.631),11.0);
            h = drum(h,eye,ray,lolli-vec3f(0.0,0.37,0.0),0.013,0.316,vec3f(1.0,0.764,0.384),1.0);
        }
        for (var k: i32 = 0; k < 2; k++) {
            var side: f32 = 2.0*f32(k)-1.0;
            var seed: f32 = key*73.0+side*911.0;
            var closestSide: f32 = min(side*lower.x,side*upper.x);
            var outerSide: f32 = max(side*lower.x,side*upper.x);
            if (upper.y>0.692 && lower.y<4.151 && lower.x<1.633 && upper.x> -1.633) {
                var pearl: vec3f = vec3f(1.377*sin(seed),1.038+2.763*dice(seed+81.0)+0.091*sin(t+seed),z);
                var radius: f32 = (0.026+0.161*dice(seed+45.0))*(0.6+0.72*candy);
                h = gum(h,eye,ray,pearl,vec3f(radius),sherbet(dice(seed+3.0)),12.0);
            }
            if (upper.y>1.492 && lower.y<3.513 && lower.x<1.788 && upper.x> -1.788) {
                for (var b: i32 = 0; b < 3; b++) {
                    var id: f32 = seed+f32(b)*21.0;
                    var mote: vec3f = vec3f(1.712*sin(11.78*id),1.701+1.661*dice(id+147.0)+0.074*sin(t+id),z+0.31);
                    var size: f32 = 0.018+0.051*dice(id+59.0);
                    h = gum(h,eye,ray,mote,vec3f(size),sherbet(dice(id+27.0)),1.0);
                }
            }
            if (lower.y<0.292 && closestSide<1.197 && outerSide> -0.275) {
                var low: vec3f = vec3f(arc+side*(0.413+0.153*dice(seed+132.0)),0.07,z);
                h = gum(h,eye,ray,low,vec3f(0.054+0.066*dice(seed+91.0)),sherbet(dice(seed+5.0)),1.0);
                var pin: vec3f = vec3f(side*(0.275+0.377*dice(seed+178.0)),0.041,z+0.228);
                var r0: f32 = 0.043+0.061*dice(seed+83.0);
                h = gum(h,eye,ray,pin,vec3f(r0),sherbet(dice(seed+91.0)),11.0);
                h = gum(h,eye,ray,pin+vec3f(0.046,0.066,0.0),vec3f(r0*0.51),sherbet(dice(seed+71.0)),1.0);
            }
            // Sugar pearls, glazed markers and striped posts line the bends.
            if (lower.y<0.231 && closestSide<0.905 && outerSide> -0.259) {
                var curb: f32 = bend(key+0.803)+side*(0.272+0.068*dice(seed+91.0));
                var marker: vec3f = vec3f(curb,0.031,z+0.303*blockLength());
                var v: vec3f = marker-eye;
                if (abs(v.x*ray.z-v.z*ray.x)<0.234 && abs(v.y*ray.z-v.z*ray.y)<0.256) {
                    var icing: vec3f = sherbet(dice(seed+124.0));
                    var gold: vec3f = vec3f(1.0,0.588,0.034);
                    h = gum(h,eye,ray,marker,vec3f(0.081,0.052,0.062),icing,11.0);
                    h = gum(h,eye,ray,marker+vec3f(-side*0.069,-0.016,0.068),vec3f(0.03),gold,1.0);
                    h = gum(h,eye,ray,marker+vec3f(-side*0.107,-0.006,-0.087),vec3f(0.028),sherbet(dice(seed+12.0)),1.0);
                    h = gum(h,eye,ray,marker+vec3f(side*0.084,0.016,-0.122),vec3f(0.067),icing,12.0);
                    if (dice(seed+31.0)>0.61) {
                        var post: vec3f = marker+vec3f(side*0.031,0.069,0.0);
                        h = drum(h,eye,ray,post,0.019,0.077,icing,14.0);
                        h = gum(h,eye,ray,post+vec3f(0.0,0.076,0.0),vec3f(0.049),gold,1.0);
                    }
                }
            }
            if (outerSide<0.176 || lower.y>2.825 || closestSide>3.596) { continue; }
            var height: f32 = 0.516+1.055*dice(seed+2.0);
            var x: f32 = side*max(0.848,side*arc*0.45+0.912+0.242*dice(seed+17.0));
            var green: vec3f = vec3f(0.124,0.682,0.626);
            var orange: vec3f = vec3f(0.971,0.38,0.136);
            if (outerSide>1.018) {
                h = gum(h,eye,ray,vec3f(side*1.996,0.0,z),vec3f(0.973,height,0.873),sherbet(dice(seed)),13.0);
                h = gum(h,eye,ray,vec3f(side*2.62,height+0.17,z),vec3f(0.966,1.071,0.928),sherbet(dice(seed+117.0)),13.0);
            }
            if (lower.y>1.55 || closestSide>1.896) { continue; }
            var milk: vec3f = sherbet(dice(seed+62.0));
            // Sloping banks are threaded with sugar clusters and rolled fruit pastilles.
            var ridge: f32 = dice(seed+493.0);
            var slopeTint: vec3f = mix(sherbet(dice(seed+723.0)),green,0.29*ridge);
            var cap: f32 = 0.387+0.762*dice(seed-133.0);
            if (outerSide>0.276 && lower.y<1.234) {
                var hill: vec3f = vec3f(side*(0.877+0.133*ridge),0.031,z);
                h = gum(h,eye,ray,hill,vec3f(0.428,cap,0.621),slopeTint,13.0);
                var toe: vec3f = vec3f(side*(0.498+0.066*ridge),0.053,z-0.123);
                h = gum(h,eye,ray,toe,vec3f(0.211,0.176*cap+0.061,0.438),milk,13.0);
                var fold: vec3f = vec3f(side*(0.621+0.115*ridge),0.278*cap+0.113,z-0.227);
                h = gum(h,eye,ray,fold,vec3f(0.219,0.237*cap+0.086,0.29),sherbet(dice(seed+257.0)),13.0);
                var rosette: vec3f = fold+vec3f(-side*0.151,cap*0.082,0.183);
                var wheel: f32 = 0.062+0.092*dice(seed+299.0);
                h = gum(h,eye,ray,rosette,vec3f(wheel,wheel,0.86*wheel),orange,11.0);
                h = gum(h,eye,ray,rosette+vec3f(-side*0.069,-0.086,wheel*0.721),vec3f(0.052),green,11.0);
            }
            if (closestSide<0.811 && lower.y<1.136 && ridge>0.572) {
                var roof: f32 = 0.109+0.23*dice(seed+117.0);
                var width: f32 = 0.083+0.069*dice(seed+211.0);
                var enamelTint: vec3f = mix(green,sherbet(dice(seed+224.0)),0.932*dice(seed+119.0));
                var kiosk: vec3f = vec3f(side*(0.445+0.173*dice(seed+118.0)),roof,z+0.372);
                h = turret(h,eye,ray,kiosk,width,roof+0.007,milk,enamelTint);
                h = gum(h,eye,ray,kiosk+vec3f(0.0,roof*0.79,0.0),vec3f(1.218,0.27,1.214)*width,orange,3.0);
                h = gum(h,eye,ray,kiosk+vec3f(0.0,roof+0.136,0.0),vec3f(0.034,0.067+0.11*dice(seed+33.0),0.043),milk,11.0);
            }
            if (closestSide<0.873 && lower.y<1.139 && ridge<=0.572) {
                var nest: vec3f = vec3f(side*(0.493+0.116*ridge),0.166+0.246*dice(seed+118.0),z+0.311);
                var plum: vec3f = sherbet(dice(seed+79.0));
                h = gum(h,eye,ray,nest,vec3f(0.17,0.192,0.233),plum,13.0);
                h = gum(h,eye,ray,nest+vec3f(-side*0.098,0.067,0.118),vec3f(0.102),milk,11.0);
                h = gum(h,eye,ray,nest+vec3f(-side*0.062,0.187,0.023),vec3f(0.118),plum,11.0);
                h = gum(h,eye,ray,nest+vec3f(0.016*side,0.371,0.015),vec3f(0.153),green,13.0);
                if (ridge<0.26) {
                    h = gum(h,eye,ray,nest+vec3f(-side*0.073,0.298,0.136),vec3f(0.071,0.112,0.074),milk,12.0);
                    h = gum(h,eye,ray,nest+vec3f(-side*0.053,0.447,0.13),vec3f(0.041),orange,1.0);
                } else {
                    h = gum(h,eye,ray,nest+vec3f(-side*0.081,0.327,0.152),vec3f(0.083),milk,11.0);
                }
                h = gum(h,eye,ray,nest+vec3f(0.024*side,0.504,0.048),vec3f(0.059),orange,1.0);
            }
            if (lower.y<0.39 && closestSide<0.549) {
                var shrub: vec3f = vec3f(0.402*side,0.073,z-0.298);
                var v: vec3f = shrub-eye;
                if (abs(v.x*ray.z-v.z*ray.x)<0.262 && abs(v.y*ray.z-v.z*ray.y)<0.29) {
                    h = gum(h,eye,ray,shrub,vec3f(0.142,0.105,0.174),milk,13.0);
                    for (var b: i32 = 0; b < 6; b++) {
                        var id: f32 = seed+13.0*f32(b);
                        var r: f32 = 0.024+0.041*dice(id+27.0);
                        var tuft: vec3f = shrub+vec3f(-side*0.118,0.124*dice(id+99.0),0.125*sin(id*11.92));
                        h = gum(h,eye,ray,tuft,vec3f(r),sherbet(dice(id+102.0)),1.0);
                    }
                }
            }
            if (outerSide>0.546 && dice(seed+32.0)>0.739) {
                var spire: vec3f = vec3f(x-side*0.073,0.481+0.053*(ridge-0.5),z);
                var crown: vec3f = spire+vec3f(0.0,0.451,0.0);
                h = gum(h,eye,ray,crown,vec3f(0.222,0.059,0.211),milk,12.0);
                h = turret(h,eye,ray,spire,0.167,0.511,green,orange);
                h = gum(h,eye,ray,spire+vec3f(0.0,0.627,0.0),vec3f(0.159,0.213,0.165),green,1.0);
            }
            var offset: vec2f = (vec2f(x,0.1)-eye.xy)*ray.z-(z-eye.z)*ray.xy;
            for (var m: i32 = 0; m < 9; m++) {
                var i: f32 = f32(m);
                var dist: vec2f = offset+vec2f(-side*(0.393-0.088*i),0.143*i)*ray.z;
                if (abs(dist.x)>margin.x || abs(dist.y)>margin.y) { continue; }
                var mark: f32 = i*33.0+seed;
                var r: f32 = (0.117+0.097*dice(mark+143.0))*(0.69+0.54*candy);
                var y: f32 = 0.1+0.143*i;
                var center: vec3f = vec3f(x-side*(0.393-0.088*i),y,z+0.308*cos(mark*1.81));
                var style: f32 = 13.0;
                if ((m==3 || m==8 || m==2 || m==6) && dice(mark+106.0)>0.31) { style = 11.0; }
                if (m==4) { style = 12.0; }
                var berry: vec3f = center+vec3f(-side*0.135,r*0.33,r*0.72);
                var ornament: f32 = 1.0+10.0*step(0.728,dice(mark+143.0));
                h = gum(h,eye,ray,berry,vec3f(0.39*r),sherbet(dice(mark+29.0)),ornament);
                h = gum(h,eye,ray,center,vec3f(r),sherbet(dice(mark+7.0)),style);
                h = gum(h,eye,ray,center+vec3f(-side*0.071,r*0.71,r*0.51),vec3f(0.54*r),sherbet(dice(mark+62.0)),1.0);
            }
        }
    }
    return h;
}

fn porcelain(q: vec2f) -> vec3f {
    var radius: f32 = length(q);
    var face: vec3f = mix(vec3f(1.0,0.769,0.474),vec3f(1.00,0.964,0.854),smoothstep(-0.56,0.17,q.y));
    var eye: vec2f = vec2f(abs(q.x)-0.357,q.y-0.061);
    var orbit: f32 = length(eye*vec2f(1.086,1.0));
    var cocoa: vec3f = mix(vec3f(0.457,0.178,0.025),vec3f(0.084,0.057,0.113),smoothstep(-0.298,-0.07,eye.y));
    face = mix(face,vec3f(0.952,0.966,0.992),stripe(orbit,0.322));
    face = mix(face,cocoa,stripe(orbit,0.269));
    face += vec3f(0.86,0.91,1.0)*stripe(length(eye-vec2f(-0.095,0.117)),0.073);
    face += vec3f(0.876,0.431,0.213)*stripe(length(eye-vec2f(0.142,-0.167)),0.017);
    face = mix(face,vec3f(0.97,0.213,0.145),stripe(length(q+vec2f(0.0,0.06)),0.048));
    var lip: f32 = length((q+vec2f(0.0,0.361))*vec2f(1.32,1.0));
    face = mix(face,mix(vec3f(0.947,0.206,0.236),vec3f(0.28,0.016,0.035),smoothstep(-0.467,-0.356,q.y)),stripe(lip,0.119));
    face = mix(face,vec3f(1.0,0.372,0.196),stripe(length(vec2f(abs(q.x)-0.457,q.y+0.371)),0.103)*0.78);
    face = mix(face,vec3f(0.671,0.825,0.206),smoothstep(0.728,0.793,radius));
    var bang: f32 = length(vec2f(q.x*0.64,q.y-0.633-0.344*sin(2.86*q.x+0.16)));
    return mix(face,vec3f(1.0,0.163,0.224),stripe(bang,0.231));
}

fn confection(h: Hit, ray: vec3f) -> vec3f {
    var q: vec2f = h.local.xy;
    var tint: vec3f = h.tint;
    if (h.material == 9.0) {
        tint = porcelain(q);
    } else if (h.material == 10.0) {
        var arch: f32 = length(vec2f(q.x,max(0.0,q.y-0.161)));
        tint = sherbet(fract(arch*2.65));
        tint *= 0.87+0.24*sin(89.0*arch);
        tint = mix(vec3f(0.162,0.071,0.047),tint,smoothstep(0.31,0.34,arch));
    } else if (h.material == 11.0) {
        var face: vec2f = vec2f(q.x*0.902+h.local.z*0.431,q.y);
        var coil: f32 = length(face)*3.44+atan2(face.y,face.x+0.000001)/TAU;
        tint = mix(tint,sherbet(fract(coil)),0.69);
        var band: f32 = sin(coil*TAU*2.0);
        tint *= 0.619+0.573*smoothstep(-0.909,0.431,band);
        tint += vec3f(0.661,0.491,0.278)*smoothstep(0.782,0.979,band);
    } else if (h.material == 12.0) {
        var u: f32 = atan2(q.x,h.local.z+0.000001)/TAU;
        tint = mix(tint,sherbet(fract(u*3.0+q.y*0.381)),0.75);
    } else if (h.material == 13.0) {
        // Rounded grains and crystal facets follow the slope of each mound.
        var slope: vec2f = vec2f(atan2(q.x,h.local.z+0.000001)*0.146,h.local.y*0.261);
        var grid: vec2f = 64.0*slope;
        grid.x += 0.5*fract(floor(grid.y)*0.5);
        var seed: f32 = floor(grid.x)+173.0*floor(grid.y);
        var pip: vec2f = fract(grid)-vec2f(0.5)+0.156*vec2f(dice(seed),dice(seed+3.0));
        var radius: f32 = 0.157+0.311*dice(seed+11.0);
        var shape: f32 = 1.0-smoothstep(radius-0.117,radius,length(pip));
        var spark: f32 = stripe(length(pip-vec2f(-0.108,0.164)),0.077)*shape;
        var shell: f32 = grain(32.0*slope);
        tint = mix(tint,sherbet(dice(seed+9.0)),0.31*shape);
        tint *= 0.429+0.351*shell+shape*(0.361+0.797*pip.y);
        tint += vec3f(0.688,0.523,0.314)*(spark+0.379*smoothstep(0.743,0.937,shell));
    } else if (h.material==14.0) {
        var twist: f32 = q.y*TAU*1.89+2.0*atan2(q.x,h.local.z+0.000001);
        tint = mix(vec3f(0.971,0.299,0.195),vec3f(0.997,0.932,0.718),smoothstep(-0.11,0.072,sin(twist)));
    } else if (h.material>1.5) {
        var theta: f32 = atan2(h.local.x,h.local.z+0.000001)/TAU;
        var scroll: vec2f = vec2f(2.29*theta,h.local.y);
        var cake: vec3f = enamel(h,ray,0.527);
        cake = gild(cake,scroll,8.0);
        cake += vec3f(0.721,0.391,0.159)*stripe(abs(h.local.y)-0.83,0.011);
        cake += vec3f(0.513,0.378,0.167)*smoothstep(0.12,0.98,h.normal.y);
        return cake;
    }
    var sun: vec3f = normalize(vec3f(-0.64,0.734,0.48));
    var col: vec3f = glaze(tint,h.normal,ray,sun);
    col *= vec3f(0.899,0.796,0.684);
    if (h.material != 9.0 && h.material != 10.0) { col = polished(col,h,ray); }
    var uv: vec2f = h.local.xy+0.17*h.local.zy;
    var grainLight: f32 = grain(uv*8.0);
    col += vec3f(0.718,0.534,0.319)*dust(uv*12.0,0.196)*(0.271+0.72*grainLight);
    col *= mix(vec3f(0.613,0.427,0.521),vec3f(1.0),smoothstep(-0.774,0.127,h.normal.y));
    var edge: f32 = 1.0-clamp(dot(-ray,h.normal),0.0,1.0);
    col += vec3f(1.0,0.782,0.287)*sunlight*smoothstep(0.428,0.941,edge)*0.604;
    col += vec3f(0.731,0.413,0.146)*sunlight*pow(max(edge,0.0),4.0);
    if (h.material==9.0) {
        var gleam: f32 = smoothstep(0.33,0.979,h.normal.y-0.256*h.normal.x);
        col += vec3f(0.228,0.163,0.091)*gleam;
        var eye: vec2f = vec2f(abs(q.x)-0.357,q.y-0.061);
        var iris: f32 = length(eye*vec2f(1.086,1.0));
        col += vec3f(0.461,0.31,0.167)*stripe(iris-0.241,0.009)*smoothstep(-0.04,0.183,-eye.y);
        col += vec3f(0.106,0.097,0.081)*stripe(iris-0.351,0.024);
    }
    return col;
}

fn railway(base: vec3f, route: f32, pitch: f32, gauge: f32, footprint: f32) -> vec3f {
    // Broad cross-ties with a rounded rose edging and a shadow on the tiles.
    var width: f32 = gauge+0.042;
    var edge: vec2f = vec2f(abs(route)-width,abs(fract(pitch)-0.5)*0.20-0.042);
    var shade: vec2f = vec2f(abs(route+0.017)-width,abs(fract(pitch-0.091)-0.5)*0.20-0.042);
    var shadow: f32 = max(shade.x,shade.y);
    var plank: f32 = length(max(vec2f(0.0),edge+vec2f(0.014)))-0.014;
    var feather: f32 = clamp(footprint*0.098,0.003,0.026);
    var tie: f32 = 1.0-smoothstep(-feather,feather,plank);
    var col: vec3f = base*mix(vec3f(0.489,0.393,0.564),vec3f(1.0),smoothstep(-0.014,0.021,shadow));
    var rose: vec3f = mix(vec3f(0.638,0.193,0.355),vec3f(1.0,0.562,0.663),1.0-smoothstep(-0.016,-0.002,plank));
    rose += vec3f(0.613,0.421,0.376)*(1.0-smoothstep(0.08,0.25,footprint))*smoothstep(0.001,0.012,0.018-abs(fract(pitch)*0.2-0.072));
    col = mix(col,rose,tie);
    // Below the sampling limit integrate the sleeper and its shadow over a period.
    var shadowBand: f32 = 1.0-smoothstep(-0.014,0.021,shade.x);
    var tieBand: f32 = 1.0-smoothstep(-0.008,0.008,edge.x);
    var under: vec3f = base*mix(vec3f(1.0),vec3f(0.489,0.393,0.564),0.42*shadowBand);
    var meanTie: vec3f = mix(under,vec3f(1.015,0.587,0.675),0.42*tieBand);
    col = mix(col,meanTie,smoothstep(0.12,0.43,footprint));
    // Each vanilla rail has a shaded foot, a round crown and a narrow glossy ridge.
    var side: f32 = abs(route)-gauge;
    var depth: f32 = abs(abs(route+0.019)-gauge);
    col *= mix(vec3f(0.391,0.304,0.486),vec3f(1.0),smoothstep(0.019,0.052,depth));
    var rail: f32 = 1.0-smoothstep(0.020,0.026,abs(side));
    var crown: f32 = sqrt(max(0.0,1.0-side*side*1836.0));
    var cream: vec3f = mix(vec3f(0.627,0.34,0.351),vec3f(1.0,0.956,0.784),smoothstep(0.09,0.891,crown));
    cream += gloss*vec3f(0.613,0.582,0.527)*(1.0-smoothstep(0.002,0.008,abs(side*sign(route)-0.007)));
    return mix(col,cream,rail);
}

fn track(p: vec2f, footprint: f32) -> vec3f {
    var z: f32 = (fract(p.y/(14.0*blockLength())+0.5)-0.5)*14.0;
    var phaseZ: f32 = (z+5.5)*TAU/7.0;
    // A single ribbon follows the valley and meets the middle of each tunnel.
    var center: f32 = 0.41*bend(z)+0.59*bend(-5.5)+0.042*sin(phaseZ)-0.021*sin(2.0*phaseZ);
    var slope: f32 = (0.41*(0.224*cos(phaseZ-0.104)-0.33*cos(phaseZ*2.0+0.007))+0.042*(cos(phaseZ)-cos(phaseZ*2.0)))*TAU/7.0;
    var route: f32 = (p.x-center)*inverseSqrt(1.0+slope*slope);
    var gauge: f32 = 0.094-0.047*smoothstep(0.764,0.984,cos(phaseZ));
    // Staggered pastel tiles transition to mint along the distant approach.
    var lane: f32 = 3.0*z+1.31*p.x;
    var row: f32 = floor(lane);
    var id: f32 = row-6.0*floor(row/6.0);
    var tint: vec3f = vec3f(0.191,0.811,0.823);
    if (id==1.0) { tint = vec3f(0.999,0.726,0.261); }
    if (id==2.0) { tint = vec3f(0.993,0.439,0.547); }
    if (id==3.0) { tint = vec3f(0.442,0.878,0.787); }
    if (id==4.0) { tint = vec3f(0.996,0.663,0.624); }
    if (id==5.0) { tint = vec3f(0.962,0.872,0.493); }
    var tile: vec2f = fract(vec2f(p.x*1.53+fract(0.5*row),lane));
    var border: f32 = min(min(tile.x,1.0-tile.x),min(tile.y,1.0-tile.y));
    var glazeColor: vec3f = mix(tint,vec3f(1.0,0.949,0.935),0.123);
    glazeColor *= 0.638+0.362*smoothstep(0.0,0.036,border);
    glazeColor += vec3f(0.424,0.357,0.245)*(1.0-smoothstep(0.0,0.031,abs(tile.y-0.034)));
    var col: vec3f = mix(glazeColor,vec3f(0.169,0.897,0.833),0.963*smoothstep(-0.419,0.646,cos(phaseZ)));
    col *= 0.787+0.202*smoothstep(-0.93,1.0,cos(phaseZ*6.0-2.0*p.x));
    var sugar: vec2f = vec2f(p.x,2.74*sin(phaseZ)+0.79*cos(phaseZ*2.0));
    col += vec3f(0.655,0.449,0.261)*dust(31.0*sugar,0.364)*smoothstep(0.13,0.392,abs(p.x));
    var glass: f32 = smoothstep(0.63,0.967,grain(sugar*vec2f(8.0,26.0)));
    col += vec3f(0.362,0.242,0.179)*gloss*glass;
    col += vec3f(0.154,0.127,0.103)*sunlight*smoothstep(0.0,0.41,0.436-abs(p.x));
    col = railway(col,route,5.0*(z+route*slope),gauge,footprint);
    var shade: vec2f = vec2f(abs(p.x)-0.507,fract(z-0.372)-0.5);
    col *= 0.64+0.36*smoothstep(0.077,0.244,length(shade));
    return col;
}

fn exposure(color: vec3f) -> vec3f {
    var bright: vec3f = max(vec3f(0.0),color-vec3f(0.72));
    return min(vec3f(0.72),color)+bright/(vec3f(1.0)+bright*2.79);
}

fn sceneColor(offset: vec3f, p: vec2f, t: f32) -> vec3f {
    var eye: vec3f = vec3f(0.0,0.56,0.0)+offset*0.51;
    if (drift>0.0) { eye.z -= 14.0*blockLength()*t/TAU; }
    var ray: vec3f = rig(normalize(vec3f((p+vec2f(0.0,0.043))*(viewTanHalfFov/0.57735026919),-1.051)));
    var h: Hit = kingdom(eye,ray,t);
    var halo: f32 = length(ray.xy-vec2f(0.012,0.105));
    var sky: vec3f = mix(vec3f(1.0,0.904,0.743),vec3f(0.208,0.443,0.579),smoothstep(-0.045,0.492,ray.y));
    var sun: vec3f = vec3f(1.0,0.761,0.402)*sunlight/(1.0+halo*halo*178.0);
    var wind: vec2f = ray.xy*vec2f(8.3,14.42)+vec2f(sin(t),0.031*cos(t));
    var cloud: f32 = grain(wind)+0.51*grain(wind*2.09);
    sky += sun*0.62+vec3f(0.264,0.224,0.174)*smoothstep(0.71,1.321,cloud);
    sky = exposure(sky);
    if (ray.y < -0.0001 && eye.y > 0.0) {
        var depth: f32 = -eye.y/ray.y;
        if (depth < h.depth) {
            var point: vec3f = eye+depth*ray;
            // Convert the projected footprint on the ground to tie periods.
            var pixel: f32 = depth*viewTanHalfFov/(0.57735026919*1.051*zoom*fullResolution.y);
            var footprint: f32 = 5.0*pixel/(-ray.y*blockLength());
            return mix(exposure(track(point.xz,footprint)),sky,smoothstep(3.11,15.0,depth));
        }
    }
    if (h.material < 0.5) { return sky; }
    var point: vec3f = eye+h.depth*ray;
    var warmRim: f32 = 1.0-clamp(-dot(h.normal,ray),0.0,1.0);
    var city: vec3f = confection(h,ray)*(0.618+0.382*smoothstep(0.0,0.096,point.y));
    var backlight: f32 = smoothstep(-0.46,0.81,h.normal.y-sign(point.x)*h.normal.x*0.68);
    var bounce: vec3f = vec3f(0.254,0.156,0.072)*sunlight*backlight*(0.384+warmRim);
    var color: vec3f = exposure(city+(0.47+0.62*warmRim)*sun+bounce);
    return mix(color,sky,0.38*smoothstep(0.91,12.0,h.depth)+0.62*smoothstep(10.0,17.0,h.depth));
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
