using System.Text.Json.Serialization;
using Core.Users;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Core.Tenancy;

[JsonConverter(typeof(JsonStringEnumConverter<Role>))]
public enum Role { Staff, Manager, Owner }

[JsonConverter(typeof(JsonStringEnumConverter<MembershipStatus>))]
public enum MembershipStatus { Pending, Active, Rejected, Removed }

[JsonConverter(typeof(JsonStringEnumConverter<EmploymentType>))]
public enum EmploymentType { FullTime, PartTime }

public class Membership : IBranchScoped
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    public required Guid UserId { get; init; }
    public required Guid BranchId { get; init; }
    public required Role Role { get; set; }
    public required MembershipStatus Status { get; set; }
    public EmploymentType EmploymentType { get; set; }
    public DateTime CreatedAt { get; init; } = DateTime.UtcNow;
}

internal class MembershipConfiguration : IEntityTypeConfiguration<Membership>
{
    public void Configure(EntityTypeBuilder<Membership> builder)
    {
        builder.Property(m => m.Role).HasConversion<string>().HasMaxLength(20);
        builder.Property(m => m.Status).HasConversion<string>().HasMaxLength(20);
        builder.Property(m => m.EmploymentType).HasConversion<string>().HasMaxLength(20).HasDefaultValue(EmploymentType.FullTime);
        builder.HasIndex(m => new { m.UserId, m.BranchId }).IsUnique();
        builder.HasOne<User>().WithMany().HasForeignKey(m => m.UserId);
        builder.HasOne<Branch>().WithMany().HasForeignKey(m => m.BranchId);
    }
}
