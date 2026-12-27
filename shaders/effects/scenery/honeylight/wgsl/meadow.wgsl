// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    breeze: f32,
    opening: f32,
    sunlight: f32,
    hover: f32,
    flutter: f32,
    pollen: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn hash3(p: vec3i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u) ^ (u32(p.z)*2798796415u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(p: vec2f) -> f32 {
    var q: vec2f = p;
    var a: f32 = 0.52;
    var h: f32 = 0.0;
    for (var i: i32 = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2f(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2f(3.75);
        a *= 0.5;
    }
    return h;
}

fn sat(x: f32) -> f32 {
    return clamp(x,0.0,1.0);
}

fn sq(x: f32) -> f32 {
    return x*x;
}

fn unit(a: f32) -> vec2f {
    return vec2f(cos(a),sin(a));
}

fn ink(d: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(-aa,aa,d);
}

fn glow(r: f32, s: f32) -> f32 {
    return 1.0/(1.0+sq(r/s));
}

fn scaleView() -> f32 {
    return max(1.0/uniforms.resolution.y,1.12/uniforms.resolution.x);
}

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

fn rigDivide(d: f32) -> f32 {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

fn rigEye() -> vec3f {
    if (!rigChanged()) { return vec3f(0.0); }
    var p: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),0.9);
    // Keep the macro lens clear of the crown and swept wings on a dolly through the bloom.
    var corridor: f32 = (1.0-smoothstep(0.445,0.759,abs(p.z-1.037)))*(1.0-smoothstep(0.62,1.26,abs(p.x-0.061)));
    var moss: f32 = (1.0-smoothstep(0.36,0.67,abs(p.z-1.0)))*(1.0-smoothstep(0.35,0.71,abs(p.x+0.82)));
    p.y = max(p.y,max(-0.59+0.82*moss,-0.59+1.25*corridor));
    if (p.y > 1.52) { p.y = 1.52+1.65*(1.0-exp(-(p.y-1.52)/1.65)); }
    return p;
}

fn vistaMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var offset: f32 = length(rigEye())/0.72;
    var turn: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))/0.765367;
    return smoothstep(0.0,1.0,max(offset,turn));
}

fn rigRay(screenPos: vec2f) -> vec3f {
    var right: vec3f = vec3f(1.0,0.0,0.0);
    var up: vec3f = vec3f(0.0,1.0,0.0);
    var forward: vec3f = vec3f(0.0,0.0,1.0);
    var ray: vec3f = rigDirection(vec3f(screenPos*rigFov(),1.0),right,up,forward);
    // When the lens rises to clear the petals, keep its uniforms.focus at the
    // original orbit distance. Rotate the full frame, including roll.
    var raw: vec3f = rigOrigin(vec3f(0.0),right,up,forward,0.9);
    var lift: f32 = max(0.0,rigEye().y-max(raw.y,-0.59));
    if (lift<=0.0) { return ray; }
    var aimed: vec3f = rigDirection(forward,right,up,forward);
    var axis: vec3f = cross(up,aimed);
    var span: f32 = length(axis);
    if (span<0.00001) { return ray; }
    axis /= span;
    var pitch: f32 = lift*span/0.9;
    var cs: f32 = inverseSqrt(1.0+pitch*pitch);
    return ray*cs+cross(axis,ray)*(pitch*cs)+axis*dot(axis,ray)*(1.0-cs);
}

fn rigAtDepth(screenPos: vec2f, distanceZ: f32) -> vec2f {
    if (!rigChanged()) { return screenPos; }
    var eyePos: vec3f = rigEye();
    var dir: vec3f = rigRay(screenPos);
    var travelZ: f32 = (distanceZ*1.0-eyePos.z)/rigDivide(dir.z);
    if (travelZ<=0.0) { return vec2f(8.0); }
    return (eyePos.xy+travelZ*dir.xy)/distanceZ-vec2f(0.0,0.0);
}



fn view(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*scaleView();
}

fn magnification() -> f32 {
    var ratio: f32 = uniforms.resolution.x/uniforms.resolution.y;
    var frame: f32 = min(max(1.12,ratio)/1.76,1.0);
    return frame*(0.92+0.17*uniforms.approach);
}

fn flower() -> vec2f {
    return vec2f(0.39+0.066*(uniforms.breeze-0.5),-0.231+0.017*sin(12.566371*fract(uniforms.time)));
}

fn thorax(t: f32) -> vec2f {
    return flower()+vec2f(-0.575-0.119*uniforms.hover,0.355+0.107*uniforms.hover+0.019*sin(8.0*t));
}

// Ease the camera into the swept envelope of the wings, independent
// of the current beat, so the framing follows the bee without jitter.
fn protect(x: f32, limit: f32) -> f32 {
    return min(x,limit)-0.045*sq(max(0.0,1.0-abs(x-limit)/0.18));
}

fn meadow(pix: vec2f, distanceZ: f32) -> vec2f {
    var t: f32 = 6.2831853*fract(uniforms.time);
    var mag: f32 = magnification();
    var track: vec2f = vec2f(0.149*(uniforms.travel-0.5),0.069*(uniforms.altitude-0.5));
    var anchor: vec2f = thorax(t);
    var lift: f32 = 0.345+0.064*uniforms.flutter-0.102*uniforms.hover+0.013*sin(7.0*t);
    track.x = anchor.x+protect(track.x-anchor.x,0.88/mag-0.548);
    track.y = anchor.y-protect(anchor.y-track.y,0.5/mag-lift);
    return rigAtDepth(view(pix),distanceZ)/mag+track;
}

// A curved stalk is tangent to the opening turn of an Archimedean spiral.
// Test both turns and the tip to keep the contour continuous across the angle wrap.
fn fiddle(base: vec3f, v: vec2f, size: f32, softness: f32, id: f32) -> vec3f {
    var p: vec2f = v/size;
    if (abs(p.x)>2.56 || p.y>1.88) { return base; }
    var s: f32 = min(0.0,p.y);
    var bend: f32 = 1.0+0.47*sin(s*0.9)-0.302*sin(s*1.65);
    var ds: f32 = length(vec2f(p.x-bend,max(0.0,p.y)));
    var a: f32 = atan2(p.y,p.x+1e-8);
    var r: f32 = length(p);
    var turn: f32 = a;
    if (a<0.0) { turn += 6.2831853; }
    var u: f32 = turn;
    if (abs(r-(1.0-0.076*turn))>abs(r-(0.522478-0.076*turn))) { u += 6.2831853; }
    var dr: f32 = r-(1.0-0.076*u);
    var spiral: f32 = abs(dr);
    var x: f32 = p.x-bend;
    var phi: f32 = 8.0*s;
    if (spiral<ds) { x = dr; phi = 8.0*u-0.304*u*u; }
    var core: f32 = length(p-vec2f(0.04495,0.0));
    var dist: f32 = min(min(spiral,ds),core);
    var barb: f32 = 0.5+0.5*sin(phi*3.17+id)*smoothstep(0.29,0.43,r);
    var fuzz: f32 = noise2(p*21.0+vec2f(id));
    var fiber: f32 = noise2(p*6.6);
    var width: f32 = 0.142+0.036*barb+0.093*sq(fuzz)+0.027*fiber;
    var soft: f32 = softness/size;
    var n: f32 = x/width;
    var lit: f32 = -0.548*n;
    if (spiral<ds) { lit = n*sin(a-0.58); }
    var coreK: f32 = smoothstep(0.29,0.448,r);
    dist = mix(core,dist,coreK);
    var outD: f32 = dist-width;
    var mask: f32 = ink(outD,soft);
    lit = mix((p.y-0.5*p.x)/width,lit,coreK);
    var edge: f32 = glow(outD+0.058,0.078+soft*0.26);
    var fern: vec3f = mix(vec3f(0.005,0.009,0.001),vec3f(0.143,0.165,0.011),smoothstep(-0.18,1.0,lit+0.54*fiber));
    fern += vec3f(0.307,0.162,0.013)*edge*(0.29+sq(fuzz)+0.43*fiber)*smoothstep(-0.77,0.91,lit);
    fern += vec3f(0.047,0.022,0.005)*sq(fiber);
    return mix(base,fern,smoothstep(-1.03,-0.19,v.y)*mask*(1.0-smoothstep(1.63,1.88,p.y))*(1.0-smoothstep(2.22,2.56,abs(p.x))));
}

fn thicket(color: vec3f, p: vec2f, t: f32) -> vec3f {
    var q: vec2f = p-vec2f(0.067*(uniforms.travel-0.5),0.061*(uniforms.altitude-0.5));
    var wave: f32 = sin(2.0*t+q.y*5.0);
    q.x += 0.035*(uniforms.breeze-0.5)+wave*0.009;
    var c: vec3f = color;
    var soft: f32 = 0.011+0.012*uniforms.focus;
    if (q.x>0.017) {
        c = fiddle(c,vec2f(0.669-q.x,q.y-0.361),0.109,soft,18.2);
        c = fiddle(c,q-vec2f(0.409,0.343),0.066,soft*0.78,3.4);
        c = fiddle(c,vec2f(0.826-q.x,q.y-0.114),0.15,soft,0.1);
    }
    if (q.x< -0.28) {
        c = fiddle(c,q-vec2f(-0.827,-0.132),0.093,0.006+0.007*uniforms.focus,1.6);
        c = fiddle(c,vec2f(-0.602-q.x,q.y+0.278),0.048,0.007,5.7);
    }
    return c;
}

// Triplanar directional fbm stays smooth at 180 degrees and both poles.
fn fbmDir(d: vec3f, scale: f32, drift: vec2f) -> f32 {
    var w: vec3f = d*d;
    w /= max(0.0001,w.x+w.y+w.z);
    var a: f32 = fbm((d.xy+vec2f(0.19*d.z,-0.13*d.z))*scale+drift+vec2f(11.3,4.7));
    var b: f32 = fbm((d.zy+vec2f(0.17*d.x,0.11*d.x))*scale+drift+vec2f(37.1,19.4));
    var c: f32 = fbm((d.xz+vec2f(-0.15*d.y,0.21*d.y))*scale+drift+vec2f(71.9,53.2));
    return w.z*a+w.x*b+w.y*c;
}

// 3D shell bokeh evaluates a full 2x2x2 lattice neighborhood with jitter in
// [0.25, 0.75] and radius cutoff 0.648 (< 0.75 neighbor floor), so even large
// softly defocused foliage discs never clip at cell walls across 360 degrees.
fn bokehShell(pos: vec3f, cellScale: f32, radiusScale: f32, blurAmt: f32, sunFacing: f32, elev: f32, gapMask: f32, t: f32, layerId: f32) -> vec3f {
    var q: vec3f = pos*cellScale+vec3f(17.3*layerId+4.7,41.7*layerId+11.3,29.1*layerId+6.9);
    var baseCell: vec3f = floor(q-vec3f(0.5));
    var acc: vec3f = vec3f(0.0);
    for (var iz: i32 = 0; iz < 2; iz++) {
        for (var iy: i32 = 0; iy < 2; iy++) {
            for (var ix: i32 = 0; ix < 2; ix++) {
                var cell: vec3f = baseCell+vec3f(f32(ix),f32(iy),f32(iz));
                var h0: f32 = hash3(vec3i(cell));
                if (h0 < 0.24) { continue; }
                var h1: f32 = hash3(vec3i(cell+vec3f(23.0,57.0,91.0)));
                var h2: f32 = hash3(vec3i(cell+vec3f(83.0,17.0,43.0)));
                var jitter: vec3f = vec3f(0.25+0.50*h0,0.25+0.50*h1,0.25+0.50*h2);
                var delta: vec3f = q-cell-jitter;
                var r2: f32 = dot(delta,delta);
                if (r2 > 0.42) { continue; }
                var dist: f32 = sqrt(r2);
                var rad: f32 = radiusScale*(0.13+0.19*h0);
                var soft: f32 = blurAmt+0.042*(1.0-h0);
                var disk: f32 = ink(dist-rad,soft);
                var ring: f32 = glow(dist-rad*0.84,soft*0.42)*ink(dist-rad-0.06,0.06);
                var shimmer: f32 = 0.80+0.20*sin(2.0*t+layerId*1.9+h1*6.2831853);
                var occ: f32 = smoothstep(0.24,0.96,h0);
                var weight: f32 = occ*occ*(0.34*disk+0.055*ring)*shimmer*(0.24+0.76*gapMask);
                var leafOrb: vec3f = mix(vec3f(0.11,0.21,0.036),vec3f(0.54,0.52,0.12),h1);
                var sunOrb: vec3f = mix(vec3f(0.74,0.56,0.16),vec3f(1.26,0.82,0.26),h0);
                var orb: vec3f = mix(leafOrb,sunOrb,sat(h0*0.58+0.48*sunFacing));
                orb = mix(orb,vec3f(0.98,0.90,0.56),0.26*smoothstep(0.06,0.62,elev)*h2);
                acc += orb*weight;
            }
        }
    }
    return acc;
}

// Sparse, variably dense sunlit meadow pollen drifting across canopy openings.
// Uses soft squared halos and natural gap clustering so side/rear views never
// turn into a uniform starfield.
fn meadowPollen(eye: vec3f, dir: vec3f, sunFacing: f32, elev: f32, driftPatch: f32, t: f32) -> vec3f {
    if (uniforms.pollen < 0.002) { return vec3f(0.0); }
    var airBand: f32 = smoothstep(-0.32,0.16,elev);
    var density: f32 = driftPatch*(0.32+0.68*sunFacing)*airBand;
    if (density < 0.04) { return vec3f(0.0); }
    var acc: vec3f = vec3f(0.0);
    var wind: vec3f = vec3f(0.16*sin(t)+0.22*(uniforms.breeze-0.5),0.10*cos(t),0.14*cos(t));
    for (var l: i32 = 0; l < 2; l++) {
        var fl: f32 = f32(l);
        var shellR: f32 = 2.4+1.8*fl;
        var scale: f32 = 2.15+0.75*fl;
        var q: vec3f = (eye*0.32+dir*shellR+wind*(0.55+0.25*fl))*scale+vec3f(53.1*fl+3.3,19.7*fl+7.1,81.3*fl+5.7);
        var baseCell: vec3f = floor(q-vec3f(0.5));
        var dof: f32 = abs(0.45*fl+0.25-uniforms.focus);
        var blur: f32 = 0.042+0.062*dof+0.025*fl;
        var thresh: f32 = 0.87-0.15*density;
        for (var iz: i32 = 0; iz < 2; iz++) {
            for (var iy: i32 = 0; iy < 2; iy++) {
                for (var ix: i32 = 0; ix < 2; ix++) {
                    var cell: vec3f = baseCell+vec3f(f32(ix),f32(iy),f32(iz));
                    var h: f32 = hash3(vec3i(cell+vec3f(131.0,7.0,47.0)));
                    if (h < thresh) { continue; }
                    var h1: f32 = hash3(vec3i(cell+vec3f(19.0,89.0,11.0)));
                    var h2: f32 = hash3(vec3i(cell+vec3f(67.0,31.0,103.0)));
                    var center: vec3f = vec3f(0.26+0.48*h,0.26+0.48*h1,0.26+0.48*h2);
                    center += vec3f(0.04*sin(2.0*t+h1*6.2831853),0.03*cos(t+h2*6.2831853),0.04*sin(t+h*6.2831853));
                    var delta: vec3f = q-cell-center;
                    var r2: f32 = dot(delta,delta);
                    if (r2 > 0.22) { continue; }
                    var d: f32 = sqrt(r2);
                    var mote: f32 = sq(glow(d,blur))*ink(d-0.28,0.09);
                    var glint: f32 = 0.58+0.42*sin(2.0*t+h2*6.2831853);
                    var strength: f32 = smoothstep(thresh,0.99,h)*glint/(0.45+1.15*dof);
                    var tint: vec3f = mix(vec3f(0.48,0.34,0.08),vec3f(1.18,0.78,0.24),sunFacing*0.75+0.25*h1);
                    acc += tint*mote*strength;
                }
            }
        }
    }
    return acc*uniforms.pollen*0.14*(0.48+0.52*uniforms.sunlight)*density;
}

fn drawAuthored(uv: vec2f) -> vec3f {
    var pix: vec2f = uv*uniforms.resolution;
    var p: vec2f = meadow(pix,4.2);
    if (rigChanged()) { p += 0.37*(rigAtDepth(view(pix),4.2)-p); }
    else { p += 0.37*(view(pix)-p); }
    var t: f32 = 6.2831853 * fract(uniforms.time);
    var sunPos: vec2f = vec2f(0.289, 0.589);
    var sun: vec2f = p - sunPos;
    var sunBreak: f32 = fbm(p * vec2f(4.8, 3.4) + 0.23 * unit(t));
    var canopy: f32 = fbm(p * vec2f(2.6, 4.1) - 0.16 * unit(t));
    // Deep warm forest olive-emerald shadow to sunlit golden meadow bokeh.
    var c: vec3f = mix(vec3f(0.008, 0.022, 0.011), vec3f(0.145, 0.218, 0.056), smoothstep(0.14, 0.90, sunBreak + 0.27 * p.y));
    var openingLight: f32 = smoothstep(-0.12, 0.56, p.x + 0.42 * sunBreak);
    c = mix(c, vec3f(0.84, 0.46, 0.105), smoothstep(0.48, 1.22, sunBreak + 0.56 * p.y) * openingLight);
    // Warm sunlit upper-right bokeh meadow foliage and feathery frond silhouettes.
    var frondCoord: f32 = p.x * 7.2 - p.y * 4.6 + 0.28 * sin(p.y * 11.0 + 0.3 * sin(t));
    var frondRibbon: f32 = 0.5 + 0.5 * sin(frondCoord * 3.14159 + 1.4 * canopy);
    var upperCorner: f32 = smoothstep(0.04, 0.54, p.x) * smoothstep(-0.04, 0.46, p.y);
    var frondMask: f32 = smoothstep(0.45, 0.85, frondRibbon) * upperCorner * (0.45 + 0.55 * smoothstep(0.32, 0.78, canopy));
    c = mix(c, vec3f(0.042, 0.088, 0.021) + vec3f(0.38, 0.26, 0.045) * openingLight, 0.42 * frondMask);
    // Diagonal golden sunbeam shafts slanting from upper-right toward the blossom.
    var beamDir: vec2f = normalize(vec2f(-0.74, -0.67));
    var along: f32 = dot(sun, beamDir);
    var across: f32 = dot(sun, vec2f(-beamDir.y, beamDir.x));
    var rays: f32 = 0.5 + 0.5 * sin(across * 16.5 + 1.8 * sunBreak + 0.22 * sin(t));
    rays *= 0.5 + 0.5 * cos(across * 29.0 - 1.1 * canopy);
    var shaft: f32 = smoothstep(-0.15, 0.85, along + 0.35) * exp(-sq(across * 1.95)) * (0.42 + 0.58 * rays);
    c += vec3f(0.30, 0.184, 0.053) * shaft * (0.28 + 0.62 * uniforms.sunlight);
    // Out-of-focus meadow bokeh circles of confusion.
    for (var i: i32 = 0; i < 8; i++) {
        var l: f32 = f32(i);
        var s: f32 = 3.2 + 0.96 * l;
        var q: vec2f = (p - vec2f(uniforms.travel * 0.24, 0.07 * uniforms.altitude) / (1.0 + l)) * s + vec2f(19.3 * l, 63.0 * l);
        q.x += 0.07 * sin(t * 2.0 + l);
        var h: f32 = hashCell(vec2i(floor(q)));
        var d: vec2f = fract(q) - vec2f(0.41 + 0.18 * h, 0.48 + 0.079 * sin(73.0 * h));
        var r: f32 = length(d) - 0.105 - 0.165 * h;
        var soft: f32 = 0.036 + 0.107 * uniforms.focus + 0.04 * (1.0 - h);
        var bokehCol: vec3f = mix(vec3f(0.18, 0.26, 0.055), vec3f(1.18, 0.78, 0.26), h);
        c += bokehCol * sq(sq(h)) * (0.21 * ink(r, soft) + 0.028 * glow(r, soft * 0.55) * ink(r - 0.089, 0.053)) * (0.76 + 0.24 * sin(3.0 * t + l)) * ink(max(abs(d.x), abs(d.y)) - 0.38, 0.025);
    }
    c *= (0.40 + 0.48 * openingLight) * 0.72 + 0.25 * smoothstep(-0.4, 0.33, p.y + 0.32 * sunBreak);
    c *= vec3f(0.412,0.375,0.25);
    c = thicket(c,p,t);
    var angle: f32 = atan2(sun.x,-sun.y+1e-7);
    var slit: vec2f = vec2f(sin(angle)*18.0+0.21*sin(2.0*t),cos(angle)*21.0);
    var beam: f32 = noise2(slit)+0.52*noise2(4.17*slit)+0.22*noise2(7.63*slit);
    var penumbra: f32 = glow(length(sun),0.187);
    var flares: f32 = penumbra*sq(smoothstep(0.15,1.48,beam))*glow(sin(0.5*(angle+0.26)),0.33)*smoothstep(0.0,0.12,length(sun));
    c += vec3f(1.22,0.538,0.132)*(0.324+uniforms.sunlight)*(0.526*penumbra+0.51*flares);
    c += vec3f(1.831,1.132,0.518)*glow(length(sun),0.058)*(0.48+uniforms.sunlight);
    return c;
}

fn drawVista(uv: vec2f) -> vec3f {
    var pix: vec2f = uv*uniforms.resolution;
    var eye: vec3f = rigEye();
    var dir: vec3f = normalize(rigRay(view(pix)));
    var t: f32 = 6.2831853*fract(uniforms.time);
    var breezeShift: vec2f = 0.19*unit(t)+vec2f(0.14*(uniforms.breeze-0.5),0.0);

    var sunDir: vec3f = normalize(vec3f(0.289,0.589,1.0));
    var sunRight: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),sunDir));
    var sunUp: vec3f = cross(sunDir,sunRight);
    var sunCos: f32 = dot(dir,sunDir);
    var sunFacing: f32 = smoothstep(-0.55,0.88,sunCos);
    var fwdSun: f32 = smoothstep(-0.08,0.36,sunCos);
    var elev: f32 = dir.y;

    // Multi-scale seamless 360-degree canopy openings, shadow pockets, and tall meadow stalks.
    var macroMass: f32 = fbmDir(dir,1.95,breezeShift*0.45);
    var canopy: f32 = fbmDir(dir,3.5,-0.15*unit(t)+vec2f(5.1,2.3));
    var stalkDir: vec3f = normalize(vec3f(dir.x*1.65,dir.y*0.52,dir.z*1.65));
    var stalkMass: f32 = fbmDir(stalkDir,4.4,0.12*unit(t)+vec2f(21.4,9.8));

    // Undulating treeline separates deep shadowed undergrowth from backlit canopy gaps.
    var treeLine: f32 = 0.04+0.34*(macroMass-0.46)+0.16*(canopy-0.5);
    var aboveTree: f32 = smoothstep(treeLine-0.26,treeLine+0.26,elev);
    var canopyGap: f32 = smoothstep(0.32,0.84,macroMass*0.62+canopy*0.38+0.26*sunFacing+0.18*elev);
    var shadowMass: f32 = smoothstep(0.24,0.74,1.0-macroMass*0.58-stalkMass*0.42);

    // Rich chiaroscuro base: deep forest emerald shadow masses vs warm golden-olive breaks.
    var deepShadow: vec3f = vec3f(0.004,0.012,0.005);
    var oliveMid: vec3f = vec3f(0.115,0.182,0.036);
    var litChartreuse: vec3f = vec3f(0.36,0.34,0.072);
    var c: vec3f = mix(deepShadow,oliveMid,smoothstep(0.20,0.84,canopy*0.68+macroMass*0.32+0.24*elev));
    c = mix(c,litChartreuse,canopyGap*(0.36+0.44*aboveTree)*(0.52+0.48*sunFacing));

    // Backlit sunlit sky breaks above the undulating treeline, strongest in the warm directional opening.
    var sunClearing: f32 = smoothstep(0.42,0.92,sunCos);
    var skyBreakCol: vec3f = mix(vec3f(0.30,0.35,0.11),vec3f(0.96,0.57,0.15),sat(sunFacing*0.78+0.32*sunClearing));
    var skyOpen: f32 = aboveTree*smoothstep(0.34,0.88,canopyGap+0.26*sunFacing);
    c = mix(c,skyBreakCol,skyOpen*(0.38+0.56*sunFacing));

    // Organic domain-warped dappled canopy boughs overhead (zero striping in up/zenith).
    var upperBand: f32 = smoothstep(0.06,0.58,elev);
    var leafCluster: f32 = fbmDir(dir+0.18*vec3f(canopy-0.5,0.0,macroMass-0.5),5.2,0.14*unit(t)+vec2f(31.7,14.2));
    var canopyDapple: f32 = smoothstep(0.32,0.80,leafCluster*0.65+canopy*0.35);
    var boughMask: f32 = canopyDapple*upperBand*(1.0-0.68*sunClearing)*(0.42+0.58*smoothstep(0.22,0.78,1.0-macroMass));
    var boughCol: vec3f = mix(vec3f(0.010,0.028,0.006),vec3f(0.30,0.25,0.046),sunFacing*(0.30+0.70*canopy));
    c = mix(c,boughCol,0.58*boughMask);

    // Defocused dark-and-lit vertical meadow stalk banks around the undulating horizon.
    var hElev: f32 = elev-0.18*(macroMass-0.5);
    var hedgeBand: f32 = smoothstep(-0.46,-0.04,hElev)*(1.0-smoothstep(0.08,0.48,hElev));
    var stalkRib: f32 = smoothstep(0.34,0.82,stalkMass*0.72+canopy*0.28);
    var stalkDark: vec3f = vec3f(0.006,0.016,0.005);
    var stalkLit: vec3f = mix(vec3f(0.14,0.19,0.028),vec3f(0.42,0.31,0.056),sunFacing);
    var hedgeCol: vec3f = mix(stalkDark,stalkLit,stalkRib*(0.42+0.58*canopyGap));
    c = mix(c,hedgeCol,0.58*hedgeBand*(0.45+0.55*shadowMass));

    // Soft defocused warm meadow floor beneath the horizon (smooth C-inf softplus, zero horizon seam).
    var floorMask: f32 = 1.0-smoothstep(-0.36,0.06,hElev);
    if (floorMask > 0.0) {
        var downEff: f32 = 0.5*(-elev+sqrt(elev*elev+0.04));
        var groundT: f32 = (eye.y+1.18)/(downEff+0.12);
        var gp: vec2f = eye.xz+dir.xz*groundT;
        var turf: f32 = fbm(gp*0.58+vec2f(9.4,3.1));
        var dapple: f32 = smoothstep(0.42,0.84,fbm(gp*1.35+0.14*unit(t)));
        var floorCol: vec3f = mix(vec3f(0.007,0.018,0.006),vec3f(0.105,0.152,0.028),turf);
        floorCol += vec3f(0.26,0.17,0.032)*dapple*(0.28+0.52*uniforms.sunlight)*(0.45+0.55*sunFacing);
        c = mix(c,floorCol,floorMask*0.78);
    }

    // Diagonal golden sunbeam shafts radiating cleanly from the real 3D sun direction.
    var sunTan: vec2f = vec2f(dot(dir,sunRight),dot(dir,sunUp));
    var sunDist: f32 = length(dir-sunDir);
    var beamDir: vec2f = normalize(vec2f(-0.74,-0.67));
    var along: f32 = dot(sunTan,beamDir);
    var across: f32 = dot(sunTan,vec2f(-beamDir.y,beamDir.x));
    var rays: f32 = 0.5+0.5*sin(across*16.5+1.8*canopy+0.22*sin(t));
    rays *= 0.5+0.5*cos(across*29.0-1.1*macroMass);
    var shaft: f32 = smoothstep(-0.04,0.72,along+0.14)*exp(-sq(across*1.85))*(0.42+0.58*rays)*fwdSun;
    c += vec3f(0.30,0.184,0.053)*shaft*(0.28+0.62*uniforms.sunlight);

    // Large, softly defocused multi-scale foliage bokeh clustered in sunlit openings.
    var blurAmt: f32 = 0.052+0.088*uniforms.focus;
    var bokehVis: f32 = 0.20+0.80*smoothstep(-0.82,-0.16,elev);
    var bokehGap: f32 = sat(0.22+0.78*canopyGap)*(0.55+0.45*(1.0-shadowMass));
    var camDrift: vec3f = eye*0.18-vec3f(0.08*(uniforms.travel-0.5),0.04*(uniforms.altitude-0.5),0.0);
    var windDrift: vec3f = vec3f(0.07*sin(2.0*t),0.03*cos(t),0.07*cos(2.0*t));
    // Giant dreamy out-of-focus canopy bokeh discs.
    var bokehAcc: vec3f = bokehShell(camDrift*0.9+dir*2.05+windDrift,1.15,1.22,blurAmt*1.42,sunFacing,elev,bokehGap,t,0.0)*1.15;
    // Medium luminous foliage-gap bokeh circles with soft optical rim.
    bokehAcc += bokehShell(camDrift*0.6+dir*3.55-windDrift*0.7,1.48,1.02,blurAmt*1.02,sunFacing,elev,bokehGap,t,1.0)*1.05;
    // Deeper meadow sparkle bokeh spheres.
    bokehAcc += bokehShell(camDrift*0.35+dir*5.6+windDrift*0.5,1.32,0.86,blurAmt*1.18,sunFacing,elev,bokehGap,t,2.0)*0.82;
    // Distant cream-white & golden chamomile blossom bokeh melting into the wildflower horizon.
    if (hedgeBand > 0.01) {
        var bloomBokeh: vec3f = bokehShell(camDrift*0.45+dir*4.4,1.85,0.88,blurAmt*1.25,sunFacing,elev,0.45+0.55*canopyGap,t,3.0);
        bokehAcc += bloomBokeh*vec3f(0.76,0.68,0.42)*hedgeBand*0.72;
    }
    c += bokehAcc*bokehVis;

    // Gentle chiaroscuro contrast preserves dark foliage masses while keeping side bokeh luminous.
    var contrast: f32 = (0.46+0.42*sunFacing)*0.74+0.26*smoothstep(-0.38,0.42,elev+0.34*canopyGap);
    c *= contrast*(0.72+0.34*canopyGap);
    c *= vec3f(0.425,0.385,0.252);

    // Anchor the distant fern fiddleheads on a real forward meadow plane so they
    // move with parallax and fade smoothly away outside the forward clearing.
    if (dir.z > 0.28) {
        var tFern: f32 = (3.6-eye.z)/dir.z;
        if (tFern > 0.4) {
            var pf: vec2f = (eye.xy+dir.xy*tFern)/3.6;
            var fernWeight: f32 = smoothstep(0.28,0.58,dir.z)*smoothstep(0.4,1.2,tFern)*(1.0-smoothstep(0.55,0.95,abs(elev)));
            var withFerns: vec3f = thicket(c,pf,t);
            c = mix(c,withFerns,fernWeight);
        }
    }

    // Sparse sunlit pollen clouds drifting with natural varying density.
    var driftPatch: f32 = smoothstep(0.30,0.84,canopyGap*0.65+canopy*0.35);
    c += meadowPollen(eye,dir,sunFacing,elev,driftPatch,t);

    // True 3D sun penumbra, directional corona flares, and golden solar core (forward hemisphere only).
    if (fwdSun > 0.001) {
        var angle: f32 = atan2(sunTan.x,-sunTan.y+1e-7);
        var slit: vec2f = vec2f(sin(angle)*18.0+0.21*sin(2.0*t),cos(angle)*21.0);
        var beam: f32 = noise2(slit)+0.52*noise2(4.17*slit)+0.22*noise2(7.63*slit);
        var penumbra: f32 = glow(sunDist,0.21)*fwdSun;
        var flares: f32 = penumbra*sq(smoothstep(0.15,1.48,beam))*glow(sin(0.5*(angle+0.26)),0.33)*smoothstep(0.0,0.12,sunDist);
        c += vec3f(1.22,0.538,0.132)*(0.324+uniforms.sunlight)*(0.526*penumbra+0.51*flares);
        c += vec3f(1.831,1.132,0.518)*glow(sunDist,0.064)*(0.48+uniforms.sunlight)*fwdSun;
    }
    return c;
}

fn draw(uv: vec2f) -> vec4f {
    if (!rigChanged()) { return vec4f(drawAuthored(uv),1.0); }
    var dirZ: f32 = normalize(rigRay(view(uv*uniforms.resolution))).z;
    var blend: f32 = max(max(vistaMotion(),smoothstep(1.05,1.35,rigFov())),1.0-smoothstep(0.24,0.52,dirZ));
    if (blend >= 1.0) { return vec4f(drawVista(uv),1.0); }
    var authored: vec3f = drawAuthored(uv);
    if (blend <= 0.0) { return vec4f(authored,1.0); }
    return vec4f(mix(authored,drawVista(uv),blend),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
