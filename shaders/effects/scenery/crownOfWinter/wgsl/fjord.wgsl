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
@group(0) @binding(2) var cityTex: texture_2d<f32>;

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

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn field(p: vec2f) -> vec4f {
    var g: vec2f = fract(p)*512.0;
    var i: vec2i = vec2i(floor(g));
    var j: vec2i = (i+vec2i(1)) & vec2i(511);
    var f: vec2f = fract(g);
    return mix(mix(textureLoad(weatherTex,i,0),textureLoad(weatherTex,vec2i(j.x,i.y),0),f.x),
               mix(textureLoad(weatherTex,vec2i(i.x,j.y),0),textureLoad(weatherTex,j,0),f.x),f.y);
}

fn mirror(uv: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(cityTex,0));
    var q: vec2f = uv*vec2f(dims)-vec2f(0.5);
    var base: vec2i = vec2i(floor(q));
    var t: vec2f = fract(q);
    var hi: vec2i = dims-vec2i(1);
    var i: vec2i = clamp(base,vec2i(0),hi);
    var j: vec2i = clamp(base+vec2i(1),vec2i(0),hi);
    return mix(mix(textureLoad(cityTex,i,0),textureLoad(cityTex,vec2i(j.x,i.y),0),t.x),
               mix(textureLoad(cityTex,vec2i(i.x,j.y),0),textureLoad(cityTex,j,0),t.x),t.y);
}

// Project a world direction relative to the camera into cityTex UV and forward depth.
fn projectToScreen(worldDir: vec3f) -> vec3f {
    var sensor: vec3f = (viewMatrix[0].xyz*worldDir.x+viewMatrix[1].xyz*worldDir.y-viewMatrix[2].xyz*worldDir.z)*vec3f(1.0,1.0,-1.0);
    var span: f32 = max(1.0,1.03*uniforms.resolution.y/uniforms.resolution.x);
    var yHoriz: f32 = 0.211+uniforms.altitude*0.052;
    var uv: vec2f = vec2f(0.5,yHoriz)+sensor.xy*uniforms.resolution.y/(uniforms.resolution*span*rigFov()*max(0.0001,sensor.z));
    return vec3f(uv,sensor.z);
}

fn polarArc(edge: f32, angle: f32) -> f32 {
    return edge+angle*(1.0+edge*edge/(1.0+6.0*angle));
}

fn polarFold(x0: f32, s: f32, ph: f32) -> vec4f {
    var warp: f32 = 0.46*uniforms.braid+0.13;
    var u: f32 = (x0+0.068*sin(4.0*x0+ph))*(1.0-0.52*s)-0.13*s;
    var a: f32 = 5.8*u+ph+0.9*sin(8.0*u-2.0*ph);
    var x: f32 = u+0.076*warp*sin(2.6*(a-ph)+5.0*ph)+0.19*sin(ph);
    var baseY: f32 = 0.345+0.157*uniforms.curtain+0.048*sin(a)+0.024*sin(14.0*u-2.0*ph)+0.019*sin(29.0*u+ph)+0.036*field(vec2f(u*0.63,0.09*sin(ph))).r;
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

// Reconstruct 360-degree aurora curtains and polar haze directly from a reflected ray.
fn auroraReflect(beam: vec3f, ph: f32) -> vec3f {
    var horizontal: f32 = length(beam.xz);
    if (horizontal<0.00001) { return vec3f(0.0); }
    var edge: f32 = 0.5*max(1.03,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = vec2f(0.0);
    var seam: f32 = 0.0;
    var offset: f32 = 0.0;
    if (abs(beam.x)<=edge*beam.z) {
        p = beam.xy/beam.z;
    } else {
        var arc: f32 = atan2(beam.x,beam.z);
        var angle: f32 = max(0.0,abs(arc)-atan(edge));
        var extent: f32 = polarArc(edge,3.14159265359-atan(edge));
        var x: f32 = polarArc(edge,angle);
        var across: f32 = (extent-x)/(extent-edge);
        seam = 0.5*(1.0-smoothstep(0.0,0.19,across));
        offset = 2.0*sign(arc)*extent;
        var secant: f32 = length(vec2f(1.0,edge));
        var u: f32 = 1.0-smoothstep(0.0,0.69,angle);
        var v: f32 = max(0.0,1.0-angle/0.69);
        var scale: f32 = 1.0+(secant-1.0)*u+secant*edge*angle*v*v;
        p = vec2f(sign(arc)*x,scale*beam.y/horizontal);
    }
    var ceiling: f32 = max(2.0,0.79*max(1.0,1.03*uniforms.resolution.y/uniforms.resolution.x));
    if (p.y<-0.012 || p.y>ceiling+0.42) { return vec3f(0.0); }
    p.x += 0.08*(uniforms.travel-0.5);
    var light: vec3f = vec3f(0.0);
    var nearFold: vec4f = polarFold(p.x,0.006944,ph);
    if (seam>0.0) { nearFold = mix(nearFold,polarFold(p.x-offset,0.006944,ph),seam); }
    for (var i: i32 = 0; i<12; i++) {
        var s: f32 = (f32(i)+0.5)/12.0;
        var fold: vec4f = polarFold(p.x,s,ph);
        if (seam>0.0) { fold = mix(fold,polarFold(p.x-offset,s,ph),seam); }
        var band: f32 = exp(-36.0*max(0.0,p.y-fold.x)-18.0*max(0.0,fold.x-p.y))+0.46*exp(-28.0*abs(p.y-fold.y));
        var tint: vec3f = mix(vec3f(0.014,1.27,0.44),vec3f(0.013,0.83,0.94),smoothstep(0.02,0.22,s));
        tint = mix(tint,vec3f(0.44,0.134,0.77),smoothstep(0.15,0.45,s));
        light += 1.794*tint*fold.z*band;
    }
    var haze: vec2f = iceVeil(p,ph);
    if (seam>0.0) { haze = mix(haze,iceVeil(p-vec2f(offset,0.0),ph),seam); }
    var air: vec3f = vec3f(0.14,0.178,0.233)*haze.x*(1.0-smoothstep(0.23,0.61,p.y));
    var dy: f32 = p.y-nearFold.x;
    var ray: f32 = haze.y;
    var hem: f32 = exp(-120.0*abs(dy+0.006));
    var fall: f32 = smoothstep(-0.028,0.026,dy)*exp(-10.0*max(0.0,dy));
    var density: f32 = 0.4+min(1.31,nearFold.z);
    light *= 0.53+1.24*ray;
    light += density*vec3f(0.93,0.061,0.48)*hem*(0.22+0.92*ray);
    light += density*mix(vec3f(0.09,0.92,0.56),vec3f(0.53,0.14,0.87),smoothstep(0.0,0.19,dy))*fall*ray;
    air += (0.026+0.181*uniforms.power)*light;
    return air*(1.0-smoothstep(ceiling,ceiling+0.42,p.y));
}

fn arete(arm: vec2f, skew: f32) -> f32 {
    var sloped: vec2f = vec2f(arm.x+arm.y*skew,arm.y-0.21*arm.x);
    var ridge: vec2f = abs(sloped);
    var cliff: f32 = max(ridge.x+0.23*ridge.y,0.59*ridge.x+0.71*ridge.y);
    return max(cliff,0.32*ridge.x+1.36*ridge.y);
}

fn buttress(bearing: vec2f, axis: vec2f, arm: vec2f, depth: f32, skew: f32) -> f32 {
    var side: f32 = bearing.x*axis.y-bearing.y*axis.x;
    var delta: vec2f = arm+vec2f(side*depth,0.0);
    return arete(delta,skew)+max(0.0,0.48-dot(bearing,axis))*3.0;
}

fn rangeScale(bearing: vec2f) -> f32 {
    return mix(0.79,bearing.y,smoothstep(0.12,0.65,bearing.y));
}

// Reconstruct offscreen 360-degree sky, moon, aurora, fjord mountains, and citadel glow.
fn reflectEnv(beam: vec3f, hitGeo: vec3f, citCenter: vec2f, ph: f32) -> vec3f {
    var horiz: f32 = length(beam.xz);
    var elev: f32 = beam.y/max(0.0001,horiz);
    var sky: vec3f = mix(vec3f(0.042,0.098,0.195),vec3f(0.012,0.023,0.051),smoothstep(0.0,0.68,elev));
    var air: vec3f = auroraReflect(beam,ph);
    var starlight: f32 = 1.0/(1.0+0.92*(sky.g+air.g));
    // Pole-safe stereographic stars so nadir reflections show the night zenith cleanly.
    var starScale: f32 = 1.42/(1.0+max(0.0,beam.y));
    var starPos: vec2f = (vec2f(beam.x,-beam.z)*starScale+vec2f(0.08*(uniforms.travel-0.5),0.0))*126.0;
    var sCell: vec2f = floor(starPos);
    var sh: f32 = hashCell(vec2i(sCell));
    if (sh>0.85) {
        var sDelta: vec2f = fract(starPos)-vec2f(0.105)-0.79*vec2f(hashCell(vec2i(sCell+vec2f(1.0))),hashCell(vec2i(sCell+vec2f(4.0))));
        var sb: f32 = 0.75+0.25*sin(sh*412.0+ph*3.0);
        var sBright: f32 = smoothstep(0.85,1.0,sh);
        var sd2: f32 = dot(sDelta,sDelta);
        var sDisc: f32 = (1.37+0.91*sh)*exp(-38.0*sd2);
        var spectral: vec3f = mix(vec3f(0.52,0.80,1.0),vec3f(1.0,0.73,0.44),hashCell(vec2i(sCell+vec2f(7.0,14.0))));
        sky += spectral*sb*sBright*sBright*starlight*sDisc*0.72;
    }
    // Moon, halo, and lunar disc on the forward azimuth.
    if (beam.z>0.04) {
        var moonFade: f32 = smoothstep(0.04,0.18,beam.z);
        var mp: vec2f = beam.xy/max(0.04,beam.z);
        var moonX: f32 = min(0.544,0.366+0.215*max(0.0,uniforms.resolution.x/uniforms.resolution.y-0.72))-0.06*uniforms.travel;
        var moon: vec2f = mp-vec2f(moonX,0.53+0.021*uniforms.altitude);
        var mr: f32 = length(moon);
        var moonGlow: vec3f = vec3f(0.16,0.36,0.50)*exp(-10.0*mr)+vec3f(0.81,0.88,0.76)*exp(-32.0*mr);
        var halo: vec2f = moon*vec2f(1.0,1.03);
        var hFrost: f32 = 0.48+field(vec2f(halo.x*3.4,halo.y)).r;
        var hArc: f32 = length(halo);
        var hDog: f32 = exp(-134.0*abs(halo.y));
        moonGlow += (0.036+0.18*hDog)*hFrost*vec3f(exp(-143.0*abs(hArc-0.144)),exp(-128.0*abs(hArc-0.15)),exp(-121.0*abs(hArc-0.156)));
        sky += moonGlow*moonFade;
        var moonEdge: f32 = (1.0-smoothstep(0.036,0.052,mr))*moonFade;
        sky = mix(sky,vec3f(1.72,1.88,2.08),moonEdge);
    }
    sky += air;
    // Analytical 360-degree mountain ring silhouette along the horizon.
    if (elev<0.52 && horiz>0.0001) {
        var rDir: vec2f = beam.xz/horiz;
        var along0: f32 = dot(hitGeo.xz,rDir);
        var lat0: f32 = hitGeo.x*rDir.y-hitGeo.z*rDir.x;
        var hitZ: f32 = -1.0;
        var hitH: f32 = 0.0;
        var hitRough: f32 = 0.5;
        var hitBear: vec2f = rDir;
        for (var s: i32 = 0; s<6; s++) {
            var z: f32 = 0.12+0.16*f32(s);
            var radius: f32 = 28.0+132.0*z;
            var walk: f32 = sqrt(max(0.0,radius*radius-lat0*lat0))-along0;
            if (walk<=0.05) { continue; }
            var bearing: vec2f = (hitGeo.xz+rDir*walk)/radius;
            var scale: f32 = rangeScale(bearing);
            var depth: f32 = 0.97+0.68*z-0.065*uniforms.approach;
            var x: f32 = bearing.x*depth/scale+0.323*(uniforms.travel-0.5);
            var flank: f32 = 1.0-smoothstep(0.32,0.65,bearing.y);
            var bendZ: f32 = max(0.0,0.65-bearing.y)*(1.19+0.21*z);
            var xy: vec2f = vec2f(x,z+bendZ);
            var bend: vec2f = field(xy*vec2f(0.51,0.71)+vec2f(0.3,0.17)).rg-vec2f(0.5);
            var eroded: vec2f = xy+vec2f(0.097,0.065)*bend;
            var coarse: vec2f = field(eroded*vec2f(1.27,1.37)+vec2f(0.03,0.57)).rg;
            var ridge: vec2f = eroded-vec2f(0.0,bendZ);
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
            var base: f32 = 0.058+0.124*smoothstep(0.27,0.91,abs(x))+0.23*bend.x-0.78*abs(z-0.27);
            var h: f32 = max(base,max(rear,mountain))+0.066*(facet-0.75)-(0.047+0.019*uniforms.altitude)*(1.0-z);
            h = min(h,-0.036+1.24*z);
            var slopeScale: f32 = (radius/walk)*(scale/rangeScale(rDir));
            var profY: f32 = (h/depth)*slopeScale;
            var rayY: f32 = elev/rangeScale(rDir);
            if (profY>rayY) {
                hitZ = z;
                hitH = profY-rayY;
                hitRough = coarse.y;
                hitBear = bearing;
                break;
            }
        }
        if (hitZ>=0.0) {
            var mCover: f32 = smoothstep(0.0,0.035,hitH);
            var snowBand: f32 = smoothstep(0.06,0.22,elev)*(0.45+0.45*hitRough);
            var moonSide: f32 = smoothstep(-0.35,0.85,dot(hitBear,vec2f(0.77,0.18)));
            var rockCol: vec3f = mix(vec3f(0.014,0.028,0.052),vec3f(0.09,0.13,0.19),moonSide);
            var snowCol: vec3f = mix(vec3f(0.08,0.135,0.22),vec3f(0.42,0.56,0.70),moonSide);
            var mCol: vec3f = mix(rockCol,snowCol,snowBand*0.58);
            var mist: f32 = field(vec2f(hitBear.x*1.2,elev*3.0)+vec2f(0.05*cos(ph),0.06*sin(ph))).r;
            var vapor: f32 = exp(-elev*14.0)*(0.24+0.76*mist);
            var haze: f32 = min(0.84,0.36*hitZ*hitZ+0.34*vapor);
            mCol = mix(mCol,vec3f(0.231,0.316,0.436),haze*0.82);
            // Dark forested lower shore and faint far-shore amber lights.
            var pineBand: f32 = 1.0-smoothstep(0.04,0.11,elev);
            mCol = mix(mCol,vec3f(0.014,0.030,0.050),pineBand*0.52);
            sky = mix(sky,mCol,mCover);
        }
    }
    // Soft offscreen citadel stone silhouette and warm lantern glow when citadel scrolls offscreen.
    var rHoriz2: f32 = dot(beam.xz,beam.xz);
    if (rHoriz2>0.0001) {
        var toCit: vec2f = citCenter-hitGeo.xz;
        var sCit: f32 = dot(toCit,beam.xz)/rHoriz2;
        if (sCit>0.0) {
            var qCit: vec3f = hitGeo+beam*sCit;
            var lat: f32 = length(qCit.xz-citCenter);
            var spanCit: f32 = 5.8*zoom();
            var keepH: f32 = (0.36+0.26*exp(-0.22*lat*lat))*16.0*zoom()*(1.0-smoothstep(0.25*spanCit,spanCit,lat));
            if (qCit.y<keepH && lat<spanCit) {
                var cMask: f32 = smoothstep(0.0,0.9,keepH-qCit.y)*(1.0-smoothstep(0.75*spanCit,spanCit,lat));
                var winNoise: f32 = field(vec2f(lat*0.42+qCit.y*0.18,qCit.y*0.35)).r;
                var stoneCol: vec3f = mix(vec3f(0.018,0.032,0.056),vec3f(0.065,0.098,0.145),smoothstep(0.0,keepH,qCit.y));
                var litWin: f32 = smoothstep(0.48,0.82,winNoise)*smoothstep(0.4,2.2,qCit.y)*(1.0-smoothstep(4.2,7.2,qCit.y));
                stoneCol += vec3f(0.92,0.42,0.095)*uniforms.beacon*(0.14+0.88*litWin)*exp(-0.075*lat*lat);
                sky = mix(sky,stoneCol,cMask*0.86);
            }
        }
    }
    return sky;
}

// Sample cityTex safely with edge feathering, local citadel parallax, and analytical fallback.
fn sampleReflected(eye: vec3f, hitGeo: vec3f, reflDir: vec3f, citCenter: vec2f, dCit: f32, motion: f32, envCol: vec3f) -> vec3f {
    var margin: f32 = 0.085*motion;
    // Check parallax-accurate reflection of the 3D citadel at (citCenter.x, *, 16).
    var citWeight: f32 = 0.0;
    var citCol: vec3f = envCol;
    var rHoriz2: f32 = dot(reflDir.xz,reflDir.xz);
    var sCit: f32 = -1.0;
    var latCit: f32 = 999.0;
    var qCitY: f32 = 999.0;
    if (rHoriz2>0.0001) {
        sCit = dot(citCenter-hitGeo.xz,reflDir.xz)/rHoriz2;
        if (sCit>0.0) {
            var qCit: vec3f = hitGeo+reflDir*sCit;
            latCit = length(qCit.xz-citCenter);
            qCitY = qCit.y;
            var maxLat: f32 = 9.5*zoom();
            if (latCit<maxLat && qCitY<12.5) {
                var scrCit: vec3f = projectToScreen(qCit-eye);
                if (scrCit.z>0.02) {
                    var cEdge: f32 = smoothstep(0.0,max(0.0001,margin),scrCit.x)*smoothstep(0.0,max(0.0001,margin),1.0-scrCit.x);
                    cEdge *= smoothstep(0.0,max(0.0001,margin),scrCit.y)*smoothstep(0.0,max(0.0001,margin),1.0-scrCit.y);
                    cEdge *= smoothstep(0.02,0.12,scrCit.z);
                    if (cEdge>0.0) {
                        var cHit: vec4f = mirror(scrCit.xy);
                        var distMatch: f32 = (1.0-smoothstep(dCit+5.5,dCit+10.5,cHit.a))*smoothstep(max(0.0,dCit-11.0),max(0.1,dCit-6.5),cHit.a);
                        citWeight = cEdge*distMatch*(1.0-smoothstep(0.78*maxLat,maxLat,latCit));
                        citCol = cHit.rgb;
                    }
                }
            }
        }
    }
    // Distant sky and mountain screen-space reflection with smooth border feather to envCol.
    var skyCol: vec3f = envCol;
    var scrSky: vec3f = projectToScreen(reflDir);
    if (scrSky.z>0.02) {
        var sEdge: f32 = smoothstep(0.0,max(0.0001,margin),scrSky.x)*smoothstep(0.0,max(0.0001,margin),1.0-scrSky.x);
        sEdge *= smoothstep(0.0,max(0.0001,margin),scrSky.y)*smoothstep(0.0,max(0.0001,margin),1.0-scrSky.y);
        sEdge *= smoothstep(0.02,0.14,scrSky.z);
        if (sEdge>0.0) {
            var sHit: vec4f = mirror(scrSky.xy);
            // Suppress phantom citadel double-hits when the local reflected ray misses the citadel.
            var isCitTexel: f32 = (1.0-smoothstep(dCit+5.5,dCit+9.5,sHit.a))*smoothstep(max(0.0,dCit-11.0),max(0.1,dCit-6.5),sHit.a);
            var allowCit: f32 = 1.0-motion*smoothstep(6.5*zoom(),9.0*zoom(),latCit);
            if (sCit<=0.0) { allowCit = 1.0-motion; }
            var validSky: f32 = sEdge*(1.0-isCitTexel*(1.0-allowCit));
            skyCol = mix(envCol,sHit.rgb,validSky);
        }
    }
    return mix(skyCol,citCol,citWeight);
}

// Pin the Fresnel reflection to the same eye as the mountain and its lights.
fn quietFjord(pixel: vec2f) -> vec4f {
    var p: vec2f = rigDistant(projectView(pixel));
    var uv: vec2f = pixel/uniforms.resolution;
    if (p.y>=0.0) { return textureLoad(cityTex,vec2i(pixel),0); }
    var ph: f32 = phaseAngle();
    var orbit: vec2f = vec2f(cos(ph),sin(ph));
    var dep: f32 = -p.y;
    var world: vec2f = vec2f(p.x,0.89)/(dep+0.045);
    world.x += 1.36*(uniforms.travel-0.5);
    var n: vec3f = field(world*vec2f(0.084,0.81)+0.086*orbit).rgb;
    var crest: f32 = field(world*vec2f(0.21,1.82)+0.07*orbit.yx).r;
    var wave: f32 = n.r-0.5+0.46*(crest-0.5);
    var rough: f32 = (0.013+dep*0.27)*(0.43+uniforms.ripples);
    var y: f32 = 0.211+uniforms.altitude*0.052;
    var pos: vec2f = vec2f(uv.x,2.0*y-uv.y);
    pos += vec2f(0.084*(n.g-0.5),wave)*rough;
    var ridge: f32 = y+0.6/uniforms.resolution.y;
    pos.y = max(ridge,pos.y);
    var reflected: vec3f = mirror(pos).rgb;
    var glimmer: vec3f = vec3f(0.0);
    for (var i: i32 = 1;i<=2;i++) {
        var drift: vec2f = vec2f(0.004,crest)*f32(i)*rough;
        glimmer += mirror(pos+drift).rgb;
        glimmer += mirror(vec2f(pos.x-drift.x,max(ridge,pos.y-drift.y))).rgb;
    }
    var lake: vec3f = reflected*0.68+glimmer*0.08;
    lake *= vec3f(0.76,0.84,0.94)*(0.66-0.81*min(0.54,dep));
    var mx: f32 = p.x-min(0.544,0.366+0.215*max(0.0,uniforms.resolution.x/uniforms.resolution.y-0.72))+0.06*uniforms.travel;
    var spread: f32 = 0.017+0.21*dep;
    var pathX: f32 = (mx+0.82*spread*(n.g-0.5))/spread;
    var sheen: f32 = exp(-1.55*pathX*pathX);
    var scale: f32 = min(1.0,dep*5.4);
    var normal: f32 = wave+0.37*(crest-0.5)+0.16*(n.g-0.5);
    var glitter: f32 = smoothstep(0.111,0.248,normal)*smoothstep(0.40,0.64,crest);
    lake += vec3f(0.45,0.86,1.09)*sheen*scale*(0.039+2.14*glitter);
    var spec: f32 = smoothstep(0.26,0.38,wave);
    lake += vec3f(0.05,0.29,0.36)*spec;

    if (dep > 0.028) {
        var floeWorld: vec2f = world * vec2f(0.24, 0.35);
        var air: vec3f = field(floeWorld * 2.4).rgb;
        var shoreIce: f32 = smoothstep(0.028, 0.18, dep);
        var bankCluster: f32 = smoothstep(0.095, 0.56, abs(p.x + 0.21 * (uniforms.travel - 0.5)) + 0.16 * dep);
        var patchMask: f32 = field(floeWorld * 0.72 + 0.05 * (air.rg - vec2f(0.5))).r;

        var plateCoord: vec2f = world * vec2f(1.18, 1.85) + 0.34 * (air.rg - vec2f(0.5));
        var cell: vec2f = floor(plateCoord);
        var f: vec2f = fract(plateCoord);
        var closest: f32 = 4.0;
        var second: f32 = 4.0;
        var cellId: f32 = 0.0;
        for (var j: i32 = -1; j <= 1; j++) {
            for (var i: i32 = -1; i <= 1; i++) {
                var off: vec2f = vec2f(f32(i), f32(j));
                var cid: vec2f = cell + off;
                var seed: vec2f = vec2f(hashCell(vec2i(cid)), hashCell(vec2i(cid + vec2f(17.0, 38.0))));
                var v: vec2f = off + vec2f(0.14) + 0.72 * seed - f;
                var d: f32 = dot(v, v);
                if (d < closest) {
                    second = closest;
                    closest = d;
                    cellId = hashCell(vec2i(cid + vec2f(53.0, 91.0)));
                } else {
                    second = min(second, d);
                }
            }
        }
        var edgeGap: f32 = sqrt(second) - sqrt(closest);
        var floePresent: f32 = smoothstep(0.43, 0.56, patchMask + 0.57 * bankCluster + 0.26 * cellId - 0.46);
        var plateBody: f32 = smoothstep(0.045, 0.125, edgeGap) * floePresent * shoreIce;
        var snowRim: f32 = smoothstep(0.032, 0.095, edgeGap) * (1.0 - smoothstep(0.11, 0.22, edgeGap)) * floePresent * shoreIce;
        var fineRime: f32 = field(world * vec2f(4.2, 6.4) + vec2f(cellId * 3.1, 0.4)).r;

        var warmBounce: vec3f = vec3f(0.072, 0.035, 0.012) * uniforms.beacon * exp(-5.5 * p.x * p.x) * (1.0 - smoothstep(0.03, 0.35, dep));
        var auroraTint: vec3f = vec3f(0.018, 0.033, 0.026) * uniforms.power;
        var plateCol: vec3f = mix(vec3f(0.14, 0.28, 0.42), vec3f(0.38, 0.58, 0.74), 0.38 + 0.44 * fineRime + 0.18 * cellId);
        plateCol += auroraTint * (0.4 + 0.6 * air.g) + warmBounce * (0.55 + 0.45 * fineRime);
        var rimCol: vec3f = vec3f(0.725, 1.0, 1.2) * (0.65 + 0.35 * air.r) + warmBounce * 1.4;
        plateCol = mix(plateCol, rimCol, snowRim * 0.78);

        var brash: f32 = smoothstep(0.012, 0.052, edgeGap) * (1.0 - plateBody) * floePresent * shoreIce * smoothstep(0.45, 0.82, air.b);
        lake = mix(lake, vec3f(0.18, 0.36, 0.48), brash * 0.42);
        lake = mix(lake, plateCol * (0.48 + 0.3 * fineRime), plateBody * (0.76 + 0.20 * shoreIce));
    }
    return vec4f(lake, min(22.0, 1.3 / (dep + 0.015)));
}

fn draw(pixel: vec2f) -> vec4f {
    if (!rigChanged()) { return quietFjord(pixel); }
    var sensor: vec2f = projectView(pixel);
    var dir: vec3f = normalize(rigRay(sensor));
    var city: vec4f = textureLoad(cityTex,vec2i(pixel),0);
    if (dir.y>=0.0) { return city; }
    var eye: vec3f = rigEye();
    var motion: f32 = rigMotion();
    var tPlane: f32 = max(0.0,eye.y)/max(0.00001,-dir.y);
    if (city.a<449.0 && city.a<tPlane) { return city; }

    var ph: f32 = phaseAngle();
    var orbit: vec2f = vec2f(cos(ph),sin(ph));
    var sinDep: f32 = -dir.y;
    var restDep: f32 = -dir.y/max(0.2,dir.z);
    var dep: f32 = mix(restDep,sinDep,motion);
    var hSurf: f32 = eye.y+0.74*(1.0-motion);
    var horizSoft: f32 = 0.045*(1.0-motion)*max(0.0,dir.z);
    var tSurf: f32 = min(450.0,hSurf/max(0.0005,sinDep+horizSoft));
    var surfXZ: vec2f = eye.xz+dir.xz*tSurf;
    var world: vec2f = surfXZ*vec2f(1.0,0.89)/0.74;
    world.x += 1.36*(uniforms.travel-0.5);

    // Anti-alias wave crests and ice edges using the ray-plane pixel footprint.
    var span: f32 = max(1.0,1.03*uniforms.resolution.y/uniforms.resolution.x);
    var dAng: f32 = rigFov()*span/uniforms.resolution.y;
    var fp: f32 = (tSurf*dAng/max(0.06,sinDep))/0.74;
    var waveFade: f32 = mix(1.0,1.0/(1.0+0.35*fp),motion);
    var crestFade: f32 = mix(1.0,1.0/(1.0+0.85*fp),motion);
    var n: vec3f = field(world*vec2f(0.084,0.81)+0.086*orbit).rgb;
    var crest: f32 = field(world*vec2f(0.21,1.82)+0.07*orbit.yx).r;
    var nFilt: vec3f = mix(vec3f(0.5),n,waveFade);
    var crestFilt: f32 = mix(0.5,crest,crestFade);
    var wave: f32 = nFilt.r-0.5+0.46*(crestFilt-0.5);
    var rough: f32 = (0.013+min(0.55,dep)*0.27)*(0.43+uniforms.ripples);

    // Perturb the 3D water normal so reflections stay free of screen-space shear on roll, wide, or nadir.
    var worldSlope: vec2f = vec2f(nFilt.g-0.5,crestFilt-0.5)*(0.055*(0.43+uniforms.ripples)*waveFade*motion);
    var radialSlope: vec2f = dir.xz*(0.52*wave*rough);
    var crossSlope: vec2f = vec2f(-dir.z,dir.x)*(0.084*(nFilt.g-0.5)*rough);
    var waterN: vec3f = normalize(vec3f(worldSlope.x+radialSlope.x+crossSlope.x,1.0,worldSlope.y+radialSlope.y+crossSlope.y));
    var refl3d: vec3f = reflect(dir,waterN);
    refl3d.y = max(0.002,abs(refl3d.y));
    refl3d = normalize(refl3d);
    var reflDir: vec3f = refl3d;
    if (motion<1.0) {
        var restSensor: vec2f = vec2f(sensor.x+0.084*(n.g-0.5)*rough*span*(uniforms.resolution.x/uniforms.resolution.y),max(0.6*span/uniforms.resolution.y,-sensor.y+wave*rough*span));
        var reflRest: vec3f = normalize(rigRay(restSensor));
        reflRest.y = max(0.002,reflRest.y);
        reflDir = normalize(mix(reflRest,refl3d,motion));
    }

    var lateral: f32 = min(1.0,uniforms.resolution.x/(1.14*uniforms.resolution.y));
    var citCenter: vec2f = vec2f(-(-0.003+0.233*(uniforms.travel-0.5))*lateral*16.0*zoom(),16.0);
    var hitGeo: vec3f = eye+dir*min(450.0,tPlane);
    hitGeo.y = 0.0;
    var dCit: f32 = length(vec3f(citCenter.x,1.5,citCenter.y)-eye);

    var scrCheck: vec3f = projectToScreen(reflDir);
    var tapPad: f32 = 0.11+2.2*rough;
    var needEnv: bool = scrCheck.z<0.22 || scrCheck.x<tapPad || scrCheck.x>1.0-tapPad || scrCheck.y<tapPad || scrCheck.y>1.0-tapPad;
    if (!needEnv) {
        var cProbe: vec4f = mirror(scrCheck.xy);
        if (cProbe.a<dCit+10.5 && cProbe.a>max(0.0,dCit-11.0)) { needEnv = true; }
    }
    var envCol: vec3f = vec3f(0.042,0.098,0.195);
    if (needEnv) { envCol = reflectEnv(reflDir,hitGeo,citCenter,ph); }
    var reflected: vec3f = sampleReflected(eye,hitGeo,reflDir,citCenter,dCit,motion,envCol);
    var glimmer: vec3f = vec3f(0.0);
    var hLen: f32 = length(dir.xz);
    var hAxis: vec2f = vec2f(0.0,1.0);
    if (hLen>0.0001) { hAxis = dir.xz/hLen; }
    var sideAxis: vec2f = vec2f(-hAxis.y,hAxis.x);
    for (var i: i32 = 1; i<=2; i++) {
        var fi: f32 = f32(i);
        var dyTap: f32 = crestFilt*fi*rough*span;
        var dxTap: f32 = 0.004*fi*rough*span*mix(uniforms.resolution.x/uniforms.resolution.y,1.0,motion);
        var rPlus: vec3f = normalize(vec3f(reflDir.x+sideAxis.x*dxTap,max(0.002,reflDir.y+dyTap),reflDir.z+sideAxis.y*dxTap));
        var rMinus: vec3f = normalize(vec3f(reflDir.x-sideAxis.x*dxTap,max(0.002,reflDir.y-dyTap),reflDir.z-sideAxis.y*dxTap));
        glimmer += sampleReflected(eye,hitGeo,rPlus,citCenter,dCit,motion,envCol);
        glimmer += sampleReflected(eye,hitGeo,rMinus,citCenter,dCit,motion,envCol);
    }
    var lake: vec3f = reflected*0.68+glimmer*0.08;
    var reflGain: f32 = 0.66-0.81*min(0.54,dep);
    lake *= vec3f(0.76,0.84,0.94)*reflGain;
    // Deep cold glacial water absorption visible when looking steeply down into the fjord.
    var deepBody: vec3f = mix(vec3f(0.011,0.028,0.048),vec3f(0.022,0.056,0.078),0.5+0.5*wave)+vec3f(0.005,0.015,0.014)*uniforms.power;
    lake += deepBody*motion*smoothstep(0.28,0.85,sinDep);

    // Pole-safe 3D moon glitter path aligned with the forward lunar azimuth.
    var moonX: f32 = min(0.544,0.366+0.215*max(0.0,uniforms.resolution.x/uniforms.resolution.y-0.72))-0.06*uniforms.travel;
    var moonHoriz: vec2f = normalize(vec2f(moonX,1.0));
    var fwdMoon: f32 = dot(dir.xz,moonHoriz);
    var crossMoon: f32 = dir.x*moonHoriz.y-dir.z*moonHoriz.x;
    var mx3d: f32 = (crossMoon/max(0.18,fwdMoon))*(1.0+moonX*moonX);
    var mxRest: f32 = sensor.x-moonX;
    var mx: f32 = mix(mxRest,mx3d,motion);
    var moonGate: f32 = mix(1.0,smoothstep(-0.06,0.28,fwdMoon/max(0.0001,hLen))*smoothstep(0.04,0.22,hLen),motion);
    var spread: f32 = 0.017+0.21*min(0.85,dep);
    var pathX: f32 = (mx+0.82*spread*(nFilt.g-0.5))/spread;
    // At steep angles only wave faces that tilt toward the moon can
    // return a glint. Keep its path out of the vertical view.
    var lunarSlope: f32 = (0.53+0.021*uniforms.altitude)/length(vec2f(moonX,1.0));
    var tilt: f32 = max(0.0,sinDep-lunarSlope*hLen);
    moonGate *= exp(-tilt*tilt*motion/(0.038+0.077*uniforms.ripples));
    var sheen: f32 = exp(-1.55*pathX*pathX)*moonGate;
    var scale: f32 = min(1.0,dep*5.4);
    var normalVal: f32 = wave+0.37*(crestFilt-0.5)+0.16*(nFilt.g-0.5);
    var glitter: f32 = smoothstep(0.111,0.248,normalVal)*smoothstep(0.40,0.64,crestFilt)*waveFade;
    lake += vec3f(0.45,0.86,1.09)*sheen*scale*(0.039+2.14*glitter);
    var spec: f32 = smoothstep(0.26,0.38,wave)*waveFade;
    lake += vec3f(0.05,0.29,0.36)*spec;

    // World-space Voronoi Arctic ice floes with footprint anti-aliasing.
    var plateFp: f32 = fp*1.85*motion;
    var floeVis: f32 = 1.0-smoothstep(0.45,1.45,plateFp);
    var shoreIceRest: f32 = smoothstep(0.028,0.18,dep);
    var basinR: f32 = length(surfXZ);
    var shoreIceWorld: f32 = (1.0-smoothstep(14.0,29.0,basinR))*smoothstep(0.012,0.09,sinDep);
    var shoreIce: f32 = mix(shoreIceRest,shoreIceWorld,motion)*floeVis;
    if (shoreIce>0.001) {
        var floeWorld: vec2f = world*vec2f(0.24,0.35);
        var air: vec3f = field(floeWorld*2.4).rgb;
        var bankRest: f32 = smoothstep(0.095,0.56,abs(sensor.x+0.21*(uniforms.travel-0.5))+0.16*dep);
        var channelX: f32 = abs(surfXZ.x+0.21*(uniforms.travel-0.5)*4.0)/max(3.6,abs(surfXZ.y)+1.4);
        var citRing: f32 = 1.0-smoothstep(4.5,10.5,length(surfXZ-citCenter));
        var rimBank: f32 = smoothstep(14.0,25.0,basinR);
        var bankWorld: f32 = clamp(smoothstep(0.10,0.58,channelX)+0.42*rimBank+0.28*citRing,0.0,1.0);
        var bankCluster: f32 = mix(bankRest,bankWorld,motion);
        var patchMask: f32 = field(floeWorld*0.72+0.05*(air.rg-vec2f(0.5))).r;

        var plateCoord: vec2f = world*vec2f(1.18,1.85)+0.34*(air.rg-vec2f(0.5));
        var cell: vec2f = floor(plateCoord);
        var f: vec2f = fract(plateCoord);
        var closest: f32 = 4.0;
        var second: f32 = 4.0;
        var cellId: f32 = 0.0;
        for (var j: i32 = -1; j<=1; j++) {
            for (var i: i32 = -1; i<=1; i++) {
                var off: vec2f = vec2f(f32(i),f32(j));
                var cid: vec2f = cell+off;
                var seed: vec2f = vec2f(hashCell(vec2i(cid)),hashCell(vec2i(cid+vec2f(17.0,38.0))));
                var v: vec2f = off+vec2f(0.14)+0.72*seed-f;
                var d: f32 = dot(v,v);
                if (d<closest) {
                    second = closest;
                    closest = d;
                    cellId = hashCell(vec2i(cid+vec2f(53.0,91.0)));
                } else {
                    second = min(second,d);
                }
            }
        }
        var edgeGap: f32 = sqrt(second)-sqrt(closest);
        var aaEdge: f32 = 0.38*plateFp;
        var floePresent: f32 = smoothstep(0.43,0.56,patchMask+0.57*bankCluster+0.26*cellId-0.46);
        var plateBody: f32 = smoothstep(max(0.001,0.045-0.25*aaEdge),0.125+aaEdge,edgeGap)*floePresent*shoreIce;
        var snowRimFade: f32 = 1.0/(1.0+3.2*plateFp);
        var snowRim: f32 = smoothstep(0.032,0.095+aaEdge,edgeGap)*(1.0-smoothstep(0.11,0.22+aaEdge,edgeGap))*floePresent*shoreIce*snowRimFade;
        var rimeFade: f32 = 1.0/(1.0+2.4*plateFp);
        var fineRime: f32 = mix(0.5,field(world*vec2f(4.2,6.4)+vec2f(cellId*3.1,0.4)).r,rimeFade);

        var warmRest: f32 = exp(-5.5*sensor.x*sensor.x)*(1.0-smoothstep(0.03,0.35,dep));
        var citDist: f32 = length(surfXZ-citCenter);
        var warmWorld: f32 = exp(-0.014*citDist*citDist);
        var warmBounce: vec3f = vec3f(0.072,0.035,0.012)*uniforms.beacon*mix(warmRest,warmWorld,motion);
        var auroraTint: vec3f = vec3f(0.018,0.033,0.026)*uniforms.power;
        var plateCol: vec3f = mix(vec3f(0.14,0.28,0.42),vec3f(0.38,0.58,0.74),0.38+0.44*fineRime+0.18*cellId);
        plateCol += auroraTint*(0.4+0.6*air.g)+warmBounce*(0.55+0.45*fineRime);
        var rimCol: vec3f = vec3f(0.725,1.0,1.2)*(0.65+0.35*air.r)+warmBounce*1.4;
        plateCol = mix(plateCol,rimCol,snowRim*0.78);

        var brash: f32 = smoothstep(0.012,0.052+aaEdge,edgeGap)*(1.0-plateBody)*floePresent*shoreIce*smoothstep(0.45,0.82,air.b);
        lake = mix(lake,vec3f(0.18,0.36,0.48),brash*0.42);
        lake = mix(lake,plateCol*(0.48+0.3*fineRime),plateBody*(0.76+0.20*shoreIce));
    }

    // Finite atmospheric distance falloff toward the Arctic fjord horizon mist.
    var trueDist: f32 = min(450.0,tPlane);
    var distFog: f32 = motion*(1.0-exp(-max(0.0,trueDist-12.0)*0.0085))*0.62;
    var horizMist: vec3f = vec3f(0.088,0.151,0.249)+vec3f(0.008,0.026,0.024)*uniforms.power;
    lake = mix(lake,horizMist,distFog);

    var origDist: f32 = min(22.0,1.3/(dep+0.015));
    // The authored shot uses a reflected screen coordinate. Match
    // that first sample while the lens rises from water level.
    var carry: f32 = smoothstep(0.0,0.19,motion);
    if (carry<1.0) { lake = mix(quietFjord(pixel).rgb,lake,carry); }
    return vec4f(lake,mix(origDist,trueDist,motion));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
