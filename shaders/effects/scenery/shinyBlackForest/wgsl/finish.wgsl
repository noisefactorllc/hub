// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    bloom: f32,
    fracture: f32,
    fissure: f32,
    power: f32,
    current: f32,
    spores: f32,
    focus: f32,
    hue: f32,
    gloss: f32,
    halo: f32,
    trailIntensity: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sceneTex: texture_2d<f32>;
@group(0) @binding(2) var glowTex: texture_2d<f32>;
@group(0) @binding(3) var flareTex: texture_2d<f32>;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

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

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

// Reconstruct the compact halo with a separable quadratic B-spline, so its
// brightness stays constant as a spark crosses a reduced-resolution texel.
fn spline(f: f32) -> vec3f {
    var a: f32 = 0.5-f;
    var b: f32 = 0.5+f;
    return vec3f(0.5*a*a,0.75-f*f,0.5*b*b);
}

fn optics(uv: vec2f) -> vec3f {
    var dims: vec2i = vec2i(textureDimensions(glowTex,0));
    var hi: vec2i = dims-vec2i(1);
    var pos: vec2f = uv*vec2f(dims);
    var center: vec2i = vec2i(pos);
    var f: vec2f = fract(pos)-vec2f(0.5);
    var wx: vec3f = spline(f.x);
    var wy: vec3f = spline(f.y);
    var glow: vec3f = vec3f(0.0);
    for (var j: i32 = -1; j <= 1; j++) {
        for (var i: i32 = -1; i <= 1; i++) {
            var p: vec2i = clamp(center+vec2i(i,j),vec2i(0),hi);
            glow += wx[i+1]*wy[j+1]*textureLoad(glowTex,p,0).rgb;
        }
    }
    var veil: vec3f = vec3f(0.0);
    var base: vec2i = vec2i(floor(pos-vec2f(0.5)));
    var t: vec2f = fract(pos-vec2f(0.5));
    for (var j: i32 = 0; j <= 1; j++) {
        for (var i: i32 = 0; i <= 1; i++) {
            var p: vec2i = clamp(base+vec2i(i,j),vec2i(0),hi);
            var w: vec2f = vec2f(1.0)-abs(t-vec2f(f32(i),f32(j)));
            veil += w.x*w.y*textureLoad(flareTex,p,0).rgb;
        }
    }
    return 0.56*glow+veil;
}

fn intensity(c: vec3f) -> f32 {
    return dot(c,vec3f(0.25,0.55,0.20));
}

// Weight neighbours along the edge tangent. Depth distinguishes a silhouette
// from the thin, bright filaments drawn on a continuous facet.
fn resolve(p: vec2i) -> vec3f {
    var hi: vec2i = vec2i(textureDimensions(sceneTex,0))-vec2i(1);
    var c: vec4f = textureLoad(sceneTex,p,0);
    var l: vec4f = textureLoad(sceneTex,max(p-vec2i(1,0),vec2i(0)),0);
    var r: vec4f = textureLoad(sceneTex,min(p+vec2i(1,0),hi),0);
    var b: vec4f = textureLoad(sceneTex,max(p-vec2i(0,1),vec2i(0)),0);
    var t: vec4f = textureLoad(sceneTex,min(p+vec2i(0,1),hi),0);
    var jump: vec2f = abs(vec2f(r.a-l.a,t.a-b.a))/max(0.1,c.a);
    var silhouette: vec2f = smoothstep(vec2f(0.04),vec2f(0.32),jump);
    var gx: f32 = abs(intensity(r.rgb-l.rgb))+0.34*silhouette.x;
    var gy: f32 = abs(intensity(t.rgb-b.rgb))+0.34*silhouette.y;
    var contrast: f32 = abs(intensity(4.0*c.rgb-l.rgb-r.rgb-b.rgb-t.rgb));
    var detail: f32 = contrast/(0.10+contrast+gx+gy);
    var edge: f32 = max(silhouette.x,silhouette.y);
    var direction: f32 = (gx+0.023)/(gx+gy+0.046);
    var along: vec3f = mix(l.rgb+r.rgb,t.rgb+b.rgb,mix(direction,0.5,edge*0.28));
    var blend: f32 = mix(0.14+0.19*detail,0.46,edge);
    return mix(c.rgb,0.5*along,blend);
}

fn draw(pixel: vec2f) -> vec4f {
    var uv: vec2f = pixel/uniforms.resolution;
    var direct: vec3f = resolve(vec2i(pixel));
    var spill: vec3f = uniforms.halo*optics(uv);
    // Compare the source with the surrounding glow in linear light.
    // Isolated sparks can take more exposure than a broad luminous facet.
    var source: f32 = intensity(direct);
    var surround: f32 = intensity(spill);
    var isolation: f32 = source/(source+0.033+2.1*surround);
    var light: vec3f = direct*(1.06+2.42*isolation)+1.31*spill;
    var off: vec2f = uv-vec2f(0.5);
    light = max(vec3f(0.0),light-vec3f(0.0035));
    light *= vec3f(0.98,1.25,1.16)*(1.0-0.85*dot(off,off));

    // Blend a per-channel film curve with a shared gain to keep neon hues
    // distinct. Ease just the brightest reflections toward neutral.
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = intensity(light);
    var highlight: f32 = smoothstep(1.35,7.0,y);
    var x: vec3f = mix(light,vec3f(y),0.24*highlight);
    var film: vec3f = x*(x+vec3f(0.044))/(x*(x+vec3f(0.255))+vec3f(0.32));
    var chroma: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    var display: vec3f = sqrt(mix(film,chroma,0.24-0.17*highlight));
    if (nmExtendedColor) { return vec4f(nmP3ToWorking(display+vec3f((hashCell(vec2i(pixel))-0.5)*0.009)),1.0); }
    return vec4f(clamp(display+vec3f((hashCell(vec2i(pixel))-0.5)*0.009),vec3f(0.0),vec3f(1.0)),1.0);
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
