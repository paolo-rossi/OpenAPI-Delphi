{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.Upgrade;

interface

uses
  System.SysUtils, System.Classes, System.JSON, DUnitX.TestFramework,

  Neon.Core.Types,
  Neon.Core.Persistence,
  Neon.Core.Persistence.JSON,

  OpenAPI.Core.Upgrade,
  OpenAPI.Model.Classes,
  OpenAPI.Model.Schema,

  OpenAPI.Tests.Utils;

type
  /// <summary>
  ///   OpenAPI 3.0 documents are upgraded to 3.1 when loaded into a TOpenAPIDocument (TOpenAPIUpgrader, called by
  ///   TOpenAPIDocumentSerializer): nullable, boolean exclusiveMaximum/exclusiveMinimum and the schema "example" are
  ///   turned into their 3.1 form, in every schema position. Example values and extensions are left as written, and a
  ///   3.1 document is never changed
  /// </summary>
  [TestFixture]
  [Category('upgrade')]
  TTestOpenAPIUpgrade = class(TObject)
  private
    FErrors: TStringList;

    function Config: INeonConfiguration;

    /// <summary>
    ///   Loads ADocument into a new TOpenAPIDocument and writes it back. Fails if Neon logs errors. The caller frees
    ///   the result
    /// </summary>
    function RoundTrip(const ADocument: string): TJSONObject;

    /// <summary>
    ///   Asserts that the JSON at APath in AOutput is AExpected
    /// </summary>
    procedure AssertJSONAt(AOutput: TJSONObject; const APath: array of string; const AExpected: string);

    /// <summary>
    ///   A 3.0.3 document with ASchema as components/schemas/S
    /// </summary>
    function DocWithSchema(const ASchema: string): string;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestIsVersion30;

    [Test]
    procedure TestVersionBecomes31;

    [Test]
    procedure TestNullableAddsNullType;

    [Test]
    procedure TestNullableAddsNullToEnum;

    [Test]
    procedure TestNullableFalseIsRemoved;

    [Test]
    procedure TestNullableWithoutTypeIsRemoved;

    [Test]
    procedure TestExclusiveMaximumTrueBecomesNumber;

    [Test]
    procedure TestExclusiveMinimumFalseIsRemoved;

    [Test]
    procedure TestSchemaExampleBecomesExamples;

    [Test]
    procedure TestNestedSchemasAreUpgraded;

    [Test]
    procedure TestExampleValuesAreNotChanged;

    [Test]
    procedure TestCallerJSONIsNotChanged;

    [Test]
    procedure TestDocument31IsNotUpgraded;

    [Test]
    procedure TestWrongTypeLogsErrorInsteadOfRaising;

    [Test]
    procedure TestLoadedModelHas31Values;
  end;

implementation

const
  Ok = '"responses":{"200":{"description":"ok"}}';

{ TTestOpenAPIUpgrade }

procedure TTestOpenAPIUpgrade.Setup;
begin
  FErrors := TStringList.Create;
end;

procedure TTestOpenAPIUpgrade.TearDown;
begin
  FErrors.Free;
end;

function TTestOpenAPIUpgrade.Config: INeonConfiguration;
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

function TTestOpenAPIUpgrade.DocWithSchema(const ASchema: string): string;
begin
  Result := '{"openapi":"3.0.3","info":{"title":"t","version":"1"},"paths":{},"components":{"schemas":{"S":' + ASchema +
    '}}}';
end;

function TTestOpenAPIUpgrade.RoundTrip(const ADocument: string): TJSONObject;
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

procedure TTestOpenAPIUpgrade.AssertJSONAt(AOutput: TJSONObject; const APath: array of string; const AExpected: string);
var
  LExpected: TJSONValue;
  LActual: TJSONValue;
begin
  LActual := TOpenAPITestUtils.Subtree(AOutput, APath);
  Assert.IsNotNull(LActual, Format('Nothing at %s in %s', [string.Join('/', APath), AOutput.ToJSON]));
  LExpected := TJSONObject.ParseJSONValue(AExpected);
  try
    Assert.IsTrue(TOpenAPITestUtils.SameJSON(LExpected, LActual),
      Format('At %s expected %s but got %s', [string.Join('/', APath), AExpected, LActual.ToJSON]));
  finally
    LExpected.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestIsVersion30;

  function Check(const AJSON: string): Boolean;
  var
    LJSON: TJSONObject;
  begin
    LJSON := TJSONObject.ParseJSONValue(AJSON) as TJSONObject;
    try
      Result := TOpenAPIUpgrader.IsVersion30(LJSON);
    finally
      LJSON.Free;
    end;
  end;

begin
  Assert.IsTrue(Check('{"openapi":"3.0.0"}'));
  Assert.IsTrue(Check('{"openapi":"3.0.3"}'));
  Assert.IsFalse(Check('{"openapi":"3.1.0"}'));
  Assert.IsFalse(Check('{"openapi":"3.0x"}'));
  Assert.IsFalse(Check('{"swagger":"2.0"}'));
  Assert.IsFalse(TOpenAPIUpgrader.IsVersion30(nil));
end;

procedure TTestOpenAPIUpgrade.TestVersionBecomes31;
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(DocWithSchema('{"type":"string"}'));
  try
    Assert.AreEqual(TOpenAPIUpgrader.TargetVersion, LOut.GetValue('openapi').Value);
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestNullableAddsNullType;
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(DocWithSchema('{"type":"string","nullable":true}'));
  try
    AssertJSONAt(LOut, ['components', 'schemas', 'S'], '{"type":["string","null"]}');
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestNullableAddsNullToEnum;
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(DocWithSchema('{"type":"string","enum":["a","b"],"nullable":true}'));
  try
    AssertJSONAt(LOut, ['components', 'schemas', 'S'], '{"type":["string","null"],"enum":["a","b",null]}');
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestNullableFalseIsRemoved;
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(DocWithSchema('{"type":"integer","nullable":false}'));
  try
    AssertJSONAt(LOut, ['components', 'schemas', 'S'], '{"type":"integer"}');
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestNullableWithoutTypeIsRemoved;
var
  LOut: TJSONObject;
begin
  // 3.0.3: "nullable" has no effect without an explicit "type"
  LOut := RoundTrip(DocWithSchema('{"allOf":[{"$ref":"#/components/schemas/T"}],"nullable":true}'));
  try
    AssertJSONAt(LOut, ['components', 'schemas', 'S'], '{"allOf":[{"$ref":"#/components/schemas/T"}]}');
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestExclusiveMaximumTrueBecomesNumber;
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(DocWithSchema('{"type":"number","maximum":10,"exclusiveMaximum":true}'));
  try
    AssertJSONAt(LOut, ['components', 'schemas', 'S'], '{"type":"number","exclusiveMaximum":10}');
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestExclusiveMinimumFalseIsRemoved;
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(DocWithSchema('{"type":"number","minimum":1,"exclusiveMinimum":false}'));
  try
    AssertJSONAt(LOut, ['components', 'schemas', 'S'], '{"type":"number","minimum":1}');
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestSchemaExampleBecomesExamples;
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(DocWithSchema('{"type":"object","example":{"id":1}}'));
  try
    AssertJSONAt(LOut, ['components', 'schemas', 'S'], '{"type":"object","examples":[{"id":1}]}');
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestNestedSchemasAreUpgraded;
const
  Doc = '{"openapi":"3.0.3","info":{"title":"t","version":"1"},"paths":{"/a":{"post":{' +
    '"parameters":[{"name":"q","in":"query","schema":{"type":"string","nullable":true}}],' +
    '"requestBody":{"content":{"application/json":{"schema":{"type":"object","properties":{' +
    '"n":{"type":"integer","minimum":0,"exclusiveMinimum":true},' +
    '"list":{"type":"array","items":{"type":"string","nullable":true}},' +
    '"map":{"type":"object","additionalProperties":{"type":"number","nullable":true}},' +
    '"mix":{"oneOf":[{"type":"string","nullable":true},{"type":"integer"}]}}}}}},' +
    '"responses":{"200":{"description":"ok","headers":{"X-Rate":{"schema":{"type":"integer","nullable":true}}}}}}}}}';
var
  LOut: TJSONObject;
  LBody: TJSONObject;
begin
  LOut := RoundTrip(Doc);
  try
    AssertJSONAt(LOut, ['paths', '/a', 'post', 'parameters'],
      '[{"name":"q","in":"query","schema":{"type":["string","null"]}}]');
    AssertJSONAt(LOut, ['paths', '/a', 'post', 'responses', '200', 'headers', 'X-Rate', 'schema'],
      '{"type":["integer","null"]}');

    LBody := TOpenAPITestUtils.Subtree(LOut, ['paths', '/a', 'post', 'requestBody', 'content', 'application/json',
      'schema', 'properties']) as TJSONObject;
    Assert.IsNotNull(LBody, LOut.ToJSON);
    AssertJSONAt(LBody, ['n'], '{"type":"integer","exclusiveMinimum":0}');
    AssertJSONAt(LBody, ['list'], '{"type":"array","items":{"type":["string","null"]}}');
    AssertJSONAt(LBody, ['map'], '{"type":"object","additionalProperties":{"type":["number","null"]}}');
    AssertJSONAt(LBody, ['mix'], '{"oneOf":[{"type":["string","null"]},{"type":"integer"}]}');
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestExampleValuesAreNotChanged;
const
  // Example values that look like schemas, and an extension: all data, kept as written
  Doc = '{"openapi":"3.0.3","info":{"title":"t","version":"1"},"paths":{"/a":{"get":{' +
    '"responses":{"200":{"description":"ok","content":{"application/json":{' +
    '"schema":{"type":"object"},' +
    '"example":{"schema":{"nullable":true},"exclusiveMaximum":true},' +
    '"examples":{"one":{"value":{"example":1,"nullable":true}}}}}}},' +
    '"x-meta":{"schema":{"type":"string","nullable":true}}}}}}';
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(Doc);
  try
    AssertJSONAt(LOut, ['paths', '/a', 'get', 'responses', '200', 'content', 'application/json', 'example'],
      '{"schema":{"nullable":true},"exclusiveMaximum":true}');
    AssertJSONAt(LOut, ['paths', '/a', 'get', 'responses', '200', 'content', 'application/json', 'examples', 'one',
      'value'], '{"example":1,"nullable":true}');
    AssertJSONAt(LOut, ['paths', '/a', 'get', 'x-meta'], '{"schema":{"type":"string","nullable":true}}');
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestCallerJSONIsNotChanged;
const
  Doc = '{"openapi":"3.0.3","info":{"title":"t","version":"1"},"paths":{},' +
    '"components":{"schemas":{"S":{"type":"string","nullable":true}}}}';
var
  LIn: TJSONValue;
  LDocument: TOpenAPIDocument;
begin
  LIn := TJSONObject.ParseJSONValue(Doc);
  LDocument := TOpenAPITestUtils.NewDocument;
  try
    TNeon.JSONToObject(LDocument, LIn, Config);
    Assert.AreEqual(Doc, LIn.ToJSON, 'The JSON passed to Neon was changed');
  finally
    LDocument.Free;
    LIn.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestDocument31IsNotUpgraded;
const
  // In a 3.1 document "nullable" isn't a keyword: it's kept as an unmodeled one, as written
  Doc = '{"openapi":"3.1.0","info":{"title":"t","version":"1"},"paths":{},' +
    '"components":{"schemas":{"S":{"type":"string","nullable":true,"example":"x"}}}}';
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(Doc);
  try
    Assert.AreEqual('3.1.0', LOut.GetValue('openapi').Value);
    AssertJSONAt(LOut, ['components', 'schemas', 'S'], '{"type":"string","nullable":true,"example":"x"}');
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestWrongTypeLogsErrorInsteadOfRaising;
const
  // A 3.0 construct in a document that says 3.1: not upgraded, so the boolean reaches a numeric member
  Doc = '{"openapi":"3.1.0","info":{"title":"t","version":"1"},"paths":{},' +
    '"components":{"schemas":{"S":{"type":"number","maximum":10,"exclusiveMaximum":true}}}}';
var
  LIn: TJSONValue;
  LDocument: TOpenAPIDocument;
begin
  LIn := TJSONObject.ParseJSONValue(Doc);
  LDocument := TOpenAPITestUtils.NewDocument;
  try
    TNeon.JSONToObject(LDocument, LIn, Config);

    Assert.IsTrue(FErrors.Text.Contains('ExclusiveMaximum'), 'Expected a logged error, got: ' + FErrors.Text);
    Assert.IsTrue(LDocument.Components.Schemas['S'].ExclusiveMaximum.IsNull);
    Assert.AreEqual(10.0, LDocument.Components.Schemas['S'].Maximum.Value, 0.0001);
  finally
    LDocument.Free;
    LIn.Free;
  end;
end;

procedure TTestOpenAPIUpgrade.TestLoadedModelHas31Values;
const
  Doc = '{"openapi":"3.0.3","info":{"title":"t","version":"1"},"paths":{},' +
    '"components":{"schemas":{"S":{"type":"number","nullable":true,"maximum":5,"exclusiveMaximum":true}}}}';
var
  LIn: TJSONValue;
  LDocument: TOpenAPIDocument;
  LSchema: TOpenAPISchema;
begin
  LIn := TJSONObject.ParseJSONValue(Doc);
  LDocument := TOpenAPITestUtils.NewDocument;
  try
    TNeon.JSONToObject(LDocument, LIn, Config);
    Assert.AreEqual('', FErrors.Text);

    Assert.AreEqual(TOpenAPIUpgrader.TargetVersion, LDocument.Openapi);
    LSchema := LDocument.Components.Schemas['S'];
    Assert.AreEqual(2, Length(LSchema.Types));
    Assert.AreEqual('number', LSchema.Types[0]);
    Assert.AreEqual('null', LSchema.Types[1]);
    Assert.AreEqual(5.0, LSchema.ExclusiveMaximum.Value, 0.0001);
    Assert.IsTrue(LSchema.Maximum.IsNull);
    Assert.AreEqual(0, LSchema.AdditionalKeywords.Count, LSchema.AdditionalKeywords.ToJSON);
  finally
    LDocument.Free;
    LIn.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPIUpgrade);

end.
