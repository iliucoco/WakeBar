import SwiftUI

@main
struct Icon {
    @MainActor
    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        let icon = Horizon(icon: true)
            .frame(width: 824, height: 824)
            .clipShape(RoundedRectangle(cornerRadius: 190, style: .continuous))
            .shadow(color: .black.opacity(0.28), radius: 17, y: 12)
            .frame(width: 1024, height: 1024)
        let renderer = ImageRenderer(content: icon)
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                renderer.scale = CGFloat(size * scale) / 1024
                let suffix = scale == 1 ? "" : "@2x"
                let url = directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
                guard let image = renderer.cgImage,
                    let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { throw CocoaError(.fileWriteUnknown) }
                try data.write(to: url)
            }
        }
    }
}
