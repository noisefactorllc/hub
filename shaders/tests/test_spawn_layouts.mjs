#!/usr/bin/env node
// Read the live particle stores before projection, blending or camera clipping.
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

async function checkBirths({ backend, baseUrl, depth }) {
    const { readRawRgbaTexture } = await import(`${baseUrl}/shaders/src/runtime/point-resource.js`)
    const r = window.renderer
    const check = (ok, message) => {
        if (!ok) throw new Error(`${backend} depth ${depth}: ${message}`)
    }
    const compile = async (args, behavior = '', source = '') => {
        await r.compile(`search synth, points, render
${source}
solid().pointsEmit(stateSize: x64, depth: ${depth}, attrition: 0, ${args})${behavior}.pointsRender().write(o0)
render(o0)`)
        r.stop()
        await r.pipeline.whenAsyncInitsSettled()
        check(r.pipeline.backend.getName().toLowerCase() === backend, 'unexpected renderer fallback')
        check(r.pipeline.hasSimulation, 'expected particle simulation')
    }
    const pass = (effect, output) => {
        const found = r.pipeline.graph.passes.find(p => p.effectFunc === effect && p.outputs?.[output])
        check(found, `missing ${effect}.${output}`)
        return found
    }
    const edit = (p, changes) => r.applyStepParameterValues({ [`step_${p.stepIndex}`]: changes })
    const read = async (p, output) => {
        const surface = r.pipeline.surfaces.get(p.outputs[output].slice('global_'.length))
        const { width, height, data } = await readRawRgbaTexture(r.pipeline.backend, surface.read)
        check(width === 64 && height === 64 && data.every(Number.isFinite), `invalid ${p.program}.${output}`)
        return data
    }
    const birth = async (p, output = 'outXYZ') => {
        r.pipeline.resetSimulation(0)
        await r.render(0)
        return read(p, output)
    }
    const equal = (a, b) => a.every((value, i) => value === b[i])
    const close = (a, b) => Math.abs(a - b) < 0.00001

    // A linear black-to-white field along X avoids any Y-axis convention.
    const ramp = 'gradient(type: fourCorners, colorCount: 4, color1: #000000, color2: #ffffff, color3: #000000, color4: #ffffff).write(o1)'
    await compile('layout: random, diffuseTex: read(o1)', '', ramp)
    const emit = pass('pointsEmit', 'outXYZ')
    const layouts = ['random', 'grid', 'center', 'ring', 'clusters', 'spiral', 'bars',
        'cross', 'border', 'radial', 'wave', 'checker', 'corners', 'image']
    const positions = new Map()
    for (const [layout, name] of layouts.entries()) {
        edit(emit, { layout, seed: 1 })
        const xyz = await birth(emit)
        check(equal(xyz, await birth(emit)), `${name} failed to reproduce after reset`)
        let sumX = 0
        for (let i = 0; i < xyz.length; i += 4) {
            check(xyz[i] >= 0 && xyz[i] <= 1 && xyz[i + 1] >= 0 && xyz[i + 1] <= 1 &&
                Math.abs(xyz[i + 2]) <= depth / 2 && xyz[i + 3] > 1.5, `${name} invalid birth at slot ${i / 4}`)
            sumX += xyz[i]
        }
        if (name === 'image') check(sumX / (xyz.length / 4) > 0.60, 'image births ignore the luminance ramp')
        for (const [other, prior] of positions) check(!equal(prior, xyz), `${name} duplicates ${other}`)
        positions.set(name, xyz)
        if (name !== 'grid') {
            edit(emit, { seed: 2 })
            const changed = await birth(emit)
            check(!equal(xyz, changed), `${name} ignores seed`)
            if (name === 'random') {
                check(changed.some((x, i) => i % 4 === 0 && i + 4 < xyz.length && x !== xyz[i + 4]),
                    'incrementing seed just shifts the slot sequence')
            }
        }
    }

    const grid = positions.get('grid')
    edit(emit, { layout: 1, seed: 1, layoutScale: 0.25, layoutOffsetX: 0.125, layoutOffsetY: -0.125, layoutOffsetZ: 0.25 })
    const shifted = await birth(emit)
    const side = depth ? 16 : 64
    for (let i = 0; i < grid.length; i += 4) {
        const slot = i / 4
        const x = (slot % side + 0.5) / side
        const y = (Math.floor(slot / side) % side + 0.5) / side
        const z = ((Math.floor(slot / (side * side)) + 0.5) / side - 0.5) * depth
        check(grid[i] === x && grid[i + 1] === y && grid[i + 2] === z, `grid lost texel center ${slot}`)
        check(close(shifted[i], 0.625 + (x - 0.5) * 0.5) && close(shifted[i + 1], 0.375 + (y - 0.5) * 0.5) &&
            close(shifted[i + 2], z * 0.5 + depth * 0.25), `grid scale or offset at slot ${slot}`)
    }
    await compile('layout: image')
    check(equal(positions.get('random'), await birth(pass('pointsEmit', 'outXYZ'))), 'unwired image fallback differs from random')

    // Drive the host's actual edit path without clearing the whole simulation.
    const { ProgramState } = await import(`${baseUrl}/demo/shaders/lib/program-state.js`)
    const dsl = `search synth, points, render
solid().pointsEmit(stateSize: x64, depth: ${depth}, layout: grid).pointsRender().write(o0)
solid().pointsEmit(stateSize: x64, seed: 9).pointsRender().write(o1)
render(o0)`
    await r.compile(dsl)
    r.stop()
    const state = new ProgramState({ renderer: r })
    state.fromDsl(dsl)
    const [first, second] = r.pipeline.graph.passes.filter(p => p.effectFunc === 'pointsEmit' && p.outputs.outXYZ)
    r.pipeline.resetSimulation(0)
    await r.render(0)
    const other = await read(second, 'outXYZ')
    const key = 'step_' + first.stepIndex
    for (const layout of [4, 10, 1]) {
        state.setValue(key, 'layout', layout)
        await r.render(0)
        const edited = await read(first, 'outXYZ')
        const unchanged = await read(second, 'outXYZ')
        check(equal(edited, positions.get(layouts[layout])), 'live layout failed to reseed ' + layouts[layout])
        check(unchanged.every((v, i) => i % 4 === 3 ? v === 1 : v === other[i]), 'sibling emitter was reset')
    }

    // Thomas starts at the origin with an extent of seven and a span of ten.
    // Direct planar draws keep camera units, while volumes stay normalized.
    await compile('layout: grid', '.attractor(attractor: thomas, startSpread: 0.5)')
    const orbit = await birth(pass('attractor', 'outXYZ'))
    for (let i = 0; i < orbit.length; i += 4) {
        const projected = v => depth ? 0.5 + (v - 0.5) * 0.35 : (v - 0.5) * 28
        check(close(orbit[i], projected(grid[i])) && close(orbit[i + 1], projected(grid[i + 1])) &&
            close(orbit[i + 2], grid[i + 2] * 0.35), `attractor ignored emitter slot ${i / 4}`)
    }

    await compile('layout: grid', '.life(typeCount: 4, speciesLayout: gradient)')
    const life = pass('life', 'outData')
    const species = await birth(life, 'outData')
    edit(life, { speciesRotation: 180 })
    await r.render(1 / 60)
    const held = await read(life, 'outData')
    const rotated = await birth(life, 'outData')
    for (let i = 0; i < species.length; i += 4) {
        const type = Math.floor(grid[i] * 4)
        check(species[i] === type && species[i + 1] > 0 && held[i] === type && rotated[i] === 3 - type,
            `species assignment, persistence or rotation at slot ${i / 4}`)
    }

    await compile('layout: grid', '.dla(anchorLayout: corners, anchorScale: 0.3, anchorCount: 16, anchorDensity: 0.25, iterations: 1)')
    const dla = pass('dla', 'outXYZ')
    const grains = await birth(dla)
    const walk = await read(pass('dla', 'fragColor'), 'fragColor')
    let anchors = 0, walkers = 0
    for (let i = 0; i < walk.length; i += 4) {
        const age = walk[i + 3]
        if (age > 0 && age < 8388608) walkers++
        if (age > -65536) continue
        anchors++
        const corner = v => Math.abs(v) > 0.15 && Math.abs(v) < 0.38
        check(corner(grains[i] - 0.5) && corner(grains[i + 1] - 0.5) && (!depth || corner(grains[i + 2] / depth)),
            `DLA root outside corners at slot ${i / 4}`)
    }
    check(anchors > 1 && walkers > 0, `DLA yielded ${anchors} anchors and ${walkers} walkers`)
}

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
            await page.setContent('<canvas width="128" height="128"></canvas>')
            await withPageDeadline(page, () => page.evaluate(async ({ backend, baseUrl }) => {
                const { CanvasRenderer } = await import(`${baseUrl}/shaders/src/index.js`)
                const r = window.renderer = new CanvasRenderer({ canvas: document.querySelector('canvas'),
                    width: 128, height: 128, basePath: `${baseUrl}/shaders`, preferWebGPU: backend === 'webgpu' })
                await r.loadManifest()
                await r.loadEffects(['synth/solid', 'synth/gradient', 'render/pointsEmit', 'points/attractor',
                    'points/life', 'points/dla', 'render/pointsRender'])
                r.setLoopDuration(1)
            }, { backend, baseUrl }))
            for (const depth of [0, 0.75]) {
                await withPageDeadline(page, () => page.evaluate(checkBirths, { backend, baseUrl, depth }))
                assert.deepEqual(errors, [], `${backend} depth ${depth} errors`)
                console.log(`PASS ${backend} depth ${depth}: emitter layouts and particle births`)
            }
        } finally {
            await page.close()
        }
    }
} finally {
    await browser?.close()
    await releaseServer()
}
