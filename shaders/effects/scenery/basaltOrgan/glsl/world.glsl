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
uniform float swell;
uniform float sunlight;
uniform float mist;
uniform float motes;
uniform float focus;
uniform sampler2D skyTex;
uniform sampler2D chipTex;
uniform sampler2D organTex;
uniform sampler2D seaTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 7.48245949;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
// The view is constant during traversal. Evaluate it once per ray.
bool moved;
float viewShift = 0.0;
float driftZ = 0.0;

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

// 0 in the original shot, 1 after the first degrees of a turn.
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x*71+4)*1597334677u) ^ (uint(p.y*83+3)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

const float HEX = 0.72;
const float ROW = 0.62353829;

float glide() { return fract(time)*PERIOD_Z; }
vec2 shear(vec3 p) {
    return vec2(p.x+0.072*p.y,p.z+driftZ-0.087*p.y);
}
vec2 tileId(vec2 p) {
    vec2 r = vec2(HEX,2.0*ROW);
    vec2 a = round(p/r)*2.0;
    vec2 b = floor(p/r)*2.0+vec2(1.0);
    vec2 q = p-a*r*0.5;
    vec2 s = p-b*r*0.5;
    if (dot(q,q)<dot(s,s)) { return a; }
    return b;
}
float hashCell(ivec2 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    return mix(mix(hashCell(ivec2(i)), hashCell(ivec2(i + vec2(1.0, 0.0))), f.x),
               mix(hashCell(ivec2(i + vec2(0.0, 1.0))), hashCell(ivec2(i + vec2(1.0))), f.x), f.y);
}

vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }

vec3 camera() {
    float t = 6.28318530718 * fract(time);
    float bob = 0.09 * swell * sin(2.0 * t + 0.5);
    return vec3(1.05 * (travel - 0.5), 1.56 + 0.36 * (altitude - 0.5) + bob, 2.2 * (approach - 0.5));
}

vec3 viewRay(vec2 uv) {
    float t = 6.28318530718 * fract(time);
    vec2 film = (uv - vec2(0.5)) * resolution / min(resolution.y, resolution.x * 1.24);
    film = turn(film, 0.018 * swell * cos(t + 0.3));
    vec2 yz = turn(vec2(film.y, 0.827), -(0.084 - 0.03 * (altitude - 0.5)));
    vec2 xz = turn(vec2(film.x, yz.y), -0.09 * (travel - 0.5));
    return normalize(vec3(xz.x, yz.x, xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = camera();
    if (moved) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}

// A high eye sees farther over the sea.
float sight(float height) {
    if (!moved) { return 1.0; }
    return 1.0+0.07*max(0.0,height-5.0);
}
// The lower half of the survey holds the front, the upper half all the rest.
vec4 surveySky(vec2 uv, float upper) {
    vec2 px = clamp(uv * vec2(864.0, 384.0) - vec2(0.5), vec2(0.0), vec2(862.999, 382.999));
    ivec2 i = ivec2(floor(px)) + ivec2(0, int(upper));
    vec2 f = fract(px);
    return mix(mix(texelFetch(skyTex, i, 0), texelFetch(skyTex, i + ivec2(1, 0), 0), f.x),
               mix(texelFetch(skyTex, i + ivec2(0, 1), 0), texelFetch(skyTex, i + ivec2(1, 1), 0), f.x), f.y);
}
vec4 sampleSky(vec3 ray) {
    if (!moved) {
        float az = atan(ray.x, max(0.01, ray.z));
        float el = asin(clamp(ray.y, -0.99, 0.99));
        return surveySky(vec2(az / 2.4 + 0.5, (el + 0.10) / 1.15),0.0);
    }
    float az = atan(ray.x,ray.z+0.000001*step(abs(ray.z),0.0000005));
    float el = asin(clamp(ray.y,-1.0,1.0));
    vec2 uv = vec2(az / 2.4 + 0.5, (min(el,0.99) + 0.10) / 1.15);
    float upper = 0.0;
    if (abs(az)>1.2) {
        if (az<0.0) { az += 6.28318531; }
        uv.x = (az - 1.2) / 3.88318531;
        upper = 384.0;
    }
    vec4 sky = surveySky(uv,upper);
    if (el>0.62) {
        // Overhead the clouds lie flat.
        vec2 lid = ray.xz/max(0.1,ray.y);
        vec4 above = surveySky(vec2(0.5+0.31*sin(0.9*lid.x+0.3*lid.y),0.68+0.21*sin(1.1*lid.y-0.3*lid.x)),384.0);
        sky = mix(sky,above,smoothstep(0.62,0.95,el));
    }
    return sky;
}

float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(ivec2(vec2(i.x,y0))),hash21(ivec2(vec2(i.x+1.0,y0))),u.x),
               mix(hash21(ivec2(vec2(i.x,y1))),hash21(ivec2(vec2(i.x+1.0,y1))),u.x),u.y);
}

float mineralAt(vec3 p, float cycles) {
    vec3 v = p*(cycles*64.0/PERIOD_Z);
    float y = floor(v.y);
    float f = fract(v.y);
    vec2 q = vec2(v.x+113.0*y,v.z);
    return mix(mappedNoise(q,cycles*64.0),mappedNoise(q+vec2(113.0,0.0),cycles*64.0),f*f*(3.0-2.0*f));
}

float mouthTide(vec2 id) {
    return viewShift*smoothstep(16.5,17.1,id.y*ROW-driftZ);
}
vec4 prism(vec2 id) {
    vec4 cell = texelFetch(organTex,clamp(ivec2(id)+ivec2(42,36),ivec2(0),ivec2(83)),0);
    if (moved) {
        // Submerge each row as it passes the mouth. The light and
        // reflection rays must see the same cross section.
        float arch = step(cell.x,cell.y);
        float tide = mouthTide(id);
        cell.x = mix(cell.x,-9.0,tide);
        cell.y = mix(cell.y,-9.0,tide);
        // Lift the soffit into the roof above the arch. A last row
        // thinning at its lower face would hang below the lintel.
        float span = 1.0-smoothstep(3.2,4.25,abs(id.x)*(0.5*HEX));
        float openEnd = span*viewShift*smoothstep(15.9,16.5,id.y*ROW-driftZ);
        // Keep the soffit under the lowest crown and leave solid walls intact.
        cell.y = mix(cell.y,7.4,openEnd*arch);
    }
    return cell;
}
// The island over the cave: its columns step down into the sea.
float crest(vec2 id, vec4 cell) {
    if (!moved) { return 100.0; }
    vec2 c = id*vec2(0.5*HEX,ROW)-vec2(0.0,driftZ);
    // Over the cave the top is flat.
    float crown = 8.1+0.93*cell.z+0.71*(cell.w-0.5);
    if (abs(c.x)<6.1 && c.y>-9.6 && c.y<13.6) { return crown; }
    float x = abs(c.x+0.93*sin(c.y*0.37+0.6)+0.31*sin(c.y*0.91));
    float beside = smoothstep(2.6,4.3,x);
    float channel = (1.0-smoothstep(3.2,4.25,abs(c.x)))*mouthTide(id);
    vec3 e = max(vec3(x-7.5,-11.4-c.y+1.2*sin(0.53*c.x+0.7),(c.y-14.4+0.7*sin(0.9*c.x))*beside),vec3(0.0));
    float fall = length(e)+1.1*(cell.z-0.5)*step(0.001,length(e));
    return mix(crown-9.7*smoothstep(0.0,5.7,fall),-9.0,channel);
}

float weather(vec2 q) {
    vec2 f = fract(q);
    ivec2 i = ivec2(vec2(wrapMod(floor(q.x),512.0),wrapMod(floor(q.y),512.0)));
    vec4 h = texelFetch(chipTex,i,0);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
// Work in the local cell after the exact six-plane traversal. Split
// cooling joints into the rock, chip the rim and plane off the arrises.
float cleave(vec3 p, vec2 center, vec4 cell, float top) {
    vec2 q = shear(p);
    vec2 uv = q-center;
    vec2 w = abs(uv);
    float sideA = w.x;
    float sideB = 0.5*w.x+0.8660254*w.y;
    float flank = max(max(sideA,sideB),0.5*(sideA+sideB)+0.021)-0.36;
    float y = p.y-dot(uv,(cell.zw-vec2(0.5))*0.48);
    float face = min(y-cell.x,cell.y-y);
    if (moved) { face = max(face,y-top); }
    float rim = max(max(flank,face),0.5*(flank+face)+0.031);
    float ore = weather(vec2(q.x*34.6+p.y*31.1,q.y*512.0/PERIOD_Z-37.2*p.y));
    float salt = cell.w;
    float fault = p.y*(0.37+0.31*cell.w)+cell.z*4.96+0.19*uv.x+0.076*ore+0.051*salt;
    float split = 1.0-smoothstep(0.005,0.053,abs(fract(fault)-0.5));
    float chip = 0.018*split*(0.54+0.63*ore)+0.018*sq(ore)+0.006*salt;
    return rim+chip;
}

// Exit a hexagonal cell through its first forward-facing half-plane.
// The tilted end planes use the same sheared basis as the long facets.
vec4 walkColumns(vec3 eye, vec3 ray, float limit, bool outside) {
    vec2 start = shear(eye);
    vec2 d = ray.xz+vec2(0.072,-0.087)*ray.y;
    vec2 a = vec2(1.0,0.0);
    vec2 b = vec2(0.5,0.866025404);
    vec2 c = vec2(-0.5,0.866025404);
    if (dot(a,d)<0.0) { a = -a; }
    if (dot(b,d)<0.0) { b = -b; }
    if (dot(c,d)<0.0) { c = -c; }
    vec3 reciprocal = vec3(1.0)/max(vec3(0.000001),vec3(dot(d,a),dot(d,b),dot(d,c)));
    vec2 id = tileId(start);
    float t = 0.0;
    vec2 side = vec2(0.0);
    float end = limit;
    float cut = 15.78;
    if (outside) {
        // An eye outside meets the island at its bounds.
        vec3 inv = (step(vec3(0.0),ray)*2.0-vec3(1.0))/max(abs(ray),vec3(0.0000001));
        vec3 near = (vec3(-14.4,-1.0,-18.5)-eye)*inv;
        vec3 far = (vec3(14.4,9.6,20.9)-eye)*inv;
        vec3 enter = min(near,far);
        vec3 outer = max(near,far);
        t = max(0.0,max(enter.x,max(enter.y,enter.z)));
        end = min(end,min(outer.x,min(outer.y,outer.z)));
        if (t>=end) { return vec4(0.0,0.0,0.0,limit); }
        id = tileId(start+d*t);
        // The shot ends at the mouth. A turned one goes on outside.
        cut = 15.78+6.0*viewShift;
    }
    if (ray.z>0.001) { end = min(end,(cut-eye.z)/ray.z); }
    for (int j = 0; j<64; j++) {
        if (t>=end) { break; }
        if (!outside && (j>41 || abs(id.x)>26.0 || id.y< -7.0 || id.y>46.0)) { break; }
        vec4 slab = prism(id);
        float top = 100.0;
        if (outside) { top = crest(id,slab); }
        vec2 u = start-id*vec2(0.5*HEX,ROW);
        vec3 h = (vec3(0.5*HEX)-vec3(dot(u,a),dot(u,b),dot(u,c)))*reciprocal;
        float leave = min(h.x,min(h.y,h.z));
        vec2 edge = a;
        if (leave==h.y) { edge = b; }
        if (leave==h.z) { edge = c; }
        vec2 slope = vec2(slab.z-0.5,slab.w-0.5)*0.48;
        float y0 = eye.y-dot(u,slope);
        float rise = ray.y-dot(d,slope);
        float y = y0+t*rise;
        float probe = t;
        vec3 flank = vec3(side.x,0.072*side.x-0.087*side.y,side.y);
        vec3 normal = normalize(flank+vec3(0.000001));
        if (y>slab.x && y<slab.y) {
            float signY = 1.0;
            float boundary = slab.x;
            if (rise>0.0) { boundary = slab.y; signY = -1.0; }
            probe = end;
            if (abs(rise)>0.000001) { probe = (boundary-y0)/rise; }
            vec3 plane = vec3(-slope.x,1.0-0.072*slope.x+0.087*slope.y,-slope.y);
            normal = normalize(plane)*signY;
        }
        if (outside && y>=top) {
            // Open air over the island.
            normal = vec3(0.0,1.0,0.0);
            probe = 100000.0;
            if (rise<-0.000001) { probe = (top-y0)/rise; }
        }
        float farT = min(leave,end);
        if (probe<farT && probe>=t) {
            vec2 center = id*vec2(0.5*HEX,ROW);
            float speed = 0.58/max(0.71,-dot(normal,ray));
            for (int i = 0; i<1024; i++) {
                vec3 p = eye+ray*probe;
                float h0 = cleave(p,center,slab,top);
                if (h0<0.00017) {
                    vec2 eps = vec2(0.003+0.00031*probe,0.0);
                    vec3 bevel = vec3(cleave(p+eps.xyy,center,slab,top),cleave(p+eps.yxy,center,slab,top),cleave(p+eps.yyx,center,slab,top))-vec3(h0);
                    vec3 n = normalize(bevel+0.0019*normal+vec3(0.000001));
                    return vec4(n,probe);
                }
                probe += max(0.00167,min(h0*speed,0.017));
                if (probe>=farT) { break; }
            }
        }
        t = max(t,leave);
        side = -edge;
        id += round(edge*vec2(2.0,1.15470054));
    }
    return vec4(0.0,0.0,0.0,limit);
}
vec4 cave(vec3 eye, vec3 ray, float limit) {
    if (!moved) { return walkColumns(eye,ray,limit,false); }
    return walkColumns(eye,ray,limit,true);
}
// Thin basalt laminae split across the prismatic joints. Salt spray
// bleaches exposed lips and leaves the lower stone mirror-wet.
// 1 on the outside of the island, 0 in the cave.
float openAir(vec3 p, vec4 cell, float top) {
    if (!moved) { return 0.0; }
    return viewShift*max(smoothstep(-0.4,0.3,p.y-0.5*(max(cell.y,-1.0)+top)),smoothstep(15.2,15.9,p.z));
}
vec3 basalt(vec3 p, vec3 n, vec3 ray, float depth, float t, bool reflected) {
    vec2 q = shear(p+ray*0.00031);
    vec2 id = tileId(q);
    vec4 cell = prism(id);
    vec2 uv = q-id*vec2(0.5*HEX,ROW);
    vec2 u = abs(uv);
    float edge = 0.5*HEX-max(u.x,0.5*u.x+0.8660254*u.y);
    float y = p.y-dot(uv,(cell.zw-vec2(0.5))*0.48);
    float cap = min(abs(y-cell.x),abs(y-cell.y));
    float top = crest(id,cell);
    float outside = openAir(p,cell,top);
    if (moved) { cap = min(cap,abs(y-top)); }
    vec3 pos = vec3(q.x,p.y,q.y);
    float scale = mineralAt(pos,1.0);
    float crackle = mineralAt(pos,3.0);
    float grain = mineralAt(pos,7.0);
    float pores = mineralAt(pos,14.0);
    float dust = mineralAt(pos,23.0);
    float footprint = depth/max(320.0,resolution.y);
    dust = mix(dust,0.5,smoothstep(0.002,0.009,footprint));
    pores = mix(pores,0.5,smoothstep(0.004,0.016,footprint));
    float fault = p.y*(0.37+0.31*cell.w)+cell.z*4.96+0.19*uv.x+0.076*scale+0.051*crackle;
    float f = fract(fault)-0.5;
    float joint = 1.0-smoothstep(0.008,0.026+0.021*grain,abs(f));
    float vein = abs(2.0*mineralAt(pos*vec3(0.31,0.85,1.0),1.0)-1.0);
    float split = 1.0-smoothstep(0.012,0.069,vein);
    float lip = 1.0-smoothstep(0.001,0.037+0.021*grain,cap);
    if (abs(n.y)>0.51) { lip = 1.0-smoothstep(0.003,0.036,edge); }
    vec3 rock = mix(vec3(0.047,0.058,0.069),vec3(0.168,0.151,0.132),sq(cell.z));
    rock = mix(rock,vec3(0.18,0.209,0.213),0.39*scale);
    float layer = 0.31+0.50*crackle+0.61*grain+0.35*pores;
    rock *= layer*sq(0.23+0.68*pores+0.63*dust)*(1.0-0.51*joint)*(1.0-0.51*split);
    float lightWell = mix(smoothstep(0.33,14.81,p.z),0.83,outside);
    float moist = 1.0-smoothstep(0.16,0.32+0.39*scale,p.y);
    vec3 flake = vec3(grain-0.5,crackle+pores-1.0,scale-0.5);
    vec3 micro = normalize(n+flake*(0.225+0.31*joint+0.29*lip)+vec3(0.0,0.28*joint*sign(f),0.0));
    float rim = pow(1.0-sat(dot(micro,-ray)),4.0);
    vec3 sun = normalize(vec3(0.113,0.19,0.975));
    vec3 opening = normalize(vec3(0.43,2.17,16.4)-p);
    if (outside>0.0) { opening = normalize(mix(opening,vec3(-0.17,0.37,0.91),outside)); }
    float key = sat(dot(micro,opening));
    float axial = sat(dot(micro,sun));
    float jointEdge = 0.208-abs(dot(uv,normalize(vec2(n.z,-n.x)+vec2(0.001))));
    float crease = smoothstep(0.005,0.093,min(cap,jointEdge));
    float ao = mix(0.49,1.0,crease);
    if (abs(n.y)>0.5) { ao = 0.59+0.41*smoothstep(0.005,0.273,edge); }
    vec3 sky = vec3(0.313,0.482,0.631)*(0.66+0.34*sat(0.57+micro.y*0.65));
    vec3 direct = vec3(1.26,0.84,0.422)*(0.38+0.72*sunlight)*(0.131+1.63*lightWell);
    vec3 col = rock*(sky+direct*(0.73*key+0.63*axial+0.19*lip))*ao;
    float glint = pow(sat(dot(reflect(ray,micro),opening)),21.0);
    float waterBounce = sin(p.x*6.7+12.1*p.y+4.6*scale+2.0*t);
    float caustic = sq(sat(0.41+0.39*waterBounce+0.61*grain));
    col += vec3(0.006,0.022,0.026)*caustic*sat(1.9-p.y);
    col *= 1.0-0.52*moist;
    col += direct*(glint*(0.092+0.72*moist)+rim*(0.079+0.17*moist)+0.33*lip*key)*layer;
    col += vec3(0.054,0.086,0.098)*moist*rim;
    float barnacle = smoothstep(0.68,0.91,0.51*pores+0.49*crackle)*moist;
    col += vec3(0.29,0.24,0.18)*barnacle;
    float glitter = sq(sat((grain-0.43)*2.27))*sq(sat((crackle-0.29)*1.79));
    vec3 rimLight = normalize(vec3(-0.074*p.x,0.17,0.978));
    float back = sat(dot(micro,rimLight)+0.17);
    float crust = min(1.0,1.42*lip+glitter*(1.27-1.09*outside)+0.19);
    col += vec3(0.74,0.49,0.28)*sq(back)*crust*(0.48+0.52*lightWell)*ao;
    // Gather warm light through the actual mouth. The fractional
    // clearance at the roof and terrace edges softens the penumbra.
    vec3 toward = normalize(vec3(-1.52,3.38,16.8)-p);
    if (outside>0.0) { toward = normalize(mix(toward,vec3(-0.21,0.41,0.89),outside)); }
    float sunVis = 1.0;
    for (int i = 0; i<12; i++) {
        float d = 0.48+float(i)*1.18;
        vec3 probe = p+toward*d;
        if (probe.z>=15.76+6.0*viewShift || sunVis<0.001) { break; }
        vec2 other = tileId(shear(probe));
        vec4 zone = prism(other);
        float gap = min(probe.y-zone.x,zone.y-probe.y);
        if (moved) { gap = max(gap,probe.y-crest(other,zone)); }
        sunVis = min(sunVis,smoothstep(-0.27,0.18+0.065*d,gap));
    }
    float caul = pow(sat(dot(reflect(ray,micro),toward)),36.0);
    float received = sat(dot(micro,toward));
    float slant = 0.54+0.81*smoothstep(-1.9,2.41,p.x);
    vec3 light = vec3(1.53,0.97,0.458)*sunVis*slant*(0.52+sunlight*0.79);
    col += light*(rock*received*2.16+lip*0.21*received+caul*(0.18+0.87*moist));
    col += vec3(0.019,0.027,0.031)*sq(sat(0.64+micro.y))*sat(1.18-p.y)*layer;
    float spray = smoothstep(0.31,0.83,crackle*0.69+pores*0.46-0.086*scale);
    float runup = 0.34+0.071*sin(3.0*t+pos.x*1.73+pos.z*TAU*4.0/PERIOD_Z)+0.12*grain;
    float foam = (1.0-smoothstep(-0.015,runup,p.y))*sq(spray)*swell;
    col = mix(col,vec3(0.78,0.83,0.796),0.58*foam);
    col *= 0.56+0.81*dust+0.22*crackle;
    if (outside>0.0) {
        // Sea grass holds on to the tops, out of reach of the spray.
        float turf = smoothstep(0.55,0.93,n.y)*smoothstep(2.6,5.8,p.y+1.7*(scale-0.5)+0.9*(crackle-0.5))*smoothstep(0.02,0.11,edge);
        vec3 grass = mix(vec3(0.041,0.052,0.021),vec3(0.213,0.187,0.071),0.61*grain+0.39*scale)*(0.51+0.67*pores);
        col = mix(col,grass*(sky*1.1+direct*(0.21+0.47*sat(dot(micro,toward)))*mix(0.35,1.0,sunVis)),0.87*turf*outside);
    }
    return col;
}

vec3 sea(vec2 p) {
    vec2 at = p;
    vec2 flip = vec2(1.0);
    if (moved && (abs(p.x)>6.6 || abs(p.y-8.0)>9.9)) {
        // Outside its bounds the map runs on in mirrored tiles.
        vec2 u = p+vec2(6.6,1.9);
        vec2 extent = vec2(13.2,19.8);
        vec2 w = vec2(wrapMod(u.x,2.0*extent.x),wrapMod(u.y,2.0*extent.y));
        flip = vec2(1.0)-2.0*step(extent,w);
        at = mix(w,2.0*extent-w,step(extent,w))-vec2(6.6,1.9);
    }
    vec2 q = clamp(at*48.0+vec2(319.5,95.5),vec2(0.0),vec2(638.999,958.999));
    vec2 f = fract(q);
    ivec2 i = ivec2(q);
    vec3 h = mix(mix(texelFetch(seaTex,i,0).xyz,texelFetch(seaTex,i+ivec2(1,0),0).xyz,f.x),
               mix(texelFetch(seaTex,i+ivec2(0,1),0).xyz,texelFetch(seaTex,i+ivec2(1),0).xyz,f.x),f.y);
    return vec3(h.x,h.yz*flip);
}
float waterDepth(vec3 eye, vec3 ray) {
    float miss = 48.0;
    float dip = -ray.y;
    if (moved) {
        // Beyond the traced swell the ocean is a plane.
        miss = 9000.0;
        if (dip>0.0) { miss = max(0.0,eye.y)/dip; }
        if (eye.y<0.224) { dip = max(0.0001,abs(ray.y)); }
    }
    if (dip<=0.021 && (!moved || eye.y>=0.224)) { return miss; }
    float a = (eye.y-0.224)/dip;
    float b = min(16.42,(eye.y+0.224)/dip);
    float edge = (6.45-sign(ray.x)*eye.x)/max(0.0001,abs(ray.x));
    b = min(b,edge-0.00001);
    if (moved) {
        a = max(0.0,a);
        // In the cave the rock closes in before the swell ends.
        bool inside = abs(eye.x)<6.4 && eye.z<14.0 && eye.y<7.0;
        if (!inside) { b = min(16.42,(eye.y+0.224)/max(0.0001,-ray.y)); }
        if (ray.y>=0.0) { b = min(16.42,(0.224-eye.y)/max(0.0001,ray.y)); }
    }
    if (a>=b) { return miss; }
    float d = a;
    float advance = 1.0/(0.791+abs(ray.y));
    for (int j = 0; j<260; j++) {
        vec3 p = eye+ray*d;
        if (d>b || (abs(p.x)>6.45 && (!moved || abs(eye.x)<6.4))) { break; }
        float h = p.y-sea(p.xz).x;
        if (h<0.0) {
            for (int i = 0; i<6; i++) {
                float mid = 0.5*(a+d);
                vec3 q = eye+mid*ray;
                if (q.y>sea(q.xz).x) { a = mid; } else { d = mid; }
            }
            return d;
        }
        a = d;
        if (d>=b) { break; }
        d = min(b,d+max(0.0024,h*advance));
    }
    return miss;
}
float littoral(vec2 id) {
    vec4 cell = prism(id);
    float shore = smoothstep(-0.48,0.23,cell.x);
    // Outside, surf breaks only on the columns that reach the water.
    if (moved) { shore = mix(shore,1.0,mouthTide(id))*smoothstep(-1.3,0.1,crest(id,cell)); }
    return shore;
}
vec3 water(vec3 p, vec3 ray, float t) {
    vec3 wave = sea(p.xz);
    vec2 v = p.xz+vec2(0.051*sin(t),0.14*cos(t));
    float r = noise2(v*vec2(11.7,22.33));
    float m = noise2(v*vec2(31.1,46.5)+vec2(r));
    float grain = noise2(v*vec2(58.7,77.1)+vec2(1.27*m));
    vec3 n = normalize(vec3(-wave.y+0.082*(m-0.5),1.0,-wave.z+0.065*(grain-0.5)+0.061*(r-0.5)));
    vec3 bounce = reflect(ray,n);
    bounce.y = max(0.014,bounce.y);
    bounce = normalize(bounce);
    vec3 reflected = sampleSky(bounce).rgb;
    vec3 start = p+vec3(0.0,0.008,0.0);
    vec4 hit = cave(start,bounce,24.0);
    if (hit.w<24.0) {
        vec3 q = start+bounce*hit.w;
        reflected = basalt(q,hit.xyz,bounce,hit.w,t,true);
        float haze = smoothstep(2.93,17.0,hit.w)*mist;
        reflected += vec3(0.173,0.115,0.065)*haze;
    }
    float fres = 0.153+0.64*pow(1.0-sat(-dot(ray,n)),3.67);
    float crest = smoothstep(-0.12,0.14,wave.x);
    float sun = pow(sat(dot(bounce,normalize(vec3(0.048,0.238,0.971)))),193.0);
    float mouth = smoothstep(3.0,15.8,p.z);
    vec3 emerald = vec3(0.004,0.057,0.061)*(0.39+0.82*crest+1.16*mouth);
    vec3 col = mix(emerald,reflected,fres);
    col += vec3(2.86,2.03,1.06)*sun*sunlight*(0.21+0.79*step(23.9,hit.w));
    vec2 q = shear(p);
    vec2 id = tileId(q);
    vec2 u = q-id*vec2(0.5*HEX,ROW);
    float dx = sign(u.x);
    float dz = sign(u.y);
    float wall = littoral(id+vec2(2.0*dx,0.0))*(1.0-smoothstep(0.046,0.39,0.36-abs(u.x)));
    float stepY = 0.36-0.5*abs(u.x)-0.866*abs(u.y);
    wall = max(wall,littoral(id+vec2(dx,dz))*(1.0-smoothstep(0.012,0.34,stepY)));
    float foam = smoothstep(0.43,0.86,0.31*r+0.34*grain+0.29*m+0.28*crest);
    float lace = sat(0.69*wall+0.58*littoral(id));
    if (moved) {
        // Seen from above, foam runs over the joints without a seam.
        float own = mix(littoral(id),littoral(id+vec2(2.0*dx,0.0)),0.5-0.5*smoothstep(0.0,0.23,0.36-abs(u.x)));
        own = mix(own,littoral(id+vec2(dx,dz)),0.5-0.5*smoothstep(0.0,0.23,stepY));
        lace = mix(lace,sat(1.13*own),viewShift);
    }
    float ripple = pow(sat(dot(bounce,normalize(vec3(0.07,0.52,1.0)))),26.0);
    float scatter = smoothstep(0.34,0.76,r*0.48+0.39*m+0.29*grain);
    col += vec3(0.237,0.243,0.23)*ripple*scatter*scatter;
    col += vec3(0.54,0.41,0.29)*smoothstep(8.5,17.3,p.z)*(0.32+0.68*r);
    return mix(col,vec3(0.48,0.56,0.571)*(0.34+0.66*grain),lace*foam*(0.52+0.48*swell));
}
vec3 beyond(vec3 eye, vec3 ray, float t) {
    vec3 col = sampleSky(ray).rgb;
    // Let the cached surf carry the waterline. Filter ground-plane
    // frequencies by the vertical projection of a pixel on the ocean.
    float dip = -ray.y;
    if (dip>0.005) {
        float d = eye.y/dip;
        vec2 xz = eye.xz+ray.xz*d;
        float dz = d/(0.827*dip*min(resolution.y,resolution.x*1.24));
        float band = smoothstep(0.005,0.036,dip);
        vec2 wind = vec2(cos(t),sin(t));
        float swellLine = noise2(xz*vec2(0.73,1.18)+wind*0.37)-0.5;
        float a = noise2(xz*vec2(1.83,7.89)+wind*vec2(0.39,0.65))-0.5;
        float b = noise2(xz*vec2(4.41,17.3)+wind.yx*vec2(0.65,0.61))-0.5;
        float ripple = 0.51*swellLine*inversesqrt(1.0+sq(1.13*dz));
        ripple += 0.79*a*inversesqrt(1.0+sq(4.89*dz));
        ripple += 0.57*b*inversesqrt(1.0+sq(9.17*dz));
        vec3 normal = normalize(vec3(0.087*band*ripple,1.0,-0.336*swell*ripple));
        vec3 bounce = reflect(ray,normal);
        bounce.y = max(0.0,bounce.y);
        bounce = normalize(bounce);
        float sun = pow(sat(dot(bounce,normalize(vec3(0.047,0.238,0.971)))),128.0);
        float fresnel = 0.153+0.64*pow(1.0-sat(-dot(ray,normal)),3.67);
        vec3 body = vec3(0.008,0.113,0.124)*(1.0+0.47*swellLine*band);
        vec3 distant = mix(body,sampleSky(bounce).rgb,fresnel);
        distant *= 0.83+0.59*ripple;
        distant += vec3(1.53,1.11,0.61)*sun*sunlight;
        distant += vec3(0.421,0.336,0.238)*(0.39+0.61*band);
        col = mix(col,distant,band);
    }
    col += vec3(0.264,0.185,0.108)*exp(-abs(ray.y)*95.0)*mist;
    return col;
}

vec3 fog(vec3 eye, vec3 ray, vec3 color, float depth, float t) {
    vec3 sun = normalize(vec3(0.11,0.212,0.963));
    float hot = pow(sat(dot(ray,sun)),21.0);
    float dist = max(0.0,min(16.3,depth)-2.97);
    float opacity = 1.0-exp(-dist*(0.009+0.021*mist));
    vec3 scatter = vec3(0.17,0.127,0.085)+vec3(0.66,0.49,0.28)*hot*(0.49+sunlight*0.51);
    float beams = 0.0;
    for (int i = 0; i<7; i++) {
        float d = (6.3+1.33*float(i)-eye.z)/ray.z;
        if (d>=depth && !moved) { break; }
        vec3 p = eye+ray*d;
        float clear = 1.0;
        if (moved) {
            // The beams stand in the cave. A turned view may miss them.
            if (d<=0.0 || d>=depth) { continue; }
            clear = mix(1.0,(1.0-smoothstep(3.1,4.9,abs(p.x)))*(1.0-smoothstep(5.1,6.7,p.y))*smoothstep(0.07,0.31,abs(ray.z)),viewShift);
        }
        vec2 uv = p.xy+(15.6-p.z)*vec2(-0.072,0.265);
        float offset = uv.x-1.08+0.68*uv.y;
        float fine = noise2(vec2(offset*7.51,uv.y*2.79)+vec2(0.06*sin(t)));
        float beam = exp(-sq(2.53*offset))+0.41*exp(-sq(6.9*(offset+0.48)));
        beams += clear*fine*beam*smoothstep(0.0,0.44,depth-d)*smoothstep(0.1,0.92,p.y);
    }
    return mix(color,scatter,opacity)+vec3(0.36,0.237,0.115)*beams*mist*sunlight;
}

// An eye under the water or in the rock.
bool sunk(vec3 eye) {
    if (eye.y<sea(eye.xz).x) { return true; }
    vec2 u = shear(eye);
    vec2 id = tileId(u);
    vec4 cell = prism(id);
    float y = eye.y-dot(u-id*vec2(0.5*HEX,ROW),(cell.zw-vec2(0.5))*0.48);
    return !(y>cell.x && y<cell.y) && y<crest(id,cell);
}

vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    driftZ = glide();
    float t = TAU*fract(time);
    vec3 eye = station();
    vec3 ray = gaze(uv);
    if (moved && sunk(eye)) { return vec4(0.007,0.010,0.012,0.0); }
    float waterT = waterDepth(eye,ray);
    vec4 hit = cave(eye,ray,waterT);
    float s = sight(eye.y);
    vec3 col = vec3(0.0);
    if (hit.w<waterT) {
        vec3 p = eye+ray*hit.w;
        col = basalt(p,hit.xyz,ray,hit.w,t,false);
    } else if (waterT<16.42 || (moved && waterT<23.0*s)) {
        // Around the island the swell and the surf are drawn as in the cave.
        float near = 12.6;
        float far = 16.42;
        if (moved) {
            float open = viewShift*smoothstep(15.0,17.0,max(eye.z,max(3.0*abs(eye.x)-14.0,2.6*eye.y)));
            near = mix(12.6,13.1*s,open);
            far = mix(16.42,23.0*s,open);
        }
        if (waterT<far) { col = water(eye+ray*waterT,ray,t); }
        if (waterT>near) { col = mix(col,beyond(eye,ray,t),smoothstep(near,far,waterT)); }
    } else {
        col = beyond(eye,ray,t);
    }
    return vec4(fog(eye,ray,col,hit.w,t),min(hit.w,60000.0));
}

void main() { fragColor = draw(v_texCoord); }
