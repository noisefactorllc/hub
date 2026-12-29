import assert from 'node:assert/strict'
import { migrate } from '../../src/lang/migration.js'
import { coveragePlan, proofPlan } from '../../scripts/framing-corpus.mjs'
import { proveProgram } from '../camera-migration-projection.mjs'

export function proveFramingCase(entry, source) {
    const id = entry.ids[0].id
    if (!entry.proof.length || !entry.proof.every(p => p.points === 0 && p.reason === 'flat particles')) {
        return proveProgram(id, source)
    }

    // Flat particles bypass the camera. Prove the recorded exemption from the
    // source and check every renderer again after migration can move its line.
    assert.deepEqual(proofPlan(source), entry.proof, id)
    const before = coveragePlan(source)
    assert.deepEqual(before, entry.coverage, id)
    assert.ok(flatParticles(before), id)
    return proveFlatParticles(id, source, before)
}

function flatParticles(plan) {
    return plan.length > 0 && plan.every(p => p.mode === 'flat' &&
        (p.renderer === 'pointsRender' || p.renderer === 'pointsBillboardRender'))
}

// The migration corpus also includes programs without a recorded framing plan.
export function proveCorpusProgram(id, source) {
    const before = coveragePlan(source)
    if (!flatParticles(before)) return proveProgram(id, source)
    return proveFlatParticles(id, source, before)
}

function proveFlatParticles(id, source, before) {
    const result = migrate(source)
    assert.deepEqual(result.report.filter(item => item.kind === 'unsupported'), [], id)
    const after = coveragePlan(result.source)
    const renderer = ({ line, ...fields }) => fields
    assert.deepEqual(after.map(renderer), before.map(renderer), id)
    assert.throws(() => proveProgram(id, source), {
        name: 'AssertionError', message: `${id}: no projected points checked`,
    })
    return 0
}
