@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(4) var<uniform> drift: f32;
@group(0) @binding(5) var<uniform> gloss: f32;
@group(0) @binding(6) var<uniform> cheeks: f32;
@group(0) @binding(7) var<uniform> sprinkles: f32;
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

// A turned golden support flaring into the two balcony rims.
fn support(h: Hit, eye: vec3f, ray: vec3f, c: vec3f, gold: vec3f) -> Hit {
    var q: vec3f = eye-c;
    var curvature: vec3f = vec3f(1.0,-0.139,1.0);
    var a: f32 = dot(ray,ray*curvature);
    var b: f32 = dot(ray,q*curvature);
    var surface: f32 = dot(q,q*curvature)-0.0164;
    var delta: f32 = b*b-a*surface;
    if (delta<=0.0 || abs(a)<0.000001) { return h; }
    var d: f32 = (-b-sqrt(delta))/a;
    var p: vec3f = q+d*ray;
    if (d<=0.001 || d>=h.depth || abs(p.y)>0.539) { return h; }
    var n: vec3f = normalize(p*curvature);
    return Hit(d,n,gold,15.0,vec3f(n.x,p.y/0.539,n.z));
}

// Recess the cylindrical lantern panes behind a scalloped turquoise shell.
fn lanternDome(h: Hit, eye: vec3f, ray: vec3f, c: vec3f, tint: vec3f) -> Hit {
    var shell: Hit = gum(h,eye,ray,c,vec3f(0.431,0.462,0.431),tint,16.0);
    if (shell.depth>=h.depth) { return h; }
    var p: vec3f = shell.local;
    var arc: f32 = fract(5.0*atan2(p.x,p.z+0.000001)/TAU+0.121)-0.5;
    var distanceToTrim: f32 = length(vec2f(arc,max(0.0,p.y-0.326)));
    if (distanceToTrim>0.383) { return shell; }
    var glass: Hit = gum(h,eye,ray,c,vec3f(0.386,0.408,0.386),tint,9.0);
    if (glass.depth<h.depth) { return glass; }
    return Hit(shell.depth,shell.normal,vec3f(0.204,0.385,0.688),16.0,p);
}

fn balcony(prior: Hit, view: vec3f, ray: vec3f, x: f32, gold: vec3f, teal: vec3f, pink: vec3f) -> Hit {
    var h: Hit = prior;
    if (abs((x-view.x)*ray.z-(-4.24-view.z)*ray.x)<0.553) {
        h = support(h,view,ray,vec3f(x,0.119,-4.24),gold);
        h = drum(h,view,ray,vec3f(x,-1.086,-4.24),0.39,0.572,pink,6.0);
        h = gum(h,view,ray,vec3f(x,-0.54,-4.24),vec3f(0.485,0.138,0.475),gold,3.0);
        h = gum(h,view,ray,vec3f(x,-0.468,-4.24),vec3f(0.411,0.134,0.409),pink,3.0);
        h = drum(h,view,ray,vec3f(x,0.878,-4.24),0.412,0.18,pink,7.0);
        h = gum(h,view,ray,vec3f(x,0.757,-4.24),vec3f(0.44,0.189,0.434),gold,3.0);
        h = gum(h,view,ray,vec3f(x,0.996,-4.24),vec3f(0.541,0.132,0.544),gold,3.0);
        h = drum(h,view,ray,vec3f(x,1.113,-4.24),0.409,0.112,teal,6.0);
        h = lanternDome(h,view,ray,vec3f(x,1.198,-4.24),teal);
        h = gum(h,view,ray,vec3f(x,1.173,-4.24),vec3f(0.433,0.039,0.433),pink,3.0);
        h = gum(h,view,ray,vec3f(x,1.664,-4.24),vec3f(0.124,0.026,0.127),teal,3.0);
        h = gum(h,view,ray,vec3f(x,1.641,-4.24),vec3f(0.079,0.041,0.081),pink,3.0);
        h = gum(h,view,ray,vec3f(x,1.103,-4.24),vec3f(0.493,0.017,0.493),teal,3.0);
        h = gum(h,view,ray,vec3f(x,0.881,-4.24),vec3f(0.474,0.031,0.461),pink,3.0);
        h = gum(h,view,ray,vec3f(x,0.619,-4.24),vec3f(0.296,0.117,0.33),gold,3.0);
        h = gum(h,view,ray,vec3f(x,-0.345,-4.24),vec3f(0.234,0.113,0.276),gold,3.0);
        h = gum(h,view,ray,vec3f(x,-0.598,-4.24),vec3f(0.468,0.024,0.468),pink,3.0);
        var anchor: vec3f = vec3f(x,1.073,-4.24)-view;
        var edge: f32 = abs(anchor.x*ray.z-anchor.z*ray.x);
        var top: f32 = abs(anchor.y*ray.z-anchor.z*ray.y);
        var base: f32 = abs((anchor.y-1.542)*ray.z-anchor.z*ray.y);
        var range: f32 = 0.084*abs(ray.z)+0.51*abs(ray.y);
        if (edge<0.512 && min(top,base)<range) {
            for (var j: i32 = 0; j < 15; j++) {
                var angle: f32 = TAU*f32(j)/15.0;
                var p: vec3f = vec3f(x+0.441*cos(angle),1.073,-4.24+0.441*sin(angle));
                if (top<range) { h = gum(h,view,ray,p,vec3f(0.047,0.082,0.047),jelly(dice(f32(j))),1.0); }
                if (base<range) { h = gum(h,view,ray,p-vec3f(0.0,1.542,0.0),vec3f(0.061),jelly(dice(f32(j)+4.0)),1.0); }
            }
        }
    }
    return h;
}

fn observatory(prior: Hit, eye: vec3f, ray: vec3f, t: f32, width: f32) -> Hit {
    var view: vec3f = wrapEye(eye,ray,vec3f(0.076,0.0,-4.24),width);
    var x: f32 = 0.179;
    var gold: vec3f = vec3f(1.0,0.472,0.036);
    var teal: vec3f = vec3f(0.049,0.784,0.971);
    var pink: vec3f = vec3f(0.932,0.17,0.412);
    var h: Hit = prior;
    h = balcony(h,view,ray,x,gold,teal,pink);
    // A smaller glass lantern across the garden rises behind the procession.
    var scale: f32 = 0.81;
    var lamp: vec3f = vec3f(0.461*width,0.036,-4.26);
    var smallEye: vec3f = (wrapEye(eye,ray,lamp,width)-lamp)/scale+vec3f(0.0,0.0,-4.24);
    var lantern: Hit = h;
    lantern.depth = h.depth/scale;
    lantern = balcony(lantern,smallEye,ray,0.0,vec3f(1.0,0.61,0.102),vec3f(0.064,0.96,0.81),vec3f(0.704,0.14,0.761));
    if (lantern.depth < h.depth/scale) {
        h = lantern;
        h.depth *= scale;
    }
    // Floating companions at alternating heights pass in front of the domes.
    for (var visitor: i32 = 0; visitor < 3; visitor++) {
        var i: f32 = f32(visitor);
        var center: vec3f = vec3f(width*(0.247+0.266*i),0.199-0.557*cos(2.79*i)+0.066*sin(2.0*t+i),-3.031-0.133*i);
        if (visitor == 1) { center.y -= 0.427; }
        var frontEye: vec3f = wrapEye(eye,ray,center,width);
        var v: vec3f = center-frontEye;
        var nearRay: vec3f = v-ray*dot(ray,v);
        if (dot(nearRay,nearRay)>0.41) { continue; }
        var candy: vec3f = mix(vec3f(0.986,0.279,0.483),vec3f(0.518,0.134,0.68),0.39*i);
        if (visitor == 1) { candy = vec3f(1.0,0.484,0.692); }
        var size: f32 = 0.199+0.052*sin(1.82*i);
        h = gum(h,frontEye,ray,center,size*vec3f(1.0,0.97,0.91),candy,10.0);
        var belly: vec3f = center-vec3f(0.0,1.13*size,0.025);
        h = gum(h,frontEye,ray,belly,size*vec3f(0.677,0.793,0.62),candy,4.0);
        h = gum(h,frontEye,ray,belly+size*vec3f(0.0,-0.08,0.404),size*vec3f(0.54,0.493,0.27),vec3f(0.997,0.709,0.229),3.0);
        for (var wing: i32 = 0; wing < 2; wing++) {
            var signX: f32 = f32(wing)*2.0-1.0;
            var offset: vec3f = center+size*vec3f(signX*0.616,0.76,-0.18);
            h = gum(h,frontEye,ray,offset,size*vec3f(0.338,0.475,0.31),candy,1.0);
            h = gum(h,frontEye,ray,offset+vec3f(0.0,0.015,0.196*size),size*vec3f(0.209,0.343,0.166),gold,3.0);
            var fin: vec3f = belly+size*vec3f(signX*0.701,0.187+0.194*sin(t+i+signX),0.031);
            h = gum(h,frontEye,ray,fin,size*vec3f(0.421,0.191,0.241),pink,1.0);
            h = gum(h,frontEye,ray,belly+size*vec3f(signX*0.388,-0.638,0.143),size*vec3f(0.342,0.239,0.338),candy,1.0);
        }
    }
    var lollipop: vec3f = vec3f(0.424,0.052+0.055*sin(t+0.57),-3.418);
    var nearView: vec3f = wrapEye(eye,ray,lollipop,width);
    h = gum(h,nearView,ray,lollipop,vec3f(0.094),teal,12.0);
    h = gum(h,nearView,ray,lollipop-vec3f(0.0,0.111,0.027),vec3f(0.007,0.094,0.007),gold,1.0);
    var fruit: vec3f = vec3f(0.429,-0.214,-3.597);
    h = gum(h,nearView,ray,fruit,vec3f(0.126,0.122,0.107),vec3f(0.978,0.601,0.057),13.0);
    h = gum(h,nearView,ray,fruit-vec3f(0.098,0.029,0.023),vec3f(0.119,0.058,0.055),vec3f(0.198,0.533,0.16),5.0);
    h = gum(h,nearView,ray,fruit+vec3f(0.042,-0.107,0.014),vec3f(0.071,0.044,0.052),pink,1.0);
    var floaty: vec3f = vec3f(-0.211,0.172+0.062*sin(t),-3.36);
    var faceView: vec3f = wrapEye(eye,ray,floaty,width);
    h = gum(h,faceView,ray,floaty,vec3f(0.301,0.303,0.244),vec3f(1.0,0.41,0.612),10.0);
    // A pear-shaped body, bent arms and little tucked feet below the floating head.
    var body: vec3f = floaty+vec3f(0.0,-0.401,0.003);
    var rose: vec3f = vec3f(0.917,0.097,0.301);
    var glove: vec3f = vec3f(1.0,0.886,0.59);
    h = gum(h,faceView,ray,body,vec3f(0.143,0.188,0.121),rose,1.0);
    h = gum(h,faceView,ray,body+vec3f(0.0,-0.015,0.078),vec3f(0.102,0.111,0.074),glove,17.0);
    h = gum(h,faceView,ray,body+vec3f(-0.141,0.029,0.021),vec3f(0.076,0.055,0.061),rose,1.0);
    h = gum(h,faceView,ray,body+vec3f(-0.21,0.075,0.071),vec3f(0.043,0.077,0.042),pink,1.0);
    h = gum(h,faceView,ray,body+vec3f(-0.229,0.147,0.104),vec3f(0.061,0.062,0.059),glove,17.0);
    h = gum(h,faceView,ray,body+vec3f(-0.18,0.131,0.135),vec3f(0.026,0.035,0.031),glove,17.0);
    h = gum(h,faceView,ray,body+vec3f(0.147,0.021,0.021),vec3f(0.073,0.066,0.066),rose,1.0);
    h = gum(h,faceView,ray,body+vec3f(0.192,-0.039,0.046),vec3f(0.044,0.085,0.051),pink,1.0);
    h = gum(h,faceView,ray,body+vec3f(0.197,-0.097,0.092),vec3f(0.059,0.071,0.056),glove,17.0);
    h = gum(h,faceView,ray,body+vec3f(0.154,-0.078,0.117),vec3f(0.028,0.031,0.024),glove,17.0);
    h = gum(h,faceView,ray,body+vec3f(-0.097,-0.136,0.052),vec3f(0.074,0.053,0.093),pink,1.0);
    h = gum(h,faceView,ray,body+vec3f(0.092,-0.149,0.051),vec3f(0.071,0.063,0.088),pink,1.0);
    h = gum(h,faceView,ray,body+vec3f(-0.097,-0.164,0.081),vec3f(0.073,0.025,0.091),gold,1.0);
    h = gum(h,faceView,ray,body+vec3f(0.092,-0.183,0.08),vec3f(0.071,0.027,0.081),gold,1.0);
    h = gum(h,faceView,ray,floaty+vec3f(0.025,0.286,0.0),vec3f(0.055,0.058,0.053),pink,1.0);
    var violet: vec3f = vec3f(0.101,-0.791,-3.063);
    var front: vec3f = wrapEye(eye,ray,violet,width);
    h = gum(h,front,ray,violet,vec3f(0.189,0.188,0.155),vec3f(0.752,0.22,0.676),11.0);
    h = gum(h,front,ray,violet+vec3f(-0.108,0.006,0.0),vec3f(0.108,0.061,0.104),pink,1.0);
    h = gum(h,front,ray,violet-vec3f(0.0,0.198,0.0),vec3f(0.121,0.116,0.112),teal,4.0);
    h = gum(h,front,ray,violet+vec3f(-0.096,-0.282,0.058),vec3f(0.076,0.043,0.072),gold,1.0);
    h = gum(h,front,ray,violet+vec3f(0.085,-0.285,0.056),vec3f(0.073,0.04,0.081),gold,1.0);
    h = gum(h,front,ray,violet+vec3f(0.112,-0.13,0.075),vec3f(0.046,0.079,0.058),pink,1.0);
    h = gum(h,front,ray,violet+vec3f(0.047,0.158,0.014),vec3f(0.056,0.067,0.063),pink,1.0);
    h = gum(h,front,ray,violet+vec3f(-0.063,-0.129,0.065),vec3f(0.049,0.052,0.058),pink,1.0);
    // Darker fruit behind the gilded stem separates its contour from the bright garden.
    var spray: vec3f = vec3f(-0.044,0.025,-4.017);
    var rearView: vec3f = wrapEye(eye,ray,spray,width);
    if (abs((spray.x-rearView.x)*ray.z-(spray.z-rearView.z)*ray.x)<0.654) {
        for (var j: i32 = 0; j < 7; j++) {
            var i: f32 = f32(j);
            var bud: vec3f = spray+vec3f(0.139*cos(1.866*i),0.143*(i-3.0),-0.226+0.057*sin(i));
            var tone: vec3f = mix(vec3f(0.023,0.178,0.197),vec3f(0.509,0.082,0.263),dice(73.0*i));
            h = gum(h,rearView,ray,bud,vec3f(0.198,0.147,0.16),tone,5.0);
            h = gum(h,rearView,ray,bud+vec3f(0.017,-0.061,0.129),vec3f(0.064),jelly(dice(83.0*i)),1.0);
        }
    }
    // A loose spray of waxy leaves curls around the lollipop and golden column.
    if (abs((fruit.x-nearView.x)*ray.z-(fruit.z-nearView.z)*ray.x)<0.46) {
        for (var j: i32 = 0; j < 8; j++) {
            var i: f32 = f32(j);
            var u: f32 = 0.16+0.084*sin(2.39*i);
            var center: vec3f = fruit+vec3f(u,0.102*i,-0.225-0.089*sin(3.31*i));
            var leaf: vec3f = mix(vec3f(0.023,0.39,0.224),vec3f(0.414,0.633,0.096),dice(i+105.0));
            h = gum(h,nearView,ray,center,vec3f(0.133,0.064+0.081*dice(i+311.0),0.099),leaf,5.0);
            h = gum(h,nearView,ray,center+vec3f(-0.093,0.063,0.041),vec3f(0.073),jelly(dice(i+181.0)),1.0);
        }
    }
    return h;
}

fn garden(prior: Hit, eye: vec3f, ray: vec3f, t: f32, width: f32) -> Hit {
    var h: Hit = prior;
    for (var j: i32 = 0; j < 15; j++) {
        var i: f32 = f32(j);
        var x: f32 = (i-7.0)*width/15.0;
        var y: f32 = 0.413+0.803*dice(i+91.0);
        var z: f32 = -5.099-0.67*dice(i+13.0);
        var c: vec3f = vec3f(x,y*0.5-0.8,z);
        var view: vec3f = wrapEye(eye,ray,c,width);
        if (abs((x-view.x)*ray.z-(z-view.z)*ray.x)<0.735) {
            h = turret(h,view,ray,c,0.374,y*0.5+0.83,jelly(dice(i)),jelly(dice(i+41.0)));
            var altitude: f32 = view.y*ray.z+(z+0.516-view.z)*ray.y;
            var band: f32 = 0.431*abs(ray.z)+0.352*abs(ray.y);
            for (var k: i32 = 0; k < 8; k++) {
                if (abs(0.176*(f32(k)-2.0)*ray.z-altitude)>band) { continue; }
                var code: f32 = i*37.0+f32(k)*19.0;
                var size: f32 = 0.096+0.274*dice(code+11.0);
                var p: vec3f = vec3f(x+0.17*sin(code),0.176*(f32(k)-2.0),z+0.516);
                var leaf: vec3f = mix(vec3f(0.073,0.43,0.124),vec3f(0.331,0.821,0.148),dice(code+13.0));
                h = gum(h,view,ray,p,vec3f(0.59,1.16,0.68)*size,leaf,5.0);
                h = gum(h,view,ray,p+vec3f(-0.037,0.112,0.19),vec3f(size*0.291),jelly(dice(code+97.0)),1.0);
                h = gum(h,view,ray,p+vec3f(0.124,0.0,0.12),vec3f(size*0.618),jelly(dice(code+22.0)),1.0);
            }
        }
        var mark: f32 = 73.0*i;
        var orb: vec3f = vec3f(x,0.837+1.07*dice(mark+18.0)+0.081*sin(t+mark),-3.824);
        h = gum(h,wrapEye(eye,ray,orb,width),ray,orb,vec3f(0.051+0.135*dice(mark+3.0)),jelly(dice(mark+1.0)),1.0);
        var stem: vec3f = vec3f(x,-1.407+0.26*dice(mark+37.0),-3.412+0.33*sin(mark));
        var edge: f32 = smoothstep(0.19,0.64,abs(x))*smoothstep(0.27,0.87,abs(abs(x)-0.461*width));
        var front: vec3f = wrapEye(eye,ray,stem,width);
        var low: f32 = (stem.y+0.509-front.y)*ray.z-(stem.z-front.z)*ray.y;
        if (abs((stem.x-front.x)*ray.z-(stem.z-front.z)*ray.x)<0.417 && abs(low)<0.779*abs(ray.z)+0.25*abs(ray.y)) {
            h = gum(h,front,ray,stem,vec3f(0.16,0.249,0.246),jelly(dice(mark+6.0)),4.0);
            for (var l: i32 = 0; l < 6; l++) {
                var code: f32 = mark+7.0*f32(l);
                var r: f32 = 0.047+0.127*dice(code+139.0);
                var height: f32 = dice(code+56.0)*edge;
                if (abs(low+(height-0.41)*ray.z)>0.259*abs(ray.z)+0.246*abs(ray.y)) { continue; }
                var pos: vec3f = stem+vec3f(0.164*cos(code),height+0.099,0.067*sin(code));
                h = gum(h,front,ray,pos,vec3f(r),jelly(dice(code+12.0)),1.0);
                h = gum(h,front,ray,pos-vec3f(0.021,0.045,0.09),vec3f(0.094,0.21,0.039),vec3f(0.317,0.641,0.063),5.0);
            }
        }
    }
    // Low glazed mounds and paired leaves overlap the hanging fruit.
    if (eye.y+min(ray.y*h.depth,0.0) < -0.844) {
        for (var j: i32 = 0; j < 13; j++) {
            var index: f32 = f32(j);
            var key: f32 = index*53.0;
            var x: f32 = (index-6.0)*width/13.0;
            var y: f32 = -1.981+0.108*dice(key+7.0);
            var bed: vec3f = vec3f(x,y,-3.025+0.099*sin(index*4.62));
            var view: vec3f = wrapEye(eye,ray,bed,width);
            var hue: vec3f = mix(vec3f(1.0,0.288,0.234),jelly(dice(key+48.0)),0.71);
            var mound: vec3f = bed-vec3f(0.0,0.029,0.717);
            h = gum(h,wrapEye(eye,ray,mound,width),ray,mound,vec3f(0.419,0.905,0.484),hue,4.0);
            if (abs((x-view.x)*ray.z-(bed.z-view.z)*ray.x)>0.571) { continue; }
            h = gum(h,view,ray,bed,vec3f(0.403,0.723,0.519),hue,4.0);
            var c: vec3f = bed+vec3f(0.061,0.731,0.067);
            h = gum(h,view,ray,c,vec3f(0.201,0.116,0.221),jelly(dice(key+17.0)),4.0);
            h = gum(h,view,ray,c+vec3f(-0.139,0.042,0.019),vec3f(0.072,0.149,0.041),vec3f(0.289,0.614,0.051),5.0);
            h = gum(h,view,ray,c+vec3f(-0.077,0.063,0.102),vec3f(0.047,0.119,0.054),vec3f(0.492,0.753,0.096),5.0);
            h = gum(h,view,ray,c+vec3f(-0.117,0.048,0.184),vec3f(0.056),hue,1.0);
            for (var k: i32 = 0; k < 4; k++) {
                var code: f32 = key+f32(k)*63.0;
                var berry: vec3f = c+vec3f(-0.164+0.092*f32(k),0.102*dice(code+31.0),0.242);
                h = gum(h,view,ray,berry,vec3f(0.033+0.039*dice(code+19.0)),jelly(dice(code+77.0)),1.0);
            }
        }
    }
    if (h.depth>6.08) {
        for (var j: i32 = 0; j < 8; j++) {
            var index: f32 = f32(j);
            var c: vec3f = vec3f(width*index/8.0,0.454+0.943*dice(index*57.0),-7.639);
            var view: vec3f = wrapEye(eye,ray,c,width);
            h = gum(h,view,ray,c,vec3f(0.578,1.097,0.601),jelly(dice(index+43.0)),4.0);
            h = gum(h,view,ray,c+vec3f(0.221,1.011,0.0),vec3f(0.184),jelly(dice(index+17.0)),1.0);
        }
    }
    return h;
}

fn mascot(h: Hit, ray: vec3f) -> vec3f {
    var col: vec3f = glaze(h.tint,h.normal,ray,normalize(vec3f(-0.491,0.77,0.39)));
    var p: vec2f = h.local.xy;
    var side: f32 = 2.0*step(0.0,p.x)-1.0;
    var q: vec2f = vec2f(abs(p.x)-0.461,p.y-0.038-side*0.089);
    if (h.material == 11.0) { q = p-vec2f(0.407,0.31); }
    var d: f32 = length(q*vec2f(1.0,0.79));
    var ink: vec3f = vec3f(0.097,0.035,0.174);
    col = mix(col,ink,1.0-smoothstep(0.213,0.227,d));
    col = mix(col,vec3f(1.0,0.971,0.919),1.0-smoothstep(0.194,0.206,d));
    var pupil: vec2f = q-vec2f(-0.079*side,0.034);
    col = mix(col,ink,1.0-smoothstep(0.111,0.129,length(pupil)));
    col += vec3f(0.947)*(1.0-smoothstep(0.022,0.037,length(pupil-vec2f(-0.05,0.043))));
    if (h.material == 10.0) {
        var smile: f32 = length(vec2f(abs(p.x)-0.066,p.y+0.118));
        col = mix(col,ink,stripe(smile-0.073,0.009)*(1.0-smoothstep(-0.158,-0.109,p.y)));
        col = mix(col,ink,stripe(length(p*vec2f(1.0,1.729)),0.036));
        col = mix(col,vec3f(1.0,0.188,0.366),0.71*cheeks*(1.0-smoothstep(0.108,0.229,length(vec2f(abs(p.x)-0.518,p.y+0.347)))));
    }
    return col;
}

fn sceneColor(offset: vec3f, p: vec2f, t: f32) -> vec3f {
    var width: f32 = 3.613+0.69*drift;
    var eye: vec3f = 0.518*offset;
    if (drift>0.0) { eye.x += width*t/TAU; }
    var ray: vec3f = rig(normalize(vec3f(p*(viewTanHalfFov/0.57735026919),-1.142)));
    var h: Hit = Hit(28.0,vec3f(0.0),vec3f(0.0),0.0,vec3f(0.0));
    h = observatory(h,eye,ray,t,width);
    h = garden(h,eye,ray,t,width);
    var sky: vec3f = mix(vec3f(0.973,0.276,0.456),vec3f(0.193,0.139,0.379),smoothstep(-0.1,0.502,ray.y));
    if (h.material < 0.5) { return sky; }
    var col: vec3f = enamel(h,ray,sprinkles*(0.42+0.58*smoothstep(0.49,0.91,h.tint.r)));
    if (h.material==10.0 || h.material==11.0) {
        col = mascot(h,ray);
        var light: f32 = length((h.local.xy-vec2f(-0.258,0.611))*vec2f(0.781,1.42));
        col += gloss*vec3f(0.861,0.713,0.627)*(1.0-smoothstep(0.057,0.173,light));
        var rim: f32 = smoothstep(0.58,0.978,length(h.local.xy));
        col = mix(col,polished(col,h,ray),0.904*rim);
        col += vec3f(0.276,0.214,0.179)*smoothstep(0.617,0.976,h.normal.y-0.337*h.normal.x);
    } else if (h.material==12.0 || h.material==13.0) {
        var phaseU: f32 = atan2(h.local.y,h.local.x+0.000001)/TAU;
        var radius: f32 = length(h.local.xy);
        var turn: f32 = 2.0*phaseU+3.796*radius;
        if (h.material==13.0) { turn = phaseU*3.0; }
        var braid: f32 = sin(turn*TAU);
        var sugar: vec3f = mix(h.tint,vec3f(1.0,0.846,0.532),smoothstep(-0.089,0.117,braid));
        if (h.material==13.0) {
            sugar = mix(vec3f(0.954,0.319,0.616),h.tint,smoothstep(-0.057,0.073,braid));
        }
        col = glaze(sugar,h.normal,ray,normalize(vec3f(-0.51,0.672,0.62)));
        col *= 0.781+0.236*smoothstep(-0.42,0.78,cos(turn*TAU+0.89));
        col = polished(col,h,ray);
    } else if (h.material==5.0) {
        var q: vec2f = h.local.xy;
        var vein: f32 = stripe(q.x+0.132*sin(3.44*q.y),0.017);
        var rib: f32 = stripe(fract(5.0*q.y-2.23*abs(q.x))-0.51,0.063);
        col = col*vec3f(0.631,0.847,0.674)+vec3f(0.207,0.227,0.044)*(0.614*vein+0.393*rib);
    } else if (h.material==2.0 || h.material==6.0) {
        var wall: vec2f = vec2f(atan2(h.local.x,h.local.z+0.000001)*0.311,h.local.y);
        col = gild(col,wall,8.0);
        col += vec3f(0.643,0.417,0.213)*dust(wall*15.0,0.157);
    } else {
        col = polished(col,h,ray);
    }
    if (h.material == 7.0) {
        var k: f32 = atan2(h.local.x,h.local.z+0.000001)/TAU;
        var glow: f32 = stripe(abs(h.local.y)-0.436,0.034);
        var shine: f32 = 0.061*cos(16.0*k+2.193*h.local.y);
        var filigree: f32 = stripe(fract(10.0*k+0.52*h.local.y)-0.5,0.052);
        col = mix(col,col*vec3f(0.306,0.38,0.457),0.64*smoothstep(0.033,0.71,abs(h.local.y)));
        col += vec3f(0.549,0.244,0.147)*(0.31*filigree+0.23*glow+shine);
    }
    if (h.material == 17.0) {
        col = glaze(h.tint,h.normal,ray,normalize(vec3f(-0.49,0.914,0.214)));
        col = col*vec3f(0.916,0.829,0.727)+vec3f(0.186,0.076,0.031);
    }
    if (h.material == 15.0) {
        var n: vec3f = h.normal;
        col = glaze(h.tint,n,ray,normalize(vec3f(-0.53,0.63,0.41)));
        col += vec3f(0.966,0.753,0.377)*gloss*stripe(n.x+0.219,0.076);
        col += vec3f(0.673,0.336,0.107)*smoothstep(0.687,0.923,n.x);
        col *= 1.0-0.39*smoothstep(0.414,0.931,abs(h.local.y));
    }
    if (h.material == 16.0) {
        var r: vec3f = reflect(ray,h.normal);
        col = mix(col,vec3f(0.014,0.832,0.941),0.408);
        col += vec3f(0.452,0.698,0.756)*smoothstep(0.348,0.993,h.normal.y);
        col += vec3f(0.556,0.762,0.898)*stripe(r.x+0.154,0.079);
    }
    if (h.material == 9.0) {
        var u: vec2f = vec2f(5.0*atan2(h.local.x,h.local.z+0.000001)/TAU+0.121,h.local.y);
        var q: vec2f = vec2f(fract(u.x)-0.5,max(0.0,u.y-0.248));
        var arch: f32 = length(q);
        var pane: vec3f = vec3f(0.188,0.061,0.264)+vec3f(0.39,0.227,0.373)*smoothstep(-0.06,0.664,u.y);
        var panel: f32 = abs(fract(10.0*q.x)-0.5);
        var bulb: f32 = length((vec2f(q.x,u.y)-vec2f(0.042,0.286))*vec2f(1.22,1.0));
        pane += vec3f(0.626,0.277,0.087)*smoothstep(0.11,0.79,1.0-2.17*bulb);
        pane *= 0.71+0.39*smoothstep(0.063,0.433,panel);
        pane += stripe(u.y-0.247,0.009)*vec3f(0.204,0.063,0.176);
        pane += vec3f(0.236,0.674,0.846)*stripe(bulb-0.151,0.009);
        pane += vec3f(0.74,0.423,0.117)*stripe(bulb,0.101);
        pane += vec3f(0.371,0.742,0.869)*stripe(q.x+0.261,0.013);
        pane += vec3f(0.761,0.392,0.183)*stripe(abs(q.x)-0.164,0.008)*stripe(u.y-0.091,0.144);
        pane += vec3f(0.81,0.381,0.191)*stripe(u.y-0.067,0.009);
        col = mix(pane,col,0.26*smoothstep(0.34,0.372,arch));
        col += vec3f(0.42,0.51,0.541)*stripe(arch-0.387,0.009);
        col += vec3f(0.557,0.772,0.947)*stripe(u.y-0.489+0.277*q.x,0.017);
        col += vec3f(0.794,0.481,0.163)*stripe(length(q-vec2f(-0.146,0.107)),0.035);
        col += vec3f(0.542,0.417,0.232)*dust(u*vec2f(7.81,5.21),0.448);
    }
    if (h.material==5.0 || h.material==6.0 || h.material==2.0) {
        col *= mix(vec3f(0.512,0.477,0.649),vec3f(0.976,0.813,0.926),smoothstep(-0.283,0.74,h.normal.y+0.24*h.normal.x));
    }
    var sunbeam: f32 = length(ray.xy-vec2f(-0.13,0.313));
    col += vec3f(0.257,0.176,0.156)/(1.0+33.0*sunbeam*sunbeam);
    var bright: vec3f = max(vec3f(0.0),col-vec3f(0.636));
    col = min(vec3f(0.636),col)+bright/(vec3f(1.0)+2.42*bright);
    col *= vec3f(0.993,0.907,0.949);
    var mist: f32 = 0.347*smoothstep(3.22,6.67,h.depth)+0.315*smoothstep(6.08,7.35,h.depth);
    return mix(col,sky,mist);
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
