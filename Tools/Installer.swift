import SwiftUI

@main
struct Installer {
    @MainActor static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        let version = CommandLine.arguments[2]
        let background = ZStack(alignment: .topLeading) {
            Color(red: 0.96, green: 0.97, blue: 1)
            Horizon().frame(height: 122)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(verbatim: "WakeBar").font(.system(size: 33, weight: .bold))
                Text(verbatim: version).font(.system(size: 16, weight: .medium)).opacity(0.85)
            }
            .foregroundStyle(.white)
            .padding(.leading, 38)
            .padding(.top, 39)
            Image(systemName: "arrow.right")
                .font(.system(size: 48, weight: .bold))
                .foregroundStyle(Color(red: 0.32, green: 0.32, blue: 0.73))
                .position(x: 300, y: 209)
            VStack(spacing: 6) {
                Text("将 WakeBar 拖到右侧的应用程序文件夹").font(.system(size: 17, weight: .semibold))
                Text("Drag WakeBar to Applications.")
                Text("WakeBar をアプリケーションフォルダにドラッグします.")
            }
            .font(.system(size: 13))
            .foregroundStyle(Color(red: 0.17, green: 0.19, blue: 0.37))
            .position(x: 300, y: 339)
        }
        .frame(width: 600, height: 396)
        let renderer = ImageRenderer(content: background)
        for scale in [1, 2] {
            renderer.scale = CGFloat(scale)
            let url = directory.appendingPathComponent(scale == 1 ? "install.png" : "install@2x.png")
            guard let image = renderer.cgImage,
                let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: url)
        }
    }
}
