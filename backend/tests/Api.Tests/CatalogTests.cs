using System.Net;
using System.Net.Http.Json;
using Api.Catalog;
using Api.Tenancy;
using Core.Catalog;
using Core.Tenancy;

namespace Api.Tests;

public class CatalogTests(TestApp app) : IClassFixture<TestApp>
{
    private static async Task<List<ProductResponse>> ProductsAsync(HttpClient client) =>
        await (await client.GetAsync("/products")).ReadAsync<List<ProductResponse>>();

    private static async Task<SupplierResponse> AddSupplierAsync(HttpClient client, string? phone = null) =>
        await (await client.PostAsJsonAsync("/suppliers", new SupplierRequest("Sütçü", SupplierType.External, phone)))
            .ReadAsync<SupplierResponse>();

    private static ProductRequest Edit(ProductResponse p, Guid? supplierId = null, bool isActive = true) =>
        new(p.Name, p.Category, p.Unit, supplierId, isActive);

    [Fact]
    public async Task New_branch_starts_with_the_template()
    {
        var (owner, _) = await app.NewOwnerAsync();

        var products = await ProductsAsync(owner);

        Assert.Equal(118, products.Count);
        Assert.Equal(9, products.Select(p => p.Category).Distinct().Count());
        Assert.All(products, p => Assert.True(p.IsActive));
        Assert.Equal(Unit.Liter, products.Single(p => p.Name == "Süt").Unit);
    }

    [Fact]
    public async Task Product_can_be_created_edited_and_deactivated()
    {
        var (owner, _) = await app.NewOwnerAsync();
        var supplier = await AddSupplierAsync(owner);
        var request = new ProductRequest(" Yulaf Sütü ", "Soğuk İçecekler", Unit.Liter, supplier.Id);

        var created = await (await owner.PostAsJsonAsync("/products", request)).ReadAsync<ProductResponse>();
        (await owner.PutAsJsonAsync($"/products/{created.Id}", Edit(created, supplier.Id, isActive: false))).EnsureSuccessStatusCode();

        Assert.Equal(new ProductResponse(created.Id, "Yulaf Sütü", "Soğuk İçecekler", Unit.Liter, supplier.Id, false),
            (await ProductsAsync(owner)).Single(p => p.Id == created.Id));
        Assert.Equal(HttpStatusCode.Conflict, (await owner.PostAsJsonAsync("/products", request)).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest,
            (await owner.PostAsJsonAsync("/products", request with { Name = "X", Unit = (Unit)99 })).StatusCode);
    }

    [Fact]
    public async Task Staff_can_read_products_but_not_change_the_catalog()
    {
        var (owner, branch) = await app.NewOwnerAsync();
        var manager = await app.NewPendingAsync(branch, Role.Manager);
        await ApproveAsync(owner, Role.Manager);
        var staff = await app.NewPendingAsync(branch, Role.Staff);
        Assert.Equal(HttpStatusCode.Forbidden, (await staff.GetAsync("/products")).StatusCode);
        await ApproveAsync(manager, Role.Staff);

        var product = (await ProductsAsync(staff))[0];

        Assert.Equal(HttpStatusCode.Forbidden, (await staff.PutAsJsonAsync($"/products/{product.Id}", Edit(product))).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await staff.GetAsync("/suppliers")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await manager.PutAsJsonAsync($"/products/{product.Id}", Edit(product))).StatusCode);

        static async Task ApproveAsync(HttpClient client, Role role)
        {
            var members = await (await client.GetAsync("/staff")).ReadAsync<List<StaffMemberResponse>>();
            var id = members.Single(m => m.Role == role && m.Status == MembershipStatus.Pending).MembershipId;
            (await client.PostAsync($"/staff/{id}/approve", null)).EnsureSuccessStatusCode();
        }
    }

    [Fact]
    public async Task Deleting_a_supplier_keeps_its_products()
    {
        var (owner, _) = await app.NewOwnerAsync();
        var supplier = await AddSupplierAsync(owner);
        var product = (await ProductsAsync(owner))[0];
        (await owner.PutAsJsonAsync($"/products/{product.Id}", Edit(product, supplier.Id))).EnsureSuccessStatusCode();

        Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"/suppliers/{supplier.Id}")).StatusCode);

        Assert.Null((await ProductsAsync(owner)).Single(p => p.Id == product.Id).DefaultSupplierId);
        Assert.Empty(await (await owner.GetAsync("/suppliers")).ReadAsync<List<SupplierResponse>>());
    }

    [Fact]
    public async Task Other_branches_catalog_cannot_be_used()
    {
        var (owner, _) = await app.NewOwnerAsync();
        var (other, _) = await app.NewOwnerAsync();
        var otherSupplier = await AddSupplierAsync(other);
        var otherProduct = (await ProductsAsync(other))[0];
        var product = (await ProductsAsync(owner))[0];

        Assert.Equal(HttpStatusCode.BadRequest,
            (await owner.PutAsJsonAsync($"/products/{product.Id}", Edit(product, otherSupplier.Id))).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound,
            (await owner.PutAsJsonAsync($"/products/{otherProduct.Id}", Edit(otherProduct))).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await owner.DeleteAsync($"/suppliers/{otherSupplier.Id}")).StatusCode);
        Assert.Single(await (await other.GetAsync("/suppliers")).ReadAsync<List<SupplierResponse>>());
    }

    [Fact]
    public async Task Supplier_can_be_assigned_to_many_products_of_the_own_branch()
    {
        var (owner, _) = await app.NewOwnerAsync();
        var (other, _) = await app.NewOwnerAsync();
        var supplier = await AddSupplierAsync(owner);
        var otherSupplier = await AddSupplierAsync(other);
        var ids = (await ProductsAsync(owner)).Take(3).Select(p => p.Id).ToList();
        var otherId = (await ProductsAsync(other))[0].Id;

        Assert.Equal(HttpStatusCode.NoContent, await AssignAsync([.. ids, otherId], supplier.Id));
        Assert.Equal(ids.Order(), (await ProductsAsync(owner)).Where(p => p.DefaultSupplierId == supplier.Id).Select(p => p.Id).Order());
        Assert.All(await ProductsAsync(other), p => Assert.Null(p.DefaultSupplierId));

        Assert.Equal(HttpStatusCode.BadRequest, await AssignAsync(ids, otherSupplier.Id));
        Assert.Equal(HttpStatusCode.NoContent, await AssignAsync(ids, null));
        Assert.All(await ProductsAsync(owner), p => Assert.Null(p.DefaultSupplierId));

        async Task<HttpStatusCode> AssignAsync(List<Guid> productIds, Guid? supplierId) =>
            (await owner.PostAsJsonAsync("/products/assign-supplier", new AssignSupplierRequest(productIds, supplierId))).StatusCode;
    }

    [Fact]
    public async Task Supplier_phone_is_optional_but_must_be_valid()
    {
        var (owner, _) = await app.NewOwnerAsync();
        var supplier = await AddSupplierAsync(owner, "0532 123 45 67");
        Assert.Equal("905321234567", supplier.WhatsAppPhone);

        var response = await owner.PutAsJsonAsync($"/suppliers/{supplier.Id}", new SupplierRequest("Sütçü", SupplierType.External, "123"));
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    [Theory]
    [InlineData("+90 (532) 123-45-67", "905321234567")]
    [InlineData("5321234567", "905321234567")]
    [InlineData("0090 532 123 45 67", "905321234567")]
    [InlineData("+49 1512 3456789", "4915123456789")]
    [InlineData("abc", null)]
    public void Phone_is_normalized_for_whatsapp(string input, string? expected) =>
        Assert.Equal(expected, Supplier.NormalizePhone(input));
}
