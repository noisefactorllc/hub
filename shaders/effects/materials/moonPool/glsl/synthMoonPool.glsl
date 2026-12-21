#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 fullResolution;
uniform int outputMode;
uniform float zoom;
uniform float rotation;
uniform float time;
uniform float phase;
uniform float motion;
uniform float lighting;
uniform float roughness;
uniform sampler2D fieldTex;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PI = 3.14159265359;
const bool nmExtendedColor = false;

vec4 fetchField(ivec2 q, bool repeatUV) {
    ivec2 size = textureSize(fieldTex, 0);
    if (!repeatUV) { return texelFetch(fieldTex, clamp(q, ivec2(0), size - 1), 0); }
    return texelFetch(fieldTex, (q + size) % size, 0);
}

float panels(vec3 ray, float t, float r) {
    float x = ray.x + ray.z * 0.21 + 0.16 * ray.y;
    float strip = (x + 0.22 - 0.52 * motion * sin(t)) / (0.064 + 0.51 * r);
    float rim = (ray.y - 0.48 + 0.16 * motion * cos(2.0 * t)) / (0.086 + 0.35 * r);
    float box = exp(-strip * strip) * smoothstep(-0.85, 0.0, ray.y + ray.z);
    return (2.95 * box + 1.33 * exp(-rim * rim)) / (1.0 + 5.0 * r);
}

vec4 renderAt(vec2 coord) {
    ivec2 pixel = ivec2(coord);
    vec4 field = fetchField(pixel, false);
    float h = field.r;
    float pigment = field.g;
    float coverage = field.b;
    vec3 swatch = mix(mix(vec3(0.066667, 0.133333, 0.215686), vec3(0.196078, 0.52549, 0.576471), pigment), vec3(0.772549, 0.933333, 0.92549), coverage);
    float metal = mix(0.0, 0.0, coverage);
    float r = clamp(roughness + 0.16 * coverage + 0.18 * (0.5 - pigment) + 0.12 * (0.5 - h), 0.08, 0.98);
    if (outputMode == 1) { return vec4(swatch, 1.0); }
    if (outputMode == 2) { return vec4(vec3(h), 1.0); }
    if (outputMode == 3) { return vec4(vec3(r), 1.0); }
    if (outputMode == 5) { return vec4(vec3(metal), 1.0); }

    // Only integral UV periods may share a finite-difference stencil across the image edge.
    float angle = rotation * PI / 180.0;
    vec2 period = vec2(cos(angle), sin(angle)) / zoom;
    bool repeatUV = outputMode == 4 && length(period - round(period)) < 0.00001;
    float leftH = fetchField(pixel + ivec2(-1, 0), repeatUV).r;
    float rightH = fetchField(pixel + ivec2(1, 0), repeatUV).r;
    float upH = fetchField(pixel + ivec2(0, -1), repeatUV).r;
    float downH = fetchField(pixel + ivec2(0, 1), repeatUV).r;
    vec2 density = fullResolution;
    if (outputMode == 0) { density = vec2(fullResolution.y); }
    vec2 slope = vec2(leftH - rightH, upH - downH) * density * (0.01242 * zoom);
    if (!repeatUV) {
        if (coord.x < 1.0 || coord.x > fullResolution.x - 1.0) { slope.x *= 2.0; }
        if (coord.y < 1.0 || coord.y > fullResolution.y - 1.0) { slope.y *= 2.0; }
    }
    if (outputMode == 4) { return vec4(normalize(vec3(slope, 1.0)) * 0.5 + 0.5, 1.0); }

    vec2 pos = (coord - 0.5 * fullResolution) / fullResolution.y;
    float t = TAU * fract(time + phase) + 2.548;
    if (motion == 0.0) { t = TAU * fract(phase) + 2.548; }
    float sweep = motion * (2.0 * smoothstep(-0.9, 0.7, cos(t + 0.46 * sin(t))) - 1.0);
    vec3 viewDir = normalize(vec3(-1.154700538 * pos, 1.0));
    float visibilityAtHorizon = 1.0;
    float focusOffset = 0.0;
    vec2 plane = pos;
    vec3 offset = -viewMatrix[3].xyz;
    vec3 eye = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 localRay = vec3(2.0 * plane * viewTanHalfFov, -1.0);
    vec3 ray = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    float side = 2.0 * step(0.0, eye.z) - 1.0;
    float facing = -side * ray.z;
    float distanceToPlane = max(0.075, abs(eye.z)) / max(0.045, facing);
    plane = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    // Transform screen-space height differences into the plane's UV basis.
    vec2 du = dFdx(plane);
    vec2 dv = dFdy(plane);
    float det = du.x * dv.y - dv.x * du.y;
    float weight = sign(det) / max(1e-14, abs(det) * fullResolution.y);
    slope = weight * vec2(dv.y * slope.x - du.y * slope.y, du.x * slope.y - dv.x * slope.x);
    pos = plane;
    viewDir = normalize(vec3(-ray.xy, max(0.001, facing)));
    visibilityAtHorizon = smoothstep(0.045, 0.18, facing);
    focusOffset = 0.18 * (distanceToPlane - 5.0) / (1.0 + 0.25 * abs(distanceToPlane - 5.0));
    vec3 normalV = normalize(vec3(slope, 1.0));
    vec3 sourceDir = normalize(vec3(0.76 * sweep - 0.31 - pos.x, -0.41 - pos.y + 0.31 * motion * sin(2.0 * t), 0.74));
    vec3 halfDir = normalize(viewDir + sourceDir);
    vec3 fibre = vec3(cos(field.a), sin(field.a), 0.0);
    vec3 tangent = normalize(fibre - normalV * dot(normalV, fibre));
    vec3 across = cross(normalV, tangent);
    float nv = max(0.03, dot(normalV, viewDir));
    float nl = max(0.0, dot(normalV, sourceDir));
    float nh = max(0.0, dot(normalV, halfDir));
    float vh = max(0.0, dot(viewDir, halfDir));
    float th = dot(tangent, halfDir);
    float bh = dot(across, halfDir);
    float grazing = pow(max(0.0, 1.0 - vh), 5.0);

    // Anisotropic GGX distribution and correlated Smith visibility.
    float aspect = sqrt(1.0 - 0.216);
    float ax = max(0.067, r * r * aspect);
    float ay = max(0.067, r * r / aspect);
    float denom = th * th / (ax * ax) + bh * bh / (ay * ay) + nh * nh;
    float distribution = 1.0 / max(0.0001, ax * ay * denom * denom);
    vec3 stretch = vec3(ax, ay, 1.0);
    float lambdaV = length(stretch * vec3(dot(tangent, viewDir), dot(across, viewDir), nv));
    float lambdaL = length(stretch * vec3(dot(tangent, sourceDir), dot(across, sourceDir), nl));
    float visibility = 0.5 / max(0.03, nl * lambdaV + nv * lambdaL);
    vec3 base = pow(swatch, vec3(2.2));
    vec3 f0 = mix(vec3(0.04), base, metal);
    vec3 fresnel = f0 + (vec3(1.0) - f0) * grazing;
    vec3 reflectedRay = reflect(-viewDir, normalV);
    float sky = 0.5 + 0.5 * reflectedRay.y;
    vec3 studio = mix(vec3(0.056, 0.042, 0.039), vec3(0.77, 0.89, 1.1), sky * sky);
    studio += vec3(panels(reflectedRay, t, r));
    vec3 envF = f0 + (max(f0, vec3(1.0 - r)) - f0) * pow(max(0.0, 1.0 - nv), 5.0);
    vec3 reflected = fresnel * (0.41 * nl * distribution * visibility) + envF * studio;
    vec3 under = (vec3(1.0) - fresnel) * base * (1.0 - metal) * (0.135 + 1.06 * nl);

    // Narrow-band film approximation over a broader pearl reflection.
    float thickness = 256.0 + 265.0 * pigment + 112.0 * coverage + 53.0 * h;
    float pathLength = 3.06 * thickness * sqrt(0.573 + 0.427 * vh * vh);
    vec3 film = 0.5 + 0.5 * cos(vec3(TAU * pathLength) / vec3(645.0, 530.0, 455.0));
    vec3 lustre = mix(vec3(1.0), 0.13 + 1.62 * film, 0.92 * (1.0 - r));
    reflected *= lustre;
    under += 0.59 * base * lustre * (0.21 + nl);

    // The air interface is smoother than the grain below it.
    vec3 glazed = normalize(mix(vec3(0.0, 0.0, 1.0), normalV, 0.68));
    float clearR = 0.032 + 0.44 * r * r;
    float clearNH = max(0.0, dot(glazed, halfDir));
    float coatSpec = clearR / (1.0 + (clearR * clearR - 1.0) * clearNH * clearNH);
    float coatF = 0.7 * (0.039 + 0.961 * grazing) * (1.0 - metal);
    reflected += vec3(coatF * (0.125 * coatSpec * coatSpec * nl + panels(reflect(-viewDir, glazed), t, 0.47 * r)));
    under *= 1.0 - coatF;

    float through = max(0.0, dot(-normalV, sourceDir));
    under += 0.38 * exp(-(vec3(1.0) - base) * (1.7 + 3.0 * h)) * (0.11 + through);

    float pit = max(0.0, (leftH + rightH + upH + downH) * 0.25 - h);
    float cavity = 1.0 / (1.0 + 5.0 * pit);
    vec3 light = cavity * ((0.14 + 1.23 * lighting) * under + (0.05 + 1.42 * lighting) * reflected);
    vec3 color = sqrt(1.40 * light / (vec3(1.0) + 1.40 * light));
    if (nmExtendedColor) {
        vec3 hot = max(light - vec3(1.0), vec3(0.0));
        color += sqrt(vec3(1.0) + hot * hot / (vec3(1.0) + hot)) - vec3(1.0);
    }
    float z = clamp(0.52 + focusOffset + 0.11 * pos.y - 0.22 * (h - 0.5), 0.0, 1.0);
    return vec4(color * visibilityAtHorizon, z);
}

void main() {
    fragColor = renderAt(gl_FragCoord.xy);
}
