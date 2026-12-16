```
╔══════════════════════════════════════════════════════════════════════════╗
║                                                                          ║
║       _     ____           ____  _                                       ║
║      / \   |  _ \         / ___|| |  ___    __ _  _ __   _   _  _ __     ║
║     / _ \  | | | |       | |    | | / _ \  / _` || '_ \ | | | || '_ \    ║
║    / ___ \ | |_| |       | |___ | ||  __/ | (_| || | | || |_| || |_) |   ║
║   /_/   \_\|____/  _____  \____||_| \___|  \__,_||_| |_| \__,_|| .__/    ║
║                   |_____|                                      |_|       ║
║                                                                          ║
╠══════════════════════════════════════════════════════════════════════════╣
║                            Computer Cleanup                              ║
╚══════════════════════════════════════════════════════════════════════════╝
```
<br />

A silent PowerShell tool that deletes Active Directory computer objects (along with associated BitLocker objects) that have been in a designated OU for more than 60 days. The script uses AD replication metadata to confirm how long each computer has been in the OU, then removes every computer over the threshold. It records every action to a timestamped log and writes a one-line summary report that can be used for email alerting. It runs with no prompts or console output, so it's built for unattended use through Task Scheduler or an RMM.
<br />

## Methodology

AD_Cleanup starts by loading the ActiveDirectory module and finding a domain controller. It uses that same domain controller for every query and deletion so the results stay consistent. It then gets every computer object in the configured OU, including sub-OUs when the search scope is set to Subtree. Active Directory doesn't record when an object was moved into an OU, so the script checks the replication metadata on each computer's `name` attribute instead. If the attribute is still on version 1, the computer was created in the OU and never moved or renamed, so its creation date is used. Otherwise, the script uses the date of the computer's last move or rename. Each computer is logged as over or under the threshold. Every computer over the threshold is then deleted recursively, oldest first, which also removes child objects such as BitLocker recovery information. When the run finishes, the script writes a one-line summary report along with another more verbose report for logging, to then exit with a status code.
<br />

```mermaid
flowchart LR
 A[AD_Cleanup queries the OU] --> B[Replication metadata check]
 B --> C[Days in OU compared to threshold] --> D[Computers and their child objects are deleted]
 D --> E[Log and summary report written]
```

<br />
Example of the one-line summary for email reporting:

```
Computers Deleted: 4 | Errors Encountered: No
```

<br />

> [!WARNING]
> This script permanently deletes AD objects and associated child records **without confirmation**. If the **Recycle Bin** is not enabled in your domain, the deleted objects cannot be easily restored. Test first by adding `-WhatIf` to `Remove-ADObject` in <a href="https://github.com/Contoso-Administrator/" target="_blank">line 0</a>.

## Usage

AD_Cleanup has no parameters. Every setting is in the configuration block at the top of the script, and these variables can be changed if the target OU, threshold or output locations need to be different.

<br />

<table>
  <thead>
    <tr>
      <th>Variable</th>
      <th>Default</th>
      <th>Description</th>
      <th>Location</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><code>$SearchBase</code></td>
      <td><code>"OU=Undiscovered Machines,<br>OU=Computers,<br>OU=Workstations,<br>OU=Corp,<br>DC=contoso,<br>DC=com"</code></td>
      <td>Distinguished name of the<br>OU to clean up</td>
      <td><a href="https://github.com/Contoso-Administrator/AD_Cleanup/blob/c4c4d48d7eda620ae750921dca8ea0bd59b1e478/AD_Cleanup.ps1#L22" target="_blank">line 22</a></td>
    </tr>
    <tr>
      <td><code>$Days</code></td>
      <td><code>60</code></td>
      <td>Number of days a computer<br>can stay in the OU before<br>it's deleted</td>
      <td>[<a href="https://github.com/Contoso-Administrator/AD_Cleanup/blob/c4c4d48d7eda620ae750921dca8ea0bd59b1e478/AD_Cleanup.ps1#L23" target="_blank">line 23</a>](https://github.com/Contoso-Administrator/AD_Cleanup/blob/c4c4d48d7eda620ae750921dca8ea0bd59b1e478/AD_Cleanup.ps1#L23)</td>
    </tr>
    <tr>
      <td><code>$SearchScope</code></td>
      <td><code>Subtree</code></td>
      <td><code>OneLevel</code> = top-level OU only<br><code>Subtree</code> = includes sub-OUs</td>
      <td><a href="https://github.com/Contoso-Administrator/AD_Cleanup/blob/c4c4d48d7eda620ae750921dca8ea0bd59b1e478/AD_Cleanup.ps1#L24" target="_blank">line 24</a></td>
    </tr>
    <tr>
      <td><code>$LogDir</code></td>
      <td><code>C:\Users\Public\<br>Desktop\AD_Cleanup</code></td>
      <td>Folder for the detailed<br>log files, each with<br>a timestamp</td>
      <td><a href="https://github.com/Contoso-Administrator/AD_Cleanup/blob/c4c4d48d7eda620ae750921dca8ea0bd59b1e478/AD_Cleanup.ps1#L25)" target="_blank">line 25</a></td>
    </tr>
    <tr>
      <td><code>$ReportDir</code></td>
      <td><code>C:\AD_Cleanup</code></td>
      <td>Folder for the one-line<br>summary report, which<br>Tanium collects for the email</td>
      <td><a href="https://github.com/Contoso-Administrator/AD_Cleanup/blob/c4c4d48d7eda620ae750921dca8ea0bd59b1e478/AD_Cleanup.ps1#L26" target="_blank]">line 26</a></td>
    </tr>
  </tbody>
</table>

<br />

When scheduling the script in Task Scheduler, set it to run as a service account with the required AD permissions and select **Run whether user is logged on or not**.

<br />

## Logging

Detailed logging is saved in `$LogDir` with the name `AD_Cleanupyyyy_MMdd.log`. Each day's runs go to their own log file, and runs on the same day are added to that day's log. Each log line uses this format: `yyyy-MM-dd HH:mm:ss [LEVEL] Message`. The summary report is saved in `$ReportDir` as `AD_Cleanup.log`. It contains a single plain-text line and is overwritten on every run, so it always reflects the latest result.

<br />

| Level   | Meaning                                                                                   |
| ------- | ----------------------------------------------------------------------------------------- |
| `INFO`  | General progress, per-computer threshold results and successful deletions                 |
| `WARN`  | Available in the logging function but not currently used                                  |
| `ERROR` | Module, domain controller or OU query failure, metadata lookup failure or failed deletion |

<br />

Example of the logs:
```
2026-12-09 02:00:01 [INFO] Script started. SearchBase: OU=Undiscovered Machines,... | Scope: Subtree | Threshold: 60 days
2026-12-09 02:00:02 [INFO] Using domain controller: DC01.ccstenn.com
2026-12-09 02:00:03 [INFO] PC-001234: 74.2 days - OVER threshold (Last moved or renamed)
2026-12-09 02:00:03 [INFO] PC-005678: 12.5 days - under threshold
2026-12-09 02:00:03 [INFO] 1 computer(s) over threshold. Starting deletion.
2026-12-09 02:00:04 [INFO] PC-001234: DELETED (74.2 days in OU)
2026-12-09 02:00:04 [INFO] Report saved: C:\Program Files (x86)\Tanium\Tanium Client\AD_Cleanup\AD_Cleanup.log
2026-12-09 02:00:04 [INFO] Script complete. Deleted: 1, Failed: 0, Errors: 0
```

<br />

## Exit Codes

| Code | Meaning                                                                |
| ---- | ---------------------------------------------------------------------- |
| `0`  | Run completed. All deletions succeeded, or there was nothing to delete |
| `1`  | ActiveDirectory module not available                                   |
| `2`  | Failed to contact a domain controller or query the OU                  |
| `3`  | One or more deletions failed                                           |

<br />

> [!NOTE]
> A failed replication metadata lookup for an individual computer is logged and causes the report to show `Errors Encountered: Yes`, but it does **not** change the exit code. That computer is skipped for the run.

---

<h3>Requirements</h3>

>- Windows PowerShell 5.1 or higher
>- ActiveDirectory module (RSAT: Active Directory Domain Services tools)
>- Rights to read replication metadata and delete computer objects, plus their child objects, in the target OU
>- Write access to both `$LogDir` and `$ReportDir`
>- Designed for unattended runs (Task Scheduler or Tanium) and needs no interactive session
>- AD_Cleanup.ps1 uses the domain controller found by `Get-ADDomainController -Discover`
>- Renaming a computer while it is in the OU resets its day count, because a rename updates the same metadata as a move
>- Time in the OU is the only deletion criterion, so `Enabled` status and `LastLogonDate` are not checked
