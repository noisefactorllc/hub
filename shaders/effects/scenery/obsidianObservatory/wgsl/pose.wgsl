// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    orbit: f32,
    track: f32,
    altitude: f32,
    starlight: f32,
    lamps: f32,
    brass: f32,
    polish: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn clockPhase() -> f32 { return TAU*fract(uniforms.time); }
fn latitude() -> f32 { return 0.563+0.19*(uniforms.track-0.5); }
fn meridian() -> f32 { return 1.023-0.493*(uniforms.track-0.5); }
fn radial(az: f32) -> vec3f { return vec3f(sin(az),0.0,cos(az)); }
fn tangentAt(az: f32) -> vec3f { return vec3f(cos(az),0.0,-sin(az)); }

// Both the wall lining and the furniture use the same wrapped bay index.
fn chartBay(bay: f32) -> f32 {
    var k: f32 = bay-16.0*floor(bay/16.0+0.5);
    return 1.0-step(0.5,abs(abs(k)-3.0));
}

// Oriented solids in the room. The first column stores center and
// profile/material key. The next columns hold axes and half spans.
fn draw(pixel: vec2f) -> vec4f {
    var id: i32 = i32(pixel.y);
    var lane: i32 = id%96;
    var g: i32 = lane/24;
    var j: f32 = f32(lane%24);
    var pairSide: f32 = 2.0*step(12.0,j)-1.0;
    var k: f32 = wrapMod(j,12.0);
    var pc: vec3f = vec3f(0.0,0.38,0.0);
    var up: vec3f = vec3f(0.0,1.0,0.0);
    var along: vec3f = up;
    var across: vec3f = vec3f(1.0,0.0,0.0);
    var size: vec3f = vec3f(0.001);
    var kind: f32 = 1.0;
    var mat: f32 = 1.0;
    if (id<96) {
        // The barrel, finder and counterpoise share the optical axis.
        var az: f32 = meridian();
        var el: f32 = latitude();
        var axis: vec3f = radial(az)*cos(el)+up*sin(el);
        var lift: vec3f = up*cos(el)-radial(az)*sin(el);
        var crossbar: vec3f = tangentAt(az);
        var pivot: vec3f = vec3f(0.0,4.161,0.0);
        var tube: vec3f = pivot-crossbar*0.517;
        across = crossbar;
        along = axis;
        kind = 2.0;
        mat = 2.0;
        var r: f32 = 0.207;
        var len: f32 = 0.03;
        if (g==0) {
            var u: f32 = -2.31+0.246*j;
            r = 0.189+0.0032*j;
            len = 0.126;
            if (j<2.0) { r = 0.055+0.035*j; }
            if (j>=2.0 && j<4.0) { r = 0.137+0.038*(j-2.0); }
            if (j>=4.0 && j<21.0) { mat = 3.0; }
            if (j>=21.0) { r = 0.284; }
            pc = tube+axis*u;
        } else if (g==1) {
            var u: f32 = -2.411+0.524*k+0.081*pairSide;
            r = 0.211+0.0067*k;
            if (k<0.5) { r = 0.073; }
            if (k>0.5 && k<1.5) { r = 0.117; }
            if (k>1.5 && k<2.5) { r = 0.195; }
            if (k>9.5) { r = 0.305; }
            len = 0.011+0.006*pairSide;
            if (k>2.5 && k<9.5 && pairSide<0.0) { mat = 1.0; len = 0.021; };
            pc = tube+axis*u;
        } else if (g==2) {
            if (j<8.0) {
                pc = tube+lift*0.341+axis*(-1.853+0.173*j);
                r = 0.061;
                len = 0.087;
                if (j<1.0 || j>6.0) { r = 0.082; }
                if (j>0.0 && j<3.0) { mat = 3.0; }
            } else if (j<10.0) {
                along = lift;
                pc = tube+lift*0.254+axis*(-1.66+(j-8.0)*0.897);
                len = 0.096;
                r = 0.033;
            } else if (j<14.0) {
                pc = tube-lift*0.194+crossbar*0.133+axis*(-1.911+(j-10.0)*0.75);
                r = 0.031;
                len = 0.384;
            } else {
                // A skew declination shaft clears the pier and optical tube.
                along = normalize(crossbar*0.693-up*0.826+axis*0.446);
                var offset: f32 = (j-14.0)*0.192;
                len = 0.103;
                r = 0.077;
                mat = 1.0;
                if (j<16.0) { r = 0.158; }
                if (j==16.0 || j==19.0) { r = 0.109; mat = 2.0; }
                if (j==21.0 || j==22.0) { r = 0.231; mat = 2.0; len = 0.094; }
                if (j==23.0) { r = 0.092; mat = 2.0; }
                pc = pivot+offset*along;
            }
        } else {
            var shaft: vec3f = normalize(radial(az)*0.641+up*0.768);
            var hub: vec3f = pivot-0.53*shaft;
            along = shaft;
            mat = 1.0;
            pc = pivot-0.25*shaft;
            len = 0.52;
            r = 0.179;
            if (j==1.0) { pc = pivot+0.124*shaft; len = 0.077; r = 0.247; mat = 2.0; }
            if (j==2.0) { pc = pivot; len = 0.542; r = 0.144; along = crossbar; across = lift; }
            if (j==3.0) { pc = pivot-crossbar*0.229; len = 0.053; r = 0.237; along = crossbar; across = lift; }
            if (j==4.0) { pc = hub; len = 0.181; r = 0.091; mat = 2.0; }
            if (j==5.0 || j==6.0) {
                pc = hub-0.106*shaft;
                r = 0.297+0.057*(j-5.0);
                len = 0.027;
                kind = 3.0;
                mat = 2.0;
            }
            if (j>=7.0 && j<13.0) {
                var a: f32 = (j-7.0)*PI/6.0+clockPhase();
                pc = hub-0.106*shaft;
                along = crossbar*cos(a)+cross(shaft,crossbar)*sin(a);
                across = shaft;
                len = 0.34;
                r = 0.013;
                mat = 2.0;
            }
            if (j>=13.0 && j<16.0) {
                pc = pivot+axis*(0.08+0.188*(j-14.0))-crossbar*0.449;
                len = 0.068;
                along = axis;
                r = 0.268;
                if (j==14.0) { mat = 2.0; }
            }
            if (j>=16.0) {
                var a: f32 = (j-16.0)*PI*0.25;
                along = crossbar;
                across = lift;
                pc = pivot+crossbar*0.335+0.131*(lift*sin(a)+axis*cos(a));
                r = 0.027;
                len = 0.051;
                mat = 2.0;
            }
        }
        size = vec3f(r,len,r);
    } else if (id<192) {
        // Cast base, stepped mouldings, fluted panels and setting dials.
        var phi: f32 = 0.354;
        var face: vec3f = radial(phi+PI);
        var rail: vec3f = tangentAt(phi);
        across = rail;
        if (g==0) {
            var y: f32 = 0.049+j*0.072;
            var r: f32 = 0.706-0.046*j;
            var len: f32 = 0.042;
            if (j==0.0) { r = 0.737; len = 0.049; }
            if (j>=5.0 && j<18.0) {
                y = 0.477+(j-5.0)*0.228;
                r = 0.459-0.007*(j-5.0);
                len = 0.115;
                if (j==11.0) { r += 0.047; }
            }
            if (j>=18.0) {
                y = 3.323+0.083*(j-18.0);
                r = 0.359+0.077*cos(1.29*(j-19.0));
                len = 0.047;
                if (j>=21.0) { r = 0.27; }
            }
            if (j==1.0 || j==4.0 || j==19.0) { mat = 3.0; }
            kind = 5.0;
            size = vec3f(r,len,r);
            pc = up*y;
        } else if (g==1) {
            var a: f32 = phi+floor(j*0.33333334)*PI/4.0;
            var b: f32 = wrapMod(j,3.0);
            var y: f32 = 1.838;
            var r: f32 = 0.417;
            along = normalize(up-0.035*radial(a));
            across = tangentAt(a);
            size = vec3f(0.052,1.538,0.044);
            if (b==1.0) {
                y = 0.238;
                r = 0.561;
                along = normalize(up-0.53*radial(a));
                size = vec3f(0.044,0.235,0.057);
            }
            if (b==2.0) {
                y = 0.135;
                r = 0.649;
                along = up;
                kind = 2.0;
                mat = 2.0;
                size = vec3f(0.026,0.053,0.026);
            }
            pc = up*y+r*radial(a);
        } else if (g==2) {
            var a: f32 = phi+0.785398163*floor(k*0.5)+0.392699082;
            var y: f32 = 1.886;
            var dy: f32 = 1.441;
            var r: f32 = 0.439;
            var shift: f32 = pairSide*0.148;
            size = vec3f(0.019,dy,0.019);
            across = tangentAt(a);
            along = normalize(up-0.035*radial(a));
            if (wrapMod(k,2.0)>0.5) {
                y = 1.88+pairSide*1.296;
                r = 0.451-0.046*pairSide;
                size = vec3f(0.167,0.035,0.038);
                shift = 0.0;
                mat = 3.0;
            }
            pc = up*y+radial(a)*r+shift*across;
        } else {
            var radius: f32 = 0.181-0.061*step(12.0,j);
            var angle: f32 = k*TAU/10.0+clockPhase()*pairSide;
            var hub: vec3f = (0.961+0.512*step(12.0,j))*up+face*(0.517-0.012*pairSide);
            pc = hub;
            along = face;
            mat = 2.0;
            kind = 3.0;
            size = vec3f(radius,0.023,radius);
            if (k==1.0) { kind = 2.0; size = vec3f(0.036,0.068,0.036); }
            if (k>=2.0 && k<7.0) {
                kind = 2.0;
                along = up*cos(angle)+rail*sin(angle);
                across = face;
                size = vec3f(0.009,radius,0.009);
            }
            if (k>=7.0) {
                var y: f32 = 1.879+pairSide*1.45;
                pc = up*y+radial(phi+PI+0.785398163*(k-9.0))*(0.472-0.051*pairSide);
                kind = 4.0;
                size = vec3f(0.022);
            }
        }
    } else if (id<480) {
        // Wind treads, turned pickets and joined segments of the banister.
        var piece: i32 = (id-192)%144;
        var layer: i32 = piece/24;
        var stepId: f32 = f32(piece%24);
        var side: f32 = 2.0*step(336.0,f32(id))-1.0;
        var origin: vec3f = vec3f(side*3.531,0.0,5.371);
        var rise: f32 = 4.37/24.0;
        var sweep: f32 = TAU*1.35/24.0;
        var angle: f32 = (stepId-23.0)*sweep*side+0.586*side;
        var y: f32 = (stepId+1.0)*rise;
        var radialDir: vec3f = radial(angle);
        across = tangentAt(angle);
        pc = origin+0.537*radialDir+up*(y-0.035);
        size = vec3f(0.17,0.035,0.494);
        if (layer==1) {
            pc = origin+up*(y-0.079);
            kind = 2.0;
            size = vec3f(0.081,0.112,0.081);
        }
        if (layer==2) {
            pc = origin+0.99*radialDir+up*(y+0.414);
            kind = 2.0;
            size = vec3f(0.017,0.46,0.017);
        }
        if (layer==3 || layer==4) {
            var delta: f32 = 0.5*f32(layer-3);
            var a: vec3f = radial(angle+delta*side*sweep)*0.99+up*(y+0.861+rise*delta);
            var b: vec3f = radial(angle+(delta+0.5)*side*sweep)*0.99+up*(y+0.861+rise*(delta+0.5));
            pc = origin+0.5*(a+b);
            along = normalize(b-a);
            across = radialDir;
            kind = 2.0;
            size = vec3f(0.027,0.5*length(b-a)+0.006,0.027);
            mat = 3.0;
        }
        if (layer==5) {
            var a: vec3f = radialDir*0.972+up*(y-0.085);
            var b: vec3f = radial(angle+side*sweep)*0.972+up*(y-0.085+rise);
            pc = origin+0.5*(a+b);
            along = normalize(b-a);
            across = radialDir;
            size = vec3f(0.018,0.5*length(b-a)+0.008,0.055);
        }
    } else if (id<576) {
        var part: i32 = lane%6;
        var ang: f32 = (f32(lane/6)+0.5)*(TAU/16.0);
        var dir: vec3f = radial(ang);
        across = tangentAt(ang);
        mat = 3.0;
        kind = 2.0;
        pc = dir*7.093+up*2.274;
        if (part==0) {
            kind = 4.0;
            mat = 4.0;
            size = vec3f(0.084);
        } else if (part==1) {
            pc += up*0.103;
            size = vec3f(0.078,0.029,0.078);
        } else if (part==2) {
            pc += up*0.173;
            size = vec3f(0.028,0.078,0.028);
        } else if (part==3) {
            pc += dir*0.137+up*0.232;
            along = dir;
            size = vec3f(0.012,0.166,0.012);
        } else if (part==4) {
            pc += dir*0.343+up*0.232;
            along = dir;
            size = vec3f(0.049,0.123,0.049);
        } else {
            pc = dir*7.324+up*4.827;
            kind = 4.0;
            mat = 4.0;
            size = vec3f(0.056);
        }
    } else {
        var part: i32 = (id-576)%12;
        var bay: i32 = (id-576)/12;
        var az: f32 = f32(bay)*TAU/16.0;
        var side: f32 = 2.0*step(2.0,wrapMod(f32(bay),4.0))-1.0;
        var dir: vec3f = radial(az);
        across = tangentAt(az);
        var table: vec3f = dir*6.702+across*0.15*side;
        pc = table+up*0.485;
        mat = 5.0;
        if (part==0) {
            size = vec3f(0.079,0.48,0.079);
        } else if (part==1) {
            pc = table+up*0.052;
            size = vec3f(0.221,0.054,0.207);
        } else if (part==2) {
            pc = table+up*0.152;
            size = vec3f(0.122,0.064,0.122);
        } else if (part==3) {
            pc = table+up*0.924;
            size = vec3f(0.174,0.069,0.171);
        } else if (part<7) {
            along = normalize(up-dir*0.463);
            pc = table+up*1.061;
            size = vec3f(0.374,0.038,0.264);
            if (part>4) {
                var page: f32 = 2.0*f32(part-5)-1.0;
                pc += 0.076*along+across*page*0.162;
                along = normalize(along-across*0.133*page);
                size = vec3f(0.158,0.037,0.207);
                mat = 6.0;
            }
        } else {
            var armillary: vec3f = dir*7.796+up*1.419-across*0.721*side;
            pc = armillary;
            kind = 3.0;
            mat = 2.0;
            size = vec3f(0.221,0.013,0.221);
            if (part==7) { along = dir; }
            if (part==8) { along = normalize(dir+0.74*across); }
            if (part==9) { along = normalize(up-0.53*dir); }
            if (part==10) { kind = 4.0; size = vec3f(0.107); }
            if (part==11) { pc -= up*0.193; size = vec3f(0.051,0.177,0.051); kind = 2.0; }
        }
        // The lecterns alternate with carved brackets and keystones.
        if (part<7 && bay!=3 && bay!=13 && bay!=5 && bay!=11) {
            var a: f32 = az+PI/16.0;
            across = tangentAt(a);
            along = up;
            kind = 1.0;
            mat = 7.0;
            pc = 7.459*radial(a)+up*0.383;
            size = vec3f(0.277,0.168,0.083);
            if (part==1) {
                pc = 7.431*radial(a)+up*2.604;
                size = vec3f(0.269,0.037,0.116);
            }
            if (part==2) {
                pc = 7.421*radial(a)+up*2.671;
                size = vec3f(0.33,0.039,0.137);
            }
            if (part==3) {
                pc = 7.464*dir+up*3.659;
                size = vec3f(0.114,0.171,0.119);
                across = tangentAt(az);
            }
            if (part==4) {
                pc = 7.207*radial(a)+up*3.694;
                size = vec3f(0.039,0.491,0.054);
                along = normalize(up-0.761*radial(a));
                mat = 1.0;
            }
            if (part==5 || part==6) {
                pc = 7.419*radial(a)+up*1.482+across*(f32(part)-5.5)*0.291;
                kind = 2.0;
                size = vec3f(0.047,1.111,0.047);
            }
        }
        if (part>=7 && (bay%3==1 || bay==0) && chartBay(f32(bay))<0.5) {
            pc = dir*7.68+across*0.75+up*0.571;
            along = up;
            kind = 2.0;
            mat = 2.0;
            size = vec3f(0.018,0.539,0.018);
            if (part==8) { pc -= 1.501*across; }
            if (part>=9) {
                pc = dir*7.749+up*(1.134+f32(part-9)*0.48);
                size = vec3f(1.123,0.022,0.089);
                kind = 1.0;
                mat = 5.0;
            }
        }
    }
    var normal: vec3f = normalize(cross(across,along));
    var right: vec3f = cross(along,normal);
    if (pixel.x<1.0) { return vec4f(pc,10.0*kind+mat); }
    if (pixel.x<2.0) { return vec4f(right,size.x); }
    if (pixel.x<3.0) { return vec4f(along,size.y); }
    return vec4f(normal,size.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
