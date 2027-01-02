import { SIFT } from './sift.mjs'

// The same operation order is emitted for both shader languages.
function source(name, webgpu) {
    const uint = webgpu ? 'u32' : 'uint'
    const vec = webgpu ? 'vec3<u32>' : 'uvec3'
    const signature = (name, args, type) => webgpu
        ? `fn ${name}(${args.map(arg => `${arg}: u32`).join(', ')}) -> ${type}`
        : `${type} ${name}(${args.map(arg => `uint ${arg}`).join(', ')})`
    const variable = (name, expression) => `${webgpu ? `var ${name}: u32` : `uint ${name}`} = ${expression};`
    const args = ['x', 'y', 'z']
    if (name === 'pcg3d' || name === 'pcg4d') {
        const four = name === 'pcg4d'
        const initial = args.map((arg, i) => variable('abc'[i], `${arg} * 1664525u + 1013904223u`))
        if (four) initial.push(variable('d', '1013904223u'))
        const round = four ? ['a += b * d;', 'b += c * a;', 'c += a * b;', 'd += b * c;']
            : ['a += b * c;', 'b += c * a;', 'c += a * b;']
        const shifts = (four ? ['a', 'b', 'c', 'd'] : ['a', 'b', 'c']).map(v => `${v} ^= ${v} >> 16u;`)
        return `${signature('hash3', args, vec)} {
    ${[...initial, ...round, ...shifts, ...round].join('\n    ')}
    return ${vec}(a, b, c);
}`
    }

    const scalar = {
        pcg: [
            variable('s', 'x * 747796405u + 2891336453u'),
            variable('h', '(s ^ (s >> ((s >> 28u) + 4u))) * 277803737u'),
            'return h ^ (h >> 22u);',
        ],
        lowbias32: [
            variable('h', '(x ^ (x >> 16u)) * 0x7feb352du'),
            'h = (h ^ (h >> 15u)) * 0x846ca68bu;',
            'return h ^ (h >> 16u);',
        ],
        triple32: [
            variable('h', '(x ^ (x >> 17u)) * 0xed5ad4bbu'),
            'h = (h ^ (h >> 11u)) * 0xac4c1b51u;',
            'h = (h ^ (h >> 15u)) * 0x31848babu;',
            'return h ^ (h >> 14u);',
        ],
    }[name]
    let helper
    let outputs
    if (scalar) {
        helper = `${signature('mixWord', ['x'], uint)} { ${scalar.join(' ')} }`
        outputs = ['x ^ mixWord(y ^ mixWord(z))', 'x ^ mixWord(y ^ mixWord(z ^ mixWord(1u)))',
            'x ^ mixWord(y ^ mixWord(z ^ mixWord(2u)))'].map(expression => `mixWord(${expression})`)
    } else {
        const words = [...args, 'k']
        const rotate = (v, n) => `((${v} << ${n}u) | (${v} >> ${32 - n}u))`
        const lines = []
        const avalanche = (first, second) => lines.push(
            `h = (h ^ (h >> 16u)) * ${first};`,
            `h = (h ^ (h >> 13u)) * ${second};`,
            'return h ^ (h >> 16u);',
        )
        if (name === 'xxhash32') {
            lines.push(variable('h', '0x165667b1u + k'))
            for (const word of args) lines.push(`h += ${word} * 0xc2b2ae3du;`, `h = ${rotate('h', 17)} * 0x27d4eb2fu;`)
            lines.push('h = (h ^ (h >> 15u)) * 0x85ebca77u;', 'h = (h ^ (h >> 13u)) * 0xc2b2ae3du;', 'return h ^ (h >> 16u);')
            const short = [...lines]
            short.splice(5, 2)
            short[0] = variable('h', '0x165667b1u + z')
            helper = `${signature('mixThree', args, uint)} { ${short.join(' ')} }`
        } else {
            lines.push(variable('h', '0u'), variable('b', '0u'))
            for (const word of words) lines.push(
                `b = ${word} * 0xcc9e2d51u;`, `h ^= ${rotate('b', 15)} * 0x1b873593u;`,
                `h = ${rotate('h', 13)} * 5u + 0xe6546b64u;`,
            )
            lines.push('h ^= 16u;')
            avalanche('0x85ebca6bu', '0xc2b2ae35u')
            const short = lines.slice(0, 11).concat('h ^= 12u;', lines.slice(-3))
            helper = `${signature('mixThree', args, uint)} { ${short.join(' ')} }`
        }
        helper += `\n${signature('mixFour', words, uint)} { ${lines.join(' ')} }`
        outputs = ['mixThree(x, y, z)', 'mixFour(x, y, z, 1u)', 'mixFour(x, y, z, 2u)']
    }
    return `${helper}\n${signature('hash3', args, vec)} { return ${vec}(${outputs.join(', ')}); }`
}

// Sift in GLSL ES 3.00 or WGSL, with the constants of tools/sift.mjs.
function sift(webgpu) {
    const uint = webgpu ? 'u32' : 'uint'
    const float = webgpu ? 'f32' : 'float'
    const hex = value => `0x${value.toString(16).padStart(8, '0')}u`
    const fn = (name, params, type, body) => {
        const list = params.map(([param, kind]) => webgpu ? `${param}: ${kind}` : `${kind} ${param}`).join(', ')
        return `${webgpu ? `fn ${name}(${list}) -> ${type}` : `${type} ${name}(${list})`} {\n    ${body.join('\n    ')}\n}`
    }
    const local = (name, expression) => `${webgpu ? `var ${name}` : `uint ${name}`} = ${expression};`
    const signed = expression => webgpu ? `bitcast<u32>(${expression})` : `uint(${expression})`
    const cell = size => webgpu ? `vec${size}<i32>` : `ivec${size}`
    const { start, a, r, multiply, shift, step } = SIFT
    const words = ['a', 'b', 'c', 'd']
    return [
        fn('nm_sift_scramble', [['value', uint]], uint, [
            local('h', 'value'),
            ...multiply.map((m, i) => `h = (h ^ (h >> ${shift[i]}u)) * ${hex(m)};`),
            `return h ^ (h >> ${shift[multiply.length]}u);`,
        ]),
        fn('nm_sift_absorb', [['state', uint], ['value', uint]], uint, [
            local('h', `(state ^ value) * ${hex(a)}`),
            `return h ^ (h >> ${r}u);`,
        ]),
        ...words.map((_, i) => {
            const used = words.slice(0, i + 1)
            const state = used.reduce((inner, word) => `nm_sift_absorb(${inner}, ${word})`, hex(start[i]))
            return fn(`nm_sift${i + 1}`, used.map(word => [word, uint]), uint, [`return nm_sift_scramble(${state});`])
        }),
        fn('nm_sift_next', [['h', uint]], uint, [`return nm_sift_scramble(h + ${hex(step)});`]),
        fn('nm_sift_unorm', [['h', uint]], float, [`return ${float}(h >> 8u) * 5.9604644775390625e-8;`]),
        fn('nm_sift_cell2', [['cell', cell(2)], ['seed', uint]], uint, [
            `return nm_sift3(${signed('cell.x')}, ${signed('cell.y')}, seed);`,
        ]),
        fn('nm_sift_cell3', [['cell', cell(3)], ['seed', uint]], uint, [
            `return nm_sift4(${signed('cell.x')}, ${signed('cell.y')}, ${signed('cell.z')}, seed);`,
        ]),
        fn('nm_sift_outputs', ['x', 'y', 'z'].map(word => [word, uint]), webgpu ? 'vec3<u32>' : 'uvec3', [
            `return ${webgpu ? 'vec3<u32>' : 'uvec3'}(nm_sift3(x, y, z), nm_sift4(x, y, z, 1u), nm_sift4(x, y, z, 2u));`,
        ]),
    ].join('\n')
}

export const SHADERS = new Map([
    ...['pcg', 'pcg3d', 'pcg4d', 'xxhash32', 'murmur3', 'lowbias32', 'triple32'].map(name => [
        name,
        { glsl: source(name, false), wgsl: source(name, true), call: { 3: 'hash3' } },
    ]),
    ['sift', {
        glsl: sift(false),
        wgsl: sift(true),
        call: { 1: 'nm_sift1', 2: 'nm_sift2', 3: 'nm_sift_outputs', 4: 'nm_sift4' },
    }],
])
