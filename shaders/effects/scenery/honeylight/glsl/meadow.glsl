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
uniform float breeze;
uniform float opening;
uniform float sunlight;
uniform float hover;
uniform float flutter;
uniform float pollen;
uniform float focus;
in vec2 v_texCoord;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

float hash3(ivec3 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u) ^ (uint(p.z)*2798796415u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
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

float sat(float x) {
    return clamp(x,0.0,1.0);
}

float sq(float x) {
    return x*x;
}

vec2 unit(float a) {
    return vec2(cos(a),sin(a));
}

float ink(float d, float aa) {
    return 1.0-smoothstep(-aa,aa,d);
}

float glow(float r, float s) {
    return 1.0/(1.0+sq(r/s));
}

float scaleView() {
    return max(1.0/resolution.y,1.12/resolution.x);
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

vec3 rigEye() {
    if (!rigChanged()) { return vec3(0.0); }
    vec3 p = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),0.9);
    // Keep the macro lens clear of the crown and swept wings on a dolly through the bloom.
    float corridor = (1.0-smoothstep(0.445,0.759,abs(p.z-1.037)))*(1.0-smoothstep(0.62,1.26,abs(p.x-0.061)));
    float moss = (1.0-smoothstep(0.36,0.67,abs(p.z-1.0)))*(1.0-smoothstep(0.35,0.71,abs(p.x+0.82)));
    p.y = max(p.y,max(-0.59+0.82*moss,-0.59+1.25*corridor));
    if (p.y > 1.52) { p.y = 1.52+1.65*(1.0-exp(-(p.y-1.52)/1.65)); }
    return p;
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float offset = length(rigEye())/0.72;
    float turn = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))/0.765367;
    return smoothstep(0.0,1.0,max(offset,turn));
}

vec3 rigRay(vec2 screenPos) {
    vec3 right = vec3(1.0,0.0,0.0);
    vec3 up = vec3(0.0,1.0,0.0);
    vec3 forward = vec3(0.0,0.0,1.0);
    vec3 ray = rigDirection(vec3(screenPos*rigFov(),1.0),right,up,forward);
    // When the lens rises to clear the petals, keep its focus at the
    // original orbit distance. Rotate the full frame, including roll.
    vec3 raw = rigOrigin(vec3(0.0),right,up,forward,0.9);
    float lift = max(0.0,rigEye().y-max(raw.y,-0.59));
    if (lift<=0.0) { return ray; }
    vec3 aimed = rigDirection(forward,right,up,forward);
    vec3 axis = cross(up,aimed);
    float span = length(axis);
    if (span<0.00001) { return ray; }
    axis /= span;
    float pitch = lift*span/0.9;
    float cs = inversesqrt(1.0+pitch*pitch);
    return ray*cs+cross(axis,ray)*(pitch*cs)+axis*dot(axis,ray)*(1.0-cs);
}

vec2 rigAtDepth(vec2 screenPos, float distanceZ) {
    if (!rigChanged()) { return screenPos; }
    vec3 eyePos = rigEye();
    vec3 dir = rigRay(screenPos);
    float travelZ = (distanceZ*1.0-eyePos.z)/rigDivide(dir.z);
    if (travelZ<=0.0) { return vec2(8.0); }
    return (eyePos.xy+travelZ*dir.xy)/distanceZ-vec2(0.0,0.0);
}



vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
}

float magnification() {
    float ratio = resolution.x/resolution.y;
    float frame = min(max(1.12,ratio)/1.76,1.0);
    return frame*(0.92+0.17*approach);
}

vec2 flower() {
    return vec2(0.39+0.066*(breeze-0.5),-0.231+0.017*sin(12.566371*fract(time)));
}

vec2 thorax(float t) {
    return flower()+vec2(-0.575-0.119*hover,0.355+0.107*hover+0.019*sin(8.0*t));
}

// Ease the camera into the swept envelope of the wings, independent
// of the current beat, so the framing follows the bee without jitter.
float protect(float x, float limit) {
    return min(x,limit)-0.045*sq(max(0.0,1.0-abs(x-limit)/0.18));
}

vec2 meadow(vec2 pix, float distanceZ) {
    float t = 6.2831853*fract(time);
    float mag = magnification();
    vec2 track = vec2(0.149*(travel-0.5),0.069*(altitude-0.5));
    vec2 anchor = thorax(t);
    float lift = 0.345+0.064*flutter-0.102*hover+0.013*sin(7.0*t);
    track.x = anchor.x+protect(track.x-anchor.x,0.88/mag-0.548);
    track.y = anchor.y-protect(anchor.y-track.y,0.5/mag-lift);
    return rigAtDepth(view(pix),distanceZ)/mag+track;
}

// A curved stalk is tangent to the opening turn of an Archimedean spiral.
// Test both turns and the tip to keep the contour continuous across the angle wrap.
vec3 fiddle(vec3 base, vec2 v, float size, float softness, float id) {
    vec2 p = v/size;
    if (abs(p.x)>2.56 || p.y>1.88) { return base; }
    float s = min(0.0,p.y);
    float bend = 1.0+0.47*sin(s*0.9)-0.302*sin(s*1.65);
    float ds = length(vec2(p.x-bend,max(0.0,p.y)));
    float a = atan(p.y,p.x+1e-8);
    float r = length(p);
    float turn = a;
    if (a<0.0) { turn += 6.2831853; }
    float u = turn;
    if (abs(r-(1.0-0.076*turn))>abs(r-(0.522478-0.076*turn))) { u += 6.2831853; }
    float dr = r-(1.0-0.076*u);
    float spiral = abs(dr);
    float x = p.x-bend;
    float phi = 8.0*s;
    if (spiral<ds) { x = dr; phi = 8.0*u-0.304*u*u; }
    float core = length(p-vec2(0.04495,0.0));
    float dist = min(min(spiral,ds),core);
    float barb = 0.5+0.5*sin(phi*3.17+id)*smoothstep(0.29,0.43,r);
    float fuzz = noise2(p*21.0+vec2(id));
    float fiber = noise2(p*6.6);
    float width = 0.142+0.036*barb+0.093*sq(fuzz)+0.027*fiber;
    float soft = softness/size;
    float n = x/width;
    float lit = -0.548*n;
    if (spiral<ds) { lit = n*sin(a-0.58); }
    float coreK = smoothstep(0.29,0.448,r);
    dist = mix(core,dist,coreK);
    float outD = dist-width;
    float mask = ink(outD,soft);
    lit = mix((p.y-0.5*p.x)/width,lit,coreK);
    float edge = glow(outD+0.058,0.078+soft*0.26);
    vec3 fern = mix(vec3(0.005,0.009,0.001),vec3(0.143,0.165,0.011),smoothstep(-0.18,1.0,lit+0.54*fiber));
    fern += vec3(0.307,0.162,0.013)*edge*(0.29+sq(fuzz)+0.43*fiber)*smoothstep(-0.77,0.91,lit);
    fern += vec3(0.047,0.022,0.005)*sq(fiber);
    return mix(base,fern,smoothstep(-1.03,-0.19,v.y)*mask*(1.0-smoothstep(1.63,1.88,p.y))*(1.0-smoothstep(2.22,2.56,abs(p.x))));
}

vec3 thicket(vec3 color, vec2 p, float t) {
    vec2 q = p-vec2(0.067*(travel-0.5),0.061*(altitude-0.5));
    float wave = sin(2.0*t+q.y*5.0);
    q.x += 0.035*(breeze-0.5)+wave*0.009;
    vec3 c = color;
    float soft = 0.011+0.012*focus;
    if (q.x>0.017) {
        c = fiddle(c,vec2(0.669-q.x,q.y-0.361),0.109,soft,18.2);
        c = fiddle(c,q-vec2(0.409,0.343),0.066,soft*0.78,3.4);
        c = fiddle(c,vec2(0.826-q.x,q.y-0.114),0.15,soft,0.1);
    }
    if (q.x< -0.28) {
        c = fiddle(c,q-vec2(-0.827,-0.132),0.093,0.006+0.007*focus,1.6);
        c = fiddle(c,vec2(-0.602-q.x,q.y+0.278),0.048,0.007,5.7);
    }
    return c;
}

// Triplanar directional fbm stays smooth at 180 degrees and both poles.
float fbmDir(vec3 d, float scale, vec2 drift) {
    vec3 w = d*d;
    w /= max(0.0001,w.x+w.y+w.z);
    float a = fbm((d.xy+vec2(0.19*d.z,-0.13*d.z))*scale+drift+vec2(11.3,4.7));
    float b = fbm((d.zy+vec2(0.17*d.x,0.11*d.x))*scale+drift+vec2(37.1,19.4));
    float c = fbm((d.xz+vec2(-0.15*d.y,0.21*d.y))*scale+drift+vec2(71.9,53.2));
    return w.z*a+w.x*b+w.y*c;
}

// 3D shell bokeh evaluates a full 2x2x2 lattice neighborhood with jitter in
// [0.25, 0.75] and radius cutoff 0.648 (< 0.75 neighbor floor), so even large
// softly defocused foliage discs never clip at cell walls across 360 degrees.
vec3 bokehShell(vec3 pos, float cellScale, float radiusScale, float blurAmt, float sunFacing, float elev, float gapMask, float t, float layerId) {
    vec3 q = pos*cellScale+vec3(17.3*layerId+4.7,41.7*layerId+11.3,29.1*layerId+6.9);
    vec3 baseCell = floor(q-vec3(0.5));
    vec3 acc = vec3(0.0);
    for (int iz = 0; iz < 2; iz++) {
        for (int iy = 0; iy < 2; iy++) {
            for (int ix = 0; ix < 2; ix++) {
                vec3 cell = baseCell+vec3(float(ix),float(iy),float(iz));
                float h0 = hash3(ivec3(cell));
                if (h0 < 0.24) { continue; }
                float h1 = hash3(ivec3(cell+vec3(23.0,57.0,91.0)));
                float h2 = hash3(ivec3(cell+vec3(83.0,17.0,43.0)));
                vec3 jitter = vec3(0.25+0.50*h0,0.25+0.50*h1,0.25+0.50*h2);
                vec3 delta = q-cell-jitter;
                float r2 = dot(delta,delta);
                if (r2 > 0.42) { continue; }
                float dist = sqrt(r2);
                float rad = radiusScale*(0.13+0.19*h0);
                float soft = blurAmt+0.042*(1.0-h0);
                float disk = ink(dist-rad,soft);
                float ring = glow(dist-rad*0.84,soft*0.42)*ink(dist-rad-0.06,0.06);
                float shimmer = 0.80+0.20*sin(2.0*t+layerId*1.9+h1*6.2831853);
                float occ = smoothstep(0.24,0.96,h0);
                float weight = occ*occ*(0.34*disk+0.055*ring)*shimmer*(0.24+0.76*gapMask);
                vec3 leafOrb = mix(vec3(0.11,0.21,0.036),vec3(0.54,0.52,0.12),h1);
                vec3 sunOrb = mix(vec3(0.74,0.56,0.16),vec3(1.26,0.82,0.26),h0);
                vec3 orb = mix(leafOrb,sunOrb,sat(h0*0.58+0.48*sunFacing));
                orb = mix(orb,vec3(0.98,0.90,0.56),0.26*smoothstep(0.06,0.62,elev)*h2);
                acc += orb*weight;
            }
        }
    }
    return acc;
}

// Sparse, variably dense sunlit meadow pollen drifting across canopy openings.
// Uses soft squared halos and natural gap clustering so side/rear views never
// turn into a uniform starfield.
vec3 meadowPollen(vec3 eye, vec3 dir, float sunFacing, float elev, float driftPatch, float t) {
    if (pollen < 0.002) { return vec3(0.0); }
    float airBand = smoothstep(-0.32,0.16,elev);
    float density = driftPatch*(0.32+0.68*sunFacing)*airBand;
    if (density < 0.04) { return vec3(0.0); }
    vec3 acc = vec3(0.0);
    vec3 wind = vec3(0.16*sin(t)+0.22*(breeze-0.5),0.10*cos(t),0.14*cos(t));
    for (int l = 0; l < 2; l++) {
        float fl = float(l);
        float shellR = 2.4+1.8*fl;
        float scale = 2.15+0.75*fl;
        vec3 q = (eye*0.32+dir*shellR+wind*(0.55+0.25*fl))*scale+vec3(53.1*fl+3.3,19.7*fl+7.1,81.3*fl+5.7);
        vec3 baseCell = floor(q-vec3(0.5));
        float dof = abs(0.45*fl+0.25-focus);
        float blur = 0.042+0.062*dof+0.025*fl;
        float thresh = 0.87-0.15*density;
        for (int iz = 0; iz < 2; iz++) {
            for (int iy = 0; iy < 2; iy++) {
                for (int ix = 0; ix < 2; ix++) {
                    vec3 cell = baseCell+vec3(float(ix),float(iy),float(iz));
                    float h = hash3(ivec3(cell+vec3(131.0,7.0,47.0)));
                    if (h < thresh) { continue; }
                    float h1 = hash3(ivec3(cell+vec3(19.0,89.0,11.0)));
                    float h2 = hash3(ivec3(cell+vec3(67.0,31.0,103.0)));
                    vec3 center = vec3(0.26+0.48*h,0.26+0.48*h1,0.26+0.48*h2);
                    center += vec3(0.04*sin(2.0*t+h1*6.2831853),0.03*cos(t+h2*6.2831853),0.04*sin(t+h*6.2831853));
                    vec3 delta = q-cell-center;
                    float r2 = dot(delta,delta);
                    if (r2 > 0.22) { continue; }
                    float d = sqrt(r2);
                    float mote = sq(glow(d,blur))*ink(d-0.28,0.09);
                    float glint = 0.58+0.42*sin(2.0*t+h2*6.2831853);
                    float strength = smoothstep(thresh,0.99,h)*glint/(0.45+1.15*dof);
                    vec3 tint = mix(vec3(0.48,0.34,0.08),vec3(1.18,0.78,0.24),sunFacing*0.75+0.25*h1);
                    acc += tint*mote*strength;
                }
            }
        }
    }
    return acc*pollen*0.14*(0.48+0.52*sunlight)*density;
}

vec3 drawAuthored(vec2 uv) {
    vec2 pix = uv*resolution;
    vec2 p = meadow(pix,4.2);
    if (rigChanged()) { p += 0.37*(rigAtDepth(view(pix),4.2)-p); }
    else { p += 0.37*(view(pix)-p); }
    float t = 6.2831853 * fract(time);
    vec2 sunPos = vec2(0.289, 0.589);
    vec2 sun = p - sunPos;
    float sunBreak = fbm(p * vec2(4.8, 3.4) + 0.23 * unit(t));
    float canopy = fbm(p * vec2(2.6, 4.1) - 0.16 * unit(t));
    // Deep warm forest olive-emerald shadow to sunlit golden meadow bokeh.
    vec3 c = mix(vec3(0.008, 0.022, 0.011), vec3(0.145, 0.218, 0.056), smoothstep(0.14, 0.90, sunBreak + 0.27 * p.y));
    float openingLight = smoothstep(-0.12, 0.56, p.x + 0.42 * sunBreak);
    c = mix(c, vec3(0.84, 0.46, 0.105), smoothstep(0.48, 1.22, sunBreak + 0.56 * p.y) * openingLight);
    // Warm sunlit upper-right bokeh meadow foliage and feathery frond silhouettes.
    float frondCoord = p.x * 7.2 - p.y * 4.6 + 0.28 * sin(p.y * 11.0 + 0.3 * sin(t));
    float frondRibbon = 0.5 + 0.5 * sin(frondCoord * 3.14159 + 1.4 * canopy);
    float upperCorner = smoothstep(0.04, 0.54, p.x) * smoothstep(-0.04, 0.46, p.y);
    float frondMask = smoothstep(0.45, 0.85, frondRibbon) * upperCorner * (0.45 + 0.55 * smoothstep(0.32, 0.78, canopy));
    c = mix(c, vec3(0.042, 0.088, 0.021) + vec3(0.38, 0.26, 0.045) * openingLight, 0.42 * frondMask);
    // Diagonal golden sunbeam shafts slanting from upper-right toward the blossom.
    vec2 beamDir = normalize(vec2(-0.74, -0.67));
    float along = dot(sun, beamDir);
    float across = dot(sun, vec2(-beamDir.y, beamDir.x));
    float rays = 0.5 + 0.5 * sin(across * 16.5 + 1.8 * sunBreak + 0.22 * sin(t));
    rays *= 0.5 + 0.5 * cos(across * 29.0 - 1.1 * canopy);
    float shaft = smoothstep(-0.15, 0.85, along + 0.35) * exp(-sq(across * 1.95)) * (0.42 + 0.58 * rays);
    c += vec3(0.30, 0.184, 0.053) * shaft * (0.28 + 0.62 * sunlight);
    // Out-of-focus meadow bokeh circles of confusion.
    for (int i = 0; i < 8; i++) {
        float l = float(i);
        float s = 3.2 + 0.96 * l;
        vec2 q = (p - vec2(travel * 0.24, 0.07 * altitude) / (1.0 + l)) * s + vec2(19.3 * l, 63.0 * l);
        q.x += 0.07 * sin(t * 2.0 + l);
        float h = hashCell(ivec2(floor(q)));
        vec2 d = fract(q) - vec2(0.41 + 0.18 * h, 0.48 + 0.079 * sin(73.0 * h));
        float r = length(d) - 0.105 - 0.165 * h;
        float soft = 0.036 + 0.107 * focus + 0.04 * (1.0 - h);
        vec3 bokehCol = mix(vec3(0.18, 0.26, 0.055), vec3(1.18, 0.78, 0.26), h);
        c += bokehCol * sq(sq(h)) * (0.21 * ink(r, soft) + 0.028 * glow(r, soft * 0.55) * ink(r - 0.089, 0.053)) * (0.76 + 0.24 * sin(3.0 * t + l)) * ink(max(abs(d.x), abs(d.y)) - 0.38, 0.025);
    }
    c *= (0.40 + 0.48 * openingLight) * 0.72 + 0.25 * smoothstep(-0.4, 0.33, p.y + 0.32 * sunBreak);
    c *= vec3(0.412,0.375,0.25);
    c = thicket(c,p,t);
    float angle = atan(sun.x,-sun.y+1e-7);
    vec2 slit = vec2(sin(angle)*18.0+0.21*sin(2.0*t),cos(angle)*21.0);
    float beam = noise2(slit)+0.52*noise2(4.17*slit)+0.22*noise2(7.63*slit);
    float penumbra = glow(length(sun),0.187);
    float flares = penumbra*sq(smoothstep(0.15,1.48,beam))*glow(sin(0.5*(angle+0.26)),0.33)*smoothstep(0.0,0.12,length(sun));
    c += vec3(1.22,0.538,0.132)*(0.324+sunlight)*(0.526*penumbra+0.51*flares);
    c += vec3(1.831,1.132,0.518)*glow(length(sun),0.058)*(0.48+sunlight);
    return c;
}

vec3 drawVista(vec2 uv) {
    vec2 pix = uv*resolution;
    vec3 eye = rigEye();
    vec3 dir = normalize(rigRay(view(pix)));
    float t = 6.2831853*fract(time);
    vec2 breezeShift = 0.19*unit(t)+vec2(0.14*(breeze-0.5),0.0);

    vec3 sunDir = normalize(vec3(0.289,0.589,1.0));
    vec3 sunRight = normalize(cross(vec3(0.0,1.0,0.0),sunDir));
    vec3 sunUp = cross(sunDir,sunRight);
    float sunCos = dot(dir,sunDir);
    float sunFacing = smoothstep(-0.55,0.88,sunCos);
    float fwdSun = smoothstep(-0.08,0.36,sunCos);
    float elev = dir.y;

    // Multi-scale seamless 360-degree canopy openings, shadow pockets, and tall meadow stalks.
    float macroMass = fbmDir(dir,1.95,breezeShift*0.45);
    float canopy = fbmDir(dir,3.5,-0.15*unit(t)+vec2(5.1,2.3));
    vec3 stalkDir = normalize(vec3(dir.x*1.65,dir.y*0.52,dir.z*1.65));
    float stalkMass = fbmDir(stalkDir,4.4,0.12*unit(t)+vec2(21.4,9.8));

    // Undulating treeline separates deep shadowed undergrowth from backlit canopy gaps.
    float treeLine = 0.04+0.34*(macroMass-0.46)+0.16*(canopy-0.5);
    float aboveTree = smoothstep(treeLine-0.26,treeLine+0.26,elev);
    float canopyGap = smoothstep(0.32,0.84,macroMass*0.62+canopy*0.38+0.26*sunFacing+0.18*elev);
    float shadowMass = smoothstep(0.24,0.74,1.0-macroMass*0.58-stalkMass*0.42);

    // Rich chiaroscuro base: deep forest emerald shadow masses vs warm golden-olive breaks.
    vec3 deepShadow = vec3(0.004,0.012,0.005);
    vec3 oliveMid = vec3(0.115,0.182,0.036);
    vec3 litChartreuse = vec3(0.36,0.34,0.072);
    vec3 c = mix(deepShadow,oliveMid,smoothstep(0.20,0.84,canopy*0.68+macroMass*0.32+0.24*elev));
    c = mix(c,litChartreuse,canopyGap*(0.36+0.44*aboveTree)*(0.52+0.48*sunFacing));

    // Backlit sunlit sky breaks above the undulating treeline, strongest in the warm directional opening.
    float sunClearing = smoothstep(0.42,0.92,sunCos);
    vec3 skyBreakCol = mix(vec3(0.30,0.35,0.11),vec3(0.96,0.57,0.15),sat(sunFacing*0.78+0.32*sunClearing));
    float skyOpen = aboveTree*smoothstep(0.34,0.88,canopyGap+0.26*sunFacing);
    c = mix(c,skyBreakCol,skyOpen*(0.38+0.56*sunFacing));

    // Organic domain-warped dappled canopy boughs overhead (zero striping in up/zenith).
    float upperBand = smoothstep(0.06,0.58,elev);
    float leafCluster = fbmDir(dir+0.18*vec3(canopy-0.5,0.0,macroMass-0.5),5.2,0.14*unit(t)+vec2(31.7,14.2));
    float canopyDapple = smoothstep(0.32,0.80,leafCluster*0.65+canopy*0.35);
    float boughMask = canopyDapple*upperBand*(1.0-0.68*sunClearing)*(0.42+0.58*smoothstep(0.22,0.78,1.0-macroMass));
    vec3 boughCol = mix(vec3(0.010,0.028,0.006),vec3(0.30,0.25,0.046),sunFacing*(0.30+0.70*canopy));
    c = mix(c,boughCol,0.58*boughMask);

    // Defocused dark-and-lit vertical meadow stalk banks around the undulating horizon.
    float hElev = elev-0.18*(macroMass-0.5);
    float hedgeBand = smoothstep(-0.46,-0.04,hElev)*(1.0-smoothstep(0.08,0.48,hElev));
    float stalkRib = smoothstep(0.34,0.82,stalkMass*0.72+canopy*0.28);
    vec3 stalkDark = vec3(0.006,0.016,0.005);
    vec3 stalkLit = mix(vec3(0.14,0.19,0.028),vec3(0.42,0.31,0.056),sunFacing);
    vec3 hedgeCol = mix(stalkDark,stalkLit,stalkRib*(0.42+0.58*canopyGap));
    c = mix(c,hedgeCol,0.58*hedgeBand*(0.45+0.55*shadowMass));

    // Soft defocused warm meadow floor beneath the horizon (smooth C-inf softplus, zero horizon seam).
    float floorMask = 1.0-smoothstep(-0.36,0.06,hElev);
    if (floorMask > 0.0) {
        float downEff = 0.5*(-elev+sqrt(elev*elev+0.04));
        float groundT = (eye.y+1.18)/(downEff+0.12);
        vec2 gp = eye.xz+dir.xz*groundT;
        float turf = fbm(gp*0.58+vec2(9.4,3.1));
        float dapple = smoothstep(0.42,0.84,fbm(gp*1.35+0.14*unit(t)));
        vec3 floorCol = mix(vec3(0.007,0.018,0.006),vec3(0.105,0.152,0.028),turf);
        floorCol += vec3(0.26,0.17,0.032)*dapple*(0.28+0.52*sunlight)*(0.45+0.55*sunFacing);
        c = mix(c,floorCol,floorMask*0.78);
    }

    // Diagonal golden sunbeam shafts radiating cleanly from the real 3D sun direction.
    vec2 sunTan = vec2(dot(dir,sunRight),dot(dir,sunUp));
    float sunDist = length(dir-sunDir);
    vec2 beamDir = normalize(vec2(-0.74,-0.67));
    float along = dot(sunTan,beamDir);
    float across = dot(sunTan,vec2(-beamDir.y,beamDir.x));
    float rays = 0.5+0.5*sin(across*16.5+1.8*canopy+0.22*sin(t));
    rays *= 0.5+0.5*cos(across*29.0-1.1*macroMass);
    float shaft = smoothstep(-0.04,0.72,along+0.14)*exp(-sq(across*1.85))*(0.42+0.58*rays)*fwdSun;
    c += vec3(0.30,0.184,0.053)*shaft*(0.28+0.62*sunlight);

    // Large, softly defocused multi-scale foliage bokeh clustered in sunlit openings.
    float blurAmt = 0.052+0.088*focus;
    float bokehVis = 0.20+0.80*smoothstep(-0.82,-0.16,elev);
    float bokehGap = sat(0.22+0.78*canopyGap)*(0.55+0.45*(1.0-shadowMass));
    vec3 camDrift = eye*0.18-vec3(0.08*(travel-0.5),0.04*(altitude-0.5),0.0);
    vec3 windDrift = vec3(0.07*sin(2.0*t),0.03*cos(t),0.07*cos(2.0*t));
    // Giant dreamy out-of-focus canopy bokeh discs.
    vec3 bokehAcc = bokehShell(camDrift*0.9+dir*2.05+windDrift,1.15,1.22,blurAmt*1.42,sunFacing,elev,bokehGap,t,0.0)*1.15;
    // Medium luminous foliage-gap bokeh circles with soft optical rim.
    bokehAcc += bokehShell(camDrift*0.6+dir*3.55-windDrift*0.7,1.48,1.02,blurAmt*1.02,sunFacing,elev,bokehGap,t,1.0)*1.05;
    // Deeper meadow sparkle bokeh spheres.
    bokehAcc += bokehShell(camDrift*0.35+dir*5.6+windDrift*0.5,1.32,0.86,blurAmt*1.18,sunFacing,elev,bokehGap,t,2.0)*0.82;
    // Distant cream-white & golden chamomile blossom bokeh melting into the wildflower horizon.
    if (hedgeBand > 0.01) {
        vec3 bloomBokeh = bokehShell(camDrift*0.45+dir*4.4,1.85,0.88,blurAmt*1.25,sunFacing,elev,0.45+0.55*canopyGap,t,3.0);
        bokehAcc += bloomBokeh*vec3(0.76,0.68,0.42)*hedgeBand*0.72;
    }
    c += bokehAcc*bokehVis;

    // Gentle chiaroscuro contrast preserves dark foliage masses while keeping side bokeh luminous.
    float contrast = (0.46+0.42*sunFacing)*0.74+0.26*smoothstep(-0.38,0.42,elev+0.34*canopyGap);
    c *= contrast*(0.72+0.34*canopyGap);
    c *= vec3(0.425,0.385,0.252);

    // Anchor the distant fern fiddleheads on a real forward meadow plane so they
    // move with parallax and fade smoothly away outside the forward clearing.
    if (dir.z > 0.28) {
        float tFern = (3.6-eye.z)/dir.z;
        if (tFern > 0.4) {
            vec2 pf = (eye.xy+dir.xy*tFern)/3.6;
            float fernWeight = smoothstep(0.28,0.58,dir.z)*smoothstep(0.4,1.2,tFern)*(1.0-smoothstep(0.55,0.95,abs(elev)));
            vec3 withFerns = thicket(c,pf,t);
            c = mix(c,withFerns,fernWeight);
        }
    }

    // Sparse sunlit pollen clouds drifting with natural varying density.
    float driftPatch = smoothstep(0.30,0.84,canopyGap*0.65+canopy*0.35);
    c += meadowPollen(eye,dir,sunFacing,elev,driftPatch,t);

    // True 3D sun penumbra, directional corona flares, and golden solar core (forward hemisphere only).
    if (fwdSun > 0.001) {
        float angle = atan(sunTan.x,-sunTan.y+1e-7);
        vec2 slit = vec2(sin(angle)*18.0+0.21*sin(2.0*t),cos(angle)*21.0);
        float beam = noise2(slit)+0.52*noise2(4.17*slit)+0.22*noise2(7.63*slit);
        float penumbra = glow(sunDist,0.21)*fwdSun;
        float flares = penumbra*sq(smoothstep(0.15,1.48,beam))*glow(sin(0.5*(angle+0.26)),0.33)*smoothstep(0.0,0.12,sunDist);
        c += vec3(1.22,0.538,0.132)*(0.324+sunlight)*(0.526*penumbra+0.51*flares);
        c += vec3(1.831,1.132,0.518)*glow(sunDist,0.064)*(0.48+sunlight)*fwdSun;
    }
    return c;
}

vec4 draw(vec2 uv) {
    if (!rigChanged()) { return vec4(drawAuthored(uv),1.0); }
    float dirZ = normalize(rigRay(view(uv*resolution))).z;
    float blend = max(max(vistaMotion(),smoothstep(1.05,1.35,rigFov())),1.0-smoothstep(0.24,0.52,dirZ));
    if (blend >= 1.0) { return vec4(drawVista(uv),1.0); }
    vec3 authored = drawAuthored(uv);
    if (blend <= 0.0) { return vec4(authored,1.0); }
    return vec4(mix(authored,drawVista(uv),blend),1.0);
}

void main() { fragColor = draw(v_texCoord); }
