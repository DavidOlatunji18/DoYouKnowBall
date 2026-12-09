namespace Dykb.Api.Live;

/// <summary>The pace of a live game. Tests shorten these to keep games quick.</summary>
public class LiveGameOptions
{
    public const string Section = "LiveGame";

    public double SecondsPerQuestion { get; set; } = 15;
    public double SecondsBetweenQuestions { get; set; } = 5;
    public double SecondsBeforeStart { get; set; } = 3;

    public TimeSpan QuestionTime => TimeSpan.FromSeconds(SecondsPerQuestion);
    public TimeSpan BetweenQuestions => TimeSpan.FromSeconds(SecondsBetweenQuestions);
    public TimeSpan BeforeStart => TimeSpan.FromSeconds(SecondsBeforeStart);
}
