@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> rotation: f32;
@group(0) @binding(4) var<uniform> motion: f32;
@group(0) @binding(5) var<uniform> swirl: f32;
@group(0) @binding(6) var<uniform> gloss: f32;
@group(0) @binding(7) var<uniform> alpha: f32;
@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(10) var inputTex: texture_2d<f32>;

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

const DROPS = array<vec4f, 112>(
    vec4f(-0.20117, 0.209357, 0.259649, 3.0),
    vec4f(0.184795, 0.665497, 0.173099, 0.0),
    vec4f(0.030409, -0.132164, 0.152047, 1.0),
    vec4f(-0.31345, -0.216374, 0.161404, 0.0),
    vec4f(0.357895, -0.480702, 0.194152, 1.0),
    vec4f(0.021053, -0.730994, 0.168421, 2.0),
    vec4f(-0.348538, -0.564912, 0.123977, 2.0),
    vec4f(-0.318129, -0.918129, 0.11462, 1.0),
    vec4f(-0.252632, 0.756725, 0.100585, 2.0),
    vec4f(-0.077193, 0.915789, 0.070175, 2.0),
    vec4f(0.138012, 0.333333, 0.074854, 0.0),
    vec4f(0.297076, 0.426901, 0.05848, 0.0),
    vec4f(0.236257, 0.957895, 0.100585, 5.0),
    vec4f(0.355556, 0.845614, 0.042105, 0.0),
    vec4f(-0.051462, 0.670175, 0.023392, 2.0),
    vec4f(-0.329825, 0.618713, 0.030409, 0.0),
    vec4f(0.390643, 0.967251, 0.023392, 0.0),
    vec4f(-0.084211, 0.74269, 0.030409, 4.0),
    vec4f(0.460819, 0.356725, 0.08655, 1.0),
    vec4f(0.329825, 0.176608, 0.08655, 4.0),
    vec4f(0.392982, 0.515789, 0.065497, 5.0),
    vec4f(0.416374, -0.050292, 0.079532, 2.0),
    vec4f(0.308772, 0.026901, 0.030409, 0.0),
    vec4f(0.297076, -0.204678, 0.074854, 0.0),
    vec4f(0.374269, -0.766082, 0.05848, 0.0),
    vec4f(0.301754, -0.948538, 0.088889, 3.0),
    vec4f(-0.100585, -0.384795, 0.02807, 4.0),
    vec4f(0.217544, -0.391813, 0.025731, 4.0),
    vec4f(0.021053, -0.494737, 0.102924, 5.0),
    vec4f(0.22924, -0.773099, 0.039766, 4.0),
    vec4f(-0.208187, -0.740351, 0.032749, 2.0),
    vec4f(-0.135673, -0.864327, 0.044444, 5.0),
    vec4f(-0.224561, 1.05614, 0.098246, 2.0),
    vec4f(0.48655, 0.74269, 0.095906, 2.0),
    vec4f(-0.05848, 0.534503, 0.079532, 5.0),
    vec4f(0.098246, 0.073684, 0.030409, 4.0),
    vec4f(0.166082, 0.125146, 0.053801, 4.0),
    vec4f(0.516959, -0.555556, 0.067836, 2.0),
    vec4f(-0.48655, 0.527485, 0.109942, 2.0),
    vec4f(-0.437427, 0.920468, 0.093567, 5.0),
    vec4f(-0.238596, -0.452632, 0.030409, 2.0),
    vec4f(-0.355556, 0.527485, 0.014035, 0.0),
    vec4f(0.065497, 0.817544, 0.025731, 4.0),
    vec4f(-0.102924, -0.288889, 0.023392, 0.0),
    vec4f(-0.739181, 0.473684, 0.266667, 2.0),
    vec4f(-0.51462, 0.183626, 0.100585, 0.0),
    vec4f(-0.947368, 0.922807, 0.215205, 0.0),
    vec4f(-0.540351, 0.726316, 0.107602, 1.0),
    vec4f(-0.678363, 0.854971, 0.098246, 3.0),
    vec4f(-0.68538, 0.050292, 0.210526, 1.0),
    vec4f(-1.066667, 0.274854, 0.133333, 5.0),
    vec4f(-1.118129, -0.083041, 0.215205, 3.0),
    vec4f(-1.00117, 0.693567, 0.109942, 1.0),
    vec4f(-0.832749, -0.235088, 0.105263, 2.0),
    vec4f(-0.757895, -0.623392, 0.261988, 0.0),
    vec4f(-0.566082, -0.377778, 0.08655, 4.0),
    vec4f(-0.573099, -0.988304, 0.156725, 5.0),
    vec4f(-1.160234, -0.611696, 0.166082, 1.0),
    vec4f(-1.197661, -0.91345, 0.102924, 0.0),
    vec4f(-1.083041, -0.380117, 0.074854, 2.0),
    vec4f(-0.91462, -0.906433, 0.098246, 1.0),
    vec4f(-0.509942, -0.651462, 0.037427, 2.0),
    vec4f(-0.563743, -0.82924, 0.05614, 0.0),
    vec4f(-0.568421, -0.197661, 0.051462, 2.0),
    vec4f(0.725146, 0.735673, 0.233918, 1.0),
    vec4f(1.080702, 0.707602, 0.168421, 3.0),
    vec4f(0.926316, 0.934503, 0.060819, 2.0),
    vec4f(0.566082, 0.445614, 0.105263, 0.0),
    vec4f(0.807018, 0.298246, 0.163743, 2.0),
    vec4f(0.874854, -0.202339, 0.290058, 3.0),
    vec4f(1.127485, 0.185965, 0.11462, 0.0),
    vec4f(1.239766, 0.394152, 0.08655, 2.0),
    vec4f(0.654971, 0.129825, 0.109942, 1.0),
    vec4f(0.584795, -0.115789, 0.053801, 0.0),
    vec4f(0.776608, -0.77076, 0.208187, 1.0),
    vec4f(1.094737, -0.564912, 0.161404, 0.0),
    vec4f(1.134503, -0.883041, 0.123977, 2.0),
    vec4f(0.575439, -0.873684, 0.077193, 3.0),
    vec4f(0.85848, -0.501754, 0.05848, 2.0),
    vec4f(0.622222, -0.380117, 0.051462, 2.0),
    vec4f(0.638596, -0.616374, 0.037427, 0.0),
    vec4f(0.507602, 0.090058, 0.02807, 4.0),
    vec4f(0.493567, 0.873684, 0.030409, 0.0),
    vec4f(0.463158, -0.125146, 0.02807, 5.0),
    vec4f(-0.846784, 0.157895, 0.042105, 0.0),
    vec4f(-0.949708, 0.672515, 0.021053, 4.0),
    vec4f(0.102924, -0.368421, 0.021053, 4.0),
    vec4f(-0.283041, -0.368421, 0.032749, 1.0),
    vec4f(-0.215205, -0.40117, 0.021053, 0.0),
    vec4f(-0.030409, 0.840936, 0.02807, 5.0),
    vec4f(0.039766, 0.864327, 0.021053, 4.0),
    vec4f(0.266667, -0.101754, 0.025731, 4.0),
    vec4f(0.173099, 0.024561, 0.018713, 5.0),
    vec4f(-0.175439, 0.592982, 0.016374, 1.0),
    vec4f(-1.632749, 0.730994, 0.276023, 0.0),
    vec4f(-1.373099, 0.464327, 0.152047, 1.0),
    vec4f(-1.679532, 0.204678, 0.203509, 5.0),
    vec4f(-1.445614, -0.040936, 0.121637, 2.0),
    vec4f(-1.553216, -0.450292, 0.278363, 1.0),
    vec4f(-1.674854, -0.897076, 0.159064, 0.0),
    vec4f(-1.270175, -0.298246, 0.072515, 0.0),
    vec4f(-1.232749, 0.883041, 0.088889, 2.0),
    vec4f(1.635088, 0.838596, 0.175439, 2.0),
    vec4f(1.326316, 0.936842, 0.14269, 1.0),
    vec4f(1.466667, 0.492398, 0.219883, 0.0),
    vec4f(1.527485, -0.080702, 0.280702, 1.0),
    vec4f(1.221053, -0.192982, 0.088889, 2.0),
    vec4f(1.340351, -0.461988, 0.119298, 3.0),
    vec4f(1.618713, -0.609357, 0.161404, 0.0),
    vec4f(1.590643, -0.960234, 0.222222, 5.0),
    vec4f(1.368421, -0.794152, 0.065497, 1.0),
    vec4f(1.295906, 0.08538, 0.05614, 4.0)
);

fn turn(p: vec2f, a: f32) -> vec2f {
    return cos(a) * p + sin(a) * vec2f(-p.y, p.x);
}

fn rig(v: vec3f) -> vec3f {
    return vec3f(dot(viewMatrix[0].xyz, v), dot(viewMatrix[1].xyz, v), dot(viewMatrix[2].xyz, v));
}

// Fold successive bands of syrup back into the previous pour.
fn pour(p: vec2f, wave: f32) -> vec2f {
    var q: vec2f = p;
    for (var j: i32 = 0; j < 4; j++) {
        var k: f32 = f32(j) * 1.51;
        var d: vec2f = sin(q.yx * 2.37 + vec2f(k, -k) + 1.12 * sin(q * 1.4 + vec2f(wave)));
        q = turn(q + d * (0.32 + 0.16 * swirl), 0.83);
    }
    return q;
}

fn sugarGlass(body: vec3f, direction: vec3f, n: vec3f, surfacePoint: vec3f, motif: vec3f, wave: f32, spin: f32, glaze: f32) -> vec3f {
    var bounce: vec3f = reflect(direction,n);
    var facing: f32 = clamp(-dot(n,direction),0.0,1.0);
    var frost: f32 = (1.0-facing)*(1.0-facing);
    var bent: vec3f = refract(direction,n,0.72);
    var backing: vec3f = surfacePoint+bent*(0.59+0.81*facing);
    var glazeUV: vec2f = turn(backing.xy+vec2f(0.29,-0.51)*backing.z,spin*0.52);
    var fold: vec2f = pour(glazeUV*2.72, wave);
    var lip: f32 = sin(4.3*fold.x-2.8*fold.y+sin(5.0*fold.y));
    var fine: f32 = cos(15.2*fold.x+3.1*fold.y+lip*3.3);
    var syrup: vec3f = mix(vec3f(0.02,0.32,0.72),vec3f(0.86,0.06,0.28),smoothstep(-0.8,0.56,lip));
    syrup = mix(syrup,motif,0.58+0.07*fine);
    var backlight: f32 = smoothstep(0.05,0.98,-n.y+0.20*sin(fold.x));
    var tint: vec3f = mix(body,body*vec3f(0.80,0.66,0.78)+syrup*0.46,0.66*backlight);
    tint += body*vec3f(0.30,0.22,0.24)*backlight*smoothstep(-0.2,0.9,lip);
    var uv: vec2f = (surfacePoint.xy+surfacePoint.z*vec2f(0.16,0.18)+bent.xy*0.16)*12.1+vec2f(spin);
    var cell: vec2f = floor(uv);
    var salt: vec2f = fract(cell*vec2f(0.303,0.639)+cell.yx*vec2f(0.825,0.172));
    var seed: f32 = fract(dot(salt,salt.yx+vec2f(3.76,7.01)));
    var v: vec2f = fract(uv)-vec2f(0.25)-salt*0.50;
    var size: f32 = 0.11+0.157*seed;
    var r: f32 = length(v)/size;
    var sparkle: f32 = (1.0-smoothstep(0.09,0.62,length(v/size+vec2f(0.28,-0.42))));
    var bubble: f32 = smoothstep(0.51,0.83,r)*(1.0-smoothstep(0.82,1.13,r));
    var fleck: f32 = smoothstep(0.81,0.96,seed)*smoothstep(0.19,0.58,facing);
    tint += vec3f(1.0,0.76,0.66)*fleck*(0.43*sparkle+0.19*bubble);
    tint *= 1.0-0.34*fleck*(1.0-smoothstep(0.36,0.89,r));
    var pane: vec2f = turn(bounce.xy-vec2f(-0.39,0.67),0.35);
    var light: f32 = (1.0-smoothstep(0.80,1.16,length(pane*vec2f(1.7,3.9))))*smoothstep(0.1,0.53,bounce.z);
    var ribbon: f32 = 1.0-smoothstep(0.0,0.42,abs(bounce.y+0.28+0.16*bounce.x));
    tint += glaze*(vec3f(0.95,0.94,0.98)*light*0.86+vec3f(0.97,0.47,0.61)*ribbon*0.09+frost*0.21);
    return tint;
}


fn lacquer(n0: vec3f, rd: vec3f, kind: f32, wave: f32, phase: f32) -> vec3f {
    var n: vec3f = n0;
    var q: vec3f = vec3f(turn(n.xy, phase), n.z);
    var f: vec2f = pour(q.xy * 2.17 + q.z * vec2f(0.21, 0.38) + vec2f(phase * 0.27,0.0), wave);
    var roll: vec2f = vec2f(sin(f.x * 2.15 + 1.15 * cos(f.y * 3.2) + wave), cos(f.y * 2.43 + 0.75 * f.x));
    var vein: f32 = 0.51 * roll.x + 0.45 * roll.y + 0.09 * sin(6.0 * f.x - f.y);
    var slope: f32 = 1.0 - smoothstep(0.01, 0.21, abs(vein - 0.185));
    var lip: f32 = 1.0 - smoothstep(0.01, 0.13, abs(vein - 0.24));
    var blue: vec3f = vec3f(0.0, 0.75, 0.85);
    var pink: vec3f = vec3f(0.95, 0.325, 0.67);
    var gold: vec3f = vec3f(1.0, 0.62, 0.035);
    var pigment: vec3f = blue;
    if (kind > 0.5) { pigment = pink; }
    if (kind > 1.5) { pigment = gold; }
    if (kind > 2.5) {
        pigment = mix(blue, pink, smoothstep(0.03, 0.26, vein));
        pigment = mix(pigment, vec3f(1.0, 0.14, 0.38), smoothstep(0.44, 0.8, vein));
        pigment = mix(pigment, gold, smoothstep(0.76, 1.0, vein));
        if (kind > 3.5) { pigment = mix(pigment, vec3f(0.93, 0.39, 0.73), 0.52); }
        if (kind > 4.5) { pigment = mix(pigment, vec3f(0.86, 0.1, 0.37), 0.37); }
        pigment *= 1.0 - 0.33 * slope;
        pigment += lip * vec3f(0.4, 0.085, 0.21);
        n = normalize(n + 0.27 * swirl * vec3f(roll, vein) + 0.37 * (lip - 1.55 * slope) * vec3f(sin(f.x*1.51), cos(f.y*1.8), vein));
    }
    var light: vec3f = normalize(vec3f(-0.71, 0.74, 0.28));
    var key: f32 = dot(n, light);
    var rim: f32 = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.2);
    var bounce: vec3f = vec3f(0.51, 0.02, 0.39);
    if (kind == 2.0) { bounce = vec3f(0.98, 0.23, 0.13); }
    var col: vec3f = mix(pigment * vec3f(0.44, 0.34, 0.58) + vec3f(0.1, 0.02, 0.10), pigment, smoothstep(-0.72, 0.50, key));
    col += vec3f(0.325, 0.225, 0.136) * smoothstep(0.0, 1.0, key);
    col = mix(col, bounce, 0.76 * smoothstep(0.55, 1.0, -n.y));
    var r: vec3f = reflect(rd, n);
    var pane: vec2f = turn(vec2f(dot(r, vec3f(0.71, 0.71, 0.0)), r.z - 0.37), 0.16);
    var box: f32 = length(max(abs(pane * vec2f(0.55, 1.0)) - vec2f(0.086, 0.078), vec2f(0.0)));
    var sheen: f32 = 1.0 - smoothstep(0.07, 0.21, box);
    sheen *= smoothstep(0.2, 0.65, dot(r, light));
    var line: f32 = 1.0 - smoothstep(0.0, 0.42, abs(r.z + 0.56 + 0.05 * vein));
    col += gloss * (sheen * vec3f(0.68, 0.70, 0.93) + vec3f(0.12, 0.09, 0.12) * line * max(key, 0.0));
    col += gloss * (0.18 * rim + smoothstep(0.35, 1.0, -r.y) * (0.105 + 0.05 * vein)) * vec3f(1.0, 0.39, 0.73);
    var under: f32 = smoothstep(0.45, 1.0, -n.y + 0.15 * vein);
    var edge: vec3f = mix(vec3f(0.18, 0.50, 0.95), vec3f(0.99, 0.28, 0.31), smoothstep(-0.6, 0.15, sin(phase + r.x * 3.0 + vein)));
    col = mix(col, edge, gloss * (0.47 * under + 0.43 * rim));
    col += gloss * 0.24 * smoothstep(0.6, 1.0, key) * vec3f(0.47,0.62,0.95);
    if (kind == 2.0) {
        col = mix(col, vec3f(1.0, 0.61, 0.62), 0.61 * smoothstep(0.34, 1.02, -n.y + n.x * 0.34));
    }
    if (kind > 2.5) {
        var edgeLight: f32 = smoothstep(0.32, 0.9, dot(n, light));
        col = col * 0.92 + vec3f(0.74, 0.68, 0.93) * gloss * edgeLight * lip * 0.62;
    }
    var reflectionTint: vec3f = mix(blue,pink,0.5+0.5*vein);
    var shell: vec3f = sugarGlass(col,rd,n,n0,reflectionTint,wave,phase,gloss);
    col = mix(col,shell,0.46);
    var halfTone: f32 = smoothstep(0.05,0.27,-n.y+0.08*cos(7.0*n.x+f.y));
    col *= 1.0-0.17*halfTone;
    col += gloss*vec3f(0.08,0.09,0.126)*smoothstep(0.67,0.98,sin(1.21*f.y+2.11*f.x))*halfTone;
    return col;
}

fn paint(coord: vec2f) -> vec3f {
    var cycle: f32 = fract(time);
    if (motion <= 0.0) { cycle = 0.0; }
    var wave: f32 = 6.28318530718 * cycle;
    var uv: vec2f = turn((2.0 * coord - resolution) / (zoom * resolution.y), rotation * (6.28318530718 / 360.0));
    var eye: vec3f = rig(-viewMatrix[3].xyz) * 0.80;
    var ray: vec3f = rig(normalize(vec3f(uv * (viewTanHalfFov / 0.57735026919), -4.0)));
    var dist: f32 = 100.0;
    if (ray.z < -0.001 && eye.z > -0.23) { dist = (-0.23 - eye.z) / ray.z; }
    var floorPos: vec2f = (eye + ray * min(dist, 6.0)).xy;
    var flow: f32 = floorPos.y * (6.28318530718 / 2.19) + wave;
    var syrup: vec2f = vec2f(floorPos.x * 3.8, 1.23 * sin(flow) + 0.34 * sin(2.0 * flow + floorPos.x));
    var field: vec2f = pour(syrup, flow);
    var ripple: f32 = sin(3.5 * field.x + 0.9 * field.y);
    var ridge: f32 = smoothstep(0.87, 1.0, abs(ripple));
    var pool: vec3f = mix(vec3f(0.49, 0.079, 0.41), vec3f(1.0, 0.32, 0.49), smoothstep(-0.8, 1.15, floorPos.y - 0.45 * floorPos.x));
    pool += (0.10 * ripple + 0.14 * ridge) * vec3f(1.0, 0.5, 0.92);
    var shadow: f32 = 1.0;
    var wet: f32 = 0.0;
    var current: vec2f = vec2f(0.0);
    var proximity: f32 = 0.0;
    var normal: vec3f = vec3f(0.0);
    var kind: f32 = -1.0;
    var phase: f32 = 0.0;
    // Select the nearest repeated drop along the ray, independently of the
    // copy that casts a shadow on the syrup. Each stream advances one pitch.
    var across: f32 = max(dot(ray.xz, ray.xz), 1.0e-12);
    var invAcross: f32 = 1.0 / across;
    var sideScale: f32 = sqrt(across);
    for (var i: i32 = 0; i < 112; i++) {
        var drop: vec4f = DROPS[i];
        var pitch: f32 = 1.35 + motion * (1.10444444 + 0.82 * drop.z);
        var dy: f32 = drop.y - pitch * cycle;
        var z: f32 = 0.7 * drop.z - 0.09;
        var rel: vec2f = vec2f(drop.x, z) - eye.xz;
        var miss: f32 = abs(rel.x * ray.z - rel.y * ray.x);
        var bound: f32 = 1.16 * drop.z;
        if (i == 5 || i == 23 || i == 28 || i == 34) { bound = 1.95 * drop.z; }
        if (miss > bound * sideScale && abs(floorPos.x - drop.x) > 2.3 * drop.z + 0.02) { continue; }
        var base: vec2f = floorPos - vec2f(drop.x, dy);
        base.y -= pitch * floor(base.y / pitch + 0.5);
        var sep: vec2f = base - vec2f(0.45, -0.47) * drop.z;
        var depthFalloff: f32 = 1.0-smoothstep(0.04,4.08,dot(base,base)/(drop.z*drop.z));
        current += base*depthFalloff;
        proximity += depthFalloff;
        var occlusion: f32 = dot(sep, sep) / (drop.z * drop.z);
        shadow *= 0.64 + 0.36 * smoothstep(0.17, 3.1, occlusion);
        var foot: vec2f = base / (drop.z + 0.014);
        wet += (1.0 - smoothstep(0.0, 0.26, abs(dot(foot,foot) - 1.04 - ripple * 0.13))) * max(0.0, foot.y - foot.x);
        if (miss > bound * sideScale) { continue; }
        var along: f32 = dot(rel, ray.xz) * invAcross;
        var rayHeight: f32 = eye.y + ray.y * along;
        var lane: f32 = floor((rayHeight - dy) / pitch + 0.5);
        var copies: f32 = 1.0;
        // For steep views, visit the possible copies in front-to-back
        // order, clipped to the visible part of the stream's cylinder.
        if (pitch * sideScale > 2.0 * bound) {
            var gap: f32 = (rayHeight - dy - lane * pitch) * sideScale;
            if (gap * gap + miss * miss * invAcross > bound * bound) { continue; }
        } else {
            var extent: f32 = sqrt(max(0.0, bound * bound * across - miss * miss)) * invAcross;
            var entry: f32 = max(0.0, along - extent);
            var last: f32 = min(dist, along + extent);
            if (entry > last) { continue; }
            var startY: f32 = eye.y + ray.y * entry;
            var stopY: f32 = eye.y + ray.y * last;
            var low: f32 = ceil((min(startY, stopY) - bound - dy) / pitch);
            var high: f32 = floor((max(startY, stopY) + bound - dy) / pitch);
            lane = low;
            if (ray.y < 0.0) { lane = high; }
            copies = high - low + 1.0;
        }
        var seed: f32 = f32(i) * 7.53;
        var heading: f32 = 0.38 * sin(seed);
        if (i == 5) { heading = 0.80; }
        if (i == 8) { heading = 0.23; }
        var stretch: f32 = 1.0 + 0.04 * sin(seed);
        if (i == 4 || i == 5 || i == 8) { stretch = 1.14; }
        if (i == 34) { stretch = 0.57; }
        var radii: vec3f = drop.z * vec3f(1.0 / stretch, stretch, 0.95);
        for (var copyIndex: i32 = 0; copyIndex < 76; copyIndex++) {
            if (f32(copyIndex) >= copies) { break; }
            var center: vec3f = vec3f(drop.x, dy + lane * pitch, z);
            lane += sign(ray.y);
            var delta: vec3f = eye - center;
            var o: vec3f = vec3f(turn(delta.xy, -heading), delta.z) / radii;
            var d: vec3f = vec3f(turn(ray.xy, -heading), ray.z) / radii;
            if (i == 34 || i == 23 || i == 5 || i == 28) {
                var front: vec3f = o - d * (dot(o,d) / dot(d,d));
                if (i == 34) {
                    o.y += 0.52 * front.x * front.x;
                } else if (i == 5) {
                    o.x += 0.29 * sin(front.y * 2.5);
                } else {
                    o.x *= 1.0 + 0.44 * smoothstep(-0.54, 0.64, front.y);
                    o.y -= 0.23 * sin(front.x * 3.0);
                    d.x *= 1.0 + 0.44 * smoothstep(-0.54, 0.64, front.y);
                }
            }
            var a: f32 = dot(d,d);
            var closest: f32 = -dot(o,d) / a;
            var offset: vec3f = o + d * closest;
            var span: f32 = 1.0 - dot(offset,offset);
            if (span > 0.0) {
                var halfChord: f32 = sqrt(span / a);
                if (closest - halfChord <= 0.001) { halfChord = -halfChord; }
                var hit: f32 = closest - halfChord;
                if (hit > 0.001 && hit < dist) {
                    dist = hit;
                    kind = drop.w;
                    var local: vec3f = (offset - d * halfChord) / radii;
                    normal = sign(halfChord) * normalize(vec3f(turn(local.xy, heading), local.z));
                    phase = seed;
                    break;
                }
            }
        }
    }
    if (kind < 0.0) {
        var ribbon: vec2f = pour(floorPos*3.41+current*8.4,wave);
        var wake: f32 = smoothstep(0.51,0.91,cos(3.75*ribbon.x-1.47*ribbon.y));
        pool += vec3f(0.15,0.09,0.17)*wake*(0.71+0.29*gloss)*min(1.0,0.21+proximity);
        pool += vec3f(0.21,0.13,0.20)*smoothstep(0.19,0.63,current.x*3.8-current.y*4.1);
        return pool * (0.24 + 0.76 * shadow) + gloss * 0.2 * min(wet, 1.0) * vec3f(1.0, 0.65, 0.8);
    }
    return lacquer(normal, ray, kind, wave, phase);
}


@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(vec4f(paint(pos.xy), 1.0), pos.xy);
}
