import assert from 'node:assert/strict'
import test from 'node:test'
import { checkCellRecord, loadSynthCases, matchesCellRecord } from '../shaders/tests/helpers/w25-synth.mjs'

test('the cell exception only covers the recorded program, GPU pair and difference', () => {
    const cases = loadSynthCases('synth/cell')
    const item = cases.find(c => c.id === 'corpus/classic/don-t-get-chummy')
    const gl = 'ANGLE (NVIDIA, Vulkan 1.4.329 (NVIDIA NVIDIA RTX 4000 Ada Generation (0x000027B2)), NVIDIA)'
    const gpu = 'nvidia/lovelace'
    const record = { pixelCount: 4096, differingPixels: 1, maxDifference: 77 }
    checkCellRecord(cases)
    assert.throws(() => checkCellRecord(cases.filter(c => c !== item)), /Missing reviewed cell case/)
    assert.equal(matchesCellRecord(item, record, gl, gpu), true)
    assert.equal(matchesCellRecord({ ...item, id: 'different' }, record, gl, gpu), false)
    assert.equal(matchesCellRecord({ ...item, dsl: item.dsl.replace('speed: 35', 'speed: 36') }, record, gl, gpu), false)
    assert.equal(matchesCellRecord(item, record, 'other', gpu), false)
    assert.equal(matchesCellRecord(item, record, gl, 'other'), false)
    for (const delta of [{ maxDifference: 78 }, { differingPixels: 2 }, { pixelCount: 8192 }]) {
        assert.equal(matchesCellRecord(item, { ...record, ...delta }, gl, gpu), false)
    }
})
