using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Core.Data;
using Core.Users;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace Api.Auth;

public sealed record TokenResponse(string AccessToken, DateTime AccessTokenExpiresAt, string RefreshToken);

public class TokenService(AppDbContext db, SymmetricSecurityKey signingKey)
{
    // Deliberately not the product name: changing it would invalidate every issued token.
    public const string Issuer = "branch-ops-api";

    private static readonly TimeSpan AccessLifetime = TimeSpan.FromMinutes(15);
    private static readonly TimeSpan RefreshLifetime = TimeSpan.FromDays(60);

    public async Task<TokenResponse> IssueAsync(Guid userId, CancellationToken ct)
    {
        var now = DateTime.UtcNow;
        var accessExpiresAt = now.Add(AccessLifetime);
        var accessToken = new JsonWebTokenHandler().CreateToken(new SecurityTokenDescriptor
        {
            Issuer = Issuer,
            Audience = Issuer,
            Subject = new ClaimsIdentity([new Claim(JwtRegisteredClaimNames.Sub, userId.ToString())]),
            IssuedAt = now,
            NotBefore = now,
            Expires = accessExpiresAt,
            SigningCredentials = new SigningCredentials(signingKey, SecurityAlgorithms.HmacSha256),
        });

        var refreshToken = Base64UrlEncoder.Encode(RandomNumberGenerator.GetBytes(32));
        db.RefreshTokens.Add(new RefreshToken
        {
            UserId = userId,
            TokenHash = Hash(refreshToken),
            ExpiresAt = now.Add(RefreshLifetime),
        });
        await db.SaveChangesAsync(ct);

        return new TokenResponse(accessToken, accessExpiresAt, refreshToken);
    }

    /// <summary>Exchanges a refresh token for a new pair. Each refresh token works once; null if not usable.</summary>
    public async Task<TokenResponse?> RefreshAsync(string refreshToken, CancellationToken ct)
    {
        var hash = Hash(refreshToken);
        var now = DateTime.UtcNow;
        var usable = db.RefreshTokens.Where(t => t.TokenHash == hash && t.RevokedAt == null && t.ExpiresAt > now);

        var userId = await usable.Select(t => (Guid?)t.UserId).SingleOrDefaultAsync(ct);
        if (userId is null)
            return null;

        // Single conditional UPDATE, so two concurrent refreshes cannot both succeed.
        var revoked = await usable.ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now), ct);
        return revoked == 1 ? await IssueAsync(userId.Value, ct) : null;
    }

    private static string Hash(string token) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));
}
