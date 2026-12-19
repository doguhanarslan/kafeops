using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using Api.Tenancy;
using Core.Catalog;
using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Modules.Shortage;

namespace Api.Shortages;

public sealed record ReportShortageRequest(
    [Required] Guid? ProductId,
    [Required, EnumDataType(typeof(ShortageLevel))] ShortageLevel? Level,
    [Range(0.01, 99999)] decimal Quantity = 1,
    [MaxLength(300)] string? Note = null);

/// <summary>Quantity is only sent when the manager changes it.</summary>
public sealed record ApproveShortageRequest([Range(0.01, 99999)] decimal? Quantity);

public sealed record MarkOrderedRequest([Required, MaxLength(500)] List<Guid> Ids);

public sealed record MarkOrderedResponse(int Count);

public sealed record ShortageResponse(
    Guid Id, Guid ProductId, string ProductName, Unit Unit, ShortageLevel Level, ShortageStatus Status,
    decimal RequestedQty, decimal? ApprovedQty, string? Note, string ReportedBy, DateTime ReportedAt,
    DateTime? ApprovedAt, DateTime? OrderedAt, DateTime? ClosedAt);

public sealed record DuplicateShortageError(string Code, ShortageResponse Report);

public sealed record OrderGroup(
    Guid? SupplierId, string? SupplierName, SupplierType? SupplierType, string? WhatsAppPhone, List<OrderItem> Items);

public sealed record OrderItem(Guid ReportId, string ProductName, Unit Unit, decimal Quantity, ShortageLevel Level);

public sealed record SummaryResponse(int ReportCount, double? AverageHoursToClose, List<SummaryProduct> TopProducts);

public sealed record SummaryProduct(Guid ProductId, string ProductName, int ReportCount, int OutCount);

public static class ShortageEndpoints
{
    private const int HistoryPageSize = 50;
    private const int TopProductCount = 10;
    private const int FrequentProductCount = 12;
    private const int FrequentDays = 90;
    private static readonly TimeZoneInfo LocalTime = TimeZoneInfo.FindSystemTimeZoneById("Europe/Istanbul");

    public static void MapShortageEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/shortages", ListOpen).RequireBranch();
        app.MapGet("/shortages/frequent", Frequent).RequireBranch();
        app.MapPost("/shortages", Report).RequireBranch(Role.Staff, Role.Manager);

        var read = app.MapGroup("/shortages").RequireBranch(Role.Manager, Role.Owner);
        read.MapGet("/history", History);
        read.MapGet("/order-list", OrderList);
        read.MapGet("/summary", Summary);

        var manage = app.MapGroup("/shortages").RequireBranch(Role.Manager);
        manage.MapPost("/{id:guid}/approve", Approve);
        manage.MapPost("/{id:guid}/reject", Reject);
        manage.MapPost("/mark-ordered", MarkOrdered);
        manage.MapPost("/{id:guid}/receive", Receive);
    }

    private static async Task<IResult> Report(
        ReportShortageRequest request, ClaimsPrincipal principal, ShortageService service, ShortageNotifications notifications,
        AppDbContext db, CancellationToken ct)
    {
        var (outcome, id) = await service.ReportAsync(
            principal.GetUserId(), request.ProductId!.Value, request.Level!.Value, request.Quantity, request.Note, ct);
        if (outcome == ReportOutcome.ProductNotFound)
            return Results.NotFound(new ApiError("product_not_found"));
        if (outcome != ReportOutcome.Duplicate && request.Level == ShortageLevel.Out)
            await notifications.OutReportedAsync(id, principal.GetUserId());

        var report = await Project(db, db.Set<ShortageReport>().Where(r => r.Id == id)).SingleAsync(ct);
        return outcome == ReportOutcome.Duplicate
            ? Results.Conflict(new DuplicateShortageError("already_reported", report))
            : Results.Ok(report);
    }

    private static async Task<IResult> ListOpen(AppDbContext db, CancellationToken ct) =>
        Results.Ok(await Project(db, db.Set<ShortageReport>().Where(r => r.ClosedAt == null).OrderByDescending(r => r.ReportedAt))
            .ToListAsync(ct));

    /// <summary>Ids of the most reported products lately, most frequent first: the shortcuts on the report screen.</summary>
    private static async Task<IResult> Frequent(AppDbContext db, CancellationToken ct)
    {
        var since = DateTime.UtcNow.AddDays(-FrequentDays);
        return Results.Ok(await db.Set<ShortageReport>()
            .Where(r => r.ReportedAt >= since && r.Status != ShortageStatus.Rejected)
            .GroupBy(r => r.ProductId)
            .OrderByDescending(g => g.Count()).ThenBy(g => g.Key)
            .Select(g => g.Key)
            .Take(FrequentProductCount).ToListAsync(ct));
    }

    /// <summary>Closed reports, newest first. For the next page pass the last ClosedAt as "before".</summary>
    private static async Task<IResult> History(DateTimeOffset? before, AppDbContext db, CancellationToken ct)
    {
        var limit = (before ?? DateTimeOffset.UtcNow.AddDays(1)).UtcDateTime;
        return Results.Ok(await Project(db, db.Set<ShortageReport>()
            .Where(r => r.ClosedAt != null && r.ClosedAt < limit)
            .OrderByDescending(r => r.ClosedAt)
            .Take(HistoryPageSize)).ToListAsync(ct));
    }

    /// <summary>Approved, not yet ordered items by supplier. Products without a supplier come as the last group.</summary>
    private static async Task<IResult> OrderList(AppDbContext db, CancellationToken ct)
    {
        var rows = await (
            from r in db.Set<ShortageReport>()
            where r.Status == ShortageStatus.Approved
            join p in db.Products on r.ProductId equals p.Id
            join s in db.Suppliers on p.DefaultSupplierId equals s.Id into suppliers
            from s in suppliers.DefaultIfEmpty()
            orderby p.Name
            select new { Supplier = s, Item = new OrderItem(r.Id, p.Name, p.Unit, r.ApprovedQty!.Value, r.Level) })
            .AsNoTracking().ToListAsync(ct);

        return Results.Ok(rows
            .GroupBy(x => x.Supplier?.Id)
            .Select(g => (g.First().Supplier, Items: g.Select(x => x.Item).ToList()))
            .OrderBy(g => g.Supplier is null).ThenBy(g => g.Supplier?.Name)
            .Select(g => new OrderGroup(
                g.Supplier?.Id, g.Supplier?.Name, g.Supplier?.Type, g.Supplier?.WhatsAppPhone, g.Items)));
    }

    /// <summary>Reports made in the given month (Turkish time). Rejected ones were not real shortages and are left out.</summary>
    private static async Task<IResult> Summary(
        [Range(2020, 2100)] int year, [Range(1, 12)] int month, AppDbContext db, CancellationToken ct)
    {
        var firstDay = new DateTime(year, month, 1);
        var start = TimeZoneInfo.ConvertTimeToUtc(firstDay, LocalTime);
        var end = TimeZoneInfo.ConvertTimeToUtc(firstDay.AddMonths(1), LocalTime);
        var rows = await (
            from r in db.Set<ShortageReport>()
            where r.ReportedAt >= start && r.ReportedAt < end && r.Status != ShortageStatus.Rejected
            join p in db.Products on r.ProductId equals p.Id
            select new { r.ProductId, p.Name, r.Level, r.ReportedAt, r.ClosedAt }).ToListAsync(ct);

        return Results.Ok(new SummaryResponse(
            rows.Count,
            rows.Average(r => (r.ClosedAt - r.ReportedAt)?.TotalHours),
            rows.GroupBy(r => (r.ProductId, r.Name))
                .Select(g => new SummaryProduct(
                    g.Key.ProductId, g.Key.Name, g.Count(), g.Count(r => r.Level == ShortageLevel.Out)))
                .OrderByDescending(p => p.ReportCount).ThenByDescending(p => p.OutCount).ThenBy(p => p.ProductName)
                .Take(TopProductCount).ToList()));
    }

    private static async Task<IResult> Approve(
        Guid id, ApproveShortageRequest request, ClaimsPrincipal principal, ShortageService service,
        ShortageNotifications notifications, AppDbContext db, CancellationToken ct)
    {
        var changed = await service.ApproveAsync(id, principal.GetUserId(), request.Quantity, ct);
        if (changed)
            await notifications.DecidedAsync(id, approved: true);
        return await TransitionResult(changed, id, db, ct);
    }

    private static async Task<IResult> Reject(
        Guid id, ShortageService service, ShortageNotifications notifications, AppDbContext db, CancellationToken ct)
    {
        var changed = await service.RejectAsync(id, ct);
        if (changed)
            await notifications.DecidedAsync(id, approved: false);
        return await TransitionResult(changed, id, db, ct);
    }

    private static async Task<IResult> Receive(Guid id, ShortageService service, AppDbContext db, CancellationToken ct) =>
        await TransitionResult(await service.ReceiveAsync(id, ct), id, db, ct);

    private static async Task<IResult> MarkOrdered(MarkOrderedRequest request, ShortageService service, CancellationToken ct) =>
        Results.Ok(new MarkOrderedResponse(await service.MarkOrderedAsync(request.Ids, ct)));

    private static async Task<IResult> TransitionResult(bool changed, Guid id, AppDbContext db, CancellationToken ct)
    {
        if (changed)
            return Results.NoContent();
        return await db.Set<ShortageReport>().AnyAsync(r => r.Id == id, ct)
            ? Results.Conflict(new ApiError("status_changed"))
            : Results.NotFound(new ApiError("report_not_found"));
    }

    private static IQueryable<ShortageResponse> Project(AppDbContext db, IQueryable<ShortageReport> reports) =>
        reports.Select(r => new ShortageResponse(
            r.Id, r.ProductId,
            db.Products.Where(p => p.Id == r.ProductId).Select(p => p.Name).Single(),
            db.Products.Where(p => p.Id == r.ProductId).Select(p => p.Unit).Single(),
            r.Level, r.Status, r.RequestedQty, r.ApprovedQty, r.Note,
            db.Users.Where(u => u.Id == r.ReportedById).Select(u => u.FullName).Single(),
            r.ReportedAt, r.ApprovedAt, r.OrderedAt, r.ClosedAt));
}
