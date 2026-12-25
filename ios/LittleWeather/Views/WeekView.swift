import SwiftUI

struct WeekView: View {
    var isShown: Bool
    var isActive: Bool
    @Environment(WeatherStore.self) private var store
    /// The date being looked at; nil is today. Not a position, since the first day moves on at midnight.
    @State private var picked: String?
    @State private var header = 0.0
    @State private var card = 0.0
    /// Room for the two temperatures in a column.
    @ScaledMetric(relativeTo: .footnote) private var figures = 46.0

    var body: some View {
        let place = store.current
        Group {
            if let f = store.forecasts[place.id] { content(place, f, f.days.firstIndex { $0.date == picked } ?? 0) }
            else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .onChange(of: store.currentID) { picked = nil }
    }

    @ViewBuilder private func content(_ place: Place, _ f: Forecast, _ day: Int) -> some View {
        let d = f.days[day], state = SceneState(place, f, summaryOf: day), sky = SkyColours(state)
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text(Clock.weekday(d.date, .wide)).font(.system(size: 34, weight: .heavy)).tracking(-1)
                Text("\(Sky.describe(d.code)), \(store.degrees(d.max)) degrees").font(.callout.weight(.medium))
                Notice(places: [place])
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(sky.topInk)
            .onGeometryChange(for: Double.self) { $0.frame(in: .global).maxY } action: { header = $0 }
            Spacer(minLength: 0).allowsHitTesting(false)
            weekCard(place, f, day)
                .onGeometryChange(for: Double.self) { $0.size.height } action: { card = $0 }
        }
        .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 12)
        .background {
            GeometryReader { g in
                Backdrop(scenery: place.scenery, state: state, sky: sky, top: header, bottom: card + 12 + g.safeAreaInsets.bottom, isActive: isActive)
            }
            .accessibilityElement().accessibilityLabel("\(place.name): \(Sky.describe(d.code))")
        }
        .preferredColorScheme(isShown ? (sky.whiteTop ? .dark : .light) : nil)
        .sensoryFeedback(.selection, trigger: day)
    }

    private func weekCard(_ place: Place, _ f: Forecast, _ day: Int) -> some View {
        let total = store.total(f.days[day], in: f)
        let hi = f.days.map(\.max).max() ?? 0, lo = f.days.map(\.min).min() ?? 0
        return VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(total.name) in \(place.name)").font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                Spacer()
                Text(total.amount).font(.title2.weight(.heavy)).lineLimit(1).fixedSize().contentTransition(.numericText())
            }
            .padding(.horizontal, 8)
            HStack(spacing: 2) {
                ForEach(f.days.indices, id: \.self) { i in
                    Button { withAnimation(.snappy) { picked = f.days[i].date } } label: { column(f.days[i], i == day, hi, lo) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(Clock.weekday(f.days[i].date, .wide)): \(Sky.describe(f.days[i].code)), high \(store.degrees(f.days[i].max)), low \(store.degrees(f.days[i].min))")
                        .accessibilityAddTraits(i == day ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 12).padding(.top, 18).padding(.bottom, 12)
        .foregroundStyle(SkyColours.ink)
        .background(.white, in: .rect(cornerRadius: 30))
    }

    private func column(_ d: Day, _ on: Bool, _ hi: Double, _ lo: Double) -> some View {
        let track = 74.0, span = max(1, hi - lo), top = (hi - d.max) / span * track, length = max(10, (d.max - d.min) / span * track)
        return VStack(spacing: 5) {
            Text(Clock.weekday(d.date, .narrow)).font(.footnote.bold())
            VStack(spacing: 5) {
                Text(store.degrees(d.max))
                Capsule().fill(LinearGradient(colors: [Self.heat(d.max), Self.heat(d.min)], startPoint: .top, endPoint: .bottom)).frame(width: 10, height: length)
                Text(store.degrees(d.min))
            }
            .font(.footnote.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            .padding(.top, top)
            .frame(height: track + figures, alignment: .top)
        }
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity)
        .foregroundStyle(on ? Color.white : Color(red: 0.38, green: 0.4, blue: 0.47))
        .background(on ? SkyColours.ink : .clear, in: .rect(cornerRadius: 24))
        .contentShape(.rect)
    }

    private static func heat(_ celsius: Double) -> Color { RGB(77, 127, 232).mix(RGB(246, 168, 60), clamp((celsius + 4) / 26)).color }
}
