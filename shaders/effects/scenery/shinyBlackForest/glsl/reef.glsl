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
uniform float bloom;
uniform float fracture;
uniform float fissure;
uniform float power;
uniform float current;
uniform float spores;
uniform float focus;
uniform float hue;
uniform float gloss;
uniform float halo;
uniform float trailIntensity;
uniform sampler2D shapeTex;
uniform sampler2D bedTex;
uniform sampler2D boundsTex;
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

vec3 spectrum(float t) {
    float a = 6.2831853*(t+hue-0.5);
    float blue = 0.5+0.5*cos(a);
    float rose = pow(max(0.0,sin(a)),5.0);
    return mix(vec3(0.32,0.018,1.0),vec3(0.005,0.83,1.0),blue*blue)+rose*vec3(0.93,0.008,0.07);
}

vec2 bedOrigin(vec3 eye) {
    // Move the relief cache by whole texels so the bed, glass and
    // scattered light sample the same world positions as the view turns.
    vec2 base = eye.xz;
    if (rigChanged()) {
        vec3 heading = rigDirection(vec3(0.0,0.0,1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
        // Extend coverage beneath the lens before the near plates enter view.
        float rail = 2.1+4.8*altitude;
        float lead = smoothstep(0.83,min(3.4,rail),eye.y);
        base += mix(vec2(0.0,-256.0/12.0),vec2(8.0*heading.x,20.0*(heading.z-1.0)),lead);
    }
    return floor(base*12.0)/12.0;
}

float rigBlend() {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. Keep the first touch continuous.
    float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float shift = 0.2*length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

float sideWeight(vec3 ray) {
    float side = abs(ray.x)/max(0.0001,length(ray.xz));
    return rigBlend()*smoothstep(0.61,0.79,side);
}

vec3 meridian(vec3 v, vec2 axis) {
    return vec3(dot(v.xz,vec2(axis.y,-axis.x)),v.y,dot(v.xz,axis));
}

vec3 camera(float phase) {
    vec3 eye = vec3(44.0*(travel-0.5),2.1+4.8*altitude,8.0*(approach-0.5));
    if (rigChanged()) { eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0); }
    return eye;
}

vec3 sight(vec2 uv, float phase) {
    if (rigChanged()) {
        vec2 film = uv*rigFov();
        vec3 local = normalize(vec3(film.x+0.105*sin(phase),film.y+0.062-0.11*altitude,1.08));
        return rigDirection(local,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    }
    return normalize(vec3(uv.x+0.105*sin(phase),uv.y+0.062-0.11*altitude,1.08));
}
// A black crystal is the intersection of four pairs of diagonal planes.
// Defer the optical work until the nearest facet is known.
struct Hit {
    float t;
    int index;
};

vec4 diagonals(vec3 p) {
    return vec4(p.x+p.y,p.x-p.y,-p.x+p.y,-p.x-p.y)+vec4(p.z);
}

Hit crystal(Hit best, vec3 eye, vec3 ray, int index) {
    vec4 sphere = texelFetch(shapeTex,ivec2(0,index),0);
    vec3 delta = eye-sphere.xyz;
    float along = clamp(-dot(delta,ray),0.0,best.t);
    vec3 gap = delta+ray*along;
    if (dot(gap,gap)>sphere.w) { return best; }
    vec4 U = texelFetch(shapeTex,ivec2(1,index),0);
    vec4 V = texelFetch(shapeTex,ivec2(2,index),0);
    vec4 W = texelFetch(shapeTex,ivec2(3,index),0);
    vec3 o = vec3(dot(delta,U.xyz),dot(delta,V.xyz),dot(delta,W.xyz));
    vec3 d = vec3(dot(ray,U.xyz),dot(ray,V.xyz),dot(ray,W.xyz));
    vec4 a = diagonals(o);
    vec4 b = diagonals(d);
    vec4 side = 2.0*step(vec4(0.0),b)-vec4(1.0);
    vec4 ib = side/max(abs(b),vec4(0.0000001));
    vec4 nearT = (-side-a)*ib;
    vec4 farT = (side-a)*ib;
    float t = max(max(nearT.x,nearT.y),max(nearT.z,nearT.w));
    if (t<0.001 || t>=best.t || t>min(min(farT.x,farT.y),min(farT.z,farT.w))) { return best; }
    return Hit(t,index);
}

bool intersectsBranch(vec3 eye, vec3 inv, float limit, int row) {
    vec3 a = (texelFetch(boundsTex,ivec2(0,row),0).xyz-eye)*inv;
    vec3 b = (texelFetch(boundsTex,ivec2(1,row),0).xyz-eye)*inv;
    vec3 lo = min(a,b);
    vec3 hi = max(a,b);
    return max(0.0,max(lo.x,max(lo.y,lo.z))) <= min(limit,min(hi.x,min(hi.y,hi.z)));
}

Hit grove(Hit best, vec3 eye, vec3 ray, vec3 inv, int branchBase, int shapeBase) {
    // Near root clusters can mask most of a crown. Resolve them first
    // so the remaining bounds tests can reject the occluded branches.
    for (int group = 0; group < 6; group++) {
        if (!intersectsBranch(eye,inv,best.t,branchBase+177+group)) { continue; }
        int last = min(group*4+4,22);
        for (int i = group*4; i < last; i++) {
            if (!intersectsBranch(eye,inv,best.t,branchBase+150+i)) { continue; }
            for (int j = 0; j < 13; j++) { best = crystal(best,eye,ray,shapeBase+1200+i*13+j); }
        }
    }
    for (int i = 0; i < 5; i++) {
        if (!intersectsBranch(eye,inv,best.t,branchBase+172+i)) { continue; }
        for (int j = 0; j < 6; j++) {
            int branch = i*6+j;
            if (!intersectsBranch(eye,inv,best.t,branchBase+183+branch)) { continue; }
            for (int leaf = 0; leaf < 5; leaf++) {
                int row = branch*5+leaf;
                if (!intersectsBranch(eye,inv,best.t,branchBase+row)) { continue; }
                for (int m = 0; m < 8; m++) { best = crystal(best,eye,ray,shapeBase+row*8+m); }
            }
        }
    }
    return best;
}

Hit garden(vec3 eye, vec3 ray, float limit) {
    Hit best = Hit(limit,-1);
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    // Constant offsets keep WebGL from indexing through an outer loop.
    // WebGPU loops over the same ranges to avoid inlining the trace twice.
    if (max(eye.z,eye.z+ray.z*limit) >= -2.0) {
        best = grove(best,eye,ray,inv,0,0);
    }
    if (rigChanged() && min(eye.z,eye.z+ray.z*best.t) <= -2.0) {
        best = grove(best,eye,ray,inv,213,1486);
    }
    return best;
}

// Convolve each strip with the reflected pixel cone. A polished bevel
// can turn through an entire light source inside a single pixel.
float stripLight(float distanceToStrip, float width, float spread) {
    float filtered = width+spread;
    return exp(-abs(distanceToStrip)/filtered)*width/filtered;
}

vec3 studio(vec3 r, float phase, float spread) {
    float az = r.x+0.43*r.z+0.28*sin(phase);
    float band = r.y+0.21*r.x-0.16*r.z;
    float soft = exp(-9.0*abs(band-0.54));
    float strip = stripLight(band-0.54,0.00465,spread)+0.62*stripLight(band-0.59,0.00313,spread);
    float blade = stripLight(az+0.21,0.0082,spread)*smoothstep(-0.3,0.5,r.y);
    // A broad, shaded source gives the facets a silver shoulder between glints.
    float panel = smoothstep(0.08,0.14+spread,band)*(1.0-smoothstep(0.14,0.47,band));
    float ribs = 0.67+0.33*cos(33.0*az)/(1.0+360.0*spread*spread);
    vec3 pearl = vec3(0.46,0.67,0.98)*panel*ribs*(0.074+0.14*smoothstep(-0.38,0.1,az));
    return pearl+vec3(0.61,0.76,1.0)*(0.043*soft+4.6*strip+5.8*blade)
        +spectrum(0.36+0.19*r.x)*(0.11*stripLight(r.y+0.32,0.0256,spread)+2.1*stripLight(az-0.53,0.00658,spread));
}

// Project the reflected ray onto the moving fracture field. The same
// height and radiance atlas lights the floor, its mist and its reflection.
vec3 reflectedBed(vec3 p, vec3 r, vec2 origin, float phase) {
    if (r.y >= -0.015 || p.y < 0.0) { return vec3(0.0); }
    float t = -p.y/r.y;
    vec2 position = p.xz+t*r.xz;
    vec2 xy = (position-origin)*12.0+vec2(255.5,-0.5);
    float border = max(abs(xy.x-255.5),abs(xy.y-255.5));
    if (border >= 254.0) { return vec3(0.0); }
    ivec2 i = ivec2(floor(xy));
    vec2 f = fract(xy);
    float a = mix(texelFetch(bedTex,i,0).g,texelFetch(bedTex,i+ivec2(1,0),0).g,f.x);
    float b = mix(texelFetch(bedTex,i+ivec2(0,1),0).g,texelFetch(bedTex,i+ivec2(1,1),0).g,f.x);
    float light = mix(a,b,f.y);
    float fade = (1.0-smoothstep(211.0,254.0,border))*smoothstep(0.015,0.21,-r.y);
    vec3 tint = spectrum(0.48+0.29*sin(position.x*0.21+phase));
    return tint*power*fade*(0.14+0.92*fissure)*light*(0.32+2.1*light);
}

// Evaluate a pair of opposing polished fractures in each facet's tangent
// frame. Their glints are convolved with the footprint before exposure.
vec3 fractureLight(vec3 q, vec3 r, vec3 face, float seed, float phase, float cone, float pulse, vec3 tint) {
    if (cone>=0.18) { return vec3(0.0); }
    vec2 st = vec2(q.x-0.69*q.z,q.y+0.27*q.x);
    vec2 uv = st*vec2(4.31,5.41)+vec2(seed*121.0);
    float stepA = noise2(uv*vec2(1.71,0.349));
    float stepB = noise2(uv+vec2(0.217*stepA));
    float fine = noise2(st*13.71+vec2(0.19*stepB));
    float wave = st.y-0.171*st.x+0.063*stepA+0.041*stepB;
    float a = abs(fract(wave*1.71+seed*47.0)-0.5);
    float b = abs(fract(1.79*st.x-0.37*wave+0.071*stepB+seed*9.17)-0.5);
    float fault = stripLight(a,0.013,cone*1.97)+0.47*stripLight(b,0.009,cone*1.57);
    float spark = smoothstep(0.56,0.891,fine)*smoothstep(0.391,0.791,stepA);
    float incident = abs(r.y-0.34*face.x+0.61*r.z+0.37*sin(phase)-0.37*stepB);
    float light = 0.091+1.21*exp(-4.31*incident);
    vec3 body = mix(vec3(0.041,0.271,1.11),tint,0.47);
    vec3 scatter = body*stepB*stepB*pulse*power;
    scatter += (tint+vec3(0.11,0.27,0.47))*fault*stepA;
    scatter += vec3(0.26,0.37,0.71)*spark*gloss*fault;
    return scatter*light*(1.0-smoothstep(0.019,0.18,cone));
}

// Integrate a confined vein along the transmitted chord. Its local scale
// follows the parent shard. A second, sheared lattice breaks the vein
// into slivers, fading back to the transmitted core in the distance.
vec3 coreLight(vec3 q, vec3 exitPoint, float phase, float seed, float cone, float pulse, vec3 tint, vec3 absorption) {
    vec3 chord = exitPoint-q;
    float len = length(chord);
    vec3 stretch = vec3(1.14,0.71,1.23);
    vec3 v = stretch*chord;
    vec3 delta = stretch*(q-vec3(0.051*sin(seed*7.1),-0.23,0.039*cos(phase+seed*11.0)));
    float u = clamp(-dot(delta,v)/max(0.000001,dot(v,v)),0.0,1.0);
    vec3 mid = q+u*chord;
    vec3 offset = delta+u*v;
    float falloff = exp(-10.31*dot(offset,offset));
    float transmission = exp(-1.91*len*u);
    float field = falloff*transmission*(1.0-exp(-2.91*len));
    vec3 deep = mix(tint,vec3(0.017,0.161,1.41),0.62);
    vec3 color = deep*field*power*(0.099+0.97*pulse*pulse);
    if (cone<0.37 && len>0.011) {
        float streak = mid.y+0.41*mid.z-0.27*mid.x;
        vec2 plate = vec2(mid.x+0.73*mid.z,streak)*vec2(3.17,4.73)+vec2(seed*71.19);
        float growth = noise2(plate);
        float grain = noise2(plate*2.91+vec2(growth));
        float fade = 1.0-smoothstep(0.073,0.37,cone);
        float seam = abs(fract(2.31*streak+0.29*growth+seed)-0.5);
        float hair = stripLight(seam,0.021,1.71*cone);
        vec3 wet = mix(deep,vec3(0.041,0.611,1.31),smoothstep(0.331,0.79,growth));
        color += wet*(1.91+5.07*hair)*field*fade*power*grain*grain;
    }
    return color*(vec3(0.59)+0.41*absorption);
}

// Follow the refracted ray to its first exit plane in the same octahedron.
// Its optical thickness sets absorption. The back facet returns a second,
// colour-separated image of the light strips when it reaches the critical angle.
vec3 glass(Hit hit, vec3 ray, vec3 p, float phase, float footprint, bool secondary) {
    vec3 delta = p-texelFetch(shapeTex,ivec2(0,hit.index),0).xyz;
    vec4 U = texelFetch(shapeTex,ivec2(1,hit.index),0);
    vec4 V = texelFetch(shapeTex,ivec2(2,hit.index),0);
    vec4 W = texelFetch(shapeTex,ivec2(3,hit.index),0);
    vec3 q = vec3(dot(delta,U.xyz),dot(delta,V.xyz),dot(delta,W.xyz));
    vec3 f = abs(q)*vec3(W.w,V.w,W.w*0.71);
    float bevel = max(0.026*W.w,0.48*footprint);
    vec3 facets = (2.0*step(vec3(0.0),q)-vec3(1.0))*smoothstep(vec3(0.0),vec3(bevel),f);
    vec3 n = normalize(U.xyz*facets.x+V.xyz*facets.y+W.xyz*facets.z);
    float cosine = clamp(-dot(ray,n),0.0,1.0);
    float fresnel = 0.051+0.949*pow(1.0-cosine,5.0);
    float edge = min(f.x,min(f.y,f.z))*max(0.16,cosine);
    float width = max(0.005,footprint*0.57);
    float line = exp(-edge/width)*min(1.0,0.016/width);
    vec3 tint = spectrum(0.35+0.31*sin(p.x*0.22+phase)+0.15*U.w);
    tint = mix(tint,vec3(0.091,0.161,1.13),0.19+0.19*U.w);
    float pulse = 0.5+0.5*cos(phase*2.0-p.y*0.91+U.w*6.28);
    vec3 r = normalize(reflect(ray,n)+0.046*vec3(3.1*sin(0.31*p.x),p.y-4.0,sin(p.z)));
    vec2 origin = bedOrigin(camera(phase));
    float facetDistance = min(f.x,min(f.y,f.z));
    float shoulder = 1.0-smoothstep(0.0,bevel+footprint,facetDistance);
    float spread = 0.105*shoulder*footprint/bevel+0.015*min(1.0,footprint/W.w);
    vec3 environment = studio(r,phase,spread)+reflectedBed(p,r,origin,phase);
    vec3 col = vec3(0.0003,0.0003,0.0019)+environment*(0.22+gloss*(0.72+2.1*fresnel));
    float rimLight = 0.42+0.58*smoothstep(-0.7,0.82,r.y-r.x*0.54);
    vec3 coat = vec3(0.82)+0.18*cos(vec3(17.1,20.3,24.5)*(0.8+0.2*U.w-0.32*cosine));
    col *= mix(vec3(1.0),coat,fresnel);
    col += tint*(0.033*fresnel+power*(0.067+1.54*pulse*pulse)*line*rimLight);
    float lobe = 1.0+145.0*spread*spread;
    col += vec3(0.37,0.72,1.0)*pow(max(0.0,dot(r,normalize(vec3(-0.3,0.72,-0.6)))),145.0/lobe)*6.0*gloss/lobe;

    // The floor's broadened cone only resolves the outer bevel and the
    // area lights. Reserve internal reflection for the primary image.
    if (secondary) { return col+0.018*tint*power; }
    vec3 inside = refract(ray,n,0.641);
    vec3 d = vec3(dot(inside,U.xyz),dot(inside,V.xyz),dot(inside,W.xyz));
    vec4 planes = diagonals(d);
    vec4 exitT = (vec4(1.0)-diagonals(q)*(2.0*step(vec4(0.0),planes)-vec4(1.0)))/max(abs(planes),vec4(0.000001));
    float lengthInGlass = max(0.0,min(min(exitT.x,exitT.y),min(exitT.z,exitT.w)));
    vec3 exitPoint = q+lengthInGlass*d;
    vec3 side = 2.0*step(vec3(0.0),exitPoint)-vec3(1.0);
    vec3 back = normalize(U.xyz*side.x+V.xyz*side.y+W.xyz*side.z);
    vec3 bounce = reflect(inside,back);
    float critical = 1.0-smoothstep(0.735,0.80,dot(inside,back));
    float distanceInRadii = lengthInGlass/max(W.w,0.001);
    vec3 throughput = exp(-(vec3(3.08)-1.68*tint)*distanceInRadii);
    float band = bounce.y+0.21*bounce.x-0.16*bounce.z-0.54;
    vec3 split = vec3(band)+vec3(-0.018,0.0,0.023)*(1.0-cosine);
    float innerLobe = 1.0+52.0*spread;
    vec3 glint = exp((-52.0/innerLobe)*abs(split))/innerLobe;
    float returnBand = bounce.x+0.43*bounce.z+0.28*sin(phase);
    glint += vec3(0.22,0.71,1.0)*stripLight(returnBand+0.21,0.0256,spread);
    float internalEdge = min(abs(exitPoint.x),min(abs(exitPoint.y),abs(exitPoint.z)));
    float innerWidth = max(0.019,width/W.w);
    float filament = exp(-internalEdge/innerWidth)*min(1.0,0.034/innerWidth);
    vec3 light = gloss*glint*(1.05+1.8*critical)+power*tint*(0.018+1.59*filament);
    // At the exit, trace transmitted light and the internal return separately.
    // A ray cannot transmit above the critical angle.
    vec3 exitPos = p+inside*lengthInGlass;
    vec3 through = refract(inside,-back,1.56);
    float transmission = smoothstep(0.768,0.806,dot(inside,back));
    if (transmission > 0.0) {
        light += transmission*(1.64*reflectedBed(exitPos,through,origin,phase)
                 +0.48*gloss*studio(through,phase,spread+0.012));
    }
    if (critical > 0.0) {
        light += 1.23*critical*reflectedBed(exitPos,bounce,origin,phase);
    }

    // Intersect a buried cleavage plane in the growing crystal's own frame.
    // The plane slides behind the polished face as the viewpoint changes.
    vec3 axis = vec3(0.74,0.39+U.w*0.15,-0.58);
    float rate = dot(d,axis);
    float path = (0.29*U.w-0.145-dot(q,axis))*rate/(rate*rate+0.00001);
    float cone = footprint/max(W.w,0.001);
    if (path > 0.0 && path < lengthInGlass && cone < 0.22) {
        vec3 layer = q+path*d;
        float vein = layer.x*0.84+layer.y*1.91+layer.z*0.44;
        float fibre = layer.z-0.46*layer.x;
        float scale = cone*(1.0+0.38/max(0.09,abs(rate)*W.w));
        float growth = noise2(vec2(fibre*5.2,vein*11.0)+U.w*38.0);
        float streak = abs(fract(vein*3.8+0.23*growth+U.w)-0.5);
        float needle = stripLight(streak,0.027,1.9*scale);
        float cut = smoothstep(0.0,footprint,min(path,lengthInGlass-path));
        float density = cut*(1.0-smoothstep(0.04,0.22,cone))*smoothstep(0.35,0.76,growth);
        vec3 inclusion = mix(tint,vec3(0.57,0.88,1.0),smoothstep(-0.32,0.51,fibre));
        light += inclusion*power*density*(0.23+3.41*needle)*(0.47+pulse);
    }
    col += (1.0-fresnel)*throughput*light;
    col += fractureLight(q,r,n,U.w,phase,cone,pulse,tint);
    col += (1.0-fresnel)*coreLight(q,exitPoint,phase,U.w,cone,pulse,tint,throughput);
    return col;
}

// Fine forks below the polished surface, anchored to the plate. Break
// the caustic up at the incision wall and filter it by the pixel cone.
vec3 mineral(vec3 p, vec3 ray, vec4 tile, float aa, float phase, float wave, float width, vec3 tint) {
    vec2 s = p.xz;
    float seed = tile.w;
    vec2 u = spin(s,seed*41.131);
    float locality = noise2(u*3.11+vec2(seed*11.0));
    float flake = noise2(u*vec2(8.71,6.49)+vec2(locality));
    float chip = noise2(u*vec2(12.31,21.13)+vec2(0.72*flake));
    float line = abs(locality+0.27*flake+0.11*chip-0.671);
    float vein = stripLight(line,0.0067,aa*3.11);
    float prox = exp(-9.71*tile.z);
    float spark = smoothstep(0.61,0.841,chip)*smoothstep(0.31,0.611,flake);
    float glare = 0.5+0.5*sin(phase*2.0+7.39*p.x+9.71*p.z+seed*7.31);
    vec3 gilt = mix(vec3(0.47,0.171,0.079),vec3(0.39,0.61,1.13),flake);
    vec3 slivers = gilt*vein*(0.047+0.47*prox)*(0.21+0.71*glare);
    float wet = pow(chip,11.0)*gloss;
    slivers += vec3(0.37,0.57,0.93)*wet*vein*(0.11+0.83*glare);
    if (tile.z<0.131) {
        vec2 across = tile.xy;
        float incidence = dot(ray.xz,across);
        float depth = (width+tile.z)/max(0.071,abs(incidence)*0.43);
        vec2 wall = s+ray.xz*min(0.291,depth);
        float facet = noise2(wall*vec2(23.01,19.17)+vec2(seed*11.39));
        float cut = stripLight(tile.z-width*1.83+0.016*(facet-0.5),0.004,aa);
        vec3 under = mix(vec3(0.17,0.045,0.79),tint,0.61);
        slivers += under*(0.31+0.93*power)*wave*wave*cut*(0.23+1.51*facet);
        slivers += vec3(1.71,0.919,0.37)*spark*prox*glare*wave*min(1.0,vein+cut);
    }
    return slivers*(1.0-smoothstep(0.038,0.117,aa));
}

// Intersect a descending ray with the far wall of a recessed joint.
// tile.xy points from the current slab to the other, so the ray travels
// across the full cut on the near half and only the remainder beyond it.
vec3 joint(vec3 top, vec3 p, vec3 ray, vec4 tile, float aa, float width, float wave, vec3 tint) {
    float incidence = dot(tile.xy,ray.xz);
    float travelToWall = (width+tile.z*(2.0*step(0.0,incidence)-1.0))/max(0.001,abs(incidence));
    float depth = max(0.0,-ray.y*travelToWall);
    vec2 wall = p.xz+ray.xz*min(0.61,travelToWall);
    float rain = mix(noise2(wall*vec2(9.1,13.9)),0.5,smoothstep(0.007,0.041,aa));
    float split = noise2(wall*4.7+vec2(0.27*rain));
    float base = 0.023+0.039*split;
    float light = smoothstep(0.0,base,depth);
    float hot = exp(-abs(depth-base)*49.0);
    float lip = stripLight(tile.z-width,0.0027,0.53*aa);
    vec3 ore = mix(vec3(0.061,0.004,0.47),tint,0.391);
    vec3 glow = ore*(0.311+0.57*rain)*(0.031+2.71*light*light*light+1.09*hot);
    glow += vec3(0.69,0.27,1.47)*(0.091+0.71*split)*hot;
    float reveal = 1.0-smoothstep(width-aa,width+aa,tile.z);
    float pulse = (0.29+1.71*wave*wave)*power;
    vec3 cut = mix(top,glow*pulse,reveal);
    return cut+vec3(0.59,0.33,1.031)*lip*(0.671+0.93*split)*pulse;
}

// The two nearest nuclei define a bisector. Each plate has its own tilted
// mirror normal, with a bevel and a pulsing light source below the gap.
vec4 floorCell(vec2 p, float phase) {
    vec2 q = p*0.43;
    vec2 cell = floor(q);
    float first = 100.0;
    float second = 100.0;
    vec2 a = vec2(0.0);
    vec2 b = vec2(0.0);
    float id = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 key = cell+vec2(float(i),float(j));
            float seed = hashCell(ivec2(key));
            vec2 d = key+vec2(0.5)+0.34*vec2(cos(seed*6.28+0.23*sin(phase)),sin(seed*6.28+0.23*sin(phase)))-q;
            float ds = dot(d,d);
            if (ds < first) { second = first; b = a; first = ds; a = d; id = seed; }
            else if (ds < second) { second = ds; b = d; }
        }
    }
    float edge = (second-first)/max(0.01,2.0*length(a-b));
    return vec4(normalize(b-a),edge,id);
}

float bedHeight(vec2 p, vec2 origin) {
    vec2 xy = (p-origin)*12.0+vec2(255.5,-0.5);
    ivec2 i = clamp(ivec2(floor(xy)),ivec2(0),ivec2(510));
    vec2 f = fract(xy);
    float a = texelFetch(bedTex,i,0).r;
    float b = texelFetch(bedTex,i+ivec2(1,0),0).r;
    float c = texelFetch(bedTex,i+ivec2(0,1),0).r;
    float d = texelFetch(bedTex,i+ivec2(1,1),0).r;
    float fade = 1.0-smoothstep(210.0,254.0,max(abs(xy.x-256.0),abs(xy.y-256.0)));
    return mix(mix(a,b,f.x),mix(c,d,f.x),f.y)*fade;
}

float terrain(vec3 eye, vec3 ray, float limit) {
    // Below the tallest plate even a rising ray can strike the relief.
    if (eye.y > 0.83 && ray.y >= -0.001) { return limit; }
    vec2 origin = bedOrigin(eye);
    float t = max(0.0,(eye.y-0.83)/max(-ray.y,0.001));
    // Grazing rays need a longer search as the lens descends from the rail.
    float rail = 2.1+4.8*altitude;
    int budget = 48+int(144.0*clamp((rail-eye.y)/(rail-0.83),0.0,1.0));
    for (int i = 0; i < budget; i++) {
        if (t >= limit) { return limit; }
        vec3 p = eye+t*ray;
        float gap = p.y-bedHeight(p.xz,origin);
        if (gap < 0.006) { return t; }
        t += max(0.012,gap*0.64);
    }
    if (ray.y >= -0.001 || eye.y <= 0.0) { return limit; }
    return min(limit,-eye.y/ray.y);
}

// Integrate a shallow layer of light above the active fractures. The upper
// limit is the first surface so the light disappears behind passing shards.
vec3 underglow(vec3 eye, vec3 ray, float dist, float phase) {
    vec2 origin = bedOrigin(eye);
    float start = max(0.0,dist-4.2);
    float energy = 0.0;
    if (eye.y+dist*ray.y > 3.6 || dist > 40.0) { return vec3(0.0); }
    for (int j = 0; j < 9; j++) {
        float f = (float(j)+0.5)/9.0;
        vec3 p = eye+mix(start,dist,1.0-f*f)*ray;
        vec2 xy = (p.xz-origin)*12.0+vec2(255.5,-0.5);
        ivec2 i = clamp(ivec2(floor(xy)),ivec2(0),ivec2(510));
        vec2 q = fract(xy);
        vec4 a = mix(texelFetch(bedTex,i,0),texelFetch(bedTex,i+ivec2(1,0),0),q.x);
        vec4 b = mix(texelFetch(bedTex,i+ivec2(0,1),0),texelFetch(bedTex,i+ivec2(1,1),0),q.x);
        vec4 field = mix(a,b,q.y);
        float height = max(0.0,p.y-field.x);
        float beam = field.z*exp(-(0.92+0.66*field.w)*height);
        float mist = field.y*exp(-2.86*height);
        float border = max(abs(xy.x-256.0),abs(xy.y-256.0));
        energy += f*(0.74*mist+0.31*beam)*(1.0-smoothstep(215.0,253.0,border));
    }
    vec3 endPoint = eye+ray*dist;
    return spectrum(0.48+0.29*sin(endPoint.x*0.21+phase))*energy*power*0.52*(1.0-smoothstep(26.0,40.0,dist));
}

// Linear knots keep the distant slopes cut like the foreground glass.
float ridge(float x, float seed) {
    float i = floor(x);
    return mix(hashCell(ivec2(vec2(i,seed))),hashCell(ivec2(vec2(i+1.0,seed))),fract(x));
}

// Box-filter the signed slope across a pixel footprint.
float ridgeSlope(float x, float seed, float spread) {
    float w = clamp(spread,0.001,0.62);
    return (ridge(x+w,seed)-ridge(x-w,seed))*(0.5/w)*(1.0-smoothstep(0.33,0.87,spread));
}

// Triangulated ridges. Each sample carries height and the two
// partial derivatives on its facet. Fold at a contour to cut a gully.
vec3 escarpment(vec2 p, float seed, float footprint) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    float flip = step(1.0,f.x+f.y);
    vec2 origin = i+vec2(flip,flip+seed);
    float face = 1.0-2.0*flip;
    vec2 local = (f-vec2(flip))*face;
    float h = hashCell(ivec2(origin));
    vec2 g = vec2(hashCell(ivec2(origin+vec2(face,0.0))),hashCell(ivec2(origin+vec2(0.0,face))))-vec2(h);
    float altitudeHere = h+dot(g,local)-0.471;
    float signFade = 1.0-2.0*smoothstep(-footprint,footprint,altitudeHere);
    // Extend the adjacent plane across the nearest edge and blend
    // their gradients over the pixel footprint. Shared edges carry
    // the same lighting when approached from either triangle.
    float diag = 1.0-local.x-local.y;
    float boundary = min(min(local.x,local.y),diag);
    vec2 slope = g;
    if (boundary<footprint) {
        vec2 opposite = vec2(1.0);
        if (boundary==local.x) { opposite.x = -1.0; }
        else if (boundary==local.y) { opposite.y = -1.0; }
        float adj = hashCell(ivec2(origin+face*opposite))-h;
        vec2 neighbor = vec2(adj)-g.yx;
        if (opposite.x<0.0) { neighbor = vec2(g.y-adj,g.y); }
        else if (opposite.y<0.0) { neighbor = vec2(g.x,g.x-adj); }
        slope = mix(neighbor,g,0.5+0.5*smoothstep(0.0,footprint,boundary));
    }
    return vec3(1.0-abs(altitudeHere)*1.91,slope*face*signFade);
}

// Each range occupies a fixed world plane. Project from the moving eye
// so the nearer crest can slide across the distant citadels.
vec4 skyline(vec3 rgb, float depth, vec3 eye, vec3 ray, float phase, float px) {
    vec4 result = vec4(rgb,depth);
    for (int i = 2; i >= 0; i--) {
        float k = float(i);
        float z = 44.0+25.0*k+6.0*k*k;
        float t = (z-eye.z)/max(0.001,ray.z);
        if (t <= 0.0 || ray.z < 0.001) { continue; }
        if (t >= depth && depth < 159.99) { continue; }
        vec2 q = (eye.xy+t*ray.xy)/z;
        // A translated eye can look up at the nearest range. Cull above
        // the highest possible crest and its mist in range coordinates.
        if (q.y > 0.430+0.019*k) { continue; }
        float x = q.x+2.73*k;
        float aa = px*t*ray.z/z;
        float mass = ridge(x*4.7,17.0);
        float shoulderLine = ridge(x*9.7,34.0);

        float crag = ridge(x*18.0,21.0);
        float crest = 0.027+0.019*k+0.13*mass*mass+0.033*shoulderLine+0.051*crag+0.017*ridge(x*73.0,32.0)+0.011*mix(ridge(x*187.0,131.0),0.5,smoothstep(0.29,0.89,aa*187.0));
        float h = q.y-crest;
        if (h > 0.16) { continue; }
        vec3 tint = spectrum(0.44+0.19*sin(4.1*x+phase)+0.12*k);
        // Broken crowns grow in families along the summit.
        float u = (x-h*(crag-0.5)*0.44)*104.0;
        float id = floor(u);
        float r = hashCell(ivec2(vec2(id,73.0)));
        float family = ridge(x*12.0,41.0);
        float height = (0.009+0.13*family*family*family)*(0.12+0.88*r*r);
        float v = h/height;
        float side = fract(u)-0.5;
        float blade = max((abs(side)-0.35+0.25*max(v,0.0))/104.0,h-height+0.009*abs(side));
        // Broad split obelisks interrupt the smaller needles.
        float tower = x*5.3;
        float lot = floor(tower);
        float mark = hashCell(ivec2(vec2(lot,121.0)));
        float axis = fract(tower)-0.5+(mark-0.5)*h*2.8;
        float rise = 0.105*smoothstep(0.46,0.96,mark);
        float split = abs(axis-0.022);
        float crown = max((abs(axis)-0.064+0.41*h)/5.3,h-rise+0.22*abs(axis+0.031));
        crown = max(crown,min((0.007-split)/5.3,h-0.36*rise));
        float edge = min(h,min(blade,crown));
        float cover = 1.0-smoothstep(-aa,aa,edge);
        float mist = exp(-23.0*max(0.0,h));
        vec3 back = result.rgb+tint*0.063*mist*(1.0-smoothstep(0.10,0.16,h));
        float base = smoothstep(0.0,0.035,q.y);
        if (cover<=0.0) {
            result = vec4(mix(result.rgb,back,base),result.a);
            continue;
        }
        float veil = 0.0017+0.0041*k+0.013*exp(-32.0*abs(q.y-0.042));
        vec3 rock = tint*(veil+0.025*step(side,0.0));
        if (h<aa) {
            // Split each planar slope into smaller fans. The same signed
            // slopes that shape the crest separate lit and shaded faces.
            float flank = ridgeSlope(4.7*x,17.0,0.14);
            float aspect = ridgeSlope(18.0*x,21.0,0.19);
            float run = max(0.0,0.041+0.019*k+0.123*mass*mass+0.045*crag-q.y);
            float drainage = (0.47*flank+0.19*aspect+0.53*(shoulderLine-0.5))*run;
            vec2 basin = vec2(x+drainage-0.311*q.y,q.y+0.423*x+0.007*crag);
            vec3 ridgeA = escarpment(basin*vec2(35.0,21.0),14.0,aa*37.0);
            vec2 ledge = vec2(x-0.611*q.y,q.y+0.739*x)+vec2(0.017,-0.009)*ridgeA.x;
            vec3 ridgeB = escarpment(ledge*vec2(51.0,39.0),73.0,aa*67.0);
            vec2 axisB = vec2(x+0.49*q.y,q.y-0.613*x)+vec2(0.0051,0.0073)*ridgeB.x;
            vec3 ridgeC = escarpment(axisB*vec2(117.0,97.0),157.0,aa*143.0);
            float aaB = 1.0-smoothstep(0.217,0.711,aa*81.0);
            float aaC = 1.0-smoothstep(0.191,0.671,aa*177.0);
            float facet = ridgeA.y+0.67*ridgeA.z;
            float fold = (ridgeB.y+0.61*ridgeB.z)*aaB;
            float toe = (ridgeC.y-0.43*ridgeC.z)*aaC;
            float slope = 0.671*flank+0.31*aspect+0.79*facet+0.53*fold+0.413*toe;
            float bright = smoothstep(0.031,0.71,slope);
            float rib = 0.37*ridgeA.x+0.39*mix(0.51,ridgeB.x,aaB)+0.24*mix(0.51,ridgeC.x,aaC);
            float shoulder = exp(-max(0.0,-h)*(31.0-13.0*rib));
            float frost = smoothstep(0.57,0.901,0.621*shoulder*mass+0.647*rib+0.31*toe);
            float shelf = smoothstep(0.31,0.87,rib+0.31*fold);
            float valley = exp(-39.0*abs(q.y-0.053-0.019*mass));
            vec3 ice = mix(tint,vec3(0.23,0.431,0.739),0.89);
            vec3 shadow = vec3(0.0007,0.0011,0.0029)+ice*k*(0.0031+0.043*valley);
            float sun = bright*(0.029+0.071*shelf+0.209*frost)*(0.37+0.63*mass)*(0.197+0.803*shoulder);
            float edgeSnow = stripLight(h,0.0019,aa)*smoothstep(0.43,0.81,crag+0.47*fold);
            vec3 flutes = shadow+ice*(sun+0.227*edgeSnow)+tint*power*0.053*exp(-abs(h)*191.0);
            rock = mix(rock,flutes,1.0-smoothstep(-aa,aa,h));
        }
        if (crown < blade && h > 0.0) {
            rock = tint*(veil+0.038*step(axis,-0.028)+0.32*power*exp(-abs(axis+0.029)*190.0));
        }
        float beacon = exp(-abs(v-0.76)*16.0-abs(side)*6.0)*smoothstep(0.016,0.05,height);
        rock += tint*power*(1.8*beacon*(0.65+0.35*sin(2.0*phase+id)));
        result = vec4(mix(result.rgb,mix(back,rock,cover),base),mix(result.a,min(t,depth),step(0.5,cover*base)));
    }
    return result;
}

// A pulse lights each receiving star, including where branches reconnect.
// Distances accumulate along branches so a fork splits the pulse in time.
vec3 starLink(vec2 p, vec2 a, vec2 b, float path, float arrival, float beat, float aa, vec3 tint, float weight) {
    vec2 ab = b-a;
    float u = clamp(dot(p-a,ab)/max(dot(ab,ab),0.000001),0.0,1.0);
    vec2 d = p-a-u*ab;
    float rr = dot(d,d);
    if (rr > 0.095) { return vec3(0.0); }
    float along = mix(path,arrival,u);
    float wave = 0.5+0.5*cos(beat-1.34*along);
    float flash = pow(wave,26.0);
    float width = max(0.009,0.56*aa);
    float wire = exp(-rr/(width*width))*0.014/width;
    return tint*weight*((0.29+0.91*flash)*wire+0.021*wave*exp(-rr*108.0));
}

vec3 starNode(vec2 d, float path, float beat, float aa, vec3 tint, float size) {
    float rr = dot(d,d);
    if (rr > 0.18) { return vec3(0.0); }
    float pulse = pow(0.5+0.5*cos(beat-1.34*path),12.0);
    float radius = 0.021*size;
    float w = radius*radius+0.38*aa*aa;
    float core = exp(-rr/w)*radius*radius/w;
    float glow = exp(-rr*100.0/(size*size));
    return (0.78+2.2*pulse)*((tint+vec3(0.75))*3.6*core+tint*0.19*glow);
}

vec3 starGraph(vec2 q, float layer, float phase, float px) {
    float span = 0.44-0.12*layer;
    float cell = floor(q.x/span+0.37*layer);
    float seed = hashCell(ivec2(vec2(cell,231.0+layer)));
    float r = hashCell(ivec2(vec2(cell,321.0+layer)));
    vec2 origin = vec2((cell+0.5-0.37*layer)*span,0.229+0.155*r);
    float scale = span*(0.066+0.051*seed);
    vec2 delta = (q-origin)/scale;
    if (dot(delta,delta) > 17.5) { return vec3(0.0); }
    float angle = 4.7*seed+2.4*r+0.14*sin(phase+cell);
    vec2 p = spin(delta,-angle);
    float aa = px/scale;
    float beat = 3.0*phase+17.0*r;
    vec3 tint = spectrum(0.12+0.39*seed+0.065*sin(phase+cell))+vec3(0.09,0.12,0.19);
    vec2 prev = vec2(-2.21,0.65*(r-0.5));
    float path = 0.0;
    vec3 light = starNode(p-prev,path,beat,aa,tint,1.1);
    for (int j = 1; j <= 5; j++) {
        float i = float(j);
        float a = hashCell(ivec2(vec2(cell,411.0+13.0*layer+i)));
        float b = hashCell(ivec2(vec2(cell,531.0+13.0*layer+i)));
        vec2 node = vec2(-2.24+0.87*i+0.37*(b-0.5),1.43*(a-0.5));
        node += 0.12*vec2(cos(phase+7.0*b),sin(phase+9.0*a));
        float lastPath = path;
        path += length(node-prev);
        // Reject whole branches before shading individual wires and stars.
        if (p.x < node.x-2.0 || p.x > node.x+2.4) { prev = node; continue; }
        if (abs(p.y) < 1.27) {
            light += starLink(p,prev,node,lastPath,path,beat,aa,tint,1.0);
            light += starNode(p-node,path,beat,aa,tint,0.78+1.18*b*b);
        }
        if (j < 5 && (j == 2 || b > 0.56)) {
            float side = 2.0*step(0.5,a)-1.0;
            vec2 leaf = node+vec2(0.91*(r-b),side*(0.54+0.83*b));
            float branch = path+length(leaf-node);
            light += starLink(p,node,leaf,path,branch,beat,aa,tint,0.78);
            light += starNode(p-leaf,branch,beat,aa,tint,0.85+0.42*a);
            if (b > 0.68) {
                light += starLink(p,prev,leaf,lastPath,branch,beat,aa,tint,0.45);
            } else {
                vec2 tip = leaf+vec2(0.48+0.45*a,side*(r-0.28));
                tip *= min(1.0,3.48/max(0.01,length(tip)));
                light += starLink(p,leaf,tip,branch,branch+length(tip-leaf),beat,aa,tint,0.71);
                light += starNode(p-tip,branch+length(tip-leaf),beat,aa,tint,0.78);
            }
        }
        prev = node;
    }
    return light*(1.0-0.48*layer)*(0.48+0.66*power);
}

vec4 scene(vec2 uv, float px) {
    float phase = 6.28318530718*fract(time);
    vec3 eye = camera(phase);
    vec3 ray = sight(uv,phase);
    Hit hit = garden(eye,ray,160.0);
    float plane = terrain(eye,ray,hit.t);
    float dist = min(plane,hit.t);
    // Keep the authored frontal projection and overlap neighbouring
    // skyline sectors. Stars and ridge lights stay at a fixed bearing.
    vec3 col = vec3(0.0);
    vec3 air = vec3(0.0);
    float haze = 0.0;
    float pole = rigBlend()*smoothstep(0.56,0.86,ray.y);
    float sideMix = sideWeight(ray);
    for (int panel = 0; panel < 2; panel++) {
        vec2 axis = vec2(0.0,1.0);
        if (ray.z < 0.0) { axis.y = -1.0; }
        if (sideMix >= 1.0 || panel == 1) { axis = vec2(sign(ray.x),0.0); }
        vec3 localRay = meridian(ray,axis);
        vec3 localEye = meridian(eye,axis);
        vec2 sky = localRay.xy/max(0.10,localRay.z);
        vec2 offset = localEye.xy-localEye.z*sky;
        sky.x += axis.x*3.37+max(0.0,-axis.y)*7.8;
        float falloff = exp(-5.8*abs(sky.y-0.027));
        float curtains = noise2(vec2(14.0*sky.x+0.63*sky.y+sin(phase),sky.y*0.6+cos(phase)));
        vec3 scatter = spectrum(0.48+0.26*sin(3.1*sky.x+phase))*(0.013+0.073*curtains*curtains);
        vec3 chart = scatter*falloff+vec3(0.001,0.001,0.004);
        if (dist >= 160.0 && sky.y > 0.045 && pole < 1.0) {
            chart += starGraph(sky+offset/174.0,0.0,phase,px/1.08);
            chart += starGraph(sky+offset/315.0,1.0,phase,px/1.08);
        }
        if (panel == 0) { col = chart; air = scatter; haze = falloff; }
        else {
            col = mix(col,chart,sideMix);
            air = mix(air,scatter,sideMix);
            haze = mix(haze,falloff,sideMix);
        }
        if (sideMix <= 0.0 || sideMix >= 1.0) { break; }
    }
    if (pole > 0.0 && dist >= 160.0) {
        vec2 cap = ray.xz*0.74+eye.xz/245.0;
        vec3 stars = starGraph(cap+vec2(2.7,0.23),0.0,phase,px*0.74);
        stars += starGraph(cap+vec2(0.51,0.56),1.0,phase,px*0.74);
        col = mix(col,vec3(0.001,0.001,0.004)+stars,pole);
    }
    if (hit.t < 160.0 && hit.t <= plane) {
        col = glass(hit,ray,eye+dist*ray,phase,px*dist,false);
        col = mix(col,air*(0.39+haze),1.0-exp(-0.00013*dist*dist));
    } else if (plane < 160.0) {
        vec3 p = eye+plane*ray;
        vec4 tile = floorCell(p.xz,phase);
        float wave = 0.5+0.5*sin(0.82*p.x+0.41*p.z-3.0*phase+1.3*sin(p.z*0.45+phase));
        float width = 0.003+0.036*fissure*(0.71+wave);
        float aa = max(0.001,plane*px*0.42/max(0.24,-ray.y));
        float core = stripLight(tile.z,0.43*width,0.69*aa);
        float light = (core*2.07+0.097*exp(-tile.z*25.0))*(0.171+1.79*wave*wave);
        float lift = 0.5+0.5*sin(phase*2.0+tile.w*19.0);
        // A narrow polished lip catches a second reflection outside the hot seam.
        float rim = exp(-abs(tile.z-width-0.012)*49.0);
        // Centre the polished bevel on the height field's actual break.
        // In the interior of each plate the mirror settles onto its flat face.
        float bevelEnd = (0.13+0.23*lift)/(0.36+1.8*lift);
        float roll = 1.0-smoothstep(bevelEnd-0.065-aa,bevelEnd+0.065+aa,tile.z);
        float slope = (0.16+0.69*lift)*roll+0.35*rim;
        vec2 tilt = tile.xy*slope+0.064*vec2(sin(tile.w*91.0+phase),cos(tile.w*67.0-phase));
        float polish = noise2(p.xz*vec2(1.8,8.3)+tile.w*31.0)-0.5;
        tilt += 0.009*polish*tile.xy;
        vec3 n = normalize(vec3(tilt.x,1.0,tilt.y));
        vec3 r = reflect(ray,n);
        float fresnel = pow(1.0-clamp(-dot(n,ray),0.0,1.0),5.0);
        float reflectance = gloss*(0.27+0.61*fresnel)*(1.0-0.19*roll);
        vec3 tint = mix(spectrum(0.42+0.29*sin(p.x*0.21+phase)+0.12*tile.w),vec3(0.091,0.061,0.79),0.297);
        // Widen the secondary ray cone where a pixel straddles the bevel.
        float roughness = (0.16+3.2*roll*(1.0-roll)+1.72*rim)*aa;
        vec3 reflected = studio(r,phase,min(0.17,roughness));
        if (r.y > 0.02 && plane < 34.0 && roughness < 0.15 && gloss > 0.0) {
            vec3 origin = p+0.04*r;
            Hit mirror = garden(origin,r,48.0);
            if (mirror.index >= 0) {
                float footprint = (plane+mirror.t)*px+min(0.18,roughness*mirror.t*0.18);
                vec3 reflection = glass(mirror,r,origin+r*mirror.t,phase,footprint,true);
                float visibility = (1.0-smoothstep(23.0,34.0,plane))*(1.0-smoothstep(0.045,0.15,roughness))/(1.0+22.0*roughness);
                if (mirror.index >= 1486) { visibility *= rigBlend(); }
                reflected = mix(reflected,reflection,visibility);
            }
        }
        // Attenuate the light leaking through the ground beneath each rooted cluster.
        float contact = 0.0;
        for (int row = 0; row < 3; row++) {
            float j = float(row);
            float column = clamp(floor((p.x-4.1*j)/11.0+4.0),0.0,7.0);
            float k = column+8.0*j;
            if (p.z < -2.0) {
                column = clamp(floor((p.x+3.1*j)/11.0+3.75),0.0,7.0);
                k = column+8.0*j+24.0;
            }
            vec2 base = vec2((column-3.5)*11.0+4.1*j,10.0+15.0*j+5.2*sin(k*4.7));
            if (p.z < -2.0) {
                base = vec2((column-3.25)*11.0-3.1*j,-10.0-15.0*j+3.4*sin(k*4.7));
            }
            float h = (1.0+2.3*hashCell(ivec2(vec2(k,11.0))))*(1.0+0.72*j);
            vec2 offset = (p.xz-base)/h;
            if (k < 22.0 || (k >= 24.0 && k < 46.0)) { contact += exp(-6.0*dot(offset,offset)); }
        }
        float opening = 1.0-0.85*min(1.0,contact);
        float bevelLight = roll*wave*(0.023+0.052*polish);
        float caustic = stripLight(tile.z-bevelEnd,0.006,0.75*aa)*wave*wave;
        col = reflected*reflectance*(0.53+0.47*opening)
            +tint*(light+0.049*rim*wave+bevelLight+0.51*caustic)*power*opening;
        if (aa<0.117) {
            if (tile.z<width+6.0*aa+0.031) {
                vec3 cut = joint(col,p,ray,tile,aa,width,wave,tint);
                col = mix(col,cut,opening*(1.0-smoothstep(0.033,0.117,aa)));
            }
            col += mineral(p,ray,tile,aa,phase,wave,width,tint)*opening;
        }
        float plasma = stripLight(tile.z,0.0043+0.006*fissure,0.47*aa);
        col += (0.91*tint+vec3(0.091,0.031,0.17))*plasma*power*(0.271+1.491*wave*wave)*opening;
        col += air*0.223*pow(1.0+ray.y,4.0);
        col = mix(col,air,1.0-exp(-0.00071*plane*plane));
    }
    col += underglow(eye,ray,dist,phase);
    vec4 ranges = vec4(col,dist);
    if (dist >= 39.0 && (ray.y <= 0.36 || rigChanged())) {
        for (int panel = 0; panel < 2; panel++) {
            vec2 axis = vec2(0.0,1.0);
            if (ray.z < 0.0) { axis.y = -1.0; }
            if (sideMix >= 1.0 || panel == 1) { axis = vec2(sign(ray.x),0.0); }
            vec3 localRay = meridian(ray,axis);
            vec3 localEye = meridian(eye,axis);
            localEye.x += 119.0*axis.x+214.0*max(0.0,-axis.y);
            vec4 band = skyline(col,dist,localEye,localRay,phase,px);
            if (panel == 0) { ranges = band; }
            else { ranges = mix(ranges,band,sideMix); }
            if (sideMix <= 0.0 || sideMix >= 1.0) { break; }
        }
    }
    col = ranges.rgb;
    dist = ranges.a;
    return vec4(col,dist);
}

vec4 draw(vec2 pixel) {
    vec2 dims = max(vec2(1.0),floor(resolution*1.0));
    float px = max(1.0,1.28*resolution.y/resolution.x)/dims.y;
    return scene((pixel-0.5*dims)*px,px*rigFov());
}

void main() { fragColor = draw(gl_FragCoord.xy); }
