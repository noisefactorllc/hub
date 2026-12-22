#!/usr/bin/env node
// Render native synth/shape chains on both GPU backends.
import assert from 'node:assert/strict'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { PNG } from 'pngjs'
import { loadSynthCases, reportDifference } from './helpers/w25-synth.mjs'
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
        id: 'default-sulphur',
        dsl: 'search synth, filter\nshape().palette(index: sulphur, rotation: fwd).write(o0)\nrender(o0)',
    },
    {
        id: 'palette-none',
        dsl: 'search synth, filter\nshape().write(o0)\nrender(o0)',
    },
    {
        id: 'palette-numeric-32-back',
        dsl: 'search synth, filter\nshape().palette(index: netOfGems, rotation: back, offset: 16, repeat: 2).write(o0)\nrender(o0)',
    },
    {
        id: 'fractional-speeds-and-wrap',
        dsl: 'search synth, filter\nshape(loopAOffset: square, loopBOffset: diamond, loopAScale: 25, loopBScale: 40, speedA: 50, speedB: -25, wrap: false).palette(index: netOfGems, rotation: none).write(o0)\nrender(o0)',
    },
    {
        id: 'noise-offset-defines',
        dsl: 'search synth, filter\nfrom(synth, shape(loopAOffset: noiseBSpline3x3, loopBOffset: noiseSine, seed: 7)).from(filter, palette(index: sulphur, rotation: fwd)).write(o0)\nrender(o0)',
    },
    {
        id: 'explicit-from-override',
        dsl: 'search synth, filter\nfrom(synth, shape(loopAOffset: hexagon, loopBOffset: circle)).palette(index: afterimage, rotation: fwd).write(o0)\nrender(o0)',
    },
    {
        id: 'cycle-off-t0',
        dsl: 'search synth, filter\nshape(speedA: 50, speedB: 50).palette(index: sulphur, rotation: none).write(o0)\nrender(o0)',
        verifyCyclePair: 'off',
    },
    {
        id: 'cycle-fwd-t0',
        dsl: 'search synth, filter\nshape(speedA: 50, speedB: 50).palette(index: sulphur, rotation: fwd).write(o0)\nrender(o0)',
        verifyCyclePair: 'fwd',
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

function diffPngs(a, b) {
    assert.equal(a.width, b.width)
    assert.equal(a.height, b.height)
    let mismatch = 0
    let maxDiff = 0
    let absSum = 0
    const pixels = a.width * a.height
    for (let i = 0; i < a.data.length; i += 4) {
        let pd = 0
        for (let c = 0; c < 3; c++) {
            const d = Math.abs(a.data[i + c] - b.data[i + c])
            absSum += d
            if (d > pd) pd = d
        }
        const da = Math.abs(a.data[i + 3] - b.data[i + 3])
        if (da > pd) pd = da
        if (pd > 0) mismatch++
        if (pd > maxDiff) maxDiff = pd
    }
    return {
        mismatch,
        pixels,
        maxDiff,
        meanRgbAbsDiff: Number((absSum / (pixels * 3)).toFixed(2)),
    }
}

const corpusCases = loadSynthCases('synth/shape')
assert.equal(corpusCases.length, 59, 'Unexpected synth/shape corpus coverage')
assert.deepEqual(corpusCases.filter(c => c.excludedBlank).map(c => c.id), ['corpus/classic/when-squares-attack'])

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
        if (effectsToLoad === 'ALL') {
            await renderer.loadEffects(Object.keys(renderer.manifest))
        } else {
            await renderer.loadEffects(effectsToLoad)
        }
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
            out.push({
                id: item.id,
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
    const featureItems = []
    for (const c of FEATURE_CASES) {
        featureItems.push({ id: c.id, dsl: c.dsl, time: 0 })
        if (c.verifyCyclePair) {
            featureItems.push({ id: `${c.id}@t0.25`, dsl: c.dsl, time: 0.25 })
        }
    }

    const glFeatures = await renderBatch(baseUrl, 'webgl2', ['synth/shape', 'filter/palette'], featureItems)
    const gpuFeatures = await renderBatch(baseUrl, 'webgpu', ['synth/shape', 'filter/palette'], featureItems)

    const misses = []
    const glById = new Map(glFeatures.map(r => [r.id, analyzePng(r.png)]))
    const gpuById = new Map(gpuFeatures.map(r => [r.id, analyzePng(r.png)]))

    for (const c of FEATURE_CASES) {
        const gl = glById.get(c.id)
        const gpu = gpuById.get(c.id)
        assert.ok(gl.nonZero > 100 && gl.uniqueColors > 8, `${c.id}: WebGL2 frame appears blank or flat`)
        assert.ok(gpu.nonZero > 100 && gpu.uniqueColors > 8, `${c.id}: WebGPU frame appears blank or flat`)
        const cross = compareFrames(gl.png, gpu.png)
        const agreement = `${cross.differingPixels}/${cross.pixelCount} outside tolerance, maxDiff=${cross.maxDifference}`
        if (!cross.pass) {
            reportDifference(c.id, gl.png, gpu.png, cross)
            misses.push(c.id)
        }

        if (cross.pass) console.log(`PASS ${c.id}: WebGL2~WebGPU (${agreement}, nonZero=${gl.nonZero}/${gl.total}, unique=${gl.uniqueColors}, mean=${JSON.stringify(gl.meanRgb)})`)
    }

    // Verify cyclePalette: off vs forward match at t=0 and diverge at t=0.25 on both backends.
    for (const [label, byId] of [['WebGL2', glById], ['WebGPU', gpuById]]) {
        assert.equal(diffPngs(byId.get('cycle-off-t0').png, byId.get('cycle-fwd-t0').png).mismatch, 0, `${label}: cycle off/fwd must match at t=0`)
        assert.ok(diffPngs(byId.get('cycle-off-t0@t0.25').png, byId.get('cycle-fwd-t0@t0.25').png).mismatch > 100, `${label}: cycle fwd must diverge from off at t=0.25`)
    }

    const corpusItems = corpusCases.map(c => ({ id: c.id, dsl: c.dsl, time: c.time }))
    const glCorpus = await renderBatch(baseUrl, 'webgl2', 'ALL', corpusItems)
    const gpuCorpus = await renderBatch(baseUrl, 'webgpu', 'ALL', corpusItems)
    const glCorpusMap = new Map(glCorpus.map(r => [r.id, analyzePng(r.png)]))
    const gpuCorpusMap = new Map(gpuCorpus.map(r => [r.id, analyzePng(r.png)]))
    for (const c of corpusCases) {
        if (c.excludedBlank) continue
        const gl = glCorpusMap.get(c.id)
        const gpu = gpuCorpusMap.get(c.id)
        assert.ok(gl.nonZero > 0, `${c.id}: WebGL2 corpus frame is blank`)
        assert.ok(gpu.nonZero > 0, `${c.id}: WebGPU corpus frame is blank`)
    }
    const activeCount = corpusCases.filter(c => !c.excludedBlank).length
    assert.deepEqual(misses, [], `WebGL2 vs WebGPU diverged: ${misses.join(', ')}`)
    console.log(`All ${FEATURE_CASES.length} synth/shape render cases and ${activeCount} active (+${corpusCases.length - activeCount} pre-existing empty) corpus programs passed on WebGL2 and WebGPU.`)
} finally {
    await browser.close()
    await releaseServer(baseUrl)
}
