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

export const SHADERS = new Map(
    ['pcg', 'pcg3d', 'pcg4d', 'xxhash32', 'murmur3', 'lowbias32', 'triple32'].map(name => [
        name,
        { glsl: source(name, false), wgsl: source(name, true), call: { 3: 'hash3' } },
    ]),
)
