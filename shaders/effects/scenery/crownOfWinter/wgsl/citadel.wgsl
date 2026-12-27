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
@group(0) @binding(1) var mountainTex: texture_2d<f32>;
@group(0) @binding(2) var weatherTex: texture_2d<f32>;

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

// Distance and half-span are in the same coordinates as the pixel footprint.
fn inlay(d: f32, radius: f32, pixel: f32) -> f32 {
    return (1.0-smoothstep(max(0.0,radius-pixel),radius+pixel,abs(d)))*min(1.0,1.6*radius/pixel);
}

// Keep the projected width inside the current tower cell. Only the central
// tower has room for external pinnacles and a full armillary sphere.
fn spire(q: vec2f, seed: f32, width: f32, height: f32, aa: f32, back: vec3f) -> vec3f {
    var x: f32 = q.x/width;
    var y: f32 = q.y/height;
    var dx: f32 = abs(x);
    var px: f32 = aa/width;
    var py: f32 = aa/height;
    var high: bool = height>0.30;
    var reach: f32 = 1.0-0.18*seed;
    if (high) { reach = 1.38; }
    if (dx>reach+px) { return back; }
    var eave: f32 = 0.556+0.118*seed;
    var bulb: f32 = smoothstep(0.16,0.81,fract(3.63*seed+0.25));
    var neck: f32 = 0.94-0.072*bulb;
    var enamel: f32 = smoothstep(0.34,0.76,fract(seed*6.129));
    if (high) {
        eave = 0.701;
        neck = 0.893;
        bulb = 1.0;
        enamel = 0.94;
    }
    var gallery: f32 = eave-0.164;
    var ph: f32 = phaseAngle();
    var amber: vec3f = vec3f(2.18,0.816,0.21)*uniforms.beacon;
    var brass: vec3f = vec3f(0.5,0.224,0.058);
    var ice: vec3f = vec3f(0.49,0.64,0.82);
    var r: f32 = 0.0;
    var blur: f32 = px;
    var col: vec3f = vec3f(0.0);
    var detail: f32 = smoothstep(0.036,0.13,height)*smoothstep(3.0,11.0,width/aa);

    if (y>=neck) {
        // Turned finial. The balls are round in world space, even on squat roofs.
        var z: f32 = (y-neck)*height/width;
        if (!high && dx>0.23+px) { return back; }
        var tip: f32 = (1.0-neck)*height/width;
        var size: f32 = min(1.0,tip*0.67);
        var bulbA: f32 = length(vec2f(x,z-0.24*size));
        var bulbB: f32 = length(vec2f(x,z-0.63*size));
        var d: f32 = min(bulbA-0.126*size,bulbB-0.078*size);
        r = 0.012+0.046*max(0.0,1.0-z/tip);
        r = max(r,dx-d);
        r = max(r,0.23*size-1.26*z);
        var radial: f32 = clamp(x/max(r,0.021),-1.0,1.0);
        col = brass*(0.17+1.02*smoothstep(-0.21,0.67,radial))+amber*0.067;
        col += vec3f(1.0,0.83,0.46)*inlay(radial-0.39,0.22,px/max(r,0.021));
        col += ice*0.91*inlay(x-0.048,0.028,px);
        col += amber*0.41*inlay(z-0.47*size,0.02,px);
        if (high) {
            // A fixed meridian and a tilted elliptical orbit share the needle.
            var axis: vec2f = vec2f(x,z-1.16);
            var orbit: f32 = 0.54*sin(ph);
            var tilt: vec2f = vec2f(cos(orbit),sin(orbit));
            var ellipse: vec2f = vec2f(dot(axis,tilt),dot(axis,vec2f(-tilt.y,tilt.x)));
            var hoop: f32 = 0.023-abs(length(axis)-0.325);
            var belt: f32 = 0.024-abs(length(ellipse*vec2f(0.35,1.0))-0.157);
            var band: f32 = max(hoop,min(belt,0.458-abs(ellipse.x)));
            if (band>r-dx) {
                r = dx+band;
                col = brass*(0.95+0.67*tilt.x)+amber*0.20;
                col += ice*0.79*inlay(ellipse.x-0.19,0.079,px);
            }
        }
        if (y>1.0) { r = min(r,(1.0-y)*height/width); }
    } else if (y>=eave) {
        var t: f32 = (y-eave)/(neck-eave);
        var s: f32 = 1.0-t;
        // Turn a cubic profile about the axis. Its derivative controls
        // the outline filter and how much snow can settle on the metal.
        var waist: f32 = mix(0.94,0.55,bulb);
        var swell: f32 = 4.72*bulb;
        if (high) { waist = 0.65; swell = 5.92; }
        var scale: f32 = min(1.0,reach);
        r = 0.073+scale*s*s*(waist+swell*t);
        var slope: f32 = scale*s*(s*swell-2.0*(waist+swell*t))*width/(height*(neck-eave));
        blur = px*sqrt(1.0+slope*slope);
        if (dx>r+blur) { return back; }
        // Cylindrical projection bunches the ribs near the rim. Broaden the
        // filter there and resolve the fine lattice only on wider cupolas.
        var u: f32 = clamp(x/r,-0.999,0.999);
        var face: f32 = sqrt(max(0.0,1.0-u*u));
        var twist: f32 = (seed-0.42)*2.9;
        var longitude: f32 = asin(u)*2.23+twist*t;
        var f: f32 = blur*2.23/(r*max(face,0.24));
        var ridge: f32 = abs(fract(longitude+0.5)-0.5);
        var fade: f32 = 1.0-smoothstep(0.13,0.49,f);
        var carved: f32 = cos(6.2831853*longitude)*fade;
        var flute: f32 = inlay(ridge,0.053,f);
        // A travelling specular line follows the normal of the embossed metal.
        var reflected: f32 = u-0.30-0.26*uniforms.travel+0.159*fade*sin(6.2831853*longitude);
        var sheen: f32 = exp(-28.0*reflected*reflected);
        var lum: f32 = 0.18+0.60*smoothstep(-0.56,0.59,u)+0.55*sheen;
        var frost: f32 = 0.21+0.79*smoothstep(-0.45,0.55,-slope);
        var metal: vec3f = mix(vec3f(0.032,0.165,0.21),vec3f(0.024,0.094,0.127),enamel);
        col = metal*lum*(0.86+0.46*carved);
        col += ice*lum*(0.12+0.66*sheen)*frost;
        col += vec3f(0.09,0.63,0.56)*uniforms.power*exp(-58.0*(u+0.84)*(u+0.84))*frost;
        col += ice*(0.09+0.35*frost)*inlay(face,0.27,0.17);
        // Interlaced gilt wire on the large domes, scalloped silver on the others.
        var course: f32 = t*6.0;
        var lattice: f32 = abs(fract(course)-0.5)-ridge;
        var weave: f32 = detail*inlay(lattice,0.035,f+py*6.0/(neck-eave));
        var scallop: f32 = fract(course*1.5+0.86*ridge*ridge);
        col *= 0.81+0.19*mix(scallop,1.0,max(enamel,1.0-fade));
        col += ice*frost*(1.0-enamel)*detail*inlay(scallop-0.78,0.054,f+py*9.0/(neck-eave));
        var trim: vec3f = mix(ice*0.79,brass+amber*0.062,enamel);
        col += trim*(flute*(0.16+0.56*lum)+weave*0.3*enamel);
        col += vec3f(1.21,1.05,0.72)*sheen*flute*frost;
        col += amber*(0.146*exp(-28.0*t)+0.036*flute);
        var grating: f32 = inlay(t-0.054-0.048*ridge,0.012,py/(neck-eave));
        col += (ice*0.72+brass*enamel)*grating;
        col += ice*0.46*inlay(t-0.022,0.009,py/(neck-eave));
    } else if (y>gallery) {
        // The open gallery above the balcony has a pointed central arch.
        var v: f32 = (y-gallery)/(eave-gallery);
        var pv: f32 = py/(eave-gallery);
        r = mix(0.61,0.53,bulb)*reach;
        var pier: f32 = r;
        var arch: f32 = max(dx-0.62*pier,(v-0.87)*0.97+0.79*dx*dx+0.29*dx);
        var opening: f32 = (1.0-smoothstep(-px,px,arch))*smoothstep(0.04,0.11,v);
        var rim: f32 = inlay(arch-0.054,0.026,px);
        var cap: f32 = smoothstep(0.81,0.945,v);
        r += (0.88*reach-r)*cap;
        r += 0.049*(1.0-smoothstep(0.03,0.14,v));
        col = vec3f(0.012,0.041,0.075)*(0.78+0.86*smoothstep(-0.10,0.08,x));
        var gleam: f32 = 0.46+0.29*smoothstep(-0.2,0.1,x)+0.41*sin(x*14.0);
        col += (brass*rim+ice*inlay(dx-pier*0.88,0.041,px))*gleam;
        col += brass*0.7*inlay(dx-pier*0.856-0.016*cos(v*54.0),0.019,px);
        col += amber*0.045*exp(-22.0*abs(arch));
        var teeth: f32 = 0.54+0.46*detail*cos(x*34.0);
        col += amber*(0.057+0.16*teeth)*inlay(v-0.893,0.027,pv);
        col += ice*inlay(1.0-v,0.032,pv)*(0.64+0.48*gleam);
        col += brass*(0.45+gleam)*inlay(0.94-v,0.014,pv);
        col *= 0.52+0.48*smoothstep(0.0,0.086,abs(v-0.833));
        var glass: vec3f = vec3f(0.0);
        var lamp: f32 = exp(-4.2*(dx+1.63*abs(v-0.34)));
        if (!high) {
            glass = back*0.34+amber*0.012;
            var frame: f32 = inlay(dx-0.29*pier,0.032,px);
            glass *= 1.0-0.76*frame;
            var pulse: f32 = (0.51+0.46*enamel)+0.13*cos(ph*2.0+seed*29.0);
            glass += amber*pulse*(0.38*lamp+0.07)*(1.0-0.85*frame);
            glass += amber*pulse*inlay(dx+0.41*abs(v-0.36),0.096,px)*smoothstep(0.2,0.8,detail);
            glass += brass*inlay(x,0.014,px);
            var screen: f32 = abs(fract(v*4.0)-0.5)-dx*1.29;
            glass += ice*0.39*detail*inlay(screen,0.029,1.29*px+4.0*pv);
        } else {
            // Fold two rotated squares into a pierced rose. Its brass plumb
            // weight traces a short pendulum arc from the lower point.
            var z: f32 = (v-0.57)*(eave-gallery)*height/width;
            var a: vec2f = abs(vec2f(x,z));
            var star: f32 = min(max(a.x,a.y),(a.x+a.y)*0.70710678);
            var ring: f32 = length(a);
            glass = back*0.80+amber*(0.012+0.26*lamp);
            glass += (brass+amber*0.19)*inlay(star-0.223,0.024,px);
            glass += (ice+brass)*0.48*inlay(ring-0.331,0.016,px);
            var spoke: f32 = min(min(a.x,a.y),abs(a.x-a.y)*0.70710678);
            var ray: f32 = inlay(spoke,0.017,px)*smoothstep(0.15,0.26,ring);
            glass += brass*ray*smoothstep(-0.35,-0.30,z);
            glass += ice*0.48*inlay(ring-0.141,0.013,px);
            glass += amber*0.67*inlay(ring,0.081,px);
            var angle: f32 = (0.046+0.064*uniforms.wind)*sin(ph*4.0);
            var pivot: vec2f = vec2f(x,z+0.32);
            var drop: f32 = dot(pivot,vec2f(sin(angle),-cos(angle)));
            var cord: f32 = dot(pivot,vec2f(cos(angle),sin(angle)));
            var chain: f32 = inlay(cord,0.017,px)*smoothstep(0.0,0.09,drop);
            chain *= 1.0-smoothstep(0.61,0.69,drop);
            glass += brass*chain;
            glass += amber*0.87*inlay(abs(cord)+0.51*abs(drop-0.57),0.10,px);
        }
        col = mix(col,glass,opening);
        if (high) {
            // Side pinnacles stand free of the drum.
            var needle: f32 = abs(dx-1.126);
            var fin: f32 = 0.006+0.123*(1.0-smoothstep(0.10,0.53,v));
            fin += 0.055*inlay(v-0.134,0.015,pv);
            var side: f32 = max(fin-needle,0.061-length(vec2f(needle,(v-0.51)*2.52)));
            // An ogee brace leaves a sliver of sky beneath each pinnacle.
            var curve: f32 = 1.126-0.43*smoothstep(0.16,0.85,v);
            var rib: f32 = 0.027-abs(dx-curve);
            side = max(min(side,(0.65-v)*1.4),rib);
            if (side>r-dx) {
                r = dx+side;
                col = brass*(0.23+0.76*gleam)+ice*inlay(needle,0.024,px);
                col += amber*0.18*inlay(v-0.13,0.02,pv);
            }
        }
    } else {
        // Recessed ogival windows, faceted piers and a stepped, corbelled balcony.
        var v: f32 = (gallery-y)*height/width;
        var shell: f32 = mix(0.81,0.604,smoothstep(0.0,gallery,y))*reach;
        var steps: f32 = 0.11*(1.0-smoothstep(0.41,0.49,v));
        steps += 0.17*(1.0-smoothstep(0.17,0.46,v));
        r = shell+reach*(steps+0.095*inlay(v-0.16,0.077,px));
        if (dx>r+px) { return back; }
        var u: f32 = x/shell;
        var facet: f32 = smoothstep(-0.13,0.0,u)+0.55*smoothstep(0.59,0.68,u);
        var stone: vec2f = field(q*vec2f(53.0,128.0)).rb;
        col = vec3f(0.024,0.038,0.067)*(0.54+facet)*(0.59+0.74*stone.x);
        var rows: f32 = max(1.0,floor(gallery*height/(width*1.21)+0.5));
        var row: f32 = (1.0-y/gallery)*rows;
        var cell: f32 = u*(2.5+smoothstep(0.075,0.086,height));
        var a: f32 = abs(fract(cell+0.5)-0.5);
        var b: f32 = fract(row);
        var windowD: f32 = max(a-0.295,max(0.158-b+0.74*a*a+0.49*a,b-0.78));
        var h: f32 = hashCell(vec2i(vec2f(floor(cell+0.5)+seed*211.0+11.0,floor(row))));
        var light: f32 = (0.008+0.66*smoothstep(0.34,0.85,h))*(0.77+0.23*sin(h*49.0+ph*2.0));
        var pane: f32 = 1.0-smoothstep(-px*2.3,px*2.3,windowD);
        pane *= (0.79+0.38*stone.x)*(0.63+0.37*b);
        col *= 0.70+0.30*smoothstep(0.0,0.28,a);
        col += brass*0.38*detail*inlay(a-0.47,0.023,px*2.3);
        pane *= 1.0-detail*0.59*inlay(a,0.021,px*2.2);
        col += amber*light*pane*(1.0-0.7*detail*inlay(b-0.61,0.019,px));
        col += brass*0.48*detail*inlay(windowD-0.071,0.038,px*2.4);
        col += ice*(0.20+0.18*facet)*inlay(abs(u)-0.945,0.043,px);
        col += ice*(0.095+0.12*stone.x+0.15*facet)*inlay(b-0.91,0.027,px);
        if (v<0.74) {
            var scallop: f32 = abs(fract(x*3.6)-0.5);
            var corbel: f32 = v-0.35-0.49*scallop*scallop-0.16*scallop;
            var carved: vec3f = vec3f(0.025,0.055,0.084)*(0.62+facet);
            carved += brass*inlay(corbel,0.038,px);
            carved += amber*(0.058+0.20*scallop)*inlay(v-0.261,0.032,px);
            carved += ice*inlay(v-0.109,0.047,px)*(0.42+stone.y*0.43+facet*0.25);
            carved *= 0.55+0.45*smoothstep(0.03,0.20,abs(v-0.18));
            col = mix(col,carved,1.0-smoothstep(-px,px,corbel));
        }
    }
    var tip: f32 = length(q-vec2f(0.0,height));
    var cover: f32 = smoothstep(-blur,blur,r-dx);
    return mix(back,col,cover)+amber*0.78*exp(-tip*820.0);
}

// Intersect a rounded granite core with oblique fracture planes. The
// snow line follows their inclination and recedes at the wet undercut.
fn graniteBlock(p: vec2f, seed: f32, aa: f32) -> vec4f {
    var v: vec2f = vec2f(p.x+(0.44*seed-0.2)*p.y,p.y+(0.59*seed-0.25)*p.x);
    if (max(abs(v.x),abs(v.y))>1.16) { return vec4f(0.0); }
    var sc: vec2f = v+vec2f(seed*9.7,seed);
    var vent: vec3f = field(sc*vec2f(0.29,0.26)).rgb;
    var seam: vec3f = field(sc*vec2f(0.64,0.49)).rgb;
    var a: vec2f = v+0.21*(vent.rg-vec2f(0.5))+0.106*(seam.rg-vec2f(0.5));
    var core: f32 = 1.0-dot(a*a,a*a);
    var edge: f32 = max(-core*0.28,dot(abs(a),vec2f(0.81,0.66))-1.08);
    if (edge>=aa) { return vec4f(0.0); }
    var depth: f32 = sqrt(max(0.0,core));
    var n: vec3f = vec3f(2.0*a*a*a,depth);
    var front: vec3f = vec3f(0.97-1.91*seed,0.47-0.86*seed,1.0);
    var z: f32 = 0.72-dot(front.xy,a);
    if (z<depth) { depth = z; n = front; }
    var top: vec3f = vec3f(0.98*seed-0.48,1.0,0.52);
    z = (0.9-dot(top.xy,a))/top.z;
    if (z<depth) { depth = z; n = top; }
    var cut: vec3f = vec3f(sign(a.x),0.44*(seed-0.8),0.46);
    z = (0.95-dot(cut.xy,a))/cut.z;
    if (z<depth) { depth = z; n = cut; }
    edge = max(edge,-0.63*depth);
    n = normalize(n+vec3f(0.49*(vent.rg-vec2f(0.5)),0.001));
    var sunlight: f32 = smoothstep(-0.38,0.73,dot(n,vec3f(0.77,0.56,0.27)));
    var fracture: vec2f = field(sc*vec2f(1.26,0.95)+vec2f(0.047*depth)).rg;
    var mica: f32 = 0.058+0.56*seam.r+0.75*fracture.x+0.26*vent.g;
    var fissure: f32 = smoothstep(0.0,0.13,abs(fracture.y-0.5));
    var flake: f32 = smoothstep(0.64,0.83,0.74*fracture.x+0.31*seam.r);
    var shelf: f32 = smoothstep(0.298,0.56,n.y+0.9*a.y+0.62*(seam.g-0.5)+0.64*(fracture.x-0.5));
    shelf = max(shelf,smoothstep(0.53,0.79,a.y+0.18*(vent.g-0.5)));
    var rock: vec3f = mix(vec3f(0.009,0.016,0.026),vec3f(0.096,0.117,0.147),sunlight)*mica*(0.49+0.51*fissure);
    var coat: vec3f = mix(vec3f(0.084,0.149,0.237),vec3f(0.45,0.58,0.72),sunlight)*(0.67+0.34*vent.r+0.2*seam.r);
    var color: vec3f = mix(rock,coat,max(shelf,flake*0.6));
    color *= (0.44+0.56*smoothstep(-0.94,-0.38,a.y))*(0.62+0.38*smoothstep(0.0,0.42,depth));
    var snowLap: f32 = 1.0-smoothstep(-0.83,-0.29,a.y+0.36*(seam.r-0.5));
    color = mix(color,coat*0.82,snowLap);
    return vec4f(color,1.0-smoothstep(-aa,aa,edge));
}

// The same battered stone courses wrap the curved towers and the straight curtain.
fn coursing(uv: vec2f, side: f32, aa: f32) -> vec3f {
    var joint: vec2f = uv*vec2f(89.0,191.0);
    joint.x += 0.5*floor(joint.y);
    var gap: vec2f = abs(fract(joint)-vec2f(0.5));
    var lime: f32 = max(inlay(gap.y-0.47,0.064,aa*191.0),inlay(gap.x-0.46,0.039,aa*89.0));
    var lichen: f32 = hashCell(vec2i(floor(joint)+vec2f(311.0)));
    var flake: vec2f = field(uv*vec2f(15.3,24.1)).rb;
    var rock: vec3f = mix(vec3f(0.019,0.027,0.044),vec3f(0.14,0.18,0.21),side);
    return rock*(0.3+0.37*lichen+0.61*flake.r+0.33*flake.g)*(1.0-0.42*lime);
}

// The window head is the intersection of two displaced arches.
fn lancet(uv: vec2f, radius: f32, rise: f32) -> f32 {
    return max(-uv.y,length(vec2f(abs(uv.x)+0.62*radius,max(0.0,uv.y-rise)))-1.62*radius);
}

fn hall(p: vec2f, span: f32, aa: f32, salt: f32, back: vec3f) -> vec3f {
    var run: f32 = span*(1.46-0.265*(uniforms.travel-0.50));
    var foot: f32 = max(-span-p.x,p.x-span-run);
    if (foot>aa || p.y>1.52*span || p.y < -2.63*span) { return back; }
    var side: f32 = max(0.0,p.x-span)/run;
    var rake: f32 = 0.28*side*span;
    var rise: f32 = p.y-rake;
    var peak: f32 = 1.08*span;
    var top: f32 = peak+min(0.0,1.08*p.x)-1.08*max(0.0,p.x-run);
    top += 0.28*span*clamp(p.x/run,0.0,1.0);
    var dust: vec3f = field(p*vec2f(14.3,23.7)+vec2f(salt)).rgb;
    top += 0.003*(dust.g-0.5);
    var shell: f32 = max(foot,p.y-top);
    var fill: f32 = 1.0-smoothstep(-aa,aa,shell);
    if (fill<=0.0) { return back; }
    var gable: f32 = 1.08*(span-abs(p.x));
    var slope: f32 = min(1.0,max(0.0,side*320.0));
    var col: vec3f = coursing(vec2f(p.x,rise),0.117+0.41*slope,aa);
    var frost: vec3f = vec3f(0.55,0.68,0.83);
    var eave: f32 = max(gable,0.0);
    var below: f32 = eave-rise;
    if (below<0.003) {
        var rib: f32 = abs(fract((p.x+rise*0.93)*137.0)-0.5);
        var tile: f32 = abs(fract(rise*200.0)-0.5);
        var coat: f32 = smoothstep(0.49,0.69,dust.r+0.16*dust.g-0.43*max(0.0,0.14-rib));
        var slate: vec3f = vec3f(0.025,0.065,0.083)*(0.84+0.61*tile);
        col = mix(slate,frost,coat*(0.25+0.59*dust.r));
        col += frost*(0.34*inlay(rib,0.08,aa*142.0)+0.52*inlay(p.y-top,0.003,aa));
        col *= 0.21+0.79*smoothstep(-0.003,0.002,-below);
    } else {
        var bay: f32 = mix(3.0*(p.x+span)/(2.0*span),4.0*side,slope);
        var ix: f32 = floor(bay);
        var pitch: f32 = mix(0.666667*span,run*0.25,slope);
        var cx: f32 = (fract(bay)-0.5)*pitch;
        var rail: f32 = 0.96*span;
        var level: f32 = floor(-rise/rail);
        var sill: f32 = fract(-rise/rail);
        var wy: f32 = (0.88-sill)*rail;
        var pane: f32 = lancet(vec2f(cx,wy),0.195*pitch,0.295*rail);
        if (rise>0.0) {
            pane = length(p-vec2f(0.0,span*0.35))-0.115*span;
            cx = p.x;
            wy = rise-0.35*span;
        }
        var warm: f32 = hashCell(vec2i(vec2f(ix+salt*14.0,level+14.0+slope*9.0)));
        var light: f32 = (0.031+0.57*smoothstep(0.20,0.77,warm))*uniforms.beacon;
        light *= 0.87+0.13*sin(phaseAngle()*3.0+41.0*warm);
        var mullion: f32 = max(inlay(cx,0.00088,aa),inlay(wy-0.27*rail,0.00094,aa));
        var candle: vec3f = vec3f(1.64,0.68,0.19)*light;
        var glass: f32 = 1.0-smoothstep(-aa,aa,pane);
        col *= 0.29+0.71*smoothstep(0.0,0.0045,pane);
        col += candle*(0.096*exp(-max(0.0,pane)*145.0)+glass*(0.88-0.76*mullion)*(0.62+0.8*dust.b));
        col += vec3f(0.19,0.144,0.108)*inlay(pane-0.003,0.0011,aa);
        if (rise<0.0) {
            var pier: f32 = 0.5*pitch-abs(cx);
            col *= 0.53+0.47*smoothstep(0.0,0.004,pier);
            col += frost*(0.14*inlay(pier-0.002,0.0011,aa)+0.28*inlay(sill-0.96,0.035,aa/rail));
        }
        col *= 0.23+0.77*smoothstep(0.0,0.013,below);
        col += frost*0.44*inlay(below-0.003,0.0015,aa);
    }
    return mix(back,col,fill);
}

// Project the outer wall in front of the palace. The crown follows the
// round face of each projecting drum into the angled flanks of the wall.
fn curtainWall(uv: vec2f, aa: f32, back: vec3f) -> vec3f {
    var x: f32 = uv.x;
    var ax: f32 = abs(x);
    if (ax>0.322 || uv.y>0.225) { return back; }
    var flank: f32 = max(0.0,ax-0.163);
    var y: f32 = uv.y+0.127*flank+0.079*abs(x-0.032);
    var snowLight: vec3f = vec3f(0.51,0.67,0.81);
    var flankLight: f32 = smoothstep(0.155,0.16,x);
    var col: vec3f = back;
    if (ax<0.281 && y<0.105) {
        var bay: f32 = x*28.0;
        var u: f32 = fract(bay)-0.5;
        var b: f32 = abs(u);
        var shadeEdge: f32 = min(abs(x-0.032),min(abs(x-0.189),abs(x+0.212)));
        var pillar: f32 = 0.087+max(0.0,0.086-y)*0.88;
        var merlon: f32 = smoothstep(0.18,0.29,abs(fract(x*102.0)-0.5));
        var parapet: f32 = 0.093+0.007*merlon;
        var seam: f32 = y-0.084+0.054*u*u;
        var buttress: f32 = 1.0-smoothstep(-aa*28.0,aa*28.0,b-pillar);
        var shade: f32 = (0.21+0.51*flankLight)*(0.58+0.42*smoothstep(0.0,0.2,b-pillar));
        shade += buttress*smoothstep(-0.082,0.068,u)*0.57;
        var stone: vec3f = coursing(vec2f(x,y),shade,aa);
        stone *= 0.63+0.37*smoothstep(-0.002,0.0,seam);
        stone += snowLight*(0.066*inlay(seam,0.00083,aa)+0.86*inlay(y-parapet,0.0017,aa)+0.35*inlay(y-0.09,0.001,aa));
        stone += snowLight*buttress*0.22*inlay(u-0.06,0.027,aa*28.0);
        stone *= 0.32+0.68*smoothstep(0.016,0.05,shadeEdge);
        var slit: f32 = max(abs(u)-0.057,abs(y-0.054)*14.8-0.108);
        stone *= 0.19+0.81*smoothstep(-0.032,0.038,slit);
        col = mix(back,stone,1.0-smoothstep(-aa,aa,y-parapet));
    }
    // Arch stones converge on the spring line of the water gate.
    var gate: vec2f = uv-vec2f(-0.115,0.0);
    if (abs(gate.x)<0.049 && gate.y<0.102) {
        var span: f32 = lancet(gate,0.013,0.034);
        var arch: vec2f = vec2f(abs(gate.x)+0.0279,max(0.0,gate.y-0.037));
        var cut: f32 = arch.y/max(0.001,length(arch));
        var course: f32 = cut*8.7+min(0.0,gate.y-0.037)*143.0;
        var block: f32 = smoothstep(0.24,0.57,abs(fract(course)-0.5));
        var archShade: f32 = (0.28+0.55*smoothstep(-0.014,0.014,gate.x))*(1.0-0.54*block);
        var voussoir: vec3f = vec3f(0.15,0.169,0.2)*archShade;
        voussoir += snowLight*0.55*cut*inlay(span-0.012,0.0017,aa);
        var grille: f32 = inlay(fract(gate.x*176.0)-0.5,0.17,aa*176.0);
        var fire: f32 = exp(-64.0*length(gate-vec2f(-0.004,0.019)))*(1.0-0.83*grille);
        var door: vec3f = vec3f(0.008,0.009,0.016)+vec3f(0.95,0.29,0.061)*uniforms.beacon*fire;
        col = mix(col,mix(door,voussoir,smoothstep(-aa,aa,span)),1.0-smoothstep(0.008,0.011,span));
        col += vec3f(0.29,0.086,0.021)*exp(-54.0*length(gate-vec2f(0.0,0.016)))*uniforms.beacon;
    }
    return col;
}

fn drum(uv: vec2f, center: f32, width: f32, aa: f32, col: vec3f) -> vec3f {
    var snowLight: vec3f = vec3f(0.51,0.67,0.81);
    var x: f32 = uv.x;
    var offset: f32 = x-center;
    var radial: f32 = offset/width;
    var r: f32 = abs(radial);
    var front: f32 = sqrt(max(0.0,1.0-radial*radial));
    var depth: f32 = uv.y+0.006*front+0.105*abs(center);
    var taper: f32 = 0.78+0.21*smoothstep(0.0,0.13,0.114-depth);
    var eave: f32 = 0.133;
    if (center< -0.15) { eave = 0.119; }
    var sill: f32 = eave-0.016;
    var body: vec3f = coursing(vec2f(offset,depth),smoothstep(-0.5,0.74,radial)*0.79,aa);
    var profile: f32 = (r-taper)*width;
    var slitD: f32 = lancet(vec2f(offset,depth-0.061),0.0021,0.012);
    body *= 0.11+0.89*smoothstep(-aa,aa,slitD);
    var lip: f32 = 0.034+0.009*(1.0-front);
    body += snowLight*(0.28*inlay(depth-lip,0.0013,aa)+0.22*inlay(depth-eave+0.034,0.001,aa));
    body *= 0.46+0.54*smoothstep(0.0,0.005,abs(depth-lip+0.003));
    if (depth>sill-0.013) {
        profile = (r-0.95)*width;
        var arc: f32 = asin(clamp(radial,-1.0,1.0))*2.89;
        var loopX: f32 = abs(fract(arc+0.5)-0.5);
        var porch: f32 = max(loopX-0.32,abs(depth-sill-0.005)*106.0-0.48);
        body *= 0.23+0.77*smoothstep(-0.095,0.13,porch);
        body += vec3f(0.28,0.126,0.045)*uniforms.beacon*(1.0-smoothstep(-0.14,0.18,porch))*max(0.0,radial);
        body += snowLight*0.51*inlay(depth-sill+0.004,0.0015,aa);
    }
    if (depth>eave) {
        var peak: f32 = (depth-eave)/0.072;
        var cone: f32 = 1.04-1.71*peak+0.63*peak*peak;
        profile = max((r-cone)*width,depth-eave-0.074);
        var bevel: f32 = abs(fract(2.1*radial/max(0.045,cone))-0.5);
        body = mix(vec3f(0.005,0.017,0.024),vec3f(0.079,0.164,0.18),smoothstep(-0.34,0.63,radial+0.41*bevel));
        body += snowLight*(0.25+0.44*bevel)*exp(-65.0*(depth-eave));
    }
    body += snowLight*0.61*inlay(depth-eave,0.0017,aa);
    return mix(col,body,1.0-smoothstep(-aa,aa,profile));
}

fn rampart(uv: vec2f, aa: f32, back: vec3f) -> vec3f {
    var x: f32 = uv.x;
    var ax: f32 = abs(x);
    if (ax>0.322 || uv.y>0.225) { return back; }
    var drift: f32 = smoothstep(0.17,0.31,ax);
    var center: f32 = 0.032;
    if (x< -0.07) { center = -0.212; }
    if (x>0.127) { center = 0.189; }
    if (ax>0.248) { center = sign(x)*0.286; }
    var width: f32 = 0.031-0.011*drift;
    return drum(uv,center,width,aa,curtainWall(uv,aa,back));
}

fn elevation(pixel: vec2f) -> vec4f {
    var p: vec2f = rigAtDepth(projectView(pixel),16.0);
    var lateral: f32 = min(1.0,uniforms.resolution.x/(1.14*uniforms.resolution.y));
    var q: vec2f = p/zoom()+vec2f((-0.003+0.233*(uniforms.travel-0.5))*lateral,0.0);
    var horizon: vec4f = textureLoad(mountainTex,vec2i(pixel),0);
    if (abs(q.x)>0.49 || q.y<0.0 || q.y>0.535) { return horizon; }
    var aa: f32 = 0.92*rigFov()/(uniforms.resolution.y*zoom());
    var footprint: f32 = 0.71*rigFov()*max(1.0,1.03*uniforms.resolution.y/uniforms.resolution.x)/(uniforms.resolution.y*zoom());
    var col: vec3f = horizon.rgb;
    var dist: f32 = horizon.a;
    var look: f32 = (uniforms.travel-0.5)*lateral;
    if (rigChanged()) { look += rigEye().x/16.0; }
    var ax: f32 = abs(q.x);
    var arch: f32 = max(0.0,1.0-ax*2.52);
    // High court and cloisters. Each layer projects in front of the one behind it.
    var court: vec2f = q-vec2f(0.037+0.04*look,0.112);
    if (court.y>=-0.091 && court.y<0.372 && abs(court.x)<0.3) {
        for (var i: i32 = 0; i<2; i++) {
            var k: f32 = f32(i);
            var stepX: f32 = 0.097-0.021*k;
            var u: f32 = (court.x+0.011*k*look)/stepX+0.5+0.38*k;
            var idx: f32 = floor(u);
            var cx: f32 = (idx-0.38*k)*stepX;
            var seed: f32 = hashCell(vec2i(vec2f(idx+73.0,12.0+k)));
            var height: f32 = 0.353-abs(cx)*(0.57+0.23*seed)+0.047*(seed-0.5)-0.134*k;
            if (i==0 && idx==0.0) { height = 0.353; }
            if (abs(cx)>0.201 || height<0.053 || court.y>height+0.005) { continue; }
            var width: f32 = stepX*(0.313+0.042*seed);
            var prev: vec3f = col;
            if (court.y<0.0) {
                var along: f32 = (fract(u)-0.5)*stepX;
                var side: f32 = smoothstep(-0.71,0.63,along/width);
                var pier: vec3f = coursing(vec2f(along,court.y),side*0.64,footprint);
                pier += vec3f(0.09,0.12,0.15)*inlay(court.y+0.004,0.0014,footprint);
                col = mix(col,pier,1.0-smoothstep(-footprint,footprint,abs(along)-0.84*width));
            } else {
                col = spire(vec2f((fract(u)-0.5)*stepX,court.y),seed,width,height,footprint,col);
            }
            if (dot(col-prev,col-prev)>0.000001) { dist = 17.0-0.3*k; }
        }
    }
    if (q.y<0.335 && ax<0.344) {
        var prev: vec3f = col;
        var gallery: vec2f = q-vec2f(0.155+0.011*look,0.126);
        col = hall(gallery,0.039,footprint,5.2,col);
        var upper: vec2f = q-vec2f(-0.012+0.017*look,0.245);
        col = hall(upper,0.046,footprint,2.14,col);
        var east: vec2f = q-vec2f(0.069+0.004*look,0.18);
        col = hall(east,0.043,footprint,4.52,col);
        var west: vec2f = q-vec2f(-0.125,0.174);
        col = hall(west,0.047,footprint,1.46,col);
        var chapel: vec2f = q-vec2f(-0.04-0.014*look,0.147);
        col = hall(chapel,0.037,footprint,8.19,col);
        col = rampart(q+vec2f(0.034*look,0.0),footprint,col);
        if (dot(col-prev,col-prev)>0.000001) { dist = 16.0; }
    }

    if (q.y < 0.184 * arch) {
        var cliff: vec3f = field(vec2f(0.84 * q.x, 0.0)).rgb;
        var cragProfile: f32 = field(vec2f(q.x * 4.5, 0.86)).r - 0.5;
        var h: f32 = arch * (0.041 + 0.084 * (cliff.r - 0.5) + 0.066 * cragProfile);
        h *= smoothstep(0.012,0.034,abs(q.x+0.115+0.034*look));
        if (q.y < h) {
            var rock: vec3f = field(q * vec2f(5.2, 2.4)).rgb;
            var micro: f32 = field(q * vec2f(18.0, 12.0)).r;
            var depthFromCrest: f32 = h - q.y;
            var snowCap: f32 = smoothstep(0.54, 0.84, rock.r + 0.35 * rock.g - 5.2 * depthFromCrest);
            var ledgeSnow: f32 = smoothstep(0.56, 0.78, rock.g + 0.25 * micro) * smoothstep(0.004, 0.032, q.y);
            var islandRock: vec3f = vec3f(0.014, 0.028, 0.056) * (0.55 + 0.85 * micro);
            var islandSnow: vec3f = vec3f(0.22, 0.315, 0.427) + vec3f(0.18, 0.09, 0.03) * uniforms.beacon * exp(-18.0 * depthFromCrest);
            col = mix(islandRock, islandSnow, clamp(snowCap + 0.55 * ledgeSnow, 0.0, 1.0));
            // Crisp dark shoreline undercut meeting the fjord water
            col *= (0.45 + 0.55 * smoothstep(0.0, 0.014, q.y));
            dist = 15.5;
        }
    }
    // Boulders are rooted at the waterline. The gate sill stays open
    // between the two abutments as the camera moves.
    if (ax<0.406 && q.y<0.084) {
        for (var j: i32 = 0; j<3; j++) {
            var k: f32 = f32(j);
            var pitch: f32 = 0.083-0.029*k;
            var u: f32 = (q.x+(0.042+k*0.006)*look)/pitch+0.29*k;
            var id: f32 = floor(u);
            var salt: f32 = hashCell(vec2i(vec2f(179.0+id,7.0+k)));
            var h: f32 = (0.052-0.0188*k)*(0.42+0.58*salt)*(0.26+0.74*arch);
            var v: vec2f = vec2f((fract(u)-0.5)*2.54,(q.y+0.18*h)/h);
            var rock: vec4f = graniteBlock(v,salt,footprint/h);
            var cover: f32 = rock.a*smoothstep(0.014,0.024,abs(q.x+0.115+0.034*look))*(1.0-smoothstep(0.303,0.402,ax));
            col = mix(col,rock.rgb,cover);
            if (cover>0.5) { dist = 15.1; }
        }
    }

    // Wind carries lanterns from the courtyards in a drifting spiral.
    // Sample only the altitude interval of the current fragment.
    if (uniforms.beacon>0.0 && q.x>-0.32 && q.x<0.40 && q.y>0.018 && q.y<0.455) {
        var ph: f32 = phaseAngle();
        for (var j: i32 = 0; j<3; j++) {
            var lane: f32 = f32(j);
            var row: f32 = (q.y-0.04)*38.0-16.0*fract(uniforms.time)-0.36*lane;
            for (var n: i32 = -1; n<=1; n++) {
                var id: f32 = floor(row)+f32(n);
                var wrapped: f32 = id-16.0*floor(id/16.0);
                var key: vec2f = vec2f(wrapped,lane+108.0);
                var h0: f32 = hashCell(vec2i(key));
                var h1: f32 = hashCell(vec2i(key+vec2f(51.0)));
                var y: f32 = 0.04+(id+16.0*fract(uniforms.time)+0.36*lane+0.67*h0)/38.0;
                var theta: f32 = y*17.0+lane*2.16+0.95*h0+0.23*sin(2.0*ph+y*6.0);
                var x: f32 = (0.238-0.19*y)*cos(theta)+0.10*(h1-0.5)+0.37*uniforms.wind*y;
                var offset: vec2f = q-vec2f(x,y);
                if (abs(offset.x)>0.028) { continue; }
                var front: f32 = sin(theta);
                var fade: f32 = smoothstep(0.042,0.127,y)*(1.0-smoothstep(0.296,0.431,y));
                if (dist<18.0) { fade *= smoothstep(-0.1,0.38,front); }
                var rad: f32 = (0.0011+0.0014*h1)*(1.0+0.29*front);
                var flame: f32 = (0.76+0.24*sin(8.0*ph+71.0*h0))*uniforms.beacon*fade;
                var radius: f32 = length(offset*vec2f(1.0,0.73));
                var core: f32 = 1.0-smoothstep(rad-aa,rad+aa,radius);
                var heat: f32 = exp(-length(offset)/(rad*2.51));
                col += flame*(vec3f(2.51,1.06,0.21)*core+vec3f(0.55,0.17,0.028)*heat);
            }
        }
    }
    var apex: vec2f = abs(q-vec2f(0.037+0.04*look,0.465));
    var star: f32 = exp(-84.0*length(apex))+exp(-810.0*min(apex.x,apex.y)-48.0*max(apex.x,apex.y));
    col += vec3f(4.0,1.68,0.27)*uniforms.beacon*star*smoothstep(0.0,0.024,0.535-q.y);
    if (dist<18.0) {
        var fog: f32 = exp(-q.y*26.0);
        col += vec3f(0.009,0.016,0.027)*fog;
    }
    return vec4f(col,dist);
}

// The palace is measured in the same units as its painted elevation.
// Bound the walls in plan, then clip the top against both roof slopes.
fn winterPrism(o: vec3f, d: vec3f, r: vec3f, eave: f32, rake: f32) -> vec3f {
    var inv: vec3f = (step(vec3f(0.0),d)*2.0-vec3f(1.0))/max(abs(d),vec3f(0.000001));
    var t0: vec3f = -o*inv;
    var span: vec3f = abs(inv*r);
    var a: vec3f = t0-span;
    var b: vec3f = t0+span;
    var entry: f32 = max(max(a.x,a.y),a.z);
    var leave: f32 = min(min(b.x,b.y),b.z);
    if (entry>leave || leave<0.0001) { return vec3f(500.0); }
    var face: f32 = 0.0;
    if (a.x>a.z) { face = 1.0; }
    if (a.y>=max(a.x,a.z)) { face = 2.0; }
    if (rake>0.0) {
        for (var i: i32 = 0; i<2; i++) {
            var slope: f32 = rake*(2.0*f32(i)-1.0);
            var g: f32 = d.y+slope*d.x;
            var h: f32 = eave-o.y-slope*o.x;
            if (g< -0.000001) {
                if (h/g>entry) { entry = h/g; face = 2.0; }
            } else if (g>0.000001) { leave = min(leave,h/g); }
            else if (h<0.0) { return vec3f(500.0); }
        }
    }
    if (entry>=leave || leave<0.0001) { return vec3f(500.0); }
    return vec3f(max(entry,0.0001),leave,face);
}

fn snowSlate(p: vec2f, side: f32, aa: f32) -> vec3f {
    var dust: vec3f = field(p*vec2f(6.3,10.1)).rgb;
    var tile: vec2f = abs(fract(p*vec2f(208.0,152.0))-vec2f(0.5));
    var rib: f32 = inlay(tile.x-0.44,0.067,aa*157.0);
    var cap: f32 = smoothstep(0.37,0.78,dust.x+0.19*dust.z+0.091*rib);
    var col: vec3f = mix(vec3f(0.019,0.046,0.071),vec3f(0.41,0.58,0.74),cap);
    return col*(0.35+side*0.29+0.12*tile.y+0.15*rib);
}

fn courtHouse(eye: vec3f, dir: vec3f, prior: vec4f, building: vec4f, salt: f32, aa: f32) -> vec4f {
    var span: f32 = building.w;
    var run: f32 = span*(1.46-0.265*(uniforms.travel-0.5));
    var center: vec3f = building.xyz;
    var o: vec3f = eye-center;
    var hit: vec3f = winterPrism(o,dir,vec3f(span,0.32,run),1.08*span,1.08);
    if (hit.x>=prior.w) { return prior; }
    var p: vec3f = o+dir*hit.x;
    if (p.y+center.y<0.0) { return prior; }
    var local: vec2f = p.xy;
    var side: f32 = 0.51;
    if (hit.z>1.5) {
        return vec4f(snowSlate(p.xz+vec2f(salt),step(0.0,p.x),aa),hit.x);
    }
    if (hit.z>0.5) {
        local.x = span+0.5*(p.z+run);
        local.y += 0.14*span*(1.0+p.z/run);
        side = 0.29+0.58*step(0.0,p.x);
    }
    var rock: vec3f = coursing(local,side,aa);
    var color: vec3f = hall(local,span,aa,salt,rock);
    return vec4f(color*(0.62+0.74*side),hit.x);
}

// Clip each sloping drum against its end planes before solving the
// radial intersection. A steep ray can strike any roof or gallery ledge.
fn courtSpire(eye: vec3f, dir: vec3f, prior: vec4f, base: vec3f, width: f32, height: f32, seed: f32, aa: f32) -> vec4f {
    var o: vec3f = eye-base;
    var high: bool = height>0.30;
    var bound: f32 = 1.06*width;
    if (high) { bound = 1.39*width; }
    var ceiling: f32 = height;
    if (high) { ceiling = max(height,0.893*height+1.51*width); }
    var mid: f32 = 0.5*(ceiling-base.y);
    var slab: vec3f = winterPrism(o-vec3f(0.0,mid,0.0),dir,vec3f(bound,mid+base.y,bound),0.0,0.0);
    if (slab.x>=prior.w || slab.x>=slab.y) { return prior; }

    // Use the same proportions as the painted elevation.
    var reach: f32 = 1.0-0.18*seed;
    var bulb: f32 = smoothstep(0.16,0.81,fract(3.63*seed+0.25));
    var eave: f32 = 0.556+0.118*seed;
    var neck: f32 = 0.94-0.072*bulb;
    var waist: f32 = mix(0.94,0.55,bulb);
    var swell: f32 = 4.72*bulb;
    if (high) {
        reach = 1.38;
        bulb = 1.0;
        eave = 0.701;
        neck = 0.893;
        waist = 0.65;
        swell = 5.92;
    }
    var gallery: f32 = (eave-0.164)*height;
    var ledge: f32 = max(0.0,gallery-0.49*width);
    var pier: f32 = mix(0.61,0.53,bulb)*reach;
    var cap: f32 = gallery+0.81*(eave*height-gallery);
    var tip: f32 = (1.0-neck)*height;
    var size: f32 = min(width,tip*0.67);
    var nearD: f32 = max(0.0001,slab.x-0.00001);
    var farD: f32 = min(slab.y+0.00001,prior.w);
    var start: vec3f = o+nearD*dir;
    var closest: f32 = farD-nearD;
    var piece: i32 = -1;
    var speed: f32 = dot(dir.xz,dir.xz);
    for (var i: i32 = 0; i<18; i++) {
        var low: f32 = -base.y;
        var upper: f32 = 0.0;
        var r0: f32 = 0.84;
        var r1: f32 = 0.84;
        var centerX: f32 = 0.0;
        if (i==1) {
            low = 0.0;
            upper = ledge;
            r0 = 0.81*reach;
            r1 = 0.604*reach;
        } else if (i==2) {
            low = ledge;
            upper = gallery-0.16*width;
            r0 = 0.604*reach;
            r1 = 0.98*reach;
        } else if (i==3) {
            low = max(0.0,gallery-0.16*width);
            upper = gallery;
            r0 = 0.98*reach;
            r1 = 0.884*reach;
        } else if (i==4) {
            low = gallery;
            upper = cap;
            r0 = pier;
            r1 = pier;
        } else if (i==5) {
            low = cap;
            upper = eave*height;
            r0 = pier;
            r1 = 0.88*reach;
        } else if (i>=6 && i<14) {
            var t: f32 = f32(i-6)*0.125;
            var u: f32 = t+0.125;
            low = mix(eave,neck,t)*height;
            upper = mix(eave,neck,u)*height;
            r0 = 0.073+min(1.0,reach)*(1.0-t)*(1.0-t)*(waist+swell*t);
            r1 = 0.073+min(1.0,reach)*(1.0-u)*(1.0-u)*(waist+swell*u);
        } else if (i==14) {
            low = neck*height;
            upper = low+0.18*size;
            r0 = 0.23*size/width;
            r1 = 0.0;
        } else if (i==15) {
            low = neck*height;
            upper = height;
            r0 = 0.058;
            r1 = 0.012;
        } else if (i>=16) {
            if (!high) { break; }
            low = gallery;
            upper = gallery+0.55*(eave*height-gallery);
            r0 = 0.14;
            r1 = 0.02;
            centerX = (2.0*f32(i-16)-1.0)*1.126*width;
        }
        if (upper<=low) { continue; }
        var entry: f32 = 0.0;
        var leave: f32 = closest;
        if (abs(dir.y)>0.0000001) {
            var a: f32 = (low-start.y)/dir.y;
            var b: f32 = (upper-start.y)/dir.y;
            entry = max(0.0,min(a,b));
            leave = min(leave,max(a,b));
        } else if (start.y<low || start.y>upper) { continue; }
        if (entry>leave) { continue; }

        var p: vec3f = start+entry*dir-vec3f(centerX,0.0,0.0);
        var taper: f32 = width*(r1-r0)/(upper-low);
        var radius: f32 = max(0.0,width*r0+(p.y-low)*taper);
        var c: f32 = dot(p.xz,p.xz)-radius*radius;
        if (c>0.0) {
            var rate: f32 = taper*dir.y;
            var a: f32 = speed-rate*rate;
            var b: f32 = dot(p.xz,dir.xz)-radius*rate;
            var disc: f32 = b*b-a*c;
            if (disc<0.0 || (b>=0.0 && a>=0.0)) { continue; }
            var root: f32 = sqrt(max(0.0,disc));
            if (b<0.0) {
                entry += c/(root-b);
            } else {
                entry += (-b-root)/a;
            }
            if (entry>leave) { continue; }
        }
        if (entry<closest) { closest = entry; piece = i; }
    }

    // Brass beads meet the needle on its axis.
    for (var j: i32 = 0; j<2; j++) {
        var k: f32 = f32(j);
        var radius: f32 = size*mix(0.126,0.078,k);
        var rel: vec3f = start-vec3f(0.0,neck*height+size*mix(0.24,0.63,k),0.0);
        var along: f32 = -dot(rel,dir)/dot(dir,dir);
        var delta: vec3f = rel+along*dir;
        var disc: f32 = radius*radius-dot(delta,delta);
        if (disc<0.0) { continue; }
        var d: f32 = along-sqrt(disc/dot(dir,dir));
        if (d>=0.0 && d<closest) { closest = d; piece = 15; }
    }
    // The fixed meridian and moving brass orbit share the painted
    // finial's center. Tilt the orbit in depth so its front projection
    // is the same ellipse, and trace both sides of each wire.
    if (high) {
        var rel: vec3f = (start-vec3f(0.0,neck*height+1.16*width,0.0))/width;
        var along: f32 = -dot(rel,dir);
        var delta: vec3f = rel+along*dir;
        var disc: f32 = 0.61*0.61-dot(delta,delta);
        if (disc>0.0) {
            var span: f32 = sqrt(disc);
            var walk: f32 = max(-span,-along);
            var endD: f32 = min(span,closest/width-along);
            var orbit: f32 = 0.54*sin(phaseAngle());
            var tilt: vec2f = vec2f(cos(orbit),sin(orbit));
            // March in each wire's own coordinates. A grazing miss on
            // the nearer orbit must still reach the meridian behind it.
            var rate: vec2f = vec2f(dot(dir.xy,tilt),dot(dir.xy,vec2f(-tilt.y,tilt.x)));
            var speedB: f32 = length(vec3f(0.35*rate.x,rate.y,0.9367497*rate.y-0.35*dir.z));
            for (var j: i32 = 0; j<96; j++) {
                if (walk>=endD) { break; }
                var p: vec3f = delta+walk*dir;
                var ellipse: vec2f = vec2f(dot(p.xy,tilt),dot(p.xy,vec2f(-tilt.y,tilt.x)));
                var hoop: f32 = length(vec2f(length(p.xy)-0.325,p.z))-0.023;
                var radial: f32 = length(ellipse*vec2f(0.35,1.0))-0.157;
                var axial: f32 = 0.9367497*ellipse.y-0.35*p.z;
                var belt: f32 = length(vec2f(radial,axial))-0.024;
                var rim: f32 = (abs(ellipse.x)-0.458)/max(0.0001,abs(rate.x));
                var gap: f32 = min(hoop,max(belt/speedB,rim));
                if (gap<0.00025) {
                    var metal: vec3f = vec3f(0.5,0.224,0.058)*(0.95+0.67*tilt.x);
                    metal += vec3f(2.18,0.816,0.21)*uniforms.beacon*0.20;
                    metal += vec3f(0.49,0.64,0.82)*0.79*inlay(ellipse.x-0.19,0.079,aa/width);
                    return vec4f(metal,nearD+width*(along+walk));
                }
                walk += gap;
            }
        }
    }
    if (piece<0) { return prior; }
    var contact: vec3f = start+closest*dir;
    var depth: f32 = nearD+closest;
    var off: f32 = contact.x;
    if (speed>0.000001) {
        var arc: f32 = dot(contact.xz,vec2f(dir.z,-dir.x))/sqrt(speed);
        off = mix(off,arc,smoothstep(0.04,0.51,speed/dot(dir,dir)));
    }
    if (piece>=16) { off = contact.x; }
    var y: f32 = clamp(contact.y,-base.y,height);
    var uv: vec2f = vec2f(off,y);
    var color: vec3f = vec3f(0.0);
    if (piece>=6) {
        color = snowSlate(contact.xz+vec2f(seed),step(0.0,off),aa);
    } else {
        color = coursing(uv,0.62*smoothstep(-width,width,off),aa);
    }
    if (piece>0) {
        color = spire(vec2f(off,max(0.0,y)),seed,width,height,aa,color);
    }
    return vec4f(max(color,vec3f(0.0)),depth);
}

// Intersect the drum and its spire separately. The eave overhangs
// the narrow walk and casts a shadow on the arrow slits below.
fn turret(eye: vec3f, dir: vec3f, prior: vec4f, center: f32, aa: f32) -> vec4f {
    var width: f32 = 0.031-0.011*smoothstep(0.17,0.31,abs(center));
    var sill: f32 = 0.127-0.105*abs(center);
    if (center< -0.15) { sill -= 0.014; }
    var o: vec3f = eye-vec3f(center,0.0,0.0);
    var a: f32 = dot(dir.xz,dir.xz);
    var b: f32 = dot(dir.xz,o.xz);
    var c: f32 = dot(o.xz,o.xz);
    var t: f32 = prior.w;
    var radius: f32 = 0.921*width;
    var delta: f32 = b*b-a*(c-radius*radius);
    if (delta< -a*width*width*0.27) { return prior; }
    if (delta>=0.0 && a>0.0000001) {
        var side: f32 = (-b-sqrt(delta))/a;
        var y: f32 = o.y+dir.y*side;
        if (side>0.0 && side<t && y>0.0 && y<=sill) { t = side; }
    }
    var pitch: f32 = 1.04*width/0.072;
    var d: f32 = sill+0.072-o.y;
    var qa: f32 = a-pitch*pitch*dir.y*dir.y;
    var qb: f32 = b+pitch*pitch*dir.y*d;
    var qc: f32 = c-pitch*pitch*d*d;
    var disc: f32 = qb*qb-qa*qc;
    if (disc>=0.0 && abs(qa)>0.0000001) {
        for (var i: i32 = 0; i<2; i++) {
            var roof: f32 = (-qb+(2.0*f32(i)-1.0)*sqrt(disc))/qa;
            var y: f32 = o.y+dir.y*roof;
            if (roof>0.0 && roof<t && y>=sill && y<=sill+0.072) { t = roof; }
        }
    }
    if (t>=prior.w) { return prior; }
    var p: vec3f = o+dir*t;
    var across: f32 = dot(p.xz,vec2f(dir.z,-dir.x))/max(0.00001,sqrt(a));
    var angle: f32 = across/max(0.00001,length(p.xz));
    var sun: f32 = dot(normalize(p.xz+vec2f(0.0000001)),vec2f(0.82,-0.38));
    var ratio: f32 = max(0.0,(p.y-sill)/0.072);
    var taper: f32 = 0.778+0.12*smoothstep(0.0,0.135,sill-p.y);
    if (p.y>=sill) { taper = max(0.032,1.04-1.71*ratio+0.63*ratio*ratio); }
    var x: f32 = angle*width*taper;
    var lift: f32 = 0.006*(1.0-sqrt(max(0.0,1.0-(x*x)/(width*width))));
    var col: vec3f = drum(vec2f(center+x,p.y+lift),center,width,aa,coursing(p.xy,0.48,aa));
    return vec4f(col*(0.93+0.32*sun),t);
}

// The water gate lies back from the stone reveal. Trace it through
// the arch so the grille and its warm spill recede at grazing angles.
fn parapet(eye: vec3f, dir: vec3f, prior: vec4f, span: f32, aa: f32) -> vec4f {
    var halfSize: vec3f = vec3f(span,0.0505,0.012);
    var o: vec3f = eye-vec3f(0.0,halfSize.y,0.0);
    var ends: vec3f = winterPrism(o,dir,halfSize,0.0,0.0);
    if (ends.x>=prior.w) { return prior; }
    var t: f32 = ends.x;
    var p: vec3f = eye+dir*t;
    var x: f32 = p.x;
    var limit: f32 = 0.093+0.007*smoothstep(0.18,0.29,abs(fract(x*102.0)-0.5));
    limit -= 0.127*max(0.0,abs(x)-0.163)+0.079*abs(x-0.032);
    if (p.y>limit) {
        if (dir.y>=-0.00001) { return prior; }
        t += (limit-p.y)/dir.y;
        if (t>=min(prior.w,ends.y)) { return prior; }
        p = eye+dir*t;
        return vec4f(snowSlate(p.xz,0.92,aa),t);
    }
    var stone: vec3f = coursing(p.xy,0.28+0.42*step(0.0,p.x),aa);
    if (lancet(p.xy+vec2f(0.115,0.0),0.013,0.034)<0.0 && abs(dir.z)>0.00001) {
        t = min(t+0.012/abs(dir.z),ends.y);
        if (t>=prior.w) { return prior; }
        p = eye+dir*t;
        if (lancet(p.xy+vec2f(0.115,0.0),0.013,0.034)>0.0) { return vec4f(stone*0.53,t); }
    }
    return vec4f(curtainWall(p.xy,aa,stone),t);
}

fn outerWard(eye: vec3f, dir: vec3f, prior: vec4f, look: f32, aa: f32) -> vec4f {
    var hit: vec4f = prior;
    for (var i: i32 = 0; i<2; i++) {
        var signZ: f32 = f32(i)*2.0-1.0;
        var p: vec3f = eye+vec3f(0.034*look,0.0,signZ*0.124);
        hit = parapet(p,dir,hit,0.276,aa);
        var side: vec3f = vec3f(p.x-signZ*0.275,p.y,eye.z);
        hit = parapet(side.zyx,dir.zyx,hit,0.124,aa);
        p.z += 0.012*signZ;
        hit = turret(p,dir,hit,-0.286,aa);
        hit = turret(p,dir,hit,-0.212,aa);
        hit = turret(p,dir,hit,0.032,aa);
        hit = turret(p,dir,hit,0.189,aa);
        hit = turret(p,dir,hit,0.286,aa);
    }
    return hit;
}

// The shelf under the court drops past the drum footings into the fjord.
// Intersect the water gate channel with the slope, down to the sill.
fn courtShelf(p: vec2f) -> f32 {
    var corner: vec2f = max(abs(p)-vec2f(0.239,0.093),vec2f(0.0));
    var drop: f32 = max(0.0,length(corner)-0.049);
    var arch: f32 = max(0.0,1.0-2.52*abs(p.x));
    var cliff: f32 = field(p*vec2f(0.84,1.21)).r;
    var ridge: f32 = abs(fract(13.71*p.x-9.87*p.y+0.26*cliff)-0.5);
    var rise: f32 = 0.019+0.016*arch+0.022*(cliff-0.5)-0.017*ridge;
    var toe: f32 = min(0.395-abs(p.x),0.221-abs(p.y));
    var shelf: f32 = min(0.48*toe,rise-0.49*drop);
    var cut: f32 = 0.86*(abs(p.x+0.115)-0.017)+max(0.0,p.y+0.123);
    return min(shelf,cut);
}

fn courtLedge(p: vec3f, aa: f32) -> vec3f {
    var dx: f32 = clamp(aa,0.00047,0.0029);
    var u: vec2f = vec2f(dx,0.0);
    var n: vec3f = normalize(vec3f(courtShelf(p.xz-u)-courtShelf(p.xz+u),2.0*dx,courtShelf(p.xz-u.yx)-courtShelf(p.xz+u.yx)));
    var q: vec2f = p.xz+vec2f(0.34,0.77)*p.y;
    var rock: vec2f = field(q*vec2f(5.2,2.4)).rg;
    var micro: f32 = field(q*vec2f(18.0,12.0)).r;
    var facet: f32 = smoothstep(-0.19,0.93,dot(n,vec3f(0.77,0.56,-0.27)));
    var cap: f32 = smoothstep(0.54,0.84,rock.x+0.35*rock.y+0.58*(n.y-0.91));
    var ledge: f32 = smoothstep(0.56,0.78,rock.y+0.25*micro)*smoothstep(0.004,0.032,p.y);
    var dark: vec3f = vec3f(0.014,0.028,0.056)*(0.55+0.85*micro);
    var spill: f32 = exp(-26.0*length(vec2f(p.x+0.115,p.z+0.126)));
    var pale: vec3f = vec3f(0.22,0.315,0.427)+vec3f(0.18,0.09,0.03)*uniforms.beacon*spill;
    var stone: vec3f = mix(dark,pale,min(1.0,cap+0.55*ledge));
    return stone*(0.36+0.75*facet)*(0.45+0.55*smoothstep(0.0,0.014,p.y));
}

// Clip a rounded stone against its inclined fracture planes. Work in
// local radii and carry the normal of the nearest surviving surface.
fn courtStone(eye: vec3f, dir: vec3f, radii: vec3f, seed: f32, limit: f32) -> vec4f {
    var o: vec3f = eye/radii;
    var d: vec3f = dir/radii;
    var rate: f32 = dot(d,d);
    var along: f32 = -dot(o,d)/rate;
    var nearest: vec3f = o+along*d;
    var gap: f32 = 1.0-dot(nearest,nearest);
    if (gap<=0.0) { return vec4f(500.0); }
    var span: f32 = sqrt(gap/rate);
    var entry: f32 = along-span;
    var leave: f32 = along+span;
    if (entry>=limit || leave<=0.0001) { return vec4f(500.0); }
    var normal: vec3f = nearest-span*d;
    for (var i: i32 = 0; i<5; i++) {
        var plane: vec3f = vec3f(0.97-1.91*seed,0.47-0.86*seed,1.0);
        var edge: f32 = 0.72;
        if (i==1) { plane = vec3f(0.98*seed-0.48,1.0,0.52); edge = 0.90; }
        if (i==2) { plane = vec3f(-1.0,0.44*(seed-0.8),0.46); edge = 0.86; }
        if (i==3) { plane = vec3f(1.0,0.44*(seed-0.8),0.46); edge = 0.86; }
        if (i==4) { plane = vec3f(0.63*seed-0.42,0.34,-1.0); edge = 0.79; }
        var v: f32 = dot(plane,d);
        var h: f32 = edge-dot(plane,o);
        if (v< -0.000001) {
            if (h/v>entry) { entry = h/v; normal = plane; }
        } else if (v>0.000001) {
            leave = min(leave,h/v);
        } else if (h<0.0) { return vec4f(500.0); }
    }
    if (entry>=leave || entry<0.0001 || entry>=limit) { return vec4f(500.0); }
    return vec4f(normalize(normal/radii),entry);
}

// Each strip follows a wall. Bound the cells by the part of the ray
// inside the strip and in front of the nearest shore intersection.
fn courtShore(eye: vec3f, dir: vec3f, prior: vec4f, look: f32, aa: f32) -> vec4f {
    var o: vec3f = eye+vec3f(0.034*look,0.0,0.0);
    var bounds: vec3f = winterPrism(o-vec3f(0.0,0.027,0.0),dir,vec3f(0.407,0.027,0.244),0.0,0.0);
    if (bounds.x>=min(500.0,prior.w)) { return prior; }
    var endT: f32 = min(prior.w,bounds.y);
    var depth: f32 = bounds.x;
    var low: f32 = depth;
    var stride: f32 = 1.0/max(0.01,1.85*length(dir.xz)-dir.y);
    var stepMin: f32 = clamp(aa*0.46,0.00031,0.0016);
    var hit: vec4f = prior;
    for (var i: i32 = 0; i<96; i++) {
        var point: vec3f = o+dir*depth;
        var clearance: f32 = point.y-courtShelf(point.xz);
        if (clearance<0.0) {
            for (var j: i32 = 0; j<6; j++) {
                var mid: f32 = 0.5*(low+depth);
                var probe: vec3f = o+dir*mid;
                if (probe.y>courtShelf(probe.xz)) { low = mid; } else { depth = mid; }
            }
            if (depth<hit.w) { hit = vec4f(courtLedge(o+dir*depth,aa),depth); }
            break;
        }
        if (depth>=endT) { break; }
        low = depth;
        depth = min(endT,depth+max(stepMin,clearance*stride));
    }

    for (var wall: i32 = 0; wall<4; wall++) {
        var sense: f32 = 2.0*f32(wall%2)-1.0;
        var source: vec3f = vec3f(o.x,o.y,sense*o.z);
        var ray: vec3f = vec3f(dir.x,dir.y,sense*dir.z);
        var reach: f32 = 0.399;
        var bank: f32 = 0.167;
        if (wall>=2) {
            source = vec3f(o.z,o.y,sense*o.x);
            ray = vec3f(dir.z,dir.y,sense*dir.x);
            reach = 0.161;
            bank = 0.323;
        }
        for (var row: i32 = 0; row<3; row++) {
            var k: f32 = f32(row);
            var pitch: f32 = 0.083-0.029*k;
            var outer: f32 = bank+0.031*k;
            var high: f32 = 0.052-0.0188*k;
            var strip: vec3f = winterPrism(source-vec3f(0.0,0.5*high,outer),ray,vec3f(reach,0.5*high,0.49*pitch),0.0,0.0);
            if (strip.x>=min(500.0,hit.w)) { continue; }
            var fromX: f32 = source.x+ray.x*strip.x;
            var toX: f32 = source.x+ray.x*min(strip.y,hit.w);
            var first: i32 = i32(floor(min(fromX,toX)/pitch+0.29*k));
            var last: i32 = i32(floor(max(fromX,toX)/pitch+0.29*k));
            for (var j: i32 = first; j<=last; j++) {
                var center: f32 = (f32(j)+0.5-0.29*k)*pitch;
                var radius: f32 = min(0.439*pitch,reach-abs(center));
                if (wall==0) { radius = min(radius,abs(center+0.115)-0.017); }
                if (radius<0.002) { continue; }
                var salt: f32 = hashCell(vec2i(vec2f(179.0+f32(j),7.0+k+11.0*f32(wall))));
                var height: f32 = high*(0.42+0.58*salt)*(1.0-0.68*abs(center)/reach);
                var z: f32 = outer+(salt-0.5)*0.19*pitch;
                var radii: vec3f = vec3f(radius,height,0.379*pitch);
                var rel: vec3f = source-vec3f(center,-0.091*height,z);
                var side: vec4f = courtStone(rel,ray,radii,salt,hit.w);
                if (side.w>=min(500.0,hit.w)) { continue; }
                var local: vec3f = (rel+side.w*ray)/radii;
                var y: f32 = source.y+side.w*ray.y;
                if (y<0.0) { continue; }
                var normal: vec3f = vec3f(side.x,side.y,sense*side.z);
                if (wall>=2) { normal = normal.zyx; }
                var light: f32 = smoothstep(-0.38,0.73,dot(normal,vec3f(0.77,0.56,-0.27)));
                var face: vec2f = 0.79*local.xy+vec2f(0.11,0.16)*local.z;
                var grain: vec4f = graniteBlock(face,salt,aa/height);
                var rock: vec3f = mix(vec3f(0.014,0.028,0.056),grain.rgb,grain.a);
                var cap: vec3f = mix(vec3f(0.084,0.149,0.237),vec3f(0.45,0.58,0.72),light);
                var dust: f32 = smoothstep(0.59,0.93,normal.y)*smoothstep(0.0,0.39,local.y);
                var color: vec3f = mix(rock*(0.49+0.72*light),cap,0.49*dust);
                hit = vec4f(color*(0.43+0.57*smoothstep(0.0,0.008,y)),side.w);
            }
        }
    }
    return hit;
}

// The projected winding of each lane is the original courtyard spiral.
// Positive sine passes in front of the towers, toward negative Z.
fn courtLights(eye: vec3f, dir: vec3f, look: f32, aa: f32, depth: f32) -> vec3f {
    var col: vec3f = vec3f(0.0);
    if (uniforms.beacon<=0.0 || depth<=0.0) { return col; }
    var tip: vec3f = vec3f(0.037+0.04*look,0.465,0.062);
    var tipT: f32 = dot(tip-eye,dir);
    if (tipT>0.0) {
        var endPoint: vec3f = eye+depth*dir-tip;
        var visible: f32 = smoothstep(-0.001,0.001,depth-tipT);
        // The tower paints its own finial on the front of its cylindrical hull.
        if (endPoint.y> -0.057 && length(endPoint.xz)<0.049) { visible = 1.0; }
        var delta: vec3f = eye+tipT*dir-tip;
        var horizontal: f32 = length(dir.xz);
        var across: vec3f = vec3f(dir.z,0.0,-dir.x)/max(0.000001,horizontal);
        var apex: vec2f = abs(vec2f(dot(delta,across),dot(delta,cross(dir,across))));
        var spike: f32 = exp(-810.0*min(apex.x,apex.y)-48.0*max(apex.x,apex.y));
        var star: f32 = exp(-84.0*length(delta))+spike*smoothstep(0.0,0.041,horizontal);
        col += vec3f(4.0,1.68,0.27)*uniforms.beacon*star*visible*smoothstep(0.0,0.024,0.070-delta.y);
    }

    // Bound the altitude search by the visible portion of the orbit.
    var start: f32 = 0.0;
    var stop: f32 = depth+0.004;
    if (abs(dir.z)>0.000001) {
        var a: f32 = (-0.203-eye.z)/dir.z;
        var b: f32 = (0.203-eye.z)/dir.z;
        start = max(start,min(a,b));
        stop = min(stop,max(a,b));
    }
    if (start>=stop) { return col; }
    var y0: f32 = eye.y+start*dir.y;
    var y1: f32 = eye.y+stop*dir.y;
    var bottom: f32 = max(0.042,min(y0,y1)-0.035);
    var top: f32 = min(0.431,max(y0,y1)+0.035);
    if (bottom>=top) { return col; }
    var ph: f32 = phaseAngle();
    for (var j: i32 = 0; j<3; j++) {
        var lane: f32 = f32(j);
        var lift: f32 = 16.0*fract(uniforms.time)+0.36*lane;
        var first: f32 = floor((bottom-0.04)*38.0-lift);
        for (var n: i32 = 0; n<16; n++) {
            var id: f32 = first+f32(n);
            if (id+lift>(top-0.04)*38.0) { break; }
            var wrapped: f32 = id-16.0*floor(id/16.0);
            var key: vec2f = vec2f(wrapped,lane+108.0);
            var h0: f32 = hashCell(vec2i(key));
            var h1: f32 = hashCell(vec2i(key+vec2f(51.0)));
            var y: f32 = 0.04+(id+16.0*fract(uniforms.time)+0.36*lane+0.67*h0)/38.0;
            var theta: f32 = y*17.0+lane*2.16+0.95*h0+0.23*sin(2.0*ph+y*6.0);
            var x: f32 = (0.238-0.19*y)*cos(theta)+0.10*(h1-0.5)+0.37*uniforms.wind*y;
            var front: f32 = sin(theta);
            var z: f32 = 0.008-0.71*(0.238-0.19*y)*front;
            var offset: vec3f = vec3f(x,y,z)-eye;
            var t: f32 = dot(offset,dir);
            if (t<=0.0 || t>=stop) { continue; }
            var diff: vec3f = offset-t*dir;
            var separation: f32 = length(diff);
            if (separation>=0.035) { continue; }
            var fade: f32 = smoothstep(0.042,0.127,y)*(1.0-smoothstep(0.296,0.431,y));
            var rad: f32 = (0.0011+0.0014*h1)*(1.0+0.29*front);
            fade *= smoothstep(-rad,rad,depth-t)*(1.0-smoothstep(0.028,0.035,separation));
            var flame: f32 = (0.76+0.24*sin(8.0*ph+71.0*h0))*uniforms.beacon*fade;
            var radius: f32 = length(diff*vec3f(1.0,0.73,1.0));
            var footprint: f32 = max(0.000001,aa*t);
            var core: f32 = 1.0-smoothstep(rad-footprint,rad+footprint,radius);
            var heat: f32 = exp(-separation/(rad*2.51));
            col += flame*(vec3f(2.51,1.06,0.21)*core+vec3f(0.55,0.17,0.028)*heat);
        }
    }
    return col;
}

// All intersections share a unit length and the same local origin.
// The envelope also bounds the spiral of lights and the shore.
fn stronghold(pixel: vec2f) -> vec4f {
    var sky: vec4f = textureLoad(mountainTex,vec2i(pixel),0);
    var lateral: f32 = min(1.0,uniforms.resolution.x/(1.14*uniforms.resolution.y));
    var look: f32 = (uniforms.travel-0.5)*lateral;
    var unit: f32 = 16.0*zoom();
    var eye: vec3f = (rigEye()-vec3f(0.0,0.0,16.0))/unit+vec3f((-0.003+0.233*(uniforms.travel-0.5))*lateral,0.0,0.0);
    var dir: vec3f = normalize(rigRay(projectView(pixel)));
    // Start at the parallel projection of the original elevation.
    // Open each ray about its intersection with the court as the
    // eye clears the water. This keeps both images registered.
    var spread: f32 = smoothstep(0.085,1.0,rigMotion());
    if (spread<1.0 && dir.z>0.001) {
        var slope: vec3f = vec3f(dir.xy,0.0)*(1.0-spread);
        eye -= slope*(eye.z/dir.z);
        dir -= slope;
        unit /= length(dir);
        dir = normalize(dir);
    }
    var shell: vec3f = winterPrism(eye-vec3f(0.0,0.267,0.0),dir,vec3f(0.435,0.267,0.246),0.0,0.0);
    if (shell.x*unit>=sky.w) { return sky; }
    var pixelSize: f32 = rigFov()*max(1.0,1.03*uniforms.resolution.y/uniforms.resolution.x)/uniforms.resolution.y;
    var aa: f32 = 0.71*pixelSize*max(0.08,shell.x+0.124);
    var hit: vec4f = vec4f(sky.rgb,sky.w/unit);
    hit = courtShore(eye,dir,hit,look,aa);
    hit = outerWard(eye,dir,hit,look,aa);
    hit = courtHouse(eye,dir,hit,vec4f(0.155+0.011*look,0.126,-0.032,0.039),5.2,aa);
    hit = courtHouse(eye,dir,hit,vec4f(-0.012+0.017*look,0.245,-0.016,0.046),2.14,aa);
    hit = courtHouse(eye,dir,hit,vec4f(0.069+0.004*look,0.18,-0.036,0.043),4.52,aa);
    hit = courtHouse(eye,dir,hit,vec4f(-0.125,0.174,-0.021,0.047),1.46,aa);
    hit = courtHouse(eye,dir,hit,vec4f(-0.04-0.014*look,0.147,-0.054,0.037),8.19,aa);
    for (var i: i32 = 0; i<2; i++) {
        var k: f32 = f32(i);
        var stepX: f32 = 0.097-0.021*k;
        for (var j: i32 = -2; j<=3; j++) {
            var idx: f32 = f32(j);
            var cx: f32 = (idx-0.38*k)*stepX;
            if (abs(cx)>0.201) { continue; }
            var seed: f32 = hashCell(vec2i(vec2f(idx+73.0,12.0+k)));
            var height: f32 = 0.353-abs(cx)*(0.57+0.23*seed)+0.047*(seed-0.5)-0.134*k;
            if (i==0 && j==0) { height = 0.353; }
            if (height<0.053) { continue; }
            var width: f32 = stepX*(0.313+0.042*seed);
            var base: vec3f = vec3f(0.037+0.04*look+cx-0.011*k*look,0.112,0.062-0.047*k);
            hit = courtSpire(eye,dir,hit,base,width,height,seed,aa);
        }
    }
    var color: vec3f = hit.rgb+courtLights(eye,dir,look,0.92*pixelSize,hit.w);
    if (hit.w<sky.w/unit) {
        var height: f32 = max(0.0,eye.y+dir.y*hit.w);
        color += vec3f(0.009,0.016,0.027)*exp(-height*26.0);
        color = mix(color,vec3f(0.064,0.118,0.185),smoothstep(1.3,7.3,hit.w));
    }
    return vec4f(color,hit.w*unit);
}

fn draw(pixel: vec2f) -> vec4f {
    if (!rigChanged()) { return elevation(pixel); }
    var volume: vec4f = stronghold(pixel);
    var amount: f32 = smoothstep(0.0,0.19,rigMotion());
    if (amount<1.0) { return vec4f(mix(elevation(pixel).rgb,volume.rgb,amount),volume.w); }
    return volume;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
