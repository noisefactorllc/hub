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

async function renderChecks({ baseUrl, backend, suite }) {
    const { CanvasRenderer } = await import(`${baseUrl}/shaders/src/renderer/canvas.js`)
    const [width, height] = suite === 'floral' ? [912, 800] : [1280, 720]
    const canvas = document.createElement('canvas')
    canvas.width = width
    canvas.height = height
    document.body.appendChild(canvas)
    const renderer = new CanvasRenderer({
        canvas, width, height, basePath: baseUrl + '/shaders',
        preferWebGPU: backend === 'webgpu', useBundles: false,
    })
    await renderer.loadManifest()
    async function compile(source) {
        await renderer.compile(source + '.write(o0)\nrender(o0)')
        renderer.stop()
        const p = renderer.pipeline
        if (p.backend.getName().toLowerCase() !== backend) throw new Error('Unexpected backend fallback')
        p.setLoopRunning(true)
        return p
    }
    async function draw(p, time) {
        await renderer.render(time)
        if (p.lastPassCount !== p.graph.passes.length) throw new Error('Incomplete frame')
    }
    async function frame(p, time) {
        await draw(p, time)
        return (await p.backend.readPixels(p.surfaces.get('o0').read)).data.slice()
    }
    function delta(a, b) {
        if (a.length !== width * height * 4 || a.length !== b.length) throw new Error('Wrong frame size')
        let sum = 0
        for (let i = 0; i < a.length; i++) sum += Math.abs(a[i] - b[i])
        return sum / a.length
    }
    if (suite === 'floral') {
        await renderer.loadEffects(['synth/solid', 'filter/floral'])
        const floral = (color, args) => compile(`search synth, filter\nsolid(color: #${color}).floral(seed: 17, ${args})`)
        // Count spaces enclosed by the vine network, ignoring antialiasing and border fragments.
        async function enclosed(color) {
            const p = await floral(color, 'motion: 0, stemColor: #ffffff, flowerColor: #000000, leafColor: #000000, bgColor: #000000')
            const pixels = await frame(p, 0)
            const queue = new Uint32Array(width * height)
            let count = 0
            for (let start = 0; start < queue.length; start++) {
                if (pixels[start * 4] >= 128) continue
                let size = 0
                let border = false
                function visit(i) {
                    if (pixels[4 * i] >= 128) return
                    pixels[4 * i] = 255
                    queue[size++] = i
                }
                visit(start)
                for (let head = 0; head < size; head++) {
                    const i = queue[head]
                    const x = i % width
                    if (!x || x === width - 1 || i < width || i >= width * (height - 1)) border = true
                    if (x) visit(i - 1)
                    if (x < width - 1) visit(i + 1)
                    if (i >= width) visit(i - width)
                    if (i < width * (height - 1)) visit(i + width)
                }
                if (!border && size >= 120) count++
            }
            return count
        }
        const leaves = async x => frame(await floral('dddddd', 'flowers: 0.05, leafWidth: ' + x), 0.19)
        const highWidth = delta(await leaves(1.3), await leaves(1.6))
        const p = await floral('eeeeee', 'flowers: 0.8, petalSpread: 1.45, thickness: 1.6')
        const first = await frame(p, 0)
        return {
            motion: delta(first, await frame(p, 0.25)), loop: delta(first, await frame(p, 1)),
            low: await enclosed('676767'), high: await enclosed('f2f2f2'), highWidth,
        }
    }
    const scenes = ['indianSummer', 'slowCentrifuge', 'blueFold']
    await renderer.loadEffects(scenes.map(name => 'abstract/' + name))
    const abstract = (name, args) => compile(`search abstract\n${name}(${args})`)
    async function finish(gpu) {
        const gl = gpu.gl
        if (!gl) return gpu.device.queue.onSubmittedWorkDone()
        gl.bindFramebuffer(gl.FRAMEBUFFER, null)
        gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4))
        if (gl.isContextLost() || gl.getError() !== gl.NO_ERROR) throw new Error('WebGL read failed')
    }
    const fps = {}
    for (const name of scenes) {
        const p = await abstract(name, 'phase: 0.37')
        const gl = p.backend.gl
        const adapter = p.backend.device?.adapterInfo
        const device = gl ? gl.getParameter(gl.getExtension('WEBGL_debug_renderer_info')?.UNMASKED_RENDERER_WEBGL || gl.RENDERER)
            : [adapter?.vendor, adapter?.architecture, adapter?.description].join(' ').trim()
        if (!device || adapter?.isFallbackAdapter || /swiftshader|llvmpipe|software|lavapipe/i.test(device)) {
            throw new Error('Throughput requires hardware acceleration')
        }
        const first = await frame(p, 0)
        for (let i = 1; i <= 12; i++) await draw(p, i / 600)
        await finish(p.backend)
        const start = performance.now()
        for (let i = 0; i < 60; i++) await draw(p, (i + 13) / 600)
        await finish(p.backend)
        fps[name] = 60_000 / (performance.now() - start)
        if (!delta(first, await frame(p, 0.25))) throw new Error(name + ' did not move')
        if (delta(first, await frame(p, 1))) throw new Error(name + ' did not loop')
    }
    const sample = async args => frame(await abstract('blueFold', 'rack: 0, ' + args), 0.275)
    const still = await abstract('blueFold', 'motion: 0, phase: 0.37')
    return {
        fps, still: delta(await frame(still, 0), await frame(still, 0.35)),
        motion: delta(await sample('motion: 0.2'), await sample('motion: 1')),
        detail: delta(await sample('detail: 0'), await sample('detail: 1')),
        aperture: delta(await sample('aperture: 0'), await sample('aperture: 1')),
    }
}

let browser
try {
    browser = await launchShaderTestBrowser()
    for (const suite of ['floral', 'abstract']) {
        for (const backend of ['webgl2', 'webgpu']) {
            const page = await browser.newPage()
            const errors = []
            page.on('pageerror', e => errors.push(e.message))
            page.on('console', m => { if (m.type() === 'error') errors.push(m.text()) })
            await page.goto(baseUrl + '/shaders/tests/blank.html')
            const result = await withPageDeadline(page, () => page.evaluate(renderChecks, { baseUrl, backend, suite }))
            await page.close()
            console.log(backend, suite, result)
            assert.deepEqual(errors, [])
            assert.ok(result.motion > 0)
            if (suite === 'floral') {
                assert.ok(result.low > 0 && result.high > result.low, 'Brightness should rewire the stems')
                assert.ok(result.highWidth > 0.5, 'Leaf width saturated before its upper range')
                assert.equal(result.loop, 0)
            } else {
                assert.equal(result.still, 0)
                assert.ok(result.detail > 1, 'Detail should change the field beyond grain')
                assert.ok(result.aperture > 0.1, 'The lens should defocus the exposure')
                for (const [name, value] of Object.entries(result.fps)) {
                    assert.ok(Number.isFinite(value) && value >= 60, `${backend} ${name} at ${value} FPS`)
                }
            }
        }
    }
} finally {
    await browser?.close()
    await releaseServer()
}
