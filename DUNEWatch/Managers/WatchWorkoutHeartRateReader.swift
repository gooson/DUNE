import Foundation
import HealthKit

/// Reads the HealthKit workout identified by the saved record before querying its samples.
enum WatchWorkoutHeartRateReader {
    static func averageBPM(for workoutID: String) async -> Int? {
        guard HKHealthStore.isHealthDataAvailable(), let id = UUID(uuidString: workoutID) else { return nil }
        let store = HKHealthStore()
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: .workoutType(), predicate: HKQuery.predicateForObject(with: id),
                limit: 1, sortDescriptors: nil
            ) { _, samples, _ in
                let unit = HKUnit.count().unitDivided(by: .minute())
                let average = (samples as? [HKWorkout])?.first?
                    .statistics(for: HKQuantityType(.heartRate))?
                    .averageQuantity()?
                    .doubleValue(for: unit)
                continuation.resume(returning: average.flatMap {
                    $0.isFinite && (20...250).contains($0) ? Int($0.rounded()) : nil
                })
            }
            store.execute(query)
        }
    }
}
