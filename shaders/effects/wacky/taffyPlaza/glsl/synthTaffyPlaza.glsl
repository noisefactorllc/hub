#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 fullResolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float drift;
uniform float gloss;
uniform float marbling;
uniform float ripples;
uniform float alpha;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
uniform sampler2D inputTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float LENS = 1.35;
const float STREET = -1.65;

struct Hit {
    float distanceTo;
    vec3 normal;
    float kind;
};

vec3 lacquer(float kind) {
    if (kind < 1.5) { return vec3(1.0, 0.69, 0.075); }
    if (kind < 2.5) { return vec3(1.0, 0.15, 0.54); }
    if (kind < 3.5) { return vec3(0.98, 0.60, 0.77); }
    if (kind < 4.5) { return vec3(0.06, 0.88, 0.91); }
    if (kind < 5.5) { return vec3(1.0, 0.43, 0.22); }
    if (kind < 6.5) { return vec3(0.65, 0.30, 0.65); }
    if (kind < 7.5) { return vec3(1.0, 0.76, 0.09); }
    return vec3(0.98, 0.33, 0.51);
}

// The sweets are placed on depth planes relative to the opening lens.
Hit sweet(Hit h, vec3 eye, vec3 ray, vec4 shape, float kind) {
    vec3 center = vec3(shape.xy * (shape.z / LENS), -shape.z);
    float radius = shape.w * shape.z / LENS;
    vec3 v = center - eye;
    float b = dot(v, ray);
    vec3 side = v - b * ray;
    float delta = radius * radius - dot(side, side);
    if (delta > 0.0) {
        float t = b - sqrt(delta);
        if (t > 0.001 && t < h.distanceTo) {
            return Hit(t, (ray * t - v) / radius, kind);
        }
    }
    return h;
}

// A lane repeats in world space. At the ray's entry into the vertical
// cylinder only the nearest bead and its next neighbor can be first.
// The next bead's equator either intersects the ray or lies past the exit.
Hit rising(Hit h, vec3 eye, vec3 ray, vec4 shape, float kind, float pitch, float t) {
    float scale = shape.z / LENS;
    vec2 delta = vec2(shape.x*scale,-shape.z) - eye.xz;
    float radius = shape.w*scale;
    float lateral2 = dot(ray.xz,ray.xz);
    float crossDist = delta.x*ray.z-delta.y*ray.x;
    if (crossDist*crossDist > radius*radius*lateral2) { return h; }
    float inv = 1.0/max(lateral2,1e-10);
    float closest = dot(delta,ray.xz)*inv;
    vec2 side = delta - closest*ray.xz;
    float disc = radius*radius - dot(side,side);
    if (disc <= 0.0) { return h; }
    float extent = sqrt(disc*inv);
    float entry = max(0.0,closest-extent);
    if (entry >= h.distanceTo || closest+extent < 0.0) { return h; }
    float start = (eye.y+ray.y*entry)/scale;
    float origin = shape.y+pitch*(t/TAU);
    if (drift <= 0.0) { origin = shape.y + pitch*fract(phase); }
    vec4 bead = shape;
    bead.y = origin + pitch*floor((start-origin)/pitch+0.5);
    Hit first = sweet(h,eye,ray,bead,kind);
    float travel = (min(first.distanceTo,closest+extent)-entry)*abs(ray.y)/scale;
    if (travel + shape.w >= 0.5*pitch) {
        bead.y += sign(ray.y)*pitch;
        return sweet(first,eye,ray,bead,kind);
    }
    return first;
}

// Each lane advances one spacing per loop. Vary the spacing to set
// the travel distance without breaking phase at the end of a loop.
float spacing() {
    return 0.62 + 0.60 * drift;
}

// Intersect a stretched sweet in its local space. The shear lets the
// pulled sugar lean while its lower edge remains attached to the stalk.
Hit pulled(Hit h, vec3 eye, vec3 ray, vec4 shape, float kind, vec2 stretch) {
    vec3 v = vec3(shape.xy * (shape.z / LENS), -shape.z) - eye;
    float radius = shape.w * shape.z / LENS;
    vec3 d = vec3(ray.x-ray.y*stretch.y, ray.y/stretch.x,ray.z);
    vec3 c = vec3(v.x-v.y*stretch.y, v.y/stretch.x,v.z);
    float inv = 1.0/dot(d,d);
    float b = dot(c,d)*inv;
    vec3 side = c-b*d;
    float delta = radius*radius-dot(side,side);
    if (delta > 0.0) {
        float t = b-sqrt(delta*inv);
        if (t > 0.001 && t < h.distanceTo) {
            vec3 n = d*t-c;
            return Hit(t,normalize(vec3(n.x,n.y/stretch.x-n.x*stretch.y,n.z)),kind);
        }
    }
    return h;
}

// Vertical syrup threads stretch between the floor and suspended clusters.
Hit thread(Hit h, vec3 eye, vec3 ray, vec4 shape, float kind) {
    vec2 v = vec2(shape.x * shape.z / LENS, -shape.z) - eye.xz;
    float radius = shape.w * shape.z / LENS;
    float inv = 1.0 / max(dot(ray.xz, ray.xz), 0.000001);
    float b = dot(v, ray.xz) * inv;
    vec2 side = v - b * ray.xz;
    float delta = radius * radius - dot(side, side);
    if (delta > 0.0) {
        float t = b - sqrt(delta * inv);
        vec2 n = (ray.xz * t - v) / radius;
        if (t > 0.001 && t < h.distanceTo && eye.y + ray.y * t < shape.y * shape.z / LENS) {
            return Hit(t, vec3(n.x, 0.0, n.y), kind + 10.0);
        }
    }
    return h;
}

// A lane stores its opening silhouette, lacquer and relative travel.
struct Lane {
    vec4 shape;
    float kind;
    float travel;
};

const Lane LANES[14] = Lane[14](
    Lane(vec4(-0.059,0.283,5.7,0.126),1.0,0.89),
    Lane(vec4(-0.156,-0.081,5.4,0.116),2.0,0.81),
    Lane(vec4(0.156,0.12,6.1,0.06),3.0,0.74),
    Lane(vec4(0.20,0.253,7.9,0.056),4.0,0.92),
    Lane(vec4(-0.027,-0.026,9.4,0.109),8.0,0.82),
    Lane(vec4(0.075,0.442,7.2,0.025),5.0,1.08),
    Lane(vec4(0.053,0.411,7.6,0.012),1.0,1.04),
    Lane(vec4(0.051,0.390,7.6,0.010),5.0,1.04),
    Lane(vec4(-0.149,0.452,7.0,0.017),5.0,1.01),
    Lane(vec4(-0.347,0.191,6.95,0.138),4.0,0.97),
    Lane(vec4(0.374,0.047,6.4,0.110),2.0,0.78),
    Lane(vec4(0.630,0.211,7.1,0.183),8.0,0.93),
    Lane(vec4(0.835,0.011,5.8,0.146),7.0,1.03),
    Lane(vec4(-0.744,0.040,7.2,0.185),1.0,0.77)
);

Hit treasures(vec3 eye, vec3 ray, float t) {
    Hit h = Hit(100.0, vec3(0.0), 0.0);
    float interval = spacing();
    h = sweet(h,eye,ray,vec4(0.062,-0.186,7.7,0.108),7.0);
    h = sweet(h,eye,ray,vec4(0.136,-0.461,4.5,0.099),5.0);
    h = sweet(h,eye,ray,vec4(0.187,-0.297,6.6,0.039),4.0);
    h = thread(h,eye,ray,vec4(0.11,0.073,7.05,0.003),3.0);
    h = pulled(h,eye,ray,vec4(0.105,-0.199,7.05,0.017),4.0,vec2(1.81,0.19));
    h = sweet(h,eye,ray,vec4(-0.414,-0.17,6.2,0.157),5.0);
    h = sweet(h,eye,ray,vec4(0.520,-0.191,7.4,0.111),3.0);
    h = sweet(h,eye,ray,vec4(-0.62,-0.374,5.1,0.115),4.0);
    for (int i = 0; i < 14; i++) {
        Lane lane = LANES[i];
        h = rising(h,eye,ray,lane.shape,lane.kind,lane.travel*interval,t);
    }
    return h;
}

// A second street curves behind the camera as well as the opening shot.
// Cull each spire by its projected footprint before testing the drips.
Hit arcade(Hit nearHit, vec3 eye, vec3 ray, float t) {
    Hit h = nearHit;
    float lateral = length(ray.xz);
    for (int i = 0; i < 78; i++) {
        float j = float(i);
        float angle = TAU * (j * 0.618032 + 0.23);
        float radius = 19.5 + 9.5*fract(j*0.49283);
        vec2 c = vec2(cos(angle),sin(angle))*radius - vec2(0.0,6.75);
        vec2 delta = c-eye.xz;
        if (dot(delta,ray.xz) < -2.1*lateral ||
            abs(delta.x*ray.z-delta.y*ray.x) > 2.1*lateral) { continue; }
        float high = 0.77 + 7.48*fract(0.417*j);
        float w = 0.31 + 1.18*fract(0.327*j);
        float paint = 1.0 + floor(6.0*fract(j*0.762));
        vec3 e = eye - vec3(c.x,0.0,c.y+LENS);
        h = thread(h,e,ray,vec4(0.0,high,LENS,0.19*w),paint);
        float lip = 0.36+fract(j*0.719)*0.59;
        h = pulled(h,e,ray,vec4(0.0,high-w*0.31,LENS,w*0.59),8.0-paint,vec2(1.54,0.19));
        h = pulled(h,e,ray,vec4(0.0,high-w*0.51,LENS,w*0.46),paint,vec2(1.28,0.24));
        h = pulled(h,e,ray,vec4(w*0.49,high-w*0.36,LENS,w*0.061),paint,vec2(lip,3.31));
        h = sweet(h,e,ray,vec4(w*0.49,high-w*0.57,LENS,w*0.09),paint);
        h = pulled(h,e,ray,vec4(0.0,high,LENS,0.68*w),paint,vec2(1.44,0.3));
        h = pulled(h,e,ray,vec4(0.16*w,0.0,LENS,w),8.0-paint,vec2(1.7,0.09));
        h = rising(h,e,ray,vec4(-0.7*w,high+0.88*w,LENS,0.33*w),3.0,9.0*spacing(),t);
    }
    return h;
}

// Both ends inside the empty central disk means the entire segment is clear.
Hit outsideStreet(Hit h, vec3 eye, vec3 ray, float t) {
    vec2 start = eye.xz+vec2(0.0,6.75);
    vec2 endPoint = start + ray.xz*h.distanceTo;
    if (max(dot(start,start),dot(endPoint,endPoint)) < 17.3*17.3) { return h; }
    return arcade(h,eye,ray,t);
}

Hit plaza(vec3 eye, vec3 ray, float t, float limit) {
    Hit h = treasures(eye,ray,t);
    h.distanceTo = min(h.distanceTo,limit);
    h = thread(h,eye,ray,vec4(0.052,0.413,8.4,0.0014),1.0);
    h = thread(h,eye,ray,vec4(-0.153,0.555,7.5,0.0029),1.0);
    h = thread(h,eye,ray,vec4(-0.173,0.408,15.5,0.0014),5.0);
    h = rising(h,eye,ray,vec4(-0.171,0.401,15.5,0.009),5.0,0.58*spacing(),t);
    h = rising(h,eye,ray,vec4(0.101,0.387,12.5,0.017),6.0,0.70*spacing(),t);
    h = rising(h,eye,ray,vec4(0.184,0.449,8.6,0.013),4.0,0.95*spacing(),t);
    h = pulled(h,eye,ray,vec4(0.091,0.518,10.1,0.0088),3.0,vec2(5.68,-0.07));
    h = thread(h, eye, ray, vec4(-0.071, 0.751, 11.2, 0.011), 2.0);
    h = thread(h, eye, ray, vec4(-0.097,0.680,18.0,0.003),3.0);
    h = pulled(h, eye, ray, vec4(-0.071,0.381,11.2,0.014), 2.0, vec2(6.2,0.03));
    h = pulled(h, eye, ray, vec4(-0.213,0.244,10.4,0.063), 8.0, vec2(1.19,0.19));
    h = pulled(h, eye, ray, vec4(0.121,0.284,11.8,0.038),5.0,vec2(1.47,0.23));
    h = pulled(h, eye, ray, vec4(0.081,0.227,15.4,0.031),6.0,vec2(1.31,-0.36));
    h = pulled(h, eye, ray, vec4(0.174,0.367,14.2,0.068),8.0,vec2(0.81,-0.19));
    h = thread(h, eye, ray, vec4(0.154, 0.754, 12.9, 0.023), 8.0);
    h = thread(h, eye, ray, vec4(0.19, 0.754, 17.2, 0.016), 3.0);
    h = rising(h,eye,ray,vec4(-0.103,0.505,6.65,0.042),5.0,1.04*spacing(),t);
    h = sweet(h, eye, ray, vec4(-0.102, -0.267, 8.05, 0.014), 2.0);
    h = pulled(h, eye, ray, vec4(0.107, -0.31, 7.06, 0.028), 1.0, vec2(0.45,0.12));
    h = pulled(h,eye,ray,vec4(0.105,-0.314,7.06,0.034),9.0,vec2(0.238,0.0));
    h = pulled(h,eye,ray,vec4(-0.104,-0.273,8.07,0.023),9.0,vec2(0.18,0.0));
    // The foreground and floor clip the ray. Its remaining segment must
    // reach the front edge of the street to intersect any of its clusters.
    if (min(eye.z, eye.z + ray.z*h.distanceTo) > -7.35) {
        return outsideStreet(h,eye,ray,t);
    }
    float lateral = length(ray.xz);
    for (int i = 0; i < 58; i++) {
        float j = float(i);
        float k = fract(j * 0.61803);
        float x = mix(-1.08,1.08,k);
        float y = -0.05 + 0.45 * fract(0.3591*j);
        float z = 8.1 + 14.0 * fract(0.423*j);
        float w = 0.016 + 0.077 * fract(0.827*j);
        if (abs(x) < 0.12) {
            w *= 0.57;
            y *= 0.48;
        }
        if (min(eye.z,eye.z+ray.z*h.distanceTo) > z*(w/LENS-1.0)) { continue; }
        float offsetX = x*z - eye.x*LENS;
        float offsetZ = (-z-eye.z)*LENS;
        if (abs(offsetX*ray.z-offsetZ*ray.x) > 1.28*w*z*lateral) { continue; }
        float m = 1.0 + floor(6.0 * fract(j * 0.413));
        float foot = STREET * LENS / z;
        float stalk = w * (0.068 + 0.29 * fract(0.32825 * j));
        float lengthen = 0.0;
        if (fract(j*0.71) > 0.66 && abs(x)>0.142) { lengthen = 0.9; }
        h = thread(h, eye, ray, vec4(x, y+lengthen, z, stalk), m);
        h = sweet(h, eye, ray, vec4(x, foot + 0.23*w, z, w*0.90), m);
        float pull = 0.70 + 2.80*fract(0.284*j);
        vec2 stretch = vec2(pull,0.31*sin(2.35*j));
        h = pulled(h, eye, ray, vec4(x+0.24*w, y*0.28, z, w*0.51), 8.0-m, stretch);
        h = pulled(h, eye, ray, vec4(x-0.22*w, y+0.51*w, z, w*0.22), m, stretch*vec2(2.7,1.0));
        h = sweet(h, eye, ray, vec4(x, y, z, w), m);
        h = rising(h,eye,ray,vec4(x-0.55*w,y-0.82*w,z,w*0.56),3.0,(0.36+0.26*k)*spacing(),t);
    }
    return outsideStreet(h,eye,ray,t);
}

// A raised syrup bead wraps with the sweet's normal. The dark center and
// asymmetric crescents give the lacquer a second layer of depth.
vec3 inlay(vec3 col, vec2 xy, vec3 dye) {
    float dist = length(xy);
    float edge = 1.0-smoothstep(0.81,1.0,dist);
    vec3 fill = mix(col,dye,0.26+0.5*smoothstep(0.51,0.85,dist));
    fill *= 0.75 + 0.3*smoothstep(0.0,0.65,-xy.y);
    float glint = 1.0 - smoothstep(0.14,0.31,length(xy-vec2(-0.39,0.44)));
    float rim = 1.0-smoothstep(0.0,0.17,abs(dist-0.77));
    fill += gloss * vec3(0.67,0.63,0.57) * (0.8*glint+0.74*rim*abs(xy.y));
    return mix(col,fill,edge*marbling);
}

vec3 sugar(vec3 eye, Hit h, vec3 ray, float t) {
    vec3 n = normalize(h.normal);
    float m = h.kind;
    if (m > 10.0) { m -= 10.0; }
    vec3 base = lacquer(m);
    vec3 r = reflect(ray, n);
    float wave = n.y + 0.09 * sin(3.4*n.x + 1.3 * sin(5.0*n.y));
    float band = 0.5 + 0.5 * sin(7.0*wave + 1.1 * cos(7.0*n.x));
    vec3 p = eye + h.distanceTo * ray;
    if (m == 8.0 && abs(p.x) < 1.5) {
        base = mix(base, lacquer(1.0 + floor(4.9*fract(0.41 + wave*1.3))), marbling);
    }
    if (m == 7.0 && abs(p.x) < 1.5) {
        vec2 loopPoint = n.xy - vec2(-0.4, 0.11);
        float ring = abs(length(loopPoint) - 0.12 - 0.018*wave);
        base *= 1.0 - 0.46*(1.0-smoothstep(0.05,0.116,ring));
        base = mix(base, vec3(1.0,0.46,0.82), 1.0-smoothstep(0.054,0.074,ring));
        float seam = fract((n.y+0.02*wave)*4.8);
        base *= 0.72 + 0.28 * smoothstep(0.0,0.092,seam);
        base += vec3(0.05,0.04,0.05)*(1.0-smoothstep(0.0,0.07,1.0-seam));
    }
    float key = dot(n, normalize(vec3(-0.68, 0.68, 0.3)));
    vec3 col = base * (vec3(0.53,0.28,0.46) + vec3(0.57,1.04,0.63) * smoothstep(-0.35,0.99,key));
    float bounce = smoothstep(0.15,0.90,-n.y);
    col += vec3(0.29,0.13,0.17)*bounce + vec3(0.095,0.032,0.062);
    float edge = 1.0 - max(0.0,dot(-ray,n));
    float gleam = smoothstep(0.3,0.98,edge);
    col = mix(col,vec3(1.0,0.77,0.82),0.49*gleam);
    col += 0.06*band*marbling*vec3(1.0,0.39,0.9);
    float fold = sin(5.0*n.y+2.0*sin(3.0*n.x)+3.0*r.x);
    float ripple = cos(4.2*r.z+1.2*fold+n.y) + 0.55*fold;
    float syrup = smoothstep(0.02,0.7,-n.y)*marbling;
    float ribbon = smoothstep(0.42,0.61,-n.y+0.26*ripple);
    col = mix(col,vec3(0.89,0.12,0.29),0.31*syrup*ribbon);
    col += gloss*vec3(0.25,0.27,0.19)*smoothstep(0.50,0.65,r.y)*smoothstep(0.12,0.42,r.z);
    float wiggle = sin(7.5 * p.y + 4.7 * sin(p.x + 1.42*p.z) - t);
    float varnish = 0.6*pow(abs(sin(11.0*r.x+6.0*sin(2.0*r.z+wave))), 4.0);
    col += vec3(0.19,0.24,0.25)*varnish*gleam;
    if (m == 9.0) {
        col = mix(vec3(0.19,0.07,0.12),vec3(0.91,0.61,0.35),smoothstep(0.39,0.44,r.y));
        col += vec3(0.84,0.88,0.89)*pow(abs(cos(11.0*r.x+0.5*r.z)),11.0);
    }
    if (h.kind > 10.0) {
        r.x += 0.093*wiggle;
        col = mix(col,vec3(0.32,0.11,0.23),0.66);
        col += vec3(0.06,0.2,0.18) * smoothstep(0.16,0.61,n.x) * abs(sin(4.8*p.y+3.0*r.x-t));
        col += vec3(0.49,0.35,0.38) * pow(abs(sin(5.7*r.x + n.z)),12.0);
    }
    if (h.distanceTo < 11.0 && h.kind < 10.0) {
        vec3 refl = normalize(r + vec3(0.19*ripple,0.29*fold+0.15*wiggle,0.05*wiggle)*marbling);
        Hit mirror = treasures(p+n*0.002, refl, t);
        if (mirror.kind > 0.0 && mirror.kind < 10.0) {
            float light = max(0.0, dot(mirror.normal, normalize(vec3(-0.7,0.65,0.3))));
            float edgeGlow = pow(max(0.0,1.0-abs(dot(mirror.normal,refl))),3.0);
            vec3 coat = lacquer(mirror.kind)*(0.39 + 0.53*light) + vec3(0.51,0.31,0.35)*edgeGlow;
            col = mix(col,coat,gloss*(0.18+0.37*edge)*(1.0-edgeGlow));
        }
    }
    vec3 fringe = vec3(0.0,0.31,0.33) + vec3(0.27,0.07,0.1)*band;
    float streak = 0.5 + 0.5*cos(12.7*ripple+3.81*fold);
    col = mix(col, vec3(0.19,0.16,0.31)+0.42*base, syrup*(0.18+0.22*streak));
    col += fringe * smoothstep(0.63,1.0,ripple)*smoothstep(0.56,0.91,abs(n.x))*0.38;
    col += syrup*vec3(0.19,0.15,0.25)*pow(streak,13.0)*smoothstep(0.27,0.86,abs(n.x));
    col += vec3(0.11,0.10,0.10)*gloss*pow(max(0.0,1.0-abs(ripple*1.4)),4.0)*gleam;
    vec2 glaze = n.xy + vec2(0.028*band,0.025*wave);
    if (m == 1.0 && abs(p.x) < 1.15) {
        col = inlay(col,(glaze-vec2(0.12,0.05))/0.126,vec3(0.94,0.57,0.03));
        col = inlay(col,(glaze-vec2(-0.69,-0.36))/0.181,vec3(0.01,0.67,0.82));
        col = inlay(col,(glaze-vec2(-0.52,-0.52))/0.084,vec3(0.61,0.22,0.43));
        col = inlay(col,(glaze-vec2(0.58,0.25))/0.119,vec3(0.78,0.43,0.08));
    }
    if ((m == 2.0 || m == 3.0) && abs(p.x) < 1.46) {
        col = inlay(col,(glaze-vec2(0.25,-0.39))/0.226,vec3(0.73,0.02,0.34));
    }
    if (m == 7.0 && abs(p.x) < 1.5) {
        col = inlay(col,(glaze-vec2(-0.12,-0.24))/0.12,vec3(0.87,0.22,0.18));
        col = inlay(col,(glaze-vec2(-0.72,0.38))/0.181,vec3(1.0,0.22,0.62));
    }
    vec3 box = abs(r - vec3(-0.73,0.67,-0.03));
    float highlight = 1.0 - smoothstep(0.81,1.09,max(max(box.x/0.24,box.y/0.23),box.z/0.36));
    float rim = smoothstep(0.82,0.92,r.y) * smoothstep(0.15,0.36,-r.z);
    col += gloss * vec3(0.78,0.91,1.0) * (highlight + 0.55*rim + 0.22*pow(max(0.0,key),10.0));
    col += gloss * vec3(0.29,0.45,0.49) * pow(max(0.0,dot(r,normalize(vec3(0.8,0.5,-0.58)))),24.0);
    vec2 inner = n.xy-0.32*refract(ray,n,0.72).xy;
    vec2 bubbleUV = inner*9.6+vec2(1.33*m,1.08*n.z);
    vec2 lozenge = fract(bubbleUV)-vec2(0.5);
    float hollow = length(lozenge);
    float fizz = fract(dot(floor(bubbleUV),vec2(0.341,0.23)));
    float sparkle = (1.0-smoothstep(0.02,0.083,length(lozenge+vec2(0.035,-0.071))));
    float lip = (1.0-smoothstep(0.016,0.048,abs(hollow-0.133)))*smoothstep(0.64,0.89,fizz);
    float thin = smoothstep(0.36,0.94,abs(n.x-0.22*n.z));
    float pourLine = sin(inner.y*27.0+4.7*ripple+1.19*sin(6.6*inner.x));
    col *= 0.76+0.24*smoothstep(-0.63,0.37,n.y+0.05*pourLine);
    col += gloss*vec3(0.83,0.62,0.43)*(0.27*lip+sparkle*smoothstep(0.61,0.96,fizz))*thin;
    col += vec3(0.15,0.12,0.27)*thin*smoothstep(0.7,0.98,pourLine);
    col += gloss*vec3(0.06,0.26,0.27)*smoothstep(0.83,0.96,r.y)*smoothstep(0.09,0.76,n.x);
    col += vec3(0.08,0.01,0.13)*smoothstep(0.19,0.97,-n.y);
    col *= 0.47+0.53*smoothstep(STREET, STREET+0.23,p.y);
    col = mix(col,vec3(1.0,0.48,0.67),0.34*smoothstep(8.0,24.0,h.distanceTo));
    col += vec3(0.08,0.08,0.09)*smoothstep(8.0,22.0,h.distanceTo);
    col = mix(col,vec3(0.91,0.61,0.74),0.51*smoothstep(19.0,32.0,h.distanceTo));
    return col;
}

vec3 plazaLight(vec3 eye, vec3 ray, float t) {
    float ground = 101.0;
    if (ray.y < -0.001 && eye.y > STREET) { ground = (STREET-eye.y)/ray.y; }
    Hit h = plaza(eye,ray,t,ground);
    vec3 sky = mix(vec3(1.0,0.62,0.70), vec3(0.11,0.55,0.67),smoothstep(-0.26,0.45,ray.y));
    sky += vec3(0.03,0.19,0.16)*exp(-8.3*abs(ray.y-0.108));
    // The direct and reflected views share a single lacquer evaluation.
    vec3 p = eye + ray * ground;
    float wave = 0.0;
    vec3 origin = eye;
    vec3 direction = ray;
    bool onFloor = ground <= h.distanceTo;
    if (onFloor) {
        wave = 0.073*sin(3.0*p.x+1.9*p.z-t) + 0.018*sin(8.0*p.x+3.0*p.z-t)+0.025*sin(6.3*p.z-2.0*t);
        origin = p;
        direction = normalize(vec3(ray.x+0.075*ripples*wave,-ray.y+0.13*ripples*wave,ray.z));
        h = treasures(origin,direction,t);
    }
    vec3 shine = sky;
    if (h.kind > 0.0) { shine = sugar(origin,h,direction,t); }
    if (!onFloor) { return shine; }
    float stripe = 0.49*p.z+0.053*p.x+0.06+ripples*wave-t/TAU;
    float fadeToPink = smoothstep(9.0,21.0,ground);
    float ink = 4.0*fract(stripe);
    float puddle = sin(p.x*1.29+p.z*0.77 + wave*2.1);
    vec3 glaze = lacquer(1.0+floor(ink));
    vec3 nextInk = lacquer(1.0+floor(4.0*fract(stripe+0.25)));
    glaze = mix(glaze,nextInk,smoothstep(0.81,1.0,fract(ink)));
    glaze += vec3(0.15,0.11,0.21)*sin(4.5*p.x+2.4*sin(3.4*p.z))*sin(2.3*p.z);
    glaze *= 0.82 + 0.18*smoothstep(-0.74,0.61,puddle);
    glaze += vec3(0.08,0.11,0.16)*smoothstep(0.04,0.96,puddle);
    glaze = mix(glaze,vec3(0.75,0.36,0.43),fadeToPink);
    vec3 floorCol = mix(glaze, shine, (0.05 + 0.28*gloss)*(1.0-fadeToPink));
    floorCol += vec3(0.23,0.16,0.13) * (1.0-fadeToPink) * smoothstep(0.84,1.0,fract(stripe*4.0));
    float shimmer = pow(max(0.0, cos(6.2*p.x+1.7*cos(3.2*p.z-t))),10.0);
    floorCol += vec3(0.51,0.48,0.38)*gloss*shimmer*smoothstep(0.28,1.0,cos(15.2*p.z-5.0*t+wave*31.0))*(1.0-fadeToPink);
    float shade = length(p.xz - vec2(0.35,-7.7));
    float contact = min(shade, length(p.xz-vec2(0.46,-4.5)));
    contact = min(contact,length(p.xz-vec2(-2.35,-5.1)));
    contact = min(contact,length(p.xz-vec2(2.84,-7.4)));
    contact = min(contact,length(p.xz-vec2(-1.9,-6.2)));
    contact = min(contact,1.7*length(p.xz-vec2(0.94,-6.6)));
    return floorCol * (0.47+0.53*smoothstep(0.12,1.15,contact));
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() {
    float t = TAU * fract(fract(time)+phase);
    vec2 p = (gl_FragCoord.xy-0.5*fullResolution)/(fullResolution.y*zoom);
    vec3 v = -viewMatrix[3].xyz;
    vec3 eye = vec3(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v))-vec3(0.0,0.0,5.0);
    eye *= 1.35;
    vec3 localRay = normalize(vec3(p*(viewTanHalfFov/0.57735026919),-LENS));
    vec3 ray = vec3(dot(viewMatrix[0].xyz,localRay),dot(viewMatrix[1].xyz,localRay),dot(viewMatrix[2].xyz,localRay));
    fragColor = nmCompositeAlpha(vec4(plazaLight(eye,ray,t),1.0));
}
