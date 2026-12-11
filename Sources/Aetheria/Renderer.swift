import AppKit
import MetalKit

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

final class Renderer {
    let device: MTLDevice
    let scene = Scene()
    let queue: MTLCommandQueue
    private let world, birds, lights: MTLRenderPipelineState
    private let wave: MTLComputePipelineState
    private var surface, scratch: MTLTexture
    private let painting, day, dusk, noise, reflection: MTLTexture
    private var accumulator: Float = 0
    private var pendingTouch = Vec.zero
    private var previousPoint = Point.zero
    private var tick: Int = 0
    private let inFlight = DispatchSemaphore(value:3)
    private let instances: [MTLBuffer]
    private let feathers: [MTLBuffer]

    init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let shader = Bundle.main.url(forResource:"World",withExtension:"metal"),
              let picture = Bundle.main.url(forResource:"Lake",withExtension:"png")
        else { throw Failure("Aetheria needs Metal and the artwork in the app bundle.") }
        self.device = device
        self.queue = queue
        let library = try device.makeLibrary(source:String(contentsOf:shader,encoding:.utf8),options:nil)
        func pipeline(_ vert:String, _ frag:String, _ blend:Bool) throws -> MTLRenderPipelineState {
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = library.makeFunction(name:vert)
            desc.fragmentFunction = library.makeFunction(name:frag)
            let c = desc.colorAttachments[0]!
            c.pixelFormat = .bgra8Unorm
            c.isBlendingEnabled = blend
            if blend {
                c.sourceRGBBlendFactor = .one
                c.sourceAlphaBlendFactor = .one
                c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor:desc)
        }
        world = try pipeline("screen","landscape",false)
        birds = try pipeline("bird","feather",true)
        lights = try pipeline("billboard","dab",true)
        guard let fn = library.makeFunction(name:"wave") else { throw Failure("Missing ripple kernel") }
        wave = try device.makeComputePipelineState(function:fn)
        let loader = MTKTextureLoader(device:device)
        let options: [MTKTextureLoader.Option:Any] = [.SRGB:false,.generateMipmaps:false]
        painting = try loader.newTexture(URL:picture,options:options)
        day = try loader.newTexture(URL:picture.deletingLastPathComponent().appendingPathComponent("Day.png"),options:options)
        dusk = try loader.newTexture(URL:picture.deletingLastPathComponent().appendingPathComponent("Dusk.png"),options:options)
        func texture(_ fmt:MTLPixelFormat,_ w:Int,_ h:Int,_ extra:MTLTextureUsage) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:fmt,width:w,height:h,mipmapped:false)
            d.usage = [.shaderRead,extra]
            d.storageMode = .shared
            guard let image = device.makeTexture(descriptor:d) else { throw Failure("Could not allocate texture") }
            return image
        }
        noise = try texture(.r8Unorm,256,256,[])
        var seed = Seed()
        let values = (0..<65536).map { _ in UInt8(seed.next()*255) }
        noise.replace(region:MTLRegionMake2D(0,0,256,256),mipmapLevel:0,withBytes:values,bytesPerRow:256)
        reflection = try texture(.bgra8Unorm,1024,448,.renderTarget)
        surface = try texture(.rg16Float,768,364,.shaderWrite)
        scratch = try texture(.rg16Float,768,364,.shaderWrite)
        let zeros = [UInt32](repeating:0,count:768*364)
        surface.replace(region:MTLRegionMake2D(0,0,768,364),mipmapLevel:0,withBytes:zeros,bytesPerRow:768*4)
        func buffers(_ length:Int) throws -> [MTLBuffer] {
            try (0..<3).map { _ in
                guard let b = device.makeBuffer(length:length,options:.storageModeShared) else { throw Failure("Could not allocate vertex buffer") }
                return b
            }
        }
        instances = try buffers(8192*MemoryLayout<Sprite>.stride)
        feathers = try buffers(8192*MemoryLayout<Feather>.stride)
    }

    @discardableResult
    func draw(to output: MTLTexture, dt: Float, cursor: Point?, held: Bool, drawable: CAMetalDrawable? = nil,
              framing: Vec? = nil) -> MTLCommandBuffer? {
        guard let cb = queue.makeCommandBuffer() else { return nil }
        inFlight.wait()
        cb.addCompletedHandler { [inFlight] _ in inFlight.signal() }
        scene.step(dt:dt, aspect:Float(output.width)/Float(output.height), cursor:cursor, held:held)
        var frame = scene.frame
        // A camera crop for film exports. Interaction and physics stay in desktop coordinates.
        if let crop = framing {
            frame.view += Vec(frame.view.z,frame.view.w,frame.view.z,frame.view.w)
                          * Vec(crop.x,crop.y,crop.z-1,crop.w-1)
        }
        let length = MemoryLayout<Uniforms>.stride
        let sprites = instances[tick%3], wings = feathers[tick%3]
        tick += 1
        let n = min(scene.brushes.count,sprites.length/MemoryLayout<Sprite>.stride)
        let m = min(scene.flock.verts.count,wings.length/MemoryLayout<Feather>.stride)
        scene.brushes.withUnsafeBytes { data in
            if let raw = data.baseAddress { memcpy(sprites.contents(),raw,n*MemoryLayout<Sprite>.stride) }
        }
        scene.flock.verts.withUnsafeBytes { data in
            if let raw = data.baseAddress { memcpy(wings.contents(),raw,m*MemoryLayout<Feather>.stride) }
        }
        accumulator += dt*60
        let steps = min(5,Int(accumulator+0.0001))
        accumulator -= Float(steps)
        pendingTouch.x = max(pendingTouch.x,frame.touch.x)
        if frame.touch.y>0 {
            pendingTouch.y = frame.touch.y
            pendingTouch.z = frame.touch.z
            pendingTouch.w = frame.touch.w
        }
        if steps>0,let compute = cb.makeComputeCommandEncoder() {
            var u = frame
            u.touch = pendingTouch
            if pendingTouch.x>0 && simd_distance(Point(frame.pointer.x,frame.pointer.y),previousPoint)<420 {
                u.pointer.z = previousPoint.x
                u.pointer.w = previousPoint.y
            }
            compute.setComputePipelineState(wave)
            for _ in 0..<steps {
                compute.setTexture(surface,index:0)
                compute.setTexture(scratch,index:1)
                compute.setBytes(&u,length:length,index:0)
                compute.dispatchThreads(MTLSize(width:768,height:364,depth:1),threadsPerThreadgroup:MTLSize(width:16,height:16,depth:1))
                compute.memoryBarrier(scope:.textures)
                swap(&surface,&scratch)
                u.touch = .zero
            }
            compute.endEncoding()
            previousPoint = Point(frame.pointer.x,frame.pointer.y)
            pendingTouch = .zero
        }
        func pass(_ tex: MTLTexture,_ clear:Bool) -> MTLRenderCommandEncoder {
            let desc = MTLRenderPassDescriptor()
            let c = desc.colorAttachments[0]!
            c.texture = tex
            c.loadAction = clear ? .clear : .dontCare
            c.clearColor = MTLClearColorMake(0,0,0,0)
            c.storeAction = .store
            return cb.makeRenderCommandEncoder(descriptor:desc)!
        }
        func brushPass(_ enc:MTLRenderCommandEncoder, _ u:inout Uniforms,_ start:Int,_ count:Int) {
            if count<=0 { return }
            enc.setRenderPipelineState(lights)
            enc.setVertexBytes(&u,length:length,index:0)
            enc.setFragmentBytes(&u,length:length,index:0)
            enc.setFragmentTexture(painting,index:0)
            enc.setFragmentTexture(day,index:4)
            enc.setFragmentTexture(dusk,index:5)
            enc.setVertexBuffer(sprites,offset:start*MemoryLayout<Sprite>.stride,index:1)
            enc.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:6,instanceCount:count)
        }
        let k = min(n,scene.reflectionCount)
        let mirrored = pass(reflection,true)
        var mirrorFrame = frame
        mirrorFrame.view = Vec(0,0,1536,672)
        brushPass(mirrored,&mirrorFrame,0,k)
        mirrored.endEncoding()
        let enc = pass(output,false)
        enc.setRenderPipelineState(world)
        enc.setFragmentBytes(&frame,length:length,index:0)
        enc.setFragmentTexture(painting,index:0)
        enc.setFragmentTexture(noise,index:1)
        enc.setFragmentTexture(surface,index:2)
        enc.setFragmentTexture(reflection,index:3)
        enc.setFragmentTexture(day,index:4)
        enc.setFragmentTexture(dusk,index:5)
        enc.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        enc.setVertexBytes(&frame,length:length,index:0)
        if m>0 {
            enc.setRenderPipelineState(birds)
            enc.setVertexBuffer(wings,offset:0,index:1)
            enc.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:m)
        }
        brushPass(enc,&frame,0,n)
        enc.endEncoding()
        if let drawable { cb.present(drawable) }
        cb.commit()
        return cb
    }
}
