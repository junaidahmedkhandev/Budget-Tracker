using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

#pragma warning disable CA1814 // Prefer jagged arrays over multidimensional

namespace Kitaab.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class InitialCreate : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.EnsureSchema(
                name: "reference");

            migrationBuilder.EnsureSchema(
                name: "admin");

            // Hand-written: every module's schema exists from the start, although their tables arrive in
            // later phases (PLAN §7, Phase 1 acceptance item 4).
            foreach (var schema in LaterModuleSchemas)
            {
                migrationBuilder.EnsureSchema(name: schema);
            }

            migrationBuilder.CreateTable(
                name: "currencies",
                schema: "reference",
                columns: table => new
                {
                    code = table.Column<string>(type: "char(3)", nullable: false),
                    exponent = table.Column<short>(type: "smallint", nullable: false),
                    symbol = table.Column<string>(type: "text", nullable: false),
                    name = table.Column<string>(type: "text", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_currencies", x => x.code);
                    table.CheckConstraint("ck_currencies_exponent", "exponent between 0 and 4");
                });

            migrationBuilder.CreateTable(
                name: "remote_config",
                schema: "admin",
                columns: table => new
                {
                    key = table.Column<string>(type: "text", nullable: false),
                    value = table.Column<string>(type: "jsonb", nullable: false),
                    updated_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    updated_by = table.Column<string>(type: "text", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_remote_config", x => x.key);
                });

            migrationBuilder.InsertData(
                schema: "reference",
                table: "currencies",
                columns: new[] { "code", "exponent", "name", "symbol" },
                values: new object[,]
                {
                    { "AED", (short)2, "United Arab Emirates Dirham", "AED" },
                    { "AFN", (short)2, "Afghan Afghani", "؋" },
                    { "ALL", (short)2, "Albanian Lek", "ALL" },
                    { "AMD", (short)2, "Armenian Dram", "֏" },
                    { "AOA", (short)2, "Angolan Kwanza", "Kz" },
                    { "ARS", (short)2, "Argentine Peso", "$" },
                    { "AUD", (short)2, "Australian Dollar", "$" },
                    { "AWG", (short)2, "Aruban Florin", "AWG" },
                    { "AZN", (short)2, "Azerbaijani Manat", "₼" },
                    { "BAM", (short)2, "Bosnia-Herzegovina Convertible Mark", "KM" },
                    { "BBD", (short)2, "Barbadian Dollar", "$" },
                    { "BDT", (short)2, "Bangladeshi Taka", "৳" },
                    { "BHD", (short)3, "Bahraini Dinar", "BHD" },
                    { "BIF", (short)0, "Burundian Franc", "BIF" },
                    { "BMD", (short)2, "Bermudan Dollar", "$" },
                    { "BND", (short)2, "Brunei Dollar", "$" },
                    { "BOB", (short)2, "Bolivian Boliviano", "Bs" },
                    { "BRL", (short)2, "Brazilian Real", "R$" },
                    { "BSD", (short)2, "Bahamian Dollar", "$" },
                    { "BTN", (short)2, "Bhutanese Ngultrum", "BTN" },
                    { "BWP", (short)2, "Botswanan Pula", "P" },
                    { "BYN", (short)2, "Belarusian Ruble", "BYN" },
                    { "BZD", (short)2, "Belize Dollar", "$" },
                    { "CAD", (short)2, "Canadian Dollar", "$" },
                    { "CDF", (short)2, "Congolese Franc", "CDF" },
                    { "CHF", (short)2, "Swiss Franc", "Fr." },
                    { "CLP", (short)0, "Chilean Peso", "$" },
                    { "CNY", (short)2, "Chinese Yuan", "¥" },
                    { "COP", (short)2, "Colombian Peso", "$" },
                    { "CRC", (short)2, "Costa Rican Colón", "₡" },
                    { "CUP", (short)2, "Cuban Peso", "$" },
                    { "CVE", (short)2, "Cape Verdean Escudo", "CVE" },
                    { "CZK", (short)2, "Czech Koruna", "Kč" },
                    { "DJF", (short)0, "Djiboutian Franc", "DJF" },
                    { "DKK", (short)2, "Danish Krone", "kr" },
                    { "DOP", (short)2, "Dominican Peso", "$" },
                    { "DZD", (short)2, "Algerian Dinar", "DZD" },
                    { "EGP", (short)2, "Egyptian Pound", "E£" },
                    { "ERN", (short)2, "Eritrean Nakfa", "ERN" },
                    { "ETB", (short)2, "Ethiopian Birr", "ETB" },
                    { "EUR", (short)2, "Euro", "€" },
                    { "FJD", (short)2, "Fijian Dollar", "$" },
                    { "FKP", (short)2, "Falkland Islands Pound", "£" },
                    { "GBP", (short)2, "British Pound", "£" },
                    { "GEL", (short)2, "Georgian Lari", "₾" },
                    { "GHS", (short)2, "Ghanaian Cedi", "GH₵" },
                    { "GIP", (short)2, "Gibraltar Pound", "£" },
                    { "GMD", (short)2, "Gambian Dalasi", "GMD" },
                    { "GNF", (short)0, "Guinean Franc", "FG" },
                    { "GTQ", (short)2, "Guatemalan Quetzal", "Q" },
                    { "GYD", (short)2, "Guyanaese Dollar", "$" },
                    { "HKD", (short)2, "Hong Kong Dollar", "$" },
                    { "HNL", (short)2, "Honduran Lempira", "L" },
                    { "HTG", (short)2, "Haitian Gourde", "HTG" },
                    { "HUF", (short)2, "Hungarian Forint", "Ft" },
                    { "IDR", (short)2, "Indonesian Rupiah", "Rp" },
                    { "ILS", (short)2, "Israeli New Shekel", "₪" },
                    { "INR", (short)2, "Indian Rupee", "₹" },
                    { "IQD", (short)3, "Iraqi Dinar", "IQD" },
                    { "IRR", (short)2, "Iranian Rial", "IRR" },
                    { "ISK", (short)0, "Icelandic Króna", "kr" },
                    { "JMD", (short)2, "Jamaican Dollar", "$" },
                    { "JOD", (short)3, "Jordanian Dinar", "JOD" },
                    { "JPY", (short)0, "Japanese Yen", "¥" },
                    { "KES", (short)2, "Kenyan Shilling", "KES" },
                    { "KGS", (short)2, "Kyrgyz Som", "⃀" },
                    { "KHR", (short)2, "Cambodian Riel", "៛" },
                    { "KMF", (short)0, "Comorian Franc", "CF" },
                    { "KPW", (short)2, "North Korean Won", "₩" },
                    { "KRW", (short)0, "South Korean Won", "₩" },
                    { "KWD", (short)3, "Kuwaiti Dinar", "KWD" },
                    { "KYD", (short)2, "Cayman Islands Dollar", "$" },
                    { "KZT", (short)2, "Kazakhstani Tenge", "₸" },
                    { "LAK", (short)2, "Laotian Kip", "₭" },
                    { "LBP", (short)2, "Lebanese Pound", "L£" },
                    { "LKR", (short)2, "Sri Lankan Rupee", "Rs" },
                    { "LRD", (short)2, "Liberian Dollar", "$" },
                    { "LSL", (short)2, "Lesotho Loti", "LSL" },
                    { "LYD", (short)3, "Libyan Dinar", "LYD" },
                    { "MAD", (short)2, "Moroccan Dirham", "MAD" },
                    { "MDL", (short)2, "Moldovan Leu", "MDL" },
                    { "MGA", (short)2, "Malagasy Ariary", "Ar" },
                    { "MKD", (short)2, "Macedonian Denar", "MKD" },
                    { "MMK", (short)2, "Myanmar Kyat", "K" },
                    { "MNT", (short)2, "Mongolian Tugrik", "₮" },
                    { "MOP", (short)2, "Macanese Pataca", "MOP" },
                    { "MRU", (short)2, "Mauritanian Ouguiya", "MRU" },
                    { "MUR", (short)2, "Mauritian Rupee", "Rs" },
                    { "MVR", (short)2, "Maldivian Rufiyaa", "MVR" },
                    { "MWK", (short)2, "Malawian Kwacha", "MWK" },
                    { "MXN", (short)2, "Mexican Peso", "$" },
                    { "MYR", (short)2, "Malaysian Ringgit", "RM" },
                    { "MZN", (short)2, "Mozambican Metical", "MZN" },
                    { "NAD", (short)2, "Namibian Dollar", "$" },
                    { "NGN", (short)2, "Nigerian Naira", "₦" },
                    { "NIO", (short)2, "Nicaraguan Córdoba", "C$" },
                    { "NOK", (short)2, "Norwegian Krone", "kr" },
                    { "NPR", (short)2, "Nepalese Rupee", "Rs" },
                    { "NZD", (short)2, "New Zealand Dollar", "$" },
                    { "OMR", (short)3, "Omani Rial", "OMR" },
                    { "PAB", (short)2, "Panamanian Balboa", "PAB" },
                    { "PEN", (short)2, "Peruvian Sol", "PEN" },
                    { "PGK", (short)2, "Papua New Guinean Kina", "PGK" },
                    { "PHP", (short)2, "Philippine Peso", "₱" },
                    { "PKR", (short)2, "Pakistani Rupee", "Rs" },
                    { "PLN", (short)2, "Polish Zloty", "zł" },
                    { "PYG", (short)0, "Paraguayan Guarani", "₲" },
                    { "QAR", (short)2, "Qatari Riyal", "QAR" },
                    { "RON", (short)2, "Romanian Leu", "lei" },
                    { "RSD", (short)2, "Serbian Dinar", "RSD" },
                    { "RUB", (short)2, "Russian Ruble", "₽" },
                    { "RWF", (short)0, "Rwandan Franc", "RF" },
                    { "SAR", (short)2, "Saudi Riyal", "SAR" },
                    { "SBD", (short)2, "Solomon Islands Dollar", "$" },
                    { "SCR", (short)2, "Seychellois Rupee", "SCR" },
                    { "SDG", (short)2, "Sudanese Pound", "SDG" },
                    { "SEK", (short)2, "Swedish Krona", "kr" },
                    { "SGD", (short)2, "Singapore Dollar", "$" },
                    { "SHP", (short)2, "St. Helena Pound", "£" },
                    { "SLE", (short)2, "Sierra Leonean Leone", "SLE" },
                    { "SOS", (short)2, "Somali Shilling", "SOS" },
                    { "SRD", (short)2, "Surinamese Dollar", "$" },
                    { "SSP", (short)2, "South Sudanese Pound", "£" },
                    { "STN", (short)2, "São Tomé & Príncipe Dobra", "Db" },
                    { "SVC", (short)2, "Salvadoran Colón", "SVC" },
                    { "SYP", (short)2, "Syrian Pound", "£" },
                    { "SZL", (short)2, "Swazi Lilangeni", "SZL" },
                    { "THB", (short)2, "Thai Baht", "฿" },
                    { "TJS", (short)2, "Tajikistani Somoni", "TJS" },
                    { "TMT", (short)2, "Turkmenistani Manat", "TMT" },
                    { "TND", (short)3, "Tunisian Dinar", "TND" },
                    { "TOP", (short)2, "Tongan Paʻanga", "T$" },
                    { "TRY", (short)2, "Turkish Lira", "₺" },
                    { "TTD", (short)2, "Trinidad & Tobago Dollar", "$" },
                    { "TWD", (short)2, "New Taiwan Dollar", "$" },
                    { "TZS", (short)2, "Tanzanian Shilling", "TZS" },
                    { "UAH", (short)2, "Ukrainian Hryvnia", "₴" },
                    { "UGX", (short)0, "Ugandan Shilling", "UGX" },
                    { "USD", (short)2, "US Dollar", "$" },
                    { "UYU", (short)2, "Uruguayan Peso", "$" },
                    { "UZS", (short)2, "Uzbekistani Som", "UZS" },
                    { "VED", (short)2, "Bolívar Soberano", "VED" },
                    { "VES", (short)2, "Venezuelan Bolívar", "VES" },
                    { "VND", (short)0, "Vietnamese Dong", "₫" },
                    { "VUV", (short)0, "Vanuatu Vatu", "VUV" },
                    { "WST", (short)2, "Samoan Tala", "WST" },
                    { "XAF", (short)0, "Central African CFA Franc", "FCFA" },
                    { "XCD", (short)2, "East Caribbean Dollar", "$" },
                    { "XCG", (short)2, "Caribbean guilder", "Cg." },
                    { "XOF", (short)0, "West African CFA Franc", "F CFA" },
                    { "XPF", (short)0, "CFP Franc", "CFPF" },
                    { "YER", (short)2, "Yemeni Rial", "YER" },
                    { "ZAR", (short)2, "South African Rand", "R" },
                    { "ZMW", (short)2, "Zambian Kwacha", "ZK" },
                    { "ZWG", (short)2, "Zimbabwean Gold", "ZWG" }
                });

            migrationBuilder.InsertData(
                schema: "admin",
                table: "remote_config",
                columns: new[] { "key", "updated_at", "updated_by", "value" },
                values: new object[,]
                {
                    { "flags", new DateTimeOffset(new DateTime(2026, 12, 2, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), "migration", "{}" },
                    { "killSwitches", new DateTimeOffset(new DateTime(2026, 12, 2, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), "migration", "{}" },
                    { "maintenance", new DateTimeOffset(new DateTime(2026, 12, 2, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), "migration", "{\"active\":false,\"message\":null}" },
                    { "notices", new DateTimeOffset(new DateTime(2026, 12, 2, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), "migration", "[]" },
                    { "platform.android", new DateTimeOffset(new DateTime(2026, 12, 2, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), "migration", "{\"minSupportedVersion\":\"0.1.0\",\"latestVersion\":\"0.1.0\"}" }
                });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "currencies",
                schema: "reference");

            migrationBuilder.DropTable(
                name: "remote_config",
                schema: "admin");

            foreach (var schema in LaterModuleSchemas)
            {
                migrationBuilder.DropSchema(name: schema);
            }
        }

        private static readonly string[] LaterModuleSchemas =
            ["identity", "books", "sync", "ledger", "attachments", "userdata", "entitlements", "notifications"];
    }
}
