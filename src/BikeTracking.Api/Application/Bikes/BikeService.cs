using BikeTracking.Api.Contracts;
using BikeTracking.Api.Infrastructure.Persistence;
using BikeTracking.Api.Infrastructure.Persistence.Entities;
using Microsoft.EntityFrameworkCore;

namespace BikeTracking.Api.Application.Bikes;

public interface IBikeService
{
    Task<BikesResponse> ListAsync(long riderId, bool includeRetired, CancellationToken cancellationToken = default);

    Task<BikeDto?> GetAsync(long riderId, long bikeId, CancellationToken cancellationToken = default);

    Task<BikeResult<CreateBikeResponse>> CreateAsync(long riderId, UpsertBikeRequest request, CancellationToken cancellationToken = default);

    Task<BikeResult<BikeDto>> UpdateAsync(long riderId, long bikeId, UpsertBikeRequest request, CancellationToken cancellationToken = default);

    Task<BikeResult<long>> DeleteAsync(long riderId, long bikeId, CancellationToken cancellationToken = default);
}

public sealed class BikeService(BikeTrackingDbContext dbContext) : IBikeService
{
    public async Task<BikesResponse> ListAsync(long riderId, bool includeRetired, CancellationToken cancellationToken = default)
    {
        var bikes = await dbContext.Bikes.AsNoTracking()
            .Where(b => b.RiderId == riderId && (includeRetired || !b.IsRetired))
            .OrderBy(b => b.Name)
            .ToListAsync(cancellationToken);
        var totals = await LoadRideTotalsAsync(riderId, cancellationToken);

        // Most recent ride that has a bike; only offered as a default while that bike is active.
        var lastBikeId = await dbContext.Rides.AsNoTracking()
            .Where(r => r.RiderId == riderId && r.BikeId != null)
            .OrderByDescending(r => r.Id)
            .Select(r => r.BikeId)
            .FirstOrDefaultAsync(cancellationToken);
        var lastUsed = bikes.Any(b => b.BikeId == lastBikeId && !b.IsRetired) ? lastBikeId : null;

        return new BikesResponse([.. bikes.Select(b => ToDto(b, totals))], lastUsed);
    }

    public async Task<BikeDto?> GetAsync(long riderId, long bikeId, CancellationToken cancellationToken = default)
    {
        var bike = await dbContext.Bikes.AsNoTracking()
            .SingleOrDefaultAsync(b => b.BikeId == bikeId && b.RiderId == riderId, cancellationToken);
        return bike is null ? null : ToDto(bike, await LoadRideTotalsAsync(riderId, cancellationToken));
    }

    public async Task<BikeResult<CreateBikeResponse>> CreateAsync(long riderId, UpsertBikeRequest request, CancellationToken cancellationToken = default)
    {
        if (BikeRules.Validate(request) is { } message)
        {
            return BikeResult<CreateBikeResponse>.Failure(BikeCodes.ValidationFailed, message);
        }

        var code = BikeRules.NormalizeCode(request.BikeCode);
        if (await CodeTakenAsync(riderId, code, null, cancellationToken))
        {
            return BikeResult<CreateBikeResponse>.Failure(BikeCodes.DuplicateBikeCode, "You already have a bike with this ID.");
        }

        // Backfill only applies to the rider's very first bike, and runs in the same transaction.
        var isFirstBike = !await dbContext.Bikes.AnyAsync(b => b.RiderId == riderId, cancellationToken);
        await using var transaction = await dbContext.Database.BeginTransactionAsync(cancellationToken);

        var now = DateTime.UtcNow;
        var entity = new BikeEntity
        {
            RiderId = riderId,
            Name = request.Name.Trim(),
            BikeCode = code,
            SerialNumber = string.IsNullOrWhiteSpace(request.SerialNumber) ? null : request.SerialNumber.Trim(),
            StartingMiles = request.StartingMiles,
            IsRetired = request.IsRetired ?? false,
            CreatedAtUtc = now,
            UpdatedAtUtc = now,
        };
        dbContext.Bikes.Add(entity);
        await dbContext.SaveChangesAsync(cancellationToken);

        var assigned = 0;
        if (isFirstBike && request.AssignPastRides == true)
        {
            assigned = await dbContext.Rides
                .Where(r => r.RiderId == riderId && r.BikeId == null)
                .ExecuteUpdateAsync(s => s.SetProperty(r => r.BikeId, entity.BikeId), cancellationToken);
        }

        await transaction.CommitAsync(cancellationToken);

        var dto = await GetAsync(riderId, entity.BikeId, cancellationToken);
        return BikeResult<CreateBikeResponse>.Success(new CreateBikeResponse(dto!, assigned));
    }

    public async Task<BikeResult<BikeDto>> UpdateAsync(long riderId, long bikeId, UpsertBikeRequest request, CancellationToken cancellationToken = default)
    {
        var entity = await dbContext.Bikes.SingleOrDefaultAsync(b => b.BikeId == bikeId && b.RiderId == riderId, cancellationToken);
        if (entity is null)
        {
            return BikeResult<BikeDto>.Failure(BikeCodes.NotFound, "Bike was not found.");
        }

        if (BikeRules.Validate(request) is { } message)
        {
            return BikeResult<BikeDto>.Failure(BikeCodes.ValidationFailed, message);
        }

        var code = BikeRules.NormalizeCode(request.BikeCode);
        if (await CodeTakenAsync(riderId, code, bikeId, cancellationToken))
        {
            return BikeResult<BikeDto>.Failure(BikeCodes.DuplicateBikeCode, "You already have a bike with this ID.");
        }

        entity.Name = request.Name.Trim();
        entity.BikeCode = code;
        entity.SerialNumber = string.IsNullOrWhiteSpace(request.SerialNumber) ? null : request.SerialNumber.Trim();
        entity.StartingMiles = request.StartingMiles;
        entity.IsRetired = request.IsRetired ?? entity.IsRetired;
        entity.UpdatedAtUtc = DateTime.UtcNow;
        entity.Version++;
        await dbContext.SaveChangesAsync(cancellationToken);

        return BikeResult<BikeDto>.Success((await GetAsync(riderId, bikeId, cancellationToken))!);
    }

    public async Task<BikeResult<long>> DeleteAsync(long riderId, long bikeId, CancellationToken cancellationToken = default)
    {
        var entity = await dbContext.Bikes.SingleOrDefaultAsync(b => b.BikeId == bikeId && b.RiderId == riderId, cancellationToken);
        if (entity is null)
        {
            return BikeResult<long>.Failure(BikeCodes.NotFound, "Bike was not found.");
        }

        var referenced =
            await dbContext.Rides.AnyAsync(r => r.BikeId == bikeId, cancellationToken)
            || await dbContext.RidePresets.AnyAsync(p => p.BikeId == bikeId, cancellationToken)
            || await dbContext.ImportRows.AnyAsync(r => r.BikeId == bikeId, cancellationToken);
        if (referenced)
        {
            return BikeResult<long>.Failure(BikeCodes.BikeHasReferences, "This bike is used by rides, presets or imports. Retire it instead.");
        }

        dbContext.Bikes.Remove(entity);
        await dbContext.SaveChangesAsync(cancellationToken);
        return BikeResult<long>.Success(bikeId);
    }

    private Task<bool> CodeTakenAsync(long riderId, string code, long? exceptBikeId, CancellationToken cancellationToken) =>
        dbContext.Bikes.AnyAsync(b => b.RiderId == riderId && b.BikeCode == code && b.BikeId != exceptBikeId, cancellationToken);

    // shortcut: sums in memory because SQLite cannot SUM decimals in SQL; upgrade if riders reach 100k+ rides.
    private async Task<Dictionary<long, (decimal Miles, int Count)>> LoadRideTotalsAsync(long riderId, CancellationToken cancellationToken)
    {
        var rides = await dbContext.Rides.AsNoTracking()
            .Where(r => r.RiderId == riderId && r.BikeId != null)
            .Select(r => new { BikeId = r.BikeId!.Value, r.Miles })
            .ToListAsync(cancellationToken);
        return rides.GroupBy(r => r.BikeId).ToDictionary(g => g.Key, g => (g.Sum(r => r.Miles), g.Count()));
    }

    private static BikeDto ToDto(BikeEntity b, Dictionary<long, (decimal Miles, int Count)> totals)
    {
        var (miles, count) = totals.GetValueOrDefault(b.BikeId);
        return new BikeDto(b.BikeId, b.Name, b.BikeCode, b.SerialNumber, b.PicturePath is not null,
            b.StartingMiles, miles, b.StartingMiles + miles, count, b.IsRetired, b.Version);
    }
}

public sealed record BikeResult<T>(bool IsSuccess, T? Value, ErrorResponse? Error)
{
    public static BikeResult<T> Success(T value) => new(true, value, null);

    public static BikeResult<T> Failure(string code, string message) => new(false, default, new ErrorResponse(code, message));
}
