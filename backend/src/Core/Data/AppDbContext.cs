using System.Reflection;
using Core.Users;
using Microsoft.EntityFrameworkCore;

namespace Core.Data;

/// <summary>Registered by each module so its EF configurations are picked up by <see cref="AppDbContext"/>.</summary>
public sealed record ModelAssembly(Assembly Assembly);

public class AppDbContext(DbContextOptions<AppDbContext> options, IEnumerable<ModelAssembly> modelAssemblies)
    : DbContext(options)
{
    public DbSet<User> Users => Set<User>();
    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        foreach (var model in modelAssemblies)
            modelBuilder.ApplyConfigurationsFromAssembly(model.Assembly);
    }
}
