using BikeTracking.Api.Application.Bikes;
using BikeTracking.Api.Contracts;
using BikeTracking.Api.Infrastructure.Persistence;
using BikeTracking.Api.Infrastructure.Security;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace BikeTracking.Api.Endpoints;

public static class BikesEndpoints
{
    private const long MaxPictureSizeBytes = 5L * 1024 * 1024;
    private const string PictureMessage = "Picture must be JPEG, PNG or WEBP and cannot exceed 5 MB.";
    private static readonly HashSet<string> AllowedPictureTypes = ["image/jpeg", "image/png", "image/webp"];

    public static IEndpointRouteBuilder MapBikesEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var group = endpoints.MapGroup("/api/bikes").RequireAuthorization();

        group.MapGet("", GetBikes).WithName("GetBikes");
        group.MapGet("/{bikeId:long}", GetBike).WithName("GetBike");
        group.MapPost("", PostBike).WithName("CreateBike");
        group.MapPut("/{bikeId:long}", PutBike).WithName("UpdateBike");
        group.MapDelete("/{bikeId:long}", DeleteBike).WithName("DeleteBike");
        group.MapPut("/{bikeId:long}/picture", PutPicture).WithName("PutBikePicture").DisableAntiforgery();
        group.MapGet("/{bikeId:long}/picture", GetPicture).WithName("GetBikePicture");
        group.MapDelete("/{bikeId:long}/picture", DeletePicture).WithName("DeleteBikePicture");

        return endpoints;
    }

    private static async Task<IResult> GetBikes(HttpContext context, IBikeService service, [FromQuery] bool includeRetired = false, CancellationToken ct = default) =>
        context.User.TryGetRiderId(out var riderId)
            ? Results.Ok(await service.ListAsync(riderId, includeRetired, ct))
            : Results.Unauthorized();

    private static async Task<IResult> GetBike(long bikeId, HttpContext context, IBikeService service, CancellationToken ct)
    {
        if (!context.User.TryGetRiderId(out var riderId)) return Results.Unauthorized();
        var bike = await service.GetAsync(riderId, bikeId, ct);
        return bike is null ? NotFound() : Results.Ok(bike);
    }

    private static async Task<IResult> PostBike(UpsertBikeRequest request, HttpContext context, IBikeService service, CancellationToken ct)
    {
        if (!context.User.TryGetRiderId(out var riderId)) return Results.Unauthorized();
        var result = await service.CreateAsync(riderId, request, ct);
        return result.IsSuccess
            ? Results.Created($"/api/bikes/{result.Value!.Bike.BikeId}", result.Value)
            : ToError(result.Error!);
    }

    private static async Task<IResult> PutBike(long bikeId, UpsertBikeRequest request, HttpContext context, IBikeService service, CancellationToken ct)
    {
        if (!context.User.TryGetRiderId(out var riderId)) return Results.Unauthorized();
        var result = await service.UpdateAsync(riderId, bikeId, request, ct);
        return result.IsSuccess ? Results.Ok(result.Value) : ToError(result.Error!);
    }

    private static async Task<IResult> DeleteBike(long bikeId, HttpContext context, IBikeService service, BikeTrackingDbContext db, IBikePictureStorage storage, CancellationToken ct)
    {
        if (!context.User.TryGetRiderId(out var riderId)) return Results.Unauthorized();
        var picturePath = await db.Bikes.AsNoTracking()
            .Where(b => b.BikeId == bikeId && b.RiderId == riderId)
            .Select(b => b.PicturePath)
            .SingleOrDefaultAsync(ct);
        var result = await service.DeleteAsync(riderId, bikeId, ct);
        if (!result.IsSuccess) return ToError(result.Error!);
        if (picturePath is not null) await storage.DeleteAsync(picturePath);
        return Results.NoContent();
    }

    private static async Task<IResult> PutPicture(long bikeId, HttpContext context, BikeTrackingDbContext db, IBikePictureStorage storage, CancellationToken ct)
    {
        if (!context.User.TryGetRiderId(out var riderId)) return Results.Unauthorized();
        var bike = await db.Bikes.SingleOrDefaultAsync(b => b.BikeId == bikeId && b.RiderId == riderId, ct);
        if (bike is null) return NotFound();

        var form = await context.Request.ReadFormAsync(ct);
        var picture = form.Files.GetFile("picture");
        if (picture is null || !AllowedPictureTypes.Contains(picture.ContentType))
        {
            return Results.BadRequest(new ErrorResponse(BikeCodes.UnsupportedPicture, PictureMessage));
        }
        if (picture.Length > MaxPictureSizeBytes)
        {
            return Results.Json(new ErrorResponse(BikeCodes.UnsupportedPicture, PictureMessage), statusCode: StatusCodes.Status413PayloadTooLarge);
        }

        var previous = bike.PicturePath;
        await using var stream = picture.OpenReadStream();
        bike.PicturePath = await storage.SaveAsync(riderId, bikeId, picture.FileName, stream);
        bike.UpdatedAtUtc = DateTime.UtcNow;
        await db.SaveChangesAsync(ct);
        if (previous is not null) await storage.DeleteAsync(previous);
        return Results.NoContent();
    }

    private static async Task<IResult> GetPicture(long bikeId, HttpContext context, BikeTrackingDbContext db, IBikePictureStorage storage, CancellationToken ct)
    {
        if (!context.User.TryGetRiderId(out var riderId)) return Results.Unauthorized();
        var path = await db.Bikes.AsNoTracking()
            .Where(b => b.BikeId == bikeId && b.RiderId == riderId)
            .Select(b => b.PicturePath)
            .SingleOrDefaultAsync(ct);
        if (path is null) return NotFound();

        try
        {
            var contentType = Path.GetExtension(path).ToLowerInvariant() switch
            {
                ".png" => "image/png",
                ".webp" => "image/webp",
                _ => "image/jpeg",
            };
            return Results.File(await storage.GetAsync(path), contentType);
        }
        catch (FileNotFoundException)
        {
            return NotFound();
        }
    }

    private static async Task<IResult> DeletePicture(long bikeId, HttpContext context, BikeTrackingDbContext db, IBikePictureStorage storage, CancellationToken ct)
    {
        if (!context.User.TryGetRiderId(out var riderId)) return Results.Unauthorized();
        var bike = await db.Bikes.SingleOrDefaultAsync(b => b.BikeId == bikeId && b.RiderId == riderId, ct);
        if (bike is null) return NotFound();
        if (bike.PicturePath is not null)
        {
            await storage.DeleteAsync(bike.PicturePath);
            bike.PicturePath = null;
            bike.UpdatedAtUtc = DateTime.UtcNow;
            await db.SaveChangesAsync(ct);
        }
        return Results.NoContent();
    }

    private static IResult NotFound() =>
        Results.NotFound(new ErrorResponse(BikeCodes.NotFound, "Bike was not found."));

    private static IResult ToError(ErrorResponse error) => error.Code switch
    {
        BikeCodes.NotFound => Results.NotFound(error),
        BikeCodes.DuplicateBikeCode or BikeCodes.BikeHasReferences => Results.Conflict(error),
        _ => Results.BadRequest(error),
    };
}
