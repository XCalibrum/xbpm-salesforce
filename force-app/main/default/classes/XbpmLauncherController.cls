/**
 * Server side of the xbpmProcessLauncher component: the process list, the start of a run with the record as
 * context and the run state. The record is read in user mode, so XBPM gets only the fields the user may see.
 */
public with sharing class XbpmLauncherController {
  private static final Integer MAX_VALUES = 50;
  private static final Integer MAX_FIELD_TEXT = 2000;

  @AuraEnabled
  public static String getProcesses() {
    try {
      return XbpmClient.listProcesses();
    } catch (XbpmClient.XbpmException e) {
      throw toAura(e);
    }
  }

  @AuraEnabled
  public static String startRun(String processId, Id recordId, String valuesJson) {
    try {
      return XbpmClient.startRun(processId, recordText(recordId), parseValues(valuesJson));
    } catch (XbpmClient.XbpmException e) {
      throw toAura(e);
    }
  }

  @AuraEnabled
  public static String getRun(String runId) {
    try {
      return XbpmClient.getRun(runId);
    } catch (XbpmClient.XbpmException e) {
      throw toAura(e);
    }
  }

  /** Settings the component needs: how often to ask about a run and where the user signs in to XBPM. */
  @AuraEnabled(cacheable=true)
  public static Map<String, Object> getConfig() {
    XBPM_Setting__mdt s = XbpmClient.settings();
    Decimal poll = s.Poll_Seconds__c;
    return new Map<String, Object>{
      'pollSeconds' => poll == null || poll < 2 ? 3 : poll.intValue(),
      'signInUrl' => String.isBlank(s.Sign_In_Url__c) ? '' : s.Sign_In_Url__c
    };
  }

  /** The record as plain text for the process: object label, id and the configured (or name) fields. */
  @TestVisible
  private static String recordText(Id recordId) {
    if (recordId == null) {
      return '';
    }
    Schema.DescribeSObjectResult d = recordId.getSObjectType().getDescribe();
    if (!d.isAccessible()) {
      return '';
    }
    Map<String, Schema.SObjectField> byName = d.fields.getMap();
    List<Schema.DescribeFieldResult> fields = new List<Schema.DescribeFieldResult>();
    for (String name : configuredFields(d.getName())) {
      Schema.SObjectField f = byName.get(name.toLowerCase());
      if (f != null && f.getDescribe().isAccessible()) {
        fields.add(f.getDescribe());
      }
    }
    if (fields.isEmpty()) {
      for (Schema.SObjectField f : byName.values()) {
        Schema.DescribeFieldResult fd = f.getDescribe();
        if (fd.isNameField() && fd.isAccessible()) {
          fields.add(fd);
        }
      }
    }
    List<String> lines = new List<String>{ d.getLabel() + ' ' + recordId };
    if (fields.isEmpty()) {
      return lines[0];
    }
    List<String> names = new List<String>();
    for (Schema.DescribeFieldResult fd : fields) {
      names.add(fd.getName());
    }
    // object and field names come from the schema describe, never from the user
    String soql = 'SELECT ' + String.join(names, ', ') + ' FROM ' + d.getName() + ' WHERE Id = :recordId';
    List<SObject> rows = Database.queryWithBinds(
      soql,
      new Map<String, Object>{ 'recordId' => recordId },
      AccessLevel.USER_MODE
    );
    if (rows.isEmpty()) {
      return lines[0];
    }
    for (Schema.DescribeFieldResult fd : fields) {
      Object value = rows[0].get(fd.getName());
      if (value != null) {
        lines.add(fd.getLabel() + ': ' + String.valueOf(value).abbreviate(MAX_FIELD_TEXT));
      }
    }
    return String.join(lines, '\n');
  }

  /** Fields for one object from the setting, one object per line: "Account: Name, Industry". */
  @TestVisible
  private static List<String> configuredFields(String objectName) {
    String raw = XbpmClient.settings().Record_Fields__c;
    List<String> out = new List<String>();
    if (String.isBlank(raw)) {
      return out;
    }
    for (String line : raw.split('\n')) {
      List<String> parts = line.split(':', 2);
      if (parts.size() == 2 && parts[0].trim().equalsIgnoreCase(objectName)) {
        for (String name : parts[1].split(',')) {
          if (String.isNotBlank(name)) {
            out.add(name.trim());
          }
        }
      }
    }
    return out;
  }

  @TestVisible
  private static Map<String, Object> parseValues(String valuesJson) {
    if (String.isBlank(valuesJson)) {
      return new Map<String, Object>();
    }
    Object parsed;
    try {
      parsed = JSON.deserializeUntyped(valuesJson);
    } catch (JSONException e) {
      throw new AuraHandledException(System.Label.Xbpm_Error_Generic);
    }
    if (!(parsed instanceof Map<String, Object>) || ((Map<String, Object>) parsed).size() > MAX_VALUES) {
      throw new AuraHandledException(System.Label.Xbpm_Error_Generic);
    }
    return (Map<String, Object>) parsed;
  }

  /** The component reads the reason (for example login) and the message from a JSON message. */
  private static AuraHandledException toAura(XbpmClient.XbpmException e) {
    String body = JSON.serialize(
      new Map<String, String>{ 'reason' => e.reason, 'message' => e.getMessage() }
    );
    AuraHandledException aura = new AuraHandledException(body);
    aura.setMessage(body);
    return aura;
  }
}
