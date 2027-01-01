@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> march: f32;
@group(0) @binding(3) var<uniform> bounce: f32;
@group(0) @binding(4) var<uniform> glow: f32;
@group(0) @binding(5) var<uniform> arch: f32;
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
    // Measure the perpendicular distance to the ray without subtracting nearly equal positions.
    let lateral = cross(c,d);
    var h: f32 = 1.0-dot(lateral,lateral)/a;
    if (h>0.0) {
        let chord = sqrt(h/a);
        var s: f32 = t-chord;
        if (s>0.0001 && s<depth) {
            depth = s;
            uvw = cross(lateral,d)/a-d*chord;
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

// The gaze follows a point on the path in front of each toy.
fn cub(p: vec3f,s: f32,fur: vec3f,species: f32,id: f32) {
    if (!visible(p,s*1.97)) { return; }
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
        ball(foot,s*0.282,fur,0.0);
        oval(c+s*vec3f(0.65*side,-0.96+0.13*side*sin(ww_phase*2.0+id)*bounce,-0.2),s*vec3f(0.207,0.43,0.26),fur,0.0);
        var e: vec3f = c+s*vec3f(0.69*side,0.61,0.061);
        if (species==1.0) {
            e.y += 0.32*s;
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
    var q: vec2f = vec2f(uvw.x+0.147*sign((eye+ray*depth).x),uvw.y-0.138);
    var u: vec2f = vec2f(abs(q.x),q.y);
    var c: vec3f = base;
    var frost: vec3f = vec3f(1.0,0.89,0.83);
    var mask: f32 = length((u-vec2f(0.291,0.0))*vec2f(1.631,1.51));
    if (species>0.5 || (species==0.0 && base.g>0.67)) { c = mix(frost,c,smoothstep(0.91,1.01,mask)); }
    var muzzle: f32 = length((u-vec2f(0.067,-0.23))*vec2f(3.73,3.92));
    c = mix(frost,c,smoothstep(0.86,1.03,muzzle));
    c = mix(c,vec3f(1.0,0.09,0.36),1.0-smoothstep(0.10,0.143,length(u-vec2f(0.58,-0.23))));
    var mouth: f32 = length((q+vec2f(0.0,0.339))*vec2f(4.627,4.81));
    if (mouth<1.0 && q.y< -0.203+0.251*u.x) {
        c = mix(vec3f(0.94,0.06,0.19),vec3f(0.17,0.014,0.05),smoothstep(-0.438,-0.36,q.y));
    }
    if (length((q+vec2f(0.0,0.096))*vec2f(1.0,1.51))<0.084) { c = vec3f(0.111,0.027,0.10); }
    var lens: vec2f = (u-vec2f(0.409,0.061))/vec2f(0.276,0.333);
    if (length(lens)<1.0) { return eyes(lens,palette(0.081+0.19*species)); }
    return c;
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
        var c: vec3f = p+r*vec3f(0.469*(f32(i)-2.0),0.616*cellValue(k),-0.319);
        ball(c,r*(0.473+0.27*cellValue(k*3.21)),foam,5.0);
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
    var radius: f32 = 0.114+0.157*cellValue(key+0.54);
    var d: f32 = petal(q/radius);
    var star: f32 = (1.0-smoothstep(-0.034,0.061,d))+0.399*exp(-47.0*dot(q,q));
    return step(0.54,cellValue(key+0.813))*star*smoothstep(0.172,0.29,v.y);
}


fn dolly(p: vec3f,s: f32,hair: vec3f,costume: vec3f,id: f32) {
    if (!visible(p,s*2.09)) { return; }
    var c: vec3f = p+vec3f(0.0,s*bounce*0.083*cos(ww_phase+id),0.0);
    var ivory: vec3f = vec3f(1.0,0.92,0.81);
    oval(c-vec3f(0.0,s*1.04,0.0),s*vec3f(0.71,0.77,0.60),costume,0.0);
    oval(c-s*vec3f(0.0,1.16,0.16),s*vec3f(0.57,0.62,0.5),ivory,0.0);
    oval(c,s*vec3f(1.0,0.91,0.92),hair,0.0);
    oval(c-s*vec3f(0.0,0.09,0.39),s*vec3f(0.88,0.74,0.69),ivory,13.0);
    oval(c+s*vec3f(0.0,0.59,-0.49),s*vec3f(0.84,0.381,0.531),hair,0.0);
    oval(c+s*vec3f(0.07,0.53,-0.714),s*vec3f(0.426,0.391,0.401),hair,0.0);
    for (var j: i32 =0;j<2;j++) {
        var side: f32 = 2.0*f32(j)-1.0;
        var bun: vec3f = c+s*vec3f(side*0.991,0.463,0.14);
        oval(bun,s*vec3f(0.52,0.71,0.71),hair,0.0);
        ball(bun+s*vec3f(-side*0.29,0.387,-0.451),0.239*s,vec3f(0.99,0.08,0.49),0.0);
        oval(c+s*vec3f(0.71*side,-1.09+side*0.13*bounce*sin(ww_phase*2.0+id),0.04),s*vec3f(0.201,0.46,0.27),ivory,0.0);
        ball(c+s*vec3f(0.43*side,-1.51,-0.48),0.28*s,costume,0.0);
    }
}
fn dollface(base: vec3f) -> vec3f {
    if (uvw.z>0.0) { return base; }
    var q: vec2f = vec2f(abs(uvw.x),uvw.y);
    var eyeUV: vec2f = (q-vec2f(0.433,0.062))/vec2f(0.286,0.362);
    if (length(eyeUV)<1.0) { return eyes(eyeUV,vec3f(0.37,0.10,0.19)); }
    if (length((q-vec2f(0.68,-0.30))*vec2f(1.0,1.11))<0.15) { return vec3f(1.0,0.19,0.37); }
    if (length((q+vec2f(0.0,0.317))*vec2f(4.877,4.811))<1.0 && q.y< -0.181+0.15*q.x) {
        return mix(vec3f(1.0,0.09,0.21),vec3f(0.17,0.02,0.04),smoothstep(-0.421,-0.357,q.y));
    }
    if (length((q+vec2f(0.0,0.079))*vec2f(1.0,1.52))<0.042) { return vec3f(0.27,0.061,0.085); }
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

fn palm(p: vec3f,s: f32) {
    if (!visible(p+vec3f(0.0,s*0.66,0.0),s*0.937)) { return; }
    var tip: vec3f = p+vec3f(0.0,s,0.0);
    pillar(p,s,0.044*s,vec3f(0.62,0.29,0.07));
    ball(tip,s*0.098,vec3f(0.81,0.391,0.071),0.0);
    if (!visible(tip,s*0.713)) { return; }
    // Use tangent frames to join two leaves along each arcing frond.
    var origin: vec3f =eye;
    var look: vec3f =ray;
    for (var i: i32 =0;i<7;i++) {
        var a: f32 =f32(i)*0.897598;
        var d: vec3f =vec3f(cos(a),0.0,sin(a));
        var side: vec3f =vec3f(-d.z,0.0,d.x);
        var rise: f32 =0.151+0.044*cos(3.0*a);
        var first: vec3f =tip;
        for (var j: i32 =0;j<2;j++) {
            var last: vec3f =tip+s*(d*0.226+vec3f(0.0,rise,0.0));
            if (j==1) { last=tip+s*(d*0.593+vec3f(0.0,-0.079+0.067*sin(2.0*a),0.0)); }
            var axis: vec3f =normalize(last-first);
            var up: vec3f =cross(side,axis);
            var v: vec3f =origin-0.5*(first+last);
            eye=vec3f(dot(v,axis),dot(v,up),dot(v,side));
            ray=vec3f(dot(look,axis),dot(look,up),dot(look,side));
            var previous: f32 =depth;
            oval(vec3f(0.0),vec3f(0.5*length(last-first)+0.049*s,s*0.044,s*0.093),vec3f(0.027,0.743-0.121*f32(j),0.327),6.0);
            if (depth<previous) { n=n.x*axis+n.y*up+n.z*side; }
            first=last;
        }
    }
    eye=origin;
    ray=look;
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

fn grandstand() {
    if (meets(vec3f(0.0,0.77,3.73),vec3f(1.51,0.611,1.56))) {
    for (var j: i32 =0;j<23;j++) {
        var k: f32 =f32(j);
        var h: f32 =cellValue(k+0.53);
        var signX: f32 =sign(h-0.5);
        var x: f32 =signX*(0.37+0.84*cellValue(k+0.69));
        var z: f32 =2.49+2.49*cellValue(k+1.03);
        if (abs((x-eye.x)*ray.z-(z-eye.z)*ray.x)>0.417) { continue; }
        var y: f32 =0.39+0.149*(z-2.54)+0.36*cellValue(k+0.723);
        var s: f32 =0.067+0.094*cellValue(k+1.27);
        var c: vec3f =vec3f(x,y,z);
        if (!visible(c,0.417)) { continue; }
        imp(c,s,k,palette(cellValue(k+0.34)));
        if (cellValue(k+0.172)<0.54) {
            var p: vec3f =c+vec3f(0.153*signX,-0.073,-0.129);
            garland(p,0.046+0.047*cellValue(k+0.817),k);
        } else {
            ball(c+vec3f(-0.072*signX,-0.091,0.037),0.094,palette(k*0.717),0.0);
        }
    }
    }
    if (!meets(vec3f(-2.981,1.63,5.31),vec3f(2.41,1.961,2.13)) &&
        !meets(vec3f(2.981,1.63,5.31),vec3f(2.41,1.961,2.13))) { return; }
    for (var j: i32 =0;j<17;j++) {
        var k: f32 =f32(j);
        var h: f32 =cellValue(k+0.631);
        var signX: f32 =sign(h-0.5);
        var x: f32 =signX*(1.29+3.41*cellValue(k+0.917));
        var z: f32 =3.97+2.718*cellValue(k+1.91);
        if (abs((x-eye.x)*ray.z-(z-eye.z)*ray.x)>0.917) { continue; }
        var y: f32 =1.14+1.871*cellValue(k+1.61);
        var s: f32 =0.217+0.249*cellValue(k+0.38);
        var p: vec3f =vec3f(x,y,z);
        if (!meets(vec3f(x,y*0.5,z),vec3f(0.671,y*0.51+s,0.831))) { continue; }
        ww_crate(vec3f(x,y*0.5,z),vec3f(0.219,y*0.5,0.38),palette(h)*0.59,9.0);
        ball(p,s,palette(cellValue(k+0.137)),7.0);
        for (var i: i32 =0;i<4;i++) {
            var u: f32 =f32(i);
            var c: vec3f =vec3f(x+0.26*sin(u*3.91),0.61+0.19*u,z-0.39);
            ball(c,s*0.61,palette(h+u*0.23),0.0);
        }
    }
}

fn crystalStage() {
    var spire: vec3f =vec3f(1.011,2.761,5.29);
    if (!meets(spire-vec3f(0.0,0.846,0.0),vec3f(0.81,1.011,0.783))) { return; }
    for (var j: i32 =0;j<4;j++) {
        var face: vec3f =vec3f(0.0,0.389,-1.0);
        if (j==1) { face.z=1.0; }
        if (j>=2) { face=vec3f(2.0*f32(j)-5.0,0.389,0.0); }
        var den: f32 =dot(face,ray);
        if (den>= -0.0001) { continue; }
        var t: f32 =dot(face,spire-eye)/den;
        if (t<=0.0 || t>depth) { continue; }
        var a: vec3f =eye+ray*t-spire;
        var width: f32 = -a.y*0.389;
        if (a.y>0.0 || a.y< -1.76 || max(abs(a.x),abs(a.z))>width+0.0001) { continue; }
        depth=t;
        var f: vec3f =a/max(0.001,width);
        var line: f32 =dot(f,face.zxy);
        n=normalize(face);
        uvw=vec3f(f.x+f.z,f.y,line);
        dye=vec3f(0.113,0.043,0.217);
        finish=4.0;
    }
}

fn baubles() {
    if (!meets(vec3f(0.0,0.633,3.311),vec3f(0.47,0.658,1.689))) { return; }
    for (var i: i32 =0;i<19;i++) {
        var k: f32 =f32(i);
        var t: f32 =fract((k+0.61)/19.0-advance);
        var z: f32 =1.98+t*2.831;
        var y: f32 =0.229+0.209*(z-1.91)+0.061*cellValue(k);
        var side: f32 =sign(cellValue(k+1.371)-0.5);
        var x: f32 =side*(0.167+0.029*z);
        var r: f32 =(0.026+0.032*cellValue(k+0.277))*smoothstep(0.0,0.081,t)*(1.0-smoothstep(0.919,1.0,t));
        if (r<0.0001) { continue; }
        var p: vec3f =vec3f(x,y,z);
        if (!visible(p,r*2.91)) { continue; }
        if (i<7) {
            garland(p,r,k);
        } else {
            ball(p,r,palette(k*0.761),0.0);
            var a: vec3f =p+vec3f(side*r*0.641,0.861*r,0.0);
            ball(a,r*0.46,vec3f(1.0,0.73,0.137),0.0);
        }
    }
}
fn balloonTrim() {
    if (!meets(vec3f(0.0,0.279,1.84),vec3f(1.1,0.33,0.337))) { return; }
    for (var j: i32 =0;j<7;j++) {
        var k: f32 =f32(j);
        var x: f32 =1.821*(fract(k/7.0+advance)-0.5);
        var r: f32 =(0.161+0.147*cellValue(k+0.071))*(1.0-smoothstep(0.611,0.911,abs(x)));
        if (r<0.001) { continue; }
        var c: vec3f =vec3f(x,r*0.721,1.719+0.191*cellValue(k+0.413));
        if (!visible(c,r*1.36)) { continue; }
        ball(c,r,palette(cellValue(k+0.173)),0.0);
        var p: vec3f =c+vec3f(0.23,0.83,-0.51)*r;
        ball(p,r*0.186,palette(k*0.23),0.0);
        ball(p-vec3f(0.467*r,0.0,0.0),r*0.186,palette(k*0.23),0.0);
    }
}
fn gem(p: vec3f,s: f32,id: f32) {
    if (!visible(p,1.14*s)) { return; }
    var h: f32 = cellValue(id);
    if (h>0.77) {
        for (var a: i32 =0;a<6;a++) {
            var k: f32 = f32(a);
            var r: f32 = s*(0.66-0.089*k);
            var c: vec3f = p+s*vec3f(0.12*cos(k),0.22*k-0.54,0.14*sin(k));
            oval(c,vec3f(r,0.23*s,r),ribbon(k*0.14),0.0);
        }
    } else if (h<0.113) {
        imp(p,s*0.641,id,palette(h+0.431));
    } else {
        ball(p,s*0.781,palette(h),0.0);
        for (var i: i32 =0;i<3;i++) {
            var k: f32 = f32(i)+id*7.17;
            var c: vec3f = p+s*(vec3f(cellValue(k),cellValue(k+0.13),cellValue(k+0.31))-vec3f(0.5))*1.4;
            ball(c,s*0.31,palette(cellValue(k+0.73)),0.0);
        }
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
fn catEars(p: vec3f,s: f32,coat: vec3f) {
    for (var i: i32 =0;i<2;i++) {
        var side: f32 =2.0*f32(i)-1.0;
        var root: vec3f =p+s*vec3f(0.714*side,0.667,-0.319);
        var tip: vec3f =p+s*vec3f(1.047*side,1.252,-0.291);
        taper(root,tip,s*0.376,s*0.083,coat,0.0);
        taper(root+s*vec3f(-0.023*side,0.044,-0.217),tip+s*vec3f(-0.043*side,-0.141,-0.107),s*0.219,s*0.053,vec3f(0.51,0.017,0.116),0.0);
    }
}
fn gatekeepers() {
    if (meets(vec3f(0.0,0.987,3.56),vec3f(0.987,0.533,0.49))) {
        for(var j: i32 =0;j<2;j++) {
            var side: f32 =2.0*f32(j)-1.0;
            var color: vec3f =vec3f(1.0,0.55,0.551);
            if (j==0) { color=vec3f(1.0,0.77,0.07); }
            var p: vec3f =vec3f(0.411*side,0.946+0.017*side,3.397+0.031*side);
            var size: f32 =0.161;
            if (visible(p,size*2.37)) {
                oval(p,size*vec3f(1.093,0.927,0.93),color,11.0);
                oval(p-size*vec3f(0.0,0.931,0.0),size*vec3f(0.743,0.95,0.617),color,0.0);
                catEars(p,size*0.896,color);
                ball(p-size*vec3f(0.0,0.84,0.593),size*0.271,vec3f(0.971,0.071,0.183),0.0);
                for(var i: i32 =0;i<2;i++) {
                    var t: f32 =2.0*f32(i)-1.0;
                    ball(p+size*vec3f(t*0.631,-0.721,-0.271),size*0.27,vec3f(0.99,0.807,0.67),0.0);
                }
            }
        }
    }
    if (meets(vec3f(0.073,1.591,5.033),vec3f(1.179,0.831,0.917))) {
        for(var j: i32 =0;j<5;j++) {
            var k: f32 =f32(j);
            var p: vec3f =vec3f(-0.881+0.391*k,1.051+0.103*cellValue(k+0.31),4.819);
            if (!visible(p,0.517)) { continue; }
            if (j!=2) { ww_crate(p-vec3f(0.0,0.147,0.0),vec3f(0.189,0.144,0.141),palette(k*0.241),9.0); }
            imp(p+vec3f(0.0,0.087,0.0),0.103,k,palette(k*0.131));
        }
    }
}
fn candyBank() {
    if (!meets(vec3f(0.0,0.678,3.88),vec3f(1.97,1.01,2.64))) { return; }
    var invZ: f32 =1.0/max(0.04,abs(ray.z));
    var stepBase: f32 =floor(10.0*advance);
    for (var j: i32 =0;j<20;j++) {
        var row: f32 = f32(j)+stepBase;
        var k: f32 = row-10.0*advance;
        var z: f32 = 1.74+0.22*k;
        if (z-eye.z>depth+0.51) { break; }
        var t: f32 = clamp((z-eye.z)/max(0.07,abs(ray.z))*sign(ray.z),0.0,depth);
        var q: vec2f = eye.xy+ray.xy*t;
        var reach: f32 =0.329*invZ;
        if (abs(q.x)>1.713+reach && abs(q.x)>abs(eye.x) && ray.z>0.071) { break; }
        if (q.y>0.696+0.17*(z-1.941)+reach || abs(q.x)>1.707+reach) { continue; }
        var ww_offset: f32 = 0.17*(z-1.941);
        var side: f32 = sign(q.x);
        var key: f32 = row-10.0*floor(row/10.0);
        var h: f32 = 22.0*step(0.0,side)+key;
        var front: f32 = 1.0-smoothstep(1.48,3.29,k);
        var fade: f32 = smoothstep(-1.0,0.0,k)*(1.0-smoothstep(17.0,19.0,k));
        var lo: f32 = max(0.0,ceil((abs(q.x)-0.441-reach)/0.31));
        var hi: f32 = min(4.0,floor((abs(q.x)-0.172+reach)/0.31));
        for (var i: i32 =i32(lo);i<=i32(hi);i++) {
            var id: f32 = h+f32(i)*51.0;
            var x: f32 = 0.29+f32(i)*0.31+0.148*cellValue(id+0.18);
            if (abs(abs(q.x)-x)>reach+0.129) { continue; }
            var y: f32 = 0.131+0.069*x+ww_offset+0.206*cellValue(id+0.71);
            var r: f32 = 0.12+0.13*cellValue(id+0.43);
            x-=0.117*front;
            r+=0.094*front;
            y-=0.17*front;
            if (i==0) { x=mix(x,0.226,front); r=mix(r,0.171,front); }
            r*=fade;
            if (r<0.001) { continue; }
            if (abs(abs(q.x)-x)>r+0.42) { continue; }
            gem(vec3f(side*x,y,z),r,id);
        }
    }
}

fn parade() {
    balloonTrim();
    candyBank();
    gatekeepers();
    if (meets(vec3f(-0.24,0.89,5.399),vec3f(0.741,0.431,0.748))) {
        for (var i: i32 =0;i<5;i++) {
            var k: f32 =f32(i);
            var width: f32 =0.639-0.031*k;
            oval(vec3f(-0.24,0.63+0.109*k,5.479),vec3f(width,0.137,width),palette(k*0.139),0.0);
        }
        for (var i: i32 =0;i<5;i++) {
            var k: f32 =f32(i);
            garland(vec3f(-0.639+0.19*k,0.967+0.063*cos(k*2.91),5.04),0.073,k);
        }
    }
    crystalStage();
    baubles();
    dolly(vec3f(-0.201,1.967,5.489),0.475,vec3f(0.01,0.24,0.84),vec3f(0.9,0.7,0.72),0.76);
    if (meets(vec3f(0.0,1.381,4.19),vec3f(1.81,1.66,2.19))) {
    for (var j: i32 =0;j<10;j++) {
        var k: f32 = f32(j);
        var h: f32 = cellValue(k);
        var side: f32 = 2.0*step(0.5,h)-1.0;
        var s: f32 = 0.101+0.089*cellValue(k+0.35);
        var p: vec3f = vec3f(side*(0.53+0.511*cellValue(k+0.71)),0.52+0.29*cellValue(k+0.13),3.51+1.36*cellValue(k+2.17));
        var coat: vec3f = palette(cellValue(k+0.82));
        var species: f32 = floor(h*2.99);
        if (j==0) { p=vec3f(-0.633,0.777,2.64); s=0.203; coat=vec3f(1.0,0.54,0.02); species=2.0; }
        if (j==1) { p=vec3f(0.611,0.811,2.71); s=0.208; coat=vec3f(0.012,0.71,0.69); species=0.0; }
        if (j==2) { p=vec3f(-1.039,2.29,5.71); s=0.393; coat=vec3f(1.0,0.65,0.02); species=0.0; }
        if (j==3) { p=vec3f(0.389,1.041,4.611); s=0.247; coat=vec3f(0.14,0.83,0.81); species=0.0; }
        if (j==4) { p=vec3f(0.881,0.87,3.47); s=0.186; coat=vec3f(1.0,0.37,0.61); species=1.0; }
        if (j==5) { p=vec3f(-0.40,0.752,3.62); s=0.184; coat=vec3f(1.0,0.68,0.03); species=0.0; }
        cub(p,s,coat,species,k);
    }
    }
    rainbow(vec3f(0.11,2.33,8.63),1.71,1.27*arch,1.39,0.489);
    for (var i: i32 =0;i<2;i++) {
        var side: f32 = 2.0*f32(i)-1.0;
        rainbow(vec3f(2.74*side+0.06,1.47,5.92),2.06,(1.49+side*0.096)*arch,0.84,0.58);
        tuft(vec3f(0.87*side,2.931+side*0.119,7.17),0.528,side);
        palm(vec3f(side*(0.759+0.013*side),0.437,4.49),0.881+0.209*side);
        bloom(vec3f(side*1.11,1.644+0.189*side,4.71),0.329,palette(0.31+0.07*side),side);
        ww_crate(vec3f(-1.39*side,0.8,5.87),vec3f(0.48,0.8,0.43),palette(side*0.69),8.0);
    }
    if (meets(vec3f(0.0,0.621,4.37),vec3f(0.87,0.681,2.947))) {
    for (var i: i32 =0;i<6;i++) {
        var j: f32 =f32(i);
        var z: f32 =2.73+0.451*j;
        var y: f32 =0.13+0.096*j;
        ww_crate(vec3f(0.0,y*0.5,z),vec3f(0.49+0.064*j,y*0.5,0.226),palette(j*0.42),9.0);
    }
    var tread: f32 = 0.195+march*0.091;
    // Each stair carries its own color and passengers along the incline.
    var walk: f32 = 10.0*advance;
    for (var j: i32 =0;j<19;j++) {
        var number: f32 = f32(j)+floor(walk);
        var ticket: f32 = number-10.0*floor(number/10.0);
        var u: f32 = number-walk;
        var z: f32 = 1.93+u*tread;
        if (z-eye.z>depth+0.4) { break; }
        var span: f32 = (z-eye.z)*ray.x+eye.x*ray.z;
        if (abs(span)>0.591) { continue; }
        var weight: f32 = smoothstep(-1.0,0.03,u)*(1.0-smoothstep(16.0,18.0,u));
        var y: f32 = (0.091+0.177*(z-1.91))*weight;
        if (y<=0.001) { continue; }
        var width: f32 = 0.141+z*0.037;
        var lamp: f32 =0.771+0.236*cos(ticket*0.62831853);
        var stepTint: vec3f = mix(ribbon(ticket*0.1+0.57),ribbon(lamp),0.703);
        ww_crate(vec3f(0.0,y*0.5,z),vec3f(width,y*0.5,tread*0.501),stepTint,8.0);
        var side: f32 = 2.0*step(4.5,ticket)-1.0;
        if (fract(ticket*0.2)<0.012) {
            var size: f32 = (0.079+0.013*side)*weight;
            var p: vec3f = vec3f(0.031*side,y+size*1.039,z);
            imp(p,size,ticket,palette(0.421+0.316*side));
        } else {
            var p: vec3f = vec3f(width*side*0.79,y+0.026*weight,z);
            ball(p,0.036*weight,vec3f(1.0,0.611,0.024),0.0);
        }
    }
    }
    if (ray.y>0.033 || eye.y>2.0) {
        for (var i: i32 =0;i<13;i++) {
            var j: f32 = f32(i);
            var x: f32 = 9.1*(fract(cellValue(j)+advance)-0.5);
            var p: vec3f = vec3f(x,2.53+1.61*cellValue(j+0.273),5.24+1.4*cellValue(j+0.33));
            ball(p,(0.059+0.13*cellValue(j+0.86))*(1.0-smoothstep(4.01,4.55,abs(x))),vec3f(0.27,0.62,0.99),7.0);
        }
    }
    grandstand();
}

fn frame() -> vec3f {
    depth=31.0;
    finish= -1.0;
    if (eye.y>0.0 && ray.y< -0.001) { depth=min(31.0,-eye.y/ray.y); }
    parade();
    var c: vec3f = mix(vec3f(0.99,0.48,0.27),vec3f(0.043,0.071,0.29),smoothstep(-0.11,0.32,ray.y));
    c = mix(c,vec3f(0.084,0.01,0.089),smoothstep(0.26,0.511,ray.y));
    c += glow*vec3f(1.97,1.17,0.36)*constellation(ray);
    if (finish>=0.0) {
        var pigment: vec3f = dye;
        if (finish>=15.0) { pigment=features(dye,eye+depth*ray); }
        else if (finish>=10.0) { pigment=smile(dye); }
        if (finish==13.0) { pigment=dollface(dye); }
        if (finish==4.0) {
            var line: f32 =uvw.x*24.0;
            var crease: f32 =smoothstep(0.81,0.99,cos(line));
            var gemTint: vec3f =ribbon(0.21*uvw.x+0.41);
            pigment+=0.38*gemTint*crease+vec3f(0.81,0.47,0.169)*smoothstep(0.979,0.997,cos(line*0.31));
        }
        if (finish==6.0) {
            var spine: f32 =1.0-smoothstep(0.07,0.18,abs(uvw.z));
            pigment+=vec3f(0.082,0.196,0.101)*cos(28.0*uvw.x-4.9*abs(uvw.z))+spine*vec3f(0.071,0.151,0.039);
        }
        if (finish==7.0) { pigment=ribbon(dot(uvw,vec3f(0.40,0.119,0.21))); }
        if (finish==8.0) {
            pigment += glow*vec3f(0.51,0.29,0.36)*smoothstep(0.85,0.99,abs(uvw.z));
            pigment += vec3f(0.13)*smoothstep(0.91,0.98,cos(uvw.x*18.9));
            if (uvw.y>0.999) {
                var gold: f32 = 1.0-smoothstep(-0.03,0.086,petal(vec2f(3.61*uvw.x,-1.91*uvw.z)));
                pigment = mix(pigment,vec3f(1.43,0.821,0.19),0.86*gold);
                pigment += glow*vec3f(0.43,0.27,0.201)*smoothstep(0.77,0.91,abs(uvw.x));
            }
        }
        if (finish==8.0) {
            var edge: f32 = max(abs(uvw.z),abs(uvw.x));
            var tube: vec3f = mix(vec3f(0.16,0.841,1.0),vec3f(1.0,0.41,0.793),smoothstep(-0.81,0.71,uvw.x));
            pigment+=glow*tube*smoothstep(0.714,0.968,edge);
        }
        if (finish==9.0) {
            pigment+=vec3f(0.56,0.13,0.19)*smoothstep(0.936,0.97,cos(21.7*uvw.y));
        }
        c = plastic(pigment,n,normalize(vec3f(0.55,0.93,-0.32)),1.17);
        var edge: f32 = 1.0-clamp(-dot(n,ray),0.0,1.0);
        c += glow*vec3f(0.93,0.521,0.174)*edge*edge*(0.693+0.307*edge);
        if (finish==2.0) { c+=dye*0.32+glow*vec3f(0.139,0.07,0.183); }
        if (finish==5.0) { c+=glow*vec3f(0.371,0.241,0.091); }
        var pos: vec3f = eye+ray*depth;
        var ao: f32 = mix(0.68,1.0,smoothstep(-0.451,0.41,n.y));
        ao *= 0.81+0.19*smoothstep(0.31,1.74,pos.y);
        if (finish>9.0) { ao=mix(ao,1.0,0.42); }
        if (finish==8.0) { ao*=0.93; }
        c*=ao;
        var ww_shade: f32 =0.497+0.503*smoothstep(-0.441,0.471,n.y);
        c*=mix(ww_shade,1.0,smoothstep(0.93,2.48,pos.y));
        var fill: f32 =0.661+0.339*smoothstep(-0.4,0.241,n.x+0.41*n.y);
        c*=fill;
        var approach: f32 =1.0-smoothstep(0.137,0.56,abs(pos.x));
        c*=1.0-0.176*(1.0-approach)*(1.0-smoothstep(0.399,1.119,pos.y));
        c+=glow*vec3f(0.313,0.079,0.416)*approach*(1.0-smoothstep(0.411,1.071,pos.y));
        c+=glints(n,gloss*0.521);
        c+=glow*vec3f(0.47,0.219,0.081)*edge*edge*smoothstep(-0.32,0.31,n.y);
    } else if (depth<31.0) {
        var p: vec3f =eye+ray*depth;
        c=vec3f(0.19,0.061,0.21)+0.21*ribbon(0.314*p.x+0.523)*exp(-depth*0.23);
    }
    c += glow*vec3f(1.191,0.89,0.371)*(stars(ray.xy*16.9,0.18)+0.391*stars(ray.xy*36.43,0.761));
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
    var ahead: vec3f = normalize(vec3f(0.0,-0.046,1.0));
    var up: vec3f = vec3f(0.0,ahead.z,-ahead.y);
    var shift: vec3f = vec3f(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3f(0.0,1.57,0.0)+shift*1.08;
    var ww_local: vec3f = vec3f(uv*viewTanHalfFov*2.0,-1.0);
    var ww_dir: vec3f = vec3f(dot(viewMatrix[0].xyz,ww_local),dot(viewMatrix[1].xyz,ww_local),dot(viewMatrix[2].xyz,ww_local));
    ray = normalize(vec3f(ww_dir.x,0.0,0.0)+ww_dir.y*up-ww_dir.z*ahead);
    var color: vec3f = frame();
    var excess: vec3f = max(color-vec3f(0.82),vec3f(0.0));
    color = min(color,vec3f(0.82))+excess*0.18/(excess+vec3f(0.18));
    return nmCompositeAlpha(vec4f(color,1.0),fragPos.xy);
}
