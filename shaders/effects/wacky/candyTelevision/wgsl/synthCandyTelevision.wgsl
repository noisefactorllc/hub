@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> current: f32;
@group(0) @binding(3) var<uniform> bounce: f32;
@group(0) @binding(4) var<uniform> mirror: f32;
@group(0) @binding(5) var<uniform> broadcast: f32;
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
    var q: vec3f = t*ray-v;
    var h: f32 = radius*radius-dot(q,q);
    if (h>0.0 && t>radius && t-radius<depth) {
        var s: f32 = t-sqrt(h);
        if (s<depth) {
            depth = s;
            n = (q-ray*sqrt(h))/radius;
            uvw = n;
            dye = paint;
            finish = kind;
        }
    }
}

fn oval(p: vec3f,axes: vec3f,paint: vec3f,kind: f32) {
    var d: vec3f = ray/axes;
    var c: vec3f = (p-eye)/axes;
    var a: f32 = dot(d,d);
    var t: f32 = dot(c,d)/a;
    var q: vec3f = d*t-c;
    var h: f32 = 1.0-dot(q,q);
    if (h>0.0) {
        var s: f32 = t-sqrt(h/a);
        if (s>0.0001 && s<depth) {
            depth = s;
            uvw = d*s-c;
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
// The gaze follows a point on the path in front of each toy.
fn cub(p: vec3f,s: f32,fur: vec3f,species: f32,id: f32) {
    if (!visible(p,s*(1.97+0.437*step(0.39,species)))) { return; }
    var hop: f32 = bounce*0.22*(1.0+sin(ww_phase*2.0+id*12.0));
    var c: vec3f = p+vec3f(0.0,hop*s,0.0);
    var milk: vec3f = vec3f(1.0,0.89,0.91);
    var paws: vec3f = mix(fur,milk,0.26);
    oval(c,s*vec3f(1.0,0.86,0.92),fur,10.0+species);
    oval(c-vec3f(0.0,0.98*s,0.0),s*vec3f(0.64,0.65,0.65),paws,0.0);
    oval(c+s*vec3f(0.0,-1.0,-0.30),s*vec3f(0.45,0.48,0.46),milk,0.0);
    for (var j: i32 =0;j<2;j++) {
        var side: f32 = 2.0*f32(j)-1.0;
        var foot: vec3f = c+s*vec3f(0.41*side,-1.44,-0.27);
        var boot: vec3f =fur;
        if (species==2.0) { boot=vec3f(1.0,0.131,0.424); }
        oval(foot,s*vec3f(0.281,0.387,0.41),boot,0.0);
        oval(c+s*vec3f(0.65*side,-0.96+0.13*side*sin(ww_phase*2.0+id)*bounce,-0.2),s*vec3f(0.207,0.43,0.26),fur,0.0);
        var e: vec3f = c+s*vec3f(0.69*side,0.61,0.061);
        if (species==1.0) {
            e.y += 0.474*s;
            oval(e,s*vec3f(0.247,0.72,0.253),fur,0.0);
            oval(e-s*vec3f(0.0,0.0,0.084),s*vec3f(0.175,0.56,0.20),vec3f(1.0,0.29,0.54),0.0);
        } else if (species==2.0) {
            e = c+s*vec3f(0.92*side,-0.50,0.14);
            oval(e,s*vec3f(0.31,0.94,0.42),fur*vec3f(0.71,0.60,1.0),0.0);
        } else {
            ball(e,s*0.35,fur,0.0);
            ball(e-s*vec3f(0.0,0.0,0.15),s*0.244,fur*vec3f(0.70,0.42,0.62),0.0);
        }
    }
}
fn smile(base: vec3f) -> vec3f {
    if (uvw.z>0.0) { return base; }
    var species: f32 = finish-10.0;
    var q: vec2f = vec2f(uvw.x+0.167*clamp((eye+ray*depth).x*1.481,-1.0,1.0),uvw.y-0.138);
    var u: vec2f = vec2f(abs(q.x),q.y);
    var c: vec3f = base;
    var frost: vec3f = vec3f(1.0,0.89,0.83);
    var mask: f32 = length((u-vec2f(0.25,0.0))*vec2f(1.71,1.57));
    if (species>1.5) { c = mix(frost,c,smoothstep(0.91,1.01,mask)); }
    var muzzle: f32 = length((u-vec2f(0.067,-0.23))*vec2f(3.73,3.92));
    c = mix(frost,c,smoothstep(0.86,1.03,muzzle));
    c = mix(c,vec3f(1.0,0.09,0.36),1.0-smoothstep(0.10,0.143,length(u-vec2f(0.58,-0.23))));
    var mouth: f32 = length((q+vec2f(0.0,0.279))*vec2f(5.711,4.717));
    if (mouth<1.0) {
        c = mix(vec3f(0.94,0.06,0.19),vec3f(0.17,0.014,0.05),smoothstep(-0.32,-0.27,q.y));
    }
    if (length((q+vec2f(0.0,0.116))*vec2f(1.0,1.51))<0.084) { c = vec3f(0.111,0.027,0.10); }
    if (species==2.0) {
        c=mix(c,vec3f(0.016,0.841,0.919),1.0-smoothstep(-0.47,-0.404,q.y));
        var rim: vec2f = (u-vec2f(0.396,0.04))/vec2f(0.36,0.413);
        var ring: f32 = length(rim);
        if (ring<0.839) { return eyes(rim*1.19,vec3f(0.19,0.31,0.391)); }
        if (ring<0.988) { return vec3f(0.35,0.11,0.347)+vec3f(0.49)*(rim.y*0.51+0.49); }
        if (ring<1.097) { return vec3f(0.91,0.57,0.17); }
        if (length((q+vec2f(0.0,0.51))*vec2f(2.29,1.0))<0.199) { return vec3f(0.96,0.039,0.09); }
    }
    if (species==1.0) {
        if (length((q+vec2f(0.0,0.449))*vec2f(1.531,1.0))<0.211) { c=vec3f(1.0,0.119,0.361); }
        var smileLine: f32 =abs(length(u-vec2f(0.099,-0.119))-0.104);
        if (smileLine<0.017 && u.y< -0.133) { c=vec3f(0.092,0.017,0.091); }
    }
    var lens: vec2f = (u-vec2f(0.36,0.07))/vec2f(0.264,0.316);
    if (length(lens)<1.0) { return eyes(lens,palette(0.081+0.19*species)); }
    return c;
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

fn stripe(q: vec2f,s: f32) -> f32 {
    return 1.0-smoothstep(0.0,0.021,max(0.0,length(q)-s));
}
fn sunset(coord: vec2f) -> vec3f {
    var p: vec2f = coord*vec2f(1.31,1.0);
    var y: f32 = p.y+0.431;
    var sky: vec3f = mix(vec3f(1.0,0.63,0.71),vec3f(0.011,0.84,1.0),smoothstep(0.01,1.289,y));
    var arc: f32 = length(vec2f(p.x*0.86,y));
    if (arc<1.31 && arc>0.952) { sky=mix(sky,ribbon(1.44-arc*1.73),0.74); }
    var solar: f32 = length(vec2f(p.x,y-0.41));
    sky += vec3f(0.679,0.29,0.11)*exp(-3.451*solar);
    sky = mix(sky,vec3f(1.71,0.841,0.067),1.0-smoothstep(0.309,0.34,solar));
    if (y<0.0) {
        var w: f32 = y*43.0+ww_phase*3.0;
        var water: f32 = sin(w+0.713*sin(6.19*p.x+w));
        sky = mix(vec3f(0.041,0.46,0.91),vec3f(0.34,0.96,1.19),0.5+0.51*water);
        sky += vec3f(1.0,0.63,0.21)*exp(-5.1*abs(p.x))*smoothstep(0.13,0.71,water);
    }
    for (var j: i32 =0;j<3;j++) {
        var k: f32 = f32(j);
        var h: f32 = 0.113+0.118*k;
        var x: f32 = 2.43*(fract((p.x+1.21)/2.43-advance+k*0.43)-0.5);
        var q: f32 = y-h;
        var cloud: f32 = max(stripe(vec2f(x,q)*vec2f(0.31,1.51),0.152),stripe(vec2f(x-0.083,q-0.021),0.159));
        cloud=max(cloud,stripe(vec2f(x+0.18,q-0.083),0.11));
        sky=mix(sky,mix(vec3f(1.0,0.171,0.56),vec3f(1.17,0.92,1.0),smoothstep(-0.096,0.101,q)),cloud);
    }
    return sky;
}

fn rod(a: vec3f,b: vec3f,r: f32,metal: vec3f) {
    var axis: vec3f =b-a;
    var v: vec3f =eye-a;
    var dr: f32 =dot(ray,axis);
    var u: f32 =clamp((dot(v,axis)-dot(v,ray)*dr)/max(0.00001,dot(axis,axis)-dr*dr),0.0,1.0);
    ball(a+axis*u,r,metal,0.0);
}
fn skyline() {
    if (!meets(vec3f(0.0,2.36,8.01),vec3f(4.62,2.71,1.96))) { return; }
    for (var j: i32 =0;j<38;j++) {
        var k: f32 =f32(j);
        var side: f32 =sign(cellValue(k+0.831)-0.5);
        var x: f32 =side*(0.13+4.21*cellValue(k+0.91));
        var z: f32 =6.64+2.81*cellValue(k+0.161);
        var span: f32 = (x-eye.x)*ray.z-(z-eye.z)*ray.x;
        if (abs(span)>0.159) { continue; }
        var y: f32 =1.34+1.74*cellValue(k+0.751);
        var p: vec3f =vec3f(x,0.0,z);
        var coat: vec3f =palette(cellValue(k+1.392));
        var r: f32 =0.041+0.111*cellValue(k+1.831);
        pillar(p,y,r,mix(coat,vec3f(0.97,0.811,0.846),0.46));
        p.y=y;
        var spire: f32 =0.391+0.931*cellValue(k+1.761);
        pillar(p,spire,0.009,vec3f(1.0,0.819,0.71));
        p.y+=spire;
        ball(p,0.027+0.047*cellValue(k+0.821),coat,0.0);
    }
}
fn television() {
    var cabinet: vec3f = vec3f(0.139,1.06,6.063);
    if (!meets(cabinet,vec3f(1.162,1.176,0.793))) { return; }
    var chrome: vec3f =vec3f(0.71,0.54,0.74);
    for (var j: i32 =0;j<2;j++) {
        var side: f32 =2.0*f32(j)-1.0;
        var foot: vec3f =cabinet+vec3f(0.17*side,0.53,0.0);
        var tip: vec3f =foot+vec3f(0.24*side,0.47+0.107*side,0.0);
        rod(foot,tip,0.014,chrome);
        ball(tip,0.047,vec3f(1.0,0.51,0.11),0.0);
        pillar(cabinet+vec3f(0.381*side,-1.017,0.0),0.57,0.081,chrome);
    }
    rainbow(cabinet+vec3f(0.0,0.53,0.217),0.411,0.811,0.179,0.034);
    for (var j: i32 =0;j<7;j++) {
        var k: f32 = f32(j);
        var p: vec3f = cabinet+vec3f(-k*0.068,-k*0.018,k*0.101);
        ww_crate(p,vec3f(0.704,0.567,0.16),ribbon(0.892-0.129*k),0.0);
    }
    ww_crate(cabinet-vec3f(0.0,0.0,0.036),vec3f(0.697,0.564,0.181),vec3f(0.166,0.129,0.32),0.0);
    ww_crate(cabinet+vec3f(0.0,0.093,-0.236),vec3f(0.597,0.391,0.069),vec3f(0.019,0.19,0.38),9.0);
    for (var j: i32 =0;j<7;j++) {
        var k: f32 = f32(j);
        ball(cabinet+vec3f(-0.531+k*0.178,-0.418,-0.212),0.046,palette(k*0.124),0.0);
    }
}
fn cable(z: f32) -> f32 {
    return 0.179*cos(z*3.06)+0.10*sin(z*4.38+0.16);
}
fn runLength() -> f32 {
    return 1.41+1.61*current;
}
fn trinkets() {
    if (meets(vec3f(0.0,1.46,5.99),vec3f(2.43,1.47,1.331))) {
        for (var i: i32 =0;i<18;i++) {
            var k: f32 =f32(i);
            var side: f32 =2.0*step(8.5,k)-1.0;
            var x: f32 =side*(0.591+1.49*cellValue(k+0.27));
            var z: f32 =5.74+0.83*cellValue(k+3.29);
            var rise: f32 =0.61+1.528*cellValue(k+0.919);
            var c: vec3f =vec3f(x,rise,z);
            if (abs((x-eye.x)*ray.z-(z-eye.z)*ray.x)>0.233 || !visible(c,0.628)) { continue; }
            pillar(c-vec3f(0.0,0.369,0.0),0.41,0.011,palette(k*0.141));
            var h: f32 =cellValue(k+0.42);
            if (h<0.39) { garland(c,0.154,k); }
            else if (h<0.79) { bonnet(c,0.214,k); }
            else {
                for (var j: i32 =0;j<7;j++) {
                    var d: f32 =f32(j);
                    var p: vec3f =c+vec3f(0.041*cos(d*0.691),0.061*d,0.041*sin(d*0.691));
                    var r: f32 =0.146-0.017*d;
                    oval(p,vec3f(r,0.041,r),palette(h+d*0.081),0.0);
                }
            }
        }
    }
    if (meets(vec3f(0.0,0.16,4.671),vec3f(1.47,0.421,0.817))) {
        for (var j: i32 =0;j<17;j++) {
            var k: f32 =f32(j);
            var id: f32 =k+0.337;
            var c: vec3f =vec3f(2.49*(cellValue(k+0.711)-0.5),0.119,4.167+0.93*cellValue(k+0.341));
            if (abs((c.x-eye.x)*ray.z-(c.z-eye.z)*ray.x)>0.073 || !visible(c,0.71)) { continue; }
            var r: f32 =0.011+0.026*cellValue(k+0.614);
            var h: f32 =0.114+0.41*cellValue(k+0.39);
            pillar(c-vec3f(0.0,0.107,0.0),h,r,palette(id*0.119));
            ball(c+vec3f(0.0,h-0.107,0.0),r*1.731,palette(id*0.39),0.0);
        }
    }
}
fn ribbonStand() {
    var rim: vec3f =vec3f(0.13,0.033,2.187);
    if (!visible(rim,1.113)) { return; }
    for (var j: i32 =0;j<4;j++) {
        var k: f32 =f32(j);
        var side: f32 =sign(k-1.5);
        var c: vec3f =vec3f(side*(0.591+0.181*cellValue(k+0.391)),0.021,2.141+0.293*k);
        var r: f32 = 0.033+0.036*cellValue(k+0.17);
        if (!visible(c,r*3.74)) { continue; }
        ww_crate(c+vec3f(0.0,r,0.0),vec3f(r*1.33,r,r),palette(k*0.367),0.0);
        ball(c+vec3f(0.0,r*2.63,0.0),r*0.721,palette(0.69*k),0.0);
        ball(c+vec3f(0.051,0.059,-r),r*0.44,vec3f(0.043,0.37,0.491),0.0);
    }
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
fn moth(p: vec3f,s: f32) {
    if (!visible(p,s*1.69)) { return; }
    var pink: vec3f =vec3f(1.0,0.129,0.491);
    var mint: vec3f =vec3f(0.016,0.891,0.71);
    var gold: vec3f =vec3f(0.991,0.471,0.034);
    var flutter: f32 =0.261*sin(ww_phase*4.0)*bounce;
    var c: vec3f =p+s*vec3f(0.0,0.146*cos(ww_phase*2.0)*bounce,0.0);
    for (var j: i32 =0;j<2;j++) {
        var side: f32 =2.0*f32(j)-1.0;
        var base: vec3f =c+s*vec3f(side*0.573,0.191,0.0);
        var tip: vec3f =base+s*vec3f(0.714*side,0.331+flutter+side*0.21,flutter);
        taper(base,tip,s*0.431,s*0.053,pink,0.0);
        taper(base-vec3f(0.0,0.0,s*0.249),tip-vec3f(0.124*side,0.061,0.136)*s,s*0.283,s*0.079,mint,0.0);
        ball(base-s*vec3f(0.0,0.0,0.483),s*0.146,gold,0.0);
        ball(base-s*vec3f(0.08*side,0.594,0.0),s*0.326,mint,0.0);
        var stem: vec3f =c+s*vec3f(side*0.356,0.917,0.0);
        rod(c,stem,s*0.047,gold);
        ball(stem,s*0.14,mint,0.0);
    }
    oval(c,s*vec3f(0.303,0.739,0.413),vec3f(0.191,0.051,0.341),0.0);
    ball(c+s*vec3f(0.0,0.171,-0.221),0.386*s,gold,0.0);
    ball(c+s*vec3f(0.0,0.171,-0.369),0.297*s,vec3f(0.991,0.807,0.739),0.0);
    ball(c+s*vec3f(0.0,0.171,-0.514),0.221*s,vec3f(0.071,0.007,0.056),0.0);
    ball(c+s*vec3f(0.0,-0.449,-0.117),0.143*s,pink,0.0);
}
fn tinToy(p: vec3f,s: f32,enamel: vec3f,id: f32) {
    if (!visible(p,s*2.331)) { return; }
    var brass: vec3f =vec3f(1.0,0.621,0.081);
    var shell: vec3f =vec3f(0.153,0.059,0.256);
    var c: vec3f =p+s*vec3f(0.0,bounce*0.116*sin(ww_phase*2.0+id),0.0);
    ball(c,s*0.76,enamel,0.0);
    oval(c-s*vec3f(0.0,1.14,0.0),s*vec3f(0.81,0.972,0.653),shell,0.0);
    for (var i: i32 =0;i<2;i++) {
        var side: f32 =2.0*f32(i)-1.0;
        var lens: vec3f =c+s*vec3f(side*0.279,0.116,-0.51);
        ball(lens,0.263*s,brass,0.0);
        ball(lens-s*vec3f(0.0,0.0,0.109),0.211*s,shell,0.0);
        oval(c+s*vec3f(side*0.693,-1.073,-0.211),s*vec3f(0.271,0.563,0.233),enamel,0.0);
    }
    ball(c+s*vec3f(0.0,-0.127,-0.687),s*0.134,brass,0.0);
    pillar(c,1.039*s,0.049*s,brass);
    ball(c+s*vec3f(0.0,1.039,0.0),s*0.119,enamel,0.0);
}

fn studio() {
    ribbonStand();
    if (visible(vec3f(0.498,0.109,2.773),0.349)) {
        for (var j: i32 =0;j<6;j++) {
            var k: f32 =f32(j);
            var width: f32 =0.179-k*0.027;
            oval(vec3f(0.499+0.021*cos(1.719*k),0.039+k*0.036,2.777),vec3f(width,0.039,width),vec3f(1.0,0.31+0.059*k,0.61),0.0);
        }
    }

    if (meets(vec3f(0.0,0.093,2.86),vec3f(0.963,0.123,1.74))) {
        var period: f32 = runLength();
        for (var i: i32 =0;i<14;i++) {
            var k: f32 = f32(i);
            var u: f32 = fract(k/14.0-advance);
            var z: f32 = 1.317+u*period;
            if (abs((z-eye.z)*ray.y-(0.081-eye.y)*ray.z)>0.117) { continue; }
            var x: f32 = cable(z)+sign(cellValue(k+0.393)-0.5)*(0.132+0.371*cellValue(k+1.17));
            var s: f32 = (0.036+0.041*cellValue(k+0.931))*smoothstep(0.0,0.087,u)*(1.0-smoothstep(0.913,1.0,u));
            if (s<0.0001) { continue; }
            var c: vec3f = vec3f(x,s,z);
            if (!visible(c,s*1.74)) { continue; }
            if (i<4) { ww_crate(c,vec3f(s),palette(cellValue(k+0.33)),0.0); }
            else { ball(c,s,palette(cellValue(k+0.331)),7.0); }
        }
        if (meets(vec3f(0.0,0.049,3.047),vec3f(0.541,0.069,1.479))) {
            for (var i: i32 =0;i<32;i++) {
                var k: f32 =f32(i);
                var h: f32 =cellValue(k+0.061);
                var s: f32 =0.014+0.034*cellValue(k+0.471);
                var u: f32 =fract(cellValue(k+0.841)-advance);
                var z: f32 =1.638+2.811*u;
                if (abs((z-eye.z)*ray.y-(0.048-eye.y)*ray.z)>0.069) { continue; }
                var x: f32 =cable(z)+sign(h-0.5)*(0.119+0.081*cellValue(k+0.917));
                s*=smoothstep(0.0,0.076,u)*(1.0-smoothstep(0.934,1.0,u));
                ball(vec3f(x,s,z),s,palette(cellValue(k+0.571)),0.0);
            }
        }
    }
    if (max(eye.z,eye.z+ray.z*depth)<3.31) { return; }
    if (meets(vec3f(0.0,0.481,4.57),vec3f(2.22,0.709,1.274))) {
        for (var j: i32 = -3;j<17;j++) {
            var k: f32 = f32(j);
            var h: f32 = cellValue(k+0.27);
            var side: f32 = sign(h-0.5);
            var s: f32 = 0.041+0.119*cellValue(k+0.14);
            var p: vec3f = vec3f(side*(0.384+1.47*cellValue(k+1.94)),1.71*s,3.691+1.59*cellValue(k+2.86));
            if (j>0 && abs((p.x-eye.x)*ray.z-(p.z-eye.z)*ray.x)>s*1.69) { continue; }
            var coat: vec3f =palette(h);
            var species: f32 =floor(2.99*cellValue(k+0.47));
            var id: f32 =k;
            if (j== -3) { p=vec3f(0.086,0.486,4.603); s=0.307; coat=vec3f(0.37,0.19,0.79); species=2.0; id=0.71; }
            if (j== -2) { p=vec3f(0.734,0.461,4.91); s=0.277; coat=vec3f(0.09,0.91,0.718); species=1.0; id=0.49; }
            if (j== -1) { p=vec3f(-1.187,0.543,5.371); s=0.24; coat=vec3f(0.98,0.23,0.47); species=0.0; id=0.39; }
            if (j== -1) { tinToy(vec3f(-1.081,0.521,5.263),0.261,coat,id); }
            else if (j==0) { tinToy(vec3f(-0.447,0.461,4.591),0.226,vec3f(0.953,0.639,0.041),id); }
            else if (j>0 && species==2.0) { tinToy(p,s*0.846,coat,id); }
            else { cub(p,s,coat,species,id); }
        }
    }
    moth(vec3f(0.603,2.024,4.967),0.316);
    moth(vec3f(-0.771,1.866,5.171),0.177);
    trinkets();
    if (max(eye.z,eye.z+ray.z*depth)<4.86) { return; }
    if (meets(vec3f(0.0,1.49,6.34),vec3f(1.861,1.531,1.474))) {
        television();
        rainbow(vec3f(-0.729,2.013,7.41),0.724,1.271,0.34,0.033);
        rainbow(vec3f(-1.27,1.094,6.17),0.469,1.57,0.223,0.022);
        bloom(vec3f(1.117,1.461,5.664),0.377,vec3f(1.0,0.52,0.034),1.39);
        bloom(vec3f(0.764,2.077,6.17),0.411,vec3f(0.039,0.74,0.77),0.34);
    }
    if (meets(vec3f(0.0,1.831,7.06),vec3f(3.261,2.361,2.171))) {
        for (var i: i32 =0;i<27;i++) {
            var k: f32 = f32(i);
            var side: f32 = sign(cellValue(k+0.38)-0.5);
            var x: f32 = side*(0.84+1.29*cellValue(k+0.73));
            var z: f32 = 5.83+2.47*cellValue(k+0.37);
            var span: f32 = (x-eye.x)*ray.z-(z-eye.z)*ray.x;
            if (abs(span)>1.006 || (abs(span)>0.269 && i>=9)) { continue; }
            var h: f32 = 0.34+1.91*cellValue(k+0.919);
            if (abs(span)<0.143) { pillar(vec3f(x,0.0,z),h,0.044+0.093*cellValue(k+0.15),palette(cellValue(k+0.551))); }
            var p: vec3f = vec3f(x,h,z);
            if (i<9) {
                p.y += 0.503;
                tuft(p,0.397+0.141*cellValue(k+0.14),k);
            } else {
                ball(p,0.104+0.16*cellValue(k+1.391),palette(cellValue(k+0.51)),0.0);
            }
        }
    }
    if (meets(vec3f(0.0,3.183,6.17),vec3f(3.131,1.279,1.091))) {
        for (var i: i32 =0;i<27;i++) {
            var k: f32 = f32(i);
            var height: f32 = 2.691+1.06*cellValue(k+0.762);
            var w: f32 = 5.78*(fract(cellValue(k+0.91)+advance)-0.5);
            var bead: vec3f = vec3f(w,height,6.11+0.431*cellValue(k+0.542));
            var r: f32 = 0.046+0.143*cellValue(k+0.119);
            if (i==0) { bead = vec3f(-1.069,2.41,5.93); r=0.434; }
            if (i==1) { bead = vec3f(0.921,2.921,5.69); r=0.398; }
            if (i==2) { bead = vec3f(-0.197,3.111,5.69); r=0.191; }
            var taperOff: f32 =1.0;
            if (i>2) {
                taperOff=1.0-smoothstep(2.54,2.89,abs(w));
                r*=taperOff;
            }
            if (abs((bead.x-eye.x)*ray.z-(bead.z-eye.z)*ray.x)>r+0.007) { continue; }
            if (i<7) {
                pillar(bead,0.688*taperOff,0.006*taperOff,vec3f(1.0,0.661,0.526));
            }
            var id: f32 =7.0+step(2.5,k);
            if (i==0) { id=6.0; }
            ball(bead,r,palette(cellValue(k+3.84)),id);
        }
    }
    skyline();
}

fn horizon(v: vec3f) -> vec3f {
    var sky: vec3f = mix(vec3f(1.0,0.787,0.743),vec3f(0.094,0.149,0.367),smoothstep(0.11,0.431,v.y));
    return sky+vec3f(0.0,0.29,0.11)*smoothstep(-0.11,0.33,-v.x);
}
fn tube(p: vec3f) -> vec3f {
    var pigment: vec3f =dye;
    if (finish>=10.0) {
        pigment=smile(dye);
        if (finish==11.0 && uvw.y< -0.297) { pigment=mix(pigment,dye,0.47); }
    }
    if (finish==9.0 && uvw.z< -0.981) {
        var corner: f32 = length(max(abs(uvw.xy)-vec2f(0.814,0.75),vec2f(0.0)));
        if (corner<0.182) { return sunset(uvw.xy)*broadcast*1.21+broadcast*vec3f(0.13,0.497,0.71)*smoothstep(0.76,0.957,max(abs(uvw.x),abs(uvw.y))); }
    }
    if (finish==6.0) {
        var seam: f32 =uvw.x+0.781*uvw.y;
        pigment=mix(vec3f(1.0,0.469,0.014),vec3f(1.0,0.311,0.633),smoothstep(-0.031,0.007,seam));
        pigment+=vec3f(0.49,0.31,0.193)*(1.0-smoothstep(0.0,0.029,abs(seam)));
    }
    if (finish==7.0) {
        var q: vec3f = uvw;
        var a: f32 = 3.01*q.z;
        var d: f32 = q.x*cos(a)-q.y*sin(a);
        pigment=mix(ribbon(0.19*floor(d*3.02)+0.811),vec3f(1.0,0.776,0.751),0.237);
    }
    var c: vec3f = plastic(pigment,n,normalize(vec3f(-0.681,0.61,-0.36)),1.17);
    c += broadcast*vec3f(0.071,0.344,0.231)*pow(max(0.0,n.z),3.0);
    c+=glints(n,gloss*0.71);
    var ao: f32 =0.649+0.351*smoothstep(-0.319,0.296,n.y);
    c*=ao*mix(0.391,1.0,smoothstep(0.0,0.097,p.y));
    return mix(c,horizon(ray),0.227*smoothstep(5.97,8.95,p.z));
}
fn rails(p: vec3f) -> vec3f {
    var x: f32 = p.x-cable(p.z);
    var d: f32 = min(abs(x),abs(p.x-0.24+0.139*sin(2.51*p.z)));
    var width: f32 = 0.061;
    var a: f32 = 6.28318530718*(p.z/runLength()+advance);
    var line: f32 = abs(p.z-2.131+0.29*abs(p.x-0.21));
    var floorTint: vec3f =vec3f(0.43,0.391,0.433)+0.21*ribbon(0.71+p.x*0.3);
    if (line<0.086) { return ribbon(0.64+p.x*0.73)*(1.0-0.57*smoothstep(0.069,0.086,line))+gloss*vec3f(0.941,0.63,0.319)*(1.0-smoothstep(0.0,0.023,abs(line-0.067))); }
    if (d<width) { return ribbon(floor(x*57.3)*0.139+0.196)+vec3f(0.34)*smoothstep(0.69,0.96,cos(a*4.0)); }
    return floorTint;
}

fn frame() -> vec3f {
    var base: vec3f = vec3f(0.0);
    var wet: f32 = 1.0;
    var distanceSoFar: f32 = 0.0;
    for (var bounceId: i32 =0;bounceId<2;bounceId++) {
        depth = 22.0;
        finish = -1.0;
        if (eye.y>0.0 && ray.y< -0.0001) { depth = min(depth,-eye.y/ray.y); }
        studio();
        var sky: vec3f = horizon(ray);
        var p: vec3f = eye+depth*ray;
        var mist: f32 = smoothstep(13.0,21.0,depth+distanceSoFar);
        if (finish>=0.0) {
            var color: vec3f = tube(p);
            if (bounceId>0) {
                var softness: f32 = smoothstep(0.14,1.34,p.y);
                color=mix(color,vec3f(0.471,0.391,0.437),0.811*softness);
            }
            return base+wet*mix(color,sky,mist);
        }
        if (depth>=22.0 || bounceId>0) { return base+wet*sky; }
        wet=mirror*0.481;
        var d: f32 =abs(p.x-cable(p.z));
        var line: f32 =abs(p.z-2.131+0.29*abs(p.x-0.21));
        wet*=smoothstep(0.063,0.078,d)*smoothstep(0.081,0.096,line);
        var a: vec2f = (p.xz-vec2f(0.086,4.603))*vec2f(1.0,1.34);
        var b: vec2f = (p.xz-vec2f(0.721,4.91))*vec2f(1.0,1.34);
        var shadow: f32 =0.509+0.491*smoothstep(0.01,0.24,min(dot(a,a),dot(b,b)));
        base = (1.0-wet)*mix(rails(p),sky,mist)*shadow;
        wet*=shadow;
        distanceSoFar = depth;
        eye = p;
        eye.y = 0.0;
        ray.y = -ray.y;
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
    var ahead: vec3f = normalize(vec3f(0.0,-0.028,1.0));
    var up: vec3f = vec3f(0.0,ahead.z,-ahead.y);
    var shift: vec3f = vec3f(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3f(0.0,1.087,0.0)+shift*1.13;
    var ww_local: vec3f = vec3f(uv*viewTanHalfFov*2.0,-1.0);
    var ww_dir: vec3f = vec3f(dot(viewMatrix[0].xyz,ww_local),dot(viewMatrix[1].xyz,ww_local),dot(viewMatrix[2].xyz,ww_local));
    ray = normalize(vec3f(ww_dir.x,0.0,0.0)+ww_dir.y*up-ww_dir.z*ahead);
    var color: vec3f = frame();
    var excess: vec3f = max(color-vec3f(0.82),vec3f(0.0));
    color = min(color,vec3f(0.82))+excess*0.18/(excess+vec3f(0.18));
    return nmCompositeAlpha(vec4f(color,1.0),fragPos.xy);
}
