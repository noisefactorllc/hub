// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    pulse: f32,
    tide: f32,
    radiance: f32,
    sunlight: f32,
    coral: f32,
    particles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var waterTex: texture_2d<f32>;
@group(0) @binding(2) var foldTex: texture_2d<f32>;
@group(0) @binding(3) var gatherTex: texture_2d<f32>;
@group(0) @binding(4) var strandTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    return vec2f(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}


fn square(a: f32) -> f32 {
    return a*a;
}

@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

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
    return rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.8);
}

fn rigRay(screenPos: vec2f) -> vec3f {
    return rigDirection(vec3f(screenPos * rigFov() + vec2f(0.0,0.081),0.519),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// Rotate about each swimmer's animated world center. At the authored eye
// the frame is exactly the original one, including its off-axis perspective.
// Signed depths place the return current on the opposite side of the reef.
fn swimmerCenter(center: vec2f, depth: f32) -> vec3f {
    return vec3f(center.x*depth,(center.y+0.081)*abs(depth),0.519*depth);
}

fn swimmerTurn(depth: f32) -> f32 {
    return smoothstep(0.0,0.519*abs(depth),length(rigEye()));
}

fn swimmerAxis(center: vec2f, depth: f32) -> vec3f {
    if (!rigChanged()) { return vec3f(0.0,0.0,sign(depth)); }
    var delta: vec3f = swimmerCenter(center,depth)-rigEye();
    var axis: vec3f = vec3f(delta.xy*swimmerTurn(depth),delta.z);
    if (dot(axis,axis)<0.00000001) { return vec3f(0.0,0.0,sign(depth)); }
    return normalize(axis);
}

// XY are local coordinates in the original projection, Z the positive
// parameter of the unnormalized ray, W the change in pixel footprint.
fn swimmerView(screen: vec2f, center: vec2f, depth: f32) -> vec4f {
    if (!rigChanged() && depth>0.0) { return vec4f(screen-center,depth,1.0); }
    var delta: vec3f = swimmerCenter(center,depth)-rigEye();
    var ray: vec3f = rigRay(screen);
    var axis: vec3f = swimmerAxis(center,depth);
    var den: f32 = dot(ray,axis);
    if (den<=0.00001) { return vec4f(0.0); }
    var hit: f32 = dot(delta,axis)/den;
    if (hit<=0.00001) { return vec4f(0.0); }
    var right: vec3f = vec3f(axis.z,0.0,-axis.x);
    if (dot(right,right)<0.00000001) { right = vec3f(sign(depth),0.0,0.0); }
    right = normalize(right);
    var up: vec3f = cross(axis,right);
    var offset: vec3f = hit*ray-delta;
    var local: vec2f = vec2f(dot(offset,right),dot(offset,up))/abs(depth);
    var footprint: f32 = hit/abs(depth)*max(1.0,0.519/den);
    return vec4f(local,hit,footprint);
}

fn centered(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)/uniforms.resolution.y*max(1.0,1.16*uniforms.resolution.y/uniforms.resolution.x);
}

fn eyeShift() -> vec2f {
    return vec2f(1.65*(uniforms.travel-0.5),0.58*(uniforms.altitude-0.5));
}

fn waterAt(uv: vec2f) -> vec3f {
    var size: vec2i = vec2i(textureDimensions(waterTex,0));
    var p: vec2f = uv*vec2f(size)-vec2f(0.5);
    var index: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var c: vec3f = vec3f(0.0);
    for (var y: i32 = 0; y<2; y++) {
        for (var x: i32 = 0; x<2; x++) {
            var w: vec2f = vec2f(1.0)-abs(f-vec2f(f32(x),f32(y)));
            c += w.x*w.y*textureLoad(waterTex,clamp(index+vec2i(x,y),vec2i(0),size-vec2i(1)),0).rgb;
        }
    }
    return c;
}

fn inclination(t: f32) -> f32 {
    return -0.371-0.151*cos(t+0.471)+0.107*sin(2.0*t);
}
// Intersect a tilted, fluted ellipsoid twice. Back and front membranes
// sandwich the oral arms. Their scalloped margins move with the pulse.
fn membrane(p: vec2f, t: f32, side: f32, aa: f32, flex: f32, bearing: f32) -> vec4f {
    var height: f32 = 0.73+0.22*flex;
    var local: vec2f = p/vec2f(1.0,height);
    var edge: f32 = length(local);
    if (edge>1.019+aa) { return vec4f(0.0); }
    var angle: f32 = atan2(local.y,local.x+0.000001);
    var ripple: f32 = 0.008*sin(14.0*angle+t)+0.004*sin(27.0*angle-2.0*t);
    edge += ripple;
    if (edge > 1.0+aa) { return vec4f(0.0); }
    var z: f32 = side*sqrt(max(0.0,1.0-edge*edge));
    var pitch: f32 = inclination(t);
    var h: f32 = local.y+pitch*z;
    var az: f32 = atan2(local.x,z-local.y*pitch+0.000001)+bearing;
    var a: f32 = 12.0*az+0.96*sin(3.0*h+2.0*t)+0.64*sin(az*4.0+h*5.0);
    var ruffle: f32 = 0.041*sin(2.0*a)+0.013*sin(a*4.0+t);
    h += ruffle*(1.0-smoothstep(0.0,0.26,h));
    if (h < -aa) {
        if (aa>0.021 || h< -0.18 || side<0.0) { return vec4f(0.0); }
        // Fine marginal filaments hang from the moving scallops. Light
        // travels out to the terminal bulbs with the bell contraction.
        var strand: f32 = 3.0*a+6.0*h*sin(3.0*t+2.0*az)+0.22*sin(35.0*h+3.0*az-t);
        var distanceX: f32 = abs(sin(strand));
        var span: f32 = 0.057+0.076*square(cos(az*9.0+0.7*sin(t)));
        var distanceY: f32 = abs(h+span);
        var tip: f32 = exp(-75.0*distanceY-5.0*distanceX);
        var filament: f32 = exp(-5.5*distanceX)*smoothstep(-aa,aa,h+span);
        var fire: f32 = square(square(0.5+0.5*cos(3.0*az+5.0*t-8.0*h)));
        var visibility: f32 = smoothstep(aa,aa*3.0,-h)*(1.0-smoothstep(0.009,0.021,aa));
        visibility *= (1.0-smoothstep(1.0-3.0*aa,1.0,edge))*smoothstep(-0.18,-0.14,h);
        var ink: vec3f = mix(vec3f(1.92,0.62,0.20),vec3f(0.33,0.98,1.48),smoothstep(-0.41,0.64,local.x));
        var intensity: f32 = (0.68*filament+1.3*tip)*(0.28+1.7*fire);
        return vec4f(ink*(0.73+uniforms.radiance),min(0.33,intensity*visibility));
    }
    var cover: f32 = smoothstep(-aa,aa,h)*(1.0-smoothstep(1.0-aa,1.0+aa,edge));
    var rim: f32 = exp(-37.0*abs(h));
    var lip: f32 = exp(-abs(h-0.067)*90.0);
    var crest: f32 = exp(-35.0*abs(1.0-edge));
    var ribs: f32 = 0.5+0.5*cos(a);
    var radial: f32 = max(0.0,1.0-h*h);
    // Limit fine pattern frequencies where the meridians converge.
    var resolved: f32 = smoothstep(2.3*aa,12.0*aa,abs(z)*radial);
    var vein: f32 = exp(-14.0*abs(sin(a*0.5)))*radial;
    var hairs: f32 = square(0.5+0.5*cos(a*4.0+1.4*sin(14.0*h+az*4.0)))*radial;
    var nodes: f32 = square(0.5+0.5*cos(107.0*h+5.0*sin(a)+3.0*t));
    var signal: f32 = square(square(0.5+0.5*cos(10.0*h+4.0*t+az*2.0)));
    var s: f32 = noise2(24.0*p+vec2f(z*2.0,sin(t)));
    var amber: vec3f = vec3f(1.6,0.22,0.056);
    var pearl: vec3f = vec3f(1.12,0.77,0.42);
    var blue: vec3f = vec3f(0.063,0.44,0.92);
    var col: vec3f = vec3f(0.024,0.009,0.078)+vec3f(0.28,0.019,0.099)*ribs*(0.33+s);
    col += amber*(0.2+0.9*s)*square(ribs)*(0.13+0.53*signal);
    col += pearl*vein*(0.4+1.9*signal+2.8*nodes*resolved);
    col += blue*hairs*resolved*(0.055+0.3*signal+0.18*nodes);
    col += mix(amber,pearl,ribs)*(rim*(1.1+4.3*s*s)+0.75*lip);
    col += (0.42+0.72*sin(angle)*sin(angle))*crest*(0.92*pearl+blue);
    // Bioluminescent pores sit on the moving radial tissue.
    var pore: vec2f = vec2f(a*1.27323954,h*19.1+0.77*sin(a*2.0));
    var id: vec2f = floor(pore);
    id.x -= 96.0*floor(id.x/96.0);
    var spot: vec2f = fract(pore)-vec2f(0.5)-0.57*(vec2f(hashCell(vec2i(id)),hashCell(vec2i(id+vec2f(35.0,1.0))))-vec2f(0.5));
    var grain: f32 = (1.0-smoothstep(0.036,0.24,length(spot)))*hashCell(vec2i(id+vec2f(19.0,23.0)));
    col += mix(blue,pearl,ribs)*(0.41+2.2*signal)*grain*radial*resolved;
    // Branching radial canals. A travelling contraction catches the
    // combs of hair on either side of the luminous vessel.
    if (aa<0.022 && side>0.0) {
        var detail: f32 = 1.0-smoothstep(0.009,0.022,aa);
        var wave: f32 = 12.0*h+5.0*t+0.72*cos(az*3.0+2.0*t);
        var excitation: f32 = square(square(square(0.5+0.5*cos(wave))));
        var q: f32 = sin(0.5*a);
        var arc: f32 = 74.0*h+2.4*sin(a)+0.82*sin(20.0*h+az*4.0)+2.0*t;
        var split: f32 = 0.15+0.35*square(0.5+0.5*cos(arc));
        var duct: f32 = abs(abs(q)-split);
        var tracer: f32 = exp(-19.0*duct)*radial;
        var arclets: f32 = square(square(0.5+0.5*cos(arc*2.0-3.8*abs(q))));
        var comb: f32 = arclets*exp(-4.2*abs(q))*radial;
        var opal: vec3f = mix(vec3f(0.042,0.69,1.2),vec3f(1.44,0.38,0.112),ribs*ribs);
        col += detail*resolved*opal*(0.16*tracer+0.33*comb)*(0.26+5.1*excitation);
        col += detail*vec3f(0.43,0.97,1.35)*excitation*(0.12*radial+0.78*grain+0.47*vein);
        // Fold reflected surface light over the bell. Sample the actual
        // caustic field so moving beams and highlights agree.
        var normal: vec3f = normalize(vec3f(local.x+0.058*sin(a)*radial,local.y/height+0.021*sin(arc),z));
        var reflection: vec2f = vec2f(0.5)+normal.xy*normal.z*vec2f(0.82,0.99);
        var light: vec3f = waterAt(reflection);
        var fresnel: f32 = square(1.0-normal.z);
        col += detail*light*(0.15+1.05*fresnel)*(0.28+0.72*ribs);

        // A curved canal forks as it approaches the skirt. Light races
        // outward along the paired branches and pools in the end bulbs.
        var lobe: f32 = abs(q);
        var fork: f32 = 0.16+0.66*square(1.0-smoothstep(0.06,0.81,h));
        var branch: f32 = abs(lobe-fork);
        var filterWidth: f32 = 0.036+4.4*aa/max(0.18,abs(z));
        var edgeLight: f32 = exp(-branch/filterWidth)*(0.053/filterWidth);
        var bulb: f32 = exp(-490.0*square(h-0.121)-95.0*branch*branch);
        var spark: f32 = square(square(0.5+0.5*cos(13.0*h+5.0*t+sin(az*5.0))));
        var trace: vec3f = mix(vec3f(0.04,0.83,1.12),vec3f(1.15,0.47,0.12),ribs);
        col += trace*detail*resolved*radial*(0.52*edgeLight+1.08*bulb)*(0.34+2.86*spark);

        // The optical path through a thin film changes across each fold.
        // Slide the grazing reflection as the camera crosses the jelly.
        var film: f32 = 14.0*normal.z+2.8*ribs+1.8*s+0.66*sin(t+az)+2.6*uniforms.travel;
        var iridescence: vec3f = vec3f(0.44,0.38,0.56)+vec3f(0.34,0.34,0.41)*cos(vec3f(0.0,2.094,4.189)+vec3f(film));
        var fringe: f32 = exp(-49.0*square(normal.z-0.32));
        var reflected: f32 = smoothstep(0.05,0.65,local.y+0.23*local.x);
        col += detail*iridescence*(0.09+0.91*reflected)*(0.095+0.67*fringe)*(0.52+uniforms.sunlight);
        col += vec3f(0.21,1.0,1.12)*detail*(0.14+signal)*lip*(0.49+1.5*ribs);
        col *= 0.74+0.26*smoothstep(0.0,0.71,ribs+0.58*crest);
    }
    var sheen: f32 = exp(-25.0*square(local.x-0.39)-51.0*square(local.y-0.72));
    col += vec3f(0.37,0.9,1.1)*sheen*(0.75+1.6*ribs);
    col += vec3f(0.60,0.15,0.042)*exp(-4.5*dot(local,local));
    // Thickness rises toward a tangential view. Warm light leaks
    // through the thinner vault between the darker meridional ribs.
    var path: f32 = 0.126/max(0.139,abs(z));
    var silk: f32 = 0.51+0.49*cos(3.0*a+0.431*sin(17.0*h-3.0*t));
    var channel: f32 = exp(-14.11*abs(sin(a)))*radial;
    var curve: f32 = 0.313+0.079*sin(2.0*a+0.461*cos(t));
    var torus: f32 = exp(-39.51*square(h-curve));
    var fire: f32 = 0.511+0.489*cos(11.31*h+4.0*t+0.237*cos(2.0*a));
    var incidence: f32 = clamp(0.42+0.547*local.y+0.121*local.x,0.0,1.0);
    var extinction: vec3f = exp(-vec3f(0.79,3.671,7.713)*path);
    var amberBody: vec3f = vec3f(3.311,1.437,0.097)*extinction;
    amberBody *= (0.161+1.371*incidence)*(0.741+0.37*silk+0.071*s);
    amberBody += vec3f(0.713,0.181,0.039)*torus*(0.431+0.57*fire);
    amberBody *= 1.0-(0.81*channel+0.173*vein)*resolved;
    col = mix(col,amberBody,0.221*radial+0.661);
    col += vec3f(1.0,0.34,0.093)*rim*resolved;
    var cords: f32 = exp(-9.71*abs(sin(0.5*a+0.031*sin(3.0*a))))*resolved;
    var foldShade: f32 = 0.48+0.521*smoothstep(0.071,0.377,h+0.061*cos(2.0*a));
    var rimBand: f32 = exp(-213.71*square(h-0.111+0.036*cos(a)));
    col *= vec3f(1.0,1.0,0.63)*foldShade*(1.0-0.951*cords)*(1.0-0.941*rimBand);
    col += vec3f(0.621,0.113,0.017)*cords*fire;
    col += vec3f(0.137,0.711,1.411)*crest*(0.49+0.67*signal);
    // The lit lower lip frames the darker ring muscle. Narrow vessels
    // subdivide the translucent tissue between the larger radial canals.
    var caul: f32 = sin(5.0 * a + 0.91 * sin(1.7 * h + 3.0 * t + az));
    var tendons: f32 = exp(-7.11 * abs(caul)) * resolved * radial;
    var foot: f32 = smoothstep(0.077, 0.127, h) * (1.0 - smoothstep(0.291, 0.411, h));
    var core: f32 = exp(-51.0 * square(h - 0.287 + 0.021 * sin(2.0 * a)));
    col *= vec3f(1.0, 0.74, 0.34) + vec3f(0.0, 0.26, 0.62) * smoothstep(0.0, 0.42, h);
    col *= 1.0 - tendons * (0.47 + 0.47 * foot);
    var muscle: f32 = smoothstep(0.011, 0.099, h) * (1.0 - smoothstep(0.185, 0.345, h));
    var mahogany: vec3f = vec3f(0.251, 0.037, 0.009) * (0.65 + 0.55 * silk);
    col = mix(col, col * 0.073 + mahogany, muscle * 0.98);
    col += vec3f(1.361, 0.47, 0.039) * core * (0.48 + 0.52 * signal) * (1.0 - 0.82 * cords);
    col += vec3f(0.54, 0.84, 1.05) * smoothstep(0.38, 0.92, h) * (0.14 + 0.62 * s) * (0.35 + 0.65 * rim);
    var cold: f32 = smoothstep(-0.46, 1.0, local.x + 0.24 * local.y);
    col = mix(col, col.bgr * vec3f(0.46, 1.55, 1.0), 0.075 * cold * cold);
    // Caustic rim at grazing incidence. The coronal ring absorbs
    // short wavelengths before the front wall transmits the arms.
    var coronet: f32 = muscle*(0.69+0.31*tendons);
    col *= vec3f(1.0,0.89,0.63)-vec3f(0.27,0.57,0.53)*coronet;
    col *= 1.0-0.63*cords*foot;
    col += vec3f(0.61,1.17,1.43)*rim*(0.41+0.43*signal);
    var glassAlpha: f32 = 0.393 + 0.447 * muscle + 0.18 * ribs + 0.36 * rim + 0.24 * crest;
    if (side < 0.0) {
        col *= vec3f(1.24, 0.82, 0.44) * (0.48 + 0.62 * radial);
        glassAlpha *= 0.82;
    }
    return vec4f(col * (0.58 + uniforms.radiance), cover * min(glassAlpha, 0.88));
}

// Intersect scalloped cross-sections. Weight the dye by optical path
// through each fold and let the nearest lip reflect the key light.
fn oralArm(p: vec2f, aa: f32, t: f32) -> vec4f {
    var row: i32 = i32(floor(p.y / 0.054 + 0.5)) + 3;
    var nearest: vec4f = vec4f(0.0, 0.0, -5.0, 0.0);
    var depth: f32 = 0.0;
    var meanN: vec3f = vec3f(0.0);
    var heightMix: f32 = 0.0;
    var layer: f32 = 0.0;
    var pigment: vec3f = vec3f(0.0);
    var rim: f32 = 0.0;
    var meanZ: f32 = 0.0;
    var col: i32 = i32(floor(p.x * 32.0)) + 32;
    for (var i: i32 = 0; i < 7; i++) {
        var mask: u32 = u32(textureLoad(gatherTex, vec2i(i * 64 + col, row), 0).x);
        for (var j: i32 = 0; j < 21; j++) {
            if (mask == 0u) { break; }
            var bit: u32 = mask & (0u - mask);
            var index: i32 = i32(bitcast<u32>(f32(bit)) >> 23u) - 127;
            mask = mask & (mask - 1u);
            var y: i32 = clamp(row + index / 3 - 3, 0, 51);
            var f: i32 = index % 3;
            var center: vec4f = textureLoad(foldTex, vec2i(i * 3 + f, y), 0);
            var delta: vec2f = p - center.xy;
            var r: f32 = center.w;
            if (r < 0.0001 || dot(delta, delta) > square(r + aa)) { continue; }
            var s: f32 = length(delta);
                    var ang: f32 = atan2(delta.y, delta.x + 0.000001);
            var ruffle: f32 = 1.0 - 0.24 * smoothstep(0.0, 0.61 * r, s) * (0.5 + 0.5 * cos(5.0 * ang + f32(i + f) * 2.1 + 2.0 * t));
            var rEff: f32 = r * ruffle;
            if (s > rEff + aa) { continue; }
            var cover: f32 = 1.0 - smoothstep(rEff - aa, rEff + aa, s);
            var halfZ: f32 = sqrt(max(0.0, rEff * rEff - s * s));
            var z: f32 = center.z + halfZ;
            depth += 2.49 * cover * halfZ;
            var k: f32 = exp(6.4 * z) * cover * halfZ;
            meanN += vec3f(delta, halfZ) * (k / max(0.0001, rEff));
            heightMix += k;
            meanZ += z * k;
            var dye: f32 = f32(i) + 0.73 * f32(f);
            pigment += vec3f(cos(19.1 * p.y + 2.311 * dye - 3.0 * t), sin(dye + 3.17 * p.y), cos(14.33 * p.y - 5.0 * t + 1.73 * dye)) * k;
            if (z > nearest.z) {
                nearest = vec4f(delta, z, rEff);
                layer = halfZ;
                rim = cover;
            }
        }
    }
    if (nearest.w < 0.00001) { return vec4f(0.0); }
    pigment /= max(heightMix, 0.00001);
    meanZ /= max(0.00001, heightMix);
    var normal: vec3f = mix(vec3f(nearest.xy, layer) / nearest.w, meanN / max(0.00001, heightMix), 0.65);
    normal = normalize(normal + vec3f(0.0, 0.0, 0.0001));
    var q: vec2f = p * vec2f(26.97, 21.71) + vec2f(meanZ * 6.47, 1.71 * sin(t));
    var fleck: f32 = noise2(q * 1.79);
    var cell: f32 = noise2(q + vec2f(fleck * 1.71));
    var bend: f32 = 0.74 + 0.26 * pigment.x;
    var front: f32 = clamp(0.58 + 0.42 * dot(normal, vec3f(0.613, -0.591, 0.431)), 0.0, 1.0);
    var thin: f32 = exp(-2.45 * depth);
    var lobe: f32 = square(1.0 - normal.z);
    var flash: f32 = square(square(0.5 + 0.5 * pigment.z));
    var amberHeart: vec3f = mix(vec3f(0.88, 0.34, 0.075), vec3f(1.38, 0.54, 0.16), thin);
    var laceEdge: vec3f = mix(vec3f(0.74, 0.86, 1.24), vec3f(1.12, 0.96, 1.32), 0.5 + 0.5 * pigment.y);
    var heartMask: f32 = smoothstep(0.18, 0.78, normal.z) * (1.0 - 0.55 * thin);
    var fabric: vec3f = mix(laceEdge, amberHeart, clamp(heartMask * (0.52 + 0.48 * cell), 0.0, 0.88));
    fabric *= bend * front * (0.58 + 0.36 * cell + 0.24 * fleck);
    fabric += vec3f(1.43, 1.66, 2.07) * lobe * (0.22 + 0.42 * thin + 0.20 * flash);
    fabric += vec3f(1.12, 0.48, 0.12) * (1.0 - thin) * (0.18 + 0.44 * front);
    var facing: f32 = max(0.0, dot(normal, vec3f(-0.431, 0.391, 0.813)));
    var glint: f32 = square(square(square(facing)));
    fabric += vec3f(0.68, 0.94, 1.38) * (0.12 + 0.45 * rim) * (0.48 * glint + 0.24 * lobe);

    var fringe: f32 = exp(-4.13 * abs(normal.z - 0.461)) * (0.47 + 0.53*thin);
    fabric += vec3f(0.681,0.719,0.971)*fringe*(0.519+0.47*fleck);
    var gossamer: f32 = (1.0 - exp(-4.91 * depth)) * (0.53 + 0.51 * lobe + 0.24 * cell);
    var alpha: f32 = clamp(gossamer * (0.64 + 0.30 * rim) + 0.24 * lobe * rim, 0.0, 0.78);
    return vec4f(fabric * (0.77 + 0.81 * uniforms.radiance), alpha);
}

fn medusa(bg: vec4f, screen: vec2f, center: vec2f, radius: f32, depth: f32, t: f32, tilt: f32, flex: f32, px: f32) -> vec4f {
    var view: vec4f = swimmerView(screen,center,depth);
    if (view.z<=0.0) { return bg; }
    var n: vec3f = swimmerAxis(center,depth)*sign(depth);
    var yaw: f32 = n.z/max(0.18,length(n.xz));
    var p: vec2f = spin(view.xy/radius,tilt*yaw);
    if (abs(p.x)>2.3 || p.y>1.09 || p.y < -3.6) { return bg; }
    var aa: f32 = clamp(view.w*px/radius,0.00001,0.13);
    var turn: f32 = swimmerTurn(depth);
    var width: f32 = abs(depth)*radius;
    var rayLength: f32 = length(rigRay(screen));
    var range: f32 = view.z*rayLength;
    // Rotate the fluting around the bell and project the separate fronts
    // of its translucent skirt at their own distances along the ray.
    var bearing: f32 = 0.0;
    if (dot(n.xz,n.xz)>0.00000001) { bearing = atan2(n.x,n.z); }
    var shear: vec2f = spin(n.xy,tilt*yaw);
    var cap: vec2f = p/vec2f(1.0,0.73+0.22*flex);
    var chord: f32 = sqrt(max(0.0,1.0-dot(cap,cap)));
    var back: vec4f = vec4f(0.0);
    var front: vec4f = vec4f(0.0);
    // Outside the bell, skip both membrane intersections. The lower
    // bound includes the pitch, edge ruffle and hanging cilia.
    if (p.y> -0.781 && abs(p.x)<1.02+aa) {
        var parallax: vec2f = 0.12*chord*chord*shear;
        back = membrane(p-parallax,t,-1.0,aa,flex,bearing);
        front = membrane(p+parallax,t,1.0,aa,flex,bearing);
    }
    var color: vec3f = mix(bg.rgb,back.rgb,back.a);
    var mask: f32 = max(front.a,back.a);
    if (p.y<0.67 && p.y> -0.67 && abs(p.x)<1.1) {
        var h: f32 = -inclination(t)*(0.73+0.22*flex);
        var inner: vec2f = vec2f(p.x,p.y/max(0.13,h));
        var rr: f32 = length(inner);
        var cover: f32 = (1.0-smoothstep(0.71,0.94,rr))*smoothstep(-0.661,-0.49,p.y);
        var orbit: f32 = atan2(inner.y,inner.x+0.000001);
        var aurum: f32 = 0.5+0.5*sin(31.0*orbit+1.17*sin(t+13.0*rr));
        var rimBand: f32 = exp(-81.0*square(rr-0.69));
        var lining: vec3f = mix(vec3f(0.083,0.027,0.029),vec3f(0.671,0.267,0.019),0.69*rr);
        lining += vec3f(1.61,0.39,0.071)*rimBand*aurum;
        color = mix(color,lining,0.69*cover);
    }
    var heart: f32 = exp(-3.42*(p.x*p.x+1.94*square(p.y+0.12)));
    color += vec3f(0.519,0.131,0.017)*heart*(0.42+uniforms.radiance);
    // The bell encloses a ring of folded, translucent horseshoe organs.
    // Project them in the same pitched plane as the contracting skirt.
    if (abs(depth)<6.0 && abs(p.x)<0.61 && p.y> -0.12 && p.y<0.66) {
        var rise: f32 = 0.256+0.05*flex;
        var pitch: f32 = max(0.19,-inclination(t))*0.83;
        var uv: vec2f = vec2f(p.x,(p.y-rise)/pitch);
        var r: f32 = length(uv);
        var scale: f32 = 0.9-0.075*flex;
        if (r<0.61*scale) {
            var folded: vec2f = abs(spin(uv/scale,0.24*cos(t)));
            var local: vec2f = vec2f(folded.x+folded.y,folded.x-folded.y)*0.70710678;
            local.x -= 0.323;
            var angle: f32 = atan2(local.y,local.x+0.000001);
            var arc: f32 = length(local)-0.158+0.019*sin(6.0*angle+2.0*t);
            var opening: f32 = smoothstep(-0.159,-0.064,local.x);
            var hem: f32 = exp(-square(arc*38.0))*opening;
            var pearls: f32 = square(square(0.5+0.5*cos(angle*15.0+5.0*t)));
            var fill: f32 = (1.0-smoothstep(-0.06,0.04,arc))*opening;
            var visible: f32 = (1.0-smoothstep(0.50,0.61,r/scale))*smoothstep(0.0,0.042,min(folded.x,folded.y));
            color = mix(color,vec3f(0.42,0.047,0.137),visible*0.60*fill);
            color += visible*hem*(0.3+uniforms.radiance)*(vec3f(0.91,0.35,0.105)+vec3f(0.67,0.92,1.17)*pearls);
        }
    }
    if (p.y < 0.731 && p.y > -3.5) {
        var y: f32 = -p.y;
        var sway: f32 = 0.104*sin(t*2.0-2.3*y)+0.44*(uniforms.tide-0.5)+0.071*cos(3.0*t-4.1*y);
        var x: f32 = p.x-sway*max(0.0,y);
        x += shear.x*(0.089+0.17*smoothstep(0.0,2.51,y));
        // The stem can only reach as far as its two sine waves plus
        // its glow radius. Reject whole regions before the strand loop.
        var spread: f32 = 0.965-0.52*smoothstep(0.02,1.6,y);
        var envelope: f32 = 0.105+0.143*abs(y)+aa;
        if (y> -0.641 && abs(x)<=spread+envelope) {
            var flags: vec2f = vec2f(16383.0,0.0);
            if (abs(depth)<6.0) {
                flags = vec2f(4194303.0);
                if (aa<=0.021) {
                    var tile: vec2i = vec2i(floor(vec2f(x*32.0,y*50.0)))+vec2i(48,35);
                    flags = textureLoad(strandTex,tile,0).xy;
                }
            }
            var baseAngle: f32 = 0.21*sin(t);
            for (var groupId: i32 = 0; groupId<2; groupId++) {
                var bits: u32 = u32(flags[groupId]);
                for (var j: i32 = 0; j<22; j++) {
                    if (bits==0u) { break; }
                    var low: u32 = bits&(0u-bits);
                    var i: i32 = groupId*22+i32(bitcast<u32>(f32(low))>>23u)-127;
                    bits = bits&(bits-1u);
                    var k: f32 = f32(i);
                    var root: f32 = sin(k*2.39996+baseAngle);
                    var stem: f32 = root*spread;
                    if (abs(x-stem)>envelope) { continue; }
                    var tiltY: f32 = inclination(t)*cos(k*2.39996+baseAngle);
                    var offset: f32 = tiltY*(0.73+0.22*flex)*inverseSqrt(1.0+square(tiltY))-0.031;
                    var age: f32 = y-offset;
                    var seed: f32 = hashCell(vec2i(vec2f(k,31.0)));
                    var reach: f32 = 0.56+2.80*seed;
                    if (age < 0.0 || age>reach) { continue; }
                    var id: f32 = hashCell(vec2i(vec2f(k,41.0)));
                    var phase: f32 = t*3.0+6.2831853*id-(2.3+seed*1.4)*y;
                    var flicker: f32 = t*5.0+6.2*y+19.0*id;
                    stem += sin(phase)*(0.029+0.11*y)+0.033*sin(flicker)*y;
                    var d: f32 = abs(x-stem);
                    if (d>0.075+aa) { continue; }
                    var f: f32 = age/reach;
                    var distal: f32 = 1.0-smoothstep(0.71,1.0,f);
                    var lean: f32 = y*(-0.31*cos(phase)+0.22*cos(flicker)-0.28*cos(t*2.0-2.3*y));
                    var w: f32 = (0.00137+0.0051*id*id)*(0.21+0.79*distal)*sqrt(1.0+lean*lean);
                    var line: f32 = 1.0-smoothstep(0.0,w+aa,d);
                    var glow: f32 = exp(-92.0*d);
                    var flash: f32 = square(square(0.5+0.5*cos(13.0*y-6.0*t+8.0*seed)));
                    var dots: f32 = square(square(0.5+0.5*sin(85.0*age+18.0*seed)));
                    var opacity: f32 = min(1.0,1.3*w/aa)*distal*smoothstep(0.0,0.08,age);
                    var pigment: vec3f = mix(vec3f(0.073,0.62,0.92),vec3f(1.5,0.24,0.035),smoothstep(0.18,0.43,seed));
                    var impulse: f32 = square(square(square(0.5+0.5*cos(11.0*age-5.0*t+1.23*root))));
                    // Smaller strands twist around the lit axon, crossing it
                    // more tightly at the end. Luminous beads ride the twist.
                    if (abs(depth)<6.0 && seed>0.23) {
                        var helix: f32 = 11.0*y+3.8*sin(y*4.3+phase)+2.0*t+32.0*seed;
                        var radiusB: f32 = (0.016+0.037*id)*smoothstep(0.0,0.24,age)*distal;
                        var fibreX: f32 = x-stem-radiusB*sin(helix);
                        var fibre: f32 = 1.0-smoothstep(0.0,aa+0.0028,abs(fibreX));
                        var beads: f32 = square(square(square(0.5+0.5*cos(67.0*y+0.66*(helix-2.0*t)+2.0*t))));
                        var silk: vec3f = mix(pigment,vec3f(0.29,0.92,1.26),0.52+0.39*cos(helix));
                        color += silk*fibre*opacity*min(1.0,0.005/aa)*(0.19+beads*(0.39+0.96*impulse));
                    }
                    // A pulse travels into the loose ends, tinting the filament
                    // in its wake and lighting individual transparent vesicles.
                    var crest: f32 = square(square(impulse));
                    var wake: vec3f = mix(vec3f(0.092,0.88,1.13),vec3f(0.68,0.18,1.22),id);
                    pigment = mix(pigment,wake,smoothstep(0.18,0.91,f)*(0.26+0.49*impulse));
                    var pearl: f32 = exp(-square(d/(aa+0.011+0.009*id)))*dots*crest;
                    color += vec3f(0.21,0.671,0.911)*opacity*(impulse*(0.34*glow+1.8*line*dots)+2.25*pearl)*uniforms.radiance;
                    color += pigment*(line*(0.141+0.191*id+0.167*dots+0.431*flash)+0.053*glow)*opacity*(0.3+uniforms.radiance);
                    mask = max(mask,line*opacity);
                }
            }
        }
        if (abs(depth)<6.0 && y> -0.143 && y<2.491 && abs(x)<0.971) {
            // Taper the shift at the sampled cross-section bounds.
            var shift: f32 = smoothstep(0.0,0.43,y)*(1.0-smoothstep(1.97,2.37,y));
            var local: vec2f = vec2f(x,y)-0.16*shear*shift*(1.0-smoothstep(0.63,0.89,abs(x)));
            // A slow swell carries finer crinkles across adjoining lobes.
            var fold: vec2f = sin(local.yx*33.17+vec2f(t,2.0*t)+1.73*cos(local*42.17));
            var neck: vec2f = local+fold*0.0091+0.0029*sin(79.3*local+3.71*fold);
            var flesh: vec4f = oralArm(neck,min(0.022,aa),t);
            var contain: f32 = smoothstep(-0.143,-0.061,y)*(1.0-smoothstep(2.37,2.491,y));
            var lace: f32 = flesh.a*contain*(1.0-smoothstep(0.891,0.971,abs(x)));
            color = mix(color,flesh.rgb,lace);
            mask = max(mask,lace);
        }
        // Folded translucent oral arms inside the circle of filaments.
        if (y> -0.13 && y<1.701 && abs(x)<0.752) {
            for (var i: i32 = 0; i<7; i++) {
                var k: f32 = f32(i);
                var a: f32 = k*2.4;
                var q: f32 = a+4.0*y+2.0*t;
                var span: f32 = 1.23+0.47*cos(a);
                if (y>=span) { continue; }
                var r: f32 = 1.0-smoothstep(0.52,span,y);
                var m: f32 = 0.35*sin(a)+0.16*sin(q)+0.069*sin(3.71*a+10.84*y);
                var twist: f32 = 0.026+0.096*abs(cos(q*2.0));
                var g: f32 = 24.0*y+2.8*sin(7.0*y+a)+t*3.0;
                var fold: f32 = sin(g)+0.36*sin(3.0*g+5.0*a);
                var u: f32 = (x-m-0.029*fold)/twist;
                if (abs(u)>=1.08) { continue; }
                var lace: f32 = 1.0-smoothstep(0.79,1.08,abs(u));
                var spark: f32 = exp(-11.0*abs(abs(u)-0.84));
                var light: f32 = square(0.5+0.5*sin(2.0*g+4.0*u));
                var fiber: vec3f = vec3f(0.42,0.029,0.067)+vec3f(0.85,0.27,0.24)*light*(0.24+0.83*lace);
                fiber += vec3f(1.6,0.79,0.23)*spark;
                // Thread the translucent folds with a finer curled margin.
                var embroidery: f32 = 0.76+0.11*sin(4.0*g+2.8*u)+0.05*cos(7.0*g+2.0*q);
                var frill: f32 = exp(-21.0*abs(abs(u)-embroidery));
                var beats: f32 = square(square(0.5+0.5*sin(8.0*y-5.0*t+a)));
                fiber += vec3f(0.28,0.78,0.94)*frill*(0.16+0.93*beats);
                var grooves: f32 = square(0.5+0.5*cos(u*18.0+1.25*sin(g)+1.93*a));
                fiber *= 0.54+0.12*grooves+0.37*square(cos(g+4.2*u))+0.24*beats;
                fiber += vec3f(0.06,0.29,0.33)*grooves*beats*lace;
                var density: f32 = lace*r*0.74*smoothstep(-0.13,0.08,y);
                if (abs(depth)<6.0) { density *= 0.097; }
                color = mix(color,fiber*(0.55+uniforms.radiance),density);
                mask = max(mask,density);
            }
        }
    }
    color = mix(color,front.rgb,front.a);
    var thickness: f32 = 0.31*(1.0-smoothstep(0.0,2.5,-p.y));
    if (back.a>0.34) { thickness = -chord; }
    if (front.a>0.34) { thickness = chord; }
    var hit: f32 = view.z-turn*min(0.81*view.z,width*thickness/rayLength);
    if (hit>=bg.a) { return bg; }
    var waterDepth: f32 = mix(abs(depth),hit*rayLength/0.519,turn);
    var transmission: f32 = exp(-0.141*max(0.0,waterDepth-4.0));
    // Water attenuates the contribution at this depth. Carry the existing
    // background through the transparent gaps exactly, even in overlaps.
    var fog: vec3f = mix(vec3f(0.082,0.76,1.1),vec3f(1.0),transmission);
    var crossing: f32 = smoothstep(0.018,0.31,range/width);
    var finalColor: vec3f = bg.rgb+(color-bg.rgb)*fog*transmission*crossing;
    if (mask*crossing > 0.34) { return vec4f(finalColor,hit); }
    return vec4f(finalColor,bg.a);
}


// A banked ray narrows toward the swept tip. The leading edge
// rises before the rest of the fin.
fn mantaSurface(projected: vec2f, scale: f32, heading: f32, vertical: f32, path: f32, t: f32, k: f32, aa: f32) -> vec4f {
    var q: vec2f = projected;
    var sideProfile: f32 = smoothstep(0.0,0.43,abs(heading));
    if (heading<0.0) { q.x = -q.x; }
    q.x /= 0.41+0.59*abs(heading);
    if (abs(q.y)>1.48*scale || q.x< -2.24*scale || q.x>0.98*scale) { return vec4f(0.0); }
    var beat: f32 = 6.0*t+1.53*k;
    var bank: f32 = 0.047*sin(3.0*t+0.9*k)-atan(6.2831853*vertical/path);
    q = spin(q/scale,bank*sideProfile);
    var body: f32 = length((q-vec2f(0.049,0.0))*vec2f(0.248,1.0))-0.128;
    var fin: f32 = min(abs(q.y-0.068+0.49*square(q.x-0.641)),abs(q.y+0.056-0.41*square(q.x-0.627)));
    var horn: f32 = max(fin-0.023,abs(q.x-0.54)-0.119);
    var whip: f32 = q.y+0.014-0.068*sin(3.94*q.x+beat)*smoothstep(0.32,1.63,-q.x);
    var tail: f32 = max(abs(whip)-0.006-0.012*smoothstep(-1.75,-0.39,q.x),abs(q.x+1.05)-0.704);
    var cover: f32 = 1.0-smoothstep(-aa,aa,min(min(body,horn),tail));
    var foil: f32 = 0.0;
    var silver: f32 = 0.0;
    for (var j: i32 = 0; j<2; j++) {
        var side: f32 = f32(j);
        var stroke: f32 = beat-0.56*side;
        var lift: f32 = 0.44-0.79*side+0.52*sin(stroke);
        // When an edge turns toward the eye, fade out its projected area
        // before the signed span changes sides or approaches a singularity.
        if (abs(lift)<=0.035) { continue; }
        var sweep: f32 = 0.81+0.19*cos(stroke)+0.21*side;
        var span: f32 = q.y/lift;
        var u: f32 = clamp(span,0.0,1.0);
        var bend: f32 = u*(1.0-u)*cos(stroke);
        var chord: f32 = q.x+sweep*u*(0.52+0.48*u)+0.26*bend;
        var lead: f32 = chord-(1.0-u)*(0.44+0.32*u);
        var trail: f32 = -chord-0.47*square(1.0-u)-0.13*u*(1.0-u);
        var edge: f32 = max(lead,trail);
        var wing: f32 = max(max(-span,span-1.0)*abs(lift),edge*max(0.22,abs(lift))/sweep);
        var visible: f32 = (1.0-smoothstep(-aa,aa,wing))*smoothstep(0.035,0.16,abs(lift));
        var contour: f32 = exp(-21.0*abs(lead));
        silver += visible*contour*(0.48+0.42*cos(stroke-1.5*u));
        var spots: f32 = square(square(0.5+0.5*cos(58.0*u+6.3*side)));
        silver += visible*exp(-145.0*square(lead+0.17))*(0.12+0.44*spots);
        foil += visible*square(0.5+0.5*cos(stroke-1.8*u))*(0.31+0.49*u);
        cover = max(cover,visible);
    }
    // Head-on, the paired fins span the projected body. Their symmetry
    // keeps the silhouette continuous as the projected direction reverses.
    var sweepX: f32 = abs(q.x);
    var wingY: f32 = 0.43*sin(beat-0.56*sweepX)*sweepX;
    var leading: f32 = max(abs(q.y-wingY)-0.139*(1.0-0.71*sweepX),sweepX-0.88);
    cover = mix(1.0-smoothstep(-aa,aa,leading),cover,sideProfile);
    foil = mix(0.41+0.32*cos(beat-1.71*sweepX),foil,sideProfile);
    silver = mix(0.54*exp(-17.0*abs(leading)),silver,sideProfile);
    var gills: f32 = square(0.5+0.5*cos(76.0*q.x-4.1*q.y));
    gills *= sideProfile*exp(-56.0*square(q.x-0.15)-540.0*square(q.y+0.071));
    var skin: vec3f = vec3f(0.003,0.022,0.048)+vec3f(0.016,0.065,0.084)*foil;
    skin += vec3f(0.024,0.18,0.24)*(silver+0.21*gills)*(0.34+uniforms.sunlight);
    return vec4f(skin,cover);
}

fn manta(bg: vec4f, p: vec2f, cam: vec2f, t: f32, k: f32, px: f32) -> vec4f {
    var depth: f32 = 25.4+5.3*k;
    var drift: f32 = 0.073*k+0.038*sin(t+1.38*k);
    var scale: f32 = 0.167-0.064*k;
    var height: f32 = 0.295+0.038*sin(2.0*t-0.64)+drift;
    // Give the trailing ray and both whips room to leave even a panoramic
    // frame before the loop restarts. Bank with the tangent of the path.
    var path: f32 = max(2.91,uniforms.resolution.x/uniforms.resolution.y+1.08);
    var shift: f32 = path*(0.5-fract(uniforms.time))-0.025+0.26*k;
    var center: vec2f = vec2f(-shift,height)-cam/depth;
    var view: vec4f = swimmerView(p,center,depth);
    if (view.z<=0.0 || view.z>=bg.a) { return bg; }
    var q: vec2f = view.xy;
    if (!rigChanged()) {
        q = p+cam/depth;
        q.y -= height;
        q.x += shift;
    }
    var axis: vec3f = swimmerAxis(center,depth);
    var heading: f32 = axis.z/max(0.18,length(axis.xz));
    var vertical: f32 = 0.076*cos(2.0*t-0.64)+0.038*cos(t+1.38*k);
    var aa: f32 = clamp(1.47*px*view.w/scale,0.00001,max(0.17,1.47*px/scale));
    var fin: vec4f = mantaSurface(q,scale,heading,vertical,path,t,k,aa);
    var cover: f32 = fin.a;
    // The route ends outside the authored composition. A side view can
    // see its distant ends, where the swimmers recede into the water.
    var range: f32 = view.z*length(rigRay(p));
    var route: f32 = min(fract(uniforms.time),1.0-fract(uniforms.time))*path;
    cover *= smoothstep(0.0,0.071,route)*smoothstep(0.04,0.47,range);
    var excess: f32 = max(0.0,range/0.519-depth)*swimmerTurn(depth);
    var haze: f32 = (0.69-0.22*k)*cover*exp(-0.071*excess);
    return vec4f(mix(bg.rgb,fin.rgb,haze),mix(bg.a,view.z,step(0.5,cover)));
}

// The silver flank turns away as a fish swims toward the eye.
fn fishSurface(projected: vec2f, heading: f32, bend: f32, radius: f32, pixelWidth: f32, x: f32, t: f32, seed: f32, size: f32) -> vec4f {
    var dx: f32 = projected.x;
    var dy: f32 = projected.y;
    var sideView: f32 = smoothstep(0.0,0.61,abs(heading));
    if (heading<0.0) { dx = -dx; }
    var stroke: f32 = sin((29.0+floor(seed*11.0))*t+73.0*seed);
    var q: vec2f = spin(vec2f(dx,dy)/radius,-atan(bend)-0.062*stroke);
    q.y -= 0.115*square(max(0.0,-q.x))*stroke;
    var aa: f32 = max(0.00001,0.69*pixelWidth/radius);
    var profile: f32 = (0.19+0.11*size)*(1.0-square((q.x-0.17)*1.20))*(1.0+0.48*q.x);
    var body: f32 = max(abs(q.y)-profile,abs(q.x-0.17)-0.84);
    var tail: f32 = max(abs(q.y)+0.78*(q.x+0.53),-q.x-0.83-0.72*abs(q.y));
    tail = max(tail,-q.x-1.13);
    var nose: f32 = length(vec2f(0.85*dx,dy))/radius-0.29;
    var mask: f32 = 1.0-smoothstep(-aa,aa,mix(nose,min(body,tail),sideView));
    var flank: f32 = exp(-11.0*abs(q.y+0.03))*smoothstep(-0.54,-0.1,q.x);
    var glint: f32 = square(square(square(0.5+0.5*cos(8.0*t-4.3*x+12.0*seed))));
    var eye: f32 = 1.0-smoothstep(0.028,0.067+aa,length(q-vec2f(0.66,0.068)));
    var silver: vec3f = vec3f(0.003,0.024,0.047)*(0.64+0.89*size);
    var back: f32 = exp(-16.0*abs(q.y-profile+0.05))*smoothstep(-0.61,-0.08,q.x);
    silver += vec3f(0.054,0.22,0.27)*flank*(0.29+2.2*glint);
    silver += vec3f(0.098,0.32,0.51)*back*(0.14+0.77*glint);
    silver += vec3f(0.49,0.87,1.0)*eye*(0.47+glint);
    silver = mix(vec3f(0.014,0.081,0.124)*(0.54+glint),silver,sideView);
    return vec4f(silver,mask);
}

// A shoal slips through the light shafts behind the nearest bell.
// Each lane wraps in world space. Steering follows the tangent to the
// moving ribbon as seen by a fish swimming along it.
fn shoal(bg: vec4f, p: vec2f, cam: vec2f, t: f32, px: f32) -> vec4f {
    var color: vec4f = bg;
    if (!rigChanged() && (p.y < -0.27 || p.y > 0.49)) { return color; }
    var flow: f32 = 3.96/6.2831853;
    for (var j: i32 = 0; j<6; j++) {
        var lane: f32 = f32(j);
        var depth: f32 = 9.96-0.61*lane;
        var phase: f32 = 0.22*lane+0.28*sin(t+lane);
        var ray: vec3f = rigRay(p);
        var eyePos: vec3f = rigEye();
        var turn: f32 = swimmerTurn(depth);
        // Restrict the search to cells touched by the ray inside this
        // school. Grazing rays may meet several fish in a single lane.
        var gap: f32 = 0.519*depth-eyePos.z;
        var slab: f32 = 0.043*depth*turn;
        var nearHit: f32 = 0.0;
        var farHit: f32 = 56.0/length(ray);
        if (abs(ray.z)>0.00001) {
            var mid: f32 = gap/ray.z;
            var halfSpan: f32 = slab/abs(ray.z);
            nearHit = max(nearHit,mid-halfSpan);
            farHit = min(farHit,mid+halfSpan);
        } else if (abs(gap)>slab) { continue; }
        if (nearHit>farHit) { continue; }
        var origin: vec2f = eyePos.xy+cam;
        var start: vec2f = (origin+ray.xy*nearHit)/depth-vec2f(0.0,0.081);
        var endPoint: vec2f = (origin+ray.xy*farHit)/depth-vec2f(0.0,0.081);
        if (min(start.y,endPoint.y)>0.48 || max(start.y,endPoint.y)< -0.26) { continue; }
        if (!rigChanged()) { start = p+cam/depth; endPoint = start; }
        var grid: f32 = (start.x+phase-flow*t)/0.09;
        var last: f32 = (endPoint.x+phase-flow*t)/0.09;
        var stepX: f32 = 1.0;
        if (ray.x<0.0) { stepX = -1.0; }
        var firstCell: f32 = floor(grid-stepX*0.083*turn);
        var lastCell: f32 = floor(last+stepX*0.083*turn);
        for (var jCell: i32 = 0; jCell<28; jCell++) {
            var cell: f32 = firstCell+stepX*f32(jCell);
            if ((cell-lastCell)*stepX>0.0) { break; }
            var wrapped: f32 = cell-44.0*floor(cell/44.0);
            var id: vec2f = vec2f(wrapped,lane);
            var seed: f32 = hashCell(vec2i(id));
            var size: f32 = hashCell(vec2i(id+vec2f(26.0,75.0)));
            var offset: f32 = 0.5+0.31*(seed-0.5);
            var dx: f32 = 0.09*(fract(grid)-offset);
            var x: f32 = start.x-dx;
            if (rigChanged()) { x = 0.09*(cell+offset)+flow*t-phase; }
            var school: f32 = cos((wrapped+offset)*(12.5663706/44.0)-0.53*lane);
            if (school < -0.13+0.91*size) { continue; }
            var w: f32 = 3.7*x-1.0*t;
            var v: f32 = 6.41*x-3.0*t;
            var height: f32 = 0.114+0.102*sin(w)+0.036*sin(v+0.09*lane)+0.055*(uniforms.tide-0.5);
            var spread: f32 = 0.045+0.044*school;
            var spacing: f32 = spread*(0.38*(lane-2.5)+0.53*(size-0.5));
            var center: vec2f = vec2f(x,height+spacing)-cam/depth;
            var view: vec4f = swimmerView(p,center,depth);
            if (view.z<=0.0 || view.z>=color.a) { continue; }
            var dy: f32 = start.y-height-spacing;
            if (rigChanged()) { dx = view.x; dy = view.y; }
            var range: f32 = view.z*length(ray);
            var heading: f32 = swimmerAxis(center,depth).z;
            var radius: f32 = (0.014+0.009*hashCell(vec2i(id+vec2f(14.0,7.0))))*(0.83+0.044*lane);
            var pixelWidth: f32 = min(view.w*px,max(px,0.31*radius));
            if (abs(dy)>1.08*radius+pixelWidth || abs(dx)>1.29*radius+pixelWidth) { continue; }
            var velocity: f32 = flow-0.28*cos(t+lane);
            var bend: f32 = (3.7-1.0/velocity)*0.102*cos(w)+(6.41-3.0/velocity)*0.036*cos(v+0.09*lane);
            var fish: vec4f = fishSurface(vec2f(dx,dy),heading,bend,radius,pixelWidth,x,t,seed,size);
            var mask: f32 = fish.a;
            var haze: f32 = (0.48+0.063*lane)*exp(-0.13*turn*max(0.0,range/0.519-depth));
            mask *= smoothstep(0.006,0.09,range);
            color = vec4f(mix(color.rgb,fish.rgb,mask*haze),mix(color.a,view.z,step(0.59,mask)));
        }
    }
    return color;
}

// The return current follows its own path in the opposite direction.
// Compare the local tangent with its original bearing to keep heading
// and foreshortening continuous across the path.
fn rearHeading(centerWorld: vec3f, eyePos: vec3f) -> f32 {
    var delta: vec3f = centerWorld-eyePos;
    var span: f32 = max(0.18*length(delta),length(delta.xz));
    return clamp(dot(delta.xz,centerWorld.xz)/max(0.00001,span*length(centerWorld.xz)),-1.0,1.0);
}

fn rearTangent(eye: vec3f, ray: vec3f, rayLen: f32, centerWorld: vec3f) -> vec4f {
    let toC: vec3f = centerWorld-eye;
    let dist: f32 = length(toC);
    if (dist < 0.00001) { return vec4f(0.0,0.0,-1.0,100.0); }
    let fwd: vec3f = toC/dist;
    let denom: f32 = dot(ray,fwd);
    if (denom <= 0.00001) { return vec4f(0.0,0.0,-1.0,100.0); }
    let hitDist: f32 = dist/denom;
    let hitAlpha: f32 = hitDist/max(0.00001,rayLen);
    var upRef: vec3f = vec3f(0.0,1.0,0.0);
    if (dot(fwd.xz,fwd.xz)<0.00000001) { upRef = vec3f(0.0,0.0,1.0); }
    let right: vec3f = normalize(cross(upRef,fwd));
    let up: vec3f = cross(fwd,right);
    let delta: vec3f = ray*hitDist-toC;
    return vec4f(dot(delta,right),dot(delta,up),hitDist,hitAlpha);
}

// The higher rays arc through the return current.
fn rearManta(bg: vec4f, eye: vec3f, ray: vec3f, rayLen: f32, cam: vec2f, t: f32, k: f32, px: f32) -> vec4f {
    let dAbs: f32 = 24.4+4.8*k;
    let phase: f32 = 0.22+0.48*k;
    let path: f32 = 3.20;
    let uPos: f32 = path*(fract(fract(uniforms.time)+phase)-0.5);
    let edgeFade: f32 = 1.0-smoothstep(1.26,1.56,abs(uPos));
    if (edgeFade <= 0.001) { return bg; }
    let yBase: f32 = 0.24+0.045*k;
    let yOsc: f32 = 0.036*sin(2.0*t-0.64+1.4*k)+0.030*sin(t+1.38*k);
    let vertical: f32 = 0.072*cos(2.0*t-0.64+1.4*k)+0.030*cos(t+1.38*k);
    let centerW: vec3f = vec3f(-uPos*dAbs-cam.x,(yBase+yOsc+0.081)*dAbs-cam.y,-0.519*dAbs);
    let tp: vec4f = rearTangent(eye,ray,rayLen,centerW);
    if (tp.z < 0.0 || tp.w >= bg.a) { return bg; }
    let scale: f32 = 0.165-0.058*k;
    let worldScale: f32 = scale*dAbs;
    var heading: f32 = rearHeading(centerW,eye);
    var aa: f32 = clamp(1.47*px*(tp.z/0.519)/worldScale,0.00001,max(0.17,1.47*px/scale));
    var fin: vec4f = mantaSurface(tp.xy,worldScale,heading,vertical,path,t,k,aa);
    var cover: f32 = fin.a*edgeFade*smoothstep(0.02,0.25,length(centerW-eye));
    var atten: f32 = exp(-0.025*max(0.0,tp.z/0.519-dAbs));
    var haze: f32 = (0.69-0.22*k)*cover*atten;
    return vec4f(mix(bg.rgb,fin.rgb,haze),mix(bg.a,tp.w,step(0.5,cover)));
}

// The shoal winds between the returning bells.
fn rearShoal(bg: vec4f, eye: vec3f, ray: vec3f, rayLen: f32, cam: vec2f, t: f32, px: f32) -> vec4f {
    var color: vec4f = bg;
    let flow: f32 = 3.96/6.2831853;
    for (var j: i32 = 0; j < 3; j++) {
        let lane: f32 = f32(j);
        let dAbs: f32 = 11.4-1.15*lane;
        let centerW: vec3f = vec3f(-0.16*dAbs-cam.x,(0.06-0.02*lane+0.081)*dAbs-cam.y,-0.519*dAbs);
        let tp: vec4f = rearTangent(eye,ray,rayLen,centerW);
        if (tp.z < 0.0 || tp.w >= color.a) { continue; }
        let s: vec2f = tp.xy/dAbs;
        if (abs(s.x) > 0.96 || abs(s.y) > 0.42) { continue; }
        let edgeFade: f32 = 1.0-smoothstep(0.66,0.96,abs(s.x));
        let pxS: f32 = px*(tp.z/(0.519*dAbs));
        let phase: f32 = 1.15+0.27*lane+0.28*sin(t+lane);
        let grid: f32 = (s.x+phase-flow*t)/0.09;
        let cell: f32 = floor(grid);
        let wrapped: f32 = cell-44.0*floor(cell/44.0);
        let id: vec2f = vec2f(wrapped,lane+7.0);
        let seed: f32 = hashCell(vec2i(id));
        let size: f32 = hashCell(vec2i(id+vec2f(26.0,75.0)));
        let offset: f32 = 0.5+0.31*(seed-0.5);
        let dx: f32 = 0.09*(fract(grid)-offset);
        let x: f32 = s.x-dx;
        let school: f32 = cos((wrapped+offset)*(12.5663706/44.0)-0.53*lane);
        if (school < -0.10+0.89*size) { continue; }
        let w: f32 = 3.7*x-1.0*t;
        let v: f32 = 6.41*x-3.0*t;
        let height: f32 = 0.02+0.096*sin(w)+0.034*sin(v+0.11*lane)+0.055*(uniforms.tide-0.5);
        let spread: f32 = 0.044+0.042*school;
        let dy: f32 = s.y-height-spread*(0.42*(lane-1.0)+0.53*(size-0.5));
        let radius: f32 = (0.014+0.009*hashCell(vec2i(id+vec2f(14.0,7.0))))*(0.85+0.055*lane);
        if (abs(dy) > 1.08*radius+pxS || abs(dx) > 1.29*radius+pxS) { continue; }
        let velocity: f32 = flow-0.28*cos(t+lane);
        let bend: f32 = (3.7-1.0/velocity)*0.096*cos(w)+(6.41-3.0/velocity)*0.034*cos(v+0.11*lane);
        var heading: f32 = rearHeading(centerW,eye);
        var fish: vec4f = fishSurface(vec2f(dx,dy),heading,bend,radius,pxS,x,t,seed,size);
        var cover: f32 = fish.a*edgeFade*smoothstep(0.02,0.25,length(centerW-eye));
        var atten: f32 = exp(-0.045*max(0.0,tp.z/0.519-dAbs));
        var haze: f32 = (0.48+0.075*lane)*cover*atten;
        color = vec4f(mix(color.rgb,fish.rgb,haze),mix(color.a,tp.w,step(0.59,cover)));
    }
    return color;
}

fn rearMedusaSpec(i: i32) -> vec4f {
    // Screen position, depth magnitude and world radius, ordered back to front.
    if (i == 0) { return vec4f(0.56,0.20,22.8,1.32); }
    if (i == 1) { return vec4f(-0.66,0.16,20.4,1.36); }
    if (i == 2) { return vec4f(0.22,0.26,17.8,1.18); }
    if (i == 3) { return vec4f(-0.46,-0.10,15.8,1.24); }
    if (i == 4) { return vec4f(1.12,0.06,13.8,1.26); }
    if (i == 5) { return vec4f(-1.08,0.11,12.2,1.24); }
    return vec4f(0.44,-0.04,10.2,1.12);
}

fn rearStream(bg: vec4f, screenPos: vec2f, cam: vec2f, t: f32, px: f32) -> vec4f {
    if (!rigChanged()) { return bg; }
    let rawRay: vec3f = rigRay(screenPos);
    let rayLen: f32 = length(rawRay);
    let ray: vec3f = rawRay/max(0.00001,rayLen);
    let eye: vec3f = rigEye();

    var col: vec4f = bg;
    col = rearManta(col,eye,ray,rayLen,cam,t,1.0,px);
    col = rearManta(col,eye,ray,rayLen,cam,t,0.0,px);

    for (var i: i32 = 0; i < 7; i++) {
        let k: f32 = f32(i);
        let spec: vec4f = rearMedusaSpec(i);
        let dAbs: f32 = spec.z;
        let drift: vec2f = vec2f(0.062*sin(t+2.1*k+0.7),0.055*cos(2.0*t+6.4*k+1.1));
        let center: vec2f = spec.xy+drift+vec2f(cam.x,-cam.y)/dAbs;
        let f: f32 = 0.5+0.45*sin(4.0*t+2.6*k+0.9);
        let radius: f32 = spec.w*(1.0-0.24*f)/dAbs;
        let tilt: f32 = 0.58*sin(k*1.3+t+0.5);
        col = medusa(col,screenPos,center,radius,-dAbs,t+k+1.4,tilt,f,px);
    }

    col = rearShoal(col,eye,ray,rayLen,cam,t,px);

    let fDepth: f32 = 5.85;
    let fRadius: f32 = 1.16*(1.0-0.20*uniforms.pulse)/fDepth;
    let fCenter: vec2f = vec2f(-0.22+0.044*sin(2.0*t),0.07+0.030*sin(3.0*t))+vec2f(cam.x,-cam.y)/fDepth;
    let fTilt: f32 = -0.58+0.28*cos(t-1.12)+0.08*sin(3.0*t);
    col = medusa(col,screenPos,fCenter,fRadius,-fDepth,t,fTilt,uniforms.pulse,px);

    return col;
}

fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.2831853*fract(uniforms.time);
    var p: vec2f = centered(pixel);
    var px: f32 = rigFov()*max(1.0/uniforms.resolution.y,1.16/uniforms.resolution.x);
    var cam: vec2f = eyeShift();
    var col: vec4f = vec4f(waterAt(pixel/uniforms.resolution),100.0);
    col = rearStream(col,p,cam,t,px);
    col = manta(col,p,cam,t,1.0,px);
    col = manta(col,p,cam,t,0.0,px);
    for (var i: i32 = 0; i<9; i++) {
        var k: f32 = f32(i);
        var side: f32 = 1.0-2.0*(k-2.0*floor(0.5*k));
        var seed: f32 = hashCell(vec2i(vec2f(k,17.0)));
        var depth: f32 = 24.0-1.65*k;
        var center: vec2f = vec2f(side*(0.21+0.76*seed),0.49*hashCell(vec2i(vec2f(k,3.0)))-0.195);
        center += vec2f(0.065*sin(t+2.2*k),0.06*cos(2.0*t+7.9*k))-cam/depth;
        var f: f32 = 0.5+0.45*sin(4.0*t+3.0*k);
        var radius: f32 = (0.79+0.78*seed)*(1.0-0.24*f)/depth;
        col = medusa(col,p,center,radius,depth,t+k,0.63*sin(k+t),f,px);
    }
    col = shoal(col,p,cam,t,px);
    var depth: f32 = 5.28-1.28*uniforms.approach;
    var radius: f32 = 1.53*(1.0-0.20*uniforms.pulse)/depth;
    var center: vec2f = vec2f(0.181+0.053*sin(2.0*t),0.081+0.036*sin(t*3.0))-cam/depth;
    col = medusa(col,p,center,radius,depth,t,0.781+0.331*cos(t-1.471)+0.091*sin(3.0*t),uniforms.pulse,px);
    return col;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
