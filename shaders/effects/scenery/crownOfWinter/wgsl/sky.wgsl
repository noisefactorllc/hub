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
@group(0) @binding(2) var sheetTex: texture_2d<f32>;

fn phaseAngle() -> f32 {
    return 6.28318530718*fract(uniforms.time);
}

fn zoom() -> f32 {
    return mix(1.083,1.346,uniforms.approach);
}

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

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

fn rigMotion() -> f32 {
    var shift: f32 = length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    var arc: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    arc = max(arc,length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0)));
    return smoothstep(0.0,0.76,max(shift,max(arc,abs(rigFov()-1.0))));
}

fn rigEye() -> vec3f {
    var pos: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.8);
    // The authored horizon sits on the water. Leave the surface
    // gradually and retain a little clearance on low tracking moves.
    var under: f32 = min(0.0,pos.y);
    pos.y = max(0.0,pos.y)+rigMotion()*(0.31+0.43*exp(under*2.31));
    // Cross the snow banks above their trees. Follow the same
    // travel offset as the near shore and leave the channel clear.
    var bank: vec2f = pos.xz+vec2f((uniforms.travel-0.5)*1.16,0.0);
    var radius: f32 = length(bank);
    var coast: f32 = max(abs(bank.x)-1.36-0.204*abs(bank.y-0.84),-bank.y-4.29);
    var canopy: f32 = smoothstep(3.25,5.08,radius)*(1.0-smoothstep(11.45,13.5,radius));
    var ground: f32 = rigMotion()*(0.46+2.94*canopy)*smoothstep(-1.32,-0.24,coast);
    var lift: f32 = max(0.0,ground-pos.y);
    pos.y += lift*lift/(lift+0.032);
    // Rise over the roofs when crossing the island.
    var lateral: f32 = min(1.0,uniforms.resolution.x/(1.14*uniforms.resolution.y));
    var q: vec2f = (pos.xz-vec2f(0.0,16.0))/(16.0*mix(1.083,1.346,uniforms.approach));
    q.x += (-0.003+0.233*(uniforms.travel-0.5))*lateral;
    var outerWall: f32 = 1.0-smoothstep(0.94,1.41,max(abs(q.x)/0.352,abs(q.y)/0.182));
    var keep: f32 = 1.0-smoothstep(0.0,1.0,length((q-vec2f(0.037,0.062))/vec2f(0.346,0.267)));
    var rise: f32 = max(0.0,outerWall*(0.217+0.337*keep)*16.0*mix(1.083,1.346,uniforms.approach)-pos.y);
    pos.y += rise*rise/(rise+0.086);
    return pos;
}

fn rigRay(screenPos: vec2f) -> vec3f {
    return rigDirection(vec3f(screenPos * rigFov() + vec2f(0.0,0.0),1.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// Intersect the program ray with each authored layer in its own depth plane.
fn rigAtDepth(screenPos: vec2f, distanceZ: f32) -> vec2f {
    if (!rigChanged()) { return screenPos; }
    var eyePos: vec3f = rigEye();
    var dir: vec3f = rigRay(screenPos);
    var travelZ: f32 = (distanceZ*1.0-eyePos.z)/rigDivide(dir.z);
    if (travelZ<=0.0) { return vec2f(8.0); }
    return (eyePos.xy+travelZ*dir.xy)/distanceZ-vec2f(0.0,0.0);
}

fn rigDistant(screenPos: vec2f) -> vec2f {
    if (!rigChanged()) { return screenPos; }
    var dir: vec3f = normalize(rigRay(screenPos));
    var horizontal: f32 = length(dir.xz);
    var azimuth: f32 = 0.0;
    if (horizontal>0.00001) { azimuth = atan2(dir.x,dir.z); }
    var dome: vec2f = vec2f(azimuth,dir.y/max(0.17,horizontal));
    var facing: f32 = dir.z/max(0.00001,horizontal);
    return mix(dome,dir.xy/max(0.081,dir.z),smoothstep(0.19,0.52,facing)*smoothstep(0.13,0.35,horizontal));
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

// Treat the atlas as a continuous ring of columns. Interpolate adjoining
// folds across band boundaries as well as within a band.
fn foldAddress(index: i32, width: i32, reversed: bool) -> vec2i {
    var column: i32 = (index+5*width)%(5*width);
    var panel: i32 = column/width;
    if (reversed) { panel = 4-panel; }
    return vec2i(column%width,panel*72);
}

fn iceVeil(p: vec2f, ph: f32) -> vec2f {
    var drift: vec2f = vec2f(sin(ph),cos(ph));
    var veil: f32 = field(vec2f(p.x*0.23,p.y*1.78)+0.04*drift).r;
    var streak: f32 = field(vec2f(p.x*0.68,p.y*3.4)+0.08*drift).r;
    var frost: f32 = smoothstep(0.39,0.83,0.58*veil+0.42*streak);
    var cloud: f32 = field(vec2f(0.46*p.x,4.8*p.y)+0.22*(vec2f(veil,streak)-vec2f(0.5))+0.047*drift).r;
    var rayX: f32 = p.x*(1.0-0.17*p.y)+0.057*sin(ph)+0.031*p.y;
    var fibre: vec2f = field(vec2f(rayX*3.36+0.018*cos(ph*2.0),0.62+0.016*sin(ph))).rg;
    var ray: f32 = smoothstep(0.33,0.87,0.24*fibre.x+0.76*fibre.y);
    return vec2f(frost*(0.17+0.98*cloud),ray);
}

// Only the foreground haze and auroral emission belong ahead of the moon.
fn draw(uv: vec2f) -> vec4f {
    var p: vec2f = projectView(uv*uniforms.resolution);
    var width: i32 = i32(textureDimensions(sheetTex,0).x);
    var column: f32 = floor(uv.x*f32(width));
    var seam: f32 = 0.0;
    var offset: f32 = 0.0;
    if (rigChanged()) {
        var beam: vec3f = normalize(rigRay(p));
        var horizontal: f32 = length(beam.xz);
        if (horizontal<0.00001) { return vec4f(0.0,0.0,0.0,1.0); }
        var edge: f32 = 0.5*max(1.03,uniforms.resolution.x/uniforms.resolution.y);
        if (abs(beam.x)<=edge*beam.z) {
            p = beam.xy/beam.z;
            column = (p.x/(2.0*edge)+0.5)*f32(width)-0.5;
            // Release the original nearest-column sampling as the lens moves.
            var origin: f32 = floor(uv.x*f32(width));
            var shift: f32 = (p.x-projectView(uv*uniforms.resolution).x)*f32(width)/(2.0*edge);
            column = mix(origin+shift,column,smoothstep(0.0,0.12,rigMotion()));
        } else {
            var arc: f32 = atan2(beam.x,beam.z);
            var angle: f32 = max(0.0,abs(arc)-atan(edge));
            var extent: f32 = polarArc(edge,3.14159265359-atan(edge));
            var x: f32 = polarArc(edge,angle);
            var across: f32 = (extent-x)/(extent-edge);
            column = (3.0-2.0*sign(arc)*across)*f32(width)-0.5;
            seam = 0.5*(1.0-smoothstep(0.0,0.19,across));
            offset = 2.0*sign(arc)*extent;
            // Ease the slant at the edge of the projected sheet to the
            // true elevation, matching the incoming vertical scale.
            var secant: f32 = length(vec2f(1.0,edge));
            var u: f32 = 1.0-smoothstep(0.0,0.69,angle);
            var v: f32 = max(0.0,1.0-angle/0.69);
            var scale: f32 = 1.0+(secant-1.0)*u+secant*edge*angle*v*v;
            p = vec2f(sign(arc)*x,scale*beam.y/horizontal);
        }
    }
    var ceiling: f32 = max(2.0,0.79*max(1.0,1.03*uniforms.resolution.y/uniforms.resolution.x));
    if (p.y< -0.012 || p.y>ceiling+0.42) { return vec4f(0.0,0.0,0.0,1.0); }
    p.x += 0.08*(uniforms.travel-0.5);
    var ph: f32 = phaseAngle();
    var reversed: bool = textureLoad(sheetTex,vec2i(0,0),0).w>0.5;
    var first: i32 = i32(floor(column));
    var left: vec2i = foldAddress(first,width,reversed);
    var right: vec2i = foldAddress(first+1,width,reversed);
    var amount: f32 = fract(column);
    var light: vec3f = vec3f(0.0);
    var nearFold: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i < 72; i++) {
        var fold: vec4f = textureLoad(sheetTex,left+vec2i(0,i),0);
        if (amount>0.0) {
            fold = mix(fold,textureLoad(sheetTex,right+vec2i(0,i),0),amount);
        }
        var s: f32 = fold.w;
        if (s<0.013) { nearFold = fold; }
        var band: f32 = exp(-92.0*max(0.0,p.y-fold.x)-34.0*max(0.0,fold.x-p.y))+0.46*exp(-62.0*abs(p.y-fold.y));
        var tint: vec3f = mix(vec3f(0.014,1.27,0.44),vec3f(0.013,0.83,0.94),smoothstep(0.02,0.22,s));
        tint = mix(tint,vec3f(0.44,0.134,0.77),smoothstep(0.15,0.45,s));
        light += 0.63*tint*fold.z*band;
    }
    var haze: vec2f = iceVeil(p,ph);
    if (seam>0.0) { haze = mix(haze,iceVeil(p-vec2f(offset,0.0),ph),seam); }
    var air: vec3f = vec3f(0.14,0.178,0.233)*haze.x*(1.0-smoothstep(0.23,0.61,p.y));
    // Resolve separated rays and a pink lower edge at the front of the
    // sheet. Fan rays towards a common magnetic zenith above the frame.
    var dy: f32 = p.y-nearFold.x;
    var ray: f32 = haze.y;
    var hem: f32 = exp(-205.0*abs(dy+0.006));
    var fall: f32 = smoothstep(-0.028,0.026,dy)*exp(-10.0*max(0.0,dy));
    var density: f32 = 0.4+min(1.31,nearFold.z);
    light *= 0.53+1.24*ray;
    light += density*vec3f(0.93,0.061,0.48)*hem*(0.22+0.92*ray);
    light += density*mix(vec3f(0.09,0.92,0.56),vec3f(0.53,0.14,0.87),smoothstep(0.0,0.19,dy))*fall*ray;
    air += (0.026+0.181*uniforms.power)*light;
    return vec4f(air*(1.0-smoothstep(ceiling,ceiling+0.42,p.y)),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
