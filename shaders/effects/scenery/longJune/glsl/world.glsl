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
uniform float wind;
uniform float bloom;
uniform float sunset;
uniform float motes;
uniform float focus;
uniform sampler2D plantsTex;
uniform sampler2D binsTex;
uniform sampler2D valleyTex;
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

float flank(float v) { return step(0.0,v)*2.0-1.0; }
float pathX(float z) {
    float k = 0.628318531*z;
    return 0.274*sin(k)+0.084*sin(2.0*k-0.79);
}
float soilAt(float x) { return 0.061*x+0.041*abs(x); }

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
    float t = wave();
    float z = 10.0*fract(time)+0.327*(approach-0.5);
    return vec3(0.831*pathX(z)+0.203*(travel-0.5)+0.051*sin(t*2.0),0.978+0.267*(altitude-0.59)+0.037*sin(t*3.0),z);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0);
    // Ease the moving eye into the outer beds and keep it above both slopes.
    float side = max(0.0,abs(eye.x)-3.5);
    eye.x = sign(eye.x)*(min(abs(eye.x),3.5)+1.7*side/(1.7+side));
    float forward = eye.z-shotEye().z;
    float reach = max(0.0,abs(forward)-4.0);
    eye.z = shotEye().z+sign(forward)*(min(abs(forward),4.0)+2.0*reach/(2.0+reach));
    float floorY = soilAt(eye.x)+0.23;
    if (eye.y<floorY+0.28) { eye.y = floorY+0.0784/(floorY+0.56-eye.y); }
    if (eye.y>3.0) { eye.y = 3.0+3.0*(eye.y-3.0)/eye.y; }
    return eye;
}
float juneView() {
    float shift = max(length(camera()-shotEye()),abs(viewTanHalfFov/0.5773502691896258-1.0));
    float angle = max(length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0)));
    return smoothstep(0.0,0.50,max(shift,angle));
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.23);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.013*cos(2.0*t+0.5));
    vec2 yz = turn(vec2(film.y,0.954),0.081+0.019*sin(t+0.86));
    vec2 xz = turn(vec2(film.x,yz.y),0.103*(travel-0.5)-0.021*cos(t)+0.023*sin(2.0*t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 sun() { return normalize(vec3(-0.497,0.119+0.061*sunset,1.0)); }
// Place complete plants, including the crown and both stem segments.
// Stagger the outer beds and follow the same slope as the grass.
vec4 plantShift(vec4 root, vec4 joint, vec4 head, float eyeZ, int i, int bed) {
    vec3 offset = vec3(0.0);
    float radius = head.w;
    if (bed>=2) {
        float side = 1.0-4.0*fract(0.5*float(i));
        float spread = fract(7.41*joint.w+12.77*root.w);
        float x = side*(2.27+5.89*spread);
        offset.x = x-root.x;
        offset.y = soilAt(x)-soilAt(root.x);
        float along = fract(17.53*joint.w+3.91*root.w);
        offset.z = 10.0*along;
        offset.z -= 10.0*floor((head.z-eyeZ+offset.z)*0.1);
        if (i<60) { radius = min(0.191,radius*(0.71+0.54*root.w)); }
    }
    offset.z -= 10.0*float(bed%2);
    return vec4(offset,radius);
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

// The fluted capsule is anchored in the receptacle. Each filament
// starts around its foot and carries its own gilded, ovoid anther.
vec4 crown(vec3 o, vec3 d, vec3 light, vec4 old, float radius, float seed) {
    vec4 hit = old;
    vec3 base = o-vec3(0.0,0.0,0.137);
    vec3 proj = base-d*dot(base,d);
    float extent = 0.1369;
    if (rigChanged()) { extent = 0.16; }
    if (dot(proj,proj)>extent) { return old; }
    vec3 scale = vec3(1.0,1.0,0.807);
    vec3 p = base*scale;
    vec3 v = d*scale;
    float mid = -dot(p,v)/dot(v,v);
    vec3 n = p+mid*v;
    float det = 0.015129-dot(n,n);
    if (det>0.0) {
        float depth = mid-sqrt(det/dot(v,v));
        if (rigChanged() && depth<=0.01) { depth = mid+sqrt(det/dot(v,v)); }
        if (depth>0.01 && depth*radius<hit.a) {
            vec3 normal = normalize((p+depth*v)*scale);
            float theta = atan(normal.y,normal.x+0.000001);
            float ridge = pow(sat(0.5+0.5*cos(12.0*theta+0.071*normal.z)),4.71);
            float cap = smoothstep(0.53,0.771,normal.z);
            float dust = noise2(normal.xy*24.0);
            float lit = sat(dot(normal,light)*0.891+0.31+0.199*dust);
            float rim = pow(sat(1.0+dot(normal,d)),3.0);
            vec3 velvet = mix(vec3(0.023,0.009,0.019),vec3(0.131,0.063,0.029),cap);
            velvet *= (0.4+1.91*lit)*(0.53+0.831*dust);
            velvet += vec3(0.611,0.391,0.137)*(0.059+lit+rim)*(0.53+0.77*cap)*ridge;
            velvet += vec3(0.693,0.437,0.133)*sq(lit)*pow(dust,4.0);
            hit = vec4(velvet,depth*radius);
        }
    }
    float blur = clamp(0.71*length(o)/resolution.y,0.002,0.029);
    if (rigChanged()) { blur = clamp(0.71*rigFov()*length(o)/resolution.y,0.002,0.029); }
    for (int i = 0; i<97; i++) {
        if (i>=37 && radius<0.171) { break; }
        float f = float(i);
        float b = hashCell(ivec2(vec2(f,41.0)));
        float a = 2.399963*f+0.147*b+1.31*seed;
        vec2 dir = vec2(cos(a),sin(a));
        float h = hashCell(ivec2(vec2(f,13.0)));
        vec3 root = vec3(dir*(0.093+0.061*b),0.031);
        vec3 stem = vec3(dir*(0.099+0.081*b)+vec2(dir.y,-dir.x)*0.031,0.107+0.119*h);
        vec3 to = root-o;
        vec3 span = stem-d*dot(stem,d);
        float u = sat(-dot(span,to)/max(0.000001,dot(span,span)));
        vec3 delta = to+u*stem;
        float depth = dot(delta,d);
        if (depth<0.01 || depth*radius>=hit.a) { continue; }
        vec3 norm = d*depth-delta;
        float r = length(norm);
        float pollen = smoothstep(0.887,0.961,u);
        float size = 0.0043+0.0051*pollen;
        if (r>size+blur) { continue; }
        float coat = sat(0.34+0.83*dot(norm,light)/size+0.391*b);
        float t = 1.0-smoothstep(size-blur,size+blur,r);
        vec3 stamen = vec3(0.021,0.007,0.015)*(0.47+coat);
        stamen += vec3(0.291,0.159,0.041)*sq(coat)*(0.39+0.73*pollen);
        stamen += vec3(2.73,1.381,0.151)*pollen*sq(coat)*sq(h);
        hit = vec4(mix(hit.rgb,stamen,t),mix(hit.a,depth*radius,step(0.5,t)));
    }
    return hit;
}
// Intersect overlapping quadratic petals in their own rotated frames.
// Separate curvature along and across the petal allows a rolled lip
// to eclipse the stamens, and the opposite petal to show through a cleft.
vec4 poppy(vec3 eye, vec3 ray, vec4 tip, vec4 pose, vec4 back, float t) {
    vec3 axis = pose.xyz;
    vec3 pole = vec3(0.0,0.0,1.0);
    if (abs(axis.z)>0.95) { pole = vec3(0.0,1.0,0.0); }
    vec3 right = normalize(cross(axis,pole));
    vec3 up = cross(axis,right);
    vec3 p = (eye-tip.xyz)/tip.w;
    vec3 o = vec3(dot(p,right),dot(p,up),dot(p,axis));
    vec3 d = vec3(dot(ray,right),dot(ray,up),dot(ray,axis));
    vec3 light = vec3(dot(sun(),right),dot(sun(),up),dot(sun(),axis));
    vec4 hit = back;
    vec3 pos = vec3(0.0);
    vec4 frame = vec4(0.0);
    float lipGap = 0.0;
    // Recenter the petal quadratic near the receptacle. Restore the
    // origin shift before comparing depth with the stem and capsule.
    float shiftT = 0.0;
    vec3 localEye = o;
    if (rigChanged()) {
        shiftT = max(0.0,-dot(o,d)-1.85);
        localEye = o+d*shiftT;
    }
    float cup = 0.674-0.253*bloom;
    for (int k = 0; k<4; k++) {
        float f = float(k);
        float a = pose.w*6.137+1.57079633*f+0.073*wind*sin(3.0*t+2.91*f);
        vec2 vo = turn(localEye.xy,a);
        vec2 vd = turn(d.xy,a);
        float lift = 0.167+0.139*sin(f*5.11+7.31*pose.w+0.34*sin(t*2.0));
        lift += 0.087*sat(-sin(a))*smoothstep(0.391,0.463,tip.w);
        vec2 bend = vec2(cup+0.137*cos(a*3.0),0.647+0.141*sin(3.0*a));
        float qa = max(0.0000001,dot(vd*vd,bend));
        float qb = dot(vo*vd,bend)+0.5*(lift*vd.x-d.z);
        float qc = dot(vo*vo,bend)+lift*vo.x-localEye.z;
        float disc = qb*qb-qa*qc;
        if (disc<=0.0) { continue; }
        float sr = sqrt(disc);
        float u = -qb-flank(qb)*sr;
        for (int j = 0; j<2; j++) {
            float root = u/qa;
            if (j==1) { root = qc/u; }
            if (root<=0.01 || (root+shiftT)*tip.w>=hit.a) { continue; }
            vec2 q = vo+root*vd;
            if (q.x<0.0 || q.x>1.17 || abs(q.y)>0.811) { continue; }
            vec2 rad = q/max(0.0001,length(q));
            float pleat = noise2(rad*11.7+q*2.63+vec2(f));
            float lip = 0.987+0.051*(pleat-0.5)+0.024*sin(11.3*rad.y+2.0*t+f);
            lip += 0.037*noise2(q*4.73+vec2(f))-0.071*sq(abs(rad.y));
            float lobe = abs(q.y)-0.889*sqrt(sat(1.0-sq((q.x-0.631)/0.657)));
            float rim = max(lobe,length(q)-lip);
            if (rim>0.0) { continue; }
            hit.a = (root+shiftT)*tip.w;
            frame = vec4(a,bend,lift);
            pos = vec3(q,pleat);
            lipGap = -rim;
        }
    }
    if (hit.a<back.a) {
        float r = length(pos.xy);
        vec2 radial = pos.xy/max(r,0.0001);
        vec2 uv = pos.xy+vec2(0.071*pos.z,0.043*frame.w);
        float crease = fbm(uv*8.11+radial*4.141);
        float pleat = noise2(uv*3.71+radial*4.13);
        float basin = smoothstep(0.441,0.71,r)*smoothstep(0.09,0.69,pleat);
        vec2 threads = radial+vec2(0.047*crease+0.031*pos.z,0.051*pos.z+0.047*crease);
        float tissue = fbm(threads*27.73+uv*4.31);
        float veins = noise2(threads*83.11+vec2(2.41*tissue+5.471*r));
        float wrinkle = fbm(pos.xy*26.1+radial*13.73+vec2(1.27*tissue,2.93*crease));
        float vein = sat(veins+0.91*(wrinkle-0.5));
        float velvetVein = bell((veins-0.379)*24.0)*smoothstep(0.43,0.91,r);
        float ripple = 0.217*sin(41.711*radial.y+1.93*crease)+1.751*(crease-0.5)+0.673*(tissue-0.5);
        vec2 nq = -2.0*frame.yz*pos.xy-vec2(frame.w,0.0);
        nq += vec2(-radial.y,radial.x)*ripple;
        vec3 normal = normalize(vec3(turn(nq,-frame.x),1.0));
        float trans = sat(0.177+0.851*abs(dot(normal,light)));
        float velvet = 1.0-smoothstep(0.19,0.437,r+0.073*pos.z);
        float streak = smoothstep(0.647,0.967,vein);
        float rim = exp(-69.0*lipGap);
        float gloss = pow(sat(1.0-abs(dot(d,normal))),3.0);
        float sheen = pow(sat(dot(reflect(d,normal),light)),13.0);
        float fold = (0.39+1.247*sq(trans))*(0.211+1.773*sq(crease));
        fold *= (0.331+0.781*pos.z)*(0.069+1.637*sq(tissue)+1.117*sq(wrinkle)+0.173*streak);
        vec3 silk = mix(vec3(0.61,0.004,0.009),vec3(3.91,0.093,0.013),sq(r))*fold;
        silk += vec3(1.49,0.341,0.087)*trans*(0.211*streak+rim*0.471);
        silk += vec3(0.767,0.391,0.29)*(0.021*gloss+0.091*sheen)*tissue;
        float veinCut = smoothstep(0.63,0.93,veins)*smoothstep(0.391,0.791,r);
        float peach = trans*trans*sq(tissue+0.079)*sq(r);
        silk += vec3(1.79,0.281,0.037)*(0.109*veinCut+0.71*peach);
        float border = bell(pos.y*1.53);
        float groove = 0.473+0.611*smoothstep(0.073,0.631,0.711*border+0.319*pos.z+0.273*wrinkle);
        silk *= 0.427+0.631*basin+0.491*sq(pleat);
        silk += vec3(1.371,0.141,0.011)*basin*(0.39+0.871*vein);
        vec3 transmitted = vec3(3.53,0.221,0.031)*(0.037+0.491*sq(vein)+1.331*sq(wrinkle));
        if (dot(d,normal)>0.0) {
            silk = mix(silk,transmitted,0.519)+vec3(1.93,0.571,0.13)*rim*sq(tissue);
            silk += vec3(1.431,0.681,0.351)*(0.211*gloss+1.313*sheen)*tissue;
        }
        silk *= (1.0-0.49*velvetVein)*groove*(0.429+1.167*sq(wrinkle)+0.317*tissue);
        silk = mix(silk,vec3(0.037,0.001,0.009)*(0.137+sq(crease)),velvet);
        hit = vec4(silk,hit.a);
    }
    return crown(o,d,light,hit,tip.w,pose.w);
}
vec4 tassel(vec2 slope, vec3 ray, vec3 joint, vec3 top, vec4 old, float width, float bend, float seed, int i, vec3 across, vec3 up, float spatial, float motion) {
    vec2 p = joint.xy-slope*joint.z;
    vec3 v = top-joint;
    vec2 vel = v.xy-v.z*slope+vec2(0.0,bend);
    float sag = bend;
    if (spatial>0.0) {
        vec2 foot = vec2(dot(joint,across),dot(joint,up));
        vec2 drift = vec2(dot(v,across),dot(v,up)+bend*up.y);
        if (spatial>=1.0) {
            p = foot;
            vel = drift;
            sag = bend*up.y;
        } else {
            p = mix(p,foot,spatial);
            vel = mix(vel,drift,spatial);
            sag = bend*mix(1.0,up.y,spatial);
        }
    }
    float u = closestArc(p,vel,sag);
    vec2 gap = p+u*(vel-vec2(0.0,sag*u));
    float radius = length(gap);
    float dist = (joint.z+u*v.z)*flank(ray.z)/max(0.00001,abs(ray.z));
    if (spatial>0.0) {
        vec3 point = joint+u*(v+vec3(0.0,bend*(1.0-u),0.0));
        if (spatial>=1.0) { dist = dot(point,ray); }
        else { dist = mix(dist,dot(point,ray),spatial); }
    }
    if (dist<=mix(0.137,0.013,motion) || dist>=old.a || radius>1.81*width+0.009) { return old; }
    vec2 tangent = vel-vec2(0.0,2.0*sag*u);
    float side = flank(tangent.y*gap.x-tangent.x*gap.y);
    float x = side*radius/width;
    float footprint = max(0.00031,0.673*dist/resolution.y);
    if (rigChanged()) { footprint = max(0.00031,0.673*rigFov()*dist/resolution.y); }
    float grain = hashCell(ivec2(floor(vec2(371.0*u,19.71*x))));
    float r = 0.0049-0.0011*u;
    vec3 color = vec3(0.097,0.081,0.013)*(0.31+grain);
    float hair = 0.0;
    float sunward = sat(-x*0.51+0.57);
    if (i<80) {
        float cap = sqrt(sat(1.0-sq((u-0.899)*10.093)));
        r += 0.836*width*cap;
        hair = 0.0113*pow(grain,1.511);
        float ridge = 0.491+0.289*sq(cos(x*5.69+0.313*u));
        float tint = sat(0.371+0.61*grain+0.493*x);
        color = mix(vec3(0.057,0.039,0.007),vec3(0.199,0.207,0.033),tint)*ridge;
        color += vec3(0.271,0.039,0.007)*bell(x*9.31)*cap*grain;
        color += vec3(2.811,1.673,0.311)*smoothstep(0.711,1.117,radius/r)*grain;
    } else {
        float tip = smoothstep(0.29,0.47,u);
        float tuft = sqrt(sat(1.0-sq((u-0.673)*3.061)));
        float tier = u*(22.31+7.1*seed)+seed*7.39+0.31*side;
        float hull = smoothstep(0.09,0.56,fract(tier-0.43*abs(x)));
        r = (0.0039-0.0029*u)+tuft*width*(0.227+0.329*hull);
        float silk = abs(fract(tier-5.973*abs(x)-1.317*sq(x)+0.891*seed+0.071*grain)-0.5);
        float edge = (silk-0.051)*width*0.371;
        float awn = max(edge,(abs(x)-(1.519+0.231*grain)*tuft)*width);
        r = max(r,radius-awn);
        float lit = 0.071+0.69*sq(grain)+0.461*sunward+0.331*hull;
        color = mix(vec3(0.113,0.079,0.011),vec3(0.573,0.197,0.014),tip)*lit;
        color += vec3(3.31,1.79,0.591)*tip*(0.037+0.43*sq(sunward))*lit*sq(hull);
        color += vec3(3.171,1.731,0.571)*sq(grain)*smoothstep(0.491,0.871,abs(x));
    }
    float cover = (1.0-smoothstep(r-footprint,r+footprint+hair,radius))*smoothstep(mix(0.14,0.014,motion),mix(0.371,0.08,motion),dist);
    cover *= 1.0-smoothstep(7.4,9.041,abs(top.z));
    return vec4(mix(old.rgb,color,cover),mix(old.a,dist,step(0.5,cover)));
}
vec4 stalk(vec3 eye, vec3 ray, vec3 a, vec3 b, vec4 behind, float baseWidth, float headZ, float neck, float motion) {
    vec3 seg = b-a;
    vec3 perp = seg-ray*dot(seg,ray);
    vec3 p = a-eye;
    float u = sat(-dot(perp,p)/max(0.000001,dot(perp,perp)));
    vec3 pos = p+seg*u;
    float dist = dot(pos,ray);
    vec3 separation = ray*dist-pos;
    float r = length(separation);
    float taper = smoothstep(0.147,1.0,u);
    float width = mix(baseWidth,neck,taper);
    float pixel = max(0.0001,dist/resolution.y);
    if (rigChanged()) { pixel = clamp(dist*rigFov()/resolution.y,0.0001,0.032); }
    if (r > width+pixel+0.002 || dist >= behind.a || dist < mix(0.12,0.01,motion)) { return behind; }
    float fuzz = hashCell(ivec2(floor(vec2(411.0*u,159.0*separation.y))));
    float light = dot(separation,sun())/width;
    vec3 hue = mix(vec3(0.011,0.024,0.001),vec3(0.53,0.46,0.046),sq(sat(0.61+light)));
    float silk = 1.0-smoothstep(0.0053,0.0061,neck);
    float cover = 1.0-smoothstep(width-pixel,width+pixel+0.002*fuzz*(1.0-taper*silk),r);
    hue *= 0.43+0.71*fuzz;
    hue += vec3(0.91,0.527,0.113)*smoothstep(0.67,1.0,r/width)*sq(fuzz);
    vec3 straw = vec3(0.113,0.079,0.011)*(0.517+0.59*fuzz+0.19*clamp(light,-1.0,1.0));
    hue = mix(hue,straw,silk*smoothstep(0.413,0.971,u));
    hue *= mix(1.0,0.41+0.59*smoothstep(0.161,0.911,u),silk);
    cover *= smoothstep(mix(0.12,0.01,motion),mix(0.33,0.061,motion),dist)*(1.0-smoothstep(7.4,9.41,abs(headZ)));
    return vec4(mix(behind.rgb,hue,cover),mix(behind.a,dist,step(0.5,cover)));
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(valleyTex,0)));
    vec4 scene = texelFetch(valleyTex,pixel,0);
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec2 slope = ray.xy/max(ray.z,0.05);
    vec2 cell = floor(slope*vec2(32.0,48.0)+vec2(64.0,48.0));
    int face = 0;
    int passes = 2;
    float motion = 0.0;
    float spatial = 0.0;
    vec3 across = vec3(1.0,0.0,0.0);
    vec3 up = vec3(0.0,1.0,0.0);
    float reach = 1.571;
    if (rigChanged()) {
        motion = juneView();
        passes = 8;
        vec3 facing = ray;
        vec3 mag = abs(ray);
        if (mag.x>mag.z && mag.x>=mag.y) {
            face = 2;
            facing = ray.zyx;
        } else if (mag.y>mag.z) {
            face = 4;
            facing = ray.xzy;
        }
        if (facing.z<0.0) { face++; }
        vec2 size = vec2(32.0,16.0);
        vec2 tile = floor((0.5*facing.xy/abs(facing.z)+vec2(0.5))*size);
        cell = clamp(tile,vec2(0.0),size-vec2(1.0));
        // The plane perpendicular to the sight line carries the entire
        // projected awn, even when the eye is level with its bend.
        float horiz = length(ray.xz);
        if (horiz>0.000001) { across = vec3(ray.z,0.0,-ray.x)/horiz; }
        up = cross(ray,across);
        spatial = max(motion,1.0-smoothstep(0.5,0.66,ray.z));
        reach = 1.75;
    }
    vec4 crop = scene;
    vec4 verge = scene;
    float t = wave();
    for (int group = 0; group<passes; group++) {
        int layer = group%2;
        int bed = group/2;
        if (group==4) { verge = crop; }
        vec4 words = vec4(1048575.0);
        if (rigChanged()) {
            int panel = 6*bed+face;
            ivec2 origin = ivec2(32*(panel%4),16*(panel/4)+96*layer);
            words = texelFetch(binsTex,ivec2(cell)+origin,0);
        } else if (ray.z>0.0 && cell.x>=0.0 && cell.y>=0.0 && cell.x<128.0 && cell.y<96.0) {
            words = texelFetch(binsTex,ivec2(cell)+ivec2(0,96*(layer)),0);
        }
        for (int lane = 0; lane<4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j<20; j++) {
                if (bits==0u) { break; }
                int i = 80*layer+20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 head = texelFetch(plantsTex,ivec2(0,i),0);
                vec3 top = head.xyz-eye;
                if (!rigChanged() && (top.z*flank(ray.z)+1.57*head.w<0.0 || top.z*flank(ray.z)-1.57*head.w>crop.a*abs(ray.z)+0.191)) { continue; }
                vec4 mid = texelFetch(plantsTex,ivec2(2,i),0);
                vec4 foot = texelFetch(plantsTex,ivec2(3,i),0);
                vec3 joint = mid.xyz;
                vec3 root = foot.xyz;
                vec4 pose = texelFetch(plantsTex,ivec2(1,i),0);
                if (rigChanged()) {
                    vec4 shift = plantShift(foot,mid,head,eye.z,i,bed);
                    head = vec4(head.xyz+shift.xyz,shift.w);
                    joint += shift.xyz;
                    root += shift.xyz;
                    top = head.xyz-eye;
                    if (bed>=2) { pose.w = fract(pose.w+0.437); }
                }
                float neck = 0.0073;
                if (i>=60) { neck = 0.0049; }
                if (i>=80) { neck = 0.0039; }
                crop = stalk(eye,ray,root,joint,crop,0.0073,top.z,neck,motion);
                if (i<60) {
                    crop = stalk(eye,ray,joint,head.xyz,crop,0.0061,top.z,0.0061,motion);
                    vec3 offset = top-ray*dot(top,ray);
                    if (dot(offset,offset)<sq(reach*head.w)) {
                        vec4 blossom = poppy(eye,ray,head,pose,crop,t);
                        if (blossom.a<crop.a) {
                            float fade = smoothstep(mix(0.091,0.012,motion),mix(0.29,0.081,motion),blossom.a)*(1.0-smoothstep(7.13,9.03,abs(top.z)));
                            crop = vec4(mix(crop.rgb,blossom.rgb,fade),mix(crop.a,blossom.a,step(0.5,fade)));
                        }
                    }
                } else {
                    crop = tassel(slope,ray,joint-eye,top,crop,head.w,pose.x,pose.w,i,across,up,spatial,motion);
                }
            }
        }
    }
    if (rigChanged() && motion<1.0) {
        crop = vec4(mix(verge.rgb,crop.rgb,motion),mix(verge.a,crop.a,step(0.5,motion)));
    }
    return crop;
}

void main() { fragColor = draw(v_texCoord); }
