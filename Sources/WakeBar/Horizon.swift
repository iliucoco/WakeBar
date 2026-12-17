import SwiftUI

struct Horizon: View {
    var icon = false

    var body: some View {
        Canvas { canvas, size in
            let w = size.width
            let h = size.height
            let bounds = Path(CGRect(origin: .zero, size: size))
            let sun = CGPoint(x: w * (icon ? 0.55 : 0.77), y: h * 0.46)
            let radius = h * (icon ? 0.245 : 0.19)
            let sky = Gradient(colors: [
                Color(red: 0.18, green: 0.22, blue: 0.54),
                Color(red: 0.56, green: 0.51, blue: 0.88),
                Color(red: 1, green: 0.64, blue: 0.58),
                Color(red: 1, green: 0.83, blue: 0.58),
            ])
            canvas.fill(
                bounds,
                with: .linearGradient(
                    sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.75)
                ))
            for i in 1...30 {
                let x = CGFloat(i * 37 % 97) * w / 97
                let y = CGFloat(i * 17 % 41) * h / 100
                let d = h * (i % 5 == 0 ? 0.021 : 0.011)
                canvas.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(.white.opacity(0.65)))
            }
            canvas.fill(
                bounds,
                with: .radialGradient(
                    Gradient(colors: [.yellow.opacity(0.62), .orange.opacity(0)]),
                    center: sun, startRadius: radius * 0.6, endRadius: radius * 2.6
                ))
            let disc = CGRect(x: sun.x - radius, y: sun.y - radius, width: 2 * radius, height: 2 * radius)
            canvas.fill(Path(ellipseIn: disc), with: .color(Color(red: 1, green: 0.96, blue: 0.79)))

            func ridge(_ points: [(CGFloat, CGFloat)], color: Color) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h))
                for (x, y) in points { path.addLine(to: CGPoint(x: x * w, y: y * h)) }
                path.addLine(to: CGPoint(x: w, y: h))
                path.closeSubpath()
                canvas.fill(path, with: .color(color))
            }

            ridge(
                [
                    (0, 0.45), (0.28, 0.63), (0.45, 0.48), (0.57, 0.69), (0.65, 0.54),
                    (0.74, 0.66), (0.8, 0.57), (0.83, 0.59), (0.93, 0.4), (1, 0.49),
                ],
                color: Color(red: 0.57, green: 0.42, blue: 0.73))
            ridge(
                [
                    (0, 0.68), (0.29, 0.45), (0.4, 0.68), (0.47, 0.62), (0.56, 0.48),
                    (0.64, 0.65), (0.68, 0.68), (0.83, 0.87), (1, 0.64),
                ],
                color: Color(red: 0.31, green: 0.28, blue: 0.62))
            ridge(
                [
                    (0, 0.45), (0.35, 0.74), (0.58, 0.94), (0.74, 0.76), (0.84, 0.69),
                    (0.93, 0.56), (1, 0.52),
                ], color: Color(red: 0.19, green: 0.18, blue: 0.46))
            ridge(
                [(0, 0.69), (0.33, 0.57), (0.54, 0.79), (0.82, 1), (1, 0.75)],
                color: Color(red: 0.105, green: 0.12, blue: 0.35))
            if !icon {
                let shade = Color(red: 0.12, green: 0.14, blue: 0.39)
                canvas.fill(
                    bounds,
                    with: .linearGradient(
                        Gradient(colors: [shade, shade.opacity(0.88), shade.opacity(0)]),
                        startPoint: .zero, endPoint: CGPoint(x: w * 0.7, y: 0)
                    ))
            }
        }
        .accessibilityHidden(true)
    }
}
