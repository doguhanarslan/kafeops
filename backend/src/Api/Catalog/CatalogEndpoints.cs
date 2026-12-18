using System.ComponentModel.DataAnnotations;
using Api.Tenancy;
using Core.Catalog;
using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;

namespace Api.Catalog;

public sealed record ProductRequest(
    [Required, MaxLength(100)] string Name,
    [Required, MaxLength(50)] string Category,
    [Required, EnumDataType(typeof(Unit))] Unit? Unit,
    Guid? DefaultSupplierId,
    bool IsActive = true);

public sealed record ProductResponse(
    Guid Id, string Name, string Category, Unit Unit, Guid? DefaultSupplierId, bool IsActive)
{
    public static ProductResponse From(Product p) => new(p.Id, p.Name, p.Category, p.Unit, p.DefaultSupplierId, p.IsActive);
}

/// <summary>No supplier id clears the supplier of the given products.</summary>
public sealed record AssignSupplierRequest([Required, MaxLength(1000)] List<Guid> ProductIds, Guid? SupplierId);

public sealed record SupplierRequest(
    [Required, MaxLength(100)] string Name,
    [Required, EnumDataType(typeof(SupplierType))] SupplierType? Type,
    [MaxLength(30)] string? WhatsAppPhone);

public sealed record SupplierResponse(Guid Id, string Name, SupplierType Type, string? WhatsAppPhone)
{
    public static SupplierResponse From(Supplier s) => new(s.Id, s.Name, s.Type, s.WhatsAppPhone);
}

public static class CatalogEndpoints
{
    public static void MapCatalogEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/products", ListProducts).RequireBranch();

        var products = app.MapGroup("/products").RequireBranch(Role.Owner, Role.Manager);
        products.MapPost("", CreateProduct);
        products.MapPut("/{id:guid}", UpdateProduct);
        products.MapPost("/assign-supplier", AssignSupplier);

        var suppliers = app.MapGroup("/suppliers").RequireBranch(Role.Owner, Role.Manager);
        suppliers.MapGet("", ListSuppliers);
        suppliers.MapPost("", CreateSupplier);
        suppliers.MapPut("/{id:guid}", UpdateSupplier);
        suppliers.MapDelete("/{id:guid}", DeleteSupplier);
    }

    /// <summary>Includes inactive products; the app hides them where they cannot be picked.</summary>
    private static async Task<IResult> ListProducts(AppDbContext db, CancellationToken ct) =>
        Results.Ok((await db.Products.AsNoTracking().OrderBy(p => p.Category).ThenBy(p => p.Name).ToListAsync(ct))
            .Select(ProductResponse.From));

    private static async Task<IResult> CreateProduct(
        ProductRequest request, AppDbContext db, BranchContext current, CancellationToken ct)
    {
        var product = new Product
        {
            BranchId = current.BranchId!.Value,
            Name = request.Name.Trim(),
            Category = request.Category.Trim(),
            Unit = request.Unit!.Value,
        };
        db.Add(product);
        return await SaveProduct(product, request, db, ct);
    }

    private static async Task<IResult> UpdateProduct(Guid id, ProductRequest request, AppDbContext db, CancellationToken ct)
    {
        var product = await db.Products.SingleOrDefaultAsync(p => p.Id == id, ct);
        if (product is null)
            return Results.NotFound(new ApiError("product_not_found"));
        product.Name = request.Name.Trim();
        product.Category = request.Category.Trim();
        product.Unit = request.Unit!.Value;
        return await SaveProduct(product, request, db, ct);
    }

    private static async Task<IResult> AssignSupplier(AssignSupplierRequest request, AppDbContext db, CancellationToken ct)
    {
        if (request.SupplierId is { } supplierId && !await db.Suppliers.AnyAsync(s => s.Id == supplierId, ct))
            return Results.BadRequest(new ApiError("supplier_not_found"));
        await db.Products.Where(p => request.ProductIds.Contains(p.Id))
            .ExecuteUpdateAsync(s => s.SetProperty(p => p.DefaultSupplierId, request.SupplierId), ct);
        return Results.NoContent();
    }

    private static async Task<IResult> SaveProduct(Product product, ProductRequest request, AppDbContext db, CancellationToken ct)
    {
        // The branch filter makes another branch's supplier look missing here.
        if (request.DefaultSupplierId is { } supplierId && !await db.Suppliers.AnyAsync(s => s.Id == supplierId, ct))
            return Results.BadRequest(new ApiError("supplier_not_found"));
        product.DefaultSupplierId = request.DefaultSupplierId;
        product.IsActive = request.IsActive;
        return await TrySave(db, ct) ?? Results.Ok(ProductResponse.From(product));
    }

    private static async Task<IResult> ListSuppliers(AppDbContext db, CancellationToken ct) =>
        Results.Ok((await db.Suppliers.AsNoTracking().OrderBy(s => s.Name).ToListAsync(ct)).Select(SupplierResponse.From));

    private static async Task<IResult> CreateSupplier(
        SupplierRequest request, AppDbContext db, BranchContext current, CancellationToken ct)
    {
        if (!TryGetPhone(request, out var phone))
            return Results.BadRequest(new ApiError("invalid_phone"));
        var supplier = new Supplier
        {
            BranchId = current.BranchId!.Value,
            Name = request.Name.Trim(),
            Type = request.Type!.Value,
            WhatsAppPhone = phone,
        };
        db.Add(supplier);
        return await TrySave(db, ct) ?? Results.Ok(SupplierResponse.From(supplier));
    }

    private static async Task<IResult> UpdateSupplier(Guid id, SupplierRequest request, AppDbContext db, CancellationToken ct)
    {
        if (!TryGetPhone(request, out var phone))
            return Results.BadRequest(new ApiError("invalid_phone"));
        var supplier = await db.Suppliers.SingleOrDefaultAsync(s => s.Id == id, ct);
        if (supplier is null)
            return SupplierNotFound();
        supplier.Name = request.Name.Trim();
        supplier.Type = request.Type!.Value;
        supplier.WhatsAppPhone = phone;
        return await TrySave(db, ct) ?? Results.Ok(SupplierResponse.From(supplier));
    }

    /// <summary>Products of a deleted supplier stay, with no supplier set.</summary>
    private static async Task<IResult> DeleteSupplier(Guid id, AppDbContext db, CancellationToken ct) =>
        await db.Suppliers.Where(s => s.Id == id).ExecuteDeleteAsync(ct) == 1 ? Results.NoContent() : SupplierNotFound();

    private static IResult SupplierNotFound() => Results.NotFound(new ApiError("supplier_not_found"));

    private static bool TryGetPhone(SupplierRequest request, out string? phone)
    {
        phone = string.IsNullOrWhiteSpace(request.WhatsAppPhone) ? null : Supplier.NormalizePhone(request.WhatsAppPhone);
        return phone is not null || string.IsNullOrWhiteSpace(request.WhatsAppPhone);
    }

    /// <summary>Null when saved, otherwise the error to return.</summary>
    private static async Task<IResult?> TrySave(AppDbContext db, CancellationToken ct)
    {
        try
        {
            await db.SaveChangesAsync(ct);
            return null;
        }
        catch (DbUpdateException e) when (e.IsUniqueViolation())
        {
            return Results.Conflict(new ApiError("name_taken"));
        }
    }
}
