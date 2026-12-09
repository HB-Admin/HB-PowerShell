# Pilot Integration Test Checklist

## Purpose and release gate

This checklist validates repository scripts against disposable or explicitly approved pilot targets. Passing GitHub Actions proves parsing, repository tests, and static analysis only. It does **not** prove that Active Directory, Microsoft Graph, Intune, Configuration Manager, Windows Update, remoting, or local system operations work in a customer's environment.

Do not run destructive tests against production. Do not merge on the strength of static CI alone. Record each test as **Pass**, **Fail**, **Blocked**, or **Not applicable**, with the operator, date, environment, script commit, evidence location, and any follow-up issue.

## 1. Pilot environment and safety prerequisites

- [ ] Dedicated, non-production AD domain or isolated test OU with disposable user and computer objects.
- [ ] Separate Entra ID test tenant, test users, test groups, and test devices; no production tenant consent.
- [ ] Intune pilot device that can be wiped/re-enrolled or restored; no executive or business-critical endpoint.
- [ ] Configuration Manager lab site with provider access, representative boundary groups, deployments, and a disposable client.
- [ ] Windows 10/11 and Windows Server test VMs with snapshots or tested recovery paths.
- [ ] A non-production file share and test scheduled-task target for remoting tests.
- [ ] Current supported PowerShell version, required modules, RSAT/AD module, Graph modules, ConfigMgr console/provider, and Windows privileges documented.
- [ ] Test identities use least-privilege delegated or application permissions; record exact Graph scopes/roles and approval.
- [ ] Test credentials and tokens are supplied securely at runtime. Never commit secrets, certificates, private keys, passwords, tenant exports, or real personal data.
- [ ] Confirm local time, execution policy, WinRM, firewall, DNS, proxy, TLS, and endpoint security prerequisites.
- [ ] Record baseline state and create a restore point/snapshot/export before any change test.
- [ ] Confirm operator has written authorization, maintenance window, rollback owner, and stop-work contact.

## 2. Pre-flight repository checks

- [ ] Checkout the exact feature-branch commit under test; record the full SHA.
- [ ] Run the GitHub Actions Windows and Ubuntu matrix and confirm both jobs complete successfully.
- [ ] Confirm Pester has zero failures and PSScriptAnalyzer has zero errors. Review and disposition every remaining warning.
- [ ] Parse every PowerShell file using the same PowerShell version used by CI.
- [ ] Review each script's help, parameters, required modules, permissions, side effects, output paths, and error behavior.
- [ ] Check whether the script supports `-WhatIf`, `-DryRun`, or a read-only mode. Never assume a switch exists; inspect the script help first.
- [ ] Confirm generated output paths are restricted to a pilot evidence folder and do not overwrite prior results.
- [ ] Confirm all test CSVs contain synthetic records and are backed up.

## 3. Active Directory pilot

Use a dedicated OU such as `OU=HB-Pilot,DC=lab,DC=example`. Replace this example with the lab's actual distinguished name. Create disposable users and groups; do not use real employee accounts.

| Script | Pilot test | Acceptance criteria |
|---|---|---|
| `ADUser-Report.ps1` | Export a small known set of users to CSV/JSON, where supported. | Counts and selected attributes match AD; output is readable; missing optional attributes are handled. |
| `BulkUser-Creation.ps1` | Create one disabled pilot account with valid group assignments; test duplicate/invalid row and an invalid group separately. | Valid account is created disabled by default; invalid rows are reported; failed group assignment never results in an enabled account; no passwords appear in logs. |
| `BulkPassword-Reset.ps1` | Use a disposable account and approved secure password input; first run with `-WhatIf` if supported. | WhatIf does not change the password; approved reset works; plaintext CSV password is rejected; logs/results contain no password or SecureString serialization. |
| `GroupMembership-Audit.ps1` | Compare a known pilot group with ADUC/PowerShell membership, including nested membership if requested. | Members and nested membership semantics match the selected option; empty/missing CSV is rejected; export format matches the selected format. |
| `InactiveAccount-Cleanup.ps1` | Run read-only/preview against seeded stale and active pilot accounts using `-SearchBase` for the dedicated pilot OU; test disable and quarantine separately. | Only eligible pilot accounts are selected; active, loaded, excluded, and recently used accounts remain untouched; per-account results distinguish disabled/moved/skipped/failed. |
| `OU-AutoMove.ps1` | Use a CSV containing one approved test rule and a test user; pass the dedicated pilot OU as mandatory `-SearchBase`; first preview with `-TestOnly`/WhatIf where available. | Only user objects matching the explicit allow-listed attribute/value rule move to a validated target OU; groups/computers and unmatched users are untouched. |

- [ ] Verify account state, group membership, OU path, and audit events directly in AD after each test.
- [ ] Restore/delete pilot objects and confirm rollback does not affect other objects.
- [ ] Verify insufficient permissions fail clearly without partial unsafe changes.

## 4. Entra ID and Microsoft Graph pilot

Use test-only users, groups, and devices. Consent only to the documented minimum scopes/roles. Confirm whether each script uses delegated or application authentication before running it.

| Script | Pilot test | Acceptance criteria |
|---|---|---|
| `EntraID-BulkUserCreation.ps1` | Create a single synthetic test user, then test duplicate and invalid input. | Correct tenant is targeted; required fields are validated; password handling follows secure input; partial failures are visible; no unintended license/group assignment. |
| `EntraID-DeviceComplianceExport.ps1` | Export a small known set of test devices. | Device IDs, compliance state, timestamps, and pagination match Graph for the pilot sample. |
| `EntraID-GroupAuditReport.ps1` | Compare direct membership for test groups; verify nested/transitive membership is intentionally not expanded. | Exported rows represent direct members only; pagination and authorization failures are handled. |
| `EntraID-MFAStatusReport.ps1` | Compare report output with authentication-method registration for test users. | Report labels accurately describe the Graph data returned; missing/unsupported methods are not misreported as compliant. |

- [ ] Confirm tenant ID and signed-in identity before any write operation.
- [ ] Verify Graph pagination, throttling/retry behaviour, 401/403 handling, and least-privilege scopes.
- [ ] Confirm no tokens, authorization headers, secrets, or sensitive personal data are written to logs.
- [ ] Revoke temporary consent/permissions and remove test objects after validation.

## 5. Intune pilot

Use one disposable Windows pilot device in a dedicated test group. Confirm the device can be recovered or re-enrolled before write tests.

| Script | Pilot test | Acceptance criteria |
|---|---|---|
| `Intune-AppDeploymentStatus.ps1` | Compare a test app assignment and deployment status with Intune admin center. | Assignment, device/user targeting, and status counts reconcile; pagination and API errors are visible. |
| `Intune-BulkDeviceRename.ps1` | Preview a single test device rename, then execute only after verifying device ID and target name. | Only the intended device receives the rename request; invalid names and duplicate target names within the CSV are rejected; verify the final device name after its next Intune/device sync (the script reports request acceptance, not end-device completion). |
| `Intune-CApolicyAudit.ps1` | Read-only export of test tenant Conditional Access policies. | Report accurately represents policy state, exclusions, grant/session controls, and disabled/report-only status; no policy is modified. |
| `Intune-RemediationTemplate.ps1` | Run detection only on a test device and review its exit code/output. | Detection is idempotent and reports compliant/non-compliant correctly; no unintended change occurs. Build and test a separate remediation script before using remediation assignments. |

- [ ] Confirm device identity, tenant, assignment group, and scope tags before writes.
- [ ] Verify the resulting device name after device sync and inspect Intune audit records; the rename script does not poll an asynchronous operation.
- [ ] Remove pilot assignments and restore original device name/configuration where appropriate.

## 6. Configuration Manager pilot

Run against a lab site/provider first. Record site code, provider FQDN, ConfigMgr version, console version, and provider namespace. Verify WMI class/property contracts against the installed site version.

| Script | Pilot test | Acceptance criteria |
|---|---|---|
| `HealthCheck-Client.ps1` | Run on one lab client with a healthy client and one intentionally stopped service scenario. | Service/client state is reported distinctly; missing registry/WMI values are reported as unknown, not fabricated. |
| `HealthCheck-SiteServer.ps1` | Query provider, site definition, site-system roles, services, host metrics, and SQL connectivity. | Provider connection is to the specified site server; site/role/service data matches console/provider; SQL status reflects a real connection attempt; unavailable configuration is clearly marked. |
| `Report-BoundaryGroup.ps1` | Export groups, members, boundaries, and site systems for a small known set. | Boundary types, IDs, values, group relationships, and site-system NAL paths reconcile with console/provider data. |
| `Report-DeploymentStatus.ps1` | Compare a few lab deployments and summary counts with Monitoring/Deployments. | Deployment IDs, names, target collections, feature types, and summary counts match the provider; missing summaries are not silently represented as zero. |
| `Automate-ContentLibraryCleanup.ps1` / `Cleanup-ContentLibrary.ps1` | Review script help and code; run only supported analysis/preview mode against a lab distribution point with a backup and change approval. | Candidate content is identified correctly; no referenced or in-use content is removed; logs and rollback evidence exist. Do not run a cleanup action until its deletion criteria and rollback are independently validated. |

- [ ] Verify provider access over the intended protocol and firewall path.
- [ ] Confirm the health-check SQL endpoint/database is the actual site database configuration for this ConfigMgr version.
- [ ] Verify no report script changes site configuration or deployment state.
- [ ] For content-library cleanup, validate the deletion algorithm with ConfigMgr support/documentation and a recoverable lab copy before any production use.

## 7. Windows and server maintenance pilot

Use VM snapshots and test data. Run previews first. These tests can stop services, delete files, clear logs, rename update caches, repair Windows components, schedule reboots, or delete profiles.

| Script | Pilot test | Acceptance criteria |
|---|---|---|
| `HealthCheck-WindowsUpdate.ps1` | Read-only health check on a Windows VM. | Service state, last successful install, and pending-update information are accurate; unsupported COM/API access fails clearly. |
| `Report-WindowsUpdate.ps1` | Generate installed/pending update inventory. | Inventory reconciles with Windows Update history/API; output file is complete and errors are surfaced. |
| `Invoke-SystemCleanup.ps1` | Run `-DryRun` first; test standard cleanup, aggressive cache cleanup, inactive-profile selection, and reboot only as separate approved tests. | Preview makes no changes; only intended paths are touched; loaded/special/recent profiles are excluded; reboot is never scheduled unexpectedly. |
| `RemotemaintenanceTask-Deploy.ps1` | Run without optional event-log/reboot flags on a snapshot VM; test optional flags only in a disposable VM. | Temporary cleanup and service restart behaviour is correct; service states are restored after failures; event-log clearing/reboot requires explicit approval. |
| `Win11_troubleshooter.ps1` | Review `-WhatIf` output; run DISM/SFC/cache reset only on a snapshot VM. | All external process exit codes are checked; previously running services are restarted; existing cache backups are not overwritten; failed steps are visible. |
| `Report-DiskUsage.ps1` | Compare output against OS disk capacity. | Used/free/total calculations reconcile; empty drives and inaccessible volumes do not cause divide-by-zero or false success. |
| `RunGpUpdateAndReboot 1.ps1` | Run GPUpdate without reboot against a lab client; test reboot only after separate approval. | Per-host exit codes and errors are returned; reboot is scheduled only for explicitly approved targets. |
| `Report-ServerUptime.ps1` / `Report-PatchCompliance.ps1` | Query one reachable and one unreachable lab host. | Both hosts appear in output; successful metrics are correct; unreachable hosts contain explicit errors. |
| `Deploy-RemoteMaintenanceTask.ps1` | Deploy a harmless test script to one lab VM and inspect the registered task. | Script is copied to the intended directory; task runs as the documented principal/time; task action and output are verified; cleanup removes only the test task/files. |

- [ ] Capture before/after service state, disk usage, event-log state, task definitions, and reboot state.
- [ ] Test interruption/failure paths (service stop failure, access denied, disk full, unavailable remote host).
- [ ] Confirm services are restarted in finally paths and partial outcomes are reported.
- [ ] Restore VM snapshots and verify system health after each destructive test.

## 8. Networking and security pilot

| Area | Pilot test | Acceptance criteria |
|---|---|---|
| DNS cache/health | Use a lab client and controlled test records. | Flush affects only local resolver cache; DNS health checks distinguish resolver failure from record absence. |
| IP conflict detection | Use an isolated subnet with documented test addresses. | Detection identifies the intended duplicate without probing outside the authorized subnet. |
| Network adapter reset | Use console access or out-of-band recovery on a lab VM. | Preview identifies the exact adapter; reset is approved; connectivity returns; no remote operator lockout. |
| VPN status | Compare report with client/service/tunnel state. | Connected/disconnected/error states are correctly distinguished. |
| BitLocker | Compare status against manage-bde/MDM for test devices. | Encryption and protection status are not conflated; recovery keys are never exported to logs. |
| Defender | Compare service, platform, signature, and protection state with Windows Security/Defender cmdlets. | Stale signatures and disabled protection are visible; no remediation unless explicitly documented. |
| Firewall audit | Compare exported rules with Windows Defender Firewall policy. | Enabled/disabled, direction, profile, and action are correctly represented. |
| Local admin removal | Use a disposable local group and test account only. | The script protects built-in identities and the current process token's user/group SIDs; the operator independently verifies break-glass and required service accounts are not selected; removal is previewed and approved; recovery access is confirmed. |
| TLS audit | Inspect protocol configuration read-only. | Report differentiates OS configuration from negotiated protocol state; no protocol settings are changed. |

## 9. Rollback and evidence

- [ ] Record original state and export relevant objects/configuration before each write test.
- [ ] Restore AD objects, group memberships, OU placement, passwords, Entra test users/groups/consents, Intune assignments/device names, and ConfigMgr lab objects.
- [ ] Remove scheduled tasks, copied scripts, temporary files, and pilot output containing sensitive identifiers.
- [ ] Restore VM snapshots and verify Windows Update services, network access, endpoint protection, BitLocker, and ConfigMgr client health.
- [ ] Confirm no production object, policy, device, deployment, event log, or content-library item was modified.
- [ ] Store sanitized logs and screenshots in an access-controlled evidence folder; redact usernames, device IDs, tenant IDs, tokens, and other personal or secret data before sharing.

## 10. Sign-off

| Sign-off item | Result / evidence |
|---|---|
| Feature commit SHA | |
| Windows CI run URL and result | |
| Ubuntu CI run URL and result | |
| Pester result | |
| PSScriptAnalyzer errors/warnings and dispositions | |
| AD pilot owner/date/result | |
| Entra/Graph pilot owner/date/result | |
| Intune pilot owner/date/result | |
| ConfigMgr pilot owner/date/result | |
| Windows maintenance pilot owner/date/result | |
| Networking/security pilot owner/date/result | |
| Rollback verified by/date | |
| Open defects / risk acceptances | |
| Approved to merge by/date | |

**Merge gate:** all required pilot sections are signed off, no unresolved critical/high defects remain, analyzer warnings are either fixed or documented with justified narrow suppressions, and the pull request is reviewed. CI green alone is not approval for production deployment.
