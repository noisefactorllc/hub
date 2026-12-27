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
uniform float pulse;
uniform float tide;
uniform float radiance;
uniform float sunlight;
uniform float coral;
uniform float particles;
uniform float focus;
uniform highp sampler2D waterTex;
uniform highp sampler2D foldTex;
uniform highp sampler2D gatherTex;
uniform highp sampler2D strandTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

vec2 spin(vec2 p, float a) {
    return vec2(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}


float square(float a) {
    return a*a;
}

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

vec3 rigEye() {
    return rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.8);
}

vec3 rigRay(vec2 screenPos) {
    return rigDirection(vec3(screenPos * rigFov() + vec2(0.0,0.081),0.519),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Rotate about each swimmer's animated world center. At the authored eye
// the frame is exactly the original one, including its off-axis perspective.
// Signed depths place the return current on the opposite side of the reef.
vec3 swimmerCenter(vec2 center, float depth) {
    return vec3(center.x*depth,(center.y+0.081)*abs(depth),0.519*depth);
}

float swimmerTurn(float depth) {
    return smoothstep(0.0,0.519*abs(depth),length(rigEye()));
}

vec3 swimmerAxis(vec2 center, float depth) {
    if (!rigChanged()) { return vec3(0.0,0.0,sign(depth)); }
    vec3 delta = swimmerCenter(center,depth)-rigEye();
    vec3 axis = vec3(delta.xy*swimmerTurn(depth),delta.z);
    if (dot(axis,axis)<0.00000001) { return vec3(0.0,0.0,sign(depth)); }
    return normalize(axis);
}

// XY are local coordinates in the original projection, Z the positive
// parameter of the unnormalized ray, W the change in pixel footprint.
vec4 swimmerView(vec2 screen, vec2 center, float depth) {
    if (!rigChanged() && depth>0.0) { return vec4(screen-center,depth,1.0); }
    vec3 delta = swimmerCenter(center,depth)-rigEye();
    vec3 ray = rigRay(screen);
    vec3 axis = swimmerAxis(center,depth);
    float den = dot(ray,axis);
    if (den<=0.00001) { return vec4(0.0); }
    float hit = dot(delta,axis)/den;
    if (hit<=0.00001) { return vec4(0.0); }
    vec3 right = vec3(axis.z,0.0,-axis.x);
    if (dot(right,right)<0.00000001) { right = vec3(sign(depth),0.0,0.0); }
    right = normalize(right);
    vec3 up = cross(axis,right);
    vec3 offset = hit*ray-delta;
    vec2 local = vec2(dot(offset,right),dot(offset,up))/abs(depth);
    float footprint = hit/abs(depth)*max(1.0,0.519/den);
    return vec4(local,hit,footprint);
}

vec2 centered(vec2 pixel) {
    return (pixel-0.5*resolution)/resolution.y*max(1.0,1.16*resolution.y/resolution.x);
}

vec2 eyeShift() {
    return vec2(1.65*(travel-0.5),0.58*(altitude-0.5));
}

vec3 waterAt(vec2 uv) {
    ivec2 size = ivec2(textureSize(waterTex,0));
    vec2 p = uv*vec2(size)-vec2(0.5);
    ivec2 index = ivec2(floor(p));
    vec2 f = fract(p);
    vec3 c = vec3(0.0);
    for (int y = 0; y<2; y++) {
        for (int x = 0; x<2; x++) {
            vec2 w = vec2(1.0)-abs(f-vec2(float(x),float(y)));
            c += w.x*w.y*texelFetch(waterTex,clamp(index+ivec2(x,y),ivec2(0),size-ivec2(1)),0).rgb;
        }
    }
    return c;
}

float inclination(float t) {
    return -0.371-0.151*cos(t+0.471)+0.107*sin(2.0*t);
}
// Intersect a tilted, fluted ellipsoid twice. Back and front membranes
// sandwich the oral arms. Their scalloped margins move with the pulse.
vec4 membrane(vec2 p, float t, float side, float aa, float flex, float bearing) {
    float height = 0.73+0.22*flex;
    vec2 local = p/vec2(1.0,height);
    float edge = length(local);
    if (edge>1.019+aa) { return vec4(0.0); }
    float angle = atan(local.y,local.x+0.000001);
    float ripple = 0.008*sin(14.0*angle+t)+0.004*sin(27.0*angle-2.0*t);
    edge += ripple;
    if (edge > 1.0+aa) { return vec4(0.0); }
    float z = side*sqrt(max(0.0,1.0-edge*edge));
    float pitch = inclination(t);
    float h = local.y+pitch*z;
    float az = atan(local.x,z-local.y*pitch+0.000001)+bearing;
    float a = 12.0*az+0.96*sin(3.0*h+2.0*t)+0.64*sin(az*4.0+h*5.0);
    float ruffle = 0.041*sin(2.0*a)+0.013*sin(a*4.0+t);
    h += ruffle*(1.0-smoothstep(0.0,0.26,h));
    if (h < -aa) {
        if (aa>0.021 || h< -0.18 || side<0.0) { return vec4(0.0); }
        // Fine marginal filaments hang from the moving scallops. Light
        // travels out to the terminal bulbs with the bell contraction.
        float strand = 3.0*a+6.0*h*sin(3.0*t+2.0*az)+0.22*sin(35.0*h+3.0*az-t);
        float distanceX = abs(sin(strand));
        float span = 0.057+0.076*square(cos(az*9.0+0.7*sin(t)));
        float distanceY = abs(h+span);
        float tip = exp(-75.0*distanceY-5.0*distanceX);
        float filament = exp(-5.5*distanceX)*smoothstep(-aa,aa,h+span);
        float fire = square(square(0.5+0.5*cos(3.0*az+5.0*t-8.0*h)));
        float visibility = smoothstep(aa,aa*3.0,-h)*(1.0-smoothstep(0.009,0.021,aa));
        visibility *= (1.0-smoothstep(1.0-3.0*aa,1.0,edge))*smoothstep(-0.18,-0.14,h);
        vec3 ink = mix(vec3(1.92,0.62,0.20),vec3(0.33,0.98,1.48),smoothstep(-0.41,0.64,local.x));
        float intensity = (0.68*filament+1.3*tip)*(0.28+1.7*fire);
        return vec4(ink*(0.73+radiance),min(0.33,intensity*visibility));
    }
    float cover = smoothstep(-aa,aa,h)*(1.0-smoothstep(1.0-aa,1.0+aa,edge));
    float rim = exp(-37.0*abs(h));
    float lip = exp(-abs(h-0.067)*90.0);
    float crest = exp(-35.0*abs(1.0-edge));
    float ribs = 0.5+0.5*cos(a);
    float radial = max(0.0,1.0-h*h);
    // Limit fine pattern frequencies where the meridians converge.
    float resolved = smoothstep(2.3*aa,12.0*aa,abs(z)*radial);
    float vein = exp(-14.0*abs(sin(a*0.5)))*radial;
    float hairs = square(0.5+0.5*cos(a*4.0+1.4*sin(14.0*h+az*4.0)))*radial;
    float nodes = square(0.5+0.5*cos(107.0*h+5.0*sin(a)+3.0*t));
    float signal = square(square(0.5+0.5*cos(10.0*h+4.0*t+az*2.0)));
    float s = noise2(24.0*p+vec2(z*2.0,sin(t)));
    vec3 amber = vec3(1.6,0.22,0.056);
    vec3 pearl = vec3(1.12,0.77,0.42);
    vec3 blue = vec3(0.063,0.44,0.92);
    vec3 col = vec3(0.024,0.009,0.078)+vec3(0.28,0.019,0.099)*ribs*(0.33+s);
    col += amber*(0.2+0.9*s)*square(ribs)*(0.13+0.53*signal);
    col += pearl*vein*(0.4+1.9*signal+2.8*nodes*resolved);
    col += blue*hairs*resolved*(0.055+0.3*signal+0.18*nodes);
    col += mix(amber,pearl,ribs)*(rim*(1.1+4.3*s*s)+0.75*lip);
    col += (0.42+0.72*sin(angle)*sin(angle))*crest*(0.92*pearl+blue);
    // Bioluminescent pores sit on the moving radial tissue.
    vec2 pore = vec2(a*1.27323954,h*19.1+0.77*sin(a*2.0));
    vec2 id = floor(pore);
    id.x -= 96.0*floor(id.x/96.0);
    vec2 spot = fract(pore)-vec2(0.5)-0.57*(vec2(hashCell(ivec2(id)),hashCell(ivec2(id+vec2(35.0,1.0))))-vec2(0.5));
    float grain = (1.0-smoothstep(0.036,0.24,length(spot)))*hashCell(ivec2(id+vec2(19.0,23.0)));
    col += mix(blue,pearl,ribs)*(0.41+2.2*signal)*grain*radial*resolved;
    // Branching radial canals. A travelling contraction catches the
    // combs of hair on either side of the luminous vessel.
    if (aa<0.022 && side>0.0) {
        float detail = 1.0-smoothstep(0.009,0.022,aa);
        float wave = 12.0*h+5.0*t+0.72*cos(az*3.0+2.0*t);
        float excitation = square(square(square(0.5+0.5*cos(wave))));
        float q = sin(0.5*a);
        float arc = 74.0*h+2.4*sin(a)+0.82*sin(20.0*h+az*4.0)+2.0*t;
        float split = 0.15+0.35*square(0.5+0.5*cos(arc));
        float duct = abs(abs(q)-split);
        float tracer = exp(-19.0*duct)*radial;
        float arclets = square(square(0.5+0.5*cos(arc*2.0-3.8*abs(q))));
        float comb = arclets*exp(-4.2*abs(q))*radial;
        vec3 opal = mix(vec3(0.042,0.69,1.2),vec3(1.44,0.38,0.112),ribs*ribs);
        col += detail*resolved*opal*(0.16*tracer+0.33*comb)*(0.26+5.1*excitation);
        col += detail*vec3(0.43,0.97,1.35)*excitation*(0.12*radial+0.78*grain+0.47*vein);
        // Fold reflected surface light over the bell. Sample the actual
        // caustic field so moving beams and highlights agree.
        vec3 normal = normalize(vec3(local.x+0.058*sin(a)*radial,local.y/height+0.021*sin(arc),z));
        vec2 reflection = vec2(0.5)+normal.xy*normal.z*vec2(0.82,0.99);
        vec3 light = waterAt(reflection);
        float fresnel = square(1.0-normal.z);
        col += detail*light*(0.15+1.05*fresnel)*(0.28+0.72*ribs);

        // A curved canal forks as it approaches the skirt. Light races
        // outward along the paired branches and pools in the end bulbs.
        float lobe = abs(q);
        float fork = 0.16+0.66*square(1.0-smoothstep(0.06,0.81,h));
        float branch = abs(lobe-fork);
        float filterWidth = 0.036+4.4*aa/max(0.18,abs(z));
        float edgeLight = exp(-branch/filterWidth)*(0.053/filterWidth);
        float bulb = exp(-490.0*square(h-0.121)-95.0*branch*branch);
        float spark = square(square(0.5+0.5*cos(13.0*h+5.0*t+sin(az*5.0))));
        vec3 trace = mix(vec3(0.04,0.83,1.12),vec3(1.15,0.47,0.12),ribs);
        col += trace*detail*resolved*radial*(0.52*edgeLight+1.08*bulb)*(0.34+2.86*spark);

        // The optical path through a thin film changes across each fold.
        // Slide the grazing reflection as the camera crosses the jelly.
        float film = 14.0*normal.z+2.8*ribs+1.8*s+0.66*sin(t+az)+2.6*travel;
        vec3 iridescence = vec3(0.44,0.38,0.56)+vec3(0.34,0.34,0.41)*cos(vec3(0.0,2.094,4.189)+vec3(film));
        float fringe = exp(-49.0*square(normal.z-0.32));
        float reflected = smoothstep(0.05,0.65,local.y+0.23*local.x);
        col += detail*iridescence*(0.09+0.91*reflected)*(0.095+0.67*fringe)*(0.52+sunlight);
        col += vec3(0.21,1.0,1.12)*detail*(0.14+signal)*lip*(0.49+1.5*ribs);
        col *= 0.74+0.26*smoothstep(0.0,0.71,ribs+0.58*crest);
    }
    float sheen = exp(-25.0*square(local.x-0.39)-51.0*square(local.y-0.72));
    col += vec3(0.37,0.9,1.1)*sheen*(0.75+1.6*ribs);
    col += vec3(0.60,0.15,0.042)*exp(-4.5*dot(local,local));
    // Thickness rises toward a tangential view. Warm light leaks
    // through the thinner vault between the darker meridional ribs.
    float path = 0.126/max(0.139,abs(z));
    float silk = 0.51+0.49*cos(3.0*a+0.431*sin(17.0*h-3.0*t));
    float channel = exp(-14.11*abs(sin(a)))*radial;
    float curve = 0.313+0.079*sin(2.0*a+0.461*cos(t));
    float torus = exp(-39.51*square(h-curve));
    float fire = 0.511+0.489*cos(11.31*h+4.0*t+0.237*cos(2.0*a));
    float incidence = clamp(0.42+0.547*local.y+0.121*local.x,0.0,1.0);
    vec3 extinction = exp(-vec3(0.79,3.671,7.713)*path);
    vec3 amberBody = vec3(3.311,1.437,0.097)*extinction;
    amberBody *= (0.161+1.371*incidence)*(0.741+0.37*silk+0.071*s);
    amberBody += vec3(0.713,0.181,0.039)*torus*(0.431+0.57*fire);
    amberBody *= 1.0-(0.81*channel+0.173*vein)*resolved;
    col = mix(col,amberBody,0.221*radial+0.661);
    col += vec3(1.0,0.34,0.093)*rim*resolved;
    float cords = exp(-9.71*abs(sin(0.5*a+0.031*sin(3.0*a))))*resolved;
    float foldShade = 0.48+0.521*smoothstep(0.071,0.377,h+0.061*cos(2.0*a));
    float rimBand = exp(-213.71*square(h-0.111+0.036*cos(a)));
    col *= vec3(1.0,1.0,0.63)*foldShade*(1.0-0.951*cords)*(1.0-0.941*rimBand);
    col += vec3(0.621,0.113,0.017)*cords*fire;
    col += vec3(0.137,0.711,1.411)*crest*(0.49+0.67*signal);
    // The lit lower lip frames the darker ring muscle. Narrow vessels
    // subdivide the translucent tissue between the larger radial canals.
    float caul = sin(5.0 * a + 0.91 * sin(1.7 * h + 3.0 * t + az));
    float tendons = exp(-7.11 * abs(caul)) * resolved * radial;
    float foot = smoothstep(0.077, 0.127, h) * (1.0 - smoothstep(0.291, 0.411, h));
    float core = exp(-51.0 * square(h - 0.287 + 0.021 * sin(2.0 * a)));
    col *= vec3(1.0, 0.74, 0.34) + vec3(0.0, 0.26, 0.62) * smoothstep(0.0, 0.42, h);
    col *= 1.0 - tendons * (0.47 + 0.47 * foot);
    float muscle = smoothstep(0.011, 0.099, h) * (1.0 - smoothstep(0.185, 0.345, h));
    vec3 mahogany = vec3(0.251, 0.037, 0.009) * (0.65 + 0.55 * silk);
    col = mix(col, col * 0.073 + mahogany, muscle * 0.98);
    col += vec3(1.361, 0.47, 0.039) * core * (0.48 + 0.52 * signal) * (1.0 - 0.82 * cords);
    col += vec3(0.54, 0.84, 1.05) * smoothstep(0.38, 0.92, h) * (0.14 + 0.62 * s) * (0.35 + 0.65 * rim);
    float cold = smoothstep(-0.46, 1.0, local.x + 0.24 * local.y);
    col = mix(col, col.bgr * vec3(0.46, 1.55, 1.0), 0.075 * cold * cold);
    // Caustic rim at grazing incidence. The coronal ring absorbs
    // short wavelengths before the front wall transmits the arms.
    float coronet = muscle*(0.69+0.31*tendons);
    col *= vec3(1.0,0.89,0.63)-vec3(0.27,0.57,0.53)*coronet;
    col *= 1.0-0.63*cords*foot;
    col += vec3(0.61,1.17,1.43)*rim*(0.41+0.43*signal);
    float glassAlpha = 0.393 + 0.447 * muscle + 0.18 * ribs + 0.36 * rim + 0.24 * crest;
    if (side < 0.0) {
        col *= vec3(1.24, 0.82, 0.44) * (0.48 + 0.62 * radial);
        glassAlpha *= 0.82;
    }
    return vec4(col * (0.58 + radiance), cover * min(glassAlpha, 0.88));
}

// Intersect scalloped cross-sections. Weight the dye by optical path
// through each fold and let the nearest lip reflect the key light.
vec4 oralArm(vec2 p, float aa, float t) {
    int row = int(floor(p.y / 0.054 + 0.5)) + 3;
    vec4 nearest = vec4(0.0, 0.0, -5.0, 0.0);
    float depth = 0.0;
    vec3 meanN = vec3(0.0);
    float heightMix = 0.0;
    float layer = 0.0;
    vec3 pigment = vec3(0.0);
    float rim = 0.0;
    float meanZ = 0.0;
    int col = int(floor(p.x * 32.0)) + 32;
    for (int i = 0; i < 7; i++) {
        uint mask = uint(texelFetch(gatherTex, ivec2(i * 64 + col, row), 0).x);
        for (int j = 0; j < 21; j++) {
            if (mask == 0u) { break; }
            uint bit = mask & (0u - mask);
            int index = int(floatBitsToUint(float(bit)) >> 23u) - 127;
            mask = mask & (mask - 1u);
            int y = clamp(row + index / 3 - 3, 0, 51);
            int f = index % 3;
            vec4 center = texelFetch(foldTex, ivec2(i * 3 + f, y), 0);
            vec2 delta = p - center.xy;
            float r = center.w;
            if (r < 0.0001 || dot(delta, delta) > square(r + aa)) { continue; }
            float s = length(delta);
                    float ang = atan(delta.y, delta.x + 0.000001);
            float ruffle = 1.0 - 0.24 * smoothstep(0.0, 0.61 * r, s) * (0.5 + 0.5 * cos(5.0 * ang + float(i + f) * 2.1 + 2.0 * t));
            float rEff = r * ruffle;
            if (s > rEff + aa) { continue; }
            float cover = 1.0 - smoothstep(rEff - aa, rEff + aa, s);
            float halfZ = sqrt(max(0.0, rEff * rEff - s * s));
            float z = center.z + halfZ;
            depth += 2.49 * cover * halfZ;
            float k = exp(6.4 * z) * cover * halfZ;
            meanN += vec3(delta, halfZ) * (k / max(0.0001, rEff));
            heightMix += k;
            meanZ += z * k;
            float dye = float(i) + 0.73 * float(f);
            pigment += vec3(cos(19.1 * p.y + 2.311 * dye - 3.0 * t), sin(dye + 3.17 * p.y), cos(14.33 * p.y - 5.0 * t + 1.73 * dye)) * k;
            if (z > nearest.z) {
                nearest = vec4(delta, z, rEff);
                layer = halfZ;
                rim = cover;
            }
        }
    }
    if (nearest.w < 0.00001) { return vec4(0.0); }
    pigment /= max(heightMix, 0.00001);
    meanZ /= max(0.00001, heightMix);
    vec3 normal = mix(vec3(nearest.xy, layer) / nearest.w, meanN / max(0.00001, heightMix), 0.65);
    normal = normalize(normal + vec3(0.0, 0.0, 0.0001));
    vec2 q = p * vec2(26.97, 21.71) + vec2(meanZ * 6.47, 1.71 * sin(t));
    float fleck = noise2(q * 1.79);
    float cell = noise2(q + vec2(fleck * 1.71));
    float bend = 0.74 + 0.26 * pigment.x;
    float front = clamp(0.58 + 0.42 * dot(normal, vec3(0.613, -0.591, 0.431)), 0.0, 1.0);
    float thin = exp(-2.45 * depth);
    float lobe = square(1.0 - normal.z);
    float flash = square(square(0.5 + 0.5 * pigment.z));
    vec3 amberHeart = mix(vec3(0.88, 0.34, 0.075), vec3(1.38, 0.54, 0.16), thin);
    vec3 laceEdge = mix(vec3(0.74, 0.86, 1.24), vec3(1.12, 0.96, 1.32), 0.5 + 0.5 * pigment.y);
    float heartMask = smoothstep(0.18, 0.78, normal.z) * (1.0 - 0.55 * thin);
    vec3 fabric = mix(laceEdge, amberHeart, clamp(heartMask * (0.52 + 0.48 * cell), 0.0, 0.88));
    fabric *= bend * front * (0.58 + 0.36 * cell + 0.24 * fleck);
    fabric += vec3(1.43, 1.66, 2.07) * lobe * (0.22 + 0.42 * thin + 0.20 * flash);
    fabric += vec3(1.12, 0.48, 0.12) * (1.0 - thin) * (0.18 + 0.44 * front);
    float facing = max(0.0, dot(normal, vec3(-0.431, 0.391, 0.813)));
    float glint = square(square(square(facing)));
    fabric += vec3(0.68, 0.94, 1.38) * (0.12 + 0.45 * rim) * (0.48 * glint + 0.24 * lobe);

    float fringe = exp(-4.13 * abs(normal.z - 0.461)) * (0.47 + 0.53*thin);
    fabric += vec3(0.681,0.719,0.971)*fringe*(0.519+0.47*fleck);
    float gossamer = (1.0 - exp(-4.91 * depth)) * (0.53 + 0.51 * lobe + 0.24 * cell);
    float alpha = clamp(gossamer * (0.64 + 0.30 * rim) + 0.24 * lobe * rim, 0.0, 0.78);
    return vec4(fabric * (0.77 + 0.81 * radiance), alpha);
}

vec4 medusa(vec4 bg, vec2 screen, vec2 center, float radius, float depth, float t, float tilt, float flex, float px) {
    vec4 view = swimmerView(screen,center,depth);
    if (view.z<=0.0) { return bg; }
    vec3 n = swimmerAxis(center,depth)*sign(depth);
    float yaw = n.z/max(0.18,length(n.xz));
    vec2 p = spin(view.xy/radius,tilt*yaw);
    if (abs(p.x)>2.3 || p.y>1.09 || p.y < -3.6) { return bg; }
    float aa = clamp(view.w*px/radius,0.00001,0.13);
    float turn = swimmerTurn(depth);
    float width = abs(depth)*radius;
    float rayLength = length(rigRay(screen));
    float range = view.z*rayLength;
    // Rotate the fluting around the bell and project the separate fronts
    // of its translucent skirt at their own distances along the ray.
    float bearing = 0.0;
    if (dot(n.xz,n.xz)>0.00000001) { bearing = atan(n.x,n.z); }
    vec2 shear = spin(n.xy,tilt*yaw);
    vec2 cap = p/vec2(1.0,0.73+0.22*flex);
    float chord = sqrt(max(0.0,1.0-dot(cap,cap)));
    vec4 back = vec4(0.0);
    vec4 front = vec4(0.0);
    // Outside the bell, skip both membrane intersections. The lower
    // bound includes the pitch, edge ruffle and hanging cilia.
    if (p.y> -0.781 && abs(p.x)<1.02+aa) {
        vec2 parallax = 0.12*chord*chord*shear;
        back = membrane(p-parallax,t,-1.0,aa,flex,bearing);
        front = membrane(p+parallax,t,1.0,aa,flex,bearing);
    }
    vec3 color = mix(bg.rgb,back.rgb,back.a);
    float mask = max(front.a,back.a);
    if (p.y<0.67 && p.y> -0.67 && abs(p.x)<1.1) {
        float h = -inclination(t)*(0.73+0.22*flex);
        vec2 inner = vec2(p.x,p.y/max(0.13,h));
        float rr = length(inner);
        float cover = (1.0-smoothstep(0.71,0.94,rr))*smoothstep(-0.661,-0.49,p.y);
        float orbit = atan(inner.y,inner.x+0.000001);
        float aurum = 0.5+0.5*sin(31.0*orbit+1.17*sin(t+13.0*rr));
        float rimBand = exp(-81.0*square(rr-0.69));
        vec3 lining = mix(vec3(0.083,0.027,0.029),vec3(0.671,0.267,0.019),0.69*rr);
        lining += vec3(1.61,0.39,0.071)*rimBand*aurum;
        color = mix(color,lining,0.69*cover);
    }
    float heart = exp(-3.42*(p.x*p.x+1.94*square(p.y+0.12)));
    color += vec3(0.519,0.131,0.017)*heart*(0.42+radiance);
    // The bell encloses a ring of folded, translucent horseshoe organs.
    // Project them in the same pitched plane as the contracting skirt.
    if (abs(depth)<6.0 && abs(p.x)<0.61 && p.y> -0.12 && p.y<0.66) {
        float rise = 0.256+0.05*flex;
        float pitch = max(0.19,-inclination(t))*0.83;
        vec2 uv = vec2(p.x,(p.y-rise)/pitch);
        float r = length(uv);
        float scale = 0.9-0.075*flex;
        if (r<0.61*scale) {
            vec2 folded = abs(spin(uv/scale,0.24*cos(t)));
            vec2 local = vec2(folded.x+folded.y,folded.x-folded.y)*0.70710678;
            local.x -= 0.323;
            float angle = atan(local.y,local.x+0.000001);
            float arc = length(local)-0.158+0.019*sin(6.0*angle+2.0*t);
            float opening = smoothstep(-0.159,-0.064,local.x);
            float hem = exp(-square(arc*38.0))*opening;
            float pearls = square(square(0.5+0.5*cos(angle*15.0+5.0*t)));
            float fill = (1.0-smoothstep(-0.06,0.04,arc))*opening;
            float visible = (1.0-smoothstep(0.50,0.61,r/scale))*smoothstep(0.0,0.042,min(folded.x,folded.y));
            color = mix(color,vec3(0.42,0.047,0.137),visible*0.60*fill);
            color += visible*hem*(0.3+radiance)*(vec3(0.91,0.35,0.105)+vec3(0.67,0.92,1.17)*pearls);
        }
    }
    if (p.y < 0.731 && p.y > -3.5) {
        float y = -p.y;
        float sway = 0.104*sin(t*2.0-2.3*y)+0.44*(tide-0.5)+0.071*cos(3.0*t-4.1*y);
        float x = p.x-sway*max(0.0,y);
        x += shear.x*(0.089+0.17*smoothstep(0.0,2.51,y));
        // The stem can only reach as far as its two sine waves plus
        // its glow radius. Reject whole regions before the strand loop.
        float spread = 0.965-0.52*smoothstep(0.02,1.6,y);
        float envelope = 0.105+0.143*abs(y)+aa;
        if (y> -0.641 && abs(x)<=spread+envelope) {
            vec2 flags = vec2(16383.0,0.0);
            if (abs(depth)<6.0) {
                flags = vec2(4194303.0);
                if (aa<=0.021) {
                    ivec2 tile = ivec2(floor(vec2(x*32.0,y*50.0)))+ivec2(48,35);
                    flags = texelFetch(strandTex,tile,0).xy;
                }
            }
            float baseAngle = 0.21*sin(t);
            for (int groupId = 0; groupId<2; groupId++) {
                uint bits = uint(flags[groupId]);
                for (int j = 0; j<22; j++) {
                    if (bits==0u) { break; }
                    uint low = bits&(0u-bits);
                    int i = groupId*22+int(floatBitsToUint(float(low))>>23u)-127;
                    bits = bits&(bits-1u);
                    float k = float(i);
                    float root = sin(k*2.39996+baseAngle);
                    float stem = root*spread;
                    if (abs(x-stem)>envelope) { continue; }
                    float tiltY = inclination(t)*cos(k*2.39996+baseAngle);
                    float offset = tiltY*(0.73+0.22*flex)*inversesqrt(1.0+square(tiltY))-0.031;
                    float age = y-offset;
                    float seed = hashCell(ivec2(vec2(k,31.0)));
                    float reach = 0.56+2.80*seed;
                    if (age < 0.0 || age>reach) { continue; }
                    float id = hashCell(ivec2(vec2(k,41.0)));
                    float phase = t*3.0+6.2831853*id-(2.3+seed*1.4)*y;
                    float flicker = t*5.0+6.2*y+19.0*id;
                    stem += sin(phase)*(0.029+0.11*y)+0.033*sin(flicker)*y;
                    float d = abs(x-stem);
                    if (d>0.075+aa) { continue; }
                    float f = age/reach;
                    float distal = 1.0-smoothstep(0.71,1.0,f);
                    float lean = y*(-0.31*cos(phase)+0.22*cos(flicker)-0.28*cos(t*2.0-2.3*y));
                    float w = (0.00137+0.0051*id*id)*(0.21+0.79*distal)*sqrt(1.0+lean*lean);
                    float line = 1.0-smoothstep(0.0,w+aa,d);
                    float glow = exp(-92.0*d);
                    float flash = square(square(0.5+0.5*cos(13.0*y-6.0*t+8.0*seed)));
                    float dots = square(square(0.5+0.5*sin(85.0*age+18.0*seed)));
                    float opacity = min(1.0,1.3*w/aa)*distal*smoothstep(0.0,0.08,age);
                    vec3 pigment = mix(vec3(0.073,0.62,0.92),vec3(1.5,0.24,0.035),smoothstep(0.18,0.43,seed));
                    float impulse = square(square(square(0.5+0.5*cos(11.0*age-5.0*t+1.23*root))));
                    // Smaller strands twist around the lit axon, crossing it
                    // more tightly at the end. Luminous beads ride the twist.
                    if (abs(depth)<6.0 && seed>0.23) {
                        float helix = 11.0*y+3.8*sin(y*4.3+phase)+2.0*t+32.0*seed;
                        float radiusB = (0.016+0.037*id)*smoothstep(0.0,0.24,age)*distal;
                        float fibreX = x-stem-radiusB*sin(helix);
                        float fibre = 1.0-smoothstep(0.0,aa+0.0028,abs(fibreX));
                        float beads = square(square(square(0.5+0.5*cos(67.0*y+0.66*(helix-2.0*t)+2.0*t))));
                        vec3 silk = mix(pigment,vec3(0.29,0.92,1.26),0.52+0.39*cos(helix));
                        color += silk*fibre*opacity*min(1.0,0.005/aa)*(0.19+beads*(0.39+0.96*impulse));
                    }
                    // A pulse travels into the loose ends, tinting the filament
                    // in its wake and lighting individual transparent vesicles.
                    float crest = square(square(impulse));
                    vec3 wake = mix(vec3(0.092,0.88,1.13),vec3(0.68,0.18,1.22),id);
                    pigment = mix(pigment,wake,smoothstep(0.18,0.91,f)*(0.26+0.49*impulse));
                    float pearl = exp(-square(d/(aa+0.011+0.009*id)))*dots*crest;
                    color += vec3(0.21,0.671,0.911)*opacity*(impulse*(0.34*glow+1.8*line*dots)+2.25*pearl)*radiance;
                    color += pigment*(line*(0.141+0.191*id+0.167*dots+0.431*flash)+0.053*glow)*opacity*(0.3+radiance);
                    mask = max(mask,line*opacity);
                }
            }
        }
        if (abs(depth)<6.0 && y> -0.143 && y<2.491 && abs(x)<0.971) {
            // Taper the shift at the sampled cross-section bounds.
            float shift = smoothstep(0.0,0.43,y)*(1.0-smoothstep(1.97,2.37,y));
            vec2 local = vec2(x,y)-0.16*shear*shift*(1.0-smoothstep(0.63,0.89,abs(x)));
            // A slow swell carries finer crinkles across adjoining lobes.
            vec2 fold = sin(local.yx*33.17+vec2(t,2.0*t)+1.73*cos(local*42.17));
            vec2 neck = local+fold*0.0091+0.0029*sin(79.3*local+3.71*fold);
            vec4 flesh = oralArm(neck,min(0.022,aa),t);
            float contain = smoothstep(-0.143,-0.061,y)*(1.0-smoothstep(2.37,2.491,y));
            float lace = flesh.a*contain*(1.0-smoothstep(0.891,0.971,abs(x)));
            color = mix(color,flesh.rgb,lace);
            mask = max(mask,lace);
        }
        // Folded translucent oral arms inside the circle of filaments.
        if (y> -0.13 && y<1.701 && abs(x)<0.752) {
            for (int i = 0; i<7; i++) {
                float k = float(i);
                float a = k*2.4;
                float q = a+4.0*y+2.0*t;
                float span = 1.23+0.47*cos(a);
                if (y>=span) { continue; }
                float r = 1.0-smoothstep(0.52,span,y);
                float m = 0.35*sin(a)+0.16*sin(q)+0.069*sin(3.71*a+10.84*y);
                float twist = 0.026+0.096*abs(cos(q*2.0));
                float g = 24.0*y+2.8*sin(7.0*y+a)+t*3.0;
                float fold = sin(g)+0.36*sin(3.0*g+5.0*a);
                float u = (x-m-0.029*fold)/twist;
                if (abs(u)>=1.08) { continue; }
                float lace = 1.0-smoothstep(0.79,1.08,abs(u));
                float spark = exp(-11.0*abs(abs(u)-0.84));
                float light = square(0.5+0.5*sin(2.0*g+4.0*u));
                vec3 fiber = vec3(0.42,0.029,0.067)+vec3(0.85,0.27,0.24)*light*(0.24+0.83*lace);
                fiber += vec3(1.6,0.79,0.23)*spark;
                // Thread the translucent folds with a finer curled margin.
                float embroidery = 0.76+0.11*sin(4.0*g+2.8*u)+0.05*cos(7.0*g+2.0*q);
                float frill = exp(-21.0*abs(abs(u)-embroidery));
                float beats = square(square(0.5+0.5*sin(8.0*y-5.0*t+a)));
                fiber += vec3(0.28,0.78,0.94)*frill*(0.16+0.93*beats);
                float grooves = square(0.5+0.5*cos(u*18.0+1.25*sin(g)+1.93*a));
                fiber *= 0.54+0.12*grooves+0.37*square(cos(g+4.2*u))+0.24*beats;
                fiber += vec3(0.06,0.29,0.33)*grooves*beats*lace;
                float density = lace*r*0.74*smoothstep(-0.13,0.08,y);
                if (abs(depth)<6.0) { density *= 0.097; }
                color = mix(color,fiber*(0.55+radiance),density);
                mask = max(mask,density);
            }
        }
    }
    color = mix(color,front.rgb,front.a);
    float thickness = 0.31*(1.0-smoothstep(0.0,2.5,-p.y));
    if (back.a>0.34) { thickness = -chord; }
    if (front.a>0.34) { thickness = chord; }
    float hit = view.z-turn*min(0.81*view.z,width*thickness/rayLength);
    if (hit>=bg.a) { return bg; }
    float waterDepth = mix(abs(depth),hit*rayLength/0.519,turn);
    float transmission = exp(-0.141*max(0.0,waterDepth-4.0));
    // Water attenuates the contribution at this depth. Carry the existing
    // background through the transparent gaps exactly, even in overlaps.
    vec3 fog = mix(vec3(0.082,0.76,1.1),vec3(1.0),transmission);
    float crossing = smoothstep(0.018,0.31,range/width);
    vec3 finalColor = bg.rgb+(color-bg.rgb)*fog*transmission*crossing;
    if (mask*crossing > 0.34) { return vec4(finalColor,hit); }
    return vec4(finalColor,bg.a);
}


// A banked ray narrows toward the swept tip. The leading edge
// rises before the rest of the fin.
vec4 mantaSurface(vec2 projected, float scale, float heading, float vertical, float path, float t, float k, float aa) {
    vec2 q = projected;
    float sideProfile = smoothstep(0.0,0.43,abs(heading));
    if (heading<0.0) { q.x = -q.x; }
    q.x /= 0.41+0.59*abs(heading);
    if (abs(q.y)>1.48*scale || q.x< -2.24*scale || q.x>0.98*scale) { return vec4(0.0); }
    float beat = 6.0*t+1.53*k;
    float bank = 0.047*sin(3.0*t+0.9*k)-atan(6.2831853*vertical/path);
    q = spin(q/scale,bank*sideProfile);
    float body = length((q-vec2(0.049,0.0))*vec2(0.248,1.0))-0.128;
    float fin = min(abs(q.y-0.068+0.49*square(q.x-0.641)),abs(q.y+0.056-0.41*square(q.x-0.627)));
    float horn = max(fin-0.023,abs(q.x-0.54)-0.119);
    float whip = q.y+0.014-0.068*sin(3.94*q.x+beat)*smoothstep(0.32,1.63,-q.x);
    float tail = max(abs(whip)-0.006-0.012*smoothstep(-1.75,-0.39,q.x),abs(q.x+1.05)-0.704);
    float cover = 1.0-smoothstep(-aa,aa,min(min(body,horn),tail));
    float foil = 0.0;
    float silver = 0.0;
    for (int j = 0; j<2; j++) {
        float side = float(j);
        float stroke = beat-0.56*side;
        float lift = 0.44-0.79*side+0.52*sin(stroke);
        // When an edge turns toward the eye, fade out its projected area
        // before the signed span changes sides or approaches a singularity.
        if (abs(lift)<=0.035) { continue; }
        float sweep = 0.81+0.19*cos(stroke)+0.21*side;
        float span = q.y/lift;
        float u = clamp(span,0.0,1.0);
        float bend = u*(1.0-u)*cos(stroke);
        float chord = q.x+sweep*u*(0.52+0.48*u)+0.26*bend;
        float lead = chord-(1.0-u)*(0.44+0.32*u);
        float trail = -chord-0.47*square(1.0-u)-0.13*u*(1.0-u);
        float edge = max(lead,trail);
        float wing = max(max(-span,span-1.0)*abs(lift),edge*max(0.22,abs(lift))/sweep);
        float visible = (1.0-smoothstep(-aa,aa,wing))*smoothstep(0.035,0.16,abs(lift));
        float contour = exp(-21.0*abs(lead));
        silver += visible*contour*(0.48+0.42*cos(stroke-1.5*u));
        float spots = square(square(0.5+0.5*cos(58.0*u+6.3*side)));
        silver += visible*exp(-145.0*square(lead+0.17))*(0.12+0.44*spots);
        foil += visible*square(0.5+0.5*cos(stroke-1.8*u))*(0.31+0.49*u);
        cover = max(cover,visible);
    }
    // Head-on, the paired fins span the projected body. Their symmetry
    // keeps the silhouette continuous as the projected direction reverses.
    float sweepX = abs(q.x);
    float wingY = 0.43*sin(beat-0.56*sweepX)*sweepX;
    float leading = max(abs(q.y-wingY)-0.139*(1.0-0.71*sweepX),sweepX-0.88);
    cover = mix(1.0-smoothstep(-aa,aa,leading),cover,sideProfile);
    foil = mix(0.41+0.32*cos(beat-1.71*sweepX),foil,sideProfile);
    silver = mix(0.54*exp(-17.0*abs(leading)),silver,sideProfile);
    float gills = square(0.5+0.5*cos(76.0*q.x-4.1*q.y));
    gills *= sideProfile*exp(-56.0*square(q.x-0.15)-540.0*square(q.y+0.071));
    vec3 skin = vec3(0.003,0.022,0.048)+vec3(0.016,0.065,0.084)*foil;
    skin += vec3(0.024,0.18,0.24)*(silver+0.21*gills)*(0.34+sunlight);
    return vec4(skin,cover);
}

vec4 manta(vec4 bg, vec2 p, vec2 cam, float t, float k, float px) {
    float depth = 25.4+5.3*k;
    float drift = 0.073*k+0.038*sin(t+1.38*k);
    float scale = 0.167-0.064*k;
    float height = 0.295+0.038*sin(2.0*t-0.64)+drift;
    // Give the trailing ray and both whips room to leave even a panoramic
    // frame before the loop restarts. Bank with the tangent of the path.
    float path = max(2.91,resolution.x/resolution.y+1.08);
    float shift = path*(0.5-fract(time))-0.025+0.26*k;
    vec2 center = vec2(-shift,height)-cam/depth;
    vec4 view = swimmerView(p,center,depth);
    if (view.z<=0.0 || view.z>=bg.a) { return bg; }
    vec2 q = view.xy;
    if (!rigChanged()) {
        q = p+cam/depth;
        q.y -= height;
        q.x += shift;
    }
    vec3 axis = swimmerAxis(center,depth);
    float heading = axis.z/max(0.18,length(axis.xz));
    float vertical = 0.076*cos(2.0*t-0.64)+0.038*cos(t+1.38*k);
    float aa = clamp(1.47*px*view.w/scale,0.00001,max(0.17,1.47*px/scale));
    vec4 fin = mantaSurface(q,scale,heading,vertical,path,t,k,aa);
    float cover = fin.a;
    // The route ends outside the authored composition. A side view can
    // see its distant ends, where the swimmers recede into the water.
    float range = view.z*length(rigRay(p));
    float route = min(fract(time),1.0-fract(time))*path;
    cover *= smoothstep(0.0,0.071,route)*smoothstep(0.04,0.47,range);
    float excess = max(0.0,range/0.519-depth)*swimmerTurn(depth);
    float haze = (0.69-0.22*k)*cover*exp(-0.071*excess);
    return vec4(mix(bg.rgb,fin.rgb,haze),mix(bg.a,view.z,step(0.5,cover)));
}

// The silver flank turns away as a fish swims toward the eye.
vec4 fishSurface(vec2 projected, float heading, float bend, float radius, float pixelWidth, float x, float t, float seed, float size) {
    float dx = projected.x;
    float dy = projected.y;
    float sideView = smoothstep(0.0,0.61,abs(heading));
    if (heading<0.0) { dx = -dx; }
    float stroke = sin((29.0+floor(seed*11.0))*t+73.0*seed);
    vec2 q = spin(vec2(dx,dy)/radius,-atan(bend)-0.062*stroke);
    q.y -= 0.115*square(max(0.0,-q.x))*stroke;
    float aa = max(0.00001,0.69*pixelWidth/radius);
    float profile = (0.19+0.11*size)*(1.0-square((q.x-0.17)*1.20))*(1.0+0.48*q.x);
    float body = max(abs(q.y)-profile,abs(q.x-0.17)-0.84);
    float tail = max(abs(q.y)+0.78*(q.x+0.53),-q.x-0.83-0.72*abs(q.y));
    tail = max(tail,-q.x-1.13);
    float nose = length(vec2(0.85*dx,dy))/radius-0.29;
    float mask = 1.0-smoothstep(-aa,aa,mix(nose,min(body,tail),sideView));
    float flank = exp(-11.0*abs(q.y+0.03))*smoothstep(-0.54,-0.1,q.x);
    float glint = square(square(square(0.5+0.5*cos(8.0*t-4.3*x+12.0*seed))));
    float eye = 1.0-smoothstep(0.028,0.067+aa,length(q-vec2(0.66,0.068)));
    vec3 silver = vec3(0.003,0.024,0.047)*(0.64+0.89*size);
    float back = exp(-16.0*abs(q.y-profile+0.05))*smoothstep(-0.61,-0.08,q.x);
    silver += vec3(0.054,0.22,0.27)*flank*(0.29+2.2*glint);
    silver += vec3(0.098,0.32,0.51)*back*(0.14+0.77*glint);
    silver += vec3(0.49,0.87,1.0)*eye*(0.47+glint);
    silver = mix(vec3(0.014,0.081,0.124)*(0.54+glint),silver,sideView);
    return vec4(silver,mask);
}

// A shoal slips through the light shafts behind the nearest bell.
// Each lane wraps in world space. Steering follows the tangent to the
// moving ribbon as seen by a fish swimming along it.
vec4 shoal(vec4 bg, vec2 p, vec2 cam, float t, float px) {
    vec4 color = bg;
    if (!rigChanged() && (p.y < -0.27 || p.y > 0.49)) { return color; }
    float flow = 3.96/6.2831853;
    for (int j = 0; j<6; j++) {
        float lane = float(j);
        float depth = 9.96-0.61*lane;
        float phase = 0.22*lane+0.28*sin(t+lane);
        vec3 ray = rigRay(p);
        vec3 eyePos = rigEye();
        float turn = swimmerTurn(depth);
        // Restrict the search to cells touched by the ray inside this
        // school. Grazing rays may meet several fish in a single lane.
        float gap = 0.519*depth-eyePos.z;
        float slab = 0.043*depth*turn;
        float nearHit = 0.0;
        float farHit = 56.0/length(ray);
        if (abs(ray.z)>0.00001) {
            float mid = gap/ray.z;
            float halfSpan = slab/abs(ray.z);
            nearHit = max(nearHit,mid-halfSpan);
            farHit = min(farHit,mid+halfSpan);
        } else if (abs(gap)>slab) { continue; }
        if (nearHit>farHit) { continue; }
        vec2 origin = eyePos.xy+cam;
        vec2 start = (origin+ray.xy*nearHit)/depth-vec2(0.0,0.081);
        vec2 endPoint = (origin+ray.xy*farHit)/depth-vec2(0.0,0.081);
        if (min(start.y,endPoint.y)>0.48 || max(start.y,endPoint.y)< -0.26) { continue; }
        if (!rigChanged()) { start = p+cam/depth; endPoint = start; }
        float grid = (start.x+phase-flow*t)/0.09;
        float last = (endPoint.x+phase-flow*t)/0.09;
        float stepX = 1.0;
        if (ray.x<0.0) { stepX = -1.0; }
        float firstCell = floor(grid-stepX*0.083*turn);
        float lastCell = floor(last+stepX*0.083*turn);
        for (int jCell = 0; jCell<28; jCell++) {
            float cell = firstCell+stepX*float(jCell);
            if ((cell-lastCell)*stepX>0.0) { break; }
            float wrapped = cell-44.0*floor(cell/44.0);
            vec2 id = vec2(wrapped,lane);
            float seed = hashCell(ivec2(id));
            float size = hashCell(ivec2(id+vec2(26.0,75.0)));
            float offset = 0.5+0.31*(seed-0.5);
            float dx = 0.09*(fract(grid)-offset);
            float x = start.x-dx;
            if (rigChanged()) { x = 0.09*(cell+offset)+flow*t-phase; }
            float school = cos((wrapped+offset)*(12.5663706/44.0)-0.53*lane);
            if (school < -0.13+0.91*size) { continue; }
            float w = 3.7*x-1.0*t;
            float v = 6.41*x-3.0*t;
            float height = 0.114+0.102*sin(w)+0.036*sin(v+0.09*lane)+0.055*(tide-0.5);
            float spread = 0.045+0.044*school;
            float spacing = spread*(0.38*(lane-2.5)+0.53*(size-0.5));
            vec2 center = vec2(x,height+spacing)-cam/depth;
            vec4 view = swimmerView(p,center,depth);
            if (view.z<=0.0 || view.z>=color.a) { continue; }
            float dy = start.y-height-spacing;
            if (rigChanged()) { dx = view.x; dy = view.y; }
            float range = view.z*length(ray);
            float heading = swimmerAxis(center,depth).z;
            float radius = (0.014+0.009*hashCell(ivec2(id+vec2(14.0,7.0))))*(0.83+0.044*lane);
            float pixelWidth = min(view.w*px,max(px,0.31*radius));
            if (abs(dy)>1.08*radius+pixelWidth || abs(dx)>1.29*radius+pixelWidth) { continue; }
            float velocity = flow-0.28*cos(t+lane);
            float bend = (3.7-1.0/velocity)*0.102*cos(w)+(6.41-3.0/velocity)*0.036*cos(v+0.09*lane);
            vec4 fish = fishSurface(vec2(dx,dy),heading,bend,radius,pixelWidth,x,t,seed,size);
            float mask = fish.a;
            float haze = (0.48+0.063*lane)*exp(-0.13*turn*max(0.0,range/0.519-depth));
            mask *= smoothstep(0.006,0.09,range);
            color = vec4(mix(color.rgb,fish.rgb,mask*haze),mix(color.a,view.z,step(0.59,mask)));
        }
    }
    return color;
}

// The return current follows its own path in the opposite direction.
// Compare the local tangent with its original bearing to keep heading
// and foreshortening continuous across the path.
float rearHeading(vec3 centerWorld, vec3 eyePos) {
    vec3 delta = centerWorld-eyePos;
    float span = max(0.18*length(delta),length(delta.xz));
    return clamp(dot(delta.xz,centerWorld.xz)/max(0.00001,span*length(centerWorld.xz)),-1.0,1.0);
}

vec4 rearTangent(vec3 eye, vec3 ray, float rayLen, vec3 centerWorld) {
    vec3 toC = centerWorld-eye;
    float dist = length(toC);
    if (dist < 0.00001) { return vec4(0.0,0.0,-1.0,100.0); }
    vec3 fwd = toC/dist;
    float denom = dot(ray,fwd);
    if (denom <= 0.00001) { return vec4(0.0,0.0,-1.0,100.0); }
    float hitDist = dist/denom;
    float hitAlpha = hitDist/max(0.00001,rayLen);
    vec3 upRef = vec3(0.0,1.0,0.0);
    if (dot(fwd.xz,fwd.xz)<0.00000001) { upRef = vec3(0.0,0.0,1.0); }
    vec3 right = normalize(cross(upRef,fwd));
    vec3 up = cross(fwd,right);
    vec3 delta = ray*hitDist-toC;
    return vec4(dot(delta,right),dot(delta,up),hitDist,hitAlpha);
}

// The higher rays arc through the return current.
vec4 rearManta(vec4 bg, vec3 eye, vec3 ray, float rayLen, vec2 cam, float t, float k, float px) {
    float dAbs = 24.4+4.8*k;
    float phase = 0.22+0.48*k;
    float path = 3.20;
    float uPos = path*(fract(fract(time)+phase)-0.5);
    float edgeFade = 1.0-smoothstep(1.26,1.56,abs(uPos));
    if (edgeFade <= 0.001) { return bg; }
    float yBase = 0.24+0.045*k;
    float yOsc = 0.036*sin(2.0*t-0.64+1.4*k)+0.030*sin(t+1.38*k);
    float vertical = 0.072*cos(2.0*t-0.64+1.4*k)+0.030*cos(t+1.38*k);
    vec3 centerW = vec3(-uPos*dAbs-cam.x,(yBase+yOsc+0.081)*dAbs-cam.y,-0.519*dAbs);
    vec4 tp = rearTangent(eye,ray,rayLen,centerW);
    if (tp.z < 0.0 || tp.w >= bg.a) { return bg; }
    float scale = 0.165-0.058*k;
    float worldScale = scale*dAbs;
    float heading = rearHeading(centerW,eye);
    float aa = clamp(1.47*px*(tp.z/0.519)/worldScale,0.00001,max(0.17,1.47*px/scale));
    vec4 fin = mantaSurface(tp.xy,worldScale,heading,vertical,path,t,k,aa);
    float cover = fin.a*edgeFade*smoothstep(0.02,0.25,length(centerW-eye));
    float atten = exp(-0.025*max(0.0,tp.z/0.519-dAbs));
    float haze = (0.69-0.22*k)*cover*atten;
    return vec4(mix(bg.rgb,fin.rgb,haze),mix(bg.a,tp.w,step(0.5,cover)));
}

// The shoal winds between the returning bells.
vec4 rearShoal(vec4 bg, vec3 eye, vec3 ray, float rayLen, vec2 cam, float t, float px) {
    vec4 color = bg;
    float flow = 3.96/6.2831853;
    for (int j = 0; j < 3; j++) {
        float lane = float(j);
        float dAbs = 11.4-1.15*lane;
        vec3 centerW = vec3(-0.16*dAbs-cam.x,(0.06-0.02*lane+0.081)*dAbs-cam.y,-0.519*dAbs);
        vec4 tp = rearTangent(eye,ray,rayLen,centerW);
        if (tp.z < 0.0 || tp.w >= color.a) { continue; }
        vec2 s = tp.xy/dAbs;
        if (abs(s.x) > 0.96 || abs(s.y) > 0.42) { continue; }
        float edgeFade = 1.0-smoothstep(0.66,0.96,abs(s.x));
        float pxS = px*(tp.z/(0.519*dAbs));
        float phase = 1.15+0.27*lane+0.28*sin(t+lane);
        float grid = (s.x+phase-flow*t)/0.09;
        float cell = floor(grid);
        float wrapped = cell-44.0*floor(cell/44.0);
        vec2 id = vec2(wrapped,lane+7.0);
        float seed = hashCell(ivec2(id));
        float size = hashCell(ivec2(id+vec2(26.0,75.0)));
        float offset = 0.5+0.31*(seed-0.5);
        float dx = 0.09*(fract(grid)-offset);
        float x = s.x-dx;
        float school = cos((wrapped+offset)*(12.5663706/44.0)-0.53*lane);
        if (school < -0.10+0.89*size) { continue; }
        float w = 3.7*x-1.0*t;
        float v = 6.41*x-3.0*t;
        float height = 0.02+0.096*sin(w)+0.034*sin(v+0.11*lane)+0.055*(tide-0.5);
        float spread = 0.044+0.042*school;
        float dy = s.y-height-spread*(0.42*(lane-1.0)+0.53*(size-0.5));
        float radius = (0.014+0.009*hashCell(ivec2(id+vec2(14.0,7.0))))*(0.85+0.055*lane);
        if (abs(dy) > 1.08*radius+pxS || abs(dx) > 1.29*radius+pxS) { continue; }
        float velocity = flow-0.28*cos(t+lane);
        float bend = (3.7-1.0/velocity)*0.096*cos(w)+(6.41-3.0/velocity)*0.034*cos(v+0.11*lane);
        float heading = rearHeading(centerW,eye);
        vec4 fish = fishSurface(vec2(dx,dy),heading,bend,radius,pxS,x,t,seed,size);
        float cover = fish.a*edgeFade*smoothstep(0.02,0.25,length(centerW-eye));
        float atten = exp(-0.045*max(0.0,tp.z/0.519-dAbs));
        float haze = (0.48+0.075*lane)*cover*atten;
        color = vec4(mix(color.rgb,fish.rgb,haze),mix(color.a,tp.w,step(0.59,cover)));
    }
    return color;
}

vec4 rearMedusaSpec(int i) {
    // Screen position, depth magnitude and world radius, ordered back to front.
    if (i == 0) { return vec4(0.56,0.20,22.8,1.32); }
    if (i == 1) { return vec4(-0.66,0.16,20.4,1.36); }
    if (i == 2) { return vec4(0.22,0.26,17.8,1.18); }
    if (i == 3) { return vec4(-0.46,-0.10,15.8,1.24); }
    if (i == 4) { return vec4(1.12,0.06,13.8,1.26); }
    if (i == 5) { return vec4(-1.08,0.11,12.2,1.24); }
    return vec4(0.44,-0.04,10.2,1.12);
}

vec4 rearStream(vec4 bg, vec2 screenPos, vec2 cam, float t, float px) {
    if (!rigChanged()) { return bg; }
    vec3 rawRay = rigRay(screenPos);
    float rayLen = length(rawRay);
    vec3 ray = rawRay/max(0.00001,rayLen);
    vec3 eye = rigEye();

    vec4 col = bg;
    col = rearManta(col,eye,ray,rayLen,cam,t,1.0,px);
    col = rearManta(col,eye,ray,rayLen,cam,t,0.0,px);

    for (int i = 0; i < 7; i++) {
        float k = float(i);
        vec4 spec = rearMedusaSpec(i);
        float dAbs = spec.z;
        vec2 drift = vec2(0.062*sin(t+2.1*k+0.7),0.055*cos(2.0*t+6.4*k+1.1));
        vec2 center = spec.xy+drift+vec2(cam.x,-cam.y)/dAbs;
        float f = 0.5+0.45*sin(4.0*t+2.6*k+0.9);
        float radius = spec.w*(1.0-0.24*f)/dAbs;
        float tilt = 0.58*sin(k*1.3+t+0.5);
        col = medusa(col,screenPos,center,radius,-dAbs,t+k+1.4,tilt,f,px);
    }

    col = rearShoal(col,eye,ray,rayLen,cam,t,px);

    float fDepth = 5.85;
    float fRadius = 1.16*(1.0-0.20*pulse)/fDepth;
    vec2 fCenter = vec2(-0.22+0.044*sin(2.0*t),0.07+0.030*sin(3.0*t))+vec2(cam.x,-cam.y)/fDepth;
    float fTilt = -0.58+0.28*cos(t-1.12)+0.08*sin(3.0*t);
    col = medusa(col,screenPos,fCenter,fRadius,-fDepth,t,fTilt,pulse,px);

    return col;
}

vec4 draw(vec2 pixel) {
    float t = 6.2831853*fract(time);
    vec2 p = centered(pixel);
    float px = rigFov()*max(1.0/resolution.y,1.16/resolution.x);
    vec2 cam = eyeShift();
    vec4 col = vec4(waterAt(pixel/resolution),100.0);
    col = rearStream(col,p,cam,t,px);
    col = manta(col,p,cam,t,1.0,px);
    col = manta(col,p,cam,t,0.0,px);
    for (int i = 0; i<9; i++) {
        float k = float(i);
        float side = 1.0-2.0*(k-2.0*floor(0.5*k));
        float seed = hashCell(ivec2(vec2(k,17.0)));
        float depth = 24.0-1.65*k;
        vec2 center = vec2(side*(0.21+0.76*seed),0.49*hashCell(ivec2(vec2(k,3.0)))-0.195);
        center += vec2(0.065*sin(t+2.2*k),0.06*cos(2.0*t+7.9*k))-cam/depth;
        float f = 0.5+0.45*sin(4.0*t+3.0*k);
        float radius = (0.79+0.78*seed)*(1.0-0.24*f)/depth;
        col = medusa(col,p,center,radius,depth,t+k,0.63*sin(k+t),f,px);
    }
    col = shoal(col,p,cam,t,px);
    float depth = 5.28-1.28*approach;
    float radius = 1.53*(1.0-0.20*pulse)/depth;
    vec2 center = vec2(0.181+0.053*sin(2.0*t),0.081+0.036*sin(t*3.0))-cam/depth;
    col = medusa(col,p,center,radius,depth,t,0.781+0.331*cos(t-1.471)+0.091*sin(3.0*t),pulse,px);
    return col;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
