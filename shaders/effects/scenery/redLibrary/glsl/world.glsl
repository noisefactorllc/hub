#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float orbit;
uniform float polish;
uniform float lamps;
uniform float veil;
uniform float motes;
uniform float focus;
in vec2 v_texCoord;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    ivec2 base = ivec2(floor(p));
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(base),hashCell(base+ivec2(1,0)),f.x),
               mix(hashCell(base+ivec2(0,1)),hashCell(base+ivec2(1)),f.x),f.y);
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

vec3 camera() {
    return vec3(0.29+0.179*(travel-0.5),0.121+0.32*(altitude-0.5),-5.747+0.099*(approach-0.5));
}
vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.31);
    film = turn(film,0.041*(travel-0.5));
    vec2 yz = turn(vec2(film.y,0.811),0.527-0.046*(altitude-0.5));
    vec2 xz = turn(vec2(film.x,yz.y),0.139*(travel-0.5)+0.037);
    return normalize(vec3(xz.x,yz.x,xz.y));
}

mat3 bookView(vec2 uv) {
    vec3 eye = camera();
    vec3 rd = viewRay(uv);
    float entry = 0.0;
    if (rigChanged()) {
        // Pitch and roll belong to the film. Orbit and truck use a level frame.
        float yaw = 0.139*(travel-0.5)+0.037;
        vec3 r = vec3(cos(yaw),0.0,sin(yaw));
        vec3 up = vec3(0.0,1.0,0.0);
        vec3 f = cross(r,up);
        rd = rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),r,up,f);
        eye = rigOrigin(eye,r,up,f,3.24);
        // Cut away the near gallery for views from beyond the bookcases.
        float c = dot(eye.xz,eye.xz)-8.3*8.3;
        if (c>0.0) {
            float a = dot(rd.xz,rd.xz);
            float b = dot(rd.xz,eye.xz);
            float det = b*b-a*c;
            if (b>=0.0 || det<=0.0 || a<0.0000001) {
                entry = -1.0;
            } else {
                entry = c/(sqrt(det)-b);
                eye += entry*rd;
            }
        }
    }
    return mat3(eye,rd,vec3(entry,0.0,0.0));
}


float azimuth(vec2 p) {
    if (dot(p,p)<0.0000000001) { return 0.25; }
    return atan(p.y,p.x)*0.159154943+0.25;
}
float spiral() { return -fract(time)+0.007*(travel-0.5); }
float squareWave(float x) { return abs(fract(x)-0.5); }
vec2 cylinder(vec3 eye, vec3 ray, float radius) {
    float a = max(0.0001,dot(ray.xz,ray.xz));
    float b = dot(eye.xz,ray.xz);
    float c = dot(eye.xz,eye.xz)-radius*radius;
    float det = b*b-a*c;
    if (det <= 0.0) { return vec2(199.0); }
    float root = sqrt(det);
    return (vec2(-b)+vec2(-root,root))/a;
}

float lightLevel(vec3 p) {
    return 0.71+0.29*sin(6.28318531*spiral()+0.61*p.y+0.49*p.x);
}
vec3 brass(vec3 p, vec3 n, vec3 ray, float patina) {
    vec3 reflection = reflect(ray,n);
    float glint = pow(sat(dot(reflection,normalize(vec3(-0.61,0.77,0.321)))),19.0);
    float strip = 1.0-smoothstep(0.0,0.081,abs(reflection.y-0.56));
    float rim = sq(1.0-sat(-dot(ray,n)));
    float hot = 0.11+0.87*sat(n.y*0.86-0.56*n.x);
    float lamp = pow(sat(dot(reflection,normalize(vec3(0.2,-2.11,0.0)-p))),18.0);
    float wear = 0.43+0.79*patina;
    vec3 gold = mix(vec3(0.18,0.033,0.009),vec3(0.91,0.42,0.093),patina);
    vec3 col = gold*wear*(0.33*hot+0.34*rim+0.014+0.036*lightLevel(p));
    col += vec3(1.81,0.94,0.316)*wear*(0.23*strip+2.71*glint+0.691*lamp);
    return col*(0.37+1.03*polish);
}

// Radial coordinates repeat once per revolution, as the viewer drops two floors.
float course(vec3 p) {
    return (p.y+1.91)/3.27+2.0*spiral();
}

vec3 stacks(vec3 p, vec3 rd) {
    float bearing = azimuth(p.xz)+spiral();
    float shelf = course(p);
    float y = fract(shelf);
    float id = floor(2.0*fract(shelf*0.5));
    float slot = bearing*22.0;
    float x = fract(slot)-0.5;
    float row = floor(8.0*y);

    float patina = 0.17+0.71*noise2(vec2(119.0*x,146.0*y));
    float rib = abs(x);
    vec3 inward = normalize(vec3(-p.x,0.0,-p.z));
    vec3 tangent = vec3(-inward.z,0.0,inward.x);
    float lampX = (0.5-rib)*2.47;
    float lampY = (y-0.61)*3.27;
    float d = length(vec2(lampX,lampY));
    float shine = 0.11+1.37*lamps/(0.31+5.41*d*d);
    vec3 wine = vec3(0.182,0.004,0.002);
    vec3 gilded = vec3(1.06,0.61,0.161);
    float back = smoothstep(0.05,0.31,y)*smoothstep(0.0,0.091,0.5-abs(x));
    vec3 col = wine;
    if (rib < 0.421) {
        float salt = hashCell(ivec2(vec2(floor(22.0*fract(bearing)),id+row)));
        float dy = fract(y*8.0);
        float u = (x+0.5)*(23.0+floor(7.9*salt))+0.46*salt;
        float key = floor(u)+101.0*row;
        float a = hashCell(ivec2(vec2(key,42.0*floor(22.0*fract(bearing))+id)));
        float b = hashCell(ivec2(vec2(key,18.0+row)));
        float height = 0.61+0.31*b;
        float h = dy/height;
        float w = abs(fract(u+0.24*(a-0.46)*dy)-0.5);
        float spine = 0.16+0.88*sqrt(sat(1.0-4.21*sq(w)));
        vec3 leather = mix(vec3(0.043,0.002,0.003),vec3(0.691,0.009,0.012),a);
        if (a < 0.073) { leather = vec3(0.014,0.105,0.096); }
        leather = mix(leather,vec3(0.42,0.12,0.021),step(0.91,b));
        float bands = smoothstep(0.39,0.468,squareWave(h*3.0+0.48));
        float foil = smoothstep(0.29,0.45,squareWave(13.0*h+6.14*a))*step(0.56,h)*step(h,0.81)*step(w,0.31);
        float stamp = 1.0-smoothstep(0.041,0.109,abs(length(vec2(w,(h-0.33)*3.1))-0.19));
        leather += gilded*(0.571*bands+0.61*foil+0.441*stamp)*(0.19+1.11*patina)*(0.24+a);
        col = leather*spine*back*(0.17+0.84*patina);
        if (dy > height || w > 0.479) { col = wine*0.061; }
        if (dy < 0.091) {
            col = wine*(0.29+0.79*patina)+gilded*exp(-76.0*abs(dy-0.063));
        }
        col *= 0.63+0.39*smoothstep(0.021,0.23,dy);
        col *= 0.79+1.29*shine;
    } else {
        float groove = sin(219.91149*x);
        float fluting = sat(0.39+0.57*groove);
        col = wine*(0.21+0.47*patina+1.69*fluting);
        col += vec3(0.27,0.023,0.021)*sq(fluting)*shine;
        float trim = min(abs(0.435-rib),squareWave(y+0.51));
        if (trim < 0.007 || y < 0.069 || y > 0.91) {
            vec3 normal = normalize(inward+0.76*tangent*groove+vec3(0.0,sin(248.0*y),0.0));
            col = brass(p,normal,rd,patina)*2.41;
        }
    }
    col += vec3(1.7,0.46,0.062)*lamps*(0.773*exp(-6.61*d)+0.059*exp(-1.21*d));
    return col;
}

vec3 sconce(vec3 p, vec3 rd, float h, float x) {
    float r = length(vec2(x,h));
    float shade = sqrt(sat(1.0-sq(r/0.186)));
    vec3 col = vec3(6.9,2.36,0.581)*(0.24+0.77*shade)*(0.26+lamps);
    float bezel = min(abs(h+0.041),abs(x-0.114*shade));
    if (bezel < 0.012 || abs(h) > 0.156 || r > 0.162) {
        col = vec3(0.79,0.26,0.051)*(0.043+0.26*shade+0.26*sq(cos(147.0*h)));
    }
    return col;
}

float baluster(float u, float y) {
    float x = (fract(u)-0.5)*0.59;
    float d = length(vec2(x,y));
    float angle = azimuth(vec2(x,y+0.000001));
    float wheel = min(abs(d-0.213)-0.012,abs(d-0.169)-0.006);
    float radial = max(d-0.208,squareWave(angle*10.0)*d*0.71-0.006);
    float rail = min(0.294-abs(x)-0.021,abs(abs(y)-0.274)-0.029);
    float brace = min(rail,min(wheel,min(radial,d-0.041)));
    return min(brace,abs(y-0.343)-0.041);
}

// Project the ray cone onto the gallery cylinder. The stair rises
// along the tangent, so its cross-rail footprint also depends on pitch.
vec2 railWidth(vec3 p, vec3 rd, float dist, float pitch) {
    float r = length(p.xz);
    vec2 n = p.xz/r;
    float rise = pitch/(6.28318531*r);
    float oblique = max(0.047,abs(dot(rd.xz,n)));
    float u = dot(rd.xz,vec2(-n.y,n.x));
    float v = rd.y+rise*u;
    float pixel = dist*0.793/min(resolution.y,1.31*resolution.x);
    return min(vec2(0.153),pixel*sqrt(vec2(1.0+sq(u/oblique),1.0+rise*rise+sq(v/oblique))));
}
float railCover(float dist, float w) {
    return 1.0-smoothstep(-w,w,dist);
}
vec4 overlayRail(vec4 behind, vec3 metal, float depth, float coverage) {
    float t = behind.a;
    if (coverage>=0.5) { t = depth; }
    return vec4(mix(behind.rgb,metal,coverage),t);
}
// A brushed line becomes a broad reflection when its groove is smaller
// than a pixel. Let widely spaced patina survive the finer polish.
vec3 spunGold(vec3 eye, vec3 p, vec3 rd, float u, float v, vec2 w, float inward) {
    float abrasion = 1.0-smoothstep(0.19,0.81,max(11.0*w.x,31.0*w.y));
    float emboss = exp(-sq(36.0*w.y));
    float brush = noise2(vec2(5.0*squareWave(u),v*31.0))-0.5;
    float stain = noise2(vec2(2.38*squareWave(u),v*4.07));
    float wear = 0.29+0.33*stain+0.27*abrasion*brush;
    vec2 radial = normalize(p.xz)*inward;
    vec3 n = normalize(vec3(radial.x,0.29+0.251*emboss*sin(v*31.0),radial.y));
    if (dot(n,rd)>0.0) { n = -n; }
    vec3 metal = brass(p,n,rd,wear);
    float edge = 0.57+0.19*exp(-sq(77.0*w.y))*cos(72.0*v);
    vec3 polishTint = metal/(vec3(1.0)+0.89*metal);
    float catching = max(smoothstep(0.013,0.071,w.x+0.57*w.y),smoothstep(4.1,10.1,length(p-eye)));
    vec3 burnish = vec3(0.087,0.036,0.0063)+vec3(0.271,0.102,0.0081)*catching;
    return polishTint*edge*mix(vec3(1.0),vec3(1.37,0.88,0.41),catching)+burnish*(0.41+0.79*stain);
}

vec4 archive(vec3 eye, vec3 rd) {
    float t = cylinder(eye,rd,8.67).y;
    vec3 p = eye+rd*t;
    vec3 color = stacks(p,rd);
    // Each fluted pier stands clear of its bookcase. Project the bay
    // center back into the cylindrical gallery before testing its shaft.
    float probe = cylinder(eye,rd,8.57).y;
    vec3 back = eye+probe*rd;
    float phi = (floor(22.0*(azimuth(back.xz)+spiral())+0.5)/22.0-spiral())*6.28318531;
    vec2 column = turn(vec2(0.0,-8.57),phi);
    float nearT = cylinder(eye-vec3(column.x,0.0,column.y),rd,0.164).x;
    if (nearT>0.0 && nearT<t) {
        vec3 pos = eye+rd*nearT;
        vec2 radial = normalize(pos.xz-column);
        vec2 along = vec2(-radial.y,radial.x);
        float flute = sin(6.28318531*18.0*azimuth(radial));
        float fillet = squareWave(course(pos)+0.5);
        vec2 bump = radial+0.31*along*flute;
        vec3 n = normalize(vec3(bump.x,0.0,bump.y));
        float candle = exp(-13.0*abs(fract(course(pos))-0.61));
        vec3 oak = vec3(0.219,0.009,0.004)*sq(0.69+0.27*flute);
        color = oak*(0.43+3.71*candle+0.51*noise2(vec2(phi,0.7*pos.y)));
        if (fillet<0.067 || abs(fillet-0.081)<0.009) {
            color = brass(pos,normalize(n+vec3(0.0,0.74*cos(147.0*fillet),0.0)),rd,0.57);
        }
        t = nearT;
    }
    float s = cylinder(eye,rd,8.32).y;
    if (s>0.0 && s<199.0) {
        vec3 lamp = eye+rd*s;
        float lampX = squareWave((azimuth(lamp.xz)+spiral())*22.0+0.5)*2.382;
        float lampY = (fract(course(lamp))-0.61)*3.27;
        if (length(vec2(lampX,lampY)) < 0.186 || (abs(lampY) < 0.24 && lampX < 0.044)) {
            color = sconce(lamp,rd,lampY,lampX);
            t = s;
        }
        float glare = length(vec2(lampX,lampY));
        color += vec3(1.41,0.34,0.032)*lamps*(0.049/(0.012+glare*glare)+0.14*exp(-1.8*glare));
    }
    vec2 rims = cylinder(eye,rd,6.62);
    float rimT = rims.y;
    if (rims.x>0.0 && rims.x<199.0) { rimT = rims.x; }
    // With no rail crossing, only a viewer already on the gallery
    // can see its floor beneath them.
    if (rimT<0.0 || (rimT>=199.0 && dot(eye.xz,eye.xz)>6.62*6.62)) { rimT = 0.0; }
    vec3 rim = eye+rd*rimT;
    float edge = course(rim);
    float gate = fract(edge);
    float a = azimuth(rim.xz)+spiral();
    float u = a*72.0;
    float y = gate*3.27-0.42;
    vec2 w = railWidth(rim,rd,rimT,0.0);
    float frame = railCover(abs(fract(gate+0.0285+0.5)-0.5)*3.27-0.1815,w.y);
    float rail = railCover(max(baluster(u,y),y-0.41),max(w.x,w.y));
    float cover = max(frame,rail);
    float floorY = (floor(edge)-2.0*spiral())*3.27-1.91;
    float floorT = (rim.y-floorY)/max(0.0001,-rd.y)+rimT;
    if (dot(eye.xz,eye.xz)>6.62*6.62 && rd.y< -0.0001) {
        float below = (floor(course(eye))-2.0*spiral())*3.27-1.91;
        float nearTread = (below-eye.y)/rd.y;
        if (rimT==0.0 || nearTread<rimT) {
            floorT = nearTread;
        } else {
            float beyond = max(rims.y,0.0);
            float farY = (floor(course(eye+beyond*rd))-2.0*spiral())*3.27-1.91;
            floorT = (farY-eye.y)/rd.y;
        }
    }
    if (floorT < t && rd.y < 0.0) {
        vec3 q = eye+rd*floorT;
        float radius = length(q.xz);
        float v = azimuth(q.xz)+spiral();
        float grain = noise2(vec2(fract(v)*331.0,radius*68.21));
        float inlay = exp(-87.0*abs(radius-6.91))+exp(-87.0*abs(radius-8.01));
        color = vec3(0.161,0.033,0.009)*(0.13+0.26*grain)+vec3(0.79,0.31,0.092)*inlay;
        color += vec3(1.81,0.47,0.079)*lamps*exp(-22.0*squareWave(v*22.0+0.5))*grain;
        t = floorT;
    }
    if (cover>0.0 && rimT>0.0 && rimT<t) {
        vec3 metal = spunGold(eye,rim,rd,u,y,w,-1.0);
        float rings = 0.49-0.26*exp(-sq(w.y*71.0))*cos(gate*262.0);
        float wash = 0.73+0.19*sin(u*6.28318531);
        return overlayRail(vec4(color,t),metal*mix(wash,rings,frame),rimT,cover);
    }
    return vec4(color,t);
}

float stairsAngle(vec3 p) {
    return azimuth(p.xz)+0.007*(travel-0.5);
}
float pitchHeight(vec3 p) {
    return 13.08*(fract((p.y+1.91)/13.08+stairsAngle(p)+0.5)-0.5);
}

vec4 sphereHit(vec3 eye, vec3 ray, vec3 center, float radius) {
    vec3 q = eye-center;
    float b = dot(q,ray);
    vec3 h = q-b*ray;
    float delta = radius*radius-dot(h,h);
    if (delta <= 0.0 || b >= 0.0) { return vec4(0.0,0.0,0.0,199.0); }
    float f = sqrt(delta);
    return vec4((h-f*ray)/radius,-b-f);
}

vec3 patinated(vec3 p, vec3 n, vec3 rd, vec2 uv) {
    float broadWear = fbm(uv * 11.5);
    float fineBrush = noise2(uv * vec2(52.0, 140.0));
    float microPit = noise2(uv * 195.0);
    float patina = sat(0.223 + 0.189 * broadWear + 0.221 * fineBrush + 0.131 * microPit);

    // Subtle brushed bronze normal without noisy blotch distortion
    vec3 bent = normalize(n + vec3(0.065 * (fineBrush - 0.5), 0.055 * (broadWear - 0.5), 0.065 * (microPit - 0.5)));
    vec3 r = reflect(rd, bent);
    float y = sat(0.48 + 0.52 * r.y);
    float a = azimuth(r.xz) + spiral();
    float c = squareWave(22.0 * a);
    float lamp = exp(-5.2 * c - 11.5 * abs(y - 0.66));
    float skylight = pow(sat(dot(r, normalize(vec3(-0.46, 0.85, 0.24)))), 14.0);
    float fres = 0.18 + 0.82 * pow(1.0 - sat(-dot(bent, rd)), 3.0);

    // Warm hand-rubbed golden-brass ridges + deep antique umber-bronze hollows + whisper of verdigris oxidation
    vec3 darkBronze = vec3(0.073, 0.027, 0.016);
    vec3 warmBrass = vec3(0.621, 0.30, 0.118);
    vec3 verdigris = vec3(0.055, 0.19, 0.17);
    vec3 baseMetal = mix(darkBronze, warmBrass, smoothstep(0.24, 0.78, patina));
    float oxid = smoothstep(0.72, 0.90, 1.0 - broadWear) * (1.0 - smoothstep(0.35, 0.85, n.y));
    baseMetal = mix(baseMetal, verdigris, oxid * 0.32);

    float arc = max(0.0,1.0-abs(r.y-0.671)*6.71);
    vec3 sheen = brass(p,bent,rd,0.29+0.56*patina);
    sheen += vec3(0.59,0.333,0.137)*sq(arc)*sat(0.11-r.x);
    vec3 sunGlint = vec3(2.17, 1.51, 0.91) * (skylight * 1.85 + lamp * 2.15) * (0.45 + 0.65 * polish);
    float scuff = noise2(uv*vec2(23.0,871.0));
    float hairline = smoothstep(0.71,0.91,scuff)*(0.16+0.49*patina);
    vec3 aged = vec3(0.091,0.057,0.031)*hairline;
    return aged+baseMetal * (0.117 + 0.293 * lightLevel(p)) + sheen * 0.56 + sunGlint * (0.16 + 0.49 * fres);
}

// Etched antique golden celestial finial globe on foreground newel post (rich brass luster, crisp meridian lines)
vec3 finial(vec3 p, vec3 n, vec3 rd) {
    float a = azimuth(n.xz);
    vec2 uv = vec2(2.0 * a, asin(clamp(n.y, -1.0, 1.0)) * 0.31830989);
    float meridian = squareWave(a * 16.0);
    float circle = squareWave(uv.y * 9.0 + 0.5);
    float ecliptic = squareWave(dot(n, vec3(0.21, 0.64, -0.37)) * 5.0);
    float line = min(circle, min(meridian, ecliptic));
    // Fine engraved gilt star-chart grid lines
    float groove = 1.0 - smoothstep(0.008, 0.032, line);
    float equator = 1.0 - smoothstep(0.003, 0.018, abs(abs(n.y) - 0.055));
    vec3 col = patinated(p, n, rd, uv * 0.55);
    float compass = abs(abs(n.y)-0.412);
    float etch = squareWave(a*48.0+0.5);
    float marker = 1.0-smoothstep(0.016,0.041,compass+etch*0.21);
    col += vec3(0.67,0.313,0.093)*marker;
    // Warm sunlit upper-left sheen across the spherical celestial finial
    float keyLit = sat(dot(n, normalize(vec3(-0.52, 0.78, -0.34))));
    col *= 0.73 + 0.65 * keyLit;
    col = mix(col, vec3(1.45, 0.94, 0.34) * (0.55 + 0.75 * keyLit), sat(groove * 0.68 + equator * 0.85));
    return col;
}

// Translucent etched golden-amber central armillary lantern sphere
vec3 globeLight(vec3 n, vec3 rd, float t) {
    float u = azimuth(n.xz);
    float line = min(squareWave(u * 16.0 + 0.5), squareWave(n.y * 5.0 + 0.5));
    float ecliptic = squareWave(dot(n, vec3(0.28, 0.76, -0.32)) * 4.0);
    float filigree = min(line, ecliptic);
    float wireMask = smoothstep(0.036, 0.093, filigree);
    float swirl = fbm(vec2(14.0 * cos(u * 6.28318531 + t) + n.y * 5.2, 18.0 * n.y + 9.0 * sin(u * 6.28318531 + t)));
    float centerHot = pow(sat(-dot(rd, n)), 1.65);
    float limbWarm = pow(1.0 - sat(-dot(rd, n)), 2.2);

    vec3 deepAmber = vec3(0.39, 0.11, 0.032);
    vec3 coreGold = vec3(2.81, 1.51, 0.531);
    vec3 glass = mix(deepAmber, coreGold, sat(0.051 + 0.631 * centerHot + 0.371 * (swirl-0.37))) * (0.457 + 0.753 * lamps);
    glass += vec3(1.45, 0.78, 0.24) * limbWarm * 0.55;
    vec3 darkBrassWire = vec3(0.071, 0.037, 0.011) * (0.65 + 0.65 * centerHot);
    // Refract into the globe. Evaluate both the far engraving and a
    // small, flickering flame along the resulting internal chord.
    float mu = sat(-dot(rd,n));
    vec3 inside = 0.699*rd+(0.699*mu-sqrt(0.511399+0.488601*mu*mu))*n;
    vec3 back = n-2.0*inside*dot(n,inside);
    float rear = min(squareWave(16.0*azimuth(back.xz)+0.5),squareWave(back.y*5.0+0.5));
    vec3 heart = n+inside*sat(-dot(n,inside));
    float ember = exp(-21.0*dot(heart,heart))*(0.79+0.21*sin(t*7.0+3.0*swirl));
    vec3 r = reflect(rd,n);
    float window = pow(sat(dot(r,normalize(vec3(-0.62,0.79,-0.36)))),29.0);
    glass *= 0.56+0.44*smoothstep(0.01,0.119,rear);
    glass += vec3(5.91,3.73,1.31)*ember*lamps;
    return mix(darkBrassWire,glass,wireMask)+vec3(2.7,1.631,0.74)*window;
}

// The helix and the camera share a screw motion. Cut a horizontal tread
// at each rise and use the radial planes for the risers between treads.
vec4 steps(vec3 eye, vec3 rd, vec4 behind) {
    vec4 hit = behind;
    vec2 inside = cylinder(eye,rd,3.88);
    float last = min(cylinder(eye,rd,6.65).y,hit.a);
    float dy = 0.068125;
    float clocking = 0.007*(travel-0.5);
    if (rd.y < -0.001) {
        float tick = floor((eye.y+3.31)/dy);
        float stride = -dy/rd.y;
        float dist = 0.0;
        // Angular speed outside the well is bounded by horizontal speed
        // divided by inner radius. Never jump across the entry to the well.
        float maxTick = 1.001+15.28*length(rd.xz)*stride/3.88;
        for (int i = 0; i < 128; i++) {
            dist = (eye.y+3.31-dy*tick)/(-rd.y);
            if (dist > last) { break; }
            if (dist > inside.x && dist < inside.y) {
                float skip = ceil((inside.y-dist)/stride);
                tick -= skip;
                dist = (eye.y+3.31-dy*tick)/(-rd.y);
                if (dist > last) { break; }
            }
            vec3 p = eye+rd*dist;
            float angle = -stairsAngle(p);
            float v = 96.0*(fract(angle+tick/96.0+0.5)-0.5);
            if (abs(v)>6.01+maxTick) {
                float spare = floor((abs(v)-6.01)/maxTick);
                if (dist<=inside.x) { spare = min(spare,max(0.0,floor((inside.x-dist)/stride)-1.0)); }
                tick -= 1.0+spare;
                continue;
            }
            float radius = length(p.xz);
            if (abs(v) <= 0.5 && radius >= 3.88 && radius <= 6.65) {
                float u = radius-3.88;
                float rim = min(u,2.77-u);
                // Measure the stair pixel along and across the tread.
                // Roll the perforations down to their average open area.
                float pixel = dist*0.751/min(resolution.y,resolution.x*1.31);
                vec2 outward = p.xz/radius;
                float slope = 1.0/max(0.059,-rd.y);
                float du = pixel*sqrt(1.0+sq(dot(outward,rd.xz)*slope));
                float dv = pixel*sqrt(1.0+sq(dot(vec2(-outward.y,outward.x),rd.xz)*slope))*15.279/radius;
                float metal = noise2(vec2(7.0*u,3.71*v+tick));
                float brush = noise2(vec2(37.0*u,11.0*v+tick))-0.5;
                metal += 0.29*brush*(1.0-smoothstep(0.39,0.97,max(37.0*du,11.0*dv)));
                vec2 punch = vec2(squareWave(u*5.71+0.5),abs(v)*1.97);
                float hole = length(punch);
                float width = min(0.39,max(du*5.71,dv*1.97));
                float clear = 1.0-smoothstep(0.129,0.37,width);
                float voids = mix(0.33,railCover(hole-0.337,width),clear);
                float bevel = mix(0.089,railCover(abs(hole-0.353)-0.047,width),clear);
                vec3 hot = brass(p,vec3(0.0,1.0,0.0),rd,metal);
                hot /= vec3(1.0)+hot*1.41;
                vec3 col = vec3(0.057,0.026,0.021)*(0.61+0.89*metal);
                float trim = railCover(abs(abs(v)-0.436)-0.026,dv)*min(1.0,0.045/dv);
                float strand = railCover(abs(abs(v)-0.311+0.087*cos(35.88*u))-0.019,dv);
                col += hot*(0.331*strand+0.691*bevel);
                col *= 1.0-0.87*voids;
                col += (vec3(0.151,0.057,0.013)+hot)*trim;
                if (rim < 0.086) { col += hot*0.51; }
                col += vec3(0.17,0.047,0.012)*metal*sq(sin(6.283185*angle*11.0+69.11504*fract(time)));
                hit = vec4(col*(0.26+0.74*smoothstep(0.0,0.19,rim)),dist);
                break;
            }
            if (abs(v) < 6.0) {
                vec2 edge = turn(vec2(0.0,-1.0),6.28318531*((tick-0.5)/96.0-clocking));
                vec2 right = vec2(-edge.y,edge.x);
                float denom = dot(rd.xz,right);
                if (abs(denom) > 0.00001) {
                    float t = -dot(eye.xz,right)/denom;
                    vec3 q = eye+rd*t;
                    float r = dot(q.xz,edge);
                    if (t >= dist && t < min(dist+stride,last) && r > 3.88 && r < 6.65) {
                        float lathe = 0.361+0.149*sin(31.0*r)+0.29*noise2(vec2(11.0*r,tick));
                        hit = vec4(vec3(0.069,0.024,0.009)*(0.23+lathe),t);
                        break;
                    }
                }
            }
            tick -= 1.0;
        }
    }
    // A second rail hugs the edge of the stair beside the galleries.
    float outer = cylinder(eye,rd,6.51).y;
    if (outer > 0.0 && outer < hit.a) {
        vec3 p = eye+outer*rd;
        float v = 6.54*(fract((p.y+3.31)/6.54-stairsAngle(p)+0.5)-0.5);
        float u = stairsAngle(p)*72.0;
        float d = baluster(u,(v-0.49)*0.84);
        vec2 w = railWidth(p,rd,outer,-6.54);
        float cover = railCover(max(d,v-0.87),max(w.x,0.84*w.y));
        float band = railCover(min(abs(v-0.92)-0.048,abs(v)-0.103),w.y);
        if (max(cover,band)>0.0) {
            vec3 gilt = spunGold(eye,p,rd,u,v,w,-1.0);
            hit = overlayRail(hit,gilt*(0.79+0.19*band),outer,max(cover,band));
        }
    }
    float chainR = cylinder(eye,rd,6.39).y;
    if (chainR > 0.0 && chainR < hit.a) {
        vec3 p = eye+chainR*rd;
        float v = 6.54*(fract((p.y+3.31)/6.54-stairsAngle(p)+0.5)-0.5);
        float x = 1.67*squareWave(stairsAngle(p)*24.0+0.5);
        float d = length(vec2(x,v-1.48));
        if (d < 0.144 || (x < 0.023 && v > 0.89 && v < 1.56)) {
            vec3 lit = vec3(0.116,0.043,0.013);
            if (d < 0.125 && abs(v-1.48) < 0.103) {
                lit += vec3(5.7,2.08,0.42)*lamps;
            }
            hit = vec4(lit,chainR);
        }
        float shine = lamps*0.031/(0.019+d*d);
        hit = vec4(hit.rgb+vec3(1.06,0.32,0.061)*shine,hit.a);
    }
    // Far wall first, then the near wall in reverse radial order.
    for (int side = 0; side<2; side++) {
        for (int ring = 0; ring<3; ring++) {
            int j = 2-ring;
            if (side==1) { j = ring; }
            float radius = 3.88+0.051*(float(j)-1.0);
            vec2 roots = cylinder(eye,rd,radius);
            float t = roots[1-side];
            if (t < 0.0 || t > hit.a) { continue; }
            vec3 p = eye+t*rd;
            float v = 6.54*(fract((p.y+3.31)/6.54-stairsAngle(p)+0.5)-0.5);
            float u = -stairsAngle(p)*48.0;
            float dist = baluster(u,(v-0.47)*0.81);
            vec2 w = railWidth(p,rd,t,-6.54);
            float cover = 0.0;
            if (j==1) {
                float support = max(min(dist,v-0.104),max(v-0.87,-0.23-v));
                cover = railCover(support,max(1.161*w.x,0.81*w.y));
            }
            float cap = railCover(abs(v-0.935)-0.081,w.y);
            if (max(cap,cover)<=0.0) { continue; }
            vec3 metal = spunGold(eye,p,rd,u,v,w,1.0);
            float recess = smoothstep(-0.18-w.y,-0.18+w.y,v)*(1.0-smoothstep(0.014-w.y,0.014+w.y,v));
            metal *= 1.0-0.86*recess;
            if (cap>0.0) {
                vec3 n = normalize(vec3(p.x,53.0*(v-0.935),p.z));
                if (dot(n,rd)>0.0) { n = -n; }
                float rim = 0.53-0.17*cos(212.0*v)*exp(-sq(173.0*w.y));
                vec3 top = brass(p,n,rd,0.41);
                metal = mix(metal,top*rim,cap);
            }
            hit = overlayRail(hit,metal,t,max(cap,cover));
        }
    }
    // Solid boss at the top of every fourth post, repeated on deeper turns.
    for (int j = 0; j < 12; j++) {
        float a = float(j)/12.0-0.029;
        vec2 q = turn(vec2(0.0,-3.88),6.28318531*(a-clocking));
        float t = dot(q-eye.xz,rd.xz)/max(0.0001,dot(rd.xz,rd.xz));
        if (t < 0.0 || t > hit.a+0.36) { continue; }
        float top = -2.176+6.54*a;
        top += 6.54*floor((eye.y+rd.y*t-top)/6.54+0.5);
        vec3 center = vec3(q.x,top,q.y);
        vec4 h = sphereHit(eye,rd,center,0.105);
        if (h.a < hit.a) {
            vec3 p = eye+rd*h.a;
            hit = vec4(finial(p,h.xyz,rd),h.a);
        }
        vec4 base = sphereHit(eye,rd,center-vec3(0.0,0.118,0.0),0.081);
        if (base.a < hit.a) {
            float rib = sin(base.y*19.0);
            vec3 n = normalize(base.xyz+vec3(0.0,0.37*rib,0.0));
            hit = vec4(brass(eye+base.a*rd,n,rd,0.65)*(0.79+0.66*rib),base.a);
        }
    }

    // The near rail has a horizontal lip wide enough to catch a moving reflection.
    if (rd.y < -0.001) {
        float dist = (-0.894-eye.y)/rd.y;
        for (int k = 0; k < 5; k++) {
            vec3 pos = eye+dist*rd;
            float r2 = max(dot(pos.xz,pos.xz),0.01);
            float tangent = rd.y+2.08175*(pos.x*rd.z-pos.z*rd.x)/r2;
            if (abs(tangent) < 0.001) { break; }
            dist -= (pos.y+0.894+13.08*stairsAngle(pos))/tangent;
        }
        vec3 p = eye+dist*rd;
        float u = stairsAngle(p);
        float v = length(p.xz)-5.09;
        if (u > -0.095 && u < 0.046 && dist > 0.0 && dist < hit.a && abs(v) <= 0.073 && abs(pitchHeight(p)-1.016) < 0.007) {
            vec3 n = normalize(vec3(-0.411*p.z,5.09,0.411*p.x)+vec3(p.x,0.0,p.z)*sin(61.0*v)*0.16);
            vec3 bronze = patinated(p,n,rd,vec2(u*34.0,v));
            float worn = smoothstep(0.037,0.059,abs(v)+0.017*noise2(vec2(371.0*u,71.0*v)));
            float scuff = smoothstep(0.47,0.81,noise2(vec2(193.0*u,93.0*v)));
            vec3 lacquer = vec3(0.131,0.011,0.004)*(0.39+0.71*lightLevel(p));
            bronze = mix(bronze,0.57*bronze+lacquer,(1.0-worn)*(1.0-scuff));
            bronze += vec3(0.41,0.173,0.031)*worn*sq(sat(0.71-0.53*rd.x));
            float trim = 1.0-smoothstep(0.002,0.005,abs(abs(v)-0.058));
            hit = vec4(bronze+vec3(0.46,0.21,0.093)*trim,dist);
        }
    }
    // Far wall first, then the near wall in reverse radial order.
    for (int side = 0; side<2; side++) {
        for (int ring = 0; ring<3; ring++) {
            int j = 2-ring;
            if (side==1) { j = ring; }
            float radius = 5.09+0.067*(float(j)-1.0);
            vec2 roots = cylinder(eye,rd,radius);
            float t = roots[1-side];
            if (t < 0.0 || t > hit.a) { continue; }
            vec3 p = eye+t*rd;
            if (stairsAngle(p) > 0.046 || stairsAngle(p) < -0.095) { continue; }
            float v = pitchHeight(p);
            float u = stairsAngle(p)*48.0;
            float dist = baluster(u,(v-0.47)*0.81);
            vec2 w = railWidth(p,rd,t,13.08);
            float cover = 0.0;
            if (j==1) {
                float support = max(min(dist,v-0.104),max(v-0.87,-0.23-v));
                cover = railCover(support,max(0.891*w.x,0.81*w.y));
            }
            float cap = railCover(abs(v-0.935)-0.081,w.y);
            if (max(cap,cover)<=0.0) { continue; }
            vec3 metal = spunGold(eye,p,rd,u,v,w,1.0);
            float recess = smoothstep(-0.18-w.y,-0.18+w.y,v)*(1.0-smoothstep(0.014-w.y,0.014+w.y,v));
            metal *= 1.0-0.86*recess;
            if (cap>0.0) {
                vec3 n = normalize(vec3(p.x,53.0*(v-0.935),p.z));
                if (dot(n,rd)>0.0) { n = -n; }
                float rim = 0.53-0.17*cos(212.0*v)*exp(-sq(173.0*w.y));
                vec3 top = patinated(p,n,rd,vec2(u*0.74,v));
                metal = mix(metal,top*rim,cap);
            }
            hit = overlayRail(hit,metal,t,max(cap,cover));
        }
    }
    for (int j = 0; j < 2; j++) {
        float a = float(j)/16.0-0.019;
        vec2 q = turn(vec2(0.0,-5.09),6.28318531*(a-clocking));
        float t = dot(q-eye.xz,rd.xz)/max(0.0001,dot(rd.xz,rd.xz));
        if (t < 0.0 || t > hit.a+0.36) { continue; }
        float top = -0.744-13.08*a;
        top += 13.08*floor((eye.y+rd.y*t-top)/13.08+0.5);
        vec3 center = vec3(q.x,top,q.y);
        vec4 h = sphereHit(eye,rd,center,0.105);
        if (h.a < hit.a) {
            vec3 p = eye+rd*h.a;
            hit = vec4(finial(p,h.xyz,rd),h.a);
        }
        vec4 base = sphereHit(eye,rd,center-vec3(0.0,0.118,0.0),0.081);
        if (base.a < hit.a) {
            float rib = sin(base.y*19.0);
            vec3 n = normalize(base.xyz+vec3(0.0,0.37*rib,0.0));
            hit = vec4(brass(eye+base.a*rd,n,rd,0.65)*(0.79+0.66*rib),base.a);
        }
    }
    return hit;
}

// Intersect the axial caps and the inside and outside faces of a band.
// Return the visible face normal and its distance along the eye ray.
vec4 bandHit(vec3 q, vec3 rd, vec3 axis, float radius, float halfWidth, float thickness, float limit) {
    float a = dot(q,axis);
    float b = dot(rd,axis);
    vec3 u = q-axis*a;
    vec3 v = rd-axis*b;
    float den = dot(v,v);
    vec4 hit = vec4(0.0,0.0,0.0,limit);
    if (abs(b) > 0.00001) {
        float side = 2.0*step(0.0,b)-1.0;
        float t = (-a-side*halfWidth)/b;
        if (t > 0.0 && t < hit.a && abs(length(q+rd*t-axis*(a+t*b))-radius) < thickness) {
            hit = vec4(-axis*side,t);
        }
    }
    if (den > 0.00001) {
        float center = -dot(u,v)/den;
        vec3 delta = u+v*center;
        float d = dot(delta,delta);
        for (int i = 0; i < 2; i++) {
            float side = 1.0-2.0*float(i);
            float r = radius+side*thickness;
            if (r*r > d) {
                float t = center-side*sqrt((r*r-d)/den);
                if (t > 0.0 && t < hit.a && abs(a+t*b) < halfWidth) {
                    hit = vec4((u+t*v)*(side/r),t);
                }
            }
        }
    }
    return hit;
}

vec4 orreryHit(vec3 eye, vec3 rd, vec4 behind, vec3 origin, float scale, float t) {
    vec3 q = (eye-origin)/scale;
    float reach = dot(-q,rd);
    vec3 offset = q+reach*rd;
    if (reach < 0.0 || dot(offset,offset) > 6.36 || (reach-2.53)*scale > behind.a) { return behind; }
    vec4 hit = vec4(behind.rgb,behind.a/scale);
    vec4 sun = sphereHit(q,rd,vec3(0.0),0.508);
    vec3 gold = vec3(1.0,0.472,0.132);
    if (sun.a < hit.a) {
        hit = vec4(globeLight(sun.xyz,rd,t),sun.a);
    }
    float phase = t+orbit*0.76;
    float ink = 0.0;
    float cut = 0.0;
    float polishKey = 0.0;
    vec3 normal = vec3(0.0);
    for (int j = 0; j < 10; j++) {
        if (j > 4 && scale < 0.85) { break; }
        float i = float(j);
        // Each smaller orbit lies inside the previous one. Bound the remaining
        // bands and planets against the visible segment, including the outer bosses.
        float ring = 2.04-0.141*i;
        float bound = ring+max(0.04,0.214-0.036*i);
        float gap = max(0.0,reach-hit.a);
        if (dot(offset,offset)+gap*gap > bound*bound) { break; }
        float theta = phase+2.113*i;
        float lean = 0.68+1.12*sin(theta+i);
        float width = 0.027+0.011*sin(i*4.2);
        if (j == 0) { lean = -0.069+0.15*(orbit-0.5); width = 0.144; }
        if (j == 1) { lean = 1.5707963; width = 0.049; }
        if (j == 2) { lean = 0.851; width = 0.067; }
        vec3 axis = vec3(cos(theta)*sin(lean),cos(lean),sin(theta)*sin(lean));
        vec3 tangent = vec3(-sin(theta),0.0,cos(theta));
        vec3 bitangent = cross(tangent,axis);
        vec4 h = bandHit(q,rd,axis,ring,width,0.019,hit.a);
        if (h.a < hit.a) {
            vec3 pos = q+rd*h.a;
            float u = azimuth(vec2(dot(pos,bitangent),dot(pos,tangent)));
            float v = dot(pos,axis)/width;
            float tooth = squareWave(u*153.0)*0.71;
            float pixel = h.a*0.719/min(resolution.y,resolution.x*1.31);
            float span = min(0.179,pixel/max(0.23,abs(dot(rd,h.xyz))));
            float along = span/(ring*6.28318531);
            float across = min(0.47,span/width);
            float smudge = min(0.29,max(across,along*44.8));
            float edge = abs(v);
            float line = abs(edge-0.776);
            float disc = floor(20.0*fract(u));
            vec2 stamp = vec2((fract(u*20.0)-0.5)*2.24,v);
            float crest = length(stamp);
            float phaseShift = 0.639*cos(disc*0.62831853);
            float lunar = min(0.421-crest,length(stamp+vec2(phaseShift,0.0))-0.406);
            float halo = abs(crest-0.57);
            float spoke = squareWave(azimuth(stamp)*8.0);
            float rosette = max(crest-0.41,spoke*crest-0.023);
            float stud = length(vec2(1.09-abs(stamp.x),v));
            float filigree = min(abs(crest-0.59),abs(v-0.47*cos(6.28318531*60.0*u)));
            float toothWidth = min(0.43,108.63*along);
            float cutter = railCover(tooth-0.128,toothWidth);
            cut = 0.66*cutter*railCover(0.73-edge,across);
            ink = 0.71*railCover(min(line-0.046,0.94-edge),across);
            if (j == 0 || j == 2) {
                cut = mix(cut,0.79,railCover(edge-0.72,across));
                float medal = min(min(-lunar,stud-0.117),min(filigree,halo)-0.032);
                ink = max(ink,0.91*railCover(medal,smudge));
                if (fract(disc*0.5)<0.1) { ink = max(ink,railCover(rosette,smudge)); }
                ink = max(ink,railCover(0.64-edge,across)*railCover(tooth-0.073,toothWidth));
            }
            float enamel = 1.0-smoothstep(0.31,1.13,max(along*224.0,across*7.0));
            polishKey = 0.48+0.34*enamel*(noise2(vec2(224.0*u,7.0*v))-0.5);
            normal = normalize(h.xyz+axis*(0.064*sin(11.0*v)*exp(-sq(8.0*across))+0.118*ink));
            hit = vec4(vec3(0.0),h.a);
        }
        // Raised rosettes pivot with the equatorial band. Resolve the
        // bosses separately so that they break its silhouette at grazing angles.
        if (j==0 && scale>0.85) {
            for (int k = 0; k<4; k++) {
                float a = 0.851+1.57079633*float(k);
                vec3 radial = tangent*cos(a)+bitangent*sin(a);
                vec3 side = cross(axis,radial);
                vec3 mount = radial*ring;
                vec4 boss = sphereHit(q,rd,mount,0.209);
                if (boss.a>=hit.a) { continue; }
                vec2 st = vec2(dot(boss.xyz,side),dot(boss.xyz,axis));
                float d = length(st);
                float spoke = squareWave(azimuth(st)*12.0)*d;
                float lip = min(abs(d-0.79),abs(d-0.63));
                float flutes = cos(43.0*d);
                float carving = (1.0-smoothstep(0.029,0.061,spoke))*smoothstep(0.13,0.31,d);
                ink = max(1.0-smoothstep(0.031,0.069,lip),carving);
                cut = smoothstep(0.21,0.39,d)*0.77*(1.0-ink);
                normal = normalize(boss.xyz+radial*(0.37*flutes+ink));
                polishKey = 0.49+0.29*flutes;
                hit = vec4(vec3(0.0),boss.a);
            }
        }
        if (j < 5) {
            float a = 0.497+i*0.367;
            vec3 pos = (tangent*cos(a)+bitangent*sin(a))*ring;
            vec4 planet = sphereHit(q,rd,pos,0.137-0.019*i);
            if (planet.a < hit.a) {
                normal = planet.xyz;
                cut = 0.3;
                ink = 0.41;
                polishKey = 0.23+0.72*sq(sin(13.0*planet.y));
                hit = vec4(vec3(0.0),planet.a);
            }
        }
    }
    if (dot(normal,normal) > 0.5) {
        vec3 p = q+rd*hit.a;
        vec3 facing = normalize(-p);
        float lit = sat(dot(facing,normal));
        float rim = sq(1.0-sat(-dot(rd,normal)));
        vec3 metal = brass(p+vec3(0.0,-2.11,0.0),normal,rd,0.217+0.567*polishKey);
        metal += gold*(0.013+0.31*lit+0.053*rim)*(0.45+0.68*polishKey);
        hit = vec4(metal*(1.12-cut)+gold*ink*(0.41+0.691*lit),hit.a);
    }
    return vec4(hit.rgb,hit.a*scale);
}

vec4 mobile(vec3 eye, vec3 rd, vec4 before, vec3 anchor, float size, float t) {
    vec4 hit = orreryHit(eye,rd,before,anchor,size,t);
    vec3 q = (eye-anchor)/size;
    float wire = cylinder(q,rd,0.021).x;
    if (wire > 0.0 && wire*size < hit.a) {
        vec3 p = q+rd*wire;
        if (p.y >= -2.31 && (size<0.85 || p.y<1.934)) {
            float joint = sq(sin(51.0*p.y));
            hit = vec4(vec3(0.41,0.18,0.051)*(0.14+0.78*joint),wire*size);
        }
    }
    // Adjacent suspension links use perpendicular planes. The same
    // cap and bore intersections used on the orbits give each link depth.
    if (size>0.85 && abs(q.x*rd.z-q.z*rd.x)<0.074) {
        float d = -dot(q.xz,rd.xz)/max(0.0001,dot(rd.xz,rd.xz));
        float first = max(0.0,floor((q.y+d*rd.y-1.963)/0.081)-2.0);
        if (q.y+d*rd.y>1.803) {
            for (int j = 0; j<6; j++) {
                float index = first+float(j);
                float angle = 0.43+1.57079633*index;
                vec3 axis = vec3(cos(angle),0.0,sin(angle));
                vec3 local = q-vec3(0.0,1.963+index*0.081,0.0);
                vec4 link = bandHit(local,rd,axis,0.054,0.011,0.011,hit.a/size);
                if (link.a*size<hit.a && dot(link.xyz,link.xyz)>0.0) {
                    vec3 pos = local+link.a*rd;
                    vec3 n = normalize(link.xyz+0.31*normalize(pos));
                    float shine = sq(sat(0.53+0.51*n.y-0.29*n.x));
                    vec3 alloy = brass(pos,n,rd,0.71)+vec3(1.39,0.691,0.161)*shine*(0.31+polish);
                    hit = vec4(vec3(0.17,0.061,0.011)+alloy/(vec3(1.0)+0.51*alloy),link.a*size);
                }
            }
        }
    }
    if (abs(q.x*rd.z-q.z*rd.x) < 0.19) {
        for (int k = 0; k < 10; k++) {
            float signY = 2.0*step(5.0,float(k))-1.0;
            float f = fract(0.2*float(k));
            if (size>0.85 && signY>0.0 && k>5) { break; }
            vec3 pos = vec3(0.0,signY*(1.81+f*0.65),0.0);
            vec4 h = sphereHit(q,rd,pos,0.062+0.058*sq(cos(f*7.91)));
            if (h.a*size < hit.a) {
                hit = vec4(brass(q+rd*h.a,h.xyz,rd,0.71),h.a*size);
            }
        }
    }
    return hit;
}

vec4 draw(vec2 uv) {
    float t = 6.28318531*fract(time);
    mat3 shot = bookView(uv);
    vec3 eye = shot[0];
    vec3 rd = shot[1];
    if (shot[2].x<0.0) { return vec4(0.009,0.002,0.001,0.0); }
    vec4 hit = steps(eye,rd,archive(eye,rd));
    vec3 anchor = vec3(-0.093,-2.091+0.102*cos(t),0.17);
    hit = mobile(eye,rd,hit,anchor,1.091,t);
    hit = mobile(eye,rd,hit,vec3(-1.68,-6.84+0.46*sin(t),0.79),0.41,t+1.21);
    hit = mobile(eye,rd,hit,vec3(0.77,-9.86,1.41),0.36,t+4.71);
    hit = mobile(eye,rd,hit,vec3(0.0,-16.33,2.62),0.67,t-1.37);
    vec3 p = eye+rd*hit.a;
    // Integrate through the air column. Keep gallery lamps visible in the haze.
    float smoke = 1.0-exp(-0.039*veil*hit.a*(0.34+2.31*smoothstep(3.27,18.0,-p.y)));
    vec3 mist = vec3(0.184,0.091,0.071)+vec3(1.79,0.829,0.264)*smoothstep(7.1,27.0,-p.y);
    vec3 col = mix(hit.rgb,mist,smoke);
    vec3 offset = anchor-eye;
    float along = min(hit.a,dot(offset,rd));
    float distanceSun = length(offset-rd*along);
    col += vec3(0.547,0.217,0.061)*exp(-1.9*distanceSun)*lamps;
    float shafts = 0.0;
    for (int i = 0; i < 19; i++) {
        float dist = (float(i)+0.5)*min(15.0,hit.a)/19.0;
        vec3 a = eye+dist*rd;
        vec2 b = vec2(a.x+0.43*a.y+3.59,a.z+1.46+0.097*a.y);
        if (dot(b,b)>29.0) { continue; }
        float shadow = noise2(b*vec2(3.6,0.91)+vec2(0.0,0.23*sin(t)));
        float u = b.x+0.813*b.y;
        float curtain = exp(-sq((u+0.591)*6.31))+0.67*exp(-sq((u-0.43)*5.27));
        float slit = sq(sq(cos(4.17*u)));
        float ray = (0.29+sq(shadow))*(0.111+1.219*curtain+0.513*slit)*exp(-0.63*dot(b,b));
        shafts += ray;
    }
    col += vec3(1.14,0.71,0.381)*shafts*veil*min(15.0,hit.a)*0.049;
    return vec4(col*vec3(1.039,0.956,1.017),hit.a+shot[2].x);
}

void main() { fragColor = draw(v_texCoord); }
