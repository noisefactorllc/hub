import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { avalanche, evenness, GRIDS, judge, seedSplit, spectrum } from '../tools/sift-bench.mjs'
import { SHADERS } from '../tools/sift-shaders.mjs'
import { PUBLISHED } from '../tools/sift-search.mjs'
import { SIFT, sift1, sift2, sift3, sift4, siftCell2, siftCell3, siftNext, siftUnorm } from '../tools/sift.mjs'

test('zero inputs, the unit interval and negative cells have exact results', () => {
    assert.equal(new Set([sift1(0), sift2(0, 0), sift3(0, 0, 0), sift4(0, 0, 0, 0), 0]).size, 5)
    assert.equal(siftUnorm(0), 0)
    assert.equal(siftUnorm(0xffffffff), 1 - 2 ** -24)
    assert.equal(siftCell2(-1, 0, 7), sift3(0xffffffff, 0, 7))
})

test('swapped inputs differ', () => {
    let equal = 0
    for (let x = 0; x < 512; x++) {
        for (let y = x + 1; y < 512; y++) equal += sift2(x, y) === sift2(y, x)
    }
    assert.ok(equal <= 3, `${equal} equal pairs`)
})

test('cells do not mirror across zero', () => {
    let equal = 0
    for (let x = 1; x <= 256; x++) {
        for (let y = -256; y < 256; y++) equal += siftCell2(x, y, 1) === siftCell2(-x, y, 1)
    }
    assert.ok(equal <= 3, `${equal} equal pairs`)
})

test('one changed input never collides', () => {
    for (const fn of [sift2, sift3, sift4]) {
        for (let lane = 0; lane < fn.length; lane++) {
            const inputs = [11, 22, 33, 44].slice(0, fn.length)
            const seen = new Set()
            for (let value = 0; value < 65536; value++) {
                inputs[lane] = value
                seen.add(fn(...inputs))
            }
            assert.equal(seen.size, 65536, `${fn.length} inputs, input ${lane}`)
        }
    }
})

test('siftNext does not repeat a value within a million steps', () => {
    for (let start = 0; start < 16; start++) {
        const values = new Uint32Array(1_000_000)
        let h = sift1(start)
        for (let i = 0; i < values.length; i++) values[i] = h = siftNext(h)
        values.sort()
        assert.ok(values.every((value, i) => i === 0 || value !== values[i - 1]), `start ${start}`)
    }
})

test('Sift does not reuse a published multiplier', () => {
    assert.ok(PUBLISHED.has(0x7feb352d) && PUBLISHED.has(747796405))
    for (const value of [SIFT.a, SIFT.step, ...SIFT.multiply]) {
        assert.ok(!PUBLISHED.has(value))
        assert.equal(value % 2, 1)
    }
})

for (const [name, n, fn] of [
    ['sift1', 1, a => [sift1(a)]],
    ['sift2', 2, (a, b) => [sift2(a, b)]],
    ['sift3', 3, (a, b, c) => [sift3(a, b, c)]],
    ['sift4', 4, (a, b, c, d) => [sift4(a, b, c, d)]],
    ['siftNext after sift3', 3, (a, b, c) => [siftNext(sift3(a, b, c))]],
]) {
    test(`${name} passes the measured tests`, () => {
        const result = judge({
            avalanche: [false, true].map(small => avalanche(fn, n, 0, { samples: 200_000, small, seed: 1 })),
            grids: GRIDS.map(kind => ({
                kind,
                ...spectrum(fn, n, 0, kind, 1),
                probability: evenness(fn, n, 0, kind, 1),
                seedSplit: n < 2 ? undefined : seedSplit(fn, n, 0, kind, 1),
            })),
        })
        assert.deepEqual(result.failures, [])
    })
}

const fixture = JSON.parse(readFileSync(new URL('../shaders/tests/fixtures/w25/sift-bitexact.json', import.meta.url), 'utf8'))

test('the reference equals every test vector', () => {
    const functions = {
        sift1, sift2, sift3, sift4, next: siftNext, unorm: siftUnorm,
        cell2: ([x, y], seed) => siftCell2(x, y, seed),
        cell3: ([x, y, z], seed) => siftCell3(x, y, z, seed),
    }
    assert.deepEqual(Object.keys(fixture), ['schemaVersion', 'description', ...Object.keys(functions)])
    for (const [name, fn] of Object.entries(functions)) {
        assert.ok(fixture[name].length >= 8, name)
        for (const { input, output } of fixture[name]) assert.equal(fn(...input), output, `${name}(${JSON.stringify(input)})`)
        const used = new Set(fixture[name].flatMap(row => row.input.flat()))
        for (const edge of [0, 1, 0x80000000, 0xffffffff]) assert.ok(used.has(edge), `${name} has no input ${edge}`)
    }
})

test('both shader languages use the constants of the reference', () => {
    const { glsl, wgsl } = SHADERS.get('sift')
    for (const code of [glsl, wgsl]) {
        const constants = [...code.matchAll(/0x([0-9a-f]{8})u/g)].map(match => parseInt(match[1], 16))
        assert.deepEqual(constants, [...SIFT.multiply, SIFT.a, ...SIFT.start, SIFT.step])
        const shifts = [...code.matchAll(/h >> (\d+)u/g)].map(match => Number(match[1]))
        assert.deepEqual(shifts, [...SIFT.shift, SIFT.r, 8])
    }
})
