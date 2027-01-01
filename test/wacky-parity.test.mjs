import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const read = path => readFileSync(new URL('../shaders/' + path, import.meta.url), 'utf8')
const scenes = ['berrySplash', 'monsterPlayroom', 'prismPrize', 'rainbowRun', 'starstepParade']

for (const scene of scenes) {
    test(scene + ' requires exact output on each recorded GPU', () => {
        const id = 'wacky/' + scene
        const probe = JSON.parse(read('effects/' + id + '/parity-case.json'))
        const evidence = JSON.parse(read('effects/' + id + '/parity-attestation.json'))
        const pin = JSON.parse(read('tests/fixtures/portable/pins/' + id + '.pin.json'))
        assert.equal(probe.epsilon, 0)
        assert.equal(evidence.effect, id)
        assert.equal(evidence.parity.mismatchCount, 0)
        assert.equal(evidence.parity.maxDiff, 0)
        assert.ok(!evidence.near)
        assert.deepEqual(pin.resolution, probe.resolution)
        assert.ok(Object.keys(pin.baselines).length)
        for (const [gpu, { webgl2, webgpu }] of Object.entries(pin.baselines)) {
            assert.match(webgl2.sha256, /^[a-f0-9]{64}$/)
            assert.equal(webgl2.readbackOrder, webgpu.readbackOrder, gpu)
            assert.equal(webgl2.sha256, webgpu.sha256, gpu)
        }
    })
}

// These operation boundaries matter even when the host GPU renders both forms identically.
for (const lang of ['glsl', 'wgsl']) {
    const shader = scene => {
        const program = 'synth' + scene[0].toUpperCase() + scene.slice(1)
        const path = 'effects/wacky/' + scene + '/' + lang + '/' + program + '.' + lang
        return read(path).replace(/\/\/[^\n]*/g, '').replace(/\s/g, '')
    }

    test('Berry Splash blends from the glass side in ' + lang, () => {
        assert.match(shader('berrySplash'), /col=mix\(sugarGlass\([^)]+\),col,1\.0-shell\)/)
    })

    test('Monster Playroom rounds the pillar offset without clipping in ' + lang, () => {
        const source = shader('monsterPlayroom')
        const offset = source.match(/offsetZ=min\(([\d.]+)\*cellValue\([^)]+\),([\d.]+)\*resolution\.x\);/)
        assert.ok(offset)
        assert.ok(Number(offset[1]) < Number(offset[2]))
        assert.match(source, /z(?::f32)?=2\.913\+offsetZ;/)
    })

    test('Prism Prize projects unit reflections before scaling the sparkle grid in ' + lang, () => {
        const source = shader('prismPrize')
        assert.ok(source.includes('normalize(reflect(ray,m))'))
        assert.ok(source.includes('sparkleNoise(v,2.709)'))
        assert.match(source, /q(?::vec2f)?=\(pos\.xy\+pos\.z\*vec2f?\([^)]+\)\)\*scale\*91\.0;/)
    })

    test('Rainbow Run keeps forward and up products separate in ' + lang, () => {
        const source = shader('rainbowRun')
        assert.match(source, /forward=clamp\((?:rr_)?dir\.z\*ahead,-bound,bound\);/)
        assert.match(source, /ray=normalize\(vec3f?\([^)]+\)\+(?:rr_)?dir\.y\*up-forward\);/)
    })

    test('Starstep Parade uses the perpendicular distance for non-unit ellipsoid rays in ' + lang, () => {
        const source = shader('starstepParade')
        assert.ok(source.includes('lateral=cross(c,d);'))
        assert.ok(source.includes('1.0-dot(lateral,lateral)/a;'))
        assert.ok(source.includes('chord=sqrt(h/a);'))
        assert.ok(source.includes('uvw=cross(lateral,d)/a-d*chord;'))
    })
}
