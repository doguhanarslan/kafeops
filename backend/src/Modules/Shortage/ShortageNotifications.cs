using System.Globalization;
using Core.Catalog;
using Core.Data;
using Core.Notifications;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;

namespace Modules.Shortage;

public class ShortageNotifications(AppDbContext db, BranchContext branch, PushNotifier push)
{
    private static readonly CultureInfo Turkish = CultureInfo.GetCultureInfo("tr-TR");

    /// <summary>Tells the branch's managers, except the one who reported it, that a product has run out.</summary>
    public async Task OutReportedAsync(Guid reportId, Guid actorId)
    {
        var report = await LoadAsync(reportId);
        var actorName = await db.Users.Where(u => u.Id == actorId).Select(u => u.FullName).SingleAsync();
        var managerIds = await db.Memberships
            .Where(m => m.Role == Role.Manager && m.Status == MembershipStatus.Active && m.UserId != actorId)
            .Select(m => m.UserId).ToListAsync();

        var quantity = report.Quantity.ToString("0.##", Turkish);
        await push.NotifyAsync(managerIds, Message(
            "shortage_out", reportId, $"Bitti: {report.ProductName}", $"{actorName} bildirdi · {quantity} {UnitLabel(report.Unit)}"));
    }

    /// <summary>Tells the reporter about the manager's decision, if they still work in the branch.</summary>
    public async Task DecidedAsync(Guid reportId, bool approved)
    {
        var report = await LoadAsync(reportId);
        if (!await db.Memberships.AnyAsync(m => m.UserId == report.ReportedById && m.Status == MembershipStatus.Active))
            return;

        await push.NotifyAsync([report.ReportedById], approved
            ? Message("shortage_approved", reportId, $"Onaylandı: {report.ProductName}", "Sipariş listesine eklendi.")
            : Message("shortage_rejected", reportId, $"Reddedildi: {report.ProductName}", "Müdür bildirimi reddetti."));
    }

    private sealed record ReportInfo(string ProductName, Unit Unit, decimal Quantity, Guid ReportedById);

    private Task<ReportInfo> LoadAsync(Guid id) => (
        from r in db.Set<ShortageReport>()
        where r.Id == id
        join p in db.Products on r.ProductId equals p.Id
        select new ReportInfo(p.Name, p.Unit, r.ApprovedQty ?? r.RequestedQty, r.ReportedById)).SingleAsync();

    private PushMessage Message(string type, Guid reportId, string title, string body) =>
        new(title, body, new Dictionary<string, string>
        {
            ["type"] = type,
            ["reportId"] = reportId.ToString(),
            ["branchId"] = branch.BranchId!.Value.ToString(),
        });

    private static string UnitLabel(Unit unit) => unit switch
    {
        Unit.Piece => "adet",
        Unit.Pack => "paket",
        Unit.Kilogram => "kg",
        Unit.Liter => "L",
        Unit.Case => "koli",
        Unit.Gram => "g",
        Unit.Milliliter => "ml",
        _ => throw new ArgumentOutOfRangeException(nameof(unit)),
    };
}
