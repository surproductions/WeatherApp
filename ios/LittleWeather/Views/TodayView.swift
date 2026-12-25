import SwiftUI

struct TodayView: View {
    /// Whether its tab is selected, and whether it should also be moving.
    var isShown: Bool
    var isActive: Bool
    @Environment(WeatherStore.self) private var store
    @Environment(\.dynamicTypeSize) private var textSize

    /// The hour being looked at; nil follows the clock.
    @State private var picked: Double?
    @State private var playing = false
    @State private var header = 0.0
    @State private var footer = 0.0
    @State private var width = 0.0

    var body: some View {
        let place = store.current
        Group {
            if let f = store.forecasts[place.id] {
                TimelineView(.everyMinute) { _ in content(place, f) }
            } else {
                ProgressView("Looking out of the window…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: store.currentID) { playing = false; picked = nil }
        .onChange(of: isActive) { playing = false }
        // a folding iPhone was seen playing on after the app was left
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in playing = false }
        .task(id: playing) { if playing { await play() } }
    }

    @ViewBuilder private func content(_ place: Place, _ f: Forecast) -> some View {
        let now = f.localNow(), hour = picked ?? now.hour
        let (index, c) = f.conditions(day: now.day, hour: hour)
        let state = SceneState(place, f, day: now.day, hour: hour), sky = SkyColours(state), words = f.outlook(from: index)
        // at most half the width, so that −129° leaves room for the name on a small phone
        let degrees = "\(store.degrees(c.temp))°", large = largestSize(72, tracking: -4, for: [degrees], within: width / 2, atLeast: 0.5)

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        PlaceName(name: place.name)
                        if !textSize.isAccessibilitySize { outlook(words) }
                    }
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(degrees).font(.system(size: large, weight: .heavy)).tracking(-large / 18).monospacedDigit().lineLimit(1).fixedSize()
                            .contentTransition(.numericText(value: c.temp)).animation(.snappy, value: degrees)
                            .padding(.vertical, -10).accessibilityLabel("\(store.degrees(c.temp)) degrees")
                        sceneryMenu(place)
                    }
                }
                // large text needs the whole width
                if textSize.isAccessibilitySize { outlook(words) }
                Notice(places: [place])
            }
            .foregroundStyle(sky.topInk)
            .onGeometryChange(for: Double.self) { $0.frame(in: .global).maxY } action: { header = $0 }
            .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }

            Spacer(minLength: 0).allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 4) {
                Text("Feels \(store.degrees(c.feels))° · Wind \(store.speed(c.wind)) · \(c.wetness)")
                    .font(.footnote.weight(.medium))
                HStack {
                    Button { playing = false; withAnimation { picked = nil } } label: {
                        HStack(spacing: 8) {
                            Text(Clock.time(hour)).font(.system(size: 28, weight: .heavy)).tracking(-0.8).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                            if picked != nil { Image(systemName: "arrow.counterclockwise").font(.footnote.bold()).opacity(0.7) }
                        }
                    }
                    .accessibilityHint("Goes back to now")
                    Spacer()
                    Button { playing.toggle() } label: {
                        Label(playing ? "Pause" : "Play day", systemImage: playing ? "pause.fill" : "play.fill")
                            .font(.subheadline.bold()).lineLimit(1).fixedSize().padding(.horizontal, 18).padding(.vertical, 8).frame(minHeight: 44)
                            .background(.white, in: .capsule).foregroundStyle(SkyColours.ink)
                    }
                }
                DayCurve(place: place, forecast: f, day: now.day, hour: Binding(get: { hour }, set: { playing = false; picked = $0 }))
                    .frame(height: 104)
            }
            .foregroundStyle(sky.bottomInk)
            .onGeometryChange(for: Double.self) { $0.size.height } action: { footer = $0 }
        }
        .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 12)
        .background {
            GeometryReader { g in
                Backdrop(scenery: place.scenery, state: state, sky: sky, top: max(0, header - 24),
                         bottom: footer + 12 + g.safeAreaInsets.bottom, isActive: isActive)
            }
            .accessibilityElement().accessibilityLabel("\(place.name) at \(Clock.time(hour)): \(Sky.describe(c.code, night: state.alt < -0.8))")
        }
        .toolbarColorScheme(sky.bottomInk == .white ? .dark : .light, for: .tabBar)
        .preferredColorScheme(isShown ? (sky.whiteTop ? .dark : .light) : nil)
        .sensoryFeedback(.selection, trigger: picked == nil || playing ? 0 : Int(hour))
    }

    private func outlook(_ words: (fact: String, tip: String)) -> some View {
        Text("\(words.fact). \(words.tip)").font(.callout.weight(.medium)).fixedSize(horizontal: false, vertical: true)
    }

    private func sceneryMenu(_ place: Place) -> some View {
        Menu {
            Picker("Scenery", selection: Binding(get: { place.scenery }, set: { store.setScenery($0, for: place) })) {
                ForEach(Scenery.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
        } label: {
            Image(systemName: place.scenery.symbol).font(.body.weight(.semibold)).opacity(0.75).frame(width: 44, height: 44)
        }
        .accessibilityLabel("Scenery")
    }

    /// One full lap of the clock, ending where it began.
    private func play() async {
        guard let f = store.forecasts[store.current.id] else { playing = false; return }
        let followsClock = picked == nil, start = picked ?? f.localNow().hour, began = ContinuousClock.now, length = 16.0
        while !Task.isCancelled {
            // a tap can arrive just after the app was told that it's being left
            guard UIApplication.shared.applicationState == .active else { playing = false; return }
            let gone = (ContinuousClock.now - began) / .seconds(1)
            picked = (start + min(1, gone / length) * 24).truncatingRemainder(dividingBy: 24)
            if gone >= length {
                if followsClock { picked = nil }
                playing = false
                return
            }
            try? await Task.sleep(for: .milliseconds(16))
        }
    }
}

/// The size at which the widest of some words just fits. SwiftUI would sooner break a word than shrink it.
@MainActor private func largestSize(_ full: Double, tracking: Double, for words: [String], within room: Double, atLeast least: Double) -> Double {
    guard room > 0 else { return full }
    let style: [NSAttributedString.Key: Any] = [.font: UIFont.monospacedDigitSystemFont(ofSize: full, weight: .heavy), .kern: tracking]
    let widths = words.map { Double(($0 as NSString).size(withAttributes: style).width) }
    return full * clamp(room / max(1, widths.max() ?? 1), least, 1)
}

/// A name in large type, at a size at which every word fits.
struct PlaceName: View {
    var name: String
    @State private var room = 0.0

    var body: some View {
        let words = name.split(separator: " ").map(String.init)
        let size = largestSize(34, tracking: -1, for: words, within: room, atLeast: 0.5)
        Text(name).font(.system(size: size, weight: .heavy)).tracking(-1).lineLimit(2).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: Double.self) { $0.size.width } action: { room = $0 }
    }
}

/// The sun's height through the day, with rain and snow as drops along the bottom. Drag to pick an hour.
struct DayCurve: View {
    var place: Place
    var forecast: Forecast
    var day: Int
    @Binding var hour: Double

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height - 20, mid = h * 0.5
            let heights = (0...96).map { SceneState.sun(place, offset: forecast.offset, date: forecast.days[day].date, hour: Double($0) / 4).alt }
            let span = max(1, heights.map(abs).max() ?? 1)
            let y = { (a: Double) in mid - a / span * h * 0.36 }
            let curve = Path { p in
                for (i, a) in heights.enumerated() {
                    let at = CGPoint(x: Double(i) / 96 * w, y: y(a))
                    if i == 0 { p.move(to: at) } else { p.addLine(to: at) }
                }
            }
            let sun = SceneState.sun(place, offset: forecast.offset, date: forecast.days[day].date, hour: hour).alt
            ZStack(alignment: .topLeading) {
                Path { $0.move(to: CGPoint(x: 0, y: mid)); $0.addLine(to: CGPoint(x: w, y: mid)) }.stroke(lineWidth: 1).opacity(0.3)
                curve.stroke(style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)).opacity(0.4)
                curve.trim(from: 0, to: 1).stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .mask(alignment: .leading) { Rectangle().padding(.vertical, -10).frame(width: max(0, hour / 24 * w)) }
                drops(w, h)
                ForEach([6, 12, 18], id: \.self) { t in
                    Text(t == 12 ? "Noon" : Clock.hour(t)).font(.caption.weight(.medium)).position(x: Double(t) / 24 * w, y: h + 12)
                }
                Circle().fill(sun > -0.8 ? Color(red: 1, green: 0.78, blue: 0.16) : Color(red: 0.91, green: 0.93, blue: 1))
                    .overlay(Circle().stroke(.white, lineWidth: 2.5)).frame(width: 21, height: 21)
                    .background(Circle().fill(.white.opacity(0.45)).frame(width: 36, height: 36))
                    .position(x: hour / 24 * w, y: y(sun))
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let part = Double(drag.location.x / w) // on its own line, or Xcode 26.3 finds the sum ambiguous
                hour = clamp(part * 24, 0, 23.95)
            })
        }
        .accessibilityElement()
        .accessibilityLabel("Time of day")
        .accessibilityValue(Clock.time(hour))
        .accessibilityAdjustableAction { hour = clamp(hour + ($0 == .increment ? 1 : -1), 0, 23.95) }
    }

    private func drops(_ w: Double, _ h: Double) -> some View {
        Canvas { ctx, _ in
            for (i, x) in forecast.hours.dropFirst(day * 24).prefix(24).enumerated() where Sky.kind(x.code) != nil {
                for j in 0..<min(3, max(1, Int((x.precip / 1.2).rounded(.up)))) {
                    ctx.fill(Path(ellipseIn: CGRect(x: (Double(i) + 0.5) / 24 * w - 2.4, y: h - 5 - Double(j) * 7, width: 4.8, height: 4.8)), with: .foreground)
                }
            }
        }
        .frame(width: w, height: h).opacity(0.75)
    }
}
