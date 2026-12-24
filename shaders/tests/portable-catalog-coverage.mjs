import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { execFileSync } from 'node:child_process'
import { assertPresentedSource, catalogPartitionCount, mergeCatalogPartitions, preparePresentedCatalog } from './portable-presented-catalog.mjs'
import { CATALOG_BACKENDS, CATALOG_LOADING_MODES, DELIVERY_LINES, particleDepositCaseIds, validateDeliveryCoverage, validatePresentedCoverage } from './portable-presented-frames.mjs'

const kind = process.argv[2]
assert.ok(kind === 'catalog' || kind === 'pairings')
const root = fileURLToPath(new URL('../../', import.meta.url))
const source = execFileSync('git', ['rev-parse', 'HEAD'], { cwd: root, encoding: 'utf8' }).trim()
assertPresentedSource(source)
const { ids, cases } = preparePresentedCatalog(root)
const dir = process.env.NOISEMAKER_PORTABLE_REPORT_DIR
const names = Array.from({ length: catalogPartitionCount(CATALOG_BACKENDS, kind) }, (_, i) => `portable-trial-${kind}-${i}`)
assert.deepEqual(fs.readdirSync(dir).sort(), names)
const file = kind === 'catalog' ? 'full-catalog.json' : 'delivery-matrix.json'
const reports = names.map(name => JSON.parse(fs.readFileSync(path.join(dir, name, file), 'utf8')))
if (kind === 'catalog') {
    const report = mergeCatalogPartitions(reports, ids, CATALOG_BACKENDS, CATALOG_LOADING_MODES, source)
    validatePresentedCoverage(report, ids)
    console.log('Verified Portable catalog', source, report.bundle, report.browser, report.observations.length)
} else {
    const { prepareDeliveryCases } = await import('./portable-delivery-cases.mjs')
    const { caseIds, policy, requiredRefusals, movedIds, retiredIds, introducedIds } = await prepareDeliveryCases(root, cases)
    const expected = {
        particleDepositCaseIds: particleDepositCaseIds(cases), movedEffectIds: movedIds,
        retiredReferenceIds: retiredIds, introducedEffectIds: introducedIds,
    }
    const report = mergeCatalogPartitions(reports, ids, CATALOG_BACKENDS, DELIVERY_LINES, source, caseIds)
    assert.deepEqual(report.casePolicy, { ...policy, ...expected })
    const { particleDepositCaseIds: particleDepositIds, ...migrations } = expected
    validateDeliveryCoverage(report, ids, requiredRefusals, { particleDepositIds, ...migrations })
    console.log('Verified Portable pairings', source, report.bundle, report.browser, report.observations.length)
}
