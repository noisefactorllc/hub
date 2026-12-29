import assert from 'node:assert/strict'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { launchShaderTestBrowser } from '../../scripts/lib/shader-test-browser.mjs'
import { agreementSize, createAgreementPage, withPageDeadline } from '../../scripts/lib/agreement-browser.mjs'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
process.env.SHADE_PROJECT_ROOT = root
process.env.SHADE_EFFECTS_DIR = path.join(root, 'shaders/effects')
const { acquireServer, releaseServer } = await import('../../vendor/shade-mcp/harness/index.js')

const clear = [0, 0, 0, 0]
const red = [255, 0, 0, 255]
const green = [0, 255, 0, 255]
const blue = [0, 0, 255, 255]
const white = [255, 255, 255, 255]

async function checkUtilities(view, backend) {
    const { page, render } = view
    async function check(effect, chain, expected, diagnostic) {
        const label = `${backend} ${chain.split('\n').at(-1)}`
        let dsl = `search synth, filter, mixer\n${chain}.write(o0)\nrender(o0)`
        if (diagnostic) {
            // Assert intentional compiler warnings before rendering the normalized program.
            const result = await withPageDeadline(page, () => page.evaluate(async source => {
                const { compile, unparse } = await import('/shaders/src/index.js')
                const program = compile(source)
                return { codes: program.diagnostics.map(d => d.code), dsl: unparse(program) }
            }, dsl))
            assert.deepEqual(result.codes, [diagnostic], label)
            dsl = result.dsl
        }
        const { gpu } = await render(dsl, effect)
        if (backend === 'webgpu') assert.equal(gpu.isFallbackAdapter, false, label)
        const pixels = await withPageDeadline(page, () => page.evaluate(async ({ effect, size }) => {
            const renderer = window.agreementRenderer
            const pipeline = renderer.pipeline
            if (effect === 'filter/text') {
                // A known opaque stripe and transparent margins keep the matte test independent of fonts.
                const pass = pipeline.graph.passes.find(p => p.effectKey === 'filter.text')
                const canvas = document.createElement('canvas')
                canvas.width = canvas.height = size
                const ctx = canvas.getContext('2d')
                ctx.fillStyle = '#00ff00'
                ctx.fillRect(size / 4, 0, size / 2, size)
                const upload = renderer.updateTextureFromSource(pass.inputs.textTex, canvas, { flipY: true })
                if (upload?.width !== size || upload.height !== size) throw new Error('Text upload failed')
                await renderer.render(0)
                await pipeline.backend.device?.queue.onSubmittedWorkDone()
            }
            // Read premultiplied RGBA before canvas presentation can flatten transparency.
            const target = pipeline.frameReadTextures?.get('o0') ?? pipeline.surfaces.get('o0').read
            const { width, height, data } = await pipeline.backend.readPixels(target)
            if (window.agreementErrors.length) throw new Error(window.agreementErrors.join('\n'))
            return { width, height, data: Array.from(data) }
        }, { effect, size: agreementSize }))
        const { width, height, data } = pixels
        assert.deepEqual([width, height, data.length], [agreementSize, agreementSize, agreementSize ** 2 * 4], label)
        for (let y = 0; y < height; y++) {
            for (let x = 0; x < width; x++) {
                const rgba = typeof expected === 'function' ? expected((x + 0.5) / width, 1 - (y + 0.5) / height) : expected
                const offset = (y * width + x) * 4
                for (let c = 0; c < 4; c++) {
                    const actual = data[offset + c]
                    const tolerance = Number.isInteger(rgba[c]) ? 0 : 1
                    if (!Number.isFinite(actual) || Math.abs(actual - Math.round(rgba[c])) > tolerance) {
                        assert.fail(`${label} at (${x}, ${y}) got ${data.slice(offset, offset + 4)}, expected ${rgba}`)
                    }
                }
            }
        }
        console.log(`ok ${label}`)
    }

    const stripe = background => u => u >= 0.25 && u < 0.75 ? green : background
    await check('filter/text', 'text()', stripe(clear))
    await check('filter/text', 'text(matteColor: #ff0000, matteOpacity: 0.5)', stripe([127.5, 0, 0, 127.5]))
    await check('filter/text', 'solid(color: #0000ff).write(o1)\ntext(baseTex: read(o1))', stripe(blue))

    const crop = (args, expected, code) => check('filter/crop', `testPattern(pattern: uvMap).crop(${args})`, expected, code)
    await crop('x: 0.25, y: 0.125, width: 0.5, height: 0.5',
        (u, v) => [255 * (0.25 + u / 2), 255 * (0.125 + v / 2), 0, 255])
    await crop('y: 0.5', (u, v) => v >= 0.5 ? clear : [255 * u, 255 * (0.5 + v), 0, 255])
    await crop('x: -1', (u, v) => [255 * u, 255 * v, 0, 255], 'S002')
    await crop('width: 0', clear)
    await crop('height: 0', clear)

    const compose = (args, expected, code) => check('mixer/compose',
        `solid(color: #ff0000).write(o1)\nsolid(color: #0000ff).compose(${args})`, expected, code)
    await compose('', blue)
    await compose('overlayTex: read(o1), opacity: 0', blue)
    await compose('overlayTex: read(o1), opacity: 0.5', [127.5, 0, 127.5, 255])
    await compose('overlayTex: read(o1), opacity: 2', red, 'S002')
    await compose('tex: read(o1)', red, 'S007')
    await compose('overlayTex: read(o1), blend: multiply', [0, 0, 0, 255])
    await compose('overlayTex: read(o1), blend: screen', [255, 0, 255, 255])

    const sources = ['#ff0000', '#00ff00', '#0000ff', '#ffffff']
        .map((color, i) => `solid(color: ${color}).write(o${i + 1})`).join('\n')
    const slots = 'slot0Tex: read(o1), slot1Tex: read(o2), slot2Tex: read(o3), slot3Tex: read(o4)'
    const mux = (index, blend, expected, code) => check('mixer/mux',
        `${sources}\nmux(index: ${index}, blend: ${blend}, ${slots})`, expected, code)
    await mux(0, 1, red)
    await mux(3, 1, white)
    await mux(1.49, 0, green)
    await mux(1.5, 0, blue)
    await mux(1.5, 1, [0, 127.5, 127.5, 255])
    await mux(1.25, 1, [0, 191.25, 63.75, 255])
    await mux(1.25, 0.5, green)
    await mux(-1, 1, red, 'S002')
    await mux(4, 1, white, 'S002')
    await check('mixer/mux', 'solid(color: #ff0000).write(o1)\nmux(slot0Tex: read(o1), index: 1)', clear)
}

let browser
try {
    const baseUrl = await acquireServer(0, root, process.env.SHADE_EFFECTS_DIR)
    browser = await launchShaderTestBrowser()
    for (const backend of ['webgl2', 'webgpu']) {
        const view = await createAgreementPage(browser, baseUrl, backend)
        try {
            await checkUtilities(view, backend)
        } finally {
            await view.close()
        }
    }
} finally {
    await browser?.close()
    await releaseServer()
}
