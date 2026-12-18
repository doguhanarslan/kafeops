using System.Security.Cryptography;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Core.Tenancy;

public class Organization
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    public required string Name { get; set; }
    public DateTime CreatedAt { get; init; } = DateTime.UtcNow;
}

public class Branch
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    public required Guid OrganizationId { get; init; }
    public required string Name { get; set; }
    public string JoinCode { get; set; } = NewJoinCode();
    public DateTime CreatedAt { get; init; } = DateTime.UtcNow;

    // No 0/O or 1/I: codes are read aloud and typed by hand.
    public static string NewJoinCode() => RandomNumberGenerator.GetString("ABCDEFGHJKLMNPQRSTUVWXYZ23456789", 8);

    public static string NormalizeJoinCode(string code) => code.Trim().ToUpperInvariant();
}

internal class OrganizationConfiguration : IEntityTypeConfiguration<Organization>
{
    public void Configure(EntityTypeBuilder<Organization> builder) =>
        builder.Property(o => o.Name).HasMaxLength(100);
}

internal class BranchConfiguration : IEntityTypeConfiguration<Branch>
{
    public void Configure(EntityTypeBuilder<Branch> builder)
    {
        builder.Property(b => b.Name).HasMaxLength(100);
        builder.Property(b => b.JoinCode).HasMaxLength(8);
        builder.HasIndex(b => b.JoinCode).IsUnique();
        builder.HasOne<Organization>().WithMany().HasForeignKey(b => b.OrganizationId);
    }
}
