@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(4) var<uniform> drift: f32;
@group(0) @binding(5) var<uniform> gloss: f32;
@group(0) @binding(6) var<uniform> marbling: f32;
@group(0) @binding(7) var<uniform> ripples: f32;
@group(0) @binding(8) var<uniform> alpha: f32;
@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(11) var inputTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const LENS: f32 = 1.35;
const STREET: f32 = -1.65;

struct Hit {
    distanceTo: f32,
    normal: vec3f,
    kind: f32,
};

fn lacquer(kind: f32) -> vec3f {
    if (kind < 1.5) { return vec3f(1.0, 0.69, 0.075); }
    if (kind < 2.5) { return vec3f(1.0, 0.15, 0.54); }
    if (kind < 3.5) { return vec3f(0.98, 0.60, 0.77); }
    if (kind < 4.5) { return vec3f(0.06, 0.88, 0.91); }
    if (kind < 5.5) { return vec3f(1.0, 0.43, 0.22); }
    if (kind < 6.5) { return vec3f(0.65, 0.30, 0.65); }
    if (kind < 7.5) { return vec3f(1.0, 0.76, 0.09); }
    return vec3f(0.98, 0.33, 0.51);
}

// The sweets are placed on depth planes relative to the opening lens.
fn sweet(h: Hit, eye: vec3f, ray: vec3f, shape: vec4f, kind: f32) -> Hit {
    var center: vec3f = vec3f(shape.xy * (shape.z / LENS), -shape.z);
    var radius: f32 = shape.w * shape.z / LENS;
    var v: vec3f = center - eye;
    var b: f32 = dot(v, ray);
    var side: vec3f = v - b * ray;
    var delta: f32 = radius * radius - dot(side, side);
    if (delta > 0.0) {
        var t: f32 = b - sqrt(delta);
        if (t > 0.001 && t < h.distanceTo) {
            return Hit(t, (ray * t - v) / radius, kind);
        }
    }
    return h;
}

// A lane repeats in world space. At the ray's entry into the vertical
// cylinder only the nearest bead and its next neighbor can be first.
// The next bead's equator either intersects the ray or lies past the exit.
fn rising(h: Hit, eye: vec3f, ray: vec3f, shape: vec4f, kind: f32, pitch: f32, t: f32) -> Hit {
    var scale: f32 = shape.z / LENS;
    var delta: vec2f = vec2f(shape.x*scale,-shape.z) - eye.xz;
    var radius: f32 = shape.w*scale;
    var lateral2: f32 = dot(ray.xz,ray.xz);
    var crossDist: f32 = delta.x*ray.z-delta.y*ray.x;
    if (crossDist*crossDist > radius*radius*lateral2) { return h; }
    var inv: f32 = 1.0/max(lateral2,1e-10);
    var closest: f32 = dot(delta,ray.xz)*inv;
    var side: vec2f = delta - closest*ray.xz;
    var disc: f32 = radius*radius - dot(side,side);
    if (disc <= 0.0) { return h; }
    var extent: f32 = sqrt(disc*inv);
    var entry: f32 = max(0.0,closest-extent);
    if (entry >= h.distanceTo || closest+extent < 0.0) { return h; }
    var start: f32 = (eye.y+ray.y*entry)/scale;
    var origin: f32 = shape.y+pitch*(t/TAU);
    if (drift <= 0.0) { origin = shape.y + pitch*fract(phase); }
    var bead: vec4f = shape;
    bead.y = origin + pitch*floor((start-origin)/pitch+0.5);
    var first: Hit = sweet(h,eye,ray,bead,kind);
    var travel: f32 = (min(first.distanceTo,closest+extent)-entry)*abs(ray.y)/scale;
    if (travel + shape.w >= 0.5*pitch) {
        bead.y += sign(ray.y)*pitch;
        return sweet(first,eye,ray,bead,kind);
    }
    return first;
}

// Each lane advances one spacing per loop. Vary the spacing to set
// the travel distance without breaking phase at the end of a loop.
fn spacing() -> f32 {
    return 0.62 + 0.60 * drift;
}

// Intersect a stretched sweet in its local space. The shear lets the
// pulled sugar lean while its lower edge remains attached to the stalk.
fn pulled(h: Hit, eye: vec3f, ray: vec3f, shape: vec4f, kind: f32, stretch: vec2f) -> Hit {
    var v: vec3f = vec3f(shape.xy * (shape.z / LENS), -shape.z) - eye;
    var radius: f32 = shape.w * shape.z / LENS;
    var d: vec3f = vec3f(ray.x-ray.y*stretch.y, ray.y/stretch.x,ray.z);
    var c: vec3f = vec3f(v.x-v.y*stretch.y, v.y/stretch.x,v.z);
    var inv: f32 = 1.0/dot(d,d);
    var b: f32 = dot(c,d)*inv;
    var side: vec3f = c-b*d;
    var delta: f32 = radius*radius-dot(side,side);
    if (delta > 0.0) {
        var t: f32 = b-sqrt(delta*inv);
        if (t > 0.001 && t < h.distanceTo) {
            var n: vec3f = d*t-c;
            return Hit(t,normalize(vec3f(n.x,n.y/stretch.x-n.x*stretch.y,n.z)),kind);
        }
    }
    return h;
}

// Vertical syrup threads stretch between the floor and suspended clusters.
fn syrupThread(h: Hit, eye: vec3f, ray: vec3f, shape: vec4f, kind: f32) -> Hit {
    var v: vec2f = vec2f(shape.x * shape.z / LENS, -shape.z) - eye.xz;
    var radius: f32 = shape.w * shape.z / LENS;
    var inv: f32 = 1.0 / max(dot(ray.xz, ray.xz), 0.000001);
    var b: f32 = dot(v, ray.xz) * inv;
    var side: vec2f = v - b * ray.xz;
    var delta: f32 = radius * radius - dot(side, side);
    if (delta > 0.0) {
        var t: f32 = b - sqrt(delta * inv);
        var n: vec2f = (ray.xz * t - v) / radius;
        if (t > 0.001 && t < h.distanceTo && eye.y + ray.y * t < shape.y * shape.z / LENS) {
            return Hit(t, vec3f(n.x, 0.0, n.y), kind + 10.0);
        }
    }
    return h;
}

// A lane stores its opening silhouette, lacquer and relative travel.
struct Lane {
    shape: vec4f,
    kind: f32,
    travel: f32,
};

const LANES = array<Lane,14>(
    Lane(vec4f(-0.059,0.283,5.7,0.126),1.0,0.89),
    Lane(vec4f(-0.156,-0.081,5.4,0.116),2.0,0.81),
    Lane(vec4f(0.156,0.12,6.1,0.06),3.0,0.74),
    Lane(vec4f(0.20,0.253,7.9,0.056),4.0,0.92),
    Lane(vec4f(-0.027,-0.026,9.4,0.109),8.0,0.82),
    Lane(vec4f(0.075,0.442,7.2,0.025),5.0,1.08),
    Lane(vec4f(0.053,0.411,7.6,0.012),1.0,1.04),
    Lane(vec4f(0.051,0.390,7.6,0.010),5.0,1.04),
    Lane(vec4f(-0.149,0.452,7.0,0.017),5.0,1.01),
    Lane(vec4f(-0.347,0.191,6.95,0.138),4.0,0.97),
    Lane(vec4f(0.374,0.047,6.4,0.110),2.0,0.78),
    Lane(vec4f(0.630,0.211,7.1,0.183),8.0,0.93),
    Lane(vec4f(0.835,0.011,5.8,0.146),7.0,1.03),
    Lane(vec4f(-0.744,0.040,7.2,0.185),1.0,0.77)
);

fn treasures(eye: vec3f, ray: vec3f, t: f32) -> Hit {
    var h: Hit = Hit(100.0, vec3f(0.0), 0.0);
    var interval: f32 = spacing();
    h = sweet(h,eye,ray,vec4f(0.062,-0.186,7.7,0.108),7.0);
    h = sweet(h,eye,ray,vec4f(0.136,-0.461,4.5,0.099),5.0);
    h = sweet(h,eye,ray,vec4f(0.187,-0.297,6.6,0.039),4.0);
    h = syrupThread(h,eye,ray,vec4f(0.11,0.073,7.05,0.003),3.0);
    h = pulled(h,eye,ray,vec4f(0.105,-0.199,7.05,0.017),4.0,vec2f(1.81,0.19));
    h = sweet(h,eye,ray,vec4f(-0.414,-0.17,6.2,0.157),5.0);
    h = sweet(h,eye,ray,vec4f(0.520,-0.191,7.4,0.111),3.0);
    h = sweet(h,eye,ray,vec4f(-0.62,-0.374,5.1,0.115),4.0);
    for (var i: i32 = 0; i < 14; i += 1) {
        let lane = LANES[i];
        h = rising(h,eye,ray,lane.shape,lane.kind,lane.travel*interval,t);
    }
    return h;
}

// A second street curves behind the camera as well as the opening shot.
// Cull each spire by its projected footprint before testing the drips.
fn arcade(nearHit: Hit, eye: vec3f, ray: vec3f, t: f32) -> Hit {
    var h: Hit = nearHit;
    var lateral: f32 = length(ray.xz);
    for (var i: i32 = 0; i < 78; i += 1) {
        var j: f32 = f32(i);
        var angle: f32 = TAU * (j * 0.618032 + 0.23);
        var radius: f32 = 19.5 + 9.5*fract(j*0.49283);
        var c: vec2f = vec2f(cos(angle),sin(angle))*radius - vec2f(0.0,6.75);
        var delta: vec2f = c-eye.xz;
        if (dot(delta,ray.xz) < -2.1*lateral ||
            abs(delta.x*ray.z-delta.y*ray.x) > 2.1*lateral) { continue; }
        var high: f32 = 0.77 + 7.48*fract(0.417*j);
        var w: f32 = 0.31 + 1.18*fract(0.327*j);
        var paint: f32 = 1.0 + floor(6.0*fract(j*0.762));
        var e: vec3f = eye - vec3f(c.x,0.0,c.y+LENS);
        h = syrupThread(h,e,ray,vec4f(0.0,high,LENS,0.19*w),paint);
        var lip: f32 = 0.36+fract(j*0.719)*0.59;
        h = pulled(h,e,ray,vec4f(0.0,high-w*0.31,LENS,w*0.59),8.0-paint,vec2f(1.54,0.19));
        h = pulled(h,e,ray,vec4f(0.0,high-w*0.51,LENS,w*0.46),paint,vec2f(1.28,0.24));
        h = pulled(h,e,ray,vec4f(w*0.49,high-w*0.36,LENS,w*0.061),paint,vec2f(lip,3.31));
        h = sweet(h,e,ray,vec4f(w*0.49,high-w*0.57,LENS,w*0.09),paint);
        h = pulled(h,e,ray,vec4f(0.0,high,LENS,0.68*w),paint,vec2f(1.44,0.3));
        h = pulled(h,e,ray,vec4f(0.16*w,0.0,LENS,w),8.0-paint,vec2f(1.7,0.09));
        h = rising(h,e,ray,vec4f(-0.7*w,high+0.88*w,LENS,0.33*w),3.0,9.0*spacing(),t);
    }
    return h;
}

// Both ends inside the empty central disk means the entire segment is clear.
fn outsideStreet(h: Hit, eye: vec3f, ray: vec3f, t: f32) -> Hit {
    var start: vec2f = eye.xz+vec2f(0.0,6.75);
    var endPoint: vec2f = start + ray.xz*h.distanceTo;
    if (max(dot(start,start),dot(endPoint,endPoint)) < 17.3*17.3) { return h; }
    return arcade(h,eye,ray,t);
}

fn plaza(eye: vec3f, ray: vec3f, t: f32, limit: f32) -> Hit {
    var h: Hit = treasures(eye,ray,t);
    h.distanceTo = min(h.distanceTo,limit);
    h = syrupThread(h,eye,ray,vec4f(0.052,0.413,8.4,0.0014),1.0);
    h = syrupThread(h,eye,ray,vec4f(-0.153,0.555,7.5,0.0029),1.0);
    h = syrupThread(h,eye,ray,vec4f(-0.173,0.408,15.5,0.0014),5.0);
    h = rising(h,eye,ray,vec4f(-0.171,0.401,15.5,0.009),5.0,0.58*spacing(),t);
    h = rising(h,eye,ray,vec4f(0.101,0.387,12.5,0.017),6.0,0.70*spacing(),t);
    h = rising(h,eye,ray,vec4f(0.184,0.449,8.6,0.013),4.0,0.95*spacing(),t);
    h = pulled(h,eye,ray,vec4f(0.091,0.518,10.1,0.0088),3.0,vec2f(5.68,-0.07));
    h = syrupThread(h, eye, ray, vec4f(-0.071, 0.751, 11.2, 0.011), 2.0);
    h = syrupThread(h, eye, ray, vec4f(-0.097,0.680,18.0,0.003),3.0);
    h = pulled(h, eye, ray, vec4f(-0.071,0.381,11.2,0.014), 2.0, vec2f(6.2,0.03));
    h = pulled(h, eye, ray, vec4f(-0.213,0.244,10.4,0.063), 8.0, vec2f(1.19,0.19));
    h = pulled(h, eye, ray, vec4f(0.121,0.284,11.8,0.038),5.0,vec2f(1.47,0.23));
    h = pulled(h, eye, ray, vec4f(0.081,0.227,15.4,0.031),6.0,vec2f(1.31,-0.36));
    h = pulled(h, eye, ray, vec4f(0.174,0.367,14.2,0.068),8.0,vec2f(0.81,-0.19));
    h = syrupThread(h, eye, ray, vec4f(0.154, 0.754, 12.9, 0.023), 8.0);
    h = syrupThread(h, eye, ray, vec4f(0.19, 0.754, 17.2, 0.016), 3.0);
    h = rising(h,eye,ray,vec4f(-0.103,0.505,6.65,0.042),5.0,1.04*spacing(),t);
    h = sweet(h, eye, ray, vec4f(-0.102, -0.267, 8.05, 0.014), 2.0);
    h = pulled(h, eye, ray, vec4f(0.107, -0.31, 7.06, 0.028), 1.0, vec2f(0.45,0.12));
    h = pulled(h,eye,ray,vec4f(0.105,-0.314,7.06,0.034),9.0,vec2f(0.238,0.0));
    h = pulled(h,eye,ray,vec4f(-0.104,-0.273,8.07,0.023),9.0,vec2f(0.18,0.0));
    // The foreground and floor clip the ray. Its remaining segment must
    // reach the front edge of the street to intersect any of its clusters.
    if (min(eye.z, eye.z + ray.z*h.distanceTo) > -7.35) {
        return outsideStreet(h,eye,ray,t);
    }
    var lateral: f32 = length(ray.xz);
    for (var i: i32 = 0; i < 58; i += 1) {
        var j: f32 = f32(i);
        var k: f32 = fract(j * 0.61803);
        var x: f32 = mix(-1.08,1.08,k);
        var y: f32 = -0.05 + 0.45 * fract(0.3591*j);
        var z: f32 = 8.1 + 14.0 * fract(0.423*j);
        var w: f32 = 0.016 + 0.077 * fract(0.827*j);
        if (abs(x) < 0.12) {
            w *= 0.57;
            y *= 0.48;
        }
        if (min(eye.z,eye.z+ray.z*h.distanceTo) > z*(w/LENS-1.0)) { continue; }
        var offsetX: f32 = x*z - eye.x*LENS;
        var offsetZ: f32 = (-z-eye.z)*LENS;
        if (abs(offsetX*ray.z-offsetZ*ray.x) > 1.28*w*z*lateral) { continue; }
        var m: f32 = 1.0 + floor(6.0 * fract(j * 0.413));
        var foot: f32 = STREET * LENS / z;
        var stalk: f32 = w * (0.068 + 0.29 * fract(0.32825 * j));
        var lengthen: f32 = 0.0;
        if (fract(j*0.71) > 0.66 && abs(x)>0.142) { lengthen = 0.9; }
        h = syrupThread(h, eye, ray, vec4f(x, y+lengthen, z, stalk), m);
        h = sweet(h, eye, ray, vec4f(x, foot + 0.23*w, z, w*0.90), m);
        var pull: f32 = 0.70 + 2.80*fract(0.284*j);
        var stretch: vec2f = vec2f(pull,0.31*sin(2.35*j));
        h = pulled(h, eye, ray, vec4f(x+0.24*w, y*0.28, z, w*0.51), 8.0-m, stretch);
        h = pulled(h, eye, ray, vec4f(x-0.22*w, y+0.51*w, z, w*0.22), m, stretch*vec2f(2.7,1.0));
        h = sweet(h, eye, ray, vec4f(x, y, z, w), m);
        h = rising(h,eye,ray,vec4f(x-0.55*w,y-0.82*w,z,w*0.56),3.0,(0.36+0.26*k)*spacing(),t);
    }
    return outsideStreet(h,eye,ray,t);
}

// A raised syrup bead wraps with the sweet's normal. The dark center and
// asymmetric crescents give the lacquer a second layer of depth.
fn inlay(col: vec3f, xy: vec2f, dye: vec3f) -> vec3f {
    var dist: f32 = length(xy);
    var edge: f32 = 1.0-smoothstep(0.81,1.0,dist);
    var fill: vec3f = mix(col,dye,0.26+0.5*smoothstep(0.51,0.85,dist));
    fill *= 0.75 + 0.3*smoothstep(0.0,0.65,-xy.y);
    var glint: f32 = 1.0 - smoothstep(0.14,0.31,length(xy-vec2f(-0.39,0.44)));
    var rim: f32 = 1.0-smoothstep(0.0,0.17,abs(dist-0.77));
    fill += gloss * vec3f(0.67,0.63,0.57) * (0.8*glint+0.74*rim*abs(xy.y));
    return mix(col,fill,edge*marbling);
}

fn sugar(eye: vec3f, h: Hit, ray: vec3f, t: f32) -> vec3f {
    var n: vec3f = normalize(h.normal);
    var m: f32 = h.kind;
    if (m > 10.0) { m -= 10.0; }
    var base: vec3f = lacquer(m);
    var r: vec3f = reflect(ray, n);
    var wave: f32 = n.y + 0.09 * sin(3.4*n.x + 1.3 * sin(5.0*n.y));
    var band: f32 = 0.5 + 0.5 * sin(7.0*wave + 1.1 * cos(7.0*n.x));
    var p: vec3f = eye + h.distanceTo * ray;
    if (m == 8.0 && abs(p.x) < 1.5) {
        base = mix(base, lacquer(1.0 + floor(4.9*fract(0.41 + wave*1.3))), marbling);
    }
    if (m == 7.0 && abs(p.x) < 1.5) {
        var loopPoint: vec2f = n.xy - vec2f(-0.4, 0.11);
        var ring: f32 = abs(length(loopPoint) - 0.12 - 0.018*wave);
        base *= 1.0 - 0.46*(1.0-smoothstep(0.05,0.116,ring));
        base = mix(base, vec3f(1.0,0.46,0.82), 1.0-smoothstep(0.054,0.074,ring));
        var seam: f32 = fract((n.y+0.02*wave)*4.8);
        base *= 0.72 + 0.28 * smoothstep(0.0,0.092,seam);
        base += vec3f(0.05,0.04,0.05)*(1.0-smoothstep(0.0,0.07,1.0-seam));
    }
    var key: f32 = dot(n, normalize(vec3f(-0.68, 0.68, 0.3)));
    var col: vec3f = base * (vec3f(0.53,0.28,0.46) + vec3f(0.57,1.04,0.63) * smoothstep(-0.35,0.99,key));
    var bounce: f32 = smoothstep(0.15,0.90,-n.y);
    col += vec3f(0.29,0.13,0.17)*bounce + vec3f(0.095,0.032,0.062);
    var edge: f32 = 1.0 - max(0.0,dot(-ray,n));
    var gleam: f32 = smoothstep(0.3,0.98,edge);
    col = mix(col,vec3f(1.0,0.77,0.82),0.49*gleam);
    col += 0.06*band*marbling*vec3f(1.0,0.39,0.9);
    var fold: f32 = sin(5.0*n.y+2.0*sin(3.0*n.x)+3.0*r.x);
    var ripple: f32 = cos(4.2*r.z+1.2*fold+n.y) + 0.55*fold;
    var syrup: f32 = smoothstep(0.02,0.7,-n.y)*marbling;
    var ribbon: f32 = smoothstep(0.42,0.61,-n.y+0.26*ripple);
    col = mix(col,vec3f(0.89,0.12,0.29),0.31*syrup*ribbon);
    col += gloss*vec3f(0.25,0.27,0.19)*smoothstep(0.50,0.65,r.y)*smoothstep(0.12,0.42,r.z);
    var wiggle: f32 = sin(7.5 * p.y + 4.7 * sin(p.x + 1.42*p.z) - t);
    var varnish: f32 = 0.6*pow(abs(sin(11.0*r.x+6.0*sin(2.0*r.z+wave))), 4.0);
    col += vec3f(0.19,0.24,0.25)*varnish*gleam;
    if (m == 9.0) {
        col = mix(vec3f(0.19,0.07,0.12),vec3f(0.91,0.61,0.35),smoothstep(0.39,0.44,r.y));
        col += vec3f(0.84,0.88,0.89)*pow(abs(cos(11.0*r.x+0.5*r.z)),11.0);
    }
    if (h.kind > 10.0) {
        r.x += 0.093*wiggle;
        col = mix(col,vec3f(0.32,0.11,0.23),0.66);
        col += vec3f(0.06,0.2,0.18) * smoothstep(0.16,0.61,n.x) * abs(sin(4.8*p.y+3.0*r.x-t));
        col += vec3f(0.49,0.35,0.38) * pow(abs(sin(5.7*r.x + n.z)),12.0);
    }
    if (h.distanceTo < 11.0 && h.kind < 10.0) {
        var refl: vec3f = normalize(r + vec3f(0.19*ripple,0.29*fold+0.15*wiggle,0.05*wiggle)*marbling);
        var mirror: Hit = treasures(p+n*0.002, refl, t);
        if (mirror.kind > 0.0 && mirror.kind < 10.0) {
            var light: f32 = max(0.0, dot(mirror.normal, normalize(vec3f(-0.7,0.65,0.3))));
            var edgeGlow: f32 = pow(max(0.0,1.0-abs(dot(mirror.normal,refl))),3.0);
            var coat: vec3f = lacquer(mirror.kind)*(0.39 + 0.53*light) + vec3f(0.51,0.31,0.35)*edgeGlow;
            col = mix(col,coat,gloss*(0.18+0.37*edge)*(1.0-edgeGlow));
        }
    }
    var fringe: vec3f = vec3f(0.0,0.31,0.33) + vec3f(0.27,0.07,0.1)*band;
    var streak: f32 = 0.5 + 0.5*cos(12.7*ripple+3.81*fold);
    col = mix(col, vec3f(0.19,0.16,0.31)+0.42*base, syrup*(0.18+0.22*streak));
    col += fringe * smoothstep(0.63,1.0,ripple)*smoothstep(0.56,0.91,abs(n.x))*0.38;
    col += syrup*vec3f(0.19,0.15,0.25)*pow(streak,13.0)*smoothstep(0.27,0.86,abs(n.x));
    col += vec3f(0.11,0.10,0.10)*gloss*pow(max(0.0,1.0-abs(ripple*1.4)),4.0)*gleam;
    var glaze: vec2f = n.xy + vec2f(0.028*band,0.025*wave);
    if (m == 1.0 && abs(p.x) < 1.15) {
        col = inlay(col,(glaze-vec2f(0.12,0.05))/0.126,vec3f(0.94,0.57,0.03));
        col = inlay(col,(glaze-vec2f(-0.69,-0.36))/0.181,vec3f(0.01,0.67,0.82));
        col = inlay(col,(glaze-vec2f(-0.52,-0.52))/0.084,vec3f(0.61,0.22,0.43));
        col = inlay(col,(glaze-vec2f(0.58,0.25))/0.119,vec3f(0.78,0.43,0.08));
    }
    if ((m == 2.0 || m == 3.0) && abs(p.x) < 1.46) {
        col = inlay(col,(glaze-vec2f(0.25,-0.39))/0.226,vec3f(0.73,0.02,0.34));
    }
    if (m == 7.0 && abs(p.x) < 1.5) {
        col = inlay(col,(glaze-vec2f(-0.12,-0.24))/0.12,vec3f(0.87,0.22,0.18));
        col = inlay(col,(glaze-vec2f(-0.72,0.38))/0.181,vec3f(1.0,0.22,0.62));
    }
    var box: vec3f = abs(r - vec3f(-0.73,0.67,-0.03));
    var highlight: f32 = 1.0 - smoothstep(0.81,1.09,max(max(box.x/0.24,box.y/0.23),box.z/0.36));
    var rim: f32 = smoothstep(0.82,0.92,r.y) * smoothstep(0.15,0.36,-r.z);
    col += gloss * vec3f(0.78,0.91,1.0) * (highlight + 0.55*rim + 0.22*pow(max(0.0,key),10.0));
    col += gloss * vec3f(0.29,0.45,0.49) * pow(max(0.0,dot(r,normalize(vec3f(0.8,0.5,-0.58)))),24.0);
    var inner: vec2f = n.xy-0.32*refract(ray,n,0.72).xy;
    var bubbleUV: vec2f = inner*9.6+vec2f(1.33*m,1.08*n.z);
    var lozenge: vec2f = fract(bubbleUV)-vec2f(0.5);
    var hollow: f32 = length(lozenge);
    var fizz: f32 = fract(dot(floor(bubbleUV),vec2f(0.341,0.23)));
    var sparkle: f32 = (1.0-smoothstep(0.02,0.083,length(lozenge+vec2f(0.035,-0.071))));
    var lip: f32 = (1.0-smoothstep(0.016,0.048,abs(hollow-0.133)))*smoothstep(0.64,0.89,fizz);
    var thin: f32 = smoothstep(0.36,0.94,abs(n.x-0.22*n.z));
    var pourLine: f32 = sin(inner.y*27.0+4.7*ripple+1.19*sin(6.6*inner.x));
    col *= 0.76+0.24*smoothstep(-0.63,0.37,n.y+0.05*pourLine);
    col += gloss*vec3f(0.83,0.62,0.43)*(0.27*lip+sparkle*smoothstep(0.61,0.96,fizz))*thin;
    col += vec3f(0.15,0.12,0.27)*thin*smoothstep(0.7,0.98,pourLine);
    col += gloss*vec3f(0.06,0.26,0.27)*smoothstep(0.83,0.96,r.y)*smoothstep(0.09,0.76,n.x);
    col += vec3f(0.08,0.01,0.13)*smoothstep(0.19,0.97,-n.y);
    col *= 0.47+0.53*smoothstep(STREET, STREET+0.23,p.y);
    col = mix(col,vec3f(1.0,0.48,0.67),0.34*smoothstep(8.0,24.0,h.distanceTo));
    col += vec3f(0.08,0.08,0.09)*smoothstep(8.0,22.0,h.distanceTo);
    col = mix(col,vec3f(0.91,0.61,0.74),0.51*smoothstep(19.0,32.0,h.distanceTo));
    return col;
}

fn plazaLight(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var ground: f32 = 101.0;
    if (ray.y < -0.001 && eye.y > STREET) { ground = (STREET-eye.y)/ray.y; }
    var h: Hit = plaza(eye,ray,t,ground);
    var sky: vec3f = mix(vec3f(1.0,0.62,0.70), vec3f(0.11,0.55,0.67),smoothstep(-0.26,0.45,ray.y));
    sky += vec3f(0.03,0.19,0.16)*exp(-8.3*abs(ray.y-0.108));
    // The direct and reflected views share a single lacquer evaluation.
    var p: vec3f = eye + ray * ground;
    var wave: f32 = 0.0;
    var origin: vec3f = eye;
    var direction: vec3f = ray;
    let onFloor = ground <= h.distanceTo;
    if (onFloor) {
        wave = 0.073*sin(3.0*p.x+1.9*p.z-t) + 0.018*sin(8.0*p.x+3.0*p.z-t)+0.025*sin(6.3*p.z-2.0*t);
        origin = p;
        direction = normalize(vec3f(ray.x+0.075*ripples*wave,-ray.y+0.13*ripples*wave,ray.z));
        h = treasures(origin,direction,t);
    }
    var shine: vec3f = sky;
    if (h.kind > 0.0) { shine = sugar(origin,h,direction,t); }
    if (!onFloor) { return shine; }
    var stripe: f32 = 0.49*p.z+0.053*p.x+0.06+ripples*wave-t/TAU;
    var fadeToPink: f32 = smoothstep(9.0,21.0,ground);
    var ink: f32 = 4.0*fract(stripe);
    var puddle: f32 = sin(p.x*1.29+p.z*0.77 + wave*2.1);
    var glaze: vec3f = lacquer(1.0+floor(ink));
    var nextInk: vec3f = lacquer(1.0+floor(4.0*fract(stripe+0.25)));
    glaze = mix(glaze,nextInk,smoothstep(0.81,1.0,fract(ink)));
    glaze += vec3f(0.15,0.11,0.21)*sin(4.5*p.x+2.4*sin(3.4*p.z))*sin(2.3*p.z);
    glaze *= 0.82 + 0.18*smoothstep(-0.74,0.61,puddle);
    glaze += vec3f(0.08,0.11,0.16)*smoothstep(0.04,0.96,puddle);
    glaze = mix(glaze,vec3f(0.75,0.36,0.43),fadeToPink);
    var floorCol: vec3f = mix(glaze, shine, (0.05 + 0.28*gloss)*(1.0-fadeToPink));
    floorCol += vec3f(0.23,0.16,0.13) * (1.0-fadeToPink) * smoothstep(0.84,1.0,fract(stripe*4.0));
    var shimmer: f32 = pow(max(0.0, cos(6.2*p.x+1.7*cos(3.2*p.z-t))),10.0);
    floorCol += vec3f(0.51,0.48,0.38)*gloss*shimmer*smoothstep(0.28,1.0,cos(15.2*p.z-5.0*t+wave*31.0))*(1.0-fadeToPink);
    var shade: f32 = length(p.xz - vec2f(0.35,-7.7));
    var contact: f32 = min(shade, length(p.xz-vec2f(0.46,-4.5)));
    contact = min(contact,length(p.xz-vec2f(-2.35,-5.1)));
    contact = min(contact,length(p.xz-vec2f(2.84,-7.4)));
    contact = min(contact,length(p.xz-vec2f(-1.9,-6.2)));
    contact = min(contact,1.7*length(p.xz-vec2f(0.94,-6.6)));
    return floorCol * (0.47+0.53*smoothstep(0.12,1.15,contact));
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
    eye *= 1.35;
    let localRay = normalize(vec3f(p*(viewTanHalfFov/0.57735026919),-LENS));
    let ray = vec3f(dot(viewMatrix[0].xyz,localRay),dot(viewMatrix[1].xyz,localRay),dot(viewMatrix[2].xyz,localRay));
    return nmCompositeAlpha(vec4f(plazaLight(eye,ray,t),1.0), pos.xy);
}
