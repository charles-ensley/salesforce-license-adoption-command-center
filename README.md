# Salesforce License Utilization & Adoption Command Center

A drop-in kit that rebuilds the most useful parts of the **retired Salesforce Optimizer**: login activity, user adoption, and license reclamation. Point your coding agent (Cursor, Claude Code, etc.) at this repo, connect it to your org, and it deploys native reports, a dashboard, and a sleek Apex-backed **Lightning Web Component command center**.

> ### ⚠️ Unofficial, directional resource — read first
> This is a **community / directional** resource. It is **not** an official Salesforce product, is **not affiliated with, endorsed by, or supported by Salesforce**, and comes with **no warranty** (see [LICENSE](LICENSE)).
>
> **You are the admin of record.** Treat everything here as a starting point, not a finished solution. **Review every component, deploy to a sandbox or scratch org first, and validate the logic and thresholds against your own org's licensing agreement and policies** before using it to make seat/license decisions. Metric definitions here are pragmatic approximations (see *Caveats*), not contractual license counts.

---

## What it builds

Everything is **declarative-first and additive**. It creates **no custom fields on the `User` object** and modifies no existing metadata.

| Component | API name | Notes |
|-----------|----------|-------|
| Custom report type | `License_PermSet_Assignments` | `PermissionSetLicenseAssign` + assignee fields |
| Report folder | `License_Adoption_Governance` | "License & Adoption Governance" |
| Report 1 | `Stale_And_Never_Logged_In_Users` | Row-level formula "Days Since Last Login" |
| Report 2 | `Monthly_Active_Users_MAU` | Unique count, login history |
| Report 3 | `Paid_AddOn_License_Utilization` | Uses the custom report type |
| Report 4 | `Meaningful_Adoption_Logins_vs_Records` | Activities by user |
| Dashboard | `License_Governance_Command_Center` | Metric + Bar + Column + Table |
| Apex | `LicenseCommandCenterController` (+ test) | One cached call, ~91% covered |
| LWC | `licenseCommandCenter` | SLDS 2, dark-mode friendly, deep links |
| App Page / Tab | `License_Command_Center` | Ready to surface |
| Permission set | `License_Command_Center_Admin` | Apex + tab access |

### The five governance metrics

| # | Metric | Question it answers | Source object |
|---|--------|---------------------|---------------|
| 1 | Stale & Never-Logged-In Users | Which paid seats can I reclaim? | `User` |
| 2 | Monthly Active Users (MAU) | How many unique people actually log in each month? | `LoginHistory` |
| 3 | Paid Add-On License Utilization | Who holds expensive feature licenses? | `PermissionSetLicenseAssign` |
| 4 | Meaningful Adoption | Who logs in but never creates anything (downgrade candidates)? | `Task` / `Event` |
| 5 | Frozen Users | Which frozen accounts still consume a seat? | `UserLogin` |

---

## Install

**Prerequisites:** Salesforce CLI v2 (`sf`), and an authenticated org (`sf org login web`). **Use a sandbox or scratch org first.**

```bash
git clone https://github.com/charles-ensley/salesforce-license-adoption-command-center.git
cd salesforce-license-adoption-command-center

# Confirm the target org
sf org display -o <org>

# 1. Report type
sf project deploy start -d force-app/main/default/reportTypes -o <org>

# 2. Reports (folder + 4 reports deploy together)
sf project deploy start -d force-app/main/default/reports -o <org>

# 3. Dashboard (see "Dashboard running user" below)
sf project deploy start -d force-app/main/default/dashboards -o <org>

# 4. Apex + LWC + App Page + tab + permission set (runs the Apex test)
sf project deploy start \
  -d force-app/main/default/classes/LicenseCommandCenterController.cls \
  -d force-app/main/default/classes/LicenseCommandCenterController.cls-meta.xml \
  -d force-app/main/default/classes/LicenseCommandCenterControllerTest.cls \
  -d force-app/main/default/classes/LicenseCommandCenterControllerTest.cls-meta.xml \
  -d force-app/main/default/lwc/licenseCommandCenter \
  -d force-app/main/default/flexipages/License_Command_Center.flexipage-meta.xml \
  -d force-app/main/default/tabs/License_Command_Center.tab-meta.xml \
  -d force-app/main/default/permissionsets/License_Command_Center_Admin.permissionset-meta.xml \
  -o <org> --test-level RunSpecifiedTests --tests LicenseCommandCenterControllerTest

# 5. Assign the permission set to yourself
sf org assign permset -n License_Command_Center_Admin -o <org>
```

Then add the **License Utilization Command Center** component (or the **License Command Center** App Page) to any Lightning App or Home page, and share the report/dashboard folders with the right roles/groups.

### Prefer to drive it with a coding agent?

Paste this into your agent after cloning:

```
Deploy this SFDX project to my connected Salesforce org with the Salesforce CLI, in this order,
validating each step with a dry run first: reportTypes, then reports (folder + reports together),
then dashboards, then the Apex + LWC + flexipage + tab + permission set (run the Apex test), then
assign the permission set to me. Before deploying the dashboard, read "Dashboard running user" in
the README and set the running user appropriately for my org. Report any component that fails and
how you fixed it. Do not create or modify anything outside this project.
```

---

## Admin considerations (please read before you rely on it)

- **Sandbox first.** Deploy and validate in a sandbox/scratch org before production. Confirm the Apex test passes and review the LWC against your UI standards.
- **Dashboard running user.** The included dashboard ships as `dashboardType=LoggedInUser` ("View Dashboard As" the viewer) so it deploys anywhere. For **org-wide** license governance, change it to `SpecifiedUser` and set `<runningUser>` to a System Administrator (or a user with **View All Data**); otherwise role-hierarchy filtering hides users below the viewer. See the comment in the dashboard XML.
- **Folder sharing / visibility.** Report and dashboard **folders** are shared separately from object permissions. Share the *License & Adoption Governance* folders with the admins/managers who should see them. The permission set grants Apex + tab access only.
- **Security model.** The Apex controller is `with sharing` and read-only (`@AuraEnabled(cacheable=true)`), querying system objects (`UserLicense`, `LoginHistory`, `PermissionSetLicenseAssign`, `UserLogin`, `User`, `Task`, `Event`). Users still need access to those objects/records. Review per your least-privilege standards.
- **`LoginHistory` retention.** Salesforce retains `LoginHistory` for roughly **6 months**, so the MAU trend only goes back that far. For longer history, export regularly or use Event Monitoring / Login Forensics.
- **Time zones & relative dates.** Filters use relative literals (`LAST_N_DAYS:30`, `LAST_N_DAYS:180`) evaluated in the running user's time zone. "Month" groupings are calendar months.
- **Metric definitions are approximations.** "Read-Only Candidates" = (unique logins in 30 days) − (users who created a Task/Event in 30 days); it is a **heuristic**, not proof a user is read-only. "Meaningful Adoption" uses Activities by default — substitute Opportunities/Cases if that better reflects your org. Validate before acting on any downgrade/reclamation.
- **License counts are directional.** `UserLicense.UsedLicenses`/`TotalLicenses` and permission-set-license assignments inform planning; they are **not** a substitute for your Salesforce order form or contract. Confirm entitlements with your AE / account team before purchasing or reclaiming.
- **Governor limits.** All queries are aggregate/cached and lightweight for typical orgs. Very large orgs (hundreds of thousands of login rows) should spot-check performance.
- **No automation / no destructive actions.** This kit **only reports**. It never deactivates, freezes, downgrades, or deletes users. Any remediation is a manual admin decision.
- **Change management.** Follow your normal deployment/change-control process; nothing here bypasses it.

---

## Caveats & platform notes (the things that otherwise cost deploy iterations)

1. `ReportTypeCategory`: use `other` (not `administrative`).
2. **Frozen users (Metric 5) is LWC-only.** `UserLogin` cannot be the base object of a custom report type (*"Table UserLogin cannot be the outermost table..."*), and a `User`+`UserLogins` join is rejected by the report-type compiler — so there is no native "Frozen" report. The LWC covers it with `SELECT COUNT() FROM UserLogin WHERE IsFrozen = true`.
3. **`LoginHistory.Status` is not filterable in SOQL.** It *is* filterable in a native report, so the MAU report keeps `Login Status = Success` while the LWC counts distinct login users without it.
4. Report names max **40 characters**; a grouped field cannot also be a detail column.
5. Standard `User` report tokens: `FULL_NAME`, `USERNAME`, `LICENSE_TYPE` (= User Type), `ACTIVE`, `LAST_LOGIN`, `CREATED_DATE`, and a Login History category (`LOGIN_DATETIME`, `LOGIN_DATE`, `LOGIN_STATUS`). Boolean values are `true`/`false`; relative dates are `LAST_N_DAYS:30`.
6. Custom-report-type columns use a `$` path in report metadata (e.g. `PermissionSetLicenseAssign$Assignee.LastLoginDate`); the `<reportType>` value is the dev name **with** `__c`.
7. Row-level formula references report tokens: `TODAY() - DATEVALUE(LAST_LOGIN)`.
8. Folder files are `reports/<Folder>-meta.xml` / `dashboards/<Folder>-meta.xml`; deploy folders and contents **together** (deploys roll back on any error).
9. Dashboard quirks: `Metric`/`Table` need `indicator*Color`; charts need `chartAxisRange`; use `Bar` (no `HorizontalBarGrouped`); `sortBy` is `RowValueDescending`.
10. `Report` records can't be deleted via the data API — use `sf project delete source -m "Report:<Folder>/<DevName>"`.
11. Discover report-type identifiers with `GET /services/data/vXX/analytics/report-types` (Users = `User`, Tasks and Events = `Activity`).

---

## SOQL behind the LWC

```sql
-- Salesforce license pool
SELECT TotalLicenses, UsedLicenses FROM UserLicense WHERE Name = 'Salesforce';

-- Stale (incl. never logged in)
SELECT COUNT() FROM User
WHERE IsActive = true AND UserType = 'Standard'
  AND (LastLoginDate < LAST_N_DAYS:30 OR LastLoginDate = null);

-- MAU (unique logins, 30 days)  -- do NOT filter LoginHistory.Status in SOQL
SELECT COUNT_DISTINCT(UserId) FROM LoginHistory WHERE LoginTime = LAST_N_DAYS:30;

-- MAU 6-month trend
SELECT CALENDAR_YEAR(LoginTime) yr, CALENDAR_MONTH(LoginTime) mo, COUNT_DISTINCT(UserId) cnt
FROM LoginHistory WHERE LoginTime = LAST_N_DAYS:180
GROUP BY CALENDAR_YEAR(LoginTime), CALENDAR_MONTH(LoginTime)
ORDER BY CALENDAR_YEAR(LoginTime), CALENDAR_MONTH(LoginTime);

-- Paid add-on / permission set license utilization (active assignees)
SELECT PermissionSetLicense.MasterLabel label, COUNT(Id) cnt
FROM PermissionSetLicenseAssign
WHERE Assignee.IsActive = true AND PermissionSetLicense.MasterLabel != null
GROUP BY PermissionSetLicense.MasterLabel ORDER BY COUNT(Id) DESC;

-- Meaningful adoption: contributors in last 30 days (union owners of both)
SELECT OwnerId FROM Task  WHERE CreatedDate = LAST_N_DAYS:30 GROUP BY OwnerId;
SELECT OwnerId FROM Event WHERE CreatedDate = LAST_N_DAYS:30 GROUP BY OwnerId;

-- Frozen users still consuming a seat
SELECT COUNT() FROM UserLogin WHERE IsFrozen = true;
```

---

## Removal

```bash
sf project delete source -o <org> \
  -m "CustomTab:License_Command_Center" \
  -m "FlexiPage:License_Command_Center" \
  -m "PermissionSet:License_Command_Center_Admin" \
  -m "LightningComponentBundle:licenseCommandCenter" \
  -m "ApexClass:LicenseCommandCenterController" \
  -m "ApexClass:LicenseCommandCenterControllerTest" \
  -m "Report:License_Adoption_Governance/Stale_And_Never_Logged_In_Users" \
  -m "Report:License_Adoption_Governance/Monthly_Active_Users_MAU" \
  -m "Report:License_Adoption_Governance/Paid_AddOn_License_Utilization" \
  -m "Report:License_Adoption_Governance/Meaningful_Adoption_Logins_vs_Records" \
  -m "Dashboard:License_Adoption_Governance/License_Governance_Command_Center" \
  -m "ReportType:License_PermSet_Assignments"
```

---

## Contributing

Issues and PRs welcome. This is a directional resource — if you harden a metric, add a report type, or improve the LWC, please share it back. No support is implied or provided.
