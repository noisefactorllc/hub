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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float draft;
uniform float flame;
uniform sampler2D worldTex;
uniform sampler2D riceTex;
uniform sampler2D binsTex;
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

float clockPhase() { return 6.28318530718*fract(time); }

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

vec3 shotEye() {
    float t = clockPhase();
    return vec3(0.774*(travel-0.5),1.282+0.321*(altitude-0.5)+0.066*sin(t),0.882*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0);
    if (eye.y<0.99) { eye.y = 0.55+0.1936/(1.43-eye.y); }
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float portrait = 1.0-smoothstep(0.631,1.466,resolution.x/resolution.y);
    vec2 p = turn((uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.131),0.013*sin(t*2.0));
    if (rigChanged()) { p *= rigFov(); }
    vec2 yz = turn(vec2(p.y,0.961+0.04*portrait),-0.009+0.018*cos(t+0.1)+0.051*portrait);
    vec2 xz = turn(vec2(p.x,yz.y),0.082*(travel-0.5)+0.119*portrait);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
float curveError(vec2 p, vec2 v, float k, float u) {
    vec2 gap = p+u*(v-vec2(0.0,u*k));
    return dot(gap,gap);
}

// Find a projected point on the leaf. Both branches of a grain head
// are visible where it bends over, even if the curve is nearly vertical.
float closestArc(vec2 p, vec2 v, float k) {
    if (k<0.00005) { return sat(-dot(p,v)/max(0.00000001,dot(v,v))); }
    float base = sat(-p.x*flank(v.x)/max(0.00001,abs(v.x)));
    float h = 0.5*v.y/k;
    float dx = sqrt(max(0.0,h*h+p.y/k));
    float a = sat(h-dx);
    float b = sat(h+dx);
    float u = base;
    if (curveError(p,v,k,a)<curveError(p,v,k,u)) { u = a; }
    if (curveError(p,v,k,b)<curveError(p,v,k,u)) { u = b; }
    for (int k2 = 0; k2<2; k2++) {
        vec2 gap = p+u*(v-vec2(0.0,u*k));
        vec2 dir = v-vec2(0.0,2.0*k*u);
        u = sat(u-dot(gap,dir)/max(0.000001,dot(dir,dir)));
    }
    return u;
}

vec4 shoots(vec3 eye, vec3 ray, vec4 scene, int panel, vec3 nominal, float motion) {
    if (!rigChanged() && abs(ray.z)<0.00001) { return scene; }
    vec2 slope = ray.xy/max(ray.z,0.05);
    vec2 cell = floor(slope*vec2(32.0,48.0)+vec2(64.0,48.0));
    vec3 acrossRay = vec3(1.0,0.0,0.0);
    vec3 upRay = vec3(0.0,1.0,0.0);
    float spatial = 0.0;
    if (rigChanged()) {
        vec3 facing = nominal;
        vec3 mag = abs(facing);
        int face = 0;
        if (mag.x>mag.z && mag.x>=mag.y) {
            facing = facing.zyx;
            face = 2;
        } else if (mag.y>mag.z) {
            facing = facing.xzy;
            face = 4;
        }
        if (facing.z<0.0) { face++; }
        vec2 size = vec2(32.0,48.0);
        vec2 tile = floor((0.5*facing.xy/abs(facing.z)+vec2(0.5))*size);
        vec2 block = vec2(float(face%4),float(face/4))*size;
        cell = clamp(tile,vec2(0.0),size-vec2(1.0))+block;
        // A horizontal basis perpendicular to the ray keeps all of
        // the sag in the other coordinate. At the pole it vanishes.
        float horiz = length(ray.xz);
        if (horiz>0.000001) { acrossRay = vec3(ray.z,0.0,-ray.x)/horiz; }
        upRay = cross(ray,acrossRay);
        spatial = max(motion,1.0-smoothstep(0.5,0.66,ray.z));
    }
    vec4 crop = scene;
    float t = clockPhase();
    float aa = 1.39/min(resolution.y,resolution.x*1.131);
    if (rigChanged()) { aa *= rigFov(); }
    for (int layer = 0; layer<2; layer++) {
        vec4 words = vec4(1048575.0);
        if (rigChanged() || (ray.z>0.0 && cell.x>=0.0 && cell.y>=0.0 && cell.x<128.0 && cell.y<96.0)) {
            words = texelFetch(binsTex,ivec2(cell)+ivec2(0,96*(panel+layer)),0);
        }
        for (int lane = 0; lane<4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j<20; j++) {
                if (bits==0u) { break; }
                int i = 80*layer+20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 a = texelFetch(riceTex,ivec2(0,i),0);
                vec4 b = texelFetch(riceTex,ivec2(1,i),0);
                vec3 origin = a.xyz-eye;
                vec2 p = origin.xy-slope*origin.z;
                vec2 v = b.xy-slope*b.z;
                float sag = b.w;
                if (spatial>0.0) {
                    vec2 foot = vec2(dot(origin,acrossRay),dot(origin,upRay));
                    vec2 drift = vec2(dot(b.xyz,acrossRay),dot(b.xyz,upRay));
                    if (spatial>=1.0) {
                        p = foot;
                        v = drift;
                        sag *= upRay.y;
                    } else {
                        p = mix(p,foot,spatial);
                        v = mix(v,drift,spatial);
                        sag *= mix(1.0,upRay.y,spatial);
                    }
                }
                float u = closestArc(p,v,sag);
                float dist = (origin.z+u*b.z)/max(0.05,ray.z);
                if (spatial>0.0) {
                    vec3 point = origin+u*(b.xyz-vec3(0.0,u*b.w,0.0));
                    if (spatial>=1.0) { dist = dot(point,ray); }
                    else { dist = mix(dist,dot(point,ray),spatial); }
                } else if (!rigChanged()) {
                    dist = (origin.z+u*b.z)/ray.z;
                }
                float blur = min(0.0039,aa*dist+0.0019*abs(2.0+focus*1.43-dist));
                if (dist<=0.0 || dist>=crop.a || eye.y+dist*ray.y<0.0) { continue; }
                vec2 gap = p+u*(v-vec2(0.0,u*sag));
                float across = length(gap);
                if (across>a.w+blur) { continue; }
                vec4 seed = texelFetch(riceTex,ivec2(2,i),0);
                vec2 tangent = v-vec2(0.0,2.0*u*sag);
                float dir = flank(tangent.y*gap.x-tangent.x*gap.y);
                float arc = across*dir;
                float side = arc/a.w;
                float sway = 0.53+0.451*cos(u*6.01+t+seed.x*21.07);
                float wide = a.w*(0.36+0.64*sway)*pow(max(0.0,1.0-u),0.39);
                if (i<24) { wide = a.w*(1.0-0.43*u); }
                float r = arc/max(0.0001,wide);
                float light = sat(0.17+0.573*seed.y+0.34*u);
                float vein = 0.497+0.42*sq(sin(r*13.81))+0.267*ridge(r,0.083);
                float back = smoothstep(0.22,0.97,u);
                float catchLight = ridge(r-0.81,0.19)*back*light;
                vec3 green = mix(vec3(0.011,0.021,0.002),vec3(0.143,0.223,0.019),sat(vein*light*light));
                green += vec3(0.171,0.141,0.009)*back*seed.y*sq(sat(r*0.5+0.49));
                green += vec3(0.137,0.084,0.007)*light*sat(u+0.03)*vein*seed.z;
                green += vec3(0.169,0.26,0.391)*catchLight;
                float edge = across-wide;
                if (i<12) {
                    float cap = 0.21+0.787*pow(sat(sin(3.14159*u)),0.444);
                    float f = u*(23.0+8.0*seed.z);
                    float h = hashCell(ivec2(vec2(floor(f),float(i))));
                    float k = 0.269*flank(h-0.5);
                    vec2 grain = vec2((fract(f)-0.5)*1.73,side*2.19+k*cap);
                    grain.y += k*grain.x;
                    float grainD = length(grain)-0.799*cap;
                    vec2 kernel = vec2(2.0*(fract(f+0.42)-0.5),2.19*side-k*2.31*cap);
                    kernel.y -= 0.87*kernel.x;
                    float inner = length(kernel)-0.701*cap;
                    if (inner<grainD) { grain = kernel; grainD = inner; }
                    edge = min(across-0.0037,grainD*a.w*0.5);
                    float hull = sat(0.47+0.537*grain.y+0.29*h);
                    green = mix(vec3(0.021,0.027,0.006),vec3(0.454,0.381,0.077),hull*hull);
                    green *= (0.61+0.389*h)*(0.441+0.609*smoothstep(-0.81,-0.057,grain.x));
                    green += vec3(0.141,0.211,0.333)*ridge(grain.y-0.25,0.21)*ridge(grain.x+0.1,0.57);
                }
                float pearl = hashCell(ivec2(vec2(floor(u*9.31),float(i)+1.0)));
                float wet = ridge(fract(u*9.31)-0.417,0.053)*ridge(r-0.67,0.281)*smoothstep(0.74,0.97,pearl);
                green += vec3(0.41,0.81,0.94)*wet*pow(sat(sway),5.0);
                float opacity = 1.0-smoothstep(-blur,blur,edge);
                if (dist>6.0 && motion>0.0) {
                    float cover = sat((wide+0.006)/max(0.0001,aa*dist));
                    opacity *= mix(1.0,cover,motion*smoothstep(6.0,18.0,dist));
                }
                if (opacity>0.021) {
                    crop = vec4(mix(crop.rgb,green,opacity),dist);
                }
            }
        }
    }
    return crop;
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 scene = texelFetch(worldTex,pixel,0);
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float motion = 0.0;
    if (rigChanged()) {
        float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        motion = smoothstep(0.0,0.64,length(eye-shotEye())+1.9*tilt+abs(rigFov()-1.0));
    }
    vec4 direct = shoots(eye,ray,scene,0,ray,motion);
    if (direct.a<scene.a || (scene.a>6.0 && motion<=0.0) || ray.y>=-0.001) { return direct; }
    vec3 contact = eye+ray*scene.a;
    float tolerance = 0.007;
    if (rigChanged()) { tolerance = max(tolerance,min(0.06,eye.y*0.00051)); }
    if (abs(contact.y)>tolerance) { return direct; }
    vec3 nominal = vec3(ray.x,-ray.y,ray.z);
    vec3 mirror = vec3(eye.x,-eye.y,eye.z);
    float advance = 0.0;
    float reach = 18.0;
    if (motion>0.0) {
        // Reconstruct the plane before perturbing the ray, so the roots
        // and their reflections share a contact point at grazing angles.
        float poolT = eye.y/nominal.y;
        advance = motion*poolT;
        vec3 pool = vec3(eye.x+ray.x*poolT,0.0,eye.z+ray.z*poolT);
        contact = mix(contact,pool,motion);
        mirror = mix(mirror,pool,motion);
        reach = mix(18.0,314.0,motion);
    }
    // Local catspaws corrugate the virtual stems at their waterline.
    float t = clockPhase();
    vec2 wave = contact.xz*vec2(21.0,46.0)+vec2(cos(t),sin(t));
    float ripple = noise2(wave)-0.5;
    vec3 reflected = normalize(vec3(ray.x+0.008*ripple,-ray.y+0.021*(noise2(wave.yx)-0.5),ray.z));
    if (motion>0.0 && reflected.y<0.001) {
        reflected = normalize(vec3(reflected.x,0.001,reflected.z));
    }
    vec4 wet = shoots(mirror,reflected,vec4(scene.rgb,reach-advance),2,nominal,motion);
    vec3 water = scene.rgb;
    if (wet.a<reach-advance) {
        float blur = smoothstep(0.0,1.21,abs(scene.a-(wet.a+advance)));
        float shade = 0.93-0.51*blur;
        water = mix(water,wet.rgb*vec3(0.59,0.61,0.73),shade);
    }
    vec2 p = contact.xz;
    float dist = min(length(p-vec2(-1.87,1.88)),min(length(p-vec2(-0.739,1.93)),length(p-vec2(0.651,2.42))));
    float caustic = cos(74.1*dist-5.0*t+0.73*ripple);
    water *= mix(0.35+0.13*caustic,1.0,smoothstep(0.04,0.39,dist));
    water += vec3(0.013,0.043,0.071)*ridge(caustic-0.81,0.16)*ridge(dist-0.17,0.261);
    if (scene.a>6.0) { water = mix(scene.rgb,water,motion); }
    return vec4(water,scene.a);
}

void main() { fragColor = draw((floor(v_texCoord*resolution)+vec2(0.5))/resolution); }
