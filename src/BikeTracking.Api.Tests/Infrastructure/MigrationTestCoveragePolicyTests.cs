using BikeTracking.Api.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

namespace BikeTracking.Api.Tests.Infrastructure;

public sealed class MigrationTestCoveragePolicyTests
{
    private static readonly IReadOnlyDictionary<string, string> MigrationVerificationLedger =
        new Dictionary<string, string>(StringComparer.Ordinal)
        {
            ["202603130001_InitialUserIdentity"] =
                "Updated test: user endpoint/auth integration tests validate identity schema behavior.",
            ["20260323134325_AddRidesTable"] =
                "Added test: rides endpoint integration tests validate ride persistence and retrieval.",
            ["20260327000000_AddRideVersion"] =
                "Added test: edit ride endpoint tests validate optimistic concurrency version handling.",
            ["20260327165005_AddRideMilesUpperBound"] =
                "Updated test: rides validation tests enforce miles upper bound behavior.",
            ["20260327171355_FixRideMilesUpperBoundNumericComparison"] =
                "Updated test: rides validation tests verify numeric comparison semantics in SQLite-backed flows.",
            ["20260330202303_AddUserSettingsTable"] =
                "Added test: user settings endpoint integration tests validate persistence and retrieval contract.",
            ["20260331135119_AddGasPriceToRidesAndLookupCache"] =
                "Added test: SQLite endpoint integration tests validate gas price column retrieval after migration.",
            ["20260403192400_AddWeatherFieldsToRides"] =
                "Added test: rides persistence tests validate weather columns round-trip after schema migration.",
            ["20260403192854_AddWeatherLookupCache"] =
                "Added test: weather lookup service tests validate cache read/write through weather lookup table.",
            ["20260406183601_AddDashboardSnapshotsAndPreferences"] =
                "Added test: dashboard and user settings coverage validates snapshot and preference columns after schema migration.",
            ["20260408185627_AddCsvRideImport"] =
                "Added test: import endpoint and persistence integration coverage validates ImportJobs and ImportRows schema after migration.",
            ["20260409150320_AddGasPriceWeeklyDeduplication"] =
                "Updated test: gas lookup and import enrichment coverage validates weekly WeekStartDate cache-key behavior after schema migration.",
            ["20260414164512_AddRideNotes"] =
                "Added test: rides service and history projection coverage validates note persistence and retrieval after schema migration.",
            ["20260417194545_AddExpensesTable"] =
                "Added test: expense endpoint integration tests validate expense creation, editing, deletion, and receipt handling after schema migration.",
            ["20260420155250_AddExpenseImportTables"] =
                "Added test: expense import endpoint integration tests validate ExpenseImportJobs and ExpenseImportRows schema behavior after migration.",
            ["20260424194044_AddRideDifficultyAndWindRating"] =
                "Added test: RidesPersistenceTests validates Difficulty, PrimaryTravelDirection, WindResistanceRating columns; RecordRideWithDifficultyTests and EditRideWithDifficultyTests cover end-to-end wind resistance calculation and persistence.",
            ["20260424203433_AddImportRowDifficultyDirection"] =
                "Added test: CsvImportDifficultyTests validates Difficulty and Direction column parsing, validation rules, and storage in ImportRowEntity after schema migration.",
            ["20260429180854_AddRidePresets"] =
                "Added test: RidesEndpointsSqliteIntegrationTests validates RidePresets table including unique rider-scoped names, exact start time parsing, rider isolation, MRU ordering, and preset ownership enforcement.",
            ["20260520150127_AddRidePresetMiles"] =
                "Updated test: RidePreset CRUD endpoint coverage validates Miles round-trip and persistence on create and update after schema migration.",
            ["20260612151600_AddApiKeysToUserSettings"] =
                "Updated test: user settings endpoint integration tests validate WeatherApiKey and EiaGasApiKey persistence and round-trip after schema migration.",
            ["20260624133427_DropOutboxEvents"] =
                "Added test: migration removes OutboxEvents table; tests updated to reflect CRUD-only behavior (no outbox rows).",
            ["20260625155629_AddMonthlySummaryImport"] =
                "Added test: monthly summary import coverage validates ImportSource, ImportType, and MonthlySummaryAuditLogs schema after migration.",
            ["20260827203956_AddGasGradeAndCacheRefreshPolicy"] =
                "Updated test: gas lookup, rides endpoint, and user settings service coverage validates grade-aware cache key/index, GasGrade defaults/validation, and stale-refresh behavior.",
            ["20261201172548_AddBikes"] =
                "Added test: BikeService/BikesEndpoints tests validate the Bikes table (unique code per rider, code format check, restrict-delete references) and nullable BikeId on rides, presets and import rows.",
        };

    [Fact]
    public void EveryMigrationMustHaveCoverageLedgerEntry()
    {
        using var context = CreateContext();
        var discoveredMigrations = context
            .GetService<IMigrationsAssembly>()
            .Migrations.Keys.OrderBy(static id => id, StringComparer.Ordinal)
            .ToArray();

        var missing = discoveredMigrations.Except(MigrationVerificationLedger.Keys).ToArray();
        var stale = MigrationVerificationLedger.Keys.Except(discoveredMigrations).ToArray();

        Assert.True(
            missing.Length == 0,
            $"Missing migration coverage entries: {string.Join(", ", missing)}"
        );
        Assert.True(
            stale.Length == 0,
            $"Ledger contains non-existent migrations: {string.Join(", ", stale)}"
        );
    }

    [Fact]
    public void EveryCoverageEntryMustDeclareAddedOrUpdatedTestAction()
    {
        var invalid = MigrationVerificationLedger
            .Where(static entry =>
                !entry.Value.StartsWith("Added test:", StringComparison.Ordinal)
                && !entry.Value.StartsWith("Updated test:", StringComparison.Ordinal)
            )
            .Select(static entry => entry.Key)
            .ToArray();

        Assert.True(
            invalid.Length == 0,
            $"Coverage entries must start with 'Added test:' or 'Updated test:'. Invalid entries: {string.Join(", ", invalid)}"
        );
    }

    private static BikeTrackingDbContext CreateContext()
    {
        var options = new DbContextOptionsBuilder<BikeTrackingDbContext>()
            .UseSqlite("Data Source=:memory:")
            .Options;
        return new BikeTrackingDbContext(options);
    }
}
