// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    inclination: f32,
    bank: f32,
    eclipse: f32,
    shear: f32,
    ice: f32,
    debris: f32,
    focus: f32,
    corona: f32,
    halo: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var planetTex: texture_2d<f32>;

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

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

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    return vec2f(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

// The four corners of a cell at once. Direct3D copies this into every
// place that calls it.
fn hashCorners(x: vec2i, y: vec2i) -> vec4f {
    var h: vec4u = (vec4u(x.xyxy)*1597334677u) ^ (vec4u(y.xxyy)*3812015801u);
    h = (h ^ (h >> vec4u(16u)))*2246822519u;
    h = (h ^ (h >> vec4u(13u)))*3266489917u;
    return vec4f(h ^ (h >> vec4u(16u))) * 2.32830643654e-10;
}
fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    var v: vec4f = hashCorners(vec2i(vec2f(i.x,i.x+1.0)),vec2i(vec2f(i.y,i.y+1.0)));
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
}


// Relay transits in front of the rings. Foreshorten each articulated
// collector as it turns edge-on. Light the rims nearest the primary.
fn relay(behind: vec3f, p: vec2f, phase: f32, aa: f32, sun: vec2f) -> vec3f {
    var uv: vec2f = spin(p,-0.28-0.21*cos(phase*2.0));
    if (abs(uv.x) > 1.41 || abs(uv.y) > 0.73) { return behind; }
    var normLight: vec2f = spin(sun,-0.28-0.21*cos(phase*2.0));
    var sx: f32 = abs(uv.x);
    var sy: f32 = abs(uv.y);
    var body: vec3f = vec3f(0.0027,0.0056,0.012);
    var solarWhite: vec3f = vec3f(2.5,1.68,0.78);
    var col: vec3f = behind;
    var spine: f32 = max(sx-1.04,sy-0.018);
    var truss: f32 = max(abs(uv.x+0.08)-0.49,sy-0.047);
    var cabin: f32 = max(abs(uv.x+0.07)-0.304,sy-0.094+0.024*sin(61.0*uv.x));
    var dish: f32 = abs(length((uv-vec2f(-0.54,0.0))*vec2f(2.9,1.0))-0.328)-0.032;
    // Braced feed arms inside the collector and a pair of gold radiators
    // on the shaded bus hold the silhouette at an edge-on panel angle.
    var braces: f32 = max(abs(sy*0.90-uv.x-0.865)-0.009,abs(uv.x+0.70)-0.17);
    var radiator: f32 = max(abs(uv.x+0.251)-0.071,sy-0.141);
    var axis: f32 = min(min(spine,dish),min(truss,cabin));
    axis = min(axis,min(braces,radiator));
    var spec: f32 = pow(max(0.0,1.0-abs(uv.y-0.05)*32.0),3.0);
    var tint: vec3f = body+vec3f(0.12,0.26,0.49)*spec;
    tint += solarWhite*exp(-60.0*abs(axis))*smoothstep(-0.08,0.13,uv.y);
    var facing: f32 = smoothstep(-0.08,0.09,dot(uv,normLight));
    tint += (vec3f(0.079,0.195,0.31)+solarWhite*0.19*facing)*exp(-sy*16.0);
    tint += solarWhite*0.34*exp(-44.0*abs(radiator));
    col = mix(col,tint,1.0-smoothstep(-aa,aa,axis));
    var rot: f32 = 0.3+phase*2.0;
    var span: f32 = 0.1+0.51*abs(sin(rot));
    var crossbar: f32 = max(abs(uv.x-0.224)-0.0135,sy-span);
    var panel: f32 = max(abs(uv.x-0.22)-0.329,abs(sy-0.59*span)-0.342*span);
    // Filter the transverse electrodes as the collector foreshortens.
    var cell: f32 = (uv.x+0.109)*6.08;
    var fold: f32 = abs(fract(cell)-0.5);
    var row: f32 = abs(fract((sy/span-0.248)*8.77)-0.5);
    var ribs: f32 = smoothstep(0.378,0.486,fold);
    ribs = max(ribs,mix(0.13,smoothstep(0.384,0.488,row),smoothstep(13.0,23.0,span/aa)));
    var glint: f32 = pow(max(0.0,cos(rot-0.36-0.059*floor(cell))),64.0);
    var interference: f32 = cos(26.0*uv.x-2.0*rot+5.0*sy);
    var plate: vec3f = mix(vec3f(0.007,0.024,0.051),vec3f(0.038,0.12,0.27),0.5+0.43*interference);
    var reflectance: f32 = 0.17+0.63*pow(1.0-abs(sin(rot)),3.0);
    var busShadow: f32 = smoothstep(0.0,0.38,sy/span+0.29*normLight.y*mix(-1.0,1.0,step(0.0,uv.y))-0.15);
    var foil: vec3f = mix(plate*(0.19+0.81*busShadow)+solarWhite*glint*reflectance,body,ribs);
    var trace: f32 = abs(fract((uv.x+0.109)*18.24)-0.5);
    foil += vec3f(0.13,0.34,0.63)*smoothstep(0.44,0.5,trace)*(1.0-smoothstep(0.017,0.042,aa))*busShadow;
    foil += (0.12+0.4*glint)*solarWhite*exp(-84.0*abs(panel))*smoothstep(-0.2,0.14,dot(uv,normLight));
    col = mix(col,foil,1.0-smoothstep(-aa,aa,min(crossbar,panel)));
    var hot: f32 = length(uv-vec2f(1.038,0.0));
    var cold: f32 = length(uv+vec2f(1.038,0.0));
    var lamp: f32 = 0.6+11.0*pow(max(0.0,cos(phase*11.0)),16.0);
    col += lamp*vec3f(0.05,0.55,1.0)*exp(-44.0*hot);
    col += vec3f(3.7,0.35,0.023)*exp(-38.0*cold);
    return col;
}

// An orbital layer advances by a full repeat in one period. Each stone
// keeps a persistent identity, angular velocity, inclination and albedo.
fn chip(q: vec2f, id: f32, lightDir: vec2f, phase: f32, aa: f32) -> vec4f {
    var turn: f32 = phase*(1.0+floor(3.0*id))+id*142.0;
    var v: vec2f = spin(q,turn);
    v.y *= 1.23+0.55*id;
    var l: vec2f = spin(lightDir,turn);
    var r: f32 = length(v);
    var dir: vec2f = v/max(r,0.0001);
    var chips: f32 = 1.0-smoothstep(0.045,0.21,aa);
    var edge: f32 = 0.71+0.28*noise2(dir*3.1+vec2f(id*21.0))+0.089*mix(0.5,noise2(dir*12.0),chips);
    var d: f32 = r/edge;
    if (d>1.0+aa) { return vec4f(0.0); }
    // Intersect the rough ellipsoid with chipped crystal faces. Rotate
    // their planes about a second axis to reveal fresh facets in flight.
    var z: f32 = sqrt(max(0.0,1.0-d*d));
    var n: vec3f = vec3f(v/edge,z);
    var facet: vec3f = n;
    var exposed: f32 = 0.0;
    if (aa<0.41) {
        var tumble: f32 = phase*(1.0+floor(2.0*id))+31.1*id;
        var a: vec2f = vec2f(cos(tumble),sin(tumble));
        var lower: f32 = -z;
        var cap: f32 = z;
        var rimCut: f32 = d;
        for (var j: i32 = 0; j<11; j++) {
            var k: f32 = f32(j);
            var h: f32 = hashCell(vec2i(vec2f(floor(777.0*id),k)));
            var bearing: f32 = k*2.39996+0.57*h;
            var slope: f32 = (0.5+k)/5.5-1.0;
            var cut: vec2f = vec2f(cos(bearing),sin(bearing))*sqrt(max(0.0,1.0-slope*slope));
            var plane: vec3f = vec3f(cut.x,a.x*cut.y-a.y*slope,a.y*cut.y+a.x*slope);
            var boundary: f32 = 0.669+0.277*h+0.071*(edge-0.911);
            var gap: f32 = boundary-dot(v/edge,plane.xy);
            var height: f32 = gap/max(0.0001,abs(plane.z));
            if (plane.z>=0.0 && height<cap) {
                cap = height;
                facet = plane;
            }
            if (plane.z<0.0) { lower = max(lower,-height); }
            rimCut = max(rimCut,1.0-gap-abs(plane.z)*z);
        }
        var taper: f32 = 1.0-smoothstep(0.14,0.41,aa);
        exposed = smoothstep(0.0,0.17,z-cap)*taper;
        d = mix(d,max(rimCut,1.0+(lower-cap)*0.37),taper);
        n = normalize(mix(n,facet,exposed)+vec3f(0.000001));
        z = mix(z,cap,taper);
    }
    if (d>1.0+aa) { return vec4f(0.0); }
    var uv: vec2f = v/edge*4.2+vec2f(z*1.7+id*33.0,0.0);
    // Filter subpixel relief toward the mean instead of letting tiny
    // ice chips flicker between full daylight and deep shadow.
    var medium: f32 = 0.53*(1.0-smoothstep(0.036,0.145,aa));
    var fine: f32 = 0.33*(1.0-smoothstep(0.012,0.056,aa));
    var ambient: f32 = 0.5*(0.86-medium-fine);
    var surface: f32 = noise2(uv)+medium*noise2(uv*2.73)+fine*noise2(uv*7.2)+ambient;
    // A shifted sample follows the projected sun direction across the
    // chipped silhouette, carving facets into the grazing crescent.
    var upslope: vec2f = uv+0.21*l;
    var ramp: f32 = noise2(upslope)+medium*noise2(upslope*2.73)+fine*noise2(upslope*7.2)+ambient;
    var face: f32 = dot(n,normalize(vec3f(l,-0.46)))+1.56*(surface-ramp)+0.36*(surface-1.0);
    var crescent: f32 = smoothstep(-0.07-0.26*aa,0.52+0.41*aa,face);
    var fill: vec3f = vec3f(0.033,0.079,0.18)*(0.28+0.73*max(0.0,-dot(l,n.xy)));
    var alb: vec3f = mix(vec3f(0.66,0.84,1.0),vec3f(0.86,0.52,0.27),id);
    var radiance: vec3f = alb*(fill+vec3f(1.29,0.93,0.63)*crescent)*(surface*surface);
    // The frozen crust transmits the sun on thin ridges. Exposed rock
    // occludes the glancing light when a taller spur lies up-sun.
    var ridge: f32 = noise2(uv+0.54*l);
    var cavity: f32 = smoothstep(0.02,0.43,ridge-surface+0.18);
    var iceCap: f32 = smoothstep(0.73,1.32,surface)*smoothstep(-0.56,0.42,n.y+0.61-id);
    var spec: f32 = pow(max(0.0,1.0-abs(face-0.46)),9.0);
    radiance *= 1.0-0.63*cavity*chips;
    radiance += mix(vec3f(1.37,1.44,1.49),vec3f(1.23,1.41,1.64),smoothstep(0.051,0.17,aa))*iceCap*chips*(0.11*crescent+0.73*spec);
    var rim: f32 = max(0.0,dot(dir,l))*smoothstep(0.77,1.0,d);
    radiance += vec3f(2.18,1.14,0.61)*rim*(0.51+0.51*surface);
    var grain: f32 = noise2(uv*5.17+vec2f(2.17*surface));
    var ore: f32 = smoothstep(0.49,0.83,id*0.41+0.61*noise2(uv*0.731)+0.21*grain);
    var salt: f32 = smoothstep(0.27,0.77,0.77*surface-0.31*ore);
    var split: f32 = exp(-43.0*abs(grain-0.49))*chips;
    var glint: f32 = pow(max(0.0,dot(facet,normalize(vec3f(l,0.63)))),47.0);
    var bounce: f32 = smoothstep(-0.23,0.73,-dot(n.xy,l));
    var iron: vec3f = vec3f(1.21,0.327,0.066)*(0.21+1.09*crescent);
    var frozen: vec3f = vec3f(0.87,0.99,1.21)*(0.14+0.57*crescent);
    radiance *= mix(vec3f(1.0),vec3f(0.671,0.493,0.431),ore*chips);
    radiance += (0.19+0.81*exposed)*(0.31+0.69*grain)*mix(frozen*salt,iron,ore)*chips;
    radiance += vec3f(0.029,0.069,0.141)*bounce*(0.21+0.77*salt)*(0.33+0.67*exposed);
    var solarTint: vec3f = mix(vec3f(1.0),vec3f(1.11,1.023,0.91),1.0-smoothstep(0.051,0.17,aa));
    radiance += solarTint*vec3f(2.61,2.81,3.13)*glint*exposed*(0.33+0.67*salt);
    radiance *= 1.0-0.49*split;
    return vec4f(radiance,1.0-smoothstep(1.0-aa,1.0+aa,d));
}

// Telecentric at rest. Open the cone gradually and compensate the
// projected limb at the focus plane while the lens changes.
fn orbitBlend() -> f32 {
    var turn: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var offset: vec3f = -viewMatrix[3].xyz;
    var position: vec3f = vec3f(dot(viewMatrix[0].xyz,offset),dot(viewMatrix[1].xyz,offset),dot(viewMatrix[2].xyz,offset));
    var shift: f32 = length(position-vec3f(0.0,0.0,5.0));
    return smoothstep(0.0,1.0,max(turn,shift*0.5));
}
fn orbitalVector(v: vec3f) -> vec3f {
    return vec3f(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v));
}
fn orbitEye(focal: f32) -> vec3f {
    return orbitalVector(-viewMatrix[3].xyz)*(focal/5.0);
}
fn frameVector(p: vec3f, bankAngle: f32) -> vec3f {
    return vec3f(spin(p.xy,-bankAngle),p.z);
}
fn toFilm(v: vec3f) -> vec3f {
    return viewMatrix[0].xyz*v.x+viewMatrix[1].xyz*v.y+viewMatrix[2].xyz*v.z;
}

fn sweepIce(under: vec3f, frameUV: vec2f, lightDir: vec2f, px: f32, phase: f32, cycle: f32, sheet: vec3f, ray: vec3f, nearT: f32, stopT: f32, lensSpread: f32, weight: f32, centerUV: vec2f, lensRatio: f32, cone: f32) -> vec3f {
    var color: vec3f = under;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i < 12; i++) {
        var k: f32 = f32(i);
        var depth: f32 = (k+1.0)/12.0;
        var pitch: f32 = 0.038+0.36*depth*depth*depth;
        var width: f32 = 0.095+0.21*depth;
        var period: f32 = ceil(2.37/pitch)+floor(3.0*depth);
        var plane: vec2f = frameUV;
        var visibility: f32 = weight;
        var footprint: f32 = px;
        if (rigChanged()) {
            var distanceToIce: f32 = (-sign(ray.z)*(0.58+0.77*depth)-sheet.z)/ray.z;
            if (distanceToIce<=nearT || distanceToIce>=stopT) { continue; }
            plane = sheet.xy+ray.xy*distanceToIce;
            var scale: f32 = 1.0+distanceToIce*lensSpread;
            visibility *= smoothstep(0.01,0.15,scale)*(1.0-smoothstep(1.65,3.35,length(plane)));
            var cellScale: f32 = (1.0-cone*(0.58+0.77*depth)/1.6)*lensRatio;
            plane = (plane+centerUV)/cellScale-centerUV;
            footprint *= scale/(cellScale*max(0.3,abs(ray.z)));
        }
        var coords: vec2f = plane/pitch;
        coords += vec2f(period*cycle+3.0*uniforms.travel+0.61*sin(phase+k),0.49*cos(phase+2.4*k)+k*7.7);
        var cell: vec2f = floor(coords);
        var key: vec2f = vec2f(cell.x-period*floor(cell.x/period),cell.y+119.0*k);
        var id: f32 = hashCell(vec2i(key));
        var lat: f32 = abs(plane.y+0.087+0.159*uniforms.inclination+0.096*depth);
        var band: f32 = exp(-lat*lat/(width*width));
        var chance: f32 = (0.074+0.84*band)*uniforms.debris;
        if (id > chance+0.08) { continue; }
        var alpha: f32 = smoothstep(-0.08,0.08,chance-id)*smoothstep(0.0,0.18,uniforms.debris);
        alpha *= visibility;
        var seed: f32 = hashCell(vec2i(key+vec2f(34.0,71.0)));
        var jitter: f32 = hashCell(vec2i(key+vec2f(7.0,81.0)));
        var size: f32 = 0.017+0.16*pow(jitter,3.1);
        var offset: vec2f = vec2f(hashCell(vec2i(key+vec2f(53.0,5.0))),hashCell(vec2i(key+vec2f(78.0,51.0))))-vec2f(0.5);
        var center: vec2f = vec2f(0.5)+(0.77-1.9*size)*offset;
        center += 0.041*vec2f(cos(phase+id*65.0),sin(phase+seed*41.0));
        var delta: vec2f = fract(coords)-center;
        var blur: f32 = (footprint*0.66+0.008*depth*abs(uniforms.focus-depth))/pitch;
        var dist: f32 = length(delta);
        if (dist > size*1.32+2.0*blur) { continue; }
        // Classify the particle by its physical radius. A focus pull
        // can spread its light, but cannot turn a solid rock into a spark.
        if (size*pitch < 0.0036+0.003*depth || seed > 0.84) {
            // Circular, energy-conserving defocus on independent ice motes.
            var spread: f32 = size*size+blur*blur;
            var flare: f32 = exp(-2.8*dist*dist/spread)*size*size/spread;
            var sparkle: f32 = 0.11+2.7*pow(max(0.0,sin(phase*4.0+seed*167.0)),7.0);
            var tint: vec3f = mix(vec3f(0.33,0.78,1.0),vec3f(1.0,0.55,0.28),seed);
            color += tint*flare*alpha*sparkle;
        } else {
            // Use a rotated footprint only for resolved solids. Average
            // premultiplied radiance so sunlight stays inside the silhouette.
            var resolved: f32 = smoothstep(0.013,0.051,size*pitch);
            var w: f32 = min(0.83,max(0.57*footprint/(size*pitch),blur/size*(1.0-0.59*resolved)));
            var axis: vec2f = vec2f(0.42,0.17)*w;
            var other: vec2f = vec2f(-axis.y,axis.x);
            var q: vec2f = delta/size;
            var area: f32 = 0.0;
            var reflected: vec3f = vec3f(0.0);
            for (var j: i32 = select(0,1,uniforms.resolution.x<0.0); j<4; j++) {
                var place: vec2f = q+axis;
                if (j==1) { place = q-axis; }
                if (j==2) { place = q+other; }
                if (j==3) { place = q-other; }
                var shard: vec4f = chip(place,seed,lightDir,phase,w);
                area += shard.a;
                reflected += shard.rgb*shard.a;
            }
            area *= 0.25;
            reflected *= 0.25;
            color = color*(1.0-alpha*area)+alpha*reflected;
        }
    }
    return color;
}

fn draw(pixel: vec2f) -> vec4f {
    var color: vec3f = textureLoad(planetTex,vec2i(pixel),0).rgb;
    var cycle: f32 = fract(uniforms.time);
    var phase: f32 = cycle*6.28318530718;
    var px: f32 = max(1.0,1.19*uniforms.resolution.y/uniforms.resolution.x)/uniforms.resolution.y;
    var uv: vec2f = (pixel-0.5*uniforms.resolution)*px;
    var tilt: f32 = 0.16+0.26*uniforms.bank;
    var source: vec2f = vec2f(-0.12+0.43*(uniforms.travel-0.5),0.04+0.046*sin(2.0*phase));
    var sun: vec2f = source+spin(vec2f((0.306+0.174*uniforms.approach)*(0.9+0.23*uniforms.eclipse),0.0),tilt+0.29+0.17*sin(phase));
    var planetRadius: f32 = 0.306+0.174*uniforms.approach;
    var focal: f32 = 1.6;
    var cone: f32 = orbitBlend();
    var scaleLens: f32 = rigFov()*focal/sqrt(focal*focal-cone*cone*planetRadius*planetRadius);
    var forward: vec3f = orbitalVector(vec3f(0.0,0.0,-1.0));
    var film: vec3f = orbitalVector(vec3f(uv*scaleLens,0.0));
    var focalPoint: vec3f = orbitEye(focal)+forward*focal+film;
    var eye: vec3f = orbitEye(focal);
    var aim: vec3f = forward;
    if (dot(eye,eye)>0.0001) { aim = normalize(-eye); }
    var way: vec3f = mix(aim,forward+film/focal,cone);
    var worldRay: vec3f = normalize(way);
    var bodyRay: vec3f = frameVector(worldRay,tilt);
    var planePoint: vec3f = frameVector(focalPoint-vec3f(source,0.0),tilt);
    var spread: f32 = cone/(focal*max(0.0001,length(way)));
    var startT: f32 = -1.0/max(0.0001,spread);
    var stopT: f32 = 10000.0;
    if (rigChanged()) {
        stopT = textureLoad(planetTex,vec2i(pixel),0).a;
        var sunView: vec3f = toFilm(vec3f(sun,-focal));
        sun = sunView.xy*(focal/max(0.001,-sunView.z));
        px *= scaleLens;
    }
    var toSun: vec2f = sun-uv*rigFov();
    var lightDir: vec2f = toSun/max(length(toSun),0.001);
    var plane: vec2f = spin(uv-source,-tilt);
    var relayPos: vec2f = vec2f(0.42*cos(phase+0.7),-0.235+0.05*sin(2.0*phase));
    var radius: f32 = 0.054+0.036*uniforms.approach;
    if (rigChanged()) {
        var front: vec3f = frameVector(forward,tilt);
        var relayScale: f32 = (1.0-cone*0.523/focal)*scaleLens/rigFov();
        var pivot: vec2f = spin(source,-tilt);
        var fromRelay: vec3f = planePoint-vec3f((relayPos+pivot)*relayScale-pivot,0.523);
        radius *= relayScale;
        var relayT: f32 = -dot(front,fromRelay)/dot(front,bodyRay);
        if (relayT>startT && relayT<stopT) {
            var delta: vec3f = fromRelay+relayT*bodyRay;
            var horizontal: vec2f = spin(vec2f(1.0,0.0),tilt);
            var axis: vec3f = frameVector(orbitalVector(vec3f(horizontal,0.0)),tilt);
            var at: vec2f = vec2f(dot(delta,axis),dot(delta,cross(axis,front)));
            color = relay(color,at/radius,phase,px*max(0.01,1.0+spread*relayT)/radius,spin(lightDir,-tilt));
        }
    } else {
        color = relay(color,(plane-relayPos)/radius,phase,px/radius,spin(lightDir,-tilt));
    }
    var volume: vec3f = smoothstep(vec3f(0.32),vec3f(0.78),abs(bodyRay));
    volume /= max(0.001,volume.x+volume.y+volume.z);
    var light: vec3f = orbitalVector(vec3f(lightDir,0.0));
    var centerUV: vec2f = spin(source,-tilt);
    var lightInPlane: vec2f = light.xy;
    if (rigChanged()) { lightInPlane = light.xy/max(0.001,length(light.xy)); }
    var lensRatio: f32 = scaleLens/rigFov();
    // The sheets of ice stand across each axis that the ray runs with. One call sweeps
    // them. Direct3D would write out a loop whose length it knows.
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<3; i++) {
        var share: f32 = volume.z;
        var glance: vec2f = lightInPlane;
        var place: vec3f = planePoint;
        var along: vec3f = bodyRay;
        if (i==1) {
            share = volume.x;
            glance = light.zy/max(0.001,length(light.zy));
            place = planePoint.zyx;
            along = bodyRay.zyx;
        }
        if (i==2) {
            share = volume.y;
            glance = light.xz/max(0.001,length(light.xz));
            place = planePoint.xzy;
            along = bodyRay.xzy;
        }
        if (share<=0.0) { continue; }
        color = sweepIce(color,plane,glance,px,phase,cycle,place,along,startT,stopT,spread,share,centerUV,lensRatio,cone);
    }
    // The eye can see the ice and relay through a short cloud chord.
    if (rigChanged() && stopT>=8192.0) {
        color = mix(color,textureLoad(planetTex,vec2i(pixel),0).rgb,clamp(stopT/8192.0-1.0,0.0,1.0));
    }
    return vec4f(color,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
