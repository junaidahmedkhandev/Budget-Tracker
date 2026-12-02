using Kitaab.Domain.SharedKernel.Monetary;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Kitaab.Infrastructure.Persistence.Configurations.Reference;

/// <summary>
/// reference.currencies (PLAN §7), seeded from the embedded contracts/reference/currencies.json. A change
/// to that file needs a new migration; a test fails until it exists.
/// </summary>
internal sealed class CurrencyConfiguration : IEntityTypeConfiguration<CurrencyInfo>
{
    public void Configure(EntityTypeBuilder<CurrencyInfo> builder)
    {
        builder.ToTable("currencies", "reference", table =>
            table.HasCheckConstraint("ck_currencies_exponent", "exponent between 0 and 4"));

        builder.HasKey(c => c.Code);
        builder.Property(c => c.Code).HasColumnType("char(3)");
        builder.Property(c => c.Exponent).HasConversion<short>().HasColumnType("smallint");
        builder.Property(c => c.Symbol).IsRequired();
        builder.Property(c => c.Name).IsRequired();

        builder.HasData(Currencies.All);
    }
}
