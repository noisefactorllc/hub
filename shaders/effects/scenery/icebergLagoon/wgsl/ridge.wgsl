// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    icebergs: f32,
    glacierBlue: f32,
    ripples: f32,
    twilight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}


fn swing() -> f32 {
    if (!rigChanged()) { return 0.0; }
    // Resolve the quarter-turn through the dominant component. The
    // matrix can carry a signed zero exactly on the transverse axis.
    var x: f32 = -viewMatrix[0].z;
    var z: f32 = viewMatrix[2].z;
    if (abs(x)>abs(z)) { return sign(x)*(1.57079632679-atan(z/abs(x))); }
    if (abs(z)<0.000001) { return 0.0; }
    return atan2(x,z);
}

fn survey() -> f32 {
    var pitch: f32 = abs(viewMatrix[1].z);
    // A frustum containing the pole needs all longitudes. Overscan
    // the wrap by a texel on either side for the filtered lookups.
    var lens: f32 = max(0.0,rigFov()-1.0);
    var pole: f32 = pitch+0.235*lens;
    return min(6.31,2.24+1.19*lens+4.07*smoothstep(0.31,0.84,pole));
}

fn principal(a: f32) -> f32 {
    return a-6.28318530718*floor(a/6.28318530718+0.5);
}


fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }

// Elevation is stored as projected slope along each bearing. Dark bands
// follow the displaced drainage coordinates, splitting around the peaks.
fn relief(u: f32, v: f32) -> vec4f {
    var az: f32 = u+0.011*sin(phase())/(0.51+v);
    var q: vec2f = vec2f(az*(1.19+0.61*v)+0.33,v+0.127*az);
    var ridge: f32 = fbm(q*vec2f(3.1,6.97));
    var cut: f32 = fbm(q*vec2f(13.07,26.3));
    var moraine: f32 = fbm(q*vec2f(73.61,46.71));
    var peak: f32 = 1.0-abs(2.0*ridge-1.0);
    var rib: f32 = 1.0-abs(2.0*cut-1.0);
    var height: f32 = 0.0001+0.045*v+0.019*(ridge-0.5)+0.007*(cut-0.5)+0.002*(moraine-0.5);
    var massif: f32 = 0.029*bell((az+0.631)*5.61)+0.009*bell((az-0.509)*5.89);
    var warp: f32 = (cut-0.51)*0.043+0.013*(moraine-0.5);
    var horn: f32 = sat(1.0-4.41*abs(az+0.524+warp)-2.12*abs(v-0.377));
    var saddle: f32 = sat(1.0-6.23*abs(az+0.419+warp)-3.361*abs(v-0.329));
    horn = max(horn,0.913*saddle);
    var shoreCut: f32 = fbm(vec2f(az*19.7,v*9.1)+vec2f(0.37,0.86));
    var crag: f32 = 0.48+0.44*shoreCut+0.35*rib;
    var cape: f32 = smoothstep(0.479,0.838,az+0.147*warp+0.032*cut)*bell(6.42*(v-0.231+0.042*ridge))*crag;
    var island: f32 = sat(1.0-8.713*abs(az+0.026+warp)-4.69*abs(v-0.781));
    var reef: f32 = sat(1.0-6.713*abs(az-0.36+warp)-3.77*abs(v-0.863));
    var notch: f32 = max(island,reef);
    var cuts: f32 = abs(2.0*fbm(q*vec2f(42.3,12.1)+vec2f(0.81*ridge))-1.0);
    var fins: f32 = fbm(q*vec2f(101.0,39.1)+vec2f(4.0*warp,0.0));
    var spine: f32 = smoothstep(0.31,0.83,peak)*smoothstep(0.21,0.78,cut);
    var black: f32 = 0.080*horn+0.05*cape+0.027*notch;
    height += 0.007*sin(13.41*az+v*5.371)*sin(4.37*v);
    height += smoothstep(0.71,0.947,v)*(0.004+0.013*ridge);
    var base: f32 = min(0.0,(v-0.046)*0.39);
    height += black*(0.34+0.311*ridge+0.19*rib+0.183*cut)+base;
    height += 0.008*bell((v-0.171)*11.0)*(1.0-0.57*cut-0.339*ridge);
    height += smoothstep(0.63,0.83,v)*(-0.0041+massif+0.006*(peak-0.761)+0.003*(moraine-0.59));
    var range: f32 = bell((v-0.82)*6.3);
    var rim: f32 = 0.032*bell((az+0.688+0.024*sin(22.0*az))*5.3);
    rim += 0.019*bell((az-0.44)*7.0)+0.014*bell((az-0.112)*17.0);
    var flank: f32 = smoothstep(0.052,0.142,v);
    var horns: f32 = sat(0.11+2.63*black+0.51*range+0.51*horn)*flank;
    var wear: f32 = 0.056*(spine-0.48)+0.029*(0.38-cuts)+0.012*(fins-0.53);
    height += horns*wear*0.094;
    height += range*(rim*(0.47+0.36*peak+0.29*cut)+0.0028*rib*rib);
    var lip: f32 = 0.0014*sin(az*213.0+v*41.0+5.0*moraine)+0.0022*(fins-0.49);
    height += lip*flank;
    var line: f32 = 14.9*v+16.1*az+2.81*sin(9.19*az+2.51*v)+2.31*ridge+0.71*cut;
    var striation: f32 = smoothstep(0.471,0.989,cos(line));
    var tongue: f32 = smoothstep(-0.53,-0.308,az)*(1.0-smoothstep(0.53,0.71,v));
    var smoothIce: f32 = 0.669-0.341*striation+0.213*(rib-0.47);
    var settle: f32 = smoothstep(0.051,0.079,height+0.026*(moraine-0.5))*smoothstep(0.489,0.771,v);
    var cover: f32 = 1.0-smoothstep(0.012,0.032,black+0.027*(ridge-0.53)+0.037*(cut-0.5));
    var snow: f32 = mix(0.083+0.719*settle,smoothIce,sat(0.93*tongue+0.27))*cover;
    snow = mix(snow,smoothIce,sat(0.759+0.16*cut-4.19*v)*(1.0-horn));
    snow += 0.083*ridge;
    var cap: f32 = smoothstep(0.066,0.097,height+0.046*(fins-0.52)+0.026*(rib-0.49));
    var icefall: f32 = smoothstep(0.25,0.89,spine+0.48*fins+0.16*(1.0-cuts));
    snow = mix(snow,mix(0.071,0.84,cap),smoothstep(0.012,0.054,black));
    snow = mix(snow,0.157+0.591*cap+0.084*icefall,range*0.87);
    snow += 0.17*(fins-0.5)-0.141*cuts;
    var mantle: f32 = smoothstep(0.36,0.59,v);
    snow += 0.081*mantle+0.091*tongue;
    height += 0.0047*tongue*(0.61-0.83*striation);
    // The buried ice stream splits round rock outcrops. Its sediment
    // ribbons are carried in the same coordinates as the ablated ice.
    var river: f32 = smoothstep(-0.531,-0.271,az+0.157*v-0.042*ridge)*(1.0-smoothstep(0.466,0.795,az+0.17*v));
    var flow: f32 = az+0.146*sin(3.8*v+0.531+az*3.4)+0.051*cut+0.017*moraine;
    var bow: f32 = flow+0.11*ridge*ridge;
    var medial: f32 = min(abs(bow+0.234),abs(bow-0.281+0.132*v));
    var seam: f32 = (0.33*bell(26.0*medial)+0.57*bell(103.0*medial))*smoothstep(0.07,0.23,v);
    var crest: f32 = bell((v-0.866)*13.0);
    var mesa: f32 = 0.016*sat(1.0-9.1*abs(az+0.139+1.13*warp))+0.013*sat(1.0-10.1*abs(az-0.351+1.54*warp));
    mesa += 0.008*bell((az-0.125+warp)*17.0);
    var knobs: f32 = mesa*crest*(0.541+0.341*peak+0.586*rib+0.36*(moraine-0.5));
    var serac: f32 = 0.081+0.092*cut+0.123*moraine;
    var iceFront: f32 = smoothstep(serac,serac+0.026,v);
    var surface: f32 = -0.003+0.041*v+(0.0069+0.0043*(fins-0.41))*iceFront+knobs+0.007*(ridge-0.5)+0.0032*(cut-0.5);
    surface += (0.002+0.007*(1.0-smoothstep(0.18,0.43,v)))*(moraine-0.482);
    surface += 0.0024*seam+0.0039*sin(az*12.0+4.0*v)+0.0022*(fins-0.5)*(0.28+crest);
    var white: f32 = 0.691-0.386*seam+0.369*(moraine-0.5)-0.655*smoothstep(0.0061,0.017,knobs+0.024*(fins-0.5)+0.021*(ridge-0.49));
    var shade: f32 = 0.131*peak+0.811*moraine+0.32*cut+0.47*(fins-0.28);
    shade = mix(shade,0.63+0.14*ridge+0.331*(moraine-0.5)-0.38*seam,river);
    height = mix(height,surface,river);
    snow = mix(snow,white,river);
    var band: f32 = 0.246*sin(16.9*az+6.31*v)+0.31*ridge;
    var stream: f32 = bell((v-0.37-0.16*band-0.15*az)*18.0);
    snow -= 0.149*stream*river;
    shade *= 1.0-0.199*stream*river;
    height += 0.0033*ridge*stream;
    var terminus: f32 = river*bell(9.7*(v-0.23));
    var cracks: f32 = noise2(vec2f(az*164.0+0.61*ridge,18.0*v+0.64*cut));
    var breakUp: f32 = smoothstep(0.42,0.75,cracks+0.18*fins);
    snow += terminus*(0.332*breakUp-0.148);
    shade += terminus*(0.282*breakUp-0.133);
    height += terminus*(0.0054*breakUp-0.0028);
    return vec4f(height,snow,shade,river*(1.0-smoothstep(0.47,0.76,v)));
}
fn draw(pixel: vec2f) -> vec4f {
    var x: f32 = principal((pixel.x/1792.0-0.5)*survey()+swing());
    var y: f32 = pixel.y/161.0;
    if (abs(x)>2.65) {
        var opposite: f32 = x-6.28318530718*sign(x);
        return mix(relief(x,y),relief(opposite,y),smoothstep(2.65,3.63318530718,abs(x)));
    }
    return relief(x,y);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
