#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float palette;
uniform float light;
uniform float inclination;
uniform float precession;
uniform float corona;
uniform float incense;
uniform float polish;
uniform float dust;
uniform sampler2D sceneTex;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

float rnd(float j) {
    return hashCell(ivec2(vec2(j,87.0)));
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

float sq(float x) {
    return x*x;
}

vec2 unit(float a) {
    return vec2(cos(a),sin(a));
}

float box(vec2 p, vec2 h) {
    vec2 q = abs(p)-h;
    return min(max(q.x,q.y),0.0)+length(max(q,vec2(0.0)));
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

vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
}

vec3 film(vec3 c) {
    vec3 x = max(c,vec3(0.0));
    vec3 mapped = x*(x*2.51+vec3(0.03))/(x*(2.43*x+vec3(0.59))+vec3(0.14));
    return sqrt(clamp(mapped,vec3(0.0),vec3(1.0)));
}

vec3 sampleScene(vec2 pixel) {
    ivec2 size = textureSize(sceneTex,0);
    vec2 q = pixel*vec2(size)/resolution-vec2(0.5);
    vec2 f = fract(q);
    ivec2 i = clamp(ivec2(floor(q)),ivec2(0),size-ivec2(1));
    ivec2 j = clamp(ivec2(floor(q))+ivec2(1),ivec2(0),size-ivec2(1));
    return mix(mix(texelFetch(sceneTex,i,0).rgb,texelFetch(sceneTex,ivec2(j.x,i.y),0).rgb,f.x),
               mix(texelFetch(sceneTex,ivec2(i.x,j.y),0).rgb,texelFetch(sceneTex,j,0).rgb,f.x),f.y);
}

// The rose window is on the far wall. Turn the camera up slightly
// so the verticals converge as the eye moves down the aisle.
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

float roseView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    return vec3(0.35*(travel-0.5),-0.087+0.134*(altitude-0.5),1.0-0.96/(0.82+0.31*approach));
}

vec2 pitch() {
    return unit(0.096+0.014*(altitude-0.5));
}


// The two ends of the nave share the same bay spacing and glazing.
// Keep the wall and its reflection in one longitudinal frame.
vec3 aisleRay(vec2 pixel) {
    vec2 s = view(pixel)*rigFov();
    vec2 cs = pitch();
    vec3 axis = vec3(s.x,cs.x*s.y+0.96*cs.y,0.96*cs.x-cs.y*s.y);
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 eyePoint(vec2 pixel) {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),0.16);
    // Keep the dolly clear of the piers and the suspended instrument.
    float crossAisle = max(abs(eye.x)-0.18,0.0);
    eye.x = sign(eye.x)*(min(abs(eye.x),0.18)+crossAisle/(1.0+8.31*crossAisle));
    float lift = max(eye.y-0.23,0.0);
    eye.y = max(-0.171,min(0.23,eye.y)+lift/(1.0+4.61*lift));
    float pushZ = max(abs(eye.z)-0.56,0.0);
    eye.z = sign(eye.z)*(min(abs(eye.z),0.56)+pushZ/(1.0+3.38*pushZ));
    if (aisleRay(pixel).z<0.0) { eye.z = -eye.z; }
    return eye;
}

vec2 projectAt(vec3 pointOnWall, vec3 eye, vec2 pixel) {
    vec3 ray = pointOnWall-eye;
    if (aisleRay(pixel).z<0.0) { ray.z = -ray.z; }
    vec3 local = (viewMatrix * vec4(ray.x,ray.y,-ray.z,0.0)).xyz;
    vec2 cs = pitch();
    vec2 plane = vec2(local.x,cs.x*local.y+cs.y*local.z);
    float depth = max(0.001,cs.y*local.y-cs.x*local.z);
    return 0.5*resolution+(0.96/(depth*rigFov()*scaleView()))*plane;
}

vec2 nave(vec2 pixel) {
    if (rigChanged()) {
        vec3 axis = aisleRay(pixel);
        vec3 origin = eyePoint(pixel);
        return origin.xy+axis.xy*((1.0-origin.z)/max(0.001,abs(axis.z)));
    }
    vec2 s = view(pixel);
    vec2 cs = pitch();
    vec3 eye = eyePoint(pixel);
    vec2 ray = vec2(s.x,cs.x*s.y+0.96*cs.y)/max(0.08,0.96*cs.x-cs.y*s.y);
    return eye.xy+ray*(1.0-eye.z);
}
// Project a reflected world point back into the lit nave buffer.
vec2 project(vec3 pt, vec3 eye) {
    vec3 v = pt-eye;
    vec2 cs = pitch();
    vec2 s = vec2(v.x,cs.x*v.y-cs.y*v.z)/max(0.001,dot(v.yz,cs.yx));
    return 0.5*resolution+0.96*s/scaleView();
}

// A hit carries world depth, section radius, face orientation and coverage.
// Fold heights below the pavement across it. The reflected ray can then
// meet the very same stone as the direct ray, including the plinth.
vec4 drum(vec4 hit, vec3 chord, vec2 rise, vec2 band, float radius, float aa) {
    if (chord.y>radius+aa) { return hit; }
    float halfSpan = sqrt(max(0.0,sq(radius)-sq(chord.y)))*chord.z;
    float front = chord.x-halfSpan;
    if (front>=hit.x) { return hit; }
    float y = rise.x+rise.y*front;
    float h = abs(y);
    float dy = (2.0*step(0.0,y)-1.0)*rise.y;
    float cap = 0.0;
    if (h<band.x || h>band.y) {
        // The ray can still strike the annular ledge from above or below.
        if (abs(dy)<0.000001) { return hit; }
        float shift = (clamp(h,band.x,band.y)-h)/dy;
        if (shift<0.0 || shift>2.0*halfSpan || front+shift>=hit.x) { return hit; }
        front += shift;
        cap = -(2.0*step(0.0,dy)-1.0);
    }
    float mask = ink(chord.y-radius,aa);
    return vec4(front,radius,cap,max(mask,hit.w));
}

// A transverse arch is a pointed annulus extruded along the aisle.
// If the front is open, intersect its circular soffit or outer curve.
vec4 vault(vec4 hit, vec3 eye, vec3 ray, float bayZ, float aa) {
    float nearZ = bayZ-0.039;
    float thickness = 0.078;
    // At a crossing, begin at the lens or the springing line. The
    // near face of the arch can be behind the eye or below the impost.
    if (eye.z>bayZ-0.069 && rigChanged()) {
        nearZ = max(nearZ,eye.z);
        if (eye.y+ray.y*(nearZ-eye.z)<0.226) {
            if (ray.y<=0.0) { return hit; }
            nearZ = eye.z+(0.226-eye.y)/ray.y;
        }
        thickness = bayZ+0.039-nearZ;
        if (thickness<=0.0) { return hit; }
    }
    if (nearZ>=hit.x) { return hit; }
    vec2 wall = eye.xy+ray.xy*(nearZ-eye.z);
    // The two inside curves meet at a cusp. Solve each half when the
    // ray crosses the centre line within the thickness of the arch.
    vec2 v = vec2(abs(wall.x)+0.11,wall.y-0.226);
    if (eye.z>bayZ-0.069 && rigChanged()) { v.y = max(0.0,v.y); }
    if (v.y+max(0.0,thickness*ray.y)< -aa) { return hit; }
    float d = length(v)-0.494;
    if (abs(d)<0.042 && v.y>=0.0) {
        return vec4(nearZ,-0.494,0.0,1.0);
    }
    float outer = (2.0*step(0.0,d)-1.0);
    float radius = 0.494+0.042*outer;
    float k = dot(ray.xy,ray.xy);
    if (k<1e-7) { return hit; }
    float endX = wall.x+ray.x*thickness;
    float side = 2.0*step(0.0,wall.x)-1.0;
    for (int i = 0; i<2; i++) {
        vec2 center = vec2(side*wall.x+0.11,v.y);
        float b = center.x*side*ray.x+center.y*ray.y;
        float delta = b*b-k*(dot(center,center)-radius*radius);
        if (delta>0.0) {
            float dz = (-b-outer*sqrt(delta))/k;
            if (dz>=0.0 && dz<=thickness && nearZ+dz<hit.x && v.y+ray.y*dz>=0.0 && side*(wall.x+ray.x*dz)>=0.0) {
                return vec4(nearZ+dz,-radius,outer,ink(dz-thickness,aa));
            }
        }
        if (side*endX>=0.0) { break; }
        side = -side;
    }
    return hit;
}

vec4 bayHit(vec3 eye, vec3 ray, float bayZ, float aa) {
    vec4 hit = vec4(2.0,0.0,0.0,0.0);
    vec2 atBay = eye.xy+ray.xy*(bayZ-eye.z);
    float x = abs(atBay.x)-0.384;
    // Within a pier's depth interval the bay plane may lie behind the
    // eye. The eye is always between the two rows of shafts.
    bool crossing = eye.z>bayZ-0.069 && rigChanged();
    float pierSide = 2.0*step(0.0,atBay.x)-1.0;
    if (crossing) {
        pierSide = 2.0*step(0.0,ray.x)-1.0;
        x = pierSide*atBay.x-0.384;
    }
    float inv = inversesqrt(1.0+ray.x*ray.x);
    float across = abs(x)*inv;
    if (across<0.067+aa) {
        float mid = bayZ-x*pierSide*ray.x*inv*inv;
        vec3 chord = vec3(mid,across,inv);
        vec2 rise = vec2(eye.y+0.209-eye.z*ray.y,ray.y);
        hit = drum(hit,chord,rise,vec2(0.0,0.017),0.058,aa);
        hit = drum(hit,chord,rise,vec2(0.017,0.031),0.052,aa);
        hit = drum(hit,chord,rise,vec2(0.031,0.044),0.043,aa);
        hit = drum(hit,chord,rise,vec2(0.044,0.376),0.030,aa);
        // Engaged shafts are independent cylinders, including in the floor.
        if (across<0.039+aa) {
            for (int j = 0; j<8; j++) {
                float azimuth = float(j)*0.785398163;
                vec2 joint = unit(azimuth)*0.028;
                float depth = bayZ+joint.y;
                float side = pierSide;
                float q = x-joint.x+side*joint.y*ray.x;
                float center = depth-q*side*ray.x*inv*inv;
                vec3 cut = vec3(center,abs(q)*inv,inv);
                vec4 member = drum(hit,cut,rise,vec2(0.044,0.376),0.0096,aa);
                if (member.x<hit.x) { hit = vec4(member.xy,azimuth,max(hit.w,member.w)); }
                else if (abs(rise.x+rise.y*center)>=0.044 && abs(rise.x+rise.y*center)<=0.376) {
                    hit.w = max(hit.w,ink(cut.y-0.0096,aa));
                }
            }
        }
        hit = drum(hit,chord,rise,vec2(0.376,0.389),0.044,aa);
        hit = drum(hit,chord,rise,vec2(0.389,0.423),0.051,aa);
        hit = drum(hit,chord,rise,vec2(0.423,0.438),0.058,aa);
    }
    if (crossing) {
        // Test each side of the pavement separately: at grazing angles
        // the bay centre no longer identifies the visible half.
        float reach = bayZ+0.039-eye.z;
        float endY = eye.y+reach*ray.y;
        if (reach>0.0 && max(eye.y,endY)>=0.226) {
            hit = vault(hit,eye,ray,bayZ,aa);
        }
        if (reach>0.0 && endY<=-0.644) {
            vec3 mirrorEye = vec3(eye.x,-0.418-eye.y,eye.z);
            hit = vault(hit,mirrorEye,vec3(ray.x,-ray.y,1.0),bayZ,aa);
        }
    } else if (abs(atBay.y+0.209)+0.039*abs(ray.y)>=0.435 && x<0.13) {
        float halfSpace = (2.0*step(0.0,atBay.y+0.209)-1.0);
        vec3 origin = vec3(eye.x,halfSpace*(eye.y+0.209)-0.209,eye.z);
        hit = vault(hit,origin,vec3(ray.x,halfSpace*ray.y,1.0),bayZ,aa);
    }
    return hit;
}

float chainAngle(float t, float side) {
    return 0.074*sin(2.0*t+0.45*side)+0.016*sin(4.0*t-0.32*side);
}

vec2 suspensionPoint(float t, float side) {
    float swing = chainAngle(t,side);
    return 0.58*(vec2(0.484*side,0.781)+0.806*vec2(sin(swing),-cos(swing)));
}

// Cut the flutes, stone courses and gilt bands in local surface
// coordinates. Their silhouettes and highlights move at different rates.

float sat(float x) { return clamp(x,0.0,1.0); }

float marbleVeinField(vec2 uv, float seed) {
    float warp = fbm(uv * vec2(1.8, 1.3) + vec2(seed * 7.3, -seed * 4.1));
    float primary = abs(sin((uv.x * 4.6 + uv.y * 2.1 + warp * 4.2) * 3.14159));
    float veinA = exp(-sq(primary * 6.5));
    float secondary = abs(sin((uv.x * 9.2 - uv.y * 5.4 + warp * 6.5) * 3.14159));
    float veinB = exp(-sq(secondary * 9.5)) * 0.45;
    return sat(veinA + veinB);
}

vec3 masonry(vec4 hit, vec3 at, vec3 ray, float bayZ, float t, float aa) {
    float side = (2.0*step(0.0,at.x)-1.0);
    float h = abs(at.y+0.209);
    vec2 radial = vec2(abs(at.x)-0.384,at.z-bayZ);
    float phi = atan(radial.x,-radial.y+1e-7);
    float azimuth = phi;
    if (hit.y>0.0 && hit.y<0.013) {
        vec2 offset = 0.028*unit(hit.z);
        vec2 u = radial-offset;
        phi = atan(u.x,-u.y+1e-7);
    }
    vec3 normal = vec3(0.0);
    float flute = 0.0;
    float joint = 0.0;
    float trim = 0.0;
    float occ = 1.0;
    vec2 uv = vec2(0.039*azimuth,h);
    if (hit.y>0.0) {
        float top = hit.z;
        if (hit.y<0.013) { top = 0.0; }
        float f = 16.0*azimuth;
        float facing = abs(cos(phi)-side*ray.x*sin(phi))*inversesqrt(1.0+sq(ray.x));
        float resolved = smoothstep(1.5*aa,6.0*aa,0.011*facing);
        flute = (0.5+0.5*cos(f))*resolved;
        float bend = 0.096*sin(f)*resolved;
        joint = abs(fract(0.5+(h-0.044)*12.0482)-0.5)/12.0482;
        if (h<0.044 || h>0.376) {
            float band = min(abs(h-0.017),abs(h-0.031));
            band = min(band,min(abs(h-0.388),abs(h-0.423)));
            float lip = min(abs(h-0.436),abs(h-0.378));
            float fillet = min(abs(band-0.0023),lip);
            float arc = abs(fract(phi*5.092958)-0.5);
            float leaf = length(vec2(arc*0.014,h-0.406))-0.0062;
            float bead = length(vec2(0.009*arc,h-0.398))-0.0025;
            trim = glow(fillet,0.00124)+0.65*glow(leaf,0.00108)+0.63*glow(bead,0.001);
            flute *= 0.32;
            joint = band;
            bend = 0.18*sin(32.0*phi)*glow(h-0.406,0.016);
            float leafH = sat((h-0.388)/0.036);
            float lobe = abs(fract(2.54648*azimuth+smoothstep(0.328,0.73,leafH)*0.5)-0.5);
            float incision = abs(lobe-0.21-0.146*sin(20.1*leafH+lobe*5.0));
            float rib = glow(lobe,0.064)+0.64*glow(incision,0.056);
            float relief = smoothstep(0.0,0.08,leafH)*(1.0-smoothstep(0.78,0.99,leafH));
            occ *= 1.0-0.34*relief*glow(incision-0.097,0.077);
            trim += rib*relief*0.51;
            float tip = length(vec2(0.019*arc,0.43*(h-0.406)))-0.006;
            trim += 0.43*glow(tip,0.00074)+0.23*glow(bead-0.007,0.00071);
            occ *= 1.0-0.42*glow(leaf+0.0018,0.0011);
        }
        if (top==0.0) {
            normal = vec3(side*sin(phi+bend),0.0,-cos(phi+bend));
        } else {
            normal = vec3(0.0,top,0.0);
            uv = radial;
            joint = abs(hit.y-length(radial));
            flute = 0.0;
            trim = 0.53*glow(joint-0.0019,0.0011);
        }
        occ *= (0.43+0.57*smoothstep(0.0,0.048,h))*(1.0-0.52*glow(h-0.372,0.014));
    } else {
        vec2 v = vec2(abs(at.x)+0.11,h-0.435);
        float theta = atan(v.y,v.x);
        float offset = length(v)-0.494;
        if (hit.z==0.0) {
            float roll = offset*474.0;
            float slope = 0.38*sin(roll);
            normal = normalize(vec3(side*cos(theta)*slope,sin(theta)*slope,-1.0));
            flute = 0.5+0.5*cos(roll);
        } else {
            normal = vec3(side*cos(theta),sin(theta),0.0)*hit.z;
            offset = at.z-bayZ;
            flute = 0.5+0.5*cos(469.0*offset);
            occ = 0.61;
        }
        joint = abs(fract(theta*13.0+0.5)-0.5)*0.038;
        trim = 0.64*glow(abs(offset)-0.033,0.0013)+0.15*glow(offset,0.001);
        uv = vec2(0.49*theta,offset);
    }
    vec3 eyeDir = normalize(vec3(-ray.x,-ray.y*(2.0*step(0.0,at.y+0.209)-1.0),-1.0));
    vec3 towardRose = normalize(vec3(-at.x,0.312-h,1.0-at.z));
    float edge = sq(1.0-clamp(dot(eyeDir,normal),0.0,1.0));
    float moon = max(0.0,dot(towardRose,normal));
    float flame = max(0.0,dot(normal,normalize(vec3(-0.154*side,0.094-h,-0.097))));
    float gilding = pow(max(0.0,dot(normal,normalize(eyeDir+towardRose))),18.0);
    float pier = step(0.0,hit.y);
    float seed = bayZ*17.71+side;
    vec2 chart = vec2(0.9*radial.x+0.53*radial.y,h+0.68*radial.y);
    if (pier<0.5) { chart = uv; }
    float grit = noise2(chart*692.0+vec2(seed));
    float swirl = fbm(chart*vec2(29.0,17.0)+vec2(seed,-seed));
    float vein = marbleVeinField(chart*vec2(9.1,5.37)+vec2(0.034*swirl),seed);
    float fine = 0.248*glow(swirl-0.62,0.017);
    float silica = sat((0.73*vein+fine)*smoothstep(0.25,0.62,swirl)*sq(0.43+0.81*grit));
    vec3 marble = mix(vec3(0.014,0.021,0.031),vec3(0.121,0.139,0.155),silica);
    vec3 limestone = vec3(0.158,0.136,0.115)*(0.43+0.59*swirl+0.51*grit);
    vec3 base = mix(limestone,marble,pier)*(0.46+0.61*swirl+0.49*grit);
    vec3 skylight = mix(vec3(0.76,0.67,0.51),vec3(0.55,0.62,0.76),0.34+palette*0.31);
    vec3 back = vec3(0.96,0.703,0.38)*(0.72*moon+0.17*edge);
    vec3 candle = vec3(0.62,0.35,0.13)*sq(flame)*glow(h-0.081,0.113);
    vec3 c = base*(vec3(0.22,0.21,0.218)+(0.27+light)*(back+0.24*skylight)+candle);
    c *= (1.0-0.28*flute)*(0.58+0.42*smoothstep(0.0,0.0014,joint));
    float shine = pow(max(0.0,dot(normal,normalize(eyeDir+vec3(-0.66*side,0.52,0.14)))),33.0);
    c += skylight*pier*(0.011*edge+0.043*shine)*(0.29+0.71*light);
    // A hanging lamp throws a warm, moving reflection across the fluting.
    vec2 bob = suspensionPoint(t,side);
    vec3 delta = vec3(bob.x-at.x,bob.y+0.209-h,0.573-at.z);
    vec3 lamp = normalize(delta);
    float lit = max(0.0,dot(normal,lamp));
    float spec = max(0.0,dot(reflect(-lamp,normal),eyeDir));
    float heat = (0.7+0.24*sin(6.0*t-1.3*side)+0.09*sin(17.0*t+side))/(1.0+66.0*dot(delta,delta));
    c += vec3(0.153,0.064,0.014)*heat*lit*(0.089+0.86*pow(spec,23.0));
    c += vec3(0.298,0.171,0.058)*trim*(0.52+0.76*grit)*(0.31+0.33*flame+0.78*moon+1.82*gilding);
    c += vec3(0.61,0.573,0.421)*gilding*(0.042+0.075*light);
    return c*occ+vec3(0.013,0.012,0.011)*incense*bayZ;
}

vec2 spin(vec2 p, float a) {
    vec2 cs = unit(a);
    return vec2(dot(vec2(cs.x,-cs.y),p),dot(cs.yx,p));
}

vec3 brass(float s) {
    float f = clamp(s,0.0,1.0);
    return vec3(0.013,0.007,0.004)+vec3(0.41,0.198,0.061)*sq(f)+vec3(1.75,1.1,0.49)*sq(sq(sq(f)));
}
// Suspended censers in the side aisles. Sweep the smoke away from
// the brass as the bowls slow and reverse at the top of each swing.
vec3 thurible(vec3 base, vec2 p, float t, float a, float side) {
    float phase = 2.0*t+0.45*side;
    float swing = chainAngle(t,side);
    vec2 center = suspensionPoint(t,side)/0.58;
    vec2 q = p-center;
    if (abs(q.x)>0.192 || q.y< -0.116) { return base; }
    vec3 c = base;
    float heat = 0.61+0.34*sin(6.0*t-1.3*side)+0.11*sin(17.0*t+side);
    if (q.y>0.021 && q.y<0.511) {
        float height = q.y-0.025;
        vec2 v = vec2(q.x+0.11*sin(swing)-0.11*sin(0.084*sin(phase-4.0*height)),q.y);
        float plume = v.x+height*(0.19*cos(phase-3.0*height)+0.088*sin(22.0*height-4.0*t));
        float z = plume/(0.024+0.29*height);
        float fog = noise2(vec2(2.14*z+side,15.0*height)+0.62*unit(t*3.0));
        float trail = glow(z+0.74*(fog-0.5),0.286)*fog;
        trail *= smoothstep(0.0,0.021,height)*(1.0-smoothstep(0.11,0.436,height));
        c += vec3(0.159,0.208,0.362)*trail*incense*ink(abs(q.x)-0.126,0.05);
    }
    vec2 v = spin(q,-swing);
    float x = abs(v.x);
    float h = v.y;
    float chain = abs(x-0.002*sin(564.0*h+2.0*t));
    float sling = abs(x-0.031+0.31*h);
    float thread = min(max(chain-0.00158,abs(h-0.451)-0.359),max(sling-0.0012,abs(h-0.051)-0.049));
    float finial = length(v-vec2(0.0,0.099))-0.0064;
    float shine = 0.57+0.28*cos(508.0*h+2.0*t+side);
    c = mix(c,brass(shine),ink(min(thread,finial),a));
    float bowl = length(v*vec2(0.91,0.84))-0.028;
    float lip = max(x-0.039,abs(h)-0.004);
    float spire = max(x+0.54*h-0.024,-h);
    float point = length(v+vec2(0.0,0.034))-0.007;
    float shell = min(min(min(bowl,lip),spire),point);
    float flutes = sq(sin(351.0*v.x+1.91*sin(126.0*h)));
    float lit = 0.236+0.324*flutes+0.27*glow(v.x+0.008,0.004)+0.35*glow(shell+0.002,0.002);
    vec3 alloy = brass(lit);
    float lattice = abs(sin(312.0*v.x)-cos(297.0*h));
    float wick = ink(lattice-0.33,0.168)*ink(abs(h-0.012)-0.009,a);
    alloy += vec3(3.67,1.27,0.177)*wick*heat;
    c = mix(c,alloy,ink(shell,a));
    float halo = glow(length(q-vec2(0.0,0.014)),0.031)*ink(length(q)-0.074,0.036);
    return c+vec3(0.59,0.19,0.017)*halo*heat;
}

// Longitudinal arcade. The two inner reveal planes are thick enough
// to see the backs of the arches as the camera crosses the nave.
vec2 arcFrame(vec3 p) {
    float z = 0.181*(fract((p.z-0.211)/0.181)-0.5);
    return vec2(z,abs(p.y+0.209)-0.435);
}

float wallShape(vec3 p) {
    vec2 q = arcFrame(p);
    float outer = abs(abs(p.x)-0.384);
    float end = max(0.211-p.z,p.z-0.94);
    float hollow = 0.112-length(vec2(abs(q.x)+0.045,q.y));
    float opening = max(-q.y,hollow);
    float wall = max(outer-0.028,opening);
    float lintel = max(outer-0.036,abs(q.y-0.129)-0.005);
    float frame = max(outer-0.033,max(abs(hollow+0.006)-0.005,-q.y));
    float u = abs(fract(p.z*22.099447+0.337)-0.5)*0.04525;
    float bay = 0.025-length(vec2(u+0.009,max(0.0,q.y-0.16)));
    float triforium = min(q.y-0.136,bay);
    float cut = max(wall,triforium);
    return max(end,min(cut,min(frame,lintel)));
}

float arcadeDepth(vec3 eye, vec3 ray, float stopZ) {
    float startZ = max(0.211,eye.z+(0.348-(2.0*step(0.0,ray.x)-1.0)*eye.x)/max(abs(ray.x),0.00001));
    float nearest = startZ;
    if (eye.z< -0.211 && roseView()>0.0) {
        nearest = max(eye.z,eye.z+(0.348-(2.0*step(0.0,ray.x)-1.0)*eye.x)/max(abs(ray.x),0.00001));
    }
    float farthest = min(0.94,stopZ);
    if (nearest>=farthest) { return stopZ; }
    vec3 edge = eye+ray*(farthest-eye.z);
    if (max(abs(edge.y+0.209),abs(eye.y+0.209))<0.434) { return stopZ; }
    float factor = 0.98*inversesqrt(dot(ray,ray));
    for (int i = 0; i<40; i++) {
        if (abs(nearest)<0.211) { nearest = 0.211; }
        if (nearest>=farthest) { break; }
        vec3 p = eye+ray*(nearest-eye.z);
        float d = wallShape(vec3(p.xy,abs(p.z)));
        if (d<0.00017) { return nearest; }
        nearest += factor*d;
    }
    return stopZ;
}

vec3 arcadeColor(vec3 p, vec3 ray, float a) {
    vec2 q = arcFrame(p);
    vec3 e = vec3(0.00034,0.0,0.0);
    vec3 n = normalize(vec3(wallShape(p+e.xyy)-wallShape(p-e.xyy),wallShape(p+e.yxy)-wallShape(p-e.yxy),wallShape(p+e.yyx)-wallShape(p-e.yyx))+vec3(0.0000001));
    float groove = length(vec2(abs(q.x)+0.045,q.y))-0.112;
    float joint = abs(fract(atan(q.y,abs(q.x)+0.045)*13.0)-0.5);
    float lip = glow(groove-0.009,0.0012)+0.43*glow(groove-0.015,0.001);
    float strip = abs(fract(q.y*34.0)-0.5);
    float block = mix(joint,strip,smoothstep(0.017,0.04,groove));
    // A soffit spans the thickness of the arcade. Include this third
    // coordinate on the returns or each grain becomes a stripe.
    float reveal = smoothstep(0.19,0.87,1.0-abs(n.x));
    float across = abs(p.x)-0.384;
    vec2 bed = vec2(q.x+0.41*across,p.y+0.31*across);
    float stone = fbm(bed*vec2(45.0,68.0)+vec2(11.0*p.z));
    float grain = noise2((vec2(p.z,p.y)+vec2(0.81,0.57)*across)*717.0);
    float shade = smoothstep(0.0,0.037,across+0.031);
    block = mix(block,abs(fract(30.0*across+0.359)-0.5),reveal*0.81);
    vec3 limestone = vec3(0.135,0.108,0.079)*(0.35+0.72*stone+0.56*grain);
    limestone *= (0.63+0.37*smoothstep(0.01,0.09,block))*(1.0-0.711*reveal*shade);
    float edge = 1.0-sat(dot(n,-normalize(ray)));
    float window = 1.0-smoothstep(0.0,0.19,abs(q.y-0.15));
    float facing = sat(dot(n,normalize(vec3(-p.x,-0.25,1.0-p.z))));
    return limestone*(0.14+0.24*edge+0.46*facing+0.4*lip)*(0.53+0.88*light)+vec3(0.065,0.048,0.027)*window*glow(q.y-0.125,a+0.0012);
}

// Sunward window coordinates stay constant along a beam. Integrate
// through the air in front of the actual hit, including the paving.
float beam(vec3 at, float t) {
    float dx = 0.547-at.x;
    vec2 q = vec2(mix(at.z,abs(at.z),roseView()),at.y)+vec2(0.24+0.059*sin(t),0.60+0.053*cos(t))*dx;
    float bay = (q.x-0.095)/0.181;
    float u = fract(bay)-0.5;
    float mullion = smoothstep(0.018,0.097,abs(u));
    float opening = 1.0-smoothstep(0.298,0.454,abs(u)+sq(max(0.0,q.y-0.29)*5.9));
    float mask = smoothstep(0.119,0.268,q.y)*(1.0-smoothstep(0.353,0.517,q.y));
    mask *= smoothstep(0.166,0.45,q.x)*(1.0-smoothstep(0.83,1.09,q.x));
    // Project both diagonals of the leaded glass through the haze.
    float panes = abs(sin(14.3*u+63.1*q.y)*sin(14.3*u-63.1*q.y));
    float trace = 0.193+0.439*smoothstep(0.09,0.29,panes);
    trace *= 0.74+0.29*cos(43.0*q.y+sin(11.17*u));
    return mask*opening*mullion*trace;
}

vec3 lightInAir(vec3 eye, vec3 ray, float endZ, float t, float footprint) {
    float farZ = min(1.0,endZ);
    float span = max(0.0,farZ-eye.z);
    float width = span/12.0;
    float haze = 0.0;
    for (int k = 0; k<12; k++) {
        float z = width*(float(k)+0.5);
        vec3 p = eye+ray*z;
        float intensity = beam(p,t);
        haze += intensity*width;
    }
    vec3 shafts = vec3(0.671,0.479,0.231)*haze*incense*(0.23+0.95*light);
    float motion = roseView();
    float distanceScale = mix(1.0,length(ray),motion);
    shafts *= distanceScale;
    // Sparse suspended flecks share the world-space window mask. Each
    // layer uses its own velocity and parallax, with a finite depth stop.
    for (int j = 0; j<28; j++) {
        if (j>=7 && motion<=0.0) { break; }
        float k = float(j%7);
        float z = 0.173+0.119*k+0.022*sin(2.0*t+k*3.14);
        if (j>=7 && j<14) { z = -z; }
        float blend = mix(1.0,1.0/dot(ray,ray),motion);
        if (j>=14) {
            float d = -0.415+0.143*k+0.019*sin(t+k*4.8);
            float rate = ray.x;
            float start = eye.x;
            if (j>=21) { rate = ray.y; start = eye.y; d += 0.235; }
            if (abs(rate)<0.018) { continue; }
            z = eye.z+(d-start)/rate;
            blend = motion*sq(rate)/dot(ray,ray);
            k += 8.0;
        }
        if (z>=farZ || (z-eye.z)*distanceScale<=0.035) { continue; }
        vec3 p = eye+ray*(z-eye.z);
        vec2 sheet = p.xy;
        if (j>=14) { sheet = vec2(abs(p.z),p.y); }
        if (j>=21) { sheet = vec2(p.x,abs(p.z)); }
        float seed = rnd(k+39.0);
        float field = 17.0+9.0*seed;
        vec2 u = sheet*field+0.39*unit(t+5.0*seed)+0.18*unit(2.0*t+k);
        vec2 id = floor(u);
        float r = hashCell(ivec2(id+vec2(76.0,163.0)*k));
        if (r<0.65) { continue; }
        float theta = 73.0*r+2.0*t;
        vec2 centre = vec2(0.5)+0.283*unit(91.0*r)+0.086*unit(theta);
        float dist = length(fract(u)-centre);
        float aa = field*footprint*(z-eye.z)*distanceScale;
        float size = 0.009+0.012*sq(seed)+0.47*aa;
        float point = glow(dist,size)*ink(dist-0.081,0.035);
        float layerAlpha = blend*smoothstep(0.0,0.032,(farZ-z)*distanceScale)*smoothstep(0.035,0.103,(z-eye.z)*distanceScale);
        float sun = beam(p,t);
        float flash = 0.28+sq(0.5+0.5*sin(t*3.0+80.0*r));
        shafts += vec3(0.87,0.56,0.253)*point*dust*layerAlpha*flash*(0.021+2.13*sun)*(0.57+light);
    }
    return shafts;
}

// Reconstruct the lit opening at the reflected world point when its
// projection falls outside the camera image. Stone is composited afterwards.
vec3 reflectedOpening(vec3 wall, float t, float aa) {
    float x = abs(wall.x);
    float y = wall.y;
    float grain = noise2(vec2(x+wall.z,y)*vec2(112.0,83.0));
    vec3 stoneColor = vec3(0.087,0.072,0.054)*(0.36+0.56*grain);
    float a = clamp(aa,0.0018,0.009);
    if (x>0.347) {
        float along = (x-0.347)/0.2;
        if (x>=0.54699) { along = (1.0-abs(wall.z))/0.181; }
        float k = floor(along);
        float u = (fract(along)-0.5)*0.161;
        float d = max(length(vec2(abs(u)+0.077,max(0.0,y-0.106)))-0.132,-0.174-y);
        float tint = noise2(vec2(u,y)*vec2(195.0,117.0));
        if (y>0.234) {
            float upper = max(length(vec2(abs(u)+0.037,max(0.0,y-0.354)))-0.077,0.266-y);
            float rib = min(abs(u),abs(abs(u)-0.021));
            vec3 sky = mix(vec3(0.162,0.218,0.296),vec3(0.81,0.568,0.256),tint);
            return mix(stoneColor,sky*(0.24+light)*smoothstep(0.002,0.004,rib),ink(upper,a));
        }
        float leaf = length(vec2(abs(abs(u)-0.025)+0.064,max(0.0,y-0.089)))-0.086;
        float mullion = length(vec2(u,y-0.159))-0.014;
        float opening = ink(min(leaf,mullion),a);
        float jewel = sin(33.0*y+k+palette*4.0+cos(157.0*u));
        vec3 pane = mix(vec3(0.035,0.231,0.418),vec3(0.391,0.036,0.024),smoothstep(0.48,0.82,jewel));
        vec2 medallion = vec2(u,0.63*(y+0.017));
        float motif = min(abs(length(medallion)-0.043),abs(length(abs(medallion)-vec2(0.017))-0.017));
        float bar = min(abs(fract(y*15.0+0.5)-0.5)*0.067,abs(u));
        pane = (pane*0.53+vec3(0.61,0.485,0.359)*sq(tint))*(0.24+light)*opening;
        pane += vec3(1.17,0.71,0.171)*glow(motif,0.003)*(0.49+tint)*light;
        return mix(stoneColor,pane*(0.18+0.82*smoothstep(0.0007,0.0025,bar)),ink(d,a));
    }
    vec2 v = spin((wall.xy-vec2(0.0,0.103))/0.293,0.072*sin(2.0*t)+0.113*palette);
    float rho = length(v);
    if (rho>1.18) { return stoneColor; }
    float theta = atan(v.y,v.x+0.0000001);
    vec2 petal = unit((fract(theta*2.54647909+0.5)-0.5)*0.39269908)*rho;
    float heart = length(vec2(petal.x-0.583,abs(petal.y)+0.384))-0.475;
    float panel = 19.0*rho+0.29*sin(32.0*theta);
    vec3 radial = mix(vec3(0.022,0.105,0.365),vec3(0.49,0.05,0.02),smoothstep(0.31,0.67,0.54+0.33*sin(panel*0.93)+0.15*grain)*ink(heart,0.02));
    radial += vec3(1.0,0.62,0.24)*(glow(heart,0.026)+glow(rho-0.88,0.026)+glow(rho-0.25,0.085));
    radial *= (0.44+0.78*grain)*light;
    radial = mix(vec3(0.019,0.009,0.004),radial,smoothstep(0.13,0.18,rho));
    return mix(stoneColor,radial,ink(rho-1.0,0.031));
}

// Local bay coordinates measure distance to both groins and the
// ridge moulding. The crossing has a wider span than the nave bays.
vec4 vaultWeb(vec2 p) {
    float z = abs(p.y);
    float hz = 0.211;
    if (z>0.211) {
        hz = 0.0905;
        z = abs(fract((z-0.211)/0.181)-0.5)*0.181;
    }
    float x = abs(p.x);
    float u = min(1.0,x/0.384);
    float v = z/hz;
    float diagonal = abs(z-u*hz)*0.917;
    float ridge = min(0.731*x,0.79*z);
    float rib = min(diagonal,min(ridge,hz-z));
    float roof = 0.741-0.158*u*u+0.067*max(0.0,u*u-v*v)*(1.0-u*u);
    if (x>0.384) {
        float sideX = abs(x-0.4655)/0.0815;
        roof = 0.583+0.063*(1.0-sideX*sideX);
        rib = min(min(hz-z,abs(x-0.4655)),0.071*abs(sideX-v));
    }
    rib = min(rib,abs(x-0.384));
    float size = 0.037+0.036*step(0.13,hz);
    float r = length(vec2(x,z))/size;
    float flute = 0.0051*glow(rib-0.012,0.0032)+0.013*glow(rib,0.0077);
    float boss = size*(0.46*(1.0-smoothstep(0.21,1.07,r))+0.13*glow(r-0.81,0.161));
    return vec4(roof-flute-boss,rib,r,z);
}

// The ceiling is a continuous height field. Bound the directional
// slope to advance safely through the curved panels and projecting boss.
vec4 vaultCeiling(vec3 eye, vec3 ray, float stopZ, float aa) {
    float flip = 2.0*step(0.0,ray.y)-1.0;
    vec3 o = vec3(eye.x,flip*(eye.y+0.209)-0.209,eye.z);
    vec3 rd = normalize(vec3(ray.x,abs(ray.y),ray.z));
    if (rd.y<0.00001) { return vec4(0.0,0.0,0.0,2.0); }
    float dist = max(0.0,(0.553-o.y)/rd.y);
    float finishAt = min((0.743-o.y)/rd.y,(stopZ-eye.z)/rd.z);
    if (dist>=finishAt) { return vec4(0.0,0.0,0.0,2.0); }
    float rate = 0.92/(rd.y+2.93*abs(rd.x)+2.09*abs(rd.z));
    vec3 p = o+dist*rd;
    vec4 web = vaultWeb(p.xz);
    for (int i = 0; i<64; i++) {
        float delta = web.x-p.y;
        if (delta<0.000087) { break; }
        dist += delta*rate;
        if (dist>=finishAt) { return vec4(0.0,0.0,0.0,2.0); }
        p = o+dist*rd;
        web = vaultWeb(p.xz);
    }
    if (web.x-p.y>0.00074) { return vec4(0.0,0.0,0.0,2.0); }
    float px = clamp(aa*dist,0.00031,0.006);
    vec2 e = vec2(max(0.00061,px*0.41),0.0);
    vec3 n = normalize(vec3(vaultWeb(p.xz+e).x-vaultWeb(p.xz-e).x,-2.0*e.x,
                            vaultWeb(p.xz+e.yx).x-vaultWeb(p.xz-e.yx).x));
    vec2 q = vec2(p.x,web.w);
    float phi = atan(q.y,q.x+0.0000001);
    float rib = web.y;
    float r = web.z;
    float boss = ink(r-1.0,px*19.0);
    float raised = ink(rib-0.016,px);
    vec2 uv = vec2(p.x+0.71*clamp(p.x*3.91,-1.0,1.0)*(0.741-p.y),abs(p.z));
    float row = floor(uv.y*37.0);
    vec2 seam = abs(fract(uv*vec2(17.0,37.0)+vec2(0.5*row,0.0))-vec2(0.5));
    float joint = min((0.5-seam.x)/17.0,(0.5-seam.y)/37.0);
    float grain = noise2(uv*531.0);
    float stains = fbm(uv*vec2(27.0,36.0));
    float stone = (0.47+0.71*stains+0.29*grain)*(1.0-0.47*ink(joint-0.00077,px));
    float fall = 0.36+0.64*smoothstep(0.0,0.031,rib);
    vec3 panel = mix(vec3(0.061,0.047,0.031),vec3(0.041,0.057,0.089),0.33+0.42*palette);
    vec3 base = mix(panel*fall,vec3(0.133,0.103,0.071),raised)*stone;
    float weave = cos(8.0*phi);
    float leaf = length(vec2((r-0.51)*1.21,0.41*sin(4.0*phi)));
    float lobes = glow(leaf-0.249,0.061)+0.45*glow(leaf-0.117,0.037);
    float molding = glow(rib-0.012,0.0012)+0.37*glow(rib-0.004,0.0012);
    float bead = glow(r-0.832,0.044)+0.68*glow(r-0.977,0.029);
    float star = glow(r-0.219-0.051*weave,0.041)+glow(r,0.133);
    float gilt = mix(molding,bead+lobes+star,boss);
    base = mix(base,vec3(0.053,0.026,0.017)*(0.53+0.61*grain),boss);
    vec3 lamp = normalize(vec3(-0.34-p.x,-0.51,0.87-abs(p.z)));
    lamp.z *= clamp(31.0*p.z,-1.0,1.0);
    float lit = sat(dot(n,lamp));
    float shine = pow(sat(dot(n,normalize(lamp-rd))),19.0);
    vec3 gold = brass(0.31+0.41*lit+0.18*grain+0.31*shine);
    vec3 c = base*(0.43+0.61*lit+0.27*light);
    c += gold*gilt*(0.43+0.67*light);
    c += vec3(0.19,0.093,0.021)*raised*(0.13+0.31*grain)*(0.17+lit+shine);
    return vec4(c,p.z);
}


vec4 draw(vec2 pixel) {
    vec2 p = nave(pixel);
    float t = 6.2831853*fract(time);
    float a = scaleView();
    if (rigChanged()) { a *= rigFov(); }
    vec3 c = texelFetch(sceneTex,ivec2(pixel),0).rgb;
    vec3 eye = eyePoint(pixel);
    vec3 ray = vec3((p-eye.xy)/(1.0-eye.z),1.0);
    float wallZ = 1.0;
    if (abs(p.x)>0.547) { wallZ = eye.z+((2.0*step(0.0,p.x)-1.0)*0.547-eye.x)/ray.x; }
    float z = eye.z+(eye.y+0.209)/max(0.0001,-ray.y);
    vec2 floorPoint = vec2(eye.x+ray.x*(z-eye.z),z);
    float bayZ = 0.0;
    float filterWidth = 0.0;
    vec4 hit = vec4(2.0,0.0,0.0,0.0);
    // Piers never overlap along the nave axis. Stop at the first bay
    // that occludes the stained glass or its reflection.
    // Account for the bays behind the crossing as well as those facing the rose.
    int firstBay = 0;
    if (eye.z< -0.14 && roseView()>0.0) { firstBay = -5; }
    for (int i = firstBay; i<5; i++) {
        float row = 0.211+0.181*float(i);
        if (i<0) { row = -0.211+0.181*float(i+1); }
        if (row+0.069<eye.z) { continue; }
        if (row-0.067>wallZ) { break; }
        float aa = max(0.00004,a*(row-eye.z));
        vec4 test = bayHit(eye,ray,row,aa);
        if (test.x>eye.z && test.x<wallZ && test.w>0.0) {
            hit = test;
            bayZ = row;
            filterWidth = aa;
            break;
        }
    }
    float solidZ = min(hit.x,wallZ);
    float gallery = arcadeDepth(eye,ray,solidZ);
    bool screenHit = gallery<solidZ;
    if (screenHit) { solidZ = gallery; }
    vec3 at = eye+ray*(solidZ-eye.z);
    vec3 stone = vec3(0.0);
    if (screenHit) {
        stone = arcadeColor(vec3(at.xy,abs(at.z)),ray,a*(solidZ-eye.z));
        hit.w = 1.0;
    } else if (hit.w>0.0) { stone = masonry(hit,vec3(at.xy,abs(at.z)),ray,abs(bayZ),t,filterWidth); }
    if (roseView()>0.0) {
        vec4 ceilingHit = vaultCeiling(eye,ray,solidZ,a);
        if (ceilingHit.w>eye.z && ceilingHit.w<solidZ) {
            float coverage = roseView();
            hit.w = mix(hit.w,1.0,coverage);
            stone = mix(stone,ceilingHit.rgb,coverage/max(0.000001,hit.w));
            solidZ = mix(solidZ,ceilingHit.w,coverage);
            at = eye+ray*(solidZ-eye.z);
        }
    }

    if (z<solidZ) {
        float y = -at.y-0.209;
        float motion = roseView();
        // Keep the stone slabs fixed while the longitudinal tracing frame flips.
        vec2 paving = floorPoint;
        float floorSign = 1.0;
        if (rigChanged() && aisleRay(pixel).z<0.0) {
            paving.y = -paving.y;
            floorSign = -1.0;
        }
        vec2 slab = paving*vec2(7.0,11.0);
        vec2 uv = fract(slab)-vec2(0.5);
        float joint = 0.5-max(abs(uv.x),abs(uv.y));
        float n = fbm(slab*vec2(2.0,3.2));
        float marble = sq(sq(sin(n*13.0+slab.y)));
        float vein = marbleVeinField(paving*vec2(5.2,4.9),0.343);
        float grain = noise2(slab*38.0);
        float check = hashCell(ivec2(floor(slab)));
        float blur = (0.73+0.55*marble)*(1.19-polish)*(0.39+0.87*smoothstep(0.0,0.25,y));
        vec3 virtualPoint = vec3(at.x,-0.209+y,at.z);
        vec2 q = project(virtualPoint,eye);
        if (rigChanged()) { q = projectAt(virtualPoint,eye,pixel); }
        vec2 smear = vec2(3.7*(n-0.5),13.0*(marble-0.29))*blur;
        float screenWeight = 1.0;
        vec2 streak = vec2(0.0,14.0*blur);
        if (motion>0.0) {
            vec3 delta = virtualPoint-eye;
            vec3 probe = (viewMatrix*vec4(delta.x,delta.y,-floorSign*delta.z,0.0)).xyz;
            vec2 cs = pitch();
            float forward = cs.y*probe.y-cs.x*probe.z;
            vec2 up = vec2(viewMatrix[1].x,cs.x*viewMatrix[1].y+cs.y*viewMatrix[1].z);
            up /= max(0.08,length(up));
            float rollBlur = clamp(0.0011*resolution.y,0.13,0.86);
            smear = mix(smear,(up*smear.y+vec2(up.y,-up.x)*smear.x)*rollBlur,motion);
            streak = mix(streak,up*(14.0*blur*rollBlur),motion);
            vec2 rim = min(q,resolution-q)-abs(smear)-abs(streak);
            float inside = smoothstep(0.0,0.067*min(resolution.x,resolution.y),min(rim.x,rim.y));
            screenWeight = mix(1.0,inside*smoothstep(0.001,0.012,forward),motion);
        }
        vec3 mirror = vec3(0.0);
        if (screenWeight>0.0) {
            mirror = 0.56*sampleScene(q+smear);
            mirror += 0.22*sampleScene(q+smear+streak);
            mirror += 0.22*sampleScene(q+smear-streak);
        }
        if (screenWeight<1.0 && hit.w<1.0) {
            vec3 reflectedWall = reflectedOpening(virtualPoint,t,a*length(virtualPoint-eye));
            mirror = mix(reflectedWall,mirror,screenWeight);
        }
        mirror = mix(mirror,stone,hit.w);
        float litZ = mix(z,abs(z),motion);
        float grazing = pow(1.0-sat(-normalize(ray).y),4.0);
        float strength = (0.032+0.27*polish)*(0.43+0.84*grazing);
        vec3 slabColor = mix(vec3(0.014,0.017,0.021),vec3(0.081,0.086,0.089),vein*0.57);
        c = slabColor*(0.52+check*0.69)*(0.28+0.73*n+0.31*grain)+mirror*strength*(0.63+0.47*n);
        c += vec3(0.097,0.061,0.043)*beam(vec3(floorPoint.x,-0.209,litZ),t)*light*(0.29+1.13*n);
        // Project broken pools of ruby and cobalt through the marble
        // joints in perspective. The glass and sun move at separate rates.
        vec2 sun = vec2(0.243*sin(t+0.87),0.14*cos(t));
        vec2 floorUV = vec2(floorPoint.x*0.91,(litZ-0.52)*0.591)-sun;
        floorUV.x -= 0.31*floorUV.y;
        float rho = length(floorUV);
        float az = atan(floorUV.y,floorUV.x+1e-7);
        float rose = sin(8.0*az-2.0*t+0.39*sin(4.0*t));
        float pane = smoothstep(0.19,0.6,abs(rose))*glow(rho-0.193-0.048*sq(rose),0.058);
        float bevel = glow(rho-0.342,0.012)*sq(cos(24.0*az-3.0*t));
        vec3 glass = mix(vec3(0.279,0.027,0.011),vec3(0.011,0.093,0.364),smoothstep(-0.47,0.47,rose));
        c += glass*(0.076+0.269*light)*smoothstep(0.0,0.059,y)*(0.17+0.92*n)*(pane+bevel);
        c *= 0.22+0.78*smoothstep(0.003,0.024,joint);
        c += vec3(0.036,0.031,0.026)*glow(joint-0.009,0.003);
        // The cylindrical foot meets the marble at its own distance.
        float row = clamp(floor((litZ-0.211)/0.181+0.5),0.0,4.0);
        vec2 foot = vec2(abs(floorPoint.x)-0.384,litZ-0.211-0.181*row);
        float contact = max(0.0,length(foot)-0.058);
        vec2 spill = normalize(vec2(0.384,-1.0+0.181*row));
        vec2 shadow = foot-spill*clamp(dot(foot,spill),0.0,0.207);
        float umbra = ink(length(shadow)-0.058,0.045)*glow(length(foot),0.143);
        c *= 1.0-0.77*glow(contact,0.023)-0.21*umbra;
    } else {
        c = mix(c,stone,hit.w);
    }

    // Project each votive stand from its position on the marble. Fold its
    // light across that same contact point and respect foreground stone.
    for (int j = 0; j<18; j++) {
        if (j>=9 && eye.z>= -0.235) { break; }
        float k = float(j);
        float halfNave = 1.0;
        if (j>=9) { k = 17.0-k; halfNave = -1.0; }
        float r = rnd(k);
        // The censers hang from the middle arch, between rows of candles.
        float chainZ = halfNave*0.573;
        if (k==5.0 && solidZ>chainZ && eye.z<chainZ) {
            vec2 suspension = eye.xy+ray.xy*(chainZ-eye.z);
            vec2 bowlPos = vec2(suspension.x,abs(suspension.y+0.209)-0.209);
            vec3 brasswork = thurible(c,bowlPos/0.58,t,a*(chainZ-eye.z)/0.58,(2.0*step(0.0,suspension.x)-1.0));
            float amount = mix(0.071+0.23*polish,1.0,step(-0.209,suspension.y));
            c = mix(c,brasswork,amount);
        }
        float standZ = halfNave*(0.963-0.091*k);
        if (standZ>=solidZ || standZ<eye.z) { continue; }
        float depth = standZ-eye.z;
        vec2 pos = eye.xy+ray.xy*depth;
        vec2 q = vec2(abs(pos.x)-0.259-0.023*r,pos.y+0.209);
        if (abs(q.x)>0.085 || abs(q.y)>0.22) { continue; }
        float aa = a*depth;
        vec3 under = c;
        float reflected = step(q.y,0.0);
        q.y = abs(q.y);
        float h = 0.066+0.047*r;
        float phase = 13.0*t+17.4*r+2.3*(2.0*step(0.0,pos.x)-1.0);
        float stir = sin(phase)+0.49*sin(19.0*t-6.7*r);
        float flame = h+0.006+0.0027*stir;
        float bowl = h-0.017;
        float width = 0.00158+0.0109*glow(q.y,0.0038)+0.0078*glow(q.y-bowl,0.0036)+0.0038*glow(q.y-0.018,0.004);
        float stand = max(abs(q.x)-width,max(q.y-bowl,-q.y));
        float wick = box(q-vec2(0.0,h-0.009),vec2(0.0025,0.009));
        float polishLine = glow(q.x-0.42*width,width*0.23);
        vec3 candlestick = vec3(0.012,0.009,0.006)+vec3(0.337,0.141,0.051)*polishLine*(0.43+0.36*sin(q.y*673.0));
        c = mix(c,candlestick,ink(stand,aa));
        c = mix(c,vec3(0.41,0.214,0.094)*(0.42+0.38*glow(q.x,0.002)),ink(wick,aa));
        float height = q.y-flame;
        float flick = 0.0023*stir+0.002*sin(t*4.0+1.6*k)+0.001*sin(356.0*height-16.0*t);
        float bend = smoothstep(-0.006,0.019,height)*flick;
        float widthF = 0.41+0.55*smoothstep(0.0,0.022,height);
        float d = length(vec2(q.x-bend,height*widthF));
        float core = ink(d-0.0026,0.00184);
        c += vec3(1.53,0.361,0.046)*core;
        c += vec3(0.082,0.197,0.46)*glow(length(vec2(q.x,height+0.005)),0.00146);
        float flicker = 0.74+0.17*stir+0.079*sin(18.0*t+123.0*r);
        c += vec3(2.96,1.33,0.31)*flicker*(glow(d,0.00198)+0.0031*glow(d,0.013))*ink(d-0.06,0.027);
        c += vec3(0.086,0.033,0.007)*glow(length(vec2(q.x+0.58*flick,0.103*(q.y+h))),0.003)*flicker;
        // Pairs of branches grow out of the central stem. The side
        // candles are shorter and throw separate, time-varying glints.
        if (j%2==0 && abs(q.x)<0.056) {
            vec2 local = vec2(abs(q.x),q.y-bowl);
            float armU = sat((local.y+0.029)/0.022);
            float curve = smoothstep(0.0,1.0,armU);
            float section = 0.018*curve;
            float rod = max(abs(local.x-section)-0.00117,max(-0.029-local.y,local.y+0.007));
            float cup = length((local-vec2(0.018,-0.008))*vec2(0.68,1.46))-0.0037;
            float metal = glow(local.x-section-0.00057,0.00068);
            vec3 bronze = brass(0.226+0.34*metal+0.11*cos(armU*17.0));
            c = mix(c,bronze,ink(min(rod,cup),aa));
            float turn = phase+1.56*(2.0*step(0.0,q.x)-1.0);
            float small = box(local-vec2(0.018,-0.001),vec2(0.00195,0.0068));
            c = mix(c,vec3(0.33,0.168,0.069)*(0.62+metal),ink(small,aa));
            float lip = local.y-0.0094-0.0012*sin(turn);
            float flex = smoothstep(-0.0035,0.007,lip)*0.0016*sin(turn+324.0*lip);
            float flameD = length(vec2(local.x-0.018-flex,lip*0.53));
            float spark = 0.67+0.14*sin(turn)+0.083*cos(21.0*t+4.0*k);
            c += vec3(1.49,0.876,0.247)*spark*(ink(flameD-0.00179,aa)+glow(flameD,0.00169));
        }
        c = mix(under,c,(1.0-reflected*(0.951-0.14*polish))*ink(abs(q.y)-0.196,0.022));
    }
    c += lightInAir(eye,ray,min(z,solidZ),t,a);
    return vec4(film(c*1.12),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(gl_FragCoord.xy)); }
