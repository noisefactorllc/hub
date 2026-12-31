@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> travel: f32;
@group(0) @binding(3) var<uniform> archHeight: f32;
@group(0) @binding(4) var<uniform> wake: f32;
@group(0) @binding(5) var<uniform> dawn: f32;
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
    if (h>0.0 && t>0.0 && t-radius<depth) {
        var s: f32 = t-sqrt(h);
        if (s>0.0001 && s<depth) {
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

// Analytic cross sections of round cords follow the rising rainbow.
fn rainbow(p: vec3f, radius: f32,slope: f32,width: f32,hue: f32) {
    if (abs(ray.z)<0.001) { return; }
    var t: f32 = (p.z-eye.z)/ray.z;
    if (t<=0.0 || t>depth+width) { return; }
    var d: vec2f = eye.xy+t*ray.xy-p.xy;
    var q: vec2f = vec2f(d.x,max(0.0,d.y)/slope);
    var r: f32 = length(q);
    if (radius>1.061) {
        // Round the crest while keeping the spring points fixed.
        var bevel: f32 = 0.143*r;
        var arc: vec2f = sqrt(q*q+vec2f(bevel*bevel));
        r = mix(r,(arc.x+arc.y)/1.15317276,0.306);
    }
    var tube: f32 = width/7.0;
    var band: f32 = floor((radius-r)/tube);
    if (band<0.0 || band>6.0 || r<0.0001) { return; }
    var u: vec2f = q*((radius-(band+0.5)*tube)/r);
    var c: vec2f = p.xy+vec2f(u.x,u.y*slope+min(0.0,d.y));
    var mixIn: f32 = 0.14+0.08*cos(band);
    var coat: vec3f = mix(ribbon(hue+0.117*band),vec3f(1.0),mixIn);
    if (radius>1.061) { coat=mix(coat,vec3f(1.0,0.501,0.267),0.441); }
    ball(vec3f(c,p.z),0.63*tube*max(1.0,slope),coat,2.0);
}

fn repeatLength() -> f32 {
    return 11.80+5.0*travel;
}

fn stream(z: f32) -> f32 {
    var angle: f32 = 6.28318530718*z/repeatLength();
    return 0.10*sin(angle*3.0+1.10)+0.085*sin(angle*6.0-0.3);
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

fn hood(p: vec3f,s: f32,jacket: vec3f,id: f32) {
    if (!visible(p,s*1.51)) { return; }
    var floatY: f32 = 0.12*s*wake*sin(ww_phase*2.0+id);
    var c: vec3f = p+vec3f(0.0,floatY,0.0);
    oval(c,s*vec3f(1.0,0.93,0.97),jacket,4.0);
    if (id==4.0 || id==5.0) {
        for (var i: i32 =0;i<2;i++) {
            var side: f32 =2.0*f32(i)-1.0;
            var start: vec3f =c+s*vec3f(side*0.614,0.589,0.0);
            taper(start,start+s*vec3f(side*0.194,0.523,0.0),s*0.264,s*0.046,jacket,0.0);
        }
    } else if (id==2.0 || id==6.0) {
        var point: vec3f =c+s*vec3f(0.131,0.81,0.16);
        pillar(point,0.431*s,0.027*s,vec3f(0.73,0.41,0.019));
        ball(point+vec3f(0.0,0.389*s,0.0),0.106*s,vec3f(1.0,0.67,0.13),0.0);
    }
    oval(c-vec3f(0.0,0.69*s,0.0),s*vec3f(0.68,0.54,0.73),jacket,0.0);
    for (var i: i32 =0;i<2;i++) {
        var side: f32 = 2.0*f32(i)-1.0;
        var knot: vec3f = c+s*vec3f(0.66*side,-0.65,-0.13);
        ball(knot,s*0.25,jacket,0.0);
        ball(knot+s*vec3f(side*0.11,-0.21,-0.07),s*0.14,palette(id+0.41),0.0);
    }
}

// Each hillside is a series of little candy shops built into the slope.
fn outcrop(p: vec3f,id: f32,s: f32) {
    var mid: vec3f = p+vec3f(0.0,s*0.81,0.0);
    if (!meets(mid,vec3f(0.93,1.34,0.85)*s)) { return; }
    var candy: vec3f = palette(id);
    oval(p,s*vec3f(0.86,0.52,0.77),vec3f(0.28,0.13,0.22),0.0);
    for (var j: i32 =0;j<3;j++) {
        var k: f32 = f32(j)+id*26.0;
        var height: f32 = 0.27+0.91*cellValue(k+0.39);
        var base: vec3f = p+s*vec3f(1.15*(cellValue(k)-0.5),-0.06,1.10*(cellValue(k+3.14)-0.5));
        var size: f32 = (0.037+0.15*cellValue(k+15.7))*s;
        pillar(base,height*s,size,palette(k*0.35));
        var tip: vec3f = base+vec3f(0.0,height*s,0.0);
        ball(tip,size*1.41,palette(k*0.68),0.0);
    }
    if (id>0.5) {
        var bottom: vec3f = p+vec3f(0.0,0.60*s,0.0);
        for (var j: i32 =0;j<5;j++) {
            var h: f32 = f32(j);
            var a: vec3f = bottom+s*vec3f(0.24*sin(h*0.36),0.168*h,0.12*cos(h*0.36));
            oval(a,s*vec3f(0.46-0.03*h,0.16,0.42-0.03*h),palette(id+h*0.15),0.0);
        }
    } else {
        pillar(p,s*1.41,s*0.051,candy);
        for (var j: i32 =0;j<4;j++) {
            var k: f32 = f32(j);
            var a: vec3f = p+s*vec3f(0.5*sin(2.4*k),1.35+0.36*cellValue(id*34.0+k),0.42*cos(2.4*k));
            ball(a,s*(0.26+0.167*cellValue(k+id)),vec3f(1.0,0.86,0.80),0.0);
        }
    }
}

fn confection(p: vec3f,ww_seed: f32,ww_scale: f32) {
    if (!visible(p,ww_scale*1.12)) { return; }
    ball(p,ww_scale*0.467,palette(ww_seed),0.0);
    for (var j: i32 =0;j<5;j++) {
        var id: f32 = 19.0*ww_seed+f32(j);
        var ww_offset: vec3f = vec3f(cellValue(id),cellValue(id+0.8),cellValue(id+3.3))-vec3f(0.5);
        var c: vec3f = p+ww_offset*ww_scale*0.81;
        ball(c,(0.119+0.193*cellValue(id+6.42))*ww_scale,palette(cellValue(id+7.8)),0.0);
        if (j<3) {
            var bud: vec3f =c+vec3f(0.0,0.267*ww_scale,-0.113*ww_scale);
            ball(bud,(0.03+0.084*cellValue(id+1.39))*ww_scale,palette(cellValue(id+0.731)),3.0);
        }
    }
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

fn spindle(p: vec3f,id: f32,s: f32) {
    if (abs((p.x-eye.x)*ray.z-(p.z-eye.z)*ray.x)>0.523*s) { return; }
    if (!visible(p,s*1.76)) { return; }
    var roll: f32 = id*6.28;
    var candy: vec3f = palette(id);
    pillar(p-vec3f(0.0,s,0.0),s*1.86,s*0.17,candy);
    for (var j: i32 =0;j<9;j++) {
        var k: f32 = f32(j);
        var a: f32 = k*1.19+roll;
        var c: vec3f = p+s*vec3f(cos(a)*0.21,0.14*k-0.24,sin(a)*0.21);
        ball(c,s*(0.28-0.015*k),palette(id+0.044*k),0.0);
    }
    var tip: vec3f = p+vec3f(0.0,1.05*s,0.0);
    ball(tip,0.39*s,candy,7.0);
}

fn sprig(p: vec3f,id: f32) {
    if (abs((p.x-eye.x)*ray.z-(p.z-eye.z)*ray.x)>0.406) { return; }
    if (!visible(p+vec3f(0.0,0.819,0.0),1.089)) { return; }
    var h: f32 =0.537+0.741*cellValue(id+3.14);
    var chalk: vec3f =vec3f(0.99,0.869,0.791);
    for (var j: i32 =0;j<4;j++) {
        var k: f32 =f32(j);
        var f: f32 =h+0.117*k;
        var c: vec3f =p+vec3f(0.067*k*sign(p.x),0.0,0.017*k);
        pillar(c,f,0.019+0.031*cellValue(id+k),palette(id*0.41+k*0.114));
        var cap: vec3f =c+vec3f(0.0,f,0.0);
        ball(cap,0.053+0.061*cellValue(k+id),palette(id+k*0.31),0.0);
    }
    if (cellValue(id+0.71)>0.47) {
        var cap: vec3f =p+vec3f(0.0,h+0.106,0.0);
        for (var j: i32 =0;j<9;j++) {
            var k: f32 =f32(j)+id;
            var c: vec3f =cap+vec3f(0.204*sin(k*2.36),0.24*cellValue(k)-0.106,0.17*cos(k*2.36));
            ball(c,0.071+0.117*cellValue(k+0.56),chalk,5.0);
        }
    }
}
fn spray(p: vec3f,ww_scale: f32,key: f32) {
    if (!visible(p,ww_scale*1.53)) { return; }
    for (var i: i32 =0;i<7;i++) {
        var k: f32 =key+f32(i);
        var c: vec3f =p+ww_scale*vec3f(0.67*cos(2.396*k),0.229+0.307*cellValue(k+0.383),0.67*sin(2.396*k));
        ball(c,(0.23+0.11*cellValue(k+0.731))*ww_scale,vec3f(0.979,0.817,0.73),5.0);
    }
    ball(p+vec3f(0.0,0.661*ww_scale,0.0),0.49*ww_scale,vec3f(0.971,0.831,0.92),5.0);
}

fn canyon() {
    var period: f32 = repeatLength();
    var origin: f32 = floor(eye.z/period+advance);
    for (var i: i32 =0;i<4;i++) {
        var base: f32 = (origin+f32(i)-1.0-advance)*period;
        if (ray.z < 0.0) { base = (origin+1.0-f32(i)-advance)*period; }
        var z: f32 = base+period*0.97;
        var nextArch: f32 = z+10.419;
        // On return sightlines, assign the ww_offset bridge to the bay
        // containing it, and keep the entire visible reach of the haze.
        var limit: f32 = 20.0;
        if (ray.z<0.0) {
            nextArch-=period;
            limit=23.0;
        }
        if (min(abs(base-eye.z),abs(base+period-eye.z))>limit) { continue; }
        rainbow(vec3f(0.04,1.16,z),1.817,1.963*archHeight,0.589,0.95);
        rainbow(vec3f(0.141,1.31,nextArch),1.281,1.49*archHeight,0.411,0.03);
        rainbow(vec3f(-1.49,0.32,base+4.23),1.02,0.74,0.42,0.01);
        rainbow(vec3f(1.32,0.25,base+5.11),0.83,0.77,0.38,0.95);
        if (meets(vec3f(0.0,0.911,base+7.14),vec3f(2.19,1.11,4.17))) {
        hood(vec3f(-0.92,0.66,base+4.416),0.386,vec3f(0.06,0.12,0.51),0.0);
        hood(vec3f(0.88,0.58,base+4.013),0.336,vec3f(1.0,0.39,0.09),1.0);
        hood(vec3f(-1.51,0.94,base+5.78),0.40,vec3f(0.03,0.58,0.87),2.0);
        hood(vec3f(1.37,0.67,base+6.39),0.33,vec3f(0.97,0.23,0.49),3.0);
        hood(vec3f(0.74,1.146,base+8.28),0.439,vec3f(0.16,0.30,0.62),4.0);
        hood(vec3f(-0.72,0.33,base+5.96),0.21,vec3f(0.12,0.85,0.75),5.0);
        hood(vec3f(-1.13,0.92,base+10.61),0.32,vec3f(0.10,0.20,0.42),6.0);
        hood(vec3f(1.67,0.90,base+7.83),0.34,vec3f(0.51,0.89,0.49),7.0);
        }
        if (meets(vec3f(0.0,0.111,base+period*0.493),vec3f(0.391,0.217,period*0.31))) {
            spray(vec3f(0.024,0.013,base+period*0.211),0.123,0.79);
            spray(vec3f(-0.087,0.009,base+period*0.719),0.166,3.67);
        }
        if (abs(base+period*0.82-eye.z)<depth+4.0 && meets(vec3f(0.0,2.65,base+period*0.77),vec3f(6.79,2.067,period*0.16+1.03))) {
            for (var f: i32 =0;f<6;f++) {
                var v: f32 = f32(f);
                var side: f32 = sign(v-2.5);
                var fluff: f32 = cellValue(v*3.7);
                var p: vec3f = vec3f(side*(3.15+1.96*fluff),1.51+1.90*cellValue(v+0.531),base+period*(0.61+0.32*cellValue(v+0.173)));
                tuft(p,0.44+0.46*fluff,v*11.0);
            }
        }
        if (ray.y>0.01 && abs(base+period*0.69-eye.z)<depth+5.0 && meets(vec3f(0.0,3.13,base+period*0.67),vec3f(3.079,0.991,period*0.22+0.223))) {
        for (var j: i32 =0;j<20;j++) {
            var k: f32 = f32(j);
            var h: f32 = cellValue(k+0.041);
            var p: vec3f = vec3f(5.7*(h-0.5),2.36+1.54*cellValue(k+0.54),base+period*(0.45+0.44*cellValue(k+1.41)));
            ball(p,0.048+0.17*cellValue(k+3.93),palette(cellValue(k+3.1)),3.0);
        }
        }
    }
    // Intersect each row as a slab. At an oblique angle the ray can
    // cross several neighboring candy clusters and both hillside ridges.
    var stride: f32 = period/28.0;
    var flying: f32 = advance*28.0;
    var direction: f32 = 1.0;
    if (ray.z<0.0) { direction = -1.0; }
    var invZ: f32 = 1.0/max(0.000001,abs(ray.z));
    var slope: vec2f = abs(ray.xy)*invZ;
    var reach: vec2f = 1.38*slope;
    var start: f32 = ceil(direction*(eye.z/stride+flying)-1.38/stride);
    var nearX: f32 = eye.x+ray.x*0.00001;
    var farX: f32 = eye.x+ray.x*min(depth,23.0);
    var firstSide: i32 = i32(step(0.0,min(nearX,farX)));
    var lastSide: i32 = i32(step(0.0,max(nearX,farX)));
    for (var j: i32 =0;j<60;j++) {
        var row: f32 = direction*(start+f32(j));
        var z: f32 = (row-flying)*stride;
        var delta: f32 = (z-eye.z)*direction;
        if (delta>min(depth,23.0)*abs(ray.z)+1.38) { break; }
        var t: f32 = clamp(delta*invZ,0.0,depth);
        var p: vec2f = eye.xy+t*ray.xy;
        if (p.y>4.02+reach.y) {
            if (ray.y>=0.0) { break; }
            continue;
        }
        if (p.y< -0.291-reach.y) { continue; }
        if (abs(p.x)>6.13+reach.x) {
            if (p.x*ray.x>0.0) { break; }
            continue;
        }
        if (p.y>=0.91+0.431*slope.y && abs(p.x)+reach.x<0.67) { continue; }
        var id: f32 = row-28.0*floor(row/28.0);
        for (var i: i32 =firstSide;i<=lastSide;i++) {
            var key: f32 = id+34.0*f32(i);
            var side: f32 = 2.0*f32(i)-1.0;
            var x: f32 = p.x*side;
            if (x+reach.x<0.0) { continue; }
            if (p.y<0.91+0.431*slope.y && x<2.34+0.431*slope.x && delta>= -0.431) {
                var shift: f32 = stream(id*stride);
                if (x<0.85+0.29*slope.x && p.y<0.31+0.29*slope.y) {
                    var radius: f32 = 0.041+0.083*cellValue(key*9.81);
                    var p0: vec3f = vec3f(shift+side*(0.313+0.204*cellValue(key+10.77)),radius*1.27,z-0.16);
                    ball(p0,radius,palette(cellValue(key+0.371)),3.0);
                }
                var cover: f32 = 0.431*(1.0+slope.x);
                var relative: f32 = x-side*shift-0.695;
                var firstCell: i32 = i32(clamp(ceil((relative-cover)/0.51),0.0,3.0));
                var lastCell: i32 = i32(clamp(floor((relative+cover)/0.51),-1.0,2.0));
                for (var cId: i32 =firstCell;cId<=lastCell;cId++) {
                    var cell: f32 = f32(cId);
                    var k: f32 = key+cell*29.13;
                    var c: vec3f = vec3f(shift+side*(0.695+cell*0.51),0.087+0.171*cell,z);
                    confection(c,cellValue(k+0.71),0.329+0.062*cell+0.12*cellValue(k+0.21));
                }
            }
            if (x>0.77-0.36*slope.x && x<1.99+0.36*slope.x && fract(id*0.25)<0.039 && p.y<2.01+0.36*slope.y && delta>= -0.36) {
                sprig(vec3f(side*(1.17+0.41*cellValue(key+0.341)),0.251,z),key);
            }
            if (fract(id*0.5)>0.3) {
                if (x>0.68-0.74*slope.x && x<2.78+0.74*slope.x && delta>= -0.74) {
                    var s: f32 = 0.41+1.09*cellValue(key+8.39);
                    spindle(vec3f(side*(1.42+0.61*cellValue(key+0.741)),s,z),cellValue(key+0.711),s);
                }
            } else if (x+reach.x>0.77) {
                var firstBand: i32 = i32(step(3.85+reach.x,x));
                var lastBand: i32 = i32(step(2.43,x+reach.x));
                for (var bId: i32 =firstBand;bId<=lastBand;bId++) {
                    var band: f32 = f32(bId);
                    var k: f32 = key+band*71.0;
                    var c: vec3f = vec3f(side*(1.96+0.69*cellValue(k+0.17)+1.97*band),0.58,z);
                    outcrop(c,cellValue(k+7.66),0.76+0.51*cellValue(k+8.8)+0.33*band);
                }
            }
        }
    }
}

fn daybreak(v: vec3f) -> vec3f {
    var d: f32 = length(v-vec3f(0.0299816568,0.0179889941,0.9993885612));
    var col: vec3f = mix(vec3f(1.0,0.62,0.62),vec3f(0.127,0.369,0.647),smoothstep(-0.02,0.32,v.y+0.19*v.x));
    col += vec3f(0.31,0.391,0.296)*max(0.0,-v.x);
    col += dawn*vec3f(1.32,1.12,0.43)*exp(-10.5*d);
    return col+vec3f(1.6,1.5,0.9)*(1.0-smoothstep(0.04,0.050,d));
}

fn mirrorStream(p: vec3f) -> vec3f {
    var lap: f32 = fract(p.z/repeatLength()+advance);
    var a: f32 = 6.28318530718*lap;
    var u: f32 = p.x-(0.10*sin(a*3.0+1.10)+0.085*sin(a*6.0-0.3));
    var fold: f32 = sin(a*6.0+0.63*cos(a*4.0));
    var crest: f32 = 1.0-smoothstep(0.081,0.361,abs(cos(a+0.31+0.307*abs(u))));
    var x: f32 = abs(u);
    var q: f32 = (x+0.068*fold+0.027*sin(u*12.0+a*9.0))*6.70;
    var cord: f32 = fract(q)*2.0-1.0;
    var rubber: vec3f = ribbon(floor(q)*0.14+0.98)*(1.0-0.56*cord*cord);
    rubber += gloss*vec3f(0.81,0.49,0.62)*exp(-53.0*(cord+0.24)*(cord+0.24));
    // The staggered pebble beds run one full repeat along the valley.
    var beds: vec2f =vec2f(14.0*u+0.196*cos(a*31.0),lap*162.0+0.157*cos(u*57.1+a*19.0));
    beds.x+=0.497*fract(floor(beds.y)*0.5)*2.0;
    var cell: vec2f =floor(beds);
    var id: f32 =cell.x+39.0*(cell.y-162.0*floor(cell.y/162.0));
    var tone: f32 =cellValue(id+2.718);
    var d: vec2f =fract(beds)-vec2f(0.5);
    var r: f32 =length(d)*2.0;
    var bevel: f32 =1.0-smoothstep(0.51,1.047,r);
    var shine: f32 =1.0-smoothstep(0.029,0.284,abs(u+0.031*sin(a*14.0)));
    var sand: vec3f =mix(vec3f(0.197,0.084,0.161),vec3f(0.69,0.377,0.197),tone);
    var water: vec3f =sand*(0.421+0.579*bevel)+shine*vec3f(0.459,0.214,0.106);
    var flash: f32 =1.0-smoothstep(0.057,0.47,length(d-vec2f(0.01,0.179)));
    water+=dawn*vec3f(1.086,0.751,0.417)*shine*(0.227+flash*(0.611+wake*gloss*tone));
    // Fade toward the mean of the pebble bed as the footprint spans stones.
    var footprint: f32 =2.0*viewTanHalfFov*depth/resolution.y;
    var span: f32 =footprint*max(14.0,162.0/(repeatLength()*max(0.01,-ray.y)));
    var bedMean: vec3f =vec3f(0.302,0.16,0.134)+shine*vec3f(0.459,0.214,0.106);
    bedMean+=dawn*vec3f(1.086,0.751,0.417)*shine*(0.369+0.113*wake*gloss);
    water=mix(water,bedMean,smoothstep(0.61,1.41,span));
    water=mix(water,vec3f(0.701,0.446,0.266),smoothstep(6.71,12.583,p.z)*0.901);
    return mix(water,rubber,max(crest,smoothstep(0.217,0.351,x)));
}

fn shadeShell() -> vec3f {
    var key: vec3f = vec3f(0.47251098,0.7942205834,0.3820301541);
    var pigment: vec3f = dye;
    var p: vec3f = eye+depth*ray;
    if (finish==7.0) {
        var q: vec2f = uvw.xy;
        var a: f32 = 18.0*length(q);
        var spiral: f32 = (q.x*cos(a)+q.y*sin(a))/max(0.07,length(q));
        pigment = mix(dye,vec3f(0.99,0.81,0.68),smoothstep(-0.05,0.25,spiral));
    }
    if (finish==4.0 && uvw.z<0.0) {
        var q: vec2f = vec2f(uvw.x+0.31*sign(p.x),uvw.y-0.16);
        q.y += sign(p.x)*0.117*q.x;
        var edge: f32 = length(q*vec2f(1.23,1.64));
        pigment = mix(vec3f(1.0,0.85,0.70),dye,smoothstep(0.96,1.01,edge));
        var lens: vec2f = (vec2f(abs(q.x),q.y)-vec2f(0.34,0.11))/vec2f(0.245,0.267);
        if (length(lens)<1.0) {
            return eyes(lens,vec3f(0.30,0.15,0.13))+vec3f(0.16,0.092,0.055)*smoothstep(0.1,0.98,-lens.y);
        }
        if (length((q+vec2f(0.0,0.28))*vec2f(1.3,1.0))<0.14) { return vec3f(0.50,0.11,0.09)-q.y*vec3f(0.51,0.10,0.13); }
        pigment += vec3f(1.0,0.57,0.18)*exp(-54.0*abs(edge-1.0));
    }
    var c: vec3f = plastic(pigment,n,key,1.291);
    if (finish==2.0) { c+=0.376*dye+vec3f(0.187,0.097,0.071); }
    var rim: f32 = 1.0-clamp(-dot(n,ray),0.0,1.0);
    c*=0.613+0.387*smoothstep(-0.49,0.517,n.y);
    c+=glints(n,gloss*0.543)*(1.0-0.51*smoothstep(5.13,12.81,depth));
    var toward: f32 = max(0.0,dot(n,normalize(vec3f(-p.x,1.0,1.1))));
    c += vec3f(1.0,0.491,0.157)*dawn*(rim*rim*1.391+0.23)*toward;
    var low: f32 =max(0.0,-n.y);
    var low2: f32 =low*low;
    c += gloss*vec3f(0.29,0.13,0.083)*low2*low2*low;
    if (finish==3.0) { c += vec3f(0.96,0.38,0.027)*smoothstep(-0.45,0.67,-n.y); }
    return c*mix(0.55,1.0,smoothstep(0.0,0.10,p.y));
}

fn frame() -> vec3f {
    depth = 44.0;
    finish = -1.0;
    if (eye.y>0.0 && ray.y< -0.001) { depth = min(depth,-eye.y/ray.y); }
    canyon();
    var col: vec3f = daybreak(ray);
    if (finish>=0.0) { col = shadeShell(); }
    else if (depth<44.0) {
        var p: vec3f = vec3f(eye.x-eye.y*(primary.x/primary.y),0.0,eye.z-eye.y*(primary.z/primary.y));
        col = mirrorStream(p);
    }
    var halo: f32 = length(ray-vec3f(0.0299816568,0.0179889941,0.9993885612));
    var haze: f32 = smoothstep(4.0,21.0,depth);
    col = mix(col,daybreak(ray),0.23*haze+0.77*smoothstep(15.0,23.0,depth));
    col += vec3f(0.88,0.57,0.23)*dawn*exp(-18.0*halo);
    return col;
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
    var ahead: vec3f = vec3f(0.0,-0.0827155752,0.9965731953);
    var up: vec3f = vec3f(0.0,ahead.z,-ahead.y);
    var shift: vec3f = vec3f(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3f(0.0,1.58,0.0)+shift*1.15;
    var ww_local: vec3f = vec3f(uv*viewTanHalfFov*2.0,-1.0);
    var ww_dir: vec3f = vec3f(dot(viewMatrix[0].xyz,ww_local),dot(viewMatrix[1].xyz,ww_local),dot(viewMatrix[2].xyz,ww_local));
    primary = vec3f(ww_dir.x,0.0,0.0)+ww_dir.y*up-ww_dir.z*ahead;
    ray = normalize(primary);
    var color: vec3f = frame();
    var excess: vec3f = max(color-vec3f(0.82),vec3f(0.0));
    color = min(color,vec3f(0.82))+excess*0.18/(excess+vec3f(0.18));
    return nmCompositeAlpha(vec4f(color,1.0),fragPos.xy);
}
