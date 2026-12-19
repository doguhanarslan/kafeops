using System.Text.Json.Serialization;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Core.Catalog;

[JsonConverter(typeof(JsonStringEnumConverter<Unit>))]
public enum Unit { Piece, Pack, Kilogram, Liter, Case, Gram, Milliliter }

/// <summary>Never deleted, only deactivated, so that past reports keep their product.</summary>
public class Product : IBranchScoped
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    public required Guid BranchId { get; init; }
    public required string Name { get; set; }
    public required string Category { get; set; }
    public required Unit Unit { get; set; }
    public Guid? DefaultSupplierId { get; set; }
    public bool IsActive { get; set; } = true;
}

internal class ProductConfiguration : IEntityTypeConfiguration<Product>
{
    public void Configure(EntityTypeBuilder<Product> builder)
    {
        builder.Property(p => p.Name).HasMaxLength(100);
        builder.Property(p => p.Category).HasMaxLength(50);
        builder.Property(p => p.Unit).HasConversion<string>().HasMaxLength(20);
        builder.HasIndex(p => new { p.BranchId, p.Name }).IsUnique();
        builder.HasOne<Branch>().WithMany().HasForeignKey(p => p.BranchId);
        builder.HasOne<Supplier>().WithMany().HasForeignKey(p => p.DefaultSupplierId).OnDelete(DeleteBehavior.SetNull);
    }
}
