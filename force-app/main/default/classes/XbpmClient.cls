/**
 * Calls the XBPM external API (/api/ext/v1) through a Named Credential. Every user signs in to XBPM once
 * (External Credential with a per user principal, OAuth 2.0 browser flow with PKCE), so XBPM checks the
 * user's own access to every process and run. No address, token or secret lives in the code.
 */
public with sharing class XbpmClient {
  public static final String DEFAULT_NAMED_CREDENTIAL = 'XBPM';
  private static final Integer TIMEOUT_MS = 20000;
  private static final Pattern SAFE_ID = Pattern.compile('[A-Za-z0-9-]{1,64}');

  /** A failure the user can act on: reason is login, unreachable, not_found, forbidden, busy or error. */
  public class XbpmException extends Exception {
    public String reason = 'error';
  }

  @TestVisible
  private static XBPM_Setting__mdt testSettings;

  public static XBPM_Setting__mdt settings() {
    if (testSettings != null) {
      return testSettings;
    }
    XBPM_Setting__mdt found = XBPM_Setting__mdt.getInstance('Default');
    return found != null ? found : new XBPM_Setting__mdt(Named_Credential__c = DEFAULT_NAMED_CREDENTIAL);
  }

  /** Processes the user may run from Salesforce (JSON list: id, name, description, input_key, inputs). */
  public static String listProcesses() {
    Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(
      send('GET', '/api/ext/v1/processes', null)
    );
    return JSON.serialize(body.get('items'));
  }

  /** Starts a run and returns its short state (JSON: id, status, url, ...). */
  public static String startRun(String processId, String text, Map<String, Object> values) {
    Map<String, Object> payload = new Map<String, Object>{
      'process_id' => checkedId(processId),
      'text' => text == null ? '' : text,
      'values' => values == null ? new Map<String, Object>() : values
    };
    return send('POST', '/api/ext/v1/runs', payload);
  }

  /** State and result of a run started by the user (JSON: status, summary, result, url, ...). */
  public static String getRun(String runId) {
    return send('GET', '/api/ext/v1/runs/' + checkedId(runId), null);
  }

  private static String checkedId(String value) {
    if (value == null || !SAFE_ID.matcher(value).matches()) {
      throw failure('not_found', System.Label.Xbpm_Error_Not_Found);
    }
    return value;
  }

  private static String send(String method, String path, Map<String, Object> payload) {
    HttpRequest req = new HttpRequest();
    req.setEndpoint('callout:' + settings().Named_Credential__c + path);
    req.setMethod(method);
    req.setTimeout(TIMEOUT_MS);
    req.setHeader('Accept', 'application/json');
    if (payload != null) {
      req.setHeader('Content-Type', 'application/json');
      req.setBody(JSON.serialize(payload));
    }
    HttpResponse res;
    try {
      res = new Http().send(req);
    } catch (CalloutException e) {
      // a per user principal without a sign in fails before the request leaves Salesforce
      Boolean login =
        e.getMessage().containsIgnoreCase('credential') || e.getMessage().containsIgnoreCase('authenticat');
      throw login
        ? failure('login', System.Label.Xbpm_Error_Login)
        : failure('unreachable', System.Label.Xbpm_Error_Unreachable);
    }
    Integer status = res.getStatusCode();
    if (status == 200 || status == 201) {
      return res.getBody();
    }
    if (status == 401) {
      throw failure('login', System.Label.Xbpm_Error_Login);
    }
    if (status == 403) {
      throw failure('forbidden', System.Label.Xbpm_Error_Forbidden);
    }
    if (status == 404) {
      throw failure('not_found', System.Label.Xbpm_Error_Not_Found);
    }
    if (status == 429) {
      throw failure('busy', System.Label.Xbpm_Error_Busy);
    }
    throw failure('error', System.Label.Xbpm_Error_Generic + ' (' + status + ')');
  }

  @TestVisible
  private static XbpmException failure(String reason, String message) {
    XbpmException e = new XbpmException(message);
    e.reason = reason;
    return e;
  }
}
