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
@group(0) @binding(2) var lakeTex: texture_2d<f32>;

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

fn pineCrown(nx: f32, lateral: f32, ny: f32, height: f32, stepX: f32, idx: f32, k: f32, seed: f32, ph: f32, aa: f32, side: f32, sway: f32) -> vec4f {
    var frostTint: vec3f = mix(vec3f(0.115, 0.22, 0.34), vec3f(0.18, 0.44, 0.48), 0.32 * uniforms.power);
    var moonSnow: vec3f = vec3f(0.56, 0.76, 0.92);
    var limb: vec2f = vec2f(nx, ny);
    var twig: vec3f = field(limb * vec2f(1.41, 3.24) + vec2f(seed, k)).rgb;
    var spray: vec3f = field(limb * vec2f(3.16, 6.87) + vec2f(k, seed)).rgb;
    var taper: f32 = max(0.008, 1.0 - ny);
    var outwards: f32 = lateral / (0.111 + taper);
    var heightPx: f32 = aa / max(height, aa);
    var filterWidth: f32 = aa / stepX;
    var sidePhase: f32 = smoothstep(-0.032, 0.032, nx);
    var order: f32 = 11.4 + 4.4 * seed;
    var bend: f32 = (3.85 - 2.56 * outwards) * outwards;
    var along: f32 = ny * order + 0.24 * sidePhase + 1.02 * (twig.r - 0.5) + bend * (0.72 + 0.42 * seed);
    along += 0.9 * (spray.r - 0.5) + 0.077 * uniforms.wind * sin(ph * 2.0 + ny * 12.0) * outwards;
    var row: f32 = floor(along);
    var tuft: f32 = hashCell(vec2i(vec2f(row + 1.0, idx + 91.0 + 28.0 * k)));
    var angle: f32 = fract(along) - 0.48;
    var plume: f32 = 1.0 - smoothstep(0.04, 0.51, abs(angle));
    var fringe: f32 = 0.33 * (spray.r - 0.48) + 0.094 * (twig.r - 0.46);
    var reach: f32 = 0.114 + 0.098 * tuft + 0.214 * plume + fringe;
    var outer: f32 = (reach + 0.064 * spray.b) * taper;
    outer = min(outer, 0.47 - abs(sway));
    var crown: f32 = smoothstep(-filterWidth, filterWidth, outer - lateral);
    var lower: f32 = smoothstep(0.034, 0.079, ny + 0.023 * twig.r);
    var spine: f32 = 1.0 - smoothstep(-filterWidth, filterWidth, lateral - 0.022 * taper - 0.003);
    var cover: f32 = max(crown * lower, spine) * (1.0 - smoothstep(1.0 - heightPx * 1.4, 1.0, ny));

    // Lush dark pine-needle base + thick tufted moonlit snow pillow resting on upper face of each drooping bough
    var boughTop: f32 = smoothstep(-0.04, 0.24, angle) * (1.0 - smoothstep(0.28, 0.47, angle));
    var snowPillow: f32 = boughTop * smoothstep(0.22, 0.58, 0.52 * spray.r + 0.48 * twig.r + 0.12 * ny);
    var towards: f32 = smoothstep(-0.18, 0.14, -nx * sign(side));
    var rim: f32 = exp(-28.0 * abs(lateral - outer)) * (0.45 + 0.55 * towards) * lower;
    var pineCol: vec3f = vec3f(0.008, 0.028, 0.034) * (0.65 + 0.65 * spray.g);
    var snowBough: vec3f = mix(frostTint * 1.15, moonSnow, 0.35 + 0.55 * towards);
    var snowAmt: f32 = clamp(snowPillow * (0.72 + 0.48 * towards) + rim * (0.28 + 0.42 * plume), 0.0, 1.0);
    var tree: vec3f = mix(pineCol, snowBough, snowAmt * (0.45 + 0.35 * twig.r) / (1.0 + 0.22 * k));
    return vec4f(tree,cover);
}

fn crystal(delta: vec2f, jitter: vec2f, z: f32, seed: f32, ph: f32, dist: f32, aa: f32) -> f32 {
    var size: f32 = 0.0012*(0.3+2.7*jitter.y)/z;
    var blur: f32 = 0.005*abs(1.0/z-1.0/(0.63+uniforms.focus*8.0));
    var r2: f32 = size*size+blur*blur+aa*aa*0.48;
    var energy: f32 = exp(-dot(delta,delta)/r2)*size*size/r2;
    // Resolve a faceted ice crystal only when it spans several pixels
    // near the focus plane. Out-of-focus flakes keep their soft halo.
    if (z<1.24 && size>2.1*aa && energy>0.0002) {
        var angle: f32 = ph*(1.0+floor(2.9*jitter.x))+42.0*seed;
        var axis: vec2f = vec2f(cos(angle),sin(angle));
        var local: vec2f = abs(vec2f(dot(delta,axis),dot(delta,vec2f(-axis.y,axis.x))));
        var spoke: f32 = min(local.y,abs(0.8660254*local.x-0.5*local.y));
        var line: f32 = 1.0-smoothstep(0.0,aa+0.45*blur+0.12*size,spoke);
        var weight: f32 = smoothstep(2.1,3.8,size/aa)*(1.0-smoothstep(0.31,1.13,blur/size));
        energy *= 1.0+weight*(1.91*line-0.54);
    }
    energy *= 0.75+0.24*sin(3.0*ph+seed*400.0);
    energy *= smoothstep(0.0,0.02,0.164*uniforms.snow-seed)*smoothstep(0.0,0.7,dist-z);
    return energy;
}

fn authoredDrift(pixel: vec2f) -> vec4f {
    var p: vec2f = projectView(pixel);
    var sensor: vec2f = p;
    var scene: vec4f = textureLoad(lakeTex,vec2i(pixel),0);
    var col: vec3f = scene.rgb;
    var dist: f32 = scene.a;
    var ph: f32 = phaseAngle();
    var aa: f32 = max(1.0,1.03*uniforms.resolution.y/uniforms.resolution.x)/uniforms.resolution.y;
    // Track the near banks independently of the palace and the far ridges.
    for (var j: i32 = 0; j<3; j++) {
        var k: f32 = f32(j);
        p = rigAtDepth(sensor,3.67-1.02*k);
        if (p.y>4.0) { continue; }
        var side: f32 = abs(p.x+(uniforms.travel-0.5)*(0.31+0.19*k));
        var ground: f32 = -0.29-0.092*k+0.426*smoothstep(0.218+0.11*k,0.962,side);
        var stepX: f32 = 0.104+0.09*k;
        var pan: f32 = (uniforms.travel-0.5)*(0.31+0.19*k);
        var x: f32 = (p.x+pan)/stepX+1.65+0.9*k;
        var idx: f32 = floor(x);
        var seed: f32 = hashCell(vec2i(vec2f(idx+75.0,k+9.0)));
        if (side<0.15 && p.y>-0.20) { continue; }
        var rough: f32 = field(vec2f((p.x+pan)*1.12,0.6+k*0.32)).r;
        var bank: f32 = ground+0.024*sin(13.0*sqrt(side*side+0.0004)+3.0*k)+0.056*(rough-0.5);
        var baseX: f32 = (idx+0.5-1.65-0.9*k)*stepX-pan;
        var width: f32 = abs(baseX+pan);
        var height: f32 = (0.21+0.333*seed+0.087*k)*smoothstep(0.359+0.088*k,0.94,width);
        var rootLine: f32 = -0.29-0.092*k+0.426*smoothstep(0.218+0.11*k,0.962,width);
        rootLine += 0.024*sin(13.0*sqrt(width*width+0.0004)+3.0*k);
        rootLine += 0.056*(field(vec2f((baseX+pan)*1.12,0.6+k*0.32)).r-0.5);
        if (width<0.48+0.11*k || rootLine< -0.32) { height = 0.0; }
        var ny: f32 = (p.y-rootLine)/max(0.002,height);
        // Skip stunted crowns whose stacked branches collapse into horizontal dashes.
        if ((ny>1.0 || ny<0.0 || height<0.6*stepX) && p.y>bank) { continue; }
        // Work in bending branch coordinates. The bark, spray and cornices
        // ride with their bough, rather than scrolling with the camera.
        var nx: f32 = fract(x)-0.5;
        nx += 0.042*uniforms.wind*sin(13.0*seed+ph)*clamp(ny,0.0,1.0);
        var cover: f32 = 1.0;
        var tree: vec3f = vec3f(0.001,0.005,0.016);

        var moonSnow: vec3f = vec3f(0.56, 0.76, 0.92);
        if (p.y < bank) {
            // Craggy Arctic granite boulders blanketed in crisp moonlit snowdrifts with icy ledge rims
            var surface: vec2f = vec2f((p.x + pan) * 1.65, p.y * 3.1) + vec2f(k * 0.43, 0.17);
            var hummock: vec3f = field(surface).rgb;
            var powder: vec3f = field(surface * 4.5).rgb;
            var crag: f32 = field(surface * 9.2 + vec2f(0.31, 0.71)).r;
            var edge: f32 = bank - p.y;
            var rockFace: f32 = smoothstep(0.015, 0.092, edge) * smoothstep(0.23, 0.56, hummock.g + 0.68 * (crag - 0.5));
            var snowDrift: f32 = exp(-21.0 * edge) * (0.34 + 0.87 * powder.x) + (1.0 - rockFace) * smoothstep(0.32, 0.64, hummock.r + 0.18 * powder.r);
            snowDrift = clamp(snowDrift, 0.0, 1.0);
            var rim: f32 = exp(-140.0 * edge);
            // Subtle vertical icicle teeth clinging beneath rocky bank overhangs
            var icicleTooth: f32 = smoothstep(0.58, 0.88, field(vec2f((p.x + pan) * 34.0 + k * 5.0, 0.19)).r);
            var icicle: f32 = exp(-42.0 * abs(edge - 0.022)) * icicleTooth * smoothstep(0.45, 0.78, hummock.g);
            var granite: vec3f = vec3f(0.016, 0.032, 0.056) * (0.55 + 0.85 * crag);
            var lit: f32 = smoothstep(0.05,0.96,0.56+0.36*clamp((-p.x-pan)*3.2,-1.0,1.0)+0.46*(hummock.g-0.5)-3.7*edge);
            var snowCol: vec3f = mix(vec3f(0.045,0.11,0.21),moonSnow,0.09+0.8*lit+0.15*powder.r);
            tree = mix(granite, snowCol, snowDrift) / (1.0 + 0.24 * k);
            var stripes: f32 = field(vec2f((p.x+pan)*2.39+0.6*hummock.r,p.y*10.2+0.52*hummock.g)).r;
            tree *= 0.68+0.62*stripes;
            tree += moonSnow * (0.48 * rim + 0.38 * icicle) / (1.0 + 0.28 * k);
        } else {
            var bough: vec4f = pineCrown(nx,abs(nx),ny,height,stepX,idx,k,seed,ph,aa,baseX+pan,nx-(fract(x)-0.5));
            tree = bough.rgb;
            cover = bough.a;
        }
        col = mix(col, tree, cover);
        if (cover > 0.5) { dist = 3.67 - 1.02 * k; }
    }
    if (rigChanged() || p.y<0.046) {
        for (var i: i32 = 0; i<3; i++) {
            var k: f32 = f32(i);
            p = rigAtDepth(sensor,3.72-0.96*k);
            if (p.y>=0.046) { continue; }
            var pitch: f32 = 0.214-0.077*k;
            var bankX: f32 = p.x+(uniforms.travel-0.5)*0.31;
            var x: f32 = bankX+(uniforms.travel-0.5)*(0.016+0.009*k);
            var u: f32 = x/pitch+0.26+0.39*k;
            var id: f32 = floor(u);
            var center: f32 = (id+0.24-0.39*k)*pitch;
            var salt: f32 = hashCell(vec2i(vec2f(94.0+id,57.0+k)));
            var r: f32 = abs(center);
            var shore: f32 = smoothstep(0.37,0.56,abs(bankX));
            if (shore<=0.0 || r>0.932+0.033*k) { continue; }
            var base: f32 = -0.179-0.043*k+0.148*smoothstep(0.42,1.0,r)+0.056*(salt-0.5);
            var radius: f32 = (0.083-0.029*k)*(0.58+0.65*salt);
            var v: vec2f = vec2f((fract(u)-0.5)*2.61,(p.y-base)/radius);
            if (abs(v.y)>1.16) { continue; }
            var stone: vec4f = graniteBlock(v,salt,aa/radius);
            var blend: f32 = smoothstep(-0.86,-0.38,v.y)*(1.0-smoothstep(0.59,0.98,v.y));
            var cover: f32 = stone.a*shore*blend*smoothstep(0.03,0.14,base+0.15-p.y);
            col = mix(col,stone.rgb,cover);
            if (cover>0.5) { dist = 3.72-0.96*k; }
        }
    }
    // Independent snow planes. Wrap stable identities by one storm period.
    if (uniforms.snow>0.0) {
        for (var j: i32 = 0; j<13; j++) {
            var k: f32 = f32(j);
            var z: f32 = 0.41+0.089*k*k;
            if (z>=dist) { continue; }
            p = rigAtDepth(sensor,z);
            if (p.y>4.0) { continue; }
            var pitch: f32 = 0.109+0.067*sin(k*2.41)*0.65+0.015*k;
            var sweep: f32 = 8.0*fract(uniforms.time);
            var q: vec2f = (p*z+vec2f(0.56*uniforms.travel,uniforms.altitude*0.08))/pitch;
            q += vec2f(-sweep-0.86*uniforms.wind+0.26*sin(4.1*p.y+ph+k),2.0*sweep+0.25*cos(ph-1.7*k));
            var id: vec2f = floor(q);
            var cycle: f32 = floor(id.y/16.0);
            id.x += 8.0*cycle;
            id.y -= 16.0*cycle;
            id.y += 99.0*k;
            var seed: f32 = hashCell(vec2i(id));
            if (seed>0.164*uniforms.snow) { continue; }
            var jitter: vec2f = vec2f(hashCell(vec2i(id+vec2f(14.0))),hashCell(vec2i(id+vec2f(83.0))));
            var delta: vec2f = (fract(q)-vec2f(0.18)-0.64*jitter)*pitch/z;
            var energy: f32 = crystal(delta,jitter,z,seed,ph,dist,aa);
            col += vec3f(0.81,1.15,1.41)*energy;
        }
    }
    return vec4f(col,dist);
}

// Follow the fjord around its two shoulders and the sheltered rear cove.
// The banks dip below the water again before the citadel's reef.
fn bankHeight(p: vec2f) -> f32 {
    var reach: f32 = abs(p.x)-1.36-0.204*abs(p.y-0.84);
    reach += 0.16*sin(1.62*p.y+0.34*p.x)+0.071*sin(2.83*p.y-0.57*p.x);
    var recess: f32 = -p.y-4.29+0.54*sin(p.x*1.32);
    var coast: f32 = min(10.91-length(p),max(reach,recess));
    if (coast< -0.68) { return -0.18; }
    var rough: vec3f = field(0.129*p+vec2f(0.17,0.45)).rgb-vec3f(0.5);
    coast += 0.33*rough.r+0.13*rough.b;
    var shelf: f32 = smoothstep(-0.40,0.36,coast);
    var mound: f32 = smoothstep(0.0,2.43,coast);
    var inland: f32 = smoothstep(3.61,6.73,length(p));
    var cap: f32 = 0.088+inland*0.54;
    return -0.18+shelf*(0.316+0.093*rough.g)+mound*(cap+inland*(0.147*rough.r+0.083*rough.b));
}

// Keep the granite, snow and hanging icicles fixed to the slope.
fn bankLight(p: vec3f) -> vec3f {
    var edge: vec2f = vec2f(0.019,0.0);
    var n: vec3f = normalize(vec3f(bankHeight(p.xz-edge)-bankHeight(p.xz+edge),0.038,
                            bankHeight(p.xz-edge.yx)-bankHeight(p.xz+edge.yx)));
    var surface: vec2f = p.xz*vec2f(0.51,0.86)+vec2f(0.71,1.16)*p.y;
    var hummock: vec3f = field(surface).rgb;
    var powder: vec3f = field(surface*4.5).rgb;
    var crag: f32 = field(surface*9.2+vec2f(0.31,0.71)).r;
    var face: f32 = smoothstep(0.03,0.37,1.0-n.y+0.39*(crag-0.5));
    var rim: f32 = exp(-58.0*abs(p.y-0.092));
    var icicle: f32 = exp(-43.0*abs(p.y-0.055))*smoothstep(0.58,0.88,powder.g);
    var ridge: f32 = smoothstep(0.016,0.16,p.y+0.092*(powder.b-0.5));
    var drift: f32 = (1.0-face)*smoothstep(0.18,0.54,hummock.r+0.18*powder.r);
    var granite: vec3f = vec3f(0.016,0.032,0.056)*(0.55+0.85*crag);
    var lit: f32 = smoothstep(0.08,0.98,dot(n,vec3f(0.56,0.43,0.41))+0.49*(hummock.g-0.5));
    var moonSnow: vec3f = vec3f(0.56,0.76,0.92);
    var coat: vec3f = mix(vec3f(0.045,0.11,0.21),moonSnow,0.08+0.61*lit+0.15*powder.r);
    var stripes: f32 = field(vec2f(surface.x*2.39+0.6*hummock.r,p.y*10.2+0.52*hummock.g)).r;
    var rock: vec3f = mix(granite,coat,drift*(0.28+0.72*ridge))*(0.68+0.62*stripes);
    return rock+moonSnow*(0.18*rim+0.33*icicle)*(0.24+0.76*face);
}

fn shoreBoulder(eye: vec3f, ray: vec3f, center: vec3f, seed: f32, aa: f32, scene: vec4f) -> vec4f {
    var radius: f32 = 0.081+0.166*seed;
    var size: vec3f = radius*vec3f(1.0,0.56+0.47*seed,0.81);
    var p: vec3f = (eye-center)/size;
    var d: vec3f = ray/size;
    var t: f32 = -dot(p,d)/dot(d,d);
    var closest: vec3f = p+t*d;
    var chord: f32 = (1.0-dot(closest,closest))/dot(d,d);
    if (chord<=0.0) { return scene; }
    var hit: f32 = t-sqrt(chord);
    if (hit<=0.0) { hit = t+sqrt(chord); }
    if (hit<=0.0 || hit>=scene.a) { return scene; }
    var q: vec3f = p+hit*d;
    var face: vec2f = 0.79*q.xy+vec2f(0.36,0.21)*q.z;
    var stone: vec4f = graniteBlock(face,seed,aa*hit/radius);
    var rim: f32 = smoothstep(0.0,0.42,q.y);
    var base: vec3f = mix(vec3f(0.019,0.033,0.053),vec3f(0.31,0.46,0.58),rim);
    var granite: vec3f = mix(base,stone.rgb,stone.a);
    var light: f32 = 0.64+0.47*max(0.0,dot(q,vec3f(0.51,0.74,-0.41)));
    return vec4f(granite*light,hit);
}

// Trace a bent conifer through a single horizontal cell. Successive
// radial samples resolve gaps between neighboring snow-covered boughs.
fn shorePine(eye: vec3f, ray: vec3f, root: vec3f, width: f32, height: f32, key: vec2f, seed: f32, span: vec2f, ph: f32, aa: f32, scene: vec4f) -> vec4f {
    var start: f32 = span.x;
    var stop: f32 = min(scene.a,span.y);
    if (abs(ray.y)>0.000001) {
        var toe: f32 = (root.y-eye.y)/ray.y;
        var tip: f32 = (root.y+height-eye.y)/ray.y;
        start = max(start,min(toe,tip));
        stop = min(stop,max(toe,tip));
    } else if (eye.y<root.y || eye.y>root.y+height) { return scene; }
    if (stop<=start) { return scene; }
    var lean: f32 = 0.042*uniforms.wind*sin(13.0*seed+ph);
    var u: vec3f = (eye-root)/vec3f(width,height,width);
    var v: vec3f = ray/vec3f(width,height,width);
    u.x += lean*u.y;
    v.x += lean*v.y;
    var middle: f32 = clamp(-dot(u.xz,v.xz)/max(0.0000001,dot(v.xz,v.xz)),start,stop);
    var core: vec3f = u+middle*v;
    if (dot(core.xz,core.xz)>0.25) { return scene; }
    var best: vec4f = scene;
    var opacity: f32 = 0.0;
    for (var j: i32 = 0; j<13; j++) {
        var t: f32 = mix(start,stop,(f32(j)+0.5)/12.0);
        if (j==12) { t = middle; }
        var local: vec3f = u+t*v;
        var ny: f32 = clamp(local.y,0.0,1.0);
        var radial: f32 = length(local.xz);
        var footprint: f32 = aa*t;
        if (radial>min(0.49,0.65*(1.0-ny)+0.008)+footprint/width) { continue; }
        var branch: vec4f = pineCrown(local.x,radial,ny,height,width,key.x,2.0*fract(0.31*key.y),seed,ph,footprint,root.x,lean*ny);
        if (branch.a>opacity) {
            var light: f32 = 0.84+0.31*local.x-0.56*local.z;
            best = vec4f(branch.rgb*light,t);
            opacity = branch.a;
            if (opacity>0.985) { break; }
        }
    }
    best = vec4f(mix(scene.rgb,best.rgb,opacity),best.a);
    if (opacity<0.5) { best.a = scene.a; }
    return best;
}

// Traverse the shoreline grid from front to back, clipping to the lake
// depth and to the volume enclosing the submerged edges of the banks.
fn shore(cameraPos: vec3f, ray: vec3f, ph: f32, aa: f32, scene: vec4f) -> vec4f {
    var eye: vec3f = cameraPos+vec3f((uniforms.travel-0.5)*1.16,0.0,0.0);
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    var lower: vec3f = (vec3f(-12.0,-0.22,-12.0)-eye)*inv;
    var upper: vec3f = (vec3f(12.0,3.61,12.0)-eye)*inv;
    var entry: vec3f = min(lower,upper);
    var leave: vec3f = max(lower,upper);
    var start: f32 = max(max(entry.x,entry.y),max(0.005,entry.z));
    var stop: f32 = min(min(leave.x,leave.y),min(scene.a,leave.z));
    if (start>=stop) { return scene; }
    var width: f32 = 0.584;
    var initial: vec3f = eye+start*ray;
    var grid: vec2f = initial.xz/width;
    var cell: vec2f = floor(grid);
    var direction: vec2f = 2.0*step(vec2f(0.0),ray.xz)-vec2f(1.0);
    var stride: vec2f = width*abs(inv.xz);
    var nextT: vec2f = vec2f(start)+(vec2f(0.5)+direction*(vec2f(0.5)-fract(grid)))*stride;
    var previous: f32 = initial.y-bankHeight(initial.xz);
    var surface: vec4f = scene;
    for (var n: i32 = 0; n<86; n++) {
        var crossing: f32 = min(nextT.x,nextT.y);
        var endT: f32 = min(stop,crossing);
        var last: vec3f = eye+endT*ray;
        if (min(last.y,eye.y+start*ray.y)<1.04) {
            var lo: f32 = start;
            for (var s: i32 = 1; s<=3; s++) {
                var hi: f32 = mix(start,endT,f32(s)/3.0);
                var p: vec3f = eye+hi*ray;
                var gap: f32 = p.y-bankHeight(p.xz);
                if ((previous>=0.0)!=(gap>=0.0)) {
                    for (var m: i32 = 0; m<7; m++) {
                        var mid: f32 = 0.5*(lo+hi);
                        var q: vec3f = eye+mid*ray;
                        if ((q.y>=bankHeight(q.xz))==(previous>=0.0)) { lo = mid; }
                        else { hi = mid; }
                    }
                    surface = vec4f(bankLight(eye+hi*ray),hi);
                    break;
                }
                previous = gap;
                lo = hi;
            }
        } else { previous = 1.0; }
        var key: vec2f = cell+vec2f(75.0,9.0);
        var seed: f32 = hashCell(vec2i(key));
        var jitter: vec2f = vec2f(hashCell(vec2i(key+vec2f(35.0,19.0))),hashCell(vec2i(key+vec2f(71.0,24.0))));
        var anchor: vec2f = (cell+vec2f(0.5)+0.14*(jitter-vec2f(0.5)))*width;
        var ground: f32 = bankHeight(anchor);
        var radial: f32 = length(anchor);
        var root: vec3f = vec3f(anchor.x,ground,anchor.y);
        var growth: f32 = smoothstep(0.046,0.19,ground)*smoothstep(3.71,5.39,radial);
        var height: f32 = (1.11+1.31*seed)*growth;
        if (height>0.32 && jitter.y>0.13) {
            surface = shorePine(eye,ray,root,0.84*width,height,cell,seed,vec2f(start,endT),ph,aa,surface);
        } else if (ground> -0.151 && ground<0.212 && jitter.x>0.31) {
            surface = shoreBoulder(eye,ray,root,seed,aa,surface);
        }
        if (surface.a<=endT || endT>=stop) { break; }
        var advance: vec2f = step(nextT,vec2f(crossing));
        cell += advance*direction;
        nextT += advance*stride;
        start = endT;
    }
    return surface;
}

// Follow the falling, wind-driven lattice in world space. Advancing
// a full storm period moves the lattice an integer number of cells.
fn blizzard(eye: vec3f, ray: vec3f, dist: f32, ph: f32, aa: f32) -> vec3f {
    var pitch: f32 = 0.223;
    var sweep: f32 = 8.0*fract(uniforms.time);
    var offset: vec3f = vec3f(-sweep-0.86*uniforms.wind+0.26*sin(ph),2.0*sweep+0.25*cos(ph),0.23*sin(2.0*ph));
    var grid: vec3f = (eye+vec3f(0.56*uniforms.travel,0.08*uniforms.altitude,0.0))/pitch+offset;
    var cell: vec3f = floor(grid);
    var direction: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    var stride: vec3f = vec3f(pitch)/max(abs(ray),vec3f(0.0000001));
    var nextT: vec3f = (vec3f(0.5)+direction*(vec3f(0.5)-fract(grid)))*stride;
    var pole: vec3f = vec3f(0.0,1.0,0.0);
    if (abs(ray.y)>0.99999) { pole = vec3f(0.0,0.0,1.0); }
    var axis: vec3f = normalize(cross(ray,pole));
    var up: vec3f = cross(axis,ray);
    var limit: f32 = min(dist,13.51);
    var light: f32 = 0.0;
    for (var i: i32 = 0; i<110; i++) {
        var cycle: f32 = floor(cell.y/16.0);
        var id: vec2f = cell.xy+cycle*vec2f(8.0,-16.0)+cell.z*vec2f(23.0,99.0);
        var seed: f32 = hashCell(vec2i(id));
        if (seed<0.164*uniforms.snow) {
            var jitter: vec2f = vec2f(hashCell(vec2i(id+vec2f(14.0))),hashCell(vec2i(id+vec2f(83.0))));
            var flake: vec3f = vec3f(jitter,hashCell(vec2i(id+vec2f(31.0,54.0))));
            var flutter: vec3f = vec3f(sin(2.0*ph+73.0*seed),cos(ph+49.0*seed),sin(ph+31.0*seed));
            var rel: vec3f = (cell-grid+vec3f(0.24)+0.52*flake+0.053*flutter)*pitch;
            var t: f32 = dot(ray,rel);
            if (t>0.083 && t<limit) {
                var delta: vec2f = vec2f(dot(rel,axis),dot(rel,up));
                var fall: f32 = smoothstep(0.083,0.38,t)*(1.0-smoothstep(9.0,13.51,t));
                fall *= 1.0-smoothstep(0.026,0.041,length(delta));
                light += fall*crystal(delta/t,jitter,t,seed,ph,dist,aa);
            }
        }
        var crossing: f32 = min(nextT.x,min(nextT.y,nextT.z));
        if (crossing>=limit) { break; }
        var advance: vec3f = step(nextT,vec3f(crossing));
        cell += advance*direction;
        nextT += advance*stride;
    }
    return vec3f(0.81,1.15,1.41)*light;
}

fn draw(pixel: vec2f) -> vec4f {
    if (!rigChanged()) { return authoredDrift(pixel); }
    var sensor: vec2f = projectView(pixel);
    var eye: vec3f = rigEye();
    var rawRay: vec3f = rigRay(sensor);
    var ray: vec3f = normalize(rawRay);
    var ph: f32 = phaseAngle();
    var aa: f32 = max(1.0,1.03*uniforms.resolution.y/uniforms.resolution.x)*rigFov()/(uniforms.resolution.y*length(rawRay));
    var scene: vec4f = textureLoad(lakeTex,vec2i(pixel),0);
    // Clip the bank, boulders and falling snow to the physical
    // water plane even as the original lens depth blends away.
    if (ray.y<0.0) { scene.a = min(scene.a,max(0.0,eye.y)/max(0.00001,-ray.y)); }
    var view: vec4f = shore(eye,ray,ph,aa,scene);
    if (uniforms.snow>0.0) {
        view = vec4f(view.rgb+blizzard(eye,ray,view.a,ph,aa),view.a);
    }
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    tilt = max(tilt,length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0)));
    var changed: f32 = smoothstep(0.0,0.31,max(max(tilt,length(eye)),abs(rigFov()-1.0)));
    if (changed<1.0) { return mix(authoredDrift(pixel),view,changed); }
    return view;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
