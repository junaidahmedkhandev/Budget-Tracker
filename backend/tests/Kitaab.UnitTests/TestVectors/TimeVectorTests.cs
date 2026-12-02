using System.Globalization;
using Kitaab.Domain.SharedKernel.Time;

namespace Kitaab.UnitTests.TestVectors;

[VectorSuite(Suite)]
public sealed class LocalDateVectorTests
{
    private const string Suite = "time.local_date";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        Vectors.Verify(vector, () =>
        {
            if (vector.Text("op") == "parse")
            {
                return new { localDate = LocalDates.Format(LocalDates.Parse(vector.Text("text"))) };
            }

            var instant = DateTimeOffset.Parse(vector.Text("instantUtc"), CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal);
            var parts = LocalDates.FromInstant(instant, vector.Int32Of("utcOffsetMinutes"));
            return (object)new
            {
                localDate = LocalDates.Format(parts.Date),
                localTime = parts.Time.ToString("HH:mm:ss", CultureInfo.InvariantCulture),
            };
        });
    }
}

[VectorSuite(Suite)]
public sealed class PeriodVectorTests
{
    private const string Suite = "time.periods";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        var date = LocalDates.Parse(vector.Text("date"));
        Vectors.Verify(vector, () =>
        {
            switch (vector.Text("op"))
            {
                case "week":
                    var week = Periods.Week(vector.Int32Of("startWeekday"), date);
                    return new { start = LocalDates.Format(week.Start), end = LocalDates.Format(week.End) };
                case "month":
                    var month = Periods.Month(vector.Int32Of("startDay"), date);
                    return new
                    {
                        start = LocalDates.Format(month.Start),
                        end = LocalDates.Format(month.End),
                        name = new { year = month.Name!.Year, month = month.Name.Month },
                    };
                case "year":
                    var year = Periods.Year(vector.Int32Of("startDay"), date);
                    return new
                    {
                        start = LocalDates.Format(year.Start),
                        end = LocalDates.Format(year.End),
                        name = new { year = year.Name!.Year },
                    };
                default:
                    throw new InvalidOperationException("Unknown op " + vector.Text("op"));
            }
        });
    }
}
