/*
 * Grade - LUT Pass
 * Apply 3D color lookup table for film looks
 * Includes procedural preset LUTs
 */

#ifdef GL_ES
precision highp float;
#endif

const bool nmExtendedColor = false;

uniform vec2 tileOffset;
uniform vec2 fullResolution;
uniform sampler2D inputTex;
uniform int preset;      // 0=none, 1=tealOrange, 2=warmFilm, 3=coolShadows, 4=bleachBypass, 5=crossProcess
uniform float alpha; // 0-1 blend with original

out vec4 fragColor;

// sRGB to linear
vec3 srgbToLinear(vec3 srgb) {
    vec3 linear;
    for (int i = 0; i < 3; i++) {
        if (nmExtendedColor && srgb[i] < -0.04045) {
            linear[i] = -pow((0.055 - srgb[i]) / 1.055, 2.4);
        } else if (srgb[i] <= 0.04045) {
            linear[i] = srgb[i] / 12.92;
        } else {
            linear[i] = pow((srgb[i] + 0.055) / 1.055, 2.4);
        }
    }
    return linear;
}

// Linear to sRGB
vec3 linearToSrgb(vec3 linear) {
    vec3 srgb;
    for (int i = 0; i < 3; i++) {
        if (nmExtendedColor && linear[i] < -0.0031308) {
            srgb[i] = 0.055 - 1.055 * pow(-linear[i], 1.0 / 2.4);
        } else if (linear[i] <= 0.0031308) {
            srgb[i] = linear[i] * 12.92;
        } else {
            srgb[i] = 1.055 * pow(linear[i], 1.0 / 2.4) - 0.055;
        }
    }
    return srgb;
}

// RGB to HSL
vec3 rgbToHsl(vec3 rgb) {
    float maxC = max(max(rgb.r, rgb.g), rgb.b);
    float minC = min(min(rgb.r, rgb.g), rgb.b);
    float delta = maxC - minC;
    float l = (maxC + minC) * 0.5;
    float h = 0.0, s = 0.0;
    if (delta > 0.001) {
        s = (l > 0.5) ? delta / (2.0 - maxC - minC) : delta / (maxC + minC);
        if (maxC == rgb.r) h = (rgb.g - rgb.b) / delta + (rgb.g < rgb.b ? 6.0 : 0.0);
        else if (maxC == rgb.g) h = (rgb.b - rgb.r) / delta + 2.0;
        else h = (rgb.r - rgb.g) / delta + 4.0;
        h /= 6.0;
    }
    return vec3(h, s, l);
}

// HSL to RGB
float hue2rgb(float p, float q, float t) {
    if (t < 0.0) t += 1.0;
    if (t > 1.0) t -= 1.0;
    if (t < 1.0/6.0) return p + (q - p) * 6.0 * t;
    if (t < 1.0/2.0) return q;
    if (t < 2.0/3.0) return p + (q - p) * (2.0/3.0 - t) * 6.0;
    return p;
}

vec3 hslToRgb(vec3 hsl) {
    if (hsl.y == 0.0) return vec3(hsl.z);
    float q = hsl.z < 0.5 ? hsl.z * (1.0 + hsl.y) : hsl.z + hsl.y - hsl.z * hsl.y;
    float p = 2.0 * hsl.z - q;
    return vec3(
        hue2rgb(p, q, hsl.x + 1.0/3.0),
        hue2rgb(p, q, hsl.x),
        hue2rgb(p, q, hsl.x - 1.0/3.0)
    );
}

// Luminance
float luma(vec3 rgb) {
    return dot(rgb, vec3(0.2126, 0.7152, 0.0722));
}

// Monotone 5-knot cubic Hermite tone curve at x = 0, 0.25, 0.5, 0.75, 1
float evalCurve5(float x, float y0, float y1, float y2, float y3, float y4) {
    float d0 = y1 - y0;
    float d1 = y2 - y1;
    float d2 = y3 - y2;
    float d3 = y4 - y3;

    float m0 = d0;
    float m1 = (d0 * d1 > 0.0) ? (2.0 * d0 * d1) / (d0 + d1) : 0.0;
    float m2 = (d1 * d2 > 0.0) ? (2.0 * d1 * d2) / (d1 + d2) : 0.0;
    float m3 = (d2 * d3 > 0.0) ? (2.0 * d2 * d3) / (d2 + d3) : 0.0;
    float m4 = d3;

    float u = clamp(x, 0.0, 1.0) * 4.0;
    float a;
    float b;
    float ma;
    float mb;
    float t;
    if (u < 1.0) {
        a = y0; b = y1; ma = m0; mb = m1; t = u;
    } else if (u < 2.0) {
        a = y1; b = y2; ma = m1; mb = m2; t = u - 1.0;
    } else if (u < 3.0) {
        a = y2; b = y3; ma = m2; mb = m3; t = u - 2.0;
    } else {
        a = y3; b = y4; ma = m3; mb = m4; t = clamp(u - 3.0, 0.0, 1.0);
    }
    float t2 = t * t;
    float t3 = t2 * t;
    float h00 = 2.0 * t3 - 3.0 * t2 + 1.0;
    float h10 = t3 - 2.0 * t2 + t;
    float h01 = -2.0 * t3 + 3.0 * t2;
    float h11 = t3 - t2;
    return clamp(h00 * a + h10 * ma + h01 * b + h11 * mb, 0.0, 1.0);
}

vec3 evalCurve5Vec(vec3 p, float y0, float y1, float y2, float y3, float y4) {
    return vec3(
        evalCurve5(p.r, y0, y1, y2, y3, y4),
        evalCurve5(p.g, y0, y1, y2, y3, y4),
        evalCurve5(p.b, y0, y1, y2, y3, y4)
    );
}

float hueDist(float h1, float h2) {
    float d = abs(h1 - h2);
    return min(d, 1.0 - d);
}

// --- PROCEDURAL LUT PRESETS ---

// Teal & Orange - Hollywood blockbuster look
vec3 lutTealOrange(vec3 rgb) {
    float l = luma(rgb);
    
    // Push shadows toward teal, highlights toward orange
    vec3 teal = vec3(0.0, 0.5, 0.6);
    vec3 orange = vec3(1.0, 0.6, 0.3);
    
    // Blend based on luminance
    vec3 graded = mix(teal, orange, l);
    
    // Preserve original saturation somewhat
    vec3 hsl = rgbToHsl(rgb);
    vec3 gradedHsl = rgbToHsl(graded);
    gradedHsl.y = mix(gradedHsl.y, hsl.y, 0.5);
    
    return hslToRgb(gradedHsl);
}

// Warm Film - Kodak Portra-like warmth
vec3 lutWarmFilm(vec3 rgb) {
    // Lift shadows slightly
    rgb = rgb * 0.95 + 0.05;
    
    // Warm midtones
    rgb.r = pow(rgb.r, 0.95);
    rgb.b = pow(rgb.b, 1.05);
    
    // Reduce green in shadows
    float l = luma(rgb);
    rgb.g = mix(rgb.g * 0.95, rgb.g, l);
    
    // Slight S-curve
    rgb = rgb * rgb * (3.0 - 2.0 * rgb);
    
    return rgb;
}

// Cool Shadows - Moonlight/twilight look
vec3 lutCoolShadows(vec3 rgb) {
    float l = luma(rgb);
    
    // Cool shadows, neutral highlights
    vec3 coolBlue = vec3(0.4, 0.5, 0.7);
    
    // Only affect shadows
    float shadowMask = 1.0 - smoothstep(0.0, 0.5, l);
    rgb = mix(rgb, coolBlue * l * 2.0, shadowMask * 0.4);
    
    return rgb;
}

// Bleach Bypass - Desaturated high contrast
vec3 lutBleachBypass(vec3 rgb) {
    float l = luma(rgb);
    
    // Desaturate
    vec3 desat = vec3(l);
    rgb = mix(rgb, desat, 0.5);
    
    // Increase contrast
    rgb = (rgb - 0.5) * 1.3 + 0.5;
    
    // Slight warm tint
    rgb.r *= 1.02;
    rgb.b *= 0.98;
    
    return clamp(rgb, 0.0, 1.0);
}

// Cross Process - Vintage film cross-processing
vec3 lutCrossProcess(vec3 rgb) {
    // Shift color channels
    rgb.r = pow(rgb.r, 0.9);
    rgb.g = pow(rgb.g, 1.0);
    rgb.b = pow(rgb.b, 1.2);
    
    // Add cyan to shadows, yellow to highlights
    float l = luma(rgb);
    rgb.r += (1.0 - l) * -0.1 + l * 0.1;
    rgb.g += (1.0 - l) * 0.05;
    rgb.b += (1.0 - l) * 0.1 + l * -0.15;
    
    // Boost saturation
    vec3 hsl = rgbToHsl(rgb);
    hsl.y *= 1.2;
    rgb = hslToRgb(hsl);
    
    return clamp(rgb, 0.0, 1.0);
}

// Cinematic - Film emulation with lifted blacks
vec3 lutCinematic(vec3 rgb) {
    float l = luma(rgb);
    
    // Lift blacks
    rgb = rgb * 0.9 + 0.03;
    
    // Slight teal in shadows, warm highlights
    vec3 shadowTint = vec3(0.95, 1.0, 1.05);
    vec3 highlightTint = vec3(1.05, 1.0, 0.95);
    rgb *= mix(shadowTint, highlightTint, l);
    
    // Soft contrast curve
    rgb = pow(rgb, vec3(1.1));
    
    return clamp(rgb, 0.0, 1.0);
}

// Day for Night - Simulate night from day footage
vec3 lutDayForNight(vec3 rgb) {
    float l = luma(rgb);
    
    // Strong blue push
    rgb.r *= 0.5;
    rgb.g *= 0.6;
    rgb.b *= 1.0;
    
    // Darken overall
    rgb *= 0.4;
    
    // Slight desaturation
    rgb = mix(vec3(luma(rgb)), rgb, 0.7);
    
    return rgb;
}

// Vintage - Faded retro look
vec3 lutVintage(vec3 rgb) {
    // Fade blacks
    rgb = rgb * 0.85 + 0.08;
    
    // Warm overall tone
    rgb.r = pow(rgb.r, 0.95);
    rgb.b = pow(rgb.b, 1.1);
    
    // Reduce saturation
    vec3 hsl = rgbToHsl(rgb);
    hsl.y *= 0.7;
    rgb = hslToRgb(hsl);
    
    // Slight vignette-like falloff in saturation
    return clamp(rgb, 0.0, 1.0);
}

// Noir - High contrast black and white with hints of color
vec3 lutNoir(vec3 rgb) {
    float l = luma(rgb);
    
    // Strong contrast
    l = (l - 0.5) * 1.5 + 0.5;
    l = clamp(l, 0.0, 1.0);
    
    // Almost monochrome with slight blue tint in shadows
    vec3 blue = vec3(0.9, 0.95, 1.0);
    vec3 mono = vec3(l) * mix(blue, vec3(1.0), l);
    
    return clamp(mono, 0.0, 1.0);
}

// Sepia - Classic aged photograph
vec3 lutSepia(vec3 rgb) {
    float l = luma(rgb);
    
    // Sepia tone
    vec3 sepia = vec3(1.0, 0.89, 0.71);
    vec3 result = l * sepia;
    
    // Lift blacks slightly
    result = result * 0.9 + 0.05;
    
    return clamp(result, 0.0, 1.0);
}

// Infrared - False color infrared look
vec3 lutInfrared(vec3 rgb) {
    float l = luma(rgb);
    
    // Simulate infrared: reds become bright, greens become dark
    vec3 result;
    result.r = pow(l, 0.7);
    result.g = rgb.g * 0.3;
    result.b = 1.0 - l;
    
    // Boost foliage simulation (greens become bright red)
    float foliage = smoothstep(0.2, 0.6, rgb.g) * (1.0 - abs(rgb.r - rgb.b));
    result.r = mix(result.r, 1.0, foliage * 0.7);
    
    return clamp(result, 0.0, 1.0);
}

// Technicolor - Saturated three-strip film look
vec3 lutTechnicolor(vec3 rgb) {
    // Emulate three-strip Technicolor process
    rgb.r = pow(rgb.r, 0.85) * 1.1;
    rgb.g = pow(rgb.g, 1.0) * 0.95;
    rgb.b = pow(rgb.b, 0.9) * 1.05;
    
    // Boost saturation
    vec3 hsl = rgbToHsl(rgb);
    hsl.y = min(hsl.y * 1.4, 1.0);
    rgb = hslToRgb(hsl);
    
    // Increase contrast
    rgb = (rgb - 0.5) * 1.15 + 0.5;
    
    return clamp(rgb, 0.0, 1.0);
}

// Neon - Cyberpunk/synthwave colors
vec3 lutNeon(vec3 rgb) {
    // Shift hue and boost saturation
    vec3 hsl = rgbToHsl(rgb);
    hsl.x = mod(hsl.x + 0.05, 1.0);
    hsl.y = min(hsl.y * 1.8, 1.0);
    rgb = hslToRgb(hsl);
    
    // High contrast
    rgb = (rgb - 0.5) * 1.4 + 0.5;
    
    // Push toward magenta/cyan
    rgb.r = pow(max(rgb.r, 0.0), 0.9);
    rgb.b = pow(max(rgb.b, 0.0), 0.85);
    
    return clamp(rgb, 0.0, 1.0);
}

// Matrix - Green digital rain aesthetic
vec3 lutMatrix(vec3 rgb) {
    float l = luma(rgb);
    
    // Boost luminance
    float boosted = pow(l, 0.8);
    
    // Map to green primarily
    vec3 result = vec3(boosted * 0.2, boosted, boosted * 0.15);
    
    // Add slight glow
    result += vec3(0.0, 0.02, 0.0);
    
    return clamp(result, 0.0, 1.0);
}

// Underwater - Aquatic blue-green color shift
vec3 lutUnderwater(vec3 rgb) {
    // Reduce reds (absorbed by water)
    rgb.r *= 0.5;
    
    // Shift toward blue-green
    rgb.g = pow(rgb.g, 0.9) * 0.9;
    rgb.b = pow(rgb.b, 0.85) * 1.1;
    
    // Add depth haze
    float depth = 1.0 - luma(rgb) * 0.3;
    rgb = mix(rgb, rgb * vec3(0.4, 0.7, 1.0), 0.3 * depth);
    
    return clamp(rgb, 0.0, 1.0);
}

// Sunset - Warm golden hour tones
vec3 lutSunset(vec3 rgb) {
    float l = luma(rgb);
    
    // Golden warmth
    float warmth = smoothstep(0.3, 0.7, l);
    vec3 sunset = mix(vec3(1.0, 0.3, 0.5), vec3(1.0, 0.8, 0.4), warmth);
    rgb = mix(rgb * sunset, rgb, 0.4);
    
    // Boost reds
    rgb.r = pow(rgb.r, 0.9);
    
    return clamp(rgb, 0.0, 1.0);
}

// Monochrome - Pure black and white with enhanced contrast
vec3 lutMonochrome(vec3 rgb) {
    float l = luma(rgb);
    
    // Enhanced contrast
    l = (l - 0.5) * 1.2 + 0.5;
    
    return clamp(vec3(l), 0.0, 1.0);
}

// Psychedelic - Extreme color rotation and saturation
vec3 lutPsychedelic(vec3 rgb) {
    vec3 hsl = rgbToHsl(rgb);
    
    // Rotate hue based on luminance
    hsl.x = mod(hsl.x * 3.0 + hsl.z * 0.5, 1.0);
    
    // Extreme saturation
    hsl.y = min(hsl.y * 2.0, 1.0);
    
    // Boost contrast
    hsl.z = (hsl.z - 0.5) * 1.3 + 0.5;
    
    rgb = hslToRgb(hsl);
    
    return clamp(rgb, 0.0, 1.0);
}

// Hard Light - Extreme contrast for metallic/shiny appearance
vec3 lutHardLight(vec3 rgb) {
    float l = luma(rgb);
    
    // Hard light blend mode simulation
    vec3 result;
    for (int i = 0; i < 3; i++) {
        if (rgb[i] < 0.5) {
            result[i] = 2.0 * rgb[i] * l;
        } else {
            result[i] = 1.0 - 2.0 * (1.0 - rgb[i]) * (1.0 - l);
        }
    }
    
    // Boost overall contrast
    result = (result - 0.5) * 1.4 + 0.5;
    
    // Add slight cool metallic tint to highlights
    float highlightMask = smoothstep(0.5, 1.0, l);
    result.b += highlightMask * 0.05;
    
    return clamp(result, 0.0, 1.0);
}

// Posterize - Quantize luminance for banded noise effect
vec3 lutPosterize(vec3 rgb) {
    float l = luma(rgb);
    
    // Quantize to discrete levels
    float levels = 6.0;
    float quantized = floor(l * levels + 0.5) / levels;
    
    // Map to a color ramp for visual interest
    vec3 ramp;
    if (quantized < 0.2) {
        ramp = vec3(0.1, 0.05, 0.15);  // Deep purple-black
    } else if (quantized < 0.4) {
        ramp = vec3(0.3, 0.2, 0.4);    // Dark purple
    } else if (quantized < 0.6) {
        ramp = vec3(0.5, 0.4, 0.6);    // Medium purple
    } else if (quantized < 0.8) {
        ramp = vec3(0.8, 0.6, 0.5);    // Warm highlight
    } else {
        ramp = vec3(1.0, 0.9, 0.8);    // Bright cream
    }
    
    // Blend with original color for some hue preservation
    vec3 hsl = rgbToHsl(rgb);
    vec3 rampHsl = rgbToHsl(ramp);
    rampHsl.x = mix(rampHsl.x, hsl.x, 0.3);
    
    return hslToRgb(rampHsl);
}

// Solarize - Partial inversion creates wild band separation
vec3 lutSolarize(vec3 rgb) {
    float l = luma(rgb);
    
    // Invert values above threshold, creating bands
    float threshold = 0.5;
    vec3 result;
    for (int i = 0; i < 3; i++) {
        if (rgb[i] > threshold) {
            result[i] = 2.0 * (1.0 - rgb[i]);
        } else {
            result[i] = 2.0 * rgb[i];
        }
    }
    
    // Boost saturation for more dramatic effect
    vec3 hsl = rgbToHsl(result);
    hsl.y = min(hsl.y * 1.5, 1.0);
    result = hslToRgb(hsl);
    
    // Add slight contrast
    result = (result - 0.5) * 1.1 + 0.5;
    
    return clamp(result, 0.0, 1.0);
}

// Film Print - Theatrical print stock with dye cross-talk, subtractive density, cyan/gold split
vec3 lutFilmPrint(vec3 rgb) {
    vec3 c = clamp(rgb, vec3(0.0), vec3(1.0));
    vec3 mixed = vec3(
        dot(c, vec3(0.92, 0.06, 0.02)),
        dot(c, vec3(0.04, 0.91, 0.05)),
        dot(c, vec3(0.02, 0.06, 0.92))
    );
    float maxC = max(max(mixed.r, mixed.g), mixed.b);
    float minC = min(min(mixed.r, mixed.g), mixed.b);
    mixed *= 1.0 - 0.16 * (maxC - minC);

    vec3 p = linearToSrgb(clamp(mixed, vec3(0.0), vec3(1.0)));
    p.r = evalCurve5(p.r, 0.00, 0.17, 0.51, 0.80, 0.98);
    p.g = evalCurve5(p.g, 0.01, 0.19, 0.49, 0.78, 0.97);
    p.b = evalCurve5(p.b, 0.03, 0.22, 0.47, 0.75, 0.96);

    float l = luma(p);
    float shadowMask = 1.0 - smoothstep(0.0, 0.45, l);
    float midMask = smoothstep(0.15, 0.55, l) * (1.0 - smoothstep(0.55, 0.95, l));
    p += shadowMask * vec3(-0.025, 0.012, 0.032) + midMask * vec3(0.030, 0.010, -0.028);
    return srgbToLinear(clamp(p, vec3(0.0), vec3(1.0)));
}

// Tungsten Night - Cool cyan shadows with warm red-amber highlight flare
vec3 lutTungstenNight(vec3 rgb) {
    vec3 c = clamp(rgb, vec3(0.0), vec3(1.0));
    float lLin = luma(c);
    c *= vec3(0.84, 0.97, 1.18);
    float hiGlow = smoothstep(0.48, 1.0, lLin);
    c += vec3(0.24, 0.06, -0.04) * hiGlow * hiGlow;

    vec3 p = linearToSrgb(clamp(c, vec3(0.0), vec3(1.0)));
    p.r = evalCurve5(p.r, 0.00, 0.16, 0.48, 0.82, 1.00);
    p.g = evalCurve5(p.g, 0.03, 0.23, 0.52, 0.79, 0.96);
    p.b = evalCurve5(p.b, 0.06, 0.28, 0.55, 0.80, 0.95);

    vec3 hsl = rgbToHsl(clamp(p, vec3(0.0), vec3(1.0)));
    hsl.y = clamp(hsl.y * 1.12, 0.0, 1.0);
    p = hslToRgb(hsl);
    return srgbToLinear(clamp(p, vec3(0.0), vec3(1.0)));
}

// Slide Chrome - High-chroma reversal slide film with deep blacks and rich primaries
vec3 lutSlideChrome(vec3 rgb) {
    vec3 c = clamp(rgb, vec3(0.0), vec3(1.0));
    vec3 mixed = vec3(
        dot(c, vec3(1.08, -0.04, -0.04)),
        dot(c, vec3(-0.03, 1.05, -0.02)),
        dot(c, vec3(-0.03, -0.03, 1.06))
    );
    vec3 p = linearToSrgb(clamp(mixed, vec3(0.0), vec3(1.0)));
    vec3 hsl = rgbToHsl(p);
    float greenBand = 1.0 - smoothstep(0.04, 0.14, hueDist(hsl.x, 0.32));
    float yellowBand = 1.0 - smoothstep(0.03, 0.10, hueDist(hsl.x, 0.15));
    float blueBand = 1.0 - smoothstep(0.04, 0.14, hueDist(hsl.x, 0.60));
    hsl.x = fract(hsl.x + greenBand * 0.035 - yellowBand * 0.025 + blueBand * 0.020);
    hsl.y = clamp(hsl.y * 1.32 + hsl.y * (1.0 - hsl.y) * 0.25, 0.0, 1.0);
    p = hslToRgb(hsl);

    p.r = evalCurve5(p.r, 0.00, 0.17, 0.52, 0.82, 1.00);
    p.g = evalCurve5(p.g, 0.00, 0.16, 0.50, 0.80, 0.99);
    p.b = evalCurve5(p.b, 0.00, 0.18, 0.50, 0.79, 0.98);
    return srgbToLinear(clamp(p, vec3(0.0), vec3(1.0)));
}

// Cyanotype - Iron-salt Prussian blue contact print with warm cotton-paper highlights
vec3 lutCyanotype(vec3 rgb) {
    vec3 c = clamp(rgb, vec3(0.0), vec3(1.0));
    float uv = clamp(dot(c, vec3(0.14, 0.44, 0.42)), 0.0, 1.0);
    float t = linearToSrgb(vec3(uv)).x;
    t = evalCurve5(t, 0.00, 0.20, 0.52, 0.82, 1.00);

    vec3 c0 = vec3(0.03, 0.09, 0.20);
    vec3 c1 = vec3(0.07, 0.24, 0.46);
    vec3 c2 = vec3(0.24, 0.51, 0.71);
    vec3 c3 = vec3(0.68, 0.82, 0.88);
    vec3 c4 = vec3(0.95, 0.93, 0.88);

    vec3 col;
    if (t < 0.28) {
        col = mix(c0, c1, t / 0.28);
    } else if (t < 0.58) {
        col = mix(c1, c2, (t - 0.28) / 0.30);
    } else if (t < 0.84) {
        col = mix(c2, c3, (t - 0.58) / 0.26);
    } else {
        col = mix(c3, c4, (t - 0.84) / 0.16);
    }
    return srgbToLinear(clamp(col, vec3(0.0), vec3(1.0)));
}

// Orthochromatic - Red-blind monochrome silver emulsion with crisp selenium toning
vec3 lutOrthochromatic(vec3 rgb) {
    vec3 c = clamp(rgb, vec3(0.0), vec3(1.0));
    float ortho = clamp(dot(c, vec3(0.06, 0.56, 0.38)), 0.0, 1.0);
    float t = linearToSrgb(vec3(ortho)).x;
    t = evalCurve5(t, 0.00, 0.15, 0.48, 0.83, 1.00);
    vec3 col = mix(vec3(0.94, 0.95, 0.99), vec3(1.01, 1.00, 0.97), t) * t;
    return srgbToLinear(clamp(col, vec3(0.0), vec3(1.0)));
}

// S-Curve - Master perceptual tonal S-curve with natural chroma balance
vec3 lutSCurve(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    vec3 ch = evalCurve5Vec(p, 0.00, 0.16, 0.50, 0.84, 1.00);
    float l = luma(p);
    float l2 = evalCurve5(l, 0.00, 0.16, 0.50, 0.84, 1.00);
    vec3 lumPres = clamp(p * (l2 / max(l, 0.001)), vec3(0.0), vec3(1.0));
    vec3 outP = mix(ch, lumPres, 0.55);
    return srgbToLinear(clamp(outP, vec3(0.0), vec3(1.0)));
}

// Matte Fade - Neutral lifted-black matte curve with soft highlight ceiling
vec3 lutMatteFade(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    p = evalCurve5Vec(p, 0.12, 0.27, 0.51, 0.76, 0.93);
    float l = luma(p);
    float satKeep = mix(0.76, 0.94, smoothstep(0.12, 0.45, l));
    p = mix(vec3(l), p, satKeep);
    return srgbToLinear(clamp(p, vec3(0.0), vec3(1.0)));
}

// High Key - Bright editorial levels with airy pastel highlight rolloff
vec3 lutHighKey(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    p = evalCurve5Vec(p, 0.08, 0.42, 0.69, 0.88, 1.00);
    float l = luma(p);
    float satKeep = mix(0.84, 0.68, smoothstep(0.55, 1.0, l));
    p = mix(vec3(l), p, satKeep) * vec3(1.01, 1.00, 0.99);
    return srgbToLinear(clamp(p, vec3(0.0), vec3(1.0)));
}

// Low Key - Chiaroscuro dark levels with gleaming specular preservation
vec3 lutLowKey(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    vec3 ch = evalCurve5Vec(p, 0.00, 0.09, 0.30, 0.66, 0.98);
    float l = luma(p);
    float l2 = evalCurve5(l, 0.00, 0.09, 0.30, 0.66, 0.98);
    vec3 lumPres = clamp(p * (l2 / max(l, 0.001)), vec3(0.0), vec3(1.0));
    vec3 outP = mix(ch, lumPres, 0.50);
    float lOut = luma(outP);
    outP = mix(vec3(lOut), outP, 1.06);
    return srgbToLinear(clamp(outP, vec3(0.0), vec3(1.0)));
}

// RGB Split Curve - Independent opposing channel curves (rose shadows, ice-cyan highlights)
vec3 lutRgbSplitCurve(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    p.r = evalCurve5(p.r, 0.13, 0.32, 0.51, 0.72, 0.90);
    p.g = evalCurve5(p.g, 0.01, 0.21, 0.50, 0.79, 0.98);
    p.b = evalCurve5(p.b, 0.04, 0.18, 0.49, 0.83, 1.00);
    return srgbToLinear(clamp(p, vec3(0.0), vec3(1.0)));
}

// Filmic Neutral - Subtle AgX-inspired primary inset and smooth highlight desaturation
vec3 lutFilmicNeutral(vec3 rgb) {
    vec3 c = clamp(rgb, vec3(0.0), vec3(1.0));
    vec3 inset = vec3(
        dot(c, vec3(0.86, 0.10, 0.04)),
        dot(c, vec3(0.05, 0.89, 0.06)),
        dot(c, vec3(0.03, 0.07, 0.90))
    );
    vec3 p = linearToSrgb(clamp(inset, vec3(0.0), vec3(1.0)));
    p = evalCurve5Vec(p, 0.01, 0.22, 0.51, 0.79, 0.98);
    float l = luma(p);
    float hi = smoothstep(0.60, 1.0, l);
    p = mix(p, vec3(l), hi * 0.32);
    float midRest = (1.0 - hi) * 0.10;
    p = mix(vec3(l), p, 1.0 + midRest);
    return srgbToLinear(clamp(p, vec3(0.0), vec3(1.0)));
}

// Warm Mist - Whisper-subtle golden-ivory haze and gentle contrast softening
vec3 lutWarmMist(vec3 rgb) {
    vec3 c = clamp(rgb, vec3(0.0), vec3(1.0)) * vec3(1.045, 1.005, 0.945);
    vec3 p = linearToSrgb(clamp(c, vec3(0.0), vec3(1.0)));
    p.r = evalCurve5(p.r, 0.040, 0.275, 0.530, 0.780, 0.975);
    p.g = evalCurve5(p.g, 0.032, 0.265, 0.515, 0.768, 0.962);
    p.b = evalCurve5(p.b, 0.026, 0.245, 0.488, 0.735, 0.935);
    float l = luma(p);
    p = mix(vec3(l), p, 0.92);
    return srgbToLinear(clamp(p, vec3(0.0), vec3(1.0)));
}

// Nordic Cool - Restrained Scandinavian slate-silver editorial finish
vec3 lutNordicCool(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    vec3 hsl = rgbToHsl(p);
    float warmBand = 1.0 - smoothstep(0.06, 0.18, hueDist(hsl.x, 0.10));
    hsl.y *= mix(0.92, 0.70, warmBand);
    p = hslToRgb(hsl);
    p.r = evalCurve5(p.r, 0.015, 0.215, 0.485, 0.765, 0.975);
    p.g = evalCurve5(p.g, 0.022, 0.230, 0.500, 0.775, 0.985);
    p.b = evalCurve5(p.b, 0.035, 0.255, 0.525, 0.790, 0.995);
    return srgbToLinear(clamp(p, vec3(0.0), vec3(1.0)));
}

// Aerochrome - False-color infrared emulsion turning foliage crimson-magenta while anchoring warm/blue tones
vec3 lutAerochrome(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    float foliage = smoothstep(0.02, 0.24, p.g - p.b * 0.90) * smoothstep(-0.08, 0.14, p.g - p.r * 0.78);
    float chroma = max(max(p.r, p.g), p.b) - min(min(p.r, p.g), p.b);
    foliage *= smoothstep(0.04, 0.18, chroma);

    vec3 irCrimson = vec3(
        clamp(p.g * 1.15 + p.r * 0.18, 0.0, 1.0),
        clamp(p.b * 0.26 + p.r * 0.14, 0.0, 1.0),
        clamp(p.g * 0.56 + p.b * 0.54, 0.0, 1.0)
    );
    vec3 shifted = mix(p, irCrimson, foliage * 0.92);

    // Deepen cool blues/cyans toward moody sapphire-indigo while keeping warm reds/golds amber
    float blueExcess = smoothstep(0.04, 0.30, p.b - p.r) * (1.0 - foliage);
    shifted = mix(shifted, vec3(shifted.r * 0.72, shifted.g * 0.92, clamp(shifted.b * 1.12, 0.0, 1.0)), blueExcess * 0.55);

    shifted.r = evalCurve5(shifted.r, 0.02, 0.22, 0.53, 0.84, 0.99);
    shifted.g = evalCurve5(shifted.g, 0.00, 0.17, 0.46, 0.78, 0.97);
    shifted.b = evalCurve5(shifted.b, 0.04, 0.24, 0.52, 0.80, 0.97);
    return srgbToLinear(clamp(shifted, vec3(0.0), vec3(1.0)));
}

// Thermal - Ironbow thermographic false-color ramp from void indigo to white-hot
vec3 lutThermal(vec3 rgb) {
    vec3 c = clamp(rgb, vec3(0.0), vec3(1.0));
    vec3 p = linearToSrgb(c);
    float t = clamp(luma(p) + 0.06 * (p.r - p.b), 0.0, 1.0);

    vec3 c0 = vec3(0.02, 0.01, 0.09);
    vec3 c1 = vec3(0.24, 0.04, 0.45);
    vec3 c2 = vec3(0.64, 0.11, 0.44);
    vec3 c3 = vec3(0.92, 0.34, 0.10);
    vec3 c4 = vec3(0.99, 0.82, 0.18);
    vec3 c5 = vec3(1.00, 0.99, 0.94);

    vec3 col;
    if (t < 0.20) {
        col = mix(c0, c1, t / 0.20);
    } else if (t < 0.42) {
        col = mix(c1, c2, (t - 0.20) / 0.22);
    } else if (t < 0.64) {
        col = mix(c2, c3, (t - 0.42) / 0.22);
    } else if (t < 0.85) {
        col = mix(c3, c4, (t - 0.64) / 0.21);
    } else {
        col = mix(c4, c5, (t - 0.85) / 0.15);
    }
    return srgbToLinear(clamp(col, vec3(0.0), vec3(1.0)));
}

// Dichroic - Thin-film optical interference iridescence with smooth metallic pearl depth
vec3 lutDichroic(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    float l = luma(p);
    float angleShift = (p.r - p.b) * 0.22 + (p.g - 0.5 * (p.r + p.b)) * 0.16;
    float phase = l * 0.95 + angleShift + 0.08;
    vec3 irid = vec3(0.50, 0.48, 0.58) + vec3(0.46, 0.38, 0.40) * cos(6.2831853 * (phase + vec3(0.05, 0.30, 0.58)));
    irid = clamp(irid, vec3(0.0), vec3(1.0));
    float env = smoothstep(0.04, 0.28, l) * (1.0 - 0.42 * smoothstep(0.80, 1.0, l));
    vec3 obsidian = mix(vec3(0.04, 0.03, 0.09), vec3(l * 0.85, l * 0.88, l * 0.96), smoothstep(0.0, 0.35, l));
    vec3 col = mix(obsidian, irid * (0.28 + 0.86 * l), env * 0.84);
    col += vec3(0.96, 0.97, 1.00) * smoothstep(0.82, 1.0, l) * 0.40;
    col = evalCurve5Vec(clamp(col, vec3(0.0), vec3(1.0)), 0.01, 0.19, 0.52, 0.84, 1.00);
    return srgbToLinear(clamp(col, vec3(0.0), vec3(1.0)));
}

// Channel Swap - Luminance-balanced red/blue permutation
vec3 lutChannelSwap(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    vec3 swapped = vec3(p.b, p.g, p.r);
    float lOrig = luma(p);
    float lSwap = luma(swapped);
    swapped = clamp(swapped + (lOrig - lSwap) * 0.45, vec3(0.0), vec3(1.0));
    swapped = evalCurve5Vec(swapped, 0.00, 0.20, 0.50, 0.80, 1.00);
    float lOut = luma(swapped);
    swapped = mix(vec3(lOut), swapped, 1.12);
    return srgbToLinear(clamp(swapped, vec3(0.0), vec3(1.0)));
}

// Velvet Nocturne - Crushed aubergine shadows and luminous champagne-gold highlights
vec3 lutVelvetNocturne(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    float greenExcess = smoothstep(0.02, 0.25, p.g - 0.5 * (p.r + p.b));
    float l0 = luma(p);
    p = mix(p, vec3(l0 * 0.92, l0 * 0.86, l0 * 1.02), greenExcess * 0.45);
    p.r = evalCurve5(p.r, 0.11, 0.23, 0.49, 0.84, 1.00);
    p.g = evalCurve5(p.g, 0.02, 0.12, 0.42, 0.76, 0.94);
    p.b = evalCurve5(p.b, 0.15, 0.28, 0.46, 0.66, 0.80);
    return srgbToLinear(clamp(p, vec3(0.0), vec3(1.0)));
}

// Verdigris - Oxidized bronze shadows, mineral patina jade midtones, antique brass highlights
vec3 lutVerdigris(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    float l = luma(p);
    // Pull greens/cyans/olives into weathered mineral turquoise patina; anchor reds/yellows in oxidized bronze
    float patinaWeight = smoothstep(-0.04, 0.18, p.g - p.r * 0.88) + smoothstep(0.04, 0.25, p.b - p.r);
    patinaWeight = clamp(patinaWeight, 0.0, 1.0);
    vec3 patinaTarget = vec3(l * 0.42, clamp(l * 1.12, 0.0, 1.0), clamp(l * 0.98, 0.0, 1.0));
    vec3 bronzeTarget = vec3(clamp(l * 1.10, 0.0, 1.0), l * 0.82, l * 0.52);
    vec3 mineral = mix(bronzeTarget, patinaTarget, patinaWeight);
    p = mix(p, mineral, 0.58);

    p.r = evalCurve5(p.r, 0.03, 0.14, 0.43, 0.78, 0.96);
    p.g = evalCurve5(p.g, 0.05, 0.23, 0.54, 0.81, 0.95);
    p.b = evalCurve5(p.b, 0.04, 0.21, 0.50, 0.73, 0.86);
    return srgbToLinear(clamp(p, vec3(0.0), vec3(1.0)));
}

// Crimson Ink - Graphic sumi-ink and ivory monochrome with isolated lacquer crimson
vec3 lutCrimsonInk(vec3 rgb) {
    vec3 p = linearToSrgb(clamp(rgb, vec3(0.0), vec3(1.0)));
    float l = luma(p);
    float ink = evalCurve5(l, 0.01, 0.12, 0.46, 0.85, 0.98);
    vec3 mono = mix(vec3(0.05, 0.05, 0.07), vec3(0.97, 0.95, 0.90), ink);

    float maxGB = max(p.g, p.b);
    float redExcess = p.r - maxGB;
    float gbBalance = 1.0 - smoothstep(0.08, 0.32, abs(p.g - p.b) / max(p.r, 0.001));
    float redMask = smoothstep(0.08, 0.28, redExcess) * mix(0.65, 1.0, gbBalance) * smoothstep(0.10, 0.26, p.r);

    vec3 crimson = vec3(
        evalCurve5(p.r, 0.02, 0.36, 0.76, 0.94, 1.00),
        p.g * 0.20,
        p.b * 0.16
    );
    vec3 col = mix(mono, crimson, clamp(redMask, 0.0, 1.0));
    return srgbToLinear(clamp(col, vec3(0.0), vec3(1.0)));
}

void main() {
    vec2 globalCoord = gl_FragCoord.xy + tileOffset;
    ivec2 coord = ivec2(gl_FragCoord.xy);
    vec4 color = texelFetch(inputTex, coord, 0);
    
    // Early exit if no LUT selected
    if (preset == 0 || alpha <= 0.0) {
        fragColor = color;
        return;
    }
    
    vec3 rgb = srgbToLinear(color.rgb);
    // The preset and HSL coordinates live in the unit cube. Carry the
    // out-of-domain residual unchanged through the bounded correction.
    vec3 originalLinear = rgb;
    if (nmExtendedColor) { rgb = clamp(rgb, vec3(0.0), vec3(1.0)); }
    vec3 residual = originalLinear - rgb;
    vec3 graded = rgb;
    
    // Apply selected LUT preset
    if (preset == 1) {
        graded = lutTealOrange(rgb);
    } else if (preset == 2) {
        graded = lutWarmFilm(rgb);
    } else if (preset == 3) {
        graded = lutCoolShadows(rgb);
    } else if (preset == 4) {
        graded = lutBleachBypass(rgb);
    } else if (preset == 5) {
        graded = lutCrossProcess(rgb);
    } else if (preset == 6) {
        graded = lutCinematic(rgb);
    } else if (preset == 7) {
        graded = lutDayForNight(rgb);
    } else if (preset == 8) {
        graded = lutVintage(rgb);
    } else if (preset == 9) {
        graded = lutNoir(rgb);
    } else if (preset == 10) {
        graded = lutSepia(rgb);
    } else if (preset == 11) {
        graded = lutInfrared(rgb);
    } else if (preset == 12) {
        graded = lutTechnicolor(rgb);
    } else if (preset == 13) {
        graded = lutNeon(rgb);
    } else if (preset == 14) {
        graded = lutMatrix(rgb);
    } else if (preset == 15) {
        graded = lutUnderwater(rgb);
    } else if (preset == 16) {
        graded = lutSunset(rgb);
    } else if (preset == 17) {
        graded = lutMonochrome(rgb);
    } else if (preset == 18) {
        graded = lutPsychedelic(rgb);
    } else if (preset == 20) {
        graded = lutHardLight(rgb);
    } else if (preset == 21) {
        graded = lutPosterize(rgb);
    } else if (preset == 22) {
        graded = lutSolarize(rgb);
    } else if (preset == 23) {
        graded = lutFilmPrint(rgb);
    } else if (preset == 24) {
        graded = lutTungstenNight(rgb);
    } else if (preset == 25) {
        graded = lutSlideChrome(rgb);
    } else if (preset == 26) {
        graded = lutCyanotype(rgb);
    } else if (preset == 27) {
        graded = lutOrthochromatic(rgb);
    } else if (preset == 28) {
        graded = lutSCurve(rgb);
    } else if (preset == 29) {
        graded = lutMatteFade(rgb);
    } else if (preset == 30) {
        graded = lutHighKey(rgb);
    } else if (preset == 31) {
        graded = lutLowKey(rgb);
    } else if (preset == 32) {
        graded = lutRgbSplitCurve(rgb);
    } else if (preset == 33) {
        graded = lutFilmicNeutral(rgb);
    } else if (preset == 34) {
        graded = lutWarmMist(rgb);
    } else if (preset == 35) {
        graded = lutNordicCool(rgb);
    } else if (preset == 36) {
        graded = lutAerochrome(rgb);
    } else if (preset == 37) {
        graded = lutThermal(rgb);
    } else if (preset == 38) {
        graded = lutDichroic(rgb);
    } else if (preset == 39) {
        graded = lutChannelSwap(rgb);
    } else if (preset == 40) {
        graded = lutVelvetNocturne(rgb);
    } else if (preset == 41) {
        graded = lutVerdigris(rgb);
    } else if (preset == 42) {
        graded = lutCrimsonInk(rgb);
    }
    
    // Blend with original based on intensity
    rgb = mix(rgb, graded, alpha);
    
    // Encode back to sRGB
    if (nmExtendedColor) { rgb += residual; }
    if (!nmExtendedColor) { rgb = max(rgb, vec3(0.0)); }
    rgb = linearToSrgb(rgb);
    
    fragColor = vec4(rgb, color.a);
}
