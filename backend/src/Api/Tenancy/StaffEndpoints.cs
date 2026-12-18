using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;

namespace Api.Tenancy;

public sealed record StaffMemberResponse(
    Guid MembershipId, string FullName, string Email, Role Role, MembershipStatus Status, DateTime RequestedAt);

public static class StaffEndpoints
{
    public static void MapStaffEndpoints(this IEndpointRouteBuilder app)
    {
        var staff = app.MapGroup("/staff").RequireBranch(Role.Manager, Role.Owner);
        staff.MapGet("", List);
        staff.MapPost("/{id:guid}/approve", (Guid id, AppDbContext db, BranchContext current, CancellationToken ct) =>
            ChangeStatus(id, MembershipStatus.Pending, MembershipStatus.Active, db, current, ct));
        staff.MapPost("/{id:guid}/reject", (Guid id, AppDbContext db, BranchContext current, CancellationToken ct) =>
            ChangeStatus(id, MembershipStatus.Pending, MembershipStatus.Rejected, db, current, ct));
        staff.MapPost("/{id:guid}/remove", (Guid id, AppDbContext db, BranchContext current, CancellationToken ct) =>
            ChangeStatus(id, MembershipStatus.Active, MembershipStatus.Removed, db, current, ct));
    }

    private static async Task<IResult> List(AppDbContext db, CancellationToken ct) =>
        Results.Ok(await db.Memberships
            .Where(m => m.Status == MembershipStatus.Pending || m.Status == MembershipStatus.Active)
            .Join(db.Users, m => m.UserId, u => u.Id, (m, u) => new { m, u })
            .OrderBy(x => x.u.FullName)
            .Select(x => new StaffMemberResponse(x.m.Id, x.u.FullName, x.u.Email, x.m.Role, x.m.Status, x.m.CreatedAt))
            .ToListAsync(ct));

    private static async Task<IResult> ChangeStatus(
        Guid id, MembershipStatus from, MembershipStatus to, AppDbContext db, BranchContext current, CancellationToken ct)
    {
        // Managers decide on staff, owners decide on managers. Nobody can act on an owner.
        var manages = current.Role == Role.Owner ? Role.Manager : Role.Staff;

        // Single conditional UPDATE, so two people deciding at once cannot overwrite each other.
        var updated = await db.Memberships
            .Where(m => m.Id == id && m.Role == manages && m.Status == from)
            .ExecuteUpdateAsync(s => s.SetProperty(m => m.Status, to), ct);
        if (updated == 1)
            return Results.NoContent();

        var role = await db.Memberships.Where(m => m.Id == id).Select(m => (Role?)m.Role).SingleOrDefaultAsync(ct);
        if (role is null)
            return Results.NotFound(new ApiError("member_not_found"));
        return role != manages
            ? Results.Json(new ApiError("role_not_allowed"), statusCode: StatusCodes.Status403Forbidden)
            : Results.Conflict(new ApiError("status_changed"));
    }
}
