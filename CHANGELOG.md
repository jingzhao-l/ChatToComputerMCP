# Changelog

## [Unreleased]

## [0.7.7] — 2026-12-28

- macOS reads fragmented CUA observations incrementally. Window and policy validation runs on a bounded cadence during read-only transfers and again before accepting a response. Actions retain per-read checks. No automatic input replay.
- Synchronous commands wake as soon as output drains and still require a confirmed process exit. Interactive pipe readers no longer queue behind lower-priority work. Login shell setup, command cancellation and descendant cleanup are preserved.

- Windows independent workers preserve fixed-stage, credential-free native failure diagnostics in their private status, tolerate a bounded transient atomic-publication sharing conflict without replaying commands, and distinguish post-launch supervision failure from startup failure. Add real worker refusal and sharing-conflict regression coverage, including Windows access-denied error 5 without changing file permissions or attributes. Both hosted Windows architectures passed the native recovery tests. The historical intermittent launch failure and historical cloud outage remain under investigation.

- Revalidate cloud polling and local gateway readiness immediately before a queued macOS watchdog restart; preserve active commands and CUA work, and clear obsolete connection evidence during stop/reconnect. Add native runtime regressions for stale watchdog requests, missing diagnostics, busy/idle recovery and preserved local authentication.

## [0.7.6] — 2026-12-08

- On Windows, place supervised subprocesses into a dedicated kill-on-close Job Object at creation time; verify membership while suspended before resuming. This removes the start/attach race for short-lived searches and prevents uncontained startup of supervised command and stdio workers. Limit inherited handles to the child's own stdio pipes; preserve the separate one-shot app launch behavior.
- Add Windows regression coverage for 12 concurrent exact argv/stdout/stderr/exit-status round trips, 16 fast command exits and a refused invalid launch; retain existing descendant cleanup and CUA regressions.
- Record authenticated MCP catalog discovery counts and response size on both platforms without recording credentials or tool arguments. Clarify the distinction between server discovery, cloud import and local CUA authorization.
- Give the full macOS Verify job a realistic runner budget and separate native release steps for useful failure evidence; individual test assertions are unchanged.
- Supersedes the unpublished v0.7.5 tag (ARM64 release job was cancelled before any npm upload); the old tags are not moved.

## [0.7.5] — 2026-12-06

- Isolate blocking macOS subprocess readers and managed waiters from the shared dispatch pool; use monotonic deadlines for command timeout and process-group termination. Preserve reader-owned handles and terminal-output ordering.
- Make detached-pipe regression fixtures native and synchronized, retain the original timing budget and test 12 concurrent drains.
- Verify all 15 CUA tool names on legacy MCP with shell disabled on macOS and Windows, as well as the existing modern MCP contract; clarify connector refresh versus local CUA authorization.
- Supersedes the unpublished v0.7.4 tag (native ARM64 quality gate failed). Includes durable private tunnel-health locators.

## [0.7.4] — 2026-12-03

- Keep OpenAI tunnel health locators in private persistent profile storage on both platforms, clean them on transport shutdown, and distinguish a missing locator from a cloud outage. Prevent OS temporary-file cleanup from masking a live connection.

## [0.7.3] — 2026-12-01

- Verify registry version, commit and integrity metadata before the protected GitHub release; allow up to 45 minutes for accepted npm uploads to become visible, and refuse to publish if the registry version inventory cannot be obtained.

- Distinguish local listener unavailability, failed/truncated/timed-out health probes and valid stale cloud polling on both platforms, with credential-free transition diagnostics and unchanged recovery policy.

## [0.7.2] — 2026-11-29

- Make macOS Settings follow the same selected-release contract as the CLI after rollback: verify the exact launch pointer, unlinked bundle layout, signature and live signing-team continuity before installation success or idle activation. Refuse stale selections and corrupted bundles without restarting live services.
- Revalidate repeated CLI installation of the selected release instead of reporting success for a damaged app.

- Repair macOS update installation after rollback: verify and reselect a retained newer signed bundle without rebuilding or restarting the running service. Refuse broken or unsafe active-release pointers instead of silently reporting another version.

## [0.7.1] — 2026-11-28

- Bound Windows pipe-drain completion, seal terminal output, cancel stalled readers, and dispose process handles on both successful and failed launches.

- Recover a failed or cancelled local MCP listener with bounded rebind backoff on macOS and Windows without dropping the gateway's workspace and command state; invalidate stale readiness and prevent listener resurrection after explicit shutdown.

- Harden subprocess descriptor ownership, failure handling, bounded stdin writes and Windows process-handle cleanup; block watchdog restarts while accepted workspace requests remain and reject incomplete health probes.

- Prevent macOS gateway aborts caused by command or managed-process pipe readers racing a forced FileHandle close. Readers exclusively own their handles, stop on a bounded poll, and report incomplete synchronous output rather than crashing the service.
- Record credential-free macOS transport lifecycle transitions, watchdog decisions, exits and recovery delays in the native system log for outage diagnosis.
- Require current valid control-plane health evidence on macOS and Windows; missing/malformed/future poll metrics no longer cause false stall recovery or poison subsequent valid observations.

## [0.7.0] — 2026-11-24

- Add native background CUA visual-only observations, independent window geometry/DPI checks, same-process window handoff, bounded complex control actions and safe typed refusal recovery.
- Add optional fresh post-action observation, worker timings, permission preflight and actual driver capability reporting. Preserve durable action receipts across a failed read.
- Explicit direct Windows driver, foreground continuity/event monitoring, bounded worker lifetime and synchronized cleanup; no foreground or Guest fallback.
- Exercise native CUA protocol and checksum-pinned driver negotiation and platform-native permission diagnostics on four native architectures; keep real Chromium regression and formal desktop acceptance distinct.
- Fix Windows supervisor test readiness publication and serialize worker-status refresh to avoid concurrent stale status application.

## [0.6.2] — 2026-11-24

- Fix Intel SDK process working-directory compatibility without changing gateway cwd; reject already-cancelled subprocesses before spawn.
- Prevent stale queued Mac starts from surviving an explicit stop, cancel bootstrap safely, and verify restart of the same profile and listener.
- Preserve Windows early HTTP rejection delivery when requests are fragmented; add OAuth protected-resource discovery and security response headers.
- Gate stable publication on native Windows ARM64 base runtime and installation as well as Apple Silicon/Intel Mac and Windows x64.

- Bound Windows HTTP concurrency and absolute request/response deadlines to the macOS limits; close tracked sockets on shutdown and test resource exhaustion with real loopback connections.
- Add verified Intel macOS vendor binaries and native build gate, sealing unsigned vendor copies in the app without changing upstream files.
- Check native base MCP schemas, security annotations and permission profiles against a shared contract; generate and validate the inventory and bilingual desktop navigation docs.
- Align Windows OAuth discovery metadata and desktop navigation order with macOS; synchronize current architecture, security, migration, installation and update documentation.
- Serialize stable publication and reject stale versions; verify npm and GitHub release read-back.
- Add a native Windows ARM64 base-runtime, packaged-app and npm source installer CI job; physical-device/provider acceptance remains separate.

## [0.6.1] — 2026-11-24

- Fix Windows CUA private-file creation when Windows PowerShell cannot load its Security module. Production CLI and real gateway tests now use the same direct .NET ACL implementation with owner/ACL read-back, before writing private contents. Driver ZIP extraction also avoids PowerShell module autoload.
- Explicit extension closure waits for any concurrent retirement before acknowledging closure; guest exclusivity is retained until cleanup.
- Keep the original v0.6.0 source tag immutable: its Windows CUA fixture failed before npm publication. No release gate or permission requirement is bypassed.

## [0.6.0] — 2026-11-24

- Integrate optional Cua Driver 0.61.0 native background window control on macOS and Windows: application grants, exact PID/window leases, bounded observation, input, menus, geometry and independent verification.
- Negotiate the pinned driver's tool contract, bind one-use observations to each lease, preserve durable action receipts, reject unsafe foreground/global input and retire failed workers without replay.
- Add optional pinned Playwright 1.65.1 headless browser, origin-scoped sessions, tabs, frames, verification, dialogs and explicitly granted bounded file transfer.
- Independent Guest/VM is off by default, including existing configurations; local interactive opt-in is mandatory. Guest-only relays have distinct credentials and no host-tool routes. Revocation invalidates prior Guest leases without interrupting normal browser/host CUA.
- Preserve the existing workspace, command, OAuth, updater and transport features. Idle update activation refuses active CUA work; release gates include native CUA and real Chromium/guest-transport regression.
- CUA is locally authorized and requires a separate driver installation. Real app compatibility, user-desktop non-interference, Windows ARM64 and live VM/provider acceptance remain separately unverified; shared tunnel credentials are not authenticated Chat identities.

## [0.5.1] — 2026-11-24

- Correct the Windows FIFO ordering fixture to use explicit .NET file I/O and
  check both predecessor and successor terminal receipts, exact order and
  cancelled-job absence. The v0.5.0 native Windows gate failed before npm
  publication; its immutable source tag is retained for audit.

## [0.5.0] — 2026-11-24

- Make approved workspaces first-class MCP routing targets, with local live
  add/revoke, per-workspace policies and verified OAuth grant binding.
- Add bounded shared FIFO scheduling, local command history, structured activity
  audit, and live cancellation/output for short and long commands.
- Add opt-in independent long-task workers with original-session recovery after
  gateway restart, durable receipt reconciliation and no blind replay.
- Add opt-in restricted Linux container shell for locally approved immutable
  Docker images; missing engines/images fail closed rather than run host shell.
- Add connection identity and owner-scoped task discovery; a shared OpenAI
  tunnel remains a shared principal, not an authenticated conversation.
- Preserve local jobs when a transport exits, and align Windows cloud-poll
  health, wake/recovery, proxy discovery, fragmented log redaction and
  directory-level command collision checks with macOS.
- Reorganize both native desktops into seven sections, with adaptive navigation,
  remembered geometry, diagnostic log controls and idle update activation.
- Add Windows Cloudflare login cancellation, certificate rollback and profile
  mutex ownership fixes. Keep OS-specific implementations native.
- This independent release excludes the separate experimental CUA branch.
  Local Docker and live provider/Windows device acceptance are not implied by
  source compilation; see the platform parity and independent-task docs.

## [0.4.4] — 2026-11-23

- Fix macOS GUI being permanently stuck on **Connecting to OpenAI** even
  while the real tunnel is connected. Official tunnel-client v0.0.12 omits
  cloud polling metrics unless health is run with
  `--require-control-plane-poll`; the GUI watchdog now requests that data.
- Enforce the actual bundled health CLI contract in native regression tests,
  separately validating real connected polling and preserving prior releases.

## [0.4.3] — 2026-11-23

- Fix the normal CLI updater on npm 12, which emits a one-element JSON
  array for the latest dist-tag instead of npm 11's single JSON string.
  Reject malformed or multiple-version registry responses without guessing.
- Run CLI and native macOS GUI npm source updates from separate private,
  manifest-free temporary directories so a development repository cannot
  override the official requested package with an older local CLI.
- Reuse the existing locally available macOS signing certificate when
  upgrading a signed version, while retaining the strict original
  signing-team compatibility gate and Keychain identity protection.
- Validate the macOS wake notification recovery hook with an injected
  native AppKit wake event, including immediate retry when the tunnel is
  already stopped and a recorded follow-up poll result; exercise real vendor TCP
  resets and polling recovery against an isolated loopback control plane.
  Production OpenAI traffic and active user tasks are never fault-injected.

## [0.4.2] — 2026-11-23

- Fix clean Windows npm installation by including `package.json` in the
  temporary native source-build directory before resolving the versioned
  Windows archive name. Native build and runtime tests already succeeded, but
  the isolated npm installer stage lacked this manifest in v0.4.1.
- Preserve v0.4.1 as an immutable historical tag; its npm publication was
  blocked by the Windows clean-install release gate.

## [0.4.1] — 2026-11-23

- Add macOS OpenAI tunnel supervision using the bundled client health endpoint:
  verify recent successful cloud polls, distinguish process startup from actual
  connection, recheck after sleep/wake, and recover sustained idle stalls without
  interrupting active synchronous commands or long-running sessions.
- Add bounded retry and watchdog regressions for stale, missing and fresh polls.
- Added owner-verified `command_receipt_status` on macOS and Windows: a verified OAuth client may read its own salted, durable command state after app restart; other clients and legacy unowned receipts fail closed. A receipt is never claimed as a reattached subprocess.
- Fix OpenAI Secure MCP Tunnel control-plane proxy handling on macOS:
  forward explicit proxy settings, detect manually configured system HTTP/HTTPS
  proxy when no explicit override exists, and bypass the local MCP loopback.
- Retain proxy overrides when the GUI or npm installer regenerates the
  ChatToComputerMCP LaunchAgent, without copying unrelated secrets.
- Prevent the npm installer test in a temporary HOME from stopping the user's
  real macOS LaunchAgent; add native proxy, login-agent and migration regressions.
- Pass OpenAI tunnel proxy variables through the Windows native runtime.
- Derive Windows release archive names from the package version rather than
  leaving CI and native smoke tests pinned to a prior release.
- Fix macOS source-built app bundle sealing: sign the completed bundle
  (ad-hoc by default, explicit local identity optionally) and validate
  `codesign --verify --deep --strict` in source build and CI; see #15.

## [0.4.0] — 2026-11-23

- Raised the minimum supported Node.js version to 24. Users on Node.js 20 must upgrade before using the new CLI. This is a compatibility change relative to v0.3.0.
- Production acceptance: latest main CI passes macOS, Windows native build/clean npm installation, and security scans.
- Prevent duplicate full CI runs for pull-request branch pushes; keep `main` push, pull-request and manual verification gates.
- Made Windows source-installer archive SHA-256 verification independent of the `Get-FileHash` PowerShell command, which failed in isolated Windows PowerShell 5.1 despite successful native compilation.
- Added a native Windows x64 clean-user npm tarball installation gate (offline source installation, CLI version, real local .NET app build, installed app readback, and legacy profile isolation) to CI and release validation.
- Updated GitHub Actions `checkout`, `setup-node`, `setup-go`, `setup-dotnet`, and `upload-artifact` to their verified Node 24 runtime major versions; existing build/test jobs are unchanged.
- Standardized the supported Node.js CLI runtime to 24+, pinned the repository toolchain, and ensured release tag validation runs after Node 24 setup. The CI guard now checks project engines and setup order in addition to GitHub Actions runtimes.
- Corrected the Windows concurrent-command MCP description and added a native eight-slot capacity/collision/cancellation regression.
- Reconciled the Cloudflare Windows parity audit with the implementation already integrated into main; live-provider and ARM64 validation remain outstanding.

## [0.3.0] — 2026-11-23

- Added native, opt-in update management on macOS and Windows:
  check and install a newer official npm release from the GUI without restarting
  active MCP sessions; automatic checks/installs while the app is running are
  off by default and configurable.
- Added CLI update check/install/status/enable/disable; atomic active-release
  pointer for Mac, retained versioned native builds, and an installer success
  postcondition. Existing FileMCP is never changed by updates.
- Regression tests cover SemVer validation, cross-platform updater policy,
  corrupt/symlinked configuration, launchagent safety, and native update GUI.
- The v0.2.0 tag did not publish to npm due to an OS-specific Linux npm
  test. v0.2.1 remained an internal release candidate; these features
  are included in the next stable 0.3.0 release.

The v0.2.0 Git tag was retained for audit but its npm publish workflow
stopped at the Linux package-test gate **before publication**. Version 0.2.1
supersedes that unpublished release candidate without rewriting tag history.
The cross-platform npm LaunchAgent test now verifies unsupported Linux
behavior instead of applying macOS-only assertions.

- Added safe no-shell file operations on macOS and Windows: file_info,
  create_directory, copy_file and move_file. File copies/moves refuse overwrite
  and symlink sources, validate workspace boundaries and have regression tests.
- Expanded Mac and Windows Tasks GUIs with bounded stdout/stderr, exit codes,
  output copy and folder reveal. Mac preserves session selection on refresh.
- Mac Cloudflare OAuth now offers explicit workspace scope approval (default
  workspace only by default), token-verified client ownership of command
  sessions, scoped tool isolation and GUI client revocation.
- Secure MCP Tunnel continues to use shared local authorization and does NOT
  cryptographically identify an individual ChatGPT conversation.
- macOS crash-safe command receipt journal (from 0.1.0 development main)
  persists idempotency tombstones and warns about interrupted work; it is not
  cross-restart process reattachment.
- Aligned macOS and Windows app/server/package version identifiers with 0.2.1,
  and expanded native regression tests and security/GUI documentation.


## [0.1.0] — 2026-11-22

Initial public npm source-installer release for ChatToComputerMCP:

- Cross-client local workspace gateway, approved multi-root routing and native GUI.
- Shared 4–16 command capacity and targeted cancellation.
- Source-only npm package that compiles the native desktop app locally.
- Optional macOS LaunchAgent with login startup, crash recovery and opt-in auto-connect.
- macOS native tests and clean-HOME package installation verified; Windows
  cross-target compilation verified but real-device end-to-end testing pending.
- Independent derivative of anhnv02/file-mcp, retaining Apache-2.0 attribution.


All notable changes will be documented in this file from the first public release onward.

## Historical development notes (integrated before v0.3.0)

- Added a compact macOS workspace overview, top navigation and a persistent light/dark appearance toggle.
- Improved connection-action contrast, workspace alignment and layout regression coverage across tabs, providers and runtime states.
- Updated setup documentation and added native screenshots for all macOS screens in light and dark appearance.

- Simplified Connection with an active-session summary, full-width MCP endpoint, grouped copy actions and collapsible Cloudflare management.

- Redesigned the OAuth login page with responsive light/dark styling, accessible code entry and explicit access details; styles use a per-response CSP nonce.

### Added

- Optional Cloudflare Tunnel provider (macOS): use a dashboard token or locally authenticated named tunnel with a public hostname. OAuth is the default; the legacy secret-URL mode is opt-in.
- Open-source project license and contribution/security documentation.
- GitHub Actions macOS and Windows CI verification.
- Reproducible source-archive packaging from tracked Git content only.
- Explicit provenance and checksum documentation for the vendored OpenAI `tunnel-client` binary.
- New FileMCP macOS app icon optimized for the Dock.
- Native Windows application with WPF UI, system-tray lifecycle, Windows Credential Manager storage, and x64/ARM64 release packaging.
- Windows parity integration coverage for filesystem containment, NTFS junction/reparse points, Git safe mode, Job Object process cleanup, MCP legacy/modern protocols, and tunnel runtime lifecycle.
- Cross-platform `save_conversation_to_codex` support for importing supplied conversations into Codex local history on macOS and Windows, with post-write app-server verification.
- Cross-platform `batch_read` support for combining up to 16 read-only file, search, and Git inspection operations into one MCP round trip.
- Cross-platform ranked `search_code` with multi-query single-pass scanning, transparent relevance signals, and coverage metadata.
- Cross-platform ripgrep-backed `grep` and `glob` tools modeled on coding-agent search: regex/literal patterns, glob and file-type filters, content/count/file output modes, context lines, newest-first file ordering, and `head_limit`/`offset` pagination.
- Bundled official ripgrep 15.2.0 binaries (macOS arm64, Windows x64/ARM64) with documented provenance, checksums, and license files.
- Per-tool-call timing and response-size log lines (tool name only; no arguments or content).
- Cross-platform `repo_overview` for factual repository structure, manifest, extension-count, exclusion, and scan-coverage context.
- Cross-platform `workspace_context` for scoped coding context, including Git status, applicable `AGENTS.md`, bounded manifest contents, and top-level workspace entries.
- Cross-platform conflict-checked `edit_file` and batched `apply_patch` tools with dry-run previews, SHA-256 guards, ordered multi-hunk edits, pre-write validation, and best-effort rollback of partial multi-file writes.
- Cross-platform session command tools (`start_command`, `read_command_output`, and `cancel_command`) with bounded cursor-based streaming, idempotent request IDs, timeout/cancellation states, retained output, and descendant-process cleanup.

### Changed

- Redesigned the FileMCP identity with a flat folded-document symbol with a custom folded M monogram, crimson (#DB0F30) palette, layered gradient artwork and light/dark/monochrome vector logos, transparent PNGs and matching macOS/Windows application icons. Added a reproducible brand-kit exporter.
- Cloudflare on macOS now defaults to OAuth with PKCE, a private app login code, hashed Keychain session storage, rotating refresh tokens and revocation on replay or permission/workspace changes. Secret-URL authentication requires explicit compatibility opt-in.
- macOS HTTP transport now bounds active connections, request-read time and response-write time, and cancels sockets on shutdown.
- Added separate, default-off macOS permissions for Git push and writing to Codex history, plus full-history/source secret scanning in CI.
- Improved the macOS Connection, Workspace and Activity tabs with a persistent connection action, workspace/access summary, cancellable startup, inline connection errors, log-copy feedback and an empty activity state. Configuration is locked while sharing; Quit remains in the standard app menu.
- Cloudflare startup now waits for edge registration, recognizes registration messages split across reads, checks local tunnel credentials, and uses the same origin certificate for management and connection. Tunnel log redaction also handles secrets split across stdout/stderr reads.
- Replaced the hand-written recursive scanners behind `search_code` and `repo_overview` with ripgrep, and replaced `search_content`/`search_filenames` with `grep`/`glob`. Searches now respect `.gitignore`/`.ignore` by default (opt out with `include_ignored`), always reject explicit `.git` targets, and avoid prematurely exhausting recursive-scan byte budgets on binary or build-output trees while reporting bounded/truncated coverage explicitly.

- Updated the bundled OpenAI `tunnel-client` to v0.0.12 with upstream NOTICE and third-party license evidence, including official Windows AMD64/ARM64 binaries.
- Rebranded the macOS app and MCP server identity from Local Files MCP to FileMCP.
- Updated the app bundle/executable names, default profile, default shared folder, documentation, and release artifact naming for FileMCP.
- Removed the persistent menu-bar status item; FileMCP now relies on the Dock and the standard macOS application menu.
- Made advanced settings resize the window between compact and expanded states.
- Polished the native macOS UI with a wider layout, clearer connection-state actions, English labels/errors/runtime messages, collapsible advanced settings, and standard App/Edit/Window menus.
- Preserved the existing bundle identifier and Keychain namespace so local settings and saved runtime credentials continue to migrate safely across the rebrand.
- Hardened local HTTP parsing with required local authentication, strict `Host`/`Origin` and header syntax checks, bounded framing, and rejection of trailing body bytes.
- Added a fresh per-runtime 256-bit token between `tunnel-client` and the loopback MCP server; the token is referenced through an environment indirection, not persisted in generated tunnel profiles, and redacted from logs/errors.
- Restricted the `tunnel-client` health/admin listener to loopback, isolated FileMCP tunnel profiles under Application Support, and allowlisted the child tunnel environment to prevent ambient config overrides.
- Hardened Git safe mode across Git/config/common/object/alternate metadata, repository config includes, embedded repositories, external init templates, HTTP credential/TLS file settings, credential helpers, SSH config execution paths, and MCP-internal TOCTOU races.
- Hardened process execution by validating launch inputs before spawn and cleaning descendant process trees on parent exit, timeout, stop, and shutdown (POSIX process groups on macOS; Job Objects on Windows).
- HTTP malformed-request fuzz iterations can be reduced through `MCP_HTTP_FUZZ_ITERATIONS` for targeted development/CI runs while preserving the full default count.
- Scoped recursive filename search can reduce unnecessary local traversal when callers already know the relevant subdirectory, without changing default broad-search coverage.
- Content search now reports explicit truncation reasons so callers can distinguish result, preview, visited-entry, and byte-budget limits.
