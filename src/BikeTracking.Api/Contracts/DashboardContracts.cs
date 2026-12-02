namespace BikeTracking.Api.Contracts;

public sealed record DashboardResponse(
    DashboardTotals Totals,
    DashboardAverages Averages,
    DashboardCharts Charts,
    IReadOnlyList<DashboardMetricSuggestion> Suggestions,
    DashboardMissingData MissingData,
    DateTime GeneratedAtUtc
);

public sealed record DashboardTotals(
    DashboardMileageMetric CurrentMonthMiles,
    DashboardMileageMetric YearToDateMiles,
    DashboardMileageMetric AllTimeMiles,
    DashboardMoneySaved MoneySaved,
    DashboardExpenseSummary ExpenseSummary,
    int TotalRideMinutes
);

public sealed record DashboardMileageMetric(decimal Miles, int RideCount, string Period);

public sealed record DashboardMoneySaved(
    decimal? MileageRateSavings,
    decimal? FuelCostAvoided,
    int QualifiedRideCount
);

public sealed record DashboardAverages(
    decimal? AverageTemperature,
    decimal? AverageMilesPerRide,
    decimal? AverageRideMinutes
);

public sealed record DashboardCharts(
    IReadOnlyList<DashboardMileagePoint> MileageByMonth,
    IReadOnlyList<DashboardSavingsPoint> SavingsByMonth
);

public sealed record DashboardMileagePoint(string MonthKey, string Label, decimal Miles);

public sealed record DashboardSavingsPoint(
    string MonthKey,
    string Label,
    decimal? MileageRateSavings,
    decimal? FuelCostAvoided
);

public sealed record DashboardMetricSuggestion(
    string MetricKey,
    string Title,
    string Description,
    bool IsEnabled,
    decimal? Value = null,
    string? UnitLabel = null
);

public sealed record DashboardExpenseSummary(
    decimal TotalManualExpenses,
    decimal? OilChangeSavings,
    decimal? NetExpenses,
    int OilChangeIntervalCount
);

public sealed record DashboardMissingData(
    int RidesMissingSavingsSnapshot,
    int RidesMissingGasPrice,
    int RidesMissingTemperature,
    int RidesMissingDuration
);

/// <summary>
/// Response for the year-scoped stats dashboard: mileage/savings/difficulty/wind data
/// limited to a single calendar year (Jan-Dec), rather than a rolling or all-time window.
/// </summary>
public sealed record YearStatsDashboardResponse(
    int Year,
    bool HasDataForYear,
    YearStatsTotals Totals,
    IReadOnlyList<YearStatsMileagePoint> MileageByMonth,
    IReadOnlyList<YearStatsSavingsPoint> SavingsByMonth,
    YearStatsDifficultySection Difficulty,
    YearStatsWindResistanceSection WindResistance,
    /// <summary>Selected-year ride miles per bike; unassigned entry has a null BikeId.</summary>
    IReadOnlyList<MilesByBikeItem>? MilesByBike = null
);

/// <summary>
/// Year-scoped totals shown as a text summary above the year-stats charts.
/// <c>TotalRideMinutes</c> sums recorded ride durations for the year; rides without a duration
/// are excluded and <c>0</c> means nothing to sum.
/// </summary>
public sealed record YearStatsTotals(
    decimal TotalMiles,
    decimal? TotalCombinedSavings,
    DashboardExpenseSummary ExpenseSummary,
    int TotalRideMinutes
);

public sealed record YearStatsMileagePoint(string MonthKey, string Label, decimal Miles);

public sealed record YearStatsSavingsPoint(
    string MonthKey,
    string Label,
    decimal? MileageRateSavings,
    decimal? FuelCostAvoided,
    decimal? CombinedSavings
);

/// <summary>Difficulty analytics for a single calendar year.</summary>
public sealed record YearStatsDifficultySection(
    bool HasData,
    decimal? OverallAverageDifficulty,
    IReadOnlyList<YearStatsDifficultyByMonthPoint> ByMonth,
    IReadOnlyList<YearStatsDifficultyByMonthPoint> MostDifficultMonths
);

public sealed record YearStatsDifficultyByMonthPoint(
    string MonthKey,
    string Label,
    decimal AverageDifficulty
);

/// <summary>Wind resistance distribution for a single calendar year.</summary>
public sealed record YearStatsWindResistanceSection(
    bool HasData,
    IReadOnlyList<YearStatsWindResistanceBin> Bins
);

public sealed record YearStatsWindResistanceBin(string Label, int Count);

/// <summary>List of distinct years selectable in the year stats dashboard's year selector.</summary>
public sealed record AvailableYearsResponse(IReadOnlyList<int> Years);
