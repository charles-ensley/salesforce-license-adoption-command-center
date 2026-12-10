public with sharing class LicenseCommandCenterController {
    // Backs the licenseCommandCenter LWC: a single cached call that aggregates the
    // five License & Adoption Governance metrics (the ones the retired Salesforce
    // Optimizer used to surface) plus deep links to the native reports/dashboard.

    private static final String SF_LICENSE_NAME = 'Salesforce';
    private static final Integer STALE_DAYS = 30;
    private static final Integer TREND_DAYS = 180;
    private static final Integer TOP_ADDON_LIMIT = 8;

    public class LabelValue {
        @AuraEnabled public String label;
        @AuraEnabled public Integer value;
        public LabelValue(String label, Integer value) {
            this.label = label;
            this.value = value;
        }
    }

    public class LinkItem {
        @AuraEnabled public String label;
        @AuraEnabled public String id;
        @AuraEnabled public String type; // Report or Dashboard
        public LinkItem(String label, String id, String type) {
            this.label = label;
            this.id = id;
            this.type = type;
        }
    }

    public class Metrics {
        @AuraEnabled public Integer sfLicenseUsed = 0;
        @AuraEnabled public Integer sfLicenseTotal = 0;
        @AuraEnabled public Integer sfLicenseAvailable = 0;
        @AuraEnabled public Integer sfLicenseUtilization = 0; // percent
        @AuraEnabled public Integer activeStandardUsers = 0;
        @AuraEnabled public Integer staleUsers = 0;       // active standard, no login 30d (incl never)
        @AuraEnabled public Integer neverLoggedIn = 0;
        @AuraEnabled public Integer mau30 = 0;            // unique users with a login in last 30d
        @AuraEnabled public Integer contributors30 = 0;   // unique users who created an activity in 30d
        @AuraEnabled public Integer readOnlyCandidates = 0; // logged in but created nothing
        @AuraEnabled public Integer frozenUsers = 0;
        @AuraEnabled public List<LabelValue> mauTrend = new List<LabelValue>();
        @AuraEnabled public List<LabelValue> topAddOnLicenses = new List<LabelValue>();
        @AuraEnabled public List<LinkItem> links = new List<LinkItem>();
        @AuraEnabled public Datetime generatedAt;
    }

    @AuraEnabled(cacheable=true)
    public static Metrics getMetrics() {
        Metrics m = new Metrics();
        m.generatedAt = Datetime.now();

        // 1. Salesforce license pool
        for (UserLicense ul : [
            SELECT TotalLicenses, UsedLicenses
            FROM UserLicense
            WHERE Name = :SF_LICENSE_NAME
            LIMIT 1
        ]) {
            m.sfLicenseTotal = safeInt(ul.TotalLicenses);
            m.sfLicenseUsed = safeInt(ul.UsedLicenses);
        }
        m.sfLicenseAvailable = Math.max(0, m.sfLicenseTotal - m.sfLicenseUsed);
        m.sfLicenseUtilization = m.sfLicenseTotal > 0
            ? (Integer) Math.round((Double) m.sfLicenseUsed / m.sfLicenseTotal * 100)
            : 0;

        // 2. Active standard users + stale / never-logged-in
        m.activeStandardUsers = Database.countQuery(
            'SELECT COUNT() FROM User WHERE IsActive = true AND UserType = \'Standard\''
        );
        m.staleUsers = Database.countQuery(
            'SELECT COUNT() FROM User WHERE IsActive = true AND UserType = \'Standard\' ' +
            'AND (LastLoginDate < LAST_N_DAYS:' + STALE_DAYS + ' OR LastLoginDate = null)'
        );
        m.neverLoggedIn = Database.countQuery(
            'SELECT COUNT() FROM User WHERE IsActive = true AND UserType = \'Standard\' AND LastLoginDate = null'
        );

        // 3. Monthly Active Users (unique) - current window + 6-month trend
        m.mau30 = countDistinctLoginUsers(STALE_DAYS);
        m.mauTrend = buildMauTrend();

        // 4. Paid add-on / permission set license utilization (active assignees)
        for (AggregateResult ar : [
            SELECT PermissionSetLicense.MasterLabel label, COUNT(Id) cnt
            FROM PermissionSetLicenseAssign
            WHERE Assignee.IsActive = true AND PermissionSetLicense.MasterLabel != null
            GROUP BY PermissionSetLicense.MasterLabel
            ORDER BY COUNT(Id) DESC
            LIMIT :TOP_ADDON_LIMIT
        ]) {
            m.topAddOnLicenses.add(new LabelValue(
                (String) ar.get('label'),
                (Integer) ar.get('cnt')
            ));
        }

        // 5. Meaningful adoption - contributors vs. passive (read-only) users
        Set<Id> contributors = new Set<Id>();
        for (AggregateResult ar : [
            SELECT OwnerId oid FROM Task WHERE CreatedDate = LAST_N_DAYS:30 GROUP BY OwnerId
        ]) {
            contributors.add((Id) ar.get('oid'));
        }
        for (AggregateResult ar : [
            SELECT OwnerId oid FROM Event WHERE CreatedDate = LAST_N_DAYS:30 GROUP BY OwnerId
        ]) {
            contributors.add((Id) ar.get('oid'));
        }
        m.contributors30 = contributors.size();
        m.readOnlyCandidates = Math.max(0, m.mau30 - m.contributors30);

        // Frozen users still consuming a seat
        m.frozenUsers = Database.countQuery('SELECT COUNT() FROM UserLogin WHERE IsFrozen = true');

        // Deep links to the native reports + dashboard (resolved per-org)
        m.links = buildLinks();

        return m;
    }

    private static Integer countDistinctLoginUsers(Integer days) {
        List<AggregateResult> res = Database.query(
            'SELECT COUNT_DISTINCT(UserId) cnt FROM LoginHistory ' +
            'WHERE LoginTime = LAST_N_DAYS:' + days
        );
        return res.isEmpty() ? 0 : safeInt((Decimal) res[0].get('cnt'));
    }

    private static List<LabelValue> buildMauTrend() {
        Map<String, Integer> byMonth = new Map<String, Integer>();
        List<String> order = new List<String>();
        String[] names = new String[]{
            'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'
        };
        for (AggregateResult ar : [
            SELECT CALENDAR_YEAR(LoginTime) yr, CALENDAR_MONTH(LoginTime) mo,
                   COUNT_DISTINCT(UserId) cnt
            FROM LoginHistory
            WHERE LoginTime = LAST_N_DAYS:180
            GROUP BY CALENDAR_YEAR(LoginTime), CALENDAR_MONTH(LoginTime)
            ORDER BY CALENDAR_YEAR(LoginTime), CALENDAR_MONTH(LoginTime)
        ]) {
            Integer yr = (Integer) ar.get('yr');
            Integer mo = (Integer) ar.get('mo');
            String key = names[mo - 1] + ' ' + String.valueOf(yr).right(2);
            byMonth.put(key, safeInt((Decimal) ar.get('cnt')));
            order.add(key);
        }
        List<LabelValue> trend = new List<LabelValue>();
        for (String k : order) {
            trend.add(new LabelValue(k, byMonth.get(k)));
        }
        return trend;
    }

    private static List<LinkItem> buildLinks() {
        List<LinkItem> links = new List<LinkItem>();
        Map<String, String> reportLabels = new Map<String, String>{
            'Stale_And_Never_Logged_In_Users' => 'Stale & Never-Logged-In Users',
            'Monthly_Active_Users_MAU' => 'Monthly Active Users',
            'Paid_AddOn_License_Utilization' => 'Paid Add-On License Utilization',
            'Meaningful_Adoption_Logins_vs_Records' => 'Meaningful Adoption'
        };
        for (Report r : [
            SELECT Id, DeveloperName FROM Report WHERE DeveloperName IN :reportLabels.keySet()
        ]) {
            links.add(new LinkItem(reportLabels.get(r.DeveloperName), r.Id, 'Report'));
        }
        for (Dashboard d : [
            SELECT Id FROM Dashboard WHERE DeveloperName = 'License_Governance_Command_Center' LIMIT 1
        ]) {
            links.add(new LinkItem('Full Governance Dashboard', d.Id, 'Dashboard'));
        }
        return links;
    }

    private static Integer safeInt(Decimal d) {
        return d == null ? 0 : d.intValue();
    }
}
