using System.IO.Compression;
using BikeTracking.Api.Application.Export;
using BikeTracking.Api.Application.Imports;
using BikeTracking.Api.Infrastructure.Persistence;
using BikeTracking.Api.Infrastructure.Persistence.Entities;
using Microsoft.EntityFrameworkCore;

namespace BikeTracking.Api.Tests.Application.Export;

public sealed class RideHistoryCsvExportBikeTests
{
    [Fact]
    public async Task Export_IncludesBikeCode_AndRoundTripsThroughImportParser()
    {
        using var db = new BikeTrackingDbContext(
            new DbContextOptionsBuilder<BikeTrackingDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        var bike = new BikeEntity { RiderId = 1, Name = "Commuter", BikeCode = "COMM", CreatedAtUtc = DateTime.UtcNow, UpdatedAtUtc = DateTime.UtcNow };
        db.Bikes.Add(bike);
        await db.SaveChangesAsync();
        db.Rides.AddRange(
            new RideEntity { RiderId = 1, RideDateTimeLocal = new DateTime(2026, 3, 1, 8, 0, 0), Miles = 5m, BikeId = bike.BikeId, CreatedAtUtc = DateTime.UtcNow },
            new RideEntity { RiderId = 1, RideDateTimeLocal = new DateTime(2026, 3, 2, 8, 0, 0), Miles = 6m, CreatedAtUtc = DateTime.UtcNow });
        await db.SaveChangesAsync();

        await using var zip = await new RideHistoryCsvExportService(db).ExportAsync(1);
        using var archive = new ZipArchive(zip);
        using var reader = new StreamReader(archive.GetEntry("2026.csv")!.Open());
        var parsed = CsvParser.Parse(await reader.ReadToEndAsync());

        Assert.Equal("COMM", parsed.Rows.Single(r => r.Miles == "5").Bike);
        Assert.Null(parsed.Rows.Single(r => r.Miles == "6").Bike);
    }
}
