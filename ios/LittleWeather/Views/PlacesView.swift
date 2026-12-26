import SwiftUI

struct PlacesView: View {
    var isShown: Bool
    var onChoose: () -> Void
    @Environment(WeatherStore.self) private var store
    @State private var adding = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            List {
                if store.caveat(for: store.places) != nil {
                    Notice(places: store.places).frame(maxWidth: .infinity).listRowSeparator(.hidden).listRowBackground(Color.clear)
                }
                ForEach(store.places) { place in
                    Button { store.currentID = place.id; onChoose() } label: { PlaceCard(place: place) }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 4, trailing: 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .swipeActions {
                            // not marked as destructive: iOS 18 then shows the wrong places in the rows that are left
                            if store.places.count > 1 { Button("Remove", systemImage: "trash") { withAnimation { store.remove(place) } }.tint(.red) }
                        }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.945, green: 0.94, blue: 0.918))
            .refreshable { await store.refresh() }
            .navigationTitle("Places")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    // as wide as the plus beside it, since two narrow letters are hard to hit
                    Button { store.fahrenheit.toggle() } label: { Text(store.fahrenheit ? "°F" : "°C").frame(minWidth: 36, minHeight: 36).contentShape(.rect) }
                        .accessibilityLabel("Switch to \(store.fahrenheit ? "Celsius" : "Fahrenheit")")
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Add a place", systemImage: "plus") { adding = true } }
            }
        }
        // always a light screen, status bar included, whatever the phone is set to
        .preferredColorScheme(isShown ? .light : nil)
        .sheet(isPresented: $adding) {
            AddPlaceView { store.add($0); adding = false; onChoose() }
        }
    }
}

struct PlaceCard: View {
    var place: Place
    @Environment(WeatherStore.self) private var store
    @State private var picture: UIImage?

    /// Grows with the text, so that two lines and the temperature always fit.
    @ScaledMetric(relativeTo: .subheadline) private var height = 128.0
    private static let size = CGSize(width: 186, height: 168)

    var body: some View {
        TimelineView(.everyMinute) { _ in card }
    }

    @ViewBuilder private var card: some View {
        let moment = store.forecasts[place.id].map { f in
            let now = f.localNow(), c = f.conditions(day: now.day, hour: now.hour)
            return (state: SceneState(place, f, day: now.day, hour: now.hour), hour: c.value, fact: f.outlook(from: c.index).fact)
        }
        let colours = moment.map { Self.colours($0.state, $0.hour) } ?? (RGB(79, 95, 122), RGB(147, 163, 186))
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 30)
                .fill(LinearGradient(stops: [.init(color: colours.0.color, location: 0.35), .init(color: colours.1.color, location: 1)], startPoint: .leading, endPoint: .trailing))
                .frame(height: height).padding(.bottom, 14)
            HStack {
                Spacer()
                if let picture { Image(uiImage: picture).resizable().frame(width: Self.size.width, height: Self.size.height).transition(.opacity) }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.title3.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.75)
                Text(moment?.fact ?? "Loading…").font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Text(moment.map { "\(store.degrees($0.hour.temp))°" } ?? " ").font(.system(size: 36, weight: .heavy)).tracking(-1.5)
            }
            .padding(.vertical, 14).padding(.leading, 20)
            .frame(maxWidth: 190, maxHeight: height, alignment: .leading).padding(.bottom, 14)
        }
        .frame(height: height + 40)
        .foregroundStyle(.white)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .task(id: Key(scenery: place.scenery, state: moment?.state)) {
            guard let state = moment?.state else { return }
            let new = await Snapshots.shared.picture(place.scenery, state, size: CGSize(width: Self.size.width * 3, height: Self.size.height * 3))
            if let new { withAnimation { picture = new } }
        }
    }

    /// Two places can share a name, such as Paris in France and in Texas.
    private var title: String {
        let shared = store.places.contains { $0.id != place.id && $0.name == place.name }
        return shared && !place.region.isEmpty ? "\(place.name), \(place.region)" : place.name
    }

    private struct Key: Equatable { var scenery: Scenery; var state: SceneState? }

    private static func colours(_ s: SceneState, _ h: Hour) -> (RGB, RGB) {
        if s.snow > 0 || (s.cover > 0.4 && s.alt > -4) { return (RGB(63, 111, 192), RGB(143, 182, 234)) }
        if s.alt < -4 { return (RGB(43, 41, 102), RGB(107, 63, 156)) }
        if s.rain > 0 || s.fog > 0 { return (RGB(59, 87, 121), RGB(125, 155, 187)) }
        if h.wind > 38 { return (RGB(15, 111, 132), RGB(77, 182, 187)) }
        if h.temp > 24 { return (RGB(189, 74, 24), RGB(240, 162, 74)) }
        return h.cloud > 0.7 ? (RGB(79, 95, 122), RGB(147, 163, 186)) : (RGB(31, 98, 192), RGB(111, 179, 242))
    }
}

struct AddPlaceView: View {
    var onAdd: (Place) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var results: [Place] = []
    @State private var message: String?
    @State private var locating: Task<Void, Never>?
    @State private var finder = LocationFinder()

    var body: some View {
        NavigationStack {
            List {
                Button {
                    message = nil
                    locating = Task {
                        do {
                            let place = try await finder.find()
                            try Task.checkCancellation()
                            onAdd(place)
                        } catch where Task.isCancelled {
                        } catch { message = "Your location isn’t available. Check Location in Settings, or search for your city." }
                        locating = nil
                    }
                } label: { Label(locating != nil ? "Finding you…" : "Use my location", systemImage: "location.fill") }
                    .disabled(locating != nil)
                if let message { Text(message).foregroundStyle(.secondary) }
                ForEach(results) { p in
                    Button { onAdd(p) } label: {
                        Label { VStack(alignment: .leading) { Text(p.name).font(.headline); if !p.region.isEmpty { Text(p.region).font(.subheadline).foregroundStyle(.secondary) } } }
                            icon: { Image(systemName: p.scenery.symbol) }
                    }
                    .foregroundStyle(.primary)
                }
            }
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search for a city")
            .onDisappear { locating?.cancel() } // or it would still be added after Cancel
            .navigationTitle("Add a place").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task(id: text) {
                let query = text.trimmingCharacters(in: .whitespaces)
                message = nil
                guard query.count > 1 else { results = []; return }
                do {
                    try await Task.sleep(for: .milliseconds(300))
                    let found = try await OpenMeteo.search(query)
                    try Task.checkCancellation()
                    results = found
                    if found.isEmpty { message = "Nothing found for “\(query)”. Check the spelling." }
                } catch where Task.isCancelled {
                } catch { results = []; message = "Search can’t reach the place directory. Check your connection and try again." }
            }
        }
    }
}
