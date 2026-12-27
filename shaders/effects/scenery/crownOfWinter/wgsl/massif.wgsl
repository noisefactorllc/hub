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

fn field(p: vec2f) -> vec4f {
    var g: vec2f = fract(p)*512.0;
    var i: vec2i = vec2i(floor(g));
    var j: vec2i = (i+vec2i(1)) & vec2i(511);
    var f: vec2f = fract(g);
    return mix(mix(textureLoad(weatherTex,i,0),textureLoad(weatherTex,vec2i(j.x,i.y),0),f.x),
               mix(textureLoad(weatherTex,vec2i(i.x,j.y),0),textureLoad(weatherTex,j,0),f.x),f.y);
}

// Cross sections through a single folded relief. The horizontal coordinate
// follows the eye ray, so a section can be shared by every pixel in the column.
fn arete(arm: vec2f, skew: f32) -> f32 {
    var sloped: vec2f = vec2f(arm.x+arm.y*skew,arm.y-0.21*arm.x);
    var ridge: vec2f = abs(sloped);
    var cliff: f32 = max(ridge.x+0.23*ridge.y,0.59*ridge.x+0.71*ridge.y);
    return max(cliff,0.32*ridge.x+1.36*ridge.y);
}

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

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

// The height atlas spans the horizontal support of the entire frustum.
// A tilted lens can look over a pole, requiring a full circle of columns.
fn rangeFrame() -> vec4f {
    var span: f32 = max(1.0,1.03*uniforms.resolution.y/uniforms.resolution.x);
    var low: f32 = 0.211+0.052*uniforms.altitude;
    var f: vec2f = rigRay(vec2f(0.0)).xz;
    var r: vec2f = rigRay(vec2f(0.5*span*uniforms.resolution.x/uniforms.resolution.y,0.0)).xz-f;
    var u: vec2f = rigRay(vec2f(0.0,span)).xz-f;
    var front: vec2f = vec2f(0.0,1.0);
    if (length(f)>0.00001) { front = normalize(f); }
    var side: vec2f = vec2f(front.y,-front.x);
    var along: f32 = length(f)-abs(dot(r,front))+min(-low*dot(u,front),(1.0-low)*dot(u,front));
    var across: f32 = abs(dot(r,side))+(1.0-low)*abs(dot(u,side));
    var slope: f32 = max(0.0001,across/max(0.08,along));
    var circle: f32 = 1.0-smoothstep(0.08,0.65,along);
    var curve: f32 = mix(slope,0.12,circle);
    var sweep: f32 = mix(atan(slope),3.14159265359,circle);
    if (length(f)<0.08) { front = vec2f(0.0,1.0); }
    return vec4f(front,curve,sweep/atan(curve));
}

// Near the authored valley preserve its rectilinear scale exactly.
fn rangeScale(bearing: vec2f) -> f32 {
    return mix(0.79,bearing.y,smoothstep(0.12,0.65,bearing.y));
}

// Intersect the concentric relief samples in front-to-back order.
// Outside the basin, trace both sides of the mountains along the chord.
fn rangeSlice(origin: vec2f, dir: vec2f, slice: f32) -> vec2f {
    var along: f32 = dot(origin,dir);
    var lateral: f32 = origin.x*dir.y-origin.y*dir.x;
    var farR: f32 = 160.0;
    var radius: f32 = 28.0+132.0*slice;
    var extent: f32 = length(origin);
    var walk: f32 = sqrt(max(0.0,radius*radius-lateral*lateral))-along;
    if (extent>25.5) {
        var chord: f32 = sqrt(max(0.0,farR*farR-lateral*lateral));
        var start: f32 = max(0.025,-along-chord);
        var stop: f32 = max(start,-along+chord);
        walk = mix(walk,mix(start,stop,slice),smoothstep(25.5,28.0,extent));
        radius = length(origin+dir*walk);
    }
    return vec2f(max(0.025,walk),radius);
}

// Give each outlying summit a tangent direction on the same relief.
fn buttress(bearing: vec2f, axis: vec2f, arm: vec2f, depth: f32, skew: f32) -> f32 {
    var side: f32 = bearing.x*axis.y-bearing.y*axis.x;
    var delta: vec2f = arm+vec2f(side*depth,0.0);
    return arete(delta,skew)+max(0.0,0.48-dot(bearing,axis))*3.0;
}

fn draw(pixel: vec2f) -> vec4f {
    var dims: vec2f = uniforms.resolution;
    var u: f32 = (pixel.x/uniforms.resolution.x-0.5)*max(1.03,dims.x/dims.y);
    var z: f32 = (pixel.y-0.5)/191.0;
    var depth: f32 = 0.97+0.68*z-0.065*uniforms.approach;
    var x: f32 = u*depth+0.323*(uniforms.travel-0.5);
    var bearing: vec2f = vec2f(0.0,1.0);
    var flank: f32 = 0.0;
    var slopeScale: f32 = 1.0;
    var eyeHeight: f32 = 0.0;
    var bendZ: f32 = 0.0;
    if (rigChanged()) {
        var frame: vec4f = rangeFrame();
        var tangent: f32 = (2.0*pixel.x/uniforms.resolution.x-1.0)*frame.z;
        var dir: vec2f = normalize(vec2f(tangent,1.0));
        if (frame.w>1.000001) {
            var yaw: f32 = atan(tangent)*frame.w;
            dir = vec2f(sin(yaw),cos(yaw));
        }
        dir = frame.xy*dir.y+vec2f(frame.y,-frame.x)*dir.x;
        var eye: vec3f = rigEye();
        var path: vec2f = rangeSlice(eye.xz,dir,z);
        if (path.y<27.99 || path.y>160.01) { return vec4f(-8192.0,0.0,0.0,0.0); }
        bearing = (eye.xz+dir*path.x)/path.y;
        var scale: f32 = rangeScale(bearing);
        z = clamp((path.y-28.0)/132.0,0.0,1.0);
        depth = 0.97+0.68*z-0.065*uniforms.approach;
        x = bearing.x*depth/scale+0.323*(uniforms.travel-0.5);
        eyeHeight = eye.y/(path.x*rangeScale(dir));
        slopeScale = (path.y/path.x)*(scale/rangeScale(dir));
        flank = 1.0-smoothstep(0.32,0.65,bearing.y);
        bendZ = max(0.0,0.65-bearing.y)*(1.19+0.21*z);
    }
    var xy: vec2f = vec2f(x,z+bendZ);
    var bend: vec2f = field(xy*vec2f(0.51,0.71)+vec2f(0.3,0.17)).rg-vec2f(0.5);
    var eroded: vec2f = xy+vec2f(0.097,0.065)*bend;
    var coarse: vec2f = field(eroded*vec2f(1.27,1.37)+vec2f(0.03,0.57)).rg;
    var fracture: vec2f = field(eroded*vec2f(3.43,2.8)+vec2f(0.53,0.11)).rg;
    var grain: vec2f = field(xy*vec2f(10.1,5.1)+vec2f(0.06,0.71)).rg;
    var ridge: vec2f = eroded+0.011*(fracture-vec2f(0.5));
    ridge.y -= bendZ;
    var rear: f32 = 0.39+0.39*bend.x+0.16*(coarse.r-0.5)-1.67*abs(ridge.y-0.88);
    var west: f32 = 0.612-1.34*arete(ridge-vec2f(-0.715,0.638),-0.43);
    var east: f32 = 0.511-0.99*arete(ridge-vec2f(0.91,0.72),0.71);
    var saddle: f32 = 0.369-0.91*arete(ridge-vec2f(0.59,0.588),-0.56);
    var nearWest: f32 = 0.39-0.82*arete(ridge-vec2f(-0.99,0.34),0.48);
    var nearEast: f32 = 0.28-0.69*arete(ridge-vec2f(0.77,0.25),-0.44);
    var mountain: f32 = max(max(max(west,east),saddle),max(nearWest,nearEast));
    if (flank>0.0) {
        var arm: vec2f = vec2f(ridge.x-x+0.323*(uniforms.travel-0.5),ridge.y);
        var rise: f32 = 0.512-1.03*buttress(bearing,vec2f(0.943,0.333),arm-vec2f(0.0,0.58),depth,0.31);
        rise = max(rise,0.437-0.94*buttress(bearing,vec2f(0.964,-0.266),arm-vec2f(0.0,0.42),depth,-0.47));
        rise = max(rise,0.694-1.28*buttress(bearing,vec2f(0.648,-0.762),arm-vec2f(0.0,0.73),depth,0.53));
        rise = max(rise,0.447-0.81*buttress(bearing,vec2f(0.145,-0.989),arm-vec2f(0.0,0.40),depth,0.14));
        rise = max(rise,0.581-0.99*buttress(bearing,vec2f(-0.304,-0.953),arm-vec2f(0.0,0.69),depth,-0.56));
        rise = max(rise,0.366-0.87*buttress(bearing,vec2f(-0.743,-0.669),arm-vec2f(0.0,0.31),depth,-0.37));
        rise = max(rise,0.657-1.16*buttress(bearing,vec2f(-0.951,-0.309),arm-vec2f(0.0,0.62),depth,0.38));
        rise = max(rise,0.419-0.74*buttress(bearing,vec2f(-0.971,0.239),arm-vec2f(0.0,0.36),depth,-0.64));
        mountain = mix(mountain,rise,flank);
    }
    var facet: f32 = 1.0-abs(2.0*coarse.x-1.0);
    var couloir: f32 = 1.0-abs(2.0*fracture.x-1.0);
    var base: f32 = 0.058+0.124*smoothstep(0.27,0.91,abs(x))+0.23*bend.x-0.78*abs(z-0.27);
    var h: f32 = max(base,max(rear,mountain));
    h += 0.066*(facet-0.75)+0.014*(couloir-0.74)+0.008*(grain.r-0.48);
    h -= (0.047+0.019*uniforms.altitude)*(1.0-z);
    h = min(h,-0.036+1.24*z);
    if (rigChanged()) {
        var edge: f32 = smoothstep(130.0,160.0,length(rigEye().xz));
        h = mix(h,min(h,7.9*(1.0-z)-0.02),edge);
        return vec4f(h/depth*slopeScale-eyeHeight,x,coarse.y,grain.y);
    }
    return vec4f(h/depth,x,coarse.y,grain.y);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
