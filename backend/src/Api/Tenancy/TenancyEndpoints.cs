using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using Core.Catalog;
using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;

namespace Api.Tenancy;

public sealed record CreateOrganizationRequest(
    [Required, MaxLength(100)] string OrganizationName,
    [Required, MaxLength(100)] string BranchName);

public sealed record CreateOrganizationResponse(Guid OrganizationId, Guid BranchId, string JoinCode);

public sealed record JoinRequest([Required, MaxLength(20)] string JoinCode, [Required] Role? Role);

public sealed record MembershipResponse(
    Guid BranchId, string OrganizationName, string BranchName, Role Role, MembershipStatus Status);

public sealed record JoinCodeResponse(string JoinCode);

public static class TenancyEndpoints
{
    public static void MapTenancyEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapPost("/organizations", CreateOrganization);
        app.MapGet("/memberships", ListMyMemberships);
        app.MapPost("/memberships/join", Join);

        var joinCode = app.MapGroup("/branch/join-code").RequireBranch(Role.Owner, Role.Manager);
        joinCode.MapGet("", GetJoinCode);
        joinCode.MapPost("/regenerate", RegenerateJoinCode);
    }

    private static async Task<IResult> CreateOrganization(
        CreateOrganizationRequest request, ClaimsPrincipal principal, AppDbContext db, BranchContext current, CancellationToken ct)
    {
        var organization = new Organization { Name = request.OrganizationName.Trim() };
        var branch = new Branch { OrganizationId = organization.Id, Name = request.BranchName.Trim() };
        current.BranchId = branch.Id;
        db.AddRange(organization, branch, new Membership
        {
            UserId = principal.GetUserId(),
            BranchId = branch.Id,
            Role = Role.Owner,
            Status = MembershipStatus.Active,
        });
        db.Products.AddRange(CatalogTemplate.CreateProducts(branch.Id));
        await db.SaveChangesAsync(ct);
        return Results.Ok(new CreateOrganizationResponse(organization.Id, branch.Id, branch.JoinCode));
    }

    /// <summary>The caller's own memberships in every branch; the app picks the active branch from these.</summary>
    private static async Task<IResult> ListMyMemberships(ClaimsPrincipal principal, AppDbContext db, CancellationToken ct)
    {
        var userId = principal.GetUserId();
        // Crosses branches on purpose: restricted to the caller's own rows instead.
        var memberships = await db.Memberships.IgnoreQueryFilters()
            .Where(m => m.UserId == userId && (m.Status == MembershipStatus.Active || m.Status == MembershipStatus.Pending))
            .Join(db.Branches, m => m.BranchId, b => b.Id, (m, b) => new { m, b })
            .Join(db.Organizations, x => x.b.OrganizationId, o => o.Id, (x, o) => new { x.m, x.b, o })
            .OrderBy(x => x.b.Name)
            .Select(x => new MembershipResponse(x.b.Id, x.o.Name, x.b.Name, x.m.Role, x.m.Status))
            .ToListAsync(ct);
        return Results.Ok(memberships);
    }

    private static async Task<IResult> Join(
        JoinRequest request, ClaimsPrincipal principal, AppDbContext db, BranchContext current, CancellationToken ct)
    {
        if (request.Role is not (Role.Staff or Role.Manager))
            return Results.BadRequest(new ApiError("role_not_allowed"));

        var code = Branch.NormalizeJoinCode(request.JoinCode);
        var branch = await db.Branches.SingleOrDefaultAsync(b => b.JoinCode == code, ct);
        if (branch is null)
            return Results.NotFound(new ApiError("invalid_join_code"));

        current.BranchId = branch.Id;
        var userId = principal.GetUserId();
        var membership = await db.Memberships.SingleOrDefaultAsync(m => m.UserId == userId, ct);
        if (membership is { Status: MembershipStatus.Active or MembershipStatus.Pending })
            return AlreadyMember();

        if (membership is null)
        {
            db.Add(new Membership
            {
                UserId = userId,
                BranchId = branch.Id,
                Role = request.Role.Value,
                Status = MembershipStatus.Pending,
            });
        }
        else
        {
            // Rejected or removed earlier: they may ask again, and need approval again.
            membership.Role = request.Role.Value;
            membership.Status = MembershipStatus.Pending;
        }

        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.IsUniqueViolation())
        {
            return AlreadyMember();
        }
        var organizationName = await db.Organizations
            .Where(o => o.Id == branch.OrganizationId).Select(o => o.Name).SingleAsync(ct);
        return Results.Ok(new MembershipResponse(
            branch.Id, organizationName, branch.Name, request.Role.Value, MembershipStatus.Pending));
    }

    private static async Task<IResult> GetJoinCode(AppDbContext db, BranchContext current, CancellationToken ct) =>
        Results.Ok(new JoinCodeResponse(
            await db.Branches.Where(b => b.Id == current.BranchId).Select(b => b.JoinCode).SingleAsync(ct)));

    private static async Task<IResult> RegenerateJoinCode(AppDbContext db, BranchContext current, CancellationToken ct)
    {
        var branch = await db.Branches.SingleAsync(b => b.Id == current.BranchId, ct);
        branch.JoinCode = Branch.NewJoinCode();
        await db.SaveChangesAsync(ct);
        return Results.Ok(new JoinCodeResponse(branch.JoinCode));
    }

    private static IResult AlreadyMember() => Results.Conflict(new ApiError("already_member"));
}
