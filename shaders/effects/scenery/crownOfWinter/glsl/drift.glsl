#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float curtain;
uniform float braid;
uniform float power;
uniform float beacon;
uniform float ripples;
uniform float wind;
uniform float snow;
uniform float focus;
uniform highp sampler2D weatherTex;
uniform highp sampler2D lakeTex;
out vec4 fragColor;

float phaseAngle() {
    return 6.28318530718*fract(time);
}

float zoom() {
    return mix(1.083,1.346,approach);
}

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

float rigDivide(float d) {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

float rigMotion() {
    float shift = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    float arc = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    arc = max(arc,length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0)));
    return smoothstep(0.0,0.76,max(shift,max(arc,abs(rigFov()-1.0))));
}

vec3 rigEye() {
    vec3 pos = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.8);
    // The authored horizon sits on the water. Leave the surface
    // gradually and retain a little clearance on low tracking moves.
    float under = min(0.0,pos.y);
    pos.y = max(0.0,pos.y)+rigMotion()*(0.31+0.43*exp(under*2.31));
    // Cross the snow banks above their trees. Follow the same
    // travel offset as the near shore and leave the channel clear.
    vec2 bank = pos.xz+vec2((travel-0.5)*1.16,0.0);
    float radius = length(bank);
    float coast = max(abs(bank.x)-1.36-0.204*abs(bank.y-0.84),-bank.y-4.29);
    float canopy = smoothstep(3.25,5.08,radius)*(1.0-smoothstep(11.45,13.5,radius));
    float ground = rigMotion()*(0.46+2.94*canopy)*smoothstep(-1.32,-0.24,coast);
    float lift = max(0.0,ground-pos.y);
    pos.y += lift*lift/(lift+0.032);
    // Rise over the roofs when crossing the island.
    float lateral = min(1.0,resolution.x/(1.14*resolution.y));
    vec2 q = (pos.xz-vec2(0.0,16.0))/(16.0*mix(1.083,1.346,approach));
    q.x += (-0.003+0.233*(travel-0.5))*lateral;
    float outerWall = 1.0-smoothstep(0.94,1.41,max(abs(q.x)/0.352,abs(q.y)/0.182));
    float keep = 1.0-smoothstep(0.0,1.0,length((q-vec2(0.037,0.062))/vec2(0.346,0.267)));
    float rise = max(0.0,outerWall*(0.217+0.337*keep)*16.0*mix(1.083,1.346,approach)-pos.y);
    pos.y += rise*rise/(rise+0.086);
    return pos;
}

vec3 rigRay(vec2 screenPos) {
    return rigDirection(vec3(screenPos * rigFov() + vec2(0.0,0.0),1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Intersect the program ray with each authored layer in its own depth plane.
vec2 rigAtDepth(vec2 screenPos, float distanceZ) {
    if (!rigChanged()) { return screenPos; }
    vec3 eyePos = rigEye();
    vec3 dir = rigRay(screenPos);
    float travelZ = (distanceZ*1.0-eyePos.z)/rigDivide(dir.z);
    if (travelZ<=0.0) { return vec2(8.0); }
    return (eyePos.xy+travelZ*dir.xy)/distanceZ-vec2(0.0,0.0);
}

vec2 rigDistant(vec2 screenPos) {
    if (!rigChanged()) { return screenPos; }
    vec3 dir = normalize(rigRay(screenPos));
    float horizontal = length(dir.xz);
    float azimuth = 0.0;
    if (horizontal>0.00001) { azimuth = atan(dir.x,dir.z); }
    vec2 dome = vec2(azimuth,dir.y/max(0.17,horizontal));
    float facing = dir.z/max(0.00001,horizontal);
    return mix(dome,dir.xy/max(0.081,dir.z),smoothstep(0.19,0.52,facing)*smoothstep(0.13,0.35,horizontal));
}

vec2 projectView(vec2 pixel) {
    float span = max(1.0,1.03*resolution.y/resolution.x);
    return (pixel-vec2(0.5,0.211+0.052*altitude)*resolution)*span/resolution.y;
}
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}


vec4 field(vec2 p) {
    vec2 g = fract(p)*512.0;
    ivec2 i = ivec2(floor(g));
    ivec2 j = (i+ivec2(1)) & ivec2(511);
    vec2 f = fract(g);
    return mix(mix(texelFetch(weatherTex,i,0),texelFetch(weatherTex,ivec2(j.x,i.y),0),f.x),
               mix(texelFetch(weatherTex,ivec2(i.x,j.y),0),texelFetch(weatherTex,j,0),f.x),f.y);
}

// Intersect a rounded granite core with oblique fracture planes. The
// snow line follows their inclination and recedes at the wet undercut.
vec4 graniteBlock(vec2 p, float seed, float aa) {
    vec2 v = vec2(p.x+(0.44*seed-0.2)*p.y,p.y+(0.59*seed-0.25)*p.x);
    if (max(abs(v.x),abs(v.y))>1.16) { return vec4(0.0); }
    vec2 sc = v+vec2(seed*9.7,seed);
    vec3 vent = field(sc*vec2(0.29,0.26)).rgb;
    vec3 seam = field(sc*vec2(0.64,0.49)).rgb;
    vec2 a = v+0.21*(vent.rg-vec2(0.5))+0.106*(seam.rg-vec2(0.5));
    float core = 1.0-dot(a*a,a*a);
    float edge = max(-core*0.28,dot(abs(a),vec2(0.81,0.66))-1.08);
    if (edge>=aa) { return vec4(0.0); }
    float depth = sqrt(max(0.0,core));
    vec3 n = vec3(2.0*a*a*a,depth);
    vec3 front = vec3(0.97-1.91*seed,0.47-0.86*seed,1.0);
    float z = 0.72-dot(front.xy,a);
    if (z<depth) { depth = z; n = front; }
    vec3 top = vec3(0.98*seed-0.48,1.0,0.52);
    z = (0.9-dot(top.xy,a))/top.z;
    if (z<depth) { depth = z; n = top; }
    vec3 cut = vec3(sign(a.x),0.44*(seed-0.8),0.46);
    z = (0.95-dot(cut.xy,a))/cut.z;
    if (z<depth) { depth = z; n = cut; }
    edge = max(edge,-0.63*depth);
    n = normalize(n+vec3(0.49*(vent.rg-vec2(0.5)),0.001));
    float sunlight = smoothstep(-0.38,0.73,dot(n,vec3(0.77,0.56,0.27)));
    vec2 fracture = field(sc*vec2(1.26,0.95)+vec2(0.047*depth)).rg;
    float mica = 0.058+0.56*seam.r+0.75*fracture.x+0.26*vent.g;
    float fissure = smoothstep(0.0,0.13,abs(fracture.y-0.5));
    float flake = smoothstep(0.64,0.83,0.74*fracture.x+0.31*seam.r);
    float shelf = smoothstep(0.298,0.56,n.y+0.9*a.y+0.62*(seam.g-0.5)+0.64*(fracture.x-0.5));
    shelf = max(shelf,smoothstep(0.53,0.79,a.y+0.18*(vent.g-0.5)));
    vec3 rock = mix(vec3(0.009,0.016,0.026),vec3(0.096,0.117,0.147),sunlight)*mica*(0.49+0.51*fissure);
    vec3 coat = mix(vec3(0.084,0.149,0.237),vec3(0.45,0.58,0.72),sunlight)*(0.67+0.34*vent.r+0.2*seam.r);
    vec3 color = mix(rock,coat,max(shelf,flake*0.6));
    color *= (0.44+0.56*smoothstep(-0.94,-0.38,a.y))*(0.62+0.38*smoothstep(0.0,0.42,depth));
    float snowLap = 1.0-smoothstep(-0.83,-0.29,a.y+0.36*(seam.r-0.5));
    color = mix(color,coat*0.82,snowLap);
    return vec4(color,1.0-smoothstep(-aa,aa,edge));
}

vec4 pineCrown(float nx, float lateral, float ny, float height, float stepX, float idx, float k, float seed, float ph, float aa, float side, float sway) {
    vec3 frostTint = mix(vec3(0.115, 0.22, 0.34), vec3(0.18, 0.44, 0.48), 0.32 * power);
    vec3 moonSnow = vec3(0.56, 0.76, 0.92);
    vec2 limb = vec2(nx, ny);
    vec3 twig = field(limb * vec2(1.41, 3.24) + vec2(seed, k)).rgb;
    vec3 spray = field(limb * vec2(3.16, 6.87) + vec2(k, seed)).rgb;
    float taper = max(0.008, 1.0 - ny);
    float outwards = lateral / (0.111 + taper);
    float heightPx = aa / max(height, aa);
    float filterWidth = aa / stepX;
    float sidePhase = smoothstep(-0.032, 0.032, nx);
    float order = 11.4 + 4.4 * seed;
    float bend = (3.85 - 2.56 * outwards) * outwards;
    float along = ny * order + 0.24 * sidePhase + 1.02 * (twig.r - 0.5) + bend * (0.72 + 0.42 * seed);
    along += 0.9 * (spray.r - 0.5) + 0.077 * wind * sin(ph * 2.0 + ny * 12.0) * outwards;
    float row = floor(along);
    float tuft = hashCell(ivec2(vec2(row + 1.0, idx + 91.0 + 28.0 * k)));
    float angle = fract(along) - 0.48;
    float plume = 1.0 - smoothstep(0.04, 0.51, abs(angle));
    float fringe = 0.33 * (spray.r - 0.48) + 0.094 * (twig.r - 0.46);
    float reach = 0.114 + 0.098 * tuft + 0.214 * plume + fringe;
    float outer = (reach + 0.064 * spray.b) * taper;
    outer = min(outer, 0.47 - abs(sway));
    float crown = smoothstep(-filterWidth, filterWidth, outer - lateral);
    float lower = smoothstep(0.034, 0.079, ny + 0.023 * twig.r);
    float spine = 1.0 - smoothstep(-filterWidth, filterWidth, lateral - 0.022 * taper - 0.003);
    float cover = max(crown * lower, spine) * (1.0 - smoothstep(1.0 - heightPx * 1.4, 1.0, ny));

    // Lush dark pine-needle base + thick tufted moonlit snow pillow resting on upper face of each drooping bough
    float boughTop = smoothstep(-0.04, 0.24, angle) * (1.0 - smoothstep(0.28, 0.47, angle));
    float snowPillow = boughTop * smoothstep(0.22, 0.58, 0.52 * spray.r + 0.48 * twig.r + 0.12 * ny);
    float towards = smoothstep(-0.18, 0.14, -nx * sign(side));
    float rim = exp(-28.0 * abs(lateral - outer)) * (0.45 + 0.55 * towards) * lower;
    vec3 pineCol = vec3(0.008, 0.028, 0.034) * (0.65 + 0.65 * spray.g);
    vec3 snowBough = mix(frostTint * 1.15, moonSnow, 0.35 + 0.55 * towards);
    float snowAmt = clamp(snowPillow * (0.72 + 0.48 * towards) + rim * (0.28 + 0.42 * plume), 0.0, 1.0);
    vec3 tree = mix(pineCol, snowBough, snowAmt * (0.45 + 0.35 * twig.r) / (1.0 + 0.22 * k));
    return vec4(tree,cover);
}

float crystal(vec2 delta, vec2 jitter, float z, float seed, float ph, float dist, float aa) {
    float size = 0.0012*(0.3+2.7*jitter.y)/z;
    float blur = 0.005*abs(1.0/z-1.0/(0.63+focus*8.0));
    float r2 = size*size+blur*blur+aa*aa*0.48;
    float energy = exp(-dot(delta,delta)/r2)*size*size/r2;
    // Resolve a faceted ice crystal only when it spans several pixels
    // near the focus plane. Out-of-focus flakes keep their soft halo.
    if (z<1.24 && size>2.1*aa && energy>0.0002) {
        float angle = ph*(1.0+floor(2.9*jitter.x))+42.0*seed;
        vec2 axis = vec2(cos(angle),sin(angle));
        vec2 local = abs(vec2(dot(delta,axis),dot(delta,vec2(-axis.y,axis.x))));
        float spoke = min(local.y,abs(0.8660254*local.x-0.5*local.y));
        float line = 1.0-smoothstep(0.0,aa+0.45*blur+0.12*size,spoke);
        float weight = smoothstep(2.1,3.8,size/aa)*(1.0-smoothstep(0.31,1.13,blur/size));
        energy *= 1.0+weight*(1.91*line-0.54);
    }
    energy *= 0.75+0.24*sin(3.0*ph+seed*400.0);
    energy *= smoothstep(0.0,0.02,0.164*snow-seed)*smoothstep(0.0,0.7,dist-z);
    return energy;
}

vec4 authoredDrift(vec2 pixel) {
    vec2 p = projectView(pixel);
    vec2 sensor = p;
    vec4 scene = texelFetch(lakeTex,ivec2(pixel),0);
    vec3 col = scene.rgb;
    float dist = scene.a;
    float ph = phaseAngle();
    float aa = max(1.0,1.03*resolution.y/resolution.x)/resolution.y;
    // Track the near banks independently of the palace and the far ridges.
    for (int j = 0; j<3; j++) {
        float k = float(j);
        p = rigAtDepth(sensor,3.67-1.02*k);
        if (p.y>4.0) { continue; }
        float side = abs(p.x+(travel-0.5)*(0.31+0.19*k));
        float ground = -0.29-0.092*k+0.426*smoothstep(0.218+0.11*k,0.962,side);
        float stepX = 0.104+0.09*k;
        float pan = (travel-0.5)*(0.31+0.19*k);
        float x = (p.x+pan)/stepX+1.65+0.9*k;
        float idx = floor(x);
        float seed = hashCell(ivec2(vec2(idx+75.0,k+9.0)));
        if (side<0.15 && p.y>-0.20) { continue; }
        float rough = field(vec2((p.x+pan)*1.12,0.6+k*0.32)).r;
        float bank = ground+0.024*sin(13.0*sqrt(side*side+0.0004)+3.0*k)+0.056*(rough-0.5);
        float baseX = (idx+0.5-1.65-0.9*k)*stepX-pan;
        float width = abs(baseX+pan);
        float height = (0.21+0.333*seed+0.087*k)*smoothstep(0.359+0.088*k,0.94,width);
        float rootLine = -0.29-0.092*k+0.426*smoothstep(0.218+0.11*k,0.962,width);
        rootLine += 0.024*sin(13.0*sqrt(width*width+0.0004)+3.0*k);
        rootLine += 0.056*(field(vec2((baseX+pan)*1.12,0.6+k*0.32)).r-0.5);
        if (width<0.48+0.11*k || rootLine< -0.32) { height = 0.0; }
        float ny = (p.y-rootLine)/max(0.002,height);
        // Skip stunted crowns whose stacked branches collapse into horizontal dashes.
        if ((ny>1.0 || ny<0.0 || height<0.6*stepX) && p.y>bank) { continue; }
        // Work in bending branch coordinates. The bark, spray and cornices
        // ride with their bough, rather than scrolling with the camera.
        float nx = fract(x)-0.5;
        nx += 0.042*wind*sin(13.0*seed+ph)*clamp(ny,0.0,1.0);
        float cover = 1.0;
        vec3 tree = vec3(0.001,0.005,0.016);

        vec3 moonSnow = vec3(0.56, 0.76, 0.92);
        if (p.y < bank) {
            // Craggy Arctic granite boulders blanketed in crisp moonlit snowdrifts with icy ledge rims
            vec2 surface = vec2((p.x + pan) * 1.65, p.y * 3.1) + vec2(k * 0.43, 0.17);
            vec3 hummock = field(surface).rgb;
            vec3 powder = field(surface * 4.5).rgb;
            float crag = field(surface * 9.2 + vec2(0.31, 0.71)).r;
            float edge = bank - p.y;
            float rockFace = smoothstep(0.015, 0.092, edge) * smoothstep(0.23, 0.56, hummock.g + 0.68 * (crag - 0.5));
            float snowDrift = exp(-21.0 * edge) * (0.34 + 0.87 * powder.x) + (1.0 - rockFace) * smoothstep(0.32, 0.64, hummock.r + 0.18 * powder.r);
            snowDrift = clamp(snowDrift, 0.0, 1.0);
            float rim = exp(-140.0 * edge);
            // Subtle vertical icicle teeth clinging beneath rocky bank overhangs
            float icicleTooth = smoothstep(0.58, 0.88, field(vec2((p.x + pan) * 34.0 + k * 5.0, 0.19)).r);
            float icicle = exp(-42.0 * abs(edge - 0.022)) * icicleTooth * smoothstep(0.45, 0.78, hummock.g);
            vec3 granite = vec3(0.016, 0.032, 0.056) * (0.55 + 0.85 * crag);
            float lit = smoothstep(0.05,0.96,0.56+0.36*clamp((-p.x-pan)*3.2,-1.0,1.0)+0.46*(hummock.g-0.5)-3.7*edge);
            vec3 snowCol = mix(vec3(0.045,0.11,0.21),moonSnow,0.09+0.8*lit+0.15*powder.r);
            tree = mix(granite, snowCol, snowDrift) / (1.0 + 0.24 * k);
            float stripes = field(vec2((p.x+pan)*2.39+0.6*hummock.r,p.y*10.2+0.52*hummock.g)).r;
            tree *= 0.68+0.62*stripes;
            tree += moonSnow * (0.48 * rim + 0.38 * icicle) / (1.0 + 0.28 * k);
        } else {
            vec4 bough = pineCrown(nx,abs(nx),ny,height,stepX,idx,k,seed,ph,aa,baseX+pan,nx-(fract(x)-0.5));
            tree = bough.rgb;
            cover = bough.a;
        }
        col = mix(col, tree, cover);
        if (cover > 0.5) { dist = 3.67 - 1.02 * k; }
    }
    if (rigChanged() || p.y<0.046) {
        for (int i = 0; i<3; i++) {
            float k = float(i);
            p = rigAtDepth(sensor,3.72-0.96*k);
            if (p.y>=0.046) { continue; }
            float pitch = 0.214-0.077*k;
            float bankX = p.x+(travel-0.5)*0.31;
            float x = bankX+(travel-0.5)*(0.016+0.009*k);
            float u = x/pitch+0.26+0.39*k;
            float id = floor(u);
            float center = (id+0.24-0.39*k)*pitch;
            float salt = hashCell(ivec2(vec2(94.0+id,57.0+k)));
            float r = abs(center);
            float shore = smoothstep(0.37,0.56,abs(bankX));
            if (shore<=0.0 || r>0.932+0.033*k) { continue; }
            float base = -0.179-0.043*k+0.148*smoothstep(0.42,1.0,r)+0.056*(salt-0.5);
            float radius = (0.083-0.029*k)*(0.58+0.65*salt);
            vec2 v = vec2((fract(u)-0.5)*2.61,(p.y-base)/radius);
            if (abs(v.y)>1.16) { continue; }
            vec4 stone = graniteBlock(v,salt,aa/radius);
            float blend = smoothstep(-0.86,-0.38,v.y)*(1.0-smoothstep(0.59,0.98,v.y));
            float cover = stone.a*shore*blend*smoothstep(0.03,0.14,base+0.15-p.y);
            col = mix(col,stone.rgb,cover);
            if (cover>0.5) { dist = 3.72-0.96*k; }
        }
    }
    // Independent snow planes. Wrap stable identities by one storm period.
    if (snow>0.0) {
        for (int j = 0; j<13; j++) {
            float k = float(j);
            float z = 0.41+0.089*k*k;
            if (z>=dist) { continue; }
            p = rigAtDepth(sensor,z);
            if (p.y>4.0) { continue; }
            float pitch = 0.109+0.067*sin(k*2.41)*0.65+0.015*k;
            float sweep = 8.0*fract(time);
            vec2 q = (p*z+vec2(0.56*travel,altitude*0.08))/pitch;
            q += vec2(-sweep-0.86*wind+0.26*sin(4.1*p.y+ph+k),2.0*sweep+0.25*cos(ph-1.7*k));
            vec2 id = floor(q);
            float cycle = floor(id.y/16.0);
            id.x += 8.0*cycle;
            id.y -= 16.0*cycle;
            id.y += 99.0*k;
            float seed = hashCell(ivec2(id));
            if (seed>0.164*snow) { continue; }
            vec2 jitter = vec2(hashCell(ivec2(id+vec2(14.0))),hashCell(ivec2(id+vec2(83.0))));
            vec2 delta = (fract(q)-vec2(0.18)-0.64*jitter)*pitch/z;
            float energy = crystal(delta,jitter,z,seed,ph,dist,aa);
            col += vec3(0.81,1.15,1.41)*energy;
        }
    }
    return vec4(col,dist);
}

// Follow the fjord around its two shoulders and the sheltered rear cove.
// The banks dip below the water again before the citadel's reef.
float bankHeight(vec2 p) {
    float reach = abs(p.x)-1.36-0.204*abs(p.y-0.84);
    reach += 0.16*sin(1.62*p.y+0.34*p.x)+0.071*sin(2.83*p.y-0.57*p.x);
    float recess = -p.y-4.29+0.54*sin(p.x*1.32);
    float coast = min(10.91-length(p),max(reach,recess));
    if (coast< -0.68) { return -0.18; }
    vec3 rough = field(0.129*p+vec2(0.17,0.45)).rgb-vec3(0.5);
    coast += 0.33*rough.r+0.13*rough.b;
    float shelf = smoothstep(-0.40,0.36,coast);
    float mound = smoothstep(0.0,2.43,coast);
    float inland = smoothstep(3.61,6.73,length(p));
    float cap = 0.088+inland*0.54;
    return -0.18+shelf*(0.316+0.093*rough.g)+mound*(cap+inland*(0.147*rough.r+0.083*rough.b));
}

// Keep the granite, snow and hanging icicles fixed to the slope.
vec3 bankLight(vec3 p) {
    vec2 edge = vec2(0.019,0.0);
    vec3 n = normalize(vec3(bankHeight(p.xz-edge)-bankHeight(p.xz+edge),0.038,
                            bankHeight(p.xz-edge.yx)-bankHeight(p.xz+edge.yx)));
    vec2 surface = p.xz*vec2(0.51,0.86)+vec2(0.71,1.16)*p.y;
    vec3 hummock = field(surface).rgb;
    vec3 powder = field(surface*4.5).rgb;
    float crag = field(surface*9.2+vec2(0.31,0.71)).r;
    float face = smoothstep(0.03,0.37,1.0-n.y+0.39*(crag-0.5));
    float rim = exp(-58.0*abs(p.y-0.092));
    float icicle = exp(-43.0*abs(p.y-0.055))*smoothstep(0.58,0.88,powder.g);
    float ridge = smoothstep(0.016,0.16,p.y+0.092*(powder.b-0.5));
    float drift = (1.0-face)*smoothstep(0.18,0.54,hummock.r+0.18*powder.r);
    vec3 granite = vec3(0.016,0.032,0.056)*(0.55+0.85*crag);
    float lit = smoothstep(0.08,0.98,dot(n,vec3(0.56,0.43,0.41))+0.49*(hummock.g-0.5));
    vec3 moonSnow = vec3(0.56,0.76,0.92);
    vec3 coat = mix(vec3(0.045,0.11,0.21),moonSnow,0.08+0.61*lit+0.15*powder.r);
    float stripes = field(vec2(surface.x*2.39+0.6*hummock.r,p.y*10.2+0.52*hummock.g)).r;
    vec3 rock = mix(granite,coat,drift*(0.28+0.72*ridge))*(0.68+0.62*stripes);
    return rock+moonSnow*(0.18*rim+0.33*icicle)*(0.24+0.76*face);
}

vec4 shoreBoulder(vec3 eye, vec3 ray, vec3 center, float seed, float aa, vec4 scene) {
    float radius = 0.081+0.166*seed;
    vec3 size = radius*vec3(1.0,0.56+0.47*seed,0.81);
    vec3 p = (eye-center)/size;
    vec3 d = ray/size;
    float t = -dot(p,d)/dot(d,d);
    vec3 closest = p+t*d;
    float chord = (1.0-dot(closest,closest))/dot(d,d);
    if (chord<=0.0) { return scene; }
    float hit = t-sqrt(chord);
    if (hit<=0.0) { hit = t+sqrt(chord); }
    if (hit<=0.0 || hit>=scene.a) { return scene; }
    vec3 q = p+hit*d;
    vec2 face = 0.79*q.xy+vec2(0.36,0.21)*q.z;
    vec4 stone = graniteBlock(face,seed,aa*hit/radius);
    float rim = smoothstep(0.0,0.42,q.y);
    vec3 base = mix(vec3(0.019,0.033,0.053),vec3(0.31,0.46,0.58),rim);
    vec3 granite = mix(base,stone.rgb,stone.a);
    float light = 0.64+0.47*max(0.0,dot(q,vec3(0.51,0.74,-0.41)));
    return vec4(granite*light,hit);
}

// Trace a bent conifer through a single horizontal cell. Successive
// radial samples resolve gaps between neighboring snow-covered boughs.
vec4 shorePine(vec3 eye, vec3 ray, vec3 root, float width, float height, vec2 key, float seed, vec2 span, float ph, float aa, vec4 scene) {
    float start = span.x;
    float stop = min(scene.a,span.y);
    if (abs(ray.y)>0.000001) {
        float toe = (root.y-eye.y)/ray.y;
        float tip = (root.y+height-eye.y)/ray.y;
        start = max(start,min(toe,tip));
        stop = min(stop,max(toe,tip));
    } else if (eye.y<root.y || eye.y>root.y+height) { return scene; }
    if (stop<=start) { return scene; }
    float lean = 0.042*wind*sin(13.0*seed+ph);
    vec3 u = (eye-root)/vec3(width,height,width);
    vec3 v = ray/vec3(width,height,width);
    u.x += lean*u.y;
    v.x += lean*v.y;
    float middle = clamp(-dot(u.xz,v.xz)/max(0.0000001,dot(v.xz,v.xz)),start,stop);
    vec3 core = u+middle*v;
    if (dot(core.xz,core.xz)>0.25) { return scene; }
    vec4 best = scene;
    float opacity = 0.0;
    for (int j = 0; j<13; j++) {
        float t = mix(start,stop,(float(j)+0.5)/12.0);
        if (j==12) { t = middle; }
        vec3 local = u+t*v;
        float ny = clamp(local.y,0.0,1.0);
        float radial = length(local.xz);
        float footprint = aa*t;
        if (radial>min(0.49,0.65*(1.0-ny)+0.008)+footprint/width) { continue; }
        vec4 branch = pineCrown(local.x,radial,ny,height,width,key.x,2.0*fract(0.31*key.y),seed,ph,footprint,root.x,lean*ny);
        if (branch.a>opacity) {
            float light = 0.84+0.31*local.x-0.56*local.z;
            best = vec4(branch.rgb*light,t);
            opacity = branch.a;
            if (opacity>0.985) { break; }
        }
    }
    best = vec4(mix(scene.rgb,best.rgb,opacity),best.a);
    if (opacity<0.5) { best.a = scene.a; }
    return best;
}

// Traverse the shoreline grid from front to back, clipping to the lake
// depth and to the volume enclosing the submerged edges of the banks.
vec4 shore(vec3 cameraPos, vec3 ray, float ph, float aa, vec4 scene) {
    vec3 eye = cameraPos+vec3((travel-0.5)*1.16,0.0,0.0);
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    vec3 lower = (vec3(-12.0,-0.22,-12.0)-eye)*inv;
    vec3 upper = (vec3(12.0,3.61,12.0)-eye)*inv;
    vec3 entry = min(lower,upper);
    vec3 leave = max(lower,upper);
    float start = max(max(entry.x,entry.y),max(0.005,entry.z));
    float stop = min(min(leave.x,leave.y),min(scene.a,leave.z));
    if (start>=stop) { return scene; }
    float width = 0.584;
    vec3 initial = eye+start*ray;
    vec2 grid = initial.xz/width;
    vec2 cell = floor(grid);
    vec2 direction = 2.0*step(vec2(0.0),ray.xz)-vec2(1.0);
    vec2 stride = width*abs(inv.xz);
    vec2 nextT = vec2(start)+(vec2(0.5)+direction*(vec2(0.5)-fract(grid)))*stride;
    float previous = initial.y-bankHeight(initial.xz);
    vec4 surface = scene;
    for (int n = 0; n<86; n++) {
        float crossing = min(nextT.x,nextT.y);
        float endT = min(stop,crossing);
        vec3 last = eye+endT*ray;
        if (min(last.y,eye.y+start*ray.y)<1.04) {
            float lo = start;
            for (int s = 1; s<=3; s++) {
                float hi = mix(start,endT,float(s)/3.0);
                vec3 p = eye+hi*ray;
                float gap = p.y-bankHeight(p.xz);
                if ((previous>=0.0)!=(gap>=0.0)) {
                    for (int m = 0; m<7; m++) {
                        float mid = 0.5*(lo+hi);
                        vec3 q = eye+mid*ray;
                        if ((q.y>=bankHeight(q.xz))==(previous>=0.0)) { lo = mid; }
                        else { hi = mid; }
                    }
                    surface = vec4(bankLight(eye+hi*ray),hi);
                    break;
                }
                previous = gap;
                lo = hi;
            }
        } else { previous = 1.0; }
        vec2 key = cell+vec2(75.0,9.0);
        float seed = hashCell(ivec2(key));
        vec2 jitter = vec2(hashCell(ivec2(key+vec2(35.0,19.0))),hashCell(ivec2(key+vec2(71.0,24.0))));
        vec2 anchor = (cell+vec2(0.5)+0.14*(jitter-vec2(0.5)))*width;
        float ground = bankHeight(anchor);
        float radial = length(anchor);
        vec3 root = vec3(anchor.x,ground,anchor.y);
        float growth = smoothstep(0.046,0.19,ground)*smoothstep(3.71,5.39,radial);
        float height = (1.11+1.31*seed)*growth;
        if (height>0.32 && jitter.y>0.13) {
            surface = shorePine(eye,ray,root,0.84*width,height,cell,seed,vec2(start,endT),ph,aa,surface);
        } else if (ground> -0.151 && ground<0.212 && jitter.x>0.31) {
            surface = shoreBoulder(eye,ray,root,seed,aa,surface);
        }
        if (surface.a<=endT || endT>=stop) { break; }
        vec2 advance = step(nextT,vec2(crossing));
        cell += advance*direction;
        nextT += advance*stride;
        start = endT;
    }
    return surface;
}

// Follow the falling, wind-driven lattice in world space. Advancing
// a full storm period moves the lattice an integer number of cells.
vec3 blizzard(vec3 eye, vec3 ray, float dist, float ph, float aa) {
    float pitch = 0.223;
    float sweep = 8.0*fract(time);
    vec3 offset = vec3(-sweep-0.86*wind+0.26*sin(ph),2.0*sweep+0.25*cos(ph),0.23*sin(2.0*ph));
    vec3 grid = (eye+vec3(0.56*travel,0.08*altitude,0.0))/pitch+offset;
    vec3 cell = floor(grid);
    vec3 direction = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    vec3 stride = vec3(pitch)/max(abs(ray),vec3(0.0000001));
    vec3 nextT = (vec3(0.5)+direction*(vec3(0.5)-fract(grid)))*stride;
    vec3 pole = vec3(0.0,1.0,0.0);
    if (abs(ray.y)>0.99999) { pole = vec3(0.0,0.0,1.0); }
    vec3 axis = normalize(cross(ray,pole));
    vec3 up = cross(axis,ray);
    float limit = min(dist,13.51);
    float light = 0.0;
    for (int i = 0; i<110; i++) {
        float cycle = floor(cell.y/16.0);
        vec2 id = cell.xy+cycle*vec2(8.0,-16.0)+cell.z*vec2(23.0,99.0);
        float seed = hashCell(ivec2(id));
        if (seed<0.164*snow) {
            vec2 jitter = vec2(hashCell(ivec2(id+vec2(14.0))),hashCell(ivec2(id+vec2(83.0))));
            vec3 flake = vec3(jitter,hashCell(ivec2(id+vec2(31.0,54.0))));
            vec3 flutter = vec3(sin(2.0*ph+73.0*seed),cos(ph+49.0*seed),sin(ph+31.0*seed));
            vec3 rel = (cell-grid+vec3(0.24)+0.52*flake+0.053*flutter)*pitch;
            float t = dot(ray,rel);
            if (t>0.083 && t<limit) {
                vec2 delta = vec2(dot(rel,axis),dot(rel,up));
                float fall = smoothstep(0.083,0.38,t)*(1.0-smoothstep(9.0,13.51,t));
                fall *= 1.0-smoothstep(0.026,0.041,length(delta));
                light += fall*crystal(delta/t,jitter,t,seed,ph,dist,aa);
            }
        }
        float crossing = min(nextT.x,min(nextT.y,nextT.z));
        if (crossing>=limit) { break; }
        vec3 advance = step(nextT,vec3(crossing));
        cell += advance*direction;
        nextT += advance*stride;
    }
    return vec3(0.81,1.15,1.41)*light;
}

vec4 draw(vec2 pixel) {
    if (!rigChanged()) { return authoredDrift(pixel); }
    vec2 sensor = projectView(pixel);
    vec3 eye = rigEye();
    vec3 rawRay = rigRay(sensor);
    vec3 ray = normalize(rawRay);
    float ph = phaseAngle();
    float aa = max(1.0,1.03*resolution.y/resolution.x)*rigFov()/(resolution.y*length(rawRay));
    vec4 scene = texelFetch(lakeTex,ivec2(pixel),0);
    // Clip the bank, boulders and falling snow to the physical
    // water plane even as the original lens depth blends away.
    if (ray.y<0.0) { scene.a = min(scene.a,max(0.0,eye.y)/max(0.00001,-ray.y)); }
    vec4 view = shore(eye,ray,ph,aa,scene);
    if (snow>0.0) {
        view = vec4(view.rgb+blizzard(eye,ray,view.a,ph,aa),view.a);
    }
    float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    tilt = max(tilt,length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0)));
    float changed = smoothstep(0.0,0.31,max(max(tilt,length(eye)),abs(rigFov()-1.0)));
    if (changed<1.0) { return mix(authoredDrift(pixel),view,changed); }
    return view;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
