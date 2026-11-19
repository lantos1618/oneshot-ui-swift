import Foundation

/// Country outlines and land samples from OneShot UI's shared data.
public enum UIGeographyData {
    public static let world: UIWorldMap.WorldData = {
        struct Raw: Decodable {
            let w, h: Double
            let countries: [[String]]
        }
        let raw = try! JSONDecoder().decode(Raw.self, from: Data(OneShotSharedData.world.utf8))
        return .init(
            width: raw.w, height: raw.h, countries: raw.countries.map { .init(id: $0[0], name: $0[1], path: $0[2]) })
    }()
    public static let land: [Double] = try! JSONDecoder().decode([Double].self, from: Data(OneShotSharedData.land.utf8))
}
