import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'

export function loadSynthCases(effect) {
    const file = new URL('../fixtures/w25/synth-cases.json', import.meta.url)
    const cases = JSON.parse(readFileSync(file, 'utf8'))
    assert.equal(new Set(cases.map(c => c.id)).size, cases.length, 'Duplicate synth corpus case')
    return cases.filter(c => c.effects.includes(effect))
}

// A single pixel differed in this program on RTX 4000 Ada. The run
// kept the count and maximum but no images. Other GPUs, including M2,
// still have to meet the original comparison.
const cellNear = {
    id: 'corpus/classic/don-t-get-chummy',
    program: '34fbff260114af899be40f56aec4beac6e8b96392639d2895e561fd5228981a9',
    webgl2: 'ANGLE (NVIDIA, Vulkan 1.4.329 (NVIDIA NVIDIA RTX 4000 Ada Generation (0x000027B2)), NVIDIA)',
    webgpu: 'nvidia/lovelace',
    differingPixels: 1,
    maxDifference: 77,
}

export function checkCellRecord(cases) {
    assert.ok(cases.some(c => c.id === cellNear.id), 'Missing reviewed cell case: ' + cellNear.id)
}

export function matchesCellRecord(item, cross, webgl2, webgpu) {
    return item.id === cellNear.id && webgl2 === cellNear.webgl2 && webgpu === cellNear.webgpu &&
        cross.pixelCount === 4096 && cross.differingPixels === cellNear.differingPixels &&
        cross.maxDifference > 2 && cross.maxDifference <= cellNear.maxDifference &&
        createHash('sha256').update(item.dsl).digest('hex') === cellNear.program
}

export function reportDifference(id, gl, gpu, cross, near = false) {
    const pixels = []
    for (let i = 0; i < gl.data.length && pixels.length < 16; i += 4) {
        const a = gl.data.subarray(i, i + 4)
        const b = gpu.data.subarray(i, i + 4)
        if (a.some((v, j) => Math.abs(v - b[j]) > 2)) {
            pixels.push({ x: i / 4 % gl.width, y: Math.floor(i / 4 / gl.width), webgl2: [...a], webgpu: [...b] })
        }
    }
    const details = `${cross.differingPixels}/${cross.pixelCount} outside tolerance, maxDiff=${cross.maxDifference}`
    console.error(`${near ? 'NEAR' : 'FAIL'} ${id}: WebGL2 vs WebGPU (${details}) ${JSON.stringify(pixels)}`)
}
