// Use the Playwright installation of the Noisemaker development checkout.
import {createServer} from 'node:http'
import {readFile} from 'node:fs/promises'
import {extname,resolve,sep} from 'node:path'
import {createRequire} from 'node:module'
const {chromium} = createRequire(resolve(process.env.NOISEMAKER_SOURCE_DIR || '.build/engine','package.json'))('playwright')
export async function withPreviewServer(callback) {
  const types={'.js':'text/javascript','.json':'application/json','.html':'text/html','.css':'text/css','.svg':'image/svg+xml','.webp':'image/webp'}
  const server=createServer(async(req,res)=>{
    try{
      const pathname=new URL(req.url,'http://localhost').pathname
      if(pathname==='/fixture'){res.setHeader('Content-type','text/html');res.end('<!doctype html><link rel="icon" href="https://noisemaker.graphics/noisemaker.svg"><title>Preview capture</title>');return}
      const root=resolve(pathname==='/packages.json'||pathname==='/LICENSE'||/^\/(assets|effects)\//.test(pathname)?'cdn':'public')
      const file=resolve(root,'.'+(pathname==='/'?'/index.html':pathname))
      if(!file.startsWith(root+sep)) throw Error()
      const body=await readFile(file)
      res.setHeader('Content-Type',types[extname(file)] || 'application/octet-stream')
      res.end(body)
    }catch{res.writeHead(404);res.end()}
  })
  await new Promise(r=>server.listen(0,'127.0.0.1', r))
  try {
    await callback('http://127.0.0.1:'+server.address().port)
  }finally{server.closeAllConnections();server.close()}
}

export async function launchPreview() {
  const browser=await chromium.launch({channel:'chrome',headless:true,args:['--enable-unsafe-webgpu',...(process.platform==='darwin'?['--use-angle=metal']:['--enable-unsafe-swiftshader','--use-angle=swiftshader','--enable-features=Vulkan','--use-vulkan=swiftshader'])]})
  try {
    const page=await browser.newPage({viewport:{width:1440,height:920}})
    return {browser,page}
  } catch(error) {
    await browser.close()
    throw error
  }
}

export async function browserTest(callback) {
  await withPreviewServer(async url=>{
    const {browser,page}=await launchPreview()
    try {await callback(page,url)} finally {await browser.close()}
  })
}
