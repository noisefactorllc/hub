import assert from 'node:assert/strict'
import test from 'node:test'
import { HASHES } from '../tools/sift-hashes.mjs'
import { avalanche, chiSquareTail, evenness, GRIDS, gridInputs, judge, LIMITS, seedSplit, spectrum } from '../tools/sift-bench.mjs'

const seed = 1
const samples = 200_000

function measure(fn, n, out, grids = GRIDS) {
    return {
        avalanche: [false, true].map(small => avalanche(fn, n, out, { samples, small, seed })),
        grids: grids.map(kind => ({
            kind,
            ...spectrum(fn, n, out, kind, seed),
            probability: evenness(fn, n, out, kind, seed),
            seedSplit: n < 2 ? undefined : seedSplit(fn, n, out, kind, seed),
        })),
    }
}

test('SplitMix64 control passes on every grid at arities 1 through 4', () => {
    for (const [n, fn] of Object.entries(HASHES.get('control').arity)) {
        const result = judge(measure(fn, Number(n), 0))
        assert.deepEqual(result.failures, [], `arity ${n}`)
    }
})

test('PCG3D fails avalanche and spectrum checks on each output', () => {
    const fn = HASHES.get('pcg3d').arity[3]
    for (let out = 0; out < 3; out++) {
        assert.equal(avalanche(fn, 3, out, { samples, seed }).dead, 360)
        assert.ok(spectrum(fn, 3, out, 'small', seed).bad.length > 0)
    }
})

test('published three-input scalar baselines pass', () => {
    for (const name of ['xxhash32', 'murmur3', 'lowbias32', 'triple32']) {
        const result = judge(measure(HASHES.get(name).arity[3], 3, 0))
        assert.deepEqual(result.failures, [], name)
    }
})

test('counter fails avalanche, spectrum, and evenness', () => {
    const results = measure(x => [x], 1, 0, ['small'])
    assert.ok(results.avalanche[0].dead > 0)
    assert.ok(results.grids[0].bad.length > 0)
    assert.ok(results.grids[0].probability < LIMITS.probability)
})

test('a stuck low bit fails evenness even with randomized upper bits', () => {
    const fn = HASHES.get('pcg').arity[1]
    assert.ok(evenness(x => [(fn(x)[0] & ~1) >>> 0], 1, 0, 'small', seed) < LIMITS.probability)
})

test('chi-square tail matches the 255-degree 99th percentile', () => {
    assert.ok(Math.abs(chiSquareTail(310.457, 255) - 0.01) < 0.00001)
    assert.equal(chiSquareTail(0, 1), 1)
    assert.ok(Math.abs(chiSquareTail(10, 2) - Math.exp(-5)) < 1e-12)
})

test('evenness catches skew while every low-two-bit bucket remains populated', () => {
    const control = HASHES.get('control').arity[2]
    const skewed = (x, y) => {
        const [h] = control(x, y)
        return [(h & 3) === 3 && (h >>> 8) % 5 === 0 ? (h & ~3) >>> 0 : h]
    }
    assert.ok(evenness(skewed, 2, 0, 'small', seed) < LIMITS.probability)
})

test('every grid cell has distinct inputs with small and large seeds', () => {
    for (const kind of GRIDS) {
        for (const gridSeed of [1, 500, 20270102]) {
            for (let n = 1; n <= 4; n++) {
                const tuples = new Set()
                for (let y = 0; y < 512; y++) {
                    for (let x = 0; x < 512; x++) {
                        const inputs = gridInputs(kind, n, x, y, gridSeed)
                        tuples.add(n === 1 ? inputs[0] : inputs.join(','))
                    }
                }
                assert.equal(tuples.size, 262144, `${kind}, arity ${n}, seed ${gridSeed}`)
            }
        }
    }
})
