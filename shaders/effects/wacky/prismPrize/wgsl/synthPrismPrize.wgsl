@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> cascade: f32;
@group(0) @binding(3) var<uniform> bounce: f32;
@group(0) @binding(4) var<uniform> mirror: f32;
@group(0) @binding(5) var<uniform> glitter: f32;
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

fn meets(p: vec3f,extent: vec3f) -> bool {
    var inv: vec3f = vec3f(1.0)/max(abs(ray),vec3f(0.000001));
    var mid: vec3f = (p-eye)*sign(ray)*inv;
    var lo: vec3f = mid-extent*inv;
    var hi: vec3f = mid+extent*inv;
    return max(max(lo.x,lo.y),max(lo.z,0.0))<=min(min(hi.x,hi.y),min(hi.z,depth));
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
fn tuft(p: vec3f,r: f32,ww_seed: f32) {
    if (!visible(p,1.86*r)) { return; }
    var foam: vec3f = vec3f(0.99,0.83,0.96);
    oval(p,r*vec3f(1.35,0.57,0.78),foam,5.0);
    for (var i: i32 =0;i<5;i++) {
        var k: f32 = f32(i)+ww_seed;
        var c: vec3f = p+r*vec3f(0.52*(f32(i)-2.0),0.41*cellValue(k),-0.21);
        ball(c,r*(0.34+0.32*cellValue(k*3.21)),foam,5.0);
    }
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
    if (cellValue(id)<0.44) {
        var c0: vec3f = c+vec3f(0.0,s*0.93,0.0);
        pillar(c0,0.425*s,0.073*s,fur);
        ball(c0+vec3f(0.0,0.46*s,0.0),0.16*s,palette(id+0.67),0.0);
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
    oval(c+s*vec3f(0.0,0.59,-0.49),s*vec3f(0.851,0.487,0.591),hair,0.0);
    oval(c+s*vec3f(0.07,0.45,-0.71),s*vec3f(0.433,0.391,0.337),hair,0.0);
    for (var j: i32 =0;j<2;j++) {
        var side: f32 = 2.0*f32(j)-1.0;
        var bun: vec3f = c+s*vec3f(side*0.95,0.37,0.19);
        oval(bun,s*vec3f(0.52,0.71,0.71),hair,0.0);
        ball(bun+s*vec3f(-side*0.19,0.37,-0.30),0.22*s,vec3f(0.99,0.08,0.49),0.0);
        oval(c+s*vec3f(0.71*side,-1.09+side*0.13*bounce*sin(ww_phase*2.0+id),0.04),s*vec3f(0.201,0.46,0.27),ivory,0.0);
        ball(c+s*vec3f(0.43*side,-1.51,-0.48),0.28*s,costume,0.0);
    }
}
fn dollface(base: vec3f) -> vec3f {
    if (uvw.z>0.0) { return base; }
    var q: vec2f = vec2f(abs(uvw.x),uvw.y);
    var eyeUV: vec2f = (q-vec2f(0.427,0.029))/vec2f(0.307,0.371);
    if (length(eyeUV)<1.0) {
        var iris: vec3f =mix(vec3f(0.96,0.07,0.36),vec3f(0.04,0.74,1.0),step(0.0,uvw.x));
        var d: f32 =length(eyeUV);
        var glimmer: f32 =0.52+0.48*sin(eyeUV.y*33.0+0.91*sin(19.0*eyeUV.x))*cos(21.0*eyeUV.x);
        return eyes(eyeUV,iris)+iris*(0.09+glimmer*0.38)*(1.0-smoothstep(0.65,1.0,d));
    }
    if (length((q-vec2f(0.68,-0.30))*vec2f(1.0,1.11))<0.15) { return vec3f(1.0,0.19,0.37); }
    if (length((q+vec2f(0.0,0.409))*vec2f(5.51,5.407))<1.0 && q.y< -0.09-0.31*q.x) {
        return mix(vec3f(1.0,0.09,0.21),vec3f(0.17,0.02,0.04),smoothstep(-0.478,-0.417,q.y));
    }
    if (length((q+vec2f(0.0,0.085))*vec2f(1.0,1.52))<0.042) { return vec3f(0.27,0.061,0.085); }
    return base;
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


// A pair of tangent endcaps and their common conic envelope.
fn taper(fromPoint: vec3f,toPoint: vec3f,rootRadius: f32,tipRadius: f32,pigment: vec3f,kind: f32) {
    var axis: vec3f = toPoint-fromPoint;
    var span: f32 = length(axis);
    if (!visible(0.5*(fromPoint+toPoint),span*0.5+rootRadius)) { return; }
    axis /= span;
    ball(fromPoint,rootRadius,pigment,kind);
    ball(toPoint,tipRadius,pigment,kind);
    // Solve around the nearest point on the ray to preserve tiny tips.
    var station: f32 =dot(fromPoint-eye,ray);
    var ro: vec3f = cross(cross(fromPoint-eye,ray),ray);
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
    if (station+dist<=0.0001 || station+dist>=depth || y<rootRadius*slope || y>span+tipRadius*slope) { return; }
    depth = station+dist;
    var d: vec3f = ro+ray*dist;
    n = normalize(cost*d+axis*(slope*rootRadius-y));
    uvw = n;
    dye = pigment;
    finish = kind;
}

fn pear(p: vec3f,r: f32,ww_seed: f32) {
    var enamel: vec3f =vec3f(ww_seed,0.0,0.0);
    taper(p,p+vec3f(0.0,1.71*r,0.0),r,0.178*r,enamel,6.0);
}
fn prism(p: vec3f,s: f32,paint: vec3f) {
    if (!visible(p,1.77*s)) { return; }
    var skin: f32 =8.0;
    if (p.x<0.0) { skin=5.0; }
    ww_crate(p,vec3f(s),paint,skin);
    ww_crate(p+vec3f(0.0,s*0.936,0.0),s*vec3f(1.047,0.073,1.046),paint,0.0);
    for (var i: i32 =0;i<3;i++) {
        var v: f32 = f32(i);
        var c: vec3f = p+s*vec3f(0.62*(v-1.0),1.16,0.0);
        ball(c,s*0.201,palette(0.31*v),7.0);
    }
}
// Project directions before applying the sky frequency to keep cell boundaries stable.
fn sparkleNoise(pos: vec3f, scale: f32) -> f32 {
    var q: vec2f = (pos.xy+pos.z*vec2f(0.127,0.271))*scale*91.0;
    var p: vec2f = floor(q);
    var w: vec2f = fract(q);
    w = w*w*(vec2f(3.0)-2.0*w);
    var k: f32 = p.x+83.0*p.y;
    var lo: f32 = mix(cellValue(k),cellValue(k+1.0),w.x);
    var hi: f32 = mix(cellValue(k+83.0),cellValue(k+84.0),w.x);
    return mix(lo,hi,w.y);
}
fn surprise() {
    if (!meets(vec3f(0.0,0.469,4.381),vec3f(1.551,0.593,1.011))) { return; }
    for (var i: i32 =0;i<11;i++) {
        var k: f32 =f32(i);
        var r: f32 =0.047+0.109*cellValue(k+0.61);
        var x: f32 =0.946*(cellValue(k+0.137)-0.5);
        var p: vec3f =vec3f(x,0.317+0.191*cellValue(k+0.391),4.73+0.176*cellValue(k+0.817));
        if (!visible(p,r*2.31)) { continue; }
        var ww_tint: vec3f =palette(k*0.413);
        ww_crate(p,vec3f(r),ww_tint,8.0);
        var tip: vec3f =p+vec3f(0.0,1.34*r,0.0);
        ball(tip,0.367*r,palette(k*0.713),0.0);
        if (i<4) { ribbonBow(tip+vec3f(0.0,r*0.47,0.0),r*0.51,ww_tint); }
    }
    for (var j: i32 =0;j<4;j++) {
        var k: f32 =f32(j);
        var x: f32 =(k-1.36)*0.087;
        var p: vec3f =vec3f(x,0.069,3.586+cellValue(k+0.641)*0.07);
        if (!visible(p,0.124)) { continue; }
        var paint: vec3f =palette(cellValue(k+0.31));
        ball(p,0.039,paint,15.0+floor(cellValue(k+0.431)*2.971));
        oval(p-vec3f(0.0,0.046,0.0),vec3f(0.031,0.027,0.028),paint,0.0);
        for (var i: i32 =0;i<2;i++) {
            ball(p+vec3f((2.0*f32(i)-1.0)*0.033,0.026+0.027*cellValue(k+0.481),0.0),0.014,paint,0.0);
        }
    }
    var p: vec3f =vec3f(-0.541,0.131,3.693);
    if (visible(p,0.413)) {
        ww_crate(p,vec3f(0.119,0.131,0.101),vec3f(0.93,0.14,0.56),8.0);
        pillar(p,0.33,0.026,vec3f(0.193,0.11,0.59));
        ball(p+vec3f(0.0,0.338,0.0),0.046,vec3f(1.0,0.631,0.013),0.0);
        garland(p+vec3f(0.0,0.184,0.0),0.041,0.229);
    }
}
fn velvetPal(p: vec3f,s: f32,coat: vec3f,typeId: f32) {
    if (!visible(p,s*1.907)) { return; }
    var c: vec3f =p+vec3f(0.0,0.063*s*bounce*(1.0+sin(ww_phase*2.0+typeId)),0.0);
    oval(c,s*vec3f(1.081,0.937,0.869),coat,0.0);
    var cream: vec3f = vec3f(1.0,0.87,0.967);
    oval(c+s*vec3f(0.0,-0.127,-0.57),s*vec3f(0.746,0.617,0.391),cream,typeId);
    for (var i: i32 =0;i<2;i++) {
        var side: f32 =f32(i)*2.0-1.0;
        var ear: vec3f =c+s*vec3f(0.747*side,0.62,0.0);
        if (typeId==22.0) {
            oval(ear,s*vec3f(0.403,0.279,0.331),vec3f(1.0,0.764,0.021),0.0);
        } else if (typeId==23.0) {
            taper(ear,ear+s*vec3f(0.124*side,0.766,0.0),s*0.207,s*0.191,coat,0.0);
        } else {
            ball(ear,0.323*s,coat,0.0);
            ball(ear-vec3f(0.0,0.0,s*0.187),0.204*s,vec3f(1.0,0.489,0.787),0.0);
        }
    }
    if (typeId==22.0 || typeId==21.0) {
        ribbonBow(c+s*vec3f(-0.157,0.881,-0.383),s*0.819,vec3f(1.0,0.041,0.439));
    }
}
fn palMask(typeId: f32) -> vec3f {
    var q: vec2f =vec2f(abs(uvw.x),uvw.y);
    var p: vec2f =(q-vec2f(0.422,0.141))*vec2f(3.381,2.483);
    if (dot(p,p)<1.0) {
        var iris: vec3f =vec3f(0.859,0.061,0.377);
        if (typeId==20.0) { iris=vec3f(1.0,0.719,0.041); }
        if (typeId==23.0) { iris=vec3f(0.23,0.61,1.0); }
        return eyes(p,iris)+iris*0.184;
    }
    if (length((q+vec2f(0.0,0.399))*vec2f(1.0,1.231))<0.218) {
        return mix(vec3f(0.91,0.04,0.199),vec3f(0.106,0.026,0.059),smoothstep(-0.43,-0.361,q.y));
    }
    if (length((q+vec2f(0.0,0.151))*vec2f(1.0,1.401))<0.071) { return vec3f(0.137,0.011,0.037); }
    return dye;
}

fn booth() {
    surprise();
    var ticket: vec3f =vec3f(-0.741,0.159,4.311);
    if (visible(ticket,0.651)) {
        ww_crate(ticket,vec3f(0.261,0.161,0.257),vec3f(0.333,0.081,0.751),9.0);
        oval(ticket+vec3f(0.0,0.167,0.0),vec3f(0.233,0.049,0.227),vec3f(0.09,0.166,0.381),0.0);
        for(var j: i32 =0;j<2;j++) {
            var side: f32 =2.0*f32(j)-1.0;
            ball(ticket+vec3f(0.071*side,0.211,-0.157),0.053,vec3f(1.0,0.817,0.39),0.0);
        }
    }
    var lemon: vec3f = vec3f(1.0,0.913,0.023);
    var pink: vec3f = vec3f(0.99,0.041,0.516);
    var sea: vec3f = vec3f(0.04,0.86,0.92);
    var lime: vec3f = vec3f(0.64,0.93,0.003);
    for (var i: i32 =0;i<2;i++) {
        var k: f32 = f32(i);
        var side: f32 = k*2.0-1.0;
        var d: vec3f = vec3f(-0.147+side*0.271,1.036-0.036*side,5.78-0.086*side);
        dolly(d,0.241+0.022*side,lemon,pink,k);
        for (var j: i32 =0;j<2;j++) {
            var x: f32 = 2.0*f32(j)-1.0;
            oval(d+vec3f(0.234*x,-0.131,0.069),vec3f(0.144,0.392,0.137),lemon,0.0);
            ball(d+vec3f(0.21*x,0.237,0.022),0.127,pink,0.0);
        }
        var g: vec3f = vec3f(2.29*side,1.861,7.59);
        ball(g,1.349,lime,0.0);
        tuft(g+vec3f(-0.74*side,-0.277,-0.94),0.589,side);
        pear(vec3f(0.64+0.153*side,0.149,3.016-0.116*side),0.149,0.81+0.28*side);
        ball(vec3f(side*1.451,0.67,5.18),0.517,pink,0.0);
        prism(vec3f(0.939*side,0.361+0.071*side,4.716+0.156*side),0.361+0.071*side,pink);
    }
    ribbonBow(vec3f(1.019,2.381,6.22),0.54,vec3f(0.97,0.25,0.01));
    rainbow(vec3f(-0.464,1.27,7.69),1.319,1.31,0.779,0.912);
    rainbow(vec3f(-0.421,0.423,6.194),0.471,1.69,0.149,0.093);
    var pupil: vec3f = vec3f(-1.186,1.279,5.91);
    ball(pupil,0.541,sea,0.0);
    peeper(pupil+vec3f(0.129,-0.071,-0.381),0.238,pink);
    var prize: vec3f = vec3f(0.471,1.48,6.14);
    dolly(prize,0.38,vec3f(1.0,0.57,0.021),pink,1.17);
    ww_crate(vec3f(-1.054,0.093,3.28),vec3f(0.428,0.093,1.17),vec3f(0.19,0.071,0.51),9.0);
    if (meets(vec3f(0.0,0.596,4.463),vec3f(1.891,0.931,1.31))) {
    for (var j: i32 =0;j<14;j++) {
        var k: f32 = f32(j);
        var h: f32 = cellValue(k+0.86);
        var s: f32 = 0.091+0.114*h;
        var p: vec3f = vec3f(2.89*(cellValue(k+0.86)-0.5),1.08*s,3.91+1.38*cellValue(k+2.86));
        var coat: vec3f = palette(cellValue(k+3.22));
        if (j==0) { p=vec3f(-0.094,0.23,3.86); s=0.189; coat=pink; }
        if (j==1) { p=vec3f(0.293,0.233,3.932); s=0.224; coat=sea; }
        if (j==2) { p=vec3f(0.951,1.018,4.86); s=0.266; coat=vec3f(0.19,0.44,0.96); }
        if (j==0) { velvetPal(vec3f(-0.129,0.206,3.831),0.215,coat,20.0); }
        else if (j==1) { velvetPal(vec3f(0.307,0.216,3.931),0.227,coat,22.0); }
        else if (j==2) { velvetPal(vec3f(0.981,1.107,4.869),0.264,coat,21.0); }
        else if (j==3) { velvetPal(vec3f(-0.741,0.528,4.293),0.183,lemon,23.0); }
        else if (j==4) { velvetPal(vec3f(-0.617,0.616,4.636),0.167,sea,20.0); }
        else { imp(p,s,k,coat); }
    }
    }
    ww_crate(vec3f(0.0,0.237,5.66),vec3f(1.34,0.237,0.559),vec3f(0.48,0.139,0.337),5.0);
    for (var j: i32 =0;j<22;j++) {
        var k: f32 = f32(j);
        var h: f32 = cellValue(k+0.132);
        if (j<7) {
            var s: f32 = 0.109+0.163*h;
            prism(vec3f(sign(h-0.5)*(0.64+0.97*cellValue(k+2.16)),s,4.49+1.31*cellValue(k+2.61)),s,palette(cellValue(k+0.231)));
        }
        if (ray.y<0.0 && eye.y<1.311) { continue; }
        var y: f32 = fract(cellValue(k+0.61)-advance);
        var r: f32 = (0.063+0.211*cellValue(k+0.421))*smoothstep(0.0,0.094,y)*(1.0-smoothstep(0.926,1.0,y));
        var p: vec3f = vec3f(4.21*(h-0.5),2.191+y*(2.046+cascade*1.037),4.391+1.51*cellValue(k+0.47));
        if (!visible(p,1.21*r) || r<0.0001) { continue; }
        var ww_shade: f32 = cellValue(k+0.377);
        if (ww_shade<0.279) {
            ball(p,r*0.649,vec3f(0.19,1.0,1.0),3.0);
            for (var i: i32 =0;i<8;i++) {
                var a: f32 =0.785398*f32(i)+ww_phase;
                var c: vec3f =p+r*vec3f(0.653*cos(a),0.653*sin(a),0.0);
                ball(c,0.339*r,ribbon(a/6.2831853),0.0);
            }
        } else {
            ball(p,r,vec3f(ww_shade,0.0,0.0),6.0+step(0.619,ww_shade));
        }
    }
}

fn aurora(v: vec3f) -> vec3f {
    var x: f32 = v.x+0.113;
    var g: f32 = 0.41+0.38*cos(29.0*x);
    var coat: vec3f = mix(vec3f(0.11,0.09,0.38),vec3f(0.09,0.86,1.09),g);
    coat = mix(coat,vec3f(0.84,0.06,0.563),smoothstep(-0.187,0.192,v.x));
    var ridge: f32 = 0.5+0.5*sin(28.0*v.x+1.51);
    ridge*=ridge;
    ridge*=ridge;
    return coat+vec3f(0.48,0.42,0.39)*ridge+vec3f(0.126)*glitter*sparkleNoise(v,2.709);
}
fn prizeCoat(p: vec3f) -> vec3f {
    var pigment: vec3f = dye;
    if (finish==13.0) { pigment=dollface(dye); }
    if (finish==14.0) { pigment=gaze(dye,p); }
    if (finish>=15.0 && finish<20.0) { pigment=features(dye,p); }
    if (finish>=20.0) { pigment=palMask(finish); }
    if (finish==3.0) { return dye+gloss*glints(n,1.59); }
    if (finish==5.0) {
        var vein: f32 =cos(uvw.x*4.063+2.611*sin(uvw.y*5.081+uvw.z*2.0));
        var ink: vec3f =ribbon(0.811+0.363*vein+uvw.z*0.074);
        var edge: f32 =abs(uvw.y);
        if (edge>0.999) { edge=max(abs(uvw.x),abs(uvw.z)); }
        pigment=mix(dye,ink,0.36)+vec3f(0.054,0.041,0.156);
        pigment+=vec3f(0.671,0.349,0.111)*smoothstep(0.844,0.96,edge);
        pigment+=glitter*vec3f(0.117)*sparkleNoise(4.53*p,1.0);
    }
    if (finish==6.0 || finish==7.0) {
        var m: vec3f = n;
        if (finish==7.0) { m=normalize(mix(n,floor(n*5.0+vec3f(0.5))*0.2,0.817)); }
        var r: vec3f = normalize(reflect(ray,m));
        var metal: vec3f = mix(ribbon(dye.x),ribbon(0.241*r.x+0.318*r.z+dye.x),0.337);
        metal *= 0.161+0.747*abs(r.y);
        metal += 0.211*aurora(r)+vec3f(0.43,0.077,0.249)*smoothstep(0.139,0.771,-r.y);
        metal += glints(m,gloss);
        var lamp: vec3f =vec3f(-0.3589328585,0.6074248374,-0.7086623103);
        var facet: f32 =smoothstep(0.811,0.996,dot(lamp,r));
        metal+=gloss*vec3f(0.69,0.48,0.57)*facet;
        var pin: vec2f =reflect(ray,n).xy-vec2f(-0.187,0.244);
        var streak: f32 =exp(-47.0*dot(pin,pin));
        metal+=glitter*streak*vec3f(1.71,1.39,1.51);
        var footLight: f32 =0.633+0.367*smoothstep(0.0,0.119,p.y);
        var keyGlint: vec3f =gloss*vec3f(1.79,1.49,1.63)*windowGlint(max(0.0,dot(r,vec3f(0.3419723781,0.8305043469,-0.4396787719))));
        return (metal+keyGlint)*footLight;
    }
    if (finish==8.0) {
        var q: vec2f = uvw.xy;
        if (abs(uvw.x)>0.99) { q=uvw.zy; }
        var coord: vec2f = q*vec2f(2.9,3.31);
        coord.x+=0.329*sin(coord.y*2.08);
        var grid: vec2f = floor(coord);
        var jelly: vec3f = palette(cellValue(grid.x+17.0*grid.y));
        var dotUV: vec2f =fract(coord)-vec2f(0.5);
        var dist: f32 =length(dotUV);
        pigment=mix(jelly,dye*0.719,smoothstep(0.39,0.64,dist));
        pigment+=vec3f(0.217,0.091,0.121)*smoothstep(0.71,0.81,cos(17.7*dist));
        var bevel: f32 =max(abs(q.x),abs(q.y));
        pigment*=0.81+0.19*smoothstep(0.63,0.91,bevel);
        pigment+=vec3f(0.619,0.391,0.119)*(1.0-smoothstep(0.0,0.041,abs(bevel-0.891)));
        pigment += vec3f(0.084,0.064,0.083)+glitter*0.093*vec3f(sparkleNoise(p,1.0));
    }
    if (finish==9.0 && abs(uvw.y)<0.39) { return vec3f(0.33,1.39,1.73); }
    var c: vec3f = plastic(pigment,n,vec3f(-0.3070226541,0.8022204834,-0.5120345554),1.149);
    if (finish==2.0) { c += vec3f(0.174)*glitter*sparkleNoise(p,1.0); }
    c+=glints(n,gloss*0.671);
    var bounceLight: f32 =0.563+0.437*smoothstep(-0.486,0.547,n.y+0.17);
    return c*bounceLight*mix(0.269,1.0,smoothstep(0.0,0.181,p.y));
}
fn satin(p: vec3f) -> vec3f {
    return vec3f(0.234,0.161,0.167)+ribbon(0.78*p.x+0.719)*0.649+vec3f(0.083,0.079,0.174)*cos(19.1*p.x);
}

fn frame() -> vec3f {
    var base: vec3f = vec3f(0.0);
    var wet: f32 = 1.0;
    var distanceSoFar: f32 = 0.0;
    for (var bounceId: i32 =0;bounceId<2;bounceId++) {
        depth = 20.0;
        finish = -1.0;
        if (eye.y>0.0 && ray.y< -0.0001) { depth = min(depth,-eye.y/ray.y); }
        booth();
        var sky: vec3f = aurora(ray);
        var p: vec3f = eye+depth*ray;
        var mist: f32 = smoothstep(15.0,19.0,depth+distanceSoFar);
        if (finish>=0.0) {
            var color: vec3f = prizeCoat(p);
            if (bounceId>0) {
                var softness: f32 =0.426+0.547*smoothstep(0.079,0.649,p.y);
                var reflected: vec3f =mix(color,dye,0.459);
                if (finish==6.0 || finish==7.0) { reflected=color*0.93; }
                color=mix(reflected,satin(eye),softness);
            }
            return base+wet*mix(color,sky,mist);
        }
        if (depth>=20.0 || bounceId>0) { return base+wet*mix(sky,satin(eye),0.53*f32(bounceId)); }
        p = vec3f(eye.x-eye.y*(primary.x/primary.y),0.0,eye.z-eye.y*(primary.z/primary.y));
        wet=mirror*(0.479+0.41*smoothstep(2.67,4.03,p.z));
        base = (1.0-wet)*mix(satin(p),sky,mist);
        var delta: vec2f =p.xz-vec2f(0.64,3.016);
        var gap: vec2f =vec2f(0.153,-0.116);
        var contactRadius: f32 =min(length(delta+gap),length(delta-gap));
        var ww_shade: f32 =0.49+0.51*smoothstep(0.014,0.19,contactRadius);
        base*=ww_shade;
        wet*=ww_shade;
        distanceSoFar = depth;
        eye = p;
        eye.y = 0.0;
        ray.y = -ray.y;
        ray = normalize(ray+vec3f(0.011*sin(9.91*p.z+2.13*cos(p.x*12.3)),0.0,0.0031*cos(6.21*p.x)));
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
    var ahead: vec3f = vec3f(0.0,-0.0129989016,0.9999155107);
    var up: vec3f = vec3f(0.0,ahead.z,-ahead.y);
    var shift: vec3f = vec3f(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3f(0.0,1.29,0.0)+shift*1.07;
    var ww_local: vec3f = vec3f(uv*viewTanHalfFov*2.0,-1.0);
    var ww_dir: vec3f = vec3f(dot(viewMatrix[0].xyz,ww_local),dot(viewMatrix[1].xyz,ww_local),dot(viewMatrix[2].xyz,ww_local));
    primary = vec3f(ww_dir.x,0.0,0.0)+ww_dir.y*up-ww_dir.z*ahead;
    ray = normalize(primary);
    var color: vec3f = frame();
    var excess: vec3f = max(color-vec3f(0.82),vec3f(0.0));
    color = min(color,vec3f(0.82))+excess*0.18/(excess+vec3f(0.18));
    return nmCompositeAlpha(vec4f(color,1.0),fragPos.xy);
}
