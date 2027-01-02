export const LIMITS = { rms: 0.0013, worst: 0.006, dead: 0, peak: 25, seedSplit: 5, probability: 1e-5 }
export const GRIDS = ['small', 'negative', 'high', 'float']

const SIDE = 512
const CELLS = SIDE ** 2
const f32 = new Float32Array(1)
const u32 = new Uint32Array(f32.buffer)

function coordinate(kind, value, shift) {
    switch (kind) {
        case 'small': return value >>> 0
        case 'negative': return (value - 256) >>> 0
        case 'high': return (value << shift) >>> 0
        case 'float':
            f32[0] = value
            return u32[0]
        default: throw new RangeError(`Unknown grid: ${kind}`)
    }
}

export function gridInputs(kind, n, x, y, seed) {
    // Keep the packed positions distinct after float conversion or the high-bit shift.
    if (n === 1) return [coordinate(kind, x + SIDE * y + CELLS * (seed % 32), 9)]
    const inputs = [
        coordinate(kind, x + (n === 2 ? SIDE * (seed % 128) : 0), 16),
        coordinate(kind, y, 16),
    ]
    if (n >= 3) inputs.push(seed >>> 0)
    if (n === 4) inputs.push(1)
    return inputs
}

function randomWords(seed) {
    let state = seed >>> 0
    return () => {
        state = (state + 0x9e3779b9) >>> 0
        let word = Math.imul(state ^ (state >>> 16), 0x21f0aaad)
        word = Math.imul(word ^ (word >>> 15), 0x735a2d97)
        return (word ^ (word >>> 15)) >>> 0
    }
}

export function avalanche(fn, n, out, { samples, small = false, seed = 1 }) {
    const random = randomWords(seed)
    const mask = small ? (n === 1 ? 0xffffff : 0xfff) : 0xffffffff
    const inputs = new Array(n)
    const flipped = Array.from({ length: n * 32 }, () => new Uint32Array(32))
    for (let sample = 0; sample < samples; sample++) {
        for (let lane = 0; lane < n; lane++) inputs[lane] = (random() & mask) >>> 0
        const baseline = fn(...inputs)[out]
        for (let lane = 0; lane < n; lane++) {
            const original = inputs[lane] >>> 0
            for (let bit = 0; bit < 32; bit++) {
                inputs[lane] = (original ^ (1 << bit)) >>> 0
                const difference = baseline ^ fn(...inputs)[out]
                const row = flipped[lane * 32 + bit]
                for (let outputBit = 0; outputBit < 32; outputBit++) {
                    row[outputBit] += (difference >>> outputBit) & 1
                }
            }
            inputs[lane] = original
        }
    }
    let squares = 0
    let worst = 0
    let dead = 0
    for (const row of flipped) {
        for (const count of row) {
            const bias = Math.abs(count / samples - 0.5)
            squares += bias ** 2
            worst = Math.max(worst, bias)
            if (count === 0) dead++
        }
    }
    return { rms: Math.sqrt(squares / (n * 1024)), worst, dead }
}

function grid(fn, n, out, kind, seed) {
    const values = new Uint32Array(CELLS)
    for (let y = 0; y < SIDE; y++) {
        for (let x = 0; x < SIDE; x++) {
            values[y * SIDE + x] = fn(...gridInputs(kind, n, x, y, seed))[out]
        }
    }
    return values
}

const reversed = new Uint16Array(SIDE)
for (let i = 1; i < SIDE; i++) reversed[i] = (reversed[i >>> 1] >>> 1) | ((i & 1) * (SIDE / 2))
const cosine = Float64Array.from({ length: SIDE / 2 }, (_, i) => Math.cos(-2 * Math.PI * i / SIDE))
const sine = Float64Array.from({ length: SIDE / 2 }, (_, i) => Math.sin(-2 * Math.PI * i / SIDE))

function fft(real, imaginary, offset, stride) {
    for (let i = 0; i < SIDE; i++) {
        if (reversed[i] <= i) continue
        const a = offset + i * stride
        const b = offset + reversed[i] * stride
        const realValue = real[a]
        const imaginaryValue = imaginary[a]
        real[a] = real[b]
        imaginary[a] = imaginary[b]
        real[b] = realValue
        imaginary[b] = imaginaryValue
    }
    for (let half = 1; half < SIDE; half *= 2) {
        const step = SIDE / (2 * half)
        for (let block = 0; block < SIDE; block += 2 * half) {
            for (let i = 0; i < half; i++) {
                const a = offset + (block + i) * stride
                const b = a + half * stride
                const c = cosine[i * step]
                const s = sine[i * step]
                const r = real[b] * c - imaginary[b] * s
                const j = real[b] * s + imaginary[b] * c
                real[b] = real[a] - r
                imaginary[b] = imaginary[a] - j
                real[a] += r
                imaginary[a] += j
            }
        }
    }
}

export function spectrum(fn, n, out, kind, seed) {
    const values = grid(fn, n, out, kind, seed)
    const real = new Float64Array(CELLS)
    const imaginary = new Float64Array(CELLS)
    let peak = 0
    const bad = []
    // Pack two real bit planes into one complex FFT and recover them by conjugate symmetry.
    for (let bit = 0; bit < 32; bit += 2) {
        for (let i = 0; i < CELLS; i++) {
            real[i] = (values[i] >>> bit) & 1
            imaginary[i] = (values[i] >>> (bit + 1)) & 1
        }
        for (let i = 0; i < SIDE; i++) fft(real, imaginary, i * SIDE, 1)
        for (let i = 0; i < SIDE; i++) fft(real, imaginary, i, SIDE)
        const dc = [real[0], imaginary[0]]
        const powers = [0, 0]
        for (let y = 0; y < SIDE; y++) {
            for (let x = 0; x < SIDE; x++) {
                const i = y * SIDE + x
                if (i === 0) continue
                const mirror = ((-y) & (SIDE - 1)) * SIDE + ((-x) & (SIDE - 1))
                const even = ((real[i] + real[mirror]) ** 2 + (imaginary[i] - imaginary[mirror]) ** 2) / 4
                const odd = ((imaginary[i] + imaginary[mirror]) ** 2 + (real[i] - real[mirror]) ** 2) / 4
                powers[0] = Math.max(powers[0], even)
                powers[1] = Math.max(powers[1], odd)
            }
        }
        for (let lane = 0; lane < 2; lane++) {
            // Parseval: a binary plane with k ones has k*(N-k) non-DC power.
            const total = dc[lane] * (CELLS - dc[lane])
            const ratio = total === 0 ? Infinity : powers[lane] * (CELLS - 1) / total
            peak = Math.max(peak, ratio)
            if (ratio > LIMITS.peak) bad.push(bit + lane)
        }
    }
    return { peak, bad }
}

export function seedSplit(fn, n, out, kind, seed) {
    const first = grid(fn, n, out, kind, seed)
    const second = grid(fn, n, out, kind, seed + 1)
    const flips = new Uint32Array(32)
    for (let i = 0; i < CELLS; i++) {
        const difference = first[i] ^ second[i]
        for (let bit = 0; bit < 32; bit++) flips[bit] += (difference >>> bit) & 1
    }
    return Math.max(...flips.map(count => Math.abs(count - CELLS / 2))) / Math.sqrt(CELLS / 4)
}

// Chi-square upper tail for integer degrees of freedom. Start with Q(1, x)
// or Q(1/2, x), then use Q(a+1, x) = Q(a, x) + x^a exp(-x)/Gamma(a+1).
export function chiSquareTail(statistic, degreesOfFreedom) {
    if (statistic === 0) return 1
    const x = statistic / 2
    const odd = degreesOfFreedom % 2 === 1
    let shape = odd ? 0.5 : 1
    let tail = Math.exp(-x)
    if (odd) {
        // Abramowitz and Stegun 7.1.26, applied to erfc(sqrt(x)).
        const t = 1 / (1 + 0.3275911 * Math.sqrt(x))
        const polynomial = (((1.061405429 * t - 1.453152027) * t + 1.421413741) * t
            - 0.284496736) * t + 0.254829592
        tail *= t * polynomial
    }
    const logX = Math.log(x)
    let logTerm = odd ? 0.5 * logX - x - Math.log(Math.sqrt(Math.PI) / 2) : logX - x
    for (; shape < degreesOfFreedom / 2; shape++) {
        tail += Math.exp(logTerm)
        logTerm += logX - Math.log(shape + 1)
    }
    return Math.min(1, tail)
}

function uniformityProbability(counts) {
    const expected = CELLS / counts.length
    let statistic = 0
    for (const count of counts) statistic += (count - expected) ** 2 / expected
    return chiSquareTail(statistic, counts.length - 1)
}

const MODULI = [2, 3, 4, 5, 10]

export function evenness(fn, n, out, kind, seed) {
    const bytes = Array.from({ length: 4 }, () => new Uint32Array(256))
    const residues = MODULI.map(modulus => new Uint32Array(modulus))
    for (const value of grid(fn, n, out, kind, seed)) {
        for (let i = 0; i < 4; i++) bytes[i][(value >>> (8 * i)) & 255]++
        for (let i = 0; i < MODULI.length; i++) residues[i][value % MODULI[i]]++
    }
    return Math.min(...[...bytes, ...residues].map(uniformityProbability))
}

export function judge(results) {
    const failures = []
    for (const [index, { rms, worst, dead }] of results.avalanche.entries()) {
        const label = index === 0 ? 'full inputs' : 'small inputs'
        if (rms > LIMITS.rms) failures.push(`${label}: RMS bias ${rms}`)
        if (worst > LIMITS.worst) failures.push(`${label}: worst bias ${worst}`)
        if (dead > LIMITS.dead) failures.push(`${label}: ${dead} non-flipping pairs`)
    }
    for (const result of results.grids) {
        const label = result.seed === undefined ? result.kind : `${result.kind} seed ${result.seed}`
        if (result.peak > LIMITS.peak) failures.push(`${label}: spectral peak ${result.peak}`)
        if (result.seedSplit > LIMITS.seedSplit) failures.push(`${label}: seed split ${result.seedSplit}`)
        if (result.probability < LIMITS.probability) failures.push(`${label}: minimum probability ${result.probability}`)
    }
    return { pass: failures.length === 0, failures }
}
