@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> stride: f32;
@group(0) @binding(3) var<uniform> bounce: f32;
@group(0) @binding(4) var<uniform> gaze: f32;
@group(0) @binding(5) var<uniform> neon: f32;
@group(0) @binding(6) var<uniform> gloss: f32;
@group(0) @binding(7) var<uniform> alpha: f32;
@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(10) var inputTex: texture_2d<f32>;

var<private> eye: vec3f;
var<private> ray: vec3f;
var<private> primary: vec3f;
var<private> n: vec3f;
var<private> dye: vec3f;
var<private> uvw: vec3f;
var<private> finish: f32;
var<private> ww_phase: f32;
var<private> advance: f32;
var<private> depth: f32;
var<private> contact: f32;
var<private> sparkle: f32;

fn hash(key: u32) -> f32 {
    var k = key;
    k = (k^(k>>16u))*2246822519u;
    k = (k^(k>>13u))*3266489917u;
    return f32(k>>8u)/16777216.0;
}

fn cellValue(id: f32) -> f32 {
    return hash(u32(i32(floor(id*64.0+0.3))));
}

fn palette(value: f32) -> vec3f {
    var q: f32 = fract(value);
    if (q<0.13) { return vec3f(0.032,0.61,1.0); }
    if (q<0.24) { return vec3f(0.24,0.17,0.86); }
    if (q<0.40) { return vec3f(0.99,0.17,0.54); }
    if (q<0.52) { return vec3f(1.0,0.48,0.77); }
    if (q<0.66) { return vec3f(1.0,0.71,0.04); }
    if (q<0.77) { return vec3f(0.02,0.91,0.76); }
    if (q<0.89) { return vec3f(1.0,0.28,0.14); }
    return vec3f(1.0,0.86,0.87);
}

fn ribbon(a: f32) -> vec3f {
    var x: f32 = fract(a)*6.0;
    return clamp(abs(fract(vec3f(x/6.0)+vec3f(0.0,0.666667,0.333333))*6.0-vec3f(3.0))-vec3f(1.0),vec3f(0.0),vec3f(1.0))*0.91+vec3f(0.09);
}

fn visible(p: vec3f,radius: f32) -> bool {
    var v: vec3f = p-eye;
    var t: f32 = clamp(dot(ray,v),0.0,depth);
    var d: vec3f = v-ray*t;
    return dot(d,d)<radius*radius;
}

fn ball(p: vec3f,radius: f32,paint: vec3f,kind: f32) {
    var v: vec3f = p-eye;
    var t: f32 = dot(v,ray);
    // Measure the line's distance before subtracting the larger depth terms.
    var lateral: vec3f = cross(v,ray);
    var h: f32 = radius*radius-dot(lateral,lateral);
    if (h>0.0 && t>radius && t-radius<depth) {
        var s: f32 = t-sqrt(h);
        if (s<depth) {
            depth = s;
            n = normalize(cross(lateral,ray)-ray*sqrt(h));
            uvw = n;
            dye = paint;
            finish = kind;
        }
    }
}

fn oval(p: vec3f,axes: vec3f,paint: vec3f,kind: f32) {
    var d: vec3f = ray/axes;
    var c: vec3f = (p-eye)/axes;
    var a: f32 = 1.0/length(d);
    var unitRay: vec3f = d*a;
    var t: f32 = dot(c,unitRay);
    var lateral: vec3f = cross(c,unitRay);
    var h: f32 = 1.0-dot(lateral,lateral);
    if (h>0.0) {
        var s: f32 = (t-sqrt(h))*a;
        if (s>0.0001 && s<depth) {
            depth = s;
            uvw = cross(lateral,unitRay)-unitRay*sqrt(h);
            n = normalize(uvw/axes);
            dye = paint;
            finish = kind;
        }
    }
}

fn pillar(bottom: vec3f,height: f32,radius: f32,paint: vec3f) {
    var t: f32 = dot(bottom.xz-eye.xz,ray.xz)/max(0.00001,dot(ray.xz,ray.xz));
    var p: vec3f = bottom;
    p.y += clamp(eye.y+t*ray.y-bottom.y,0.0,height);
    ball(p,radius,paint,0.0);
}

// A dark iris carries a broad window reflection and a pin light.
fn eyes(p: vec2f,iris: vec3f) -> vec3f {
    var r: f32 = length(p);
    var c: vec3f = vec3f(0.029,0.012,0.037)+iris*(0.27+0.39*max(0.0,-p.y))*smoothstep(0.61,0.74,r)*(1.0-smoothstep(0.86,1.0,r));
    c += vec3f(0.141,0.077,0.131)*smoothstep(0.09,0.82,p.y);
    c += vec3f(2.1,2.06,2.0)*(1.0-smoothstep(0.211,0.297,length(p-vec2f(0.353,0.417))));
    c += vec3f(0.79,0.766,0.76)*(1.0-smoothstep(0.073,0.137,length(p-vec2f(-0.23,-0.571))));
    return c;
}

fn windowGlint(x: f32) -> f32 {
    var a: f32 = x*x;
    var b: f32 = a*a;
    var c: f32 = b*b;
    var d: f32 = c*c;
    return d*d;
}
fn plastic(pigment: vec3f,ww_normal: vec3f,key: vec3f,sparklePower: f32) -> vec3f {
    var d: f32 = dot(ww_normal,key);
    var r: vec3f = reflect(ray,ww_normal);
    var edge: f32 = 1.0-clamp(-dot(ww_normal,ray),0.0,1.0);
    var rim: f32 = edge*edge*edge;
    var c: vec3f = pigment*(vec3f(0.452,0.26,0.578)+vec3f(0.683,0.892,0.551)*smoothstep(-0.66,0.85,d));
    c += vec3f(0.17,0.03,0.08)*max(0.0,-ww_normal.y);
    c += vec3f(0.289,0.147,0.071)*smoothstep(0.28,1.0,d);
    var hot: vec3f = vec3f(1.0,0.90,0.79)*windowGlint(max(0.0,dot(r,vec3f(-0.6951103339,0.6265783292,-0.3524503102))));
    var pin: f32 = windowGlint(max(0.0,dot(r,vec3f(0.9176172886,0.3790158366,0.1196892116))));
    hot += vec3f(0.49,0.78,1.0)*pin*pin;
    hot += vec3f(0.63,0.52,0.60)*smoothstep(0.87,0.985,r.y);
    return c+gloss*(hot*sparklePower+rim*(vec3f(0.36,0.28,0.36)+vec3f(0.9,0.52,0.24)*max(0.0,d)));
}

fn glints(N: vec3f, amount: f32) -> vec3f {
    var r: vec3f = reflect(ray,N);
    // One soft window above and a warm bounce from the ground.
    var q: vec2f = vec2f(r.x+0.47-0.20*r.y,r.y-0.50);
    var d: vec2f = max(abs(q)-vec2f(0.15,0.09),vec2f(0.0));
    var pane: f32 = 1.0-smoothstep(0.0,0.0085,dot(d,d));
    var b: vec2f = r.xy-vec2f(0.62,-0.22);
    var low: f32 = max(0.0,1.0-2.6*dot(b,b));
    return amount*(vec3f(0.92,0.87,0.86)*pane*(0.62+0.5*q.y)+vec3f(0.34,0.16,0.10)*low*low);
}
fn garland(c: vec3f,s: f32,id: f32) {
    if (!visible(c,1.81*s)) { return; }
    var gold: vec3f = vec3f(1.0,0.59,0.043);
    var paint: vec3f = palette(cellValue(id+0.311));
    for (var j: i32 =0;j<6;j++) {
        var k: f32 = f32(j);
        var a: f32 = k*1.0472+id;
        var p: vec3f = c+s*vec3f(0.72*cos(a),0.72*sin(a),0.13*sin(a*2.0));
        ball(p,0.43*s,paint,0.0);
    }
    ball(c-vec3f(0.0,0.0,s*0.241),0.492*s,gold,0.0);
}
fn bonnet(p: vec3f,s: f32,id: f32) {
    if (!visible(p,1.041*s)) { return; }
    var coat: vec3f =palette(cellValue(id+1.384));
    var gold: vec3f =vec3f(1.0,0.64,0.011);
    var kind: f32 =cellValue(id+0.036);
    if (kind<0.38) {
        for (var i: i32 =0;i<5;i++) {
            var k: f32 =f32(i);
            var r: f32 =s*(0.581-0.099*k);
            oval(p+s*vec3f(0.047*k,0.169*k,0.0),vec3f(r,0.139*s,r),ribbon(0.111*k+0.181*id),0.0);
        }
        ball(p+s*vec3f(0.191,0.87,0.0),0.147*s,gold,0.0);
    } else if (kind<0.63) {
        oval(p,s*vec3f(0.67,0.073,0.44),gold,0.0);
        for (var i: i32 =0;i<3;i++) {
            var k: f32 =f32(i)-1.0;
            var c: vec3f =p+s*vec3f(k*0.38,0.331-abs(k)*0.091,0.0);
            oval(c,s*vec3f(0.177,0.369,0.129),gold,0.0);
            ball(c+s*vec3f(0.0,0.313,0.0),s*0.16,coat,0.0);
        }
    } else {
        oval(p+s*vec3f(-0.243,0.171,0.0),s*vec3f(0.353,0.346,0.233),coat,0.0);
        oval(p+s*vec3f(0.243,0.171,0.0),s*vec3f(0.353,0.346,0.233),coat,0.0);
        ball(p+s*vec3f(0.0,0.11,-0.27),s*0.191,gold,0.0);
    }
}

fn meets(p: vec3f,extent: vec3f) -> bool {
    var inv: vec3f = vec3f(1.0)/max(abs(ray),vec3f(0.000001));
    var mid: vec3f = (p-eye)*sign(ray)*inv;
    var lo: vec3f = mid-extent*inv;
    var hi: vec3f = mid+extent*inv;
    return max(max(lo.x,lo.y),max(lo.z,0.0))<=min(min(hi.x,hi.y),min(hi.z,depth));
}

// Analytic cross sections of round cords follow the rising rainbow.
fn rainbow(p: vec3f, radius: f32,slope: f32,width: f32,hue: f32) {
    if (abs(ray.z)<0.001) { return; }
    var t: f32 = (p.z-eye.z)/ray.z;
    if (t<=0.0 || t>depth+width) { return; }
    var d: vec2f = eye.xy+t*ray.xy-p.xy;
    var q: vec2f = vec2f(d.x,max(0.0,d.y)/slope);
    var r: f32 = length(q);
    var tube: f32 = width/7.0;
    var band: f32 = floor((radius-r)/tube);
    if (band<0.0 || band>6.0 || r<0.0001) { return; }
    var u: vec2f = q*((radius-(band+0.5)*tube)/r);
    var c: vec2f = p.xy+vec2f(u.x,u.y*slope+min(0.0,d.y));
    var mixIn: f32 = 0.14+0.08*cos(band);
    var coat: vec3f = mix(ribbon(hue+0.117*band),vec3f(1.0),mixIn);
    ball(vec3f(c,p.z),0.63*tube*max(1.0,slope),coat,2.0);
}
fn peeper(p: vec3f,r: f32,iris: vec3f) {
    oval(p,r*vec3f(0.9,1.03,0.73),iris,14.0);
}
fn irisTone(iris: vec3f,p: vec3f) -> vec3f {
    var q: vec2f = vec2f(uvw.x+0.173*sign(p.x),uvw.y-0.08)/vec2f(0.61,0.68);
    var white: vec3f = vec3f(1.0,0.92,0.91);
    if (length(q)>=1.0 || uvw.z>0.0) { return white; }
    return eyes(q,iris)+iris*smoothstep(0.441,0.864,length(q))*0.416;
}
fn ribbonBow(p: vec3f,s: f32,ww_tint: vec3f) {
    ball(p,0.24*s,ww_tint,0.0);
    for (var i: i32 =0;i<2;i++) {
        var side: f32 = 2.0*f32(i)-1.0;
        oval(p+s*vec3f(0.38*side,0.036,-0.006),s*vec3f(0.31,0.42,0.25),ww_tint,0.0);
    }
}

fn imp(p: vec3f,s: f32,id: f32,fur: vec3f) {
    if (!visible(p,s*1.90)) { return; }
    var c: vec3f = p+vec3f(0.0,s*bounce*0.18*(1.0+cos(ww_phase*2.0+id)),0.0);
    ball(c,s,fur,15.0+floor(3.0*cellValue(id+0.39)));
    for (var i: i32 =0;i<2;i++) {
        var side: f32 = 2.0*f32(i)-1.0;
        var e: vec3f = c+s*vec3f(0.61*side,0.76,0.04);
        ball(e,0.29*s,fur,0.0);
        ball(e-vec3f(0.0,0.0,s*0.13),0.202*s,vec3f(1.0,0.35,0.55),0.0);
        oval(c+s*vec3f(side*0.46,-0.81,-0.32),s*vec3f(0.33,0.29,0.37),fur,0.0);
    }
    if (cellValue(id)<0.31) {
        var c0: vec3f = c+vec3f(0.0,s*0.93,0.0);
        pillar(c0,0.425*s,0.073*s,fur);
        ball(c0+vec3f(0.0,0.46*s,0.0),0.16*s,palette(id+0.67),0.0);
    } else {
        bonnet(c+s*vec3f(0.119,0.941,-0.26),s*0.591,id);
    }
}
fn features(base: vec3f,p: vec3f) -> vec3f {
    if (uvw.z>0.0) { return base; }
    var q: vec2f = vec2f(uvw.x+0.16*sign(p.x),uvw.y-0.14);
    var x: f32 = abs(q.x);
    if (finish==15.0) {
        var lens: vec2f = q/vec2f(0.476,0.489);
        if (length(lens)<0.81) { return eyes(lens*1.21,vec3f(0.02,0.61,0.99)); }
        if (length(lens)<1.0) { return vec3f(0.99,0.89,0.96); }
    } else {
        var lens: vec2f = vec2f(x-0.354,q.y-0.034)/vec2f(0.241,0.297);
        if (length(lens)<1.0) { return eyes(lens,vec3f(0.42,0.11,0.52)); }
        if (finish==17.0 && length(vec2f(x-0.113,q.y+0.27))<0.209) { return vec3f(1.0,0.73,0.69); }
    }
    if (length(vec2f(x,q.y+0.415)*vec2f(1.0,1.18))<0.162) {
        return mix(vec3f(1.0,0.051,0.21),vec3f(0.16,0.01,0.056),smoothstep(-0.51,-0.42,q.y));
    }
    if (length(vec2f(x-0.58,q.y+0.27))<0.14) { return vec3f(1.0,0.09,0.22); }
    return base;
}

fn dolly(p: vec3f,s: f32,hair: vec3f,costume: vec3f,id: f32) {
    if (!visible(p,s*2.09)) { return; }
    var c: vec3f = p+vec3f(0.0,s*bounce*0.083*cos(ww_phase+id),0.0);
    var ivory: vec3f = vec3f(1.0,0.92,0.81);
    oval(c-vec3f(0.0,s*1.04,0.0),s*vec3f(0.71,0.77,0.60),costume,0.0);
    oval(c-s*vec3f(0.0,1.16,0.16),s*vec3f(0.57,0.62,0.5),ivory,0.0);
    oval(c,s*vec3f(1.0,0.91,0.92),hair,0.0);
    oval(c-s*vec3f(0.0,0.09,0.39),s*vec3f(0.88,0.74,0.69),ivory,13.0);
    oval(c+s*vec3f(0.0,0.656,-0.509),s*vec3f(0.85,0.39,0.50),hair,0.0);
    oval(c+s*vec3f(0.116,0.539,-0.694),s*vec3f(0.37,0.36,0.32),hair,0.0);
    for (var j: i32 =0;j<2;j++) {
        var side: f32 = 2.0*f32(j)-1.0;
        var bun: vec3f = c+s*vec3f(side*0.771,0.269,0.19);
        oval(bun,s*vec3f(0.46,0.701,0.711),hair,0.0);
        ball(bun+s*vec3f(-side*0.19,0.37,-0.30),0.22*s,vec3f(0.99,0.08,0.49),0.0);
        oval(c+s*vec3f(0.71*side,-1.09+side*0.13*bounce*sin(ww_phase*2.0+id),0.04),s*vec3f(0.201,0.46,0.27),ivory,0.0);
        ball(c+s*vec3f(0.43*side,-1.51,-0.48),0.28*s,costume,0.0);
    }
}
fn dollface(base: vec3f) -> vec3f {
    if (uvw.z>0.0) { return base; }
    var q: vec2f = vec2f(abs(uvw.x),uvw.y);
    var eyeUV: vec2f = (q-vec2f(0.467,0.044))/vec2f(0.289,0.391);
    if (length(eyeUV)<1.0) { return eyes(eyeUV,vec3f(0.03,0.57,1.0))+vec3f(0.0,0.29,0.551)*smoothstep(0.63,0.89,length(eyeUV)); }
    if (length((q-vec2f(0.68,-0.30))*vec2f(1.0,1.11))<0.15) { return vec3f(1.0,0.19,0.37); }
    if (length((q+vec2f(0.0,0.303))*vec2f(6.261,3.471))<1.0 && q.y< -0.09-0.31*q.x) {
        return mix(vec3f(1.0,0.09,0.21),vec3f(0.17,0.02,0.04),smoothstep(-0.36,-0.26,q.y));
    }
    if (length((q+vec2f(0.0,0.085))*vec2f(1.0,1.52))<0.042) { return vec3f(0.27,0.061,0.085); }
    return base;
}

fn bloom(p: vec3f,r: f32,paint: vec3f,ww_seed: f32) {
    if (!visible(p,r*1.14)) { return; }
    for (var j: i32 =0;j<11;j++) {
        var a: f32 = 0.5711987*f32(j)+ww_seed;
        var ww_dir: vec2f = vec2f(cos(a),sin(a));
        var c: vec3f = p+r*vec3f(ww_dir*0.44,0.0);
        var v: vec3f = c-eye;
        var t: f32 = dot(ray,v);
        var m: f32 = clamp(dot((eye+t*ray-c).xy,ww_dir),-0.11*r,0.34*r);
        ball(c+vec3f(ww_dir*m,0.0),r*0.19,paint,0.0);
    }
    ball(p-vec3f(0.0,0.0,0.083*r),r*0.32,vec3f(1.0,0.62,0.028),0.0);
}

fn ww_crate(p: vec3f,axes: vec3f,pigment: vec3f,kind: f32) {
    var v: vec3f = eye-p;
    var inv: vec3f = vec3f(1.0)/max(abs(ray),vec3f(0.00001));
    var base: vec3f = -v*sign(ray)*inv;
    var nearT: vec3f = base-axes*inv;
    var farT: vec3f = base+axes*inv;
    var t: f32 = max(nearT.x,max(nearT.y,nearT.z));
    if (t<0.0001 || t>depth || t>min(farT.x,min(farT.y,farT.z))) { return; }
    depth = t;
    uvw = (v+t*ray)/axes;
    n = normalize(sign(uvw)*max(abs(uvw)-vec3f(0.90),vec3f(0.0)));
    dye = pigment;
    finish = kind;
}

fn stars(uv: vec2f,id: f32) -> f32 {
    var p: vec2f = floor(uv);
    var v: vec2f = (fract(uv)-vec2f(0.5))*2.0;
    var k: f32 = cellValue(137.0*p.x+p.y+id);
    if (k<0.82) { return 0.0; }
    var q: vec2f = abs(v+vec2f(cellValue(k*11.0)-0.5,cellValue(k*26.0)-0.5));
    var r: f32 = dot(q,q);
    var pulse: f32 = 0.17+0.61*(1.0+cos(ww_phase*2.0+k*93.0));
    return pulse*(exp(-29.0*r)+exp(-49.0*min(q.x,q.y)-7.0*r));
}

fn petal(q: vec2f) -> f32 {
    var k: vec2f = vec2f(0.80901699,-0.58778525);
    var p: vec2f = vec2f(abs(q.x),q.y);
    p -= 2.0*max(dot(k,p),0.0)*k;
    k.x = -k.x;
    p -= 2.0*max(dot(k,p),0.0)*k;
    p.x = abs(p.x);
    return dot(p-vec2f(0.0,1.0),vec2f(0.919,0.394));
}

fn constellation(v: vec3f) -> f32 {
    var field: vec2f = v.xy*vec2f(10.0,9.3);
    field.x += 4.0*advance;
    var lane: f32 = floor(field.y);
    field.x += cellValue(lane+0.419);
    var key: f32 = floor(field.x)-4.0*floor(field.x/4.0)+lane*9.0;
    var q: vec2f = fract(field)-vec2f(0.5);
    q -= 0.54*(vec2f(cellValue(key),cellValue(key+0.312))-vec2f(0.5));
    var radius: f32 = 0.081+0.133*cellValue(key+0.54);
    var d: f32 = petal(q/radius);
    var star: f32 = (1.0-smoothstep(-0.034,0.061,d))+0.711*(1.0-smoothstep(0.0,0.059, dot(q,q)));
    return step(0.54,cellValue(key+0.813))*star*smoothstep(0.172,0.29,v.y);
}



// A pair of tangent endcaps and their common conic envelope.
fn taper(fromPoint: vec3f,toPoint: vec3f,rootRadius: f32,tipRadius: f32,pigment: vec3f,kind: f32) {
    var axis: vec3f = toPoint-fromPoint;
    var span: f32 = length(axis);
    if (!visible(0.5*(fromPoint+toPoint),span*0.5+rootRadius)) { return; }
    axis /= span;
    ball(fromPoint,rootRadius,pigment,kind);
    ball(toPoint,tipRadius,pigment,kind);
    var ro: vec3f = eye-fromPoint;
    var slope: f32 = (rootRadius-tipRadius)/span;
    var cost: f32 = 1.0-slope*slope;
    var h: f32 = dot(axis,ro);
    var dy: f32 = dot(axis,ray);
    var a: f32 = cost-dy*dy;
    var b: f32 = cost*dot(ro,ray)+(rootRadius*slope-h)*dy;
    var c: f32 = cost*dot(ro,ro)-h*h+(2.0*slope*h-rootRadius)*rootRadius;
    var det: f32 = b*b-a*c;
    if (det<=0.0) { return; }
    var dist: f32 = 0.0;
    if (abs(a)<0.000001) {
        if (b>= -0.000001) { return; }
        dist = -0.5*c/b;
    } else { dist = (-b-sqrt(det))/a; }
    var y: f32 = h+dy*dist;
    if (dist<=0.0001 || dist>=depth || y<rootRadius*slope || y>span+tipRadius*slope) { return; }
    depth = dist;
    var d: vec3f = ro+ray*dist;
    n = normalize(cost*d+axis*(slope*rootRadius-y));
    uvw = n;
    dye = pigment;
    finish = kind;
}
fn catEars(p: vec3f,s: f32,coat: vec3f) {
    for (var i: i32 =0;i<2;i++) {
        var side: f32 =2.0*f32(i)-1.0;
        var root: vec3f =p+s*vec3f(0.714*side,0.667,-0.319);
        var tip: vec3f =p+s*vec3f(1.047*side,1.252,-0.291);
        taper(root,tip,s*0.376,s*0.083,coat,0.0);
        taper(root+s*vec3f(-0.023*side,0.044,-0.217),tip+s*vec3f(-0.043*side,-0.141,-0.107),s*0.219,s*0.053,vec3f(0.51,0.017,0.116),0.0);
    }
}
fn pilotCat(p: vec3f,s: f32,coat: vec3f) {
    if (!visible(p,s*1.93)) { return; }
    var cream: vec3f =vec3f(0.993,0.883,0.859);
    oval(p,s*vec3f(1.07,0.901,0.871),coat,0.0);
    catEars(p,s*0.831,coat);
    oval(p-s*vec3f(0.0,1.061,0.0),s*vec3f(0.64,0.732,0.517),coat,0.0);
    for(var i: i32 =0;i<2;i++) {
        var side: f32 =2.0*f32(i)-1.0;
        peeper(p+s*vec3f(0.419*side,0.011,-0.691),s*0.336,vec3f(0.089,0.71,1.0));
        ball(p+s*vec3f(0.623*side,-0.957,-0.097),s*0.291,cream,0.0);
        ball(p+s*vec3f(0.113*side,-0.296,-0.821),s*0.151,cream,0.0);
    }
    oval(p+s*vec3f(0.0,-0.204,-0.949),s*vec3f(0.093,0.071,0.083),vec3f(0.163,0.039,0.086),0.0);
}
fn lookout(p: vec3f,r: f32,coat: vec3f) {
    if (!visible(p,1.63*r)) { return; }
    var c: vec3f = p+vec3f(0.0,r*bounce*0.16*cos(ww_phase*2.0+p.z),0.0);
    ball(c,r,coat,0.0);
    var white: vec3f = vec3f(1.0,0.94,0.87);
    for (var j: i32 =0;j<2;j++) {
        var side: f32 = f32(j)*2.0-1.0;
        oval(c+r*vec3f(0.64*side,0.82,0.03),r*vec3f(0.243,0.34,0.24),coat,0.0);
        ball(c+r*vec3f(0.43*side,-0.906,0.01),r*0.214,white,0.0);
    }
    peeper(c-r*vec3f(0.08*sign(p.x),0.0,0.643),r*gaze,mix(vec3f(0.036,0.411,1.0),vec3f(0.029,0.91,0.541),smoothstep(3.31,3.91,p.z)));
}
fn toy(p: vec3f,s: f32,id: f32) {
    if (!visible(p,1.94*s)) { return; }
    var coat: vec3f = palette(cellValue(id));
    var variant: f32 = cellValue(id+0.141);
    if (variant<0.326) {
        oval(p-s*vec3f(0.0,0.237,0.0),s*vec3f(1.381,0.619,0.836),coat,0.0);
        ball(p+vec3f(0.0,0.41*s,0.0),0.719*s,palette(id*0.141),15.0+floor(2.99*cellValue(id+1.391)));
        for (var j: i32 =0;j<2;j++) {
            var side: f32 =2.0*f32(j)-1.0;
            var wheel: vec3f =p+s*vec3f(side*0.689,-0.626,-0.659);
            ball(p+s*vec3f(side*0.483,0.966,0.0),0.243*s,palette(id*0.141),0.0);
            ball(wheel,0.368*s,vec3f(0.137,0.037,0.119),0.0);
            ball(wheel-vec3f(0.0,0.0,0.281*s),0.211*s,vec3f(1.0,0.674,0.049),0.0);
        }
    } else if (variant<0.491) {
        pilotCat(p+vec3f(0.0,0.31*s,0.0),s*0.711,coat);
    } else if (variant<0.77) {
        ww_crate(p,vec3f(s),coat,8.0);
    } else {
        ball(p,s,coat,0.0);
        ball(p+vec3f(0.0,s*1.07,0.0),s*0.38,palette(cellValue(id+0.51)),0.0);
    }
}
fn ribbons() {
    for (var j: i32 =0;j<4;j++) {
        var k: f32 =f32(j);
        var side: f32 =sign(k-1.68);
        var x: f32 =side*(1.417+0.181*k);
        var height: f32 =2.16+0.37*cellValue(k);
        var p: vec3f =vec3f(x,0.0,5.411+0.39*k);
        if (!meets(p+vec3f(side*0.12,height*0.5,0.0),vec3f(0.61,height*0.5+0.81,0.51))) { continue; }
        for (var i: i32 =0;i<7;i++) {
            var s: f32 =f32(i);
            var c: vec3f =p+vec3f(side*0.089*s,0.0,0.061*s);
            pillar(c,height+0.114*s,0.066,ribbon(s*0.139+side*0.091));
        }
        for (var i: i32 =0;i<17;i++) {
            var s: f32 =f32(i);
            var c: vec3f =p+vec3f(0.166*sin(s*0.73),0.89+0.087*s,0.181*cos(s*0.73));
            ball(c,0.119,ribbon(0.051*s+0.29),0.0);
        }
        bloom(p+vec3f(0.0,height,-0.141),0.31,palette(k*0.321),k);
    }
}
fn carnival() {
    if (!meets(vec3f(0.0,0.61,3.74),vec3f(1.57,0.739,1.121))) { return; }
    for (var j: i32 =0;j<7;j++) {
        var k: f32 =f32(j);
        var z: f32 =3.17+0.27*k;
        var y: f32 =0.029+0.141*k;
        var paint: vec3f =palette(cellValue(k+0.17));
        for (var j: i32 =0;j<5;j++) {
            var u: f32 =f32(j);
            var id: f32 =k*7.0+u;
            var side: f32 =sign(u-2.5);
            var r: f32 =0.033+0.041*cellValue(id+0.34);
            var c: vec3f =vec3f(side*(0.114+cellValue(id+0.139)*0.567),y+r,z-0.037);
            if (j>2) { c.y=y*0.74+r; c.z+=0.061; }
            if (!visible(c,2.32*r)) { continue; }
            if (j==0 || j==4) { imp(c,r,id,palette(cellValue(id+0.37))); }
            else if (j==1) { garland(c,r,id); }
            else { toy(c,r,id); }
        }
        ww_crate(vec3f(-0.491,y*0.5,z),vec3f(0.532,y*0.5,0.137),paint,8.0);
        ww_crate(vec3f(0.47,y*0.37,z+0.127),vec3f(0.466,y*0.37,0.139),palette(k*0.397),8.0);
    }
    for (var j: i32 =0;j<34;j++) {
        var k: f32 =f32(j);
        var r: f32 =0.046+0.093*cellValue(k+0.37);
        var u: f32 =cellValue(k+0.091);
        var z: f32 =2.814+u*1.86;
        var x: f32 =sign(cellValue(k+1.37)-0.5)*(0.29+0.681*cellValue(k+0.397));
        var y: f32 =r+max(0.0,z-3.14)*0.52;
        var p: vec3f =vec3f(x,y,z);
        if (!visible(p,1.93*r)) { continue; }
        if (cellValue(k+0.17)<0.49) {
            imp(p,r,k,palette(cellValue(k+0.39)));
        } else {
            toy(p,r,k);
        }
    }
}

fn cabinet() {
    if (!meets(vec3f(0.0,1.91,5.711),vec3f(2.76,2.071,1.629))) { return; }
    for (var j: i32 =0;j<2;j++) {
        var side: f32 =2.0*f32(j)-1.0;
        var p: vec3f =vec3f(side*1.389,1.721,5.911+side*0.361);
        if (!meets(p,vec3f(1.11,2.34,0.69))) { continue; }
        for (var k: i32 =0;k<6;k++) {
            var v: f32 =f32(k);
            var c: vec3f =p+vec3f(v*0.19*side,0.0,0.107*v);
            var rise: f32 =0.73*cellValue(v+side*0.183);
            c.y=1.074+rise;
            ww_crate(c,vec3f(0.139,c.y,0.151),palette(v*0.363+0.081*side),3.0);
            c.y*=2.0;
            ball(c,0.113+0.127*cellValue(v+0.71),ribbon(0.381+0.417*v),0.0);
        }
        for (var k: i32 =0;k<11;k++) {
            var v: f32 =f32(k);
            var c: vec3f =p+vec3f(0.147*cos(2.31*v),0.154*v-0.63,-0.31);
            var r: f32 =0.066+0.094*cellValue(v*0.17+0.613);
            if (!visible(c,r*1.6)) { continue; }
            if (k==2 || k==7) { garland(c,r,v+side); }
            else { ball(c,r,palette(cellValue(v+0.19)),4.0); }
        }
    }
    for (var i: i32 =0;i<13;i++) {
        var k: f32 =f32(i);
        var x: f32 =3.11*(cellValue(k+1.681)-0.5);
        var c: vec3f =vec3f(x,1.67+1.71*cellValue(k+0.13),6.111+0.41*cellValue(k));
        if (abs(c.x)<0.39) { continue; }
        var r: f32 =0.061+0.11*cellValue(k+0.73);
        pillar(c-vec3f(0.0,1.113,0.0),1.113,0.008,palette(k*0.217));
        ball(c,r,palette(k*0.581),4.0);
    }
    var hub: vec3f =vec3f(0.136,0.891,4.431);
    if (visible(hub,0.471)) {
        for (var j: i32 =0;j<17;j++) {
            var k: f32 =f32(j);
            var a: f32 =k*0.369599;
            var p: vec3f =hub+vec3f(0.241*cos(a),0.137*sin(a),0.0);
            ball(p,0.078,ribbon(k/17.0),0.0);
        }
        for (var j: i32 =0;j<2;j++) {
            peeper(hub+vec3f(0.149*f32(j)-0.081,0.0,-0.054),0.069,vec3f(0.031,0.93,0.79));
        }
    }
}
fn arcade() {
    if (meets(vec3f(-1.037,1.829,5.059),vec3f(0.457,1.811,0.427))) {
        var body: vec3f =vec3f(-1.231,1.633,5.18);
        ww_crate(body,vec3f(0.25,1.41,0.187),vec3f(0.967,0.257,0.511),0.0);
        ww_crate(body+vec3f(0.0,1.089,-0.187),vec3f(0.211,0.253,0.037),vec3f(0.281,0.09,0.246),23.0);
        var tower: vec3f =body+vec3f(0.323,0.23,0.146);
        ww_crate(tower,vec3f(0.129,1.437,0.107),vec3f(0.93,0.213,0.749),24.0);
        ball(tower+vec3f(0.0,1.479,0.0),0.181,vec3f(1.0,0.719,0.031),0.0);
        for (var j: i32 =0;j<5;j++) {
            var k: f32 =f32(j);
            var corner: vec3f =body+vec3f(0.046*cos(k*3.14),0.641-0.286*k,-0.211);
            ww_crate(corner,vec3f(0.081,0.073,0.046),palette(0.271*k),0.0);
            ball(corner-vec3f(0.0,0.0,0.041),0.051,vec3f(1.0,0.661,0.019),0.0);
        }
    }
    if (meets(vec3f(0.671,1.013,4.011),vec3f(0.491,0.58,0.579))) {
        var p: vec3f =vec3f(0.569,0.789,4.146);
        oval(p,vec3f(0.203,0.217,0.166),vec3f(0.313,0.031,0.209),25.0);
        pilotCat(p+vec3f(0.139,0.41,0.079),0.14,vec3f(1.0,0.59,0.147));
        for (var i: i32 =0;i<7;i++) {
            var k: f32 =f32(i);
            var d: vec3f =p+vec3f(0.211*cos(k*0.899),0.22*sin(k*0.899),-0.051);
            ball(d,0.033,palette(0.333*k),0.0);
        }
    }
    if (meets(vec3f(-0.493,0.381,3.157),vec3f(0.384,0.413,0.37))) {
        var p: vec3f =vec3f(-0.611,0.307,3.086);
        pilotCat(p,0.113,vec3f(1.0,0.883,0.873));
        ww_crate(p-vec3f(0.0,0.246,0.0),vec3f(0.184,0.067,0.161),vec3f(0.039,0.48,0.636),8.0);
    }
}

fn displayCase() {
    arcade();
    ribbons();
    carnival();
    cabinet();
    var pink: vec3f = vec3f(1.0,0.377,0.614);
    var mint: vec3f = vec3f(0.06,0.79,0.84);
    var gold: vec3f = vec3f(1.0,0.62,0.01);
    var kitty: vec3f = vec3f(-0.218,1.569,5.189);
    dolly(kitty,0.497,pink,mint,2.0);
    if (visible(kitty,0.989)) {
        catEars(kitty,0.491,pink);
        for (var j: i32 =0;j<4;j++) {
            var x: f32 = f32(j)-1.5;
            oval(kitty+vec3f(0.154*x,0.351-0.036*abs(x),-0.339),vec3f(0.129,0.176,0.17),palette(0.144+0.061*x),0.0);
        }
        bloom(kitty+vec3f(-0.413,0.293,-0.417),0.091,mint,0.79);
    }
    if (meets(vec3f(0.0,2.73,5.58),vec3f(12.9,0.706,0.471))) {
        var t: f32 = clamp((5.58-eye.z)*sign(ray.z)/max(abs(ray.z),0.017),0.0,depth);
        var k: f32 = (eye.x+ray.x*t)/4.21-advance-0.044;
        var x: f32 = 4.21*(floor(k+0.5)+advance+0.044);
        var saucer: vec3f =vec3f(x,2.427,5.58);
        oval(saucer,vec3f(0.289,0.13,0.237),gold,0.0);
        var pilot: vec3f = saucer+vec3f(0.0,0.297,0.0);
        pilotCat(pilot,0.194,pink);
        taper(saucer-vec3f(0.0,0.077,0.0),saucer+vec3f(-0.369,0.078,0.0),0.063,0.026,gold,0.0);
    }
    rainbow(vec3f(0.22,2.009,7.42),1.81,0.941,0.578,0.011);
    if (meets(vec3f(0.0,0.851,4.091),vec3f(1.71,1.011,1.53))) {
    for (var j: i32 =0;j<6;j++) {
        var k: f32 = f32(j);
        var h: f32 = cellValue(k*2.14);
        var p: vec3f = vec3f(2.39*(h-0.5),0.58+0.63*cellValue(k+0.149),4.01+1.06*h);
        var s: f32 = 0.153+0.136*cellValue(k+0.37);
        var coat: vec3f = palette(cellValue(k+0.63));
        if (j==0) { p=vec3f(-0.46,0.619,3.713); s=0.218; coat=pink; }
        if (j==1) { p=vec3f(0.48,0.418,3.93); s=0.168; coat=mint; }
        if (j==2) { p=vec3f(-0.131,0.276,3.071); s=0.14; coat=pink; }
        if (j==3) { p=vec3f(-0.99,1.06,4.81); s=0.313; coat=mint; }
        if (j<3) { lookout(p,s,coat); }
        else { imp(p,s,k,coat); }
    }
    imp(vec3f(0.767,1.21,4.91),0.263,2.0,pink);
    }
    for (var j: i32 =0;j<3;j++) {
        var k: f32 = f32(j);
        var p: vec3f = vec3f(0.521+0.191*k,0.963+0.327*k,4.831+0.253*k);
        bloom(p,0.24,palette(k*0.45),k);
    }
    if (meets(vec3f(0.0,1.731,6.58),vec3f(2.89,2.19,1.36))) {
    for (var j: i32 =0;j<19;j++) {
        var k: f32 = f32(j);
        var h: f32 = cellValue(k+0.537);
        var p: vec3f = vec3f(5.12*(cellValue(k+1.371)-0.5),0.0,5.78+1.81*cellValue(k+0.36));
        var height: f32 = 1.29+2.23*h;
        if (abs(p.x)<1.04) { height*=0.571; }
        var coat: vec3f = palette(cellValue(k+0.315));
        pillar(p,height,0.111+0.179*cellValue(k),coat);
        p.y = height;
        ball(p,0.141+0.173*cellValue(k+0.413),palette(h),0.0);
    }
    }
    if (!meets(vec3f(0.0,0.131,3.32),vec3f(10.0,0.298,1.063))) { return; }
    var period: f32 = 2.21+1.47*stride;
    for (var j: i32 =0;j<5;j++) {
        var k: f32 = f32(j);
        var z: f32 = 2.526+0.329*k;
        var t: f32 = clamp((z-eye.z)/max(0.02,abs(ray.z))*sign(ray.z),0.0,depth);
        var q: vec2f = eye.xy+ray.xy*t;
        if (q.y>0.77) { continue; }
        var a: f32 = advance+0.367*k;
        var leading: f32 = q.x/period+a;
        for (var i: i32 =0;i<3;i++) {
            var row: f32 = floor(leading*7.0)+f32(i)-1.0;
            var id: f32 = row-7.0*floor(row/7.0)+14.0*k;
            var x: f32 = (row/7.0-a)*period+0.08*cellValue(id+0.197);
            var r: f32 = (0.043+0.067*cellValue(id+0.319));
            if (k>1.5) { r*=1.0-smoothstep(0.216,0.731,abs(x)); }
            if (r<0.0001) { continue; }
            var p: vec3f = vec3f(x,r,z+0.21*cellValue(id+0.239));
            if (cellValue(id+0.61)<0.36) { imp(p,r,id,palette(cellValue(id+0.661))); }
            else { toy(p,r,id); }
        }
    }
}

fn frame() -> vec3f {
    depth = 41.0;
    finish = -1.0;
    if (eye.y>0.0 && ray.y< -0.0001) { depth=min(depth,-eye.y/ray.y); }
    displayCase();
    var c: vec3f = mix(vec3f(0.451,0.193,0.68),vec3f(0.019,0.011,0.159),smoothstep(0.14,0.42,ray.y));
    c += vec3f(0.69,0.46,0.31)*constellation(ray);
    var p: vec3f = eye+depth*ray;
    if (finish>=0.0) {
        var pigment: vec3f = dye;
        if (finish==14.0) { pigment=irisTone(dye,p); }
        if (finish==13.0) { pigment=dollface(dye); }
        if (finish>=15.0 && finish<18.0) { pigment=features(dye,p); }
        if (finish==23.0) {
            var q: vec2f =uvw.xy;
            var rim: f32 =max(abs(q.x),abs(q.y));
            var screen: vec3f =ribbon(0.671+q.x*0.21+0.117*cos(5.1*q.y+ww_phase));
            if (rim<0.861) { return screen*(0.73+neon*0.49)+vec3f(0.39,0.11,0.13)*(1.0-length(q)); }
        }
        if (finish==24.0) {
            var v: vec2f =fract(uvw.xy*vec2f(6.0,64.0))-vec2f(0.5);
            pigment+=neon*vec3f(1.071,0.391,0.531)*(1.0-smoothstep(0.26,0.471,length(v)));
        }
        if (finish==25.0) {
            var q: vec2f =uvw.xy;
            var k: f32 =length(q);
            var a: f32 =atan2(q.y,q.x);
            pigment=ribbon(0.491+0.79*k)*(0.718+0.27*cos(43.0*a+2.0*ww_phase));
            pigment=mix(vec3f(1.0,0.671,0.07),pigment,smoothstep(0.243,0.361,k));
        }
        if (finish==3.0) {
            var q: vec2f =fract(uvw.xy*vec2f(1.5,13.5))-vec2f(0.5);
            pigment=dye*0.467+neon*vec3f(0.61,0.29,0.14)*(1.0-smoothstep(0.187,0.34,length(q)));
        }
        if (finish==4.0) {
            var a: f32 =19.0*length(uvw.xy);
            var swirl: f32 =uvw.x*cos(a)-uvw.y*sin(a);
            pigment=mix(dye,ribbon(0.69+0.31*uvw.x),smoothstep(0.021,0.147,swirl));
        }
        if (finish==8.0) {
            var d: f32 = length(uvw.xy);
            pigment += vec3f(0.26,0.151,0.146)*smoothstep(0.51,0.97,cos(14.2*d));
            pigment*=0.631+0.369*smoothstep(0.72,0.94,max(abs(uvw.x),abs(uvw.y)));
        }
        var key: vec3f = vec3f(0.4685171339,0.7707566183,-0.431770692);
        c=plastic(pigment,n,key,1.27)+glints(n,gloss);
        c+=neon*vec3f(0.274,0.109,0.269)*smoothstep(0.28,0.81,-n.x);
        var underside: f32 =max(0.0,-n.y);
        underside*=underside;
        c+=neon*vec3f(0.0,0.36,0.43)*underside*underside;
        var ao: f32 =0.448+0.552*smoothstep(-0.369,0.563,n.y+0.106);
        if (finish==14.0 || finish==13.0) { ao=0.93; }
        var haze: f32 =smoothstep(4.31,9.01,p.z);
        c*=ao*mix(0.39,1.0,smoothstep(0.0,0.071,p.y));
        c=mix(c,vec3f(0.39,0.133,0.49),0.21*haze);
    } else if (depth<41.0) {
        p = vec3f(eye.x-eye.y*(primary.x/primary.y),0.0,eye.z-eye.y*(primary.z/primary.y));
        var edge: f32 = p.z-2.436+0.091*cos(7.21*p.x)+0.061*cos(14.18*p.x);
        var paper: vec3f = vec3f(0.979,0.59,0.694)+0.184*ribbon(p.x*0.717+0.43*p.z);
        var floorTint: vec3f = mix(vec3f(0.11,0.197,0.42),vec3f(0.05,1.51,1.37),neon*exp(-7.91*abs(edge+0.054)));
        c = mix(floorTint,paper,smoothstep(-0.011,0.011,edge));
        var foot: vec2f = vec2f(p.x+0.131,p.z-3.071);
        var shadow: f32 = 0.41+0.59*smoothstep(0.0,0.067,dot(foot,foot));
        c*=shadow;
        var fringe: f32 =1.0-smoothstep(0.0,0.107,abs(edge-0.099));
        c+=gloss*vec3f(0.401,0.293,0.369)*fringe;
        var strips: f32 =max(0.0,cos(14.37*p.x+0.23*p.z));
        c+=gloss*vec3f(0.31,0.154,0.171)*strips*strips*strips*exp(-abs(edge)*6.2);
        var gleam: f32 =0.5+0.5*cos(12.9*p.x);
        c += gloss*vec3f(0.37,0.169,0.286)*gleam*gleam*gleam*exp(-1.6*abs(edge));
        c *= 0.481+0.519/(1.0+0.619*abs(edge));
    }
    c += neon*vec3f(1.09,0.79,0.35)*stars(ray.xy*21.0,0.34);
    return c;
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
fn main(@builtin(position) fragPos: vec4f) -> @location(0) vec4f {
    ww_phase = 6.28318530718*fract(time);
    advance = fract(time);
    var uv: vec2f = (fragPos.xy-0.5*resolution)/resolution.y;
    var ww_offset: vec3f = -viewMatrix[3].xyz;
    var rig: vec3f = vec3f(dot(viewMatrix[0].xyz,ww_offset),dot(viewMatrix[1].xyz,ww_offset),dot(viewMatrix[2].xyz,ww_offset));
    var ahead: vec3f = vec3f(0.0,-0.1318390609,0.9912711345);
    var up: vec3f = vec3f(0.0,ahead.z,-ahead.y);
    var shift: vec3f = vec3f(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3f(0.0,1.76,0.0)+shift*1.06;
    var ww_local: vec3f = vec3f(uv*viewTanHalfFov*2.0,-1.0);
    var ww_dir: vec3f = vec3f(dot(viewMatrix[0].xyz,ww_local),dot(viewMatrix[1].xyz,ww_local),dot(viewMatrix[2].xyz,ww_local));
    primary = vec3f(ww_dir.x,0.0,0.0)+ww_dir.y*up-ww_dir.z*ahead;
    ray = normalize(primary);
    var color: vec3f = frame();
    var excess: vec3f = max(color-vec3f(0.82),vec3f(0.0));
    color = min(color,vec3f(0.82))+excess*0.18/(excess+vec3f(0.18));
    return nmCompositeAlpha(vec4f(color,1.0),fragPos.xy);
}
