// Find the constants of Sift. The same seed, rounds and tries always print the same constants.
//   node tools/sift-search.mjs --seed N --rounds 2|3 (--tries N | --seconds N)
import { readFileSync } from 'node:fs'
import { pathToFileURL } from 'node:url'
import { parseArgs } from 'node:util'
import { isMainThread, parentPort, Worker, workerData } from 'node:worker_threads'
import { avalanche } from './sift-bench.mjs'
import { makeSift } from './sift.mjs'

const WORKERS = 4
const KEEP = 16

// Every large number in the published hashes. Sift must not reuse a published multiplier.
export const PUBLISHED = new Set(
    (readFileSync(new URL('./sift-hashes.mjs', import.meta.url), 'utf8').match(/\b(0x[\da-f]+|\d+)\b/gi) ?? [])
        .map(Number).filter(value => value > 0xffff),
)

function generator(seed) {
    let state = BigInt(seed)
    return () => {
        state = BigInt.asUintN(64, state + 0x9e3779b97f4a7c15n)
        let z = state
        z = BigInt.asUintN(64, (z ^ (z >> 30n)) * 0xbf58476d1ce4e5b9n)
        z = BigInt.asUintN(64, (z ^ (z >> 27n)) * 0x94d049bb133111ebn)
        return Number((z ^ (z >> 31n)) >> 32n)
    }
}

// Mean squared bit-flip bias without the part that sampling alone adds. Ideal: 0.
function mixBias(fn, n, samples, seed) {
    return avalanche((...inputs) => [fn(...inputs)], n, 0, { samples, small: true, seed }).rms ** 2 - 0.25 / samples
}

// The same value for the scramble alone. Good scrambles differ by less than 0.0002, which takes
// millions of samples to see, so this version is written for speed.
const counters = new Uint32Array(32 * 32)
export function scrambleBias({ multiply: [m0, m1, m2], shift: [s0, s1, s2, s3] }, samples, random) {
    const run = value => {
        let h = Math.imul(value ^ (value >>> s0), m0)
        h = Math.imul(h ^ (h >>> s1), m1)
        if (m2 === undefined) return h ^ (h >>> s2)
        h = Math.imul(h ^ (h >>> s2), m2)
        return h ^ (h >>> s3)
    }
    counters.fill(0)
    let input = random() | 0
    const step = random() | 1
    for (let sample = 0; sample < samples; sample++) {
        input = (input + step) | 0
        const baseline = run(input)
        for (let bit = 0; bit < 32; bit++) {
            // Word k of each block holds bit k of 32 counters: one addition counts all output bits.
            let carry = baseline ^ run(input ^ (1 << bit))
            for (let at = bit * 32; carry !== 0; at++) {
                const old = counters[at]
                counters[at] = old ^ carry
                carry &= old
            }
        }
    }
    let squares = 0
    for (let bit = 0; bit < 32; bit++) {
        for (let out = 0; out < 32; out++) {
            let count = 0
            for (let k = 0; k < 32; k++) count += ((counters[bit * 32 + k] >>> out) & 1) * 2 ** k
            squares += (count / samples - 0.5) ** 2
        }
    }
    return squares / 1024 - 0.25 / samples
}

function usable(value) {
    let ones = 0
    for (let bits = value; bits; bits &= bits - 1) ones++
    return value % 2 === 1 && value > 0xffffff && ones >= 12 && ones <= 20 && !PUBLISHED.has(value)
}

function search({ stage, seed, rounds, tries, seconds, scramble }) {
    const random = generator(seed)
    const shift = () => 11 + random() % 8
    const multiplier = () => {
        for (;;) {
            const value = (random() | 1) >>> 0
            if (usable(value)) return value
        }
    }
    const stages = {
        scramble: {
            fresh: () => ({
                multiply: Array.from({ length: rounds }, multiplier),
                shift: Array.from({ length: rounds + 1 }, shift),
            }),
            change: old => {
                const next = structuredClone(old)
                if (random() % 4 === 0) next.shift[random() % (rounds + 1)] = shift()
                else {
                    const at = random() % rounds
                    const value = (next.multiply[at] ^ (1 << (1 + random() % 31)) ^ (1 << (1 + random() % 31))) >>> 0
                    if (usable(value)) next.multiply[at] = value
                }
                return next
            },
            score: (constants, samples) => scrambleBias(constants, samples, random),
            samples: [2 ** 12, 2 ** 16, 2 ** 20],
            final: 2 ** 23,
        },
        mix: {
            fresh: () => ({
                start: Array.from({ length: 4 }, random), a: multiplier(), r: shift(), step: multiplier(),
            }),
            change: old => ({ ...old, a: multiplier(), r: shift() }),
            score: (constants, samples) => {
                const { sift2, sift3, sift4 } = makeSift({ ...scramble, ...constants })
                return Math.max(...[sift2, sift3, sift4].map((fn, i) => mixBias(fn, i + 2, samples, random())))
            },
            samples: [2 ** 9, 2 ** 12, 2 ** 15],
            final: 2 ** 18,
        },
    }
    const { fresh, change, score, samples, final } = stages[stage]
    const end = Date.now() + seconds * 1000
    let best = []
    for (let count = 0; tries ? count < tries : Date.now() < end; count++) {
        const constants = best.length < KEEP || random() % 4 === 0 ? fresh() : change(best[random() % KEEP].constants)
        const limit = best.length < KEEP ? Infinity : best[KEEP - 1].value
        // Measure with more samples only while the candidate can still enter the best ones.
        let value = Infinity
        if (!samples.every(size => (value = score(constants, size)) <= limit + 0.03 / size)) continue
        best.push({ constants, value })
        best = best.sort((a, b) => a.value - b.value).slice(0, KEEP)
    }
    return best.slice(0, 8).map(({ constants }) => ({ constants, value: score(constants, final) }))
        .sort((a, b) => a.value - b.value)[0]
}

async function parallel(job) {
    const found = await Promise.all(Array.from({ length: WORKERS }, (_, i) => new Promise((resolve, reject) => {
        const worker = new Worker(new URL(import.meta.url), { workerData: { ...job, seed: job.seed * WORKERS + i } })
        worker.once('message', resolve)
        worker.once('error', reject)
    })))
    return found.sort((a, b) => a.value - b.value)[0]
}

if (!isMainThread) parentPort.postMessage(search(workerData))
else if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
    const { values } = parseArgs({ options: {
        seed: { type: 'string', default: '0' }, rounds: { type: 'string', default: '2' },
        tries: { type: 'string', default: '0' }, seconds: { type: 'string', default: '60' },
    } })
    const [seed, rounds, tries, seconds] = ['seed', 'rounds', 'tries', 'seconds'].map(key => Number(values[key]))
    if (![seed, tries].every(Number.isSafeInteger) || seed < 1 || tries < 0 || !(seconds > 0) || ![2, 3].includes(rounds)) {
        throw new Error('Usage: node tools/sift-search.mjs --seed N --rounds 2|3 (--tries N | --seconds N)')
    }
    const scramble = await parallel({ stage: 'scramble', seed, rounds, tries, seconds: seconds / 2 })
    const mix = await parallel({
        stage: 'mix', seed: seed + 1, tries: Math.ceil(tries / 8), seconds: seconds / 2, scramble: scramble.constants,
    })
    console.log(JSON.stringify({ ...mix.constants, ...scramble.constants, searchSeed: seed }, null, 4))
    console.error(`rms bias above sampling: scramble ${Math.sqrt(Math.max(0, scramble.value))}, mix ${Math.sqrt(Math.max(0, mix.value))}`)
}
