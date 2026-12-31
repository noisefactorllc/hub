@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(4) var<uniform> altitude: f32;
@group(0) @binding(5) var<uniform> vegetation: f32;
@group(0) @binding(6) var<uniform> gloss: f32;
@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

const TAU: f32 = 6.28318530718;

struct Hit {
    distanceTo: f32,
    normal: vec3f,
    enamel: f32,
    relief: f32,
    lift: f32,
};

fn seed(cell: vec2f) -> f32 {
    var a: u32 = u32(i32(cell.x+8192.0))*374761393u + u32(i32(cell.y+8192.0))*668265263u;
    a = (a ^ (a >> 13u))*1274126177u;
    return f32((a ^ (a >> 16u)) & 65535u)/65536.0;
}

fn ceramic(id: f32) -> vec3f {
    var k: f32 = fract(id);
    if (k<0.17) { return vec3f(0.019,0.308,0.563); }
    if (k<0.34) { return vec3f(0.014,0.82,0.733); }
    if (k<0.46) { return vec3f(0.991,0.052,0.164); }
    if (k<0.59) { return vec3f(1.0,0.671,0.017); }
    if (k<0.69) { return vec3f(0.092,0.608,0.163); }
    if (k<0.82) { return vec3f(0.39,0.055,0.183); }
    if (k<0.91) { return vec3f(0.99,0.23,0.04); }
    return vec3f(0.08,0.42,0.50);
}

// Combine the fluted stem and the rounded cap in a single contact test.
fn columnHit(h: Hit, eye: vec3f, ray: vec3f, cap: vec3f, radius: f32, id: f32, relief: f32) -> Hit {
    var v: vec3f = cap-eye;
    var inv: f32 = 1.0/max(dot(ray.xz,ray.xz),0.00001);
    var b: f32 = dot(v.xz,ray.xz)*inv;
    var side: vec2f = v.xz-b*ray.xz;
    var disc: f32 = radius*radius-dot(side,side);
    if (disc<0.0) { return h; }
    var d: f32 = b-sqrt(disc*inv);
    var height: f32 = d*ray.y-v.y;
    if (d>0.008 && d<h.distanceTo && height<0.0) {
        var n: vec2f = (d*ray.xz-v.xz)/radius;
        return Hit(d,vec3f(n.x,0.0,n.y),id,relief,height/radius);
    }
    var f: f32 = dot(ray,v);
    var a: vec3f = v-ray*f;
    var delta: f32 = radius*radius-dot(a,a);
    if (delta>0.0) {
        var t: f32 = f-sqrt(delta);
        if (t>0.008 && t<h.distanceTo) {
            var n: vec3f = (ray*t-v)/radius;
            return Hit(t,n,id,relief,n.y);
        }
    }
    return h;
}

fn pearl(h: Hit, eye: vec3f, ray: vec3f, center: vec3f, radius: f32, id: f32, relief: f32) -> Hit {
    var v: vec3f = center-eye;
    var b: f32 = dot(ray,v);
    var side: vec3f = v-b*ray;
    var delta: f32 = radius*radius-dot(side,side);
    if (delta>0.0) {
        var d: f32 = b-sqrt(delta);
        if (d>0.008 && d<h.distanceTo) { return Hit(d,(ray*d-v)/radius,id,relief,1.0); }
    }
    return h;
}

// A rounded elbow carries the stem's fluting up through its curled lip.
fn elbow(h: Hit, eye: vec3f, ray: vec3f, root: vec3f, bend: vec3f, radius: f32, id: f32) -> Hit {
    var axis: vec3f = normalize(bend);
    var v: vec3f = root-eye;
    var d: vec3f = ray-axis*dot(ray,axis);
    var f: vec3f = v-axis*dot(v,axis);
    var inv: f32 = 1.0/max(0.00001,dot(d,d));
    var b: f32 = dot(d,f)*inv;
    var w: vec3f = f-b*d;
    var delta: f32 = radius*radius-dot(w,w);
    if (delta>0.0) {
        var t: f32 = b-sqrt(delta*inv);
        var along: f32 = dot(t*ray-v,axis);
        if (t>0.008 && t<h.distanceTo && along>0.0 && along<length(bend)) {
            var n: vec3f = (d*t-f)/radius;
            return Hit(t,n,id,1.0,along/radius);
        }
    }
    return h;
}

fn garden(h: Hit, eye: vec3f, ray: vec3f, tile: vec2f) -> Hit {
    var cell: vec2f = vec2f(tile.x,tile.y-12.0*floor(tile.y/12.0));
    var a: f32 = seed(cell);
    var b: f32 = seed(cell+vec2f(47.0,11.0));
    var c: f32 = seed(cell+vec2f(12.0,67.0));
    var k: f32 = seed(cell+vec2f(18.0,81.0));
    var bank: f32 = smoothstep(0.15,3.4,abs(tile.x-0.62*sin(0.52359878*cell.y)-0.79));
    var mound: f32 = 0.44*vegetation*(0.22+a)+0.09*sin(TAU*cell.y/12.0+tile.x);
    var rise: f32 = 0.45+mound + bank*(1.74+1.33*b+0.32*max(0.0,-tile.x)/(1.0+abs(tile.x))) + 1.21*c;
    // Keep the growth under the flight path below the lens.
    rise = min(rise,1.25)+max(0.0,rise-1.25)*(0.12+0.88*smoothstep(0.9,3.1,abs(tile.x)));
    // The tallest crooks stand in gaps between low pools of garnets.
    var lane: f32 = 1.0-smoothstep(0.57,2.25,abs(tile.x));
    var crest: f32 = 0.24+1.43*c+0.25*k;
    // The nearest crooks lean clear of the central flight line.
    var lean: f32 = 0.0;
    if (k>0.39 && k<0.59) {
        lean = (1.0-smoothstep(0.12,0.91,abs(tile.x)))*smoothstep(0.51,0.814,c);
    }
    rise = mix(rise,crest,lane)-0.595*lean;
    // A line above the tallest branch or entirely behind the first hit
    // cannot reach this stem, even at the near and far edges of its crown.
    var offset: vec2f = tile-eye.xz;
    var speed: f32 = max(0.00001,length(ray.xz));
    var middle: f32 = dot(offset,ray.xz)/(speed*speed);
    var extent: f32 = 0.867/speed;
    if (middle+extent<0.0 || middle-extent>h.distanceTo) { return h; }
    if (eye.y+middle*ray.y-abs(ray.y)*extent>rise+0.953) { return h; }
    var radius: f32 = (0.098+0.144*k)*(1.0-0.179*lean);
    var top: vec3f = vec3f(tile.x+0.23*(b-0.5)+0.094*lean,rise,tile.y+0.17*(k-0.5)+0.209*lean);
    var best: Hit = columnHit(h,eye,ray,top,radius,a,1.0);
    if (k>0.39) {
        var side: f32 = sign(c-0.486);
        var reach: vec3f = vec3f((0.073+0.155*a)*side,0.14+0.213*b,0.084);
        var tip: vec3f = top+reach;
        best = elbow(best,eye,ray,top,reach,radius,a);
        var diff: vec3f = tip-eye;
        var closest: vec3f = diff-ray*clamp(dot(diff,ray),0.0,best.distanceTo);
        if (dot(closest,closest)<5.49*radius*radius) {
            best = pearl(best,eye,ray,tip,radius,a,1.0);
            if (k<0.59) {
                // A crook of porcelain bends across the valley and back down.
                var neck: vec3f = radius*vec3f(0.92*side,0.22,0.43);
                var end: vec3f = tip+neck;
                best = elbow(best,eye,ray,tip,neck,0.95*radius,a);
                best = pearl(best,eye,ray,end,0.95*radius,a,1.0);
                var hook: vec3f = radius*vec3f(0.18*side,-0.74,0.22);
                best = elbow(best,eye,ray,end,hook,0.79*radius,a+0.08);
                best = pearl(best,eye,ray,end+hook,0.79*radius,a+0.08,1.0);
                best = pearl(best,eye,ray,end+hook+radius*vec3f(0.0,0.14,0.72),0.54*radius,c,2.0);
                best = pearl(best,eye,ray,tip+radius*vec3f(-0.66*side,0.46,0.68),0.44*radius,k,0.0);
                best = pearl(best,eye,ray,tip+radius*vec3f(-0.28*side,0.86,0.59),0.29*radius,b,0.0);
            } else if (k>0.788) {
                // Layered, drooping leaves form a ruffled tassel over a glass seed.
                best = pearl(best,eye,ray,tip+radius*vec3f(0.0,0.55,0.0),0.81*radius,b,0.0);
                best = pearl(best,eye,ray,tip+radius*vec3f(0.12,0.16,0.92),0.64*radius,b+0.24,3.0);
                for (var i: i32 = 0; i<5; i += 1) {
                    var ang: f32 = 0.66*f32(i)-1.32;
                    var leaf: vec3f = vec3f(sin(ang),-0.31-0.48*cos(ang+1.33*a),cos(ang));
                    var joint: vec3f = tip+radius*(0.65*leaf+vec3f(0.0,0.75,0.0));
                    var fan: vec3f = radius*vec3f(0.51*leaf.x,-0.82+0.57*leaf.y,0.41*leaf.z);
                    var tone: f32 = c+f32(i)*0.036;
                    best = pearl(best,eye,ray,joint,0.39*radius,tone,1.0);
                    best = elbow(best,eye,ray,joint,fan,0.39*radius,tone);
                    best = pearl(best,eye,ray,joint+fan,0.39*radius,tone,1.0);
                    best = pearl(best,eye,ray,joint+fan+radius*vec3f(0.0,-0.29,0.054),0.18*radius,k+0.07,0.0);
                }
            } else {
                best = pearl(best,eye,ray,tip+radius*vec3f(0.16,0.33,0.97),0.68*radius,a+0.33,2.0);
                best = pearl(best,eye,ray,tip+radius*vec3f(-0.82,0.95,0.57),0.38*radius,k,2.0);
                best = pearl(best,eye,ray,tip+radius*vec3f(0.53,1.16,0.41),0.38*radius,b+0.36,2.0);
                // A ridge of smaller beads under the fluted lip.
                best = pearl(best,eye,ray,tip+radius*vec3f(-0.72,0.26,0.79),0.24*radius,b+0.11,0.0);
                best = pearl(best,eye,ray,tip+radius*vec3f(-0.82,-0.11,0.54),0.29*radius,k+0.63,0.0);
                best = pearl(best,eye,ray,tip+radius*vec3f(0.71,-0.23,0.76),0.27*radius,a+0.58,0.0);
                best = pearl(best,eye,ray,tip+radius*vec3f(0.31,0.99,0.61),0.19*radius,k,0.0);
            }
        }
    } else {
        best = pearl(best,eye,ray,top+vec3f(0.0,0.18*radius,0.0),radius*(1.06+0.26*c),b,0.0);
    }
    var bud: vec3f = top+vec3f(0.28+0.09*c,-0.88+1.04*a,0.08-0.22*k);
    best = columnHit(best,eye,ray,bud,0.044+0.043*c,c,1.0);
    best = pearl(best,eye,ray,bud,0.073+0.086*b,c+0.07,0.0);
    var lower: vec3f = top+vec3f(-0.31,-0.11-0.30*k,0.21);
    best = columnHit(best,eye,ray,lower,0.074+0.091*a,k,1.0);
    best = pearl(best,eye,ray,lower+vec3f(0.0,0.08,0.0),0.097+0.084*b,k+0.02,0.0);
    best = pearl(best,eye,ray,bud+vec3f(0.014,-0.109,0.123),0.078,a+0.63,2.0);
    best = pearl(best,eye,ray,bud+vec3f(-0.086,-0.206,0.043),0.065,k+0.15,0.0);
    var curl: vec3f = lower+vec3f(-0.007,-0.16,0.16);
    var edge: vec3f = curl-eye;
    var delta: vec3f = edge-ray*clamp(dot(edge,ray),0.0,best.distanceTo);
    if (dot(delta,delta)<0.095) {
        // Tiny clutches of glass berries between neighboring trunks.
        best = pearl(best,eye,ray,curl,0.093,k+0.17,2.0);
        best = pearl(best,eye,ray,curl+vec3f(0.096,-0.07,-0.01),0.077,b,0.0);
        best = pearl(best,eye,ray,curl+vec3f(-0.02,-0.12,0.017),0.066,c+0.15,0.0);
        best = pearl(best,eye,ray,curl+vec3f(0.055,-0.17,0.041),0.041,b+0.06,0.0);
        best = pearl(best,eye,ray,curl+vec3f(-0.093,-0.053,-0.008),0.049,c,0.0);
        best = pearl(best,eye,ray,curl+vec3f(-0.091,0.013,0.045),0.037,k+0.46,0.0);
        best = pearl(best,eye,ray,curl+vec3f(0.053,-0.054,0.066),0.034,a,0.0);
    }
    // Restrict the smaller reef pearls to rays entering the mound.
    var anchor: vec3f = vec3f(tile.x,0.171+0.61*rise,tile.y+0.19);
    var v: vec3f = anchor+vec3f(0.0,0.11,0.0)-eye;
    var off: vec3f = v-ray*clamp(dot(v,ray),0.0,best.distanceTo);
    if (dot(off,off)>0.711) { return best; }
    best = pearl(best,eye,ray,anchor,0.424,b,3.0);
    best = pearl(best,eye,ray,anchor+vec3f(-0.26,0.06,-0.43),0.28,c,0.0);
    best = pearl(best,eye,ray,anchor+vec3f(0.21,0.30,0.26),0.23,c+0.45,0.0);
    best = pearl(best,eye,ray,anchor+vec3f(-0.26,0.29,0.28),0.17,k+0.35,2.0);
    best = pearl(best,eye,ray,anchor+vec3f(0.03,0.35,0.32),0.11,a+0.14,0.0);
    best = pearl(best,eye,ray,anchor+vec3f(0.15,0.13,0.46),0.098,a,0.0);
    best = pearl(best,eye,ray,anchor+vec3f(-0.09,0.14,0.45),0.123,b+0.30,0.0);
    var fork: vec3f = anchor+vec3f(-0.186,0.44,0.074);
    var stem: vec3f = fork-eye;
    var axial: vec3f = stem-ray*clamp(dot(stem,ray),0.0,best.distanceTo);
    if (dot(axial,axial)<0.124) {
        best = pearl(best,eye,ray,fork,0.141,b+0.53,2.0);
        best = pearl(best,eye,ray,fork+vec3f(0.145,0.022,-0.062),0.077,k+0.32,0.0);
        best = pearl(best,eye,ray,fork+vec3f(-0.037,0.11,0.104),0.055,a+0.77,0.0);
        best = pearl(best,eye,ray,fork+vec3f(0.066,0.055,0.131),0.068,c+0.32,0.0);
        best = pearl(best,eye,ray,fork+vec3f(0.159,-0.07,0.184),0.09,b+0.41,0.0);
        best = pearl(best,eye,ray,fork+vec3f(0.055,-0.05,0.204),0.051,a+0.61,0.0);
    }
    best = pearl(best,eye,ray,anchor+vec3f(-0.221,0.247,0.34),0.075,k,0.0);
    best = pearl(best,eye,ray,anchor+vec3f(-0.35,0.093,0.29),0.056,a,2.0);
    best = pearl(best,eye,ray,anchor+vec3f(-0.098,0.384,0.249),0.055,c+0.36,0.0);
    best = pearl(best,eye,ray,anchor+vec3f(0.11,0.243,0.374),0.067,a+0.44,0.0);
    best = pearl(best,eye,ray,anchor+vec3f(0.214,0.329,0.281),0.063,k,0.0);
    best = pearl(best,eye,ray,anchor+vec3f(0.339,0.248,0.233),0.059,c+0.15,2.0);
    // Loose crown of pearls across the bank, with off-center frets.
    var crown: vec3f = anchor+vec3f(-0.061+0.183*a,0.344+0.129*c,0.318);
    var q: vec3f = crown-eye;
    var nearRay: vec3f = q-ray*clamp(dot(q,ray),0.0,best.distanceTo);
    if (dot(nearRay,nearRay)>0.055) { return best; }
    best = pearl(best,eye,ray,crown,0.117,k+0.34,0.0);
    best = pearl(best,eye,ray,crown+vec3f(-0.129,0.069,-0.013),0.075,b,0.0);
    best = pearl(best,eye,ray,crown+vec3f(-0.163,-0.012,0.042),0.057,c,2.0);
    best = pearl(best,eye,ray,crown+vec3f(0.129,-0.031,0.064),0.064,a+0.31,0.0);
    best = pearl(best,eye,ray,crown+vec3f(0.049,0.084,0.083),0.045,b+0.06,0.0);
    best = pearl(best,eye,ray,crown+vec3f(-0.052,-0.037,0.117),0.043,b+0.73,0.0);
    best = pearl(best,eye,ray,crown+vec3f(-0.089,0.044,0.091),0.051,b+0.82,0.0);
    best = pearl(best,eye,ray,crown+vec3f(0.16,0.044,0.053),0.035,a,0.0);
    return best;
}

// Traverse along the dominant horizontal axis, including when the rig
// faces back along the valley. Only the cells crossing this ray can matter.
fn traceGarden(eye: vec3f, ray: vec3f) -> Hit {
    var hit: Hit = Hit(20.0,vec3f(0.0,1.0,0.0),0.0,0.0,0.0);
    var along: vec2f = vec2f(0.0,1.0);
    if (abs(ray.x)>abs(ray.z)) { along = vec2f(1.0,0.0); }
    var across: vec2f = along.yx;
    var velocity: f32 = dot(ray.xz,along);
    var inv: f32 = 1.0/max(0.00001,abs(velocity));
    var direction: f32 = sign(velocity);
    var start: f32 = dot(eye.xz,along);
    var span: f32 = length(ray.xz);
    if (span < 0.00001) { direction = -1.0; }
    for (var i: i32 = 0; i<22; i += 1) {
        var row: f32 = floor(start+0.5)+direction*(f32(i)-1.0);
        var d: f32 = (row-start)*direction*inv;
        if (d-0.8*inv>hit.distanceTo) { break; }
        var column: f32 = floor(dot(eye.xz+ray.xz*d,across)+0.5);
        for (var j: i32 = -1; j<=1; j += 1) {
            var tile: vec2f = along*row+across*(column+f32(j));
            var off: vec2f = tile-eye.xz;
            if (abs(off.x*ray.z-off.y*ray.x)>0.852*span) { continue; }
            hit = garden(hit,eye,ray,tile);
        }
    }
    return hit;
}

fn porcelain(hit: Hit, eye: vec3f, ray: vec3f) -> vec3f {
    var p: vec3f = eye+hit.distanceTo*ray;
    var n: vec3f = normalize(hit.normal);

    var angle: f32 = atan2(n.x,n.z);
    var angleY: f32 = atan2(n.y,length(n.xz));
    var dye: vec3f = ceramic(hit.enamel);
    var remote: f32 = smoothstep(4.5,11.0,hit.distanceTo);
    var sunset: f32 = smoothstep(0.38,1.85,-p.x)*smoothstep(3.1,8.14,hit.distanceTo);
    var fruitTint: vec3f = mix(vec3f(0.98,0.05,0.078),vec3f(1.0,0.431,0.014),fract(4.0*hit.enamel));
    // Latitude grooves carry fine brass threads and granulated collars.
    var seedAngle: f32 = TAU*hit.enamel;
    var lathe: vec3f = vec3f(n.z,0.0,-n.x);
    var lift: f32 = hit.lift;
    if (hit.relief!=1.0 || hit.lift>0.0) { lift = n.y; }
    var curl: f32 = 0.68*sin(6.0*angle+3.6*lift+seedAngle)+0.37*sin(4.0*lift+seedAngle);
    if (hit.relief==1.0) { curl *= 0.16; }
    var longitude: f32 = angle+0.064*curl;
    // The flutes fade into plain glaze before they meet at a pole.
    var open: f32 = 1.0;
    if (hit.relief==3.0 || (hit.relief==1.0 && hit.lift>0.0)) { open = 1.0-smoothstep(0.48,0.86,n.y); }
    var bands: f32 = 0.5+0.5*open*cos(13.0*longitude-0.39*lift);
    var w: f32 = 52.0*longitude-1.56*lift;
    var thread: f32 = open*pow(max(0.0,cos(w)),5.0);
    var trim: f32 = 0.0;
    var relief: f32 = 0.0;
    var metal: vec3f = vec3f(1.0,0.565,0.094);
    var brass: vec3f = vec3f(1.0,0.77,0.33);
    if (hit.relief==1.0 || hit.relief==3.0) {
        var grooves: f32 = sin(13.0*longitude-0.39*lift);
        if (hit.relief==3.0) {
            grooves = sin(29.0*lift+4.4*curl+0.71*sin(6.0*angle));
            n = normalize(n+vec3f(0.0,0.19*grooves,0.0));
        }
        var border: f32 = smoothstep(0.95,1.0,bands);
        var collar: f32 = smoothstep(0.76,0.99,cos(14.0*lift+3.71*curl));
        dye = mix(dye,ceramic(hit.enamel+0.19),0.21+0.29*bands);
        dye *= 0.80+0.24*bands+0.12*thread;
        trim = 0.12*border+0.20*thread*collar;
        dye = mix(dye,metal,trim);
        dye = mix(dye,vec3f(0.041,0.502,0.662),0.31*(1.0-sunset));
        n = normalize(n+open*lathe*(0.22*grooves+0.078*sin(w)));
        relief = open*(collar*0.61+0.13);
    } else if (hit.relief==2.0) {
        // Concentric glass lenses, recessed in rope and gilt.
        var front: vec2f = vec2f(n.x,0.91*n.y-0.42*n.z);
        var rho: f32 = length(front);
        var ring: f32 = 22.0*rho;
        var grooves: f32 = 0.5+0.5*cos(ring);
        var wire: f32 = smoothstep(0.81,1.0,cos(44.0*rho+0.59*curl));
        trim = wire*smoothstep(0.37,0.52,rho);
        var tubeColor: vec3f = mix(dye,ceramic(hit.enamel+0.51),0.51*grooves);
        dye = mix(tubeColor*(0.45+0.63*grooves),brass,trim*0.61);
        var glass: vec3f = mix(vec3f(0.012,0.057,0.21),ceramic(hit.enamel+0.08),0.48*smoothstep(0.16,0.36,rho));
        dye = mix(glass,dye,smoothstep(0.325,0.38,rho));
        dye += metal*0.53*exp(-95.0*abs(rho-0.361));
        n = normalize(n+vec3f(front,0.0)*(0.38*sin(ring)+0.71*(1.0-smoothstep(0.26,0.4,rho))));
        relief = 0.59*smoothstep(0.71,0.83,rho);
    } else {
        relief = (1.0-smoothstep(-0.56,0.02,lift))*smoothstep(-0.98,-0.76,lift);
        dye = mix(dye,metal,0.09*relief*bands);
    }
    // Pearled relief on the lower glass and between flutes. The number of
    // cells around the axis is integral to close the engraving at the seam.
    var row: f32 = (lift+0.06*curl)*9.0;
    var cell: vec2f = vec2f(30.0*longitude/TAU+0.5*floor(row),row);
    var spot: vec2f = fract(cell)-vec2f(0.5);
    var rr: f32 = dot(spot,spot);
    var grain: f32 = relief*(1.0-smoothstep(0.08,0.163,rr));
    dye = mix(dye,mix(brass,ceramic(hit.enamel+0.34),0.55),grain*0.50);
    dye *= 1.0-0.21*relief*exp(-29.0*abs(rr-0.17));
    n = normalize(n+grain*(lathe*spot.x+vec3f(0.0,spot.y,0.0))*1.12);
    dye = mix(dye,fruitTint,0.847*sunset);
    var r: vec3f = reflect(ray,n);
    var edge: f32 = 1.0-clamp(dot(-ray,n),0.0,1.0);
    var light: f32 = clamp(dot(n,normalize(vec3f(0.82,0.57,-0.36))),0.0,1.0);
    var sky: f32 = max(n.y,0.0);
    var ao: f32 = (0.50+0.50*smoothstep(-0.25,0.94,p.y))*(0.74+0.26*smoothstep(-6.0,0.0,hit.lift));
    var col: vec3f = dye*(vec3f(0.13,0.15,0.28)+vec3f(0.35,0.43,0.53)*sky+vec3f(1.71,1.13,0.51)*light);
    col += vec3f(1.18,0.69,0.135)*pow(max(0.0,dot(n,normalize(vec3f(0.68,0.13,-0.63)))),4.0);
    var warm: f32 = max(0.0,dot(r,normalize(vec3f(0.78,0.54,-0.41))));
    var cold: f32 = max(0.0,dot(r,normalize(vec3f(-0.53,0.72,-0.64))));
    var sharp: f32 = 0.86;
    col += gloss*(vec3f(1.1,0.83,0.49)*(1.32*pow(warm,39.0*sharp)+0.49*pow(warm,6.5))+
        vec3f(0.36,0.72,1.0)*(1.07*pow(cold,48.0*sharp)+0.38*pow(cold,4.0)));
    col += (0.21+trim)*pow(edge,3.0)*vec3f(0.17,0.54,0.72);
    var sunRim: f32 = pow(edge,2.4)*smoothstep(-0.15,0.77,n.x+n.y);
    col += vec3f(1.0,0.70,0.25)*1.21*sunRim*gloss;
    // A bank of white windows on the left, and the amber studio lamp.
    var window: f32 = max(0.0,dot(r,normalize(vec3f(-0.28,0.86,0.281))));
    var lamp: f32 = max(0.0,dot(r,normalize(vec3f(0.67,0.59,0.21))));
    var strip: f32 = smoothstep(0.81,0.98,cos(28.0*r.x+6.0*r.z));
    col += gloss*(vec3f(0.28,0.57,0.84)*pow(window,26.0)*(0.64+strip)+vec3f(1.33,0.96,0.46)*pow(lamp,38.0));
    col += gloss*vec3f(1.0,0.59,0.17)*pow(max(0.0,dot(r,normalize(vec3f(0.67,-0.44,0.18)))),7.0)*(0.23+0.73*grain);
    col += 0.35*brass*trim*light;
    // Amber at the edge of the beads, cool occlusion in the hollows.
    var bottom: f32 = 1.0-smoothstep(-0.58,0.36,n.y);
    col *= ao*(1.0-0.45*bottom-0.164*(1.0-remote));
    var recess: f32 = (1.0-smoothstep(0.71,1.76,p.y))*(1.0-remote);
    col *= 1.0-0.237*recess;
    col += vec3f(0.33,0.112,0.016)*sunRim;
    col *= mix(vec3f(0.66,0.86,0.92),vec3f(1.13,1.03,0.88),smoothstep(-0.65,0.74,p.x));
    // Sunset reaches the far slopes and melts them into coral haze.
    col += remote*dye*vec3f(0.46,0.17,0.09);
    col += sunset*(0.443*fruitTint+vec3f(0.205,0.071,0.023));
    var haze: vec3f = mix(vec3f(0.19,0.13,0.29),vec3f(0.95,0.44,0.26),clamp(0.30-1.1*ray.x,0.0,0.8));
    col += vec3f(0.23,0.137,0.013)*max(0.0,n.x);
    // Cool fill lifts the shaded side of the valley between the warm rims.
    var shade: f32 = (1.0-smoothstep(0.07,0.57,max(col.r,max(col.g,col.b))))*(1.0-0.71*sunset);
    col += vec3f(0.019,0.032,0.063)+vec3f(0.012,0.028,0.042)*(1.0-light);
    col += vec3f(0.016,0.088,0.156)*shade;
    col *= 1.013;
    col = max(vec3f(0.0),col*1.12-vec3f(0.034,0.028,0.03));
    var excess: vec3f = max(vec3f(0.0),col-vec3f(0.70));
    col -= excess*excess/(excess+vec3f(0.51));
    haze += vec3f(0.02,0.09,0.12)*smoothstep(0.03,0.54,ray.x);
    return mix(col,haze,smoothstep(9.71,20.0,hit.distanceTo));
}

fn rigEye(eye: vec3f, distanceToSubject: f32) -> vec3f {
    var v: vec3f = -viewMatrix[3].xyz;
    var position: vec3f = vec3f(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v));
    return eye+(position-vec3f(0.0,0.0,5.0))*(distanceToSubject/5.0);
}

fn rigRay(coord: vec2f, lens: f32, pitch: f32) -> vec3f {
    var uv: vec2f = (coord-0.5*fullResolution)/(fullResolution.y*zoom);
    var d: vec3f = normalize(vec3f(uv*(viewTanHalfFov/0.57735026919),-lens));
    var v: vec3f = vec3f(dot(viewMatrix[0].xyz,d),dot(viewMatrix[1].xyz,d),dot(viewMatrix[2].xyz,d));
    var c: f32 = cos(pitch);
    var s: f32 = sin(pitch);
    return vec3f(v.x, c*v.y-s*v.z, s*v.y+c*v.z);
}

fn renderAt(coord: vec2f) -> vec4f {
    var t: f32 = fract(fract(time)+phase);
    // Rig translations and rays share the pitched basis of the opening shot.
    var pitch: f32 = -0.644;
    var offset: vec3f = rigEye(vec3f(0.0),3.9);
    var eye: vec3f = vec3f(offset.x,altitude+cos(pitch)*offset.y-sin(pitch)*offset.z,
                    -12.0*t+sin(pitch)*offset.y+cos(pitch)*offset.z);
    var ray: vec3f = rigRay(coord,0.70,pitch);
    var hit: Hit = traceGarden(eye,ray);
    var sky: vec3f = mix(vec3f(0.023,0.085,0.218),vec3f(0.125,0.211,0.343),smoothstep(-0.04,0.32,ray.y));
    if (hit.distanceTo>19.7) { return vec4f(sky,20.0); }
    var air: f32 = smoothstep(15.9,19.7,hit.distanceTo);
    return vec4f(mix(porcelain(hit,eye,ray),sky,air),mix(hit.distanceTo,20.0,air));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    return renderAt(pos.xy);
}
