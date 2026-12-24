import assert from 'node:assert/strict'

import { withScenePage } from './helpers/scene-gi-page.mjs'

// Looking out from the centre of a spherical shell, a normal and the ray
// towards the eye can have a dot product just above one after rounding.
const shell = 'shape3d(loopAOffset: sphere, loopBOffset: sphere, loopAScale: 80, loopBScale: 80)'
const views = [
    ['renderCubemap3d', 'threshold: 0.6'],
    ['render3d', 'threshold: 0.6'],
    ['renderLit3d', 'threshold: 0.6, translation: vec3(0, 0, 5), rotation: vec3(0, 0, 0), rimPower: 1.5']
]

await withScenePage(async ({ render, problems }) => {
    for (const backend of ['webgl2', 'webgpu']) {
        for (const [effect, settings] of views) {
            const dsl = `search synth3d, render
${shell}.${effect}(${settings}).write(o0)
render(o0)`
            const [screen] = await render({
                backend, width: 257, height: 257, dsl, times: [0, 0],
                effects: ['synth3d/shape3d', `render/${effect}`], targets: ['screen']
            })
            const label = `${backend} ${effect}`
            assert.ok(screen.pixels.every(Number.isFinite), `${label} has a nonfinite rim`)
            assert.ok(screen.pixels.some((v, i) => i % 4 === 0 && v > 0.3), `${label} missed the shell`)
            console.log(`PASS ${label} draws a finite rim`)
        }
    }
    assert.deepEqual(problems, [])
})
