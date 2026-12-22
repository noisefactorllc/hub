#!/usr/bin/env node
// Render native synth/noise chains on both GPU backends.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { PNG } from 'pngjs'
import { reportDifference } from './helpers/w25-synth.mjs'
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
        id: 'default-hsv',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: hsv).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'mono-ridges',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: mono, ridges: true).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'srgb-hue-rotate',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: srgb, hueRotation: 120).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'oklab',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: oklab, hueRotation: 210).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'hsv-hue-range',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: hsv, hueRotation: 45, hueRange: 65).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'scale-and-fractional-speed',
        dsl: 'search synth, filter\nnoise(seed: 1, scaleX: 40, scaleY: 80, speed: 65, colorMode: hsv).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'refract-color',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: hsv).refract(amount: 35).write(o0)\nrender(o0)',
        effects: ['synth/noise', 'filter/refract'],
    },
    {
        id: 'refract-topology',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: hsv).refract(amount: 35).write(o0)\nrender(o0)',
        effects: ['synth/noise', 'filter/refract'],
    },
    {
        id: 'refract-colorTopology',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: hsv).refract(amount: 35).write(o0)\nrender(o0)',
        effects: ['synth/noise', 'filter/refract'],
    },
    {
        id: 'kaleido-static',
        dsl: 'search synth, filter\nnoise(seed: 1, speed: 0, colorMode: hsv).kaleido(sides: 6, metric: hexagon, speed: 0).write(o0)\nrender(o0)',
        effects: ['synth/noise', 'filter/kaleido'],
        verifyStaticAtT05: true,
    },
    {
        id: 'palette-defaults',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: mono).palette(index: fiveG, rotation: fwd).write(o0)\nrender(o0)',
        effects: ['synth/noise', 'filter/palette'],
    },
    {
        id: 'palette-explicit',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: mono).palette(index: afterimage, rotation: back, offset: 13, repeat: 2).write(o0)\nrender(o0)',
        effects: ['synth/noise', 'filter/palette'],
    },
    {
        id: 'palette-mode-hsv',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: hsv, hueRotation: 358).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'combined-chain',
        dsl: 'search synth, filter\nfrom(synth, noise(seed: 1, scaleX: 40, scaleY: 60, colorMode: mono)).refract(amount: 35).kaleido(sides: 6, metric: hexagon, speed: 0).palette(index: afterimage, rotation: fwd).write(o0)\nrender(o0)',
        effects: ['synth/noise', 'filter/refract', 'filter/kaleido', 'filter/palette'],
    },
    {
        id: 'srgb-hue-0',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: srgb, hueRotation: 0).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'srgb-hue-179',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: srgb, hueRotation: 179).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'srgb-hue-360',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: srgb, hueRotation: 360).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'oklab-hue-0',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: oklab, hueRotation: 0).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'oklab-hue-179',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: oklab, hueRotation: 179).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'oklab-hue-360',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: oklab, hueRotation: 360).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'hsv-hue-0',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: hsv, hueRotation: 0).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'hsv-hue-179',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: hsv, hueRotation: 179).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'hsv-hue-360',
        dsl: 'search synth, filter\nnoise(seed: 1, colorMode: hsv, hueRotation: 360).write(o0)\nrender(o0)',
        effects: ['synth/noise'],
    },
    {
        id: 'blaster-qozv9q',
        dsl: 'search synth, points, render, filter, mixer\nlet osc3 = osc(type: noise, max: 0.3, speed: 2, offset: 0.49, seed: 7647)\nfrom(synth, noise(type: constant, octaves: 3, scaleX: 79.99, scaleY: 100, hueRotation: 129.97, hueRange: 68.35, colorMode: hsv)).refract(amount: osc3).write(o0)\nrender(o0)',
        effects: ['synth/noise', 'filter/refract'],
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

const { acquireServer, releaseServer } = await import('../../vendor/shade-mcp/harness/index.js')
const baseUrl = await acquireServer(undefined, root, process.env.SHADE_EFFECTS_DIR)

const browser = await launchShaderTestBrowser()

async function renderBatch(serverUrl, backend, effectsToLoad, items, routeOverlay = null) {
    const page = await browser.newPage({ viewport: { width: WIDTH, height: HEIGHT } })
    const errors = []
    page.on('pageerror', err => errors.push(err.message))
    page.on('console', msg => {
        if (isReadbackPerformanceWarning(msg.type(), msg.text())) return
        if (msg.type() === 'error') errors.push(msg.text())
    })
    if (routeOverlay) {
        await page.route('**/*', route => {
            const url = new URL(route.request().url())
            const hit = routeOverlay.get(url.pathname)
            if (hit !== undefined) {
                const contentType = url.pathname.endsWith('.js')
                    ? 'application/javascript; charset=utf-8'
                    : url.pathname.endsWith('.json')
                        ? 'application/json; charset=utf-8'
                        : 'text/plain; charset=utf-8'
                return route.fulfill({ status: 200, contentType, body: hit })
            }
            return route.continue()
        })
    }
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
    const allEffects = [...new Set(FEATURE_CASES.flatMap(c => c.effects))].sort()
    const items = []
    for (const c of FEATURE_CASES) {
        items.push({ id: c.id, dsl: c.dsl, time: 0 })
        if (c.verifyStaticAtT05) {
            items.push({ id: `${c.id}@t0.5`, dsl: c.dsl, time: 0.5 })
        }
    }

    const glFrames = await renderBatch(baseUrl, 'webgl2', allEffects, items)
    const gpuFrames = await renderBatch(baseUrl, 'webgpu', allEffects, items)

    const misses = []
    const glById = new Map(glFrames.map(r => [r.id, analyzePng(r.png)]))
    const gpuById = new Map(gpuFrames.map(r => [r.id, analyzePng(r.png)]))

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

        if (c.verifyStaticAtT05) {
            const t05Gl = glById.get(`${c.id}@t0.5`)
            const t05Gpu = gpuById.get(`${c.id}@t0.5`)
            assert.equal(diffPngs(gl.png, t05Gl.png).mismatch, 0, `${c.id}: kaleido(speed: 0) must stay static on WebGL2`)
            assert.equal(diffPngs(gpu.png, t05Gpu.png).mismatch, 0, `${c.id}: kaleido(speed: 0) must stay static on WebGPU`)
        }

        if (cross.pass) console.log(`PASS ${c.id}: WebGL2~WebGPU (${agreement}, nonZero=${gl.nonZero}/${gl.total}, unique=${gl.uniqueColors}, mean=${JSON.stringify(gl.meanRgb)})`)
    }
    // GLSL ES leaves % undefined for negative operands. Exercise an unsigned
    // lowering even on drivers that happen to return a signed remainder.
    const wrapped = items.find(item => item.id === 'blaster-qozv9q')
    const shader = '/shaders/effects/synth/noise/glsl/noise.glsl'
    const source = readFileSync(path.join(root, shader), 'utf8')
    const unsigned = source.replace(/\b(\w+) % modulus;/, 'int(uint($1) % uint(modulus));')
    assert.notEqual(unsigned, source, 'expected the lattice remainder in the noise shader')
    let served = false
    const [probe] = await renderBatch(baseUrl, 'webgl2', allEffects, [wrapped], {
        get(name) {
            if (name !== shader) return
            served = true
            return unsigned
        },
    })
    assert.ok(served, 'expected the unsigned remainder probe to load')
    const delta = diffPngs(glById.get(wrapped.id).png, analyzePng(probe.png).png)
    assert.equal(delta.mismatch, 0, `${wrapped.id}: unsigned lattice remainder changed ${delta.mismatch} pixels, maxDiff=${delta.maxDiff}`)
    assert.deepEqual(misses, [], `WebGL2 vs WebGPU diverged: ${misses.join(', ')}`)
    console.log(`All ${FEATURE_CASES.length} synth/noise render cases passed on WebGL2 and WebGPU.`)
} finally {
    await browser.close()
    await releaseServer(baseUrl)
}
