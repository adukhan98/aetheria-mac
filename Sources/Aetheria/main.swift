import AppKit

let args = CommandLine.arguments
if args.count>=4 && args[1]=="--export" {
    let url = URL(fileURLWithPath:args[2],isDirectory:true)
    do {
        try Preview.render(folder:url, movie:args[3]=="movie")
        try "OK".write(to:url.appendingPathComponent("render.log"),atomically:true,encoding:.utf8)
    } catch {
        try? error.localizedDescription.write(to:url.appendingPathComponent("render.log"),atomically:true,encoding:.utf8)
        exit(1)
    }
}
else {
    let app = NSApplication.shared
    let delegate = Desktop()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    app.run()
}
