import Testing
import UIKit
import SwiftUI
@testable import DUNE

@Suite("PRShareService")
@MainActor
struct PRShareServiceTests {

    private func sampleData(
        delta: String? = "+5.2",
        value: String = "142.5"
    ) -> PRShareData {
        PRShareData(
            exerciseName: "Bench Press",
            kindDisplayName: "Est. 1RM",
            kindIconName: "trophy.fill",
            formattedValue: value,
            unitLabel: "kg",
            formattedDelta: delta,
            date: Date()
        )
    }

    @Test("app QR is opt-in")
    func qrChoice() {
        let data = sampleData()
        let hidden = PRShareService.renderPoster(data: data, accentColor: .yellow,
            format: .feed, theme: .desertWarm, scheme: .light, showsDate: false)
        let shown = PRShareService.renderPoster(data: data, accentColor: .yellow,
            format: .feed, theme: .desertWarm, scheme: .light, showsDate: false, showsQR: true)
        #expect(hidden?.pngData() != shown?.pngData())
    }

    @Test("Previous and current progress use the recorded values")
    func comparisonFromRecord() throws {
        let record = ActivityPersonalRecord(id: "record", kind: .strengthWeight, title: "Deadlift",
                                            value: 120, date: Date(), isRecent: true, source: .manual,
                                            previousValue: 115)
        let data = PRShareService.buildShareData(from: record)
        #expect(data.previous == record.kind.formattedValue(115))
        #expect(data.previousFraction == 115.0 / 120.0)
        #expect(data.currentFraction == 1)
        let image = try #require(PRShareService.renderPoster(data: data, accentColor: .orange,
            format: .feed, theme: .desertWarm, scheme: .dark, showsDate: false))
        #expect(image.cgImage?.width == 1080)
    }

    @Test("social PR posters have exact feed and story pixels")
    func socialPosterDimensions() {
        for (format, height) in [(HeroShareFormat.feed, 1350), (.story, 1920)] {
            let image = PRShareService.renderPoster(
                data: sampleData(), accentColor: .yellow, format: format,
                theme: .desertWarm, scheme: .dark, showsDate: false)
            #expect(image?.cgImage?.width == 1080)
            #expect(image?.cgImage?.height == height)
        }
    }

    @Test("date opt-in changes PR poster pixels")
    func socialPosterDateChoice() {
        let data = sampleData()
        let hidden = PRShareService.renderPoster(data: data, accentColor: .yellow,
            format: .feed, theme: .desertWarm, scheme: .light, showsDate: false)
        let visible = PRShareService.renderPoster(data: data, accentColor: .yellow,
            format: .feed, theme: .desertWarm, scheme: .light, showsDate: true)
        #expect(hidden?.pngData() != visible?.pngData())
    }

    @Test("poster theme changes the PR card itself")
    func posterCardPaletteChanges() {
        let data = sampleData()
        let desert = ImageRenderer(content: PRShareCard(data: data, accentColor: .yellow, showsDate: false,
            socialStyle: .init(theme: .desertWarm, scheme: .light)))
        let ocean = ImageRenderer(content: PRShareCard(data: data, accentColor: .yellow, showsDate: false,
            socialStyle: .init(theme: .oceanCool, scheme: .light)))
        desert.proposedSize = .init(width: 360, height: 350)
        ocean.proposedSize = .init(width: 360, height: 350)
        #expect(desert.uiImage?.pngData() != ocean.uiImage?.pngData())
    }

    @Test("renders non-nil image with valid dimensions")
    func renderValidImage() {
        let data = sampleData()
        let image = PRShareService.renderShareImage(data: data, accentColor: .yellow)

        #expect(image != nil)
        if let image {
            #expect(image.size.width > 0)
            #expect(image.size.height > 0)
        }
    }

    @Test("measured size has valid width and height")
    func measuredSizeValid() {
        let data = sampleData()
        let size = PRShareService.measuredRenderSize(data: data, accentColor: .yellow)

        #expect(size.width > 0)
        #expect(size.height > 0)
        #expect(size.width >= PRShareService.renderWidth)
    }

    @Test("renders image without delta")
    func renderWithoutDelta() {
        let data = sampleData(delta: nil)
        let image = PRShareService.renderShareImage(data: data, accentColor: .orange)

        #expect(image != nil)
        if let image {
            #expect(image.size.width > 0)
            #expect(image.size.height > 0)
        }
    }

    @Test("builds share data from ActivityPersonalRecord")
    func buildShareData() {
        let record = ActivityPersonalRecord(
            id: "test-1",
            kind: .estimated1RM,
            title: "Bench Press",
            value: 142.5,
            date: Date(),
            isRecent: true,
            source: .manual,
            previousValue: 137.3
        )

        let data = PRShareService.buildShareData(from: record)

        #expect(data.exerciseName == record.localizedTitle)
        #expect(data.kindDisplayName == record.kind.displayName)
        #expect(data.kindIconName == record.kind.iconName)
        #expect(data.formattedValue == record.formattedValue)
        #expect(data.unitLabel == record.kind.unitLabel)
        #expect(data.formattedDelta == record.formattedDelta)
    }

    @Test("renders image for pace kind")
    func renderPaceKind() {
        let data = PRShareData(
            exerciseName: "Running",
            kindDisplayName: "Fastest Pace",
            kindIconName: "speedometer",
            formattedValue: "4'30\"",
            unitLabel: "/km",
            formattedDelta: nil,
            date: Date()
        )
        let image = PRShareService.renderShareImage(data: data, accentColor: .green)

        #expect(image != nil)
    }
}
