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
uniform float flight;
uniform float wingbeat;
uniform float silkTint;
uniform float lanterns;
uniform float mist;
uniform float ripples;
uniform float motes;
uniform float focus;
uniform sampler2D bedTex;
uniform sampler2D fieldTex;
uniform sampler2D soilTex;
uniform sampler2D groveTex;
uniform sampler2D shineTex;
uniform sampler2D peakTex;
in vec2 v_texCoord;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float polarity(float x) { return 2.0*step(0.0,x)-1.0; }

float phase() { return 6.28318530718*fract(time); }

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

float mothView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.27,max(0.058*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float a = phase();
    return vec3(0.179*(travel-0.5)+0.041*sin(2.0*a),0.304+0.091*(altitude-0.5)+0.018*sin(a*3.0),0.413*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    vec3 rawEye = eye;
    if (abs(eye.x)>1.27) {
        float beyond = abs(eye.x)-1.27;
        eye.x = sign(eye.x)*(1.27+2.73*beyond/(2.73+beyond));
    }
    if (eye.z< -2.0) { eye.z = -2.0-3.0*(-eye.z-2.0)/(1.0-eye.z); }
    if (eye.z>6.0) { eye.z = 6.0+4.0*(eye.z-6.0)/(eye.z-2.0); }
    if (eye.y>3.61) { eye.y = 3.61+2.39*(eye.y-3.61)/(eye.y-1.22); }
    float distanceZ = max(eye.z,-eye.z-1.3125);
    float line = abs(eye.x)+0.409*smoothstep(1.21,5.97,distanceZ);
    float crown = smoothstep(0.39,1.19,line)*smoothstep(0.21,1.19,distanceZ);
    float slope = 0.481*max(0.0,line-0.359)+0.477*max(0.0,line-1.27);
    float floorY = 0.161+slope+0.711*crown+0.79*smoothstep(1.73,3.87,line)*smoothstep(2.01,6.19,distanceZ);
    float t = phase();
    float frame = smoothstep(0.59,1.56,resolution.x/resolution.y);
    float mothZ = 2.119+0.111*sin(t)+0.081*cos(2.0*t);
    float mothX = (-0.377+0.791*(flight-0.51))*(0.21+0.79*frame);
    float mothY = 0.251-0.231*approach+(0.391+0.063*frame)*mothZ+0.047*sin(2.0*t+0.011)+0.021*cos(t*7.0)+0.11*sin(t);
    float clearance = length(eye.xz-vec2(mothX,mothZ));
    floorY = max(floorY,(mothY+0.247)*(1.0-smoothstep(0.189,0.519,clearance)));
    if (eye.y<floorY+0.07) { eye.y = floorY+0.0049/(floorY+0.14-eye.y); }
    return mix(rawEye,eye,mothView());
}
vec3 viewRay(vec2 uv) {
    float t = phase();
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.33);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.014*sin(t));
    vec2 yz = turn(vec2(p.y,1.011),-0.231+0.023*(altitude-0.5));
    vec2 xz = turn(vec2(p.x,yz.y),0.051*(travel-0.5)-0.017*sin(t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float fourth(float a) { return sq(sq(a)); }
float repeatAt(float v) { return abs(fract(v+0.5)-0.5); }
vec4 orb(vec3 eye, vec3 rd, vec3 p, vec3 rad) {
    vec3 o = (eye-p)/rad;
    vec3 r = rd/rad;
    float a = dot(r,r);
    float b = -dot(o,r)/a;
    vec3 u = o+b*r;
    float disc = 1.0-dot(u,u);
    if (b < 0.0 || disc <= 0.0) { return vec4(0.0,0.0,0.0,120.0); }
    float h = sqrt(disc/a);
    return vec4(normalize((u-r*h)/rad),b-h);
}
vec3 nearest(vec3 eye, vec3 rd, vec3 root, vec3 tip) {
    vec3 axis = tip-root;
    vec3 side = axis-rd*dot(rd,axis);
    float u = sat(dot(eye-root,side)/max(0.00000001,dot(side,side)));
    vec3 t = mix(root,tip,u)-eye;
    float d = dot(t,rd);
    return vec3(length(t-d*rd),u,d);
}

vec2 lattice(vec2 p) {
    return p/0.0546875+vec2(384.0,12.0);
}

// Continue the stream through the near edge of the soil atlas. The
// upstream reach turns through half a turn, like the fern and fungus
// colonies. Fold the outlying forest along whole tile boundaries.
vec2 soilPoint(vec2 pixel) {
    vec2 width = vec2(1504.0,1520.0);
    vec2 s = pixel-vec2(8.0,0.0);
    s -= width*floor(s/width);
    return vec2(760.0)-abs(s-0.5*width);
}
float woodland(vec2 pixel) {
    return max(abs(pixel.x-384.0),abs(pixel.y)-374.0);
}
float soilCorner(vec2 pixel) {
    vec2 at = soilPoint(pixel);
    float u = at.x;
    if (pixel.y<0.0) { u = 768.0-u; }
    float h = texelFetch(soilTex,ivec2(u,at.y),0).x;
    if (pixel.y<0.0 && pixel.y> -12.0) {
        float other = texelFetch(soilTex,ivec2(at),0).x;
        float join = smoothstep(0.0,12.0,-pixel.y);
        h = mix(other,h,join)-0.079*join*(1.0-join);
    }
    float edge = woodland(pixel);
    if (edge>340.0) {
        h += 0.83*smoothstep(340.0,487.0,edge)*noise2(pixel*0.01713);
    }
    return h;
}
float soilCeiling(vec2 tile) {
    vec2 center = tile*8.0+vec2(4.0);
    vec2 at = floor(soilPoint(center)*0.125);
    float u = at.x;
    if (tile.y<0.0) { u = 95.0-u; }
    float h = texelFetch(peakTex,ivec2(u,at.y),0).x;
    if (tile.y<0.0 && tile.y>= -2.0) {
        h = max(h,texelFetch(peakTex,ivec2(at),0).x);
    }
    return h+0.83*smoothstep(340.0,487.0,woodland(center)+4.0);
}
float bank(vec2 p) {
    vec2 q = lattice(p);
    vec2 i = floor(q);
    vec2 f = fract(q);
    float a = mix(soilCorner(i),soilCorner(i+vec2(1.0,0.0)),f.x);
    float b = mix(soilCorner(i+vec2(0.0,1.0)),soilCorner(i+vec2(1.0)),f.x);
    return mix(a,b,f.y);
}
vec4 forest(vec2 uv) {
    ivec2 hi = ivec2(textureSize(groveTex,0))-ivec2(1);
    vec2 p = clamp(uv,vec2(0.0),vec2(1.0))*(vec2(hi)+vec2(1.0))-vec2(0.5);
    ivec2 i = ivec2(floor(p));
    ivec2 j = min(i+ivec2(1),hi);
    i = max(i,ivec2(0));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(groveTex,i,0),texelFetch(groveTex,ivec2(j.x,i.y),0),f.x);
    vec4 b = mix(texelFetch(groveTex,ivec2(i.x,j.y),0),texelFetch(groveTex,j,0),f.x);
    return mix(a,b,f.y);
}
// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
float hill(vec3 eye, vec3 ray, float limit) {
    vec2 origin = lattice(eye.xz);
    vec2 velocity = ray.xz/0.0546875;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    float away = mothView();
    float span = min(28.0+19.0*away,limit);
    float a = 0.0;
    float checkTo = 0.0;
    for (int k = 0; k<448; k++) {
        if (k>=256 && away<=0.0) { break; }
        if (a>=span) { break; }
        float h = eye.y+ray.y*a;
        if (ray.y>=0.0 && h>4.0) { break; }
        vec2 g = origin+velocity*(a+0.000015);
        // Bias only across grid boundaries in the direction of travel.
        // Grazing rays otherwise risk revisiting a negative-index cell.
        if (away>0.0) { g += 0.00031*(dir-vec2(0.5)); }
        if (a>=checkTo-0.000001) {
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-origin)*inv;
            checkTo = min(span,min(boundary.x,boundary.y));
            float ceiling = soilCeiling(tile);
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-origin)*inv;
        float b = min(span,min(next.x,next.y));
        float h00 = soilCorner(cell);
        float h10 = soilCorner(cell+vec2(1.0,0.0));
        float h01 = soilCorner(cell+vec2(0.0,1.0));
        float h11 = soilCorner(cell+vec2(1.0));
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            vec2 uv = origin+velocity*a-cell;
            vec2 sl = vec2(h10-h00,h01-h00);
            float twist = h00-h10-h01+h11;
            float c = h-h00-dot(uv,sl)-twist*uv.x*uv.y;
            if (c<=0.0) { return a; }
            float m = ray.y-dot(velocity,sl)-twist*dot(uv,velocity.yx);
            float q = -twist*velocity.x*velocity.y;
            float disc = m*m-4.0*q*c;
            if (disc>=0.0) {
                float denom = sqrt(disc)-m;
                if (denom>0.0000001) {
                    float root = a+2.0*c/denom;
                    if (root<=b) { return root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    return 112.0;
}
vec3 peat(vec3 p, vec3 rd, float depth) {
    vec2 uv = p.xz;
    float grain = noise2(uv*261.0);
    float flock = fbm(uv*23.11);
    float wet = 1.0-smoothstep(0.001,0.169,p.y+0.031*flock);
    float stone = smoothstep(0.521,0.723,noise2(uv*5.97)-flock*0.13+wet*0.176);
    vec2 e = vec2(0.008,0.0);
    vec3 n = normalize(vec3(bank(uv-e.xy)-bank(uv+e.xy),0.016,bank(uv-e.yx)-bank(uv+e.yx)));
    vec3 normal = normalize(n+vec3(0.711*(flock-0.51),0.11*(grain-0.5),0.52*(grain-0.5)));
    vec3 reflected = reflect(rd,normal);
    vec3 src = normalize(vec3(0.24,0.61,0.981));
    float rim = fourth(1.0-sat(-dot(rd,normal)));
    float light = sat(0.31+0.91*dot(src,normal));
    vec3 green = mix(vec3(0.009,0.033,0.005),vec3(0.283,0.593,0.049),sq(flock));
    vec3 rock = vec3(0.031,0.036,0.034)*(0.27+0.76*grain);
    vec3 base = mix(green,rock,stone);
    base *= (0.14+1.97*grain)*(0.26+1.47*sq(flock));
    float amber = exp(-2.36*abs(abs(p.x)-1.071))*(0.71+0.29*cos(3.41*p.z));
    vec3 gold = vec3(3.17,1.083,0.063)*(0.24+lanterns)*amber;
    gold *= 0.49+1.87*smoothstep(0.023,0.31,p.y);
    float dew = smoothstep(0.681,0.83,grain);
    float glow = sq(1.0-stone)*sat(0.41+1.19*flock)*pow(sat(dot(reflected,src)),7.0);
    gold += vec3(0.49,0.43,0.147)*dew*glow;
    float spec = pow(sat(dot(reflected,src)),43.0);
    float flint = pow(sat(dot(reflected,normalize(vec3(-polarity(p.x),0.631,0.479)))),37.0);
    vec3 outCol = base*(vec3(0.067,0.231,0.141)+gold*(0.23+sq(light))+vec3(0.537,0.899,0.329)*sq(light));
    outCol += (0.026+wet+0.101*stone)*(vec3(0.177,0.611,0.979)*spec+gold*flint)*(0.491+grain*1.36);
    outCol += vec3(0.433,0.593,0.319)*glow*(0.17+1.49*dew);
    outCol += rim*vec3(0.099,0.191,0.049)*(0.11+0.37*light);
    return mix(outCol,vec3(0.026,0.147,0.167),smoothstep(2.19,23.0,depth)*(0.31+mist));
}

vec4 farBank(vec4 item) {
    return vec4(-item.x,item.y,-item.z-1.3125,item.w);
}

// Intersect a round stem and both caps. Use the last positive surface
// when the camera or reflection plane begins inside the stem.
vec2 stalkHit(vec3 a, vec3 b, vec3 rd, float radius, float cut) {
    vec3 v = b-a;
    float len = max(length(v),0.000001);
    vec3 up = v/len;
    float rise = dot(up,rd);
    float root = dot(up,a);
    vec3 d = rd-up*rise;
    vec3 off = a-up*root;
    vec2 first = vec2(200.0,0.0);
    vec2 last = vec2(-200.0,0.0);
    for (int j = 0; j<3; j++) {
        vec3 dir = rd;
        vec3 rel = a;
        if (j==1) { rel = b; }
        if (j==2) { dir = d; rel = off; }
        float scale = dot(dir,dir);
        if (scale<0.00000001) { continue; }
        float mid = dot(dir,rel)/scale;
        vec3 delta = rel-dir*mid;
        float h = radius*radius-dot(delta,delta);
        if (h<0.0) { continue; }
        float chord = sqrt(h/scale);
        float nearT = mid-chord;
        float farT = mid+chord;
        float u = float(j);
        float w = u;
        if (j==2) { u = (nearT*rise-root)/len; w = (farT*rise-root)/len; }
        if (u>=0.0 && u<=1.0 && nearT<first.x) { first = vec2(nearT,u); }
        if (w>=0.0 && w<=1.0 && farT>last.x) { last = vec2(farT,w); }
    }
    if (last.x<=cut) { return vec2(200.0,0.0); }
    if (first.x<=cut) { return last; }
    return first;
}

vec3 honeyCap(float kind, vec3 st, vec3 normal, vec3 axis, vec3 rd, vec3 src, float id, float pulse) {
    float spec = pow(sat(dot(reflect(rd, normal), src)), 56.0);
    float rim = fourth(1.0 - sat(-dot(rd, normal)));
    vec3 amberGlow = vec3(1.719, 0.531, 0.039) * pulse;
    if (kind == 0.0) {
        // Slender luminous cream-gold translucent mushroom stem glowing brightest just under the gills
        float striae = noise2(vec2(19.0*sin(st.x),4.5*st.y+17.0*cos(st.x)));
        float subGlow = 0.057 + 0.873 * pow(sat(st.y), 1.65);
        vec3 stemCol = mix(vec3(0.153, 0.051, 0.009), vec3(1.391, 0.679, 0.167) * pulse, subGlow);
        stemCol *= (0.56 + 0.64 * striae) * (0.64 + 0.59 * sat(0.35 + dot(normal, src)));
        stemCol += vec3(0.413, 0.217, 0.057) * rim;
        return stemCol;
    }
    vec3 acrossRef = vec3(0.0, 0.0, 1.0);
    if (abs(axis.z) > 0.95) { acrossRef = vec3(1.0, 0.0, 0.0); }
    vec3 across = normalize(cross(axis, acrossRef));
    float theta = atan(dot(st, cross(axis, across)), dot(st, across) + 0.00001);
    float r = length(st - dot(st, axis) * axis);
    float gills = 0.5 + 0.5 * sin(theta * floor(38.0 + 22.0 * id) + 0.38 * sin(5.5 * r));
    vec2 disk = vec2(dot(st,across),dot(st,cross(axis,across)));
    float skin = fbm(disk*31.71);
    if (kind > 1.5) {
        // Incandescent backlit radial gills glowing molten cream-gold at the stipe center
        vec3 gillCol = amberGlow * (0.119 + 2.417 * fourth(gills) + 0.161 * skin) * (1.16 - 0.44 * r);
        gillCol += vec3(3.31, 1.37, 0.237) * pulse * exp(-5.6 * r * r);
        gillCol += vec3(1.01, 0.411, 0.046) * pulse * smoothstep(0.92, 1.0, r);
        return gillCol;
    }
    // Wet glossy chestnut-amber cap crown with bright translucent honey rim & crystal moonlit dewdrop sheen
    vec3 capCrown = vec3(0.297, 0.081, 0.007) * (0.55 + 0.65 * skin);
    vec3 capRimGlow = vec3(0.717, 0.197, 0.013) * pulse;
    vec3 capCol = mix(capCrown, capRimGlow, smoothstep(0.69, 0.993, fourth(r)) * 0.67);
    capCol *= 0.81 + 0.27 * gills;
    // Crisp wet lacquer moonlit cyan-white specular highlights & edge dewdrops
    vec2 condensation = disk*27.31;
    vec2 bead = fract(condensation)-vec2(0.5);
    float dewBead = exp(-19.0*dot(bead,bead))*smoothstep(0.739,0.973,hashCell(ivec2(floor(condensation))))*smoothstep(0.93,0.991,r);
    vec3 reflected = reflect(rd,normal);
    float lacquer = exp(-sq((reflected.y-0.391)*4.77))*sq(sat(reflected.x*0.57+0.63));
    capCol += vec3(0.361,0.739,0.847)*lacquer*(0.47+0.711*skin);
    capCol *= 0.831+0.331*skin;
    capCol += vec3(0.68, 1.38, 1.85) * (0.35 + 1.45 * sq(skin)) * (spec * 1.93 + rim * 0.14);
    capCol += vec3(2.95, 2.55, 1.65) * dewBead * (0.5 + 1.2 * rim);
    capCol += amberGlow * 0.691 * smoothstep(0.987, 1.0, r);
    return capCol;
}

vec4 toadstools(vec3 eye, vec3 rd, vec4 bg, int reflected, float t) {
    ivec2 tile = clamp(ivec2(floor(32.0*rd.xy/max(0.00001,rd.z)))+ivec2(48,24),ivec2(0),ivec2(95,79));
    bool moving = rigChanged();
    float amount = 0.0;
    int face = 0;
    int count = 8;
    float clipT = 0.0;
    if (moving) {
        amount = mothView();
        clipT = 0.00001;
        if (reflected==1) { clipT = -eye.y/max(0.0001,rd.y); }
        count = 16;
        vec3 facing = rd;
        vec3 mag = abs(rd);
        if (mag.x>mag.z && mag.x>=mag.y) {
            facing = rd.zyx;
            face = 2;
        } else if (mag.y>mag.z) {
            facing = rd.xzy;
            face = 4;
        }
        if (facing.z<0.0) { face++; }
        vec2 size = vec2(24.0,26.0);
        vec2 uv = (0.5*facing.xy/abs(facing.z)+vec2(0.5))*size;
        tile = ivec2(clamp(floor(uv),vec2(0.0),size-vec2(1.0)));
    }
    tile.y += 80*reflected;
    vec4 hit = bg;
    float halo = 0.0;
    float glow = 0.411+1.361*lanterns;
    float kind = -1.0;
    vec3 normal = vec3(0.0);
    vec3 axis = normal;
    vec3 st = normal;
    float id = 0.0;
    for (int layer = 0; layer<count; layer++) {
        int g = layer%8;
        bool rear = layer>=8;
        if (!moving && reflected==1 && g>=5) { break; }
        if (rear && (g==4 || (eye.z>= -1.3125 && rd.z>=0.0))) { continue; }
        if (!rear && eye.z<=0.0 && rd.z<=0.0) { continue; }
        int panel = face+6*(layer/8);
        ivec2 cell = tile+ivec2(24*(panel%4),26*(panel/4));
        vec4 bins = texelFetch(fieldTex,cell+ivec2(96*g,0),0);
        if (dot(bins,vec4(1.0))<0.5) { continue; }
        for (int c = 0; c < 4; c++) {
            uint bits = uint(bins[c]);
            for (int j = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                uint first = bits & (~bits+1u);
                bits = bits & (bits-1u);
                int i = g*96+c*24+int(floatBitsToUint(float(first))>>23u)-127;
                vec4 stem = texelFetch(bedTex,ivec2(0,i),0);
                vec4 head = texelFetch(bedTex,ivec2(1,i),0);
                if (rear) { stem = farBank(stem); head = farBank(head); }
                float r = stem.w;
                if (moving) {
                    vec2 along = vec2(dot(stem.xyz-eye,rd),dot(head.xyz-eye,rd));
                    if (max(along.x,along.y)+1.531*r<=clipT || min(along.x,along.y)-1.531*r>=bg.a) { continue; }
                }
                vec3 up = normalize(head.xyz-stem.xyz);
                vec3 foot = nearest(eye,rd,stem.xyz,head.xyz);
                if (i>=480) {
                    if (moving && amount>0.001) {
                        // Leaflets are tapered in every direction, even
                        // when the view is parallel to the midrib.
                        if (foot.x>r) { continue; }
                        vec3 origin = 0.5*(stem.xyz+head.xyz)-eye;
                        float len = length(head.xyz-stem.xyz);
                        float aspect = r/(0.5*len+0.11*r);
                        float mid = dot(origin,rd);
                        vec3 q = rd*mid-origin;
                        vec3 d0 = rd+up*((aspect-1.0)*dot(up,rd));
                        vec3 q0 = q+up*((aspect-1.0)*dot(up,q));
                        float a = dot(d0,d0);
                        float b = dot(q0,d0);
                        float h = b*b-a*(dot(q0,q0)-r*r);
                        if (h<0.0) { continue; }
                        float d = mid+(-b-sqrt(h))/a;
                        if (d<=clipT) { d = mid+(-b+sqrt(h))/a; }
                        if (d<=clipT || d>=hit.a) { continue; }
                        vec3 w = rd*(d-mid)+q;
                        float u = dot(w,up);
                        normal = normalize(w+up*((aspect*aspect-1.0)*u));
                        st = vec3(sat(foot.x/r),sat(0.5+u/len),float(i));
                        id = head.w;
                        hit.a = d;
                        kind = 7.0;
                        continue;
                    }
                    if (foot.x>r || foot.z-r>hit.a) { continue; }
                    float width = r*(0.11+0.89*sqrt(max(0.0,1.0-sq(2.0*foot.y-1.0))));
                    if (foot.x>width) { continue; }
                    float d = foot.z-sqrt(max(0.0,sq(width)-sq(foot.x)));
                    if (d>=hit.a || (moving && d<=clipT)) { continue; }
                    kind = 7.0;
                    normal = normalize(eye+rd*d-mix(stem.xyz,head.xyz,foot.y)+vec3(0.000001));
                    st = vec3(foot.x/width,foot.y,float(i));
                    id = head.w;
                    hit.a = d;
                    continue;
                }
                if (i >= 384) {
                    if (head.w < 0.0) {
                        if (moving && amount>0.001 && foot.x<r) {
                            foot.z = stalkHit(stem.xyz-eye,head.xyz-eye,rd,r,clipT).x;
                        }
                        if (foot.x < r && foot.z < hit.a) {
                            kind = 6.0;
                            hit.a = foot.z;
                            st = foot;
                        }
                        continue;
                    }
                    if (foot.x > 1.19*r) { continue; }
                    vec3 across = normalize(cross(up,vec3(0.027,0.131,1.0)));
                    vec3 face = cross(across,up);
                    float den = dot(face,rd);
                    if (moving && amount>0.001) {
                        // Solve both halves of the folded blade, including
                        // grazing and edge-on rays that miss the flat plane.
                        float len = length(head.xyz-stem.xyz);
                        float mid = dot(stem.xyz-eye,rd);
                        vec3 origin = eye+rd*mid-stem.xyz;
                        float u0 = dot(origin,across)/r;
                        float v0 = dot(origin,up)/len;
                        float h0 = dot(origin,face)/r;
                        float du = dot(rd,across)/r;
                        float dv = dot(rd,up)/len;
                        for (int halfIndex = 0; halfIndex<2; halfIndex++) {
                            float side = 2.0*float(halfIndex)-1.0;
                            float a = 1.916*dv*dv;
                            float b = den/r+0.317*side*du+1.916*dv*(2.0*v0-1.0);
                            float c0 = h0+0.317*side*u0-1.916*v0*(1.0-v0);
                            float disc = b*b-4.0*a*c0;
                            if (disc<0.0) { continue; }
                            float root = -0.5*(b+polarity(b)*sqrt(disc));
                            vec2 roots = vec2(root/max(0.00000001,a),c0*polarity(root)/max(0.00000001,abs(root)));
                            for (int j1 = 0; j1<2; j1++) {
                                float x = roots[j1];
                                float d = mid+x;
                                float u = u0+x*du;
                                float v = v0+x*dv;
                                if (d<=clipT || d>=hit.a || u*side<0.0 || v<=0.0 || v>=1.0) { continue; }
                                float width = pow(max(0.0,sin(3.14159265*v)),0.717)*(0.877+0.093*sin(27.41*v+head.w*8.1));
                                if (abs(u)>width) { continue; }
                                st = vec3(u,v,width-abs(u));
                                normal = normalize(face+0.317*side*across-(1.916*r/len)*(1.0-2.0*v)*up);
                                id = head.w;
                                kind = 5.0;
                                hit.a = d;
                            }
                        }
                        continue;
                    }
                    if (abs(den) < 0.081) { continue; }
                    float d = dot(stem.xyz-eye,face)/den;
                    float len = length(head.xyz-stem.xyz);
                    vec3 rel = eye+rd*d-stem.xyz;
                    float v = dot(rel,up)/len;
                    if (v <= 0.0 || v >= 1.0) { continue; }
                    float u = dot(rel,across)/r;
                    float shape = sin(v*3.14159);
                    d += (0.479*shape-0.317*abs(u))*r/den;
                    rel = eye+rd*d-stem.xyz;
                    v = dot(rel,up)/len;
                    u = dot(rel,across)/r;
                    if (v <= 0.0 || v >= 1.0 || d >= hit.a || (moving && d<=clipT)) { continue; }
                    float width = pow(sin(3.14159265*v),0.717)*(0.877+0.093*sin(27.41*v+head.w*8.1));
                    if (abs(u) > width) { continue; }
                    hit.a = d;
                    kind = 5.0;
                    st = vec3(u,v,width-abs(u));
                    normal = -polarity(den)*normalize(face+0.41*polarity(u)*across-0.473*cos(v*3.14159)*up);
                    id = head.w;
                    continue;
                }
                if (i >= 192) {
                    float size = r;
                    if (i >= 288) { size = 0.00169; }
                    if (foot.x < size) {
                        float d = foot.z-sqrt(max(0.0,size*size-foot.x*foot.x));
                        if (moving) {
                            vec2 found = stalkHit(stem.xyz-eye,head.xyz-eye,rd,size,clipT);
                            d = mix(d,found.x,amount);
                            foot.y = mix(foot.y,found.y,amount);
                        }
                        if (d < hit.a) {
                            normal = normalize(eye+rd*d-mix(stem.xyz,head.xyz,foot.y));
                            st = vec3(foot.x/size,foot.y,float(i));
                            hit.a = d;
                            id = head.w;
                            kind = 3.0;
                        }
                    }
                    if (i >= 288) {
                        vec4 drop = orb(eye,rd,head.xyz,vec3(r));
                        if (moving && (drop.a<=clipT || drop.a>=119.0)) {
                            vec3 rel = head.xyz-eye;
                            float mid = dot(rd,rel);
                            vec3 delta = rd*mid-rel;
                            float h = r*r-dot(delta,delta);
                            if (h>0.0) {
                                float exitT = mid+sqrt(h);
                                drop = vec4((delta+rd*sqrt(h))/r,exitT);
                            }
                        }
                        if (drop.a < hit.a && drop.a < 119.0 && (!moving || drop.a>clipT)) {
                            normal = drop.xyz;
                            st = head.xyz;
                            id = head.w;
                            kind = 4.0;
                            hit.a = drop.a;
                        }
                    }
                    continue;
                }
                // Nearest point on a bowed stipe in the plane normal
                // to this ray. Then intersect the local tapered tube.
                vec3 axis0 = head.xyz-stem.xyz;
                vec3 bow = vec3(0.671*(head.w-0.31)+0.219*sin(float(i)*13.3),0.0,0.19*cos(float(i)*7.13))*r;
                if (rear) { bow = -bow; }
                if (foot.x<0.911*r && moving && amount>0.001) {
                    vec3 start = stem.xyz-eye;
                    for (int m = 0; m<8; m++) {
                        float v = (float(m)+1.0)*0.125;
                        float u = v-0.0625;
                        vec3 end = stem.xyz-eye+v*axis0+bow*(4.0*v*(1.0-v));
                        float radius = r*(0.061+0.055*sq(u)+0.057*(1.0-u)+0.009*cos(16.3*u+head.w));
                        vec2 pick = stalkHit(start,end,rd,radius,clipT);
                        if (pick.x<hit.a) {
                            normal = normalize(rd*pick.x-mix(start,end,pick.y)+vec3(0.000001));
                            st = vec3(atan(normal.x,normal.z),(float(m)+pick.y)*0.125,0.0);
                            kind = 0.0;
                            id = head.w;
                            hit.a = pick.x;
                        }
                        start = end;
                    }
                } else if (foot.x<0.911*r) {
                    float u = foot.y;
                    for (int j1 = 0; j1<2; j1++) {
                        vec3 tangent = axis0+4.0*(1.0-2.0*u)*bow;
                        vec3 side = tangent-rd*dot(rd,tangent);
                        vec3 pos = stem.xyz+u*axis0+bow*(4.0*u*(1.0-u));
                        u = sat(u+dot(eye-pos,side)/max(0.000001,dot(side,side)));
                    }
                    vec3 axisPoint = stem.xyz+u*axis0+bow*(4.0*u*(1.0-u));
                    vec3 line = normalize(axis0+4.0*(1.0-2.0*u)*bow);
                    vec3 offset = axisPoint-eye;
                    float at = dot(offset,rd);
                    float thickness = r*(0.061+0.055*sq(u)+0.057*(1.0-u)+0.009*cos(16.3*u+head.w));
                    vec3 closest = offset-rd*at;
                    float chord = sq(thickness)-dot(closest,closest);
                    if (chord>0.0) {
                        float d = at-sqrt(chord/max(0.011,1.0-sq(dot(rd,line))));
                        if (d<hit.a && (!moving || d>clipT)) {
                            vec3 n = rd*d-offset;
                            normal = normalize(n-line*dot(n,line)+vec3(0.000001));
                            st = vec3(atan(normal.x,normal.z),u,0.0);
                            kind = 0.0;
                            id = head.w;
                            hit.a = d;
                        }
                    }
                }
                vec3 tiltAxis = vec3(0.21*(head.w-0.51),0.0,0.22*cos(float(i)*5.137));
                if (rear) { tiltAxis = -tiltAxis; }
                up = normalize(up+tiltAxis);
                vec3 rel = eye-head.xyz;
                float mid = -dot(rd,rel);
                vec3 q = (rel+rd*mid)/r;
                float dist = dot(q,q);
                if (dist > 2.31 || mid-r > bg.a || (moving && mid+r<=clipT)) { continue; }
                halo += exp(-1.691*dist)*(1.0-smoothstep(1.71,2.31,dist))*(0.31+0.69*head.w)*(1.0-smoothstep(11.0,29.0,mid));
                if (dist > 1.0 || mid-r > hit.a) { continue; }
                float tilt = dot(rd,up);
                float h = dot(q,up);
                float aspect = 0.453+0.183*head.w;
                float e = 1.0/(aspect*aspect)-1.0;
                float a = 1.0+e*tilt*tilt;
                float b = e*h*tilt;
                float disc = b*b-a*(dist+e*h*h-1.0);
                if (disc < 0.0) { continue; }
                float dx = (-b-sqrt(disc))/a;
                float cap = 1.0;
                if (h+tilt*dx < 0.0) {
                    if (tilt <= 0.000001) { continue; }
                    dx = -h/tilt;
                    if (dot(q+rd*dx,q+rd*dx) > 1.0) { continue; }
                    cap = 2.0;
                }
                float d = mid+r*dx;
                if (moving && d<=clipT) {
                    dx = (-b+sqrt(disc))/a;
                    cap = 1.0;
                    if (h+tilt*dx < 0.0) {
                        if (tilt>= -0.000001) { continue; }
                        dx = -h/tilt;
                        if (dot(q+rd*dx,q+rd*dx)>1.0) { continue; }
                        cap = 2.0;
                    }
                    d = mid+r*dx;
                    if (d<=clipT) { continue; }
                }
                if (d < hit.a) {
                    st = q+rd*dx;
                    normal = normalize(st+e*up*dot(st,up)+0.000001*up);
                    if (cap>1.5) { normal = -up; }
                    axis = up;
                    kind = cap;
                    id = head.w;
                    hit.a = d;
                }
            }
        }
    }
    if (moving && dot(normal,rd)>0.0) { normal = mix(normal,-normal,amount); }
    vec3 color = bg.rgb;
    if (kind >= 0.0) {
        float pulse = glow*(0.851+0.149*sin(2.0*t+id*93.4));
        vec3 src = normalize(vec3(0.161,0.61,0.819));
        float spec = pow(sat(dot(reflect(rd,normal),src)),41.0);
        float rim = fourth(1.0-sat(-dot(rd,normal)));

        if (kind==7.0) {
            float tip = sq(st.y);
            float vein = 1.0-smoothstep(0.0,0.211,st.x);
            color = mix(vec3(0.009,0.046,0.004),vec3(0.141,0.337,0.013),id);
            color *= (0.27+0.77*tip+0.43*vein)*(0.419+1.07*sat(dot(normal,src)));
            color += vec3(0.493,0.631,0.083)*(rim*0.79+tip*0.33);
            color += vec3(1.21,1.51,0.983)*spec;
        } else if (kind == 6.0) {
            color = vec3(0.027,0.027,0.013);
        } else if (kind == 5.0) {
            float vein = repeatAt(9.11*st.y-0.961*abs(st.x)+0.171*sq(st.x));
            float blade = 1.0-smoothstep(0.021,0.061,abs(st.x));
            float crystal = noise2(st.xy*vec2(37.0,171.0));
            color = mix(vec3(0.011,0.043,0.003),vec3(0.173,0.323,0.029),id);
            color *= 0.27+0.31*sq(crystal)+0.39*sat(dot(normal,src))+0.29*rim;
            color *= 0.311+0.689*smoothstep(0.021,0.079,vein);
            color += vec3(0.167,0.207,0.046)*(0.41*blade+exp(-26.1*st.z))*crystal;
            color += vec3(0.213,0.871,1.471)*spec*sq(crystal);
            color += vec3(0.317,1.13,1.73)*sq(crystal)*smoothstep(0.573,0.879,crystal)*exp(-14.3*st.z);
        } else if (kind == 4.0) {
            vec3 key = reflect(rd,normal);
            vec3 transmission = refract(rd,normal,0.751);
            float sky = smoothstep(0.11,0.61,key.y);
            float dropLight = pow(sat(dot(key,normalize(vec3(0.311,0.46,-0.681)))),27.0);
            float gleam = exp(-13.3*sq(dot(transmission,src)+0.44));
            color = bg.rgb*0.173+vec3(0.023,0.19,0.169)*(0.29+0.53*sky);
            color += vec3(0.49,1.193,1.67)*(0.629*rim+2.41*spec+5.131*dropLight);
            color += vec3(0.961,0.681,0.136)*gleam*(0.11+rim);
        } else if (kind == 3.0) {
            float velvet = noise2(st.xy*47.13+vec2(st.z));
            color = vec3(0.739,0.921,0.083)*(0.411+0.841*sq(velvet));
            color *= 0.41+1.661*sat(0.47+dot(normal,src))+2.419*rim;
            color += vec3(0.617,0.811,0.137)*pow(sat(st.x),7.3)*(0.291+0.69*velvet);
            if (st.z >= 288.0) { color *= 0.23; }
        } else {
            color = honeyCap(kind,st,normal,axis,rd,src,id,pulse);
        }
        color = mix(color,vec3(0.034,0.151,0.149),smoothstep(4.61,33.0,hit.a)*0.871);
    }
    return vec4(color+vec3(0.179,0.047,0.002)*halo*glow,hit.a);
}

vec4 draw(vec2 uv) {
    float t = phase();
    vec3 eye = camera();
    vec3 rd = viewRay(uv);
    float d = 110.0;
    if (rd.y < -0.001) { d = -eye.y/rd.y; }
    bool pool = d < 27.0;
    vec4 woods = forest(uv);
    float stone = hill(eye,rd,min(d,woods.a));
    vec4 hit = vec4(0.0,0.0,0.0,100.0);
    if (stone < min(d,woods.a)) {
        hit = vec4(peat(eye+rd*stone,rd,stone),stone);
    } else if (pool && d<woods.a) {
        vec3 p = eye+rd*d;
        vec2 flow = vec2(0.51*sin(2.0*t),0.43*cos(t));
        float wave = fbm(p.xz*vec2(8.31,31.91)+flow);
        float ripple = noise2(p.xz*vec2(4.741,17.31)-flow);
        vec3 rr = reflect(rd,vec3(0.0,1.0,0.0));
        rr = normalize(rr+vec3(0.071*(wave-0.5),0.117*(ripple-0.5),0.0)*(0.19+ripples));
        rr.y = max(0.021,rr.y);
        rr = normalize(rr);
        vec3 o = vec3(eye.x,-eye.y,eye.z);
        float waterT = eye.y/max(0.0001,rr.y);
        p = o+rr*waterT;
        float land = hill(p+rr*0.009,rr,19.0);
        vec3 water = vec3(0.011,0.037,0.047)*(0.19+1.47*sq(wave));
        if (land < 24.0) { water = peat(p+rr*(land+0.009),rr,land+d); }
        vec4 mirror = toadstools(o,rr,vec4(water,land+waterT),1,t);
        float shine = smoothstep(0.643,0.771,wave+0.31*ripple);
        vec3 glint = vec3(0.053,0.211,0.237)*sq(shine);
        hit = vec4(mirror.rgb*(0.57+0.73*ripple)+glint,d);
        vec2 slope = rr.xy/max(0.011,rr.z);
        vec2 grid = slope*vec2(213.33333,133.33333)+vec2(256.0,0.0);
        vec2 gold = texelFetch(shineTex,clamp(ivec2(grid),ivec2(0),ivec2(511,95)),0).xy;
        float motion = mothView();
        if (motion>0.0) {
            vec2 oct = rr.xz/(abs(rr.x)+rr.y+abs(rr.z));
            vec2 proj = vec2(oct.x+oct.y,oct.y-oct.x);
            vec2 a = clamp((proj+vec2(1.0))*vec2(256.0,48.0)-vec2(0.5),vec2(0.0),vec2(510.997,94.997));
            vec2 uvWeight = fract(a);
            vec2 rowA = mix(texelFetch(shineTex,ivec2(a),0).zw,texelFetch(shineTex,ivec2(a)+ivec2(1,0),0).zw,uvWeight.x);
            vec2 rowB = mix(texelFetch(shineTex,ivec2(a)+ivec2(0,1),0).zw,texelFetch(shineTex,ivec2(a)+ivec2(1,1),0).zw,uvWeight.x);
            gold = mix(gold,mix(rowA,rowB,uvWeight.y),motion);
        }
        float ridge = noise2(p.xz*vec2(8.11,53.17)-flow);
        float glimmer = smoothstep(0.34,0.81,wave*0.39+0.61*ridge);
        float indirect = (gold.x*0.317+gold.y*0.121)*(0.061+2.57*sq(glimmer));
        float silver = mix(exp(-sq((slope.x-0.063)/0.093)),exp(-sq((rr.x-0.063)/0.093))*smoothstep(0.21,0.69,rr.z),motion)*pow(sat(0.41+ridge-0.57*wave),9.0);
        vec3 scatter = vec3(1.637,0.517,0.033)*indirect*(0.31+lanterns)+vec3(0.091,0.461,0.591)*silver;
        hit = vec4(hit.rgb*(0.197+0.65*fourth(1.0+rd.y))+vec3(0.003,0.008,0.011)+scatter,d);
        float openBed = motion*smoothstep(0.29,0.79,-rd.y)*(1.0-smoothstep(2.7,8.9,d));
        if (openBed>0.0) {
            vec2 bedAt = eye.xz+rd.xz*(d+0.113)+vec2(wave-0.5,ripple-0.5)*0.023;
            vec2 channel = bedAt*vec2(13.3,19.7);
            vec2 block = floor(channel);
            vec2 curl = fract(channel)-vec2(0.5);
            float nearest2 = 9.0;
            float seed = 0.0;
            vec2 stoneUV = vec2(0.0);
            for (int j = 0; j<9; j++) {
                vec2 neighbor = vec2(float(j%3)-1.0,float(j/3)-1.0);
                float fleck = hashCell(ivec2(block+neighbor));
                vec2 shift = vec2(fleck,hashCell(ivec2(block+neighbor+vec2(11.0,37.0))))-vec2(0.5);
                vec2 local = curl-neighbor-0.69*shift;
                float radius = 0.283+0.193*fleck;
                float q = dot(local,local)/(radius*radius);
                if (q<nearest2) {
                    nearest2 = q;
                    seed = fleck;
                    stoneUV = local/radius;
                }
            }
            float grit = noise2(bedAt*137.0+vec2(0.33*wave));
            float dome = sqrt(max(0.0,1.0-nearest2));
            float light = sat(0.43*dome+0.57*stoneUV.y-0.45*stoneUV.x);
            float net = sq(sat(1.0-abs(2.0*wave+ripple-1.61)*7.3));
            vec3 gem = mix(vec3(0.013,0.061,0.059),vec3(0.093,0.174,0.107),seed);
            vec3 sand = vec3(0.009,0.039,0.047)*(0.5+0.75*grit);
            vec3 shelf = mix(sand,gem*(0.21+1.83*light)*(0.68+0.43*grit),1.0-smoothstep(0.77,1.07,nearest2));
            shelf *= vec3(0.47,0.81,1.12)*(0.51+1.29*net+0.37*ripple);
            hit = vec4(hit.rgb*(1.0-0.26*openBed)+shelf*openBed,hit.a);
        }
        float distanceFade = motion*smoothstep(15.0,27.0,d);
        hit = vec4(mix(hit.rgb,woods.rgb,distanceFade),hit.a);

    } else {
        hit = woods;
    }
    // A near, water-polished pebble cuts through the reflection plane.
    if (rd.y< -0.031) {
        vec4 stoneHit = orb(eye,rd,vec3(-0.117,-0.063,1.133),vec3(0.193,0.137,0.207));
        if (stoneHit.a<hit.a) {
            vec3 p = eye+rd*stoneHit.a;
            float grade = fbm(p.xz*17.0);
            vec3 n = normalize(stoneHit.xyz+vec3(0.217*(grade-0.5),0.11,0.163*(noise2(p.xz*93.0)-0.5)));
            vec3 shine = reflect(rd,n);
            float flash = pow(sat(dot(shine,normalize(vec3(0.317,0.51,0.871)))),29.0);
            vec3 polished = vec3(0.003,0.017,0.031)*(0.19+0.81*grade);
            polished += vec3(0.29,0.93,1.319)*flash+vec3(0.317,0.149,0.031)*fourth(abs(shine.x));
            hit = vec4(polished,stoneHit.a);
        }
    }
    vec4 result = toadstools(eye,rd,hit,0,t);
    return result;
}

void main() { fragColor = draw(v_texCoord); }
