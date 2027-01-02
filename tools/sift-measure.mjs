import { availableParallelism } from 'node:os'
import { isMainThread, parentPort, Worker, workerData } from 'node:worker_threads'
import { HASHES } from './sift-hashes.mjs'
import { avalanche, evenness, GRIDS, judge, seedSplit, spectrum } from './sift-bench.mjs'

function measure({ name, n, out, seeds, sampleSeed }) {
    const fn = HASHES.get(name).arity[n]
    const results = {
        avalanche: [false, true].map(small => avalanche(fn, n, out, {
            samples: 200_000, small, seed: sampleSeed,
        })),
        grids: [],
    }
    for (let offset = 0; offset < seeds; offset++) {
        const seed = (sampleSeed + offset) >>> 0
        for (const kind of GRIDS) {
            results.grids.push({
                kind,
                seed,
                ...spectrum(fn, n, out, kind, seed),
                probability: evenness(fn, n, out, kind, seed),
                seedSplit: n < 2 ? undefined : seedSplit(fn, n, out, kind, seed),
            })
        }
    }
    const verdict = judge(results)
    return {
        name, n, out,
        rms: Math.max(...results.avalanche.map(result => result.rms)),
        worst: Math.max(...results.avalanche.map(result => result.worst)),
        dead: Math.max(...results.avalanche.map(result => result.dead)),
        peak: Math.max(...results.grids.map(result => result.peak)),
        seedSplit: n < 2 ? 'n/a' : Math.max(...results.grids.map(result => result.seedSplit)),
        probability: Math.min(...results.grids.map(result => result.probability)),
        verdict,
    }
}

function parse(args) {
    const names = []
    let seeds = 8
    let sampleSeed = 1
    for (let i = 0; i < args.length; i++) {
        const arg = args[i]
        if (arg === '--seeds' || arg === '--sample-seed') {
            const value = Number(args[++i])
            const minimum = arg === '--seeds' ? 1 : 0
            if (!Number.isSafeInteger(value) || value < minimum || value > 0xffffffff) {
                throw new Error(`Invalid ${arg} value`)
            }
            if (arg === '--seeds') seeds = value
            else sampleSeed = value
        } else {
            if (!HASHES.has(arg)) throw new Error(`Unknown hash: ${arg}`)
            names.push(arg)
        }
    }
    if (!names.length) throw new Error('Usage: node tools/sift-measure.mjs HASH... [--seeds 8] [--sample-seed N]')
    return [...new Set(names)].flatMap(name => {
        const { arity, outputs } = HASHES.get(name)
        return Object.keys(arity).flatMap(n => Array.from({ length: outputs }, (_, out) => ({
            name, n: Number(n), out, seeds, sampleSeed,
        })))
    })
}

async function run(tasks) {
    const results = new Array(tasks.length)
    let next = 0
    async function consume() {
        while (next < tasks.length) {
            const index = next++
            results[index] = await new Promise((resolve, reject) => {
                const worker = new Worker(new URL(import.meta.url), { workerData: tasks[index] })
                worker.once('message', resolve)
                worker.once('error', reject)
                worker.once('exit', code => {
                    if (code !== 0) reject(new Error(`Measurement worker exited ${code}`))
                })
            })
        }
    }
    await Promise.all(Array.from({ length: Math.min(tasks.length, availableParallelism(), 4) }, consume))
    return results
}

if (isMainThread) {
    try {
        const results = await run(parse(process.argv.slice(2)))
        console.table(results.map(({ verdict, ...row }) => ({ ...row, pass: verdict.pass })))
        for (const { name, n, out, verdict } of results) {
            for (const failure of verdict.failures) console.log(`${name}/${n}/${out}: ${failure}`)
        }
        if (results.some(({ name, verdict }) => (
            (name === 'control' && !verdict.pass) || (name === 'pcg3d' && verdict.pass)
        ))) process.exitCode = 1
    } catch (error) {
        console.error(error.message)
        process.exitCode = 1
    }
} else {
    parentPort.postMessage(measure(workerData))
}
