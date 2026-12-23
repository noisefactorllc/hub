import assert from 'node:assert/strict'
import test from 'node:test'
import { checkCellRecord, loadSynthCases, matchesCellRecord } from '../shaders/tests/helpers/w25-synth.mjs'

const gl = 'ANGLE (NVIDIA, Vulkan 1.4.329 (NVIDIA NVIDIA RTX 4000 Ada Generation (0x000027B2)), NVIDIA)'
const gpu = 'nvidia/lovelace'
const cases = loadSynthCases('synth/cell')
const reviewed = [
    ['don-t-get-chummy', 1, 77],
    ['firestarter', 5, 91],
    ['liquid-metal-sunsets', 3, 64],
    ['stringy-grid', 4, 37],
    ['surfaces', 5, 188],
    ['the-wispy-depths', 18, 59],
]

for (const [name, differingPixels, maxDifference] of reviewed) {
    test(`cell comparison for ${name} only matches the recorded program, GPU pair and difference`, () => {
        const item = cases.find(c => c.id === 'corpus/classic/' + name)
        assert.ok(item)
        const record = { pixelCount: 4096, differingPixels, maxDifference }
        checkCellRecord(cases)
        assert.throws(() => checkCellRecord(cases.filter(c => c !== item)), /Missing reviewed cell case/)
        assert.equal(matchesCellRecord(item, record, gl, gpu), true)
        assert.equal(matchesCellRecord({ ...item, id: 'different' }, record, gl, gpu), false)
        assert.equal(matchesCellRecord({ ...item, dsl: item.dsl + ' ' }, record, gl, gpu), false)
        assert.equal(matchesCellRecord(item, record, 'other', gpu), false)
        assert.equal(matchesCellRecord(item, record, gl, 'other'), false)
        for (const delta of [
            { maxDifference: 2 }, { maxDifference: maxDifference + 1 },
            { differingPixels: differingPixels + 1 }, { differingPixels: differingPixels - 1 },
            { pixelCount: 8192 },
        ]) {
            assert.equal(matchesCellRecord(item, { ...record, ...delta }, gl, gpu), false)
        }
    })
}
