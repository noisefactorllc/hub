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
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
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

float sat(float a) {
    return clamp(a,0.0,1.0);
}

float sq(float x) {
    return x*x;
}

vec2 unit(float a) {
    return vec2(cos(a),sin(a));
}

vec2 spin(vec2 p, float a) {
    vec2 cs = unit(a);
    return vec2(dot(vec2(cs.x,-cs.y),p),dot(cs.yx,p));
}

float sector(float a, float n) {
    return (fract(a*n*0.159154943+0.5)-0.5)*(6.2831853/n);
}

float ink(float d, float aa) {
    return 1.0-smoothstep(-aa,aa,d);
}

float glow(float r, float s) {
    return 1.0/(1.0+sq(r/s));
}

float angleOf(vec2 p) {
    return atan(p.y,p.x+1e-8);
}

float scaleView() {
    return max(1.0/resolution.y,1.12/resolution.x);
}

vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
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

vec3 brass(float s) {
    float f = sat(s);
    return vec3(0.013,0.007,0.004)+vec3(0.41,0.198,0.061)*sq(f)+vec3(1.75,1.1,0.49)*sq(sq(sq(f)));
}
// The carrier turns independently of the engraved scale. Its pinions
// roll on the scale's teeth. Compose the relative rotations in the
// carrier frame to keep the teeth in register as the axis precesses.
vec3 escapement(vec3 base, vec2 v, float t, float a) {
    float r = length(v);
    if (r<0.227 || r>0.343) { return base; }
    float theta = angleOf(v);
    float carrier = t+0.31*sin(2.0*t)+0.27*precession;
    float along = sector(theta-carrier,8.0);
    float axis = theta-along;
    vec2 hub = 0.287*unit(axis);
    vec2 p = v-hub;
    float rho = length(p);
    float roll = axis+6.0*(axis+t)-0.19634954;
    float phi = angleOf(p)-roll;
    float engraving = 0.59+0.23*cos(3.0*theta+t)+0.13*sin(9.0*theta-2.0*t);
    float pitch = cos(96.0*(theta+t));
    float spur = max(0.24-r,r-0.246-0.0034*clamp(1.66*pitch,-1.0,1.0));
    vec3 c = mix(base,vec3(0.003,0.002,0.001),ink(spur-0.0017,a));
    c = mix(c,brass(engraving+0.17*glow(spur,0.0016)),ink(spur,a));
    // Slender bows connect the jewel bearings. The links are open so
    // the moving patterns in the stained glass remain visible.
    float gap = abs(along);
    float bow = r-0.286+0.021*sin(8.0*gap);
    float link = max(abs(bow)-0.0021,gap-0.397);
    float rails = min(abs(r-0.333),abs(r-0.337));
    float pin = max(abs(r-0.308)-0.024,abs(gap-0.392699)*r-0.0018);
    float brace = min(link,min(rails-0.00104,pin));
    c = mix(c,vec3(0.004,0.003,0.002),ink(brace-0.0016,a));
    c = mix(c,brass(0.061+engraving+0.16*sin(48.0*theta)),ink(brace,a));
    if (rho<0.055) {
        float tooth = clamp(1.71*cos(16.0*phi),-1.0,1.0);
        float edge = rho-0.0407-0.0034*tooth;
        float spoke = abs(sector(phi-0.39*rho/0.041,6.0))*rho;
        float lattice = min(spoke-0.00195,min(rho-0.011,0.0317-rho));
        float part = max(edge,lattice);
        float bright = 0.55+0.17*cos(phi*3.0)+0.18*cos(theta*4.0)+0.13*tooth;
        float polishLine = glow(part+0.00138,0.00089);
        c *= 1.0-0.78*ink(part-0.003,0.0027);
        c = mix(c,brass(bright+0.38*polishLine),ink(part,a));
        float chamfer = min(abs(rho-0.0347),abs(rho-0.0097));
        c = mix(c,brass(0.63+0.24*cos(angleOf(p)-t)),ink(chamfer-0.00092,a));
        float spec = glow(length(p-vec2(-0.0021,0.0024)),0.00146);
        vec3 ruby = mix(vec3(0.32,0.009,0.008),vec3(0.006,0.214,0.291),0.5+0.5*cos(axis*4.0));
        c = mix(c,ruby+vec3(1.9,1.6,1.33)*spec,ink(rho-0.006,a));
    }
    return c;
}

vec3 globe(vec2 p, vec2 sunward, float r, float h) {
    vec2 u = p/r;
    vec3 n = vec3(u,sqrt(max(0.0,1.0-dot(u,u))));
    vec3 l = normalize(vec3(sunward,0.11));
    float sun = dot(n,l);
    float edge = 1.0-n.z;
    vec3 reflected = 2.0*n.z*n-vec3(0.0,0.0,1.0);
    float band = sin(reflected.y*18.0+h*4.0);
    float portal = glow(reflected.y-0.34,0.19)*sq(sin(6.0*reflected.x));
    float glint = sat(dot(l,reflected));
    vec3 jewel = vec3(0.005,0.006,0.013)+vec3(0.11,0.16,0.241)*portal;
    jewel += brass(sat(sun+0.04*band))*0.54+vec3(1.71,1.25,0.79)*sq(sq(sq(glint)));
    jewel += vec3(0.42,0.164,0.043)*sq(edge)*sat(sun+0.31);
    jewel += vec3(0.23,0.117,0.04)*glow(abs(u.y)-0.27,0.041)*sat(0.54+sun);
    float t = 6.2831853*fract(time);
    vec2 equator = spin(u,h*0.84+0.35*cos(2.0*t));
    float roll = 0.5+0.5*sin((h+3.0)*t+3.17*equator.x+8.7*equator.y);
    vec3 enamel = mix(vec3(0.28,0.033,0.008),vec3(0.015,0.142,0.226),0.5+0.5*cos(3.14*h));
    jewel += enamel*sat(0.49+sun)*(0.36+0.64*roll);
    jewel += vec3(0.46,0.291,0.069)*glow(abs(equator.y)-0.381,0.043)*sat(sun+0.38);
    return jewel;
}
vec3 orrery(vec3 under, vec2 v, float a, float t, vec2 sight, float relief, float motion) {
    vec3 c = under;
    float r = length(v);
    float theta = angleOf(v);
    // The scale rides on the outer collar, just behind the orbit stack.
    vec2 collar = v+sight*(0.26*relief);
    if (motion>0.0) {
        theta = angleOf(collar);
        r = length(collar);
    }
    float clock = theta+t;
    float major = r*abs(sector(clock,24.0));
    float minor = r*abs(sector(clock,144.0));
    float rim = min(abs(r-0.241),abs(r-0.222));
    float scaleBand = max(abs(r-0.2315)-0.009,0.0);
    float graduations = min(max(abs(r-0.231)-0.007,major-0.00131),max(abs(r-0.236)-0.003,minor-0.00068));
    float etched = abs(length(unit(sector(clock+0.1308997,24.0))*r-vec2(0.23,0.0))-0.004);
    float engraved = 0.48+0.22*cos(3.0*theta)+0.16*sin(11.0*clock)+0.09*cos(59.0*clock);
    c = mix(c,brass(0.41*engraved),ink(scaleBand-0.002,a));
    c = mix(c,brass(0.24+engraved),ink(min(graduations,etched-0.00058),a));
    c = mix(c,brass(engraved+0.35*glow(rim,0.0012)),ink(rim-0.0023,a));
    c += vec3(0.38,0.165,0.032)*glow(rim-0.00074,0.00044);
    if (motion>0.0) {
        theta = angleOf(v);
        r = length(v);
    }
    float limb = r-0.061;
    float ray = theta-0.54+2.0*t;
    if (r<0.184) {
        vec2 field = unit(theta)*vec2(21.0)+vec2(r*33.0)*unit(2.0*t);
        float wisps = fbm(field);
        float coronaFalloff = exp(-abs(limb)*(41.0-16.0*corona));
        c *= 1.0-0.91*glow(limb,0.064);
        c += vec3(2.07,0.791,0.178)*sq(wisps)*(0.31+corona)*coronaFalloff*ink(r-0.153,0.03);
        // Arching streams of plasma follow moving magnetic loops. Sweep
        // their footpoints along the black limb before the near orbits.
        float warp = 0.18*sin(theta*4.0+3.0*t)+0.16*sin(6.0*theta-2.0*t);
        float radius = 0.016+0.014*corona;
        float phase = theta-2.0*t+warp;
        vec2 local = unit(sector(phase,7.0))*r;
        float circle = length((local-vec2(0.057,0.0))*vec2(0.65,1.26));
        float braid = circle-radius*(0.45+0.59*wisps);
        float prominence = glow(braid,0.00166)+0.71*glow(braid+0.006,0.0013);
        float rise = 0.51+0.49*cos(38.0*theta-8.0*t+11.0*warp);
        float flare = (0.13+corona)*sq(wisps+0.23*rise)*ink(r-0.124,0.036);
        c += vec3(2.76,0.63,0.061)*prominence*flare;
        c += vec3(0.94,0.413,0.036)*sq(rise)*flare*glow(limb,0.029);

    }
    c = mix(c,vec3(0.0004,0.0006,0.0014),ink(limb,a));
    float bead = glow(1.0-cos(ray),0.0032);
    float flaring = (0.09+bead)*(0.31+corona);
    c += vec3(2.74,1.21,0.347)*(0.64+0.37*cos(ray))*glow(limb,0.00154);
    c += vec3(4.23,2.8,1.64)*flaring*glow(limb,0.0042);
    // Use the signed height of the projected orbit at each intersection.
    // The near half of a tilted rail can pass behind a closer planet.
    // A rim can cover a fraction of a pixel. Store premultiplied colour
    // and coverage together, including the outline around the brass.
    vec4 layers[8];
    float depths[8];
    int hits = 0;
    float eclipse = ink(limb,a);
    for (int i = 0; i<4; i++) {
        float k = float(i);
        float tilt = 0.22+0.45*inclination+0.154*sin((2.0+k)*t+1.4*k);
        float axis = t+1.27*k+0.91*precession+0.32*cos(2.0*t+1.36*k);
        float amplitude = sqrt(1.0-tilt*tilt);
        vec2 u = spin(v,-axis);
        float rad = 0.214-0.025*k;
        vec2 plane = vec2(u.x,u.y/tilt);
        float len = length(plane);
        float d = (len-rad)*max(len,0.001)/max(0.001,length(vec2(plane.x,plane.y/tilt)));
        // Intersect the sight line with the actual tilted rail. At grazing
        // incidence the projected ellipse collapses to a chord. Test both
        // branches of that chord instead of dividing by its vanishing area.
        if (motion>0.0) {
            vec2 shear = spin(sight,-axis)*(relief*amplitude);
            float crossY = tilt+shear.y;
            float lateral = sqrt(1.0+shear.x*shear.x);
            float x = u.x/lateral;
            float y = sqrt(max(0.0,rad*rad-x*x));
            vec2 right = vec2(1.0,shear.x)/lateral;
            vec2 up = vec2(-right.y,right.x);
            vec2 front = right*x+up*y;
            vec2 back = right*x-up*y;
            float edgeA = u.y-crossY*front.y;
            float edgeB = u.y-crossY*back.y;
            plane = front;
            if (abs(edgeB)<abs(edgeA)) { plane = back; }
            float chord = length(vec2(max(abs(x)-rad,0.0),min(abs(edgeA),abs(edgeB))));
            d = chord;
            if (abs(crossY)>0.012) {
                vec2 localRail = vec2(u.x-shear.x*u.y/crossY,u.y/crossY);
                float radiusAt = length(localRail);
                vec2 gradient = vec2(localRail.x,(localRail.y-shear.x*localRail.x)/crossY);
                float cone = (radiusAt-rad)*max(radiusAt,0.001)/max(0.001,length(gradient));
                float weight = smoothstep(0.012,0.064,abs(crossY));
                float rimSign = 2.0*step(0.0,cone)-1.0;
                d = mix(chord*rimSign,cone,weight);
                plane = mix(plane,localRail,weight);
            }
            u = vec2(plane.x,plane.y*tilt);
        }
        float wire = min(abs(d)-0.0015,abs(d-0.0045)-0.00047);
        float z = plane.y*amplitude;
        if (wire<0.001+a) {
            float sheen = 0.44+0.23*cos(41.0*u.x+1.6*k)+0.17*sin(88.0*u.y+t);
            float notch = abs(sector(angleOf(plane)+t,32.0))*rad;
            sheen += 0.19*glow(notch,0.00141);
            float fill = ink(wire,a);
            float outline = ink(wire-0.001,a)*(1.0-fill);
            vec3 metal = brass(sheen+0.41*glow(d+0.00065,0.0009));
            vec3 color = vec3(0.008,0.005,0.003)*outline+metal*fill;
            float visibility = 1.0-eclipse*step(z,0.0);
            layers[hits] = vec4(color,outline+fill)*visibility;
            depths[hits] = z;
            hits++;
        }
        float phi = (k+2.0)*t+1.7*k+0.38*sin(3.0*t+1.3*k);
        vec2 centreMoon = spin(unit(phi)*vec2(rad,rad*tilt),axis);
        vec2 offset = v-centreMoon;
        float radius = 0.013+0.0031*k;
        float depth = rad*sin(phi)*amplitude+sqrt(max(0.0,radius*radius-dot(offset,offset)));
        if (motion>0.0) {
            // Orthogonal impact in a basis perpendicular to this camera
            // ray gives a sphere silhouette and the nearer glass surface.
            float zMoon = rad*sin(phi)*amplitude;
            vec3 toEye = normalize(vec3(-sight,1.0));
            vec2 delta = offset-sight*(relief*zMoon);
            float along = dot(delta,toEye.xy);
            offset = delta-toEye.xy*(along/(1.0+toEye.z));
            float cap = sqrt(max(0.0,radius*radius-dot(offset,offset)));
            depth = zMoon+(cap-along)*toEye.z*mix(1.0,1.0/relief,motion);
        }
        if (length(offset)<radius+a) {
            float opacity = ink(length(offset)-radius,a)*(1.0-eclipse*step(depth,0.0));
            vec3 sphere = globe(offset,-normalize(centreMoon),radius,k);
            layers[hits] = vec4(sphere,1.0)*opacity;
            depths[hits] = depth;
            hits++;
        }
    }
    // Sort just the visible fragments, then composite from back to front.
    for (int j = 1; j<hits; j++) {
        float z = depths[j];
        vec4 layer = layers[j];
        int index = j;
        for (int m = j; m>0; m--) {
            if (depths[m-1]<=z) { break; }
            layers[m] = layers[m-1];
            depths[m] = depths[m-1];
            index = m-1;
        }
        depths[index] = z;
        layers[index] = layer;
    }
    for (int j = 0; j<hits; j++) {
        vec4 layer = layers[j];
        c = layer.rgb+(1.0-layer.a)*c;
    }
    vec2 spot = v-0.061*unit(0.54-2.0*t);
    c += vec3(1.58,1.01,0.47)*corona*glow(length(spot*vec2(0.089,1.0)),0.0017)*ink(r-0.21,0.02);
    return c;
}
vec4 draw(vec2 pixel) {
    vec2 p = nave(pixel);
    vec2 v = vec2(p.x+0.157*(travel-0.5),p.y);
    float a = scaleView();
    if (rigChanged()) { a *= rigFov(); }
    float t = 6.2831853*fract(time);
    vec3 c = texelFetch(sceneTex,ivec2(pixel),0).rgb;
    // Integrate shafts along lines to the clerestory.
    vec2 towardLight = (vec2(0.16*sin(t),0.33+0.061*cos(3.0*t))-p)*(0.84+0.29*approach)/a;
    vec3 shaft = vec3(0.0);
    float motion = roseView();
    vec3 axis = aisleRay(pixel);
    vec3 eye = eyePoint(pixel);
    vec2 sight = axis.xy*(motion/max(0.001,abs(axis.z)));
    float lightGate = 1.0;
    if (motion>0.0) {
        vec3 lightPoint = vec3(0.16*sin(t),0.33+0.061*cos(3.0*t),1.0);
        vec2 focusPoint = projectAt(lightPoint,eye,pixel);
        vec2 projected = (focusPoint-pixel)*(0.84+0.29*approach);
        towardLight = mix(towardLight,projected,motion);
        vec2 margin = min(focusPoint,resolution-focusPoint)/resolution;
        float inView = smoothstep(-0.57,0.04,min(margin.x,margin.y));
        float grazing = smoothstep(0.0,0.31,abs(normalize(axis).z));
        lightGate = mix(1.0,inView*grazing,motion);
    }
    float grain = hashCell(ivec2(floor(pixel)));
    for (int i = 0; i<15; i++) {
        vec2 pos = pixel+towardLight*((float(i)+grain)*0.048);
        ivec2 b = clamp(ivec2(pos),ivec2(0),ivec2(resolution)-ivec2(1));
        vec3 tap = texelFetch(sceneTex,b,0).rgb;
        if (motion>0.0) {
            vec2 margin = min(pos,resolution-pos);
            float support = smoothstep(0.0,3.0,min(margin.x,margin.y));
            tap *= mix(1.0,support,motion);
        }
        shaft += tap;
    }
    c += shaft*incense*0.029*lightGate;
    float scale = 0.87+0.016*sin(t)-0.037*approach;
    float extent = 0.338*scale;
    float ceiling = nave(0.976*resolution).y-extent;
    if (rigChanged()) {
        vec2 plane = view(0.976*resolution);
        vec2 cs = pitch();
        vec3 anchor = shotOrigin();
        ceiling = anchor.y+(1.0-anchor.z)*(cs.x*plane.y+0.96*cs.y)/max(0.08,0.96*cs.x-cs.y*plane.y)-extent;
    }
    float wanted = 0.128-0.084*(altitude-0.5)+0.021*sin(t*3.0);
    float top = 0.5*(wanted+ceiling-sqrt(sq(wanted-ceiling)+0.000196));
    float low = extent-0.201;
    float hub = 0.5*(top+low+sqrt(sq(top-low)+0.000121));
    v.y = p.y-hub;
    v.x += 0.026*sin(2.0*t+0.7);
    v /= scale;
    // Anchor the chain and the stepped brasswork at their own depths.
    // The wall is at unit z at both ends of the nave.
    vec2 hanger = v-sight*(0.011/scale);
    vec2 frame = v-sight*(0.017/scale);
    vec2 dial = v-sight*(0.060/scale);
    if (motion>0.0) {
        float distanceToDial = max(0.03,0.94-eye.z);
        float pixelWidth = distanceToDial/max(0.04,abs(axis.z));
        a *= mix(1.0,clamp(pixelWidth,0.04,3.2),motion);
    }
    float chain = abs(abs(hanger.x)-0.156);
    if (hanger.y>0.292) {
        float support = 1.0-motion*smoothstep(0.64,0.73,hanger.y*scale+hub);
        c = mix(c,brass(0.49+0.34*sin(hanger.y*610.0)),ink(abs(chain-0.00132)-0.00098,a)*support);
    }
    if (length(frame)<0.35) {
        c = escapement(c,frame,t,a/scale);
    }
    float reach = 0.259;
    if (motion>0.0) { reach += 0.049*length(sight)/scale; }
    if (length(dial)<reach) {
        c = orrery(c,dial,a/scale,t,sight,0.165/scale,motion);
    }
    return vec4(c,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
