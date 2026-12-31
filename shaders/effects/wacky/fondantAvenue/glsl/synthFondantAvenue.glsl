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
uniform float balloons;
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
    vec3 col = base*(0.79+0.24*lit);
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
    vec3 col = base*vec3(1.03,0.97,1.03)+vec3(0.078,0.030,0.058)*(0.6+soft);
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


float district(float tile) {
    return tile-floor(tile/14.0)*14.0;
}

// Layer the awnings and window bays over the receding shopfronts.
Hit shop(Hit h, vec3 eye, vec3 ray, vec3 inv, vec3 center, vec3 span, vec3 paint, float mark) {
    vec3 mid = (center-eye)*inv;
    vec3 radius = abs(inv)*span*vec3(1.0,1.0,blockLength());
    vec3 enter = mid-radius;
    vec3 leave = mid+radius;
    float d = max(enter.x,max(enter.y,enter.z));
    if (d<=0.001 || d>min(leave.x,min(leave.y,leave.z)) || d>=h.depth) { return h; }
    vec3 p = eye+ray*d-center;
    vec3 face = vec3(0.0,0.0,1.0);
    if (d == enter.x) { face = vec3(-sign(ray.x),0.0,0.0); }
    if (d == enter.y) { face = vec3(0.0,-sign(ray.y),0.0); }
    if (d == enter.z) { face.z = -sign(ray.z); }
    float u = p.z/blockLength()+district(center.z/blockLength());
    if (d == enter.z) { u = p.x+center.x; }
    return Hit(d,face,paint,3.0,vec3(u,p.y+span.y,mark));
}

Hit avenue(vec3 eye, vec3 ray, float t) {
    Hit h = Hit(18.0,vec3(0.0),vec3(0.0),0.0,vec3(0.0));
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001));
    float dir = 2.0*step(0.0,ray.z)-1.0;
    float start = floor(eye.z/blockLength());
    float invZ = dir/max(0.00001,abs(ray.z));
    if (ray.y < -0.0001 && eye.y > 0.0) {
        h.depth = min(h.depth,-eye.y/ray.y+0.011);
    }
    for (int j = -1; j < 17; j++) {
        float rowIndex = start+float(j)*dir;
        float z = (rowIndex+0.5)*blockLength();
        float block = district(rowIndex);
        float key = block*19.0;
        if (j>0 && abs(z-eye.z)>h.depth+1.4) { break; }
        float nearZ = max(0.0,(z-eye.z)*invZ-0.662*abs(invZ));
        float farZ = min(h.depth,(z-eye.z)*invZ+0.662*abs(invZ));
        if (farZ<nearZ) { continue; }
        vec2 first = eye.xy+ray.xy*nearZ;
        vec2 last = eye.xy+ray.xy*farZ;
        vec2 low = min(first,last);
        vec2 high = max(first,last);
        for (int k = 0; k < 2; k++) {
            float side = 2.0*float(k)-1.0;
            float seed = key+412.0*side;
            float height = 0.89+2.47*dice(seed+1.0);
            float width = 0.4+0.43*dice(seed+3.0);
            float dist = 0.67+0.27*dice(seed+2.0);
            vec3 tint = mix(jelly(dice(seed)),vec3(1.0,0.58,0.74),0.60);
            vec2 sail = (vec2(side*(dist-0.071),0.0)-eye.xy)*ray.z-(z-eye.z)*ray.xy;
            if (max(side*low.x,side*high.x)>dist-0.506 && min(side*low.x,side*high.x)<3.451) {
                float stagger = dice(seed+96.0);
                float mid = 0.683+stagger*0.792;
                float bay = 0.27*(dice(seed+91.0)-0.5);
                float slope = 0.194+0.177*dice(seed+115.0);
                h = shop(h,eye,ray,inv,vec3((dist+width)*side,height*0.5,z),vec3(width,0.5*height,0.49),tint,seed);
                h = shop(h,eye,ray,inv,vec3(2.47*side,height,z),vec3(0.97,height,0.51),tint,seed+43.0);
                float tip = 3.1+1.37*dice(seed+6.0);
                h = shop(h,eye,ray,inv,vec3(1.33*side,tip*0.5,z),vec3(0.24,tip*0.5,0.31),mix(tint,vec3(0.79,0.63,0.85),0.5),seed);
                h = shop(h,eye,ray,inv,vec3(1.33*side,tip+0.22,z),vec3(0.021,0.25,0.032),tint,seed);
                h = shop(h,eye,ray,inv,vec3(side*(dist-0.035),0.133,z),vec3(0.136,0.132,0.492),tint,seed);
                // A stepped upper silhouette, scalloped roof and staggered projecting bays.
                if (high.y>mid-0.47) {
                    vec3 tower = vec3(side*(dist-0.046),mid,z+bay);
                    h = shop(h,eye,ray,inv,tower,vec3(0.123,0.441,slope),tint,seed);
                    h = shop(h,eye,ray,inv,tower+vec3(-side*0.032,0.341,0.0),vec3(0.156,0.041,slope+0.064),tint,seed+19.0);
                    h = shop(h,eye,ray,inv,tower+vec3(0.045*side,0.488,0.0),vec3(0.119,0.17,slope*0.659),tint,seed+83.0);
                    h = gum(h,eye,ray,tower+vec3(0.02*side,0.651,0.0),vec3(0.182,0.102,slope*0.78),jelly(dice(seed+31.0)),1.0);
                }
                if (high.y>height-0.162 && low.y<height+0.413) {
                    h = gum(h,eye,ray,vec3((dist+0.18)*side,height,z),vec3(0.449,0.169+0.233*stagger,0.427),tint,1.0);
                }
                h = shop(h,eye,ray,inv,vec3(side*(dist-0.141),0.217,z-bay),vec3(0.123,0.239,slope*0.81),tint,seed+43.0);
                h = gum(h,eye,ray,vec3((dist-0.149)*side,0.33+0.23*stagger,z-bay),vec3(0.186,0.072,slope),jelly(dice(seed+5.0)),4.0);
                if (abs(sail.x)<0.668) {
                    float trim = 0.437+0.667*dice(seed+173.0);
                    vec3 stall = vec3(side*(dist-0.114),trim,z-0.19);
                    vec3 signColor = jelly(dice(seed+176.0));
                    h = gum(h,eye,ray,stall,vec3(0.232,0.069,0.247),signColor,4.0);
                    if (dice(seed+212.0)>0.363) {
                        float w = 0.081+0.062*dice(seed+329.0);
                        h = gum(h,eye,ray,stall+vec3(-0.18*side,0.097,0.026),vec3(w,0.049,0.033),signColor,5.0);
                    }
                    h = gum(h,eye,ray,stall+vec3(-0.12*side,-0.066,0.097),vec3(0.051),vec3(0.97,0.366,0.049),1.0);
                    h = gum(h,eye,ray,vec3(side*(dist-0.062),mid+0.054,z+bay),vec3(0.216,0.073,slope),tint,4.0);
                }
                for (int m = 0; m < 4; m++) {
                    float f = float(m);
                    if (abs(sail.x)>0.572 || abs(sail.y+(0.19+0.54*f)*ray.z)>0.609) { continue; }
                    float id = seed+f*23.0;
                    float radius = 0.062+0.143*dice(id+8.0);
                    vec3 pos = vec3((dist-0.075)*side,0.19+0.54*f,z+0.45*dice(id+7.0)-0.24);
                    h = gum(h,eye,ray,pos,vec3(radius,radius*(0.68+dice(id+1.0)),radius),jelly(dice(id+3.0)),1.0);
                    vec3 grape = pos+vec3(-0.65*side,-0.74,0.42)*radius;
                    h = gum(h,eye,ray,grape,vec3(0.543*radius),jelly(dice(id+12.0)),1.0);
                    h = gum(h,eye,ray,pos+vec3(-side,0.53,0.15)*radius,vec3(radius*0.32),jelly(dice(id+33.0)),1.0);
                }
            }
            float scale = 0.58+balloons*0.84;
            float size = (0.027+0.067*dice(seed+16.0))*scale;
            float lift = 1.11+2.29*dice(seed+71.0)+0.152*sin(t+seed);
            float x = -0.93+1.86*dice(seed+4.0)+0.047*sin(t+seed);
            vec3 foil = jelly(dice(seed+30.0));
            float stretch = 1.011+0.461*dice(seed+72.0);
            if (block==12.0) {
                x = 0.254*side-0.046+0.013*sin(t);
                lift = 1.114-0.121*side+0.052*sin(t);
                foil = mix(vec3(1.0,0.416,0.067),vec3(0.012,0.741,0.805),float(k));
                size = (0.099-0.037*side)*scale;
            } else if (block==11.0) {
                x = 0.173*side+0.101+0.043*sin(t);
                lift = 1.519+0.062*side+0.034*sin(t+seed);
                size = (0.072-0.007*side)*scale;
                foil = mix(vec3(1.0,0.483,0.114),vec3(0.957,0.043,0.512),float(k));
                stretch = 1.351+0.473*side;
            }
            for (int l = 0; l < 4; l++) {
                float beadSeed = seed+13.0*float(l);
                vec3 bead = vec3(0.68*sin(beadSeed),0.16+2.88*dice(beadSeed+1.0)+0.072*sin(t+beadSeed),z+0.213);
                float r = 0.012+0.042*dice(beadSeed+15.0);
                if (abs(ray.x*(bead.z-eye.z)-ray.z*(bead.x-eye.x))>r) { continue; }
                h = gum(h,eye,ray,bead,vec3(r,r*1.17,r),jelly(dice(beadSeed+20.0)),1.0);
            }
            if (abs(ray.x*(z-eye.z)-ray.z*(x-eye.x)) < size*1.21) {
                float bottom = lift-size*stretch;
                h = gum(h,eye,ray,vec3(x,bottom,z),vec3(0.14,0.13,0.14)*size,foil,1.0);
                h = gum(h,eye,ray,vec3(x,bottom-0.142,z),vec3(0.0016,0.156,0.0016),vec3(0.91,0.63,0.75),1.0);
                h = gum(h,eye,ray,vec3(x,lift,z),vec3(size,size*stretch,size),foil,2.0);
            }
            if (low.y>0.226) { continue; }
            float radius = 0.034+0.103*dice(seed+19.0);
            if (district(rowIndex) == 12.0) { radius = 0.129+0.014*side; }
            if (district(rowIndex) == 11.0) { radius = 0.097-0.015*side; }
            float xp = side*(0.12+0.46*dice(seed+14.0));
            if (district(rowIndex) == 12.0) { xp = side*0.247; }
            if (district(rowIndex) == 11.0) { xp = side*0.157-0.051; }
            vec3 candy = jelly(dice(seed+23.0));
            if (block==11.0) { candy = mix(vec3(0.966,0.497,0.599),vec3(0.522,0.311,0.763),float(k)); }
            if (dice(seed+18.0)<0.70 || district(rowIndex)>=11.0) {
                h = gum(h,eye,ray,vec3(xp,0.52*radius,z),vec3(1.24,0.82,1.06)*radius,candy,1.0);
            }
        }
    }
    return h;
}

vec3 avenueLight(Hit h, vec3 ray) {
    vec3 sky = mix(vec3(1.0,0.57,0.75),vec3(0.13,0.79,0.919),smoothstep(0.06,0.28,ray.y));
    sky = mix(sky,vec3(0.15,0.19,0.41),smoothstep(0.27,0.6,ray.y));
    vec3 fog = mix(vec3(0.94,0.46,0.68),sky,smoothstep(0.03,0.38,ray.y));
    float daze = 1.0/(1.0+167.0*dot(ray.xy-vec2(0.026,0.159),ray.xy-vec2(0.026,0.159)));
    vec3 haze = vec3(0.211,0.256,0.237)*daze;
    if (h.material < 0.5) {
        float u = ray.x*82.0;
        float roof = 0.055+0.231*dice(floor(u)+2.0);
        float towers = (1.0-smoothstep(roof,roof+0.01,ray.y))*smoothstep(-0.02,0.06,ray.y);
        fog = mix(fog,vec3(0.416,0.279,0.599),towers*0.421);
        fog += vec3(0.26,0.121,0.119)*towers*stripe(abs(fract(u)-0.5)-0.26,0.019);
        float stacks = 0.071+0.116*dice(floor(u*0.46)+59.0);
        float detail = stripe(fract(u*0.46)-0.41,0.159)*smoothstep(0.0,0.053,ray.y)*(1.0-smoothstep(stacks,stacks+0.019,ray.y));
        fog = mix(fog,vec3(0.332,0.539,0.752),0.69*detail);
        fog += vec3(0.211,0.148,0.174)*stripe(fract(53.0*ray.y)-0.421,0.067)*detail;
        return fog+haze+vec3(0.141,0.101,0.087)*grain(ray.xy*25.0)*smoothstep(0.41,0.89,1.0-ray.y); }
    vec3 sun = normalize(vec3(-0.52,0.73,-0.34));
    vec3 col = glaze(h.tint,h.normal,ray,sun);
    vec3 r = reflect(ray,h.normal);
    float film = smoothstep(0.79,0.97,r.z+0.34*r.y);
    col += vec3(0.52,0.43,0.52)*film*gloss;
    col += vec3(0.21,0.065,0.15)*smoothstep(0.11,0.61,-h.normal.y);
    if (h.material != 3.0) {
        col = polished(col,h,ray);
        float rim = 1.0+dot(h.normal,ray);
        col += vec3(0.349,0.15,0.061)*rim*rim;
    }
    if (h.material == 2.0) {
        vec2 e = vec2(abs(h.local.x)-0.43,h.local.y+0.09);
        float eyes = 1.0-smoothstep(0.082,0.102,length(e*vec2(1.0,0.71)));
        col = mix(col,vec3(0.121,0.047,0.216),eyes);
        col += vec3(0.79)*max(0.0,1.0-46.0*length(e-vec2(0.02,0.051)));
        col += vec3(0.34,0.13,0.073)*stripe(h.local.y+0.361,0.008)*smoothstep(0.28,0.7,sin(41.0*h.local.x));
    }
    if (h.material==4.0) {
        float u = atan(h.local.x,h.local.z+0.000001)/TAU;
        float scallop = sin(18.0*TAU*u);
        col = mix(col,vec3(1.0,0.821,0.342),smoothstep(0.0,0.11,scallop)*0.342);
        col *= 0.814+0.16*abs(scallop);
        col += vec3(0.34,0.221,0.142)*stripe(h.local.y+0.131,0.058);
    }
    if (h.material==5.0) {
        vec2 q = h.local.xy;
        float lamp = length(vec2(max(abs(q.x)-0.55,0.0),q.y*0.59));
        col = mix(col,vec3(0.106,0.283,0.361),0.632*stripe(lamp,0.312));
        col += vec3(1.0,0.651,0.129)*stripe(lamp-0.341,0.029);
        col += vec3(1.0,0.345,0.151)*stripe(abs(fract(q.x*3.6)-0.5),0.12)*stripe(lamp,0.151);
    }
    if (h.material==3.0) {
        float trim = dice(h.local.z+53.0);
        vec2 cell = vec2(5.0,2.1+1.37*trim)*h.local.xy+vec2(0.0,trim);
        vec2 q = abs(fract(cell)-vec2(0.5));
        float pane = (1.0-smoothstep(0.23,0.29,q.x))*(1.0-smoothstep(0.27,0.36,q.y));
        float room = dice(floor(cell.x)+floor(cell.y)*71.0+h.local.z);
        vec3 lamp = mix(vec3(0.55,0.31,0.66),vec3(1.0,0.78,0.42),smoothstep(0.42,0.80,room));
        col = mix(h.tint*vec3(0.95,0.90,0.96),lamp,pane);
        col *= 0.84+0.16*abs(h.normal.z)-0.20*max(0.0,-h.normal.y);
        col += vec3(0.396,0.18,0.157)*stripe(q.y-0.45,0.018);
        col += vec3(0.27,0.09,0.17)*stripe(q.x-0.46,0.026);
        if (abs(h.normal.y)>0.5) { col = h.tint*(0.92-0.24*max(0.0,-h.normal.y)); } else { col = gild(col,h.local.xy,h.local.z); }
        col *= vec3(0.826,0.703,0.819)+vec3(0.178,0.234,0.194)*smoothstep(-0.41,0.71,h.normal.x-0.48*h.normal.y);
        col += vec3(0.258,0.136,0.113)*smoothstep(0.38,0.76,h.normal.y);
    }
    float halo = pow(max(0.0,dot(ray,normalize(vec3(-0.023,0.141,-1.0)))),83.0);
    col += vec3(0.21,0.083,0.105)*smoothstep(0.0,0.43,ray.y);
    return mix(col,fog,0.72*smoothstep(0.3,14.0,h.depth)+0.28*smoothstep(10.0,18.0,h.depth))+vec3(0.177,0.134,0.078)*halo+0.326*haze;
}

vec3 sceneColor(vec3 offset, vec2 p, float t) {
    vec3 eye = vec3(0.0,0.63,0.0)+0.57*offset;
    if (drift > 0.0) { eye.z -= 14.0*blockLength()*t/TAU; }
    vec3 ray = rig(normalize(vec3((p+vec2(0.0,0.086))*(viewTanHalfFov/0.57735026919),-1.1)));
    Hit h = avenue(eye,ray,t);
    vec3 color = avenueLight(h,ray);
    if (ray.y < -0.0001 && eye.y>0.0) {
        float ground = -eye.y/ray.y;
        if (ground < h.depth) {
            vec3 pos = eye+ray*ground;
            float z = district(pos.z/blockLength());
            vec2 uv = vec2(pos.x,sin(z*TAU/14.0)*2.22);
            float wave = grain(uv*vec2(9.0,76.0)+vec2(0.0,sin(t)));
            float row = grain(uv*vec2(2.4,16.0));
            vec3 bounce = normalize(vec3(ray.x+ripples*(row-0.5)*0.089,-ray.y+ripples*(wave-0.5)*0.071,ray.z));
            vec3 mirror = avenueLight(avenue(pos,bounce,t),bounce);
            vec3 rose = mix(vec3(0.091,0.044,0.326),vec3(0.758,0.177,0.453),smoothstep(-0.33,-0.085,ray.y));
            color = mix(rose,mirror*vec3(0.732,0.746,0.882),0.24+0.39*gloss);
            color += vec3(0.629,0.271,0.208)*dust(uv*vec2(15.0,31.0),0.206)*smoothstep(0.366,0.831,wave);
            color += vec3(0.177,0.071,0.129)*smoothstep(0.49,0.951,wave)*smoothstep(0.0,0.76,0.76-abs(pos.x));
            float strip = smoothstep(0.21,0.24,abs(pos.x));
            color += vec3(0.319,0.132,0.257)*(1.0-strip)*(0.27+wave)*gloss;
            color += vec3(0.249,0.101,0.145)*stripe(abs(pos.x)-0.562,0.012);
        }
    }
    vec3 bright = max(vec3(0.0),color-vec3(0.758));
    return min(vec3(0.758),color)+bright/(vec3(1.0)+3.411*bright);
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
