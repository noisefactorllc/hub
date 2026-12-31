#version 300 es
precision highp float;
precision highp int;

uniform vec2 resolution;
uniform float time;
uniform float zoom;
uniform float rotation;
uniform float motion;
uniform float swirl;
uniform float gloss;
uniform float alpha;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
uniform sampler2D inputTex;
out vec4 fragColor;

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

const vec3 TINTS[17] = vec3[17](
    vec3(0.015686, 0.819608, 0.92549),
    vec3(1.0, 0.235294, 0.607843),
    vec3(1.0, 0.729412, 0.031373),
    vec3(0.984314, 0.345098, 0.098039),
    vec3(1.0, 0.541176, 0.776471),
    vec3(0.929412, 0.105882, 0.4),
    vec3(0.839216, 0.172549, 0.741176),
    vec3(0.12549, 0.160784, 0.682353),
    vec3(0.576471, 0.145098, 0.745098),
    vec3(1.0, 0.921569, 0.858824),
    vec3(0.054902, 0.596078, 0.847059),
    vec3(0.321569, 0.74902, 0.141176),
    vec3(0.976471, 0.05098, 0.062745),
    vec3(0.376471, 0.141176, 0.380392),
    vec3(0.968627, 0.611765, 0.611765),
    vec3(0.933333, 0.956863, 0.964706),
    vec3(0.392157, 0.152941, 0.286275)
);

const vec4 FORMS[193] = vec4[193](
    vec4(0.075565, -0.932254, -0.569427, 0.098604),
    vec4(0.285469, 0.393109, -0.585192, 0.045865),
    vec4(0.389274, -0.2307, -0.588951, 0.039094),
    vec4(0.222013, 0.879862, -0.55146, 0.096102),
    vec4(0.088023, 0.586513, -0.584182, 0.055305),
    vec4(-0.744027, 0.274667, -0.587944, 0.065992),
    vec4(0.377662, 0.204398, -0.570053, 0.073955),
    vec4(-0.011033, -0.594068, -0.588504, 0.025448),
    vec4(-0.136286, 0.104298, -0.561903, 0.080842),
    vec4(-0.236722, 0.155794, -0.582639, 0.067106),
    vec4(0.5474, -0.44676, -0.578606, 0.051996),
    vec4(0.794963, -1.148469, -0.597034, 0.025203),
    vec4(0.538549, 0.369067, -0.589922, 0.047011),
    vec4(-0.510317, 0.534341, -0.545049, 0.106832),
    vec4(0.513761, 0.953049, -0.602768, 0.028281),
    vec4(0.067736, -0.257921, -0.575015, 0.054781),
    vec4(0.517325, -0.286103, -0.593065, 0.050357),
    vec4(-0.510539, 0.694662, -0.566364, 0.08927),
    vec4(0.768408, -0.205941, -0.552806, 0.093038),
    vec4(0.718149, 0.879944, -0.538403, 0.11374),
    vec4(-0.049094, 0.051482, -0.576704, 0.076978),
    vec4(-0.22199, 0.365068, -0.574602, 0.05231),
    vec4(-0.436662, -0.411995, -0.593899, 0.043229),
    vec4(0.575872, 0.486819, -0.546103, 0.109404),
    vec4(-0.495214, 0.840016, -0.557679, 0.07086),
    vec4(-0.443074, -0.597857, -0.592766, 0.040011),
    vec4(0.533244, -0.362239, -0.597739, 0.013734),
    vec4(0.565858, -1.051878, -0.575239, 0.049141),
    vec4(-0.251957, -0.042589, -0.579206, 0.077559),
    vec4(0.165483, -0.65876, -0.573207, 0.065689),
    vec4(0.495744, -0.357284, -0.58059, 0.055281),
    vec4(-0.592007, -0.871201, -0.577569, 0.065643),
    vec4(0.763601, 1.098065, -0.568227, 0.10432),
    vec4(-0.048512, 0.212872, -0.553012, 0.104138),
    vec4(-0.274268, 0.602702, -0.608231, 0.025808),
    vec4(0.527392, 0.896992, -0.570075, 0.06564),
    vec4(-0.641014, 0.449815, -0.550119, 0.091263),
    vec4(0.103789, 0.113635, -0.590021, 0.018617),
    vec4(0.423036, 0.405921, -0.597167, 0.023364),
    vec4(0.794494, -0.674648, -0.576408, 0.056584),
    vec4(0.28471, -0.752864, -0.555463, 0.100607),
    vec4(0.709191, 0.535211, -0.56048, 0.069848),
    vec4(0.63514, 0.794338, -0.554509, 0.085872),
    vec4(-0.101626, -0.157177, -0.581876, 0.038207),
    vec4(0.081429, -0.031644, -0.553831, 0.096895),
    vec4(-0.517295, -0.529017, -0.570106, 0.090538),
    vec4(-0.026199, 1.135698, -0.58346, 0.018455),
    vec4(-0.628129, -0.169285, -0.565992, 0.077676),
    vec4(-0.415405, -0.144786, -0.592212, 0.022262),
    vec4(0.129416, -0.742582, -0.57555, 0.090334),
    vec4(0.612174, 0.850062, -0.548643, 0.111952),
    vec4(-0.265992, -0.108885, -0.584721, 0.049164),
    vec4(0.004829, 0.715027, -0.572843, 0.053992),
    vec4(0.638741, 0.837957, -0.577861, 0.071269),
    vec4(0.514567, 0.560515, -0.575327, 0.03387),
    vec4(-0.353259, -0.385117, -0.582889, 0.07332),
    vec4(-0.647284, -0.029893, -0.563465, 0.05792),
    vec4(-0.333989, -0.776289, -0.560091, 0.104376),
    vec4(0.524315, 0.885166, -0.547194, 0.086964),
    vec4(0.051857, -0.353902, -0.588258, 0.018767),
    vec4(-0.635296, -0.401213, -0.548616, 0.09175),
    vec4(-0.433364, 1.085435, -0.588166, 0.021565),
    vec4(0.615327, 0.422941, -0.592464, 0.033201),
    vec4(-0.353662, -1.030194, -0.560164, 0.098176),
    vec4(0.685668, 0.273098, -0.591722, 0.0338),
    vec4(-0.573478, -0.57635, -0.546902, 0.113238),
    vec4(0.081292, 0.15569, -0.576861, 0.054857),
    vec4(-0.041523, -0.007607, -0.595347, 0.042957),
    vec4(-0.285573, 0.701379, -0.568231, 0.099943),
    vec4(0.731763, -0.654457, -0.539464, 0.100253),
    vec4(-0.046985, 0.513807, -0.579085, 0.033481),
    vec4(-0.037098, -0.651211, -0.559333, 0.102112),
    vec4(-0.575627, -0.103105, -0.59734, 0.010696),
    vec4(0.098532, 0.617765, -0.569701, 0.086649),
    vec4(0.595389, -0.401675, -0.551984, 0.078539),
    vec4(0.129621, -0.286612, -0.59986, 0.042356),
    vec4(-0.359266, -0.143517, -0.546992, 0.097997),
    vec4(-0.736515, -0.019684, -0.551276, 0.102986),
    vec4(0.774526, -0.111315, -0.574, 0.067213),
    vec4(0.172139, -0.126884, -0.582971, 0.023528),
    vec4(-0.315278, 0.404757, -0.610653, 0.014117),
    vec4(0.279068, -0.789573, -0.589452, 0.043645),
    vec4(-0.675348, 0.904304, -0.583891, 0.048799),
    vec4(-0.404477, -0.027142, -0.615837, 0.010932),
    vec4(-0.742861, 0.771264, -0.603645, 0.033208),
    vec4(-0.123355, 0.819006, -0.549262, 0.09042),
    vec4(0.163445, -0.506535, -0.577787, 0.040469),
    vec4(-0.657334, -0.859848, -0.572255, 0.069746),
    vec4(0.128035, 0.805407, -0.575187, 0.04032),
    vec4(-0.077717, -0.984875, -0.535263, 0.108624),
    vec4(0.426597, -0.371177, -0.611365, 0.009386),
    vec4(0.549682, -0.451926, -0.592792, 0.025943),
    vec4(-0.207608, -0.217806, -0.560067, 0.083989),
    vec4(0.58253, 0.921576, -0.543041, 0.108668),
    vec4(0.033313, -0.067838, -0.538776, 0.105665),
    vec4(0.52442, -0.512396, -0.553176, 0.082192),
    vec4(-0.665146, -0.535852, -0.56104, 0.077114),
    vec4(0.09534, -1.055852, -0.591006, 0.049035),
    vec4(-0.378994, -0.297347, -0.5458, 0.105287),
    vec4(-0.594325, 0.699566, -0.590049, 0.045241),
    vec4(0.152459, -0.417283, -0.580389, 0.031471),
    vec4(0.050439, 0.171053, -0.569701, 0.047568),
    vec4(0.61018, -0.311195, -0.549218, 0.104241),
    vec4(-0.688964, 0.764978, -0.562274, 0.059035),
    vec4(-0.344346, -0.313132, -0.603863, 0.021084),
    vec4(-0.020112, 0.361015, -0.55949, 0.087817),
    vec4(0.603108, 1.059757, -0.572157, 0.085439),
    vec4(0.387638, -0.572904, -0.60242, 0.017546),
    vec4(0.379689, 0.093635, -0.563423, 0.104938),
    vec4(0.095375, 0.783852, -0.604398, 0.009292),
    vec4(0.275232, 0.918224, -0.574792, 0.091988),
    vec4(-0.437343, -0.631113, -0.555562, 0.078789),
    vec4(-0.422717, -1.081447, -0.615261, 0.010173),
    vec4(0.291114, 1.002073, -0.608478, 0.027223),
    vec4(1.101592, -0.852125, -0.210526, 0.192972),
    vec4(-1.803323, -0.27375, -0.210526, 0.130147),
    vec4(-1.886194, 0.947519, -0.210526, 0.136928),
    vec4(-0.850339, 0.239938, -0.210526, 0.224689),
    vec4(-1.916337, -1.043003, -0.210526, 0.222531),
    vec4(-1.174224, 0.021022, -0.210526, 0.111922),
    vec4(0.997901, 0.842509, -0.210526, 0.214172),
    vec4(-0.943854, -0.031946, -0.210526, 0.207681),
    vec4(-0.665424, -0.61224, -0.210526, 0.232063),
    vec4(0.739629, -0.849574, -0.210526, 0.113055),
    vec4(-1.14625, -0.133285, -0.210526, 0.191178),
    vec4(0.438136, -0.323789, -0.210526, 0.159287),
    vec4(0.53745, -0.661367, -0.210526, 0.142748),
    vec4(-1.412654, -0.750974, -0.210526, 0.179463),
    vec4(-1.249608, -0.721136, -0.210526, 0.101391),
    vec4(-1.819385, 0.836396, -0.210526, 0.168072),
    vec4(-1.385943, 0.85974, -0.210526, 0.166465),
    vec4(-0.975578, -0.780706, -0.210526, 0.07976),
    vec4(-0.519952, -0.284452, -0.210526, 0.218232),
    vec4(1.708948, 0.074318, -0.210526, 0.068055),
    vec4(-0.439798, 0.540589, -0.210526, 0.179775),
    vec4(1.979462, -0.63095, -0.210526, 0.108509),
    vec4(-0.535197, 0.366977, -0.210526, 0.224567),
    vec4(-1.122647, -0.109892, -0.210526, 0.231605),
    vec4(1.529238, -0.402275, -0.210526, 0.196434),
    vec4(1.24123, 0.373399, -0.210526, 0.08269),
    vec4(0.633827, 0.58125, -0.210526, 0.191698),
    vec4(-1.259143, -0.543412, -0.210526, 0.194542),
    vec4(1.351408, 0.2218, -0.210526, 0.200527),
    vec4(-0.441906, 0.171769, -0.210526, 0.111036),
    vec4(1.673057, -0.45086, -0.210526, 0.126782),
    vec4(-1.807955, -0.958848, -0.210526, 0.186337),
    vec4(1.503385, -0.747309, -0.210526, 0.143251),
    vec4(-1.041963, -0.934889, -0.210526, 0.091328),
    vec4(-1.454547, 0.150127, -0.210526, 0.201309),
    vec4(1.039608, 0.629324, -0.210526, 0.077038),
    vec4(0.035821, 0.743548, 0.355034, 0.02146),
    vec4(0.005083, 0.726997, 0.354911, 0.02785),
    vec4(-0.101683, 0.522224, 0.340732, 0.006268),
    vec4(-0.035745, 0.537126, 0.332634, 0.011079),
    vec4(-0.152353, 0.247367, 0.302638, 0.012977),
    vec4(-0.063713, 0.751772, 0.353629, 0.011207),
    vec4(-0.174153, 0.317957, 0.347155, 0.009206),
    vec4(-0.118886, 0.48452, 0.320494, 0.007013),
    vec4(0.008543, 0.634364, 0.318942, 0.023677),
    vec4(-0.133738, 0.53394, 0.310791, 0.013457),
    vec4(-0.141914, 0.571103, 0.310909, 0.016459),
    vec4(-0.108297, 0.577647, 0.34556, 0.022973),
    vec4(-0.1911, 0.433498, 0.308422, 0.004921),
    vec4(-0.164865, 0.296766, 0.323514, 0.027314),
    vec4(-0.059062, 0.659663, 0.319599, 0.008703),
    vec4(-0.056308, 0.45629, 0.297988, 0.02653),
    vec4(-0.248781, 0.28221, 0.341332, 0.010337),
    vec4(-0.140408, 0.426675, 0.313998, 0.010189),
    vec4(-0.239461, 0.351723, 0.322905, 0.006915),
    vec4(-0.254461, 0.241226, 0.351813, 0.018639),
    vec4(-0.000585, 0.575648, 0.314147, 0.027418),
    vec4(-0.067349, 0.426513, 0.310036, 0.026824),
    vec4(-0.010255, 0.614877, 0.319624, 0.020339),
    vec4(-0.28298, 0.206519, 0.325226, 0.006855),
    vec4(-0.036528, 0.510166, 0.316861, 0.006375),
    vec4(-0.085961, 0.400222, 0.331747, 0.015558),
    vec4(-0.052273, 0.736981, 0.325254, 0.007969),
    vec4(-0.09833, 0.502931, 0.336473, 0.012523),
    vec4(-0.198852, 0.316792, 0.355189, 0.020201),
    vec4(0.078007, 0.767303, 0.320224, 0.010034),
    vec4(-0.111079, 0.318998, 0.315457, 0.008741),
    vec4(-0.179284, 0.434691, 0.349317, 0.019228),
    vec4(-0.183853, 0.41628, 0.32763, 0.01242),
    vec4(-0.200972, 0.342165, 0.305942, 0.008761),
    vec4(-0.048299, 0.735051, 0.347623, 0.013887),
    vec4(0.052354, 0.718911, 0.332325, 0.007078),
    vec4(-0.055232, 0.588191, 0.342706, 0.014317),
    vec4(-0.154424, 0.463579, 0.300297, 0.0291),
    vec4(-0.159556, 0.253183, 0.339178, 0.007776),
    vec4(-0.120162, 0.474658, 0.351701, 0.021251),
    vec4(-0.183677, 0.326228, 0.307253, 0.018625),
    vec4(-0.07742, 0.540539, 0.340518, 0.020103),
    vec4(-0.104411, 0.367347, 0.323574, 0.020083)
);

const vec4 FINISH[193] = vec4[193](
    vec4(1.088269, 0.624702, 8.0, 1.0),
    vec4(0.906451, 2.182974, 1.0, 1.0),
    vec4(1.07004, 0.144126, 1.0, 1.0),
    vec4(0.913413, 0.231037, 0.0, 1.0),
    vec4(1.095232, 1.474152, 8.0, 1.0),
    vec4(1.247875, 1.531556, 1.0, 1.0),
    vec4(1.224643, 1.050579, 4.0, 1.0),
    vec4(1.209149, 1.987535, 2.0, 1.0),
    vec4(0.880521, 0.27165, 1.0, 1.0),
    vec4(1.110269, 0.328713, 0.0, 1.0),
    vec4(0.995345, 0.507532, 6.0, 1.0),
    vec4(0.89266, 0.635928, 6.0, 1.0),
    vec4(1.179, 2.662749, 8.0, 1.0),
    vec4(0.880198, 0.749143, 4.0, 1.0),
    vec4(1.019881, 0.090693, 1.0, 1.0),
    vec4(1.195204, 0.840288, 8.0, 1.0),
    vec4(1.218981, 0.839188, 1.0, 1.0),
    vec4(0.965702, 1.133631, 0.0, 1.0),
    vec4(1.240268, 2.520859, 8.0, 1.0),
    vec4(1.092463, 2.136623, 8.0, 1.0),
    vec4(1.167046, 2.930864, 5.0, 1.0),
    vec4(0.942585, 2.134416, 6.0, 1.0),
    vec4(1.218835, 0.256217, 2.0, 1.0),
    vec4(1.04922, 1.252329, 8.0, 1.0),
    vec4(1.04624, 0.923592, 8.0, 1.0),
    vec4(1.191709, 0.538971, 9.0, 1.0),
    vec4(1.132344, 0.809106, 2.0, 1.0),
    vec4(1.138369, 0.411557, 2.0, 1.0),
    vec4(1.137933, 1.663617, 4.0, 1.0),
    vec4(1.107203, 1.074738, 6.0, 1.0),
    vec4(0.945235, 0.37392, 2.0, 1.0),
    vec4(1.076494, 0.325554, 2.0, 1.0),
    vec4(1.149412, 1.184746, 4.0, 1.0),
    vec4(0.923235, 1.375187, 9.0, 1.0),
    vec4(1.220379, 0.916628, 0.0, 1.0),
    vec4(1.186178, 1.163671, 1.0, 1.0),
    vec4(1.159519, 1.249032, 6.0, 1.0),
    vec4(1.024117, 0.795912, 6.0, 1.0),
    vec4(1.073607, 2.346042, 9.0, 1.0),
    vec4(1.166921, 0.14232, 1.0, 1.0),
    vec4(1.192804, 1.679162, 0.0, 1.0),
    vec4(1.121598, 0.235977, 9.0, 1.0),
    vec4(0.914254, 1.275789, 0.0, 1.0),
    vec4(0.940698, 2.368247, 6.0, 1.0),
    vec4(0.934363, 1.396058, 9.0, 1.0),
    vec4(1.22071, 0.560482, 1.0, 1.0),
    vec4(1.085685, 0.77097, 4.0, 1.0),
    vec4(1.21787, 2.303571, 1.0, 1.0),
    vec4(1.1372, 2.478903, 4.0, 1.0),
    vec4(1.21273, 2.295917, 8.0, 1.0),
    vec4(1.234484, 2.245561, 6.0, 1.0),
    vec4(1.143528, 1.30793, 8.0, 1.0),
    vec4(1.051161, 2.24848, 4.0, 1.0),
    vec4(1.194081, 0.460588, 2.0, 1.0),
    vec4(1.234699, 0.472215, 4.0, 1.0),
    vec4(0.890058, 1.604065, 9.0, 1.0),
    vec4(0.978407, 1.57518, 1.0, 1.0),
    vec4(0.96967, 1.512708, 4.0, 1.0),
    vec4(1.038012, 1.428367, 0.0, 1.0),
    vec4(0.946159, 2.579413, 1.0, 1.0),
    vec4(1.013392, 1.715503, 1.0, 1.0),
    vec4(1.230952, 2.785697, 1.0, 1.0),
    vec4(1.046391, 2.239935, 9.0, 1.0),
    vec4(1.226514, 2.426883, 0.0, 1.0),
    vec4(1.249602, 0.085734, 4.0, 1.0),
    vec4(0.859606, 1.635946, 1.0, 1.0),
    vec4(1.119137, 0.476684, 8.0, 1.0),
    vec4(0.95162, 2.357645, 1.0, 1.0),
    vec4(1.04529, 2.955184, 1.0, 1.0),
    vec4(0.952441, 2.7138, 2.0, 1.0),
    vec4(0.923421, 2.518823, 1.0, 1.0),
    vec4(1.023526, 1.867236, 4.0, 1.0),
    vec4(0.865602, 1.23888, 4.0, 1.0),
    vec4(0.936341, 2.969686, 4.0, 1.0),
    vec4(1.086412, 0.725916, 1.0, 1.0),
    vec4(1.150817, 0.116107, 4.0, 1.0),
    vec4(1.095454, 2.21729, 5.0, 1.0),
    vec4(0.913031, 2.445336, 0.0, 1.0),
    vec4(0.978055, 2.45978, 2.0, 1.0),
    vec4(1.167909, 0.044118, 2.0, 1.0),
    vec4(1.011515, 1.432763, 1.0, 1.0),
    vec4(1.023315, 1.473417, 9.0, 1.0),
    vec4(1.102961, 0.398351, 5.0, 1.0),
    vec4(1.149082, 0.421812, 8.0, 1.0),
    vec4(0.954802, 2.79394, 1.0, 1.0),
    vec4(1.236457, 1.837688, 1.0, 1.0),
    vec4(0.937102, 0.878769, 1.0, 1.0),
    vec4(1.043572, 1.273093, 8.0, 1.0),
    vec4(0.980509, 2.39212, 6.0, 1.0),
    vec4(1.174942, 1.603569, 0.0, 1.0),
    vec4(1.239891, 2.775384, 9.0, 1.0),
    vec4(1.171972, 0.433915, 4.0, 1.0),
    vec4(0.975122, 0.468786, 9.0, 1.0),
    vec4(1.040969, 0.864638, 0.0, 1.0),
    vec4(1.181459, 0.106163, 9.0, 1.0),
    vec4(0.98851, 2.87006, 5.0, 1.0),
    vec4(1.234159, 2.934948, 1.0, 1.0),
    vec4(0.857201, 0.798179, 4.0, 1.0),
    vec4(0.931976, 1.167105, 4.0, 1.0),
    vec4(0.888847, 1.463288, 0.0, 1.0),
    vec4(1.134981, 2.661172, 1.0, 1.0),
    vec4(1.147919, 1.191905, 4.0, 1.0),
    vec4(1.215223, 1.849262, 9.0, 1.0),
    vec4(1.249709, 1.079399, 9.0, 1.0),
    vec4(0.889687, 1.831235, 5.0, 1.0),
    vec4(1.080559, 2.456764, 1.0, 1.0),
    vec4(1.248321, 1.940955, 1.0, 1.0),
    vec4(1.016364, 2.23466, 8.0, 1.0),
    vec4(1.141303, 0.600322, 4.0, 1.0),
    vec4(0.882404, 0.069794, 1.0, 1.0),
    vec4(1.067276, 1.703591, 0.0, 1.0),
    vec4(1.188174, 0.879491, 4.0, 1.0),
    vec4(0.950974, 1.994316, 5.0, 1.0),
    vec4(1.049348, 2.968476, 4.0, 1.0),
    vec4(1.1, 0.2, 2.0, 1.0),
    vec4(1.1, 0.2, 2.0, 1.0),
    vec4(1.1, 0.2, 4.0, 1.0),
    vec4(1.1, 0.2, 1.0, 1.0),
    vec4(1.1, 0.2, 0.0, 1.0),
    vec4(1.1, 0.2, 2.0, 1.0),
    vec4(1.1, 0.2, 1.0, 1.0),
    vec4(1.1, 0.2, 1.0, 1.0),
    vec4(1.1, 0.2, 0.0, 1.0),
    vec4(1.1, 0.2, 8.0, 1.0),
    vec4(1.1, 0.2, 8.0, 1.0),
    vec4(1.1, 0.2, 4.0, 1.0),
    vec4(1.1, 0.2, 2.0, 1.0),
    vec4(1.1, 0.2, 1.0, 1.0),
    vec4(1.1, 0.2, 1.0, 1.0),
    vec4(1.1, 0.2, 2.0, 1.0),
    vec4(1.1, 0.2, 2.0, 1.0),
    vec4(1.1, 0.2, 4.0, 1.0),
    vec4(1.1, 0.2, 1.0, 1.0),
    vec4(1.1, 0.2, 2.0, 1.0),
    vec4(1.1, 0.2, 2.0, 1.0),
    vec4(1.1, 0.2, 1.0, 1.0),
    vec4(1.1, 0.2, 1.0, 1.0),
    vec4(1.1, 0.2, 4.0, 1.0),
    vec4(1.1, 0.2, 0.0, 1.0),
    vec4(1.1, 0.2, 8.0, 1.0),
    vec4(1.1, 0.2, 2.0, 1.0),
    vec4(1.1, 0.2, 0.0, 1.0),
    vec4(1.1, 0.2, 1.0, 1.0),
    vec4(1.1, 0.2, 1.0, 1.0),
    vec4(1.1, 0.2, 1.0, 1.0),
    vec4(1.1, 0.2, 4.0, 1.0),
    vec4(1.1, 0.2, 2.0, 1.0),
    vec4(1.1, 0.2, 4.0, 1.0),
    vec4(1.1, 0.2, 8.0, 1.0),
    vec4(1.1, 0.2, 2.0, 1.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 2.0, 0.0),
    vec4(1.0, 0.0, 3.0, 0.0),
    vec4(1.0, 0.0, 4.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 5.0, 0.0),
    vec4(1.0, 0.0, 3.0, 0.0),
    vec4(1.0, 0.0, 9.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 3.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 8.0, 0.0),
    vec4(1.0, 0.0, 5.0, 0.0),
    vec4(1.0, 0.0, 4.0, 0.0),
    vec4(1.0, 0.0, 9.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 2.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 5.0, 0.0),
    vec4(1.0, 0.0, 5.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 5.0, 0.0),
    vec4(1.0, 0.0, 5.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 5.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 9.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 8.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 3.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 1.0, 0.0),
    vec4(1.0, 0.0, 8.0, 0.0)
);

vec2 turn(vec2 p, float a) {
    return cos(a) * p + sin(a) * vec2(-p.y, p.x);
}

vec3 rig(vec3 v) {
    return vec3(dot(viewMatrix[0].xyz, v), dot(viewMatrix[1].xyz, v), dot(viewMatrix[2].xyz, v));
}

// Fold successive bands of syrup back into the previous pour.
vec2 pour(vec2 p, float wave) {
    vec2 q = p;
    for (int j = 0; j < 4; j++) {
        float k = float(j) * 1.51;
        vec2 d = sin(q.yx * 2.37 + vec2(k, -k) + 1.12 * sin(q * 1.4 + vec2(wave)));
        q = turn(q + d * (0.32 + 0.16 * swirl), 0.83);
    }
    return q;
}

float oval(vec2 p, vec2 c, vec2 r) {
    float d = length((p-c)/r);
    return 1.0-smoothstep(0.94,1.04,d);
}


// Trap flecks and bubbles between the colored core and a clear outer shell.
vec3 sugarGlass(vec3 body, vec3 direction, vec3 n, vec3 surfacePoint, vec3 motif, float wave, float spin, float glaze) {
    vec3 bounce = reflect(direction,n);
    float facing = clamp(-dot(n,direction),0.0,1.0);
    float frost = (1.0-facing)*(1.0-facing);
    vec3 bent = refract(direction,n,0.72);
    vec3 backing = surfacePoint+bent*(0.59+0.81*facing);
    vec2 glazeUV = turn(backing.xy+vec2(0.29,-0.51)*backing.z,spin*0.52);
    vec2 fold = pour(glazeUV*2.72, wave);
    float lip = sin(4.3*fold.x-2.8*fold.y+sin(5.0*fold.y));
    float fine = cos(15.2*fold.x+3.1*fold.y+lip*3.3);
    vec3 syrup = mix(vec3(0.02,0.32,0.72),vec3(0.86,0.06,0.28),smoothstep(-0.8,0.56,lip));
    syrup = mix(syrup,motif,0.58+0.07*fine);
    float backlight = smoothstep(0.05,0.98,-n.y+0.20*sin(fold.x));
    vec3 tint = mix(body,body*vec3(0.80,0.66,0.78)+syrup*0.46,0.66*backlight);
    tint += body*vec3(0.30,0.22,0.24)*backlight*smoothstep(-0.2,0.9,lip);
    vec2 uv = (surfacePoint.xy+surfacePoint.z*vec2(0.16,0.18)+bent.xy*0.16)*12.1+vec2(spin);
    vec2 cell = floor(uv);
    vec2 salt = fract(cell*vec2(0.303,0.639)+cell.yx*vec2(0.825,0.172));
    float seed = fract(dot(salt,salt.yx+vec2(3.76,7.01)));
    vec2 v = fract(uv)-vec2(0.25)-salt*0.50;
    float size = 0.11+0.157*seed;
    float r = length(v)/size;
    float sparkle = (1.0-smoothstep(0.09,0.62,length(v/size+vec2(0.28,-0.42))));
    float bubble = smoothstep(0.51,0.83,r)*(1.0-smoothstep(0.82,1.13,r));
    float fleck = smoothstep(0.81,0.96,seed)*smoothstep(0.19,0.58,facing);
    tint += vec3(1.0,0.76,0.66)*fleck*(0.43*sparkle+0.19*bubble);
    tint *= 1.0-0.34*fleck*(1.0-smoothstep(0.36,0.89,r));
    vec2 pane = turn(bounce.xy-vec2(-0.39,0.67),0.35);
    float light = (1.0-smoothstep(0.80,1.16,length(pane*vec2(1.7,3.9))))*smoothstep(0.1,0.53,bounce.z);
    float ribbon = 1.0-smoothstep(0.0,0.42,abs(bounce.y+0.28+0.16*bounce.x));
    tint += glaze*(vec3(0.95,0.94,0.98)*light*0.86+vec3(0.97,0.47,0.61)*ribbon*0.09+frost*0.21);
    return tint;
}

// A continuous helix of layered fondant. The pitch is shared by the
// raised seam, the color bands and the molded sweets on the surface.
float sheet(vec3 pos, float pitch, float offset) {
    float a = pos.y*6.28318530718/pitch-offset;
    float bend = 0.079*sin(a+0.18);
    vec2 p = pos.xz-vec2(bend,0.08*cos(a));
    vec2 rolled = turn(p,a);
    float radius = 0.367+0.063*cos(2.0*a-0.42)+0.028*sin(a);
    vec2 uv = vec2(rolled.x,rolled.y*1.42);
    float lathe = rolled.x/max(0.07,length(rolled));
    float lobe = 0.023*sin(lathe*12.0+sin(3.0*a))+0.008*cos(20.0*lathe-a);
    float shell = length(uv)-radius-lobe-0.051*abs(rolled.x)/max(0.05,radius);
    float y = (fract(a/6.28318530718+0.5)-0.5)*2.2;
    vec3 cone = vec3(pos.x+0.174-0.29*y,(y-0.575)*0.581,pos.z-0.269);
    float hollow = length(cone*vec3(1.12,0.92,0.83))-0.223;
    float opening = cone.z-0.026-0.51*cone.x+0.032*sin(8.5*cone.y);
    float curl = max(abs(hollow)-0.033,opening);
    hollow = min(hollow,length(cone.xy)-0.173);
    shell = max(shell,min(-hollow,cone.z+0.16));
    // Round the join at the lip so grazing rays see the continuous glaze.
    float overlap = max(0.044-abs(shell-curl),0.0);
    shell = min(shell,curl)-overlap*overlap/0.176;
    float centerY = -0.327+1.03*pos.x*pos.x+0.092*pos.x;
    float taper = smoothstep(-0.19,0.434,pos.x);
    float horn = length(vec2(y-centerY,pos.z-0.327+0.56*pos.x*pos.x));
    horn -= 0.094-0.080*taper;
    horn = max(horn,abs(pos.x+0.042)-0.453);
    vec3 egg = vec3(pos.x-0.071,(y+0.703)*0.86,pos.z-0.18);
    float base = length(egg)-0.312;
    return min(min(base,horn),shell)*0.39;
}

vec3 twist(vec3 pos, vec3 ray, float pitch, float offset) {
    vec3 dx = vec3(0.006,0.0,0.0);
    vec3 lower = vec3(sheet(pos-dx,pitch,offset),sheet(pos-dx.zxy,pitch,offset),sheet(pos-dx.yzx,pitch,offset));
    vec3 n = normalize(vec3(sheet(pos+dx,pitch,offset),sheet(pos+dx.zxy,pitch,offset),sheet(pos+dx.yzx,pitch,offset))-lower);
    float a = pos.y*6.28318530718/pitch-offset;
    vec2 p = pos.xz-vec2(0.079*sin(a+0.18),0.08*cos(a));
    vec2 q = normalize(turn(p,a));
    vec2 f = pour(vec2(q.x*1.72,q.y*1.45+sin(a)),offset);
    float ridge = q.x+0.043*sin(3.7*f.y+sin(a));
    vec3 base = mix(vec3(0.99,0.36,0.68),vec3(0.14,0.065,0.34),smoothstep(-0.73,0.96,ridge));
    float gold = smoothstep(0.51,0.56,ridge)*(1.0-smoothstep(0.88,0.90,ridge));
    float pool = smoothstep(-0.37,-0.32,ridge)*(1.0-smoothstep(-0.27,-0.22,ridge));
    float belt = 1.0-smoothstep(0.35,0.47,q.y);
    base = mix(base,vec3(0.02,0.81,0.94),belt*0.26+0.72*smoothstep(0.01,0.08,ridge)*(1.0-smoothstep(0.38,0.45,ridge)));
    base = mix(base,vec3(1.0,0.55,0.047),max(0.94*gold,0.71*pool));
    float edge = exp(-115.0*abs(ridge-0.54))+exp(-90.0*abs(ridge+0.24));
    vec2 heart = vec2((pos.x+0.069)*6.24,fract((a+3.21)/6.28318530718)-0.5);
    heart.y *= 12.5;
    heart = turn(heart,-0.37);
    vec2 h = vec2(heart.x,heart.y+0.12-0.52*sqrt(abs(heart.x)));
    float d = length(h)-0.83;
    float star = length(vec2(pos.x-0.209,heart.y*0.06-0.27))-
        0.046-0.012*cos(5.0*atan(heart.y*0.06-0.27,pos.x-0.209));
    if (star*11.0 < d) {
        h = vec2((pos.x-0.209)*15.0,(heart.y*0.06-0.27)*15.0);
        d = star*11.0;
    }
    base *= 1.0-0.49*(1.0-smoothstep(0.0,0.095,abs(d)));
    if (d<0.0 && pos.z>0.0) {
        edge = 0.0;
        vec2 lobe = turn(h,0.37);
        float lip = smoothstep(-0.26,0.0,d);
        n = normalize(vec3(lobe*(0.77+0.54*lip),0.96-0.43*lip)+n*0.04);
        base = mix(vec3(0.79,0.027,0.28),vec3(1.0,0.39,0.63),smoothstep(-0.70,0.46,h.y))*(1.0-0.17*lip);
    }
    if (dot(n,ray) > 0.0) { n = -n; }
    float height = (fract(a/6.28318530718+0.5)-0.5)*2.2;
    vec3 cup = vec3(pos.x+0.174-0.29*height,(height-0.575)*0.581,pos.z-0.269);
    float shellMask = (1.0-smoothstep(0.212,0.292,length(cup.xy)))*smoothstep(-0.23,-0.02,cup.z);
    float eggDistance = length(vec3(pos.x-0.071,(height+0.703)*0.86,pos.z-0.18))-0.312;
    float eggMask = 1.0-smoothstep(0.0019,0.009,abs(eggDistance));
    if (eggMask>0.0) {
        float reef = height+pos.x*0.64+0.07*sin(9.0*pos.x);
        float bands = 0.5+0.5*sin(20.0*reef);
        vec3 blue = mix(vec3(0.023,0.37,0.69),vec3(0.066,0.93,0.97),0.17+0.83*bands);
        base = mix(base,blue,eggMask);
        base = mix(base,vec3(0.99,0.43,0.086),eggMask*smoothstep(0.88,0.96,bands));
        n = normalize(n+vec3(0.14,0.21,0.08)*eggMask*cos(20.0*reef));
    }
    float cut = height+0.327-1.03*pos.x*pos.x-0.092*pos.x;
    float hornDistance = length(vec2(cut,pos.z-0.327+0.56*pos.x*pos.x))-(0.094-0.080*smoothstep(-0.19,0.434,pos.x));
    float hornMask = 1.0-smoothstep(0.002,0.011,abs(max(hornDistance,abs(pos.x+0.042)-0.453)));
    if (hornMask>0.0) {
        base = mix(base,mix(vec3(0.98,0.31,0.03),vec3(1.0,0.82,0.12),smoothstep(-0.072,0.06,cut)),hornMask);
    }
    shellMask *= smoothstep(0.17,0.32,height)*(1.0-smoothstep(0.78,0.99,height))*smoothstep(0.0,0.06,d);
    if (shellMask>0.0) {
        float depth = pos.z+0.32*pos.x;
        base = mix(base,mix(vec3(0.71,0.047,0.28),vec3(1.0,0.59,0.77),smoothstep(0.055,0.43,depth)),shellMask);
        base = mix(base,vec3(1.0,0.67,0.14),shellMask*smoothstep(0.13,0.166,pos.x-0.21*height));
    }
    float frosting = smoothstep(-0.24,0.61,cut)*smoothstep(0.22,0.41,pos.z);
    base += vec3(0.058,0.023,0.01)*frosting*(1.0-smoothstep(0.71,1.04,abs(height)));
    float inlay = (1.0-max(eggMask,hornMask))*smoothstep(0.011,0.16,d)*(1.0-shellMask);
    float nearFold = smoothstep(-0.52,-0.24,height)*(1.0-smoothstep(-0.24,-0.14,height));
    base *= 1.0-0.36*nearFold*eggMask;
    edge *= inlay;
    n = normalize(n+0.16*edge*vec3(-q.y,-0.49,q.x)+vec3(0.031*inlay*swirl*sin(8.0*f.x)));
    float filigree = sin(a+f.y*3.87+q.y*17.2);
    float pearl = smoothstep(0.81,0.95,cos(f.x*2.83+3.0*q.x+offset))*smoothstep(0.77,0.96,filigree);
    base = mix(base,vec3(0.99,0.15,0.47),pearl*0.48*inlay);
    n = normalize(n+vec3(q.x,0.52,q.y)*inlay*(0.034*filigree+0.27*pearl));
    float key = dot(n,normalize(vec3(-0.44,0.8,0.39)));
    vec3 r = reflect(ray,n);
    vec3 coat = base*mix(vec3(0.28,0.21,0.57),vec3(1.1,1.09,1.04),smoothstep(-0.66,0.67,key));
    float windowLight = smoothstep(0.79,0.91,dot(r,normalize(vec3(-0.39,0.66,0.41))));
    float edgeLight = 1.0-smoothstep(0.0,0.047,abs(r.z-0.22));
    float rim = pow(1.0-clamp(dot(-ray,n),0.0,1.0),2.0);
    coat += gloss*vec3(1.0,0.79,0.89)*(0.21*windowLight+0.014*edgeLight*max(r.y,0.0)+0.31*rim+0.13*edge);
    float lamp = dot(r,normalize(vec3(-0.44,0.54,0.87)));
    float glint = smoothstep(0.80,0.94,lamp);
    coat += gloss*(0.15*glint+0.17*smoothstep(0.91,0.995,lamp))*vec3(0.92,0.97,1.0);
    coat += vec3(0.058,0.012,0.044)*(1.0-key);
    vec3 crest = max(vec3(0.0),coat-0.81);
    return coat-crest*crest/(crest+vec3(0.21));
}


vec3 lacquer(vec3 n0, vec3 rd, vec3 subject, float kind, float wave, float phase, float skin) {
    vec3 n = n0;
    vec3 q = vec3(turn(n.xy, phase), n.z);
    vec2 f = pour(q.xy * 2.8 + q.z * vec2(0.21, 0.38) + vec2(phase * 0.27,0.0), wave);
    vec2 roll = vec2(sin(f.x * 2.15 + 1.15 * cos(f.y * 3.2) + wave), cos(f.y * 2.43 + 0.75 * f.x));
    float vein = 0.51 * roll.x + 0.45 * roll.y + 0.09 * sin(6.0 * f.x - f.y);
    float slope = 1.0 - smoothstep(0.01, 0.21, abs(vein - 0.185));
    float lip = 1.0 - smoothstep(0.01, 0.13, abs(vein - 0.24));
    vec3 pigment = TINTS[int(kind)];
    float v = 0.5+0.5*vein;
    float l = 0.5+0.5*roll.y;
    vec3 candy = mix(TINTS[0],TINTS[4],smoothstep(0.22,0.48,v));
    candy = mix(candy,TINTS[3],smoothstep(0.57,0.92,l));
    candy = mix(candy,TINTS[7],smoothstep(0.70,0.93,v));
    float pourAmount = 0.0;
    if (skin==1.0) { pourAmount = 0.24+0.55*smoothstep(-0.1,0.68,subject.x-subject.y+0.4*l); }
    if (skin==2.0) { pourAmount = 0.85*smoothstep(-0.10,0.0,-subject.y+0.46*v-0.29); }
    if (skin==3.0) { pourAmount = 0.95*smoothstep(0.42,0.62,0.5+0.5*sin(10.0*subject.y+subject.x+1.5*subject.z)); }
    if (skin==4.0) {
        float ring = length(subject.xy+vec2(0.21,-0.32));
        pourAmount = 0.89*smoothstep(0.31,0.35,ring)*(1.0-smoothstep(0.63,0.67,ring));
        pigment = mix(pigment,TINTS[4],1.0-smoothstep(0.12,0.18,ring));
    }
    if (skin==5.0) { pourAmount = 0.64+0.32*v; }
    if (skin==6.0) { pourAmount = smoothstep(0.53,0.57,subject.y+0.16*cos(9.0*subject.x)); }
    pigment = mix(pigment,candy,pourAmount);
    pigment += vec3(0.41,0.21,0.20)*smoothstep(0.81,0.93,v)*smoothstep(0.8,0.91,l)*pourAmount;
    n = normalize(n+swirl*vec3(v-0.5,l-0.5,lip-0.3)*(0.023+pourAmount*0.35));

    vec3 light = normalize(vec3(-0.71, 0.74, 0.28));
    float key = dot(n, light);
    float rim = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.2);
    vec3 bounce = vec3(0.51, 0.02, 0.39);
    if (kind == 2.0) { bounce = vec3(0.98, 0.23, 0.13); }
    vec3 col = mix(pigment * vec3(0.44, 0.34, 0.58) + vec3(0.1, 0.02, 0.10), pigment, smoothstep(-0.72, 0.50, key));
    col += vec3(0.325, 0.225, 0.136) * smoothstep(0.0, 1.0, key);
    col = mix(col, bounce, 0.76 * smoothstep(0.55, 1.0, -n.y));
    vec3 r = reflect(rd, n);
    vec2 pane = turn(vec2(dot(r, vec3(0.71, 0.71, 0.0)), r.z - 0.37), 0.16);
    float box = length(max(abs(pane * vec2(0.55, 1.0)) - vec2(0.086, 0.078), vec2(0.0)));
    float sheen = 1.0 - smoothstep(0.07, 0.21, box);
    sheen *= smoothstep(0.2, 0.65, dot(r, light));
    float line = 1.0 - smoothstep(0.0, 0.30, abs(r.z + 0.56 + 0.05 * vein));
    col += gloss * (sheen * vec3(0.39, 0.48, 0.61) + vec3(0.17, 0.13, 0.15) * line * max(key, 0.0));
    col += gloss * (0.18 * rim + smoothstep(0.35, 1.0, -r.y) * (0.105 + 0.05 * vein)) * vec3(1.0, 0.39, 0.73);
    float under = smoothstep(0.45, 1.0, -n.y + 0.15 * vein);
    vec3 edge = mix(vec3(0.18, 0.50, 0.95), vec3(0.99, 0.28, 0.31), smoothstep(-0.6, 0.15, sin(phase + r.x * 3.0 + vein)));
    col = mix(col, edge, gloss * (0.47 * under + 0.43 * rim));
    col += gloss * 0.24 * smoothstep(0.6, 1.0, key) * vec3(0.47,0.62,0.95);
    if (kind == 2.0) {
        col = mix(col, vec3(1.0, 0.61, 0.62), 0.61 * smoothstep(0.34, 1.02, -n.y + n.x * 0.34));
    }
    if (skin > 0.5 && skin < 7.0) {
        float edgeLight = smoothstep(0.32, 0.9, dot(n, light));
        col = col * 0.92 + vec3(0.74, 0.68, 0.93) * gloss * edgeLight * lip * 0.62;
    }
    float shell = 0.52;
    if (skin>=7.0) { shell = 0.88*smoothstep(0.47,0.87,length(subject.xy)); }
    col = mix(col,sugarGlass(col,rd,n,subject,candy,wave,phase,gloss),shell);
    col += gloss*vec3(0.52,0.38,0.43)*pow(max(0.0,dot(light,r)),9.0);
    return col;
}

vec3 paint(vec2 coord) {
    vec2 uv = turn((2.0*coord-resolution)/(resolution.y*zoom),rotation*0.01745329252);
    vec3 eye = rig(-viewMatrix[3].xyz)*0.8;
    vec3 ray = rig(normalize(vec3(uv*(viewTanHalfFov/0.57735026919),-4.0)));
    float cycle = fract(time);
    if (motion <= 0.0) { cycle = 0.0; }
    float wave = 6.28318530718*cycle;
    float nearest = 40.0;
    float behind = 41.0;
    vec3 normal = vec3(0.0);
    vec3 subject = vec3(0.0);
    float tone = -1.0;
    float skinId = 0.0;
    float seed = 0.0;
    float shadow = 1.0;
    float rings = 0.0;
    float depth = 0.0;
    float pitch = 1.68+0.72*motion;
    float b = dot(eye.xz,ray.xz);
    float m = max(1.0e-10,dot(ray.xz,ray.xz));
    float disc = b*b-m*(dot(eye.xz,eye.xz)-0.58);
    if (disc > 0.0) {
        float start = max(0.0,(-b-sqrt(disc))/m);
        float endDist = min(18.0,(-b+sqrt(disc))/m);
        for (int j = 0; j<133; j++) {
            if (start>endDist) { break; }
            float gap = abs(sheet(eye+start*ray,pitch,wave));
            if (gap<0.00049) { nearest=start; break; }
            start += gap;
        }
    }
    for (int i = 0; i < 193; i++) {
        vec4 bead = FORMS[i];
        vec4 info = FINISH[i];
        vec3 center = bead.xyz;
        float radius = bead.w;
        vec2 offset = center.xz-eye.xz;
        float edge = radius*max(1.0,info.x);
        float miss = offset.x*ray.z-offset.y*ray.x;
        if (miss*miss>edge*edge*dot(ray.xz,ray.xz)) { continue; }
        float copies = 1.0;
        float stride = 0.0;
        center.y += pitch*cycle;
        float cap = max(1.0,info.x)*radius;
        float axis = dot(center.xz-eye.xz,ray.xz)/m;
        float height = eye.y+axis*ray.y-center.y;
        if (pitch*pitch*m>4.0*cap*cap) {
            center.y += pitch*floor(height/pitch+0.5);
        } else {
            // At a grazing angle the ray may pass through several cells.
            // Visit only the cells between cylinder entry and the last visible hit.
            vec2 closest = center.xz-eye.xz-ray.xz*axis;
            float discY = cap*cap-dot(closest,closest);
            if (discY<=0.0) { continue; }
            float sizeY = sqrt(discY/m);
            float startY = max(0.0,axis-sizeY);
            float stopY = min(nearest,axis+sizeY);
            if (startY>stopY) { continue; }
            float y0 = eye.y+ray.y*startY-center.y;
            float y1 = eye.y+ray.y*stopY-center.y;
            float low = ceil((min(y0,y1)-cap)/pitch);
            float high = floor((max(y0,y1)+cap)/pitch);
            if (ray.y<0.0) { center.y += high*pitch; }
            else { center.y += low*pitch; }
            copies = high-low+1.0;
            stride = sign(ray.y)*pitch;
        }
        if (copies == 1.0) {
            vec3 delta0 = center-eye;
            float along0 = dot(delta0,ray);
            vec3 sep = delta0-ray*along0;
            float envelope = radius*max(info.x,1.0);
            if (dot(sep,sep)>envelope*envelope || along0-envelope>nearest || along0+envelope<0.0) { continue; }
        }
        for (int lane = 0; lane < 26; lane++) {
            if (float(lane)>=copies) { break; }
            vec3 v = eye-center;
            v.y -= stride*float(lane);
            vec3 axes = vec3(1.0,info.x,0.97)*radius;
            vec3 o = vec3(turn(v.xy,-info.y),v.z)/axes;
            vec3 d = vec3(turn(ray.xy,-info.y),ray.z)/axes;
            float a = dot(d,d);
            float mid = -dot(o,d)/a;
            vec3 delta = o+d*mid;
            float span = 1.0-dot(delta,delta);
            if (span <= 0.0) { continue; }
            float halfChord = sqrt(span/a);
            if (mid-halfChord<=0.001) { halfChord = -halfChord; }
            float hit = mid-halfChord;
            if (hit <= 0.001) { continue; }
            behind = min(behind,max(hit,nearest));
            if (hit >= nearest) { continue; }
            nearest = hit;
            subject = delta-d*halfChord;
            vec3 grad = subject/axes;
            normal = sign(halfChord)*normalize(vec3(turn(grad.xy,info.y),grad.z));
            tone = info.z;
            skinId = info.w;
            seed = float(i)*2.81;
            depth = center.z;
            break;
        }
    }
    if (tone >= 0.0) {
        return lacquer(normal,ray,subject,tone,wave,seed,skinId)*(0.75+0.25*smoothstep(0.0,0.082,behind-nearest));
    }
    if (nearest<39.9) { return twist(eye+nearest*ray,ray,pitch,wave); }
    return mix(vec3(0.98,0.72,0.83),vec3(0.19,0.55,0.83),smoothstep(-0.1,0.23,ray.y));
}

void main() {
    fragColor = nmCompositeAlpha(vec4(paint(gl_FragCoord.xy), 1.0));
}
