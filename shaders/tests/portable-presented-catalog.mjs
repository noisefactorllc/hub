import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'

const isRecord = value => Boolean(value && typeof value === 'object' && !Array.isArray(value))
const ownProp = (obj, key) => (isRecord(obj) && Object.prototype.hasOwnProperty.call(obj, key) ? obj[key] : undefined)

function isRegularFile(filePath) {
    try {
        return fs.statSync(filePath).isFile()
    } catch {
        return false
    }
}

// A dispatch can test a commit behind the branch head recorded in GITHUB_SHA.
export function assertPresentedSource(source, env = process.env) {
    if (typeof source !== 'string' || !source.trim() || source.includes('\0')) {
        throw new TypeError('assertPresentedSource requires a non-empty source string without NUL bytes')
    }
    if (!isRecord(env)) {
        throw new TypeError('assertPresentedSource requires an environment object')
    }
    const readEnv = key => (env === process.env ? env[key] : ownProp(env, key))
    for (const key of ['NOISEMAKER_SOURCE_SHA', 'GITHUB_SHA']) {
        const raw = readEnv(key)
        if (raw !== undefined && raw !== '') {
            if (typeof raw !== 'string' || !raw.trim() || raw.includes('\0')) {
                throw new TypeError(`assertPresentedSource ${key} must be a non-empty string without NUL bytes`)
            }
        }
    }
    const expected = readEnv('NOISEMAKER_SOURCE_SHA') || readEnv('GITHUB_SHA')
    if (expected) assert.equal(source, expected, 'The artifact and checkout must belong to the same CI source')
}

/** Fail before starting a browser if any loading mode would omit an identity. */
export function preparePresentedCatalog(root) {
    if (typeof root !== 'string' || !root.trim() || root.includes('\0')) {
        throw new TypeError('preparePresentedCatalog requires a non-empty root directory path without NUL bytes')
    }
    const read = name => JSON.parse(fs.readFileSync(path.join(root, name), 'utf8'))
    const fixture = 'shaders/tests/fixtures/portable'
    assert.equal(ownProp(read(`${fixture}/waves.json`), 'through'), 'E', 'Full-catalog qualification requires the Wave E boundary')
    const ids = ownProp(read(`${fixture}/catalog-baseline.json`), 'effectIds')
    assert.ok(Array.isArray(ids) && ids.length > 0, 'The baseline ID set is empty')
    assert.equal(new Set(ids).size, ids.length, 'The baseline repeats an ID')
    for (const id of ids) assert.match(typeof id === 'string' ? id : '', /^[A-Za-z0-9_-]+\/[A-Za-z0-9_-]+$/, 'Invalid baseline ID')
    const expected = [...ids].sort()
    const effectsRoot = path.join(root, 'shaders/effects')
    const physical = name => fs.readdirSync(effectsRoot, { withFileTypes: true }).filter(entry => entry.isDirectory()).flatMap(namespace =>
        fs.readdirSync(path.join(effectsRoot, namespace.name), { withFileTypes: true })
            .filter(entry => entry.isDirectory() && isRegularFile(path.join(effectsRoot, namespace.name, entry.name, name)))
            .map(entry => `${namespace.name}/${entry.name}`)).sort()
    assert.deepEqual(physical('definition.json'), expected, 'native catalog ID set differs from the baseline')
    assert.deepEqual(physical('definition.js'), expected, 'module catalog ID set differs from the baseline')
    const manifest = read('shaders/effects/manifest.json')
    assert.ok(isRecord(manifest), 'manifest must be a JSON object')
    assert.deepEqual(Object.keys(manifest).sort(), expected, 'manifest ID set differs from the baseline')
    for (const id of ids) {
        assert.ok(isRecord(ownProp(manifest, id)), `${id}: manifest entry must be an object`)
    }
    const cases = ownProp(read(`${fixture}/render-cases.json`), 'cases')
    assert.ok(isRecord(cases), 'render-cases.json must provide a cases object')
    assert.deepEqual(Object.keys(cases).sort(), expected, 'render case ID set differs from the baseline')
    for (const id of ids) {
        const c = ownProp(cases, id)
        const effects = ownProp(c, 'effects')
        const dsl = ownProp(c, 'dsl')
        const resolution = ownProp(c, 'resolution')
        assert.ok(Array.isArray(effects) && effects.includes(id), `${id}: render case omits its target`)
        assert.ok(effects.every(dependency => ids.includes(dependency)), `${id}: unknown case dependency`)
        assert.ok(typeof dsl === 'string' && dsl.trim(), `${id}: missing DSL`)
        assert.ok(!dsl.includes('\0'), `${id}: DSL must not contain NUL bytes`)
        assert.ok(
            Array.isArray(resolution) && resolution.length === 2 &&
            resolution.every(n => Number.isSafeInteger(n) && n > 0) &&
            Number.isSafeInteger(resolution[0] * resolution[1] * 4),
            `${id}: invalid resolution`,
        )
    }
    return { ids: [...ids], cases }
}

export function catalogPartitionCount(backends, kind) {
    assert.ok(kind === 'catalog' || kind === 'pairings')
    return backends.length * (kind === 'pairings' ? 3 : 2)
}

/** Keep native frames and all comparisons for one effect on the same device. */
export function catalogPartition(ids, backends, shard, kind = 'catalog') {
    if (!shard) return { ids, backends }
    const { index, count } = shard
    assert.equal(count, catalogPartitionCount(backends, kind), 'Invalid catalog shard count')
    const parts = count / backends.length
    assert.ok(Number.isInteger(index) && index >= 0 && index < count, 'Invalid catalog shard index')
    const subset = ids.filter((_, rank) => rank % parts === index % parts)
    assert.ok(subset.length, 'Empty catalog partition')
    return { ids: subset, backends: [backends[Math.floor(index / parts)]] }
}

/** A partial report never establishes coverage. Check its assignment before pooling observations. */
export function mergeCatalogPartitions(reports, ids, backends, modes, source, caseIds) {
    const kind = caseIds ? 'pairings' : 'catalog'
    const count = catalogPartitionCount(backends, kind)
    assert.equal(reports.length, count)
    const { browser, bundle } = reports[0]
    assert.ok(typeof browser === 'string' && browser.trim())
    assert.match(bundle, /^[0-9a-f]{64}$/)
    const observations = []
    for (const [index, report] of reports.entries()) {
        const shard = { index, count }
        assert.deepEqual(report.shard, shard)
        assert.equal(report.shardComplete, true)
        assert.equal(report.error, undefined)
        assert.equal(report.source, source)
        assert.equal(report.browser, browser)
        assert.equal(report.bundle, bundle)
        assert.deepEqual(report.expectedEffectIds, ids)
        assert.deepEqual(report.failed, [])
        assert.deepEqual(report.skipped, [])
        const part = catalogPartition(ids, backends, shard, kind)
        const [backend] = part.backends
        const expected = caseIds
            ? modes.flatMap(line => catalogPartition(caseIds[line], backends, shard, kind).ids.flatMap(
                id => modes.map(core => [id, core, line, backend])))
            : part.ids.flatMap(id => modes.map(mode => [id, mode, backend]))
        const actual = report.observations.map(row => caseIds
            ? [row.effectId, row.coreLine, row.effectLine, row.backend]
            : [row.effectId, row.mode, row.backend])
        if (caseIds) {
            assert.deepEqual(report.casePolicy, reports[0].casePolicy)
            assert.deepEqual(report.deliveries, reports[0].deliveries)
        }
        assert.deepEqual(actual, expected, 'Catalog observations differ from the shard assignment')
        observations.push(...report.observations)
    }
    const pair = caseIds ? { casePolicy: reports[0].casePolicy, deliveries: reports[0].deliveries } : {}
    return { ...pair, source, browser, bundle, expectedEffectIds: ids, observations, failed: [], skipped: [] }
}
