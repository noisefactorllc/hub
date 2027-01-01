@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> tide: f32;
@group(0) @binding(3) var<uniform> bounce: f32;
@group(0) @binding(4) var<uniform> mirror: f32;
@group(0) @binding(5) var<uniform> neon: f32;
@group(0) @binding(6) var<uniform> gloss: f32;
@group(0) @binding(7) var<uniform> alpha: f32;
@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(10) var inputTex: texture_2d<f32>;

var<private> eye: vec3f;
var<private> ray: vec3f;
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
    var c: vec3f = pigment*(vec3f(0.437,0.247,0.563)+vec3f(0.683,0.892,0.551)*smoothstep(-0.66,0.85,d));
    c += vec3f(0.116,0.017,0.091)*max(0.0,-ww_normal.y);
    c += vec3f(0.289,0.147,0.071)*smoothstep(0.28,1.0,d);
    var hot: vec3f = vec3f(1.0,0.90,0.79)*windowGlint(max(0.0,dot(r,normalize(vec3f(-0.71,0.64,-0.36)))));
    var pin: f32 = windowGlint(max(0.0,dot(r,normalize(vec3f(0.92,0.38,0.12)))));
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

fn peeper(p: vec3f,r: f32,iris: vec3f) {
    oval(p,r*vec3f(0.9,1.03,0.73),iris,14.0);
}
fn gaze(iris: vec3f,p: vec3f) -> vec3f {
    var q: vec2f = vec2f(uvw.x+0.173*sign(p.x),uvw.y-0.08)/vec2f(0.61,0.68);
    var white: vec3f = vec3f(1.0,0.92,0.91);
    if (length(q)>=1.0 || uvw.z>0.0) { return white; }
    return eyes(q,iris);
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

// Analytic cross sections of round cords follow the rising rainbow.
fn rainbow(p: vec3f, radius: f32,slope: f32,width: f32,hue: f32) {
    if (abs(ray.z)<0.001) { return; }
    var t: f32 = (p.z-eye.z)/ray.z;
    if (t<=0.0 || t>depth+width) { return; }
    var d: vec2f = eye.xy+t*ray.xy-p.xy;
    if (d.y< -0.071) { return; }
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

fn toyWall() {
    for (var i: i32 =0;i<2;i++) {
        var side: f32 = f32(i)*2.0-1.0;
        var norm: vec3f = normalize(vec3f(-side*0.75,0.0,-1.0));
        var div: f32 = dot(norm,ray);
        if (abs(div)>0.0001) {
            var t: f32 = dot(vec3f(-0.48,0.0,8.17)-eye,norm)/div;
            var p: vec3f = eye+t*ray;
            if (t>0.0 && t<depth && (p.x+0.48)*side>=0.0) {
                depth = t;
                n = norm;
                uvw = p;
                finish = 6.0;
                dye = mix(vec3f(0.97,0.27,0.01),vec3f(0.08,0.13,0.98),f32(i));
            }
        }
    }
    pillar(vec3f(-0.46,0.0,7.93),8.61,0.132,vec3f(0.13,0.036,0.21));
    rainbow(vec3f(0.324,2.951,6.62),0.478,1.78,0.42,0.02);
    if (meets(vec3f(0.79,3.761,6.553),vec3f(1.18,1.137,1.029))) {
    for (var i: i32 =0;i<8;i++) {
        var k: f32 = f32(i);
        ball(vec3f(-0.137+0.151*k,2.951+0.067*sin(k*2.81),6.49),0.161,vec3f(0.93,0.79,0.99),0.0);
        if (i<4) {
            var x: f32 = 0.039+0.517*k;
            var p: vec3f = vec3f(x,3.89+0.12*k,7.44-0.91*x);
            oval(p,vec3f(0.22,0.28,0.111),vec3f(0.81,0.21,0.67),7.0);
        }
    }
    }
    if (meets(vec3f(1.437,3.471,6.341),vec3f(0.89,0.791,0.66))) {
        for(var i: i32 =0;i<3;i++) {
            var k: f32 =f32(i);
            var anchor: vec3f =vec3f(1.119+0.19*k,3.003+0.419*k,6.043);
            ww_crate(anchor+vec3f(0.461,0.0,0.207),vec3f(0.453,0.133,0.091),palette(k*0.211+0.31),0.0);
            oval(anchor,vec3f(0.193,0.233,0.149),vec3f(0.994,0.904,0.891),0.0);
            oval(anchor-vec3f(0.0,0.0,0.111),vec3f(0.121,0.144,0.083),vec3f(1.0,0.061,0.391),0.0);
        }
    }
    var giant: vec3f = vec3f(-1.274,2.369,5.92);
    var lime: vec3f = vec3f(0.079,1.09,0.017);
    var magenta: vec3f = vec3f(1.0,0.031,0.55);
    var orange: vec3f = vec3f(1.0,0.45,0.03);
    var cream: vec3f = vec3f(0.99,0.78,0.82);
    if (visible(giant,1.97)) {
        oval(giant,vec3f(1.037,1.311,0.874),lime,3.0);
        oval(giant+vec3f(0.14,-0.395,-0.61),vec3f(0.683,0.474,0.42),cream,0.0);
        oval(giant+vec3f(0.211,-0.241,-0.991),vec3f(0.217,0.359,0.15),magenta,0.0);
        for (var i: i32 =0;i<2;i++) {
            var side: f32 = f32(i)*2.0-1.0;
            ball(giant+vec3f(0.721*side,0.895,0.0),0.326,lime,0.0);
            oval(giant+vec3f(1.06*side,-0.34,0.0),vec3f(0.37,0.19,0.21),orange,0.0);
            peeper(giant+vec3f(0.21+0.37*side,0.396+0.067*side,-0.751),0.234,vec3f(0.29,0.14,0.47));
            ball(giant+vec3f(0.156+0.487*side,-0.218,-0.939),0.155,vec3f(0.056,0.03,0.61),0.0);
        }
        peeper(giant+vec3f(0.027,0.88,-0.541),0.241,vec3f(0.45,0.103,0.49));
        ribbonBow(giant+vec3f(0.31,1.29,-0.16),0.53,magenta);
    }
    var cat: vec3f = vec3f(1.064,1.711,5.21);
    if (visible(cat,1.367)) {
        oval(cat,vec3f(0.721,0.499,0.71),cream,4.0);
        oval(cat-vec3f(0.0,0.781,0.0),vec3f(0.411,0.568,0.44),cream,0.0);
        oval(cat-vec3f(0.0,0.501,0.0),vec3f(0.341,0.081,0.356),orange,0.0);
        ball(cat+vec3f(-0.131,-0.531,-0.351),0.091,magenta,0.0);
        ball(cat+vec3f(-0.131,-0.681,-0.373),0.077,orange,0.0);
        bonnet(cat+vec3f(-0.071,0.387,-0.219),0.41,0.741);
        oval(cat+vec3f(-0.361,-0.720,-0.21),vec3f(0.143,0.213,0.114),vec3f(0.13,0.03,0.217),0.0);
        for (var i: i32 =0;i<2;i++) {
            var side: f32 = 2.0*f32(i)-1.0;
            ball(cat+vec3f(0.521*side,0.399,0.0),0.21,vec3f(0.21,0.036,0.49),0.0);
            ball(cat+vec3f(0.557*side-0.068,-0.102,-0.456-0.09*side),0.086,vec3f(0.921,0.04,0.19),0.0);
        }
    }
    var iris: vec3f = vec3f(0.47,2.326,6.06);
    ball(iris,0.414,lime,0.0);
    peeper(iris-vec3f(0.073,0.0,0.203),0.353,vec3f(0.28,0.081,0.31));
}
fn lacquerWall(p: vec3f) -> vec3f {
    var q: vec2f = vec2f(p.x*1.41,p.y);
    q.x += 0.419*sin(q.y*1.637+ww_phase);
    q.y += 0.17*cos(q.x*2.91+ww_phase);
    var k: f32 = floor(q.x*0.61);
    var river: f32 = abs(sin(q.x*1.91)+0.26*cos(q.y*5.15+2.0*ww_phase));
    q.y += 1.39*cellValue(k+0.47)+advance*1.22;
    var a: vec2f = vec2f(fract(q.x*0.61)-0.5,fract(q.y/1.22)-0.5);
    var d: f32 = length(a);
    var c: vec3f = dye*(0.223+neon*0.621*smoothstep(0.014,3.62,p.y));
    var ink: vec3f = palette(cellValue(k+0.76));
    c = mix(c,ink,neon*0.256*(1.0-smoothstep(0.081,0.358,d)));
    var contour: f32 = abs(d-0.318);
    c += neon*vec3f(0.227,0.061,0.193)*(1.0-smoothstep(0.0,0.101,contour));
    c += neon*vec3f(0.361,0.193,0.171)*(1.0-smoothstep(0.0,0.211,river));
    // Reflected color falls away behind the larger toys and wall buttons.
    var ww_center: vec2f = vec2f(-1.284,2.381);
    var axes: vec2f = vec2f(1.364,1.619);
    if (p.x>= -0.48) { ww_center=vec2f(1.187,1.713); axes=vec2f(1.29,0.921); }
    var ww_local: vec2f = (p.xy-ww_center)/axes;
    var blocked: f32 = 1.0-smoothstep(0.497,1.631,dot(ww_local,ww_local));
    var id: f32 = clamp(floor((p.x+0.163)/0.521),0.0,3.0);
    var stripe: vec2f = (p.xy-vec2f(0.151+id*0.517,4.067+0.12*id))*vec2f(4.9,3.617);
    var castShadow: f32 = 1.0-smoothstep(0.63,1.47,dot(stripe,stripe));
    var trim: f32 = 1.0-smoothstep(0.013,0.481,abs(p.x+0.459));
    var falloff: f32 =1.0/(1.0+0.119*dot(ww_local,ww_local));
    c+=neon*vec3f(0.036,0.017,0.041)*falloff;
    return c*(1.0-0.586*blocked-0.328*castShadow-0.083*trim);
}
fn bleachers() {
    if (meets(vec3f(0.0,0.841,5.171),vec3f(2.65,1.061,1.363))) {
    for (var i: i32 =0;i<4;i++) {
        var k: f32 = f32(i);
        var y: f32 = 0.027+0.201*k;
        var z: f32 = 4.601+0.376*k;
        ww_crate(vec3f(0.0,0.5*y,z),vec3f(2.64,y*0.5,0.241),palette(0.081+0.117*k)*0.57,8.0);
        var invZ: f32 =1.0/max(0.003,abs(ray.z));
        var uv: vec2f =eye.xy+ray.xy*(z-eye.z)*sign(ray.z)*invZ;
        var radius: f32 =0.67*invZ;
        if (abs(uv.y-y-0.206)>radius+0.092 || abs(uv.x)>2.125+radius) { continue; }
        var first: f32 =max(0.0,ceil((uv.x-0.159-radius)/0.39+5.0));
        var last: f32 =min(10.0,floor((uv.x+radius)/0.39+5.0));
        for (var j: i32 =i32(first);j<=i32(last);j++) {
            var u: f32 = f32(j);
            var id: f32 = u+15.0*k;
            var r: f32 = 0.091+0.127*cellValue(id+0.17);
            var p: vec3f = vec3f((u-5.0)*0.39+0.156*cellValue(id+0.36),y+0.987*r+0.069*cellValue(id+0.911),z+0.231*(cellValue(id+0.129)-0.5));
            var paint: vec3f = palette(cellValue(id+0.291));
            if (!visible(p,r*1.98+0.271)) { continue; }
            var gift: vec3f = p+vec3f(0.143+0.041*cellValue(id),-r*0.71,-0.217);
            var a: f32 = 0.036+0.067*cellValue(id+3.129);
            ww_crate(gift,vec3f(a),palette(cellValue(id+0.167)),9.0);
            var tier: f32 = cellValue(id+0.876);
            if (tier>0.62) {
                garland(gift+vec3f(0.0,0.116,-0.037),0.057,id);
            } else if (tier>0.24) {
                ball(gift+vec3f(0.0,a*1.73,0.0),a*0.74,palette(tier),7.0);
            }
            if (cellValue(id+0.86)<0.26) {
                oval(p,r*vec3f(1.09,1.13,1.0),paint,16.0);
                for(var b: i32 =0;b<2;b++) {
                    var s: f32 =2.0*f32(b)-1.0;
                    oval(p+r*vec3f(0.619*s,1.07,0.0),r*vec3f(0.314,0.681,0.319),paint,0.0);
                }
            } else if (cellValue(id+0.86)<0.83) {
                imp(p,r,id,paint);
            } else {
                ball(p,r,paint,0.0);
                peeper(p+vec3f(0.0,0.0,-r*0.64),r*0.611,paint);
            }
        }
    }
    }
    if (!meets(vec3f(-2.38,0.99,4.061),vec3f(1.079,1.163,1.48)) &&
        !meets(vec3f(2.38,0.99,4.061),vec3f(1.079,1.163,1.48))) { return; }
    for (var i: i32 =0;i<12;i++) {
        var k: f32 = f32(i);
        var side: f32 = 2.0*step(5.5,k)-1.0;
        // Round the offset before adding the origin. The bound exceeds every cell offset.
        let offsetZ = min(2.31*cellValue(k+0.418),3.0*resolution.x);
        var z: f32 = 2.913+offsetZ;
        var h: f32 = 0.47+1.36*cellValue(k+0.83);
        var p: vec3f = vec3f(side*(1.51+1.74*cellValue(k+0.314)),0.0,z);
        pillar(p,h,0.167,palette(k*0.413));
        p.y = h;
        ball(p,0.181,palette(k*0.517),0.0);
        if (visible(p,0.72)) {
            for (var j: i32 =0;j<5;j++) {
                var d: f32 =f32(j);
                var c: vec3f =p+vec3f(0.187*cos(d*1.541),0.099*d-0.25,0.172*sin(d*1.541));
                ball(c,0.117,palette(k+d*0.14),0.0);
            }
            garland(p+vec3f(0.0,0.321,0.0),0.17,k);
        }
    }
}
fn choir() {
    if (!meets(vec3f(0.11,1.017,5.31),vec3f(1.71,0.639,1.21))) { return; }
    for (var i: i32 =0;i<8;i++) {
        var k: f32 =f32(i);
        var s: f32 =0.163+0.151*cellValue(k+1.13);
        var c: vec3f =vec3f((k-3.5)*0.371,0.893+0.161*cellValue(k+0.771),5.51+0.32*cellValue(k+0.827));
        if (!visible(c,0.62)) { continue; }
        var paint: vec3f =palette(cellValue(k+0.179));
        oval(c,s*vec3f(1.08,1.19,0.89),paint,16.0);
        for (var j: i32 =0;j<2;j++) {
            var side: f32 =2.0*f32(j)-1.0;
            oval(c+s*vec3f(side*0.843,-0.539,-0.17),s*vec3f(0.371,1.241,0.413),palette(k*0.36),0.0);
        }
        bonnet(c+vec3f(0.0,0.947*s,-0.081),s*0.81,k);
        var ww_center: vec3f =c-vec3f(0.0,0.97*s,0.0);
        oval(ww_center,s*vec3f(0.61,0.79,0.491),paint,0.0);
        garland(ww_center-vec3f(0.0,0.0,0.47*s),s*0.304,k);
    }
}


fn playroom() {
    bleachers();
    choir();
    if (meets(vec3f(0.0,0.271,4.146),vec3f(1.647,0.36,0.421))) {
    for (var j: i32 =0;j<8;j++) {
        var k: f32 = f32(j);
        var h: f32 = cellValue(k+1.71);
        var x: f32 = (k-3.5)*0.371+0.093*cellValue(k+2.39);
        var s: f32 = 0.061+0.101*cellValue(k+3.11);
        var p: vec3f = vec3f(x,1.06*s,3.93+0.361*h);
        if (j==0) { p=vec3f(-1.281,0.173,4.039); }
        if (j==1) { p=vec3f(-0.861,0.177,4.11); }
        imp(p,s,k,palette(cellValue(k+0.32)));
    }
    }
    if (meets(vec3f(0.0,0.151,3.431),vec3f(3.33,0.159,1.107))) {
    for (var i: i32 =0;i<6;i++) {
        var k: f32 = f32(i);
        var x: f32 = 6.32*(fract(k/6.0+advance+0.124)-0.5);
        var r: f32 = (0.072+0.059*cellValue(k+1.01))*(1.0-smoothstep(2.89,3.16,abs(x)));
        if (r<0.001) { continue; }
        var p: vec3f = vec3f(x,r,2.979+0.713*cellValue(k+0.711));
        if (!visible(p,r*1.746)) { continue; }
        var coat: vec3f = palette(cellValue(k+0.473));
        ball(p,r,coat,5.0);
    }
    }
    toyWall();
    if (meets(vec3f(0.0,0.137,4.226),vec3f(1.86,0.231,0.681))) {
        for (var i: i32 =0;i<16;i++) {
            var k: f32 =f32(i);
            var x: f32 =(k-7.5)*0.191+0.051*cellValue(k+0.316);
            var r: f32 =0.023+0.039*cellValue(k+1.671);
            var p: vec3f =vec3f(x,r,3.873+0.284*cellValue(k+0.754));
            if (!visible(p,0.231)) { continue; }
            ww_crate(p,vec3f(r),palette(0.431*k),9.0);
            var pin: vec3f =p+vec3f(0.0,0.136,0.0);
            pillar(p,0.141,0.005,vec3f(0.969,0.54,0.21));
            ball(pin,0.031,palette(0.313*k),0.0);
        }
    }
}

fn dark(v: vec3f) -> vec3f {
    return vec3f(0.091,0.023,0.105)*(1.0-v.y);
}
fn roomShade(p: vec3f) -> vec3f {
    var pigment: vec3f = dye;
    if (finish>=15.0) { pigment = features(dye,p); }
    if (finish==14.0) { pigment = gaze(dye,p); }
    if (finish==5.0) {
        var r: vec3f =reflect(ray,n);
        var v: f32 =max(0.0,dot(r,normalize(vec3f(-0.31,0.719,-0.39))));
        var sparkleSpot: f32 =windowGlint(v);
        var baseMetal: vec3f =vec3f(0.114,0.011,0.127)+0.179*ribbon(0.537*r.x+0.21*r.y);
        return baseMetal+gloss*vec3f(1.131,0.991,0.537)*sparkleSpot;
    }
    if (finish==7.0) { pigment = ribbon(0.14*floor(4.1*(uvw.x-uvw.y))); }
    if (finish==6.0) {
        return lacquerWall(p);
    }
    if (finish==8.0) {
        var cell: vec2f =fract(uvw.xy*vec2f(17.0,1.51))-vec2f(0.5);
        pigment*=0.617;
        pigment+=neon*vec3f(0.29,0.19,0.13)*(1.0-smoothstep(0.19,0.31,length(cell)));
    }
    if (finish==9.0) {
        var d: f32 =min(abs(uvw.x),abs(uvw.y));
        if (uvw.y>0.99) { d=min(abs(uvw.x),abs(uvw.z)); }
        pigment=mix(vec3f(1.26,0.717,0.041),dye,smoothstep(0.091,0.163,d));
    }
    if (finish==3.0) { pigment=mix(dye,vec3f(0.99,0.369,0.021),smoothstep(0.029,0.257,uvw.y+0.17*uvw.x)); }
    if (finish==4.0 && uvw.z<0.0) {
        var pos: vec2f = uvw.xy+vec2f(0.231,-0.167);
        var q: vec2f = vec2f(abs(pos.x),pos.y);
        var lens: vec2f = vec2f(min(q.x,abs(q.x-0.421)),q.y)/vec2f(0.163,0.219);
        if (length(lens)<1.0) { return eyes(lens,vec3f(0.32,0.12,0.07)); }
        var mouth: vec2f = vec2f(q.x,q.y+0.389);
        if (length(mouth*vec2f(1.31,0.89))<0.122) {
            if (mouth.y>0.067 && mouth.x>0.031) { return vec3f(1.0,0.98,0.89); }
            return mix(vec3f(0.83,0.017,0.109),vec3f(0.11,0.009,0.061),smoothstep(-0.084,-0.032,mouth.y));
        }
        if (length(mouth-vec2f(0.0,0.183))<0.044) { return vec3f(0.16,0.037,0.063); }
        if (q.y>0.331-0.073*cos(13.3*pos.x) && q.x<0.456) { pigment=vec3f(0.97,0.34,0.017); }
    }
    var c: vec3f = plastic(pigment,n,normalize(vec3f(-0.491,0.721,-0.511)),1.129);
    c += neon*vec3f(0.159,0.036,0.183)*smoothstep(-0.61,0.39,n.x);
    c += neon*vec3f(0.069,0.246,0.187)*max(0.0,n.y)*n.y*n.y;
    var ao: f32 =0.449+0.551*smoothstep(-0.476,0.461,n.y);
    c += glints(n,gloss*0.529);
    var r: f32 = 1.0-clamp(-dot(n,ray),0.0,1.0);
    c += neon*vec3f(0.67,0.157,0.29)*r*r*smoothstep(0.02,0.74,-n.x);
    c=c*ao+neon*vec3f(0.033,0.019,0.079)*smoothstep(2.81,6.51,p.z);
    // The liquid floor returns its color into the feet of the spectators.
    var lift: f32 = clamp(p.y*7.5,0.0,1.0);
    var transition: f32 = lift*lift*(3.0-2.0*lift);
    var low: f32 = 1.0-smoothstep(0.043,0.569,p.y);
    var facing: f32 = clamp(0.41-n.y,0.0,1.0);
    var returnLight: vec3f = mix(vec3f(0.031,0.084,0.171),vec3f(0.153,0.024,0.093),smoothstep(-1.17,0.79,p.x));
    return (c+returnLight*(low*facing*mirror))*(0.341+0.659*transition);
}
fn mercury(p: vec3f) -> vec3f {
    // Smooth spectral bands remain continuous across the liquid fold.
    var m: f32 = p.x*3.6-ww_phase;
    var a: f32 = 17.31*p.z+2.031*tide*sin(m+1.17*cos(3.71*p.z));
    var spectral: vec3f = cos(vec3f(a)+vec3f(0.031,-2.094,2.094));
    return vec3f(0.207,0.143,0.276)+vec3f(0.097,0.111,0.137)*spectral;
}

fn frame() -> vec3f {
    var base: vec3f = vec3f(0.0);
    var wet: f32 = 1.0;
    var distanceSoFar: f32 = 0.0;
    for (var bounceId: i32 =0;bounceId<2;bounceId++) {
        depth = 19.0;
        finish = -1.0;
        if (eye.y>0.0 && ray.y< -0.0001) { depth = min(depth,-eye.y/ray.y); }
        playroom();
        var sky: vec3f = dark(ray);
        var p: vec3f = eye+depth*ray;
        var mist: f32 = smoothstep(12.0,18.0,depth+distanceSoFar);
        if (finish>=0.0) {
            var color: vec3f = roomShade(p);
            if (bounceId>0) {
                var softness: f32 =smoothstep(0.119,1.043,p.y);
                var spill: vec3f =0.277*ribbon(0.33+0.52*eye.x+0.094*eye.z);
                color=mix(0.847*color,spill,0.793*softness);
            }
            return base+wet*mix(color,sky,mist)+neon*vec3f(0.071,0.027,0.091)/(1.0+2.19*dot(ray.xy,ray.xy));
        }
        if (depth>=19.0 || bounceId>0) { return base+wet*sky; }
        p = vec3f(eye.x-eye.y*(ray.x/ray.y),0.0,eye.z-eye.y*(ray.z/ray.y));
        wet = mirror*0.731;
        base = (1.0-wet)*mix(mercury(p),sky,mist);
        distanceSoFar = depth;
        eye = p;
        eye.y = 0.0;
        ray.y = -ray.y;
        var angle: f32 = p.x*5.13-ww_phase;
        var crest: f32 = p.z-3.446-0.287*p.x-0.107*tide*sin(angle*2.0);
        var d: f32 = abs(crest);
        var sweep: f32 = 1.0-smoothstep(0.419,0.521,d);
        var glaze: f32 = 1.0-smoothstep(0.0,0.063,abs(d-0.421));
        var wave: f32 = cos(crest*9.26);
        var shifted: vec3f =vec3f(0.078*wave,0.163*sin(crest*6.17+0.71*cos(angle)),0.0);
        ray = normalize(ray+tide*sweep*shifted);
        var sheen: vec3f =ribbon(0.59+0.413*wave+0.136*sin(angle));
        base+=neon*(vec3f(0.111,0.461,0.819)*glaze+sheen*0.173*sweep);
        if (wet<=0.001) { break; }
    }
    return base;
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
    var ahead: vec3f = normalize(vec3f(0.0,-0.134,1.0));
    var up: vec3f = vec3f(0.0,ahead.z,-ahead.y);
    var shift: vec3f = vec3f(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3f(0.0,1.36,0.0)+shift*1.01;
    var ww_local: vec3f = vec3f(uv*viewTanHalfFov*2.0,-1.0);
    var ww_dir: vec3f = vec3f(dot(viewMatrix[0].xyz,ww_local),dot(viewMatrix[1].xyz,ww_local),dot(viewMatrix[2].xyz,ww_local));
    ray = normalize(vec3f(ww_dir.x,0.0,0.0)+ww_dir.y*up-ww_dir.z*ahead);
    var color: vec3f = frame();
    var excess: vec3f = max(color-vec3f(0.82),vec3f(0.0));
    color = min(color,vec3f(0.82))+excess*0.18/(excess+vec3f(0.18));
    return nmCompositeAlpha(vec4f(color,1.0),fragPos.xy);
}
