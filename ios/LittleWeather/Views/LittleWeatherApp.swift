import SwiftUI

@main
struct LittleWeatherApp: App {
    @State private var store = WeatherStore()

    init() { Trace.start() }

    var body: some Scene {
        WindowGroup { RootView().environment(store) }
    }
}

struct RootView: View {
    enum Tab: String { case today, week, places }

    @Environment(WeatherStore.self) private var store
    @Environment(\.scenePhase) private var phase
    @State private var tab = UserDefaults.standard.string(forKey: "demoTab").flatMap(Tab.init) ?? .today

    var body: some View {
        TabView(selection: $tab) {
            TodayView(isShown: tab == .today, isActive: tab == .today && phase == .active)
                // these two fit on one screen without scrolling, so text can only grow so far
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .tabItem { Label("Today", systemImage: "sun.max.fill") }.tag(Tab.today)
            WeekView(isShown: tab == .week, isActive: tab == .week && phase == .active)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .tabItem { Label("Week", systemImage: "calendar") }.tag(Tab.week)
            PlacesView(isShown: tab == .places) { tab = .today }
                .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                .tabItem { Label("Places", systemImage: "square.stack.fill") }.tag(Tab.places)
        }
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await store.refreshIfStale()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }
}

/// Says when the numbers on screen aren't real, and offers another try.
struct SampleNotice: View {
    /// The place on screen; without one, any place counts.
    var place: Place?
    @Environment(WeatherStore.self) private var store
    @State private var trying = false

    var body: some View {
        if place.map({ store.forecasts[$0.id]?.isSample == true }) ?? store.showsSample {
            Button {
                trying = true
                Task { await store.refresh(); trying = false }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "wifi.exclamationmark")
                    Text(trying ? "Trying again…" : "Sample forecast · Retry").lineLimit(1).minimumScaleFactor(0.6)
                }
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Color(red: 1, green: 0.95, blue: 0.81), in: .capsule)
                .foregroundStyle(SkyColours.ink)
            }
            .disabled(trying)
        }
    }
}

/// The sky, the island's soft shadow and the diorama itself, filling the screen behind the text.
struct Backdrop: View {
    var scenery: Scenery
    var state: SceneState
    var sky: SkyColours
    var top: Double
    var bottom: Double
    var isActive: Bool

    var body: some View {
        GeometryReader { g in
            let free = max(80, g.size.height - top - bottom), width = min(g.size.width, free * 1.09)
            ZStack {
                LinearGradient(colors: [sky.top.color, sky.bottom.color], startPoint: .top, endPoint: .bottom)
                Ellipse().fill(SkyColours.ink.opacity(0.3)).frame(width: width * 0.62, height: 32).blur(radius: 14)
                    .position(x: g.size.width / 2, y: top + free / 2 + width * 0.47)
                DioramaView(scenery: scenery, state: state, top: top, bottom: bottom, isActive: isActive)
            }
        }
        .ignoresSafeArea()
    }
}
