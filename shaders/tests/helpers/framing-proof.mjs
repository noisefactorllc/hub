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
    assert.ok(before.length && before.every(p => p.mode === 'flat'), id)
    const after = coveragePlan(migrate(source).source)
    const renderer = ({ line, ...fields }) => fields
    assert.deepEqual(after.map(renderer), before.map(renderer), id)
    assert.throws(() => proveProgram(id, source), {
        name: 'AssertionError', message: `${id}: no projected points checked`,
    })
    return 0
}
