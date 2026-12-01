import Foundation
import Testing
@testable import DUNE

@Suite("WidgetLinkDestination")
struct WidgetLinkDestinationTests {
    @Test("Every widget route round trips through its URL")
    func roundTrip() {
        let destinations: [WidgetLinkDestination] = [
            .today,
            .plan,
            .preparePlan(id: UUID(uuidString: "22222222-2222-4222-8222-222222222222")!, day: "2026-12-1"),
            .score(.condition, week: false),
            .score(.condition, week: true),
            .score(.readiness, week: false),
            .score(.readiness, week: true),
            .score(.wellness, week: false),
            .score(.wellness, week: true)
        ]
        for destination in destinations {
            #expect(WidgetLinkDestination(url: destination.url) == destination)
        }
    }

    @Test("Only canonical widget URLs navigate")
    func rejectsUnexpectedURLs() {
        let rejected = [
            "https://example.com/widget/today",
            "dune://other/today",
            "dune://widget/score/unknown",
            "dune://widget/score/condition?period=month",
            "dune://widget/score/condition?period=week&period=week",
            "dune://widget/plan?template=123",
            "dune://widget/prepare/22222222-2222-4222-8222-222222222222",
            "dune://widget/prepare/22222222-2222-4222-8222-222222222222?day=2026-02-30",
            "dune://widget/prepare/22222222-2222-4222-8222-222222222222?day=2026-12-01",
            "dune://widget/prepare/invalid?day=2026-12-1",
            "dune://widget/prepare/22222222-2222-4222-8222-222222222222?day=2026-12-1&day=2026-12-1",
            "dune://widget/score/condition/extra",
            "dune://widget/today#other"
        ]
        for string in rejected {
            #expect(WidgetLinkDestination(url: URL(string: string)!) == nil)
        }
    }
}
