// Preview client for the engine's own catalog. Only the approved release index supplies IDs.
import {CanvasRenderer, normalizePortableDefinition, fileMapFromZip, loadPortablePackage, instantiatePortableEffect,
  defaultCapabilityRegistry} from './shaders/src/index.js'
import {CATALOG_CONTEXT} from './shaders/src/portable/instantiate.js'
import {programCameraProvider} from './shaders/src/portable/providers/program-camera.js'
import {extractEffectNamesFromDsl,UIController} from './demo/shaders/lib/demo-ui.js'
import {ProgramState} from './demo/shaders/lib/program-state.js'

if (!defaultCapabilityRegistry.get(programCameraProvider.id,programCameraProvider.version)) {
  defaultCapabilityRegistry.register(programCameraProvider)
}

export async function decode(bytes,entry) {
  const files=await fileMapFromZip(new Uint8Array(bytes))
  if(files.diagnostics.length)throw Error(JSON.stringify(files.diagnostics))
  const data=loadPortablePackage(files.files)
  if(data.diagnostics.length)throw Error(JSON.stringify(data.diagnostics))
  const {namespace,func}=data.definition
  if(namespace+'/'+func!==entry.id)throw Error('Package identity mismatch')
  const normalized=normalizePortableDefinition(data.definition,{loadedShaders:false})
  if(normalized.diagnostics.length)throw Error(JSON.stringify(normalized.diagnostics))
  data.definition=normalized.definition
  if(entry.paramAliases)data.definition.paramAliases=entry.paramAliases
  return data
}

// The renderer owns starter ops, enum registration and the loaded-effects cache.
class CollectionRenderer extends CanvasRenderer {
  async loadEffectFromBundle(namespace,name) {
    const id=namespace+'/'+name
    const data=await this.resolveMember(id)
    if(data.definition.namespace!==namespace || data.definition.func!==name)throw Error('Unknown member '+id)
    const instance=instantiatePortableEffect(data,{registrationContext:CATALOG_CONTEXT})
    return {namespace,name,instance}
  }
}
export async function createPreview(canvas,basePath,resolveMember,preferWebGPU=false) {
  const renderer=new CollectionRenderer({canvas,width:canvas.width,height:canvas.height,basePath,preferWebGPU,useBundles:true,adaptivePreview:()=>true})
  renderer.resolveMember=resolveMember
  await renderer.loadManifest()
  async function compile(dsl) {
    const ids=extractEffectNamesFromDsl(dsl,renderer.manifest).map(e=>e.effectId)
    const loaded=await renderer.loadEffects(ids)
    if(loaded.failed?.length) throw loaded.failed[0].error
    const result=await renderer.compile(dsl)
    if(result?.success===false)throw Error(JSON.stringify(result.diagnostics))
    await renderer.pipeline.whenAsyncInitsSettled?.()
    return ids
  }
  return {api:{ProgramState,evaluateEnableCondition:UIController.evaluateEnableCondition},renderer,compile}
}
