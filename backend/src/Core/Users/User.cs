using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Core.Users;

public class User
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    /// <summary>Always stored via <see cref="NormalizeEmail"/>.</summary>
    public required string Email { get; set; }
    public required string FullName { get; set; }
    public string PasswordHash { get; set; } = "";
    public DateTime CreatedAt { get; init; } = DateTime.UtcNow;

    public static string NormalizeEmail(string email) => email.Trim().ToLowerInvariant();
}

internal class UserConfiguration : IEntityTypeConfiguration<User>
{
    public void Configure(EntityTypeBuilder<User> builder)
    {
        builder.Property(u => u.Email).HasMaxLength(254);
        builder.Property(u => u.FullName).HasMaxLength(100);
        builder.HasIndex(u => u.Email).IsUnique();
    }
}
