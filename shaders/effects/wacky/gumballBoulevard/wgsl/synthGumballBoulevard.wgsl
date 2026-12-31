@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> travel: f32;
@group(0) @binding(3) var<uniform> bounce: f32;
@group(0) @binding(4) var<uniform> mirror: f32;
@group(0) @binding(5) var<uniform> sun: f32;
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
    var mid: vec3f = (p-eye)*(2.0*step(vec3f(0.0),ray)-vec3f(1.0))*inv;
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
fn ww_crate(p: vec3f,axes: vec3f,pigment: vec3f,kind: f32) {
    var v: vec3f = eye-p;
    var inv: vec3f = vec3f(1.0)/max(abs(ray),vec3f(0.00001));
    var base: vec3f = -v*(2.0*step(vec3f(0.0),ray)-vec3f(1.0))*inv;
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

// The gaze follows a point on the path in front of each toy.
fn cub(p: vec3f,s: f32,fur: vec3f,species: f32,id: f32) {
    if (!visible(p,s*1.97)) { return; }
    var hop: f32 = bounce*0.116*(1.0+sin(ww_phase*2.0+id*12.0));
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
    var q: vec2f = vec2f(uvw.x+0.189*sign((eye+ray*depth).x),uvw.y-0.138);
    var u: vec2f = vec2f(abs(q.x),q.y);
    var c: vec3f = base;
    var frost: vec3f = vec3f(1.0,0.89,0.83);
    var mask: f32 = length((u-vec2f(0.291,0.0))*vec2f(1.631,1.51));
    if (species>0.5 || (species==0.0 && base.g>0.67)) { c = mix(frost,c,smoothstep(0.91,1.01,mask)); }
    var muzzle: f32 = length((u-vec2f(0.067,-0.23))*vec2f(3.73,3.92));
    c = mix(frost,c,smoothstep(0.86,1.03,muzzle));
    c = mix(c,vec3f(1.0,0.09,0.36),1.0-smoothstep(0.10,0.143,length(u-vec2f(0.58,-0.23))));
    var mouth: f32 = length((q+vec2f(0.0,0.339))*vec2f(4.219,4.41));
    if (mouth<1.0 && q.y< -0.203+0.251*u.x) {
        c = mix(vec3f(0.94,0.06,0.19),vec3f(0.17,0.014,0.05),smoothstep(-0.438,-0.36,q.y));
    }
    if (length((q+vec2f(0.0,0.096))*vec2f(1.0,1.51))<0.084) { c = vec3f(0.111,0.027,0.10); }
    var lens: vec2f = (u-vec2f(0.409,0.061))/vec2f(0.276,0.333);
    if (length(lens)<1.0) { return eyes(lens,palette(0.081+0.19*species)); }
    return c;
}

fn tuft(p: vec3f,r: f32,ww_seed: f32) {
    if (!visible(p,1.86*r)) { return; }
    var foam: vec3f = vec3f(1.0,0.611,0.767);
    oval(p,r*vec3f(1.35,0.57,0.78),foam,5.0);
    for (var i: i32 =0;i<5;i++) {
        var k: f32 = f32(i)+ww_seed;
        var c: vec3f = p+r*vec3f(0.496*(f32(i)-2.0),0.39*cellValue(k),-0.319);
        ball(c,r*(0.419+0.18*cellValue(k*3.21)),foam,5.0);
    }
}

fn stars(uv: vec2f,id: f32) -> f32 {
    var p: vec2f = floor(uv);
    var v: vec2f = (fract(uv)-vec2f(0.5))*2.0;
    var k: f32 = cellValue(137.0*p.x+p.y+id);
    if (k<0.82) { return 0.0; }
    var q: vec2f = abs(v+vec2f(cellValue(k*11.0)-0.5,cellValue(k*26.0)-0.5));
    var r: f32 = dot(q,q);
    var pulse: f32 = 0.17+0.61*(1.0+cos(ww_phase*2.0+k*93.0));
    var core: f32 = 1.0-smoothstep(0.0,0.089,r);
    var spikes: f32 = (1.0-smoothstep(0.0,0.059,min(q.x,q.y)))*(1.0-smoothstep(0.0,0.253,r));
    return pulse*(core*0.719+spikes*0.81);
}

fn jawbreaker(base: vec3f,coord: vec3f) -> vec3f {
    var band: f32 = coord.y+0.54*coord.x;
    var paint: vec3f = mix(base,vec3f(1.0,0.23,0.05),smoothstep(-0.04,0.0,-band));
    paint = mix(paint,vec3f(0.38,0.07,0.14),1.0-smoothstep(0.0,0.037,abs(band)));
    paint += vec3f(0.97,0.59,0.18)*(1.0-smoothstep(0.0,0.04,abs(band-0.045)));
    return paint;
}
fn glazing(body: vec3f) -> vec3f {
    var q: vec2f = uvw.xy;
    if (abs(uvw.x)>0.99) { q=uvw.zy; }
    var tile: vec2f = q*vec2f(1.0,1.51)+vec2f(0.031,0.061);
    var f: vec2f = abs(fract(tile)-vec2f(0.5));
    var pane: f32 = length(max(f-vec2f(0.19,0.159),vec2f(0.0)));
    var shine: f32 = 1.0-smoothstep(0.013,0.173,pane);
    var outline: f32 = 1.0-smoothstep(0.019,0.093,abs(pane-0.149));
    var light: vec3f =mix(vec3f(1.0,0.47,0.117),vec3f(0.081,0.783,1.021),step(0.0,q.x*q.y));
    light*=0.51+0.67*cellValue(14.0*floor(tile.x)+floor(tile.y));
    var shell: vec3f =body*(0.417+0.113*cos(8.1*q.y))+vec3f(0.059,0.017,0.09);
    return mix(shell,light,shine*0.747)+outline*vec3f(0.361,0.131,0.061);
}

fn period() -> f32 {
    return 11.91+5.68*travel;
}

fn stall(p: vec3f,id: f32) {
    var h: f32 = 0.311+1.357*cellValue(id);
    if (!visible(p+vec3f(0.0,h*0.81,0.0),max(1.531,h*1.14+0.86))) { return; }
    var pigment: vec3f = palette(cellValue(id+1.73));
    ww_crate(p+vec3f(0.0,h*0.5,0.0),vec3f(0.39,h*0.5,0.46),pigment,4.0);
    ww_crate(p+vec3f(0.0,h,0.0),vec3f(0.43,0.069,0.5),pigment,0.0);
    if (cellValue(id+0.111)<0.57) {
        oval(p+vec3f(0.0,h+0.074,0.0),vec3f(0.439,0.296,0.517),palette(cellValue(id+0.319)),0.0);
    }
    var pole: f32 = 0.51+0.52*cellValue(id+4.32);
    pillar(p+vec3f(0.0,h,0.0),pole,0.022,vec3f(0.98,0.59,0.21));
    ball(p+vec3f(0.0,h+pole,0.0),0.22+0.18*cellValue(id+1.71),palette(cellValue(id+4.63)),6.0);
    var ledge: vec3f = p+vec3f(-0.49*sign(p.x),0.316,0.0);
    ww_crate(ledge,vec3f(0.169,0.317,0.311),palette(id*0.17),4.0);
    if (visible(ledge,0.557)) {
        var cap: vec3f = ledge+vec3f(0.0,0.353,0.0);
        garland(cap,0.163,id+0.473);
        ball(cap+vec3f(-0.113*sign(p.x),0.082,0.111),0.067,palette(id*0.36),7.0);
    }
    for (var i: i32 =0;i<9;i++) {
        var k: f32 = id*13.0+f32(i);
        var c: vec3f = p+vec3f(-sign(p.x)*(0.49+0.381*cellValue(k)),0.12+0.68*cellValue(k+0.32),cellValue(k+0.83)-0.5);
        ball(c,0.07+0.19*cellValue(k+0.39),palette(cellValue(k+1.67)),0.0);
    }
}

fn market(p: vec3f,id: f32) {
    if (!visible(p,0.919)) { return; }
    var side: f32 = sign(p.x);
    var hue: vec3f = palette(cellValue(id+0.147));
    var h: f32 = 0.094+0.269*cellValue(id+0.729);
    ww_crate(p+vec3f(0.0,h*0.5,0.0),vec3f(0.21,h*0.5,0.249),hue,4.0);
    var top: vec3f =p+vec3f(0.0,h,0.0);
    if (cellValue(id+0.111)<0.461) {
        for (var j: i32 =0;j<6;j++) {
            var k: f32 =f32(j);
            var r: f32 =0.211-0.031*k;
            var c: vec3f =top+vec3f(0.036*cos(k*1.411),0.027+0.057*k,0.041*sin(k*1.411));
            oval(c,vec3f(r,0.061,r),ribbon(0.103*k+0.277),0.0);
        }
    } else {
        var c: vec3f =top+vec3f(0.0,0.126,-0.041);
        ball(c,0.131,palette(cellValue(id+0.397)),10.0);
        for (var j: i32 =0;j<2;j++) {
            var x: f32 =2.0*f32(j)-1.0;
            ball(c+vec3f(0.084*x,0.093,0.0),0.049,palette(cellValue(id+0.397)),0.0);
        }
        bonnet(c+vec3f(0.0,0.114,0.013),0.089,id);
    }
    for (var j: i32 =0;j<5;j++) {
        var k: f32 =f32(j)+id;
        var c: vec3f =p+vec3f(-side*(0.137+0.147*cellValue(k+0.139)),0.041+0.107*cellValue(k+1.17),0.47*(cellValue(k+0.413)-0.5));
        ball(c,0.043+0.071*cellValue(k+0.113),palette(cellValue(k+1.751)),0.0);
    }
}
fn trackShadow(p: vec3f) -> f32 {
    var span: f32 =period();
    var z: f32 =(fract(p.z/span+advance))*span;
    var left: vec2f = vec2f(p.x+0.53,z-4.27);
    var right: vec2f =vec2f(p.x-0.24,z-4.14);
    var last: vec2f = vec2f(p.x-0.74,z-3.71);
    var d: f32 =min(dot(left,left)*6.11,min(dot(right,right)*11.19,dot(last,last)*13.391));
    return 0.329+0.671*smoothstep(0.017,1.09,d);
}

fn boulevard() {
    var span: f32 = period();
    var run: f32 = floor(eye.z/span+advance);
    for (var i: i32 =0;i<3;i++) {
        var z: f32 = (run+f32(i)-advance)*span;
        if (ray.z<0.0) { z = (run-f32(i)-advance)*span; }
        // The first bay contains the eye. A close floor hit can still lie inside it.
        if (i>0 && min(abs(z-eye.z),abs(z+span-eye.z))>depth+1.0) { break; }
        rainbow(vec3f(0.0,1.74,z+span*0.77),2.91,1.60,1.04,0.94);
        // Lift the spring line and keep the flight path inside the opening.
        rainbow(vec3f(0.21,1.12,z+span*0.61),1.56,1.06,0.57,0.021);
        var shop: vec3f =vec3f(-0.691,0.163,z+3.517);
        if (visible(shop,0.39)) {
            ww_crate(shop,vec3f(0.177,0.166,0.153),vec3f(0.071,0.971,0.211),0.0);
            for (var k: i32 =0;k<2;k++) {
                var side: f32 =2.0*f32(k)-1.0;
                ball(shop+vec3f(side*0.087,0.047,-0.151),0.043,vec3f(0.981,0.129,0.043),0.0);
                ball(shop+vec3f(side*0.021,-0.047,-0.159),0.022,vec3f(0.981,0.131,0.307),0.0);
            }
            ball(shop+vec3f(0.0,-0.063,-0.159),0.021,vec3f(0.981,0.131,0.307),0.0);
        }
        var nearToys: bool = meets(vec3f(0.0,0.59,z+span*0.49),vec3f(1.79,0.68,span*0.401));
        var airborne: bool = visible(vec3f(-1.267,2.89,z+9.41),1.36);
        var first: i32 = 0;
        var last: i32 = 13;
        if (!nearToys) { first=3; last=4; }
        if (!airborne && !nearToys) { last=0; }
        for (var j: i32 =first;j<last;j++) {
            var k: f32 = f32(j);
            var h: f32 = cellValue(k+1.91);
            var s: f32 = 0.14+0.18*h;
            var p: vec3f = vec3f(sign(h-0.52)*(0.64+0.61*cellValue(k+2.83)),s*1.71,z+span*(0.23+0.59*cellValue(k+0.74)));
            var coat: vec3f = palette(cellValue(k+0.42));
            var species: f32 = floor(2.98*cellValue(k*11.47));
            if (j==0) { p=vec3f(-0.53,0.489,z+4.27); s=0.287; coat=vec3f(1.0,0.54,0.012); species=0.0; }
            if (j==1) { p=vec3f(0.24,0.362,z+4.14); s=0.212; coat=vec3f(0.28,0.10,0.86); species=0.0; }
            if (j==2) { p=vec3f(0.74,0.304,z+3.71); s=0.178; coat=vec3f(1.0,0.78,0.02); species=1.0; }
            if (j==3) { p=vec3f(-1.42,3.06,z+9.41); s=0.577; coat=vec3f(0.89,0.74,1.0); species=2.0; }
            if (j>=8) {
                s=0.103+0.052*h;
                p=vec3f(sign(h-0.49)*(0.62+0.52*cellValue(k+3.09)),s*1.71+0.16*cellValue(k+5.44),z+span*(0.17+0.42*cellValue(k+0.67)));
            }
            cub(p,s,coat,species,k);
            if (j==2 && visible(p,0.36)) {
                var bow: vec3f =p+s*vec3f(0.576,0.529,-0.401);
                ball(bow,0.227*s,vec3f(0.994,0.034,0.346),0.0);
                for (var sideId: i32 =0;sideId<2;sideId++) {
                    var side: f32 =2.0*f32(sideId)-1.0;
                    oval(bow+s*vec3f(0.274*side,0.081*side,0.0),s*vec3f(0.186,0.293,0.197),vec3f(0.967,0.027,0.219),0.0);
                }
            }
        }
        if (meets(vec3f(0.0,4.63,z+span*0.59),vec3f(4.31,2.29,3.97))) {
            for (var j: i32 =0;j<6;j++) {
                var k: f32 = f32(j);
                var side: f32 = 2.0*fract(0.5*k)*2.0-1.0;
                var p: vec3f = vec3f(side*(1.68+cellValue(k+1.03)),3.68+cellValue(k+0.17)*1.89,z+span*(0.49+0.18*cellValue(k)));
                if (j<2) {
                    p = vec3f(side*1.83,3.971+0.137*side,z+9.51);
                    ball(p,0.491,palette(0.66+0.063*side),6.0);
                    if (side<0.0 && visible(p,0.961)) {
                        var knot: vec3f =p-vec3f(0.0,0.493,0.0);
                        ball(knot,0.111,vec3f(0.091,0.691,0.979),0.0);
                        for (var x: i32 =0;x<2;x++) {
                            var ww_dir: f32 =2.0*f32(x)-1.0;
                            oval(knot+vec3f(ww_dir*0.181,0.0,0.031),vec3f(0.176,0.193,0.167),vec3f(0.271,0.071,0.71),0.0);
                        }
                    }
                    pillar(p,1.91,0.009,vec3f(1.0,0.77,0.39));
                } else {
                    tuft(p,0.416+0.43*cellValue(k*3.14),k);
                }
            }
        }
    }
    var stride: f32 = span/24.0;
    var stepZ: f32 = advance*24.0;
    // Clip each market row against the ray segment, including off-axis
    // and broadside views where the line stays in a row for its full length.
    var dirZ: f32 =1.0;
    if (ray.z<0.0) { dirZ= -1.0; }
    var invZ: f32 =1.0/max(abs(ray.z),0.000001);
    var origin: f32 =ceil(dirZ*(eye.z/stride+stepZ)-0.769/stride);
    for (var j: i32 =0;j<48;j++) {
        var row: f32 = dirZ*(origin+f32(j));
        var z: f32 = (row-stepZ)*stride;
        var dz: f32 = (z-eye.z)*dirZ;
        if (dz>min(depth,22.0)*abs(ray.z)+0.769) { break; }
        var t0: f32 =max(0.0,(dz-0.769)*invZ);
        var t1: f32 =min(depth,(dz+0.769)*invZ);
        var nearP: vec2f =eye.xy+ray.xy*t0;
        var farP: vec2f =eye.xy+ray.xy*t1;
        var hi: vec2f =max(nearP,farP);
        var lo: vec2f =min(nearP,farP);
        if (lo.x>2.79 || hi.x< -2.79 || lo.y>3.111 || hi.y< -0.159) {
            if ((nearP.x*ray.x>0.0 && abs(nearP.x)>2.79) || (nearP.y>3.111 && ray.y>0.0) || (nearP.y< -0.159 && ray.y<0.0)) { break; }
            continue;
        }
        var firstSide: i32 =i32(step(0.0,lo.x));
        var lastSide: i32 =i32(step(0.0,hi.x));
        for (var i: i32 =firstSide;i<=lastSide;i++) {
            var side: f32 =2.0*f32(i)-1.0;
            var left: f32 =min(side*lo.x,side*hi.x);
            var right: f32 =max(side*lo.x,side*hi.x);
            var key: f32 =row-24.0*floor(row/24.0)+32.0*f32(i);
            if (fract(key*0.5)<0.1) {
                if (right>0.738) { stall(vec3f(side*(1.88+cellValue(key+0.31)*0.46),0.0,z),key); }
            } else if (right>0.623 && left<1.563 && lo.y<0.811) {
                market(vec3f(side*(1.031+0.267*cellValue(key+0.145)),0.0,z),key);
            }
            if (lo.y<0.213 && left<1.827) {
                for (var a: i32 =0;a<4;a++) {
                    var id: f32 = key+f32(a)*78.0;
                    var x: f32 = side*(0.153+0.44*f32(a)+0.24*cellValue(id+0.331));
                    if (abs((x-eye.x)*ray.z-(z-eye.z)*ray.x)>0.331) { continue; }
                    var r: f32 = 0.036+0.068*cellValue(id+3.14);
                    var c: vec3f = vec3f(x,r,z+0.20*cellValue(id+1.91));
                    var h: f32 = cellValue(id*7.14);
                    if (h>0.78) {
                        c.y*=0.49;
                        ww_crate(c,vec3f(r,0.49*r,r),palette(h*4.0),8.0);
                    } else {
                        ball(c,r,palette(h),6.0*step(0.32,h));
                    }
                }
            }
        }
    }
}

fn skybox(v: vec3f) -> vec3f {
    var c: vec3f = mix(vec3f(1.0,0.82,0.89),vec3f(0.021,0.666,1.0),smoothstep(-0.026,0.131,v.y));
    c = mix(c,vec3f(0.026,0.021,0.399),smoothstep(0.11,0.45,v.y));
    var d: f32 = length(v-vec3f(0.0098201509,0.1885468968,0.9820150876));
    c += sun*vec3f(1.419,0.779,0.261)/(1.0+d*(14.31+d*317.0));
    c += sun*vec3f(1.961,1.821,0.011)*(1.0-smoothstep(0.022,0.028,d));
    return c+vec3f(1.06,0.943,0.714)*stars(v.xy*14.0,0.47);
}
fn shell(p: vec3f) -> vec3f {
    var pigment: vec3f = dye;
    if (finish==5.0) {
        var glow: f32 = smoothstep(-0.91,0.714,n.y*0.64-0.44*n.x);
        var blush: f32 = 1.0-clamp(-dot(ray,n),0.0,1.0);
        var cotton: vec3f =mix(vec3f(0.701,0.329,0.734),vec3f(1.429,0.878,0.784),glow);
        return cotton+sun*blush*vec3f(0.517,0.331,0.261);
    }
    if (finish>=10.0) { pigment = smile(dye); }
    if (finish==8.0) {
        var rim: f32 =max(abs(uvw.x),abs(uvw.z));
        if (abs(uvw.y)<0.91) { rim=abs(uvw.y); }
        pigment+=vec3f(0.491,0.271,0.091)*smoothstep(0.69,0.96,cos(19.3*rim));
    }
    if (finish==4.0) { pigment = glazing(dye); }
    if (finish==6.0) {
        pigment = jawbreaker(dye,uvw);
        if (p.x<0.0) {
            var a: f32 = dot(uvw,vec3f(0.9032831217,0.3745320261,0.2092973087));
            pigment = ribbon(0.024+0.178*floor(a*3.0));
            pigment += vec3f(0.42,0.31,0.21)*smoothstep(0.89,0.98,fract(a*3.0));
        }
    }
    var c: vec3f = plastic(pigment,n,vec3f(-0.5541498318,0.7805077592,-0.2893537657),1.169);
    var rim: f32 =1.0-clamp(-dot(n,ray),0.0,1.0);
    c += vec3f(0.791,0.497,0.167)*sun*rim*rim;
    c+=glints(n,gloss*0.49);
    var shadow: f32 = 0.711+0.289*smoothstep(-0.693,0.23,n.y);
    var skyBounce: vec3f =vec3f(0.046,0.014,0.079)*max(0.0,0.311-n.y);
    return (c*shadow+skyBounce)*mix(0.471,1.0,smoothstep(0.0,0.079,p.y));
}
fn lacquer(p: vec3f) -> vec3f {
    var z: f32 = (p.z/period()+advance)*6.28318530718;
    var trail: f32 = sin(18.0*p.x+1.35*cos(z*3.0));
    var candy: vec3f = ribbon(0.624+0.141*cos(z*2.0)+p.x*0.49);
    return candy*0.839+vec3f(0.056,0.019,0.157)+vec3f(0.113,0.081,0.173)*trail*trail;
}

fn frame() -> vec3f {
    var base: vec3f = vec3f(0.0);
    var wet: f32 = 1.0;
    var distanceSoFar: f32 = 0.0;
    for (var bounceId: i32 =0;bounceId<2;bounceId++) {
        depth = 23.0;
        finish = -1.0;
        if (eye.y>0.0 && ray.y< -0.0001) { depth = min(depth,-eye.y/ray.y); }
        boulevard();
        var sky: vec3f = skybox(ray);
        var p: vec3f = eye+depth*ray;
        var mist: f32 = smoothstep(13.0,22.0,depth+distanceSoFar);
        if (finish>=0.0) {
            var color: vec3f = shell(p);
            if (bounceId>0) { color=mix(color,vec3f(0.23,0.117,0.31),0.581*smoothstep(0.071,0.692,p.y)); }
            return base+wet*mix(color,sky,mist);
        }
        if (depth>=23.0 || bounceId>0) { return base+wet*sky; }
        p = vec3f(eye.x-eye.y*(primary.x/primary.y),0.0,eye.z-eye.y*(primary.z/primary.y));
        wet = mirror*0.631;
        base = (1.0-wet)*mix(lacquer(p),sky,mist);
        var ground: f32 =trackShadow(p);
        base*=ground;
        wet*=ground;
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
    var ahead: vec3f = vec3f(0.0,-0.0598922907,0.9982048455);
    var up: vec3f = vec3f(0.0,ahead.z,-ahead.y);
    var shift: vec3f = vec3f(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3f(0.0,1.55,0.0)+shift*1.22;
    var ww_local: vec3f = vec3f(uv*viewTanHalfFov*2.0,-1.0);
    var ww_dir: vec3f = vec3f(dot(viewMatrix[0].xyz,ww_local),dot(viewMatrix[1].xyz,ww_local),dot(viewMatrix[2].xyz,ww_local));
    primary = vec3f(ww_dir.x,0.0,0.0)+ww_dir.y*up-ww_dir.z*ahead;
    ray = normalize(primary);
    var color: vec3f = frame();
    var excess: vec3f = max(color-vec3f(0.82),vec3f(0.0));
    color = min(color,vec3f(0.82))+excess*0.18/(excess+vec3f(0.18));
    return nmCompositeAlpha(vec4f(color,1.0),fragPos.xy);
}
