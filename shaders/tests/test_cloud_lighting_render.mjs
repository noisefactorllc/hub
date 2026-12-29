import assert from 'node:assert/strict'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { launchShaderTestBrowser } from '../../scripts/lib/shader-test-browser.mjs'
import { withPageDeadline } from '../../scripts/lib/agreement-browser.mjs'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
process.env.SHADE_EFFECTS_DIR = path.join(root, 'shaders/effects')
process.env.SHADE_PROJECT_ROOT = root
const { acquireServer, releaseServer } = await import('../../vendor/shade-mcp/harness/index.js')
const baseUrl = await acquireServer(0, root, process.env.SHADE_EFFECTS_DIR)
const width = 1280
const height = 720

async function checkClouds({ baseUrl, backend, width, height }) {
    const { CanvasRenderer } = await import(`${baseUrl}/shaders/src/renderer/canvas.js`)
    const canvas = document.createElement('canvas')
    canvas.width = width
    canvas.height = height
    document.body.appendChild(canvas)
    const renderer = new CanvasRenderer({
        canvas, width, height, basePath: `${baseUrl}/shaders`,
        preferWebGPU: backend === 'webgpu', useBundles: false,
    })
    await renderer.loadManifest()
    const scenes = ['gildedFilaments', 'milkGlassSky', 'highCirrus', 'stormAnvil']
    await renderer.loadEffects(scenes.map(name => 'clouds/' + name))

    async function compile(name, params = '') {
        await renderer.compile(`search clouds\n${name}(${params}).write(o0)\nrender(o0)`)
        renderer.stop()
        const p = renderer.pipeline
        if (p.backend.getName().toLowerCase() !== backend) throw new Error('Backend fallback')
        if (p.graph.passes.filter(pass => pass.effectKey === 'clouds.' + name).length !== 2) {
            throw new Error(`${name} must run the volume and lens passes`)
        }
        return p
    }
    async function draw(p, t) {
        await renderer.render(t)
        if (p.lastPassCount !== p.graph.passes.length) throw new Error('Incomplete cloud frame')
    }
    async function finish(gpu) {
        const gl = gpu.gl
        if (!gl) return gpu.device.queue.onSubmittedWorkDone()
        gl.bindFramebuffer(gl.FRAMEBUFFER, null)
        gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4))
        if (gl.isContextLost() || gl.getError() !== gl.NO_ERROR) throw new Error('WebGL read failed')
    }
    async function pixels(p, t) {
        await draw(p, t)
        const frame = await p.backend.readPixels(p.surfaces.get('o0').read)
        if (frame.data.length !== width * height * 4) throw new Error('Unexpected output size')
        return frame.data.slice()
    }
    function changes(a, b) {
        let count = 0
        for (let i = 0; i < a.length; i += 4) {
            if (a[i + 3] !== 255 || b[i + 3] !== 255) throw new Error('Unexpected cloud alpha')
            if (a[i] !== b[i] || a[i + 1] !== b[i + 1] || a[i + 2] !== b[i + 2]) count++
        }
        return count
    }

    const fps = {}
    for (const name of scenes) {
        const p = await compile(name)
        const gpu = p.backend
        const gl = gpu.gl
        const info = gpu.device?.adapterInfo
        const device = gl ? gl.getParameter(gl.getExtension('WEBGL_debug_renderer_info')?.UNMASKED_RENDERER_WEBGL || gl.RENDERER)
            : [info?.vendor, info?.architecture, info?.description].join(' ').trim()
        if (!device || info?.isFallbackAdapter || /swiftshader|llvmpipe|software|lavapipe/i.test(device)) {
            throw new Error('Cloud throughput requires hardware acceleration')
        }
        p.setLoopRunning(true)
        const start = await pixels(p, 0)
        for (let i = 1; i <= 12; i++) await draw(p, i / 600)
        // Drain both ends of the batch. Keep readbacks out of the timed loop.
        await finish(gpu)
        const then = performance.now()
        const frames = 60
        for (let i = 0; i < frames; i++) await draw(p, (13 + i) / 600)
        await finish(gpu)
        fps[name] = frames * 1000 / (performance.now() - then)
        if (!changes(start, await pixels(p, 0.25))) throw new Error(name + ' did not animate')
        if (changes(start, await pixels(p, 1))) throw new Error(name + ' did not loop')
        p.setLoopRunning(false)
    }

    const capture = async params => pixels(await compile('milkGlassSky', params), 0.19)
    const positional = await capture('1, 0, 0, 0.7, 0.5, 0.5, 0.6, 0.65, 0.325, 0.123')
    const named = await capture('zoom: 1, rotation: 0, phase: 0, motion: 0.7, form: 0.5, spread: 0.5, detail: 0.6, lighting: 0.65, focus: 0.325, aperture: 0.123')
    if (changes(positional, named)) throw new Error('Cloud controls changed positional lens arguments')
    const baseline = await capture('')
    const controls = {}
    for (const param of ['sunDisc: false', 'sunElevation: 0.2', 'sunPower: 0', 'sunTint: #ff6633',
        'skyTint: #3366ff', 'skyLight: 0', 'scattering: 0', 'hazeAmount: 1', 'lensFlare: 1']) {
        controls[param] = changes(baseline, await capture(param))
    }
    const hidden = changes(await capture('sunElevation: -1, lensFlare: 0'), await capture('sunElevation: -1, lensFlare: 1'))
    const unlit = changes(await capture('sunPower: 0, lensFlare: 0'), await capture('sunPower: 0, lensFlare: 1'))
    async function turned(flare) {
        const p = await compile('milkGlassSky', 'lensFlare: ' + flare)
        renderer.camera.set({ target: [0, 0, 10] })
        return pixels(p, 0.19)
    }
    const away = await turned(0)
    if (!changes(away, baseline)) throw new Error('The camera did not rotate')
    if (changes(away, await turned(1))) throw new Error('Sun behind the camera produced a flare')
    return { fps, controls, hidden, unlit }
}

let browser
try {
    browser = await launchShaderTestBrowser()
    for (const backend of ['webgl2', 'webgpu']) {
        const page = await browser.newPage({ viewport: { width, height } })
        const errors = []
        page.on('pageerror', error => errors.push(error.message))
        page.on('console', message => { if (message.type() === 'error') errors.push(message.text()) })
        await page.goto(`${baseUrl}/shaders/tests/blank.html`)
        const result = await withPageDeadline(page, () => page.evaluate(checkClouds, { baseUrl, backend, width, height }))
        await page.close()
        console.log(backend, result)
        assert.deepEqual(errors, [])
        for (const [name, fps] of Object.entries(result.fps)) {
            assert.ok(Number.isFinite(fps) && fps >= 60, `${backend} ${name} rendered ${fps} FPS at ${width}×${height}`)
        }
        for (const [param, count] of Object.entries(result.controls)) {
            assert.ok(count > 0, `${backend} ignored ${param}`)
        }
        assert.ok(result.controls['sunDisc: false'] < width * height * 0.01, 'Hiding the disc changed the scene lighting')
        assert.equal(result.hidden, 0, 'Offscreen sun produced a flare')
        assert.equal(result.unlit, 0, 'Unlit sun produced a flare')
    }
} finally {
    await browser?.close()
    await releaseServer()
}
