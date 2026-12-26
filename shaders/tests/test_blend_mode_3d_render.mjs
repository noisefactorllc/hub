import assert from 'node:assert/strict'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { launchShaderTestBrowser } from '../../scripts/lib/shader-test-browser.mjs'
import { createAgreementPage, withPageDeadline } from '../../scripts/lib/agreement-browser.mjs'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
process.env.SHADE_PROJECT_ROOT = root
process.env.SHADE_EFFECTS_DIR = path.join(root, 'shaders/effects')
const { acquireServer, releaseServer } = await import('../../vendor/shade-mcp/harness/index.js')

const effect = 'filter3d/blendMode3d'
let browser
try {
    const baseUrl = await acquireServer(0, root, process.env.SHADE_EFFECTS_DIR)
    browser = await launchShaderTestBrowser()
    for (const backend of ['webgl2', 'webgpu']) {
        const { page, render, close } = await createAgreementPage(browser, baseUrl, backend)
        for (const [a, b] of [[16, 32], [32, 16]]) {
            const dsl = [
                'search synth3d, filter3d, render',
                `noise3d(volumeSize: x${b}, seed: 7).write3d(vol1, none)`,
                `noise3d(volumeSize: x${a}).blendMode3d(blendVol: read3d(vol1), mode: mix, mix: 100).render3d().write(o0)`,
                'render(o0)',
            ].join('\n')
            const { gpu } = await render(dsl, effect)
            if (backend === 'webgpu') assert.equal(gpu.isFallbackAdapter, false)
            const result = await withPageDeadline(page, () => page.evaluate(async () => {
                const { graph, surfaces, backend } = window.agreementRenderer.pipeline
                const pass = graph.passes.find(p => p.effectKey === 'filter3d.blendMode3d')
                const src = await backend.readPixels(surfaces.get('vol1').read)
                const dst = await backend.readPixels(pass.outputs.fragColor)
                const size = dst.width
                const map = i => Math.round(i * (src.width - 1) / (size - 1))
                // Full source opacity on an opaque seed must copy the nearest source voxel.
                let maxError = 0
                for (let z = 0; z < size; z++) {
                    for (let y = 0; y < size; y++) {
                        for (let x = 0; x < size; x++) {
                            const from = 4 * (map(x) + src.width * (map(y) + src.width * map(z)))
                            const to = 4 * (x + size * (y + size * z))
                            for (let c = 0; c < 4; c++) {
                                maxError = Math.max(maxError, Math.abs(dst.data[to + c] - src.data[from + c]))
                            }
                        }
                    }
                }
                return {
                    dims: [dst.width, dst.height, src.width, src.height],
                    varied: src.data.some((v, i) => i % 4 === 0 && v !== src.data[0]),
                    maxError,
                }
            }))
            const label = `${backend} blendMode3d ${b} to ${a}`
            assert.deepEqual(result.dims, [a, a * a, b, b * b], label)
            assert.ok(result.varied, `${label} has a flat source`)
            assert.equal(result.maxError, 0, `${label} copied the wrong voxel`)
            console.log(`ok ${label}`)
        }
        await close()
    }
} finally {
    await browser?.close()
    await releaseServer()
}
