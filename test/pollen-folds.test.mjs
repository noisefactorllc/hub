import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

for (const lang of ['glsl', 'wgsl']) {
    test('Pollen Cathedral skips only folds beyond shell and last-hit range in ' + lang, () => {
        const path = '../shaders/effects/fractals/pollenCathedral/' + lang + '/synthPollenCathedral.' + lang
        const src = readFileSync(new URL(path, import.meta.url), 'utf8').replace(/\s/g, '')
        const limit = lang === 'glsl'
            ? src.match(/foldLimit=form>=0\.0&&detail>=0\.0\?([\d.]+):sc\*0\.762;if\(mass<foldLimit\)/)
            : src.match(/if\(mass<([\d.]+)\|\|\(mass<sc\*0\.762&&!\(form>=0\.0&&detail>=0\.0\)\)\)/)
        assert.ok(limit, 'retain the original threshold for negative form or detail')
        const cutoff = Number(limit[1])

        // The squared lengths of the sine and permuted cosine sum to three.
        // Half that bounds their dot product. Leave room for trig rounding.
        assert.ok(src.includes('abs(dot(sin(u*2.417),cos(u.zxy*2.417)))'))
        assert.ok(src.includes('(pore-0.571-0.711*form)*0.168'))
        assert.ok(src.includes('sc*=0.394945'))
        const scale = Number(src.match(/sc(?::f32)?=([\d.]+);/)[1])
        assert.ok(cutoff > (1.515 - 0.571) * 0.168 * scale)

        // The final step can shade a near miss using the trap color.
        const far = Number(src.match(/farD(?::f32)?=([\d.]+);/)[1])
        assert.ok(src.includes('min(0.00224,max(0.00029,0.445/fullResolution.y))*(1.29-detail*0.54)'))
        assert.ok(src.includes('eps=max(0.00118,px*(dist+path))'))
        assert.ok(src.includes('lastStep<3.1*eps&&travel<farD'))
        assert.ok(cutoff > 3.1 * Math.max(0.00118, 0.00224 * 1.29 * far))
        assert.ok(cutoff <= 0.38, 'avoid unnecessary pore evaluations')
    })
}
