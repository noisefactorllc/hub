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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float energy;
uniform float transit;
out vec4 fragColor;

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

float nightView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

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

// Store the local frame and the surface key once per solid.
vec4 draw(vec2 pixel) {
    float g = floor(pixel.y/24.0);
    float j = floor(pixel.y)-g*24.0;
    // The negative bays use the same dispatch clock as the crossing above.
    if (g==36.0 || g==37.0) { g = 35.0-g; }
    float seed = hashCell(ivec2(vec2(g,17.0)));
    float a = hashCell(ivec2(vec2(g,j)));
    float b = hashCell(ivec2(vec2(g,j+23.0)));
    float c = hashCell(ivec2(vec2(g,j+45.0)));
    float side = 1.0-4.0*fract(g*0.5);
    float key = a;
    // Bays of the viaduct in track coordinates, including their far flange.
    // Each advancing vehicle keeps its own light pattern across bay boundaries.
    float advance = 11.0*fract(time)+0.61*(transit-0.5);
    float serial = floor(11.0*fract((g-floor(advance))/11.0)+0.1);
    float bay = (g-2.0)*8.0;
    float car = bay+8.0*(fract(advance)-0.5);
    float x = bay;
    float y = 4.21;
    float z = 0.0;
    vec3 direction = vec3(0.0,1.0,0.0);
    vec3 extent = vec3(4.01,0.139,1.77);
    float yaw = -0.844;
    key = 0.1;
    if (j == 1.0) {
        y = 5.54;
        extent = vec3(4.01,0.17,1.52);
    } else if (j >= 2.0 && j < 10.0) {
        float localX = j-1.5;
        x += localX-4.0;
        y = 4.88;
        z = -1.58;
        direction = vec3(0.571,0.89,0.642);
        if (fract(localX*0.5) > 0.49) { direction.y = -0.89; }
        extent = vec3(0.123,0.946,0.143);
        key = 15.0;
    } else if (j == 10.0) {
        x -= 3.83;
        if (g == 2.0) { x -= 2.731; }
        if (g == 3.0) { x += 4.96; }
        y = 1.93;
        extent = vec3(0.46,2.42,1.21);
        key = 2.0+seed;
    } else if (j == 11.0) {
        y = 7.26;
        x = car;
        extent = vec3(3.71,1.02,1.22);
        key = 4.0+hashCell(ivec2(vec2(serial,56.0)));
    } else if (j == 12.0) {
        y = 4.02;
        z = -1.47;
        extent = vec3(1.32,0.042,0.058);
        key = 6.0;
    } else if (j == 13.0) {
        y = 8.35;
        z = -1.48;
        x -= 3.8;
        extent = vec3(0.049,2.84,0.061);
    } else if (j == 14.0) {
        y = 10.51;
        z = -1.44;
        extent = vec3(4.02,0.023,0.021);
    } else if (j == 15.0) {
        y = 6.07;
        z = -1.47;
        extent = vec3(4.02,0.029,0.048);
    } else if (j == 16.0) {
        // The bellows sit behind both car ends.
        x = car+4.0;
        y = 7.19;
        key = 8.0;
        extent = vec3(0.34,0.79,0.77);
    } else if (j == 17.0 || j == 18.0) {
        x = car+(j-17.5)*4.93;
        y = 6.01;
        key = 9.0;
        extent = vec3(0.79,0.29,1.02);
    } else if (j == 19.0) {
        x = car;
        y = 8.36;
        key = 8.5;
        extent = vec3(3.55,0.11,1.02);
    } else if (j == 20.0) {
        x -= 3.8;
        y = 10.15;
        z = -0.81;
        extent = vec3(0.052,0.061,1.18);
    } else if (j == 21.0) {
        x -= 3.8;
        y = 9.74;
        z = -0.94;
        direction = vec3(-0.747,0.81,0.665);
        extent = vec3(0.034,0.79,0.041);
    }

    if (j==22.0) {
        x += 0.17;
        y = 6.29;
        z = -1.61;
        extent = vec3(4.01,0.031,0.031);
    }
    if (j==23.0) {
        x += 0.13;
        y = 5.87;
        z = -1.61;
        extent = vec3(4.01,0.027,0.031);
    }
    vec3 center = vec3(0.6645*x-0.7473*z,y,15.1+0.7473*x+0.6645*z);
    if (g >= 11.0) {
        // Platform handrail, crimson obstruction beacons and cable run.
        float d = 3.61+(g-11.0)*6.7;
        float rail = -2.24;
        if (g > 16.0) { d -= 40.2; rail = 8.51; }
        if (g >= 25.0) { d = -3.09; rail = -2.24+10.75*(g-25.0); }
        yaw = 0.0;
        key = 0.1;
        direction = vec3(0.0,1.0,0.0);
        center = vec3(rail,0.54,d+(j-3.0)*0.94);
        extent = vec3(0.034,0.64,0.034);
        if (j >= 7.0) {
            center = vec3(rail,0.19*(j-6.0),d);
            extent = vec3(0.039,0.023,3.36);
        }
        if (j > 12.0) {
            center = vec3(rail,1.09,d);
            extent = vec3(0.057,1.09,0.052);
            if (j == 14.0) {
                center.y = 1.76;
                extent = vec3(0.154,0.316,0.096);
                key = 7.0;
            }
            if (j == 15.0) {
                center.y = 0.065;
                extent = vec3(0.16,0.13,3.36);
            }
        }
        if (j >= 16.0) {
            // Shield, side cheeks, and bundled cable along the edge.
            center = vec3(rail,1.934,d-0.14);
            extent = vec3(0.11,0.013,0.16);
            if (j == 16.0) { center.y = 2.035; }
            if (j == 17.0 || j == 18.0) {
                center.x += (j-17.5)*0.218;
                center.y = 1.908;
                extent = vec3(0.011,0.113,0.139);
            }
            if (j >= 19.0) {
                center = vec3(rail,0.19+0.063*(j-19.0),d);
                center.x += 0.14*(2.0*step(0.0,-rail)-1.0);
                extent = vec3(0.032,0.027,3.353);
            }
        }
    }
    if (g==11.0 || g==25.0) {
        // Low harness and grated drain in front of the inspection pier.
        center = vec3(-2.541,0.11+0.084*j,3.31);
        extent = vec3(0.042,0.033,3.34);
        key = 0.21;
        if (j>=4.0) {
            center = vec3(-2.541,0.237,0.14+0.371*(j-4.0));
            extent = vec3(0.043,0.183,0.023);
            key = 0.31;
        }
        if (g==25.0) {
            center = vec3(-2.121+0.0351*j,0.053,1.74);
            extent = vec3(0.011,0.014,0.216);
            if (j<2.0) {
                center = vec3(-1.681,0.054,1.741+0.211*(2.0*j-1.0));
                extent = vec3(0.389,0.017,0.019);
            }
            key = 0.21;
        }
    }
    if (g == 23.0) {
        // Web, stiffening ribs, stone plinth and caged amber lamp.
        yaw = 0.0;
        direction = vec3(0.0,1.0,0.0);
        vec3 anchor = vec3(-3.603,0.0,4.963);
        center = anchor+vec3(0.0,2.71,0.0);
        extent = vec3(0.573,3.19,0.486);
        key = 18.0;
        if (j>0.0) { key = 2.5; }
        if (j==1.0) {
            center = anchor+vec3(0.0,0.221,0.0);
            extent = vec3(0.811,0.381,0.693);
            key = 12.0;
        } else if (j>=2.0 && j<=5.0) {
            center = anchor+vec3(0.557*(4.0*fract(j*0.5)-1.0),2.71,-0.447+0.873*floor((j-2.0)*0.5));
            extent = vec3(0.083,2.31,0.097);
        } else if (j==6.0) {
            center = anchor+vec3(0.0,0.63,0.0);
            extent = vec3(0.741,0.059,0.681);
        } else if (j==7.0 || j==8.0) {
            center = anchor+vec3(0.727,1.131,-0.27+0.54*(j-7.0));
            direction = vec3(-0.39,1.0,0.0);
            extent = vec3(0.09,0.497,0.163);
        } else if (j==9.0) {
            center = anchor+vec3(0.0,1.06,-0.444);
            extent = vec3(0.63,0.121,0.049);
        } else if (j>=10.0) {
            vec3 lamp = vec3(-3.361,2.51,4.266);
            center = lamp;
            extent = vec3(0.091,0.153,0.083);
            key = 11.0;
            if (j>10.0 && j<=15.0) {
                center.y += 0.083*(j-13.0);
                extent = vec3(0.117,0.009,0.11);
                if (j==11.0 || j==15.0) { extent = vec3(0.137,0.036,0.124); }
                key = 13.0;
            } else if (j>=16.0 && j<=19.0) {
                center += vec3((j-17.5)*0.073,0.0,-0.101);
                extent = vec3(0.006,0.166,0.008);
                key = 13.0;
            } else if (j>=20.0) {
                center += vec3(0.113,0.0,(j-21.5)*0.071);
                extent = vec3(0.006,0.171,0.007);
                key = 13.0;
            }
        }
    }
    if (g == 24.0) {
        float ox = 61.7;
        float oz = -1.98;
        float oy = 7.51;
        yaw = -0.844;
        direction = vec3(0.0,1.0,0.0);
        key = 2.14;
        extent = vec3(12.49,2.16,0.15);
        if (j == 1.0) {
            oy = 9.72;
            oz = 0.0;
            extent = vec3(12.57,0.17,2.33);
        } else if (j > 1.0) {
            ox += 1.31*(j-11.5);
            oz = -2.19;
            extent = vec3(0.069,2.24,0.073);
            key = 0.2;
            if (j == 2.0) {
                key = 6.0;
                oy = 9.36;
                extent = vec3(0.068,0.061,2.2);
                oz = 0.0;
            }
        }
        center = vec3(0.6645*ox-0.7473*oz,oy,15.1+0.7473*ox+0.6645*oz);
    }
    if (g == 27.0) {
        // Pipe rack outside the pedestrian railing.
        yaw = 0.0;
        key = 12.0;
        direction = vec3(0.0,1.0,0.0);
        center = vec3(-3.79-0.43*j,-0.16+0.31*sin(j*2.77),8.0);
        extent = vec3(0.19,0.18,15.0);
        if (j >= 7.0 && j < 16.0) {
            center = vec3(-3.32,-0.67+0.121*(j-7.0),8.0);
            extent = vec3(0.113,0.11,15.0);
        }
        if (j >= 16.0) {
            center = vec3(-3.32,0.021,(j-16.0)*4.4);
            extent = vec3(0.161,0.539,0.096);
            key = 2.16;
        }
    }
    if (g == 28.0) {
        // Cast shoes beneath rail piers and a braced cap above each shoe.
        float id = 1.0+floor(j*0.5);
        float foot = (id-2.0)*8.0-3.83;
        if (id == 2.0) { foot -= 2.731; }
        if (id == 3.0) { foot += 4.96; }
        yaw = -0.844;
        direction = vec3(0.0,1.0,0.0);
        key = 12.0;
        center = vec3(0.6645*foot,0.163,15.1+0.7473*foot);
        extent = vec3(0.82,0.287,1.611);
        if (fract(j*0.5)>0.25) {
            center.y = 3.767;
            extent = vec3(1.091,0.311,1.587);
        }
    }
    if (g == 29.0) {
        // Distribution gantry and insulators.
        float id = floor(j*0.5);
        float bayX = (id-2.0)*8.0-3.8;
        float oz = -1.479;
        yaw = -0.844;
        key = 0.1;
        direction = vec3(0.0,1.0,0.0);
        center = vec3(0.6645*bayX-0.7473*oz,10.149,15.1+0.7473*bayX+0.6645*oz);
        extent = vec3(0.686,0.054,0.073);
        if (fract(j*0.5)>0.25) {
            center += vec3(0.304,0.151,0.342);
            extent = vec3(0.093,0.198,0.087);
            key = 13.0;
        }
    }
    if (g == 30.0) {
        // Illuminated side of the power station.
        yaw = 0.0;
        direction = vec3(0.0,1.0,0.0);
        center = vec3(23.91,4.96,22.0);
        extent = vec3(1.37,5.91,12.1);
        key = 14.0;
        if (j>=1.0 && j<13.0) {
            float stack = 5.06+0.37*a+0.917*step(0.79,b);
            center = vec3(21.84,stack,12.891+1.901*(j-1.0));
            extent = vec3(0.201,stack,0.211);
            key = 16.0;
        }
        if (j>=13.0) {
            center = vec3(21.97,1.51+0.701*(j-13.0),22.0);
            extent = vec3(0.107,0.096,12.1);
            key = 12.0;
        }
    }
    if (g == 31.0) {
        // Railing stanchions over the plate flanges.
        float railX = (j-5.0)*3.89;
        yaw = -0.844;
        center = vec3(0.6645*railX+1.17,5.991,13.99+0.7473*railX);
        key = 0.14;
        direction = vec3(0.0,1.0,0.0);
        extent = vec3(0.037,0.351,0.053);
    }
    if (g==32.0) {
        float rung = floor(j*0.5);
        float lx = (rung-2.0)*8.0;
        float oz = 0.96;
        float hgt = 9.94;
        if (fract(j*0.5)>0.1) { hgt = 10.83; oz = -1.981; }
        center = vec3(0.6645*lx-0.7473*oz,hgt,15.1+0.7473*lx+0.6645*oz);
        direction = vec3(0.0,1.0,0.0);
        yaw = -0.844;
        extent = vec3(4.021,0.016,0.016);
        key = 0.19;
    }
    if (g==33.0) {
        // Angle plates, struts, voltage box and heavy cable returns.
        key = 15.0;
        center = vec3(-4.98,2.417,4.76);
        extent = vec3(0.094,2.16,0.117);
        direction = vec3(0.367,1.0,0.0);
        yaw = 0.0;
        if (j==1.0) { direction.x = -0.367; }
        if (j>=2.0 && j<6.0) {
            direction = vec3(0.0,1.0,0.0);
            center = vec3(-5.171,0.671+1.111*(j-2.0),4.591);
            extent = vec3(0.667,0.081,0.103);
            key = 0.23;
        }
        if (j>=6.0 && j<12.0) {
            direction = vec3(0.0,1.0,0.0);
            center = vec3(-2.573,1.011,5.23);
            key = 12.0;
            extent = vec3(0.189,0.269,0.194);
            if (j>6.0) {
                center += vec3(0.0,0.071*(j-9.0),-0.206);
                extent = vec3(0.14,0.013,0.023);
                key = 0.26;
            }
        }
        if (j>=12.0) {
            float slot = floor((j-12.0)*0.25);
            float a0 = 1.571*fract(j*0.25);
            float rad = 0.491+slot*0.071;
            center = vec3(-2.11-rad*cos(a0),0.71-rad*sin(a0),5.13+slot*0.084);
            direction = vec3(sin(a0),-cos(a0),0.0);
            extent = vec3(0.034,0.139,0.034);
            key = 0.18;
        }
    }
    if (g==34.0 || g==35.0) {
        // A second-level pipe overpass at the industrial skyline.
        yaw = -0.147;
        direction = vec3(0.0,1.0,0.0);
        center = vec3((j-8.271)*2.019,5.1,51.04+0.299*j);
        extent = vec3(0.071,0.933,0.194);
        key = 0.12;
        if (g==34.0) {
            direction = normalize(vec3(0.97,1.0-4.0*fract(0.5*j),0.143));
            extent = vec3(0.056,1.411,0.093);
            center.x += 0.977;
            key = 15.0;
        }
        if (g==35.0 && j<5.0) {
            center = vec3(6.11,4.173+0.47*j,54.291);
            extent = vec3(24.19,0.063,0.431);
            if (j==1.0 || j==2.0 || j==3.0) { extent.y = 0.031; }
        }
    }
    if (g >= 38.0) {
        yaw = 0.0;
        direction = vec3(0.0,1.0,0.0);
        key = 0.1;
        float flank = 1.0-4.0*fract(0.5*j);
        if (g==38.0) {
            // The electric line runs out of a covered maintenance bay.
            yaw = -0.844;
            float ox = -40.0;
            float oy = 4.0;
            float oz = 0.0;
            extent = vec3(10.38,0.193,2.57);
            if (j==1.0) {
                oy = 11.41;
                extent = vec3(10.57,0.181,2.83);
            } else if (j==2.0 || j==3.0) {
                oy = 7.69;
                oz = 2.31*flank;
                extent = vec3(10.29,3.71,0.167);
                key = 20.0;
            } else if (j==4.0) {
                ox = -50.12;
                oy = 7.69;
                extent = vec3(0.173,3.71,2.38);
                key = 8.0;
            } else if (j<17.0 && j>4.0) {
                ox = -50.07+4.033*floor(0.5*(j-5.0));
                oy = 7.669;
                oz = 2.49*flank;
                extent = vec3(0.119,3.66,0.134);
                key = 2.31;
            } else if (j>=17.0 && j<=20.0) {
                ox = -49.13+7.61*floor(0.5*(j-17.0));
                oy = 1.87;
                oz = 1.92*flank;
                extent = vec3(0.537,2.211,0.492);
                key = 12.0;
            } else if (j>20.0) {
                ox = -29.81;
                oy = 11.17;
                extent = vec3(0.091,0.077,1.99);
                key = 6.0;
                if (j>=22.0) {
                    oy = 7.67;
                    oz = flank*2.27;
                    extent = vec3(0.171,3.61,0.241);
                    key = 15.0;
                }
            }
            center = vec3(0.6645*ox-0.7473*oz,oy,15.1+0.7473*ox+0.6645*oz);
        } else if (g<=41.0) {
            // Through trusses carry service lines and hooded signal heads.
            float stationZ = -11.6;
            if (g==40.0) { stationZ = -29.3; }
            if (g==41.0) { stationZ = -54.5; }
            float chord = 5.53+1.29*seed;
            float legX = 3.14+6.66*flank;
            center = vec3(legX,chord*0.5+0.71,stationZ);
            extent = vec3(0.199,chord*0.5+0.821,0.26);
            key = 15.0;
            if (j==2.0 || j==3.0) {
                center.y = 0.34;
                extent = vec3(0.481,0.61,0.541);
                key = 12.0;
            } else if (j==4.0 || j==5.0) {
                center = vec3(3.14,chord+1.54*(j-4.0),stationZ);
                extent = vec3(6.931,0.126,0.314);
                key = 0.14;
            } else if (j>=6.0 && j<16.0) {
                center = vec3(-3.52+(j-5.5)*1.332,chord+0.77,stationZ);
                direction = vec3(1.332,flank*1.54,0.0);
                extent = vec3(0.097,1.041,0.151);
            } else if (j==16.0 || j==17.0) {
                center = vec3(3.14,chord+0.289+0.147*(j-16.0),stationZ-0.227);
                extent = vec3(7.301,0.047,0.093);
                key = 8.5;
            } else if (j==18.0 || j==19.0) {
                center = vec3(3.14+3.681*flank,chord-0.176,stationZ);
                extent = vec3(1.471,0.051,0.087);
                key = 6.0;
            } else if (j>=20.0) {
                center = vec3(3.14+3.51*flank,chord-0.431,stationZ+0.13);
                extent = vec3(0.154,0.316,0.096);
                key = 7.0;
                if (j>=22.0) {
                    center.y += 0.261;
                    center.z += 0.126;
                    extent = vec3(0.196,0.034,0.157);
                    key = 13.0;
                }
            }
        } else if (g<=45.0) {
            // Ribbed intermodal boxes on parked double bogie wagons.
            float siding = -9.02;
            float wagonZ = -14.91;
            if (g==43.0) { siding = -12.314; wagonZ = -26.83; }
            if (g==44.0) { siding = 13.446; wagonZ = -19.67; }
            if (g==45.0) { siding = 16.74; wagonZ = -10.84; }
            yaw = -1.570796327;
            center = vec3(siding,0.911,wagonZ);
            extent = vec3(6.117,0.153,1.363);
            float topY = 3.731+0.41*seed;
            if (j==1.0) {
                center.y = 0.5*(1.061+topY);
                extent = vec3(5.931,0.5*(topY-1.061),1.277);
                key = 19.0+seed;
            } else if (j==2.0) {
                center.y = topY+0.063;
                extent = vec3(6.004,0.069,1.336);
                key = 8.5;
            } else if (j==3.0 || j==4.0) {
                center.y = 0.49;
                center.z += 4.391*flank;
                extent = vec3(0.881,0.291,1.053);
                key = 9.0;
            } else if (j>=5.0 && j<21.0) {
                center.x += 1.279*flank;
                center.y = 0.5*(1.061+topY);
                center.z += 1.68*(floor(0.5*(j-5.0))-3.5);
                extent = vec3(0.071,0.5*(topY-1.041),0.061);
                key = 2.33;
            } else if (j==21.0) {
                center.y = 0.668;
                extent = vec3(5.81,0.131,0.51);
                key = 8.5;
            } else if (j>21.0) {
                center.x += 1.143*flank;
                center.z += 6.133;
                extent = vec3(0.023,0.043,0.103);
                key = 11.0;
            }
        } else if (g<=49.0) {
            // Masonry freight depots with raised aprons and shutter bays.
            float wallX = -15.31;
            float depotZ = -32.37;
            if (g==48.0) { depotZ = -54.63; }
            if (g==47.0) { wallX = 19.94; depotZ = -12.31; }
            if (g==49.0) { wallX = 19.94; depotZ = -34.57; }
            float ridge = 8.17+4.511*seed;
            yaw = -1.570796327;
            center = vec3(wallX-4.31*side,0.5*ridge-0.121,depotZ);
            extent = vec3(11.091,0.5*ridge+0.121,4.31);
            key = 20.0;
            if (j==1.0) {
                center.y = ridge+0.1;
                extent = vec3(11.125,0.127,4.681);
                key = 0.17;
            } else if (j==2.0 || j==3.0) {
                center.x = wallX+0.77*side;
                center.y = 0.381;
                extent = vec3(11.103,0.551,0.911);
                key = 12.0;
                if (j==3.0) {
                    center.y = 4.661;
                    extent = vec3(11.103,0.139,1.091);
                    key = 8.5;
                }
            } else if (j>=4.0 && j<19.0) {
                center.z += 4.37*(floor((j-4.0)/3.0)-2.0);
                float part = (j-4.0)-3.0*floor((j-4.0)/3.0);
                center.x = wallX+side*0.046;
                center.y = 2.431;
                extent = vec3(1.431,1.517,0.067);
                key = 21.0;
                if (part==1.0) {
                    center.x += side*1.26;
                    center.y = 4.48;
                    extent = vec3(0.47,0.051,0.101);
                    key = 11.0;
                } else if (part==2.0) {
                    center.z += 2.08;
                    center.y = ridge*0.5;
                    extent = vec3(0.161,ridge*0.5,0.213);
                    key = 15.0;
                }
            } else if (j>=19.0) {
                float stackY = 1.671+5.93*a;
                center.x -= 2.51*side;
                center.y = ridge+stackY;
                center.z += (j-21.0)*1.171;
                extent = vec3(0.31,stackY+0.013,0.31);
                key = 16.0;
            }
        } else {
            // Open platform edge with end gates and obstruction lights.
            float railX = -2.24;
            float firstZ = -2.97;
            if (g==51.0) { railX = 8.51; firstZ = -6.45; }
            center = vec3(railX,0.541,firstZ-1.72*j);
            extent = vec3(0.046,0.661,0.053);
            key = 2.51;
            if (j>=16.0 && j<20.0) {
                center = vec3(railX,0.382*(j-16.0),firstZ-12.9);
                extent = vec3(0.059,0.032,12.96);
                if (j==16.0) {
                    center.y = 0.063;
                    extent = vec3(0.167,0.131,12.96);
                }
            } else if (j>=20.0) {
                center = vec3(railX,1.133,firstZ-5.16);
                extent = vec3(0.061,1.189,0.083);
                if (j==21.0) {
                    center.y = 1.76;
                    extent = vec3(0.154,0.316,0.096);
                    key = 7.0;
                } else if (j==22.0) {
                    center.y = 2.027;
                    center.z += 0.149;
                    extent = vec3(0.177,0.031,0.19);
                    key = 13.0;
                } else if (j==23.0) {
                    center.y = 0.251;
                    extent = vec3(0.163,0.271,0.151);
                    key = 12.0;
                }
            }
        }
    }
    if (pixel.y>=864.0) {
        // Keep the original framing clear at the far end of the approach.
        extent *= smoothstep(0.0,1.0,nightView());
    }
    vec3 axis = normalize(direction);
    vec3 right = normalize(cross(axis,vec3(sin(yaw),0.0,cos(yaw))));
    vec3 front = cross(right,axis);
    if (pixel.x < 1.0) { return vec4(center,key); }
    if (pixel.x < 2.0) { return vec4(right,extent.x); }
    if (pixel.x < 3.0) { return vec4(axis,extent.y); }
    return vec4(front,extent.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
