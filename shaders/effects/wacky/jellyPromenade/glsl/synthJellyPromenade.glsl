#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 fullResolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float drift;
uniform float gloss;
uniform float squash;
uniform float ripples;
uniform float alpha;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
uniform sampler2D inputTex;
out vec4 fragColor;

const float TAU = 6.28318530718;

struct Hit {
    float depth;
    vec3 normal;
    vec3 tint;
    float material;
    vec3 local;
};

vec3 rig(vec3 v) {
    return vec3(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v));
}

float dice(float i) {
    uint v = uint(int(floor(i))) * 2246822519u;
    v = (v ^ (v >> 16u))*3266489917u;
    return float(v ^ (v >> 13u))*2.32830643654e-10;
}

float stripe(float p, float size) {
    return 1.0-smoothstep(size,size+0.016,abs(p));
}

float grain(vec2 p) {
    vec2 f = fract(p);
    float k = floor(p.x)+floor(p.y)*2731.0;
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(dice(k),dice(k+1.0),u.x),mix(dice(k+2731.0),dice(k+2732.0),u.x),u.y);
}

vec3 jelly(float k) {
    if (k < 0.17) { return vec3(1.0,0.12,0.49); }
    if (k < 0.32) { return vec3(1.0,0.41,0.09); }
    if (k < 0.49) { return vec3(0.035,0.82,0.91); }
    if (k < 0.68) { return vec3(0.91,0.19,0.56); }
    if (k < 0.79) { return vec3(1.0,0.74,0.15); }
    if (k < 0.86) { return vec3(0.51,0.78,0.19); }
    return vec3(0.52,0.25,0.71);
}

Hit gum(Hit h, vec3 eye, vec3 ray, vec3 center, vec3 axes, vec3 tint, float material) {
    vec3 q = (center-eye)/axes;
    vec3 dir = ray/axes;
    float inv = 1.0/dot(dir,dir);
    float b = dot(q,dir)*inv;
    vec3 off = q-b*dir;
    float span = 1.0-dot(off,off);
    if (span <= 0.0) { return h; }
    float d = b-sqrt(max(span*inv,0.0));
    if (d < 0.001 || d >= h.depth) { return h; }
    vec3 n = d*dir-q;
    return Hit(d,normalize(n/axes),tint,material,n);
}

vec3 glaze(vec3 tint, vec3 n, vec3 ray, vec3 sun) {
    float light = dot(n,sun);
    float edge = 1.0-clamp(dot(n,-ray),0.0,1.0);
    vec3 r = reflect(ray,n);
    vec3 col = mix(tint*vec3(0.38,0.16,0.42)+vec3(0.13,0.012,0.121),tint,smoothstep(-0.54,0.63,light+0.19*n.y));
    col += vec3(0.18,0.20,0.21)*smoothstep(0.38,1.0,light);
    float strip = smoothstep(0.38,0.93,r.y-0.33*r.x)*smoothstep(-0.7,0.62,r.z);
    float spot = pow(max(0.0,dot(r,sun)),16.0);
    float rim = smoothstep(-0.09,0.89,n.y)*edge;
    col += gloss*vec3(0.79,0.82,0.95)*(strip*0.46+spot*0.85+0.75*rim);
    col += vec3(0.43,0.11,0.31)*smoothstep(0.51,1.0,-r.y)*edge;
    return col;
}
// A softbox highlight, a low fill and translucent body color in the glaze.
vec3 polished(vec3 base, Hit h, vec3 ray) {
    vec3 r = reflect(ray,h.normal);
    float facing = clamp(-dot(ray,h.normal),0.0,1.0);
    float rim = 1.0-facing;
    float lit = smoothstep(-0.7,0.2,h.normal.y+0.3*h.normal.x);
    // A studio softbox, its smaller fill and light carried through the candy.
    vec2 q = r.xy-vec2(-0.36,0.61);
    vec2 pane = max(abs(vec2(q.x+0.22*q.y,q.y))-vec2(0.20,0.11),vec2(0.0));
    float box = (1.0-smoothstep(0.0,0.075,length(pane)))*(0.72+0.9*q.y);
    float fill = 1.0-smoothstep(0.05,0.30,length(r.xy-vec2(0.67,0.05)));
    float glow = smoothstep(0.15,1.0,-0.72*h.normal.y+0.38*h.normal.x+0.35*facing);
    vec3 sky = mix(vec3(0.99,0.47,0.52),vec3(0.36,0.60,0.99),smoothstep(-0.46,0.46,r.y));
    vec3 col = base*(0.782+0.243*lit);
    col += base*base*vec3(0.44,0.33,0.38)*glow;
    col += (0.16+0.22*gloss)*sky*(0.16*lit+0.80*rim*rim);
    col += gloss*vec3(1.0,0.95,0.93)*(0.78*box+0.13*fill);
    return col;
}

// Irregular clusters of four-point glints on the confection's surface.
float dust(vec2 p, float density) {
    vec2 c = floor(p);
    float id = c.x+53.0*c.y;
    vec2 v = fract(p)-vec2(0.203)-0.594*vec2(dice(id),dice(id+289.0));
    float l = length(v);
    float size = 0.054+0.126*dice(id+11.0);
    float tail = max(0.0,1.0-2.86*l);
    float star = 1.0-smoothstep(0.009,0.049,min(abs(v.x),abs(v.y)));
    return smoothstep(1.0-density,1.043-density,dice(id+341.0))*(0.87*tail*star+0.68*(1.0-smoothstep(0.0,size,l)));
}

vec3 gild(vec3 base, vec2 p, float seed) {
    float soft = grain(p*vec2(2.7,1.9)+vec2(seed));
    float level = fract(p.y*2.455);
    float scallop = 0.5+0.5*cos(TAU*7.0*p.x);
    float hem = 0.885-0.105*scallop*scallop;
    float icing = smoothstep(hem-0.018,hem+0.018,level);
    float under = smoothstep(hem-0.17,hem,level)*(1.0-icing);
    vec3 cream = mix(vec3(1.0,0.87,0.88),vec3(1.0,0.93,0.80),dice(seed*17.0));
    vec3 col = base*vec3(1.024,0.966,1.022)+vec3(0.076,0.031,0.057)*(0.6+soft);
    col *= 1.0-0.19*under;
    col = mix(col,cream*(0.80+0.20*smoothstep(hem,1.0,level)),0.86*icing);
    // Rounded sprinkles pressed into the plaster between the icing hems.
    vec2 spot = p*vec2(14.0,13.0);
    float id = floor(spot.x)+97.0*floor(spot.y)+seed;
    vec2 v = fract(spot)-vec2(0.5)-0.28*vec2(dice(id)-0.5,dice(id+31.0)-0.5);
    float bead = (1.0-smoothstep(0.12,0.17,length(v*vec2(1.0,1.6))))*step(0.80,dice(id+7.0));
    return mix(col,jelly(dice(id+3.0)),0.62*bead*(1.0-icing));
}

// Preserve the loop at every speed by varying the distance between successive blocks.
float blockLength() {
    return 1.0 + (drift - 0.55)*0.37;
}

Hit drum(Hit h, vec3 eye, vec3 ray, vec3 c, float r, float height, vec3 tint, float style) {
    vec3 v = c-eye;
    float a = max(dot(ray.xz,ray.xz),0.000001);
    float crossZ = ray.x*v.z-ray.z*v.x;
    float delta = r*r*a-crossZ*crossZ;
    if (delta <= 0.0) { return h; }
    float d = (dot(ray.xz,v.xz)-sqrt(max(0.0,delta)))/a;
    vec3 p = ray*d-v;
    if (d < 0.001 || d >= h.depth || abs(p.y)>height) { return h; }
    vec3 n = vec3(p.x/r,0.0,p.z/r);
    return Hit(d,n,tint,style,vec3(n.x,p.y/height,n.z));
}

// Upper and lower rolled rims meet the glazed wall of the turret.
Hit turret(Hit h0, vec3 eye, vec3 ray, vec3 c, float r, float height, vec3 tint, vec3 roof) {
    Hit h = h0;
    vec3 v = c-eye;
    if (abs(ray.x*v.z-ray.z*v.x)>1.21*r || abs(ray.y*v.z-ray.z*v.y)>height+1.46*r) { return h; }
    h = drum(h,eye,ray,c,r,height,tint,2.0);
    vec3 eave = c+vec3(0.0,height,0.0);
    h = gum(h,eye,ray,eave,vec3(1.17,0.22,1.17)*r,tint,3.0);
    h = gum(h,eye,ray,eave+vec3(0.0,0.21*r,0.0),vec3(1.04,0.84,1.04)*r,roof,4.0);
    h = gum(h,eye,ray,c-vec3(0.0,height,0.0),vec3(1.081,0.181,1.081)*r,roof,3.0);
    return h;
}

vec3 enamel(Hit h, vec3 ray, float flecks) {
    vec3 n = h.normal;
    vec3 tint = h.tint;
    float u = atan(h.local.x,h.local.z+0.000001)/TAU;
    float v = h.local.y;
    vec2 p = vec2(u,v);
    vec3 r = reflect(ray,n);
    vec3 sun = normalize(vec3(-0.66,0.65,0.36));
    vec3 col = glaze(tint,n,ray,sun);
    float wall = 0.0;
    if (h.material==2.0 || h.material==6.0 || h.material==7.0) {
        float arc = abs(fract(9.0*u+0.5)-0.5);
        float bend = length(vec2(arc,max(0.0,0.67*v-0.151)));
        float jamb = smoothstep(0.279,0.324,bend);
        float glow = 1.0-smoothstep(-0.8,0.9,v);
        vec3 glass = mix(vec3(0.36,0.36,0.70),vec3(0.98,0.60,0.58),0.72*glow);
        glass += vec3(0.076,0.51,0.75)*stripe(arc-0.18,0.018);
        glass += vec3(0.75,0.217,0.179)*stripe(v+0.37,0.028);
        if (h.material == 7.0) { jamb = 1.0; }
        col = mix(glass,col,jamb);
        col += vec3(0.51,0.265,0.197)*stripe(bend-0.326,0.009);
        col += vec3(0.25,0.11,0.153)*stripe(abs(v)-0.83,0.05);
        col *= 0.95-0.18*pow(abs(v),4.0);
        wall = 1.0;
    }
    if (h.material==4.0) {
        float border = 1.0-smoothstep(-0.28,0.07,v);
        col = mix(col,mix(tint,vec3(0.06,0.87,0.873),0.59),border*0.84);
        col += stripe(v+0.21,0.017)*vec3(0.52,0.28,0.15);
    }
    if (h.material==3.0) {
        col += vec3(0.27,0.11,0.12)*stripe(v-0.263,0.063);
    }
    float edge = 1.0-clamp(dot(n,-ray),0.0,1.0);
    float light = smoothstep(0.65,1.0,r.z*0.71+r.y*0.6-r.x*0.415);
    col += gloss*vec3(0.91,0.801,0.979)*light;
    col += vec3(0.078,0.503,0.617)*gloss*pow(edge,2.0);
    col += vec3(0.42,0.086,0.168)*smoothstep(0.7,0.96,-r.y);
    vec2 cell = p*vec2(24.0,4.73);
    float code = floor(cell.x)+57.0*floor(cell.y);
    float size = dice(code+481.0);
    vec2 center = 0.22*vec2(sin(code*4.72),cos(code));
    vec2 q = fract(cell)-vec2(0.5)-center;
    q.y += q.x*(size-0.5);
    float l = length(q*vec2(1.02,1.25+wall));
    float d = (0.12+0.15*size)*flecks;
    vec3 sweet = jelly(dice(code))*(0.69+0.88*smoothstep(-0.125,0.13,q.y));
    sweet += vec3(0.71)*stripe(length(q-vec2(-0.047,0.061)),0.025);
    col = mix(col,sweet,(1.0-smoothstep(d,d+0.015,l))*smoothstep(0.27,0.36,size));
    return col;
}

vec3 wrapEye(vec3 eye, vec3 ray, vec3 center, float width) {
    float slope = ray.x/max(0.12,abs(ray.z));
    float x = eye.x+abs(center.z-eye.z)*slope-center.x;
    return eye-vec3(width*floor(x/width+0.5),0.0,0.0);
}

vec3 sherbet(float seed) {
    float u = dice(seed);
    if (u<0.19) { return vec3(1.0,0.313,0.056); }
    if (u<0.386) { return vec3(0.03,0.711,0.837); }
    if (u<0.49) { return vec3(0.124,0.798,0.579); }
    return jelly(dice(seed+47.0));
}


Hit lozenge(Hit prior, vec3 eye, vec3 ray, vec3 center, float radius, float seed, float t) {
    vec3 v = center-eye;
    vec3 off = v-ray*dot(ray,v);
    if (dot(off,off)>1.2*radius*radius) { return prior; }
    float angle = seed+0.68*sin(t+seed);
    vec2 u = vec2(cos(angle),sin(angle));
    vec2 w = vec2(-u.y,u.x);
    vec3 q = vec3(dot(v.xy,u),dot(v.xy,w),v.z);
    vec3 d = vec3(dot(ray.xy,u),dot(ray.xy,w),ray.z);
    vec3 axes = vec3(1.0,0.64-0.42*squash,0.72)*radius;
    Hit h = gum(prior,vec3(0.0),d,q,axes,sherbet(seed+40.0),5.0);
    if (h.depth>=prior.depth) { return prior; }
    return Hit(h.depth,vec3(u*h.normal.x+w*h.normal.y,h.normal.z),h.tint,h.material,h.local);
}

Hit orchard(vec3 eye, vec3 ray, float t) {
    Hit h = Hit(19.0,vec3(0.0),vec3(0.0),0.0,vec3(0.0));
    float start = floor(eye.z/blockLength());
    if (ray.y < -0.0001 && eye.y > 0.0) {
        h.depth = min(h.depth,-eye.y/ray.y+0.011);
    }
    float dir = 2.0*step(0.0,ray.z)-1.0;
    float invZ = dir/max(0.00001,abs(ray.z));
    for (int j = -1; j < 18; j++) {
        float rowIndex = start+float(j)*dir;
        float z = (rowIndex+0.5)*blockLength();
        if (j>0 && abs(z-eye.z)>h.depth+1.0) { break; }
        float nearZ = max(0.0,(z-eye.z)*invZ-0.785*abs(invZ));
        float farZ = min(h.depth,(z-eye.z)*invZ+0.785*abs(invZ));
        if (farZ<nearZ) { continue; }
        vec2 first = eye.xy+ray.xy*nearZ;
        vec2 last = eye.xy+ray.xy*farZ;
        vec2 low = min(first,last);
        vec2 high = max(first,last);
        float key = rowIndex-12.0*floor(rowIndex/12.0);
        if (high.y>0.395) {
            vec3 bulb = vec3(sin(key*13.5)*0.77,2.382+0.728*cos(key*2.93),z);
            vec3 a = sherbet(key*71.0);
            vec3 b = jelly(dice(key*47.0));
            h = gum(h,eye,ray,bulb,vec3(0.832,0.546,0.763),b,10.0);
            h = gum(h,eye,ray,bulb-vec3(0.48,0.19,-0.13),vec3(0.534,0.388,0.392),b,10.0);
            vec3 lamp = bulb-vec3(-0.114,0.684,0.162);
            h = drum(h,eye,ray,lamp,0.016,0.42,a,1.0);
            h = gum(h,eye,ray,lamp,vec3(0.243,0.067,0.244),a,4.0);
            h = gum(h,eye,ray,lamp-vec3(0.0,0.307,0.0),vec3(0.092,0.263,0.092),a,1.0);
        }
        if (key==9.0 || key==3.0) {
            float shift = 1.0-2.0*step(5.0,key);
            vec3 tower = vec3(shift*0.253,0.116,z-0.166);
            vec3 top = vec3(0.947,0.043,0.554);
            h = turret(h,eye,ray,tower,0.153,0.134,vec3(0.856,0.141,0.107),top);
            h = gum(h,eye,ray,tower+vec3(0.0,0.207,0.0),vec3(0.174,0.169,0.184),top,1.0);
            h = gum(h,eye,ray,tower+vec3(-shift*0.043,0.393,0.0),vec3(0.043,0.032,0.047),top,1.0);
        }
        for (int k = 0; k < 2; k++) {
            float side = 2.0*float(k)-1.0;
            float seed = 19.0*key+31.0*side;
            float nearSide = min(low.x*side,high.x*side);
            float farSide = max(low.x*side,high.x*side);
            if (farSide< -0.244) { continue; }
            float span = 0.201+0.241*dice(seed+4.0);
            float altitude = 0.47+2.19*dice(seed+2.0);
            vec3 tint = sherbet(seed+7.0);
            vec3 top = jelly(dice(seed+5.0));
            vec3 body = vec3(side*(span+0.57),0.5*altitude,z);
            if (key == 7.0 && k==0) { body = vec3(-0.583,0.39,z); span = 0.311; top = vec3(0.991,0.076,0.474); }
            float across = (side*0.353-eye.x)*ray.z-(z-eye.z)*ray.x;
            if (abs((body.x-eye.x)*ray.z-(z-eye.z)*ray.x)<span*1.18) {
                h = turret(h,eye,ray,body,span,body.y,tint,top);
            }
            if (farSide>0.248) {
                float rise = 0.111+0.592*dice(seed+13.0);
                vec3 needle = vec3(side*(0.453+0.276*dice(seed+7.0)),rise,z+0.45);
                if (abs((needle.x-eye.x)*ray.z-(needle.z-eye.z)*ray.x)<0.198) {
                    h = turret(h,eye,ray,needle,0.082,rise+0.016,top,tint);
                    h = gum(h,eye,ray,needle+vec3(0.0,rise+0.146,0.0),vec3(0.063,0.326,0.063),tint,1.0);
                    h = gum(h,eye,ray,needle+vec3(0.0,0.697*rise,0.0),vec3(0.197,0.086,0.171),top,4.0);
                }
                vec3 tower = vec3(side*1.79,1.738,z+0.049);
                h = turret(h,eye,ray,tower,0.521,1.789,tint,top);
            }
            float lodge = (side*0.31-eye.x)*ray.z-(z-0.22-eye.z)*ray.x;
            if (abs(lodge)<0.325) {
                float lift = 0.074+0.407*dice(seed+18.0);
                vec3 spire = vec3(side*(0.213+0.184*dice(seed+9.0)),lift,z-0.22);
                float scale = dice(seed+122.0);
                float width = 0.044+0.059*scale;
                h = turret(h,eye,ray,spire,width,lift,tint,top);
                // Alternating little fruit belfries and rolled canopies.
                if (scale<0.38) {
                    vec3 peak = spire+vec3(0.0,lift+0.153,0.0);
                    h = gum(h,eye,ray,peak,vec3(0.043,0.194,0.046),tint,1.0);
                    h = gum(h,eye,ray,spire+vec3(0.0,lift*0.71,0.0),vec3(0.087,0.037,0.081),top,4.0);
                    h = gum(h,eye,ray,peak+vec3(0.0,0.181,0.0),vec3(0.021),top,1.0);
                } else {
                    vec3 canopy = spire+vec3(-side*0.026,lift+0.023,0.0);
                    h = gum(h,eye,ray,canopy,vec3(0.123,0.073,0.133),top,1.0);
                    h = gum(h,eye,ray,canopy+vec3(side*0.041,0.047,0.0),vec3(0.086,0.085,0.093),tint,1.0);
                    h = gum(h,eye,ray,canopy+vec3(side*0.061,0.126,0.008),vec3(0.027),top,1.0);
                }
                vec3 landing = spire+vec3(-side*width,-0.263*lift,0.052);
                h = gum(h,eye,ray,landing,vec3(0.067,0.029,0.063),top,3.0);
                h = gum(h,eye,ray,landing+vec3(0.0,0.041,0.0),vec3(0.033,0.037,0.033),tint,1.0);
                h = gum(h,eye,ray,landing-vec3(0.0,0.037,0.0),vec3(0.018,0.066,0.018),top,1.0);
            }
            if (nearSide<0.621 && farSide>0.012 && low.y<1.161) {
                float pitch = dice(seed+388.0);
                vec3 center = vec3(side*(0.173+0.067*pitch),0.076+0.563*dice(seed-42.0),z+0.211);
                float w = 0.063+0.04*dice(seed+157.0);
                h = gum(h,eye,ray,center,vec3(w,0.91*w,w),top,1.0);
                vec3 crown = center+vec3(-side*0.044,0.91*w,0.0);
                h = gum(h,eye,ray,crown,vec3(0.89*w,0.41*w,0.86*w),sherbet(seed+334.0),1.0);
                h = gum(h,eye,ray,crown+vec3(0.032*side,0.043,0.0),vec3(w*0.51),tint,1.0);
                if (pitch>0.49) {
                    h = gum(h,eye,ray,center+vec3(0.029*side,-0.144,0.0),vec3(0.026,0.173,0.032),top,1.0);
                }
            }
            float height = (1.367-eye.y)*ray.z-(z-eye.z)*ray.y;
            if (abs(across)<0.813 && abs(height)<1.222 && high.y>0.299 && low.y<2.478) {
                for (int m = 0; m < 5; m++) {
                    float mark = seed+float(m)*17.0;
                    float liftBase = 0.599+1.553*dice(mark+113.0);
                    float z0 = z+0.49*sin(mark);
                    if (abs((liftBase-eye.y)*ray.z-(z0-eye.z)*ray.y)>0.301) { continue; }
                    float lift = liftBase+0.059*sin(t+mark*0.4);
                    float x = side*(0.074+0.557*dice(mark+32.0));
                    float r = 0.056+0.183*dice(mark+9.0);
                    vec3 c = vec3(x,lift,z0);
                    h = lozenge(h,eye,ray,c,r,mark,t);
                    if (m<2) {
                        vec3 drop = c+vec3(0.058*side,0.075,0.082);
                        h = gum(h,eye,ray,drop,vec3(0.016+0.037*dice(mark+141.0)),sherbet(mark+191.0),1.0);
                    }
                }
            }
            if (low.y>0.203) { continue; }
            float x = side*(0.199+0.29*dice(seed+17.0));
            float r = 0.082+0.069*dice(seed+21.0);
            vec3 pos = vec3(x,0.074*r,z);
            vec3 hue = jelly(dice(seed+43.0));
            if (key == 10.0) {
                pos.x = side*0.192;
                r = 0.146;
                hue = mix(vec3(0.919,0.084,0.624),vec3(1.0,0.63,0.004),float(k));
            }
            if (key == 9.0 && k == 0) { pos.x = -0.126; hue = vec3(1.0,0.622,0.042); }
            h = gum(h,eye,ray,pos,vec3(1.14,1.117-0.46*squash,1.0)*r,hue,8.0);
        }
    }
    return h;
}

vec3 confit(Hit h, vec3 ray) {
    vec3 amber = vec3(0.982,0.387,0.526);
    vec3 fog = mix(amber,vec3(0.871,0.236,0.574),smoothstep(0.0,0.46,ray.y));
    if (h.material < 0.5) { return fog; }
    vec3 col = h.tint;
    if (h.material!=8.0 && h.material!=5.0) {
        col = enamel(h,ray,0.389);
    }
    if (h.material==10.0) {
        vec3 r = reflect(ray,h.normal);
        float mottle = grain(h.local.xy*7.0+vec2(13.0*grain(3.0*r.xy)));
        col = mix(col,vec3(0.728,0.11,0.392),0.211)+0.222*mottle*vec3(0.71,0.563,0.613);
    }
    if (h.material==2.0 || h.material==3.0) {
        col = 0.66*col + 0.27*h.tint + vec3(0.093,0.047,0.101);
        float bearing = atan(h.local.x,h.local.z+0.000001)/TAU;
        vec2 p = vec2(bearing*2.0,h.local.y);
        vec2 light = vec2(fract(17.0*bearing)-0.5,fract(1.877*p.y)-0.5);
        col += vec3(0.96,0.547,0.196)*stripe(length(light),0.036);
        col = mix(col,gild(col,p,21.0),0.699);
        float frill = 0.262+0.091*sin(12.0*TAU*bearing);
        col += vec3(0.34,0.188,0.218)*stripe(frill-p.y,0.009);
        col += vec3(0.179,0.076,0.117)*stripe(frill-p.y+0.071,0.022);
    }
    if (h.material == 8.0 || h.material == 5.0) {
        vec3 n = h.normal;
        vec3 r = reflect(ray,n);
        col = glaze(h.tint,n,ray,normalize(vec3(-0.45,0.881,0.26)));
        col += vec3(0.657,0.749,0.78)*gloss*smoothstep(0.892,0.982,r.y-r.x*0.538);
        col += vec3(0.15,0.28,0.363)*smoothstep(0.74,1.0,r.x);
        if (h.material==8.0) {
            vec2 d = h.local.xy-vec2(-0.42,0.218);
            float pip = length(vec2(max(abs(d.x)-0.067,0.0),d.y));
            col = mix(col,vec3(0.455,0.058,0.112),1.0-smoothstep(0.04,0.055,pip));
        }
    }
    if (h.material==1.0 || h.material==4.0 || h.material==8.0 || h.material==5.0) {
        col = polished(col,h,ray);
        vec2 uv = h.local.xy+vec2(0.45*h.local.z);
        float fleck = grain(uv*5.0);
        col += vec3(0.932,0.545,0.224)*dust(10.0*uv,0.196)*smoothstep(0.16,0.81,fleck);
        col *= vec3(0.916,0.897,0.904)+0.143*fleck*vec3(1.0);
    }
    vec3 excess = max(vec3(0.0),col-vec3(0.752));
    col = min(col,vec3(0.752))+excess/(vec3(1.0)+excess*3.037);
    float beam = length(vec2(ray.x-0.064,ray.y-0.183));
    col += vec3(0.276,0.23,0.248)/(1.0+119.0*beam*beam);
    col = mix(col,vec3(0.701,0.275,0.513),0.084);
    fog += vec3(0.26,0.167,0.197)*smoothstep(0.137,0.55,ray.y);
    return mix(col,fog,0.43*smoothstep(0.53,5.8,h.depth)+0.57*smoothstep(5.4,16.0,h.depth));
}

vec3 sceneColor(vec3 offset, vec2 p, float t) {
    vec3 eye = vec3(0.0,0.325,0.0)+offset*0.48;
    if (drift>0.0) { eye.z -= 12.0*blockLength()*t/TAU; }
    vec3 ray = rig(normalize(vec3((p+vec2(0.0,0.221))*(viewTanHalfFov/0.57735026919),-1.229)));
    float depth = 20.0;
    if (ray.y < -0.0001 && eye.y > 0.0) {
        depth = -eye.y/ray.y;
    }
    // Share the geometry traversal between the eye ray and the reflected ray.
    vec3 origin = eye;
    vec3 direction = ray;
    float ripple = 0.0;
    int passes = 1;
    Hit closest = Hit(19.0,vec3(0.0),vec3(0.0),0.0,vec3(0.0));
    for (int j = 0; j < passes; j++) {
        closest = orchard(origin,direction,t);
        if (j==0 && depth<closest.depth) {
            origin = eye+depth*ray;
            float a = origin.z*TAU/(12.0*blockLength());
            float wave = sin(23.0*origin.x+23.0*cos(a)+sin(t));
            ripple = grain(vec2(origin.x*17.0,sin(a)*62.0+wave*0.33));
            direction = normalize(vec3(ray.x+wave*ripples*0.012,-ray.y+ripples*0.033*(ripple-0.5),ray.z));
            passes = 2;
        }
    }
    vec3 mirror = confit(closest,direction);
    if (passes==1) { return mirror; }
    vec3 point = origin;
    vec3 pool = mix(vec3(0.061,0.857,0.898),vec3(1.0,0.35,0.627),smoothstep(-0.22,-0.031,ray.y));
    vec2 p0 = point.xz/vec2(1.0,blockLength());
    float line = abs(fract(p0.y)-0.5);
    float shadow = smoothstep(0.074,0.177,length(vec2(abs(p0.x)-0.229,line*0.821)));
    vec3 film = mix(pool,mirror,0.24+0.253*gloss)+vec3(0.17,0.116,0.109)*ripple;
    film *= 0.587+0.413*shadow;
    film += vec3(0.229,0.091,0.067)*stripe(shadow-0.7,0.08);
    film += vec3(0.438,0.247,0.116)*smoothstep(0.419,0.921,ripple)*stripe(point.x-0.136,0.124);
    return mix(film,vec3(0.982,0.387,0.526),smoothstep(9.0,19.0,depth));
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() {
    float t = TAU * fract(fract(time)+phase);
    vec2 p = (gl_FragCoord.xy-0.5*fullResolution)/(fullResolution.y*zoom);
    vec3 v = -viewMatrix[3].xyz;
    vec3 eye = vec3(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v))-vec3(0.0,0.0,5.0);
    fragColor = nmCompositeAlpha(vec4(sceneColor(eye,p,t),1.0));
}
