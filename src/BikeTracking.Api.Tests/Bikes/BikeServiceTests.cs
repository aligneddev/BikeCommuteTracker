using BikeTracking.Api.Application.Bikes;
using BikeTracking.Api.Contracts;
using BikeTracking.Api.Infrastructure.Persistence.Entities;
using Microsoft.EntityFrameworkCore;

namespace BikeTracking.Api.Tests.Bikes;

public sealed class BikeServiceTests : IDisposable
{
    private readonly BikeTestDb _db = new();
    private BikeService Service => new(_db.Context);

    public void Dispose() => _db.Dispose();

    private static UpsertBikeRequest Req(string code = "COMM", string name = "Commuter", decimal start = 0m, bool? retired = null, bool? assign = null) =>
        new(name, code, null, start, retired, assign);

    [Fact]
    public async Task Create_NormalizesCodeAndSetsTimestampsAndVersion()
    {
        var rider = await _db.AddRiderAsync("a");

        var result = await Service.CreateAsync(rider, Req("comm", start: 100m));

        Assert.True(result.IsSuccess);
        var bike = result.Value!.Bike;
        Assert.Equal("COMM", bike.BikeCode);
        Assert.Equal(100m, bike.TotalMiles);
        Assert.Equal(1, bike.Version);
        var entity = await _db.Context.Bikes.SingleAsync();
        Assert.NotEqual(default, entity.CreatedAtUtc);
        Assert.NotEqual(default, entity.UpdatedAtUtc);
    }

    [Fact]
    public async Task Create_InvalidCode_ReturnsValidationFailed()
    {
        var rider = await _db.AddRiderAsync("a");

        var result = await Service.CreateAsync(rider, Req("AB1C"));

        Assert.False(result.IsSuccess);
        Assert.Equal(BikeCodes.ValidationFailed, result.Error!.Code);
    }

    [Fact]
    public async Task Create_DuplicateCode_IsCaseInsensitive()
    {
        var rider = await _db.AddRiderAsync("a");
        await Service.CreateAsync(rider, Req("COMM"));

        var result = await Service.CreateAsync(rider, Req("comm", "Other"));

        Assert.Equal(BikeCodes.DuplicateBikeCode, result.Error!.Code);
    }

    [Fact]
    public async Task Create_SameCodeForDifferentRiders_IsAllowed()
    {
        var a = await _db.AddRiderAsync("a");
        var b = await _db.AddRiderAsync("b");
        await Service.CreateAsync(a, Req("COMM"));

        var result = await Service.CreateAsync(b, Req("COMM"));

        Assert.True(result.IsSuccess);
    }

    [Fact]
    public async Task Get_OtherRidersBike_ReturnsNull()
    {
        var a = await _db.AddRiderAsync("a");
        var b = await _db.AddRiderAsync("b");
        var created = (await Service.CreateAsync(a, Req())).Value!.Bike;

        Assert.Null(await Service.GetAsync(b, created.BikeId));
    }

    [Fact]
    public async Task Totals_FollowRideCreateEditAndDelete()
    {
        var rider = await _db.AddRiderAsync("a");
        var bike1 = (await Service.CreateAsync(rider, Req("AAAA", start: 100m))).Value!.Bike;
        var bike2 = (await Service.CreateAsync(rider, Req("BBBB"))).Value!.Bike;
        var rideId = await _db.AddRideAsync(rider, 10m, bike1.BikeId);

        Assert.Equal(110m, (await Service.GetAsync(rider, bike1.BikeId))!.TotalMiles);

        var ride = await _db.Context.Rides.SingleAsync(r => r.Id == rideId);
        ride.BikeId = bike2.BikeId;
        await _db.Context.SaveChangesAsync();
        Assert.Equal(100m, (await Service.GetAsync(rider, bike1.BikeId))!.TotalMiles);
        Assert.Equal(10m, (await Service.GetAsync(rider, bike2.BikeId))!.TotalMiles);

        _db.Context.Rides.Remove(ride);
        await _db.Context.SaveChangesAsync();
        var after = (await Service.GetAsync(rider, bike2.BikeId))!;
        Assert.Equal(0m, after.TotalMiles);
        Assert.Equal(0, after.RideCount);
    }

    [Fact]
    public async Task Update_ChangesFieldsAndBumpsVersion()
    {
        var rider = await _db.AddRiderAsync("a");
        var bike = (await Service.CreateAsync(rider, Req())).Value!.Bike;

        var result = await Service.UpdateAsync(rider, bike.BikeId, Req("ROAD", "Roadie", 5m));

        Assert.True(result.IsSuccess);
        Assert.Equal("ROAD", result.Value!.BikeCode);
        Assert.Equal("Roadie", result.Value.Name);
        Assert.Equal(2, result.Value.Version);
    }

    [Fact]
    public async Task Update_ToExistingCode_ReturnsDuplicate()
    {
        var rider = await _db.AddRiderAsync("a");
        await Service.CreateAsync(rider, Req("AAAA"));
        var second = (await Service.CreateAsync(rider, Req("BBBB", "Two"))).Value!.Bike;

        var result = await Service.UpdateAsync(rider, second.BikeId, Req("aaaa", "Two"));

        Assert.Equal(BikeCodes.DuplicateBikeCode, result.Error!.Code);
    }

    [Fact]
    public async Task Update_UnknownBike_ReturnsNotFound()
    {
        var rider = await _db.AddRiderAsync("a");

        var result = await Service.UpdateAsync(rider, 999, Req());

        Assert.Equal(BikeCodes.NotFound, result.Error!.Code);
    }

    [Fact]
    public async Task RetireAndUnretire_ViaUpdate_AndListHidesRetiredByDefault()
    {
        var rider = await _db.AddRiderAsync("a");
        var bike = (await Service.CreateAsync(rider, Req())).Value!.Bike;

        await Service.UpdateAsync(rider, bike.BikeId, Req(retired: true));
        Assert.Empty((await Service.ListAsync(rider, includeRetired: false)).Bikes);
        Assert.Single((await Service.ListAsync(rider, includeRetired: true)).Bikes);

        await Service.UpdateAsync(rider, bike.BikeId, Req(retired: false));
        Assert.Single((await Service.ListAsync(rider, includeRetired: false)).Bikes);
    }

    [Fact]
    public async Task Delete_BlockedWhenReferencedByRide()
    {
        var rider = await _db.AddRiderAsync("a");
        var bike = (await Service.CreateAsync(rider, Req())).Value!.Bike;
        await _db.AddRideAsync(rider, 5m, bike.BikeId);

        var result = await Service.DeleteAsync(rider, bike.BikeId);

        Assert.Equal(BikeCodes.BikeHasReferences, result.Error!.Code);
        Assert.Single(_db.Context.Bikes);
    }

    [Fact]
    public async Task Delete_BlockedWhenReferencedByPreset()
    {
        var rider = await _db.AddRiderAsync("a");
        var bike = (await Service.CreateAsync(rider, Req())).Value!.Bike;
        _db.Context.RidePresets.Add(new RidePresetEntity
        {
            RiderId = rider, Name = "p", PrimaryDirection = "SW", PeriodTag = "morning",
            ExactStartTimeLocal = new TimeOnly(8, 0), DurationMinutes = 30, Miles = 5m,
            BikeId = bike.BikeId, CreatedAtUtc = DateTime.UtcNow, UpdatedAtUtc = DateTime.UtcNow,
        });
        await _db.Context.SaveChangesAsync();

        var result = await Service.DeleteAsync(rider, bike.BikeId);

        Assert.Equal(BikeCodes.BikeHasReferences, result.Error!.Code);
    }

    [Fact]
    public async Task Delete_AllowedWhenUnreferenced()
    {
        var rider = await _db.AddRiderAsync("a");
        var bike = (await Service.CreateAsync(rider, Req())).Value!.Bike;

        var result = await Service.DeleteAsync(rider, bike.BikeId);

        Assert.True(result.IsSuccess);
        Assert.Empty(_db.Context.Bikes);
    }

    [Fact]
    public async Task List_ReturnsLastUsedBikeId_FromMostRecentRideWithActiveBike()
    {
        var rider = await _db.AddRiderAsync("a");
        var a = (await Service.CreateAsync(rider, Req("AAAA"))).Value!.Bike;
        var b = (await Service.CreateAsync(rider, Req("BBBB", "Two"))).Value!.Bike;
        await _db.AddRideAsync(rider, 5m, a.BikeId);
        await Task.Delay(5);
        await _db.AddRideAsync(rider, 5m, b.BikeId);

        Assert.Equal(b.BikeId, (await Service.ListAsync(rider, false)).LastUsedBikeId);

        await Service.UpdateAsync(rider, b.BikeId, Req("BBBB", "Two", retired: true));
        Assert.Null((await Service.ListAsync(rider, false)).LastUsedBikeId);
    }
}
