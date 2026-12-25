import Foundation
import Testing
@testable import DUNE

@Suite("NotificationMessageContent")
struct NotificationMessageContentTests {
    @Test("Keeps saved measurement order, precision and units", arguments: [
        HealthInsight.InsightType.weightUpdate, .bodyFatUpdate, .bmiUpdate
    ])
    func bodyComposition(type: HealthInsight.InsightType) {
        let content = NotificationMessageContent(message: "BMI: 24.9\nBody fat: 23.5%", insightType: type)
        #expect(content.measurements == [
            .init(label: "BMI", value: "24.9"),
            .init(label: "Body fat", value: "23.5%")
        ])
    }

    @Test("Preserves localized labels, decimal separators and weight change", arguments: [
        "BMI: 24.9\n체지방: 23.5%",
        "BMI：24,9\r\n体脂肪率：23,5%",
        "Weight: 75.0 kg (+0.5 kg)\nBMI: 24.9\nBody fat: 23.5%"
    ])
    func localizedMeasurements(message: String) {
        let content = NotificationMessageContent(message: message, insightType: .bmiUpdate)
        #expect(!content.measurements.isEmpty)
        #expect(content.measurements.map { "\($0.label): \($0.value)" }.joined(separator: "\n")
            == message.replacingOccurrences(of: "：", with: ": ").replacingOccurrences(of: "\r\n", with: "\n"))
    }

    @Test("Keeps the whole original body when any line cannot become a measurement", arguments: [
        "", "\n ", "BMI 24.9", "BMI:", ": 24.9", "BMI: --", "BMI: NaN",
        "BMI: 24.9\nA note about this measurement.",
        "BMI: 24.9\nBody fat: unavailable",
        "BMI: 24.9\nNote: 2026 was unusual",
        "BMI: 24.9\n\nBody fat: 23.5%",
        "\nBMI: 24.9\n",
        "One: 1\nTwo: 2\nThree: 3\nFour: 4"
    ])
    func fallsBackToOriginal(message: String) {
        #expect(NotificationMessageContent(message: message, insightType: .bmiUpdate).measurements.isEmpty)
    }

    @Test("A non-body notification keeps its original prose", arguments: [
        HealthInsight.InsightType.stepGoal, .sleepComplete, .hrvAnomaly, .dailyDigest
    ])
    func ordinaryMessage(type: HealthInsight.InsightType) {
        #expect(NotificationMessageContent(message: "Steps: 9800", insightType: type).measurements.isEmpty)
    }

    @Test("Single and repeated labels remain complete and retain their positions")
    func singleAndDuplicateLabels() {
        #expect(NotificationMessageContent(message: "BMI: 24.90", insightType: .bmiUpdate)
            .measurements == [.init(label: "BMI", value: "24.90")])
        #expect(NotificationMessageContent(message: "BMI: 24.9\nBMI: 25.0", insightType: .bmiUpdate)
            .measurements.map(\.value) == ["24.9", "25.0"])
    }

    @Test("Highlights the saved weight without changing measurement indices", arguments: [
        "Weight", "체중", "体重"
    ])
    func featuredWeight(label: String) {
        let content = NotificationMessageContent(
            message: "BMI: 24.7\n체지방: 23.5%\n\(label): 73.1kg (+0.8)", insightType: .bmiUpdate
        )
        #expect(content.featuredIndex == 2)
        #expect(content.measurements[2].reading == "73.1kg")
        #expect(content.measurements[2].change == "+0.8 kg")
        #expect(content.measurements[2].value == "73.1kg (+0.8)")
    }

    @Test("Preserves explicit change units, decimal commas and absent changes")
    func savedChanges() {
        let content = NotificationMessageContent(
            message: "Weight: 75,0 kg (−0,5 kg)\nBMI: 24.9", insightType: .weightUpdate
        )
        #expect(content.featuredIndex == 0)
        #expect(content.measurements[0].reading == "75,0 kg")
        #expect(content.measurements[0].change == "−0,5 kg")
        #expect(content.measurements[1].change == nil)
        let pair = NotificationMessageContent(message: "BMI: 24.9\nBody fat: 23.5%", insightType: .bmiUpdate)
        #expect(pair.featuredIndex == nil)
    }
}
