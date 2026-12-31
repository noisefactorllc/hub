#!/usr/bin/env node
import assert from 'node:assert/strict'
import { globSync, readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { UIController } from '../../demo/shaders/lib/demo-ui.js'

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const effects = path.resolve(__dirname, '../effects/filter')
const load = async (name) => (await import(pathToFileURL(path.join(effects, name, 'definition.js')).href)).default

const relief = await load('relief')
assert.deepEqual(relief.globals.balance.ui.enabledBy, { param: 'mode', eq: 2 })
assert.deepEqual(relief.globals.graininess.ui.enabledBy, { param: 'mode', eq: 2 })

const strokes = await load('strokes')
assert.deepEqual(strokes.globals.balance.ui.enabledBy, {
    or: [
        { param: 'mode', eq: 0 },
        { and: [{ param: 'mode', eq: 2 }, { param: 'intensity', gt: 0 }] },
    ],
})
assert.deepEqual(strokes.globals.intensity.ui.enabledBy, { param: 'mode', in: [1, 2, 3] })
assert.equal(strokes.globals.mode.define, 'MODE')
assert.equal(strokes.globals.mode.uniform, undefined,
    'mode is a compile-time define only; a runtime uniform would be dead once the pass-condition is gone')
assert.equal(strokes.passes[0].conditions, undefined,
    'Strokes must gate Sumi-e erosion via the compile-time MODE define, not a pipeline pass-condition')

const halftone = await load('halftone')
assert.deepEqual(halftone.globals.pattern.ui.enabledBy, { param: 'mode', eq: 1 })
for (const control of ['cyanAngle', 'magentaAngle', 'yellowAngle', 'blackAngle']) {
    assert.deepEqual(halftone.globals[control].ui.enabledBy, { param: 'mode', eq: 0 })
}
assert.deepEqual(halftone.globals.monoAngle.ui.enabledBy, {
    and: [{ param: 'mode', eq: 1 }, { param: 'pattern', in: [0, 1] }],
})
for (const control of ['inkColor', 'paperColor']) {
    assert.deepEqual(halftone.globals[control].ui.enabledBy, { param: 'mode', eq: 1 })
}

const hatch = await load('hatch')
assert.deepEqual(hatch.globals.inkColor.ui.enabledBy, { param: 'mode', notIn: [4, 5] })
assert.deepEqual(hatch.globals.paperColor.ui.enabledBy, { param: 'mode', notIn: [4] })

const mosaicTiles = await load('mosaicTiles')
assert.equal(mosaicTiles.globals.groutWidth.ui.enabledBy, undefined)
assert.deepEqual(mosaicTiles.globals.relief.ui.enabledBy, { param: 'mode', eq: 0 })
for (const control of ['maxOffset', 'gapFill']) {
    assert.deepEqual(mosaicTiles.globals[control].ui.enabledBy, { param: 'mode', eq: 1 })
}
assert.deepEqual(mosaicTiles.globals.backgroundColor.ui.enabledBy, {
    and: [{ param: 'mode', eq: 1 }, { param: 'gapFill', eq: 0 }],
})

const stipple = await load('stipple')
for (const control of ['cellSize', 'paperColor']) {
    assert.deepEqual(stipple.globals[control].ui.enabledBy, { param: 'mode', eq: 0 })
}
for (const control of ['grainSize', 'density']) {
    assert.deepEqual(stipple.globals[control].ui.enabledBy, { param: 'mode', neq: 0 })
}

const oilPaint = await load('oilPaint')
assert.deepEqual(oilPaint.globals.detail.ui.enabledBy, { param: 'mode', neq: 0 })
assert.deepEqual(oilPaint.globals.seed.ui.enabledBy, {
    and: [{ param: 'mode', eq: 5 }, { param: 'detail', gt: 0 }],
})

const lowPoly = await load('lowPoly')
assert.deepEqual(lowPoly.globals.edgeStrength.ui.enabledBy, { param: 'mode', neq: 0 })
assert.deepEqual(lowPoly.globals.edgeColor.ui.enabledBy, {
    or: [
        { param: 'borderWidth', gt: 0 },
        { and: [{ param: 'mode', eq: 1 }, { param: 'edgeStrength', gt: 0 }] },
    ],
})

const edge = await load('edge')
for (const control of ['level', 'contourSide']) {
    assert.deepEqual(edge.globals[control].ui.enabledBy, { and: [{ param: 'amount', gt: 0 }, { param: 'kernel', eq: 2 } ] })
}
assert.deepEqual(edge.globals.size.ui.enabledBy, { and: [{ param: 'amount', gt: 0 }, { param: 'kernel', notIn: [2] } ] })

const emboss = await load('emboss')
assert.deepEqual(emboss.globals.amount.ui.enabledBy, { param: 'style', eq: 0 })
assert.deepEqual(emboss.globals.colorAmount.ui.enabledBy, { param: 'style', eq: 1 })

const texture = await load('texture')
for (const control of ['intensity', 'contrast', 'mono']) {
    assert.deepEqual(texture.globals[control].ui.enabledBy, { param: 'mode', gt: 4 })
}

// Exercise the same evaluator as the editor, including values driven at runtime.
const ui = Object.create(UIController.prototype)
const enabled = (gate, values) => gate === undefined || ui._evaluateEnableCondition(gate, values)
const catalog = new Map()
for (const file of globSync('*/*/definition.json', { cwd: path.dirname(effects) })) {
    const { globals } = JSON.parse(readFileSync(path.resolve(effects, '..', file)))
    catalog.set(file.split(path.sep).slice(0, 2).join('/'), globals)
}

function check(id, name, values, expected) {
    const globals = catalog.get(id)
    const params = Object.fromEntries(Object.entries(globals).map(([key, spec]) => [key, spec.default]))
    for (const key of Object.keys(values)) assert.ok(Object.hasOwn(globals, key), id + '.' + key)
    assert.equal(enabled(globals[name].ui.enabledBy, { ...params, ...values }), expected,
        `${id}.${name} with ${JSON.stringify(values)}`)
}

// A predicate must be able to turn its control both on and off with legal
// values. Probe dependencies together so nested modes and ranges are covered.
function inputs(condition) {
    if (typeof condition === 'string') return [condition]
    if (condition.param) return [condition.param]
    if (condition.not) return inputs(condition.not)
    return (condition.and ?? condition.or).flatMap(inputs)
}

function samples(spec) {
    if (spec.choices) return Object.values(spec.choices).filter(value => value != null)
    if (spec.type === 'boolean') return [true, false]
    if (spec.type === 'surface') return ['none', 'read(o1)']
    if (spec.enum === 'palette') return [spec.default, 'palette.none']
    if (spec.enum === 'oscType') return [spec.default, 'oscType.noise1d']
    if (Array.isArray(spec.default)) return [spec.default, [0.7, 0.5, 0.5]]
    if (spec.type === 'int') {
        return Array.from({ length: spec.max - spec.min + 1 }, (_, index) => spec.min + index)
    }
    const values = new Set([spec.min, spec.default, spec.max])
    if (spec.min < 0 && spec.max > 0) values.add(0)
    if (Number.isFinite(spec.zero) && spec.min <= spec.zero && spec.zero <= spec.max) values.add(spec.zero)
    return [...values]
}

function checkReachable(id, globals, name, gate) {
    const keys = [...new Set(inputs(gate))]
    const results = new Set()
    const params = {}
    function tryValues(index) {
        if (index === keys.length) {
            results.add(enabled(gate, params))
            return
        }
        const key = keys[index]
        assert.ok(Object.hasOwn(globals, key), `${id}.${name} depends on missing ${key}`)
        assert.notEqual(key, name, `${id}.${name} depends on itself`)
        for (const value of samples(globals[key])) {
            params[key] = value
            tryValues(index + 1)
            if (results.size === 2) return
        }
    }
    tryValues(0)
    assert.equal(results.size, 2, `${id}.${name} cannot switch states`)
}

// Starting controls share the same choice values across the simulation families.
const startingLayouts = ['random', 'grid', 'center', 'ring', 'clusters', 'spiral', 'bars',
    'cross', 'border', 'radial', 'wave', 'checker', 'corners', 'image']
const startingEffects = [
    'render/pointsEmit', 'filter3d/flow3d', 'synth/cellularAutomata', 'synth/mnca',
    'synth/reactionDiffusion', 'synth/navierStokes', 'synth3d/cellularAutomata3d', 'synth3d/reactionDiffusion3d',
]
for (const id of [...startingEffects, 'points/dla', 'points/life', 'points/attractor']) {
    const globals = catalog.get(id)
    const { seed } = globals
    assert.deepEqual([seed.type, seed.min, seed.default, seed.max, seed.ui.control], ['int', 1, 1, 100, 'slider'], id)
    assert.equal(seed.ui.category, 'position', id)
    for (const [key, spec] of Object.entries(globals)) {
        if (spec.ui?.category === 'position') assert.equal(spec.ui.resetOnChange, true, id + '.' + key)
    }
    if (!startingEffects.includes(id)) continue
    assert.deepEqual(globals.layout.choices, Object.fromEntries(startingLayouts.map((key, i) => [key, i])), id)
    const fluid = id === 'synth/navierStokes'
    if (id.startsWith('synth') && !fluid) {
        assert.equal(globals.density.default, id.includes('reactionDiffusion') ? 5 : 50, id)
    }
    for (const [layout, shape] of startingLayouts.entries()) {
        const structured = !['random', 'image'].includes(shape)
        for (const key of ['layoutScale', 'layoutOffsetX', 'layoutOffsetY', 'layoutJitter']) {
            check(id, key, { layout }, structured)
        }
        check(id, 'layoutSpread', { layout }, structured && !['grid', 'center', 'checker'].includes(shape))
        check(id, 'layoutCount', { layout }, (fluid && shape === 'random') ||
            ['grid', 'ring', 'clusters', 'spiral', 'bars', 'radial', 'wave', 'checker'].includes(shape))
        check(id, 'layoutRotation', { layout }, structured && !['center', 'ring', 'clusters'].includes(shape))
        if (id === 'render/pointsEmit') {
            check(id, 'layoutOffsetZ', { layout, depth: 0 }, false)
            check(id, 'layoutOffsetZ', { layout, depth: 0.75 }, structured)
        } else if (id.includes('3d/')) {
            check(id, 'layoutOffsetZ', { layout }, structured)
        } else {
            assert.equal(globals.layoutOffsetZ, undefined, id)
        }
    }
}
for (const anchorLayout of Object.values(catalog.get('points/dla').anchorLayout.choices)) {
    check('points/dla', 'anchorScale', { anchorLayout }, anchorLayout > 0 && anchorLayout < 13)
    check('points/dla', 'anchorCount', { anchorLayout, diffuseTex: 'none' }, anchorLayout >= 0 && anchorLayout !== 13)
    check('points/dla', 'anchorCount', { anchorLayout, diffuseTex: 'read(o1)' }, anchorLayout >= 0)
    check('points/dla', 'anchorRotation', { anchorLayout }, [1, 6, 7, 8, 9, 10, 12].includes(anchorLayout))
}
for (const speciesLayout of Object.values(catalog.get('points/life').speciesLayout.choices)) {
    check('points/life', 'speciesRotation', { speciesLayout, diffuseTex: 'none' }, ![0, 2, 13].includes(speciesLayout))
    check('points/life', 'speciesRotation', { speciesLayout, diffuseTex: 'read(o1)' }, ![0, 2].includes(speciesLayout))
}

const driven = { type: 'Oscillator', min: 0, max: 1 }
// Only scheduled replacements have advance warning. A particle can also
// respawn after dying in a behavior, so fade-in is independent of attrition.
check('render/pointsEmit', 'fadeOut', { attrition: 0 }, false)
check('render/pointsEmit', 'fadeOut', { attrition: 0.25 }, true)
check('render/pointsEmit', 'fadeOut', { attrition: driven }, true)
check('render/pointsEmit', 'fadeIn', { attrition: 0 }, true)
for (const [id, globals] of catalog) {
    for (const [name, spec] of Object.entries(globals)) {
        if (spec.ui?.enabledBy) checkReachable(id, globals, name, spec.ui.enabledBy)
    }
    if (globals.aperture && globals.tilt && globals.rack) {
        const nano = id.startsWith('nano/')
        check(id, 'focus', { aperture: 0, rack: 0 }, false)
        check(id, 'focus', { aperture: 0, rack: 1 }, nano)
        check(id, 'tilt', { aperture: 0, rack: 1 }, false)
        check(id, 'focus', { aperture: driven, rack: 0 }, true)
        check(id, 'rack', { aperture: 1, motion: 0 }, nano)
        check(id, 'rack', { aperture: 0, motion: 1 }, nano)
        check(id, 'rack', { aperture: 1, motion: 1 }, true)
    }
    if (id.startsWith('clouds/')) {
        for (const name of ['sunDisc', 'sunTint', 'lensFlare']) {
            check(id, name, { sunPower: 0 }, false)
            check(id, name, { sunPower: 1, sunDisc: false }, true)
        }
        check(id, 'skyTint', { sunPower: 0, skyLight: 0 }, true)
    }
    if (id.startsWith('materials/')) {
        for (const name of ['focus', 'tilt', 'rack', 'phase']) {
            check(id, name, { outputMode: 1, aperture: driven, motion: 1 }, false)
        }
        check(id, 'roughness', { outputMode: 3 }, true)
        check(id, 'hueRotation', { outputMode: 1 }, true)
    }
    if (id.startsWith('flows/')) {
        for (const name of ['shading', 'glint']) {
            check(id, name, { diffuseTex: 'none' }, true)
            check(id, name, { diffuseTex: 'read(o1)' }, false)
        }
        if (globals.iterations) {
            check(id, 'iterations', { motion: 0 }, false)
            check(id, 'iterations', { motion: 1 }, true)
        }
    }
    if (id.startsWith('flows/') && globals.forceTex) {
        for (const name of ['inputDye', 'inputForce']) {
            check(id, name, { motion: 1, forceTex: 'none' }, false)
            check(id, name, { motion: 0, forceTex: 'read(o1)' }, false)
            check(id, name, { motion: driven, forceTex: 'read(o1)' }, true)
        }
    }
}

check('clouds/highCirrus', 'sunElevation', { sunPower: 0 }, true)
check('clouds/apertureAtMidnight', 'sunElevation', { sunPower: 0 }, false)
check('materials/abaloneLip', 'zoom', { outputMode: 5 }, false)
check('materials/brassEyelets', 'zoom', { outputMode: 5 }, true)
check('materials/abaloneLip', 'form', { outputMode: 2 }, false)
check('materials/abaloneLip', 'form', { outputMode: 3 }, true)
check('nano/abaloneFault', 'hueRotation', { stain: 0 }, false)
check('abstract/almostCopper', 'phase', { motion: 0 }, true)
check('abstract/colorDrift', 'phase', { motion: 0 }, false)
check('synth/gradient', 'rotation', { type: 2 }, true)
check('synth/gradient', 'rotation', { type: 5 }, false)
check('synth/gradient', 'speed', { type: 2 }, false)
check('synth/noise', 'wrap', { type: 11 }, true)
check('synth/noise', 'wrap', { type: 10 }, false)
check('synth/julia', 'iterations', { outputMode: 1 }, true)
check('synth/shape', 'wrap', { loopAOffset: 40, speedA: 50, speedB: 0 }, true)
check('synth/shape', 'wrap', { speedA: 0, speedB: 0 }, false)
check('synth/shape', 'seed', { speedA: 0, loopAOffset: 300, speedB: -10, loopBOffset: 10 }, false)
check('synth/shape', 'seed', { speedA: 0, speedB: -10, loopBOffset: 380 }, true)
check('synth/pattern', 'rotation', { type: 1, skew: 0 }, false)
check('synth/pattern', 'rotation', { type: 1, skew: 0.5 }, true)
check('synth/mandala', 'speed', { animation: 5, layers: 1, twist: 30 }, false)
check('synth/mandala', 'speed', { animation: 5, layers: 2, twist: 30 }, true)
check('synth/newton', 'degreeSpeed', { poi: 1, degreeRange: 1 }, false)
check('synth/newton', 'degreeSpeed', { poi: 0, degreeRange: 1 }, true)
check('synth/subdivide', 'fill', { mode: 1, inputMix: 100 }, false)
check('synth/subdivide', 'fill', { mode: 1, inputMix: 50 }, true)
check('synth/subdivide', 'fill', { mode: 0, inputMix: 50 }, false)
for (const name of ['mode', 'rotation', 'hueRange', 'saturation']) {
    check('filter/adjust', name, { brightness: 0 }, false)
    check('filter/adjust', name, { contrast: 0 }, false)
    check('filter/adjust', name, { brightness: 1, contrast: 0.5 }, true)
}
check('filter/adjust', 'brightness', { contrast: 0 }, false)
check('filter/adjust', 'brightness', { contrast: 0.5 }, true)
check('filter/mosaicTiles', 'seed', { mode: 1, maxOffset: 0 }, false)
check('filter/mosaicTiles', 'seed', { mode: 1, maxOffset: 25 }, true)
check('filter/mosaicTiles', 'seed', { mode: 0, maxOffset: 0 }, true)
for (const op of ['sharpen', 'blur']) {
    for (const name of [op + 'Amount', op + 'Radius']) {
        check('filter/convolutionFeedback', name, { intensity: 0 }, false)
        check('filter/convolutionFeedback', name, { intensity: 1 }, true)
    }
    check('filter/convolutionFeedback', op + 'Radius', { intensity: 1, [op + 'Amount']: 0 }, false)
}
check('synth/subdivide', 'wrap', { colorTex: 'read(o1)', inputMix: 0 }, false)
for (const oscType of ['oscType.noise1d', 'oscType.noise2d', 5, 6]) {
    check('synth/osc2d', 'seed', { oscType }, true)
}
check('synth/osc2d', 'seed', { oscType: 'oscType.sine' }, false)
for (const [source, value] of Object.entries({ sourceF: 'feed', sourceK: 'kill', sourceR1: 'rate1', sourceR2: 'rate2' })) {
    check('synth/reactionDiffusion', value, { [source]: 0, weight: 100 }, true)
    check('synth/reactionDiffusion', value, { [source]: 1 }, false)
    check('synth/reactionDiffusion', value, { [source]: 6, weight: 50 }, true)
    check('synth/reactionDiffusion', value, { [source]: 6, weight: 100 }, false)
    check('synth/reactionDiffusion', 'weight', { [source]: 6 }, true)
    check('synth/reactionDiffusion', 'weight', { [source]: 0, seedTex: 'read(o1)' }, false)
}
check('points/buddhabrot', 'minIter', { mode: 1 }, false)
check('points/flock', 'wallMargin', { boundaryMode: 0 }, false)
check('points/flock', 'wallMargin', { boundaryMode: 1 }, true)
check('points/flock', 'perceptionRadius', { alignment: 0, cohesion: 0 }, false)
check('points/flock', 'perceptionRadius', { alignment: 0, cohesion: 1 }, true)
check('points/physical', 'wind', { energy: 0 }, false)
check('points/physical', 'drag', { energy: 0 }, true)
check('points/flow', 'heightTex', { inputWeight: 100, kink: 0 }, false)
check('points/flow', 'inputWeight', { heightTex: 'none', kink: 1 }, true)
check('points/hydraulic', 'inverse', { inputWeight: 0 }, false)
check('render/pointsBillboardRender', 'seed', { shapeMode: 1, sizeVariation: 0, rotationVar: 40 }, false)
check('render/pointsBillboardRender', 'seed', { shapeMode: 1, sizeVariation: 1, rotationVar: 0 }, true)
check('render/pointsBillboardRender', 'seed', { shapeMode: 3, sizeVariation: 0, rotationVar: 40 }, true)
for (const id of ['render/meshRender', 'render/renderLit3d', 'filter/lighting']) {
    check(id, 'shininess', { specularIntensity: 0 }, false)
    check(id, 'shininess', { specularIntensity: driven }, true)
}
check('filter/grade', 'wheelBalance', {}, false)
check('filter/grade', 'wheelBalance', { wheelHighlights: [0.3, 0.5, 0.5] }, true)
check('filter/grade', 'splitToneBalance', { shadowTint: [0.5, 0.55, 0.5] }, true)
check('filter/refract', 'direction', { mode: 1, amount: 10 }, false)
check('filter/kaleido', 'wrap', { loopOffset: 40, speed: -10 }, true)
check('mixer/patternMix', 'thickness', { type: 0 }, false)
check('classicNoisedeck/bitEffects', 'baseHueRange', { mode: 1, maskColorScheme: 0 }, false)
check('classicNoisedeck/bitEffects', 'baseHueRange', { mode: 1, maskColorScheme: 1 }, true)
check('classicNoisedeck/fractal', 'paletteOffset', { colorMode: 4 }, true)
check('classicNoisedeck/fractal', 'paletteOffset', { colorMode: 6 }, false)
check('render/renderLandscape3d', 'lightDirection', { diffuseIntensity: 0, specularIntensity: 0 }, false)
check('render/renderLandscape3d', 'lightDirection', { diffuseIntensity: 0, specularIntensity: 1 }, true)
check('filter/floral', 'speed', { motion: 0 }, false)
check('filter/floral', 'petalSpread', { flowers: 0 }, false)
check('filter/floral', 'flowerColor', { flowers: 0, sourceColor: driven }, false)
check('filter/floral', 'flowerColor', { flowers: 0.5, sourceColor: 1 }, false)
check('filter/floral', 'flowerColor', { flowers: 0.5, sourceColor: 0.5 }, true)
check('filter/floral', 'leafColor', { sourceColor: 1 }, false)
check('filter/floral', 'stemColor', { sourceColor: 1 }, true)
check('filter/text', 'matteColor', { matteOpacity: 0 }, false)
check('filter/celShading', 'lightDirection', { strength: 0 }, false)
check('filter/celShading', 'lightDirection', { strength: driven }, true)
check('filter/colorReplace', 'replaceColor', { colorMix: 0 }, false)
check('filter/colorReplace', 'replaceAlpha', { colorMix: 0 }, true)
check('filter/lowPoly', 'edgeColor', { mode: 1, edgeStrength: 0, borderWidth: 0 }, false)
check('filter/lowPoly', 'edgeColor', { mode: 0, edgeStrength: 0, borderWidth: 1 }, true)
check('filter/lowPoly', 'edgeColor', { mode: 1, edgeStrength: 0.5, borderWidth: 0 }, true)
check('filter/lighting', 'heightTex', { normalStrength: 0 }, false)
check('filter/lighting', 'refraction', { normalStrength: 0 }, true)
check('filter/adjust', 'hueRange', { saturation: 0 }, false)
check('filter/bloom', 'tint', { intensity: 0 }, false)
check('filter/cellRefract', 'direction', { amount: 0 }, false)
check('filter/cellRefract', 'effectWidth', { amount: 0, kernel: 100 }, true)
check('filter/degauss', 'direction', { displacement: 0 }, false)
check('filter/warp', 'speed', { strength: 50, scale: 0 }, false)
check('filter/warp', 'speed', { strength: 50, scale: 1 }, true)
check('filter/octaveWarp', 'octaves', { displacement: 0 }, false)

check('filter/mosaicTiles', 'groutWidth', { mode: 1 }, true)
for (const colorMode of [0, 4, 6]) {
    for (const name of ['cyclePalette', 'rotatePalette', 'repeatPalette']) {
        check('classicNoisedeck/fractal', name, { colorMode }, true)
    }
}
check('classicNoisedeck/fractal', 'cutoff', { type: 1 }, false)
check('classicNoisedeck/fractal', 'offsetX', { type: 2 }, false)
check('classicNoisedeck/fractal', 'offsetX', { type: 1 }, true)
check('classicNoisedeck/shapeMixer', 'animate', { loopOffset: 0 }, false)
check('classicNoisedeck/shapes3d', 'shapeAThickness', { shapeA: 80 }, false)
check('classicNoisedeck/shapes3d', 'shapeBThickness', { shapeA: 80, shapeB: 20 }, true)
check('classicNoisedeck/colorLab', 'hueRange', { colorMode: 0 }, false)
check('classicNoisedeck/glitch', 'seed', { scanlinesAmt: 0 }, false)
check('classicNoisedeck/lensDistortion', 'aspectLens', { shape: 1, distortion: 0, aberration: 50 }, false)
check('classicNoisedeck/lensDistortion', 'aspectLens', { shape: 1, distortion: -10, aberration: 0 }, true)
check('classicNoisedeck/lensDistortion', 'loopScale', { distortion: 0, aberration: 0, speed: 10 }, false)
check('filter/floral', 'flowerColor', { flowers: 0.5, alpha: 0 }, false)
check('filter/celShading', 'lightDirection', { mix: 0, strength: driven }, false)
for (const name of ['scaleAmt', 'rotation', 'aberration', 'distortion']) {
    check('filter/feedback', name, { mix: 0 }, false)
    check('filter/feedback', name, { mix: 50 }, true)
    check('filter/feedback', name, { mix: 50, blendMode: 100 }, false)
}
for (const [side, hidden] of [['A', 100], ['B', 0]]) {
    const amount = `refract${side}Amt`
    const direction = `refract${side}Dir`
    for (const name of [amount, direction]) {
        check('filter/feedback', name, { mix: hidden, [amount]: 1 }, false)
        check('filter/feedback', name, { mix: 50, [amount]: 1 }, true)
    }
    check('filter/feedback', direction, { mix: 50, [amount]: 0 }, false)
    check('filter/feedback', direction, { mix: 50, [amount]: 1, blendMode: 100 }, false)
}
for (const name of ['diffuseColor', 'ambientColor', 'lightDirection', 'specularIntensity', 'specularColor', 'shininess']) {
    check('filter/lighting', name, { reflection: 100 }, false)
    check('filter/lighting', name, { refraction: 100 }, false)
    check('filter/lighting', name, { reflection: 99, refraction: 99 }, true)
}
check('filter/lighting', 'refraction', { reflection: 100 }, false)
for (const name of ['aperture', 'focus']) {
    check('scenery/dystopia', name, { particles: 0 }, false)
    check('scenery/dystopia', name, { particles: 1, aperture: 1 }, true)
}
check('scenery/dystopia', 'focus', { particles: 1, aperture: 0 }, false)

// These scenes only use focus to spread light from the named layer.
const focusLayers = {
    motes: [
        'aeolianFurnace', 'anemoneVault', 'basaltOrgan', 'blueHourLaundry', 'canyonMonastery',
        'cloudOssuary', 'cobaltProcession', 'copperwood', 'dragonsBlood', 'ferryNine',
        'glacierCrevasse', 'glasshouseRain', 'graniteLock', 'kilnHeart', 'lakeOfBells', 'lastRelay',
        'marigoldStairs', 'moonQuarry', 'nightExchange', 'ochreMonsoon', 'orchidEbb',
        'palouse', 'radiolarianTide', 'rainvault', 'redLibrary', 'saltCathedral',
        'saltMeridian', 'singingLoess', 'siroccoSteps', 'sunkenAqueduct', 'whiteTraverse',
    ],
    rain: ['cobaltDrydock', 'neonNarrows'],
    snow: ['crownOfWinter', 'whaleFall'],
    spores: ['shinyBlackForest'],
    spindrift: ['porcelainTide'],
    dustfall: ['magnetarCairn'],
    flurries: ['frostGeyser'],
    debris: ['periapsis'],
    petals: ['vermilionPassage'],
    needles: ['saffronLine'],
    cutting: ['rustedChoir'],
}
for (const [layer, scenes] of Object.entries(focusLayers)) {
    for (const scene of scenes) {
        const id = 'scenery/' + scene
        const amount = catalog.get(id)[layer]
        check(id, 'focus', { [layer]: 0 }, false)
        check(id, 'focus', { [layer]: amount.step }, true)
        check(id, 'focus', { [layer]: driven }, true)
        check(id, layer, { [layer]: 0 }, true)
    }
}
for (const control of ['current', 'trailIntensity']) {
    check('scenery/shinyBlackForest', control, { spores: 0 }, false)
    check('scenery/shinyBlackForest', control, { spores: 1, trailIntensity: 0 }, true)
    check('scenery/shinyBlackForest', control, { spores: driven }, true)
}
check('scenery/shinyBlackForest', 'focus', { spores: 1, trailIntensity: 0 }, true)
check('scenery/underCap', 'focus', { drift: 0, aperture: 0 }, false)
check('scenery/underCap', 'focus', { drift: 1, aperture: 0 }, true)
check('scenery/underCap', 'focus', { drift: 0, aperture: 1 }, true)
check('scenery/underCap', 'focus', { drift: 0, aperture: driven }, true)
check('wacky/velvetSprings', 'focus', { aperture: 0 }, false)
check('wacky/velvetSprings', 'focus', { aperture: 1 }, true)
check('wacky/velvetSprings', 'focus', { aperture: driven }, true)
check('wacky/velvetSprings', 'aperture', { aperture: 0 }, true)

// Scene depth, static poses and surface color remain editable independently.
for (const scene of ['blackMillet', 'glasswingPrairie', 'kilnAlley', 'longJune']) {
    check('scenery/' + scene, 'focus', { motes: 0 }, true)
}
check('scenery/afterburnAvenue', 'focus', { rain: 0 }, true)
check('scenery/bambooMonsoon', 'focus', { rain: 0 }, true)
check('tiles/abaloneSteps', 'phase', { motion: 0 }, true)
check('wacky/berrySplash', 'swirl', { motion: 0 }, true)
check('vj/afterimageCourt', 'hue', { glow: 0 }, true)

for (const animation of [2, 6]) {
    check('synth/mandala', 'speed', { animation, pulseDepth: 0 }, false)
    check('synth/mandala', 'speed', { animation, pulseDepth: 0.4 }, true)
}
// An unbound input contributes black, so its weight still changes the output.
for (const [effect, name, source] of [
    ['mnca', 'weight', 'seedTex'],
    ['cellularAutomata', 'weight', 'seedTex'],
    ['navierStokes', 'inputIntensity', 'forceTex'],
    ['reactionDiffusion', 'inputIntensity', 'seedTex'],
    ['subdivide', 'inputMix', 'colorTex'],
]) {
    check(`synth/${effect}`, name, { [source]: 'none' }, true)
    check(`synth/${effect}`, name, { [source]: 'read(o1)' }, true)
}
for (const id of ['filter/palette', 'filter3d/palette3d']) {
    for (const index of [0, 'palette.none']) {
        check(id, 'alpha', { index }, false)
        check(id, 'repeat', { index, alpha: driven }, false)
    }
    check(id, 'rotation', { index: 'palette.brushedMetal', alpha: 0 }, false)
    check(id, 'rotation', { index: 'palette.brushedMetal', alpha: 1 }, true)
}
check('filter/corrupt', 'bandHeight', { intensity: 0, melt: 50 }, false)
check('filter/corrupt', 'seed', { intensity: 0, melt: 50 }, true)
check('filter/corrupt', 'speed', { intensity: 100, sort: 0, shift: 0, bits: 0, channelShift: 0 }, false)
check('filter/oilPaint', 'seed', { mode: 5, detail: 0 }, false)
check('filter/strokes', 'balance', { mode: 2, intensity: 0 }, false)
check('filter/strokes', 'balance', { mode: 0, intensity: 0 }, true)
check('mixer/channelCombine', 'rLevel', { rTex: 'none', gTex: 'read(o1)' }, false)
check('mixer/channelCombine', 'rLevel', { rTex: 'read(o1)' }, true)
check('mixer/composite', 'inputColor', { blendMode: 1, mix: 0 }, true)
check('mixer/composite', 'inputColor', { blendMode: 3 }, false)
check('mixer/distortion', 'mapSource', { intensity: 0 }, true)
check('mixer/distortion', 'aberration', { mode: 2, intensity: 0 }, false)
check('mixer/shapeMask', 'speed', { radius: 0 }, false)
for (const id of ['render/renderLandscape3d', 'render/meshRender', 'synth/media', 'synth/polygon', 'synth/remap']) {
    check(id, 'bgColor', { bgAlpha: 0 }, false)
    check(id, 'bgColor', { bgAlpha: driven }, true)
}
check('classicNoisedeck/shapes3d', 'bgColor', { bgAlpha: 0 }, true)
check('synth/polygon', 'fgColor', { fgAlpha: 0, bgAlpha: 1 }, false)

// Sky illumination can bounce through the solar shadow field even with no direct sunlight.
for (const id of ['clouds/stormAnvil', 'clouds/highCirrus']) {
    check(id, 'scattering', { sunPower: 0, skyLight: 0 }, false)
    check(id, 'scattering', { sunPower: 0, skyLight: 0.5 }, true)
    check(id, 'scattering', { sunPower: 1, skyLight: 0 }, true)
    check(id, 'scattering', { sunPower: 0, skyLight: driven }, true)
    for (const name of ['sunPosition', 'sunElevation']) {
        check(id, name, { sunPower: 0, skyLight: 0, scattering: driven }, false)
        check(id, name, { sunPower: 0, skyLight: 1, scattering: 0 }, false)
        check(id, name, { sunPower: 0, skyLight: 1, scattering: 0.4 }, true)
        check(id, name, { sunPower: 0, skyLight: driven, scattering: 1 }, true)
        check(id, name, { sunPower: 1, skyLight: 0, scattering: 0 }, true)
    }
    check(id, 'skyTint', { sunPower: 0, skyLight: 0 }, true)
}
check('clouds/stormAnvil', 'lightning', { motion: 0 }, false)
check('clouds/stormAnvil', 'lightning', { motion: 0.5 }, true)
check('clouds/stormAnvil', 'lightning', { motion: driven }, true)
check('clouds/stormAnvil', 'windShear', { motion: 0 }, true)
check('clouds/stormAnvil', 'phase', { motion: 0 }, true)

for (const [effect, driver, names] of [
    ['spiral', 'strength', ['speed']],
    ['waves', 'strength', ['scale', 'speed']],
    ['pondRipples', 'amount', ['ridges', 'speed', 'style']],
    ['wobble', 'range', ['speed']],
    ['patchwork', 'relief', ['lightAngle']],
    ['wind', 'strength', ['method', 'direction', 'threshold']],
    ['unsharpMask', 'amount', ['threshold', 'radius']],
]) {
    for (const name of names) {
        check('filter/' + effect, name, { [driver]: 0 }, false)
        check('filter/' + effect, name, { [driver]: 1 }, true)
        check('filter/' + effect, name, { [driver]: driven }, true)
    }
}
check('filter/spiral', 'speed', { strength: -20 }, true)
check('filter/patchwork', 'squareSize', { relief: 0 }, true)
check('filter/waves', 'antialias', { strength: 0 }, true)

// The fluid solvers also use width and swirl when initializing their fields.
for (const [id, globals] of catalog) {
    if (!id.startsWith('flows/')) continue
    check(id, 'width', { sourceMix: 0 }, Boolean(globals.iterations))
    check(id, 'swirl', { coupling: 0 }, Boolean(globals.iterations))
    check(id, 'width', { sourceMix: 0.5, coupling: 0 }, true)
    check(id, 'swirl', { sourceMix: 0, coupling: 0.5 }, true)
    check(id, 'width', { sourceMix: driven }, true)
    check(id, 'swirl', { coupling: driven }, true)
    check(id, 'jitter', { sourceMix: 0, coupling: 0 }, true)
}

// Turning through a zero angle leaves propulsion and field weighting active.
for (const name of ['sensorAngle', 'sensorDistance']) {
    check('points/physarum', name, { turnSpeed: 0 }, false)
    check('points/physarum', name, { turnSpeed: 0.5 }, true)
    check('points/physarum', name, { turnSpeed: driven }, true)
}
check('points/physarum', 'inputWeight', { turnSpeed: 0 }, true)
check('points/physarum', 'moveSpeed', { turnSpeed: 0 }, true)

for (const [name, axis, other] of [['centerX', 'x', 'y'], ['centerY', 'y', 'x']]) {
    check('filter/scale', name, { [axis]: 1, [other]: 0.5 }, false)
    check('filter/scale', name, { [axis]: 0.5, [other]: 1 }, true)
    check('filter/scale', name, { [axis]: 1.5, [other]: 1 }, true)
    check('filter/scale', name, { [axis]: driven }, true)
}
for (const [id, driver, names] of [
    ['filter/wormhole', 'stride', ['kink', 'rotation', 'wrap']],
    ['filter/prismaticAberration', 'passthru', ['saturation']],
    ['filter/seamless', 'blend', ['curve']],
]) {
    for (const name of names) {
        check(id, name, { [driver]: 0 }, false)
        check(id, name, { [driver]: 0.5 }, true)
        check(id, name, { [driver]: driven }, true)
    }
}
check('filter/prismaticAberration', 'hueRotation', { passthru: 0 }, true)
check('filter/seamless', 'repeat', { blend: 0 }, true)
for (const kernel of [0, 1, 2]) {
    for (const name of ['kernel', 'channel', 'threshold', 'size', 'level', 'contourSide']) {
        const active = name === 'size' ? kernel !== 2 : ['level', 'contourSide'].includes(name) ? kernel === 2 : true
        check('filter/edge', name, { amount: 0, kernel }, false)
        check('filter/edge', name, { amount: 50, kernel }, active)
        check('filter/edge', name, { amount: driven, kernel }, active)
    }
}
check('filter/edge', 'invert', { amount: 0 }, true)
check('filter/edge', 'blend', { amount: 0 }, true)

console.log('mode-dependent UI controls: ok')
