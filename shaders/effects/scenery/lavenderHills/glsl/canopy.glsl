#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float lavender;
uniform float sunlight;
uniform float breeze;
uniform float haze;
uniform float warmth;
uniform sampler2D depthTex;
in vec2 v_texCoord;
layout(location=0) out vec4 outPasture;
layout(location=1) out vec4 outCover;
struct Canopy {
    vec4 outPasture;
    vec4 outCover;
};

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

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor(l/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float ribbon(float z) {
    float a = cp(z);
    return 1.301*sin(a-0.719)+0.173*sin(2.0*a+0.811);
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

vec3 rail() {
    float t = wave();
    float z = fract(travel)*24.0;
    float x = ribbon(z)+0.473+2.791*(drift-0.5)+0.161*sin(2.0*t);
    float y = 1.577+0.976*(altitude-0.48)+0.119*cos(cp(z)*2.0)+0.073*sin(t);
    return vec3(x,y,z);
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
vec3 shotAxis(vec3 a) {
    float t = wave();
    float tall = 1.0-smoothstep(0.62,1.51,resolution.x/resolution.y);
    vec2 xz = turn(a.xz,-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(drift-0.5));
    return vec3(xz.x,a.y,xz.y);
}

vec3 camera() {
    vec3 eye = rail();
    if (!rigChanged()) { return eye; }
    return rigOrigin(eye, shotAxis(vec3(1.0,0.0,0.0)), shotAxis(vec3(0.0,1.0,0.0)), shotAxis(vec3(0.0,0.0,1.0)), 3.2);
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    float tall = 1.0-smoothstep(0.62,1.51,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.21*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.0057*sin(t*2.0));
    vec2 yz = turn(vec2(p.y,1.046-0.179*tall),0.071+0.071*(altitude-0.48)+0.011*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(drift-0.5));
    vec3 ray = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return ray; }
    return rigDirection(ray, shotAxis(vec3(1.0,0.0,0.0)), shotAxis(vec3(0.0,1.0,0.0)), shotAxis(vec3(0.0,0.0,1.0)));
}

vec3 mas() {
    float a = cp(rail().z);
    return vec3(6.37,1.285,15.81-1.413*sin(a));
}
// Slide both maps in whole columns, keeping every root and seed
// in world coordinates, including when travelling past the field.
float columnOffset() {
    if (!rigChanged()) { return 0.0; }
    float x = camera().x;
    return floor((x-clamp(x,-1.25,1.25))*32.0);
}
float anchor() {
    // The cache follows the view. Its origin moves by whole plant rows.
    float row = floor(camera().z*32.0);
    if (!rigChanged()) { return row; }
    float z = viewRay(vec2(0.5)).z;
    float share = sat(0.5-0.671*z/max(1.0,rigFov()));
    return row-2.0*floor(383.0*share);
}
Canopy farPasture(vec3 eye, vec3 ray, float distanceIn, float shadow, float lift) {
    // The near atlas ends at a rectangle. Cross over to the same
    // curved planting lines before its last rows leave the view.
    if (eye.y<=0.71 || ray.y>=-0.001) { return Canopy(vec4(0.0),vec4(distanceIn,1.0,0.0,0.0)); }
    // The crowns shade the near ground and the meadow alike.
    float shade = 1.0-0.58*shadow*lift*smoothstep(0.71,1.1,eye.y);
    float cover = 1.0;
    if (distanceIn<91.0) {
        vec2 hit = eye.xz+distanceIn*ray.xz;
        float width = abs(hit.x-columnOffset()/32.0);
        float span = abs(hit.y-anchor()/32.0-12.0);
        cover = max(smoothstep(11.7,17.72,width),smoothstep(6.9,11.3,span));
        cover = max(cover,smoothstep(25.0,33.0,distanceIn));
        cover *= smoothstep(4.0,11.0,distanceIn);
        if (cover==0.0) { return Canopy(vec4(0.0),vec4(distanceIn,shade,0.0,0.0)); }
    }
    float reach = (eye.y-0.71)/(-ray.y);
    float horizon = 145.0+eye.y*9.3;
    if (reach>=horizon) { return Canopy(vec4(0.0),vec4(distanceIn,shade,0.0,0.0)); }
    vec2 ground = eye.xz+reach*ray.xz;
    float rise = 0.46+0.23*sin(ground.x*0.19+cp(ground.y))+0.14*cos(ground.x*0.39-2.0*cp(ground.y));
    float rel = ground.y-rail().z;
    rise += 0.36*smoothstep(5.0,17.0,abs(rel))*(1.0-smoothstep(21.0,32.0,abs(rel)));
    float depth = (eye.y-rise)/(-ray.y);
    vec2 p = eye.xz+ray.xz*depth;
    float x = p.x;
    float z = p.y-rail().z;
    float a = cp(p.y);
    float flow = ribbon(p.y);
    float contour = x-flow-1.479*smoothstep(3.0,14.0,z)+0.146*sin(0.739*x+2.0*a)+0.087*sin(0.811*x-a);
    float lane = contour/1.077;
    float ravine = x+4.541+0.903*cos(2.0*a);
    if (ravine<0.0) { lane = p.y*1.375+0.37*sin(x*1.09)+0.616*x+0.29*sin(a); }
    float cone = depth*rigFov()/(resolution.y*max(0.12,-ray.y));
    float visible = 1.0-smoothstep(0.12,0.71,cone);
    float petal = tile(p*vec2(17.13,21.0),vec2(512.0,504.0));
    float rows = 0.55-0.34*visible*cos(6.2831853*lane+0.45*(petal-0.5));
    float grain = tile(p*vec2(3.91,4.0),vec2(512.0,96.0));
    float tuft = tile(p*vec2(0.81,0.75),vec2(512.0,18.0));
    float detail = tile(p*vec2(5.61,5.5),vec2(512.0,132.0));
    float hill = 0.58+0.12*sin(x*0.41-a)+0.16*tuft+0.32*grain+0.46*(petal-0.3)+0.16*(detail-0.44);
    hill = mix(0.78+0.21*tuft,hill,1.0-smoothstep(0.09,0.54,cone));
    vec3 field = mix(vec3(0.049,0.023,0.028),vec3(0.248,0.129,0.185),rows);
    vec3 color = hill*field;
    float air = (0.21+0.36*haze)*(1.0-exp(-0.013*max(0.0,depth-14.0)));
    color = mix(color,vec3(0.41,0.284,0.292),air);
    float blend = lift*cover*(1.0-smoothstep(horizon*0.87,horizon,reach));
    float soil = min(distanceIn,depth);
    return Canopy(vec4(color*shade,blend),vec4(mix(distanceIn,soil,blend),shade,0.0,0.0));
}

Canopy draw(vec2 uv) {
    if (!rigChanged()) { return Canopy(vec4(0.0),vec4(0.0)); }
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float terrain = texelFetch(depthTex,ivec2(uv*vec2(textureSize(depthTex,0))),0).x;
    // Clip against the canopy and each planting strip in world space.
    // A grazing ray can cross many trees in the same strip.
    float shadow = 0.0;
    float attenuation = smoothstep(0.3,3.0,distance(eye,rail()));
    if (attenuation<=0.0) { return Canopy(vec4(0.0),vec4(terrain,1.0,0.0,0.0)); }
    float best = terrain;
    float groundT = min(best,(eye.y-0.52)/max(0.01,-ray.y));
    vec2 groundXZ = eye.xz+groundT*ray.xz;
    vec2 lighting = vec2(0.0);
    float first = 0.0;
    float last = min(best,73.0);
    if (eye.y>4.02) { first = (eye.y-4.02)/max(0.00001,-ray.y); }
    if (ray.y<0.0) { last = min(last,eye.y/(-ray.y)); }
    if (ray.y>0.0) { last = min(last,(4.02-eye.y)/ray.y); }
    float dx = max(abs(ray.x),0.00001);
    if (attenuation>=0.15 && first<=last) {
        for (int flank = 0; flank<2; flank++) {
            float side = 1.0-2.0*float(flank);
            float sx = side*eye.x;
            float vx = side*ray.x;
            if (max(sx+first*vx,sx+last*vx)<16.3 || min(sx+first*vx,sx+last*vx)>32.9) { continue; }
            for (int stepX = 0; stepX<9; stepX++) {
                int band = stepX;
                if (vx<0.0) { band = 8-stepX; }
                float row = 18.1+float(band)*1.62;
                float span = row-sx;
                if (vx<0.0) { span = -span; }
                float enter = max(first,(span-1.79)/dx);
                float leave = min(min(best,last),(span+1.79)/dx);
                if (enter>leave) { continue; }
                float nearZ = eye.z+ray.z*enter;
                float farZ = eye.z+ray.z*leave;
                float along = 1.0;
                if (ray.z<0.0) { along = -1.0; }
                float column = floor((nearZ-1.37*along)/1.5);
                for (int j = 0; j<53; j++) {
                    float targetZ = column+float(j)*along;
                    if (((targetZ+0.5)*1.5-farZ)*along>1.89) { break; }
                    float id = targetZ-16.0*floor(targetZ/16.0);
                    float seed = hashCell(ivec2(int(id),band+int(side)*19));
                    float r = fract(seed*79.17);
                    float g = fract(seed*137.79);
                    float z = (targetZ+0.21+0.58*g)*1.5;
                    float margin = 19.8+1.86*sin(cp(z)+side)+1.47*cos(2.0*cp(z)+1.13);
                    float scale = smoothstep(margin-2.3,margin+1.3,row+0.57*g);
                    if (scale<0.07 || r<0.071) { continue; }
                    float h = (1.25+1.69*seed)*sqrt(scale);
                    vec3 size = vec3(0.61+0.44*r,0.32+h*0.46,0.61+0.41*g);
                    vec3 center = vec3(side*(row+0.63*r-0.38),0.32+0.47*h*attenuation,z);
                    vec2 shade = (groundXZ-center.xz-vec2(0.38*h,-0.15*h))/vec2(1.69,1.22);
                    shadow = max(shadow,attenuation*(1.0-smoothstep(39.0,73.0,groundT))*(1.0-smoothstep(0.13,1.29,dot(shade,shade))));
                    // Only the leaf texture follows the cross section. The
                    // ellipsoid, normal, sunlight and specular rim stay in world space.
                    vec3 localEye = eye-center;
                    vec3 origin = localEye/size;
                    vec3 dir = ray/size;
                    float invD = 1.0/dot(dir,dir);
                    float t = -dot(origin,dir)*invD;
                    vec3 delta = origin+t*dir;
                    float d2 = dot(delta,delta);
                    if (d2>1.69 || t<0.0 || t>best+1.3*max(size.x,size.y)) { continue; }
                    vec2 axis = vec2(-localEye.z,localEye.x)*inversesqrt(max(0.000001,dot(localEye.xz,localEye.xz)));
                    vec3 pt = localEye+length(localEye)*ray;
                    vec2 plane = vec2(dot(pt.xz,axis)*1.1835,pt.y)+vec2(seed*23.1);
                    float cluster = noise2(plane*11.33);
                    float foliage = noise2(plane*73.91);
                    float tips = noise2(plane*163.63);
                    float fill = attenuation*smoothstep(1.0,1.8,length(origin))*(1.0-smoothstep(39.0,73.0,t));
                    // Thin the silhouette instead of mixing the sky through opaque leaves.
                    float radius = fill*(0.387+0.51*cluster+0.371*foliage+0.36*tips);
                    if (d2>radius*radius) { continue; }
                    float front = t-sqrt(max(0.0,(radius*radius-d2)*invD));
                    if (front<=0.0 || front>=best) { continue; }
                    best = front;
                    farZ = eye.z+ray.z*front;
                    vec3 normal = normalize((origin+front*dir)/size);
                    float light = sat(dot(normal,vec3(-0.919,0.371,0.099))*0.787+0.249);
                    float rim = smoothstep(0.457,1.05,d2);
                    float gold = sat(0.91*foliage+0.56*tips+0.381*cluster-0.443);
                    float sparkle = sat(-delta.x+delta.y*0.293)*rim*(0.193+0.771*foliage);
                    float keyLight = (0.139+light+0.33*rim)*gold*gold;
                    // Store the tree's hash coordinates in the integer parts.
                    // Sparkle stays below one and keyLight below two.
                    lighting = vec2(id+sparkle,float(band+int(side)*19)+0.5*keyLight);
                }
            }
        }
    }
    if (best<terrain) {
        vec3 col = vec3(0.0);
        float d = best;
        // Recover the per-tree tint without reducing either depth's precision.
        float g = fract(hashCell(ivec2(floor(lighting)))*137.79);
        float sparkle = fract(lighting.x);
        float direct = 2.0*fract(lighting.y)*(0.61+0.66*sunlight);
        vec3 brush = vec3(0.0194,0.0304,0.0131)+vec3(0.376,0.193,0.023)*sparkle+vec3(0.283,0.293,0.057)*direct;
        float foot = smoothstep(0.13,0.89,eye.y+d*ray.y);
        col = brush*vec3(0.84,0.81,0.89)*(0.46+0.46*foot)*(0.68+0.47*g);
        col += vec3(0.083,0.044,0.059)*(0.35+haze)*smoothstep(7.0,49.0,d);
        return Canopy(vec4(col,1.0),vec4(best,1.0,1.0,0.0));
    }
    return farPasture(eye,ray,terrain,shadow,attenuation);
}

void main() {
    Canopy result = draw(v_texCoord);
    outPasture = result.outPasture;
    outCover = result.outCover;
}
