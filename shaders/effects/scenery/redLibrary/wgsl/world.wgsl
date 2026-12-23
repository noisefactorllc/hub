// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    orbit: f32,
    polish: f32,
    lamps: f32,
    veil: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    let base = vec2i(floor(p));
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(base),hashCell(base+vec2i(1,0)),f.x),
               mix(hashCell(base+vec2i(0,1)),hashCell(base+vec2i(1)),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn camera() -> vec3f {
    return vec3f(0.29+0.179*(uniforms.travel-0.5),0.121+0.32*(uniforms.altitude-0.5),-5.747+0.099*(uniforms.approach-0.5));
}
fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.31);
    film = turn(film,0.041*(uniforms.travel-0.5));
    var yz: vec2f = turn(vec2f(film.y,0.811),0.527-0.046*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.139*(uniforms.travel-0.5)+0.037);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

fn bookView(uv: vec2f) -> mat3x3f {
    var eye: vec3f = camera();
    var rd: vec3f = viewRay(uv);
    var entry: f32 = 0.0;
    if (rigChanged()) {
        // Pitch and roll belong to the film. Orbit and truck use a level frame.
        var yaw: f32 = 0.139*(uniforms.travel-0.5)+0.037;
        let r = vec3f(cos(yaw),0.0,sin(yaw));
        let up = vec3f(0.0,1.0,0.0);
        let f = cross(r,up);
        rd = rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),r,up,f);
        eye = rigOrigin(eye,r,up,f,3.24);
        // Cut away the near gallery for views from beyond the bookcases.
        var c: f32 = dot(eye.xz,eye.xz)-8.3*8.3;
        if (c>0.0) {
            var a: f32 = dot(rd.xz,rd.xz);
            var b: f32 = dot(rd.xz,eye.xz);
            var det: f32 = b*b-a*c;
            if (b>=0.0 || det<=0.0 || a<0.0000001) {
                entry = -1.0;
            } else {
                entry = c/(sqrt(det)-b);
                eye += entry*rd;
            }
        }
    }
    return mat3x3f(eye,rd,vec3f(entry,0.0,0.0));
}


fn azimuth(p: vec2f) -> f32 {
    if (dot(p,p)<0.0000000001) { return 0.25; }
    return atan2(p.y,p.x)*0.159154943+0.25;
}
fn spiral() -> f32 { return -fract(uniforms.time)+0.007*(uniforms.travel-0.5); }
fn squareWave(x: f32) -> f32 { return abs(fract(x)-0.5); }
fn cylinder(eye: vec3f, ray: vec3f, radius: f32) -> vec2f {
    var a: f32 = max(0.0001,dot(ray.xz,ray.xz));
    var b: f32 = dot(eye.xz,ray.xz);
    var c: f32 = dot(eye.xz,eye.xz)-radius*radius;
    var det: f32 = b*b-a*c;
    if (det <= 0.0) { return vec2f(199.0); }
    var root: f32 = sqrt(det);
    return (vec2f(-b)+vec2f(-root,root))/a;
}

fn lightLevel(p: vec3f) -> f32 {
    return 0.71+0.29*sin(6.28318531*spiral()+0.61*p.y+0.49*p.x);
}
fn brass(p: vec3f, n: vec3f, ray: vec3f, patina: f32) -> vec3f {
    var reflection: vec3f = reflect(ray,n);
    var glint: f32 = pow(sat(dot(reflection,normalize(vec3f(-0.61,0.77,0.321)))),19.0);
    var strip: f32 = 1.0-smoothstep(0.0,0.081,abs(reflection.y-0.56));
    var rim: f32 = sq(1.0-sat(-dot(ray,n)));
    var hot: f32 = 0.11+0.87*sat(n.y*0.86-0.56*n.x);
    var lamp: f32 = pow(sat(dot(reflection,normalize(vec3f(0.2,-2.11,0.0)-p))),18.0);
    var wear: f32 = 0.43+0.79*patina;
    var gold: vec3f = mix(vec3f(0.18,0.033,0.009),vec3f(0.91,0.42,0.093),patina);
    var col: vec3f = gold*wear*(0.33*hot+0.34*rim+0.014+0.036*lightLevel(p));
    col += vec3f(1.81,0.94,0.316)*wear*(0.23*strip+2.71*glint+0.691*lamp);
    return col*(0.37+1.03*uniforms.polish);
}

// Radial coordinates repeat once per revolution, as the viewer drops two floors.
fn course(p: vec3f) -> f32 {
    return (p.y+1.91)/3.27+2.0*spiral();
}

fn stacks(p: vec3f, rd: vec3f) -> vec3f {
    var bearing: f32 = azimuth(p.xz)+spiral();
    var shelf: f32 = course(p);
    var y: f32 = fract(shelf);
    var id: f32 = floor(2.0*fract(shelf*0.5));
    var slot: f32 = bearing*22.0;
    var x: f32 = fract(slot)-0.5;
    var row: f32 = floor(8.0*y);

    var patina: f32 = 0.17+0.71*noise2(vec2f(119.0*x,146.0*y));
    var rib: f32 = abs(x);
    var inward: vec3f = normalize(vec3f(-p.x,0.0,-p.z));
    var tangent: vec3f = vec3f(-inward.z,0.0,inward.x);
    var lampX: f32 = (0.5-rib)*2.47;
    var lampY: f32 = (y-0.61)*3.27;
    var d: f32 = length(vec2f(lampX,lampY));
    var shine: f32 = 0.11+1.37*uniforms.lamps/(0.31+5.41*d*d);
    var wine: vec3f = vec3f(0.182,0.004,0.002);
    var gilded: vec3f = vec3f(1.06,0.61,0.161);
    var back: f32 = smoothstep(0.05,0.31,y)*smoothstep(0.0,0.091,0.5-abs(x));
    var col: vec3f = wine;
    if (rib < 0.421) {
        var salt: f32 = hashCell(vec2i(vec2f(floor(22.0*fract(bearing)),id+row)));
        var dy: f32 = fract(y*8.0);
        var u: f32 = (x+0.5)*(23.0+floor(7.9*salt))+0.46*salt;
        var key: f32 = floor(u)+101.0*row;
        var a: f32 = hashCell(vec2i(vec2f(key,42.0*floor(22.0*fract(bearing))+id)));
        var b: f32 = hashCell(vec2i(vec2f(key,18.0+row)));
        var height: f32 = 0.61+0.31*b;
        var h: f32 = dy/height;
        var w: f32 = abs(fract(u+0.24*(a-0.46)*dy)-0.5);
        var spine: f32 = 0.16+0.88*sqrt(sat(1.0-4.21*sq(w)));
        var leather: vec3f = mix(vec3f(0.043,0.002,0.003),vec3f(0.691,0.009,0.012),a);
        if (a < 0.073) { leather = vec3f(0.014,0.105,0.096); }
        leather = mix(leather,vec3f(0.42,0.12,0.021),step(0.91,b));
        var bands: f32 = smoothstep(0.39,0.468,squareWave(h*3.0+0.48));
        var foil: f32 = smoothstep(0.29,0.45,squareWave(13.0*h+6.14*a))*step(0.56,h)*step(h,0.81)*step(w,0.31);
        var stamp: f32 = 1.0-smoothstep(0.041,0.109,abs(length(vec2f(w,(h-0.33)*3.1))-0.19));
        leather += gilded*(0.571*bands+0.61*foil+0.441*stamp)*(0.19+1.11*patina)*(0.24+a);
        col = leather*spine*back*(0.17+0.84*patina);
        if (dy > height || w > 0.479) { col = wine*0.061; }
        if (dy < 0.091) {
            col = wine*(0.29+0.79*patina)+gilded*exp(-76.0*abs(dy-0.063));
        }
        col *= 0.63+0.39*smoothstep(0.021,0.23,dy);
        col *= 0.79+1.29*shine;
    } else {
        var groove: f32 = sin(219.91149*x);
        var fluting: f32 = sat(0.39+0.57*groove);
        col = wine*(0.21+0.47*patina+1.69*fluting);
        col += vec3f(0.27,0.023,0.021)*sq(fluting)*shine;
        var trim: f32 = min(abs(0.435-rib),squareWave(y+0.51));
        if (trim < 0.007 || y < 0.069 || y > 0.91) {
            var normal: vec3f = normalize(inward+0.76*tangent*groove+vec3f(0.0,sin(248.0*y),0.0));
            col = brass(p,normal,rd,patina)*2.41;
        }
    }
    col += vec3f(1.7,0.46,0.062)*uniforms.lamps*(0.773*exp(-6.61*d)+0.059*exp(-1.21*d));
    return col;
}

fn sconce(p: vec3f, rd: vec3f, h: f32, x: f32) -> vec3f {
    var r: f32 = length(vec2f(x,h));
    var shade: f32 = sqrt(sat(1.0-sq(r/0.186)));
    var col: vec3f = vec3f(6.9,2.36,0.581)*(0.24+0.77*shade)*(0.26+uniforms.lamps);
    var bezel: f32 = min(abs(h+0.041),abs(x-0.114*shade));
    if (bezel < 0.012 || abs(h) > 0.156 || r > 0.162) {
        col = vec3f(0.79,0.26,0.051)*(0.043+0.26*shade+0.26*sq(cos(147.0*h)));
    }
    return col;
}

fn baluster(u: f32, y: f32) -> f32 {
    var x: f32 = (fract(u)-0.5)*0.59;
    var d: f32 = length(vec2f(x,y));
    var angle: f32 = azimuth(vec2f(x,y+0.000001));
    var wheel: f32 = min(abs(d-0.213)-0.012,abs(d-0.169)-0.006);
    var radial: f32 = max(d-0.208,squareWave(angle*10.0)*d*0.71-0.006);
    var rail: f32 = min(0.294-abs(x)-0.021,abs(abs(y)-0.274)-0.029);
    var brace: f32 = min(rail,min(wheel,min(radial,d-0.041)));
    return min(brace,abs(y-0.343)-0.041);
}

// Project the ray cone onto the gallery cylinder. The stair rises
// along the tangent, so its cross-rail footprint also depends on pitch.
fn railWidth(p: vec3f, rd: vec3f, dist: f32, pitch: f32) -> vec2f {
    var r: f32 = length(p.xz);
    var n: vec2f = p.xz/r;
    var rise: f32 = pitch/(6.28318531*r);
    var oblique: f32 = max(0.047,abs(dot(rd.xz,n)));
    var u: f32 = dot(rd.xz,vec2f(-n.y,n.x));
    var v: f32 = rd.y+rise*u;
    var pixel: f32 = dist*0.793/min(uniforms.resolution.y,1.31*uniforms.resolution.x);
    return min(vec2f(0.153),pixel*sqrt(vec2f(1.0+sq(u/oblique),1.0+rise*rise+sq(v/oblique))));
}
fn railCover(dist: f32, w: f32) -> f32 {
    return 1.0-smoothstep(-w,w,dist);
}
fn overlayRail(behind: vec4f, metal: vec3f, depth: f32, coverage: f32) -> vec4f {
    var t: f32 = behind.a;
    if (coverage>=0.5) { t = depth; }
    return vec4f(mix(behind.rgb,metal,coverage),t);
}
// A brushed line becomes a broad reflection when its groove is smaller
// than a pixel. Let widely spaced patina survive the finer polish.
fn spunGold(eye: vec3f, p: vec3f, rd: vec3f, u: f32, v: f32, w: vec2f, inward: f32) -> vec3f {
    var abrasion: f32 = 1.0-smoothstep(0.19,0.81,max(11.0*w.x,31.0*w.y));
    var emboss: f32 = exp(-sq(36.0*w.y));
    var brush: f32 = noise2(vec2f(5.0*squareWave(u),v*31.0))-0.5;
    var stain: f32 = noise2(vec2f(2.38*squareWave(u),v*4.07));
    var wear: f32 = 0.29+0.33*stain+0.27*abrasion*brush;
    var radial: vec2f = normalize(p.xz)*inward;
    var n: vec3f = normalize(vec3f(radial.x,0.29+0.251*emboss*sin(v*31.0),radial.y));
    if (dot(n,rd)>0.0) { n = -n; }
    var metal: vec3f = brass(p,n,rd,wear);
    var edge: f32 = 0.57+0.19*exp(-sq(77.0*w.y))*cos(72.0*v);
    var polishTint: vec3f = metal/(vec3f(1.0)+0.89*metal);
    var catching: f32 = max(smoothstep(0.013,0.071,w.x+0.57*w.y),smoothstep(4.1,10.1,length(p-eye)));
    var burnish: vec3f = vec3f(0.087,0.036,0.0063)+vec3f(0.271,0.102,0.0081)*catching;
    return polishTint*edge*mix(vec3f(1.0),vec3f(1.37,0.88,0.41),catching)+burnish*(0.41+0.79*stain);
}

fn archive(eye: vec3f, rd: vec3f) -> vec4f {
    var t: f32 = cylinder(eye,rd,8.67).y;
    var p: vec3f = eye+rd*t;
    var color: vec3f = stacks(p,rd);
    // Each fluted pier stands clear of its bookcase. Project the bay
    // center back into the cylindrical gallery before testing its shaft.
    var probe: f32 = cylinder(eye,rd,8.57).y;
    var back: vec3f = eye+probe*rd;
    var phi: f32 = (floor(22.0*(azimuth(back.xz)+spiral())+0.5)/22.0-spiral())*6.28318531;
    var column: vec2f = turn(vec2f(0.0,-8.57),phi);
    var nearT: f32 = cylinder(eye-vec3f(column.x,0.0,column.y),rd,0.164).x;
    if (nearT>0.0 && nearT<t) {
        var pos: vec3f = eye+rd*nearT;
        var radial: vec2f = normalize(pos.xz-column);
        var along: vec2f = vec2f(-radial.y,radial.x);
        var flute: f32 = sin(6.28318531*18.0*azimuth(radial));
        var fillet: f32 = squareWave(course(pos)+0.5);
        var bump: vec2f = radial+0.31*along*flute;
        var n: vec3f = normalize(vec3f(bump.x,0.0,bump.y));
        var candle: f32 = exp(-13.0*abs(fract(course(pos))-0.61));
        var oak: vec3f = vec3f(0.219,0.009,0.004)*sq(0.69+0.27*flute);
        color = oak*(0.43+3.71*candle+0.51*noise2(vec2f(phi,0.7*pos.y)));
        if (fillet<0.067 || abs(fillet-0.081)<0.009) {
            color = brass(pos,normalize(n+vec3f(0.0,0.74*cos(147.0*fillet),0.0)),rd,0.57);
        }
        t = nearT;
    }
    var s: f32 = cylinder(eye,rd,8.32).y;
    if (s>0.0 && s<199.0) {
        var lamp: vec3f = eye+rd*s;
        var lampX: f32 = squareWave((azimuth(lamp.xz)+spiral())*22.0+0.5)*2.382;
        var lampY: f32 = (fract(course(lamp))-0.61)*3.27;
        if (length(vec2f(lampX,lampY)) < 0.186 || (abs(lampY) < 0.24 && lampX < 0.044)) {
            color = sconce(lamp,rd,lampY,lampX);
            t = s;
        }
        var glare: f32 = length(vec2f(lampX,lampY));
        color += vec3f(1.41,0.34,0.032)*uniforms.lamps*(0.049/(0.012+glare*glare)+0.14*exp(-1.8*glare));
    }
    var rims: vec2f = cylinder(eye,rd,6.62);
    var rimT: f32 = rims.y;
    if (rims.x>0.0 && rims.x<199.0) { rimT = rims.x; }
    // With no rail crossing, only a viewer already on the gallery
    // can see its floor beneath them.
    if (rimT<0.0 || (rimT>=199.0 && dot(eye.xz,eye.xz)>6.62*6.62)) { rimT = 0.0; }
    var rim: vec3f = eye+rd*rimT;
    var edge: f32 = course(rim);
    var gate: f32 = fract(edge);
    var a: f32 = azimuth(rim.xz)+spiral();
    var u: f32 = a*72.0;
    var y: f32 = gate*3.27-0.42;
    var w: vec2f = railWidth(rim,rd,rimT,0.0);
    var frame: f32 = railCover(abs(fract(gate+0.0285+0.5)-0.5)*3.27-0.1815,w.y);
    var rail: f32 = railCover(max(baluster(u,y),y-0.41),max(w.x,w.y));
    var cover: f32 = max(frame,rail);
    var floorY: f32 = (floor(edge)-2.0*spiral())*3.27-1.91;
    var floorT: f32 = (rim.y-floorY)/max(0.0001,-rd.y)+rimT;
    if (dot(eye.xz,eye.xz)>6.62*6.62 && rd.y< -0.0001) {
        var below: f32 = (floor(course(eye))-2.0*spiral())*3.27-1.91;
        var nearTread: f32 = (below-eye.y)/rd.y;
        if (rimT==0.0 || nearTread<rimT) {
            floorT = nearTread;
        } else {
            var beyond: f32 = max(rims.y,0.0);
            var farY: f32 = (floor(course(eye+beyond*rd))-2.0*spiral())*3.27-1.91;
            floorT = (farY-eye.y)/rd.y;
        }
    }
    if (floorT < t && rd.y < 0.0) {
        var q: vec3f = eye+rd*floorT;
        var radius: f32 = length(q.xz);
        var v: f32 = azimuth(q.xz)+spiral();
        var grain: f32 = noise2(vec2f(fract(v)*331.0,radius*68.21));
        var inlay: f32 = exp(-87.0*abs(radius-6.91))+exp(-87.0*abs(radius-8.01));
        color = vec3f(0.161,0.033,0.009)*(0.13+0.26*grain)+vec3f(0.79,0.31,0.092)*inlay;
        color += vec3f(1.81,0.47,0.079)*uniforms.lamps*exp(-22.0*squareWave(v*22.0+0.5))*grain;
        t = floorT;
    }
    if (cover>0.0 && rimT>0.0 && rimT<t) {
        var metal: vec3f = spunGold(eye,rim,rd,u,y,w,-1.0);
        var rings: f32 = 0.49-0.26*exp(-sq(w.y*71.0))*cos(gate*262.0);
        var wash: f32 = 0.73+0.19*sin(u*6.28318531);
        return overlayRail(vec4f(color,t),metal*mix(wash,rings,frame),rimT,cover);
    }
    return vec4f(color,t);
}

fn stairsAngle(p: vec3f) -> f32 {
    return azimuth(p.xz)+0.007*(uniforms.travel-0.5);
}
fn pitchHeight(p: vec3f) -> f32 {
    return 13.08*(fract((p.y+1.91)/13.08+stairsAngle(p)+0.5)-0.5);
}

fn sphereHit(eye: vec3f, ray: vec3f, center: vec3f, radius: f32) -> vec4f {
    var q: vec3f = eye-center;
    var b: f32 = dot(q,ray);
    var h: vec3f = q-b*ray;
    var delta: f32 = radius*radius-dot(h,h);
    if (delta <= 0.0 || b >= 0.0) { return vec4f(0.0,0.0,0.0,199.0); }
    var f: f32 = sqrt(delta);
    return vec4f((h-f*ray)/radius,-b-f);
}

fn patinated(p: vec3f, n: vec3f, rd: vec3f, uv: vec2f) -> vec3f {
    var broadWear: f32 = fbm(uv * 11.5);
    var fineBrush: f32 = noise2(uv * vec2f(52.0, 140.0));
    var microPit: f32 = noise2(uv * 195.0);
    var patina: f32 = sat(0.223 + 0.189 * broadWear + 0.221 * fineBrush + 0.131 * microPit);

    // Subtle brushed bronze normal without noisy blotch distortion
    var bent: vec3f = normalize(n + vec3f(0.065 * (fineBrush - 0.5), 0.055 * (broadWear - 0.5), 0.065 * (microPit - 0.5)));
    var r: vec3f = reflect(rd, bent);
    var y: f32 = sat(0.48 + 0.52 * r.y);
    var a: f32 = azimuth(r.xz) + spiral();
    var c: f32 = squareWave(22.0 * a);
    var lamp: f32 = exp(-5.2 * c - 11.5 * abs(y - 0.66));
    var skylight: f32 = pow(sat(dot(r, normalize(vec3f(-0.46, 0.85, 0.24)))), 14.0);
    var fres: f32 = 0.18 + 0.82 * pow(1.0 - sat(-dot(bent, rd)), 3.0);

    // Warm hand-rubbed golden-brass ridges + deep antique umber-bronze hollows + whisper of verdigris oxidation
    var darkBronze: vec3f = vec3f(0.073, 0.027, 0.016);
    var warmBrass: vec3f = vec3f(0.621, 0.30, 0.118);
    var verdigris: vec3f = vec3f(0.055, 0.19, 0.17);
    var baseMetal: vec3f = mix(darkBronze, warmBrass, smoothstep(0.24, 0.78, patina));
    var oxid: f32 = smoothstep(0.72, 0.90, 1.0 - broadWear) * (1.0 - smoothstep(0.35, 0.85, n.y));
    baseMetal = mix(baseMetal, verdigris, oxid * 0.32);

    var arc: f32 = max(0.0,1.0-abs(r.y-0.671)*6.71);
    var sheen: vec3f = brass(p,bent,rd,0.29+0.56*patina);
    sheen += vec3f(0.59,0.333,0.137)*sq(arc)*sat(0.11-r.x);
    var sunGlint: vec3f = vec3f(2.17, 1.51, 0.91) * (skylight * 1.85 + lamp * 2.15) * (0.45 + 0.65 * uniforms.polish);
    var scuff: f32 = noise2(uv*vec2f(23.0,871.0));
    var hairline: f32 = smoothstep(0.71,0.91,scuff)*(0.16+0.49*patina);
    var aged: vec3f = vec3f(0.091,0.057,0.031)*hairline;
    return aged+baseMetal * (0.117 + 0.293 * lightLevel(p)) + sheen * 0.56 + sunGlint * (0.16 + 0.49 * fres);
}

// Etched antique golden celestial finial globe on foreground newel post (rich brass luster, crisp meridian lines)
fn finial(p: vec3f, n: vec3f, rd: vec3f) -> vec3f {
    var a: f32 = azimuth(n.xz);
    var uv: vec2f = vec2f(2.0 * a, asin(clamp(n.y, -1.0, 1.0)) * 0.31830989);
    var meridian: f32 = squareWave(a * 16.0);
    var circle: f32 = squareWave(uv.y * 9.0 + 0.5);
    var ecliptic: f32 = squareWave(dot(n, vec3f(0.21, 0.64, -0.37)) * 5.0);
    var line: f32 = min(circle, min(meridian, ecliptic));
    // Fine engraved gilt star-chart grid lines
    var groove: f32 = 1.0 - smoothstep(0.008, 0.032, line);
    var equator: f32 = 1.0 - smoothstep(0.003, 0.018, abs(abs(n.y) - 0.055));
    var col: vec3f = patinated(p, n, rd, uv * 0.55);
    var compass: f32 = abs(abs(n.y)-0.412);
    var etch: f32 = squareWave(a*48.0+0.5);
    var marker: f32 = 1.0-smoothstep(0.016,0.041,compass+etch*0.21);
    col += vec3f(0.67,0.313,0.093)*marker;
    // Warm sunlit upper-left sheen across the spherical celestial finial
    var keyLit: f32 = sat(dot(n, normalize(vec3f(-0.52, 0.78, -0.34))));
    col *= 0.73 + 0.65 * keyLit;
    col = mix(col, vec3f(1.45, 0.94, 0.34) * (0.55 + 0.75 * keyLit), sat(groove * 0.68 + equator * 0.85));
    return col;
}

// Translucent etched golden-amber central armillary lantern sphere
fn globeLight(n: vec3f, rd: vec3f, t: f32) -> vec3f {
    var u: f32 = azimuth(n.xz);
    var line: f32 = min(squareWave(u * 16.0 + 0.5), squareWave(n.y * 5.0 + 0.5));
    var ecliptic: f32 = squareWave(dot(n, vec3f(0.28, 0.76, -0.32)) * 4.0);
    var filigree: f32 = min(line, ecliptic);
    var wireMask: f32 = smoothstep(0.036, 0.093, filigree);
    var swirl: f32 = fbm(vec2f(14.0 * cos(u * 6.28318531 + t) + n.y * 5.2, 18.0 * n.y + 9.0 * sin(u * 6.28318531 + t)));
    var centerHot: f32 = pow(sat(-dot(rd, n)), 1.65);
    var limbWarm: f32 = pow(1.0 - sat(-dot(rd, n)), 2.2);

    var deepAmber: vec3f = vec3f(0.39, 0.11, 0.032);
    var coreGold: vec3f = vec3f(2.81, 1.51, 0.531);
    var glass: vec3f = mix(deepAmber, coreGold, sat(0.051 + 0.631 * centerHot + 0.371 * (swirl-0.37))) * (0.457 + 0.753 * uniforms.lamps);
    glass += vec3f(1.45, 0.78, 0.24) * limbWarm * 0.55;
    var darkBrassWire: vec3f = vec3f(0.071, 0.037, 0.011) * (0.65 + 0.65 * centerHot);
    // Refract into the globe. Evaluate both the far engraving and a
    // small, flickering flame along the resulting internal chord.
    var mu: f32 = sat(-dot(rd,n));
    var inside: vec3f = 0.699*rd+(0.699*mu-sqrt(0.511399+0.488601*mu*mu))*n;
    var back: vec3f = n-2.0*inside*dot(n,inside);
    var rear: f32 = min(squareWave(16.0*azimuth(back.xz)+0.5),squareWave(back.y*5.0+0.5));
    var heart: vec3f = n+inside*sat(-dot(n,inside));
    var ember: f32 = exp(-21.0*dot(heart,heart))*(0.79+0.21*sin(t*7.0+3.0*swirl));
    var r: vec3f = reflect(rd,n);
    var window: f32 = pow(sat(dot(r,normalize(vec3f(-0.62,0.79,-0.36)))),29.0);
    glass *= 0.56+0.44*smoothstep(0.01,0.119,rear);
    glass += vec3f(5.91,3.73,1.31)*ember*uniforms.lamps;
    return mix(darkBrassWire,glass,wireMask)+vec3f(2.7,1.631,0.74)*window;
}

// The helix and the camera share a screw motion. Cut a horizontal tread
// at each rise and use the radial planes for the risers between treads.
fn steps(eye: vec3f, rd: vec3f, behind: vec4f) -> vec4f {
    var hit: vec4f = behind;
    var inside: vec2f = cylinder(eye,rd,3.88);
    var last: f32 = min(cylinder(eye,rd,6.65).y,hit.a);
    var dy: f32 = 0.068125;
    var clocking: f32 = 0.007*(uniforms.travel-0.5);
    if (rd.y < -0.001) {
        var tick: f32 = floor((eye.y+3.31)/dy);
        var stride: f32 = -dy/rd.y;
        var dist: f32 = 0.0;
        // Angular speed outside the well is bounded by horizontal speed
        // divided by inner radius. Never jump across the entry to the well.
        var maxTick: f32 = 1.001+15.28*length(rd.xz)*stride/3.88;
        for (var i: i32 = 0; i < 128; i++) {
            dist = (eye.y+3.31-dy*tick)/(-rd.y);
            if (dist > last) { break; }
            if (dist > inside.x && dist < inside.y) {
                var skip: f32 = ceil((inside.y-dist)/stride);
                tick -= skip;
                dist = (eye.y+3.31-dy*tick)/(-rd.y);
                if (dist > last) { break; }
            }
            var p: vec3f = eye+rd*dist;
            var angle: f32 = -stairsAngle(p);
            var v: f32 = 96.0*(fract(angle+tick/96.0+0.5)-0.5);
            if (abs(v)>6.01+maxTick) {
                var spare: f32 = floor((abs(v)-6.01)/maxTick);
                if (dist<=inside.x) { spare = min(spare,max(0.0,floor((inside.x-dist)/stride)-1.0)); }
                tick -= 1.0+spare;
                continue;
            }
            var radius: f32 = length(p.xz);
            if (abs(v) <= 0.5 && radius >= 3.88 && radius <= 6.65) {
                var u: f32 = radius-3.88;
                var rim: f32 = min(u,2.77-u);
                // Measure the stair pixel along and across the tread.
                // Roll the perforations down to their average open area.
                var pixel: f32 = dist*0.751/min(uniforms.resolution.y,uniforms.resolution.x*1.31);
                var outward: vec2f = p.xz/radius;
                var slope: f32 = 1.0/max(0.059,-rd.y);
                var du: f32 = pixel*sqrt(1.0+sq(dot(outward,rd.xz)*slope));
                var dv: f32 = pixel*sqrt(1.0+sq(dot(vec2f(-outward.y,outward.x),rd.xz)*slope))*15.279/radius;
                var metal: f32 = noise2(vec2f(7.0*u,3.71*v+tick));
                var brush: f32 = noise2(vec2f(37.0*u,11.0*v+tick))-0.5;
                metal += 0.29*brush*(1.0-smoothstep(0.39,0.97,max(37.0*du,11.0*dv)));
                var punch: vec2f = vec2f(squareWave(u*5.71+0.5),abs(v)*1.97);
                var hole: f32 = length(punch);
                var width: f32 = min(0.39,max(du*5.71,dv*1.97));
                var clear: f32 = 1.0-smoothstep(0.129,0.37,width);
                var voids: f32 = mix(0.33,railCover(hole-0.337,width),clear);
                var bevel: f32 = mix(0.089,railCover(abs(hole-0.353)-0.047,width),clear);
                var hot: vec3f = brass(p,vec3f(0.0,1.0,0.0),rd,metal);
                hot /= vec3f(1.0)+hot*1.41;
                var col: vec3f = vec3f(0.057,0.026,0.021)*(0.61+0.89*metal);
                var trim: f32 = railCover(abs(abs(v)-0.436)-0.026,dv)*min(1.0,0.045/dv);
                var strand: f32 = railCover(abs(abs(v)-0.311+0.087*cos(35.88*u))-0.019,dv);
                col += hot*(0.331*strand+0.691*bevel);
                col *= 1.0-0.87*voids;
                col += (vec3f(0.151,0.057,0.013)+hot)*trim;
                if (rim < 0.086) { col += hot*0.51; }
                col += vec3f(0.17,0.047,0.012)*metal*sq(sin(6.283185*angle*11.0+69.11504*fract(uniforms.time)));
                hit = vec4f(col*(0.26+0.74*smoothstep(0.0,0.19,rim)),dist);
                break;
            }
            if (abs(v) < 6.0) {
                var edge: vec2f = turn(vec2f(0.0,-1.0),6.28318531*((tick-0.5)/96.0-clocking));
                var right: vec2f = vec2f(-edge.y,edge.x);
                var denom: f32 = dot(rd.xz,right);
                if (abs(denom) > 0.00001) {
                    var t: f32 = -dot(eye.xz,right)/denom;
                    var q: vec3f = eye+rd*t;
                    var r: f32 = dot(q.xz,edge);
                    if (t >= dist && t < min(dist+stride,last) && r > 3.88 && r < 6.65) {
                        var lathe: f32 = 0.361+0.149*sin(31.0*r)+0.29*noise2(vec2f(11.0*r,tick));
                        hit = vec4f(vec3f(0.069,0.024,0.009)*(0.23+lathe),t);
                        break;
                    }
                }
            }
            tick -= 1.0;
        }
    }
    // A second rail hugs the edge of the stair beside the galleries.
    var outer: f32 = cylinder(eye,rd,6.51).y;
    if (outer > 0.0 && outer < hit.a) {
        var p: vec3f = eye+outer*rd;
        var v: f32 = 6.54*(fract((p.y+3.31)/6.54-stairsAngle(p)+0.5)-0.5);
        var u: f32 = stairsAngle(p)*72.0;
        var d: f32 = baluster(u,(v-0.49)*0.84);
        var w: vec2f = railWidth(p,rd,outer,-6.54);
        var cover: f32 = railCover(max(d,v-0.87),max(w.x,0.84*w.y));
        var band: f32 = railCover(min(abs(v-0.92)-0.048,abs(v)-0.103),w.y);
        if (max(cover,band)>0.0) {
            var gilt: vec3f = spunGold(eye,p,rd,u,v,w,-1.0);
            hit = overlayRail(hit,gilt*(0.79+0.19*band),outer,max(cover,band));
        }
    }
    var chainR: f32 = cylinder(eye,rd,6.39).y;
    if (chainR > 0.0 && chainR < hit.a) {
        var p: vec3f = eye+chainR*rd;
        var v: f32 = 6.54*(fract((p.y+3.31)/6.54-stairsAngle(p)+0.5)-0.5);
        var x: f32 = 1.67*squareWave(stairsAngle(p)*24.0+0.5);
        var d: f32 = length(vec2f(x,v-1.48));
        if (d < 0.144 || (x < 0.023 && v > 0.89 && v < 1.56)) {
            var lit: vec3f = vec3f(0.116,0.043,0.013);
            if (d < 0.125 && abs(v-1.48) < 0.103) {
                lit += vec3f(5.7,2.08,0.42)*uniforms.lamps;
            }
            hit = vec4f(lit,chainR);
        }
        var shine: f32 = uniforms.lamps*0.031/(0.019+d*d);
        hit = vec4f(hit.rgb+vec3f(1.06,0.32,0.061)*shine,hit.a);
    }
    // Far wall first, then the near wall in reverse radial order.
    for (var side: i32 = 0; side<2; side++) {
        for (var ring: i32 = 0; ring<3; ring++) {
            var j: i32 = 2-ring;
            if (side==1) { j = ring; }
            var radius: f32 = 3.88+0.051*(f32(j)-1.0);
            var roots: vec2f = cylinder(eye,rd,radius);
            var t: f32 = roots[1-side];
            if (t < 0.0 || t > hit.a) { continue; }
            var p: vec3f = eye+t*rd;
            var v: f32 = 6.54*(fract((p.y+3.31)/6.54-stairsAngle(p)+0.5)-0.5);
            var u: f32 = -stairsAngle(p)*48.0;
            var dist: f32 = baluster(u,(v-0.47)*0.81);
            var w: vec2f = railWidth(p,rd,t,-6.54);
            var cover: f32 = 0.0;
            if (j==1) {
                var support: f32 = max(min(dist,v-0.104),max(v-0.87,-0.23-v));
                cover = railCover(support,max(1.161*w.x,0.81*w.y));
            }
            var cap: f32 = railCover(abs(v-0.935)-0.081,w.y);
            if (max(cap,cover)<=0.0) { continue; }
            var metal: vec3f = spunGold(eye,p,rd,u,v,w,1.0);
            var recess: f32 = smoothstep(-0.18-w.y,-0.18+w.y,v)*(1.0-smoothstep(0.014-w.y,0.014+w.y,v));
            metal *= 1.0-0.86*recess;
            if (cap>0.0) {
                var n: vec3f = normalize(vec3f(p.x,53.0*(v-0.935),p.z));
                if (dot(n,rd)>0.0) { n = -n; }
                var rim: f32 = 0.53-0.17*cos(212.0*v)*exp(-sq(173.0*w.y));
                var top: vec3f = brass(p,n,rd,0.41);
                metal = mix(metal,top*rim,cap);
            }
            hit = overlayRail(hit,metal,t,max(cap,cover));
        }
    }
    // Solid boss at the top of every fourth post, repeated on deeper turns.
    for (var j: i32 = 0; j < 12; j++) {
        var a: f32 = f32(j)/12.0-0.029;
        var q: vec2f = turn(vec2f(0.0,-3.88),6.28318531*(a-clocking));
        var t: f32 = dot(q-eye.xz,rd.xz)/max(0.0001,dot(rd.xz,rd.xz));
        if (t < 0.0 || t > hit.a+0.36) { continue; }
        var top: f32 = -2.176+6.54*a;
        top += 6.54*floor((eye.y+rd.y*t-top)/6.54+0.5);
        var center: vec3f = vec3f(q.x,top,q.y);
        var h: vec4f = sphereHit(eye,rd,center,0.105);
        if (h.a < hit.a) {
            var p: vec3f = eye+rd*h.a;
            hit = vec4f(finial(p,h.xyz,rd),h.a);
        }
        var base: vec4f = sphereHit(eye,rd,center-vec3f(0.0,0.118,0.0),0.081);
        if (base.a < hit.a) {
            var rib: f32 = sin(base.y*19.0);
            var n: vec3f = normalize(base.xyz+vec3f(0.0,0.37*rib,0.0));
            hit = vec4f(brass(eye+base.a*rd,n,rd,0.65)*(0.79+0.66*rib),base.a);
        }
    }

    // The near rail has a horizontal lip wide enough to catch a moving reflection.
    if (rd.y < -0.001) {
        var dist: f32 = (-0.894-eye.y)/rd.y;
        for (var k: i32 = 0; k < 5; k++) {
            var pos: vec3f = eye+dist*rd;
            var r2: f32 = max(dot(pos.xz,pos.xz),0.01);
            var tangent: f32 = rd.y+2.08175*(pos.x*rd.z-pos.z*rd.x)/r2;
            if (abs(tangent) < 0.001) { break; }
            dist -= (pos.y+0.894+13.08*stairsAngle(pos))/tangent;
        }
        var p: vec3f = eye+dist*rd;
        var u: f32 = stairsAngle(p);
        var v: f32 = length(p.xz)-5.09;
        if (u > -0.095 && u < 0.046 && dist > 0.0 && dist < hit.a && abs(v) <= 0.073 && abs(pitchHeight(p)-1.016) < 0.007) {
            var n: vec3f = normalize(vec3f(-0.411*p.z,5.09,0.411*p.x)+vec3f(p.x,0.0,p.z)*sin(61.0*v)*0.16);
            var bronze: vec3f = patinated(p,n,rd,vec2f(u*34.0,v));
            var worn: f32 = smoothstep(0.037,0.059,abs(v)+0.017*noise2(vec2f(371.0*u,71.0*v)));
            var scuff: f32 = smoothstep(0.47,0.81,noise2(vec2f(193.0*u,93.0*v)));
            var lacquer: vec3f = vec3f(0.131,0.011,0.004)*(0.39+0.71*lightLevel(p));
            bronze = mix(bronze,0.57*bronze+lacquer,(1.0-worn)*(1.0-scuff));
            bronze += vec3f(0.41,0.173,0.031)*worn*sq(sat(0.71-0.53*rd.x));
            var trim: f32 = 1.0-smoothstep(0.002,0.005,abs(abs(v)-0.058));
            hit = vec4f(bronze+vec3f(0.46,0.21,0.093)*trim,dist);
        }
    }
    // Far wall first, then the near wall in reverse radial order.
    for (var side: i32 = 0; side<2; side++) {
        for (var ring: i32 = 0; ring<3; ring++) {
            var j: i32 = 2-ring;
            if (side==1) { j = ring; }
            var radius: f32 = 5.09+0.067*(f32(j)-1.0);
            var roots: vec2f = cylinder(eye,rd,radius);
            var t: f32 = roots[1-side];
            if (t < 0.0 || t > hit.a) { continue; }
            var p: vec3f = eye+t*rd;
            if (stairsAngle(p) > 0.046 || stairsAngle(p) < -0.095) { continue; }
            var v: f32 = pitchHeight(p);
            var u: f32 = stairsAngle(p)*48.0;
            var dist: f32 = baluster(u,(v-0.47)*0.81);
            var w: vec2f = railWidth(p,rd,t,13.08);
            var cover: f32 = 0.0;
            if (j==1) {
                var support: f32 = max(min(dist,v-0.104),max(v-0.87,-0.23-v));
                cover = railCover(support,max(0.891*w.x,0.81*w.y));
            }
            var cap: f32 = railCover(abs(v-0.935)-0.081,w.y);
            if (max(cap,cover)<=0.0) { continue; }
            var metal: vec3f = spunGold(eye,p,rd,u,v,w,1.0);
            var recess: f32 = smoothstep(-0.18-w.y,-0.18+w.y,v)*(1.0-smoothstep(0.014-w.y,0.014+w.y,v));
            metal *= 1.0-0.86*recess;
            if (cap>0.0) {
                var n: vec3f = normalize(vec3f(p.x,53.0*(v-0.935),p.z));
                if (dot(n,rd)>0.0) { n = -n; }
                var rim: f32 = 0.53-0.17*cos(212.0*v)*exp(-sq(173.0*w.y));
                var top: vec3f = patinated(p,n,rd,vec2f(u*0.74,v));
                metal = mix(metal,top*rim,cap);
            }
            hit = overlayRail(hit,metal,t,max(cap,cover));
        }
    }
    for (var j: i32 = 0; j < 2; j++) {
        var a: f32 = f32(j)/16.0-0.019;
        var q: vec2f = turn(vec2f(0.0,-5.09),6.28318531*(a-clocking));
        var t: f32 = dot(q-eye.xz,rd.xz)/max(0.0001,dot(rd.xz,rd.xz));
        if (t < 0.0 || t > hit.a+0.36) { continue; }
        var top: f32 = -0.744-13.08*a;
        top += 13.08*floor((eye.y+rd.y*t-top)/13.08+0.5);
        var center: vec3f = vec3f(q.x,top,q.y);
        var h: vec4f = sphereHit(eye,rd,center,0.105);
        if (h.a < hit.a) {
            var p: vec3f = eye+rd*h.a;
            hit = vec4f(finial(p,h.xyz,rd),h.a);
        }
        var base: vec4f = sphereHit(eye,rd,center-vec3f(0.0,0.118,0.0),0.081);
        if (base.a < hit.a) {
            var rib: f32 = sin(base.y*19.0);
            var n: vec3f = normalize(base.xyz+vec3f(0.0,0.37*rib,0.0));
            hit = vec4f(brass(eye+base.a*rd,n,rd,0.65)*(0.79+0.66*rib),base.a);
        }
    }
    return hit;
}

// Intersect the axial caps and the inside and outside faces of a band.
// Return the visible face normal and its distance along the eye ray.
fn bandHit(q: vec3f, rd: vec3f, axis: vec3f, radius: f32, halfWidth: f32, thickness: f32, limit: f32) -> vec4f {
    var a: f32 = dot(q,axis);
    var b: f32 = dot(rd,axis);
    var u: vec3f = q-axis*a;
    var v: vec3f = rd-axis*b;
    var den: f32 = dot(v,v);
    var hit: vec4f = vec4f(0.0,0.0,0.0,limit);
    if (abs(b) > 0.00001) {
        var side: f32 = 2.0*step(0.0,b)-1.0;
        var t: f32 = (-a-side*halfWidth)/b;
        if (t > 0.0 && t < hit.a && abs(length(q+rd*t-axis*(a+t*b))-radius) < thickness) {
            hit = vec4f(-axis*side,t);
        }
    }
    if (den > 0.00001) {
        var center: f32 = -dot(u,v)/den;
        var delta: vec3f = u+v*center;
        var d: f32 = dot(delta,delta);
        for (var i: i32 = 0; i < 2; i++) {
            var side: f32 = 1.0-2.0*f32(i);
            var r: f32 = radius+side*thickness;
            if (r*r > d) {
                var t: f32 = center-side*sqrt((r*r-d)/den);
                if (t > 0.0 && t < hit.a && abs(a+t*b) < halfWidth) {
                    hit = vec4f((u+t*v)*(side/r),t);
                }
            }
        }
    }
    return hit;
}

fn orreryHit(eye: vec3f, rd: vec3f, behind: vec4f, origin: vec3f, scale: f32, t: f32) -> vec4f {
    var q: vec3f = (eye-origin)/scale;
    var reach: f32 = dot(-q,rd);
    var offset: vec3f = q+reach*rd;
    if (reach < 0.0 || dot(offset,offset) > 6.36 || (reach-2.53)*scale > behind.a) { return behind; }
    var hit: vec4f = vec4f(behind.rgb,behind.a/scale);
    var sun: vec4f = sphereHit(q,rd,vec3f(0.0),0.508);
    var gold: vec3f = vec3f(1.0,0.472,0.132);
    if (sun.a < hit.a) {
        hit = vec4f(globeLight(sun.xyz,rd,t),sun.a);
    }
    var phase: f32 = t+uniforms.orbit*0.76;
    var ink: f32 = 0.0;
    var cut: f32 = 0.0;
    var polishKey: f32 = 0.0;
    var normal: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j < 10; j++) {
        if (j > 4 && scale < 0.85) { break; }
        var i: f32 = f32(j);
        // Each smaller orbit lies inside the previous one. Bound the remaining
        // bands and planets against the visible segment, including the outer bosses.
        var ring: f32 = 2.04-0.141*i;
        let bound = ring+max(0.04,0.214-0.036*i);
        let gap = max(0.0,reach-hit.a);
        if (dot(offset,offset)+gap*gap > bound*bound) { break; }
        var theta: f32 = phase+2.113*i;
        var lean: f32 = 0.68+1.12*sin(theta+i);
        var width: f32 = 0.027+0.011*sin(i*4.2);
        if (j == 0) { lean = -0.069+0.15*(uniforms.orbit-0.5); width = 0.144; }
        if (j == 1) { lean = 1.5707963; width = 0.049; }
        if (j == 2) { lean = 0.851; width = 0.067; }
        var axis: vec3f = vec3f(cos(theta)*sin(lean),cos(lean),sin(theta)*sin(lean));
        var tangent: vec3f = vec3f(-sin(theta),0.0,cos(theta));
        var bitangent: vec3f = cross(tangent,axis);
        var h: vec4f = bandHit(q,rd,axis,ring,width,0.019,hit.a);
        if (h.a < hit.a) {
            var pos: vec3f = q+rd*h.a;
            var u: f32 = azimuth(vec2f(dot(pos,bitangent),dot(pos,tangent)));
            var v: f32 = dot(pos,axis)/width;
            var tooth: f32 = squareWave(u*153.0)*0.71;
            var pixel: f32 = h.a*0.719/min(uniforms.resolution.y,uniforms.resolution.x*1.31);
            var span: f32 = min(0.179,pixel/max(0.23,abs(dot(rd,h.xyz))));
            var along: f32 = span/(ring*6.28318531);
            var across: f32 = min(0.47,span/width);
            var smudge: f32 = min(0.29,max(across,along*44.8));
            var edge: f32 = abs(v);
            var line: f32 = abs(edge-0.776);
            var disc: f32 = floor(20.0*fract(u));
            var stamp: vec2f = vec2f((fract(u*20.0)-0.5)*2.24,v);
            var crest: f32 = length(stamp);
            var phaseShift: f32 = 0.639*cos(disc*0.62831853);
            var lunar: f32 = min(0.421-crest,length(stamp+vec2f(phaseShift,0.0))-0.406);
            var halo: f32 = abs(crest-0.57);
            var spoke: f32 = squareWave(azimuth(stamp)*8.0);
            var rosette: f32 = max(crest-0.41,spoke*crest-0.023);
            var stud: f32 = length(vec2f(1.09-abs(stamp.x),v));
            var filigree: f32 = min(abs(crest-0.59),abs(v-0.47*cos(6.28318531*60.0*u)));
            var toothWidth: f32 = min(0.43,108.63*along);
            var cutter: f32 = railCover(tooth-0.128,toothWidth);
            cut = 0.66*cutter*railCover(0.73-edge,across);
            ink = 0.71*railCover(min(line-0.046,0.94-edge),across);
            if (j == 0 || j == 2) {
                cut = mix(cut,0.79,railCover(edge-0.72,across));
                var medal: f32 = min(min(-lunar,stud-0.117),min(filigree,halo)-0.032);
                ink = max(ink,0.91*railCover(medal,smudge));
                if (fract(disc*0.5)<0.1) { ink = max(ink,railCover(rosette,smudge)); }
                ink = max(ink,railCover(0.64-edge,across)*railCover(tooth-0.073,toothWidth));
            }
            var enamel: f32 = 1.0-smoothstep(0.31,1.13,max(along*224.0,across*7.0));
            polishKey = 0.48+0.34*enamel*(noise2(vec2f(224.0*u,7.0*v))-0.5);
            normal = normalize(h.xyz+axis*(0.064*sin(11.0*v)*exp(-sq(8.0*across))+0.118*ink));
            hit = vec4f(vec3f(0.0),h.a);
        }
        // Raised rosettes pivot with the equatorial band. Resolve the
        // bosses separately so that they break its silhouette at grazing angles.
        if (j==0 && scale>0.85) {
            for (var k: i32 = 0; k<4; k++) {
                var a: f32 = 0.851+1.57079633*f32(k);
                var radial: vec3f = tangent*cos(a)+bitangent*sin(a);
                var side: vec3f = cross(axis,radial);
                var mount: vec3f = radial*ring;
                var boss: vec4f = sphereHit(q,rd,mount,0.209);
                if (boss.a>=hit.a) { continue; }
                var st: vec2f = vec2f(dot(boss.xyz,side),dot(boss.xyz,axis));
                var d: f32 = length(st);
                var spoke: f32 = squareWave(azimuth(st)*12.0)*d;
                var lip: f32 = min(abs(d-0.79),abs(d-0.63));
                var flutes: f32 = cos(43.0*d);
                var carving: f32 = (1.0-smoothstep(0.029,0.061,spoke))*smoothstep(0.13,0.31,d);
                ink = max(1.0-smoothstep(0.031,0.069,lip),carving);
                cut = smoothstep(0.21,0.39,d)*0.77*(1.0-ink);
                normal = normalize(boss.xyz+radial*(0.37*flutes+ink));
                polishKey = 0.49+0.29*flutes;
                hit = vec4f(vec3f(0.0),boss.a);
            }
        }
        if (j < 5) {
            var a: f32 = 0.497+i*0.367;
            var pos: vec3f = (tangent*cos(a)+bitangent*sin(a))*ring;
            var planet: vec4f = sphereHit(q,rd,pos,0.137-0.019*i);
            if (planet.a < hit.a) {
                normal = planet.xyz;
                cut = 0.3;
                ink = 0.41;
                polishKey = 0.23+0.72*sq(sin(13.0*planet.y));
                hit = vec4f(vec3f(0.0),planet.a);
            }
        }
    }
    if (dot(normal,normal) > 0.5) {
        var p: vec3f = q+rd*hit.a;
        var facing: vec3f = normalize(-p);
        var lit: f32 = sat(dot(facing,normal));
        var rim: f32 = sq(1.0-sat(-dot(rd,normal)));
        var metal: vec3f = brass(p+vec3f(0.0,-2.11,0.0),normal,rd,0.217+0.567*polishKey);
        metal += gold*(0.013+0.31*lit+0.053*rim)*(0.45+0.68*polishKey);
        hit = vec4f(metal*(1.12-cut)+gold*ink*(0.41+0.691*lit),hit.a);
    }
    return vec4f(hit.rgb,hit.a*scale);
}

fn mobile(eye: vec3f, rd: vec3f, before: vec4f, anchor: vec3f, size: f32, t: f32) -> vec4f {
    var hit: vec4f = orreryHit(eye,rd,before,anchor,size,t);
    var q: vec3f = (eye-anchor)/size;
    var wire: f32 = cylinder(q,rd,0.021).x;
    if (wire > 0.0 && wire*size < hit.a) {
        var p: vec3f = q+rd*wire;
        if (p.y >= -2.31 && (size<0.85 || p.y<1.934)) {
            var joint: f32 = sq(sin(51.0*p.y));
            hit = vec4f(vec3f(0.41,0.18,0.051)*(0.14+0.78*joint),wire*size);
        }
    }
    // Adjacent suspension links use perpendicular planes. The same
    // cap and bore intersections used on the orbits give each link depth.
    if (size>0.85 && abs(q.x*rd.z-q.z*rd.x)<0.074) {
        var d: f32 = -dot(q.xz,rd.xz)/max(0.0001,dot(rd.xz,rd.xz));
        var first: f32 = max(0.0,floor((q.y+d*rd.y-1.963)/0.081)-2.0);
        if (q.y+d*rd.y>1.803) {
            for (var j: i32 = 0; j<6; j++) {
                var index: f32 = first+f32(j);
                var angle: f32 = 0.43+1.57079633*index;
                var axis: vec3f = vec3f(cos(angle),0.0,sin(angle));
                var local: vec3f = q-vec3f(0.0,1.963+index*0.081,0.0);
                var link: vec4f = bandHit(local,rd,axis,0.054,0.011,0.011,hit.a/size);
                if (link.a*size<hit.a && dot(link.xyz,link.xyz)>0.0) {
                    var pos: vec3f = local+link.a*rd;
                    var n: vec3f = normalize(link.xyz+0.31*normalize(pos));
                    var shine: f32 = sq(sat(0.53+0.51*n.y-0.29*n.x));
                    var alloy: vec3f = brass(pos,n,rd,0.71)+vec3f(1.39,0.691,0.161)*shine*(0.31+uniforms.polish);
                    hit = vec4f(vec3f(0.17,0.061,0.011)+alloy/(vec3f(1.0)+0.51*alloy),link.a*size);
                }
            }
        }
    }
    if (abs(q.x*rd.z-q.z*rd.x) < 0.19) {
        for (var k: i32 = 0; k < 10; k++) {
            var signY: f32 = 2.0*step(5.0,f32(k))-1.0;
            var f: f32 = fract(0.2*f32(k));
            if (size>0.85 && signY>0.0 && k>5) { break; }
            var pos: vec3f = vec3f(0.0,signY*(1.81+f*0.65),0.0);
            var h: vec4f = sphereHit(q,rd,pos,0.062+0.058*sq(cos(f*7.91)));
            if (h.a*size < hit.a) {
                hit = vec4f(brass(q+rd*h.a,h.xyz,rd,0.71),h.a*size);
            }
        }
    }
    return hit;
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    let shot = bookView(uv);
    var eye: vec3f = shot[0];
    var rd: vec3f = shot[1];
    if (shot[2].x<0.0) { return vec4f(0.009,0.002,0.001,0.0); }
    var hit: vec4f = steps(eye,rd,archive(eye,rd));
    var anchor: vec3f = vec3f(-0.093,-2.091+0.102*cos(t),0.17);
    hit = mobile(eye,rd,hit,anchor,1.091,t);
    hit = mobile(eye,rd,hit,vec3f(-1.68,-6.84+0.46*sin(t),0.79),0.41,t+1.21);
    hit = mobile(eye,rd,hit,vec3f(0.77,-9.86,1.41),0.36,t+4.71);
    hit = mobile(eye,rd,hit,vec3f(0.0,-16.33,2.62),0.67,t-1.37);
    var p: vec3f = eye+rd*hit.a;
    // Integrate through the air column. Keep gallery lamps visible in the haze.
    var smoke: f32 = 1.0-exp(-0.039*uniforms.veil*hit.a*(0.34+2.31*smoothstep(3.27,18.0,-p.y)));
    var mist: vec3f = vec3f(0.184,0.091,0.071)+vec3f(1.79,0.829,0.264)*smoothstep(7.1,27.0,-p.y);
    var col: vec3f = mix(hit.rgb,mist,smoke);
    var offset: vec3f = anchor-eye;
    var along: f32 = min(hit.a,dot(offset,rd));
    var distanceSun: f32 = length(offset-rd*along);
    col += vec3f(0.547,0.217,0.061)*exp(-1.9*distanceSun)*uniforms.lamps;
    var shafts: f32 = 0.0;
    for (var i: i32 = 0; i < 19; i++) {
        var dist: f32 = (f32(i)+0.5)*min(15.0,hit.a)/19.0;
        var a: vec3f = eye+dist*rd;
        var b: vec2f = vec2f(a.x+0.43*a.y+3.59,a.z+1.46+0.097*a.y);
        if (dot(b,b)>29.0) { continue; }
        var shadow: f32 = noise2(b*vec2f(3.6,0.91)+vec2f(0.0,0.23*sin(t)));
        var u: f32 = b.x+0.813*b.y;
        var curtain: f32 = exp(-sq((u+0.591)*6.31))+0.67*exp(-sq((u-0.43)*5.27));
        var slit: f32 = sq(sq(cos(4.17*u)));
        var ray: f32 = (0.29+sq(shadow))*(0.111+1.219*curtain+0.513*slit)*exp(-0.63*dot(b,b));
        shafts += ray;
    }
    col += vec3f(1.14,0.71,0.381)*shafts*uniforms.veil*min(15.0,hit.a)*0.049;
    return vec4f(col*vec3f(1.039,0.956,1.017),hit.a+shot[2].x);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
