import AppKit
import Metal
import AVFoundation

// Deterministic, HUD-free demonstration, using the same scene and interactions.
enum Preview {
    static func render(folder:URL,movie:Bool) throws {
        let renderer = try Renderer()
        let w = movie ? 2160 : 3024, h = movie ? 1404 : 1964
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
        desc.storageMode = .shared
        desc.usage = [.renderTarget,.shaderRead]
        guard let output = renderer.device.makeTexture(descriptor:desc) else { throw Failure("Output texture unavailable") }
        var video: Film?
        if movie { video = try Film(folder:folder,width:w,height:h) }
        var show = Showcase()
        let frames = Showcase.duration*30
        let stills = [46:"Flight", 141:"Heart", 276:"Daylight", 489:"Lanterns", 631:"Eclipse"]
        let gallery = folder.appendingPathComponent("Stills",isDirectory:true)
        if !movie { try FileManager.default.createDirectory(at:gallery,withIntermediateDirectories:true) }
        for i in 0..<frames {
            try autoreleasepool {
                let pos = show.drive(renderer.scene,dt:1/30)
                guard let command = renderer.draw(to:output,dt:1/30,cursor:pos,held:false)
                else { throw Failure("Renderer did not submit a frame") }
                command.waitUntilCompleted()
                if let error = command.error { throw error }
                if let video {
                    try video.write(frame:i,texture:output)
                } else if let name = stills[i] {
                    let data = NSMutableData(length:4*w*h)!
                    output.getBytes(data.mutableBytes,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
                    let flags = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
                    let cg = CGContext(data:data.mutableBytes,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:flags)!
                    let rep = NSBitmapImageRep(cgImage:cg.makeImage()!)
                    try rep.representation(using:.png,properties:[:])?.write(to:gallery.appendingPathComponent("\(name).png"))
                }
            }
        }
        try video?.finish()
    }
}

final class Film {
    let writer: AVAssetWriter
    let track: AVAssetWriterInput
    let pixels: AVAssetWriterInputPixelBufferAdaptor
    init(folder:URL,width:Int,height:Int) throws {
        let file = folder.appendingPathComponent("Aetheria.mp4")
        if FileManager.default.fileExists(atPath:file.path) { throw Failure("Move the previous export before rendering another movie.") }
        writer = try AVAssetWriter(outputURL:file,fileType:.mp4)
        let settings: [String:Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey:width,AVVideoHeightKey:height,
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:22_000_000,AVVideoMaxKeyFrameIntervalKey:60,AVVideoProfileLevelKey:AVVideoProfileLevelH264HighAutoLevel],
            AVVideoColorPropertiesKey:[AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2,AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2]
        ]
        track = AVAssetWriterInput(mediaType:.video,outputSettings:settings)
        pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:track,sourcePixelBufferAttributes:[
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
        writer.add(track)
        guard writer.startWriting() else { throw writer.error ?? Failure("Cannot start movie writer") }
        writer.startSession(atSourceTime:.zero)
    }
    func write(frame:Int,texture:MTLTexture) throws {
        while !track.isReadyForMoreMediaData {
            guard writer.status == .writing else { throw writer.error ?? Failure("Movie writer stopped") }
            Thread.sleep(forTimeInterval:0.002)
        }
        var newImage: CVPixelBuffer?
        guard let pool = pixels.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil,pool,&newImage)==kCVReturnSuccess, let pixel = newImage else { throw Failure("Video pixel buffer failed") }
        CVPixelBufferLockBaseAddress(pixel,[])
        texture.getBytes(CVPixelBufferGetBaseAddress(pixel)!,bytesPerRow:CVPixelBufferGetBytesPerRow(pixel),from:MTLRegionMake2D(0,0,texture.width,texture.height),mipmapLevel:0)
        CVPixelBufferUnlockBaseAddress(pixel,[])
        guard pixels.append(pixel,withPresentationTime:CMTime(value:Int64(frame),timescale:30)) else { throw writer.error ?? Failure("Frame failed") }
    }
    func finish() throws {
        track.markAsFinished()
        let done = DispatchSemaphore(value:0)
        writer.finishWriting { done.signal() }
        done.wait()
        if let error = writer.error { throw error }
    }
}
