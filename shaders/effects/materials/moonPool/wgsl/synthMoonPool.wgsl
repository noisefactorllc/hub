@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> outputMode: i32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> rotation: f32;
@group(0) @binding(4) var<uniform> time: f32;
@group(0) @binding(5) var<uniform> phase: f32;
@group(0) @binding(6) var<uniform> motion: f32;
@group(0) @binding(7) var<uniform> lighting: f32;
@group(0) @binding(8) var<uniform> roughness: f32;
@group(0) @binding(9) var fieldTex: texture_2d<f32>;
@group(0) @binding(10) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(11) var<uniform> viewTanHalfFov: f32;

const TAU: f32 = 6.28318530718;
const PI: f32 = 3.14159265359;
const nmExtendedColor: bool = false;

fn fetchField(q: vec2i, repeatUV: bool) -> vec4f {
    let size = vec2i(textureDimensions(fieldTex));
    if (!repeatUV) { return textureLoad(fieldTex, clamp(q, vec2i(0), size - vec2i(1)), 0); }
    return textureLoad(fieldTex, (q + size) % size, 0);
}

fn panels(ray: vec3f, t: f32, r: f32) -> f32 {
    var x: f32 = ray.x + ray.z * 0.21 + 0.16 * ray.y;
    var strip: f32 = (x + 0.22 - 0.52 * motion * sin(t)) / (0.064 + 0.51 * r);
    var rim: f32 = (ray.y - 0.48 + 0.16 * motion * cos(2.0 * t)) / (0.086 + 0.35 * r);
    var box: f32 = exp(-strip * strip) * smoothstep(-0.85, 0.0, ray.y + ray.z);
    return (2.95 * box + 1.33 * exp(-rim * rim)) / (1.0 + 5.0 * r);
}

fn renderAt(coord: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(coord);
    var field: vec4f = fetchField(pixel, false);
    var h: f32 = field.r;
    var pigment: f32 = field.g;
    var coverage: f32 = field.b;
    var swatch: vec3f = mix(mix(vec3f(0.066667, 0.133333, 0.215686), vec3f(0.196078, 0.52549, 0.576471), pigment), vec3f(0.772549, 0.933333, 0.92549), coverage);
    var metal: f32 = mix(0.0, 0.0, coverage);
    var r: f32 = clamp(roughness + 0.16 * coverage + 0.18 * (0.5 - pigment) + 0.12 * (0.5 - h), 0.08, 0.98);
    if (outputMode == 1) { return vec4f(swatch, 1.0); }
    if (outputMode == 2) { return vec4f(vec3f(h), 1.0); }
    if (outputMode == 3) { return vec4f(vec3f(r), 1.0); }
    if (outputMode == 5) { return vec4f(vec3f(metal), 1.0); }

    // Only integral UV periods may share a finite-difference stencil across the image edge.
    var angle: f32 = rotation * PI / 180.0;
    var period: vec2f = vec2f(cos(angle), sin(angle)) / zoom;
    var repeatUV: bool = outputMode == 4 && length(period - round(period)) < 0.00001;
    var leftH: f32 = fetchField(pixel + vec2i(-1, 0), repeatUV).r;
    var rightH: f32 = fetchField(pixel + vec2i(1, 0), repeatUV).r;
    var upH: f32 = fetchField(pixel + vec2i(0, -1), repeatUV).r;
    var downH: f32 = fetchField(pixel + vec2i(0, 1), repeatUV).r;
    var density: vec2f = fullResolution;
    if (outputMode == 0) { density = vec2f(fullResolution.y); }
    var slope: vec2f = vec2f(leftH - rightH, upH - downH) * density * (0.01242 * zoom);
    if (!repeatUV) {
        if (coord.x < 1.0 || coord.x > fullResolution.x - 1.0) { slope.x *= 2.0; }
        if (coord.y < 1.0 || coord.y > fullResolution.y - 1.0) { slope.y *= 2.0; }
    }
    if (outputMode == 4) { return vec4f(normalize(vec3f(slope, 1.0)) * 0.5 + 0.5, 1.0); }

    var pos: vec2f = (coord - 0.5 * fullResolution) / fullResolution.y;
    var t: f32 = TAU * fract(time + phase) + 2.548;
    if (motion == 0.0) { t = TAU * fract(phase) + 2.548; }
    var sweep: f32 = motion * (2.0 * smoothstep(-0.9, 0.7, cos(t + 0.46 * sin(t))) - 1.0);
    var viewDir: vec3f = normalize(vec3f(-1.154700538 * pos, 1.0));
    var visibilityAtHorizon: f32 = 1.0;
    var focusOffset: f32 = 0.0;
    var plane: vec2f = pos;
    var offset: vec3f = -viewMatrix[3].xyz;
    var eye: vec3f = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    var localRay: vec3f = vec3f(2.0 * plane * viewTanHalfFov, -1.0);
    var ray: vec3f = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    var side: f32 = 2.0 * step(0.0, eye.z) - 1.0;
    var facing: f32 = -side * ray.z;
    var distanceToPlane: f32 = max(0.075, abs(eye.z)) / max(0.045, facing);
    plane = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    // Transform screen-space height differences into the plane's UV basis.
    var du: vec2f = dpdx(plane);
    var dv: vec2f = dpdy(plane);
    var det: f32 = du.x * dv.y - dv.x * du.y;
    var weight: f32 = sign(det) / max(1e-14, abs(det) * fullResolution.y);
    slope = weight * vec2f(dv.y * slope.x - du.y * slope.y, du.x * slope.y - dv.x * slope.x);
    pos = plane;
    viewDir = normalize(vec3f(-ray.xy, max(0.001, facing)));
    visibilityAtHorizon = smoothstep(0.045, 0.18, facing);
    focusOffset = 0.18 * (distanceToPlane - 5.0) / (1.0 + 0.25 * abs(distanceToPlane - 5.0));
    var normalV: vec3f = normalize(vec3f(slope, 1.0));
    var sourceDir: vec3f = normalize(vec3f(0.76 * sweep - 0.31 - pos.x, -0.41 - pos.y + 0.31 * motion * sin(2.0 * t), 0.74));
    var halfDir: vec3f = normalize(viewDir + sourceDir);
    var fibre: vec3f = vec3f(cos(field.a), sin(field.a), 0.0);
    var tangent: vec3f = normalize(fibre - normalV * dot(normalV, fibre));
    var across: vec3f = cross(normalV, tangent);
    var nv: f32 = max(0.03, dot(normalV, viewDir));
    var nl: f32 = max(0.0, dot(normalV, sourceDir));
    var nh: f32 = max(0.0, dot(normalV, halfDir));
    var vh: f32 = max(0.0, dot(viewDir, halfDir));
    var th: f32 = dot(tangent, halfDir);
    var bh: f32 = dot(across, halfDir);
    var grazing: f32 = pow(max(0.0, 1.0 - vh), 5.0);

    // Anisotropic GGX distribution and correlated Smith visibility.
    var aspect: f32 = sqrt(1.0 - 0.216);
    var ax: f32 = max(0.067, r * r * aspect);
    var ay: f32 = max(0.067, r * r / aspect);
    var denom: f32 = th * th / (ax * ax) + bh * bh / (ay * ay) + nh * nh;
    var distribution: f32 = 1.0 / max(0.0001, ax * ay * denom * denom);
    var stretch: vec3f = vec3f(ax, ay, 1.0);
    var lambdaV: f32 = length(stretch * vec3f(dot(tangent, viewDir), dot(across, viewDir), nv));
    var lambdaL: f32 = length(stretch * vec3f(dot(tangent, sourceDir), dot(across, sourceDir), nl));
    var visibility: f32 = 0.5 / max(0.03, nl * lambdaV + nv * lambdaL);
    var base: vec3f = pow(swatch, vec3f(2.2));
    var f0: vec3f = mix(vec3f(0.04), base, metal);
    var fresnel: vec3f = f0 + (vec3f(1.0) - f0) * grazing;
    var reflectedRay: vec3f = reflect(-viewDir, normalV);
    var sky: f32 = 0.5 + 0.5 * reflectedRay.y;
    var studio: vec3f = mix(vec3f(0.056, 0.042, 0.039), vec3f(0.77, 0.89, 1.1), sky * sky);
    studio += vec3f(panels(reflectedRay, t, r));
    var envF: vec3f = f0 + (max(f0, vec3f(1.0 - r)) - f0) * pow(max(0.0, 1.0 - nv), 5.0);
    var reflected: vec3f = fresnel * (0.41 * nl * distribution * visibility) + envF * studio;
    var under: vec3f = (vec3f(1.0) - fresnel) * base * (1.0 - metal) * (0.135 + 1.06 * nl);

    // Narrow-band film approximation over a broader pearl reflection.
    var thickness: f32 = 256.0 + 265.0 * pigment + 112.0 * coverage + 53.0 * h;
    var pathLength: f32 = 3.06 * thickness * sqrt(0.573 + 0.427 * vh * vh);
    var film: vec3f = 0.5 + 0.5 * cos(vec3f(TAU * pathLength) / vec3f(645.0, 530.0, 455.0));
    var lustre: vec3f = mix(vec3f(1.0), 0.13 + 1.62 * film, 0.92 * (1.0 - r));
    reflected *= lustre;
    under += 0.59 * base * lustre * (0.21 + nl);

    // The air interface is smoother than the grain below it.
    var glazed: vec3f = normalize(mix(vec3f(0.0, 0.0, 1.0), normalV, 0.68));
    var clearR: f32 = 0.032 + 0.44 * r * r;
    var clearNH: f32 = max(0.0, dot(glazed, halfDir));
    var coatSpec: f32 = clearR / (1.0 + (clearR * clearR - 1.0) * clearNH * clearNH);
    var coatF: f32 = 0.7 * (0.039 + 0.961 * grazing) * (1.0 - metal);
    reflected += vec3f(coatF * (0.125 * coatSpec * coatSpec * nl + panels(reflect(-viewDir, glazed), t, 0.47 * r)));
    under *= 1.0 - coatF;

    var through: f32 = max(0.0, dot(-normalV, sourceDir));
    under += 0.38 * exp(-(vec3f(1.0) - base) * (1.7 + 3.0 * h)) * (0.11 + through);

    var pit: f32 = max(0.0, (leftH + rightH + upH + downH) * 0.25 - h);
    var cavity: f32 = 1.0 / (1.0 + 5.0 * pit);
    var light: vec3f = cavity * ((0.14 + 1.23 * lighting) * under + (0.05 + 1.42 * lighting) * reflected);
    var color: vec3f = sqrt(1.40 * light / (vec3f(1.0) + 1.40 * light));
    if (nmExtendedColor) {
        var hot: vec3f = max(light - vec3f(1.0), vec3f(0.0));
        color += sqrt(vec3f(1.0) + hot * hot / (vec3f(1.0) + hot)) - vec3f(1.0);
    }
    var z: f32 = clamp(0.52 + focusOffset + 0.11 * pos.y - 0.22 * (h - 0.5), 0.0, 1.0);
    return vec4f(color * visibilityAtHorizon, z);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    return renderAt(position.xy);
}
