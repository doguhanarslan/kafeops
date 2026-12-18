using System.Security.Claims;
using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.JsonWebTokens;

namespace Api.Tenancy;

public static class BranchAccess
{
    public const string Header = "X-Branch-Id";

    public static Guid GetUserId(this ClaimsPrincipal principal) =>
        Guid.Parse(principal.FindFirstValue(JwtRegisteredClaimNames.Sub)!);

    /// <summary>
    /// Requires an active membership in the branch named by the X-Branch-Id header, checked in the database on
    /// every request so that removing a member takes effect immediately. No roles listed means any role.
    /// </summary>
    public static TBuilder RequireBranch<TBuilder>(this TBuilder builder, params Role[] roles)
        where TBuilder : IEndpointConventionBuilder =>
        builder.AddEndpointFilter(async (context, next) =>
        {
            var http = context.HttpContext;
            if (!Guid.TryParse(http.Request.Headers[Header], out var branchId))
                return Results.BadRequest(new ApiError("branch_required"));

            // Entered before the lookup so the query filter applies to it; nothing else has run yet.
            var current = http.RequestServices.GetRequiredService<BranchContext>();
            current.BranchId = branchId;
            var userId = http.User.GetUserId();
            var role = await http.RequestServices.GetRequiredService<AppDbContext>().Memberships
                .Where(m => m.UserId == userId && m.Status == MembershipStatus.Active)
                .Select(m => (Role?)m.Role)
                .SingleOrDefaultAsync(http.RequestAborted);

            if (role is null)
                return Forbidden("no_branch_access");
            if (roles.Length > 0 && !roles.Contains(role.Value))
                return Forbidden("role_not_allowed");

            current.Role = role;
            return await next(context);
        });

    private static IResult Forbidden(string code) =>
        Results.Json(new ApiError(code), statusCode: StatusCodes.Status403Forbidden);
}
