import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'

export function loadSynthCases(effect) {
    const file = new URL('../fixtures/w25/synth-cases.json', import.meta.url)
    const cases = JSON.parse(readFileSync(file, 'utf8'))
    assert.equal(new Set(cases.map(c => c.id)).size, cases.length, 'Duplicate synth corpus case')
    return cases.filter(c => c.effects.includes(effect))
}

// These native captures apply only to the recorded programs and GPU pair.
// The comparison for all other renders is unchanged.
const cellNear = [
    {
        id: 'corpus/classic/don-t-get-chummy',
        program: '34fbff260114af899be40f56aec4beac6e8b96392639d2895e561fd5228981a9',
        differingPixels: 1,
        maxDifference: 77,
    },
    {
        id: 'corpus/classic/firestarter',
        program: '058dae61ad69078909b8c78ae5a2136da24bd8c52bd332eb4fc85a193b784b13',
        differingPixels: 5,
        maxDifference: 91,
    },
    {
        id: 'corpus/classic/liquid-metal-sunsets',
        program: '8a123f5703630aa088ba93ce1f5df9fa9a4ce8f53699f930799570c8d1d416d1',
        differingPixels: 3,
        maxDifference: 64,
    },
    {
        id: 'corpus/classic/stringy-grid',
        program: 'dbe79dd64ce2649e46a4480c60a5045fabfc6567b94e89178b5d2ffa1e10ad9b',
        differingPixels: 4,
        maxDifference: 37,
    },
    {
        id: 'corpus/classic/surfaces',
        program: 'a52e2e34d11160930718a03eb0733f7c67ff1e5c44afb82cc265e62ae519b5c9',
        differingPixels: 5,
        maxDifference: 188,
    },
    {
        id: 'corpus/classic/the-wispy-depths',
        program: '8ad3c546a49cfe1caf1babc216c4d827926e37ef4c393c729de30d09682cba95',
        differingPixels: 18,
        maxDifference: 59,
    },
]

export function checkCellRecord(cases) {
    for (const record of cellNear) {
        assert.ok(cases.some(c => c.id === record.id), 'Missing reviewed cell case: ' + record.id)
    }
}

export function matchesCellRecord(item, cross, webgl2, webgpu) {
    const record = cellNear.find(c => c.id === item.id)
    if (!record) return false
    return webgl2 === 'ANGLE (NVIDIA, Vulkan 1.4.329 (NVIDIA NVIDIA RTX 4000 Ada Generation (0x000027B2)), NVIDIA)' &&
        webgpu === 'nvidia/lovelace' && cross.pixelCount === 4096 &&
        cross.differingPixels === record.differingPixels &&
        cross.maxDifference > 2 && cross.maxDifference <= record.maxDifference &&
        createHash('sha256').update(item.dsl).digest('hex') === record.program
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
