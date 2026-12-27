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
uniform float curtain;
uniform float braid;
uniform float power;
uniform float beacon;
uniform float ripples;
uniform float wind;
uniform float snow;
uniform float focus;
uniform highp sampler2D mountainTex;
uniform highp sampler2D weatherTex;
out vec4 fragColor;

float phaseAngle() {
    return 6.28318530718*fract(time);
}

float zoom() {
    return mix(1.083,1.346,approach);
}

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

float rigDivide(float d) {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

float rigMotion() {
    float shift = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    float arc = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    arc = max(arc,length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0)));
    return smoothstep(0.0,0.76,max(shift,max(arc,abs(rigFov()-1.0))));
}

vec3 rigEye() {
    vec3 pos = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.8);
    // The authored horizon sits on the water. Leave the surface
    // gradually and retain a little clearance on low tracking moves.
    float under = min(0.0,pos.y);
    pos.y = max(0.0,pos.y)+rigMotion()*(0.31+0.43*exp(under*2.31));
    // Cross the snow banks above their trees. Follow the same
    // travel offset as the near shore and leave the channel clear.
    vec2 bank = pos.xz+vec2((travel-0.5)*1.16,0.0);
    float radius = length(bank);
    float coast = max(abs(bank.x)-1.36-0.204*abs(bank.y-0.84),-bank.y-4.29);
    float canopy = smoothstep(3.25,5.08,radius)*(1.0-smoothstep(11.45,13.5,radius));
    float ground = rigMotion()*(0.46+2.94*canopy)*smoothstep(-1.32,-0.24,coast);
    float lift = max(0.0,ground-pos.y);
    pos.y += lift*lift/(lift+0.032);
    // Rise over the roofs when crossing the island.
    float lateral = min(1.0,resolution.x/(1.14*resolution.y));
    vec2 q = (pos.xz-vec2(0.0,16.0))/(16.0*mix(1.083,1.346,approach));
    q.x += (-0.003+0.233*(travel-0.5))*lateral;
    float outerWall = 1.0-smoothstep(0.94,1.41,max(abs(q.x)/0.352,abs(q.y)/0.182));
    float keep = 1.0-smoothstep(0.0,1.0,length((q-vec2(0.037,0.062))/vec2(0.346,0.267)));
    float rise = max(0.0,outerWall*(0.217+0.337*keep)*16.0*mix(1.083,1.346,approach)-pos.y);
    pos.y += rise*rise/(rise+0.086);
    return pos;
}

vec3 rigRay(vec2 screenPos) {
    return rigDirection(vec3(screenPos * rigFov() + vec2(0.0,0.0),1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Intersect the program ray with each authored layer in its own depth plane.
vec2 rigAtDepth(vec2 screenPos, float distanceZ) {
    if (!rigChanged()) { return screenPos; }
    vec3 eyePos = rigEye();
    vec3 dir = rigRay(screenPos);
    float travelZ = (distanceZ*1.0-eyePos.z)/rigDivide(dir.z);
    if (travelZ<=0.0) { return vec2(8.0); }
    return (eyePos.xy+travelZ*dir.xy)/distanceZ-vec2(0.0,0.0);
}

vec2 rigDistant(vec2 screenPos) {
    if (!rigChanged()) { return screenPos; }
    vec3 dir = normalize(rigRay(screenPos));
    float horizontal = length(dir.xz);
    float azimuth = 0.0;
    if (horizontal>0.00001) { azimuth = atan(dir.x,dir.z); }
    vec2 dome = vec2(azimuth,dir.y/max(0.17,horizontal));
    float facing = dir.z/max(0.00001,horizontal);
    return mix(dome,dir.xy/max(0.081,dir.z),smoothstep(0.19,0.52,facing)*smoothstep(0.13,0.35,horizontal));
}

vec2 projectView(vec2 pixel) {
    float span = max(1.0,1.03*resolution.y/resolution.x);
    return (pixel-vec2(0.5,0.211+0.052*altitude)*resolution)*span/resolution.y;
}
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}


vec4 field(vec2 p) {
    vec2 g = fract(p)*512.0;
    ivec2 i = ivec2(floor(g));
    ivec2 j = (i+ivec2(1)) & ivec2(511);
    vec2 f = fract(g);
    return mix(mix(texelFetch(weatherTex,i,0),texelFetch(weatherTex,ivec2(j.x,i.y),0),f.x),
               mix(texelFetch(weatherTex,ivec2(i.x,j.y),0),texelFetch(weatherTex,j,0),f.x),f.y);
}

// Distance and half-span are in the same coordinates as the pixel footprint.
float inlay(float d, float radius, float pixel) {
    return (1.0-smoothstep(max(0.0,radius-pixel),radius+pixel,abs(d)))*min(1.0,1.6*radius/pixel);
}

// Keep the projected width inside the current tower cell. Only the central
// tower has room for external pinnacles and a full armillary sphere.
vec3 spire(vec2 q, float seed, float width, float height, float aa, vec3 back) {
    float x = q.x/width;
    float y = q.y/height;
    float dx = abs(x);
    float px = aa/width;
    float py = aa/height;
    bool high = height>0.30;
    float reach = 1.0-0.18*seed;
    if (high) { reach = 1.38; }
    if (dx>reach+px) { return back; }
    float eave = 0.556+0.118*seed;
    float bulb = smoothstep(0.16,0.81,fract(3.63*seed+0.25));
    float neck = 0.94-0.072*bulb;
    float enamel = smoothstep(0.34,0.76,fract(seed*6.129));
    if (high) {
        eave = 0.701;
        neck = 0.893;
        bulb = 1.0;
        enamel = 0.94;
    }
    float gallery = eave-0.164;
    float ph = phaseAngle();
    vec3 amber = vec3(2.18,0.816,0.21)*beacon;
    vec3 brass = vec3(0.5,0.224,0.058);
    vec3 ice = vec3(0.49,0.64,0.82);
    float r = 0.0;
    float blur = px;
    vec3 col = vec3(0.0);
    float detail = smoothstep(0.036,0.13,height)*smoothstep(3.0,11.0,width/aa);

    if (y>=neck) {
        // Turned finial. The balls are round in world space, even on squat roofs.
        float z = (y-neck)*height/width;
        if (!high && dx>0.23+px) { return back; }
        float tip = (1.0-neck)*height/width;
        float size = min(1.0,tip*0.67);
        float bulbA = length(vec2(x,z-0.24*size));
        float bulbB = length(vec2(x,z-0.63*size));
        float d = min(bulbA-0.126*size,bulbB-0.078*size);
        r = 0.012+0.046*max(0.0,1.0-z/tip);
        r = max(r,dx-d);
        r = max(r,0.23*size-1.26*z);
        float radial = clamp(x/max(r,0.021),-1.0,1.0);
        col = brass*(0.17+1.02*smoothstep(-0.21,0.67,radial))+amber*0.067;
        col += vec3(1.0,0.83,0.46)*inlay(radial-0.39,0.22,px/max(r,0.021));
        col += ice*0.91*inlay(x-0.048,0.028,px);
        col += amber*0.41*inlay(z-0.47*size,0.02,px);
        if (high) {
            // A fixed meridian and a tilted elliptical orbit share the needle.
            vec2 axis = vec2(x,z-1.16);
            float orbit = 0.54*sin(ph);
            vec2 tilt = vec2(cos(orbit),sin(orbit));
            vec2 ellipse = vec2(dot(axis,tilt),dot(axis,vec2(-tilt.y,tilt.x)));
            float hoop = 0.023-abs(length(axis)-0.325);
            float belt = 0.024-abs(length(ellipse*vec2(0.35,1.0))-0.157);
            float band = max(hoop,min(belt,0.458-abs(ellipse.x)));
            if (band>r-dx) {
                r = dx+band;
                col = brass*(0.95+0.67*tilt.x)+amber*0.20;
                col += ice*0.79*inlay(ellipse.x-0.19,0.079,px);
            }
        }
        if (y>1.0) { r = min(r,(1.0-y)*height/width); }
    } else if (y>=eave) {
        float t = (y-eave)/(neck-eave);
        float s = 1.0-t;
        // Turn a cubic profile about the axis. Its derivative controls
        // the outline filter and how much snow can settle on the metal.
        float waist = mix(0.94,0.55,bulb);
        float swell = 4.72*bulb;
        if (high) { waist = 0.65; swell = 5.92; }
        float scale = min(1.0,reach);
        r = 0.073+scale*s*s*(waist+swell*t);
        float slope = scale*s*(s*swell-2.0*(waist+swell*t))*width/(height*(neck-eave));
        blur = px*sqrt(1.0+slope*slope);
        if (dx>r+blur) { return back; }
        // Cylindrical projection bunches the ribs near the rim. Broaden the
        // filter there and resolve the fine lattice only on wider cupolas.
        float u = clamp(x/r,-0.999,0.999);
        float face = sqrt(max(0.0,1.0-u*u));
        float twist = (seed-0.42)*2.9;
        float longitude = asin(u)*2.23+twist*t;
        float f = blur*2.23/(r*max(face,0.24));
        float ridge = abs(fract(longitude+0.5)-0.5);
        float fade = 1.0-smoothstep(0.13,0.49,f);
        float carved = cos(6.2831853*longitude)*fade;
        float flute = inlay(ridge,0.053,f);
        // A travelling specular line follows the normal of the embossed metal.
        float reflected = u-0.30-0.26*travel+0.159*fade*sin(6.2831853*longitude);
        float sheen = exp(-28.0*reflected*reflected);
        float lum = 0.18+0.60*smoothstep(-0.56,0.59,u)+0.55*sheen;
        float frost = 0.21+0.79*smoothstep(-0.45,0.55,-slope);
        vec3 metal = mix(vec3(0.032,0.165,0.21),vec3(0.024,0.094,0.127),enamel);
        col = metal*lum*(0.86+0.46*carved);
        col += ice*lum*(0.12+0.66*sheen)*frost;
        col += vec3(0.09,0.63,0.56)*power*exp(-58.0*(u+0.84)*(u+0.84))*frost;
        col += ice*(0.09+0.35*frost)*inlay(face,0.27,0.17);
        // Interlaced gilt wire on the large domes, scalloped silver on the others.
        float course = t*6.0;
        float lattice = abs(fract(course)-0.5)-ridge;
        float weave = detail*inlay(lattice,0.035,f+py*6.0/(neck-eave));
        float scallop = fract(course*1.5+0.86*ridge*ridge);
        col *= 0.81+0.19*mix(scallop,1.0,max(enamel,1.0-fade));
        col += ice*frost*(1.0-enamel)*detail*inlay(scallop-0.78,0.054,f+py*9.0/(neck-eave));
        vec3 trim = mix(ice*0.79,brass+amber*0.062,enamel);
        col += trim*(flute*(0.16+0.56*lum)+weave*0.3*enamel);
        col += vec3(1.21,1.05,0.72)*sheen*flute*frost;
        col += amber*(0.146*exp(-28.0*t)+0.036*flute);
        float grating = inlay(t-0.054-0.048*ridge,0.012,py/(neck-eave));
        col += (ice*0.72+brass*enamel)*grating;
        col += ice*0.46*inlay(t-0.022,0.009,py/(neck-eave));
    } else if (y>gallery) {
        // The open gallery above the balcony has a pointed central arch.
        float v = (y-gallery)/(eave-gallery);
        float pv = py/(eave-gallery);
        r = mix(0.61,0.53,bulb)*reach;
        float pier = r;
        float arch = max(dx-0.62*pier,(v-0.87)*0.97+0.79*dx*dx+0.29*dx);
        float opening = (1.0-smoothstep(-px,px,arch))*smoothstep(0.04,0.11,v);
        float rim = inlay(arch-0.054,0.026,px);
        float cap = smoothstep(0.81,0.945,v);
        r += (0.88*reach-r)*cap;
        r += 0.049*(1.0-smoothstep(0.03,0.14,v));
        col = vec3(0.012,0.041,0.075)*(0.78+0.86*smoothstep(-0.10,0.08,x));
        float gleam = 0.46+0.29*smoothstep(-0.2,0.1,x)+0.41*sin(x*14.0);
        col += (brass*rim+ice*inlay(dx-pier*0.88,0.041,px))*gleam;
        col += brass*0.7*inlay(dx-pier*0.856-0.016*cos(v*54.0),0.019,px);
        col += amber*0.045*exp(-22.0*abs(arch));
        float teeth = 0.54+0.46*detail*cos(x*34.0);
        col += amber*(0.057+0.16*teeth)*inlay(v-0.893,0.027,pv);
        col += ice*inlay(1.0-v,0.032,pv)*(0.64+0.48*gleam);
        col += brass*(0.45+gleam)*inlay(0.94-v,0.014,pv);
        col *= 0.52+0.48*smoothstep(0.0,0.086,abs(v-0.833));
        vec3 glass = vec3(0.0);
        float lamp = exp(-4.2*(dx+1.63*abs(v-0.34)));
        if (!high) {
            glass = back*0.34+amber*0.012;
            float frame = inlay(dx-0.29*pier,0.032,px);
            glass *= 1.0-0.76*frame;
            float pulse = (0.51+0.46*enamel)+0.13*cos(ph*2.0+seed*29.0);
            glass += amber*pulse*(0.38*lamp+0.07)*(1.0-0.85*frame);
            glass += amber*pulse*inlay(dx+0.41*abs(v-0.36),0.096,px)*smoothstep(0.2,0.8,detail);
            glass += brass*inlay(x,0.014,px);
            float screen = abs(fract(v*4.0)-0.5)-dx*1.29;
            glass += ice*0.39*detail*inlay(screen,0.029,1.29*px+4.0*pv);
        } else {
            // Fold two rotated squares into a pierced rose. Its brass plumb
            // weight traces a short pendulum arc from the lower point.
            float z = (v-0.57)*(eave-gallery)*height/width;
            vec2 a = abs(vec2(x,z));
            float star = min(max(a.x,a.y),(a.x+a.y)*0.70710678);
            float ring = length(a);
            glass = back*0.80+amber*(0.012+0.26*lamp);
            glass += (brass+amber*0.19)*inlay(star-0.223,0.024,px);
            glass += (ice+brass)*0.48*inlay(ring-0.331,0.016,px);
            float spoke = min(min(a.x,a.y),abs(a.x-a.y)*0.70710678);
            float ray = inlay(spoke,0.017,px)*smoothstep(0.15,0.26,ring);
            glass += brass*ray*smoothstep(-0.35,-0.30,z);
            glass += ice*0.48*inlay(ring-0.141,0.013,px);
            glass += amber*0.67*inlay(ring,0.081,px);
            float angle = (0.046+0.064*wind)*sin(ph*4.0);
            vec2 pivot = vec2(x,z+0.32);
            float drop = dot(pivot,vec2(sin(angle),-cos(angle)));
            float cord = dot(pivot,vec2(cos(angle),sin(angle)));
            float chain = inlay(cord,0.017,px)*smoothstep(0.0,0.09,drop);
            chain *= 1.0-smoothstep(0.61,0.69,drop);
            glass += brass*chain;
            glass += amber*0.87*inlay(abs(cord)+0.51*abs(drop-0.57),0.10,px);
        }
        col = mix(col,glass,opening);
        if (high) {
            // Side pinnacles stand free of the drum.
            float needle = abs(dx-1.126);
            float fin = 0.006+0.123*(1.0-smoothstep(0.10,0.53,v));
            fin += 0.055*inlay(v-0.134,0.015,pv);
            float side = max(fin-needle,0.061-length(vec2(needle,(v-0.51)*2.52)));
            // An ogee brace leaves a sliver of sky beneath each pinnacle.
            float curve = 1.126-0.43*smoothstep(0.16,0.85,v);
            float rib = 0.027-abs(dx-curve);
            side = max(min(side,(0.65-v)*1.4),rib);
            if (side>r-dx) {
                r = dx+side;
                col = brass*(0.23+0.76*gleam)+ice*inlay(needle,0.024,px);
                col += amber*0.18*inlay(v-0.13,0.02,pv);
            }
        }
    } else {
        // Recessed ogival windows, faceted piers and a stepped, corbelled balcony.
        float v = (gallery-y)*height/width;
        float shell = mix(0.81,0.604,smoothstep(0.0,gallery,y))*reach;
        float steps = 0.11*(1.0-smoothstep(0.41,0.49,v));
        steps += 0.17*(1.0-smoothstep(0.17,0.46,v));
        r = shell+reach*(steps+0.095*inlay(v-0.16,0.077,px));
        if (dx>r+px) { return back; }
        float u = x/shell;
        float facet = smoothstep(-0.13,0.0,u)+0.55*smoothstep(0.59,0.68,u);
        vec2 stone = field(q*vec2(53.0,128.0)).rb;
        col = vec3(0.024,0.038,0.067)*(0.54+facet)*(0.59+0.74*stone.x);
        float rows = max(1.0,floor(gallery*height/(width*1.21)+0.5));
        float row = (1.0-y/gallery)*rows;
        float cell = u*(2.5+smoothstep(0.075,0.086,height));
        float a = abs(fract(cell+0.5)-0.5);
        float b = fract(row);
        float windowD = max(a-0.295,max(0.158-b+0.74*a*a+0.49*a,b-0.78));
        float h = hashCell(ivec2(vec2(floor(cell+0.5)+seed*211.0+11.0,floor(row))));
        float light = (0.008+0.66*smoothstep(0.34,0.85,h))*(0.77+0.23*sin(h*49.0+ph*2.0));
        float pane = 1.0-smoothstep(-px*2.3,px*2.3,windowD);
        pane *= (0.79+0.38*stone.x)*(0.63+0.37*b);
        col *= 0.70+0.30*smoothstep(0.0,0.28,a);
        col += brass*0.38*detail*inlay(a-0.47,0.023,px*2.3);
        pane *= 1.0-detail*0.59*inlay(a,0.021,px*2.2);
        col += amber*light*pane*(1.0-0.7*detail*inlay(b-0.61,0.019,px));
        col += brass*0.48*detail*inlay(windowD-0.071,0.038,px*2.4);
        col += ice*(0.20+0.18*facet)*inlay(abs(u)-0.945,0.043,px);
        col += ice*(0.095+0.12*stone.x+0.15*facet)*inlay(b-0.91,0.027,px);
        if (v<0.74) {
            float scallop = abs(fract(x*3.6)-0.5);
            float corbel = v-0.35-0.49*scallop*scallop-0.16*scallop;
            vec3 carved = vec3(0.025,0.055,0.084)*(0.62+facet);
            carved += brass*inlay(corbel,0.038,px);
            carved += amber*(0.058+0.20*scallop)*inlay(v-0.261,0.032,px);
            carved += ice*inlay(v-0.109,0.047,px)*(0.42+stone.y*0.43+facet*0.25);
            carved *= 0.55+0.45*smoothstep(0.03,0.20,abs(v-0.18));
            col = mix(col,carved,1.0-smoothstep(-px,px,corbel));
        }
    }
    float tip = length(q-vec2(0.0,height));
    float cover = smoothstep(-blur,blur,r-dx);
    return mix(back,col,cover)+amber*0.78*exp(-tip*820.0);
}

// Intersect a rounded granite core with oblique fracture planes. The
// snow line follows their inclination and recedes at the wet undercut.
vec4 graniteBlock(vec2 p, float seed, float aa) {
    vec2 v = vec2(p.x+(0.44*seed-0.2)*p.y,p.y+(0.59*seed-0.25)*p.x);
    if (max(abs(v.x),abs(v.y))>1.16) { return vec4(0.0); }
    vec2 sc = v+vec2(seed*9.7,seed);
    vec3 vent = field(sc*vec2(0.29,0.26)).rgb;
    vec3 seam = field(sc*vec2(0.64,0.49)).rgb;
    vec2 a = v+0.21*(vent.rg-vec2(0.5))+0.106*(seam.rg-vec2(0.5));
    float core = 1.0-dot(a*a,a*a);
    float edge = max(-core*0.28,dot(abs(a),vec2(0.81,0.66))-1.08);
    if (edge>=aa) { return vec4(0.0); }
    float depth = sqrt(max(0.0,core));
    vec3 n = vec3(2.0*a*a*a,depth);
    vec3 front = vec3(0.97-1.91*seed,0.47-0.86*seed,1.0);
    float z = 0.72-dot(front.xy,a);
    if (z<depth) { depth = z; n = front; }
    vec3 top = vec3(0.98*seed-0.48,1.0,0.52);
    z = (0.9-dot(top.xy,a))/top.z;
    if (z<depth) { depth = z; n = top; }
    vec3 cut = vec3(sign(a.x),0.44*(seed-0.8),0.46);
    z = (0.95-dot(cut.xy,a))/cut.z;
    if (z<depth) { depth = z; n = cut; }
    edge = max(edge,-0.63*depth);
    n = normalize(n+vec3(0.49*(vent.rg-vec2(0.5)),0.001));
    float sunlight = smoothstep(-0.38,0.73,dot(n,vec3(0.77,0.56,0.27)));
    vec2 fracture = field(sc*vec2(1.26,0.95)+vec2(0.047*depth)).rg;
    float mica = 0.058+0.56*seam.r+0.75*fracture.x+0.26*vent.g;
    float fissure = smoothstep(0.0,0.13,abs(fracture.y-0.5));
    float flake = smoothstep(0.64,0.83,0.74*fracture.x+0.31*seam.r);
    float shelf = smoothstep(0.298,0.56,n.y+0.9*a.y+0.62*(seam.g-0.5)+0.64*(fracture.x-0.5));
    shelf = max(shelf,smoothstep(0.53,0.79,a.y+0.18*(vent.g-0.5)));
    vec3 rock = mix(vec3(0.009,0.016,0.026),vec3(0.096,0.117,0.147),sunlight)*mica*(0.49+0.51*fissure);
    vec3 coat = mix(vec3(0.084,0.149,0.237),vec3(0.45,0.58,0.72),sunlight)*(0.67+0.34*vent.r+0.2*seam.r);
    vec3 color = mix(rock,coat,max(shelf,flake*0.6));
    color *= (0.44+0.56*smoothstep(-0.94,-0.38,a.y))*(0.62+0.38*smoothstep(0.0,0.42,depth));
    float snowLap = 1.0-smoothstep(-0.83,-0.29,a.y+0.36*(seam.r-0.5));
    color = mix(color,coat*0.82,snowLap);
    return vec4(color,1.0-smoothstep(-aa,aa,edge));
}

// The same battered stone courses wrap the curved towers and the straight curtain.
vec3 coursing(vec2 uv, float side, float aa) {
    vec2 joint = uv*vec2(89.0,191.0);
    joint.x += 0.5*floor(joint.y);
    vec2 gap = abs(fract(joint)-vec2(0.5));
    float lime = max(inlay(gap.y-0.47,0.064,aa*191.0),inlay(gap.x-0.46,0.039,aa*89.0));
    float lichen = hashCell(ivec2(floor(joint)+vec2(311.0)));
    vec2 flake = field(uv*vec2(15.3,24.1)).rb;
    vec3 rock = mix(vec3(0.019,0.027,0.044),vec3(0.14,0.18,0.21),side);
    return rock*(0.3+0.37*lichen+0.61*flake.r+0.33*flake.g)*(1.0-0.42*lime);
}

// The window head is the intersection of two displaced arches.
float lancet(vec2 uv, float radius, float rise) {
    return max(-uv.y,length(vec2(abs(uv.x)+0.62*radius,max(0.0,uv.y-rise)))-1.62*radius);
}

vec3 hall(vec2 p, float span, float aa, float salt, vec3 back) {
    float run = span*(1.46-0.265*(travel-0.50));
    float foot = max(-span-p.x,p.x-span-run);
    if (foot>aa || p.y>1.52*span || p.y < -2.63*span) { return back; }
    float side = max(0.0,p.x-span)/run;
    float rake = 0.28*side*span;
    float rise = p.y-rake;
    float peak = 1.08*span;
    float top = peak+min(0.0,1.08*p.x)-1.08*max(0.0,p.x-run);
    top += 0.28*span*clamp(p.x/run,0.0,1.0);
    vec3 dust = field(p*vec2(14.3,23.7)+vec2(salt)).rgb;
    top += 0.003*(dust.g-0.5);
    float shell = max(foot,p.y-top);
    float fill = 1.0-smoothstep(-aa,aa,shell);
    if (fill<=0.0) { return back; }
    float gable = 1.08*(span-abs(p.x));
    float slope = min(1.0,max(0.0,side*320.0));
    vec3 col = coursing(vec2(p.x,rise),0.117+0.41*slope,aa);
    vec3 frost = vec3(0.55,0.68,0.83);
    float eave = max(gable,0.0);
    float below = eave-rise;
    if (below<0.003) {
        float rib = abs(fract((p.x+rise*0.93)*137.0)-0.5);
        float tile = abs(fract(rise*200.0)-0.5);
        float coat = smoothstep(0.49,0.69,dust.r+0.16*dust.g-0.43*max(0.0,0.14-rib));
        vec3 slate = vec3(0.025,0.065,0.083)*(0.84+0.61*tile);
        col = mix(slate,frost,coat*(0.25+0.59*dust.r));
        col += frost*(0.34*inlay(rib,0.08,aa*142.0)+0.52*inlay(p.y-top,0.003,aa));
        col *= 0.21+0.79*smoothstep(-0.003,0.002,-below);
    } else {
        float bay = mix(3.0*(p.x+span)/(2.0*span),4.0*side,slope);
        float ix = floor(bay);
        float pitch = mix(0.666667*span,run*0.25,slope);
        float cx = (fract(bay)-0.5)*pitch;
        float rail = 0.96*span;
        float level = floor(-rise/rail);
        float sill = fract(-rise/rail);
        float wy = (0.88-sill)*rail;
        float pane = lancet(vec2(cx,wy),0.195*pitch,0.295*rail);
        if (rise>0.0) {
            pane = length(p-vec2(0.0,span*0.35))-0.115*span;
            cx = p.x;
            wy = rise-0.35*span;
        }
        float warm = hashCell(ivec2(vec2(ix+salt*14.0,level+14.0+slope*9.0)));
        float light = (0.031+0.57*smoothstep(0.20,0.77,warm))*beacon;
        light *= 0.87+0.13*sin(phaseAngle()*3.0+41.0*warm);
        float mullion = max(inlay(cx,0.00088,aa),inlay(wy-0.27*rail,0.00094,aa));
        vec3 candle = vec3(1.64,0.68,0.19)*light;
        float glass = 1.0-smoothstep(-aa,aa,pane);
        col *= 0.29+0.71*smoothstep(0.0,0.0045,pane);
        col += candle*(0.096*exp(-max(0.0,pane)*145.0)+glass*(0.88-0.76*mullion)*(0.62+0.8*dust.b));
        col += vec3(0.19,0.144,0.108)*inlay(pane-0.003,0.0011,aa);
        if (rise<0.0) {
            float pier = 0.5*pitch-abs(cx);
            col *= 0.53+0.47*smoothstep(0.0,0.004,pier);
            col += frost*(0.14*inlay(pier-0.002,0.0011,aa)+0.28*inlay(sill-0.96,0.035,aa/rail));
        }
        col *= 0.23+0.77*smoothstep(0.0,0.013,below);
        col += frost*0.44*inlay(below-0.003,0.0015,aa);
    }
    return mix(back,col,fill);
}

// Project the outer wall in front of the palace. The crown follows the
// round face of each projecting drum into the angled flanks of the wall.
vec3 curtainWall(vec2 uv, float aa, vec3 back) {
    float x = uv.x;
    float ax = abs(x);
    if (ax>0.322 || uv.y>0.225) { return back; }
    float flank = max(0.0,ax-0.163);
    float y = uv.y+0.127*flank+0.079*abs(x-0.032);
    vec3 snowLight = vec3(0.51,0.67,0.81);
    float flankLight = smoothstep(0.155,0.16,x);
    vec3 col = back;
    if (ax<0.281 && y<0.105) {
        float bay = x*28.0;
        float u = fract(bay)-0.5;
        float b = abs(u);
        float shadeEdge = min(abs(x-0.032),min(abs(x-0.189),abs(x+0.212)));
        float pillar = 0.087+max(0.0,0.086-y)*0.88;
        float merlon = smoothstep(0.18,0.29,abs(fract(x*102.0)-0.5));
        float parapet = 0.093+0.007*merlon;
        float seam = y-0.084+0.054*u*u;
        float buttress = 1.0-smoothstep(-aa*28.0,aa*28.0,b-pillar);
        float shade = (0.21+0.51*flankLight)*(0.58+0.42*smoothstep(0.0,0.2,b-pillar));
        shade += buttress*smoothstep(-0.082,0.068,u)*0.57;
        vec3 stone = coursing(vec2(x,y),shade,aa);
        stone *= 0.63+0.37*smoothstep(-0.002,0.0,seam);
        stone += snowLight*(0.066*inlay(seam,0.00083,aa)+0.86*inlay(y-parapet,0.0017,aa)+0.35*inlay(y-0.09,0.001,aa));
        stone += snowLight*buttress*0.22*inlay(u-0.06,0.027,aa*28.0);
        stone *= 0.32+0.68*smoothstep(0.016,0.05,shadeEdge);
        float slit = max(abs(u)-0.057,abs(y-0.054)*14.8-0.108);
        stone *= 0.19+0.81*smoothstep(-0.032,0.038,slit);
        col = mix(back,stone,1.0-smoothstep(-aa,aa,y-parapet));
    }
    // Arch stones converge on the spring line of the water gate.
    vec2 gate = uv-vec2(-0.115,0.0);
    if (abs(gate.x)<0.049 && gate.y<0.102) {
        float span = lancet(gate,0.013,0.034);
        vec2 arch = vec2(abs(gate.x)+0.0279,max(0.0,gate.y-0.037));
        float cut = arch.y/max(0.001,length(arch));
        float course = cut*8.7+min(0.0,gate.y-0.037)*143.0;
        float block = smoothstep(0.24,0.57,abs(fract(course)-0.5));
        float archShade = (0.28+0.55*smoothstep(-0.014,0.014,gate.x))*(1.0-0.54*block);
        vec3 voussoir = vec3(0.15,0.169,0.2)*archShade;
        voussoir += snowLight*0.55*cut*inlay(span-0.012,0.0017,aa);
        float grille = inlay(fract(gate.x*176.0)-0.5,0.17,aa*176.0);
        float fire = exp(-64.0*length(gate-vec2(-0.004,0.019)))*(1.0-0.83*grille);
        vec3 door = vec3(0.008,0.009,0.016)+vec3(0.95,0.29,0.061)*beacon*fire;
        col = mix(col,mix(door,voussoir,smoothstep(-aa,aa,span)),1.0-smoothstep(0.008,0.011,span));
        col += vec3(0.29,0.086,0.021)*exp(-54.0*length(gate-vec2(0.0,0.016)))*beacon;
    }
    return col;
}

vec3 drum(vec2 uv, float center, float width, float aa, vec3 col) {
    vec3 snowLight = vec3(0.51,0.67,0.81);
    float x = uv.x;
    float offset = x-center;
    float radial = offset/width;
    float r = abs(radial);
    float front = sqrt(max(0.0,1.0-radial*radial));
    float depth = uv.y+0.006*front+0.105*abs(center);
    float taper = 0.78+0.21*smoothstep(0.0,0.13,0.114-depth);
    float eave = 0.133;
    if (center< -0.15) { eave = 0.119; }
    float sill = eave-0.016;
    vec3 body = coursing(vec2(offset,depth),smoothstep(-0.5,0.74,radial)*0.79,aa);
    float profile = (r-taper)*width;
    float slitD = lancet(vec2(offset,depth-0.061),0.0021,0.012);
    body *= 0.11+0.89*smoothstep(-aa,aa,slitD);
    float lip = 0.034+0.009*(1.0-front);
    body += snowLight*(0.28*inlay(depth-lip,0.0013,aa)+0.22*inlay(depth-eave+0.034,0.001,aa));
    body *= 0.46+0.54*smoothstep(0.0,0.005,abs(depth-lip+0.003));
    if (depth>sill-0.013) {
        profile = (r-0.95)*width;
        float arc = asin(clamp(radial,-1.0,1.0))*2.89;
        float loopX = abs(fract(arc+0.5)-0.5);
        float porch = max(loopX-0.32,abs(depth-sill-0.005)*106.0-0.48);
        body *= 0.23+0.77*smoothstep(-0.095,0.13,porch);
        body += vec3(0.28,0.126,0.045)*beacon*(1.0-smoothstep(-0.14,0.18,porch))*max(0.0,radial);
        body += snowLight*0.51*inlay(depth-sill+0.004,0.0015,aa);
    }
    if (depth>eave) {
        float peak = (depth-eave)/0.072;
        float cone = 1.04-1.71*peak+0.63*peak*peak;
        profile = max((r-cone)*width,depth-eave-0.074);
        float bevel = abs(fract(2.1*radial/max(0.045,cone))-0.5);
        body = mix(vec3(0.005,0.017,0.024),vec3(0.079,0.164,0.18),smoothstep(-0.34,0.63,radial+0.41*bevel));
        body += snowLight*(0.25+0.44*bevel)*exp(-65.0*(depth-eave));
    }
    body += snowLight*0.61*inlay(depth-eave,0.0017,aa);
    return mix(col,body,1.0-smoothstep(-aa,aa,profile));
}

vec3 rampart(vec2 uv, float aa, vec3 back) {
    float x = uv.x;
    float ax = abs(x);
    if (ax>0.322 || uv.y>0.225) { return back; }
    float drift = smoothstep(0.17,0.31,ax);
    float center = 0.032;
    if (x< -0.07) { center = -0.212; }
    if (x>0.127) { center = 0.189; }
    if (ax>0.248) { center = sign(x)*0.286; }
    float width = 0.031-0.011*drift;
    return drum(uv,center,width,aa,curtainWall(uv,aa,back));
}

vec4 elevation(vec2 pixel) {
    vec2 p = rigAtDepth(projectView(pixel),16.0);
    float lateral = min(1.0,resolution.x/(1.14*resolution.y));
    vec2 q = p/zoom()+vec2((-0.003+0.233*(travel-0.5))*lateral,0.0);
    vec4 horizon = texelFetch(mountainTex,ivec2(pixel),0);
    if (abs(q.x)>0.49 || q.y<0.0 || q.y>0.535) { return horizon; }
    float aa = 0.92*rigFov()/(resolution.y*zoom());
    float footprint = 0.71*rigFov()*max(1.0,1.03*resolution.y/resolution.x)/(resolution.y*zoom());
    vec3 col = horizon.rgb;
    float dist = horizon.a;
    float look = (travel-0.5)*lateral;
    if (rigChanged()) { look += rigEye().x/16.0; }
    float ax = abs(q.x);
    float arch = max(0.0,1.0-ax*2.52);
    // High court and cloisters. Each layer projects in front of the one behind it.
    vec2 court = q-vec2(0.037+0.04*look,0.112);
    if (court.y>=-0.091 && court.y<0.372 && abs(court.x)<0.3) {
        for (int i = 0; i<2; i++) {
            float k = float(i);
            float stepX = 0.097-0.021*k;
            float u = (court.x+0.011*k*look)/stepX+0.5+0.38*k;
            float idx = floor(u);
            float cx = (idx-0.38*k)*stepX;
            float seed = hashCell(ivec2(vec2(idx+73.0,12.0+k)));
            float height = 0.353-abs(cx)*(0.57+0.23*seed)+0.047*(seed-0.5)-0.134*k;
            if (i==0 && idx==0.0) { height = 0.353; }
            if (abs(cx)>0.201 || height<0.053 || court.y>height+0.005) { continue; }
            float width = stepX*(0.313+0.042*seed);
            vec3 prev = col;
            if (court.y<0.0) {
                float along = (fract(u)-0.5)*stepX;
                float side = smoothstep(-0.71,0.63,along/width);
                vec3 pier = coursing(vec2(along,court.y),side*0.64,footprint);
                pier += vec3(0.09,0.12,0.15)*inlay(court.y+0.004,0.0014,footprint);
                col = mix(col,pier,1.0-smoothstep(-footprint,footprint,abs(along)-0.84*width));
            } else {
                col = spire(vec2((fract(u)-0.5)*stepX,court.y),seed,width,height,footprint,col);
            }
            if (dot(col-prev,col-prev)>0.000001) { dist = 17.0-0.3*k; }
        }
    }
    if (q.y<0.335 && ax<0.344) {
        vec3 prev = col;
        vec2 gallery = q-vec2(0.155+0.011*look,0.126);
        col = hall(gallery,0.039,footprint,5.2,col);
        vec2 upper = q-vec2(-0.012+0.017*look,0.245);
        col = hall(upper,0.046,footprint,2.14,col);
        vec2 east = q-vec2(0.069+0.004*look,0.18);
        col = hall(east,0.043,footprint,4.52,col);
        vec2 west = q-vec2(-0.125,0.174);
        col = hall(west,0.047,footprint,1.46,col);
        vec2 chapel = q-vec2(-0.04-0.014*look,0.147);
        col = hall(chapel,0.037,footprint,8.19,col);
        col = rampart(q+vec2(0.034*look,0.0),footprint,col);
        if (dot(col-prev,col-prev)>0.000001) { dist = 16.0; }
    }

    if (q.y < 0.184 * arch) {
        vec3 cliff = field(vec2(0.84 * q.x, 0.0)).rgb;
        float cragProfile = field(vec2(q.x * 4.5, 0.86)).r - 0.5;
        float h = arch * (0.041 + 0.084 * (cliff.r - 0.5) + 0.066 * cragProfile);
        h *= smoothstep(0.012,0.034,abs(q.x+0.115+0.034*look));
        if (q.y < h) {
            vec3 rock = field(q * vec2(5.2, 2.4)).rgb;
            float micro = field(q * vec2(18.0, 12.0)).r;
            float depthFromCrest = h - q.y;
            float snowCap = smoothstep(0.54, 0.84, rock.r + 0.35 * rock.g - 5.2 * depthFromCrest);
            float ledgeSnow = smoothstep(0.56, 0.78, rock.g + 0.25 * micro) * smoothstep(0.004, 0.032, q.y);
            vec3 islandRock = vec3(0.014, 0.028, 0.056) * (0.55 + 0.85 * micro);
            vec3 islandSnow = vec3(0.22, 0.315, 0.427) + vec3(0.18, 0.09, 0.03) * beacon * exp(-18.0 * depthFromCrest);
            col = mix(islandRock, islandSnow, clamp(snowCap + 0.55 * ledgeSnow, 0.0, 1.0));
            // Crisp dark shoreline undercut meeting the fjord water
            col *= (0.45 + 0.55 * smoothstep(0.0, 0.014, q.y));
            dist = 15.5;
        }
    }
    // Boulders are rooted at the waterline. The gate sill stays open
    // between the two abutments as the camera moves.
    if (ax<0.406 && q.y<0.084) {
        for (int j = 0; j<3; j++) {
            float k = float(j);
            float pitch = 0.083-0.029*k;
            float u = (q.x+(0.042+k*0.006)*look)/pitch+0.29*k;
            float id = floor(u);
            float salt = hashCell(ivec2(vec2(179.0+id,7.0+k)));
            float h = (0.052-0.0188*k)*(0.42+0.58*salt)*(0.26+0.74*arch);
            vec2 v = vec2((fract(u)-0.5)*2.54,(q.y+0.18*h)/h);
            vec4 rock = graniteBlock(v,salt,footprint/h);
            float cover = rock.a*smoothstep(0.014,0.024,abs(q.x+0.115+0.034*look))*(1.0-smoothstep(0.303,0.402,ax));
            col = mix(col,rock.rgb,cover);
            if (cover>0.5) { dist = 15.1; }
        }
    }

    // Wind carries lanterns from the courtyards in a drifting spiral.
    // Sample only the altitude interval of the current fragment.
    if (beacon>0.0 && q.x>-0.32 && q.x<0.40 && q.y>0.018 && q.y<0.455) {
        float ph = phaseAngle();
        for (int j = 0; j<3; j++) {
            float lane = float(j);
            float row = (q.y-0.04)*38.0-16.0*fract(time)-0.36*lane;
            for (int n = -1; n<=1; n++) {
                float id = floor(row)+float(n);
                float wrapped = id-16.0*floor(id/16.0);
                vec2 key = vec2(wrapped,lane+108.0);
                float h0 = hashCell(ivec2(key));
                float h1 = hashCell(ivec2(key+vec2(51.0)));
                float y = 0.04+(id+16.0*fract(time)+0.36*lane+0.67*h0)/38.0;
                float theta = y*17.0+lane*2.16+0.95*h0+0.23*sin(2.0*ph+y*6.0);
                float x = (0.238-0.19*y)*cos(theta)+0.10*(h1-0.5)+0.37*wind*y;
                vec2 offset = q-vec2(x,y);
                if (abs(offset.x)>0.028) { continue; }
                float front = sin(theta);
                float fade = smoothstep(0.042,0.127,y)*(1.0-smoothstep(0.296,0.431,y));
                if (dist<18.0) { fade *= smoothstep(-0.1,0.38,front); }
                float rad = (0.0011+0.0014*h1)*(1.0+0.29*front);
                float flame = (0.76+0.24*sin(8.0*ph+71.0*h0))*beacon*fade;
                float radius = length(offset*vec2(1.0,0.73));
                float core = 1.0-smoothstep(rad-aa,rad+aa,radius);
                float heat = exp(-length(offset)/(rad*2.51));
                col += flame*(vec3(2.51,1.06,0.21)*core+vec3(0.55,0.17,0.028)*heat);
            }
        }
    }
    vec2 apex = abs(q-vec2(0.037+0.04*look,0.465));
    float star = exp(-84.0*length(apex))+exp(-810.0*min(apex.x,apex.y)-48.0*max(apex.x,apex.y));
    col += vec3(4.0,1.68,0.27)*beacon*star*smoothstep(0.0,0.024,0.535-q.y);
    if (dist<18.0) {
        float fog = exp(-q.y*26.0);
        col += vec3(0.009,0.016,0.027)*fog;
    }
    return vec4(col,dist);
}

// The palace is measured in the same units as its painted elevation.
// Bound the walls in plan, then clip the top against both roof slopes.
vec3 winterPrism(vec3 o, vec3 d, vec3 r, float eave, float rake) {
    vec3 inv = (step(vec3(0.0),d)*2.0-vec3(1.0))/max(abs(d),vec3(0.000001));
    vec3 t0 = -o*inv;
    vec3 span = abs(inv*r);
    vec3 a = t0-span;
    vec3 b = t0+span;
    float entry = max(max(a.x,a.y),a.z);
    float leave = min(min(b.x,b.y),b.z);
    if (entry>leave || leave<0.0001) { return vec3(500.0); }
    float face = 0.0;
    if (a.x>a.z) { face = 1.0; }
    if (a.y>=max(a.x,a.z)) { face = 2.0; }
    if (rake>0.0) {
        for (int i = 0; i<2; i++) {
            float slope = rake*(2.0*float(i)-1.0);
            float g = d.y+slope*d.x;
            float h = eave-o.y-slope*o.x;
            if (g< -0.000001) {
                if (h/g>entry) { entry = h/g; face = 2.0; }
            } else if (g>0.000001) { leave = min(leave,h/g); }
            else if (h<0.0) { return vec3(500.0); }
        }
    }
    if (entry>=leave || leave<0.0001) { return vec3(500.0); }
    return vec3(max(entry,0.0001),leave,face);
}

vec3 snowSlate(vec2 p, float side, float aa) {
    vec3 dust = field(p*vec2(6.3,10.1)).rgb;
    vec2 tile = abs(fract(p*vec2(208.0,152.0))-vec2(0.5));
    float rib = inlay(tile.x-0.44,0.067,aa*157.0);
    float cap = smoothstep(0.37,0.78,dust.x+0.19*dust.z+0.091*rib);
    vec3 col = mix(vec3(0.019,0.046,0.071),vec3(0.41,0.58,0.74),cap);
    return col*(0.35+side*0.29+0.12*tile.y+0.15*rib);
}

vec4 courtHouse(vec3 eye, vec3 dir, vec4 prior, vec4 building, float salt, float aa) {
    float span = building.w;
    float run = span*(1.46-0.265*(travel-0.5));
    vec3 center = building.xyz;
    vec3 o = eye-center;
    vec3 hit = winterPrism(o,dir,vec3(span,0.32,run),1.08*span,1.08);
    if (hit.x>=prior.w) { return prior; }
    vec3 p = o+dir*hit.x;
    if (p.y+center.y<0.0) { return prior; }
    vec2 local = p.xy;
    float side = 0.51;
    if (hit.z>1.5) {
        return vec4(snowSlate(p.xz+vec2(salt),step(0.0,p.x),aa),hit.x);
    }
    if (hit.z>0.5) {
        local.x = span+0.5*(p.z+run);
        local.y += 0.14*span*(1.0+p.z/run);
        side = 0.29+0.58*step(0.0,p.x);
    }
    vec3 rock = coursing(local,side,aa);
    vec3 color = hall(local,span,aa,salt,rock);
    return vec4(color*(0.62+0.74*side),hit.x);
}

// Clip each sloping drum against its end planes before solving the
// radial intersection. A steep ray can strike any roof or gallery ledge.
vec4 courtSpire(vec3 eye, vec3 dir, vec4 prior, vec3 base, float width, float height, float seed, float aa) {
    vec3 o = eye-base;
    bool high = height>0.30;
    float bound = 1.06*width;
    if (high) { bound = 1.39*width; }
    float ceiling = height;
    if (high) { ceiling = max(height,0.893*height+1.51*width); }
    float mid = 0.5*(ceiling-base.y);
    vec3 slab = winterPrism(o-vec3(0.0,mid,0.0),dir,vec3(bound,mid+base.y,bound),0.0,0.0);
    if (slab.x>=prior.w || slab.x>=slab.y) { return prior; }

    // Use the same proportions as the painted elevation.
    float reach = 1.0-0.18*seed;
    float bulb = smoothstep(0.16,0.81,fract(3.63*seed+0.25));
    float eave = 0.556+0.118*seed;
    float neck = 0.94-0.072*bulb;
    float waist = mix(0.94,0.55,bulb);
    float swell = 4.72*bulb;
    if (high) {
        reach = 1.38;
        bulb = 1.0;
        eave = 0.701;
        neck = 0.893;
        waist = 0.65;
        swell = 5.92;
    }
    float gallery = (eave-0.164)*height;
    float ledge = max(0.0,gallery-0.49*width);
    float pier = mix(0.61,0.53,bulb)*reach;
    float cap = gallery+0.81*(eave*height-gallery);
    float tip = (1.0-neck)*height;
    float size = min(width,tip*0.67);
    float nearD = max(0.0001,slab.x-0.00001);
    float farD = min(slab.y+0.00001,prior.w);
    vec3 start = o+nearD*dir;
    float closest = farD-nearD;
    int piece = -1;
    float speed = dot(dir.xz,dir.xz);
    for (int i = 0; i<18; i++) {
        float low = -base.y;
        float upper = 0.0;
        float r0 = 0.84;
        float r1 = 0.84;
        float centerX = 0.0;
        if (i==1) {
            low = 0.0;
            upper = ledge;
            r0 = 0.81*reach;
            r1 = 0.604*reach;
        } else if (i==2) {
            low = ledge;
            upper = gallery-0.16*width;
            r0 = 0.604*reach;
            r1 = 0.98*reach;
        } else if (i==3) {
            low = max(0.0,gallery-0.16*width);
            upper = gallery;
            r0 = 0.98*reach;
            r1 = 0.884*reach;
        } else if (i==4) {
            low = gallery;
            upper = cap;
            r0 = pier;
            r1 = pier;
        } else if (i==5) {
            low = cap;
            upper = eave*height;
            r0 = pier;
            r1 = 0.88*reach;
        } else if (i>=6 && i<14) {
            float t = float(i-6)*0.125;
            float u = t+0.125;
            low = mix(eave,neck,t)*height;
            upper = mix(eave,neck,u)*height;
            r0 = 0.073+min(1.0,reach)*(1.0-t)*(1.0-t)*(waist+swell*t);
            r1 = 0.073+min(1.0,reach)*(1.0-u)*(1.0-u)*(waist+swell*u);
        } else if (i==14) {
            low = neck*height;
            upper = low+0.18*size;
            r0 = 0.23*size/width;
            r1 = 0.0;
        } else if (i==15) {
            low = neck*height;
            upper = height;
            r0 = 0.058;
            r1 = 0.012;
        } else if (i>=16) {
            if (!high) { break; }
            low = gallery;
            upper = gallery+0.55*(eave*height-gallery);
            r0 = 0.14;
            r1 = 0.02;
            centerX = (2.0*float(i-16)-1.0)*1.126*width;
        }
        if (upper<=low) { continue; }
        float entry = 0.0;
        float leave = closest;
        if (abs(dir.y)>0.0000001) {
            float a = (low-start.y)/dir.y;
            float b = (upper-start.y)/dir.y;
            entry = max(0.0,min(a,b));
            leave = min(leave,max(a,b));
        } else if (start.y<low || start.y>upper) { continue; }
        if (entry>leave) { continue; }

        vec3 p = start+entry*dir-vec3(centerX,0.0,0.0);
        float taper = width*(r1-r0)/(upper-low);
        float radius = max(0.0,width*r0+(p.y-low)*taper);
        float c = dot(p.xz,p.xz)-radius*radius;
        if (c>0.0) {
            float rate = taper*dir.y;
            float a = speed-rate*rate;
            float b = dot(p.xz,dir.xz)-radius*rate;
            float disc = b*b-a*c;
            if (disc<0.0 || (b>=0.0 && a>=0.0)) { continue; }
            float root = sqrt(max(0.0,disc));
            if (b<0.0) {
                entry += c/(root-b);
            } else {
                entry += (-b-root)/a;
            }
            if (entry>leave) { continue; }
        }
        if (entry<closest) { closest = entry; piece = i; }
    }

    // Brass beads meet the needle on its axis.
    for (int j = 0; j<2; j++) {
        float k = float(j);
        float radius = size*mix(0.126,0.078,k);
        vec3 rel = start-vec3(0.0,neck*height+size*mix(0.24,0.63,k),0.0);
        float along = -dot(rel,dir)/dot(dir,dir);
        vec3 delta = rel+along*dir;
        float disc = radius*radius-dot(delta,delta);
        if (disc<0.0) { continue; }
        float d = along-sqrt(disc/dot(dir,dir));
        if (d>=0.0 && d<closest) { closest = d; piece = 15; }
    }
    // The fixed meridian and moving brass orbit share the painted
    // finial's center. Tilt the orbit in depth so its front projection
    // is the same ellipse, and trace both sides of each wire.
    if (high) {
        vec3 rel = (start-vec3(0.0,neck*height+1.16*width,0.0))/width;
        float along = -dot(rel,dir);
        vec3 delta = rel+along*dir;
        float disc = 0.61*0.61-dot(delta,delta);
        if (disc>0.0) {
            float span = sqrt(disc);
            float walk = max(-span,-along);
            float endD = min(span,closest/width-along);
            float orbit = 0.54*sin(phaseAngle());
            vec2 tilt = vec2(cos(orbit),sin(orbit));
            // March in each wire's own coordinates. A grazing miss on
            // the nearer orbit must still reach the meridian behind it.
            vec2 rate = vec2(dot(dir.xy,tilt),dot(dir.xy,vec2(-tilt.y,tilt.x)));
            float speedB = length(vec3(0.35*rate.x,rate.y,0.9367497*rate.y-0.35*dir.z));
            for (int j = 0; j<96; j++) {
                if (walk>=endD) { break; }
                vec3 p = delta+walk*dir;
                vec2 ellipse = vec2(dot(p.xy,tilt),dot(p.xy,vec2(-tilt.y,tilt.x)));
                float hoop = length(vec2(length(p.xy)-0.325,p.z))-0.023;
                float radial = length(ellipse*vec2(0.35,1.0))-0.157;
                float axial = 0.9367497*ellipse.y-0.35*p.z;
                float belt = length(vec2(radial,axial))-0.024;
                float rim = (abs(ellipse.x)-0.458)/max(0.0001,abs(rate.x));
                float gap = min(hoop,max(belt/speedB,rim));
                if (gap<0.00025) {
                    vec3 metal = vec3(0.5,0.224,0.058)*(0.95+0.67*tilt.x);
                    metal += vec3(2.18,0.816,0.21)*beacon*0.20;
                    metal += vec3(0.49,0.64,0.82)*0.79*inlay(ellipse.x-0.19,0.079,aa/width);
                    return vec4(metal,nearD+width*(along+walk));
                }
                walk += gap;
            }
        }
    }
    if (piece<0) { return prior; }
    vec3 contact = start+closest*dir;
    float depth = nearD+closest;
    float off = contact.x;
    if (speed>0.000001) {
        float arc = dot(contact.xz,vec2(dir.z,-dir.x))/sqrt(speed);
        off = mix(off,arc,smoothstep(0.04,0.51,speed/dot(dir,dir)));
    }
    if (piece>=16) { off = contact.x; }
    float y = clamp(contact.y,-base.y,height);
    vec2 uv = vec2(off,y);
    vec3 color = vec3(0.0);
    if (piece>=6) {
        color = snowSlate(contact.xz+vec2(seed),step(0.0,off),aa);
    } else {
        color = coursing(uv,0.62*smoothstep(-width,width,off),aa);
    }
    if (piece>0) {
        color = spire(vec2(off,max(0.0,y)),seed,width,height,aa,color);
    }
    return vec4(max(color,vec3(0.0)),depth);
}

// Intersect the drum and its spire separately. The eave overhangs
// the narrow walk and casts a shadow on the arrow slits below.
vec4 turret(vec3 eye, vec3 dir, vec4 prior, float center, float aa) {
    float width = 0.031-0.011*smoothstep(0.17,0.31,abs(center));
    float sill = 0.127-0.105*abs(center);
    if (center< -0.15) { sill -= 0.014; }
    vec3 o = eye-vec3(center,0.0,0.0);
    float a = dot(dir.xz,dir.xz);
    float b = dot(dir.xz,o.xz);
    float c = dot(o.xz,o.xz);
    float t = prior.w;
    float radius = 0.921*width;
    float delta = b*b-a*(c-radius*radius);
    if (delta< -a*width*width*0.27) { return prior; }
    if (delta>=0.0 && a>0.0000001) {
        float side = (-b-sqrt(delta))/a;
        float y = o.y+dir.y*side;
        if (side>0.0 && side<t && y>0.0 && y<=sill) { t = side; }
    }
    float pitch = 1.04*width/0.072;
    float d = sill+0.072-o.y;
    float qa = a-pitch*pitch*dir.y*dir.y;
    float qb = b+pitch*pitch*dir.y*d;
    float qc = c-pitch*pitch*d*d;
    float disc = qb*qb-qa*qc;
    if (disc>=0.0 && abs(qa)>0.0000001) {
        for (int i = 0; i<2; i++) {
            float roof = (-qb+(2.0*float(i)-1.0)*sqrt(disc))/qa;
            float y = o.y+dir.y*roof;
            if (roof>0.0 && roof<t && y>=sill && y<=sill+0.072) { t = roof; }
        }
    }
    if (t>=prior.w) { return prior; }
    vec3 p = o+dir*t;
    float across = dot(p.xz,vec2(dir.z,-dir.x))/max(0.00001,sqrt(a));
    float angle = across/max(0.00001,length(p.xz));
    float sun = dot(normalize(p.xz+vec2(0.0000001)),vec2(0.82,-0.38));
    float ratio = max(0.0,(p.y-sill)/0.072);
    float taper = 0.778+0.12*smoothstep(0.0,0.135,sill-p.y);
    if (p.y>=sill) { taper = max(0.032,1.04-1.71*ratio+0.63*ratio*ratio); }
    float x = angle*width*taper;
    float lift = 0.006*(1.0-sqrt(max(0.0,1.0-(x*x)/(width*width))));
    vec3 col = drum(vec2(center+x,p.y+lift),center,width,aa,coursing(p.xy,0.48,aa));
    return vec4(col*(0.93+0.32*sun),t);
}

// The water gate lies back from the stone reveal. Trace it through
// the arch so the grille and its warm spill recede at grazing angles.
vec4 parapet(vec3 eye, vec3 dir, vec4 prior, float span, float aa) {
    vec3 halfSize = vec3(span,0.0505,0.012);
    vec3 o = eye-vec3(0.0,halfSize.y,0.0);
    vec3 ends = winterPrism(o,dir,halfSize,0.0,0.0);
    if (ends.x>=prior.w) { return prior; }
    float t = ends.x;
    vec3 p = eye+dir*t;
    float x = p.x;
    float limit = 0.093+0.007*smoothstep(0.18,0.29,abs(fract(x*102.0)-0.5));
    limit -= 0.127*max(0.0,abs(x)-0.163)+0.079*abs(x-0.032);
    if (p.y>limit) {
        if (dir.y>=-0.00001) { return prior; }
        t += (limit-p.y)/dir.y;
        if (t>=min(prior.w,ends.y)) { return prior; }
        p = eye+dir*t;
        return vec4(snowSlate(p.xz,0.92,aa),t);
    }
    vec3 stone = coursing(p.xy,0.28+0.42*step(0.0,p.x),aa);
    if (lancet(p.xy+vec2(0.115,0.0),0.013,0.034)<0.0 && abs(dir.z)>0.00001) {
        t = min(t+0.012/abs(dir.z),ends.y);
        if (t>=prior.w) { return prior; }
        p = eye+dir*t;
        if (lancet(p.xy+vec2(0.115,0.0),0.013,0.034)>0.0) { return vec4(stone*0.53,t); }
    }
    return vec4(curtainWall(p.xy,aa,stone),t);
}

vec4 outerWard(vec3 eye, vec3 dir, vec4 prior, float look, float aa) {
    vec4 hit = prior;
    for (int i = 0; i<2; i++) {
        float signZ = float(i)*2.0-1.0;
        vec3 p = eye+vec3(0.034*look,0.0,signZ*0.124);
        hit = parapet(p,dir,hit,0.276,aa);
        vec3 side = vec3(p.x-signZ*0.275,p.y,eye.z);
        hit = parapet(side.zyx,dir.zyx,hit,0.124,aa);
        p.z += 0.012*signZ;
        hit = turret(p,dir,hit,-0.286,aa);
        hit = turret(p,dir,hit,-0.212,aa);
        hit = turret(p,dir,hit,0.032,aa);
        hit = turret(p,dir,hit,0.189,aa);
        hit = turret(p,dir,hit,0.286,aa);
    }
    return hit;
}

// The shelf under the court drops past the drum footings into the fjord.
// Intersect the water gate channel with the slope, down to the sill.
float courtShelf(vec2 p) {
    vec2 corner = max(abs(p)-vec2(0.239,0.093),vec2(0.0));
    float drop = max(0.0,length(corner)-0.049);
    float arch = max(0.0,1.0-2.52*abs(p.x));
    float cliff = field(p*vec2(0.84,1.21)).r;
    float ridge = abs(fract(13.71*p.x-9.87*p.y+0.26*cliff)-0.5);
    float rise = 0.019+0.016*arch+0.022*(cliff-0.5)-0.017*ridge;
    float toe = min(0.395-abs(p.x),0.221-abs(p.y));
    float shelf = min(0.48*toe,rise-0.49*drop);
    float cut = 0.86*(abs(p.x+0.115)-0.017)+max(0.0,p.y+0.123);
    return min(shelf,cut);
}

vec3 courtLedge(vec3 p, float aa) {
    float dx = clamp(aa,0.00047,0.0029);
    vec2 u = vec2(dx,0.0);
    vec3 n = normalize(vec3(courtShelf(p.xz-u)-courtShelf(p.xz+u),2.0*dx,courtShelf(p.xz-u.yx)-courtShelf(p.xz+u.yx)));
    vec2 q = p.xz+vec2(0.34,0.77)*p.y;
    vec2 rock = field(q*vec2(5.2,2.4)).rg;
    float micro = field(q*vec2(18.0,12.0)).r;
    float facet = smoothstep(-0.19,0.93,dot(n,vec3(0.77,0.56,-0.27)));
    float cap = smoothstep(0.54,0.84,rock.x+0.35*rock.y+0.58*(n.y-0.91));
    float ledge = smoothstep(0.56,0.78,rock.y+0.25*micro)*smoothstep(0.004,0.032,p.y);
    vec3 dark = vec3(0.014,0.028,0.056)*(0.55+0.85*micro);
    float spill = exp(-26.0*length(vec2(p.x+0.115,p.z+0.126)));
    vec3 pale = vec3(0.22,0.315,0.427)+vec3(0.18,0.09,0.03)*beacon*spill;
    vec3 stone = mix(dark,pale,min(1.0,cap+0.55*ledge));
    return stone*(0.36+0.75*facet)*(0.45+0.55*smoothstep(0.0,0.014,p.y));
}

// Clip a rounded stone against its inclined fracture planes. Work in
// local radii and carry the normal of the nearest surviving surface.
vec4 courtStone(vec3 eye, vec3 dir, vec3 radii, float seed, float limit) {
    vec3 o = eye/radii;
    vec3 d = dir/radii;
    float rate = dot(d,d);
    float along = -dot(o,d)/rate;
    vec3 nearest = o+along*d;
    float gap = 1.0-dot(nearest,nearest);
    if (gap<=0.0) { return vec4(500.0); }
    float span = sqrt(gap/rate);
    float entry = along-span;
    float leave = along+span;
    if (entry>=limit || leave<=0.0001) { return vec4(500.0); }
    vec3 normal = nearest-span*d;
    for (int i = 0; i<5; i++) {
        vec3 plane = vec3(0.97-1.91*seed,0.47-0.86*seed,1.0);
        float edge = 0.72;
        if (i==1) { plane = vec3(0.98*seed-0.48,1.0,0.52); edge = 0.90; }
        if (i==2) { plane = vec3(-1.0,0.44*(seed-0.8),0.46); edge = 0.86; }
        if (i==3) { plane = vec3(1.0,0.44*(seed-0.8),0.46); edge = 0.86; }
        if (i==4) { plane = vec3(0.63*seed-0.42,0.34,-1.0); edge = 0.79; }
        float v = dot(plane,d);
        float h = edge-dot(plane,o);
        if (v< -0.000001) {
            if (h/v>entry) { entry = h/v; normal = plane; }
        } else if (v>0.000001) {
            leave = min(leave,h/v);
        } else if (h<0.0) { return vec4(500.0); }
    }
    if (entry>=leave || entry<0.0001 || entry>=limit) { return vec4(500.0); }
    return vec4(normalize(normal/radii),entry);
}

// Each strip follows a wall. Bound the cells by the part of the ray
// inside the strip and in front of the nearest shore intersection.
vec4 courtShore(vec3 eye, vec3 dir, vec4 prior, float look, float aa) {
    vec3 o = eye+vec3(0.034*look,0.0,0.0);
    vec3 bounds = winterPrism(o-vec3(0.0,0.027,0.0),dir,vec3(0.407,0.027,0.244),0.0,0.0);
    if (bounds.x>=min(500.0,prior.w)) { return prior; }
    float endT = min(prior.w,bounds.y);
    float depth = bounds.x;
    float low = depth;
    float stride = 1.0/max(0.01,1.85*length(dir.xz)-dir.y);
    float stepMin = clamp(aa*0.46,0.00031,0.0016);
    vec4 hit = prior;
    for (int i = 0; i<96; i++) {
        vec3 point = o+dir*depth;
        float clearance = point.y-courtShelf(point.xz);
        if (clearance<0.0) {
            for (int j = 0; j<6; j++) {
                float mid = 0.5*(low+depth);
                vec3 probe = o+dir*mid;
                if (probe.y>courtShelf(probe.xz)) { low = mid; } else { depth = mid; }
            }
            if (depth<hit.w) { hit = vec4(courtLedge(o+dir*depth,aa),depth); }
            break;
        }
        if (depth>=endT) { break; }
        low = depth;
        depth = min(endT,depth+max(stepMin,clearance*stride));
    }

    for (int wall = 0; wall<4; wall++) {
        float sense = 2.0*float(wall%2)-1.0;
        vec3 source = vec3(o.x,o.y,sense*o.z);
        vec3 ray = vec3(dir.x,dir.y,sense*dir.z);
        float reach = 0.399;
        float bank = 0.167;
        if (wall>=2) {
            source = vec3(o.z,o.y,sense*o.x);
            ray = vec3(dir.z,dir.y,sense*dir.x);
            reach = 0.161;
            bank = 0.323;
        }
        for (int row = 0; row<3; row++) {
            float k = float(row);
            float pitch = 0.083-0.029*k;
            float outer = bank+0.031*k;
            float high = 0.052-0.0188*k;
            vec3 strip = winterPrism(source-vec3(0.0,0.5*high,outer),ray,vec3(reach,0.5*high,0.49*pitch),0.0,0.0);
            if (strip.x>=min(500.0,hit.w)) { continue; }
            float fromX = source.x+ray.x*strip.x;
            float toX = source.x+ray.x*min(strip.y,hit.w);
            int first = int(floor(min(fromX,toX)/pitch+0.29*k));
            int last = int(floor(max(fromX,toX)/pitch+0.29*k));
            for (int j = first; j<=last; j++) {
                float center = (float(j)+0.5-0.29*k)*pitch;
                float radius = min(0.439*pitch,reach-abs(center));
                if (wall==0) { radius = min(radius,abs(center+0.115)-0.017); }
                if (radius<0.002) { continue; }
                float salt = hashCell(ivec2(vec2(179.0+float(j),7.0+k+11.0*float(wall))));
                float height = high*(0.42+0.58*salt)*(1.0-0.68*abs(center)/reach);
                float z = outer+(salt-0.5)*0.19*pitch;
                vec3 radii = vec3(radius,height,0.379*pitch);
                vec3 rel = source-vec3(center,-0.091*height,z);
                vec4 side = courtStone(rel,ray,radii,salt,hit.w);
                if (side.w>=min(500.0,hit.w)) { continue; }
                vec3 local = (rel+side.w*ray)/radii;
                float y = source.y+side.w*ray.y;
                if (y<0.0) { continue; }
                vec3 normal = vec3(side.x,side.y,sense*side.z);
                if (wall>=2) { normal = normal.zyx; }
                float light = smoothstep(-0.38,0.73,dot(normal,vec3(0.77,0.56,-0.27)));
                vec2 face = 0.79*local.xy+vec2(0.11,0.16)*local.z;
                vec4 grain = graniteBlock(face,salt,aa/height);
                vec3 rock = mix(vec3(0.014,0.028,0.056),grain.rgb,grain.a);
                vec3 cap = mix(vec3(0.084,0.149,0.237),vec3(0.45,0.58,0.72),light);
                float dust = smoothstep(0.59,0.93,normal.y)*smoothstep(0.0,0.39,local.y);
                vec3 color = mix(rock*(0.49+0.72*light),cap,0.49*dust);
                hit = vec4(color*(0.43+0.57*smoothstep(0.0,0.008,y)),side.w);
            }
        }
    }
    return hit;
}

// The projected winding of each lane is the original courtyard spiral.
// Positive sine passes in front of the towers, toward negative Z.
vec3 courtLights(vec3 eye, vec3 dir, float look, float aa, float depth) {
    vec3 col = vec3(0.0);
    if (beacon<=0.0 || depth<=0.0) { return col; }
    vec3 tip = vec3(0.037+0.04*look,0.465,0.062);
    float tipT = dot(tip-eye,dir);
    if (tipT>0.0) {
        vec3 endPoint = eye+depth*dir-tip;
        float visible = smoothstep(-0.001,0.001,depth-tipT);
        // The tower paints its own finial on the front of its cylindrical hull.
        if (endPoint.y> -0.057 && length(endPoint.xz)<0.049) { visible = 1.0; }
        vec3 delta = eye+tipT*dir-tip;
        float horizontal = length(dir.xz);
        vec3 across = vec3(dir.z,0.0,-dir.x)/max(0.000001,horizontal);
        vec2 apex = abs(vec2(dot(delta,across),dot(delta,cross(dir,across))));
        float spike = exp(-810.0*min(apex.x,apex.y)-48.0*max(apex.x,apex.y));
        float star = exp(-84.0*length(delta))+spike*smoothstep(0.0,0.041,horizontal);
        col += vec3(4.0,1.68,0.27)*beacon*star*visible*smoothstep(0.0,0.024,0.070-delta.y);
    }

    // Bound the altitude search by the visible portion of the orbit.
    float start = 0.0;
    float stop = depth+0.004;
    if (abs(dir.z)>0.000001) {
        float a = (-0.203-eye.z)/dir.z;
        float b = (0.203-eye.z)/dir.z;
        start = max(start,min(a,b));
        stop = min(stop,max(a,b));
    }
    if (start>=stop) { return col; }
    float y0 = eye.y+start*dir.y;
    float y1 = eye.y+stop*dir.y;
    float bottom = max(0.042,min(y0,y1)-0.035);
    float top = min(0.431,max(y0,y1)+0.035);
    if (bottom>=top) { return col; }
    float ph = phaseAngle();
    for (int j = 0; j<3; j++) {
        float lane = float(j);
        float lift = 16.0*fract(time)+0.36*lane;
        float first = floor((bottom-0.04)*38.0-lift);
        for (int n = 0; n<16; n++) {
            float id = first+float(n);
            if (id+lift>(top-0.04)*38.0) { break; }
            float wrapped = id-16.0*floor(id/16.0);
            vec2 key = vec2(wrapped,lane+108.0);
            float h0 = hashCell(ivec2(key));
            float h1 = hashCell(ivec2(key+vec2(51.0)));
            float y = 0.04+(id+16.0*fract(time)+0.36*lane+0.67*h0)/38.0;
            float theta = y*17.0+lane*2.16+0.95*h0+0.23*sin(2.0*ph+y*6.0);
            float x = (0.238-0.19*y)*cos(theta)+0.10*(h1-0.5)+0.37*wind*y;
            float front = sin(theta);
            float z = 0.008-0.71*(0.238-0.19*y)*front;
            vec3 offset = vec3(x,y,z)-eye;
            float t = dot(offset,dir);
            if (t<=0.0 || t>=stop) { continue; }
            vec3 diff = offset-t*dir;
            float separation = length(diff);
            if (separation>=0.035) { continue; }
            float fade = smoothstep(0.042,0.127,y)*(1.0-smoothstep(0.296,0.431,y));
            float rad = (0.0011+0.0014*h1)*(1.0+0.29*front);
            fade *= smoothstep(-rad,rad,depth-t)*(1.0-smoothstep(0.028,0.035,separation));
            float flame = (0.76+0.24*sin(8.0*ph+71.0*h0))*beacon*fade;
            float radius = length(diff*vec3(1.0,0.73,1.0));
            float footprint = max(0.000001,aa*t);
            float core = 1.0-smoothstep(rad-footprint,rad+footprint,radius);
            float heat = exp(-separation/(rad*2.51));
            col += flame*(vec3(2.51,1.06,0.21)*core+vec3(0.55,0.17,0.028)*heat);
        }
    }
    return col;
}

// All intersections share a unit length and the same local origin.
// The envelope also bounds the spiral of lights and the shore.
vec4 stronghold(vec2 pixel) {
    vec4 sky = texelFetch(mountainTex,ivec2(pixel),0);
    float lateral = min(1.0,resolution.x/(1.14*resolution.y));
    float look = (travel-0.5)*lateral;
    float unit = 16.0*zoom();
    vec3 eye = (rigEye()-vec3(0.0,0.0,16.0))/unit+vec3((-0.003+0.233*(travel-0.5))*lateral,0.0,0.0);
    vec3 dir = normalize(rigRay(projectView(pixel)));
    // Start at the parallel projection of the original elevation.
    // Open each ray about its intersection with the court as the
    // eye clears the water. This keeps both images registered.
    float spread = smoothstep(0.085,1.0,rigMotion());
    if (spread<1.0 && dir.z>0.001) {
        vec3 slope = vec3(dir.xy,0.0)*(1.0-spread);
        eye -= slope*(eye.z/dir.z);
        dir -= slope;
        unit /= length(dir);
        dir = normalize(dir);
    }
    vec3 shell = winterPrism(eye-vec3(0.0,0.267,0.0),dir,vec3(0.435,0.267,0.246),0.0,0.0);
    if (shell.x*unit>=sky.w) { return sky; }
    float pixelSize = rigFov()*max(1.0,1.03*resolution.y/resolution.x)/resolution.y;
    float aa = 0.71*pixelSize*max(0.08,shell.x+0.124);
    vec4 hit = vec4(sky.rgb,sky.w/unit);
    hit = courtShore(eye,dir,hit,look,aa);
    hit = outerWard(eye,dir,hit,look,aa);
    hit = courtHouse(eye,dir,hit,vec4(0.155+0.011*look,0.126,-0.032,0.039),5.2,aa);
    hit = courtHouse(eye,dir,hit,vec4(-0.012+0.017*look,0.245,-0.016,0.046),2.14,aa);
    hit = courtHouse(eye,dir,hit,vec4(0.069+0.004*look,0.18,-0.036,0.043),4.52,aa);
    hit = courtHouse(eye,dir,hit,vec4(-0.125,0.174,-0.021,0.047),1.46,aa);
    hit = courtHouse(eye,dir,hit,vec4(-0.04-0.014*look,0.147,-0.054,0.037),8.19,aa);
    for (int i = 0; i<2; i++) {
        float k = float(i);
        float stepX = 0.097-0.021*k;
        for (int j = -2; j<=3; j++) {
            float idx = float(j);
            float cx = (idx-0.38*k)*stepX;
            if (abs(cx)>0.201) { continue; }
            float seed = hashCell(ivec2(vec2(idx+73.0,12.0+k)));
            float height = 0.353-abs(cx)*(0.57+0.23*seed)+0.047*(seed-0.5)-0.134*k;
            if (i==0 && j==0) { height = 0.353; }
            if (height<0.053) { continue; }
            float width = stepX*(0.313+0.042*seed);
            vec3 base = vec3(0.037+0.04*look+cx-0.011*k*look,0.112,0.062-0.047*k);
            hit = courtSpire(eye,dir,hit,base,width,height,seed,aa);
        }
    }
    vec3 color = hit.rgb+courtLights(eye,dir,look,0.92*pixelSize,hit.w);
    if (hit.w<sky.w/unit) {
        float height = max(0.0,eye.y+dir.y*hit.w);
        color += vec3(0.009,0.016,0.027)*exp(-height*26.0);
        color = mix(color,vec3(0.064,0.118,0.185),smoothstep(1.3,7.3,hit.w));
    }
    return vec4(color,hit.w*unit);
}

vec4 draw(vec2 pixel) {
    if (!rigChanged()) { return elevation(pixel); }
    vec4 volume = stronghold(pixel);
    float amount = smoothstep(0.0,0.19,rigMotion());
    if (amount<1.0) { return vec4(mix(elevation(pixel).rgb,volume.rgb,amount),volume.w); }
    return volume;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
