using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using Core.Data;
using Core.Users;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.JsonWebTokens;
using Npgsql;

namespace Api.Auth;

public sealed record RegisterRequest(
    [Required, EmailAddress, MaxLength(254)] string Email,
    [Required, MinLength(8), MaxLength(128)] string Password,
    [Required, MaxLength(100)] string FullName);

public sealed record LoginRequest([Required] string Email, [Required, MaxLength(128)] string Password);

public sealed record RefreshRequest([Required] string RefreshToken);

public sealed record ForgotPasswordRequest([Required, EmailAddress] string Email);

public sealed record MeResponse(Guid Id, string Email, string FullName);

public static class AuthEndpoints
{
    public static void MapAuthEndpoints(this IEndpointRouteBuilder app)
    {
        var auth = app.MapGroup("/auth").AllowAnonymous();
        auth.MapPost("/register", Register);
        auth.MapPost("/login", Login);
        auth.MapPost("/refresh", Refresh);
        auth.MapPost("/forgot-password", ForgotPassword);

        app.MapGet("/me", Me);
    }

    private static async Task<IResult> Register(
        RegisterRequest request, AppDbContext db, PasswordHasher<User> hasher, TokenService tokens, CancellationToken ct)
    {
        var user = new User { Email = User.NormalizeEmail(request.Email), FullName = request.FullName.Trim() };
        user.PasswordHash = hasher.HashPassword(user, request.Password);
        db.Users.Add(user);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            return Results.Conflict(new ApiError("email_taken"));
        }
        return Results.Ok(await tokens.IssueAsync(user.Id, ct));
    }

    private static async Task<IResult> Login(
        LoginRequest request, AppDbContext db, PasswordHasher<User> hasher, TokenService tokens, CancellationToken ct)
    {
        var email = User.NormalizeEmail(request.Email);
        var user = await db.Users.SingleOrDefaultAsync(u => u.Email == email, ct);
        if (user is null)
        {
            // Spend the same time as a real check so response time does not reveal which emails exist.
            hasher.HashPassword(null!, request.Password);
            return InvalidCredentials();
        }
        return hasher.VerifyHashedPassword(user, user.PasswordHash, request.Password) == PasswordVerificationResult.Failed
            ? InvalidCredentials()
            : Results.Ok(await tokens.IssueAsync(user.Id, ct));
    }

    private static async Task<IResult> Refresh(RefreshRequest request, TokenService tokens, CancellationToken ct) =>
        await tokens.RefreshAsync(request.RefreshToken, ct) is { } response
            ? Results.Ok(response)
            : Results.Json(new ApiError("invalid_refresh_token"), statusCode: StatusCodes.Status401Unauthorized);

    // Stub until an email provider is chosen. Same answer whether or not the email exists.
    private static IResult ForgotPassword(ForgotPasswordRequest request, ILoggerFactory loggers)
    {
        loggers.CreateLogger("Auth").LogWarning("Password reset requested, but no email provider is configured.");
        return Results.Accepted();
    }

    private static async Task<IResult> Me(ClaimsPrincipal principal, AppDbContext db, CancellationToken ct)
    {
        var userId = Guid.Parse(principal.FindFirstValue(JwtRegisteredClaimNames.Sub)!);
        var me = await db.Users.Where(u => u.Id == userId)
            .Select(u => new MeResponse(u.Id, u.Email, u.FullName))
            .SingleOrDefaultAsync(ct);
        return me is null ? Results.Unauthorized() : Results.Ok(me);
    }

    private static IResult InvalidCredentials() =>
        Results.Json(new ApiError("invalid_credentials"), statusCode: StatusCodes.Status401Unauthorized);
}
