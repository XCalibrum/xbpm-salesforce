/**
 * Test double for the XBPM API: answers by method and path and remembers the requests it got.
 */
@IsTest
public class XbpmCalloutMock implements HttpCalloutMock {
  public Integer status = 200;
  public Boolean fail = false;
  public String failMessage = 'Unable to connect';
  public List<HttpRequest> requests = new List<HttpRequest>();

  public static final String PROCESSES =
    '{"items":[{"id":"p-1","name":"Account summary","description":"Short summary",' +
    '"input_key":"context","show_result":true,"inputs":[{"key":"context","label":"Context","type":"textarea",' +
    '"required":true},{"key":"tone","label":"Tone","type":"choice","required":false,' +
    '"options":[{"key":"short","label":"Short"}]}]}]}';
  public static final String RUN =
    '{"id":"r-1","process_id":"p-1","name":"Account summary","status":"running",' +
    '"summary":null,"url":"https://xbpm.example.com/runs/r-1"}';
  public static final String DONE =
    '{"id":"r-1","status":"succeeded","summary":"Ready","result":"All good",' +
    '"url":"https://xbpm.example.com/runs/r-1","artifacts":[]}';

  public HttpResponse respond(HttpRequest req) {
    requests.add(req);
    if (fail) {
      throw new CalloutException(failMessage);
    }
    HttpResponse res = new HttpResponse();
    res.setStatusCode(status);
    res.setHeader('Content-Type', 'application/json');
    String path = req.getEndpoint().substringAfter('/api/ext/v1');
    if (status >= 300) {
      res.setBody('{"error":"x"}');
    } else if (path == '/processes') {
      res.setBody(PROCESSES);
    } else if (path == '/runs' && req.getMethod() == 'POST') {
      res.setStatusCode(201);
      res.setBody(RUN);
    } else {
      res.setBody(DONE);
    }
    return res;
  }
}
