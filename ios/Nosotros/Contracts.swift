import Foundation

// Pure contracts shared by the native client and host tests. Mirrors Android, never invents positions.
enum NativeContract {
    static let emails: Set<String> = ["jancktoni@gmail.com", "kelinherrera130323@gmail.com"]
    static let protocolName = "walkie-amrnb-v1"
    static func allowed(_ email: String?) -> Bool { emails.contains(email?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "") }
    static func feature(_ key: String, flags: [String: String], admin: Bool) -> Bool {
        let defaults: [String: String] = ["walkie":"off", "voiceNotes":"off", "walkieRelay":"off", "findPhone":"off", "mapTogether":"admin", "sharedTrips":"admin", "photoFavorites":"admin", "batteryAlerts":"admin", "appPresence":"off", "sleepStatus":"off", "mapGlobe":"off", "mapPlaces":"off"]
        let value = flags[key] ?? defaults[key] ?? "all"
        return value == "all" || (value == "admin" && admin)
    }
    static func placeName(address: String, city: String, fallback: String) -> String {
        let joined = [address,city].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: ", ")
        return joined.isEmpty ? fallback : joined
    }
    static func validFix(lat: Double, lng: Double, accuracy: Double, at: Date, now: Date = Date()) -> Bool {
        lat.isFinite && lng.isFinite && abs(lat) <= 90 && abs(lng) <= 180 && accuracy.isFinite && accuracy > 0 && accuracy <= 150 && now.timeIntervalSince(at) >= -2 && now.timeIntervalSince(at) <= 30
    }
    static func packet(stream: UInt32, sequence: UInt32, frames: [Data]) -> Data? {
        guard (1...6).contains(frames.count), frames.allSatisfy({ (1...64).contains($0.count) }), sequence <= Int32.max else { return nil }
        var output = Data()
        for n in [stream,sequence] { output.append(contentsOf: [UInt8(truncatingIfNeeded:n >> 24), UInt8(truncatingIfNeeded:n >> 16),UInt8(truncatingIfNeeded:n >> 8),UInt8(truncatingIfNeeded:n)]) }
        output.append(UInt8(frames.count))
        for frame in frames { output.append(UInt8(frame.count)); output.append(frame) }
        return output
    }
    static func frames(_ input: Data) -> (UInt32,UInt32,[Data])? {
        let b = Array(input)
        guard (11...399).contains(b.count), (1...6).contains(Int(b[8])) else { return nil }
        func int(_ i: Int) -> UInt32 { b[i..<i+4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) } }
        guard int(4) <= Int32.max else { return nil }
        var offset = 9, result = [Data]()
        for _ in 0..<b[8] {
            guard offset < b.count else { return nil }; let size = Int(b[offset]); offset += 1
            guard (1...64).contains(size), offset + size <= b.count else { return nil }
            result.append(Data(b[offset..<offset+size])); offset += size
        }
        return offset == b.count ? (int(0),int(4),result) : nil
    }
    static func bundle(_ packets: [Data]) -> Data? {
        guard (1...10).contains(packets.count), packets.allSatisfy({frames($0) != nil}) else {return nil}
        var output = Data()
        for p in packets { output.append(UInt8(p.count >> 8)); output.append(UInt8(p.count & 255)); output.append(p) }
        return output.count <= 4096 ? output : nil
    }
    static func unbundle(_ input: Data) -> [Data]? {
        let b = Array(input); guard (13...4096).contains(b.count) else {return nil}
        var offset = 0, result = [Data]()
        while offset < b.count {
            guard result.count < 10, offset+2 <= b.count else {return nil}
            let size = Int(b[offset]) << 8 | Int(b[offset+1]); offset += 2
            guard (11...399).contains(size), offset+size <= b.count else {return nil}
            let p = Data(b[offset..<offset+size]); guard frames(p) != nil else {return nil}
            result.append(p); offset += size
        }
        return result
    }
}
