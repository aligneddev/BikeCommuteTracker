using System.Text;
using BikeTracking.Api.Application.Imports;
using BikeTracking.Api.Contracts;
using BikeTracking.Api.Infrastructure.Persistence;
using BikeTracking.Api.Infrastructure.Persistence.Entities;
using Microsoft.EntityFrameworkCore;

namespace BikeTracking.Api.Tests.Application.Imports;

public sealed class CsvRideImportBikeTests
{
    [Fact]
    public void Parser_ReadsOptionalBikeColumn_CaseInsensitiveHeader()
    {
        var result = CsvParser.Parse("Date,Miles,bike\r\n2026-01-01,5,comm\r\n2026-01-02,5,\r\n");

        Assert.Equal("comm", result.Rows[0].Bike);
        Assert.Null(result.Rows[1].Bike);
    }

    [Fact]
    public void Parser_WithoutBikeColumn_LeavesBikeNull()
    {
        var result = CsvParser.Parse("Date,Miles\r\n2026-01-01,5\r\n");

        Assert.Null(result.Rows[0].Bike);
    }

    [Fact]
    public void Validation_BlankBike_IsValid_UnknownBike_IsRowError_KnownIsCaseInsensitive()
    {
        var known = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase) { ["COMM"] = 1 };
        ParsedCsvRow Row(string? bike) => new(1, "2026-01-01", "5", null, null, null, null, Bike: bike);

        Assert.Empty(CsvValidationRules.ValidateRow(Row(null), known));
        Assert.Empty(CsvValidationRules.ValidateRow(Row("comm"), known));
        var error = Assert.Single(CsvValidationRules.ValidateRow(Row("NOPE"), known));
        Assert.Equal("UNKNOWN_BIKE", error.Code);
        Assert.Equal("Bike", error.Field);
    }

    private sealed class Fixture : IDisposable
    {
        public BikeTrackingDbContext Db { get; } =
            new(new DbContextOptionsBuilder<BikeTrackingDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);

        public CsvRideImportService Service =>
            new(new EfImportJobRepository(Db), new NoDuplicates(), new NoopProcessor());

        public async Task<long> AddBikeAsync(string code, bool retired = false, long riderId = 7)
        {
            var bike = new BikeEntity { RiderId = riderId, Name = code, BikeCode = code, IsRetired = retired, CreatedAtUtc = DateTime.UtcNow, UpdatedAtUtc = DateTime.UtcNow };
            Db.Bikes.Add(bike);
            await Db.SaveChangesAsync();
            return bike.BikeId;
        }

        public Task<ImportPreviewResponse> PreviewAsync(string csv) =>
            Service.PreviewAsync(7, new ImportPreviewRequest("r.csv", Convert.ToBase64String(Encoding.UTF8.GetBytes(csv))), default);

        public void Dispose() => Db.Dispose();
    }

    [Fact]
    public async Task Preview_ResolvesKnownBike_FlagsUnknownAndRetiredAndOtherRiders_AndPersistsBikeId()
    {
        using var f = new Fixture();
        var comm = await f.AddBikeAsync("COMM");
        await f.AddBikeAsync("OLDY", retired: true);
        await f.AddBikeAsync("FORE", riderId: 99);

        var result = await f.PreviewAsync(
            "Date,Miles,Bike\r\n2026-01-01,5,comm\r\n2026-01-02,5,\r\n2026-01-03,5,NOPE\r\n2026-01-04,5,OLDY\r\n2026-01-05,5,FORE\r\n");

        Assert.Equal([true, true, false, false, false], result.Rows.Select(r => r.IsValid));
        Assert.Equal("UNKNOWN_BIKE", result.Rows[2].Errors.Single().Code);
        Assert.Equal("comm", result.Rows[0].BikeCode);
        var rows = await f.Db.ImportRows.OrderBy(r => r.RowNumber).ToListAsync();
        Assert.Equal(comm, rows[0].BikeId);
        Assert.Equal("comm", rows[0].BikeCodeRaw);
        Assert.Null(rows[1].BikeId);
        Assert.Null(rows[2].BikeId);
        Assert.Equal("NOPE", rows[2].BikeCodeRaw);
    }

    [Fact]
    public async Task Preview_FileWithoutBikeColumn_StillImportsUnchanged()
    {
        using var f = new Fixture();

        var result = await f.PreviewAsync("Date,Miles\r\n2026-01-01,5\r\n");

        Assert.Equal(1, result.ValidRows);
        Assert.Null((await f.Db.ImportRows.SingleAsync()).BikeId);
    }

    [Fact]
    public void SampleCsv_IncludesBikeColumn() =>
        Assert.Contains("Bike", SampleCsvGenerator.Generate());

    private sealed class NoDuplicates : IDuplicateResolutionService
    {
        public Task<IReadOnlyDictionary<int, IReadOnlyList<ImportDuplicateMatch>>> GetDuplicateMatchesAsync(
            long riderId, IReadOnlyList<ImportDuplicateCandidate> candidates, CancellationToken cancellationToken) =>
            Task.FromResult<IReadOnlyDictionary<int, IReadOnlyList<ImportDuplicateMatch>>>(
                new Dictionary<int, IReadOnlyList<ImportDuplicateMatch>>());
    }

    private sealed class NoopProcessor : IImportJobProcessor
    {
        public void Enqueue(long riderId, long importJobId) { }
    }
}
