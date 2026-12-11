{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.CallbacksLinks;

interface

uses
  System.SysUtils, System.Classes, System.JSON, DUnitX.TestFramework,

  Neon.Core.Types,
  Neon.Core.Persistence,
  Neon.Core.Persistence.JSON,

  OpenAPI.Model.Classes,

  OpenAPI.Tests.Utils;

type
  /// <summary>
  ///   Callback Objects and Link Objects must survive a read/write round-trip in their spec shape. A Callback is a map
  ///   from a runtime expression (e.g. "{$request.body#/callbackUrl}") straight to a Path Item, with no wrapping key. A
  ///   Link's "parameters" maps names to any value (a runtime expression string or a constant), and its "requestBody"
  ///   is any value too. Subtrees are compared as JSON, ignoring the order of object members
  /// </summary>
  [TestFixture]
  [Category('callbacks-links')]
  TTestOpenAPICallbacksLinks = class(TObject)
  private
    FErrors: TStringList;

    function Config: INeonConfiguration;

    /// <summary>
    ///   Reads ADocument into a new TOpenAPIDocument and writes it back. Fails if Neon logs errors. The caller frees
    ///   the result
    /// </summary>
    function RoundTrip(const ADocument: string): TJSONObject;

    /// <summary>
    ///   Asserts that the subtree at APath is the same JSON in the input document and in the written one
    /// </summary>
    procedure AssertSameSubtree(const ADocument: string; const APath: array of string);
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestRoundTripOperationCallback;

    [Test]
    procedure TestRoundTripCallbackWithTwoExpressions;

    [Test]
    procedure TestRoundTripComponentCallbackAndRef;

    [Test]
    procedure TestRoundTripLinkParameterExpressions;

    [Test]
    procedure TestRoundTripLinkParameterConstants;

    [Test]
    procedure TestRoundTripLinkRequestBodyExpression;

    [Test]
    procedure TestRoundTripLinkRequestBodyLiteral;

    [Test]
    procedure TestRoundTripLinkOtherMembers;

    [Test]
    procedure TestRoundTripComponentLinkAndRef;

    [Test]
    procedure TestBuildCallbackInCode;

    [Test]
    procedure TestBuildLinkInCode;
  end;

implementation

const
  DocStart = '{"openapi":"3.1.1","info":{"title":"t","version":"1"},';
  Ok = '"responses":{"200":{"description":"ok"}}';

{ TTestOpenAPICallbacksLinks }

procedure TTestOpenAPICallbacksLinks.Setup;
begin
  FErrors := TStringList.Create;
end;

procedure TTestOpenAPICallbacksLinks.TearDown;
begin
  FErrors.Free;
end;

function TTestOpenAPICallbacksLinks.Config: INeonConfiguration;
var
  LErrors: TStringList;
begin
  LErrors := FErrors;
  Result := TOpenAPITestUtils.Config;
  Result.SetPrettyPrint(False);
  Result.SetOnError(
    procedure (const AMessage: string; AOperation: TNeonOperation)
    begin
      LErrors.Add(AMessage);
    end
  );
end;

function TTestOpenAPICallbacksLinks.RoundTrip(const ADocument: string): TJSONObject;
var
  LDocument: TOpenAPIDocument;
  LIn: TJSONValue;
begin
  LIn := TJSONObject.ParseJSONValue(ADocument);
  Assert.IsNotNull(LIn, 'Invalid test JSON');
  LDocument := TOpenAPITestUtils.NewDocument;
  try
    try
      TNeon.JSONToObject(LDocument, LIn, Config);
    finally
      LIn.Free;
    end;
    Assert.AreEqual('', FErrors.Text, 'Neon logged errors while reading');

    Result := TNeon.ObjectToJSON(LDocument, Config) as TJSONObject;
    Assert.AreEqual('', FErrors.Text, 'Neon logged errors while writing');
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPICallbacksLinks.AssertSameSubtree(const ADocument: string; const APath: array of string);
var
  LIn: TJSONValue;
  LOut: TJSONObject;
  LExpected: TJSONValue;
  LActual: TJSONValue;
  LWhere: string;
begin
  LWhere := string.Join('/', APath);
  LIn := TJSONObject.ParseJSONValue(ADocument);
  try
    LExpected := TOpenAPITestUtils.Subtree(LIn, APath);
    Assert.IsNotNull(LExpected, 'Test input has nothing at ' + LWhere);

    LOut := RoundTrip(ADocument);
    try
      LActual := TOpenAPITestUtils.Subtree(LOut, APath);
      Assert.IsNotNull(LActual, Format('Nothing written at %s. Written: %s', [LWhere, LOut.ToJSON]));
      Assert.IsTrue(TOpenAPITestUtils.SameJSON(LExpected, LActual),
        Format('At %s expected %s but got %s', [LWhere, LExpected.ToJSON, LActual.ToJSON]));
    finally
      LOut.Free;
    end;
  finally
    LIn.Free;
  end;
end;

procedure TTestOpenAPICallbacksLinks.TestRoundTripOperationCallback;
const
  Doc = DocStart +
    '"paths":{"/subscribe":{"post":{' + Ok + ',"callbacks":{"onEvent":{' +
    '"{$request.body#/callbackUrl}":{"post":{"requestBody":{"content":{"application/json":{"schema":' +
    '{"type":"object"}}}},' + Ok + '}}}}}}}}';
begin
  AssertSameSubtree(Doc, ['paths', '/subscribe', 'post', 'callbacks']);
end;

procedure TTestOpenAPICallbacksLinks.TestRoundTripCallbackWithTwoExpressions;
const
  Doc = DocStart +
    '"paths":{"/subscribe":{"post":{' + Ok + ',"callbacks":{"onEvent":{' +
    '"{$request.body#/successUrl}":{"post":{' + Ok + '}},' +
    '"{$request.query.failureUrl}?event={$request.body#/id}":{"put":{' + Ok + '}}}}}}}}';
begin
  AssertSameSubtree(Doc, ['paths', '/subscribe', 'post', 'callbacks']);
end;

procedure TTestOpenAPICallbacksLinks.TestRoundTripComponentCallbackAndRef;
const
  Doc = DocStart +
    '"paths":{"/subscribe":{"post":{' + Ok + ',"callbacks":{"onEvent":{"$ref":"#/components/callbacks/Event"}}}}},' +
    '"components":{"callbacks":{"Event":{"{$request.body#/callbackUrl}":{"post":{' + Ok + '}}}}}}';
begin
  AssertSameSubtree(Doc, ['components', 'callbacks']);
  AssertSameSubtree(Doc, ['paths', '/subscribe', 'post', 'callbacks']);
end;

procedure TTestOpenAPICallbacksLinks.TestRoundTripLinkParameterExpressions;
const
  Doc = DocStart +
    '"paths":{"/users":{"post":{"responses":{"201":{"description":"created","links":{"GetUser":{' +
    '"operationId":"getUser","parameters":{"userId":"$response.body#/id","tenant":"$request.header.X-Tenant"}' +
    '}}}}}}}}';
begin
  AssertSameSubtree(Doc, ['paths', '/users', 'post', 'responses', '201', 'links']);
end;

procedure TTestOpenAPICallbacksLinks.TestRoundTripLinkParameterConstants;
const
  // Parameter values can be constants of any JSON type, not only expressions
  Doc = DocStart +
    '"paths":{"/users":{"post":{"responses":{"201":{"description":"created","links":{"ListUsers":{' +
    '"operationId":"listUsers","parameters":{"limit":10,"active":true,"filter":{"role":"admin"},"sort":"name"}' +
    '}}}}}}}}';
begin
  AssertSameSubtree(Doc, ['paths', '/users', 'post', 'responses', '201', 'links']);
end;

procedure TTestOpenAPICallbacksLinks.TestRoundTripLinkRequestBodyExpression;
const
  Doc = DocStart +
    '"paths":{"/users":{"post":{"responses":{"201":{"description":"created","links":{"Update":{' +
    '"operationId":"updateUser","requestBody":"$request.body"}}}}}}}}';
begin
  AssertSameSubtree(Doc, ['paths', '/users', 'post', 'responses', '201', 'links']);
end;

procedure TTestOpenAPICallbacksLinks.TestRoundTripLinkRequestBodyLiteral;
const
  Doc = DocStart +
    '"paths":{"/users":{"post":{"responses":{"201":{"description":"created","links":{"Update":{' +
    '"operationId":"updateUser","requestBody":{"id":"{$response.body#/id}","status":"active"}}}}}}}}}';
begin
  AssertSameSubtree(Doc, ['paths', '/users', 'post', 'responses', '201', 'links']);
end;

procedure TTestOpenAPICallbacksLinks.TestRoundTripLinkOtherMembers;
const
  // No parameters or requestBody: guards the members that don't involve runtime expressions
  Doc = DocStart +
    '"paths":{"/users":{"post":{"responses":{"201":{"description":"created","links":{"Self":{' +
    '"operationRef":"#/paths/~1users~1{id}/get","description":"The created user",' +
    '"server":{"url":"https://api.example.com"},"x-note":"kept"}}}}}}}}';
begin
  AssertSameSubtree(Doc, ['paths', '/users', 'post', 'responses', '201', 'links']);
end;

procedure TTestOpenAPICallbacksLinks.TestRoundTripComponentLinkAndRef;
const
  Doc = DocStart +
    '"paths":{"/users":{"post":{"responses":{"201":{"description":"created","links":{' +
    '"GetUser":{"$ref":"#/components/links/GetUser"}}}}}}},' +
    '"components":{"links":{"GetUser":{"operationId":"getUser","parameters":{"userId":"$response.body#/id"}}}}}';
begin
  AssertSameSubtree(Doc, ['components', 'links']);
  AssertSameSubtree(Doc, ['paths', '/users', 'post', 'responses', '201', 'links']);
end;

procedure TTestOpenAPICallbacksLinks.TestBuildCallbackInCode;
var
  LDocument: TOpenAPIDocument;
  LOut: TJSONObject;
  LExpected: TJSONValue;
begin
  LDocument := TOpenAPITestUtils.NewDocument;
  try
    LDocument.AddPath('/subscribe').AddOperation(TOperationType.Post).AddCallback('onEvent')
      .AddPathItem('{$request.body#/callbackUrl}').AddOperation(TOperationType.Post).AddResponse(200).Description := 'ok';

    LOut := TNeon.ObjectToJSON(LDocument, Config) as TJSONObject;
    LExpected := TJSONObject.ParseJSONValue(
      '{"onEvent":{"{$request.body#/callbackUrl}":{"post":{"responses":{"200":{"description":"ok"}}}}}}');
    try
      Assert.IsTrue(TOpenAPITestUtils.SameJSON(LExpected,
        TOpenAPITestUtils.Subtree(LOut, ['paths', '/subscribe', 'post', 'callbacks'])), LOut.ToJSON);
    finally
      LExpected.Free;
      LOut.Free;
    end;
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPICallbacksLinks.TestBuildLinkInCode;
var
  LDocument: TOpenAPIDocument;
  LLink: TOpenAPILink;
  LOut: TJSONObject;
  LExpected: TJSONValue;
begin
  LDocument := TOpenAPITestUtils.NewDocument;
  try
    LLink := LDocument.AddPath('/users').AddOperation(TOperationType.Post).AddResponse(201).AddLink('GetUser');
    LLink.OperationId := 'getUser';
    LLink.AddParameter('userId').ValueFrom<string>('$response.body#/id');
    LLink.AddParameter('limit').ValueFrom<Integer>(10);
    LLink.RequestBody.ValueFrom<string>('$request.body');

    // No server set: none written
    LOut := TNeon.ObjectToJSON(LDocument, Config) as TJSONObject;
    LExpected := TJSONObject.ParseJSONValue(
      '{"GetUser":{"operationId":"getUser","parameters":{"userId":"$response.body#/id","limit":10},' +
      '"requestBody":"$request.body"}}');
    try
      Assert.IsTrue(TOpenAPITestUtils.SameJSON(LExpected,
        TOpenAPITestUtils.Subtree(LOut, ['paths', '/users', 'post', 'responses', '201', 'links'])), LOut.ToJSON);
    finally
      LExpected.Free;
      LOut.Free;
    end;

    LLink.SetServer('https://api.example.com', '');
    LOut := TNeon.ObjectToJSON(LDocument, Config) as TJSONObject;
    try
      Assert.AreEqual('https://api.example.com',
        TOpenAPITestUtils.Subtree(LOut, ['paths', '/users', 'post', 'responses', '201', 'links', 'GetUser', 'server',
        'url']).Value);
    finally
      LOut.Free;
    end;
  finally
    LDocument.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPICallbacksLinks);

end.
