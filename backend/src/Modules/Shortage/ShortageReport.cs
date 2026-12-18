using System.Text.Json.Serialization;
using Core.Catalog;
using Core.Tenancy;
using Core.Users;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Modules.Shortage;

[JsonConverter(typeof(JsonStringEnumConverter<ShortageLevel>))]
public enum ShortageLevel { Low, Out }

[JsonConverter(typeof(JsonStringEnumConverter<ShortageStatus>))]
public enum ShortageStatus { Reported, Approved, Ordered, Received, Rejected }

public class ShortageReport : IBranchScoped
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    public required Guid BranchId { get; init; }
    public required Guid ProductId { get; init; }
    public required ShortageLevel Level { get; set; }
    public required decimal RequestedQty { get; init; }
    public string? Note { get; init; }
    public ShortageStatus Status { get; set; } = ShortageStatus.Reported;

    public required Guid ReportedById { get; init; }
    public DateTime ReportedAt { get; init; } = DateTime.UtcNow;
    public decimal? ApprovedQty { get; set; }
    public Guid? ApprovedById { get; set; }
    public DateTime? ApprovedAt { get; set; }
    public DateTime? OrderedAt { get; set; }
    /// <summary>When it was received or rejected. Null means the report is open.</summary>
    public DateTime? ClosedAt { get; set; }
}

internal class ShortageReportConfiguration : IEntityTypeConfiguration<ShortageReport>
{
    public void Configure(EntityTypeBuilder<ShortageReport> builder)
    {
        builder.ToTable("ShortageReports");
        builder.Property(r => r.Level).HasConversion<string>().HasMaxLength(20);
        builder.Property(r => r.Status).HasConversion<string>().HasMaxLength(20);
        builder.Property(r => r.RequestedQty).HasPrecision(10, 2);
        builder.Property(r => r.ApprovedQty).HasPrecision(10, 2);
        builder.Property(r => r.Note).HasMaxLength(300);

        // Duplicate guard: at most one open report per product, even when two people report at once.
        builder.HasIndex(r => r.ProductId).IsUnique().HasFilter("\"ClosedAt\" IS NULL");
        builder.HasIndex(r => new { r.BranchId, r.ReportedAt });

        builder.HasOne<Branch>().WithMany().HasForeignKey(r => r.BranchId);
        builder.HasOne<Product>().WithMany().HasForeignKey(r => r.ProductId).OnDelete(DeleteBehavior.Restrict);
        builder.HasOne<User>().WithMany().HasForeignKey(r => r.ReportedById).OnDelete(DeleteBehavior.Restrict);
        builder.HasOne<User>().WithMany().HasForeignKey(r => r.ApprovedById).OnDelete(DeleteBehavior.Restrict);
    }
}
