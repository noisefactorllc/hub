import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const sections = {
    jewelFern: 4,
    lastInterlock: 2,
    polesApart: 1,
    sapphireFlight: 4,
    theGreatDivide: 2,
    wingspan: 2,
}

for (const lang of ['glsl', 'wgsl']) {
    test('Retro probes visit each side once and preserve the clamped section calculation in ' + lang, () => {
        for (const [effect, index] of Object.entries(sections)) {
            const program = 'synth' + effect[0].toUpperCase() + effect.slice(1)
            const path = '../shaders/effects/retro/' + effect + '/' + lang + '/' + program + '.' + lang
            const shader = readFileSync(new URL(path, import.meta.url), 'utf8').replace(/\s/g, '')
            const probe = 'probe' + index
            const cast = lang === 'glsl' ? 'float' : 'f32'
            const loop = shader.split('=0;' + probe + '<')[1]
            const section = 'clamp(home' + index + '+' + cast + '(' + probe + ')*'
            assert.ok(loop?.includes(section), effect)
            const count = parseInt(loop, 10)
            assert.ok(loop.startsWith(count + ';' + probe + '++){'), effect)
            const terms = loop.split(section)[1].match(/^([\d.]+)-([\d.]+),(-[\d.]+),([\d.]+)\);/)
            assert.ok(terms, effect)
            const [stride, offset, left, right] = terms.slice(1).map(Number)
            const clamp = value => Math.max(left, Math.min(right, value))
            for (const home of [-0.5, 0.5]) {
                const visits = Array.from({ length: count }, (_, i) => clamp(home + i * stride - offset))
                assert.deepEqual(visits, [-0.5, 0.5], effect)
            }
        }
    })
}
