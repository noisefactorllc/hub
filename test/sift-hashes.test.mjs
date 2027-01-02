import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { HASHES } from '../tools/sift-hashes.mjs'

const vectors = [
    [1, 2, 3],
    [0, 0, 0],
    [4294967295, 2147483648, 7],
]
const expected = {
    pcg: [1493219802, 2145236065, 246730800],
    xxhash32: [243197822, 2783098233, 2423248963],
    murmur3: [3923217110, 3644920907, 1180452377],
    lowbias32: [2902294105, 0, 3416423696],
    triple32: [2595234509, 0, 2083302977],
}
const evaluate = (name, input) => HASHES.get(name).arity[input.length](...input)

test('published hashes match fixed three-input vectors', () => {
    for (const [name, outputs] of Object.entries(expected)) {
        assert.deepEqual(vectors.map(input => evaluate(name, input)[0]), outputs, name)
    }
    assert.deepEqual(vectors.map(input => evaluate('pcg3d', input)), [
        [4204755366, 1223881804, 1500469937],
        [2611992518, 2833812075, 1058359340],
        [2845072970, 4054249933, 1255343331],
    ])
})

test('scalar hashes match fixed outputs', () => {
    assert.deepEqual(evaluate('pcg', [1]), [2831084092])
    for (const [input, output] of [[0, 878055299], [1, 2491795611], [4294967295, 975606439]]) {
        assert.deepEqual(evaluate('xxhash32', [input]), [output])
    }
    assert.deepEqual(evaluate('lowbias32', [1]), [1753845952])
    assert.deepEqual(evaluate('triple32', [1]), [69681622])
})

test('PCG matches the existing Hub shader fixtures', () => {
    const fixtures = JSON.parse(readFileSync(new URL(
        '../shaders/tests/fixtures/w25/hash-bitexact.json', import.meta.url,
    ), 'utf8'))
    for (const key of ['hash_u32', 'hash_uvec2', 'hash_uvec3', 'hash_uvec4', 'pcg3d']) {
        const name = key === 'pcg3d' ? key : 'pcg'
        for (const { input, output } of fixtures[key]) {
            assert.deepEqual(evaluate(name, [input].flat()), [output].flat(), key)
        }
    }
})
