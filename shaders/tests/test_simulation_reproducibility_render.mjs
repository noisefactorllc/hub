#!/usr/bin/env node
/**
 * Every effect of the catalog on the fixed-step simulation clock, in a real
 * browser. Each effect runs as its agreement program (agreementProgram, every
 * parameter at its default).
 *
 * - The class: the pipeline's own state analysis (hasSimulation) finds state
 *   in exactly the effects of STATEFUL, and in no other.
 * - Each stateful effect starts from resetSimulation(0) on a one-second loop
 *   and renders across the loop wrap, from loop time 0 to 7/6, at 60, 30 and
 *   24 renders a second, as a preview and an export call render(t). The frames
 *   at the loop times all three share (every 1/6 s) are byte-identical: run to
 *   run at 60, and between the frame rates.
 *
 *   node shaders/tests/test_simulation_reproducibility_render.mjs [--backend webgl2|webgpu] [--only <namespace/effect>]
 */
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { agreementProgram } from './agreement-cases.mjs'
import { launchShaderTestBrowser } from '../../scripts/lib/shader-test-browser.mjs'
import { isReadbackPerformanceWarning } from '../../scripts/lib/shader-parity-attestation.mjs'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
process.env.SHADE_PROJECT_ROOT = root
process.env.SHADE_EFFECTS_DIR = path.join(root, 'shaders/effects')
const option = name => {
    const i = process.argv.indexOf(name)
    return i >= 0 ? process.argv[i + 1] : null
}
const backends = option('--backend') ? [option('--backend')] : ['webgl2', 'webgpu']
const only = option('--only')
// At 64 px the billboard program's frames do not change over the window.
const size = Number(option('--size') ?? 256)
// The shared loop times, in sixths of the loop: 0 to 7/6, across the wrap.
const SIXTHS = 7

/** The effects whose agreement program has simulation state. */
const STATEFUL = Object.freeze([
    'filter/convolutionFeedback', 'filter/feedback', 'filter/motionBlur', 'filter/temporalAberration',
    'filter3d/flow3d',
    'flows/apertureInk', 'flows/capillaryFan', 'flows/catherineWheel', 'flows/cloudLoom', 'flows/coralBreath',
    'flows/crosswind', 'flows/doubleHelix', 'flows/faultSmoke', 'flows/filamentBreaker',
    'flows/filamentColumn', 'flows/filamentConfluence', 'flows/filamentGyre', 'flows/filamentOrbit',
    'flows/filamentOverfall', 'flows/filamentRace', 'flows/filamentSquall', 'flows/filamentSurge',
    'flows/filamentTangle', 'flows/fluorescentBreaker', 'flows/fluorescentColumn',
    'flows/fluorescentConfluence', 'flows/fluorescentGyre', 'flows/fluorescentOrbit',
    'flows/fluorescentOverfall', 'flows/fluorescentRace', 'flows/fluorescentSquall', 'flows/fluorescentSurge',
    'flows/fluorescentTangle', 'flows/fountainPen', 'flows/frothBreaker', 'flows/frothColumn',
    'flows/frothConfluence', 'flows/frothGyre', 'flows/frothOrbit', 'flows/frothOverfall', 'flows/frothRace',
    'flows/frothSquall', 'flows/frothSurge', 'flows/frothTangle', 'flows/halfHitch', 'flows/haloFurnace',
    'flows/inkCurrent', 'flows/koiPond', 'flows/labyrinthGas', 'flows/moltenBreaker', 'flows/moltenColumn',
    'flows/moltenConfluence', 'flows/moltenGyre', 'flows/moltenOrbit', 'flows/moltenOverfall',
    'flows/moltenRace', 'flows/moltenSquall', 'flows/moltenSurge', 'flows/moltenTangle', 'flows/orbitalAsh',
    'flows/plasmaBreaker', 'flows/plasmaColumn', 'flows/plasmaConfluence', 'flows/plasmaGyre',
    'flows/plasmaOrbit', 'flows/plasmaOverfall', 'flows/plasmaRace', 'flows/plasmaSquall',
    'flows/plasmaSurge', 'flows/plasmaTangle', 'flows/pollenDrift', 'flows/quartzFume', 'flows/riftValley',
    'flows/riptide', 'flows/saltFlats', 'flows/seaHolly', 'flows/silkDelta', 'flows/sirenCoil',
    'flows/siroccoBreaker', 'flows/siroccoColumn', 'flows/siroccoConfluence', 'flows/siroccoGyre',
    'flows/siroccoOrbit', 'flows/siroccoOverfall', 'flows/siroccoRace', 'flows/siroccoSquall',
    'flows/siroccoSurge', 'flows/siroccoTangle', 'flows/spindle', 'flows/splitAtom', 'flows/sunkenBell',
    'flows/tidalArch', 'flows/tidalJet', 'flows/tyrianBreaker', 'flows/tyrianColumn',
    'flows/tyrianConfluence', 'flows/tyrianGyre', 'flows/tyrianOrbit', 'flows/tyrianOverfall',
    'flows/tyrianRace', 'flows/tyrianSquall', 'flows/tyrianSurge', 'flows/tyrianTangle', 'flows/undertow',
    'flows/vaporBloom',
    'points/attractor', 'points/buddhabrot', 'points/dla', 'points/flock', 'points/flow', 'points/heightGrid',
    'points/hydraulic', 'points/lenia', 'points/life', 'points/physarum', 'points/physical',
    'render/loopBegin', 'render/loopEnd', 'render/pointsBillboardRender', 'render/pointsEmit', 'render/pointsRender',
    'synth/cellularAutomata', 'synth/mnca', 'synth/navierStokes', 'synth/reactionDiffusion', 'synth/roll',
    'synth3d/cellularAutomata3d', 'synth3d/reactionDiffusion3d',
])

const manifest = JSON.parse(fs.readFileSync(path.join(root, 'shaders/effects/manifest.json'), 'utf8'))
const ids = Object.keys(manifest).filter(id => !only || id === only).sort()
assert.ok(ids.length > 0, `no effect matches ${only}`)
const programs = []
for (const id of ids) {
    let definition = (await import(`../effects/${id}/definition.js`)).default
    if (typeof definition === 'function') definition = new definition()
    const dsl = agreementProgram({ namespace: id.split('/')[0], instance: definition })
    const surface = [...dsl.matchAll(/\brender\(\s*(o\d+)\s*\)/g)].at(-1)?.[1] ?? 'o0'
    const flowRotation = id.startsWith('flows/') && !!definition.globals?.rotation
    programs.push({ id, dsl, surface, flowRotation })
}

const { acquireServer, releaseServer } = await import('../../vendor/shade-mcp/harness/index.js')
const baseUrl = await acquireServer(undefined, root, process.env.SHADE_EFFECTS_DIR)
const browser = await launchShaderTestBrowser()

// Whether the compiled program has simulation state.
async function classify(page, dsl) {
    return page.evaluate(async dsl => {
        const r = window.renderer
        await r.compile(dsl)
        r.stop()
        await r.pipeline.whenAsyncInitsSettled()
        return r.pipeline.hasSimulation
    }, dsl)
}

// From resetSimulation(0), render loop times 0 to SIXTHS/6 at `fps` renders a
// second of a one-second loop, wrapped to [0, 1) as a looping host passes them.
// Returns the sha256 of the render surface at each sixth.
async function run(page, { dsl, surface }, fps) {
    return page.evaluate(async ({ dsl, surface, fps, sixths }) => {
        const r = window.renderer
        await r.compile(dsl)
        r.stop()
        await r.pipeline.whenAsyncInitsSettled()
        r.pipeline.resetSimulation(0)
        const samples = []
        for (let k = 0; k * 6 <= sixths * fps; k++) {
            await r.render((k / fps) % 1)
            if ((k * 6) % fps !== 0) continue
            await r.pipeline.backend.device?.queue.onSubmittedWorkDone()
            const pixels = await r.pipeline.backend.readPixels(r.pipeline.surfaces.get(surface).read)
            const digest = await crypto.subtle.digest('SHA-256', pixels.data)
            samples.push(Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, '0')).join(''))
        }
        return samples
    }, { dsl, surface, fps, sixths: SIXTHS })
}

// A view edit must also turn particles born before motion stopped.
async function checkFlowRotation(page, id) {
    const result = await page.evaluate(async ({ baseUrl, name }) => {
        const { readRawRgbaTexture } = await import(`${baseUrl}/shaders/src/runtime/point-resource.js`)
        const r = window.renderer
        await r.compile(`search synth, render, flows
noise(seed: 1).pointsEmit(stateSize: x64, depth: 1, attrition: 0)
  .${name}(rotation: 0, motion: 0).pointsRender().write(o0)
render(o0)`)
        r.stop()
        await r.pipeline.whenAsyncInitsSettled()
        r.pipeline.resetSimulation(0)
        const pass = r.pipeline.graph.passes.find(p => p.effectFunc === name && p.outputs.outXYZ)
        const positions = async (tick, rotation) => {
            r.applyStepParameterValues({ [`step_${pass.stepIndex}`]: { rotation } })
            await r.render(tick / 60)
            const texture = r.pipeline.surfaces.get(pass.outputs.outXYZ.slice(7)).read
            return (await readRawRgbaTexture(r.pipeline.backend, texture)).data.slice()
        }
        const before = await positions(0, 0)
        const turned = await positions(1, 90)
        const held = await positions(2, 90)
        const restored = await positions(3, 0)
        let offAxis = 0, error = 0
        for (let i = 0; i < before.length; i += 4) {
            if (before[i + 3] < 0.5) continue
            if (Math.abs(before[i] - 0.5) > 0.05) offAxis++
            error = Math.max(error, Math.abs(turned[i] - (1 - before[i + 1])),
                Math.abs(turned[i + 1] - before[i]), Math.abs(turned[i + 2] - before[i + 2]))
            for (let j = i; j < i + 3; j++) {
                error = Math.max(error, Math.abs(held[j] - turned[j]), Math.abs(restored[j] - before[j]))
            }
        }
        return { offAxis, error }
    }, { baseUrl, name: id.split('/')[1] })
    assert.ok(result.offAxis > 0 && result.error < 1e-5, `${id} live rotation: ${JSON.stringify(result)}`)
}

// Motion holds particle positions, while tint and glints remain editable.
async function checkFrozenColor(page, id) {
    const result = await page.evaluate(async ({ baseUrl, name }) => {
        const { readRawRgbaTexture } = await import(`${baseUrl}/shaders/src/runtime/point-resource.js`)
        const r = window.renderer
        await r.compile(`search synth, render, flows
noise(seed: 1).pointsEmit(stateSize: x64, depth: 1, attrition: 0)
  .${name}(motion: 0, shading: 1, glint: 0).pointsRender().write(o0)
render(o0)`)
        r.stop()
        await r.pipeline.whenAsyncInitsSettled()
        r.pipeline.resetSimulation(0)
        const pass = r.pipeline.graph.passes.find(p => p.effectFunc === name && p.outputs.outXYZ)
        const read = async key => {
            const surface = r.pipeline.surfaces.get(pass.outputs[key].slice(7))
            return (await readRawRgbaTexture(r.pipeline.backend, surface.read)).data.slice()
        }
        await r.render(0)
        const initial = await read('outXYZ')
        const color = async (tick, shading, glint) => {
            r.applyStepParameterValues({ [`step_${pass.stepIndex}`]: { shading, glint } })
            await r.render(tick / 60)
            return read('outRGBA')
        }
        const base = await color(1, 1, 0)
        const tint = await color(2, 0, 0)
        const bright = await color(3, 1, 1)
        const restored = await color(4, 1, 0)
        const held = await color(5, 1, 0)
        const final = await read('outXYZ')
        const delta = (a, b) => {
            let peak = 0
            for (let i = 0; i < a.length; i += 4) {
                if (initial[i + 3] < 0.5 || final[i + 3] !== 1) continue
                if (Math.abs(initial[i] - 0.5) > 0.4 || Math.abs(initial[i + 1] - 0.5) > 0.4) continue
                for (let j = i; j < i + 3; j++) peak = Math.max(peak, Math.abs(a[j] - b[j]))
            }
            return peak
        }
        return { tint: delta(base, tint), glints: delta(base, bright), drift: delta(initial, final),
            restored: delta(base, restored), held: delta(restored, held) }
    }, { baseUrl, name: id.split('/')[1] })
    assert.ok(result.tint > 0 && result.glints > 0 && result.drift === 0 &&
        result.restored === 0 && result.held === 0, `${id} frozen color: ${JSON.stringify(result)}`)
}

let failures = 0
try {
    for (const backend of backends) {
        const page = await browser.newPage({ viewport: { width: size, height: size } })
        const errors = []
        page.on('pageerror', error => errors.push(error.message))
        page.on('console', message => {
            if (isReadbackPerformanceWarning(message.type(), message.text())) return
            if (['error', 'warning'].includes(message.type())) errors.push({ type: message.type(), text: message.text() })
        })
        try {
            await page.goto(`${baseUrl}/shaders/tests/blank.html`)
            await page.setContent(`<style>body{margin:0}canvas{display:block}</style><canvas width="${size}" height="${size}"></canvas>`)
            const actual = await page.evaluate(async ({ baseUrl, backend, size }) => {
                const { CanvasRenderer } = await import(`${baseUrl}/shaders/src/index.js`)
                window.renderer = new CanvasRenderer({ canvas: document.querySelector('canvas'), width: size, height: size,
                    basePath: `${baseUrl}/shaders`, preferWebGPU: backend === 'webgpu' })
                const manifest = await renderer.loadManifest()
                await renderer.loadEffects(Object.keys(manifest))
                renderer.setLoopDuration(1)
                // Held notes, so roll draws and scrolls them.
                const midi = renderer.setMidiState()
                midi.channels[1].noteOn(48, 110, { time: 0, order: 1 })
                midi.channels[3].noteOn(67, 75, { time: 0, order: 2 })
                await renderer.compile('search synth\n\nnoise()\n  .write(o0)\n\nrender(o0)\n')
                return renderer.pipeline.backend.getName().toLowerCase()
            }, { baseUrl, backend, size })
            assert.equal(actual, backend, 'the requested backend must execute')
            const stateful = []
            for (const program of programs) {
                const start = errors.length
                if (await classify(page, program.dsl)) stateful.push(program.id)
                if (program.id === 'scenery/livingStone') {
                    // This volume receives world light. Require its receiver warning on this compile alone.
                    assert.deepEqual(errors.splice(start), [{
                        type: 'warning',
                        text: '[noisemaker] S018: gi() at line 8 col 3 with mode "world" lights volumes and loaded meshes, but they send and stop no world light. This scene has 1',
                    }], backend + ' ' + program.id)
                }
            }
            assert.deepEqual(stateful, STATEFUL.filter(id => ids.includes(id)), `${backend}: the stateful effects`)
            console.log(`PASS ${backend}: ${stateful.length} of ${ids.length} effects have simulation state, as STATEFUL lists`)
            for (const program of programs.filter(p => stateful.includes(p.id))) {
                if (program.id.startsWith('flows/')) await checkFrozenColor(page, program.id)
                if (program.flowRotation) await checkFlowRotation(page, program.id)
                const at60 = await run(page, program, 60)
                const again = await run(page, program, 60)
                const at30 = await run(page, program, 30)
                const at24 = await run(page, program, 24)
                const distinct = new Set(at60).size
                const problems = []
                if (at60.length !== SIXTHS + 1) problems.push(`${at60.length} samples`)
                if (JSON.stringify(again) !== JSON.stringify(at60)) problems.push('two runs differ')
                if (JSON.stringify(at30) !== JSON.stringify(at60)) problems.push('30 renders a second differ from 60')
                if (JSON.stringify(at24) !== JSON.stringify(at60)) problems.push('24 renders a second differ from 60')
                if (distinct < 2) problems.push('no change over its frames')
                if (problems.length) {
                    failures++
                    console.log(`FAIL ${program.id} (${backend}): ${problems.join('; ')}`)
                } else {
                    console.log(`PASS ${program.id} (${backend}): ${SIXTHS + 1} frames across the wrap equal run to run and at 60, 30 and 24 renders a second (${distinct} distinct)`)
                }
            }
            assert.deepEqual(errors, [], `${backend} errors`)
        } finally {
            await page.close()
        }
    }
} finally {
    await browser.close()
    await releaseServer()
}
assert.equal(failures, 0, `${failures} stateful effect runs failed`)
