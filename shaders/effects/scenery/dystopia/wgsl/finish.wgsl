// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rift: f32,
    sunHeight: f32,
    dust: f32,
    wind: f32,
    ash: f32,
    unfold: f32,
    upheaval: f32,
    particles: f32,
    focus: f32,
    aperture: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sceneTex: texture_2d<f32>;
@group(0) @binding(2) var veilTex: texture_2d<f32>;
@group(0) @binding(3) var sunTex: texture_2d<f32>;

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(6) var<uniform> alpha: f32;
@group(0) @binding(7) var inputTex: texture_2d<f32>;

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

fn rigBlend() -> f32 {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var shift: f32 = 0.2*length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

const nmExtendedColor: bool = false;

// Linear Display P3 to linear sRGB (D65).
fn nmP3Linear(c: vec3f) -> vec3f {
    return vec3f(dot(c.rg, vec2f(1.22493995, -0.224940095)),
                dot(c.rg, vec2f(-0.042056822, 1.04205693)),
                dot(c, vec3f(-0.019637657, -0.078635984, 1.09827363)));
}

// Keep the authored primaries through the optics, then return signed, encoded sRGB.
fn nmP3ToWorking(c: vec3f) -> vec3f {
    var m: vec3f = abs(c);
    var decoded: vec3f = sign(c) * select(pow((m + vec3f(0.055)) / 1.055, vec3f(2.4)), m / 12.92, m <= vec3f(0.04045));
    var rgb: vec3f = nmP3Linear(decoded);
    m = abs(rgb);
    return sign(rgb) * select(1.055 * pow(m, vec3f(1.0 / 2.4)) - vec3f(0.055), m * 12.92, m <= vec3f(0.0031308));
}

// Project world positions onto the sun's orthographic depth grid. Compare
// depth before filtering so light leaks do not follow hard silhouettes.
fn visibility(p: vec3f, solar: vec2f, originX: f32) -> f32 {
    var plane: vec2f = p.xy-p.z*solar-vec2f(originX,0.0);
    var pos: vec2f = plane*8.0+vec2f(255.5,127.5);
    var i: vec2i = clamp(vec2i(floor(pos)),vec2i(0),vec2i(510,254));
    var f: vec2f = fract(pos);
    var z: vec4f = vec4f(textureLoad(sunTex,i,0).x,textureLoad(sunTex,i+vec2i(1,0),0).x,
                  textureLoad(sunTex,i+vec2i(0,1),0).x,textureLoad(sunTex,i+vec2i(1,1),0).x);
    var occluded: vec4f = smoothstep(vec4f(0.13),vec4f(0.54),z-vec4f(p.z));
    var shade: f32 = mix(mix(occluded.x,occluded.y,f.x),mix(occluded.z,occluded.w,f.x),f.y);
    return 1.0-shade*(1.0-smoothstep(14.0,15.8,max(abs(plane.x)*0.5,abs(plane.y))));
}

// Follow the silhouette along its tangent. Work in compressed luminance so
// even a narrow sliver of sun cannot wash out the dark side of a stone edge.
fn sampleScene(p: vec2i, hi: vec2i) -> vec4f {
    return textureLoad(sceneTex,clamp(p,vec2i(0),hi),0);
}

fn luminance(c: vec4f) -> f32 {
    var l: f32 = dot(c.rgb,vec3f(0.27,0.62,0.11));
    return l/(0.25+l);
}

fn reconstruct(uv: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(sceneTex,0));
    var hi: vec2i = dims-vec2i(1);
    var pos: vec2f = uv*vec2f(dims);
    var p: vec2i = vec2i(floor(pos));
    var c: vec4f = sampleScene(p,hi);
    var l: vec4f = sampleScene(p-vec2i(1,0),hi);
    var r: vec4f = sampleScene(p+vec2i(1,0),hi);
    var t: vec4f = sampleScene(p+vec2i(0,1),hi);
    var b: vec4f = sampleScene(p-vec2i(0,1),hi);
    var grad: vec2f = vec2f(luminance(r)-luminance(l),luminance(t)-luminance(b));
    var g2: f32 = dot(grad,grad);
    var normal: vec2f = grad*(1.0/sqrt(0.00001+g2));
    var depth: f32 = max(abs(r.a-l.a),abs(t.a-b.a))/max(0.01,c.a);
    var edge: f32 = max(smoothstep(0.014,0.22,g2),smoothstep(0.03,0.23,depth));
    // A compact elliptical footprint covers diagonal steps without softening
    // the grain of the salt. Keep depth discrete for particle occlusion.
    var center: vec2f = fract(pos)-vec2f(0.5);
    var color: vec3f = vec3f(0.0);
    var total: f32 = 0.0;
    for (var j: i32 = -1; j <= 1; j++) {
        for (var i: i32 = -1; i <= 1; i++) {
            var offset: vec2f = vec2f(f32(i),f32(j))-center;
            var across: f32 = dot(offset,normal);
            var d2: f32 = dot(offset,offset);
            var falloff: f32 = mix(5.8*d2,1.26*d2+1.67*across*across,edge);
            var tap: vec4f = sampleScene(p+vec2i(i,j),hi);
            var w: f32 = exp(-falloff)*(1.0-smoothstep(1.1,2.25,d2));
            w /= 1.0+0.22*max(tap.g,tap.r);
            color += w*tap.rgb;
            total += w;
        }
    }
    return vec4f(color/total,c.a);
}

fn lensLight(uv: vec2f) -> vec3f {
    var dims: vec2i = vec2i(textureDimensions(veilTex,0));
    var pos: vec2f = uv*vec2f(dims)-vec2f(0.5);
    var base: vec2i = vec2i(floor(pos));
    var f: vec2f = fract(pos);
    var light: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j <= 1; j++) {
        for (var i: i32 = 0; i <= 1; i++) {
            var weights: vec2f = vec2f(1.0)-abs(f-vec2f(f32(i),f32(j)));
            var tap: vec2i = clamp(base+vec2i(i,j),vec2i(0),dims-vec2i(1));
            light += weights.x*weights.y*textureLoad(veilTex,tap,0).rgb;
        }
    }
    return light;
}

// Integer avalanche keeps the same masonry and rock field on both backends.
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Back-to-front ash billboards on fixed world planes. Advect by a whole
// hash period each cycle so the wind can blow continuously across the seam.
fn motes(color: vec3f, worldEye: vec3f, worldRay: vec3f, axis: vec2f, dist: f32, phase: f32, pixelSize: f32, moved: bool, turn: f32, normal: vec3f) -> vec3f {
    var result: vec3f = color;
    var right: vec2f = vec2f(axis.y,-axis.x);
    var ray: vec3f = vec3f(dot(worldRay.xz,right),worldRay.y,dot(worldRay.xz,axis));
    var eye: vec3f = vec3f(dot(worldEye.xz,right),worldEye.y,dot(worldEye.xz,axis));
    if (uniforms.particles <= 0.0 || ray.z < 0.001 || (turn >= 1.0 && ray.z < 0.055)) { return result; }
    var solar: vec2f = vec2f(0.201,0.113+0.30*uniforms.sunHeight);
    var originX: f32 = floor(worldEye.x*8.0)*0.125;
    var focalDepth: f32 = 0.85+27.0*uniforms.focus*uniforms.focus;
    var cycle: f32 = phase*0.15915494309;
    for (var i: i32 = 0; i < 24; i++) {
        var k: f32 = f32(i);
        var z: f32 = 25.0-1.9*min(k,9.0)-0.89*max(k-9.0,0.0)+0.21*sin(k*7.37);
        var depth: f32 = z-eye.z;
        var originalDepth: f32 = depth;
        if (moved) {
            // Continue the same planes on either side of the original basin.
            depth -= 30.0*floor((depth-0.23)/30.0);
            z = eye.z+depth;
        }
        var t: f32 = depth/ray.z;
        if (depth < 0.23) { break; }
        if (t >= dist) { continue; }
        var p: vec2f = eye.xy+t*ray.xy;
        if (p.y < 0.0) { continue; }
        if (turn >= 1.0 && p.y > 15.0) { continue; }
        var pitch: f32 = 0.39+0.095*cos(3.71*k);
        var wave: f32 = 0.41*p.x+0.26*z-phase;
        var curl: f32 = sin(wave)+0.33*sin(2.1*p.y+1.7*wave+1.7*phase);
        var stream: f32 = p.y-2.5-1.25*sin(wave)-0.52*sin(0.72*p.x+phase+0.3*z);
        // Bound the density across the disc before testing its centre.
        var nearStream: f32 = max(0.0,abs(stream)-0.16);
        var swarm: f32 = exp(-nearStream*nearStream*0.85);
        var drift: f32 = 32.0*cycle+2.8*uniforms.wind+0.56*sin(phase+k);
        var flow: vec2f = vec2f(0.52,1.1);
        var offset: vec2f = vec2f(drift,0.34*sin(phase*2.0+k));
        var grid: vec2f = p/pitch-offset-flow*curl;
        var cell: vec2f = floor(grid);
        var id: vec2f = vec2f(cell.x-32.0*floor(cell.x/32.0),cell.y+137.0*k);
        var seed: f32 = hashCell(vec2i(id));
        var coverage: f32 = uniforms.particles*(0.064+0.88*swarm);
        if (seed > coverage+0.02) { continue; }
        var a: f32 = hashCell(vec2i(id+vec2f(31.0,17.0)));
        var b: f32 = hashCell(vec2i(id+vec2f(72.0,91.0)));
        var c: f32 = hashCell(vec2i(id+vec2f(53.0,45.0)));
        var flutter: f32 = phase*3.0+6.2831853*a+k;
        var center: vec2f = vec2f(0.5)+0.39*(vec2f(a,b)-vec2f(0.5))+0.041*vec2f(sin(flutter),cos(flutter));
        // Apply the curl to the centre only. Invert the displacement along
        // its fixed direction, then measure distance on the billboard plane.
        var local: vec2f = fract(grid)-center;
        if (dot(local,local) > 0.15) { continue; }
        var anchor: vec2f = (cell+center+offset)*pitch;
        var shift: vec2f = pitch*flow;
        var rate: f32 = 0.41*shift.x;
        var slopes: vec2f = vec2f(rate,2.1*shift.y+1.7*rate);
        var bend: f32 = curl;
        for (var j: i32 = 0; j < 2; j++) {
            var at: vec2f = anchor+shift*bend;
            var u: f32 = 0.41*at.x+0.26*z-phase;
            var v: f32 = 2.1*at.y+1.7*u+1.7*phase;
            var slope: f32 = slopes.x*cos(u)+0.33*slopes.y*cos(v);
            bend += (sin(u)+0.33*sin(v)-bend)/(1.0-slope);
        }
        var mote: vec2f = anchor+shift*bend;
        var delta: vec2f = p-mote;
        // Conserve light through defocus. Keep the whole soft rim inside
        // the cell even where the wind compresses neighbouring centres.
        var size: f32 = 0.95*pitch*(0.013+0.020*c+0.044*pow(c,12.0));
        var blur: f32 = min(0.17*pitch,0.083*uniforms.aperture*abs(1.0-depth/focalDepth));
        var aa: f32 = max(0.0001,pixelSize*depth*0.71);
        var clearance: vec2f = (vec2f(0.5)-abs(center-vec2f(0.5)))/(vec2f(1.0)+0.95*shift);
        var limit: f32 = min(0.195,0.8*min(clearance.x,clearance.y))*pitch;
        var radius: f32 = min(limit,sqrt(size*size+blur*blur+aa*aa));
        var r: f32 = length(delta)/radius;
        if (moved) {
            // Project onto the film plane at the depth of the mote. The
            // optical axis stays fixed across an oblique wide-angle shot.
            var offset3: vec3f = vec3f(right.x*delta.x,delta.y,right.y*delta.x);
            var filmOffset: vec3f = offset3-worldRay*(dot(offset3,normal)/max(0.0001,dot(worldRay,normal)));
            r = mix(r,length(filmOffset)/radius,turn);
        }
        if (r >= 1.25) { continue; }
        var heading: f32 = 0.41*mote.x+0.26*z-phase;
        var band: f32 = mote.y-2.5-1.25*sin(heading)-0.52*sin(0.72*mote.x+phase+0.3*z);
        coverage = uniforms.particles*(0.064+0.88*exp(-band*band*0.85));
        // Out-of-focus embers develop the bright rim of an aperture disc.
        var defocus: f32 = smoothstep(0.4,2.7,blur/max(0.0001,size+aa));
        var rim: f32 = exp(-46.0*(r-0.80)*(r-0.80));
        var profile: f32 = mix(1.0-smoothstep(0.52,1.24,r),(0.72+0.38*rim)*(1.0-smoothstep(0.84,1.02,r)),defocus);
        var layerAlpha: f32 = profile*size*size/(radius*radius);
        if (moved) {
            var farFade: f32 = 1.0-smoothstep(23.0,30.0,depth);
            var air: f32 = (1.0-smoothstep(7.0,14.0,mote.y))*smoothstep(0.055,0.34,ray.z);
            layerAlpha *= mix(step(0.23,originalDepth),farFade*air,turn);
        }
        layerAlpha *= smoothstep(0.23,0.95,depth)*smoothstep(0.0,0.35,dist-t);
        layerAlpha *= smoothstep(-0.02,0.02,coverage-seed)*smoothstep(0.12,0.7,mote.y);
        var ember: f32 = smoothstep(0.53,0.71,hashCell(vec2i(id+vec2f(11.0,61.0))));
        var flash: f32 = 0.27+pow(abs(sin(flutter+heading)),8.0);
        // Backlit flakes brighten as they leave the shadow of a monument.
        var centerXZ: vec2f = right*mote.x+axis*z;
        var sun: f32 = visibility(vec3f(centerXZ.x,mote.y,centerXZ.y),solar,originX);
        var toSun: vec2f = (mote-eye.xy)/depth-solar;
        var scatter: f32 = 1.0/(1.0+8.0*dot(toSun,toSun));
        if (moved) {
            var direction: vec3f = normalize(vec3f(centerXZ.x,mote.y,centerXZ.y)-worldEye);
            scatter = mix(scatter,1.0/(1.0+16.0*max(0.0,1.0-dot(direction,normalize(vec3f(solar,1.0))))),turn);
        }
        var light: vec3f = vec3f(0.008,0.004,0.006)+ember*flash*vec3f(16.0,3.2,0.34)*(0.19+sun*(0.81+1.1*scatter));
        result = mix(result,light,min(0.94,layerAlpha));
    }
    return result;
}

fn draw(pixel: vec2f) -> vec4f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var aspect: f32 = uniforms.resolution.x/uniforms.resolution.y;
    var scale: f32 = max(1.0,1.37/aspect);
    var uv: vec2f = (pixel-0.5*uniforms.resolution)*scale/uniforms.resolution.y;
    var eye: vec3f = vec3f((uniforms.travel-0.5)*72.0,1.9+3.9*uniforms.altitude,(uniforms.approach-0.5)*10.0);
    var ray: vec3f = normalize(vec3f(uv.x-0.002*eye.x+0.09*sin(phase),uv.y+0.144,1.13));
    let moved = rigChanged();
    var turn: f32 = rigBlend();
    var normal: vec3f = rigDirection(vec3f(0.0,0.0,1.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    if (moved) {
        var film: vec2f = uv*rigFov();
        ray = normalize(vec3f(film.x-0.002*eye.x+0.09*sin(phase),film.y+0.144,1.13));
        ray = rigDirection(ray,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
        eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    }

    // Refract the distant image through thin layers of hot air near the ground.
    // Use a closed orbit for advection so the distortion loops with the camera.
    var screen: vec2f = pixel/uniforms.resolution;
    var band: f32 = ray.y+0.055;
    var air: vec2f = vec2f(uv.x+0.023*eye.x,band)+vec2f(0.06*sin(phase),0.012*cos(phase));
    var heat: f32 = (0.00038+0.0014*uniforms.upheaval)*exp(-70.0*band*band)/scale;
    var ripple: f32 = sin(61.0*air.x+273.0*air.y+3.0*phase+2.1*sin(39.0*air.x-4.0*phase));
    var bend: vec2f = vec2f(0.31*cos(51.0*air.x+166.0*air.y-phase),ripple+0.47*sin(113.0*air.x-427.0*air.y-5.0*phase));
    var surface: vec4f = reconstruct(screen+heat*bend/vec2f(aspect,1.0));
    // Blend the two world-aligned sets only at a grazing angle. This
    // keeps the ash stationary in the world as the camera turns.
    var direct: vec3f = surface.rgb;
    var side: f32 = 0.0;
    var px: f32 = scale/uniforms.resolution.y;
    if (moved) {
        side = turn*smoothstep(0.59,0.81,abs(ray.x)/max(length(ray.xz),0.0001));
        px *= rigFov();
    }
    for (var plane = 0; plane < 2; plane++) {
        var axis: vec2f = vec2f(0.0,sign(ray.z));
        if (side >= 1.0 || plane == 1) { axis = vec2f(sign(ray.x),0.0); }
        var layer: vec3f = motes(surface.rgb,eye,ray,axis,surface.a,phase,px,moved,turn,normal);
        if (plane == 0) { direct = layer; }
        else { direct = mix(direct,layer,side); }
        if (side <= 0.0 || side >= 1.0) { break; }
    }
    var spill: vec3f = lensLight(screen);
    // The lens veil estimates the brightness around each flake or glint.
    // Give isolated lights more exposure than a wide patch of sunlit dust.
    var weights: vec3f = vec3f(0.27,0.62,0.11);
    var source: f32 = dot(direct,weights);
    var surround: f32 = dot(spill,weights);
    var isolation: f32 = source/(source+0.18+7.0*surround);
    var glint: f32 = isolation*smoothstep(0.26,1.55,source);
    var veil: f32 = 0.22+0.92*smoothstep(0.0,0.62,source);
    var col: vec3f = direct*(0.84+1.15*glint)+spill*veil;
    var lum: f32 = dot(col,weights);
    col = mix(col,lum*vec3f(0.74,0.91,1.0),uniforms.ash);
    col = max(vec3f(0.0),col-vec3f(0.017,0.005,0.0025));
    // Compress the solar disc as a whole to keep the cloud bands visible.
    var light: vec3f = col*vec3f(1.02,0.842,0.57)/(1.0+0.058*lum);

    // Retain amber in the dust and ease the hottest light toward ivory.
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,weights);
    var highlight: f32 = smoothstep(1.7,8.0,y);
    var x: vec3f = mix(light,vec3f(y),0.071*highlight);
    var film: vec3f = x*(x+vec3f(0.092))/(x*(x+vec3f(0.52))+vec3f(0.38));
    var chroma: vec3f = light*((peak+0.092)/(peak*(peak+0.52)+0.38));
    var black: vec3f = vec3f(0.009,0.013,0.026);
    var display: vec3f = mix(black,vec3f(1.0),sqrt(mix(film,chroma,0.085*(1.0-highlight))));
    var seed: f32 = hashCell(vec2i(floor(pixel)));
    var grain: f32 = 0.5*sin(6.28318530718*seed+phase*23.0);
    if (nmExtendedColor) { return vec4f(nmP3ToWorking(display+vec3f(grain*0.013)),1.0); }
    return vec4f(clamp(display+vec3f(grain*0.013),vec3f(0.0),vec3f(1.0)),1.0);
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
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return nmCompositeAlpha(draw(pos.xy), pos.xy); }
