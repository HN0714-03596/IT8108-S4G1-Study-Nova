//
//  NovaLogo.swift
//  StudyNova
//
//  The Study Nova mark (an atom: three orbits around a nucleus, framed by
//  an open book) drawn in SwiftUI so it scales perfectly and can be
//  animated piece by piece in the boot animation.
//  Sprint 2 (boot animation)
//

import SwiftUI

struct NovaLogo: View {
    /// 0...1 - how much of each orbit is drawn.
    var orbitProgress: CGFloat = 1
    /// Rotation of the whole orbit group, in degrees.
    var spin: Double = 0
    /// Scale of the nucleus (pulses during the animation).
    var nucleusScale: CGFloat = 1
    /// 0...1 - opacity of the book outline.
    var bookOpacity: Double = 1

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                BookShape()
                    .stroke(Color.novaPrimary.opacity(0.35), style: StrokeStyle(lineWidth: size * 0.035, lineCap: .round, lineJoin: .round))
                    .opacity(bookOpacity)

                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        Ellipse()
                            .trim(from: 0, to: orbitProgress)
                            .stroke(
                                LinearGradient(colors: [.novaPrimary, .novaAccent], startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: size * 0.04, lineCap: .round)
                            )
                            .frame(width: size * 0.78, height: size * 0.3)
                            .rotationEffect(.degrees(Double(i) * 60))
                    }
                }
                .rotationEffect(.degrees(spin))

                Circle()
                    .fill(LinearGradient(colors: [.novaAccent, .novaPrimary], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.16, height: size * 0.16)
                    .scaleEffect(nucleusScale)
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Study Nova logo")
    }
}

/// Outline of an open book whose pages curve up at the bottom.
struct BookShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        let bottom = CGPoint(x: w * 0.5, y: h * 0.9)
        p.move(to: bottom)
        p.addQuadCurve(to: CGPoint(x: w * 0.06, y: h * 0.78), control: CGPoint(x: w * 0.25, y: h * 0.78))
        p.addLine(to: CGPoint(x: w * 0.06, y: h * 0.3))
        p.move(to: bottom)
        p.addQuadCurve(to: CGPoint(x: w * 0.94, y: h * 0.78), control: CGPoint(x: w * 0.75, y: h * 0.78))
        p.addLine(to: CGPoint(x: w * 0.94, y: h * 0.3))
        return p
    }
}

#Preview { NovaLogo().frame(width: 200) }
