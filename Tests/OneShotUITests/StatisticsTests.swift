import Foundation
import Testing
import OneShotUI

struct StatisticsTests {
    @Test func meanFiltersInvalidValuesAndAvoidsOverflowAndCancellation() throws {
        #expect(UIStatistics.mean([]) == nil && UIStatistics.mean([.nan, .infinity]) == nil)
        #expect(UIStatistics.mean([1, 2, .nan, 3]) == 2)
        #expect(UIStatistics.mean([1e308, 1e308]) == 1e308)
        let cancelled = try #require(UIStatistics.mean([1e308, 1, -1e308]))
        #expect(abs(cancelled - 1.0 / 3) < 0.000000001)
        let group = UIStatisticalGroup("Finite", values: [1, .nan, 2, .infinity], color: .success)
        #expect(group.values == [1, 2] && group.color == .success)
    }
    @Test func standardDeviationUsesSampleDegreesOfFreedomAndStableLargeOffsets() throws {
        #expect(
            UIStatistics.standardDeviation([]) == nil && UIStatistics.standardDeviation([2]) == nil)
        #expect(UIStatistics.standardDeviation([3, 3, 3]) == 0)
        #expect(UIStatistics.standardDeviation([30, 40, 50]) == 10)
        let shifted = try #require(UIStatistics.standardDeviation([1e12 + 1, 1e12 + 2, 1e12 + 3]))
        #expect(abs(shifted - 1) < 0.00000001)
        #expect(
            UIStatistics.standardDeviation([
                -Double.greatestFiniteMagnitude, Double.greatestFiniteMagnitude,
            ]) == nil)
    }
    @Test func quantilesUseInterpolatedSortedFiniteOrderStatistics() {
        #expect(UIStatistics.quantile([4, 1, .nan, 3, 2], probability: 0.25) == 1.75)
        #expect(UIStatistics.quantile([4, 1, 3, 2], probability: 0.5) == 2.5)
        #expect(UIStatistics.quantile([4, 1, 3, 2], probability: 0) == 1)
        #expect(UIStatistics.quantile([4, 1, 3, 2], probability: 1) == 4)
        #expect(UIStatistics.quantile([7], probability: 0.9) == 7)
        #expect(UIStatistics.quantile([], probability: 0.5) == nil)
        #expect(
            UIStatistics.quantile([1, 2], probability: -0.1) == nil
                && UIStatistics.quantile([1, 2], probability: .nan) == nil)
        #expect(UIStatistics.quantile([-1e308, 1e308], probability: 0.5) == 0)
    }
    @Test func bandwidthUsesSourceSilvermanRuleAndConstantFallback() {
        let expected = 1.06 * 10 * pow(3.0, -0.2)
        #expect(abs(UIStatistics.bandwidth([30, 40, 50]) - expected) < 0.000000001)
        #expect(
            UIStatistics.bandwidth([]) == 1 && UIStatistics.bandwidth([4]) == 1
                && UIStatistics.bandwidth([4, 4, 4]) == 1)
    }
    @Test func densityIsSymmetricNormalizedAndExplicitAboutInvalidInputs() {
        let values = UIStatistics.density([0], at: [-1, 0, 1, .nan], bandwidth: 1)
        #expect(
            values.count == 4 && values[0] == values[2] && values[1] > values[0] && values[3] == 0)
        #expect(abs(values[1] - 1 / 2.5066) < 0.000000001)
        let grid = (0...1600).map { -8 + Double($0) * 0.01 },
            density = UIStatistics.density([0], at: grid, bandwidth: 1)
        let integral = zip(density, density.dropFirst()).reduce(0.0) { $0 + ($1.0 + $1.1) * 0.005 }
        #expect(abs(integral - 1) < 0.0001)
        #expect(UIStatistics.density([], at: [0, 1]) == [0, 0])
        #expect(UIStatistics.density([0], at: [0, 1], bandwidth: 0) == [0, 0])
        #expect(UIStatistics.density([0], at: [0], bandwidth: .infinity) == [0])
        let huge = UIStatistics.density([-1e308, 1e308], at: [0], bandwidth: 1e308)
        #expect(huge[0].isFinite && huge[0] > 0)
    }
}
