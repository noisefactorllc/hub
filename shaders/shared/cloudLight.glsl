// Directional single scattering with a wide backscatter lobe. Successive
// scattering orders see a shorter optical path and a more isotropic sky.
float cloudPhase(float cosine, float g) {
    float d = 1.0 + g * g - 2.0 * g * cosine;
    return (1.0 - g * g) / (d * sqrt(d));
}

float cloudSun(float cosine) {
    float forward = cloudPhase(cosine, 0.72);
    float back = cloudPhase(cosine, -0.28);
    return mix(0.53, 0.18 * forward + 0.32 * back, 1.52 * scattering / (1.0 + scattering));
}

float cloudBounce(float tau, float density) {
    float diffusion = exp(-0.36 * tau) + 0.37 * exp(-0.12 * tau);
    return scattering * diffusion * (0.65 + 0.35 * (1.0 - exp(-4.0 * density)));
}

// Project the emitter through the same lens, roll and program view as
// the volume. Only the camera rotation affects a source at infinity.
vec3 cloudProject(vec3 sun, float roll, float focal, float pitch, float skew) {
    vec3 right = vec3(cos(roll), sin(roll), 0.0);
    vec3 up = vec3(-sin(roll), cos(roll), 0.0);
    vec3 facing = sun;
    if (rigChanged()) {
        vec3 v = dot(sun, right) * viewMatrix[0].xyz + dot(sun, up) * viewMatrix[1].xyz - sun.z * viewMatrix[2].xyz;
        facing = right * v.x + up * v.y - vec3(0.0, 0.0, v.z);
    }
    if (facing.z <= 0.001) { return vec3(-8.0, -8.0, 0.0); }
    vec2 film = facing.xy * (focal / facing.z);
    film.y -= pitch + skew * film.x;
    float a = roll + rotation * PI / 180.0;
    vec2 rotated = cos(a) * film + sin(a) * vec2(film.y, -film.x);
    float scale = zoom / rigFov();
    vec2 sourceUV = vec2(0.5) + rotated * scale * vec2(fullResolution.y / fullResolution.x, 1.0);
    return vec3(sourceUV, scale * focal / facing.z);
}

// Airlight on the long sight lines. Short wavelengths scatter first.
vec3 cloudAir(vec3 light, vec3 air, float distanceToEye) {
    vec3 transmission = exp(-vec3(0.75, 1.0, 1.52) * (hazeAmount * distanceToEye));
    return light * transmission + air * (vec3(1.0) - transmission);
}
