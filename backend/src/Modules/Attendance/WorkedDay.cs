using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Modules.Attendance;

/// <summary>A member worked on this day. No row means they did not.</summary>
public class WorkedDay : IBranchScoped
{
    public required Guid BranchId { get; init; }
    public required Guid MembershipId { get; init; }
    public required DateOnly Date { get; init; }
}

internal class WorkedDayConfiguration : IEntityTypeConfiguration<WorkedDay>
{
    public void Configure(EntityTypeBuilder<WorkedDay> builder)
    {
        builder.ToTable("WorkedDays");
        builder.HasKey(d => new { d.MembershipId, d.Date });
        builder.HasIndex(d => new { d.BranchId, d.Date });
        builder.HasOne<Membership>().WithMany().HasForeignKey(d => d.MembershipId);
        builder.HasOne<Branch>().WithMany().HasForeignKey(d => d.BranchId);
    }
}
