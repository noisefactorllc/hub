@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> rotation: f32;
@group(0) @binding(4) var<uniform> motion: f32;
@group(0) @binding(5) var<uniform> swirl: f32;
@group(0) @binding(6) var<uniform> gloss: f32;
@group(0) @binding(7) var<uniform> alpha: f32;
@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(10) var inputTex: texture_2d<f32>;

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

const TINTS = array<vec3f, 17>(
    vec3f(0.015686, 0.819608, 0.92549),
    vec3f(1.0, 0.235294, 0.607843),
    vec3f(1.0, 0.729412, 0.031373),
    vec3f(0.984314, 0.345098, 0.098039),
    vec3f(1.0, 0.541176, 0.776471),
    vec3f(0.929412, 0.105882, 0.4),
    vec3f(0.839216, 0.172549, 0.741176),
    vec3f(0.12549, 0.160784, 0.682353),
    vec3f(0.576471, 0.145098, 0.745098),
    vec3f(1.0, 0.921569, 0.858824),
    vec3f(0.054902, 0.596078, 0.847059),
    vec3f(0.321569, 0.74902, 0.141176),
    vec3f(0.976471, 0.05098, 0.062745),
    vec3f(0.376471, 0.141176, 0.380392),
    vec3f(0.968627, 0.611765, 0.611765),
    vec3f(0.933333, 0.956863, 0.964706),
    vec3f(0.392157, 0.152941, 0.286275)
);

const FORMS = array<vec4f, 165>(
    vec4f(-0.159821, 0.923125, 0.113158, 0.1074),
    vec4f(0.019503, 0.832133, 0.047368, 0.054609),
    vec4f(-0.335184, 0.69884, 0.065789, 0.051766),
    vec4f(0.277497, 0.732176, 0.039474, 0.044295),
    vec4f(-0.299348, 0.513168, 0.060526, 0.067386),
    vec4f(-0.121464, 0.404027, 0.113158, 0.115071),
    vec4f(0.251506, 0.34124, 0.157895, 0.136496),
    vec4f(-0.048379, 0.138934, 0.228947, 0.188553),
    vec4f(-0.261516, -0.111892, 0.044737, 0.059849),
    vec4f(0.321137, -0.099796, 0.110526, 0.079325),
    vec4f(0.049662, -0.269955, 0.128947, 0.099323),
    vec4f(0.250272, -0.376056, 0.057895, 0.05965),
    vec4f(-0.222992, -0.527535, 0.126316, 0.11723),
    vec4f(0.095178, -0.675132, 0.142105, 0.134519),
    vec4f(0.34438, -0.826004, 0.136842, 0.116911),
    vec4f(-0.029984, -0.876066, 0.036842, 0.03911),
    vec4f(0.045829, 0.618476, 0.034041, 0.012503),
    vec4f(-0.366485, -0.250282, 0.019799, 0.022413),
    vec4f(-0.042211, 0.798322, 0.03514, 0.012944),
    vec4f(-0.225238, 0.565553, 0.02643, 0.015431),
    vec4f(0.410294, -0.025904, 0.045774, 0.030502),
    vec4f(0.290764, 0.630123, 0.02039, 0.029567),
    vec4f(-0.335466, 0.847419, 0.030353, 0.021093),
    vec4f(0.409813, -0.674216, 0.023596, 0.025659),
    vec4f(-0.358723, 0.159297, 0.042821, 0.029416),
    vec4f(-0.048481, 0.533246, 0.047082, 0.036312),
    vec4f(-0.39798, 0.967118, 0.014142, 0.023056),
    vec4f(0.335426, -0.573715, 0.007247, 0.010326),
    vec4f(-0.44966, 0.345043, 0.013761, 0.023187),
    vec4f(0.182102, -0.19815, 0.036813, 0.035941),
    vec4f(-0.433107, 0.190765, 0.026539, 0.015122),
    vec4f(0.365861, -0.367667, 0.03318, 0.030621),
    vec4f(0.148528, 0.259334, 0.018742, 0.009978),
    vec4f(-0.186613, -0.16485, 0.012259, 0.008059),
    vec4f(0.410932, -0.313117, 0.029254, 0.009178),
    vec4f(-0.436837, -0.837753, 0.023911, 0.038881),
    vec4f(-0.084258, 0.835676, 0.032201, 0.013055),
    vec4f(-0.422061, 0.815824, 0.019335, 0.013908),
    vec4f(0.13, 0.863057, 0.026742, 0.015973),
    vec4f(0.153776, -0.395659, 0.012937, 0.016357),
    vec4f(0.159406, 0.977668, 0.03785, 0.027839),
    vec4f(0.16758, -0.411567, 0.038946, 0.024287),
    vec4f(-0.125132, -0.41667, 0.043307, 0.026503),
    vec4f(-0.290208, 0.799478, 0.03073, 0.010969),
    vec4f(-0.310421, -0.959248, 0.031785, 0.037328),
    vec4f(0.16268, -0.085025, 0.028824, 0.022329),
    vec4f(0.096063, 0.405243, 0.038124, 0.022875),
    vec4f(0.410647, 0.841408, 0.017484, 0.013409),
    vec4f(0.119993, -0.001019, 0.031297, 0.011848),
    vec4f(0.128392, 0.030106, 0.041641, 0.035263),
    vec4f(-0.298388, 0.327535, 0.024468, 0.008552),
    vec4f(0.166793, -0.304235, 0.009226, 0.017284),
    vec4f(0.022732, 0.355811, 0.048957, 0.03839),
    vec4f(0.16145, -0.928944, 0.030574, 0.01354),
    vec4f(-0.220604, -0.707638, 0.037362, 0.019461),
    vec4f(0.291417, 0.214798, 0.020556, 0.017481),
    vec4f(-0.450638, -0.680727, 0.021759, 0.02212),
    vec4f(0.328676, -0.691268, 0.026508, 0.009319),
    vec4f(-0.276877, -0.760973, 0.009461, 0.009098),
    vec4f(0.335323, 0.207836, 0.031859, 0.026725),
    vec4f(-0.452454, 0.954106, 0.008232, 0.013286),
    vec4f(-0.039858, -0.443803, 0.019425, 0.03491),
    vec4f(0.251149, 0.00519, 0.008631, 0.014898),
    vec4f(0.239045, -0.795704, 0.023543, 0.017397),
    vec4f(-0.334889, -0.268256, 0.038405, 0.020655),
    vec4f(0.17418, 0.207247, 0.025494, 0.026479),
    vec4f(-0.312806, 0.912227, 0.034314, 0.023896),
    vec4f(-0.211532, 0.015068, 0.046197, 0.032589),
    vec4f(-0.397507, -0.646827, 0.037117, 0.036063),
    vec4f(-0.342666, -0.895031, 0.039706, 0.031763),
    vec4f(-0.02901, 0.639359, 0.021449, 0.022403),
    vec4f(-0.101449, 0.627639, 0.018621, 0.033915),
    vec4f(-0.109068, -0.333972, 0.007762, 0.015397),
    vec4f(0.252773, 0.59511, 0.031567, 0.035778),
    vec4f(-0.376293, 0.267635, 0.049428, 0.034526),
    vec4f(0.177057, 0.72178, 0.027279, 0.025427),
    vec4f(0.42042, 0.584622, 0.034715, 0.009915),
    vec4f(-0.252555, 0.725571, 0.028812, 0.022434),
    vec4f(-0.3704, 0.407978, 0.034193, 0.017259),
    vec4f(-0.182903, 0.790069, 0.03058, 0.033203),
    vec4f(-0.386829, 0.473876, 0.009555, 0.015909),
    vec4f(0.287808, 0.199181, 0.034301, 0.036521),
    vec4f(-0.432235, 0.451895, 0.047593, 0.032685),
    vec4f(-1.42341, -0.941121, 0.084989, 0.15328),
    vec4f(-1.393786, 0.305387, 0.09608, 0.170498),
    vec4f(-0.952544, -0.702545, 0.041695, 0.07978),
    vec4f(-1.017118, -0.390027, 0.023098, 0.040436),
    vec4f(-1.587421, 0.485123, 0.106657, 0.197044),
    vec4f(-1.392222, 0.771512, 0.044766, 0.069666),
    vec4f(-0.976392, -0.290483, 0.052365, 0.079205),
    vec4f(-0.872765, -0.384677, 0.120933, 0.213511),
    vec4f(-1.160444, -0.230245, 0.046045, 0.100386),
    vec4f(-0.65237, -0.098729, 0.108306, 0.188294),
    vec4f(-1.508386, 0.194594, 0.033272, 0.03956),
    vec4f(-1.490321, -0.266052, 0.049756, 0.056251),
    vec4f(-1.743351, 0.71101, 0.057696, 0.092122),
    vec4f(-0.875774, -0.153, 0.011859, 0.03823),
    vec4f(-1.268878, -0.70173, 0.049829, 0.089596),
    vec4f(-1.053594, -0.111504, 0.102519, 0.182377),
    vec4f(-1.717403, 0.089069, 0.065381, 0.110864),
    vec4f(-1.484484, 0.765414, 0.027135, 0.049366),
    vec4f(-1.742087, 0.745961, 0.125459, 0.184902),
    vec4f(-0.6721, 0.115156, 0.096322, 0.138976),
    vec4f(-0.866946, -0.771872, 0.037458, 0.073283),
    vec4f(-0.548809, 0.908135, 0.080408, 0.121841),
    vec4f(-1.867951, -0.471156, 0.121003, 0.191262),
    vec4f(-1.783964, -0.175234, 0.097302, 0.145429),
    vec4f(-0.626174, -0.78372, 0.119451, 0.209921),
    vec4f(-0.670622, 0.884784, 0.03009, 0.043469),
    vec4f(-1.783919, 0.253996, 0.059845, 0.098704),
    vec4f(-1.519936, 0.501108, 0.101148, 0.150638),
    vec4f(-1.51506, 0.351572, 0.054753, 0.077294),
    vec4f(-1.098604, -0.848282, 0.034105, 0.038056),
    vec4f(-1.712401, -0.790825, 0.089712, 0.159698),
    vec4f(-1.134082, -0.672989, 0.015989, 0.048237),
    vec4f(-0.950245, 0.532082, 0.076126, 0.137187),
    vec4f(-0.861785, 0.221751, 0.065637, 0.099403),
    vec4f(-1.53504, -0.486801, 0.142277, 0.203886),
    vec4f(-1.315437, 0.131455, 0.083462, 0.118053),
    vec4f(-0.705371, 0.886307, 0.064662, 0.130051),
    vec4f(-1.825608, 0.166249, 0.055381, 0.078722),
    vec4f(-1.486648, 0.863406, 0.033184, 0.060218),
    vec4f(-1.383011, -0.902969, 0.098478, 0.144564),
    vec4f(-0.976529, 0.973218, 0.084046, 0.113674),
    vec4f(1.725611, 0.78233, 0.111955, 0.180183),
    vec4f(1.196754, 0.702373, 0.044224, 0.085756),
    vec4f(1.185686, 0.762896, 0.02423, 0.062918),
    vec4f(1.369958, 0.149399, 0.077446, 0.136139),
    vec4f(1.844074, -0.859072, 0.118203, 0.204828),
    vec4f(1.55063, 0.820279, 0.073949, 0.1263),
    vec4f(0.967858, 0.122874, 0.032231, 0.07124),
    vec4f(1.464279, 0.103625, 0.141395, 0.204115),
    vec4f(1.453851, 0.548606, 0.066879, 0.116207),
    vec4f(1.733216, -0.588615, 0.068656, 0.106426),
    vec4f(0.842176, 0.139734, 0.075949, 0.137532),
    vec4f(1.655665, 0.512218, 0.109194, 0.174718),
    vec4f(0.71209, -0.480193, 0.109868, 0.173003),
    vec4f(0.675532, -0.433583, 0.087526, 0.130073),
    vec4f(0.660577, -0.734562, 0.086538, 0.164371),
    vec4f(0.860281, 0.263871, 0.079284, 0.147398),
    vec4f(0.564019, -0.796228, 0.121039, 0.213454),
    vec4f(0.870206, 0.83225, 0.065556, 0.09871),
    vec4f(1.085658, 0.107954, 0.042279, 0.075156),
    vec4f(1.762319, 0.807188, 0.059532, 0.074533),
    vec4f(1.947526, -0.634056, 0.03336, 0.057998),
    vec4f(0.903787, 0.459191, 0.025632, 0.053027),
    vec4f(1.055243, -0.46807, 0.07338, 0.142457),
    vec4f(1.575661, -0.833123, 0.126102, 0.180408),
    vec4f(1.658779, 0.753578, 0.120316, 0.212884),
    vec4f(1.748583, 0.40393, 0.062349, 0.080561),
    vec4f(1.106573, -0.46564, 0.071955, 0.098638),
    vec4f(0.93123, -0.091041, 0.117344, 0.168766),
    vec4f(1.495224, -0.791995, 0.028552, 0.052839),
    vec4f(1.253326, 0.688701, 0.059536, 0.115945),
    vec4f(0.860378, 0.472974, 0.106735, 0.167126),
    vec4f(1.458948, -0.162613, 0.118941, 0.18244),
    vec4f(1.186517, 0.435983, 0.05173, 0.107102),
    vec4f(1.200872, 0.029127, 0.035689, 0.076881),
    vec4f(1.603476, 0.113964, 0.111935, 0.187959),
    vec4f(1.453873, -0.884232, 0.048765, 0.072483),
    vec4f(1.20585, 0.204842, 0.021611, 0.043046),
    vec4f(1.394031, -0.262489, 0.09185, 0.142633),
    vec4f(1.727826, -0.764612, 0.032019, 0.055224),
    vec4f(0.767552, -0.544981, 0.086846, 0.143785),
    vec4f(1.138639, -0.783405, 0.098963, 0.135347)
);

const FINISH = array<vec4f, 165>(
    vec4f(1.33, 0.53, 1.0, 0.0),
    vec4f(1.0, 0.0, 0.0, 0.0),
    vec4f(1.17, 0.0, 10.0, 1.0),
    vec4f(1.0, 0.0, 3.0, 0.0),
    vec4f(1.13, 0.11, 0.0, 0.0),
    vec4f(0.97, 0.04, 2.0, 2.0),
    vec4f(1.0, 0.0, 2.0, 2.0),
    vec4f(1.0, 0.0, 0.0, 0.0),
    vec4f(0.94, 0.0, 1.0, 1.0),
    vec4f(1.2, 0.0, 4.0, 1.0),
    vec4f(1.05, 0.0, 1.0, 2.0),
    vec4f(1.06, 0.0, 3.0, 0.0),
    vec4f(1.02, 0.0, 7.0, 0.0),
    vec4f(0.94, 0.0, 2.0, 2.0),
    vec4f(1.04, 0.0, 0.0, 0.0),
    vec4f(1.0, 0.0, 11.0, 0.0),
    vec4f(1.213985, 0.423765, 12.0, 0.0),
    vec4f(1.138778, 0.652859, 5.0, 0.0),
    vec4f(0.917318, 1.122934, 0.0, 0.0),
    vec4f(0.913526, 1.002505, 10.0, 0.0),
    vec4f(0.902048, 1.344788, 3.0, 0.0),
    vec4f(1.026655, 0.927906, 1.0, 0.0),
    vec4f(1.230339, 2.27011, 4.0, 0.0),
    vec4f(0.990764, 0.283043, 6.0, 0.0),
    vec4f(1.074492, 0.509814, 3.0, 0.0),
    vec4f(1.030114, 1.802863, 7.0, 0.0),
    vec4f(1.13988, 1.338272, 12.0, 0.0),
    vec4f(0.951727, 0.749568, 4.0, 0.0),
    vec4f(1.146915, 1.014272, 1.0, 0.0),
    vec4f(0.886811, 2.068186, 10.0, 0.0),
    vec4f(0.879103, 2.789162, 2.0, 0.0),
    vec4f(1.059757, 2.470335, 1.0, 0.0),
    vec4f(1.048299, 2.007175, 3.0, 0.0),
    vec4f(0.97606, 0.923984, 4.0, 0.0),
    vec4f(1.245545, 0.262221, 2.0, 0.0),
    vec4f(1.036911, 2.413819, 4.0, 0.0),
    vec4f(0.954749, 0.944633, 2.0, 0.0),
    vec4f(1.044282, 2.08316, 10.0, 0.0),
    vec4f(0.875109, 1.022373, 10.0, 0.0),
    vec4f(1.237429, 0.209282, 12.0, 0.0),
    vec4f(0.887041, 0.484952, 10.0, 0.0),
    vec4f(0.916831, 1.490343, 6.0, 0.0),
    vec4f(0.985296, 2.818307, 7.0, 0.0),
    vec4f(1.204314, 1.076171, 2.0, 0.0),
    vec4f(0.98295, 0.994786, 6.0, 0.0),
    vec4f(1.247445, 1.023497, 5.0, 0.0),
    vec4f(1.175816, 2.984361, 3.0, 0.0),
    vec4f(0.856764, 0.397467, 1.0, 0.0),
    vec4f(0.883199, 1.025045, 1.0, 0.0),
    vec4f(1.191199, 1.553659, 6.0, 0.0),
    vec4f(1.04267, 2.39983, 7.0, 0.0),
    vec4f(1.064424, 0.879954, 5.0, 0.0),
    vec4f(1.185657, 2.371946, 4.0, 0.0),
    vec4f(0.970179, 0.584931, 1.0, 0.0),
    vec4f(1.19019, 0.678508, 7.0, 0.0),
    vec4f(1.105446, 0.690913, 11.0, 0.0),
    vec4f(1.136936, 0.8294, 0.0, 0.0),
    vec4f(0.957251, 1.445623, 4.0, 0.0),
    vec4f(1.198827, 0.750913, 12.0, 0.0),
    vec4f(1.023408, 0.139296, 4.0, 0.0),
    vec4f(0.938016, 2.10748, 11.0, 0.0),
    vec4f(1.078492, 2.540449, 1.0, 0.0),
    vec4f(1.058034, 1.855897, 12.0, 0.0),
    vec4f(1.176285, 1.634546, 2.0, 0.0),
    vec4f(1.174666, 1.695629, 4.0, 0.0),
    vec4f(1.024467, 2.665151, 7.0, 0.0),
    vec4f(1.196191, 1.938334, 2.0, 0.0),
    vec4f(1.006892, 1.738687, 2.0, 0.0),
    vec4f(1.193893, 2.542941, 7.0, 0.0),
    vec4f(0.850037, 2.577783, 11.0, 0.0),
    vec4f(0.858583, 1.602575, 3.0, 0.0),
    vec4f(1.047661, 2.158421, 6.0, 0.0),
    vec4f(0.882792, 2.551509, 10.0, 0.0),
    vec4f(0.969227, 2.288676, 0.0, 0.0),
    vec4f(1.021138, 0.265481, 10.0, 0.0),
    vec4f(0.886113, 2.566399, 12.0, 0.0),
    vec4f(1.069761, 0.490456, 7.0, 0.0),
    vec4f(1.028599, 1.593543, 4.0, 0.0),
    vec4f(1.177041, 1.237752, 1.0, 0.0),
    vec4f(1.095443, 2.889123, 12.0, 0.0),
    vec4f(1.0305, 0.416846, 0.0, 0.0),
    vec4f(0.865158, 0.835338, 12.0, 0.0),
    vec4f(0.978349, 0.436721, 4.0, 0.0),
    vec4f(1.216597, 2.242576, 10.0, 1.0),
    vec4f(1.010851, 2.30901, 4.0, 1.0),
    vec4f(1.134662, 1.703125, 12.0, 1.0),
    vec4f(0.851174, 0.66289, 0.0, 1.0),
    vec4f(0.989467, 0.184385, 1.0, 1.0),
    vec4f(1.142851, 0.415254, 1.0, 1.0),
    vec4f(1.088242, 1.324362, 4.0, 1.0),
    vec4f(1.245943, 1.840822, 2.0, 1.0),
    vec4f(1.224598, 0.288609, 6.0, 1.0),
    vec4f(0.978527, 2.634706, 6.0, 1.0),
    vec4f(1.149707, 2.975286, 2.0, 1.0),
    vec4f(1.046969, 2.908715, 5.0, 1.0),
    vec4f(1.168725, 0.697371, 1.0, 1.0),
    vec4f(1.225195, 1.635844, 4.0, 1.0),
    vec4f(1.165827, 2.572404, 0.0, 1.0),
    vec4f(1.121015, 2.594359, 0.0, 1.0),
    vec4f(0.971452, 0.401026, 5.0, 1.0),
    vec4f(1.033856, 2.022598, 2.0, 1.0),
    vec4f(1.120106, 1.273447, 1.0, 1.0),
    vec4f(0.917203, 0.597624, 12.0, 1.0),
    vec4f(1.049164, 2.362984, 2.0, 1.0),
    vec4f(0.922198, 1.13152, 4.0, 1.0),
    vec4f(1.029276, 1.037253, 2.0, 1.0),
    vec4f(0.923726, 1.658804, 10.0, 1.0),
    vec4f(1.228887, 1.894214, 4.0, 1.0),
    vec4f(1.074276, 1.927176, 1.0, 1.0),
    vec4f(1.010692, 2.941562, 1.0, 1.0),
    vec4f(1.091821, 0.411692, 4.0, 1.0),
    vec4f(0.889897, 1.717847, 6.0, 1.0),
    vec4f(1.12593, 2.790462, 4.0, 1.0),
    vec4f(1.122165, 2.735441, 7.0, 1.0),
    vec4f(1.114747, 1.202591, 12.0, 1.0),
    vec4f(1.166206, 0.858335, 4.0, 1.0),
    vec4f(1.025845, 2.866212, 10.0, 1.0),
    vec4f(1.053723, 1.361964, 10.0, 1.0),
    vec4f(1.036937, 0.104234, 11.0, 1.0),
    vec4f(0.864185, 1.127724, 7.0, 1.0),
    vec4f(0.902817, 2.747562, 7.0, 1.0),
    vec4f(1.187538, 0.298908, 6.0, 1.0),
    vec4f(1.038106, 1.127838, 5.0, 1.0),
    vec4f(0.961154, 2.038554, 10.0, 1.0),
    vec4f(1.056307, 2.010399, 10.0, 1.0),
    vec4f(1.204698, 0.142082, 4.0, 1.0),
    vec4f(1.15856, 1.022614, 12.0, 1.0),
    vec4f(0.927056, 0.025864, 6.0, 1.0),
    vec4f(1.072691, 2.294512, 0.0, 1.0),
    vec4f(1.078433, 1.189207, 3.0, 1.0),
    vec4f(0.874521, 2.702474, 12.0, 1.0),
    vec4f(1.248423, 1.441568, 1.0, 1.0),
    vec4f(1.214321, 2.313644, 7.0, 1.0),
    vec4f(1.179453, 0.159149, 11.0, 1.0),
    vec4f(0.929545, 0.898261, 2.0, 1.0),
    vec4f(1.050773, 0.258245, 1.0, 1.0),
    vec4f(0.933375, 0.173607, 7.0, 1.0),
    vec4f(1.242364, 2.304893, 5.0, 1.0),
    vec4f(1.241715, 1.197821, 12.0, 1.0),
    vec4f(1.067184, 1.104955, 1.0, 1.0),
    vec4f(0.878963, 1.521132, 12.0, 1.0),
    vec4f(0.956585, 1.643057, 1.0, 1.0),
    vec4f(1.088307, 1.664873, 6.0, 1.0),
    vec4f(1.098505, 0.305194, 7.0, 1.0),
    vec4f(1.032142, 0.228478, 2.0, 1.0),
    vec4f(0.937078, 2.715722, 5.0, 1.0),
    vec4f(0.872241, 2.787244, 12.0, 1.0),
    vec4f(0.917491, 0.222896, 1.0, 1.0),
    vec4f(0.857149, 0.51498, 2.0, 1.0),
    vec4f(1.080595, 1.785102, 11.0, 1.0),
    vec4f(0.905653, 2.455121, 1.0, 1.0),
    vec4f(0.911517, 2.642731, 10.0, 1.0),
    vec4f(1.065217, 2.024408, 11.0, 1.0),
    vec4f(1.156433, 0.173844, 4.0, 1.0),
    vec4f(1.112425, 2.226608, 12.0, 1.0),
    vec4f(1.138487, 1.440278, 1.0, 1.0),
    vec4f(0.867954, 1.378503, 3.0, 1.0),
    vec4f(1.09503, 0.770102, 2.0, 1.0),
    vec4f(0.963151, 1.634145, 1.0, 1.0),
    vec4f(0.956726, 1.80468, 12.0, 1.0),
    vec4f(1.129502, 1.541093, 4.0, 1.0),
    vec4f(1.063391, 1.355006, 11.0, 1.0),
    vec4f(1.142352, 0.848566, 4.0, 1.0),
    vec4f(0.95359, 0.466255, 5.0, 1.0),
    vec4f(1.239386, 0.998038, 3.0, 1.0)
);

fn turn(p: vec2f, a: f32) -> vec2f {
    return cos(a) * p + sin(a) * vec2f(-p.y, p.x);
}

fn rig(v: vec3f) -> vec3f {
    return vec3f(dot(viewMatrix[0].xyz, v), dot(viewMatrix[1].xyz, v), dot(viewMatrix[2].xyz, v));
}

// Fold successive bands of syrup back into the previous pour.
fn pour(p: vec2f, wave: f32) -> vec2f {
    var q: vec2f = p;
    for (var j: i32 = 0; j < 4; j++) {
        var k: f32 = f32(j) * 1.51;
        var d: vec2f = sin(q.yx * 2.37 + vec2f(k, -k) + 1.12 * sin(q * 1.4 + vec2f(wave)));
        q = turn(q + d * (0.32 + 0.16 * swirl), 0.83);
    }
    return q;
}

fn oval(p: vec2f, c: vec2f, r: vec2f) -> f32 {
    var d: f32 = length((p-c)/r);
    return 1.0-smoothstep(0.94,1.04,d);
}


// Trap flecks and bubbles between the colored core and a clear outer shell.
fn sugarGlass(body: vec3f, direction: vec3f, n: vec3f, surfacePoint: vec3f, motif: vec3f, wave: f32, spin: f32, glaze: f32) -> vec3f {
    var bounce: vec3f = reflect(direction,n);
    var facing: f32 = clamp(-dot(n,direction),0.0,1.0);
    var frost: f32 = (1.0-facing)*(1.0-facing);
    var bent: vec3f = refract(direction,n,0.72);
    var backing: vec3f = surfacePoint+bent*(0.59+0.81*facing);
    var glazeUV: vec2f = turn(backing.xy+vec2f(0.29,-0.51)*backing.z,spin*0.52);
    var fold: vec2f = pour(glazeUV*2.72, wave);
    var lip: f32 = sin(4.3*fold.x-2.8*fold.y+sin(5.0*fold.y));
    var fine: f32 = cos(15.2*fold.x+3.1*fold.y+lip*3.3);
    var syrup: vec3f = mix(vec3f(0.02,0.32,0.72),vec3f(0.86,0.06,0.28),smoothstep(-0.8,0.56,lip));
    syrup = mix(syrup,motif,0.58+0.07*fine);
    var backlight: f32 = smoothstep(0.05,0.98,-n.y+0.20*sin(fold.x));
    var tint: vec3f = mix(body,body*vec3f(0.80,0.66,0.78)+syrup*0.46,0.66*backlight);
    tint += body*vec3f(0.30,0.22,0.24)*backlight*smoothstep(-0.2,0.9,lip);
    var uv: vec2f = (surfacePoint.xy+surfacePoint.z*vec2f(0.16,0.18)+bent.xy*0.16)*12.1+vec2f(spin);
    var cell: vec2f = floor(uv);
    var salt: vec2f = fract(cell*vec2f(0.303,0.639)+cell.yx*vec2f(0.825,0.172));
    var seed: f32 = fract(dot(salt,salt.yx+vec2f(3.76,7.01)));
    var v: vec2f = fract(uv)-vec2f(0.25)-salt*0.50;
    var size: f32 = 0.11+0.157*seed;
    var r: f32 = length(v)/size;
    var sparkle: f32 = (1.0-smoothstep(0.09,0.62,length(v/size+vec2f(0.28,-0.42))));
    var bubble: f32 = smoothstep(0.51,0.83,r)*(1.0-smoothstep(0.82,1.13,r));
    var fleck: f32 = smoothstep(0.81,0.96,seed)*smoothstep(0.19,0.58,facing);
    tint += vec3f(1.0,0.76,0.66)*fleck*(0.43*sparkle+0.19*bubble);
    tint *= 1.0-0.34*fleck*(1.0-smoothstep(0.36,0.89,r));
    var pane: vec2f = turn(bounce.xy-vec2f(-0.39,0.67),0.35);
    var light: f32 = (1.0-smoothstep(0.80,1.16,length(pane*vec2f(1.7,3.9))))*smoothstep(0.1,0.53,bounce.z);
    var ribbon: f32 = 1.0-smoothstep(0.0,0.42,abs(bounce.y+0.28+0.16*bounce.x));
    tint += glaze*(vec3f(0.95,0.94,0.98)*light*0.86+vec3f(0.97,0.47,0.61)*ribbon*0.09+frost*0.21);
    return tint;
}



fn lacquer(n0: vec3f, rd: vec3f, subject: vec3f, kind: f32, wave: f32, phase: f32, skin: f32) -> vec3f {
    var n: vec3f = n0;
    var q: vec3f = vec3f(turn(n.xy, phase), n.z);
    var f: vec2f = pour(q.xy * 2.8 + q.z * vec2f(0.21, 0.38) + vec2f(phase * 0.27,0.0), wave);
    var roll: vec2f = vec2f(sin(f.x * 2.15 + 1.15 * cos(f.y * 3.2) + wave), cos(f.y * 2.43 + 0.75 * f.x));
    var vein: f32 = 0.51 * roll.x + 0.45 * roll.y + 0.09 * sin(6.0 * f.x - f.y);
    var slope: f32 = 1.0 - smoothstep(0.01, 0.21, abs(vein - 0.185));
    var lip: f32 = 1.0 - smoothstep(0.01, 0.13, abs(vein - 0.24));
    var pigment: vec3f = TINTS[i32(kind)];
    var v: f32 = 0.5+0.5*vein;
    var l: f32 = 0.5+0.5*roll.y;
    var candy: vec3f = mix(TINTS[0],TINTS[4],smoothstep(0.22,0.48,v));
    candy = mix(candy,TINTS[3],smoothstep(0.57,0.92,l));
    candy = mix(candy,TINTS[7],smoothstep(0.70,0.93,v));
    var pourAmount: f32 = 0.0;
    if (skin==1.0) { pourAmount = 0.24+0.55*smoothstep(-0.1,0.68,subject.x-subject.y+0.4*l); }
    if (skin==2.0) { pourAmount = 0.85*smoothstep(-0.10,0.0,-subject.y+0.46*v-0.29); }
    if (skin==3.0) { pourAmount = 0.95*smoothstep(0.42,0.62,0.5+0.5*sin(10.0*subject.y+subject.x+1.5*subject.z)); }
    if (skin==4.0) {
        var ring: f32 = length(subject.xy+vec2f(0.21,-0.32));
        pourAmount = 0.89*smoothstep(0.31,0.35,ring)*(1.0-smoothstep(0.63,0.67,ring));
        pigment = mix(pigment,TINTS[4],1.0-smoothstep(0.12,0.18,ring));
    }
    if (skin==5.0) { pourAmount = 0.64+0.32*v; }
    if (skin==6.0) { pourAmount = smoothstep(0.53,0.57,subject.y+0.16*cos(9.0*subject.x)); }
    pigment = mix(pigment,candy,pourAmount);
    pigment += vec3f(0.41,0.21,0.20)*smoothstep(0.81,0.93,v)*smoothstep(0.8,0.91,l)*pourAmount;
    n = normalize(n+swirl*vec3f(v-0.5,l-0.5,lip-0.3)*(0.023+pourAmount*0.35));
    if (kind==2.0) { pigment = mix(TINTS[2],vec3f(0.135,0.69,0.093),smoothstep(-0.17,0.23,-subject.y+0.22*vein)); }
    pigment = mix(pigment,candy,0.58*smoothstep(0.52,0.89,-subject.y+0.17*vein));
    var light: vec3f = normalize(vec3f(-0.71, 0.74, 0.28));
    var key: f32 = dot(n, light);
    var rim: f32 = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.2);
    var bounce: vec3f = vec3f(0.51, 0.02, 0.39);
    if (kind == 2.0) { bounce = vec3f(0.98, 0.23, 0.13); }
    var col: vec3f = mix(pigment * vec3f(0.44, 0.34, 0.58) + vec3f(0.1, 0.02, 0.10), pigment, smoothstep(-0.72, 0.50, key));
    col += vec3f(0.325, 0.225, 0.136) * smoothstep(0.0, 1.0, key);
    col = mix(col, bounce, 0.76 * smoothstep(0.55, 1.0, -n.y));
    var r: vec3f = reflect(rd, n);
    var pane: vec2f = turn(vec2f(dot(r, vec3f(0.71, 0.71, 0.0)), r.z - 0.37), 0.16);
    var box: f32 = length(max(abs(pane * vec2f(0.55, 1.0)) - vec2f(0.086, 0.078), vec2f(0.0)));
    var sheen: f32 = 1.0 - smoothstep(0.07, 0.21, box);
    sheen *= smoothstep(0.2, 0.65, dot(r, light));
    var line: f32 = 1.0 - smoothstep(0.0, 0.30, abs(r.z + 0.56 + 0.05 * vein));
    col += gloss * (sheen * vec3f(0.39, 0.48, 0.61) + vec3f(0.17, 0.13, 0.15) * line * max(key, 0.0));
    col += gloss * (0.18 * rim + smoothstep(0.35, 1.0, -r.y) * (0.105 + 0.05 * vein)) * vec3f(1.0, 0.39, 0.73);
    var under: f32 = smoothstep(0.45, 1.0, -n.y + 0.15 * vein);
    var edge: vec3f = mix(vec3f(0.18, 0.50, 0.95), vec3f(0.99, 0.28, 0.31), smoothstep(-0.6, 0.15, sin(phase + r.x * 3.0 + vein)));
    col = mix(col, edge, gloss * (0.47 * under + 0.43 * rim));
    col += gloss * 0.24 * smoothstep(0.6, 1.0, key) * vec3f(0.47,0.62,0.95);
    if (kind == 2.0) {
        col = mix(col, vec3f(1.0, 0.61, 0.62), 0.61 * smoothstep(0.34, 1.02, -n.y + n.x * 0.34));
    }
    if (skin > 0.5 && skin < 7.0) {
        var edgeLight: f32 = smoothstep(0.32, 0.9, dot(n, light));
        col = col * 0.92 + vec3f(0.74, 0.68, 0.93) * gloss * edgeLight * lip * 0.62;
    }
    var shell: f32 = 0.32;
    if (skin>=7.0) { shell = 0.88*smoothstep(0.47,0.87,length(subject.xy)); }
    col = mix(col,sugarGlass(col,rd,n,subject,candy,wave,phase,gloss),shell);
    col += gloss*vec3f(0.52,0.38,0.43)*pow(max(0.0,dot(light,r)),9.0);
    return col;
}

fn paint(coord: vec2f) -> vec3f {
    var uv: vec2f = turn((2.0*coord-resolution)/(resolution.y*zoom),rotation*0.01745329252);
    var eye: vec3f = rig(-viewMatrix[3].xyz)*0.8;
    var ray: vec3f = rig(normalize(vec3f(uv*(viewTanHalfFov/0.57735026919),-4.0)));
    var cycle: f32 = fract(time);
    if (motion <= 0.0) { cycle = 0.0; }
    var wave: f32 = 6.28318530718*cycle;
    var nearest: f32 = 40.0;
    var behind: f32 = 41.0;
    var normal: vec3f = vec3f(0.0);
    var subject: vec3f = vec3f(0.0);
    var tone: f32 = -1.0;
    var skinId: f32 = 0.0;
    var seed: f32 = 0.0;
    var shadow: f32 = 1.0;
    var rings: f32 = 0.0;
    var depth: f32 = 0.0;
    var pull: vec2f = vec2f(0.0);
    var dist: f32 = 8.0;
    if (ray.z < -0.001 && eye.z > -0.14) {
        dist = (-0.14-eye.z)/ray.z;
        nearest = dist;
    }
    var floorPos: vec2f = (eye+min(7.0,dist)*ray).xy;
    var pitch: f32 = 1.67+0.76*motion;
    var across: f32 = max(1.0e-10,dot(ray.xz,ray.xz));
    var width: f32 = sqrt(across);
    for (var i: i32 = 0; i < 165; i++) {
        var bead: vec4f = FORMS[i];
        var info: vec4f = FINISH[i];
        var center: vec3f = bead.xyz;
        var radius: f32 = bead.w;
        var copies: f32 = 1.0;
        var stride: f32 = 0.0;
        var shift: f32 = center.y+pitch*cycle;
        var dx: f32 = floorPos.x-center.x;
        var miss: f32 = abs((center.x-eye.x)*ray.z-(center.z-eye.z)*ray.x);
        var bound: f32 = radius*max(1.0,info.x);
        if (miss > width*bound && abs(dx)>3.24*(radius+0.009)) { continue; }
        var foot: vec2f = vec2f(dx,floorPos.y-shift);
        foot.y -= pitch*floor(foot.y/pitch+0.5);
        var spot: vec2f = foot/(radius+0.009)-vec2f(0.35,-0.47);
        shadow *= 0.27+0.73*smoothstep(0.12,5.34,dot(spot,spot));
        pull += foot*max(0.0,1.0-dot(spot,spot)*0.12)*1.35;
        var rr: f32 = dot(foot,foot)/(radius*radius);
        rings += 1.0-smoothstep(0.0,0.21,abs(rr-1.28));
        if (miss > width*bound) { continue; }
        center.y = shift;
        var cap: f32 = max(1.0,info.x)*radius;
        var axis: f32 = dot(center.xz-eye.xz,ray.xz)/across;
        var height: f32 = eye.y+axis*ray.y-center.y;
        if (pitch*pitch*across>4.0*cap*cap) {
            center.y += pitch*floor(height/pitch+0.5);
        } else {
            // At a grazing angle the ray may pass through several cells.
            // Visit only the cells between cylinder entry and the last visible hit.
            var closest: vec2f = center.xz-eye.xz-ray.xz*axis;
            var discY: f32 = cap*cap-dot(closest,closest);
            if (discY<=0.0) { continue; }
            var sizeY: f32 = sqrt(discY/across);
            var startY: f32 = max(0.0,axis-sizeY);
            var stopY: f32 = min(nearest,axis+sizeY);
            if (startY>stopY) { continue; }
            var y0: f32 = eye.y+ray.y*startY-center.y;
            var y1: f32 = eye.y+ray.y*stopY-center.y;
            var low: f32 = ceil((min(y0,y1)-cap)/pitch);
            var high: f32 = floor((max(y0,y1)+cap)/pitch);
            if (ray.y<0.0) { center.y += high*pitch; }
            else { center.y += low*pitch; }
            copies = high-low+1.0;
            stride = sign(ray.y)*pitch;
        }
        for (var lane: i32 = 0; lane < 26; lane++) {
            if (f32(lane)>=copies) { break; }
            var v: vec3f = eye-center;
            v.y -= stride*f32(lane);
            var along: f32 = -dot(ray,v);
            var side: vec3f = v+ray*along;
            var limit: f32 = max(info.x,1.0)*radius;
            if (dot(side,side)>limit*limit || along-limit>nearest || along+limit<0.0) { continue; }
            var axes: vec3f = vec3f(1.0,info.x,0.97)*radius;
            var o: vec3f = vec3f(turn(v.xy,-info.y),v.z)/axes;
            var d: vec3f = vec3f(turn(ray.xy,-info.y),ray.z)/axes;
            var a: f32 = dot(d,d);
            var mid: f32 = -dot(o,d)/a;
            var delta: vec3f = o+d*mid;
            var span: f32 = 1.0-dot(delta,delta);
            if (span <= 0.0) { continue; }
            var halfChord: f32 = sqrt(span/a);
            if (mid-halfChord<=0.001) { halfChord = -halfChord; }
            var hit: f32 = mid-halfChord;
            if (hit <= 0.001) { continue; }
            behind = min(behind,max(hit,nearest));
            if (hit >= nearest) { continue; }
            nearest = hit;
            subject = delta-d*halfChord;
            var grad: vec3f = subject/axes;
            normal = sign(halfChord)*normalize(vec3f(turn(grad.xy,info.y),grad.z));
            tone = info.z;
            skinId = info.w;
            seed = f32(i)*2.81;
            depth = center.z;
            break;
        }
    }
    if (tone>=0.0) {
        var coat: vec3f = lacquer(normal,ray,subject,tone,wave,seed,skinId)*(0.75+0.25*smoothstep(0.0,0.145,behind-nearest));
        if (tone==0.0) {
            var radial: f32 = length(subject.xy);
            var core: vec3f = mix(vec3f(0.021,0.211,0.36),vec3f(0.016,0.88,0.91),smoothstep(-0.56,0.61,normal.y-0.31*normal.x));
            var film: f32 = smoothstep(0.74,0.955,radial);
            coat = mix(coat,core,0.71*(1.0-film));
            coat += vec3f(0.89,0.91,0.94)*gloss*smoothstep(0.91,0.98,dot(normal,normalize(vec3f(-0.26,0.64,0.72))));
            var filmColor: vec3f = mix(vec3f(0.07,0.38,0.65),vec3f(0.91,0.12,0.39),smoothstep(-0.4,0.71,normal.x-normal.y+0.32*sin(11.0*normal.x)));
            coat = mix(coat,filmColor,0.49*film);
            coat += vec3f(0.29,0.17,0.31)*film*gloss*smoothstep(0.44,0.96,sin(3.1*normal.y+normal.x*2.12));
        }
        return coat*(0.81+0.19*shadow)+0.074*smoothstep(0.0,0.75,subject.y)*vec3f(1.0,0.43,0.52);
    }
    var travel: f32 = floorPos.y*(6.28318530718/pitch)-wave;
    var q: vec2f = pour(vec2f(floorPos.x*6.52,3.51*sin(travel)+0.54*cos(travel*2.0+floorPos.x))+pull*6.0,travel);
    q = q*0.83+0.35*pour(q*0.56+floorPos.x*vec2f(1.0,0.1),travel);
    // Separate a soft translucent core from the highlights on the folded surface.
    var curve: f32 = 2.51*q.x+1.51*sin(q.y*2.04)+travel;
    var fold: f32 = 0.5+0.5*sin(curve);
    var ripple: f32 = 0.5+0.5*cos(q.y*3.26+1.64*sin(q.x*1.91));
    var upper: f32 = smoothstep(-0.36,0.59,floorPos.y+0.1*sin(q.x*2.17));
    var berry: vec3f = mix(vec3f(0.26,0.121,0.55),vec3f(0.74,0.15,0.41),upper);
    var coral: vec3f = mix(vec3f(0.89,0.22,0.42),vec3f(1.0,0.44,0.21),upper);
    var pool: vec3f = mix(berry,coral,smoothstep(-0.04,0.96,0.69*fold+0.44*ripple));
    var seam: f32 = smoothstep(0.04,0.76,sin(curve-0.34*sin(q.y*3.86)));
    pool = mix(pool,vec3f(0.93,0.44,0.78),0.49*seam*ripple);
    var cream: f32 = smoothstep(0.46,0.95,ripple)*smoothstep(0.35,0.86,fold);
    pool = mix(pool,vec3f(1.0,0.76,0.59),cream*0.78);
    var waveLight: f32 = smoothstep(0.06,0.78,cos(q.y+1.53*q.x))*smoothstep(0.47,0.92,cos(curve+0.39*cos(q.y)));
    var accent: f32 = smoothstep(0.27,0.83,sin(q.y*4.92+q.x*1.86))*smoothstep(0.46,0.91,fold);
    pool += gloss*vec3f(0.49,0.36,0.32)*(0.71*waveLight+0.28*accent+0.27*min(rings,1.0));
    var shade: vec3f = mix(vec3f(0.41,0.29,0.66),vec3f(0.96,0.98,0.96),shadow);
    return pool*shade+vec3f(0.067,0.027,0.089);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(vec4f(paint(pos.xy), 1.0), pos.xy);
}
