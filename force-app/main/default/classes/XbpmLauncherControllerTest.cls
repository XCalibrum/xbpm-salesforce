@IsTest
private class XbpmLauncherControllerTest {
  private static XbpmCalloutMock mock(String fields) {
    XbpmClient.testSettings = new XBPM_Setting__mdt(
      Named_Credential__c = 'XBPM_Test',
      Poll_Seconds__c = 5,
      Record_Fields__c = fields,
      Sign_In_Url__c = '/lightning/settings/personal/ExternalCredentials/home'
    );
    XbpmCalloutMock m = new XbpmCalloutMock();
    Test.setMock(HttpCalloutMock.class, m);
    return m;
  }

  private static List<Account> accounts(Integer count) {
    List<Account> rows = new List<Account>();
    for (Integer i = 0; i < count; i++) {
      rows.add(new Account(Name = 'Test Account ' + i, Industry = 'Banking', Description = 'Line ' + i));
    }
    insert rows;
    return rows;
  }

  @IsTest
  static void startSendsConfiguredFieldsOfTheRecord() {
    Account acc = accounts(1)[0];
    XbpmCalloutMock m = mock('Contact: LastName\nAccount: Name, Industry, NotAField__c');
    Test.startTest();
    String run = XbpmLauncherController.startRun('p-1', acc.Id, '{"tone":"short"}');
    Test.stopTest();
    Map<String, Object> sent = (Map<String, Object>) JSON.deserializeUntyped(m.requests[0].getBody());
    String text = (String) sent.get('text');
    Assert.isTrue(text.contains(String.valueOf(acc.Id)), text);
    Assert.isTrue(text.contains('Test Account 0'), text);
    Assert.isTrue(text.contains('Banking'), text);
    Assert.isFalse(text.contains('Line 0'), 'Description is not configured');
    Assert.isTrue(run.contains('"r-1"'));
  }

  @IsTest
  static void withoutSettingTheNameFieldIsSent() {
    Account acc = accounts(1)[0];
    mock(null);
    Test.startTest();
    String text = XbpmLauncherController.recordText(acc.Id);
    Test.stopTest();
    Assert.isTrue(text.contains('Test Account 0'), text);
    Assert.isFalse(text.contains('Banking'), text);
  }

  @IsTest
  static void recordTextWorksForManyRecords() {
    List<Account> rows = accounts(200);
    mock('Account: Name');
    Test.startTest();
    for (Integer i = 0; i < 20; i++) {
      Assert.isTrue(XbpmLauncherController.recordText(rows[i].Id).contains(rows[i].Name));
    }
    Test.stopTest();
    Assert.areEqual('', XbpmLauncherController.recordText(null));
  }

  @IsTest
  static void userWithoutAccessToTheRecordSendsNoFields() {
    Account acc = accounts(1)[0];
    mock('Account: Name');
    User minimal = new User(
      Alias = 'xbpmmin',
      Email = 'xbpm.minimal@example.com',
      EmailEncodingKey = 'UTF-8',
      LastName = 'Minimal',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'Europe/Warsaw',
      ProfileId = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce' LIMIT 1]
      .Id,
      Username = 'xbpm.minimal.' + System.currentTimeMillis() + '@example.com'
    );
    insert minimal;
    String text;
    Test.startTest();
    System.runAs(minimal) {
      text = XbpmLauncherController.recordText(acc.Id);
    }
    Test.stopTest();
    Assert.isFalse(text.contains('Test Account 0'), text);
  }

  @IsTest
  static void processesRunAndConfigPassThrough() {
    mock(null);
    Test.startTest();
    List<Object> items = (List<Object>) JSON.deserializeUntyped(XbpmLauncherController.getProcesses());
    String run = XbpmLauncherController.getRun('r-1');
    Map<String, Object> config = XbpmLauncherController.getConfig();
    Test.stopTest();
    Assert.areEqual(1, items.size());
    Assert.isTrue(run.contains('succeeded'));
    Assert.areEqual(5, config.get('pollSeconds'));
    Assert.isTrue(((String) config.get('signInUrl')).startsWith('/lightning'));
  }

  @IsTest
  static void errorsCarryReasonForTheComponent() {
    XbpmCalloutMock m = mock(null);
    m.status = 401;
    Test.startTest();
    for (Integer i = 0; i < 3; i++) {
      try {
        if (i == 0) {
          XbpmLauncherController.getProcesses();
        } else if (i == 1) {
          XbpmLauncherController.getRun('r-1');
        } else {
          XbpmLauncherController.startRun('p-1', null, null);
        }
        Assert.fail('Expected an error');
      } catch (AuraHandledException e) {
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(e.getMessage());
        Assert.areEqual('login', body.get('reason'));
      }
    }
    Test.stopTest();
  }

  @IsTest
  static void rejectsBrokenOrHugeValues() {
    mock(null);
    String huge = '{';
    for (Integer i = 0; i < 60; i++) {
      huge += (i > 0 ? ',' : '') + '"k' + i + '":1';
    }
    huge += '}';
    for (String bad : new List<String>{ 'not json', '[1,2]', huge }) {
      try {
        XbpmLauncherController.parseValues(bad);
        Assert.fail('Expected an error for ' + bad.left(20));
      } catch (AuraHandledException e) {
        Assert.isNotNull(e.getMessage());
      }
    }
    Assert.areEqual(0, XbpmLauncherController.parseValues('').size());
  }

  @IsTest
  static void configHasSafeDefaults() {
    XbpmClient.testSettings = new XBPM_Setting__mdt(Named_Credential__c = 'XBPM_Test');
    Map<String, Object> config = XbpmLauncherController.getConfig();
    Assert.areEqual(3, config.get('pollSeconds'));
    Assert.areEqual('', config.get('signInUrl'));
  }
}
