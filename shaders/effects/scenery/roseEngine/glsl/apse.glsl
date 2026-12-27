#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float palette;
uniform float light;
uniform float inclination;
uniform float precession;
uniform float corona;
uniform float incense;
uniform float polish;
uniform float dust;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

float rnd(float j) {
    return hashCell(ivec2(vec2(j,87.0)));
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 p) {
    vec2 q = p;
    float a = 0.52;
    float h = 0.0;
    for (int i = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2(3.75);
        a *= 0.5;
    }
    return h;
}

float sq(float x) {
    return x*x;
}

vec2 unit(float a) {
    return vec2(cos(a),sin(a));
}

float sector(float a, float n) {
    return (fract(a*n*0.159154943+0.5)-0.5)*(6.2831853/n);
}

float ink(float d, float aa) {
    return 1.0-smoothstep(-aa,aa,d);
}

float glow(float r, float s) {
    return 1.0/(1.0+sq(r/s));
}

float angleOf(vec2 p) {
    if (abs(p.x)<0.0000001) { return 1.570796327*(step(0.0,p.y)-step(p.y,0.0)); }
    return atan(p.y,p.x);
}

float scaleView() {
    return max(1.0/resolution.y,1.12/resolution.x);
}

vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
}

// The rose window is on the far wall. Turn the camera up slightly
// so the verticals converge as the eye moves down the aisle.
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

float roseView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    return vec3(0.35*(travel-0.5),-0.087+0.134*(altitude-0.5),1.0-0.96/(0.82+0.31*approach));
}

vec2 pitch() {
    return unit(0.096+0.014*(altitude-0.5));
}


// The two ends of the nave share the same bay spacing and glazing.
// Keep the wall and its reflection in one longitudinal frame.
vec3 aisleRay(vec2 pixel) {
    vec2 s = view(pixel)*rigFov();
    vec2 cs = pitch();
    vec3 axis = vec3(s.x,cs.x*s.y+0.96*cs.y,0.96*cs.x-cs.y*s.y);
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 eyePoint(vec2 pixel) {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),0.16);
    // Keep the dolly clear of the piers and the suspended instrument.
    float crossAisle = max(abs(eye.x)-0.18,0.0);
    eye.x = sign(eye.x)*(min(abs(eye.x),0.18)+crossAisle/(1.0+8.31*crossAisle));
    float lift = max(eye.y-0.23,0.0);
    eye.y = max(-0.171,min(0.23,eye.y)+lift/(1.0+4.61*lift));
    float pushZ = max(abs(eye.z)-0.56,0.0);
    eye.z = sign(eye.z)*(min(abs(eye.z),0.56)+pushZ/(1.0+3.38*pushZ));
    if (aisleRay(pixel).z<0.0) { eye.z = -eye.z; }
    return eye;
}

vec2 nave(vec2 pixel) {
    if (rigChanged()) {
        vec3 axis = aisleRay(pixel);
        vec3 origin = eyePoint(pixel);
        return origin.xy+axis.xy*((1.0-origin.z)/max(0.001,abs(axis.z)));
    }
    vec2 s = view(pixel);
    vec2 cs = pitch();
    vec3 eye = eyePoint(pixel);
    vec2 ray = vec2(s.x,cs.x*s.y+0.96*cs.y)/max(0.08,0.96*cs.x-cs.y*s.y);
    return eye.xy+ray*(1.0-eye.z);
}
vec2 centre() {
    return vec2(0.0,0.103);
}

vec2 spin(vec2 p, float a) {
    vec2 cs = unit(a);
    return vec2(dot(vec2(cs.x,-cs.y),p),dot(cs.yx,p));
}

vec3 glasswork(vec2 p, float a, float t) {
    float r = length(p);
    float theta = angleOf(p);
    float ray = sector(theta,16.0);
    vec2 q = unit(ray)*r;
    vec2 heart = q-vec2(0.583,0.0);
    // A lancet is the intersection of arcs through two offset centres.
    float petal = length(vec2(heart.x,abs(heart.y)+0.384))-0.475;
    float pearl = length(q-vec2(0.721,0.0))-0.057;
    vec2 spandrel = unit(sector(theta+0.19634954,16.0))*r-vec2(0.776,0.0);
    float cusp = length(spandrel)-0.104;
    float cinque = length(unit(sector(angleOf(spandrel),5.0))*length(spandrel)-vec2(0.052,0.0))-0.032;
    vec2 nail = unit(sector(theta,48.0))*r-vec2(0.934,0.0);
    float bead = length(nail)-0.044;
    float crown = length(q-vec2(0.286,0.0))-0.049;
    float tracery = min(min(abs(petal),abs(cusp)),min(abs(crown),abs(bead)));
    tracery = min(tracery,min(abs(pearl),min(abs(r-0.882),abs(r-0.991))));
    float lead = min(abs(petal+0.027),abs(cusp+0.019));
    lead = min(lead,min(abs(cinque),abs(bead+0.022)));
    float panel = 19.0*r+0.29*sin(32.0*theta);
    float facet = floor(panel)+67.0*floor(theta*10.18591636+0.5);
    float shade = rnd(facet);
    float grit = noise2(p*vec2(147.0,209.0));
    float stria = noise2(p*vec2(63.0,36.0));
    // Cobalt pot metal, flashed ruby, pale silver stain.
    vec3 blue = mix(vec3(0.012,0.064,0.43),vec3(0.043,0.243,0.35),palette);
    vec3 garnet = mix(vec3(0.58,0.065,0.018),vec3(0.25,0.017,0.039),palette);
    vec3 jewel = blue*(0.18+0.52*shade);
    if (petal<0.0) { jewel = mix(blue,garnet,smoothstep(0.32,0.64,0.54+0.33*sin(panel*0.93)+0.15*shade)); }
    if (cusp<0.0 || bead<0.0) { jewel = blue*1.74; }
    if (pearl<0.0 || crown<0.0 || cinque<0.0) { jewel = vec3(1.48,0.85,0.41)*(0.28+shade); }
    // The light crosses successive panes as the window turns.
    float azimuth = 8.0*theta-3.0*t+3.14*r;
    float chase = sq(sq(0.5+0.5*sin(azimuth+1.02*sin(16.0*theta+t))));
    float sun = glow(r-0.5-0.37*sin(4.0*t+8.0*theta),0.099);
    jewel *= 0.61+0.67*chase+0.48*sun;
    jewel += vec3(0.461,0.17,0.032)*glow(r-0.71,0.118)*chase;
    float seam = min(abs(sin(panel*3.141593))*0.017,abs(sin(theta*32.0+1.570796))*0.031*r);
    jewel *= 0.18+0.82*smoothstep(0.001,0.006,min(lead,seam));
    jewel *= sq(0.36+0.73*grit+0.51*stria)*(0.29+1.13*light+0.15*cos(24.0*r-4.0*t));
    // Small diamonds of silver stain between the lead cames.
    float shard = r*24.0+noise2(p*46.0)*0.16;
    float cutA = abs(fract(theta*7.6394373+shard*0.69)-0.5);
    float cutB = abs(fract(theta*7.6394373-shard*0.69)-0.5);
    float diamond = min(cutA,cutB);
    float leadLine = 1.0-smoothstep(0.006,0.062,diamond);
    vec3 silver = vec3(1.47,1.02,0.62)*smoothstep(0.61,0.94,shade)*smoothstep(0.4,0.66,stria);
    jewel = jewel*(1.0-0.44*leadLine)+silver*(0.31+0.87*light)+jewel.rrb*0.047;
    jewel += vec3(1.38,0.692,0.169)*exp(-sq((r-0.247)*6.12))*(0.12+0.72*chase)*light;
    vec3 stone = vec3(0.003,0.004,0.009)+vec3(0.13,0.102,0.09)*glow(tracery-0.009,0.002);
    return mix(jewel,stone,ink(tracery-0.009,a));
}

float roseTracery(vec2 p) {
    float r = length(p);
    float theta = angleOf(p);
    float ray = sector(theta,16.0);
    vec2 q = unit(ray)*r;
    vec2 heart = q-vec2(0.583,0.0);
    float petal = length(vec2(heart.x,abs(heart.y)+0.384))-0.475;
    float pearl = length(q-vec2(0.721,0.0))-0.057;
    vec2 spandrel = unit(sector(theta+0.19634954,16.0))*r-vec2(0.776,0.0);
    float cusp = length(spandrel)-0.104;
    vec2 nail = unit(sector(theta,48.0))*r-vec2(0.934,0.0);
    float bead = length(nail)-0.044;
    float crown = length(q-vec2(0.286,0.0))-0.049;
    float tracery = min(min(abs(petal),abs(cusp)),min(abs(crown),abs(bead)));
    return min(tracery,min(abs(pearl),min(abs(r-0.882),abs(r-0.991))));
}

vec3 roseRadiance(float theta, float t) {
    vec3 blue = mix(vec3(0.04,0.14,0.48),vec3(0.08,0.30,0.40),palette);
    vec3 garnet = mix(vec3(0.56,0.10,0.03),vec3(0.32,0.04,0.07),palette);
    float chase = 0.5+0.5*sin(8.0*theta-3.0*t+0.8*sin(16.0*theta+t));
    vec3 tint = mix(blue,garnet,0.35+0.45*chase);
    return tint+vec3(0.42,0.23,0.07)*(0.25+0.75*sq(chase));
}

// Recessed circular stone embrasure and beveled tracery depth around the rose glass.
vec3 roseEmbrasure(vec2 v, vec2 sight, float depth, float a, float t, float motion) {
    float rot = 0.072*sin(2.0*t)+0.113*palette;
    vec2 vGlass = v+sight*depth;
    float rGlass = length(vGlass);
    vec2 pGlass = spin(vGlass/0.293,rot);
    vec3 glassCol = glasswork(pGlass,a*2.45,t);
    // Subtle front-plane carved stone mullion depth over recessed stained glass.
    float bevelWeight = smoothstep(0.0,0.28,motion);
    if (bevelWeight>0.0) {
        vec2 pFront = spin((v+sight*(0.46*depth))/0.293,rot);
        float frontRib = roseTracery(pFront);
        float frontMask = ink(frontRib-0.0085,a*2.35)*bevelWeight;
        float cheek = glow(frontRib-0.0085,0.0026);
        vec3 ribCol = vec3(0.004,0.005,0.01)+vec3(0.11,0.082,0.068)*cheek+roseRadiance(angleOf(vGlass),t)*0.075*cheek*light;
        glassCol = mix(glassCol,ribCol,frontMask*0.86);
    }
    // Soft stone-frame occlusion at the recessed edge of the circular glass.
    float rimOcc = 1.0-0.34*motion*smoothstep(0.255,0.293,rGlass);
    glassCol *= rimOcc;
    if (rGlass<=0.293-a*1.35) { return glassCol; }
    vec2 dVec = sight*depth;
    float quadA = dot(dVec,dVec);
    float quadB = dot(v,dVec);
    float quadC = dot(v,v)-0.293*0.293;
    float disc = max(0.0,quadB*quadB-quadA*quadC);
    float sHit = clamp((-quadB+sqrt(disc))/max(0.0000001,quadA),0.0,1.0);
    vec2 vHit = v+dVec*sHit;
    float thHit = angleOf(vHit);
    vec2 splayUV = vec2(thHit*0.293,sHit*0.19);
    float grain = fbm(splayUV*vec2(52.0,66.0));
    float block = noise2(splayUV*vec2(220.0,190.0));
    float voussoir = abs(sin(thHit*55.0));
    float ribA = glow(sHit-0.24,0.055);
    float ribB = glow(sHit-0.58,0.052);
    float ribC = glow(sHit-0.86,0.045);
    float moulding = ribA+0.85*ribB+0.65*ribC;
    vec3 stoneBase = vec3(0.046,0.038,0.031)*(0.42+0.62*grain+0.28*block)*(0.58+0.42*smoothstep(0.0,0.26,voussoir));
    vec2 nIn = -vHit/max(0.001,length(vHit));
    float upLight = 0.55+0.45*clamp(nIn.y,-1.0,1.0);
    vec3 spill = roseRadiance(thHit,t)*(0.19+0.62*light)*sq(0.22+0.78*sHit);
    float lip = glow(sHit-0.05,0.05)*0.22;
    vec3 splayCol = stoneBase*(0.45+0.55*upLight+0.45*moulding)*(0.38+0.72*sHit);
    splayCol += spill*(0.24+0.36*upLight+0.25*moulding);
    splayCol += vec3(0.11,0.084,0.062)*lip*(0.4+grain)*(0.35+0.65*light);
    return mix(glassCol,splayCol,bevelWeight*(1.0-ink(rGlass-0.293,a*1.15)));
}

float lancetOpening(float u, float wy) {
    float d = length(vec2(abs(u)+0.077,max(0.0,wy-0.106)))-0.132;
    return max(d,-0.174-wy);
}

float clerestoryOpening(float u, float wy) {
    return max(length(vec2(abs(u)+0.037,max(0.0,wy-0.354)))-0.077,0.266-wy);
}

vec3 lancetGlass(float u, float wy, vec2 texPos, float k, float a) {
    float small = abs(abs(u)-0.025);
    float leaf = length(vec2(small+0.064,max(0.0,wy-0.089)))-0.086;
    float mullion = length(vec2(u,wy-0.159))-0.014;
    float pane = abs(sin(251.0*u)*sin(103.0*wy+cos(127.0*u)));
    float jewel = sin(33.0*wy+k+palette*4.0+cos(157.0*u));
    vec2 medallion = vec2(u,0.63*(wy+0.017));
    float rho = length(medallion);
    float clover = length(abs(medallion)-vec2(0.017))-0.017;
    float motif = min(abs(rho-0.043),abs(clover));
    jewel = mix(jewel,0.67+0.31*cos(131.0*rho+0.99*k),ink(clover,a));
    vec3 lancet = mix(vec3(0.035,0.231,0.418),vec3(0.391,0.036,0.024),smoothstep(0.48,0.82,jewel));
    lancet *= smoothstep(0.028,0.24,pane)*(0.21+1.03*noise2(texPos*154.0))*light;
    lancet += vec3(0.68,0.54,0.34)*glow(abs(jewel)-0.372,0.069)*noise2(texPos*54.0);
    lancet *= 0.05+0.95*ink(min(leaf,mullion),a);
    float tint = noise2(texPos*vec2(195.0,117.0));
    vec2 diamond = vec2(u*101.0,wy*61.0);
    vec2 lattice = abs(fract(vec2(diamond.x+diamond.y,diamond.x-diamond.y))-vec2(0.5));
    float lead = min(lattice.x,lattice.y);
    float bar = min(abs(fract(wy*15.0+0.5)-0.5)*0.067,abs(u));
    float opening = ink(min(leaf,mullion),a);
    lancet = (lancet*0.66+vec3(0.61,0.485,0.359)*sq(tint)*opening*(0.24+light))*smoothstep(0.0,0.11,lead);
    lancet += vec3(1.17,0.71,0.171)*glow(motif,0.0017)*(0.49+tint)*light;
    lancet *= 0.18+0.82*smoothstep(0.0007,0.0025,bar);
    return lancet;
}

vec3 clerestoryGlass(float u, float wy, vec2 texPos, float a, float t, float sideBias, float motion) {
    float tint = noise2(texPos*vec2(195.0,117.0));
    vec2 diamond = vec2(u*101.0,wy*61.0);
    vec2 lattice = abs(fract(vec2(diamond.x+diamond.y,diamond.x-diamond.y))-vec2(0.5));
    float lead = min(lattice.x,lattice.y);
    float rib = min(abs(u),abs(abs(u)-0.021));
    vec3 upper = mix(vec3(0.162,0.218,0.296),vec3(0.81,0.568,0.256),tint);
    upper *= (0.24+light)*smoothstep(0.003,0.11,lead)*smoothstep(0.002,0.004,rib);
    if (motion<=0.0) { return upper; }
    // Richer Gothic clerestory tracery, quatrefoil head, and directional cathedral daylight.
    float heightF = clamp((wy-0.266)/0.155,0.0,1.0);
    float sunSide = 0.5+0.5*sideBias;
    float sunGlow = (0.78+0.42*sunSide)*(0.88+0.12*sin(t+texPos.x*4.0));
    vec3 skyCool = mix(vec3(0.14,0.24,0.44),vec3(0.12,0.32,0.41),palette);
    vec3 sunGold = mix(vec3(1.12,0.74,0.30),vec3(0.96,0.68,0.38),palette);
    vec3 rubyAccent = mix(vec3(0.68,0.12,0.05),vec3(0.40,0.06,0.11),palette);
    float dOpen = clerestoryOpening(u,wy);
    float borderBand = smoothstep(0.001,0.011,abs(dOpen+0.0075));
    vec2 headP = vec2(u,wy-0.369);
    float oculusR = length(headP);
    float oculusRing = abs(oculusR-0.0155);
    float qFoil = length(abs(headP)-vec2(0.0068))-0.0072;
    float headTracery = min(oculusRing,abs(qFoil));
    float lancetHead = length(vec2(abs(abs(u)-0.0105)+0.022,max(0.0,wy-0.332)))-0.0325;
    float transom = abs(wy-0.326);
    float bars = min(rib,min(transom,headTracery));
    vec3 rich = mix(sunGold,skyCool,smoothstep(0.18,0.92,heightF)*0.68+0.18*(1.0-tint));
    rich = mix(mix(skyCool*1.45,rubyAccent*1.35,0.5+0.5*sin(wy*55.0)),rich,borderBand);
    float oculusJewel = ink(oculusR-0.0155,a*1.1);
    rich = mix(rich,mix(sunGold*1.28,rubyAccent*1.4,smoothstep(0.003,0.013,oculusR)),oculusJewel*0.72);
    float spandrelCut = ink(min(lancetHead,oculusR-0.0155),a*1.15);
    float upperZone = smoothstep(0.328,0.342,wy);
    rich *= mix(1.0,0.22+0.78*spandrelCut,upperZone);
    float leadSharp = smoothstep(0.008,0.11,lead);
    float stoneBar = smoothstep(0.0016,0.0038,bars);
    rich *= (0.28+1.06*light)*sunGlow*(0.42+0.68*tint)*leadSharp*stoneBar;
    rich += vec3(0.95,0.68,0.31)*glow(oculusRing,0.0022)*(0.25+0.75*light)*0.55;
    return mix(upper,rich,motion);
}

// 3D recessed stone reveal (jambs, sloped sunlit sill, pointed arch soffit) for side and flank windows.
vec4 windowReveal(float u, float wy, vec2 stepUV, float depth, vec2 texBase, float isClerestory, float sideBias, float ashlar, float t) {
    vec2 uv1 = vec2(u,wy)+stepUV*depth;
    float f1 = isClerestory>0.5 ? clerestoryOpening(uv1.x,uv1.y) : lancetOpening(uv1.x,uv1.y);
    if (f1<= -0.014) { return vec4(0.0,0.0,0.0,f1); }
    float lo = 0.0;
    float hi = 1.0;
    for (int i = 0; i<5; i++) {
        float mid = 0.5*(lo+hi);
        vec2 uvm = vec2(u,wy)+stepUV*(mid*depth);
        float fm = isClerestory>0.5 ? clerestoryOpening(uvm.x,uvm.y) : lancetOpening(uvm.x,uvm.y);
        if (fm>0.0) { hi = mid; } else { lo = mid; }
    }
    float sHit = 0.5*(lo+hi);
    vec2 uvH = vec2(u,wy)+stepUV*(sHit*depth);
    float eps = 0.0008;
    float fuP = isClerestory>0.5 ? clerestoryOpening(uvH.x+eps,uvH.y) : lancetOpening(uvH.x+eps,uvH.y);
    float fuM = isClerestory>0.5 ? clerestoryOpening(uvH.x-eps,uvH.y) : lancetOpening(uvH.x-eps,uvH.y);
    float fyP = isClerestory>0.5 ? clerestoryOpening(uvH.x,uvH.y+eps) : lancetOpening(uvH.x,uvH.y+eps);
    float fyM = isClerestory>0.5 ? clerestoryOpening(uvH.x,uvH.y-eps) : lancetOpening(uvH.x,uvH.y-eps);
    vec2 nIn = -vec2(fuP-fuM,fyP-fyM);
    nIn /= max(0.00001,length(nIn));
    float sillFace = smoothstep(0.25,0.85,nIn.y);
    float soffitFace = smoothstep(0.2,0.85,-nIn.y);
    float jambFace = abs(nIn.x);
    vec2 rTex = vec2(texBase.x+sHit*0.18,uvH.y);
    float grain = noise2(rTex*vec2(138.0,96.0));
    float joint = abs(fract(uvH.y*21.0+0.5)-0.5);
    float chamfer = glow(sHit-0.24,0.055)+0.75*glow(sHit-0.72,0.052);
    vec3 stone = vec3(0.074,0.061,0.047)*(0.38+0.58*grain)*(0.55+0.45*smoothstep(0.0,0.075,joint))*(0.65+0.35*ashlar);
    float depthLight = 0.34+0.66*sq(sHit);
    float sunFactor = 0.72+0.38*(0.5+0.5*sideBias);
    vec3 bounce;
    if (isClerestory>0.5) {
        vec3 warmDay = mix(vec3(0.92,0.68,0.34),vec3(0.76,0.64,0.44),palette)*sunFactor;
        vec3 coolSky = mix(vec3(0.24,0.36,0.58),vec3(0.22,0.42,0.52),palette);
        bounce = mix(coolSky*0.55+warmDay*0.45,warmDay*1.32,sillFace);
        bounce = mix(bounce,coolSky*0.85+warmDay*0.25,soffitFace*0.7);
    } else {
        vec3 cobalt = mix(vec3(0.09,0.26,0.52),vec3(0.11,0.36,0.45),palette);
        vec3 rubyGold = mix(vec3(0.68,0.36,0.14),vec3(0.46,0.22,0.15),palette);
        float shift = 0.5+0.5*sin(uvH.y*26.0+t+texBase.x*5.0);
        bounce = mix(cobalt,rubyGold,0.42+0.38*shift+0.2*sillFace)*sunFactor;
    }
    vec3 col = stone*(0.42+0.55*sillFace+0.24*jambFace-0.16*soffitFace+0.36*chamfer)*depthLight;
    col += bounce*(0.08+0.28*light)*depthLight*(0.45+0.85*sillFace+0.35*jambFace+0.28*soffitFace);
    col += vec3(0.092,0.072,0.052)*glow(sHit-0.04,0.045)*(0.35+0.65*light)*0.42;
    return vec4(col,f1);
}

vec4 draw(vec2 pixel) {
    vec2 p = nave(pixel);
    vec2 v = p-centre();
    float a = scaleView();
    if (rigChanged()) { a *= rigFov(); }
    float motion = roseView();
    vec3 axis = vec3(0.0,0.0,1.0);
    if (motion>0.0) { axis = aisleRay(pixel); }
    float t = 6.2831853*fract(time);
    float r = length(v);
    float theta = angleOf(v);
    float stone = fbm(p*vec2(54.0,31.0));
    float seam = abs(fract(0.5+p.y*21.0)-0.5);
    vec3 c = vec3(0.038,0.032,0.026)*(0.44+0.63*stone)*(0.37+0.63*smoothstep(0.0,0.062,seam));
    float voussoir = abs(fract(theta*10.18591636+0.5)-0.5);
    float block = noise2(p*vec2(365.0,271.0));
    float ashlar = 0.34+0.53*stone+0.32*block;
    float voussoirFactor = 0.6+0.4*smoothstep(0.0,0.063,voussoir);
    if (motion>0.0) {
        // Transition from radial voussoirs around the rose into staggered ashlar in the upper gable.
        float highFade = motion*smoothstep(0.45,0.62,r);
        float courseRow = floor(0.5+p.y*21.0);
        float vertJoint = abs(fract(p.x*13.0+0.5*courseRow)-0.5);
        float gableBlock = 0.68+0.32*smoothstep(0.0,0.065,vertJoint);
        voussoirFactor = mix(voussoirFactor,gableBlock,highFade);
    }
    c *= ashlar*voussoirFactor;
    if (p.y< -0.099 && r>0.337) {
        float riser = abs(fract((p.y+0.174)*78.0+0.5)-0.5);
        c *= 0.66+0.74*smoothstep(0.0,0.18,riser);
        c += vec3(0.08,0.054,0.026)*glow(riser-0.063,0.05);
    }
    float radius = length(vec2(abs(p.x)+0.092,p.y-0.124));
    float surround = min(abs(radius-0.424),abs(radius-0.461));
    float arch = smoothstep(0.12,0.18,p.y);
    c *= 1.0-arch*0.61*glow(surround,0.016);
    c += vec3(0.108,0.079,0.049)*arch*glow(surround-0.004,0.0023)*ashlar;
    if (motion>0.0) {
        // Recessed Gothic spandrel roundels and vault formeret wall-rib on the upper apse wall.
        float endA = a*clamp(1.0/max(0.32,abs(axis.z)),0.6,2.1);
        vec2 flankQ = vec2(abs(p.x)-0.215,p.y-0.565);
        float flankR = length(flankQ);
        float flankCusp = length(abs(flankQ)-vec2(0.022))-0.024;
        float apexR = length(vec2(p.x,p.y-0.648));
        float apexCusp = length(abs(vec2(p.x,p.y-0.648))-vec2(0.017))-0.019;
        float spandrelD = min(flankR-0.054,apexR-0.044);
        float spandrelCusp = min(abs(flankCusp),abs(apexCusp));
        float spandrelRim = min(abs(flankR-0.054),abs(apexR-0.044));
        float inSpandrel = ink(spandrelD,endA*1.2)*step(abs(p.x),0.347)*smoothstep(0.45,0.49,p.y);
        c *= 1.0-0.52*motion*inSpandrel;
        c += vec3(0.105,0.078,0.051)*ashlar*motion*(glow(spandrelRim,0.0045)+0.75*inSpandrel*glow(spandrelCusp,0.0028))*(0.45+0.55*light);
        // Vault wall-rib (formeret) tracing the exact nave and side-aisle ceiling profile at z = +-1.
        float ax = abs(p.x);
        float vaultY = 0.741-0.158*sq(min(1.0,ax/0.384));
        if (ax>0.384) {
            float sx = abs(ax-0.4655)/0.0815;
            vaultY = 0.583+0.063*(1.0-sx*sx);
        }
        float formeret = abs(p.y-vaultY+0.012);
        c *= 1.0-0.54*motion*smoothstep(vaultY-0.045,vaultY+0.045,p.y);
        c += vec3(0.116,0.089,0.058)*ashlar*motion*glow(formeret,0.009)*(0.38+0.62*light);
        // Rose-glass colored grazing wash onto the carved surround and flanking apse masonry.
        vec3 roseWash = roseRadiance(theta,t);
        float haloWash = glow(max(0.0,r-0.293),0.14)*(1.0-smoothstep(0.30,0.62,r));
        c += roseWash*haloWash*motion*(0.045+0.13*light)*(0.45+0.55*ashlar);
        c += roseWash*arch*glow(surround-0.003,0.006)*motion*(0.06+0.16*light);
    }
    if (p.y< -0.104 && r>0.329) {
        vec2 stepUV = vec2(abs(p.x),p.y+0.209);
        float plinth = max(stepUV.x-0.118,stepUV.y-0.021);
        float cornice = max(stepUV.x-0.124,abs(stepUV.y-0.023)-0.003);
        float panel = max(abs(stepUV.x-0.054)-0.043,abs(stepUV.y-0.0115)-0.006);
        vec3 shade = vec3(0.037,0.026,0.017)*ashlar+vec3(0.076,0.047,0.021)*glow(panel,0.00092);
        c = mix(c,shade,ink(plinth,a));
        c += vec3(0.063,0.042,0.027)*ink(cornice,a)*ashlar;
    }
    if (r<0.293) {
        if (motion>0.0) {
            vec2 sight = axis.xy/max(0.24,abs(axis.z));
            vec3 eyeEnd = eyePoint(pixel);
            float roseA = a*mix(1.0,clamp((1.0-eyeEnd.z)/max(0.32,abs(axis.z)),0.55,1.85),motion);
            c = roseEmbrasure(v,sight,0.034*motion,roseA,t,motion);
        } else {
            c = glasswork(spin(v/0.293,0.072*sin(2.0*t)+0.113*palette),a*2.45,t);
        }
    }
    if (r>0.291 && r<0.344) {
        float rib = min(abs(r-0.3),min(abs(r-0.315),abs(r-0.336)));
        float tile = abs(sin(theta*55.0));
        c += vec3(0.151,0.136,0.123)*(0.24+0.85*stone)*glow(rib,0.0029)*smoothstep(0.0,0.26,tile);
        c += vec3(0.089,0.045,0.017)*glow(abs(r-0.324),0.0031)*sq(sq(tile));
        if (motion>0.0) {
            c += roseRadiance(theta,t)*glow(rib,0.0052)*motion*(0.06+0.14*light);
        }
    }
    c += vec3(0.059,0.041,0.022)*glow(r-0.287,0.026)*light;
    float x = abs(p.x);
    if (x>0.347) {
        // The side walls recede along the same depth axis as the piers.
        vec3 eye = eyePoint(pixel);
        float along = 0.0;
        vec2 wall = p;
        vec2 stoneWall = p;
        float bay = 0.2;
        float sideWall = 0.0;
        float wallSign = 2.0*step(0.0,p.x)-1.0;
        float zWorld = 1.0;
        float invAx = 0.0;
        float sideGrain = 0.5;
        if (x>0.547) {
            sideWall = 1.0;
            float dist = (wallSign*0.547-eye.x)/(p.x-eye.x);
            along = (1.0-dist)*(1.0-eye.z);
            wall = vec2(along,mix(eye.y,p.y,dist));
            stoneWall = wall;
            float aScale = 0.5+0.74*dist;
            if (motion>0.0) {
                float zSign = axis.z<0.0 ? -1.0 : 1.0;
                float eyeRealZ = zSign*eye.z;
                float absAx = abs(axis.x);
                float tSide = (wallSign*0.547-eye.x)/(wallSign*max(0.0001,absAx));
                zWorld = clamp(eyeRealZ+axis.z*tSide,-1.0,1.0);
                float wallYDirect = clamp(eye.y+axis.y*tSide,-3.0,3.0);
                float alongFold = 1.0-abs(zWorld);
                // Fit the crossing bay [0.905, 1.0] smoothly onto [0.905, 0.9955] (= 5.5 * 0.181)
                // so the central lancet and clerestory center symmetrically at z = 0.
                float alongFit = alongFold;
                if (alongFit>0.905) {
                    alongFit = 0.905+(alongFit-0.905)*0.95263158;
                }
                along = mix(along,alongFit,motion);
                wall = vec2(along,mix(wall.y,wallYDirect,motion));
                stoneWall = vec2(mix(stoneWall.x,1.0-zWorld,motion),wall.y);
                float worldDist = tSide*length(axis);
                aScale = mix(aScale,clamp(0.46+0.62*worldDist,0.44,1.45),motion);
                invAx = 1.0/max(0.24,absAx);
            }
            a *= aScale;
            float grain = noise2(stoneWall*vec2(112.0,83.0));
            sideGrain = grain;
            float joint = abs(fract(wall.y*21.0+0.5)-0.5);
            c = vec3(0.087,0.072,0.054)*(0.36+0.56*grain)*(0.53+0.47*smoothstep(0.0,0.071,joint));
            bay = 0.181;
        } else {
            along = x-0.347;
        }
        float k = floor(along/bay);
        float u = (fract(along/bay)-0.5)*0.161;
        vec2 stepUV = vec2(0.0);
        if (motion>0.0) {
            if (sideWall>0.5) {
                float duScale = zWorld>=0.0 ? -0.88950276 : 0.88950276;
                if (abs(zWorld)<0.095) {
                    k = 5.0;
                    u = mix(u,(zWorld/0.19)*0.161,motion);
                    duScale = 0.84736842;
                }
                stepUV = vec2(duScale*axis.z*invAx,axis.y*invAx);
            } else {
                float invAz = 1.0/max(0.24,abs(axis.z));
                stepUV = vec2(0.805*wallSign*axis.x*invAz,axis.y*invAz);
            }
        }
        float d = lancetOpening(u,wall.y);
        float sill = abs(wall.y+0.168);
        float relief = min(abs(d-0.006),abs(d-0.015));
        float grey = fbm(stoneWall*vec2(69.0,62.0));
        float wallAshlar = mix(ashlar,0.34+0.53*grey+0.32*sideGrain,motion*sideWall);
        c *= 1.0-0.54*glow(d-0.023,0.006);
        c += vec3(0.092,0.074,0.048)*(0.43+grey)*(glow(relief,0.002)+glow(sill,0.0034));
        if (motion>0.0) {
            // Vertical corner AO at |x| = 0.547 and carved stone dado near the marble floor.
            float cornerDist = sideWall>0.5 ? along : (0.547-x);
            c *= 1.0-0.32*motion*exp(-cornerDist*34.0);
            float dado = 1.0-smoothstep(-0.194,-0.175,wall.y);
            c *= 1.0-0.28*motion*dado;
            c += vec3(0.068,0.052,0.036)*motion*glow(abs(wall.y+0.184),0.0035)*(0.45+grey);
            // Bay pilaster wall-ribs rising between adjacent lancet and clerestory openings.
            float pilaster = abs(abs(u)-0.0805);
            c *= 1.0-0.26*motion*glow(pilaster,0.0065);
            c += vec3(0.056,0.045,0.033)*motion*glow(pilaster-0.0055,0.0022)*(0.4+grey);
        }
        float lDepth = 0.026*motion;
        vec3 lancet;
        if (motion>0.0 && d<a*1.35) {
            vec2 lUV = vec2(u,wall.y)+stepUV*lDepth;
            vec2 lTex = stoneWall+vec2(stepUV.x*lDepth,stepUV.y*lDepth);
            lancet = lancetGlass(lUV.x,lUV.y,lTex,k,a);
            vec4 rev = windowReveal(u,wall.y,stepUV,lDepth,stoneWall,0.0,wallSign,wallAshlar,t);
            lancet *= 1.0-0.26*motion*smoothstep(-0.018,0.0,rev.w);
            lancet = mix(lancet,rev.rgb,smoothstep(0.0,0.28,motion)*(1.0-ink(rev.w,a*1.15)));
        } else {
            lancet = lancetGlass(u,wall.y,stoneWall,k,a);
        }
        c = mix(c,lancet,ink(d,a));
        if (motion>0.0 && wall.y>0.19) {
            // Carved triforium cornice / stringcourse and shadow undercut below the clerestory sill.
            float corniceShadow = smoothstep(0.214,0.246,wall.y)*(1.0-smoothstep(0.247,0.256,wall.y));
            c *= 1.0-0.44*motion*corniceShadow;
            float sillLedge = smoothstep(0.247,0.254,wall.y)*(1.0-smoothstep(0.258,0.272,wall.y));
            c += vec3(0.118,0.091,0.056)*motion*sillLedge*(0.42+grey)*(0.35+0.65*light);
        }
        if (wall.y>0.234) {
            float sillY = abs(wall.y-0.249);
            float clerestory = clerestoryOpening(u,wall.y);
            if (motion>0.0) {
                // Hood-molding shadow and warm clerestory daylight bounce across the upper masonry.
                float hood = abs(clerestory-0.011);
                c *= 1.0-0.42*motion*glow(clerestory-0.017,0.0055);
                c += vec3(0.095,0.074,0.048)*motion*wallAshlar*glow(hood,0.0024)*(0.4+0.6*light);
                vec3 clSpill = mix(vec3(0.24,0.34,0.52),vec3(0.86,0.62,0.30),0.55+0.25*wallSign);
                float spillZone = glow(max(0.0,clerestory),0.042)*smoothstep(0.234,0.268,wall.y);
                c += clSpill*spillZone*motion*(0.032+0.095*light)*(0.45+0.55*grey);
            }
            float cDepth = 0.032*motion;
            vec3 upper;
            if (motion>0.0 && clerestory<a*1.35) {
                vec2 cUV = vec2(u,wall.y)+stepUV*cDepth;
                vec2 cTex = stoneWall+vec2(stepUV.x*cDepth,stepUV.y*cDepth);
                upper = clerestoryGlass(cUV.x,cUV.y,cTex,a,t,wallSign,motion);
                vec4 cRev = windowReveal(u,wall.y,stepUV,cDepth,stoneWall,1.0,wallSign,wallAshlar,t);
                upper *= 1.0-0.22*motion*smoothstep(-0.014,0.0,cRev.w);
                upper = mix(upper,cRev.rgb,smoothstep(0.0,0.28,motion)*(1.0-ink(cRev.w,a*1.15)));
            } else {
                upper = clerestoryGlass(u,wall.y,stoneWall,a,t,wallSign,motion);
            }
            c = mix(c,upper,ink(clerestory,a));
            c += vec3(0.084,0.062,0.049)*wallAshlar*(glow(sillY,0.0018)+glow(clerestory-0.005,0.0021));
            if (motion>0.0 && wall.y>0.41) {
                // Pointed side-aisle formeret wall-arch and vault springer shadow meeting the ceiling at y = 0.583.
                float formeretSide = length(vec2(abs(u)+0.046,max(0.0,wall.y-0.445)))-0.126;
                c *= 1.0-0.38*motion*glow(formeretSide-0.009,0.006);
                c += vec3(0.094,0.073,0.049)*motion*(0.45+grey)*glow(abs(formeretSide),0.0034)*(0.38+0.62*light);
                float ceilingOcc = smoothstep(0.515,0.615,wall.y);
                c *= 1.0-0.56*motion*ceilingOcc;
            }
        }
        c += vec3(0.089,0.068,0.047)*glow(d-0.006,0.004);
    }
    return vec4(c,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
