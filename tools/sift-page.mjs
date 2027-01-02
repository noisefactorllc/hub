import { createServer } from 'node:http'
import { readFile } from 'node:fs/promises'
import { pathToFileURL } from 'node:url'

const files = new Set(['/sift-view.js', '/sift-hashes.mjs', '/sift-bench.mjs', '/sift-shaders.mjs', '/sift.mjs'])
const html = `<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Noisemaker Hash Lab</title>
<link rel="icon" href="data:,">
<link rel="stylesheet" href="https://handfish.noisefactor.io/0/styles/index.css">
<link rel="stylesheet" href="https://handfish.noisefactor.io/0/styles/themes/gray.css">
<style>
  :root { color-scheme: dark; font: 15px system-ui, sans-serif; background: #141619; color: #f1f2f4; }
  body { margin: 0; }
  main { max-width: 1480px; margin: auto; padding: clamp(16px, 4vw, 56px); }
  h1 { font-size: clamp(28px, 4vw, 48px); letter-spacing: -.055em; margin: 0 0 22px; }
  h2 { font-size: 18px; margin: 0 0 16px; }
  .controls, .choices { display: flex; flex-wrap: wrap; align-items: end; gap: 12px 20px; margin-bottom: 16px; }
  label { display: grid; gap: 6px; color: #c1c6d0; font-size: 13px; }
  .choices label { display: flex; gap: 6px; align-items: center; }
  select, input { accent-color: #a3c7ff; }
  input[type=number], select { min-height: 32px; background: #23262c; color: #f1f2f4; border: 1px solid #454b56; border-radius: 5px; padding: 0 7px; }
  .status { color: #c1c6d0; min-height: 22px; }
  #results { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 450px), 1fr)); gap: 18px; }
  article { min-width: 0; background: #1b1e22; border: 1px solid #343942; border-radius: 10px; padding: 16px; }
  .panels { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 12px; }
  figure { margin: 0; min-width: 0; }
  figure:last-child { grid-column: 1 / -1; }
  .pixels { overflow: auto; background: #101113; border: 1px solid #343942; aspect-ratio: 1; }
  figure:last-child .pixels { aspect-ratio: 3; }
  canvas { display: block; image-rendering: pixelated; }
  figcaption { color: #c1c6d0; font-size: 12px; margin-top: 5px; }
</style>
<main>
  <h1>Noisemaker Hash Lab</h1>
  <div class="controls" id="controls"></div>
  <div class="choices" id="choices" aria-label="Hashes to compare"></div>
  <p id="status" class="status" role="status"></p>
  <div id="results"></div>
</main>
<script type="module" src="/sift-view.js"></script>
</html>`

export async function startPage({ port = 0 } = {}) {
    const server = createServer(async (req, res) => {
        const path = req.url.split('?')[0]
        try {
            if (req.method !== 'GET' || (path !== '/' && !files.has(path))) {
                res.writeHead(404).end()
                return
            }
            const body = path === '/' ? html : await readFile(new URL('.' + path, import.meta.url))
            res.writeHead(200, {
                'Content-Type': path === '/' ? 'text/html; charset=utf-8' : 'text/javascript; charset=utf-8',
                'Cache-Control': 'no-store',
                'X-Content-Type-Options': 'nosniff',
            }).end(body)
        } catch {
            res.writeHead(500).end()
        }
    })
    await new Promise((resolve, reject) => {
        server.once('error', reject)
        server.listen(port, '127.0.0.1', resolve)
    })
    return {
        url: `http://127.0.0.1:${server.address().port}`,
        close: () => new Promise((resolve, reject) => {
            server.close(error => error ? reject(error) : resolve())
            server.closeAllConnections()
        }),
    }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
    const { url } = await startPage()
    console.log(url)
}
