using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using Api.Tenancy;
using Core.Catalog;
using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Modules.Waste;

namespace Api.Waste;

/// <summary>Without a unit the one of the product is used.</summary>
public sealed record RecordWasteRequest(
    [Required] Guid? ProductId,
    [Range(0.01, 99999)] decimal Quantity,
    [Required, EnumDataType(typeof(WasteReason))] WasteReason? Reason,
    [MaxLength(300)] string? Note = null,
    [EnumDataType(typeof(Unit))] Unit? Unit = null);

public sealed record WasteResponse(
    Guid Id, Guid ProductId, string ProductName, string Category, Unit Unit, decimal Quantity, WasteReason Reason,
    string? Note, string RecordedBy, DateTime RecordedAt);

public static class WasteEndpoints
{
    private const int MaxPeriodDays = 31;
    private static readonly TimeZoneInfo LocalTime = TimeZoneInfo.FindSystemTimeZoneById("Europe/Istanbul");

    public static void MapWasteEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapPost("/waste", Record).RequireBranch(Role.Staff, Role.Manager);
        app.MapGet("/waste", List).RequireBranch(Role.Manager, Role.Owner);
        app.MapDelete("/waste/{id:guid}", Delete).RequireBranch(Role.Manager);
    }

    private static async Task<IResult> Record(
        RecordWasteRequest request, ClaimsPrincipal principal, AppDbContext db, BranchContext current, CancellationToken ct)
    {
        var productUnit = await db.Products.Where(p => p.Id == request.ProductId && p.IsActive)
            .Select(p => (Unit?)p.Unit).SingleOrDefaultAsync(ct);
        if (productUnit is null)
            return Results.NotFound(new ApiError("product_not_found"));

        db.Add(new WasteEntry
        {
            BranchId = current.BranchId!.Value,
            ProductId = request.ProductId!.Value,
            Quantity = request.Quantity,
            Unit = request.Unit ?? productUnit.Value,
            Reason = request.Reason!.Value,
            Note = string.IsNullOrWhiteSpace(request.Note) ? null : request.Note.Trim(),
            RecordedById = principal.GetUserId(),
        });
        await db.SaveChangesAsync(ct);
        return Results.NoContent();
    }

    /// <summary>Everything recorded from one day to another (Turkish time), both included, newest first. At most a month.</summary>
    private static async Task<IResult> List(DateOnly from, DateOnly to, AppDbContext db, CancellationToken ct)
    {
        if (to < from || to.DayNumber - from.DayNumber >= MaxPeriodDays)
            return Results.BadRequest(new ApiError("invalid_period"));

        var start = TimeZoneInfo.ConvertTimeToUtc(from.ToDateTime(TimeOnly.MinValue), LocalTime);
        var end = TimeZoneInfo.ConvertTimeToUtc(to.AddDays(1).ToDateTime(TimeOnly.MinValue), LocalTime);
        return Results.Ok(await (
            from w in db.Set<WasteEntry>()
            where w.RecordedAt >= start && w.RecordedAt < end
            join p in db.Products on w.ProductId equals p.Id
            join u in db.Users on w.RecordedById equals u.Id
            orderby w.RecordedAt descending
            select new WasteResponse(
                w.Id, p.Id, p.Name, p.Category, w.Unit, w.Quantity, w.Reason, w.Note, u.FullName, w.RecordedAt))
            .ToListAsync(ct));
    }

    /// <summary>For entries made by mistake.</summary>
    private static async Task<IResult> Delete(Guid id, AppDbContext db, CancellationToken ct) =>
        await db.Set<WasteEntry>().Where(w => w.Id == id).ExecuteDeleteAsync(ct) == 1
            ? Results.NoContent()
            : Results.NotFound(new ApiError("waste_not_found"));
}
