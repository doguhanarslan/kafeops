using Core.Users;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Core.Notifications;

/// <summary>A phone that receives push for the user logged in on it. One phone belongs to one user at a time.</summary>
public class Device
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    public required Guid UserId { get; set; }
    /// <summary>Firebase Installation ID, which replaces the deprecated FCM registration token.</summary>
    public required string Fid { get; init; }
}

internal class DeviceConfiguration : IEntityTypeConfiguration<Device>
{
    public void Configure(EntityTypeBuilder<Device> builder)
    {
        builder.Property(d => d.Fid).HasMaxLength(200);
        builder.HasIndex(d => d.Fid).IsUnique();
        builder.HasOne<User>().WithMany().HasForeignKey(d => d.UserId);
    }
}
