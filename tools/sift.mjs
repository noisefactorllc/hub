// Sift: a non-cryptographic 32-bit integer hash for procedural shaders.
// Constants: node tools/sift-search.mjs --seed 20270101 --rounds 2 --tries 400
export const SIFT = {
    start: [0xc5c7274a, 0x6a9169ac, 0xf3d00cc6, 0x2095efa6],
    a: 0x64e046a7,
    r: 12,
    multiply: [0x8e8a7335, 0x4d6c5ad9],
    shift: [17, 14, 16],
    step: 0x36c5d35d,
    searchSeed: 20270101,
}

export function makeSift({ start, a, r, multiply, shift, step }) {
    const scramble = value => {
        let h = value | 0
        for (let i = 0; i < multiply.length; i++) h = Math.imul(h ^ (h >>> shift[i]), multiply[i])
        return (h ^ (h >>> shift[multiply.length])) >>> 0
    }
    // Each step is reversible, so a change in one input always changes the state.
    const absorb = (state, value) => {
        const h = Math.imul(state ^ value, a)
        return h ^ (h >>> r)
    }
    return {
        sift1: x => scramble(absorb(start[0], x)),
        sift2: (x, y) => scramble(absorb(absorb(start[1], x), y)),
        sift3: (x, y, z) => scramble(absorb(absorb(absorb(start[2], x), y), z)),
        sift4: (x, y, z, w) => scramble(absorb(absorb(absorb(absorb(start[3], x), y), z), w)),
        siftNext: h => scramble(h + step),
    }
}

export const { sift1, sift2, sift3, sift4, siftNext } = makeSift(SIFT)

export const siftUnorm = h => (h >>> 8) / 16777216
export const siftCell2 = (x, y, seed) => sift3(x >>> 0, y >>> 0, seed)
export const siftCell3 = (x, y, z, seed) => sift4(x >>> 0, y >>> 0, z >>> 0, seed)
