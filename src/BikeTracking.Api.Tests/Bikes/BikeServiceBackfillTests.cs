using BikeTracking.Api.Application.Bikes;
using BikeTracking.Api.Contracts;
using Microsoft.EntityFrameworkCore;

namespace BikeTracking.Api.Tests.Bikes;

public sealed class BikeServiceBackfillTests : IDisposable
{
    private readonly BikeTestDb _db = new();
    private BikeService Service => new(_db.Context);

    public void Dispose() => _db.Dispose();

    private static UpsertBikeRequest Req(string code, bool? assign) => new(code, code, null, 0m, null, assign);

    [Fact]
    public async Task FirstBike_WithAssign_AssignsOnlyNullBikeRides_AndReportsCount()
    {
        var rider = await _db.AddRiderAsync("a");
        var other = await _db.AddRiderAsync("b");
        for (var i = 0; i < 20; i++) await _db.AddRideAsync(rider, 1m);
        await _db.AddRideAsync(other, 7m);

        var result = await Service.CreateAsync(rider, Req("COMM", true));

        Assert.Equal(20, result.Value!.AssignedRideCount);
        var bikeId = result.Value.Bike.BikeId;
        Assert.Equal(20, await _db.Context.Rides.CountAsync(r => r.RiderId == rider && r.BikeId == bikeId));
        Assert.Null((await _db.Context.Rides.SingleAsync(r => r.RiderId == other)).BikeId);
        Assert.Equal(20m, result.Value.Bike.TotalMiles); // each ride counted once
    }

    [Fact]
    public async Task FirstBike_WithoutAssign_LeavesRidesUnassigned()
    {
        var rider = await _db.AddRiderAsync("a");
        await _db.AddRideAsync(rider, 3m);

        var result = await Service.CreateAsync(rider, Req("COMM", false));

        Assert.Equal(0, result.Value!.AssignedRideCount);
        Assert.Null((await _db.Context.Rides.SingleAsync()).BikeId);
    }

    [Fact]
    public async Task SecondBike_IgnoresAssignFlag()
    {
        var rider = await _db.AddRiderAsync("a");
        await Service.CreateAsync(rider, Req("AAAA", false));
        await _db.AddRideAsync(rider, 3m);

        var result = await Service.CreateAsync(rider, Req("BBBB", true));

        Assert.Equal(0, result.Value!.AssignedRideCount);
        Assert.Null((await _db.Context.Rides.SingleAsync()).BikeId);
    }

    [Fact]
    public async Task FailedCreate_DoesNotAssignAnyRides()
    {
        var rider = await _db.AddRiderAsync("a");
        await _db.AddRideAsync(rider, 3m);

        var result = await Service.CreateAsync(rider, Req("AB1C", true));

        Assert.False(result.IsSuccess);
        Assert.Null((await _db.Context.Rides.SingleAsync()).BikeId);
    }
}
