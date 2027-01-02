import assert from 'node:assert/strict'
import test from 'node:test'
import { startPage } from '../tools/sift-page.mjs'
import { HASHES } from '../tools/sift-hashes.mjs'
import { SHADERS } from '../tools/sift-shaders.mjs'

test('visual preview serves only its allowlisted files on IPv4 loopback', async () => {
    const { url, close } = await startPage({})
    try {
        assert.equal(new URL(url).hostname, '127.0.0.1')
        for (const route of ['/', '/sift-view.js', '/sift-shaders.mjs', '/sift-hashes.mjs', '/sift-bench.mjs', '/sift.mjs']) {
            assert.equal((await fetch(url + route)).status, 200, route)
        }
        for (const route of ['/../package.json', '/%2e%2e/package.json', '/sift-search.mjs']) {
            assert.equal((await fetch(url + route)).status, 404, route)
        }
    } finally {
        await close()
    }
})

test('every published hash has a three-input shader on both backends', () => {
    assert.deepEqual([...SHADERS.keys()], [...HASHES.keys()].filter(name => name !== 'control'))
    for (const { glsl, wgsl, call } of SHADERS.values()) {
        assert.ok(glsl.includes(call[3]))
        assert.ok(wgsl.includes(call[3]))
    }
})
