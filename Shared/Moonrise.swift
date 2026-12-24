import SwiftUI

private struct BayColors {
    let sky, dusk, horizon, mist: UInt32
    let peaks, hills, islands, rocks, cliffs: UInt32
    let water, deep, ripple, moon, shadow: UInt32

    init(_ theme: CalendarTheme) {
        switch theme {
        case .light:
            (sky, dusk, horizon, mist) = (0x90cdd5, 0xdaece2, 0xfff0c3, 0xecf5e5)
            (peaks, hills, islands, rocks, cliffs) = (0xa4c7bd, 0x76b4ae, 0x388e8c, 0x15676d, 0x083f4b)
            (water, deep, ripple, moon, shadow) = (0xc3e2d9, 0x5fafb0, 0xdef8eb, 0xf4bf5d, 0xaecac7)
        case .blackGlass:
            (sky, dusk, horizon, mist) = (0x08080b, 0x36363e, 0x79777c, 0x101014)
            (peaks, hills, islands, rocks, cliffs) = (0x55555e, 0x3c3c45, 0x24242b, 0x101014, 0x050508)
            (water, deep, ripple, moon, shadow) = (0x5c5d67, 0x111116, 0xb4b4c1, 0xffedc3, 0x34343b)
        case .smokeGray:
            (sky, dusk, horizon, mist) = (0x22252a, 0x71757e, 0xc4bfb8, 0x292b30)
            (peaks, hills, islands, rocks, cliffs) = (0x80848a, 0x5b6069, 0x444853, 0x2a2e35, 0x181b20)
            (water, deep, ripple, moon, shadow) = (0x989ca6, 0x3b4049, 0xe9ebef, 0xfff2d5, 0x505560)
        case .midnight:
            (sky, dusk, horizon, mist) = (0x091630, 0x30538b, 0xb59ba6, 0x0c1933)
            (peaks, hills, islands, rocks, cliffs) = (0x63759b, 0x395784, 0x203e6b, 0x0c1e3d, 0x071530)
            (water, deep, ripple, moon, shadow) = (0x597fb3, 0x112342, 0xa7c4f0, 0xffebad, 0x233c63)
        case .indigo:
            (sky, dusk, horizon, mist) = (0x1b173e, 0x645696, 0xf1a891, 0x1c1a3a)
            (peaks, hills, islands, rocks, cliffs) = (0x8375a0, 0x564b83, 0x393360, 0x221f41, 0x100f29)
            (water, deep, ripple, moon, shadow) = (0x8979b9, 0x211f41, 0xd1c4fb, 0xffe6c4, 0x484069)
        }
    }
}

/// Original Moonrise paths in the illustration's 360 × 146 coordinate space.
private enum Bay {
    static let clouds = Path("297 80 m 354 80 l 324 77.7 l 318.8 78.8 l 309.5 77.7 l h 214 94 m 282 94 l 249 92 l 240 93 l 232 91.6 l h 157 111 m 213 111 l 191 108.9 l 177 110.1 l h")!
    static let peaks = Path("0 112 m 30 97 41 105 q 63 114 l 78 111 83 115 q 117 112 l 132 103 137 106 q 152 111 l 166 109 176 112 q 195 107 l 199 100 203 102 q 210 96 l 217 95 l 225 104 l 231 104 236 109 q 238 104 243 100 246 100 c 255 106 l 269 108 l 279 99 l 284 93 l 289 94 l 295 88 l 304 96 l 310 97 l 324 106 l 365 87 l 365 127 l 0 127 l h")!
    static let hills = Path("0 99 m 12 103 l 20 102 l 50 112 l 71 113 l 92 121 l 135 116 l 146 112 l 154 113 l 161 109 l 167 108 l 172 112 l 184 111 l 196 115 l 205 113 208 106 213 108 c 222 103 l 227 102 l 233 108 l 246 114 l 262 118 l 278 110 l 292 95 l 298 97 l 306 85 l 312 80 l 318 82 l 330 68 l 346 64 l 363 66 l 363 126 l 0 126 l h")!
    static let water = Path("0 117 m 360 117 l 360 146 l 0 146 l h")!
    static let glint = Path("243 117 m 288 117 l 265 118 l 280 119 l 248 120 l 261 119 l h 255 121 m 277 121 l 268 121.9 l 261 122.5 l h 243 124 m 267 124 l 258 124.7 l 247 124.8 l h 260 126 m 283 126 l 269 127 l h 250 129 m 268 129 l 262 130 l h 263 131 m 275 131 l 269 132 l h 253 135 m 270 135 l 266 136 l h 262 140 m 275 140 l 266 141 l h")!
    static let islands = Path("0 91 m 10 93 24 100 30 100 c 51 110 l 62 111 l 72 116 93 118 q 111 123 l 0 123 l h 166 118 m 182 113 l 187 107 l 191 108 l 194 99 l 198 98 l 204 103 l 207 102 l 211 105 l 214 115 l 225 118 l h 273 119 m 290 115 l 294 109 l 301 106 l 306 94 l 310 91 l 313 81 l 319 78 l 327 82 l 330 80 l 342 95 l 362 89 l 362 120 l h")!
    static let rocks = Path("0 95 m 11 100 19 99 q 29 107 l 42 111 l 55 119 l 73 122 l 91 126 l 0 129 l h 296 125 m 311 121 l 317 116 l 321 103 l 325 102 l 327 93 l 332 92 l 336 78 l 340 70 l 347 62 l 353 63 l 357 56 l 362 55 l 362 127 l h")!
    static let cliffs = Path("317 123 m 325 116 l 329 102 l 333 99 l 335 102 l 340 88 l 343 89 l 347 77 l 352 69 l 362 64 l 362 126 l h 0 102 m 22 110 l 29 117 l 37 116 l 54 125 l 0 127 l h")!
    static let ripples = Path("26 128 m 81 128 l 48 130 m 110 130 l 84 121 m 149 121 l 185 119 m 207 119 l 129 123 m 167 123 l 190 122 m 202 122 l 197 138 m 229 138 l 105 133 m 129 133 l 106 141 m 158 141 l 173 128 m 199 128 l 276 119 m 303 119 l 291 129 m 336 129 l 310 132 m 358 132 l 235 131.7 m 248 131.7 l 240 121.7 m 248 121.7 l")!
    static let birds = Path("298 60 m 301 59 303 62 q 304 59 308 58 q 312 51 m 315 51 316 53 q 317 50 320 50 q 319 66 m 321 65.6 322.4 67.5 q 323.4 65.5 325.8 65.5 q")!
    static let sails = Path("221 107 m 221 122 l 215 122 l 216 113 221 107 q h 222 110 m 222 122 l 229 122 l 225 116 222 110 q h")!
    static let boat = Path("211 125 m 222 127 233 125 q 229 128 l 215 128 l h 219 122 m 226 122 l 227 126 l 218 126 l h")!
    static let stars = Path("223 39 m 224 35 l 225 39 l 229 40 l 225 41 l 224 45 l 223 41 l 219 40 l h 318 34 m 319 29 l 320 34 l 324 35 l 320 36 l 319 41 l 318 36 l 314 35 l h")!
}

struct MoonriseSky: View {
    let theme: CalendarTheme
    let lunarDay: Int

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let colors = BayColors(theme)
            let area = Path(CGRect(origin: .zero, size: size))
            let center = CGPoint(x: size.width * 0.75, y: size.height * 0.48)
            let radius = min(size.width * 0.089, size.height * 0.29)
            let gold = Color(rgb: colors.moon)
            context.fill(area, with: .linearGradient(
                Gradient(colors: [Color(rgb: colors.sky), Color(rgb: colors.dusk), Color(rgb: colors.horizon)]),
                startPoint: .zero, endPoint: CGPoint(x: size.width * 0.06, y: size.height)))
            context.fill(area, with: .radialGradient(Gradient(colors: [gold.opacity(0.64), gold.opacity(0)]),
                                                      center: center, startRadius: 0, endRadius: radius * 2.45))
            drawMoon(in: &context, center: center, radius: radius, colors: colors)
            var scene = context
            scene.scaleBy(x: size.width / 360, y: size.height / 146)
            scene.fill(Bay.stars, with: .color(.white.opacity(0.9)))
            for (x, y) in [(241, 25), (170, 48), (284, 22), (204, 42), (194, 24), (330, 62), (176, 67)] {
                scene.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(.white.opacity(0.85)))
            }
            scene.fill(Bay.clouds, with: .color(.white.opacity(0.42)))
            scene.fill(Bay.peaks, with: .color(Color(rgb: colors.peaks)))
            scene.fill(Bay.hills, with: .color(Color(rgb: colors.hills)))
            scene.fill(Bay.water, with: .linearGradient(Gradient(colors: [Color(rgb: colors.water), Color(rgb: colors.deep)]),
                                                        startPoint: CGPoint(x: 0, y: 117), endPoint: CGPoint(x: 0, y: 146)))
            scene.fill(Bay.glint, with: .color(gold.opacity(0.9)))
            scene.fill(Bay.islands, with: .color(Color(rgb: colors.islands)))
            scene.fill(Bay.rocks, with: .color(Color(rgb: colors.rocks)))
            scene.fill(Bay.cliffs, with: .color(Color(rgb: colors.cliffs).opacity(0.72)))
            scene.stroke(Bay.ripples, with: .color(Color(rgb: colors.ripple).opacity(0.85)), lineWidth: 0.8)
            scene.stroke(Bay.birds, with: .color(theme.isDark ? .white : Color(rgb: 0x174950)), lineWidth: 1)
            scene.fill(Bay.sails, with: .color(Color(rgb: theme.isDark ? 0xec9959 : 0xb95128)))
            scene.fill(Bay.boat, with: .color(Color(rgb: colors.cliffs)))
            let mist = Color(rgb: colors.mist)
            context.fill(area, with: .linearGradient(Gradient(colors: [mist.opacity(0.90), mist.opacity(0.75), mist.opacity(0)]),
                                                       startPoint: .zero, endPoint: CGPoint(x: size.width * 0.68, y: 0)))
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    // A stylized phase based on the selected Vietnamese lunar day, with a full disc on the 15th.
    private func drawMoon(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, colors: BayColors) {
        let disc = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        let gold = Color(rgb: colors.moon)
        context.fill(disc, with: .color(Color(rgb: colors.shadow)))
        let brightness = max(0, 1 - CGFloat(abs(lunarDay - 15)) / 14)
        if brightness > 0 {
            var light = Path()
            light.addArc(center: .zero, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            light.addArc(center: .zero, radius: radius, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false,
                         transform: CGAffineTransform(scaleX: brightness * 2 - 1, y: 1))
            light.closeSubpath()
            let placement = CGAffineTransform(translationX: center.x, y: center.y).scaledBy(x: lunarDay > 15 ? -1 : 1, y: 1)
            context.fill(light.applying(placement), with: .color(gold))
        }
        context.stroke(disc, with: .color(gold), lineWidth: min(1.3, radius / 12))
        let halo = Path(ellipseIn: disc.boundingRect.insetBy(dx: -radius * 0.18, dy: -radius * 0.18))
        context.stroke(halo, with: .color(gold.opacity(0.42)), lineWidth: 0.7)
    }
}

struct MoonriseHeader: View {
    let date: Date
    let lunar: LunarDay
    var showLunar = true
    var topInset: CGFloat = 0
    @Environment(\.calendarPalette) private var colors

    var body: some View {
        GeometryReader { area in
            VStack(alignment: .leading, spacing: 5) {
                Text(date, format: .dateTime.weekday(.wide).day())
                    .font(.system(size: 26, weight: .bold)).tracking(-0.7)
                if showLunar {
                    Label("Lunar \(lunar.short)", systemImage: "moon.stars")
                        .font(.system(size: 14, weight: .semibold))
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(colors.dark ? .white : Color(rgb: 0x173f3e))
            .accessibilityElement(children: .combine)
            .frame(width: area.size.width * 0.55, height: area.size.height, alignment: .leading)
            .padding(.leading, 18)
            .offset(y: -5)
        }
        .padding(.top, topInset)
        .background {
            if colors.highContrast { colors.surface }
            else { MoonriseSky(theme: colors.theme, lunarDay: lunar.day) }
        }
    }
}
