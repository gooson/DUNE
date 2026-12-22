import Testing
import UIKit
@testable import DUNE

@Suite("Competition medal artwork")
@MainActor
struct CompetitionMedalAssetTests {
    @Test("Every competition event has a distinct bundled artwork")
    func bundledArtwork() throws {
        let names = CompetitionEvent.allCases.map { CompetitionMedal.artworkName(for: $0) }
        #expect(Set(names).count == CompetitionEvent.allCases.count)
        for name in names {
            let image = try #require(UIImage(named: name)?.cgImage)
            #expect(image.width == 480)
            #expect(image.height == 480)
            #expect([CGImageAlphaInfo.first, .last, .premultipliedFirst, .premultipliedLast].contains(image.alphaInfo))
        }
    }
}
