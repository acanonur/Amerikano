// Renders AppIconView to a 1024x1024 opaque PNG and writes the AppIcon.appiconset.
// Run from the repo root:
//   swiftc -O -target arm64-apple-macos13 App/Views/LogoView.swift App/Views/Theme.swift \
//          Tools/make_icon.swift -o /tmp/icongen && /tmp/icongen [extraPreviewDir]
import SwiftUI
import AppKit

@main
struct IconGen {
    @MainActor
    static func main() throws {
        let renderer = ImageRenderer(content: AppIconView(size: 1024))
        renderer.scale = 1
        renderer.proposedSize = ProposedViewSize(width: 1024, height: 1024)
        guard let art = renderer.cgImage else { fatalError("render failed") }

        func opaque(_ src: CGImage, side: Int) -> CGImage {
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.setFillColor(CGColor(red: 0.556, green: 0.141, blue: 0.211, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
            ctx.interpolationQuality = .high
            ctx.draw(src, in: CGRect(x: 0, y: 0, width: side, height: side))
            return ctx.makeImage()!
        }
        func write(_ img: CGImage, to path: String) throws {
            let rep = NSBitmapImageRep(cgImage: img)
            guard let data = rep.representation(using: .png, properties: [:]) else { fatalError("png failed") }
            try data.write(to: URL(fileURLWithPath: path))
        }

        let dir = "App/Resources/Assets.xcassets/AppIcon.appiconset"
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let icon = opaque(art, side: 1024)
        try write(icon, to: "\(dir)/AppIcon-1024.png")
        let contents = """
        {
          "images" : [
            { "filename" : "AppIcon-1024.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
          ],
          "info" : { "author" : "xcode", "version" : 1 }
        }
        """
        try contents.write(toFile: "\(dir)/Contents.json", atomically: true, encoding: .utf8)
        try #"{ "info" : { "author" : "xcode", "version" : 1 } }"#
            .write(toFile: "App/Resources/Assets.xcassets/Contents.json", atomically: true, encoding: .utf8)

        // Optional small previews to check legibility: /tmp/icongen <dir>
        if CommandLine.arguments.count > 1 {
            let out = CommandLine.arguments[1]
            try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
            for s in [180, 120, 60, 40, 29] { try write(opaque(icon, side: s), to: "\(out)/icon-\(s).png") }
            try write(icon, to: "\(out)/icon-1024.png")
            // mono preview
            let mono = ImageRenderer(content: LogoView(size: 512, style: .mono(ink: .black, paper: .white))
                .background(Color.white))
            mono.scale = 1
            if let m = mono.cgImage { try write(m, to: "\(out)/mono-512.png") }
        }
        print("icon written")
    }
}
