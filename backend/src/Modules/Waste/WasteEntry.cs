using System.Text.Json.Serialization;
using Core.Catalog;
using Core.Tenancy;
using Core.Users;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Modules.Waste;

[JsonConverter(typeof(JsonStringEnumConverter<WasteReason>))]
public enum WasteReason { Expired, Spoiled, Broken, Mistake, Unsold, Other }

/// <summary>An amount of a product that was thrown away.</summary>
public class WasteEntry : IBranchScoped
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    public required Guid BranchId { get; init; }
    public required Guid ProductId { get; init; }
    public required decimal Quantity { get; init; }
    /// <summary>Picked for each entry: a product ordered by the pack can be wasted by the piece.</summary>
    public required Unit Unit { get; init; }
    public required WasteReason Reason { get; init; }
    public string? Note { get; init; }
    public required Guid RecordedById { get; init; }
    public DateTime RecordedAt { get; init; } = DateTime.UtcNow;
}

internal class WasteEntryConfiguration : IEntityTypeConfiguration<WasteEntry>
{
    public void Configure(EntityTypeBuilder<WasteEntry> builder)
    {
        builder.ToTable("WasteEntries");
        builder.Property(w => w.Quantity).HasPrecision(10, 2);
        builder.Property(w => w.Unit).HasConversion<string>().HasMaxLength(20);
        builder.Property(w => w.Reason).HasConversion<string>().HasMaxLength(20);
        builder.Property(w => w.Note).HasMaxLength(300);
        builder.HasIndex(w => new { w.BranchId, w.RecordedAt });

        builder.HasOne<Branch>().WithMany().HasForeignKey(w => w.BranchId);
        builder.HasOne<Product>().WithMany().HasForeignKey(w => w.ProductId).OnDelete(DeleteBehavior.Restrict);
        builder.HasOne<User>().WithMany().HasForeignKey(w => w.RecordedById).OnDelete(DeleteBehavior.Restrict);
    }
}
