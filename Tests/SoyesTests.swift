import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
enum SoyesTests {
    static func main() {
        let topology = """
        <ZoneGroupState><ZoneGroups>\
        <ZoneGroup Coordinator="RINCON_COORD01" ID="RINCON_COORD01:1">\
        <ZoneGroupMember UUID="RINCON_COORD01" Location="http://192.168.1.10:1400/xml/device_description.xml" ZoneName="Living Room"/>\
        <ZoneGroupMember UUID="RINCON_FOLLOWER" Location="http://192.168.1.11:1400/xml/device_description.xml" ZoneName="Kitchen"/>\
        <ZoneGroupMember UUID="RINCON_SUB" Location="http://192.168.1.12:1400/xml/device_description.xml" ZoneName="Living Room" Invisible="1"/>\
        </ZoneGroup>\
        <ZoneGroup Coordinator="RINCON_OFFICE" ID="RINCON_OFFICE:2">\
        <ZoneGroupMember UUID="RINCON_OFFICE" Location="http://192.168.1.13:1400/xml/device_description.xml" ZoneName="Office"/>\
        </ZoneGroup>\
        </ZoneGroups></ZoneGroupState>
        """

        // coordinatorHost resolves a grouped follower to its coordinator IP, and nil for a coordinator.
        check(
            SonosSpeaker.coordinatorHost(udn: "RINCON_FOLLOWER", inZoneGroupState: topology) == "192.168.1.10",
            "follower should resolve to coordinator host"
        )
        check(
            SonosSpeaker.coordinatorHost(udn: "RINCON_COORD01", inZoneGroupState: topology) == nil,
            "coordinator should return nil (keep own host)"
        )
        check(
            SonosSpeaker.coordinatorHost(udn: "RINCON_UNKNOWN", inZoneGroupState: topology) == nil,
            "unknown UDN should return nil"
        )

        // parseRooms excludes invisible bonded speakers and sorts visible rooms by name.
        let rooms = SonosSpeaker.parseRooms(fromZoneGroupState: topology)
        check(
            rooms.map(\.name) == ["Kitchen", "Living Room", "Office"],
            "expected sorted visible rooms, got \(rooms.map(\.name))"
        )
        check(
            rooms.map(\.host) == ["192.168.1.11", "192.168.1.10", "192.168.1.13"],
            "expected matching hosts, got \(rooms.map(\.host))"
        )

        // NowPlaying listing round-trip and double-escaped DIDL decoding.
        let info = NowPlaying(appName: "Spotify", computerName: "Mac", title: "Rock & Roll", artist: "A & B", album: "Hits")
        let parsed = NowPlaying.parseListing(info.listing)
        check(parsed == info, "listing round-trip failed")

        let escapedDIDL = info.didl(stream: "http://192.168.1.5:8080/stream.wav")
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        let decoded = NowPlaying.decode(escapedDIDL)
        check(decoded?.title == "Rock & Roll", "expected unescaped title, got \(decoded?.title ?? "nil")")
        check(decoded?.album == "Hits", "expected album Hits, got \(decoded?.album ?? "nil")")

        print("All SoyesTests passed.")
    }
}
