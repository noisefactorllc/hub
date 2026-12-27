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
uniform float spread;
uniform float wind;
uniform float veil;
uniform float resin;
uniform float sunset;
uniform float focus;
uniform float motes;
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

vec3 rigFrame(vec3 p) {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3(1.0,1.0,-1.0);
}

// Return the limestone planting site and the tree's growth scale.
vec3 groveSite(float tree) {
    if (tree==0.0) { return vec3(-2.86,7.53,1.0); }
    if (tree==1.0) { return vec3(2.76,15.51,0.77); }
    if (tree==2.0) { return vec3(-5.16,18.2,0.73); }
    if (tree<9.0) {
        float rnd = hashCell(ivec2(vec2(tree,55.0)));
        return vec3(-12.7+2.74*(tree-3.0)+0.53*rnd,12.61+1.91*(tree-3.0)+1.9*rnd,0.31+0.28*rnd);
    }
    if (tree==9.0) { return vec3(-9.71,0.93,0.86); }
    if (tree==10.0) { return vec3(-4.62,-7.81,0.80); }
    if (tree==11.0) { return vec3(1.03,-10.38,0.71); }
    if (tree==12.0) { return vec3(-13.92,7.09,0.47); }
    if (tree==13.0) { return vec3(-13.45,-4.85,0.55); }
    if (tree==14.0) { return vec3(-10.5,-11.82,0.42); }
    if (tree==15.0) { return vec3(-7.29,-12.28,0.42); }
    if (tree==16.0) { return vec3(-13.69,-0.71,0.37); }
    return vec3(1.6,-4.32,0.46);
}

vec3 authoredEye() {
    float t = 6.28318531*fract(time);
    return vec3(0.11+1.28*(travel-0.5),1.81+0.71*(altitude-0.5)+0.057*sin(3.0*t),-0.33+1.72*(approach-0.5)+0.27*sin(2.0*t));
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 pos = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),7.0);
    // Keep a low travelling lens clear of the high bedding plane.
    float floorY = 1.13-0.057*pos.x;
    // Raise a crossing over the umbrella of branches. Read the same
    // sites used for the wood, including the smaller hillside trees.
    if (pos.x<8.0 && pos.x> -21.0 && pos.z<30.0 && pos.z> -19.0) {
        for (int i = 0; i<18; i++) {
            vec3 site = groveSite(float(i));
            float r = length(pos.xz-site.xy)/site.z;
            float crown = 1.0-smoothstep(4.66,6.37,r);
            float canopy = 0.47-0.057*site.x+site.z*4.99;
            floorY = max(floorY,mix(1.13-0.057*pos.x,canopy,crown));
        }
    }
    float above = pos.y-floorY;
    if (above<0.23) { pos.y = floorY+0.23*exp((above-0.23)/0.23); }
    return pos;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.32);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y,0.896),-0.047+0.03*(altitude-0.5));
    vec2 xz = turn(vec2(film.x,yz.y),0.117*(travel-0.5)+0.034);
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float plateau(vec2 p) {
    float z = p.y;
    float edge = 4.06+0.69*sin(p.y*0.571)+0.91*sin(p.y*0.24+0.6);
    return 0.041-0.057*p.x+0.086*sin(p.x*0.76+z*0.81)+0.069*cos(z*0.49)-3.91*smoothstep(edge,edge+1.3,p.x);
}
float trailOff(vec2 p) {
    float s = p.y;
    return p.x-0.42-0.064*s-0.87*sin(0.73*s-1.5)-0.24*sin(1.28*s+0.67)+0.079*noise2(p*1.57);
}

float basin(vec2 p, float trail) {
    float nearBowl = length(vec2((trail-0.027)*2.91,(p.y-4.55)*1.61));
    float farBowl = length(vec2((trail+0.085)*2.4,(p.y-7.45)*1.47));
    return min(nearBowl,farBowl)+0.79*(noise2(p*5.6)-0.5)+0.441*(noise2(p*13.3)-0.5);
}

float karst(vec2 p) {
    float track = trailOff(p);
    float bank = smoothstep(0.33,1.17,abs(track));
    float small = noise2(p*11.0);
    float crumble = noise2(p*4.64);
    vec2 uv = turn(p,0.38)*vec2(1.28,1.93);
    uv += vec2(0.15,0.087)*noise2(1.3*p)+vec2(0.043*small,0.083*crumble);
    // Project intersecting sets of joints through the sloped bedding.
    vec2 cell = floor(uv);
    vec2 f = fract(uv);
    vec2 seam = min(f,vec2(1.0)-f);
    float fissure = min(seam.x,seam.y*0.82);
    float stratum = hashCell(ivec2(cell));
    float folded = noise2(vec2(p.x*1.13+p.y*0.39,2.35*p.y));
    float cap = 0.46*stratum+0.54*folded-0.55*f.x*0.26+0.18*f.y;
    float lip = smoothstep(0.008,0.103+0.081*small,fissure+0.039*(crumble-0.5));
    float slab = 0.061+0.167*cap+0.14*smoothstep(0.33,0.41,cap)+0.11*smoothstep(0.62,0.71,cap);
    float floorZ = plateau(p)-7.11*smoothstep(0.0,7.4,max(-p.x-16.3,p.y-26.3));
    float debris = 0.016*small+0.047*crumble+0.035*smoothstep(0.41,0.68,folded);
    float fracture = 0.036*small+0.061*crumble+0.27*slab+0.67*slab*lip;
    float level = p.y*0.73+0.37*p.x+0.22*folded+0.15*noise2(turn(p,0.84)*0.52)+0.076*crumble;
    float band = fract(level);
    float bed = smoothstep(0.016,0.079,band)*(1.0-smoothstep(0.66,0.993,band));
    float flint = smoothstep(0.03,0.17,seam.x+0.035*small);
    float ledge = 0.032+0.13*bed+0.154*bed*flint+0.062*stratum;
    float ridges = mix(fracture,ledge+0.196*fracture,1.0-smoothstep(3.1,11.8,p.y));
    float height = floorZ+debris+(0.72+0.15*smoothstep(3.0,9.0,p.y))*ridges*bank*smoothstep(0.46,1.95,distance(p,vec2(-2.86,7.53)));
    float shore = basin(p,track);
    float water = mix(-0.136,-0.036,step(6.0,p.y));
    float stones = smoothstep(0.57,0.83,0.58*small+0.42*crumble);
    return mix(water+0.059*stones,height,smoothstep(0.98,1.43,shore));
}

vec3 spoke(float a) { return vec3(cos(a),0.0,sin(a)); }

// Keep the inner fans behind the original silhouette during small
// changes of view, then reveal the growth over the crown's center.
float crownCover() {
    float shift = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    float angle = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    return smoothstep(0.0,1.15,max(shift,angle));
}

// A fork has a shared parent endpoint. Alternating radial and angular
// splits distribute leaf rosettes across the dome rather than on its rim.
vec4 junction(float path, float theta, float id, float stages, float t, float rest) {
    float bias = hashCell(ivec2(vec2(id,37.0)))-0.5;
    if (path < 0.5) { return vec4(spoke(theta+0.31)*0.311 + vec3(-0.062,1.44+0.61*bias,0.051),0.289); }
    float depth = floor(log2(path)+0.001);
    float h = (depth+1.0)/(stages+1.0);
    float node = path;
    float alpha = theta;
    float outward = 0.0;
    for (int j = 0; j < 4; j++) {
        float k = depth-float(j);
        if (k < 0.5) { break; }
        float branch = 4.0*fract(node*0.5)-1.0;
        float a = hashCell(ivec2(vec2(node,id+1.0)));
        if (k == 1.0) { alpha += branch*(0.185+0.094*a); }
        if (k == 2.0) { outward += branch*(0.49+0.43*a)*min(1.0,0.62+0.28*(depth-2.0)); }
        if (k == 3.0) { alpha += branch*(0.071+0.064*a); }
        if (k == 4.0) { outward += branch*(0.28+0.25*a); }
        node = floor(node*0.5);
    }
    // Parent and child resolve to the same knuckle, including its rest pose.
    float roll = hashCell(ivec2(vec2(id+2.0,path)))-0.5;
    float twist = hashCell(ivec2(vec2(path,id+22.0)))-0.5;
    float r = 0.37+2.46*pow(h,0.817)+outward+0.42*roll+0.33*bias;
    if (h>0.99 && outward<0.0 && rigChanged()) {
        float inner = smoothstep(0.15,0.44,-outward)*(0.29+0.39*(4.0-stages));
        r -= inner*(0.83+0.34*twist)*crownCover();
    }
    r *= 0.88+0.25*mix(spread,0.56,rest)+0.067*sin(theta*3.0);
    float y = 1.24+3.29*h-0.157*h*h-0.071*r*r*h+0.137*roll+0.18*bias;
    float sway = 0.125*wind*h*h*sin(t*2.0+theta*0.91)+0.020*sin(3.0*t+theta*7.0)*h;
    vec3 pos = vec3(0.11+sway*(1.0-rest),y,0.0)+spoke(alpha+0.25*sin(3.1*h+theta)+0.184*twist)*r;
    return vec4(pos,(0.343*exp(-2.1*h)+0.011)*(1.0+0.31*twist));
}

// Tangents of the axis-aligned ellipsoid projected onto z = 1.
// Enclosing both caps also encloses the entire tapered trunk segment.
vec4 silhouette(vec3 p, float r, float squash) {
    float k = max(0.0001,p.z*p.z-r*r);
    vec2 mid = p.xy*p.z/k;
    vec2 halfArc = r*sqrt(p.xy*p.xy+vec2(1.0,squash*squash)*k)/k+vec2(0.00002);
    return vec4(mid-halfArc,mid+halfArc);
}

// Undo the authored yaw and pitch after applying the program view.
// Bounds and tile lookups then share the sensor's full field of view.
vec3 groveFrame(vec3 v) {
    vec3 p = rigFrame(v);
    vec2 xz = turn(p.xz,-(0.117*(travel-0.5)+0.034));
    vec2 yz = turn(vec2(p.y,xz.y),0.047-0.03*(altitude-0.5));
    return vec3(xz.x,yz);
}

vec2 groveScale() {
    return vec2(4.0,2.5)*0.896*min(resolution.y,resolution.x*1.32)/(resolution*rigFov());
}

// A capsule crossing the eye plane never projects to a bounded ellipse.
// Clip it against the side planes before admitting it to every tile.
vec4 groveBounds(vec3 p, vec3 q, float a, float b) {
    vec2 scale = groveScale();
    if (max(p.z+a,q.z+b)<=0.0) { return vec4(9.0); }
    if (min(p.z-a,q.z-b)<=0.01) {
        vec2 rangeXY = vec2(2.0,1.25)/scale;
        vec2 normal = sqrt(vec2(1.0)+rangeXY*rangeXY);
        vec2 pa = rangeXY*p.z+normal*a;
        vec2 qb = rangeXY*q.z+normal*b;
        vec2 gap = min(max(pa-p.xy,qb-q.xy),max(pa+p.xy,qb+q.xy));
        if (min(gap.x,gap.y)< -0.00001) { return vec4(9.0); }
        return vec4(-9.0,-9.0,9.0,9.0);
    }
    vec4 lo = silhouette(p,a,1.0);
    vec4 hi = silhouette(q,b,1.0);
    return vec4(min(lo.xy,hi.xy)*scale,max(lo.zw,hi.zw)*scale);
}

// Each mask starts with a coarse tile rectangle in the otherwise
// unused radius of its resting endpoint. Mixed-tree masks stay open.
float groveMask(vec3 root, float scale) {
    vec3 center = groveFrame(root+vec3(0.0,1.8*scale,0.0)-camera());
    float radius = 7.61*scale;
    if (root.x>0.0) { radius += 4.4; }
    vec4 box = groveBounds(center,center,radius,radius);
    if (box.x>2.0 || box.y>1.25 || box.z< -2.0 || box.w< -1.25) { return 0.0; }
    vec4 tile = clamp(floor(box*16.0+vec4(32.0,20.0,32.0,20.0)),vec4(0.0),vec4(63.0,39.0,63.0,39.0));
    return 1.0+dot(tile,vec4(1.0,64.0,4096.0,262144.0));
}

// Paired endpoints and their radii, followed by the projected bounds.
vec4 draw(vec2 pixel) {
    float t = fract(time)*6.28318531;
    float rest = step(3.0,pixel.x);
    float row = floor(pixel.y);
    if (row>=1906.0 && !rigChanged()) { return vec4(9.0,9.0,9.0,0.0); }
    float i = row;
    float tree = 0.0;
    float arms = 16.0;
    float count = 60.0;
    float stages = 4.0;
    if (i>=960.0 && i<1194.0) {
        tree = 1.0;
        i -= 960.0;
        arms = 9.0; count = 26.0; stages = 3.0;
    } else if (i>=1194.0 && i<1402.0) {
        tree = 2.0;
        i -= 1194.0;
        arms = 8.0; count = 26.0; stages = 3.0;
    } else if (i>=1402.0 && i<1906.0) {
        i -= 1402.0;
        tree = 3.0+floor(i/84.0);
        i -= (tree-3.0)*84.0;
        arms = 6.0; count = 14.0; stages = 2.0;
    } else if (i>=1906.0 && i<2530.0) {
        i -= 1906.0;
        tree = 9.0+floor(i/208.0);
        i -= (tree-9.0)*208.0;
        arms = 8.0; count = 26.0; stages = 3.0;
    } else if (i>=2530.0 && i<3034.0) {
        i -= 2530.0;
        tree = 12.0+floor(i/84.0);
        i -= (tree-12.0)*84.0;
        arms = 6.0; count = 14.0; stages = 2.0;
    } else if (i>=3034.0) {
        i -= 3034.0;
        tree = floor(0.5*i);
        i -= 2.0*tree;
        arms = 1.0; count = 2.0; stages = 0.0;
    }
    vec3 planting = groveSite(tree);
    vec2 site = planting.xy;
    float scale = planting.z;
    float k = floor(i/count);
    float j = i-count*k;
    float id = 31.0*tree+k;
    float a = hashCell(ivec2(vec2(id,7.0)));
    float b = hashCell(ivec2(vec2(id,13.0)));
    float theta = (k+0.41*a)*6.28318531/arms+1.23*tree;
    vec3 root = vec3(site.x,plateau(site)+0.21,site.y);
    if (tree == 0.0) { root.y -= 0.11; }
    vec3 base = spoke(theta+0.17*b)*(0.57+0.24*a)+vec3(0.0,0.35+0.41*b,0.0);
    vec4 start = vec4(base,0.341+0.043*b);
    vec4 end = junction(0.0,theta,id,stages,t,rest);
    if (row>=3034.0) {
        // Offset the paired rosettes in height, bearing and wind phase.
        float fill = crownCover();
        if (fill<0.005) { return vec4(9.0,9.0,9.0,0.0); }
        float seed = hashCell(ivec2(vec2(tree+57.0,i+21.0)));
        float az = 6.28318531*hashCell(ivec2(vec2(tree+21.0,81.0)))+2.96*i+0.26*seed;
        float sway = 0.095*wind*sin(2.0*t+az)*(1.0-rest);
        vec3 center = spoke(az)*(0.41+0.19*seed)+vec3(0.11+sway,3.92+0.15*seed,0.0);
        float r = (1.22+0.17*hashCell(ivec2(vec2(tree,i+90.0))))*(0.88+0.25*mix(spread,0.56,rest))*fill;
        start = vec4(center,-r);
        end = vec4(center,r);
    } else if (j == 0.0) {
        end = vec4(spoke(theta)*(1.25+0.66*a)+vec3(0.0,0.211*b,0.0),0.21);
        start = vec4(base,0.33);
    } else if (j == 1.0) {
        start = vec4(spoke(theta)*(1.25+0.66*a)+vec3(0.0,0.211*b,0.0),0.21);
        end = vec4(spoke(theta+0.49*(b-0.46))*(2.25+0.88*b)+vec3(0.0,-0.46,0.0),0.081);
    } else if (j == 2.0 || j == 50.0) {
        if (tree == 0.0) {
            vec3 offset = vec3(-0.061,0.06*b,0.04)+spoke(theta+0.91)*(0.046+0.161*b);
            vec4 waist = vec4(mix(base,end.xyz,0.43)+offset,0.298+0.042*a);
            if (j == 2.0) { end = waist; } else { start = waist; }
        }
    } else if (j >= 58.0) {
        float hand = (j-58.5)*2.0;
        start = vec4(spoke(theta)*(1.25+0.66*a)+vec3(0.0,0.211*b,0.0),0.126);
        end = vec4(spoke(theta+hand*(0.18+0.15*b))*(1.89+0.41*a+0.19*hand),0.061);
    } else if (j >= 3.0) {
        float leaves = exp2(stages);
        float first = min(50.0,count)-leaves;
        float path = j-2.0;
        if (j >= first && j < 50.0) { path = j-first+leaves; }
        if (j >= 51.0) { path = j-50.0; }
        start = junction(floor(path*0.5),theta,id,stages,t,rest);
        end = junction(path,theta,id,stages,t,rest);
        if (tree == 0.0 && path <= 7.0) {
            float side = hashCell(ivec2(vec2(path+15.0,id)));
            float torque = hashCell(ivec2(vec2(id,path+23.0)));
            vec3 bend = spoke(theta+1.55)*(side-0.5)*0.41+vec3(0.0,0.29*(torque-0.5),0.0);
            vec4 knuckle = vec4(mix(start.xyz,end.xyz,0.47)+bend,mix(start.w,end.w,0.74)*(0.84+0.23*side));
            if (j < 50.0) { end = knuckle; } else { start = knuckle; }
        }
        if (j >= first && j < 50.0) {
            float r = 0.521+0.074*hashCell(ivec2(vec2(path,id)))+0.145*(4.0-stages);
            start = vec4(end.xyz+vec3(0.0,0.08,0.0),-r);
            end = vec4(start.xyz,r);
        }
    }
    // Different exposures to prevailing wind give the smaller trees a lean.
    if (tree > 0.5) {
        float lean = 0.28*cos(tree*7.16);
        float shape = 0.79+0.17*hashCell(ivec2(vec2(79.0,tree)));
        start.x += lean*start.y;
        end.x += lean*end.y;
        start.y *= shape;
        end.y *= shape;
    }
    start = vec4(root+scale*start.xyz,scale*start.w);
    end = vec4(root+scale*end.xyz,scale*end.w);
    if (row<3034.0 && j == 0.0) { end.y = mix(end.y,karst(end.xz),0.43); }
    if (row<3034.0 && (j == 1.0 || j >= 58.0)) {
        start.y = mix(start.y,karst(start.xz),0.43);
        end.y = karst(end.xz)-0.093;
    }
    // Bind grain and resin to the undeformed endpoints, including the joins.
    if (pixel.x > 4.0) { return end; }
    if (pixel.x > 3.0) {
        if (int(row)%24==0) {
            float code = -1.0;
            if (rigChanged() && i+23.0<arms*count) { code = groveMask(root,scale); }
            return vec4(start.xyz,code);
        }
        return start;
    }
    if (pixel.x < 1.0) { return start; }
    if (pixel.x < 2.0) { return end; }
    vec3 p = start.xyz-camera();
    vec3 q = end.xyz-camera();
    if (rigChanged()) {
        return groveBounds(groveFrame(p),groveFrame(q),abs(start.w),abs(end.w));
    }
    if (start.w < 0.0) { return silhouette(p,-start.w,1.0/2.04); }
    vec4 aCap = silhouette(p,start.w,1.0);
    vec4 bCap = silhouette(q,end.w,1.0);
    return vec4(min(aCap.xy,bCap.xy),max(aCap.zw,bCap.zw));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
