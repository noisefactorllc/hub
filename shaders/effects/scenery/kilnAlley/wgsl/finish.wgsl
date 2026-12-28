// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    heat: f32,
    glaze: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var claySampler: sampler;
@group(0) @binding(2) var worldTex: texture_2d<f32>;
@group(0) @binding(3) var clayTex: texture_2d<f32>;
@group(0) @binding(4) var latheTex: texture_2d<f32>;
@group(0) @binding(5) var sieveTex: texture_2d<f32>;
@group(0) @binding(6) var woodTex: texture_2d<f32>;
@group(0) @binding(7) var binsTex: texture_2d<f32>;
@group(0) @binding(8) var flameTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn turnTime() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn gradeY(z: f32) -> f32 { return 0.117*z; }

@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(11) var<uniform> alpha: f32;
@group(0) @binding(12) var inputTex: texture_2d<f32>;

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

fn shotEye() -> vec3f {
    var t: f32 = turnTime();
    var z: f32 = -0.041+0.79*(uniforms.approach-0.5)+0.071*sin(2.0*t);
    return vec3f(0.503+0.399*(uniforms.travel-0.5),1.213+0.371*(uniforms.altitude-0.5)+gradeY(z),z);
}
fn camera() -> vec3f {
    var origin: vec3f = shotEye();
    if (!rigChanged()) { return origin; }
    // Follow the grade between the firing chambers and the shelves.
    var slide: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),3.5);
    var reach: f32 = 11.75;
    if (slide.z<0.0) { reach = 15.21; }
    var dz: f32 = slide.z/sqrt(1.0+(slide.z/reach)*(slide.z/reach));
    var z: f32 = origin.z+dz;
    var under: f32 = smoothstep(0.4,2.7,-z);
    var recentre: f32 = smoothstep(0.0,2.4,abs(dz));
    var mid: f32 = mix(origin.x,-0.095+under*0.153,recentre);
    var width: f32 = 0.758+under*0.213-mid;
    if (slide.x<0.0) { width = 1.033+mid; }
    var x: f32 = mid+slide.x/sqrt(1.0+(slide.x/width)*(slide.x/width));
    var ground: f32 = gradeY(z)+0.121*(min(0.0,z)-min(0.0,origin.z))+0.113*max(0.0,z-7.5);
    var bank: f32 = smoothstep(1.3,4.7,z);
    var head: f32 = origin.y-gradeY(origin.z)+0.229*bank;
    var clearance: f32 = head-0.673-0.245*bank;
    if (slide.y>0.0) {
        var gate: f32 = min(abs(z+6.8),abs(z+16.8));
        clearance = mix(2.01,3.79,smoothstep(0.73,3.1,gate))-head;
    }
    var climb: f32 = slide.y/clearance;
    return vec3f(x,ground+head+slide.y/sqrt(1.0+climb*climb),z);
}

fn shotRay(uv: vec2f) -> vec3f {
    var t: f32 = turnTime();
    var narrow: f32 = 1.0-smoothstep(0.69,1.41,uniforms.resolution.x/uniforms.resolution.y);
    var lens: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.397);
    var yz: vec2f = turn(vec2f(lens.y,1.076-0.427*narrow),-0.087+0.013*cos(2.0*t));
    var xz: vec2f = turn(vec2f(lens.x,yz.y),0.163+0.031*sin(t)+0.022*narrow);
    return normalize(vec3f(xz.x,yz.x,max(0.003,xz.y)));
}

fn viewRay(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return shotRay(uv); }
    var film: vec2f = vec2f(0.5)+(uv-vec2f(0.5))*rigFov();
    return rigDirection(shotRay(film),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn kilnID(z: f32) -> f32 { return clamp(floor((z-3.481)/3.371+0.5),0.0,4.0); }
fn mouth(k: f32) -> vec3f {
    var z: f32 = 3.481+3.371*k;
    return vec3f(-1.761,gradeY(z)+1.113,z);
}
fn flameTint() -> vec3f { return vec3f(1.0,0.211,0.017); }
fn glow(k: f32) -> f32 {
    var t: f32 = turnTime();
    var f: f32 = 0.131*sin(t*8.0+k*2.71)+0.071*cos(t*13.0-k*1.71)+0.037*sin(t*19.0+k*9.17);
    return (0.51+1.19*uniforms.heat+f)*(0.701+0.19*cos(3.511*k)+0.121*bell(k*9.1));
}

fn clayAt(p: vec2f) -> vec4f {
    let q = abs(fract(p/9.0)*2.0-vec2f(1.0))*958.999;
    return textureSampleLevel(clayTex,claySampler,(q+vec2f(0.5))/960.0,0.0);
}
fn flameAt(p: vec2f) -> vec4f {
    let q = clamp(p*252.0+vec2f(255.5,0.5),vec2f(0.0),vec2f(510.999,494.999));
    return textureSampleLevel(flameTex,claySampler,(q+vec2f(0.5))/vec2f(512.0,496.0),0.0);
}
fn sideOf(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }
fn reciprocal(x: f32) -> f32 { return sideOf(x)/max(0.00000001,abs(x)); }
fn inverseRay(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.00000001));
}
fn fireSpread(z: f32, k: f32) -> f32 {
    var offset: f32 = z-mouth(k).z;
    if (k==0.0 && offset<0.0) { return 1.0; }
    if (k==4.0 && offset>0.0) { return 1.0; }
    return 1.0-smoothstep(1.171,1.6855,abs(offset));
}
fn flameLight(p: vec3f, n: vec3f, ray: vec3f, albedo: vec3f, wet: f32) -> vec3f {
    var k: f32 = kilnID(p.z);
    var source: vec3f = mouth(k);
    var delta: vec3f = source-p;
    var dist: f32 = dot(delta,delta);
    var lightDir: vec3f = delta*inverseSqrt(max(dist,0.00001));
    var r: vec3f = reflect(ray,n);
    var align: f32 = sat(dot(lightDir,r));
    var spread: f32 = fireSpread(p.z,k);
    var power: f32 = glow(k)*0.917*spread/(0.79+dist);
    var sky: vec3f = vec3f(0.481,0.521,0.617)*(0.31+0.61*sat(0.47+0.53*n.y));
    var ambient: f32 = 0.871+0.219*smoothstep(0.13,1.71,1.591-p.x);
    var c: vec3f = albedo*sky*ambient;
    c += flameTint()*power*(albedo*(0.431+1.31*sat(dot(n,lightDir)))+vec3f(wet*pow(align,17.0)*1.71));
    c += vec3f(0.211,0.237,0.279)*ambient*wet*pow(sat(dot(r,normalize(vec3f(0.041,0.491,1.0)))),11.71);
    return c;
}

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c,vec3f(0.0));
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,vec3f(0.24,0.68,0.08));
    var hot: f32 = smoothstep(1.2,6.0,y);
    var x: vec3f = mix(light,vec3f(y),0.26*hot);
    var film: vec3f = x*(x+vec3f(0.046))/(x*(x+vec3f(0.25))+vec3f(0.32));
    var colorGain: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    var outputRGB: vec3f = sqrt(mix(film,colorGain,0.22-0.17*hot));
    // Leave room for the bloom and vibrance passes above the hot coals.
    var peakOutput: f32 = max(outputRGB.x,max(outputRGB.y,outputRGB.z));
    var shoulder: f32 = max(0.0,peakOutput-0.77);
    return outputRGB*((0.77+shoulder/(1.0+3.1*shoulder))/max(0.77,peakOutput));
}

// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    var sheets: i32 = 7;
    if (rigChanged()) { sheets = 17; }
    for (var k: i32 = 0; k < sheets; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        if (k>=7) { z = 1.5-f32(k-6)*2.45; }
        var dist: f32 = (z-eye.z)/max(0.05,ray.z);
        if (rigChanged()) {
            if (abs(ray.z)<0.00001) { break; }
            dist = (z-eye.z)/ray.z;
        }
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.56+0.04*abs(z);
        var flow: vec2f = (p-(vec2f(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        if (k>=7) {
            var air: f32 = p.y-0.238*z;
            fade *= 0.44*(1.0-smoothstep(1.61,3.07,abs(p.x)))*(1.0-smoothstep(2.71,5.31,air));
        }
        var mask: f32 = 1.0-smoothstep(0.069,0.096,length(delta));
        light += mask*vec3f(3.71,0.729,0.049)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes;
}

fn shadeGlazedJar(eye: vec3f, ray: vec3f, depth: f32, localP: vec3f, normal: vec3f, key: vec4f, id: i32, inside: f32) -> vec3f {
    var p: vec3f = eye + depth * ray;
    var u: f32 = localP.y / key.x;
    var ring: vec2f = localP.xz * inverseSqrt(max(0.00000001, dot(localP.xz, localP.xz)));
    var m: vec4f = clayAt(localP.xy + vec2f(localP.z, f32(id)));
    var s: vec4f = clayAt((localP.xy + localP.zy * vec2f(0.531, -0.631)) * 3.39);
    var angle: f32 = atan2(ring.y,sideOf(ring.x)*max(abs(ring.x),0.00001));
    var band: f32 = 40.0*(0.5+angle*0.159154943);
    var drip: f32 = 0.0;
    var bead: f32 = 0.0;
    var runEdge: f32 = 0.0;
    for (var i: i32 = 0; i<3; i++) {
        var k: f32 = floor(band)+f32(i)-1.0;
        var slot: f32 = k-40.0*floor(k/40.0);
        var reach: f32 = hashCell(vec2i(vec2f(slot,f32(id)+91.0)));
        var bulge: f32 = hashCell(vec2i(vec2f(slot,f32(id)+123.0)));
        var tube: f32 = band-k-0.193-0.61*bulge+0.21*(m.y-0.51)+0.081*(s.x-0.5);
        var deep: f32 = max(0.0,0.87-u-0.761*reach*reach-0.091*bulge);
        var r: f32 = length(vec2f(tube,deep*17.31));
        var width: f32 = 0.117+0.291*bulge+0.217*sat((u-0.671)*5.1);
        var delta: f32 = r-width;
        var amount: f32 = 1.0-smoothstep(-0.09,0.071,delta);
        drip = max(drip,amount);
        var drop: f32 = bell(11.71*delta);
        bead = max(bead,drop);
        runEdge += tube*drop;
    }
    drip = max(drip,smoothstep(0.74,0.91,u+0.11*m.x));
    bead *= 1.0-smoothstep(0.71,0.91,u);
    var ridge: f32 = sin(localP.y * 112.0 + 1.31 * m.x + key.z);
    var thrownLine: f32 = 0.021;
    if (id==1) { thrownLine = 0.131; }
    var tangent: vec3f = vec3f(-ring.y, 0.0, ring.x);
    var n: vec3f = normalize(normal + vec3f(0.0, thrownLine * ridge + 0.083 * bead, 0.0) + tangent * (0.19 * (m.x - 0.5) + 0.31 * runEdge) + 0.137 * (s.xyz - vec3f(0.5)));

    // Deep stoneware & jewel-like vitreous Oribe-celadon, olive-ash & rust-tenmoku glazes.
    var clayColor: vec3f = mix(vec3f(0.30, 0.12, 0.055), vec3f(0.56, 0.36, 0.18), key.z);
    var overGlaze: vec3f = vec3f(0.52, 0.44, 0.26);
    if (id == 6) { clayColor = vec3f(0.085, 0.072, 0.060); overGlaze = vec3f(0.28, 0.24, 0.18); }
    if (id == 0) { clayColor = vec3f(0.271, 0.039, 0.019); overGlaze = vec3f(0.62, 0.42, 0.20); }
    if (id == 1) { clayColor = vec3f(0.11, 0.18, 0.065); overGlaze = vec3f(0.36, 0.42, 0.22); }
    if (id == 2) { clayColor = vec3f(0.011, 0.171, 0.129); overGlaze = vec3f(0.39, 0.61, 0.449); }
    if (key.y == 1.0) { clayColor = vec3f(0.48, 0.58, 0.44); overGlaze = vec3f(0.64, 0.68, 0.56); }
    var albedo: vec3f = mix(clayColor, mix(clayColor * 0.55, overGlaze, 0.619), drip * uniforms.glaze);
    albedo = mix(albedo, overGlaze * 1.18, bead * uniforms.glaze * 0.073);
    albedo *= (0.78 + 0.95 * m.x) * (1.0 - 0.38 * m.w);

    var c: vec3f = flameLight(p, n, ray, albedo, 0.0);
    var layer: f32 = smoothstep(0.311,0.671,0.719*m.y+0.33*s.x);
    c *= 0.341+0.739*layer;
    var r: vec3f = reflect(ray, n);
    var fresnel: f32 = 0.319 + 0.681 * pow(sat(1.0 + dot(ray, n)), 4.4);
    var smoothness: f32 = 0.28 + 0.72 * uniforms.glaze;
    c += vec3f(0.117, 0.093, 0.053) * bead * smoothness * (0.28 + 0.72 * s.y) * sat(0.55 + n.y);

    var sky: vec3f = vec3f(0.47, 0.57, 0.73) * smoothstep(0.26, 0.36, r.y) * smoothstep(-0.73, -0.30, r.z);
    sky += vec3f(2.11, 2.51, 2.97) * bell((r.y - 0.55) * 65.0) * smoothstep(-0.59, 0.21, r.z);
    sky += vec3f(0.113, 0.151, 0.173) * smoothstep(0.13, 0.71, -r.z) * smoothstep(-0.31, -0.14, r.y);
    sky *= (0.55 + 0.45 * smoothstep(0.27, 0.39, fract(4.71 * r.z + 1.93 * r.x))) * (0.35 + 1.15 * m.y);
    var lamp: vec3f = mouth(0.0) - p;
    var dir: vec3f = normalize(lamp);
    var dotL: f32 = sat(dot(r, dir));
    var high: f32 = pow(dotL, 128.0) * smoothstep(-0.27, 0.16, r.y + 0.19 * s.y);
    var reflection: vec3f = vec3f(1.12, 0.32, 0.032) * glow(0.0) * (38.0 * high + 2.4 * pow(dotL, 8.0));
    reflection *= (0.74 + 0.58 * sin(turnTime() * 4.0 + r.y * 19.71 + 7.37 * s.x)) * (0.54 + 0.84 * s.y);
    if (r.x< -0.19) {
        var flight: f32 = (-2.511-p.x)/r.x;
        var land: vec3f = p+r*flight-mouth(0.0);
        var kiln: vec4f = flameAt(vec2f(0.79*land.z,land.y+0.917));
        var slit: f32 = smoothstep(-0.93,-0.719,land.y);
        reflection += vec3f(17.71,4.31,0.231)*(kiln.y+0.61*kiln.z)*slit;
    }
    var field: vec4f = clayAt(vec2f(localP.x-0.731*localP.z,localP.y)*1.391);
    var kilnEdge: f32 = smoothstep(0.71,0.971,dotL);
    var run: f32 = smoothstep(0.39,0.63,0.411*m.x+0.31*s.y+0.43*field.y);
    var filament: f32 = bell((r.y-dir.y-0.061*s.y)*17.3);
    var windowBand: f32 = smoothstep(0.117,0.391,r.y)*(1.0-smoothstep(0.51,0.737,r.y));
    var rimLight: f32 = bell((r.y-0.59-0.371*r.x)*39.31);
    sky += vec3f(0.89,1.031,1.21)*rimLight*step(0.0,r.y);
    sky *= 0.41+1.43*layer;
    var spall: f32 = sq(smoothstep(0.39,0.81,0.631*field.w+0.41*field.y+0.111*s.z));
    sky += vec3f(2.11,2.19,2.31)*spall*(windowBand+0.13);
    reflection += vec3f(1.71,0.31,0.037)*glow(0.0)*kilnEdge*(0.39+0.79*filament);
    reflection *= 0.27+1.71*sq(field.x)+3.711*spall;
    var occlusion: f32 = (0.44 + 0.56 * smoothstep(0.0, 0.28, u)) * (1.0 - 0.90 * inside);
    if (key.y == 1.0) { c += clayColor * 0.14; sky *= 0.24; }
    c += (sky + reflection) * fresnel * smoothness * (0.71 + 0.29 * drip + 0.19 * bead);
    var fleck: vec4f = clayAt(3.19*vec2f(localP.y,localP.x-0.531*localP.z));
    var sampleR: f32 = pow(sat(0.67*s.z+0.231*fleck.x+0.17*fleck.y),6.0);
    var windowLight: f32 = smoothstep(-0.131,0.71,r.y+0.291*fleck.x);
    var bandLight: f32 = smoothstep(0.0,0.91,n.y)*0.69+smoothstep(0.59,0.89,u)*0.31;
    var enamel: vec3f = mix(vec3f(0.29,0.27,0.23),vec3f(0.451,0.651,0.891),windowLight);
    c += enamel*sat(uniforms.glaze*1.31)*(windowLight*0.29+bandLight)*sampleR;
    c *= 0.39+0.971*fleck.z;
    c += overGlaze*sq(run)*uniforms.glaze*drip*sat(0.71-0.53*n.x)*sq(s.y);
    if (id==2 || id==0) {
        var runs: vec4f = clayAt(vec2f(2.19*localP.x-1.71*localP.z+0.031*s.x,localP.y*0.217));
        var glazeDepth: f32 = (0.231+1.171*sq(runs.y))*drip*uniforms.glaze;
        c *= 1.0-0.57*glazeDepth;
        c += overGlaze*glazeDepth*(0.17+0.611*sq(runs.x))*(0.431+1.19*field.y);
    }
    c += albedo*(0.047+0.091*s.y)*sat(0.57-0.49*n.x+0.47*n.y);
    var highlight: f32 = sq(sat(dot(normalize(vec3f(-0.329,0.771,0.719)),r)));
    c += vec3f(2.1,2.3,2.71)*pow(highlight,31.0)*uniforms.glaze;
    var sparkle: f32 = smoothstep(0.811,0.957,0.63*fleck.z+0.47*s.z);
    c += vec3f(1.51,0.77,0.231)*sparkle*kilnEdge*sq(sat(dotL));
    c += vec3f(0.81,0.93,1.091)*sparkle*sq(windowLight);
    return c * occlusion;
}

// Analytic truncated cones joined by a continuous normal profile.
fn thrown(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    var uv: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.000001,abs(ray.z))));
    var tile: vec2i = clamp(vec2i((uv+vec2f(1.0))*vec2f(64.0,46.0)),vec2i(0),vec2i(127,91));
    if (rigChanged()) {
        tile = clamp(vec2i((uv+vec2f(1.0))*vec2f(32.0,46.0)),vec2i(0),vec2i(63,91));
        if (ray.z<0.0) { tile.x += 64; }
    }
    var words: vec4f = textureLoad(sieveTex,tile,0);
    var depth: f32 = hit.w;
    var id: i32 = -1;
    var normal: vec3f = vec3f(0.0);
    var localP: vec3f = vec3f(0.0);
    var key: vec4f = vec4f(0.0);
    var inside: f32 = 0.0;
    for (var lane: i32 = 0; lane<4; lane++) {
        var bits: u32 = u32(words[lane]);
        for (var j: i32 = 0; j<20; j++) {
            if (bits==0u) { break; }
            var k: i32 = 20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
            bits = bits & (bits-1u);
            var pos: vec4f = textureLoad(latheTex,vec2i(0,k),0);
            var param: vec4f = textureLoad(latheTex,vec2i(1,k),0);
            var o: vec3f = eye-pos.xyz;
            var segmentZ: f32 = o.z+depth*ray.z;
            if (max(o.z,segmentZ)< -1.11*pos.w || min(o.z,segmentZ)>1.11*pos.w) { continue; }
            var inv: f32 = 1.0/max(0.000001,dot(ray.xz,ray.xz));
            var closest: f32 = -dot(o.xz,ray.xz)*inv;
            // For nearly vertical rays center the quadratic within the vessel.
            var steep: bool = abs(ray.y)>0.935;
            if (steep) { closest = (0.5*param.x-o.y)/ray.y; }
            var center: vec2f = o.xz+closest*ray.xz;
            var disc: f32 = sq(pos.w*1.07)-dot(center,center);
            if (!steep && disc<0.0) { continue; }
            var y: f32 = o.y+closest*ray.y;
            var dy: f32 = abs(ray.y)*sqrt(max(0.0,disc)*inv);
            if (steep) { dy = param.x; }
            if (y+dy<0.0 || y-dy>param.x*1.01) { continue; }
            var a: vec4f = textureLoad(latheTex,vec2i(2,k),0);
            if (ray.y>0.00001 && o.y<0.0) {
                var footT: f32 = -o.y/ray.y;
                if (footT<depth && length(o.xz+footT*ray.xz)<a.x) {
                    id = k;
                    depth = footT;
                    localP = o+ray*depth;
                    key = param;
                    inside = -1.0;
                    normal = vec3f(0.0,-1.0,0.0);
                }
            }
            for (var i: i32 = 0; i<18; i++) {
                var b: vec4f = textureLoad(latheTex,vec2i(i+3,k),0);
                if (y+dy>=min(a.y,b.y) && y-dy<=max(a.y,b.y)) {
                    var dr: f32 = b.x-a.x;
                    var stepY: f32 = b.y-a.y;
                    var radius: f32 = a.x*stepY+dr*(y-a.y);
                    var speed: f32 = dr*ray.y;
                    var A: f32 = sq(stepY)/inv-speed*speed;
                    var B: f32 = -radius*speed;
                    if (steep) {
                        A = sq(stepY)*dot(ray.xz,ray.xz)-speed*speed;
                        B += sq(stepY)*dot(center,ray.xz);
                    }
                    var C: f32 = dot(center,center)*sq(stepY)-radius*radius;
                    var H: f32 = B*B-A*C;
                    if (H>0.0 && abs(A)>0.000000000001) {
                        var root: f32 = sqrt(H);
                        for (var s: i32 = 0; s<2; s++) {
                            var d: f32 = closest+(-B+root*(2.0*f32(s)-1.0))/A;
                            var u: f32 = (o.y+ray.y*d-a.y)/stepY;
                            if (d<depth && d>0.0 && u>=0.0 && u<=1.0) {
                                depth = d;
                                localP = o+ray*d;
                                var radial: vec2f = normalize(localP.xz);
                                var n: vec2f = normalize(mix(a.zw,b.zw,u));
                                normal = vec3f(n.x*radial.x,n.y,n.x*radial.y);
                                key = param;
                                id = k;
                                inside = step(14.5,f32(i));
                            }
                        }
                    }
                }
                a = b;
            }
            if (ray.y< -0.00001) {
                var floorT: f32 = (param.x*0.21-o.y)/ray.y;
                if (floorT>0.0 && floorT<depth && length(o.xz+floorT*ray.xz)<a.x) {
                    id = k;
                    depth = floorT;
                    localP = o+ray*depth;
                    key = param;
                    inside = 1.0;
                    normal = vec3f(0.0,1.0,0.0);
                }
            }
        }
    }
    if (id<0) { return hit; }
    if (inside<0.0) {
        var clay: vec4f = clayAt(localP.xz*4.731);
        var wheel: f32 = sin(317.0*length(localP.xz)+1.719*clay.w);
        var foot: vec3f = vec3f(0.213,0.093,0.047)*(0.671+clay.y+0.091*wheel);
        return vec4f(flameLight(eye+depth*ray,normal,ray,foot,0.021),depth);
    }
    var c: vec3f = shadeGlazedJar(eye,ray,depth,localP,normal,key,id,inside);
    return vec4f(c,depth);
}

fn canopy(ray: vec3f, bg: vec4f) -> vec4f {
    var q: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.000001,abs(ray.z))));
    var cell: vec2i = clamp(vec2i(floor((q+vec2f(1.0))*vec2f(28.0,23.0))),vec2i(0),vec2i(55,45));
    var groups: i32 = 12;
    if (rigChanged()) {
        groups = 28;
        cell = clamp(vec2i(floor((q+vec2f(1.0))*vec2f(14.0,23.0))),vec2i(0),vec2i(27,45));
        if (ray.z<0.0) { cell.x += 28; }
    }
    var nearest: f32 = bg.a;
    var normal: vec3f = vec3f(0.0,1.0,0.0);
    var point: vec3f = vec3f(0.0);
    var tangent: vec3f = vec3f(0.0);
    var seed: f32 = 0.0;
    var radial: f32 = 0.0;
    var kind: i32 = -1;
    var vein: f32 = 0.0;
    for (var i: i32 = 0; i < groups; i++) {
        var words: vec4f = textureLoad(binsTex,cell+vec2i(56*i,0),0);
        if (dot(vec4f(1.0),words)<0.5) { continue; }
        for (var lane: i32 = 0; lane < 4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j < 20; j++) {
                if (bits == 0u) { break; }
                var k: i32 = 20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var a: vec4f = textureLoad(woodTex,vec2i(k,2*i),0);
                var b: vec4f = textureLoad(woodTex,vec2i(k,2*i+1),0);
                var tip: f32 = b.w;

                var axis: vec3f = b.xyz-a.xyz;
                var leaf: bool = (i>=3 && k>=2 && (k-2)%13!=0) || i==11;
                if (leaf) {
                    var mid: vec3f = a.xyz+0.47*axis;
                    var advance: f32 = dot(ray,mid);
                    var sta: f32 = dot(axis,axis);
                    var offset: vec3f = mid-ray*advance;
                    if (dot(offset,offset)>0.32*sta || advance>nearest+0.63 || advance< -0.23) { continue; }
                    var key: f32 = hashCell(vec2i(vec2f(f32(i),f32(k))));
                    var up: vec3f = vec3f(0.57*(key-0.5),1.0,0.69*(key-0.37));
                    if (i==11) { up = vec3f(0.0,1.0,0.0); }
                    var width: vec3f = normalize(cross(axis,up))*sqrt(sta);
                    var n: vec3f = normalize(cross(width,axis));
                    var speed: f32 = dot(n,ray);
                    if (abs(speed)<0.0001) { continue; }
                    var hit: f32 = dot(n,a.xyz)/speed;
                    if (hit<0.016 || hit>=nearest) { continue; }
                    var q: vec3f = ray*hit-a.xyz;
                    var u: f32 = dot(axis,q)/sta;
                    var v: f32 = abs(dot(width,q))/sta;
                    if (u<0.0 || u>1.0 || v>0.423) { continue; }
                    // Lobes around a shared petiole, veins follow the lobe axes.
                    var d: vec2f = vec2f(u-0.347,v);
                    var spine: f32 = min(u-0.347,0.991-u)-2.37*v;
                    var l: vec2f = vec2f(0.791*d.x+0.611*d.y,0.791*d.y-0.611*d.x);
                    var m: vec2f = vec2f(0.211*d.x+0.977*d.y,0.211*d.y-0.977*d.x);
                    var btm: vec2f = vec2f(-0.591*d.x+0.807*d.y,-0.591*d.y-0.807*d.x);
                    var wing: f32 = min(l.x,0.519-l.x)-2.471*abs(l.y);
                    var low: f32 = min(m.x,0.417-m.x)-2.117*abs(m.y);
                    var spur: f32 = min(btm.x,0.291-btm.x)-1.97*abs(btm.y);
                    var edge: f32 = max(max(spine,wing),max(low,spur));
                    edge = max(edge,0.077-0.59*length(d));
                    if (edge<0.0 && (u>0.35 || v>0.011)) { continue; }
                    nearest = hit;
                    radial = edge;
                    point = camera()+ray*hit;
                    normal = n;
                    seed = key;
                    kind = 4;
                    if (i>=12) {
                        // Follow each of the maple's lobes with a gold midrib.
                        var veinD: f32 = abs(v);
                        if (wing>spine) { veinD = abs(l.y); }
                        if (low>max(spine,wing)) { veinD = abs(m.y); }
                        if (spur>max(low,max(spine,wing))) { veinD = abs(btm.y); }
                        var line: f32 = 0.008+min(hit*0.00093,0.019);
                        vein = (1.0-smoothstep(0.0,line,veinD))*smoothstep(0.0,0.069,edge);
                        kind = 5;
                    }
                    continue;
                }
                var proj: vec3f = axis-ray*dot(ray,axis);
                var s: f32 = sat(-dot(proj,a.xyz)/max(0.000001,dot(proj,proj)));
                var c: vec3f = a.xyz+s*axis;
                var d: f32 = dot(ray,c);
                var w: f32 = mix(a.w,tip,s);
                var delta: vec3f = ray*d-c;
                var h: f32 = w*w-dot(delta,delta);
                if (h>0.0 && d-w < nearest && d+w>0.001) {
                    var hit: f32 = d-sqrt(h);
                    if (hit<=0.001) { hit = d+sqrt(h); }
                    if (hit>0.001 && hit<nearest) {

                        var p: vec3f = camera()+ray*hit;
                        nearest = hit;
                        normal = normalize(ray*hit-c);
                        point = p;
                        tangent = normalize(axis);
                        seed = hashCell(vec2i(vec2f(f32(i),f32(k))));
                        radial = length(c-ray*d)/w;
                        kind = 0;
                        if (i==0 && k<24) { kind = 1; }
                        if (i==0 && k>=24) { kind = 2; }
                        if (i==2) { kind = 3; }
                        if (i>=12) { kind = 6; }
                    }
                }
            }
        }
    }
    if (kind<0) { return bg; }

    var s: vec4f = clayAt(point.xy*2.01+point.zx);
    var base: vec3f = vec3f(0.071,0.031,0.019);
    if (kind==1) {
        var n: vec3f = normalize(normal+0.043*(s.xyz-vec3f(0.5)));
        var r: vec3f = reflect(ray,n);
        var c: vec3f = flameLight(point,n,ray,vec3f(0.117,0.139,0.051),0.39);
        c += vec3f(0.391,0.471,0.631)*smoothstep(0.291,0.511,r.y)*smoothstep(-0.57,-0.279,r.z);
        c += vec3f(1.71,1.39,1.31)*pow(sat(dot(r,normalize(vec3f(-0.67,0.87,0.43)))),93.0);
        c += flameTint()*3.71*glow(0.0)*pow(sat(dot(r,normalize(mouth(0.0)-point))),79.0);
        var grazing: f32 = pow(sat(1.0+dot(ray,n)),2.31);
        c += vec3f(0.27,0.311,0.339)*grazing*s.z;
        c += vec3f(0.91,0.39,0.13)*sq(sat(r.y))*sq(s.y)*s.w;
        return vec4f(c*(0.231+0.731*s.x+0.61*s.z),nearest);
    }
    if (kind==2) {
        var splits: vec4f = clayAt(point.zy*3.711);
        var cut: f32 = smoothstep(0.0,0.97,abs(dot(tangent,normal)));
        base = vec3f(0.339,0.157,0.073)*(0.191+1.117*sq(splits.z)+0.411*s.y);
        base += vec3f(0.391,0.291,0.159)*splits.w*cut;
        var tip: f32 = smoothstep(0.291,0.571,dot(tangent,normal));
        base += vec3f(0.49,0.339,0.211)*tip*(0.89+0.19*sin(radial*51.3+7.11*s.x));
    }
    if (kind==3) { base = vec3f(0.197,0.159,0.133);
        var mist: f32 = 1.0-exp(-0.0131*max(nearest-7.137,0.0));
        return vec4f(mix(base*(0.19+0.79*s.x+2.31*sq(s.z)*sat(normal.y+0.31)),vec3f(0.591,0.661,0.731),mist),nearest);
     }
    if (kind==5) {
        var fleck: vec4f = clayAt(point.xz*6.391+point.yy);
        var height: f32 = point.y-0.238*point.z;
        var sky: f32 = smoothstep(1.951,4.217,height);
        var translucent: f32 = sat(dot(ray,normal));
        var bronze: f32 = sat(0.47*seed+0.71*fleck.z-0.35);
        var leaf: vec3f = mix(vec3f(0.237,0.008,0.002),vec3f(2.119,0.199,0.011),seed*seed);
        leaf += vec3f(0.691,0.317,0.031)*sq(bronze);
        leaf *= (0.31+0.79*fleck.x+0.251*s.y)*(0.53+0.53*sky+0.19*translucent);
        leaf += vec3f(0.351,0.139,0.013)*vein*(0.53+0.47*seed);
        leaf *= 0.77+0.39*normal.y+0.411*radial;
        return vec4f(mix(leaf,vec3f(0.591,0.661,0.731),1.0-exp(-0.019*max(0.0,nearest-6.1))),nearest);
    }
    if (kind==6) {
        var fissure: vec4f = clayAt(vec2f(point.x+0.41*point.z,point.y)*vec2f(5.71,0.711));
        base = vec3f(0.143,0.061,0.031)*(0.41+1.391*fissure.x+0.371*s.z);
        normal = normalize(normal+0.15*(fissure.xyz-vec3f(0.5)));
    }
    if (kind==4) {
        var leaf: vec3f = mix(vec3f(0.171,0.009,0.003),vec3f(2.119,0.199,0.011),seed*seed);
        var veins: vec4f = clayAt(point.xz*6.391+point.yy);
        var flame: f32 = smoothstep(0.1,0.91,radial*4.11+0.397*veins.y);
        leaf *= 0.391+0.79*veins.x+0.291*flame;
        if (point.y<2.73) {
            leaf *= 0.41+0.717*veins.z;
            leaf += vec3f(0.271,0.171,0.091)*veins.w*sq(s.y);
        }
        return vec4f(leaf*(0.153+0.471*s.y+0.271*normal.y+0.17*s.z+0.371*radial),nearest);
    }
    var wood: vec3f = flameLight(point,normal,ray,base,0.039)*(0.211+0.731*s.y+0.331*s.z);
    wood += vec3f(0.271,0.221,0.131)*sq(s.x)*sq(sat(normal.y+0.311));
    if (kind==6) {
        wood = mix(wood,vec3f(0.591,0.661,0.731),1.0-exp(-0.019*max(0.0,nearest-6.1)));
    }
    return vec4f(wood,nearest);
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var coc: f32 = min(1.391,abs(sampleColor.w-0.871-6.91*uniforms.focus)*0.163);
    if (coc>0.311) {
        var span: vec2i = vec2i(textureDimensions(worldTex,0));
        var lim: vec2i = span-vec2i(1);
        var detail: vec3f = vec3f(0.0);
        for (var i: i32 = 0; i<4; i++) {
            var a: f32 = 1.57079633*f32(i)+0.291;
            var dir: vec2f = vec2f(cos(a),sin(a));
            var loc: vec2i = clamp(vec2i(floor(vec2f(pixel)+vec2f(0.5)+dir*coc)),vec2i(0),lim);
            detail += textureLoad(worldTex,loc,0).rgb;
        }
        sampleColor = vec4f(mix(sampleColor.rgb,0.25*detail,0.471*smoothstep(0.311,1.459,coc)),sampleColor.w);
    }
    sampleColor = thrown(camera(),viewRay(uv),sampleColor);
    sampleColor = canopy(viewRay(uv),sampleColor);
    var radiance: vec3f = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var grain: f32 = (hashCell(vec2i(vec2f(pixel)))-0.5)*0.007;
    return vec4f(clamp(expose(radiance)+vec3f(grain),vec3f(0.0),vec3f(1.0)),1.0);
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
fn main(@location(0) uv: vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(draw(vec2f(uv.x,1.0-uv.y)), position.xy);
}
