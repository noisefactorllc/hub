#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

// Kernel convolution pass
// Applies K(r) gaussian shell kernel to the density field

uniform sampler2D densityTex;  // Raw particle deposits
uniform vec2 resolution;

// Kernel parameters
uniform float muK;      // Kernel peak radius
uniform float sigmaK;   // Kernel width
uniform float searchRadius;  // Max radius to sample

out vec4 fragColor;

const float EPSILON = 0.0001;
const float PI = 3.14159265359;

// Gaussian shell kernel K(r) = exp(-((r - μ) / σ)²)
float kernel(float r, float mu, float sigma) {
    float x = (r - mu) / sigma;
    return exp(-x * x);
}

void main() {
    ivec2 size = textureSize(densityTex, 0);
    ivec2 center = ivec2(gl_FragCoord.xy);

    // Compute kernel weight for normalization
    // Integrate K(r) * r over [0, searchRadius]
    float wK = 0.0;
    int numSamples = 64;
    float dr = searchRadius / float(numSamples);
    for (int i = 0; i < numSamples; i++) {
        float r = (float(i) + 0.5) * dr;
        wK += kernel(r, muK, sigmaK) * r * dr;
    }
    wK = 1.0 / max(wK * 2.0 * PI, EPSILON);

    // The circular shell has the same weight at reflected offsets.
    // Walk each quadrant together, counting each axis only once.
    vec3 U = vec3(0.0);
    int radius = int(floor(searchRadius));
    ivec2 lo = center;
    ivec2 hi = center;
    for (int dy = 0; dy <= radius; dy++) {
        float y2 = float(dy * dy);
        int span = int(sqrt(max(0.0, searchRadius * searchRadius - y2)));
        lo.x = center.x;
        hi.x = center.x;
        vec3 axis = texelFetch(densityTex, lo, 0).rgb;
        if (dy > 0) { axis += texelFetch(densityTex, hi, 0).rgb; }
        U += axis * (kernel(float(dy), muK, sigmaK) * wK);
        for (int dx = 1; dx <= span; dx++) {
            lo.x = lo.x == 0 ? size.x - 1 : lo.x - 1;
            hi.x = hi.x + 1 == size.x ? 0 : hi.x + 1;
            vec3 density = texelFetch(densityTex, lo, 0).rgb + texelFetch(densityTex, ivec2(hi.x, lo.y), 0).rgb;
            if (dy > 0) {
                density += texelFetch(densityTex, ivec2(lo.x, hi.y), 0).rgb + texelFetch(densityTex, hi, 0).rgb;
            }
            float r = sqrt(float(dx * dx) + y2);
            U += density * (kernel(r, muK, sigmaK) * wK);
        }
        lo.y = lo.y == 0 ? size.y - 1 : lo.y - 1;
        hi.y = hi.y + 1 == size.y ? 0 : hi.y + 1;
    }

    // Keep narrow shell peaks finite in the half-float field.
    fragColor = vec4(clamp(U, -65504.0, 65504.0), 1.0);
}
