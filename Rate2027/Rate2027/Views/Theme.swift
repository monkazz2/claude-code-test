import SwiftUI

/// Colours run from red (1) through grey to blue (10), which stays readable with
/// the common forms of colour blindness. Light and dark mode each have their own steps.
enum Theme {
    private static let light: [UInt32] = [0xA82A2C, 0xD64545, 0xEA7B79, 0xF2ABA7, 0xE8D3D0,
                                          0xCDD9E6, 0x9DC8F7, 0x519CED, 0x2370CD, 0x0F4A96]
    private static let dark: [UInt32] = [0xFF8C88, 0xEB6263, 0xC04A4C, 0x8F3C3E, 0x5C4242,
                                         0x3F4B5C, 0x22548F, 0x2370CD, 0x338CED, 0x8FC1F8]

    static func color(for rating: Int) -> Color {
        let index = min(max(rating, 1), 10) - 1
        return Color(uiColor: UIColor { uiColor(($0.userInterfaceStyle == .dark ? dark : light)[index]) })
    }

    /// Black or white, whichever reads better on that rating's colour.
    static func ink(for rating: Int) -> Color {
        let index = min(max(rating, 1), 10) - 1
        return Color(uiColor: UIColor { traits in
            let hex = (traits.userInterfaceStyle == .dark ? dark : light)[index]
            return luminance(hex) > 0.18 ? .black : .white
        })
    }

    static let accent = Color(uiColor: UIColor { uiColor($0.userInterfaceStyle == .dark ? 0x338CED : 0x2370CD) })
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let background = Color(uiColor: .systemGroupedBackground)
    static let empty = Color(uiColor: .tertiarySystemFill)

    private static func channels(_ hex: UInt32) -> [Double] {
        [16, 8, 0].map { Double((hex >> UInt32($0)) & 0xFF) / 255 }
    }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        let c = channels(hex)
        return UIColor(red: c[0], green: c[1], blue: c[2], alpha: 1)
    }

    private static func luminance(_ hex: UInt32) -> Double {
        let c = channels(hex).map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
    }
}

extension Double {
    var oneDecimal: String { formatted(.number.precision(.fractionLength(1))) }
    var signed: String { formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))) }
    var percent: String { formatted(.percent.precision(.fractionLength(0))) }
}

extension DayID {
    /// Friday, 1 January
    var longName: String { date.formatted(.dateTime.weekday(.wide).day().month(.wide)) }
    /// Fri, 1 Jan
    var mediumName: String { date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
    /// 1 Jan
    var shortName: String { date.formatted(.dateTime.day().month(.abbreviated)) }

    static func monthName(_ month: Int) -> String { gregorian().standaloneMonthSymbols[month - 1] }
    static func monthAbbreviation(_ month: Int) -> String { gregorian().shortStandaloneMonthSymbols[month - 1] }
    static func monthInitial(_ month: Int) -> String { gregorian().veryShortStandaloneMonthSymbols[month - 1] }

    /// Weekday numbers in the order the user's region starts the week.
    static var weekdayOrder: [Int] {
        let first = Calendar.current.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }
}

struct Card<Content: View>: View {
    var title: String?
    var subtitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                    if let subtitle { Text(subtitle).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct RatingBadge: View {
    let rating: Int
    var size: CGFloat = 36

    var body: some View {
        Text("\(rating)")
            .font(.system(size: size * 0.48, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.ink(for: rating))
            .frame(width: size, height: size)
            .background(Theme.color(for: rating), in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .accessibilityLabel("Rated \(rating) out of 10")
    }
}

/// Lays children out in rows, wrapping like words.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? result.size.width, height: result.size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(subviews, width: bounds.width).frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return (frames, CGSize(width: widest, height: y + rowHeight))
    }
}
