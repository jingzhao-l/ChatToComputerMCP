# Troubleshooting

Use `chat-to-computer-mcp status` first. Never paste access tokens, Keychain exports, API keys, private configuration, tunnel profiles, raw logs with secrets, or a full working-directory archive into a public issue.

## Installation

**`npx` says the package cannot be found**

Verify the version and registry with `npm view chat-to-computer-mcp version`. For a pre-publication release candidate, install the checksum-verified GitHub tarball instead. A repository tag alone does not publish to npm.

**The Mac app is not installed**

Run `chat-to-computer-mcp status`. The release-specific bundle should be at `~/.local/share/chat-to-computer-mcp/releases/<version>/ChatToComputerMCP.app`. Install compiles locally and requires Swift/Xcode Command Line Tools.

**Windows build fails on missing SDK or PowerShell**

Use .NET **8 SDK** and Windows PowerShell on the intended Windows platform. Cross-compiling a Windows-targeted WPF project on macOS checks source/dependencies, but not Windows process behavior.

**An old app is still running**

The new package deliberately does not replace an active `local.filemcp` LaunchAgent. Keep the old app operational until a user-authorized, signed and rollback-protected migration is ready.

## Connection

For a step-by-step setup of the OpenAI Platform Tunnel ID, restricted runtime
API key, ChatGPT workspace association and custom Plugin creation, start with
[Connect ChatGPT](CONNECT_CHATGPT.md) or
[简体中文：配置 ChatGPT Tunnel](CONNECT_CHATGPT.zh-CN.md).


**MCP endpoint unreachable**

Verify the selected tunnel provider, profile and credentials, then check the local runtime's connection status and Activity logs. Health listeners should be loopback-only. Remote MCP tools may require connection setup inside the client application.

**The app and tunnel-client run, but ChatGPT reports "Tunnel-client has not been seen"**

Check whether outbound `api.openai.com:443` is reachable from the Mac. If direct HTTPS times out while the macOS system HTTPS proxy works, newer macOS builds automatically derive a **manual system HTTP/HTTPS proxy** for OpenAI tunnel control-plane calls (without routing the local `127.0.0.1` MCP server through it). Explicit `CONTROL_PLANE_HTTP_PROXY`, `TUNNEL_CLIENT_HTTP_PROXY`, `HTTPS_PROXY`, `https_proxy`, `ALL_PROXY` and `all_proxy` still take precedence. PAC-only, authenticated, or unresolvable proxy setups require explicit configuration; the app does not infer credentials.

A manual LaunchAgent override such as `HTTPS_PROXY=http://127.0.0.1:15556` is preserved when the GUI or installer rewrites its own login item. Only explicitly supported network overrides are retained; unrelated environment variables, including API keys, are never copied. After changing the LaunchAgent plist, reload it only when no local MCP tasks are active. `launchctl bootstrap` and `launchctl print` verify the service; an established tunnel proxy connection plus a **real ChatGPT MCP tool call** verifies end-to-end recovery. Installing a new release does not restart running tasks.

On macOS the app also inspects the bundled tunnel-client's last successful
control-plane poll through its private loopback health endpoint. A newly
spawned process alone is displayed as **Connecting to OpenAI**, not
**Connected**. If there has been no successful poll for three minutes the app
reports **Reconnecting**, preserves ongoing commands and lets the tunnel
client's built-in retry/backoff self-heal first. After a further minute of
confirmed stalling, an auto-connected session may restart its tunnel only if
there are no active commands, workspace operations or CUA work. On macOS,
the watchdog re-reads the current health probe immediately before requesting
transport termination, and checks local readiness and idle work again. A fresh
poll or an unavailable diagnostic vetoes a queued restart. Previous poll
evidence is cleared as soon as the runtime leaves its running state. Recovery
attempts have a five-minute cooldown; deliberate Disconnect turns them off.
After Mac wake the watchdog rechecks immediately; if the local service has
already stopped or failed, it schedules an immediate reconnect. The Activity
log records the wake recheck result when a poll health response arrives.
The isolated macOS CI test also injects TCP resets into a separate local
control-plane endpoint while running the real vendored tunnel-client, and
verifies successful polling resumes without a process restart. This does not
interrupt production ChatGPT connections. A healthy poll is not a
substitute for a real ChatGPT tool invocation or permanent network uptime.
On both platforms, a missing, malformed or implausible poll metric returns to
Connecting (unverified), not Reconnecting: a failed local diagnostic is not
proof of a stalled cloud transport. Automatic recovery requires a current
valid stale-poll observation; a later valid probe can restore Connected.
For diagnosis, the cloud probe emits a bounded `cloud_probe`
classification only when its health/reason changes (also on a new tunnel
attempt). Look in the macOS transport system log or Windows Activity log.
`listener_unready` identifies local listener readiness; `probe_unavailable`,
`probe_timeout`, and `probe_truncated` identify failed local probes;
`locator_missing` means the per-attempt local health URL file is absent, not
that cloud polling failed. The locator is stored under the private persistent
tunnel-profile directory rather than OS temporary storage and is removed
when its owning transport stops. This prevents temporary-file cleanup from
leaving an otherwise live tunnel indefinitely unverified.
`metric_missing_or_invalid` and `metric_outside_attempt` identify unusable
observations; `no_successful_poll`, `poll_stale` and `poll_fresh` describe
valid poll evidence. These labels do not disclose raw output or credentials,
prove provider fault, or change the recovery thresholds.
Physical lid-close/sleep is not forced on a user machine during automated tests.

**A new signed Mac app is waiting for Keychain access**

macOS may prompt again after a code-signing identity change. Review and approve legitimate OS prompts on the Mac itself. Never edit Keychain ACLs to bypass authorization or disclose credentials in chat.

**Auto-connect refuses to turn on**

Check whether the original `local.filemcp` LaunchAgent is loaded. The new installation refuses potentially competing profiles by default. Configure a genuinely distinct profile and perform a deliberate migration before enabling automatic connections.

### CUA tools are missing from a connected cloud chat

When this build receives an authenticated MCP `tools/list` request, Activity
records a `catalog_discovery` line with the protocol family, listener role,
principal class, total tool count, CUA tool count and serialized response
size. For the ordinary host, expect `listener=host` and `cua=15` independently
of shell permission. `principal=shared_or_local` does not identify a chat;
`verified_client` identifies the authentication class, not a conversation.
No tokens, client IDs, request bodies, tool arguments or workspace paths
are logged by this diagnostic. Unauthorized requests do not produce it.

Refresh the existing connector's tool metadata and compare the local Activity
event with the client's imported tools. A missing event is not proof of a
specific transport failure (the client may reuse its saved catalog). An event
with all 15 CUA tools proves only local response generation, not delivery,
cloud import, OS permissions or successful CUA execution. Do not enable
Guest, grant additional apps or disable authentication just to discover tools.

### macOS intermittent disconnection

When the gateway is available again, inspect the gateway crash reports in
`~/Library/Logs/DiagnosticReports` and the OS transport lifecycle log:

```sh
/usr/bin/log show --last 2h --style compact \
  --predicate 'subsystem == "local.chat-to-computer-mcp" AND category == "transport"'
```

The lifecycle events distinguish cloud health changes, watchdog-requested
transport restarts, actual child exits and scheduled recoveries. They contain
only event classifications, ephemeral attempt IDs and numeric status/backoff
information, not raw tunnel output, URLs or credentials. A child restart does
not itself prove an upstream outage; correlate the reason and exit event
before diagnosing it. A local listener failure now invalidates readiness and retries its loopback bind independently, retaining the gateway state. A crash report showing SIGABRT in the command-output
reader is a gateway failure, not a cloud connectivity failure.

## Workspaces and commands

**`workspace_call` says a workspace is unknown**

The user must approve that exact folder in Workspaces. An idle additional root can be granted live; default/global settings require reconnect and OAuth grant changes require renewed authorization. The default workspace remains accessible via direct tools.

**A command is rejected because a directory is occupied**

Two active commands cannot safely share the same cwd tree. Use distinct Git worktrees or await/cancel the owning command. The total command capacity is configurable (4–16, default 8).

**A command reaches outside its cwd**

A shell is not sandboxed. Disable Shell permission for clients you do not trust; use OS-level isolation for untrusted automation.

**A command session is “unknown or expired”**

The runtime retains bounded session/history data. Durable receipt status is separate, and opted-in live workers can reattach after gateway restart; a missing session does not establish absence of side effects. Do not blindly repeat a non-idempotent command because a receipt is missing—check the actual files and processes first.

## Background service on Mac

```bash
chat-to-computer-mcp launchagent status
chat-to-computer-mcp launchagent disable
```

Default `enable` starts after future user login and restarts abnormal exits. `--always` also reopens after ordinary Quit. To stop repeated launch attempts, disable the independent new service. The original FileMCP agent is not touched.

## Release and automated publishing

**Manual npm publish returns EOTP**

Being logged in is not enough for a publish requiring 2FA. Run the regular
`npm publish` command interactively and complete npm's browser challenge.
Do not send an OTP through chat, disable 2FA or use a bypass token.

**The CLI reports success but npm only shows `0.0.0-stage`**

A first-time direct publish may still be processing in npm's malware scanning
queue. Check `npm stage list chat-to-computer-mcp`. If it is empty, do not
interpret the placeholder as a manual stage awaiting approval. Check that
version `0.1.0` becomes installable and `latest` points at it; don't upload
the same version again while processing.

**OIDC publish says “Unable to authenticate”**

Verify the npm package's Trusted Publisher owner, repository and exact `publish-npm.yml` filename; select **Allow npm publish**. GitHub-hosted runners are required, not self-hosted. See [Publishing](PUBLISHING.md).

**GitHub Verify jobs fail without starting**

A known GitHub Actions account/billing condition can reject all hosted runners before any test starts. Check the job annotations and GitHub Billing & plans; a “failure” without a runner and steps is not a source test failure.

**npm version already exists**

npm versions are immutable. Do not force overwrite or unpublish to reuse a version. Update `package.json`, test and publish a new version/tag instead.

## Windows connection recovery and HTTP capacity

Check the current provider, poll freshness and redacted Activity diagnostics. A spawned tunnel is not yet a connected cloud transport. Both platforms have a 32 accepted-socket ceiling, absolute 15-second request-read and separate response-write deadlines; these are not command execution timeouts. Windows uses its own per-user startup supervisor and checks on system resume. Allow automatic transport recovery only when explicitly configured; inspect task state before forcing reconnect. See [platform parity](PLATFORM_PARITY.md).

## Optional CUA

Check the locally installed package version and `chat-to-computer-mcp cua status`. The driver and browser runtime are separate installs; native OS permissions and app/origin grants are separate from workspace approval. Do not use foreground or Guest as an automatic fallback. See [CUA](CUA.md) for exact grant syntax, observation/receipt recovery and Guest opt-in.


## Windows short commands fail with Job Object assignment errors

Older versions started a process before attaching it to a Job Object. A
short-lived tool could finish before attachment; an incompatible parent job
can also deny assignment. In v0.7.6 supervised processes are created inside
a dedicated kill-on-close job, with exact membership verified before resume.
A creation or membership error fails closed; there is no uncontained or
breakaway retry. The separately approved one-shot CUA application launcher
retains its intentionally different lifecycle. Do not disable job cleanup
or elevate the gateway to work around an error. Report the Windows version,
redacted error and whether the gateway itself is running inside a restricted job.
