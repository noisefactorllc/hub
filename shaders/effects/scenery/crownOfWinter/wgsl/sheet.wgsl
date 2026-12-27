// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    curtain: f32,
    braid: f32,
    power: f32,
    beacon: f32,
    ripples: f32,
    wind: f32,
    snow: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var weatherTex: texture_2d<f32>;

fn phaseAngle() -> f32 {
    return 6.28318530718*fract(uniforms.time);
}

fn zoom() -> f32 {
    return mix(1.083,1.346,uniforms.approach);
}

fn projectView(pixel: vec2f) -> vec2f {
    var span: f32 = max(1.0,1.03*uniforms.resolution.y/uniforms.resolution.x);
    return (pixel-vec2f(0.5,0.211+0.052*uniforms.altitude)*uniforms.resolution)*span/uniforms.resolution.y;
}

fn field(p: vec2f) -> vec4f {
    var g: vec2f = fract(p)*512.0;
    var i: vec2i = vec2i(floor(g));
    var j: vec2i = (i+vec2i(1)) & vec2i(511);
    var f: vec2f = fract(g);
    return mix(mix(textureLoad(weatherTex,i,0),textureLoad(weatherTex,vec2i(j.x,i.y),0),f.x),
               mix(textureLoad(weatherTex,vec2i(i.x,j.y),0),textureLoad(weatherTex,j,0),f.x),f.y);
}

// Match the slope and the angular derivative of the forward chart,
// then ease into uniform sampling along the outer arc.
fn polarArc(edge: f32, angle: f32) -> f32 {
    return edge+angle*(1.0+edge*edge/(1.0+6.0*angle));
}

fn polarFold(x0: f32, s: f32) -> vec4f {
    var ph: f32 = phaseAngle();
    var warp: f32 = 0.46*uniforms.braid+0.13;
    var u: f32 = (x0+0.068*sin(4.0*x0+ph))*(1.0-0.52*s)-0.13*s;
    var a: f32 = 5.8*u+ph+0.9*sin(8.0*u-2.0*ph);
    var x: f32 = u+0.076*warp*sin(2.6*(a-ph)+5.0*ph)+0.19*sin(ph);
    var baseY: f32 = 0.345+0.157*uniforms.curtain+0.048*sin(a)+0.024*sin(14.0*u-2.0*ph)+0.019*sin(29.0*u+ph)+0.036*field(vec2f(u*0.63,0.09*sin(ph))).r;
    // Low folds curl back on themselves. At a grazing angle several sheets
    // focus onto the same line, producing a narrow, travelling hem.
    var pleat: f32 = sin(28.0*u+2.0*ph+2.1*sin(a+ph));
    baseY += 0.028*warp*pleat+0.007*warp*sin(55.0*u-3.0*ph);
    var origin: f32 = baseY+0.58*s;
    var fold: f32 = origin+0.083+0.058*sin((a-ph)*1.55+2.0*ph+1.7);
    var ray: f32 = field(vec2f(x*1.41+0.025*cos(ph),0.08*x+0.013*sin(ph))).r;
    var striation: f32 = field(vec2f(4.2*x+0.018*sin(2.0*ph),0.44)).r;
    var thread: f32 = field(vec2f(x*12.2,0.16*cos(2.0*ph))).r;
    var energy: f32 = (0.11+3.15*ray*ray)*(0.17+2.23*striation*striation);
    energy *= 0.24+1.42*thread;
    energy *= 0.86+0.29*sin(21.0*x+3.0*ph+2.0*ray);
    var filament: f32 = field(vec2f(x*5.06+0.036*sin(ph),0.28)).g;
    energy *= 0.48+1.05*filament;
    return vec4f(origin,fold,energy*exp(-5.2*s),s);
}

// Keep the first atlas band in the authored projection. The remaining
// bands run around the horizon from the right edge back to the left.
fn draw(uv: vec2f) -> vec4f {
    var panel: f32 = floor(5.0*uv.y);
    var s: f32 = (floor(fract(5.0*uv.y)*72.0)+0.5)/72.0;
    var shift: f32 = 0.08*(uniforms.travel-0.5);
    if (panel<1.0) {
        return polarFold(projectView(uv*uniforms.resolution).x+shift,s);
    }
    var edge: f32 = 0.5*max(1.03,uniforms.resolution.x/uniforms.resolution.y);
    var extent: f32 = polarArc(edge,3.14159265359-atan(edge));
    var across: f32 = (panel-1.0+uv.x)*0.5-1.0;
    var x: f32 = sign(-across)*mix(extent,edge,abs(across));
    var fold: vec4f = polarFold(x+shift,s);
    if (abs(across)<0.19) {
        // Join the nonperiodic folds on both sides of the rear meridian.
        var blend: f32 = 0.5*(1.0-smoothstep(0.0,0.19,abs(across)));
        fold = mix(fold,polarFold(x+shift-2.0*sign(x)*extent,s),blend);
    }
    return fold;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
