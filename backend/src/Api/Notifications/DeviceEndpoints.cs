using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using Api.Tenancy;
using Core.Data;
using Core.Notifications;
using Microsoft.EntityFrameworkCore;

namespace Api.Notifications;

public sealed record DeviceRequest([Required, MaxLength(200)] string Fid);

public static class DeviceEndpoints
{
    public static void MapDeviceEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapPost("/devices", Register);
        app.MapPost("/devices/unregister", Unregister);
    }

    /// <summary>Called after login and whenever Firebase changes the installation ID. Takes the phone over from a previous user.</summary>
    private static async Task<IResult> Register(
        DeviceRequest request, ClaimsPrincipal principal, AppDbContext db, CancellationToken ct)
    {
        var userId = principal.GetUserId();
        if (await TakeOver() == 1)
            return Results.NoContent();
        db.Add(new Device { UserId = userId, Fid = request.Fid });
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.IsUniqueViolation())
        {
            await TakeOver();
        }
        return Results.NoContent();

        Task<int> TakeOver() => db.Devices.Where(d => d.Fid == request.Fid)
            .ExecuteUpdateAsync(s => s.SetProperty(d => d.UserId, userId), ct);
    }

    /// <summary>Called on logout so the phone stops receiving this user's notifications.</summary>
    private static async Task<IResult> Unregister(
        DeviceRequest request, ClaimsPrincipal principal, AppDbContext db, CancellationToken ct)
    {
        var userId = principal.GetUserId();
        await db.Devices.Where(d => d.Fid == request.Fid && d.UserId == userId).ExecuteDeleteAsync(ct);
        return Results.NoContent();
    }
}
