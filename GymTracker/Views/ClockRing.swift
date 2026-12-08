import SwiftUI

struct ClockRing: View {
    var progress: Double
    var color: Color
    var label: String
    var seconds: Int
    var detail: String

    private let lineWidth: CGFloat = 12

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.07), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.45), radius: 14)

            VStack(spacing: 10) {
                Text(label.uppercased())
                    .font(.system(.footnote, design: .rounded, weight: .semibold))
                    .tracking(2.5)
                    .foregroundStyle(color)

                Text(Format.clock(seconds))
                    .font(.system(size: 84, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.snappy(duration: 0.25), value: seconds)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)

                Text(detail)
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 36)
        }
        .animation(.easeInOut(duration: 0.4), value: color)
    }
}
