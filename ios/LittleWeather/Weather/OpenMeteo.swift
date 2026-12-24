import Foundation

/// Live forecasts and place search from open-meteo.com. No key needed.
enum OpenMeteo {
    enum Failure: Error { case status(Int), malformed }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 12
        return URLSession(configuration: c)
    }()

    private static func get<T: Decodable>(_ host: String, _ path: String, _ query: [String: String]) async throws -> T {
        var url = URLComponents()
        url.scheme = "https"; url.host = host; url.path = path
        url.queryItems = query.map(URLQueryItem.init)
        guard let address = url.url else { throw Failure.malformed }
        let (data, response) = try await session.data(from: address)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Failure.status(status) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    // MARK: Forecast

    struct Response: Decodable {
        struct Hourly: Decodable {
            var time: [String]
            var temperature_2m, apparent_temperature, precipitation_probability, precipitation, snowfall, snow_depth, weather_code, cloud_cover, wind_speed_10m: [Double?]
        }
        struct Daily: Decodable {
            var time: [String]
            var weather_code, temperature_2m_max, temperature_2m_min, precipitation_sum, snowfall_sum: [Double?]
        }
        var utc_offset_seconds: Double
        var hourly: Hourly
        var daily: Daily

        func forecast() throws -> Forecast {
            let h = hourly, d = daily
            guard !h.time.isEmpty, !d.time.isEmpty else { throw Failure.malformed }
            func at(_ list: [Double?], _ i: Int) -> Double { i < list.count ? list[i] ?? 0 : 0 }
            return Forecast(
                isSample: false,
                offset: utc_offset_seconds / 3600,
                hours: h.time.indices.map { i in
                    let temp = at(h.temperature_2m, i)
                    return Hour(clock: Int(h.time[i].dropFirst(11).prefix(2)) ?? i % 24, temp: temp,
                                feels: i < h.apparent_temperature.count ? h.apparent_temperature[i] ?? temp : temp,
                                prob: at(h.precipitation_probability, i), precip: at(h.precipitation, i), snow: at(h.snowfall, i),
                                depth: at(h.snow_depth, i) * 100, code: Int(at(h.weather_code, i)), cloud: at(h.cloud_cover, i) / 100, wind: at(h.wind_speed_10m, i))
                },
                days: d.time.indices.map { i in
                    Day(date: d.time[i], code: Int(at(d.weather_code, i)), max: at(d.temperature_2m_max, i), min: at(d.temperature_2m_min, i),
                        precip: at(d.precipitation_sum, i), snow: at(d.snowfall_sum, i))
                })
        }
    }

    static func forecast(for place: Place) async throws -> Forecast {
        let r: Response = try await get("api.open-meteo.com", "/v1/forecast", [
            "latitude": "\(place.lat)", "longitude": "\(place.lon)", "timezone": "auto", "forecast_days": "7",
            "hourly": "temperature_2m,apparent_temperature,precipitation_probability,precipitation,snowfall,snow_depth,weather_code,cloud_cover,wind_speed_10m",
            "daily": "weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum,snowfall_sum",
        ])
        return try r.forecast()
    }

    // MARK: Search

    struct Match: Decodable {
        var id: Int
        var name: String
        var latitude, longitude: Double
        var elevation, population: Double?
        var country_code, country, admin1: String?

        /// The scenery that suits a place best. People can change it afterwards.
        var scenery: Scenery {
            let people = population ?? 0, height = elevation ?? 0
            if people >= 400_000 { return .city }
            let dry: Set = ["SA", "AE", "QA", "KW", "OM", "YE", "EG", "LY", "DZ", "NE", "TD", "ML", "MR", "SD", "NA", "BW", "JO", "IQ", "TM"]
            let dryStates: Set = ["Arizona", "Nevada", "New Mexico", "Utah", "Northern Territory"]
            if dry.contains(country_code ?? "") || dryStates.contains(admin1 ?? "") { return .desert }
            if height > 0, height <= 25 { return .coast }
            return height >= 400 || people < 60_000 ? .alpine : .city
        }
        var place: Place {
            Place(id: "\(id)", name: name, region: [admin1, country].compactMap { $0 }.filter { $0 != name }.joined(separator: ", "),
                  lat: latitude, lon: longitude, scenery: scenery)
        }
    }

    static func search(_ text: String) async throws -> [Place] {
        struct Results: Decodable { var results: [Match]? }
        let r: Results = try await get("geocoding-api.open-meteo.com", "/v1/search", ["name": text, "count": "8", "language": "en"])
        return (r.results ?? []).map(\.place)
    }
}
