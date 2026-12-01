using BikeTracking.Api.Application.Rides;
using BikeTracking.Api.Contracts;
using BikeTracking.Api.Infrastructure.Persistence;
using BikeTracking.Api.Infrastructure.Persistence.Entities;
using Microsoft.EntityFrameworkCore;

namespace BikeTracking.Api.Tests.Application.Rides;

public sealed class RidePresetServiceBikeTests
{
    private static BikeTrackingDbContext CreateDbContext() =>
        new(new DbContextOptionsBuilder<BikeTrackingDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);

    private static UpsertRidePresetRequest Request(string name, long? bikeId) =>
        new(name, "SW", "morning", "08:00", 30, 5m, bikeId);

    private static async Task<long> AddBikeAsync(BikeTrackingDbContext db, long riderId, string code, bool retired = false)
    {
        var bike = new BikeEntity { RiderId = riderId, Name = code, BikeCode = code, IsRetired = retired, CreatedAtUtc = DateTime.UtcNow, UpdatedAtUtc = DateTime.UtcNow };
        db.Bikes.Add(bike);
        await db.SaveChangesAsync();
        return bike.BikeId;
    }

    [Fact]
    public async Task Create_WithOwnBike_PersistsAndListReturnsBikeId()
    {
        using var db = CreateDbContext();
        var bikeId = await AddBikeAsync(db, 1, "COMM");
        var service = new RidePresetService(db);

        var created = await service.CreateAsync(1, Request("Commute", bikeId));

        Assert.True(created.IsSuccess);
        Assert.Equal(bikeId, created.Preset!.BikeId);
        Assert.Equal(bikeId, (await service.ListAsync(1)).Presets.Single().BikeId);
    }

    [Fact]
    public async Task Create_WithoutBike_LeavesNull()
    {
        using var db = CreateDbContext();

        var created = await new RidePresetService(db).CreateAsync(1, Request("Commute", null));

        Assert.True(created.IsSuccess);
        Assert.Null(created.Preset!.BikeId);
    }

    [Fact]
    public async Task Create_WithForeignOrUnknownBike_IsRejected()
    {
        using var db = CreateDbContext();
        var foreign = await AddBikeAsync(db, 2, "FORE");
        var service = new RidePresetService(db);

        Assert.False((await service.CreateAsync(1, Request("a", foreign))).IsSuccess);
        var unknown = await service.CreateAsync(1, Request("b", 9999));
        Assert.Equal("VALIDATION_FAILED", unknown.Error!.Code);
        Assert.Empty(db.RidePresets);
    }

    [Fact]
    public async Task Update_ChangesAndClearsBike_ButRejectsForeign()
    {
        using var db = CreateDbContext();
        var own = await AddBikeAsync(db, 1, "COMM");
        var foreign = await AddBikeAsync(db, 2, "FORE");
        var service = new RidePresetService(db);
        var presetId = (await service.CreateAsync(1, Request("Commute", null))).Preset!.PresetId;

        Assert.Equal(own, (await service.UpdateAsync(1, presetId, Request("Commute", own))).Preset!.BikeId);
        Assert.False((await service.UpdateAsync(1, presetId, Request("Commute", foreign))).IsSuccess);
        Assert.Null((await service.UpdateAsync(1, presetId, Request("Commute", null))).Preset!.BikeId);
    }

    [Fact]
    public async Task Update_KeepsRetiredBikeAlreadyOnPreset_ButRejectsNewRetiredBike()
    {
        using var db = CreateDbContext();
        var retired = await AddBikeAsync(db, 1, "OLDY", retired: true);
        var service = new RidePresetService(db);

        Assert.False((await service.CreateAsync(1, Request("a", retired))).IsSuccess);

        var presetId = (await service.CreateAsync(1, Request("a", null))).Preset!.PresetId;
        db.RidePresets.Single().BikeId = retired;
        await db.SaveChangesAsync();
        Assert.True((await service.UpdateAsync(1, presetId, Request("a", retired))).IsSuccess);
    }
}
