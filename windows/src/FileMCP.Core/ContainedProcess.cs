using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

namespace FileMCP.Core;

// All in-process launches share this gate while inheritable pipe handles are
// being prepared. The native launch additionally supplies an explicit handle
// allowlist; it must never inherit another command's pipes or a job handle.
internal static class ProcessLaunchGate
{
    internal static readonly object Sync = new();
    internal static Process Start(ProcessStartInfo info)
    {
        lock (Sync)
        {
            try { return Process.Start(info) ?? throw new FileMcpException("Process did not start."); }
            catch (Win32Exception ex) { throw new FileMcpException($"Could not launch process: {ex.Message}", ex.NativeErrorCode); }
        }
    }
    internal static bool Start(Process process)
    {
        lock (Sync) return process.Start();
    }
}

internal sealed class ContainedProcess : IDisposable
{
    internal Process Process { get; }
    internal WindowsJob? Job { get; }
    internal StreamWriter StandardInput { get; }
    internal StreamReader StandardOutput { get; }
    internal StreamReader StandardError { get; }
    internal bool HasExited => Process.HasExited;
    internal int ExitCode => Process.ExitCode;
    internal Task WaitForExitAsync(CancellationToken token = default) => Process.WaitForExitAsync(token);
    internal bool WaitForExit(int milliseconds) => Process.WaitForExit(milliseconds);
    internal void Kill(bool entireProcessTree) => Process.Kill(entireProcessTree);
    private int _disposed;

    private ContainedProcess(Process process, WindowsJob? job, StreamWriter stdin, StreamReader stdout, StreamReader stderr)
    {
        Process = process;
        Job = job;
        StandardInput = stdin;
        StandardOutput = stdout;
        StandardError = stderr;
    }

    internal static ContainedProcess Start(ProcessStartInfo info, bool contain = true)
    {
        if (!OperatingSystem.IsWindows() || !contain)
        {
            var process = ProcessLaunchGate.Start(info);
            try { return new(process, null, process.StandardInput, process.StandardOutput, process.StandardError); }
            catch { ProcessRunner.KillProcessTree(process); process.Dispose(); throw; }
        }

        // The gateway targets Windows 10/11. PROC_THREAD_ATTRIBUTE_JOB_LIST
        // assigns the child during CreateProcess, not after the executable
        // has started running (or already exited). No breakaway fallback.
        if (!info.RedirectStandardInput || !info.RedirectStandardOutput || !info.RedirectStandardError ||
            info.UseShellExecute || info.Arguments.Length != 0 ||
            !string.IsNullOrEmpty(info.UserName) || string.IsNullOrWhiteSpace(info.FileName) ||
            info.FileName.Contains('"') || info.FileName.Contains('\0') ||
            info.WorkingDirectory.Contains('\0') || info.ArgumentList.Any(a => a.Contains('\0')) ||
            info.Environment.Any(p => p.Key.Contains('\0') || p.Value?.Contains('\0') == true))
            throw new FileMcpException("Invalid contained process start configuration.");
        lock (ProcessLaunchGate.Sync) return StartWindows(info);
    }

    // The CRT/CommandLineToArgvW quoting convention: escape backslashes only
    // before a quote and at the end of a quoted argument. Quote as needed, so
    // empty arguments and paths containing whitespace survive unchanged.
    // Preserve .NET ArgumentList's unquoted simple arguments, especially
    // cmd.exe switches whose parser is not the CRT argv parser.
    internal static string QuoteArgument(string value, bool alwaysQuote = false)
    {
        if (!alwaysQuote && value.Length != 0 && !value.Any(c => char.IsWhiteSpace(c) || c == '"'))
            return value;
        var builder = new StringBuilder().Append('"');
        var slashes = 0;
        foreach (var ch in value)
        {
            if (ch == '\\') { slashes++; continue; }
            if (ch == '"') builder.Append('\\', slashes * 2 + 1).Append('"');
            else builder.Append('\\', slashes).Append(ch);
            slashes = 0;
        }
        return builder.Append('\\', slashes * 2).Append('"').ToString();
    }

    private static Encoding WithoutUtf8Preamble(Encoding encoding) =>
        encoding.CodePage == Encoding.UTF8.CodePage ? new UTF8Encoding(false) : encoding;

    private static ContainedProcess StartWindows(ProcessStartInfo info)
    {
        WindowsJob? job = null;
        Process? process = null;
        StreamWriter? stdin = null;
        StreamReader? stdout = null, stderr = null;
        SafeFileHandle? nativeProcess = null, nativeThread = null;
        try
        {
            job = WindowsJob.Create();
            using var input = PipePair.Create(parentWrites: true);
            using var output = PipePair.Create(parentWrites: false);
            using var error = PipePair.Create(parentWrites: false);
            using var attributes = new Attributes(
                [input.Child.DangerousGetHandle(), output.Child.DangerousGetHandle(), error.Child.DangerousGetHandle()],
                job.Handle);
            var startup = new StartupInfoEx
            {
                Startup = new StartupInfo
                {
                    Size = (uint)Marshal.SizeOf<StartupInfoEx>(), Flags = 0x100, // STARTF_USESTDHANDLES
                    StdInput = input.Child.DangerousGetHandle(), StdOutput = output.Child.DangerousGetHandle(),
                    StdError = error.Child.DangerousGetHandle()
                },
                Attributes = attributes.Pointer
            };
            // ProcessStartInfo.Environment already expresses the caller's
            // exact inherited or explicitly cleared environment.
            var block = string.Join("\0", info.Environment.OrderBy(p => p.Key, StringComparer.OrdinalIgnoreCase)
                .Select(p => p.Key + "=" + p.Value)) + "\0\0";
            var environment = Marshal.StringToHGlobalUni(block);
            try
            {
                var command = new StringBuilder(QuoteArgument(info.FileName, alwaysQuote: true));
                foreach (var argument in info.ArgumentList) command.Append(' ').Append(QuoteArgument(argument));
                const uint flags = 0x00000004 | 0x00000400 | 0x00080000; // suspended, Unicode environment, extended startup
                if (!CreateProcessW(Path.IsPathFullyQualified(info.FileName) ? info.FileName : null,
                        command, IntPtr.Zero, IntPtr.Zero, true, flags | (info.CreateNoWindow ? 0x08000000u : 0),
                        environment, string.IsNullOrWhiteSpace(info.WorkingDirectory) ? null : info.WorkingDirectory,
                        ref startup, out var created))
                    throw NativeError("Could not launch process inside Windows Job Object");
                nativeProcess = new SafeFileHandle(created.Process, true);
                nativeThread = new SafeFileHandle(created.Thread, true);
                // Obtain a stable .NET process handle before resuming. It
                // remains valid even when a very short command exits.
                process = System.Diagnostics.Process.GetProcessById(checked((int)created.ProcessId));
                if (!job.Contains(process.Handle))
                    throw new FileMcpException("Windows process was not assigned to its exact job; refusing to resume.");
                input.Child.Dispose(); output.Child.Dispose(); error.Child.Dispose();
                stdin = new StreamWriter(input.TakeParent(FileAccess.Write),
                    WithoutUtf8Preamble(info.StandardInputEncoding ?? Console.InputEncoding), 4096);
                stdout = new StreamReader(output.TakeParent(FileAccess.Read),
                    info.StandardOutputEncoding ?? Console.OutputEncoding, true, 4096);
                stderr = new StreamReader(error.TakeParent(FileAccess.Read),
                    info.StandardErrorEncoding ?? Console.OutputEncoding, true, 4096);
                if (ResumeThread(nativeThread) != 1) throw NativeError("Could not resume contained Windows process");
                return new ContainedProcess(process, job, stdin, stdout, stderr);
            }
            finally { Marshal.FreeHGlobal(environment); }
        }
        catch
        {
            // Even failure between CreateProcess and ResumeThread is covered
            // by the preassigned kill-on-close job.
            if (nativeProcess is { IsInvalid: false, IsClosed: false })
                _ = TerminateProcess(nativeProcess, 1); // also cover unexpected membership failure before resume
            job?.Dispose();
            CloseStreams(stdin, stdout, stderr);
            process?.Dispose();
            throw;
        }
        finally { nativeThread?.Dispose(); nativeProcess?.Dispose(); }
    }

    public void Dispose()
    {
        if (Interlocked.Exchange(ref _disposed, 1) != 0) return;
        Job?.Dispose();
        CloseStreams(StandardInput, StandardOutput, StandardError);
        Process.Dispose();
    }

    private static void CloseStreams(params IDisposable?[] streams)
    {
        foreach (var stream in streams)
            try { stream?.Dispose(); }
            catch (Exception ex) when (ex is IOException or InvalidOperationException) { }
    }

    private static FileMcpException NativeError(string operation)
    {
        var code = Marshal.GetLastWin32Error();
        return new($"{operation}: {new Win32Exception(code).Message}", code);
    }

    private sealed class PipePair(SafeFileHandle parent, SafeFileHandle child) : IDisposable
    {
        private SafeFileHandle? _parent = parent;
        internal SafeFileHandle Child { get; } = child;
        internal static PipePair Create(bool parentWrites)
        {
            var security = new SecurityAttributes { Size = (uint)Marshal.SizeOf<SecurityAttributes>(), Inherit = true };
            if (!CreatePipe(out var read, out var write, ref security, 0))
                throw NativeError("Could not create process pipe");
            var p = parentWrites ? write : read;
            var c = parentWrites ? read : write;
            if (!SetHandleInformation(p, 1, 0))
            {
                var failure = NativeError("Could not make parent pipe private");
                p.Dispose(); c.Dispose(); throw failure;
            }
            return new PipePair(p, c);
        }
        internal FileStream TakeParent(FileAccess access)
        {
            var handle = _parent ?? throw new InvalidOperationException("Pipe already transferred.");
            var stream = new FileStream(handle, access, 4096, isAsync: false);
            _parent = null;
            return stream;
        }
        public void Dispose() { _parent?.Dispose(); Child.Dispose(); }
    }

    private sealed class Attributes : IDisposable
    {
        internal IntPtr Pointer { get; private set; }
        private IntPtr _handles, _jobs;
        private bool _initialized;
        internal Attributes(IntPtr[] handles, IntPtr job)
        {
            try
            {
                nuint bytes = 0;
                _ = InitializeProcThreadAttributeList(IntPtr.Zero, 2, 0, ref bytes);
                if (bytes == 0) throw NativeError("Could not size process attributes");
                Pointer = Marshal.AllocHGlobal(checked((nint)bytes));
                if (!InitializeProcThreadAttributeList(Pointer, 2, 0, ref bytes))
                    throw NativeError("Could not initialize process attributes");
                _initialized = true;
                _handles = Marshal.AllocHGlobal(handles.Length * IntPtr.Size);
                Marshal.Copy(handles, 0, _handles, handles.Length);
                if (!UpdateProcThreadAttribute(Pointer, 0, 0x00020002, _handles,
                        (nuint)(handles.Length * IntPtr.Size), IntPtr.Zero, IntPtr.Zero))
                    throw NativeError("Could not restrict inherited process handles");
                _jobs = Marshal.AllocHGlobal(IntPtr.Size);
                Marshal.WriteIntPtr(_jobs, job);
                if (!UpdateProcThreadAttribute(Pointer, 0, 0x0002000d, _jobs,
                        (nuint)IntPtr.Size, IntPtr.Zero, IntPtr.Zero))
                    throw NativeError("Could not assign creation-time Windows Job Object");
            }
            catch { Dispose(); throw; }
        }
        public void Dispose()
        {
            if (_initialized) DeleteProcThreadAttributeList(Pointer);
            Marshal.FreeHGlobal(Pointer); Marshal.FreeHGlobal(_handles); Marshal.FreeHGlobal(_jobs);
            Pointer = _handles = _jobs = IntPtr.Zero;
            _initialized = false;
        }
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct SecurityAttributes
    {
        internal uint Size;
        internal IntPtr Descriptor;
        [MarshalAs(UnmanagedType.Bool)] internal bool Inherit;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct StartupInfo
    {
        internal uint Size;
        internal IntPtr Reserved, Desktop, Title;
        internal uint X, Y, XSize, YSize, XCountChars, YCountChars, FillAttribute, Flags;
        internal ushort ShowWindow, ReservedSize;
        internal IntPtr Reserved2, StdInput, StdOutput, StdError;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct StartupInfoEx
    {
        internal StartupInfo Startup;
        internal IntPtr Attributes;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct ProcessInformation
    {
        internal IntPtr Process, Thread;
        internal uint ProcessId, ThreadId;
    }
    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool CreatePipe(out SafeFileHandle read, out SafeFileHandle write, ref SecurityAttributes security, uint size);
    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetHandleInformation(SafeFileHandle handle, uint mask, uint flags);
    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool InitializeProcThreadAttributeList(IntPtr list, int count, uint flags, ref nuint size);
    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool UpdateProcThreadAttribute(IntPtr list, uint flags, nuint attribute, IntPtr value, nuint size, IntPtr previous, IntPtr returnedSize);
    [DllImport("kernel32.dll")]
    private static extern void DeleteProcThreadAttributeList(IntPtr list);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool CreateProcessW(string? application, StringBuilder command, IntPtr processAttributes, IntPtr threadAttributes,
        [MarshalAs(UnmanagedType.Bool)] bool inherit, uint flags, IntPtr environment, string? cwd, ref StartupInfoEx startup, out ProcessInformation created);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint ResumeThread(SafeFileHandle thread);
    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool TerminateProcess(SafeFileHandle process, uint exitCode);
}
