# ChatToComputerMCP roadmap

Current source is publicly maintained at
[GitHub](https://github.com/jingzhao-l/ChatToComputerMCP); stable source
packages are published to [npm](https://www.npmjs.com/package/chat-to-computer-mcp).
The [releases](https://github.com/jingzhao-l/ChatToComputerMCP/releases)
and npm registry report distribution status; a Git tag is not publication.
The [changelog](../CHANGELOG.md) preserves historical milestones.

## R0 — Source and distribution independence
- [x] Preserve original tracked code, ancestry and attribution locally; publish independent source snapshot and upstream contribution.
- [x] Public repository and npm OIDC Trusted Publishing; immutable tags; native quality gates and registry read-back before GitHub release.
- [x] Versioned native source builds, optional user-login supervision, idle update activation and rollback-safe retained releases.
- [ ] Complete explicit macOS application/credential/profile namespace migration without replacing the working legacy identity or credentials.
- [ ] Developer ID notarization and signed Windows installer distribution (separate from local source builds).

## R1 — Reliable shared access
- [x] Dual-platform multi-workspace direct routing, live idle catalog edits, canonical containment and per-workspace permissions.
- [x] Shared 4–16 command capacity, bounded FIFO queue, conflict protection, targeted cancellation, output cursors and durable receipts.
- [x] Dual-platform local command history and structured activity audit, content capture opt-in.
- [x] Verified Cloudflare OAuth client scopes, ownership, request-ID collision protection, revocation and restart-safe receipt status.
- [x] Opt-in live independent worker reattachment after gateway restart; no replay after worker loss or OS reboot.
- [x] Restricted Linux execution with explicit immutable local Docker image and no host fallback.
- [ ] Platform-verified per-conversation identity in shared OpenAI Secure MCP Tunnel (requires trusted client/platform claims).
- [ ] Real Docker engine isolation and actual client/provider interoperability acceptance.

## R2 — Cross-platform and quality governance
- [x] Seven native GUI areas, responsive navigation, preference persistence, login supervision and safe updater controls.
- [x] Cloudflare named/token tunnel, OAuth, control-plane freshness checks, resume and idle recovery on both platforms.
- [x] Windows loopback HTTP accepted-socket cap and absolute read/write deadlines matching macOS.
- [x] Apple Silicon / Intel Mac and Windows x64 / ARM64 vendored base gateway dependencies; pinned hashes and Intel native CI gate.
- [x] Shared base MCP input/output schemas, annotations and permission profiles enforced in both native CI and release gates; generated inventory.
- [ ] Complete native Intel and Windows ARM64 acceptance and cross-version physical-device, accessibility and provider matrix; track individual evidence in [platform parity](PLATFORM_PARITY.md).
- [ ] Independent always-on updater daemon (intentionally not installed; current checks run only while the desktop app is open).

## R3 — Direct background computer use (0.6–0.7 series)
- [x] Optional native driver integration, app grants, observations and durable dispatch receipts on both platforms.
- [x] Independent browser and Guest relay; local Guest opt-in, default-off; no automatic foreground or Guest fallback.
- [x] Native visual-only observation, exact geometry checks, window handoff, bounded control actions, driver preflight, post-action observation and synchronized worker cleanup.
- [ ] Expand native application compatibility and measure actual user-desktop non-interference; physical VM, browser and real cloud client acceptance.
- See the separately maintained [CUA guide](CUA.md) for detailed implementation and constraints.

Implementation checks are not blanket certifications. Native hardware,
external providers and OS security boundaries must be verified independently.

### Maintenance checkpoint — 2026-11-28 (post-v0.7.1)

- v0.7.1 protected four-architecture release: [workflow 46115469252](https://github.com/jingzhao-l/ChatToComputerMCP/actions/runs/46115469252).
  Local Mac cutover succeeded and an actual cloud MCP call was verified.
  Historical intermittent disconnect [issue #17](https://github.com/jingzhao-l/ChatToComputerMCP/issues/17) stays open pending longer real transport evidence.
- Next patch: CLI rollback/reinstallation regression; retained newer app must
  pass identity/version/signature/team validation before next-launch selection.
  Broken current pointers must fail closed. Isolated signed fixture and npm
  suite passed locally; no production service change. GUI activation after
  rollback and native Windows/Intel acceptance are distinct follow-up checks.
- Resume from the retained-release-reactivation PR: wait for native Verify,
  then review exact head, merge only on success and use a previously unused
  stable tag with protected OIDC publication. No automatic live takeover.


### Maintenance checkpoint — 2026-11-29 (v0.7.2 candidate)

- PR #27 merged at e0eaea2 after all five Verify jobs passed:
  [Verify 46156360700](https://github.com/jingzhao-l/ChatToComputerMCP/actions/runs/46156360700).
- Follow-up: macOS GUI installation and idle activation now require the exact
  selected next-launch release; verify its signature and the live process
  signing team, never treat a retained folder as an activation receipt.
  Repeat CLI installation rejects a damaged selected bundle.
- Candidate v0.7.2: complete native Verify, review and merge the exact
  candidate, then publish with a previously unused tag through protected
  four-architecture OIDC publication. Do not restart the user's v0.7.1
  service while other sessions are active. Physical Windows/Intel, real
  desktop CUA and longer issue #17 cloud transport acceptance remain open.

### Maintenance checkpoint — 2026-11-30 (v0.7.2 publication / issue #17)

- PR #28 exact head d7a99c25956c32fb2752837ba66da5c29e959f8d passed
  five Verify jobs; merged as 36052b8a8fb49deadaf2f5a9dd5c81d94306e94e.
  Immutable v0.7.2 tag pushed at that merge; protected publication
  [run 46437043652](https://github.com/jingzhao-l/ChatToComputerMCP/actions/runs/46437043652)
  is in progress. Confirm both public npm latest and GitHub release before
  reporting publication. Do not reuse the tag or restart the live service.
- Actual installed v0.7.1 Mac app/tunnel retained their activation PIDs,
  approximately 56 hours of process uptime; cloud MCP invocation succeeded
  and poll age was 0.21 s. The preceding 24 h sample had 16 cloud health
  transitions, no matching gateway start, child start, exit or watchdog restart.
  One observed awaitingPoll interval lasted about 180 s; the old logs do not
  distinguish failed local probes from valid stale upstream poll timestamps.
- Next candidate adds redacted reason-code transitions on both native
  platforms (no recovery threshold or permission change). The extracted
  actual Swift health policy and its regression assertions passed locally;
  Swift runtime source syntax passed; real vendored tunnel TCP reset test
  recovered with unchanged PID (4 resets, 6 successful polls). Full native
  CI, Windows compilation and physical-device CUA acceptance are separate.
- Resume from fix/cloud-probe-diagnostics-20261130: inspect its Verify
  workflow and exact head before merging; reserve a new stable version only
  after v0.7.2 completes. Keep issue #17 open until actual live observations
  identify the reason for health transitions. Preserve active production
  connections; no unattended forced takeover.

### Maintenance checkpoint — 2026-12-01 (v0.7.3)

- v0.7.2 protected run 46437043652: package and four native gates passed,
  OIDC upload accepted, registry read-back timed out; GitHub release skipped.
  npm subsequently confirmed latest 0.7.2, gitHead 36052b8a8fb49deadaf2f5a9dd5c81d94306e94e
  and SHA-1 3d9a2040cd1d7cc8bf8807f1383a44c42e7a93cc matching the upload.
  Keep the original tag unchanged and never republish it.
- PR #29 passed all five Verify jobs and merged as 8d446f5. Both platforms
  now distinguish stale upstream poll timestamps from failed local probes.
- Mac current selection is already 0.7.2, signed with the same identity,
  but the actual running executable and global CLI remain 0.7.1.
  Production MCP call succeeded; no restart or configuration change.
- New candidate: require successful version inventory before upload,
  exact registry metadata and latest read-back after upload, and repeat
  the registry identity check in the GitHub Release job. Extend the
  bounded read-back window to 45 minutes; retain all four native gates.
  Resume from release/v0.7.3-diagnostic-publication-20261201: finish
  Verify, merge exact head, use a new immutable tag, verify npm and GitHub.
  No forced service activation while other sessions may be active.

### Maintenance checkpoint — 2026-12-02 (v0.7.3 publication / durable health locator)

- PR #30 exact head ec26af08a3a67f68e681e59296008d496d439382 passed
  all five Verify jobs (46664024096); merged as
  84ce7d9e779f37c2fc4800b65e3d1f39db2e546d. New immutable v0.7.3 tag
  triggered protected publication run 46907944227. Verify official npm and
  GitHub read-back before reporting release, never repeat an accepted upload.
- P1 issue #17: actual long-running v0.7.1 app and tunnel PIDs 70966/71060
  remained live for more than four days. The exact per-attempt health URL
  file referenced by the tunnel argv was absent, but the same child's unique
  loopback admin listener reported a successful cloud poll 1.37 s old;
  an actual MCP call worked and unauthenticated local HTTP returned 401.
  This establishes a local health-observation failure, not the historical
  disconnect root cause or the identity of the file remover.
- Both platforms now allocate private per-attempt locators under persistent
  profile storage, classify locator_missing without fabricating stale-poll
  evidence, and retain cleanup on transport exit. Added native lifecycle
  regressions and reproduced lost-locator behavior against the actual
  vendored binary in isolation; restoring its locator recovered observation
  without restarting polling. Actual extracted Swift allocator compiled and
  passed private-mode/unique-path/cleanup/missing-parent assertions; npm
  22/22; actual binary TCP fault recovery passed (5 resets, 7 polls).
  Native full-suite and Windows execution remain CI gates.
- A narrowly scoped attempted restoration of the live v0.7.1 locator did
  not meet the strict second-poll advancement check within the sample
  window and was rolled back; no live service restart or configuration
  change. Keep issue #17 open. Resume from the durable-health-locator
  branch, verify its four-architecture CI and exact head; no new tag until
  the v0.7.3 publication is settled. Physical Windows and real desktop
  CUA acceptance remain separate. Preserve concurrent production sessions.

### Maintenance checkpoint — 2026-12-03 (durable locator release)

- v0.7.3 protected publication run 46907944227 completed all seven jobs
  successfully; public GitHub release published 2026-12-02T15:15:34Z,
  npm latest and exact gitHead 84ce7d9e779f37c2fc4800b65e3d1f39db2e546d
  verified. The four native architecture gates and registry read-back passed.
- PR #31 exact head b1c794971c5bb54cde7650953650d38fb689131d passed
  all five Verify checks, reviewed and merged as
  1d111f66e563b04f5d352a424b19382d12a01255. Durable private locator and
  missing-locator diagnostics now on main; prepare v0.7.4 with synchronized
  version metadata. Require Verify on the release candidate and protected
  OIDC publication from its eventual exact main merge commit.
- Actual live Mac process remains v0.7.1 (PID 70966, over five days uptime),
  even though the next-launch selection is v0.7.3; global CLI remains
  v0.7.1. Successful actual MCP call. Do not interrupt active sessions.
  Issue #17 stays open; distinguish evidence of local locator loss from
  an actual remote outage. Physical Windows and desktop CUA acceptance
  remain separate.
- Resume from release/v0.7.4-durable-health-20261203: verify exact head,
  merge only on green native gates, push a new immutable v0.7.4 tag,
  verify both registry and GitHub release, and validate safe installation
  without forcing live activation.

### Maintenance checkpoint — 2026-12-06 (process-drain recovery and catalog parity)

- Immutable v0.7.4 tag points to bc95c66ee472a0277b8079e9737b4fbc2b092485.
  Protected publication run 47457973209 failed the macOS ARM64 runtime
  pipe-drain timing assertion; npm and GitHub Release were skipped. Do not
  move or reuse the tag. Registry latest, public release, selected Mac app,
  running Mac executable and global CLI remain v0.7.3 at this checkpoint.
- Continue the existing fix/pipe-reader-scheduling-20261205 worktree:
  blocking Swift readers/waiters now own threads rather than blocking a
  shared Dispatch pool. Deadlines use monotonic uptime. A synchronized
  native detached-writer fixture retains the original 4.5 s budget and
  exercises 12 concurrent drains, without relaxing cleanup semantics.
  Local exact-source Swift process suite exited zero on 2026-12-06,
  including 12-way descriptor isolation and inherited-writer draining.
  npm 22/22 passed; package dry run contains 125 files, no scratch outputs.
  Previous isolated full-runtime log reached the final HTTP parallel and
  independent-cancellation checks, but its outer exit status was not
  retained. Require complete native Verify and protected publication gates.
- Both source catalogs contain exactly the same 15 CUA tools. Legacy HTTP
  discovery with shell disabled succeeded in the earlier Mac runtime log;
  exact-name assertions now cover both native platforms, and Windows
  execution remains a CI gate. Current connected ChatGPT chat exposes 26
  non-CUA tools and zero CUA tools: cloud connector import/discovery remains
  unresolved. Do not describe catalog source/tests as live cloud CUA
  acceptance. Existing grants, Guest opt-in and OS permissions unchanged.
- Resume from the v0.7.5 candidate's exact pushed head and PR checks.
  No published version or live service restart until the relevant gates
  pass. Issue #17 stays open; real desktop CUA and physical Windows remain
  separately unverified. Retain v0.7.3 for safe rollback.


### Maintenance checkpoint — 2026-12-07 (v0.7.5 release and catalog diagnostics)

- PR #33 exact head 54f017ac2aca6beb92d20bd28db93037643c7d07 passed
  five Verify jobs (47664278523) and was merged as
  7dd32910e61d182d267f8b482aae06b736fc6b77, with identical source tree.
  New immutable v0.7.5 tag points there; protected publication run 47840240963
  started. At check time npm/GitHub and live Mac app/CLI remain v0.7.3.
  Verify registry, release and safe upgrade before claiming publication or
  activation. Never reuse the failed v0.7.4 tag.
- Actual current Chat connector still exposes zero CUA tools. Add equivalent
  authenticated tools/list diagnostic on both platforms to distinguish local
  response generation from cloud delivery/import. Record only counts, byte
  size and fixed classifications; reject unauthenticated requests without
  an event. Keep all schemas, grants, Guest opt-in and auth boundaries intact.
  Native Windows execution and full native CI remain required; do not equate
  this diagnostic with cloud CUA or real desktop acceptance. Continue
  fix/catalog-discovery-telemetry-20261207; do not interrupt production.

  Isolated final Swift HTTP run: legacy/modern each 42 tools including 15
  CUA with shell disabled; wrong credentials returned 401 without event;
  compile with warnings-as-errors passed. Evidence SHA-256 677229f07d3a30ac6fc7698ac2ba26c295d1ef78e0d854432f86a2aa3ea4fbcf.
  npm 22/22; no Windows physical test or live cloud import acceptance.

### Maintenance checkpoint — 2026-12-08 (live CUA restored / creation-time Windows jobs)

- Actual connected Chat session now discovers all 15 CUA tools (previously
  zero). Real `cua_capabilities`, `cua_list_apps`, and an authorized
  `cua_list_windows` succeeded; native background mode, Accessibility and
  Screen Recording reported available, Guest off. Shared connection is not
  verified conversation identity. No desktop actions, lease acquisition,
  new grants or policy changes. Other chats and actual UI effects remain
  independently unverified; the cause of the earlier import failure is not
  established. Preserve catalog telemetry for future diagnosis.
- v0.7.5 immutable tag points to 7dd32910e61d182d267f8b482aae06b736fc6b77.
  Release run 47840240963: four jobs successful, macOS ARM64 job cancelled
  after about 15 minutes, npm and GitHub release skipped. Registry version
  inventory still ends at 0.7.3; live App/CLI selected and running 0.7.3.
  Do not move either unpublished tag. Prepare 0.7.6 including the genuine
  Windows repair; no release until all native gates and registry checks pass.
- PR #34 previous exact head 1e703e01bcf250e72f237d8d54aa57649f8125ad:
  Windows x64 runtime failed assigning a ripgrep child to its Job Object
  (Access is denied, run 47841475430 job 146705980397). ARM64 Windows and
  Intel Mac passed; primary Mac Verify was cancelled at its 15-minute
  orchestration limit, with no downloadable cancelled-job log. The start-
  then-assign order permits a short-lived child to exit before attachment;
  the exact Windows denial cause is not independently proven. Replace this
  race-prone order for supervised Windows processes with creation-time job
  and explicit stdio-handle lists, exact job membership check and suspended
  startup; failed launch terminates/cleans up, no breakaway or fail-open.
  Existing app launch and independent command supervisor remain deliberately
  uncontained when required by their existing lifecycle, and in-process
  launches share the short handle-creation gate. Add native quick-exit and
  concurrent argument/output tests; Windows native execution is mandatory.
  Mac Verify job budget raised to 35 minutes; release Mac steps separated
  for diagnostics, with existing test assertions and gates retained.
- Resume this same PR on the exact new head. Native Windows P/Invoke and
  four-architecture CI remain gates; cross-compilation is not runtime
  proof. Issue #17 remains open (live poll age 1.6 s sampled, historical
  outage root cause unconfirmed). Retain running v0.7.3; no restart or
  policy change while other sessions may be active.

### Maintenance checkpoint — 2026-12-08 (native CI follow-up)

- PR #34 head 8d77d93932734a6a537579fd330ca7a59f03eb57, Verify run
  48029483792: secret scan, both Macs and Windows x64 green. Both Windows
  architectures passed new creation-time job tests (12 parallel argv
  round trips, 16 fast exits, invalid launch); ARM64 later failed because
  the cancellation fixture observed child.pid before its writer closed
  the file (AgentToolChecks.cs:206, sharing violation). This is evidence
  of a fixture readiness race, not evidence of a failed descendant kill.
- Publish complete PID markers by same-directory rename and check a live
  process before cancellation or shutdown; on Windows retain a stable
  process handle and assert that exact process exited. Apply equivalent
  synchronization to the Mac cancel/shutdown fixtures. Exercise actual
  12-command capacity in both native gates, including independent
  cancellation and slot reuse on Windows. No production capacity changes,
  no skipped assertions, no retry of a failed kill.
- Continue PR #34 at the new exact head; retain version 0.7.6 candidate.
  No additional tag until the full native matrix succeeds.


### Maintenance checkpoint — 2026-12-10 (confirmed release / macOS watchdog)

- v0.7.6 registry latest and GitHub Release confirmed; publication workflow
  48321835375 all seven jobs passed, published commit
  b0c33a60847171dfc2d6572051f5a1862c0b72fd. Installed/selected Mac bundle
  0.7.6 passed strict codesign, but live process executable and global
  CLI are still 0.7.3. Do not activate across an active or shared MCP
  session. Official tarball independent download timed out, so isolated
  install/rollback not yet proven this round.
- Issue #17: fix stale queued Mac GUI watchdog recovery requests by taking
  a fresh health observation and rechecking local listener and active work
  before termination; clear runtime cloud health outside running state.
  Native isolated runtime suite exit 0, 40 HTTP fuzz cases configured,
  extended search enabled, actual local authenticated commands retained
  across recovery. Live transport child fixture + injected test clock
  verifies fresh poll and missing diagnostic veto, busy command veto,
  confirmed idle restart, fresh post-restart poll and retained local auth.
  Evidence SHA-256 5b56cbb61ed1e3b45380abd65282f174aa4d0be2568d5c02253cad04efbb9fe8.
  No production fault injection; historical cloud outage root cause remains open.
- Main Verify 48321801228 failed Windows ARM64 job 148366047679:
  SupervisorChecks running barrier observed launch_failed without a
  diagnostic. Same commit passed ARM64 protected release and prior PR
  gates, so intermittent launch failure remains unrooted; do not label
  it merely a test race. Investigate supervised worker launch failure,
  obtain native Windows evidence before next release. No new tag until
  exact candidate CI and relevant risks pass.
- Continue fix/mac-cloud-health-recovery-20261210; candidate is not a new
  released version. Retain independent evidence and rollback bundle.

### Maintenance checkpoint — 2026-12-11 (Windows independent-worker reliability)

- PR #35 prior head c6c6065f74f02b09494b072470da667b0bcb3a3e passed all
  five jobs in Verify 48573012294. Keep its verified macOS watchdog fix.
- Issue #36 remains an observed intermittent ARM64 worker launch failure,
  not a demonstrated cause. The worker previously discarded all exception
  details and used launch_failed even when supervision/status publication
  failed after successful child start. It also had no bounded recovery for
  atomic status rename sharing conflicts. Persist only a validated stage,
  category and optional native error code in private worker status; retain
  legacy status readability and existing receipt/owner checks. Retry only
  the same completed atomic rename on Windows error 32/33, for 500 ms,
  never relaunch a command. Use monotonic timing; conservatively report
  interrupted for failure after confirmed child start.
- New native tests run actual worker digest refusal, invalid isolated shell
  plan, missing executable/native code, and transient/persistent Windows
  sharing conflicts; retain original gateway-kill recovery and cancellation
  tests. The portable codec regression passed on Mac. Windows full solution
  cross-build Release warnings-as-errors 0/0, npm 22/22, catalog 33+15,
  npm dry pack 126 files / 39636502 bytes, diff check passed. First cross-
  build had a test-local variable collision, corrected before clean rebuild.
  Initial ad-hoc package check expected an array; corrected read of npm 12
  manifest succeeded. Native Windows behavior remains gated by fresh CI.
  Evidence SHA-256: crossbuild 6847e4f274292533c02a256032bb52423581b59f0438ea3cd910ac221c4ef31e;
  codec 5ac8c9215823a744c5e309b2e70cf3a61801a8b2b2b165166c48a2ef93ff92ce;
  npm 6606e294ddc7115224a45ff7b22bb0f9eae3a49bf178afba12f1fe016b82c49d;
  pack 229d76d482e42b5b8b6db8b356c49204a20ac8e732887ea24abfb39ecc763a18.
- Continue same PR #35, exact new head. Do not treat a single native pass
  as proof of historical Issue #36 root cause. Require native regressions,
  inspect classified failure if reproduced, then determine release scope.
  Version remains 0.7.6 until gate and next release scope are established.
  No production restart, permission expansion or desktop control.

### Maintenance checkpoint — 2026-12-12 (resume native rename fix)

- Verify 48671969671 at 86074af15d481e739f2405b8d73d0e799741818e:
  both Mac jobs and secret scan passed; both Windows architectures failed
  on status-file replacement with UnauthorizedAccessException. Windows
  may report held-destination rename as error 5, not only 32/33. Resume
  the previous session's exact three-file local correction (patch SHA256
  11bd81573ec584a187dc0ff961cc5f1463c1b3695f49d6fbadd575c01d6c7245).
  Bounded retry includes precisely native error 5 without changing ACLs
  or attributes; permanent refusal fails closed. Portable tests cover
  classifier and diagnostic number; native tests assert persistent lock
  and read-only refusal preserve bytes/attributes and remove temp files.
  Previous session's actual full Windows cross-build 0 warnings/0 errors,
  codec PASS, logs SHA256 b3252c98122670295af81ef8a5029a271b5b072d283f62b02a6909b6da533f34
  and 5ac8c9215823a744c5e309b2e70cf3a61801a8b2b2b165166c48a2ef93ff92ce.
  No other worktree owner process found during resumption; no duplicate
  local cross-build. Require new exact-head native gates before merge.
- Official v0.7.6 tarball saved by previous session (39634069 bytes) was
  rehashed against current registry SHA512 integrity and matches; isolated
  npm-installed CLI reports 0.7.6. Registry gitHead b0c33a60847171dfc2d6572051f5a1862c0b72fd.
  Existing production app and CLI activation remain separate; no forced
  restart. Finish isolated native install/rollback evidence before upgrade.
- Historical #36 and #17 remain open: observed errors do not yet establish
  the original intermittent ARM64 failure or historical cloud outage root cause.

### Maintenance checkpoint — 2026-12-14 (remote integration / release candidate)

- Exact PR #35 head `944d7a185d7a8d82d17af5370cd20ab4b23fd8fd`
  passed all five Verify jobs in run 48987186650. Native Windows logs:
  ARM64 job 150673277589, 667 assertions; x64 job 150673277780, 666.
  Both executed independent-worker digest/plan/launch refusal and atomic
  sharing recovery, diagnostic privacy, 12 parallel launches and actual
  fixture gateway death / surviving worker / output / receipt recovery.
- Merged PR #35 as `80f98c21d12e44ded06cbb82787dcb700396ed0b`;
  source tree `fc8dbae1663ab40ba594904c4a0f9beef16e7235` exactly matches
  tested head. Main push Verify 49314288826 is independently required.
  The original #17 and #36 causes remain open; no physical-device claim.
- Prepare a patch release 0.7.7 on an independent remote branch with
  synchronized package and native version metadata, npm version-consistency
  regression, and corrected architecture evidence documentation. GitHub
  latest remains 0.7.6; no 0.7.7 Git tag or GitHub Release was found at
  preparation. Registry latest/version inventory could not be freshly read
  in this run: do not create a tag or publish until verified and all exact
  candidate gates succeed. The available GitHub connector has no explicit
  tag-creation operation. Do not improvise one or bypass OIDC.
- Disk-failure isolation: use only remote GitHub objects and ordinary
  public GitHub-hosted CI. No original Mac access, local storage actions,
  runner activation, upgrade, installation, restart or permission changes.
  Original-device rollback/activation and interactive desktop CUA remain
  pending recovery; do not claim local artifacts lost or newly verified.
