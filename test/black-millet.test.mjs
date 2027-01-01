import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const read = file => readFileSync(new URL('../shaders/effects/scenery/blackMillet/' + file, import.meta.url), 'utf8')
const { textures, passes } = JSON.parse(read('definition.json'))

test('Black Millet stores per-axis hulls and one occupancy entry per tile', () => {
    const { _tiles, _clumps, _bristles, _bounds } = textures
    assert.deepEqual(_tiles, { width: 96, height: 80, format: 'rgba32f' })
    assert.deepEqual(_clumps, {
        width: _tiles.width + _tiles.height,
        height: _bristles.height + _bounds.height / 96,
        format: 'rgba32f',
    })
    assert.equal(passes.tiles.inputs.clumpTex, passes.clumps.outputs.color)
    assert.equal(passes.world.inputs.clumpTex, passes.clumps.outputs.color)
    assert.equal(passes.world.inputs.tilesTex, passes.tiles.outputs.color)
})

for (const lang of ['glsl', 'wgsl']) {
    test('Black Millet skips only empty smoke voxels in ' + lang, () => {
        const source = read(lang + '/density.' + lang)
        const [, bound] = source.match(/if \(mass\+([\d.]+)\+0\.119\*(?:uniforms\.)?veil-0\.069 < -0\.004\)/)
        const fringe = source.match(/fringe(?:: f32)? = (.*);/)[1]
        const terms = [...fringe.matchAll(/([\d.]+)\*\(\w+-([\d.]+)\)/g)]
        assert.equal(terms.length, 4)
        const maximum = terms.reduce((sum, [, weight, center]) => sum + Number(weight) * (1 - Number(center)), 0)
        assert.ok(maximum < Number(bound))
        assert.match(source, /smoothstep\(-0\.004,0\.076,plume\)/)
    })

    test('Black Millet only culls the surrounding ridge outside the authored lens in ' + lang, () => {
        const hills = read(lang + '/hills.' + lang)
        assert.match(hills, /pixel\.x>=1280\.0 && !rigChanged\(\)/)
        const [, narrow, wide] = hills.match(/resolution\.x>=([\d.]+)\*.*resolution\.y && .*resolution\.x<=([\d.]+)\*/)
        const world = read(lang + '/world.' + lang)
        const focal = Number(world.match(/focal(?:: f32)? = ([\d.]+);/)[1])
        const roll = Number(world.match(/film = turn\(film,([\d.]+)\*/)[1])
        const [, tilt, lift] = world.match(/film\.y,focal\),([\d.]+)\+([\d.]+)\*/)
        const pitch = Number(tilt) + Number(lift)
        const yaw = Number(world.match(/film\.x,yz\.y\),([\d.]+)\*/)[1])
        const scale = Number(world.match(/resolution\.x\*([\d.]+)\);/)[1])
        const [, side, depth] = world.match(/abs\(ray\.x\)\*([\d.]+)<=([\d.]+)\*ray\.z/)
        // Bound the corners after each camera rotation, allowing each angle
        // to reach its extreme independently of the animation phase.
        const x = Math.max(Number(wide), 1 / scale) / 2
        const y = 0.5 / Math.min(1, Number(narrow) * scale)
        const rolledX = x + y * Math.sin(roll)
        const rolledY = y + x * Math.sin(roll)
        const minZ = focal * Math.cos(pitch) - rolledY * Math.sin(pitch)
        const maxZ = focal + rolledY * Math.sin(pitch)
        const forward = minZ * Math.cos(yaw) - rolledX * Math.sin(yaw)
        const lateral = rolledX + maxZ * Math.sin(yaw)
        assert.ok(forward > 0 && lateral / forward < Number(depth) / Number(side))
    })
}
