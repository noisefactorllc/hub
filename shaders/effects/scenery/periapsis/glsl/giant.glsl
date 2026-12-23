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
uniform float inclination;
uniform float bank;
uniform float eclipse;
uniform float shear;
uniform float ice;
uniform float debris;
uniform float focus;
uniform float corona;
uniform float halo;
uniform sampler2D flowTex;
out vec4 fragColor;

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


float turbulence(vec2 start) {
    vec2 p = start;
    float f = 0.0;
    float gain = 0.53;
    for (int i = resolution.x<0.0 ? 1 : 0; i < 6; i++) {
        f += gain*noise2(p);
        p = vec2(1.61*p.x-1.27*p.y,1.27*p.x+1.61*p.y)+vec2(16.7,35.8);
        gain *= 0.5;
    }
    return f;
}

// A luminous cloud of cold stars crosses the sun's line of sight.
vec3 starfield(vec2 p, float aa, float phase) {
    vec2 sky = spin(p,-0.61)*vec2(1.9,4.7);
    float drift = turbulence(sky);
    float nebula = turbulence(sky*1.74+2.2*vec2(drift,1.6*drift));
    float lane = exp(-1.3*abs(sky.y+0.94-1.8*drift));
    vec3 col = vec3(0.004,0.006,0.014)+vec3(0.08,0.164,0.33)*lane*pow(nebula,2.6);
    col += vec3(0.23,0.095,0.16)*pow(drift,4.5)*(0.3+lane);
    for (int i = resolution.x<0.0 ? 1 : 0; i < 3; i++) {
        float k = float(i);
        float freq = 13.0*pow(3.1,k);
        vec2 g = p*freq;
        vec2 cell = floor(g);
        float h = hashCell(ivec2(cell));
        vec2 v = fract(g)-vec2(0.18)-0.64*vec2(hashCell(ivec2(cell+vec2(12.0,31.0))),hashCell(ivec2(cell+vec2(17.0,44.0))));
        float r = length(v)/(freq*(0.00036+0.44*aa+0.0004*(2.0-k)));
        float br = pow(h,7.0)*(0.86+0.14*cos(3.0*phase+42.0*h));
        vec3 tint = mix(vec3(0.46,0.77,1.0),vec3(1.0,0.62,0.36),hashCell(ivec2(cell+vec2(77.0))));
        col += tint*br*(exp(-r*r)+0.047*exp(-0.65*r))*5.5/(1.0+4.0*k);
    }
    return col;
}


vec4 cell(ivec2 pos) {
    return texelFetch(flowTex,pos & ivec2(511,127),0);
}

vec2 velocity(vec2 p) {
    ivec2 q = ivec2(floor(p));
    vec2 f = fract(p);
    return mix(mix(cell(q).xy,cell(q+ivec2(1,0)).xy,f.x),
               mix(cell(q+ivec2(0,1)).xy,cell(q+ivec2(1,1)).xy,f.x),f.y);
}

float gap(float r, float position, float width, float aa) {
    return smoothstep(width,width+aa,abs(r-position));
}

// The same divisions determine extinction both on the projected ice
// and on rays traced from the moving cloud tops back toward the sun.
float divisions(float r, float width) {
    float veil = smoothstep(1.13,1.42,r)*(1.0-smoothstep(2.36,2.49,r));
    float fine = 1.0-smoothstep(0.006,0.031,width);
    float strata = gap(r,1.363,0.008,width)*gap(r,1.903,0.011,width)*gap(r,2.253,0.017,width);
    veil *= mix(1.0,strata,0.91*fine);
    return veil*gap(r,1.77,0.068,width)*gap(r,2.14,0.019,width)*gap(r,1.508,0.009,width);
}

// Magnetic curtains fold around a tilted dipole. Trace the visible
// hemisphere in magnetic coordinates to keep the footpoints on the globe.
vec3 curtains(vec3 n, vec3 axis, float phase, float light, float facing) {
    vec3 pole = normalize(axis + vec3(0.115 * cos(phase), 0.0, 0.115 * sin(phase)));
    float lat = dot(n, pole);
    if (lat < 0.56 || lat > 0.996 || light > 0.48) { return vec3(0.0); }
    vec3 radial = n - lat * pole;
    vec2 band = vec2(radial.x, radial.z) / max(0.04, length(radial));
    vec2 arc = spin(band, phase);

    float kinkA = noise2(arc * 5.5 + vec2(0.55 * cos(phase * 3.0), 0.78 * sin(phase)));
    float kinkB = noise2(arc * 13.0 - vec2(0.45 * sin(phase * 2.0), 0.62 * cos(phase)) + vec2(kinkA * 1.4));
    float drape = noise2(arc * 28.0 + vec2(kinkA * 1.8));
    float fineRay = pow(noise2(arc * 78.0 + vec2(kinkB * 2.2)), 2.6);

    float hA = lat - 0.775 - 0.093 * kinkA - 0.013 * drape;
    float hB = lat - 0.835 - 0.064 * kinkB + 0.015 * drape;
    float wA = 0.007 + 0.009 * kinkA;
    float wB = 0.009 + 0.012 * kinkB;
    float nightMask = 1.0 - smoothstep(0.06, 0.44, light);
    float limbVis = smoothstep(0.04, 0.28, facing);

    float rays = 0.19 + 0.69 * drape + 1.285 * fineRay;
    float ribA = exp(-abs(hA) / wA) * smoothstep(-0.045, 0.012, hA);
    float ribB = 0.47 * exp(-abs(hB) / wB) * smoothstep(-0.035, 0.010, hB);
    float curtain = (ribA + ribB) * rays * nightMask * limbVis;

    vec3 emeraldLow = vec3(0.094, 1.41, 0.739);
    vec3 tealMid = vec3(0.08, 0.88, 0.92);
    vec3 violetTop = vec3(0.26, 0.18, 0.78);
    vec3 plasma = mix(emeraldLow, tealMid, smoothstep(0.0, 0.038, hA));
    plasma = mix(plasma, violetTop, smoothstep(0.035, 0.095, hA) * 0.55);
    // Field lines continue above the two folded lower edges. Attenuate
    // the crown as its line of sight crosses the illuminated side.
    float tip = exp(-abs(hA-0.032)*31.0)*smoothstep(0.003,0.047,hA);
    float comb = 0.25+0.91*fineRay+0.49*drape;
    vec3 airglow = mix(tealMid,violetTop,smoothstep(0.028,0.079,hA));
    return plasma*curtain*(0.37+0.49*kinkA)+airglow*tip*comb*nightMask*limbVis*0.297;
}

// Condensation grows in the cool upper deck. Its shorter advection
// time separates fast cloud tops from the deep stream underneath.
float water(vec2 parcel) {
    vec2 p = parcel*vec2(5.4,15.5);
    vec2 wind = vec2(noise2(p+vec2(6.13,2.1)),noise2(p-vec2(1.4,7.1)));
    vec2 uv = p+1.42*(wind-vec2(0.5));
    float billow = turbulence(uv);
    // Erode the borders of the cell into lobes carried by the upper wind.
    vec2 billows = uv*5.8+vec2(1.8*billow,wind.y);
    float folds = abs(2.0*noise2(billows)-1.0);
    float curls = abs(2.0*noise2(2.37*billows+vec2(folds))-1.0);
    return smoothstep(0.32,0.82,billow+0.22*(0.33-folds)+0.109*(0.34-curls));
}

// A warm, persistent storm trapped between the zonal jets. Transport its
// outer folds with the projected wind, leaving the quiet core coherent.
vec3 cyclone(vec3 deck, vec2 chart, vec2 current, float phase, float sun, float occlusion, float veil) {
    vec2 q = (chart+vec2(0.063,-0.402))*vec2(3.16,5.49);
    float radius2 = dot(q,q);
    if (radius2>2.56) { return deck; }
    // Material at the core turns as a solid body. Outside the eyewall
    // the projected jet stretches the spiral into breaking cloud streets.
    vec2 wrack = current*smoothstep(0.013,0.52,radius2);
    vec2 gust = vec2(sin(phase),cos(phase));
    float bow = noise2(q*3.1+gust+1.4*wrack);
    vec2 wind = q+0.20*wrack+vec2(0.13,-0.16)*(bow-0.5);
    float winding = (3.51+1.74*shear)/(0.68+dot(wind,wind));
    vec2 curl = spin(wind,winding+phase);
    float eddy = noise2(curl*4.1+wrack*2.4);
    float distanceToEye = length(wind)+0.15*(eddy-0.5);
    float storm = 1.0-smoothstep(0.47,1.40,distanceToEye);
    storm *= 1.0-smoothstep(1.85,2.56,radius2);
    // Unequal coils wind down into the eyewall. Shadow the inward-facing
    // sides and keep some translucent blue cloud above the copper deck.
    vec2 filament = curl+0.33*wrack+vec2(0.11,0.18)*(eddy-0.5);
    float billow = turbulence(filament*vec2(2.46,4.18)+vec2(12.8,7.5));
    float vapor = noise2(filament*vec2(6.5,11.3)+vec2(billow));
    float crests = smoothstep(0.30,0.74,billow+0.18*(vapor-0.5));
    float wall = exp(-11.0*abs(distanceToEye-0.29));
    float umbra = smoothstep(0.095,0.245,distanceToEye);
    vec3 rust = mix(vec3(0.063,0.008,0.013),vec3(0.76,0.17,0.048),crests);
    vec3 cap = mix(vec3(1.02,0.46,0.164),vec3(1.36,0.94,0.68),vapor);
    vec3 clouds = mix(rust,cap,0.73*wall+0.26*crests);
    float anvil = smoothstep(0.41,0.82,bow+0.42*(vapor-0.5));
    clouds = mix(clouds,vec3(0.52,0.49,0.47),anvil*0.66*crests);
    clouds *= 0.73+0.47*eddy;
    float ridge = smoothstep(-0.12,0.33,q.x+0.46*q.y);
    clouds *= (0.29+0.64*sun+0.19*ridge)*(1.0-0.68*occlusion);
    clouds += vec3(0.18,0.45,0.77)*smoothstep(0.68,0.90,billow)*ridge;
    // The wall rises above the deck. Pick out sunward curls along each coil.
    vec2 grain = filament*vec2(21.0,29.0)+vec2(2.4*vapor,3.71*billow);
    float ridges = 1.0-abs(noise2(grain)*2.0-1.0);
    float rime = noise2(2.11*grain+vec2(0.91*ridges));
    float foam = smoothstep(0.45,0.93,ridges*0.54+0.46*rime);
    float windward = clamp(0.5+(wind.x+0.42*wind.y)*0.46/max(distanceToEye,0.04),0.0,1.0);
    float plume = (0.22+0.78*windward)*(0.49+sun)*(1.0-occlusion);
    clouds *= 0.63+0.49*ridges+0.34*rime;
    clouds += vec3(1.12,0.67,0.4)*plume*foam*(0.44*crests+0.78*wall);
    clouds += vec3(0.62,0.39,0.18)*wall*windward*(1.0-occlusion)*(0.35+foam);
    clouds = mix(vec3(0.004,0.004,0.018),clouds,umbra);
    return mix(deck,clouds,storm*(0.92-0.24*veil));
}

// Lofted condensation and lee shadow share a height field in the
// cloud chart. The shallow skirt catches light through its outer edge.
float stormTop(vec2 q,vec2 station,float seed,float phase) {
    vec2 local = vec2(q.x+0.17*q.y,q.y-0.21*q.x)*vec2(3.13,4.37);
    float r = dot(local,local);
    if (r>2.13) { return 0.0; }
    vec2 advect = vec2(cos(phase+6.31*seed),sin(phase+6.31*seed));
    vec2 a = local*1.49+station*23.91+0.34*advect;
    float rise = noise2(a);
    vec2 b = vec2(a.x-a.y,a.x+a.y)*1.61+vec2(1.27*rise,-0.73*rise);
    float fold = noise2(b+0.31*advect);
    vec2 c = vec2(1.79*b.x-1.11*b.y,1.11*b.x+1.79*b.y)+vec2(0.77*fold);
    float edge = noise2(c+advect*0.29);
    float lobes = abs(0.51-noise2(c*2.19+vec2(0.73*edge)));
    float body = 0.53*rise+0.31*fold+0.16*edge;
    return smoothstep(0.041,0.879,body+0.209-0.681*r-0.093*lobes)*(0.51+0.61*body);
}

vec3 towers(vec3 deck,vec2 cloud,vec2 projection,float envelope,float sun,float occlusion,float phase) {
    if (envelope<0.001) { return deck; }
    vec2 scale = vec2(3.69,5.17);
    vec2 lattice = cloud*scale+vec2(0.14*sin(phase),0.0);
    vec2 index = floor(lattice);
    float h = hashCell(ivec2(index));
    if (h<0.19) { return deck; }
    float seed = hashCell(ivec2(index+vec2(13.0,29.0)));
    vec2 q = fract(lattice)-vec2(0.5);
    float edge = max(abs(q.x),abs(q.y));
    float taper = 1.0-smoothstep(0.403,0.49,edge);
    float weight = smoothstep(0.19,0.61,h)*envelope*taper;
    vec2 origin = q-vec2(0.071,0.0)+vec2(0.091,0.27)*(seed-0.5);
    vec2 sunRay = projection*scale*3.79;
    vec2 path = sunRay/(1.0+1.79*length(sunRay));
    float top = stormTop(origin,index,seed,phase);
    float nearest = stormTop(origin+path*0.117,index,seed,phase);
    float middle = stormTop(origin+path*0.33,index,seed,phase);
    float farTop = stormTop(origin+path*0.79,index,seed,phase);
    float shade = max(nearest-0.039,max(middle-0.19,farTop-0.46));
    float shadow = smoothstep(0.0,0.24,shade-top);
    vec3 below = deck*exp(-vec3(2.43,2.11,1.53)*sun*shadow*weight);
    float cover = smoothstep(0.177,0.59,top);
    float slope = clamp(3.71*(top-nearest)+0.957*(top-middle),-1.0,1.0);
    float key = smoothstep(-0.23,0.87,slope+0.371*top);
    float diffuse = (0.041+0.27*top+0.89*key)*(1.0-0.83*shadow);
    float rim = max(0.0,slope)*(1.0-smoothstep(0.37,0.77,top));
    vec3 iceCap = vec3(1.93,1.51,1.13)*diffuse+vec3(1.79,1.67,1.49)*rim;
    vec3 fill = vec3(0.039,0.081,0.169)*(0.47+top+0.21*key);
    return mix(below,fill+iceCap*sun*(1.0-0.89*occlusion),weight*cover);
}
// Recover sub-texel filaments at the final pixel by following the projected
// wind upstream. Only the cloud coordinates move. Ring shadows remain fixed.
// Preserve the original winds on the central meridian. Continue past
// the limb with matching slope, then overlap independent advected charts.
float meridian(vec3 n, vec3 axis) {
    return atan(n.x,dot(n,vec3(0.0,-axis.z,axis.y))+0.0000001);
}
float stormX(vec3 n, vec3 axis, float angle, float cone) {
    if (abs(angle)<=1.0471975512) { return n.x; }
    float radial = length(vec2(n.x,dot(n,vec3(0.0,-axis.z,axis.y))));
    float x = radial*sign(angle)*(0.8660254038+0.5*(abs(angle)-1.0471975512));
    return mix(n.x,x,cone);
}

vec3 atmosphere(vec3 n, vec3 axis, vec3 solar, float phase, float facing, float angle, float cone) {
    float lat = dot(n,axis);
    float zonal = stormX(n,axis,angle,cone);
    float x = zonal/(0.57+0.43*sqrt(max(0.001,1.0-lat*lat)))+0.41*cos(phase);
    float polar = 1.0-smoothstep(0.54,0.96,abs(lat));
    vec2 pos = vec2(255.5+77.0*x,63.5+53.0*lat);
    vec2 path = pos;
    vec2 young = pos;
    for (int i = resolution.x<0.0 ? 1 : 0;i<9;i++) {
        vec2 stepV = velocity(path);
        path -= 0.88*velocity(path-0.44*stepV);
        if (i==2) { young = path; }
    }
    // A shorter travel time for high cloud keeps the zonal belts legible.
    vec2 jet = mix(young,path,vec2(0.76,0.41+0.30*polar));
    vec2 parcel = (jet-vec2(255.5,63.5))/vec2(77.0,53.0);
    parcel.y = mix(lat,parcel.y,0.17+0.83*polar);
    // Lift satellite vortices out of the advected belt. The upper cloud
    // parcel follows the shorter path and sweeps over the exposed eye.
    vec2 eddyA = vec2(x-0.474-0.091*sin(phase),1.71*(lat-0.583));
    vec2 eddyB = vec2(x+0.637-0.071*cos(phase),1.37*(lat+0.137));
    vec2 lens = eddyA;
    if (dot(eddyB,eddyB)<dot(eddyA,eddyA)) { lens = eddyB; }
    float lensRadius = length(lens);
    float funnel = exp(-41.0*lensRadius*lensRadius);
    vec2 dragged = spin(lens,(4.73+3.11*shear)*funnel)-lens;
    parcel += dragged*vec2(1.0,0.61);
    vec2 vortex = vec2(parcel.x+0.063,1.77*(parcel.y-0.402));
    float swirl = exp(-11.5*dot(vortex,vortex));
    vec2 uv = spin(vortex,(4.5+3.1*shear)*swirl)*vec2(2.1,6.1);
    vec2 eddy = (path-young)*vec2(0.034,0.069);
    float wave = turbulence(uv+eddy+vec2(0.11*sin(phase),0.084*cos(phase)));
    vec2 warp = uv+vec2(1.12,0.58)*(wave-0.5);
    float stripe = warp.y+0.19*turbulence(warp*vec2(4.7,2.8));
    float whorl = turbulence(warp*vec2(3.2,6.4)+1.57*eddy);
    float shade = 0.51+0.24*sin(4.8*stripe)+0.17*sin(14.6*stripe)+0.08*sin(47.0*stripe)+0.93*(whorl-0.5);
    float web = turbulence(8.11*warp+vec2(whorl*1.77));
    vec3 deepCobalt = vec3(0.022, 0.062, 0.22);
    vec3 midSapphire = vec3(0.24, 0.56, 0.86);
    vec3 warmOchre = vec3(1.08, 0.68, 0.30);
    vec3 creamTop = vec3(1.26, 1.12, 0.94);

    vec3 paint = mix(deepCobalt, midSapphire, smoothstep(0.10, 0.62, shade));
    paint = mix(paint, warmOchre, smoothstep(0.46, 0.84, shade));
    paint = mix(paint, creamTop, smoothstep(0.76, 1.0, shade) * 0.78);
    paint += swirl * vec3(1.42, 0.34, 0.075) * whorl;
    paint += vec3(0.32, 0.085, 0.024) * smoothstep(0.56, 0.78, wave);
    paint *= 0.62 + 0.96 * web;
    paint += vec3(0.085, 0.22, 0.36) * smoothstep(0.62, 0.88, web) * min(1.0, length(eddy) * 3.2);
    vec2 coil = spin(lens,(7.41+shear*3.19)*funnel+phase);
    float steam = turbulence(17.7*coil+vec2(0.17*wave)+0.18*eddy);
    float wake = smoothstep(0.31,0.81,steam+0.21*web);
    float hollow = exp(-79.7*lensRadius*lensRadius);
    float rimBand = exp(-48.1*abs(lensRadius-0.079+0.023*(steam-0.5)));
    vec3 abyss = mix(vec3(0.013,0.027,0.143),vec3(0.093,0.23,0.61),wake);
    paint = mix(paint,abyss,smoothstep(0.11,0.71,hollow));
    paint += vec3(0.57,0.73,1.21)*rimBand*wake;
    float diffuse = dot(n,solar);
    float limb = max(0.0,1.0-facing);
    float day = smoothstep(-0.08,0.36,diffuse);
    vec3 light = vec3(0.037,0.095,0.184)*(0.43+0.8*limb)+vec3(1.75,1.18,0.92)*day*(0.24+max(0.0,diffuse));
    float sunlight = dot(axis,solar);
    float grazing = abs(sunlight);
    float ringShadow = -lat*sunlight/max(0.0009,sunlight*sunlight);
    float intercept = length(n+solar*ringShadow);
    float opacity = divisions(intercept,0.026)*smoothstep(0.0,0.11,ringShadow);
    float depth = 0.12+0.31*noise2(vec2(intercept*16.0,3.7));
    float occlusion = (1.0-exp(-opacity*depth/(0.08+grazing)))*smoothstep(0.03,0.11,grazing);
    light *= vec3(1.0)-occlusion*vec3(0.86,0.78,0.62);
    // The compact upper parcel follows the numerical flow. Keep the
    // coordinates in the same projected chart as the deep pigments.
    vec2 cloud = (young-vec2(255.5,63.5))/vec2(77.0,53.0);
    cloud.x += 0.16*sin(7.0*cloud.y+phase);
    cloud += dragged*vec2(0.671,0.411);
    float top = water(cloud);
    // Solve the intersection with a higher spherical shell toward the
    // light. Only condensed water in that path shades the lower deck.
    float elevation = max(0.0,diffuse);
    float t = sqrt(elevation*elevation+0.013)-elevation;
    vec3 rise = (n+solar*t)*0.99356-n;
    float driftX = rise.x;
    if (cone>0.0) {
        float nextAngle = meridian(n+rise,axis);
        nextAngle += 6.28318530718*floor(0.5+(angle-nextAngle)/6.28318530718);
        driftX = stormX(n+rise,axis,nextAngle,cone)-zonal;
    }
    vec2 projection = vec2(driftX/(0.57+0.43*sqrt(max(0.001,1.0-lat*lat))),dot(rise,axis));
    // Trace from the deep deck to the cloud ceiling. Shear the shadow
    // through the same zonal displacement as the visible billows.
    projection.x += 0.16*(sin(7.0*(cloud.y+projection.y)+phase)-sin(7.0*cloud.y+phase));
    float nearby = water(cloud+projection*0.26);
    float middle = water(cloud+projection*0.58);
    float ceiling = water(cloud+projection);
    float column = 0.38*nearby+0.42*middle+0.20*ceiling;
    float cover = 1.0-exp(-column*(1.47+2.45*(1.0-elevation)));
    float slope = clamp((top-nearby)*2.8+(nearby-middle)*0.76,-0.83,1.0);
    float veil = (0.23+0.77*polar)*(0.34+0.66*smoothstep(0.22,0.72,wave));
    veil *= 1.0-0.83*hollow;
    float skylight = smoothstep(-0.34,0.13,diffuse);
    float silver = max(0.0,slope)*smoothstep(0.04,0.65,top);
    vec3 upper = mix(vec3(0.21,0.47,0.86),vec3(1.0,0.92,0.74),day);
    vec3 lower = paint*(0.56+0.87*whorl)*(1.0-0.86*veil*cover*(0.45+0.55*day));
    vec3 color = lower*light;
    color = cyclone(color,vec2(x,lat),eddy,phase,day,occlusion,top*veil);
    float canopy = veil*top*(0.38+0.48*skylight);
    vec3 litVapor = upper*light*(0.64+0.37*top+0.77*slope);
    color = mix(color,litVapor,canopy);
    color += veil*silver*mix(vec3(0.17,0.41,0.72),vec3(1.19,0.87,0.57),day)
          *(0.054+skylight*0.42+0.25*day)*(1.0-0.85*occlusion);
    // High cloud towers break the contour of the upper shell. Trace
    // their lee shadows toward the sun in the same coordinates as water.
    float loft = smoothstep(0.53,0.87,top)*veil;
    float upwind = max(smoothstep(0.56,0.91,middle),smoothstep(0.56,0.91,ceiling));
    float coreShadow = smoothstep(0.33,0.89,nearby)*0.21+0.79*upwind;
    float shadeCloud = coreShadow*veil*(1.0-loft);
    float rake = smoothstep(-0.31,0.54,top-nearby+0.46*(top-middle));
    vec3 head = mix(vec3(0.048,0.11,0.24),vec3(1.57,1.29,1.03),day);
    float lightCone = (0.27+0.92*skylight)*(1.0-0.77*occlusion);
    float cells = noise2(cloud*vec2(41.1,77.1)+vec2(0.71*top));
    color *= 1.0-shadeCloud*skylight*(0.71-0.41*elevation);
    color += head*loft*lightCone*rake*(0.387+0.779*cells);
    color += vec3(0.13,0.23,0.43)*wake*rimBand*(0.21+day);
    float activeBand = smoothstep(-0.094,0.19,diffuse)*(1.0-smoothstep(0.49,0.869,diffuse));
    activeBand *= (1.0-hollow)*(0.35+0.65*polar)*(0.81+0.19*top);
    vec2 cellWind = (young-pos)/vec2(77.0,53.0);
    vec2 lofted = vec2(x,lat)+0.19*cellWind+0.073*dragged;
    color = towers(color,lofted,projection,activeBand,skylight,occlusion,phase);
    // Near the equator, light from the lit inner ring reaches the dark
    // hemisphere. Keep the return strongest on the high cirrus.
    float equator = 1.0-smoothstep(0.04,0.61,abs(lat));
    color += vec3(0.041,0.085,0.151)*equator*(1.0-day)*(0.33+ice)*(0.33*paint+vec3(top*veil));
    // Oblique rays cross more air. Preserve deep blue on the unlit limb
    // and scatter warm light above the evening terminator.
    // Seen through the tangent column, the upper haze loses contrast
    // before the denser cloud deck disappears over the limb.
    vec3 airMass = vec3(0.39,0.64,1.08)*limb*limb;
    vec3 scatter = vec3(1.0)-exp(-airMass);
    vec3 haze = mix(vec3(0.021,0.099,0.31),vec3(1.24,1.07,0.86),day);
    color = mix(color,haze,scatter*0.53);
    float twilight = exp(-7.6*abs(diffuse));
    color += vec3(0.018,0.11,0.24)*pow(limb,3.0);
    float longPath = exp(-12.0*abs(diffuse-0.08));
    color *= exp(-vec3(0.15,0.45,0.89)*longPath*(1.0-canopy));
    color += vec3(0.026,0.053,0.097)*twilight*(0.25+0.72*whorl);
    color += vec3(0.38,0.12,0.033)*longPath*(1.0-occlusion)*(0.11+canopy+silver*veil);
    color += vec3(0.26,0.097,0.035)*day*limb*limb*(1.0-occlusion);
    // Buried storm light leaks through breaks in the cloud cover.
    vec2 storm = cloud*vec2(3.6,8.0);
    vec2 parcelID = floor(storm);
    float birth = hashCell(ivec2(parcelID));
    float strikeTime = phase*4.0+41.0*birth;
    float pulse = pow(max(0.0,cos(strikeTime)),39.0);
    pulse += 0.67*pow(max(0.0,cos(strikeTime-0.53)),98.0);
    vec2 center = fract(storm)-vec2(0.5);
    float charge = pulse*exp(-29.0*dot(center,center))*(1.0-day)*(1.0-top*0.81);
    float stormLight = smoothstep(0.61,0.89,birth)*charge;
    // A wider, attenuated return from the cloud base surrounds the fork.
    float backlight = exp(-13.0*dot(center,center))*pulse*(1.0-day)*smoothstep(0.68,0.94,birth);
    backlight *= 1.0-smoothstep(0.37,0.49,max(abs(center.x),abs(center.y)));
    color += vec3(0.056,0.16,0.39)*backlight*(0.42+top)*(1.0-0.53*cover);
    if (stormLight>0.001) {
        // Trace pale, forked glimmers through the turbulent veil.
        float bend = center.x+0.93*center.y+0.18*(whorl-0.5);
        float fork = min(abs(bend),abs(bend-1.73*max(0.0,center.y)));
        float spark = exp(-24.0*fork)*smoothstep(0.35,0.70,web);
        color += vec3(0.15,0.34,0.66)*stormLight*(0.82+6.6*spark);
    }
    return color+curtains(n,axis,phase,diffuse,facing);
}

// A small shepherd in the central division folds a wake around the
// two edges at different angular speeds. It casts a long shadow at equinox.
vec4 rings(vec3 color, vec2 p, float tilt, vec3 solar, vec3 shepherd, float aa, vec3 sight, bool freeView) {
    vec2 plane = vec2(p.x,p.y/tilt);
    float r = length(plane);
    if (r < 1.12 || r > 2.87 || (!freeView && p.y > 0.0 && length(p) < 1.0)) { return vec4(color,0.0); }
    vec3 patchPos = vec3(p.x,p.y,-plane.y*sqrt(1.0-tilt*tilt));
    float umbra = length(patchPos+solar*max(0.0,-dot(patchPos,solar)));
    float shadow = smoothstep(0.986-1.17*aa,1.013+1.17*aa,umbra);
    float penumbra = exp(-41.0*abs(umbra-1.009));
    float width = aa*(0.78+abs(plane.y)/(r*tilt));
    float pathTilt = tilt;
    if (freeView) {
        pathTilt = max(0.012,abs(dot(vec3(0.0,sqrt(1.0-tilt*tilt),tilt),sight)));
        width = aa*(0.78+abs(dot(patchPos,sight))/(r*max(0.012,sqrt(max(0.0,1.0-pathTilt*pathTilt)))*pathTilt));
    }
    vec2 radial = plane/r;
    vec2 toMoon = vec2(shepherd.x,shepherd.y/tilt)/1.77;
    float along = dot(radial,vec2(-toMoon.y,toMoon.x));
    float gapDistance = abs(r-1.77);
    float envelope = smoothstep(0.48,0.98,dot(radial,toMoon))*exp(-5.3*abs(along)-9.2*gapDistance);
    float ridge = sin(37.0*along+64.0*(r-1.77));
    float fold = envelope*(0.054*ridge+0.13*along);
    float orbit = r+fold;
    float coarse = noise2(vec2(orbit*16.0,3.7));
    float braid = noise2(vec2(orbit*84.0,4.6));
    float fine = noise2(vec2(orbit*258.0,11.3));
    // A pixel spans several fine divisions on the foreshortened axis.
    fine = mix(fine,0.5,smoothstep(0.0031,0.009,width));
    braid = mix(braid,0.5,smoothstep(0.010,0.024,width));
    float ripple = sin(orbit*670.0+coarse*17.0)*(1.0-smoothstep(0.002,0.006,width));
    // Average subpixel gaps into each ringlet before the long slant path.
    float narrow = 1.0-smoothstep(0.006,0.027,width);
    float ridges = sin(orbit*197.71+2.17*coarse+1.37*braid);
    float clumps = noise2(vec2(orbit*53.0,1.7));
    float density = clamp(0.06+0.41*coarse+0.32*braid+0.24*fine+0.16*ripple,0.0,1.0);
    density *= 1.0+narrow*(0.25*ridges+0.46*(clumps-0.5));
    float veil = divisions(orbit,width);
    float caustic = exp(-abs(abs(orbit-1.77)-0.081)*87.0);
    veil += caustic*(0.23+0.71*envelope);
    veil += 0.5*exp(-abs(r-2.565)*76.0)+0.2*exp(-abs(r-2.73)*29.0);
    veil += 0.57*exp(-abs(r-1.768)*138.0);
    vec3 delta = patchPos-shepherd;
    float occult = length(delta+solar*max(0.0,-dot(delta,solar)));
    float pen = 0.009+0.019*length(delta);
    float lit = smoothstep(0.057-pen,0.057+pen,occult);
    lit = mix(lit,1.0,smoothstep(1.4,2.0,length(delta)));
    shadow *= lit;
    // Small radial waves comb the gap edges into arcs of compressed ice.
    float ridgePhase = 247.0*gapDistance+3.0*ridge;
    float waves = cos(ridgePhase)*exp(-7.0*gapDistance);
    density *= 1.0+0.36*waves*(1.0-smoothstep(0.005,0.019,width));
    // Two streams of magnetically lifted dust rotate through the rings.
    // Cartesian coordinates keep the spoke field continuous at the azimuth seam.
    vec2 sweep = spin(radial,6.28318530718*fract(time));
    float streak = noise2(42.0*sweep+vec2(2.81*orbit,3.21*orbit));
    float needles = noise2(138.0*sweep+vec2(4.67*orbit));
    float spokes = smoothstep(0.53,0.88,0.76*streak+0.24*needles);
    spokes *= smoothstep(1.33,1.68,r)*(1.0-smoothstep(1.82,2.11,r));
    spokes *= 1.0-smoothstep(0.007,0.027,width);
    density *= 1.0-0.25*spokes*shadow;
    // Interleaved ice streams orbit on opposite sides of the resonances.
    // Filter the compressed axis so bright clumps survive camera banking.
    vec2 drift = spin(sweep,6.28318530718*fract(time));
    float chain = mix(noise2(sweep*48.0+vec2(196.0*orbit)),noise2(drift*29.0+vec2(orbit*165.0)),smoothstep(1.76,1.8,r));
    float resolve = 1.0-smoothstep(0.004,0.019,width);
    density *= 1.0+resolve*0.69*(chain-0.5);
    float grain = noise2(sweep*88.0+vec2(240.0*orbit));
    vec3 tint = mix(vec3(0.26, 0.54, 0.82), vec3(1.06, 0.82, 0.58), smoothstep(0.20, 0.78, coarse));
    vec3 iceLight = vec3(0.006, 0.015, 0.034) + vec3(2.05, 1.72, 1.32) * shadow * (0.50 + 0.34 * p.x / r);
    iceLight += vec3(0.085, 0.16, 0.30) * shadow + vec3(0.397, 0.154, 0.031) * penumbra;
    float forward = pow(max(0.0, dot(radial, normalize(solar.xy))), 7.0);
    float glints = smoothstep(0.74, 0.99, grain) * resolve;
    iceLight += vec3(1.95, 1.62, 1.24) * shadow * glints * (0.52 + 2.4 * forward + caustic);
    iceLight += vec3(0.068, 0.15, 0.34) * (1.0 - shadow) * (1.0 - smoothstep(1.18, 1.86, r));
    iceLight += vec3(0.36, 0.17, 0.056) * shadow * forward * exp(-2.7 * density);
    iceLight += vec3(0.036, 0.088, 0.18) * spokes * (1.0 - shadow);
    iceLight += shadow * vec3(0.95, 0.72, 0.36) * caustic * (0.45 + 4.1 * envelope);
    // Increased path through the thin ice sheet at grazing angles.
    float tau = max(0.0,veil*density)*(0.31+0.63*ice);
    float extinction = 1.0-exp(-tau/(0.093+pathTilt));
    iceLight *= 0.803+0.197*shadow;
    return vec4(mix(color,tint*iceLight*(0.28+1.50*density),extinction),extinction);
}

vec4 moon(vec3 sky, vec2 q, float size, vec3 sun, float aa, vec3 offset, vec3 sight) {
    vec2 xy = q/size;
    float r = length(xy);
    if (rigChanged()) { r = length(offset)/size; }
    if (r > 1.1) { return vec4(sky,0.0); }
    vec3 n = vec3(xy,sqrt(max(0.0,1.0-r*r)));
    if (rigChanged()) {
        n = offset/size-sight*sqrt(max(0.0,1.0-r*r));
        xy = n.xy;
    }
    vec2 s = n.xy*4.9+vec2(1.0,0.3)*n.z;
    float crater = turbulence(s);
    float relief = crater-turbulence(s+sun.xy*0.16);
    // A depression's far wall catches the sun while its near wall faces
    // inward. Reverse that slope on the raised ejecta lip.
    float cells = 2.6+smoothstep(0.08,0.21,size);
    vec2 tile = (xy+0.26*n.z*vec2(1.0,0.6))*cells;
    vec2 index = floor(tile);
    float seed = hashCell(ivec2(index+vec2(24.0,17.0)));
    vec2 off = fract(tile)-vec2(0.5)-0.22*(vec2(seed,hashCell(ivec2(index)))-vec2(0.5));
    float bowl = length(off)/(0.084+0.207*seed);
    float footprint = aa*cells/size;
    float lip = 1.0-smoothstep(0.78,1.18+0.21*footprint,bowl);
    float floorLight = 1.0-smoothstep(0.38,0.91,bowl);
    float scarp = smoothstep(0.23,0.74,bowl)*lip;
    float rim = (1.0-lip)*(1.0-smoothstep(1.02,1.29,bowl));
    float attenuation = 1.0-smoothstep(0.055,0.23,footprint);
    float slope = dot(off,sun.xy)/max(length(off),0.002);
    relief += 0.57*attenuation*slope*(rim-scarp);
    crater *= 1.0+attenuation*(0.26*rim-0.21*floorLight);
    float beam = max(dot(n,sun)+0.94*relief,0.0);
    vec3 color = (vec3(0.023,0.058,0.097)+vec3(2.3,1.57,0.93)*beam)*(0.2+crater*crater);
    color += vec3(0.11,0.27,0.38)*exp(-56.0*abs(1.0-r));
    float opacity = 1.0-smoothstep(1.0-aa/size,1.0+aa/size,r);
    return vec4(mix(sky,color,opacity),opacity);
}

// Telecentric at rest. Open the cone gradually and compensate the
// projected limb at the focus plane while the lens changes.
float orbitBlend() {
    float turn = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz,offset),dot(viewMatrix[1].xyz,offset),dot(viewMatrix[2].xyz,offset));
    float shift = length(position-vec3(0.0,0.0,5.0));
    return smoothstep(0.0,1.0,max(turn,shift*0.5));
}
vec3 orbitalVector(vec3 v) {
    return vec3(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v));
}
vec3 orbitEye(float focal) {
    return orbitalVector(-viewMatrix[3].xyz)*(focal/5.0);
}
vec3 frameVector(vec3 p, float bankAngle) {
    return vec3(spin(p.xy,-bankAngle),p.z);
}
vec3 toFilm(vec3 v) {
    return viewMatrix[0].xyz*v.x+viewMatrix[1].xyz*v.y+viewMatrix[2].xyz*v.z;
}

// Test the silhouettes before shading. The depth pair stores the
// nearest intersection and its moon radius, or the previous hit.
vec2 satelliteHit(vec2 prev, vec3 rel, vec3 ray, float r, float nearT, float scale) {
    float along = -dot(rel,ray);
    vec3 offset = rel+along*ray;
    float d2 = dot(offset,offset);
    float radius = r*scale;
    if (d2>1.21*radius*radius) { return prev; }
    float hit = along-sqrt(max(0.0,radius*radius-d2));
    if (hit<nearT || hit>=prev.x) { return prev; }
    return vec2(hit,r);
}

// The three sky charts share a world direction. Fade each one before
// it turns edge on, keeping the original field across the front view.
vec3 canopy(vec3 direction, vec2 drift, float footprint, float phase, float focal) {
    vec3 weight = smoothstep(vec3(0.45),vec3(0.84),abs(direction));
    weight /= max(0.001,weight.x+weight.y+weight.z);
    weight = mix(vec3(0.0,0.0,1.0),weight,orbitBlend());
    vec3 result = vec3(0.0);
    if (weight.z>0.0) {
        vec2 stars = direction.xy*(focal/max(0.0001,abs(direction.z)))-drift;
        if (direction.z>0.0) { stars += vec2(3.5,-5.7); }
        result += weight.z*starfield(stars,footprint,phase);
    }
    if (weight.x>0.0) {
        vec2 stars = direction.zy*(focal/abs(direction.x))+vec2(1.9*sign(direction.x),0.77)-drift;
        result += weight.x*starfield(stars,footprint,phase);
    }
    if (weight.y>0.0) {
        vec2 stars = direction.xz*(focal/abs(direction.y))+vec2(-2.3,4.1*sign(direction.y))-drift;
        result += weight.y*starfield(stars,footprint,phase);
    }
    return result;
}
vec4 draw(vec2 pixel) {
    float phase = fract(time)*6.28318530718;
    float px = max(1.0,1.19*resolution.y/resolution.x)/resolution.y;
    vec2 uv = (pixel-0.5*resolution)*px;
    vec2 center = vec2(-0.12+0.43*(travel-0.5),0.04+0.046*sin(2.0*phase));
    float size = 0.306+0.174*approach;
    float roll = 0.16+0.26*bank;
    float tilt = 0.142+0.162*inclination;
    vec2 p = spin((uv-center)/size,-roll);
    float focal = 1.6;
    float cone = orbitBlend();
    float scaleLens = rigFov()*focal/sqrt(focal*focal-cone*cone*size*size);
    vec3 forward = orbitalVector(vec3(0.0,0.0,-1.0));
    vec3 film = orbitalVector(vec3(uv*scaleLens,0.0));
    vec3 focalPoint = orbitEye(focal)+forward*focal+film;
    vec3 eye = orbitEye(focal);
    vec3 aim = forward;
    if (dot(eye,eye)>0.0001) { aim = normalize(-eye); }
    vec3 way = mix(aim,forward+film/focal,cone);
    vec3 worldRay = normalize(way);
    vec3 bodyRay = frameVector(worldRay,roll);
    vec3 planePoint = frameVector(focalPoint-vec3(center,0.0),roll);
    float spread = cone/(focal*max(0.0001,length(way)));
    float startT = -1.0/max(0.0001,spread);
    vec3 q = planePoint/size;
    float nearest = -dot(q,bodyRay);
    vec3 impact = q+bodyRay*nearest;
    float radius = length(p);
    if (rigChanged()) {
        radius = length(impact);
    }
    float nearT = startT/size;
    float divergence = spread*size;
    float front = nearest-sqrt(max(0.0,1.0-radius*radius));
    // Close to the cloud tops the eye can cross the near intersection.
    // The visible path through the cloud shrinks to zero on the way out.
    float cloudCover = 1.0;
    float localLayer = 0.0;
    if (rigChanged() && nearest-nearT<1.25) {
        float exitT = 2.0*nearest-front;
        float pathLength = max(0.0,exitT-max(nearT,front));
        // Fade the tangent sample on both sides of the limb. Narrow
        // the transition before the eye reaches the inner ring edge.
        cloudCover = mix(smoothstep(0.0,0.12,pathLength),1.0,smoothstep(0.3,0.48,nearest-nearT));
        if (front<nearT && exitT>=nearT) {
            localLayer = smoothstep(0.78,0.91,length(q+nearT*bodyRay));
        }
    }
    if (front<nearT) {
        // An eye inside the sphere sees the exit. Outside, both hits
        // can be behind the lens and must leave the sky and ice clear.
        front = 2.0*nearest-front;
        if (front<nearT) { radius = 100.0; }
    }
    float solid = 10000.0;
    if (radius<1.0 && cloudCover>=1.0) { solid = front; }
    float aa = px/size;
    float baseAA = aa;
    if (rigChanged()) {
        baseAA *= scaleLens;
        aa = baseAA*max(0.005,1.0+nearest*divergence);
    }
    vec3 axis = vec3(0.0,sqrt(1.0-tilt*tilt),tilt);
    vec2 direction = spin(vec2(1.0,0.0),0.29+0.17*sin(phase));
    vec3 solar = normalize(vec3(direction,-0.47));
    vec2 source = direction*(0.90+0.23*eclipse);
    vec2 flare = p-source;
    float transit = length(source);
    float visible = 1.0;
    if (rigChanged()) {
        vec2 sun = center+spin(size*source,roll);
        vec3 sunView = toFilm(vec3(sun,-focal));
        visible = smoothstep(0.0,0.1,-sunView.z);
        vec2 spot = sunView.xy*(focal/max(0.001,-sunView.z));
        flare = spin((uv*rigFov()-spot)/size,-roll);
        vec3 filmSun = orbitalVector(vec3(spot*(scaleLens/rigFov()),0.0));
        vec3 offset = frameVector(orbitEye(focal)+forward*focal+filmSun-vec3(center,0.0),roll)/size;
        vec3 lightRay = frameVector(normalize(mix(aim,forward+filmSun/focal,cone)),roll);
        transit = length(offset-lightRay*dot(offset,lightRay));
        if (dot(offset,lightRay)>-nearT) { transit = 2.0; }
    }
    float d = length(flare);
    float shine = (0.34+1.55*corona)*visible*smoothstep(0.95,1.044,transit);
    float reveal = smoothstep(0.907,1.022,transit);
    float scatter = visible*exp(-5.1*d);
    vec3 color = vec3(0.0);
    vec2 orbit = 1.77*spin(vec2(1.0,0.0),2.0*phase-0.97);
    vec3 shepherd = vec3(orbit.x,orbit.y*tilt,-orbit.y*axis.y);
    vec2 hitMoon = vec2(solid,0.0);
    vec3 rock = vec3(0.0);
    vec3 rockLight = solar;
    float rockAA = aa;
    bool distant = false;
    if (rigChanged()) {
        // Open the cone about the focus plane. Scale each outer orbit
        // with its projected footprint, retaining its relative parallax.
        float farZ = -6.0;
        float farScale = (1.0-cone*farZ*size/focal)*scaleLens/rigFov();
        vec2 pivot = spin(center,-roll)/size;
        vec2 a = vec2(1.45+0.53*sin(phase),0.61+0.18*cos(phase));
        vec2 b = vec2(-1.53+0.52*cos(phase),0.45+0.09*sin(phase));
        vec3 minor = q-vec3((a+pivot)*farScale-pivot,farZ);
        vec3 major = q-vec3((b+pivot)*farScale-pivot,farZ);
        // The transit moon clears even the near side of the shepherd orbit.
        vec3 inner = q-vec3(0.75*cos(phase),0.58*sin(phase)-0.28,1.91);
        hitMoon = satelliteHit(hitMoon,minor,bodyRay,0.096,nearT,farScale);
        hitMoon = satelliteHit(hitMoon,major,bodyRay,0.22,nearT,farScale);
        hitMoon = satelliteHit(hitMoon,inner,bodyRay,0.077,nearT,1.0);
        hitMoon = satelliteHit(hitMoon,q-shepherd,bodyRay,0.057,nearT,1.0);
        if (hitMoon.y>0.0) {
            rock = minor;
            if (hitMoon.y==0.22) { rock = major; }
            if (hitMoon.y==0.077) { rock = inner; }
            if (hitMoon.y==0.057) {
                rock = q-shepherd;
                float umbra = length(shepherd+solar*max(0.0,-dot(shepherd,solar)));
                rockLight = solar*mix(0.19,1.0,smoothstep(0.92,1.08,umbra));
            }
            float along = -dot(rock,bodyRay);
            rock += along*bodyRay;
            rockAA = baseAA*max(0.005,1.0+along*divergence);
            if (hitMoon.y>=0.096) {
                rock /= farScale;
                rockAA /= farScale;
                distant = bodyRay.z<0.0;
            }
        }
    }
    if (radius > 1.0-aa || cloudCover<1.0) {
        if (rigChanged()) {
            vec3 skyRay = normalize(forward*focal+orbitalVector(vec3(uv*rigFov(),0.0)));
            color = canopy(skyRay,0.19*center,px*rigFov(),phase,focal);
            if (distant) { color = moon(color,rock.xy,hitMoon.y,rockLight,rockAA,rock,bodyRay).rgb; }
        } else {
            color = starfield(uv-0.19*center,px,phase);
            color = moon(color,p-vec2(1.45+0.53*sin(phase),0.61+0.18*cos(phase)),0.096,solar,aa,vec3(0.0),bodyRay).rgb;
            color = moon(color,p-vec2(-1.53+0.52*cos(phase),0.45+0.09*sin(phase)),0.22,solar,aa,vec3(0.0),bodyRay).rgb;
        }
        color += vec3(1.0,0.56,0.25)*shine*(0.036/(0.003+d*d)+22.0*exp(-520.0*d));
        // Radial filaments surround the eclipsed photosphere.
        vec2 radial = flare/max(0.0001,d);
        float rays = turbulence(radial*12.0+vec2(cos(phase),sin(phase))*0.55);
        float core = exp(-44.0*max(0.0,d-0.049));
        color += vec3(1.0,0.61,0.22)*(18.0*core*shine+1.17*scatter);
        color += vec3(1.0,0.52,0.13)*exp(-4.6*d)*pow(rays,4.7)*(2.2+12.0*reveal)*visible;
        color += vec3(0.69,0.22,0.062)*exp(-1.78*d)*pow(rays,9.0)*1.8*visible;
    }
    if (radius < 1.0+aa) {
        vec3 n = vec3(p,sqrt(max(0.0,1.0-dot(p,p))));
        float facing = n.z;
        float angle = 0.0;
        if (rigChanged()) {
            n = normalize(q+front*bodyRay);
            if (localLayer>=1.0) { n = normalize(q+nearT*bodyRay); }
            facing = abs(dot(n,bodyRay));
            angle = meridian(n,axis);
        }
        // A ray facing into the planet still sees the local cloud,
        // not the far side of the sphere when the lens first dips inside.
        // Both fade over the seam at the back. All of them take one call.
        // Direct3D would write out a loop whose length it knows.
        bool local = localLayer>0.0 && localLayer<1.0;
        vec3 surface = vec3(0.0);
        vec3 bank = vec3(0.0);
        for (int i = resolution.x<0.0 ? 1 : 0; i<4; i++) {
            if (i==2) {
                if (!local) { break; }
                n = normalize(q+nearT*bodyRay);
                facing = abs(dot(n,bodyRay));
                angle = meridian(n,axis);
            }
            bool seam = i%2==1;
            if (!seam || abs(angle)>2.70526034) {
                float bearing = angle;
                if (seam) { bearing = angle-sign(angle)*6.28318530718; }
                vec3 cloud = atmosphere(n,axis,solar,phase,facing,bearing,cone);
                if (seam) { cloud = mix(bank,cloud,0.5*smoothstep(2.70526034,3.14159265,abs(angle))); }
                bank = cloud;
            }
            if (i==1) { surface = bank; }
            if (i==3) { surface = mix(surface,bank,localLayer); }
        }
        color = mix(color,surface,cloudCover*(1.0-smoothstep(1.0-aa,1.0+aa,radius)));
    }
    float grazing = max(0.0,dot(p/max(0.001,radius),direction));
    // Near the cloud tops only part of the atmospheric column is in
    // front of the eye. Integrate a Gaussian about the tangent point.
    // For outward rays use density at the eye and the scaled erfc tail.
    float airRadius = radius;
    vec3 column = vec3(1.0);
    if (rigChanged()) {
        float along = nearest-nearT;
        if (along < 1.25) {
            vec3 x = abs(along)*sqrt(vec3(54.0,192.0,33.0));
            vec3 tail = vec3(0.5)/(0.79788456*x+sqrt(vec3(1.0)+0.2074161*x*x));
            if (along < 0.0) {
                impact -= bodyRay*along;
                airRadius = length(impact);
                column = tail;
            } else {
                column -= tail*exp(-0.5*x*x);
            }
        }
        grazing = max(0.0,dot(impact.xy/max(0.001,airRadius),direction));
    }
    float rim = abs(1.0-airRadius);
    float altitude = max(0.0,airRadius-1.0);
    float tangent = column.x*exp(-54.0*altitude)*smoothstep(0.986,1.002,airRadius);
    vec3 scatterDepth = vec3(0.32,0.77,1.59)*tangent;
    color *= exp(-scatterDepth);
    color += vec3(0.09,0.47,1.0)*(vec3(1.0)-exp(-scatterDepth))*(0.11+0.94*grazing);
    color += vec3(0.22,0.63,1.0)*(column.y*exp(-rim*192.0))*(0.079+1.01*grazing);
    color += vec3(3.1,1.2,0.53)*(column.z*exp(-rim*33.0))*scatter*(1.52+shine);
    if (rigChanged()) {
        // Filter in the projected direction normal to the rings. Offset
        // both the origin and slope so each subpixel has its own plane hit.
        vec4 disk = vec4(0.0);
        if (hitMoon.y>0.0 && !distant) {
            disk = moon(vec3(0.0),rock.xy,hitMoon.y,rockLight,rockAA,rock,bodyRay);
        }
        float slant = dot(axis,bodyRay);
        float height = dot(axis,q);
        float blend = 1.0-smoothstep(0.055,0.10,abs(slant));
        float span = baseAA*blend*sqrt(max(0.0,1.0-slant*slant));
        vec3 under = color;
        color = vec3(0.0);
        float weight = 1.0;
        if (blend>0.0) { weight = 0.25; }
        for (float j = 0.5; j<4.0; j+=1.0) {
            float shift = span*(j*0.25-0.5);
            float slope = slant+shift*divergence;
            vec4 band = vec4(under,0.0);
            float cover = 0.0;
            if (abs(slope)>0.000001) {
                float distanceToRing = -(height+shift)/slope;
                if (distanceToRing>=nearT && distanceToRing<solid) {
                    float aperture = max(0.005,1.0+distanceToRing*divergence);
                    vec3 patchPoint = q+distanceToRing*bodyRay+axis*(shift*aperture);
                    band = rings(under,patchPoint.xy,tilt,solar,shepherd,baseAA*aperture,bodyRay,true);
                    if (distanceToRing<hitMoon.x) { cover = cone; }
                }
            }
            vec3 overIce = disk.rgb+(1.0-disk.a)*band.rgb;
            vec3 underIce = band.rgb+(disk.rgb-disk.a*under)*(1.0-band.a);
            color += weight*mix(overIce,underIce,cover);
            if (blend<=0.0) { break; }
        }
        if (radius<1.0 && cloudCover<1.0) { color = mix(color,under,cloudCover); }
    } else {
        color = rings(color,p,tilt,solar,shepherd,aa,bodyRay,false).rgb;
        if (shepherd.z > 0.0 || radius > 1.0-aa) {
            float umbra = length(shepherd+solar*max(0.0,-dot(shepherd,solar)));
            vec3 lightDir = solar*mix(0.19,1.0,smoothstep(0.92,1.08,umbra));
            vec3 satellite = moon(color,p-shepherd.xy,0.057,lightDir,aa,vec3(0.0),bodyRay).rgb;
            float exposed = max(smoothstep(1.0-aa,1.0+aa,radius),smoothstep(-0.1,0.0,shepherd.z));
            color = mix(color,satellite,exposed);
        }
        color = moon(color,p-vec2(0.75*cos(phase),0.58*sin(phase)-0.28),0.077,solar,aa,vec3(0.0),bodyRay).rgb;
    }
    vec2 lens = spin(flare,roll);
    color += vec3(0.97,0.46,0.26)*shine*(0.32*exp(-196.0*abs(lens.y)-1.42*abs(lens.x))+0.58*exp(-d*13.1));
    // A partial path at the lens has no opaque stop. Hand its coverage
    // to drift in a separate half-float exponent above all scene depths.
    if (radius<1.0 && cloudCover<1.0) {
        return vec4(color,8192.0*(1.0+cloudCover));
    }
    if (rigChanged()) { return vec4(color,solid*size); }
    return vec4(color,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
