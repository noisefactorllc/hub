#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float cascades;
uniform float emerald;
uniform float sunbeams;
uniform float moss;
uniform float mist;
uniform float warmth;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float BAY_Z = 6.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(
        mix(hashCell(ivec2(i)), hashCell(ivec2(i + vec2(1.0, 0.0))), u.x),
        mix(hashCell(ivec2(i + vec2(0.0, 1.0))), hashCell(ivec2(i + vec2(1.0, 1.0))), u.x),
        u.y
    );
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float fbm3Z(vec2 p, float repY) {
    float v = 0.0;
    float a = 0.52;
    vec2 q = p;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

float fbm4Clean(vec2 st) {
    vec2 p = st;
    float s = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(p);
        p = vec2(0.80 * p.x - 0.60 * p.y, 0.60 * p.x + 0.80 * p.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

float gorgeCenterX(float pzLin) {
    float a = pzLin * (TAU / PERIOD_Z);
    return 0.381 * sin(a) - 0.147 * cos(2.0 * a + 0.5);
}

float bell(float x) { return exp(-x*x); }
float springZ(float id) { return 5.971+12.0*id; }
float springY(float id) { return 3.13+0.31*id; }
float springX(float id) { return -2.817+gorgeCenterX(springZ(id)); }
vec3 halfLight(vec3 delta) { return delta*inversesqrt(max(dot(delta,delta),0.00000001)); }
float season() { return fract(time)*TAU; }
float scroll() { return fract(travel)*PERIOD_Z; }
float period(float s) { return (fract(s/24.0+0.5)-0.5)*24.0; }

// Angular granite blocks rounded by the current. The exposed and
// submerged sections share a bed, including their transverse clefts.
float pillow(vec2 p, vec2 center, float w, float h, float seed) {
    vec2 off = vec2(p.x-center.x,period(p.y-center.y))/w;
    vec2 q = off*cos(seed)+vec2(-off.y,off.x)*sin(seed);
    q.y *= 1.171;
    float r = max(max(abs(q.x+q.y*0.33),abs(q.y-0.31*q.x)),length(q)*0.83);
    float facet = max(0.0,0.19*q.x+0.31*q.y)+0.087*q.x;
    float plane = min(0.91-0.231*q.x+0.17*q.y,0.97+0.41*q.x-0.039*q.y);
    float profile = min(plane,min(0.86-0.19*r*r-facet,(1.07-r)*2.19));
    return h+w*(profile-0.787);
}
float gravel(vec2 p) {
    float x = p.x-gorgeCenterX(p.y);
    float pool = 0.19+0.181*sin(TAU*p.y/6.0+0.73);
    float y = -0.123-pool+smoothstep(1.17,3.91,abs(x))*0.611;
    float sway = 0.63*noise2Z(vec2(x*2.17,p.y*3.0),72.0);
    vec2 q = vec2(x,p.y);
    float row = floor((p.y-2.11)/6.0);
    float bay = row*6.0+5.11;
    float id = wrapMod(row,4.0);
    float s = hashCell(ivec2(vec2(id,34.0)));
    float f = hashCell(ivec2(vec2(id,81.0)));
    float side = 1.0-2.0*step(1.0,wrapMod(id,2.0));
    float a = pillow(q,vec2(-1.69*side,bay+0.57*f),0.418+0.231*f,0.24+0.14*s,id+0.37);
    float b = pillow(q,vec2((-0.79+0.281*s)*side,bay-0.43),0.397+0.151*s,0.269+0.091*f,id+1.91);
    float c = pillow(q,vec2((1.01+0.67*s)*side,bay-0.81-0.491*s),0.317+0.183*s,0.19+0.141*f,id*1.97);
    float d = pillow(q,vec2((2.671+0.33*f)*side,bay+0.73),0.771+0.231*s,0.237+0.211*f,id+0.71);
    float e = pillow(q,vec2(-2.73*side,bay-1.31),0.67+0.239*s,0.291+0.31*s,id*3.7);
    float ridge = max(max(a,b),max(c,max(d,e)));
    float chips = noise2Z(vec2(8.31*x,p.y*7.0),168.0);
    return max(y+0.22*(sway-0.31),ridge)+0.071*(chips-0.51)+0.057*(sway-0.31);
}
float wave(vec2 p, float bed) {
    float t = season();
    float river = TAU*p.y/24.0;
    float small = noise2Z(vec2(10.17*p.x,16.0*p.y+96.0*fract(time)),96.0);
    float roll = sin(river*18.0+5.0*t+sin(3.29*p.x));
    float crossWave = sin(river*32.0+9.391*p.x+7.0*t+0.71*roll);
    float riffle = sin(51.0*bed+9.0*t+3.0*small)*bell(bed*6.31);
    return 0.014*roll+0.0071*crossWave+0.013*(small-0.5)+0.017*riffle;
}
// Limestone staircase. Water leaves each lip on the same trajectory
// used for the plunge highlights and the splash volume below.
vec4 amphitheater(vec2 p) {
    float a = fbm4Clean(p*vec2(0.741,1.331));
    float b = noise2(p*vec2(4.111,7.71));
    float c = noise2(p*vec2(13.37,16.31));
    float y = p.y+0.51*(a-0.47)+0.139*(b-0.51)+0.271*sin(2.13*p.x+0.319);
    float z = 12.31+1.71*smoothstep(2.051,2.21,y);
    z += 1.71*smoothstep(3.56,3.73,y)+1.771*smoothstep(4.91,5.071,y);
    z += 1.411*smoothstep(7.19,7.49,y);
    float joint = bell((fract(y*1.511+0.29*a)-0.5)*6.73);
    float flank = smoothstep(0.31,3.97,abs(p.x));
    z += 1.17*(a-0.53)+0.411*(b-0.53)+0.211*(c-0.471)+0.191*joint-1.071*flank;
    float breakline = 6.331+1.531*a+1.61*smoothstep(0.31,3.29,p.x)+0.211*sin(6.13*p.x);
    float shelf = 0.981*bell((y-3.571)*3.319)+0.81*bell((y-4.791)*4.71);
    z -= shelf*smoothstep(0.23,1.51,p.x)*(0.57+0.43*noise2(p*7.31));
    float apron = smoothstep(0.17,0.51,p.x)*(1.0-smoothstep(2.33,2.971,p.x));
    float yLip = p.y+0.11*(b-0.47)+0.137*(a-0.5);
    float toe = 11.691+0.17*(b-0.5)+0.23*(c-0.5)+0.417*(a-0.5);
    float stepZ = toe+1.281*smoothstep(2.119,2.237,yLip)
                      +1.611*smoothstep(3.61,3.77,yLip)
                      +2.171*smoothstep(4.87,5.051,yLip);
    float rockLip = bell((yLip-2.081)*9.37)+bell((yLip-3.57)*8.71);
    z = mix(z,stepZ-0.197*rockLip,apron*(1.0-smoothstep(5.13,5.69,p.y)));
    float stream = bell((p.x+1.091)*0.877);
    float stepLeft = 11.53+0.351*(a-0.47)+0.17*(b-0.57)+0.171*(c-0.47);
    stepLeft += 2.71*smoothstep(1.617,1.751,yLip-0.081*abs(p.x+1.131));
    z = mix(z,stepLeft,sat(1.37*stream)*(1.0-smoothstep(2.91,3.97,p.y)));
    z += 17.71*smoothstep(breakline-0.07,breakline+0.071,p.y);
    return vec4(-z,flank,joint,a);
}
// Cliff height is the signed distance along the canyon's transverse
// axis. This chart supports undercuts, tilted bedding and hanging moss.
vec4 abutment(vec2 p, float side) {
    float a = p.x;
    float z = p.y;
    float az = z*TAU/24.0;
    float core = fbm3Z(vec2(0.751*a+side*3.67,z*0.5),12.0);
    float cut = noise2Z(vec2(2.111*a,z*1.75),42.0);
    float ledge = a+0.81*(core-0.5)+0.231*sin(az*3.0+side)+0.043*cut;
    float layer = ledge*0.911-0.091*cos(ledge*2.39);
    float vein = noise2Z(vec2(layer+side*11.1,z*0.5+0.07*a),12.0);
    float x = 3.551+side*gorgeCenterX(z)+0.37*sin(az*3.0+side);
    x += 1.63*(core-0.51)+0.393*(cut-0.5);
    float joint = bell((fract(layer)-0.5)*5.711);
    x += 0.591*(vein-0.5)+0.251*joint+0.127*sin(6.283*layer);
    x += 1.917*smoothstep(2.319,6.719,a);
    float crag = noise2Z(vec2((a+0.47*core)*8.131,z*6.0),144.0);
    float pillowMoss = smoothstep(0.37,0.61,core+0.31*(crag-0.5)+a*0.016);
    x -= 0.221*pillowMoss*moss+0.14*(crag-0.39);
    x -= 0.397*bell((a-2.841)*1.337)*pillowMoss;
    // Each spring cuts through the rock just above a projecting lip.
    if (side<0.0) {
        float id = floor(z/12.0);
        float dy = a-springY(id);
        float dz = z-springZ(id);
        float pocket = bell(dz*2.43)*bell((dy+0.571)*1.039);
        float lip = bell((dy+0.043+0.11*(crag-0.5))*11.37);
        float face = -springX(id)+0.223+0.291*sq(dz)-0.309*lip+0.17*(crag-0.5);
        x = mix(x,face,sat(pocket*1.67));
    }
    // The rim slopes away into the forest. Let outcrops and tufts
    // interrupt the skyline.
    float crown = min(7.811,5.611+1.371*sin(az*2.0+side*1.91)+1.31*core);
    float rise = max(0.0,a-crown+0.217+0.171*cut);
    x += rise*(1.29+rise*(1.831+0.61*rise))*(0.77+0.399*crag);
    x += 13.19*smoothstep(8.73,9.31,a);
    return vec4(-max(1.673,x),pillowMoss,joint,core);
}
vec4 draw(vec2 pixel) {
    vec2 v = floor(pixel);
    if (v.x<296.0) {
        vec2 p = (v-vec2(144.0,0.0))/24.0;
        float reach = wrapMod(p.y-scroll(),24.0);
        float basin = smoothstep(6.71,9.97,reach)*(1.0-smoothstep(15.0,19.0,reach));
        float bed = gravel(p)-0.79*basin*(1.0-smoothstep(1.531,3.17,abs(p.x)));
        float surface = wave(p,bed);
        return vec4(max(bed,surface),bed,surface,surface-bed);
    }
    if (v.x<544.0) { return abutment((v-vec2(312.0,0.0))/24.0,-1.0); }
    if (v.x<792.0) { return abutment((v-vec2(560.0,0.0))/24.0,1.0); }
    if (v.y>288.0) { return vec4(-50.0); }
    return amphitheater((v-vec2(984.0,16.0))/24.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
