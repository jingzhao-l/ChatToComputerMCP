using System.Diagnostics;
using FileMCP.Core;

namespace FileMCP.Core.Tests;

internal static partial class Program
{
    private sealed class TestHealthClock : TimeProvider
    {
        private long _offset;
        public override DateTimeOffset GetUtcNow() => DateTimeOffset.UtcNow.AddTicks(Interlocked.Read(ref _offset));
        public void Advance(TimeSpan amount) => Interlocked.Add(ref _offset, amount.Ticks);
    }

    private static void CheckTunnelHealthPolicy()
    {
        var start = DateTimeOffset.FromUnixTimeSeconds(1000);
        Assert(TunnelCloudHealthPolicy.Parse("{}") == (false, null), "no metric cannot prove cloud health");
        Assert(TunnelCloudHealthPolicy.Parse("invalid") == (false, null), "malformed health rejected");
        Assert(TunnelCloudHealthPolicy.Parse("{\"control_plane_poll\":{\"value\":0}}") == (true, null), "zero is not successful poll");
        Assert(TunnelCloudHealthPolicy.Parse("{\"control_plane_poll\":{\"value\":1010}}") == (true, 1010d), "actual poll decoded");
        Assert(TunnelCloudHealthPolicy.Evaluate(null, start, start.AddSeconds(179)) == TunnelCloudHealth.AwaitingPoll, "startup grace");
        Assert(TunnelCloudHealthPolicy.Evaluate(null, start, start.AddSeconds(180)) == TunnelCloudHealth.Stalled, "metric without successful poll stalls");
        Assert(TunnelCloudHealthPolicy.Evaluate(1010, start, start.AddSeconds(129)) == TunnelCloudHealth.Connected, "fresh verified poll");
        Assert(TunnelCloudHealthPolicy.Evaluate(1010, start, start.AddSeconds(130)) == TunnelCloudHealth.AwaitingPoll, "stale grace");
        Assert(TunnelCloudHealthPolicy.Evaluate(1010, start, start.AddSeconds(190)) == TunnelCloudHealth.Stalled, "stale poll stalls");
        Assert(!TunnelCloudHealthPolicy.ValidTimestamp(989, start, start), "old tunnel timestamp rejected");
        Assert(!TunnelCloudHealthPolicy.ValidTimestamp(1031, start, start), "future timestamp rejected");
        var probeNow = start.AddSeconds(300);
        Assert(TunnelCloudHealthPolicy.EvaluateProbe((true, 1270), start, probeNow) == TunnelCloudHealth.Connected, "fresh current probe");
        Assert(TunnelCloudHealthPolicy.EvaluateProbe((false, null), start, probeNow) == TunnelCloudHealth.AwaitingPoll, "missing probe is not a stall");
        Assert(TunnelCloudHealthPolicy.Parse("{\"control_plane_poll\":{\"value\":true}}") == (false, null), "boolean metric rejected");
        Assert(TunnelCloudHealthPolicy.Parse("{\"control_plane_poll\":{\"value\":-1}}") == (false, null), "negative metric rejected");
        Assert(TunnelCloudHealthPolicy.EvaluateProbe((true, 1400), start, probeNow) == TunnelCloudHealth.AwaitingPoll, "future metric is not stall evidence");
        Assert(TunnelCloudHealthPolicy.EvaluateProbe((true, 1270), start, probeNow) == TunnelCloudHealth.Connected, "valid probe after invalid future observation");
        Assert(TunnelCloudHealthPolicy.EvaluateProbe((true, 1100), start, probeNow) == TunnelCloudHealth.Stalled, "current stale metric stalls");
        Assert(TunnelCloudHealthPolicy.EvaluateProbe((true, null), start, probeNow) == TunnelCloudHealth.Stalled, "explicit no-poll metric stalls after grace");
        string Reason((bool HasMetric, double? Timestamp) observation, bool ready = true, string? failure = null) =>
            TunnelCloudHealthPolicy.ProbeReason(observation, start, probeNow, ready, failure);
        Assert(Reason((false, null), failure: "probe_unavailable") == "probe_unavailable", "unavailable probe reason");
        Assert(Reason((false, null), failure: "probe_timeout") == "probe_timeout", "timeout reason");
        Assert(Reason((false, null), failure: "probe_truncated") == "probe_truncated", "truncated reason");
        Assert(Reason((true, 1270), ready: false) == "listener_unready", "listener reason");
        Assert(Reason((false, null)) == "metric_missing_or_invalid", "invalid metric reason");
        Assert(Reason((true, 1400)) == "metric_outside_attempt", "outside attempt reason");
        Assert(Reason((true, null)) == "no_successful_poll", "no poll reason");
        Assert(Reason((true, 1100)) == "poll_stale", "stale reason");
        Assert(Reason((true, 1270)) == "poll_fresh", "fresh reason");
        Assert(WindowsTunnelProxy.ParseManual("http=localhost:8080;https=127.0.0.1:8443") == "http://127.0.0.1:8443", "HTTPS proxy selected");
        Assert(WindowsTunnelProxy.ParseManual("proxy.example:3128") == "http://proxy.example:3128", "manual proxy parsed");
        Assert(WindowsTunnelProxy.ParseManual("socks=127.0.0.1:1080") is null, "unsupported SOCKS not guessed");
        Assert(WindowsTunnelProxy.ParseManual("http://user:secret@proxy.example:8080") is null, "authenticated proxy not copied");
        var env = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase) { ["HTTPS_PROXY"] = "http://explicit:8080" };
        WindowsTunnelProxy.ApplyFallback(env, () => throw new Exception("Explicit proxy override lost"));
        env.Clear();
        WindowsTunnelProxy.ApplyFallback(env, () => "http://127.0.0.1:8443");
        Assert(env["CONTROL_PLANE_HTTP_PROXY"] == "http://127.0.0.1:8443" && env.Count == 1, "system proxy scoped to control plane");
        var redactor = new StreamingSecretRedactor(["abc-SECRET-xyz", "secondary"]);
        var redacted = redactor.Append("before abc-SE") + redactor.Append("CRET-xyz sec") +
            redactor.Append("ondary after") + redactor.Append("", final: true);
        Assert(redacted == "before [REDACTED] [REDACTED] after", "split secret redaction");
        var monitor = new CloudflareConnectionMonitor();
        Assert(!monitor.Consume("INF Registered tunnel ") && monitor.Consume("connection connIndex=0") &&
            !monitor.Consume("Registered tunnel connection"), "split cloudflared registration recognized once");
        Console.WriteLine("PASS: Windows cloud health, system proxy precedence, split secret and registration parsing");
    }

    private static async Task CheckProfileLockAcrossThreadsAsync()
    {
        var profile = "parity-lock-" + Guid.NewGuid().ToString("N");
        using var first = new ProfileLock(profile);
        await Task.Run(first.Acquire);
        using var contender = new ProfileLock(profile);
        try { await Task.Run(contender.Acquire); throw new Exception("Second lease admitted"); }
        catch (FileMcpException) {}
        await Task.Run(first.Dispose);
        await Task.Run(contender.Acquire);
        await Task.Run(contender.Dispose);
        Console.WriteLine("PASS: named profile mutex releases on its owning thread across async continuations");
    }

    private static async Task WaitHealthAsync(LocalMcpRuntime runtime, TunnelCloudHealth health)
    {
        var elapsed = Stopwatch.StartNew();
        while (runtime.CloudHealth != health && elapsed.Elapsed < TimeSpan.FromSeconds(12))
        {
            runtime.CheckCloudHealthNow();
            await Task.Delay(100);
        }
        Assert(runtime.CloudHealth == health, "runtime health reaches " + health);
    }
}
