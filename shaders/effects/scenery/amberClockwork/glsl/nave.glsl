#version 300 es
precision highp float;

uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float altitude;

in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float BAY_Z = 6.0;
const float PERIOD_Z = 12.0;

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

float sat(float x) { return clamp(x, 0.0, 1.0); }

float wrapMod(float x, float m) { return x - m * floor(x / m); }

// Compound piers and ribbed vaults meet on the same repeating spring line.
vec2 mapCathedral(vec3 p, float zScroll) {
    float z = p.z+zScroll;
    float ax = abs(p.x);
    float bz = wrapMod(z,BAY_Z)-3.0;
    float dz = 3.0-abs(bz);
    float x = ax-4.65;
    float y = p.y;
    float crown = max(9.77-0.115*ax-0.127*ax*ax,7.55-0.68*abs(ax-6.35));
    float thrust = abs(abs(bz)-0.652*ax);
    float ribs = min(dz,thrust);
    float vault = (crown-y)*(0.99-0.067*min(4.7,ax));
    float diagonal = max(ribs-0.080,vault-0.23);
    vault = min(vault,min(diagonal,max(abs(ribs-0.135)-0.033,vault-0.14)));
    float radius = length(vec2(x,dz));
    float shaft = min(radius-0.398,length(vec2(abs(x)-0.356,dz))-0.148);
    shaft = min(shaft,length(vec2(x,dz-0.344))-0.147);
    shaft = min(shaft,length(vec2(abs(x)-0.303,dz-0.270))-0.104);
    float neck = max(radius-0.578,abs(y-5.48)-0.124);
    neck = min(neck,max(radius-0.632,abs(y-5.67)-0.068));
    float tier = max(radius-0.58,abs(y-0.22)-0.33);
    float pier = min(shaft,min(neck,tier));
    float opening = length(vec2(abs(bz)+0.63,max(0.0,y-4.46)))-2.93;
    float tunnel = max(abs(x)-0.285,max(4.33-y,-opening));
    float reveal = max(max(abs(x)-0.436,abs(opening-0.116)-0.115),4.45-y);
    float arc = min(tunnel,reveal);
    float sill = min(max(abs(x)-0.54,abs(y-2.72)-0.19),max(abs(x)-0.60,abs(y-2.98)-0.043));
    float top = max(abs(x+0.41)-0.119,abs(y-3.48)-0.073);
    float spindle = length(vec2(x+0.42,wrapMod(z+0.25,0.50)-0.25));
    float rail = min(top,max(spindle-0.047-0.039*smoothstep(0.06,0.18,abs(y-3.25)),abs(y-3.25)-0.26));
    float parapet = abs(wrapMod(z,0.50)-0.25);
    float crest = length(vec2(parapet+0.049,max(0.0,y-3.25)))-0.244;
    float laceStone = max(max(abs(x+0.42)-0.048,min(abs(crest-0.042)-0.036,-crest)),max(3.18-y,y-3.541));
    rail = min(rail,laceStone);
    float door = length(vec2(abs(bz)+0.975,max(y-0.26,0.0)))-2.32;
    sill = min(sill,max(max(abs(x)-0.342,y-2.71),-door));
    sill = min(sill,max(max(abs(x)-0.493,y-2.62),abs(door-0.096)-0.10));
    float inner = min(vault,min(pier,min(arc,min(rail,sill))));
    float entrance = length(vec2(ax+0.24,max(y-0.63,0.0)))-1.38;
    float casing = max(min(abs(p.z-19.28),abs(p.z+16.48))-0.12,min(abs(entrance-0.115)-0.11,abs(y-1.992)-0.063));
    float walk = max(ax-1.28,abs(y+0.17)-0.17);
    float floorD = min(walk,y+3.46);
    float aperture = max(length(vec2(abs(bz)+0.32,max(0.0,y-4.96)))-2.58,3.1-y);
    float wall = max(6.65-ax,-aperture);
    float stone = min(casing,min(wall,min(inner,floorD)));
    float glass = max(6.96-ax,aperture);
    float railTop = max(abs(ax-1.24)-0.032,abs(y-0.82)-0.03);
    float baluster = max(max(abs(ax-1.24)-0.025,abs(y-0.40)-0.42),abs(wrapMod(z,0.75)-0.375)-0.028);
    float column = max(max(abs(ax-3.68)-0.068,abs(y-3.19)-3.98),abs(abs(bz)-1.55)-0.077);
    float frame = max(max(abs(ax-3.68)-0.078,abs(abs(y-3.50)-2.40)-0.08),abs(bz)-1.635);
    float overhead = min(max(abs(ax-3.68)-0.067,abs(y-7.1)-0.111),max(abs(ax-3.66)-0.45,abs(y-7.20)-0.039));
    float lattice = abs(wrapMod(z,0.30)-0.15);
    float lace = max(max(abs(ax-3.66)-0.32,lattice-0.032),abs(y-7.28)-0.026);
    float bolts = max(abs(ax-3.68)-0.062,min(abs(abs(bz)-0.60)-0.090,abs(abs(bz)-0.1227)-0.082));
    bolts = max(bolts,abs(y-3.29)-2.25);
    float iron = min(min(railTop,baluster),min(bolts,min(frame,min(column,min(overhead,lace)))));
    if (y<2.0) {
        float deck = max(max(1.23-ax,ax-3.10),abs(y+0.02)-0.079);
        float latticeD = max(abs(bz)-1.45,deck);
        float stile = max(abs(abs(bz)-1.46)-0.026,max(1.23-ax,ax-3.20));
        float post = max(abs(wrapMod(ax,0.60)-0.31)-0.026,abs(y-0.54)-0.5);
        float hand = max(stile,min(abs(y-0.96)-0.040,min(abs(y-0.55)-0.023,post)));
        iron = min(iron,min(hand,latticeD));
    } else { iron = min(iron,y-1.0); }
    float shaftArm = max(abs(ax-3.22)-0.54,abs(y-7.15)-0.061);
    float brace = max(abs(ax-2.75)-0.054,max(abs(y-7.51)-0.41,abs(dz-0.11)-0.139));
    float joist = max(shaftArm,abs(wrapMod(z,0.60)-0.30)-0.041);
    float girder = max(abs(ax-2.73)-0.067,abs(y-7.12)-0.085);
    iron = min(iron,min(girder,min(joist,brace)));
    if (glass<iron && glass<stone) { return vec2(glass,3.0); }
    if (iron<stone) { return vec2(iron,2.0); }
    return vec2(stone,1.0);
}

// Cross the clock walls and the masonry from behind. Both passes use
// the same segment so depth, gears and dust start at the same point.
bool inAisle(vec3 eye) {
    return abs(eye.x)<2.63 && eye.y>1.07 && eye.y<6.52 && eye.z> -16.28 && eye.z<19.08;
}
float hallEntry(vec3 eye, vec3 ray, float scroll) {
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    vec3 slab0 = (vec3(-6.96,-3.46,-16.6)-eye)*inv;
    vec3 slab1 = (vec3(6.96,9.77,19.4)-eye)*inv;
    vec3 lo = min(slab0,slab1);
    vec3 hi = max(slab0,slab1);
    float walkT = max(0.0,max(max(lo.x,lo.y),lo.z));
    float exitT = min(min(hi.x,hi.y),hi.z);
    float lastT = walkT;
    for (int j=0; j<48; j++) {
        if (walkT>=exitT) { break; }
        float stoneD = mapCathedral(eye+ray*walkT,scroll).x;
        if (stoneD>=0.0145) {
            if (j==0) { return walkT; }
            for (int k=0; k<6; k++) {
                float midT = 0.5*(lastT+walkT);
                if (mapCathedral(eye+ray*midT,scroll).x>=0.0145) { walkT=midT; }
                else { lastT=midT; }
            }
            return walkT;
        }
        lastT = walkT;
        walkT += max(0.019,1.8*(0.015-stoneD));
    }
    return -1.0;
}

// Intersect the clear aisle once. Inside this box neither a pier nor
// a balustrade can occlude the machinery or the dial.
float aisleExit(vec3 eye, vec3 ray) {
    float x = (2.63-sign(ray.x)*eye.x)/max(abs(ray.x),0.0001);
    float y = (eye.y-1.07)/max(0.0001,-ray.y);
    if (ray.y>0.0) { y = (6.52-eye.y)/ray.y; }
    return min(min(x,y),min((19.08-eye.z)/max(0.0001,ray.z),(16.28+eye.z)/max(0.0001,-ray.z)));
}

// The stone and ironwork share a depth field. Store a unit
// normal in octahedral coordinates and keep the material separate.
vec2 folded(vec2 p) {
    return (vec2(1.0)-abs(p.yx))*(step(vec2(0.0),p)*2.0-vec2(1.0));
}
vec2 packNormal(vec3 n) {
    vec3 a = abs(n);
    vec2 q = n.xy/max(0.000001,a.x+a.y+a.z);
    if (n.z<0.0) { q = folded(q); }
    return q;
}

void main() {
    vec2 res = max(resolution, vec2(1.0));
    vec2 uv = ((v_texCoord-vec2(0.5))*res) / min(res.y, res.x * 1.24);
    float t = fract(time) * TAU;
    float zScroll = fract(travel) * PERIOD_Z+1.30;

    float alt = sat(altitude) - 0.5;
    vec3 eye = vec3(
        0.16 * sin(t),
        4.32 + 0.74 * alt + 0.06 * cos(t),
        0.0
    );
    vec3 lookAt = vec3(
        -0.06 * sin(t),
        5.28 + 0.36 * alt,
        19.4
    );
    vec3 fwd = normalize(lookAt - eye);
    vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
    vec3 up = cross(fwd, right);
    vec3 ray = normalize(fwd * 1.02 + right * uv.x + up * uv.y);
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.50);
        ray = normalize(rigDirection(fwd*1.02+rigFov()*(right*uv.x+up*uv.y),right,up,fwd));
        if (!inAisle(eye)) {
            float entryT = hallEntry(eye,ray,zScroll);
            if (entryT<0.0) { fragColor = vec4(0.0,0.0,0.0,0.0); return; }
            eye = eye+ray*entryT;
        }
    }

    float bestT = 40.0;
    if (ray.z>0.001) { bestT = (19.4-eye.z)/ray.z; }
    if (ray.z< -0.001) { bestT = (-16.6-eye.z)/ray.z; }

    float tm = 0.0;
    if (inAisle(eye)) { tm = aisleExit(eye,ray); }
    float marchLim = min(bestT, 40.0);
    for (int i = 0; i < 56; i++) {
        if (tm >= marchLim) { break; }
        vec3 p = eye + ray * tm;
        vec2 resC = mapCathedral(p, zScroll);
        if (resC.x < 0.014) {
            bestT = tm;
            float e = 0.012+tm*0.00044;
            float dx = mapCathedral(p + vec3(e, 0.0, 0.0), zScroll).x - resC.x;
            float dy = mapCathedral(p + vec3(0.0, e, 0.0), zScroll).x - resC.x;
            float dz = mapCathedral(p + vec3(0.0, 0.0, e), zScroll).x - resC.x;
            vec3 n = normalize(vec3(dx, dy, dz) + vec3(1e-6));
            fragColor = vec4(tm,resC.y,packNormal(n));
            return;
        }
        tm += max(0.033, resC.x * 0.91);
    }

    fragColor = vec4(bestT,0.0,0.0,0.0);
}
