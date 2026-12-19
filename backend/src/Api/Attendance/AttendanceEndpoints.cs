using Api.Tenancy;
using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Modules.Attendance;
using Npgsql;

namespace Api.Attendance;

public sealed record AttendanceResponse(
    Guid MembershipId, string FullName, Role Role, EmploymentType EmploymentType, bool Worked);

/// <summary>Who worked on a day. A record of the past, not a schedule: future days are refused.</summary>
public static class AttendanceEndpoints
{
    private static readonly TimeZoneInfo LocalTime = TimeZoneInfo.FindSystemTimeZoneById("Europe/Istanbul");

    public static void MapAttendanceEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/attendance/{date}", List).RequireBranch(Role.Manager, Role.Owner);
        app.MapPut("/attendance/{date}/{membershipId:guid}", Mark).RequireBranch(Role.Manager);
        app.MapDelete("/attendance/{date}/{membershipId:guid}", Unmark).RequireBranch(Role.Manager);
    }

    /// <summary>The current team, plus people who worked that day but have left since.</summary>
    private static async Task<IResult> List(DateOnly date, AppDbContext db, CancellationToken ct) =>
        Results.Ok(await (
            from m in db.Memberships
            join u in db.Users on m.UserId equals u.Id
            let worked = db.Set<WorkedDay>().Any(d => d.MembershipId == m.Id && d.Date == date)
            where worked || (m.Status == MembershipStatus.Active && m.Role != Role.Owner)
            orderby u.FullName
            select new AttendanceResponse(m.Id, u.FullName, m.Role, m.EmploymentType, worked)).ToListAsync(ct));

    private static async Task<IResult> Mark(
        DateOnly date, Guid membershipId, AppDbContext db, BranchContext current, CancellationToken ct)
    {
        if (date > DateOnly.FromDateTime(TimeZoneInfo.ConvertTimeFromUtc(DateTime.UtcNow, LocalTime)))
            return Results.BadRequest(new ApiError("future_date"));
        if (!await db.Memberships.AnyAsync(
                m => m.Id == membershipId && m.Status == MembershipStatus.Active && m.Role != Role.Owner, ct))
            return Results.NotFound(new ApiError("member_not_found"));

        db.Add(new WorkedDay { BranchId = current.BranchId!.Value, MembershipId = membershipId, Date = date });
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            // Already marked, which is what was asked for.
        }
        return Results.NoContent();
    }

    private static async Task<IResult> Unmark(DateOnly date, Guid membershipId, AppDbContext db, CancellationToken ct)
    {
        await db.Set<WorkedDay>().Where(d => d.MembershipId == membershipId && d.Date == date).ExecuteDeleteAsync(ct);
        return Results.NoContent();
    }
}
