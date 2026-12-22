#!/usr/bin/env node
// Render native synth/cell chains on both GPU backends.
import assert from 'node:assert/strict'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { PNG } from 'pngjs'
import { checkCellRecord, loadSynthCases, matchesCellRecord, reportDifference } from './helpers/w25-synth.mjs'
import { compareFrames } from './agreement-cases.mjs'
import { launchShaderTestBrowser } from '../../scripts/lib/shader-test-browser.mjs'
import { isReadbackPerformanceWarning } from '../../scripts/lib/shader-parity-attestation.mjs'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
process.env.SHADE_PROJECT_ROOT = root
process.env.SHADE_EFFECTS_DIR = path.join(root, 'shaders/effects')

assert.equal(process.argv.length, 2, 'The render test uses only the prepared Hub catalog')

const WIDTH = 64
const HEIGHT = 64

const FEATURE_CASES = [
    {
        id: 'default-mono-omitted-smooth',
        dsl: 'search synth, filter\ncell(seed: 1, cellSmooth: 11).write(o0)\nrender(o0)',
        effects: ['synth/cell'],
    },
    {
        id: 'mono-explicit-smooth-zero',
        dsl: 'search synth, filter\ncell(seed: 1, cellSmooth: 0, scale: 40, cellScale: 75, variation: 25).write(o0)\nrender(o0)',
        effects: ['synth/cell'],
    },
    {
        id: 'shape-triangle-mono',
        dsl: 'search synth, filter\ncell(shape: triangle, seed: 3, scale: 30, cellScale: 70, cellSmooth: 15, speed: 2).write(o0)\nrender(o0)',
        effects: ['synth/cell'],
    },
    {
        id: 'monoInverse-numeric',
        dsl: 'search synth, filter\ncell(speed: 4, scale: 18, cellScale: 75, cellSmooth: 0, variation: 0).invert().write(o0)\nrender(o0)',
        effects: ['synth/cell', 'filter/invert'],
    },
    {
        id: 'monoInverse-symbolic-omitted-smooth',
        dsl: 'search synth, filter\ncell(scale: 25, cellScale: 75, seed: 2, cellSmooth: 11).invert().write(o0)\nrender(o0)',
        effects: ['synth/cell', 'filter/invert'],
    },
    {
        id: 'palette-defaults',
        dsl: 'search synth, filter\ncell(seed: 1, cellSmooth: 11).palette(index: netOfGems, rotation: fwd).write(o0)\nrender(o0)',
        effects: ['synth/cell', 'filter/palette'],
    },
    {
        id: 'palette-explicit-numeric',
        dsl: 'search synth, filter\ncell(speed: 1, scale: 17, cellScale: 75, cellSmooth: 50, variation: 0).palette(index: barstow, rotation: back, offset: 13, repeat: 2).write(o0)\nrender(o0)',
        effects: ['synth/cell', 'filter/palette'],
    },
    {
        id: 'from-override',
        dsl: 'search synth, filter\nfrom(synth, cell(shape: hexagon, scale: 20, cellScale: 75, cellSmooth: 30)).palette(index: barstow, rotation: none, offset: 15).write(o0)\nrender(o0)',
        effects: ['synth/cell', 'filter/palette'],
    },
]

function analyzePng(dataUrl) {
    const png = PNG.sync.read(Buffer.from(dataUrl.slice(dataUrl.indexOf(',') + 1), 'base64'))
    let nonZero = 0
    const colors = new Set()
    let rSum = 0
    let gSum = 0
    let bSum = 0
    const total = png.width * png.height
    for (let i = 0; i < png.data.length; i += 4) {
        const r = png.data[i]
        const g = png.data[i + 1]
        const b = png.data[i + 2]
        if (r || g || b) nonZero++
        colors.add((r << 16) | (g << 8) | b)
        rSum += r
        gSum += g
        bSum += b
    }
    return {
        png,
        nonZero,
        total,
        uniqueColors: colors.size,
        meanRgb: [rSum / total, gSum / total, bSum / total].map(v => Number(v.toFixed(1))),
    }
}

const corpusCases = loadSynthCases('synth/cell')
assert.equal(corpusCases.length, 34, 'Unexpected synth/cell corpus coverage')
const allCases = [...FEATURE_CASES, ...corpusCases]
checkCellRecord(corpusCases)
const allEffects = [...new Set(allCases.flatMap(c => c.effects))].sort()

const { acquireServer, releaseServer } = await import('../../vendor/shade-mcp/harness/index.js')
const baseUrl = await acquireServer(undefined, root, process.env.SHADE_EFFECTS_DIR)

const browser = await launchShaderTestBrowser()

async function renderBatch(serverUrl, backend, effectsToLoad, items) {
    const page = await browser.newPage({ viewport: { width: WIDTH, height: HEIGHT } })
    const errors = []
    page.on('pageerror', err => errors.push(err.message))
    page.on('console', msg => {
        if (isReadbackPerformanceWarning(msg.type(), msg.text())) return
        if (msg.type() === 'error') errors.push(msg.text())
    })
    await page.goto(`${serverUrl}/shaders/effects/manifest.json`)
    await page.setContent('<link rel="icon" href="data:,"><style>body{margin:0}canvas{display:block}</style>')
    const rendered = await page.evaluate(async ({ serverUrl, backend, effectsToLoad, items, width, height }) => {
        const { CanvasRenderer } = await import(`${serverUrl}/shaders/src/index.js`)
        const canvas = document.createElement('canvas')
        canvas.width = width
        canvas.height = height
        document.body.appendChild(canvas)
        const renderer = new CanvasRenderer({
            canvas,
            width,
            height,
            basePath: `${serverUrl}/shaders`,
            preferWebGPU: backend === 'webgpu',
        })
        await renderer.loadManifest()
        await renderer.loadEffects(effectsToLoad)
        let hardware
        const out = []
        for (const item of items) {
            try {
                await renderer.compile(item.dsl)
            } catch (e) {
                throw new Error(`${item.id}: ${e instanceof Error ? e.message : JSON.stringify(e)}`)
            }
            renderer.stop()
            await renderer.render(item.time ?? 0)
            await renderer.render(item.time ?? 0)
            await renderer.pipeline.backend.device?.queue.onSubmittedWorkDone()
            if (out.length === 0) {
                const { gl, device } = renderer.pipeline.backend
                const debug = gl?.getExtension('WEBGL_debug_renderer_info')
                const info = device?.adapterInfo
                hardware = debug ? gl.getParameter(debug.UNMASKED_RENDERER_WEBGL) :
                    info && !info.isFallbackAdapter ? `${info.vendor}/${info.architecture}` : null
            }
            out.push({
                id: item.id,
                hardware,
                backend: renderer.pipeline.backend.getName(),
                png: canvas.toDataURL('image/png'),
            })
        }
        return out
    }, { serverUrl, backend, effectsToLoad, items, width: WIDTH, height: HEIGHT })
    await page.close()
    assert.deepEqual(errors, [], `${backend}: browser errors: ${errors.join('; ')}`)
    for (const frame of rendered) assert.equal(frame.backend.toLowerCase(), backend, `${frame.id}: wrong backend`)
    return rendered
}

try {
    const items = allCases.map(c => ({ id: c.id, dsl: c.dsl, time: 0 }))
    const glFrames = await renderBatch(baseUrl, 'webgl2', allEffects, items)
    const gpuFrames = await renderBatch(baseUrl, 'webgpu', allEffects, items)

    const misses = []
    const glById = new Map(glFrames.map(r => [r.id, analyzePng(r.png)]))
    const gpuById = new Map(gpuFrames.map(r => [r.id, analyzePng(r.png)]))

    for (const c of allCases) {
        const gl = glById.get(c.id)
        const gpu = gpuById.get(c.id)
        assert.ok(gl.nonZero > 100 && gl.uniqueColors >= 4, `${c.id}: WebGL2 frame appears blank or flat`)
        assert.ok(gpu.nonZero > 100 && gpu.uniqueColors >= 4, `${c.id}: WebGPU frame appears blank or flat`)
        const cross = compareFrames(gl.png, gpu.png)
        const agreement = `${cross.differingPixels}/${cross.pixelCount} outside tolerance, maxDiff=${cross.maxDifference}`
        if (!cross.pass) {
            const near = matchesCellRecord(c, cross, glFrames[0].hardware, gpuFrames[0].hardware)
            reportDifference(c.id, gl.png, gpu.png, cross, near)
            if (!near) misses.push(c.id)
        }

        if (cross.pass) console.log(`PASS ${c.id}: WebGL2~WebGPU (${agreement}, nonZero=${gl.nonZero}/${gl.total}, unique=${gl.uniqueColors}, mean=${JSON.stringify(gl.meanRgb)})`)
    }
    assert.deepEqual(misses, [], `WebGL2 vs WebGPU diverged: ${misses.join(', ')}`)
    console.log(`All ${allCases.length} synth/cell render cases (${FEATURE_CASES.length} feature + ${corpusCases.length} bundled corpus) passed on WebGL2 and WebGPU.`)
} finally {
    await browser.close()
    await releaseServer(baseUrl)
}
