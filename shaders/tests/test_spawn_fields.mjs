#!/usr/bin/env node
// Inspect initialized simulation textures before display transforms and projection.
// Run both backends by default, or pass --backend webgl2 or --backend webgpu.
import assert from 'node:assert/strict'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { launchShaderTestBrowser } from '../../scripts/lib/shader-test-browser.mjs'
import { withPageDeadline } from '../../scripts/lib/agreement-browser.mjs'
import { isReadbackPerformanceWarning } from '../../scripts/lib/shader-parity-attestation.mjs'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
process.env.SHADE_PROJECT_ROOT = root
process.env.SHADE_EFFECTS_DIR = path.join(root, 'shaders/effects')
const { acquireServer, releaseServer } = await import('../../vendor/shade-mcp/harness/index.js')
const option = process.argv.indexOf('--backend')
const backends = option < 0 ? ['webgl2', 'webgpu'] : [process.argv[option + 1]]
assert.ok(backends.every(name => name === 'webgl2' || name === 'webgpu'), 'expected --backend webgl2 or webgpu')

const effects = [
    'synth/cellularAutomata', 'synth/mnca', 'synth/reactionDiffusion', 'synth/navierStokes',
    'synth3d/cellularAutomata3d', 'synth3d/reactionDiffusion3d', 'filter3d/flow3d',
]

function program(id, wired) {
    const [namespace, name] = id.split('/')
    const flow = name === 'flow3d'
    const fluid = name === 'navierStokes'
    const volume = namespace !== 'synth'
    const lines = ['search synth, synth3d, filter3d, render']
    if (wired) {
        // A horizontal ramp makes input seeding measurable in both atlas and image space.
        lines.push('gradient(type: fourCorners, colorCount: 4, color1: #000000, color2: #ffffff, color3: #000000, color4: #ffffff).write(o1)')
    } else if (flow) {
        // Flow is a volume filter and requires a source. A black volume has no
        // positive probe weights and must follow the same random fallback.
        lines.push('solid(color: #000000).write(o1)')
    }
    const field = 'heightmap3d(volumeSize: x16, colorTex: read(o1), baseHeight: 1, heightScale: 0)'
    const args = [volume ? 'volumeSize: x16' : 'zoom: x1', 'layoutCount: 4', 'seed: 1']
    if (wired && !flow) {
        if (volume) {
            lines.push(`${field}.write3d(vol0, geo0)`)
            args.push('seedVol: read3d(vol0)')
        } else {
            args.push(`${fluid ? 'forceTex' : 'seedTex'}: read(o1)`)
        }
    }
    if (fluid) args.push('iterations: 4', 'inputForce: 0', 'inputDye: 0', 'inputIntensity: 0')
    else args.push(flow ? 'density: 5' : 'density: 55')
    if (name.startsWith('reactionDiffusion')) args.push('iterations: 1')
    const call = `${name}(${args.join(', ')})`
    lines.push(`${flow ? field + '.' : ''}${call}${volume ? '.render3d()' : ''}.write(o0)`, 'render(o0)')
    return lines.join('\n')
}

async function checkFields({ backend, baseUrl, id, unwired, wired }) {
    const { readRawRgbaTexture } = await import(`${baseUrl}/shaders/src/runtime/point-resource.js`)
    const r = window.renderer
    const [namespace, name] = id.split('/')
    const flow = name === 'flow3d'
    const fluid = name === 'navierStokes'
    const volume = namespace !== 'synth'
    const grid = !fluid && !flow
    const side = volume ? 16 : 64
    const check = (ok, message) => {
        if (!ok) throw new Error(`${backend} ${id}: ${message}`)
    }
    const output = flow ? 'outState1' : volume ? 'color' : 'fragColor'
    const compile = async dsl => {
        await r.compile(dsl)
        r.stop()
        await r.pipeline.whenAsyncInitsSettled()
        check(r.pipeline.backend.getName().toLowerCase() === backend, 'unexpected renderer fallback')
        check(r.pipeline.hasSimulation, 'no simulation clock')
        const pass = r.pipeline.graph.passes.find(p => p.effectFunc === name && p.outputs?.[output]?.startsWith('global_'))
        check(pass, `missing ${output} state writer`)
        return pass
    }
    const equal = (a, b) => a.length === b.length && a.every((value, i) => value === b[i])
    const snapshot = async (pass, values, reset = false) => {
        const edit = patch => r.applyStepParameterValues({ [`step_${pass.stepIndex}`]: patch })
        edit({ ...values, resetState: reset })
        check(pass.uniforms.layoutMode === values.layout, 'layout did not reach the state shader')
        check(pass.uniforms.resetState === reset, 'reset did not reach the state shader')
        if (!reset) r.pipeline.resetSimulation(0)
        try {
            await r.render(reset ? 1 / 60 : 0)
            check(r.pipeline.lastClockResult.steps.length === 1, 'expected a single simulation step')
            const surface = r.pipeline.surfaces.get(pass.outputs[output].slice('global_'.length))
            check(surface?.read, 'missing readable simulation state')
            const { width, height, data } = await readRawRgbaTexture(r.pipeline.backend, surface.read)
            check(width === (flow ? 512 : side) && height === (flow ? 512 : volume ? side * side : side),
                `unexpected state dimensions ${width} x ${height}`)
            if (flow) {
                // Only the active prefix holds agents. Ignore the independent heading channel.
                const count = Math.floor(width * values.density * 0.2)
                const xyz = new Float32Array(count * 3)
                for (let i = 0; i < count; i++) {
                    for (let c = 0; c < 3; c++) xyz[3 * i + c] = data[4 * i + c]
                }
                check(xyz.every(v => v >= 0 && v < side), 'invalid position in active pool')
                check(xyz.some(v => v > 0) && data.slice(count * 4, count * 4 + 4).every(v => v === 0),
                    'active pool or density cutoff is wrong')
                return xyz
            }
            check(data.every(Number.isFinite), 'non-finite simulation state')
            if (fluid) {
                check(data.some((v, i) => i % 4 === 2 && v > 0), 'empty dye field')
                check(data.some((v, i) => i % 4 < 2 && v !== 0), 'empty velocity field')
                return data
            }
            const channel = name === 'reactionDiffusion' ? 1 : 0
            const unit = data instanceof Uint8Array ? 255 : 1
            const alive = new Uint8Array(width * height)
            for (let i = 0; i < alive.length; i++) {
                const value = data[4 * i + channel]
                check(value === 0 || value === unit, `nonbinary initial cell ${i}`)
                alive[i] = value / unit
            }
            return alive
        } finally {
            if (reset) edit({ resetState: false })
        }
    }

    const pass = await compile(unwired)
    const layouts = ['random', 'grid', 'center', 'ring', 'clusters', 'spiral', 'bars',
        'cross', 'border', 'radial', 'wave', 'checker', 'corners', 'image']
    const states = new Map()
    const values = layout => ({ layout, seed: 1, ...(fluid ? {} : { density: flow ? 5 : 55 }) })
    for (const [layout, label] of layouts.entries()) {
        const a = await snapshot(pass, values(layout))
        if (grid) check(a.includes(1) && a.includes(0), `${label} has no spatial variation`)
        if (layout === 13) {
            check(equal(a, states.get('random')), 'unwired or dark image did not fall back to seeded random')
        } else {
            for (const [prior, b] of states) check(!equal(a, b), `${label} duplicates ${prior}`)
            states.set(label, a)
        }
        if (layout === 0) {
            const other = await snapshot(pass, { ...values(layout), seed: 2 })
            check(!equal(a, other), 'changing the random seed did not change positions')
        }
        check(equal(a, await snapshot(pass, values(layout), true)), `${label} differs after reset`)
    }

    const random = states.get('random')
    if (grid) {
        // With the default scale and offset, the center mask is an inscribed disk or ball.
        check(states.get('center').every((value, i) => {
            const x = i % side + 0.5 - side / 2
            const y = Math.floor(i / side) % side + 0.5 - side / 2
            const z = volume ? Math.floor(i / (side * side)) + 0.5 - side / 2 : 0
            return value === (Math.hypot(x, y, z) <= side / 2 ? random[i] : 0)
        }), 'center mask displaced or used the wrong seeded cells')
        const sparse = await snapshot(pass, { ...values(0), density: 20 })
        const full = await snapshot(pass, { ...values(0), density: 100 })
        check(sparse.includes(1) && sparse.every((v, i) => v <= random[i]) && !equal(sparse, random),
            'lower density must retain a strict subset of the seeded cells')
        check(full.every(v => v === 1), 'full random density left empty cells')
    } else if (flow) {
        const dense = await snapshot(pass, { ...values(0), density: 10 })
        check(dense.length === random.length * 2 && dense.slice(random.length).some(v => v > 0),
            'density did not activate additional agents')
    }

    const imagePass = await compile(wired)
    const image = await snapshot(imagePass, values(13))
    for (const [label, prior] of states) check(!equal(image, prior), `wired image duplicates ${label}`)
    check(equal(image, await snapshot(imagePass, values(13), true)), 'image reset did not reproduce startup')
    let total = 0, weightedX = 0
    for (let i = 0; i < image.length; i += flow ? 3 : fluid ? 4 : 1) {
        const weight = flow ? 1 : fluid ? image[i + 2] : image[i]
        const x = flow ? image[i] : ((fluid ? i / 4 : i) % side) + 0.5
        total += weight
        weightedX += x * weight / side
    }
    check(total > 0 && weightedX / total > 0.58, 'initial field ignored the brighter half of the source')
    // Raw cell hashes have the same coordinates on both backends.
    return grid ? random.join('') : null
}

const samples = new Map()
let browser
try {
    const baseUrl = await acquireServer(0, root, process.env.SHADE_EFFECTS_DIR)
    browser = await launchShaderTestBrowser()
    for (const backend of backends) {
        const page = await browser.newPage()
        const errors = []
        page.on('pageerror', error => errors.push(error.message))
        page.on('console', message => {
            if (['error', 'warning'].includes(message.type()) && !isReadbackPerformanceWarning(message.type(), message.text())) {
                errors.push(message.text())
            }
        })
        try {
            await page.goto(`${baseUrl}/shaders/tests/blank.html`)
            await page.setContent('<canvas width="64" height="64"></canvas>')
            await withPageDeadline(page, () => page.evaluate(async ({ backend, baseUrl, effects }) => {
                const { CanvasRenderer } = await import(`${baseUrl}/shaders/src/index.js`)
                const r = window.renderer = new CanvasRenderer({ canvas: document.querySelector('canvas'),
                    width: 64, height: 64, basePath: `${baseUrl}/shaders`, preferWebGPU: backend === 'webgpu' })
                await r.loadManifest()
                await r.loadEffects(['synth/solid', 'synth/gradient', 'synth3d/heightmap3d', 'render/render3d', ...effects])
                r.setLoopDuration(1)
            }, { backend, baseUrl, effects }))
            for (const id of effects) {
                const result = await withPageDeadline(page, () => page.evaluate(checkFields, {
                    backend, baseUrl, id, unwired: program(id, false), wired: program(id, true),
                }))
                assert.deepEqual(errors, [], `${backend} ${id} errors`)
                if (result !== null) {
                    if (samples.has(id)) assert.ok(result === samples.get(id), `${id} random cells differ between backends`)
                    samples.set(id, result)
                }
                console.log(`PASS ${backend} ${id}: layouts, seeded field, image input and reset`)
            }
        } finally {
            await page.close()
        }
    }
} finally {
    await browser?.close()
    await releaseServer()
}
