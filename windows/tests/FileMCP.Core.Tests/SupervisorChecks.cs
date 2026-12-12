using System.Diagnostics;
using System.Text.Json.Nodes;
using FileMCP.Core;

namespace FileMCP.Core.Tests;

internal static partial class Program
{
    private const string SupervisedFixtureCommand = "[Console]::Write('started'); [Console]::Out.Flush(); while (-not (Test-Path -LiteralPath release)) { Start-Sleep -Milliseconds 100 }; [Console]::Write('finished')";
    private static void SupervisorFixture(string root)
    {
        var workspace = Path.Combine(root, "workspace");
        var ledger = new CommandReceiptLedger(Path.Combine(root, "receipts", "ledger.json"));
        var history = new CommandHistoryStore(Path.Combine(root, "history", "profile"), false);
        var supervisor = new CommandSupervisor(Path.Combine(root, "workers", "profile"));
        var tools = new LocalTools(workspace, "", "", true, receiptLedger: ledger, commandHistory: history, commandSupervisor: supervisor);
        var result = tools.CallAsync("start_command", Obj(("request_id", "crash-recovery"),
            ("command", SupervisedFixtureCommand), ("timeout_seconds", 60))).GetAwaiter().GetResult().StructuredContent;
        var ready=Path.Combine(root,"session-id");
        // Publish readiness only after the writer has closed its handle.
        var temporary=ready+".tmp";
        File.WriteAllText(temporary,result["session_id"]!.GetValue<string>());
        File.Move(temporary,ready);
        Thread.Sleep(Timeout.Infinite);
    }

    private static void TestSupervisedStatusCodec(string testRoot)
    {
        var root = Path.Combine(testRoot, "supervisor-status-codec");
        Directory.CreateDirectory(root);
        var record = new SupervisedCommandRecord(Guid.NewGuid().ToString(), "codec", "default", "__local_admin__",
            root, root, "unused", null, 10, false, SupervisedCommandRecord.Digest(""), Guid.NewGuid(), DateTimeOffset.UtcNow);
        var job = new SupervisedCommandJob(root, record);
        var path = Path.Combine(root, "status.json");
        // Historical status files lack the optional Failure field.
        File.WriteAllText(path, System.Text.Json.JsonSerializer.Serialize(new { State = "exited", ExitCode = 0,
            Chunks = Array.Empty<SupervisedOutputChunk>(), LastCursor = 0, UpdatedAt = DateTimeOffset.UtcNow }));
        Assert(job.ReadStatus() is { State: "exited", Failure: null }, "legacy worker status remains readable");
        var failure = SupervisedFailure.From("contained_process", new FileMcpException("private diagnostic sentinel", 5));
        job.Publish(SupervisedCommandStatus.Initial() with { State = "launch_failed", Failure = failure });
        Assert(job.ReadStatus().Failure == new SupervisedFailure("contained_process", "native", 5), "fixed stage and native code survive status round trip");
        Assert(!File.ReadAllText(path).Contains("private diagnostic sentinel", StringComparison.Ordinal), "worker diagnostics exclude exception text");
        job.Publish(SupervisedCommandStatus.Initial() with { State = "launch_failed", Failure = new("private diagnostic sentinel", "native", 5) });
        var refused = false;
        try { _ = job.ReadStatus(); } catch (FileMcpException) { refused = true; }
        Assert(refused, "unknown diagnostic stage is rejected");
        Assert(SupervisedCommandJob.IsRetryableRenameFailure(new IOException("sharing", unchecked((int)0x80070020))) &&
            SupervisedCommandJob.IsRetryableRenameFailure(new IOException("lock", unchecked((int)0x80070021))) &&
            SupervisedCommandJob.IsRetryableRenameFailure(new UnauthorizedAccessException("denied")) &&
            !SupervisedCommandJob.IsRetryableRenameFailure(new IOException("disk full", unchecked((int)0x80070070))) &&
            !SupervisedCommandJob.IsRetryableRenameFailure(new FileNotFoundException()),
            "rename retry classifier accepts only specified native errors");
        Assert(SupervisedFailure.From("status_publish", new UnauthorizedAccessException("private diagnostic sentinel")) ==
            new SupervisedFailure("status_publish", "authorization", 5), "ambiguous error 5 remains authorization diagnostic");
        Console.WriteLine("PASS: worker status compatibility, bounded diagnostics and privacy");
    }

    private static async Task TestSupervisedFailureDiagnosticsAsync(string testRoot)
    {
        TestSupervisedStatusCodec(testRoot);
        var root = Path.Combine(testRoot, "supervisor-failures");
        var workspace = new SafePathResolver(Path.Combine(root, "workspace")).Root;
        var supervisor = new CommandSupervisor(Path.Combine(root, "workers", "profile"));
        SupervisedCommandRecord Record(string command, string shell, string? image = null) => new(
            Guid.NewGuid().ToString(), Guid.NewGuid().ToString(), "default", "__local_admin__", workspace, workspace,
            shell, image, 10, false, SupervisedCommandRecord.Digest(command), Guid.NewGuid(), DateTimeOffset.UtcNow);
        const string sentinelCommand = "[IO.File]::WriteAllText('must-not-exist','private diagnostic sentinel')";
        var wrongDigest = supervisor.Create(Record("different", "powershell.exe"), sentinelCommand).ReadStatus();
        Assert(wrongDigest is { State: "launch_failed", Failure: { Stage: "command_digest", Kind: "digest_mismatch" } },
            "real worker refuses altered command digest");
        var invalidShell = supervisor.Create(Record(sentinelCommand, "powershell.exe", "not-a-pinned-image"), sentinelCommand).ReadStatus();
        Assert(invalidShell is { State: "launch_failed", Failure: { Stage: "shell_plan", Kind: "validation" } },
            "real worker fails closed on invalid shell plan");
        var missing = Path.Combine(workspace, "missing-" + Guid.NewGuid() + ".exe");
        var failed = supervisor.Create(Record(sentinelCommand, missing), sentinelCommand).ReadStatus();
        Assert(failed is { State: "launch_failed", Failure: { Stage: "contained_process", Kind: "native", NativeCode: 2 or 3 } },
            "real worker captures native launch error without leaking command: " + System.Text.Json.JsonSerializer.Serialize(failed));
        Assert(!File.Exists(Path.Combine(workspace, "must-not-exist")), "failed worker launch does not execute the command");

        // Exercise actual Windows sharing semantics on an atomic status update.
        var path = Path.Combine(root, "sharing-status.json");
        SupervisedCommandJob.Write(path, "old");
        using (var blocker = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
        {
            var blocked = false;
            var clock = Stopwatch.StartNew();
            try { SupervisedCommandJob.Write(path, "must-not-replace"); }
            catch (Exception ex) when (SupervisedCommandJob.IsRetryableRenameFailure(ex)) { blocked = true; }
            Assert(blocked && clock.Elapsed >= TimeSpan.FromMilliseconds(400) && clock.Elapsed < TimeSpan.FromSeconds(3),
                "persistent sharing conflict exhausts the bounded retry and fails closed");
            Assert(File.ReadAllText(path) == "\"old\"", "failed publication preserves previous complete status");
        }
        using (var blocker = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
        {
            var release = Task.Run(async () => {
                var clock = Stopwatch.StartNew();
                while (!Directory.EnumerateFiles(root, "sharing-status.json.tmp-*").Any() && clock.ElapsedMilliseconds < 1000)
                    await Task.Delay(10);
                await Task.Delay(60);
                blocker.Dispose();
            });
            try { SupervisedCommandJob.Write(path, "new"); }
            finally { await release; }
        }
        Assert(File.ReadAllText(path) == "\"new\"" && !Directory.EnumerateFiles(root, "sharing-status.json.tmp-*").Any(),
            "transient sharing conflict recovers by publishing the same temp file, with no partial status");
        File.SetAttributes(path, File.GetAttributes(path) | FileAttributes.ReadOnly);
        try
        {
            var refused = false;
            try { SupervisedCommandJob.Write(path, "must-not-replace-readonly"); }
            catch (Exception ex) when (SupervisedCommandJob.IsRetryableRenameFailure(ex)) { refused = true; }
            Assert(refused && (File.GetAttributes(path) & FileAttributes.ReadOnly) != 0 && File.ReadAllText(path) == "\"new\"",
                "permanent denial preserves file and readonly attribute");
            Assert(!Directory.EnumerateFiles(root, "sharing-status.json.tmp-*").Any(), "denied publication cleans temporary file");
        }
        finally { File.SetAttributes(path, File.GetAttributes(path) & ~FileAttributes.ReadOnly); }
        Console.WriteLine("PASS: native independent-worker digest/plan/launch diagnostics and atomic sharing recovery");
    }

    private static async Task TestSupervisedRecoveryAsync(string testRoot)
    {
        var root = Path.Combine(testRoot, "supervisor");
        var workspace = Path.Combine(root, "workspace");
        Directory.CreateDirectory(workspace);
        var executable = Environment.ProcessPath ?? throw new Exception("Missing test executable");
        var start = new ProcessStartInfo(executable) { UseShellExecute = false, CreateNoWindow = true };
        start.ArgumentList.Add("--supervisor-fixture"); start.ArgumentList.Add(root);
        using var fixture = Process.Start(start) ?? throw new Exception("Could not start test fixture");
        var supervisor = new CommandSupervisor(Path.Combine(root, "workers", "profile"));
        LocalMcpServer? server = null;
        try
        {
            var idPath = Path.Combine(root, "session-id");
            var deadline = DateTime.UtcNow.AddSeconds(15);
            while (!File.Exists(idPath) && !fixture.HasExited && DateTime.UtcNow < deadline) await Task.Delay(50);
            Assert(File.Exists(idPath), "Supervisor launched by independent fixture");
            var id = File.ReadAllText(idPath);
            var readyJob=supervisor.Jobs().Single(job=>job.Record.SessionId==id);
            deadline=DateTime.UtcNow.AddSeconds(15);
            SupervisedCommandStatus before;
            do {
                before=readyJob.ReadStatus();
                if(before.Terminal||string.Concat(before.Chunks.Select(c=>c.Text))=="started")break;
                await Task.Delay(50);
            }while(DateTime.UtcNow<deadline);
            Assert(!before.Terminal&&string.Concat(before.Chunks.Select(c=>c.Text))=="started",
                "Worker reached the running barrier before gateway kill: "+System.Text.Json.JsonSerializer.Serialize(before));
            fixture.Kill(entireProcessTree: false); await fixture.WaitForExitAsync();
            var jobs = supervisor.Jobs();
            Assert(jobs.Count == 1 && jobs[0].Record.SessionId == id && jobs[0].WorkerAlive(), "Original worker survives gateway kill");
            var ledger = new CommandReceiptLedger(Path.Combine(root, "receipts", "ledger.json"));
            var history = new CommandHistoryStore(Path.Combine(root, "history", "profile"), false);
            server = new LocalMcpServer(18969, workspace, "", "", true, new string('a', 64), _ => {},
                receiptLedger: ledger, commandHistory: history, commandSupervisor: supervisor);
            // The server has already restored the job into its own dispatcher.
            // Test the same underlying task through desktop APIs and the persisted journal.
            var recovered = server.DesktopCommandSnapshots();
            Assert(recovered.Any(row => row.SessionId == id && row.Active), "Original session recovered by the new gateway");
            File.WriteAllText(Path.Combine(workspace, "release"), "");
            deadline = DateTime.UtcNow.AddSeconds(15);
            while (DateTime.UtcNow < deadline && server.DesktopCommandSnapshots().Any(row => row.SessionId == id && row.Active)) await Task.Delay(50);
            var output = await server.DesktopCommandOutputAsync("default", id);
            Assert(output["state"]!.GetValue<string>() == "exited" && output["output"]!.GetValue<string>() == "startedfinished", "Recovered worker retains output and exits: "+output.ToJsonString()+"; durable="+System.Text.Json.JsonSerializer.Serialize(readyJob.ReadStatus()));
            deadline = DateTime.UtcNow.AddSeconds(3);
            while (DateTime.UtcNow < deadline && ledger.OwnReceipt("default", "crash-recovery", "__local_admin__")["state"]!.GetValue<string>() != "exited") await Task.Delay(50);
            Assert(ledger.OwnReceipt("default", "crash-recovery", "__local_admin__")["state"]!.GetValue<string>() == "exited", "Terminal receipt reconciled");
            Console.WriteLine("PASS: Windows gateway death, independent worker survival, recovered output and durable receipt");
        }
        finally
        {
            if (!fixture.HasExited) { fixture.Kill(entireProcessTree: false); await fixture.WaitForExitAsync(); }
            server?.Stop();
            foreach (var job in supervisor.Jobs()) if (!job.ReadStatus().Terminal) job.RequestCancel();
        }
    }
}
