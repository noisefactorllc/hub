import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const definition = id => JSON.parse(readFileSync(new URL('../shaders/effects/' + id + '/definition.json', import.meta.url)))

test('blendMode3d keeps the mixer controls and the color-only volume pass contract', () => {
    const mixer = definition('mixer/blendMode')
    const palette = definition('filter3d/palette3d')
    const volume = definition('filter3d/blendMode3d')
    const { blendTex, ...controls } = mixer.globals
    assert.deepEqual(volume.globals, {
        volumeSize: palette.globals.volumeSize,
        ...controls,
        blendVol: { ...blendTex, type: 'volume' },
    })
    assert.deepEqual(volume.textures, palette.textures)
    assert.equal(volume.outputGeo, 'inputGeo')
    assert.equal(volume.outputTex3d, palette.outputTex3d)
    assert.deepEqual(volume.passes.render, {
        ...palette.passes.render,
        program: volume.func,
        inputs: { ...palette.passes.render.inputs, tex: 'blendVol' },
        uniforms: mixer.passes.render.uniforms,
    })
})
