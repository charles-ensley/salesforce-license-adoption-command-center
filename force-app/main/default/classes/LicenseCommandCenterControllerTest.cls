@isTest
private class LicenseCommandCenterControllerTest {
    @testSetup
    static void setup() {
        Profile p = [SELECT Id FROM Profile WHERE UserType = 'Standard' LIMIT 1];
        String uniq = 'lcc' + String.valueOf(Datetime.now().getTime());
        User u = new User(
            FirstName = 'License',
            LastName = 'CommandCenter',
            Alias = 'lcc',
            Email = uniq + '@example.com',
            Username = uniq + '@lcc.example.com',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/New_York',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert u;
    }

    @isTest
    static void returnsPopulatedMetrics() {
        Test.startTest();
        LicenseCommandCenterController.Metrics m = LicenseCommandCenterController.getMetrics();
        Test.stopTest();

        System.assertNotEquals(null, m, 'Metrics wrapper should be returned');
        System.assertNotEquals(null, m.generatedAt, 'generatedAt should be set');
        System.assert(m.activeStandardUsers >= 1, 'Should count at least the seeded standard user');
        System.assert(m.sfLicenseUtilization >= 0 && m.sfLicenseUtilization <= 100,
            'Utilization is a valid percentage');
        System.assert(m.sfLicenseAvailable >= 0, 'Available seats non-negative');
        System.assert(m.staleUsers >= 0, 'Stale count non-negative');
        System.assert(m.neverLoggedIn >= 0, 'Never-logged-in count non-negative');
        System.assert(m.readOnlyCandidates >= 0, 'Read-only candidates non-negative');
        System.assert(m.frozenUsers >= 0, 'Frozen users non-negative');
        System.assertNotEquals(null, m.mauTrend, 'mauTrend list initialized');
        System.assertNotEquals(null, m.topAddOnLicenses, 'topAddOnLicenses list initialized');
        System.assertNotEquals(null, m.links, 'links list initialized');
    }

    @isTest
    static void innerWrappersConstruct() {
        LicenseCommandCenterController.LabelValue lv =
            new LicenseCommandCenterController.LabelValue('Salesforce', 42);
        LicenseCommandCenterController.LinkItem li =
            new LicenseCommandCenterController.LinkItem('Report A', '00O000000000000', 'Report');
        System.assertEquals('Salesforce', lv.label, 'label set');
        System.assertEquals(42, lv.value, 'value set');
        System.assertEquals('Report', li.type, 'type set');
    }
}
