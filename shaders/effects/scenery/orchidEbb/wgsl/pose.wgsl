// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    aperture: f32,
    sway: f32,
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

fn orchidView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }

// Holdfast, size and prevailing lean along the broken rocky shoals.
fn poolRoot(g: f32) -> vec4f {
    if (g==16.0) { return vec4f(3.851,-1.351,0.856,1.719); }
    if (g==17.0) { return vec4f(-3.713,-1.957,0.793,1.074); }
    if (g==18.0) { return vec4f(-0.813,-4.913,0.981,1.103); }
    if (g==19.0) { return vec4f(1.381,-5.557,0.539,2.713); }
    if (g==20.0) { return vec4f(5.019,0.619,0.478,3.611); }
    if (g==21.0) { return vec4f(6.341,-2.131,0.631,2.231); }
    if (g==22.0) { return vec4f(4.531,-4.317,0.527,4.161); }
    if (g==23.0) { return vec4f(-5.691,0.417,0.717,-1.479); }
    if (g==24.0) { return vec4f(-6.191,-3.137,0.447,0.247); }
    if (g==25.0) { return vec4f(-4.051,-6.083,0.697,0.973); }
    if (g==26.0) { return vec4f(-2.147,-6.771,0.483,0.101); }
    if (g==27.0) { return vec4f(0.991,-9.417,0.731,1.311); }
    if (g==28.0) { return vec4f(4.171,-10.691,0.481,0.911); }
    if (g==29.0) { return vec4f(-9.371,-4.157,0.773,-0.941); }
    if (g==30.0) { return vec4f(8.917,-7.531,0.663,2.397); }
    return vec4f(-2.718,-15.711,0.673,2.451);
}

fn poolTurn(v: vec3f, spin: vec2f) -> vec3f {
    return vec3f(spin.x*v.x-spin.y*v.z,v.y,spin.y*v.x+spin.x*v.z);
}

fn rootAt(g: f32) -> vec4f {
    var z: f32 = 4.21+g*1.726;
    var seed: f32 = hashCell(vec2i(vec2f(g,17.0)));
    var scale: f32 = 0.346+0.361*seed;
    var foot: vec3f = vec3f(-2.71-0.193*z+1.517*sin(z*0.691),-0.039,z);
    if (g==0.0) { foot = vec3f(-2.531,0.039,3.261); scale = 1.087; }
    if (g==1.0) { foot = vec3f(-3.497,0.011,5.153); scale = 0.68; }
    if (g==2.0) { foot = vec3f(-2.847,-0.041,7.113); scale = 0.69; }
    if (g==3.0) { foot = vec3f(-1.121,-0.061,9.731); scale = 0.581; }
    if (g==4.0) { foot = vec3f(-2.459,-0.053,11.371); scale = 0.537; }
    if (g>=5.0) { foot.x -= 3.219*fract(g*0.5); }
    if (g>=16.0 && g<32.0) {
        var shoal: vec4f = poolRoot(g);
        foot = vec3f(shoal.x,0.007,shoal.y);
        scale = shoal.z;
    }
    return vec4f(foot,scale);
}

// Follow the same bending spine from the holdfast to the last anther.
fn filament(origin: vec3f, axis: vec3f, spread: vec3f, k: f32, scale: f32) -> vec3f {
    return origin+scale*(axis*k+spread*k*(-0.791+1.791*k)+vec3f(0.0,-0.153*sin(3.14159265*k),0.0));
}

fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var g: f32 = floor(pixel.y/48.0);
    var j: f32 = floor(pixel.y)-g*48.0;
    var seed: f32 = hashCell(vec2i(vec2f(g,17.0)));
    var a: f32 = hashCell(vec2i(vec2f(g,j)));
    var b: f32 = hashCell(vec2i(vec2f(g,j+23.0)));
    var c: f32 = hashCell(vec2i(vec2f(g,j+45.0)));
    var basePlant: vec4f = rootAt(g);
    var foot: vec3f = basePlant.xyz;
    var scale: f32 = basePlant.w;
    var swayX: f32 = uniforms.sway*sin(t+g*2.711);
    var swayZ: f32 = uniforms.sway*cos(t*2.0+g*1.881);
    var knee: vec3f = foot+vec3f(0.051+0.093*swayX,0.553,0.043*swayZ)*scale;
    var neck: vec3f = knee+vec3f(0.212+0.111*swayX,0.427,0.081*swayZ-0.052)*scale;
    var angle: f32 = 1.719+1.987*(seed-0.5)+0.17*swayZ;
    var rise: f32 = 0.251+0.981*seed+0.17*swayX;
    if (g==0.0) { angle = 1.457+0.081*swayZ; rise = 0.621+0.147*swayX; }
    var spine: vec3f = normalize(vec3f(sin(angle),rise,cos(angle)));
    var tangent: vec3f = normalize(cross(spine,vec3f(0.0,1.0,0.0)));
    var up: vec3f = cross(tangent,spine);
    var axis: vec3f = normalize(knee-foot);
    var right: vec3f = normalize(cross(axis,vec3f(0.0,0.0,1.0)));
    var front: vec3f = cross(right,axis);
    var center: vec3f = 0.5*(knee+foot);
    var extent: vec3f = vec3f(0.061*scale,0.571*length(knee-foot),0.059*scale);
    var key: f32 = 2.12;
    var bend: vec2f = vec2f(-0.024*scale,0.011*swayZ*scale);
    var halfSpan: f32 = 0.5*length(knee-foot);
    var radius0: f32 = 0.071*scale;
    if (j==1.0) {
        axis = normalize(neck-knee);
        right = normalize(cross(axis,vec3f(0.0,0.0,1.0)));
        front = cross(right,axis);
        center = 0.5*(knee+neck);
        extent = vec3f(0.059*scale,0.579*length(neck-knee),0.062*scale);
        key = 2.63;
        bend = vec2f(-0.026*scale,0.013*scale);
        halfSpan = 0.5*length(neck-knee);
        radius0 = 0.071*scale;
    }
    // Radial sheets meet at the throat and flare into a scalloped bell.
    if (j>=2.0 && j<10.0) {
        var roll: f32 = (j-2.0)*0.78539816+0.811*seed+0.081*swayZ;
        front = up*cos(roll)+tangent*sin(roll);
        axis = spine;
        right = cross(axis,front);
        var len: f32 = (0.731+0.311*a)*scale;
        var radius: f32 = (0.397+0.219*uniforms.aperture+0.117*c)*scale;
        var curl: f32 = smoothstep(-0.41,0.77,front.y);
        radius *= 1.0+0.891*curl;
        len *= 1.0-0.211*curl;
        var lip: f32 = smoothstep(-0.17,0.971,-front.y);
        radius *= 1.0+0.127*lip;
        len *= 1.0-0.179*lip;
        extent = vec3f(radius*1.419,len,radius);
        center = neck+spine*(len*0.969)+front*(radius*0.84+0.063*scale);
        key = 0.091+0.881*b;
    }
    if (j>=10.0 && j<46.0) {
        var index: f32 = floor((j-10.0)*0.25);
        var section: f32 = j-10.0-index*4.0;
        var theta: f32 = index*2.39996+0.081*swayX;
        var salt: f32 = hashCell(vec2i(vec2f(index+6.0,313.0+g)));
        var reach: f32 = 2.599+0.591*salt;
        var spoke: vec3f = up*cos(theta)+tangent*sin(theta);
        var spread: vec3f = spoke*(0.309+0.461*uniforms.aperture)+up*(0.391+0.197*salt);
        var origin: vec3f = neck+spine*0.351*scale;
        var path: vec3f = normalize(spine-0.281*up);
        if (g==0.0) { path = normalize(vec3f(1.0,0.193,0.137)); }
        var v: f32 = section/3.0;
        var p: vec3f = filament(origin,path*reach,spread,v,scale*0.819);
        var q: vec3f = filament(origin,path*reach,spread,v+0.3333333,scale*0.819);
        axis = normalize(q-p);
        right = normalize(cross(axis,up));
        front = cross(right,axis);
        center = 0.5*(p+q);
        var r: f32 = (0.0051-0.0021*v+0.0031*salt)*scale;
        extent = vec3f(r,0.5*length(q-p)+r,r);
        key = 3.0+salt*0.911;
        var arc: vec3f = filament(origin,path*reach,spread,v+0.16666667,scale*0.819)-center;
        bend = vec2f(dot(arc,right),dot(arc,front));
        halfSpan = 0.5*length(q-p);
        radius0 = r;
        if (section>=3.0) {
            center = p;
            extent = vec3f(0.011+0.0161*salt)*scale;
            key = 4.0+0.77*salt;
        }
    }
    if (j==46.0) {
        axis = normalize(neck-knee+0.59*scale*spine);
        right = normalize(cross(axis,tangent));
        front = cross(right,axis);
        center = neck+0.027*scale*axis;
        extent = vec3f(0.116,0.193,0.119)*scale;
        key = 1.0+0.97*seed;
    }
    if (j==47.0) {
        var tilt: f32 = 3.14159*(j-46.0)+2.31*seed+0.771*c+0.171*swayZ;
        var slope: f32 = -0.179+0.127*b;
        axis = normalize(vec3f(sin(tilt),slope,cos(tilt)));
        right = vec3f(cos(tilt),0.0,-sin(tilt));
        front = cross(axis,right);
        extent = vec3f(0.039+0.031*a,0.281+0.193*c,0.168+0.123*b)*scale;
        center = foot+axis*extent.y+vec3f(0.0,0.177*scale,0.0);
        key = 5.01+0.79*b;
    }
    if ((g>=10.0 && g<16.0) || g>=32.0) {
        // Low stacks of brittle lava, rounded tidal rubble and mussels.
        var reef: f32 = floor(j/12.0)+4.0*(g-10.0);
        var part: f32 = j-12.0*floor(j/12.0);
        var f: f32 = hashCell(vec2i(vec2f(reef,99.0)));
        var salt: f32 = hashCell(vec2i(vec2f(reef,77.0)));
        var depth: f32 = 0.921+reef*0.47;
        var x: f32 = -0.739*depth+1.321*sin(reef*0.733)+0.791*f;
        var r: f32 = 0.163+0.479*salt;
        if (reef==0.0) { x = -1.179; depth = 1.241; r = 0.411; }
        if (reef==1.0) { x = -2.611; depth = 2.931; r = 0.613; }
        if (reef==2.0) { x = -0.297; depth = 1.393; r = 0.113; }
        if (reef==3.0) { x = -0.076; depth = 2.741; r = 0.229; }
        if (reef==4.0) { x = -2.957; depth = 5.113; r = 0.621; }
        if (reef>=6.0 && reef<13.0) { x += 3.721*f; r *= 0.599; }
        if (reef>=13.0 && reef<23.0) {
            var plant: vec4f = rootAt(reef-13.0);
            x = plant.x;
            depth = plant.z;
            r = plant.w*(0.471+0.213*salt);
        }
        if (reef==11.0) { x = -1.429; depth = 2.271; r = 0.477; }
        if (reef==12.0) { x = -1.771; depth = 2.771; r = 0.281; }
        if (reef==23.0) { x = -0.819; depth = 1.671; r = 0.196; }
        if (reef>=88.0) {
            // The central stone and a nearby wash of smaller tide-worn rubble.
            var shoal: vec4f = poolRoot(16.0+floor((reef-88.0)*0.5));
            r = shoal.z*(0.811+0.417*salt);
            x = shoal.x;
            depth = shoal.y;
            if (fract(0.5*reef)>0.0) {
                var bearing: f32 = 6.28318530718*f;
                x += r*1.931*cos(bearing);
                depth += r*1.931*sin(bearing);
                r *= 0.391+0.373*salt;
            }
        }
        var base: vec3f = vec3f(x,0.007,depth);
        var size: f32 = r*(0.211+0.531*sq(c));
        if (part<1.0) { size = 0.559*r; }
        center = base+vec3f((a-0.5)*2.18*r,min(0.157*size,0.317*r*sq(b)-0.131*size),(b-0.5)*1.531*r);
        if (part<1.0) { center = base; }
        axis = normalize(vec3f(0.837*(a-0.5),1.0,0.739*(c-0.5)));
        right = normalize(cross(axis,vec3f(0.0,0.0,1.0)));
        front = cross(right,axis);
        extent = vec3f(0.971,0.657+0.557*f,0.816+0.24*a)*size;
        key = 6.0+0.951*a;
        if (part>=8.0 || (part==7.0 && ((reef>=13.0 && reef<23.0) || reef>=88.0))) {
            var root: vec3f = base+vec3f(r*(a-0.393)*1.271,-0.061*r,r*(c-0.48)*1.411);
            var curl: f32 = 5.711*b+0.227*swayX;
            axis = normalize(vec3f(sin(curl),-0.139+0.37*c,cos(curl)));
            right = vec3f(cos(curl),0.0,-sin(curl));
            front = cross(axis,right);
            extent = vec3f(0.051+0.071*a,0.361+0.253*c,0.397+0.173*b)*r;
            center = root+axis*extent.y*0.617+vec3f(0.0,0.217*r,0.0);
            key = 7.0+0.781*a;
        }
    }
    if (key>=2.0 && key<4.0) {
        var thick: f32 = radius0;
        if (key>2.5 && key<3.0) { thick *= 1.961; }
        extent = vec3f(abs(bend.x)+thick,halfSpan+radius0,abs(bend.y)+thick);
    }
    if (g>=16.0) {
        // Transform the complete plant about its root so that swaying joints stay closed.
        var id: f32 = g;
        if (g>=32.0) { id = 16.0+2.0*(g-32.0)+floor(j/24.0); }
        var shoal: vec4f = poolRoot(id);
        var anchor: vec3f = vec3f(shoal.x,0.007,shoal.y);
        if (g<32.0) {
            var spin: vec2f = vec2f(cos(shoal.w),sin(shoal.w));
            center = anchor+poolTurn(center-anchor,spin);
            right = poolTurn(right,spin);
            axis = poolTurn(axis,spin);
            front = poolTurn(front,spin);
        }
        // The edge of the original lens can touch the nearest lateral clumps.
        if (shoal.y> -4.0) {
            var growth: f32 = max(0.00001,smoothstep(0.0,1.0,orchidView()));
            center = anchor+(center-anchor)*growth;
            extent *= growth;
            bend *= growth;
            halfSpan *= growth;
            radius0 *= growth;
        }
    }
    if (pixel.x>4.0) { return vec4f(bend,halfSpan,radius0); }
    if (pixel.x<1.0) { return vec4f(center,key); }
    if (pixel.x<2.0) { return vec4f(right,extent.x); }
    if (pixel.x<3.0) { return vec4f(axis,extent.y); }
    return vec4f(front,extent.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
