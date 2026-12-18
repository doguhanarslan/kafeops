using System.Reflection;
using Core.Catalog;
using Core.Notifications;
using Core.Tenancy;
using Core.Users;
using Microsoft.EntityFrameworkCore;

namespace Core.Data;

/// <summary>Registered by each module so its EF configurations are picked up by <see cref="AppDbContext"/>.</summary>
public sealed record ModelAssembly(Assembly Assembly);

public class AppDbContext(
    DbContextOptions<AppDbContext> options, IEnumerable<ModelAssembly> modelAssemblies, BranchContext branch)
    : DbContext(options)
{
    public DbSet<User> Users => Set<User>();
    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();
    public DbSet<Organization> Organizations => Set<Organization>();
    public DbSet<Branch> Branches => Set<Branch>();
    public DbSet<Membership> Memberships => Set<Membership>();
    public DbSet<Product> Products => Set<Product>();
    public DbSet<Supplier> Suppliers => Set<Supplier>();
    public DbSet<Device> Devices => Set<Device>();

    // Read by the query filter on every query, so it must stay a member of the context.
    private Guid? CurrentBranchId => branch.BranchId;

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        foreach (var model in modelAssemblies)
            modelBuilder.ApplyConfigurationsFromAssembly(model.Assembly);

        var applyFilter = typeof(AppDbContext).GetMethod(nameof(ApplyBranchFilter), BindingFlags.NonPublic | BindingFlags.Instance)!;
        foreach (var type in modelBuilder.Model.GetEntityTypes().Select(e => e.ClrType).ToList())
            if (type.IsAssignableTo(typeof(IBranchScoped)))
                applyFilter.MakeGenericMethod(type).Invoke(this, [modelBuilder]);
    }

    private void ApplyBranchFilter<T>(ModelBuilder modelBuilder) where T : class, IBranchScoped =>
        modelBuilder.Entity<T>().HasQueryFilter(e => e.BranchId == CurrentBranchId);

    public override int SaveChanges(bool acceptAllChangesOnSuccess)
    {
        GuardBranchWrites();
        return base.SaveChanges(acceptAllChangesOnSuccess);
    }

    public override Task<int> SaveChangesAsync(bool acceptAllChangesOnSuccess, CancellationToken cancellationToken = default)
    {
        GuardBranchWrites();
        return base.SaveChangesAsync(acceptAllChangesOnSuccess, cancellationToken);
    }

    private void GuardBranchWrites()
    {
        foreach (var entry in ChangeTracker.Entries<IBranchScoped>())
            if (entry.State is EntityState.Added or EntityState.Modified or EntityState.Deleted
                && entry.Entity.BranchId != CurrentBranchId)
                throw new InvalidOperationException($"{entry.Metadata.Name} does not belong to the current branch.");
    }
}
