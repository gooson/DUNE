import Foundation
import Testing
@testable import DUNE

struct CalculateTodayEnergyUseCaseTests {
    private let day = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func at(_ minutes: Double) -> Date { day.addingTimeInterval(minutes * 60) }

    private func sleep(_ wake: Double, _ minutes: Double) -> CalculateTodayEnergyUseCase.Sleep {
        .init(start: at(wake - minutes), end: at(wake), minutes: minutes)
    }

    private func workout(_ from: Double, _ until: Double) -> DateInterval {
        DateInterval(start: at(from), end: at(until))
    }

    @Test func calculatesFromRecordedSleepAndWorkout() throws {
        let estimate = try #require(CalculateTodayEnergyUseCase.execute(
            sleep: [sleep(407, 429)], workouts: [workout(792, 813)], dayStart: day, through: at(842)
        ))
        #expect(estimate.points.first?.percent == 89)
        #expect(estimate.latest?.percent == 63)
        #expect(estimate.latest?.date == at(842))
        #expect(estimate.points.map(\.date).contains(at(792)))
    }

    @Test func countsOverlappingWorkoutsOnlyOnce() throws {
        let estimate = try #require(CalculateTodayEnergyUseCase.execute(
            sleep: [sleep(420, 480)],
            workouts: [workout(470, 510), workout(450, 490), workout(450, 490)],
            dayStart: day, through: at(540)
        ))
        #expect(estimate.latest?.percent == 82)
    }

    @Test func excludesWorkoutsOutsideTheWakingWindow() throws {
        let estimate = try #require(CalculateTodayEnergyUseCase.execute(
            sleep: [sleep(420, 480)],
            workouts: [workout(395, 430), workout(460, 480), workout(500, 540)],
            dayStart: day, through: at(470)
        ))
        #expect(estimate.latest?.percent == 94)
        #expect(estimate.points.first?.date == at(420))
        #expect(estimate.points.allSatisfy { $0.date <= at(470) })
    }

    @Test func skipsShortFutureAndInvalidSleep() {
        let invalid = CalculateTodayEnergyUseCase.Sleep(start: at(360), end: at(420), minutes: 400)
        #expect(CalculateTodayEnergyUseCase.execute(
            sleep: [sleep(900, 480), sleep(500, 25), sleep(-10, 480), invalid],
            workouts: [], dayStart: day, through: at(780)
        ) == nil)
    }

    @Test func usesMainSleepAndShowsBoundedValues() throws {
        let estimate = try #require(CalculateTodayEnergyUseCase.execute(
            sleep: [sleep(420, 540), sleep(700, 110)], workouts: [workout(420, 1_440)],
            dayStart: day, through: at(1_440)
        ))
        #expect(estimate.points.first?.percent == 100)
        #expect(estimate.latest?.percent == 0)
        #expect(estimate.points.allSatisfy { (0...100).contains($0.percent) })
    }

    @Test func acceptsDatedDaytimeSleepAndCanShowTheWakeEstimate() throws {
        let estimate = try #require(CalculateTodayEnergyUseCase.execute(
            sleep: [sleep(800, 360)], workouts: [], dayStart: day, through: at(800)
        ))
        #expect(estimate.points.count == 1)
        #expect(estimate.latest?.percent == 75)
    }
}
