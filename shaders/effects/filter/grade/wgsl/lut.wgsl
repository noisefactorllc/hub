const nmExtendedColor: bool = false;

/*
 * Grade - LUT Pass (WGSL)
 * Apply 3D color lookup table for film looks
 * Includes procedural preset LUTs
 */

struct Uniforms {
    preset: i32,
    alpha: f32,
}

@group(0) @binding(0) var inputTex: texture_2d<f32>;
@group(0) @binding(1) var<uniform> uniforms: Uniforms;

// sRGB to linear
fn srgbToLinear(srgb: vec3f) -> vec3f {
    var linear: vec3f;
    for (var i = 0; i < 3; i++) {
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
fn linearToSrgb(linear: vec3f) -> vec3f {
    var srgb: vec3f;
    for (var i = 0; i < 3; i++) {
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
fn rgbToHsl(rgb: vec3f) -> vec3f {
    let maxC = max(max(rgb.r, rgb.g), rgb.b);
    let minC = min(min(rgb.r, rgb.g), rgb.b);
    let delta = maxC - minC;
    let l = (maxC + minC) * 0.5;
    var h = 0.0;
    var s = 0.0;
    if (delta > 0.001) {
        s = select(delta / (maxC + minC), delta / (2.0 - maxC - minC), l > 0.5);
        if (maxC == rgb.r) {
            h = (rgb.g - rgb.b) / delta + select(0.0, 6.0, rgb.g < rgb.b);
        } else if (maxC == rgb.g) {
            h = (rgb.b - rgb.r) / delta + 2.0;
        } else {
            h = (rgb.r - rgb.g) / delta + 4.0;
        }
        h /= 6.0;
    }
    return vec3f(h, s, l);
}

// HSL to RGB
fn hue2rgb(p: f32, q: f32, t_in: f32) -> f32 {
    var t = t_in;
    if (t < 0.0) { t += 1.0; }
    if (t > 1.0) { t -= 1.0; }
    if (t < 1.0/6.0) { return p + (q - p) * 6.0 * t; }
    if (t < 1.0/2.0) { return q; }
    if (t < 2.0/3.0) { return p + (q - p) * (2.0/3.0 - t) * 6.0; }
    return p;
}

fn hslToRgb(hsl: vec3f) -> vec3f {
    if (hsl.y == 0.0) { return vec3f(hsl.z); }
    let q = select(hsl.z + hsl.y - hsl.z * hsl.y, hsl.z * (1.0 + hsl.y), hsl.z < 0.5);
    let p = 2.0 * hsl.z - q;
    return vec3f(
        hue2rgb(p, q, hsl.x + 1.0/3.0),
        hue2rgb(p, q, hsl.x),
        hue2rgb(p, q, hsl.x - 1.0/3.0)
    );
}

// Luminance
fn luma(rgb: vec3f) -> f32 {
    return dot(rgb, vec3f(0.2126, 0.7152, 0.0722));
}

// Monotone 5-knot cubic Hermite tone curve at x = 0, 0.25, 0.5, 0.75, 1
fn evalCurve5(x: f32, y0: f32, y1: f32, y2: f32, y3: f32, y4: f32) -> f32 {
    let d0 = y1 - y0;
    let d1 = y2 - y1;
    let d2 = y3 - y2;
    let d3 = y4 - y3;

    let m0 = d0;
    let m1 = select(0.0, (2.0 * d0 * d1) / (d0 + d1), d0 * d1 > 0.0);
    let m2 = select(0.0, (2.0 * d1 * d2) / (d1 + d2), d1 * d2 > 0.0);
    let m3 = select(0.0, (2.0 * d2 * d3) / (d2 + d3), d2 * d3 > 0.0);
    let m4 = d3;

    let u = clamp(x, 0.0, 1.0) * 4.0;
    var a: f32;
    var b: f32;
    var ma: f32;
    var mb: f32;
    var t: f32;
    if (u < 1.0) {
        a = y0; b = y1; ma = m0; mb = m1; t = u;
    } else if (u < 2.0) {
        a = y1; b = y2; ma = m1; mb = m2; t = u - 1.0;
    } else if (u < 3.0) {
        a = y2; b = y3; ma = m2; mb = m3; t = u - 2.0;
    } else {
        a = y3; b = y4; ma = m3; mb = m4; t = clamp(u - 3.0, 0.0, 1.0);
    }
    let t2 = t * t;
    let t3 = t2 * t;
    let h00 = 2.0 * t3 - 3.0 * t2 + 1.0;
    let h10 = t3 - 2.0 * t2 + t;
    let h01 = -2.0 * t3 + 3.0 * t2;
    let h11 = t3 - t2;
    return clamp(h00 * a + h10 * ma + h01 * b + h11 * mb, 0.0, 1.0);
}

fn evalCurve5Vec(p: vec3f, y0: f32, y1: f32, y2: f32, y3: f32, y4: f32) -> vec3f {
    return vec3f(
        evalCurve5(p.r, y0, y1, y2, y3, y4),
        evalCurve5(p.g, y0, y1, y2, y3, y4),
        evalCurve5(p.b, y0, y1, y2, y3, y4)
    );
}

fn hueDist(h1: f32, h2: f32) -> f32 {
    let d = abs(h1 - h2);
    return min(d, 1.0 - d);
}

// --- PROCEDURAL LUT PRESETS ---

fn lutTealOrange(rgb: vec3f) -> vec3f {
    let l = luma(rgb);
    let teal = vec3f(0.0, 0.5, 0.6);
    let orange = vec3f(1.0, 0.6, 0.3);
    let graded = mix(teal, orange, l);
    let hsl = rgbToHsl(rgb);
    var gradedHsl = rgbToHsl(graded);
    gradedHsl.y = mix(gradedHsl.y, hsl.y, 0.5);
    return hslToRgb(gradedHsl);
}

fn lutWarmFilm(rgb_in: vec3f) -> vec3f {
    var rgb = rgb_in * 0.95 + 0.05;
    rgb.r = pow(rgb.r, 0.95);
    rgb.b = pow(rgb.b, 1.05);
    let l = luma(rgb);
    rgb.g = mix(rgb.g * 0.95, rgb.g, l);
    rgb = rgb * rgb * (3.0 - 2.0 * rgb);
    return rgb;
}

fn lutCoolShadows(rgb_in: vec3f) -> vec3f {
    var rgb = rgb_in;
    let l = luma(rgb);
    let coolBlue = vec3f(0.4, 0.5, 0.7);
    let shadowMask = 1.0 - smoothstep(0.0, 0.5, l);
    rgb = mix(rgb, coolBlue * l * 2.0, shadowMask * 0.4);
    return rgb;
}

fn lutBleachBypass(rgb_in: vec3f) -> vec3f {
    var rgb = rgb_in;
    let l = luma(rgb);
    let desat = vec3f(l);
    rgb = mix(rgb, desat, 0.5);
    rgb = (rgb - 0.5) * 1.3 + 0.5;
    rgb.r *= 1.02;
    rgb.b *= 0.98;
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

fn lutCrossProcess(rgb_in: vec3f) -> vec3f {
    var rgb = rgb_in;
    rgb.r = pow(rgb.r, 0.9);
    rgb.g = pow(rgb.g, 1.0);
    rgb.b = pow(rgb.b, 1.2);
    let l = luma(rgb);
    rgb.r += (1.0 - l) * -0.1 + l * 0.1;
    rgb.g += (1.0 - l) * 0.05;
    rgb.b += (1.0 - l) * 0.1 + l * -0.15;
    var hsl = rgbToHsl(rgb);
    hsl.y *= 1.2;
    rgb = hslToRgb(hsl);
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

fn lutCinematic(rgb_in: vec3f) -> vec3f {
    var rgb = rgb_in;
    let l = luma(rgb);
    rgb = rgb * 0.9 + 0.03;
    let shadowTint = vec3f(0.95, 1.0, 1.05);
    let highlightTint = vec3f(1.05, 1.0, 0.95);
    rgb *= mix(shadowTint, highlightTint, l);
    rgb = pow(rgb, vec3f(1.1));
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

fn lutDayForNight(rgb_in: vec3f) -> vec3f {
    var rgb = rgb_in;
    rgb.r *= 0.5;
    rgb.g *= 0.6;
    rgb.b *= 1.0;
    rgb *= 0.4;
    rgb = mix(vec3f(luma(rgb)), rgb, 0.7);
    return rgb;
}

fn lutVintage(rgb_in: vec3f) -> vec3f {
    var rgb = rgb_in * 0.85 + 0.08;
    rgb.r = pow(rgb.r, 0.95);
    rgb.b = pow(rgb.b, 1.1);
    var hsl = rgbToHsl(rgb);
    hsl.y *= 0.7;
    rgb = hslToRgb(hsl);
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

// Noir - high contrast black and white with subtle blue shadows
fn lutNoir(rgb_in: vec3f) -> vec3f {
    let l = luma(rgb_in);
    let contrast = (l - 0.5) * 1.5 + 0.5;
    let blue = vec3f(0.9, 0.95, 1.0);
    var rgb = vec3f(contrast) * mix(blue, vec3f(1.0), contrast);
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

// Sepia - warm brown vintage look
fn lutSepia(rgb_in: vec3f) -> vec3f {
    let l = luma(rgb_in);
    let sepia = vec3f(1.0, 0.89, 0.71);
    var rgb = l * sepia;
    rgb = rgb * 0.9 + 0.05;
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

// Infrared - false color heat map style
fn lutInfrared(rgb_in: vec3f) -> vec3f {
    let l = luma(rgb_in);
    var rgb = rgb_in;
    rgb.r = pow(l, 0.7);
    rgb.g = rgb_in.g * 0.3;
    rgb.b = 1.0 - l;
    let foliage = smoothstep(0.2, 0.6, rgb_in.g) * (1.0 - abs(rgb_in.r - rgb_in.b));
    rgb.r = mix(rgb.r, 1.0, foliage * 0.7);
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

// Technicolor - saturated three-strip film look
fn lutTechnicolor(rgb_in: vec3f) -> vec3f {
    var rgb = rgb_in;
    rgb.r = pow(rgb.r, 0.85) * 1.1;
    rgb.g = pow(rgb.g, 1.0) * 0.95;
    rgb.b = pow(rgb.b, 0.9) * 1.05;
    var hsl = rgbToHsl(rgb);
    hsl.y = min(hsl.y * 1.4, 1.0);
    rgb = hslToRgb(hsl);
    rgb = (rgb - 0.5) * 1.15 + 0.5;
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

// Neon - cyberpunk high saturation with color shift
fn lutNeon(rgb_in: vec3f) -> vec3f {
    var rgb = rgb_in;
    var hsl = rgbToHsl(rgb);
    hsl.x = fract(hsl.x + 0.05);
    hsl.y = min(hsl.y * 1.8, 1.0);
    rgb = hslToRgb(hsl);
    rgb = (rgb - 0.5) * 1.4 + 0.5;
    rgb.r = pow(max(rgb.r, 0.0), 0.9);
    rgb.b = pow(max(rgb.b, 0.0), 0.85);
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

// Matrix - green monochrome terminal look
fn lutMatrix(rgb_in: vec3f) -> vec3f {
    let l = luma(rgb_in);
    let boosted = pow(l, 0.8);
    var rgb = vec3f(boosted * 0.2, boosted, boosted * 0.15);
    rgb += vec3f(0.0, 0.02, 0.0);
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

// Underwater - aquatic blue-green color shift
fn lutUnderwater(rgb_in: vec3f) -> vec3f {
    var rgb = rgb_in;
    rgb.r *= 0.5;
    rgb.g = pow(rgb.g, 0.9) * 0.9;
    rgb.b = pow(rgb.b, 0.85) * 1.1;
    let depth = 1.0 - luma(rgb_in) * 0.3;
    rgb = mix(rgb, rgb * vec3f(0.4, 0.7, 1.0), 0.3 * depth);
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

// Sunset - warm orange/magenta gradient
fn lutSunset(rgb_in: vec3f) -> vec3f {
    var rgb = rgb_in;
    let l = luma(rgb_in);
    let warmth = smoothstep(0.3, 0.7, l);
    let sunset = mix(vec3f(1.0, 0.3, 0.5), vec3f(1.0, 0.8, 0.4), warmth);
    rgb = mix(rgb * sunset, rgb, 0.4);
    rgb.r = pow(rgb.r, 0.9);
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

// Monochrome - pure black and white with enhanced contrast
fn lutMonochrome(rgb_in: vec3f) -> vec3f {
    let l = luma(rgb_in);
    let contrast = (l - 0.5) * 1.2 + 0.5;
    return clamp(vec3f(contrast), vec3f(0.0), vec3f(1.0));
}

// Psychedelic - extreme color rotation and saturation
fn lutPsychedelic(rgb_in: vec3f) -> vec3f {
    var hsl = rgbToHsl(rgb_in);
    hsl.x = fract(hsl.x * 3.0 + hsl.z * 0.5);
    hsl.y = min(hsl.y * 2.0, 1.0);
    hsl.z = (hsl.z - 0.5) * 1.3 + 0.5;
    var rgb = hslToRgb(hsl);
    return clamp(rgb, vec3f(0.0), vec3f(1.0));
}

// Hard Light - Extreme contrast for metallic/shiny appearance
fn lutHardLight(rgb_in: vec3f) -> vec3f {
    let l = luma(rgb_in);
    
    // Hard light blend mode simulation
    var result: vec3f;
    result.r = select(1.0 - 2.0 * (1.0 - rgb_in.r) * (1.0 - l), 2.0 * rgb_in.r * l, rgb_in.r < 0.5);
    result.g = select(1.0 - 2.0 * (1.0 - rgb_in.g) * (1.0 - l), 2.0 * rgb_in.g * l, rgb_in.g < 0.5);
    result.b = select(1.0 - 2.0 * (1.0 - rgb_in.b) * (1.0 - l), 2.0 * rgb_in.b * l, rgb_in.b < 0.5);
    
    // Boost overall contrast
    result = (result - 0.5) * 1.4 + 0.5;
    
    // Add slight cool metallic tint to highlights
    let highlightMask = smoothstep(0.5, 1.0, l);
    result.b += highlightMask * 0.05;
    
    return clamp(result, vec3f(0.0), vec3f(1.0));
}

// Posterize - Quantize luminance for banded noise effect
fn lutPosterize(rgb_in: vec3f) -> vec3f {
    let l = luma(rgb_in);
    
    // Quantize to discrete levels
    let levels = 6.0;
    let quantized = floor(l * levels + 0.5) / levels;
    
    // Map to a color ramp for visual interest
    var ramp: vec3f;
    if (quantized < 0.2) {
        ramp = vec3f(0.1, 0.05, 0.15);  // Deep purple-black
    } else if (quantized < 0.4) {
        ramp = vec3f(0.3, 0.2, 0.4);    // Dark purple
    } else if (quantized < 0.6) {
        ramp = vec3f(0.5, 0.4, 0.6);    // Medium purple
    } else if (quantized < 0.8) {
        ramp = vec3f(0.8, 0.6, 0.5);    // Warm highlight
    } else {
        ramp = vec3f(1.0, 0.9, 0.8);    // Bright cream
    }
    
    // Blend with original color for some hue preservation
    let hsl = rgbToHsl(rgb_in);
    var rampHsl = rgbToHsl(ramp);
    rampHsl.x = mix(rampHsl.x, hsl.x, 0.3);
    
    return hslToRgb(rampHsl);
}

// Solarize - Partial inversion creates wild band separation
fn lutSolarize(rgb_in: vec3f) -> vec3f {
    let l = luma(rgb_in);
    
    // Invert values above threshold, creating bands
    let threshold = 0.5;
    var result: vec3f;
    result.r = select(2.0 * (1.0 - rgb_in.r), 2.0 * rgb_in.r, rgb_in.r <= threshold);
    result.g = select(2.0 * (1.0 - rgb_in.g), 2.0 * rgb_in.g, rgb_in.g <= threshold);
    result.b = select(2.0 * (1.0 - rgb_in.b), 2.0 * rgb_in.b, rgb_in.b <= threshold);
    
    // Boost saturation for more dramatic effect
    var hsl = rgbToHsl(result);
    hsl.y = min(hsl.y * 1.5, 1.0);
    result = hslToRgb(hsl);
    
    // Add slight contrast
    result = (result - 0.5) * 1.1 + 0.5;
    
    return clamp(result, vec3f(0.0), vec3f(1.0));
}

// Film Print - Theatrical print stock with dye cross-talk, subtractive density, cyan/gold split
fn lutFilmPrint(rgb_in: vec3f) -> vec3f {
    let c = clamp(rgb_in, vec3f(0.0), vec3f(1.0));
    var mixed = vec3f(
        dot(c, vec3f(0.92, 0.06, 0.02)),
        dot(c, vec3f(0.04, 0.91, 0.05)),
        dot(c, vec3f(0.02, 0.06, 0.92))
    );
    let maxC = max(max(mixed.r, mixed.g), mixed.b);
    let minC = min(min(mixed.r, mixed.g), mixed.b);
    mixed *= 1.0 - 0.16 * (maxC - minC);

    var p = linearToSrgb(clamp(mixed, vec3f(0.0), vec3f(1.0)));
    p.r = evalCurve5(p.r, 0.00, 0.17, 0.51, 0.80, 0.98);
    p.g = evalCurve5(p.g, 0.01, 0.19, 0.49, 0.78, 0.97);
    p.b = evalCurve5(p.b, 0.03, 0.22, 0.47, 0.75, 0.96);

    let l = luma(p);
    let shadowMask = 1.0 - smoothstep(0.0, 0.45, l);
    let midMask = smoothstep(0.15, 0.55, l) * (1.0 - smoothstep(0.55, 0.95, l));
    p += shadowMask * vec3f(-0.025, 0.012, 0.032) + midMask * vec3f(0.030, 0.010, -0.028);
    return srgbToLinear(clamp(p, vec3f(0.0), vec3f(1.0)));
}

// Tungsten Night - Cool cyan shadows with warm red-amber highlight flare
fn lutTungstenNight(rgb_in: vec3f) -> vec3f {
    var c = clamp(rgb_in, vec3f(0.0), vec3f(1.0));
    let lLin = luma(c);
    c *= vec3f(0.84, 0.97, 1.18);
    let hiGlow = smoothstep(0.48, 1.0, lLin);
    c += vec3f(0.24, 0.06, -0.04) * hiGlow * hiGlow;

    var p = linearToSrgb(clamp(c, vec3f(0.0), vec3f(1.0)));
    p.r = evalCurve5(p.r, 0.00, 0.16, 0.48, 0.82, 1.00);
    p.g = evalCurve5(p.g, 0.03, 0.23, 0.52, 0.79, 0.96);
    p.b = evalCurve5(p.b, 0.06, 0.28, 0.55, 0.80, 0.95);

    var hsl = rgbToHsl(clamp(p, vec3f(0.0), vec3f(1.0)));
    hsl.y = clamp(hsl.y * 1.12, 0.0, 1.0);
    p = hslToRgb(hsl);
    return srgbToLinear(clamp(p, vec3f(0.0), vec3f(1.0)));
}

// Slide Chrome - High-chroma reversal slide film with deep blacks and rich primaries
fn lutSlideChrome(rgb_in: vec3f) -> vec3f {
    let c = clamp(rgb_in, vec3f(0.0), vec3f(1.0));
    let mixed = vec3f(
        dot(c, vec3f(1.08, -0.04, -0.04)),
        dot(c, vec3f(-0.03, 1.05, -0.02)),
        dot(c, vec3f(-0.03, -0.03, 1.06))
    );
    var p = linearToSrgb(clamp(mixed, vec3f(0.0), vec3f(1.0)));
    var hsl = rgbToHsl(p);
    let greenBand = 1.0 - smoothstep(0.04, 0.14, hueDist(hsl.x, 0.32));
    let yellowBand = 1.0 - smoothstep(0.03, 0.10, hueDist(hsl.x, 0.15));
    let blueBand = 1.0 - smoothstep(0.04, 0.14, hueDist(hsl.x, 0.60));
    hsl.x = fract(hsl.x + greenBand * 0.035 - yellowBand * 0.025 + blueBand * 0.020);
    hsl.y = clamp(hsl.y * 1.32 + hsl.y * (1.0 - hsl.y) * 0.25, 0.0, 1.0);
    p = hslToRgb(hsl);

    p.r = evalCurve5(p.r, 0.00, 0.17, 0.52, 0.82, 1.00);
    p.g = evalCurve5(p.g, 0.00, 0.16, 0.50, 0.80, 0.99);
    p.b = evalCurve5(p.b, 0.00, 0.18, 0.50, 0.79, 0.98);
    return srgbToLinear(clamp(p, vec3f(0.0), vec3f(1.0)));
}

// Cyanotype - Iron-salt Prussian blue contact print with warm cotton-paper highlights
fn lutCyanotype(rgb_in: vec3f) -> vec3f {
    let c = clamp(rgb_in, vec3f(0.0), vec3f(1.0));
    let uv = clamp(dot(c, vec3f(0.14, 0.44, 0.42)), 0.0, 1.0);
    var t = linearToSrgb(vec3f(uv)).x;
    t = evalCurve5(t, 0.00, 0.20, 0.52, 0.82, 1.00);

    let c0 = vec3f(0.03, 0.09, 0.20);
    let c1 = vec3f(0.07, 0.24, 0.46);
    let c2 = vec3f(0.24, 0.51, 0.71);
    let c3 = vec3f(0.68, 0.82, 0.88);
    let c4 = vec3f(0.95, 0.93, 0.88);

    var col: vec3f;
    if (t < 0.28) {
        col = mix(c0, c1, t / 0.28);
    } else if (t < 0.58) {
        col = mix(c1, c2, (t - 0.28) / 0.30);
    } else if (t < 0.84) {
        col = mix(c2, c3, (t - 0.58) / 0.26);
    } else {
        col = mix(c3, c4, (t - 0.84) / 0.16);
    }
    return srgbToLinear(clamp(col, vec3f(0.0), vec3f(1.0)));
}

// Orthochromatic - Red-blind monochrome silver emulsion with crisp selenium toning
fn lutOrthochromatic(rgb_in: vec3f) -> vec3f {
    let c = clamp(rgb_in, vec3f(0.0), vec3f(1.0));
    let ortho = clamp(dot(c, vec3f(0.06, 0.56, 0.38)), 0.0, 1.0);
    var t = linearToSrgb(vec3f(ortho)).x;
    t = evalCurve5(t, 0.00, 0.15, 0.48, 0.83, 1.00);
    let col = mix(vec3f(0.94, 0.95, 0.99), vec3f(1.01, 1.00, 0.97), t) * t;
    return srgbToLinear(clamp(col, vec3f(0.0), vec3f(1.0)));
}

// S-Curve - Master perceptual tonal S-curve with natural chroma balance
fn lutSCurve(rgb_in: vec3f) -> vec3f {
    let p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    let ch = evalCurve5Vec(p, 0.00, 0.16, 0.50, 0.84, 1.00);
    let l = luma(p);
    let l2 = evalCurve5(l, 0.00, 0.16, 0.50, 0.84, 1.00);
    let lumPres = clamp(p * (l2 / max(l, 0.001)), vec3f(0.0), vec3f(1.0));
    let outP = mix(ch, lumPres, 0.55);
    return srgbToLinear(clamp(outP, vec3f(0.0), vec3f(1.0)));
}

// Matte Fade - Neutral lifted-black matte curve with soft highlight ceiling
fn lutMatteFade(rgb_in: vec3f) -> vec3f {
    var p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    p = evalCurve5Vec(p, 0.12, 0.27, 0.51, 0.76, 0.93);
    let l = luma(p);
    let satKeep = mix(0.76, 0.94, smoothstep(0.12, 0.45, l));
    p = mix(vec3f(l), p, satKeep);
    return srgbToLinear(clamp(p, vec3f(0.0), vec3f(1.0)));
}

// High Key - Bright editorial levels with airy pastel highlight rolloff
fn lutHighKey(rgb_in: vec3f) -> vec3f {
    var p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    p = evalCurve5Vec(p, 0.08, 0.42, 0.69, 0.88, 1.00);
    let l = luma(p);
    let satKeep = mix(0.84, 0.68, smoothstep(0.55, 1.0, l));
    p = mix(vec3f(l), p, satKeep) * vec3f(1.01, 1.00, 0.99);
    return srgbToLinear(clamp(p, vec3f(0.0), vec3f(1.0)));
}

// Low Key - Chiaroscuro dark levels with gleaming specular preservation
fn lutLowKey(rgb_in: vec3f) -> vec3f {
    let p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    let ch = evalCurve5Vec(p, 0.00, 0.09, 0.30, 0.66, 0.98);
    let l = luma(p);
    let l2 = evalCurve5(l, 0.00, 0.09, 0.30, 0.66, 0.98);
    let lumPres = clamp(p * (l2 / max(l, 0.001)), vec3f(0.0), vec3f(1.0));
    var outP = mix(ch, lumPres, 0.50);
    let lOut = luma(outP);
    outP = mix(vec3f(lOut), outP, 1.06);
    return srgbToLinear(clamp(outP, vec3f(0.0), vec3f(1.0)));
}

// RGB Split Curve - Independent opposing channel curves (rose shadows, ice-cyan highlights)
fn lutRgbSplitCurve(rgb_in: vec3f) -> vec3f {
    var p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    p.r = evalCurve5(p.r, 0.13, 0.32, 0.51, 0.72, 0.90);
    p.g = evalCurve5(p.g, 0.01, 0.21, 0.50, 0.79, 0.98);
    p.b = evalCurve5(p.b, 0.04, 0.18, 0.49, 0.83, 1.00);
    return srgbToLinear(clamp(p, vec3f(0.0), vec3f(1.0)));
}

// Filmic Neutral - Subtle AgX-inspired primary inset and smooth highlight desaturation
fn lutFilmicNeutral(rgb_in: vec3f) -> vec3f {
    let c = clamp(rgb_in, vec3f(0.0), vec3f(1.0));
    let inset = vec3f(
        dot(c, vec3f(0.86, 0.10, 0.04)),
        dot(c, vec3f(0.05, 0.89, 0.06)),
        dot(c, vec3f(0.03, 0.07, 0.90))
    );
    var p = linearToSrgb(clamp(inset, vec3f(0.0), vec3f(1.0)));
    p = evalCurve5Vec(p, 0.01, 0.22, 0.51, 0.79, 0.98);
    let l = luma(p);
    let hi = smoothstep(0.60, 1.0, l);
    p = mix(p, vec3f(l), hi * 0.32);
    let midRest = (1.0 - hi) * 0.10;
    p = mix(vec3f(l), p, 1.0 + midRest);
    return srgbToLinear(clamp(p, vec3f(0.0), vec3f(1.0)));
}

// Warm Mist - Whisper-subtle golden-ivory haze and gentle contrast softening
fn lutWarmMist(rgb_in: vec3f) -> vec3f {
    let c = clamp(rgb_in, vec3f(0.0), vec3f(1.0)) * vec3f(1.045, 1.005, 0.945);
    var p = linearToSrgb(clamp(c, vec3f(0.0), vec3f(1.0)));
    p.r = evalCurve5(p.r, 0.040, 0.275, 0.530, 0.780, 0.975);
    p.g = evalCurve5(p.g, 0.032, 0.265, 0.515, 0.768, 0.962);
    p.b = evalCurve5(p.b, 0.026, 0.245, 0.488, 0.735, 0.935);
    let l = luma(p);
    p = mix(vec3f(l), p, 0.92);
    return srgbToLinear(clamp(p, vec3f(0.0), vec3f(1.0)));
}

// Nordic Cool - Restrained Scandinavian slate-silver editorial finish
fn lutNordicCool(rgb_in: vec3f) -> vec3f {
    var p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    var hsl = rgbToHsl(p);
    let warmBand = 1.0 - smoothstep(0.06, 0.18, hueDist(hsl.x, 0.10));
    hsl.y *= mix(0.92, 0.70, warmBand);
    p = hslToRgb(hsl);
    p.r = evalCurve5(p.r, 0.015, 0.215, 0.485, 0.765, 0.975);
    p.g = evalCurve5(p.g, 0.022, 0.230, 0.500, 0.775, 0.985);
    p.b = evalCurve5(p.b, 0.035, 0.255, 0.525, 0.790, 0.995);
    return srgbToLinear(clamp(p, vec3f(0.0), vec3f(1.0)));
}

// Aerochrome - False-color infrared emulsion turning foliage crimson-magenta while anchoring warm/blue tones
fn lutAerochrome(rgb_in: vec3f) -> vec3f {
    let p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    var foliage = smoothstep(0.02, 0.24, p.g - p.b * 0.90) * smoothstep(-0.08, 0.14, p.g - p.r * 0.78);
    let chroma = max(max(p.r, p.g), p.b) - min(min(p.r, p.g), p.b);
    foliage *= smoothstep(0.04, 0.18, chroma);

    let irCrimson = vec3f(
        clamp(p.g * 1.15 + p.r * 0.18, 0.0, 1.0),
        clamp(p.b * 0.26 + p.r * 0.14, 0.0, 1.0),
        clamp(p.g * 0.56 + p.b * 0.54, 0.0, 1.0)
    );
    var shifted = mix(p, irCrimson, foliage * 0.92);

    let blueExcess = smoothstep(0.04, 0.30, p.b - p.r) * (1.0 - foliage);
    shifted = mix(shifted, vec3f(shifted.r * 0.72, shifted.g * 0.92, clamp(shifted.b * 1.12, 0.0, 1.0)), blueExcess * 0.55);

    shifted.r = evalCurve5(shifted.r, 0.02, 0.22, 0.53, 0.84, 0.99);
    shifted.g = evalCurve5(shifted.g, 0.00, 0.17, 0.46, 0.78, 0.97);
    shifted.b = evalCurve5(shifted.b, 0.04, 0.24, 0.52, 0.80, 0.97);
    return srgbToLinear(clamp(shifted, vec3f(0.0), vec3f(1.0)));
}

// Thermal - Ironbow thermographic false-color ramp from void indigo to white-hot
fn lutThermal(rgb_in: vec3f) -> vec3f {
    let c = clamp(rgb_in, vec3f(0.0), vec3f(1.0));
    let p = linearToSrgb(c);
    let t = clamp(luma(p) + 0.06 * (p.r - p.b), 0.0, 1.0);

    let c0 = vec3f(0.02, 0.01, 0.09);
    let c1 = vec3f(0.24, 0.04, 0.45);
    let c2 = vec3f(0.64, 0.11, 0.44);
    let c3 = vec3f(0.92, 0.34, 0.10);
    let c4 = vec3f(0.99, 0.82, 0.18);
    let c5 = vec3f(1.00, 0.99, 0.94);

    var col: vec3f;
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
    return srgbToLinear(clamp(col, vec3f(0.0), vec3f(1.0)));
}

// Dichroic - Thin-film optical interference iridescence with smooth metallic pearl depth
fn lutDichroic(rgb_in: vec3f) -> vec3f {
    let p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    let l = luma(p);
    let angleShift = (p.r - p.b) * 0.22 + (p.g - 0.5 * (p.r + p.b)) * 0.16;
    let phase = l * 0.95 + angleShift + 0.08;
    var irid = vec3f(0.50, 0.48, 0.58) + vec3f(0.46, 0.38, 0.40) * cos(6.2831853 * (phase + vec3f(0.05, 0.30, 0.58)));
    irid = clamp(irid, vec3f(0.0), vec3f(1.0));
    let env = smoothstep(0.04, 0.28, l) * (1.0 - 0.42 * smoothstep(0.80, 1.0, l));
    let obsidian = mix(vec3f(0.04, 0.03, 0.09), vec3f(l * 0.85, l * 0.88, l * 0.96), smoothstep(0.0, 0.35, l));
    var col = mix(obsidian, irid * (0.28 + 0.86 * l), env * 0.84);
    col += vec3f(0.96, 0.97, 1.00) * smoothstep(0.82, 1.0, l) * 0.40;
    col = evalCurve5Vec(clamp(col, vec3f(0.0), vec3f(1.0)), 0.01, 0.19, 0.52, 0.84, 1.00);
    return srgbToLinear(clamp(col, vec3f(0.0), vec3f(1.0)));
}

// Channel Swap - Luminance-balanced red/blue permutation
fn lutChannelSwap(rgb_in: vec3f) -> vec3f {
    let p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    var swapped = vec3f(p.b, p.g, p.r);
    let lOrig = luma(p);
    let lSwap = luma(swapped);
    swapped = clamp(swapped + (lOrig - lSwap) * 0.45, vec3f(0.0), vec3f(1.0));
    swapped = evalCurve5Vec(swapped, 0.00, 0.20, 0.50, 0.80, 1.00);
    let lOut = luma(swapped);
    swapped = mix(vec3f(lOut), swapped, 1.12);
    return srgbToLinear(clamp(swapped, vec3f(0.0), vec3f(1.0)));
}

// Velvet Nocturne - Crushed aubergine shadows and luminous champagne-gold highlights
fn lutVelvetNocturne(rgb_in: vec3f) -> vec3f {
    var p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    let greenExcess = smoothstep(0.02, 0.25, p.g - 0.5 * (p.r + p.b));
    let l0 = luma(p);
    p = mix(p, vec3f(l0 * 0.92, l0 * 0.86, l0 * 1.02), greenExcess * 0.45);
    p.r = evalCurve5(p.r, 0.11, 0.23, 0.49, 0.84, 1.00);
    p.g = evalCurve5(p.g, 0.02, 0.12, 0.42, 0.76, 0.94);
    p.b = evalCurve5(p.b, 0.15, 0.28, 0.46, 0.66, 0.80);
    return srgbToLinear(clamp(p, vec3f(0.0), vec3f(1.0)));
}

// Verdigris - Oxidized bronze shadows, mineral patina jade midtones, antique brass highlights
fn lutVerdigris(rgb_in: vec3f) -> vec3f {
    var p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    let l = luma(p);
    var patinaWeight = smoothstep(-0.04, 0.18, p.g - p.r * 0.88) + smoothstep(0.04, 0.25, p.b - p.r);
    patinaWeight = clamp(patinaWeight, 0.0, 1.0);
    let patinaTarget = vec3f(l * 0.42, clamp(l * 1.12, 0.0, 1.0), clamp(l * 0.98, 0.0, 1.0));
    let bronzeTarget = vec3f(clamp(l * 1.10, 0.0, 1.0), l * 0.82, l * 0.52);
    let mineral = mix(bronzeTarget, patinaTarget, patinaWeight);
    p = mix(p, mineral, 0.58);

    p.r = evalCurve5(p.r, 0.03, 0.14, 0.43, 0.78, 0.96);
    p.g = evalCurve5(p.g, 0.05, 0.23, 0.54, 0.81, 0.95);
    p.b = evalCurve5(p.b, 0.04, 0.21, 0.50, 0.73, 0.86);
    return srgbToLinear(clamp(p, vec3f(0.0), vec3f(1.0)));
}

// Crimson Ink - Graphic sumi-ink and ivory monochrome with isolated lacquer crimson
fn lutCrimsonInk(rgb_in: vec3f) -> vec3f {
    let p = linearToSrgb(clamp(rgb_in, vec3f(0.0), vec3f(1.0)));
    let l = luma(p);
    let ink = evalCurve5(l, 0.01, 0.12, 0.46, 0.85, 0.98);
    let mono = mix(vec3f(0.05, 0.05, 0.07), vec3f(0.97, 0.95, 0.90), ink);

    let maxGB = max(p.g, p.b);
    let redExcess = p.r - maxGB;
    let gbBalance = 1.0 - smoothstep(0.08, 0.32, abs(p.g - p.b) / max(p.r, 0.001));
    let redMask = smoothstep(0.08, 0.28, redExcess) * mix(0.65, 1.0, gbBalance) * smoothstep(0.10, 0.26, p.r);

    let crimson = vec3f(
        evalCurve5(p.r, 0.02, 0.36, 0.76, 0.94, 1.00),
        p.g * 0.20,
        p.b * 0.16
    );
    let col = mix(mono, crimson, clamp(redMask, 0.0, 1.0));
    return srgbToLinear(clamp(col, vec3f(0.0), vec3f(1.0)));
}

@fragment
fn main(@builtin(position) fragCoord: vec4f) -> @location(0) vec4f {
    let coord = vec2i(fragCoord.xy);
    let color = textureLoad(inputTex, coord, 0);
    
    if (uniforms.preset == 0 || uniforms.alpha <= 0.0) {
        return color;
    }
    
    var rgb = srgbToLinear(color.rgb);
    // The preset and HSL coordinates live in the unit cube. Carry the
    // out-of-domain residual unchanged through the bounded correction.
    let originalLinear = rgb;
    if (nmExtendedColor) { rgb = clamp(rgb, vec3<f32>(0.0), vec3<f32>(1.0)); }
    let residual = originalLinear - rgb;
    var graded = rgb;
    
    if (uniforms.preset == 1) {
        graded = lutTealOrange(rgb);
    } else if (uniforms.preset == 2) {
        graded = lutWarmFilm(rgb);
    } else if (uniforms.preset == 3) {
        graded = lutCoolShadows(rgb);
    } else if (uniforms.preset == 4) {
        graded = lutBleachBypass(rgb);
    } else if (uniforms.preset == 5) {
        graded = lutCrossProcess(rgb);
    } else if (uniforms.preset == 6) {
        graded = lutCinematic(rgb);
    } else if (uniforms.preset == 7) {
        graded = lutDayForNight(rgb);
    } else if (uniforms.preset == 8) {
        graded = lutVintage(rgb);
    } else if (uniforms.preset == 9) {
        graded = lutNoir(rgb);
    } else if (uniforms.preset == 10) {
        graded = lutSepia(rgb);
    } else if (uniforms.preset == 11) {
        graded = lutInfrared(rgb);
    } else if (uniforms.preset == 12) {
        graded = lutTechnicolor(rgb);
    } else if (uniforms.preset == 13) {
        graded = lutNeon(rgb);
    } else if (uniforms.preset == 14) {
        graded = lutMatrix(rgb);
    } else if (uniforms.preset == 15) {
        graded = lutUnderwater(rgb);
    } else if (uniforms.preset == 16) {
        graded = lutSunset(rgb);
    } else if (uniforms.preset == 17) {
        graded = lutMonochrome(rgb);
    } else if (uniforms.preset == 18) {
        graded = lutPsychedelic(rgb);
    } else if (uniforms.preset == 20) {
        graded = lutHardLight(rgb);
    } else if (uniforms.preset == 21) {
        graded = lutPosterize(rgb);
    } else if (uniforms.preset == 22) {
        graded = lutSolarize(rgb);
    } else if (uniforms.preset == 23) {
        graded = lutFilmPrint(rgb);
    } else if (uniforms.preset == 24) {
        graded = lutTungstenNight(rgb);
    } else if (uniforms.preset == 25) {
        graded = lutSlideChrome(rgb);
    } else if (uniforms.preset == 26) {
        graded = lutCyanotype(rgb);
    } else if (uniforms.preset == 27) {
        graded = lutOrthochromatic(rgb);
    } else if (uniforms.preset == 28) {
        graded = lutSCurve(rgb);
    } else if (uniforms.preset == 29) {
        graded = lutMatteFade(rgb);
    } else if (uniforms.preset == 30) {
        graded = lutHighKey(rgb);
    } else if (uniforms.preset == 31) {
        graded = lutLowKey(rgb);
    } else if (uniforms.preset == 32) {
        graded = lutRgbSplitCurve(rgb);
    } else if (uniforms.preset == 33) {
        graded = lutFilmicNeutral(rgb);
    } else if (uniforms.preset == 34) {
        graded = lutWarmMist(rgb);
    } else if (uniforms.preset == 35) {
        graded = lutNordicCool(rgb);
    } else if (uniforms.preset == 36) {
        graded = lutAerochrome(rgb);
    } else if (uniforms.preset == 37) {
        graded = lutThermal(rgb);
    } else if (uniforms.preset == 38) {
        graded = lutDichroic(rgb);
    } else if (uniforms.preset == 39) {
        graded = lutChannelSwap(rgb);
    } else if (uniforms.preset == 40) {
        graded = lutVelvetNocturne(rgb);
    } else if (uniforms.preset == 41) {
        graded = lutVerdigris(rgb);
    } else if (uniforms.preset == 42) {
        graded = lutCrimsonInk(rgb);
    }
    
    rgb = mix(rgb, graded, uniforms.alpha);
    if (nmExtendedColor) { rgb += residual; }
    if (!nmExtendedColor) { rgb = max(rgb, vec3<f32>(0.0)); }
    rgb = linearToSrgb(rgb);
    
    return vec4f(rgb, color.a);
}
