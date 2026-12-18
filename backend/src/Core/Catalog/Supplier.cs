using System.Text.Json.Serialization;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Core.Catalog;

[JsonConverter(typeof(JsonStringEnumConverter<SupplierType>))]
public enum SupplierType { HQ, External }

public class Supplier : IBranchScoped
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    public required Guid BranchId { get; init; }
    public required string Name { get; set; }
    public required SupplierType Type { get; set; }
    /// <summary>International digits without "+", as WhatsApp links expect. See <see cref="NormalizePhone"/>.</summary>
    public string? WhatsAppPhone { get; set; }

    /// <summary>Turns "0532 123 45 67" or "+90 532..." into "90532..."; null if it cannot be a phone number.</summary>
    public static string? NormalizePhone(string phone)
    {
        var digits = string.Concat(phone.Where(char.IsAsciiDigit));
        if (digits.StartsWith("00"))
            digits = digits[2..];
        else if (digits.Length == 11 && digits[0] == '0')
            digits = "90" + digits[1..];
        else if (digits.Length == 10 && !phone.Contains('+'))
            digits = "90" + digits;
        return digits.Length is >= 11 and <= 15 && digits[0] != '0' ? digits : null;
    }
}

internal class SupplierConfiguration : IEntityTypeConfiguration<Supplier>
{
    public void Configure(EntityTypeBuilder<Supplier> builder)
    {
        builder.Property(s => s.Name).HasMaxLength(100);
        builder.Property(s => s.Type).HasConversion<string>().HasMaxLength(20);
        builder.Property(s => s.WhatsAppPhone).HasMaxLength(15);
        builder.HasIndex(s => new { s.BranchId, s.Name }).IsUnique();
        builder.HasOne<Branch>().WithMany().HasForeignKey(s => s.BranchId);
    }
}
