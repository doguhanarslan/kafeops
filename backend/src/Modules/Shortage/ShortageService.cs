using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace Modules.Shortage;

public enum ReportOutcome { Created, Upgraded, Duplicate, ProductNotFound }

/// <summary>
/// State changes of a shortage report. Every transition is a single conditional UPDATE, so two people acting
/// at once cannot overwrite each other; false means the report was not in the expected state.
/// </summary>
public class ShortageService(AppDbContext db, BranchContext branch)
{
    private DbSet<ShortageReport> Reports => db.Set<ShortageReport>();

    /// <summary>Returns the id of the new report, or of the open one that already covers the product.</summary>
    public async Task<(ReportOutcome Outcome, Guid ReportId)> ReportAsync(
        Guid userId, Guid productId, ShortageLevel level, decimal quantity, string? note, CancellationToken ct)
    {
        if (!await db.Products.AnyAsync(p => p.Id == productId && p.IsActive, ct))
            return (ReportOutcome.ProductNotFound, default);

        while (true)
        {
            var openId = await Reports.Where(r => r.ProductId == productId && r.ClosedAt == null)
                .Select(r => (Guid?)r.Id).SingleOrDefaultAsync(ct);
            if (openId is not null)
            {
                var upgraded = level == ShortageLevel.Out && await Reports
                    .Where(r => r.Id == openId && r.ClosedAt == null && r.Level == ShortageLevel.Low)
                    .ExecuteUpdateAsync(s => s.SetProperty(r => r.Level, ShortageLevel.Out), ct) == 1;
                return (upgraded ? ReportOutcome.Upgraded : ReportOutcome.Duplicate, openId.Value);
            }

            var report = new ShortageReport
            {
                BranchId = branch.BranchId!.Value,
                ProductId = productId,
                Level = level,
                RequestedQty = quantity,
                Note = string.IsNullOrWhiteSpace(note) ? null : note.Trim(),
                ReportedById = userId,
            };
            if (branch.Role == Role.Manager)
            {
                report.Status = ShortageStatus.Approved;
                report.ApprovedQty = quantity;
                report.ApprovedById = userId;
                report.ApprovedAt = report.ReportedAt;
            }
            db.Add(report);
            try
            {
                await db.SaveChangesAsync(ct);
                return (ReportOutcome.Created, report.Id);
            }
            catch (DbUpdateException e) when (e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
            {
                // Someone else reported the product in between; go around and treat theirs as the open report.
                db.ChangeTracker.Clear();
            }
        }
    }

    public async Task<bool> ApproveAsync(Guid id, Guid userId, decimal? quantity, CancellationToken ct)
    {
        var now = DateTime.UtcNow;
        return await Reports.Where(r => r.Id == id && r.Status == ShortageStatus.Reported)
            .ExecuteUpdateAsync(s => s
                .SetProperty(r => r.Status, ShortageStatus.Approved)
                .SetProperty(r => r.ApprovedQty, r => quantity ?? r.RequestedQty)
                .SetProperty(r => r.ApprovedById, userId)
                .SetProperty(r => r.ApprovedAt, now), ct) == 1;
    }

    public Task<bool> RejectAsync(Guid id, CancellationToken ct) =>
        CloseAsync(id, ShortageStatus.Reported, ShortageStatus.Rejected, ct);

    public Task<bool> ReceiveAsync(Guid id, CancellationToken ct) =>
        CloseAsync(id, ShortageStatus.Ordered, ShortageStatus.Received, ct);

    /// <summary>Marks the approved ones among the given reports as ordered and returns how many there were.</summary>
    public Task<int> MarkOrderedAsync(List<Guid> ids, CancellationToken ct)
    {
        var now = DateTime.UtcNow;
        return Reports.Where(r => ids.Contains(r.Id) && r.Status == ShortageStatus.Approved)
            .ExecuteUpdateAsync(s => s
                .SetProperty(r => r.Status, ShortageStatus.Ordered)
                .SetProperty(r => r.OrderedAt, now), ct);
    }

    private async Task<bool> CloseAsync(Guid id, ShortageStatus from, ShortageStatus to, CancellationToken ct)
    {
        var now = DateTime.UtcNow;
        return await Reports.Where(r => r.Id == id && r.Status == from)
            .ExecuteUpdateAsync(s => s
                .SetProperty(r => r.Status, to)
                .SetProperty(r => r.ClosedAt, now), ct) == 1;
    }
}
