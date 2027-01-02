// Non-cryptographic reference hashes for procedural shader comparisons.
import { sift1, sift2, sift3, sift4 } from './sift.mjs'

const { imul } = Math
const rotate = (value, bits) => (value << bits) | (value >>> (32 - bits))

function pcg(input) {
    const state = (imul(input, 747796405) + 2891336453) >>> 0
    const word = imul(state ^ (state >>> ((state >>> 28) + 4)), 277803737)
    return (word ^ (word >>> 22)) >>> 0
}

function lowbias32(input) {
    let value = imul(input ^ (input >>> 16), 0x7feb352d)
    value = imul(value ^ (value >>> 15), 0x846ca68b)
    return (value ^ (value >>> 16)) >>> 0
}

function triple32(input) {
    let value = imul(input ^ (input >>> 17), 0xed5ad4bb)
    value = imul(value ^ (value >>> 11), 0xac4c1b51)
    value = imul(value ^ (value >>> 15), 0x31848bab)
    return (value ^ (value >>> 14)) >>> 0
}

// Jarzynski and Olano, Hash Functions for GPU Rendering, section 6.1.
function pcg3d(...inputs) {
    let [x, y, z] = inputs.map(value => imul(value, 1664525) + 1013904223 | 0)
    x = x + imul(y, z) | 0
    y = y + imul(z, x) | 0
    z = z + imul(x, y) | 0
    x ^= x >>> 16
    y ^= y >>> 16
    z ^= z >>> 16
    x = x + imul(y, z) | 0
    y = y + imul(z, x) | 0
    z = z + imul(x, y) | 0
    return [x >>> 0, y >>> 0, z >>> 0]
}

function pcg4d(x, y, z, w = 0) {
    const round = values => {
        let [a, b, c, d] = values
        a = a + imul(b, d) | 0
        b = b + imul(c, a) | 0
        c = c + imul(a, b) | 0
        d = d + imul(b, c) | 0
        return [a, b, c, d]
    }
    const state = [x, y, z, w].map(value => imul(value, 1664525) + 1013904223 | 0)
    return round(round(state).map(value => value ^ (value >>> 16))).map(value => value >>> 0)
}

function xxhash32(...inputs) {
    // The GPU multibyte variant uses the final coordinate as its seed.
    let value = 0x165667b1 + inputs.at(-1)
    if (inputs.length === 1) value = imul(rotate(value, 17), 0x27d4eb2f)
    for (const input of inputs.slice(0, -1)) {
        value = imul(rotate(value + imul(input, 0xc2b2ae3d), 17), 0x27d4eb2f)
    }
    value = imul(value ^ (value >>> 15), 0x85ebca77)
    value = imul(value ^ (value >>> 13), 0xc2b2ae3d)
    return [(value ^ (value >>> 16)) >>> 0]
}

function murmur3(...inputs) {
    let value = 0
    for (const input of inputs) {
        const block = imul(rotate(imul(input, 0xcc9e2d51), 15), 0x1b873593)
        value = imul(rotate(value ^ block, 13), 5) + 0xe6546b64
    }
    value ^= inputs.length * 4
    value = imul(value ^ (value >>> 16), 0x85ebca6b)
    value = imul(value ^ (value >>> 13), 0xc2b2ae35)
    return [(value ^ (value >>> 16)) >>> 0]
}

function control(...inputs) {
    let state = 0n
    for (const input of inputs) {
        let word = BigInt.asUintN(64, state + BigInt(input) + 0x9e3779b97f4a7c15n)
        word = BigInt.asUintN(64, (word ^ (word >> 30n)) * 0xbf58476d1ce4e5b9n)
        word = BigInt.asUintN(64, (word ^ (word >> 27n)) * 0x94d049bb133111ebn)
        state = word ^ (word >> 31n)
    }
    return [Number(BigInt.asUintN(32, state))]
}

function nested(hash) {
    return (...inputs) => [inputs.reduceRight((state, input) => hash(input ^ state), 0)]
}

function entry(label, outputs, arities, hash) {
    return { label, outputs, arity: Object.fromEntries(arities.map(count => [count, hash])) }
}

const all = [1, 2, 3, 4]
export const HASHES = new Map([
    ['pcg', entry('PCG', 1, all, nested(pcg))],
    ['pcg3d', entry('PCG3D', 3, [3], pcg3d)],
    ['pcg4d', entry('PCG4D', 4, [3, 4], pcg4d)],
    ['xxhash32', entry('xxHash32', 1, all, xxhash32)],
    ['murmur3', entry('MurmurHash3', 1, all, murmur3)],
    ['lowbias32', entry('lowbias32', 1, all, nested(lowbias32))],
    ['triple32', entry('triple32', 1, all, nested(triple32))],
    ['sift', entry('Sift', 1, all, (...inputs) => [[sift1, sift2, sift3, sift4][inputs.length - 1](...inputs)])],
    ['control', entry('SplitMix64 control', 1, all, control)],
])
