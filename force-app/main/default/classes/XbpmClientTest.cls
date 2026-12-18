@IsTest
private class XbpmClientTest {
  private static XbpmCalloutMock mock() {
    XbpmClient.testSettings = new XBPM_Setting__mdt(Named_Credential__c = 'XBPM_Test');
    XbpmCalloutMock m = new XbpmCalloutMock();
    Test.setMock(HttpCalloutMock.class, m);
    return m;
  }

  @IsTest
  static void listsProcessesThroughTheNamedCredential() {
    XbpmCalloutMock m = mock();
    Test.startTest();
    List<Object> items = (List<Object>) JSON.deserializeUntyped(XbpmClient.listProcesses());
    Test.stopTest();
    Assert.areEqual(1, items.size());
    Assert.areEqual('callout:XBPM_Test/api/ext/v1/processes', m.requests[0].getEndpoint());
    Assert.areEqual('GET', m.requests[0].getMethod());
  }

  @IsTest
  static void startsRunWithTextAndValues() {
    XbpmCalloutMock m = mock();
    Test.startTest();
    String run = XbpmClient.startRun('p-1', 'Account 001', new Map<String, Object>{ 'tone' => 'short' });
    Test.stopTest();
    Map<String, Object> sent = (Map<String, Object>) JSON.deserializeUntyped(m.requests[0].getBody());
    Assert.areEqual('p-1', sent.get('process_id'));
    Assert.areEqual('Account 001', sent.get('text'));
    Assert.areEqual('short', ((Map<String, Object>) sent.get('values')).get('tone'));
    Assert.isTrue(run.contains('"r-1"'));
  }

  @IsTest
  static void rejectsIdsThatCouldChangeThePath() {
    XbpmCalloutMock m = mock();
    Test.startTest();
    for (String bad : new List<String>{ null, '../processes', 'r-1?x=1', 'r 1' }) {
      try {
        XbpmClient.getRun(bad);
        Assert.fail('Expected an error for ' + bad);
      } catch (XbpmClient.XbpmException e) {
        Assert.areEqual('not_found', e.reason);
      }
    }
    Test.stopTest();
    Assert.areEqual(0, m.requests.size());
  }

  @IsTest
  static void mapsStatusCodesToReasons() {
    XbpmCalloutMock m = mock();
    Map<Integer, String> expected = new Map<Integer, String>{
      401 => 'login',
      403 => 'forbidden',
      404 => 'not_found',
      429 => 'busy',
      500 => 'error'
    };
    Test.startTest();
    for (Integer status : expected.keySet()) {
      m.status = status;
      try {
        XbpmClient.getRun('r-1');
        Assert.fail('Expected an error for ' + status);
      } catch (XbpmClient.XbpmException e) {
        Assert.areEqual(expected.get(status), e.reason);
      }
    }
    Test.stopTest();
  }

  @IsTest
  static void calloutErrorsTellLoginFromUnreachable() {
    XbpmCalloutMock m = mock();
    m.fail = true;
    Test.startTest();
    try {
      XbpmClient.listProcesses();
      Assert.fail('Expected an error');
    } catch (XbpmClient.XbpmException e) {
      Assert.areEqual('unreachable', e.reason);
    }
    m.failMessage = 'We could not access the credential for this user';
    try {
      XbpmClient.listProcesses();
      Assert.fail('Expected an error');
    } catch (XbpmClient.XbpmException e) {
      Assert.areEqual('login', e.reason);
    }
    Test.stopTest();
  }

  @IsTest
  static void settingsFallBackToTheDefaultNamedCredential() {
    XbpmClient.testSettings = null;
    Assert.isNotNull(XbpmClient.settings().Named_Credential__c);
  }
}
