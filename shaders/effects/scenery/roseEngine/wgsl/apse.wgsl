// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    palette: f32,
    light: f32,
    inclination: f32,
    precession: f32,
    corona: f32,
    incense: f32,
    polish: f32,
    dust: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn rnd(j: f32) -> f32 {
    return hashCell(vec2i(vec2f(j,87.0)));
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(p: vec2f) -> f32 {
    var q: vec2f = p;
    var a: f32 = 0.52;
    var h: f32 = 0.0;
    for (var i: i32 = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2f(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2f(3.75);
        a *= 0.5;
    }
    return h;
}

fn sq(x: f32) -> f32 {
    return x*x;
}

fn unit(a: f32) -> vec2f {
    return vec2f(cos(a),sin(a));
}

fn sector(a: f32, n: f32) -> f32 {
    return (fract(a*n*0.159154943+0.5)-0.5)*(6.2831853/n);
}

fn ink(d: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(-aa,aa,d);
}

fn glow(r: f32, s: f32) -> f32 {
    return 1.0/(1.0+sq(r/s));
}

fn angleOf(p: vec2f) -> f32 {
    if (abs(p.x)<0.0000001) { return 1.570796327*(step(0.0,p.y)-step(p.y,0.0)); }
    return atan2(p.y,p.x);
}

fn scaleView() -> f32 {
    return max(1.0/uniforms.resolution.y,1.12/uniforms.resolution.x);
}

fn view(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*scaleView();
}

// The rose window is on the far wall. Turn the camera up slightly
// so the verticals converge as the eye moves down the aisle.
@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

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

fn roseView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    return vec3f(0.35*(uniforms.travel-0.5),-0.087+0.134*(uniforms.altitude-0.5),1.0-0.96/(0.82+0.31*uniforms.approach));
}

fn pitch() -> vec2f {
    return unit(0.096+0.014*(uniforms.altitude-0.5));
}


// The two ends of the nave share the same bay spacing and glazing.
// Keep the wall and its reflection in one longitudinal frame.
fn aisleRay(pixel: vec2f) -> vec3f {
    var s: vec2f = view(pixel)*rigFov();
    var cs: vec2f = pitch();
    var axis: vec3f = vec3f(s.x,cs.x*s.y+0.96*cs.y,0.96*cs.x-cs.y*s.y);
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn eyePoint(pixel: vec2f) -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),0.16);
    // Keep the dolly clear of the piers and the suspended instrument.
    var crossAisle: f32 = max(abs(eye.x)-0.18,0.0);
    eye.x = sign(eye.x)*(min(abs(eye.x),0.18)+crossAisle/(1.0+8.31*crossAisle));
    var lift: f32 = max(eye.y-0.23,0.0);
    eye.y = max(-0.171,min(0.23,eye.y)+lift/(1.0+4.61*lift));
    var pushZ: f32 = max(abs(eye.z)-0.56,0.0);
    eye.z = sign(eye.z)*(min(abs(eye.z),0.56)+pushZ/(1.0+3.38*pushZ));
    if (aisleRay(pixel).z<0.0) { eye.z = -eye.z; }
    return eye;
}

fn nave(pixel: vec2f) -> vec2f {
    if (rigChanged()) {
        var axis: vec3f = aisleRay(pixel);
        var origin: vec3f = eyePoint(pixel);
        return origin.xy+axis.xy*((1.0-origin.z)/max(0.001,abs(axis.z)));
    }
    var s: vec2f = view(pixel);
    var cs: vec2f = pitch();
    var eye: vec3f = eyePoint(pixel);
    var ray: vec2f = vec2f(s.x,cs.x*s.y+0.96*cs.y)/max(0.08,0.96*cs.x-cs.y*s.y);
    return eye.xy+ray*(1.0-eye.z);
}
fn centre() -> vec2f {
    return vec2f(0.0,0.103);
}

fn spin(p: vec2f, a: f32) -> vec2f {
    var cs: vec2f = unit(a);
    return vec2f(dot(vec2f(cs.x,-cs.y),p),dot(cs.yx,p));
}

fn glasswork(p: vec2f, a: f32, t: f32) -> vec3f {
    var r: f32 = length(p);
    var theta: f32 = angleOf(p);
    var ray: f32 = sector(theta,16.0);
    var q: vec2f = unit(ray)*r;
    var heart: vec2f = q-vec2f(0.583,0.0);
    // A lancet is the intersection of arcs through two offset centres.
    var petal: f32 = length(vec2f(heart.x,abs(heart.y)+0.384))-0.475;
    var pearl: f32 = length(q-vec2f(0.721,0.0))-0.057;
    var spandrel: vec2f = unit(sector(theta+0.19634954,16.0))*r-vec2f(0.776,0.0);
    var cusp: f32 = length(spandrel)-0.104;
    var cinque: f32 = length(unit(sector(angleOf(spandrel),5.0))*length(spandrel)-vec2f(0.052,0.0))-0.032;
    var nail: vec2f = unit(sector(theta,48.0))*r-vec2f(0.934,0.0);
    var bead: f32 = length(nail)-0.044;
    var crown: f32 = length(q-vec2f(0.286,0.0))-0.049;
    var tracery: f32 = min(min(abs(petal),abs(cusp)),min(abs(crown),abs(bead)));
    tracery = min(tracery,min(abs(pearl),min(abs(r-0.882),abs(r-0.991))));
    var lead: f32 = min(abs(petal+0.027),abs(cusp+0.019));
    lead = min(lead,min(abs(cinque),abs(bead+0.022)));
    var panel: f32 = 19.0*r+0.29*sin(32.0*theta);
    var facet: f32 = floor(panel)+67.0*floor(theta*10.18591636+0.5);
    var shade: f32 = rnd(facet);
    var grit: f32 = noise2(p*vec2f(147.0,209.0));
    var stria: f32 = noise2(p*vec2f(63.0,36.0));
    // Cobalt pot metal, flashed ruby, pale silver stain.
    var blue: vec3f = mix(vec3f(0.012,0.064,0.43),vec3f(0.043,0.243,0.35),uniforms.palette);
    var garnet: vec3f = mix(vec3f(0.58,0.065,0.018),vec3f(0.25,0.017,0.039),uniforms.palette);
    var jewel: vec3f = blue*(0.18+0.52*shade);
    if (petal<0.0) { jewel = mix(blue,garnet,smoothstep(0.32,0.64,0.54+0.33*sin(panel*0.93)+0.15*shade)); }
    if (cusp<0.0 || bead<0.0) { jewel = blue*1.74; }
    if (pearl<0.0 || crown<0.0 || cinque<0.0) { jewel = vec3f(1.48,0.85,0.41)*(0.28+shade); }
    // The light crosses successive panes as the window turns.
    var azimuth: f32 = 8.0*theta-3.0*t+3.14*r;
    var chase: f32 = sq(sq(0.5+0.5*sin(azimuth+1.02*sin(16.0*theta+t))));
    var sun: f32 = glow(r-0.5-0.37*sin(4.0*t+8.0*theta),0.099);
    jewel *= 0.61+0.67*chase+0.48*sun;
    jewel += vec3f(0.461,0.17,0.032)*glow(r-0.71,0.118)*chase;
    var seam: f32 = min(abs(sin(panel*3.141593))*0.017,abs(sin(theta*32.0+1.570796))*0.031*r);
    jewel *= 0.18+0.82*smoothstep(0.001,0.006,min(lead,seam));
    jewel *= sq(0.36+0.73*grit+0.51*stria)*(0.29+1.13*uniforms.light+0.15*cos(24.0*r-4.0*t));
    // Small diamonds of silver stain between the lead cames.
    var shard: f32 = r*24.0+noise2(p*46.0)*0.16;
    var cutA: f32 = abs(fract(theta*7.6394373+shard*0.69)-0.5);
    var cutB: f32 = abs(fract(theta*7.6394373-shard*0.69)-0.5);
    var diamond: f32 = min(cutA,cutB);
    var leadLine: f32 = 1.0-smoothstep(0.006,0.062,diamond);
    var silver: vec3f = vec3f(1.47,1.02,0.62)*smoothstep(0.61,0.94,shade)*smoothstep(0.4,0.66,stria);
    jewel = jewel*(1.0-0.44*leadLine)+silver*(0.31+0.87*uniforms.light)+jewel.rrb*0.047;
    jewel += vec3f(1.38,0.692,0.169)*exp(-sq((r-0.247)*6.12))*(0.12+0.72*chase)*uniforms.light;
    var stone: vec3f = vec3f(0.003,0.004,0.009)+vec3f(0.13,0.102,0.09)*glow(tracery-0.009,0.002);
    return mix(jewel,stone,ink(tracery-0.009,a));
}

fn roseTracery(p: vec2f) -> f32 {
    var r: f32 = length(p);
    var theta: f32 = angleOf(p);
    var ray: f32 = sector(theta,16.0);
    var q: vec2f = unit(ray)*r;
    var heart: vec2f = q-vec2f(0.583,0.0);
    var petal: f32 = length(vec2f(heart.x,abs(heart.y)+0.384))-0.475;
    var pearl: f32 = length(q-vec2f(0.721,0.0))-0.057;
    var spandrel: vec2f = unit(sector(theta+0.19634954,16.0))*r-vec2f(0.776,0.0);
    var cusp: f32 = length(spandrel)-0.104;
    var nail: vec2f = unit(sector(theta,48.0))*r-vec2f(0.934,0.0);
    var bead: f32 = length(nail)-0.044;
    var crown: f32 = length(q-vec2f(0.286,0.0))-0.049;
    var tracery: f32 = min(min(abs(petal),abs(cusp)),min(abs(crown),abs(bead)));
    return min(tracery,min(abs(pearl),min(abs(r-0.882),abs(r-0.991))));
}

fn roseRadiance(theta: f32, t: f32) -> vec3f {
    var blue: vec3f = mix(vec3f(0.04,0.14,0.48),vec3f(0.08,0.30,0.40),uniforms.palette);
    var garnet: vec3f = mix(vec3f(0.56,0.10,0.03),vec3f(0.32,0.04,0.07),uniforms.palette);
    var chase: f32 = 0.5+0.5*sin(8.0*theta-3.0*t+0.8*sin(16.0*theta+t));
    var tint: vec3f = mix(blue,garnet,0.35+0.45*chase);
    return tint+vec3f(0.42,0.23,0.07)*(0.25+0.75*sq(chase));
}

// Recessed circular stone embrasure and beveled tracery depth around the rose glass.
fn roseEmbrasure(v: vec2f, sight: vec2f, depth: f32, a: f32, t: f32, motion: f32) -> vec3f {
    var rot: f32 = 0.072*sin(2.0*t)+0.113*uniforms.palette;
    var vGlass: vec2f = v+sight*depth;
    var rGlass: f32 = length(vGlass);
    var pGlass: vec2f = spin(vGlass/0.293,rot);
    var glassCol: vec3f = glasswork(pGlass,a*2.45,t);
    // Subtle front-plane carved stone mullion depth over recessed stained glass.
    var bevelWeight: f32 = smoothstep(0.0,0.28,motion);
    if (bevelWeight>0.0) {
        var pFront: vec2f = spin((v+sight*(0.46*depth))/0.293,rot);
        var frontRib: f32 = roseTracery(pFront);
        var frontMask: f32 = ink(frontRib-0.0085,a*2.35)*bevelWeight;
        var cheek: f32 = glow(frontRib-0.0085,0.0026);
        var ribCol: vec3f = vec3f(0.004,0.005,0.01)+vec3f(0.11,0.082,0.068)*cheek+roseRadiance(angleOf(vGlass),t)*0.075*cheek*uniforms.light;
        glassCol = mix(glassCol,ribCol,frontMask*0.86);
    }
    // Soft stone-frame occlusion at the recessed edge of the circular glass.
    var rimOcc: f32 = 1.0-0.34*motion*smoothstep(0.255,0.293,rGlass);
    glassCol *= rimOcc;
    if (rGlass<=0.293-a*1.35) { return glassCol; }
    var dVec: vec2f = sight*depth;
    var quadA: f32 = dot(dVec,dVec);
    var quadB: f32 = dot(v,dVec);
    var quadC: f32 = dot(v,v)-0.293*0.293;
    var disc: f32 = max(0.0,quadB*quadB-quadA*quadC);
    var sHit: f32 = clamp((-quadB+sqrt(disc))/max(0.0000001,quadA),0.0,1.0);
    var vHit: vec2f = v+dVec*sHit;
    var thHit: f32 = angleOf(vHit);
    var splayUV: vec2f = vec2f(thHit*0.293,sHit*0.19);
    var grain: f32 = fbm(splayUV*vec2f(52.0,66.0));
    var block: f32 = noise2(splayUV*vec2f(220.0,190.0));
    var voussoir: f32 = abs(sin(thHit*55.0));
    var ribA: f32 = glow(sHit-0.24,0.055);
    var ribB: f32 = glow(sHit-0.58,0.052);
    var ribC: f32 = glow(sHit-0.86,0.045);
    var moulding: f32 = ribA+0.85*ribB+0.65*ribC;
    var stoneBase: vec3f = vec3f(0.046,0.038,0.031)*(0.42+0.62*grain+0.28*block)*(0.58+0.42*smoothstep(0.0,0.26,voussoir));
    var nIn: vec2f = -vHit/max(0.001,length(vHit));
    var upLight: f32 = 0.55+0.45*clamp(nIn.y,-1.0,1.0);
    var spill: vec3f = roseRadiance(thHit,t)*(0.19+0.62*uniforms.light)*sq(0.22+0.78*sHit);
    var lip: f32 = glow(sHit-0.05,0.05)*0.22;
    var splayCol: vec3f = stoneBase*(0.45+0.55*upLight+0.45*moulding)*(0.38+0.72*sHit);
    splayCol += spill*(0.24+0.36*upLight+0.25*moulding);
    splayCol += vec3f(0.11,0.084,0.062)*lip*(0.4+grain)*(0.35+0.65*uniforms.light);
    return mix(glassCol,splayCol,bevelWeight*(1.0-ink(rGlass-0.293,a*1.15)));
}

fn lancetOpening(u: f32, wy: f32) -> f32 {
    var d: f32 = length(vec2f(abs(u)+0.077,max(0.0,wy-0.106)))-0.132;
    return max(d,-0.174-wy);
}

fn clerestoryOpening(u: f32, wy: f32) -> f32 {
    return max(length(vec2f(abs(u)+0.037,max(0.0,wy-0.354)))-0.077,0.266-wy);
}

fn lancetGlass(u: f32, wy: f32, texPos: vec2f, k: f32, a: f32) -> vec3f {
    var small: f32 = abs(abs(u)-0.025);
    var leaf: f32 = length(vec2f(small+0.064,max(0.0,wy-0.089)))-0.086;
    var mullion: f32 = length(vec2f(u,wy-0.159))-0.014;
    var pane: f32 = abs(sin(251.0*u)*sin(103.0*wy+cos(127.0*u)));
    var jewel: f32 = sin(33.0*wy+k+uniforms.palette*4.0+cos(157.0*u));
    var medallion: vec2f = vec2f(u,0.63*(wy+0.017));
    var rho: f32 = length(medallion);
    var clover: f32 = length(abs(medallion)-vec2f(0.017))-0.017;
    var motif: f32 = min(abs(rho-0.043),abs(clover));
    jewel = mix(jewel,0.67+0.31*cos(131.0*rho+0.99*k),ink(clover,a));
    var lancet: vec3f = mix(vec3f(0.035,0.231,0.418),vec3f(0.391,0.036,0.024),smoothstep(0.48,0.82,jewel));
    lancet *= smoothstep(0.028,0.24,pane)*(0.21+1.03*noise2(texPos*154.0))*uniforms.light;
    lancet += vec3f(0.68,0.54,0.34)*glow(abs(jewel)-0.372,0.069)*noise2(texPos*54.0);
    lancet *= 0.05+0.95*ink(min(leaf,mullion),a);
    var tint: f32 = noise2(texPos*vec2f(195.0,117.0));
    var diamond: vec2f = vec2f(u*101.0,wy*61.0);
    var lattice: vec2f = abs(fract(vec2f(diamond.x+diamond.y,diamond.x-diamond.y))-vec2f(0.5));
    var lead: f32 = min(lattice.x,lattice.y);
    var bar: f32 = min(abs(fract(wy*15.0+0.5)-0.5)*0.067,abs(u));
    var opening: f32 = ink(min(leaf,mullion),a);
    lancet = (lancet*0.66+vec3f(0.61,0.485,0.359)*sq(tint)*opening*(0.24+uniforms.light))*smoothstep(0.0,0.11,lead);
    lancet += vec3f(1.17,0.71,0.171)*glow(motif,0.0017)*(0.49+tint)*uniforms.light;
    lancet *= 0.18+0.82*smoothstep(0.0007,0.0025,bar);
    return lancet;
}

fn clerestoryGlass(u: f32, wy: f32, texPos: vec2f, a: f32, t: f32, sideBias: f32, motion: f32) -> vec3f {
    var tint: f32 = noise2(texPos*vec2f(195.0,117.0));
    var diamond: vec2f = vec2f(u*101.0,wy*61.0);
    var lattice: vec2f = abs(fract(vec2f(diamond.x+diamond.y,diamond.x-diamond.y))-vec2f(0.5));
    var lead: f32 = min(lattice.x,lattice.y);
    var rib: f32 = min(abs(u),abs(abs(u)-0.021));
    var upper: vec3f = mix(vec3f(0.162,0.218,0.296),vec3f(0.81,0.568,0.256),tint);
    upper *= (0.24+uniforms.light)*smoothstep(0.003,0.11,lead)*smoothstep(0.002,0.004,rib);
    if (motion<=0.0) { return upper; }
    // Richer Gothic clerestory tracery, quatrefoil head, and directional cathedral daylight.
    var heightF: f32 = clamp((wy-0.266)/0.155,0.0,1.0);
    var sunSide: f32 = 0.5+0.5*sideBias;
    var sunGlow: f32 = (0.78+0.42*sunSide)*(0.88+0.12*sin(t+texPos.x*4.0));
    var skyCool: vec3f = mix(vec3f(0.14,0.24,0.44),vec3f(0.12,0.32,0.41),uniforms.palette);
    var sunGold: vec3f = mix(vec3f(1.12,0.74,0.30),vec3f(0.96,0.68,0.38),uniforms.palette);
    var rubyAccent: vec3f = mix(vec3f(0.68,0.12,0.05),vec3f(0.40,0.06,0.11),uniforms.palette);
    var dOpen: f32 = clerestoryOpening(u,wy);
    var borderBand: f32 = smoothstep(0.001,0.011,abs(dOpen+0.0075));
    var headP: vec2f = vec2f(u,wy-0.369);
    var oculusR: f32 = length(headP);
    var oculusRing: f32 = abs(oculusR-0.0155);
    var qFoil: f32 = length(abs(headP)-vec2f(0.0068))-0.0072;
    var headTracery: f32 = min(oculusRing,abs(qFoil));
    var lancetHead: f32 = length(vec2f(abs(abs(u)-0.0105)+0.022,max(0.0,wy-0.332)))-0.0325;
    var transom: f32 = abs(wy-0.326);
    var bars: f32 = min(rib,min(transom,headTracery));
    var rich: vec3f = mix(sunGold,skyCool,smoothstep(0.18,0.92,heightF)*0.68+0.18*(1.0-tint));
    rich = mix(mix(skyCool*1.45,rubyAccent*1.35,0.5+0.5*sin(wy*55.0)),rich,borderBand);
    var oculusJewel: f32 = ink(oculusR-0.0155,a*1.1);
    rich = mix(rich,mix(sunGold*1.28,rubyAccent*1.4,smoothstep(0.003,0.013,oculusR)),oculusJewel*0.72);
    var spandrelCut: f32 = ink(min(lancetHead,oculusR-0.0155),a*1.15);
    var upperZone: f32 = smoothstep(0.328,0.342,wy);
    rich *= mix(1.0,0.22+0.78*spandrelCut,upperZone);
    var leadSharp: f32 = smoothstep(0.008,0.11,lead);
    var stoneBar: f32 = smoothstep(0.0016,0.0038,bars);
    rich *= (0.28+1.06*uniforms.light)*sunGlow*(0.42+0.68*tint)*leadSharp*stoneBar;
    rich += vec3f(0.95,0.68,0.31)*glow(oculusRing,0.0022)*(0.25+0.75*uniforms.light)*0.55;
    return mix(upper,rich,motion);
}

// 3D recessed stone reveal (jambs, sloped sunlit sill, pointed arch soffit) for side and flank windows.
fn windowReveal(u: f32, wy: f32, stepUV: vec2f, depth: f32, texBase: vec2f, isClerestory: f32, sideBias: f32, ashlar: f32, t: f32) -> vec4f {
    var uv1: vec2f = vec2f(u,wy)+stepUV*depth;
    var f1: f32 = select(lancetOpening(uv1.x,uv1.y),clerestoryOpening(uv1.x,uv1.y),isClerestory>0.5);
    if (f1<= -0.014) { return vec4f(0.0,0.0,0.0,f1); }
    var lo: f32 = 0.0;
    var hi: f32 = 1.0;
    for (var i: i32 = 0; i<5; i++) {
        var mid: f32 = 0.5*(lo+hi);
        var uvm: vec2f = vec2f(u,wy)+stepUV*(mid*depth);
        var fm: f32 = select(lancetOpening(uvm.x,uvm.y),clerestoryOpening(uvm.x,uvm.y),isClerestory>0.5);
        if (fm>0.0) { hi = mid; } else { lo = mid; }
    }
    var sHit: f32 = 0.5*(lo+hi);
    var uvH: vec2f = vec2f(u,wy)+stepUV*(sHit*depth);
    var eps: f32 = 0.0008;
    var fuP: f32 = select(lancetOpening(uvH.x+eps,uvH.y),clerestoryOpening(uvH.x+eps,uvH.y),isClerestory>0.5);
    var fuM: f32 = select(lancetOpening(uvH.x-eps,uvH.y),clerestoryOpening(uvH.x-eps,uvH.y),isClerestory>0.5);
    var fyP: f32 = select(lancetOpening(uvH.x,uvH.y+eps),clerestoryOpening(uvH.x,uvH.y+eps),isClerestory>0.5);
    var fyM: f32 = select(lancetOpening(uvH.x,uvH.y-eps),clerestoryOpening(uvH.x,uvH.y-eps),isClerestory>0.5);
    var nIn: vec2f = -vec2f(fuP-fuM,fyP-fyM);
    nIn /= max(0.00001,length(nIn));
    var sillFace: f32 = smoothstep(0.25,0.85,nIn.y);
    var soffitFace: f32 = smoothstep(0.2,0.85,-nIn.y);
    var jambFace: f32 = abs(nIn.x);
    var rTex: vec2f = vec2f(texBase.x+sHit*0.18,uvH.y);
    var grain: f32 = noise2(rTex*vec2f(138.0,96.0));
    var joint: f32 = abs(fract(uvH.y*21.0+0.5)-0.5);
    var chamfer: f32 = glow(sHit-0.24,0.055)+0.75*glow(sHit-0.72,0.052);
    var stone: vec3f = vec3f(0.074,0.061,0.047)*(0.38+0.58*grain)*(0.55+0.45*smoothstep(0.0,0.075,joint))*(0.65+0.35*ashlar);
    var depthLight: f32 = 0.34+0.66*sq(sHit);
    var sunFactor: f32 = 0.72+0.38*(0.5+0.5*sideBias);
    var bounce: vec3f;
    if (isClerestory>0.5) {
        var warmDay: vec3f = mix(vec3f(0.92,0.68,0.34),vec3f(0.76,0.64,0.44),uniforms.palette)*sunFactor;
        var coolSky: vec3f = mix(vec3f(0.24,0.36,0.58),vec3f(0.22,0.42,0.52),uniforms.palette);
        bounce = mix(coolSky*0.55+warmDay*0.45,warmDay*1.32,sillFace);
        bounce = mix(bounce,coolSky*0.85+warmDay*0.25,soffitFace*0.7);
    } else {
        var cobalt: vec3f = mix(vec3f(0.09,0.26,0.52),vec3f(0.11,0.36,0.45),uniforms.palette);
        var rubyGold: vec3f = mix(vec3f(0.68,0.36,0.14),vec3f(0.46,0.22,0.15),uniforms.palette);
        var shift: f32 = 0.5+0.5*sin(uvH.y*26.0+t+texBase.x*5.0);
        bounce = mix(cobalt,rubyGold,0.42+0.38*shift+0.2*sillFace)*sunFactor;
    }
    var col: vec3f = stone*(0.42+0.55*sillFace+0.24*jambFace-0.16*soffitFace+0.36*chamfer)*depthLight;
    col += bounce*(0.08+0.28*uniforms.light)*depthLight*(0.45+0.85*sillFace+0.35*jambFace+0.28*soffitFace);
    col += vec3f(0.092,0.072,0.052)*glow(sHit-0.04,0.045)*(0.35+0.65*uniforms.light)*0.42;
    return vec4f(col,f1);
}

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = nave(pixel);
    var v: vec2f = p-centre();
    var a: f32 = scaleView();
    if (rigChanged()) { a *= rigFov(); }
    var motion: f32 = roseView();
    var axis: vec3f = vec3f(0.0,0.0,1.0);
    if (motion>0.0) { axis = aisleRay(pixel); }
    var t: f32 = 6.2831853*fract(uniforms.time);
    var r: f32 = length(v);
    var theta: f32 = angleOf(v);
    var stone: f32 = fbm(p*vec2f(54.0,31.0));
    var seam: f32 = abs(fract(0.5+p.y*21.0)-0.5);
    var c: vec3f = vec3f(0.038,0.032,0.026)*(0.44+0.63*stone)*(0.37+0.63*smoothstep(0.0,0.062,seam));
    var voussoir: f32 = abs(fract(theta*10.18591636+0.5)-0.5);
    var block: f32 = noise2(p*vec2f(365.0,271.0));
    var ashlar: f32 = 0.34+0.53*stone+0.32*block;
    var voussoirFactor: f32 = 0.6+0.4*smoothstep(0.0,0.063,voussoir);
    if (motion>0.0) {
        // Transition from radial voussoirs around the rose into staggered ashlar in the upper gable.
        var highFade: f32 = motion*smoothstep(0.45,0.62,r);
        var courseRow: f32 = floor(0.5+p.y*21.0);
        var vertJoint: f32 = abs(fract(p.x*13.0+0.5*courseRow)-0.5);
        var gableBlock: f32 = 0.68+0.32*smoothstep(0.0,0.065,vertJoint);
        voussoirFactor = mix(voussoirFactor,gableBlock,highFade);
    }
    c *= ashlar*voussoirFactor;
    if (p.y< -0.099 && r>0.337) {
        var riser: f32 = abs(fract((p.y+0.174)*78.0+0.5)-0.5);
        c *= 0.66+0.74*smoothstep(0.0,0.18,riser);
        c += vec3f(0.08,0.054,0.026)*glow(riser-0.063,0.05);
    }
    var radius: f32 = length(vec2f(abs(p.x)+0.092,p.y-0.124));
    var surround: f32 = min(abs(radius-0.424),abs(radius-0.461));
    var arch: f32 = smoothstep(0.12,0.18,p.y);
    c *= 1.0-arch*0.61*glow(surround,0.016);
    c += vec3f(0.108,0.079,0.049)*arch*glow(surround-0.004,0.0023)*ashlar;
    if (motion>0.0) {
        // Recessed Gothic spandrel roundels and vault formeret wall-rib on the upper apse wall.
        var endA: f32 = a*clamp(1.0/max(0.32,abs(axis.z)),0.6,2.1);
        var flankQ: vec2f = vec2f(abs(p.x)-0.215,p.y-0.565);
        var flankR: f32 = length(flankQ);
        var flankCusp: f32 = length(abs(flankQ)-vec2f(0.022))-0.024;
        var apexR: f32 = length(vec2f(p.x,p.y-0.648));
        var apexCusp: f32 = length(abs(vec2f(p.x,p.y-0.648))-vec2f(0.017))-0.019;
        var spandrelD: f32 = min(flankR-0.054,apexR-0.044);
        var spandrelCusp: f32 = min(abs(flankCusp),abs(apexCusp));
        var spandrelRim: f32 = min(abs(flankR-0.054),abs(apexR-0.044));
        var inSpandrel: f32 = ink(spandrelD,endA*1.2)*step(abs(p.x),0.347)*smoothstep(0.45,0.49,p.y);
        c *= 1.0-0.52*motion*inSpandrel;
        c += vec3f(0.105,0.078,0.051)*ashlar*motion*(glow(spandrelRim,0.0045)+0.75*inSpandrel*glow(spandrelCusp,0.0028))*(0.45+0.55*uniforms.light);
        // Vault wall-rib (formeret) tracing the exact nave and side-aisle ceiling profile at z = +-1.
        var ax: f32 = abs(p.x);
        var vaultY: f32 = 0.741-0.158*sq(min(1.0,ax/0.384));
        if (ax>0.384) {
            var sx: f32 = abs(ax-0.4655)/0.0815;
            vaultY = 0.583+0.063*(1.0-sx*sx);
        }
        var formeret: f32 = abs(p.y-vaultY+0.012);
        c *= 1.0-0.54*motion*smoothstep(vaultY-0.045,vaultY+0.045,p.y);
        c += vec3f(0.116,0.089,0.058)*ashlar*motion*glow(formeret,0.009)*(0.38+0.62*uniforms.light);
        // Rose-glass colored grazing wash onto the carved surround and flanking apse masonry.
        var roseWash: vec3f = roseRadiance(theta,t);
        var haloWash: f32 = glow(max(0.0,r-0.293),0.14)*(1.0-smoothstep(0.30,0.62,r));
        c += roseWash*haloWash*motion*(0.045+0.13*uniforms.light)*(0.45+0.55*ashlar);
        c += roseWash*arch*glow(surround-0.003,0.006)*motion*(0.06+0.16*uniforms.light);
    }
    if (p.y< -0.104 && r>0.329) {
        var stepUV: vec2f = vec2f(abs(p.x),p.y+0.209);
        var plinth: f32 = max(stepUV.x-0.118,stepUV.y-0.021);
        var cornice: f32 = max(stepUV.x-0.124,abs(stepUV.y-0.023)-0.003);
        var panel: f32 = max(abs(stepUV.x-0.054)-0.043,abs(stepUV.y-0.0115)-0.006);
        var shade: vec3f = vec3f(0.037,0.026,0.017)*ashlar+vec3f(0.076,0.047,0.021)*glow(panel,0.00092);
        c = mix(c,shade,ink(plinth,a));
        c += vec3f(0.063,0.042,0.027)*ink(cornice,a)*ashlar;
    }
    if (r<0.293) {
        if (motion>0.0) {
            var sight: vec2f = axis.xy/max(0.24,abs(axis.z));
            var eyeEnd: vec3f = eyePoint(pixel);
            var roseA: f32 = a*mix(1.0,clamp((1.0-eyeEnd.z)/max(0.32,abs(axis.z)),0.55,1.85),motion);
            c = roseEmbrasure(v,sight,0.034*motion,roseA,t,motion);
        } else {
            c = glasswork(spin(v/0.293,0.072*sin(2.0*t)+0.113*uniforms.palette),a*2.45,t);
        }
    }
    if (r>0.291 && r<0.344) {
        var rib: f32 = min(abs(r-0.3),min(abs(r-0.315),abs(r-0.336)));
        var tile: f32 = abs(sin(theta*55.0));
        c += vec3f(0.151,0.136,0.123)*(0.24+0.85*stone)*glow(rib,0.0029)*smoothstep(0.0,0.26,tile);
        c += vec3f(0.089,0.045,0.017)*glow(abs(r-0.324),0.0031)*sq(sq(tile));
        if (motion>0.0) {
            c += roseRadiance(theta,t)*glow(rib,0.0052)*motion*(0.06+0.14*uniforms.light);
        }
    }
    c += vec3f(0.059,0.041,0.022)*glow(r-0.287,0.026)*uniforms.light;
    var x: f32 = abs(p.x);
    if (x>0.347) {
        // The side walls recede along the same depth axis as the piers.
        var eye: vec3f = eyePoint(pixel);
        var along: f32 = 0.0;
        var wall: vec2f = p;
        var stoneWall: vec2f = p;
        var bay: f32 = 0.2;
        var sideWall: f32 = 0.0;
        var wallSign: f32 = 2.0*step(0.0,p.x)-1.0;
        var zWorld: f32 = 1.0;
        var invAx: f32 = 0.0;
        var sideGrain: f32 = 0.5;
        if (x>0.547) {
            sideWall = 1.0;
            var dist: f32 = (wallSign*0.547-eye.x)/(p.x-eye.x);
            along = (1.0-dist)*(1.0-eye.z);
            wall = vec2f(along,mix(eye.y,p.y,dist));
            stoneWall = wall;
            var aScale: f32 = 0.5+0.74*dist;
            if (motion>0.0) {
                var zSign: f32 = select(1.0,-1.0,axis.z<0.0);
                var eyeRealZ: f32 = zSign*eye.z;
                var absAx: f32 = abs(axis.x);
                var tSide: f32 = (wallSign*0.547-eye.x)/(wallSign*max(0.0001,absAx));
                zWorld = clamp(eyeRealZ+axis.z*tSide,-1.0,1.0);
                var wallYDirect: f32 = clamp(eye.y+axis.y*tSide,-3.0,3.0);
                var alongFold: f32 = 1.0-abs(zWorld);
                // Fit the crossing bay [0.905, 1.0] smoothly onto [0.905, 0.9955] (= 5.5 * 0.181)
                // so the central lancet and clerestory center symmetrically at z = 0.
                var alongFit: f32 = alongFold;
                if (alongFit>0.905) {
                    alongFit = 0.905+(alongFit-0.905)*0.95263158;
                }
                along = mix(along,alongFit,motion);
                wall = vec2f(along,mix(wall.y,wallYDirect,motion));
                stoneWall = vec2f(mix(stoneWall.x,1.0-zWorld,motion),wall.y);
                var worldDist: f32 = tSide*length(axis);
                aScale = mix(aScale,clamp(0.46+0.62*worldDist,0.44,1.45),motion);
                invAx = 1.0/max(0.24,absAx);
            }
            a *= aScale;
            var grain: f32 = noise2(stoneWall*vec2f(112.0,83.0));
            sideGrain = grain;
            var joint: f32 = abs(fract(wall.y*21.0+0.5)-0.5);
            c = vec3f(0.087,0.072,0.054)*(0.36+0.56*grain)*(0.53+0.47*smoothstep(0.0,0.071,joint));
            bay = 0.181;
        } else {
            along = x-0.347;
        }
        var k: f32 = floor(along/bay);
        var u: f32 = (fract(along/bay)-0.5)*0.161;
        var stepUV: vec2f = vec2f(0.0);
        if (motion>0.0) {
            if (sideWall>0.5) {
                var duScale: f32 = select(0.88950276,-0.88950276,zWorld>=0.0);
                if (abs(zWorld)<0.095) {
                    k = 5.0;
                    u = mix(u,(zWorld/0.19)*0.161,motion);
                    duScale = 0.84736842;
                }
                stepUV = vec2f(duScale*axis.z*invAx,axis.y*invAx);
            } else {
                var invAz: f32 = 1.0/max(0.24,abs(axis.z));
                stepUV = vec2f(0.805*wallSign*axis.x*invAz,axis.y*invAz);
            }
        }
        var d: f32 = lancetOpening(u,wall.y);
        var sill: f32 = abs(wall.y+0.168);
        var relief: f32 = min(abs(d-0.006),abs(d-0.015));
        var grey: f32 = fbm(stoneWall*vec2f(69.0,62.0));
        var wallAshlar: f32 = mix(ashlar,0.34+0.53*grey+0.32*sideGrain,motion*sideWall);
        c *= 1.0-0.54*glow(d-0.023,0.006);
        c += vec3f(0.092,0.074,0.048)*(0.43+grey)*(glow(relief,0.002)+glow(sill,0.0034));
        if (motion>0.0) {
            // Vertical corner AO at |x| = 0.547 and carved stone dado near the marble floor.
            var cornerDist: f32 = select(0.547-x,along,sideWall>0.5);
            c *= 1.0-0.32*motion*exp(-cornerDist*34.0);
            var dado: f32 = 1.0-smoothstep(-0.194,-0.175,wall.y);
            c *= 1.0-0.28*motion*dado;
            c += vec3f(0.068,0.052,0.036)*motion*glow(abs(wall.y+0.184),0.0035)*(0.45+grey);
            // Bay pilaster wall-ribs rising between adjacent lancet and clerestory openings.
            var pilaster: f32 = abs(abs(u)-0.0805);
            c *= 1.0-0.26*motion*glow(pilaster,0.0065);
            c += vec3f(0.056,0.045,0.033)*motion*glow(pilaster-0.0055,0.0022)*(0.4+grey);
        }
        var lDepth: f32 = 0.026*motion;
        var lancet: vec3f;
        if (motion>0.0 && d<a*1.35) {
            var lUV: vec2f = vec2f(u,wall.y)+stepUV*lDepth;
            var lTex: vec2f = stoneWall+vec2f(stepUV.x*lDepth,stepUV.y*lDepth);
            lancet = lancetGlass(lUV.x,lUV.y,lTex,k,a);
            var rev: vec4f = windowReveal(u,wall.y,stepUV,lDepth,stoneWall,0.0,wallSign,wallAshlar,t);
            lancet *= 1.0-0.26*motion*smoothstep(-0.018,0.0,rev.w);
            lancet = mix(lancet,rev.rgb,smoothstep(0.0,0.28,motion)*(1.0-ink(rev.w,a*1.15)));
        } else {
            lancet = lancetGlass(u,wall.y,stoneWall,k,a);
        }
        c = mix(c,lancet,ink(d,a));
        if (motion>0.0 && wall.y>0.19) {
            // Carved triforium cornice / stringcourse and shadow undercut below the clerestory sill.
            var corniceShadow: f32 = smoothstep(0.214,0.246,wall.y)*(1.0-smoothstep(0.247,0.256,wall.y));
            c *= 1.0-0.44*motion*corniceShadow;
            var sillLedge: f32 = smoothstep(0.247,0.254,wall.y)*(1.0-smoothstep(0.258,0.272,wall.y));
            c += vec3f(0.118,0.091,0.056)*motion*sillLedge*(0.42+grey)*(0.35+0.65*uniforms.light);
        }
        if (wall.y>0.234) {
            var sillY: f32 = abs(wall.y-0.249);
            var clerestory: f32 = clerestoryOpening(u,wall.y);
            if (motion>0.0) {
                // Hood-molding shadow and warm clerestory daylight bounce across the upper masonry.
                var hood: f32 = abs(clerestory-0.011);
                c *= 1.0-0.42*motion*glow(clerestory-0.017,0.0055);
                c += vec3f(0.095,0.074,0.048)*motion*wallAshlar*glow(hood,0.0024)*(0.4+0.6*uniforms.light);
                var clSpill: vec3f = mix(vec3f(0.24,0.34,0.52),vec3f(0.86,0.62,0.30),0.55+0.25*wallSign);
                var spillZone: f32 = glow(max(0.0,clerestory),0.042)*smoothstep(0.234,0.268,wall.y);
                c += clSpill*spillZone*motion*(0.032+0.095*uniforms.light)*(0.45+0.55*grey);
            }
            var cDepth: f32 = 0.032*motion;
            var upper: vec3f;
            if (motion>0.0 && clerestory<a*1.35) {
                var cUV: vec2f = vec2f(u,wall.y)+stepUV*cDepth;
                var cTex: vec2f = stoneWall+vec2f(stepUV.x*cDepth,stepUV.y*cDepth);
                upper = clerestoryGlass(cUV.x,cUV.y,cTex,a,t,wallSign,motion);
                var cRev: vec4f = windowReveal(u,wall.y,stepUV,cDepth,stoneWall,1.0,wallSign,wallAshlar,t);
                upper *= 1.0-0.22*motion*smoothstep(-0.014,0.0,cRev.w);
                upper = mix(upper,cRev.rgb,smoothstep(0.0,0.28,motion)*(1.0-ink(cRev.w,a*1.15)));
            } else {
                upper = clerestoryGlass(u,wall.y,stoneWall,a,t,wallSign,motion);
            }
            c = mix(c,upper,ink(clerestory,a));
            c += vec3f(0.084,0.062,0.049)*wallAshlar*(glow(sillY,0.0018)+glow(clerestory-0.005,0.0021));
            if (motion>0.0 && wall.y>0.41) {
                // Pointed side-aisle formeret wall-arch and vault springer shadow meeting the ceiling at y = 0.583.
                var formeretSide: f32 = length(vec2f(abs(u)+0.046,max(0.0,wall.y-0.445)))-0.126;
                c *= 1.0-0.38*motion*glow(formeretSide-0.009,0.006);
                c += vec3f(0.094,0.073,0.049)*motion*(0.45+grey)*glow(abs(formeretSide),0.0034)*(0.38+0.62*uniforms.light);
                var ceilingOcc: f32 = smoothstep(0.515,0.615,wall.y);
                c *= 1.0-0.56*motion*ceilingOcc;
            }
        }
        c += vec3f(0.089,0.068,0.047)*glow(d-0.006,0.004);
    }
    return vec4f(c,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
